extends Node
class_name MissionManager

## Manages state-hub Governor missions: loading governors.json & missions.json,
## spawning 3D objectives (relays, outpost wave, convoy, mini-boss), tracking progress,
## updating HUD objective text, awarding turn-in rewards, and persisting completion.

const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const MISSIONS_PATH: String = "res://packs/base_campaign/data/missions.json"
const SIDE_MISSIONS_PATH: String = "res://packs/base_campaign/data/side_missions.json"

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
const ConvoyHaulerScript = preload("res://core/narrative/convoy_hauler.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

signal mission_state_changed(hub_id: String, state: String, hud_text: String)
signal mission_completed(hub_id: String, mission_id: String, xp: int, credits: int)
signal act_liberated(act_id: String, perk_id: String, perk_name: String)
signal side_mission_state_changed(hub_id: String, state: String, hud_text: String)
signal side_mission_completed(hub_id: String, side_mission_id: String, xp: int, credits: int)
signal state_full_clear(hub_id: String, bonus_credits: int)

const STATE_FULL_CLEAR_BONUS_CREDITS: int = 1000

var governors_by_hub: Dictionary = {}
var missions_by_hub: Dictionary = {}
var side_missions_by_hub: Dictionary = {}
var side_missions_list_by_hub: Dictionary = {}
var side_missions_by_id: Dictionary = {}
var acts_by_id: Dictionary = {}
var active_hub_id: String = ""
var active_mission: Dictionary = {}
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
	active_hub_id = hub_id
	active_mission = m
	current_progress = 0
	target_count = maxi(1, int(m.get("target_count", 1)))
	is_ready_to_turn_in = false

	if world_parent != null:
		_spawn_objectives(world_parent, m, zones)

	mission_state_changed.emit(hub_id, "in_progress", get_hud_objective_text())
	return true


func advance_progress(amount: int = 1) -> void:
	if active_hub_id.is_empty() or is_ready_to_turn_in:
		return
	current_progress = mini(current_progress + amount, target_count)
	if current_progress >= target_count:
		is_ready_to_turn_in = true
		mission_state_changed.emit(active_hub_id, "ready_to_turn_in", get_hud_objective_text())
	else:
		mission_state_changed.emit(active_hub_id, "in_progress", get_hud_objective_text())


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

	if skill_tree != null and skill_tree.has_method("add_xp"):
		skill_tree.call("add_xp", xp)

	if loot_parent != null and LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		var w := ProceduralWeaponGenerator.generate()
		w.rarity = clampi(rarity, 0, 4) as ProceduralWeaponData.Rarity
		pickup.weapon = w
		pickup.position = drop_pos + Vector3(1.6, 0.2, 0.6)
		loot_parent.add_child(pickup)

	clear_spawned_objectives()
	active_hub_id = ""
	active_mission = {}
	current_progress = 0
	target_count = 0
	is_ready_to_turn_in = false

	mission_completed.emit(hub_id, mid, xp, creds)
	mission_state_changed.emit(hub_id, "completed", "STATE LIBERATED ✓")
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
	var state_name := str(active_mission.get("state", active_hub_id)).to_upper()
	var title := str(active_mission.get("title", "MISSION")).to_upper()
	var mech := str(active_mission.get("mechanic", active_mission.get("objective_type", ""))).replace("_", " ").to_upper()
	return "%s // %s [%s] (%d/%d)" % [state_name, title, mech, current_progress, target_count]


func clear_spawned_objectives() -> void:
	if _spawned_root != null and is_instance_valid(_spawned_root):
		_spawned_root.queue_free()
	_spawned_root = null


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
	return completed_side_hubs.has(hub_id)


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
	if is_inside_tree():
		for prop in get_tree().get_nodes_in_group("scheme_props"):
			if prop is Node3D and str(prop.get_meta("mission_id", "")) == mission_id:
				StateMapBuilder.destroy_scheme_prop(prop as Node3D)
		var save_mgr := get_node_or_null("/root/SaveManager")
		if save_mgr != null and save_mgr.has_method("save_profile"):
			save_mgr.call("save_profile")
	return true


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


func _spawn_objectives(world_parent: Node3D, mission: Dictionary, zones: Dictionary) -> void:
	_spawned_root = Node3D.new()
	_spawned_root.name = "MissionObjectives_%s" % active_hub_id
	world_parent.add_child(_spawned_root)

	var otype := str(mission.get("mechanic", mission.get("objective_type", "clear_outpost")))
	var climax_tier := int(mission.get("climax_tier", 7))
	match otype:
		"bridge_convoy_chase", "intercept_convoy":
			var start_p: Vector3 = zones.get("convoy_start", Vector3(-30, 0.5, -24))
			var end_p: Vector3 = zones.get("convoy_end", Vector3(30, 0.5, -24))
			var convoy := ConvoyHaulerScript.new()
			convoy.name = "MissionConvoy"
			convoy.add_to_group("convoy_haulers")
			convoy.add_to_group("objectives")
			convoy.waypoints = [start_p, end_p]
			convoy.move_speed = 4.2
			_spawned_root.add_child(convoy)
			_add_waypoint_beacon(start_p, Color(1.0, 0.72, 0.12))
			convoy.tree_exited.connect(func() -> void:
				if is_inside_tree() and active_hub_id == str(mission.get("hub_id", "")):
					advance_progress(1)
			)
		"timed_sabotage", "elevated_relay_hunt", "shield_overload_chain", "destroy_relays":
			var positions: Array = zones.get("relays", [Vector3(-18, 0, -22), Vector3(0, 0, -34), Vector3(18, 0, -22)])
			var elev := 6.0 if otype == "elevated_relay_hunt" else 0.0
			for i in range(mini(target_count, positions.size())):
				_spawn_relay_tower(positions[i] + Vector3(0, elev, 0), i)
		"king_of_the_hack", "vault_heist_escape", "escort_hack_drone", "hoverbike_gauntlet":
			var center: Vector3 = zones.get("outpost", Vector3(0, 0, -28))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 8.0, 0.0, -float(i % 2) * 8.0)
				_add_waypoint_beacon(center + offset, Color(0.20, 0.95, 1.0))
				_spawn_mission_enemy(center + offset, otype == "escort_hack_drone", false)
		"aerial_swarm_defense":
			var center: Vector3 = zones.get("outpost", Vector3(0, 0, -28))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 5.0, 2.5, float(i % 2) * -5.0)
				_spawn_mission_enemy(center + offset, true, false)
		"apex_hazard_duel", "defeat_boss":
			var arena: Vector3 = zones.get("boss_arena", Vector3(0, 0, -32))
			_spawn_mission_enemy(arena, false, true, climax_tier)
			_add_waypoint_beacon(arena, Color(1.0, 0.20, 0.65))
		"clear_outpost", _:
			var center: Vector3 = zones.get("outpost", Vector3(0, 0, -28))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 4.5, 0.2, float(i % 2) * -4.0)
				_spawn_mission_enemy(center + offset, i == 0, false)


func _spawn_relay_tower(pos: Vector3, idx: int) -> void:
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
		if is_inside_tree() and not active_hub_id.is_empty():
			advance_progress(1)
	)


func _spawn_mission_enemy(pos: Vector3, is_drone: bool, is_boss: bool, climax_tier: int = 8) -> void:
	var enemy := EnemyBaseScript.new()
	var is_apex := is_boss and climax_tier >= 8
	enemy.name = ("MissionApexOverlord_T8" if is_apex else "MissionForeman_T7") if is_boss else ("MissionDrone" if is_drone else "MissionEnforcer")
	enemy.enemy_id = ("evil_ai_t8" if is_apex else "evil_ai_t7") if is_boss else ("corp_drone" if is_drone else "corp_enforcer")
	enemy.faction = "HOSTILE"
	enemy.max_bio = (480.0 if is_apex else 360.0) if is_boss else (70.0 if is_drone else 110.0)
	enemy.max_shield = (220.0 if is_apex else 160.0) if is_boss else 50.0
	enemy.body_color = Color(1.0, 0.15, 0.55) if is_boss else Color(1.0, 0.22, 0.25)
	enemy.body_height = (3.6 if is_apex else 3.1) if is_boss else 1.85
	enemy.position = pos + Vector3(0.0, 2.8 if is_drone else 0.1, 0.0)
	enemy.add_to_group("objectives")
	_spawned_root.add_child(enemy)
	enemy.tree_exited.connect(func() -> void:
		if is_inside_tree() and not active_hub_id.is_empty():
			advance_progress(1)
	)


func _add_waypoint_beacon(pos: Vector3, col: Color) -> void:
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
