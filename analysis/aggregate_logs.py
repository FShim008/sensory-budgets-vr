#!/usr/bin/env python3
"""
aggregate_logs.py — turn raw session logs into per-trial metric tables.

Walks a directory of session folders (each containing events.jsonl and
trial_summary.csv as produced by data_logger.gd) and emits a single
per-trial CSV ready for repeated-measures analysis in R / pingouin.

Usage:
    python aggregate_logs.py /path/to/user_logs --out trial_metrics.csv

The session-folder layout matches what the Godot DataLogger writes:
    <root>/Pxx_session_YYYYMMDD_HHMMSS/events.jsonl
    <root>/Pxx_session_YYYYMMDD_HHMMSS/trial_summary.csv

Per-trial metrics produced (one row per trial):
    participant_id, session_id, condition, environment, trial_kind,
    targets_collected, hazard_grab_violations, proximity_violations,
    completion_time_s,
    first_notice_latency_target_s, first_notice_latency_hazard_s,
    n_state_transitions, n_cue_handoffs, n_budget_suppressions,
    mean_simultaneous_active_cues, max_simultaneous_active_cues,
    mean_priority_score_hazard, mean_priority_norm_hazard,
    mean_priority_score_target, mean_priority_norm_target,
    fraction_frames_using_gaze,
    time_in_alerting_s, time_in_guiding_s, time_in_confirming_s

Updated 2026-05 for the empirical-β + two-environment + eye-tracking schema.
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import statistics
from collections import defaultdict
from pathlib import Path

# ---------------------------------------------------------------------------
# Constants matching the Godot enums in baseline_object.gd
# ---------------------------------------------------------------------------
SEMANTIC_HAZARD = 0
SEMANTIC_TARGET = 1
SEMANTIC_BACKGROUND = 2

STATE_UNDETECTED = 0
STATE_ALERTING = 1
STATE_GUIDING = 2
STATE_CONFIRMING = 3

# Format: "<condition_label>_<environment>_<kind>"
# Example: "D - Full System_kitchen_high"
TRIAL_LABEL_RE = re.compile(
    r"^(?P<condition>.+?)_(?P<environment>workshop|kitchen)_(?P<kind>moderate|high)$"
)


def parse_trial_label(label: str) -> dict[str, str]:
    """Split the concatenated trial label written by game_manager.gd."""
    m = TRIAL_LABEL_RE.match(label)
    if not m:
        return {"condition": label, "environment": "unknown", "trial_kind": "unknown"}
    return {
        "condition": m.group("condition"),
        "environment": m.group("environment"),
        "trial_kind": m.group("kind"),
    }


# ---------------------------------------------------------------------------
# Per-trial metric extraction
# ---------------------------------------------------------------------------


def _new_trial_acc(start_ts: float) -> dict:
    return {
        "start_ts": start_ts,
        "first_notice_targets": [],
        "first_notice_hazards": [],
        "n_state_transitions": 0,
        "n_cue_handoffs": 0,
        "n_budget_suppressions": 0,
        "active_cue_counts": [],
        "priority_scores_by_type": defaultdict(list),
        "priority_norms_by_type": defaultdict(list),
        "frames_using_gaze": 0,
        "frames_total": 0,
        "time_in_state": defaultdict(float),
        "_last_sample_ts": start_ts,
    }


def _extract_trial_metrics(events: list[dict]) -> list[dict]:
    """Slice an events.jsonl stream into trials and compute metrics."""
    trials: list[dict] = []
    current: dict | None = None

    for ev in events:
        et = ev.get("event_type")
        details = ev.get("details", {}) or {}
        ts = ev.get("timestamp", 0.0)

        if et == "recording_started":
            current = _new_trial_acc(ts)
        elif et == "continuous_sample" and current is not None:
            objs = details.get("objects", [])
            current["frames_total"] += 1
            if details.get("using_gaze", False):
                current["frames_using_gaze"] += 1

            # Sum simultaneous active cue count across objects this frame
            active = sum(len(o.get("active_cues", [])) for o in objs)
            current["active_cue_counts"].append(active)

            # Time-in-state attribution: assume the sample's state held since
            # the previous sample (10 Hz typical). Skip UNDETECTED.
            dt = ts - current["_last_sample_ts"]
            current["_last_sample_ts"] = ts
            for o in objs:
                s = o.get("state")
                t = o.get("type")
                if s is not None and s != STATE_UNDETECTED:
                    current["time_in_state"][s] += dt
                # Aggregate priority by semantic class for paper Tables
                ps = o.get("priority_score")
                pn = o.get("priority_norm")
                if t is not None and ps is not None:
                    current["priority_scores_by_type"][t].append(ps)
                if t is not None and pn is not None:
                    current["priority_norms_by_type"][t].append(pn)
        elif et == "first_noticed" and current is not None:
            t_rel = ts - current["start_ts"]
            stype = details.get("semantic_type")
            if stype == SEMANTIC_TARGET:
                current["first_notice_targets"].append(t_rel)
            elif stype == SEMANTIC_HAZARD:
                current["first_notice_hazards"].append(t_rel)
        elif et == "state_transition" and current is not None:
            current["n_state_transitions"] += 1
        elif et == "cue_handoff" and current is not None:
            current["n_cue_handoffs"] += 1
        elif et == "budget_suppression" and current is not None:
            current["n_budget_suppressions"] += 1
        elif et == "recording_stopped" and current is not None:
            current["end_ts"] = ts
            trials.append(current)
            current = None

    return trials


def _summarize(t: dict) -> dict:
    counts = t["active_cue_counts"]
    n_total = max(t["frames_total"], 1)

    def _mean(values: list[float]) -> float | None:
        return statistics.mean(values) if values else None

    return {
        "n_state_transitions": t["n_state_transitions"],
        "n_cue_handoffs": t["n_cue_handoffs"],
        "n_budget_suppressions": t["n_budget_suppressions"],
        "mean_simultaneous_active_cues": (
            statistics.mean(counts) if counts else 0.0
        ),
        "max_simultaneous_active_cues": max(counts) if counts else 0,
        "first_notice_latency_target_s": (
            min(t["first_notice_targets"]) if t["first_notice_targets"] else None
        ),
        "first_notice_latency_hazard_s": (
            min(t["first_notice_hazards"]) if t["first_notice_hazards"] else None
        ),
        "mean_priority_score_hazard": _mean(t["priority_scores_by_type"][SEMANTIC_HAZARD]),
        "mean_priority_norm_hazard":  _mean(t["priority_norms_by_type"][SEMANTIC_HAZARD]),
        "mean_priority_score_target": _mean(t["priority_scores_by_type"][SEMANTIC_TARGET]),
        "mean_priority_norm_target":  _mean(t["priority_norms_by_type"][SEMANTIC_TARGET]),
        "fraction_frames_using_gaze": t["frames_using_gaze"] / n_total,
        "time_in_alerting_s":   t["time_in_state"].get(STATE_ALERTING, 0.0),
        "time_in_guiding_s":    t["time_in_state"].get(STATE_GUIDING, 0.0),
        "time_in_confirming_s": t["time_in_state"].get(STATE_CONFIRMING, 0.0),
    }


# ---------------------------------------------------------------------------
# Session walker
# ---------------------------------------------------------------------------


def _read_jsonl(path: Path) -> list[dict]:
    out: list[dict] = []
    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                out.append(json.loads(line))
            except json.JSONDecodeError:
                continue
    return out


def _read_trial_summary(path: Path) -> list[dict]:
    with path.open("r", encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def _process_session(session_dir: Path) -> list[dict]:
    events_path = session_dir / "events.jsonl"
    summary_path = session_dir / "trial_summary.csv"
    if not events_path.exists() or not summary_path.exists():
        return []

    events = _read_jsonl(events_path)
    trial_metrics = _extract_trial_metrics(events)
    summary_rows = _read_trial_summary(summary_path)

    # Pair each summary row with the i-th computed trial. Both are in the same
    # order — game_manager writes them as it ends each trial.
    rows: list[dict] = []
    n = min(len(trial_metrics), len(summary_rows))
    for i in range(n):
        s = summary_rows[i]
        m = _summarize(trial_metrics[i])
        parsed = parse_trial_label(s.get("condition", ""))

        rows.append({
            "participant_id":          s.get("participant_id", ""),
            "session_id":              s.get("session_id", ""),
            "condition":               parsed["condition"],
            "environment":             parsed["environment"],
            "trial_kind":              parsed["trial_kind"],
            "targets_collected":       int(s.get("targets_collected", 0)),
            "hazard_grab_violations":  int(s.get("hazard_grab_violations", 0)),
            "proximity_violations":    int(s.get("proximity_violations", 0)),
            "completion_time_s":       float(s.get("completion_time", 0.0)),
            **m,
        })
    return rows


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("logs_root", type=Path, help="Directory containing session folders")
    ap.add_argument("--out", type=Path, default=Path("trial_metrics.csv"),
                    help="Output CSV (default: trial_metrics.csv)")
    args = ap.parse_args()

    if not args.logs_root.exists():
        raise SystemExit(f"logs_root does not exist: {args.logs_root}")

    all_rows: list[dict] = []
    for session_dir in sorted(args.logs_root.iterdir()):
        if not session_dir.is_dir():
            continue
        all_rows.extend(_process_session(session_dir))

    if not all_rows:
        raise SystemExit(f"No trials found under {args.logs_root}.")

    fieldnames = list(all_rows[0].keys())
    with args.out.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fieldnames)
        w.writeheader()
        w.writerows(all_rows)

    print(f"Wrote {len(all_rows)} trial rows to {args.out}")


if __name__ == "__main__":
    main()
