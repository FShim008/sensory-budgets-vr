extends Node

var _log_queue: Array[String] = []

var participant_id := "P01"
var session_id := ""
var run_dir := ""
var events_file_path := ""
var summary_file_path := ""

var _time_since_flush := 0.0
var _time_since_sample := 0.0

var _is_recording := false

func _ready() -> void:
	# Ensure logs directory exists
	var dir = DirAccess.open("user://")
	if not dir.dir_exists("logs"):
		dir.make_dir("logs")
		
	# Setup Session string
	var time_dict = Time.get_datetime_dict_from_system()
	session_id = str(time_dict["year"]) + str(time_dict["month"]).pad_zeros(2) + str(time_dict["day"]).pad_zeros(2) + "_" + str(time_dict["hour"]).pad_zeros(2) + str(time_dict["minute"]).pad_zeros(2) + str(time_dict["second"]).pad_zeros(2)
	
	run_dir = "user://logs/" + participant_id + "_session_" + session_id
	var run_dir_access = DirAccess.open("user://logs")
	run_dir_access.make_dir(participant_id + "_session_" + session_id)
	
	events_file_path = run_dir + "/events.jsonl"
	summary_file_path = run_dir + "/trial_summary.csv"
	
	# Create Summary CSV Header
	var f = FileAccess.open(summary_file_path, FileAccess.WRITE)
	if f:
		f.store_line("participant_id,session_id,condition,targets_collected,hazard_grab_violations,proximity_violations,completion_time")
		f.close()
	
	# Start appending seamlessly
	var event_f = FileAccess.open(events_file_path, FileAccess.WRITE)
	if event_f:
		event_f.close()

func start_recording() -> void:
	_is_recording = true
	log_event("recording_started", {})

func stop_recording() -> void:
	_is_recording = false
	log_event("recording_stopped", {})
	_flush_queue_to_disk()

# Exact Instantaneous Event Log (Triggered purely from elsewhere)
func log_event(event_type: String, details: Dictionary) -> void:
	var record = {
		"timestamp": Time.get_ticks_msec() / 1000.0,
		"event_type": event_type,
		"details": details
	}
	_log_queue.append(JSON.stringify(record))

# CSV Aggregator (Triggered ONLY on Trial End)
func log_trial_summary(condition: String, targets: int, grab_violations: int, proximity_violations: int, completion_time: float) -> void:
	var f = FileAccess.open(summary_file_path, FileAccess.READ_WRITE)
	if f:
		f.seek_end()
		f.store_line("%s,%s,%s,%d,%d,%d,%f" % [participant_id, session_id, condition, targets, grab_violations, proximity_violations, completion_time])
		f.close()

func _physics_process(delta: float) -> void:
	if not _is_recording:
		return
		
	_time_since_sample += delta
	_time_since_flush += delta
	
	# 10 Hz Continuous Tracker (0.1s)
	if _time_since_sample >= 0.1:
		_time_since_sample -= 0.1
		_record_continuous_sample()
		
	# 1 Second Batch Disk Flusher
	if _time_since_flush >= 1.0:
		_time_since_flush -= 1.0
		_flush_queue_to_disk()

func _record_continuous_sample() -> void:
	var cam_pos = PlayerContext.get_camera_position()
	var cam_fwd = PlayerContext.get_camera_forward()
	var gaze_fwd = PlayerContext.get_gaze_forward()
	var using_gaze = PlayerContext.is_using_gaze()

	var left_pos = PlayerContext.left_controller.global_position if PlayerContext.left_controller else Vector3.ZERO
	var right_pos = PlayerContext.right_controller.global_position if PlayerContext.right_controller else Vector3.ZERO

	var objects_snapshot = []
	if has_node("/root/CueScheduler"):
		var scheduler = get_node("/root/CueScheduler")
		for obj in scheduler.active_objects:
			if is_instance_valid(obj):
				var in_fov = PlayerContext.is_in_fov(obj.global_position, PriorityWeights.FOV_COSINE)
				# Active modalities — derived from the renderer's state-to-cue mapping
				# in baseline_object.gd::_apply_*. Keep this in sync with that code.
				var active_cues = []
				match obj.current_state:
					SemanticObject.FeedbackState.ALERTING:
						active_cues.append("audio")
						if obj.semantic_type != SemanticObject.SemanticClass.BACKGROUND:
							active_cues.append("haptic")
					SemanticObject.FeedbackState.GUIDING:
						active_cues.append("visual")
						active_cues.append("audio")
						if obj.semantic_type == SemanticObject.SemanticClass.HAZARD and obj.priority_norm > 0.6:
							active_cues.append("haptic")
					SemanticObject.FeedbackState.CONFIRMING:
						active_cues.append("visual")

				objects_snapshot.append({
					"id": obj.get_instance_id(),
					"type": obj.semantic_type,
					"state": obj.current_state,
					"priority_score": snappedf(obj.priority_score, 0.001),
					"priority_norm":  snappedf(obj.priority_norm, 0.001),
					"distance_band":  obj.distance_band,
					"unattended_band": obj.unattended_band,
					"in_fov": in_fov,
					"time_in_fov": snappedf(obj.time_in_fov, 0.01),
					"unattended_time": snappedf(obj.unattended_time, 0.01),
					"active_cues": active_cues,
					"min_distance": snappedf(obj.min_distance_to_player, 0.01),
				})
	
	var details = {
		"condition": CueScheduler.current_condition,
		"head_pos": _vec3_to_dict(cam_pos),
		"head_fwd": _vec3_to_dict(cam_fwd),
		"gaze_fwd": _vec3_to_dict(gaze_fwd),
		"using_gaze": using_gaze,
		"left_controller_pos": _vec3_to_dict(left_pos),
		"right_controller_pos": _vec3_to_dict(right_pos),
		"objects": objects_snapshot
	}
	
	log_event("continuous_sample", details)

func _flush_queue_to_disk() -> void:
	if _log_queue.is_empty():
		return
		
	var f = FileAccess.open(events_file_path, FileAccess.READ_WRITE)
	if f:
		f.seek_end()
		for line in _log_queue:
			f.store_line(line)
		f.close()
	_log_queue.clear()

# Helper to JSON-stringify Godot Native Vectors
func _vec3_to_dict(v: Vector3) -> Dictionary:
	return {"x": snapped(v.x, 0.001), "y": snapped(v.y, 0.001), "z": snapped(v.z, 0.001)}

func _exit_tree() -> void:
	_flush_queue_to_disk()
