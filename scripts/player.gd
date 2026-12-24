extends CharacterBody3D

signal interaction_prompt_changed(prompt_text: String)
signal interaction_triggered(target: Node, message: String)
signal player_stats_changed(hp: float, max_hp: float, shield: float, max_shield: float)

@export var walk_speed: float = 6.2
@export var sprint_speed: float = 10.2
@export var mouse_sensitivity: float = 0.0025
@export var jump_velocity: float = 6.0
@export var max_jumps: int = 2
@export var glide_max_fall_speed: float = 2.6
@export var dash_speed: float = 19.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 1.25
@export var grapple_range: float = 34.0
@export var grapple_speed: float = 24.0
@export var grapple_cooldown: float = 2.5
@export var ordnance_cooldown: float = 8.0
@export var repkit_cooldown: float = 12.0
@export var weapon_controller: WeaponController
@export var health_component: HealthComponent

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay

const OUTLINE_SHADER: Shader = preload("res://core/visuals/ink_outline.gdshader")
const WEAPON_VM_SCRIPT: Script = preload("res://core/combat/weapon_viewmodel.gd")
const HOVER_BIKE_SCENE: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const LOADOUT_SIZE := 4
const HITSCAN_SPREAD_DEG := 1.2
const CRIT_MULTIPLIER := 2.0

var _current_interactable: Node = null
var _jumps_left: int = 2
var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO

var _is_grappling: bool = false
var _grapple_target: Vector3 = Vector3.ZERO
var _grapple_cd_timer: float = 0.0
var _ordnance_cd_timer: float = 0.0
var _repkit_cd_timer: float = 0.0
var _outline_quad: MeshInstance3D = null
var _weapon_vm: WeaponViewmodel = null
var _spawned_bike: Node3D = null

# Procedural 4-slot loadout (T03)
var _loadout: Array[ProceduralWeaponData] = []
var _ammo_in_mag: Array[int] = []
var _active_slot: int = 0
var _fire_cd_timer: float = 0.0
var _reload_timer: float = -1.0  # -1 = not reloading
var _shot_rng := RandomNumberGenerator.new()
var _spawn_invuln_timer: float = 3.0


func _ready() -> void:
	add_to_group("player")
	_spawn_invuln_timer = 3.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if health_component:
		health_component.health_changed.connect(_on_vitals_changed)
		health_component.shield_changed.connect(_on_vitals_changed)
		_on_vitals_changed(0.0, 0.0)
	_setup_outline_pass()
	_setup_weapon_viewmodel()
	_setup_loadout()
	_emit_cooldowns()
	if interact_ray != null:
		interact_ray.target_position = Vector3(0.0, 0.0, -5.0)
		interact_ray.enabled = true


func _setup_outline_pass() -> void:
	if camera == null:
		return
	_outline_quad = MeshInstance3D.new()
	_outline_quad.name = "InkOutlineQuad"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	quad.material = mat
	_outline_quad.mesh = quad
	_outline_quad.extra_cull_margin = 16384.0
	camera.add_child(_outline_quad)


func _setup_weapon_viewmodel() -> void:
	if camera == null:
		return
	_weapon_vm = WEAPON_VM_SCRIPT.new()
	_weapon_vm.name = "WeaponViewmodel"
	camera.add_child(_weapon_vm)


# ---------------------------------------------------------------------------
# Procedural 4-slot loadout (T03)
# ---------------------------------------------------------------------------

func _setup_loadout() -> void:
	_shot_rng.randomize()
	var starter_elements: Array[int] = [
		DamageTypes.Element.SHOCK,
		DamageTypes.Element.INCENDIARY,
		DamageTypes.Element.RADIATION,
		DamageTypes.Element.CORROSIVE,
	]
	_loadout.clear()
	_ammo_in_mag.clear()
	for i in range(LOADOUT_SIZE):
		var w := ProceduralWeaponGenerator.generate(_shot_rng)
		if w == null:
			w = ProceduralWeaponGenerator.generate()
		w.element = starter_elements[i]
		if w.magazine_size <= 0:
			w.magazine_size = 24
		_loadout.append(w)
		_ammo_in_mag.append(w.magazine_size)
	_active_slot = 0
	_reload_timer = -1.0
	_apply_active_weapon()
	_emit_loadout()


func get_loadout_snapshot() -> Array[Dictionary]:
	var snap: Array[Dictionary] = []
	for i in range(_loadout.size()):
		var w := _loadout[i]
		var elem_name := "KINETIC"
		if w != null and w.element >= 0 and w.element < ProceduralWeaponData.ELEMENT_NAMES.size():
			elem_name = ProceduralWeaponData.ELEMENT_NAMES[w.element]
		snap.append({
			"name": w.display_name if w != null else "EMPTY",
			"element": elem_name,
			"ammo": _ammo_in_mag[i] if i < _ammo_in_mag.size() else 0,
			"reserve": (w.magazine_size * 4) if w != null else 0,
		})
	return snap


func get_active_slot() -> int:
	return _active_slot


func _current_weapon() -> ProceduralWeaponData:
	if _active_slot >= 0 and _active_slot < _loadout.size():
		return _loadout[_active_slot]
	return null


func _is_reloading() -> bool:
	return _reload_timer >= 0.0


func _tick_combat(delta: float) -> void:
	_fire_cd_timer = maxf(0.0, _fire_cd_timer - delta)
	if _reload_timer >= 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()


func _try_fire() -> void:
	var weapon := _current_weapon()
	if weapon == null or _is_reloading() or _fire_cd_timer > 0.0:
		return
	if _ammo_in_mag[_active_slot] <= 0:
		SignalBus.ai_log_message.emit("[OVERRIDE] Magazine dry. Press R to reload.")
		_fire_cd_timer = 0.2
		return
	_fire_cd_timer = 1.0 / maxf(weapon.fire_rate, 0.5)
	_ammo_in_mag[_active_slot] -= 1
	if _weapon_vm:
		_weapon_vm.fire()
	_fire_hitscan(weapon)
	if _ammo_in_mag[_active_slot] == 0:
		_start_reload()
	else:
		_emit_loadout()


func _fire_hitscan(weapon: ProceduralWeaponData) -> void:
	if camera == null:
		return
	var origin := camera.global_position
	var spread := deg_to_rad(HITSCAN_SPREAD_DEG)
	var jitter := Vector3(_shot_rng.randf_range(-spread, spread), _shot_rng.randf_range(-spread, spread), 0.0)
	var dir: Vector3 = (camera.global_transform.basis * (Vector3(0.0, 0.0, -1.0) + jitter)).normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * maxf(weapon.effective_range, 5.0))
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var hit_pos: Vector3 = hit.get("position")
	var is_crit := _shot_rng.randf() < weapon.crit_chance
	_apply_hitscan_damage(hit.get("collider") as Node, weapon, is_crit, hit_pos)


func _apply_hitscan_damage(target: Node, weapon: ProceduralWeaponData, is_crit: bool, hit_pos: Vector3) -> void:
	var amount := weapon.damage * (CRIT_MULTIPLIER if is_crit else 1.0)
	var node := target
	while node != null:
		if node.has_method("receive_hit"):
			node.call("receive_hit", amount, weapon.element, is_crit, hit_pos)
			var hud_node := get_tree().get_first_node_in_group("combat_hud")
			if hud_node != null:
				if hud_node.has_method("show_hitmarker"):
					hud_node.call("show_hitmarker", is_crit)
				if hud_node.has_method("show_target_gauge"):
					hud_node.call("show_target_gauge", node)
			return
		node = node.get_parent()


func _start_reload() -> void:
	var weapon := _current_weapon()
	if weapon == null or _is_reloading():
		return
	if _ammo_in_mag[_active_slot] >= weapon.magazine_size:
		return
	_reload_timer = maxf(weapon.reload_time, 0.1)
	if _weapon_vm:
		_weapon_vm.set_reloading(true)
	SignalBus.ai_log_message.emit("[OVERRIDE] Reloading %s ..." % weapon.display_name)
	_emit_loadout()


func _finish_reload() -> void:
	var weapon := _current_weapon()
	_reload_timer = -1.0
	if weapon == null:
		return
	_ammo_in_mag[_active_slot] = weapon.magazine_size
	if _weapon_vm:
		_weapon_vm.set_reloading(false)
	_emit_loadout()


func _cycle_slot(direction: int = 1) -> void:
	if _loadout.is_empty():
		return
	if _is_reloading():
		# Swapping weapons cancels the in-flight reload without refilling.
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_active_slot = (_active_slot + direction) % _loadout.size()
	if _active_slot < 0:
		_active_slot += _loadout.size()
	_apply_active_weapon()
	SignalBus.ai_log_message.emit("[OVERRIDE] Equipping %s" % _current_weapon().display_name)
	_emit_loadout()


func _select_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _loadout.size() or slot_idx == _active_slot:
		return
	if _is_reloading():
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_active_slot = slot_idx
	_apply_active_weapon()
	SignalBus.ai_log_message.emit("[OVERRIDE] Equipping %s" % _current_weapon().display_name)
	_emit_loadout()


func _is_any_overlay_open() -> bool:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("is_overlay_open"):
		return bool(scene.call("is_overlay_open"))
	if get_parent() != null and get_parent().has_method("is_overlay_open"):
		return bool(get_parent().call("is_overlay_open"))
	return false


func _apply_active_weapon() -> void:
	_fire_cd_timer = 0.0
	if _weapon_vm:
		_weapon_vm.set_weapon(_current_weapon())


func _emit_loadout() -> void:
	var names: Array[String] = []
	for weapon in _loadout:
		names.append(weapon.display_name)
	var weapon := _current_weapon()
	var element_name := "KINETIC"
	if weapon != null and weapon.element >= 0 and weapon.element < ProceduralWeaponData.ELEMENT_NAMES.size():
		element_name = ProceduralWeaponData.ELEMENT_NAMES[weapon.element]
	SignalBus.weapon_loadout_changed.emit(
		names,
		_active_slot,
		_ammo_in_mag[_active_slot] if not _ammo_in_mag.is_empty() else 0,
		weapon.magazine_size if weapon != null else 0,
		_is_reloading(),
		weapon.display_name if weapon != null else "",
		ProceduralWeaponData.rarity_name(weapon.rarity) if weapon != null else "",
		element_name
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))
		if _weapon_vm:
			_weapon_vm.add_sway(event.relative)

	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F2:
		if _outline_quad:
			_outline_quad.visible = not _outline_quad.visible
			SignalBus.ai_log_message.emit("[OVERRIDE] Ink outline pass: %s" % ("ON" if _outline_quad.visible else "OFF"))

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed("reload"):
			_start_reload()

	var overlay_open: bool = _is_any_overlay_open()
	var is_key_press: bool = event is InputEventKey and bool((event as InputEventKey).pressed) and not bool((event as InputEventKey).echo)
	var key_code: int = 0
	if is_key_press:
		var ke := event as InputEventKey
		key_code = ke.keycode if ke.keycode != 0 else ke.physical_keycode

	if not overlay_open:
		if event.is_action_pressed("weapon_wheel") or key_code == KEY_TAB:
			_cycle_slot(1)
		elif key_code >= KEY_1 and key_code <= KEY_4:
			_select_slot(key_code - KEY_1)

	if (event.is_action_pressed("interact") or key_code == KEY_E) and not overlay_open and _current_interactable != null:
		if _current_interactable.has_method("interact"):
			var res: Variant = _current_interactable.interact(self)
			var result_msg: String = str(res) if res != null else ""
			interaction_triggered.emit(_current_interactable, result_msg)
			if not result_msg.is_empty():
				SignalBus.ai_log_message.emit(result_msg)
			_refresh_prompt()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()

	if not overlay_open and (event.is_action_pressed("summon_vehicle") or key_code == KEY_V):
		_summon_hover_bike()

	if event.is_action_pressed("grapple") and _grapple_cd_timer <= 0.0:
		_try_grapple()

	if event.is_action_pressed("ordnance") and _ordnance_cd_timer <= 0.0:
		_ordnance_cd_timer = ordnance_cooldown
		SignalBus.ai_log_message.emit("[OVERRIDE] Ordnance stub triggered. Pretend something exploded expensively.")

	if event.is_action_pressed("repkit") and _repkit_cd_timer <= 0.0:
		_repkit_cd_timer = repkit_cooldown
		if health_component:
			health_component.current_health = minf(health_component.max_health, health_component.current_health + health_component.max_health * 0.4)
			_on_vitals_changed(0.0, 0.0)
		SignalBus.ai_log_message.emit("[OVERRIDE] Repkit injected. Chassis integrity reluctantly restored.")


func _physics_process(delta: float) -> void:
	_spawn_invuln_timer = maxf(0.0, _spawn_invuln_timer - delta)
	_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)
	_grapple_cd_timer = maxf(0.0, _grapple_cd_timer - delta)
	_ordnance_cd_timer = maxf(0.0, _ordnance_cd_timer - delta)
	_repkit_cd_timer = maxf(0.0, _repkit_cd_timer - delta)
	_tick_combat(delta)
	if camera != null:
		var target_fov := 48.0 if (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("alt_fire")) else 75.0
		camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("fire"):
		_try_fire()
	_emit_cooldowns()

	if _is_grappling:
		var to_target := _grapple_target - global_position
		if to_target.length() < 2.5 or Input.is_action_just_pressed("ui_accept"):
			_is_grappling = false
			velocity.y = maxf(velocity.y, jump_velocity * 0.85)
		else:
			velocity = to_target.normalized() * grapple_speed
		move_and_slide()
		_check_interactable()
		return

	if is_on_floor():
		_jumps_left = max_jumps
	else:
		velocity += get_gravity() * delta
		# Glide-pack: hold Jump while falling to slow descent
		if Input.is_action_pressed("ui_accept") and velocity.y < -glide_max_fall_speed:
			velocity.y = move_toward(velocity.y, -glide_max_fall_speed, 22.0 * delta)

	if Input.is_action_just_pressed("ui_accept") and _jumps_left > 0:
		velocity.y = jump_velocity
		_jumps_left -= 1

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0:
		_dash_dir = direction if direction != Vector3.ZERO else -transform.basis.z
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown
		SignalBus.ai_log_message.emit("[OVERRIDE] Vector dash engaged. Warranty voided.")

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_dir.x * dash_speed
		velocity.z = _dash_dir.z * dash_speed
	else:
		var current_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
		if direction:
			velocity.x = direction.x * current_speed
			velocity.z = direction.z * current_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, current_speed)
			velocity.z = move_toward(velocity.z, 0.0, current_speed)

	move_and_slide()
	_check_interactable()


func _summon_hover_bike() -> void:
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	if _spawned_bike == null or not is_instance_valid(_spawned_bike):
		_spawned_bike = HOVER_BIKE_SCENE.instantiate() as Node3D
		_spawned_bike.name = "SummonedHoverBike"
		host.add_child(_spawned_bike)
	var forward := -transform.basis.z
	var target_xz := global_position + forward * 4.0
	var spawn_y := global_position.y
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(target_xz.x, global_position.y + 4.0, target_xz.z),
			Vector3(target_xz.x, global_position.y - 10.0, target_xz.z)
		)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			spawn_y = float(hit.get("position").y) + 0.8
	_spawned_bike.global_position = Vector3(target_xz.x, spawn_y, target_xz.z)
	_spawned_bike.rotation = Vector3(0.0, rotation.y, 0.0)
	SignalBus.ai_log_message.emit("[OVERRIDE] Hover-bike summoned. Press E to mount.")


func _try_grapple() -> void:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * grapple_range)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	if collider is Node and (collider as Node).is_in_group("grapple_point"):
		_is_grappling = true
		_grapple_target = hit.get("position")
		_grapple_cd_timer = grapple_cooldown
		SignalBus.ai_log_message.emit("[OVERRIDE] Grapple latched onto OmniSynergy pylon. Whee.")


func _emit_cooldowns() -> void:
	SignalBus.player_ability_cooldowns_changed.emit(
		_dash_cd_timer, dash_cooldown,
		_grapple_cd_timer, grapple_cooldown,
		_ordnance_cd_timer, ordnance_cooldown,
		_repkit_cd_timer, repkit_cooldown
	)


func get_active_weapon() -> ProceduralWeaponData:
	return _current_weapon()


func pickup_procedural_weapon(weapon: ProceduralWeaponData) -> void:
	if weapon == null:
		return
	if _loadout.is_empty():
		_loadout.append(weapon)
		_ammo_in_mag.append(weapon.magazine_size)
		_active_slot = 0
	else:
		_loadout[_active_slot] = weapon
		_ammo_in_mag[_active_slot] = weapon.magazine_size
	if _is_reloading():
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_apply_active_weapon()
	_emit_loadout()


func pickup_weapon(weapon: WeaponData) -> void:
	if weapon_controller:
		weapon_controller.add_weapon(weapon)


func reset_spawn_invulnerability(duration: float = 3.0) -> void:
	_spawn_invuln_timer = maxf(_spawn_invuln_timer, duration)


func receive_damage(amount: float, element: WeaponData.Element = WeaponData.Element.KINETIC) -> void:
	if _spawn_invuln_timer > 0.0:
		return
	if health_component:
		# The player's $HealthComponent is the legacy scripts/health_component.gd
		# (4-arg apply_damage, WeaponData.Element enum); RADIATION has no legacy
		# counterpart, so clamp to the representable range.
		health_component.apply_damage(amount, clampi(int(element), 0, 4) as WeaponData.Element, false, Vector3.ZERO)


func _on_vitals_changed(_c: float, _m: float) -> void:
	if health_component:
		player_stats_changed.emit(
			health_component.current_health,
			health_component.max_health,
			health_component.current_shield,
			health_component.max_shield
		)
		SignalBus.player_vitals_changed.emit(
			health_component.current_health,
			health_component.max_health,
			health_component.current_shield,
			health_component.max_shield
		)


func _check_interactable() -> void:
	var detected: Node = null
	var best_dist: float = 5.5
	var my_pos := global_position

	var groups := ["hover_bike", "loot_crate", "governor_npc", "interactables"]
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			if n == self or not n.visible:
				continue
			var d := my_pos.distance_to((n as Node3D).global_position)
			if d <= best_dist:
				best_dist = d
				detected = n

	if detected == null and interact_ray != null and interact_ray.is_colliding():
		var node: Node = interact_ray.get_collider() as Node
		while node != null:
			if node.has_method("get_interaction_prompt") or node.has_method("interact"):
				detected = node
				break
			node = node.get_parent()

	if detected != _current_interactable:
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(false)
		_current_interactable = detected
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(true)
		_refresh_prompt()


func _refresh_prompt() -> void:
	if _current_interactable == null:
		interaction_prompt_changed.emit("")
		return
	if _current_interactable.is_in_group("hover_bike"):
		interaction_prompt_changed.emit("[E] RIDE HOVER BIKE")
	elif _current_interactable.is_in_group("loot_crate") or _current_interactable.is_in_group("loot_crates"):
		interaction_prompt_changed.emit("[E] OPEN LOOT CRATE")
	elif _current_interactable.is_in_group("governor_npc") or _current_interactable.is_in_group("governors"):
		interaction_prompt_changed.emit("[E] TALK TO GOVERNOR")
	elif _current_interactable.has_method("get_interaction_prompt"):
		interaction_prompt_changed.emit(_current_interactable.get_interaction_prompt())
	else:
		interaction_prompt_changed.emit("")
