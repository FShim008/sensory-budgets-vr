# Full Implementation Plan
## Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR

> **Submission target:** IEEE VR 2027 (TVCG track / full paper). Backup target: ACM SUI 2027 or IEEE VR short-paper track.
>
> **Status:** This is the canonical plan and supersedes any earlier draft. The runtime priority model is the empirical β-coefficient model documented in:
>
> - [`empirical_priority_model_study.md`](empirical_priority_model_study.md) — full methodology
> - [`empirical_priority_model_steps.md`](empirical_priority_model_steps.md) — executable checklist
> - [`empirical_priority_model_explained.md`](empirical_priority_model_explained.md) — plain-English explainer
> - [`dce_analysis_script.md`](dce_analysis_script.md) — R analysis pipeline
> - [`pre_registration_plan.md`](pre_registration_plan.md) — OSF pre-registration template
> - [`dce_vr_bridge_analysis.md`](dce_vr_bridge_analysis.md) — descriptive-validity bridge analysis
> - [`interview_protocol.md`](interview_protocol.md) — semi-structured interview script
> - [`sensitivity_analysis_plan.md`](sensitivity_analysis_plan.md) — robustness checks
>
> If anything in this document conflicts with those files, the supporting files win.

---

## 1. Research Objective

The goal is to build and evaluate a VR system that manages visual, spatial-audio, and vibrotactile feedback as **limited resources** rather than applying the same cues to every nearby object. The system runs in a dense indoor environment and assigns cues to objects according to urgency, relevance, visibility, and user attention.

The contribution is a central cue scheduler whose priority weights are not hand-tuned. They are derived from a discrete choice experiment (DCE) on a separate cohort, locked, and then evaluated in VR. The scheduler:

- ranks nearby objects using empirical priority weights (β coefficients),
- decides which objects deserve strong feedback at a given moment,
- hands guidance off between modalities as user attention changes,
- and enforces a sensory budget so too many objects do not compete for strong cues at once.

**Methodological contribution beyond the system itself:** we *validate* the DCE-derived weights against weights regressed from observed VR behavior (the **bridge analysis**, Section 12). This neutralizes the standard reviewer attack on "normative vs descriptive" priority systems by demonstrating that explicit forced-choice judgments correlate with implicit attention-allocation behavior.

---

## 2. Core Research Questions

- **RQ1.** Does priority-aware cue handoff (driven by an empirical priority model) improve awareness and task performance compared with visual-only and static multimodal feedback?
- **RQ2.** Does adding a sensory budget reduce overload and cue competition compared with adaptive handoff without budgeting?
- **RQ3.** Do different modalities naturally support different phases of interaction, such as off-screen alerting versus in-view guidance versus interaction confirmation?
- **RQ4.** *(bridge)* Do explicit normative judgments collected via DCE correlate with implicit attention-allocation patterns observed in VR behavior?

---

## 3. Main Hypotheses *(pre-registered before Phase 2)*

- **H1.** The full system reduces first-notice latency for hazards and targets compared with visual-only and static multimodal baselines.
- **H2.** The full system reduces hazard violations and improves target collection efficiency compared with the baselines.
- **H3.** The full system produces lower workload than static multimodal feedback because it suppresses unnecessary cues.
- **H4.** The sensory-budget version (D) outperforms adaptive handoff without budgeting (C) in dense scenes by reducing simultaneous cue competition.
- **H5.** *(bridge)* β coefficients estimated from VR behavior data correlate with DCE-derived β at *r* > 0.7 (Pearson, across attribute levels), supporting normative-to-descriptive transfer.

---

## 4. Platform and Hardware Lock

For the full paper, one fixed hardware/runtime combination is used for all participants.

| Component | Choice |
|---|---|
| **Headset** | **HTC VIVE Focus Vision** (standalone, integrated eye tracking) |
| Runtime | OpenXR with `XR_EXT_eye_gaze_interaction` extension |
| Engine | Godot 4.x |
| Language | GDScript |
| Interaction framework | Godot XR Tools |
| DCE survey | Laptop browser app (separate from VR) |

### Why VIVE Focus Vision

Earlier drafts treated head direction as an attention proxy. The VIVE Focus Vision provides **integrated eye tracking** at ≥90 Hz, accessible through the standard OpenXR eye-gaze extension. We therefore use **gaze direction** as the primary attention signal, with head direction retained as a fallback if the eye-gaze tracker drops.

Implications:
- The first-notice metric is operationalised with gaze, not head, dwell.
- The Goldilocks-Zoning-style attention map (Ilo et al. 2024) is now feasible if we add it as a future direction.
- Reviewers who would have written *"head direction is a poor attention proxy"* lose that attack.

---

## 5. Two-and-a-Half-Phase Study Architecture

### Phase 1 — Empirical Priority Elicitation
A laptop-based DCE elicits which object properties participants believe should determine system priority. Conditional logistic regression on the choice data yields β coefficients per attribute level. Phase 1 runs on a **separate cohort** from the VR study.

### Phase 2 — Main 4-Condition VR System Evaluation
The Phase-1 β coefficients are frozen into `priority_weights.gd` as compile-time constants. The within-subjects 4-condition VR study (A/B/C/D) is then executed across **two environments** (workshop + kitchen). **No coefficient retuning is permitted between Phase 1 and Phase 2.** Pre-registration on OSF is filed before Phase 2 data collection begins (see [`pre_registration_plan.md`](pre_registration_plan.md)).

### Phase 2.5 — Descriptive-Validity Bridge
After Phase 2 data is collected, a *post-hoc* analysis estimates a second set of β coefficients **from the VR behavior data itself** (e.g., which objects participants gaze-fixated first under controlled spawns). Comparison of DCE-β against behavior-β tests whether explicit normative judgments align with implicit attention dynamics. Methodology is in [`dce_vr_bridge_analysis.md`](dce_vr_bridge_analysis.md).

The bridge analysis is **descriptive only**, not used to retune the runtime. Its purpose is paper-defensive.

---

## 6. Experimental Environments

**Two dense indoor environments** are used to support generalizability claims. Each environment is procedurally built at runtime so layouts are reproducible across participants.

### 6.1 Workshop *(primary)*
6m × 6m workshop-lab hybrid with central workbench, tool cart, storage divider, corner table, north and east wall shelves, ceiling lights, and a start marker. Furniture creates real occlusion and sightline breaks.

### 6.2 Kitchen *(generalization)*
6m × 6m galley kitchen with central island, refrigerator, stove + range hood, sink/counter run, upper cabinets, ceiling lights, and a start marker. Same procedural-build philosophy. Different furniture geometry produces different occlusion patterns.

### Counterbalancing across environments
Each participant sees **both environments** during the session. Environment-by-condition assignment is counterbalanced via a 4×2 Latin square (8 cells), so order effects of environment do not confound condition effects. Participants 1–8 → cell 0, 9–16 → cell 1, etc.

### Object classes (both environments)
- **Hazard** — workshop: hot stove, exposed wire, spinning tool; kitchen: hot stove burner, knife block, broken glass
- **Target** — workshop: tools to collect; kitchen: ingredients to gather
- **Background** — clutter (mugs, books, decorative items)

### Scene design rules
- Total objects visible: **12** (moderate clutter) or **24** (high clutter). The high-density level approximates the upper end of "dense indoor" reported by Yun et al. (2024) so the budget mechanism is exposed to meaningful overload.
- Active task targets per trial: **5**
- Hazards per trial: **3**
- Background fills the remainder
- The first hazard and the first target start **behind the player** (off-screen)
- Object placement uses controlled per-condition seeds (4 moderate seeds × 4 high seeds) so layouts are reproducible but not repeated within a participant

---

## 7. Task Design

**Workshop task:** find and collect 5 target tools while avoiding 3 hazardous zones in a cluttered indoor scene.

**Kitchen task:** find and collect 5 ingredients while avoiding 3 hazards in a cluttered indoor scene.

The two tasks are intentionally isomorphic (same find-and-collect-while-avoiding structure). The variation is purely environmental (occlusion, clutter style, semantic context). This isolates "does the scheduler still help in a different physical layout?" without confounding with task structure.

**Trial difficulty:** each (condition × environment) combination includes one moderate-clutter trial and one high-clutter trial.
4 conditions × 2 environments × 2 trials = **16 measured trials per participant**.

---

## 8. System Architecture

### 8.1 Main Components

#### A. SemanticObject — `baseline_object.gd` attached via `BaselineObject.tscn`
- semantic class (Hazard / Target / Background)
- activation radius
- current state (Undetected / Alerting / Guiding / Confirming)
- current priority score and normalized score
- visibility, gaze, and attention timers
- audio + haptic + visual rendering
- hazard danger zone (Hazard only)

#### B. PlayerContext singleton — `player_context.gd`
- camera position and forward vector
- **eye-gaze position and forward vector** *(new — VIVE Focus Vision)*
- left/right controller positions
- FOV check (45° half-angle cone via dot ≥ 0.7) using **gaze, with head fallback**
- nearest-hand distance to a point

#### C. CueScheduler singleton — `cue_scheduler.gd` *(the contribution)*
- runs every physics frame
- discretizes each object's continuous state into the Phase-0 categorical bands
- computes `priority_score` per object using the empirical β coefficients (Section 11.1)
- ranks objects and applies the sensory budget
- updates each object's `proposed_state`
- logs scheduler decisions and budget suppressions

#### D. ExperimentManager — `game_manager.gd`
- Latin-square condition × environment order from participant number
- procedural environment build (workshop or kitchen)
- per-trial seeded object spawn
- score and violation tracking
- tutorial + practice-trial flow
- NASA-TLX pause workflow between condition blocks
- post-session interview launcher

#### E. PriorityWeights — `priority_weights.gd` *(Phase 1 output, locked)*
- compile-time `const` β values exported from R
- regenerated only when the Phase 1 dataset changes
- treated as a locked artifact during Phase 2

#### F. EnvironmentBuilder — `environments/*.gd` *(new)*
- `workshop_environment.gd` — original procedural workshop
- `kitchen_environment.gd` — galley kitchen variant
- both expose `build(parent_node, room_center)` and `define_spawn_zones()` so `game_manager.gd` is environment-agnostic

---

## 9. Phase 0: Priority-Factor Definition

All priority factors are defined as **categorical bands** so that the elicitation study and the runtime system score states identically.

| Attribute | Levels | Reference (= 0) |
|---|---|---|
| `semantic_class` | Hazard, Target, Background | **Background** |
| `distance_band` | Near (< 1.5 m), Medium (1.5–3.5 m), Far (> 3.5 m) | **Far** |
| `visibility` | Off-screen, In-view | **In-view** |
| `unattended_status` | Just appeared (< 2 s), Ignored briefly (2–10 s), Ignored long (> 10 s) | **Just appeared** |

> `interaction_readiness` is **engineering-only** and does not appear in the priority score. It is used solely to gate the Guiding → Confirming transition (hand within 0.45 m, or sustained gaze attention for 300 ms).

Cutoff values are subjected to a sensitivity analysis (see Section 13) — we report whether ±20% perturbation of any cutoff flips the main conclusions.

---

## 10. Phase 1: Empirical Priority Elicitation (DCE)

**Objective:** estimate the relative importance of semantic class, distance, visibility, and unattended status using repeated forced-choice judgments.

### Method
- Blocked, **D-efficient fractional factorial design** generated using the [`idefix`](https://cran.r-project.org/package=idefix) R package.
- 20–24 forced-choice tasks per participant.
- 1 attention-check task with an obviously dominant option.
- 2 repeated tasks for consistency filtering.
- Random task order.

### Participants
- **Target:** 60 participants.
- **Minimum valid post-exclusion:** 50.
- Recruit separately from the Phase 2 VR cohort *(no participant runs both phases).*

### Exclusion rules
Drop and replace participants who:
- fail the attention check
- give different answers on both repeated items
- complete in implausibly short time (< 2 minutes)
- abandon mid-survey

### Analysis
- **Conditional logistic regression** (`clogit` in R), one stratum per choice task.
- **Cluster-robust standard errors** at the participant level.
- Reference levels: Background, Far, In-view, Just appeared.
- **Robustness check:** re-fit as a mixed-effects logit (random intercept per participant) and confirm β stability.
- Coefficients with p > 0.05 are still loaded into the runtime as their estimated values; the paper reports CIs and flags any non-significant level explicitly.

### Outputs
- Seven β coefficients (`Hazard`, `Target`, `Near`, `Medium`, `Off-screen`, `Ignored brief`, `Ignored long`)
- 95% confidence intervals per coefficient
- Model concordance (c-index), AIC, log-likelihood ratio test vs intercept-only
- An auto-generated `priority_weights.gd` file dropped into the Godot project

---

## 11. Scheduler Logic

### 11.1 Empirical Priority Score *(replaces any earlier heuristic)*

For each object, on every physics frame, the scheduler:

1. Reads continuous state (distance, gaze-FOV, time since last gaze fixation).
2. Discretizes into the Phase-0 bands defined in Section 9.
3. Sums the corresponding β values:

```text
priority_score =
    β_hazard         * I(class == Hazard) +
    β_target         * I(class == Target) +
    β_near           * I(distance_band == Near) +
    β_medium         * I(distance_band == Medium) +
    β_offscreen      * I(visibility == Off-screen) +
    β_ignored_brief  * I(unattended_status == Ignored briefly) +
    β_ignored_long   * I(unattended_status == Ignored long)
```

Reference levels (Background, Far, In-view, Just appeared) contribute 0.

#### Normalization for thresholding

```text
priority_norm = priority_score / β_max
β_max         = β_hazard + β_near + β_offscreen + β_ignored_long
```

### 11.2 State Model (per object)

| State | Behavior |
|---|---|
| **Undetected** | no active cues |
| **Alerting** | urgent and off-screen → directional audio + lateralized haptics |
| **Guiding** | in view but no interaction → visual highlight + softened audio |
| **Confirming** | active interaction → minimal confirmation |

### 11.3 Transition Rules

#### Entry
- **Undetected → Alerting:** `priority_norm > ALERT_THRESHOLD` AND object off-screen, sustained ≥ 200 ms
- **Alerting → Guiding:** object enters gaze-FOV (cos > 0.7) AND in-FOV gaze-dwell ≥ 150 ms
- **Guiding → Alerting:** object exits gaze-FOV before interaction begins
- **Guiding → Confirming:** in-FOV gaze-dwell ≥ 300 ms, OR nearest-hand distance ≤ 0.45 m

#### Exit
- **Confirming → Undetected:** interaction ends, OR `priority_norm < RELEASE_THRESHOLD` for 300 ms
- **Guiding → Undetected:** `priority_norm < RELEASE_THRESHOLD`, OR object no longer relevant
- **Alerting → Undetected:** `priority_norm < RELEASE_THRESHOLD`, OR a higher-priority object preempts the budget slot

#### Stability
- `ALERT_THRESHOLD ≠ RELEASE_THRESHOLD` (hysteresis required).
- Initial values to lock during pilot: `ALERT_THRESHOLD = 0.40`, `RELEASE_THRESHOLD = 0.15`.
- 300 ms cooldown after leaving Confirming/Guiding/Alerting toward Undetected to prevent flicker.

#### Justification of dwell timings
Dwell thresholds are anchored in eye-tracking and attention literature:
- **150 ms** (Alerting → Guiding): canonical fixation-onset threshold (Salvucci & Goldberg 2000). Below this, the signal is dominated by saccades rather than fixations.
- **200 ms** (Undetected → Alerting): longer than fixation onset, filters transient attention shifts; aligns with the "useful field of view" attentional dwell reported by Henderson (2003).
- **300 ms** (Guiding → Confirming, and Undetected cooldown): matches the empirical attentional-engagement threshold for gaze-driven interactions (Hyrskykari et al. 2003) and the typical "dwell click" interval in gaze-typing systems (Majaranta & Räihä 2002).

### 11.4 Sensory Budget *(Condition D only)*

| Channel | Cap | Rationale |
|---|---|---|
| Alerting | **1** | Bronkhorst (2015) — humans can localize ≥ 2 simultaneous spatially-separated sources, but localization accuracy drops sharply when more than one informative source competes for attention. Cap at 1 to maximize directional confidence on the single off-screen alert. |
| Guiding | **2** | Pylyshyn & Storm (1988) and follow-up multiple-object-tracking work — humans reliably track ~4 in-view objects, but with semantic depth (color/shape distinction) we treat 2 as the comfortable concurrent highlight limit before the user must serially scan. |

Tie-breaking order: Hazard > Target > Background, then `priority_score`, then closer distance, then off-screen, then longer unattended. **Cap values are sensitivity-tested** (Section 13).

---

## 12. The Bridge Analysis (Phase 2.5)

The single biggest reviewer attack on this work is: *"DCE explicit forced-choice judgments and implicit VR attention-allocation behavior are different psychological constructs. You cannot assume one substitutes for the other."*

The bridge analysis is the defense.

### What gets measured
For each Phase-2 trial we already log object position, gaze direction, time-of-first-fixation, and time-of-grab. From the moment a trial starts we observe which object the participant gaze-fixates **first** as a function of every spawn-time attribute combination.

### What gets fitted
A **second** conditional logit model is fitted, but the "choice" is now *first gaze fixation* rather than survey selection. The strata are spawn instants (each instant has the active object set and their attributes); the dependent variable is which object got fixated first.

```text
P(object i is fixated first | spawn set) ∝ exp(β_VR · attributes_i)
```

This produces a parallel set of seven **behavior-derived β** coefficients from the VR data alone.

### What gets compared
1. **Pearson correlation** between the seven DCE-β and seven behavior-β (target r > 0.7, H5).
2. **Bland-Altman style scatter plot** with diagonal of equality.
3. **Sign-agreement test** — do all seven coefficients have the same sign?

### What this lets the paper claim
> *"Normative judgments collected via DCE align with attention-allocation behavior measured in VR (r = X, 95% CI [Y, Z]). This supports the use of DCE-derived weights as a runtime priority basis."*

If r ≤ 0.7, the paper still gets to claim the scheduler beats the baselines, but with a calibrated honest discussion of the gap.

Full methodology: [`dce_vr_bridge_analysis.md`](dce_vr_bridge_analysis.md).

---

## 13. Sensitivity Analysis

The plan asserts several parameter values: cutoffs (1.5/3.5 m, 2/10 s), thresholds (0.40, 0.15), budget caps (1/2). Each is justified but each is also a free parameter a reviewer can attack.

For the paper, we **report a sensitivity analysis** that perturbs each parameter ±20% and re-runs the primary analyses on the same logged data. The expectation is that the main D-vs-baselines effects survive the perturbation. Any parameter whose ±20% perturbation flips a result is explicitly reported as a fragile design choice.

Full plan: [`sensitivity_analysis_plan.md`](sensitivity_analysis_plan.md).

---

## 14. Experimental Conditions (Phase 2)

| Condition | Description |
|---|---|
| **A — Visual Only** | proximity-based visual highlighting only; no audio, no haptics, no scheduler, no state machine, no budget |
| **B — Static Trimodal** | all nearby objects receive visual + audio + haptic cues; distance controls intensity; no semantic prioritization, no state machine, no budget. Background must still receive all three modalities. |
| **C — Adaptive, No Budget** | full 4-state handoff; empirical priority score drives transitions; modality handoff active; **no sensory budget** |
| **D — Full Priority-Aware Cue Handoff** *(proposed system)* | full 4-state handoff; empirical priority score; semantic prioritization; **sensory budget enabled** |

### 14.1 Comparison framing in the paper

To pre-empt the *"baselines are strawmen"* critique, the paper explicitly frames each baseline against a body of literature:

- **A** maps to "default Unity/Godot proximity-glow systems" — what most VR apps ship.
- **B** maps to "the static multimodal stack" referenced by Hu et al. 2025 (proximity-driven multimodal feedback for moving-target selection).
- **C** isolates whether the priority *model* matters absent the budget — a direct ablation in the spirit of context-aware adaptation (Davari & Bowman 2024).
- **D** is the proposed system.

The Audio Cone (Wu et al. 2024) and Goldilocks Zoning (Ilo et al. 2024) are framed as **complementary, not competing**:

- **Audio Cone** answers *how* to render directional audio for an alert. The scheduler decides *whether* an object earns an alert at all; Audio Cone could be the rendering backend inside the Alerting state.
- **Goldilocks Zoning** answers *where* in the visual field to place a notification given recent gaze attention. The scheduler decides *which object* earns a notification given the budget; a combined system could feed scheduler-selected objects into a Goldilocks placement layer.

Both compositions are future work and are flagged as such in the Discussion.

---

## 15. Experimental Design (Phase 2)

**Within-subjects design.** Each participant experiences all four conditions across **both environments**.

### Counterbalancing
**Latin square 8×8** for ordering of (condition × environment) cells. Participants 1–8 → row 0, 9–16 → row 1, …, 33–40 → row 4 (cycled by `% 5`). For 36–40 participants this gives near-balanced counterbalancing.

### Sample size
- **Target:** 40 participants.
- **Minimum valid post-exclusion:** 36.
- *Power note:* Power analysis (G*Power, repeated-measures ANOVA, 4 levels, α = 0.05, ρ = 0.6) gives ~90% power to detect medium effects (η² ≈ 0.06) at N = 36.

### Session flow
1. Consent and screening
2. Headset fit, eye-tracker calibration, IPD adjustment
3. **Tutorial** *(in-VR)*
4. **Practice trial** *(easier moderate-clutter trial in workshop, Condition B)*
5. 4 condition blocks × 2 environments = 8 trial pairs
6. Post-condition NASA-TLX
7. Final IPQ + VRSQ + comparison questions
8. **Semi-structured interview (~20 min)** *(see [`interview_protocol.md`](interview_protocol.md))*
9. Debrief

### Per-condition flow
- 1-minute tutorial refresh
- 1 practice mini-trial if needed
- 2 recorded trials *(moderate clutter, high clutter)*, randomly ordered

> **Total:** 4 conditions × 2 environments × 2 trials = **16 measured trials per participant**, ~75–90 minutes total session.

---

## 16. Metrics

### 16.1 Objective Metrics

#### Performance
- task completion time
- target collection time
- number of targets collected
- missed targets

#### Safety / awareness
- hazard grab violations *(severe)*
- hazard proximity violations *(body/hand into 0.6 m sphere)*
- minimum distance to hazard
- **first-gaze-fixation latency** for hazards
- **first-gaze-fixation latency** for targets
- missed hazards

#### Search behavior
- head + eye rotation magnitude
- path length (head + controllers)
- **gaze entropy** *(Shannon entropy of gaze fixations across the spawn-zone grid)*
- time spent looking for next target
- number of unnecessary revisits

#### Scheduler behavior
- number of state transitions per object
- time spent in each state
- simultaneous active cue count
- number of cue handoffs
- number of budget suppressions
- number of false alerts on low-priority objects

#### Interaction quality
- time from first gaze fixation to interaction
- number of grab errors
- confirmation-trigger timing

### 16.2 Subjective Metrics

#### Required
- **NASA-TLX** — workload, after each condition block
- **IPQ** — presence, end of session
- **VRSQ** — cybersickness, mid and end of session

#### Custom short ratings (5-pt Likert, after each condition)
- clarity of feedback
- perceived helpfulness
- annoyance / distraction

### 16.3 Qualitative
- **Semi-structured interview** (~20 min) coded thematically — see [`interview_protocol.md`](interview_protocol.md).

---

## 17. Logging Plan

### Continuous (10 Hz, while a trial is recording)
- timestamp
- head position and forward vector
- **gaze position and forward vector**
- left and right controller positions
- per-object: `id, semantic_type, state, priority_score, priority_norm, distance_band, unattended_band, in_fov, time_in_fov, time_in_gaze, unattended_time, active_cues[], min_distance`

### Event log (`events.jsonl`)
- `recording_started` / `recording_stopped`
- `priority_weights_loaded`
- `first_noticed` *(first 150 ms gaze dwell)*
- `state_transition`
- `cue_handoff`
- `budget_suppression`
- `hazard_proximity_violation`
- `hazard_grab_violation`
- `target_collected`
- `object_grabbed`
- `interaction_start` / `interaction_end`
- `eye_tracker_status` *(every 5 s — tracking confidence)*

### Trial summary CSV *(one row per trial)*
`participant_id, session_id, environment, condition, trial_kind, targets_collected, hazard_grab_violations, proximity_violations, completion_time`

---

## 18. Statistical Analysis Plan *(pre-registered)*

Pre-registered analysis is locked on OSF before Phase 2 data collection (see [`pre_registration_plan.md`](pre_registration_plan.md)).

### Primary comparisons
- D vs A
- D vs B
- D vs C

### Methods
- **Linear mixed-effects models** (`lmer` in R) with random intercepts for participant and environment.
- Fixed effects: condition (4 levels), clutter (2 levels), and their interaction.
- Post-hoc: estimated marginal means with Tukey correction.
- Effect sizes: η²p for ANOVA-style summaries; Cohen's d for pairwise contrasts.
- **Bayesian sanity check** (`brms` in R) on the headline D-vs-C contrast, reporting Bayes factor and 95% credible interval.
- **Equivalence test** (TOST) on any non-significant comparison the paper depends on, to distinguish "no effect found" from "no effect exists."

### Bridge analysis (descriptive, separate)
- Pearson correlation between DCE-β and behavior-β (Section 12).

### Sensitivity analysis (descriptive, separate)
- Re-run primary analyses under ±20% parameter perturbation (Section 13).

### Main dependent variables
- first-gaze-fixation latency (hazards, targets — separately)
- hazard violations (grab + proximity, summed)
- completion time
- NASA-TLX (composite + subscales)
- simultaneous active cue count
- missed hazards

---

## 19. Godot Implementation Roadmap

| Stage | Description | Status |
|---|---|---|
| 1 | Core Prototype | ✅ done |
| 2 | Trimodal Baseline | ✅ done |
| 3 | Scheduler Scaffold | ✅ done |
| 4 | Sensory Budget | ✅ done |
| 5 | Empirical Refactor | ✅ done |
| 6 | DCE App | ✅ skeleton |
| 7 | DCE Analysis & Lock | ⏳ awaits Phase 1 data |
| 8 | **Eye Tracking Integration** | ⏳ in progress (this plan) |
| 9 | **Second Environment (Kitchen)** | ⏳ in progress |
| 10 | **Tutorial + Practice** | ⏳ pending |
| 11 | Pilot Testing | ⏳ pending |
| 12 | **Pre-registration filing** | ⏳ before Phase 2 |
| 13 | Phase 1 (DCE) data collection | ⏳ pending |
| 14 | Phase 2 (VR) main study | ⏳ pending |
| 15 | **Bridge analysis + sensitivity + interviews** | ⏳ pending |
| 16 | Paper writing + IEEE VR submission | ⏳ pending |

### Stage 8 — Eye Tracking
- Use OpenXR `XR_EXT_eye_gaze_interaction` extension on VIVE Focus Vision.
- `PlayerContext.get_gaze_position()` and `get_gaze_forward()` return eye-derived gaze; `is_in_fov()` switches to gaze-based check.
- Head-direction values remain logged in parallel for fallback and calibration validation.
- Calibration step added at session start; if calibration confidence drops below threshold, the trial is flagged.

### Stage 9 — Second Environment
- New folder `xr-class-project/environments/`.
- `workshop_environment.gd` (refactor of existing `_build_room`) and `kitchen_environment.gd` (new).
- `game_manager.gd` resolves which environment to load from the participant's Latin-square row.

### Stage 10 — Tutorial + Practice
- `xr-class-project/tutorial/tutorial_scene.tscn` — short in-VR walkthrough.
- "Press the right grip to grab — try this hammer."
- "Hazards are red and pulse — look at the one behind you."
- "When you've collected all 5 tools, the trial ends."
- 1 practice trial in moderate-clutter Condition B before the recorded trials begin.

### Stage 12 — Pre-registration
- File on OSF (`pre_registration_plan.md` is the source of truth). Lock hypotheses, predictors, exclusion rules, primary outcomes, and analysis methods. Keep the locked timestamp.

### Stage 15 — Bridge + Sensitivity + Interviews
- Bridge analysis in R (`analysis/bridge_analysis.R` to be written).
- Sensitivity analysis in R (`analysis/sensitivity.R` to be written) — re-runs LMMs under perturbed parameters.
- Interview thematic coding in NVivo or open-source equivalent.

---

## 20. IEEE VR 2027 Submission Timeline

| Date | Milestone |
|---|---|
| **2026-05** | Eye tracking integration; second environment; tutorial scene; pilot internal (this month) |
| **2026-06** | IRB approval, Phase 1 design generation in R, OSF pre-registration of Phase 2 |
| **2026-07** | **Phase 1 data collection** (N=50–60 in 4–6 weeks) |
| **2026-08** | Phase 1 analysis, lock β, regenerate `priority_weights.gd`, internal pilot of full Phase 2 |
| **2026-09** | **Phase 2 data collection** (N=36–40 across ~4 weeks at ~2 hr/participant slot) |
| **2026-09** late | Bridge analysis, sensitivity analysis, interview coding |
| **2026-10** | Paper writing |
| **2026-10** *(IEEE VR 2027 deadline approx.)* | **Submit** |
| **2026-12 / 2027-01** | Reviews / rebuttal |
| **2027-03 / 2027-04** | Conference if accepted |

This is tight. Slippage of more than 2 weeks at any step pushes us to the IEEE VR 2027 short-paper deadline (typically 2 months after the full-paper deadline) or to ACM SUI 2027.

---

## 21. Validation Checklist Before Phase 2

- [ ] β coefficients loaded from a versioned `priority_weights.gd` exported from R
- [ ] OSF pre-registration filed and timestamp captured
- [ ] Eye-tracker calibration step runs at session start and writes confidence to log
- [ ] `priority_norm` stays within [0, 1]
- [ ] Both environments build cleanly with 12 / 18 objects, no overlap fallback
- [ ] Tutorial + practice flow runs end-to-end
- [ ] No state flicker at boundaries (verified with pilot logs)
- [ ] Hazard cue reliably wins over background cue
- [ ] Budget suppression fires correctly under high-density scenes
- [ ] All four conditions run from the same task logic in both environments
- [ ] Logging captures gaze + head + controllers + per-object attributes at 10 Hz
- [ ] Headset performance stays stable in 18-object trials (no dropped frames)
- [ ] Interview protocol is rehearsed; recording consent flow is clear
- [ ] Sensitivity analysis script runs end-to-end on pilot data
- [ ] Bridge analysis script runs end-to-end on pilot data

---

## 22. Critical Design Decisions (Locked)

| Decision | Locked value |
|---|---|
| Headset / runtime | **HTC VIVE Focus Vision + OpenXR + eye tracking** |
| Attention proxy | **Gaze direction (eye-tracker derived)**, head-direction fallback |
| Priority model | Empirical β from Phase 1 *(this plan)* |
| Band cutoffs | 1.5 / 3.5 m distance, 2 / 10 s unattended |
| Budget caps | `ALERTING = 1`, `GUIDING = 2` |
| Transition thresholds | `ALERT = 0.40`, `RELEASE = 0.15` *(locked after pilot)* |
| Conditions | A / B / C / D as defined in Section 14 |
| Environments | Workshop + Kitchen |
| Trials per condition × env | 2 *(moderate + high)* |
| Sample size — Phase 1 | Target 60, minimum 50 valid |
| Sample size — Phase 2 | Target 40, minimum 36 valid |
| Questionnaires | NASA-TLX, IPQ, VRSQ + custom Likert |
| Statistical analysis | Pre-registered LMM + Bayesian sanity check + TOST |
| Bridge analysis | clogit on first-gaze-fixation, Pearson r vs DCE-β |
| Sensitivity analysis | ±20% perturbation of cutoffs, thresholds, caps |

---

## 23. Final Assessment

The contribution is **not** a universal urgency formula. The contribution is:

1. A **normative priority model** derived from human judgments *(Phase 1 DCE, N=50–60).*
2. A **scheduler that locks those weights before the main study** *(Phase 2, pre-registered on OSF).*
3. A **descriptive-validity bridge** showing that explicit DCE judgments correlate with implicit VR attention-allocation behavior *(Phase 2.5).*
4. A **controlled comparison** showing that the empirically-grounded scheduler improves behavior and reduces workload relative to simpler baselines, **across two environments**, with **eye-tracking-grounded attention metrics** *(Phase 2 main results).*
5. **Sensitivity-tested conclusions** — main findings hold under ±20% parameter perturbation.
6. **Qualitative depth** — semi-structured interviews explain the *why* behind the quantitative effects.

This is the version of the paper that is competitive at IEEE VR / TVCG. Skipping any of items 3, 4, 5, or 6 weakens the submission.
