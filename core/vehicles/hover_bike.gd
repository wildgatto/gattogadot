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

const FP_CAM_POS: Vector3 = Vector3(0.0, 1.38, 0.28)
const FP_CAM_FOV: float = 78.0
const FREELOOK_SENSITIVITY: float = 0.0028
const MAX_LOOK_YAW_DEG: float = 35.0
const MAX_LOOK_PITCH_DEG: float = 15.0
const MAX_BANK_DEG: float = 8.5
const MAX_PITCH_LEAN_DEG: float = 4.5
const STEER_ACCEL_RATE: float = 9.5
const STEER_CENTER_RATE: float = 12.0
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

@onready var bike_camera: Camera3D = $Camera3D
@onready var hover_ray: RayCast3D = $HoverRay

var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null
var _rider_collision_layer: int = 0
var _rider_collision_mask: int = 0
var _base_fov: float = FP_CAM_FOV
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _pulse_time: float = 0.0
var _boost_energy: float = 100.0
var _jump_cooldown: float = 0.0
var _mount_cooldown: float = 0.0
var _shield_charge: float = 100.0
var _turret_cooldown: float = 0.0
var _muzzle_timer: float = 0.0
var _airtime_sec: float = 0.0
var _steer_smoothed: float = 0.0
var _prev_forward_speed: float = 0.0
var _visual_pitch: float = 0.0

var _turbo_trail: GPUParticles3D = null
var _shield_mesh: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null
var _cockpit_rig: Node3D = null
var _dash_bar_mat: StandardMaterial3D = null
var _headlight_spot: SpotLight3D = null
var _headlight_lens_mat: StandardMaterial3D = null
var _has_custom_model: bool = false

var tier_turbo_boost: int = 0
var tier_jump_thrusters: int = 0
var tier_ramming_shield: int = 0
var tier_plasma_turret: int = 0


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("hover_bike")
	add_to_group("interactables")
	if bike_camera != null:
		bike_camera.position = FP_CAM_POS
		bike_camera.rotation = Vector3.ZERO
		bike_camera.fov = FP_CAM_FOV
		_base_fov = FP_CAM_FOV
	var visual_root := get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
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
			_has_custom_model = true
			_hide_procedural_fallbacks()
			visual.position.y += model_y_offset
			visual.rotation_degrees.y = model_yaw_offset_deg
			_ensure_underglow()
		add_child(visual)
		visual_root = visual
	if visual_root != null and is_zero_approx(model_yaw_offset_deg):
		var bounds_state := {"has_aabb": false, "aabb": AABB()}
		for child in visual_root.get_children():
			_accumulate_mesh_aabb(child, Transform3D.IDENTITY, bounds_state)
		if bool(bounds_state["has_aabb"]):
			var bounds: AABB = bounds_state["aabb"]
			if bounds.size.x > bounds.size.z:
				visual_root.rotation_degrees.y = 90.0
	_build_cockpit_rig()
	_build_m11_modules()
	_build_headlights()
	_ensure_proximity_area()
	sync_upgrades_from_save()
	_sync_night_lights_from_manager()


func _accumulate_mesh_aabb(node: Node, parent_xform: Transform3D, state: Dictionary) -> void:
	var local_xform := parent_xform
	if node is Node3D:
		local_xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var mesh_aabb := local_xform * mi.get_aabb()
			if not bool(state["has_aabb"]):
				state["aabb"] = mesh_aabb
				state["has_aabb"] = true
			else:
				state["aabb"] = (state["aabb"] as AABB).merge(mesh_aabb)
	for child in node.get_children():
		_accumulate_mesh_aabb(child, local_xform, state)


func _build_cockpit_rig() -> void:
	var existing := get_node_or_null("CockpitRig") as Node3D
	if existing != null:
		_cockpit_rig = existing
		_cockpit_rig.visible = _rider != null
		return
	var rig := Node3D.new()
	rig.name = "CockpitRig"
	rig.visible = false

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.09, 0.11, 0.15)
	frame_mat.metallic = 0.75
	frame_mat.roughness = 0.34

	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color(0.04, 0.05, 0.07)
	grip_mat.roughness = 0.85

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.15, 0.9, 1.0)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(0.15, 0.9, 1.0)
	trim_mat.emission_energy_multiplier = 1.8

	_dash_bar_mat = StandardMaterial3D.new()
	_dash_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dash_bar_mat.albedo_color = Color(0.15, 0.92, 1.0)
	_dash_bar_mat.emission_enabled = true
	_dash_bar_mat.emission = Color(0.15, 0.92, 1.0)
	_dash_bar_mat.emission_energy_multiplier = 2.4

	var visor_mat := StandardMaterial3D.new()
	visor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor_mat.albedo_color = Color(0.12, 0.85, 1.0, 0.12)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.12, 0.85, 1.0)
	visor_mat.emission_energy_multiplier = 0.55
	visor_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Center console housing
	var console := MeshInstance3D.new()
	console.name = "DashConsole"
	var console_mesh := BoxMesh.new()
	console_mesh.size = Vector3(0.46, 0.09, 0.16)
	console.mesh = console_mesh
	console.material_override = frame_mat
	console.position = Vector3(0.0, 1.08, -0.32)
	console.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	rig.add_child(console)

	# Glowing cyan dash energy bar (pulses and scales with boost energy)
	var dash_bar := MeshInstance3D.new()
	dash_bar.name = "DashEnergyBar"
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.36, 0.022, 0.016)
	dash_bar.mesh = bar_mesh
	dash_bar.material_override = _dash_bar_mat
	dash_bar.position = Vector3(0.0, 1.115, -0.255)
	dash_bar.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	rig.add_child(dash_bar)

	# Subtle translucent holographic visor pane above the console
	var visor := MeshInstance3D.new()
	visor.name = "HoloVisor"
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.48, 0.13, 0.008)
	visor.mesh = visor_mesh
	visor.material_override = visor_mat
	visor.position = Vector3(0.0, 1.19, -0.34)
	visor.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	rig.add_child(visor)

	# Left & right angled handlebar arms and grips
	for side in [-1.0, 1.0]:
		var side_name := "Left" if side < 0.0 else "Right"
		var arm := MeshInstance3D.new()
		arm.name = "%sHandlebarArm" % side_name
		var arm_mesh := BoxMesh.new()
		arm_mesh.size = Vector3(0.24, 0.036, 0.042)
		arm.mesh = arm_mesh
		arm.material_override = frame_mat
		arm.position = Vector3(side * 0.25, 1.055, -0.26)
		arm.rotation_degrees = Vector3(0.0, side * -18.0, side * -10.0)
		rig.add_child(arm)

		var grip := MeshInstance3D.new()
		grip.name = "%sGrip" % side_name
		var grip_mesh := CylinderMesh.new()
		grip_mesh.top_radius = 0.024
		grip_mesh.bottom_radius = 0.026
		grip_mesh.height = 0.18
		grip.mesh = grip_mesh
		grip.material_override = grip_mat
		grip.position = Vector3(side * 0.37, 1.045, -0.19)
		grip.rotation_degrees = Vector3(0.0, side * -26.0, 90.0 + side * -10.0)
		rig.add_child(grip)

		# Twin forward fork fins visible past the dash
		var fin := MeshInstance3D.new()
		fin.name = "%sForkFin" % side_name
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.055, 0.09, 0.92)
		fin.mesh = fin_mesh
		fin.material_override = frame_mat
		fin.position = Vector3(side * 0.29, 0.96, -0.82)
		fin.rotation_degrees = Vector3(-4.0, side * 5.0, side * -8.0)
		rig.add_child(fin)

		var fin_strip := MeshInstance3D.new()
		fin_strip.name = "%sForkFinStrip" % side_name
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(0.016, 0.018, 0.84)
		fin_strip.mesh = strip_mesh
		fin_strip.material_override = trim_mat
		fin_strip.position = Vector3(side * 0.275, 1.01, -0.82)
		fin_strip.rotation_degrees = Vector3(-4.0, side * 5.0, side * -8.0)
		rig.add_child(fin_strip)

	add_child(rig)
	_cockpit_rig = rig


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


func _build_headlights() -> void:
	_headlight_lens_mat = StandardMaterial3D.new()
	_headlight_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_lens_mat.albedo_color = Color(0.86, 0.96, 1.0)
	_headlight_lens_mat.emission_enabled = true
	_headlight_lens_mat.emission = Color(0.75, 0.94, 1.0)
	_headlight_lens_mat.emission_energy_multiplier = 1.2

	var lens := MeshInstance3D.new()
	lens.name = "HeadlightLens"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.46, 0.10, 0.06)
	bm.material = _headlight_lens_mat
	lens.mesh = bm
	lens.position = Vector3(0.0, 0.72, -1.24)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.visible = not _has_custom_model
	add_child(lens)

	_headlight_spot = SpotLight3D.new()
	_headlight_spot.name = "HeadlightSpot"
	_headlight_spot.position = Vector3(0.0, 0.76, -1.28)
	_headlight_spot.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
	_headlight_spot.light_color = Color(0.88, 0.95, 1.0)
	_headlight_spot.light_energy = 5.5
	_headlight_spot.spot_range = 42.0
	_headlight_spot.spot_angle = 36.0
	_headlight_spot.spot_attenuation = 1.25
	_headlight_spot.shadow_enabled = CombatJuice.is_high_quality()
	_headlight_spot.visible = false
	add_child(_headlight_spot)


func _sync_night_lights_from_manager() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var mgr := get_tree().get_first_node_in_group("atmosphere_weather_manager")
	if mgr != null and mgr.has_method("is_night"):
		var active_night := bool(mgr.call("is_night"))
		if mgr.has_method("is_suspended") and bool(mgr.call("is_suspended")):
			active_night = false
		set_night_lights(active_night, CombatJuice.is_high_quality())


func set_night_lights(is_night: bool, is_high_quality: bool) -> void:
	if _headlight_lens_mat != null:
		_headlight_lens_mat.emission_energy_multiplier = 4.2 if is_night else 0.9
	if _headlight_spot != null:
		_headlight_spot.shadow_enabled = is_high_quality
		_headlight_spot.visible = is_night and is_high_quality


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
	_rider.global_position = global_position
	_rider.global_rotation.y = global_rotation.y
	_rider_camera = _rider.get_node_or_null("Head/Camera3D") as Camera3D
	if _rider_camera:
		_rider_camera.current = false
	_look_yaw = 0.0
	_look_pitch = 0.0
	if bike_camera:
		bike_camera.position = FP_CAM_POS
		bike_camera.rotation = Vector3.ZERO
		bike_camera.fov = _base_fov
		bike_camera.current = true
	if _cockpit_rig != null:
		_cockpit_rig.visible = true


func _find_safe_dismount_position() -> Vector3:
	var fallback := global_position + transform.basis.x * 2.4 + Vector3(0.0, 0.9, 0.0)
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return fallback
	var space := get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	if _rider != null and is_instance_valid(_rider):
		exclude_rids.append(_rider.get_rid())
	var candidates: Array[Vector3] = [
		transform.basis.x * 2.6,
		-transform.basis.x * 2.6,
		(transform.basis.x * 2.2 + transform.basis.z * 2.0),
		(-transform.basis.x * 2.2 + transform.basis.z * 2.0),
		transform.basis.z * 3.0,
		-transform.basis.z * 3.0,
	]
	var origin := global_position + Vector3(0.0, 1.0, 0.0)
	for off in candidates:
		var cand_pos := origin + off
		var side_q := PhysicsRayQueryParameters3D.create(origin, cand_pos, 1)
		side_q.exclude = exclude_rids
		if not space.intersect_ray(side_q).is_empty():
			continue
		var ground_q := PhysicsRayQueryParameters3D.create(cand_pos + Vector3(0.0, 2.5, 0.0), cand_pos + Vector3(0.0, -8.0, 0.0), 1)
		ground_q.exclude = exclude_rids
		var g_hit := space.intersect_ray(ground_q)
		var exit_y := float((g_hit.get("position") as Vector3).y) + 1.05 if not g_hit.is_empty() else maxf(global_position.y + 0.5, 1.05)
		return Vector3(cand_pos.x, exit_y, cand_pos.z)
	return global_position + Vector3(0.0, 2.1, 0.0)


func _dismount() -> void:
	if _rider == null or _mount_cooldown > 0.0:
		return
	if is_inside_tree() and _rider.is_inside_tree():
		_rider.global_position = _find_safe_dismount_position()
		_rider.velocity = Vector3.ZERO
	_steer_smoothed = 0.0
	_visual_pitch = 0.0
	_rider.collision_layer = _rider_collision_layer
	_rider.collision_mask = _rider_collision_mask
	remove_collision_exception_with(_rider)
	if hover_ray != null:
		hover_ray.remove_exception(_rider)
	_rider.visible = true
	_rider.set_physics_process(true)
	_rider.set_process_unhandled_input(true)
	_look_yaw = 0.0
	_look_pitch = 0.0
	if bike_camera:
		bike_camera.rotation = Vector3.ZERO
		bike_camera.current = false
		bike_camera.fov = _base_fov
	if _cockpit_rig != null:
		_cockpit_rig.visible = false
	if _rider_camera:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null
	if _turbo_trail != null:
		_turbo_trail.emitting = false
	_push_vehicle_hud(false)


func force_dismount() -> void:
	_mount_cooldown = 0.0
	_dismount()


func _unhandled_input(event: InputEvent) -> void:
	if _rider == null:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("gamepad_holo_cancel"):
		if _mount_cooldown > 0.0:
			get_viewport().set_input_as_handled()
			return
		_dismount()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_look_yaw = clampf(
			_look_yaw - motion.relative.x * FREELOOK_SENSITIVITY,
			deg_to_rad(-MAX_LOOK_YAW_DEG),
			deg_to_rad(MAX_LOOK_YAW_DEG)
		)
		_look_pitch = clampf(
			_look_pitch - motion.relative.y * FREELOOK_SENSITIVITY,
			deg_to_rad(-MAX_LOOK_PITCH_DEG),
			deg_to_rad(MAX_LOOK_PITCH_DEG)
		)


func _fire_plasma_turret() -> void:
	if tier_plasma_turret <= 0 or _turret_cooldown > 0.0 or not is_inside_tree():
		return
	_turret_cooldown = maxf(0.14, 0.36 - tier_plasma_turret * 0.04)
	_muzzle_timer = 0.09
	if _muzzle_light != null:
		_muzzle_light.light_energy = 4.5
	var plasma_range := 90.0
	var dmg := 18.0 + float(tier_plasma_turret) * 6.0
	var origin := bike_camera.global_position if (bike_camera != null and bike_camera.is_inside_tree()) else (global_position + Vector3(0.0, 1.35, 0.0))
	var forward := -bike_camera.global_transform.basis.z if (bike_camera != null and bike_camera.is_inside_tree()) else -global_transform.basis.z
	var target_pos := origin + forward * plasma_range
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(origin, target_pos)
		var exclude_rids: Array[RID] = [get_rid()]
		if _rider != null and is_instance_valid(_rider):
			exclude_rids.append(_rider.get_rid())
		query.exclude = exclude_rids
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target_pos = hit.get("position") as Vector3
			var node := hit.get("collider") as Node
			while node != null:
				if node == self or node == _rider:
					break
				if node.has_method("receive_hit"):
					node.call("receive_hit", dmg, DamageTypes.Element.SHOCK, false, target_pos)
					break
				if node.has_method("receive_damage"):
					node.call("receive_damage", dmg, DamageTypes.Element.SHOCK, global_position)
					break
				if node.has_method("take_damage"):
					node.call("take_damage", dmg)
					break
				node = node.get_parent()
	var muzzle_pos := _muzzle_light.global_position if (_muzzle_light != null and _muzzle_light.is_inside_tree()) else (origin + forward * 1.3)
	_spawn_plasma_tracer(muzzle_pos, target_pos, plasma_range)


func _spawn_plasma_tracer(start_pos: Vector3, end_pos: Vector3, max_range: float) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := end_pos - start_pos
	var length := clampf(diff.length(), 0.5, max_range)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.042
	cyl.bottom_radius = 0.042
	cyl.height = length
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.22, 0.94, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.22, 0.94, 1.0)
	mat.emission_energy_multiplier = 4.0
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (start_pos + end_pos) * 0.5
	if beam.is_inside_tree() and diff.length_squared() > 0.01:
		beam.look_at(end_pos, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(beam.queue_free)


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


func _apply_visual_lean(target_bank: float, target_pitch: float, delta: float, rate: float) -> void:
	var weight := 1.0 - exp(-rate * delta)
	var visual_root := get_node_or_null("VisualRoot") as Node3D
	if visual_root != null:
		visual_root.rotation.z = lerp_angle(visual_root.rotation.z, target_bank, weight)
		visual_root.rotation.x = lerp_angle(visual_root.rotation.x, target_pitch, weight)
	if _cockpit_rig != null:
		_cockpit_rig.rotation.z = lerp_angle(_cockpit_rig.rotation.z, target_bank * 0.6, weight)
		_cockpit_rig.rotation.x = lerp_angle(_cockpit_rig.rotation.x, target_pitch * 0.5, weight)
	var chassis := get_node_or_null("Chassis") as Node3D
	if chassis != null:
		chassis.rotation.z = lerp_angle(chassis.rotation.z, target_bank, weight)
		chassis.rotation.x = lerp_angle(chassis.rotation.x, target_pitch, weight)
	var neon_trim := get_node_or_null("NeonTrim") as Node3D
	if neon_trim != null:
		neon_trim.rotation.z = lerp_angle(neon_trim.rotation.z, target_bank, weight)
		neon_trim.rotation.x = lerp_angle(neon_trim.rotation.x, target_pitch, weight)


## Soft world/state boundary: gently clamps the vehicle back inside the active
## state's state_outline footprint. The player script owns the toast warning.
func _apply_soft_state_boundary(delta: float) -> void:
	var hub_id := USWorldMap.resolve_active_hub_id()
	if hub_id.is_empty() or not USWorldMap.state_has_footprint(hub_id):
		return
	var result := USWorldMap.evaluate_state_boundary(
		hub_id, Vector2(global_position.x, global_position.z), delta)
	if not bool(result.get("active", false)):
		return
	var correction: Vector2 = result.get("correction_xz", Vector2.ZERO)
	if correction == Vector2.ZERO:
		return
	global_position += Vector3(correction.x, 0.0, correction.y)
	var outward: Vector2 = result.get("outward_xz", Vector2.ZERO)
	var o := Vector3(outward.x, 0.0, outward.y)
	var outward_speed := velocity.dot(o)
	if outward_speed > 0.0:
		velocity -= o * outward_speed


func _physics_process(delta: float) -> void:
	_apply_soft_state_boundary(delta)
	if not is_inside_tree():
		return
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
		if _airtime_sec > 0.35 and _rider != null and get_tree() != null:
			var codex := get_tree().get_first_node_in_group("codex_achievements")
			if codex != null and codex.has_method("record_vehicle_airtime"):
				codex.call("record_vehicle_airtime", _airtime_sec)
		_airtime_sec = 0.0
		var ground_y := hover_ray.get_collision_point().y
		var target_y := ground_y + hover_height
		var err := target_y - global_position.y
		velocity.y = clampf(err * hover_spring, -12.0, 12.0)
	else:
		if _rider != null:
			_airtime_sec += delta
		velocity.y -= 18.0 * delta

	if _rider != null:
		var throttle := GamepadInputManagerScript.get_vehicle_throttle()
		var steer_input := GamepadInputManagerScript.get_vehicle_steer()
		var rstick := GamepadInputManagerScript.get_right_stick_vector()
		if rstick.length_squared() > 0.0:
			var y_sign := -1.0 if GamepadInputManagerScript.invert_y else 1.0
			_look_yaw = clampf(_look_yaw - rstick.x * GamepadInputManagerScript.gamepad_sensitivity * 0.7 * delta, deg_to_rad(-MAX_LOOK_YAW_DEG), deg_to_rad(MAX_LOOK_YAW_DEG))
			_look_pitch = clampf(_look_pitch - rstick.y * y_sign * GamepadInputManagerScript.gamepad_sensitivity * 0.55 * delta, deg_to_rad(-MAX_LOOK_PITCH_DEG), deg_to_rad(MAX_LOOK_PITCH_DEG))
		var steer_rate := STEER_ACCEL_RATE if absf(steer_input) > 0.01 else STEER_CENTER_RATE
		_steer_smoothed = lerpf(_steer_smoothed, steer_input, 1.0 - exp(-steer_rate * delta))
		rotate_y(_steer_smoothed * turn_speed * delta)
		# Subtle banking & pitch lean on visual meshes & cockpit only so HoverRay and Camera3D stay upright
		var forward_speed := velocity.dot(-transform.basis.z)
		var accel := (forward_speed - _prev_forward_speed) / maxf(delta, 0.001)
		_prev_forward_speed = forward_speed
		var speed_lean_scale := lerpf(0.65, 1.25, clampf(absf(forward_speed) / maxf(cruise_speed, 1.0), 0.0, 1.0))
		var target_bank := _steer_smoothed * deg_to_rad(MAX_BANK_DEG) * speed_lean_scale
		var target_pitch := clampf(-accel / 45.0, -1.0, 1.0) * deg_to_rad(MAX_PITCH_LEAN_DEG)
		_visual_pitch = lerpf(_visual_pitch, target_pitch, 1.0 - exp(-7.5 * delta))
		_apply_visual_lean(target_bank, _visual_pitch, delta, 9.0)
		if throttle > 0.05:
			var recenter_weight := minf(delta * 2.2 * throttle, 1.0)
			_look_yaw = lerpf(_look_yaw, 0.0, recenter_weight)
			_look_pitch = lerpf(_look_pitch, 0.0, recenter_weight)
		if bike_camera != null:
			bike_camera.rotation = Vector3(_look_pitch, _look_yaw, 0.0)
		_pulse_time += delta
		var energy_ratio := clampf(_boost_energy / 100.0, 0.0, 1.0)
		if _dash_bar_mat != null:
			var pulse := 0.85 + 0.15 * sin(_pulse_time * (3.0 + (1.0 - energy_ratio) * 5.0))
			var bar_color := Color(0.15, 0.92, 1.0).lerp(Color(1.0, 0.35, 0.25), clampf((0.35 - energy_ratio) / 0.35, 0.0, 1.0))
			_dash_bar_mat.albedo_color = bar_color
			_dash_bar_mat.emission = bar_color
			_dash_bar_mat.emission_energy_multiplier = (0.7 + 2.4 * energy_ratio) * pulse
		if _cockpit_rig != null:
			_cockpit_rig.visible = true
			var dash_bar := _cockpit_rig.get_node_or_null("DashEnergyBar") as Node3D
			if dash_bar != null:
				dash_bar.scale.x = maxf(0.05, energy_ratio)
		var wants_boost := Input.is_action_pressed("sprint") and _boost_energy > 4.0
		var turbo_bonus := tier_turbo_boost * 4.5
		var speed := (boost_speed + turbo_bonus) if wants_boost else cruise_speed
		if wants_boost:
			_boost_energy = maxf(0.0, _boost_energy - (28.0 - tier_turbo_boost * 3.0) * delta)
		else:
			var cd_mult := maxf(0.1, float(_rider.get_meta("cooldown_speed_mult", 1.0))) if _rider != null else 1.0
			_boost_energy = minf(100.0, _boost_energy + 18.0 * cd_mult * delta)
		if _turbo_trail != null:
			_turbo_trail.emitting = wants_boost
		if bike_camera != null:
			var target_fov := _base_fov + (12.0 + tier_turbo_boost * 1.5 if wants_boost else 0.0)
			bike_camera.fov = lerpf(bike_camera.fov, target_fov, 1.0 - exp(-8.0 * delta))
		if Input.is_action_just_pressed("ui_accept"):
			_trigger_jump_thruster()
		if Input.is_action_pressed("fire") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("gamepad_throw_gadget"):
			_fire_plasma_turret()
		if _shield_mesh != null:
			_shield_mesh.visible = tier_ramming_shield > 0
			_shield_mesh.rotate_y(delta * 1.6)
		var fwd := -transform.basis.z * (throttle * speed)
		velocity.x = move_toward(velocity.x, fwd.x, 38.0 * delta)
		velocity.z = move_toward(velocity.z, fwd.z, 38.0 * delta)
		if _rider.is_inside_tree():
			_rider.global_position = global_position
			_rider.global_rotation.y = global_rotation.y
		_push_vehicle_hud(true)
	else:
		_steer_smoothed = lerpf(_steer_smoothed, 0.0, 1.0 - exp(-STEER_CENTER_RATE * delta))
		_prev_forward_speed = velocity.dot(-transform.basis.z)
		_visual_pitch = lerpf(_visual_pitch, 0.0, 1.0 - exp(-6.0 * delta))
		_apply_visual_lean(0.0, 0.0, delta, 6.0)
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
	if _rider != null and _rider.is_inside_tree():
		_rider.global_position = global_position
		_rider.global_rotation.y = global_rotation.y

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
