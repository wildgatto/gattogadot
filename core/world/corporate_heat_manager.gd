class_name CorporateHeatManager
extends Node

## Tracks a 1-5 star Megacorp Threat (Corporate Heat) level per active state.
## Heat rises when enemies are defeated or terminals are hacked, cools down
## slowly out of combat, boosts loot rarity weight (up to +100% at Heat 5),
## and periodically deploys OrbitalDropPod reinforcements at Heat 2-5.

signal heat_changed(level: int, loot_bonus_pct: int, state_hub_id: String)

const OrbitalDropPodScript := preload("res://core/world/orbital_drop_pod.gd")
const MAX_HEAT_LEVEL: int = 5
const COOLDOWN_DELAY: float = 14.0
const HEAT_DECAY_PER_SEC: float = 2.4

var active_hub_id: String = "nyc_spire"
var active_state_code: String = "NY"
var _heat_by_state: Dictionary = {}
var _combat_calm_timer: float = 0.0
var _drop_pod_timer: float = 18.0
var _last_emitted_level: int = -1


func _ready() -> void:
	add_to_group("corporate_heat_manager")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		if sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.connect(_on_objective_event)
		if sb.has_signal("sector_travel_requested") and not sb.sector_travel_requested.is_connected(_on_sector_travel):
			sb.sector_travel_requested.connect(_on_sector_travel)
	_emit_heat(true)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		if sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.disconnect(_on_objective_event)
		if sb.has_signal("sector_travel_requested") and sb.sector_travel_requested.is_connected(_on_sector_travel):
			sb.sector_travel_requested.disconnect(_on_sector_travel)


func set_active_state(hub_id: String, state_code: String = "") -> void:
	active_hub_id = hub_id
	if not state_code.is_empty():
		active_state_code = state_code.to_upper()
	_emit_heat(true)


func get_heat_score(hub_id: String = "") -> float:
	var key := active_hub_id if hub_id.is_empty() else hub_id
	return float(_heat_by_state.get(key, 0.0))


func get_heat_level(hub_id: String = "") -> int:
	var score := get_heat_score(hub_id)
	if score >= 85.0:
		return 5
	if score >= 62.0:
		return 4
	if score >= 42.0:
		return 3
	if score >= 22.0:
		return 2
	if score >= 8.0:
		return 1
	return 0


func get_loot_rarity_bonus_pct() -> int:
	var lvl := get_heat_level()
	return lvl * 20


func add_heat(amount: float, hub_id: String = "") -> void:
	var key := active_hub_id if hub_id.is_empty() else hub_id
	var cur := clampf(float(_heat_by_state.get(key, 0.0)) + amount, 0.0, 100.0)
	_heat_by_state[key] = cur
	_combat_calm_timer = COOLDOWN_DELAY
	_emit_heat(false)


func _on_sector_travel(map_id: String, _seed_val: int, _biome_id: String) -> void:
	active_hub_id = map_id
	_emit_heat(true)


func _on_objective_event(event_type: String, _object_id: String, _tags: PackedStringArray, _actor: Node) -> void:
	match event_type:
		"enemy_killed":
			add_heat(9.0)
		"terminal_hacked", "hack_complete":
			add_heat(16.0)
		"bounty_killed":
			add_heat(24.0)


func _process(delta: float) -> void:
	var score := get_heat_score()
	if score > 0.0:
		if _combat_calm_timer > 0.0:
			_combat_calm_timer = maxf(0.0, _combat_calm_timer - delta)
		else:
			_heat_by_state[active_hub_id] = maxf(0.0, score - HEAT_DECAY_PER_SEC * delta)
			_emit_heat(false)

	var lvl := get_heat_level()
	if lvl >= 2:
		_drop_pod_timer -= delta
		if _drop_pod_timer <= 0.0:
			_drop_pod_timer = maxf(14.0, 32.0 - float(lvl) * 3.5)
			_deploy_drop_pod(lvl)
	else:
		_drop_pod_timer = 18.0


func _deploy_drop_pod(level: int) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var player := tree.get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var angle := randf() * TAU
	var dist := randf_range(12.0, 22.0)
	var drop_pos := player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	drop_pos.y = StateMapBuilder.sample_terrain_height(drop_pos.x, drop_pos.z, active_hub_id)
	OrbitalDropPodScript.spawn_drop(tree.current_scene, drop_pos, level, active_state_code, level >= MAX_HEAT_LEVEL)
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		var msg := "ORBITAL DROP POD INBOUND!" if level < MAX_HEAT_LEVEL else "HEAT 5: HARVESTER DROP POD INBOUND!"
		hud.call("show_toast", msg)


func _emit_heat(force: bool) -> void:
	var lvl := get_heat_level()
	var bonus := get_loot_rarity_bonus_pct()
	if not force and lvl == _last_emitted_level:
		return
	_last_emitted_level = lvl
	heat_changed.emit(lvl, bonus, active_hub_id)
	var tree := get_tree()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("update_heat"):
			hud.call("update_heat", lvl, bonus)
