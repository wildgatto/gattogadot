class_name WeaponController
extends Node3D

signal weapon_changed(weapon: WeaponData, slot: int, ammo: int, max_ammo: int)
signal ammo_changed(ammo: int, max_ammo: int, reloading: bool)
signal hit_confirmed(is_crit: bool, is_kill: bool)

@export var camera: Camera3D
@export var max_slots: int = 4

var inventory: Array[WeaponData] = []
var ammo_in_mag: Array[int] = []
var active_slot: int = 0

var _fire_cooldown: float = 0.0
var _reloading: bool = false
var _reload_timer: float = 0.0
var _base_pos: Vector3 = Vector3.ZERO
var _recoil_offset: float = 0.0


func _ready() -> void:
	_base_pos = position
	# Starter loadout
	add_weapon(WeaponGenerator.generate(1, WeaponData.Rarity.UNCOMMON))
	add_weapon(WeaponGenerator.generate(1, WeaponData.Rarity.COMMON))
	equip_slot(0)


func _process(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)

	if _reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	# Smooth recoil recovery
	_recoil_offset = move_toward(_recoil_offset, 0.0, delta * 0.45)
	position = _base_pos + Vector3(0.0, _recoil_offset * 0.25, _recoil_offset)

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("fire"):
		try_fire()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reload"):
		start_reload()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: equip_slot(0)
			KEY_2: equip_slot(1)
			KEY_3: equip_slot(2)
			KEY_4: equip_slot(3)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			equip_slot((active_slot + 1) % max(1, inventory.size()))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			equip_slot((active_slot - 1 + inventory.size()) % max(1, inventory.size()))


func get_active_weapon() -> WeaponData:
	if inventory.is_empty():
		return null
	return inventory[active_slot]


func add_weapon(weapon: WeaponData) -> void:
	if inventory.size() < max_slots:
		inventory.append(weapon)
		ammo_in_mag.append(weapon.magazine_size)
	else:
		inventory[active_slot] = weapon
		ammo_in_mag[active_slot] = weapon.magazine_size
		equip_slot(active_slot)


func equip_slot(slot: int) -> void:
	if slot < 0 or slot >= inventory.size():
		return
	active_slot = slot
	_reloading = false
	_reload_timer = 0.0
	var w := inventory[active_slot]
	weapon_changed.emit(w, active_slot, ammo_in_mag[active_slot], w.magazine_size)
	ammo_changed.emit(ammo_in_mag[active_slot], w.magazine_size, false)


func start_reload() -> void:
	var w := get_active_weapon()
	if w == null or _reloading:
		return
	if ammo_in_mag[active_slot] >= w.magazine_size:
		return
	_reloading = true
	_reload_timer = w.reload_time
	ammo_changed.emit(ammo_in_mag[active_slot], w.magazine_size, true)


func _finish_reload() -> void:
	_reloading = false
	var w := get_active_weapon()
	if w == null:
		return
	ammo_in_mag[active_slot] = w.magazine_size
	ammo_changed.emit(ammo_in_mag[active_slot], w.magazine_size, false)


func try_fire() -> void:
	var w := get_active_weapon()
	if w == null or camera == null or _reloading or _fire_cooldown > 0.0:
		return
	if ammo_in_mag[active_slot] <= 0:
		start_reload()
		return

	ammo_in_mag[active_slot] -= 1
	_fire_cooldown = 1.0 / maxf(w.fire_rate, 0.1)
	_recoil_offset = minf(0.18, _recoil_offset + w.recoil_kick)
	ammo_changed.emit(ammo_in_mag[active_slot], w.magazine_size, false)

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var any_hit := false
	var any_crit := false
	var any_kill := false

	for _i in range(w.pellets):
		var dir := -camera.global_transform.basis.z
		var spread_rad := deg_to_rad(w.spread_deg)
		dir = dir.rotated(camera.global_transform.basis.x, randf_range(-spread_rad, spread_rad))
		dir = dir.rotated(camera.global_transform.basis.y, randf_range(-spread_rad, spread_rad))
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * w.range_meters)
		query.exclude = [get_parent()]
		var result := space.intersect_ray(query)
		if not result.is_empty():
			var collider: Object = result["collider"]
			var hit_pos: Vector3 = result["position"]
			var is_crit := false
			if collider is Node and (collider as Node).is_in_group("crit_zone"):
				is_crit = true
			var target_node: Node = collider as Node
			if target_node != null and target_node.has_method("receive_hit"):
				var dmg := w.damage * (w.crit_multiplier if is_crit else 1.0)
				var killed: bool = target_node.receive_hit(dmg, w.element, is_crit, hit_pos)
				any_hit = true
				any_crit = any_crit or is_crit
				any_kill = any_kill or killed

	if any_hit:
		hit_confirmed.emit(any_crit, any_kill)

	if ammo_in_mag[active_slot] <= 0:
		start_reload()
