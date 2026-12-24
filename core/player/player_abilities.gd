class_name PlayerAbilities
extends Node

## Milestone 10: Rogue AI Chassis Abilities.
## - Q: Hijack Protocol (hacks targeted Tier 1-3 Evil AI Harvester for 15s)
## - F: EMP Shockwave (strips shields + stuns nearby Evil AI for 3s)
## - C: Resource & Loot Ping (expanding ground pulse highlighting caches & weakpoints)

signal ability_triggered(ability_id: String, cooldown: float)
signal hijack_applied(target: Node3D, duration: float)
signal emp_detonated(center: Vector3, radius: float, hit_count: int)
signal ping_emitted(center: Vector3, radius: float, found_count: int)

@export var hijack_cooldown: float = 12.0
@export var hijack_duration: float = 15.0
@export var hijack_range: float = 28.0

@export var emp_cooldown: float = 10.0
@export var emp_radius: float = 16.0
@export var emp_stun_duration: float = 3.0

@export var ping_cooldown: float = 6.0
@export var ping_radius: float = 36.0

var _cooldowns: Dictionary = {
	"hijack": 0.0,
	"emp": 0.0,
	"ping": 0.0,
}


func _process(delta: float) -> void:
	for k in _cooldowns.keys():
		var cur := float(_cooldowns[k])
		if cur > 0.0:
			_cooldowns[k] = maxf(cur - delta, 0.0)


func get_cooldown_remaining(ability_id: String) -> float:
	return float(_cooldowns.get(ability_id, 0.0))


func is_ready(ability_id: String) -> bool:
	return get_cooldown_remaining(ability_id) <= 0.0


func get_cooldown_ratio(ability_id: String) -> float:
	var max_cd := 1.0
	match ability_id:
		"hijack":
			max_cd = hijack_cooldown
		"emp":
			max_cd = emp_cooldown
		"ping":
			max_cd = ping_cooldown
	return clampf(get_cooldown_remaining(ability_id) / maxf(max_cd, 0.01), 0.0, 1.0)


func reset_cooldowns() -> void:
	_cooldowns["hijack"] = 0.0
	_cooldowns["emp"] = 0.0
	_cooldowns["ping"] = 0.0


func trigger_hijack(caster: Node3D, explicit_target: Node3D = null) -> bool:
	if not is_ready("hijack"):
		return false
	var target := explicit_target
	if target == null and caster != null and caster.is_inside_tree():
		target = _find_hijack_target(caster)
	if target == null:
		return false

	# Only Tier 1-3 EvilAIHarvester (or generic non-boss EnemyBase) can be hijacked
	if target.get("tier") != null and int(target.get("tier")) > 3:
		return false

	_cooldowns["hijack"] = hijack_cooldown
	ability_triggered.emit("hijack", hijack_cooldown)

	var prev_faction := str(target.get("faction"))
	target.set("faction", "ALLY")
	if target.has_signal("enemy_subverted"):
		target.emit_signal("enemy_subverted", target)

	if target is Node3D and caster != null and caster.is_inside_tree():
		_spawn_hijack_vfx(caster, target)
		var timer := caster.get_tree().create_timer(hijack_duration)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(target) and not bool(target.get("_dead")):
				target.set("faction", prev_faction if not prev_faction.is_empty() else "HOSTILE")
		)

	hijack_applied.emit(target, hijack_duration)
	return true


func trigger_emp(caster: Node3D) -> int:
	if not is_ready("emp"):
		return 0
	_cooldowns["emp"] = emp_cooldown
	ability_triggered.emit("emp", emp_cooldown)

	var origin := caster.global_position if caster != null else Vector3.ZERO
	var hit_count := 0
	if caster != null and caster.is_inside_tree():
		_spawn_emp_vfx(caster.get_parent() as Node3D, origin)
		for node in caster.get_tree().get_nodes_in_group("enemies"):
			if not (node is Node3D):
				continue
			var enemy := node as Node3D
			if str(enemy.get("faction")) == "ALLY":
				continue
			if enemy.global_position.distance_to(origin) <= emp_radius:
				var h: Variant = enemy.get("health")
				if h != null and h.get("current_shield") != null:
					h.set("current_shield", 0.0)
				if enemy.get("_attack_timer") != null:
					enemy.set("_attack_timer", maxf(float(enemy.get("_attack_timer")), emp_stun_duration))
				if enemy.get("_shocked") != null:
					enemy.set("_shocked", true)
				hit_count += 1
				if CombatJuice != null:
					CombatJuice.spawn_shield_shatter_ring(caster.get_parent() as Node3D, enemy.global_position + Vector3(0, 1.0, 0))

	emp_detonated.emit(origin, emp_radius, hit_count)
	return hit_count


func trigger_ping(caster: Node3D) -> int:
	if not is_ready("ping"):
		return 0
	_cooldowns["ping"] = ping_cooldown
	ability_triggered.emit("ping", ping_cooldown)

	var origin := caster.global_position if caster != null else Vector3.ZERO
	var found_count := 0
	if caster != null and caster.is_inside_tree():
		_spawn_ping_vfx(caster.get_parent() as Node3D, origin)
		for group_name in ["loot_pickups", "enemies", "scheme_props"]:
			for node in caster.get_tree().get_nodes_in_group(group_name):
				if node is Node3D and (node as Node3D).global_position.distance_to(origin) <= ping_radius:
					found_count += 1

	ping_emitted.emit(origin, ping_radius, found_count)
	return found_count


func _find_hijack_target(caster: Node3D) -> Node3D:
	var best: Node3D = null
	var best_dist := hijack_range
	for node in caster.get_tree().get_nodes_in_group("enemies"):
		if not (node is Node3D):
			continue
		var enemy := node as Node3D
		if str(enemy.get("faction")) == "ALLY":
			continue
		if enemy.get("tier") != null and int(enemy.get("tier")) > 3:
			continue
		var d := caster.global_position.distance_to(enemy.global_position)
		if d < best_dist:
			best_dist = d
			best = enemy
	return best


func _spawn_hijack_vfx(caster: Node3D, target: Node3D) -> void:
	if CombatJuice == null or caster.get_parent() == null:
		return
	CombatJuice.spawn_bullet_tracer(
		caster.get_parent() as Node3D,
		caster.global_position + Vector3(0, 1.2, 0),
		target.global_position + Vector3(0, 1.0, 0),
		"SHOCK",
		0.45
	)


func _spawn_emp_vfx(parent: Node3D, origin: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.90, 1.0, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(0.16, 0.90, 1.0)
	mat.emission_energy_multiplier = 4.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = mat
	dome.mesh = sphere
	parent.add_child(dome)
	dome.global_position = origin + Vector3(0, 1.0, 0)
	var tw := dome.create_tween()
	tw.set_parallel(true)
	tw.tween_property(dome, "scale", Vector3.ONE * emp_radius, 0.38)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.38)
	tw.chain().tween_callback(dome.queue_free)
	CombatJuice.spawn_impact_burst(parent, origin + Vector3(0, 1.0, 0), "SHOCK")


func _spawn_ping_vfx(parent: Node3D, origin: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.22, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.22)
	mat.emission_energy_multiplier = 3.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = mat
	ring.mesh = torus
	parent.add_child(ring)
	ring.global_position = origin + Vector3(0, 0.25, 0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(ping_radius, 1.0, ping_radius), 0.75)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.75)
	tw.chain().tween_callback(ring.queue_free)
