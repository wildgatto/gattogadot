extends Node3D
class_name USTerrainChunk

## Lightweight 32x32 quad ArrayMesh + HeightMapShape3D terrain chunk sampled from USWorldMap.
## Includes translucent coastline/Great Lakes water plane at y = 0 when any sample is below sea level.

var chunk_coord: Vector2i = Vector2i.ZERO
var chunk_size: float = 120.0
var subdivisions: int = 32
var biome_id: String = "corp_wasteland"
var has_water: bool = false
var water_plane: MeshInstance3D = null
var terrain_mesh_instance: MeshInstance3D = null


func build(coord: Vector2i, size_m: float, quads: int, us_world_center: Vector2) -> void:
	chunk_coord = coord
	chunk_size = size_m
	subdivisions = clampi(quads, 4, 64)

	var half := chunk_size * 0.5
	var step := chunk_size / float(subdivisions)
	var verts_per_side := subdivisions + 1
	var wx_base := us_world_center.x
	var wz_base := us_world_center.y

	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var map_data := PackedFloat32Array()

	positions.resize(verts_per_side * verts_per_side)
	normals.resize(verts_per_side * verts_per_side)
	uvs.resize(verts_per_side * verts_per_side)
	map_data.resize(verts_per_side * verts_per_side)

	has_water = false
	for gz in range(verts_per_side):
		var lz := -half + float(gz) * step
		for gx in range(verts_per_side):
			var lx := -half + float(gx) * step
			var idx := gz * verts_per_side + gx
			var h := USWorldMap.get_height(wx_base + lx, wz_base + lz)
			if h < 0.0:
				has_water = true
			positions[idx] = Vector3(lx, h, lz)
			normals[idx] = Vector3.UP
			uvs[idx] = Vector2(float(gx) / float(subdivisions), float(gz) / float(subdivisions))
			map_data[idx] = h

	# Compute smooth normals from neighbor heights
	for gz in range(verts_per_side):
		for gx in range(verts_per_side):
			var idx := gz * verts_per_side + gx
			var h_l := map_data[gz * verts_per_side + maxi(gx - 1, 0)]
			var h_r := map_data[gz * verts_per_side + mini(gx + 1, subdivisions)]
			var h_d := map_data[maxi(gz - 1, 0) * verts_per_side + gx]
			var h_u := map_data[mini(gz + 1, subdivisions) * verts_per_side + gx]
			normals[idx] = Vector3(h_l - h_r, 2.0 * step, h_d - h_u).normalized()

	for gz in range(subdivisions):
		for gx in range(subdivisions):
			var i00 := gz * verts_per_side + gx
			var i10 := i00 + 1
			var i01 := (gz + 1) * verts_per_side + gx
			var i11 := i01 + 1
			indices.append(i00)
			indices.append(i10)
			indices.append(i11)
			indices.append(i00)
			indices.append(i11)
			indices.append(i01)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	biome_id = USWorldMap.get_biome(wx_base, wz_base)
	var mat := StandardMaterial3D.new()
	var bcol := USWorldMap.get_biome_color(biome_id)
	mat.albedo_color = bcol.darkened(0.45) if biome_id != "ocean" else Color(0.12, 0.22, 0.30)
	mat.roughness = 0.90
	mesh.surface_set_material(0, mat)

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	terrain_mesh_instance = MeshInstance3D.new()
	terrain_mesh_instance.mesh = mesh
	body.add_child(terrain_mesh_instance)

	var col := CollisionShape3D.new()
	var hshape := HeightMapShape3D.new()
	hshape.map_width = verts_per_side
	hshape.map_depth = verts_per_side
	hshape.map_data = map_data
	col.shape = hshape
	col.scale = Vector3(step, 1.0, step)
	body.add_child(col)
	add_child(body)

	if has_water:
		_build_water_plane()


func _build_water_plane() -> void:
	water_plane = MeshInstance3D.new()
	water_plane.name = "WaterPlane"
	var plane := PlaneMesh.new()
	plane.size = Vector2(chunk_size, chunk_size)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.06, 0.38, 0.56, 0.72)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.15
	wmat.metallic = 0.2
	plane.material = wmat
	water_plane.mesh = plane
	water_plane.position = Vector3(0.0, 0.0, 0.0)
	add_child(water_plane)
