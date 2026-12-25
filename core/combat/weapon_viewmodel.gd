extends Node3D
class_name WeaponViewmodel

## First-person stylized weapon rig with sway, bob, recoil kick, muzzle flash, and tracer beam.

const WEAPONS_DIR: String = "res://packs/base_campaign/assets/models/weapons"

@export var sway_amount: float = 0.04
@export var bob_speed: float = 9.0
@export var bob_amount: float = 0.025
@export var recoil_kick: float = 0.09
@export var element_color: Color = Color(0.15, 0.9, 1.0, 1.0)

## Element colors indexed by DamageTypes.Element value (matches ProceduralWeaponData.ELEMENT_NAMES).
const ELEMENT_COLORS: Array[Color] = [
	Color(1.0, 1.0, 1.0),    # KINETIC
	Color(1.0, 0.38, 0.15),  # INCENDIARY
	Color(0.3, 0.82, 1.0),   # SHOCK
	Color(0.55, 1.0, 0.2),   # CORROSIVE
	Color(0.72, 0.95, 1.0),  # CRYO
	Color(0.55, 0.9, 0.35),  # RADIATION
]

var _base_pos: Vector3 = Vector3(0.32, -0.26, -0.52)
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_time: float = 0.0
var _recoil: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_roll: float = 0.0
var _strafe_tilt: float = 0.0
var _muzzle_light: OmniLight3D = null
var _flash_timer: float = 0.0
var _tracer_mesh: MeshInstance3D = null
var _tracer_mat: StandardMaterial3D = null
var _tracer_timer: float = 0.0
var _model_root: Node3D = null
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
]
const TARGET_WEAPON_LENGTH: float = 0.75


func _ready() -> void:
	position = _base_pos
	var has_glb := not AssetResolver.list_preferred_models(WEAPONS_DIR, PREFERRED_WEAPON_PATTERNS, EXCLUDED_PART_PATTERNS).is_empty()
	_model_root = AssetResolver.instantiate_preferred_or_fallback(
		WEAPONS_DIR,
		PREFERRED_WEAPON_PATTERNS,
		_build_fallback_blaster,
		-1.0,
		element_color,
		true,
		EXCLUDED_PART_PATTERNS
	)
	_orient_and_scale_weapon(_model_root, TARGET_WEAPON_LENGTH)
	add_child(_model_root)
	_collect_emissive_mats(_model_root)
	if not has_glb:
		_build_robotic_arms()
	_collect_chassis_mats(self)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.0, 0.04, -0.45)
	_muzzle_light.light_color = element_color
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 4.5
	add_child(_muzzle_light)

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

	var left_arm := MeshInstance3D.new()
	left_arm.name = "LeftRoboticArm"
	var l_mesh := BoxMesh.new()
	l_mesh.size = Vector3(0.08, 0.08, 0.34)
	left_arm.mesh = l_mesh
	left_arm.material_override = arm_mat
	left_arm.position = Vector3(-0.14, -0.10, 0.04)
	left_arm.rotation_degrees = Vector3(-6.0, -34.0, 0.0)
	add_child(left_arm)

	var wrist_ring := MeshInstance3D.new()
	wrist_ring.name = "RightWristGlow"
	var w_mesh := BoxMesh.new()
	w_mesh.size = Vector3(0.098, 0.098, 0.03)
	wrist_ring.mesh = w_mesh
	wrist_ring.material_override = joint_mat
	wrist_ring.position = Vector3(0.05, -0.08, 0.08)
	add_child(wrist_ring)

	var left_coil := MeshInstance3D.new()
	left_coil.name = "LeftShockCoil"
	var lc_mesh := BoxMesh.new()
	lc_mesh.size = Vector3(0.09, 0.09, 0.028)
	left_coil.mesh = lc_mesh
	left_coil.material_override = joint_mat
	left_coil.position = Vector3(-0.11, -0.09, -0.06)
	add_child(left_coil)

	var receiver_coil := MeshInstance3D.new()
	receiver_coil.name = "ReceiverShockCoil"
	var rc_mesh := BoxMesh.new()
	rc_mesh.size = Vector3(0.11, 0.045, 0.16)
	receiver_coil.mesh = rc_mesh
	receiver_coil.material_override = joint_mat
	receiver_coil.position = Vector3(-0.02, 0.03, -0.10)
	add_child(receiver_coil)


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


## Recolors muzzle light, tracer, and fallback blaster energy trim to the equipped weapon's element.
func set_weapon(weapon: ProceduralWeaponData) -> void:
	_reload_held = false
	if weapon == null:
		return
	element_color = ELEMENT_COLORS[weapon.element] if weapon.element >= 0 and weapon.element < ELEMENT_COLORS.size() else Color.WHITE
	var accent := _cosmetic_visor_color if _visor_override_active else element_color
	if _muzzle_light:
		_muzzle_light.light_color = accent
	if _tracer_mat:
		_tracer_mat.albedo_color = accent
		_tracer_mat.emission = accent
	for mat in _trim_mats:
		mat.albedo_color = accent
		mat.emission = accent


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


func add_sway(rel_motion: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - rel_motion.x * 0.0012, -sway_amount, sway_amount)
	_sway_offset.y = clampf(_sway_offset.y + rel_motion.y * 0.0012, -sway_amount, sway_amount)


func fire() -> void:
	_recoil = recoil_kick
	_recoil_pitch = 0.14
	_recoil_roll = randf_range(-0.045, 0.045)
	_flash_timer = 0.06
	_tracer_timer = 0.045
	if _muzzle_light:
		_muzzle_light.light_energy = 5.5
	if _tracer_mesh:
		_tracer_mesh.visible = true


func _process(delta: float) -> void:
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, 10.0 * delta)
	_recoil = move_toward(_recoil, 0.0, 0.72 * delta)
	_recoil_pitch = move_toward(_recoil_pitch, 0.0, 1.35 * delta)
	_recoil_roll = move_toward(_recoil_roll, 0.0, 0.65 * delta)

	var move_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := move_vec.length() > 0.1
	if moving:
		_bob_time += delta * bob_speed
	else:
		_bob_time = move_toward(_bob_time, 0.0, delta * 2.0)

	var bob_x := cos(_bob_time) * bob_amount * (1.0 if moving else 0.0)
	var bob_y := absf(sin(_bob_time)) * bob_amount * (1.0 if moving else 0.0)
	_strafe_tilt = lerpf(_strafe_tilt, -move_vec.x * 0.065, clampf(delta * 10.0, 0.0, 1.0))

	var dip_target := 0.12 if _reload_held else 0.0
	var tilt_target := 1.0 if _reload_held else 0.0
	_reload_dip = move_toward(_reload_dip, dip_target, 0.75 * delta)
	_reload_tilt = lerpf(_reload_tilt, tilt_target, clampf(delta * 10.0, 0.0, 1.0))

	position = _base_pos + Vector3(_sway_offset.x + bob_x, _sway_offset.y - bob_y - _reload_dip, _recoil)
	rotation.x = _recoil_pitch - _reload_tilt * 0.34
	rotation.z = _strafe_tilt + _recoil_roll - _reload_tilt * 0.48

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _muzzle_light:
			_muzzle_light.light_energy = 0.0

	if _tracer_timer > 0.0:
		_tracer_timer -= delta
		if _tracer_timer <= 0.0 and _tracer_mesh:
			_tracer_mesh.visible = false
