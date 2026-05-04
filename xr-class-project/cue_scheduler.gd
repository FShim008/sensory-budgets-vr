extends Node
## CueScheduler — central priority-aware feedback arbiter.
##
## Runs every physics frame:
##   1. Discretizes each registered object's continuous state into Phase-0
##      categorical bands (semantic, distance, visibility, unattended_status).
##   2. Computes priority_score by summing the dummy-coded β coefficients
##      from PriorityWeights (Phase 1 DCE output, see Section 11.1 of the plan).
##   3. Normalizes by B_MAX → priority_norm ∈ [0, 1] (used by the state-machine
##      thresholds in baseline_object.gd).
##   4. Sorts objects by priority and applies the sensory budget for Condition D.
##
## Conditions A/B don't use the empirical model. They fall back to a continuous
## proximity-based "urgency" and let baseline_object.gd render the static feedback.

## Experimental Conditions (Section 13 of the plan)
## A = Visual Only    B = Static Trimodal    C = Adaptive No Budget    D = Full System
enum ExperimentCondition { VISUAL_ONLY, STATIC_TRIMODAL, ADAPTIVE_NO_BUDGET, FULL_SYSTEM }

@export var current_condition: ExperimentCondition = ExperimentCondition.FULL_SYSTEM

var active_objects: Array[SemanticObject] = []

# --- Sensory Budget Caps (Condition D only) — Section 11.4 ---
# Audio/haptic channel: 1 slot.
#   Bronkhorst (2015), "The cocktail-party problem revisited" — humans can
#   localize ≥ 2 simultaneous spatially-separated sources but localization
#   accuracy drops sharply when more than one informative source competes
#   for attention. We cap at 1 to maximize directional confidence on the
#   single off-screen alert; concurrent spatial alerts dilute the cue.
# Visual channel: 2 slots.
#   Pylyshyn & Storm (1988) and follow-up multiple-object-tracking work —
#   humans reliably track ~4 in-view objects, but with semantic depth
#   (color/shape distinction) we treat 2 as the comfortable concurrent
#   highlight limit before the user must serially scan.
const MAX_ALERTING := 1
const MAX_GUIDING := 2

# --- Engineering thresholds (Section 11.3) ---
# Pulled from PriorityWeights at _ready() — can't be `const` because GDScript
# const initializers run at parse time, before autoload nodes exist.
var ALERT_THRESHOLD: float = 0.40
var RELEASE_THRESHOLD: float = 0.15
var FOV_COSINE: float = 0.70

# Hand-reach distance for Guiding → Confirming (engineering-only, not in priority score)
const HAND_REACH_M := 0.45
# Sustained-attention dwell for Guiding → Confirming
const CONFIRM_DWELL_S := 0.30
# Release-grace window before falling to UNDETECTED
const RELEASE_GRACE_S := 0.30


func _ready() -> void:
	# Sync engineering thresholds from PriorityWeights so the locked DCE artifact
	# is the single source of truth.
	ALERT_THRESHOLD = PriorityWeights.ALERT_THRESHOLD
	RELEASE_THRESHOLD = PriorityWeights.RELEASE_THRESHOLD
	FOV_COSINE = PriorityWeights.FOV_COSINE


func register_object(obj: SemanticObject) -> void:
	if not active_objects.has(obj):
		active_objects.append(obj)


func unregister_object(obj: SemanticObject) -> void:
	if active_objects.has(obj):
		active_objects.erase(obj)


func _physics_process(_delta: float) -> void:
	if active_objects.is_empty():
		return

	match current_condition:
		ExperimentCondition.VISUAL_ONLY:
			_process_condition_a()
		ExperimentCondition.STATIC_TRIMODAL:
			_process_condition_b()
		ExperimentCondition.ADAPTIVE_NO_BUDGET:
			_process_condition_c()
		ExperimentCondition.FULL_SYSTEM:
			_process_condition_d()


# ============================================================================
# CONDITION A — Visual Only (Section 13)
# Proximity-based visual highlighting only. No state machine, no priority model.
# ============================================================================
func _process_condition_a() -> void:
	var cam_pos := PlayerContext.get_camera_position()
	for obj in active_objects:
		if not is_instance_valid(obj):
			continue
		var distance := obj.global_position.distance_to(cam_pos)
		var proximity := clampf(1.0 - (distance / obj.activation_radius), 0.0, 1.0)
		# A/B don't use β — store the proximity reading in priority_norm so
		# baseline_object.gd's UNDETECTED gate can still consult it.
		obj.priority_score = 0.0
		obj.priority_norm = proximity
		obj.proposed_state = (
			SemanticObject.FeedbackState.GUIDING
			if proximity > 0.15
			else SemanticObject.FeedbackState.UNDETECTED
		)


# ============================================================================
# CONDITION B — Static Trimodal (Section 13)
# All nearby objects receive visual + audio + haptic — including background.
# Distance controls intensity. No prioritization, no state machine, no budget.
# ============================================================================
func _process_condition_b() -> void:
	var cam_pos := PlayerContext.get_camera_position()
	for obj in active_objects:
		if not is_instance_valid(obj):
			continue
		var distance := obj.global_position.distance_to(cam_pos)
		var proximity := clampf(1.0 - (distance / obj.activation_radius), 0.0, 1.0)
		obj.priority_score = 0.0
		obj.priority_norm = proximity
		obj.proposed_state = (
			SemanticObject.FeedbackState.GUIDING
			if proximity > 0.15
			else SemanticObject.FeedbackState.UNDETECTED
		)


# ============================================================================
# CONDITION C — Adaptive Handoff Without Budget (Section 13)
# Empirical priority drives transitions. Modality handoff active.
# NO sensory budget — every qualifying object may cue at once.
# ============================================================================
func _process_condition_c() -> void:
	var cam_pos := PlayerContext.get_camera_position()
	_compute_all_priorities(cam_pos)
	_sort_by_priority(cam_pos)
	for obj in active_objects:
		if not is_instance_valid(obj):
			continue
		_assign_proposed_state(obj, false)
		# In Condition C, every alerter gets full intensity (no rank reduction).
		if obj.proposed_state == SemanticObject.FeedbackState.ALERTING:
			obj.alerting_rank = 0


# ============================================================================
# CONDITION D — Full Priority-Aware Cue Handoff (Section 13)
# Empirical priority + sensory budget. The proposed system.
# ============================================================================
func _process_condition_d() -> void:
	var cam_pos := PlayerContext.get_camera_position()
	_compute_all_priorities(cam_pos)
	_sort_by_priority(cam_pos)

	var alerting_count := 0
	var guiding_count := 0

	for obj in active_objects:
		if not is_instance_valid(obj):
			continue
		_assign_proposed_state(obj, true, alerting_count, guiding_count)
		match obj.proposed_state:
			SemanticObject.FeedbackState.ALERTING:
				obj.alerting_rank = 0
				alerting_count += 1
			SemanticObject.FeedbackState.GUIDING:
				guiding_count += 1


# ============================================================================
# SHARED — state proposal logic for C and D
# ============================================================================
func _assign_proposed_state(
	obj: SemanticObject,
	enforce_budget: bool,
	alerting_count: int = 0,
	guiding_count: int = 0
) -> void:
	# Below the release threshold: drop to UNDETECTED after grace period (300 ms).
	if obj.priority_norm < RELEASE_THRESHOLD:
		if obj.time_below_release_threshold >= RELEASE_GRACE_S:
			obj.proposed_state = SemanticObject.FeedbackState.UNDETECTED
		return

	# Engineering signal: hand reach OR sustained attention promotes to Confirming.
	# (Section 11.3: interaction_readiness is engineering-only, not part of priority.)
	var hand_dist := PlayerContext.get_nearest_hand_distance(obj.global_position)
	var sustained_attention := (
		obj.current_state == SemanticObject.FeedbackState.GUIDING
		and obj.time_in_fov >= CONFIRM_DWELL_S
	)
	if (hand_dist <= HAND_REACH_M or sustained_attention) and obj.priority_norm > ALERT_THRESHOLD:
		obj.proposed_state = SemanticObject.FeedbackState.CONFIRMING
		return

	var in_fov := PlayerContext.is_in_fov(obj.global_position, FOV_COSINE)

	if in_fov:
		if not enforce_budget or guiding_count < MAX_GUIDING:
			obj.proposed_state = SemanticObject.FeedbackState.GUIDING
		else:
			_log_budget_suppression(obj, "GUIDING")
			obj.proposed_state = SemanticObject.FeedbackState.UNDETECTED
	else:
		if not enforce_budget or alerting_count < MAX_ALERTING:
			obj.proposed_state = SemanticObject.FeedbackState.ALERTING
		else:
			_log_budget_suppression(obj, "ALERTING")
			obj.proposed_state = SemanticObject.FeedbackState.UNDETECTED


func _log_budget_suppression(obj: SemanticObject, intended_state: String) -> void:
	if obj.proposed_state == SemanticObject.FeedbackState.UNDETECTED:
		return  # already suppressed; don't spam the log every frame
	DataLogger.log_event("budget_suppression", {
		"obj_id": obj.get_instance_id(),
		"semantic_type": obj.semantic_type,
		"intended_state": intended_state,
		"priority_score": snappedf(obj.priority_score, 0.001),
		"priority_norm": snappedf(obj.priority_norm, 0.001),
	})


# ============================================================================
# Empirical priority score — Section 11.1
# ============================================================================
func _compute_all_priorities(cam_pos: Vector3) -> void:
	for obj in active_objects:
		if not is_instance_valid(obj):
			continue

		var distance := obj.global_position.distance_to(cam_pos)
		var in_fov := PlayerContext.is_in_fov(obj.global_position, FOV_COSINE)

		var dist_band := BandDiscretizer.distance_band(distance)
		var unatt_band := BandDiscretizer.unattended_band(obj.unattended_time)

		var score := 0.0

		# Semantic class (reference: Background = 0)
		match obj.semantic_type:
			SemanticObject.SemanticClass.HAZARD:
				score += PriorityWeights.B_HAZARD
			SemanticObject.SemanticClass.TARGET:
				score += PriorityWeights.B_TARGET

		# Distance band (reference: Far = 0)
		match dist_band:
			BandDiscretizer.DistanceBand.NEAR:
				score += PriorityWeights.B_NEAR
			BandDiscretizer.DistanceBand.MEDIUM:
				score += PriorityWeights.B_MEDIUM

		# Visibility (reference: In-view = 0)
		if not in_fov:
			score += PriorityWeights.B_OFFSCREEN

		# Unattended status (reference: Just appeared = 0)
		match unatt_band:
			BandDiscretizer.UnattendedBand.IGNORED_BRIEF:
				score += PriorityWeights.B_IGNORED_BRIEF
			BandDiscretizer.UnattendedBand.IGNORED_LONG:
				score += PriorityWeights.B_IGNORED_LONG

		obj.priority_score = score
		obj.priority_norm = score / PriorityWeights.B_MAX
		obj.distance_band = dist_band
		obj.unattended_band = unatt_band


# ============================================================================
# Priority sort — Section 11.4 tie-breakers
# ============================================================================
func _sort_by_priority(cam_pos: Vector3) -> void:
	active_objects.sort_custom(func(a: SemanticObject, b: SemanticObject) -> bool:
		# 1. Hazard > Target > Background
		var a_prio: int = _semantic_rank(a.semantic_type)
		var b_prio: int = _semantic_rank(b.semantic_type)
		if a_prio != b_prio:
			return a_prio > b_prio

		# 2. Higher priority_score
		if absf(a.priority_score - b.priority_score) > 0.01:
			return a.priority_score > b.priority_score

		# 3. Closer distance
		var dist_a: float = a.global_position.distance_to(cam_pos)
		var dist_b: float = b.global_position.distance_to(cam_pos)
		if absf(dist_a - dist_b) > 0.1:
			return dist_a < dist_b

		# 4. More off-screen than in-view
		var a_in_fov: bool = PlayerContext.is_in_fov(a.global_position, FOV_COSINE)
		var b_in_fov: bool = PlayerContext.is_in_fov(b.global_position, FOV_COSINE)
		if a_in_fov != b_in_fov:
			return not a_in_fov

		# 5. Longer unattended
		return a.unattended_time > b.unattended_time
	)


func _semantic_rank(t: int) -> int:
	match t:
		SemanticObject.SemanticClass.HAZARD: return 2
		SemanticObject.SemanticClass.TARGET: return 1
	return 0
