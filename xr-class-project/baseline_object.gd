@tool
extends XRToolsPickable
class_name SemanticObject

enum SemanticClass { HAZARD, TARGET, BACKGROUND }
enum FeedbackState { UNDETECTED, ALERTING, GUIDING, CONFIRMING }

signal object_collected(obj: SemanticObject, type: SemanticClass)
signal hazard_zone_entered(obj: SemanticObject)  # Proximity violation (hand/body in danger zone)

@export var semantic_type: SemanticClass = SemanticClass.BACKGROUND

@export var max_haptic_intensity: float = 1.0
@export var max_glow_intensity: float = 1.5
# activation_radius is used only by Conditions A/B (proximity-based feedback).
# In Conditions C/D the empirical β model uses categorical distance bands instead.
@export var activation_radius: float = 5.0
# Stevens psychophysical exponents — values grounded in published cross-modal
# perceptual scaling work. Each is exposed in the inspector for sensitivity.
#   Visual brightness:   γ ≈ 0.33–0.50  (Stevens 1957)
#   Auditory loudness:   γ ≈ 0.30–0.67  (Stevens 1957; depends on stimulus type)
#   Vibrotactile (200Hz): γ ≈ 0.95     (Verrillo 1985; near-linear at typical
#                                       VR controller frequencies)
@export_range(0.3, 0.8) var perception_gamma: float = 0.50  # Visual:  1/d + Stevens brightness
@export_range(0.4, 0.8) var audio_gamma: float       = 0.60  # Audio:   1/d² + Stevens loudness
@export_range(0.6, 1.0) var haptic_gamma: float      = 0.90  # Haptic:  1/d^1.5 + vibrotactile (Verrillo 1985)

@onready var mesh_instance = $MeshInstance3D
@onready var audio_player = $AudioStreamPlayer3D

var current_state: FeedbackState = FeedbackState.UNDETECTED
var proposed_state: FeedbackState = FeedbackState.UNDETECTED

# Timing / Hysteresis Tracking
var time_above_alert_threshold := 0.0
var time_in_current_state := 0.0
var cooldown_remaining := 0.0

# --- Empirical priority (Section 11.1 of the plan) ---
# priority_score = raw β-sum (units depend on Phase 1 fit)
# priority_norm  = priority_score / B_MAX, normalized to [0, 1] for thresholding
var priority_score := 0.0
var priority_norm := 0.0
var distance_band := BandDiscretizer.DistanceBand.FAR
var unattended_band := BandDiscretizer.UnattendedBand.JUST_APPEARED

# Engineering timers
var unattended_time := 0.0
var time_in_fov := 0.0
var alerting_rank := 0  # 0 = top slot (max intensity), 1 = secondary (reduced)
var time_below_release_threshold := 0.0  # Section 11.3: 300ms hold before exit

var _material: StandardMaterial3D
var _haptic_timer: float = 0.0
var _visual_timer: float = 0.0
var _confirming_chime_played := false
var _confirming_haptic_fired := false
var _is_collected := false     # Prevents double-collection from rapid clicks/physics
var _base_pitch_offset := 0.0  # Per-object pitch variation for sound identity
var _particles: GPUParticles3D = null

# --- Semantic Audio/Haptic Parameters (set per-class in _ready) ---
var _haptic_freq: float = 12.0   # Hz — vibration frequency
var _haptic_dur: float = 0.08    # seconds — pulse duration

# --- Pulsing Outline Ring ---
var _outline_mesh: MeshInstance3D = null
var _outline_material: StandardMaterial3D = null
const OUTLINE_SCALE_BASE := 1.35        # Resting scale multiplier vs base mesh
const OUTLINE_SCALE_BREATH := 0.15      # Breathing amplitude
const OUTLINE_LERP_SPEED := 6.0         # Alpha interpolation speed
const VISUAL_D_MIN := 0.5               # Closest effective feedback distance (m)
const VISUAL_D_MAX := 4.0               # Farthest effective feedback distance (m)

# Study Metrics Tracking
var _has_been_noticed := false
var min_distance_to_player := 9999.0

# Hazard Danger Zone
var _danger_zone: Area3D = null
var _danger_zone_triggered := false
var _danger_zone_cooldown := 0.0
const DANGER_ZONE_RADIUS := 0.6  # meters — hand/body breach radius
const DANGER_ZONE_COOLDOWN := 3.0  # seconds between repeated violations

# ============================================================================
# OPERATIONAL DEFINITIONS (For Study Metrics)
# ============================================================================
# 1. First Notice: The first moment the object remains within the head-directed
#    Field-of-View (45-degree cone) continuously for >= 150 ms. (Filters out saccades).
const FIRST_NOTICE_DWELL_MS := 0.15

# 2. Attention Proxy (Alerting -> Guiding):
#    Continuous gaze tracking via head-forward vector (dot product > 0.7).

# 3. Guiding Success (Guiding -> Confirming):
#   Achieved when the player's physical hand reaches within 0.45m of the object
#   OR when attention is sustained on the object for >= 300ms.
# ============================================================================

func _ready() -> void:
	super._ready() # Initialize XRToolsPickable logic
	
	# Keep objects static until intentionally grabbed — prevents drifting on touch.
	# XR Tools handles unfreezing during pickup and re-freezing on drop.
	freeze = true
	
	# Connect to inherent XR Tools pickable signals
	picked_up.connect(_on_picked_up)
	dropped.connect(_on_dropped)
	
	if mesh_instance and mesh_instance.mesh:
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color(0.15, 0.15, 0.15) # Dark albedo prevents ACES tonemap blowout
		_material.emission_enabled = true
		# Emission color driven by semantic type — fixed low floor for ambient visibility
		match semantic_type:
			SemanticClass.HAZARD:
				_material.emission = Color(1.0, 0.3, 0.0)  # Warning orange-red
				_material.emission_energy_multiplier = 0.3  # Fixed subtle glow
			SemanticClass.TARGET:
				_material.emission = Color(0.2, 1.0, 0.3)  # Clear green
				_material.emission_energy_multiplier = 0.3  # Fixed subtle glow
			SemanticClass.BACKGROUND:
				_material.emission = Color(0.7, 0.7, 0.8)  # Dim cool white
				_material.emission_energy_multiplier = 0.0  # No glow for clutter
		mesh_instance.material_override = _material
	
	# Section 9.1: Configure Audio Cone for directional behavior
	if audio_player:
		audio_player.emission_angle_enabled = true
		audio_player.emission_angle_degrees = 60.0
		audio_player.emission_angle_filter_attenuation_db = -12.0
		# Replace the WAV file stream with a procedurally generated semantic tone
		audio_player.stream = _generate_semantic_audio()
	
	# Per-object pitch offset for sound identity (small random jitter)
	_base_pitch_offset = randf_range(-0.08, 0.08)
	
	# Semantic haptic parameters — ecologically valid per-class feedback
	match semantic_type:
		SemanticClass.HAZARD:
			_haptic_freq = 18.0   # Sharp, buzzy warning pulse
			_haptic_dur = 0.05    # Staccato — snappy and alarming
		SemanticClass.TARGET:
			_haptic_freq = 6.0    # Gentle, inviting rumble
			_haptic_dur = 0.12    # Smooth — warm and guiding
		SemanticClass.BACKGROUND:
			_haptic_freq = 10.0   # Neutral (rarely used)
			_haptic_dur = 0.08
	
	# GPUParticles3D for visual state feedback (Section 7.1A)
	_particles = GPUParticles3D.new()
	_particles.amount = 12
	_particles.lifetime = 1.5
	_particles.emitting = false
	_particles.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	var pmat = ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 1, 0)
	pmat.spread = 30.0
	pmat.initial_velocity_min = 0.5
	pmat.initial_velocity_max = 1.5
	pmat.gravity = Vector3(0, -0.3, 0)
	pmat.scale_min = 0.03
	pmat.scale_max = 0.08
	match semantic_type:
		SemanticClass.HAZARD:
			pmat.color = Color(1.0, 0.4, 0.1, 0.8)
		SemanticClass.TARGET:
			pmat.color = Color(0.3, 1.0, 0.4, 0.8)
		SemanticClass.BACKGROUND:
			pmat.color = Color(0.7, 0.7, 0.8, 0.5)
	_particles.process_material = pmat
	# Simple quad mesh for particles
	var draw_mesh = QuadMesh.new()
	draw_mesh.size = Vector2(0.06, 0.06)
	_particles.draw_pass_1 = draw_mesh
	add_child(_particles)
	
	# --- PULSING OUTLINE RING (Targets and Hazards only) ---
	if semantic_type != SemanticClass.BACKGROUND:
		_setup_outline_ring()
	
	# --- HAZARD DANGER ZONE ---
	# Only hazards get a proximity violation sphere
	if semantic_type == SemanticClass.HAZARD:
		_setup_danger_zone()

func _setup_outline_ring() -> void:
	_outline_mesh = MeshInstance3D.new()
	var sphere = SphereMesh.new()
	sphere.radius = 0.09  # Slightly larger than the 0.15 box half-extent
	sphere.height = 0.18
	sphere.radial_segments = 24
	sphere.rings = 12
	_outline_mesh.mesh = sphere
	
	_outline_material = StandardMaterial3D.new()
	_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT  # Inverted hull
	_outline_material.no_depth_test = true  # Visible through partial occlusion
	_outline_material.render_priority = 1   # Render on top of base mesh
	
	# Color by semantic class — starts fully transparent
	match semantic_type:
		SemanticClass.TARGET:
			_outline_material.albedo_color = Color(0.2, 1.0, 0.3, 0.0)
		SemanticClass.HAZARD:
			_outline_material.albedo_color = Color(1.0, 0.3, 0.0, 0.0)
	
	_outline_mesh.material_override = _outline_material
	_outline_mesh.scale = Vector3.ONE * OUTLINE_SCALE_BASE
	add_child(_outline_mesh)

func _setup_danger_zone() -> void:
	_danger_zone = Area3D.new()
	_danger_zone.name = "DangerZone"
	# Collision: layer 0 (default), detect bodies on layers 1-4 (player body + controllers)
	_danger_zone.collision_layer = 0
	_danger_zone.collision_mask = 0xF
	_danger_zone.monitoring = true
	_danger_zone.monitorable = false
	
	var col_shape = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = DANGER_ZONE_RADIUS
	col_shape.shape = sphere
	_danger_zone.add_child(col_shape)
	
	# NOTE: No visual indicator sphere — the outline ring already communicates
	# "hazard" through its red color. The old 0.6m red bubble was confusing
	# users by looking like a giant mismatched ring.
	
	add_child(_danger_zone)
	_danger_zone.body_entered.connect(_on_danger_zone_body_entered)

func _on_danger_zone_body_entered(body: Node3D) -> void:
	# Only fire if cooldown has elapsed (prevents spam)
	if _danger_zone_cooldown > 0.0:
		return
	# Ignore self (RigidBody3D is also a body)
	if body == self:
		return
	
	_danger_zone_triggered = true
	_danger_zone_cooldown = DANGER_ZONE_COOLDOWN
	
	DataLogger.log_event("hazard_proximity_violation", {
		"hazard_id": get_instance_id(),
		"intruder": body.name,
		"distance": min_distance_to_player
	})
	
	# Notify GameManager
	hazard_zone_entered.emit(self)
	
	print("[DANGER] Hand/body entered hazard zone! Object: ", name)

func _physics_process(delta: float) -> void:
	# Tick danger zone cooldown
	if _danger_zone_cooldown > 0.0:
		_danger_zone_cooldown -= delta
	# 1. Update internal timers
	time_in_current_state += delta
	cooldown_remaining = max(cooldown_remaining - delta, 0.0)
	
	if PlayerContext.is_in_fov(global_position, 0.7):
		unattended_time = 0.0
		time_in_fov += delta
		# Must dwell for 150ms to count as "noticed" (Operationally defined)
		if not _has_been_noticed and time_in_fov >= FIRST_NOTICE_DWELL_MS:
			_has_been_noticed = true
			DataLogger.log_event("first_noticed", {"obj_id": get_instance_id(), "semantic_type": semantic_type})
	else:
		unattended_time += delta
		time_in_fov = 0.0
		
	# Update min distance for study metrics
	var cam_pos = PlayerContext.get_camera_position()
	var dist = global_position.distance_to(cam_pos)
	if dist < min_distance_to_player:
		min_distance_to_player = dist

	if priority_norm > PriorityWeights.ALERT_THRESHOLD:
		time_above_alert_threshold += delta
	else:
		time_above_alert_threshold = 0.0

	# Section 11.3: Track how long priority has been below the release threshold
	if priority_norm < PriorityWeights.RELEASE_THRESHOLD:
		time_below_release_threshold += delta
	else:
		time_below_release_threshold = 0.0
	
	# Conditions A and B: skip state-machine hysteresis entirely.
	# Their feedback is purely distance-based; the state variable is only used
	# to gate UNDETECTED fade-out, so we accept it immediately.
	var condition = CueScheduler.current_condition
	if condition == CueScheduler.ExperimentCondition.VISUAL_ONLY or condition == CueScheduler.ExperimentCondition.STATIC_TRIMODAL:
		current_state = proposed_state
	else:
		_handle_state_transition()
	_apply_current_state_feedback(delta)

func _handle_state_transition() -> void:
	if proposed_state == current_state:
		return
		
	# Hysteresis Acceptance Logic — Section 11.3
	var can_transition = false

	if cooldown_remaining > 0.0:
		# Can drop down unconditionally, but cannot jump up during cooldown
		if proposed_state == FeedbackState.UNDETECTED:
			can_transition = true
	else:
		match proposed_state:
			FeedbackState.ALERTING:
				if time_above_alert_threshold >= 0.2:
					can_transition = true
			FeedbackState.GUIDING:
				# Alerting → Guiding requires 150 ms attention dwell
				if time_in_fov >= 0.15:
					can_transition = true
			FeedbackState.CONFIRMING:
				# Guiding → Confirming requires 300 ms sustained attention OR hand reach
				if time_in_fov >= 0.3:
					can_transition = true
			FeedbackState.UNDETECTED:
				can_transition = true
			
	if can_transition:
		# Trigger cooldown when leaving high-priority states to prevent flicker
		if current_state == FeedbackState.CONFIRMING or current_state == FeedbackState.GUIDING or current_state == FeedbackState.ALERTING:
			if proposed_state == FeedbackState.UNDETECTED:
				cooldown_remaining = 0.3 
			
		DataLogger.log_event("state_transition", {
			"obj_id": get_instance_id(), 
			"semantic_type": semantic_type, 
			"from": current_state, 
			"to": proposed_state
		})
		
		# Gap #9: Log cue_handoff when modality dominance changes
		# Alerting (audio/haptic dominant) ↔ Guiding (visual dominant)
		if current_state == FeedbackState.ALERTING and proposed_state == FeedbackState.GUIDING:
			DataLogger.log_event("cue_handoff", {
				"obj_id": get_instance_id(),
				"semantic_type": semantic_type,
				"from_modality": "audio_haptic",
				"to_modality": "visual"
			})
		elif current_state == FeedbackState.GUIDING and proposed_state == FeedbackState.ALERTING:
			DataLogger.log_event("cue_handoff", {
				"obj_id": get_instance_id(),
				"semantic_type": semantic_type,
				"from_modality": "visual",
				"to_modality": "audio_haptic"
			})
		
		# Gap #10: Log interaction start/end lifecycle
		if proposed_state == FeedbackState.CONFIRMING and current_state != FeedbackState.CONFIRMING:
			DataLogger.log_event("interaction_start", {
				"obj_id": get_instance_id(),
				"semantic_type": semantic_type,
				"trigger": "hand_reach" if time_in_fov < 0.3 else "sustained_attention"
			})
		elif current_state == FeedbackState.CONFIRMING and proposed_state != FeedbackState.CONFIRMING:
			DataLogger.log_event("interaction_end", {
				"obj_id": get_instance_id(),
				"semantic_type": semantic_type,
				"duration": time_in_current_state
			})
			
		# Reset confirming flags when leaving confirming
		if current_state == FeedbackState.CONFIRMING and proposed_state != FeedbackState.CONFIRMING:
			_confirming_chime_played = false
			_confirming_haptic_fired = false
			
		current_state = proposed_state
		time_in_current_state = 0.0

func _apply_current_state_feedback(delta: float) -> void:
	# Conditions A and B bypass the state machine — they use simple distance feedback
	var condition = CueScheduler.current_condition
	if condition == CueScheduler.ExperimentCondition.VISUAL_ONLY:
		_apply_condition_a_feedback(delta)
		return
	elif condition == CueScheduler.ExperimentCondition.STATIC_TRIMODAL:
		_apply_condition_b_feedback(delta)
		return
	
	# Conditions C and D use the full state-machine feedback
	match current_state:
		FeedbackState.UNDETECTED:
			_apply_undetected(delta)
		FeedbackState.ALERTING:
			_apply_alerting(delta)
		FeedbackState.GUIDING:
			_apply_guiding(delta)
		FeedbackState.CONFIRMING:
			_apply_confirming(delta)

# ============================================================================
# CONDITION A — Visual Only (proximity glow, no audio, no haptics)
# ============================================================================
func _apply_condition_a_feedback(delta: float) -> void:
	if current_state == FeedbackState.UNDETECTED:
		_apply_undetected(delta)
		return
	# Visual: proximity-based OUTLINE RING (replaces emission glow)
	if _outline_material:
		var dist = global_position.distance_to(PlayerContext.get_camera_position())
		var visual_urgency = _compute_visual_urgency(dist)

		var target_alpha = lerp(0.1, 0.7, visual_urgency)
		var pulse_freq = lerp(1.0, 4.0, visual_urgency)
		var pulse = sin(_visual_timer * pulse_freq * TAU) * 0.5 + 0.5
		var scale_target = OUTLINE_SCALE_BASE + OUTLINE_SCALE_BREATH * visual_urgency * pulse
		_update_outline_ring(delta, target_alpha, scale_target)
	_visual_timer += delta
	# Audio: NONE
	if audio_player and audio_player.playing:
		audio_player.stop()
	# Haptics: NONE
	# Particles: NONE
	if _particles:
		_particles.emitting = false

# ============================================================================
# CONDITION B — Static Trimodal (fair baseline)
# All 3 modalities active simultaneously, driven by distance only.
# No state machine, no handoff, no budget — but NOT deliberately bad.
# Audio/haptics are semantically differentiated (same encoding as all conditions).
# ============================================================================
func _apply_condition_b_feedback(delta: float) -> void:
	if current_state == FeedbackState.UNDETECTED:
		_apply_undetected(delta)
		return
	
	# Compute distance once, derive modality-specific perceptual urgencies
	var dist: float = global_position.distance_to(PlayerContext.get_camera_position())
	var visual_urgency: float = _compute_visual_urgency(dist)
	var audio_urgency: float = _compute_audio_urgency(dist)
	var haptic_urgency: float = _compute_haptic_urgency(dist)
	
	# --- VISUAL: Outline ring — proximity via 1/d + brightness compression ---
	if _outline_material:
		var target_alpha = lerp(0.1, 0.7, visual_urgency)
		var pulse_freq = lerp(1.0, 4.0, visual_urgency)
		var pulse = sin(_visual_timer * pulse_freq * TAU) * 0.5 + 0.5
		var scale_target = OUTLINE_SCALE_BASE + OUTLINE_SCALE_BREATH * visual_urgency * pulse
		_update_outline_ring(delta, target_alpha, scale_target)
	_visual_timer += delta
	
	# --- AUDIO: Proximity via 1/d² + loudness compression ---
	if audio_player:
		if not audio_player.playing:
			audio_player.play()
		var vol_target: float = lerp(-20.0, -4.0, audio_urgency)
		audio_player.volume_db = lerp(audio_player.volume_db, vol_target, 5.0 * delta)
		audio_player.pitch_scale = lerp(audio_player.pitch_scale, 1.0 + _base_pitch_offset, 5.0 * delta)
	
	# --- HAPTICS: Proximity via 1/d^1.5 + vibrotactile compression ---
	# Section 13: Static Trimodal must apply ALL three modalities to ALL classes,
	# including Background, so the overload contrast vs Condition D is honest.
	# Background gets a softer pulse so it isn't overpowering, but it is present.
	var b_haptic_amp := haptic_urgency * (
		0.30 if semantic_type == SemanticClass.BACKGROUND
		else 0.50
	)
	_trigger_haptics(delta, max_haptic_intensity * b_haptic_amp, _haptic_freq, _haptic_dur)

func _apply_undetected(delta: float) -> void:
	# Outline ring: fade to invisible
	_update_outline_ring(delta, 0.0, OUTLINE_SCALE_BASE)
	# Audio: fade out
	if audio_player.playing:
		audio_player.volume_db = lerp(audio_player.volume_db, -80.0, 5.0 * delta)
		if audio_player.volume_db < -50.0:
			audio_player.stop()
	if _particles:
		_particles.emitting = false

func _apply_alerting(delta: float) -> void:
	# ALERTING = Object is off-screen and the scheduler has granted it a cue slot.
	# Audio + Haptics active. Outline OFF (object isn't visible).
	# Audio timbre and haptic pattern are semantically differentiated so the user
	# can identify WHAT is behind them without turning around.
	# Intensity is proximity-driven via modality-specific perceptual models.
	
	var dist: float = global_position.distance_to(PlayerContext.get_camera_position())
	var audio_urgency: float = _compute_audio_urgency(dist)
	var haptic_urgency: float = _compute_haptic_urgency(dist)
	
	# AUDIO: Semantic spatial tone — proximity via 1/d² + loudness compression
	if not audio_player.playing:
		audio_player.play()
	var vol_target: float = lerp(-18.0, -2.0, audio_urgency)
	audio_player.volume_db = lerp(audio_player.volume_db, vol_target, 5.0 * delta)
	audio_player.pitch_scale = lerp(audio_player.pitch_scale, 1.0 + _base_pitch_offset, 5.0 * delta)
	
	# VISUAL: Outline OFF — object is off-screen, ring is not visible
	_update_outline_ring(delta, 0.0, OUTLINE_SCALE_BASE)
		
	# HAPTICS: Proximity via 1/d^1.5 + vibrotactile compression
	_trigger_haptics(delta, max_haptic_intensity * haptic_urgency, _haptic_freq, _haptic_dur)

func _apply_guiding(delta: float) -> void:
	# GUIDING = Object is in-view and the scheduler has granted it a cue slot.
	# All 3 modalities active, each driven by its own perceptual proximity model.
	# CRITICAL: Outline COLOR varies by semantic class (green target, red hazard).
	
	# Compute distance once, derive all three modality urgencies
	_visual_timer += delta
	var dist: float = global_position.distance_to(PlayerContext.get_camera_position())
	var visual_urgency: float = _compute_visual_urgency(dist)
	var audio_urgency: float = _compute_audio_urgency(dist)
	var haptic_urgency: float = _compute_haptic_urgency(dist)
	
	# AUDIO: Proximity via 1/d² + loudness compression — softens with distance
	if not audio_player.playing:
		audio_player.play()
	var vol_target: float = lerp(-22.0, -6.0, audio_urgency)
	audio_player.volume_db = lerp(audio_player.volume_db, vol_target, 5.0 * delta)
	audio_player.pitch_scale = lerp(audio_player.pitch_scale, 1.0 + _base_pitch_offset, 5.0 * delta)
	
	# VISUAL: Pulsing outline ring — proximity via 1/d + brightness compression
	var alpha_base: float = lerp(0.1, 0.5, visual_urgency)
	var alpha_pulse_amp: float = 0.1 + 0.3 * visual_urgency
	var pulse_freq: float = lerp(1.0, 4.0, visual_urgency)
	var alpha_pulse: float = alpha_base + alpha_pulse_amp * (sin(_visual_timer * pulse_freq * TAU) * 0.5 + 0.5)
	var scale_pulse: float = OUTLINE_SCALE_BASE + OUTLINE_SCALE_BREATH * visual_urgency * sin(_visual_timer * 1.5 * TAU)
	_update_outline_ring(delta, alpha_pulse, scale_pulse)
	
	# HAPTICS: Proximity via 1/d^1.5 + vibrotactile compression — gentle when far, firm when close
	if haptic_urgency > 0.15:
		_trigger_haptics(delta, max_haptic_intensity * haptic_urgency * 0.4, _haptic_freq, _haptic_dur)
	
	# PARTICLES: active during Guiding to reinforce visual attention
	if _particles:
		_particles.emitting = true

func _apply_confirming(delta: float) -> void:
	# VISUAL: steady subtle outline ring — no aggressive pulsing (Section 9.3)
	_update_outline_ring(delta, 0.25, OUTLINE_SCALE_BASE)
	if _particles:
		_particles.emitting = false  # No particles during subtle confirmation
	
	# AUDIO: one-shot confirmation chime (Section 9.3)
	if not _confirming_chime_played:
		_confirming_chime_played = true
		audio_player.pitch_scale = 2.0 + _base_pitch_offset  # High, bright chime pitch
		audio_player.volume_db = -8.0
		if not audio_player.playing:
			audio_player.play()
		# Schedule stop after brief chime duration
		get_tree().create_timer(0.15).timeout.connect(func(): 
			if current_state == FeedbackState.CONFIRMING and audio_player.playing:
				audio_player.stop()
		)
	else:
		# After chime, no continuous audio
		if audio_player.playing:
			audio_player.volume_db = lerp(audio_player.volume_db, -80.0, 10.0 * delta)
			if audio_player.volume_db < -50.0:
				audio_player.stop()
	
	# HAPTICS: one semantic pulse on interaction — hazard feels sharp, target feels smooth
	if not _confirming_haptic_fired:
		_confirming_haptic_fired = true
		var confirm_freq = _haptic_freq
		var confirm_amp = 0.3 if semantic_type == SemanticClass.TARGET else 0.5
		var confirm_dur = _haptic_dur
		PlayerContext.pulse_left_controller(confirm_freq, confirm_amp, confirm_dur)
		PlayerContext.pulse_right_controller(confirm_freq, confirm_amp, confirm_dur)

# ============================================================================
# MODALITY-SPECIFIC PERCEPTUAL PROXIMITY MODELS
# ============================================================================
# Each modality has different physical attenuation AND different Stevens
# psychophysical exponents, producing unique proximity-urgency curves.
#
# VISUAL:  1/d   (angular size)       + γ=0.50 (brightness)      → gentle ramp
# AUDIO:   1/d²  (inverse square law) + γ=0.60 (loudness)        → steep, late
# HAPTIC:  1/d^1.5 (design hybrid)    + γ=0.70 (vibrotactile)    → moderate
#
# At 2.0m:  Visual≈0.38 | Audio≈0.12 | Haptic≈0.20
# At 1.0m:  Visual≈0.66 | Audio≈0.46 | Haptic≈0.55
# This layered onset matches real-world perception: you see it first,
# then hear it, then feel it only when very close.
# ============================================================================

# VISUAL: Retinal image size (1/d) + Stevens brightness compression
func _compute_visual_urgency(dist: float) -> float:
	var d: float = clamp(dist, VISUAL_D_MIN, VISUAL_D_MAX)
	var inv_now: float = 1.0 / d
	var inv_far: float = 1.0 / VISUAL_D_MAX
	var inv_near: float = 1.0 / VISUAL_D_MIN
	var s: float = (inv_now - inv_far) / (inv_near - inv_far)
	s = clamp(s, 0.0, 1.0)
	return pow(s, perception_gamma)

# AUDIO: Inverse-square law (1/d²) + Stevens loudness compression
func _compute_audio_urgency(dist: float) -> float:
	var d: float = clamp(dist, VISUAL_D_MIN, VISUAL_D_MAX)
	var inv_sq_now: float = 1.0 / (d * d)
	var inv_sq_far: float = 1.0 / (VISUAL_D_MAX * VISUAL_D_MAX)
	var inv_sq_near: float = 1.0 / (VISUAL_D_MIN * VISUAL_D_MIN)
	var s: float = (inv_sq_now - inv_sq_far) / (inv_sq_near - inv_sq_far)
	s = clamp(s, 0.0, 1.0)
	return pow(s, audio_gamma)

# HAPTIC: Hybrid attenuation (1/d^1.5) + vibrotactile compression
func _compute_haptic_urgency(dist: float) -> float:
	var d: float = clamp(dist, VISUAL_D_MIN, VISUAL_D_MAX)
	var inv_pow_now: float = 1.0 / pow(d, 1.5)
	var inv_pow_far: float = 1.0 / pow(VISUAL_D_MAX, 1.5)
	var inv_pow_near: float = 1.0 / pow(VISUAL_D_MIN, 1.5)
	var s: float = (inv_pow_now - inv_pow_far) / (inv_pow_near - inv_pow_far)
	s = clamp(s, 0.0, 1.0)
	return pow(s, haptic_gamma)

# ============================================================================
# PROCEDURAL SEMANTIC AUDIO GENERATOR
# ============================================================================
# Generates a short looping AudioStreamWAV with a waveform that encodes
# semantic class identity. No external audio files needed.
#   Hazard  → Square wave at 180 Hz (harsh, alarming buzz)
#   Target  → Sine wave at 660 Hz (clean, pleasant chime tone)
#   Background → Sine wave at 350 Hz (neutral mid-tone)
# ============================================================================
func _generate_semantic_audio() -> AudioStreamWAV:
	var wav = AudioStreamWAV.new()
	var sample_rate: int = 44100
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false  # Mono for proper 3D spatialization
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	
	var frequency: float
	match semantic_type:
		SemanticClass.HAZARD:
			frequency = 180.0   # Low ominous fundamental
		SemanticClass.TARGET:
			frequency = 660.0   # Bright, clear fundamental
		_:
			frequency = 350.0   # Neutral mid-range
	
	# Generate exact integer cycles for seamless looping
	var samples_per_cycle: int = roundi(float(sample_rate) / frequency)
	var num_cycles: int = 8
	var total_samples: int = samples_per_cycle * num_cycles
	
	wav.loop_begin = 0
	wav.loop_end = total_samples
	
	var data: PackedByteArray = PackedByteArray()
	data.resize(total_samples * 2)  # 2 bytes per 16-bit sample
	
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var sample_f: float
		
		match semantic_type:
			SemanticClass.HAZARD:
				# Square wave — harsh, buzzy warning tone
				# Rich in odd harmonics, immediately recognizable as "danger"
				var phase: float = fmod(t * frequency, 1.0)
				sample_f = 0.3 if phase < 0.5 else -0.3
			SemanticClass.TARGET:
				# Pure sine wave — clean, melodic reward tone
				# Smooth and pleasant, universally associated with positive feedback
				sample_f = sin(t * frequency * TAU) * 0.45
			_:
				# Gentle sine — neutral presence indicator
				sample_f = sin(t * frequency * TAU) * 0.25
		
		var sample_int: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		# Pack as little-endian 16-bit signed integer
		data[i * 2] = sample_int & 0xFF
		data[i * 2 + 1] = (sample_int >> 8) & 0xFF
	
	wav.data = data
	return wav

# ============================================================================
# PULSING OUTLINE RING HELPER
# ============================================================================
func _update_outline_ring(delta: float, target_alpha: float, target_scale: float) -> void:
	if not _outline_material or not _outline_mesh:
		return  # Background objects have no outline
	var c = _outline_material.albedo_color
	c.a = lerp(c.a, target_alpha, OUTLINE_LERP_SPEED * delta)
	# Snap to zero if very close (avoid perpetual tiny glow)
	if c.a < 0.01 and target_alpha <= 0.0:
		c.a = 0.0
	_outline_material.albedo_color = c
	var s = lerp(_outline_mesh.scale.x, target_scale, OUTLINE_LERP_SPEED * delta)
	_outline_mesh.scale = Vector3(s, s, s)

func _trigger_haptics(delta: float, intensity: float, frequency: float = 10.0, duration: float = 0.1) -> void:
	_haptic_timer += delta
	if _haptic_timer < duration:
		return
	_haptic_timer = 0.0

	# Lateralize based on the head-relative angle to the object.
	# Object on the right → right controller; on the left → left controller.
	# (Gao et al. [4] bimanual direction finding.)
	var cam_pos = PlayerContext.get_camera_position()
	var forward = PlayerContext.get_camera_forward()
	var cam_right = forward.cross(Vector3.UP).normalized()
	var dir_to_obj = (global_position - cam_pos).normalized()
	var dot_right = cam_right.dot(dir_to_obj)

	if dot_right > 0.2:
		PlayerContext.pulse_right_controller(frequency, intensity, duration)
	elif dot_right < -0.2:
		PlayerContext.pulse_left_controller(frequency, intensity, duration)

# ============================================================================
# XR TOOLS GRAB HANDLERS
# ============================================================================
func _on_picked_up(_pickable) -> void:
	if _is_collected:
		return
	_is_collected = true
	
	# Force the state to CONFIRMING instantly upon physical holding
	proposed_state = FeedbackState.CONFIRMING
	
	# Log the precise event
	DataLogger.log_event("object_grabbed", {"obj_id": get_instance_id(), "semantic_type": semantic_type})
	
	# Notify GameManager to process score and destroy object immediately
	object_collected.emit(self, semantic_type)

func _on_dropped(_pickable) -> void:
	pass
