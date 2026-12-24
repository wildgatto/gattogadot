class_name HoverBike
extends CharacterBody3D

## T10/M11: Summonable hover-bike with raycast hover suspension, camera switch,
## mount/dismount (E), and 4 upgradeable modules:
## - Turbo Boost (Shift): speed burst + GPUParticles3D plasma trail + FOV kick
## - Jump Thrusters (Space): vertical impulse + ground dust blast
## - Ramming Energy Shield: animated hex-shield mesh + collision knockback/damage
## - Nose-Mounted Plasma Turret (LMB): projectile/ray shot + dynamic muzzle lighting

@export var hover_height: float = 0.6
@export var hover_spring: float = 18.0
@export var cruise_speed: float = 22.0
@export var boost_speed: float = 36.0
@export var turn_speed: float = 2.4
@export var model_length: float = 2.4
@export var model_y_offset: float = 0.0
@export var model_yaw_offset_deg: float = 0.0

@onready var bike_camera: Camera3D = $Camera3D
@onready var hover_ray: RayCast3D = $HoverRay

var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null
var _rider_collision_layer: int = 0
var _rider_collision_mask: int = 0
var _base_fov: float = 75.0
var _boost_energy: float = 100.0
var _jump_cooldown: float = 0.0
var _mount_cooldown: float = 0.0
var _shield_charge: float = 100.0
var _turret_cooldown: float = 0.0
var _muzzle_timer: float = 0.0

var _turbo_trail: GPUParticles3D = null
var _shield_mesh: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null

var tier_turbo_boost: int = 0
var tier_jump_thrusters: int = 0
var tier_ramming_shield: int = 0
var tier_plasma_turret: int = 0


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("hover_bike")
	add_to_group("interactables")
	if bike_camera != null:
		_base_fov = bike_camera.fov
	if get_node_or_null("VisualRoot") == null:
		var has_custom_model := not AssetResolver.list_models(AssetResolver.DIR_HOVER_BIKE).is_empty()
		var visual := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_HOVER_BIKE,
			func() -> Node3D: return StylizedMeshFactory.build_hover_bike(StylizedMeshFactory.SUBVERTED_CYAN),
			model_length,
			StylizedMeshFactory.SUBVERTED_CYAN,
			true
		)
		visual.name = "VisualRoot"
		if has_custom_model:
			_hide_procedural_fallbacks()
			visual.position.y += model_y_offset
			visual.rotation_degrees.y = model_yaw_offset_deg
			_ensure_underglow()
		add_child(visual)
	_build_m11_modules()
	_ensure_proximity_area()
	sync_upgrades_from_save()


func _ensure_proximity_area() -> void:
	if get_node_or_null("ProximityArea") != null:
		return
	var area := Area3D.new()
	area.name = "ProximityArea"
	area.collision_layer = 0
	area.collision_mask = 1
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 4.5
	col.shape = sphere
	col.position = Vector3(0.0, 0.8, 0.0)
	area.add_child(col)
	add_child(area)


func sync_upgrades_from_save(save_mgr: Node = null) -> void:
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("get_hover_bike_tier"):
		return
	tier_turbo_boost = int(sm.call("get_hover_bike_tier", "turbo_boost"))
	tier_jump_thrusters = int(sm.call("get_hover_bike_tier", "jump_thrusters"))
	tier_ramming_shield = int(sm.call("get_hover_bike_tier", "ramming_shield"))
	tier_plasma_turret = int(sm.call("get_hover_bike_tier", "plasma_turret"))
	if _shield_mesh != null:
		_shield_mesh.visible = tier_ramming_shield > 0


func _build_m11_modules() -> void:
	_turbo_trail = GPUParticles3D.new()
	_turbo_trail.name = "TurboPlasmaTrail"
	_turbo_trail.position = Vector3(0.0, 0.35, 1.35)
	_turbo_trail.amount = 32
	_turbo_trail.lifetime = 0.45
	_turbo_trail.emitting = false
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 0.0, 1.0)
	pmat.spread = 10.0
	pmat.initial_velocity_min = 6.0
	pmat.initial_velocity_max = 12.0
	pmat.gravity = Vector3.ZERO
	_turbo_trail.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.18, 0.92, 1.0)
	qm.emission_enabled = true
	qm.emission = Color(0.18, 0.92, 1.0)
	qm.emission_energy_multiplier = 2.8
	q.material = qm
	_turbo_trail.draw_pass_1 = q
	add_child(_turbo_trail)

	_shield_mesh = MeshInstance3D.new()
	_shield_mesh.name = "RammingHexShield"
	var sphere := SphereMesh.new()
	sphere.radius = 1.65
	sphere.height = 1.9
	_shield_mesh.mesh = sphere
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.18, 0.92, 1.0, 0.22)
	smat.emission_enabled = true
	smat.emission = Color(0.18, 0.92, 1.0)
	smat.emission_energy_multiplier = 1.5
	_shield_mesh.material_override = smat
	_shield_mesh.visible = false
	add_child(_shield_mesh)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "TurretMuzzleLight"
	_muzzle_light.position = Vector3(0.0, 0.55, -1.65)
	_muzzle_light.light_color = Color(0.32, 0.88, 1.0)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 6.5
	add_child(_muzzle_light)


func _hide_procedural_fallbacks() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			mi.visible = false
			mi.queue_free()


func _ensure_underglow() -> void:
	if get_node_or_null("UnderglowLight") != null:
		return
	var glow := OmniLight3D.new()
	glow.name = "UnderglowLight"
	glow.light_color = Color(0.15, 0.9, 1.0)
	glow.light_energy = 1.6
	glow.omni_range = 3.5
	glow.position = Vector3(0.0, 0.1, 0.0)
	add_child(glow)


func get_interaction_prompt() -> String:
	return "[E] Dismount Hover Bike" if _rider != null else "[E] Ride Hover Bike"


func get_interact_prompt() -> String:
	return get_interaction_prompt()


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	if _rider == null and actor is CharacterBody3D:
		_mount(actor as CharacterBody3D)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Hover-bike synced. Try not to void the hull warranty."
	elif _rider != null:
		if _mount_cooldown > 0.0:
			return ""
		_dismount()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Hover-bike parked."
	return ""


func _mount(actor: CharacterBody3D) -> void:
	sync_upgrades_from_save()
	_mount_cooldown = 0.35
	_rider = actor
	_rider_collision_layer = _rider.collision_layer
	_rider_collision_mask = _rider.collision_mask
	_rider.collision_layer = 0
	_rider.collision_mask = 0
	add_collision_exception_with(_rider)
	if hover_ray != null:
		hover_ray.add_exception(_rider)
	velocity = Vector3.ZERO
	_rider.velocity = Vector3.ZERO
	_rider.set_physics_process(false)
	_rider.set_process_unhandled_input(false)
	_rider.visible = false
	_rider_camera = _rider.get_node_or_null("Head/Camera3D") as Camera3D
	if _rider_camera:
		_rider_camera.current = false
	if bike_camera:
		bike_camera.current = true


func _dismount() -> void:
	if _rider == null or _mount_cooldown > 0.0:
		return
	_rider.global_position = global_position + transform.basis.x * 2.4 + Vector3(0.0, 0.6, 0.0)
	_rider.collision_layer = _rider_collision_layer
	_rider.collision_mask = _rider_collision_mask
	remove_collision_exception_with(_rider)
	if hover_ray != null:
		hover_ray.remove_exception(_rider)
	_rider.visible = true
	_rider.set_physics_process(true)
	_rider.set_process_unhandled_input(true)
	if bike_camera:
		bike_camera.current = false
		bike_camera.fov = _base_fov
	if _rider_camera:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null
	if _turbo_trail != null:
		_turbo_trail.emitting = false
	_push_vehicle_hud(false)


func _unhandled_input(event: InputEvent) -> void:
	if _rider != null and event.is_action_pressed("interact"):
		if _mount_cooldown > 0.0:
			get_viewport().set_input_as_handled()
			return
		_dismount()
		get_viewport().set_input_as_handled()


func _fire_plasma_turret() -> void:
	if tier_plasma_turret <= 0 or _turret_cooldown > 0.0:
		return
	_turret_cooldown = maxf(0.14, 0.36 - tier_plasma_turret * 0.04)
	_muzzle_timer = 0.09
	if _muzzle_light != null:
		_muzzle_light.light_energy = 4.5


func _trigger_jump_thruster() -> void:
	if _jump_cooldown > 0.0:
		return
	velocity.y = 10.5 + tier_jump_thrusters * 2.5
	_jump_cooldown = maxf(1.2, 2.5 - tier_jump_thrusters * 0.25)
	var dust := GPUParticles3D.new()
	dust.one_shot = true
	dust.amount = 16
	dust.lifetime = 0.5
	dust.position = global_position + Vector3(0.0, 0.1, 0.0)
	if get_parent() != null:
		get_parent().add_child(dust)
		get_tree().create_timer(0.8).timeout.connect(func() -> void:
			if is_instance_valid(dust):
				dust.queue_free()
		)


func _push_vehicle_hud(show: bool) -> void:
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_vehicle_hud"):
		hud.call("update_vehicle_hud", show, _boost_energy, maxf(0.0, 100.0 - _jump_cooldown * 35.0), _shield_charge)


func _apply_visual_bank(target_bank: float, delta: float, rate: float) -> void:
	var weight := minf(delta * rate, 1.0)
	var visual_root := get_node_or_null("VisualRoot") as Node3D
	if visual_root != null:
		visual_root.rotation.z = lerp_angle(visual_root.rotation.z, target_bank, weight)
	var chassis := get_node_or_null("Chassis") as Node3D
	if chassis != null:
		chassis.rotation.z = lerp_angle(chassis.rotation.z, target_bank, weight)
	var neon_trim := get_node_or_null("NeonTrim") as Node3D
	if neon_trim != null:
		neon_trim.rotation.z = lerp_angle(neon_trim.rotation.z, target_bank, weight)


func _physics_process(delta: float) -> void:
	rotation.x = 0.0
	rotation.z = 0.0
	_mount_cooldown = maxf(0.0, _mount_cooldown - delta)
	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	_turret_cooldown = maxf(0.0, _turret_cooldown - delta)
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		if _muzzle_light != null:
			_muzzle_light.light_energy = 4.5 * (_muzzle_timer / 0.09)
	elif _muzzle_light != null:
		_muzzle_light.light_energy = 0.0

	# Raycast hover suspension
	if hover_ray and hover_ray.is_colliding():
		var ground_y := hover_ray.get_collision_point().y
		var target_y := ground_y + hover_height
		var err := target_y - global_position.y
		velocity.y = clampf(err * hover_spring, -12.0, 12.0)
	else:
		velocity.y -= 18.0 * delta

	if _rider != null:
		var throttle := Input.get_axis("move_back", "move_forward")
		var steer := Input.get_axis("move_right", "move_left")
		rotate_y(steer * turn_speed * delta)
		# Subtle banking tilt on visual meshes only so HoverRay and Camera3D stay upright
		var target_bank := steer * deg_to_rad(14.0)
		_apply_visual_bank(target_bank, delta, 8.0)
		var wants_boost := Input.is_action_pressed("sprint") and _boost_energy > 4.0
		var turbo_bonus := tier_turbo_boost * 4.5
		var speed := (boost_speed + turbo_bonus) if wants_boost else cruise_speed
		if wants_boost:
			_boost_energy = maxf(0.0, _boost_energy - (28.0 - tier_turbo_boost * 3.0) * delta)
		else:
			_boost_energy = minf(100.0, _boost_energy + 18.0 * delta)
		if _turbo_trail != null:
			_turbo_trail.emitting = wants_boost
		if bike_camera != null:
			var target_fov := _base_fov + (12.0 + tier_turbo_boost * 1.5 if wants_boost else 0.0)
			bike_camera.fov = move_toward(bike_camera.fov, target_fov, 45.0 * delta)
		if Input.is_action_just_pressed("ui_accept"):
			_trigger_jump_thruster()
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_fire_plasma_turret()
		if _shield_mesh != null:
			_shield_mesh.visible = tier_ramming_shield > 0
			_shield_mesh.rotate_y(delta * 1.6)
		var fwd := -transform.basis.z * (throttle * speed)
		velocity.x = move_toward(velocity.x, fwd.x, 38.0 * delta)
		velocity.z = move_toward(velocity.z, fwd.z, 38.0 * delta)
		_rider.global_position = global_position
		_push_vehicle_hud(true)
	else:
		_apply_visual_bank(0.0, delta, 6.0)
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
		if _turbo_trail != null:
			_turbo_trail.emitting = false

	move_and_slide()

	# Keep the bike inside playable terrain bounds and recover from void falloff
	const MAP_BOUND := 285.0
	if global_position.x > MAP_BOUND:
		global_position.x = MAP_BOUND
		if velocity.x > 0.0:
			velocity.x = 0.0
	elif global_position.x < -MAP_BOUND:
		global_position.x = -MAP_BOUND
		if velocity.x < 0.0:
			velocity.x = 0.0

	if global_position.z > MAP_BOUND:
		global_position.z = MAP_BOUND
		if velocity.z > 0.0:
			velocity.z = 0.0
	elif global_position.z < -MAP_BOUND:
		global_position.z = -MAP_BOUND
		if velocity.z < 0.0:
			velocity.z = 0.0

	if global_position.y < -20.0:
		global_position = Vector3(clampf(global_position.x, -260.0, 260.0), 8.0, clampf(global_position.z, -260.0, 260.0))
		velocity = Vector3.ZERO
	if _rider != null:
		_rider.global_position = global_position

	# Ramming Energy Shield high-speed collision damage & knockback
	if _rider != null and tier_ramming_shield > 0 and velocity.length() > 16.0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var body := col.get_collider()
			if body is Node and body.is_in_group("enemies"):
				var dmg := 24.0 + tier_ramming_shield * 12.0
				var hc: Node = body.get_node_or_null("HealthComponent")
				if hc != null and hc.has_method("apply_damage"):
					hc.call("apply_damage", dmg, DamageTypes.Element.SHOCK)
				if body is CharacterBody3D:
					(body as CharacterBody3D).velocity += (-col.get_normal() * 14.0 + Vector3.UP * 5.0)
				_shield_charge = maxf(0.0, _shield_charge - 18.0)
