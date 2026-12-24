extends RefCounted
class_name AssetResolver

## Resolves .glb/.gltf models from mod-pack asset folders, with stylized sci-fi fallbacks.

static func list_models(folder_path: String) -> Array[String]:
	var results: Array[String] = []
	var dir := DirAccess.open(folder_path)
	if dir == null:
		return results
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if not dir.current_is_dir():
			var lower := name.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				results.append(folder_path.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()
	results.sort()
	return results


static func instantiate_first_or_fallback(folder_path: String, fallback_callable: Callable) -> Node3D:
	var models := list_models(folder_path)
	if not models.is_empty():
		var res := ResourceLoader.load(models[0])
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
	return fallback_callable.call() as Node3D


static func build_stylized_box(size: Vector3, base_color: Color, neon_color: Color = Color.TRANSPARENT) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.metallic = 0.45
	mat.roughness = 0.38
	mesh.material = mat
	body.mesh = mesh
	root.add_child(body)

	if neon_color.a > 0.01:
		var trim := MeshInstance3D.new()
		var tmesh := BoxMesh.new()
		tmesh.size = Vector3(size.x * 1.03, maxf(0.06, size.y * 0.08), size.z * 1.03)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = neon_color
		tmat.emission_enabled = true
		tmat.emission = neon_color
		tmat.emission_energy_multiplier = 2.6
		tmesh.material = tmat
		trim.mesh = tmesh
		trim.position = Vector3(0.0, size.y * 0.25, 0.0)
		root.add_child(trim)

	return root
