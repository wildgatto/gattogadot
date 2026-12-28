extends RefCounted
class_name StateTerrainBuilder

## Geography loading, cached noise banks, terrain height sampling, heightmap mesh
## generation, water basins, and biome color/theme tables for state hubs.

const TERRAIN_SHADER: Shader = preload("res://core/visuals/terrain_stylized.gdshader")
const WATER_SHADER: Shader = preload("res://core/visuals/stylized_water.gdshader")
const TERRAIN_DIFF_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_diff_2k.jpg")
const TERRAIN_NOR_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_nor_gl_2k.jpg")
const TERRAIN_ROUGH_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_rough_2k.jpg")
const TERRAIN_PEAK_DIFF_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_diff_2k.jpg")
const TERRAIN_PEAK_NOR_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_nor_gl_2k.jpg")
const TERRAIN_PEAK_ROUGH_TEX: Texture2D = preload("res://packs/base_campaign/assets/textures/terrain/snow_02_rough_2k.jpg")

const TEX_DESERT_REDROCK_PATH: String = "res://packs/base_campaign/assets/textures/tex_desert_redrock.jpg"
const TEX_GRASS_HEARTLAND_PATH: String = "res://packs/base_campaign/assets/textures/tex_grass_heartland.jpg"
const TEX_SNOW_TUNDRA_PATH: String = "res://packs/base_campaign/assets/textures/tex_snow_tundra.jpg"
const TEX_BAYOU_MUD_PATH: String = "res://packs/base_campaign/assets/textures/tex_bayou_mud.jpg"
const STATE_GEOGRAPHY_PATH: String = "res://packs/base_campaign/data/state_geography.json"

const TERRAIN_SIZE: float = 640.0
const TERRAIN_GRID: int = 112
const TERRAIN_GRID_LOW: int = 56
const PLATEAU_INNER_RADIUS: float = 15.0
const PLATEAU_OUTER_RADIUS: float = 28.0
const LANDMARK_PLATEAU_INNER: float = 14.0
const LANDMARK_PLATEAU_OUTER: float = 28.0
const DROP_PAD_TOP_Y: float = 0.45
const DROP_PAD_BASE_Y: float = -2.0
const OUTLINE_INNER_MARGIN: float = 14.0
const OUTLINE_OUTER_FALLOFF: float = 28.0
const ROAD_FLAT_HALF: float = 6.4
const ROAD_OUTER_BLEND: float = 17.0
const ROAD_SMOOTH_SPACING: float = 8.0
const CITY_PLATEAU_INNER: float = 11.0
const CITY_PLATEAU_OUTER: float = 24.0

static var geo_loaded: bool = false
static var geo_by_hub: Dictionary = {}
static var active_geo: Dictionary = {}
static var active_anchor_y: float = 0.0
static var noise_cache: Dictionary = {}
static var trimesh_shape_cache: Dictionary = {}
static var _outline_cache: Dictionary = {}
static var _highway_cache: Dictionary = {}


static func get_effective_terrain_grid() -> int:
	return TERRAIN_GRID if CombatJuice.is_high_quality() else TERRAIN_GRID_LOW


static func ensure_geo_loaded() -> void:
	if geo_loaded:
		return
	geo_loaded = true
	geo_by_hub.clear()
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
					geo_by_hub[str(d.get("hub_id", ""))] = d


static func get_state_geography(hub_id: String) -> Dictionary:
	ensure_geo_loaded()
	var rid := USWorldMap.resolve_hub_id(hub_id)
	if geo_by_hub.has(rid):
		return (geo_by_hub[rid] as Dictionary).duplicate(true)
	if geo_by_hub.has(hub_id):
		return (geo_by_hub[hub_id] as Dictionary).duplicate(true)
	return {}


static func get_noise_bank(hub_id: String, nscale: float) -> Dictionary:
	var key := "%s:%.4f" % [hub_id, nscale]
	if noise_cache.has(key):
		return noise_cache[key] as Dictionary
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
	noise_cache[key] = bank
	return bank


static func smooth_terrace(v: float, steps: float = 4.0) -> float:
	var s := clampf(v, 0.0, 1.0) * steps
	var base := floorf(s)
	var frac := smoothstep(0.18, 0.82, s - base)
	return (base + frac) / steps


## Subdivides a closed 2D polygon using centripetal Catmull-Rom interpolation (~target_spacing meters)
## so curved highways have smooth bends without overshooting or self-intersecting corners.
static func smooth_closed_loop_xz(ctrl_pts: PackedVector2Array, target_spacing: float = ROAD_SMOOTH_SPACING) -> PackedVector2Array:
	var n := ctrl_pts.size()
	if n < 3:
		return ctrl_pts.duplicate()
	var out := PackedVector2Array()
	var spacing := maxf(target_spacing, 4.0)
	for i in range(n):
		var p0 := ctrl_pts[(i - 1 + n) % n]
		var p1 := ctrl_pts[i]
		var p2 := ctrl_pts[(i + 1) % n]
		var p3 := ctrl_pts[(i + 2) % n]
		var seg_len := p1.distance_to(p2)
		if seg_len < 0.01:
			continue
		var steps := maxi(2, int(ceil(seg_len / spacing)))
		var t0 := 0.0
		var t1 := t0 + maxf(pow(p0.distance_to(p1), 0.5), 0.05)
		var t2 := t1 + maxf(pow(seg_len, 0.5), 0.05)
		var t3 := t2 + maxf(pow(p2.distance_to(p3), 0.5), 0.05)
		for s in range(steps):
			var u := float(s) / float(steps)
			var t := lerpf(t1, t2, u)
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			var c := b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))
			out.append(c)
	return out


static func _get_outline_data(hub_id: String, geo: Dictionary) -> Dictionary:
	if _outline_cache.has(hub_id):
		return _outline_cache[hub_id] as Dictionary
	var poly := PackedVector2Array()
	var raw_outline: Variant = geo.get("state_outline", [])
	if raw_outline is Array:
		for pt in (raw_outline as Array):
			if pt is Array and (pt as Array).size() >= 2:
				poly.append(Vector2(float(pt[0]), float(pt[1])))
	var has_outline := poly.size() >= 3
	var bounds := Rect2()
	if has_outline:
		var min_x := poly[0].x
		var max_x := poly[0].x
		var min_z := poly[0].y
		var max_z := poly[0].y
		for i in range(1, poly.size()):
			min_x = minf(min_x, poly[i].x)
			max_x = maxf(max_x, poly[i].x)
			min_z = minf(min_z, poly[i].y)
			max_z = maxf(max_z, poly[i].y)
		bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
	var data := {
		"has_outline": has_outline,
		"poly": poly,
		"bounds": bounds,
	}
	_outline_cache[hub_id] = data
	return data


static func _point_in_poly_xz(px: float, pz: float, poly: PackedVector2Array) -> bool:
	var n := poly.size()
	var inside := false
	var j := n - 1
	for i in range(n):
		var xi := poly[i].x
		var zi := poly[i].y
		var xj := poly[j].x
		var zj := poly[j].y
		if ((zi > pz) != (zj > pz)) and (px < (xj - xi) * (pz - zi) / (zj - zi + 0.0000001) + xi):
			inside = not inside
		j = i
	return inside


static func _signed_poly_dist_xz(px: float, pz: float, outline_data: Dictionary) -> float:
	var bounds: Rect2 = outline_data["bounds"]
	var dx_box := maxf(bounds.position.x - px, maxf(0.0, px - bounds.end.x))
	var dz_box := maxf(bounds.position.y - pz, maxf(0.0, pz - bounds.end.y))
	if dx_box * dx_box + dz_box * dz_box > OUTLINE_OUTER_FALLOFF * OUTLINE_OUTER_FALLOFF:
		return -OUTLINE_OUTER_FALLOFF - 1.0
	var poly: PackedVector2Array = outline_data["poly"]
	var n := poly.size()
	var min_dsq := INF
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var vx := b.x - a.x
		var vz := b.y - a.y
		var wx := px - a.x
		var wz := pz - a.y
		var len_sq := vx * vx + vz * vz
		var dsq := 0.0
		if len_sq < 0.000001:
			dsq = wx * wx + wz * wz
		else:
			var t := clampf((wx * vx + wz * vz) / len_sq, 0.0, 1.0)
			var cx := a.x + vx * t - px
			var cz := a.y + vz * t - pz
			dsq = cx * cx + cz * cz
		if dsq < min_dsq:
			min_dsq = dsq
	var d := sqrt(min_dsq)
	return d if _point_in_poly_xz(px, pz, poly) else -d


static func _sample_shaped_height_no_roads(x: float, z: float, effective_hub: String, geo: Dictionary) -> float:
	var max_h := float(geo.get("max_height", 12.0))
	if max_h <= 0.01:
		return 0.0
	var profile := str(geo.get("elevation_profile", "rolling_hills"))
	var nscale := float(geo.get("noise_scale", 0.018))
	var rdir_rad := deg_to_rad(float(geo.get("ridge_direction", 0.0)))
	var rx := x * cos(rdir_rad) - z * sin(rdir_rad)
	var rz := x * sin(rdir_rad) + z * cos(rdir_rad)

	var bank := get_noise_bank(effective_hub, nscale)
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
			var mesa_blend := smooth_terrace(fbm_val * 0.62 + ridge_val * 0.38, 5.0)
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
			var hummock := smooth_terrace(fbm_val, 3.0) * 0.55 + fbm_val * 0.45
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
			var dune_terrace := smooth_terrace(ridge_val * 0.55 + fbm_val * 0.45, 4.0)
			raw_h = max_h * (0.10 + 0.90 * dune_terrace) + micro_val * 0.6
		"great_plains":
			var swell := fbm_val * 0.78 + ridge_val * 0.22
			raw_h = max_h * (0.12 + 0.64 * swell) + micro_val * 0.45
		_:
			var rolling := fbm_val * 0.68 + ridge_val * 0.32
			raw_h = max_h * (0.14 + 0.86 * rolling) + micro_val * 0.65

	# Shape footprint to match the real state silhouette when state_outline is present.
	var outline_data := _get_outline_data(effective_hub, geo)
	if bool(outline_data["has_outline"]):
		var sd := _signed_poly_dist_xz(x, z, outline_data)
		var has_water := bool(geo.get("has_water", false))
		var water_level := float(geo.get("water_level", -0.5))
		var edge_h := (water_level + 0.55) if has_water else (0.8 + micro_val * 0.22)
		var outer_h := (water_level - 2.4 + micro_val * 0.25) if has_water else (-3.5 + micro_val * 0.25)
		if sd < 0.0:
			var falloff := smoothstep(0.0, OUTLINE_OUTER_FALLOFF, -sd)
			raw_h = lerpf(edge_h, outer_h, falloff)
		elif sd < OUTLINE_INNER_MARGIN:
			var edge_blend := smoothstep(0.0, OUTLINE_INNER_MARGIN, sd)
			raw_h = lerpf(edge_h, raw_h, edge_blend)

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
						h = h * 0.15
						break
					elif ld < LANDMARK_PLATEAU_OUTER:
						var lblend := smoothstep(LANDMARK_PLATEAU_INNER, LANDMARK_PLATEAU_OUTER, ld)
						h = lerpf(h * 0.15, h, lblend)
	# Keep roadbed grading smooth around each city's mini-district cluster too
	var cities_arr: Variant = geo.get("cities", [])
	if cities_arr is Array:
		for ce in (cities_arr as Array):
			if ce is Dictionary:
				var coff: Variant = (ce as Dictionary).get("offset", [])
				if coff is Array and (coff as Array).size() >= 2:
					var cd := Vector2(x - float(coff[0]), z - float(coff[1])).length()
					if cd < CITY_PLATEAU_OUTER:
						var cblend := 1.0 - smoothstep(CITY_PLATEAU_INNER, CITY_PLATEAU_OUTER, cd)
						var c_ref := maxf(h, 0.0) if bool(geo.get("has_water", false)) else h
						h = lerpf(h, c_ref * 0.85, cblend * 0.25)
	return h


## Returns cached smoothed highway ring and pre-sampled roadbed segment heights for hub_id.
static func get_highway_cache(hub_id: String, geo: Dictionary) -> Dictionary:
	if _highway_cache.has(hub_id):
		return _highway_cache[hub_id] as Dictionary
	var loops_xz: Array[PackedVector2Array] = []
	var route_ids := PackedStringArray()
	var loop_legs: Array = []
	var segs_a := PackedVector2Array()
	var segs_b := PackedVector2Array()
	var segs_ya := PackedFloat32Array()
	var segs_yb := PackedFloat32Array()
	var has_highways := false
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF

	var raw_hws: Variant = geo.get("highways", [])
	if raw_hws is Array and not (raw_hws as Array).is_empty():
		var has_water := bool(geo.get("has_water", false))
		var min_road_y := (float(geo.get("water_level", -0.5)) + 0.48) if has_water else -9999.0
		for entry in (raw_hws as Array):
			if not (entry is Dictionary):
				continue
			var hw := entry as Dictionary
			var raw_pts: Variant = hw.get("points", [])
			if not (raw_pts is Array) or (raw_pts as Array).size() < 3:
				continue
			var ctrl := PackedVector2Array()
			for pt in (raw_pts as Array):
				if pt is Array and (pt as Array).size() >= 2:
					ctrl.append(Vector2(float(pt[0]), float(pt[1])))
			if ctrl.size() < 3:
				continue
			var smooth_pts := smooth_closed_loop_xz(ctrl, ROAD_SMOOTH_SPACING)
			var cnt := smooth_pts.size()
			if cnt < 3:
				continue
			has_highways = true
			loops_xz.append(smooth_pts)
			route_ids.append(str(hw.get("route_id", "HWY")))
			var raw_legs: Variant = hw.get("legs", [])
			loop_legs.append((raw_legs as Array).duplicate(true) if raw_legs is Array else [])

			var heights := PackedFloat32Array()
			heights.resize(cnt)
			for i in range(cnt):
				var p := smooth_pts[i]
				var py := _sample_shaped_height_no_roads(p.x, p.y, hub_id, geo)
				if has_water:
					py = maxf(py, min_road_y)
				heights[i] = py
				min_x = minf(min_x, p.x)
				max_x = maxf(max_x, p.x)
				min_z = minf(min_z, p.y)
				max_z = maxf(max_z, p.y)

			# Four circular smoothing passes along the centerline for silky highway grades
			for _pass in range(4):
				var next_h := PackedFloat32Array()
				next_h.resize(cnt)
				for i in range(cnt):
					var hp := heights[(i - 1 + cnt) % cnt]
					var hc := heights[i]
					var hn := heights[(i + 1) % cnt]
					var val := hp * 0.25 + hc * 0.5 + hn * 0.25
					if has_water:
						val = maxf(val, min_road_y)
					next_h[i] = val
				heights = next_h

			for i in range(cnt):
				var ni := (i + 1) % cnt
				segs_a.append(smooth_pts[i])
				segs_b.append(smooth_pts[ni])
				segs_ya.append(heights[i])
				segs_yb.append(heights[ni])
			# Single clean non-overlapping state highway ring
			break

	var bounds := Rect2()
	if has_highways:
		bounds = Rect2(
			min_x - ROAD_OUTER_BLEND,
			min_z - ROAD_OUTER_BLEND,
			(max_x - min_x) + ROAD_OUTER_BLEND * 2.0,
			(max_z - min_z) + ROAD_OUTER_BLEND * 2.0
		)
	var cache_entry := {
		"has_highways": has_highways,
		"loops_xz": loops_xz,
		"route_ids": route_ids,
		"loop_legs": loop_legs,
		"segs_a": segs_a,
		"segs_b": segs_b,
		"segs_ya": segs_ya,
		"segs_yb": segs_yb,
		"bounds": bounds,
	}
	_highway_cache[hub_id] = cache_entry
	return cache_entry


static func sample_terrain_height(x: float, z: float, hub_id: String = "") -> float:
	var geo := active_geo
	var effective_hub := hub_id
	if not hub_id.is_empty():
		var g := get_state_geography(hub_id)
		if not g.is_empty():
			geo = g
	elif not geo.is_empty():
		effective_hub = str(geo.get("hub_id", "default"))
	if geo.is_empty() or str(geo.get("landmark_type", "")) == "nyc_hero":
		return active_anchor_y
	var max_h := float(geo.get("max_height", 12.0))
	if max_h <= 0.01:
		return active_anchor_y

	var h := _sample_shaped_height_no_roads(x, z, effective_hub, geo)
	var dist := Vector2(x, z).length()
	if dist <= PLATEAU_INNER_RADIUS:
		return active_anchor_y

	# Apply lightweight cut-and-fill roadbed grading along smoothed highway loops
	var hw_data := get_highway_cache(effective_hub, geo)
	if bool(hw_data["has_highways"]):
		var bounds: Rect2 = hw_data["bounds"]
		if bounds.has_point(Vector2(x, z)):
			var segs_a: PackedVector2Array = hw_data["segs_a"]
			var segs_b: PackedVector2Array = hw_data["segs_b"]
			var segs_ya: PackedFloat32Array = hw_data["segs_ya"]
			var segs_yb: PackedFloat32Array = hw_data["segs_yb"]
			var min_dsq := ROAD_OUTER_BLEND * ROAD_OUTER_BLEND
			var target_y := h
			var hit := false
			for i in range(segs_a.size()):
				var a := segs_a[i]
				var b := segs_b[i]
				var vx := b.x - a.x
				var vz := b.y - a.y
				var wx := x - a.x
				var wz := z - a.y
				var len_sq := vx * vx + vz * vz
				var t := 0.0 if len_sq < 0.000001 else clampf((wx * vx + wz * vz) / len_sq, 0.0, 1.0)
				var cx := a.x + vx * t - x
				var cz := a.y + vz * t - z
				var dsq := cx * cx + cz * cz
				if dsq < min_dsq:
					min_dsq = dsq
					target_y = lerpf(segs_ya[i], segs_yb[i], t)
					hit = true
			if hit:
				var d := sqrt(min_dsq)
				var road_weight := 1.0 - smoothstep(ROAD_FLAT_HALF, ROAD_OUTER_BLEND, d)
				var pad_factor := smoothstep(PLATEAU_INNER_RADIUS, PLATEAU_OUTER_RADIUS, dist)
				h = lerpf(h, target_y, road_weight * pad_factor)

	return active_anchor_y + h


static func sample_terrain_normal(wx: float, wz: float, hub_id: String, eps: float = 1.0) -> Vector3:
	var h_l := sample_terrain_height(wx - eps, wz, hub_id)
	var h_r := sample_terrain_height(wx + eps, wz, hub_id)
	var h_d := sample_terrain_height(wx, wz - eps, hub_id)
	var h_u := sample_terrain_height(wx, wz + eps, hub_id)
	return Vector3(h_l - h_r, 2.0 * eps, h_d - h_u).normalized()


static func is_clear_of_landmarks(wx: float, wz: float, geo: Dictionary, min_dist: float = 16.0) -> bool:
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


static func get_biome_terrain_palette(hub_id: String, geo: Dictionary) -> Dictionary:
	var state_code := str(geo.get("state_code", "")).to_upper()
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

	return {
		"low_col": low_col,
		"mid_col": mid_col,
		"high_col": high_col,
		"peak_col": peak_col,
		"rock_col": rock_col,
		"basin_col": basin_col,
		"peak_snow_strength": peak_snow_strength,
	}


static func build_heightmap_terrain(root: Node3D, hub_id: String, geo: Dictionary) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid := get_effective_terrain_grid()
	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(grid)
	var max_h := maxf(float(geo.get("max_height", 12.0)), 1.0)
	var water_level := float(geo.get("water_level", -2.0))
	var has_water := bool(geo.get("has_water", false))
	var palette := get_biome_terrain_palette(hub_id, geo)

	var stride := grid + 1
	var map_data := PackedFloat32Array()
	map_data.resize(stride * stride)
	for gz in range(stride):
		var wz := -half + float(gz) * step
		var vz := float(gz) / float(grid)
		for gx in range(stride):
			var wx := -half + float(gx) * step
			var vx := float(gx) / float(grid)
			var hy := sample_terrain_height(wx, wz, hub_id) - active_anchor_y
			var nrm := sample_terrain_normal(wx, wz, hub_id, step * 0.5)
			map_data[gz * stride + gx] = hy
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
	var family := get_state_terrain_family(hub_id)
	var albedo_tex: Texture2D = TERRAIN_DIFF_TEX
	var peak_albedo_tex: Texture2D = TERRAIN_PEAK_DIFF_TEX
	match family:
		"red_rock_canyon", "desert_neon":
			if ResourceLoader.exists(TEX_DESERT_REDROCK_PATH):
				albedo_tex = ResourceLoader.load(TEX_DESERT_REDROCK_PATH) as Texture2D
		"bayou_swamp", "florida_bay":
			if ResourceLoader.exists(TEX_BAYOU_MUD_PATH):
				albedo_tex = ResourceLoader.load(TEX_BAYOU_MUD_PATH) as Texture2D
		"rockies_snow", "alaska_fjord":
			if ResourceLoader.exists(TEX_SNOW_TUNDRA_PATH):
				albedo_tex = ResourceLoader.load(TEX_SNOW_TUNDRA_PATH) as Texture2D
				peak_albedo_tex = albedo_tex
		"prairie_wind", "texas_plains", "appalachian_ridge", "pacific_nw", "new_england_lighthouse", "new_england_coast", "california_coast":
			if ResourceLoader.exists(TEX_GRASS_HEARTLAND_PATH):
				albedo_tex = ResourceLoader.load(TEX_GRASS_HEARTLAND_PATH) as Texture2D
	if ResourceLoader.exists(TEX_SNOW_TUNDRA_PATH):
		peak_albedo_tex = ResourceLoader.load(TEX_SNOW_TUNDRA_PATH) as Texture2D

	mat.set_shader_parameter("tex_albedo", albedo_tex)
	mat.set_shader_parameter("tex_normal", TERRAIN_NOR_TEX)
	mat.set_shader_parameter("tex_rough", TERRAIN_ROUGH_TEX)
	mat.set_shader_parameter("tex_peak_albedo", peak_albedo_tex)
	mat.set_shader_parameter("tex_peak_normal", TERRAIN_PEAK_NOR_TEX)
	mat.set_shader_parameter("tex_peak_rough", TERRAIN_PEAK_ROUGH_TEX)
	mat.set_shader_parameter("low_color", palette["low_col"])
	mat.set_shader_parameter("mid_color", palette["mid_col"])
	mat.set_shader_parameter("high_color", palette["high_col"])
	mat.set_shader_parameter("peak_color", palette["peak_col"])
	mat.set_shader_parameter("rock_color", palette["rock_col"])
	mat.set_shader_parameter("basin_color", palette["basin_col"])
	mat.set_shader_parameter("max_height", max_h)
	mat.set_shader_parameter("water_level", water_level)
	mat.set_shader_parameter("has_water_plane", 1.0 if has_water else 0.0)
	mat.set_shader_parameter("peak_snow_strength", palette["peak_snow_strength"])

	var mi := MeshInstance3D.new()
	mi.name = "StateHeightmapTerrain_%s" % hub_id
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var body := StaticBody3D.new()
	body.name = "StateHeightmapTerrainBody_%s" % hub_id
	var col := CollisionShape3D.new()
	var hshape := HeightMapShape3D.new()
	hshape.map_width = stride
	hshape.map_depth = stride
	hshape.map_data = map_data
	col.shape = hshape
	col.scale = Vector3(step, 1.0, step)
	body.add_child(col)
	mi.add_child(body)
	root.add_child(mi)

	return {
		"terrain_mesh": mi,
		"low_col": palette["low_col"],
		"rock_col": palette["rock_col"],
	}


static func add_water_plane(parent: Node3D, pos: Vector3, sz: Vector2, col: Color, family: String = "", hub_id: String = "") -> void:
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
