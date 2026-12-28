extends RefCounted
class_name StateRoadAndPlazaBuilder

## Tactical arrival drop pad, GLB model resolution with trimesh collider caching,
## landmark consoles, shared PBR/urban materials, and primitive geometry helpers.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const CityWelcomeSignTriggerScript = preload("res://core/world/city_welcome_sign_trigger.gd")
const URBAN_FACADE_SHADER: Shader = preload("res://core/visuals/urban_facade.gdshader")

const TEX_ASPHALT_ROAD_PATH: String = "res://packs/base_campaign/assets/textures/tex_asphalt_road.jpg"
const TEX_SIDEWALK_CONCRETE_PATH: String = "res://packs/base_campaign/assets/textures/tex_sidewalk_concrete.jpg"
const TEX_METAL_SCRAP_WALL_PATH: String = "res://packs/base_campaign/assets/textures/tex_metal_scrap_wall.jpg"
const TEX_MEGACORP_GLASS_FACADE_PATH: String = "res://packs/base_campaign/assets/textures/tex_megacorp_glass_facade.jpg"

const CULL_DISTANCE_SMALL: float = 110.0
const CULL_DISTANCE_MEDIUM: float = 185.0
const CULL_DISTANCE_LARGE: float = 340.0
const LAPTOP_LOW_CULL_SCALE: float = 0.6

const HIGHWAY_WIDTH: float = 9.5
const HIGHWAY_SHOULDER_WIDTH: float = 1.15
const HIGHWAY_CURB_HEIGHT: float = 0.14
const HIGHWAY_Y_OFFSET: float = 0.08
const HIGHWAY_LOOP_LAYER_STEP: float = 0.025
const HIGHWAY_SKIRT_DEPTH: float = 0.55
const HIGHWAY_UV_REPEAT_METERS: float = 14.0
const GUARDRAIL_SLOPE_THRESHOLD: float = 0.85
const SIGN_POLE_EMBED_DEPTH: float = 1.8
const ROAD_CLEARANCE_BUILDING: float = 16.0
const ROAD_CLEARANCE_SKYSCRAPER: float = 22.0
const ROAD_CLEARANCE_PROP: float = 9.0
const ROAD_CLEARANCE_GRASS: float = 6.5

static var laptop_low_mode: bool = false
static var _draw_distance_scale_override: float = -1.0
static var _highway_asphalt_tex: ImageTexture = null
static var _highway_skirt_mat: StandardMaterial3D = null
static var _highway_curb_mat: StandardMaterial3D = null
static var _guardrail_mat: StandardMaterial3D = null
static var _footing_concrete_mat: StandardMaterial3D = null
static var _active_road_segs_a: PackedVector2Array = PackedVector2Array()
static var _active_road_segs_b: PackedVector2Array = PackedVector2Array()
static var _active_road_bounds: Rect2 = Rect2()
static var _active_road_center: Vector2 = Vector2.ZERO
static var _has_active_roads: bool = false


static func clear_active_road_loops() -> void:
	_active_road_segs_a = PackedVector2Array()
	_active_road_segs_b = PackedVector2Array()
	_active_road_bounds = Rect2()
	_active_road_center = Vector2.ZERO
	_has_active_roads = false


static func set_active_road_loops(loops: Array) -> void:
	clear_active_road_loops()
	var segs_a := PackedVector2Array()
	var segs_b := PackedVector2Array()
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var sum_xz := Vector2.ZERO
	var pt_count := 0
	for loop_raw in loops:
		if not (loop_raw is Array):
			continue
		var pts := loop_raw as Array
		var n := pts.size()
		if n < 2:
			continue
		for i in range(n):
			var va: Variant = pts[i]
			var vb: Variant = pts[(i + 1) % n]
			var pa := Vector2.ZERO
			var pb := Vector2.ZERO
			if va is Vector3:
				pa = Vector2((va as Vector3).x, (va as Vector3).z)
			elif va is Vector2:
				pa = va as Vector2
			else:
				continue
			if vb is Vector3:
				pb = Vector2((vb as Vector3).x, (vb as Vector3).z)
			elif vb is Vector2:
				pb = vb as Vector2
			else:
				continue
			segs_a.append(pa)
			segs_b.append(pb)
			min_x = minf(min_x, minf(pa.x, pb.x))
			max_x = maxf(max_x, maxf(pa.x, pb.x))
			min_z = minf(min_z, minf(pa.y, pb.y))
			max_z = maxf(max_z, maxf(pa.y, pb.y))
			sum_xz += pa
			pt_count += 1
	if not segs_a.is_empty():
		_active_road_segs_a = segs_a
		_active_road_segs_b = segs_b
		_active_road_bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
		_active_road_center = sum_xz / float(maxi(pt_count, 1))
		_has_active_roads = true


## Returns the exact shortest XZ distance from xz to any active highway segment (INF if none).
static func min_distance_to_roads(xz: Vector2) -> float:
	if not _has_active_roads:
		return INF
	var best_dsq := INF
	var count := _active_road_segs_a.size()
	for i in range(count):
		var a := _active_road_segs_a[i]
		var b := _active_road_segs_b[i]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.000001 else clampf((xz - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		var dsq := xz.distance_squared_to(closest)
		if dsq < best_dsq:
			best_dsq = dsq
	return sqrt(best_dsq)


## If xz is closer than min_clearance to any active road segment, nudges it cleanly outward
## along the segment normal until it clears all road segments by min_clearance (up to 4 iterations).
static func push_clear_of_roads(xz: Vector2, min_clearance: float) -> Vector2:
	if not _has_active_roads or min_clearance <= 0.0:
		return xz
	var pos := xz
	var count := _active_road_segs_a.size()
	for _iter in range(4):
		var best_dsq := INF
		var best_closest := pos
		var best_dir := Vector2.ZERO
		for i in range(count):
			var a := _active_road_segs_a[i]
			var b := _active_road_segs_b[i]
			var ab := b - a
			var len_sq := ab.length_squared()
			var t := 0.0 if len_sq < 0.000001 else clampf((pos - a).dot(ab) / len_sq, 0.0, 1.0)
			var closest := a + ab * t
			var dsq := pos.distance_squared_to(closest)
			if dsq < best_dsq:
				best_dsq = dsq
				best_closest = closest
				var diff := pos - closest
				if diff.length_squared() > 0.0001:
					best_dir = diff.normalized()
				else:
					# Right on the centerline: push outward away from loop center
					var out := pos - _active_road_center
					if out.length_squared() > 0.0001:
						best_dir = out.normalized()
					elif len_sq > 0.0001:
						best_dir = Vector2(-ab.y, ab.x).normalized()
					else:
						best_dir = Vector2(1.0, 0.0)
		var dist := sqrt(best_dsq)
		if dist >= min_clearance:
			break
		pos = best_closest + best_dir * (min_clearance + 0.35)
	return pos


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


static func try_spawn_building_glb(
	parent: Node3D,
	preferred_paths: Array[String],
	category: String,
	world_pos: Vector3,
	target_height: float,
	yaw_deg: float = 0.0,
	rng: RandomNumberGenerator = null,
	add_collider: bool = true,
	add_ladder_zone: bool = false,
	cull_distance: float = 0.0,
	fade_margin: float = 15.0,
	cast_shadows: bool = true,
	add_foundation_skirt: bool = true
) -> Node3D:
	if parent == null or target_height <= 0.0:
		return null
	var res_path := find_existing_world_glb(preferred_paths) if not preferred_paths.is_empty() else ""
	if res_path.is_empty():
		var seed_key := "%s:%.1f:%.1f" % [category, world_pos.x, world_pos.z]
		res_path = GLBModelLoader.pick_building_glb(category, rng, seed_key)
	if res_path.is_empty():
		var pool := GLBModelLoader.get_building_glb_pool()
		var all_paths: Array = pool.get("all", [])
		if not all_paths.is_empty():
			res_path = str(all_paths[0])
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

	var ground_y := world_pos.y
	var final_xz := Vector2(world_pos.x, world_pos.z)
	var half_fp := maxf(bounds.size.x, bounds.size.z) * scale_factor * 0.5
	var req_clear := maxf(
		HIGHWAY_WIDTH * 0.5 + half_fp + 4.0,
		ROAD_CLEARANCE_SKYSCRAPER if category == "skyscraper" else ROAD_CLEARANCE_BUILDING
	)
	if _has_active_roads and add_foundation_skirt:
		var nudged_xz := push_clear_of_roads(final_xz, req_clear)
		if nudged_xz != final_xz:
			final_xz = nudged_xz
			if not TerrainBuilder.active_geo.is_empty():
				var ah := str(TerrainBuilder.active_geo.get("hub_id", ""))
				ground_y = TerrainBuilder.sample_terrain_height(final_xz.x, final_xz.y, ah) - TerrainBuilder.active_anchor_y

	var on_slope := false
	if not TerrainBuilder.active_geo.is_empty():
		var active_hub := str(TerrainBuilder.active_geo.get("hub_id", ""))
		var terrain_y := TerrainBuilder.sample_terrain_height(final_xz.x, final_xz.y, active_hub) - TerrainBuilder.active_anchor_y
		if absf(ground_y - terrain_y) < 2.2:
			ground_y = terrain_y
			var nrm := TerrainBuilder.sample_terrain_normal(final_xz.x, final_xz.y, active_hub, 1.5)
			on_slope = nrm.y < 0.992

	var holder := Node3D.new()
	var base_name := res_path.get_file().get_basename()
	holder.name = "BuildingGLB_%s" % base_name
	holder.position = Vector3(final_xz.x, ground_y - (0.18 if on_slope else 0.0), final_xz.y)
	holder.rotation_degrees.y = yaw_deg
	holder.set_meta("is_building_glb", true)
	holder.set_meta("building_glb_path", res_path)
	holder.set_meta("building_category", category)

	model.scale = Vector3.ONE * scale_factor
	model.position = Vector3(
		-((bounds.position.x + bounds.size.x * 0.5) * scale_factor),
		-bounds.position.y * scale_factor,
		-((bounds.position.z + bounds.size.z * 0.5) * scale_factor)
	)
	holder.add_child(model)

	var allow_shadow := cast_shadows and CombatJuice.is_high_quality() and not (laptop_low_mode and target_height < 9.0)
	configure_world_glb_meshes(model, allow_shadow, add_collider, cull_distance, fade_margin, target_height < 8.0)

	# Subtle concrete foundation skirt tucked underneath sloped buildings so corners never float
	if add_foundation_skirt and (on_slope or target_height >= 6.0):
		var foot_w := maxf(bounds.size.x * scale_factor * 0.96, 2.2)
		var foot_d := maxf(bounds.size.z * scale_factor * 0.96, 2.2)
		var skirt_h := 2.8 if on_slope else 1.6
		var skirt := MeshInstance3D.new()
		skirt.name = "FoundationSkirt"
		var sm := BoxMesh.new()
		sm.size = Vector3(foot_w, skirt_h, foot_d)
		sm.material = _get_footing_concrete_material()
		skirt.mesh = sm
		skirt.position = Vector3(0.0, -skirt_h * 0.5 + 0.16, 0.0)
		skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(skirt)

	if add_ladder_zone:
		var scaled_w := maxf(bounds.size.x * scale_factor, 2.0)
		var scaled_d := maxf(bounds.size.z * scale_factor, 2.0)
		var ladder_bottom := 0.2
		var ladder_top := maxf(target_height - 0.5, ladder_bottom + 0.5)
		var ladder_h := ladder_top - ladder_bottom
		var ladder_area := Area3D.new()
		ladder_area.name = "GLBLadderZone"
		ladder_area.add_to_group("climbable_ladders")
		ladder_area.collision_layer = 0
		ladder_area.collision_mask = 1
		ladder_area.monitoring = true
		ladder_area.position = Vector3(0.0, ladder_bottom + ladder_h * 0.5, scaled_d * 0.5 + 0.45)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(clampf(scaled_w * 0.45, 1.4, 2.4), ladder_h, 1.25)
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


static func _get_highway_asphalt_texture() -> ImageTexture:
	if _highway_asphalt_tex != null:
		return _highway_asphalt_tex
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var shoulder_col := Color(0.11, 0.11, 0.12)
	var asphalt_col := Color(0.145, 0.15, 0.165)
	var wear_col := Color(0.118, 0.122, 0.135)
	var white_col := Color(0.92, 0.93, 0.90)
	var yellow_col := Color(0.96, 0.76, 0.16)

	for y in range(size):
		var v := float(y) / float(size)
		var is_dash := fmod(v * 2.0, 1.0) < 0.52
		for x in range(size):
			var u := float(x) / float(size)
			# Deterministic aggregate grain without runtime RNG overhead
			var h := sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453
			var grain := (h - floorf(h) - 0.5) * 0.035
			var c := asphalt_col
			if u < 0.042 or u > 0.958:
				c = shoulder_col
			elif (u > 0.20 and u < 0.34) or (u > 0.66 and u < 0.80):
				c = wear_col
			if (u >= 0.056 and u <= 0.088) or (u >= 0.912 and u <= 0.944):
				c = white_col
			elif is_dash and u >= 0.478 and u <= 0.522:
				c = yellow_col
			else:
				c = Color(clampf(c.r + grain, 0.0, 1.0), clampf(c.g + grain, 0.0, 1.0), clampf(c.b + grain, 0.0, 1.0), 1.0)
			img.set_pixel(x, y, c)

	img.generate_mipmaps()
	_highway_asphalt_tex = ImageTexture.create_from_image(img)
	return _highway_asphalt_tex


static func _make_highway_ribbon_material(loop_idx: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _get_highway_asphalt_texture()
	mat.roughness = 0.88
	mat.metallic = 0.04
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.render_priority = 1 + loop_idx
	return mat


static func _get_highway_skirt_material() -> StandardMaterial3D:
	if _highway_skirt_mat != null:
		return _highway_skirt_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.11, 0.12)
	mat.roughness = 0.95
	mat.metallic = 0.02
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_highway_skirt_mat = mat
	return mat


static func _get_highway_curb_material() -> StandardMaterial3D:
	if _highway_curb_mat != null:
		return _highway_curb_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.47, 0.45)
	mat.roughness = 0.90
	mat.metallic = 0.04
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_highway_curb_mat = mat
	return mat


static func _get_guardrail_material() -> StandardMaterial3D:
	if _guardrail_mat != null:
		return _guardrail_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.65, 0.68)
	mat.metallic = 0.72
	mat.roughness = 0.44
	_guardrail_mat = mat
	return mat


static func _get_footing_concrete_material() -> StandardMaterial3D:
	if _footing_concrete_mat != null:
		return _footing_concrete_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.50, 0.50, 0.48)
	mat.roughness = 0.92
	mat.metallic = 0.04
	_footing_concrete_mat = mat
	return mat


static func _local_ground_y(x: float, z: float, hub_id: String) -> float:
	# StateSetPiece root is already positioned at TerrainBuilder.active_anchor_y,
	# while sample_terrain_height returns active_anchor_y + local_h.
	return TerrainBuilder.sample_terrain_height(x, z, hub_id) - TerrainBuilder.active_anchor_y


static func _build_highway_ribbon_mesh(
	loop_pts: Array[Vector3],
	hub_id: String,
	y_offset: float,
	mat: StandardMaterial3D,
	ribbon_name: String
) -> Node3D:
	var holder := Node3D.new()
	holder.name = ribbon_name
	var n := loop_pts.size()
	if n < 3:
		return holder

	var half_w := HIGHWAY_WIDTH * 0.5
	var shoulder_outer := half_w + HIGHWAY_SHOULDER_WIDTH
	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var left_curb_pts: Array[Vector3] = []
	var right_curb_pts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var tangents: Array[Vector3] = []
	var arc_dists := PackedFloat32Array()
	arc_dists.resize(n + 1)
	arc_dists[0] = 0.0
	var local_anchor := TerrainBuilder.active_anchor_y

	for i in range(n):
		var prev := loop_pts[(i - 1 + n) % n]
		var curr := loop_pts[i]
		var next := loop_pts[(i + 1) % n]
		var d_prev := Vector3(curr.x - prev.x, 0.0, curr.z - prev.z)
		var d_next := Vector3(next.x - curr.x, 0.0, next.z - curr.z)
		var len_prev := d_prev.length()
		var len_next := d_next.length()
		var f_prev := (d_prev / len_prev) if len_prev > 0.001 else Vector3(0.0, 0.0, -1.0)
		var f_next := (d_next / len_next) if len_next > 0.001 else f_prev
		var tangent := (f_prev + f_next)
		if tangent.length_squared() < 0.0001:
			tangent = f_next
		tangent = tangent.normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var local_y := curr.y - local_anchor + y_offset
		var center := Vector3(curr.x, local_y, curr.z)
		left_pts.append(center - right * half_w)
		right_pts.append(center + right * half_w)
		left_curb_pts.append(center - right * shoulder_outer + Vector3(0.0, HIGHWAY_CURB_HEIGHT * 0.35, 0.0))
		right_curb_pts.append(center + right * shoulder_outer + Vector3(0.0, HIGHWAY_CURB_HEIGHT * 0.35, 0.0))
		rights.append(right)
		tangents.append(tangent)
		arc_dists[i + 1] = arc_dists[i] + len_next

	# Deck mesh (top asphalt surface with upward-facing CW winding)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(n):
		var ni := (i + 1) % n
		var la := left_pts[i]
		var ra := right_pts[i]
		var lb := left_pts[ni]
		var rb := right_pts[ni]
		var v0 := arc_dists[i] / HIGHWAY_UV_REPEAT_METERS
		var v1 := arc_dists[i + 1] / HIGHWAY_UV_REPEAT_METERS

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(la)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(lb)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(rb)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(la)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(rb)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(ra)

	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "AsphaltDeck"
	deck_mi.mesh = st.commit()
	deck_mi.material_override = mat
	deck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(deck_mi)

	# Paved concrete shoulders / low curbs flanking both edges of the asphalt
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(n):
		var ni := (i + 1) % n
		# Left shoulder strip
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_curb_pts[i])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_curb_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_curb_pts[i])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(left_pts[i])
		# Right shoulder strip
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_pts[i])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_curb_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_pts[i])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_curb_pts[ni])
		st_curb.set_normal(Vector3.UP)
		st_curb.add_vertex(right_curb_pts[i])
	var curb_mi := MeshInstance3D.new()
	curb_mi.name = "HighwayShoulders"
	curb_mi.mesh = st_curb.commit()
	curb_mi.material_override = _get_highway_curb_material()
	curb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(curb_mi)

	# Side embankment skirts tucked into the graded roadbed so outer edges never show gaps
	var st_skirt := SurfaceTool.new()
	st_skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(n):
		var ni := (i + 1) % n
		var la := left_curb_pts[i]
		var lb := left_curb_pts[ni]
		var la_b := la + Vector3(0.0, -HIGHWAY_SKIRT_DEPTH, 0.0)
		var lb_b := lb + Vector3(0.0, -HIGHWAY_SKIRT_DEPTH, 0.0)
		st_skirt.add_vertex(la)
		st_skirt.add_vertex(la_b)
		st_skirt.add_vertex(lb_b)
		st_skirt.add_vertex(la)
		st_skirt.add_vertex(lb_b)
		st_skirt.add_vertex(lb)

		var ra := right_curb_pts[i]
		var rb := right_curb_pts[ni]
		var ra_b := ra + Vector3(0.0, -HIGHWAY_SKIRT_DEPTH, 0.0)
		var rb_b := rb + Vector3(0.0, -HIGHWAY_SKIRT_DEPTH, 0.0)
		st_skirt.add_vertex(ra)
		st_skirt.add_vertex(rb_b)
		st_skirt.add_vertex(ra_b)
		st_skirt.add_vertex(ra)
		st_skirt.add_vertex(rb)
		st_skirt.add_vertex(rb_b)

	st_skirt.generate_normals()
	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "RoadbedSkirts"
	skirt_mi.mesh = st_skirt.commit()
	skirt_mi.material_override = _get_highway_skirt_material()
	skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(skirt_mi)

	# Subtle roadside steel guardrails wherever embankments drop steeply beyond the shoulder
	var st_rail := SurfaceTool.new()
	st_rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail_tris := 0
	var rail_h := 0.72
	var rail_band := 0.24
	var rail_off := shoulder_outer - 0.12
	var rail_mat := _get_guardrail_material()
	for side_sign in [-1.0, 1.0]:
		var sgn := float(side_sign)
		for i in range(n):
			var ni := (i + 1) % n
			var ca := loop_pts[i]
			var cb := loop_pts[ni]
			var edge_a := Vector3(ca.x, 0.0, ca.z) + rights[i] * (sgn * rail_off)
			var probe_a := Vector3(ca.x, 0.0, ca.z) + rights[i] * (sgn * (shoulder_outer + 3.2))
			var drop_a := (ca.y - local_anchor) - _local_ground_y(probe_a.x, probe_a.z, hub_id)
			var edge_b := Vector3(cb.x, 0.0, cb.z) + rights[ni] * (sgn * rail_off)
			var probe_b := Vector3(cb.x, 0.0, cb.z) + rights[ni] * (sgn * (shoulder_outer + 3.2))
			var drop_b := (cb.y - local_anchor) - _local_ground_y(probe_b.x, probe_b.z, hub_id)
			if drop_a < GUARDRAIL_SLOPE_THRESHOLD and drop_b < GUARDRAIL_SLOPE_THRESHOLD:
				continue
			var ya := (ca.y - local_anchor + y_offset + HIGHWAY_CURB_HEIGHT * 0.35)
			var yb := (cb.y - local_anchor + y_offset + HIGHWAY_CURB_HEIGHT * 0.35)
			var p0 := Vector3(edge_a.x, ya + rail_h, edge_a.z)
			var p1 := Vector3(edge_b.x, yb + rail_h, edge_b.z)
			var p2 := p1 + Vector3(0.0, -rail_band, 0.0)
			var p3 := p0 + Vector3(0.0, -rail_band, 0.0)
			st_rail.add_vertex(p0)
			st_rail.add_vertex(p1)
			st_rail.add_vertex(p2)
			st_rail.add_vertex(p0)
			st_rail.add_vertex(p2)
			st_rail.add_vertex(p3)
			# Small vertical guardrail support post anchored deeply into the shoulder
			var pw := 0.08
			var post_base := Vector3(edge_a.x, ya - 0.9, edge_a.z)
			var post_top := Vector3(edge_a.x, ya + rail_h + 0.05, edge_a.z)
			var rvec := rights[i] * pw
			st_rail.add_vertex(post_base - rvec)
			st_rail.add_vertex(post_base + rvec)
			st_rail.add_vertex(post_top + rvec)
			st_rail.add_vertex(post_base - rvec)
			st_rail.add_vertex(post_top + rvec)
			st_rail.add_vertex(post_top - rvec)
			rail_tris += 4
	if rail_tris > 0:
		st_rail.generate_normals()
		var rail_mi := MeshInstance3D.new()
		rail_mi.name = "Guardrails"
		rail_mi.mesh = st_rail.commit()
		rail_mi.material_override = rail_mat
		rail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(rail_mi)

	return holder


static func _find_closest_loop_index(loop_pts: Array[Vector3], target_xz: Vector2) -> int:
	var best_idx := 0
	var best_dsq := INF
	for i in range(loop_pts.size()):
		var p := loop_pts[i]
		var dx := p.x - target_xz.x
		var dz := p.z - target_xz.y
		var dsq := dx * dx + dz * dz
		if dsq < best_dsq:
			best_dsq = dsq
			best_idx = i
	return best_idx


static func _build_highway_route_signs(
	parent: Node3D,
	hub_id: String,
	default_route_id: String,
	legs: Array,
	loop_pts: Array[Vector3],
	cities: Array
) -> void:
	var n := loop_pts.size()
	if n < 6:
		return

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.56, 0.59, 0.62)
	pole_mat.metallic = 0.72
	pole_mat.roughness = 0.42
	var footing_mat := _get_footing_concrete_material()

	# Build one grounded sign per leg centered cleanly between consecutive cities
	var sign_specs: Array[Dictionary] = []
	if not legs.is_empty() and cities.size() >= 3:
		var city_idx_by_name: Dictionary = {}
		for c_raw in cities:
			if c_raw is Dictionary:
				var cd := c_raw as Dictionary
				var off: Variant = cd.get("offset", [])
				if off is Array and (off as Array).size() >= 2:
					city_idx_by_name[str(cd.get("name", ""))] = _find_closest_loop_index(loop_pts, Vector2(float(off[0]), float(off[1])))
		for leg_raw in legs:
			if not (leg_raw is Dictionary):
				continue
			var leg := leg_raw as Dictionary
			var from_name := str(leg.get("from_city", ""))
			var to_name := str(leg.get("to_city", ""))
			var rid := str(leg.get("route_id", default_route_id))
			if city_idx_by_name.has(from_name) and city_idx_by_name.has(to_name):
				var i0 := int(city_idx_by_name[from_name])
				var i1 := int(city_idx_by_name[to_name])
				var span := (i1 - i0 + n) % n
				var mid := (i0 + span / 2) % n
				sign_specs.append({"idx": mid, "route_id": rid})
	if sign_specs.is_empty():
		var sign_count := 4 if n >= 20 else 3
		for s in range(sign_count):
			sign_specs.append({"idx": (s * n) / sign_count, "route_id": default_route_id})

	for s in range(sign_specs.size()):
		var spec := sign_specs[s]
		var idx := int(spec["idx"])
		var rid := str(spec["route_id"])
		if rid.is_empty():
			continue
		var is_interstate := rid.begins_with("I-")
		var curr := loop_pts[idx]
		var next := loop_pts[(idx + 1) % n]
		var tangent := Vector3(next.x - curr.x, 0.0, next.z - curr.z)
		if tangent.length_squared() < 0.001:
			continue
		tangent = tangent.normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		# Compute exact final (x, z) after sideways shoulder offset BEFORE sampling ground height!
		var offset_dist := HIGHWAY_WIDTH * 0.5 + HIGHWAY_SHOULDER_WIDTH + 1.25
		var sign_x := curr.x + right.x * offset_dist
		var sign_z := curr.z + right.z * offset_dist
		var sign_ground_y := _local_ground_y(sign_x, sign_z, hub_id)
		var sign_pos := Vector3(sign_x, sign_ground_y, sign_z)

		var shield_mat := StandardMaterial3D.new()
		shield_mat.albedo_color = Color(0.06, 0.24, 0.58) if is_interstate else Color(0.94, 0.94, 0.92)
		shield_mat.roughness = 0.48
		shield_mat.metallic = 0.12

		var header_mat := StandardMaterial3D.new()
		header_mat.albedo_color = Color(0.76, 0.12, 0.14) if is_interstate else Color(0.14, 0.15, 0.17)
		header_mat.roughness = 0.46

		var border_mat := StandardMaterial3D.new()
		border_mat.albedo_color = Color(0.96, 0.96, 0.96) if is_interstate else Color(0.12, 0.12, 0.14)
		border_mat.roughness = 0.5

		var text_col := Color(1.0, 1.0, 1.0) if is_interstate else Color(0.08, 0.08, 0.10)

		var sign_root := Node3D.new()
		sign_root.name = "RouteSign_%s_%d" % [rid.replace("-", "_"), s]
		sign_root.position = sign_pos
		# Face oncoming traffic (-tangent)
		sign_root.look_at_from_position(sign_pos, sign_pos - tangent, Vector3.UP)

		# Concrete footing embedded cleanly into the slope
		var footing := MeshInstance3D.new()
		footing.name = "ConcreteFooting"
		var foot_mesh := CylinderMesh.new()
		foot_mesh.top_radius = 0.30
		foot_mesh.bottom_radius = 0.42
		foot_mesh.height = 1.05
		foot_mesh.radial_segments = 8
		foot_mesh.material = footing_mat
		footing.mesh = foot_mesh
		footing.position = Vector3(0.0, -0.30, 0.0)
		footing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(footing)

		# Support pole extending 1.8m BELOW sampled terrain height
		var pole_top := 3.65
		var pole_bottom := -SIGN_POLE_EMBED_DEPTH
		var pole_h := pole_top - pole_bottom
		var pole := MeshInstance3D.new()
		pole.name = "SupportPole"
		var pmesh := CylinderMesh.new()
		pmesh.top_radius = 0.075
		pmesh.bottom_radius = 0.095
		pmesh.height = pole_h
		pmesh.radial_segments = 6
		pmesh.material = pole_mat
		pole.mesh = pmesh
		pole.position = Vector3(0.0, (pole_top + pole_bottom) * 0.5, 0.0)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(pole)

		var backing := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(1.92, 1.72, 0.10)
		bmesh.material = border_mat
		backing.mesh = bmesh
		backing.position = Vector3(0.0, 3.25, 0.0)
		backing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(backing)

		var plate := MeshInstance3D.new()
		var fmesh := BoxMesh.new()
		fmesh.size = Vector3(1.74, 1.54, 0.13)
		fmesh.material = shield_mat
		plate.mesh = fmesh
		plate.position = Vector3(0.0, 3.25, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(plate)

		var crown := MeshInstance3D.new()
		var cmesh := BoxMesh.new()
		cmesh.size = Vector3(1.74, 0.36, 0.145)
		cmesh.material = header_mat
		crown.mesh = cmesh
		crown.position = Vector3(0.0, 3.84, 0.0)
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(crown)

		for side in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = rid
			lbl.font_size = 44
			lbl.pixel_size = 0.011
			lbl.modulate = text_col
			lbl.outline_size = 4
			lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.65) if is_interstate else Color(1.0, 1.0, 1.0, 0.45)
			lbl.no_depth_test = false
			lbl.position = Vector3(0.0, 3.16, 0.08 * side)
			lbl.rotation_degrees.y = 0.0 if side > 0.0 else 180.0
			sign_root.add_child(lbl)

		parent.add_child(sign_root)


static func _build_city_building_cluster(
	parent: Node3D,
	hub_id: String,
	city_name: String,
	anchor_xz: Vector2,
	outward_dir: Vector3,
	tangent_dir: Vector3,
	seed_idx: int
) -> void:
	var cluster := Node3D.new()
	cluster.name = "CityCluster_%s" % city_name.to_lower().replace(" ", "_").replace("'", "")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s_%s_%d" % [hub_id, city_name, seed_idx])

	var bcount := 3 if (seed_idx % 2 == 0) else 2
	var forward_offsets: Array[float] = [-10.0, 4.0, 18.0]
	var lateral_offsets: Array[float] = [15.5, 20.0, 16.5]
	var category_sets: Array[Array] = [
		["commercial", "skyscraper", "industrial"],
		["civic", "commercial", "residential"],
		["industrial", "commercial", "bunker"],
		["residential", "commercial", "tower"],
	]
	var cats: Array = category_sets[seed_idx % category_sets.size()]
	for b in range(bcount):
		var fwd_off := forward_offsets[b] + rng.randf_range(-1.8, 1.8)
		var lat_off := lateral_offsets[b] + rng.randf_range(0.0, 3.8)
		var cat := str(cats[b % cats.size()])
		var min_clear := ROAD_CLEARANCE_SKYSCRAPER if cat == "skyscraper" else ROAD_CLEARANCE_BUILDING
		var raw_xz := Vector2(
			anchor_xz.x + tangent_dir.x * fwd_off + outward_dir.x * lat_off,
			anchor_xz.y + tangent_dir.z * fwd_off + outward_dir.z * lat_off
		)
		var clear_xz := push_clear_of_roads(raw_xz, min_clear)
		var bx := clear_xz.x
		var bz := clear_xz.y
		var by := _local_ground_y(bx, bz, hub_id)
		var target_h := 16.0 if cat == "skyscraper" else (12.0 if cat == "tower" else rng.randf_range(6.8, 10.5))
		var face_yaw := rad_to_deg(atan2(-outward_dir.x, -outward_dir.z)) + rng.randf_range(-18.0, 18.0)

		var spawned := try_spawn_building_glb(
			cluster,
			[],
			cat,
			Vector3(bx, by, bz),
			target_h,
			face_yaw,
			rng,
			true,
			false,
			CULL_DISTANCE_LARGE,
			25.0,
			true,
			true
		)
		if spawned != null:
			spawned.name = "CityBuildingGLB_%d_%s" % [b, cat]

	parent.add_child(cluster)


static func _build_city_welcome_markers(
	parent: Node3D,
	hub_id: String,
	geo: Dictionary,
	loop_pts: Array[Vector3]
) -> void:
	var raw_cities: Variant = geo.get("cities", [])
	if not (raw_cities is Array) or (raw_cities as Array).is_empty():
		return
	var state_code := str(geo.get("state_code", "")).to_upper()
	var hub_info := USWorldMap.get_hub(hub_id)
	var state_name := str(hub_info.get("state", state_code))
	if state_name.is_empty():
		state_name = state_code

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.32, 0.35, 0.38)
	post_mat.metallic = 0.55
	post_mat.roughness = 0.58

	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.06, 0.36, 0.21)
	board_mat.roughness = 0.52
	board_mat.metallic = 0.08
	board_mat.emission_enabled = true
	board_mat.emission = Color(0.02, 0.14, 0.08)
	board_mat.emission_energy_multiplier = 0.45

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.92, 0.94, 0.92)
	frame_mat.roughness = 0.48

	var footing_mat := _get_footing_concrete_material()
	var n := loop_pts.size()

	for i in range((raw_cities as Array).size()):
		var entry: Variant = (raw_cities as Array)[i]
		if not (entry is Dictionary):
			continue
		var city := entry as Dictionary
		var cname := str(city.get("name", "")).strip_edges()
		var off: Variant = city.get("offset", [])
		if cname.is_empty() or not (off is Array) or (off as Array).size() < 2:
			continue
		var cx := float(off[0])
		var cz := float(off[1])

		# Align sign onto the right-hand shoulder just as approaching traffic enters the city district
		var sign_x := cx
		var sign_z := cz
		var tangent := Vector3(0.0, 0.0, -1.0)
		var right := Vector3(1.0, 0.0, 0.0)
		var road_anchor_xz := Vector2(cx, cz)
		if n >= 3:
			var city_idx := _find_closest_loop_index(loop_pts, Vector2(cx, cz))
			var road_pt := loop_pts[city_idx]
			road_anchor_xz = Vector2(road_pt.x, road_pt.z)
			# Step slightly upstream (1-2 segments before city center) so drivers greet the sign on entry
			var entry_idx := (city_idx - 2 + n) % n
			var ep := loop_pts[entry_idx]
			var ep_next := loop_pts[(entry_idx + 1) % n]
			var tvec := Vector3(ep_next.x - ep.x, 0.0, ep_next.z - ep.z)
			if tvec.length_squared() > 0.001:
				tangent = tvec.normalized()
				right = tangent.cross(Vector3.UP).normalized()
			var shoulder_off := HIGHWAY_WIDTH * 0.5 + HIGHWAY_SHOULDER_WIDTH + 1.55
			sign_x = ep.x + right.x * shoulder_off
			sign_z = ep.z + right.z * shoulder_off

		# Sample exact terrain height AT the final offset (sign_x, sign_z)!
		var sign_ground_y := _local_ground_y(sign_x, sign_z, hub_id)
		var sign_pos := Vector3(sign_x, sign_ground_y, sign_z)

		var marker := Node3D.new()
		var slug := cname.to_lower().replace(" ", "_").replace("'", "").replace("-", "_")
		marker.name = "CityWelcome_%s" % slug
		marker.position = sign_pos
		# Orient cleanly facing approaching traffic (-tangent)
		marker.look_at_from_position(sign_pos, sign_pos - tangent, Vector3.UP)

		var state_tag := state_code.to_upper() if not state_code.is_empty() else state_name.to_upper()
		var main_line := "%s, %s" % [cname.to_upper(), state_tag]
		var board_w := clampf(float(main_line.length()) * 0.44 + 3.0, 6.2, 11.4)
		var board_h := 2.56
		var board_depth := 0.24
		var label_z := board_depth * 0.5 + 0.05
		var post_x := board_w * 0.42
		var post_top := 4.85
		var post_bottom := -SIGN_POLE_EMBED_DEPTH
		var post_h := post_top - post_bottom
		for sx in [-post_x, post_x]:
			# Concrete footing base anchored solidly into terrain
			var footing := MeshInstance3D.new()
			footing.name = "ConcreteFooting"
			var foot_mesh := CylinderMesh.new()
			foot_mesh.top_radius = 0.34
			foot_mesh.bottom_radius = 0.48
			foot_mesh.height = 1.15
			foot_mesh.radial_segments = 8
			foot_mesh.material = footing_mat
			footing.mesh = foot_mesh
			footing.position = Vector3(sx, -0.32, 0.0)
			footing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			marker.add_child(footing)

			# Support post extending 1.8m BELOW sampled terrain height
			var post := MeshInstance3D.new()
			post.name = "SupportPost"
			var pmesh := CylinderMesh.new()
			pmesh.top_radius = 0.14
			pmesh.bottom_radius = 0.18
			pmesh.height = post_h
			pmesh.radial_segments = 6
			pmesh.material = post_mat
			post.mesh = pmesh
			post.position = Vector3(sx, (post_top + post_bottom) * 0.5, 0.0)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			marker.add_child(post)

		var frame := MeshInstance3D.new()
		var fmesh := BoxMesh.new()
		fmesh.size = Vector3(board_w + 0.30, board_h + 0.28, 0.18)
		fmesh.material = frame_mat
		frame.mesh = fmesh
		frame.position = Vector3(0.0, 4.15, 0.0)
		frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(frame)

		var board := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(board_w, board_h, board_depth)
		bmesh.material = board_mat
		board.mesh = bmesh
		board.position = Vector3(0.0, 4.15, 0.0)
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(board)

		# Subtle glowing historical marker trim below sign board
		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.albedo_color = Color(0.18, 0.90, 1.0)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color(0.18, 0.90, 1.0)
		glow_mat.emission_energy_multiplier = 1.35
		glow_mat.roughness = 0.35

		var trim := MeshInstance3D.new()
		trim.name = "InteractivePlaqueTrim"
		var tmesh := BoxMesh.new()
		tmesh.size = Vector3(board_w * 0.62, 0.24, 0.24)
		tmesh.material = glow_mat
		trim.mesh = tmesh
		trim.position = Vector3(0.0, 2.66, 0.0)
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(trim)

		var accent_bar_mat := StandardMaterial3D.new()
		accent_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		accent_bar_mat.albedo_color = Color(0.98, 0.84, 0.34)
		accent_bar_mat.emission_enabled = true
		accent_bar_mat.emission = Color(0.98, 0.84, 0.34)
		accent_bar_mat.emission_energy_multiplier = 1.6
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(board_w + 0.12, 0.08, 0.03)
		bar_mesh.material = accent_bar_mat
		for side in [-1.0, 1.0]:
			var top_bar := MeshInstance3D.new()
			top_bar.mesh = bar_mesh
			top_bar.position = Vector3(0.0, 5.42, (board_depth * 0.5 + 0.015) * side)
			top_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			marker.add_child(top_bar)
			var bot_bar := MeshInstance3D.new()
			bot_bar.mesh = bar_mesh
			bot_bar.position = Vector3(0.0, 2.88, (board_depth * 0.5 + 0.015) * side)
			bot_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			marker.add_child(bot_bar)

		var main_pixel_size := clampf((board_w - 0.9) / maxf(float(main_line.length()) * 36.0, 1.0), 0.0075, 0.0125)
		for side: float in [1.0, -1.0]:
			var face_z: float = label_z * side
			var face_rot_y: float = 0.0 if side > 0.0 else 180.0

			var welcome_lbl := Label3D.new()
			welcome_lbl.name = "WelcomeLine_%s" % ("Front" if side > 0.0 else "Back")
			welcome_lbl.text = "WELCOME TO"
			welcome_lbl.font_size = 36
			welcome_lbl.pixel_size = 0.0095
			welcome_lbl.shaded = false
			welcome_lbl.modulate = Color(0.98, 1.0, 0.96)
			welcome_lbl.outline_size = 12
			welcome_lbl.outline_modulate = Color(0.02, 0.08, 0.04)
			welcome_lbl.double_sided = false
			welcome_lbl.no_depth_test = false
			welcome_lbl.render_priority = 2
			welcome_lbl.outline_render_priority = 1
			welcome_lbl.position = Vector3(0.0, 4.96, face_z)
			welcome_lbl.rotation_degrees.y = face_rot_y
			marker.add_child(welcome_lbl)

			var title_lbl := Label3D.new()
			title_lbl.name = "CityNameLine_%s" % ("Front" if side > 0.0 else "Back")
			title_lbl.text = main_line
			title_lbl.font_size = 64
			title_lbl.pixel_size = main_pixel_size
			title_lbl.shaded = false
			title_lbl.modulate = Color(0.98, 1.0, 0.96)
			title_lbl.outline_size = 12
			title_lbl.outline_modulate = Color(0.02, 0.08, 0.04)
			title_lbl.double_sided = false
			title_lbl.no_depth_test = false
			title_lbl.render_priority = 2
			title_lbl.outline_render_priority = 1
			title_lbl.position = Vector3(0.0, 4.18, face_z)
			title_lbl.rotation_degrees.y = face_rot_y
			marker.add_child(title_lbl)

			var prompt_lbl := Label3D.new()
			prompt_lbl.name = "CityHistoryLine_%s" % ("Front" if side > 0.0 else "Back")
			prompt_lbl.text = "[E] City History"
			prompt_lbl.font_size = 36
			prompt_lbl.pixel_size = 0.0095
			prompt_lbl.shaded = false
			prompt_lbl.modulate = Color(0.98, 1.0, 0.96)
			prompt_lbl.outline_size = 12
			prompt_lbl.outline_modulate = Color(0.02, 0.08, 0.04)
			prompt_lbl.double_sided = false
			prompt_lbl.no_depth_test = false
			prompt_lbl.render_priority = 2
			prompt_lbl.outline_render_priority = 1
			prompt_lbl.position = Vector3(0.0, 3.38, face_z)
			prompt_lbl.rotation_degrees.y = face_rot_y
			marker.add_child(prompt_lbl)

		# Attach [E] interactable Area3D trigger at ground level in front of the sign
		# (-Z faces approaching traffic on look_at_from_position(sign_pos, sign_pos - tangent))
		var trigger := CityWelcomeSignTriggerScript.new() as Area3D
		trigger.name = "CityHistoryTrigger_%s" % slug
		var cid := "%s_%s" % [state_code.to_lower(), slug]
		trigger.call("configure", city, state_code, state_name, cid, glow_mat)
		trigger.position = Vector3(0.0, 0.0, -1.2)
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 4.8
		col.shape = sph
		col.position = Vector3(0.0, 1.4, 0.0)
		trigger.add_child(col)
		marker.add_child(trigger)

		parent.add_child(marker)

		# Spawn a grounded 2-3 building mini-district cluster just outside the highway near the city
		var outward := Vector3(road_anchor_xz.x, 0.0, road_anchor_xz.y)
		if outward.length_squared() < 0.01:
			outward = right
		outward = outward.normalized()
		_build_city_building_cluster(parent, hub_id, cname, road_anchor_xz, outward, tangent, i)


## Builds one clean, non-overlapping state highway ring for traffic, street encounters, and driving.
## Prefers the smoothed highway ring from geo["highways"] (via Catmull-Rom interpolation)
## and falls back to a single clean ring only when highways are missing.
static func build_road_network(hub_id: String, geo: Dictionary, anchor_y: float = 0.0, root: Node3D = null) -> Dictionary:
	var has_water := bool(geo.get("has_water", false))
	var local_anchor := TerrainBuilder.active_anchor_y if root != null else anchor_y
	var min_road_y := (local_anchor + float(geo.get("water_level", -0.5)) + 0.48) if has_water else -9999.0

	var loops: Array[Array] = []
	var route_ids: Array[String] = []
	var legs: Array = []
	var hw_cache := TerrainBuilder.get_highway_cache(hub_id, geo)

	if bool(hw_cache.get("has_highways", false)):
		var loops_xz: Array = hw_cache["loops_xz"]
		var cached_ids: PackedStringArray = hw_cache["route_ids"]
		var cached_legs: Array = hw_cache.get("loop_legs", [])
		if not loops_xz.is_empty():
			# Single clean non-overlapping ring only
			var xz_pts: PackedVector2Array = loops_xz[0]
			var loop3: Array[Vector3] = []
			for i in range(xz_pts.size()):
				var p := xz_pts[i]
				var py := TerrainBuilder.sample_terrain_height(p.x, p.y, hub_id)
				if has_water:
					py = maxf(py, min_road_y)
				loop3.append(Vector3(p.x, py, p.y))
			if loop3.size() >= 3:
				loops.append(loop3)
				route_ids.append(cached_ids[0] if not cached_ids.is_empty() else "HWY-1")
				if not cached_legs.is_empty() and cached_legs[0] is Array:
					legs = cached_legs[0] as Array
	else:
		# Single clean non-overlapping fallback ring (never two crossing ovals)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(hub_id + "_road_ring_v2")

		var landmark_xz := Vector2(0.0, -48.0)
		var raw_lms: Variant = geo.get("landmarks", [])
		if raw_lms is Array and not (raw_lms as Array).is_empty():
			var first_lm: Variant = (raw_lms as Array)[0]
			if first_lm is Dictionary:
				var off: Variant = (first_lm as Dictionary).get("offset", [0.0, -48.0])
				if off is Array and (off as Array).size() >= 2:
					landmark_xz = Vector2(float(off[0]), float(off[1]))

		var outer_loop: Array[Vector3] = []
		var outer_count := 28
		var rx := rng.randf_range(78.0, 88.0)
		var rz := rng.randf_range(78.0, 88.0)
		var center := Vector2(0.0, -14.0)
		for i in range(outer_count):
			var a := (TAU * float(i)) / float(outer_count)
			var pt := Vector2(center.x + sin(a) * rx, center.y - cos(a) * rz)
			if pt.distance_to(landmark_xz) < 30.0:
				var push_dir := (pt - landmark_xz).normalized()
				if push_dir.length_squared() < 0.01:
					push_dir = Vector2(0.0, -1.0)
				pt = landmark_xz + push_dir * 30.0
			var py := TerrainBuilder.sample_terrain_height(pt.x, pt.y, hub_id)
			if has_water:
				py = maxf(py, min_road_y)
			outer_loop.append(Vector3(pt.x, py, pt.y))

		loops = [outer_loop]
		route_ids = ["HWY-1"]

	# Cache active road loops FIRST so every subsequent builder/scatter can enforce clearance
	set_active_road_loops(loops)

	if root != null and str(geo.get("landmark_type", "")) != "nyc_hero":
		var net_root := Node3D.new()
		net_root.name = "HighwayNetwork_%s" % hub_id
		root.add_child(net_root)

		var signs_root := Node3D.new()
		signs_root.name = "HighwayRouteSigns"
		net_root.add_child(signs_root)

		var raw_cities: Variant = geo.get("cities", [])
		var cities_arr: Array = raw_cities as Array if raw_cities is Array else []
		if not loops.is_empty():
			var lpts: Array[Vector3] = loops[0]
			var rid: String = route_ids[0] if not route_ids.is_empty() else "HWY-1"
			var mat := _make_highway_ribbon_material(0)
			var ribbon := _build_highway_ribbon_mesh(lpts, hub_id, HIGHWAY_Y_OFFSET, mat, "HighwayRibbon_0_%s" % rid.replace("-", "_"))
			net_root.add_child(ribbon)
			_build_highway_route_signs(signs_root, hub_id, rid, legs, lpts, cities_arr)
		apply_visibility_range(signs_root, CULL_DISTANCE_MEDIUM, 20.0, GeometryInstance3D.GI_MODE_DISABLED)

		var city_root := Node3D.new()
		city_root.name = "CityDistrictMarkers"
		net_root.add_child(city_root)
		var main_loop: Array[Vector3] = loops[0] if not loops.is_empty() else []
		_build_city_welcome_markers(city_root, hub_id, geo, main_loop)
		apply_visibility_range(city_root, CULL_DISTANCE_LARGE, 25.0, GeometryInstance3D.GI_MODE_DISABLED)

	var flat_waypoints: Array[Vector3] = []
	if not loops.is_empty():
		for wp in loops[0]:
			flat_waypoints.append(wp)
	return {
		"road_loops": loops,
		"road_waypoints": flat_waypoints,
		"highway_routes": route_ids,
	}
