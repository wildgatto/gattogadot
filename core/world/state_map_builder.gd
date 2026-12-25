extends RefCounted
class_name StateMapBuilder

## Builds lightweight, geography-matched procedural set-pieces around each of the
## 12 US state hubs in USWorldMap. Optimized for Intel Iris Xe (no heavy shaders/shadows).

const GovernorNPCScene: PackedScene = preload("res://core/npcs/governor_npc.tscn")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const WorldProps = preload("res://core/world/world_interactive_prop.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const BiomeAtmosphereControllerScript = preload("res://core/visuals/biome_atmosphere_controller.gd")
const HackableTerminalScript = preload("res://core/world/hackable_terminal.gd")
const JumpPadScript = preload("res://core/world/jump_pad.gd")
const SupplyCacheScript = preload("res://core/world/supply_cache.gd")
const TERRAIN_SHADER: Shader = preload("res://core/visuals/terrain_stylized.gdshader")
const URBAN_FACADE_SHADER: Shader = preload("res://core/visuals/urban_facade.gdshader")
const WATER_SHADER: Shader = preload("res://core/visuals/stylized_water.gdshader")
const FOLIAGE_WIND_SHADER: Shader = preload("res://shaders/foliage_wind.gdshader")
const TERRAIN_DIFF_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_diff_2k.jpg")
const TERRAIN_NOR_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_nor_gl_2k.jpg")
const TERRAIN_ROUGH_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_rough_2k.jpg")
const TERRAIN_PEAK_DIFF_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_diff_2k.jpg")
const TERRAIN_PEAK_NOR_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_nor_gl_2k.jpg")
const TERRAIN_PEAK_ROUGH_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_rough_2k.jpg")
const STATE_GEOGRAPHY_PATH: String = "res://packs/base_campaign/data/state_geography.json"

const TERRAIN_SIZE: float = 640.0
const TERRAIN_GRID: int = 160
const TERRAIN_GRID_LOW: int = 72
const PLATEAU_INNER_RADIUS: float = 15.0
const PLATEAU_OUTER_RADIUS: float = 28.0
const LANDMARK_PLATEAU_INNER: float = 14.0
const LANDMARK_PLATEAU_OUTER: float = 28.0
const DROP_PAD_TOP_Y: float = 0.45
const DROP_PAD_BASE_Y: float = -2.0


static func get_effective_terrain_grid() -> int:
	return TERRAIN_GRID if CombatJuice.is_high_quality() else TERRAIN_GRID_LOW


## Checks AssetResolver for models/landmarks/<landmark_id> (both <id>.glb and <id>/*.glb).
## When found, instantiates, normalizes scale/grounding via sample_terrain_height(),
## enables shadow casting, and builds trimesh StaticBody3D collision.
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
	var gy := sample_terrain_height(world_xz.x, world_xz.y, hub_id) - _active_anchor_y
	node.position = Vector3(world_xz.x, gy, world_xz.y)
	_enable_shadows_and_collision(node)
	return node


static func _enable_shadows_and_collision(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh != null:
			mi.create_trimesh_collision()
	for child in node.get_children():
		_enable_shadows_and_collision(child)


static func _find_existing_world_glb(rel_candidates: Array[String]) -> String:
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


static func _compute_combined_aabb(root: Node3D) -> AABB:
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


static func _configure_world_glb_meshes(node: Node, cast_shadows: bool, add_trimesh: bool) -> void:
	var children := node.get_children()
	for child in children:
		_configure_world_glb_meshes(child, cast_shadows, add_trimesh)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if add_trimesh and mi.mesh != null:
			var shape: Shape3D = _trimesh_shape_cache.get(mi.mesh, null) as Shape3D
			if shape == null:
				shape = mi.mesh.create_trimesh_shape()
				if shape != null:
					_trimesh_shape_cache[mi.mesh] = shape
			if shape != null:
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				mi.add_child(body)


## Loads the first existing .glb from rel_candidates under AssetResolver.MODELS_ROOT,
## uniformly scales it to target_height via its combined mesh AABB, grounds its bottom
## flush onto world_pos.y (sinking 0.15m on sloped terrain), optionally builds trimesh
## collision, and optionally attaches a vertical "climbable_ladders" Area3D zone.
static func _try_spawn_world_glb(
	parent: Node3D,
	rel_candidates: Array[String],
	world_pos: Vector3,
	target_height: float,
	yaw_deg: float = 0.0,
	add_trimesh: bool = true,
	add_ladder_zone: bool = false
) -> Node3D:
	if parent == null or target_height <= 0.0 or rel_candidates.is_empty():
		return null
	var res_path := _find_existing_world_glb(rel_candidates)
	if res_path.is_empty():
		return null
	var model := GLBModelLoader.load_glb(res_path)
	if model == null:
		return null

	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE

	var bounds := _compute_combined_aabb(model)
	var raw_h := bounds.size.y
	if raw_h <= 0.001:
		raw_h = maxf(bounds.size.x, maxf(bounds.size.z, 0.01))
	var scale_factor := target_height / maxf(raw_h, 0.01)

	var sink_y := 0.0
	if not _active_geo.is_empty():
		var active_hub := str(_active_geo.get("hub_id", ""))
		var terrain_y := sample_terrain_height(world_pos.x, world_pos.z, active_hub) - _active_anchor_y
		if absf(world_pos.y - terrain_y) < 1.2:
			var nrm := _sample_terrain_normal(world_pos.x, world_pos.z, active_hub, 1.0)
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

	_configure_world_glb_meshes(model, CombatJuice.is_high_quality(), add_trimesh)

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


## Attaches an interactive Area3D + glowing Landmark Console (E prompt) to every state landmark.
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
	var gy := sample_terrain_height(world_xz.x, world_xz.y, hub_id) - _active_anchor_y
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

static var _geo_loaded: bool = false
static var _geo_by_hub: Dictionary = {}
static var _active_geo: Dictionary = {}
static var _active_anchor_y: float = 0.0
static var _noise_cache: Dictionary = {}
static var _trimesh_shape_cache: Dictionary = {}


static func _ensure_geo_loaded() -> void:
	if _geo_loaded:
		return
	_geo_loaded = true
	_geo_by_hub.clear()
	if not FileAccess.file_exists(STATE_GEOGRAPHY_PATH):
		return
	var f := FileAccess.open(STATE_GEOGRAPHY_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var list: Variant = (parsed as Dictionary).get("states", [])
		if list is Array:
			for entry in (list as Array):
				if entry is Dictionary:
					var d := entry as Dictionary
					_geo_by_hub[str(d.get("hub_id", ""))] = d


static func get_state_geography(hub_id: String) -> Dictionary:
	_ensure_geo_loaded()
	var rid := USWorldMap.resolve_hub_id(hub_id)
	if _geo_by_hub.has(rid):
		return (_geo_by_hub[rid] as Dictionary).duplicate(true)
	if _geo_by_hub.has(hub_id):
		return (_geo_by_hub[hub_id] as Dictionary).duplicate(true)
	return {}


static func _get_noise_bank(hub_id: String, nscale: float) -> Dictionary:
	var key := "%s:%.4f" % [hub_id, nscale]
	if _noise_cache.has(key):
		return _noise_cache[key] as Dictionary
	var seed_val := hub_id.hash()

	var broad := FastNoiseLite.new()
	broad.seed = seed_val
	broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	broad.fractal_type = FastNoiseLite.FRACTAL_FBM
	broad.fractal_octaves = 5
	broad.fractal_lacunarity = 2.05
	broad.fractal_gain = 0.50
	broad.frequency = maxf(nscale * 0.65, 0.004)

	var ridge := FastNoiseLite.new()
	ridge.seed = seed_val + 1337
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 4
	ridge.fractal_lacunarity = 2.15
	ridge.fractal_gain = 0.52
	ridge.frequency = maxf(nscale * 0.85, 0.005)

	var micro := FastNoiseLite.new()
	micro.seed = seed_val + 4099
	micro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	micro.fractal_type = FastNoiseLite.FRACTAL_FBM
	micro.fractal_octaves = 2
	micro.frequency = 0.085

	var bank := {"broad": broad, "ridge": ridge, "micro": micro}
	_noise_cache[key] = bank
	return bank


static func _smooth_terrace(v: float, steps: float = 4.0) -> float:
	var s := clampf(v, 0.0, 1.0) * steps
	var base := floorf(s)
	var frac := smoothstep(0.18, 0.82, s - base)
	return (base + frac) / steps


static func sample_terrain_height(x: float, z: float, hub_id: String = "") -> float:
	var geo := _active_geo
	var effective_hub := hub_id
	if not hub_id.is_empty():
		var g := get_state_geography(hub_id)
		if not g.is_empty():
			geo = g
	elif not geo.is_empty():
		effective_hub = str(geo.get("hub_id", "default"))
	if geo.is_empty() or str(geo.get("landmark_type", "")) == "nyc_hero":
		return _active_anchor_y
	var max_h := float(geo.get("max_height", 12.0))
	if max_h <= 0.01:
		return _active_anchor_y
	var profile := str(geo.get("elevation_profile", "rolling_hills"))
	var nscale := float(geo.get("noise_scale", 0.018))
	var rdir_rad := deg_to_rad(float(geo.get("ridge_direction", 0.0)))
	var rx := x * cos(rdir_rad) - z * sin(rdir_rad)
	var rz := x * sin(rdir_rad) + z * cos(rdir_rad)

	var bank := _get_noise_bank(effective_hub, nscale)
	var broad_n := bank["broad"] as FastNoiseLite
	var ridge_n := bank["ridge"] as FastNoiseLite
	var micro_n := bank["micro"] as FastNoiseLite

	var fbm_val := clampf(broad_n.get_noise_2d(rx, rz) * 0.5 + 0.5, 0.0, 1.0)
	var ridge_val := clampf(ridge_n.get_noise_2d(rx * 1.15, rz * 0.85) * 0.5 + 0.5, 0.0, 1.0)
	var micro_val := micro_n.get_noise_2d(x, z) * 0.45
	var raw_h := 0.0
	var dist := Vector2(x, z).length()

	match profile:
		"rockies_wall":
			var wall := smoothstep(-10.0, 165.0, -z)
			var crest := pow(ridge_val, 1.25) * 0.65 + fbm_val * 0.35
			raw_h = max_h * (0.14 + 0.86 * wall) * crest + micro_val * 1.1
		"volcanic_island":
			var radial_dist := Vector2(x, z + 62.0).length()
			var d_norm := clampf(absf(radial_dist - 36.0) / 78.0, 0.0, 1.0)
			var caldera := pow(1.0 - d_norm * 0.85, 1.15)
			raw_h = max_h * caldera * (0.55 + 0.45 * ridge_val) + micro_val * 0.9
			var outer_bay := smoothstep(95.0, 155.0, radial_dist)
			raw_h = lerpf(raw_h, -1.45 + micro_val * 0.3, outer_bay)
		"red_rock_canyon":
			var mesa_blend := _smooth_terrace(fbm_val * 0.62 + ridge_val * 0.38, 5.0)
			raw_h = max_h * (0.08 + 0.92 * mesa_blend) + micro_val * 0.55
		"glacier_fjord":
			var valley := smoothstep(14.0, 105.0, absf(x))
			var peak_shape := ridge_val * 0.68 + fbm_val * 0.32
			raw_h = max_h * valley * peak_shape + micro_val * 0.9
		"coastal_peninsula":
			var slope := clampf((-z + 36.0) / 185.0, 0.0, 1.0)
			var dune := fbm_val * 0.72 + ridge_val * 0.28
			raw_h = lerpf(-1.6, max_h * (0.28 + 0.72 * dune), slope) + micro_val * 0.5
		"bayou_basin":
			var hummock := _smooth_terrace(fbm_val, 3.0) * 0.55 + fbm_val * 0.45
			raw_h = lerpf(-1.2, max_h * 0.55, hummock) + micro_val * 0.35
		"great_lakes_bluff":
			var bluff := smoothstep(-65.0, 48.0, -x)
			raw_h = lerpf(-1.3, max_h * (0.35 + 0.65 * (fbm_val * 0.65 + ridge_val * 0.35)), bluff) + micro_val * 0.55
		"appalachian_ridges":
			var fold := absf(sin(rx * nscale * 1.9 + fbm_val * 2.2))
			var ridge_h := fold * 0.60 + ridge_val * 0.40
			raw_h = max_h * (0.14 + 0.86 * ridge_h) + micro_val * 0.75
		"river_valley":
			var river_bank := smoothstep(16.0, 108.0, absf(x))
			raw_h = max_h * river_bank * (0.38 + 0.62 * fbm_val) + micro_val * 0.65
		"desert_basin":
			var dune_terrace := _smooth_terrace(ridge_val * 0.55 + fbm_val * 0.45, 4.0)
			raw_h = max_h * (0.10 + 0.90 * dune_terrace) + micro_val * 0.6
		"great_plains":
			var swell := fbm_val * 0.78 + ridge_val * 0.22
			raw_h = max_h * (0.12 + 0.64 * swell) + micro_val * 0.45
		_:
			var rolling := fbm_val * 0.68 + ridge_val * 0.32
			raw_h = max_h * (0.14 + 0.86 * rolling) + micro_val * 0.65

	# Smoothly flatten Arrival Pad plateau around (0, 0) (radius 15m, soft blend out to 28m)
	var h := raw_h
	if dist <= PLATEAU_INNER_RADIUS:
		h = 0.0
	else:
		var blend := smoothstep(PLATEAU_INNER_RADIUS, PLATEAU_OUTER_RADIUS, dist)
		h = lerpf(0.0, raw_h, blend)
	# Smoothly flatten micro-plateaus under each landmark's coordinates
	var lms: Variant = geo.get("landmarks", [])
	if lms is Array:
		for lm in (lms as Array):
			if lm is Dictionary:
				var off: Variant = (lm as Dictionary).get("offset", [])
				if off is Array and (off as Array).size() >= 2:
					var ld := Vector2(x - float(off[0]), z - float(off[1])).length()
					if ld <= LANDMARK_PLATEAU_INNER:
						return _active_anchor_y + h * 0.15
					elif ld < LANDMARK_PLATEAU_OUTER:
						var lblend := smoothstep(LANDMARK_PLATEAU_INNER, LANDMARK_PLATEAU_OUTER, ld)
						h = lerpf(h * 0.15, h, lblend)
	return _active_anchor_y + h


static func _sample_terrain_normal(wx: float, wz: float, hub_id: String, eps: float = 1.0) -> Vector3:
	var h_l := sample_terrain_height(wx - eps, wz, hub_id)
	var h_r := sample_terrain_height(wx + eps, wz, hub_id)
	var h_d := sample_terrain_height(wx, wz - eps, hub_id)
	var h_u := sample_terrain_height(wx, wz + eps, hub_id)
	return Vector3(h_l - h_r, 2.0 * eps, h_d - h_u).normalized()


static func _build_heightmap_terrain(root: Node3D, hub_id: String, geo: Dictionary) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid := get_effective_terrain_grid()
	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(grid)
	var max_h := maxf(float(geo.get("max_height", 12.0)), 1.0)
	var state_code := str(geo.get("state_code", "")).to_upper()
	var water_level := float(geo.get("water_level", -2.0))
	var has_water := bool(geo.get("has_water", false))

	# Natural biome-tuned earth/loam/sand/pine/concrete palette (never flat neon orange)
	var low_col := Color(0.20, 0.31, 0.16)
	var mid_col := Color(0.30, 0.38, 0.21)
	var high_col := Color(0.42, 0.40, 0.35)
	var peak_col := Color(0.88, 0.92, 0.96)
	var rock_col := Color(0.33, 0.31, 0.29)
	var basin_col := Color(0.14, 0.13, 0.10)
	var peak_snow_strength := 0.0

	var family := get_state_terrain_family(hub_id)
	match family:
		"florida_bay", "bayou_swamp":
			low_col = Color(0.42, 0.39, 0.28) if family == "florida_bay" else Color(0.16, 0.25, 0.15)
			mid_col = Color(0.22, 0.34, 0.18)
			high_col = Color(0.28, 0.34, 0.22)
			rock_col = Color(0.28, 0.27, 0.24)
			basin_col = Color(0.13, 0.14, 0.10)
		"red_rock_canyon", "desert_neon":
			low_col = Color(0.46, 0.30, 0.20)
			mid_col = Color(0.54, 0.34, 0.22)
			high_col = Color(0.48, 0.29, 0.19)
			rock_col = Color(0.40, 0.23, 0.15)
			basin_col = Color(0.26, 0.18, 0.13)
		"rockies_snow", "alaska_fjord":
			low_col = Color(0.18, 0.27, 0.19)
			mid_col = Color(0.30, 0.33, 0.35)
			high_col = Color(0.48, 0.51, 0.55)
			peak_col = Color(0.92, 0.96, 1.0)
			rock_col = Color(0.30, 0.33, 0.38)
			basin_col = Color(0.15, 0.16, 0.17)
			peak_snow_strength = 1.0
		"pacific_nw", "appalachian_ridge", "new_england_lighthouse", "new_england_coast":
			low_col = Color(0.16, 0.26, 0.15)
			mid_col = Color(0.23, 0.33, 0.19)
			high_col = Color(0.36, 0.38, 0.34)
			rock_col = Color(0.31, 0.32, 0.31)
			basin_col = Color(0.14, 0.13, 0.10)
			peak_snow_strength = 0.25 if family == "pacific_nw" else 0.0
		"california_coast", "hawaii_caldera":
			low_col = Color(0.48, 0.42, 0.28) if family == "california_coast" else Color(0.22, 0.20, 0.18)
			mid_col = Color(0.34, 0.38, 0.22) if family == "california_coast" else Color(0.20, 0.31, 0.17)
			high_col = Color(0.44, 0.40, 0.34)
			rock_col = Color(0.26, 0.24, 0.23)
			basin_col = Color(0.15, 0.14, 0.12)
		"great_lakes", "nyc_hero", "piedmont_skyline":
			low_col = Color(0.24, 0.26, 0.27)
			mid_col = Color(0.30, 0.32, 0.33)
			high_col = Color(0.38, 0.39, 0.40)
			rock_col = Color(0.25, 0.27, 0.30)
			basin_col = Color(0.14, 0.15, 0.16)
		"texas_plains", "prairie_wind":
			low_col = Color(0.36, 0.34, 0.20)
			mid_col = Color(0.44, 0.38, 0.23)
			high_col = Color(0.48, 0.41, 0.29)
			rock_col = Color(0.36, 0.31, 0.25)
			basin_col = Color(0.20, 0.16, 0.12)

	if state_code in ["CO", "AK", "WY", "MT", "ID", "UT", "WA"]:
		peak_snow_strength = maxf(peak_snow_strength, 0.90)

	var stride := grid + 1
	for gz in range(stride):
		var wz := -half + float(gz) * step
		var vz := float(gz) / float(grid)
		for gx in range(stride):
			var wx := -half + float(gx) * step
			var vx := float(gx) / float(grid)
			var hy := sample_terrain_height(wx, wz, hub_id) - _active_anchor_y
			var nrm := _sample_terrain_normal(wx, wz, hub_id, step * 0.5)
			st.set_normal(nrm)
			st.set_uv(Vector2(vx, vz))
			st.add_vertex(Vector3(wx, hy, wz))

	for gz in range(grid):
		for gx in range(grid):
			var i00 := gz * stride + gx
			var i10 := gz * stride + (gx + 1)
			var i01 := (gz + 1) * stride + gx
			var i11 := (gz + 1) * stride + (gx + 1)
			st.add_index(i00)
			st.add_index(i10)
			st.add_index(i01)
			st.add_index(i10)
			st.add_index(i11)
			st.add_index(i01)

	st.generate_tangents()
	var mesh := st.commit()

	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("tex_albedo", TERRAIN_DIFF_TEX)
	mat.set_shader_parameter("tex_normal", TERRAIN_NOR_TEX)
	mat.set_shader_parameter("tex_rough", TERRAIN_ROUGH_TEX)
	mat.set_shader_parameter("tex_peak_albedo", TERRAIN_PEAK_DIFF_TEX)
	mat.set_shader_parameter("tex_peak_normal", TERRAIN_PEAK_NOR_TEX)
	mat.set_shader_parameter("tex_peak_rough", TERRAIN_PEAK_ROUGH_TEX)
	mat.set_shader_parameter("low_color", low_col)
	mat.set_shader_parameter("mid_color", mid_col)
	mat.set_shader_parameter("high_color", high_col)
	mat.set_shader_parameter("peak_color", peak_col)
	mat.set_shader_parameter("rock_color", rock_col)
	mat.set_shader_parameter("basin_color", basin_col)
	mat.set_shader_parameter("max_height", max_h)
	mat.set_shader_parameter("water_level", water_level)
	mat.set_shader_parameter("has_water_plane", 1.0 if has_water else 0.0)
	mat.set_shader_parameter("peak_snow_strength", peak_snow_strength)

	var mi := MeshInstance3D.new()
	mi.name = "StateHeightmapTerrain_%s" % hub_id
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.create_trimesh_collision()
	root.add_child(mi)

	_build_environmental_scatter(root, hub_id, geo, low_col, rock_col)
	_build_climbable_structures(root, hub_id, geo, rock_col)
	_build_interactive_props(root, hub_id, geo)
	return mi


static func _is_clear_of_landmarks(wx: float, wz: float, geo: Dictionary, min_dist: float = 16.0) -> bool:
	if Vector2(wx, wz).length() < 18.0:
		return false
	var lms: Variant = geo.get("landmarks", [])
	if lms is Array:
		for lm in (lms as Array):
			if lm is Dictionary:
				var off: Variant = (lm as Dictionary).get("offset", [])
				if off is Array and (off as Array).size() >= 2:
					if Vector2(wx - float(off[0]), wz - float(off[1])).length() < min_dist:
						return false
	return true


static func _make_grass_clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_count := 10
	for idx in range(blade_count):
		var ang := (TAU * float(idx)) / float(blade_count) + float(idx % 3) * 0.21
		var rad_off := 0.06 + float(idx % 3) * 0.07
		var ox := cos(ang) * rad_off
		var oz := sin(ang) * rad_off
		var w_base := 0.055
		var w_mid := 0.032
		var h := 0.42 + float(idx % 4) * 0.11
		var lean := 0.16 + float(idx % 3) * 0.06
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz
		var pz := dx

		var b0 := Vector3(ox - px * w_base, 0.0, oz - pz * w_base)
		var b1 := Vector3(ox + px * w_base, 0.0, oz + pz * w_base)
		var m0 := Vector3(ox - px * w_mid + dx * (lean * 0.42), h * 0.52, oz - pz * w_mid + dz * (lean * 0.42))
		var m1 := Vector3(ox + px * w_mid + dx * (lean * 0.42), h * 0.52, oz + pz * w_mid + dz * (lean * 0.42))
		var tip := Vector3(ox + dx * lean, h, oz + dz * lean)

		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)

		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)
		st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(m0)

		st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(m0)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


static func _append_faceted_rock_lobe(st: SurfaceTool, offset: Vector3, radii: Vector3, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var rings := 4
	var segs := 6
	var ring_verts: Array = []
	for r in range(rings + 1):
		var v_t := float(r) / float(rings)
		var phi := v_t * PI
		var y_base := cos(phi)
		var ring_r := sin(phi)
		var row: Array[Vector3] = []
		for s in range(segs):
			var theta := (TAU * float(s)) / float(segs)
			var disp := 1.0
			if r > 0 and r < rings:
				disp = rng.randf_range(0.68, 1.24)
			var vx := cos(theta) * ring_r * radii.x * disp
			var vy := y_base * radii.y * rng.randf_range(0.84, 1.12)
			var vz := sin(theta) * ring_r * radii.z * disp
			row.append(offset + Vector3(vx, vy, vz))
		ring_verts.append(row)

	for r in range(rings):
		var row_a: Array = ring_verts[r]
		var row_b: Array = ring_verts[r + 1]
		for s in range(segs):
			var sn := (s + 1) % segs
			var a0: Vector3 = row_a[s]
			var a1: Vector3 = row_a[sn]
			var b0: Vector3 = row_b[s]
			var b1: Vector3 = row_b[sn]
			# Duplicate vertices per triangle for crisp angular faceted normals
			var n1 := (a1 - a0).cross(b0 - a0).normalized()
			if n1.length_squared() < 0.001:
				n1 = Vector3.UP
			st.set_normal(n1)
			st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a0)
			st.set_normal(n1)
			st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(a1)
			st.set_normal(n1)
			st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)

			var n2 := (a1 - b0).cross(b1 - b0).normalized()
			if n2.length_squared() < 0.001:
				n2 = Vector3.UP
			st.set_normal(n2)
			st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(a1)
			st.set_normal(n2)
			st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b1)
			st.set_normal(n2)
			st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)


static func _create_angular_rock_cluster_mesh(rock_col: Color, seed_val: int = 77) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_faceted_rock_lobe(st, Vector3(0.0, 0.28, 0.0), Vector3(1.10, 0.85, 0.95), seed_val)
	_append_faceted_rock_lobe(st, Vector3(0.75, 0.08, 0.42), Vector3(0.68, 0.56, 0.64), seed_val + 31)
	_append_faceted_rock_lobe(st, Vector3(-0.66, 0.02, -0.35), Vector3(0.58, 0.48, 0.55), seed_val + 67)
	st.generate_tangents()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = rock_col.lightened(0.32)
	mat.albedo_texture = TERRAIN_DIFF_TEX
	mat.normal_enabled = true
	mat.normal_texture = TERRAIN_NOR_TEX
	mat.normal_scale = 1.1
	mat.roughness_texture = TERRAIN_ROUGH_TEX
	mat.roughness = 0.92
	mat.metallic = 0.04
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	mesh.surface_set_material(0, mat)
	return mesh


static func _append_tapered_tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int = 7, flute_amp: float = 0.0, flute_freq: float = 5.0) -> void:
	var axis := p1 - p0
	var len_val := axis.length()
	if len_val < 0.001:
		return
	var up := axis / len_val
	var ref := Vector3.RIGHT if absf(up.x) < 0.85 else Vector3.FORWARD
	var tangent := up.cross(ref).normalized()
	var bitangent := up.cross(tangent).normalized()

	var bot_ring: Array[Vector3] = []
	var top_ring: Array[Vector3] = []
	for s in range(segs):
		var ang := (TAU * float(s)) / float(segs)
		var flute := 1.0 + flute_amp * sin(ang * flute_freq)
		var dir := tangent * cos(ang) + bitangent * sin(ang)
		bot_ring.append(p0 + dir * (r0 * flute))
		top_ring.append(p1 + dir * r1)

	for s in range(segs):
		var sn := (s + 1) % segs
		var b0 := bot_ring[s]
		var b1 := bot_ring[sn]
		var t0 := top_ring[s]
		var t1 := top_ring[sn]
		st.set_uv(Vector2(float(s) / float(segs), 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(float(s + 1) / float(segs), 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(float(s + 1) / float(segs), 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(float(s) / float(segs), 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(float(s + 1) / float(segs), 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(float(s) / float(segs), 0.0)); st.add_vertex(t0)


static func _append_foliage_cluster(st: SurfaceTool, center: Vector3, radii: Vector3, seed_val: int, jagged: float = 0.25) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var rings := 3
	var segs := 8
	var rows: Array = []
	for r in range(rings + 1):
		var vt := float(r) / float(rings)
		var phi := vt * PI
		var yb := cos(phi)
		var rr := sin(phi)
		var row: Array[Vector3] = []
		for s in range(segs):
			var ang := (TAU * float(s)) / float(segs)
			var lobe := 1.0 + jagged * sin(ang * 4.0 + float(seed_val)) * rng.randf_range(0.75, 1.25)
			row.append(center + Vector3(cos(ang) * rr * radii.x * lobe, yb * radii.y, sin(ang) * rr * radii.z * lobe))
		rows.append(row)
	for r in range(rings):
		var ra: Array = rows[r]
		var rb: Array = rows[r + 1]
		var uv_ya := float(r) / float(rings)
		var uv_yb := float(r + 1) / float(rings)
		for s in range(segs):
			var sn := (s + 1) % segs
			st.set_uv(Vector2(0.0, uv_ya)); st.add_vertex(ra[s])
			st.set_uv(Vector2(1.0, uv_ya)); st.add_vertex(ra[sn])
			st.set_uv(Vector2(0.0, uv_yb)); st.add_vertex(rb[s])
			st.set_uv(Vector2(1.0, uv_ya)); st.add_vertex(ra[sn])
			st.set_uv(Vector2(1.0, uv_yb)); st.add_vertex(rb[sn])
			st.set_uv(Vector2(0.0, uv_yb)); st.add_vertex(rb[s])


static func _append_pine_bough_tier(st: SurfaceTool, base_pos: Vector3, bottom_r: float, height: float, offset_xz: Vector2, rot_y: float, segs: int = 9) -> void:
	var apex := base_pos + Vector3(offset_xz.x * 0.45, height, offset_xz.y * 0.45)
	var rim_pts: Array[Vector3] = []
	for s in range(segs):
		var ang := rot_y + (TAU * float(s)) / float(segs)
		var scallop := 1.0 + 0.24 * sin(ang * 5.0 + rot_y * 2.0)
		var droop := -0.22 * (1.0 if (s % 2 == 0) else -0.35)
		var r := bottom_r * scallop
		rim_pts.append(base_pos + Vector3(offset_xz.x + cos(ang) * r, droop, offset_xz.y + sin(ang) * r))
	for s in range(segs):
		var sn := (s + 1) % segs
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(rim_pts[s])
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(rim_pts[sn])
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(apex)
		# Underside bough shadow closure
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(rim_pts[sn])
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(rim_pts[s])
		st.set_uv(Vector2(0.5, 0.8)); st.add_vertex(base_pos + Vector3(offset_xz.x, height * 0.15, offset_xz.y))


static func _make_bark_mat(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.normal_enabled = true
	mat.normal_texture = TERRAIN_NOR_TEX
	mat.normal_scale = 0.75
	mat.roughness = 0.94
	mat.uv1_scale = Vector3(2.0, 4.0, 1.0)
	return mat


static func _make_foliage_wind_mat(base_col: Color, tip_col: Color, wind_spd: float, wind_str: float, backlight: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE_WIND_SHADER
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("tip_color", tip_col)
	mat.set_shader_parameter("wind_speed", wind_spd)
	mat.set_shader_parameter("wind_strength", wind_str)
	mat.set_shader_parameter("roughness_val", 0.84)
	mat.set_shader_parameter("backlight_color", Vector3(backlight.r, backlight.g, backlight.b))
	return mat


static func _create_cypress_meshes() -> Dictionary:
	# Gnarled flared cypress trunk + limbs
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tapered_tube(trunk_st, Vector3(0.0, -0.3, 0.0), Vector3(0.08, 2.2, 0.04), 0.78, 0.36, 8, 0.30, 5.0)
	_append_tapered_tube(trunk_st, Vector3(0.08, 2.15, 0.04), Vector3(-0.18, 4.6, 0.12), 0.36, 0.24, 7, 0.10, 4.0)
	_append_tapered_tube(trunk_st, Vector3(-0.18, 4.5, 0.12), Vector3(0.05, 6.6, -0.05), 0.24, 0.12, 6, 0.0, 1.0)
	# Spreading gnarled limbs
	_append_tapered_tube(trunk_st, Vector3(-0.10, 4.1, 0.08), Vector3(2.1, 5.4, 0.8), 0.16, 0.07, 6)
	_append_tapered_tube(trunk_st, Vector3(-0.14, 4.3, 0.10), Vector3(-2.0, 5.5, -0.7), 0.16, 0.07, 6)
	_append_tapered_tube(trunk_st, Vector3(0.0, 4.9, 0.0), Vector3(0.5, 6.2, -2.0), 0.14, 0.06, 6)
	_append_tapered_tube(trunk_st, Vector3(0.0, 5.0, 0.0), Vector3(-0.6, 6.1, 2.1), 0.14, 0.06, 6)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, _make_bark_mat(Color(0.25, 0.20, 0.15)))

	# Wide layered irregular foliage canopy
	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_foliage_cluster(crown_st, Vector3(0.0, 7.1, 0.0), Vector3(2.4, 1.05, 2.3), 101, 0.28)
	_append_foliage_cluster(crown_st, Vector3(2.1, 5.8, 0.9), Vector3(1.85, 0.82, 1.75), 202, 0.30)
	_append_foliage_cluster(crown_st, Vector3(-2.0, 5.9, -0.7), Vector3(1.9, 0.85, 1.75), 303, 0.26)
	_append_foliage_cluster(crown_st, Vector3(0.5, 6.4, -2.0), Vector3(1.75, 0.78, 1.8), 404, 0.28)
	_append_foliage_cluster(crown_st, Vector3(-0.6, 6.3, 2.1), Vector3(1.75, 0.80, 1.7), 505, 0.28)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()

	# Hanging Spanish moss strips
	var moss_st := SurfaceTool.new()
	moss_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var moss_anchors: Array[Vector3] = [
		Vector3(2.4, 5.4, 0.9), Vector3(1.6, 5.5, 1.4), Vector3(2.6, 5.2, 0.2),
		Vector3(-2.2, 5.5, -0.8), Vector3(-1.5, 5.6, -1.3), Vector3(-2.5, 5.3, 0.1),
		Vector3(0.6, 6.0, -2.2), Vector3(-0.2, 6.1, -1.8), Vector3(-0.8, 5.9, 2.2),
		Vector3(0.4, 5.8, 2.0), Vector3(1.1, 6.3, -0.4), Vector3(-1.1, 6.4, 0.5),
	]
	for idx in range(moss_anchors.size()):
		var a: Vector3 = moss_anchors[idx]
		var mh := 1.45 + float(idx % 3) * 0.45
		var mw := 0.16
		var ang := float(idx) * 0.85
		var px := cos(ang) * mw
		var pz := sin(ang) * mw
		# Hanging strip: UV.y = 1.0 at attachment top (fixed), UV.y = 0.0 at bottom tip (sways!)
		moss_st.set_uv(Vector2(0.0, 1.0)); moss_st.add_vertex(a + Vector3(-px, 0.0, -pz))
		moss_st.set_uv(Vector2(1.0, 1.0)); moss_st.add_vertex(a + Vector3(px, 0.0, pz))
		moss_st.set_uv(Vector2(0.5, 0.0)); moss_st.add_vertex(a + Vector3(0.0, -mh, 0.0))
	moss_st.generate_normals()
	var moss_mesh := moss_st.commit()

	return {"trunk": trunk_mesh, "crown": crown_mesh, "moss": moss_mesh}


static func _create_multi_tier_pine_meshes() -> Dictionary:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tapered_tube(trunk_st, Vector3(0.0, -0.3, 0.0), Vector3(0.06, 4.4, -0.04), 0.38, 0.20, 7, 0.12, 5.0)
	_append_tapered_tube(trunk_st, Vector3(0.06, 4.35, -0.04), Vector3(0.0, 8.2, 0.0), 0.20, 0.06, 6)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, _make_bark_mat(Color(0.22, 0.14, 0.09)))

	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_pine_bough_tier(crown_st, Vector3(0.0, 2.5, 0.0), 2.35, 2.6, Vector2(0.14, -0.10), 0.15, 9)
	_append_pine_bough_tier(crown_st, Vector3(0.0, 4.1, 0.0), 1.95, 2.4, Vector2(-0.16, 0.12), 1.05, 9)
	_append_pine_bough_tier(crown_st, Vector3(0.0, 5.6, 0.0), 1.48, 2.1, Vector2(0.10, 0.14), 2.10, 8)
	_append_pine_bough_tier(crown_st, Vector3(0.0, 7.0, 0.0), 0.96, 1.8, Vector2(-0.06, -0.08), 3.05, 7)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()
	return {"trunk": trunk_mesh, "crown": crown_mesh}


static func _create_palm_meshes() -> Dictionary:
	# Curved segmented palm trunk
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(0.0, -0.3, 0.0),
		Vector3(0.14, 1.2, 0.05),
		Vector3(0.40, 2.7, 0.12),
		Vector3(0.75, 4.2, 0.18),
		Vector3(1.06, 5.6, 0.16),
		Vector3(1.24, 6.9, 0.10),
	]
	var radii: Array[float] = [0.34, 0.28, 0.24, 0.21, 0.18, 0.15]
	for i in range(pts.size() - 1):
		_append_tapered_tube(trunk_st, pts[i], pts[i + 1], radii[i], radii[i + 1], 7)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, _make_bark_mat(Color(0.38, 0.28, 0.19)))

	# Fanned 3D arching palm fronds
	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := pts[pts.size() - 1]
	var frond_count := 9
	for f in range(frond_count):
		var ang := (TAU * float(f)) / float(frond_count) + float(f % 2) * 0.18
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz
		var pz := dx
		var len_f := 2.6 + float(f % 3) * 0.35
		var lift := 0.72 if (f % 2 == 0) else 0.35
		var p0 := apex
		var p1 := apex + Vector3(dx * len_f * 0.45, lift, dz * len_f * 0.45)
		var p2 := apex + Vector3(dx * len_f, -0.45 + lift * 0.2, dz * len_f)
		var w0 := 0.18
		var w1 := 0.42
		crown_st.set_uv(Vector2(0.0, 1.0)); crown_st.add_vertex(p0 + Vector3(-px * w0, 0.0, -pz * w0))
		crown_st.set_uv(Vector2(1.0, 1.0)); crown_st.add_vertex(p0 + Vector3(px * w0, 0.0, pz * w0))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))

		crown_st.set_uv(Vector2(0.0, 1.0)); crown_st.add_vertex(p0 + Vector3(-px * w0, 0.0, -pz * w0))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))
		crown_st.set_uv(Vector2(0.0, 0.45)); crown_st.add_vertex(p1 + Vector3(-px * w1, 0.0, -pz * w1))

		crown_st.set_uv(Vector2(0.0, 0.45)); crown_st.add_vertex(p1 + Vector3(-px * w1, 0.0, -pz * w1))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))
		crown_st.set_uv(Vector2(0.5, 0.0)); crown_st.add_vertex(p2)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()
	return {"trunk": trunk_mesh, "crown": crown_mesh}


static func _create_saguaro_meshes() -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Ribbed main trunk
	_append_tapered_tube(st, Vector3(0.0, -0.3, 0.0), Vector3(0.0, 3.8, 0.0), 0.30, 0.27, 8, 0.14, 8.0)
	_append_tapered_tube(st, Vector3(0.0, 3.8, 0.0), Vector3(0.0, 4.15, 0.0), 0.27, 0.08, 8)
	# Right curved L-arm
	_append_tapered_tube(st, Vector3(0.18, 1.8, 0.0), Vector3(0.75, 1.95, 0.0), 0.20, 0.18, 7, 0.10, 6.0)
	_append_tapered_tube(st, Vector3(0.75, 1.90, 0.0), Vector3(0.82, 3.35, 0.0), 0.18, 0.14, 7, 0.10, 6.0)
	# Left higher arm
	_append_tapered_tube(st, Vector3(-0.18, 2.35, 0.05), Vector3(-0.68, 2.48, 0.05), 0.18, 0.16, 7, 0.10, 6.0)
	_append_tapered_tube(st, Vector3(-0.68, 2.44, 0.05), Vector3(-0.74, 3.55, 0.05), 0.16, 0.12, 7, 0.10, 6.0)
	st.generate_normals()
	var c_mesh := st.commit()
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.20, 0.40, 0.18)
	cmat.roughness = 0.86
	cmat.normal_enabled = true
	cmat.normal_texture = TERRAIN_NOR_TEX
	cmat.normal_scale = 0.45
	c_mesh.surface_set_material(0, cmat)

	# Desert red-mesa rock spire mesh
	var mesa_st := SurfaceTool.new()
	mesa_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_faceted_rock_lobe(mesa_st, Vector3(0.0, 1.6, 0.0), Vector3(1.5, 2.6, 1.3), 808)
	_append_faceted_rock_lobe(mesa_st, Vector3(0.25, 3.8, -0.15), Vector3(0.95, 2.2, 0.88), 809)
	mesa_st.generate_tangents()
	var spire_mesh := mesa_st.commit()
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.68, 0.34, 0.21)
	smat.albedo_texture = TERRAIN_DIFF_TEX
	smat.normal_enabled = true
	smat.normal_texture = TERRAIN_NOR_TEX
	smat.normal_scale = 1.2
	smat.roughness_texture = TERRAIN_ROUGH_TEX
	smat.roughness = 0.92
	smat.uv1_triplanar = true
	smat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	spire_mesh.surface_set_material(0, smat)

	return {"trunk": c_mesh, "crown": spire_mesh}


static func _get_foliage_biome_mode(state_code: String, family: String) -> String:
	var sc := state_code.to_upper()
	if sc in ["LA", "MS", "AR"] or family == "bayou_swamp":
		return "swamp_bayou"
	if sc in ["FL", "HI", "CA", "AL", "SC", "GA"] or family in ["florida_bay", "california_coast", "hawaii_caldera"]:
		return "coastal_tropical"
	if sc in ["AZ", "NM", "NV", "UT", "TX"] or family in ["red_rock_canyon", "desert_neon"]:
		return "desert_southwest"
	if sc in ["CO", "WY", "MT", "ID", "WA", "OR", "AK"] or family in ["rockies_snow", "alaska_fjord", "pacific_nw"]:
		return "mountain_pnw"
	return "northeast_midwest_appalachian"


static func _scatter_glb_batch(
	root: Node3D,
	rel_path: String,
	count: int,
	min_h: float,
	max_h: float,
	min_r: float,
	max_r: float,
	pick_spot: Callable,
	rng: RandomNumberGenerator,
	allow_shallow: bool = false,
	add_trimesh: bool = true,
	add_ladder_zone: bool = false
) -> int:
	if count <= 0 or _find_existing_world_glb([rel_path]).is_empty():
		return 0
	var spawned := 0
	for _i in range(count):
		var sp: Vector3 = pick_spot.call(min_r, max_r, allow_shallow)
		var h := rng.randf_range(min_h, max_h)
		var yaw_deg := rng.randf() * 360.0
		var use_trimesh := add_trimesh and add_ladder_zone
		var node := _try_spawn_world_glb(root, [rel_path], sp, h, yaw_deg, use_trimesh, add_ladder_zone)
		if node != null:
			if add_trimesh and not use_trimesh:
				var body := StaticBody3D.new()
				body.name = "ScatterBoxCollider"
				var cs := CollisionShape3D.new()
				var is_tree_or_pole := rel_path.contains("tree") or rel_path.contains("cactus") or rel_path.contains("tower") or rel_path.contains("pillar")
				if is_tree_or_pole:
					var cyl := CylinderShape3D.new()
					cyl.radius = clampf(h * 0.055, 0.35, 1.1)
					cyl.height = h * 0.85
					cs.shape = cyl
					cs.position = Vector3(0.0, cyl.height * 0.5, 0.0)
				else:
					var box := BoxShape3D.new()
					box.size = Vector3(clampf(h * 0.9, 1.0, 7.5), h * 0.85, clampf(h * 0.9, 1.0, 7.5))
					cs.shape = box
					cs.position = Vector3(0.0, box.size.y * 0.5, 0.0)
				body.add_child(cs)
				node.add_child(body)
			spawned += 1
	return spawned


static func _build_environmental_scatter(root: Node3D, hub_id: String, geo: Dictionary, grass_col: Color, rock_col: Color) -> void:
	var is_high := CombatJuice.is_high_quality()
	var rock_count := 165 if is_high else 40
	var grass_count := 1150 if is_high else 220
	var tree_count := 130 if is_high else 32
	var debris_count := 90 if is_high else 20

	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))
	var state_code := str(geo.get("state_code", "")).to_upper()
	var family := get_state_terrain_family(hub_id)
	var foliage_mode := _get_foliage_biome_mode(state_code, family)

	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash()

	# Helper to pick grounded terrain spots avoiding pad, landmarks, and deep water
	var pick_spot := func(min_r: float, max_r: float, allow_shallow: bool = false) -> Vector3:
		for _attempt in range(14):
			var angle := rng.randf() * TAU
			var radius := rng.randf_range(min_r, max_r)
			var wx := cos(angle) * radius
			var wz := sin(angle) * radius
			if not _is_clear_of_landmarks(wx, wz, geo, 15.0):
				continue
			var wy := sample_terrain_height(wx, wz, hub_id) - _active_anchor_y
			var min_wl := water_level - 0.55 if allow_shallow else water_level + 0.08
			if has_water and wy < min_wl:
				continue
			return Vector3(wx, wy, wz)
		var fallback_ang := rng.randf() * TAU
		var fallback_r := rng.randf_range(min_r, max_r)
		var fx := cos(fallback_ang) * fallback_r
		var fz := sin(fallback_ang) * fallback_r
		return Vector3(fx, sample_terrain_height(fx, fz, hub_id) - _active_anchor_y, fz)

	# 1. Multi-faceted displaced angular rock clusters (hot-swapped with boulder cluster GLB when present)
	var boulder_max_h := 4.5 if foliage_mode in ["mountain_pnw", "desert_southwest"] else 4.0
	var boulder_glb_count := 0
	if foliage_mode in ["swamp_bayou", "mountain_pnw", "northeast_midwest_appalachian", "desert_southwest"]:
		boulder_glb_count = _scatter_glb_batch(
			root, "props_and_units/prop_rocky_boulder_cluster.glb",
			14 if is_high else 6, 2.5, boulder_max_h, 20.0, 210.0, pick_spot, rng,
			foliage_mode == "swamp_bayou", true, false
		)
	if boulder_glb_count == 0:
		var rock_mm := MultiMesh.new()
		rock_mm.transform_format = MultiMesh.TRANSFORM_3D
		rock_mm.instance_count = rock_count
		rock_mm.mesh = _create_angular_rock_cluster_mesh(rock_col, hub_id.hash() + 17)

		for i in range(rock_count):
			var sp: Vector3 = pick_spot.call(19.0, 235.0, true)
			var s := rng.randf_range(0.55, 2.45)
			var tilt_x := rng.randf_range(-0.18, 0.18)
			var tilt_z := rng.randf_range(-0.18, 0.18)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, tilt_x).rotated(Vector3.FORWARD, tilt_z).scaled(Vector3(s * rng.randf_range(0.85, 1.35), s * rng.randf_range(0.65, 1.25), s * rng.randf_range(0.85, 1.35)))
			rock_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y - 0.14 * s, sp.z)))

		var rock_mmi := MultiMeshInstance3D.new()
		rock_mmi.name = "ScatterRocks"
		rock_mmi.multimesh = rock_mm
		rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rock_mmi)

	# 2. Softer, denser, color-varied wind-swaying grass clumps / desert scrub
	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.use_colors = true
	grass_mm.instance_count = grass_count
	grass_mm.mesh = _make_grass_clump_mesh()

	var base_g := grass_col.darkened(0.25)
	var tip_g := grass_col.lightened(0.22)
	if foliage_mode == "desert_southwest":
		base_g = Color(0.28, 0.30, 0.14)
		tip_g = Color(0.46, 0.44, 0.22)
	elif foliage_mode == "swamp_bayou":
		base_g = Color(0.10, 0.24, 0.10)
		tip_g = Color(0.26, 0.44, 0.18)

	for i in range(grass_count):
		var sp: Vector3 = pick_spot.call(16.5, 195.0, false)
		var s := rng.randf_range(0.65, 1.55)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.3), s * rng.randf_range(0.75, 1.35), s * rng.randf_range(0.9, 1.3)))
		grass_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y - 0.04, sp.z)))
		grass_mm.set_instance_color(i, Color(
			rng.randf_range(0.72, 1.24),
			rng.randf_range(0.80, 1.22),
			rng.randf_range(0.68, 1.10)
		))

	var grass_mmi := MultiMeshInstance3D.new()
	grass_mmi.name = "ScatterShrubs"
	grass_mmi.multimesh = grass_mm
	grass_mmi.material_override = _make_foliage_wind_mat(base_g, tip_g, 1.75, 0.075, tip_g)
	grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(grass_mmi)

	# 3. Biome-matched GLB trees & secondary nature props (falling back to procedural MultiMesh)
	var tree_glb_rel := "props_and_units/prop_mountain_pine_tree.glb"
	var tree_min_h := 10.0
	var tree_max_h := 15.0
	match foliage_mode:
		"swamp_bayou":
			tree_glb_rel = "props_and_units/prop_bayou_cypress_tree.glb"
			tree_min_h = 10.0
			tree_max_h = 14.0
		"coastal_tropical":
			tree_glb_rel = "props_and_units/prop_coastal_palm_tree.glb"
			tree_min_h = 9.0
			tree_max_h = 13.0
		"northeast_midwest_appalachian":
			tree_glb_rel = "props_and_units/prop_autumn_oak_tree.glb"
			tree_min_h = 9.0
			tree_max_h = 13.0
		"desert_southwest":
			tree_glb_rel = "props_and_units/prop_desert_saguaro_cactus.glb"
			tree_min_h = 5.0
			tree_max_h = 8.0
		_:
			tree_glb_rel = "props_and_units/prop_mountain_pine_tree.glb"
			tree_min_h = 10.0
			tree_max_h = 15.0

	var tree_glb_count := _scatter_glb_batch(
		root, tree_glb_rel,
		22 if is_high else 10, tree_min_h, tree_max_h, 22.0, 195.0, pick_spot, rng,
		foliage_mode == "swamp_bayou", true, false
	)

	# Secondary biome nature GLBs (scattered whenever present on disk)
	if foliage_mode in ["swamp_bayou", "mountain_pnw", "northeast_midwest_appalachian"]:
		_scatter_glb_batch(
			root, "props_and_units/prop_mossy_fallen_log.glb",
			8 if is_high else 4, 1.8, 1.8, 22.0, 175.0, pick_spot, rng,
			foliage_mode == "swamp_bayou", true, false
		)
	if foliage_mode == "mountain_pnw" or state_code in ["HI", "WA", "OR", "AK"] or family == "hawaii_caldera":
		_scatter_glb_batch(
			root, "props_and_units/prop_volcanic_basalt_pillars.glb",
			6 if is_high else 3, 3.5, 5.5, 26.0, 195.0, pick_spot, rng,
			false, true, false
		)
	var mesa_glb_count := 0
	if foliage_mode == "desert_southwest":
		mesa_glb_count = _scatter_glb_batch(
			root, "props_and_units/prop_red_rock_mesa_arch.glb",
			5 if is_high else 2, 6.0, 9.0, 32.0, 200.0, pick_spot, rng,
			false, true, false
		)

	if tree_glb_count == 0 or (foliage_mode == "desert_southwest" and mesa_glb_count == 0):
		var trunk_mm := MultiMesh.new()
		trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
		trunk_mm.instance_count = tree_count

		var crown_mm := MultiMesh.new()
		crown_mm.transform_format = MultiMesh.TRANSFORM_3D
		crown_mm.use_colors = (foliage_mode != "desert_southwest")
		crown_mm.instance_count = tree_count

		var moss_mm: MultiMesh = null
		var tree_pack: Dictionary = {}
		var crown_wind_mat: ShaderMaterial = null
		var moss_wind_mat: ShaderMaterial = null

		match foliage_mode:
			"swamp_bayou":
				tree_pack = _create_cypress_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = _make_foliage_wind_mat(Color(0.11, 0.25, 0.12), Color(0.24, 0.42, 0.18), 1.1, 0.032, Color(0.22, 0.36, 0.14))
				moss_mm = MultiMesh.new()
				moss_mm.transform_format = MultiMesh.TRANSFORM_3D
				moss_mm.use_colors = true
				moss_mm.instance_count = tree_count
				moss_mm.mesh = tree_pack["moss"]
				moss_wind_mat = _make_foliage_wind_mat(Color(0.38, 0.44, 0.32), Color(0.54, 0.60, 0.46), 0.95, 0.10, Color(0.45, 0.50, 0.38))
			"coastal_tropical":
				tree_pack = _create_palm_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = _make_foliage_wind_mat(Color(0.14, 0.38, 0.15), Color(0.28, 0.56, 0.21), 1.55, 0.065, Color(0.28, 0.48, 0.16))
			"desert_southwest":
				tree_pack = _create_saguaro_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
			_:
				tree_pack = _create_multi_tier_pine_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = _make_foliage_wind_mat(Color(0.08, 0.22, 0.12), Color(0.17, 0.35, 0.19), 1.15, 0.028, Color(0.16, 0.30, 0.14))

		for i in range(tree_count):
			var sp: Vector3 = pick_spot.call(22.0, 220.0, foliage_mode == "swamp_bayou")
			var s := rng.randf_range(0.82, 1.52)
			var yaw := rng.randf() * TAU
			var lean_x := rng.randf_range(-0.07, 0.07)
			var lean_z := rng.randf_range(-0.07, 0.07)
			var tb := Basis().rotated(Vector3.UP, yaw).rotated(Vector3.RIGHT, lean_x).rotated(Vector3.FORWARD, lean_z).scaled(Vector3.ONE * s)
			var xf := Transform3D(tb, sp)
			trunk_mm.set_instance_transform(i, xf)

			if foliage_mode == "desert_southwest":
				var mesa_sp: Vector3 = pick_spot.call(26.0, 230.0, false)
				var ms := rng.randf_range(0.95, 2.35)
				var mb := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(ms, ms * rng.randf_range(0.85, 1.45), ms))
				crown_mm.set_instance_transform(i, Transform3D(mb, Vector3(mesa_sp.x, mesa_sp.y - 0.35, mesa_sp.z)))
			else:
				crown_mm.set_instance_transform(i, xf)
				crown_mm.set_instance_color(i, Color(
					rng.randf_range(0.82, 1.16),
					rng.randf_range(0.86, 1.18),
					rng.randf_range(0.80, 1.12)
				))
				if moss_mm != null:
					moss_mm.set_instance_transform(i, xf)
					moss_mm.set_instance_color(i, Color(
						rng.randf_range(0.85, 1.12),
						rng.randf_range(0.88, 1.12),
						rng.randf_range(0.82, 1.08)
					))

		if tree_glb_count == 0:
			var trunk_mmi := MultiMeshInstance3D.new()
			trunk_mmi.name = "ScatterTreeTrunks"
			trunk_mmi.multimesh = trunk_mm
			trunk_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(trunk_mmi)

		if tree_glb_count == 0 or (foliage_mode == "desert_southwest" and mesa_glb_count == 0):
			var crown_mmi := MultiMeshInstance3D.new()
			crown_mmi.name = "ScatterTreeCrowns"
			crown_mmi.multimesh = crown_mm
			if crown_wind_mat != null:
				crown_mmi.material_override = crown_wind_mat
			crown_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(crown_mmi)

		if moss_mm != null and tree_glb_count == 0:
			var moss_mmi := MultiMeshInstance3D.new()
			moss_mmi.name = "ScatterSpanishMoss"
			moss_mmi.multimesh = moss_mm
			moss_mmi.material_override = moss_wind_mat
			moss_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(moss_mmi)

	# 4. Roadside & Industrial cover GLB scatter (all biomes, weighted by state theme)
	var is_plains_midwest := state_code in ["KS", "NE", "IA", "IL", "IN", "OH", "MN", "ND", "SD", "OK", "TX", "MO", "WI"] or family in ["prairie_wind", "texas_plains"]
	var is_industrial := state_code in ["IL", "IN", "OH", "MI", "WI", "PA", "NY", "NJ", "MD"] or family == "great_lakes"
	var roadside_specs: Array[Dictionary] = [
		{"rel": "props_and_units/prop_shipping_container.glb", "h": 3.0, "n": (5 if is_industrial else 3) if is_high else 2},
		{"rel": "props_and_units/prop_rusted_pickup_truck.glb", "h": 2.2, "n": (4 if is_plains_midwest else 3) if is_high else 2},
		{"rel": "props_and_units/prop_concrete_highway_barrier.glb", "h": 1.2, "n": 6 if is_high else 3},
		{"rel": "props_and_units/prop_solar_generator_trailer.glb", "h": 3.2, "n": 3 if is_high else 1},
		{"rel": "props_and_units/prop_retro_highway_sign.glb", "h": 6.5, "n": (3 if is_plains_midwest or foliage_mode == "desert_southwest" else 2) if is_high else 1},
		{"rel": "props_and_units/prop_roadside_diner.glb", "h": 5.5, "n": 2 if is_plains_midwest or foliage_mode == "desert_southwest" else 1},
		{"rel": "props_and_units/prop_comms_relay_tower.glb", "h": 16.0, "n": 2 if is_high else 1},
	]
	for rspec in roadside_specs:
		var h_val: float = float(rspec["h"])
		_scatter_glb_batch(root, str(rspec["rel"]), int(rspec["n"]), h_val, h_val, 30.0, 170.0, pick_spot, rng, false, true, false)

	# 5. Weathered industrial concrete debris slabs
	var debris_mm := MultiMesh.new()
	debris_mm.transform_format = MultiMesh.TRANSFORM_3D
	debris_mm.instance_count = debris_count
	var debris_mesh := BoxMesh.new()
	debris_mesh.size = Vector3(1.15, 0.34, 0.68)
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.24, 0.26, 0.28)
	debris_mat.normal_enabled = true
	debris_mat.normal_texture = TERRAIN_NOR_TEX
	debris_mat.normal_scale = 0.5
	debris_mat.roughness_texture = TERRAIN_ROUGH_TEX
	debris_mat.roughness = 0.86
	debris_mat.metallic = 0.16
	debris_mesh.material = debris_mat
	debris_mm.mesh = debris_mesh

	for i in range(debris_count):
		var sp: Vector3 = pick_spot.call(20.0, 185.0, false)
		var s := rng.randf_range(0.65, 1.45)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.14, 0.14)).scaled(Vector3(s, s, s))
		debris_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y + 0.08 * s, sp.z)))

	var debris_mmi := MultiMeshInstance3D.new()
	debris_mmi.name = "ScatterDebris"
	debris_mmi.multimesh = debris_mm
	debris_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(debris_mmi)


static func _add_climbable_ladder(parent: Node3D, base_pos: Vector3, height: float, facing_yaw: float, rail_col: Color = Color(0.76, 0.62, 0.18)) -> void:
	var ladder := Node3D.new()
	ladder.name = "ClimbableLadder"
	ladder.position = base_pos
	ladder.rotation.y = facing_yaw
	parent.add_child(ladder)

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = rail_col
	rail_mat.metallic = 0.65
	rail_mat.roughness = 0.40

	var rung_mat := StandardMaterial3D.new()
	rung_mat.albedo_color = Color(0.84, 0.86, 0.90)
	rung_mat.metallic = 0.75
	rung_mat.roughness = 0.35

	for sx in [-0.42, 0.42]:
		var rail := MeshInstance3D.new()
		var rmesh := BoxMesh.new()
		rmesh.size = Vector3(0.08, height + 0.35, 0.08)
		rmesh.material = rail_mat
		rail.mesh = rmesh
		rail.position = Vector3(sx, (height + 0.35) * 0.5, 0.0)
		ladder.add_child(rail)

	var rung_step := 0.42
	var num_rungs := maxi(int(floor(height / rung_step)), 2)
	for r in range(1, num_rungs + 1):
		var ry := float(r) * rung_step
		if ry > height + 0.15:
			break
		var rung := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(0.84, 0.06, 0.06)
		rbm.material = rung_mat
		rung.mesh = rbm
		rung.position = Vector3(0.0, ry, 0.02)
		ladder.add_child(rung)

	var area := Area3D.new()
	area.name = "LadderClimbArea"
	area.add_to_group("climbable_ladder")
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	var cs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(1.35, height + 0.75, 1.25)
	cs.shape = bshape
	cs.position = Vector3(0.0, (height + 0.55) * 0.5, 0.42)
	area.add_child(cs)
	ladder.add_child(area)


static func _add_solid_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO, metallic: float = 0.2, roughness: float = 0.72) -> StaticBody3D:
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


static func _build_stacked_containers(parent: Node3D, hub_id: String, center_xz: Vector2, tiers: int, yaw: float, rng: RandomNumberGenerator) -> void:
	var ground_y := sample_terrain_height(center_xz.x, center_xz.y, hub_id) - _active_anchor_y
	var poi := Node3D.new()
	poi.name = "ClimbableContainerStack"
	poi.position = Vector3(center_xz.x, ground_y, center_xz.y)
	poi.rotation.y = yaw
	parent.add_child(poi)

	var palette: Array[Color] = [
		Color(0.22, 0.34, 0.46),
		Color(0.54, 0.26, 0.18),
		Color(0.26, 0.38, 0.28),
		Color(0.38, 0.32, 0.20),
	]
	var c_len := 6.4
	var c_h := 2.8
	var c_w := 2.7

	# Foundation skirt under tier 1 so slopes never expose gaps
	_add_solid_box(poi, Vector3(0.0, -1.2, 0.0), Vector3(c_len + 0.4, 2.4, c_w + 0.4), Color(0.20, 0.22, 0.24), Vector3.ZERO, 0.1, 0.9)

	for t in range(tiers):
		var col := palette[posmod(rng.randi() + t, palette.size())]
		var off_x := 0.0 if t == 0 else rng.randf_range(-0.6, 0.6)
		var off_z := 0.0 if t == 0 else rng.randf_range(-0.2, 0.2)
		var rot_y := 0.0 if t == 0 else rng.randf_range(-10.0, 10.0)
		var cy := float(t) * c_h + c_h * 0.5
		_add_solid_box(poi, Vector3(off_x, cy, off_z), Vector3(c_len, c_h, c_w), col, Vector3(0.0, rot_y, 0.0), 0.55, 0.52)

	# Angled steel ramp onto tier 1
	_add_solid_box(poi, Vector3(-c_len * 0.5 - 2.3, c_h * 0.48, 0.0), Vector3(5.6, 0.28, 2.2), Color(0.28, 0.31, 0.35), Vector3(0.0, 0.0, 26.0), 0.65, 0.45)

	# Climbable ladder up the front side to the top container roof
	var total_h := float(tiers) * c_h
	_add_climbable_ladder(poi, Vector3(1.2, 0.0, c_w * 0.5 + 0.16), total_h, 0.0)

	# Glowing Loot Crate atop the highest container
	var crate := LootCrateScript.new()
	crate.position = Vector3(0.0, total_h, 0.0)
	poi.add_child(crate)


static func _build_watchtower(parent: Node3D, hub_id: String, center_xz: Vector2, yaw: float, state_name: String) -> void:
	var ground_y := sample_terrain_height(center_xz.x, center_xz.y, hub_id) - _active_anchor_y
	var tower := Node3D.new()
	tower.name = "CommsWatchtower"
	tower.position = Vector3(center_xz.x, ground_y, center_xz.y)
	tower.rotation.y = yaw
	parent.add_child(tower)

	var deck_h := 8.8
	var half_w := 2.4
	var steel_col := Color(0.22, 0.25, 0.29)
	var deck_col := Color(0.18, 0.21, 0.25)

	# Foundation pad + 4 corner steel legs extending 2.5m below ground
	_add_solid_box(tower, Vector3(0.0, -1.0, 0.0), Vector3(6.2, 2.0, 6.2), Color(0.22, 0.23, 0.25), Vector3.ZERO, 0.1, 0.9)
	for lx in [-half_w, half_w]:
		for lz in [-half_w, half_w]:
			_add_solid_box(tower, Vector3(lx, deck_h * 0.5 - 0.8, lz), Vector3(0.36, deck_h + 1.6, 0.36), steel_col, Vector3.ZERO, 0.75, 0.42)

	# Mid-height structural framing beam
	_add_solid_box(tower, Vector3(0.0, deck_h * 0.48, -half_w), Vector3(half_w * 2.0, 0.28, 0.28), steel_col, Vector3.ZERO, 0.75, 0.42)
	_add_solid_box(tower, Vector3(-half_w, deck_h * 0.48, 0.0), Vector3(0.28, 0.28, half_w * 2.0), steel_col, Vector3.ZERO, 0.75, 0.42)
	_add_solid_box(tower, Vector3(half_w, deck_h * 0.48, 0.0), Vector3(0.28, 0.28, half_w * 2.0), steel_col, Vector3.ZERO, 0.75, 0.42)

	# Walkable upper steel platform deck
	_add_solid_box(tower, Vector3(0.0, deck_h, 0.0), Vector3(5.6, 0.34, 5.6), deck_col, Vector3.ZERO, 0.70, 0.45)

	# Safety railings (leaving front entry gap at +Z center for ladder arrival)
	_add_solid_box(tower, Vector3(0.0, deck_h + 0.65, -2.68), Vector3(5.4, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)
	_add_solid_box(tower, Vector3(-2.68, deck_h + 0.65, 0.0), Vector3(0.16, 1.0, 5.4), steel_col, Vector3.ZERO, 0.7, 0.45)
	_add_solid_box(tower, Vector3(2.68, deck_h + 0.65, 0.0), Vector3(0.16, 1.0, 5.4), steel_col, Vector3.ZERO, 0.7, 0.45)
	_add_solid_box(tower, Vector3(-1.75, deck_h + 0.65, 2.68), Vector3(1.8, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)
	_add_solid_box(tower, Vector3(1.75, deck_h + 0.65, 2.68), Vector3(1.8, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)

	# Comms antenna mast + beacon on rear corner
	_add_solid_box(tower, Vector3(-2.1, deck_h + 2.8, -2.1), Vector3(0.22, 4.8, 0.22), Color(0.55, 0.60, 0.66), Vector3.ZERO, 0.8, 0.3)
	_add_emissive_pillar(tower, Vector3(-2.1, deck_h + 5.4, -2.1), Color(1.0, 0.62, 0.16))

	# Climbable ladder up to the +Z gap
	_add_climbable_ladder(tower, Vector3(0.0, 0.0, 2.88), deck_h + 0.18, 0.0)

	# [E] Scan Sector radar terminal atop the watchtower
	var radar := WorldProps.create_radar_terminal(Vector3(0.0, deck_h + 0.17, -1.1), state_name)
	tower.add_child(radar)


static func _build_stepped_rock_outcrop(parent: Node3D, hub_id: String, center_xz: Vector2, rock_col: Color, yaw: float, rng: RandomNumberGenerator) -> void:
	var ground_y := sample_terrain_height(center_xz.x, center_xz.y, hub_id) - _active_anchor_y
	var outcrop := Node3D.new()
	outcrop.name = "SteppedRockOutcrop"
	outcrop.position = Vector3(center_xz.x, ground_y, center_xz.y)
	outcrop.rotation.y = yaw
	parent.add_child(outcrop)

	var steps := [
		{"pos": Vector3(-3.8, 0.2, 1.8), "sz": Vector3(4.2, 2.6, 3.8)},
		{"pos": Vector3(-1.4, 1.4, 0.8), "sz": Vector3(4.0, 3.4, 3.6)},
		{"pos": Vector3(1.2, 2.6, -0.4), "sz": Vector3(4.4, 4.2, 4.0)},
		{"pos": Vector3(3.4, 3.8, -1.6), "sz": Vector3(5.2, 5.2, 4.6)},
	]
	for idx in range(steps.size()):
		var st: Dictionary = steps[idx]
		var tint := rock_col.lightened(float(idx) * 0.04)
		_add_solid_box(outcrop, st["pos"], st["sz"], tint, Vector3(0.0, rng.randf_range(-8.0, 8.0), 0.0), 0.04, 0.94)

	var top_pos: Vector3 = steps[steps.size() - 1]["pos"]
	var top_sz: Vector3 = steps[steps.size() - 1]["sz"]
	var crate := LootCrateScript.new()
	crate.position = Vector3(top_pos.x, top_pos.y + top_sz.y * 0.5, top_pos.z)
	outcrop.add_child(crate)


static func _build_broken_overpass(parent: Node3D, hub_id: String, center_xz: Vector2, yaw: float) -> void:
	var ground_y := sample_terrain_height(center_xz.x, center_xz.y, hub_id) - _active_anchor_y
	var overpass := Node3D.new()
	overpass.name = "BrokenHighwayOverpass"
	overpass.position = Vector3(center_xz.x, ground_y, center_xz.y)
	overpass.rotation.y = yaw
	parent.add_child(overpass)

	var concrete := Color(0.36, 0.37, 0.38)
	var barrier_col := Color(0.45, 0.46, 0.44)
	var deck_h := 5.6

	# Concrete support piers (sunk below ground)
	for px in [-7.5, 5.5]:
		_add_solid_box(overpass, Vector3(px, deck_h * 0.5 - 1.0, 0.0), Vector3(2.2, deck_h + 2.0, 4.6), concrete, Vector3.ZERO, 0.05, 0.90)

	# Elevated highway deck + jersey barriers
	_add_solid_box(overpass, Vector3(-1.0, deck_h, 0.0), Vector3(21.0, 0.9, 6.4), concrete, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)
	_add_solid_box(overpass, Vector3(-1.0, deck_h + 0.85, -2.9), Vector3(20.5, 0.9, 0.5), barrier_col, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)
	_add_solid_box(overpass, Vector3(-1.0, deck_h + 0.85, 2.9), Vector3(20.5, 0.9, 0.5), barrier_col, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)

	# Collapsed sloped ramp section + climbable concrete rubble blocks on the other end
	_add_solid_box(overpass, Vector3(-13.8, deck_h * 0.46, 0.0), Vector3(11.5, 0.8, 5.8), concrete, Vector3(0.0, 0.0, 24.0), 0.05, 0.90)
	_add_solid_box(overpass, Vector3(10.8, 1.2, 1.1), Vector3(3.0, 2.8, 2.8), barrier_col, Vector3(4.0, 15.0, -3.0), 0.05, 0.92)
	_add_solid_box(overpass, Vector3(9.6, 2.8, -0.8), Vector3(2.8, 3.2, 2.6), concrete, Vector3(-5.0, -12.0, 4.0), 0.05, 0.92)


static func _build_climbable_structures(root: Node3D, hub_id: String, geo: Dictionary, rock_col: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 4242
	var state_name := str(geo.get("state_code", hub_id))
	var state_code := state_name.to_upper()
	var family := get_state_terrain_family(hub_id)
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))
	var is_plains_midwest := state_code in ["KS", "NE", "IA", "IL", "IN", "OH", "MN", "ND", "SD", "OK", "TX", "MO", "WI"] or family in ["prairie_wind", "texas_plains"]

	# 8 climbable POIs distributed around 8 angular sectors (45deg apart)
	var poi_types: Array[String] = [
		"containers_2", "watchtower", "rock_outcrop", "containers_3",
		"overpass", "watchtower", "water_tower", "grain_silo" if is_plains_midwest else "rock_outcrop",
	]
	for i in range(poi_types.size()):
		var base_ang := (TAU * float(i)) / float(poi_types.size()) + rng.randf_range(-0.22, 0.22)
		var radius := rng.randf_range(44.0, 148.0)
		var candidate := Vector2(cos(base_ang) * radius, sin(base_ang) * radius)
		for _step in range(8):
			if _is_clear_of_landmarks(candidate.x, candidate.y, geo, 24.0):
				var wy := sample_terrain_height(candidate.x, candidate.y, hub_id) - _active_anchor_y
				if not has_water or wy >= water_level + 0.35:
					break
			base_ang += 0.35
			radius = clampf(radius + 14.0, 38.0, 175.0)
			candidate = Vector2(cos(base_ang) * radius, sin(base_ang) * radius)

		var yaw := rng.randf() * TAU
		var yaw_deg := rad_to_deg(yaw)
		var gy := sample_terrain_height(candidate.x, candidate.y, hub_id) - _active_anchor_y
		var wpos := Vector3(candidate.x, gy, candidate.y)
		match poi_types[i]:
			"containers_2":
				_build_stacked_containers(root, hub_id, candidate, 2, yaw, rng)
			"containers_3":
				_build_stacked_containers(root, hub_id, candidate, 3, yaw, rng)
			"watchtower":
				var tower_glb := _try_spawn_world_glb(
					root, ["props_and_units/prop_steel_watchtower.glb"], wpos, 12.0, yaw_deg, true, true
				)
				if tower_glb == null:
					_build_watchtower(root, hub_id, candidate, yaw, state_name)
				else:
					var radar := WorldProps.create_radar_terminal(Vector3(0.0, 9.6, 0.0), state_name)
					tower_glb.add_child(radar)
			"water_tower":
				var wt_glb := _try_spawn_world_glb(
					root, ["props_and_units/prop_water_tower.glb"], wpos, 15.0, yaw_deg, true, true
				)
				if wt_glb == null:
					_build_stacked_containers(root, hub_id, candidate, 2, yaw, rng)
			"grain_silo":
				var silo_glb := _try_spawn_world_glb(
					root, ["props_and_units/prop_corrugated_grain_silo.glb"], wpos, 11.0, yaw_deg, true, true
				)
				if silo_glb == null:
					_build_stepped_rock_outcrop(root, hub_id, candidate, rock_col, yaw, rng)
			"rock_outcrop":
				_build_stepped_rock_outcrop(root, hub_id, candidate, rock_col, yaw, rng)
			"overpass":
				_build_broken_overpass(root, hub_id, candidate, yaw)

	# Extra Plains/Midwest grain silo if present on disk
	if is_plains_midwest and not _find_existing_world_glb(["props_and_units/prop_corrugated_grain_silo.glb"]).is_empty():
		var sang := rng.randf() * TAU
		var srad := rng.randf_range(58.0, 145.0)
		var sc := Vector2(cos(sang) * srad, sin(sang) * srad)
		if _is_clear_of_landmarks(sc.x, sc.y, geo, 24.0):
			var sy := sample_terrain_height(sc.x, sc.y, hub_id) - _active_anchor_y
			_try_spawn_world_glb(root, ["props_and_units/prop_corrugated_grain_silo.glb"], Vector3(sc.x, sy, sc.y), 11.0, rng.randf() * 360.0, true, true)


static func _build_interactive_props(root: Node3D, hub_id: String, geo: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 90210
	var state_name := str(geo.get("state_code", hub_id))
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))

	var snap_ground := func(min_r: float, max_r: float) -> Vector3:
		for _try in range(14):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(min_r, max_r)
			var wx := cos(ang) * rad
			var wz := sin(ang) * rad
			if not _is_clear_of_landmarks(wx, wz, geo, 13.0):
				continue
			var wy := sample_terrain_height(wx, wz, hub_id) - _active_anchor_y
			if has_water and wy < water_level + 0.1:
				continue
			return Vector3(wx, wy, wz)
		var fang := rng.randf() * TAU
		var frad := rng.randf_range(min_r, max_r)
		var fx := cos(fang) * frad
		var fz := sin(fang) * frad
		return Vector3(fx, sample_terrain_height(fx, fz, hub_id) - _active_anchor_y, fz)

	# 1. Near-hub Recharge Station & Data Terminal + Jump Pad & Barrel pair so player sees them immediately
	var hub_station_pos := Vector3(-11.5, sample_terrain_height(-11.5, -9.0, hub_id) - _active_anchor_y, -9.0)
	root.add_child(WorldProps.create_recharge_station(hub_station_pos))

	var hub_terminal_pos := Vector3(-9.5, sample_terrain_height(-9.5, 8.5, hub_id) - _active_anchor_y, 8.5)
	var hub_term := WorldProps.create_data_terminal(hub_terminal_pos, state_name, 0)
	hub_term.rotation.y = deg_to_rad(135.0)
	root.add_child(hub_term)

	var hub_pad_pos := Vector3(13.5, sample_terrain_height(13.5, -8.5, hub_id) - _active_anchor_y, -8.5)
	root.add_child(WorldProps.create_jump_pad(hub_pad_pos, 19.2))

	# Wilderness Recharge Station
	root.add_child(WorldProps.create_recharge_station(snap_ground.call(52.0, 135.0)))

	# 2. Explosive Plasma Barrels (3 pairs = 6 barrels so shooting one chains!)
	for p_idx in range(3):
		var base_p: Vector3 = snap_ground.call(22.0 if p_idx == 0 else 40.0, 145.0)
		root.add_child(WorldProps.create_barrel(base_p))
		var p2 := Vector3(base_p.x + 2.4, sample_terrain_height(base_p.x + 2.4, base_p.z + 1.2, hub_id) - _active_anchor_y, base_p.z + 1.2)
		root.add_child(WorldProps.create_barrel(p2))

	# 3. 3 more Repulsor Jump Pads near structures/cliffs
	for _j in range(3):
		root.add_child(WorldProps.create_jump_pad(snap_ground.call(36.0, 142.0), 19.2))

	# 4. 3 more Hackable Data Terminals
	for t_idx in range(1, 4):
		var dt := WorldProps.create_data_terminal(snap_ground.call(28.0, 150.0), state_name, t_idx + hub_id.length())
		dt.rotation.y = rng.randf() * TAU
		root.add_child(dt)

	# 5. 5 Salvage Scrap Piles
	for s_idx in range(5):
		var sp := WorldProps.create_salvage_pile(snap_ground.call(22.0, 155.0), s_idx + hub_id.length())
		sp.rotation.y = rng.randf() * TAU
		root.add_child(sp)

	# 6. 2 Extra Wilderness Loot Crates
	for c_idx in range(2):
		var crate := LootCrateScript.new()
		crate.name = "WildernessLootCrate_%d" % c_idx
		crate.position = snap_ground.call(45.0, 165.0)
		crate.rotation.y = rng.randf() * TAU
		root.add_child(crate)


static func build_hub_set_piece(parent: Node3D, hub_id: String, anchor_y: float = 0.0) -> Dictionary:
	var root := Node3D.new()
	root.name = "StateSetPiece_%s" % hub_id
	root.position = Vector3(0.0, anchor_y, 0.0)
	parent.add_child(root)

	var geo := get_state_geography(hub_id)
	_active_geo = geo
	_active_anchor_y = anchor_y

	# Walkable 3D ArrayMesh heightmap terrain (skipped only for nyc_spire flat hero core)
	var terrain_mesh: MeshInstance3D = null
	var family := get_state_terrain_family(hub_id)
	var has_terrain_water := bool(geo.get("has_water", false))
	if not geo.is_empty() and str(geo.get("landmark_type", "")) != "nyc_hero":
		terrain_mesh = _build_heightmap_terrain(root, hub_id, geo)
		if has_terrain_water:
			var wl := float(geo.get("water_level", -0.5))
			_add_water_plane(root, Vector3(0.0, wl, 0.0), Vector2(TERRAIN_SIZE, TERRAIN_SIZE), Color(0.08, 0.42, 0.62, 0.78), family, hub_id)

	# Interactive Landmark Console (E prompt) + optional .glb landmark hot-swap
	var landmark_id := str(geo.get("landmark_id", ""))
	var landmark_glb := resolve_landmark_model(landmark_id, hub_id, Vector2(0.0, -38.0))
	if landmark_glb != null:
		root.add_child(landmark_glb)
	var landmark_console := attach_landmark_console(root, hub_id, Vector2(4.0, -14.0))

	# Stylized sci-fi Tactical Drop Pad (matte octagonal deck + markings + corner beacons)
	var pad := _build_tactical_drop_pad()
	root.add_child(pad)

	var theme_info := get_state_theme(hub_id)
	var atmosphere := BiomeAtmosphereControllerScript.new()
	atmosphere.name = "BiomeAtmosphereController"
	root.add_child(atmosphere)
	atmosphere.setup(hub_id, family, theme_info)
	match family:
		"florida_bay":
			_build_florida_coast(root, hub_id == "tampa_bay_node")
		"alaska_fjord":
			_build_alaska_fjord(root)
		"hawaii_caldera":
			_build_hawaii_caldera(root)
		"rockies_snow":
			_build_rockies(root)
		"pacific_nw":
			_build_pacific_nw(root)
		"red_rock_canyon", "desert_neon":
			_build_desert_canyon(root, family == "desert_neon")
		"california_coast":
			_build_california_coast(root)
		"great_lakes":
			_build_great_lakes_skyline(root)
		"texas_plains":
			_build_texas_plains(root)
		"bayou_swamp":
			_build_bayou_swamp(root)
		"prairie_wind":
			_build_prairie_wind(root)
		"new_england_lighthouse":
			_build_new_england_lighthouse(root)
		"new_england_coast", "atlantic_coast":
			_build_new_england_harbor(root)
		"appalachian_ridge":
			_build_appalachian_ridge(root)
		"piedmont_skyline":
			_build_capitol_plaza(root)
		"nyc_hero":
			pass
		_:
			_build_prairie_wind(root)

	var gov_pos := Vector3(0.0, anchor_y + DROP_PAD_TOP_Y, -4.2)
	var lm_type := str(geo.get("landmark_type", ""))
	var lm_name := str(geo.get("landmark_name", ""))
	var lm_id := str(geo.get("landmark_id", ""))
	var lm_xz := Vector2(0.0, -48.0)
	var lm_y := sample_terrain_height(lm_xz.x, lm_xz.y, hub_id) - anchor_y
	var lm_pos := Vector3(lm_xz.x, lm_y, lm_xz.y)

	var state_code := str(geo.get("state_code", "")).to_lower()
	var landmarks_list: Array = []
	var raw_lms: Variant = geo.get("landmarks", [])
	if raw_lms is Array and not (raw_lms as Array).is_empty():
		landmarks_list = raw_lms as Array
	elif not lm_id.is_empty():
		landmarks_list = [{"landmark_id": lm_id, "landmark_name": lm_name, "landmark_type": lm_type, "offset": [0.0, -48.0]}]

	var scheme_prop: Node3D = null
	var landmark_positions: Array[Dictionary] = []
	for idx in range(landmarks_list.size()):
		var lm_entry: Dictionary = landmarks_list[idx] if landmarks_list[idx] is Dictionary else {}
		var entry_id := str(lm_entry.get("landmark_id", lm_id))
		var entry_name := str(lm_entry.get("landmark_name", lm_name))
		var entry_type := str(lm_entry.get("landmark_type", lm_type))
		var entry_off: Variant = lm_entry.get("offset", [0.0, -48.0])
		var exz := Vector2(0.0, -48.0)
		if entry_off is Array and (entry_off as Array).size() >= 2:
			exz = Vector2(float(entry_off[0]), float(entry_off[1]))
		var ey := sample_terrain_height(exz.x, exz.y, hub_id) - anchor_y
		var epos := Vector3(exz.x, ey, exz.y)
		var entry_mission_id := "side_%s_%s" % [state_code, entry_id] if not state_code.is_empty() else ""

		if idx > 0:
			var extra_glb := resolve_landmark_model(entry_id, hub_id, exz)
			if extra_glb != null:
				root.add_child(extra_glb)
			else:
				_build_signature_landmark(root, entry_type, epos)
			attach_landmark_console(root, hub_id, exz + Vector2(4.0, 10.0), entry_id, entry_mission_id)
		else:
			lm_pos = epos
			if hub_id == "st_louis_arch_gate" or hub_id == "st_louis_gateway_node" or entry_type == "gateway_arch":
				_build_gateway_arch(root, epos)
			elif entry_type == "red_rock_arch":
				_build_red_rock_arch(root, epos)
			elif not entry_type.is_empty() and entry_type != "nyc_hero":
				_build_signature_landmark(root, entry_type, epos)

		if not entry_name.is_empty() and entry_type != "nyc_hero":
			_add_landmark_plaque(root, epos + Vector3(0.0, 9.5, 6.0), entry_id, entry_name)
			_spawn_side_mission_terminal(root, hub_id, epos + Vector3(6.0, 0.0, 12.0), entry_name)
			var ep := build_scheme_prop(root, hub_id, epos, "", entry_id, entry_mission_id)
			if idx == 0:
				scheme_prop = ep

		landmark_positions.append({
			"landmark_id": entry_id,
			"landmark_name": entry_name,
			"mission_id": entry_mission_id,
			"position": epos + Vector3(0.0, anchor_y, 0.0),
		})

	var encounter_props := _scatter_encounter_props(root, hub_id, anchor_y, geo)
	_spawn_biome_buildings_and_outposts(root, hub_id, geo, family)

	# Walk-in Surface Outposts (1-2 per state) & Enterable Cave/Vault entrance
	var outpost_script := load("res://core/world/enterable_building.gd") as Script
	if outpost_script != null:
		var outpost_spots: Array[Dictionary] = [
			{"xz": Vector2(-24.0, 12.0), "yaw": 35.0, "accent": Color(0.18, 0.90, 1.0)},
			{"xz": Vector2(26.0, 14.0), "yaw": -40.0, "accent": Color(1.0, 0.62, 0.16)},
		]
		var outpost_count := 1 if family == "nyc_hero" else 2
		for oi in range(outpost_count):
			var sp: Dictionary = outpost_spots[oi]
			var oxz: Vector2 = sp["xz"]
			if _is_clear_of_landmarks(oxz.x, oxz.y, geo, 14.0):
				var oy := sample_terrain_height(oxz.x, oxz.y, hub_id) - anchor_y
				var building := outpost_script.new() as Node3D
				if building != null:
					building.name = "WalkInOutpost_%d" % oi
					building.set("hub_id", hub_id)
					building.set("accent_color", sp["accent"])
					building.position = Vector3(oxz.x, oy, oxz.y)
					building.rotation_degrees.y = float(sp["yaw"])
					root.add_child(building)

	var cave_script := load("res://core/world/cave_dungeon.gd") as Script
	if cave_script != null:
		var cxz := Vector2(28.0, -24.0)
		if not _is_clear_of_landmarks(cxz.x, cxz.y, geo, 12.0):
			cxz = Vector2(-32.0, -18.0)
		var cy := sample_terrain_height(cxz.x, cxz.y, hub_id) - anchor_y
		var cave := cave_script.new() as Node3D
		if cave != null:
			cave.name = "CaveEntrance_%s" % hub_id
			cave.set("hub_id", hub_id)
			cave.set("is_vault", family in ["nyc_hero", "great_lakes", "piedmont_skyline", "desert_neon", "texas_plains"])
			cave.position = Vector3(cxz.x, cy, cxz.y)
			cave.rotation_degrees.y = -32.0
			root.add_child(cave)

	var zones := {
		"outpost": Vector3(0.0, sample_terrain_height(0.0, -28.0, hub_id), -28.0),
		"relays": [
			Vector3(-22.0, sample_terrain_height(-22.0, -24.0, hub_id), -24.0),
			Vector3(0.0, sample_terrain_height(0.0, -38.0, hub_id), -38.0),
			Vector3(24.0, sample_terrain_height(24.0, -22.0, hub_id), -22.0),
		],
		"convoy_start": Vector3(-34.0, sample_terrain_height(-34.0, -26.0, hub_id) + 0.5, -26.0),
		"convoy_end": Vector3(34.0, sample_terrain_height(34.0, -26.0, hub_id) + 0.5, -26.0),
		"boss_arena": Vector3(0.0, sample_terrain_height(0.0, -34.0, hub_id), -34.0),
		"landmark": lm_pos + Vector3(0.0, anchor_y, 0.0),
	}

	return {
		"root": root,
		"governor_pos": gov_pos,
		"zones": zones,
		"theme": theme_info,
		"terrain_family": family,
		"terrain_mesh": terrain_mesh,
		"atmosphere_controller": atmosphere,
		"encounter_props": encounter_props,
		"geography": geo,
		"landmark_id": lm_id,
		"landmark_name": lm_name,
		"landmarks": landmark_positions,
		"scheme_prop": scheme_prop,
	}


static func _scatter_encounter_props(root: Node3D, hub_id: String, anchor_y: float, geo: Dictionary) -> Dictionary:
	var placed: Array[Vector2] = []
	var terminals: Array[Node3D] = []
	var jump_pads: Array[Node3D] = []
	var caches: Array[Node3D] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hub_id.hash()) ^ 0x5EEDBEEF

	var has_water := bool(geo.get("has_water", false))
	var water_level := float(geo.get("water_level", -0.5))
	var min_radius := PLATEAU_OUTER_RADIUS + 4.0
	var max_radius := 96.0

	var specs := [
		{"kind": "terminal", "count": rng.randi_range(2, 3), "script": HackableTerminalScript, "prefix": "HackableTerminal", "target": terminals},
		{"kind": "jump_pad", "count": rng.randi_range(2, 3), "script": JumpPadScript, "prefix": "JumpPad", "target": jump_pads},
		{"kind": "cache", "count": rng.randi_range(2, 3), "script": SupplyCacheScript, "prefix": "SupplyCache", "target": caches},
	]

	for spec in specs:
		var count: int = int(spec["count"])
		var prop_script: GDScript = spec["script"] as GDScript
		var prefix: String = str(spec["prefix"])
		var target_list: Array = spec["target"] as Array
		for i in range(count):
			var chosen := Vector2.ZERO
			var found := false
			for _attempt in range(28):
				var angle := rng.randf_range(0.0, TAU)
				var radius := rng.randf_range(min_radius, max_radius)
				var cand := Vector2(cos(angle) * radius, sin(angle) * radius)
				var y_local := sample_terrain_height(cand.x, cand.y, hub_id) - anchor_y
				if has_water and y_local < water_level + 0.35:
					continue
				var too_close := false
				for prev in placed:
					if prev.distance_to(cand) < 10.5:
						too_close = true
						break
				if not too_close:
					chosen = cand
					found = true
					break
			if not found:
				var fallback_angle := TAU * float(placed.size()) / 9.0
				chosen = Vector2(cos(fallback_angle) * (min_radius + 8.0), sin(fallback_angle) * (min_radius + 8.0))
			placed.append(chosen)
			var y_ground := sample_terrain_height(chosen.x, chosen.y, hub_id) - anchor_y
			var node := prop_script.new() as Node3D
			node.name = "%s_%d" % [prefix, i]
			node.position = Vector3(chosen.x, y_ground, chosen.y)
			node.rotation.y = rng.randf_range(0.0, TAU)
			root.add_child(node)
			target_list.append(node)

	return {
		"terminals": terminals,
		"jump_pads": jump_pads,
		"supply_caches": caches,
	}


static func _get_scheme_prop_type(hub_id: String, landmark_id: String = "") -> String:
	var sm_path := "res://packs/base_campaign/data/side_missions.json"
	if not FileAccess.file_exists(sm_path):
		return "energy_beam"
	var f := FileAccess.open(sm_path, FileAccess.READ)
	if f == null:
		return "energy_beam"
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return "energy_beam"
	var rid := USWorldMap.resolve_hub_id(hub_id)
	for entry in (parsed as Dictionary).get("side_missions", []):
		if entry is Dictionary:
			var ed := entry as Dictionary
			if not landmark_id.is_empty() and str(ed.get("landmark_id", "")) == landmark_id:
				return str(ed.get("scheme_prop_type", "energy_beam"))
			var ehid := str(ed.get("hub_id", ""))
			if landmark_id.is_empty() and (ehid == hub_id or ehid == rid):
				return str(ed.get("scheme_prop_type", "energy_beam"))
	return "energy_beam"


static func build_scheme_prop(parent: Node3D, hub_id: String, pos: Vector3, prop_type: String = "", landmark_id: String = "", mission_id: String = "") -> Node3D:
	var resolved_type := prop_type if not prop_type.is_empty() else _get_scheme_prop_type(hub_id, landmark_id)
	var prop := Node3D.new()
	prop.name = "SchemeProp_%s" % (landmark_id if not landmark_id.is_empty() else hub_id)
	prop.position = pos
	prop.set_meta("scheme_prop_type", resolved_type)
	prop.set_meta("hub_id", hub_id)
	if not landmark_id.is_empty():
		prop.set_meta("landmark_id", landmark_id)
	if not mission_id.is_empty():
		prop.set_meta("mission_id", mission_id)
	prop.add_to_group("scheme_props")

	var col := Color(0.72, 0.20, 1.0)
	match resolved_type:
		"wormhole_portal":
			col = Color(0.65, 0.18, 1.0)
			var disc := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 4.2
			torus.outer_radius = 5.4
			var mat := StandardMaterial3D.new()
			mat.albedo_color = col
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 3.2
			torus.material = mat
			disc.mesh = torus
			disc.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			disc.position = Vector3(0.0, 6.2, 0.0)
			prop.add_child(disc)
		"ewaste_dump":
			col = Color(0.32, 1.0, 0.18)
			for i in range(3):
				_add_emissive_box(prop, Vector3(float(i - 1) * 2.8, 0.9, 2.2), Vector3(1.8, 1.6, 1.6), col)
		"laser_chisel":
			col = Color(1.0, 0.16, 0.22)
			_add_emissive_cylinder(prop, Vector3(0.0, 5.0, 3.0), 0.22, 10.0, col)
		"geyser_cap":
			col = Color(1.0, 0.56, 0.12)
			_add_emissive_cylinder(prop, Vector3(0.0, 2.2, 0.0), 1.4, 2.4, col)
		"heat_sink":
			col = Color(1.0, 0.38, 0.08)
			for i in range(3):
				_add_emissive_box(prop, Vector3(float(i - 1) * 1.4, 4.0, 0.0), Vector3(0.45, 7.5, 2.6), col)
		"rocket_thrusters":
			col = Color(1.0, 0.68, 0.14)
			for i in range(2):
				_add_emissive_cylinder(prop, Vector3((float(i) * 2.0 - 1.0) * 1.8, 1.8, 0.0), 0.85, 3.6, col)
		"sonic_ring":
			col = Color(0.16, 0.90, 1.0)
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 4.6
			torus.outer_radius = 5.1
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = col
			rmat.emission_enabled = true
			rmat.emission = col
			rmat.emission_energy_multiplier = 2.6
			torus.material = rmat
			ring.mesh = torus
			ring.position = Vector3(0.0, 4.5, 0.0)
			prop.add_child(ring)
		"tesla_coil":
			col = Color(0.32, 0.72, 1.0)
			_add_emissive_cylinder(prop, Vector3(0.0, 5.2, 0.0), 0.35, 9.5, col)
		"liquid_cooling":
			col = Color(0.12, 0.88, 0.96)
			for i in range(2):
				_add_emissive_cylinder(prop, Vector3((float(i) * 2.0 - 1.0) * 2.6, 2.4, 2.0), 0.55, 4.8, col)
		"plasma_reactor":
			col = Color(1.0, 0.82, 0.12)
			_add_emissive_cylinder(prop, Vector3(0.0, 3.2, 0.0), 1.8, 5.0, col)
		_:
			col = Color(1.0, 0.25, 0.78)
			_add_emissive_cylinder(prop, Vector3(0.0, 6.0, 0.0), 0.45, 12.0, col)

	parent.add_child(prop)
	return prop


static func destroy_scheme_prop(prop: Node3D) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	var parent := prop.get_parent() as Node3D
	if parent != null:
		var burst := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 2.6
		sph.height = 5.2
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.9, 0.35, 0.65)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.85, 0.25)
		mat.emission_energy_multiplier = 3.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sph.material = mat
		burst.mesh = sph
		burst.position = prop.position + Vector3(0.0, 3.0, 0.0)
		parent.add_child(burst)
		burst.queue_free()
	prop.visible = false
	prop.queue_free()


static func _add_emissive_box(parent: Node3D, pos: Vector3, size: Vector3, col: Color) -> void:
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


static func _add_emissive_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, col: Color) -> void:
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


static func _add_landmark_plaque(parent: Node3D, pos: Vector3, lm_id: String, lm_name: String) -> void:
	var plaque := Label3D.new()
	plaque.name = "LandmarkPlaque_%s" % lm_id
	plaque.text = "★ %s" % lm_name.to_upper()
	plaque.position = pos
	plaque.modulate = Color(1.0, 0.82, 0.28)
	plaque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plaque.font_size = 36
	parent.add_child(plaque)


static func _spawn_side_mission_terminal(parent: Node3D, hub_id: String, pos: Vector3, lm_name: String) -> Node3D:
	var term := Node3D.new()
	term.name = "SideMissionTerminal_%s" % hub_id
	var ground_y := sample_terrain_height(pos.x, pos.z, hub_id) - _active_anchor_y
	term.position = Vector3(pos.x, ground_y, pos.z)
	term.set_meta("side_mission_hub_id", hub_id)
	term.add_to_group("side_mission_terminals")

	_add_box(term, Vector3(0.0, 1.1, 0.0), Vector3(1.1, 2.2, 0.7), Color(0.22, 0.18, 0.12), true)
	var amber := Color(1.0, 0.68, 0.12)
	var glow := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(0.85, 0.9, 0.18)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = amber
	gmat.emission_enabled = true
	gmat.emission = amber
	gmat.emission_energy_multiplier = 2.8
	gbox.material = gmat
	glow.mesh = gbox
	glow.position = Vector3(0.0, 1.45, 0.36)
	term.add_child(glow)

	var lbl := Label3D.new()
	lbl.text = "[E] LANDMARK SIDE MISSION\n%s" % lm_name.to_upper()
	lbl.position = Vector3(0.0, 3.0, 0.0)
	lbl.modulate = amber
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24
	term.add_child(lbl)

	parent.add_child(term)
	return term


static func _make_weathered_steel_mat(col: Color = Color(0.14, 0.16, 0.19), metallic: float = 0.72, roughness: float = 0.46) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	mat.normal_enabled = true
	mat.normal_texture = TERRAIN_NOR_TEX
	mat.normal_scale = 0.35
	mat.roughness_texture = TERRAIN_ROUGH_TEX
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
	return mat


static func _make_pbr_concrete_mat(col: Color = Color(0.26, 0.27, 0.29), roughness: float = 0.88) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.albedo_texture = TERRAIN_DIFF_TEX
	mat.normal_enabled = true
	mat.normal_texture = TERRAIN_NOR_TEX
	mat.normal_scale = 0.65
	mat.roughness_texture = TERRAIN_ROUGH_TEX
	mat.roughness = roughness
	mat.metallic = 0.06
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	return mat


static func _make_urban_facade_mat(neon_col: Color, concrete_col: Color = Color(0.08, 0.10, 0.14), window_density: float = 10.0) -> ShaderMaterial:
	var fmat := ShaderMaterial.new()
	fmat.shader = URBAN_FACADE_SHADER
	fmat.set_shader_parameter("concrete_color", concrete_col)
	fmat.set_shader_parameter("grime_color", Color(0.04, 0.04, 0.06, 1.0))
	fmat.set_shader_parameter("window_color", Color(1.0, 0.72, 0.36, 1.0))
	fmat.set_shader_parameter("neon_color", neon_col)
	fmat.set_shader_parameter("window_density", window_density)
	fmat.set_shader_parameter("emissive_strength", 2.2)
	return fmat


static func _add_mesh_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true) -> MeshInstance3D:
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


static func _spawn_biome_buildings_and_outposts(root: Node3D, hub_id: String, geo: Dictionary, family: String) -> void:
	var state_code := str(geo.get("state_code", "")).to_upper()
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 7711
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))

	var pick_bldg_pos := func(min_r: float, max_r: float) -> Vector3:
		for _attempt in range(18):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(min_r, max_r)
			var wx := cos(ang) * rad
			var wz := sin(ang) * rad
			if not _is_clear_of_landmarks(wx, wz, geo, 22.0):
				continue
			var wy := sample_terrain_height(wx, wz, hub_id) - _active_anchor_y
			if has_water and wy < water_level + 0.35:
				continue
			return Vector3(wx, wy, wz)
		return Vector3.INF

	# Megacorp Outpost / Relay Base bunkers across all states
	if not _find_existing_world_glb(["buildings/bldg_megacorp_bunker.glb"]).is_empty():
		var bunker_spots: Array[Vector2] = [Vector2(-24.0, -24.0), Vector2(26.0, -22.0)]
		for idx in range(bunker_spots.size()):
			var bxz := bunker_spots[idx]
			if not _is_clear_of_landmarks(bxz.x, bxz.y, geo, 18.0):
				var alt: Vector3 = pick_bldg_pos.call(36.0, 92.0)
				if alt == Vector3.INF:
					continue
				bxz = Vector2(alt.x, alt.z)
			var by := sample_terrain_height(bxz.x, bxz.y, hub_id) - _active_anchor_y
			_try_spawn_world_glb(root, ["buildings/bldg_megacorp_bunker.glb"], Vector3(bxz.x, by, bxz.y), 7.0, 180.0 + float(idx) * 35.0, true, false)

	# Desert / Southwest / Texas / Plains gas stations
	if state_code in ["AZ", "NM", "NV", "UT", "TX", "OK", "KS", "NE", "SD", "ND"] or family in ["red_rock_canyon", "desert_neon", "texas_plains", "prairie_wind"]:
		if not _find_existing_world_glb(["buildings/bldg_desert_gas_station.glb"]).is_empty():
			var gp: Vector3 = pick_bldg_pos.call(34.0, 96.0)
			if gp != Vector3.INF:
				_try_spawn_world_glb(root, ["buildings/bldg_desert_gas_station.glb"], gp, 6.5, rng.randf() * 360.0, true, false)

	# Rockies / Appalachia / PNW / Alaska ranger cabins
	if state_code in ["CO", "WY", "MT", "ID", "WA", "OR", "AK", "WV", "VA", "NC", "TN", "KY", "VT", "NH", "ME", "PA"] or family in ["rockies_snow", "appalachian_ridge", "pacific_nw", "alaska_fjord"]:
		if not _find_existing_world_glb(["buildings/bldg_mountain_ranger_cabin.glb"]).is_empty():
			var cp: Vector3 = pick_bldg_pos.call(34.0, 96.0)
			if cp != Vector3.INF:
				_try_spawn_world_glb(root, ["buildings/bldg_mountain_ranger_cabin.glb"], cp, 6.5, rng.randf() * 360.0, true, false)

	# Great Lakes / Rust Belt / industrial warehouses
	if state_code in ["IL", "IN", "OH", "MI", "WI", "MN", "PA", "NY", "NJ", "MD", "MO", "IA", "AL"] or family == "great_lakes":
		if not _find_existing_world_glb(["buildings/bldg_industrial_warehouse.glb"]).is_empty():
			var wp: Vector3 = pick_bldg_pos.call(42.0, 118.0)
			if wp != Vector3.INF:
				_try_spawn_world_glb(root, ["buildings/bldg_industrial_warehouse.glb"], wp, 9.5, rng.randf() * 360.0, true, false)

	# Urban skyline Megacorp skyscrapers (for skyline states not already populated by _build_great_lakes_skyline)
	if family != "great_lakes" and state_code in ["NY", "IL", "CA", "WA", "FL", "TX", "GA", "PA", "MA", "MI", "OH", "VA", "MD", "NC", "CO", "NV", "AZ"]:
		if not _find_existing_world_glb(["buildings/bldg_megacorp_skyscraper.glb"]).is_empty():
			for si in range(3):
				var sp: Vector3 = pick_bldg_pos.call(68.0, 145.0)
				if sp != Vector3.INF:
					_try_spawn_world_glb(root, ["buildings/bldg_megacorp_skyscraper.glb"], sp, rng.randf_range(26.0, 44.0), float(si) * 90.0, true, false)

	# Coastal lighthouse bonus placement in coastal states (excluding New England lighthouse which already places one)
	if family != "new_england_lighthouse" and (state_code in ["FL", "CA", "ME", "MA", "RI", "CT", "NH", "NC", "SC", "GA", "OR", "WA", "HI", "AK", "MD", "VA", "NJ", "DE"] or family in ["florida_bay", "california_coast", "new_england_coast", "atlantic_coast"]):
		if not _find_existing_world_glb(["buildings/bldg_coastal_lighthouse.glb"]).is_empty():
			var lp: Vector3 = pick_bldg_pos.call(52.0, 128.0)
			if lp != Vector3.INF:
				_try_spawn_world_glb(root, ["buildings/bldg_coastal_lighthouse.glb"], lp, 18.0, rng.randf() * 360.0, true, false)


static func _build_detailed_tower(parent: Node3D, pos: Vector3, width: float, height: float, depth: float, neon_col: Color, concrete_col: Color = Color(0.09, 0.11, 0.15), allow_skyscraper_glb: bool = false) -> void:
	if allow_skyscraper_glb or (width >= 5.0 and height >= 24.0):
		var sky_h := clampf(height, 26.0, 44.0)
		var sky_glb := _try_spawn_world_glb(parent, ["buildings/bldg_megacorp_skyscraper.glb"], pos, sky_h, 0.0, true, false)
		if sky_glb != null:
			return
	var tower := Node3D.new()
	tower.position = pos
	parent.add_child(tower)

	var base_mat := _make_pbr_concrete_mat(Color(0.22, 0.24, 0.26), 0.90)
	var steel_mat := _make_weathered_steel_mat(Color(0.12, 0.14, 0.17), 0.75, 0.44)
	var facade_mat := _make_urban_facade_mat(neon_col, concrete_col, clampf(height * 0.35, 6.0, 18.0))
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = neon_col
	beacon_mat.emission_enabled = true
	beacon_mat.emission = neon_col
	beacon_mat.emission_energy_multiplier = 2.8

	# Weathered concrete base plinth (sunk 2m below ground to avoid slope gaps)
	var plinth_h := maxf(height * 0.14, 2.4)
	_add_mesh_box(tower, Vector3(0.0, plinth_h * 0.5 - 1.5, 0.0), Vector3(width + 1.8, plinth_h + 1.5, depth + 1.8), base_mat)

	# Main shaft with recessed lit window bands (urban_facade.gdshader)
	var shaft_h := height * 0.78
	_add_mesh_box(tower, Vector3(0.0, plinth_h + shaft_h * 0.5 - 0.5, 0.0), Vector3(width, shaft_h, depth), facade_mat)

	# Dark steel corner framing pilasters & horizontal collar bands (decorative; shaft provides collision)
	var pilaster_w := clampf(width * 0.14, 0.28, 0.95)
	for sx in [-width * 0.5, width * 0.5]:
		for sz in [-depth * 0.5, depth * 0.5]:
			_add_mesh_box(tower, Vector3(sx, plinth_h + shaft_h * 0.5 - 0.5, sz), Vector3(pilaster_w, shaft_h + 0.6, pilaster_w), steel_mat, Vector3.ZERO, false)

	var band_y := plinth_h + shaft_h * 0.5
	_add_mesh_box(tower, Vector3(0.0, band_y, 0.0), Vector3(width + 0.45, 0.55, depth + 0.45), steel_mat, Vector3.ZERO, false)
	_add_mesh_box(tower, Vector3(0.0, plinth_h + shaft_h - 0.4, 0.0), Vector3(width + 0.6, 0.65, depth + 0.6), steel_mat, Vector3.ZERO, false)

	# Upper setback crown + glowing neon trim
	var crown_h := maxf(height * 0.16, 1.8)
	var crown_y := plinth_h + shaft_h + crown_h * 0.5 - 0.4
	_add_mesh_box(tower, Vector3(0.0, crown_y, 0.0), Vector3(width * 0.66, crown_h, depth * 0.66), steel_mat)
	_add_mesh_box(tower, Vector3(0.0, crown_y + crown_h * 0.42, 0.0), Vector3(width * 0.69, 0.28, depth * 0.69), beacon_mat, Vector3.ZERO, false)

	# Roof comms antennae & beacon (non-collidable decorative details)
	var mast_h := maxf(height * 0.18, 3.2)
	var roof_y := crown_y + crown_h * 0.5
	_add_mesh_box(tower, Vector3(0.0, roof_y + mast_h * 0.5, 0.0), Vector3(0.24, mast_h, 0.24), steel_mat, Vector3.ZERO, false)
	_add_mesh_box(tower, Vector3(width * 0.18, roof_y + mast_h * 0.35, -depth * 0.18), Vector3(0.16, mast_h * 0.7, 0.16), steel_mat, Vector3.ZERO, false)
	_add_mesh_box(tower, Vector3(0.0, roof_y + mast_h + 0.25, 0.0), Vector3(0.55, 0.55, 0.55), beacon_mat, Vector3.ZERO, false)


static func _build_industrial_holo_wall(parent: Node3D, pos: Vector3, size: Vector3, accent_col: Color) -> void:
	var panel := Node3D.new()
	panel.position = pos
	parent.add_child(panel)

	var concrete_mat := _make_pbr_concrete_mat(Color(0.20, 0.22, 0.24), 0.90)
	var steel_mat := _make_weathered_steel_mat(Color(0.12, 0.14, 0.16), 0.74, 0.46)
	var facade_mat := _make_urban_facade_mat(accent_col, Color(0.07, 0.09, 0.12, 1.0), 6.0)

	# Weathered concrete footing
	_add_mesh_box(panel, Vector3(0.0, -0.5, 0.0), Vector3(size.x + 1.4, 2.2, size.z + 1.2), concrete_mat)
	# Corrugated dark steel backing & vertical support I-beams
	_add_mesh_box(panel, Vector3(0.0, size.y * 0.5, 0.0), size, steel_mat)
	for bx in [-size.x * 0.46, 0.0, size.x * 0.46]:
		_add_mesh_box(panel, Vector3(bx, size.y * 0.5, 0.0), Vector3(0.55, size.y + 0.6, size.z + 0.45), steel_mat, Vector3.ZERO, false)
	# Recessed glowing megacorp display face (decorative overlay; backing provides collision)
	_add_mesh_box(panel, Vector3(0.0, size.y * 0.52, size.z * 0.5 + 0.06), Vector3(size.x * 0.84, size.y * 0.68, 0.16), facade_mat, Vector3.ZERO, false)
	_add_emissive_box(panel, Vector3(0.0, size.y + 0.25, 0.0), Vector3(size.x * 0.92, 0.26, 0.35), accent_col)


static func _build_signature_landmark(root: Node3D, lm_type: String, pos: Vector3) -> void:
	var node := Node3D.new()
	node.name = "SignatureLandmark_%s" % lm_type
	node.position = pos
	root.add_child(node)

	var steel_mat := _make_weathered_steel_mat(Color(0.14, 0.16, 0.19), 0.76, 0.44)
	var concrete_mat := _make_pbr_concrete_mat(Color(0.24, 0.25, 0.27), 0.90)
	var timber_mat := _make_bark_mat(Color(0.30, 0.20, 0.12))

	match lm_type:
		"riverboat_dock", "paddle_terminal":
			# Stilt cypress-wood & weathered steel bayou dock + moored riverboat hull + industrial boathouse
			_add_mesh_box(node, Vector3(0.0, 1.4, 0.0), Vector3(16.0, 0.55, 10.0), timber_mat)
			for px in [-7.0, -2.5, 2.5, 7.0]:
				for pz in [-4.2, 4.2]:
					_add_mesh_box(node, Vector3(px, -0.4, pz), Vector3(0.55, 4.2, 0.55), timber_mat)
			# Corrugated dark steel dockside warehouse with lit facade windows (never a blank white box)
			var shed_facade := _make_urban_facade_mat(Color(1.0, 0.68, 0.22), Color(0.10, 0.13, 0.15, 1.0), 6.0)
			_add_mesh_box(node, Vector3(-3.2, 3.6, -1.6), Vector3(7.6, 3.8, 5.2), shed_facade)
			_add_mesh_box(node, Vector3(-3.2, 5.7, -1.6), Vector3(8.4, 0.45, 5.8), steel_mat)
			# Moored paddleboat hull & twin smokestacks
			_add_mesh_box(node, Vector3(4.2, 2.1, 1.8), Vector3(6.8, 1.6, 3.6), steel_mat)
			_add_mesh_box(node, Vector3(4.2, 3.6, 1.8), Vector3(4.6, 1.6, 2.8), shed_facade)
			for sx in [3.2, 5.2]:
				_add_mesh_box(node, Vector3(sx, 5.6, 1.8), Vector3(0.55, 3.6, 0.55), steel_mat)
			_add_emissive_box(node, Vector3(0.6, 2.8, 4.6), Vector3(0.45, 0.55, 0.45), Color(1.0, 0.72, 0.22))
			_add_emissive_box(node, Vector3(-6.8, 2.8, 4.6), Vector3(0.45, 0.55, 0.45), Color(0.22, 0.90, 0.82))
		"harbor_fort", "harbor_battery", "naval_drydock", "submarine_drydock", "ore_dock":
			# Weathered concrete seawall bastion + dark steel gantry crane & industrial dock bay
			_add_mesh_box(node, Vector3(0.0, 1.8, 0.0), Vector3(22.0, 5.2, 10.0), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 4.8, 0.0), Vector3(22.6, 0.7, 10.6), steel_mat)
			var dock_facade := _make_urban_facade_mat(Color(0.20, 0.88, 1.0), Color(0.09, 0.11, 0.14, 1.0), 8.0)
			_add_mesh_box(node, Vector3(-4.5, 6.8, -1.0), Vector3(8.0, 4.0, 6.0), dock_facade)
			for gx in [4.0, 9.0]:
				_add_mesh_box(node, Vector3(gx, 9.0, 0.0), Vector3(1.1, 12.0, 1.1), steel_mat)
			_add_mesh_box(node, Vector3(6.5, 14.8, 0.0), Vector3(8.5, 1.1, 1.6), steel_mat)
			_add_emissive_box(node, Vector3(6.5, 15.6, 0.0), Vector3(1.2, 0.5, 1.2), Color(1.0, 0.52, 0.14))
		"aero_hangar":
			_add_mesh_box(node, Vector3(0.0, 0.2, 0.0), Vector3(24.0, 1.4, 18.0), concrete_mat)
			var h_facade := _make_urban_facade_mat(Color(0.22, 0.90, 1.0), Color(0.11, 0.13, 0.16, 1.0), 8.0)
			_add_mesh_box(node, Vector3(0.0, 4.8, 0.0), Vector3(20.0, 8.2, 14.0), h_facade)
			for rx in [-8.0, 0.0, 8.0]:
				_add_mesh_box(node, Vector3(rx, 5.2, 0.0), Vector3(0.9, 9.4, 14.8), steel_mat)
			_add_emissive_box(node, Vector3(0.0, 9.4, 7.2), Vector3(16.0, 0.45, 0.35), Color(0.20, 0.90, 1.0))
		"canyon_dam":
			_add_mesh_box(node, Vector3(0.0, 6.0, 0.0), Vector3(36.0, 14.0, 8.0), concrete_mat)
			for bx in [-13.0, -4.5, 4.5, 13.0]:
				_add_mesh_box(node, Vector3(bx, 5.2, 4.2), Vector3(2.4, 12.0, 3.6), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 13.4, 0.0), Vector3(37.0, 1.2, 9.2), steel_mat)
			_build_detailed_tower(node, Vector3(0.0, 13.5, 0.0), 5.0, 7.5, 4.0, Color(0.20, 0.88, 1.0))
		"rocket_test_stand", "launch_pad":
			# Concrete flame trench + dark steel lattice gantry tower + orange fuel core
			_add_mesh_box(node, Vector3(0.0, 1.2, 0.0), Vector3(11.0, 3.6, 11.0), concrete_mat)
			_build_detailed_tower(node, Vector3(-2.8, 2.5, 0.0), 3.6, 20.0, 3.6, Color(1.0, 0.48, 0.14))
			var core_mat := _make_weathered_steel_mat(Color(0.76, 0.24, 0.14), 0.45, 0.48)
			_add_mesh_box(node, Vector3(2.0, 11.0, 0.0), Vector3(2.4, 16.0, 2.4), core_mat)
			_add_emissive_box(node, Vector3(2.0, 19.6, 0.0), Vector3(1.6, 1.2, 1.6), Color(1.0, 0.55, 0.16))
		"glacier_pipeline":
			var pipe_mat := _make_weathered_steel_mat(Color(0.32, 0.38, 0.44), 0.72, 0.38)
			_add_mesh_box(node, Vector3(0.0, 3.8, 0.0), Vector3(38.0, 1.8, 1.8), pipe_mat)
			for px in [-14.0, 0.0, 14.0]:
				_add_mesh_box(node, Vector3(px, 1.5, 0.0), Vector3(1.8, 4.6, 2.2), concrete_mat)
				_add_emissive_box(node, Vector3(px, 4.9, 0.0), Vector3(0.6, 0.4, 0.6), Color(0.22, 0.90, 1.0))
		"canyon_span", "causeway_bridge", "twin_tower_bridge", "gorge_bridge", "foundry_bridge", "suspension_bridge_red":
			var bridge_mat := _make_weathered_steel_mat(Color(0.74, 0.24, 0.16) if lm_type == "suspension_bridge_red" else Color(0.26, 0.30, 0.34), 0.65, 0.46)
			_add_mesh_box(node, Vector3(0.0, 5.5, 0.0), Vector3(44.0, 1.2, 5.4), bridge_mat)
			_add_mesh_box(node, Vector3(0.0, 6.2, 0.0), Vector3(44.2, 0.35, 5.8), steel_mat, Vector3.ZERO, false)
			for px in [-14.0, 14.0]:
				_build_detailed_tower(node, Vector3(px, 0.0, 0.0), 3.0, 18.0, 3.4, Color(1.0, 0.52, 0.18) if lm_type == "suspension_bridge_red" else Color(0.22, 0.88, 1.0))
		"diamond_dome", "peach_dome", "cheese_dome":
			var dcol := Color(0.86, 0.52, 0.22) if lm_type == "peach_dome" else (Color(0.84, 0.72, 0.24) if lm_type == "cheese_dome" else Color(0.32, 0.48, 0.60))
			_add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(20.0, 2.4, 20.0), concrete_mat)
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 9.0
			sm.height = 10.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = dcol
			mat.roughness = 0.34
			mat.metallic = 0.42
			mat.normal_enabled = true
			mat.normal_texture = TERRAIN_NOR_TEX
			mat.normal_scale = 0.35
			sm.material = mat
			dome.mesh = sm
			dome.position = Vector3(0.0, 4.2, 0.0)
			node.add_child(dome)
			dome.create_trimesh_collision()
		"summit_observatory", "space_needle", "colonial_spire", "toll_spire", "radar_tower":
			var accent := Color(0.22, 0.92, 1.0) if lm_type in ["space_needle", "radar_tower"] else Color(1.0, 0.68, 0.22)
			_build_detailed_tower(node, Vector3.ZERO, 4.2, 22.0, 4.2, accent)
			# Observation ring pod near upper deck
			var pod := MeshInstance3D.new()
			var pod_cyl := CylinderMesh.new()
			pod_cyl.top_radius = 4.8
			pod_cyl.bottom_radius = 3.6
			pod_cyl.height = 2.4
			pod_cyl.radial_segments = 12
			pod_cyl.material = _make_urban_facade_mat(accent, Color(0.08, 0.10, 0.14, 1.0), 8.0)
			pod.mesh = pod_cyl
			pod.position = Vector3(0.0, 17.5, 0.0)
			node.add_child(pod)
			pod.create_trimesh_collision()
		"volcanic_caldera", "crater_overlook", "geyser_basin":
			_add_mountain_peak(node, Vector3(0.0, 8.0, 0.0), 16.0, 18.0, Color(0.24, 0.20, 0.18), Color(1.0, 0.38, 0.12))
			_add_emissive_pillar(node, Vector3(0.0, 16.0, 0.0), Color(1.0, 0.42, 0.10))
		"lighthouse":
			var lh_glb := _try_spawn_world_glb(node, ["buildings/bldg_coastal_lighthouse.glb"], Vector3.ZERO, 18.0, 0.0, true, false)
			if lh_glb != null:
				return
			# Tapered weathered stone & crimson banded lighthouse (never a flat white box)
			_add_mesh_box(node, Vector3(0.0, 0.6, 0.0), Vector3(8.5, 2.4, 8.5), concrete_mat)
			var body := MeshInstance3D.new()
			var lcyl := CylinderMesh.new()
			lcyl.top_radius = 1.6
			lcyl.bottom_radius = 2.6
			lcyl.height = 15.0
			lcyl.radial_segments = 10
			lcyl.material = _make_pbr_concrete_mat(Color(0.56, 0.56, 0.58), 0.88)
			body.mesh = lcyl
			body.position = Vector3(0.0, 8.5, 0.0)
			node.add_child(body)
			body.create_trimesh_collision()
			var band := MeshInstance3D.new()
			var bcyl := CylinderMesh.new()
			bcyl.top_radius = 1.98
			bcyl.bottom_radius = 2.24
			bcyl.height = 3.8
			bcyl.radial_segments = 10
			bcyl.material = _make_weathered_steel_mat(Color(0.68, 0.16, 0.14), 0.3, 0.65)
			band.mesh = bcyl
			band.position = Vector3(0.0, 10.5, 0.0)
			node.add_child(band)
			_add_mesh_box(node, Vector3(0.0, 16.2, 0.0), Vector3(4.2, 0.55, 4.2), steel_mat)
			_add_emissive_box(node, Vector3(0.0, 17.6, 0.0), Vector3(2.2, 2.2, 2.2), Color(1.0, 0.90, 0.40))
		"ferris_pier":
			_add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(14.0, 2.0, 8.0), concrete_mat)
			for fx in [-2.8, 2.8]:
				_add_mesh_box(node, Vector3(fx, 6.2, 0.0), Vector3(0.8, 12.0, 1.2), steel_mat)
			var wheel := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 8.5
			tm.outer_radius = 9.5
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(1.0, 0.32, 0.68)
			wm.emission_enabled = true
			wm.emission = Color(1.0, 0.32, 0.68)
			wm.emission_energy_multiplier = 2.0
			tm.material = wm
			wheel.mesh = tm
			wheel.position = Vector3(0.0, 11.0, 0.0)
			node.add_child(wheel)
			wheel.create_trimesh_collision()
		"wind_turbine_array", "oil_windmill":
			var mast_mat := _make_weathered_steel_mat(Color(0.38, 0.41, 0.45), 0.72, 0.40)
			for tx in [-10.0, 0.0, 10.0]:
				_add_mesh_box(node, Vector3(tx, 0.4, 0.0), Vector3(3.2, 1.6, 3.2), concrete_mat)
				var mast := MeshInstance3D.new()
				var mcyl := CylinderMesh.new()
				mcyl.top_radius = 0.32
				mcyl.bottom_radius = 0.62
				mcyl.height = 18.0
				mcyl.material = mast_mat
				mast.mesh = mcyl
				mast.position = Vector3(tx, 9.0, 0.0)
				node.add_child(mast)
				mast.create_trimesh_collision()
				_add_mesh_box(node, Vector3(tx, 18.0, 0.4), Vector3(1.4, 1.4, 2.8), steel_mat)
				for b_rot in [0.0, 120.0, 240.0]:
					_add_mesh_box(node, Vector3(tx, 18.0, 1.8), Vector3(8.5, 0.48, 0.22), mast_mat, Vector3(0.0, 0.0, b_rot), false)
		"dish_array":
			for dx in [-10.0, 0.0, 10.0]:
				_add_mesh_box(node, Vector3(dx, 2.6, 0.0), Vector3(2.2, 5.6, 2.2), concrete_mat)
				var dish := MeshInstance3D.new()
				var dcyl := CylinderMesh.new()
				dcyl.top_radius = 3.2
				dcyl.bottom_radius = 0.6
				dcyl.height = 1.6
				dcyl.radial_segments = 12
				dcyl.material = _make_weathered_steel_mat(Color(0.46, 0.49, 0.54), 0.68, 0.38)
				dish.mesh = dcyl
				dish.position = Vector3(dx, 6.2, 0.5)
				dish.rotation_degrees = Vector3(38.0, 0.0, 0.0)
				node.add_child(dish)
				dish.create_trimesh_collision()
		"refinery_derrick", "energy_derrick":
			_add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(9.0, 2.2, 9.0), concrete_mat)
			_build_detailed_tower(node, Vector3.ZERO, 3.4, 19.0, 3.4, Color(1.0, 0.55, 0.16))
			_add_mesh_box(node, Vector3(0.0, 21.0, 0.0), Vector3(7.6, 1.4, 1.6), steel_mat)
		"neon_marquee", "music_amphitheater":
			_build_industrial_holo_wall(node, Vector3.ZERO, Vector3(20.0, 9.5, 2.2), Color(1.0, 0.20, 0.68))
			_add_emissive_pillar(node, Vector3(-11.2, 6.5, 1.0), Color(1.0, 0.18, 0.68))
			_add_emissive_pillar(node, Vector3(11.2, 6.5, 1.0), Color(0.18, 0.92, 1.0))
		"cliff_monument":
			# Multi-tiered angular PBR rock monoliths instead of a plain light-gray box
			var cliff_mesh := _create_angular_rock_cluster_mesh(Color(0.44, 0.40, 0.36), 919)
			for idx in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = cliff_mesh
				mi.position = Vector3(float(idx - 1) * 7.5, 2.0 + float(idx % 2) * 1.2, 0.0)
				mi.scale = Vector3(5.8, 7.2 + float((idx + 1) % 2) * 2.4, 4.4)
				node.add_child(mi)
				mi.create_trimesh_collision()
		"cliff_mansion":
			_add_mesh_box(node, Vector3(0.0, 1.2, 0.0), Vector3(22.0, 3.0, 12.0), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 5.2, 0.0), Vector3(18.0, 5.6, 9.0), _make_urban_facade_mat(Color(1.0, 0.72, 0.32), Color(0.12, 0.13, 0.16, 1.0), 8.0))
			_add_mesh_box(node, Vector3(0.0, 8.4, 0.0), Vector3(19.6, 0.8, 10.2), steel_mat)
		"cog_rail_summit", "rail_viaduct":
			_add_mesh_box(node, Vector3(0.0, 5.8, 0.0), Vector3(36.0, 1.4, 4.4), steel_mat)
			for vx in [-14.0, -7.0, 0.0, 7.0, 14.0]:
				_add_mesh_box(node, Vector3(vx, 2.5, 0.0), Vector3(2.2, 6.8, 4.0), concrete_mat)
		"covered_bridge":
			var barn_mat := _make_weathered_steel_mat(Color(0.48, 0.16, 0.13), 0.12, 0.82)
			_add_mesh_box(node, Vector3(-11.0, 1.2, 0.0), Vector3(4.0, 3.6, 6.0), concrete_mat)
			_add_mesh_box(node, Vector3(11.0, 1.2, 0.0), Vector3(4.0, 3.6, 6.0), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 3.6, 0.0), Vector3(22.0, 3.8, 5.2), barn_mat)
			_add_mesh_box(node, Vector3(0.0, 5.8, 0.0), Vector3(23.0, 0.9, 6.0), steel_mat)
		"derby_grandstand", "speedway_oval":
			_add_mesh_box(node, Vector3(0.0, 2.4, 0.0), Vector3(26.0, 5.2, 8.0), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 6.2, 0.0), Vector3(24.0, 3.6, 6.2), _make_urban_facade_mat(Color(1.0, 0.76, 0.22), Color(0.10, 0.12, 0.16, 1.0), 10.0))
			_add_mesh_box(node, Vector3(0.0, 8.4, 1.2), Vector3(26.0, 0.7, 9.0), steel_mat)
		"glacier_overlook":
			_add_mesh_box(node, Vector3(0.0, 2.5, 0.0), Vector3(14.0, 0.8, 8.0), steel_mat)
			for px in [-5.5, 5.5]:
				_add_mesh_box(node, Vector3(px, 0.6, 0.0), Vector3(1.4, 4.4, 6.0), concrete_mat)
			_add_mesh_box(node, Vector3(0.0, 4.8, -1.5), Vector3(9.0, 3.8, 4.2), _make_urban_facade_mat(Color(0.22, 0.92, 1.0), Color(0.09, 0.12, 0.16, 1.0), 6.0))
		"cloud_mirror":
			var bean := MeshInstance3D.new()
			var bs := SphereMesh.new()
			bs.radius = 6.5
			bs.height = 8.0
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.68, 0.74, 0.82)
			bmat.metallic = 0.95
			bmat.roughness = 0.10
			bs.material = bmat
			bean.mesh = bs
			bean.position = Vector3(0.0, 4.0, 0.0)
			node.add_child(bean)
			bean.create_trimesh_collision()
		_:
			# Detailed dark weathered steel industrial relay + holographic panel (never a blank white box)
			_build_industrial_holo_wall(node, Vector3.ZERO, Vector3(12.0, 8.0, 2.0), Color(0.20, 0.88, 1.0))
			_build_detailed_tower(node, Vector3(-7.5, 0.0, -1.5), 2.8, 13.0, 2.8, Color(0.20, 0.88, 1.0))


## Spawns a glowing Natural Resource Vein / Extraction Rig tinted with the state's
## signature resource_color and labeled for the player.
static func build_resource_vein(parent: Node3D, state_code: String, pos: Vector3) -> Node3D:
	var sdata := EvilAIHarvester.get_state_resource(state_code)
	var col := Color.from_string(str(sdata.get("resource_color", "#00F0FF")), Color(0.0, 0.94, 1.0))
	var res_name := str(sdata.get("short_resource", "Mineral")).to_upper()

	var vein := Node3D.new()
	vein.name = "ResourceVein_%s" % state_code.to_upper()
	var snapped_y := sample_terrain_height(pos.x, pos.z)
	vein.position = Vector3(pos.x, snapped_y, pos.z)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4

	var crystal := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.25
	prism.bottom_radius = 1.35
	prism.height = 3.6
	prism.radial_segments = 6
	prism.material = mat
	crystal.mesh = prism
	crystal.position = Vector3(0.0, 1.8, 0.0)
	vein.add_child(crystal)

	var label := Label3D.new()
	label.text = "%s VEIN — EXTRACTION IN PROGRESS" % res_name
	label.position = Vector3(0.0, 4.4, 0.0)
	label.modulate = col
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vein.add_child(label)

	parent.add_child(vein)
	return vein


## Spawns a state's progressive Evil AI Harvester wave (Tiers 1..8) around a glowing resource vein.
static func spawn_state_harvester_wave(parent: Node3D, state_code: String, center: Vector3, tiers: Array[int]) -> Dictionary:
	var vein := build_resource_vein(parent, state_code, center)
	var units: Array[EvilAIHarvester] = []
	var count := maxi(tiers.size(), 1)
	for i in range(tiers.size()):
		var angle := (TAU * float(i)) / float(count)
		var radius := 6.5 + float(i % 2) * 2.5
		var unit := EvilAIHarvester.new()
		unit.configure(state_code, tiers[i], vein)
		var ux := center.x + cos(angle) * radius
		var uz := center.z + sin(angle) * radius
		unit.position = Vector3(ux, sample_terrain_height(ux, uz), uz)
		parent.add_child(unit)
		units.append(unit)
	return {"vein": vein, "harvesters": units}


static func get_state_terrain_family(hub_id: String) -> String:
	var h := USWorldMap.get_hub(hub_id)
	if not h.is_empty():
		var tf := str(h.get("terrain_family", ""))
		if not tf.is_empty():
			return tf
	match hub_id:
		"tampa_bay_node", "miami_bio_swamp":
			return "florida_bay"
		"denver_cryo_peak":
			return "rockies_snow"
		"seattle_geothermal_foundry":
			return "pacific_nw"
		"vegas_orbital_scrapyard":
			return "desert_neon"
		"phoenix_sun_forge":
			return "red_rock_canyon"
		"la_neon_basin":
			return "california_coast"
		"chicago_cryo_hub":
			return "great_lakes"
		"dallas_wasteland_depot":
			return "texas_plains"
		"boston_relay":
			return "new_england_lighthouse"
		"nyc_spire":
			return "nyc_hero"
		_:
			return "prairie_wind"


static func get_state_theme(hub_id: String) -> Dictionary:
	var family := get_state_terrain_family(hub_id)
	match family:
		"florida_bay":
			return {"sky_top": Color(0.18, 0.58, 0.88), "sky_horizon": Color(0.85, 0.90, 0.78), "fog": Color(0.65, 0.88, 0.86), "fog_density": 0.0028}
		"alaska_fjord":
			return {"sky_top": Color(0.05, 0.14, 0.28), "sky_horizon": Color(0.16, 0.68, 0.58), "fog": Color(0.55, 0.80, 0.90), "fog_density": 0.0024}
		"hawaii_caldera":
			return {"sky_top": Color(0.12, 0.50, 0.86), "sky_horizon": Color(0.95, 0.62, 0.42), "fog": Color(0.86, 0.72, 0.64), "fog_density": 0.0024}
		"rockies_snow":
			return {"sky_top": Color(0.22, 0.52, 0.85), "sky_horizon": Color(0.80, 0.92, 1.0), "fog": Color(0.75, 0.88, 0.98), "fog_density": 0.0022}
		"pacific_nw":
			return {"sky_top": Color(0.32, 0.40, 0.46), "sky_horizon": Color(0.62, 0.68, 0.70), "fog": Color(0.55, 0.64, 0.66), "fog_density": 0.0045}
		"red_rock_canyon", "desert_neon":
			return {"sky_top": Color(0.72, 0.40, 0.20), "sky_horizon": Color(0.95, 0.74, 0.46), "fog": Color(0.90, 0.62, 0.35), "fog_density": 0.0026}
		"california_coast":
			return {"sky_top": Color(0.38, 0.48, 0.78), "sky_horizon": Color(0.98, 0.66, 0.44), "fog": Color(0.92, 0.62, 0.45), "fog_density": 0.0024}
		"great_lakes":
			return {"sky_top": Color(0.28, 0.42, 0.62), "sky_horizon": Color(0.70, 0.80, 0.90), "fog": Color(0.62, 0.74, 0.86), "fog_density": 0.0032}
		"bayou_swamp":
			return {"sky_top": Color(0.24, 0.36, 0.32), "sky_horizon": Color(0.62, 0.72, 0.58), "fog": Color(0.52, 0.66, 0.54), "fog_density": 0.0052}
		"prairie_wind":
			return {"sky_top": Color(0.32, 0.56, 0.86), "sky_horizon": Color(0.94, 0.86, 0.64), "fog": Color(0.86, 0.82, 0.68), "fog_density": 0.0020}
		"texas_plains":
			return {"sky_top": Color(0.45, 0.52, 0.68), "sky_horizon": Color(0.92, 0.76, 0.56), "fog": Color(0.86, 0.68, 0.48), "fog_density": 0.0020}
		"appalachian_ridge":
			return {"sky_top": Color(0.26, 0.42, 0.62), "sky_horizon": Color(0.72, 0.80, 0.86), "fog": Color(0.58, 0.68, 0.76), "fog_density": 0.0036}
		_:
			return {"sky_top": Color(0.26, 0.36, 0.54), "sky_horizon": Color(0.74, 0.72, 0.68), "fog": Color(0.66, 0.68, 0.72), "fog_density": 0.0026}


static func _build_florida_coast(root: Node3D, include_causeway: bool) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(0.0, -0.6, -55.0), Vector2(220.0, 140.0), Color(0.06, 0.72, 0.78, 0.82), "florida_bay")
	# Suspension causeway bridge
	if include_causeway:
		var steel_mat := _make_weathered_steel_mat(Color(0.24, 0.27, 0.30), 0.65, 0.45)
		_add_mesh_box(root, Vector3(0.0, 1.8, -48.0), Vector3(84.0, 0.8, 7.0), steel_mat)
		for px in [-28.0, 0.0, 28.0]:
			_build_detailed_tower(root, Vector3(px, 0.0, -48.0), 2.2, 16.0, 2.2, Color(0.18, 0.90, 0.92))
	# Curved coastal palms
	var palm_spots := [
		Vector3(-18.0, 0.0, -8.0), Vector3(-26.0, 0.0, -18.0),
		Vector3(19.0, 0.0, -10.0), Vector3(28.0, 0.0, -20.0),
		Vector3(-10.0, 0.0, -26.0), Vector3(12.0, 0.0, -28.0),
	]
	for p in palm_spots:
		_add_palm(root, p)


static func _build_rockies(root: Node3D) -> void:
	# Jagged snow-capped mountain range wall to the west/north
	var peaks := [
		{"pos": Vector3(-55.0, 26.0, -68.0), "r": 26.0, "h": 58.0},
		{"pos": Vector3(-24.0, 32.0, -78.0), "r": 30.0, "h": 72.0},
		{"pos": Vector3(12.0, 28.0, -74.0), "r": 28.0, "h": 64.0},
		{"pos": Vector3(48.0, 22.0, -66.0), "r": 24.0, "h": 52.0},
		{"pos": Vector3(-68.0, 20.0, -34.0), "r": 22.0, "h": 46.0},
	]
	for pk in peaks:
		_add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.32, 0.36, 0.44), Color(0.92, 0.96, 1.0))
	var pine_spots := [
		Vector3(-16.0, 0.0, -18.0), Vector3(-22.0, 0.0, -28.0),
		Vector3(18.0, 0.0, -16.0), Vector3(26.0, 0.0, -24.0),
		Vector3(-12.0, 0.0, -38.0), Vector3(14.0, 0.0, -36.0),
	]
	for p in pine_spots:
		_add_pine(root, p)


static func _build_pacific_nw(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(-42.0, -0.5, -40.0), Vector2(120.0, 160.0), Color(0.14, 0.32, 0.40, 0.86), "pacific_nw")
	_add_mountain_peak(root, Vector3(46.0, 30.0, -82.0), 34.0, 74.0, Color(0.28, 0.32, 0.36), Color(0.90, 0.93, 0.96))
	for i in range(8):
		var angle := float(i) * 0.78
		var pos := Vector3(cos(angle) * 26.0 + 10.0, 0.0, sin(angle) * 22.0 - 24.0)
		_add_pine(root, pos)


static func _build_desert_canyon(root: Node3D, neon_strip: bool) -> void:
	var mesa_mesh := _create_angular_rock_cluster_mesh(Color(0.68, 0.34, 0.20), 404)
	var mesas := [
		{"pos": Vector3(-42.0, 4.0, -54.0), "scale": Vector3(12.0, 10.0, 9.0)},
		{"pos": Vector3(42.0, 5.0, -58.0), "scale": Vector3(14.0, 12.0, 10.0)},
		{"pos": Vector3(0.0, 6.0, -78.0), "scale": Vector3(22.0, 14.0, 11.0)},
	]
	for m in mesas:
		var mi := MeshInstance3D.new()
		mi.mesh = mesa_mesh
		mi.position = m["pos"]
		mi.scale = m["scale"]
		root.add_child(mi)
		mi.create_trimesh_collision()
	if neon_strip:
		for nx in [-14.0, 14.0]:
			_add_emissive_pillar(root, Vector3(nx, 6.0, -24.0), Color(1.0, 0.16, 0.62))


static func _build_california_coast(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(-52.0, -0.8, -32.0), Vector2(120.0, 160.0), Color(0.08, 0.42, 0.68, 0.85), "california_coast")
	var bridge_mat := _make_weathered_steel_mat(Color(0.76, 0.24, 0.16), 0.65, 0.44)
	_add_mesh_box(root, Vector3(-28.0, 6.0, -52.0), Vector3(68.0, 1.0, 6.0), bridge_mat)
	for px in [-42.0, -14.0]:
		_build_detailed_tower(root, Vector3(px, 0.0, -52.0), 2.4, 24.0, 2.4, Color(1.0, 0.42, 0.18))
	for p in [Vector3(16.0, 0.0, -16.0), Vector3(24.0, 0.0, -26.0)]:
		_add_palm(root, p)


static func _build_great_lakes_skyline(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(48.0, -0.5, -36.0), Vector2(120.0, 160.0), Color(0.16, 0.36, 0.56, 0.84), "great_lakes")
	var accents := [Color(0.20, 0.88, 1.0), Color(1.0, 0.62, 0.18), Color(0.20, 0.88, 1.0), Color(1.0, 0.24, 0.58), Color(0.20, 0.88, 1.0)]
	for i in range(5):
		var h := 24.0 + float((i * 11) % 24)
		var wx := -42.0 + float(i) * 18.0
		var wz := -82.0 - float((i % 2) * 14)
		var wy := sample_terrain_height(wx, wz) - _active_anchor_y
		_build_detailed_tower(root, Vector3(wx, wy, wz), 9.5, h, 9.5, accents[i], Color(0.09, 0.11, 0.15), true)


static func _build_texas_plains(root: Node3D) -> void:
	var mesa_mesh := _create_angular_rock_cluster_mesh(Color(0.56, 0.40, 0.26), 515)
	var ridge := MeshInstance3D.new()
	ridge.mesh = mesa_mesh
	ridge.position = Vector3(0.0, 2.0, -82.0)
	ridge.scale = Vector3(32.0, 8.0, 10.0)
	root.add_child(ridge)
	ridge.create_trimesh_collision()
	for rx in [-28.0, 28.0]:
		_build_detailed_tower(root, Vector3(rx, 0.0, -34.0), 2.6, 16.0, 2.6, Color(0.95, 0.55, 0.16))


static func _build_new_england_harbor(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(42.0, -0.5, -42.0), Vector2(120.0, 150.0), Color(0.12, 0.28, 0.42, 0.85), "new_england_coast")
	var brick_facade := _make_urban_facade_mat(Color(1.0, 0.72, 0.30), Color(0.32, 0.14, 0.11, 1.0), 7.0)
	var steel_mat := _make_weathered_steel_mat(Color(0.14, 0.15, 0.18), 0.7, 0.5)
	for bx in [-26.0, -8.0]:
		_add_mesh_box(root, Vector3(bx, 6.0, -56.0), Vector3(14.0, 12.0, 10.0), brick_facade)
		_add_mesh_box(root, Vector3(bx, 12.4, -56.0), Vector3(14.8, 0.8, 10.8), steel_mat)


static func _build_capitol_plaza(root: Node3D) -> void:
	var stone_mat := _make_pbr_concrete_mat(Color(0.56, 0.56, 0.58), 0.84)
	_build_detailed_tower(root, Vector3(0.0, 0.0, -76.0), 5.2, 38.0, 5.2, Color(1.0, 0.76, 0.24), Color(0.24, 0.25, 0.28, 1.0), true)
	for cx in [-18.0, -9.0, 9.0, 18.0]:
		_add_mesh_box(root, Vector3(cx, 5.0, -56.0), Vector3(2.2, 11.0, 2.2), stone_mat)
		_add_emissive_box(root, Vector3(cx, 10.8, -56.0), Vector3(2.4, 0.35, 2.4), Color(1.0, 0.76, 0.24))


static func _build_alaska_fjord(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(0.0, -0.6, -54.0), Vector2(220.0, 150.0), Color(0.08, 0.34, 0.52, 0.88), "alaska_fjord")
	var glacier_peaks := [
		{"pos": Vector3(-52.0, 26.0, -72.0), "r": 28.0, "h": 62.0},
		{"pos": Vector3(0.0, 32.0, -82.0), "r": 32.0, "h": 76.0},
		{"pos": Vector3(52.0, 24.0, -68.0), "r": 26.0, "h": 58.0},
	]
	for pk in glacier_peaks:
		_add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.42, 0.62, 0.78), Color(0.94, 0.98, 1.0))
	for px in [-20.0, 20.0]:
		_add_emissive_pillar(root, Vector3(px, 18.0, -66.0), Color(0.22, 0.95, 0.62))


static func _build_hawaii_caldera(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(0.0, -0.8, -48.0), Vector2(240.0, 180.0), Color(0.06, 0.52, 0.76, 0.86), "hawaii_caldera")
	_add_mountain_peak(root, Vector3(0.0, 20.0, -66.0), 36.0, 44.0, Color(0.22, 0.18, 0.16), Color(0.96, 0.36, 0.10))
	_add_emissive_pillar(root, Vector3(0.0, 28.0, -66.0), Color(1.0, 0.38, 0.08))
	for p in [Vector3(-18.0, 0.0, -14.0), Vector3(18.0, 0.0, -14.0), Vector3(-24.0, 0.0, -24.0), Vector3(24.0, 0.0, -24.0)]:
		_add_palm(root, p)


static func _build_bayou_swamp(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(0.0, -0.45, -36.0), Vector2(200.0, 140.0), Color(0.14, 0.32, 0.22, 0.82), "bayou_swamp")
	var timber_mat := _make_bark_mat(Color(0.32, 0.22, 0.13))
	var steel_mat := _make_weathered_steel_mat(Color(0.16, 0.18, 0.20), 0.6, 0.5)
	for sx in [-22.0, 22.0]:
		var shack_y := sample_terrain_height(sx, -26.0) - _active_anchor_y
		var shack_glb := _try_spawn_world_glb(
			root, ["buildings/bldg_bayou_stilt_shack.glb"], Vector3(sx, maxf(shack_y, -0.6), -26.0), 7.5, 18.0 if sx < 0.0 else -18.0, true, false
		)
		if shack_glb != null:
			continue
		_add_box(root, Vector3(sx, 2.2, -26.0), Vector3(9.0, 0.8, 7.0), Color(0.36, 0.24, 0.14), true)
		for lx in [-3.5, 3.5]:
			for lz in [-2.6, 2.6]:
				_add_mesh_box(root, Vector3(sx + lx, 0.6, -26.0 + lz), Vector3(0.55, 3.6, 0.55), timber_mat)
		_add_mesh_box(root, Vector3(sx, 4.0, -28.0), Vector3(6.2, 2.8, 3.6), steel_mat)
		_add_emissive_box(root, Vector3(sx + 3.2, 3.0, -23.0), Vector3(0.4, 0.5, 0.4), Color(1.0, 0.72, 0.22))


static func _build_prairie_wind(root: Node3D) -> void:
	var steel_mat := _make_weathered_steel_mat(Color(0.34, 0.37, 0.41), 0.72, 0.42)
	var concrete_mat := _make_pbr_concrete_mat(Color(0.32, 0.33, 0.34), 0.88)
	for sx in [-32.0, 32.0]:
		_add_mesh_box(root, Vector3(sx, 5.5, -54.0), Vector3(5.2, 12.0, 5.2), concrete_mat)
		_add_mesh_box(root, Vector3(sx, 11.8, -54.0), Vector3(5.6, 0.8, 5.6), steel_mat)
	for tx in [-16.0, 16.0]:
		_add_mesh_box(root, Vector3(tx, 10.5, -62.0), Vector3(0.95, 22.0, 0.95), steel_mat)
		for b_rot in [0.0, 120.0, 240.0]:
			_add_mesh_box(root, Vector3(tx, 21.5, -61.0), Vector3(10.0, 0.55, 0.28), steel_mat, Vector3(0.0, 0.0, b_rot), false)


static func _build_new_england_lighthouse(root: Node3D) -> void:
	if not bool(_active_geo.get("has_water", false)):
		_add_water_plane(root, Vector3(44.0, -0.5, -44.0), Vector2(130.0, 150.0), Color(0.10, 0.28, 0.44, 0.86), "new_england_lighthouse")
	var lh_y := sample_terrain_height(24.0, -52.0) - _active_anchor_y
	var lh_glb := _try_spawn_world_glb(
		root, ["buildings/bldg_coastal_lighthouse.glb"], Vector3(24.0, lh_y, -52.0), 18.0, -25.0, true, false
	)
	if lh_glb != null:
		return
	_add_mesh_box(root, Vector3(24.0, 6.5, -52.0), Vector3(4.5, 14.0, 4.5), _make_pbr_concrete_mat(Color(0.54, 0.55, 0.58), 0.88))
	_add_mesh_box(root, Vector3(24.0, 11.0, -52.0), Vector3(4.7, 3.0, 4.7), _make_weathered_steel_mat(Color(0.68, 0.16, 0.14), 0.3, 0.65), Vector3.ZERO, false)
	_add_emissive_box(root, Vector3(24.0, 14.8, -52.0), Vector3(2.4, 2.0, 2.4), Color(1.0, 0.92, 0.45))


static func _build_appalachian_ridge(root: Node3D) -> void:
	var ridges := [
		{"pos": Vector3(-48.0, 14.0, -64.0), "r": 26.0, "h": 34.0},
		{"pos": Vector3(0.0, 18.0, -72.0), "r": 32.0, "h": 42.0},
		{"pos": Vector3(48.0, 13.0, -62.0), "r": 24.0, "h": 32.0},
	]
	for rg in ridges:
		_add_mountain_peak(root, rg["pos"], float(rg["r"]), float(rg["h"]), Color(0.22, 0.36, 0.28), Color(0.32, 0.48, 0.36))
	for p in [Vector3(-18.0, 0.0, -20.0), Vector3(18.0, 0.0, -20.0), Vector3(-28.0, 0.0, -34.0), Vector3(28.0, 0.0, -34.0)]:
		_add_pine(root, p)


static func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, with_collision: bool) -> void:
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


static func _add_water_plane(parent: Node3D, pos: Vector3, sz: Vector2, col: Color, family: String = "", hub_id: String = "") -> void:
	var is_high := CombatJuice.is_high_quality()
	var mi := MeshInstance3D.new()
	mi.name = "ReflectiveWaterBasin"
	mi.add_to_group("state_water_planes")
	var pm := PlaneMesh.new()
	pm.size = sz
	pm.subdivide_width = 48 if is_high else 12
	pm.subdivide_depth = 48 if is_high else 12

	var wmat := ShaderMaterial.new()
	wmat.shader = WATER_SHADER
	var shallow_c := Color(col.r, col.g, col.b, 0.74)
	var deep_c := Color(col.r * 0.35, col.g * 0.42, col.b * 0.45, 0.94)
	var foam_c := Color(0.72, 0.84, 0.82, 0.55)
	if family == "bayou_swamp":
		shallow_c = Color(0.14, 0.36, 0.25, 0.78)
		deep_c = Color(0.04, 0.14, 0.10, 0.95)
		foam_c = Color(0.55, 0.65, 0.48, 0.50)
	elif family in ["florida_bay", "hawaii_caldera", "california_coast"]:
		shallow_c = Color(0.10, 0.54, 0.60, 0.72)
		deep_c = Color(0.03, 0.22, 0.34, 0.93)
		foam_c = Color(0.84, 0.92, 0.94, 0.62)
	elif family in ["pacific_nw", "alaska_fjord", "great_lakes", "new_england_lighthouse", "new_england_coast", "atlantic_coast"]:
		shallow_c = Color(0.10, 0.34, 0.42, 0.76)
		deep_c = Color(0.03, 0.13, 0.22, 0.94)
		foam_c = Color(0.76, 0.85, 0.90, 0.55)

	var sky_reflect := Color(0.72, 0.84, 0.88, 1.0)
	if not hub_id.is_empty():
		var t := get_state_theme(hub_id)
		var hor: Color = t.get("sky_horizon", sky_reflect)
		sky_reflect = hor.lerp(Color(1.0, 0.86, 0.68), 0.25)

	wmat.set_shader_parameter("shallow_color", shallow_c)
	wmat.set_shader_parameter("deep_color", deep_c)
	wmat.set_shader_parameter("sky_reflect_color", sky_reflect)
	wmat.set_shader_parameter("foam_color", foam_c)
	wmat.set_shader_parameter("reflections_enabled", 1.0 if is_high else 0.0)

	mi.mesh = pm
	mi.material_override = wmat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _add_mountain_peak(parent: Node3D, pos: Vector3, radius: float, height: float, rock_col: Color, snow_col: Color) -> void:
	var rock := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.18
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 7
	var rmat := _make_pbr_concrete_mat(rock_col, 0.94)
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


static func _add_pine(parent: Node3D, pos: Vector3) -> void:
	var pack := _create_multi_tier_pine_meshes()
	var gy := sample_terrain_height(pos.x, pos.z) - _active_anchor_y
	var tree := Node3D.new()
	tree.position = Vector3(pos.x, gy, pos.z)
	var trunk := MeshInstance3D.new()
	trunk.mesh = pack["trunk"]
	tree.add_child(trunk)
	trunk.create_trimesh_collision()
	var crown := MeshInstance3D.new()
	crown.mesh = pack["crown"]
	crown.material_override = _make_foliage_wind_mat(Color(0.08, 0.22, 0.12), Color(0.17, 0.35, 0.19), 1.15, 0.028, Color(0.16, 0.30, 0.14))
	tree.add_child(crown)
	parent.add_child(tree)


static func _add_palm(parent: Node3D, pos: Vector3) -> void:
	var pack := _create_palm_meshes()
	var gy := sample_terrain_height(pos.x, pos.z) - _active_anchor_y
	var tree := Node3D.new()
	tree.position = Vector3(pos.x, gy, pos.z)
	var trunk := MeshInstance3D.new()
	trunk.mesh = pack["trunk"]
	tree.add_child(trunk)
	trunk.create_trimesh_collision()
	var crown := MeshInstance3D.new()
	crown.mesh = pack["crown"]
	crown.material_override = _make_foliage_wind_mat(Color(0.14, 0.38, 0.15), Color(0.28, 0.56, 0.21), 1.55, 0.065, Color(0.28, 0.48, 0.16))
	tree.add_child(crown)
	parent.add_child(tree)


static func _build_gateway_arch(root: Node3D, pos: Vector3) -> void:
	var arch := MeshInstance3D.new()
	arch.name = "GatewayArchLandmark"
	var torus := TorusMesh.new()
	torus.inner_radius = 16.0
	torus.outer_radius = 18.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.88, 0.94)
	mat.metallic = 0.8
	mat.roughness = 0.22
	torus.material = mat
	arch.mesh = torus
	arch.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	arch.position = pos + Vector3(0.0, 2.0, 0.0)
	root.add_child(arch)
	arch.create_trimesh_collision()


static func _build_red_rock_arch(root: Node3D, pos: Vector3) -> void:
	var arch := MeshInstance3D.new()
	arch.name = "RedRockArchLandmark"
	var torus := TorusMesh.new()
	torus.inner_radius = 9.0
	torus.outer_radius = 12.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.34, 0.18)
	mat.roughness = 0.92
	torus.material = mat
	arch.mesh = torus
	arch.position = pos + Vector3(0.0, 1.5, 0.0)
	root.add_child(arch)
	arch.create_trimesh_collision()


## Spawns a lightweight live State Environmental Twist trigger node.
static func spawn_environmental_twist(parent: Node3D, twist_id: String, center: Vector3) -> Node3D:
	var twist_root := Node3D.new()
	twist_root.name = "EnvironmentalTwist_%s" % twist_id
	twist_root.position = center
	twist_root.set_meta("twist_id", twist_id)
	twist_root.add_to_group("environmental_twists")

	var col: Color = Color(0.18, 0.92, 1.0)
	match twist_id:
		"volcanic_vents":
			col = Color(1.0, 0.32, 0.08)
		"storm_shock_chain":
			col = Color(0.32, 0.82, 1.0)
		"blizzard_whiteout":
			col = Color(0.82, 0.94, 1.0)
		"canyon_jump_pads":
			col = Color(1.0, 0.72, 0.18)
		"prairie_tailwind":
			col = Color(0.45, 1.0, 0.52)
		"emp_billboards":
			col = Color(1.0, 0.20, 0.78)

	_add_emissive_pillar(twist_root, Vector3(-12.0, 2.5, -6.0), col)
	_add_emissive_pillar(twist_root, Vector3(12.0, 2.5, -6.0), col)

	var area := Area3D.new()
	area.name = "TwistTrigger"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(28.0, 6.0, 18.0)
	cs.shape = box
	area.add_child(cs)
	twist_root.add_child(area)

	parent.add_child(twist_root)
	return twist_root


static func _add_emissive_pillar(parent: Node3D, pos: Vector3, col: Color) -> void:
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


static func _build_tactical_drop_pad() -> StaticBody3D:
	var pad := StaticBody3D.new()
	pad.name = "ArrivalPad"
	var top_y := DROP_PAD_TOP_Y
	var base_y := DROP_PAD_BASE_Y
	var skirt_h := top_y - base_y
	var skirt_cy := (top_y + base_y) * 0.5

	# 1. Matte dark gunmetal/concrete octagonal deck with deep foundation skirt (y = 0.45 down to -2.0)
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.16, 0.18, 0.21)
	deck_mat.roughness = 0.80
	deck_mat.metallic = 0.15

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

	# 2. Collision cylinder aligned to y = 0.45 top surface
	var pcol := CollisionShape3D.new()
	var pshape := CylinderShape3D.new()
	pshape.radius = 7.2
	pshape.height = skirt_h
	pcol.shape = pshape
	pcol.position = Vector3(0.0, skirt_cy, 0.0)
	pad.add_child(pcol)

	# 3. Crisp top tactical decal plane ("H" crosshair, recessed seams, perimeter hazard curb)
	var decal_mat := StandardMaterial3D.new()
	decal_mat.albedo_texture = _create_drop_pad_texture()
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

	# 4. Subtle ground-hugging perimeter trim ring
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

	# 5. Subtle grounded interaction ring (y = pad_top + 0.03m)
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

	# 6. 4 angled corner beacon pylons with soft cyan/amber glowing caps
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

	# 7. Front access ramp sloping cleanly from y = 0.45 down to terrain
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


static func _create_drop_pad_texture() -> ImageTexture:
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
			# Subtle recessed panel seams
			if d < 215.0 and (absf(p.x) < 2.0 or absf(p.y) < 2.0 or absf(absf(p.x) - 108.0) < 1.5 or absf(absf(p.y) - 108.0) < 1.5):
				img.set_pixel(x, y, seam_col)
			# Outer hazard-stripe curb ring
			if d >= 218.0 and d <= 242.0:
				var angle := atan2(p.y, p.x)
				var stripe := int(floor((angle + PI) / (TAU / 36.0))) % 2
				if stripe == 0:
					img.set_pixel(x, y, amber_col)
				else:
					img.set_pixel(x, y, Color(0.10, 0.11, 0.13, 0.92))
			# Inner crosshair ring
			elif d >= 140.0 and d <= 150.0:
				img.set_pixel(x, y, white_col)

	# Crisp central "H" landing-zone marking
	var draw_rect := func(rx: int, ry: int, rw: int, rh: int, col: Color) -> void:
		for yy in range(maxi(0, ry), mini(size, ry + rh)):
			for xx in range(maxi(0, rx), mini(size, rx + rw)):
				img.set_pixel(xx, yy, col)

	draw_rect.call(196, 176, 22, 160, white_col)
	draw_rect.call(294, 176, 22, 160, white_col)
	draw_rect.call(218, 245, 76, 22, amber_col)

	return ImageTexture.create_from_image(img)
