extends Node3D
class_name TacticalSiegeArena

## Tactical Siege: Base-Building & Wave-Defense RTS mode with seamless toggle
## between angled top-down RTS Commander View and Boots-on-the-Ground 1P/3P combat.

signal exit_siege_requested()
signal siege_finished(victory: bool)

const RtsStructureScript = preload("res://core/modes/rts_siege/rts_structure.gd")
const RtsUnitScript = preload("res://core/modes/rts_siege/rts_unit.gd")
const RtsSiegeHUDScript = preload("res://core/modes/rts_siege/rts_siege_hud.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const ARENA_HALF: float = 70.0
const MAX_WAVES: int = 6
const STARTING_SCRAP: float = 260.0
const CORE_PASSIVE_SCRAP_PER_SEC: float = 4.0
const EARLY_WAVE_BONUS_SCRAP: float = 50.0
const VEIN_LINK_RADIUS: float = 8.0

const CORE_POS := Vector3(0.0, 0.0, 48.0)
const HIVE_POSITIONS: Array[Vector3] = [
	Vector3(-42.0, 0.0, -48.0),
	Vector3(0.0, 0.0, -54.0),
	Vector3(42.0, 0.0, -48.0),
]
const SCRAP_VEIN_POSITIONS: Array[Vector3] = [
	Vector3(-16.0, 0.0, 40.0), # Safe west
	Vector3(16.0, 0.0, 40.0),  # Safe east
	Vector3(-28.0, 0.0, 2.0),  # Contested mid-west
	Vector3(28.0, 0.0, 2.0),   # Contested mid-east
]

const WAVE_SPECS: Array[Array] = [
	# Wave 1: T1 swarmers
	[1, 1, 1, 1, 1, 1],
	# Wave 2: T1-T2 swarmers & skirmishers
	[1, 1, 1, 1, 2, 2, 2, 2],
	# Wave 3: T2-T4 ranged / shield / flying
	[2, 2, 3, 3, 3, 4, 4, 4, 2, 3],
	# Wave 4: T3-T5 ranged / shield / siege
	[3, 3, 4, 4, 4, 5, 5, 5, 3, 4, 5, 3],
	# Wave 5: T5-T7 heavy harvesters & elites
	[5, 5, 5, 6, 6, 6, 6, 7, 7, 5, 6, 7],
	# Wave 6: T6-T8 heavy harvesters & Overmind Bosses
	[6, 6, 6, 7, 7, 7, 8, 6, 7, 7, 8, 6, 7, 6],
]

var spawn_point: Vector3 = Vector3(0.0, 1.4, 34.0)
var theme_hub_id: String = ""

var is_rts_view: bool = true
var is_ended: bool = false

var _player_ref: CharacterBody3D = null
var _rts_camera: Camera3D = null
var _hud: RtsSiegeHUDScript = null
var _structures_root: Node3D = null
var _units_root: Node3D = null
var _vfx_root: Node3D = null
var _vein_spinners: Array[Node3D] = []

var _command_core: RtsStructureScript = null
var _hives: Array[RtsStructureScript] = []
var _ally_structures: Array[RtsStructureScript] = []
var _rally_beacon: Node3D = null
var _rally_point: Vector3 = Vector3(0.0, 0.0, 14.0)
var _rally_active: bool = false

var _active_build_id: String = ""
var _rally_mode: bool = false
var _ghost_node: Node3D = null
var _ghost_valid: bool = false
var _ghost_pos: Vector3 = Vector3.ZERO

# RTS camera pan/zoom
var _cam_focus: Vector3 = Vector3(0.0, 0.0, 26.0)
var _cam_height: float = 42.0
var _cam_pitch_deg: float = -56.0
var _min_cam_height: float = 18.0
var _max_cam_height: float = 68.0

# Economy & progression
var _scrap: float = STARTING_SCRAP
var _power_used: int = 0
var _power_max: int = 8
var _current_wave: int = 0
var _waves_cleared: int = 0
var _wave_countdown: float = 18.0
var _spawn_queue: Array[int] = []
var _spawn_interval_timer: float = 0.0
var _structures_built: int = 0
var _enemies_destroyed: int = 0
var _hives_destroyed: int = 0
var _hud_sync_timer: float = 0.0
var _low_quality: bool = false
var _max_active_enemies: int = 28
var _max_active_drones: int = 12


func bind_player(player_node: CharacterBody3D) -> void:
	_player_ref = player_node


func set_theme_hub(hub_id: String) -> void:
	theme_hub_id = hub_id


func is_overlay_open() -> bool:
	return is_rts_view or is_ended


func is_rts_view_active() -> bool:
	return is_rts_view


func _ready() -> void:
	name = "TacticalSiegeArena"
	add_to_group("tactical_siege_arena")
	_low_quality = not CombatJuice.is_high_quality()
	_max_active_enemies = 20 if _low_quality else 28
	_max_active_drones = 9 if _low_quality else 12

	_structures_root = Node3D.new()
	_structures_root.name = "Structures"
	add_child(_structures_root)

	_units_root = Node3D.new()
	_units_root.name = "Units"
	add_child(_units_root)

	_vfx_root = Node3D.new()
	_vfx_root.name = "VFX"
	add_child(_vfx_root)

	_build_battlefield()
	_build_scrap_veins()
	_build_command_core_and_hives()
	_build_rally_beacon()
	_build_rts_camera()
	_build_hud()
	_recompute_power()
	_set_rts_view_internal(true)
	_hud.show_toast("TACTICAL SIEGE ONLINE — Build defenses & crush the 3 Hive Spires!", Color(0.24, 0.92, 1.0), 4.0)


func _build_battlefield() -> void:
	var accent := _get_theme_accent()

	# Main 140m x 140m plateau floor with collision
	var floor_body := StaticBody3D.new()
	floor_body.name = "PlateauFloor"
	var fcol := CollisionShape3D.new()
	var fshape := BoxShape3D.new()
	fshape.size = Vector3(ARENA_HALF * 2.0, 2.0, ARENA_HALF * 2.0)
	fcol.shape = fshape
	fcol.position.y = -1.0
	floor_body.add_child(fcol)

	var fmesh := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(ARENA_HALF * 2.0, 2.0, ARENA_HALF * 2.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.19, 0.24)
	fmat.roughness = 0.78
	fmat.metallic = 0.18
	var grid_tex := StylizedMaterialLibScript.get_noise_texture("rts_plateau_noise", 128, 0.08, 412, false, 2.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3, Color(0.14, 0.17, 0.22), Color(0.22, 0.25, 0.30))
	fmat.albedo_texture = grid_tex
	fbox.material = fmat
	fmesh.mesh = fbox
	fmesh.position.y = -1.0
	floor_body.add_child(fmesh)
	add_child(floor_body)

	# Stylized tactical lane strips leading south-to-north
	var lane_mat := StandardMaterial3D.new()
	lane_mat.albedo_color = Color(accent.r * 0.22 + 0.08, accent.g * 0.22 + 0.10, accent.b * 0.22 + 0.14)
	lane_mat.roughness = 0.65
	for lx in [-32.0, 0.0, 32.0]:
		var lane := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(11.0, 0.06, 98.0)
		lm.material = lane_mat
		lane.mesh = lm
		lane.position = Vector3(lx, 0.03, -2.0)
		add_child(lane)

	# Outer rim retaining walls / plateau cliffs
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.10, 0.12, 0.16)
	wall_mat.metallic = 0.40
	wall_mat.roughness = 0.62
	StylizedMaterialLibScript.apply_ink_outline(wall_mat, 0.03)
	var rim_specs := [
		{"pos": Vector3(0.0, 3.0, -ARENA_HALF), "sz": Vector3(ARENA_HALF * 2.0 + 4.0, 6.0, 3.0)},
		{"pos": Vector3(0.0, 3.0, ARENA_HALF), "sz": Vector3(ARENA_HALF * 2.0 + 4.0, 6.0, 3.0)},
		{"pos": Vector3(-ARENA_HALF, 3.0, 0.0), "sz": Vector3(3.0, 6.0, ARENA_HALF * 2.0 + 4.0)},
		{"pos": Vector3(ARENA_HALF, 3.0, 0.0), "sz": Vector3(3.0, 6.0, ARENA_HALF * 2.0 + 4.0)},
	]
	for spec in rim_specs:
		var wb := StaticBody3D.new()
		var wc := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		ws.size = spec["sz"] as Vector3
		wc.shape = ws
		wb.add_child(wc)
		var wm := MeshInstance3D.new()
		var wbm := BoxMesh.new()
		wbm.size = spec["sz"] as Vector3
		wbm.material = wall_mat
		wm.mesh = wbm
		wb.add_child(wm)
		wb.position = spec["pos"] as Vector3
		add_child(wb)

	# Elevated rock/metal choke-point cover creating 3 tactical lanes
	var cover_mat := StandardMaterial3D.new()
	cover_mat.albedo_color = Color(0.24, 0.27, 0.33)
	cover_mat.metallic = 0.32
	cover_mat.roughness = 0.60
	StylizedMaterialLibScript.apply_ink_outline(cover_mat, 0.028)

	var ridge_specs := [
		{"pos": Vector3(-16.0, 2.2, 16.0), "sz": Vector3(12.0, 4.4, 5.0)},
		{"pos": Vector3(16.0, 2.2, 16.0), "sz": Vector3(12.0, 4.4, 5.0)},
		{"pos": Vector3(-16.0, 2.6, -18.0), "sz": Vector3(14.0, 5.2, 6.5)},
		{"pos": Vector3(16.0, 2.6, -18.0), "sz": Vector3(14.0, 5.2, 6.5)},
		{"pos": Vector3(-48.0, 2.0, -4.0), "sz": Vector3(12.0, 4.0, 7.0)},
		{"pos": Vector3(48.0, 2.0, -4.0), "sz": Vector3(12.0, 4.0, 7.0)},
	]
	for rs in ridge_specs:
		var rb := StaticBody3D.new()
		var rc := CollisionShape3D.new()
		var rshape := BoxShape3D.new()
		rshape.size = rs["sz"] as Vector3
		rc.shape = rshape
		rb.add_child(rc)
		var rm := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = rs["sz"] as Vector3
		rbox.material = cover_mat
		rm.mesh = rbox
		rb.add_child(rm)
		rb.position = rs["pos"] as Vector3
		add_child(rb)

	# Glowing base / enemy zone boundary lines
	var ally_strip := MeshInstance3D.new()
	var ab := BoxMesh.new()
	ab.size = Vector3(68.0, 0.08, 0.55)
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.albedo_color = Color(0.20, 0.90, 1.0, 0.65)
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ab.material = am
	ally_strip.mesh = ab
	ally_strip.position = Vector3(0.0, 0.06, 29.0)
	add_child(ally_strip)


func _build_scrap_veins() -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.20, 0.22, 0.26)
	rock_mat.roughness = 0.72
	StylizedMaterialLibScript.apply_ink_outline(rock_mat, 0.025)

	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(1.0, 0.76, 0.20)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(1.0, 0.68, 0.14)
	crystal_mat.emission_energy_multiplier = 2.4

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.45)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	for i in range(SCRAP_VEIN_POSITIONS.size()):
		var vp := SCRAP_VEIN_POSITIONS[i]
		var node := Node3D.new()
		node.name = "ScrapVein_%d" % i
		node.position = vp
		add_child(node)

		var glb_loader := load("res://core/world/glb_model_loader.gd") as Script
		var scrap_glb_path := "res://packs/base_campaign/assets/models/props_and_units/prop_scrap_salvage_node.glb"
		var used_scrap_glb := false
		if glb_loader != null and ResourceLoader.exists(scrap_glb_path):
			var scrap_glb := glb_loader.call("load_glb", scrap_glb_path) as Node3D
			if scrap_glb != null:
				glb_loader.call("auto_scale_and_ground", scrap_glb, 3.2)
				node.add_child(scrap_glb)
				_vein_spinners.append(scrap_glb)
				used_scrap_glb = true

		if not used_scrap_glb:
			var base := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 2.1
			bm.bottom_radius = 3.0
			bm.height = 0.75
			bm.material = rock_mat
			base.mesh = bm
			base.position.y = 0.375
			node.add_child(base)

			var spinner := Node3D.new()
			spinner.position.y = 1.65
			node.add_child(spinner)
			_vein_spinners.append(spinner)

			for c in range(3):
				var ang := TAU * float(c) / 3.0
				var shard := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(1.15, 2.25, 1.15)
				pm.material = crystal_mat
				shard.mesh = pm
				shard.position = Vector3(cos(ang) * 0.75, 0.0, sin(ang) * 0.75)
				shard.rotation_degrees = Vector3(14.0, rad_to_deg(ang), -12.0)
				spinner.add_child(shard)

		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = VEIN_LINK_RADIUS - 0.35
		tm.outer_radius = VEIN_LINK_RADIUS
		tm.rings = 32
		tm.ring_segments = 6
		tm.material = ring_mat
		ring.mesh = tm
		ring.position.y = 0.12
		node.add_child(ring)

		var lbl := Label3D.new()
		lbl.text = "SCRAP VEIN"
		lbl.position = Vector3(0.0, 3.8, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 28
		lbl.pixel_size = 0.012
		lbl.modulate = Color(1.0, 0.84, 0.30)
		lbl.outline_size = 6
		node.add_child(lbl)


func _build_command_core_and_hives() -> void:
	_command_core = RtsStructureScript.new()
	_command_core.setup("command_core", CORE_POS, false)
	_command_core.destroyed.connect(_on_structure_destroyed)
	_structures_root.add_child(_command_core)
	_ally_structures.append(_command_core)

	for i in range(HIVE_POSITIONS.size()):
		var hive: RtsStructureScript = RtsStructureScript.new()
		hive.setup("hive_spire", HIVE_POSITIONS[i], true)
		hive.destroyed.connect(_on_structure_destroyed)
		_structures_root.add_child(hive)
		_hives.append(hive)


func _build_rally_beacon() -> void:
	_rally_beacon = Node3D.new()
	_rally_beacon.name = "RallyBeacon"
	_rally_beacon.visible = false
	add_child(_rally_beacon)

	var banner_glb_path := "res://packs/base_campaign/assets/models/props_and_units/prop_faction_banner_stand.glb"
	var glb_loader := load("res://core/world/glb_model_loader.gd") as Script
	if glb_loader != null and ResourceLoader.exists(banner_glb_path):
		var banner_glb := glb_loader.call("load_glb", banner_glb_path) as Node3D
		if banner_glb != null:
			glb_loader.call("auto_scale_and_ground", banner_glb, 3.8)
			_rally_beacon.add_child(banner_glb)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.22, 0.98, 0.78, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.6
	tm.outer_radius = 2.0
	tm.material = mat
	ring.mesh = tm
	ring.position.y = 0.2
	_rally_beacon.add_child(ring)

	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.14
	bm.bottom_radius = 0.32
	bm.height = 6.5
	bm.material = mat
	beam.mesh = bm
	beam.position.y = 3.25
	_rally_beacon.add_child(beam)


func _build_rts_camera() -> void:
	_rts_camera = Camera3D.new()
	_rts_camera.name = "RtsCommanderCamera"
	_rts_camera.fov = 52.0
	_rts_camera.far = 420.0
	add_child(_rts_camera)
	_update_rts_camera_transform()


func _build_hud() -> void:
	_hud = RtsSiegeHUDScript.new()
	add_child(_hud)
	_hud.build_selected.connect(_on_build_selected)
	_hud.rally_mode_requested.connect(_toggle_rally_mode)
	_hud.view_toggle_requested.connect(toggle_view_mode)
	_hud.call_wave_early_requested.connect(_on_call_wave_early)
	_hud.exit_siege_requested.connect(func() -> void: exit_siege_requested.emit())
	_hud.restart_siege_requested.connect(_restart_siege)
	_sync_hud()


func _get_theme_accent() -> Color:
	if theme_hub_id.is_empty():
		return Color(0.22, 0.82, 1.0)
	var h := USWorldMap.get_hub(theme_hub_id)
	var corp := str(h.get("corp", "")).to_lower()
	if "vektor" in corp:
		return Color(0.72, 0.38, 1.0)
	if "null" in corp:
		return Color(1.0, 0.42, 0.28)
	return Color(0.22, 0.86, 1.0)


func _update_rts_camera_transform() -> void:
	if _rts_camera == null:
		return
	var pitch_rad := deg_to_rad(_cam_pitch_deg)
	var back_dist := _cam_height / maxf(0.2, tan(-pitch_rad))
	_rts_camera.global_position = _cam_focus + Vector3(0.0, _cam_height, back_dist)
	_rts_camera.look_at(_cam_focus, Vector3.UP)


func toggle_view_mode() -> void:
	if is_ended:
		return
	_set_rts_view_internal(not is_rts_view)


func _set_rts_view_internal(rts_active: bool) -> void:
	is_rts_view = rts_active
	if _rts_camera != null:
		_rts_camera.current = rts_active
	if not rts_active:
		_clear_placement_selection()
		if _player_ref != null and is_instance_valid(_player_ref):
			var pcam := _player_ref.get("camera") as Camera3D
			if pcam == null:
				pcam = _player_ref.get_node_or_null("Head/Camera3D") as Camera3D
			if pcam != null:
				pcam.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud != null:
		_hud.set_rts_view(rts_active)


func handle_escape() -> bool:
	if is_ended:
		return false
	if is_rts_view and (not _active_build_id.is_empty() or _rally_mode):
		_clear_placement_selection()
		return true
	exit_siege_requested.emit()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if is_ended:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
			match code:
				KEY_1:
					_on_build_selected("scrap_extractor")
				KEY_2:
					_on_build_selected("power_core")
				KEY_3:
					_on_build_selected("plasma_turret")
				KEY_4:
					_on_build_selected("cryo_pylon")
				KEY_5:
					_on_build_selected("shield_wall")
				KEY_6:
					_on_build_selected("drone_bay")
				KEY_R:
					if is_rts_view:
						_toggle_rally_mode()
						get_viewport().set_input_as_handled()
		return

	if not is_rts_view:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cam_height = clampf(_cam_height - 4.0, _min_cam_height, _max_cam_height)
				_update_rts_camera_transform()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cam_height = clampf(_cam_height + 4.0, _min_cam_height, _max_cam_height)
				_update_rts_camera_transform()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if get_viewport().gui_get_hovered_control() != null:
					return
				if _rally_mode:
					var hit := _raycast_ground(mb.position)
					if hit.has("pos"):
						_issue_rally_point(hit["pos"] as Vector3)
						_rally_mode = false
						_update_hud_selection()
						get_viewport().set_input_as_handled()
				elif not _active_build_id.is_empty():
					_try_place_structure(_active_build_id, _ghost_pos)
					get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				if not _active_build_id.is_empty() or _rally_mode:
					_clear_placement_selection()
				else:
					var hit := _raycast_ground(mb.position)
					if hit.has("pos"):
						_issue_rally_point(hit["pos"] as Vector3)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	for sp in _vein_spinners:
		if sp != null and is_instance_valid(sp):
			sp.rotation.y += delta * 1.15
	if _rally_beacon != null and _rally_beacon.visible:
		_rally_beacon.rotation.y += delta * 2.2

	if is_ended:
		return

	if is_rts_view:
		_tick_rts_camera(delta)
		_update_placement_ghost()

	_scrap += CORE_PASSIVE_SCRAP_PER_SEC * delta
	_tick_waves(delta)

	_hud_sync_timer += delta
	if _hud_sync_timer >= 0.12:
		_hud_sync_timer = 0.0
		_sync_hud()


func _tick_rts_camera(delta: float) -> void:
	var pan := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		pan.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		pan.z += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	if pan.length_squared() > 0.001:
		var spd := lerpf(28.0, 56.0, (_cam_height - _min_cam_height) / maxf(1.0, _max_cam_height - _min_cam_height))
		_cam_focus += pan.normalized() * spd * delta
		_cam_focus.x = clampf(_cam_focus.x, -56.0, 56.0)
		_cam_focus.z = clampf(_cam_focus.z, -58.0, 56.0)
		_update_rts_camera_transform()


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	if _rts_camera == null:
		return {}
	var origin := _rts_camera.project_ray_origin(screen_pos)
	var dir := _rts_camera.project_ray_normal(screen_pos)
	var ground_plane := Plane(Vector3.UP, 0.0)
	var hit: Variant = ground_plane.intersects_ray(origin, dir)
	if hit is Vector3:
		var p := hit as Vector3
		if absf(p.x) <= ARENA_HALF - 3.5 and absf(p.z) <= ARENA_HALF - 3.5:
			return {"pos": Vector3(p.x, 0.0, p.z)}
	return {}


func _on_build_selected(sid: String) -> void:
	if not is_rts_view:
		_set_rts_view_internal(true)
	if _active_build_id == sid:
		_clear_placement_selection()
		return
	_rally_mode = false
	_active_build_id = sid
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
	_ghost_node = RtsStructureScript.create_ghost_preview(sid)
	add_child(_ghost_node)
	_update_hud_selection()


func _toggle_rally_mode() -> void:
	if not is_rts_view:
		_set_rts_view_internal(true)
	_active_build_id = ""
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
		_ghost_node = null
	_rally_mode = not _rally_mode
	_update_hud_selection()
	if _rally_mode:
		_hud.show_toast("Click battlefield to set Drone Rally Point", Color(0.24, 0.96, 0.80), 2.5)


func _clear_placement_selection() -> void:
	_active_build_id = ""
	_rally_mode = false
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
		_ghost_node = null
	_update_hud_selection()


func _update_hud_selection() -> void:
	if _hud != null:
		_hud.set_selection_state(_active_build_id, _rally_mode)


func _update_placement_ghost() -> void:
	if _ghost_node == null or not is_instance_valid(_ghost_node) or _active_build_id.is_empty():
		return
	var mp := get_viewport().get_mouse_position()
	var hit := _raycast_ground(mp)
	if not hit.has("pos"):
		_ghost_node.visible = false
		_ghost_valid = false
		return
	_ghost_node.visible = true
	_ghost_pos = hit["pos"] as Vector3
	_ghost_node.global_position = _ghost_pos
	var check := _validate_placement(_active_build_id, _ghost_pos)
	_ghost_valid = bool(check["valid"])
	RtsStructureScript.set_ghost_valid(_ghost_node, _ghost_valid)


func _validate_placement(sid: String, pos: Vector3) -> Dictionary:
	var def := RtsStructureScript.get_def(sid)
	var cost := float(def.get("cost", 0))
	var p_cost := int(def.get("power_cost", 0))
	var rad := float(def.get("radius", 2.0))

	if _scrap < cost:
		return {"valid": false, "reason": "Need %d Scrap!" % int(cost)}
	if p_cost > 0 and (_power_used + p_cost) > _power_max:
		return {"valid": false, "reason": "Not enough Power! Build a Power Core [2]."}

	var vein_pos := Vector3.ZERO
	var found_vein := false
	if bool(def.get("requires_vein", false)):
		for vp in SCRAP_VEIN_POSITIONS:
			if pos.distance_to(vp) <= VEIN_LINK_RADIUS:
				found_vein = true
				vein_pos = vp
				break
		if not found_vein:
			return {"valid": false, "reason": "Scrap Extractor must be placed inside a Scrap Vein ring!"}

	# Check spacing against all existing structures
	for s in get_tree().get_nodes_in_group("rts_structures"):
		if not (s is Node3D) or not is_instance_valid(s) or bool(s.get("_dead")):
			continue
		var s3 := s as Node3D
		var other_r := float(s3.get("radius")) if s3.get("radius") != null else 2.5
		if pos.distance_to(s3.global_position) < (rad + other_r + 0.65):
			return {"valid": false, "reason": "Too close to another structure!"}

	return {"valid": true, "reason": "", "vein_pos": vein_pos}


func _try_place_structure(sid: String, pos: Vector3) -> void:
	var check := _validate_placement(sid, pos)
	if not bool(check["valid"]):
		_hud.show_toast(str(check["reason"]), Color(1.0, 0.36, 0.36), 2.2)
		return
	var def := RtsStructureScript.get_def(sid)
	_scrap -= float(def.get("cost", 0))

	var st: RtsStructureScript = RtsStructureScript.new()
	st.setup(sid, pos, false)
	if sid == "scrap_extractor":
		st.set_vein_link(check.get("vein_pos", pos) as Vector3)
	st.destroyed.connect(_on_structure_destroyed)
	st.scrap_generated.connect(func(amt: float) -> void: _scrap += amt)
	st.drone_spawn_requested.connect(_on_drone_spawn_requested)
	_structures_root.add_child(st)
	_ally_structures.append(st)
	_structures_built += 1
	_recompute_power()
	_hud.show_toast("%s online!" % str(def.get("name", sid)), Color(0.24, 0.96, 0.66), 1.8)
	_sync_hud()


func _issue_rally_point(pos: Vector3) -> void:
	_rally_point = Vector3(clampf(pos.x, -64.0, 64.0), 0.0, clampf(pos.z, -64.0, 64.0))
	_rally_active = true
	if _rally_beacon != null:
		_rally_beacon.global_position = _rally_point
		_rally_beacon.visible = true
	for d in get_tree().get_nodes_in_group("rts_drones"):
		if d != null and is_instance_valid(d) and d.has_method("set_rally_point"):
			d.call("set_rally_point", _rally_point)
	_hud.show_toast("Rally Point set — Drones moving out!", Color(0.24, 0.96, 0.80), 2.0)


func _on_drone_spawn_requested(bay: RtsStructureScript, spawn_pos: Vector3) -> void:
	if is_ended:
		return
	var alive_drones := _count_group("rts_drones")
	if alive_drones >= _max_active_drones:
		return
	var drone: RtsUnitScript = RtsUnitScript.new()
	drone.setup_ally_drone(spawn_pos, bay, _rally_point, _rally_active)
	drone.unit_died.connect(_on_unit_died)
	_units_root.add_child(drone)
	bay.register_drone(drone)


func _recompute_power() -> void:
	var p_max := 0
	var p_used := 0
	var kept: Array[RtsStructureScript] = []
	for s in _ally_structures:
		if s == null or not is_instance_valid(s) or bool(s.get("_dead")):
			continue
		kept.append(s)
		p_max += s.power_provided
		p_used += s.power_cost
	_ally_structures = kept
	_power_max = maxi(p_max, 0)
	_power_used = p_used
	var powered := (_power_used <= _power_max)
	for s in _ally_structures:
		s.set_powered(powered)


func _on_call_wave_early() -> void:
	if is_ended or _current_wave >= MAX_WAVES:
		return
	_scrap += EARLY_WAVE_BONUS_SCRAP
	_wave_countdown = 0.0
	_start_next_wave()
	_hud.show_toast("Wave %d called early! +%d Scrap!" % [_current_wave, int(EARLY_WAVE_BONUS_SCRAP)], Color(1.0, 0.82, 0.24), 2.6)


func _tick_waves(delta: float) -> void:
	if not _spawn_queue.is_empty():
		_spawn_interval_timer -= delta
		if _spawn_interval_timer <= 0.0:
			if _count_group("rts_enemies") < _max_active_enemies:
				var next_tier: int = _spawn_queue.pop_front()
				_spawn_enemy_from_random_hive(next_tier)
				_spawn_interval_timer = 0.85
			else:
				_spawn_interval_timer = 0.45
		return

	var enemies_alive := _count_group("rts_enemies")
	if _current_wave > 0 and enemies_alive == 0:
		if _waves_cleared < _current_wave:
			_waves_cleared = _current_wave
			_scrap += 65.0
			if _waves_cleared >= MAX_WAVES:
				_finish_siege(true, "All 6 Evil AI Waves defeated!")
				return
			_hud.show_toast("Wave %d cleared! +65 Scrap bonus." % _waves_cleared, Color(0.24, 0.96, 0.66), 2.8)
			_wave_countdown = 16.0

	if _current_wave < MAX_WAVES and _wave_countdown > 0.0:
		_wave_countdown -= delta
		if _wave_countdown <= 0.0:
			_start_next_wave()


func _start_next_wave() -> void:
	if _current_wave >= MAX_WAVES:
		return
	_current_wave += 1
	_wave_countdown = 0.0
	var idx := clampi(_current_wave - 1, 0, WAVE_SPECS.size() - 1)
	_spawn_queue.clear()
	for t in WAVE_SPECS[idx]:
		_spawn_queue.append(int(t))
	_spawn_interval_timer = 0.1
	_hud.show_toast("WARNING: Wave %d / %d incoming!" % [_current_wave, MAX_WAVES], Color(1.0, 0.34, 0.30), 3.0)


func _spawn_enemy_from_random_hive(tier_num: int) -> void:
	var live_hives: Array[RtsStructureScript] = []
	for h in _hives:
		if h != null and is_instance_valid(h) and not bool(h.get("_dead")):
			live_hives.append(h)
	var sp := Vector3(randf_range(-42.0, 42.0), 0.0, -54.0)
	if not live_hives.is_empty():
		var chosen: RtsStructureScript = live_hives[randi() % live_hives.size()]
		sp = chosen.global_position + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(5.0, 8.5))
	var unit: RtsUnitScript = RtsUnitScript.new()
	unit.setup_evil_ai(tier_num, sp, _command_core)
	unit.unit_died.connect(_on_unit_died)
	_units_root.add_child(unit)


func _on_unit_died(_unit: RtsUnitScript, enemy_died: bool, tier: int, _pos: Vector3) -> void:
	if is_ended:
		return
	if enemy_died:
		_enemies_destroyed += 1
		_scrap += 10.0 + float(tier) * 5.0


func _on_structure_destroyed(st: RtsStructureScript) -> void:
	if is_ended:
		return
	if st == _command_core:
		_finish_siege(false, "Rebel Command Core was destroyed!")
		return
	if st.team == "ENEMY" and st.structure_id == "hive_spire":
		_hives_destroyed += 1
		_scrap += 120.0
		var live_hives := _count_live_hives()
		_hud.show_toast("HIVE SPIRE DESTROYED! +120 Scrap (%d left)" % live_hives, Color(1.0, 0.84, 0.24), 3.4)
		if live_hives <= 0:
			_finish_siege(true, "All 3 Evil AI Hive Spires destroyed!")
			return
	_recompute_power()


func _count_live_hives() -> int:
	var n := 0
	for h in _hives:
		if h != null and is_instance_valid(h) and not bool(h.get("_dead")):
			n += 1
	return n


func _count_group(group_name: String) -> int:
	var c := 0
	for n in get_tree().get_nodes_in_group(group_name):
		if n != null and is_instance_valid(n) and not bool(n.get("_dead")):
			c += 1
	return c


func _finish_siege(victory: bool, reason: String) -> void:
	if is_ended:
		return
	is_ended = true
	_clear_placement_selection()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var credits := (250 if victory else 60) + _waves_cleared * 45 + _hives_destroyed * 90 + _enemies_destroyed * 4
	var salvage := (40 if victory else 10) + _waves_cleared * 10 + _hives_destroyed * 20
	var xp := (300 if victory else 80) + _waves_cleared * 65 + _hives_destroyed * 110 + _enemies_destroyed * 8

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_credits"):
			sm.call("add_credits", credits)
		if sm.has_method("add_salvage_parts"):
			sm.call("add_salvage_parts", salvage)
		if sm.has_method("add_xp"):
			sm.call("add_xp", xp)
		if victory:
			var rep_script := load("res://core/rpg/faction_reputation.gd") as Script
			if rep_script != null and rep_script.has_method("grant"):
				rep_script.call("grant", get_tree(), "rebels", 18, "Tactical Siege Victory")
		if sm.has_method("save_profile"):
			sm.call("save_profile")

	if _hud != null:
		_hud.show_end_summary(victory, reason, _waves_cleared, _structures_built, _enemies_destroyed, _hives_destroyed, credits, salvage, xp)
	siege_finished.emit(victory)


func _restart_siege() -> void:
	for child in _structures_root.get_children():
		_structures_root.remove_child(child)
		child.queue_free()
	for child in _units_root.get_children():
		_units_root.remove_child(child)
		child.queue_free()
	_hives.clear()
	_ally_structures.clear()
	_spawn_queue.clear()
	_scrap = STARTING_SCRAP
	_current_wave = 0
	_waves_cleared = 0
	_wave_countdown = 18.0
	_structures_built = 0
	_enemies_destroyed = 0
	_hives_destroyed = 0
	_rally_active = false
	is_ended = false
	if _rally_beacon != null:
		_rally_beacon.visible = false
	_hud.hide_end_summary()
	_build_command_core_and_hives()
	_recompute_power()
	_set_rts_view_internal(true)
	if _player_ref != null and is_instance_valid(_player_ref):
		if _player_ref.has_method("reset_after_fast_travel"):
			_player_ref.call("reset_after_fast_travel", spawn_point)
		else:
			_player_ref.global_position = spawn_point
	_hud.show_toast("Tactical Siege reset — Good luck, Commander!", Color(0.24, 0.92, 1.0), 3.0)
	_sync_hud()


func _sync_hud() -> void:
	if _hud == null:
		return
	var core_hp: float = _command_core.hp if (_command_core != null and is_instance_valid(_command_core)) else 0.0
	var core_max: float = _command_core.max_hp if (_command_core != null and is_instance_valid(_command_core)) else 1800.0
	var can_early := (not is_ended) and (_current_wave < MAX_WAVES) and _spawn_queue.is_empty()
	_hud.update_stats(
		_scrap,
		_power_used,
		_power_max,
		core_hp,
		core_max,
		_current_wave,
		MAX_WAVES,
		_count_live_hives(),
		_wave_countdown,
		can_early,
		_count_group("rts_enemies")
	)


func cleanup() -> void:
	_clear_placement_selection()
	if _player_ref != null and is_instance_valid(_player_ref):
		var pcam := _player_ref.get("camera") as Camera3D
		if pcam == null:
			pcam = _player_ref.get_node_or_null("Head/Camera3D") as Camera3D
		if pcam != null:
			pcam.current = true
	if _rts_camera != null:
		_rts_camera.current = false
	RtsStructureScript.clear_shared_materials()
	RtsUnitScript.clear_shared_materials()
