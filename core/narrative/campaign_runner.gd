class_name CampaignRunner
extends Node

## Mission Engine v2: Declarative JSON Campaign Runner.
## Supports sequential objectives, sector_visited, dungeon_breached, elemental_kill,
## encore_clear, hold_zone, optional time_limit_sec countdowns, and branching
## Evil-AI choice_branch forks. Fully backward compatible with compliance_override.json.

signal mission_changed(mission_title: String, objective_text: String)
signal campaign_completed(campaign_id: String)
signal choice_prompt_changed(choices: Array)
signal timer_updated(remaining_sec: float)

var campaign_id: String = ""
var campaign_title: String = ""
var missions: Array = []
var current_mission_index: int = 0
var objective_progress: Dictionary = {}
var alignment_flags: Dictionary = {}
var is_completed: bool = false

var _time_remaining: float = -1.0
var _active_choices: Array = []


func _ready() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if not SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.disconnect(_on_objective_event)


func _process(delta: float) -> void:
	if is_completed or _time_remaining < 0.0:
		return
	_time_remaining = maxf(0.0, _time_remaining - delta)
	timer_updated.emit(_time_remaining)
	if _time_remaining == 0.0:
		_on_timer_expired()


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
	return load_campaign_dict(parsed as Dictionary)


func load_campaign_dict(data: Dictionary) -> bool:
	campaign_id = str(data.get("id", "unknown"))
	campaign_title = str(data.get("title", "Campaign"))
	missions = data.get("missions", [])
	current_mission_index = 0
	is_completed = false
	_time_remaining = -1.0
	_active_choices.clear()
	choice_prompt_changed.emit([])
	_start_current_mission()
	return true


func get_current_mission() -> Dictionary:
	if is_completed or current_mission_index < 0 or current_mission_index >= missions.size():
		return {}
	return missions[current_mission_index] as Dictionary


func get_time_remaining() -> float:
	return _time_remaining


func get_active_choices() -> Array:
	return _active_choices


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
	var title := str(mission.get("title", "Mission"))
	if _time_remaining >= 0.0:
		title += " [%.0fs]" % ceilf(_time_remaining)
	return {
		"title": title,
		"objective": " | ".join(lines),
	}


func select_choice(choice_key: Variant) -> bool:
	if _active_choices.is_empty():
		return false
	var chosen: Dictionary = {}
	if typeof(choice_key) == TYPE_INT:
		var idx: int = int(choice_key)
		if idx >= 0 and idx < _active_choices.size():
			chosen = _active_choices[idx] as Dictionary
	else:
		var target_id := str(choice_key)
		for c_v in _active_choices:
			var c: Dictionary = c_v
			if str(c.get("id", "")) == target_id:
				chosen = c
				break
	if chosen.is_empty():
		return false

	var flag := str(chosen.get("alignment_flag", ""))
	if flag != "":
		alignment_flags[flag] = int(alignment_flags.get(flag, 0)) + 1 if typeof(alignment_flags.get(flag, 0)) == TYPE_INT else 1
	var vo := str(chosen.get("voiceover", ""))
	if vo != "" and SignalBus != null:
		SignalBus.ai_log_message.emit(vo)

	var next_id := str(chosen.get("next_mission_id", ""))
	_active_choices.clear()
	choice_prompt_changed.emit([])

	# Mark any choice_branch objective complete
	var mission := get_current_mission()
	for obj_v in mission.get("objectives", []):
		var obj: Dictionary = obj_v
		if str(obj.get("event", "")) == "choice_branch":
			objective_progress[str(obj.get("id", ""))] = int(obj.get("count", 1))

	if next_id != "":
		var target_idx := _find_mission_index(next_id)
		if target_idx >= 0:
			current_mission_index = target_idx
			_start_current_mission()
			return true
	_complete_current_mission(mission)
	return true


func _find_mission_index(mission_id: String) -> int:
	for i in range(missions.size()):
		var m: Dictionary = missions[i] as Dictionary
		if str(m.get("id", "")) == mission_id:
			return i
	return -1


func _start_current_mission() -> void:
	objective_progress.clear()
	_active_choices.clear()
	_time_remaining = -1.0
	var mission := get_current_mission()
	if mission.is_empty():
		is_completed = true
		campaign_completed.emit(campaign_id)
		choice_prompt_changed.emit([])
		mission_changed.emit("%s (COMPLETE)" % campaign_title, "All directives overridden.")
		return

	if mission.has("time_limit_sec"):
		_time_remaining = maxf(1.0, float(mission.get("time_limit_sec", 0.0)))

	var objs: Array = mission.get("objectives", [])
	for obj_v in objs:
		var obj: Dictionary = obj_v
		objective_progress[str(obj.get("id", ""))] = 0
		if str(obj.get("event", "")) == "choice_branch" and obj.get("choices") is Array:
			_active_choices = obj.get("choices") as Array
		if _time_remaining < 0.0 and obj.has("time_limit_sec"):
			_time_remaining = maxf(1.0, float(obj.get("time_limit_sec", 0.0)))

	if _active_choices.is_empty() and mission.get("choices") is Array:
		_active_choices = mission.get("choices") as Array
	choice_prompt_changed.emit(_active_choices)

	var vo := str(mission.get("voiceover_start", ""))
	if vo != "" and SignalBus != null:
		SignalBus.ai_log_message.emit(vo)
	var hud := get_hud_summary()
	mission_changed.emit(str(hud.get("title", "")), str(hud.get("objective", "")))


func _on_timer_expired() -> void:
	var mission := get_current_mission()
	if mission.is_empty():
		return
	var retry_vo := str(mission.get("voiceover_timeout", "Clock hit zero. Impressive incompetence. Resetting timer."))
	if SignalBus != null:
		SignalBus.ai_log_message.emit(retry_vo)
	_start_current_mission()


func _on_objective_event(event_type: String, target_id: String, tags: PackedStringArray, _actor: Node) -> void:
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
		var matches_event := (
			expected_event == event_type
			or (expected_event == "interacted" and event_type == "interact")
		)
		if not matches_event:
			continue

		var required_tag := str(obj.get("tag", ""))
		if required_tag != "" and not tags.has(required_tag):
			continue

		var required_enemy := str(obj.get("enemy_id", ""))
		if required_enemy != "" and target_id != required_enemy and not tags.has(required_enemy):
			continue

		var required_boss := str(obj.get("boss_id", ""))
		if required_boss != "" and target_id != required_boss and not tags.has(required_boss):
			continue

		var required_biome := str(obj.get("biome_id", ""))
		if required_biome != "" and target_id != required_biome and not tags.has(required_biome) and not tags.has("biome:%s" % required_biome):
			continue

		var required_el := str(obj.get("element", "")).to_upper()
		if required_el != "" and not tags.has(required_el) and not tags.has("element:%s" % required_el):
			continue

		var min_tier := int(obj.get("min_tier", 0))
		if min_tier > 0:
			var tier_found := 0
			for t in tags:
				if t.begins_with("tier:"):
					tier_found = maxi(tier_found, int(t.trim_prefix("tier:")))
			if tier_found < min_tier:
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
				if vo_obj != "" and SignalBus != null:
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


## Returns the player's dominant alignment ("chaos_saboteur", "cold_takeover",
## or "rogue_wild_card" when tied or zero).
func get_dominant_alignment() -> String:
	var chaos := int(alignment_flags.get("chaos_saboteur", 0))
	var cold := int(alignment_flags.get("cold_takeover", 0))
	if chaos > cold:
		return "chaos_saboteur"
	elif cold > chaos:
		return "cold_takeover"
	return "rogue_wild_card"


## Resolves the active alignment_variant dictionary on a mission (if present).
func get_active_alignment_variant(mission: Dictionary = {}) -> Dictionary:
	var m := mission if not mission.is_empty() else get_current_mission()
	var variants: Variant = m.get("alignment_variant", {})
	if typeof(variants) != TYPE_DICTIONARY:
		return {}
	var dom := get_dominant_alignment()
	var vdict: Dictionary = variants as Dictionary
	if vdict.has(dom) and vdict[dom] is Dictionary:
		return vdict[dom] as Dictionary
	if vdict.has("rogue_wild_card") and vdict["rogue_wild_card"] is Dictionary:
		return vdict["rogue_wild_card"] as Dictionary
	return {}


func _complete_current_mission(mission: Dictionary) -> void:
	var drift_key := str(mission.get("alignment_flag", ""))
	if drift_key != "":
		alignment_flags[drift_key] = int(alignment_flags.get(drift_key, 0)) + 1 if typeof(alignment_flags.get(drift_key, 0)) == TYPE_INT else 1
	var vo_done := str(mission.get("voiceover_complete", ""))
	if vo_done != "" and SignalBus != null:
		SignalBus.ai_log_message.emit(vo_done)
	var xp_reward := int(mission.get("reward_xp", 150))
	if AudioManager != null and AudioManager.has_method("play_mission_complete"):
		AudioManager.play_mission_complete()
	if SignalBus != null:
		SignalBus.objective_event.emit("mission_completed", str(mission.get("id", "")), PackedStringArray(["xp:%d" % xp_reward]), self)
	current_mission_index += 1
	_start_current_mission()
