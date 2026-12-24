extends RefCounted
class_name StateMapBuilder

## Builds lightweight, geography-matched procedural set-pieces around each of the
## 12 US state hubs in USWorldMap. Optimized for Intel Iris Xe (no heavy shaders/shadows).

const GovernorNPCScene: PackedScene = preload("res://core/npcs/governor_npc.tscn")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const WorldProps = preload("res://core/world/world_interactive_prop.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const TERRAIN_SHADER: Shader = preload("res://core/visuals/terrain_stylized.gdshader")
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
			var d_norm := clampf(absf(Vector2(x, z + 62.0).length() - 36.0) / 78.0, 0.0, 1.0)
			var caldera := pow(1.0 - d_norm * 0.85, 1.15)
			raw_h = max_h * caldera * (0.55 + 0.45 * ridge_val) + micro_val * 0.9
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


static func _create_grass_tuft_mesh(grass_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_angles := [0.0, 1.05, 2.1, 3.14, 4.2, 5.25]
	for idx in range(blade_angles.size()):
		var ang: float = blade_angles[idx]
		var w := 0.24
		var h := 0.85 + float(idx % 3) * 0.22
		var lean := 0.22
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz * w
		var pz := dx * w
		var b0 := Vector3(-px, 0.0, -pz)
		var b1 := Vector3(px, 0.0, pz)
		var tip := Vector3(dx * lean, h, dz * lean)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(tip)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(b0)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(tip)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = grass_col.lightened(0.10)
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


static func _build_environmental_scatter(root: Node3D, hub_id: String, geo: Dictionary, grass_col: Color, rock_col: Color) -> void:
	var is_high := CombatJuice.is_high_quality()
	var rock_count := 180 if is_high else 40
	var shrub_count := 280 if is_high else 55
	var tree_count := 140 if is_high else 30
	var debris_count := 120 if is_high else 25

	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))
	var family := get_state_terrain_family(hub_id)

	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash()

	# Helper to pick grounded terrain spots avoiding pad, landmarks, and deep water
	var pick_spot := func(min_r: float, max_r: float) -> Vector3:
		for _attempt in range(12):
			var angle := rng.randf() * TAU
			var radius := rng.randf_range(min_r, max_r)
			var wx := cos(angle) * radius
			var wz := sin(angle) * radius
			if not _is_clear_of_landmarks(wx, wz, geo, 14.0):
				continue
			var wy := sample_terrain_height(wx, wz, hub_id) - _active_anchor_y
			if has_water and wy < water_level - 0.15:
				continue
			return Vector3(wx, wy, wz)
		var fallback_ang := rng.randf() * TAU
		var fallback_r := rng.randf_range(min_r, max_r)
		var fx := cos(fallback_ang) * fallback_r
		var fz := sin(fallback_ang) * fallback_r
		return Vector3(fx, sample_terrain_height(fx, fz, hub_id) - _active_anchor_y, fz)

	# 1. Mossy / layered boulders
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.instance_count = rock_count
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.3
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = rock_col
	rock_mat.roughness = 0.92
	rock_mat.metallic = 0.03
	rock_mesh.material = rock_mat
	rock_mm.mesh = rock_mesh

	for i in range(rock_count):
		var sp: Vector3 = pick_spot.call(19.0, 230.0)
		var s := rng.randf_range(0.55, 2.65)
		var tilt_x := rng.randf_range(-0.22, 0.22)
		var tilt_z := rng.randf_range(-0.22, 0.22)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, tilt_x).rotated(Vector3.FORWARD, tilt_z).scaled(Vector3(s * rng.randf_range(0.85, 1.45), s * rng.randf_range(0.48, 1.05), s * rng.randf_range(0.85, 1.45)))
		rock_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y - 0.18 * s, sp.z)))

	var rock_mmi := MultiMeshInstance3D.new()
	rock_mmi.name = "ScatterRocks"
	rock_mmi.multimesh = rock_mm
	rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rock_mmi)

	# 2. Clustered grass tufts / ferns / desert scrub
	var shrub_mm := MultiMesh.new()
	shrub_mm.transform_format = MultiMesh.TRANSFORM_3D
	shrub_mm.instance_count = shrub_count
	var shrub_col := grass_col
	if family in ["red_rock_canyon", "desert_neon", "texas_plains"]:
		shrub_col = Color(0.36, 0.40, 0.20)
	shrub_mm.mesh = _create_grass_tuft_mesh(shrub_col)

	for i in range(shrub_count):
		var sp: Vector3 = pick_spot.call(17.5, 195.0)
		var s := rng.randf_range(0.75, 1.85)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.3), s * rng.randf_range(0.75, 1.35), s * rng.randf_range(0.9, 1.3)))
		shrub_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y - 0.04, sp.z)))

	var shrub_mmi := MultiMeshInstance3D.new()
	shrub_mmi.name = "ScatterShrubs"
	shrub_mmi.multimesh = shrub_mm
	shrub_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shrub_mmi)

	# 3. Biome trees (pines, palms, cacti, or dead industrial trunks)
	var is_palm_biome := family in ["florida_bay", "hawaii_caldera", "california_coast"]
	var is_desert_biome := family in ["red_rock_canyon", "desert_neon"]
	var is_industrial_biome := family in ["great_lakes", "nyc_hero"]

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = tree_count
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.radial_segments = 7
	trunk_mesh.top_radius = 0.20 if is_palm_biome else (0.28 if is_desert_biome else 0.22)
	trunk_mesh.bottom_radius = 0.34 if is_palm_biome else (0.34 if is_desert_biome else 0.38)
	trunk_mesh.height = 6.2 if is_palm_biome else (3.6 if is_desert_biome else 4.2)
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.24, 0.42, 0.18) if is_desert_biome else (Color(0.24, 0.24, 0.25) if is_industrial_biome else Color(0.32, 0.21, 0.13))
	trunk_mat.roughness = 0.90
	trunk_mesh.material = trunk_mat
	trunk_mm.mesh = trunk_mesh

	var crown_mm := MultiMesh.new()
	crown_mm.transform_format = MultiMesh.TRANSFORM_3D
	crown_mm.instance_count = tree_count
	var crown_mesh: Mesh
	var crown_mat := StandardMaterial3D.new()
	crown_mat.roughness = 0.88
	if is_palm_biome:
		var pm := SphereMesh.new()
		pm.radius = 2.1
		pm.height = 1.05
		pm.radial_segments = 8
		pm.rings = 4
		crown_mat.albedo_color = Color(0.18, 0.44, 0.20)
		pm.material = crown_mat
		crown_mesh = pm
	elif is_desert_biome:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.22
		cm.bottom_radius = 0.24
		cm.height = 1.8
		cm.radial_segments = 7
		crown_mat.albedo_color = Color(0.26, 0.46, 0.20)
		cm.material = crown_mat
		crown_mesh = cm
	elif is_industrial_biome:
		var dm := BoxMesh.new()
		dm.size = Vector3(1.6, 0.28, 0.28)
		crown_mat.albedo_color = Color(0.24, 0.24, 0.26)
		dm.material = crown_mat
		crown_mesh = dm
	else:
		var pine_m := CylinderMesh.new()
		pine_m.top_radius = 0.12
		pine_m.bottom_radius = 2.1
		pine_m.height = 6.2
		pine_m.radial_segments = 7
		crown_mat.albedo_color = Color(0.11, 0.28, 0.15)
		pine_m.material = crown_mat
		crown_mesh = pine_m
	crown_mm.mesh = crown_mesh

	var trunk_h := trunk_mesh.height
	for i in range(tree_count):
		var sp: Vector3 = pick_spot.call(22.0, 215.0)
		var s := rng.randf_range(0.78, 1.55)
		var yaw := rng.randf() * TAU
		var lean_x := rng.randf_range(-0.08, 0.08)
		var lean_z := rng.randf_range(-0.08, 0.08)
		var tb := Basis().rotated(Vector3.UP, yaw).rotated(Vector3.RIGHT, lean_x).rotated(Vector3.FORWARD, lean_z).scaled(Vector3.ONE * s)
		trunk_mm.set_instance_transform(i, Transform3D(tb, Vector3(sp.x, sp.y + (trunk_h * 0.46) * s, sp.z)))

		if is_desert_biome:
			var arm_off := tb * Vector3(0.45, 0.65, 0.0)
			var ab := tb.rotated(Vector3.FORWARD, 0.45)
			crown_mm.set_instance_transform(i, Transform3D(ab, Vector3(sp.x, sp.y + 1.8 * s, sp.z) + arm_off))
		elif is_palm_biome:
			crown_mm.set_instance_transform(i, Transform3D(tb, Vector3(sp.x, sp.y + trunk_h * 0.94 * s, sp.z)))
		elif is_industrial_biome:
			crown_mm.set_instance_transform(i, Transform3D(tb.rotated(Vector3.FORWARD, 0.35), Vector3(sp.x, sp.y + trunk_h * 0.72 * s, sp.z)))
		else:
			crown_mm.set_instance_transform(i, Transform3D(tb, Vector3(sp.x, sp.y + (trunk_h * 0.45 + 2.8) * s, sp.z)))

	var trunk_mmi := MultiMeshInstance3D.new()
	trunk_mmi.name = "ScatterTreeTrunks"
	trunk_mmi.multimesh = trunk_mm
	trunk_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trunk_mmi)

	var crown_mmi := MultiMeshInstance3D.new()
	crown_mmi.name = "ScatterTreeCrowns"
	crown_mmi.multimesh = crown_mm
	crown_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crown_mmi)

	# 4. Road debris / weathered concrete slabs & perimeter pylons
	var debris_mm := MultiMesh.new()
	debris_mm.transform_format = MultiMesh.TRANSFORM_3D
	debris_mm.instance_count = debris_count
	var debris_mesh := BoxMesh.new()
	debris_mesh.size = Vector3(1.15, 0.34, 0.68)
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.28, 0.30, 0.32)
	debris_mat.roughness = 0.78
	debris_mat.metallic = 0.22
	debris_mesh.material = debris_mat
	debris_mm.mesh = debris_mesh

	for i in range(debris_count):
		var sp: Vector3 = pick_spot.call(20.0, 185.0)
		var s := rng.randf_range(0.65, 1.5)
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
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))

	# 8 climbable POIs distributed around 8 angular sectors (45deg apart)
	var poi_types: Array[String] = [
		"containers_2", "watchtower", "rock_outcrop", "containers_3",
		"overpass", "watchtower", "containers_2", "rock_outcrop",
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
		match poi_types[i]:
			"containers_2":
				_build_stacked_containers(root, hub_id, candidate, 2, yaw, rng)
			"containers_3":
				_build_stacked_containers(root, hub_id, candidate, 3, yaw, rng)
			"watchtower":
				_build_watchtower(root, hub_id, candidate, yaw, state_name)
			"rock_outcrop":
				_build_stepped_rock_outcrop(root, hub_id, candidate, rock_col, yaw, rng)
			"overpass":
				_build_broken_overpass(root, hub_id, candidate, yaw)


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
	if not geo.is_empty() and str(geo.get("landmark_type", "")) != "nyc_hero":
		terrain_mesh = _build_heightmap_terrain(root, hub_id, geo)
		if bool(geo.get("has_water", false)):
			var wl := float(geo.get("water_level", -0.5))
			_add_water_plane(root, Vector3(0.0, wl, 0.0), Vector2(TERRAIN_SIZE, TERRAIN_SIZE), Color(0.08, 0.42, 0.62, 0.78))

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
	var family := get_state_terrain_family(hub_id)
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
		"geography": geo,
		"landmark_id": lm_id,
		"landmark_name": lm_name,
		"landmarks": landmark_positions,
		"scheme_prop": scheme_prop,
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


static func _build_signature_landmark(root: Node3D, lm_type: String, pos: Vector3) -> void:
	var node := Node3D.new()
	node.name = "SignatureLandmark_%s" % lm_type
	node.position = pos
	root.add_child(node)
	match lm_type:
		"rocket_test_stand", "launch_pad":
			_add_box(node, Vector3(0.0, 10.0, 0.0), Vector3(2.8, 20.0, 2.8), Color(0.88, 0.90, 0.94), false)
			_add_box(node, Vector3(0.0, 22.0, 0.0), Vector3(1.6, 5.0, 1.6), Color(0.90, 0.25, 0.18), false)
			_add_emissive_pillar(node, Vector3(3.2, 7.0, 0.0), Color(1.0, 0.55, 0.16))
		"glacier_pipeline":
			_add_box(node, Vector3(0.0, 3.5, 0.0), Vector3(38.0, 1.8, 1.8), Color(0.72, 0.80, 0.88), false)
			for px in [-14.0, 0.0, 14.0]:
				_add_box(node, Vector3(px, 1.8, 0.0), Vector3(1.2, 3.6, 1.2), Color(0.42, 0.50, 0.58), false)
		"canyon_span", "causeway_bridge", "twin_tower_bridge", "gorge_bridge", "foundry_bridge", "suspension_bridge_red":
			var deck_col := Color(0.84, 0.26, 0.18) if lm_type == "suspension_bridge_red" else Color(0.72, 0.76, 0.80)
			_add_box(node, Vector3(0.0, 5.5, 0.0), Vector3(44.0, 1.1, 5.0), deck_col, false)
			for px in [-14.0, 14.0]:
				_add_box(node, Vector3(px, 11.0, 0.0), Vector3(2.0, 18.0, 2.4), deck_col, false)
		"diamond_dome", "peach_dome", "cheese_dome":
			var dcol := Color(0.96, 0.62, 0.24) if lm_type == "peach_dome" else (Color(0.95, 0.84, 0.28) if lm_type == "cheese_dome" else Color(0.78, 0.90, 0.98))
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 9.0
			sm.height = 10.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = dcol
			mat.roughness = 0.28
			mat.metallic = 0.35
			sm.material = mat
			dome.mesh = sm
			dome.position = Vector3(0.0, 4.0, 0.0)
			node.add_child(dome)
		"summit_observatory", "space_needle", "colonial_spire", "toll_spire", "radar_tower":
			_add_box(node, Vector3(0.0, 11.0, 0.0), Vector3(2.4, 22.0, 2.4), Color(0.86, 0.90, 0.95), false)
			_add_emissive_pillar(node, Vector3(0.0, 23.0, 0.0), Color(0.22, 0.92, 1.0))
		"volcanic_caldera", "crater_overlook", "geyser_basin":
			_add_mountain_peak(node, Vector3(0.0, 8.0, 0.0), 16.0, 18.0, Color(0.24, 0.20, 0.18), Color(1.0, 0.38, 0.12))
			_add_emissive_pillar(node, Vector3(0.0, 16.0, 0.0), Color(1.0, 0.42, 0.10))
		"lighthouse":
			_add_box(node, Vector3(0.0, 8.0, 0.0), Vector3(4.2, 16.0, 4.2), Color(0.95, 0.95, 0.96), false)
			_add_box(node, Vector3(0.0, 11.5, 0.0), Vector3(4.5, 3.2, 4.5), Color(0.86, 0.16, 0.16), false)
			_add_emissive_pillar(node, Vector3(0.0, 17.5, 0.0), Color(1.0, 0.94, 0.45))
		"ferris_pier":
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
		"wind_turbine_array", "oil_windmill":
			for tx in [-10.0, 0.0, 10.0]:
				_add_box(node, Vector3(tx, 9.0, 0.0), Vector3(0.9, 18.0, 0.9), Color(0.94, 0.96, 0.98), false)
				_add_box(node, Vector3(tx, 18.0, 0.6), Vector3(8.0, 0.6, 0.4), Color(0.98, 0.86, 0.32), false)
		"dish_array":
			for dx in [-10.0, 0.0, 10.0]:
				_add_box(node, Vector3(dx, 3.0, 0.0), Vector3(1.6, 6.0, 1.6), Color(0.80, 0.82, 0.86), false)
				_add_box(node, Vector3(dx, 6.5, 0.5), Vector3(5.5, 0.7, 5.5), Color(0.92, 0.94, 0.98), false)
		"refinery_derrick", "energy_derrick":
			_add_box(node, Vector3(0.0, 10.0, 0.0), Vector3(3.2, 20.0, 3.2), Color(0.28, 0.24, 0.20), false)
			_add_box(node, Vector3(0.0, 20.5, 0.0), Vector3(7.0, 1.4, 1.4), Color(0.95, 0.55, 0.16), false)
		"neon_marquee", "music_amphitheater":
			_add_box(node, Vector3(0.0, 7.0, 0.0), Vector3(22.0, 10.0, 2.5), Color(0.14, 0.12, 0.22), false)
			_add_emissive_pillar(node, Vector3(-11.5, 7.0, 1.2), Color(1.0, 0.18, 0.68))
			_add_emissive_pillar(node, Vector3(11.5, 7.0, 1.2), Color(0.18, 0.92, 1.0))
		"cliff_monument":
			_add_box(node, Vector3(0.0, 9.0, 0.0), Vector3(28.0, 16.0, 9.0), Color(0.76, 0.74, 0.70), false)
		"cloud_mirror":
			var bean := MeshInstance3D.new()
			var bs := SphereMesh.new()
			bs.radius = 6.5
			bs.height = 8.0
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.86, 0.90, 0.96)
			bmat.metallic = 0.95
			bmat.roughness = 0.08
			bs.material = bmat
			bean.mesh = bs
			bean.position = Vector3(0.0, 4.0, 0.0)
			node.add_child(bean)
		_:
			_add_box(node, Vector3(0.0, 6.0, 0.0), Vector3(14.0, 12.0, 6.0), Color(0.72, 0.76, 0.82), false)
			_add_emissive_pillar(node, Vector3(0.0, 13.0, 0.0), Color(0.22, 0.90, 1.0))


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
	# Turquoise bay water plane
	_add_water_plane(root, Vector3(0.0, -0.6, -55.0), Vector2(220.0, 140.0), Color(0.06, 0.72, 0.78, 0.82))
	# Sandy shoreline strip
	_add_box(root, Vector3(0.0, -0.25, -14.0), Vector3(110.0, 0.5, 42.0), Color(0.90, 0.82, 0.60), true)
	# Suspension causeway bridge
	if include_causeway:
		_add_box(root, Vector3(0.0, 1.8, -48.0), Vector3(84.0, 0.8, 7.0), Color(0.72, 0.74, 0.78), true)
		for px in [-28.0, 0.0, 28.0]:
			_add_box(root, Vector3(px, 8.0, -48.0), Vector3(1.6, 16.0, 1.8), Color(0.88, 0.90, 0.94), false)
	# Stylized palm silhouettes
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
	# Stylized pine clusters
	var pine_spots := [
		Vector3(-16.0, 0.0, -18.0), Vector3(-22.0, 0.0, -28.0),
		Vector3(18.0, 0.0, -16.0), Vector3(26.0, 0.0, -24.0),
		Vector3(-12.0, 0.0, -38.0), Vector3(14.0, 0.0, -36.0),
	]
	for p in pine_spots:
		_add_pine(root, p)


static func _build_pacific_nw(root: Node3D) -> void:
	# Puget Sound water inlet
	_add_water_plane(root, Vector3(-42.0, -0.5, -40.0), Vector2(120.0, 160.0), Color(0.14, 0.32, 0.40, 0.86))
	# Distant volcanic snow peak silhouette
	_add_mountain_peak(root, Vector3(46.0, 30.0, -82.0), 34.0, 74.0, Color(0.28, 0.32, 0.36), Color(0.90, 0.93, 0.96))
	# Evergreen hillside trees
	for i in range(8):
		var angle := float(i) * 0.78
		var pos := Vector3(cos(angle) * 26.0 + 10.0, 0.0, sin(angle) * 22.0 - 24.0)
		_add_pine(root, pos)


static func _build_desert_canyon(root: Node3D, neon_strip: bool) -> void:
	var mesa_col := Color(0.76, 0.36, 0.22)
	var mesas := [
		{"pos": Vector3(-38.0, 8.0, -44.0), "size": Vector3(28.0, 16.0, 18.0)},
		{"pos": Vector3(36.0, 10.0, -48.0), "size": Vector3(32.0, 20.0, 20.0)},
		{"pos": Vector3(0.0, 12.0, -68.0), "size": Vector3(54.0, 24.0, 22.0)},
	]
	for m in mesas:
		_add_box(root, m["pos"], m["size"], mesa_col, false)
	if neon_strip:
		for nx in [-14.0, 14.0]:
			_add_emissive_pillar(root, Vector3(nx, 6.0, -24.0), Color(1.0, 0.16, 0.62))


static func _build_california_coast(root: Node3D) -> void:
	_add_water_plane(root, Vector3(-52.0, -0.8, -32.0), Vector2(120.0, 160.0), Color(0.08, 0.42, 0.68, 0.85))
	# Golden bridge silhouette
	_add_box(root, Vector3(-28.0, 6.0, -52.0), Vector3(68.0, 1.0, 6.0), Color(0.84, 0.26, 0.18), false)
	for px in [-42.0, -14.0]:
		_add_box(root, Vector3(px, 14.0, -52.0), Vector3(1.8, 28.0, 2.0), Color(0.88, 0.30, 0.20), false)
	for p in [Vector3(16.0, 0.0, -16.0), Vector3(24.0, 0.0, -26.0)]:
		_add_palm(root, p)


static func _build_great_lakes_skyline(root: Node3D) -> void:
	_add_water_plane(root, Vector3(48.0, -0.5, -36.0), Vector2(120.0, 160.0), Color(0.16, 0.36, 0.56, 0.84))
	for i in range(5):
		var h := 22.0 + float((i * 11) % 24)
		_add_box(root, Vector3(-36.0 + float(i) * 14.0, h * 0.5, -58.0), Vector3(10.0, h, 10.0), Color(0.18, 0.24, 0.34), false)


static func _build_texas_plains(root: Node3D) -> void:
	_add_box(root, Vector3(0.0, 5.0, -68.0), Vector3(88.0, 10.0, 20.0), Color(0.68, 0.52, 0.34), false)
	# Energy / oil rig silhouettes
	for rx in [-28.0, 28.0]:
		_add_box(root, Vector3(rx, 8.0, -30.0), Vector3(2.4, 16.0, 2.4), Color(0.28, 0.24, 0.20), false)
		_add_box(root, Vector3(rx, 16.5, -30.0), Vector3(6.5, 1.4, 1.4), Color(0.95, 0.55, 0.16), false)


static func _build_new_england_harbor(root: Node3D) -> void:
	_add_water_plane(root, Vector3(42.0, -0.5, -42.0), Vector2(120.0, 150.0), Color(0.12, 0.28, 0.42, 0.85))
	# Red-brick harbor warehouse silhouettes
	for bx in [-26.0, -8.0]:
		_add_box(root, Vector3(bx, 6.0, -52.0), Vector3(14.0, 12.0, 10.0), Color(0.52, 0.22, 0.18), false)


static func _build_capitol_plaza(root: Node3D) -> void:
	# Monumental white marble obelisk & columns
	_add_box(root, Vector3(0.0, 22.0, -64.0), Vector3(6.0, 44.0, 6.0), Color(0.90, 0.90, 0.92), false)
	for cx in [-18.0, -9.0, 9.0, 18.0]:
		_add_box(root, Vector3(cx, 5.5, -52.0), Vector3(2.0, 11.0, 2.0), Color(0.86, 0.86, 0.88), false)


static func _build_alaska_fjord(root: Node3D) -> void:
	_add_water_plane(root, Vector3(0.0, -0.6, -54.0), Vector2(220.0, 150.0), Color(0.08, 0.34, 0.52, 0.88))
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
	_add_water_plane(root, Vector3(0.0, -0.8, -48.0), Vector2(240.0, 180.0), Color(0.06, 0.52, 0.76, 0.86))
	_add_mountain_peak(root, Vector3(0.0, 20.0, -66.0), 36.0, 44.0, Color(0.22, 0.18, 0.16), Color(0.96, 0.36, 0.10))
	_add_emissive_pillar(root, Vector3(0.0, 28.0, -66.0), Color(1.0, 0.38, 0.08))
	for p in [Vector3(-18.0, 0.0, -14.0), Vector3(18.0, 0.0, -14.0), Vector3(-24.0, 0.0, -24.0), Vector3(24.0, 0.0, -24.0)]:
		_add_palm(root, p)


static func _build_bayou_swamp(root: Node3D) -> void:
	_add_water_plane(root, Vector3(0.0, -0.45, -36.0), Vector2(200.0, 140.0), Color(0.14, 0.32, 0.22, 0.82))
	for sx in [-22.0, 22.0]:
		_add_box(root, Vector3(sx, 2.2, -26.0), Vector3(9.0, 0.8, 7.0), Color(0.42, 0.28, 0.16), true)
		_add_box(root, Vector3(sx - 3.5, 0.8, -26.0), Vector3(0.6, 2.8, 0.6), Color(0.32, 0.20, 0.10), false)
		_add_box(root, Vector3(sx + 3.5, 0.8, -26.0), Vector3(0.6, 2.8, 0.6), Color(0.32, 0.20, 0.10), false)
	for p in [Vector3(-14.0, 0.0, -18.0), Vector3(14.0, 0.0, -18.0)]:
		_add_pine(root, p)


static func _build_prairie_wind(root: Node3D) -> void:
	_add_box(root, Vector3(0.0, -0.35, -36.0), Vector3(140.0, 0.4, 90.0), Color(0.76, 0.66, 0.34), true)
	# Grain silos & wind turbine masts
	for sx in [-30.0, 30.0]:
		_add_box(root, Vector3(sx, 6.0, -48.0), Vector3(5.0, 12.0, 5.0), Color(0.82, 0.84, 0.86), false)
	for tx in [-16.0, 16.0]:
		_add_box(root, Vector3(tx, 11.0, -56.0), Vector3(0.9, 22.0, 0.9), Color(0.92, 0.94, 0.96), false)
		_add_box(root, Vector3(tx, 22.0, -55.0), Vector3(10.0, 0.7, 0.5), Color(0.96, 0.98, 1.0), false)


static func _build_new_england_lighthouse(root: Node3D) -> void:
	_add_water_plane(root, Vector3(44.0, -0.5, -44.0), Vector2(130.0, 150.0), Color(0.10, 0.28, 0.44, 0.86))
	# Red & white striped lighthouse
	_add_box(root, Vector3(24.0, 7.0, -48.0), Vector3(4.5, 14.0, 4.5), Color(0.92, 0.92, 0.94), false)
	_add_box(root, Vector3(24.0, 11.0, -48.0), Vector3(4.7, 3.0, 4.7), Color(0.82, 0.16, 0.16), false)
	_add_emissive_pillar(root, Vector3(24.0, 15.5, -48.0), Color(1.0, 0.92, 0.45))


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


static func _add_water_plane(parent: Node3D, pos: Vector3, sz: Vector2, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.42
	mat.metallic_specular = 0.85
	pm.material = mat
	mi.mesh = pm
	mi.position = pos
	parent.add_child(mi)


static func _add_mountain_peak(parent: Node3D, pos: Vector3, radius: float, height: float, rock_col: Color, snow_col: Color) -> void:
	var rock := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.18
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 7
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = rock_col
	rmat.roughness = 0.95
	cyl.material = rmat
	rock.mesh = cyl
	rock.position = pos
	parent.add_child(rock)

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


static func _add_pine(parent: Node3D, pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.22
	tm.bottom_radius = 0.30
	tm.height = 3.0
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.32, 0.20, 0.12)
	tm.material = tmat
	trunk.mesh = tm
	trunk.position = pos + Vector3(0.0, 1.5, 0.0)
	parent.add_child(trunk)

	var crown := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 2.0
	cm.height = 5.5
	cm.radial_segments = 6
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.10, 0.34, 0.20)
	cmat.roughness = 0.9
	cm.material = cmat
	crown.mesh = cm
	crown.position = pos + Vector3(0.0, 4.8, 0.0)
	parent.add_child(crown)


static func _add_palm(parent: Node3D, pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.18
	tm.bottom_radius = 0.30
	tm.height = 7.0
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.48, 0.36, 0.22)
	tm.material = tmat
	trunk.mesh = tm
	trunk.position = pos + Vector3(0.0, 3.5, 0.0)
	parent.add_child(trunk)

	var fronds := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 2.1
	fm.height = 1.1
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.18, 0.62, 0.28)
	fmat.roughness = 0.85
	fm.material = fmat
	fronds.mesh = fm
	fronds.position = pos + Vector3(0.0, 7.1, 0.0)
	parent.add_child(fronds)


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
