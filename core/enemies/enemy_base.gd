class_name EnemyBase
extends CharacterBody3D

## Shared corp enemy base for all faction combatants (drone / enforcer / boss).
## Builds its own collision, visual mesh, and CoreHealthComponent at runtime,
## so variant scenes only need to override the exported stat blocks.

signal enemy_died(enemy: EnemyBase)
signal enemy_subverted(enemy: EnemyBase)

@export_group("Identity")
@export var enemy_id: String = "corp_drone"
@export var faction: String = "HOSTILE"

@export_group("Vitals")
@export var max_bio: float = 100.0
@export var max_shield: float = 0.0
@export var max_armor: float = 0.0

@export_group("Combat AI")
@export var move_speed: float = 4.0
@export var preferred_range: float = 12.0
@export var detection_range: float = 30.0
@export var attack_damage: float = 10.0
@export var attack_interval: float = 1.5

@export_group("Appearance")
@export var body_color: Color = Color(0.75, 0.2, 0.25)
@export var body_radius: float = 0.45
@export var body_height: float = 1.6

@export_group("Loot")
@export var loot_drop_scene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
@export_range(0.0, 1.0) var loot_drop_chance: float = 1.0

var health: CoreHealthComponent = null

var _target: Node3D = null
var _attack_timer: float = 0.0
var _flash_timer: float = 0.0
var _spawn_aggro_delay: float = 3.0
var _dead: bool = false
var _shocked: bool = false

var _body_mesh: MeshInstance3D = null
var _visual_root: Node3D = null
var _flash_mat: StandardMaterial3D = null
var _ally_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("enemies")
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.85, 0.7)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.5, 0.2)
	_flash_mat.emission_energy_multiplier = 2.0
	_ally_mat = StandardMaterial3D.new()
	_ally_mat.albedo_color = Color(0.1, 0.85, 0.95)
	_ally_mat.emission_enabled = true
	_ally_mat.emission = Color(0.1, 0.9, 1.0)
	_ally_mat.emission_energy_multiplier = 1.6
	_build_body()
	_build_health()


func _get_model_folder() -> String:
	if enemy_id.contains("enforcer"):
		return AssetResolver.DIR_CORP_ENFORCER
	return AssetResolver.DIR_CORP_DRONE


func _build_fallback_visual() -> Node3D:
	if enemy_id.contains("enforcer"):
		return StylizedMeshFactory.build_corp_enforcer()
	return StylizedMeshFactory.build_corp_drone(faction == "ALLY")


func _build_body() -> void:
	var accent := StylizedMeshFactory.SUBVERTED_CYAN if faction == "ALLY" else body_color
	_visual_root = AssetResolver.instantiate_first_or_fallback(
		_get_model_folder(),
		_build_fallback_visual,
		body_height,
		accent,
		true
	)
	_visual_root.name = "VisualRoot"
	if enemy_id.contains("enforcer"):
		_visual_root.rotation.y += PI
	add_child(_visual_root)

	# Keep a reference to the first MeshInstance3D for legacy hit-flash compatibility
	for child in _visual_root.get_children():
		if child is MeshInstance3D:
			_body_mesh = child as MeshInstance3D
			break

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := CapsuleShape3D.new()
	shape.radius = body_radius
	shape.height = body_height
	col.shape = shape
	col.position = Vector3(0.0, body_height * 0.5, 0.0)
	add_child(col)

	var label := Label3D.new()
	label.name = "StatusLabel"
	label.position = Vector3(0.0, body_height + 0.6, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)


func _build_health() -> void:
	health = CoreHealthComponent.new()
	health.name = "HealthComponent"
	health.max_bio = max_bio
	health.max_shield = max_shield
	health.max_armor = max_armor
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	add_child(health)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	if _spawn_aggro_delay > 0.0:
		_spawn_aggro_delay = maxf(0.0, _spawn_aggro_delay - delta)
		move_and_slide()
		return
	if get_tree().has_group("tutorial_aggro_paused"):
		move_and_slide()
		return

	if _target == null or not is_instance_valid(_target) or (faction == "ALLY" and _target.get("faction") != "HOSTILE"):
		_target = _acquire_target()

	if _target != null:
		var to_target := _target.global_position - global_position
		var flat_dist := Vector2(to_target.x, to_target.z).length()
		if flat_dist <= detection_range:
			var flat_dir := Vector3(to_target.x, 0.0, to_target.z).normalized() if flat_dist > 0.05 else Vector3.ZERO
			if flat_dist > 0.05:
				look_at(Vector3(_target.global_position.x, global_position.y, _target.global_position.z), Vector3.UP)
			if flat_dist > preferred_range:
				velocity.x = flat_dir.x * move_speed
				velocity.z = flat_dir.z * move_speed
			else:
				velocity.x = move_toward(velocity.x, 0.0, move_speed * 2.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, move_speed * 2.0 * delta)

			_attack_timer -= delta
			if _attack_timer <= 0.0 and flat_dist <= detection_range * 0.9:
				_attack_timer = attack_interval
				_fire_at_target()
		else:
			velocity.x = move_toward(velocity.x, 0.0, move_speed)
			velocity.z = move_toward(velocity.z, 0.0, move_speed)

	move_and_slide()

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _body_mesh:
			_body_mesh.material_override = _ally_mat if faction == "ALLY" else null


func can_subvert() -> bool:
	if _dead or faction == "ALLY":
		return false
	if health == null:
		return _shocked
	var shields_broken := max_shield <= 0.0 or health.current_shield <= 0.0
	return shields_broken or _shocked


func subvert() -> bool:
	if not can_subvert():
		return false
	faction = "ALLY"
	_target = null
	if _body_mesh != null and _ally_mat != null:
		_body_mesh.material_override = _ally_mat
	var label := get_node_or_null("StatusLabel") as Label3D
	if label != null:
		label.text = "ALLY"
	enemy_subverted.emit(self)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		sb.objective_event.emit("enemy_subverted", enemy_id, PackedStringArray([enemy_id, "faction:ALLY"]), self)
	return true


func interact(_actor: Node = null) -> bool:
	return subvert()


func _acquire_target() -> Node3D:
	if faction == "ALLY":
		var nearest: Node3D = null
		var best_dist := INF
		for n in get_tree().get_nodes_in_group("enemies"):
			if n == self or not is_instance_valid(n):
				continue
			if str(n.get("faction")) != "HOSTILE":
				continue
			var n3 := n as Node3D
			if n3 == null:
				continue
			var d := global_position.distance_squared_to(n3.global_position)
			if d < best_dist:
				best_dist = d
				nearest = n3
		return nearest
	return get_tree().get_first_node_in_group("player") as Node3D


## Hitscan entry point used by the player weapon system (mirrors EnemyRaider).
func take_damage(amount: float, element: int = 0, is_crit: bool = false) -> bool:
	return receive_hit(amount, element, is_crit, global_position + Vector3(0.0, body_height * 0.6, 0.0))


func receive_hit(amount: float, element: int, is_crit: bool, hit_pos: Vector3) -> bool:
	if _dead:
		return false
	if element == DamageTypes.Element.SHOCK:
		_shocked = true
	health.apply_damage(amount, element as DamageTypes.Element, null)
	_damage_number(hit_pos, amount, element, is_crit)
	if _body_mesh and _flash_mat:
		_body_mesh.material_override = _flash_mat
		_flash_timer = 0.08
	return _dead


func _fire_at_target() -> void:
	if _target == null or not _target.has_method("receive_damage"):
		return
	var origin := global_position + Vector3(0.0, body_height * 0.65, 0.0)
	var dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
	var query := PhysicsRayQueryParameters3D.create(origin, dest)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var col := hit.get("collider") as Node
		if col != _target and (col == null or not col.is_in_group("player")):
			return
	_target.receive_damage(attack_damage, WeaponData.Element.KINETIC)


func _damage_number(hit_pos: Vector3, amount: float, element: int = 0, is_crit: bool = false) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return
	var clamped_elem := clampi(element, 0, 4) as WeaponData.Element
	DamageNumber.spawn(parent, hit_pos, amount, clamped_elem, is_crit)


func _on_health_changed(_bio: float, max_bio_now: float, _shield: float, max_shield_now: float, _armor: float, max_armor_now: float) -> void:
	var label := get_node_or_null("StatusLabel") as Label3D
	if label == null:
		return
	label.text = "SHD %d | ARM %d | HP %d" % [
		int(ceil(health.current_shield)),
		int(ceil(health.current_armor)),
		int(ceil(health.current_bio))
	]


func _on_died(_owner: Node, _killer: Node) -> void:
	if _dead:
		return
	_dead = true
	_spawn_loot_drop()
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("enemy_killed", enemy_id, PackedStringArray([enemy_id, "faction:%s" % faction]), self)
	enemy_died.emit(self)
	queue_free()


func _spawn_loot_drop() -> void:
	if loot_drop_scene == null or randf() > loot_drop_chance:
		return
	var parent := get_parent()
	if parent == null and get_tree():
		parent = get_tree().current_scene
	if parent == null:
		return
	var pickup := loot_drop_scene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	pickup.weapon = ProceduralWeaponGenerator.generate()
	pickup.global_position = global_position + Vector3(0.0, 0.05, 0.0)
	parent.call_deferred("add_child", pickup)