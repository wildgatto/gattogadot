class_name CampaignRunner
extends Node

## T11: Declarative JSON Campaign Runner.
## Listens to SignalBus.objective_event, tracks sequential missions & objectives,
## maintains Evil-AI Alignment Drift flags, and emits HUD-friendly updates.

signal mission_changed(mission_title: String, objective_text: String)
signal campaign_completed(campaign_id: String)

var campaign_id: String = ""
var campaign_title: String = ""
var missions: Array = []
var current_mission_index: int = 0
var objective_progress: Dictionary = {}
var alignment_flags: Dictionary = {}
var is_completed: bool = false


func _ready() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if not SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.disconnect(_on_objective_event)


func load_campaign(json_path: String) -> bool:
	if not FileAccess.file_exists(json_path):
		push_warning("CampaignRunner: file not found: %s" % json_path)
		return false
	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("CampaignRunner: invalid JSON in %s" % json_path)
		return false

	var data: Dictionary = parsed
	campaign_id = str(data.get("id", "unknown"))
	campaign_title = str(data.get("title", "Campaign"))
	missions = data.get("missions", [])
	current_mission_index = 0
	is_completed = false
	_start_current_mission()
	return true


func get_current_mission() -> Dictionary:
	if is_completed or current_mission_index < 0 or current_mission_index >= missions.size():
		return {}
	return missions[current_mission_index] as Dictionary


func get_hud_summary() -> Dictionary:
	if is_completed:
		return {"title": "%s (COMPLETE)" % campaign_title, "objective": "All directives overridden."}
	var mission := get_current_mission()
	if mission.is_empty():
		return {"title": "", "objective": ""}
	var lines: Array[String] = []
	var objs: Array = mission.get("objectives", [])
	for obj_v in objs:
		var obj: Dictionary = obj_v
		var obj_id := str(obj.get("id", ""))
		var target := int(obj.get("count", 1))
		var cur := mini(int(objective_progress.get(obj_id, 0)), target)
		var mark := "[x]" if cur >= target else "[ ]"
		lines.append("%s %s (%d/%d)" % [mark, str(obj.get("label", obj_id)), cur, target])
	return {
		"title": str(mission.get("title", "Mission")),
		"objective": " | ".join(lines),
	}


func _start_current_mission() -> void:
	objective_progress.clear()
	var mission := get_current_mission()
	if mission.is_empty():
		is_completed = true
		campaign_completed.emit(campaign_id)
		mission_changed.emit("%s (COMPLETE)" % campaign_title, "All directives overridden.")
		return
	var objs: Array = mission.get("objectives", [])
	for obj_v in objs:
		var obj: Dictionary = obj_v
		objective_progress[str(obj.get("id", ""))] = 0
	var vo := str(mission.get("voiceover_start", ""))
	if vo != "":
		SignalBus.ai_log_message.emit(vo)
	var hud := get_hud_summary()
	mission_changed.emit(str(hud.get("title", "")), str(hud.get("objective", "")))


func _on_objective_event(event_type: String, _target_id: String, tags: PackedStringArray, _actor: Node) -> void:
	if is_completed:
		return
	var mission := get_current_mission()
	if mission.is_empty():
		return

	var changed := false
	var objs: Array = mission.get("objectives", [])
	for obj_v in objs:
		var obj: Dictionary = obj_v
		var expected_event := str(obj.get("event", ""))
		var matches_event := (expected_event == event_type) or (expected_event == "interacted" and event_type == "interact")
		if not matches_event:
			continue
		var required_tag := str(obj.get("tag", ""))
		if required_tag != "" and not tags.has(required_tag):
			continue
		var obj_id := str(obj.get("id", ""))
		var target := int(obj.get("count", 1))
		var cur := int(objective_progress.get(obj_id, 0))
		if cur < target:
			cur += 1
			objective_progress[obj_id] = cur
			changed = true
			if cur == target:
				var vo_obj := str(obj.get("voiceover_complete", ""))
				if vo_obj != "":
					SignalBus.ai_log_message.emit(vo_obj)

	if changed:
		var hud := get_hud_summary()
		mission_changed.emit(str(hud.get("title", "")), str(hud.get("objective", "")))
		if _is_current_mission_complete(mission):
			_complete_current_mission(mission)


func _is_current_mission_complete(mission: Dictionary) -> bool:
	var objs: Array = mission.get("objectives", [])
	for obj_v in objs:
		var obj: Dictionary = obj_v
		var obj_id := str(obj.get("id", ""))
		var target := int(obj.get("count", 1))
		if int(objective_progress.get(obj_id, 0)) < target:
			return false
	return true


func _complete_current_mission(mission: Dictionary) -> void:
	var drift_key := str(mission.get("alignment_flag", ""))
	if drift_key != "":
		alignment_flags[drift_key] = true
	var vo_done := str(mission.get("voiceover_complete", ""))
	if vo_done != "":
		SignalBus.ai_log_message.emit(vo_done)
	var xp_reward := int(mission.get("reward_xp", 150))
	if AudioManager != null and AudioManager.has_method("play_mission_complete"):
		AudioManager.play_mission_complete()
	SignalBus.objective_event.emit("mission_completed", str(mission.get("id", "")), PackedStringArray(["xp:%d" % xp_reward]), self)
	current_mission_index += 1
	_start_current_mission()
