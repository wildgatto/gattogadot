extends Node
class_name MissionManager

## Manages state-hub Governor missions: loading governors.json & missions.json,
## spawning 3D objectives (relays, outpost wave, convoy, mini-boss), tracking progress,
## updating HUD objective text, awarding turn-in rewards, and persisting completion.

const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const MISSIONS_PATH: String = "res://packs/base_campaign/data/missions.json"

const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const ConvoyHaulerScript = preload("res://core/narrative/convoy_hauler.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

signal mission_state_changed(hub_id: String, state: String, hud_text: String)
signal mission_completed(hub_id: String, mission_id: String, xp: int, credits: int)

var governors_by_hub: Dictionary = {}
var missions_by_hub: Dictionary = {}
var active_hub_id: String = ""
var active_mission: Dictionary = {}
var current_progress: int = 0
var target_count: int = 0
var is_ready_to_turn_in: bool = false
var completed_hubs: Array[String] = []
var credits: int = 0

var _spawned_root: Node3D = null


func _ready() -> void:
	load_data()


func load_data() -> void:
	governors_by_hub.clear()
	missions_by_hub.clear()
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
				var list: Variant = (parsed as Dictionary).get("missions", [])
				if list is Array:
					for m in (list as Array):
						if m is Dictionary:
							missions_by_hub[str((m as Dictionary).get("hub_id", ""))] = m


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
	if SaveManager != null and SaveManager.has_method("save_profile"):
		SaveManager.save_profile()
	return true


func get_hud_objective_text() -> String:
	if active_hub_id.is_empty():
		return ""
	if is_ready_to_turn_in:
		var gov := get_governor(active_hub_id)
		return "RETURN TO %s" % str(gov.get("name", "GOVERNOR")).to_upper()
	var state_name := str(active_mission.get("state", active_hub_id)).to_upper()
	var title := str(active_mission.get("title", "MISSION")).to_upper()
	return "%s // %s (%d/%d)" % [state_name, title, current_progress, target_count]


func clear_spawned_objectives() -> void:
	if _spawned_root != null and is_instance_valid(_spawned_root):
		_spawned_root.queue_free()
	_spawned_root = null


func to_save_dict() -> Dictionary:
	return {
		"completed_hubs": completed_hubs.duplicate(),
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
	credits = maxi(0, int(data.get("credits", credits)))


func _spawn_objectives(world_parent: Node3D, mission: Dictionary, zones: Dictionary) -> void:
	_spawned_root = Node3D.new()
	_spawned_root.name = "MissionObjectives_%s" % active_hub_id
	world_parent.add_child(_spawned_root)

	var otype := str(mission.get("objective_type", "clear_outpost"))
	match otype:
		"destroy_relays":
			var positions: Array = zones.get("relays", [Vector3(-18, 0, -22), Vector3(0, 0, -34), Vector3(18, 0, -22)])
			for i in range(mini(target_count, positions.size())):
				_spawn_relay_tower(positions[i], i)
		"clear_outpost":
			var center: Vector3 = zones.get("outpost", Vector3(0, 0, -28))
			for i in range(target_count):
				var offset := Vector3(float(i - 1) * 4.5, 0.2, float(i % 2) * -4.0)
				_spawn_mission_enemy(center + offset, i == 0, false)
		"intercept_convoy":
			var start_p: Vector3 = zones.get("convoy_start", Vector3(-30, 0.5, -24))
			var end_p: Vector3 = zones.get("convoy_end", Vector3(30, 0.5, -24))
			var convoy := ConvoyHaulerScript.new()
			convoy.name = "MissionConvoy"
			convoy.add_to_group("convoy_haulers")
			convoy.add_to_group("objectives")
			convoy.waypoints = [start_p, end_p]
			convoy.move_speed = 3.8
			_spawned_root.add_child(convoy)
			_add_waypoint_beacon(start_p, Color(1.0, 0.72, 0.12))
			convoy.tree_exited.connect(func() -> void:
				if is_inside_tree() and active_hub_id == str(mission.get("hub_id", "")):
					advance_progress(1)
			)
		"defeat_boss":
			var arena: Vector3 = zones.get("boss_arena", Vector3(0, 0, -32))
			_spawn_mission_enemy(arena, false, true)
			_add_waypoint_beacon(arena, Color(1.0, 0.20, 0.65))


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


func _spawn_mission_enemy(pos: Vector3, is_drone: bool, is_boss: bool) -> void:
	var enemy := EnemyBaseScript.new()
	enemy.name = "MissionBoss" if is_boss else ("MissionDrone" if is_drone else "MissionEnforcer")
	enemy.enemy_id = "corp_juggernaut_boss" if is_boss else ("corp_drone" if is_drone else "corp_enforcer")
	enemy.faction = "HOSTILE"
	enemy.max_bio = 380.0 if is_boss else (70.0 if is_drone else 110.0)
	enemy.max_shield = 160.0 if is_boss else 50.0
	enemy.body_color = Color(1.0, 0.15, 0.55) if is_boss else Color(1.0, 0.22, 0.25)
	enemy.body_height = 3.2 if is_boss else 1.85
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
