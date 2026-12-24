extends RefCounted
class_name GLBModelLoader

## Unified runtime .glb loader with in-memory caching.
## 1. Tries ResourceLoader.load(res_path) if ResourceLoader.exists(res_path).
## 2. Falls back to GLTFDocument + GLTFState from ProjectSettings.globalize_path(res_path).
## 3. Caches the loaded PackedScene / prototype Node3D in memory for instant revisits.

const GOVERNORS_DIR: String = "res://packs/base_campaign/assets/models/governors"
const EVIL_AI_DIR: String = "res://packs/base_campaign/assets/models/evil_ai"
const LANDMARKS_DIR: String = "res://packs/base_campaign/assets/models/landmarks"

static var _packed_cache: Dictionary = {}
static var _node_cache: Dictionary = {}


static func load_glb(res_path: String) -> Node3D:
	if res_path.is_empty():
		return null

	if _packed_cache.has(res_path):
		var cached_ps := _packed_cache[res_path] as PackedScene
		if cached_ps != null:
			var inst := cached_ps.instantiate()
			if inst is Node3D:
				return inst as Node3D

	if _node_cache.has(res_path):
		var cached_node := _node_cache[res_path] as Node3D
		if cached_node != null and is_instance_valid(cached_node):
			var dup := cached_node.duplicate()
			if dup is Node3D:
				return dup as Node3D

	# 1. Try imported resource first
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is PackedScene:
			var ps := res as PackedScene
			_packed_cache[res_path] = ps
			var inst := ps.instantiate()
			if inst is Node3D:
				return inst as Node3D

	# 2. Fallback: load directly from disk via GLTFDocument
	var global_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path) or FileAccess.file_exists(res_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(global_path, state)
		if err == OK:
			var generated := doc.generate_scene(state)
			if generated is Node3D:
				var proto := generated as Node3D
				_node_cache[res_path] = proto
				var dup := proto.duplicate()
				if dup is Node3D:
					return dup as Node3D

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
