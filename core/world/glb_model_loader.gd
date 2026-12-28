class_name GlbModelLoader
extends RefCounted

## Unified runtime .glb loader with in-memory caching.
## 1. Tries ResourceLoader.load(res_path) if ResourceLoader.exists(res_path).
## 2. Falls back to GLTFDocument + GLTFState from ProjectSettings.globalize_path(res_path).
## 3. Caches the loaded PackedScene / prototype Node3D in memory for instant revisits.

const GOVERNORS_DIR: String = "res://packs/base_campaign/assets/models/governors"
const EVIL_AI_DIR: String = "res://packs/base_campaign/assets/models/evil_ai"
const LANDMARKS_DIR: String = "res://packs/base_campaign/assets/models/landmarks"
const PROPS_AND_UNITS_DIR: String = "res://packs/base_campaign/assets/models/props_and_units"
const VEHICLES_DIR: String = "res://packs/base_campaign/assets/models/vehicles"
const WEAPONS_DIR: String = "res://packs/base_campaign/assets/models/weapons"
const ENEMIES_DIR: String = "res://packs/base_campaign/assets/models/enemies"
const NPCS_DIR: String = "res://packs/base_campaign/assets/models/npcs"
const BUILDINGS_DIR: String = "res://packs/base_campaign/assets/models/buildings"
const PROPS_BUILDINGS_DIR: String = "res://packs/base_campaign/assets/models/props/buildings"

const BUILDING_PROP_KEYWORDS: Array[String] = [
	"silo", "tower", "roadside_diner", "bldg_", "building", "skyscraper", "warehouse", "bunker", "ranger_cabin", "shack", "lighthouse", "gas_station",
]

const BUILDING_PROP_EXCLUDES: Array[String] = [
	"cabinet", "booth", "workbench", "cart", "rack", "crate", "table", "chair", "bed", "hoist", "lift",
]

const FALLBACK_MODEL_DIRS: Array[String] = [
	WEAPONS_DIR,
	ENEMIES_DIR,
	PROPS_AND_UNITS_DIR,
	NPCS_DIR,
	VEHICLES_DIR,
	BUILDINGS_DIR,
	PROPS_BUILDINGS_DIR,
]

const HULL_OUTLINE_SHADER_PATH: String = "res://core/visuals/hull_ink_outline.gdshader"
const STYLIZED_ROUGHNESS_FLOOR: float = 0.32
const STYLIZED_METALLIC_CAP: float = 0.78

static var laptop_low_mode: bool = false
static var hull_outline_enabled: bool = false

static var _packed_cache: Dictionary = {}
static var _node_cache: Dictionary = {}
static var _stylized_mat_cache: Dictionary = {}
static var _outline_material: ShaderMaterial = null
static var _outline_load_attempted: bool = false
static var _building_pool_cache: Dictionary = {}
static var _building_pool_loaded: bool = false
static var _existence_cache: Dictionary = {}
static var _resolve_cache: Dictionary = {}
static var _governor_path_cache: Dictionary = {}


static func set_laptop_low_mode(enabled: bool) -> void:
	laptop_low_mode = enabled


static func set_hull_outline_enabled(enabled: bool) -> void:
	hull_outline_enabled = enabled


static func _get_outline_material() -> ShaderMaterial:
	if _outline_material != null:
		return _outline_material
	if _outline_load_attempted:
		return null
	_outline_load_attempted = true
	if ResourceLoader.exists(HULL_OUTLINE_SHADER_PATH):
		var sh := ResourceLoader.load(HULL_OUTLINE_SHADER_PATH) as Shader
		if sh != null:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			_outline_material = mat
			return _outline_material
	return null


static func clear_caches() -> void:
	for proto in _node_cache.values():
		if proto is Node and is_instance_valid(proto):
			var n := proto as Node
			if n.is_inside_tree():
				n.queue_free()
			else:
				n.free()
	_packed_cache.clear()
	_node_cache.clear()
	_stylized_mat_cache.clear()
	_outline_material = null
	_outline_load_attempted = false
	_building_pool_cache.clear()
	_building_pool_loaded = false
	_existence_cache.clear()
	_resolve_cache.clear()
	_governor_path_cache.clear()


static func _classify_building_categories(res_path: String) -> Array[String]:
	var lower := res_path.get_file().to_lower()
	var cats: Array[String] = []
	if "skyscraper" in lower or "highrise" in lower or "spire" in lower:
		cats.append("skyscraper")
	if "gas_station" in lower or "diner" in lower or "bodega" in lower or "shop" in lower or "store" in lower or "motel" in lower or "bank" in lower or "garage" in lower or "market" in lower or "commercial" in lower:
		cats.append("commercial")
	if "warehouse" in lower or "silo" in lower or "factory" in lower or "mill" in lower or "barn" in lower or "foundry" in lower or "depot" in lower or "industrial" in lower or "water_tower" in lower:
		cats.append("industrial")
	if "lighthouse" in lower or "civic" in lower or "hall" in lower or "station" in lower or "observatory" in lower or "ranger" in lower:
		cats.append("civic")
	if "cabin" in lower or "shack" in lower or "house" in lower or "rowhouse" in lower or "residential" in lower or "home" in lower:
		cats.append("residential")
	if "bunker" in lower or "cave_entrance" in lower or "vault" in lower or "fort" in lower or "shelter" in lower:
		cats.append("bunker")
	if "tower" in lower or "lighthouse" in lower or "pylon" in lower or "relay" in lower:
		cats.append("tower")
	if cats.is_empty():
		cats.append("commercial")
	return cats


static func _scan_dir_for_building_glbs(dir_path: String, require_keyword: bool, out_paths: Array[String], seen: Dictionary) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		var abs_dir := ProjectSettings.globalize_path(dir_path)
		da = DirAccess.open(abs_dir)
	if da == null:
		return
	var entries: Array[String] = []
	da.list_dir_begin()
	var fname := da.get_next()
	while not fname.is_empty():
		if not da.current_is_dir():
			var clean_name := fname.trim_suffix(".remap")
			if clean_name.to_lower().ends_with(".glb") and not entries.has(clean_name):
				entries.append(clean_name)
		fname = da.get_next()
	da.list_dir_end()
	entries.sort()
	for entry in entries:
		var lower := entry.to_lower()
		if require_keyword:
			var excluded := false
			for ex in BUILDING_PROP_EXCLUDES:
				if ex in lower:
					excluded = true
					break
			if excluded:
				continue
			var matched := false
			for kw in BUILDING_PROP_KEYWORDS:
				if kw in lower:
					matched = true
					break
			if not matched:
				continue
		var full_path := dir_path.path_join(entry)
		if not seen.has(full_path):
			seen[full_path] = true
			out_paths.append(full_path)


## Scans buildings/, props/buildings/, and building/tower/silo entries in props_and_units/,
## caching all discovered .glb paths grouped by category.
static func get_building_glb_pool() -> Dictionary:
	if _building_pool_loaded:
		return _building_pool_cache
	_building_pool_loaded = true
	var pool: Dictionary = {
		"skyscraper": [] as Array[String],
		"commercial": [] as Array[String],
		"industrial": [] as Array[String],
		"civic": [] as Array[String],
		"residential": [] as Array[String],
		"bunker": [] as Array[String],
		"tower": [] as Array[String],
		"all": [] as Array[String],
	}
	var discovered: Array[String] = []
	var seen: Dictionary = {}
	_scan_dir_for_building_glbs(BUILDINGS_DIR, false, discovered, seen)
	_scan_dir_for_building_glbs(PROPS_BUILDINGS_DIR, false, discovered, seen)
	_scan_dir_for_building_glbs(PROPS_AND_UNITS_DIR, true, discovered, seen)

	var all_list: Array[String] = pool["all"]
	for res_path in discovered:
		all_list.append(res_path)
		var cats := _classify_building_categories(res_path)
		for cat in cats:
			var bucket: Array[String] = pool[cat]
			if not bucket.has(res_path):
				bucket.append(res_path)
	pool["all"] = all_list
	_building_pool_cache = pool
	return _building_pool_cache


static func pick_building_glb(category: String, rng: RandomNumberGenerator = null, seed_key: String = "") -> String:
	var pool := get_building_glb_pool()
	var cat_key := category.strip_edges().to_lower()
	var bucket: Array[String] = []
	if pool.has(cat_key) and not (pool[cat_key] as Array).is_empty():
		bucket = pool[cat_key] as Array[String]
	elif pool.has("all") and not (pool["all"] as Array).is_empty():
		bucket = pool["all"] as Array[String]
	if bucket.is_empty():
		return ""
	if bucket.size() == 1:
		return bucket[0]
	if rng != null:
		return bucket[posmod(rng.randi(), bucket.size())]
	if not seed_key.is_empty():
		return bucket[posmod(seed_key.hash(), bucket.size())]
	return bucket[0]


static func apply_stylized_pass(root: Node3D, enable_outline: bool = false) -> void:
	if root == null:
		return
	var use_outline := enable_outline and not laptop_low_mode
	var outline_mat: ShaderMaterial = _get_outline_material() if use_outline else null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not mi.has_meta("_glb_stylized"):
				_stylize_mesh_instance(mi, outline_mat)
				mi.set_meta("_glb_stylized", true)
		for ch in cur.get_children():
			stack.append(ch)


static func _get_or_create_stylized_mat(src_mat: BaseMaterial3D, outline_mat: ShaderMaterial) -> BaseMaterial3D:
	if src_mat == null:
		return null
	if outline_mat == null and src_mat.roughness >= STYLIZED_ROUGHNESS_FLOOR and src_mat.metallic <= STYLIZED_METALLIC_CAP:
		return src_mat
	var cache_key := "%d_%d" % [src_mat.get_instance_id(), 1 if outline_mat != null else 0]
	if _stylized_mat_cache.has(cache_key):
		var cached := _stylized_mat_cache[cache_key] as BaseMaterial3D
		if cached != null and is_instance_valid(cached):
			return cached
	var dup := src_mat.duplicate() as BaseMaterial3D
	if dup == null:
		return null
	dup.roughness = maxf(dup.roughness, STYLIZED_ROUGHNESS_FLOOR)
	dup.metallic = minf(dup.metallic, STYLIZED_METALLIC_CAP)
	if outline_mat != null:
		dup.next_pass = outline_mat
	_stylized_mat_cache[cache_key] = dup
	return dup


static func _stylize_mesh_instance(mi: MeshInstance3D, outline_mat: ShaderMaterial) -> void:
	if mi.material_override != null:
		if mi.material_override.next_pass == null and mi.material_override is BaseMaterial3D:
			var stylized_ov := _get_or_create_stylized_mat(mi.material_override as BaseMaterial3D, outline_mat)
			if stylized_ov != null:
				mi.material_override = stylized_ov
		return
	if mi.mesh == null:
		return
	var surf_count := mi.mesh.get_surface_count()
	for i in range(surf_count):
		var src_mat: Material = mi.get_active_material(i)
		if src_mat == null:
			continue
		if src_mat.next_pass != null:
			continue
		if src_mat is BaseMaterial3D:
			var stylized := _get_or_create_stylized_mat(src_mat as BaseMaterial3D, outline_mat)
			if stylized != null:
				mi.set_surface_override_material(i, stylized)


static func _raw_glb_exists(res_path: String) -> bool:
	if res_path.is_empty():
		return false
	if _existence_cache.has(res_path):
		return _existence_cache[res_path] as bool
	var found := ResourceLoader.exists(res_path)
	if not found:
		var global_path := ProjectSettings.globalize_path(res_path)
		found = FileAccess.file_exists(global_path)
	_existence_cache[res_path] = found
	return found


static func resolve_glb_path(res_path: String) -> String:
	if res_path.is_empty():
		return ""
	if _resolve_cache.has(res_path):
		return _resolve_cache[res_path] as String
	var resolved := _resolve_glb_path_uncached(res_path)
	_resolve_cache[res_path] = resolved
	return resolved


static func _resolve_glb_path_uncached(res_path: String) -> String:
	if _raw_glb_exists(res_path):
		return res_path
	var fname := res_path.get_file()
	if fname.is_empty():
		return ""
	for fallback_dir in FALLBACK_MODEL_DIRS:
		var candidate := fallback_dir.path_join(fname)
		if candidate != res_path and _raw_glb_exists(candidate):
			return candidate
	return ""


static func glb_exists(res_path: String) -> bool:
	return not resolve_glb_path(res_path).is_empty()


static func load_glb_if_exists(res_path: String) -> Node3D:
	if not glb_exists(res_path):
		return null
	return load_glb(res_path)


static func load_glb(res_path: String) -> Node3D:
	var resolved := resolve_glb_path(res_path)
	if resolved.is_empty():
		return null

	if _packed_cache.has(resolved):
		var cached_ps := _packed_cache[resolved] as PackedScene
		if cached_ps != null:
			var inst := cached_ps.instantiate()
			if inst is Node3D:
				var n3d := inst as Node3D
				apply_stylized_pass(n3d, hull_outline_enabled)
				return n3d

	if _node_cache.has(resolved):
		var cached_node := _node_cache[resolved] as Node3D
		if cached_node != null and is_instance_valid(cached_node):
			var dup := cached_node.duplicate()
			if dup is Node3D:
				var n3d := dup as Node3D
				apply_stylized_pass(n3d, hull_outline_enabled)
				return n3d

	# 1. Try imported resource first
	if ResourceLoader.exists(resolved):
		var res := ResourceLoader.load(resolved)
		if res is PackedScene:
			var ps := res as PackedScene
			_packed_cache[resolved] = ps
			var inst := ps.instantiate()
			if inst is Node3D:
				var n3d := inst as Node3D
				apply_stylized_pass(n3d, hull_outline_enabled)
				return n3d

	# 2. Fallback: load directly from disk via GLTFDocument
	var global_path := ProjectSettings.globalize_path(resolved)
	if FileAccess.file_exists(global_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(global_path, state)
		if err == OK:
			var generated := doc.generate_scene(state)
			if generated is Node3D:
				var proto := generated as Node3D
				_node_cache[resolved] = proto
				var dup := proto.duplicate()
				if dup is Node3D:
					var n3d := dup as Node3D
					apply_stylized_pass(n3d, hull_outline_enabled)
					return n3d

	return null


static func find_governor_glb(state_code: String) -> String:
	var code := state_code.to_lower().strip_edges()
	if code.is_empty():
		return ""
	if _governor_path_cache.has(code):
		return _governor_path_cache[code] as String
	var resolved := _find_governor_glb_uncached(code)
	_governor_path_cache[code] = resolved
	return resolved


static func _find_governor_glb_uncached(code: String) -> String:
	var exact := GOVERNORS_DIR.path_join("gov_%s.glb" % code)
	if ResourceLoader.exists(exact) or FileAccess.file_exists(ProjectSettings.globalize_path(exact)):
		return exact
	var da := DirAccess.open(GOVERNORS_DIR)
	if da == null:
		return ""
	da.list_dir_begin()
	var fname := da.get_next()
	var prefix_gov := "gov_%s" % code
	var prefix_raw := "%s_" % code
	while not fname.is_empty():
		if not da.current_is_dir():
			var clean_name := fname.trim_suffix(".remap")
			var lower := clean_name.to_lower()
			if lower.ends_with(".glb") and (lower == "%s.glb" % prefix_gov or lower.begins_with(prefix_raw)):
				da.list_dir_end()
				return GOVERNORS_DIR.path_join(clean_name)
		fname = da.get_next()
	da.list_dir_end()
	return ""


static func auto_scale_and_ground(model: Node3D, target_height: float) -> void:
	var min_y := INF
	var max_y := -INF
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for corner in [
					aabb.position,
					aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
					aabb.position + Vector3(0.0, aabb.size.y, 0.0),
					aabb.position + Vector3(0.0, 0.0, aabb.size.z),
					aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
					aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
					aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
					aabb.position + aabb.size,
				]:
					var wc: Vector3 = xf * corner
					min_y = minf(min_y, wc.y)
					max_y = maxf(max_y, wc.y)
				found = true
		for ch in cur.get_children():
			stack.append(ch)
	if found and max_y > min_y:
		var raw_h := max_y - min_y
		var s := target_height / maxf(raw_h, 0.01)
		model.scale = Vector3.ONE * s
		model.position.y = -min_y * s


static func auto_scale_and_ground_footprint(
	model: Node3D,
	target_height: float,
	max_footprint_diameter: float = -1.0,
	center_xz: bool = false
) -> void:
	if model == null or target_height <= 0.0:
		return
	var min_pt := Vector3(INF, INF, INF)
	var max_pt := Vector3(-INF, -INF, -INF)
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for corner in [
					aabb.position,
					aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
					aabb.position + Vector3(0.0, aabb.size.y, 0.0),
					aabb.position + Vector3(0.0, 0.0, aabb.size.z),
					aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
					aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
					aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
					aabb.position + aabb.size,
				]:
					var wc: Vector3 = xf * corner
					min_pt.x = minf(min_pt.x, wc.x)
					min_pt.y = minf(min_pt.y, wc.y)
					min_pt.z = minf(min_pt.z, wc.z)
					max_pt.x = maxf(max_pt.x, wc.x)
					max_pt.y = maxf(max_pt.y, wc.y)
					max_pt.z = maxf(max_pt.z, wc.z)
				found = true
		for ch in cur.get_children():
			stack.append(ch)
	if not found or max_pt.y <= min_pt.y:
		return
	var raw_size := max_pt - min_pt
	var s := target_height / maxf(raw_size.y, 0.01)
	if max_footprint_diameter > 0.0:
		var raw_horiz := maxf(raw_size.x, raw_size.z)
		if raw_horiz > 0.01:
			s = minf(s, max_footprint_diameter / raw_horiz)
	model.scale = Vector3.ONE * s
	model.position.y = -min_pt.y * s
	if center_xz:
		model.position.x = -((min_pt.x + max_pt.x) * 0.5) * s
		model.position.z = -((min_pt.z + max_pt.z) * 0.5) * s


## Orients a vehicle GLB so its long horizontal axis points along -Z (rotating 90 deg around Y
## when wider on X than long on Z), scales it uniformly to match target length/height without
## non-uniform stretching, centers X/Z, and seats the bottom of its tires flush at Y = 0.0.
static func auto_orient_and_scale_vehicle(
	model: Node3D,
	target_height: float,
	target_length: float
) -> Node3D:
	var wrapper := Node3D.new()
	if model == null:
		return wrapper
	wrapper.add_child(model)
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE

	var corners: Array[Vector3] = []
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for corner in [
					aabb.position,
					aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
					aabb.position + Vector3(0.0, aabb.size.y, 0.0),
					aabb.position + Vector3(0.0, 0.0, aabb.size.z),
					aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
					aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
					aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
					aabb.position + aabb.size,
				]:
					corners.append(xf * corner)
				found = true
		for ch in cur.get_children():
			stack.append(ch)
	if not found:
		return wrapper

	var raw_min := corners[0]
	var raw_max := corners[0]
	for c in corners:
		raw_min.x = minf(raw_min.x, c.x)
		raw_min.y = minf(raw_min.y, c.y)
		raw_min.z = minf(raw_min.z, c.z)
		raw_max.x = maxf(raw_max.x, c.x)
		raw_max.y = maxf(raw_max.y, c.y)
		raw_max.z = maxf(raw_max.z, c.z)
	var raw_size := raw_max - raw_min

	var rot_basis := Basis.IDENTITY
	if raw_size.x > raw_size.z * 1.15:
		model.rotation.y = PI * 0.5
		rot_basis = Basis(Vector3.UP, PI * 0.5)

	var o_min := Vector3(INF, INF, INF)
	var o_max := Vector3(-INF, -INF, -INF)
	for c in corners:
		var rc := rot_basis * c
		o_min.x = minf(o_min.x, rc.x)
		o_min.y = minf(o_min.y, rc.y)
		o_min.z = minf(o_min.z, rc.z)
		o_max.x = maxf(o_max.x, rc.x)
		o_max.y = maxf(o_max.y, rc.y)
		o_max.z = maxf(o_max.z, rc.z)
	var o_size := o_max - o_min
	if o_size.y <= 0.001 and o_size.z <= 0.001:
		return wrapper

	var s_h := (target_height / maxf(o_size.y, 0.01)) if target_height > 0.0 else 1.0
	var s_len := (target_length / maxf(o_size.z, 0.01)) if target_length > 0.0 else s_h
	# Uniform scale prioritizing realistic vehicle length while capping extreme height overshoot.
	var s := minf(s_len, s_h * 1.35) if (target_length > 0.0 and target_height > 0.0) else (s_len if target_length > 0.0 else s_h)
	s = maxf(s, 0.01)

	model.scale = Vector3.ONE * s
	model.position = Vector3(
		-((o_min.x + o_max.x) * 0.5) * s,
		-o_min.y * s,
		-((o_min.z + o_max.z) * 0.5) * s
	)
	return wrapper
