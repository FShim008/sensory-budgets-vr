# Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR

> Class-project submission. Targeting IEEE VR 2027 (TVCG track / full paper) after the class deadline.

We introduce **sensory budgets** — explicit caps on the number of objects that can occupy strong feedback states simultaneously — as the design primitive for managing visual, spatial-audio, and vibrotactile cues in dense indoor VR. The runtime priority weights that drive budget allocation are derived from a discrete choice experiment on a separate cohort, then locked before the main study and validated against observed VR gaze behavior.

---

## At a glance

- **Engine:** Godot 4.5 (`xr-class-project/`)
- **Runtime:** OpenXR with eye-gaze extension
- **Headset (target):** HTC VIVE Focus Vision (Quest 3 also works in head-direction-fallback mode)
- **Languages:** GDScript (runtime), Python (log aggregation), R (Phase-1 statistics)
- **Status:** Implementation complete; class-project regime uses heuristic β; IEEE VR regime swaps in DCE-derived β

## Quick start

```bash
# 1. Open the editor
godot --path "xr-class-project"

# 2. Hit Play (F5). Reload the project once if you see class_name errors
#    — this is a known Godot 4.5 quirk on the first import after adding new
#    class_name scripts.

# 3. Logs land at:
#    Windows:  %APPDATA%/Godot/app_userdata/XR Class Project/logs/
#    Linux:    ~/.local/share/godot/app_userdata/XR Class Project/logs/
#    macOS:    ~/Library/Application Support/Godot/app_userdata/XR Class Project/logs/

# 4. After a session, aggregate the logs:
python analysis/aggregate_logs.py "<path to logs root>" --out trial_metrics.csv
```

## What you'll see

A participant session, default flow:

1. **Tutorial** *(in-VR, ~1 minute)* — Welcome, grab a green target, notice a red hazard behind you, hazard danger zone explained.
2. **Practice trial** *(~1–2 min)* — One easy moderate-clutter Condition-B trial in the workshop. Logging is **disabled** during practice.
3. **8 recorded trials in the first counterbalanced environment** *(workshop or kitchen, depending on participant number)*. 4 conditions × 2 clutter levels.
4. **Environment swap** *(participant removes headset; operator administers paper NASA-TLX, IPQ, VRSQ; operator hits SPACEBAR to continue)*.
5. **8 recorded trials in the second environment.**
6. **Semi-structured interview** *(out-of-VR, ~20 min)*.

For development, you can skip onboarding via inspector toggles `skip_tutorial` and `skip_practice` on the `GameManager` node.

## File layout

```
.
├── README.md                              ← you are here
├── Full Implementation Plan_complete.md   ← canonical research plan
├── system_architecture.md                 ← script-by-script architecture
├── milestone1_proposal_literature_review.md
├── empirical_priority_model_*.md          ← Phase 1 DCE methodology
├── dce_analysis_script.md                 ← R analysis pipeline
├── pre_registration_plan.md               ← OSF template (filed before Phase 2)
├── dce_vr_bridge_analysis.md              ← descriptive validity bridge
├── interview_protocol.md                  ← Phase 2 qualitative
├── sensitivity_analysis_plan.md           ← robustness checks
├── operator_manual.md                     ← what the operator does each session
│
├── xr-class-project/                      ← Godot project
│   ├── project.godot
│   ├── Main.tscn                          ← entry scene
│   ├── BaselineObject.tscn                ← per-object template
│   ├── game_manager.gd                    ← experiment lifecycle
│   ├── cue_scheduler.gd                   ← the contribution: priority-aware scheduler
│   ├── baseline_object.gd                 ← per-object state machine + rendering
│   ├── player_context.gd                  ← XR sensor API + eye tracking
│   ├── data_logger.gd                     ← events.jsonl + trial_summary.csv
│   ├── priority_weights.gd                ← β coefficients (heuristic for class, DCE for IEEE VR)
│   ├── band_discretizer.gd                ← continuous→categorical band mapping
│   ├── desktop_player.gd                  ← non-VR fallback
│   ├── environments/
│   │   ├── environment_base.gd            ← EnvironmentBuilder interface
│   │   ├── workshop_environment.gd        ← workshop (procedural)
│   │   └── kitchen_environment.gd         ← kitchen (procedural)
│   └── dce/
│       ├── dce_survey.tscn                ← Phase-1 laptop survey scene
│       ├── dce_survey.gd
│       ├── dce_design.csv                 ← placeholder; replace with idefix output
│       └── README.md
│
└── analysis/
    └── aggregate_logs.py                  ← session logs → per-trial CSV
```

## What's implemented

| Component | Status | Notes |
|---|---|---|
| 4 conditions (A/B/C/D) | ✅ | A=visual-only, B=static trimodal, C=adaptive no-budget, D=full system |
| 4-state machine + hysteresis | ✅ | Undetected/Alerting/Guiding/Confirming with 200/150/300 ms dwells |
| Empirical β scoring | ✅ | Discretize state → sum dummy-coded β → normalize by B_MAX |
| Sensory budget | ✅ | 1 alerting + 2 guiding, hazard-priority tie-breaking |
| 4×4 condition Latin square + 2-cell environment counterbalance | ✅ | Supports N=40 |
| Two environments (workshop, kitchen) | ✅ | Procedural, swap mid-session |
| Eye tracking (OpenXR `XR_EXT_eye_gaze_interaction`) | ✅ | With head-direction fallback |
| Tutorial + practice trial | ✅ | In-VR onboarding before recorded trials |
| Logging (events.jsonl + trial_summary.csv) | ✅ | 10 Hz continuous, all events |
| Log aggregator (per-trial CSV) | ✅ | `analysis/aggregate_logs.py` |
| DCE survey app (laptop) | ✅ skeleton | Real D-efficient design CSV needed before Phase 1 |
| Heuristic β values | ✅ | Class-project regime — see `priority_weights.gd` for justification |

## What's pending for IEEE VR

Documented but not yet implemented as runnable code:

- R Phase-1 pipeline scripts (`dce_design_gen.R`, `dce_clogit.R`, `dce_export_to_godot.R`)
- Phase-2 pre-registered analysis (`primary_analysis.R`)
- Bridge analysis pipeline (`build_bridge_dataset.py`, `bridge_analysis.R`)
- Sensitivity replay pipeline (`replay_scheduler.py`, `sensitivity_sweep.R`)
- Figure-generation script (`figures.R`)
- IRB protocol, recruitment + consent forms

See [`Full Implementation Plan_complete.md`](Full%20Implementation%20Plan_complete.md) §19 (Roadmap) and §20 (Timeline) for the schedule.

## How the priority model works (one paragraph)

Every physics frame (~90 Hz), the scheduler looks at each registered object's current state — distance, FOV, time since last fixation, semantic class. It discretizes those continuous values into the same categorical bands the Phase-1 DCE used (Near/Medium/Far, Off-screen/In-view, etc.) and sums the corresponding β coefficients. The resulting `priority_score` is normalized to `priority_norm ∈ [0, 1]` and compared against an `ALERT_THRESHOLD = 0.40` and `RELEASE_THRESHOLD = 0.15` to drive the per-object state machine. In the full-system condition (D), at most 1 object can be Alerting and at most 2 can be Guiding at once; the rest stay Undetected.

For the class project, the β are heuristic (justification in `priority_weights.gd`). For IEEE VR, the β come from a Phase-1 DCE on 50–60 participants, and the runtime weights file is regenerated by an R export script.

## Running on the headset

The default `Main.tscn` boots into VR via OpenXR. If no headset is connected the project falls back to a desktop FPS-style player (WASD + mouse) for testing. Eye tracking activates automatically on the VIVE Focus Vision via the `XR_EXT_eye_gaze_interaction` extension; on Quest 3 the system falls back silently to head direction.

## Citing / licensing

Author and license info will be added once the IEEE VR submission lands.
