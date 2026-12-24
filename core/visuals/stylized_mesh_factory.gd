class_name StylizedMeshFactory
extends RefCounted

## Builds layered, multi-part stylized sci-fi silhouettes with cel-shaded
## materials and crisp emissive accents for entities that lack custom GLBs.

const INK_OUTLINE_SHADER: Shader = preload("res://core/visuals/ink_outline.gdshader")
const CEL_MATERIAL_SHADER: Shader = preload("res://core/visuals/cel_material.gdshader")

const HOSTILE_RED := Color(1.0, 0.18, 0.22)
const SUBVERTED_CYAN := Color(0.15, 0.92, 1.0)
const OMNI_AMBER := Color(1.0, 0.68, 0.15)
const ARCHON_MAGENTA := Color(0.95, 0.2, 0.85)
const CHASSIS_DARK := Color(0.15, 0.17, 0.22)
const CHASSIS_MID := Color(0.26, 0.29, 0.36)
const CHASSIS_LIGHT := Color(0.72, 0.75, 0.82)

static var _outline_enabled: bool = true


static func set_outline_enabled(enabled: bool) -> void:
	_outline_enabled = enabled


static func is_outline_enabled() -> bool:
	return _outline_enabled


## Creates a full-screen ink-outline post-process quad suitable for attaching to a Camera3D.
static func create_outline_quad(enabled: bool = true) -> MeshInstance3D:
	_outline_enabled = enabled
	var quad_node := MeshInstance3D.new()
	quad_node.name = "InkOutlinePostProcess"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad_node.mesh = quad
	quad_node.extra_cull_margin = 16384.0
	quad_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = INK_OUTLINE_SHADER
	mat.set_shader_parameter("enabled", enabled)
	quad_node.material_override = mat
	quad_node.visible = enabled
	return quad_node


## Updates an existing outline quad's toggle state.
static func apply_outline_toggle(quad_node: MeshInstance3D, enabled: bool) -> void:
	_outline_enabled = enabled
	if quad_node == null:
		return
	quad_node.visible = enabled
	if quad_node.material_override is ShaderMaterial:
		(quad_node.material_override as ShaderMaterial).set_shader_parameter("enabled", enabled)


static func make_cel_material(
	albedo: Color,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	rim_color: Color = Color(0.35, 0.85, 1.0),
	rim_strength: float = 0.35
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_MATERIAL_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("emission_color", emission)
	mat.set_shader_parameter("emission_energy", emission_energy)
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("rim_strength", rim_strength)
	return mat


static func _box(size: Vector3, pos: Vector3, mat: Material, node_name: String = "Part") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	return mi


static func _cyl(top_r: float, bot_r: float, height: float, pos: Vector3, mat: Material, node_name: String = "Cyl") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = 10
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	return mi


## Builds a stylized multi-part mesh for the requested archetype.
## Supported: "weapon_viewmodel", "corp_drone", "corp_enforcer",
## "mirror_boss", "hover_bike", "convoy_hauler".
static func build(archetype: String, options: Dictionary = {}) -> Node3D:
	match archetype:
		"weapon_viewmodel":
			return build_weapon_viewmodel(options.get("element_color", SUBVERTED_CYAN))
		"corp_drone":
			return build_corp_drone(bool(options.get("subverted", false)))
		"corp_enforcer":
			return build_corp_enforcer()
		"mirror_boss":
			return build_mirror_boss(options.get("accent_color", ARCHON_MAGENTA))
		"hover_bike":
			return build_hover_bike(options.get("accent_color", SUBVERTED_CYAN))
		"convoy_hauler":
			return build_convoy_hauler()
		_:
			var fallback := Node3D.new()
			fallback.name = "Stylized_" + archetype
			fallback.add_child(_box(Vector3.ONE, Vector3.ZERO, make_cel_material(CHASSIS_MID), "FallbackBody"))
			return fallback


static func build_weapon_viewmodel(element_color: Color = SUBVERTED_CYAN) -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedWeaponViewmodel"
	var body_mat := make_cel_material(CHASSIS_DARK, Color.BLACK, 0.0, element_color, 0.3)
	var plate_mat := make_cel_material(CHASSIS_MID, Color.BLACK, 0.0, element_color, 0.25)
	var coil_mat := make_cel_material(element_color, element_color, 2.2, element_color, 0.6)

	root.add_child(_box(Vector3(0.11, 0.14, 0.44), Vector3.ZERO, body_mat, "Receiver"))
	root.add_child(_box(Vector3(0.13, 0.05, 0.30), Vector3(0.0, 0.075, -0.04), plate_mat, "UpperShroud"))
	root.add_child(_box(Vector3(0.05, 0.05, 0.36), Vector3(0.0, 0.025, -0.34), plate_mat, "Barrel"))
	root.add_child(_box(Vector3(0.06, 0.12, 0.09), Vector3(0.0, -0.10, -0.02), body_mat, "Magazine"))
	root.add_child(_box(Vector3(0.04, 0.035, 0.14), Vector3(0.0, 0.11, 0.02), plate_mat, "OpticRail"))
	# Elemental coils along barrel sides
	root.add_child(_box(Vector3(0.018, 0.035, 0.20), Vector3(-0.062, 0.025, -0.18), coil_mat, "ElementCoilLeft"))
	root.add_child(_box(Vector3(0.018, 0.035, 0.20), Vector3(0.062, 0.025, -0.18), coil_mat, "ElementCoilRight"))
	return root


static func build_corp_drone(subverted: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedCorpDrone"
	var accent := SUBVERTED_CYAN if subverted else HOSTILE_RED
	var hull_mat := make_cel_material(CHASSIS_LIGHT if not subverted else CHASSIS_MID, Color.BLACK, 0.0, accent, 0.5)
	var eye_mat := make_cel_material(accent, accent, 3.0, accent, 0.7)

	root.add_child(_box(Vector3(0.75, 0.36, 0.75), Vector3.ZERO, hull_mat, "Chassis"))
	root.add_child(_box(Vector3(0.42, 0.14, 0.10), Vector3(0.0, 0.02, -0.38), eye_mat, "Visor"))
	# Side thruster nacelles
	var left_pod := _cyl(0.12, 0.16, 0.45, Vector3(-0.52, -0.04, 0.05), hull_mat, "ThrusterLeft")
	left_pod.rotation.x = PI * 0.5
	root.add_child(left_pod)
	var right_pod := _cyl(0.12, 0.16, 0.45, Vector3(0.52, -0.04, 0.05), hull_mat, "ThrusterRight")
	right_pod.rotation.x = PI * 0.5
	root.add_child(right_pod)
	# Under-slung glow ring
	root.add_child(_cyl(0.24, 0.18, 0.08, Vector3(0.0, -0.22, 0.0), eye_mat, "HoverGlow"))
	return root


static func build_corp_enforcer() -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedCorpEnforcer"
	var armor_mat := make_cel_material(CHASSIS_DARK, Color.BLACK, 0.0, HOSTILE_RED, 0.45)
	var plate_mat := make_cel_material(CHASSIS_MID, Color.BLACK, 0.0, HOSTILE_RED, 0.3)
	var visor_mat := make_cel_material(HOSTILE_RED, HOSTILE_RED, 2.8, HOSTILE_RED, 0.6)

	root.add_child(_box(Vector3(0.72, 0.82, 0.42), Vector3(0.0, 1.15, 0.0), armor_mat, "Torso"))
	root.add_child(_box(Vector3(0.98, 0.24, 0.46), Vector3(0.0, 1.52, 0.0), plate_mat, "Pauldrons"))
	root.add_child(_box(Vector3(0.38, 0.36, 0.38), Vector3(0.0, 1.82, 0.0), armor_mat, "Helmet"))
	root.add_child(_box(Vector3(0.32, 0.10, 0.08), Vector3(0.0, 1.84, -0.20), visor_mat, "Visor"))
	root.add_child(_box(Vector3(0.22, 0.72, 0.24), Vector3(-0.20, 0.38, 0.0), plate_mat, "LegLeft"))
	root.add_child(_box(Vector3(0.22, 0.72, 0.24), Vector3(0.20, 0.38, 0.0), plate_mat, "LegRight"))
	return root


static func build_mirror_boss(accent_color: Color = ARCHON_MAGENTA) -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedArchon9"
	var frame_mat := make_cel_material(Color(0.09, 0.10, 0.14), Color.BLACK, 0.0, accent_color, 0.7)
	var gold_mat := make_cel_material(OMNI_AMBER, OMNI_AMBER, 0.4, accent_color, 0.4)
	var core_mat := make_cel_material(accent_color, accent_color, 3.6, accent_color, 0.9)

	root.add_child(_box(Vector3(1.5, 1.8, 0.9), Vector3(0.0, 2.1, 0.0), frame_mat, "MainHull"))
	root.add_child(_box(Vector3(2.4, 0.45, 0.75), Vector3(0.0, 2.95, 0.0), gold_mat, "CrownShoulder"))
	root.add_child(_cyl(0.45, 0.25, 0.75, Vector3(0.0, 3.55, 0.0), frame_mat, "ArchonHead"))
	root.add_child(_box(Vector3(0.55, 0.16, 0.12), Vector3(0.0, 3.58, -0.36), core_mat, "ArchonVisor"))
	root.add_child(_cyl(0.32, 0.32, 0.25, Vector3(0.0, 2.2, -0.46), core_mat, "SingularityCore"))
	# Floating wing fins
	root.add_child(_box(Vector3(0.22, 2.2, 0.65), Vector3(-1.55, 2.6, 0.35), frame_mat, "WingLeft"))
	root.add_child(_box(Vector3(0.22, 2.2, 0.65), Vector3(1.55, 2.6, 0.35), frame_mat, "WingRight"))
	return root


static func build_hover_bike(accent_color: Color = SUBVERTED_CYAN) -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedHoverBike"
	var body_mat := make_cel_material(CHASSIS_MID, Color.BLACK, 0.0, accent_color, 0.5)
	var trim_mat := make_cel_material(accent_color, accent_color, 2.5, accent_color, 0.7)

	root.add_child(_box(Vector3(0.9, 0.42, 2.6), Vector3(0.0, 0.55, 0.0), body_mat, "Chassis"))
	root.add_child(_box(Vector3(1.25, 0.16, 0.9), Vector3(0.0, 0.48, -1.15), body_mat, "FrontCowling"))
	root.add_child(_box(Vector3(0.65, 0.14, 0.12), Vector3(0.0, 0.56, -1.62), trim_mat, "HeadlightStrip"))
	root.add_child(_box(Vector3(0.30, 0.22, 0.55), Vector3(-0.55, 0.45, 1.05), trim_mat, "ThrusterLeft"))
	root.add_child(_box(Vector3(0.30, 0.22, 0.55), Vector3(0.55, 0.45, 1.05), trim_mat, "ThrusterRight"))
	return root


static func build_convoy_hauler() -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedConvoyHauler"
	var hull_mat := make_cel_material(CHASSIS_LIGHT, Color.BLACK, 0.0, OMNI_AMBER, 0.4)
	var dark_mat := make_cel_material(CHASSIS_DARK, Color.BLACK, 0.0, OMNI_AMBER, 0.3)
	var beacon_mat := make_cel_material(OMNI_AMBER, OMNI_AMBER, 2.8, OMNI_AMBER, 0.8)

	root.add_child(_box(Vector3(2.8, 1.8, 6.2), Vector3(0.0, 1.6, 0.0), hull_mat, "CargoHull"))
	root.add_child(_box(Vector3(2.4, 1.4, 2.0), Vector3(0.0, 1.4, -3.9), dark_mat, "Cab"))
	root.add_child(_box(Vector3(1.9, 0.45, 0.14), Vector3(0.0, 1.65, -4.92), beacon_mat, "WindshieldGlow"))
	root.add_child(_cyl(0.28, 0.36, 0.55, Vector3(0.0, 2.75, -0.5), beacon_mat, "TopBeacon"))
	return root
