# DCE Pipeline: Design → Survey Data → β Coefficients → Godot

This document covers the full Phase 1 statistical pipeline. The companion docs are `empirical_priority_model_study.md` (methodology) and `empirical_priority_model_steps.md` (execution checklist).

The methodological backbone is **Train (2009), "Discrete Choice Methods with Simulation"** (2nd ed., Cambridge University Press), the canonical reference for conditional logit, mixed logit, and the random-utility framework. For the **stated-vs-revealed-preference framing** that underpins the bridge analysis (`dce_vr_bridge_analysis.md`), see **Hensher, Rose & Greene (2015), "Applied Choice Analysis"** (2nd ed., Cambridge University Press), Chapters 5 and 21.

R is the gold standard in HCI for this kind of analysis and is used throughout. All examples are illustrative — replace fictional numbers with your actual data.

---

## Step 0: Generate the Survey Design

Before you can collect any data you have to generate the choice tasks. Use a **D-efficient blocked fractional factorial design**.

```R
# 0.1 Install and load idefix
install.packages("idefix")
library(idefix)

# 0.2 Define attributes and levels (matches Phase 0 in empirical_priority_model_study.md)
# Note: encode the REFERENCE LEVEL as the first level of each factor.
levels  <- c(3, 3, 2, 3)          # Semantic_Class, Distance_Band, Visibility, Unattended_Status
n_alts  <- 2                       # 2 alternatives per task (A vs B)
n_sets  <- 24                      # tasks per participant block
n_block <- 4                       # number of blocks (so respondents see different subsets)

# Create the candidate full-factorial profile set
cand <- Profiles(lvls = levels, coding = c("D", "D", "D", "D"))

# Generate a D-efficient design with priors set to 0 (uninformative)
priors <- rep(0, sum(levels - 1))
des <- CEA(lvls = levels, coding = c("D", "D", "D", "D"),
           c.lvls = NULL, n.alts = n_alts, n.sets = n_sets,
           par.draws = priors, no.choice = FALSE)

# Save the design for the survey app to read
write.csv(des$design, "dce_design.csv", row.names = FALSE)
```

The `dce_design.csv` is what the laptop survey app reads to render its A-vs-B pairs. Append your **1 attention-check** task and **2 repeated** tasks separately so they are flagged for filtering later.

---

## Step 1: Shape the Collected Data

After participants complete the survey, your raw output is one row per choice. Convert it to **Long Format** — every choice contributes **two rows** (one per option), with a `Chosen` column flagging the selected option.

### Expected CSV schema (`dce_data.csv`)

| Column | Type | Notes |
| :--- | :--- | :--- |
| `Participant_ID` | integer | unique per participant |
| `Task_ID` | integer | unique per choice task; pairs the two rows of one A-vs-B |
| `Option` | "A" \| "B" | which alternative this row describes |
| `Semantic_Class` | factor | "Hazard", "Target", "Background" |
| `Distance_Band` | factor | "Near", "Medium", "Far" |
| `Visibility` | factor | "Off-screen", "In-view" |
| `Unattended_Status` | factor | "Just Appeared", "Ignored Brief", "Ignored Long" |
| `Chosen` | 0 \| 1 | 1 if the participant picked this option, 0 otherwise |
| `Item_Type` | factor | "main", "attention_check", "repeat_a", "repeat_b" |
| `Response_Time_Ms` | integer | per-task latency for outlier detection |

### Worked example (one task, two rows)

| Participant_ID | Task_ID | Option | Semantic_Class | Distance_Band | Visibility | Unattended_Status | **Chosen** | Item_Type |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | 1 | A | Hazard | Near | Off-screen | Ignored Brief | **1** | main |
| 1 | 1 | B | Target | Far | In-view | Just Appeared | **0** | main |

---

## Step 2: Clean the Data

This step is mandatory. Skip it and your β values will absorb the noise from inattentive respondents.

```R
library(dplyr)

raw <- read.csv("dce_data.csv")

# 2.1 Drop participants who failed the attention check
attn_failures <- raw %>%
  filter(Item_Type == "attention_check", Chosen == 1) %>%
  filter(/* the dominated option was selected */
         Semantic_Class == "Background" & Visibility == "In-view") %>%
  pull(Participant_ID) %>% unique()

# 2.2 Drop participants who flipped on both repeats
flippers <- raw %>%
  filter(Item_Type %in% c("repeat_a", "repeat_b")) %>%
  group_by(Participant_ID, Task_ID) %>%
  summarise(picked = list(Semantic_Class[Chosen == 1]), .groups = "drop") %>%
  group_by(Participant_ID) %>%
  summarise(consistent = n_distinct(picked) == 1) %>%
  filter(!consistent) %>%
  pull(Participant_ID)

# 2.3 Drop implausibly fast completers (< 2 minutes total)
fasties <- raw %>%
  group_by(Participant_ID) %>%
  summarise(total_ms = sum(Response_Time_Ms)) %>%
  filter(total_ms < 120000) %>%
  pull(Participant_ID)

excluded <- unique(c(attn_failures, flippers, fasties))
clean <- raw %>%
  filter(!Participant_ID %in% excluded,
         Item_Type == "main")  # drop attention/repeat rows from the analysis set

cat("Excluded participants:", length(excluded), "\n")
cat("Final N:", n_distinct(clean$Participant_ID), "\n")
```

You should still have N ≥ 50 after exclusions. If not, recruit more participants before proceeding. (Higher N is required for the IEEE VR submission target — Phase 1 uses 60 target / 50 minimum.)

---

## Step 3: Fit the Conditional Logit Model

```R
install.packages("survival")
library(survival)

# 3.1 Lock in reference levels — these will be worth 0.0 in the runtime
clean$Semantic_Class    <- relevel(as.factor(clean$Semantic_Class),    ref = "Background")
clean$Distance_Band     <- relevel(as.factor(clean$Distance_Band),     ref = "Far")
clean$Visibility        <- relevel(as.factor(clean$Visibility),        ref = "In-view")
clean$Unattended_Status <- relevel(as.factor(clean$Unattended_Status), ref = "Just Appeared")

# 3.2 Fit the conditional logit
# strata(Task_ID)         → each A-vs-B pair is its own choice set
# cluster(Participant_ID) → cluster-robust SEs accounting for repeated measures
model <- clogit(
  Chosen ~ Semantic_Class + Distance_Band + Visibility + Unattended_Status +
           strata(Task_ID) + cluster(Participant_ID),
  data = clean
)

summary(model)
confint(model)               # 95% CIs per coefficient
extractAIC(model)            # model fit
anova(model)                 # likelihood-ratio test vs intercept-only
```

### Reading the output (illustrative numbers — your real fit will differ)

```text
                           coef exp(coef) se(coef) robust se     z Pr(>|z|)
Semantic_ClassHazard       3.10     22.19    0.150     0.180  17.2   <2e-16 ***
Semantic_ClassTarget       1.45      4.26    0.120     0.130  11.1   <2e-16 ***
Distance_BandNear          2.05      7.76    0.140     0.160  12.8   <2e-16 ***
Distance_BandMedium        1.02      2.77    0.110     0.115   8.8   <2e-16 ***
VisibilityOff-screen       1.50      4.48    0.090     0.100  15.0   <2e-16 ***
Unattended_StatusIgnored Brief 0.40  1.49    0.080     0.085   4.7   2.5e-6 ***
Unattended_StatusIgnored Long  0.85  2.33    0.095     0.098   8.6   <2e-16 ***
```

*The above is illustrative only.* Replace with your actual fit before writing anything for the paper. `Background`, `Far`, `In-view`, `Just Appeared` are the reference levels and are worth exactly 0.0 in the runtime.

### Handling non-significant coefficients

If a coefficient's p-value exceeds 0.05 or its 95% CI crosses 0, **keep its estimated value** in the runtime (do not zero it). Flag it in the paper text and report its CI. Refitting a reduced model to satisfy significance hides information and biases the budget allocator.

---

## Step 4: Robustness Check (Mixed-Effects Logit)

Re-fit the same model with a random intercept per participant and confirm β are stable.

```R
install.packages("mlogit")
library(mlogit)

# Reshape for mlogit
mdat <- mlogit.data(clean,
                    choice = "Chosen",
                    shape  = "long",
                    chid.var = "Task_ID",
                    alt.var = "Option",
                    id.var  = "Participant_ID")

mxl <- mlogit(
  Chosen ~ Semantic_Class + Distance_Band + Visibility + Unattended_Status | 0,
  data = mdat,
  rpar = c(Semantic_ClassHazard = "n", Semantic_ClassTarget = "n",
           Distance_BandNear = "n",   Distance_BandMedium = "n",
           VisibilityOff-screen = "n",
           "Unattended_StatusIgnored Brief" = "n",
           "Unattended_StatusIgnored Long"  = "n"),
  R = 100, halton = NA, panel = TRUE
)
summary(mxl)
```

If the mixed-logit β are within ~10–15% of the clogit β and signs are unchanged, the clogit estimates are trusted as the locked weights. If they diverge meaningfully, report both and pick the clogit β with a note.

---

## Step 5: Export β to Godot

The runtime expects a single GDScript constants file. Auto-generate it from R so there is no copy-paste step.

```R
b <- coef(model)
godot <- c(
  "# Auto-generated from Phase 1 DCE — DO NOT EDIT MANUALLY",
  paste0("# Generated: ", Sys.time()),
  paste0("# Source data: dce_data.csv (N = ", n_distinct(clean$Participant_ID), ")"),
  "",
  "extends Node",
  "",
  paste0("const B_HAZARD         = ", round(b["Semantic_ClassHazard"],            4)),
  paste0("const B_TARGET         = ", round(b["Semantic_ClassTarget"],            4)),
  paste0("const B_NEAR           = ", round(b["Distance_BandNear"],               4)),
  paste0("const B_MEDIUM         = ", round(b["Distance_BandMedium"],             4)),
  paste0("const B_OFFSCREEN      = ", round(b["VisibilityOff-screen"],            4)),
  paste0("const B_IGNORED_BRIEF  = ", round(b["Unattended_StatusIgnored Brief"], 4)),
  paste0("const B_IGNORED_LONG   = ", round(b["Unattended_StatusIgnored Long"],  4)),
  "",
  "const B_MAX = B_HAZARD + B_NEAR + B_OFFSCREEN + B_IGNORED_LONG"
)
writeLines(godot, "priority_weights.gd")
```

Drop `priority_weights.gd` into the Godot project root and add it to the autoloads in `project.godot`:

```
PriorityWeights="*res://priority_weights.gd"
```

The scheduler then references `PriorityWeights.B_HAZARD`, `PriorityWeights.B_NEAR`, … and treats the file as a locked artifact. Regenerating it requires re-running the full pipeline on a new dataset — never edit by hand.

---

## Step 6: Reporting

For the paper:

> *"A conditional logit model with participant-level cluster-robust standard errors (N = X after Y exclusions) revealed that Semantic Class was the strongest driver of priority judgments (β_Hazard = 3.10, 95% CI [2.75, 3.45], p < .001). Distance was also strongly prioritized (β_Near = 2.05, 95% CI [1.74, 2.36], p < .001). All seven β were significant at p < .05; mixed-logit re-fit yielded coefficients within Z% of the clogit estimates. The derived β were applied directly as the runtime scoring weights in the VR cue scheduler."*

Always report the **coefficient, 95% CI, and p-value** together. If any β is non-significant, state that explicitly.
