extends RefCounted
class_name StateRoadAndPlazaBuilder

## Tactical arrival drop pad, GLB model resolution with trimesh collider caching,
## landmark consoles, shared PBR/urban materials, and primitive geometry helpers.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const URBAN_FACADE_SHADER: Shader = preload("res://core/visuals/urban_facade.gdshader")

const TEX_ASPHALT_ROAD_PATH: String = "res://packs/base_campaign/assets/textures/tex_asphalt_road.jpg"
const TEX_SIDEWALK_CONCRETE_PATH: String = "res://packs/base_campaign/assets/textures/tex_sidewalk_concrete.jpg"
const TEX_METAL_SCRAP_WALL_PATH: String = "res://packs/base_campaign/assets/textures/tex_metal_scrap_wall.jpg"
const TEX_MEGACORP_GLASS_FACADE_PATH: String = "res://packs/base_campaign/assets/textures/tex_megacorp_glass_facade.jpg"

const CULL_DISTANCE_SMALL: float = 110.0
const CULL_DISTANCE_MEDIUM: float = 185.0
const CULL_DISTANCE_LARGE: float = 340.0
const LAPTOP_LOW_CULL_SCALE: float = 0.6

static var laptop_low_mode: bool = false
static var _draw_distance_scale_override: float = -1.0


static func set_laptop_low_mode(enabled: bool) -> void:
	laptop_low_mode = enabled


static func set_draw_distance_scale(scale_val: float) -> void:
	_draw_distance_scale_override = clampf(scale_val, 0.4, 2.0)


static func get_draw_distance_scale() -> float:
	if _draw_distance_scale_override > 0.0:
		return _draw_distance_scale_override
	return LAPTOP_LOW_CULL_SCALE if laptop_low_mode else 1.0


static func effective_cull_distance(base_dist: float) -> float:
	if base_dist <= 0.0:
		return 0.0
	return base_dist * get_draw_distance_scale()


static func apply_visibility_range(
	node: Node,
	end_dist: float,
	margin: float = 15.0,
	gi_mode: GeometryInstance3D.GIMode = GeometryInstance3D.GI_MODE_STATIC
) -> void:
	if node == null or end_dist <= 0.0:
		return
	var cull_scale := get_draw_distance_scale()
	var scaled_end := end_dist * cull_scale
	var scaled_margin := margin * cull_scale
	_apply_visibility_range_recursive(node, scaled_end, scaled_margin, gi_mode)


static func _apply_visibility_range_recursive(
	node: Node,
	scaled_end: float,
	scaled_margin: float,
	gi_mode: GeometryInstance3D.GIMode
) -> void:
	for child in node.get_children():
		_apply_visibility_range_recursive(child, scaled_end, scaled_margin, gi_mode)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.visibility_range_end = scaled_end
		mi.visibility_range_end_margin = scaled_margin
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.gi_mode = gi_mode


static func resolve_landmark_model(landmark_id: String, hub_id: String, world_xz: Vector2, target_height: float = 18.0) -> Node3D:
	if landmark_id.is_empty():
		return null
	var folder := "%s/landmarks/%s" % [AssetResolver.MODELS_ROOT, landmark_id]
	var models := AssetResolver.list_models(folder)
	if models.is_empty():
		return null
	var node := GLBModelLoader.load_glb(models[0])
	if node == null:
		return null
	node.name = "LandmarkGLB_%s" % landmark_id
	AssetResolver.normalize_bounds(node, target_height)
	var gy := TerrainBuilder.sample_terrain_height(world_xz.x, world_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	node.position = Vector3(world_xz.x, gy, world_xz.y)
	enable_shadows_and_collision(node)
	return node


static func _attach_box_collider(root: Node3D) -> void:
	var bounds := compute_combined_aabb(root)
	if bounds.size.length_squared() <= 0.0001:
		return
	var body := StaticBody3D.new()
	body.name = "GLBBoxCollider"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(bounds.size.x, 0.2),
		maxf(bounds.size.y, 0.2),
		maxf(bounds.size.z, 0.2)
	)
	cs.shape = box
	cs.position = bounds.get_center()
	body.add_child(cs)
	root.add_child(body)


static func _enable_shadows_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		_enable_shadows_recursive(child)


static func enable_shadows_and_collision(node: Node) -> void:
	_enable_shadows_recursive(node)
	if node is Node3D:
		_attach_box_collider(node as Node3D)


static func find_existing_world_glb(rel_candidates: Array[String]) -> String:
	for raw_rel in rel_candidates:
		var rel := raw_rel.strip_edges().trim_prefix("/")
		if rel.is_empty():
			continue
		var paths_to_try: Array[String] = [rel]
		var fname := rel.get_file()
		if not fname.is_empty():
			if not rel.begins_with("buildings/"):
				paths_to_try.append("buildings/" + fname)
			if not rel.begins_with("props_and_units/"):
				paths_to_try.append("props_and_units/" + fname)
			if not rel.begins_with("props/"):
				paths_to_try.append("props/" + fname)
		for rel_path in paths_to_try:
			var res_path := AssetResolver.MODELS_ROOT.path_join(rel_path)
			if ResourceLoader.exists(res_path):
				return res_path
			var global_path := ProjectSettings.globalize_path(res_path)
			if FileAccess.file_exists(global_path) or FileAccess.file_exists(res_path):
				return res_path
	return ""


static func compute_combined_aabb(root: Node3D) -> AABB:
	var has_bounds := false
	var combined := AABB()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var parent_xform: Transform3D = item[1]
		var cur_xform := parent_xform
		if cur != root and cur is Node3D:
			cur_xform = parent_xform * (cur as Node3D).transform
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var transformed := cur_xform * mi.mesh.get_aabb()
				if not has_bounds:
					combined = transformed
					has_bounds = true
				else:
					combined = combined.merge(transformed)
		for child in cur.get_children():
			stack.append([child, cur_xform])
	return combined


static func _configure_world_glb_meshes_recursive(
	node: Node,
	cast_shadows: bool,
	cull_distance: float,
	fade_margin: float,
	is_small_prop: bool
) -> void:
	var children := node.get_children()
	for child in children:
		_configure_world_glb_meshes_recursive(child, cast_shadows, cull_distance, fade_margin, is_small_prop)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var allow_shadow := cast_shadows and not (laptop_low_mode and is_small_prop)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if cull_distance > 0.0:
			var cull_scale := get_draw_distance_scale()
			mi.visibility_range_end = cull_distance * cull_scale
			mi.visibility_range_end_margin = fade_margin * cull_scale
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if is_small_prop else GeometryInstance3D.GI_MODE_STATIC


static func configure_world_glb_meshes(
	node: Node,
	cast_shadows: bool,
	add_trimesh: bool,
	cull_distance: float = 0.0,
	fade_margin: float = 15.0,
	is_small_prop: bool = false
) -> void:
	_configure_world_glb_meshes_recursive(node, cast_shadows, cull_distance, fade_margin, is_small_prop)
	if add_trimesh and node is Node3D:
		_attach_box_collider(node as Node3D)


static func try_spawn_world_glb(
	parent: Node3D,
	rel_candidates: Array[String],
	world_pos: Vector3,
	target_height: float,
	yaw_deg: float = 0.0,
	add_trimesh: bool = true,
	add_ladder_zone: bool = false,
	cull_distance: float = 0.0,
	fade_margin: float = 15.0,
	cast_shadows: bool = true,
	is_small_prop: bool = false
) -> Node3D:
	if parent == null or target_height <= 0.0 or rel_candidates.is_empty():
		return null
	var res_path := find_existing_world_glb(rel_candidates)
	if res_path.is_empty():
		return null
	var model := GLBModelLoader.load_glb(res_path)
	if model == null:
		return null

	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE

	var bounds := compute_combined_aabb(model)
	var raw_h := bounds.size.y
	if raw_h <= 0.001:
		raw_h = maxf(bounds.size.x, maxf(bounds.size.z, 0.01))
	var scale_factor := target_height / maxf(raw_h, 0.01)

	var sink_y := 0.0
	if not TerrainBuilder.active_geo.is_empty():
		var active_hub := str(TerrainBuilder.active_geo.get("hub_id", ""))
		var terrain_y := TerrainBuilder.sample_terrain_height(world_pos.x, world_pos.z, active_hub) - TerrainBuilder.active_anchor_y
		if absf(world_pos.y - terrain_y) < 1.2:
			var nrm := TerrainBuilder.sample_terrain_normal(world_pos.x, world_pos.z, active_hub, 1.0)
			if nrm.y < 0.995:
				sink_y = 0.15

	var holder := Node3D.new()
	var base_name := res_path.get_file().get_basename()
	holder.name = "WorldGLB_%s" % base_name
	holder.position = Vector3(world_pos.x, world_pos.y - sink_y, world_pos.z)
	holder.rotation_degrees.y = yaw_deg

	model.scale = Vector3.ONE * scale_factor
	model.position = Vector3(0.0, -bounds.position.y * scale_factor, 0.0)
	holder.add_child(model)

	var allow_shadow := cast_shadows and CombatJuice.is_high_quality() and not (laptop_low_mode and is_small_prop)
	configure_world_glb_meshes(model, allow_shadow, add_trimesh, cull_distance, fade_margin, is_small_prop)

	if add_ladder_zone:
		var min_x := bounds.position.x * scale_factor
		var max_x := (bounds.position.x + bounds.size.x) * scale_factor
		var max_z := (bounds.position.z + bounds.size.z) * scale_factor
		var ladder_bottom := 0.2
		var ladder_top := maxf(target_height - 0.5, ladder_bottom + 0.5)
		var ladder_h := ladder_top - ladder_bottom
		var zone_w := clampf((max_x - min_x) * 0.45, 1.4, 2.4)

		var ladder_area := Area3D.new()
		ladder_area.name = "GLBLadderZone"
		ladder_area.add_to_group("climbable_ladders")
		ladder_area.collision_layer = 0
		ladder_area.collision_mask = 1
		ladder_area.monitoring = true
		ladder_area.position = Vector3((min_x + max_x) * 0.5, ladder_bottom + ladder_h * 0.5, max_z + 0.45)

		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(zone_w, ladder_h, 1.25)
		cs.shape = box
		ladder_area.add_child(cs)
		holder.add_child(ladder_area)

	parent.add_child(holder)
	return holder


static func attach_landmark_console(root: Node3D, hub_id: String, world_xz: Vector2, landmark_id: String = "", mission_id: String = "") -> Area3D:
	var console_area := Area3D.new()
	console_area.name = "LandmarkConsole_%s" % (landmark_id if not landmark_id.is_empty() else hub_id)
	console_area.add_to_group("landmark_consoles")
	console_area.set_meta("hub_id", hub_id)
	if not landmark_id.is_empty():
		console_area.set_meta("landmark_id", landmark_id)
	if not mission_id.is_empty():
		console_area.set_meta("mission_id", mission_id)
	console_area.set_meta("prompt", "[E] Inspect Landmark & History")
	var gy := TerrainBuilder.sample_terrain_height(world_xz.x, world_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	console_area.position = Vector3(world_xz.x, gy, world_xz.y)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 4.2
	col.shape = shape
	col.position = Vector3(0.0, 1.2, 0.0)
	console_area.add_child(col)

	var pedestal := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.75, 1.25, 0.5)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.14, 0.18, 0.26)
	pmat.metallic = 0.65
	pmat.roughness = 0.35
	box.material = pmat
	pedestal.mesh = box
	pedestal.position = Vector3(0.0, 0.625, 0.0)
	console_area.add_child(pedestal)

	var screen := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.62, 0.38, 0.08)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.16, 0.92, 1.0)
	smat.emission_enabled = true
	smat.emission = Color(0.16, 0.92, 1.0)
	smat.emission_energy_multiplier = 3.0
	sbox.material = smat
	screen.mesh = sbox
	screen.position = Vector3(0.0, 1.38, 0.0)
	console_area.add_child(screen)

	if CombatJuice.is_high_quality():
		var glow := OmniLight3D.new()
		glow.light_color = Color(0.16, 0.92, 1.0)
		glow.light_energy = 1.6
		glow.omni_range = 6.5
		glow.shadow_enabled = false
		glow.position = Vector3(0.0, 1.6, 0.0)
		console_area.add_child(glow)

	root.add_child(console_area)
	return console_area


static func make_bark_mat(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.normal_enabled = true
	mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	mat.normal_scale = 0.75
	mat.roughness = 0.94
	mat.uv1_scale = Vector3(2.0, 4.0, 1.0)
	return mat


static func make_weathered_steel_mat(col: Color = Color(0.14, 0.16, 0.19), metallic: float = 0.72, roughness: float = 0.46) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if ResourceLoader.exists(TEX_METAL_SCRAP_WALL_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_METAL_SCRAP_WALL_PATH) as Texture2D
		mat.albedo_color = col.lightened(0.50)
	mat.metallic = metallic
	mat.roughness = roughness
	mat.normal_enabled = true
	mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	mat.normal_scale = 0.35
	mat.roughness_texture = TerrainBuilder.TERRAIN_ROUGH_TEX
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
	return mat


static func make_pbr_concrete_mat(col: Color = Color(0.26, 0.27, 0.29), roughness: float = 0.88) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if ResourceLoader.exists(TEX_SIDEWALK_CONCRETE_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_SIDEWALK_CONCRETE_PATH) as Texture2D
		mat.albedo_color = col.lightened(0.52)
	else:
		mat.albedo_color = col
		mat.albedo_texture = TerrainBuilder.TERRAIN_DIFF_TEX
	mat.normal_enabled = true
	mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	mat.normal_scale = 0.65
	mat.roughness_texture = TerrainBuilder.TERRAIN_ROUGH_TEX
	mat.roughness = roughness
	mat.metallic = 0.06
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	return mat


static func make_asphalt_mat(col: Color = Color(0.82, 0.84, 0.88)) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if ResourceLoader.exists(TEX_ASPHALT_ROAD_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_ASPHALT_ROAD_PATH) as Texture2D
	else:
		mat.albedo_texture = TerrainBuilder.TERRAIN_DIFF_TEX
		mat.albedo_color = Color(0.16, 0.17, 0.19)
	mat.normal_enabled = true
	mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	mat.normal_scale = 0.35
	mat.roughness = 0.88
	mat.metallic = 0.04
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	return mat


static func make_megacorp_glass_facade_mat(neon_col: Color, concrete_col: Color = Color(0.08, 0.10, 0.14), window_density: float = 10.0) -> Material:
	if not ResourceLoader.exists(TEX_MEGACORP_GLASS_FACADE_PATH):
		return make_urban_facade_mat(neon_col, concrete_col, window_density)
	var mat := StandardMaterial3D.new()
	var tex := ResourceLoader.load(TEX_MEGACORP_GLASS_FACADE_PATH) as Texture2D
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.88, 0.94, 1.0)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.09, 0.09, 0.09)
	mat.metallic = 0.62
	mat.roughness = 0.26
	mat.emission_enabled = true
	mat.emission = neon_col.lerp(Color.WHITE, 0.35)
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 0.52 if CombatJuice.is_high_quality() else 0.28
	return mat


static func make_urban_facade_mat(neon_col: Color, concrete_col: Color = Color(0.08, 0.10, 0.14), window_density: float = 10.0) -> ShaderMaterial:
	var fmat := ShaderMaterial.new()
	fmat.shader = URBAN_FACADE_SHADER
	fmat.set_shader_parameter("concrete_color", concrete_col)
	fmat.set_shader_parameter("grime_color", Color(0.04, 0.04, 0.06, 1.0))
	fmat.set_shader_parameter("window_color", Color(1.0, 0.72, 0.36, 1.0))
	fmat.set_shader_parameter("neon_color", neon_col)
	fmat.set_shader_parameter("window_density", window_density)
	fmat.set_shader_parameter("emissive_strength", 2.2)
	return fmat


static func add_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.85
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		mi.position = Vector3.ZERO
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		body.add_child(cs)
		parent.add_child(body)
	else:
		parent.add_child(mi)


static func add_mesh_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if CombatJuice.is_high_quality() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation_degrees = rot_deg
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		body.add_child(cs)
		parent.add_child(body)
	else:
		mi.position = pos
		mi.rotation_degrees = rot_deg
		parent.add_child(mi)
	return mi


static func add_solid_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO, metallic: float = 0.2, roughness: float = 0.72) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	bm.material = mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if CombatJuice.is_high_quality() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)
	return body


static func add_emissive_box(parent: Node3D, pos: Vector3, size: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)


static func add_emissive_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)


static func add_emissive_pillar(parent: Node3D, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 12.0, 1.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.8
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)


static func add_mountain_peak(parent: Node3D, pos: Vector3, radius: float, height: float, rock_col: Color, snow_col: Color) -> void:
	var rock := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.18
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 7
	var rmat := make_pbr_concrete_mat(rock_col, 0.94)
	cyl.material = rmat
	rock.mesh = cyl
	rock.position = pos
	parent.add_child(rock)
	rock.create_trimesh_collision()

	var cap := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.5
	scyl.bottom_radius = radius * 0.42
	scyl.height = height * 0.34
	scyl.radial_segments = 7
	var smat := StandardMaterial3D.new()
	smat.albedo_color = snow_col
	smat.roughness = 0.72
	scyl.material = smat
	cap.mesh = scyl
	cap.position = pos + Vector3(0.0, height * 0.38, 0.0)
	parent.add_child(cap)
	cap.create_trimesh_collision()


static func build_tactical_drop_pad() -> StaticBody3D:
	var pad := StaticBody3D.new()
	pad.name = "ArrivalPad"
	var top_y := TerrainBuilder.DROP_PAD_TOP_Y
	var base_y := TerrainBuilder.DROP_PAD_BASE_Y
	var skirt_h := top_y - base_y
	var skirt_cy := (top_y + base_y) * 0.5

	var deck_mat := make_asphalt_mat(Color(0.58, 0.62, 0.68))
	deck_mat.roughness = 0.82
	deck_mat.metallic = 0.14

	var deck_mesh := MeshInstance3D.new()
	deck_mesh.name = "OctagonalDeck"
	var deck_cyl := CylinderMesh.new()
	deck_cyl.radial_segments = 8
	deck_cyl.top_radius = 6.8
	deck_cyl.bottom_radius = 7.8
	deck_cyl.height = skirt_h
	deck_cyl.material = deck_mat
	deck_mesh.mesh = deck_cyl
	deck_mesh.position = Vector3(0.0, skirt_cy, 0.0)
	deck_mesh.rotation_degrees.y = 22.5
	pad.add_child(deck_mesh)

	var pcol := CollisionShape3D.new()
	var pshape := CylinderShape3D.new()
	pshape.radius = 7.2
	pshape.height = skirt_h
	pcol.shape = pshape
	pcol.position = Vector3(0.0, skirt_cy, 0.0)
	pad.add_child(pcol)

	var decal_mat := StandardMaterial3D.new()
	decal_mat.albedo_texture = create_drop_pad_texture()
	decal_mat.roughness = 0.80
	decal_mat.metallic = 0.15
	decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var decal_mesh := MeshInstance3D.new()
	decal_mesh.name = "DropPadMarkings"
	var decal_quad := PlaneMesh.new()
	decal_quad.size = Vector2(12.4, 12.4)
	decal_quad.material = decal_mat
	decal_mesh.mesh = decal_quad
	decal_mesh.position = Vector3(0.0, top_y + 0.008, 0.0)
	pad.add_child(decal_mesh)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.10, 0.12, 0.15)
	trim_mat.roughness = 0.82
	trim_mat.metallic = 0.2
	var trim := MeshInstance3D.new()
	trim.name = "PerimeterTrim"
	var trim_cyl := CylinderMesh.new()
	trim_cyl.radial_segments = 8
	trim_cyl.top_radius = 7.65
	trim_cyl.bottom_radius = 8.15
	trim_cyl.height = 0.16
	trim_cyl.material = trim_mat
	trim.mesh = trim_cyl
	trim.position = Vector3(0.0, 0.02, 0.0)
	trim.rotation_degrees.y = 22.5
	pad.add_child(trim)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.20, 0.86, 1.0, 0.85)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.20, 0.86, 1.0)
	ring_mat.emission_energy_multiplier = 1.25
	ring_mat.roughness = 0.65
	var ring := MeshInstance3D.new()
	ring.name = "InteractionRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 5.45
	torus.outer_radius = 5.58
	torus.material = ring_mat
	ring.mesh = torus
	ring.position = Vector3(0.0, top_y + 0.03, 0.0)
	pad.add_child(ring)

	var pylon_mat := StandardMaterial3D.new()
	pylon_mat.albedo_color = Color(0.20, 0.23, 0.27)
	pylon_mat.roughness = 0.78
	pylon_mat.metallic = 0.22
	var beacon_colors := [
		Color(0.20, 0.88, 1.0),
		Color(1.0, 0.68, 0.18),
		Color(0.20, 0.88, 1.0),
		Color(1.0, 0.68, 0.18),
	]
	var corners: Array[Vector3] = [
		Vector3(4.8, top_y, 4.8),
		Vector3(-4.8, top_y, 4.8),
		Vector3(-4.8, top_y, -4.8),
		Vector3(4.8, top_y, -4.8),
	]
	for i in range(4):
		var pylon := MeshInstance3D.new()
		pylon.name = "BeaconPylon_%d" % i
		var pm := BoxMesh.new()
		pm.size = Vector3(0.36, 0.95, 0.36)
		pm.material = pylon_mat
		pylon.mesh = pm
		pylon.position = corners[i] + Vector3(0.0, 0.42, 0.0)
		var out_dir: Vector3 = Vector3(corners[i].x, 0.0, corners[i].z).normalized()
		pylon.look_at_from_position(pylon.position, pylon.position + out_dir, Vector3.UP)
		pylon.rotate_object_local(Vector3.RIGHT, deg_to_rad(14.0))
		pad.add_child(pylon)

		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.28, 0.14, 0.28)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = beacon_colors[i]
		cmat.emission_enabled = true
		cmat.emission = beacon_colors[i]
		cmat.emission_energy_multiplier = 1.6
		cm.material = cmat
		cap.mesh = cm
		cap.position = Vector3(0.0, 0.50, 0.0)
		pylon.add_child(cap)

	var ramp := MeshInstance3D.new()
	ramp.name = "AccessRamp"
	var rbox := BoxMesh.new()
	rbox.size = Vector3(3.6, 0.22, 3.0)
	rbox.material = deck_mat
	ramp.mesh = rbox
	ramp.position = Vector3(0.0, top_y * 0.45, 7.3)
	ramp.rotation_degrees.x = 12.0
	pad.add_child(ramp)

	return pad


static func create_drop_pad_texture() -> ImageTexture:
	var size := 512
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var center := Vector2(size * 0.5, size * 0.5)
	var seam_col := Color(0.08, 0.09, 0.11, 0.72)
	var white_col := Color(0.88, 0.91, 0.94, 0.90)
	var amber_col := Color(0.96, 0.68, 0.16, 0.92)

	for y in range(size):
		for x in range(size):
			var p := Vector2(x, y) - center
			var d := p.length()
			if d < 215.0 and (absf(p.x) < 2.0 or absf(p.y) < 2.0 or absf(absf(p.x) - 108.0) < 1.5 or absf(absf(p.y) - 108.0) < 1.5):
				img.set_pixel(x, y, seam_col)
			if d >= 218.0 and d <= 242.0:
				var angle := atan2(p.y, p.x)
				var stripe := int(floor((angle + PI) / (TAU / 36.0))) % 2
				if stripe == 0:
					img.set_pixel(x, y, amber_col)
				else:
					img.set_pixel(x, y, Color(0.10, 0.11, 0.13, 0.92))
			elif d >= 140.0 and d <= 150.0:
				img.set_pixel(x, y, white_col)

	var draw_rect := func(rx: int, ry: int, rw: int, rh: int, col: Color) -> void:
		for yy in range(maxi(0, ry), mini(size, ry + rh)):
			for xx in range(maxi(0, rx), mini(size, rx + rw)):
				img.set_pixel(xx, yy, col)

	draw_rect.call(196, 176, 22, 160, white_col)
	draw_rect.call(294, 176, 22, 160, white_col)
	draw_rect.call(218, 245, 76, 22, amber_col)

	return ImageTexture.create_from_image(img)


## Builds deterministic looping road waypoint networks for ambient traffic and street encounters.
## Generates an outer scenic highway loop and an inner district avenue loop sampled cleanly
## above terrain and water height, avoiding the central drop pad and primary landmark footprint.
static func build_road_network(hub_id: String, geo: Dictionary, anchor_y: float = 0.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(hub_id + "_road_net_v1")

	var has_water := bool(geo.get("has_water", false))
	var water_y := anchor_y + float(geo.get("water_level", -0.5))
	var min_road_y := water_y + 0.45 if has_water else -9999.0

	var landmark_xz := Vector2(0.0, -48.0)
	var raw_lms: Variant = geo.get("landmarks", [])
	if raw_lms is Array and not (raw_lms as Array).is_empty():
		var first_lm: Variant = (raw_lms as Array)[0]
		if first_lm is Dictionary:
			var off: Variant = (first_lm as Dictionary).get("offset", [0.0, -48.0])
			if off is Array and (off as Array).size() >= 2:
				landmark_xz = Vector2(float(off[0]), float(off[1]))

	var outer_loop: Array[Vector3] = []
	var outer_count := 20
	var outer_rx := rng.randf_range(78.0, 96.0)
	var outer_rz := rng.randf_range(76.0, 94.0)
	var outer_phase := rng.randf_range(0.0, TAU)
	var outer_wobble := rng.randf_range(4.0, 10.0)
	var outer_center := Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-16.0, -6.0))
	for i in range(outer_count):
		var a := (TAU * float(i)) / float(outer_count)
		var radial_mod := 1.0 + sin(a * 2.0 + outer_phase) * (outer_wobble / maxf(outer_rx, 1.0))
		var px := clampf(outer_center.x + cos(a) * outer_rx * radial_mod, -185.0, 185.0)
		var pz := clampf(outer_center.y + sin(a) * outer_rz * radial_mod, -185.0, 185.0)
		var pt := Vector2(px, pz)
		if pt.distance_to(landmark_xz) < 18.0:
			var push_dir := (pt - landmark_xz).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2(0.0, -1.0)
			pt = landmark_xz + push_dir * 18.0
		var py := TerrainBuilder.sample_terrain_height(pt.x, pt.y, hub_id)
		if has_water:
			py = maxf(py, min_road_y)
		outer_loop.append(Vector3(pt.x, py, pt.y))

	var inner_loop: Array[Vector3] = []
	var inner_count := 16
	var inner_rx := rng.randf_range(36.0, 46.0)
	var inner_rz := rng.randf_range(34.0, 44.0)
	var inner_center := Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-10.0, -4.0))
	for i in range(inner_count):
		var a := (TAU * float(i)) / float(inner_count)
		var pt := Vector2(inner_center.x + cos(a) * inner_rx, inner_center.y + sin(a) * inner_rz)
		# Keep inner avenue loop clear of the Arrival Pad plateau.
		if pt.length() < 22.0:
			pt = pt.normalized() * 22.0 if pt.length_squared() > 0.01 else Vector2(22.0, 0.0)
		# Route cleanly past the primary landmark at (0, -48).
		if pt.distance_to(landmark_xz) < 15.0:
			var ldir := (pt - landmark_xz).normalized()
			if ldir.length_squared() < 0.01:
				ldir = Vector2(0.0, 1.0)
			pt = landmark_xz + ldir * 15.0
		var py := TerrainBuilder.sample_terrain_height(pt.x, pt.y, hub_id)
		if has_water:
			py = maxf(py, min_road_y)
		inner_loop.append(Vector3(pt.x, py, pt.y))

	var loops: Array[Array] = [outer_loop, inner_loop]
	var flat_waypoints: Array[Vector3] = []
	for wp in outer_loop:
		flat_waypoints.append(wp)
	return {
		"road_loops": loops,
		"road_waypoints": flat_waypoints,
	}
