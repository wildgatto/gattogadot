extends RefCounted
class_name USWorldMap

## Deterministic contiguous US open-world geography model (~1:250 scale).
## Maps lat 24.5N..49.5N, lon -125.0W..-66.5W to ~18,000m E-W x ~10,000m N-S.

const HUBS_PATH: String = "res://packs/base_campaign/world/us_hubs.json"
const ELEVATION_PATH: String = "res://core/world/data/us_elevation.png"
const BIOMES_PATH: String = "res://core/world/data/us_biomes.png"

const LAT_MIN: float = 24.5
const LAT_MAX: float = 49.5
const LON_MIN: float = -125.0
const LON_MAX: float = -66.5
const WORLD_WIDTH: float = 18000.0
const WORLD_HEIGHT: float = 10000.0

const WATER_LEVEL_BYTE: float = 64.0
const HEIGHT_SCALE: float = 0.65
const HUB_PAD_RADIUS: float = 90.0
const HUB_PAD_BLEND: float = 180.0

const HUB_ALIASES: Dictionary = {
	"miami_bio_swamp": "tampa_bay_node",
	"dc_compliance_core": "baltimore_harbor_node",
}

const STATE_GEO_PATH: String = "res://packs/base_campaign/data/state_geography.json"

## Soft world/state boundary tuning. Distances are scene-local XZ meters,
## the same frame as the terrain builder's state_outline polygons.
const SOFT_BOUNDARY_WARN_MARGIN: float = 1.0       # Meters outside before the HUD toast fires.
const SOFT_BOUNDARY_PUSH_SPEED: float = 16.0       # Meters/second the gentle push-back moves an entity.
const SOFT_BOUNDARY_HARD_SNAP: float = 90.0        # Beyond this far outside, snap back instead of pushing.
const SOFT_BOUNDARY_INSET: float = 4.0             # Entities are kept this far inside the outline.
const SOFT_BOUNDARY_WARN_COOLDOWN_MS: int = 6000   # Toast throttle so the HUD doesn't spam.

static var _loaded: bool = false
static var _elevation_img: Image = null
static var _biome_img: Image = null
static var _hubs: Array[Dictionary] = []
static var _hubs_by_id: Dictionary = {}
static var _biome_meta: Dictionary = {}
static var _state_geo_loaded: bool = false
static var _state_footprint_by_hub: Dictionary = {}  # hub_id -> {"poly": PackedVector2Array, "bounds": Rect2, "state_code": String}


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_load_hubs()
	_elevation_img = _load_image(ELEVATION_PATH)
	_biome_img = _load_image(BIOMES_PATH)


static func _load_image(res_path: String) -> Image:
	var global_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img := Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return img
	if ResourceLoader.exists(res_path):
		var tex := ResourceLoader.load(res_path)
		if tex is Texture2D:
			return (tex as Texture2D).get_image()
	push_warning("USWorldMap: failed to load image %s" % res_path)
	return null


static func _load_hubs() -> void:
	_hubs.clear()
	_hubs_by_id.clear()
	_biome_meta.clear()
	if not FileAccess.file_exists(HUBS_PATH):
		push_warning("USWorldMap: missing hubs file %s" % HUBS_PATH)
		return
	var file := FileAccess.open(HUBS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var root := parsed as Dictionary
	if root.get("biomes") is Dictionary:
		_biome_meta = (root["biomes"] as Dictionary).duplicate(true)
	var raw_hubs: Variant = root.get("hubs", [])
	if raw_hubs is Array:
		for entry in (raw_hubs as Array):
			if entry is Dictionary:
				var h: Dictionary = (entry as Dictionary).duplicate(true)
				var wp := latlon_to_world(float(h.get("lat", 0.0)), float(h.get("lon", 0.0)))
				h["world_pos"] = wp
				_hubs.append(h)
				_hubs_by_id[str(h.get("id", ""))] = h


static func latlon_to_world(lat: float, lon: float) -> Vector2:
	var nx := (lon - LON_MIN) / (LON_MAX - LON_MIN)
	var nz := (LAT_MAX - lat) / (LAT_MAX - LAT_MIN)
	return Vector2(
		(nx - 0.5) * WORLD_WIDTH,
		(nz - 0.5) * WORLD_HEIGHT
	)


static func world_to_latlon(world_xz: Vector2) -> Vector2:
	var nx := (world_xz.x / WORLD_WIDTH) + 0.5
	var nz := (world_xz.y / WORLD_HEIGHT) + 0.5
	var lon := LON_MIN + nx * (LON_MAX - LON_MIN)
	var lat := LAT_MAX - nz * (LAT_MAX - LAT_MIN)
	return Vector2(lat, lon)


static func _world_to_uv(world_x: float, world_z: float) -> Vector2:
	var u := clampf((world_x / WORLD_WIDTH) + 0.5, 0.0, 1.0)
	var v := clampf((world_z / WORLD_HEIGHT) + 0.5, 0.0, 1.0)
	return Vector2(u, v)


static func _sample_raw_height(world_x: float, world_z: float) -> float:
	ensure_loaded()
	if _elevation_img == null:
		return 0.0
	var uv := _world_to_uv(world_x, world_z)
	var w := _elevation_img.get_width()
	var h := _elevation_img.get_height()
	var fx := uv.x * float(w - 1)
	var fz := uv.y * float(h - 1)
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	var x1 := mini(x0 + 1, w - 1)
	var z1 := mini(z0 + 1, h - 1)
	var tx := fx - float(x0)
	var tz := fz - float(z0)
	var c00 := _elevation_img.get_pixel(x0, z0).r * 255.0
	var c10 := _elevation_img.get_pixel(x1, z0).r * 255.0
	var c01 := _elevation_img.get_pixel(x0, z1).r * 255.0
	var c11 := _elevation_img.get_pixel(x1, z1).r * 255.0
	var b0 := lerpf(c00, c10, tx)
	var b1 := lerpf(c01, c11, tx)
	var byte_val := lerpf(b0, b1, tz)
	return (byte_val - WATER_LEVEL_BYTE) * HEIGHT_SCALE


static func get_height(world_x: float, world_z: float) -> float:
	ensure_loaded()
	var base_h := _sample_raw_height(world_x, world_z)
	# Flat hub-pad height blending using nearest hub so neighboring hubs (e.g. NYC/Newark) don't fight.
	var pos := Vector2(world_x, world_z)
	var nearest_h: Dictionary = {}
	var nearest_d := HUB_PAD_BLEND
	for h in _hubs:
		var hp: Vector2 = h.get("world_pos", Vector2.ZERO)
		var dist := pos.distance_to(hp)
		if dist < nearest_d:
			nearest_d = dist
			nearest_h = h
	if not nearest_h.is_empty():
		var hp: Vector2 = nearest_h.get("world_pos", Vector2.ZERO)
		var pad_h := maxf(_sample_raw_height(hp.x, hp.y), 2.0)
		if nearest_d <= HUB_PAD_RADIUS:
			return pad_h
		var t := smoothstep(HUB_PAD_RADIUS, HUB_PAD_BLEND, nearest_d)
		return lerpf(pad_h, base_h, t)
	return base_h


static func is_water(world_x: float, world_z: float) -> bool:
	return get_height(world_x, world_z) < 0.0


static func get_biome(world_x: float, world_z: float) -> String:
	ensure_loaded()
	if _biome_img == null:
		return "corp_wasteland"
	var uv := _world_to_uv(world_x, world_z)
	var px := clampi(int(round(uv.x * float(_biome_img.get_width() - 1))), 0, _biome_img.get_width() - 1)
	var py := clampi(int(round(uv.y * float(_biome_img.get_height() - 1))), 0, _biome_img.get_height() - 1)
	var c := _biome_img.get_pixel(px, py)
	var r := int(round(c.r * 255.0))
	var g := int(round(c.g * 255.0))
	var b := int(round(c.b * 255.0))
	if r < 40 and g < 60 and b < 80:
		return "ocean"
	var best_id := "corp_wasteland"
	var best_d := 999999
	var palette: Dictionary = {
		"neon_megacity_ruins": Vector3i(255, 51, 170),
		"toxic_server_swamp": Vector3i(68, 204, 85),
		"cryo_server_tundra": Vector3i(102, 204, 255),
		"corp_wasteland": Vector3i(212, 154, 74),
		"orbital_scrapyard": Vector3i(255, 119, 51),
		"volcanic_foundry": Vector3i(238, 51, 34),
	}
	for id in palette.keys():
		var p: Vector3i = palette[id]
		var d := absi(r - p.x) + absi(g - p.y) + absi(b - p.z)
		if d < best_d:
			best_d = d
			best_id = id
	return best_id


static func get_biome_label(biome_id: String) -> String:
	ensure_loaded()
	if _biome_meta.has(biome_id):
		return str((_biome_meta[biome_id] as Dictionary).get("label", biome_id.to_upper()))
	return biome_id.replace("_", " ").to_upper()


static func get_biome_color(biome_id: String) -> Color:
	ensure_loaded()
	if _biome_meta.has(biome_id):
		return Color.from_string(str((_biome_meta[biome_id] as Dictionary).get("color", "#d49a4a")), Color(0.83, 0.6, 0.29))
	return Color(0.08, 0.2, 0.35)


static func get_all_hubs() -> Array[Dictionary]:
	ensure_loaded()
	return _hubs.duplicate(true)


static func resolve_hub_id(hub_id: String) -> String:
	ensure_loaded()
	if _hubs_by_id.has(hub_id):
		return hub_id
	if HUB_ALIASES.has(hub_id):
		return str(HUB_ALIASES[hub_id])
	return hub_id


static func get_hub(hub_id: String) -> Dictionary:
	ensure_loaded()
	var rid := resolve_hub_id(hub_id)
	if _hubs_by_id.has(rid):
		return (_hubs_by_id[rid] as Dictionary).duplicate(true)
	return {}


static func get_hub_by_state(state_code: String) -> Dictionary:
	ensure_loaded()
	var code := state_code.to_upper()
	for h in _hubs:
		if str(h.get("state_code", "")).to_upper() == code:
			return h.duplicate(true)
	return {}


static func get_hub_world_pos(hub_id: String) -> Vector2:
	ensure_loaded()
	var rid := resolve_hub_id(hub_id)
	if _hubs_by_id.has(rid):
		return (_hubs_by_id[rid] as Dictionary).get("world_pos", Vector2.ZERO)
	return Vector2.ZERO


static func get_nearest_hub(world_xz: Vector2) -> Dictionary:
	ensure_loaded()
	var best: Dictionary = {}
	var best_d := INF
	for h in _hubs:
		var hp: Vector2 = h.get("world_pos", Vector2.ZERO)
		var d := world_xz.distance_to(hp)
		if d < best_d:
			best_d = d
			best = h
	return best.duplicate(true) if not best.is_empty() else {}


static func get_highway_edges() -> Array[Dictionary]:
	ensure_loaded()
	var seen: Dictionary = {}
	var edges: Array[Dictionary] = []
	for h in _hubs:
		var a := str(h.get("id", ""))
		var conns: Array = h.get("connections", [])
		for b_v in conns:
			var b := str(b_v)
			var key := ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])
			if seen.has(key):
				continue
			seen[key] = true
			if _hubs_by_id.has(a) and _hubs_by_id.has(b):
				edges.append({
					"from_id": a,
					"to_id": b,
					"from_pos": get_hub_world_pos(a),
					"to_pos": get_hub_world_pos(b),
				})
	return edges


static func get_elevation_image() -> Image:
	ensure_loaded()
	return _elevation_img


static func get_biome_image() -> Image:
	ensure_loaded()
	return _biome_img
# ---------------------------------------------------------------------------
# Soft world/state boundary: state_outline footprints from state_geography.json.
# Outline points are scene-local XZ meters — the same frame the terrain builder
# uses in state_terrain_builder.gd, so no lat/lon conversion is needed here.
# ---------------------------------------------------------------------------

static func ensure_state_geography() -> void:
	if _state_geo_loaded:
		return
	_state_geo_loaded = true
	_state_footprint_by_hub.clear()
	if not FileAccess.file_exists(ProjectSettings.globalize_path(STATE_GEO_PATH)):
		push_warning("USWorldMap: missing state geography file %s" % STATE_GEO_PATH)
		return
	var file := FileAccess.open(STATE_GEO_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var raw_states: Variant = (parsed as Dictionary).get("states", [])
	if not (raw_states is Array):
		return
	for entry in (raw_states as Array):
		if not (entry is Dictionary):
			continue
		var st: Dictionary = entry as Dictionary
		var rid := resolve_hub_id(str(st.get("hub_id", "")))
		if rid.is_empty():
			continue
		var raw_outline: Variant = st.get("state_outline", [])
		if not (raw_outline is Array):
			continue
		var poly := PackedVector2Array()
		for pt in (raw_outline as Array):
			if pt is Array and (pt as Array).size() >= 2:
				poly.append(Vector2(float((pt as Array)[0]), float((pt as Array)[1])))
		if poly.size() < 3:
			continue
		_state_footprint_by_hub[rid] = {
			"poly": poly,
			"bounds": _bounds_from_poly(poly),
			"state_code": str(st.get("state_code", "")),
		}


static func _bounds_from_poly(poly: PackedVector2Array) -> Rect2:
	var min_xz := Vector2(INF, INF)
	var max_xz := Vector2(-INF, -INF)
	for p in poly:
		min_xz = min_xz.min(p)
		max_xz = max_xz.max(p)
	return Rect2(min_xz, max_xz - min_xz)


static func state_has_footprint(hub_id: String) -> bool:
	ensure_state_geography()
	return _state_footprint_by_hub.has(resolve_hub_id(hub_id))


## Returns {"poly": PackedVector2Array, "bounds": Rect2, "state_code": String}
## or {} when the hub (or its alias) has no state outline footprint.
static func get_state_footprint(hub_id: String) -> Dictionary:
	ensure_state_geography()
	var rid := resolve_hub_id(hub_id)
	if _state_footprint_by_hub.has(rid):
		return _state_footprint_by_hub[rid]
	return {}


static func get_state_outline_poly(hub_id: String) -> PackedVector2Array:
	var fp := get_state_footprint(hub_id)
	return fp.get("poly", PackedVector2Array())


static func get_state_code(hub_id: String) -> String:
	var fp := get_state_footprint(hub_id)
	return str(fp.get("state_code", ""))


static func point_in_state_outline(hub_id: String, world_xz: Vector2) -> bool:
	var fp := get_state_footprint(hub_id)
	if fp.is_empty():
		return false
	var poly: PackedVector2Array = fp["poly"]
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		if (a.y > world_xz.y) != (b.y > world_xz.y) \
				and world_xz.x < (b.x - a.x) * (world_xz.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside


static func nearest_point_on_state_outline(hub_id: String, world_xz: Vector2) -> Vector2:
	var fp := get_state_footprint(hub_id)
	if fp.is_empty():
		return world_xz
	var poly: PackedVector2Array = fp["poly"]
	var best := world_xz
	var best_d := INF
	var j := poly.size() - 1
	for i in poly.size():
		var closest := _closest_point_on_segment(world_xz, poly[j], poly[i])
		var d := world_xz.distance_squared_to(closest)
		if d < best_d:
			best_d = d
			best = closest
		j = i
	return best


static func _closest_point_on_segment(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.0001:
		return a
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


## Resolves the active state's hub_id from the running scene tree; returns ""
## when it cannot be determined so boundary work is skipped. Works from static
## context (vehicles) without access to a player instance.
static func resolve_active_hub_id() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return ""
	var scene := tree.current_scene
	if scene != null and "_active_hub_id" in scene:
		var hub_id := str(scene.get("_active_hub_id"))
		if not hub_id.is_empty():
			return resolve_hub_id(hub_id)
	var root := tree.get_root()
	if root != null:
		var sm := root.get_node_or_null("SaveManager")
		if sm != null and "current_hub_id" in sm:
			var hub_id := str(sm.get("current_hub_id"))
			if not hub_id.is_empty():
				return resolve_hub_id(hub_id)
	return ""


## Evaluates whether an entity at world_xz has drifted outside the active
## state's footprint and returns a gentle push-back correction in scene-local
## XZ. Returns {"active": false} when the state has no outline footprint
## (arena/gauntlet/siege pseudo-hubs), so callers can no-op safely.
static func evaluate_state_boundary(hub_id: String, world_xz: Vector2, delta: float) -> Dictionary:
	var fp := get_state_footprint(hub_id)
	if fp.is_empty():
		return {"active": false}
	if point_in_state_outline(hub_id, world_xz):
		return {
			"active": true,
			"inside": true,
			"outside_dist": 0.0,
			"correction_xz": Vector2.ZERO,
			"outward_xz": Vector2.ZERO,
			"hard": false,
		}
	var nearest := nearest_point_on_state_outline(hub_id, world_xz)
	var outward := world_xz - nearest
	var dist := outward.length()
	if dist < 0.0001:
		outward = Vector2.UP
		dist = 0.0001
	else:
		outward = outward / dist
	# Push target: just inside the outline along the inward normal.
	var target := nearest - outward * SOFT_BOUNDARY_INSET
	var step := SOFT_BOUNDARY_PUSH_SPEED * maxf(delta, 0.0)
	var corrected := world_xz.move_toward(target, step)
	var hard := dist > SOFT_BOUNDARY_HARD_SNAP
	if hard:
		corrected = target
	return {
		"active": true,
		"inside": false,
		"outside_dist": dist,
		"correction_xz": corrected - world_xz,
		"outward_xz": outward,
		"hard": hard,
		"state_code": str(fp.get("state_code", "")),
	}
