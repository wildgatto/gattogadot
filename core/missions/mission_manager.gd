extends Node
class_name MissionManager

## Manages state-hub Governor liberation operations and landmark side missions:
## - Main liberation missions run as cohesive 3-stage operations (Stage 1: Recon &
##   Disruption, Stage 2: Megacorp Outpost / Relay Holdout, Stage 3: Evil AI
##   Harvester Boss Showdown) while staying 100% compatible with missions.json.
## - Landmark side missions (side_missions.json) remain fast single-stage ops.

const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const MISSIONS_PATH: String = "res://packs/base_campaign/data/missions.json"
const SIDE_MISSIONS_PATH: String = "res://packs/base_campaign/data/side_missions.json"

const STAGE_2_WAVE_1_COUNT: int = 3
const STAGE_2_WAVE_2_COUNT: int = 2
const STAGE_2_TARGET_COUNT: int = STAGE_2_WAVE_1_COUNT + STAGE_2_WAVE_2_COUNT + 1 # 5 garrison + 1 override core
const STAGE_3_TARGET_COUNT: int = 1
const STAGE_BANNER_DURATION: float = 2.5
const STATE_FULL_CLEAR_BONUS_CREDITS: int = 1000

const VALID_MECHANICS: Array[String] = [
	"bridge_convoy_chase",
	"timed_sabotage",
	"king_of_the_hack",
	"aerial_swarm_defense",
	"vault_heist_escape",
	"elevated_relay_hunt",
	"shield_overload_chain",
	"escort_hack_drone",
	"hoverbike_gauntlet",
	"apex_hazard_duel",
]

const VALID_TWISTS: Array[String] = [
	"volcanic_vents",
	"storm_shock_chain",
	"blizzard_whiteout",
	"canyon_jump_pads",
	"prairie_tailwind",
	"emp_billboards",
]

const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const EvilAIHarvesterScript = preload("res://core/enemies/evil_ai_harvester.gd")
const OutpostOverrideCoreScript = preload("res://core/missions/outpost_override_core.gd")
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
const ConvoyHaulerScript = preload("res://core/narrative/convoy_hauler.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

signal mission_state_changed(hub_id: String, state: String, hud_text: String)
signal stage_advanced(hub_id: String, new_stage: int, stage_title: String, hud_text: String)
signal mission_completed(hub_id: String, mission_id: String, xp: int, credits: int)
signal act_liberated(act_id: String, perk_id: String, perk_name: String)
signal side_mission_state_changed(hub_id: String, state: String, hud_text: String)
signal side_mission_completed(hub_id: String, side_mission_id: String, xp: int, credits: int)
signal state_full_clear(hub_id: String, bonus_credits: int)
signal sidekick_unlocked(sidekick_data: Dictionary)
signal state_100_completed(hub_id: String, state_code: String, state_name: String, stats: Dictionary)
signal campaign_victory_50_states()

var governors_by_hub: Dictionary = {}
var missions_by_hub: Dictionary = {}
var side_missions_by_hub: Dictionary = {}
var side_missions_list_by_hub: Dictionary = {}
var side_missions_by_id: Dictionary = {}
var acts_by_id: Dictionary = {}
var active_hub_id: String = ""
var active_mission: Dictionary = {}
var current_stage: int = 1
var stage_title: String = ""
var current_progress: int = 0
var target_count: int = 0
var is_ready_to_turn_in: bool = false
var completed_hubs: Array[String] = []
var completed_side_hubs: Array[String] = []
var completed_side_mission_ids: Array[String] = []
var active_side_hub_id: String = ""
var active_side_mission: Dictionary = {}
var side_progress: int = 0
var side_target_count: int = 0
var side_ready_to_turn_in: bool = false
var unlocked_act_perks: Array[String] = []
var credits: int = 0

var _spawned_root: Node3D = null
var _active_world_parent: Node3D = null
var _active_zones: Dictionary = {}
var _operation_token: int = 0

# Stage 2 runtime state
var _stage2_wave: int = 0
var _stage2_wave_remaining: int = 0
var _stage2_garrison_cleared: bool = false
var _weakened_garrisons: Dictionary = {}
var _stage2_core: OutpostOverrideCoreScript = null
var _stage2_core_overridden: bool = false

# Stage 3 runtime state
var _stage3_boss: EvilAIHarvester = null
var _stage3_last_boss_pos: Vector3 = Vector3.ZERO
var _stage3_boss_defeated: bool = false


func _ready() -> void:
	load_data()


func load_data() -> void:
	governors_by_hub.clear()
	missions_by_hub.clear()
	acts_by_id.clear()
	if FileAccess.file_exists(GOVERNORS_PATH):
		var f := FileAccess.open(GOVERNORS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				var list: Variant = (parsed as Dictionary).get("governors", [])
				if list is Array:
					for g in (list as Array):
						if g is Dictionary:
							governors_by_hub[str((g as Dictionary).get("hub_id", ""))] = g
	if FileAccess.file_exists(MISSIONS_PATH):
		var f := FileAccess.open(MISSIONS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				var pd: Dictionary = parsed
				var act_list: Variant = pd.get("acts", [])
				if act_list is Array:
					for a in (act_list as Array):
						if a is Dictionary:
							acts_by_id[str((a as Dictionary).get("id", ""))] = a
				var list: Variant = pd.get("missions", [])
				if list is Array:
					for m in (list as Array):
						if m is Dictionary:
							missions_by_hub[str((m as Dictionary).get("hub_id", ""))] = m
	side_missions_by_hub.clear()
	side_missions_list_by_hub.clear()
	side_missions_by_id.clear()
	if FileAccess.file_exists(SIDE_MISSIONS_PATH):
		var sf := FileAccess.open(SIDE_MISSIONS_PATH, FileAccess.READ)
		if sf != null:
			var sparsed: Variant = JSON.parse_string(sf.get_as_text())
			if sparsed is Dictionary:
				var slist: Variant = (sparsed as Dictionary).get("side_missions", [])
				if slist is Array:
					for sm in (slist as Array):
						if sm is Dictionary:
							var smd := sm as Dictionary
							var shid := str(smd.get("hub_id", ""))
							var smid := str(smd.get("id", ""))
							if not side_missions_by_hub.has(shid):
								side_missions_by_hub[shid] = smd
							if not side_missions_list_by_hub.has(shid):
								side_missions_list_by_hub[shid] = []
							(side_missions_list_by_hub[shid] as Array).append(smd)
							if not smid.is_empty():
								side_missions_by_id[smid] = smd


func get_acts() -> Array:
	if acts_by_id.is_empty():
		load_data()
	var keys := acts_by_id.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append((acts_by_id[k] as Dictionary).duplicate(true))
	return out


func get_act_progress(act_id: String) -> Dictionary:
	if acts_by_id.is_empty():
		load_data()
	var act: Dictionary = acts_by_id.get(act_id, {})
	if act.is_empty():
		return {"liberated": 0, "total": 0, "completed": false}
	var states: Array = act.get("states", [])
	var lib := 0
	for sc in states:
		var code := str(sc)
		for hid in completed_hubs:
			var m: Dictionary = missions_by_hub.get(hid, {})
			if str(m.get("state_code", "")) == code:
				lib += 1
				break
	return {"liberated": lib, "total": states.size(), "completed": states.size() > 0 and lib >= states.size()}


func _check_act_unlock(hub_id: String) -> void:
	var m: Dictionary = missions_by_hub.get(hub_id, {})
	var act_id := str(m.get("act_id", ""))
	if act_id.is_empty() or not acts_by_id.has(act_id):
		return
	var prog := get_act_progress(act_id)
	if bool(prog.get("completed", false)):
		var act: Dictionary = acts_by_id[act_id]
		var perk_id := str(act.get("perk_id", ""))
		if not perk_id.is_empty() and not unlocked_act_perks.has(perk_id):
			unlocked_act_perks.append(perk_id)
			act_liberated.emit(act_id, perk_id, str(act.get("perk_name", perk_id)))


func get_governor(hub_id: String) -> Dictionary:
	if governors_by_hub.is_empty():
		load_data()
	return (governors_by_hub.get(hub_id, {}) as Dictionary).duplicate(true)


func get_mission(hub_id: String) -> Dictionary:
	if missions_by_hub.is_empty():
		load_data()
	return (missions_by_hub.get(hub_id, {}) as Dictionary).duplicate(true)


func get_hub_mission_state(hub_id: String) -> String:
	if completed_hubs.has(hub_id):
		return "completed"
	if active_hub_id == hub_id:
		return "ready_to_turn_in" if is_ready_to_turn_in else "in_progress"
	return "available"


func is_hub_liberated(hub_id: String) -> bool:
	return completed_hubs.has(hub_id)


func accept_mission(hub_id: String, world_parent: Node3D = null, zones: Dictionary = {}) -> bool:
	var m := get_mission(hub_id)
	if m.is_empty() or completed_hubs.has(hub_id):
		return false
	clear_spawned_objectives()
	_operation_token += 1
	active_hub_id = hub_id
	active_mission = m
	_active_world_parent = world_parent
	_active_zones = zones.duplicate(true)
	current_stage = 1
	stage_title = str(m.get("title", "RECON & DISRUPTION")).to_upper()
	current_progress = 0
	target_count = maxi(1, int(m.get("target_count", 1)))
	is_ready_to_turn_in = false
	_reset_stage_runtime_flags()

	if _active_world_parent != null and is_instance_valid(_active_world_parent):
		_spawn_stage1_objectives(_active_world_parent, m, _active_zones, _operation_token)

	mission_state_changed.emit(hub_id, "in_progress", get_hud_objective_text())
	return true


func advance_progress(amount: int = 1) -> void:
	if active_hub_id.is_empty() or is_ready_to_turn_in:
		return
	current_progress = mini(current_progress + maxi(0, amount), target_count)
	if current_progress >= target_count:
		if _active_world_parent == null:
			is_ready_to_turn_in = true
			mission_state_changed.emit(active_hub_id, "ready_to_turn_in", get_hud_objective_text())
		elif current_stage == 1:
			_award_mid_mission_pulse(1)
			_transition_to_stage(2)
		elif current_stage == 2:
			_award_mid_mission_pulse(2)
			_transition_to_stage(3)
		else:
			_complete_stage3_ready_to_turn_in()
	else:
		mission_state_changed.emit(active_hub_id, "in_progress", get_hud_objective_text())


func _transition_to_stage(next_stage: int) -> void:
	var prev_stage := current_stage
	clear_spawned_objectives()
	_operation_token += 1
	current_stage = clampi(next_stage, 1, 3)
	current_progress = 0
	is_ready_to_turn_in = false
	_reset_stage_runtime_flags()

	var banner_done := "STAGE %d/3 COMPLETE" % prev_stage
	var banner_next := ""
	if current_stage == 2:
		stage_title = "BREACH OUTPOST"
		target_count = STAGE_2_TARGET_COUNT
		var corp := _get_corp_short_name(active_mission)
		banner_next = "NEXT: BREACH OUTPOST — Clear %s Garrison & Override Core" % corp
		if _active_world_parent != null and is_instance_valid(_active_world_parent):
			_spawn_stage2_outpost(_active_world_parent, active_mission, _active_zones, _operation_token)
	elif current_stage == 3:
		stage_title = "BOSS SHOWDOWN"
		target_count = STAGE_3_TARGET_COUNT
		var climax_tier := clampi(int(active_mission.get("climax_tier", 7)), 1, 8)
		banner_next = "NEXT: BOSS SHOWDOWN — Defeat Tier %d Evil AI Harvester" % climax_tier
		if _active_world_parent != null and is_instance_valid(_active_world_parent):
			_spawn_stage3_boss(_active_world_parent, active_mission, _active_zones, _operation_token)

	var hud_text := get_hud_objective_text()
	_show_stage_transition_banner(banner_done, banner_next)
	stage_advanced.emit(active_hub_id, current_stage, stage_title, hud_text)
	mission_state_changed.emit(active_hub_id, "in_progress", hud_text)


func _complete_stage3_ready_to_turn_in() -> void:
	is_ready_to_turn_in = true
	clear_spawned_objectives()
	_restore_music_after_boss()
	if _stage3_boss != null and is_instance_valid(_stage3_boss) and _stage3_boss.is_inside_tree():
		_stage3_last_boss_pos = _stage3_boss.global_position
	if not _stage3_boss_defeated and _active_world_parent != null and is_instance_valid(_active_world_parent):
		_drop_boss_guaranteed_loot(_active_world_parent, _stage3_last_boss_pos)
	_stage3_boss_defeated = true
	_hide_boss_bar_if_present()
	var gov := get_governor(active_hub_id)
	var gov_name := str(gov.get("name", "GOVERNOR"))
	_show_stage_transition_banner("HARVESTER ELIMINATED", "Return to %s to Liberate %s" % [gov_name, str(active_mission.get("state", active_hub_id))])
	mission_state_changed.emit(active_hub_id, "ready_to_turn_in", get_hud_objective_text())


func apply_garrison_intel_weakening(hub_id: String) -> bool:
	var key := hub_id.strip_edges()
	if key.is_empty():
		return false
	_weakened_garrisons[key] = true
	return true


func is_garrison_weakened(hub_id: String) -> bool:
	return bool(_weakened_garrisons.get(hub_id.strip_edges(), false))


func turn_in_mission(hub_id: String, skill_tree: Node = null, loot_parent: Node3D = null, drop_pos: Vector3 = Vector3.ZERO) -> bool:
	if active_hub_id != hub_id or not is_ready_to_turn_in:
		return false
	var xp := int(active_mission.get("reward_xp", 250))
	var creds := int(active_mission.get("reward_credits", 400))
	var rarity := int(active_mission.get("reward_rarity", 3))
	var mid := str(active_mission.get("id", ""))
	credits += creds
	if not completed_hubs.has(hub_id):
		completed_hubs.append(hub_id)
	_check_act_unlock(hub_id)

	if skill_tree != null:
		if skill_tree.has_method("add_xp"):
			skill_tree.call("add_xp", xp)
		if skill_tree.has_method("award_state_liberation_point"):
			skill_tree.call("award_state_liberation_point", hub_id)
		elif skill_tree.get("skill_points") != null:
			skill_tree.set("skill_points", int(skill_tree.get("skill_points")) + 1)

	if loot_parent != null and LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			w.rarity = clampi(rarity, 0, 4) as ProceduralWeaponData.Rarity
			pickup.weapon = w
			pickup.position = drop_pos + Vector3(1.6, 0.2, 0.6)
			loot_parent.add_child(pickup)

	_play_victory_audio()
	clear_spawned_objectives()
	_active_world_parent = null
	_active_zones.clear()
	active_hub_id = ""
	active_mission = {}
	current_stage = 1
	stage_title = ""
	current_progress = 0
	target_count = 0
	is_ready_to_turn_in = false
	_reset_stage_runtime_flags()

	mission_completed.emit(hub_id, mid, xp, creds)
	mission_state_changed.emit(hub_id, "completed", "STATE LIBERATED ✓")
	_check_and_emit_state_100(hub_id)
	FactionReputationScript.grant(get_tree(), "rebels", 20, "State Liberated")
	if is_inside_tree():
		var save_mgr := get_node_or_null("/root/SaveManager")
		if save_mgr != null and save_mgr.has_method("save_profile"):
			save_mgr.call("save_profile")
	return true


func get_hud_objective_text() -> String:
	if active_hub_id.is_empty():
		return ""
	if is_ready_to_turn_in:
		var gov := get_governor(active_hub_id)
		return "RETURN TO %s" % str(gov.get("name", "GOVERNOR")).to_upper()
	match current_stage:
		1:
			var title := str(active_mission.get("title", "MISSION")).to_upper()
			var desc := _get_stage1_objective_desc(active_mission)
			return "[STAGE 1/3] %s — %s (%d/%d)" % [title, desc, current_progress, target_count]
		2:
			var corp := _get_corp_short_name(active_mission)
			var task := "Override %s Core" % corp if _stage2_garrison_cleared else "Clear %s Garrison" % corp
			return "[STAGE 2/3] %s — %s (%d/%d)" % [stage_title, task, current_progress, target_count]
		3:
			var climax_tier := clampi(int(active_mission.get("climax_tier", 7)), 1, 8)
			return "[STAGE 3/3] %s — Defeat Tier %d Harvester" % [stage_title, climax_tier]
		_:
			var fallback_title := str(active_mission.get("title", "MISSION")).to_upper()
			return "%s (%d/%d)" % [fallback_title, current_progress, target_count]


func clear_spawned_objectives() -> void:
	_operation_token += 1
	if _spawned_root != null and is_instance_valid(_spawned_root):
		_spawned_root.queue_free()
	_spawned_root = null
	_stage2_core = null
	_stage3_boss = null


func restart_current_state_mission(hub_id: String, world_parent: Node3D, zones: Dictionary) -> Dictionary:
	clear_spawned_objectives()
	_restore_music_after_boss()
	_hide_boss_bar_if_present()

	var main_active := (not hub_id.is_empty() and active_hub_id == hub_id and not active_mission.is_empty())
	var side_active := (not hub_id.is_empty() and active_side_hub_id == hub_id and not active_side_mission.is_empty())

	if main_active or side_active:
		if main_active:
			completed_hubs.erase(hub_id)
			var m := get_mission(hub_id)
			if not m.is_empty():
				_operation_token += 1
				active_hub_id = hub_id
				active_mission = m
				_active_world_parent = world_parent
				_active_zones = zones.duplicate(true)
				current_stage = 1
				stage_title = str(m.get("title", "RECON & DISRUPTION")).to_upper()
				current_progress = 0
				target_count = maxi(1, int(m.get("target_count", 1)))
				is_ready_to_turn_in = false
				_reset_stage_runtime_flags()
				if _active_world_parent != null and is_instance_valid(_active_world_parent):
					_spawn_stage1_objectives(_active_world_parent, m, _active_zones, _operation_token)
				mission_state_changed.emit(hub_id, "in_progress", get_hud_objective_text())
		if side_active:
			side_progress = 0
			side_target_count = maxi(1, int(active_side_mission.get("target_count", 1)))
			side_ready_to_turn_in = false
			side_mission_state_changed.emit(hub_id, "in_progress", get_hud_side_objective_text())
		return {
			"ok": true,
			"mode": "restarted",
			"hub_id": hub_id,
			"message": "State mission restarted",
		}

	var had_completed := false
	if not hub_id.is_empty():
		if completed_hubs.has(hub_id):
			completed_hubs.erase(hub_id)
			had_completed = true
		if completed_side_hubs.has(hub_id):
			completed_side_hubs.erase(hub_id)
			had_completed = true
		var state_side_list := get_state_side_missions(hub_id)
		for entry in state_side_list:
			if entry is Dictionary:
				var smid := str((entry as Dictionary).get("id", ""))
				if not smid.is_empty() and completed_side_mission_ids.has(smid):
					completed_side_mission_ids.erase(smid)
					had_completed = true
	if had_completed:
		mission_state_changed.emit(hub_id, "available", "")
		side_mission_state_changed.emit(hub_id, "available", "")
		return {
			"ok": true,
			"mode": "unlocked",
			"hub_id": hub_id,
			"message": "State unlocked for replay",
		}

	mission_state_changed.emit(hub_id, "available", "")
	return {
		"ok": false,
		"mode": "unlocked",
		"hub_id": hub_id,
		"message": "State unlocked for replay",
	}


func reset_all_missions() -> void:
	clear_spawned_objectives()
	_restore_music_after_boss()
	_hide_boss_bar_if_present()
	_active_world_parent = null
	_active_zones.clear()
	active_hub_id = ""
	active_mission = {}
	current_stage = 1
	stage_title = ""
	current_progress = 0
	target_count = 0
	is_ready_to_turn_in = false
	active_side_hub_id = ""
	active_side_mission = {}
	side_progress = 0
	side_target_count = 0
	side_ready_to_turn_in = false
	completed_hubs.clear()
	completed_side_hubs.clear()
	completed_side_mission_ids.clear()
	unlocked_act_perks.clear()
	_reset_stage_runtime_flags()
	mission_state_changed.emit("", "available", "")
	side_mission_state_changed.emit("", "available", "")


func _reset_stage_runtime_flags() -> void:
	_stage2_wave = 0
	_stage2_wave_remaining = 0
	_stage2_garrison_cleared = false
	_stage2_core = null
	_stage2_core_overridden = false
	_stage3_boss = null
	_stage3_boss_defeated = false


func to_save_dict() -> Dictionary:
	return {
		"completed_hubs": completed_hubs.duplicate(),
		"completed_side_hubs": completed_side_hubs.duplicate(),
		"completed_side_mission_ids": completed_side_mission_ids.duplicate(),
		"unlocked_act_perks": unlocked_act_perks.duplicate(),
		"credits": credits,
	}


func from_save_dict(data: Dictionary) -> void:
	var ch: Variant = data.get("completed_hubs", [])
	if ch is Array:
		completed_hubs.clear()
		for entry in (ch as Array):
			var sid := str(entry)
			if not sid.is_empty() and not completed_hubs.has(sid):
				completed_hubs.append(sid)
	var csh: Variant = data.get("completed_side_hubs", [])
	if csh is Array:
		completed_side_hubs.clear()
		for entry in (csh as Array):
			var ssid := str(entry)
			if not ssid.is_empty() and not completed_side_hubs.has(ssid):
				completed_side_hubs.append(ssid)
	var csmids: Variant = data.get("completed_side_mission_ids", [])
	if csmids is Array:
		completed_side_mission_ids.clear()
		for entry in (csmids as Array):
			var mid := str(entry)
			if not mid.is_empty() and not completed_side_mission_ids.has(mid):
				completed_side_mission_ids.append(mid)
	var ap: Variant = data.get("unlocked_act_perks", [])
	if ap is Array:
		unlocked_act_perks.clear()
		for entry in (ap as Array):
			var pid := str(entry)
			if not pid.is_empty() and not unlocked_act_perks.has(pid):
				unlocked_act_perks.append(pid)
	credits = maxi(0, int(data.get("credits", credits)))


func get_side_mission(hub_id: String) -> Dictionary:
	if side_missions_by_hub.is_empty():
		load_data()
	var rid := USWorldMap.resolve_hub_id(hub_id)
	if side_missions_by_hub.has(rid):
		return (side_missions_by_hub[rid] as Dictionary).duplicate(true)
	return (side_missions_by_hub.get(hub_id, {}) as Dictionary).duplicate(true)


func is_side_mission_completed(hub_id: String) -> bool:
	if completed_side_hubs.has(hub_id):
		return true
	var sm := get_side_mission(hub_id)
	var smid := str(sm.get("id", ""))
	return not smid.is_empty() and completed_side_mission_ids.has(smid)


func get_side_mission_state(hub_id: String) -> String:
	if completed_side_hubs.has(hub_id):
		return "completed"
	if active_side_hub_id == hub_id:
		return "ready_to_turn_in" if side_ready_to_turn_in else "in_progress"
	return "available"


func accept_side_mission(hub_id: String) -> bool:
	var sm := get_side_mission(hub_id)
	if sm.is_empty() or completed_side_hubs.has(hub_id):
		return false
	active_side_hub_id = hub_id
	active_side_mission = sm
	side_progress = 0
	side_target_count = maxi(1, int(sm.get("target_count", 1)))
	side_ready_to_turn_in = false
	side_mission_state_changed.emit(hub_id, "in_progress", get_hud_side_objective_text())
	return true


func advance_side_progress(amount: int = 1) -> void:
	if active_side_hub_id.is_empty() or side_ready_to_turn_in:
		return
	side_progress = mini(side_progress + amount, side_target_count)
	if side_progress >= side_target_count:
		side_ready_to_turn_in = true
		side_mission_state_changed.emit(active_side_hub_id, "ready_to_turn_in", get_hud_side_objective_text())
	else:
		side_mission_state_changed.emit(active_side_hub_id, "in_progress", get_hud_side_objective_text())


func get_state_side_missions(hub_id: String) -> Array:
	if side_missions_list_by_hub.is_empty():
		load_data()
	var rid := USWorldMap.resolve_hub_id(hub_id)
	var raw: Array = side_missions_list_by_hub.get(rid, side_missions_list_by_hub.get(hub_id, []))
	var out: Array = []
	for entry in raw:
		if entry is Dictionary:
			out.append((entry as Dictionary).duplicate(true))
	return out


func is_side_mission_id_completed(mission_id: String) -> bool:
	return completed_side_mission_ids.has(mission_id)


func get_state_landmark_progress(hub_id: String) -> Dictionary:
	var list := get_state_side_missions(hub_id)
	var saved := 0
	for entry in list:
		if completed_side_mission_ids.has(str((entry as Dictionary).get("id", ""))):
			saved += 1
	return {
		"saved": saved,
		"total": list.size(),
		"full_clear": list.size() > 0 and saved >= list.size(),
	}


func accept_side_mission_by_id(mission_id: String) -> bool:
	if side_missions_by_id.is_empty():
		load_data()
	var sm: Dictionary = side_missions_by_id.get(mission_id, {})
	if sm.is_empty() or completed_side_mission_ids.has(mission_id):
		return false
	active_side_hub_id = str(sm.get("hub_id", ""))
	active_side_mission = sm.duplicate(true)
	side_progress = 0
	side_target_count = maxi(1, int(sm.get("target_count", 1)))
	side_ready_to_turn_in = false
	side_mission_state_changed.emit(active_side_hub_id, "in_progress", get_hud_side_objective_text())
	return true


func cycle_active_side_mission(hub_id: String) -> String:
	var list := get_state_side_missions(hub_id)
	var remaining: Array[String] = []
	for entry in list:
		var mid := str((entry as Dictionary).get("id", ""))
		if not mid.is_empty() and not completed_side_mission_ids.has(mid):
			remaining.append(mid)
	if remaining.is_empty():
		return ""
	var cur_id := str(active_side_mission.get("id", ""))
	var idx := remaining.find(cur_id)
	var next_id := remaining[(idx + 1) % remaining.size()]
	accept_side_mission_by_id(next_id)
	return next_id


func complete_side_mission_by_id(mission_id: String, skill_tree: Node = null, loot_parent: Node3D = null, drop_pos: Vector3 = Vector3.ZERO) -> bool:
	if side_missions_by_id.is_empty():
		load_data()
	var sm: Dictionary = side_missions_by_id.get(mission_id, {})
	if sm.is_empty():
		return false
	var hub_id := str(sm.get("hub_id", ""))
	var was_already_done := completed_side_mission_ids.has(mission_id)
	if not was_already_done:
		completed_side_mission_ids.append(mission_id)
	var xp := int(sm.get("reward_xp", 200))
	var creds := int(sm.get("reward_credits", 300))
	var rarity := int(sm.get("reward_rarity", 2))
	credits += creds
	if skill_tree != null and skill_tree.has_method("add_xp"):
		skill_tree.call("add_xp", xp)
	if loot_parent != null and LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			w.rarity = clampi(rarity, 0, 4) as ProceduralWeaponData.Rarity
			pickup.weapon = w
			pickup.position = drop_pos + Vector3(-1.4, 0.2, 0.6)
			loot_parent.add_child(pickup)

	var prog := get_state_landmark_progress(hub_id)
	if bool(prog.get("full_clear", false)):
		if not completed_side_hubs.has(hub_id):
			completed_side_hubs.append(hub_id)
		if not was_already_done:
			credits += STATE_FULL_CLEAR_BONUS_CREDITS
			if loot_parent != null and LootPickupScene != null:
				var leg_pickup := LootPickupScene.instantiate() as CoreLootPickup
				if leg_pickup != null:
					var lw := ProceduralWeaponGenerator.generate()
					lw.rarity = ProceduralWeaponData.Rarity.LEGENDARY
					leg_pickup.weapon = lw
					leg_pickup.position = drop_pos + Vector3(1.8, 0.2, 0.8)
					loot_parent.add_child(leg_pickup)
			state_full_clear.emit(hub_id, STATE_FULL_CLEAR_BONUS_CREDITS)

	if str(active_side_mission.get("id", "")) == mission_id:
		active_side_hub_id = ""
		active_side_mission = {}
		side_progress = 0
		side_target_count = 0
		side_ready_to_turn_in = false
	side_mission_completed.emit(hub_id, mission_id, xp, creds)
	side_mission_state_changed.emit(hub_id, "completed", "LANDMARK SAVED (%d/%d) ★" % [int(prog.get("saved", 0)), int(prog.get("total", 0))])
	var unlocked_pres := _handle_landmark_defense_unlock(sm, mission_id, was_already_done)
	_check_and_emit_state_100(hub_id, unlocked_pres)
	if is_inside_tree():
		for prop in get_tree().get_nodes_in_group("scheme_props"):
			if prop is Node3D and str(prop.get_meta("mission_id", "")) == mission_id:
				StateMapBuilder.destroy_scheme_prop(prop as Node3D)
		var save_mgr := get_node_or_null("/root/SaveManager")
		if save_mgr != null and save_mgr.has_method("save_profile"):
			save_mgr.call("save_profile")
	return true


func _handle_landmark_defense_unlock(sm: Dictionary, fallback_id: String, was_already_done: bool) -> Dictionary:
	if was_already_done or not is_inside_tree():
		return {}
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr == null or not save_mgr.has_method("unlock_president_for_landmark"):
		return {}
	var landmark_id := str(sm.get("landmark_id", fallback_id)).strip_edges()
	var state_code := str(sm.get("state_code", "")).strip_edges().to_upper()
	if landmark_id.is_empty():
		landmark_id = fallback_id
	var result: Dictionary = save_mgr.call("unlock_president_for_landmark", landmark_id, state_code)
	if result.is_empty():
		return {}
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if bool(result.get("bonus_cache", false)):
		var msg := "LANDMARK DEFENDED! All 45 Presidents unlocked — Bonus Cache: +%d Scrap, +%d XP, +%d Credits" % [
			int(result.get("scrap", 150)),
			int(result.get("xp", 500)),
			int(result.get("credits", 500)),
		]
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", msg, 5.5)
		return {}
	sidekick_unlocked.emit(result)
	if hud != null and hud.has_method("show_sidekick_unlock_banner"):
		hud.call("show_sidekick_unlock_banner", result)
	elif hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "UNLOCKED %s %s — %s" % [str(result.get("number_label", "")), str(result.get("name", "")), str(result.get("perk_name", ""))], 6.0)
	return result


func _check_and_emit_state_100(hub_id: String, unlocked_pres: Dictionary = {}) -> void:
	if hub_id.is_empty():
		return
	var main_done := completed_hubs.has(hub_id)
	var prog := get_state_landmark_progress(hub_id)
	var all_lm_done := bool(prog.get("full_clear", false))
	if not (main_done and all_lm_done):
		return
	var m: Dictionary = missions_by_hub.get(hub_id, {})
	var state_code := str(m.get("state_code", "")).to_upper()
	var state_name := str(m.get("state", hub_id))
	if state_code.is_empty():
		return
	var save_mgr := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and save_mgr.has_method("mark_state_100_complete"):
		if not bool(save_mgr.call("mark_state_100_complete", state_code)):
			return
	var pres_label := ""
	if not unlocked_pres.is_empty():
		pres_label = "%s %s" % [str(unlocked_pres.get("number_label", "")), str(unlocked_pres.get("name", ""))]
	var stats := {
		"landmarks_saved": int(prog.get("saved", 3)),
		"landmarks_total": int(prog.get("total", 3)),
		"governor_defeated": true,
		"president_label": pres_label.strip_edges(),
	}
	state_100_completed.emit(hub_id, state_code, state_name, stats)
	if save_mgr != null and save_mgr.get("completed_100_states") is Array:
		if (save_mgr.get("completed_100_states") as Array).size() >= 50:
			campaign_victory_50_states.emit()


func complete_side_mission(hub_id: String, skill_tree: Node = null, loot_parent: Node3D = null, drop_pos: Vector3 = Vector3.ZERO) -> bool:
	var sm := active_side_mission if active_side_hub_id == hub_id else get_side_mission(hub_id)
	if sm.is_empty():
		return false
	var smid := str(sm.get("id", ""))
	if not smid.is_empty():
		return complete_side_mission_by_id(smid, skill_tree, loot_parent, drop_pos)
	var xp := int(sm.get("reward_xp", 200))
	var creds := int(sm.get("reward_credits", 300))
	var rarity := int(sm.get("reward_rarity", 2))
	credits += creds
	if not completed_side_hubs.has(hub_id):
		completed_side_hubs.append(hub_id)
	if skill_tree != null and skill_tree.has_method("add_xp"):
		skill_tree.call("add_xp", xp)
	if loot_parent != null and LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			w.rarity = clampi(rarity, 0, 4) as ProceduralWeaponData.Rarity
			pickup.weapon = w
			pickup.position = drop_pos + Vector3(-1.4, 0.2, 0.6)
			loot_parent.add_child(pickup)
	active_side_hub_id = ""
	active_side_mission = {}
	side_progress = 0
	side_target_count = 0
	side_ready_to_turn_in = false
	side_mission_completed.emit(hub_id, smid, xp, creds)
	side_mission_state_changed.emit(hub_id, "completed", "LANDMARK SIDE MISSION COMPLETE ★")
	_handle_landmark_defense_unlock(sm, hub_id, false)
	if is_inside_tree():
		for prop in get_tree().get_nodes_in_group("scheme_props"):
			if prop is Node3D and str(prop.get_meta("hub_id", "")) == hub_id:
				StateMapBuilder.destroy_scheme_prop(prop as Node3D)
		var save_mgr := get_node_or_null("/root/SaveManager")
		if save_mgr != null and save_mgr.has_method("save_profile"):
			save_mgr.call("save_profile")
	return true


func get_hud_side_objective_text() -> String:
	if active_side_hub_id.is_empty():
		return ""
	var title := str(active_side_mission.get("title", "SIDE MISSION")).to_upper()
	if side_ready_to_turn_in:
		return "★ %s [READY]" % title
	return "★ %s (%d/%d)" % [title, side_progress, side_target_count]


func _ensure_spawned_root(world_parent: Node3D, label: String) -> void:
	_spawned_root = Node3D.new()
	_spawned_root.name = "MissionObjectives_%s_%s" % [active_hub_id, label]
	world_parent.add_child(_spawned_root)


func _spawn_stage1_objectives(world_parent: Node3D, mission: Dictionary, zones: Dictionary, token: int) -> void:
	_ensure_spawned_root(world_parent, "Stage1")
	var otype := str(mission.get("mechanic", mission.get("objective_type", "clear_outpost")))
	var corp := _get_corp_short_name(mission)
	var tactic := _get_corp_tactic(corp)
	var accent := _get_corp_accent(corp)

	match otype:
		"bridge_convoy_chase", "intercept_convoy":
			var start_p: Vector3 = zones.get("convoy_start", Vector3(-30.0, 0.5, -24.0))
			var end_p: Vector3 = zones.get("convoy_end", Vector3(30.0, 0.5, -24.0))
			var convoy := ConvoyHaulerScript.new()
			convoy.name = "MissionConvoy"
			convoy.add_to_group("convoy_haulers")
			convoy.add_to_group("objectives")
			convoy.waypoints = [start_p, end_p]
			convoy.move_speed = 4.2
			_spawned_root.add_child(convoy)
			_add_waypoint_beacon(start_p, Color(1.0, 0.72, 0.12))
			convoy.tree_exited.connect(func() -> void:
				if is_inside_tree() and _operation_token == token and current_stage == 1:
					advance_progress(1)
			)
			# Spawn escort convoy relay nodes so target_count > 1 is always completable.
			for i in range(1, target_count):
				var t := float(i) / float(maxi(1, target_count))
				var node_pos := start_p.lerp(end_p, t) + Vector3(0.0, 0.0, -4.5 if i % 2 == 1 else 4.5)
				_spawn_relay_tower(node_pos, i, token, 1)
		"timed_sabotage", "elevated_relay_hunt", "shield_overload_chain", "destroy_relays":
			var positions: Array = zones.get("relays", [Vector3(-18.0, 0.0, -22.0), Vector3(0.0, 0.0, -34.0), Vector3(18.0, 0.0, -22.0)])
			var elev := 5.5 if otype == "elevated_relay_hunt" else 0.0
			for i in range(target_count):
				var base_pos: Vector3 = positions[i % positions.size()] if not positions.is_empty() else Vector3(float(i - 1) * 16.0, 0.0, -26.0)
				_spawn_relay_tower(base_pos + Vector3(0.0, elev, 0.0), i, token, 1)
		"king_of_the_hack", "vault_heist_escape", "escort_hack_drone", "hoverbike_gauntlet":
			var center: Vector3 = zones.get("outpost", Vector3(0.0, 0.0, -28.0))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 7.5, 0.0, -float(i % 2) * 7.5)
				_add_waypoint_beacon(center + offset, Color(0.20, 0.95, 1.0))
				_spawn_stage_enemy(center + offset, otype == "escort_hack_drone", "Stage1Unit_%d" % i, tactic, accent, token, 1, 1.0)
		"aerial_swarm_defense":
			var center: Vector3 = zones.get("outpost", Vector3(0.0, 0.0, -28.0))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 5.0, 2.5, float(i % 2) * -5.0)
				_spawn_stage_enemy(center + offset, true, "Stage1Drone_%d" % i, tactic, accent, token, 1, 1.0)
		"apex_hazard_duel", "defeat_boss":
			var arena: Vector3 = zones.get("boss_arena", Vector3(0.0, 0.0, -32.0))
			_add_waypoint_beacon(arena, accent)
			_spawn_stage_enemy(arena, false, "Stage1Vanguard", tactic, accent, token, 1, 1.65)
		"clear_outpost", _:
			var center: Vector3 = zones.get("outpost", Vector3(0.0, 0.0, -28.0))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 4.5, 0.2, float(i % 2) * -4.0)
				_spawn_stage_enemy(center + offset, i == 0, "Stage1Trooper_%d" % i, tactic, accent, token, 1, 1.0)


func _spawn_stage2_outpost(world_parent: Node3D, mission: Dictionary, zones: Dictionary, token: int) -> void:
	_ensure_spawned_root(world_parent, "Stage2Outpost")
	var outpost_pos: Vector3 = zones.get("outpost", Vector3(0.0, 0.0, -28.0))
	var corp := _get_corp_short_name(mission)
	var accent := _get_corp_accent(corp)

	# Build fortified Megacorp Override Core
	var core: StaticBody3D = OutpostOverrideCoreScript.new()
	core.name = "OutpostOverrideCore_%s" % corp
	core.set("corp_name", corp)
	core.set("accent_color", accent)
	core.position = outpost_pos
	_spawned_root.add_child(core)
	_stage2_core = core
	_add_waypoint_beacon(outpost_pos, accent)
	core.connect("core_overridden", func(_c: Node) -> void:
		if not is_inside_tree() or _operation_token != token or current_stage != 2:
			return
		if not _stage2_core_overridden:
			_stage2_core_overridden = true
			advance_progress(1)
	)

	# Spawn defensive barricade ring around the outpost core
	for i in range(4):
		var ang := float(i) * (TAU / 4.0) + PI * 0.25
		var bar := MeshInstance3D.new()
		bar.name = "OutpostCover_%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(3.6, 1.25, 0.65)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.18, 0.22, 0.28)
		bmat.metallic = 0.5
		bmat.roughness = 0.55
		box.material = bmat
		bar.mesh = box
		bar.position = outpost_pos + Vector3(cos(ang) * 7.2, 0.62, sin(ang) * 7.2)
		bar.rotation.y = -ang + PI * 0.5
		_spawned_root.add_child(bar)

	# Launch Wave 1 of the 2-wave elite garrison squad
	_spawn_stage2_wave(1, outpost_pos, mission, token)


func _spawn_stage2_wave(wave_num: int, center: Vector3, mission: Dictionary, token: int) -> void:
	if _spawned_root == null or not is_instance_valid(_spawned_root):
		return
	_stage2_wave = wave_num
	var corp := _get_corp_short_name(mission)
	var tactic := _get_corp_tactic(corp)
	var accent := _get_corp_accent(corp)
	var weakened := is_garrison_weakened(active_hub_id)
	var base_count := STAGE_2_WAVE_1_COUNT if wave_num == 1 else STAGE_2_WAVE_2_COUNT
	var count := maxi(1, base_count - (1 if weakened else 0))
	_stage2_wave_remaining = count

	for i in range(count):
		var ang := float(i) * (TAU / float(maxi(1, count))) + (0.0 if wave_num == 1 else 0.7)
		var dist := 6.5 if wave_num == 1 else 8.2
		var spawn_pos := center + Vector3(cos(ang) * dist, 0.2, sin(ang) * dist)
		var is_drone := (wave_num == 1 and i == 0)
		var scale_mult := (1.15 if wave_num == 1 else 1.4) * (0.78 if weakened else 1.0)
		var unit := _spawn_stage_enemy(
			spawn_pos,
			is_drone,
			"GarrisonW%d_%s_%d" % [wave_num, corp, i],
			tactic,
			accent,
			token,
			2,
			scale_mult,
			false
		)
		unit.tree_exited.connect(func() -> void:
			if not is_inside_tree() or _operation_token != token or current_stage != 2:
				return
			_stage2_wave_remaining = maxi(0, _stage2_wave_remaining - 1)
			advance_progress(1)
			if _stage2_wave_remaining <= 0 and _operation_token == token and current_stage == 2:
				if _stage2_wave == 1:
					_notify_toast("%s WAVE 2 REINFORCEMENTS INBOUND!" % corp.to_upper(), 3.2)
					_spawn_stage2_wave(2, center, mission, token)
				else:
					_stage2_garrison_cleared = true
					if _stage2_core != null and is_instance_valid(_stage2_core):
						_stage2_core.set_garrison_shielded(false)
					_notify_toast("GARRISON CLEARED — OVERRIDE [E] OR DESTROY THE CORE!", 3.6)
					mission_state_changed.emit(active_hub_id, "in_progress", get_hud_objective_text())
		)


func _spawn_stage3_boss(world_parent: Node3D, mission: Dictionary, zones: Dictionary, token: int) -> void:
	_ensure_spawned_root(world_parent, "Stage3Boss")
	var arena: Vector3 = zones.get("boss_arena", zones.get("outpost", Vector3(0.0, 0.0, -34.0)))
	var state_code := str(mission.get("state_code", "NY"))
	var climax_tier := clampi(int(mission.get("climax_tier", 7)), 1, 8)
	var corp := _get_corp_short_name(mission)
	var accent := _get_corp_accent(corp)

	var boss := EvilAIHarvesterScript.new() as EvilAIHarvester
	boss.name = "Stage3HarvesterBoss_T%d" % climax_tier
	boss.skip_auto_vo = true
	boss.force_boss = true
	boss.configure(state_code, climax_tier)
	boss.position = arena + Vector3(0.0, 0.15, 0.0)
	boss.add_to_group("objectives")
	boss.add_to_group("bosses")
	_spawned_root.add_child(boss)
	boss.set_boss_mode(true)
	_stage3_boss = boss
	_stage3_last_boss_pos = boss.global_position if boss.is_inside_tree() else arena

	_add_waypoint_beacon(arena, Color(1.0, 0.16, 0.45))

	# Switch adaptive music to boss showdown theme
	_play_boss_music()

	# Trigger matching Harvester voice line via Comms Banner
	_trigger_harvester_comms_vo(climax_tier, boss.display_name)

	# Spawn 2 escort drones for Tier <= 7, 3 for Tier 8
	var escort_count := 3 if climax_tier >= 8 else 2
	for i in range(escort_count):
		var ang := float(i) * (TAU / float(escort_count))
		var drone_pos := arena + Vector3(cos(ang) * 7.5, 2.2, sin(ang) * 7.5)
		var drone := EvilAIHarvesterScript.new() as EvilAIHarvester
		drone.name = "BossEscortDrone_%d" % i
		drone.skip_auto_vo = true
		drone.configure(state_code, 1)
		drone.position = drone_pos
		drone.body_color = accent
		_spawned_root.add_child(drone)

	boss.boss_defeated.connect(func(defeated: EvilAIHarvester) -> void:
		if not is_inside_tree() or _operation_token != token or current_stage != 3:
			return
		if defeated != null and is_instance_valid(defeated) and defeated.is_inside_tree():
			_stage3_last_boss_pos = defeated.global_position
		if not _stage3_boss_defeated:
			_stage3_boss_defeated = true
			if _active_world_parent != null and is_instance_valid(_active_world_parent):
				_drop_boss_guaranteed_loot(_active_world_parent, _stage3_last_boss_pos)
			advance_progress(1)
	)
	boss.tree_exited.connect(func() -> void:
		if not is_inside_tree() or _operation_token != token or current_stage != 3:
			return
		if not _stage3_boss_defeated:
			_stage3_boss_defeated = true
			if _active_world_parent != null and is_instance_valid(_active_world_parent):
				_drop_boss_guaranteed_loot(_active_world_parent, _stage3_last_boss_pos)
			advance_progress(1)
	)


func _drop_boss_guaranteed_loot(loot_parent: Node3D, world_pos: Vector3) -> void:
	if loot_parent == null or not is_instance_valid(loot_parent) or LootPickupScene == null:
		return
	var climax_tier := clampi(int(active_mission.get("climax_tier", 7)), 1, 8)
	var guaranteed_rarity := ProceduralWeaponData.Rarity.LEGENDARY if climax_tier >= 8 else ProceduralWeaponData.Rarity.EPIC
	var pickup := LootPickupScene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	var weapon := ProceduralWeaponGenerator.generate()
	weapon.rarity = guaranteed_rarity
	pickup.weapon = weapon
	loot_parent.add_child(pickup)
	if pickup.is_inside_tree():
		pickup.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
	else:
		pickup.position = world_pos + Vector3(0.0, 0.35, 0.0)
	_notify_toast("GUARANTEED %s LOOT DROPPED!" % ProceduralWeaponData.rarity_name(guaranteed_rarity).to_upper(), 3.8)


func _spawn_relay_tower(pos: Vector3, idx: int, token: int, bound_stage: int) -> void:
	var relay := EnemyBaseScript.new()
	relay.name = "MissionRelay_%d" % idx
	relay.enemy_id = "corp_relay"
	relay.faction = "HOSTILE"
	relay.max_bio = 90.0
	relay.max_shield = 40.0
	relay.body_color = Color(1.0, 0.62, 0.12)
	relay.body_height = 4.2
	relay.position = pos + Vector3(0.0, 0.1, 0.0)
	relay.add_to_group("relay_towers")
	relay.add_to_group("objectives")
	_spawned_root.add_child(relay)
	_add_waypoint_beacon(pos, Color(1.0, 0.85, 0.20))
	relay.tree_exited.connect(func() -> void:
		if is_inside_tree() and _operation_token == token and current_stage == bound_stage:
			advance_progress(1)
	)


func _spawn_stage_enemy(pos: Vector3, is_drone: bool, node_name: String, tactic: String, accent: Color, token: int, bound_stage: int, stat_mult: float = 1.0, auto_advance: bool = true) -> EnemyBase:
	var enemy := EnemyBaseScript.new() as EnemyBase
	enemy.name = node_name
	enemy.enemy_id = "corp_drone" if is_drone else "corp_enforcer"
	enemy.faction = "HOSTILE"
	enemy.megacorp_tactic = tactic
	enemy.max_bio = (75.0 if is_drone else 120.0) * stat_mult
	enemy.max_shield = 55.0 * stat_mult
	enemy.max_armor = (25.0 if not is_drone else 0.0) * stat_mult
	enemy.body_color = accent
	enemy.body_height = 1.85 if not is_drone else 1.45
	enemy.position = pos + Vector3(0.0, 2.5 if is_drone else 0.1, 0.0)
	enemy.add_to_group("objectives")
	_spawned_root.add_child(enemy)
	if auto_advance:
		enemy.tree_exited.connect(func() -> void:
			if is_inside_tree() and _operation_token == token and current_stage == bound_stage:
				advance_progress(1)
		)
	return enemy


func _add_waypoint_beacon(pos: Vector3, col: Color) -> void:
	if _spawned_root == null or not is_instance_valid(_spawned_root):
		return
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.55
	cyl.height = 32.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.28)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cyl.material = mat
	beam.mesh = cyl
	beam.position = pos + Vector3(0.0, 16.0, 0.0)
	_spawned_root.add_child(beam)


func _award_mid_mission_pulse(stage_completed: int) -> void:
	var base_xp := int(active_mission.get("reward_xp", 250))
	var pulse_xp := maxi(60, int(round(float(base_xp) * 0.25)))
	if not is_inside_tree():
		return
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("add_xp"):
		save_mgr.call("add_xp", pulse_xp)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and is_instance_valid(player):
		if player.has_method("add_ammo_to_active_weapon"):
			player.call("add_ammo_to_active_weapon", 999)
		var health_comp := player.get("health_component") as Node
		if health_comp != null and health_comp.get("max_shield") != null:
			health_comp.set("current_shield", float(health_comp.get("max_shield")))
	_notify_toast("STAGE %d PULSE: +%d XP | AMMO & SHIELD REFILLED" % [stage_completed, pulse_xp], 3.0)


func _get_stage1_objective_desc(mission: Dictionary) -> String:
	var mech := str(mission.get("mechanic", mission.get("objective_type", "clear_outpost")))
	match mech:
		"bridge_convoy_chase", "intercept_convoy":
			return "Destroy Convoy Nodes"
		"elevated_relay_hunt":
			return "Destroy Elevated Relays"
		"timed_sabotage", "destroy_relays":
			return "Sabotage Relay Towers"
		"shield_overload_chain":
			return "Overload Shield Relays"
		"king_of_the_hack":
			return "Secure Hack Terminals"
		"aerial_swarm_defense":
			return "Clear Aerial Swarm"
		"vault_heist_escape":
			return "Breach Vault Guards"
		"escort_hack_drone":
			return "Eliminate Drone Interceptors"
		"hoverbike_gauntlet":
			return "Clear Gauntlet Nodes"
		"apex_hazard_duel", "defeat_boss":
			return "Neutralize Recon Vanguard"
		_:
			return "Clear Outpost"


func _get_corp_short_name(mission: Dictionary) -> String:
	var raw := str(mission.get("corp", "OmniSynergy")).to_lower()
	if "null" in raw:
		return "NullForge"
	if "vektor" in raw:
		return "VektorCore"
	return "OmniSynergy"


func _get_corp_tactic(corp_name: String) -> String:
	var key := corp_name.to_lower()
	if "null" in key:
		return "nullforge"
	if "vektor" in key:
		return "vektorcore"
	return "omnisynergy"


func _get_corp_accent(corp_name: String) -> Color:
	var key := corp_name.to_lower()
	if "null" in key:
		return Color(1.0, 0.24, 0.36)
	if "vektor" in key:
		return Color(0.18, 0.88, 1.0)
	return Color(1.0, 0.56, 0.14)


func _show_stage_transition_banner(completed_text: String, next_text: String) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_stage_banner"):
		hud.call("show_stage_banner", completed_text, next_text, STAGE_BANNER_DURATION)


func _notify_toast(msg: String, duration: float = 3.2) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg, duration)


func _hide_boss_bar_if_present() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("hide_boss_bar"):
		hud.call("hide_boss_bar")


func _trigger_harvester_comms_vo(tier: int, boss_name: String) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var comms := get_tree().get_first_node_in_group("comms_banner")
	if comms != null and comms.has_method("play_harvester_vo"):
		comms.call("play_harvester_vo", tier, boss_name)


func _play_boss_music() -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("crossfade_to_track"):
		audio.call("crossfade_to_track", "boss", 1.0)


func _restore_music_after_boss() -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("crossfade_to_track"):
		audio.call("crossfade_to_track", "exploration", 1.5)


func _play_victory_audio() -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		if audio.has_method("play_victory_music"):
			audio.call("play_victory_music")
		if audio.has_method("play_mission_complete"):
			audio.call("play_mission_complete")
