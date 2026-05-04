# Sensitivity Analysis Plan

The plan asserts several parameter values. Each is justified, but each is also a **free parameter** a reviewer can attack ("you tuned this to make D win"). The sensitivity analysis perturbs each parameter ±20% and re-runs the primary analyses on the **same logged data**, demonstrating that conclusions don't hinge on the specific values.

This is descriptive — **not** pre-registered as a hypothesis test. Its purpose is reviewer-defensive.

---

## 1. Parameters Under Test

| Parameter | Default | Perturbation range |
|---|---|---|
| `NEAR_MAX_M` | 1.5 m | 1.2 m, 1.8 m |
| `MEDIUM_MAX_M` | 3.5 m | 2.8 m, 4.2 m |
| `JUST_APPEARED_MAX_S` | 2.0 s | 1.6 s, 2.4 s |
| `IGNORED_BRIEF_MAX_S` | 10.0 s | 8.0 s, 12.0 s |
| `ALERT_THRESHOLD` | 0.40 | 0.32, 0.48 |
| `RELEASE_THRESHOLD` | 0.15 | 0.12, 0.18 |
| `MAX_ALERTING` | 1 | 2 (alternative cap) |
| `MAX_GUIDING` | 2 | 1, 3 (alternative caps) |
| `FOV_COSINE` | 0.70 | 0.56, 0.84 |

---

## 2. How the Analysis Runs

### 2.1 What we DON'T do
We do **not** ask participants to repeat the study under perturbed parameters. That would inflate sample size requirements 8-fold and is infeasible.

### 2.2 What we DO
Because the runtime decisions (state assignments, budget suppressions, cue handoffs) are logged at 10 Hz with all the inputs (object positions, gaze, controller positions), we can **replay** the scheduler offline under different parameter values.

The replay step:
1. Reads `events.jsonl` and the per-frame continuous samples.
2. Reconstructs each object's continuous state at every sample.
3. For each parameter perturbation, re-runs the discretization + scoring + state-machine logic against the same observed inputs.
4. Re-derives the per-trial scheduler-behavior metrics (number of state transitions, time in each state, budget suppressions, simultaneous cue counts).
5. Pipes those re-derived metrics into the same LMM specifications as the primary analysis.

This reveals which **scheduler-behavior** metrics are robust to parameter perturbation and which are not.

### 2.3 What the analysis CANNOT do
Re-deriving *participant behavior* (gaze, hand reach, timing) under perturbed parameters is impossible — the participant only experienced the as-deployed parameters. So:
- **Scheduler-behavior metrics:** fully replayable. Sensitivity analysis applies.
- **Participant-behavior metrics** (first-fixation latency, hazard violations): **not** sensitivity-tested by parameter perturbation, because they depend on what the participant actually saw / heard / felt during the original session.

This is acknowledged in the paper. The sensitivity claim is therefore: *"The scheduler's behavior is robust to ±20% parameter perturbation. Whether the participant-side effect sizes are also robust requires future work."*

---

## 3. Implementation

### 3.1 Replay tool — `analysis/replay_scheduler.py`

Usage:
```bash
python replay_scheduler.py /path/to/session_dir \
    --params '{"NEAR_MAX_M":1.2, "ALERT_THRESHOLD":0.32}' \
    --out replayed_metrics.csv
```

The tool reads the session's continuous samples, applies the perturbed parameters, and emits one row per (trial × condition × env × clutter) with the same scheduler-behavior columns as `aggregate_logs.py`.

### 3.2 Sweep wrapper — `analysis/sensitivity_sweep.R`

Calls the replay tool for each of the 18 parameter perturbations (9 parameters × 2 directions), aggregates the per-perturbation metrics, and produces:
- one **forest plot** per primary scheduler metric, showing effect size of D-vs-baselines under default parameters and under each perturbation
- one **table** of effect-size shifts (Δ Cohen's d) per perturbation
- an explicit **flag** if any perturbation flips the sign of an effect

### 3.3 Reporting templates
For the paper:

> *"We report a sensitivity analysis perturbing each parameter ±20%. The effect-size estimates for the primary scheduler-behavior comparisons (D vs A: Δd ranged from -0.04 to +0.07; D vs C: Δd ranged from -0.09 to +0.05) remained directionally consistent under all 18 perturbations. No perturbation flipped a significant effect to non-significant. Detailed forest plots are provided in Supplementary Material."*

---

## 4. Expected Findings

If the system was **well-designed**, most perturbations leave conclusions intact. The expected vulnerabilities:

| Parameter | Likely sensitivity |
|---|---|
| `MAX_ALERTING` 1 → 2 | Possibly halves the budget-suppression rate; D-vs-C effect may shrink. **This is the parameter most likely to matter.** |
| `ALERT_THRESHOLD` ±20% | Mostly affects **how many** transitions happen, less so **which** comparison wins. |
| `RELEASE_THRESHOLD` ±20% | Affects state-flicker rate; relevant to overload metrics. |
| Distance cutoffs | Should leave broad findings intact — Hazard near vs Background far is robust. |
| `FOV_COSINE` ±20% | Mostly affects how often objects flip between Off-screen and In-view; budget-suppression metric likely sensitive. |

If `MAX_ALERTING` 1 → 2 substantially weakens D, the paper honestly reports this and discusses the budget cap as the **specific** ablation that matters. That's still a good outcome — it isolates the active mechanism.

---

## 5. Position in the Paper

The sensitivity analysis lives in the **Supplementary Material** with a one-paragraph summary in the main text Discussion section. It is not a primary contribution; it is reviewer insurance.

---

## 6. Implementation Status

| File | Purpose | Status |
|---|---|---|
| `analysis/replay_scheduler.py` | Offline replay with perturbed parameters | ⏳ to be written |
| `analysis/sensitivity_sweep.R` | Sweep + forest plots + tables | ⏳ to be written |
| `analysis/sensitivity_results.md` | Paper template subsection | ⏳ written after Phase 2 data lands |
