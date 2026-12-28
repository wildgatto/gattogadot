class_name VTOLSkimmer
extends CharacterBody3D

## Flyable VTOL Skimmer — true 3D flight vehicle with:
## - Smooth hover suspension near ground
## - Space ascend, Ctrl/C descend, WASD fly/strafe, mouse or A/D yaw
## - Shift afterburner boost
## - Twin nose plasma cannons (LMB)
## - First-person fighter-cockpit rig + live ALT / SPD HUD
## - Playable bounds clamping (±285m XZ, ground+1.5m to 85.0m ceiling)
## - Safe auto-land / hover-drop on dismount ([E])
## - Auto-swap for models/vehicles/veh_vtol_skimmer.glb if present

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const MODEL_PATHS: Array[String] = [
	"res://models/vehicles/veh_vtol_skimmer.glb",
	"res://packs/base_campaign/assets/models/vehicles/veh_vtol_skimmer.glb",
	"res://packs/base_campaign/assets/models/vehicles/vtol_skimmer/veh_vtol_skimmer.glb",
]

const FP_CAM_POS: Vector3 = Vector3(0.0, 1.38, -0.35)
const FP_CAM_FOV: float = 82.0
const MOUSE_YAW_SENSITIVITY: float = 0.0028
const MOUSE_PITCH_SENSITIVITY: float = 0.0022
const MAX_PITCH_DEG: float = 28.0
const MAP_BOUND: float = 285.0
const MIN_CLEARANCE_ABOVE_GROUND: float = 1.5
const MAX_CEILING_Y: float = 85.0

@export var cruise_speed: float = 26.0
@export var boost_speed: float = 48.0
@export var strafe_speed: float = 18.0
@export var vertical_speed: float = 15.0
@export var key_yaw_speed: float = 1.45
@export var cannon_damage: float = 24.0
@export var cannon_interval: float = 0.16
@export var cannon_range: float = 120.0
@export var max_hull: float = 220.0

var current_hull: float = 220.0
var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null
var _rider_collision_layer: int = 0
var _rider_collision_mask: int = 0
var _base_fov: float = FP_CAM_FOV
var _look_pitch: float = 0.0
var _mount_cooldown: float = 0.0
var _boost_energy: float = 100.0
var _cannon_cooldown: float = 0.0
var _next_nose_side: float = -1.0
var _muzzle_timer: float = 0.0
var _auto_landing: bool = false
var _ground_y_estimate: float = 0.0
var _pulse_time: float = 0.0
var _strafe_smoothed: float = 0.0
var _fwd_smoothed: float = 0.0

var _camera: Camera3D = null
var _ground_ray: RayCast3D = null
var _visual_root: Node3D = null
var _cockpit_rig: Node3D = null
var _dash_bar_mat: StandardMaterial3D = null
var _left_muzzle_light: OmniLight3D = null
var _right_muzzle_light: OmniLight3D = null
var _afterburner_l: MeshInstance3D = null
var _afterburner_r: MeshInstance3D = null
var _thruster_pods: Array[Node3D] = []
var _headlight_spot: SpotLight3D = null
var _headlight_lens_mat: StandardMaterial3D = null

var _hud_layer: CanvasLayer = null
var _alt_label: Label = null
var _spd_label: Label = null
var _bst_label: Label = null
var _hull_label: Label = null


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("vtol_skimmer")
	add_to_group("interactables")
	current_hull = max_hull
	_ensure_collision_and_nodes()
	_build_visuals()
	_build_headlights()
	_build_cockpit_rig()
	_build_cockpit_hud()
	_ensure_proximity_area()
	_sync_night_lights_from_manager()


func _ensure_collision_and_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(3.8, 1.4, 4.6)
		col.shape = box
		col.position = Vector3(0.0, 0.7, 0.0)
		add_child(col)

	_ground_ray = get_node_or_null("GroundRay") as RayCast3D
	if _ground_ray == null:
		_ground_ray = RayCast3D.new()
		_ground_ray.name = "GroundRay"
		_ground_ray.position = Vector3(0.0, 0.5, 0.0)
		_ground_ray.target_position = Vector3(0.0, -95.0, 0.0)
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
				GLBModelLoader.auto_scale_and_ground(model, 1.8)
				return model
	return null


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom := _try_load_custom_glb()
	if custom != null:
		custom.name = "VTOLSkimmerGLB"
		_visual_root.add_child(custom)
		_build_muzzle_lights()
		return

	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.14, 0.17, 0.24)
	hull_mat.metallic = 0.78
	hull_mat.roughness = 0.28

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.12, 0.85, 1.0)
	accent_mat.emission_enabled = true
	accent_mat.emission = Color(0.12, 0.85, 1.0)
	accent_mat.emission_energy_multiplier = 2.6

	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	canopy_mat.albedo_color = Color(0.12, 0.78, 1.0, 0.34)
	canopy_mat.metallic = 0.4
	canopy_mat.roughness = 0.08

	var burn_mat := StandardMaterial3D.new()
	burn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burn_mat.albedo_color = Color(0.28, 0.92, 1.0, 0.82)
	burn_mat.emission_enabled = true
	burn_mat.emission = Color(0.28, 0.92, 1.0)
	burn_mat.emission_energy_multiplier = 4.2

	# Central fuselage
	var body := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.55, 0.82, 4.4)
	bmesh.material = hull_mat
	body.mesh = bmesh
	body.position = Vector3(0.0, 0.7, 0.0)
	_visual_root.add_child(body)

	# Forward tapered nose cone
	var nose := MeshInstance3D.new()
	var nmesh := BoxMesh.new()
	nmesh.size = Vector3(1.12, 0.56, 1.6)
	nmesh.material = hull_mat
	nose.mesh = nmesh
	nose.position = Vector3(0.0, 0.62, -2.6)
	nose.rotation_degrees = Vector3(8.0, 0.0, 0.0)
	_visual_root.add_child(nose)

	# Fighter canopy bubble
	var canopy := MeshInstance3D.new()
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(1.18, 0.56, 1.95)
	cmesh.material = canopy_mat
	canopy.mesh = cmesh
	canopy.position = Vector3(0.0, 1.24, -0.55)
	canopy.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	_visual_root.add_child(canopy)

	# Swept delta wings + twin ducted VTOL thruster pods + nose plasma cannons
	_thruster_pods.clear()
	for side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var wmesh := BoxMesh.new()
		wmesh.size = Vector3(1.9, 0.16, 1.85)
		wmesh.material = hull_mat
		wing.mesh = wmesh
		wing.position = Vector3(side * 1.55, 0.72, 0.45)
		wing.rotation_degrees = Vector3(0.0, side * -18.0, side * -6.0)
		_visual_root.add_child(wing)

		var trim := MeshInstance3D.new()
		var tmesh := BoxMesh.new()
		tmesh.size = Vector3(1.65, 0.06, 0.14)
		tmesh.material = accent_mat
		trim.mesh = tmesh
		trim.position = Vector3(side * 1.55, 0.78, -0.32)
		trim.rotation_degrees = Vector3(0.0, side * -18.0, side * -6.0)
		_visual_root.add_child(trim)

		var pod := Node3D.new()
		pod.position = Vector3(side * 2.35, 0.68, 0.55)
		_visual_root.add_child(pod)
		_thruster_pods.append(pod)

		var nacelle := MeshInstance3D.new()
		var nac_m := CylinderMesh.new()
		nac_m.top_radius = 0.48
		nac_m.bottom_radius = 0.54
		nac_m.height = 0.95
		nac_m.material = hull_mat
		nacelle.mesh = nac_m
		pod.add_child(nacelle)

		var ring := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.34
		rm.outer_radius = 0.44
		rm.material = accent_mat
		ring.mesh = rm
		ring.position = Vector3(0.0, -0.45, 0.0)
		pod.add_child(ring)

		# Twin tail fins
		var fin := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.12, 0.95, 1.15)
		fm.material = hull_mat
		fin.mesh = fm
		fin.position = Vector3(side * 0.78, 1.32, 1.85)
		fin.rotation_degrees = Vector3(0.0, 0.0, side * -16.0)
		_visual_root.add_child(fin)

		# Nose plasma cannon barrels
		var cannon := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.055
		cm.bottom_radius = 0.075
		cm.height = 1.15
		cm.material = accent_mat
		cannon.mesh = cm
		cannon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cannon.position = Vector3(side * 0.68, 0.52, -2.55)
		_visual_root.add_child(cannon)

		# Rear afterburner cones
		var cone := MeshInstance3D.new()
		var cone_m := CylinderMesh.new()
		cone_m.top_radius = 0.06
		cone_m.bottom_radius = 0.24
		cone_m.height = 1.35
		cone_m.material = burn_mat
		cone.mesh = cone_m
		cone.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cone.position = Vector3(side * 0.42, 0.68, 2.75)
		cone.visible = false
		_visual_root.add_child(cone)
		if side < 0.0:
			_afterburner_l = cone
		else:
			_afterburner_r = cone

	_build_muzzle_lights()


func _build_muzzle_lights() -> void:
	_left_muzzle_light = OmniLight3D.new()
	_left_muzzle_light.position = Vector3(-0.68, 0.52, -3.1)
	_left_muzzle_light.light_color = Color(0.22, 0.92, 1.0)
	_left_muzzle_light.light_energy = 0.0
	_left_muzzle_light.omni_range = 7.5
	_visual_root.add_child(_left_muzzle_light)

	_right_muzzle_light = OmniLight3D.new()
	_right_muzzle_light.position = Vector3(0.68, 0.52, -3.1)
	_right_muzzle_light.light_color = Color(0.22, 0.92, 1.0)
	_right_muzzle_light.light_energy = 0.0
	_right_muzzle_light.omni_range = 7.5
	_visual_root.add_child(_right_muzzle_light)


func _build_headlights() -> void:
	_headlight_lens_mat = StandardMaterial3D.new()
	_headlight_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_lens_mat.albedo_color = Color(0.86, 0.96, 1.0)
	_headlight_lens_mat.emission_enabled = true
	_headlight_lens_mat.emission = Color(0.72, 0.94, 1.0)
	_headlight_lens_mat.emission_energy_multiplier = 1.2

	var lens := MeshInstance3D.new()
	lens.name = "VTOLHeadlightLens"
	var lm := BoxMesh.new()
	lm.size = Vector3(0.62, 0.12, 0.08)
	lm.material = _headlight_lens_mat
	lens.mesh = lm
	lens.position = Vector3(0.0, 0.56, -3.38)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(lens)

	_headlight_spot = SpotLight3D.new()
	_headlight_spot.name = "VTOLHeadlightSpot"
	_headlight_spot.position = Vector3(0.0, 0.56, -3.44)
	_headlight_spot.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	_headlight_spot.light_color = Color(0.84, 0.95, 1.0)
	_headlight_spot.light_energy = 6.2
	_headlight_spot.spot_range = 58.0
	_headlight_spot.spot_angle = 38.0
	_headlight_spot.spot_attenuation = 1.15
	_headlight_spot.shadow_enabled = CombatJuice.is_high_quality()
	_headlight_spot.visible = false
	_visual_root.add_child(_headlight_spot)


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
	if _headlight_spot != null:
		_headlight_spot.shadow_enabled = is_high_quality
		_headlight_spot.visible = is_night and is_high_quality


func _build_cockpit_rig() -> void:
	var rig := Node3D.new()
	rig.name = "CockpitRig"
	rig.visible = false

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.06, 0.08, 0.12)
	frame_mat.metallic = 0.85
	frame_mat.roughness = 0.28

	_dash_bar_mat = StandardMaterial3D.new()
	_dash_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dash_bar_mat.albedo_color = Color(0.16, 0.92, 1.0)
	_dash_bar_mat.emission_enabled = true
	_dash_bar_mat.emission = Color(0.16, 0.92, 1.0)
	_dash_bar_mat.emission_energy_multiplier = 2.6

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.10, 0.82, 1.0, 0.10)
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var console := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.96, 0.16, 0.34)
	cm.material = frame_mat
	console.mesh = cm
	console.position = Vector3(0.0, 1.06, -0.82)
	console.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	rig.add_child(console)

	var dash_bar := MeshInstance3D.new()
	dash_bar.name = "DashEnergyBar"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.68, 0.025, 0.02)
	bm.material = _dash_bar_mat
	dash_bar.mesh = bm
	dash_bar.position = Vector3(0.0, 1.13, -0.70)
	rig.add_child(dash_bar)

	for side in [-1.0, 1.0]:
		var arch := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.055, 0.78, 0.065)
		am.material = frame_mat
		arch.mesh = am
		arch.position = Vector3(side * 0.56, 1.48, -0.76)
		arch.rotation_degrees = Vector3(-22.0, 0.0, side * 18.0)
		rig.add_child(arch)

	var top_arch := MeshInstance3D.new()
	var tam := BoxMesh.new()
	tam.size = Vector3(0.96, 0.05, 0.065)
	tam.material = frame_mat
	top_arch.mesh = tam
	top_arch.position = Vector3(0.0, 1.82, -0.60)
	rig.add_child(top_arch)

	var hud_pane := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.64, 0.34, 0.006)
	hm.material = glass_mat
	hud_pane.mesh = hm
	hud_pane.position = Vector3(0.0, 1.38, -0.88)
	rig.add_child(hud_pane)

	add_child(rig)
	_cockpit_rig = rig


func _build_cockpit_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "VTOLCockpitHUD"
	_hud_layer.layer = 18
	_hud_layer.visible = false
	add_child(_hud_layer)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.09, 0.14, 0.62)
	style.border_color = Color(0.18, 0.92, 1.0, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)

	var left_panel := PanelContainer.new()
	left_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_panel.offset_left = 42.0
	left_panel.offset_right = 196.0
	left_panel.offset_top = -52.0
	left_panel.offset_bottom = 52.0
	left_panel.add_theme_stylebox_override("panel", style)
	_hud_layer.add_child(left_panel)

	var lv := VBoxContainer.new()
	left_panel.add_child(lv)
	_spd_label = Label.new()
	_spd_label.text = "SPD  0 m/s"
	_spd_label.add_theme_font_size_override("font_size", 18)
	_spd_label.modulate = Color(0.22, 0.95, 1.0)
	lv.add_child(_spd_label)
	_bst_label = Label.new()
	_bst_label.text = "BST  100%"
	_bst_label.add_theme_font_size_override("font_size", 14)
	_bst_label.modulate = Color(0.65, 1.0, 0.82)
	lv.add_child(_bst_label)

	var right_panel := PanelContainer.new()
	right_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right_panel.offset_left = -196.0
	right_panel.offset_right = -42.0
	right_panel.offset_top = -52.0
	right_panel.offset_bottom = 52.0
	right_panel.add_theme_stylebox_override("panel", style)
	_hud_layer.add_child(right_panel)

	var rv := VBoxContainer.new()
	right_panel.add_child(rv)
	_alt_label = Label.new()
	_alt_label.text = "ALT  1.5 m"
	_alt_label.add_theme_font_size_override("font_size", 18)
	_alt_label.modulate = Color(0.22, 0.95, 1.0)
	rv.add_child(_alt_label)
	_hull_label = Label.new()
	_hull_label.text = "HULL 100%"
	_hull_label.add_theme_font_size_override("font_size", 14)
	_hull_label.modulate = Color(1.0, 0.85, 0.35)
	rv.add_child(_hull_label)

	var controls := Label.new()
	controls.text = "SPACE Ascend | CTRL/C Descend | WASD Fly | SHIFT Afterburner | LMB Twin Plasma | E Land/Exit"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.set_anchors_preset(Control.PRESET_CENTER_TOP)
	controls.offset_left = -360.0
	controls.offset_right = 360.0
	controls.offset_top = 18.0
	controls.offset_bottom = 44.0
	controls.add_theme_font_size_override("font_size", 13)
	controls.modulate = Color(0.45, 0.96, 1.0, 0.9)
	_hud_layer.add_child(controls)


func _ensure_proximity_area() -> void:
	if get_node_or_null("ProximityArea") != null:
		return
	var area := Area3D.new()
	area.name = "ProximityArea"
	area.collision_layer = 0
	area.collision_mask = 1
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 5.5
	col.shape = sphere
	col.position = Vector3(0.0, 1.0, 0.0)
	area.add_child(col)
	add_child(area)


func get_interaction_prompt() -> String:
	return "[E] Land & Exit VTOL Skimmer" if _rider != null else "[E] Pilot VTOL Skimmer"


func get_interact_prompt() -> String:
	return get_interaction_prompt()


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	if _rider == null and actor is CharacterBody3D:
		_mount(actor as CharacterBody3D)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] VTOL Skimmer thrusters spooled. [Space] ascend, [Ctrl/C] descend."
	elif _rider != null:
		if _mount_cooldown > 0.0:
			return ""
		_dismount()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Auto-landing VTOL Skimmer."
	return ""


func _mount(actor: CharacterBody3D) -> void:
	if not is_inside_tree() or not actor.is_inside_tree():
		return
	_auto_landing = false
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
	_look_pitch = 0.0
	if _camera != null:
		_camera.position = FP_CAM_POS
		_camera.rotation = Vector3.ZERO
		_camera.fov = _base_fov
		_camera.current = true
	if _cockpit_rig != null:
		_cockpit_rig.visible = true
	if _hud_layer != null:
		_hud_layer.visible = true


func _find_safe_dismount_xz() -> Vector3:
	var fallback := global_position + transform.basis.x * 3.0
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return fallback
	var space := get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	if _rider != null and is_instance_valid(_rider):
		exclude_rids.append(_rider.get_rid())
	var candidates: Array[Vector3] = [
		transform.basis.x * 3.2,
		-transform.basis.x * 3.2,
		transform.basis.z * 3.8,
		-transform.basis.z * 3.8,
	]
	for off in candidates:
		var cand := global_position + off
		var q := PhysicsRayQueryParameters3D.create(global_position, cand, 1)
		q.exclude = exclude_rids
		if space.intersect_ray(q).is_empty():
			return cand
	return global_position + Vector3(0.0, 1.8, 0.0)


func _dismount() -> void:
	if _rider == null or _mount_cooldown > 0.0:
		return
	if is_inside_tree() and _rider.is_inside_tree():
		var exit_xz := _find_safe_dismount_xz()
		var ground_y := _sample_ground_y(exit_xz)
		# Drop rider safely near terrain ground height if hovering high
		var exit_y := ground_y + 1.05 if (global_position.y - ground_y) > 4.0 else maxf(ground_y + 1.05, global_position.y + 0.2)
		_rider.global_position = Vector3(clampf(exit_xz.x, -MAP_BOUND, MAP_BOUND), exit_y, clampf(exit_xz.z, -MAP_BOUND, MAP_BOUND))
		_rider.velocity = Vector3.ZERO
	_strafe_smoothed = 0.0
	_fwd_smoothed = 0.0
	_rider.collision_layer = _rider_collision_layer
	_rider.collision_mask = _rider_collision_mask
	remove_collision_exception_with(_rider)
	if _ground_ray != null:
		_ground_ray.remove_exception(_rider)
	_rider.visible = true
	_rider.set_physics_process(true)
	_rider.set_process_unhandled_input(true)
	_look_pitch = 0.0
	if _camera != null:
		_camera.rotation = Vector3.ZERO
		_camera.current = false
		_camera.fov = _base_fov
	if _cockpit_rig != null:
		_cockpit_rig.visible = false
	if _hud_layer != null:
		_hud_layer.visible = false
	if _rider_camera != null:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null
	_auto_landing = true
	if _afterburner_l != null:
		_afterburner_l.visible = false
	if _afterburner_r != null:
		_afterburner_r.visible = false
	_push_vehicle_hud(false)


func force_dismount() -> void:
	_mount_cooldown = 0.0
	_dismount()


func receive_damage(amount: float, _element: int = 0, _source_pos: Variant = null) -> void:
	current_hull = maxf(0.0, current_hull - maxf(0.0, amount))
	if current_hull <= 0.0:
		if _rider != null:
			force_dismount()
		current_hull = max_hull * 0.3


func _sample_ground_y(pos_xz: Vector3) -> float:
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(pos_xz.x, maxf(global_position.y + 4.0, 20.0), pos_xz.z),
		Vector3(pos_xz.x, -30.0, pos_xz.z)
	)
	var exclude_rids: Array[RID] = [get_rid()]
	if _rider != null and is_instance_valid(_rider):
		exclude_rids.append(_rider.get_rid())
	q.exclude = exclude_rids
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return float((hit.get("position") as Vector3).y)
	return _ground_y_estimate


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
		rotate_y(-motion.relative.x * MOUSE_YAW_SENSITIVITY)
		_look_pitch = clampf(
			_look_pitch - motion.relative.y * MOUSE_PITCH_SENSITIVITY,
			deg_to_rad(-MAX_PITCH_DEG),
			deg_to_rad(MAX_PITCH_DEG)
		)


func _fire_twin_plasma() -> void:
	if _cannon_cooldown > 0.0 or not is_inside_tree():
		return
	_cannon_cooldown = cannon_interval
	_muzzle_timer = 0.08
	var side := _next_nose_side
	_next_nose_side = -_next_nose_side
	if side < 0.0 and _left_muzzle_light != null:
		_left_muzzle_light.light_energy = 5.0
	elif side > 0.0 and _right_muzzle_light != null:
		_right_muzzle_light.light_energy = 5.0

	var cam_origin := _camera.global_position if _camera != null else global_position
	var fwd := -_camera.global_transform.basis.z if _camera != null else -global_transform.basis.z
	var target_pos := cam_origin + fwd * cannon_range
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(cam_origin, target_pos)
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
					node.call("receive_hit", cannon_damage, DamageTypes.Element.SHOCK, false, target_pos)
					break
				if node.has_method("receive_damage"):
					node.call("receive_damage", cannon_damage, DamageTypes.Element.SHOCK, global_position)
					break
				if node.has_method("take_damage"):
					node.call("take_damage", cannon_damage)
					break
				node = node.get_parent()

	var muzzle_pos := global_position + global_transform.basis * Vector3(side * 0.68, 0.52, -3.1)
	_spawn_plasma_bolt(muzzle_pos, target_pos)


func _spawn_plasma_bolt(start_pos: Vector3, end_pos: Vector3) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := end_pos - start_pos
	var length := clampf(diff.length(), 0.5, cannon_range)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.055
	cyl.bottom_radius = 0.055
	cyl.height = length
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.94, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.94, 1.0)
	mat.emission_energy_multiplier = 4.2
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (start_pos + end_pos) * 0.5
	if beam.is_inside_tree() and diff.length_squared() > 0.01:
		beam.look_at(end_pos, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.11)
	tw.tween_callback(beam.queue_free)


func _push_vehicle_hud(show_hud: bool) -> void:
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_vehicle_hud"):
		var hull_pct := (current_hull / maxf(max_hull, 1.0)) * 100.0
		hud.call("update_vehicle_hud", show_hud, _boost_energy, clampf((global_position.y - _ground_y_estimate) / MAX_CEILING_Y * 100.0, 0.0, 100.0), hull_pct)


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
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		var energy := 5.0 * (_muzzle_timer / 0.08)
		if _left_muzzle_light != null:
			_left_muzzle_light.light_energy = minf(_left_muzzle_light.light_energy, energy)
		if _right_muzzle_light != null:
			_right_muzzle_light.light_energy = minf(_right_muzzle_light.light_energy, energy)
	else:
		if _left_muzzle_light != null:
			_left_muzzle_light.light_energy = 0.0
		if _right_muzzle_light != null:
			_right_muzzle_light.light_energy = 0.0

	if _ground_ray != null and _ground_ray.is_colliding():
		_ground_y_estimate = _ground_ray.get_collision_point().y

	var min_y := _ground_y_estimate + MIN_CLEARANCE_ABOVE_GROUND

	if _rider != null:
		var fwd_input := GamepadInputManagerScript.get_vehicle_throttle()
		var strafe_input := Input.get_axis("move_left", "move_right")
		var rstick := GamepadInputManagerScript.get_right_stick_vector()
		if rstick.length_squared() > 0.0:
			var y_sign := -1.0 if GamepadInputManagerScript.invert_y else 1.0
			rotate_y(-rstick.x * GamepadInputManagerScript.gamepad_sensitivity * 0.85 * delta)
			_look_pitch = clampf(_look_pitch - rstick.y * y_sign * GamepadInputManagerScript.gamepad_sensitivity * 0.65 * delta, deg_to_rad(-MAX_PITCH_DEG), deg_to_rad(MAX_PITCH_DEG))
		_fwd_smoothed = lerpf(_fwd_smoothed, fwd_input, 1.0 - exp(-(8.5 if absf(fwd_input) > 0.01 else 10.5) * delta))
		_strafe_smoothed = lerpf(_strafe_smoothed, strafe_input, 1.0 - exp(-(8.5 if absf(strafe_input) > 0.01 else 11.0) * delta))
		# Keyboard A/D gently yaws in addition to strafing so mouse-free flight works cleanly
		rotate_y(-_strafe_smoothed * key_yaw_speed * 0.45 * delta)

		var ascend := Input.is_action_pressed("ui_accept") or Input.is_physical_key_pressed(KEY_SPACE)
		var descend := Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)
		var wants_boost := Input.is_action_pressed("sprint") and _boost_energy > 4.0 and absf(fwd_input) > 0.05

		if wants_boost:
			_boost_energy = maxf(0.0, _boost_energy - 24.0 * delta)
		else:
			var cd_mult := maxf(0.1, float(_rider.get_meta("cooldown_speed_mult", 1.0))) if _rider != null else 1.0
			_boost_energy = minf(100.0, _boost_energy + 20.0 * cd_mult * delta)

		var target_fwd_speed := (boost_speed if wants_boost else cruise_speed) * fwd_input
		var target_strafe_speed := strafe_speed * strafe_input
		var horiz_vel := (-transform.basis.z * target_fwd_speed) + (transform.basis.x * target_strafe_speed)

		velocity.x = move_toward(velocity.x, horiz_vel.x, 36.0 * delta)
		velocity.z = move_toward(velocity.z, horiz_vel.z, 36.0 * delta)

		# Vertical flight with smooth hover suspension near ground
		var alt := global_position.y - _ground_y_estimate
		if ascend:
			velocity.y = move_toward(velocity.y, vertical_speed, 28.0 * delta)
		elif descend:
			velocity.y = move_toward(velocity.y, -vertical_speed, 28.0 * delta)
		elif alt <= 2.4:
			var err := (min_y + 0.35) - global_position.y
			velocity.y = move_toward(velocity.y, clampf(err * 8.0, -4.0, 6.0), 20.0 * delta)
		else:
			velocity.y = move_toward(velocity.y, 0.0, 22.0 * delta)

		# Tilt visual pods forward/back with thrust & bank softly on strafe
		var pod_pitch := clampf(-_fwd_smoothed * 0.55, -0.7, 0.7)
		var lean_w := 1.0 - exp(-7.5 * delta)
		for pod in _thruster_pods:
			pod.rotation.x = lerpf(pod.rotation.x, pod_pitch, lean_w)
		if _visual_root != null:
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, -_strafe_smoothed * deg_to_rad(10.0), lean_w)
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, -_fwd_smoothed * deg_to_rad(6.0), lean_w)

		if _afterburner_l != null:
			_afterburner_l.visible = wants_boost
		if _afterburner_r != null:
			_afterburner_r.visible = wants_boost

		if _camera != null:
			_camera.rotation = Vector3(_look_pitch, 0.0, 0.0)
			var target_fov := _base_fov + (12.0 if wants_boost else 0.0)
			_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-8.0 * delta))

		if Input.is_action_pressed("fire") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("gamepad_throw_gadget"):
			_fire_twin_plasma()

		_pulse_time += delta
		var energy_ratio := clampf(_boost_energy / 100.0, 0.0, 1.0)
		if _dash_bar_mat != null:
			var pulse := 0.85 + 0.15 * sin(_pulse_time * 5.0)
			_dash_bar_mat.emission_energy_multiplier = (0.9 + 2.4 * energy_ratio) * pulse
		if _cockpit_rig != null:
			var bar := _cockpit_rig.get_node_or_null("DashEnergyBar") as Node3D
			if bar != null:
				bar.scale.x = maxf(0.06, energy_ratio)

		if _rider.is_inside_tree():
			_rider.global_position = global_position
			_rider.global_rotation.y = global_rotation.y
		_push_vehicle_hud(true)
	else:
		# Safely auto-land parked VTOL gently back to hover height above ground
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
		if _auto_landing and global_position.y > min_y + 0.15:
			velocity.y = move_toward(velocity.y, -7.5, 16.0 * delta)
		else:
			_auto_landing = false
			var err := min_y - global_position.y
			velocity.y = clampf(err * 10.0, -6.0, 6.0)
		if _visual_root != null:
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.0, minf(delta * 5.0, 1.0))
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, minf(delta * 5.0, 1.0))

	move_and_slide()

	# Strict playable flight bounds clamping (±285m XZ, ground+1.5m to 85.0m ceiling)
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
	if global_position.y < min_y:
		global_position.y = min_y
		velocity.y = maxf(velocity.y, 0.0)
	elif global_position.y > MAX_CEILING_Y:
		global_position.y = MAX_CEILING_Y
		velocity.y = minf(velocity.y, 0.0)

	if _rider != null and _rider.is_inside_tree():
		_rider.global_position = global_position
		_rider.global_rotation.y = global_rotation.y


func _process(_delta: float) -> void:
	if _hud_layer == null or not _hud_layer.visible or not is_inside_tree():
		return
	var alt := maxf(0.0, global_position.y - _ground_y_estimate)
	var spd := velocity.length()
	if _alt_label != null:
		_alt_label.text = "ALT  %.1f m" % alt
	if _spd_label != null:
		_spd_label.text = "SPD  %.1f m/s" % spd
	if _bst_label != null:
		_bst_label.text = "BST  %d%%" % int(round(_boost_energy))
	if _hull_label != null:
		_hull_label.text = "HULL %d%%" % int(round((current_hull / maxf(max_hull, 1.0)) * 100.0))
