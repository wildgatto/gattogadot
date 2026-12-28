extends RefCounted
class_name AssetResolver

## Resolves .glb/.gltf models from mod-pack asset folders, with stylized sci-fi fallbacks,
## automatic cel-shading, bounds normalization, and animation binding.

const CEL_SHADER: Shader = preload("res://core/visuals/cel_material.gdshader")

const MODELS_ROOT := "res://packs/base_campaign/assets/models"
const DIR_WEAPONS := "res://packs/base_campaign/assets/models/weapons"
const DIR_CORP_DRONE := "res://packs/base_campaign/assets/models/enemies/corp_drone"
const DIR_CORP_ENFORCER := "res://packs/base_campaign/assets/models/enemies/corp_enforcer"
const DIR_MIRROR_BOSS := "res://packs/base_campaign/assets/models/enemies/mirror_boss"
const DIR_HOVER_BIKE := "res://packs/base_campaign/assets/models/vehicles/hover_bike"
const DIR_CONVOY_HAULER := "res://packs/base_campaign/assets/models/vehicles/convoy_hauler"
const DIR_BUILDINGS := "res://packs/base_campaign/assets/models/props/buildings"
const DIR_COVER := "res://packs/base_campaign/assets/models/props/cover"

const AUTO_ANIM_PRIORITY: Array[String] = ["Idle", "Walk", "Run", "Attack", "Death"]

static var _mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}


static func list_models(folder_path: String) -> Array[String]:
	var results: Array[String] = []
	var search_folders: Array[String] = []
	# Check active user mod asset roots first so mods override base_campaign assets.
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var mm := tree.root.get_node_or_null("ModManager")
		if mm != null and mm.has_method("get_active_asset_roots"):
			var rel := folder_path.trim_prefix("res://packs/base_campaign/assets/")
			if rel != folder_path:
				var mod_roots: Array = mm.call("get_active_asset_roots")
				for mr in mod_roots:
					search_folders.append(str(mr).path_join(rel))
	search_folders.append(folder_path)

	for cur_folder in search_folders:
		var dir := DirAccess.open(cur_folder)
		if dir != null:
			dir.list_dir_begin()
			var name := dir.get_next()
			while not name.is_empty():
				if not dir.current_is_dir():
					var clean_name := name.trim_suffix(".remap")
					var lower := clean_name.to_lower()
					if lower.ends_with(".glb") or lower.ends_with(".gltf"):
						var full_path := cur_folder.path_join(clean_name)
						if not results.has(full_path):
							results.append(full_path)
				name = dir.get_next()
			dir.list_dir_end()
		if not results.is_empty():
			break
		var clean_path := cur_folder.trim_suffix("/")
		for ext in [".glb", ".gltf"]:
			var candidate: String = clean_path + str(ext)
			if ResourceLoader.exists(candidate):
				results.append(candidate)
		if not results.is_empty():
			break
	results.sort()
	return results


static func list_preferred_models(
	folder_path: String,
	preferred_patterns: Array[String],
	exclude_patterns: Array[String] = []
) -> Array[String]:
	var all_models := list_models(folder_path)
	if all_models.is_empty():
		return all_models
	var filtered: Array[String] = []
	for path in all_models:
		var fname := path.get_file().to_lower()
		var excluded := false
		for ex in exclude_patterns:
			if fname.match(ex.to_lower()):
				excluded = true
				break
		if not excluded:
			filtered.append(path)
	if filtered.is_empty():
		filtered = all_models
	var preferred: Array[String] = []
	for pat in preferred_patterns:
		var pat_lower := pat.to_lower()
		for path in filtered:
			if path.get_file().to_lower().match(pat_lower) and not preferred.has(path):
				preferred.append(path)
	for path in filtered:
		if not preferred.has(path):
			preferred.append(path)
	return preferred


static func instantiate_first_or_fallback(
	folder_path: String,
	fallback_callable: Callable,
	target_height: float = -1.0,
	accent_color: Color = Color.TRANSPARENT,
	auto_animate: bool = false
) -> Node3D:
	return instantiate_preferred_or_fallback(
		folder_path,
		[],
		fallback_callable,
		target_height,
		accent_color,
		auto_animate,
		[]
	)


static func instantiate_preferred_or_fallback(
	folder_path: String,
	preferred_patterns: Array[String],
	fallback_callable: Callable,
	target_height: float = -1.0,
	accent_color: Color = Color.TRANSPARENT,
	auto_animate: bool = false,
	exclude_patterns: Array[String] = []
) -> Node3D:
	var models := list_preferred_models(folder_path, preferred_patterns, exclude_patterns)
	if not models.is_empty():
		var res := ResourceLoader.load(models[0])
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate()
			if inst is Node3D:
				var node := inst as Node3D
				if target_height > 0.0:
					normalize_bounds(node, target_height)
				if accent_color.a > 0.01:
					apply_cel_style(node, accent_color)
				if auto_animate:
					bind_animations(node)
				return node
	return fallback_callable.call() as Node3D


## Recursively applies the project's cel_material.gdshader to MeshInstance3D nodes
## while preserving albedo color/texture and adding faction or element emissive glow.
static func apply_cel_style(root: Node3D, accent_color: Color = Color(0.15, 0.92, 1.0)) -> void:
	if root == null:
		return
	_apply_cel_recursive(root, accent_color)


static func _apply_cel_recursive(node: Node, accent_color: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var existing := mi.get_active_material(i)
				if existing is ShaderMaterial and CEL_SHADER != null and (existing as ShaderMaterial).shader == CEL_SHADER:
					continue
				var base_col := Color(0.75, 0.78, 0.84)
				var emissive_energy := 0.15
				var albedo_tex: Texture2D = null
				var normal_tex: Texture2D = null
				if existing is StandardMaterial3D:
					var std := existing as StandardMaterial3D
					if std.albedo_texture != null:
						continue
					base_col = std.albedo_color
					if std.emission_enabled:
						emissive_energy = maxf(0.8, std.emission_energy_multiplier * 0.5)
					albedo_tex = std.albedo_texture
					normal_tex = std.normal_texture
				if CEL_SHADER != null:
					var cel := ShaderMaterial.new()
					cel.shader = CEL_SHADER
					if albedo_tex != null:
						cel.set_shader_parameter("albedo_texture", albedo_tex)
					if normal_tex != null:
						cel.set_shader_parameter("normal_texture", normal_tex)
						cel.set_shader_parameter("use_normal_map", true)
					cel.set_shader_parameter("albedo_color", base_col)
					cel.set_shader_parameter("rim_color", accent_color)
					cel.set_shader_parameter("rim_strength", 0.55)
					cel.set_shader_parameter("emission_color", accent_color)
					cel.set_shader_parameter("emission_energy", emissive_energy)
					mi.set_surface_override_material(i, cel)
				else:
					var fallback_mat := StandardMaterial3D.new()
					fallback_mat.albedo_color = base_col
					fallback_mat.albedo_texture = albedo_tex
					if normal_tex != null:
						fallback_mat.normal_enabled = true
						fallback_mat.normal_texture = normal_tex
					fallback_mat.emission_enabled = emissive_energy > 0.01
					fallback_mat.emission = accent_color
					fallback_mat.emission_energy_multiplier = emissive_energy
					mi.set_surface_override_material(i, fallback_mat)
	for child in node.get_children():
		_apply_cel_recursive(child, accent_color)


## Uniformly scales root so its maximum combined MeshInstance3D AABB extent matches target_size.
static func normalize_bounds(root: Node3D, target_height: float) -> void:
	if root == null or target_height <= 0.0:
		return
	var bounds := _compute_aabb(root)
	var max_extent := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if max_extent <= 0.001:
		return
	var factor := target_height / max_extent
	root.scale = root.scale * factor
	root.position.y -= bounds.position.y * factor


static func _compute_aabb(root: Node) -> AABB:
	var has_bounds := false
	var combined := AABB()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var parent_xform: Transform3D = item[1]
		var cur_xform := parent_xform
		if cur is Node3D:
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


## Finds an AnimationPlayer inside root and auto-plays the first matching animation.
static func bind_animations(root: Node3D) -> AnimationPlayer:
	if root == null:
		return null
	var anim_player := _find_animation_player(root)
	if anim_player == null:
		return null
	var available := anim_player.get_animation_list()
	if available.is_empty():
		return anim_player
	for candidate in AUTO_ANIM_PRIORITY:
		for anim_name in available:
			if anim_name.to_lower().contains(candidate.to_lower()):
				anim_player.play(anim_name)
				return anim_player
	anim_player.play(available[0])
	return anim_player


static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


## Prints a single startup summary of how many .glb/.gltf models are present vs. fallback.
static func print_model_diagnostics() -> void:
	var folders := {
		"weapons": DIR_WEAPONS,
		"corp_drone": DIR_CORP_DRONE,
		"corp_enforcer": DIR_CORP_ENFORCER,
		"mirror_boss": DIR_MIRROR_BOSS,
		"hover_bike": DIR_HOVER_BIKE,
		"convoy_hauler": DIR_CONVOY_HAULER,
		"buildings": DIR_BUILDINGS,
		"cover": DIR_COVER,
	}
	var parts: Array[String] = []
	var total := 0
	for key in folders.keys():
		var count := list_models(folders[key]).size()
		total += count
		parts.append("%s=%d" % [key, count])
	print("[AssetResolver] Models loaded: %d total (%s)" % [total, ", ".join(parts)])


static func build_stylized_box(size: Vector3, base_color: Color, neon_color: Color = Color.TRANSPARENT) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh := _get_box_mesh("box_body_%s" % str(size), size)
	var mat := _get_box_body_material(base_color)
	mesh.material = mat
	body.mesh = mesh
	root.add_child(body)

	if neon_color.a > 0.01:
		var trim := MeshInstance3D.new()
		var tmesh := _get_box_mesh("box_trim_%s" % str(Vector3(size.x * 1.03, maxf(0.06, size.y * 0.08), size.z * 1.03)), Vector3(size.x * 1.03, maxf(0.06, size.y * 0.08), size.z * 1.03))
		var tmat := _get_box_neon_material(neon_color)
		tmesh.material = tmat
		trim.mesh = tmesh
		trim.position = Vector3(0.0, size.y * 0.25, 0.0)
		root.add_child(trim)

	return root


## Cached BoxMesh lookup keyed by its size signature.
static func _get_box_mesh(cache_key: String, size: Vector3) -> BoxMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as BoxMesh
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh_cache[cache_key] = mesh
	return mesh


## Cached stylized box body material keyed by base color.
static func _get_box_body_material(base_color: Color) -> StandardMaterial3D:
	var key := "box_body_mat_%s" % base_color.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.metallic = 0.45
	mat.roughness = 0.38
	_mat_cache[key] = mat
	return mat


## Cached emissive neon trim material keyed by neon color.
static func _get_box_neon_material(neon_color: Color) -> StandardMaterial3D:
	var key := "box_neon_mat_%s" % neon_color.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = neon_color
	mat.emission_enabled = true
	mat.emission = neon_color
	mat.emission_energy_multiplier = 2.6
	_mat_cache[key] = mat
	return mat
