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

const FALLBACK_MODEL_DIRS: Array[String] = [
	WEAPONS_DIR,
	ENEMIES_DIR,
	PROPS_AND_UNITS_DIR,
	NPCS_DIR,
	VEHICLES_DIR,
	BUILDINGS_DIR,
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
	if ResourceLoader.exists(res_path):
		return true
	var global_path := ProjectSettings.globalize_path(res_path)
	return FileAccess.file_exists(global_path) or FileAccess.file_exists(res_path)


static func resolve_glb_path(res_path: String) -> String:
	if res_path.is_empty():
		return ""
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
	if FileAccess.file_exists(global_path) or FileAccess.file_exists(resolved):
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
			var lower := fname.to_lower()
			if lower.ends_with(".glb") and (lower == "%s.glb" % prefix_gov or lower.begins_with(prefix_raw)):
				da.list_dir_end()
				return GOVERNORS_DIR.path_join(fname)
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
