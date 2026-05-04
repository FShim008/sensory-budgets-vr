extends Control
## DCE Survey Controller — Phase 1 instrument.
##
## Loads a pre-generated design (CSV from idefix in R), presents 20–24 forced
## A-vs-B choice tasks plus 1 attention-check and 2 repeats, and writes a
## long-format CSV that the dce_analysis_script.md pipeline consumes.
##
## Run this scene standalone (not inside the VR project main scene):
##   godot --path . dce/dce_survey.tscn
##
## Files written:
##   user://dce_responses/<participant_id>_<timestamp>.csv

const ATTRIBUTES := ["Semantic_Class", "Distance_Band", "Visibility", "Unattended_Status"]
const SCHEMA_HEADER := (
	"Participant_ID,Task_ID,Option,Semantic_Class,Distance_Band," +
	"Visibility,Unattended_Status,Chosen,Item_Type,Response_Time_Ms"
)

# How attribute levels appear to participants (no jargon)
const PRETTY := {
	"Semantic_Class": {
		"Hazard":     "Hazard (e.g. hot stove, exposed wire)",
		"Target":     "Task target (e.g. tool you must collect)",
		"Background": "Background object (e.g. clutter)",
	},
	"Distance_Band": {
		"Near":   "Near — within arm's reach (< 1.5 m)",
		"Medium": "Medium — across the room (1.5 – 3.5 m)",
		"Far":    "Far — at the edge of the room (> 3.5 m)",
	},
	"Visibility": {
		"Off-screen": "Behind you (off-screen)",
		"In-view":    "In front of you (in view)",
	},
	"Unattended_Status": {
		"Just Appeared":  "Just appeared (< 2 s ago)",
		"Ignored Brief":  "Ignored briefly (2 – 10 s)",
		"Ignored Long":   "Ignored for a long time (> 10 s)",
	},
}

@onready var stack: VBoxContainer = $Margin/V/Stack
@onready var participant_input: LineEdit = $Margin/V/Header/ParticipantID
@onready var start_btn: Button = $Margin/V/Header/StartBtn
@onready var task_label: Label = $Margin/V/TaskLabel
@onready var prompt_label: Label = $Margin/V/PromptLabel
@onready var pair_box: HBoxContainer = $Margin/V/PairBox
@onready var option_a_panel: PanelContainer = $Margin/V/PairBox/OptionA
@onready var option_b_panel: PanelContainer = $Margin/V/PairBox/OptionB
@onready var option_a_btn: Button = $Margin/V/PairBox/OptionA/V/PickBtn
@onready var option_b_btn: Button = $Margin/V/PairBox/OptionB/V/PickBtn
@onready var option_a_lines: VBoxContainer = $Margin/V/PairBox/OptionA/V/Lines
@onready var option_b_lines: VBoxContainer = $Margin/V/PairBox/OptionB/V/Lines
@onready var done_panel: VBoxContainer = $Margin/V/DonePanel
@onready var done_label: Label = $Margin/V/DonePanel/Label

var _tasks: Array = []          # ordered list of dicts: { task_id, type, A, B }
var _current_idx := -1
var _task_start_msec := 0
var _participant_id := ""
var _started_at := ""
var _responses: Array[String] = []  # CSV rows (long format)


func _ready() -> void:
	pair_box.visible = false
	done_panel.visible = false
	prompt_label.visible = false
	task_label.text = ""
	start_btn.pressed.connect(_on_start_pressed)
	option_a_btn.pressed.connect(func(): _on_pick("A"))
	option_b_btn.pressed.connect(func(): _on_pick("B"))


# ============================================================================
# Start: load design, build the task list (main + attention + repeats), shuffle
# ============================================================================
func _on_start_pressed() -> void:
	_participant_id = participant_input.text.strip_edges()
	if _participant_id.is_empty():
		participant_input.placeholder_text = "Required — enter your participant ID"
		return

	# Pull the pre-generated D-efficient design (one row per profile, paired by Task_ID)
	var design_rows := _load_design_csv("res://dce/dce_design.csv")
	if design_rows.is_empty():
		_show_done("Could not load dce/dce_design.csv. Generate it from the R idefix script first (see dce_analysis_script.md Step 0).")
		return

	# Group rows by Task_ID into A-vs-B pairs
	var by_task: Dictionary = {}
	for row in design_rows:
		var tid := int(row.get("Task_ID", -1))
		if tid < 0:
			continue
		if not by_task.has(tid):
			by_task[tid] = []
		by_task[tid].append(row)

	# Build the main task list
	for tid in by_task.keys():
		var rows = by_task[tid]
		if rows.size() != 2:
			push_warning("Task %s has %d rows (expected 2), skipping." % [tid, rows.size()])
			continue
		_tasks.append({
			"task_id": tid,
			"type": "main",
			"A": rows[0],
			"B": rows[1],
		})

	# Append the attention check (A is dominant on every attribute)
	var ac_id := 9001
	_tasks.append({
		"task_id": ac_id,
		"type": "attention_check",
		"A": _profile("Hazard",     "Near",   "Off-screen", "Ignored Long"),
		"B": _profile("Background", "Far",    "In-view",    "Just Appeared"),
	})

	# Two repeats — duplicate two random main tasks (different Task_ID)
	var mains: Array = _tasks.filter(func(t: Dictionary) -> bool: return t.type == "main")
	if mains.size() >= 2:
		mains.shuffle()
		for i in range(2):
			var rep: Dictionary = mains[i].duplicate(true)
			rep.task_id = 9100 + i
			rep.type = "repeat_%s" % ("a" if i == 0 else "b")
			_tasks.append(rep)

	# Randomize task presentation order
	_tasks.shuffle()

	_started_at = Time.get_datetime_string_from_system().replace(":", "-")
	$Margin/V/Header.visible = false
	pair_box.visible = true
	prompt_label.visible = true
	prompt_label.text = "Which object should the system alert you about FIRST?"
	_current_idx = 0
	_show_task(_current_idx)


# ============================================================================
# Render one task
# ============================================================================
func _show_task(idx: int) -> void:
	var t = _tasks[idx]
	task_label.text = "Task %d of %d" % [idx + 1, _tasks.size()]
	_render_option(option_a_lines, t.A)
	_render_option(option_b_lines, t.B)
	_task_start_msec = Time.get_ticks_msec()


func _render_option(container: VBoxContainer, profile: Dictionary) -> void:
	for c in container.get_children():
		c.queue_free()
	for attr in ATTRIBUTES:
		var raw_val: String = profile.get(attr, "?")
		var pretty: String = PRETTY.get(attr, {}).get(raw_val, raw_val)
		var lbl := Label.new()
		lbl.text = "• %s" % pretty
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		container.add_child(lbl)


# ============================================================================
# Handle pick — record both rows in long format
# ============================================================================
func _on_pick(which: String) -> void:
	if _current_idx < 0 or _current_idx >= _tasks.size():
		return
	var t = _tasks[_current_idx]
	var rt := Time.get_ticks_msec() - _task_start_msec

	for opt in ["A", "B"]:
		var profile = t[opt]
		var chosen = 1 if opt == which else 0
		_responses.append(",".join([
			_csv(_participant_id),
			str(t.task_id),
			opt,
			_csv(profile.Semantic_Class),
			_csv(profile.Distance_Band),
			_csv(profile.Visibility),
			_csv(profile.Unattended_Status),
			str(chosen),
			_csv(t.type),
			str(rt),
		]))

	_current_idx += 1
	if _current_idx >= _tasks.size():
		_finish()
	else:
		_show_task(_current_idx)


# ============================================================================
# Finish: write CSV
# ============================================================================
func _finish() -> void:
	pair_box.visible = false
	prompt_label.visible = false
	task_label.visible = false

	var dir := DirAccess.open("user://")
	if not dir.dir_exists("dce_responses"):
		dir.make_dir("dce_responses")

	var path := "user://dce_responses/%s_%s.csv" % [_participant_id, _started_at]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_line(SCHEMA_HEADER)
		for line in _responses:
			f.store_line(line)
		f.close()
		_show_done("Thank you! Your responses have been saved.\n\nFile: %s" % path)
	else:
		_show_done("Could not write the response file. Please notify the experimenter.")


func _show_done(msg: String) -> void:
	done_panel.visible = true
	done_label.text = msg


# ============================================================================
# Helpers
# ============================================================================
func _profile(sclass: String, dband: String, vis: String, unatt: String) -> Dictionary:
	return {
		"Semantic_Class": sclass,
		"Distance_Band": dband,
		"Visibility": vis,
		"Unattended_Status": unatt,
	}


func _csv(s: String) -> String:
	# Quote any field containing a comma or quote, double-up internal quotes.
	if s.contains(",") or s.contains("\""):
		return "\"%s\"" % s.replace("\"", "\"\"")
	return s


func _load_design_csv(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		return []
	var rows: Array = []
	var header := f.get_csv_line()
	while not f.eof_reached():
		var fields := f.get_csv_line()
		if fields.is_empty() or fields.size() == 1 and fields[0] == "":
			continue
		var row := {}
		for i in range(min(header.size(), fields.size())):
			row[header[i]] = fields[i]
		rows.append(row)
	f.close()
	return rows
