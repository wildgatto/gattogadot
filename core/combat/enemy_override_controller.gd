class_name EnemyOverrideController
extends Node

## Mid-fight "Hack & Flip" enemy override system (E key).
## Eligible: non-boss corporate enemy below 35% HP within 12m.
## Flips faction to player-allied for 45s with cyan emissive shift,
## then triggers a small EMP burst on expiration.

signal prompt_visibility_changed(visible: bool, label: String)
signal enemy_overridden(enemy: Node3D, duration: float)
signal override_expired(enemy: Node3D)

const MAX_HP_RATIO: float = 0.35
const MAX_DISTANCE: float = 12.0
const OVERRIDE_DURATION: float = 45.0
const PROMPT_TEXT: String = "[E] OVERRIDE"

var _flipped_timers: Dictionary = {}


static func can_override(enemy: Node3D, player: Node3D) -> bool:
	if enemy == null or player == null or not is_instance_valid(enemy) or not is_instance_valid(player):
		return false
	if enemy.is_in_group("bosses") or enemy.is_in_group("player_allied"):
		return false
	if enemy.global_position.distance_to(player.global_position) > MAX_DISTANCE:
		return false
	var hp_ratio := 1.0
	if enemy.has_method("get_health_ratio"):
		hp_ratio = float(enemy.call("get_health_ratio"))
	elif "hp" in enemy and "max_hp" in enemy:
		var max_hp := float(enemy.get("max_hp"))
		if max_hp > 0.0:
			hp_ratio = float(enemy.get("hp")) / max_hp
	return hp_ratio <= MAX_HP_RATIO


func trigger_override(enemy: Node3D) -> bool:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_in_group("player_allied"):
		return false
	enemy.add_to_group("player_allied")
	enemy.remove_from_group("enemies")
	enemy.set_meta("overridden_by_player", true)
	_apply_friendly_tint(enemy)
	_flipped_timers[enemy.get_instance_id()] = {"node": enemy, "remaining": OVERRIDE_DURATION}
	enemy_overridden.emit(enemy, OVERRIDE_DURATION)
	return true


func _apply_friendly_tint(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.90, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.15, 0.88, 1.0)
		mat.emission_energy_multiplier = 2.0
		mi.material_override = mat
	for child in root.get_children():
		_apply_friendly_tint(child)


func _process(delta: float) -> void:
	var expired: Array = []
	for key in _flipped_timers.keys():
		var entry: Dictionary = _flipped_timers[key]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			expired.append(key)
	for key in expired:
		var entry: Dictionary = _flipped_timers[key]
		var node: Node3D = entry.get("node") as Node3D
		_flipped_timers.erase(key)
		if node != null and is_instance_valid(node):
			override_expired.emit(node)
			if node.has_method("take_damage"):
				node.call("take_damage", 9999.0, "emp")
