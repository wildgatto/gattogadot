extends StaticBody3D
class_name RtsStructure

## Stylized ink-outlined base structure for Tactical Siege (RTS mode).
## Supports 6 buildable rebel structures plus Rebel Command Core & Evil AI Hive Spires.

signal destroyed(structure: RtsStructure)
signal scrap_generated(amount: float)
signal drone_spawn_requested(structure: RtsStructure, spawn_pos: Vector3)

const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")

const STRUCTURE_GLB_FILES: Dictionary = {
	"command_core": "rts_command_core.glb",
	"hive_spire": "rts_evil_hive_spire.glb",
	"scrap_extractor": "rts_scrap_extractor.glb",
	"power_core": "rts_power_core.glb",
	"plasma_turret": "rts_plasma_turret.glb",
	"cryo_pylon": "rts_cryo_pylon.glb",
	"drone_bay": "rts_drone_bay.glb",
}

const STRUCTURE_ORDER: Array[String] = [
	"scrap_extractor",
	"power_core",
	"plasma_turret",
	"cryo_pylon",
	"shield_wall",
	"drone_bay",
]

const STRUCTURE_DEFS: Dictionary = {
	"scrap_extractor": {
		"name": "Scrap Extractor",
		"hotkey": "1",
		"cost": 75,
		"power_cost": 1,
		"power_provided": 0,
		"max_hp": 220.0,
		"radius": 2.4,
		"height": 4.2,
		"color": Color(0.95, 0.68, 0.18),
		"accent": Color(1.0, 0.85, 0.30),
		"requires_vein": true,
		"scrap_per_sec": 18.0,
		"desc": "Place near Scrap Vein (+18 Scrap/s)",
	},
	"power_core": {
		"name": "Power Core",
		"hotkey": "2",
		"cost": 60,
		"power_cost": 0,
		"power_provided": 6,
		"max_hp": 240.0,
		"radius": 2.3,
		"height": 4.8,
		"color": Color(0.18, 0.62, 0.92),
		"accent": Color(0.28, 0.95, 1.0),
		"requires_vein": false,
		"desc": "+6 Power Cap",
	},
	"plasma_turret": {
		"name": "Plasma Turret",
		"hotkey": "3",
		"cost": 90,
		"power_cost": 2,
		"power_provided": 0,
		"max_hp": 200.0,
		"radius": 1.9,
		"height": 3.4,
		"color": Color(0.22, 0.78, 0.92),
		"accent": Color(0.35, 1.0, 0.88),
		"range": 28.0,
		"fire_interval": 0.42,
		"damage": 24.0,
		"requires_vein": false,
		"desc": "Rapid bolts (28m range)",
	},
	"cryo_pylon": {
		"name": "Cryo Pylon",
		"hotkey": "4",
		"cost": 110,
		"power_cost": 2,
		"power_provided": 0,
		"max_hp": 240.0,
		"radius": 2.0,
		"height": 4.6,
		"color": Color(0.34, 0.68, 1.0),
		"accent": Color(0.68, 0.92, 1.0),
		"range": 14.0,
		"pulse_interval": 0.95,
		"damage": 16.0,
		"slow_mult": 0.55,
		"requires_vein": false,
		"desc": "45% Slow + Cryo AoE",
	},
	"shield_wall": {
		"name": "Shield Wall",
		"hotkey": "5",
		"cost": 45,
		"power_cost": 0,
		"power_provided": 0,
		"max_hp": 680.0,
		"radius": 2.9,
		"height": 3.0,
		"color": Color(0.26, 0.34, 0.44),
		"accent": Color(0.22, 0.86, 1.0),
		"requires_vein": false,
		"desc": "Armored choke-point wall",
	},
	"drone_bay": {
		"name": "Drone Bay",
		"hotkey": "6",
		"cost": 160,
		"power_cost": 3,
		"power_provided": 0,
		"max_hp": 320.0,
		"radius": 3.0,
		"height": 4.0,
		"color": Color(0.24, 0.48, 0.68),
		"accent": Color(0.24, 1.0, 0.72),
		"build_interval": 7.0,
		"max_drones": 3,
		"requires_vein": false,
		"desc": "Builds Combat Drones (max 3)",
	},
	"command_core": {
		"name": "Rebel Command Core",
		"hotkey": "",
		"cost": 0,
		"power_cost": 0,
		"power_provided": 8,
		"max_hp": 1800.0,
		"radius": 5.2,
		"height": 9.5,
		"color": Color(0.16, 0.36, 0.56),
		"accent": Color(0.22, 0.94, 1.0),
		"requires_vein": false,
		"desc": "Defend at all costs",
	},
	"hive_spire": {
		"name": "Evil AI Hive Spire",
		"hotkey": "",
		"cost": 0,
		"power_cost": 0,
		"power_provided": 0,
		"max_hp": 950.0,
		"radius": 4.8,
		"height": 11.5,
		"color": Color(0.26, 0.08, 0.14),
		"accent": Color(1.0, 0.20, 0.34),
		"requires_vein": false,
		"desc": "Hostile AI Spawner",
	},
}

static var _shared_mats: Dictionary = {}

var structure_id: String = "shield_wall"
var team: String = "ALLY" # "ALLY" | "ENEMY"
var display_name: String = "Structure"
var max_hp: float = 200.0
var hp: float = 200.0
var radius: float = 2.0
var power_cost: int = 0
var power_provided: int = 0
var is_boss: bool = false
var _dead: bool = false

var _visual_root: Node3D = null
var _turret_head: Node3D = null
var _anim_part: Node3D = null
var _muzzle_point: Node3D = null
var _hp_bar_root: Node3D = null
var _hp_fill_mesh: MeshInstance3D = null
var _pulse_ring: MeshInstance3D = null
var _hit_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _action_timer: float = 0.0
var _drone_timer: float = 2.5
var _active_drones: Array[Node3D] = []
var _vein_bonus_pos: Vector3 = Vector3.ZERO
var _has_vein: bool = false
var _accent_color: Color = Color(0.22, 0.90, 1.0)
var _accent_mat: StandardMaterial3D = null
var _low_quality: bool = false
var _is_powered: bool = true


static func get_def(sid: String) -> Dictionary:
	return STRUCTURE_DEFS.get(sid, STRUCTURE_DEFS["shield_wall"]) as Dictionary


static func _get_outlined_mat(key: String, color: Color, metallic: float = 0.45, roughness: float = 0.42, outline_thickness: float = 0.022) -> BaseMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as BaseMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	StylizedMaterialLibScript.apply_ink_outline(mat, outline_thickness)
	_shared_mats[key] = mat
	return mat


static func _get_emissive_mat(key: String, color: Color, energy: float = 2.2, alpha: float = 1.0) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.25
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared_mats[key] = mat
	return mat


static func clear_shared_materials() -> void:
	_shared_mats.clear()


static func create_ghost_preview(sid: String) -> Node3D:
	var def := get_def(sid)
	var root := Node3D.new()
	root.name = "Ghost_%s" % sid
	var rad := float(def.get("radius", 2.0))
	var h := float(def.get("height", 3.5))
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.albedo_color = Color(0.18, 1.0, 0.45, 0.38)
	ghost_mat.emission_enabled = true
	ghost_mat.emission = Color(0.18, 1.0, 0.45)
	ghost_mat.emission_energy_multiplier = 1.4
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var body := MeshInstance3D.new()
	if sid == "shield_wall":
		var bm := BoxMesh.new()
		bm.size = Vector3(rad * 2.1, h, 1.4)
		bm.material = ghost_mat
		body.mesh = bm
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = rad * 0.72
		cm.bottom_radius = rad * 0.95
		cm.height = h
		cm.material = ghost_mat
		body.mesh = cm
	body.position.y = h * 0.5
	body.name = "Body"
	root.add_child(body)

	# Range ring preview for turrets & cryo pylons
	var rng := float(def.get("range", 0.0))
	if rng > 0.0:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = maxf(0.5, rng - 0.35)
		tm.outer_radius = rng
		tm.rings = 32
		tm.ring_segments = 6
		tm.material = ghost_mat
		ring.mesh = tm
		ring.position.y = 0.12
		ring.name = "RangeRing"
		root.add_child(ring)

	root.set_meta("ghost_mat", ghost_mat)
	return root


static func set_ghost_valid(ghost: Node3D, valid: bool) -> void:
	if ghost == null or not is_instance_valid(ghost):
		return
	var gmat := ghost.get_meta("ghost_mat", null) as StandardMaterial3D
	if gmat == null:
		return
	var col := Color(0.18, 1.0, 0.45, 0.42) if valid else Color(1.0, 0.22, 0.24, 0.46)
	gmat.albedo_color = col
	gmat.emission = Color(col.r, col.g, col.b)


func setup(sid: String, world_pos: Vector3, is_enemy: bool = false) -> void:
	structure_id = sid
	team = "ENEMY" if is_enemy or sid == "hive_spire" else "ALLY"
	var def := get_def(sid)
	display_name = str(def.get("name", sid))
	max_hp = float(def.get("max_hp", 200.0))
	hp = max_hp
	radius = float(def.get("radius", 2.0))
	power_cost = int(def.get("power_cost", 0))
	power_provided = int(def.get("power_provided", 0))
	_accent_color = def.get("accent", Color(0.22, 0.90, 1.0)) as Color
	position = world_pos
	name = "Rts_%s_%d" % [sid, randi() % 99999]
	is_boss = (sid == "hive_spire")


func set_vein_link(vein_pos: Vector3) -> void:
	_vein_bonus_pos = vein_pos
	_has_vein = true


func set_powered(powered: bool) -> void:
	_is_powered = powered


func register_drone(drone: Node3D) -> void:
	_prune_drones()
	if drone != null and not _active_drones.has(drone):
		_active_drones.append(drone)


func get_active_drone_count() -> int:
	_prune_drones()
	return _active_drones.size()


func _prune_drones() -> void:
	var kept: Array[Node3D] = []
	for d in _active_drones:
		if d != null and is_instance_valid(d) and not bool(d.get("_dead")):
			kept.append(d)
	_active_drones = kept


func _ready() -> void:
	_low_quality = not CombatJuice.is_high_quality()
	add_to_group("rts_structures")
	if team == "ENEMY":
		add_to_group("enemies")
		add_to_group("hurtables")
		add_to_group("rts_hives")
	else:
		add_to_group("allies")
		add_to_group("rts_ally_structures")
		if structure_id == "command_core":
			add_to_group("rts_command_core")

	_build_collision()
	_build_visual()
	_build_hp_bar()
	_play_build_pop_in()


func _build_collision() -> void:
	var def := get_def(structure_id)
	var h := float(def.get("height", 3.5))
	var col := CollisionShape3D.new()
	if structure_id == "shield_wall":
		var box := BoxShape3D.new()
		box.size = Vector3(radius * 2.1, h, 1.4)
		col.shape = box
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = radius * 0.92
		cyl.height = h
		col.shape = cyl
	col.position.y = h * 0.5
	add_child(col)


func _build_visual() -> void:
	var def := get_def(structure_id)
	var base_col: Color = def.get("color", Color(0.24, 0.34, 0.44)) as Color
	var dark_mat := _get_outlined_mat("rts_dark_steel", Color(0.11, 0.14, 0.19), 0.65, 0.38, 0.025)
	var body_mat := _get_outlined_mat("rts_body_%s" % structure_id, base_col, 0.52, 0.40, 0.024)
	_accent_mat = _get_emissive_mat("rts_accent_%s" % structure_id, _accent_color, 2.3).duplicate() as StandardMaterial3D

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if _try_build_structure_glb(def):
		return

	match structure_id:
		"scrap_extractor":
			_build_extractor_mesh(dark_mat, body_mat)
		"power_core":
			_build_power_core_mesh(dark_mat, body_mat)
		"plasma_turret":
			_build_turret_mesh(dark_mat, body_mat)
		"cryo_pylon":
			_build_cryo_pylon_mesh(dark_mat, body_mat)
		"shield_wall":
			_build_shield_wall_mesh(dark_mat, body_mat)
		"drone_bay":
			_build_drone_bay_mesh(dark_mat, body_mat)
		"command_core":
			_build_command_core_mesh(dark_mat, body_mat)
		"hive_spire":
			_build_hive_spire_mesh(dark_mat, body_mat)


func _try_build_structure_glb(def: Dictionary) -> bool:
	if not STRUCTURE_GLB_FILES.has(structure_id):
		return false
	var glb_file := str(STRUCTURE_GLB_FILES[structure_id])
	var glb_path := GLBModelLoaderScript.PROPS_AND_UNITS_DIR.path_join(glb_file)
	if not ResourceLoader.exists(glb_path) and not FileAccess.file_exists(ProjectSettings.globalize_path(glb_path)):
		return false
	var model := GLBModelLoaderScript.load_glb(glb_path)
	if model == null:
		return false
	var target_h := float(def.get("height", 3.5))
	var max_footprint := radius * 2.1
	model.name = "StructureGLB_%s" % structure_id
	_visual_root.add_child(model)
	GLBModelLoaderScript.auto_scale_and_ground_footprint(model, target_h, max_footprint, true)
	AssetResolver.apply_cel_style(model, _accent_color)
	StylizedMaterialLibScript.apply_ink_outline_recursive(model, 0.024)

	# Preserve functional gameplay hook nodes when using GLB silhouettes.
	if structure_id == "plasma_turret":
		var head_node := model.find_child("TurretHead", true, false)
		if head_node is Node3D:
			_turret_head = head_node as Node3D
		_muzzle_point = Node3D.new()
		_muzzle_point.position = Vector3(0.0, target_h * 0.72, -radius * 0.95)
		_visual_root.add_child(_muzzle_point)
	elif structure_id == "cryo_pylon":
		_pulse_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.2
		tm.outer_radius = 1.45
		tm.rings = 28
		tm.ring_segments = 6
		tm.material = _get_emissive_mat("rts_cryo_ring", Color(0.50, 0.92, 1.0), 1.8, 0.48)
		_pulse_ring.mesh = tm
		_pulse_ring.position.y = 0.16
		_visual_root.add_child(_pulse_ring)

	return true


func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material = null, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if mat != null:
		mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_extractor_mesh(dark_mat: Material, body_mat: Material) -> void:
	var base := CylinderMesh.new()
	base.top_radius = 2.0
	base.bottom_radius = 2.4
	base.height = 0.75
	_add_part(_visual_root, base, Vector3(0.0, 0.375, 0.0), dark_mat)

	for i in range(3):
		var ang := TAU * float(i) / 3.0
		var leg := BoxMesh.new()
		leg.size = Vector3(0.45, 3.6, 0.65)
		var lx := cos(ang) * 1.45
		var lz := sin(ang) * 1.45
		_add_part(_visual_root, leg, Vector3(lx, 2.0, lz), body_mat, Vector3(0.0, -rad_to_deg(ang), 14.0))

	var cap := CylinderMesh.new()
	cap.top_radius = 0.85
	cap.bottom_radius = 1.15
	cap.height = 0.85
	_add_part(_visual_root, cap, Vector3(0.0, 3.85, 0.0), body_mat)

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 1.9, 0.0)
	_visual_root.add_child(_anim_part)
	var drill := CylinderMesh.new()
	drill.top_radius = 0.55
	drill.bottom_radius = 0.12
	drill.height = 2.6
	_add_part(_anim_part, drill, Vector3(0.0, 0.0, 0.0), _accent_mat)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.95
	ring.outer_radius = 1.2
	_add_part(_anim_part, ring, Vector3(0.0, 0.65, 0.0), _accent_mat)


func _build_power_core_mesh(dark_mat: Material, body_mat: Material) -> void:
	var plinth := CylinderMesh.new()
	plinth.top_radius = 1.9
	plinth.bottom_radius = 2.3
	plinth.height = 0.9
	_add_part(_visual_root, plinth, Vector3(0.0, 0.45, 0.0), dark_mat)

	var core := SphereMesh.new()
	core.radius = 1.05
	core.height = 2.1
	_add_part(_visual_root, core, Vector3(0.0, 2.75, 0.0), _accent_mat)

	for i in range(4):
		var ang := TAU * float(i) / 4.0
		var fin := BoxMesh.new()
		fin.size = Vector3(0.32, 3.4, 0.8)
		_add_part(_visual_root, fin, Vector3(cos(ang) * 1.45, 2.45, sin(ang) * 1.45), body_mat, Vector3(0.0, -rad_to_deg(ang), 0.0))

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 2.75, 0.0)
	_visual_root.add_child(_anim_part)
	var r1 := TorusMesh.new()
	r1.inner_radius = 1.45
	r1.outer_radius = 1.62
	_add_part(_anim_part, r1, Vector3.ZERO, _accent_mat, Vector3(28.0, 0.0, 18.0))
	var r2 := TorusMesh.new()
	r2.inner_radius = 1.45
	r2.outer_radius = 1.62
	_add_part(_anim_part, r2, Vector3.ZERO, _accent_mat, Vector3(-28.0, 90.0, 18.0))


func _build_turret_mesh(dark_mat: Material, body_mat: Material) -> void:
	var base := CylinderMesh.new()
	base.top_radius = 1.35
	base.bottom_radius = 1.85
	base.height = 1.6
	_add_part(_visual_root, base, Vector3(0.0, 0.8, 0.0), dark_mat)

	var collar := CylinderMesh.new()
	collar.top_radius = 1.15
	collar.bottom_radius = 1.25
	collar.height = 0.45
	_add_part(_visual_root, collar, Vector3(0.0, 1.8, 0.0), body_mat)

	_turret_head = Node3D.new()
	_turret_head.position = Vector3(0.0, 2.45, 0.0)
	_visual_root.add_child(_turret_head)

	var housing := BoxMesh.new()
	housing.size = Vector3(1.55, 1.05, 1.95)
	_add_part(_turret_head, housing, Vector3(0.0, 0.0, 0.15), body_mat)

	for sx in [-0.36, 0.36]:
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.14
		barrel.bottom_radius = 0.18
		barrel.height = 2.0
		_add_part(_turret_head, barrel, Vector3(sx, 0.05, -1.35), dark_mat, Vector3(90.0, 0.0, 0.0))
		var glow_tip := SphereMesh.new()
		glow_tip.radius = 0.16
		glow_tip.height = 0.32
		_add_part(_turret_head, glow_tip, Vector3(sx, 0.05, -2.35), _accent_mat)

	_muzzle_point = Node3D.new()
	_muzzle_point.position = Vector3(0.0, 0.05, -2.45)
	_turret_head.add_child(_muzzle_point)


func _build_cryo_pylon_mesh(dark_mat: Material, body_mat: Material) -> void:
	var base := CylinderMesh.new()
	base.top_radius = 1.5
	base.bottom_radius = 1.95
	base.height = 0.9
	_add_part(_visual_root, base, Vector3(0.0, 0.45, 0.0), dark_mat)

	var spire := CylinderMesh.new()
	spire.top_radius = 0.25
	spire.bottom_radius = 0.95
	spire.height = 3.6
	_add_part(_visual_root, spire, Vector3(0.0, 2.5, 0.0), body_mat)

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 4.3, 0.0)
	_visual_root.add_child(_anim_part)
	var crystal := PrismMesh.new()
	crystal.size = Vector3(1.15, 1.4, 1.15)
	_add_part(_anim_part, crystal, Vector3.ZERO, _accent_mat)

	_pulse_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.2
	tm.outer_radius = 1.45
	tm.rings = 28
	tm.ring_segments = 6
	var rmat := _get_emissive_mat("rts_cryo_ring", Color(0.50, 0.92, 1.0), 1.8, 0.48)
	tm.material = rmat
	_pulse_ring.mesh = tm
	_pulse_ring.position.y = 0.16
	_visual_root.add_child(_pulse_ring)


func _build_shield_wall_mesh(dark_mat: Material, body_mat: Material) -> void:
	for sx in [-2.4, 2.4]:
		var pillar := BoxMesh.new()
		pillar.size = Vector3(1.1, 3.1, 1.45)
		_add_part(_visual_root, pillar, Vector3(sx, 1.55, 0.0), dark_mat)

	var bottom_bar := BoxMesh.new()
	bottom_bar.size = Vector3(5.6, 1.25, 1.2)
	_add_part(_visual_root, bottom_bar, Vector3(0.0, 0.625, 0.0), body_mat)

	var shield_panel := BoxMesh.new()
	shield_panel.size = Vector3(4.2, 1.85, 0.28)
	var smat := _get_emissive_mat("rts_shield_panel", Color(0.18, 0.86, 1.0), 1.55, 0.46)
	_add_part(_visual_root, shield_panel, Vector3(0.0, 2.05, 0.0), smat)


func _build_drone_bay_mesh(dark_mat: Material, body_mat: Material) -> void:
	var pad := BoxMesh.new()
	pad.size = Vector3(5.4, 0.7, 5.4)
	_add_part(_visual_root, pad, Vector3(0.0, 0.35, 0.0), dark_mat)

	for sx in [-2.1, 2.1]:
		var wall := BoxMesh.new()
		wall.size = Vector3(1.0, 2.8, 4.4)
		_add_part(_visual_root, wall, Vector3(sx, 1.8, 0.0), body_mat)

	var roof := BoxMesh.new()
	roof.size = Vector3(5.4, 0.65, 3.2)
	_add_part(_visual_root, roof, Vector3(0.0, 3.35, 0.6), dark_mat)

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 3.9, 0.6)
	_visual_root.add_child(_anim_part)
	var beacon := TorusMesh.new()
	beacon.inner_radius = 1.0
	beacon.outer_radius = 1.22
	_add_part(_anim_part, beacon, Vector3.ZERO, _accent_mat)


func _build_command_core_mesh(dark_mat: Material, body_mat: Material) -> void:
	var deck := CylinderMesh.new()
	deck.top_radius = 5.0
	deck.bottom_radius = 5.8
	deck.height = 1.1
	_add_part(_visual_root, deck, Vector3(0.0, 0.55, 0.0), dark_mat)

	var citadel := CylinderMesh.new()
	citadel.top_radius = 2.8
	citadel.bottom_radius = 3.9
	citadel.height = 4.5
	_add_part(_visual_root, citadel, Vector3(0.0, 3.1, 0.0), body_mat)

	for i in range(4):
		var ang := TAU * float(i) / 4.0 + PI * 0.25
		var fin := BoxMesh.new()
		fin.size = Vector3(0.9, 7.6, 1.8)
		_add_part(_visual_root, fin, Vector3(cos(ang) * 3.4, 4.1, sin(ang) * 3.4), dark_mat, Vector3(0.0, -rad_to_deg(ang), 0.0))

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 7.4, 0.0)
	_visual_root.add_child(_anim_part)
	var orb := SphereMesh.new()
	orb.radius = 1.35
	orb.height = 2.7
	_add_part(_anim_part, orb, Vector3.ZERO, _accent_mat)
	var halo := TorusMesh.new()
	halo.inner_radius = 2.1
	halo.outer_radius = 2.38
	_add_part(_anim_part, halo, Vector3.ZERO, _accent_mat, Vector3(22.0, 0.0, 0.0))

	var ring := TorusMesh.new()
	ring.inner_radius = 5.9
	ring.outer_radius = 6.25
	var rmat := _get_emissive_mat("rts_core_ring", Color(0.20, 0.94, 1.0), 1.9, 0.65)
	_add_part(_visual_root, ring, Vector3(0.0, 0.14, 0.0), rmat)


func _build_hive_spire_mesh(dark_mat: Material, body_mat: Material) -> void:
	var mound := CylinderMesh.new()
	mound.top_radius = 3.2
	mound.bottom_radius = 5.4
	mound.height = 1.8
	_add_part(_visual_root, mound, Vector3(0.0, 0.9, 0.0), dark_mat)

	var spire := CylinderMesh.new()
	spire.top_radius = 0.7
	spire.bottom_radius = 2.8
	spire.height = 9.2
	_add_part(_visual_root, spire, Vector3(0.0, 5.8, 0.0), body_mat)

	for i in range(4):
		var ang := TAU * float(i) / 4.0
		var claw := BoxMesh.new()
		claw.size = Vector3(0.75, 6.2, 1.55)
		_add_part(_visual_root, claw, Vector3(cos(ang) * 2.8, 3.6, sin(ang) * 2.8), dark_mat, Vector3(0.0, -rad_to_deg(ang), -18.0))

	_anim_part = Node3D.new()
	_anim_part.position = Vector3(0.0, 10.6, 0.0)
	_visual_root.add_child(_anim_part)
	var eye := SphereMesh.new()
	eye.radius = 1.25
	eye.height = 2.5
	_add_part(_anim_part, eye, Vector3.ZERO, _accent_mat)
	var crown := TorusMesh.new()
	crown.inner_radius = 2.0
	crown.outer_radius = 2.3
	_add_part(_anim_part, crown, Vector3.ZERO, _accent_mat, Vector3(18.0, 0.0, 0.0))

	var ground_ring := TorusMesh.new()
	ground_ring.inner_radius = 5.5
	ground_ring.outer_radius = 5.9
	var hmat := _get_emissive_mat("rts_hive_ring", Color(1.0, 0.18, 0.30), 2.0, 0.62)
	_add_part(_visual_root, ground_ring, Vector3(0.0, 0.15, 0.0), hmat)


func _build_hp_bar() -> void:
	var def := get_def(structure_id)
	var h := float(def.get("height", 3.5))
	var bar_w := clampf(radius * 1.6, 2.8, 7.6)
	var bar_h := 0.42 if structure_id in ["command_core", "hive_spire"] else 0.30

	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, h + 1.35, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_q := QuadMesh.new()
	bg_q.size = Vector2(bar_w + 0.18, bar_h + 0.14)
	var bg_m := StandardMaterial3D.new()
	bg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_m.albedo_color = Color(0.04, 0.06, 0.10, 0.90)
	bg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_q.material = bg_m
	bg.mesh = bg_q
	_hp_bar_root.add_child(bg)

	_hp_fill_mesh = MeshInstance3D.new()
	var fg_q := QuadMesh.new()
	fg_q.size = Vector2(bar_w, bar_h)
	var fg_m := StandardMaterial3D.new()
	fg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fg_m.albedo_color = Color(1.0, 0.24, 0.32) if team == "ENEMY" else Color(0.20, 0.94, 0.65)
	fg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fg_q.material = fg_m
	_hp_fill_mesh.mesh = fg_q
	_hp_fill_mesh.position.z = 0.02
	_hp_bar_root.add_child(_hp_fill_mesh)

	_hp_bar_root.visible = (structure_id in ["command_core", "hive_spire"])


func _update_hp_bar() -> void:
	if _hp_bar_root == null or _hp_fill_mesh == null:
		return
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_root.visible = (ratio < 0.999) or (structure_id in ["command_core", "hive_spire"])
	_hp_fill_mesh.scale.x = maxf(0.001, ratio)
	var mat := (_hp_fill_mesh.mesh as QuadMesh).material as StandardMaterial3D
	if mat != null:
		if team == "ENEMY":
			mat.albedo_color = Color(1.0, 0.22, 0.30).lerp(Color(1.0, 0.56, 0.16), 1.0 - ratio)
		else:
			mat.albedo_color = Color(1.0, 0.26, 0.26).lerp(Color(0.20, 0.94, 0.65), ratio)


func _play_build_pop_in() -> void:
	if _visual_root == null or structure_id in ["command_core", "hive_spire"]:
		return
	_visual_root.scale = Vector3(0.2, 0.05, 0.2)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.32)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_anim_time += delta
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _accent_mat != null:
			_accent_mat.emission_energy_multiplier = 4.6 if _hit_flash_timer > 0.0 else (2.3 if _is_powered else 0.45)

	if _anim_part != null:
		match structure_id:
			"scrap_extractor":
				var spd := 4.5 if _is_powered else 0.3
				_anim_part.rotation.y += delta * spd
				_anim_part.position.y = 1.85 + sin(_anim_time * 5.0) * (0.28 if _is_powered else 0.02)
			"power_core":
				_anim_part.rotation.y += delta * 1.4
				_anim_part.rotation.x = sin(_anim_time * 0.9) * 0.18
			"cryo_pylon":
				_anim_part.rotation.y += delta * 1.8
				_anim_part.position.y = 4.25 + sin(_anim_time * 2.8) * 0.22
			"drone_bay":
				_anim_part.rotation.y += delta * 1.2
			"command_core":
				_anim_part.rotation.y += delta * 0.8
				_anim_part.position.y = 7.4 + sin(_anim_time * 2.0) * 0.28
			"hive_spire":
				_anim_part.rotation.y -= delta * 1.1
				_anim_part.position.y = 10.6 + sin(_anim_time * 2.4) * 0.32

	if not _is_powered and structure_id not in ["power_core", "shield_wall", "command_core", "hive_spire"]:
		return

	match structure_id:
		"scrap_extractor":
			var rate := float(get_def(structure_id).get("scrap_per_sec", 18.0))
			scrap_generated.emit(rate * delta)
		"plasma_turret":
			_tick_plasma_turret(delta)
		"cryo_pylon":
			_tick_cryo_pylon(delta)
		"drone_bay":
			_tick_drone_bay(delta)


func _tick_plasma_turret(delta: float) -> void:
	_action_timer -= delta
	var def := get_def(structure_id)
	var rng := float(def.get("range", 28.0))
	var target := _find_nearest_enemy(rng)
	if target == null:
		return
	if _turret_head != null:
		var look_pos := target.global_position + Vector3(0.0, 1.4, 0.0)
		var to_t := look_pos - _turret_head.global_position
		if to_t.length_squared() > 0.01:
			var yaw := atan2(-to_t.x, -to_t.z)
			_turret_head.rotation.y = lerp_angle(_turret_head.rotation.y, yaw, clampf(delta * 10.0, 0.0, 1.0))
	if _action_timer <= 0.0:
		_action_timer = float(def.get("fire_interval", 0.42))
		var dmg := float(def.get("damage", 24.0))
		var start_p := _muzzle_point.global_position if _muzzle_point != null else (global_position + Vector3(0.0, 2.5, 0.0))
		var end_p := target.global_position + Vector3(0.0, 1.3, 0.0)
		_spawn_beam_tracer(start_p, end_p, _accent_color, 0.11, 0.09)
		if target.has_method("receive_hit"):
			target.call("receive_hit", dmg, 0, false, end_p)
		elif target.has_method("take_damage"):
			target.call("take_damage", dmg, end_p, "plasma")


func _tick_cryo_pylon(delta: float) -> void:
	_action_timer += delta
	var def := get_def(structure_id)
	var rng := float(def.get("range", 14.0))
	var interval := float(def.get("pulse_interval", 0.95))
	var phase := clampf(_action_timer / maxf(interval, 0.1), 0.0, 1.0)
	if _pulse_ring != null:
		var s := lerpf(0.8, rng * 0.72, phase)
		_pulse_ring.scale = Vector3(s, 1.0, s)
	if _action_timer < interval:
		return
	_action_timer = 0.0
	var dmg := float(def.get("damage", 16.0))
	var slow_mult := float(def.get("slow_mult", 0.55))
	for e in get_tree().get_nodes_in_group("rts_enemies"):
		if not (e is Node3D) or not is_instance_valid(e) or bool(e.get("_dead")):
			continue
		var en := e as Node3D
		if en.global_position.distance_squared_to(global_position) <= rng * rng:
			if en.has_method("apply_slow"):
				en.call("apply_slow", slow_mult, 1.6)
			if en.has_method("receive_hit"):
				en.call("receive_hit", dmg, 3, false, en.global_position + Vector3(0.0, 1.0, 0.0))


func _tick_drone_bay(delta: float) -> void:
	_prune_drones()
	var def := get_def(structure_id)
	var max_d := int(def.get("max_drones", 3))
	if _active_drones.size() >= max_d:
		_drone_timer = float(def.get("build_interval", 7.0)) * 0.5
		return
	_drone_timer -= delta
	if _drone_timer <= 0.0:
		_drone_timer = float(def.get("build_interval", 7.0))
		drone_spawn_requested.emit(self, global_position + Vector3(0.0, 2.8, -2.4))


func _find_nearest_enemy(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_d2 := max_range * max_range
	for group_name in ["rts_enemies", "rts_hives"]:
		for n in get_tree().get_nodes_in_group(group_name):
			if not (n is Node3D) or not is_instance_valid(n) or bool(n.get("_dead")):
				continue
			var n3 := n as Node3D
			var d2 := global_position.distance_squared_to(n3.global_position)
			if d2 < best_d2:
				best_d2 = d2
				best = n3
	return best


func _spawn_beam_tracer(from_pos: Vector3, to_pos: Vector3, col: Color, thickness: float, duration: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, thickness, dist)
	bm.material = _get_emissive_mat("rts_tracer_%s" % col.to_html(false), col, 3.0)
	mi.mesh = bm
	parent.add_child(mi)
	mi.global_position = from_pos + diff * 0.5
	mi.look_at(to_pos, Vector3.UP)
	var tw := parent.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.1, 0.1, 1.0), duration)
	tw.tween_callback(mi.queue_free)


func receive_hit(amount: float, _element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> bool:
	return _apply_damage(amount)


func take_damage(amount: float, _arg1: Variant = 0, _arg2: Variant = false) -> bool:
	return _apply_damage(amount)


func _apply_damage(amount: float) -> bool:
	if _dead or amount <= 0.0:
		return _dead
	hp = maxf(0.0, hp - amount)
	_hit_flash_timer = 0.12
	_update_hp_bar()
	if hp <= 0.0:
		_die()
		return true
	return false


func _die() -> void:
	if _dead:
		return
	_dead = true
	var parent := get_parent()
	if parent != null:
		var count := 6 if _low_quality else 10
		var burst_mat := _get_emissive_mat("rts_debris_%s" % _accent_color.to_html(false), _accent_color, 2.4)
		for i in range(count):
			var shard := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * randf_range(0.35, 0.78)
			bm.material = burst_mat
			shard.mesh = bm
			parent.add_child(shard)
			shard.global_position = global_position + Vector3(randf_range(-1.2, 1.2), randf_range(0.8, 3.2), randf_range(-1.2, 1.2))
			var tw := parent.create_tween()
			var dest := shard.global_position + Vector3(randf_range(-5.5, 5.5), randf_range(1.5, 5.5), randf_range(-5.5, 5.5))
			tw.tween_property(shard, "global_position", dest, 0.55)
			tw.parallel().tween_property(shard, "scale", Vector3.ZERO, 0.55)
			tw.tween_callback(shard.queue_free)
	destroyed.emit(self)
	queue_free()
