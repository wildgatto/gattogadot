extends Node

## T13: Cross-World Save/Load Persistence.
## Serializes SkillTree progression, 4-slot procedural weapon loadout,
## and CampaignRunner progress / Alignment Drift flags to user://saves/profile.json.

const SAVE_DIR: String = "user://saves"
const SAVE_PATH: String = "user://saves/profile.json"
const SAVE_VERSION: int = 1

const WeaponDataScript = preload("res://core/combat/weapon_data.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")

signal sidekick_unlocked(sidekick_data: Dictionary)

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
var completed_mission_hubs: Array[String] = []
var completed_side_mission_hubs: Array[String] = []
var completed_side_mission_ids: Array[String] = []
var unlocked_act_perks: Array[String] = []
var mission_credits: int = 0
var owned_legendaries: Array[String] = []
var equipped_legendary_id: String = ""
var state_resources: Dictionary = {"alloy": 25, "flux": 20, "cryo_core": 10, "plasma_cell": 15}
var scrap_parts: int = 30
var crafted_weapon_mods: Dictionary = {}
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
var pending_start_mode: String = "normal" # "normal" | "tutorial" | "state_select"
var pending_starting_hub_id: String = ""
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


func _ready() -> void:
	_load_sandbox_flag_from_settings()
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
	load_profile()


func build_save_dict() -> Dictionary:
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"saved_at_unix": Time.get_unix_time_from_system(),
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
		"world": {"discovered_hubs": discovered_hubs.duplicate(), "discovered_landmarks": discovered_landmarks.duplicate()},
		"missions": {"completed_hubs": completed_mission_hubs.duplicate(), "completed_side_hubs": completed_side_mission_hubs.duplicate(), "completed_side_mission_ids": completed_side_mission_ids.duplicate(), "unlocked_act_perks": unlocked_act_perks.duplicate(), "credits": mission_credits},
		"legendaries": {"owned": owned_legendaries.duplicate(), "equipped": equipped_legendary_id},
		"resources": state_resources.duplicate(true),
		"scrap_parts": scrap_parts,
		"crafted_mods": crafted_weapon_mods.duplicate(true),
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
		},
		"endgame": {
			"federal_core_unlocked": federal_core_unlocked,
			"overmind_defeated": overmind_defeated,
			"chaos_tier": chaos_tier,
			"max_chaos_tier_unlocked": max_chaos_tier_unlocked,
		},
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
		if raw_slots is Array:
			var serialized_slots: Array = []
			for w in raw_slots:
				if w != null and w.has_method("to_dict"):
					serialized_slots.append(w.to_dict())
			data["loadout"] = {
				"active_slot": int(_player.get("active_slot")),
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


func save_profile(path: String = SAVE_PATH) -> bool:
	if not DirAccess.dir_exists_absolute(SAVE_DIR) and path.begins_with(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: failed to open %s for writing." % path)
		return false
	file.store_string(JSON.stringify(build_save_dict(), "\t"))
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
	var cm_v: Variant = data.get("crafted_mods", {})
	if cm_v is Dictionary:
		crafted_weapon_mods = (cm_v as Dictionary).duplicate(true)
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
	var eg_v: Variant = data.get("endgame", {})
	if eg_v is Dictionary:
		var eg: Dictionary = eg_v
		federal_core_unlocked = bool(eg.get("federal_core_unlocked", false))
		overmind_defeated = bool(eg.get("overmind_defeated", false))
		max_chaos_tier_unlocked = clampi(int(eg.get("max_chaos_tier_unlocked", 5 if overmind_defeated else 0)), 0, 5)
		chaos_tier = clampi(int(eg.get("chaos_tier", 0)), 0, max_chaos_tier_unlocked)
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


func add_credits(amount: int) -> void:
	mission_credits = maxi(0, mission_credits + amount)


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
