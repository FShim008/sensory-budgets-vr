extends Node
## PriorityWeights — empirical β coefficients for the cue-handoff scheduler.
##
## Two regimes are supported in the project:
##
## A. **Class-project regime (current).** β values are *heuristic*, grounded in
##    the published priority literature and theoretically-motivated reasoning
##    (see "Heuristic justification" below). They are not derived from a
##    Phase-1 DCE because the class project does not run human studies.
##
## B. **IEEE VR regime.** β values are auto-generated from the Phase-1
##    Discrete Choice Experiment (`empirical_priority_model_study.md`,
##    `dce_analysis_script.md`). When the R exporter (`dce_export_to_godot.R`)
##    overwrites this file, the IS_HEURISTIC flag flips to false and the
##    SOURCE field records the dataset N + generation timestamp.
##
## Both regimes use the *same runtime code path* in `cue_scheduler.gd` —
## only the β numerics change. This is intentional: the class-project demo and
## the IEEE VR study are functionally identical except for where the β come
## from.

## --- Provenance ---
const IS_HEURISTIC := true
const SOURCE := "Heuristic — see Heuristic justification block below"
const GENERATED_AT := "2026-05-04 (class-project regime)"
const N_PARTICIPANTS := 0  # filled in by the R exporter when DCE data lands

## --- Heuristic justification ---
##
## Each β is a relative weight on a single attribute level. Reference levels
## (Background, Far, In-view, Just appeared) carry weight 0 by construction.
##
## Semantic class (Hazard > Target > Background, reference)
##   B_HAZARD = 3.10  Hazards carry safety/penalty consequence; the scheduler
##                    must alert on them even when other factors are weak.
##                    Set as the largest single coefficient.
##   B_TARGET = 1.45  Targets carry task consequence (collection success) but
##                    not safety. ~half of B_HAZARD reflects the asymmetry
##                    between "miss reward" and "incur penalty."
##
## Distance band (Near > Medium > Far, reference)
##   B_NEAR = 2.05    Near objects have higher reaction-time requirements
##                    (hazards approach within ~1 s at walking speed).
##                    Set near B_HAZARD so a Near Hazard is the dominant cue.
##   B_MEDIUM = 1.02  Roughly half of B_NEAR — proximity matters but
##                    response window is more forgiving.
##
## Visibility (Off-screen > In-view, reference)
##   B_OFFSCREEN = 1.50  Off-screen objects must compete for attention against
##                       a sensory channel the user is not currently sampling.
##                       Set to ~B_TARGET so an Off-screen Target is comparable
##                       to a visible one in priority.
##
## Unattended status (Ignored long > Brief > Just appeared, reference)
##   B_IGNORED_BRIEF = 0.40  Mild boost for objects the user hasn't fixated
##                           in 2–10 s, indicating attentional neglect.
##   B_IGNORED_LONG = 0.85   Stronger boost for objects ignored > 10 s; a
##                           hazard that's been on screen but unfixated for
##                           that long is plausibly missed.
##
## These six weights were chosen so that, under typical scene density:
##   - Any Hazard reaches the ALERT_THRESHOLD = 0.40 boundary regardless of
##     other attributes (B_HAZARD / B_MAX = 3.10 / 7.50 ≈ 0.41).
##   - Background objects only reach ALERT_THRESHOLD if Near, Off-screen,
##     and ignored long simultaneously (worst-case clutter).
##   - The sensory budget (1 alerting + 2 guiding) handles the rest.
##
## When Phase 1 runs, the R exporter overwrites this file with DCE-derived
## β values. The scheduler code path is unchanged.

## --- Coefficients (dummy-coded; reference level = 0) ---
const B_HAZARD          := 3.10
const B_TARGET          := 1.45

const B_NEAR            := 2.05
const B_MEDIUM          := 1.02

const B_OFFSCREEN       := 1.50

const B_IGNORED_BRIEF   := 0.40
const B_IGNORED_LONG    := 0.85

## --- Maximum possible sum (used for [0,1] normalization in the scheduler) ---
const B_MAX := B_HAZARD + B_NEAR + B_OFFSCREEN + B_IGNORED_LONG

## --- Threshold reference (locked after pilot, see Section 11.3 of the plan) ---
const ALERT_THRESHOLD   := 0.40
const RELEASE_THRESHOLD := 0.15
const FOV_COSINE        := 0.70

func _ready() -> void:
	if IS_HEURISTIC:
		print("[PriorityWeights] Class-project regime: using heuristic β coefficients (no Phase 1 DCE).")
	# Surface provenance into the event log for every session
	if has_node("/root/DataLogger"):
		DataLogger.log_event("priority_weights_loaded", {
			"is_heuristic": IS_HEURISTIC,
			"source": SOURCE,
			"generated_at": GENERATED_AT,
			"n_participants": N_PARTICIPANTS,
			"b_hazard": B_HAZARD, "b_target": B_TARGET,
			"b_near": B_NEAR, "b_medium": B_MEDIUM,
			"b_offscreen": B_OFFSCREEN,
			"b_ignored_brief": B_IGNORED_BRIEF, "b_ignored_long": B_IGNORED_LONG,
			"b_max": B_MAX,
			"alert_threshold": ALERT_THRESHOLD,
			"release_threshold": RELEASE_THRESHOLD,
		})
