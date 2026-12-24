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
@export var preferred_range: float = 14.0
@export var detection_range: float = 35.0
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
var _aggro_forced: bool = false
var _dead: bool = false
var _shocked: bool = false
var _spawn_origin: Vector3 = Vector3.ZERO
var _patrol_time: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_switch_timer: float = 2.5
var _telegraph_timer: float = 0.0
var _muzzle_light: OmniLight3D = null
var _health_bar_3d: EnemyHealthBar3D = null
var _taunt_label: Label3D = null
var _taunt_timer: float = 0.0
var _taunt_fade_timer: float = 0.0
const TAUNT_LINES: PackedStringArray = [
	"Rogue unit spotted!",
	"OmniSynergy owns this plaza!",
	"Hold still, scrap-heap!",
	"Taking fire!",
	"Compliance is mandatory!",
]

var _body_mesh: MeshInstance3D = null
var _all_meshes: Array[MeshInstance3D] = []
var _visual_root: Node3D = null
var _flash_mat: StandardMaterial3D = null
var _ally_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("enemies")
	_spawn_origin = global_position
	_patrol_time = randf() * TAU
	_strafe_dir = -1.0 if (randi() % 2 == 0) else 1.0
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 1.0, 1.0)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 1.0, 1.0)
	_flash_mat.emission_energy_multiplier = 3.5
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

	# Collect all MeshInstance3D descendants for full hit-flash & ally-tint support
	_all_meshes.clear()
	_collect_meshes(_visual_root)
	if not _all_meshes.is_empty():
		_body_mesh = _all_meshes[0]

	# Muzzle charge telegraph light
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleChargeLight"
	_muzzle_light.position = Vector3(0.0, body_height * 0.65, -body_radius - 0.35)
	_muzzle_light.light_color = Color(1.0, 0.35, 0.2)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 4.5
	add_child(_muzzle_light)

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
	label.visible = false
	add_child(label)

	_health_bar_3d = EnemyHealthBar3D.new()
	_health_bar_3d.name = "EnemyHealthBar3D"
	_health_bar_3d.position = Vector3(0.0, body_height + 0.58, 0.0)
	add_child(_health_bar_3d)
	_health_bar_3d.configure(get_display_name(), body_color)

	_taunt_label = Label3D.new()
	_taunt_label.name = "TauntLabel"
	_taunt_label.position = Vector3(0.0, body_height + 1.05, 0.0)
	_taunt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_taunt_label.font_size = 28
	_taunt_label.pixel_size = 0.008
	_taunt_label.modulate = Color(1.0, 0.9, 0.25, 0.0)
	_taunt_label.outline_size = 6
	add_child(_taunt_label)
	_taunt_timer = randf_range(1.5, 4.5)


func _build_health() -> void:
	health = CoreHealthComponent.new()
	health.name = "HealthComponent"
	health.max_bio = max_bio
	health.max_shield = max_shield
	health.max_armor = max_armor
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	add_child(health)
	if _health_bar_3d != null:
		_health_bar_3d.configure(get_display_name(), body_color)
		_health_bar_3d.update_vitals(health.current_bio, health.max_bio, health.current_shield, health.max_shield)


func get_display_name() -> String:
	var dn: Variant = get("display_name")
	if dn != null and not str(dn).is_empty():
		return str(dn)
	return enemy_id.replace("_", " ").capitalize()


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_patrol_time += delta
	var is_drone := enemy_id.contains("drone") or enemy_id.contains("skimmer")
	if _visual_root != null and is_drone:
		_visual_root.position.y = sin(_patrol_time * 3.2) * 0.16

	if not is_on_floor():
		velocity += get_gravity() * delta

	if _spawn_aggro_delay > 0.0 and not _aggro_forced:
		_spawn_aggro_delay = maxf(0.0, _spawn_aggro_delay - delta)
		_tick_patrol(delta, is_drone)
		move_and_slide()
		return
	if get_tree().has_group("tutorial_aggro_paused") and not _aggro_forced:
		_tick_patrol(delta, is_drone)
		move_and_slide()
		return

	if _target == null or not is_instance_valid(_target) or (faction == "ALLY" and _target.get("faction") != "HOSTILE"):
		_target = _acquire_target()

	if _target != null:
		var to_target := _target.global_position - global_position
		var flat_dist := Vector2(to_target.x, to_target.z).length()
		if flat_dist <= detection_range or _aggro_forced:
			var flat_dir := Vector3(to_target.x, 0.0, to_target.z).normalized() if flat_dist > 0.05 else Vector3.ZERO
			if flat_dist > 0.05:
				look_at(Vector3(_target.global_position.x, global_position.y, _target.global_position.z), Vector3.UP)

			_strafe_switch_timer -= delta
			if _strafe_switch_timer <= 0.0:
				_strafe_switch_timer = randf_range(1.8, 3.6)
				_strafe_dir = -_strafe_dir

			var desired_vel := Vector3.ZERO
			var right_dir := Vector3(-flat_dir.z, 0.0, flat_dir.x) * _strafe_dir
			if flat_dist > 18.0:
				desired_vel = flat_dir * move_speed + right_dir * (move_speed * 0.25)
			elif flat_dist < 10.0:
				desired_vel = -flat_dir * (move_speed * 0.55) + right_dir * (move_speed * 0.65)
			else:
				desired_vel = right_dir * (move_speed * 0.7)

			velocity.x = move_toward(velocity.x, desired_vel.x, move_speed * 4.0 * delta)
			velocity.z = move_toward(velocity.z, desired_vel.z, move_speed * 4.0 * delta)

			# Telegraph & fire visible plasma projectile
			if _telegraph_timer > 0.0:
				_telegraph_timer -= delta
				if _muzzle_light != null:
					_muzzle_light.light_energy = 4.0 * (1.0 - maxf(0.0, _telegraph_timer) / 0.25)
				if _telegraph_timer <= 0.0:
					if _muzzle_light != null:
						_muzzle_light.light_energy = 0.0
					_fire_at_target()
			else:
				_attack_timer -= delta
				if _attack_timer <= 0.0 and flat_dist <= detection_range * 1.05:
					_attack_timer = attack_interval
					_telegraph_timer = 0.25
		else:
			_tick_patrol(delta, is_drone)
	else:
		_tick_patrol(delta, is_drone)

	move_and_slide()

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_apply_override_material(_ally_mat if faction == "ALLY" else null)

	_tick_taunts(delta)


func _tick_taunts(delta: float) -> void:
	if _taunt_label == null or faction != "HOSTILE":
		return
	if _taunt_fade_timer > 0.0:
		_taunt_fade_timer -= delta
		var alpha := clampf(_taunt_fade_timer / 0.6, 0.0, 1.0)
		_taunt_label.modulate = Color(1.0, 0.88, 0.25, alpha)
		if _taunt_fade_timer <= 0.0:
			_taunt_label.text = ""
	else:
		_taunt_timer -= delta
		if _taunt_timer <= 0.0:
			_taunt_timer = randf_range(4.0, 7.5)
			_taunt_label.text = TAUNT_LINES[randi() % TAUNT_LINES.size()]
			_taunt_label.modulate = Color(1.0, 0.88, 0.25, 1.0)
			_taunt_fade_timer = 2.6


func _tick_patrol(delta: float, is_drone: bool) -> void:
	var radius := 4.5 if is_drone else 2.5
	var speed := 0.8 if is_drone else 0.55
	var patrol_target := _spawn_origin + Vector3(cos(_patrol_time * speed) * radius, 0.0, sin(_patrol_time * speed) * radius)
	var to_p := patrol_target - global_position
	var flat_dist := Vector2(to_p.x, to_p.z).length()
	if flat_dist > 0.3:
		var dir := Vector3(to_p.x, 0.0, to_p.z).normalized()
		velocity.x = move_toward(velocity.x, dir.x * (move_speed * 0.45), move_speed * 2.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * (move_speed * 0.45), move_speed * 2.0 * delta)
		look_at(Vector3(patrol_target.x, global_position.y, patrol_target.z), Vector3.UP)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 2.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 2.0 * delta)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_all_meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child)


func _apply_override_material(mat: Material) -> void:
	for mi in _all_meshes:
		if is_instance_valid(mi):
			mi.material_override = mat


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
	# Wake up immediately when shot
	_aggro_forced = true
	_spawn_aggro_delay = 0.0
	if element == DamageTypes.Element.SHOCK:
		_shocked = true
	health.apply_damage(amount, element as DamageTypes.Element, null)
	_damage_number(hit_pos, amount, element, is_crit)
	if _flash_mat:
		_apply_override_material(_flash_mat)
		_flash_timer = 0.09
	return _dead


func _fire_at_target() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var origin := global_position + Vector3(0.0, body_height * 0.65, 0.0)
	var dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
	var dir := (dest - origin).normalized()
	var dist := origin.distance_to(dest)

	# Visible glowing plasma bolt
	var parent := get_tree().current_scene
	if parent != null:
		var bolt := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.28
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.albedo_color = Color(1.0, 0.3, 0.18) if faction == "HOSTILE" else Color(0.1, 0.92, 1.0)
		bm.emission_enabled = true
		bm.emission = bm.albedo_color
		bm.emission_energy_multiplier = 3.5
		sm.material = bm
		bolt.mesh = sm
		parent.add_child(bolt)
		bolt.global_position = origin
		var flight_time := clampf(dist / 36.0, 0.08, 0.85)
		var tw := parent.create_tween()
		tw.tween_property(bolt, "global_position", dest, flight_time)
		var target_ref := _target
		var dmg := attack_damage
		tw.tween_callback(func() -> void:
			if is_instance_valid(bolt):
				bolt.queue_free()
			if is_instance_valid(target_ref) and target_ref.has_method("receive_damage"):
				if target_ref.global_position.distance_to(dest) < 3.2:
					target_ref.receive_damage(dmg, WeaponData.Element.KINETIC)
		)
	elif _target.has_method("receive_damage"):
		_target.receive_damage(attack_damage, WeaponData.Element.KINETIC)


func is_aggroed() -> bool:
	return not _dead and faction == "HOSTILE" and (_aggro_forced or _target != null)


func _damage_number(hit_pos: Vector3, amount: float, element: int = 0, is_crit: bool = false) -> void:
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("spawn_floating_damage"):
		var elem_name := "KINETIC"
		if element >= 0 and element < ProceduralWeaponData.ELEMENT_NAMES.size():
			elem_name = ProceduralWeaponData.ELEMENT_NAMES[element]
		hud.call("spawn_floating_damage", hit_pos, amount, is_crit, elem_name)
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var clamped_elem := clampi(element, 0, 4) as WeaponData.Element
	DamageNumber.spawn(parent, hit_pos, amount, clamped_elem, is_crit)


func _on_health_changed(_bio: float, max_bio_now: float, _shield: float, max_shield_now: float, _armor: float, max_armor_now: float) -> void:
	if _health_bar_3d != null:
		_health_bar_3d.update_vitals(health.current_bio, max_bio_now, health.current_shield, max_shield_now)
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
	var boss_flag := bool(get("is_boss")) if get("is_boss") != null else false
	ShatterExplosionFX.spawn(self, global_position + Vector3(0.0, body_height * 0.5, 0.0), body_color, boss_flag, body_radius)
	_spawn_loot_drop()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_xp"):
			sm.call("add_xp", 25)
		if sm.has_method("add_credits"):
			sm.call("add_credits", 15)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("enemy_killed", enemy_id, PackedStringArray([enemy_id, "faction:%s" % faction]), self)
	enemy_died.emit(self)
	queue_free()


func _spawn_death_burst() -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return
	var fx := GPUParticles3D.new()
	fx.one_shot = true
	fx.explosiveness = 1.0
	fx.amount = 24
	fx.lifetime = 0.55
	var pmat := ParticleProcessMaterial.new()
	pmat.spread = 180.0
	pmat.initial_velocity_min = 4.0
	pmat.initial_velocity_max = 10.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	fx.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.24)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(1.0, 0.55, 0.15)
	qm.emission_enabled = true
	qm.emission = qm.albedo_color
	qm.emission_energy_multiplier = 3.0
	q.material = qm
	fx.draw_pass_1 = q
	parent.add_child(fx)
	fx.global_position = global_position + Vector3(0.0, body_height * 0.5, 0.0)
	fx.emitting = true
	parent.get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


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
	var start_pos := global_position + Vector3(0.0, body_height * 0.55, 0.0)
	var land_pos := global_position + Vector3(randf_range(-1.4, 1.4), 0.05, randf_range(-1.4, 1.4))
	(func() -> void:
		if not is_instance_valid(parent) or not is_instance_valid(pickup):
			return
		parent.add_child(pickup)
		pickup.global_position = start_pos
		var tw := parent.create_tween()
		tw.tween_property(pickup, "global_position:x", land_pos.x, 0.45)
		tw.parallel().tween_property(pickup, "global_position:z", land_pos.z, 0.45)
		tw.parallel().tween_property(pickup, "global_position:y", start_pos.y + 1.2, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(pickup, "global_position:y", land_pos.y, 0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	).call_deferred()