# Pre-Registration Plan
## Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR

**Filing platform:** Open Science Framework (OSF), AsPredicted-style template.
**Filing window:** AFTER Phase 1 β coefficients are exported and locked into `priority_weights.gd`, BEFORE Phase 2 (VR study) data collection begins.
**Locked timestamp goes in the paper as `osf.io/<id>`.**

This document is the source-of-truth content of the OSF registration. Copy verbatim into the OSF form.

---

## 1. Title

Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR — A Two-Phase Empirical Study

## 2. Authors

[Author list — locked at filing]

## 3. Background and Hypotheses

### Background
This study tests whether a VR feedback scheduler whose priority weights are derived from human judgments (Phase 1 discrete choice experiment) outperforms simpler baselines on a find-and-collect task in cluttered indoor environments. Prior work (Hu et al. 2025, Yun et al. 2024, Wu et al. 2024, Gao et al. 2024) establishes that multimodal feedback can improve VR task performance, but does not address how a system should *allocate* limited cues across multiple competing objects.

### Pre-registered hypotheses

- **H1.** First-gaze-fixation latency on hazards and targets is lower in Condition D (Full System) than in Conditions A (Visual Only) and B (Static Trimodal).
- **H2.** Hazard violations (grab + proximity, summed) are lower in Condition D than in Conditions A and B.
- **H3.** NASA-TLX composite score is lower in Condition D than in Condition B.
- **H4.** First-gaze-fixation latency is lower in Condition D than in Condition C, **specifically on the high-clutter trial**, where budget arbitration matters most.
- **H5.** *(bridge)* Pearson correlation between DCE-derived β and behavior-derived β (estimated from first-gaze-fixation in Phase 2 data) is *r* > 0.7.
- **H6.** *(generalization)* The Condition-D advantage on first-gaze-fixation latency is preserved across both environments — the `condition × environment` interaction term is non-significant or shows the same direction of D-vs-baseline contrast in both workshop and kitchen.

### Direction
All hypotheses are directional and one-tailed.

---

## 4. Design

- **Within-subjects** 4-condition design (Conditions A, B, C, D as defined in `Full Implementation Plan_complete.md` Section 14).
- **Crossed with** 2 environments (Workshop, Kitchen) × 2 clutter levels (Moderate, High).
- 4 × 2 × 2 = **16 trials per participant.**
- Counterbalancing: Latin square 8×8 over (condition × environment) cells, cycled by `participant_number % 5` for N=40.

---

## 5. Sample

- **Target N:** 40 participants.
- **Minimum N for analysis:** 36 valid post-exclusion.
- **Recruitment population:** university affiliates, age 18+, normal or corrected-to-normal vision, no current cybersickness susceptibility.
- **Exclusion (Phase 2):**
  - More than 25% of trials with eye-tracker confidence < 0.7 (calibration failure)
  - Cybersickness withdrawal mid-session
  - Hardware malfunction during ≥ 3 trials
  - Failure to complete 14 of 16 trials

---

## 6. Independent Variables

| IV | Levels |
|---|---|
| Condition | A, B, C, D |
| Environment | Workshop, Kitchen |
| Clutter | Moderate (12 objects), High (18 objects) |

---

## 7. Pre-Specified Dependent Variables

### Primary
1. **First-gaze-fixation latency on hazards** (seconds, log-transformed)
2. **First-gaze-fixation latency on targets** (seconds, log-transformed)
3. **Hazard violations** (count: grab + proximity)
4. **NASA-TLX composite score** (0–100)
5. **Simultaneous active cue count** (mean per trial)

### Secondary
- Trial completion time
- Targets collected (out of 5)
- Number of state transitions per trial
- Number of budget suppressions per trial
- IPQ presence subscales (general, spatial, involvement, realism)
- VRSQ cybersickness composite

### Bridge analysis
- Pearson r between DCE-β (Phase 1) and behavior-β (Phase 2)
- 95% CI on r via bootstrap (10,000 resamples)
- Sign-agreement test on the seven β

---

## 8. Statistical Models *(pre-specified)*

### Primary model — for each primary DV
```r
lmer(DV ~ condition * clutter * environment + (1 | participant),
     data = trial_metrics)
```

### Pre-registered interaction tests
- **`condition × clutter`** (primary) — does the budget benefit grow under high clutter? Tests H4.
- **`condition × environment`** (pre-registered, exploratory directionality) — does the budget benefit transfer between workshop and kitchen? Failure of transfer would constrain the generalizability claim.
- **`condition × environment × clutter`** (three-way) — does the kitchen's different occlusion topology amplify or dampen the high-clutter effect? Reported descriptively.

For the secondary outcomes, the same interaction structure is fit. If a three-way interaction is not significant we report only the two-way `condition × clutter` and `condition × environment` simple-effects estimates.

### Pairwise contrasts
- Estimated marginal means with Tukey HSD correction.
- Effect sizes: Cohen's d for pairwise contrasts; η²p from the LMM ANOVA table.

### Bayesian sanity check (D vs C contrast)
```r
brm(first_fixation_hazard ~ condition * clutter + (1 | participant),
    family = lognormal(),
    prior = c(prior(normal(0, 1), class = b)))
```
Report Bayes factor and 95% credible interval.

### Equivalence test
For any non-significant comparison whose null result the paper depends on, run a TOST with smallest effect size of interest = Cohen's d = 0.3.

### Bridge analysis
```r
clogit(first_fixated ~ semantic + distance_band + offscreen + unattended_band +
       strata(spawn_event_id) + cluster(participant_id),
       data = vr_attention_data)
cor(dce_betas, vr_betas, method = "pearson")
```

---

## 9. Exclusion Rules (Pre-Specified)

### Trial-level exclusion
- Trials with eye-tracker confidence < 0.7 for ≥ 25% of frames.
- Trials with mid-trial hardware disconnect.

### Participant-level exclusion
- Listed in Section 5.

Replacement: excluded participants are replaced from the recruitment pool until N ≥ 36 is reached.

---

## 10. Analysis Decisions (Pre-Specified)

- All analyses use the participant's **first** trial in each (condition × env × clutter) cell. If repeats exist (because of mid-trial disconnect retries), only the first valid attempt is analyzed.
- Latencies are log-transformed before LMM; reported on the raw scale via back-transformation of estimated marginal means.
- Outliers > 3 SD from the participant mean per cell are flagged and **kept** in the primary analysis. A robust-to-outliers re-analysis (using the median and MAD) is reported as a secondary check.

---

## 11. Inference Criteria

- **α = 0.05 (one-tailed)** for pre-registered directional hypotheses.
- **α = 0.05 (two-tailed)** for any exploratory analysis.
- Bayesian: BF₁₀ > 3 as evidence for the alternative.
- Bridge: r > 0.7 with a lower 95% CI bound > 0.5 as evidence supporting H5.

---

## 12. What Is NOT Pre-Registered

- The semi-structured interview thematic codes (these emerge inductively).
- The sensitivity analysis robustness checks (these are *descriptive* by design).
- Any exploratory analyses that arise from inspecting the data; these are clearly labeled as exploratory in the paper.

---

## 13. Deviations Policy

If the analysis deviates from this pre-registration in any way, the paper:
- explicitly lists the deviation,
- justifies it,
- reports both the pre-registered and the deviated analysis side-by-side.

---

## 14. Data and Code Sharing

- Anonymized trial-level CSVs released on OSF at paper acceptance.
- All Godot project code released on GitHub at paper acceptance.
- R analysis scripts (clogit, LMM, bridge, sensitivity) released on OSF.
- Phase 1 DCE responses released after attention-check exclusions are applied.

---

## 15. Filing Checklist

- [ ] Phase 1 data collection complete
- [ ] β coefficients exported into `priority_weights.gd`
- [ ] Pilot of full Phase 2 protocol completed (3 internal participants)
- [ ] Threshold values (`ALERT_THRESHOLD`, `RELEASE_THRESHOLD`) frozen after pilot
- [ ] All exclusion rules finalised
- [ ] All R scripts run successfully on pilot data
- [ ] OSF account created, project initialised
- [ ] This document copied verbatim into the OSF registration form
- [ ] **Filed and timestamp captured** before any Phase 2 participant is run
