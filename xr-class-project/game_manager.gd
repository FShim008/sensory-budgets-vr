extends Node3D

var object_scene = preload("res://BaselineObject.tscn")

# ---------------------------------------------------------
# EXPERIMENT DESIGN CONFIGURATION
# ---------------------------------------------------------
# Set this in the Godot Inspector before each participant session.
@export_range(1, 40) var participant_number: int = 1

# Inspector toggles for development. Leave both FALSE for real participant runs.
@export var skip_tutorial: bool = false
@export var skip_practice: bool = false

enum EnvironmentKind { WORKSHOP, KITCHEN }

# Latin Square: 4×4 condition order, cycled by `participant_number % 4`.
# For N=40 each row receives 10 participants.
const LATIN_SQUARE = [
	[CueScheduler.ExperimentCondition.VISUAL_ONLY, CueScheduler.ExperimentCondition.STATIC_TRIMODAL, CueScheduler.ExperimentCondition.ADAPTIVE_NO_BUDGET, CueScheduler.ExperimentCondition.FULL_SYSTEM],
	[CueScheduler.ExperimentCondition.STATIC_TRIMODAL, CueScheduler.ExperimentCondition.ADAPTIVE_NO_BUDGET, CueScheduler.ExperimentCondition.FULL_SYSTEM, CueScheduler.ExperimentCondition.VISUAL_ONLY],
	[CueScheduler.ExperimentCondition.ADAPTIVE_NO_BUDGET, CueScheduler.ExperimentCondition.FULL_SYSTEM, CueScheduler.ExperimentCondition.VISUAL_ONLY, CueScheduler.ExperimentCondition.STATIC_TRIMODAL],
	[CueScheduler.ExperimentCondition.FULL_SYSTEM, CueScheduler.ExperimentCondition.VISUAL_ONLY, CueScheduler.ExperimentCondition.STATIC_TRIMODAL, CueScheduler.ExperimentCondition.ADAPTIVE_NO_BUDGET],
]

# Environment counterbalancing: each participant sees both environments.
# Row index (`participant_number % 2`) determines which environment goes first.
# This is independent of condition order so condition × environment is fully crossed.
const ENV_ORDER = [
	[EnvironmentKind.WORKSHOP, EnvironmentKind.KITCHEN],
	[EnvironmentKind.KITCHEN, EnvironmentKind.WORKSHOP],
]

var condition_order: Array = []
var env_order: Array = []
var _env_builder: EnvironmentBuilder = null

var moderate_trial = { "name": "moderate", "total_objects": 12, "targets": 5, "hazards": 3 }
# High-clutter density bumped from 18 to 24 to push the budget mechanism harder.
# 24 objects (5T + 3H + 16B) approximates the upper end of "dense indoor" used
# by Yun et al. 2024 and gives meaningful overload contrast vs the moderate
# trial. Both environments have ≥ 6 reachable + ≥ 2 background-only spawn
# zones, comfortably accommodating 24 objects under our 0.30 m min-spacing
# rejection sampling.
var high_trial = { "name": "high", "total_objects": 24, "targets": 5, "hazards": 3 }
var trial_order = [moderate_trial, high_trial]

# CONTROLLED SPAWN TEMPLATES (Fixed seeds for reproducibility)
# We use 4 distinct seeds for Moderate and 4 for High so participants never repeat a layout.
var _moderate_seeds = [101, 102, 103, 104]
var _high_seeds     = [201, 202, 203, 204]

# ---------------------------------------------------------
# SPAWN ZONE SYSTEM
# ---------------------------------------------------------
# Each zone: { "origin": Vector3, "size": Vector3, "reachable": bool, "label": String }
# origin = center of AABB, size = full extent, reachable = can targets/hazards go here
# Zones are relative to room center (added at runtime)
var _spawn_zones: Array = []
var _room_center: Vector3 = Vector3.ZERO

const MIN_SPAWN_DISTANCE = 0.30 # Mathematically guarantees no corner clipping even on rotated 0.2m cubes
const MAX_SPAWN_RETRIES = 200   # Massive rejection sampling limit since performance cost is ~0ms

# ---------------------------------------------------------
# STATE TRACKING
# ---------------------------------------------------------
var current_condition_idx: int = 0
var current_trial_idx: int = 0
var experiment_state: String = "INIT"

var interactive_objects: Array = []
var collected_targets: int = 0
var hazard_violations: int = 0
var start_time: float = 0.0

var current_target_count: int = 0
var current_hazard_count: int = 0

func _ready() -> void:
	# --- PARTICIPANT SETUP ---
	# Assign condition order via Latin Square based on participant number.
	# 4×4 square cycled by modulo so 30 participants distribute evenly across rows
	# (rows 0–1 get 8 participants, rows 2–3 get 7) instead of collapsing P25–30
	# onto row 3 with the previous /6 + clamp scheme.
	var latin_row = (participant_number - 1) % 4
	condition_order = LATIN_SQUARE[latin_row].duplicate()
	var env_row = (participant_number - 1) % 2
	env_order = ENV_ORDER[env_row].duplicate()

	# Set participant ID in the DataLogger
	var pid = "P" + str(participant_number).pad_zeros(2)
	DataLogger.participant_id = pid

	print("============================================")
	print("PARTICIPANT: ", pid, " | Latin Square Row: ", latin_row)
	print("CONDITION ORDER: ", condition_order)
	print("ENV ORDER: ", env_order)
	print("============================================")
	
	# Shuffle seeds to counterbalance layout pairings across participants
	randomize() 
	_moderate_seeds.shuffle()
	_high_seeds.shuffle()
	
	var xr_interface: XRInterface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		print("OpenXR explicitly initialized! Attaching to HMD...")
		get_viewport().use_xr = true
		get_viewport().physics_object_picking = false # Disable picking for VR as it causes stereo rendering error
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	else:
		print("OpenXR not initialized or no headset detected! Falling back to Desktop Mode.")
		_is_desktop_mode = true
		_setup_desktop_fallback()

	# Safety floor to catch the player immediately, preventing them from falling 
	# into the void while waiting indefinitely for tracking.
	await get_tree().process_frame
	var catch_floor = StaticBody3D.new()
	var catch_shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(1000, 1.0, 1000)
	catch_shape.shape = box
	catch_floor.add_child(catch_shape)
	catch_floor.position = Vector3(0, -0.5, 0)
	get_tree().current_scene.add_child(catch_floor)

	# Now we wait until the headset and BOTH controllers are ACTUALLY ready (if in VR).
	if not _is_desktop_mode:
		await _wait_for_tracking()
		await get_tree().create_timer(1.0).timeout

	# Tracking is locked, your real-world offset is known. Center the room exactly around you.
	catch_floor.queue_free()
	# Tutorial and practice always run in the workshop, regardless of env_order,
	# so participants get a stable onboarding before the counterbalanced flow begins.
	_load_environment(EnvironmentKind.WORKSHOP)

	if not skip_tutorial:
		await _run_tutorial()
	if not skip_practice:
		await _run_practice_trial()

	# Onboarding done — load the participant's first counterbalanced environment.
	_load_environment(env_order[0])
	_start_next_trial()

var _is_desktop_mode: bool = false

func _setup_desktop_fallback() -> void:
	# 1. Disable the XR origin
	var xr_origin = get_tree().current_scene.get_node_or_null("XROrigin3D")
	if xr_origin:
		xr_origin.queue_free()
	
	# 2. Instantiate and drop in the DesktopPlayer
	var DesktopPlayerClass = load("res://desktop_player.gd")
	var dp = DesktopPlayerClass.new()
	dp.name = "DesktopPlayer"
	# Start desktop player near the center of the room
	dp.position = Vector3(0, 0, 0)
	get_tree().current_scene.call_deferred("add_child", dp)

func _wait_for_tracking() -> void:
	print("Waiting for headset and controller tracking to stabilize...")
	
	# Wait infinitely until the headset and BOTH controllers are powered on and tracked.
	# If the user takes 20 seconds to put on the headset, this will safely wait.
	while true:
		var head = XRServer.get_tracker("head")
		var left = XRServer.get_tracker("left_hand")
		var right = XRServer.get_tracker("right_hand")
		
		var head_ok = head and head.has_pose("default") and head.get_pose("default").has_tracking_data
		var left_ok = left and left.has_pose("default") and left.get_pose("default").has_tracking_data
		var right_ok = right and right.has_pose("default") and right.get_pose("default").has_tracking_data
		
		if head_ok and left_ok and right_ok:
			print("Tracking confirmed. Proceeding.")
			return
			
		await get_tree().process_frame

# ============================================================================
# TUTORIAL + PRACTICE (onboarding before recorded trials)
# ============================================================================
# Both run in the workshop. Tutorial is a guided 4-step walkthrough that
# spawns one target and one hazard at known positions. Practice is a single
# 5-target / 3-hazard moderate-clutter trial with logging *disabled* so the
# participant can rehearse the task once before recording starts.

func _run_tutorial() -> void:
	experiment_state = "TUTORIAL"
	# Force the easiest condition (B — all cues on) so every modality fires
	# during tutorial regardless of which condition the participant draws first.
	CueScheduler.current_condition = CueScheduler.ExperimentCondition.STATIC_TRIMODAL
	DataLogger.log_event("tutorial_started", {})
	print("\n=== TUTORIAL START ===")

	var msg := _show_vr_message(
		"Welcome!\n\nIn this study you'll find tools and avoid hazards.\n\nThis tutorial walks you through the controls.",
		0.0
	)
	await get_tree().create_timer(6.0).timeout
	if is_instance_valid(msg): msg.queue_free()

	# --- Step 1: grab a target ---
	msg = _show_vr_message(
		"GREEN cubes are TARGETS.\nUse your grip button to grab one.",
		0.0
	)
	var tutorial_target_pos := _room_center + Vector3(0.5, 0.95, -0.5)
	var tutorial_target := _spawn_object_at_for_tutorial(tutorial_target_pos, SemanticObject.SemanticClass.TARGET)
	# Wait until the participant grabs it (signal will fire `_is_collected`)
	await _wait_for_grab(tutorial_target, 60.0)
	if is_instance_valid(msg): msg.queue_free()
	if is_instance_valid(tutorial_target):
		CueScheduler.unregister_object(tutorial_target)
		tutorial_target.queue_free()
	interactive_objects.clear()

	msg = _show_vr_message("Great!\nGreen tools = collect.", 3.0)
	await get_tree().create_timer(3.0).timeout

	# --- Step 2: notice a hazard behind you ---
	# Spawn an off-screen hazard, let the cues alert the participant.
	msg = _show_vr_message(
		"A RED hazard just appeared behind you.\nTurn around — you should hear and feel it.",
		0.0
	)
	var cam_pos := PlayerContext.get_camera_position()
	var cam_fwd := PlayerContext.get_camera_forward()
	var hazard_pos := cam_pos + (-cam_fwd * 1.6) + Vector3(0, -0.6, 0)
	hazard_pos.y = 0.95
	var tutorial_hazard := _spawn_object_at_for_tutorial(hazard_pos, SemanticObject.SemanticClass.HAZARD)
	# Wait until the participant looks at it (in_fov for ≥ 1 s) OR 30 s timeout
	await _wait_for_fov_dwell(tutorial_hazard, 1.0, 30.0)
	if is_instance_valid(msg): msg.queue_free()

	msg = _show_vr_message(
		"Red objects = HAZARDS.\nDo NOT grab them.\nThey have a danger zone — stay clear.",
		5.0
	)
	await get_tree().create_timer(5.0).timeout
	if is_instance_valid(tutorial_hazard):
		CueScheduler.unregister_object(tutorial_hazard)
		tutorial_hazard.queue_free()
	interactive_objects.clear()

	# --- Step 3: closing message ---
	msg = _show_vr_message(
		"Good. Now you'll do one practice trial:\nfind 5 targets, avoid 3 hazards.\nStarting in 4 seconds…",
		4.0
	)
	await get_tree().create_timer(4.0).timeout

	DataLogger.log_event("tutorial_ended", {})
	print("=== TUTORIAL END ===\n")


func _run_practice_trial() -> void:
	experiment_state = "PRACTICE"
	CueScheduler.current_condition = CueScheduler.ExperimentCondition.STATIC_TRIMODAL
	DataLogger.log_event("practice_started", {})
	print("\n=== PRACTICE TRIAL START (logging disabled) ===")

	# Reuse the moderate-trial spec but DO NOT call DataLogger.start_recording().
	current_target_count = moderate_trial["targets"]
	current_hazard_count = moderate_trial["hazards"]
	var background_count: int = moderate_trial["total_objects"] - current_target_count - current_hazard_count

	seed(9999)  # fixed practice seed — same layout for every participant
	var reachable := _spawn_zones.filter(func(z: Dictionary) -> bool: return z["reachable"])
	var placed: Array = []

	for i in range(current_target_count):
		var p := _pick_zone_and_spawn(reachable, placed)
		placed.append(p)
		_spawn_object_at(p, SemanticObject.SemanticClass.TARGET)
	for i in range(current_hazard_count):
		var p := _pick_zone_and_spawn(reachable, placed)
		placed.append(p)
		_spawn_object_at(p, SemanticObject.SemanticClass.HAZARD)
	for i in range(background_count):
		var p := _pick_zone_and_spawn(_spawn_zones, placed)
		placed.append(p)
		_spawn_object_at(p, SemanticObject.SemanticClass.BACKGROUND)

	collected_targets = 0
	hazard_violations = 0
	proximity_violations = 0
	start_time = Time.get_ticks_msec() / 1000.0
	# Note: NOT calling DataLogger.start_recording() — practice data isn't analysed.

	# Wait until all targets collected OR 90 s timeout
	var deadline_s: float = (Time.get_ticks_msec() / 1000.0) + 90.0
	while collected_targets < current_target_count and Time.get_ticks_msec() / 1000.0 < deadline_s:
		await get_tree().process_frame

	# Cleanup practice objects
	for obj in interactive_objects:
		if is_instance_valid(obj):
			CueScheduler.unregister_object(obj)
			obj.queue_free()
	interactive_objects.clear()

	DataLogger.log_event("practice_ended", {
		"collected": collected_targets,
		"hazard_grab_violations": hazard_violations,
		"proximity_violations": proximity_violations,
	})
	print("=== PRACTICE TRIAL END (collected %d/%d) ===\n" % [collected_targets, current_target_count])

	var msg := _show_vr_message(
		"Practice complete. The recorded trials begin in 5 seconds.",
		5.0
	)
	await get_tree().create_timer(5.0).timeout
	if is_instance_valid(msg): msg.queue_free()


# Tutorial helpers -----------------------------------------------------------
func _spawn_object_at_for_tutorial(pos: Vector3, semantic_class: int) -> SemanticObject:
	# Identical to _spawn_object_at except we return the spawned object so
	# tutorial steps can inspect it. Also prefixes the name for clarity in
	# the scene tree.
	var obj: SemanticObject = object_scene.instantiate()
	obj.semantic_type = semantic_class
	obj.name = "Tutorial_%s" % SemanticObject.SemanticClass.keys()[semantic_class]
	get_tree().current_scene.add_child(obj)
	interactive_objects.append(obj)

	obj.global_position = pos
	if obj.mesh_instance and obj.mesh_instance.material_override:
		match semantic_class:
			SemanticObject.SemanticClass.TARGET:
				obj.mesh_instance.material_override.albedo_color = Color(0.2, 0.8, 0.2)
			SemanticObject.SemanticClass.HAZARD:
				obj.mesh_instance.material_override.albedo_color = Color(0.8, 0.2, 0.2)

	CueScheduler.register_object(obj)
	if not obj.object_collected.is_connected(_on_tutorial_object_grabbed):
		obj.object_collected.connect(_on_tutorial_object_grabbed)
	return obj


func _on_tutorial_object_grabbed(_obj: SemanticObject, _type: int) -> void:
	# In tutorial we don't score, just acknowledge the grab so the dwell
	# wait function can release.
	pass


func _wait_for_grab(obj: SemanticObject, timeout_s: float) -> void:
	var deadline := Time.get_ticks_msec() / 1000.0 + timeout_s
	while is_instance_valid(obj) and not obj._is_collected and Time.get_ticks_msec() / 1000.0 < deadline:
		await get_tree().process_frame


func _wait_for_fov_dwell(obj: SemanticObject, dwell_s: float, timeout_s: float) -> void:
	var deadline := Time.get_ticks_msec() / 1000.0 + timeout_s
	while is_instance_valid(obj) and obj.time_in_fov < dwell_s and Time.get_ticks_msec() / 1000.0 < deadline:
		await get_tree().process_frame


# ============================================================================
# ENVIRONMENT DISPATCH (Workshop / Kitchen)
# ============================================================================
func _load_environment(kind: int) -> void:
	if _env_builder:
		_env_builder.cleanup()
		_env_builder = null

	var cam_pos := PlayerContext.get_camera_position()
	_room_center = Vector3(cam_pos.x, 0.0, cam_pos.z)

	match kind:
		EnvironmentKind.WORKSHOP:
			_env_builder = WorkshopEnvironment.new()
		EnvironmentKind.KITCHEN:
			_env_builder = KitchenEnvironment.new()
		_:
			push_error("Unknown EnvironmentKind: %s" % kind)
			return

	_env_builder.build(get_tree().current_scene, _room_center)
	_spawn_zones = _env_builder.define_spawn_zones()

	var env_label := "workshop" if kind == EnvironmentKind.WORKSHOP else "kitchen"
	DataLogger.log_event("environment_loaded", {
		"environment": env_label,
		"n_zones": _spawn_zones.size(),
		"n_reachable": _spawn_zones.filter(func(z): return z["reachable"]).size(),
	})
	print("Environment loaded: %s (%d zones, %d reachable)" % [
		env_label, _spawn_zones.size(),
		_spawn_zones.filter(func(z): return z["reachable"]).size()
	])


# Legacy stub kept so any existing references compile; delegates to the
# environment dispatcher above.
func _legacy_unused_define_spawn_zones() -> void:
	var c = _room_center
	_spawn_zones.clear()
	
	# --- NEAR ZONES (< 1.5m from player start) ---
	# Central workbench top surface (surface Y = 0.81) → Object origin = 0.885
	_spawn_zones.append({"origin": c + Vector3(0.3, 0.885, -0.5), "size": Vector3(1.2, 0.1, 0.5), "reachable": true, "label": "workbench_top"})
	
	# --- MEDIUM ZONES (1.5–3.0m from center) ---
	# Corner table (SW corner) (surface Y = 0.81) → Object origin = 0.885
	_spawn_zones.append({"origin": c + Vector3(-2.0, 0.885, 2.0), "size": Vector3(0.7, 0.1, 0.4), "reachable": true, "label": "corner_table_SW"})
	
	# North wall low shelf (surface Y = 1.22) → Object origin = 1.295
	_spawn_zones.append({"origin": c + Vector3(0.0, 1.295, -2.7), "size": Vector3(2.4, 0.1, 0.25), "reachable": true, "label": "shelf_N_low"})
	
	# East wall shelf (surface Y = 1.22) → Object origin = 1.295
	_spawn_zones.append({"origin": c + Vector3(2.7, 1.295, -0.5), "size": Vector3(0.25, 0.1, 1.6), "reachable": true, "label": "shelf_E"})
	# --- BACKGROUND-ONLY ZONES (unreachable, visual clutter only) ---
	# Left vacant for future additions. The high shelf brackets were removed because
	# the wooden board is missing in the physical scene, causing floating cubes.
	
	print("Spawn zones defined: ", _spawn_zones.size(), " total (", 
		_spawn_zones.filter(func(z): return z["reachable"]).size(), " reachable, ",
		_spawn_zones.filter(func(z): return not z["reachable"]).size(), " background-only)")

# ============================================================================
# SPAWN PLACEMENT ENGINE (Rejection Sampling + Constraints)
# ============================================================================
func _generate_spawn_position(zone: Dictionary) -> Vector3:
	var half = zone["size"] * 0.5
	return zone["origin"] + Vector3(
		randf_range(-half.x, half.x),
		0.0,  # Keep objects flat on the surface
		randf_range(-half.z, half.z)
	)

func _is_valid_spawn(pos: Vector3, existing_positions: Array, min_dist: float) -> bool:
	for existing in existing_positions:
		if pos.distance_to(existing) < min_dist:
			return false
	return true

func _pick_zone_and_spawn(allowed_zones: Array, existing_positions: Array, fallback_zones: Array = []) -> Vector3:
	# Try zones in random order with rejection sampling
	var shuffled_zones = allowed_zones.duplicate()
	shuffled_zones.shuffle()
	
	# PASS 1: Strict distance packing
	for zone in shuffled_zones:
		for _attempt in range(MAX_SPAWN_RETRIES):
			var candidate = _generate_spawn_position(zone)
			if _is_valid_spawn(candidate, existing_positions, MIN_SPAWN_DISTANCE):
				return candidate
				
	# PASS 2: Relaxed distance packing (partial clipping allowed)
	push_warning("Spawn phase 1 failed. Relaxing distance threshold.")
	for zone in shuffled_zones:
		for _attempt in range(MAX_SPAWN_RETRIES):
			var candidate = _generate_spawn_position(zone)
			if _is_valid_spawn(candidate, existing_positions, 0.22):
				return candidate
	
	# PASS 3: Zone Expansion Fallback
	if not fallback_zones.is_empty():
		push_warning("Allowed zones critically full. Escalating to fallback zones.")
		return _pick_zone_and_spawn(fallback_zones, existing_positions, [])
	
	# PASS 4: Absolute fallback (distribute randomly anywhere inside the zone, ignore overlaps completely)
	push_warning("Spawn placement critically failed — forcing overlapping placement")
	return _generate_spawn_position(shuffled_zones[0])

func _start_next_trial() -> void:
	if current_condition_idx >= condition_order.size():
		return
		
	_clean_up_trial()
	CueScheduler.current_condition = condition_order[current_condition_idx]
	
	var t_spec = trial_order[current_trial_idx]
	current_target_count = t_spec["targets"]
	current_hazard_count = t_spec["hazards"]
	var total_spawn = t_spec["total_objects"]
	var background_count = total_spawn - current_target_count - current_hazard_count
	
	# Lock the PRNG to a specific seed for reproducible, controlled trial templates
	var current_seed = _moderate_seeds[current_condition_idx] if t_spec["name"] == "moderate" else _high_seeds[current_condition_idx]
	seed(current_seed)
	
	# Separate zones by reachability
	var reachable_zones = _spawn_zones.filter(func(z): return z["reachable"])
	var background_zones = _spawn_zones.duplicate()  # Background can go ANYWHERE
	
	var placed_positions: Array = []
	
	# -------------------------------------------------------------------
	# CONSTRAINED RANDOMIZATION RULES
	# -------------------------------------------------------------------
	# Rule 1: Targets go on reachable surfaces only
	# Rule 2: Hazards go on reachable surfaces only  
	# Rule 3: Background fills ALL zones (including high shelves for occlusion)
	# Rule 4: Ensure objects are spread across multiple zones (not all clustered)
	# Rule 5: At least 1 target and 1 hazard start behind the player (off-screen)
	
	# Determine which zones are "behind" the player at trial start
	var cam_pos = PlayerContext.get_camera_position()
	var cam_fwd = PlayerContext.get_camera_forward()
	
	var behind_zones = reachable_zones.filter(func(z):
		var dir_to_zone = (z["origin"] - cam_pos).normalized()
		return cam_fwd.dot(dir_to_zone) < -0.1  # Behind = negative dot product
	)
	var front_zones = reachable_zones.filter(func(z):
		var dir_to_zone = (z["origin"] - cam_pos).normalized()
		return cam_fwd.dot(dir_to_zone) >= -0.1
	)
	
	# If we can't cleanly separate front/behind, fall back to all reachable
	if behind_zones.is_empty():
		behind_zones = reachable_zones
	if front_zones.is_empty():
		front_zones = reachable_zones
	
	# --- SPAWN TARGETS ---
	# First target: forced behind player (off-screen at start)
	var first_target_pos = _pick_zone_and_spawn(behind_zones, placed_positions, reachable_zones)
	placed_positions.append(first_target_pos)
	_spawn_object_at(first_target_pos, SemanticObject.SemanticClass.TARGET)
	
	# Remaining targets: spread across all reachable zones
	for i in range(current_target_count - 1):
		var pos = _pick_zone_and_spawn(reachable_zones, placed_positions)
		placed_positions.append(pos)
		_spawn_object_at(pos, SemanticObject.SemanticClass.TARGET)
	
	# --- SPAWN HAZARDS ---
	# First hazard: forced behind player (off-screen at start)
	var first_hazard_pos = _pick_zone_and_spawn(behind_zones, placed_positions, reachable_zones)
	placed_positions.append(first_hazard_pos)
	_spawn_object_at(first_hazard_pos, SemanticObject.SemanticClass.HAZARD)
	
	# Remaining hazards: spread across all reachable zones
	for i in range(current_hazard_count - 1):
		var pos = _pick_zone_and_spawn(reachable_zones, placed_positions)
		placed_positions.append(pos)
		_spawn_object_at(pos, SemanticObject.SemanticClass.HAZARD)
	
	# --- SPAWN BACKGROUND ---
	for i in range(background_count):
		var pos = _pick_zone_and_spawn(background_zones, placed_positions)
		placed_positions.append(pos)
		_spawn_object_at(pos, SemanticObject.SemanticClass.BACKGROUND)

	# CRITICAL: Do not start trial timer or logging until tracking is verified alive
	if not _is_desktop_mode:
		await _wait_for_tracking()

	start_time = Time.get_ticks_msec() / 1000.0
	experiment_state = "RUNNING"
	DataLogger.start_recording()
	
	var condition_label = _get_condition_label()
	print("\n========================================================")
	print("STARTING CONDITION: ", condition_label, " | TRIAL: ", t_spec["name"])
	print("Clutter Level: ", total_spawn, " objects (", current_target_count, "T / ", current_hazard_count, "H / ", background_count, "B)")
	print("Task: Find ", current_target_count, " green targets. Avoid red hazards!")
	print("========================================================\n")

func _spawn_object_at(pos: Vector3, semantic_class: int) -> void:
	var obj = object_scene.instantiate()
	# CRITICAL: Set semantic_type BEFORE add_child so _ready() sees the correct
	# type and creates outline rings, emission, particles, and danger zones.
	obj.semantic_type = semantic_class
	get_tree().current_scene.add_child(obj)
	interactive_objects.append(obj)
	
	obj.global_position = pos
	obj.rotation.y = randf_range(0, TAU)  # Random yaw for visual variety
	
	if obj.mesh_instance and obj.mesh_instance.material_override:
		match semantic_class:
			SemanticObject.SemanticClass.TARGET:
				obj.mesh_instance.material_override.albedo_color = Color(0.2, 0.8, 0.2)
			SemanticObject.SemanticClass.HAZARD:
				obj.mesh_instance.material_override.albedo_color = Color(0.8, 0.2, 0.2)
			SemanticObject.SemanticClass.BACKGROUND:
				obj.mesh_instance.material_override.albedo_color = Color(0.5, 0.5, 0.5)
	
	CueScheduler.register_object(obj)
	if not obj.object_collected.is_connected(_on_object_grabbed):
		obj.object_collected.connect(_on_object_grabbed)
	# Hazard danger zone proximity signal
	if semantic_class == SemanticObject.SemanticClass.HAZARD:
		if not obj.hazard_zone_entered.is_connected(_on_hazard_zone_breach):
			obj.hazard_zone_entered.connect(_on_hazard_zone_breach)

# ============================================================================
# TRIAL LIFECYCLE
# ============================================================================
var proximity_violations: int = 0  # Separate counter for proximity breaches

func _clean_up_trial() -> void:
	for obj in interactive_objects:
		if is_instance_valid(obj):
			CueScheduler.unregister_object(obj)
			obj.queue_free()
	interactive_objects.clear()
	collected_targets = 0
	hazard_violations = 0
	proximity_violations = 0

func _on_object_grabbed(obj: SemanticObject, type: int) -> void:
	if experiment_state != "RUNNING" or not is_instance_valid(obj):
		return
		
	if type == SemanticObject.SemanticClass.TARGET:
		collected_targets += 1
		DataLogger.log_event("target_collected", {"target_id": obj.get_instance_id(), "current_total": collected_targets})
		print("[SUCCESS] Collected Target! (", collected_targets, "/", current_target_count, ")")
		CueScheduler.unregister_object(obj)
		# Use drop_and_free() to safely release XR Tools grab state before destroying.
		# Raw queue_free() triggers _exit_tree() while the grab driver is still active,
		# corrupting the controller state and flinging the player out of the room.
		obj.drop_and_free()
		
		if collected_targets >= current_target_count:
			_end_trial()
			
	elif type == SemanticObject.SemanticClass.HAZARD:
		# Grabbing a hazard = SEVERE violation (worst case)
		hazard_violations += 1
		DataLogger.log_event("hazard_grab_violation", {
			"hazard_id": obj.get_instance_id(),
			"severity": "severe",
			"total_grab_violations": hazard_violations
		})
		print("[SEVERE] Grabbed a Hazard! Total Grab Violations: ", hazard_violations)
		CueScheduler.unregister_object(obj)
		obj.drop_and_free()

func _on_hazard_zone_breach(obj: SemanticObject) -> void:
	if experiment_state != "RUNNING" or not is_instance_valid(obj):
		return
	# Proximity violation — hazard stays in scene (it's a persistent danger)
	proximity_violations += 1
	print("[PROXIMITY] Body/hand entered hazard danger zone! Total: ", proximity_violations)

func _end_trial() -> void:
	experiment_state = "ENDING_TRIAL"
	var completion_time = (Time.get_ticks_msec() / 1000.0) - start_time
	var condition_label = _get_condition_label()
	var t_spec = trial_order[current_trial_idx]
	
	var env_label := "workshop" if env_order[_current_env_idx] == EnvironmentKind.WORKSHOP else "kitchen"
	var trial_label := "%s_%s_%s" % [condition_label, env_label, t_spec["name"]]
	DataLogger.log_trial_summary(trial_label, collected_targets, hazard_violations, proximity_violations, completion_time)
	DataLogger.stop_recording()
	
	print("\n=== TRIAL COMPLETE ===")
	print("Condition: ", condition_label, " | Type: ", t_spec["name"])
	print("Time taken: ", snapped(completion_time, 0.01), "s")
	print("Grab Violations: ", hazard_violations, " | Proximity Violations: ", proximity_violations)
	
	current_trial_idx += 1
	
	if current_trial_idx >= trial_order.size():
		experiment_state = "PAUSED"
		print("\n**************************************************************")
		print("CONDITION BLOCK COMPLETE!")
		print(">> PLEASE INSTRUCT PARTICIPANT TO REMOVE HEADSET <<")
		print(">> ADMINISTER NASA-TLX SURVEY FOR CONDITION: ", condition_label, " <<")
		print(">> ONCE SURVEY IS FINISHED, PRESS [SPACEBAR] TO START NEXT CONDITION <<")
		print("**************************************************************\n")
		
		# Show "Take off headset" VR message
		_show_vr_message("BLOCK COMPLETE\nPlease remove headset for survey", 0.0) # 0 = infinite
		_play_ui_sound(1.5) # High pitch success
		
		_clean_up_trial()
	else:
		print("\n... Resetting room for next trial in 3 seconds ...")
		var msg = _show_vr_message("PHASE COMPLETE\nPreparing next phase...", 3.0)
		_play_ui_sound(0.8) # Lower pitch chime
		
		await get_tree().create_timer(3.0).timeout
		if is_instance_valid(msg):
			msg.queue_free()
		_start_next_trial()

# --- VR UI Helpers ---
var _current_vr_message: Label3D = null

func _show_vr_message(text: String, duration: float) -> Label3D:
	if is_instance_valid(_current_vr_message):
		_current_vr_message.queue_free()
		
	var msg = Label3D.new()
	msg.text = text
	msg.pixel_size = 0.005
	msg.render_priority = 5
	msg.no_depth_test = true # Always visible through furniture
	msg.billboard = BaseMaterial3D.BILLBOARD_ENABLED # Always faces player
	
	var cam_pos = PlayerContext.get_camera_position()
	var cam_fwd = PlayerContext.get_camera_forward()
	
	# CRITICAL: Must be added to scene tree BEFORE accessing global transforms/positions!
	get_tree().current_scene.add_child(msg)
	msg.global_position = cam_pos + cam_fwd * 1.5 + Vector3(0, 0.1, 0)
	_current_vr_message = msg
	
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(func(): if is_instance_valid(msg): msg.queue_free())
	
	return msg

func _play_ui_sound(pitch: float) -> void:
	var audio = AudioStreamPlayer.new()
	audio.stream = load("res://beep-01a.wav")
	audio.pitch_scale = pitch
	audio.volume_db = -5.0
	get_tree().current_scene.add_child(audio)
	audio.play()
	audio.finished.connect(audio.queue_free)

var _current_env_idx: int = 0  # 0 → env_order[0]; 1 → env_order[1]


func _input(event: InputEvent) -> void:
	if experiment_state == "PAUSED":
		if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
			print("\n[OPERATOR] Advancing to next condition block...")
			current_condition_idx += 1
			current_trial_idx = 0

			# All 4 conditions complete in current environment? Swap to the
			# second environment if there is one and we haven't already.
			if current_condition_idx >= condition_order.size():
				_current_env_idx += 1
				if _current_env_idx < env_order.size():
					print("\n[OPERATOR] Swapping environment for second half of session.")
					_load_environment(env_order[_current_env_idx])
					current_condition_idx = 0
					_show_vr_message("ENVIRONMENT SWITCH\nReady when you are.", 4.0)
					_play_ui_sound(0.7)
					_start_next_trial()
					return

				experiment_state = "FINISHED"
				print("\n**************************************************************")
				print("ALL BLOCKS COMPLETE. EXPERIMENT SUCCESSFULLY FINISHED.")
				print("Participant: ", DataLogger.participant_id)
				print("Data saved to: ", DataLogger.run_dir)
				print("  Events: ", DataLogger.events_file_path)
				print("  Summary: ", DataLogger.summary_file_path)
				print("**************************************************************\n")

				_show_vr_message("EXPERIMENT FINISHED\nThank you!", 0.0)
				_play_ui_sound(1.2)
			else:
				if is_instance_valid(_current_vr_message):
					_current_vr_message.queue_free()
				_start_next_trial()

func _get_condition_label() -> String:
	var condition_names = {
		CueScheduler.ExperimentCondition.VISUAL_ONLY: "A - Visual Only",
		CueScheduler.ExperimentCondition.STATIC_TRIMODAL: "B - Static Trimodal",
		CueScheduler.ExperimentCondition.ADAPTIVE_NO_BUDGET: "C - Adaptive No Budget",
		CueScheduler.ExperimentCondition.FULL_SYSTEM: "D - Full System",
	}
	return condition_names.get(CueScheduler.current_condition, "Unknown")

# ============================================================================
# Legacy ROOM CONSTRUCTION — replaced by environments/workshop_environment.gd
# Kept here only because deleting the function body would require touching
# every reference; nothing in the current code path calls it. The active
# room build goes through _load_environment() above.
# ============================================================================
func _legacy_unused_build_room() -> void:
	var cam_pos = PlayerContext.get_camera_position()
	_room_center = Vector3(cam_pos.x, 0.0, cam_pos.z)
	var center = _room_center
	var room_size = 6.0
	var wall_height = 3.0
	var wall_thickness = 0.12
	
	# --- FLOOR ---
	var floor_mesh = MeshInstance3D.new()
	var floor_box = BoxMesh.new()
	floor_box.size = Vector3(room_size, 0.05, room_size)
	floor_mesh.mesh = floor_box
	var floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.3, 0.28, 0.25)
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	floor_mesh.position = center + Vector3(0, -0.025, 0)
	get_tree().current_scene.add_child(floor_mesh)
	_add_static_collision(center + Vector3(0, -0.025, 0), Vector3(room_size, 0.05, room_size))
	
	# --- CEILING ---
	var ceil_mesh = MeshInstance3D.new()
	var ceil_box = BoxMesh.new()
	ceil_box.size = Vector3(room_size, 0.1, room_size)
	ceil_mesh.mesh = ceil_box
	var ceil_mat = StandardMaterial3D.new()
	ceil_mat.albedo_color = Color(0.85, 0.82, 0.78)
	ceil_mesh.material_override = ceil_mat
	ceil_mesh.position = center + Vector3(0, wall_height, 0)
	get_tree().current_scene.add_child(ceil_mesh)
	
	# --- WALLS ---
	var wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.55, 0.52, 0.48)
	wall_mat.roughness = 0.85
	var half = room_size * 0.5
	var wall_configs = [
		{"pos": Vector3(0, wall_height * 0.5, -half), "size": Vector3(room_size, wall_height, wall_thickness)},
		{"pos": Vector3(0, wall_height * 0.5,  half), "size": Vector3(room_size, wall_height, wall_thickness)},
		{"pos": Vector3(-half, wall_height * 0.5, 0), "size": Vector3(wall_thickness, wall_height, room_size)},
		{"pos": Vector3( half, wall_height * 0.5, 0), "size": Vector3(wall_thickness, wall_height, room_size)},
	]
	for cfg in wall_configs:
		var wall = MeshInstance3D.new()
		var wbox = BoxMesh.new()
		wbox.size = cfg["size"]
		wall.mesh = wbox
		wall.material_override = wall_mat
		wall.position = center + cfg["pos"]
		get_tree().current_scene.add_child(wall)
		_add_static_collision(center + cfg["pos"], cfg["size"])
	
	# =================================================================
	# FURNITURE — Creates clutter AND occlusion sightline breaks
	# =================================================================
	var wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.45, 0.3, 0.15)
	wood_mat.roughness = 0.7
	var metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.4, 0.42, 0.44)
	metal_mat.roughness = 0.5
	metal_mat.metallic = 0.3
	var shelf_mat = StandardMaterial3D.new()
	shelf_mat.albedo_color = Color(0.38, 0.36, 0.34)
	
	# --- CENTRAL WORKBENCH (primary occlusion barrier) ---
	# 1.6m x 0.8m, 0.75m tall, slightly off-center
	var bench_pos = center + Vector3(0.3, 0.375, -0.5)
	var bench_size = Vector3(1.6, 0.75, 0.8)
	_add_furniture(bench_pos, bench_size, wood_mat)
	# Workbench top surface (thin slab on top for visual clarity)
	var bench_top_pos = center + Vector3(0.3, 0.79, -0.5)
	_add_furniture_visual(bench_top_pos, Vector3(1.7, 0.04, 0.9), wood_mat)
	
	# --- TOOL CART / CABINET (secondary occlusion, SE area) ---
	# 0.6m x 0.6m, 1.2m tall — tall enough to block sightlines
	var cart_pos = center + Vector3(1.8, 0.6, 1.0)
	var cart_size = Vector3(0.6, 1.2, 0.6)
	_add_furniture(cart_pos, cart_size, metal_mat)
	
	# --- STORAGE DIVIDER (west side sightline break) ---
	# Thin partition 0.2m deep, 1.5m tall, 1.2m wide
	var divider_pos = center + Vector3(-1.5, 0.75, 0.0)
	var divider_size = Vector3(0.2, 1.5, 1.2)
	_add_furniture(divider_pos, divider_size, metal_mat)
	
	# --- CORNER TABLE (SW corner) ---
	# 1.0m x 0.6m, 0.75m tall
	var ctable_pos = center + Vector3(-2.0, 0.375, 2.0)
	var ctable_size = Vector3(1.0, 0.75, 0.6)
	_add_furniture(ctable_pos, ctable_size, wood_mat)
	var ctable_top_pos = center + Vector3(-2.0, 0.79, 2.0)
	_add_furniture_visual(ctable_top_pos, Vector3(1.1, 0.04, 0.7), wood_mat)
	
	# --- NORTH WALL SHELVES (2 tiers) ---
	# Low shelf at y=1.2 (reachable)
	var shelf_n_low_pos = center + Vector3(0.0, 1.2, -2.8)
	_add_furniture_visual(shelf_n_low_pos, Vector3(3.0, 0.04, 0.4), shelf_mat)
	_add_static_collision(shelf_n_low_pos, Vector3(3.0, 0.04, 0.4))
	# High shelf at y=2.0 (background only)
	var shelf_n_high_pos = center + Vector3(0.0, 2.0, -2.8)
	_add_furniture_visual(shelf_n_high_pos, Vector3(3.0, 0.04, 0.4), shelf_mat)
	_add_static_collision(shelf_n_high_pos, Vector3(3.0, 0.04, 0.4))
	# Shelf uprights
	for ux in [-1.4, 1.4]:
		var upright_pos = center + Vector3(ux, 1.6, -2.85)
		_add_furniture_visual(upright_pos, Vector3(0.04, 1.8, 0.06), shelf_mat)
	
	# --- EAST WALL SHELF (1 tier at y=1.2, reachable) ---
	var shelf_e_pos = center + Vector3(2.8, 1.2, -0.5)
	_add_furniture_visual(shelf_e_pos, Vector3(0.4, 0.04, 2.0), shelf_mat)
	_add_static_collision(shelf_e_pos, Vector3(0.4, 0.04, 2.0))
	
	# --- LIGHTS (4 ceiling lights for even illumination) ---
	var light_positions = [
		center + Vector3(-1.2, wall_height - 0.15, -1.2),
		center + Vector3( 1.2, wall_height - 0.15, -1.2),
		center + Vector3(-1.2, wall_height - 0.15,  1.2),
		center + Vector3( 1.2, wall_height - 0.15,  1.2),
	]
	for lpos in light_positions:
		var light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.95, 0.85)
		light.light_energy = 1.8
		light.omni_range = 5.0
		light.shadow_enabled = true
		light.position = lpos
		get_tree().current_scene.add_child(light)
		# Light fixture visual
		var fixture = MeshInstance3D.new()
		var fbox = BoxMesh.new()
		fbox.size = Vector3(0.6, 0.04, 0.15)
		fixture.mesh = fbox
		var fix_mat = StandardMaterial3D.new()
		fix_mat.albedo_color = Color(0.9, 0.9, 0.9)
		fix_mat.emission_enabled = true
		fix_mat.emission = Color(1.0, 0.95, 0.85)
		fix_mat.emission_energy_multiplier = 1.5
		fixture.material_override = fix_mat
		fixture.position = lpos
		get_tree().current_scene.add_child(fixture)
	
	# --- START MARKER (torus on the floor at player spawn) ---
	var marker = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.4
	torus.outer_radius = 0.55
	torus.rings = 32
	torus.ring_segments = 16
	marker.mesh = torus
	var marker_mat = StandardMaterial3D.new()
	marker_mat.albedo_color = Color(0.1, 0.8, 0.8, 0.7)
	marker_mat.emission_enabled = true
	marker_mat.emission = Color(0.0, 0.9, 0.9)
	marker_mat.emission_energy_multiplier = 2.0
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.material_override = marker_mat
	marker.position = center + Vector3(0, -0.27, 0)
	marker.rotation_degrees.x = 90.0
	get_tree().current_scene.add_child(marker)
	
	print("Room built: 6m cluttered workshop with occlusion barriers and ", _spawn_zones.size(), " spawn zones.")

# Helper: add a furniture piece with BOTH visual mesh and solid physics collision
func _add_furniture(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mesh_inst = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	get_tree().current_scene.add_child(mesh_inst)
	_add_static_collision(pos, size)

# Helper: add a furniture piece with ONLY visual mesh (collision added separately if needed)
func _add_furniture_visual(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mesh_inst = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	get_tree().current_scene.add_child(mesh_inst)

# Helper to add a StaticBody3D + CollisionShape3D at a world position
func _add_static_collision(pos: Vector3, size: Vector3) -> void:
	var body = StaticBody3D.new()
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	get_tree().current_scene.add_child(body)
