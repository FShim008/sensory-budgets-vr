extends Node
## PlayerContext — sensor API on top of the XR rig (or desktop fallback).
##
## Camera/controller types are widened (Camera3D / Node3D) so the desktop
## fallback (plain Camera3D + CharacterBody3D) plugs in without runtime errors.
## Haptic-pulse calls are guarded with has_method() since the desktop fallback
## doesn't expose XRController3D.trigger_haptic_pulse.
##
## EYE TRACKING (HTC VIVE Focus Vision)
## ------------------------------------
## When the OpenXR XR_EXT_eye_gaze_interaction extension is available, this
## script publishes gaze-derived position + forward via get_gaze_position() and
## get_gaze_forward(). is_in_fov() then uses gaze direction by default and
## falls back to head direction if the gaze tracker hasn't reported recently.
##
## The fallback isn't just for desktop dev — the spec allows the eye tracker
## to drop tracking confidence transiently (e.g. user looks far off-axis), so
## graceful degradation is a runtime requirement.
##
## All eye-tracker status changes are logged via DataLogger so the analysis
## scripts know which frames used gaze vs head.

# Camera3D covers both XRCamera3D (VR) and the plain DesktopCamera fallback.
var xr_camera : Camera3D = null
# Controllers are widened to Node3D so the CharacterBody3D fallback fits.
var left_controller : Node3D = null
var right_controller : Node3D = null

# Eye-gaze tracker (OpenXR XR_EXT_eye_gaze_interaction). Optional.
var _gaze_tracker: XRPositionalTracker = null
var _gaze_available := false
var _gaze_last_seen_msec := -1
var _gaze_status_log_cooldown := 0.0  # rate-limit eye_tracker_status events

# Stale-gaze threshold: if no gaze pose update arrives in this many seconds,
# fall back to head direction silently for the affected frames.
const GAZE_STALENESS_S := 0.30

var _is_desktop_mode := false


func _ready() -> void:
	call_deferred("_initialize_references")
	# Try to attach to the eye tracker once XR initializes
	call_deferred("_initialize_eye_tracker")


func _process(delta: float) -> void:
	# Poll the gaze tracker every frame and refresh the last-seen timestamp
	# when a valid pose is reported. Polling is safer than connecting to
	# pose_changed because the signal signature varies across Godot/OpenXR
	# revisions, while get_pose() is stable.
	if _gaze_available and _gaze_tracker:
		var pose: XRPose = _gaze_tracker.get_pose("default")
		if pose != null and pose.has_tracking_data:
			_gaze_last_seen_msec = Time.get_ticks_msec()

	# Light-touch status logging: every ~5 s emit current eye-tracker state.
	_gaze_status_log_cooldown -= delta
	if _gaze_status_log_cooldown <= 0.0:
		_gaze_status_log_cooldown = 5.0
		if has_node("/root/DataLogger"):
			DataLogger.log_event("eye_tracker_status", {
				"available": _gaze_available,
				"is_fresh": _is_gaze_fresh(),
				"last_seen_ms_ago": (
					Time.get_ticks_msec() - _gaze_last_seen_msec
					if _gaze_last_seen_msec > 0 else -1
				),
			})


# ============================================================================
# Initialization — find XR rig or desktop fallback
# ============================================================================
func _initialize_references() -> void:
	var root = get_tree().root
	var origin = _find_node_by_name(root, "XROrigin3D")

	if origin:
		xr_camera = origin.get_node_or_null("XRCamera3D")
		left_controller = origin.get_node_or_null("LeftHand")
		right_controller = origin.get_node_or_null("RightHand")
		if not xr_camera or not left_controller or not right_controller:
			push_warning("PlayerContext: Missing some VR nodes. Expected XRCamera3D, LeftHand, RightHand under XROrigin3D.")
		else:
			print("PlayerContext: VR rig found.")
		return

	# FALLBACK: Desktop player
	var dp = _find_node_by_name(root, "DesktopPlayer")
	if dp:
		_is_desktop_mode = true
		print("PlayerContext: XROrigin3D not found. Using DesktopPlayer fallback.")
		xr_camera = dp.get_node_or_null("DesktopCamera") as Camera3D
		left_controller = dp as Node3D
		right_controller = dp as Node3D
	else:
		push_warning("PlayerContext: Neither XROrigin3D nor DesktopPlayer found.")


# ============================================================================
# Eye-tracker initialization (OpenXR XR_EXT_eye_gaze_interaction)
# ============================================================================
## Standard OpenXR exposes the eye-gaze pose via a positional tracker. The
## tracker name follows the OpenXR action path "/user/eyes_ext"; some runtimes
## expose it under shortened aliases. We probe several candidates.
const _GAZE_TRACKER_CANDIDATES := [
	"/user/eyes_ext",
	"eye_gaze",
	"eyes",
]

func _initialize_eye_tracker() -> void:
	if _is_desktop_mode:
		return
	for tname in _GAZE_TRACKER_CANDIDATES:
		# XRServer.get_tracker returns the XRTracker base; only positional ones
		# have get_pose(). Cast safely.
		var t = XRServer.get_tracker(tname)
		if t and t is XRPositionalTracker:
			_gaze_tracker = t
			_gaze_available = true
			print("PlayerContext: Eye tracker found at '%s'." % tname)
			break

	if not _gaze_available:
		print("PlayerContext: No OpenXR eye tracker found. Falling back to head direction.")
		# Periodically re-probe in case the tracker appears later.
		var timer := Timer.new()
		timer.wait_time = 2.0
		timer.one_shot = false
		timer.timeout.connect(_retry_eye_tracker)
		add_child(timer)
		timer.start()


func _retry_eye_tracker() -> void:
	if _gaze_available:
		return
	for tname in _GAZE_TRACKER_CANDIDATES:
		var t = XRServer.get_tracker(tname)
		if t and t is XRPositionalTracker:
			_gaze_tracker = t
			_gaze_available = true
			print("PlayerContext: Eye tracker became available at '%s'." % tname)
			return


func _is_gaze_fresh() -> bool:
	if not _gaze_available:
		return false
	if _gaze_last_seen_msec < 0:
		return false
	var ago_ms := Time.get_ticks_msec() - _gaze_last_seen_msec
	return ago_ms < int(GAZE_STALENESS_S * 1000.0)


# ============================================================================
# Camera / FOV / Gaze
# ============================================================================
func get_camera_position() -> Vector3:
	if xr_camera:
		return xr_camera.global_position
	return Vector3.ZERO


func get_camera_forward() -> Vector3:
	if xr_camera:
		return -xr_camera.global_transform.basis.z.normalized()
	return Vector3.FORWARD


## Returns the gaze origin in world space. Falls back to camera position when
## eye tracking is unavailable or stale.
func get_gaze_position() -> Vector3:
	if _is_gaze_fresh():
		var pose := _gaze_tracker.get_pose("default")
		if pose:
			# Gaze pose is reported in tracking-space; multiply by origin transform
			# to land in world space. XROrigin3D's global_transform handles room-
			# scale offset.
			var origin_xform := _get_xr_origin_transform()
			return origin_xform * pose.transform.origin
	return get_camera_position()


## Returns the unit-vector gaze direction in world space. Falls back to
## camera forward when eye tracking is unavailable or stale.
func get_gaze_forward() -> Vector3:
	if _is_gaze_fresh():
		var pose := _gaze_tracker.get_pose("default")
		if pose:
			var origin_xform := _get_xr_origin_transform()
			# Pose.transform.basis.z points back along gaze; negate for forward.
			var fwd := -(origin_xform.basis * pose.transform.basis.z)
			return fwd.normalized()
	return get_camera_forward()


func _get_xr_origin_transform() -> Transform3D:
	if xr_camera and xr_camera.get_parent():
		var origin := xr_camera.get_parent()
		if origin is Node3D:
			return (origin as Node3D).global_transform
	return Transform3D.IDENTITY


## Gaze-based field-of-view check, with head fallback.
##
## The 0.7 cosine threshold corresponds to a ~45° half-angle cone. This is the
## same geometry the head-direction proxy used; we keep the threshold so
## historical pilot data remains comparable. The *origin* of the cone is
## camera position (head pose) regardless of whether direction comes from gaze
## or head, because attention selectivity is driven by direction not origin.
func is_in_fov(target_pos: Vector3, threshold: float = 0.7) -> bool:
	if not xr_camera:
		return false
	var dir_to_target := (target_pos - get_camera_position()).normalized()
	var fwd := get_gaze_forward() if _is_gaze_fresh() else get_camera_forward()
	return fwd.dot(dir_to_target) > threshold


## Returns true if the gaze cone is currently the dominant FOV signal.
## Used by callers (e.g. data_logger) that want to record which signal was
## active per frame.
func is_using_gaze() -> bool:
	return _is_gaze_fresh()


# ============================================================================
# Hand reach
# ============================================================================
func get_nearest_hand_distance(target_pos: Vector3) -> float:
	var dist := 999.0
	if left_controller:
		dist = minf(dist, left_controller.global_position.distance_to(target_pos))
	if right_controller and right_controller != left_controller:
		dist = minf(dist, right_controller.global_position.distance_to(target_pos))
	return dist


# ============================================================================
# Haptic pulses — guarded so desktop fallback doesn't crash
# ============================================================================
func pulse_left_controller(frequency: float, amplitude: float, duration: float) -> void:
	_pulse(left_controller, frequency, amplitude, duration)


func pulse_right_controller(frequency: float, amplitude: float, duration: float) -> void:
	_pulse(right_controller, frequency, amplitude, duration)


func _pulse(controller: Node3D, frequency: float, amplitude: float, duration: float) -> void:
	if controller == null:
		return
	if controller.has_method("trigger_haptic_pulse"):
		controller.trigger_haptic_pulse("haptic", frequency, amplitude, duration, 0)


func is_desktop_mode() -> bool:
	return _is_desktop_mode


# ============================================================================
# Misc helpers
# ============================================================================
func _find_node_by_name(current_node: Node, target_name: String) -> Node:
	if current_node.name == target_name:
		return current_node
	for child in current_node.get_children():
		var result = _find_node_by_name(child, target_name)
		if result:
			return result
	return null
