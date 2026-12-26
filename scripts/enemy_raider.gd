class_name EnemyRaider
extends CharacterBody3D

const LOOT_SCENE = preload("res://core/combat/loot_pickup.tscn")
const CombatVFX = preload("res://core/combat/combat_vfx.gd")

@export var move_speed: float = 4.2
@export var preferred_range: float = 10.0
@export var detection_range: float = 28.0
@export var attack_damage: float = 10.0
@export var attack_interval: float = 1.4
@export var loot_level: int = 1
@export var loot_drop_chance: float = 0.85

@onready var health: HealthComponent = $HealthComponent
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var status_label: Label3D = $StatusLabel

var _target: Node3D = null
var _attack_timer: float = 0.0
var _flash_timer: float = 0.0
var _dead: bool = false


func _ready() -> void:
	health.died.connect(_on_died)
	health.health_changed.connect(_update_status_label)
	health.shield_changed.connect(_update_status_label)
	_update_status_label(0.0, 0.0)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	if _target == null:
		_target = get_tree().get_first_node_in_group("player") as Node3D

	if _target != null:
		var to_target := _target.global_position - global_position
		var flat_dist := Vector2(to_target.x, to_target.z).length()
		if flat_dist <= detection_range:
			var flat_dir := Vector3(to_target.x, 0.0, to_target.z).normalized()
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
		if _flash_timer <= 0.0 and body_mesh:
			body_mesh.material_override = null


func receive_hit(amount: float, element: WeaponData.Element, is_crit: bool, hit_pos: Vector3) -> bool:
	if _dead:
		return false
	var dealt := health.apply_damage(amount, element, is_crit, hit_pos)
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("spawn_floating_damage"):
		hud.call("spawn_floating_damage", hit_pos, dealt, is_crit, CombatVFX.element_name_from_index(int(element)), false)
	else:
		DamageNumber.spawn(get_tree().current_scene, hit_pos, dealt, element, is_crit)
	if body_mesh:
		var elem_col := CombatVFX.get_element_color(CombatVFX.element_name_from_index(int(element)))
		var pulse_col := Color(1.0, 0.88, 0.35) if is_crit else Color.WHITE.lerp(elem_col, 0.35)
		var flash := StandardMaterial3D.new()
		flash.albedo_color = pulse_col
		flash.emission_enabled = true
		flash.emission = pulse_col
		flash.emission_energy_multiplier = 3.8 if is_crit else 2.8
		body_mesh.material_override = flash
		_flash_timer = 0.08
	return _dead


func _fire_at_target() -> void:
	if _target and _target.has_method("receive_damage"):
		_target.receive_damage(attack_damage, WeaponData.Element.KINETIC, global_position)


func _update_status_label(_c: float, _m: float) -> void:
	if status_label == null:
		return
	var s := int(ceil(health.current_shield))
	var h := int(ceil(health.current_health))
	status_label.text = "SHD %d | HP %d" % [s, h]


func _on_died() -> void:
	_dead = true
	if randf() <= loot_drop_chance:
		var pickup := LOOT_SCENE.instantiate() as LootPickup
		pickup.weapon = WeaponGenerator.generate(loot_level)
		get_tree().current_scene.add_child(pickup)
		pickup.global_position = global_position + Vector3(0.0, 0.05, 0.0)
	queue_free()
