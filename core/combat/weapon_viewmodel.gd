extends Node3D
class_name WeaponViewmodel

## First-person stylized weapon rig with sway, bob, recoil kick, muzzle flash, and tracer beam.

const WEAPONS_DIR: String = "res://packs/base_campaign/assets/models/weapons"
const WeaponModCatalogScript = preload("res://core/combat/weapon_mod_catalog.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const ARCHETYPE_GLBS: Dictionary = {
	"scatter_shotgun": "res://packs/base_campaign/assets/models/weapons/weapon_01_scatter_shotgun.glb",
	"rail_sniper": "res://packs/base_campaign/assets/models/weapons/weapon_02_rail_sniper.glb",
	"plasma_launcher": "res://packs/base_campaign/assets/models/weapons/weapon_03_plasma_launcher.glb",
	"volt_smg": "res://packs/base_campaign/assets/models/weapons/weapon_04_volt_smg.glb",
	"assault_rifle": "res://packs/base_campaign/assets/models/weapons/weapon_05_assault_rifle.glb",
	"revolver_handcannon": "res://packs/base_campaign/assets/models/weapons/weapon_06_revolver_handcannon.glb",
	"rotary_minigun": "res://packs/base_campaign/assets/models/weapons/weapon_07_rotary_minigun.glb",
	"cryo_emitter": "res://packs/base_campaign/assets/models/weapons/weapon_08_cryo_emitter.glb",
	"shock_blade": "res://packs/base_campaign/assets/models/weapons/weapon_09_shock_blade.glb",
	"harvester_gauntlet": "res://packs/base_campaign/assets/models/weapons/weapon_10_harvester_gauntlet.glb",
}
const ARCHETYPE_MUZZLE_OFFSETS: Dictionary = {
	"scatter_shotgun": Vector3(0.0, 0.04, -0.44),
	"rail_sniper": Vector3(0.0, 0.045, -0.60),
	"plasma_launcher": Vector3(0.0, 0.05, -0.48),
	"volt_smg": Vector3(0.0, 0.035, -0.38),
	"assault_rifle": Vector3(0.0, 0.042, -0.52),
	"revolver_handcannon": Vector3(0.0, 0.055, -0.34),
	"rotary_minigun": Vector3(0.0, 0.02, -0.62),
	"cryo_emitter": Vector3(0.0, 0.045, -0.50),
	"shock_blade": Vector3(0.0, 0.06, -0.40),
	"harvester_gauntlet": Vector3(0.0, 0.02, -0.42),
}
const ARCHETYPE_TETHER_OFFSETS: Dictionary = {
	"harvester_gauntlet": Vector3(0.0, 0.02, -0.44),
	"cryo_emitter": Vector3(0.0, 0.045, -0.52),
	"shock_blade": Vector3(0.0, 0.06, -0.42),
}
const DEFAULT_MUZZLE_OFFSET: Vector3 = Vector3(0.0, 0.04, -0.46)

@export var sway_amount: float = 0.04
@export var bob_speed: float = 9.0
@export var bob_amount: float = 0.025
@export var recoil_kick: float = 0.09
@export var element_color: Color = Color(0.15, 0.9, 1.0, 1.0)

## Element colors indexed by DamageTypes.Element value (matches ProceduralWeaponData.ELEMENT_NAMES).
const ELEMENT_COLORS: Array[Color] = [
	Color(1.0, 0.72, 0.24),  # KINETIC (amber)
	Color(1.0, 0.42, 0.10),  # INCENDIARY
	Color(0.20, 0.68, 1.0),  # SHOCK (electric blue)
	Color(0.46, 1.0, 0.18),  # CORROSIVE (toxic green)
	Color(0.76, 0.94, 1.0),  # CRYO (icy white-blue)
	Color(0.12, 0.96, 0.92), # RADIATION / PLASMA (cyan)
]

var _base_pos: Vector3 = Vector3(0.32, -0.26, -0.52)
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_time: float = 0.0
var _recoil: float = 0.0
var _recoil_vel: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_pitch_vel: float = 0.0
var _recoil_roll: float = 0.0
var _recoil_roll_vel: float = 0.0
var _strafe_tilt: float = 0.0
var _wall_tilt: float = 0.0
var _slide_tilt: float = 0.0
var _slide_drop: float = 0.0
var _land_dip: float = 0.0
var _land_dip_vel: float = 0.0
var _ext_motion_active: bool = false
var _ext_horiz_speed: float = 0.0
var _ext_max_speed: float = 10.2
var _ext_on_floor: bool = true
var _ext_is_sprinting: bool = false
var _ext_is_sliding: bool = false
var _ext_slide_roll_dir: float = -1.0
var _ext_is_wall_running: bool = false
var _ext_wall_side: float = 0.0
var _ext_strafe_input: float = 0.0
var _ext_is_ads: bool = false
var _muzzle_light: OmniLight3D = null
var _muzzle_flash_mesh: Node3D = null
var _muzzle_flash_mat: StandardMaterial3D = null
var _muzzle_marker: Node3D = null
var _tether_marker: Node3D = null
var _flash_timer: float = 0.0
var _flash_duration: float = 0.055
var _tracer_mesh: MeshInstance3D = null
var _tracer_mat: StandardMaterial3D = null
var _tracer_timer: float = 0.0
var _model_root: Node3D = null
var _arms_nodes: Array[Node3D] = []
var _current_archetype: String = ""
var _current_uses_glb: bool = false
var _trim_mats: Array[StandardMaterial3D] = []
var _chassis_mats: Array[Material] = []
var _secondary_mats: Array[Material] = []
var _visor_override_active: bool = false
var _cosmetic_visor_color: Color = Color(0.15, 0.9, 1.0, 1.0)
var _cosmetic_emission_energy: float = 1.6
var _reload_held: bool = false
var _reload_dip: float = 0.0
var _reload_tilt: float = 0.0


const PREFERRED_WEAPON_PATTERNS: Array[String] = [
	"*AssaultRifle*",
	"*Rifle*",
	"*SciFi*",
	"AR_*",
	"Sniper_*",
	"*SMG*",
	"*Shotgun*",
	"*Pistol*",
]
const EXCLUDED_PART_PATTERNS: Array[String] = [
	"*Accessory*",
	"*Barrel*",
	"*Body*",
	"*Grip*",
	"*Magazine*",
	"*Mag*",
	"*Scope*",
	"*Sight*",
	"*Stock*",
	"*Suppressor*",
	"*Muzzle*",
	"*Rail*",
	"weapon_01_*",
	"weapon_02_*",
	"weapon_03_*",
	"weapon_04_*",
	"weapon_05_*",
	"weapon_06_*",
	"weapon_07_*",
	"weapon_08_*",
	"weapon_09_*",
	"weapon_10_*",
]
const TARGET_WEAPON_LENGTH: float = 0.75


static func resolve_weapon_archetype(weapon: ProceduralWeaponData) -> String:
	if weapon == null:
		return ""
	var label := ("%s %s" % [weapon.display_name, weapon.weapon_id]).to_lower()
	if "gauntlet" in label or "harvester" in label or "tether" in label:
		return "harvester_gauntlet"
	if "blade" in label or "katana" in label or "sword" in label or "melee" in label:
		return "shock_blade"
	if "cryo" in label or "frost" in label or "emitter" in label or "freeze" in label:
		return "cryo_emitter"
	if "minigun" in label or "rotary" in label or "gatling" in label or "chaingun" in label:
		return "rotary_minigun"
	if "revolver" in label or "handcannon" in label or "hand cannon" in label or "magnum" in label or "pistol" in label:
		return "revolver_handcannon"
	if "shotgun" in label or "scatter" in label:
		return "scatter_shotgun"
	if "sniper" in label or "rail" in label or str(weapon.installed_mods.get("optic", "")) == "rail_sniper_optic":
		return "rail_sniper"
	if "launcher" in label or "plasma" in label or "mortar" in label or str(weapon.installed_mods.get("core", "")) == "core_plasma":
		return "plasma_launcher"
	if "smg" in label or "volt" in label:
		return "volt_smg"
	if "assault" in label or "rifle" in label or "carbine" in label:
		return "assault_rifle"
	# Infer silhouette from generated stats when no explicit archetype keyword is present.
	if weapon.element == DamageTypes.Element.CRYO:
		return "cryo_emitter"
	if weapon.effective_range >= 42.0:
		return "rail_sniper"
	if weapon.fire_rate >= 10.0 and weapon.magazine_size >= 50:
		return "rotary_minigun"
	if weapon.damage >= 28.0 and weapon.fire_rate <= 4.5:
		return "plasma_launcher"
	if weapon.magazine_size <= 8 and weapon.effective_range <= 28.0:
		return "revolver_handcannon"
	if weapon.fire_rate >= 7.8 or (weapon.magazine_size >= 34 and weapon.effective_range <= 32.0):
		return "volt_smg"
	if weapon.effective_range <= 22.0 and weapon.damage >= 18.0:
		return "scatter_shotgun"
	if weapon.magazine_size >= 24 and weapon.effective_range >= 28.0:
		return "assault_rifle"
	return ""


func _ready() -> void:
	position = _base_pos
	_muzzle_marker = Node3D.new()
	_muzzle_marker.name = "MuzzleMarker"
	_muzzle_marker.position = DEFAULT_MUZZLE_OFFSET
	add_child(_muzzle_marker)

	_tether_marker = Node3D.new()
	_tether_marker.name = "TetherAttachMarker"
	_tether_marker.position = DEFAULT_MUZZLE_OFFSET
	add_child(_tether_marker)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = DEFAULT_MUZZLE_OFFSET + Vector3(0.0, 0.0, -0.02)
	_muzzle_light.light_color = element_color
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 4.5
	_muzzle_light.shadow_enabled = false
	add_child(_muzzle_light)

	_muzzle_flash_mesh = Node3D.new()
	_muzzle_flash_mesh.name = "MuzzleFlashStar"
	_muzzle_flash_mesh.position = _muzzle_marker.position
	_muzzle_flash_mat = StandardMaterial3D.new()
	_muzzle_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_muzzle_flash_mat.albedo_color = Color(element_color.r, element_color.g, element_color.b, 0.94)
	_muzzle_flash_mat.emission_enabled = true
	_muzzle_flash_mat.emission = element_color
	_muzzle_flash_mat.emission_energy_multiplier = 4.5
	var f_core := MeshInstance3D.new()
	var fc_mesh := BoxMesh.new()
	fc_mesh.size = Vector3(0.055, 0.055, 0.19)
	fc_mesh.material = _muzzle_flash_mat
	f_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_core.mesh = fc_mesh
	_muzzle_flash_mesh.add_child(f_core)
	var f_cross_a := MeshInstance3D.new()
	var fs_mesh := BoxMesh.new()
	fs_mesh.size = Vector3(0.22, 0.032, 0.032)
	fs_mesh.material = _muzzle_flash_mat
	f_cross_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_cross_a.mesh = fs_mesh
	_muzzle_flash_mesh.add_child(f_cross_a)
	var f_cross_b := MeshInstance3D.new()
	f_cross_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_cross_b.mesh = fs_mesh
	f_cross_b.rotation.z = PI * 0.5
	_muzzle_flash_mesh.add_child(f_cross_b)
	_muzzle_flash_mesh.visible = false
	add_child(_muzzle_flash_mesh)

	_tracer_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, 12.0)
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.albedo_color = element_color
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = element_color
	_tracer_mat.emission_energy_multiplier = 4.0
	box.material = _tracer_mat
	_tracer_mesh.mesh = box
	_tracer_mesh.position = Vector3(0.0, 0.03, -6.5)
	_tracer_mesh.visible = false
	add_child(_tracer_mesh)

	_swap_weapon_model("")


func _swap_weapon_model(archetype: String) -> void:
	_current_archetype = archetype
	if _model_root != null and is_instance_valid(_model_root):
		remove_child(_model_root)
		_model_root.queue_free()
		_model_root = null
	for arm in _arms_nodes:
		if arm != null and is_instance_valid(arm):
			remove_child(arm)
			arm.queue_free()
	_arms_nodes.clear()
	_trim_mats.clear()
	_chassis_mats.clear()
	_secondary_mats.clear()

	var loaded_node: Node3D = null
	_current_uses_glb = false
	if ARCHETYPE_GLBS.has(archetype):
		var arch_path := str(ARCHETYPE_GLBS[archetype])
		if ResourceLoader.exists(arch_path):
			loaded_node = GLBModelLoaderScript.load_glb(arch_path)
			if loaded_node != null:
				_current_uses_glb = true
				AssetResolver.apply_cel_style(loaded_node, element_color)
				StylizedMaterialLibScript.apply_ink_outline_recursive(loaded_node, 0.010)
				AssetResolver.bind_animations(loaded_node)

	if loaded_node == null:
		var has_glb := not AssetResolver.list_preferred_models(WEAPONS_DIR, PREFERRED_WEAPON_PATTERNS, EXCLUDED_PART_PATTERNS).is_empty()
		_current_uses_glb = has_glb
		loaded_node = AssetResolver.instantiate_preferred_or_fallback(
			WEAPONS_DIR,
			PREFERRED_WEAPON_PATTERNS,
			_build_fallback_blaster,
			-1.0,
			element_color,
			true,
			EXCLUDED_PART_PATTERNS
		)

	_model_root = loaded_node
	_orient_and_scale_weapon(_model_root, TARGET_WEAPON_LENGTH)
	add_child(_model_root)
	_collect_emissive_mats(_model_root)
	if not _current_uses_glb:
		_build_robotic_arms()
	_collect_chassis_mats(self)
	_update_muzzle_attachment(archetype)


func _update_muzzle_attachment(archetype: String) -> void:
	var offset: Vector3 = ARCHETYPE_MUZZLE_OFFSETS.get(archetype, DEFAULT_MUZZLE_OFFSET) as Vector3
	var tether_offset: Vector3 = ARCHETYPE_TETHER_OFFSETS.get(archetype, offset) as Vector3
	if _model_root != null and is_instance_valid(_model_root):
		for marker_name in ["MuzzlePoint", "Muzzle", "BarrelTip"]:
			var found := _model_root.find_child(marker_name, true, false)
			if found is Node3D:
				var xf := Transform3D.IDENTITY
				var cur: Node = found
				while cur != null and cur != self:
					if cur is Node3D:
						xf = (cur as Node3D).transform * xf
					cur = cur.get_parent()
				offset = xf.origin
				break
		for t_name in ["TetherPoint", "BeamAttach", "GauntletTip"]:
			var t_found := _model_root.find_child(t_name, true, false)
			if t_found is Node3D:
				var txf := Transform3D.IDENTITY
				var tcur: Node = t_found
				while tcur != null and tcur != self:
					if tcur is Node3D:
						txf = (tcur as Node3D).transform * txf
					tcur = tcur.get_parent()
				tether_offset = txf.origin
				break
	if _muzzle_marker != null:
		_muzzle_marker.position = offset
	if _tether_marker != null:
		_tether_marker.position = tether_offset
	if _muzzle_flash_mesh != null:
		_muzzle_flash_mesh.position = offset
	if _muzzle_light != null:
		_muzzle_light.position = offset + Vector3(0.0, 0.0, -0.02)
	if _tracer_mesh != null:
		_tracer_mesh.position = Vector3(offset.x, offset.y - 0.01, offset.z - 6.0)


func _orient_and_scale_weapon(root: Node3D, target_length: float) -> void:
	if root == null or target_length <= 0.0:
		return
	var has_bounds := false
	var combined := AABB()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var moved := AABB(aabb.position + mi.position, aabb.size)
				if not has_bounds:
					combined = moved
					has_bounds = true
				else:
					combined = combined.merge(moved)
		for child in cur.get_children():
			stack.append(child)
	if not has_bounds:
		return
	var horizontal_len := maxf(combined.size.x, combined.size.z)
	if horizontal_len <= 0.001:
		return
	if combined.size.x > combined.size.z:
		root.rotation.y += PI * 0.5
	root.rotation.y += PI
	var factor := target_length / horizontal_len
	root.scale = root.scale * factor


func _build_robotic_arms() -> void:
	var arm_mat := StylizedMeshFactory.make_cel_material(Color(0.22, 0.25, 0.30), Color.BLACK, 0.0, element_color, 0.4)
	var joint_mat := StylizedMeshFactory.make_cel_material(element_color, element_color, 1.4, element_color, 0.5)
	_chassis_mats.append(arm_mat)
	_secondary_mats.append(joint_mat)
	var right_arm := MeshInstance3D.new()
	right_arm.name = "RightRoboticArm"
	var r_mesh := BoxMesh.new()
	r_mesh.size = Vector3(0.09, 0.09, 0.38)
	right_arm.mesh = r_mesh
	right_arm.material_override = arm_mat
	right_arm.position = Vector3(0.06, -0.09, 0.20)
	right_arm.rotation_degrees = Vector3(-8.0, 12.0, 0.0)
	add_child(right_arm)
	_arms_nodes.append(right_arm)

	var left_arm := MeshInstance3D.new()
	left_arm.name = "LeftRoboticArm"
	var l_mesh := BoxMesh.new()
	l_mesh.size = Vector3(0.08, 0.08, 0.34)
	left_arm.mesh = l_mesh
	left_arm.material_override = arm_mat
	left_arm.position = Vector3(-0.14, -0.10, 0.04)
	left_arm.rotation_degrees = Vector3(-6.0, -34.0, 0.0)
	add_child(left_arm)
	_arms_nodes.append(left_arm)

	var wrist_ring := MeshInstance3D.new()
	wrist_ring.name = "RightWristGlow"
	var w_mesh := BoxMesh.new()
	w_mesh.size = Vector3(0.098, 0.098, 0.03)
	wrist_ring.mesh = w_mesh
	wrist_ring.material_override = joint_mat
	wrist_ring.position = Vector3(0.05, -0.08, 0.08)
	add_child(wrist_ring)
	_arms_nodes.append(wrist_ring)

	var left_coil := MeshInstance3D.new()
	left_coil.name = "LeftShockCoil"
	var lc_mesh := BoxMesh.new()
	lc_mesh.size = Vector3(0.09, 0.09, 0.028)
	left_coil.mesh = lc_mesh
	left_coil.material_override = joint_mat
	left_coil.position = Vector3(-0.11, -0.09, -0.06)
	add_child(left_coil)
	_arms_nodes.append(left_coil)

	var receiver_coil := MeshInstance3D.new()
	receiver_coil.name = "ReceiverShockCoil"
	var rc_mesh := BoxMesh.new()
	rc_mesh.size = Vector3(0.11, 0.045, 0.16)
	receiver_coil.mesh = rc_mesh
	receiver_coil.material_override = joint_mat
	receiver_coil.position = Vector3(-0.02, 0.03, -0.10)
	add_child(receiver_coil)
	_arms_nodes.append(receiver_coil)


func _build_fallback_blaster() -> Node3D:
	var smf: GDScript = load("res://core/visuals/stylized_mesh_factory.gd")
	if smf != null:
		return smf.call("build_weapon_viewmodel", element_color) as Node3D
	var root := Node3D.new()
	var body := AssetResolver.build_stylized_box(Vector3(0.11, 0.14, 0.44), Color(0.16, 0.18, 0.22), element_color)
	root.add_child(body)
	var barrel := AssetResolver.build_stylized_box(Vector3(0.055, 0.055, 0.34), Color(0.28, 0.31, 0.36), Color.TRANSPARENT)
	barrel.position = Vector3(0.0, 0.03, -0.28)
	root.add_child(barrel)
	return root


## Recolors muzzle light, tracer, and fallback blaster energy trim to the equipped weapon's element,
## and swaps to the matching archetype GLB silhouette when available.
func set_weapon(weapon: ProceduralWeaponData) -> void:
	_reload_held = false
	if weapon == null:
		return
	element_color = ELEMENT_COLORS[weapon.element] if weapon.element >= 0 and weapon.element < ELEMENT_COLORS.size() else Color.WHITE
	var archetype := resolve_weapon_archetype(weapon)
	if archetype != _current_archetype:
		_swap_weapon_model(archetype)
	var accent := _cosmetic_visor_color if _visor_override_active else element_color
	if _muzzle_light:
		_muzzle_light.light_color = accent
	if _muzzle_flash_mat:
		_muzzle_flash_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.94)
		_muzzle_flash_mat.emission = accent
	if _tracer_mat:
		_tracer_mat.albedo_color = accent
		_tracer_mat.emission = accent
	for mat in _trim_mats:
		mat.albedo_color = accent
		mat.emission = accent
	if not weapon.paint_id.is_empty():
		apply_paint_finish(weapon.paint_id)


func apply_paint_finish(paint_id: String) -> void:
	var paint: Dictionary = WeaponModCatalogScript.get_paint(paint_id)
	if paint.is_empty():
		return
	var primary: Color = paint.get("primary_color", Color(0.22, 0.25, 0.30)) as Color
	var secondary: Color = paint.get("secondary_color", Color(0.14, 0.16, 0.20)) as Color
	var accent: Color = paint.get("accent_color", element_color) as Color
	var metallic: float = float(paint.get("metallic", 0.65))
	var roughness: float = float(paint.get("roughness", 0.36))
	var emission_energy: float = float(paint.get("emission_energy", 1.6))
	apply_cosmetic(primary, secondary, accent, metallic, roughness, emission_energy)


func apply_cosmetic(chassis_col: Color, secondary_col: Color, visor_col: Color, metallic: float = 0.65, roughness: float = 0.36, emission_energy: float = 1.6) -> void:
	_visor_override_active = true
	_cosmetic_visor_color = visor_col
	_cosmetic_emission_energy = emission_energy
	var eff_emission := emission_energy if CombatJuice.is_high_quality() else (emission_energy * 0.55)
	for mat in _chassis_mats:
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.albedo_color = chassis_col
			sm.metallic = metallic
			sm.roughness = roughness
		elif mat is ShaderMaterial:
			var shm := mat as ShaderMaterial
			shm.set_shader_parameter("albedo_color", chassis_col)
			shm.set_shader_parameter("base_color", chassis_col)
			shm.set_shader_parameter("rim_color", visor_col)
	for mat in _secondary_mats:
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.albedo_color = secondary_col
		elif mat is ShaderMaterial:
			var shm := mat as ShaderMaterial
			shm.set_shader_parameter("albedo_color", visor_col)
			shm.set_shader_parameter("base_color", visor_col)
			shm.set_shader_parameter("emission_color", visor_col)
			shm.set_shader_parameter("emission_strength", eff_emission)
			shm.set_shader_parameter("rim_color", visor_col)
	for mat in _trim_mats:
		mat.albedo_color = visor_col
		mat.emission = visor_col
		mat.emission_energy_multiplier = eff_emission
	if _muzzle_light:
		_muzzle_light.light_color = visor_col
	if _muzzle_flash_mat:
		_muzzle_flash_mat.albedo_color = Color(visor_col.r, visor_col.g, visor_col.b, 0.94)
		_muzzle_flash_mat.emission = visor_col
	if _tracer_mat:
		_tracer_mat.albedo_color = visor_col
		_tracer_mat.emission = visor_col


func _collect_chassis_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi != _tracer_mesh and mi.mesh != null:
			var lname := mi.name.to_lower()
			var is_glow := ("glow" in lname or "coil" in lname or "visor" in lname or "trim" in lname)
			if mi.material_override is Material:
				if is_glow and not _secondary_mats.has(mi.material_override):
					_secondary_mats.append(mi.material_override)
				elif not is_glow and not _chassis_mats.has(mi.material_override):
					_chassis_mats.append(mi.material_override)
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat is StandardMaterial3D and not (mat as StandardMaterial3D).emission_enabled:
					var dup := (mat as StandardMaterial3D).duplicate()
					mi.set_surface_override_material(i, dup)
					if is_glow:
						_secondary_mats.append(dup)
					else:
						_chassis_mats.append(dup)
	for child in node.get_children():
		_collect_chassis_mats(child)


func _collect_emissive_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled:
					var dup := (mat as StandardMaterial3D).duplicate()
					mi.set_surface_override_material(i, dup)
					_trim_mats.append(dup)
	for child in node.get_children():
		_collect_emissive_mats(child)


## Dips the weapon rig downward while the player reloads.
func set_reloading(active: bool) -> void:
	_reload_held = active


## Feeds player parkour state into the first-person viewmodel so it banks during wall-runs,
## tilts during slides, scales bob with horizontal speed, and attenuates cleanly during ADS.
func set_motion_state(state: Dictionary) -> void:
	_ext_motion_active = true
	_ext_horiz_speed = maxf(0.0, float(state.get("horiz_speed", 0.0)))
	_ext_max_speed = maxf(1.0, float(state.get("max_speed", 10.2)))
	_ext_on_floor = bool(state.get("on_floor", true))
	_ext_is_sprinting = bool(state.get("is_sprinting", false))
	_ext_is_sliding = bool(state.get("is_sliding", false))
	_ext_slide_roll_dir = float(state.get("slide_roll_dir", -1.0))
	_ext_is_wall_running = bool(state.get("is_wall_running", false))
	_ext_wall_side = float(state.get("wall_side", 0.0))
	_ext_strafe_input = clampf(float(state.get("strafe_input", 0.0)), -1.0, 1.0)
	_ext_is_ads = bool(state.get("is_ads", false))


## Adds a spring-damped vertical landing dip impulse proportional to fall impact.
func trigger_landing_impact(impact: float) -> void:
	var s := clampf(impact, 0.08, 1.45)
	_land_dip_vel -= 0.72 * s


func add_sway(rel_motion: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - rel_motion.x * 0.0012, -sway_amount, sway_amount)
	_sway_offset.y = clampf(_sway_offset.y + rel_motion.y * 0.0012, -sway_amount, sway_amount)


func get_muzzle_global_position() -> Vector3:
	if _muzzle_marker != null and _muzzle_marker.is_inside_tree():
		return _muzzle_marker.global_position
	return global_position


func get_tether_global_position() -> Vector3:
	if _tether_marker != null and _tether_marker.is_inside_tree():
		return _tether_marker.global_position
	return get_muzzle_global_position()


func fire(kick_scale: float = 1.0, is_ads: bool = false) -> void:
	var ads_mult := 0.62 if is_ads else 1.0
	var strength := clampf(kick_scale, 0.45, 2.2) * ads_mult
	# Spring impulses give snappy kickback with smooth damped recovery.
	_recoil_vel += (recoil_kick * 14.5) * strength
	_recoil_pitch_vel += 2.35 * strength
	_recoil_roll_vel += randf_range(-1.05, 1.05) * strength
	_recoil = maxf(_recoil, recoil_kick * 0.45 * strength)
	_recoil_pitch = maxf(_recoil_pitch, 0.05 * strength)
	_flash_duration = 0.055 if CombatJuice.is_high_quality() else 0.042
	_flash_timer = _flash_duration
	_tracer_timer = 0.042
	if _muzzle_light:
		_muzzle_light.light_energy = (5.0 if CombatJuice.is_high_quality() else 2.5) * clampf(kick_scale, 0.75, 1.5)
	if _muzzle_flash_mesh:
		_muzzle_flash_mesh.visible = true
		_muzzle_flash_mesh.rotation.z = randf_range(0.0, PI)
		var fscale := clampf(kick_scale, 0.72, 1.65) * randf_range(0.88, 1.18)
		_muzzle_flash_mesh.scale = Vector3.ONE * fscale
	if _tracer_mesh:
		_tracer_mesh.visible = true


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, 10.0 * dt)

	# Critically damped-ish spring recovery for snappy, tactile gun kick.
	var pos_accel := -165.0 * _recoil - 22.0 * _recoil_vel
	_recoil_vel += pos_accel * dt
	_recoil = clampf(_recoil + _recoil_vel * dt, -0.025, 0.24)

	var pitch_accel := -145.0 * _recoil_pitch - 20.0 * _recoil_pitch_vel
	_recoil_pitch_vel += pitch_accel * dt
	_recoil_pitch = clampf(_recoil_pitch + _recoil_pitch_vel * dt, -0.06, 0.34)

	var roll_accel := -130.0 * _recoil_roll - 18.0 * _recoil_roll_vel
	_recoil_roll_vel += roll_accel * dt
	_recoil_roll = clampf(_recoil_roll + _recoil_roll_vel * dt, -0.18, 0.18)

	var move_vec := Vector2.ZERO
	var strafe_x := 0.0
	var moving := false
	var speed_ratio := 1.0
	var bob_mult := 1.0
	if _ext_motion_active:
		strafe_x = _ext_strafe_input
		speed_ratio = clampf(_ext_horiz_speed / _ext_max_speed, 0.0, 1.55)
		moving = (_ext_on_floor or _ext_is_wall_running) and not _ext_is_sliding and _ext_horiz_speed > 0.35
		bob_mult = clampf(speed_ratio, 0.35, 1.35) * (1.28 if (_ext_is_sprinting or _ext_is_wall_running) else 1.0) * (0.30 if _ext_is_ads else 1.0)
	else:
		move_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		strafe_x = move_vec.x
		moving = move_vec.length() > 0.1
		speed_ratio = 1.0
		bob_mult = 1.0 if moving else 0.0

	if moving:
		_bob_time += dt * bob_speed * clampf(speed_ratio * (1.25 if _ext_is_wall_running else 1.0), 0.55, 1.65)
	else:
		_bob_time = move_toward(_bob_time, 0.0, dt * 3.0)

	var bob_x := cos(_bob_time) * bob_amount * bob_mult * (1.0 if moving else 0.0)
	var bob_y := absf(sin(_bob_time)) * bob_amount * bob_mult * (1.0 if moving else 0.0)

	# Spring-damped landing dip on touchdown
	var land_acc := -145.0 * _land_dip - 17.0 * _land_dip_vel
	_land_dip_vel += land_acc * dt
	_land_dip = clampf(_land_dip + _land_dip_vel * dt, -0.095, 0.03)

	var motion_att := 0.32 if _ext_is_ads else 1.0
	var strafe_target := -strafe_x * 0.068 * motion_att
	var wall_target := _ext_wall_side * 0.165 * motion_att if _ext_is_wall_running else 0.0
	var slide_target := _ext_slide_roll_dir * 0.24 * motion_att if _ext_is_sliding else 0.0
	var slide_drop_target := 0.038 * motion_att if _ext_is_sliding else (0.018 * motion_att if _ext_is_wall_running else 0.0)
	var tilt_w := clampf(dt * 11.0, 0.0, 1.0)
	_strafe_tilt = lerpf(_strafe_tilt, strafe_target, tilt_w)
	_wall_tilt = lerpf(_wall_tilt, wall_target, tilt_w)
	_slide_tilt = lerpf(_slide_tilt, slide_target, tilt_w)
	_slide_drop = lerpf(_slide_drop, slide_drop_target, tilt_w)

	var dip_target := 0.12 if _reload_held else 0.0
	var tilt_target := 1.0 if _reload_held else 0.0
	_reload_dip = move_toward(_reload_dip, dip_target, 0.75 * dt)
	_reload_tilt = lerpf(_reload_tilt, tilt_target, clampf(dt * 10.0, 0.0, 1.0))

	position = _base_pos + Vector3(_sway_offset.x + bob_x + _wall_tilt * 0.06, _sway_offset.y - bob_y - _reload_dip - _slide_drop + _land_dip, _recoil)
	rotation.x = _recoil_pitch - _reload_tilt * 0.34 + _land_dip * 0.85
	rotation.z = _strafe_tilt + _wall_tilt + _slide_tilt + _recoil_roll - _reload_tilt * 0.48

	if _flash_timer > 0.0:
		_flash_timer -= dt
		var frac := clampf(_flash_timer / maxf(_flash_duration, 0.01), 0.0, 1.0)
		if _muzzle_light:
			_muzzle_light.light_energy = (5.0 if CombatJuice.is_high_quality() else 2.5) * frac
		if _muzzle_flash_mat:
			_muzzle_flash_mat.albedo_color.a = frac * 0.94
		if _muzzle_flash_mesh:
			_muzzle_flash_mesh.scale = _muzzle_flash_mesh.scale.lerp(Vector3.ONE * 0.25, clampf(dt * 24.0, 0.0, 1.0))
		if _flash_timer <= 0.0:
			if _muzzle_light:
				_muzzle_light.light_energy = 0.0
			if _muzzle_flash_mesh:
				_muzzle_flash_mesh.visible = false

	if _tracer_timer > 0.0:
		_tracer_timer -= dt
		if _tracer_timer <= 0.0 and _tracer_mesh:
			_tracer_mesh.visible = false
