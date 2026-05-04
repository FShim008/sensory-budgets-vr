# Empirical Priority Model for the Intelligent VR Cue Scheduler

## 1. Goal

The purpose of this formative study is to derive a **data-driven priority model** for cue allocation in dense indoor VR. The output of this study is a **locked runtime priority function** that the cue scheduler uses to decide which objects receive limited feedback slots.

This gives the scheduler a principled foundation rather than relying on arbitrary, hand-tuned weights. 

---

## 2. Study Architecture

The study has **two stages**:

### Phase 1 — Normative Priority Elicitation
A laptop-based discrete choice study estimates which object properties participants believe should determine system priority.

### Phase 2 — Main System Evaluation
The locked Phase 1 priority model is integrated into the cue scheduler and evaluated in the full 4-condition experiment, confirming that an empirically weighted sensory budget outperforms naive, static feedback baselines.

---

## 3. Phase 0: Attribute and Level Definition

To keep the elicitation study and runtime system fully aligned, all priority factors are defined as **categorical bands**, and the runtime scheduler discretizes the live scene state into those same bands. This removes the mismatch between discrete elicitation and continuous runtime scoring. 

### Final formative attributes

#### A. `semantic_class`
* `Hazard`
* `Target`
* `Background`

*(Note: For the current project, Target is treated as task-relevant by definition. Collapsing task relevance into semantic class is acceptable because the task structure is fixed.)*

#### B. `distance_band`
* `Near` = `< 1.5 m`
* `Medium` = `1.5–3.5 m`
* `Far` = `> 3.5 m`

#### C. `visibility`
* `In-view`
* `Off-screen`

#### D. `unattended_status`
* `Just appeared` = `< 2 s`
* `Ignored briefly` = `2–10 s`
* `Ignored long` = `> 10 s`

#### Engineering-only factor
`interaction_readiness` is **not** included in the formative priority model. It remains an engineering transition variable used only for the **Guiding → Confirming** handoff in the runtime system. 

---

## 4. Phase 1: Normative Priority Elicitation

### Objective
Estimate the relative importance of semantic class, distance, visibility, and unattended status using repeated forced-choice judgments.

### Method
A **blocked discrete choice experiment (DCE)** is run on a **laptop browser app** (committed: laptop, not phone, so all participants face an identical visual layout). Each task presents two hypothetical object profiles and asks:

> **Which object should the system alert you about first?**

### Example pair
* Object A: Hazard, Far, Off-screen, Ignored long
* Object B: Target, Near, In-view, Just appeared

Participants must choose one.

### Participants
* **Sample size**: **Target 60. Minimum valid post-exclusion 50.** This is a deliberate increase from the earlier 24–30 plan to tighten β confidence intervals and improve the chance that all seven coefficients reach p < 0.05 — necessary for the IEEE VR submission target.
* Recruit a **separate cohort** from the Phase 2 VR study — no participant runs both phases.

### Design
* **D-efficient blocked fractional factorial design**, generated using the `idefix` R package (or `support.CEs` / `AlgDesign` as alternatives). Each block contains 20–24 pairwise tasks, balanced across attribute levels and minimizing correlation among attributes.
* 20–24 pairwise tasks per participant
* randomized task order
* 2 repeated tasks for consistency checking
* 1 explicit attention-check item (a profile pair where one side is dominant on every attribute)

### Exclusion rules
Exclude and replace participants who:
* fail the attention-check item
* flip on both repeated items (poor consistency)
* complete the survey in < 2 minutes (implausibly fast)
* abandon mid-survey or produce unusable data due to technical issues

### Analysis

Use a **conditional logit model with participant-level clustering**, plus a **mixed-logit robustness re-fit**.

The goal is to estimate the contribution of each categorical level to the probability that an object is chosen as the priority object.
Use **dummy-coded coefficients**, not ordinal numeric codes.

**Recommended reference levels:**
* `Background`
* `Far`
* `In-view`
* `Just appeared`

**Runtime-relevant coefficient form:**
The Phase 1 model should estimate coefficients like:

```text
priority_score =
  β_hazard * I(hazard) +
  β_target * I(target) +
  β_near * I(near) +
  β_medium * I(medium) +
  β_offscreen * I(offscreen) +
  β_ignored_brief * I(ignored_brief) +
  β_ignored_long * I(ignored_long)
```

This is the form the runtime scheduler uses (Section 5).

### Handling non-significant coefficients

If a coefficient's p-value exceeds 0.05 or its 95% CI crosses 0:
* **Keep** the estimated value as-is in the runtime — do not zero it out, do not refit on a reduced model.
* **Flag** the coefficient in the paper alongside its CI; report which factors lacked statistical significance.
* If two coefficients within the same attribute are non-significant (e.g., both `Near` and `Medium`), note that distance-band did not exert a measurable effect, and discuss whether the runtime should still expose distance as a tie-breaker (Section 8.4 of the canonical plan).

The robustness re-fit (mixed-logit with random intercept per participant) is reported as a sanity check; β values are taken from the clogit fit unless robustness fails dramatically.

---

## 5. Locking the Runtime Scheduler

After Phase 1 is complete, the scheduler is frozen **before** the main Phase 2 system study.
That means no post hoc coefficient tuning on evaluation data.

### Runtime implementation rule
The live scheduler must discretize continuous scene state into the exact same levels used in Phase 1:
* distance → Near / Medium / Far
* visibility → In-view / Off-screen
* unattended duration → Just appeared / Ignored briefly / Ignored long

Then it computes the score with the **dummy-coded Phase 1 coefficients**, not ordinal numeric multipliers.

**Example runtime pseudocode:**
```gdscript
var priority_score = 0.0

if obj.semantic_class == HAZARD:
    priority_score += B_HAZARD
elif obj.semantic_class == TARGET:
    priority_score += B_TARGET
# background is reference level

if distance < 1.5:
    priority_score += B_NEAR
elif distance < 3.5:
    priority_score += B_MEDIUM
# far is reference level

if is_offscreen:
    priority_score += B_OFFSCREEN

if unattended_time >= 10.0:
    priority_score += B_IGNORED_LONG
elif unattended_time >= 2.0:
    priority_score += B_IGNORED_BRIEF
# just appeared is reference level
```

### Mapping the score to the existing thresholds

The state machine in `baseline_object.gd` was originally written against an urgency in [0, 1]. The empirical `priority_score` is in arbitrary β-units. To preserve the existing threshold logic, normalize:

```gdscript
const B_MAX = B_HAZARD + B_NEAR + B_OFFSCREEN + B_IGNORED_LONG  # max possible sum
priority_norm = priority_score / B_MAX                          # priority_norm ∈ [0, 1]
```

Compare `priority_norm` against `ALERT_THRESHOLD = 0.40` and `RELEASE_THRESHOLD = 0.15` (initial values, locked after pilot). The hysteresis, dwell, and cooldown timings (200 / 150 / 300 / 300 ms) are unchanged from the canonical plan.

### Sensory budget caps

The budget caps applied in Condition D are inherited from the canonical plan:

| Channel  | Cap | Rationale |
|---|---|---|
| Alerting | 1 | Single dominant directional source; humans reliably resolve one off-screen audio source. |
| Guiding  | 2 | Two concurrent in-view highlighted items remain trackable. |

Tie-breaking order (when more objects qualify than slots): Hazard > Target > Background, then `priority_score`, then closer distance, then off-screen, then longer unattended.

---

## 6. Relationship to the Main 4-Condition Study (Phase 2)

Once the priority model is frozen, it becomes the selection logic used in VR:
* **Condition C**: Adaptive handoff without budget
* **Condition D**: Full priority-aware cue handoff with budget

The rest of the main implementation plan remains unchanged:
* same four conditions
* same dense indoor workshop
* same hazard/target/background logic
* same workload and performance metrics

---

## 7. Sequence of Events

**Week 1**
* finalize categorical attributes and DCE design
* launch Phase 1 survey

**Week 2**
* analyze Phase 1 and extract dummy-coded coefficients
* lock Phase 1 coefficients into `cue_scheduler.gd`
* freeze scheduler logic

**Weeks 3–5**
* run the full 4-condition main system evaluation (Phase 2)

---

## 8. Final Reviewer-Facing Position

The contribution is **not** that you discovered a universal urgency equation.
The contribution is that you:

1. derived a **normative priority model** from human judgments,
2. froze the resulting scheduler before the main study, and
3. tested whether that empirically grounded scheduler improves behavior and workload relative to simpler baselines.
