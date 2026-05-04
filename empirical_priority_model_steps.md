# Empirical Priority Model: Step-by-Step Execution Guide

This document outlines the direct methodology to execute the Empirical Priority Model, stripped of examples and analogies.

---

## Step 1: Attribute Definition
Define the priority factors as discrete categorical bands. Reference levels (worth 0 in the runtime score) are marked.

1.  **Semantic Class**: `Hazard`, `Target`, `Background` ← reference.
2.  **Distance Band**: `Near` (< 1.5 m), `Medium` (1.5–3.5 m), `Far` (> 3.5 m) ← reference.
3.  **Visibility**: `Off-screen`, `In-view` ← reference.
4.  **Unattended Status**: `Just appeared` (< 2 s) ← reference, `Ignored briefly` (2–10 s), `Ignored long` (> 10 s).

`interaction_readiness` is **not** part of the priority model. It is an engineering-only variable used solely to gate the Guiding → Confirming transition (hand within 0.45 m, or sustained attention ≥ 300 ms).

## Step 2: Survey Execution (Phase 1)
Administer the Discrete Choice Experiment (DCE).
1.  Generate a **D-efficient blocked fractional factorial design** using the `idefix` R package (or equivalent: `support.CEs`, `AlgDesign`). Pair each row's profile against another row's profile to form A-vs-B tasks.
2.  Recruit 50–60 participants (target 60; minimum 50 valid post-exclusion). Recruit a **separate cohort** from the Phase 2 VR study — no participant is allowed to do both.
3.  Administer 20–24 forced-choice tasks per participant ("Which object should the system prioritize?"), in random order.
4.  Include **1 explicit attention-check** task (a profile pair where one side is dominant on every attribute) and **2 repeated tasks** for consistency filtering.
5.  Drop and replace participants who fail the attention check, flip on both repeats, complete in implausibly short time (< 2 minutes), or abandon mid-survey.

## Step 3: Data Translation (Statistical Modeling)
Convert survey choices into mathematical weights. The full pipeline is in `dce_analysis_script.md`.
1.  Format the raw survey data into "Long Format" (two rows per choice pair; flag the chosen row with `1`, the unchosen with `0`). Schema: `Participant_ID, Task_ID, Option, Semantic_Class, Distance_Band, Visibility, Unattended_Status, Chosen`.
2.  Set reference levels explicitly: `Background`, `Far`, `In-view`, `Just appeared`. These are worth 0 in the runtime.
3.  Fit a **Conditional Logistic Regression** model (`clogit` in R) with `strata(Task_ID)` and `cluster(Participant_ID)` for cluster-robust SEs.
4.  Run a **robustness check** by re-fitting as a mixed-effects logit (random intercept per participant) and confirming β stability.
5.  Extract the fixed-effect $\beta$ coefficients. These are the final priority weights.
6.  Report each coefficient's value, 95% CI, and p-value. **Coefficients with p > 0.05 are still loaded into the runtime as their estimated values** (not zeroed); they are flagged in the paper.

## Step 4: Runtime System Integration (Phase 2)
Deploy the weights into the VR engine (`cue_scheduler.gd`).
1.  Drop the auto-generated `priority_weights.gd` (with the dummy-coded $\beta$ constants from Step 3) into the Godot project. Treat it as a locked artifact.
2.  On every frame, track the continuous states of all objects (exact distance, exact time ignored, exact FOV angle).
3.  Discretize the continuous states into the categorical bands defined in Step 1, using the **same cutoffs** as the Phase 1 survey.
4.  Calculate `priority_score` for every object by summing its applicable $\beta$ coefficients.
5.  Normalize for thresholding: `priority_norm = priority_score / B_MAX`, where `B_MAX = B_HAZARD + B_NEAR + B_OFFSCREEN + B_IGNORED_LONG`. The state machine compares `priority_norm ∈ [0, 1]` against `ALERT_THRESHOLD` (initially 0.40) and `RELEASE_THRESHOLD` (initially 0.15). These two thresholds are pilot-tuned and frozen before the main study.

## Step 5: Sensory Budget Allocation
Manage cue limits based on priority scores. Caps are inherited from the canonical plan: `MAX_ALERTING = 1`, `MAX_GUIDING = 2`.
1.  Sort all active objects in descending order based on their `priority_score`.
2.  Tie-break: Hazard > Target > Background, then closer distance, then off-screen, then longer unattended.
3.  Iterate down the sorted list. Grant `ALERTING` to off-screen objects up to `MAX_ALERTING`; grant `GUIDING` to in-view objects up to `MAX_GUIDING`.
4.  Suppress all remaining objects to `UNDETECTED` regardless of priority, and emit a `budget_suppression` log event. They stay suppressed until a slot opens.
