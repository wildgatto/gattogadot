class_name PlayerBodyVisual
extends Node3D

## Articulated Rogue AI Chassis player body rig for third-person views and first-person shadow casting.
## Supports GLB hot-swapping from res://packs/base_campaign/assets/models/player/ while keeping
## live jetpack thruster FX, right-hand world weapon mount, and visor/core cosmetic tinting.

const PLAYER_MODELS_DIR: String = "res://packs/base_campaign/assets/models/player"
const HERO_MODEL_PATH: String = "res://packs/base_campaign/assets/models/player/00_hero_player_chassis.glb"
const DEFAULT_SKIN_ID: String = "default_chassis"
const CodexAchievementsScript = preload("res://core/progression/codex_achievements.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const ProceduralLocomotionScript = preload("res://core/visuals/procedural_locomotion.gd")
const WeaponViewmodelScript = preload("res://core/combat/weapon_viewmodel.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const TARGET_HEIGHT: float = 1.8
const PRESIDENT_GLB_TARGET_HEIGHT: float = 1.85
const DEFAULT_WORLD_WEAPON_LENGTH: float = 0.92
const WORLD_WEAPON_TARGET_LENGTHS: Dictionary = {
	"scatter_shotgun": 0.95,
	"rail_sniper": 1.05,
	"plasma_launcher": 1.02,
	"volt_smg": 0.85,
	"assault_rifle": 0.95,
	"revolver_handcannon": 0.85,
	"rotary_minigun": 1.05,
	"cryo_emitter": 0.94,
	"shock_blade": 0.88,
	"harvester_gauntlet": 0.85,
}

const STARTER_SKINS: Array[Dictionary] = [
	{
		"id": "default_chassis",
		"name": "Rogue AI Chassis",
		"desc": "White & safety-orange chassis with articulated jetpack.",
		"model_path": "res://packs/base_campaign/assets/models/player/00_hero_player_chassis.glb",
		"portrait_path": "res://packs/base_campaign/assets/ui/player/player_chassis_hero.jpg",
		"target_height": 1.8,
		"primary_color": Color(0.92, 0.94, 0.97),
		"accent_color": Color(1.0, 0.42, 0.12),
		"dark_color": Color(0.16, 0.19, 0.24),
		"visor_color": Color(0.13, 0.83, 0.93),
	},
	{
		"id": "male_ranger",
		"name": "Male Cyber-Ranger",
		"desc": "Tactical armored vest with field optics & comms rig.",
		"model_path": "res://packs/base_campaign/assets/models/player/01_player_male_ranger.glb",
		"portrait_path": "res://packs/base_campaign/assets/ui/player/player_male_ranger.jpg",
		"target_height": 1.8,
		"primary_color": Color(0.28, 0.34, 0.30),
		"accent_color": Color(0.96, 0.64, 0.18),
		"dark_color": Color(0.14, 0.16, 0.18),
		"visor_color": Color(0.24, 0.92, 1.0),
	},
	{
		"id": "female_vanguard",
		"name": "Female Cyber-Vanguard",
		"desc": "Slim agile frame with swept aero fin & teal plating.",
		"model_path": "res://packs/base_campaign/assets/models/player/02_player_female_vanguard.glb",
		"portrait_path": "res://packs/base_campaign/assets/ui/player/player_female_vanguard.jpg",
		"target_height": 1.8,
		"primary_color": Color(0.84, 0.90, 0.96),
		"accent_color": Color(0.10, 0.78, 0.84),
		"dark_color": Color(0.16, 0.20, 0.28),
		"visor_color": Color(0.28, 0.96, 0.88),
	},
	{
		"id": "heavy_enforcer",
		"name": "Heavy Mecha-Enforcer",
		"desc": "Wide heavy pauldrons & reinforced blast plating (1.95m).",
		"model_path": "res://packs/base_campaign/assets/models/player/03_player_heavy_enforcer.glb",
		"portrait_path": "res://packs/base_campaign/assets/ui/player/player_heavy_enforcer.jpg",
		"target_height": 1.95,
		"primary_color": Color(0.42, 0.45, 0.50),
		"accent_color": Color(1.0, 0.48, 0.08),
		"dark_color": Color(0.13, 0.14, 0.17),
		"visor_color": Color(1.0, 0.68, 0.18),
	},
]

static var _starter_portrait_cache: Dictionary = {}

const DEFAULT_WHITE_ARMOR: Color = Color(0.92, 0.94, 0.97)
const DEFAULT_ORANGE_ACCENT: Color = Color(1.0, 0.42, 0.12)
const DEFAULT_GUNMETAL: Color = Color(0.16, 0.19, 0.24)
const DEFAULT_VISOR_CYAN: Color = Color(0.13, 0.83, 0.93)

const ELEMENT_COLORS: Array[Color] = [
	Color(1.0, 1.0, 1.0),     # KINETIC
	Color(1.0, 0.38, 0.15),   # INCENDIARY
	Color(0.18, 0.90, 1.0),   # SHOCK
	Color(0.55, 1.0, 0.20),   # CORROSIVE
	Color(0.70, 0.95, 1.0),   # CRYO
	Color(0.95, 0.24, 0.88),  # RADIATION
]

# Required articulated pivots
var torso_pivot: Node3D = null
var head_pivot: Node3D = null
var left_arm_pivot: Node3D = null
var right_arm_pivot: Node3D = null
var left_leg_pivot: Node3D = null
var right_leg_pivot: Node3D = null
var world_weapon_mount: Node3D = null
var muzzle_point: Marker3D = null

const RIGHT_HAND_BONE_CANDIDATES: Array[String] = [
	"hand_r",
	"righthand",
	"mixamorig:righthand",
	"hand.r",
	"r_hand",
	"right_hand",
	"b_r_hand",
]
const RIGHT_FOREARM_FALLBACK_CANDIDATES: Array[String] = [
	"lowerarm_r",
	"rightforearm",
	"mixamorig:rightforearm",
	"forearm.r",
	"r_forearm",
	"lower_arm_r",
]
const HAND_GRIP_LOCAL_POS: Vector3 = Vector3(0.0, 0.04, -0.02)
const HAND_GRIP_LOCAL_ROT_DEG: Vector3 = Vector3(-90.0, 0.0, 0.0)

var _procedural_root: Node3D = null
var _glb_root: Node3D = null
var _glb_anim_player: AnimationPlayer = null
var _using_glb: bool = false
var _weapon_bone_attachment: BoneAttachment3D = null
var _using_hand_attachment: bool = false
var _attached_bone_name: String = ""
var _hand_mount_inv_scale: Vector3 = Vector3.ONE
var _jetpack_fx_root: Node3D = null
var _left_thruster_cone: MeshInstance3D = null
var _right_thruster_cone: MeshInstance3D = null
var _left_thruster_core: MeshInstance3D = null
var _right_thruster_core: MeshInstance3D = null
var _thruster_light: OmniLight3D = null

# Materials for live cosmetic and weapon elemental syncing
var _armor_white_mat: StandardMaterial3D = null
var _armor_orange_mat: StandardMaterial3D = null
var _joint_dark_mat: StandardMaterial3D = null
var _faceplate_mat: StandardMaterial3D = null
var _visor_mat: StandardMaterial3D = null
var _core_mat: StandardMaterial3D = null
var _weapon_body_mat: StandardMaterial3D = null
var _weapon_trim_mat: StandardMaterial3D = null
var _weapon_elem_mat: StandardMaterial3D = null
var _thruster_outer_mat: StandardMaterial3D = null
var _thruster_inner_mat: StandardMaterial3D = null

# World weapon silhouette pieces (GLB preferred, procedural fallback)
var _weapon_mesh_root: Node3D = null
var _weapon_glb_node: Node3D = null
var _weapon_using_glb: bool = false
var _current_weapon_archetype: String = ""
var _weapon_glb_rim_mats: Array[ShaderMaterial] = []
var _weapon_barrel: MeshInstance3D = null
var _weapon_receiver: MeshInstance3D = null
var _weapon_stock: MeshInstance3D = null
var _weapon_mag: MeshInstance3D = null
var _weapon_strip: MeshInstance3D = null
var _active_element_color: Color = Color(0.18, 0.90, 1.0)
var _active_cosmetic_id: String = "default_cyan"
var _active_skin_id: String = DEFAULT_SKIN_ID
var _skin_headgear_root: Node3D = null
var _skin_torso_root: Node3D = null
var _skin_trim_mat: StandardMaterial3D = null
var _skin_accent_color: Color = DEFAULT_ORANGE_ACCENT
var _skin_base_white: Color = DEFAULT_WHITE_ARMOR
var _skin_base_dark: Color = DEFAULT_GUNMETAL
var _skin_uses_president_palette: bool = false
var _skin_uses_starter_custom_palette: bool = false
var _skin_visor_default: Color = DEFAULT_VISOR_CYAN
var _last_cosmetic_spec: Dictionary = {}

# Cached geometry instances for shadows-only toggle
var _geometry_nodes: Array[GeometryInstance3D] = []
var _thruster_nodes: Array[Node3D] = []
var _shadows_only: bool = true
var _seated_in_vehicle: bool = false

# Animation state
var _stride_phase: float = 0.0
var _idle_time: float = 0.0
var _recoil_kick: float = 0.0
var _thruster_intensity: float = 0.0
var _loco: ProceduralLocomotionScript = ProceduralLocomotionScript.new()
var _was_on_floor: bool = true
var _base_torso_pos: Vector3 = Vector3(0.0, 0.92, 0.0)
var _base_head_pos: Vector3 = Vector3(0.0, 0.44, 0.0)
var _base_left_arm_pos: Vector3 = Vector3(-0.27, 0.30, 0.0)
var _base_right_arm_pos: Vector3 = Vector3(0.27, 0.30, 0.0)
var _base_left_leg_pos: Vector3 = Vector3(-0.13, 0.88, 0.0)
var _base_right_leg_pos: Vector3 = Vector3(0.13, 0.88, 0.0)
var _base_weapon_pos: Vector3 = Vector3(0.02, -0.50, -0.02)


func _ready() -> void:
	name = "PlayerBodyVisual"
	position = Vector3(0.0, -0.9, 0.0)
	_init_materials()
	_build_procedural_rig()
	_build_jetpack_thruster_fx()
	_build_world_weapon_mesh()
	_connect_save_signals()
	var initial_skin := DEFAULT_SKIN_ID
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_equipped_player_skin"):
		initial_skin = str(sm.call("get_equipped_player_skin"))
	apply_player_skin(initial_skin)
	refresh_cosmetic()
	set_first_person_shadows_only(_shadows_only)


func _exit_tree() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_signal("player_skin_changed") and sm.is_connected("player_skin_changed", _on_player_skin_changed):
		sm.disconnect("player_skin_changed", _on_player_skin_changed)


func _connect_save_signals() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_signal("player_skin_changed") and not sm.is_connected("player_skin_changed", _on_player_skin_changed):
		sm.connect("player_skin_changed", _on_player_skin_changed)


func _on_player_skin_changed(skin_id: String) -> void:
	apply_player_skin(skin_id)


func _init_materials() -> void:
	_armor_white_mat = _make_mat(DEFAULT_WHITE_ARMOR, 0.12, 0.42)
	_armor_orange_mat = _make_mat(DEFAULT_ORANGE_ACCENT, 0.18, 0.38)
	_joint_dark_mat = _make_mat(DEFAULT_GUNMETAL, 0.62, 0.44)
	_faceplate_mat = _make_mat(Color(0.08, 0.10, 0.14), 0.72, 0.30)

	_visor_mat = _make_emissive_mat(DEFAULT_VISOR_CYAN, 2.2)
	_core_mat = _make_emissive_mat(DEFAULT_VISOR_CYAN, 2.5)

	_weapon_body_mat = _make_mat(Color(0.22, 0.26, 0.32), 0.68, 0.34)
	_weapon_trim_mat = _make_mat(DEFAULT_ORANGE_ACCENT, 0.25, 0.42)
	_weapon_elem_mat = _make_emissive_mat(_active_element_color, 2.8)
	_skin_trim_mat = _make_mat(Color(0.84, 0.68, 0.22), 0.72, 0.30)

	_thruster_outer_mat = _make_emissive_mat(Color(0.18, 0.88, 1.0), 3.2)
	_thruster_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_thruster_outer_mat.albedo_color = Color(0.18, 0.88, 1.0, 0.72)
	_thruster_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_thruster_inner_mat = _make_emissive_mat(Color(1.0, 0.56, 0.16), 4.2)
	_thruster_inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_thruster_inner_mat.albedo_color = Color(1.0, 0.56, 0.16, 0.88)
	_thruster_inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _make_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.2
	return mat


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, node_name: String, top_r: float, bot_r: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = segs
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, segs: int = 14) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segs
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_capsule(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build_procedural_rig() -> void:
	_procedural_root = Node3D.new()
	_procedural_root.name = "ProceduralChassis"
	add_child(_procedural_root)

	# --- TorsoPivot (waist/spine origin, facing -Z) ---
	torso_pivot = Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = _base_torso_pos
	add_child(torso_pivot)

	var torso_mesh_root := Node3D.new()
	torso_mesh_root.name = "TorsoMeshes"
	torso_pivot.add_child(torso_mesh_root)

	# Pelvis & mechanical spine
	_add_box(torso_mesh_root, "PelvisBlock", Vector3(0.30, 0.14, 0.22), Vector3(0.0, -0.02, 0.0), _joint_dark_mat)
	_add_box(torso_mesh_root, "PelvisPlateFront", Vector3(0.24, 0.11, 0.05), Vector3(0.0, -0.02, -0.115), _armor_white_mat)
	_add_box(torso_mesh_root, "PelvisTrimBelt", Vector3(0.33, 0.05, 0.25), Vector3(0.0, 0.06, 0.0), _armor_orange_mat)
	_add_cyl(torso_mesh_root, "SpinePiston", 0.085, 0.095, 0.18, Vector3(0.0, 0.13, 0.0), _joint_dark_mat)

	# Segmented white & safety-orange chest armor
	_add_box(torso_mesh_root, "ChestCoreFrame", Vector3(0.36, 0.30, 0.24), Vector3(0.0, 0.27, 0.0), _joint_dark_mat)
	_add_box(torso_mesh_root, "ChestPlateFront", Vector3(0.40, 0.24, 0.08), Vector3(0.0, 0.29, -0.11), _armor_white_mat, Vector3(-6.0, 0.0, 0.0))
	_add_box(torso_mesh_root, "ChestPlateUpper", Vector3(0.44, 0.11, 0.14), Vector3(0.0, 0.37, -0.05), _armor_white_mat)
	_add_box(torso_mesh_root, "ChestStripeLeft", Vector3(0.09, 0.18, 0.03), Vector3(-0.14, 0.29, -0.15), _armor_orange_mat)
	_add_box(torso_mesh_root, "ChestStripeRight", Vector3(0.09, 0.18, 0.03), Vector3(0.14, 0.29, -0.15), _armor_orange_mat)
	_add_cyl(torso_mesh_root, "NeckCollar", 0.10, 0.13, 0.08, Vector3(0.0, 0.43, 0.0), _armor_orange_mat)

	# Glowing cyan chest core reactor
	_add_cyl(torso_mesh_root, "ChestCoreHousing", 0.072, 0.072, 0.05, Vector3(0.0, 0.29, -0.145), _joint_dark_mat, Vector3(90.0, 0.0, 0.0))
	_add_cyl(torso_mesh_root, "ChestCoreGlow", 0.052, 0.052, 0.055, Vector3(0.0, 0.29, -0.155), _core_mat, Vector3(90.0, 0.0, 0.0))

	# Compact twin backpack jetpack housing (+Z is back)
	_add_box(torso_mesh_root, "JetpackFrame", Vector3(0.32, 0.26, 0.13), Vector3(0.0, 0.27, 0.16), _joint_dark_mat)
	_add_box(torso_mesh_root, "JetpackCap", Vector3(0.28, 0.09, 0.14), Vector3(0.0, 0.38, 0.16), _armor_white_mat)
	_add_box(torso_mesh_root, "JetpackStripe", Vector3(0.24, 0.06, 0.04), Vector3(0.0, 0.26, 0.23), _armor_orange_mat)
	_add_cyl(torso_mesh_root, "JetpackCoreLight", 0.044, 0.044, 0.035, Vector3(0.0, 0.31, 0.228), _core_mat, Vector3(90.0, 0.0, 0.0))
	_add_cyl(torso_mesh_root, "JetpackPodLeft", 0.058, 0.068, 0.24, Vector3(-0.14, 0.23, 0.19), _armor_white_mat, Vector3(-12.0, 0.0, 0.0))
	_add_cyl(torso_mesh_root, "JetpackPodRight", 0.058, 0.068, 0.24, Vector3(0.14, 0.23, 0.19), _armor_white_mat, Vector3(-12.0, 0.0, 0.0))
	_add_cyl(torso_mesh_root, "JetpackNozzleLeft", 0.050, 0.062, 0.07, Vector3(-0.14, 0.095, 0.22), _joint_dark_mat, Vector3(-12.0, 0.0, 0.0))
	_add_cyl(torso_mesh_root, "JetpackNozzleRight", 0.050, 0.062, 0.07, Vector3(0.14, 0.095, 0.22), _joint_dark_mat, Vector3(-12.0, 0.0, 0.0))

	# --- HeadPivot ---
	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = _base_head_pos
	torso_pivot.add_child(head_pivot)

	var head_mesh_root := Node3D.new()
	head_mesh_root.name = "HeadMeshes"
	head_pivot.add_child(head_mesh_root)

	_skin_headgear_root = Node3D.new()
	_skin_headgear_root.name = "SkinHeadgear"
	head_pivot.add_child(_skin_headgear_root)

	_skin_torso_root = Node3D.new()
	_skin_torso_root.name = "SkinTorsoAccents"
	torso_pivot.add_child(_skin_torso_root)

	_add_cyl(head_mesh_root, "NeckStem", 0.055, 0.065, 0.09, Vector3(0.0, 0.03, 0.0), _joint_dark_mat)
	# Rounded helmet dome
	_add_sphere(head_mesh_root, "HelmetShell", 0.165, 0.31, Vector3(0.0, 0.20, 0.01), _armor_white_mat)
	_add_box(head_mesh_root, "HelmetCrest", Vector3(0.065, 0.06, 0.24), Vector3(0.0, 0.34, 0.02), _armor_orange_mat)
	_add_box(head_mesh_root, "HelmetEarLeft", Vector3(0.05, 0.095, 0.10), Vector3(-0.165, 0.19, 0.02), _armor_orange_mat)
	_add_box(head_mesh_root, "HelmetEarRight", Vector3(0.05, 0.095, 0.10), Vector3(0.165, 0.19, 0.02), _armor_orange_mat)
	_add_box(head_mesh_root, "HelmetBackPlate", Vector3(0.18, 0.16, 0.07), Vector3(0.0, 0.19, 0.145), _joint_dark_mat)
	_add_cyl(head_mesh_root, "HelmetAntenna", 0.01, 0.015, 0.16, Vector3(0.165, 0.31, 0.06), _joint_dark_mat, Vector3(-12.0, 0.0, -8.0))
	# Recessed dark faceplate & glowing cyan visor slit (-Z front)
	_add_box(head_mesh_root, "Faceplate", Vector3(0.21, 0.13, 0.08), Vector3(0.0, 0.185, -0.125), _faceplate_mat)
	_add_box(head_mesh_root, "VisorSlit", Vector3(0.205, 0.042, 0.045), Vector3(0.0, 0.205, -0.158), _visor_mat)
	_add_box(head_mesh_root, "ChinGuard", Vector3(0.16, 0.06, 0.09), Vector3(0.0, 0.115, -0.115), _armor_white_mat)

	# --- LeftArmPivot ---
	left_arm_pivot = Node3D.new()
	left_arm_pivot.name = "LeftArmPivot"
	left_arm_pivot.position = _base_left_arm_pos
	torso_pivot.add_child(left_arm_pivot)

	_build_arm_geometry(left_arm_pivot, -1.0)

	# --- RightArmPivot ---
	right_arm_pivot = Node3D.new()
	right_arm_pivot.name = "RightArmPivot"
	right_arm_pivot.position = _base_right_arm_pos
	torso_pivot.add_child(right_arm_pivot)

	_build_arm_geometry(right_arm_pivot, 1.0)

	# --- WorldWeaponMount (attached to RightArmPivot so it swings & recoils with the hand) ---
	world_weapon_mount = Node3D.new()
	world_weapon_mount.name = "WorldWeaponMount"
	world_weapon_mount.position = _base_weapon_pos
	right_arm_pivot.add_child(world_weapon_mount)

	# --- LeftLegPivot ---
	left_leg_pivot = Node3D.new()
	left_leg_pivot.name = "LeftLegPivot"
	left_leg_pivot.position = _base_left_leg_pos
	add_child(left_leg_pivot)

	_build_leg_geometry(left_leg_pivot)

	# --- RightLegPivot ---
	right_leg_pivot = Node3D.new()
	right_leg_pivot.name = "RightLegPivot"
	right_leg_pivot.position = _base_right_leg_pos
	add_child(right_leg_pivot)

	_build_leg_geometry(right_leg_pivot)


func _build_arm_geometry(pivot: Node3D, side_sign: float) -> void:
	var arm_meshes := Node3D.new()
	arm_meshes.name = "ArmMeshes"
	pivot.add_child(arm_meshes)

	_add_sphere(arm_meshes, "ShoulderJoint", 0.068, 0.136, Vector3(0.0, 0.0, 0.0), _joint_dark_mat, 10)
	_add_box(arm_meshes, "Pauldron", Vector3(0.145, 0.10, 0.16), Vector3(side_sign * 0.03, 0.04, 0.0), _armor_orange_mat, Vector3(0.0, 0.0, -side_sign * 14.0))
	_add_capsule(arm_meshes, "UpperArm", 0.055, 0.24, Vector3(0.02 * side_sign, -0.14, 0.0), _armor_white_mat)
	_add_sphere(arm_meshes, "ElbowJoint", 0.052, 0.104, Vector3(0.02 * side_sign, -0.26, 0.0), _joint_dark_mat, 10)
	_add_box(arm_meshes, "ForearmGuard", Vector3(0.105, 0.23, 0.105), Vector3(0.02 * side_sign, -0.37, -0.02), _armor_white_mat)
	_add_box(arm_meshes, "WristBand", Vector3(0.11, 0.045, 0.11), Vector3(0.02 * side_sign, -0.45, -0.02), _armor_orange_mat)
	_add_box(arm_meshes, "HandGauntlet", Vector3(0.09, 0.09, 0.10), Vector3(0.02 * side_sign, -0.52, -0.02), _joint_dark_mat)


func _build_leg_geometry(pivot: Node3D) -> void:
	var leg_meshes := Node3D.new()
	leg_meshes.name = "LegMeshes"
	pivot.add_child(leg_meshes)

	_add_sphere(leg_meshes, "HipJoint", 0.072, 0.144, Vector3(0.0, 0.0, 0.0), _joint_dark_mat, 10)
	_add_box(leg_meshes, "ThighArmor", Vector3(0.145, 0.34, 0.16), Vector3(0.0, -0.19, 0.0), _armor_white_mat)
	_add_box(leg_meshes, "KneeGuard", Vector3(0.13, 0.11, 0.09), Vector3(0.0, -0.39, -0.055), _armor_orange_mat)
	_add_sphere(leg_meshes, "KneeJoint", 0.062, 0.124, Vector3(0.0, -0.40, 0.01), _joint_dark_mat, 10)
	_add_cyl(leg_meshes, "ShinPiston", 0.056, 0.048, 0.36, Vector3(0.0, -0.60, 0.01), _joint_dark_mat)
	_add_box(leg_meshes, "ShinArmor", Vector3(0.125, 0.28, 0.10), Vector3(0.0, -0.60, -0.04), _armor_white_mat)
	# Boot grounded so bottom sits right at y = 0.0 relative to PlayerBodyVisual root (pivot is at y = 0.88)
	_add_box(leg_meshes, "BootHeel", Vector3(0.14, 0.10, 0.15), Vector3(0.0, -0.83, 0.02), _joint_dark_mat)
	_add_box(leg_meshes, "BootToe", Vector3(0.145, 0.09, 0.14), Vector3(0.0, -0.835, -0.095), _armor_orange_mat)


func _build_jetpack_thruster_fx() -> void:
	_jetpack_fx_root = Node3D.new()
	_jetpack_fx_root.name = "JetpackThrusterFX"
	torso_pivot.add_child(_jetpack_fx_root)

	_left_thruster_cone = _add_cyl(_jetpack_fx_root, "LeftThrusterCone", 0.058, 0.008, 0.52, Vector3(-0.14, -0.18, 0.28), _thruster_outer_mat, Vector3(-12.0, 0.0, 0.0), 10)
	_right_thruster_cone = _add_cyl(_jetpack_fx_root, "RightThrusterCone", 0.058, 0.008, 0.52, Vector3(0.14, -0.18, 0.28), _thruster_outer_mat, Vector3(-12.0, 0.0, 0.0), 10)
	_left_thruster_core = _add_cyl(_jetpack_fx_root, "LeftThrusterCore", 0.032, 0.004, 0.34, Vector3(-0.14, -0.10, 0.26), _thruster_inner_mat, Vector3(-12.0, 0.0, 0.0), 8)
	_right_thruster_core = _add_cyl(_jetpack_fx_root, "RightThrusterCore", 0.032, 0.004, 0.34, Vector3(0.14, -0.10, 0.26), _thruster_inner_mat, Vector3(-12.0, 0.0, 0.0), 8)

	_thruster_light = OmniLight3D.new()
	_thruster_light.name = "ThrusterGlowLight"
	_thruster_light.position = Vector3(0.0, -0.12, 0.30)
	_thruster_light.light_color = Color(1.0, 0.62, 0.22)
	_thruster_light.light_energy = 0.0
	_thruster_light.omni_range = 3.2
	_thruster_light.shadow_enabled = false
	_jetpack_fx_root.add_child(_thruster_light)

	_thruster_nodes = [_left_thruster_cone, _right_thruster_cone, _left_thruster_core, _right_thruster_core]
	for n in _thruster_nodes:
		n.visible = false
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _weapon_glb_exists(path: String) -> bool:
	if path.is_empty():
		return false
	return ResourceLoader.exists(path) or FileAccess.file_exists(ProjectSettings.globalize_path(path)) or FileAccess.file_exists(path)


static func _resolve_world_weapon_glb_path(archetype: String) -> String:
	if WeaponViewmodelScript.ARCHETYPE_GLBS.has(archetype):
		var arch_path := str(WeaponViewmodelScript.ARCHETYPE_GLBS[archetype])
		if _weapon_glb_exists(arch_path):
			return arch_path
	var preferred := AssetResolver.list_preferred_models(
		AssetResolver.DIR_WEAPONS,
		["*hero_shock_rifle*", "*AssaultRifle*", "*Rifle*", "*SciFi*", "*SMG*", "*Shotgun*", "*Pistol*"],
		WeaponViewmodelScript.EXCLUDED_PART_PATTERNS
	)
	for path in preferred:
		if _weapon_glb_exists(path):
			return path
	var all_weapons := AssetResolver.list_models(AssetResolver.DIR_WEAPONS)
	for path in all_weapons:
		if _weapon_glb_exists(path):
			return path
	return ""


static func _get_world_weapon_target_length(archetype: String) -> float:
	if WORLD_WEAPON_TARGET_LENGTHS.has(archetype):
		return float(WORLD_WEAPON_TARGET_LENGTHS[archetype])
	return DEFAULT_WORLD_WEAPON_LENGTH


func _build_world_weapon_mesh() -> void:
	if _weapon_mesh_root != null and is_instance_valid(_weapon_mesh_root):
		if _weapon_mesh_root.get_parent() != null:
			_weapon_mesh_root.get_parent().remove_child(_weapon_mesh_root)
		_weapon_mesh_root.queue_free()
	_weapon_mesh_root = Node3D.new()
	_weapon_mesh_root.name = "WorldWeaponSilhouette"
	world_weapon_mount.add_child(_weapon_mesh_root)

	muzzle_point = Marker3D.new()
	muzzle_point.name = "MuzzlePoint"
	muzzle_point.position = Vector3(0.0, 0.022, -0.68)
	_weapon_mesh_root.add_child(muzzle_point)

	_swap_world_weapon_model("")


func _clear_world_weapon_geometry() -> void:
	_weapon_glb_node = null
	_weapon_using_glb = false
	_weapon_glb_rim_mats.clear()
	_weapon_receiver = null
	_weapon_stock = null
	_weapon_barrel = null
	_weapon_mag = null
	_weapon_strip = null
	if _weapon_mesh_root == null:
		return
	for child in _weapon_mesh_root.get_children():
		if child == muzzle_point:
			continue
		_weapon_mesh_root.remove_child(child)
		child.queue_free()


func _swap_world_weapon_model(archetype: String) -> void:
	_current_weapon_archetype = archetype
	_clear_world_weapon_geometry()
	var glb_path := _resolve_world_weapon_glb_path(archetype)
	if not glb_path.is_empty():
		var glb_node := GLBModelLoaderScript.load_glb(glb_path)
		if glb_node != null:
			_weapon_glb_node = glb_node
			_weapon_glb_node.name = "WorldWeaponGLB"
			_weapon_using_glb = true
			_weapon_mesh_root.add_child(_weapon_glb_node)
			var target_len := _get_world_weapon_target_length(archetype)
			var bounds := _orient_and_scale_world_weapon(_weapon_glb_node, target_len)
			AssetResolver.apply_cel_style(_weapon_glb_node, _active_element_color)
			StylizedMaterialLibScript.apply_ink_outline_recursive(_weapon_glb_node, 0.012)
			_collect_world_weapon_rim_mats(_weapon_glb_node)

			# Subtle elemental accent rail along the top of the receiver so element swaps read clearly even on textured GLBs
			var strip_len := clampf(target_len * 0.28, 0.16, 0.30)
			var strip_y := bounds.position.y + bounds.size.y * 0.72 if bounds.size.y > 0.02 else 0.05
			var strip_z := bounds.position.z + bounds.size.z * 0.50 if bounds.size.z > 0.05 else -target_len * 0.32
			_weapon_strip = _add_box(
				_weapon_mesh_root,
				"WorldWeaponElementAccent",
				Vector3(0.026, 0.018, strip_len),
				Vector3(0.0, strip_y, strip_z),
				_weapon_elem_mat
			)

			# Place muzzle_point at embedded marker if present, otherwise at the -Z barrel tip
			var found_muzzle := false
			for marker_name in ["MuzzlePoint", "Muzzle", "BarrelTip"]:
				var found := _weapon_glb_node.find_child(marker_name, true, false)
				if found is Node3D:
					var xf := Transform3D.IDENTITY
					var cur: Node = found
					while cur != null and cur != _weapon_mesh_root:
						if cur is Node3D:
							xf = (cur as Node3D).transform * xf
						cur = cur.get_parent()
					muzzle_point.position = xf.origin
					found_muzzle = true
					break
			if not found_muzzle:
				var tip_z := bounds.position.z if bounds.size.z > 0.01 else -(target_len * 0.74)
				var tip_y := (bounds.position.y + bounds.size.y * 0.56) if bounds.size.y > 0.01 else 0.03
				muzzle_point.position = Vector3(0.0, tip_y, tip_z - 0.02)
			return

	# Fallback primitive box weapon only when zero weapon GLBs exist
	_weapon_receiver = _add_box(_weapon_mesh_root, "Receiver", Vector3(0.075, 0.115, 0.42), Vector3(0.0, 0.0, -0.16), _weapon_body_mat)
	_weapon_stock = _add_box(_weapon_mesh_root, "Stock", Vector3(0.06, 0.095, 0.20), Vector3(0.0, -0.015, 0.14), _armor_white_mat)
	_weapon_barrel = _add_cyl(_weapon_mesh_root, "Barrel", 0.022, 0.026, 0.34, Vector3(0.0, 0.022, -0.50), _joint_dark_mat, Vector3(90.0, 0.0, 0.0), 10)
	_weapon_mag = _add_box(_weapon_mesh_root, "Magazine", Vector3(0.05, 0.14, 0.08), Vector3(0.0, -0.11, -0.19), _weapon_trim_mat, Vector3(12.0, 0.0, 0.0))
	_weapon_strip = _add_box(_weapon_mesh_root, "ElementStrip", Vector3(0.082, 0.024, 0.36), Vector3(0.0, 0.036, -0.22), _weapon_elem_mat)
	if muzzle_point != null:
		muzzle_point.position = Vector3(0.0, 0.022, -0.68)


func _orient_and_scale_world_weapon(root: Node3D, target_length: float) -> AABB:
	if root == null or target_length <= 0.0:
		return AABB()
	var raw_bounds := _compute_combined_aabb(root, Transform3D.IDENTITY)
	if raw_bounds.size.length_squared() < 0.000001:
		return AABB()
	var horizontal_len := maxf(raw_bounds.size.x, raw_bounds.size.z)
	if horizontal_len <= 0.001:
		return AABB()
	root.rotation = Vector3.ZERO
	if raw_bounds.size.x > raw_bounds.size.z:
		root.rotation.y += PI * 0.5
	# Align barrel forward toward -Z to match WeaponViewmodel and right-hand grip orientation
	root.rotation.y += PI
	var factor := target_length / horizontal_len
	root.scale = Vector3.ONE * factor
	root.position = Vector3.ZERO
	var scaled_bounds := _compute_combined_aabb(root, Transform3D.IDENTITY)
	if scaled_bounds.size.length_squared() < 0.000001:
		return AABB()
	# Center X/Y near the right hand and shift Z so grip sits around z=0 and barrel extends toward -Z
	var center := scaled_bounds.position + scaled_bounds.size * 0.5
	var desired_back_z := target_length * 0.24
	var offset := Vector3(
		-center.x,
		-center.y + 0.02,
		desired_back_z - (scaled_bounds.position.z + scaled_bounds.size.z)
	)
	root.position = offset
	return AABB(scaled_bounds.position + offset, scaled_bounds.size)


func _collect_world_weapon_rim_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat is ShaderMaterial:
					var dup := (mat as ShaderMaterial).duplicate() as ShaderMaterial
					if dup != null:
						mi.set_surface_override_material(i, dup)
						_weapon_glb_rim_mats.append(dup)
	for child in node.get_children():
		_collect_world_weapon_rim_mats(child)


func is_weapon_using_glb() -> bool:
	return _weapon_using_glb


static func get_starter_skins() -> Array[Dictionary]:
	return STARTER_SKINS.duplicate(true)


static func get_starter_skin(skin_id: String) -> Dictionary:
	var clean := skin_id.strip_edges().to_lower()
	for entry in STARTER_SKINS:
		if str(entry["id"]) == clean:
			return entry.duplicate(true)
	return {}


static func is_starter_skin(skin_id: String) -> bool:
	var clean := skin_id.strip_edges().to_lower()
	for entry in STARTER_SKINS:
		if str(entry["id"]) == clean:
			return true
	return false


static func get_starter_skin_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry in STARTER_SKINS:
		ids.append(str(entry["id"]))
	return ids


static func has_starter_glb(skin_id: String) -> bool:
	var spec := get_starter_skin(skin_id)
	if spec.is_empty():
		return false
	var path := str(spec.get("model_path", ""))
	if path.is_empty():
		return false
	return ResourceLoader.exists(path) or FileAccess.file_exists(ProjectSettings.globalize_path(path)) or FileAccess.file_exists(path)


static func load_starter_portrait(skin_id: String) -> Texture2D:
	var clean := skin_id.strip_edges().to_lower()
	if _starter_portrait_cache.has(clean):
		return _starter_portrait_cache[clean] as Texture2D
	var spec := get_starter_skin(clean)
	if spec.is_empty():
		return null
	var path := str(spec.get("portrait_path", ""))
	if path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var gpath := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(gpath):
			var img := Image.load_from_file(gpath)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_starter_portrait_cache[clean] = tex
	return tex


func get_active_skin_id() -> String:
	return _active_skin_id


func is_skin_using_glb() -> bool:
	return _using_glb


func apply_player_skin(skin_id: String) -> void:
	var clean := skin_id.strip_edges().to_lower()
	if clean.is_empty():
		clean = DEFAULT_SKIN_ID
	_active_skin_id = clean
	_clear_skin_overrides()

	if is_starter_skin(clean):
		var spec := get_starter_skin(clean)
		_skin_uses_president_palette = false
		_skin_uses_starter_custom_palette = (clean != DEFAULT_SKIN_ID)
		_skin_base_white = spec.get("primary_color", DEFAULT_WHITE_ARMOR) as Color
		_skin_accent_color = spec.get("accent_color", DEFAULT_ORANGE_ACCENT) as Color
		_skin_base_dark = spec.get("dark_color", DEFAULT_GUNMETAL) as Color
		_skin_visor_default = spec.get("visor_color", DEFAULT_VISOR_CYAN) as Color
		if _skin_trim_mat != null:
			_skin_trim_mat.albedo_color = _skin_accent_color
		var loaded_starter_glb := _try_load_starter_glb(spec)
		if loaded_starter_glb:
			_set_procedural_armor_visible(false)
		else:
			_set_procedural_armor_visible(true)
			_apply_starter_procedural_style(spec)
	elif SidekickCatalogScript.is_president(clean):
		var spec: Dictionary = SidekickCatalogScript.get_sidekick(clean)
		_skin_uses_president_palette = true
		_skin_uses_starter_custom_palette = false
		var accent: Color = spec.get("accent", DEFAULT_VISOR_CYAN) as Color
		_skin_accent_color = accent
		_skin_visor_default = accent
		var era := str(spec.get("era", "Modern"))
		_skin_base_white = _get_era_coat_color(era, accent)
		_skin_base_dark = Color(0.11, 0.13, 0.18).lerp(accent.darkened(0.55), 0.18)
		if _skin_trim_mat != null:
			_skin_trim_mat.albedo_color = accent
		var loaded_pres_glb := _try_load_president_glb(spec)
		if loaded_pres_glb:
			_set_procedural_armor_visible(false)
		else:
			_set_procedural_armor_visible(true)
			_apply_president_procedural_palette(spec)
			_build_president_era_accents(spec)
	else:
		_active_skin_id = DEFAULT_SKIN_ID
		_skin_uses_president_palette = false
		_skin_uses_starter_custom_palette = false
		_skin_base_white = DEFAULT_WHITE_ARMOR
		_skin_accent_color = DEFAULT_ORANGE_ACCENT
		_skin_base_dark = DEFAULT_GUNMETAL
		_skin_visor_default = DEFAULT_VISOR_CYAN
		_set_procedural_armor_visible(true)
		_try_load_glb_override()

	if not _last_cosmetic_spec.is_empty():
		apply_cosmetic_spec(_last_cosmetic_spec)
	elif _skin_uses_president_palette or _skin_uses_starter_custom_palette:
		_apply_visor_tint(_skin_visor_default, 2.2)

	_attach_weapon_to_glb_hand()
	_collect_geometry_nodes()
	set_first_person_shadows_only(_shadows_only)


func _clear_skin_overrides() -> void:
	_detach_weapon_from_glb_hand()
	_using_glb = false
	_glb_anim_player = null
	_loco.clear_animation_player()
	if _glb_root != null and is_instance_valid(_glb_root):
		if _glb_root.get_parent() == self:
			remove_child(_glb_root)
		_glb_root.queue_free()
		_glb_root = null
	for container in [_skin_headgear_root, _skin_torso_root]:
		if container != null and is_instance_valid(container):
			for ch in container.get_children():
				container.remove_child(ch)
				ch.queue_free()
	# Reset procedural proportion overrides so skins never leak scale across switches
	if torso_pivot != null:
		var tm := torso_pivot.get_node_or_null("TorsoMeshes") as Node3D
		if tm != null:
			tm.scale = Vector3.ONE
	if left_arm_pivot != null:
		var la := left_arm_pivot.get_node_or_null("ArmMeshes") as Node3D
		if la != null:
			la.scale = Vector3.ONE
		left_arm_pivot.position = _base_left_arm_pos
	if right_arm_pivot != null:
		var ra := right_arm_pivot.get_node_or_null("ArmMeshes") as Node3D
		if ra != null:
			ra.scale = Vector3.ONE
		right_arm_pivot.position = _base_right_arm_pos
	if left_leg_pivot != null:
		var ll := left_leg_pivot.get_node_or_null("LegMeshes") as Node3D
		if ll != null:
			ll.scale = Vector3.ONE
	if right_leg_pivot != null:
		var rl := right_leg_pivot.get_node_or_null("LegMeshes") as Node3D
		if rl != null:
			rl.scale = Vector3.ONE


func _try_load_starter_glb(spec: Dictionary) -> bool:
	var sid := str(spec.get("id", DEFAULT_SKIN_ID))
	var model_path := str(spec.get("model_path", ""))
	var target_h := float(spec.get("target_height", TARGET_HEIGHT))
	if not model_path.is_empty() and (ResourceLoader.exists(model_path) or FileAccess.file_exists(ProjectSettings.globalize_path(model_path)) or FileAccess.file_exists(model_path)):
		var model := GLBModelLoaderScript.load_glb(model_path)
		if model != null:
			_glb_root = Node3D.new()
			_glb_root.name = "StarterGLBModel"
			add_child(_glb_root)
			_glb_root.add_child(model)
			_normalize_node_height(model, target_h)
			model.rotation.y = PI
			_glb_anim_player = _find_animation_player(model)
			_loco.reset(Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
			_loco.bind_animation_player(model)
			_using_glb = true
			return true
	if sid == DEFAULT_SKIN_ID:
		_try_load_glb_override()
		return _using_glb
	return false


func _apply_starter_procedural_style(spec: Dictionary) -> void:
	var sid := str(spec.get("id", DEFAULT_SKIN_ID))
	if _armor_white_mat != null:
		_armor_white_mat.albedo_color = _skin_base_white
		_armor_white_mat.metallic = 0.34 if sid == "heavy_enforcer" else (0.18 if sid == "male_ranger" else 0.14)
		_armor_white_mat.roughness = 0.38 if sid == "female_vanguard" else 0.42
	if _armor_orange_mat != null:
		_armor_orange_mat.albedo_color = _skin_accent_color
		_armor_orange_mat.metallic = 0.28
		_armor_orange_mat.roughness = 0.36
	if _joint_dark_mat != null:
		_joint_dark_mat.albedo_color = _skin_base_dark
	_apply_visor_tint(_skin_visor_default, 2.2)

	if _skin_torso_root == null or _skin_headgear_root == null:
		return
	var accent_glow := _make_emissive_mat(_skin_visor_default, 2.0)

	match sid:
		"male_ranger":
			# Tactical armored vest, chest pouches, comms antenna, armored brow visor
			_add_box(_skin_torso_root, "RangerVestPlate", Vector3(0.44, 0.28, 0.28), Vector3(0.0, 0.27, -0.01), _armor_white_mat)
			_add_box(_skin_torso_root, "RangerPouchL", Vector3(0.11, 0.09, 0.06), Vector3(-0.14, 0.14, -0.16), _armor_orange_mat)
			_add_box(_skin_torso_root, "RangerPouchR", Vector3(0.11, 0.09, 0.06), Vector3(0.14, 0.14, -0.16), _armor_orange_mat)
			_add_box(_skin_torso_root, "RangerStrapL", Vector3(0.07, 0.34, 0.04), Vector3(-0.14, 0.31, -0.145), _joint_dark_mat)
			_add_box(_skin_torso_root, "RangerStrapR", Vector3(0.07, 0.34, 0.04), Vector3(0.14, 0.31, -0.145), _joint_dark_mat)
			_add_cyl(_skin_torso_root, "RangerCommsWhip", 0.012, 0.016, 0.36, Vector3(-0.19, 0.50, 0.14), _joint_dark_mat, Vector3(-10.0, 0.0, 8.0), 8)
			_add_box(_skin_headgear_root, "RangerBrowVisor", Vector3(0.27, 0.05, 0.11), Vector3(0.0, 0.295, -0.11), _armor_orange_mat, Vector3(10.0, 0.0, 0.0))
			_add_box(_skin_headgear_root, "RangerOpticPip", Vector3(0.055, 0.04, 0.06), Vector3(0.125, 0.23, -0.155), accent_glow)
		"female_vanguard":
			# Slim agile frame, swept aero fin, tapered limbs, sleek half-cape accent
			var tm := torso_pivot.get_node_or_null("TorsoMeshes") as Node3D if torso_pivot else null
			if tm != null:
				tm.scale = Vector3(0.86, 1.0, 0.88)
			for arm_info in [[left_arm_pivot, -0.235], [right_arm_pivot, 0.235]]:
				var ap := arm_info[0] as Node3D
				if ap != null:
					ap.position.x = float(arm_info[1])
					var am := ap.get_node_or_null("ArmMeshes") as Node3D
					if am != null:
						am.scale = Vector3(0.84, 1.0, 0.84)
			for lp in [left_leg_pivot, right_leg_pivot]:
				if lp != null:
					var lm := lp.get_node_or_null("LegMeshes") as Node3D
					if lm != null:
						lm.scale = Vector3(0.86, 1.0, 0.88)
			_add_box(_skin_headgear_root, "VanguardAeroFin", Vector3(0.05, 0.16, 0.28), Vector3(0.0, 0.36, 0.06), accent_glow, Vector3(-16.0, 0.0, 0.0))
			_add_box(_skin_torso_root, "VanguardTrimV", Vector3(0.26, 0.045, 0.05), Vector3(0.0, 0.36, -0.135), _armor_orange_mat)
			_add_box(_skin_torso_root, "VanguardTailL", Vector3(0.11, 0.32, 0.03), Vector3(-0.10, -0.06, 0.145), _armor_orange_mat, Vector3(14.0, 0.0, -8.0))
			_add_box(_skin_torso_root, "VanguardTailR", Vector3(0.11, 0.32, 0.03), Vector3(0.10, -0.06, 0.145), _armor_orange_mat, Vector3(14.0, 0.0, 8.0))
		"heavy_enforcer":
			# Bulky 1.95m silhouette with wide heavy pauldrons & blast armor
			var htm := torso_pivot.get_node_or_null("TorsoMeshes") as Node3D if torso_pivot else null
			if htm != null:
				htm.scale = Vector3(1.22, 1.08, 1.18)
			for harm_info in [[left_arm_pivot, -0.335], [right_arm_pivot, 0.335]]:
				var hap := harm_info[0] as Node3D
				if hap != null:
					hap.position.x = float(harm_info[1])
					var ham := hap.get_node_or_null("ArmMeshes") as Node3D
					if ham != null:
						ham.scale = Vector3(1.20, 1.06, 1.20)
			for hlp in [left_leg_pivot, right_leg_pivot]:
				if hlp != null:
					var hlm := hlp.get_node_or_null("LegMeshes") as Node3D
					if hlm != null:
						hlm.scale = Vector3(1.18, 1.06, 1.18)
			_add_box(_skin_torso_root, "EnforcerPauldronL", Vector3(0.24, 0.20, 0.28), Vector3(-0.33, 0.36, 0.0), _armor_orange_mat, Vector3(0.0, 0.0, 10.0))
			_add_box(_skin_torso_root, "EnforcerPauldronR", Vector3(0.24, 0.20, 0.28), Vector3(0.33, 0.36, 0.0), _armor_orange_mat, Vector3(0.0, 0.0, -10.0))
			_add_box(_skin_torso_root, "EnforcerBlastPlate", Vector3(0.46, 0.22, 0.12), Vector3(0.0, 0.30, -0.14), _armor_white_mat)
			_add_box(_skin_torso_root, "EnforcerVentGlow", Vector3(0.28, 0.045, 0.04), Vector3(0.0, 0.39, -0.195), accent_glow)
			_add_box(_skin_headgear_root, "EnforcerBrowCrest", Vector3(0.28, 0.08, 0.18), Vector3(0.0, 0.34, -0.02), _armor_orange_mat)


func _try_load_president_glb(spec: Dictionary) -> bool:
	var sid := str(spec.get("id", ""))
	var path := SidekickCatalogScript.resolve_glb_path(sid)
	if path.is_empty():
		return false
	var model := GLBModelLoaderScript.load_glb(path)
	if model == null:
		return false

	_glb_root = Node3D.new()
	_glb_root.name = "PresidentGLBModel"
	add_child(_glb_root)
	_glb_root.add_child(model)
	_normalize_node_height(model, PRESIDENT_GLB_TARGET_HEIGHT)
	# Orient forward toward -Z (standard GLB exports face +Z, matching sidekick_ai.gd)
	model.rotation.y = PI
	_glb_anim_player = _find_animation_player(model)
	_loco.reset(Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
	_loco.bind_animation_player(model)
	_using_glb = true
	return true


func _get_era_coat_color(era: String, accent: Color) -> Color:
	match era:
		"Founding":
			return Color(0.14, 0.21, 0.36).lerp(accent, 0.14)
		"Frontier":
			return Color(0.28, 0.24, 0.20).lerp(accent, 0.16)
		"Civil & Industrial":
			return Color(0.18, 0.20, 0.24).lerp(accent, 0.12)
		"Progressive & Deco":
			return Color(0.24, 0.29, 0.34).lerp(accent, 0.18)
		"Atomic & Space":
			return Color(0.82, 0.85, 0.90).lerp(accent, 0.20)
		_:
			return Color(0.16, 0.20, 0.28).lerp(accent, 0.18)


func _apply_president_procedural_palette(spec: Dictionary) -> void:
	var accent: Color = spec.get("accent", DEFAULT_VISOR_CYAN) as Color
	if _armor_white_mat != null:
		_armor_white_mat.albedo_color = _skin_base_white
		_armor_white_mat.metallic = 0.28
		_armor_white_mat.roughness = 0.40
	if _armor_orange_mat != null:
		_armor_orange_mat.albedo_color = accent
		_armor_orange_mat.metallic = 0.48
		_armor_orange_mat.roughness = 0.32
	if _joint_dark_mat != null:
		_joint_dark_mat.albedo_color = _skin_base_dark
	if _skin_trim_mat != null:
		_skin_trim_mat.albedo_color = accent


func _build_president_era_accents(spec: Dictionary) -> void:
	if _skin_headgear_root == null or _skin_torso_root == null:
		return
	var sid := str(spec.get("id", "")).to_lower()
	var era := str(spec.get("era", "Modern"))
	var accent: Color = spec.get("accent", DEFAULT_VISOR_CYAN) as Color
	var accent_glow := _make_emissive_mat(accent, 1.9)
	var coat_mat := _armor_white_mat
	var trim_mat := _skin_trim_mat if _skin_trim_mat != null else _armor_orange_mat

	if sid == "pres_16_lincoln":
		# Iconic cyber stovepipe hat + armored coattails
		_add_cyl(_skin_headgear_root, "LincolnHatBrim", 0.24, 0.25, 0.032, Vector3(0.0, 0.34, 0.01), _joint_dark_mat, Vector3.ZERO, 14)
		_add_cyl(_skin_headgear_root, "LincolnHatCrown", 0.16, 0.145, 0.32, Vector3(0.0, 0.505, 0.01), _joint_dark_mat, Vector3.ZERO, 14)
		_add_cyl(_skin_headgear_root, "LincolnHatBand", 0.156, 0.152, 0.045, Vector3(0.0, 0.385, 0.01), accent_glow, Vector3.ZERO, 14)
		_add_box(_skin_torso_root, "LincolnCoattailL", Vector3(0.14, 0.42, 0.06), Vector3(-0.11, -0.16, 0.12), coat_mat, Vector3(8.0, 0.0, -4.0))
		_add_box(_skin_torso_root, "LincolnCoattailR", Vector3(0.14, 0.42, 0.06), Vector3(0.11, -0.16, 0.12), coat_mat, Vector3(8.0, 0.0, 4.0))
	elif era == "Founding":
		# Cyber tricorn hat + ornate epaulettes + high collar
		_add_cyl(_skin_headgear_root, "TricornBase", 0.24, 0.22, 0.04, Vector3(0.0, 0.33, 0.01), _joint_dark_mat, Vector3.ZERO, 3)
		_add_box(_skin_headgear_root, "TricornRimFront", Vector3(0.32, 0.09, 0.045), Vector3(0.0, 0.365, -0.12), trim_mat, Vector3(-16.0, 0.0, 0.0))
		_add_box(_skin_headgear_root, "TricornRimL", Vector3(0.05, 0.09, 0.28), Vector3(-0.17, 0.365, 0.02), trim_mat, Vector3(0.0, 18.0, 14.0))
		_add_box(_skin_headgear_root, "TricornRimR", Vector3(0.05, 0.09, 0.28), Vector3(0.17, 0.365, 0.02), trim_mat, Vector3(0.0, -18.0, -14.0))
		_add_box(_skin_headgear_root, "TricornCockade", Vector3(0.055, 0.055, 0.03), Vector3(0.0, 0.385, -0.145), accent_glow)
		_add_box(_skin_torso_root, "EpauletteL", Vector3(0.18, 0.065, 0.18), Vector3(-0.27, 0.38, 0.0), trim_mat, Vector3(0.0, 0.0, 12.0))
		_add_box(_skin_torso_root, "EpauletteR", Vector3(0.18, 0.065, 0.18), Vector3(0.27, 0.38, 0.0), trim_mat, Vector3(0.0, 0.0, -12.0))
		_add_box(_skin_torso_root, "FoundingCollar", Vector3(0.34, 0.09, 0.08), Vector3(0.0, 0.43, 0.08), trim_mat)
	elif era == "Frontier":
		# Wide-brim frontier ranger hat + glowing band + shoulder sash
		_add_cyl(_skin_headgear_root, "FrontierBrim", 0.29, 0.30, 0.032, Vector3(0.0, 0.335, 0.01), _joint_dark_mat, Vector3(-4.0, 0.0, 0.0), 14)
		_add_cyl(_skin_headgear_root, "FrontierCrown", 0.14, 0.16, 0.15, Vector3(0.0, 0.42, 0.01), coat_mat, Vector3(-4.0, 0.0, 0.0), 12)
		_add_cyl(_skin_headgear_root, "FrontierBand", 0.162, 0.164, 0.032, Vector3(0.0, 0.365, 0.01), accent_glow, Vector3(-4.0, 0.0, 0.0), 12)
		_add_box(_skin_torso_root, "FrontierSash", Vector3(0.075, 0.44, 0.30), Vector3(0.0, 0.27, 0.0), trim_mat, Vector3(0.0, 0.0, 36.0))
	elif era == "Civil & Industrial":
		# Brass-rimmed officer/industrial bowler cap + heavy riveted chest plate trim
		_add_cyl(_skin_headgear_root, "IndustrialBrim", 0.21, 0.22, 0.032, Vector3(0.0, 0.335, 0.01), _joint_dark_mat, Vector3.ZERO, 12)
		_add_sphere(_skin_headgear_root, "IndustrialDome", 0.16, 0.20, Vector3(0.0, 0.38, 0.01), coat_mat, 12)
		_add_cyl(_skin_headgear_root, "IndustrialBand", 0.165, 0.165, 0.03, Vector3(0.0, 0.358, 0.01), accent_glow, Vector3.ZERO, 12)
		_add_box(_skin_torso_root, "IndustrialMantle", Vector3(0.48, 0.08, 0.28), Vector3(0.0, 0.38, 0.0), trim_mat)
		_add_box(_skin_torso_root, "IndustrialCoattailL", Vector3(0.14, 0.34, 0.05), Vector3(-0.12, -0.13, 0.12), coat_mat, Vector3(6.0, 0.0, 0.0))
		_add_box(_skin_torso_root, "IndustrialCoattailR", Vector3(0.14, 0.34, 0.05), Vector3(0.12, -0.13, 0.12), coat_mat, Vector3(6.0, 0.0, 0.0))
	elif era == "Progressive & Deco":
		# Geometric deco helmet fin & stepped shoulder wings
		_add_box(_skin_headgear_root, "DecoCrown", Vector3(0.085, 0.13, 0.32), Vector3(0.0, 0.365, 0.01), trim_mat)
		_add_box(_skin_headgear_root, "DecoBrowRidge", Vector3(0.28, 0.05, 0.12), Vector3(0.0, 0.315, -0.11), accent_glow)
		_add_box(_skin_torso_root, "DecoWingL", Vector3(0.22, 0.12, 0.22), Vector3(-0.29, 0.37, 0.0), accent_glow, Vector3(0.0, 0.0, 22.0))
		_add_box(_skin_torso_root, "DecoWingR", Vector3(0.22, 0.12, 0.22), Vector3(0.29, 0.37, 0.0), accent_glow, Vector3(0.0, 0.0, -22.0))
	elif era == "Atomic & Space":
		# Retro-futuristic dorsal aero fin & shoulder intake pods
		_add_box(_skin_headgear_root, "AeroFin", Vector3(0.055, 0.20, 0.30), Vector3(0.0, 0.39, 0.05), accent_glow, Vector3(-14.0, 0.0, 0.0))
		_add_cyl(_skin_torso_root, "IntakePodL", 0.06, 0.08, 0.26, Vector3(-0.24, 0.40, 0.04), trim_mat, Vector3(72.0, 0.0, 0.0), 10)
		_add_cyl(_skin_torso_root, "IntakePodR", 0.06, 0.08, 0.26, Vector3(0.24, 0.40, 0.04), trim_mat, Vector3(72.0, 0.0, 0.0), 10)
	else:
		# Modern: armored tactical coat flaps + floating halo crest
		var halo := MeshInstance3D.new()
		halo.name = "ModernHaloCrest"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.165
		torus.outer_radius = 0.205
		torus.rings = 16
		torus.ring_segments = 8
		halo.mesh = torus
		halo.material_override = accent_glow
		halo.position = Vector3(0.0, 0.40, 0.01)
		_skin_headgear_root.add_child(halo)
		_add_box(_skin_torso_root, "CoatLapelL", Vector3(0.10, 0.26, 0.04), Vector3(-0.12, 0.29, -0.155), trim_mat, Vector3(0.0, 0.0, -14.0))
		_add_box(_skin_torso_root, "CoatLapelR", Vector3(0.10, 0.26, 0.04), Vector3(0.12, 0.29, -0.155), trim_mat, Vector3(0.0, 0.0, 14.0))
		_add_box(_skin_torso_root, "CoatSkirtBack", Vector3(0.36, 0.28, 0.055), Vector3(0.0, -0.10, 0.125), coat_mat, Vector3(8.0, 0.0, 0.0))


func _apply_visor_tint(visor_col: Color, emission_energy: float) -> void:
	if _visor_mat != null:
		_visor_mat.albedo_color = visor_col
		_visor_mat.emission = visor_col
		_visor_mat.emission_energy_multiplier = emission_energy * 1.15
	if _core_mat != null:
		_core_mat.albedo_color = visor_col
		_core_mat.emission = visor_col
		_core_mat.emission_energy_multiplier = emission_energy * 1.25
	if _thruster_outer_mat != null:
		_thruster_outer_mat.albedo_color = Color(visor_col.r, visor_col.g, visor_col.b, 0.72)
		_thruster_outer_mat.emission = visor_col
func _try_load_glb_override() -> void:
	var model_path := ""
	if ResourceLoader.exists(HERO_MODEL_PATH) or FileAccess.file_exists(HERO_MODEL_PATH):
		model_path = HERO_MODEL_PATH
	else:
		model_path = _find_first_player_glb()
	if model_path.is_empty():
		return

	var packed: Resource = ResourceLoader.load(model_path)
	if not (packed is PackedScene):
		return
	var instance := (packed as PackedScene).instantiate()
	if not (instance is Node3D):
		if instance != null:
			instance.queue_free()
		return

	_glb_root = Node3D.new()
	_glb_root.name = "HeroGLBModel"
	add_child(_glb_root)
	var model_node := instance as Node3D
	_glb_root.add_child(model_node)
	_normalize_node_height(model_node, TARGET_HEIGHT)
	_glb_anim_player = _find_animation_player(model_node)
	_loco.reset(Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
	_loco.bind_animation_player(model_node)
	_using_glb = true

	# Hide procedural armor/limb meshes while keeping live jetpack FX, weapon mount, and visor anchor attached
	_set_procedural_armor_visible(false)


func _find_first_player_glb() -> String:
	var dir := DirAccess.open(PLAYER_MODELS_DIR)
	if dir == null:
		return ""
	var candidates: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir():
			var lower := fname.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				candidates.append(PLAYER_MODELS_DIR.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()
	candidates.sort()
	return candidates[0] if not candidates.is_empty() else ""


func _normalize_node_height(model_node: Node3D, target_height: float) -> void:
	var bounds := _compute_combined_aabb(model_node, Transform3D.IDENTITY)
	if bounds.size.y <= 0.001:
		return
	var scale_factor := target_height / bounds.size.y
	model_node.scale = Vector3.ONE * scale_factor
	model_node.position = Vector3(
		-(bounds.position.x + bounds.size.x * 0.5) * scale_factor,
		-bounds.position.y * scale_factor,
		-(bounds.position.z + bounds.size.z * 0.5) * scale_factor
	)


func _compute_combined_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform
	var has_box := false
	var combined := AABB()
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var local_box := mi.mesh.get_aabb()
			var transformed := _transform_aabb(cur_xform, local_box)
			combined = transformed
			has_box = true
	for child in node.get_children():
		var child_box := _compute_combined_aabb(child, cur_xform)
		if child_box.size.length_squared() > 0.000001:
			combined = child_box if not has_box else combined.merge(child_box)
			has_box = true
	return combined if has_box else AABB()


func _transform_aabb(xform: Transform3D, box: AABB) -> AABB:
	var corners: Array[Vector3] = [
		box.position,
		box.position + Vector3(box.size.x, 0.0, 0.0),
		box.position + Vector3(0.0, box.size.y, 0.0),
		box.position + Vector3(0.0, 0.0, box.size.z),
		box.position + Vector3(box.size.x, box.size.y, 0.0),
		box.position + Vector3(box.size.x, 0.0, box.size.z),
		box.position + Vector3(0.0, box.size.y, box.size.z),
		box.position + box.size,
	]
	var min_pt := xform * corners[0]
	var max_pt := min_pt
	for i in range(1, corners.size()):
		var p := xform * corners[i]
		min_pt = Vector3(minf(min_pt.x, p.x), minf(min_pt.y, p.y), minf(min_pt.z, p.z))
		max_pt = Vector3(maxf(max_pt.x, p.x), maxf(max_pt.y, p.y), maxf(max_pt.z, p.z))
	return AABB(min_pt, max_pt - min_pt)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_right_hand_bone_name(skel: Skeleton3D) -> String:
	if skel == null:
		return ""
	var count := skel.get_bone_count()
	# Pass 1: exact case-insensitive match for right-hand bone names
	for i in range(count):
		var raw_name := skel.get_bone_name(i)
		var lower := raw_name.to_lower().strip_edges()
		if lower in RIGHT_HAND_BONE_CANDIDATES:
			return raw_name
	# Pass 2: suffix/substring match (handles namespaced rigs like "armature_righthand")
	for i in range(count):
		var raw_name := skel.get_bone_name(i)
		var lower := raw_name.to_lower().strip_edges()
		for cand in RIGHT_HAND_BONE_CANDIDATES:
			if lower.ends_with(cand) or lower.contains(cand):
				return raw_name
	# Pass 3: LowerArm_R / forearm fallback
	for i in range(count):
		var raw_name := skel.get_bone_name(i)
		var lower := raw_name.to_lower().strip_edges()
		if lower in RIGHT_FOREARM_FALLBACK_CANDIDATES:
			return raw_name
	for i in range(count):
		var raw_name := skel.get_bone_name(i)
		var lower := raw_name.to_lower().strip_edges()
		for cand in RIGHT_FOREARM_FALLBACK_CANDIDATES:
			if lower.ends_with(cand) or lower.contains(cand):
				return raw_name
	return ""


func _get_accumulated_scale(node: Node, stop_at: Node) -> Vector3:
	var sx := 1.0
	var sy := 1.0
	var sz := 1.0
	var cur: Node = node
	while cur != null and cur != stop_at:
		if cur is Node3D:
			var sc := (cur as Node3D).scale
			sx *= sc.x
			sy *= sc.y
			sz *= sc.z
		cur = cur.get_parent()
	return Vector3(
		sx if absf(sx) > 0.0001 else 1.0,
		sy if absf(sy) > 0.0001 else 1.0,
		sz if absf(sz) > 0.0001 else 1.0
	)


func _attach_weapon_to_glb_hand() -> void:
	_detach_weapon_from_glb_hand()
	if world_weapon_mount == null or not is_instance_valid(world_weapon_mount):
		return
	if not _using_glb or _glb_root == null or not is_instance_valid(_glb_root):
		return
	var skel := _find_skeleton(_glb_root)
	if skel == null:
		return
	var bone_name := _find_right_hand_bone_name(skel)
	if bone_name.is_empty():
		return
	var bone_idx := skel.find_bone(bone_name)
	if bone_idx < 0:
		return

	_weapon_bone_attachment = BoneAttachment3D.new()
	_weapon_bone_attachment.name = "RightHandWeaponAttachment"
	_weapon_bone_attachment.bone_name = bone_name
	_weapon_bone_attachment.bone_idx = bone_idx
	skel.add_child(_weapon_bone_attachment)

	var old_parent := world_weapon_mount.get_parent()
	if old_parent != null:
		old_parent.remove_child(world_weapon_mount)
	_weapon_bone_attachment.add_child(world_weapon_mount)

	var acc_scale := _get_accumulated_scale(skel, self)
	_hand_mount_inv_scale = Vector3(1.0 / absf(acc_scale.x), 1.0 / absf(acc_scale.y), 1.0 / absf(acc_scale.z))
	world_weapon_mount.scale = _hand_mount_inv_scale
	world_weapon_mount.position = HAND_GRIP_LOCAL_POS * _hand_mount_inv_scale
	world_weapon_mount.rotation_degrees = HAND_GRIP_LOCAL_ROT_DEG
	_using_hand_attachment = true
	_attached_bone_name = bone_name


func _detach_weapon_from_glb_hand() -> void:
	if world_weapon_mount != null and is_instance_valid(world_weapon_mount) and right_arm_pivot != null and is_instance_valid(right_arm_pivot):
		if world_weapon_mount.get_parent() != right_arm_pivot:
			var old_parent := world_weapon_mount.get_parent()
			if old_parent != null:
				old_parent.remove_child(world_weapon_mount)
			right_arm_pivot.add_child(world_weapon_mount)
		world_weapon_mount.scale = Vector3.ONE
		world_weapon_mount.position = _base_weapon_pos
		world_weapon_mount.rotation = Vector3.ZERO
	if _weapon_bone_attachment != null and is_instance_valid(_weapon_bone_attachment):
		var ap := _weapon_bone_attachment.get_parent()
		if ap != null:
			ap.remove_child(_weapon_bone_attachment)
		_weapon_bone_attachment.queue_free()
	_weapon_bone_attachment = null
	_using_hand_attachment = false
	_attached_bone_name = ""
	_hand_mount_inv_scale = Vector3.ONE


func is_weapon_attached_to_bone() -> bool:
	return _using_hand_attachment and _weapon_bone_attachment != null and is_instance_valid(_weapon_bone_attachment)


func get_attached_bone_name() -> String:
	return _attached_bone_name


func _set_procedural_armor_visible(vis: bool) -> void:
	if _procedural_root != null:
		_procedural_root.visible = vis
	for path_node in [
		torso_pivot.get_node_or_null("TorsoMeshes") if torso_pivot else null,
		_skin_torso_root,
		head_pivot.get_node_or_null("HeadMeshes") if head_pivot else null,
		_skin_headgear_root,
		left_arm_pivot.get_node_or_null("ArmMeshes") if left_arm_pivot else null,
		right_arm_pivot.get_node_or_null("ArmMeshes") if right_arm_pivot else null,
		left_leg_pivot.get_node_or_null("LegMeshes") if left_leg_pivot else null,
		right_leg_pivot.get_node_or_null("LegMeshes") if right_leg_pivot else null,
	]:
		if path_node is Node3D:
			(path_node as Node3D).visible = vis


func _collect_geometry_nodes() -> void:
	_geometry_nodes.clear()
	_collect_geometry_recursive(self)


func _collect_geometry_recursive(node: Node) -> void:
	if node is Node3D and _thruster_nodes.has(node as Node3D):
		return
	if node is GeometryInstance3D:
		_geometry_nodes.append(node as GeometryInstance3D)
	for child in node.get_children():
		_collect_geometry_recursive(child)


func set_first_person_shadows_only(shadows_only: bool) -> void:
	_shadows_only = shadows_only
	var setting := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if shadows_only
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)
	for gi in _geometry_nodes:
		if is_instance_valid(gi):
			gi.cast_shadow = setting
	if shadows_only:
		for n in _thruster_nodes:
			if is_instance_valid(n):
				n.visible = false
		if _thruster_light != null:
			_thruster_light.light_energy = 0.0


func set_seated_in_vehicle(seated: bool) -> void:
	_seated_in_vehicle = seated
	visible = not seated
	if seated and _thruster_light != null:
		_thruster_light.light_energy = 0.0


func is_using_glb() -> bool:
	return _using_glb


func get_muzzle_global_position() -> Vector3:
	if muzzle_point != null and is_instance_valid(muzzle_point) and muzzle_point.is_inside_tree():
		return muzzle_point.global_position
	if world_weapon_mount != null and is_instance_valid(world_weapon_mount) and world_weapon_mount.is_inside_tree():
		return world_weapon_mount.global_position + (-global_transform.basis.z * 0.65)
	return global_position + Vector3(0.28, 1.25, 0.0) + (-global_transform.basis.z * 0.65)


func trigger_weapon_fire() -> void:
	_recoil_kick = minf(_recoil_kick + 1.0, 1.35)
	_loco.trigger_recoil(1.0)


func set_weapon_data(weapon: ProceduralWeaponData) -> void:
	if weapon == null:
		return
	var elem_idx := clampi(int(weapon.element), 0, ELEMENT_COLORS.size() - 1)
	_active_element_color = ELEMENT_COLORS[elem_idx]
	if _weapon_elem_mat != null:
		_weapon_elem_mat.albedo_color = _active_element_color
		_weapon_elem_mat.emission = _active_element_color

	var archetype := WeaponViewmodelScript.resolve_weapon_archetype(weapon)
	if archetype != _current_weapon_archetype or (_weapon_glb_node == null and _weapon_receiver == null):
		_swap_world_weapon_model(archetype)
		_collect_geometry_nodes()
		set_first_person_shadows_only(_shadows_only)

	if _weapon_using_glb:
		for rim_mat in _weapon_glb_rim_mats:
			if is_instance_valid(rim_mat):
				rim_mat.set_shader_parameter("rim_color", _active_element_color)
				rim_mat.set_shader_parameter("emission_color", _active_element_color)
		return

	# Adjust procedural fallback silhouette proportions loosely by weapon archetype / stats
	var dname := weapon.display_name.to_lower()
	var barrel_scale := 1.0
	var body_scale := Vector3.ONE
	var show_stock := true
	var muzzle_z := -0.68
	if dname.contains("pistol") or dname.contains("sidearm") or dname.contains("revolver"):
		barrel_scale = 0.52
		body_scale = Vector3(0.86, 0.88, 0.62)
		show_stock = false
		muzzle_z = -0.44
	elif dname.contains("sniper") or dname.contains("rail") or weapon.effective_range >= 90.0:
		barrel_scale = 1.65
		body_scale = Vector3(0.92, 0.95, 1.22)
		muzzle_z = -0.92
	elif dname.contains("shotgun") or dname.contains("launcher") or dname.contains("heavy") or weapon.damage >= 45.0:
		barrel_scale = 1.08
		body_scale = Vector3(1.32, 1.22, 1.08)
		muzzle_z = -0.74
	elif dname.contains("smg") or weapon.fire_rate >= 9.0:
		barrel_scale = 0.72
		body_scale = Vector3(0.92, 0.95, 0.80)
		muzzle_z = -0.54

	if _weapon_receiver != null:
		_weapon_receiver.scale = body_scale
	if _weapon_barrel != null:
		_weapon_barrel.scale = Vector3(1.0, barrel_scale, 1.0)
		_weapon_barrel.position.z = -0.34 - (barrel_scale * 0.16)
	if _weapon_stock != null:
		_weapon_stock.visible = show_stock
	if _weapon_strip != null:
		_weapon_strip.scale = Vector3(body_scale.x, 1.0, body_scale.z)
	if muzzle_point != null:
		muzzle_point.position = Vector3(0.0, 0.022, muzzle_z)


func refresh_cosmetic() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var cos_id := "default_cyan"
	if sm != null and sm.get("equipped_cosmetic_id") != null:
		var raw_id := str(sm.get("equipped_cosmetic_id")).strip_edges().to_lower()
		if not raw_id.is_empty():
			cos_id = raw_id
	_active_cosmetic_id = cos_id
	var spec: Dictionary = CodexAchievementsScript.get_cosmetic(cos_id)
	apply_cosmetic_spec(spec)


func apply_cosmetic_spec(cosmetic: Dictionary) -> void:
	if cosmetic.is_empty():
		return
	_last_cosmetic_spec = cosmetic.duplicate(true)
	var cos_id := str(cosmetic.get("id", "default_cyan")).strip_edges().to_lower()
	_active_cosmetic_id = cos_id
	var visor_col: Color = cosmetic.get("visor_color", DEFAULT_VISOR_CYAN) as Color
	var emission_energy := clampf(float(cosmetic.get("emission_energy", 2.0)), 1.0, 3.8)
	var metallic := float(cosmetic.get("metallic", 0.5))
	var roughness := float(cosmetic.get("roughness", 0.38))

	# On default_cyan + President or custom starter skin, keep that skin's signature visor accent color.
	var effective_visor := _skin_visor_default if ((_skin_uses_president_palette or _skin_uses_starter_custom_palette) and cos_id == "default_cyan") else visor_col
	_apply_visor_tint(effective_visor, emission_energy)

	if _skin_uses_president_palette or _skin_uses_starter_custom_palette:
		# Keep the skin's coat/armor palette distinct; visor/core/thrusters carry the cosmetic glow.
		if _armor_white_mat != null:
			_armor_white_mat.albedo_color = _skin_base_white
			_armor_white_mat.metallic = maxf(0.20, metallic * 0.55)
			_armor_white_mat.roughness = lerpf(0.40, roughness, 0.35)
		if _armor_orange_mat != null:
			_armor_orange_mat.albedo_color = _skin_accent_color
		if _joint_dark_mat != null:
			_joint_dark_mat.albedo_color = _skin_base_dark
		return

	# Preserve signature white & safety-orange plating on default_cyan; subtly reflect unlocked palettes otherwise.
	if cos_id == "default_cyan":
		if _armor_white_mat != null:
			_armor_white_mat.albedo_color = DEFAULT_WHITE_ARMOR
			_armor_white_mat.metallic = 0.12
			_armor_white_mat.roughness = 0.42
		if _armor_orange_mat != null:
			_armor_orange_mat.albedo_color = DEFAULT_ORANGE_ACCENT
			_armor_orange_mat.metallic = 0.18
			_armor_orange_mat.roughness = 0.38
		if _joint_dark_mat != null:
			_joint_dark_mat.albedo_color = DEFAULT_GUNMETAL
	else:
		var chassis_col: Color = cosmetic.get("chassis_color", DEFAULT_WHITE_ARMOR) as Color
		var secondary_col: Color = cosmetic.get("secondary_color", DEFAULT_GUNMETAL) as Color
		if _armor_white_mat != null:
			_armor_white_mat.albedo_color = chassis_col.lerp(DEFAULT_WHITE_ARMOR, 0.25)
			_armor_white_mat.metallic = metallic
			_armor_white_mat.roughness = roughness
		if _armor_orange_mat != null:
			_armor_orange_mat.albedo_color = visor_col.lerp(DEFAULT_ORANGE_ACCENT, 0.22)
		if _joint_dark_mat != null:
			_joint_dark_mat.albedo_color = secondary_col


func update_motion(delta: float, state: Dictionary) -> void:
	if _seated_in_vehicle or not visible:
		return
	var vel: Vector3 = state.get("velocity", Vector3.ZERO) as Vector3
	var parent_3d := get_parent() as Node3D
	var local_vel := parent_3d.global_transform.basis.inverse() * vel if parent_3d != null and parent_3d.is_inside_tree() else vel
	var horiz_speed := Vector2(vel.x, vel.z).length()
	var on_floor := bool(state.get("is_on_floor", true))
	var is_sprinting := bool(state.get("is_sprinting", false))
	var is_sliding := bool(state.get("is_sliding", false))
	var is_crouching := bool(state.get("is_crouching", false))
	var is_dashing := bool(state.get("is_dashing", false))
	var is_gliding := bool(state.get("is_gliding", false))
	var is_grappling := bool(state.get("is_grappling", false))
	var is_wall_running := bool(state.get("is_wall_running", false))
	var wall_side := float(state.get("wall_side", 0.0))
	var is_aiming := bool(state.get("is_aiming", false))
	var aim_pitch := clampf(float(state.get("aim_pitch", 0.0)), deg_to_rad(-65.0), deg_to_rad(65.0))
	var landing_impact := float(state.get("landing_impact", 0.0))
	var just_jumped := bool(state.get("just_jumped", false))
	var double_jump_boost := bool(state.get("double_jump_boost", false))

	if just_jumped or (not on_floor and _was_on_floor and vel.y > 1.5):
		_loco.trigger_jump(1.15 if double_jump_boost else 0.9)
	elif on_floor and not _was_on_floor:
		_loco.trigger_land(maxf(landing_impact * 16.0, 4.0))
	elif landing_impact > 0.05:
		_loco.trigger_land(landing_impact * 16.0)
	_was_on_floor = on_floor

	_idle_time += delta
	_recoil_kick = maxf(0.0, _recoil_kick - delta * 8.5)
	var blend := clampf(delta * 13.5, 0.0, 1.0)

	# Step shared ProceduralLocomotion once per frame (handles skeletal AnimationPlayer crossfades
	# for rigged GLBs, rigid-GLB stride/lean/bank fallback, and squash-stretch for the procedural rig)
	var owner_yaw := parent_3d.rotation.y if parent_3d != null else 0.0
	var loco_res: Dictionary = _loco.step(
		delta,
		_glb_root if (_using_glb and _glb_root != null and is_instance_valid(_glb_root)) else null,
		vel,
		owner_yaw,
		{
			"on_floor": on_floor,
			"max_speed": 10.2 if is_sprinting else 6.2,
			"is_sprinting": is_sprinting or is_dashing,
			"is_sliding": is_sliding,
			"is_crouching": is_crouching,
			"is_wall_running": is_wall_running,
			"wall_side": wall_side,
			"apply_to_node": _using_glb and _glb_root != null and is_instance_valid(_glb_root),
		}
	)
	var sq_scale: Vector3 = loco_res.get("scale_mult", Vector3.ONE) as Vector3

	# Compute locomotion targets
	var target_torso_pos := _base_torso_pos
	var target_torso_rot := Vector3.ZERO
	var target_head_rot := Vector3(aim_pitch * 0.55, 0.0, 0.0)
	var target_left_leg_pos := _base_left_leg_pos
	var target_right_leg_pos := _base_right_leg_pos
	var target_left_leg_rot := Vector3.ZERO
	var target_right_leg_rot := Vector3.ZERO
	var target_left_arm_rot := Vector3(0.08, 0.0, -0.10)
	var target_right_arm_rot := Vector3(1.18 + aim_pitch * 0.72, -0.08, 0.06)

	var moving := horiz_speed > 0.35
	if is_wall_running:
		_stride_phase += delta * 15.2
	elif moving and on_floor and not is_sliding:
		var freq := 14.2 if is_sprinting else 9.5
		_stride_phase += delta * freq * clampf(horiz_speed / (10.0 if is_sprinting else 6.0), 0.55, 1.45)
	else:
		_stride_phase = move_toward(_stride_phase, roundf(_stride_phase / PI) * PI, delta * 6.0)

	var stride_amp := 0.0
	if is_wall_running:
		stride_amp = 0.76
	elif on_floor and not is_sliding and moving:
		stride_amp = (0.78 if is_sprinting else 0.50) * (0.72 if is_crouching else 1.0)
	var stride_sin := sin(_stride_phase)
	var stride_cos := cos(_stride_phase)
	var forward_sign := -1.0 if local_vel.z > 0.5 else 1.0
	var strafe_lean := clampf(-local_vel.x * 0.028, -0.20, 0.20)

	if is_sliding:
		target_torso_pos = Vector3(0.0, 0.56, 0.06)
		target_torso_rot = Vector3(0.42, -0.28, strafe_lean + 0.18)
		target_left_leg_pos = Vector3(-0.14, 0.54, -0.04)
		target_right_leg_pos = Vector3(0.14, 0.54, 0.02)
		target_left_leg_rot = Vector3(1.18, 0.10, -0.08)
		target_right_leg_rot = Vector3(0.62, -0.08, 0.08)
		target_left_arm_rot = Vector3(-0.55, 0.0, -0.45)
		target_right_arm_rot = Vector3(0.95 + aim_pitch * 0.45, -0.12, 0.08)
	elif is_wall_running:
		# Athletic wall-run lean away from the wall with fast high-knee stride
		target_torso_pos = Vector3(0.0, _base_torso_pos.y + absf(stride_sin) * 0.055, 0.0)
		target_torso_rot = Vector3(-0.28, stride_cos * 0.14 - wall_side * 0.18, wall_side * 0.30)
		target_left_leg_rot = Vector3(0.28 + stride_sin * stride_amp, 0.0, wall_side * 0.14)
		target_right_leg_rot = Vector3(0.28 - stride_sin * stride_amp, 0.0, wall_side * 0.14)
		target_left_arm_rot = Vector3(-stride_sin * 0.58 - 0.12, 0.0, -0.34 if wall_side > 0.0 else -0.12)
		target_head_rot = Vector3(aim_pitch * 0.5, -wall_side * 0.12, -wall_side * 0.16)
	elif is_crouching:
		target_torso_pos = Vector3(0.0, 0.72 + absf(stride_sin) * 0.024 * stride_amp, 0.03)
		target_torso_rot = Vector3(-0.24, stride_cos * 0.06, strafe_lean)
		target_left_leg_pos = Vector3(-0.13, 0.70, 0.02)
		target_right_leg_pos = Vector3(0.13, 0.70, 0.02)
		target_left_leg_rot = Vector3(0.38 + stride_sin * stride_amp * forward_sign, 0.0, 0.0)
		target_right_leg_rot = Vector3(0.38 - stride_sin * stride_amp * forward_sign, 0.0, 0.0)
		target_left_arm_rot = Vector3(-stride_sin * 0.38 + 0.15, 0.0, -0.14)
	elif not on_floor:
		# Tucked-knee airborne pose & dynamic thruster poise
		var rise_tuck := clampf(vel.y * 0.055, -0.18, 0.28)
		var tuck := (0.64 if (is_gliding or is_grappling or double_jump_boost) else 0.50) + rise_tuck
		target_torso_pos = Vector3(0.0, _base_torso_pos.y + 0.04, 0.0)
		target_torso_rot = Vector3(-0.24 if is_gliding else (-0.34 if (is_dashing or double_jump_boost) else -0.14), 0.0, strafe_lean * 1.35)
		target_left_leg_pos = Vector3(-0.13, _base_left_leg_pos.y + 0.06, -0.02)
		target_right_leg_pos = Vector3(0.13, _base_right_leg_pos.y + 0.04, 0.02)
		target_left_leg_rot = Vector3(tuck, 0.0, -0.09)
		target_right_leg_rot = Vector3(tuck * 0.62 - 0.22, 0.0, 0.09)
		target_left_arm_rot = Vector3(-0.32, 0.0, -0.38 if (is_gliding or double_jump_boost) else -0.24)
	else:
		# Standing / Walk / Sprint / Dash with expressive twist & bob
		var bob := (absf(stride_sin) * (0.055 if is_sprinting else 0.032)) if moving else (sin(_idle_time * 2.4) * 0.015)
		var lean := -0.36 if is_dashing else ((-0.24 if is_sprinting else -0.09) if moving else 0.0)
		if local_vel.z > 0.5:
			lean = 0.09
		target_torso_pos = Vector3(stride_cos * (0.016 if moving else 0.0), _base_torso_pos.y + bob, 0.0)
		target_torso_rot = Vector3(lean, stride_cos * (0.12 if is_sprinting else (0.08 if moving else 0.0)), strafe_lean + stride_sin * (0.045 if moving else 0.015))
		target_left_leg_rot = Vector3(stride_sin * stride_amp * forward_sign, 0.0, 0.0)
		target_right_leg_rot = Vector3(-stride_sin * stride_amp * forward_sign, 0.0, 0.0)
		target_left_arm_rot = Vector3(-stride_sin * stride_amp * 0.85 * forward_sign + 0.08, 0.0, -0.10)

	# Weapon aiming & recoil kick
	if is_aiming:
		target_right_arm_rot = Vector3(1.42 + aim_pitch * 0.85, -0.06, 0.04)
		target_head_rot.x = aim_pitch * 0.70
	var recoil_pitch := _recoil_kick * 0.16
	target_right_arm_rot.x += recoil_pitch

	# Smoothly apply transforms (+ subtle squash-stretch on procedural torso)
	torso_pivot.position = torso_pivot.position.lerp(target_torso_pos, blend)
	torso_pivot.rotation = torso_pivot.rotation.lerp(target_torso_rot, blend)
	torso_pivot.scale = torso_pivot.scale.lerp(Vector3(sq_scale.x, sq_scale.y, sq_scale.z), blend)
	head_pivot.rotation = head_pivot.rotation.lerp(target_head_rot, blend)
	left_leg_pivot.position = left_leg_pivot.position.lerp(target_left_leg_pos, blend)
	right_leg_pivot.position = right_leg_pivot.position.lerp(target_right_leg_pos, blend)
	left_leg_pivot.rotation = left_leg_pivot.rotation.lerp(target_left_leg_rot, blend)
	right_leg_pivot.rotation = right_leg_pivot.rotation.lerp(target_right_leg_rot, blend)
	left_arm_pivot.rotation = left_arm_pivot.rotation.lerp(target_left_arm_rot, blend)
	right_arm_pivot.rotation = right_arm_pivot.rotation.lerp(target_right_arm_rot, blend)

	if world_weapon_mount != null:
		if _using_hand_attachment:
			# Mounted on rigged Skeleton3D right-hand bone: let skeletal animations drive the weapon
			# naturally and add only a compact grip recoil kick.
			var target_rot := HAND_GRIP_LOCAL_ROT_DEG + Vector3(_recoil_kick * 6.5, 0.0, 0.0)
			var target_pos := (HAND_GRIP_LOCAL_POS + Vector3(0.0, 0.0, _recoil_kick * 0.06)) * _hand_mount_inv_scale
			world_weapon_mount.rotation_degrees = world_weapon_mount.rotation_degrees.lerp(target_rot, clampf(delta * 24.0, 0.0, 1.0))
			world_weapon_mount.position = world_weapon_mount.position.lerp(target_pos, clampf(delta * 24.0, 0.0, 1.0))
		elif _using_glb:
			# Unrigged GLB fallback: keep rifle tucked snugly beside the right hip instead of floating out front.
			var hip_rot_x := -(right_arm_pivot.rotation.x + torso_pivot.rotation.x) + aim_pitch + (_recoil_kick * 0.11)
			world_weapon_mount.rotation = Vector3(hip_rot_x, -torso_pivot.rotation.y - right_arm_pivot.rotation.y, 0.0)
			var hip_recoil := world_weapon_mount.basis.z * (_recoil_kick * 0.08)
			var hip_base := Vector3(0.02, -0.26, -0.06)
			world_weapon_mount.position = world_weapon_mount.position.lerp(hip_base + hip_recoil, clampf(delta * 22.0, 0.0, 1.0))
		else:
			# Counter-rotate arm and torso pitch so the barrel always aligns with aim_pitch + subtle recoil kick.
			var target_wpn_rot_x := -(right_arm_pivot.rotation.x + torso_pivot.rotation.x) + aim_pitch + (_recoil_kick * 0.11)
			world_weapon_mount.rotation = Vector3(target_wpn_rot_x, -torso_pivot.rotation.y - right_arm_pivot.rotation.y, 0.0)
			var recoil_dir_local := world_weapon_mount.basis.z * (_recoil_kick * 0.095)
			var target_wpn_pos := _base_weapon_pos + recoil_dir_local
			world_weapon_mount.position = world_weapon_mount.position.lerp(target_wpn_pos, clampf(delta * 22.0, 0.0, 1.0))

	# Thruster cones active during jump boost / double-jump / glide / dash / wall-run / grapple
	var thruster_target := 0.0
	if double_jump_boost:
		thruster_target = 1.65
	elif is_dashing:
		thruster_target = 1.40
	elif is_gliding or is_grappling:
		thruster_target = 1.15
	elif is_wall_running:
		thruster_target = 0.72
	elif not on_floor and vel.y > 0.35:
		thruster_target = 0.98
	elif is_sliding:
		thruster_target = 0.38
	_thruster_intensity = move_toward(_thruster_intensity, thruster_target, delta * (14.0 if thruster_target > _thruster_intensity else 9.0))
	_update_thruster_fx(_thruster_intensity)


func _update_thruster_fx(intensity: float) -> void:
	var active := (not _shadows_only) and intensity > 0.04
	var flicker := 0.88 + sin(_idle_time * 42.0) * 0.14
	for cone in [_left_thruster_cone, _right_thruster_cone]:
		if cone != null:
			cone.visible = active
			if active:
				cone.scale = Vector3(0.75 + intensity * 0.35, clampf(intensity * flicker, 0.2, 1.6), 0.75 + intensity * 0.35)
	for core in [_left_thruster_core, _right_thruster_core]:
		if core != null:
			core.visible = active
			if active:
				core.scale = Vector3(0.75 + intensity * 0.28, clampf(intensity * flicker * 1.1, 0.25, 1.75), 0.75 + intensity * 0.28)
	if _thruster_light != null:
		if active and CombatJuice.is_high_quality():
			_thruster_light.light_energy = intensity * 2.2 * flicker
		else:
			_thruster_light.light_energy = 0.0


func _pick_glb_animation(horiz_speed: float, on_floor: bool) -> String:
	if _glb_anim_player == null:
		return ""
	var candidates: Array[String] = []
	if not on_floor:
		candidates = ["Jump", "Fall", "Air", "Run", "Walk", "Idle"]
	elif horiz_speed > 7.5:
		candidates = ["Run", "Sprint", "Walk", "Idle"]
	elif horiz_speed > 0.35:
		candidates = ["Walk", "Run", "Idle"]
	else:
		candidates = ["Idle", "Stand"]
	for c in candidates:
		if _glb_anim_player.has_animation(c):
			return c
		var lower := c.to_lower()
		if _glb_anim_player.has_animation(lower):
			return lower
	return ""
