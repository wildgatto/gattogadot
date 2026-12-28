class_name FrontierRover
extends CharacterBody3D

## Armored 4x4 Frontier Rover — heavy off-road sci-fi buggy with:
## - First-person cockpit POV (windshield frame struts + glowing dash bar)
## - Roof-mounted autocannon (LMB) with tracers & recoil
## - Heavy ramming knockback & damage against enemies
## - High hull durability
## - Auto-swap for models/vehicles/veh_frontier_rover.glb if present

signal hull_changed(current_hull: float, max_hull: float)
signal rover_destroyed()

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const MODEL_PATHS: Array[String] = [
	"res://models/vehicles/veh_frontier_rover.glb",
	"res://packs/base_campaign/assets/models/vehicles/veh_frontier_rover.glb",
	"res://packs/base_campaign/assets/models/vehicles/frontier_rover/veh_frontier_rover.glb",
]

const FP_CAM_POS: Vector3 = Vector3(0.0, 1.82, 0.35)
const FP_CAM_FOV: float = 76.0
const FREELOOK_SENSITIVITY: float = 0.0026
const MAX_LOOK_YAW_DEG: float = 42.0
const MAX_LOOK_PITCH_DEG: float = 18.0
const MAP_BOUND: float = 285.0
const STEER_ACCEL_RATE: float = 8.0
const STEER_CENTER_RATE: float = 11.0
const MAX_CHASSIS_ROLL_DEG: float = 4.2
const MAX_CHASSIS_PITCH_DEG: float = 3.2

@export var ride_height: float = 0.85
@export var hover_spring: float = 22.0
@export var cruise_speed: float = 18.0
@export var boost_speed: float = 28.0
@export var turn_speed: float = 2.05
@export var max_hull: float = 340.0
@export var autocannon_damage: float = 28.0
@export var autocannon_interval: float = 0.14
@export var autocannon_range: float = 95.0
@export var ram_speed_threshold: float = 9.5
@export var ram_damage: float = 48.0
@export var ram_knockback: float = 22.0
@export var model_length: float = 4.4

var current_hull: float = 340.0
var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null
var _rider_collision_layer: int = 0
var _rider_collision_mask: int = 0
var _base_fov: float = FP_CAM_FOV
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _mount_cooldown: float = 0.0
var _boost_energy: float = 100.0
var _cannon_cooldown: float = 0.0
var _muzzle_timer: float = 0.0
var _ram_cooldown: float = 0.0
var _pulse_time: float = 0.0
var _wheel_spin: float = 0.0
var _turret_recoil: float = 0.0
var _steer_smoothed: float = 0.0
var _prev_forward_speed: float = 0.0
var _visual_pitch: float = 0.0
var _visual_roll: float = 0.0

var _camera: Camera3D = null
var _ground_ray: RayCast3D = null
var _visual_root: Node3D = null
var _cockpit_rig: Node3D = null
var _dash_bar_mat: StandardMaterial3D = null
var _hull_bar_mesh: Node3D = null
var _turret_pivot: Node3D = null
var _turret_barrel: Node3D = null
var _muzzle_light: OmniLight3D = null
var _wheels: Array[Node3D] = []
var _front_wheel_pivots: Array[Node3D] = []
var _using_custom_glb: bool = false
var _headlight_spots: Array[SpotLight3D] = []
var _headlight_lens_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("frontier_rover")
	add_to_group("interactables")
	current_hull = max_hull
	_ensure_collision_and_nodes()
	_build_visuals()
	_build_headlights()
	_build_cockpit_rig()
	_ensure_proximity_area()
	_sync_night_lights_from_manager()


func _ensure_collision_and_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(2.35, 1.55, 4.4)
		col.shape = box
		col.position = Vector3(0.0, 0.78, 0.0)
		add_child(col)

	_ground_ray = get_node_or_null("GroundRay") as RayCast3D
	if _ground_ray == null:
		_ground_ray = RayCast3D.new()
		_ground_ray.name = "GroundRay"
		_ground_ray.position = Vector3(0.0, 0.6, 0.0)
		_ground_ray.target_position = Vector3(0.0, -4.5, 0.0)
		_ground_ray.enabled = true
		add_child(_ground_ray)

	_camera = get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		add_child(_camera)
	_camera.position = FP_CAM_POS
	_camera.rotation = Vector3.ZERO
	_camera.fov = FP_CAM_FOV
	_base_fov = FP_CAM_FOV


func _try_load_custom_glb() -> Node3D:
	for path in MODEL_PATHS:
		var global_path := ProjectSettings.globalize_path(path)
		if ResourceLoader.exists(path) or FileAccess.file_exists(global_path) or FileAccess.file_exists(path):
			var model := GLBModelLoader.load_glb(path)
			if model != null:
				GLBModelLoader.auto_scale_and_ground(model, 2.1)
				return model
	return null


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom := _try_load_custom_glb()
	if custom != null:
		_using_custom_glb = true
		custom.name = "FrontierRoverGLB"
		_visual_root.add_child(custom)
		_build_roof_autocannon()
		return

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = Color(0.18, 0.21, 0.25)
	armor_mat.metallic = 0.72
	armor_mat.roughness = 0.38

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.95, 0.56, 0.14)
	accent_mat.metallic = 0.35
	accent_mat.roughness = 0.42

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.06, 0.07, 0.09)
	dark_mat.roughness = 0.85

	var glow_amber := StandardMaterial3D.new()
	glow_amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_amber.albedo_color = Color(1.0, 0.72, 0.18)
	glow_amber.emission_enabled = true
	glow_amber.emission = Color(1.0, 0.68, 0.14)
	glow_amber.emission_energy_multiplier = 2.6

	var glow_cyan := StandardMaterial3D.new()
	glow_cyan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_cyan.albedo_color = Color(0.18, 0.90, 1.0)
	glow_cyan.emission_enabled = true
	glow_cyan.emission = Color(0.18, 0.90, 1.0)
	glow_cyan.emission_energy_multiplier = 2.4

	# Lower armored tub
	var chassis := MeshInstance3D.new()
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(2.05, 0.68, 4.15)
	cmesh.material = armor_mat
	chassis.mesh = cmesh
	chassis.position = Vector3(0.0, 0.72, 0.0)
	_visual_root.add_child(chassis)

	# Heavy angled front bull-bar ramming bumper
	var bumper := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(2.35, 0.48, 0.42)
	bmesh.material = accent_mat
	bumper.mesh = bmesh
	bumper.position = Vector3(0.0, 0.62, -2.18)
	bumper.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_visual_root.add_child(bumper)

	# Sloped armored hood
	var hood := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(1.88, 0.24, 1.45)
	hmesh.material = armor_mat
	hood.mesh = hmesh
	hood.position = Vector3(0.0, 1.12, -1.25)
	hood.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	_visual_root.add_child(hood)

	# Cab roof & rear roll-cage deck
	var roof := MeshInstance3D.new()
	var rmesh := BoxMesh.new()
	rmesh.size = Vector3(1.92, 0.16, 1.95)
	rmesh.material = armor_mat
	roof.mesh = rmesh
	roof.position = Vector3(0.0, 2.08, 0.28)
	_visual_root.add_child(roof)

	for sx in [-1.0, 1.0]:
		var rear_pillar := MeshInstance3D.new()
		var rpm := BoxMesh.new()
		rpm.size = Vector3(0.14, 1.02, 0.18)
		rpm.material = accent_mat
		rear_pillar.mesh = rpm
		rear_pillar.position = Vector3(sx * 0.88, 1.56, 1.14)
		_visual_root.add_child(rear_pillar)

		var a_pillar := MeshInstance3D.new()
		var apm := BoxMesh.new()
		apm.size = Vector3(0.12, 1.12, 0.12)
		apm.material = armor_mat
		a_pillar.mesh = apm
		a_pillar.position = Vector3(sx * 0.88, 1.58, -0.58)
		a_pillar.rotation_degrees = Vector3(-22.0, 0.0, 0.0)
		_visual_root.add_child(a_pillar)

		var headlight := MeshInstance3D.new()
		var hlm := BoxMesh.new()
		hlm.size = Vector3(0.36, 0.12, 0.08)
		hlm.material = glow_cyan
		headlight.mesh = hlm
		headlight.position = Vector3(sx * 0.68, 0.88, -2.1)
		_visual_root.add_child(headlight)

		var taillight := MeshInstance3D.new()
		var tlm := BoxMesh.new()
		tlm.size = Vector3(0.42, 0.12, 0.08)
		tlm.material = glow_amber
		taillight.mesh = tlm
		taillight.position = Vector3(sx * 0.68, 0.92, 2.09)
		_visual_root.add_child(taillight)

	# Roof LED floodlight bar
	var light_bar := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(1.5, 0.1, 0.12)
	lbm.material = glow_amber
	light_bar.mesh = lbm
	light_bar.position = Vector3(0.0, 2.18, -0.62)
	_visual_root.add_child(light_bar)

	# 4 oversized rugged off-road wheels
	_wheels.clear()
	_front_wheel_pivots.clear()
	var wheel_offsets := [
		{"pos": Vector3(-1.18, 0.56, -1.35), "front": true},
		{"pos": Vector3(1.18, 0.56, -1.35), "front": true},
		{"pos": Vector3(-1.18, 0.56, 1.32), "front": false},
		{"pos": Vector3(1.18, 0.56, 1.32), "front": false},
	]
	for wd in wheel_offsets:
		var pivot := Node3D.new()
		pivot.position = wd["pos"] as Vector3
		_visual_root.add_child(pivot)
		if bool(wd["front"]):
			_front_wheel_pivots.append(pivot)

		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.56
		cyl.bottom_radius = 0.56
		cyl.height = 0.44
		cyl.material = dark_mat
		wheel.mesh = cyl
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		pivot.add_child(wheel)
		_wheels.append(wheel)

		var hub := MeshInstance3D.new()
		var hcyl := CylinderMesh.new()
		hcyl.top_radius = 0.28
		hcyl.bottom_radius = 0.28
		hcyl.height = 0.47
		hcyl.material = accent_mat
		hub.mesh = hcyl
		wheel.add_child(hub)

	_build_roof_autocannon()


func _build_roof_autocannon() -> void:
	_turret_pivot = Node3D.new()
	_turret_pivot.name = "RoofAutocannon"
	_turret_pivot.position = Vector3(0.0, 2.28, 0.15)
	_visual_root.add_child(_turret_pivot)

	var gun_mat := StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.14, 0.16, 0.20)
	gun_mat.metallic = 0.85
	gun_mat.roughness = 0.28

	var base := MeshInstance3D.new()
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 0.28
	bmesh.bottom_radius = 0.34
	bmesh.height = 0.22
	bmesh.material = gun_mat
	base.mesh = bmesh
	_turret_pivot.add_child(base)

	_turret_barrel = Node3D.new()
	_turret_barrel.position = Vector3(0.0, 0.16, -0.45)
	_turret_pivot.add_child(_turret_barrel)

	var housing := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(0.28, 0.22, 0.72)
	hmesh.material = gun_mat
	housing.mesh = hmesh
	_turret_barrel.add_child(housing)

	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.065
	cyl.bottom_radius = 0.08
	cyl.height = 1.45
	cyl.material = gun_mat
	barrel.mesh = cyl
	barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	barrel.position = Vector3(0.0, 0.0, -0.95)
	_turret_barrel.add_child(barrel)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.0, 0.0, -1.75)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.22)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 8.0
	_turret_barrel.add_child(_muzzle_light)


func _build_headlights() -> void:
	_headlight_spots.clear()
	_headlight_lens_mat = StandardMaterial3D.new()
	_headlight_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_lens_mat.albedo_color = Color(0.92, 0.96, 1.0)
	_headlight_lens_mat.emission_enabled = true
	_headlight_lens_mat.emission = Color(0.84, 0.94, 1.0)
	_headlight_lens_mat.emission_energy_multiplier = 1.2

	for side_idx in range(2):
		var sx := -1.0 if side_idx == 0 else 1.0
		var lens := MeshInstance3D.new()
		lens.name = "RoverHeadlightLens_%d" % side_idx
		var lm := BoxMesh.new()
		lm.size = Vector3(0.38, 0.13, 0.09)
		lm.material = _headlight_lens_mat
		lens.mesh = lm
		lens.position = Vector3(sx * 0.68, 0.88, -2.13)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(lens)

		var spot := SpotLight3D.new()
		spot.name = "RoverHeadlightSpot_%d" % side_idx
		spot.position = Vector3(sx * 0.68, 0.90, -2.20)
		spot.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
		spot.light_color = Color(1.0, 0.95, 0.84)
		spot.light_energy = 5.2
		spot.spot_range = 48.0
		spot.spot_angle = 34.0
		spot.spot_attenuation = 1.2
		# Primary left beam casts shadows on High; right beam avoids double shadow cost.
		spot.shadow_enabled = (side_idx == 0) and CombatJuice.is_high_quality()
		spot.visible = false
		_visual_root.add_child(spot)
		_headlight_spots.append(spot)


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
		_headlight_lens_mat.emission_energy_multiplier = 4.6 if is_night else 1.0
	for i in range(_headlight_spots.size()):
		var spot := _headlight_spots[i]
		if spot != null and is_instance_valid(spot):
			spot.shadow_enabled = (i == 0) and is_high_quality
			spot.visible = is_night and is_high_quality


func _build_cockpit_rig() -> void:
	var rig := Node3D.new()
	rig.name = "CockpitRig"
	rig.visible = false

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.08, 0.09, 0.12)
	frame_mat.metallic = 0.78
	frame_mat.roughness = 0.34

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.18, 0.72, 0.90, 0.08)
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_dash_bar_mat = StandardMaterial3D.new()
	_dash_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dash_bar_mat.albedo_color = Color(1.0, 0.74, 0.18)
	_dash_bar_mat.emission_enabled = true
	_dash_bar_mat.emission = Color(1.0, 0.74, 0.18)
	_dash_bar_mat.emission_energy_multiplier = 2.4

	# Armored dashboard cowl
	var dash := MeshInstance3D.new()
	var dmesh := BoxMesh.new()
	dmesh.size = Vector3(1.55, 0.18, 0.34)
	dmesh.material = frame_mat
	dash.mesh = dmesh
	dash.position = Vector3(0.0, 1.44, -0.35)
	dash.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	rig.add_child(dash)

	# Glowing hull/energy dash bar
	var bar := MeshInstance3D.new()
	bar.name = "DashEnergyBar"
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.76, 0.032, 0.022)
	bmesh.material = _dash_bar_mat
	bar.mesh = bmesh
	bar.position = Vector3(0.0, 1.525, -0.22)
	bar.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	rig.add_child(bar)
	_hull_bar_mesh = bar

	# Windshield frame: left/right A-pillars + top header + center roll-bar brace
	for side in [-1.0, 1.0]:
		var strut := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.075, 0.88, 0.09)
		sm.material = frame_mat
		strut.mesh = sm
		strut.position = Vector3(side * 0.72, 1.88, -0.38)
		strut.rotation_degrees = Vector3(-18.0, 0.0, side * 12.0)
		rig.add_child(strut)

	var top_bar := MeshInstance3D.new()
	var tbm := BoxMesh.new()
	tbm.size = Vector3(1.42, 0.075, 0.09)
	tbm.material = frame_mat
	top_bar.mesh = tbm
	top_bar.position = Vector3(0.0, 2.24, -0.24)
	rig.add_child(top_bar)

	var windshield := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(1.36, 0.76, 0.01)
	wm.material = glass_mat
	windshield.mesh = wm
	windshield.position = Vector3(0.0, 1.86, -0.38)
	windshield.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	rig.add_child(windshield)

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
	sphere.radius = 5.2
	col.shape = sphere
	col.position = Vector3(0.0, 1.0, 0.0)
	area.add_child(col)
	add_child(area)


func get_interaction_prompt() -> String:
	return "[E] Exit Frontier Rover" if _rider != null else "[E] Drive Frontier Rover"


func get_interact_prompt() -> String:
	return get_interaction_prompt()


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	if _rider == null and actor is CharacterBody3D:
		_mount(actor as CharacterBody3D)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Frontier Rover online. Roof autocannon armed [LMB]."
	elif _rider != null:
		if _mount_cooldown > 0.0:
			return ""
		_dismount()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Frontier Rover parked."
	return ""


func _mount(actor: CharacterBody3D) -> void:
	if not is_inside_tree() or not actor.is_inside_tree():
		return
	_mount_cooldown = 0.35
	_rider = actor
	_rider_collision_layer = _rider.collision_layer
	_rider_collision_mask = _rider.collision_mask
	_rider.collision_layer = 0
	_rider.collision_mask = 0
	add_collision_exception_with(_rider)
	if _ground_ray != null:
		_ground_ray.add_exception(_rider)
	velocity = Vector3.ZERO
	_rider.velocity = Vector3.ZERO
	_rider.set_physics_process(false)
	_rider.set_process_unhandled_input(false)
	_rider.visible = false
	_rider.global_position = global_position
	_rider.global_rotation.y = global_rotation.y
	_rider_camera = _rider.get_node_or_null("Head/Camera3D") as Camera3D
	if _rider_camera != null:
		_rider_camera.current = false
	_look_yaw = 0.0
	_look_pitch = 0.0
	if _camera != null:
		_camera.position = FP_CAM_POS
		_camera.rotation = Vector3.ZERO
		_camera.fov = _base_fov
		_camera.current = true
	if _cockpit_rig != null:
		_cockpit_rig.visible = true


func _find_safe_dismount_position() -> Vector3:
	var fallback := global_position + transform.basis.x * 2.8 + Vector3(0.0, 0.9, 0.0)
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return fallback
	var space := get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	if _rider != null and is_instance_valid(_rider):
		exclude_rids.append(_rider.get_rid())
	var candidates: Array[Vector3] = [
		transform.basis.x * 3.1,
		-transform.basis.x * 3.1,
		(transform.basis.x * 2.5 + transform.basis.z * 2.6),
		(-transform.basis.x * 2.5 + transform.basis.z * 2.6),
		transform.basis.z * 3.8,
		-transform.basis.z * 3.8,
	]
	var origin := global_position + Vector3(0.0, 1.1, 0.0)
	for off in candidates:
		var cand_pos := origin + off
		var side_q := PhysicsRayQueryParameters3D.create(origin, cand_pos, 1)
		side_q.exclude = exclude_rids
		if not space.intersect_ray(side_q).is_empty():
			continue
		var ground_q := PhysicsRayQueryParameters3D.create(cand_pos + Vector3(0.0, 2.5, 0.0), cand_pos + Vector3(0.0, -8.0, 0.0), 1)
		ground_q.exclude = exclude_rids
		var g_hit := space.intersect_ray(ground_q)
		var exit_y := float((g_hit.get("position") as Vector3).y) + 1.05 if not g_hit.is_empty() else maxf(global_position.y + 0.6, 1.05)
		return Vector3(cand_pos.x, exit_y, cand_pos.z)
	return global_position + Vector3(0.0, 2.6, 0.0)


func _dismount() -> void:
	if _rider == null or _mount_cooldown > 0.0:
		return
	if is_inside_tree() and _rider.is_inside_tree():
		_rider.global_position = _find_safe_dismount_position()
		_rider.velocity = Vector3.ZERO
	_steer_smoothed = 0.0
	_visual_pitch = 0.0
	_visual_roll = 0.0
	_rider.collision_layer = _rider_collision_layer
	_rider.collision_mask = _rider_collision_mask
	remove_collision_exception_with(_rider)
	if _ground_ray != null:
		_ground_ray.remove_exception(_rider)
	_rider.visible = true
	_rider.set_physics_process(true)
	_rider.set_process_unhandled_input(true)
	_look_yaw = 0.0
	_look_pitch = 0.0
	if _camera != null:
		_camera.rotation = Vector3.ZERO
		_camera.current = false
		_camera.fov = _base_fov
	if _cockpit_rig != null:
		_cockpit_rig.visible = false
	if _rider_camera != null:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null
	_push_vehicle_hud(false)


func force_dismount() -> void:
	_mount_cooldown = 0.0
	_dismount()


func receive_damage(amount: float, _element: int = 0, _source_pos: Variant = null) -> void:
	current_hull = maxf(0.0, current_hull - maxf(0.0, amount))
	hull_changed.emit(current_hull, max_hull)
	if current_hull <= 0.0:
		if _rider != null:
			force_dismount()
		rover_destroyed.emit()
		current_hull = max_hull * 0.25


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


func _fire_autocannon() -> void:
	if _cannon_cooldown > 0.0 or not is_inside_tree():
		return
	_cannon_cooldown = autocannon_interval
	_muzzle_timer = 0.07
	_turret_recoil = 0.22
	if _muzzle_light != null:
		_muzzle_light.light_energy = 5.5

	var origin: Vector3 = _camera.global_position if _camera != null else (global_position + Vector3(0.0, 2.3, 0.0))
	var forward: Vector3 = -_camera.global_transform.basis.z if _camera != null else -global_transform.basis.z
	var target_pos: Vector3 = origin + forward * autocannon_range
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(origin, target_pos)
		var exclude_rids: Array[RID] = [get_rid()]
		if _rider != null and is_instance_valid(_rider):
			exclude_rids.append(_rider.get_rid())
		query.exclude = exclude_rids
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target_pos = hit.get("position") as Vector3
			var col := hit.get("collider") as Node
			_apply_hit_damage(col, target_pos)

	_spawn_tracer(
		(_turret_barrel.global_position if (_turret_barrel != null and _turret_barrel.is_inside_tree()) else origin) + forward * 1.4,
		target_pos
	)


func _apply_hit_damage(target: Node, hit_pos: Vector3) -> void:
	var node := target
	while node != null:
		if node == self or node == _rider:
			return
		if node.has_method("receive_hit"):
			node.call("receive_hit", autocannon_damage, DamageTypes.Element.KINETIC, false, hit_pos)
			return
		if node.has_method("receive_damage"):
			node.call("receive_damage", autocannon_damage, DamageTypes.Element.KINETIC, global_position)
			return
		if node.has_method("take_damage"):
			node.call("take_damage", autocannon_damage)
			return
		node = node.get_parent()


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := end_pos - start_pos
	var length := clampf(diff.length(), 0.5, autocannon_range)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.04
	cyl.height = length
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.78, 0.22, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.70, 0.16)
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


func _push_vehicle_hud(show_hud: bool) -> void:
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_vehicle_hud"):
		var hull_pct := (current_hull / maxf(max_hull, 1.0)) * 100.0
		hud.call("update_vehicle_hud", show_hud, _boost_energy, clampf(100.0 - _cannon_cooldown * 500.0, 0.0, 100.0), hull_pct)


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
	_cannon_cooldown = maxf(0.0, _cannon_cooldown - delta)
	_ram_cooldown = maxf(0.0, _ram_cooldown - delta)
	_turret_recoil = move_toward(_turret_recoil, 0.0, delta * 1.8)
	if _turret_barrel != null:
		_turret_barrel.position.z = -0.45 + _turret_recoil
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		if _muzzle_light != null:
			_muzzle_light.light_energy = 5.5 * (_muzzle_timer / 0.07)
	elif _muzzle_light != null:
		_muzzle_light.light_energy = 0.0

	# Ground-hugging suspension
	if _ground_ray != null and _ground_ray.is_colliding():
		var ground_y := _ground_ray.get_collision_point().y
		var target_y := ground_y + ride_height
		var err := target_y - global_position.y
		velocity.y = clampf(err * hover_spring, -14.0, 14.0)
	else:
		velocity.y -= 24.0 * delta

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
		rotate_y(_steer_smoothed * turn_speed * delta * (0.45 if absf(throttle) < 0.05 else 1.0))

		for p in _front_wheel_pivots:
			p.rotation.y = lerpf(p.rotation.y, _steer_smoothed * deg_to_rad(26.0), 1.0 - exp(-12.0 * delta))

		var forward_speed := velocity.dot(-transform.basis.z)
		var accel := (forward_speed - _prev_forward_speed) / maxf(delta, 0.001)
		_prev_forward_speed = forward_speed
		var turn_factor := clampf(absf(forward_speed) / maxf(cruise_speed, 1.0), 0.2, 1.2)
		var target_roll := _steer_smoothed * deg_to_rad(MAX_CHASSIS_ROLL_DEG) * turn_factor
		var target_pitch := clampf(-accel / 38.0, -1.0, 1.0) * deg_to_rad(MAX_CHASSIS_PITCH_DEG)
		var lean_w := 1.0 - exp(-7.5 * delta)
		_visual_roll = lerpf(_visual_roll, target_roll, lean_w)
		_visual_pitch = lerpf(_visual_pitch, target_pitch, lean_w)
		if _visual_root != null:
			_visual_root.rotation.z = _visual_roll
			_visual_root.rotation.x = _visual_pitch
		if _cockpit_rig != null:
			_cockpit_rig.rotation.z = _visual_roll * 0.45
			_cockpit_rig.rotation.x = _visual_pitch * 0.45

		if _camera != null:
			_camera.rotation = Vector3(_look_pitch, _look_yaw, 0.0)
		if _turret_pivot != null:
			_turret_pivot.rotation.y = _look_yaw

		var wants_boost := Input.is_action_pressed("sprint") and _boost_energy > 4.0 and throttle > 0.05
		var speed := boost_speed if wants_boost else cruise_speed
		if wants_boost:
			_boost_energy = maxf(0.0, _boost_energy - 26.0 * delta)
		else:
			var cd_mult := maxf(0.1, float(_rider.get_meta("cooldown_speed_mult", 1.0))) if _rider != null else 1.0
			_boost_energy = minf(100.0, _boost_energy + 18.0 * cd_mult * delta)
		if _camera != null:
			var target_fov := _base_fov + (9.0 if wants_boost else 0.0)
			_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-7.5 * delta))

		if Input.is_action_pressed("fire") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("gamepad_throw_gadget"):
			_fire_autocannon()

		var fwd := -transform.basis.z * (throttle * speed)
		velocity.x = move_toward(velocity.x, fwd.x, 30.0 * delta)
		velocity.z = move_toward(velocity.z, fwd.z, 30.0 * delta)

		_pulse_time += delta
		var hull_ratio := clampf(current_hull / maxf(max_hull, 1.0), 0.0, 1.0)
		if _dash_bar_mat != null:
			var pulse := 0.85 + 0.15 * sin(_pulse_time * 4.0)
			var col := Color(1.0, 0.72, 0.18).lerp(Color(1.0, 0.2, 0.18), clampf((0.4 - hull_ratio) / 0.4, 0.0, 1.0))
			_dash_bar_mat.albedo_color = col
			_dash_bar_mat.emission = col
			_dash_bar_mat.emission_energy_multiplier = 2.2 * pulse
		if _hull_bar_mesh != null:
			_hull_bar_mesh.scale.x = maxf(0.06, hull_ratio)

		if _rider.is_inside_tree():
			_rider.global_position = global_position
			_rider.global_rotation.y = global_rotation.y
		_push_vehicle_hud(true)
	else:
		_steer_smoothed = lerpf(_steer_smoothed, 0.0, 1.0 - exp(-STEER_CENTER_RATE * delta))
		_prev_forward_speed = velocity.dot(-transform.basis.z)
		var settle_w := 1.0 - exp(-6.0 * delta)
		_visual_roll = lerpf(_visual_roll, 0.0, settle_w)
		_visual_pitch = lerpf(_visual_pitch, 0.0, settle_w)
		if _visual_root != null:
			_visual_root.rotation.z = _visual_roll
			_visual_root.rotation.x = _visual_pitch
		if _cockpit_rig != null:
			_cockpit_rig.rotation.z = _visual_roll * 0.45
			_cockpit_rig.rotation.x = _visual_pitch * 0.45
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		for p in _front_wheel_pivots:
			p.rotation.y = lerpf(p.rotation.y, 0.0, 1.0 - exp(-8.0 * delta))

	move_and_slide()

	# Spin wheels proportionally to forward speed
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 0.2:
		var fwd_sign := -signf(velocity.dot(-transform.basis.z))
		_wheel_spin += fwd_sign * (horiz_speed / 0.56) * delta
		for w in _wheels:
			w.rotation.x = _wheel_spin

	# Clamp inside playable bounds
	if global_position.x > MAP_BOUND:
		global_position.x = MAP_BOUND
		velocity.x = minf(velocity.x, 0.0)
	elif global_position.x < -MAP_BOUND:
		global_position.x = -MAP_BOUND
		velocity.x = maxf(velocity.x, 0.0)
	if global_position.z > MAP_BOUND:
		global_position.z = MAP_BOUND
		velocity.z = minf(velocity.z, 0.0)
	elif global_position.z < -MAP_BOUND:
		global_position.z = -MAP_BOUND
		velocity.z = maxf(velocity.z, 0.0)
	if global_position.y < -20.0:
		global_position = Vector3(clampf(global_position.x, -260.0, 260.0), 8.0, clampf(global_position.z, -260.0, 260.0))
		velocity = Vector3.ZERO

	if _rider != null and _rider.is_inside_tree():
		_rider.global_position = global_position
		_rider.global_rotation.y = global_rotation.y

	# Heavy ramming knockback & damage on enemy collisions
	if _rider != null and _ram_cooldown <= 0.0 and horiz_speed >= ram_speed_threshold:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var body := col.get_collider()
			if body is Node and (body as Node).is_in_group("enemies"):
				var speed_scale := clampf(horiz_speed / cruise_speed, 0.75, 1.8)
				var dmg := ram_damage * speed_scale
				var hc: Node = (body as Node).get_node_or_null("HealthComponent")
				if hc != null and hc.has_method("apply_damage"):
					hc.call("apply_damage", dmg, DamageTypes.Element.KINETIC, self)
				elif (body as Node).has_method("receive_hit"):
					(body as Node).call("receive_hit", dmg, DamageTypes.Element.KINETIC, false, col.get_position())
				if body is CharacterBody3D:
					var kb_dir := -col.get_normal()
					kb_dir.y = 0.0
					if kb_dir.length_squared() < 0.01:
						kb_dir = -transform.basis.z
					(body as CharacterBody3D).velocity += kb_dir.normalized() * ram_knockback * speed_scale + Vector3.UP * 7.5
				_ram_cooldown = 0.35
				break
