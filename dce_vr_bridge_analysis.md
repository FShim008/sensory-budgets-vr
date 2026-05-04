# DCE → VR Bridge Analysis

This document specifies the **descriptive-validity bridge** between Phase 1 (DCE laptop survey) and Phase 2 (VR study). Its goal is to neutralise the most likely reviewer attack on this work:

> *"Forced-choice judgments on a laptop and implicit attention allocation in VR are different psychological constructs. You cannot assume the former substitutes for the latter."*

The bridge analysis estimates a parallel set of β coefficients **from observed VR behavior**, and compares them to the DCE-derived β. High agreement supports normative-to-descriptive transfer; low agreement is honestly reported and discussed.

The bridge analysis is **descriptive**. It is not used to retune `priority_weights.gd`. The runtime weights remain locked between Phase 1 and Phase 2.

---

## 0. Methodological backbone

The bridge analysis is a **stated-preference vs revealed-preference** comparison in the formal sense of Hensher, Rose & Greene (2015), "Applied Choice Analysis," Ch. 21. Phase 1 elicits *stated* priorities (forced-choice judgments). Phase 2 reveals *implicit* priorities (which object a participant gaze-fixated first). Both are estimated under the same random-utility framework (Train 2009, Ch. 3); convergence of β across modes supports validity of the runtime weights.

## 1. The Idea in One Paragraph

In Phase 1, participants pick which of two profiles "should be alerted first." The clogit fit on those picks gives β_DCE: a 7-vector of normative attribute weights.

In Phase 2, every time a new spawn batch begins (start of trial; or a new object becomes available mid-trial) we know which objects exist and what their attribute profile is. We log which object each participant **gaze-fixates first**. That choice is implicit, attention-driven, and behavioral. A clogit fit on those first-fixations gives β_VR: a 7-vector of descriptive attribute weights estimated from the same attribute structure.

If β_DCE and β_VR correlate strongly, the paper claims that explicit normative judgments transfer to implicit behavior. That is the bridge.

---

## 2. Required Logging *(already in `data_logger.gd` after the empirical refactor)*

For each Phase-2 trial we already log:

- per object: `id, semantic_type, distance_band, unattended_band, in_fov, time_in_fov, time_in_gaze`
- per frame (10 Hz): all of the above
- events: `first_noticed` event with `obj_id` and `timestamp`

This is sufficient. No new logging is required.

---

## 3. Constructing the Bridge Dataset

### 3.1 Define a "spawn event"
A *spawn event* is a moment at which the active object set changes. Two cases:

1. **Trial start.** All 12 or 18 objects appear at once.
2. **Mid-trial spawn.** None in the current implementation — all objects exist from t=0. (If future work adds streaming spawns, each addition is a new spawn event.)

For the current design we therefore have **one spawn event per trial.**

### 3.2 Construct the choice set
At each spawn event, snapshot the attributes of every object that is currently *not yet fixated*:

| Field | Source |
|---|---|
| `spawn_event_id` | unique id (trial_id, in current design) |
| `object_id` | from log |
| `semantic_class` | from log |
| `distance_band` | discretized from spawn position relative to player |
| `visibility` | from log (in_fov / off-screen) |
| `unattended_status` | always "Just appeared" at trial start |
| `was_fixated_first` | 1 if this object was the first one the participant gaze-fixated post-spawn, 0 otherwise |

Each spawn event contributes N rows (one per object) where exactly one has `was_fixated_first = 1`.

### 3.3 Discretization
Use the **same** `BandDiscretizer` cutoffs as the runtime scheduler (1.5/3.5 m, 2/10 s). This guarantees attribute comparability between DCE and VR.

### 3.4 Filter
Drop spawn events where:
- the participant did not fixate any object within 5 s (no choice expressed)
- eye-tracker confidence was < 0.7 during the post-spawn window
- the trial was excluded by the Phase-2 exclusion criteria

### 3.5 Output
A long-format CSV `bridge_data.csv` with one row per (spawn_event × object), ready for clogit:

```
participant_id, spawn_event_id, object_id, semantic_class, distance_band,
visibility, unattended_status, was_fixated_first
```

---

## 4. Fitting β_VR

```r
library(survival)

bridge <- read.csv("bridge_data.csv")
bridge$semantic_class <- relevel(as.factor(bridge$semantic_class), ref = "Background")
bridge$distance_band <- relevel(as.factor(bridge$distance_band), ref = "Far")
bridge$visibility    <- relevel(as.factor(bridge$visibility), ref = "In-view")
bridge$unattended_status <- relevel(as.factor(bridge$unattended_status), ref = "Just Appeared")

vr_model <- clogit(
  was_fixated_first ~ semantic_class + distance_band + visibility +
                       unattended_status +
                       strata(spawn_event_id) + cluster(participant_id),
  data = bridge
)
summary(vr_model)
```

Note that `unattended_status` may have only one level ("Just Appeared") in the current single-spawn design. If so, drop that term from the VR model and bridge only the six remaining β. The DCE side is untouched.

---

## 5. Comparing β_DCE and β_VR

### 5.1 Pearson correlation
```r
dce_betas <- c(
  hazard         = coef(dce_model)["semantic_classHazard"],
  target         = coef(dce_model)["semantic_classTarget"],
  near           = coef(dce_model)["distance_bandNear"],
  medium         = coef(dce_model)["distance_bandMedium"],
  offscreen      = coef(dce_model)["visibilityOff-screen"]
  # unattended terms only if present in both models
)
vr_betas <- c(
  hazard         = coef(vr_model)["semantic_classHazard"],
  target         = coef(vr_model)["semantic_classTarget"],
  near           = coef(vr_model)["distance_bandNear"],
  medium         = coef(vr_model)["distance_bandMedium"],
  offscreen      = coef(vr_model)["visibilityOff-screen"]
)
r <- cor(dce_betas, vr_betas, method = "pearson")
```

### 5.2 Bootstrap 95% CI on r
```r
library(boot)
boot_r <- boot(
  data = data.frame(dce = dce_betas, vr = vr_betas),
  statistic = function(d, i) cor(d$dce[i], d$vr[i]),
  R = 10000
)
ci <- boot.ci(boot_r, type = "perc")
```

### 5.3 Sign-agreement
```r
sign_agreement <- mean(sign(dce_betas) == sign(vr_betas))
```
Target: sign agreement ≥ 6 / 7 coefficients (or 5 / 6 if `unattended` is dropped).

### 5.4 Visualization
- **Scatter plot:** β_DCE on x-axis, β_VR on y-axis, with a 45° diagonal of equality and 95% CI ellipses per coefficient.
- **Bland-Altman plot:** mean of β vs difference of β across the seven coefficients.

---

## 6. Reporting Templates

### When the bridge succeeds (r ≥ 0.7, lower CI ≥ 0.5)
> *"To assess whether DCE-derived priority weights generalize to implicit attention behavior, we re-estimated β from the Phase-2 data using first-gaze-fixation as the dependent variable. The behavior-derived β correlated with the DCE-derived β at r = 0.84 (95% CI [0.65, 0.94], bootstrap, 10,000 resamples), with sign agreement on 7/7 coefficients. This supports the use of normative judgments as a runtime priority basis."*

### When the bridge is mixed (0.4 ≤ r < 0.7)
> *"The behavior-derived β correlated moderately with the DCE-derived β (r = 0.55, 95% CI [0.20, 0.80]). Sign agreement was 6/7. Distance- and visibility-related β showed strong agreement; the semantic-class β diverged most. We discuss this divergence in the limitations: explicit forced-choice judgments may overweight semantic salience relative to the proximity-driven attention dynamics that dominate in VR."*

### When the bridge fails (r < 0.4)
> *"The behavior-derived β diverged substantially from the DCE-derived β (r = 0.18, 95% CI [-0.40, 0.65]). The runtime scheduler still outperformed all baselines on the primary metrics (Section X), but its weights cannot be claimed to reflect attention-allocation behavior in VR. We treat the DCE weights as a defensible normative anchor only."*

---

## 7. Why This Defends the Paper

The bridge is the answer to *every* version of the "DCE doesn't measure VR attention" attack. It directly tests the link, reports the result honestly regardless of outcome, and structures the discussion around the actual evidence rather than handwaving.

Even when r is moderate, having the analysis in the paper signals methodological seriousness. Having r > 0.7 promotes the work from "scheduler beats baselines" to "scheduler beats baselines AND its weights match observed attention behavior." That is a top-tier-VR-paper-shaped contribution.

---

## 8. Implementation File List

| File | Purpose | Status |
|---|---|---|
| `analysis/build_bridge_dataset.py` | Walk events.jsonl across all Phase-2 sessions; emit `bridge_data.csv` | ⏳ to be written |
| `analysis/bridge_analysis.R` | Run clogit on bridge data; compare to DCE β; emit plots + table | ⏳ to be written |
| `analysis/bridge_results.md` | Template for the paper Results subsection | ⏳ to be written after data lands |
