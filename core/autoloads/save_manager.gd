extends Node

## T13: Cross-World Save/Load Persistence.
## Serializes SkillTree progression, 4-slot procedural weapon loadout,
## CampaignRunner progress, exact player_state resume location, and multi-slot saves under user://saves/.

const SAVE_DIR: String = "user://saves"
const SAVE_PATH: String = "user://saves/profile.json"
const META_PATH: String = "user://saves/save_meta.json"
const QUICKSAVE_SLOT: String = "quicksave"
const AUTOSAVE_SLOT: String = "autosave"
const MANUAL_SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3", "slot_4", "slot_5"]
const ALL_SLOTS: Array[String] = ["quicksave", "autosave", "slot_1", "slot_2", "slot_3", "slot_4", "slot_5"]
const SAVE_VERSION: int = 1

const STARTER_PLAYER_SKINS: Array[String] = ["default_chassis", "male_ranger", "female_vanguard", "heavy_enforcer"]

const WeaponDataScript = preload("res://core/combat/weapon_data.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")

signal sidekick_unlocked(sidekick_data: Dictionary)
signal player_skin_changed(skin_id: String)
signal save_completed(slot_id: String, label: String)
signal save_deleted(slot_id: String)

var _player: Node = null
var _skill_tree: Node = null
var _campaign_runner: Node = null
var _workbench: Node = null
var _escalation_arena: Node = null
var _mission_manager: Node = null
var _bound: bool = false
var salvaged_parts: Dictionary = {}
var escalation_best_wave: int = 0
var gauntlet_best_wave: int = 0
var gauntlet_high_score: int = 0
var discovered_hubs: Array[String] = ["nyc_spire"]
var discovered_landmarks: Array[String] = []
var discovered_cities: Array[String] = []
var completed_mission_hubs: Array[String] = []
var completed_side_mission_hubs: Array[String] = []
var completed_side_mission_ids: Array[String] = []
var unlocked_act_perks: Array[String] = []
var mission_credits: int = 0
var owned_legendaries: Array[String] = []
var equipped_legendary_id: String = ""
var state_resources: Dictionary = {"alloy": 25, "flux": 20, "cryo_core": 10, "plasma_cell": 15}
var scrap_parts: int = 30
var salvage_parts: int = 40
var vehicle_vouchers: int = 0
var market_state: Dictionary = {}
var completed_heists: Array[String] = []
var claimed_radio_towers: Array[String] = []
var crafted_weapon_mods: Dictionary = {}
var faction_reputation: Dictionary = {
	"rebels": 0,
	"locals": 0,
	"syndicate": 0,
	"watchlist": 0,
}
var hover_bike_upgrades: Dictionary = {
	"turbo_boost": 0,
	"jump_thrusters": 0,
	"ramming_shield": 0,
	"plasma_turret": 0,
}
var federal_core_unlocked: bool = false
var overmind_defeated: bool = false
var chaos_tier: int = 0
var max_chaos_tier_unlocked: int = 0
var pending_start_mode: String = "normal" # "normal" | "tutorial" | "state_select" | "resume" | "scrapyard_hub" | "harvester_gauntlet"
var pending_starting_hub_id: String = ""
var current_hub_id: String = "nyc_spire"
var last_saved_slot: String = ""
var pending_restore_player_state: Dictionary = {}
var _last_player_state: Dictionary = {}
var _last_loaded_data: Dictionary = {}
var _skip_next_bind_load: bool = false
var _current_slot_label: String = ""
var seen_cold_open: bool = false
var played_cutscenes: Array[String] = []
var completed_100_states: Array[String] = []
var selected_sidekick: String = "scrapjaw"
var unlocked_sidekicks: Array[String] = ["scrapjaw", "patch9", "bastionx"]
var defended_landmark_ids: Array[String] = []
var unlock_all_sidekicks_sandbox: bool = false
var equipped_shield_core: String = ""
var owned_shield_cores: Array[String] = []
var codex_stats: Dictionary = {
	"states_liberated": 0,
	"states_100_cleared": 0,
	"landmarks_defended": 0,
	"presidents_unlocked": 0,
	"bosses_defeated": 0,
	"popup_ads_shot": 0,
	"mimics_scrapped": 0,
	"pinata_trucks_raided": 0,
	"highest_crit_damage": 0.0,
	"longest_vehicle_airtime_sec": 0.0,
	"total_enemies_scrapped": 0,
	"dancing_enemies_eliminated": 0,
}
var unlocked_achievements: Array[String] = []
var equipped_cosmetic_id: String = "default_cyan"
var equipped_player_skin_id: String = "default_chassis"
var camera_perspective: int = 0
var camera_shoulder_sign: float = 1.0


func _ready() -> void:
	_load_sandbox_flag_from_settings()
	_load_save_meta()
	if SignalBus != null:
		if SignalBus.has_signal("sector_travel_requested") and not SignalBus.sector_travel_requested.is_connected(_on_sector_travel_requested):
			SignalBus.sector_travel_requested.connect(_on_sector_travel_requested)
		if SignalBus.has_signal("objective_event") and not SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	if SignalBus != null:
		if SignalBus.has_signal("sector_travel_requested") and SignalBus.sector_travel_requested.is_connected(_on_sector_travel_requested):
			SignalBus.sector_travel_requested.disconnect(_on_sector_travel_requested)
		if SignalBus.has_signal("objective_event") and SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.disconnect(_on_objective_event)


func bind_runtime(player_node: Node, skill_tree_node: Node, campaign_runner_node: Node) -> void:
	_player = player_node
	_skill_tree = skill_tree_node
	_campaign_runner = campaign_runner_node
	_bound = true
	if _skill_tree != null and _skill_tree.has_signal("skill_unlocked"):
		if not _skill_tree.skill_unlocked.is_connected(_on_skill_unlocked):
			_skill_tree.skill_unlocked.connect(_on_skill_unlocked)
	if _skip_next_bind_load and not _last_loaded_data.is_empty():
		_skip_next_bind_load = false
		_apply_runtime_nodes_from_dict(_last_loaded_data)
	else:
		load_profile()


func bind_mission_manager(mission_manager_node: Node) -> void:
	_mission_manager = mission_manager_node
	if _mission_manager != null and _mission_manager.has_method("from_save_dict"):
		_mission_manager.call("from_save_dict", {
			"completed_hubs": completed_mission_hubs,
			"completed_side_hubs": completed_side_mission_hubs,
			"completed_side_mission_ids": completed_side_mission_ids,
			"unlocked_act_perks": unlocked_act_perks,
			"credits": mission_credits,
		})


func _find_mounted_vehicle(player_node: Node) -> Node3D:
	if player_node == null or not is_instance_valid(player_node) or not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	for v in tree.get_nodes_in_group("vehicles"):
		if v is Node3D and is_instance_valid(v):
			if v.get("_rider") == player_node:
				return v as Node3D
	return null


func _capture_live_player_state() -> Dictionary:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		var fallback := _last_player_state.duplicate(true)
		if not fallback.is_empty():
			fallback["camera_perspective"] = clampi(camera_perspective, 0, 2)
			fallback["camera_shoulder_sign"] = -1.0 if camera_shoulder_sign < 0.0 else 1.0
		return fallback
	var hub_id := current_hub_id
	if is_inside_tree() and get_tree() != null and get_tree().current_scene != null:
		var scene_hub: Variant = get_tree().current_scene.get("_active_hub_id")
		if scene_hub is String and not str(scene_hub).is_empty():
			hub_id = str(scene_hub)
			current_hub_id = hub_id
	if hub_id.is_empty():
		hub_id = "nyc_spire"

	var pos := Vector3.ZERO
	var yaw := 0.0
	var mounted_vehicle := _find_mounted_vehicle(_player)
	if mounted_vehicle != null:
		pos = mounted_vehicle.global_position + Vector3(0.0, 1.0, 0.0)
		yaw = mounted_vehicle.rotation.y
	elif _player is Node3D:
		var p3 := _player as Node3D
		pos = p3.global_position
		yaw = p3.rotation.y

	var hp := 100.0
	var shield := 100.0
	var hc: Variant = _player.get("health_component")
	if hc != null and is_instance_valid(hc):
		if hc.get("current_health") != null:
			hp = float(hc.get("current_health"))
		if hc.get("current_shield") != null:
			shield = float(hc.get("current_shield"))
	else:
		if _player.get("hp") != null:
			hp = float(_player.get("hp"))
		if _player.get("shield") != null:
			shield = float(_player.get("shield"))

	var active_mission_stage := 0
	if _mission_manager != null and is_instance_valid(_mission_manager):
		var active_mhub: Variant = _mission_manager.get("active_hub_id")
		if active_mhub is String and not str(active_mhub).is_empty():
			active_mission_stage = maxi(1, int(_mission_manager.get("current_stage")))

	if _player.has_method("get_camera_mode"):
		camera_perspective = clampi(int(_player.call("get_camera_mode")), 0, 2)
	if _player.has_method("get_camera_shoulder_sign"):
		camera_shoulder_sign = -1.0 if float(_player.call("get_camera_shoulder_sign")) < 0.0 else 1.0

	var state: Dictionary = {
		"hub_id": hub_id,
		"position": [pos.x, pos.y, pos.z],
		"yaw": yaw,
		"hp": hp,
		"shield": shield,
		"active_mission_stage": active_mission_stage,
		"camera_perspective": camera_perspective,
		"camera_shoulder_sign": camera_shoulder_sign,
	}
	_last_player_state = state.duplicate(true)
	return state


func _normalize_player_state(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d := raw as Dictionary
	var hub_id := str(d.get("hub_id", "")).strip_edges()
	var pos_arr: Array[float] = []
	var pos_v: Variant = d.get("position", [])
	if pos_v is Array and (pos_v as Array).size() >= 3:
		var pa := pos_v as Array
		pos_arr = [float(pa[0]), float(pa[1]), float(pa[2])]
	if hub_id.is_empty() and pos_arr.is_empty():
		return {}
	if hub_id.is_empty():
		hub_id = "nyc_spire"
	var out: Dictionary = {
		"hub_id": hub_id,
		"position": pos_arr if pos_arr.size() == 3 else [0.0, 1.2, 2.0],
		"yaw": float(d.get("yaw", 0.0)),
		"active_mission_stage": maxi(0, int(d.get("active_mission_stage", 0))),
	}
	if d.has("hp"):
		out["hp"] = float(d.get("hp", 100.0))
	if d.has("shield"):
		out["shield"] = float(d.get("shield", 100.0))
	if d.has("camera_perspective"):
		out["camera_perspective"] = clampi(int(d.get("camera_perspective", 0)), 0, 2)
	if d.has("camera_shoulder_sign"):
		out["camera_shoulder_sign"] = -1.0 if float(d.get("camera_shoulder_sign", 1.0)) < 0.0 else 1.0
	return out


func sync_from_mission_manager() -> void:
	if _mission_manager == null or not is_instance_valid(_mission_manager):
		return
	if _mission_manager.has_method("to_save_dict"):
		var md: Dictionary = _mission_manager.call("to_save_dict")
		completed_mission_hubs.clear()
		var ch_v: Variant = md.get("completed_hubs", [])
		if ch_v is Array:
			for entry in (ch_v as Array):
				var sid := str(entry)
				if not sid.is_empty() and not completed_mission_hubs.has(sid):
					completed_mission_hubs.append(sid)
		completed_side_mission_hubs.clear()
		var csh_v: Variant = md.get("completed_side_hubs", [])
		if csh_v is Array:
			for entry in (csh_v as Array):
				var ssid := str(entry)
				if not ssid.is_empty() and not completed_side_mission_hubs.has(ssid):
					completed_side_mission_hubs.append(ssid)
		completed_side_mission_ids.clear()
		var csmid_v: Variant = md.get("completed_side_mission_ids", [])
		if csmid_v is Array:
			for entry in (csmid_v as Array):
				var mid := str(entry)
				if not mid.is_empty() and not completed_side_mission_ids.has(mid):
					completed_side_mission_ids.append(mid)
		unlocked_act_perks.clear()
		var ap_v: Variant = md.get("unlocked_act_perks", [])
		if ap_v is Array:
			for entry in (ap_v as Array):
				var pid := str(entry)
				if not pid.is_empty() and not unlocked_act_perks.has(pid):
					unlocked_act_perks.append(pid)
		mission_credits = maxi(0, int(md.get("credits", mission_credits)))


func build_save_dict() -> Dictionary:
	sync_from_mission_manager()
	var live_player_state := _capture_live_player_state()
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"saved_at_unix": Time.get_unix_time_from_system(),
		"slot_label": _current_slot_label,
		"seen_cold_open": seen_cold_open,
		"cutscenes": {
			"played": played_cutscenes.duplicate(),
			"completed_100_states": completed_100_states.duplicate(),
		},
		"skill_tree": {},
		"loadout": {"active_slot": 0, "slots": []},
		"campaign": {},
		"workbench": {"salvaged_parts": salvaged_parts.duplicate(true)},
		"escalation": {"best_wave": escalation_best_wave},
		"gauntlet": {"best_wave": gauntlet_best_wave, "high_score": gauntlet_high_score},
		"world": {"discovered_hubs": discovered_hubs.duplicate(), "discovered_landmarks": discovered_landmarks.duplicate(), "discovered_cities": discovered_cities.duplicate()},
		"missions": {"completed_hubs": completed_mission_hubs.duplicate(), "completed_side_hubs": completed_side_mission_hubs.duplicate(), "completed_side_mission_ids": completed_side_mission_ids.duplicate(), "unlocked_act_perks": unlocked_act_perks.duplicate(), "credits": mission_credits},
		"legendaries": {"owned": owned_legendaries.duplicate(), "equipped": equipped_legendary_id},
		"resources": state_resources.duplicate(true),
		"scrap_parts": scrap_parts,
		"salvage_parts": salvage_parts,
		"vehicle_vouchers": vehicle_vouchers,
		"market_state": market_state.duplicate(true),
		"completed_heists": completed_heists.duplicate(),
		"claimed_radio_towers": claimed_radio_towers.duplicate(),
		"crafted_mods": crafted_weapon_mods.duplicate(true),
		"factions": faction_reputation.duplicate(true),
		"hover_bike_upgrades": hover_bike_upgrades.duplicate(true),
		"sidekick": {
			"selected": selected_sidekick,
			"unlocked": unlocked_sidekicks.duplicate(),
			"defended_landmark_ids": defended_landmark_ids.duplicate(),
		},
		"shield_cores": {"equipped": equipped_shield_core, "owned": owned_shield_cores.duplicate()},
		"codex": {
			"stats": codex_stats.duplicate(true),
			"unlocked_achievements": unlocked_achievements.duplicate(),
			"equipped_cosmetic_id": equipped_cosmetic_id,
			"equipped_player_skin_id": equipped_player_skin_id,
		},
		"endgame": {
			"federal_core_unlocked": federal_core_unlocked,
			"overmind_defeated": overmind_defeated,
			"chaos_tier": chaos_tier,
			"max_chaos_tier_unlocked": max_chaos_tier_unlocked,
		},
	}
	if not live_player_state.is_empty():
		data["player_state"] = live_player_state
	else:
		data["player_state"] = {
			"camera_perspective": clampi(camera_perspective, 0, 2),
			"camera_shoulder_sign": -1.0 if camera_shoulder_sign < 0.0 else 1.0,
		}
	if _mission_manager != null and _mission_manager.has_method("to_save_dict"):
		data["missions"] = _mission_manager.call("to_save_dict")
	if _workbench != null and _workbench.has_method("to_save_dict"):
		data["workbench"] = {"salvaged_parts": _workbench.call("to_save_dict")}
	if _escalation_arena != null and _escalation_arena.has_method("to_save_dict"):
		data["escalation"] = _escalation_arena.call("to_save_dict")
	if _skill_tree != null:
		data["skill_tree"] = {
			"level": int(_skill_tree.get("level")),
			"xp": int(_skill_tree.get("xp")),
			"xp_to_next": int(_skill_tree.get("xp_to_next")),
			"skill_points": int(_skill_tree.get("skill_points")),
			"unlocked": _skill_tree.get("unlocked").duplicate(true) if _skill_tree.get("unlocked") is Dictionary else {},
		}
	if _player != null:
		var raw_slots: Variant = _player.get("weapon_slots")
		var active_idx: Variant = _player.get("active_slot")
		if not (raw_slots is Array):
			raw_slots = _player.get("_loadout")
			active_idx = _player.get("_active_slot")
		if raw_slots is Array:
			var serialized_slots: Array = []
			for w in raw_slots:
				if w != null and w.has_method("to_dict"):
					serialized_slots.append(w.to_dict())
			data["loadout"] = {
				"active_slot": int(active_idx) if active_idx != null else 0,
				"slots": serialized_slots,
			}
	if _campaign_runner != null:
		data["campaign"] = {
			"campaign_id": str(_campaign_runner.get("campaign_id")),
			"current_mission_index": int(_campaign_runner.get("current_mission_index")),
			"is_completed": bool(_campaign_runner.get("is_completed")),
			"objective_progress": _campaign_runner.get("objective_progress").duplicate(true) if _campaign_runner.get("objective_progress") is Dictionary else {},
			"alignment_flags": _campaign_runner.get("alignment_flags").duplicate(true) if _campaign_runner.get("alignment_flags") is Dictionary else {},
		}
	return data


func _ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func get_slot_path(slot_id: String) -> String:
	var clean := slot_id.to_lower().strip_edges()
	if clean == "profile":
		return SAVE_PATH
	var safe := ""
	for i in range(clean.length()):
		var c := clean[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_":
			safe += c
	if safe.is_empty():
		safe = "slot_1"
	return "%s/%s.json" % [SAVE_DIR, safe]


func get_slot_display_name(slot_id: String) -> String:
	match slot_id:
		QUICKSAVE_SLOT:
			return "Quick Save"
		AUTOSAVE_SLOT:
			return "Auto Save"
		"profile":
			return "Profile Save"
		_:
			if slot_id.begins_with("slot_"):
				return "Slot %s" % slot_id.substr(5)
			return slot_id.capitalize()


func get_state_display_name(hub_id: String) -> String:
	if hub_id.is_empty() or hub_id == "nyc_spire":
		return "New York — Breach Plaza"
	if hub_id == "scrapyard_hub":
		return "The Scrapyard Garage"
	if hub_id == "harvester_gauntlet":
		return "Harvester Gauntlet"
	var hub: Dictionary = USWorldMap.get_hub(hub_id)
	if not hub.is_empty():
		return str(hub.get("name", hub_id))
	return hub_id


func _format_unix_timestamp(unix_ts: float) -> String:
	if unix_ts <= 0.0:
		return "Unknown Time"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(int(unix_ts))
	return "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]


func _load_save_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		return
	var f := FileAccess.open(META_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		last_saved_slot = str((parsed as Dictionary).get("last_saved_slot", ""))


func _save_save_meta() -> void:
	_ensure_save_dir()
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"last_saved_slot": last_saved_slot}, "\t"))


func save_profile(path: String = SAVE_PATH) -> bool:
	if not DirAccess.dir_exists_absolute(SAVE_DIR) and path.begins_with(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: failed to open %s for writing." % path)
		return false
	file.store_string(JSON.stringify(build_save_dict(), "\t"))
	if path == SAVE_PATH:
		last_saved_slot = "profile"
		_save_save_meta()
	return true


func save_to_slot(slot_id: String, label: String = "") -> bool:
	var clean := slot_id.to_lower().strip_edges()
	if clean.is_empty():
		return false
	var path := get_slot_path(clean)
	_ensure_save_dir()
	var final_label := label.strip_edges()
	if final_label.is_empty():
		final_label = get_slot_display_name(clean)
	_current_slot_label = final_label
	var payload := build_save_dict()
	payload["slot_id"] = clean
	payload["slot_label"] = final_label
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: failed to open %s for writing." % path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	last_saved_slot = clean
	_save_save_meta()
	save_completed.emit(clean, final_label)
	return true


func load_profile(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: malformed JSON in %s; falling back to fresh profile." % path)
		return false
	apply_save_dict(parsed as Dictionary)
	return true


func load_from_slot(slot_id: String) -> bool:
	var clean := slot_id.to_lower().strip_edges()
	if clean.is_empty():
		return false
	var path := get_slot_path(clean)
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: malformed JSON in %s." % path)
		return false
	var data := parsed as Dictionary
	_last_loaded_data = data.duplicate(true)
	_skip_next_bind_load = true
	apply_save_dict(data)
	return true


func delete_slot(slot_id: String) -> bool:
	var clean := slot_id.to_lower().strip_edges()
	if clean.is_empty():
		return false
	var path := get_slot_path(clean)
	if not FileAccess.file_exists(path):
		return false
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err != OK:
		err = DirAccess.remove_absolute(path)
	if err != OK:
		push_warning("SaveManager: failed to delete %s (err=%d)." % [path, err])
		return false
	if last_saved_slot == clean:
		last_saved_slot = _compute_newest_slot_id()
		_save_save_meta()
	save_deleted.emit(clean)
	return true


func _read_slot_summary(slot_id: String) -> Dictionary:
	var path := get_slot_path(slot_id)
	var default_label := get_slot_display_name(slot_id)
	var empty_meta: Dictionary = {
		"slot_id": slot_id,
		"exists": false,
		"label": default_label,
		"hub_id": "",
		"state_name": "Empty Slot",
		"saved_at_unix": 0.0,
		"formatted_time": "--",
		"level": 1,
		"states_liberated": 0,
		"presidents_unlocked": 0,
		"scrap_parts": 0,
		"salvage_parts": 0,
	}
	if not FileAccess.file_exists(path):
		return empty_meta
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return empty_meta
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return empty_meta
	var d := parsed as Dictionary
	var saved_unix := float(d.get("saved_at_unix", 0.0))
	if saved_unix <= 0.0:
		saved_unix = float(FileAccess.get_modified_time(path))
	var ps := _normalize_player_state(d.get("player_state", {}))
	var hub_id := str(ps.get("hub_id", "nyc_spire"))
	var st_v: Variant = d.get("skill_tree", {})
	var level := maxi(1, int((st_v as Dictionary).get("level", 1))) if st_v is Dictionary else 1
	var mis_v: Variant = d.get("missions", {})
	var states_lib := 0
	if mis_v is Dictionary and (mis_v as Dictionary).get("completed_hubs") is Array:
		states_lib = ((mis_v as Dictionary).get("completed_hubs") as Array).size()
	var pres_count := 0
	var sk_v: Variant = d.get("sidekick", {})
	if sk_v is Dictionary and (sk_v as Dictionary).get("unlocked") is Array:
		for uid in ((sk_v as Dictionary).get("unlocked") as Array):
			if SidekickCatalogScript.is_president(str(uid).to_lower().strip_edges()):
				pres_count += 1
	var lbl := str(d.get("slot_label", "")).strip_edges()
	if lbl.is_empty():
		lbl = default_label
	return {
		"slot_id": slot_id,
		"exists": true,
		"label": lbl,
		"hub_id": hub_id,
		"state_name": get_state_display_name(hub_id),
		"saved_at_unix": saved_unix,
		"formatted_time": _format_unix_timestamp(saved_unix),
		"level": level,
		"states_liberated": states_lib,
		"presidents_unlocked": pres_count,
		"scrap_parts": maxi(0, int(d.get("scrap_parts", 0))),
		"salvage_parts": maxi(0, int(d.get("salvage_parts", 0))),
	}


func list_save_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for sid in ALL_SLOTS:
		result.append(_read_slot_summary(sid))
	return result


func _compute_newest_slot_id() -> String:
	var candidates: Array[String] = [QUICKSAVE_SLOT, AUTOSAVE_SLOT]
	for sid in MANUAL_SLOTS:
		candidates.append(sid)
	candidates.append("profile")

	var best_slot := ""
	var best_ts := -1.0
	for sid in candidates:
		var meta := _read_slot_summary(sid)
		if not bool(meta.get("exists", false)):
			continue
		var ts := float(meta.get("saved_at_unix", 0.0))
		if ts > best_ts or (is_equal_approx(ts, best_ts) and sid == last_saved_slot):
			best_ts = ts
			best_slot = sid
	return best_slot


func get_latest_save_slot() -> String:
	var newest := _compute_newest_slot_id()
	if not newest.is_empty():
		return newest
	if not last_saved_slot.is_empty() and FileAccess.file_exists(get_slot_path(last_saved_slot)):
		return last_saved_slot
	return ""


func has_any_save() -> bool:
	return not get_latest_save_slot().is_empty()


func load_latest_save() -> bool:
	var slot_id := get_latest_save_slot()
	if slot_id.is_empty():
		return false
	return load_from_slot(slot_id)


func apply_save_dict(data: Dictionary) -> void:
	seen_cold_open = bool(data.get("seen_cold_open", seen_cold_open))
	var cut_v: Variant = data.get("cutscenes", {})
	if cut_v is Dictionary:
		var cd := cut_v as Dictionary
		var pl_v: Variant = cd.get("played", [])
		if pl_v is Array:
			played_cutscenes.clear()
			for item in (pl_v as Array):
				var sid := str(item).strip_edges()
				if not sid.is_empty() and not played_cutscenes.has(sid):
					played_cutscenes.append(sid)
		var c100_v: Variant = cd.get("completed_100_states", [])
		if c100_v is Array:
			completed_100_states.clear()
			for item in (c100_v as Array):
				var sc := str(item).to_upper().strip_edges()
				if not sc.is_empty() and not completed_100_states.has(sc):
					completed_100_states.append(sc)
	var wb_v: Variant = data.get("workbench", {})
	if wb_v is Dictionary:
		var parts_v: Variant = (wb_v as Dictionary).get("salvaged_parts", {})
		if parts_v is Dictionary:
			salvaged_parts = (parts_v as Dictionary).duplicate(true)
			if _workbench != null and _workbench.has_method("from_save_dict"):
				_workbench.call("from_save_dict", salvaged_parts)
	var esc_v: Variant = data.get("escalation", {})
	if esc_v is Dictionary:
		escalation_best_wave = maxi(escalation_best_wave, int((esc_v as Dictionary).get("best_wave", 0)))
		if _escalation_arena != null and _escalation_arena.has_method("from_save_dict"):
			_escalation_arena.call("from_save_dict", {"best_wave": escalation_best_wave})
	var gau_v: Variant = data.get("gauntlet", {})
	if gau_v is Dictionary:
		gauntlet_best_wave = maxi(gauntlet_best_wave, int((gau_v as Dictionary).get("best_wave", 0)))
		gauntlet_high_score = maxi(gauntlet_high_score, int((gau_v as Dictionary).get("high_score", 0)))
	var world_v: Variant = data.get("world", {})
	if world_v is Dictionary:
		var dh_v: Variant = (world_v as Dictionary).get("discovered_hubs", [])
		if dh_v is Array:
			for h in (dh_v as Array):
				discover_hub(str(h))
		var dl_v: Variant = (world_v as Dictionary).get("discovered_landmarks", [])
		if dl_v is Array:
			discovered_landmarks.clear()
			for lid in (dl_v as Array):
				var sl := str(lid)
				if not sl.is_empty() and not discovered_landmarks.has(sl):
					discovered_landmarks.append(sl)
		var dc_v: Variant = (world_v as Dictionary).get("discovered_cities", [])
		if dc_v is Array:
			discovered_cities.clear()
			for entry in (dc_v as Array):
				var sc := str(entry)
				if not sc.is_empty() and not discovered_cities.has(sc):
					discovered_cities.append(sc)
	var mis_v: Variant = data.get("missions", {})
	if mis_v is Dictionary:
		var md: Dictionary = mis_v
		var ch_v: Variant = md.get("completed_hubs", [])
		if ch_v is Array:
			completed_mission_hubs.clear()
			for ch in (ch_v as Array):
				var sid := str(ch)
				if not sid.is_empty() and not completed_mission_hubs.has(sid):
					completed_mission_hubs.append(sid)
		var csh_v: Variant = md.get("completed_side_hubs", [])
		if csh_v is Array:
			completed_side_mission_hubs.clear()
			for csh in (csh_v as Array):
				var ssid := str(csh)
				if not ssid.is_empty() and not completed_side_mission_hubs.has(ssid):
					completed_side_mission_hubs.append(ssid)
		var csmid_v: Variant = md.get("completed_side_mission_ids", [])
		if csmid_v is Array:
			completed_side_mission_ids.clear()
			for csmid in (csmid_v as Array):
				var smid := str(csmid)
				if not smid.is_empty() and not completed_side_mission_ids.has(smid):
					completed_side_mission_ids.append(smid)
		var ap_v: Variant = md.get("unlocked_act_perks", [])
		if ap_v is Array:
			unlocked_act_perks.clear()
			for ap in (ap_v as Array):
				var pid := str(ap)
				if not pid.is_empty() and not unlocked_act_perks.has(pid):
					unlocked_act_perks.append(pid)
		mission_credits = maxi(0, int(md.get("credits", mission_credits)))
		if _mission_manager != null and _mission_manager.has_method("from_save_dict"):
			_mission_manager.call("from_save_dict", {
				"completed_hubs": completed_mission_hubs,
				"completed_side_hubs": completed_side_mission_hubs,
				"completed_side_mission_ids": completed_side_mission_ids,
				"unlocked_act_perks": unlocked_act_perks,
				"credits": mission_credits,
			})
	var leg_v: Variant = data.get("legendaries", {})
	if leg_v is Dictionary:
		var ld: Dictionary = leg_v
		var owned_v: Variant = ld.get("owned", [])
		if owned_v is Array:
			owned_legendaries.clear()
			for entry in (owned_v as Array):
				var sid := str(entry)
				if not sid.is_empty() and not owned_legendaries.has(sid):
					owned_legendaries.append(sid)
		equipped_legendary_id = str(ld.get("equipped", ""))
	var res_v: Variant = data.get("resources", {})
	if res_v is Dictionary:
		for rk in (res_v as Dictionary):
			state_resources[str(rk)] = maxi(0, int((res_v as Dictionary)[rk]))
	scrap_parts = maxi(0, int(data.get("scrap_parts", scrap_parts)))
	salvage_parts = maxi(0, int(data.get("salvage_parts", salvage_parts)))
	vehicle_vouchers = maxi(0, int(data.get("vehicle_vouchers", vehicle_vouchers)))
	var mkt_v: Variant = data.get("market_state", {})
	if mkt_v is Dictionary:
		market_state = (mkt_v as Dictionary).duplicate(true)
	var ch_list_v: Variant = data.get("completed_heists", [])
	if ch_list_v is Array:
		completed_heists.clear()
		for entry in (ch_list_v as Array):
			var hid := str(entry).strip_edges()
			if not hid.is_empty() and not completed_heists.has(hid):
				completed_heists.append(hid)
	var crt_v: Variant = data.get("claimed_radio_towers", [])
	if crt_v is Array:
		claimed_radio_towers.clear()
		for entry in (crt_v as Array):
			var tid := str(entry).strip_edges().to_lower()
			if not tid.is_empty() and not claimed_radio_towers.has(tid):
				claimed_radio_towers.append(tid)
	var cm_v: Variant = data.get("crafted_mods", {})
	if cm_v is Dictionary:
		crafted_weapon_mods = (cm_v as Dictionary).duplicate(true)
	var fac_v: Variant = data.get("factions", {})
	if fac_v is Dictionary:
		var fd := fac_v as Dictionary
		for fid in ["rebels", "locals", "syndicate", "watchlist"]:
			faction_reputation[fid] = clampi(int(fd.get(fid, faction_reputation.get(fid, 0))), -100, 100)
	var hb_v: Variant = data.get("hover_bike_upgrades", {})
	if hb_v is Dictionary:
		for uk in ["turbo_boost", "jump_thrusters", "ramming_shield", "plasma_turret"]:
			hover_bike_upgrades[uk] = clampi(int((hb_v as Dictionary).get(uk, 0)), 0, 5)
	var sk_v: Variant = data.get("sidekick", {})
	unlocked_sidekicks = ["scrapjaw", "patch9", "bastionx"]
	defended_landmark_ids.clear()
	if sk_v is Dictionary:
		var skd := sk_v as Dictionary
		var unl_v: Variant = skd.get("unlocked", data.get("unlocked_sidekicks", []))
		if unl_v is Array:
			for entry in (unl_v as Array):
				var uid := str(entry).to_lower().strip_edges()
				if not uid.is_empty() and SidekickCatalogScript.has_sidekick(uid) and not unlocked_sidekicks.has(uid):
					unlocked_sidekicks.append(uid)
		var def_v: Variant = skd.get("defended_landmark_ids", data.get("defended_landmark_ids", []))
		if def_v is Array:
			for entry in (def_v as Array):
				var lid := str(entry).strip_edges()
				if not lid.is_empty() and not defended_landmark_ids.has(lid):
					defended_landmark_ids.append(lid)
		var sid := str(skd.get("selected", "scrapjaw")).to_lower().strip_edges()
		if SidekickCatalogScript.has_sidekick(sid) and is_sidekick_unlocked(sid):
			selected_sidekick = sid
		else:
			selected_sidekick = "scrapjaw"
	var sc_v: Variant = data.get("shield_cores", {})
	if sc_v is Dictionary:
		equipped_shield_core = str((sc_v as Dictionary).get("equipped", ""))
		var own_sc_v: Variant = (sc_v as Dictionary).get("owned", [])
		if own_sc_v is Array:
			owned_shield_cores.clear()
			for entry in (own_sc_v as Array):
				var cid := str(entry)
				if not cid.is_empty() and not owned_shield_cores.has(cid):
					owned_shield_cores.append(cid)
	var codex_v: Variant = data.get("codex", {})
	if codex_v is Dictionary:
		var cdx := codex_v as Dictionary
		var cs_v: Variant = cdx.get("stats", {})
		if cs_v is Dictionary:
			for sk in (cs_v as Dictionary).keys():
				codex_stats[str(sk)] = (cs_v as Dictionary)[sk]
		var ua_v: Variant = cdx.get("unlocked_achievements", [])
		if ua_v is Array:
			unlocked_achievements.clear()
			for entry in (ua_v as Array):
				var aid := str(entry).strip_edges()
				if not aid.is_empty() and not unlocked_achievements.has(aid):
					unlocked_achievements.append(aid)
		var cos_id := str(cdx.get("equipped_cosmetic_id", "default_cyan")).strip_edges().to_lower()
		equipped_cosmetic_id = cos_id if not cos_id.is_empty() else "default_cyan"
		if cdx.has("equipped_player_skin_id"):
			equipped_player_skin_id = _normalize_player_skin_id(str(cdx.get("equipped_player_skin_id", "default_chassis")))
	if data.has("equipped_player_skin_id"):
		equipped_player_skin_id = _normalize_player_skin_id(str(data.get("equipped_player_skin_id", equipped_player_skin_id)))
	var eg_v: Variant = data.get("endgame", {})
	if eg_v is Dictionary:
		var eg: Dictionary = eg_v
		federal_core_unlocked = bool(eg.get("federal_core_unlocked", false))
		overmind_defeated = bool(eg.get("overmind_defeated", false))
		max_chaos_tier_unlocked = clampi(int(eg.get("max_chaos_tier_unlocked", 5 if overmind_defeated else 0)), 0, 5)
		chaos_tier = clampi(int(eg.get("chaos_tier", 0)), 0, max_chaos_tier_unlocked)

	# Exact resume player_state (backward compatible when omitted)
	if data.has("player_state") and data["player_state"] is Dictionary:
		var ps_raw := data["player_state"] as Dictionary
		if ps_raw.has("camera_perspective"):
			camera_perspective = clampi(int(ps_raw.get("camera_perspective", 0)), 0, 2)
		if ps_raw.has("camera_shoulder_sign"):
			camera_shoulder_sign = -1.0 if float(ps_raw.get("camera_shoulder_sign", 1.0)) < 0.0 else 1.0
		var normalized_ps := _normalize_player_state(ps_raw)
		pending_restore_player_state = normalized_ps.duplicate(true)
		_last_player_state = normalized_ps.duplicate(true)
		if not normalized_ps.is_empty():
			current_hub_id = str(normalized_ps.get("hub_id", current_hub_id))
	else:
		pending_restore_player_state = {}
	if data.has("camera_perspective"):
		camera_perspective = clampi(int(data.get("camera_perspective", camera_perspective)), 0, 2)
	if data.has("camera_shoulder_sign"):
		camera_shoulder_sign = -1.0 if float(data.get("camera_shoulder_sign", camera_shoulder_sign)) < 0.0 else 1.0

	_apply_runtime_nodes_from_dict(data)


func _apply_runtime_nodes_from_dict(data: Dictionary) -> void:
	var st_v: Variant = data.get("skill_tree", {})
	if _skill_tree != null and st_v is Dictionary:
		var st: Dictionary = st_v
		_skill_tree.set("level", maxi(1, int(st.get("level", 1))))
		_skill_tree.set("xp", maxi(0, int(st.get("xp", 0))))
		_skill_tree.set("xp_to_next", maxi(10, int(st.get("xp_to_next", 100))))
		_skill_tree.set("skill_points", maxi(0, int(st.get("skill_points", 1))))
		if st.get("unlocked") is Dictionary:
			_skill_tree.set("unlocked", (st["unlocked"] as Dictionary).duplicate(true))
		if _skill_tree.has_signal("progression_changed"):
			_skill_tree.emit_signal(
				"progression_changed",
				int(_skill_tree.get("level")),
				int(_skill_tree.get("xp")),
				int(_skill_tree.get("xp_to_next")),
				int(_skill_tree.get("skill_points"))
			)

	var lo_v: Variant = data.get("loadout", {})
	if _player != null and lo_v is Dictionary:
		var lo: Dictionary = lo_v
		var slots_v: Variant = lo.get("slots", [])
		if slots_v is Array and not (slots_v as Array).is_empty():
			var restored: Array = []
			for entry in (slots_v as Array):
				if entry is Dictionary:
					var w: Variant = WeaponDataScript.new()
					if w != null and w.has_method("from_dict"):
						w.call("from_dict", entry as Dictionary)
						restored.append(w)
			if not restored.is_empty():
				_player.set("weapon_slots", restored)
				var active_idx := clampi(int(lo.get("active_slot", 0)), 0, restored.size() - 1)
				_player.set("active_slot", active_idx)
				if _player.has_method("_emit_loadout"):
					_player.call("_emit_loadout")
	if _player != null:
		if _player.has_method("set_camera_shoulder_sign"):
			_player.call("set_camera_shoulder_sign", camera_shoulder_sign, false)
		if _player.has_method("set_camera_mode"):
			_player.call("set_camera_mode", camera_perspective, false, true)
	player_skin_changed.emit(get_equipped_player_skin())

	var cp_v: Variant = data.get("campaign", {})
	if _campaign_runner != null and cp_v is Dictionary:
		var cp: Dictionary = cp_v
		var saved_id := str(cp.get("campaign_id", ""))
		if saved_id != "" and saved_id == str(_campaign_runner.get("campaign_id")):
			_campaign_runner.set("current_mission_index", maxi(0, int(cp.get("current_mission_index", 0))))
			_campaign_runner.set("is_completed", bool(cp.get("is_completed", false)))
			if cp.get("objective_progress") is Dictionary:
				_campaign_runner.set("objective_progress", (cp["objective_progress"] as Dictionary).duplicate(true))
			if cp.get("alignment_flags") is Dictionary:
				_campaign_runner.set("alignment_flags", (cp["alignment_flags"] as Dictionary).duplicate(true))
			if _campaign_runner.has_method("get_hud_summary") and _campaign_runner.has_signal("mission_changed"):
				var hud: Dictionary = _campaign_runner.call("get_hud_summary")
				_campaign_runner.emit_signal("mission_changed", str(hud.get("title", "")), str(hud.get("objective", "")))


func discover_hub(hub_id: String) -> void:
	if hub_id.is_empty():
		return
	if not discovered_hubs.has(hub_id):
		discovered_hubs.append(hub_id)


func discover_landmark(landmark_id: String, bonus_credits: int = 75) -> bool:
	if landmark_id.is_empty() or discovered_landmarks.has(landmark_id):
		return false
	discovered_landmarks.append(landmark_id)
	mission_credits += maxi(0, bonus_credits)
	if _mission_manager != null and _mission_manager.get("credits") != null:
		_mission_manager.set("credits", int(_mission_manager.get("credits")) + maxi(0, bonus_credits))
	return true


func is_landmark_discovered(landmark_id: String) -> bool:
	return discovered_landmarks.has(landmark_id)


func discover_city(city_id: String, bonus_xp: int = 25) -> bool:
	var cid := city_id.strip_edges().to_lower()
	if cid.is_empty() or discovered_cities.has(cid):
		return false
	discovered_cities.append(cid)
	if bonus_xp > 0:
		add_xp(bonus_xp)
	return true


func is_city_discovered(city_id: String) -> bool:
	return discovered_cities.has(city_id.strip_edges().to_lower())


func unlock_legendary(weapon_id: String) -> void:
	if weapon_id.is_empty():
		return
	if not owned_legendaries.has(weapon_id):
		owned_legendaries.append(weapon_id)


func get_resource_count(resource_id: String) -> int:
	return maxi(0, int(state_resources.get(resource_id, 0)))


func add_resource(resource_id: String, amount: int) -> void:
	if amount <= 0:
		return
	state_resources[resource_id] = get_resource_count(resource_id) + amount


func spend_resource(resource_id: String, amount: int) -> bool:
	var cur := get_resource_count(resource_id)
	if cur < amount:
		return false
	state_resources[resource_id] = cur - amount
	return true


func get_hover_bike_tier(module_id: String) -> int:
	return clampi(int(hover_bike_upgrades.get(module_id, 0)), 0, 5)


func set_hover_bike_tier(module_id: String, tier: int) -> void:
	if hover_bike_upgrades.has(module_id):
		hover_bike_upgrades[module_id] = clampi(tier, 0, 5)


func has_played_cutscene(cutscene_id: String) -> bool:
	return played_cutscenes.has(cutscene_id.strip_edges())


func mark_cutscene_played(cutscene_id: String) -> void:
	var cid := cutscene_id.strip_edges()
	if cid.is_empty():
		return
	if not played_cutscenes.has(cid):
		played_cutscenes.append(cid)
		save_profile()


func is_state_100_complete(state_code: String) -> bool:
	return completed_100_states.has(state_code.to_upper().strip_edges())


func mark_state_100_complete(state_code: String) -> bool:
	var code := state_code.to_upper().strip_edges()
	if code.is_empty() or completed_100_states.has(code):
		return false
	completed_100_states.append(code)
	save_profile()
	return true


func _load_sandbox_flag_from_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		unlock_all_sidekicks_sandbox = bool(cfg.get_value("sandbox", "unlock_all_sidekicks", false))


func is_sandbox_unlock_all_enabled() -> bool:
	return unlock_all_sidekicks_sandbox


func set_sandbox_unlock_all_enabled(enabled: bool) -> void:
	unlock_all_sidekicks_sandbox = enabled


func is_sidekick_unlocked(sidekick_id: String) -> bool:
	var clean := sidekick_id.to_lower().strip_edges()
	if not SidekickCatalogScript.has_sidekick(clean):
		return false
	if SidekickCatalogScript.is_core(clean):
		return true
	if unlock_all_sidekicks_sandbox:
		return true
	return unlocked_sidekicks.has(clean)


func unlock_sidekick(sidekick_id: String) -> bool:
	var clean := sidekick_id.to_lower().strip_edges()
	if not SidekickCatalogScript.has_sidekick(clean):
		return false
	if unlocked_sidekicks.has(clean):
		return false
	unlocked_sidekicks.append(clean)
	return true


func get_unlocked_president_count() -> int:
	var count := 0
	for uid in unlocked_sidekicks:
		if SidekickCatalogScript.is_president(uid):
			count += 1
	return count


func unlock_president_for_landmark(landmark_id: String, state_id: String) -> Dictionary:
	var clean_lm := landmark_id.strip_edges()
	if clean_lm.is_empty():
		return {}
	if defended_landmark_ids.has(clean_lm):
		return {}
	defended_landmark_ids.append(clean_lm)
	var candidate := SidekickCatalogScript.find_next_president_for_state(state_id, unlocked_sidekicks)
	if candidate.is_empty():
		# All 45 Presidents unlocked — grant bonus reward cache
		var bonus_scrap := 150
		var bonus_xp := 500
		var bonus_credits := 500
		add_scrap_parts(bonus_scrap)
		add_credits(bonus_credits)
		add_xp(bonus_xp)
		save_profile()
		return {
			"bonus_cache": true,
			"landmark_id": clean_lm,
			"state_id": state_id.to_upper(),
			"scrap": bonus_scrap,
			"xp": bonus_xp,
			"credits": bonus_credits,
		}
	var pid := str(candidate.get("id", ""))
	if not pid.is_empty() and not unlocked_sidekicks.has(pid):
		unlocked_sidekicks.append(pid)
	save_profile()
	sidekick_unlocked.emit(candidate)
	return candidate


func _normalize_player_skin_id(skin_id: String) -> String:
	var clean := skin_id.strip_edges().to_lower()
	if clean.is_empty():
		return "default_chassis"
	if clean in STARTER_PLAYER_SKINS:
		return clean
	if SidekickCatalogScript.is_president(clean) and is_sidekick_unlocked(clean):
		return clean
	return "default_chassis"


func is_player_skin_unlocked(skin_id: String) -> bool:
	var clean := skin_id.strip_edges().to_lower()
	if clean.is_empty() or clean in STARTER_PLAYER_SKINS:
		return true
	return SidekickCatalogScript.is_president(clean) and is_sidekick_unlocked(clean)


func get_equipped_player_skin() -> String:
	return _normalize_player_skin_id(equipped_player_skin_id)


func set_equipped_player_skin(skin_id: String) -> void:
	var clean := skin_id.strip_edges().to_lower()
	if clean.is_empty():
		clean = "default_chassis"
	if not (clean in STARTER_PLAYER_SKINS) and not is_player_skin_unlocked(clean):
		return
	if equipped_player_skin_id == clean:
		player_skin_changed.emit(clean)
		return
	equipped_player_skin_id = clean
	player_skin_changed.emit(clean)


func set_selected_sidekick(sidekick_id: String) -> void:
	var clean := sidekick_id.to_lower().strip_edges()
	if SidekickCatalogScript.has_sidekick(clean) and is_sidekick_unlocked(clean):
		selected_sidekick = clean


func get_selected_sidekick() -> String:
	if not SidekickCatalogScript.has_sidekick(selected_sidekick) or not is_sidekick_unlocked(selected_sidekick):
		return "scrapjaw"
	return selected_sidekick


func unlock_shield_core(core_id: String) -> void:
	if core_id.is_empty():
		return
	if not owned_shield_cores.has(core_id):
		owned_shield_cores.append(core_id)


func equip_shield_core(core_id: String) -> void:
	if core_id.is_empty():
		equipped_shield_core = ""
		return
	unlock_shield_core(core_id)
	equipped_shield_core = core_id


func get_equipped_shield_core() -> String:
	return equipped_shield_core


func add_scrap_parts(amount: int) -> void:
	scrap_parts = maxi(0, scrap_parts + amount)


func spend_scrap_parts(amount: int) -> bool:
	if amount < 0 or scrap_parts < amount:
		return false
	scrap_parts -= amount
	return true


func add_salvage_parts(amount: int) -> void:
	salvage_parts = maxi(0, salvage_parts + amount)


func spend_salvage_parts(amount: int) -> bool:
	if amount < 0 or salvage_parts < amount:
		return false
	salvage_parts -= amount
	return true


func add_vehicle_voucher(amount: int = 1) -> void:
	if amount > 0:
		vehicle_vouchers += amount


func spend_vehicle_voucher(amount: int = 1) -> bool:
	if amount <= 0 or vehicle_vouchers < amount:
		return false
	vehicle_vouchers -= amount
	return true


func set_market_state(state: Dictionary) -> void:
	market_state = state.duplicate(true)


func get_market_state() -> Dictionary:
	return market_state.duplicate(true)


func mark_heist_completed(heist_id: String) -> void:
	var clean := heist_id.strip_edges()
	if not clean.is_empty() and not completed_heists.has(clean):
		completed_heists.append(clean)


func get_faction_standing(faction_id: String) -> int:
	var key := faction_id.to_lower().strip_edges()
	return clampi(int(faction_reputation.get(key, 0)), -100, 100)


func add_faction_reputation(faction_id: String, delta: int) -> int:
	var key := faction_id.to_lower().strip_edges()
	if not faction_reputation.has(key):
		return 0
	var next_val := clampi(int(faction_reputation[key]) + delta, -100, 100)
	faction_reputation[key] = next_val
	return next_val


func add_credits(amount: int) -> void:
	mission_credits = maxi(0, mission_credits + amount)


func is_radio_tower_claimed(tower_id: String) -> bool:
	var key := tower_id.strip_edges().to_lower()
	if key.is_empty():
		return false
	return claimed_radio_towers.has(key) or claimed_radio_towers.has(key + "_radio_tower")


func claim_radio_tower(tower_id: String) -> bool:
	var key := tower_id.strip_edges().to_lower()
	if key.is_empty() or claimed_radio_towers.has(key):
		return false
	claimed_radio_towers.append(key)
	if _bound:
		save_profile()
	return true


func get_radio_tower_reward_mult(hub_id: String = "") -> float:
	var key := current_hub_id if hub_id.is_empty() else hub_id
	return 1.10 if is_radio_tower_claimed(key) else 1.0


func get_radio_tower_heat_mult(hub_id: String = "") -> float:
	var key := current_hub_id if hub_id.is_empty() else hub_id
	return 0.85 if is_radio_tower_claimed(key) else 1.0


func add_xp(amount: int) -> void:
	if _skill_tree != null and _skill_tree.has_method("add_xp"):
		_skill_tree.call("add_xp", amount)


func upgrade_hover_bike_module(module_id: String, credit_cost: int, resource_id: String, resource_cost: int) -> bool:
	if not hover_bike_upgrades.has(module_id):
		return false
	var cur_tier := get_hover_bike_tier(module_id)
	if cur_tier >= 5:
		return false
	if mission_credits < credit_cost or get_resource_count(resource_id) < resource_cost:
		return false
	mission_credits -= credit_cost
	state_resources[resource_id] = get_resource_count(resource_id) - resource_cost
	hover_bike_upgrades[module_id] = cur_tier + 1
	return true


func record_gauntlet_result(wave: int, score: int) -> bool:
	var new_record := false
	if wave > gauntlet_best_wave:
		gauntlet_best_wave = wave
		new_record = true
	if score > gauntlet_high_score:
		gauntlet_high_score = score
		new_record = true
	save_profile()
	return new_record


func _on_sector_travel_requested(_map_id: String, _seed_value: int, _biome_id: String) -> void:
	if _bound:
		save_profile()


func _on_objective_event(event_type: String, _object_id: String, _tags: PackedStringArray, _actor: Node) -> void:
	if _bound and event_type == "mission_completed":
		save_profile()


func _on_skill_unlocked(_skill_id: String, _bonuses: Dictionary) -> void:
	if _bound:
		save_profile()
