extends Node3D
class_name SectorGenerator

## Deterministic seeded procedural open-sector generator using FastNoiseLite + MultiMeshInstance3D.

const CRATE_SCENE: PackedScene = preload("res://scenes/supply_crate.tscn")
const TERMINAL_SCENE: PackedScene = preload("res://scenes/bunker_terminal.tscn")
const CORP_DRONE_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_drone.tscn")
const CORP_ENFORCER_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_enforcer.tscn")
const CORP_JUGGERNAUT_BOSS_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_juggernaut_boss.tscn")
const TERRAIN_SHADER: Shader = preload("res://core/shaders/stylized_terrain.gdshader")
const USTerrainChunkScript = preload("res://core/world/us_terrain_chunk.gd")

signal us_region_changed(hub_name: String, biome_id: String, biome_label: String)

const ORIGIN_REBASE_DISTANCE: float = 1500.0

@export var terrain_size: float = 120.0
@export var terrain_subdivisions: int = 40
@export var enable_chunk_streaming: bool = true
@export var us_world_mode: bool = false
@export var chunk_size: float = 120.0
@export var chunk_subdivisions: int = 32

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _amplitude: float = 4.0
var _active_biome: BiomeProfile = null
var _chunks: Dictionary = {} # Vector2i -> Node3D
var _center_chunk: Vector2i = Vector2i(0, 0)
var _origin_offset: Vector3 = Vector3.ZERO
var _us_anchor_xz: Vector2 = Vector2.ZERO
var _last_us_biome: String = ""
var _last_us_hub_id: String = ""
var _seed_value: int = 0
var _tracked_player: Node3D = null


func generate_sector(seed_value: int, biome: BiomeProfile) -> Vector3:
	_seed_value = seed_value
	_active_biome = biome
	_origin_offset = Vector3.ZERO
	clear_chunks()
	_rng.seed = seed_value
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = biome.noise_frequency if biome else 0.025
	_noise.fractal_octaves = 4
	_amplitude = biome.terrain_amplitude if biome else 4.0

	var ground_color: Color = biome.ground_color if biome else Color(0.36, 0.31, 0.24)
	var prop_color: Color = biome.prop_color if biome else Color(0.45, 0.38, 0.30)
	var accent_color: Color = biome.accent_color if biome else Color(0.2, 0.85, 0.35)
	var prop_count: int = biome.prop_count if biome else 90
	var tower_count: int = biome.grapple_tower_count if biome else 6
	var crate_count: int = biome.supply_crate_count if biome else 4
	var enemy_count: int = biome.enemy_count if biome else 6

	_build_terrain(ground_color)
	_spawn_multimesh_props(prop_count, prop_color)
	_spawn_grapple_towers(tower_count, accent_color)
	_spawn_supply_crates(crate_count)
	_spawn_enemies(enemy_count)
	_spawn_return_terminal()

	if enable_chunk_streaming:
		update_chunks(Vector3.ZERO)

	var spawn_y: float = _sample_height(0.0, 5.0) + 1.5
	return Vector3(0.0, spawn_y, 5.0)


func _process(_delta: float) -> void:
	if not enable_chunk_streaming:
		return
	if _tracked_player == null or not is_instance_valid(_tracked_player):
		_tracked_player = get_tree().get_first_node_in_group("player") as Node3D if get_tree() else null
	if _tracked_player == null:
		return
	var ppos := _tracked_player.global_position
	var flat_dist := Vector2(ppos.x, ppos.z).length()
	if flat_dist > ORIGIN_REBASE_DISTANCE:
		_rebase_origin(Vector3(ppos.x, 0.0, ppos.z))
	update_chunks(_tracked_player.global_position)


func update_chunks(player_local_pos: Vector3) -> void:
	var world_pos := player_local_pos + _origin_offset
	var new_center := Vector2i(
		int(floor(world_pos.x / chunk_size + 0.5)),
		int(floor(world_pos.z / chunk_size + 0.5))
	)
	if not _chunks.is_empty() and new_center == _center_chunk:
		return
	_center_chunk = new_center

	var wanted: Dictionary = {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var coord := Vector2i(new_center.x + dx, new_center.y + dz)
			wanted[coord] = true
			if not _chunks.has(coord) and coord != Vector2i.ZERO:
				_chunks[coord] = _build_chunk(coord)

	var to_remove: Array[Vector2i] = []
	for key in _chunks.keys():
		if not wanted.has(key):
			to_remove.append(key)
	for coord in to_remove:
		var node: Node3D = _chunks[coord]
		_chunks.erase(coord)
		if is_instance_valid(node):
			node.queue_free()


func clear_chunks() -> void:
	for key in _chunks.keys():
		var node: Node3D = _chunks[key]
		if is_instance_valid(node):
			node.queue_free()
	_chunks.clear()


func _rebase_origin(shift: Vector3) -> void:
	_origin_offset += shift
	for child in get_children():
		if child is Node3D:
			(child as Node3D).global_position -= shift
	if _tracked_player and is_instance_valid(_tracked_player):
		_tracked_player.global_position -= shift
	SignalBus.ai_log_message.emit("[OVERRIDE] Floating-origin rebased by (%.0fm, %.0fm)." % [shift.x, shift.z])


func _build_chunk(coord: Vector2i) -> Node3D:
	if us_world_mode:
		return build_us_chunk(coord)
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
	var origin_x := float(coord.x) * chunk_size - _origin_offset.x
	var origin_z := float(coord.y) * chunk_size - _origin_offset.z
	chunk.position = Vector3(origin_x, 0.0, origin_z)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := chunk_size * 0.5
	var step := chunk_size / float(chunk_subdivisions)
	var wx_base := float(coord.x) * chunk_size
	var wz_base := float(coord.y) * chunk_size

	for gz in range(chunk_subdivisions):
		for gx in range(chunk_subdivisions):
			var lx0 := -half + gx * step
			var lz0 := -half + gz * step
			var lx1 := lx0 + step
			var lz1 := lz0 + step

			var v00 := Vector3(lx0, _sample_height(wx_base + lx0, wz_base + lz0), lz0)
			var v10 := Vector3(lx1, _sample_height(wx_base + lx1, wz_base + lz0), lz0)
			var v01 := Vector3(lx0, _sample_height(wx_base + lx0, wz_base + lz1), lz1)
			var v11 := Vector3(lx1, _sample_height(wx_base + lx1, wz_base + lz1), lz1)

			st.set_uv(Vector2(float(gx) / chunk_subdivisions, float(gz) / chunk_subdivisions))
			st.add_vertex(v00)
			st.set_uv(Vector2(float(gx + 1) / chunk_subdivisions, float(gz) / chunk_subdivisions))
			st.add_vertex(v10)
			st.set_uv(Vector2(float(gx + 1) / chunk_subdivisions, float(gz + 1) / chunk_subdivisions))
			st.add_vertex(v11)

			st.set_uv(Vector2(float(gx) / chunk_subdivisions, float(gz) / chunk_subdivisions))
			st.add_vertex(v00)
			st.set_uv(Vector2(float(gx + 1) / chunk_subdivisions, float(gz + 1) / chunk_subdivisions))
			st.add_vertex(v11)
			st.set_uv(Vector2(float(gx) / chunk_subdivisions, float(gz + 1) / chunk_subdivisions))
			st.add_vertex(v01)

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _active_biome.ground_color if _active_biome else Color(0.36, 0.31, 0.24)
	mat.roughness = 0.92
	mesh.surface_set_material(0, mat)

	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	chunk.add_child(body)

	add_child(chunk)
	return chunk


func build_us_chunk(coord: Vector2i) -> USTerrainChunk:
	var chunk := USTerrainChunkScript.new() as USTerrainChunk
	chunk.name = "USChunk_%d_%d" % [coord.x, coord.y]
	var origin_x := float(coord.x) * chunk_size - _origin_offset.x
	var origin_z := float(coord.y) * chunk_size - _origin_offset.z
	chunk.position = Vector3(origin_x, 0.0, origin_z)
	var us_center := _us_anchor_xz + Vector2(float(coord.x) * chunk_size, float(coord.y) * chunk_size)
	chunk.build(coord, chunk_size, chunk_subdivisions, us_center)
	add_child(chunk)
	return chunk


func get_current_us_xz(local_pos: Vector3 = Vector3.ZERO) -> Vector2:
	return _us_anchor_xz + Vector2(local_pos.x + _origin_offset.x, local_pos.z + _origin_offset.z)


func check_us_region_transition(world_xz: Vector2) -> void:
	var biome_id := USWorldMap.get_biome(world_xz.x, world_xz.y)
	var nearest := USWorldMap.get_nearest_hub(world_xz)
	var hub_id := str(nearest.get("id", ""))
	if biome_id != _last_us_biome or hub_id != _last_us_hub_id:
		_last_us_biome = biome_id
		_last_us_hub_id = hub_id
		var hub_name := str(nearest.get("name", "UNKNOWN SECTOR"))
		var biome_label := USWorldMap.get_biome_label(biome_id)
		us_region_changed.emit(hub_name, biome_id, biome_label)


func teleport_to_us_hub(hub_id: String) -> Vector3:
	var hub := USWorldMap.get_hub(hub_id)
	if hub.is_empty():
		return Vector3.ZERO
	_us_anchor_xz = hub.get("world_pos", Vector2.ZERO)
	_origin_offset = Vector3.ZERO
	_center_chunk = Vector2i(999999, 999999)
	clear_chunks()
	if us_world_mode:
		update_chunks(Vector3.ZERO)
	check_us_region_transition(_us_anchor_xz)
	var h := USWorldMap.get_height(_us_anchor_xz.x, _us_anchor_xz.y)
	return Vector3(0.0, h + 1.5, 0.0)


func _sample_height(x: float, z: float) -> float:
	# Keep a flatter landing pad near the center spawn & return terminal
	var dist_center := Vector2(x, z).length()
	var flatten := clampf((dist_center - 8.0) / 14.0, 0.0, 1.0)
	return _noise.get_noise_2d(x, z) * _amplitude * flatten


func _build_terrain(ground_color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half := terrain_size * 0.5
	var step := terrain_size / float(terrain_subdivisions)

	for gz in range(terrain_subdivisions):
		for gx in range(terrain_subdivisions):
			var x0 := -half + gx * step
			var z0 := -half + gz * step
			var x1 := x0 + step
			var z1 := z0 + step

			var v00 := Vector3(x0, _sample_height(x0, z0), z0)
			var v10 := Vector3(x1, _sample_height(x1, z0), z0)
			var v01 := Vector3(x0, _sample_height(x0, z1), z1)
			var v11 := Vector3(x1, _sample_height(x1, z1), z1)

			st.set_uv(Vector2(float(gx) / terrain_subdivisions, float(gz) / terrain_subdivisions))
			st.add_vertex(v00)
			st.set_uv(Vector2(float(gx + 1) / terrain_subdivisions, float(gz) / terrain_subdivisions))
			st.add_vertex(v10)
			st.set_uv(Vector2(float(gx + 1) / terrain_subdivisions, float(gz + 1) / terrain_subdivisions))
			st.add_vertex(v11)

			st.set_uv(Vector2(float(gx) / terrain_subdivisions, float(gz) / terrain_subdivisions))
			st.add_vertex(v00)
			st.set_uv(Vector2(float(gx + 1) / terrain_subdivisions, float(gz + 1) / terrain_subdivisions))
			st.add_vertex(v11)
			st.set_uv(Vector2(float(gx) / terrain_subdivisions, float(gz + 1) / terrain_subdivisions))
			st.add_vertex(v01)

	st.generate_normals()
	var mesh := st.commit()

	if _active_biome != null and not _active_biome.terrain_albedo_path.is_empty() and ResourceLoader.exists(_active_biome.terrain_albedo_path):
		var smat := ShaderMaterial.new()
		smat.shader = TERRAIN_SHADER
		smat.set_shader_parameter("albedo_tex", ResourceLoader.load(_active_biome.terrain_albedo_path))
		if ResourceLoader.exists(_active_biome.terrain_normal_path):
			smat.set_shader_parameter("normal_tex", ResourceLoader.load(_active_biome.terrain_normal_path))
		if ResourceLoader.exists(_active_biome.terrain_rough_path):
			smat.set_shader_parameter("rough_tex", ResourceLoader.load(_active_biome.terrain_rough_path))
		smat.set_shader_parameter("tint_color", ground_color)
		smat.set_shader_parameter("uv_scale", _active_biome.terrain_uv_scale)
		mesh.surface_set_material(0, smat)
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ground_color
		mat.roughness = 0.92
		mesh.surface_set_material(0, mat)

	var body := StaticBody3D.new()
	body.name = "ProceduralTerrain"

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)

	add_child(body)


func _spawn_multimesh_props(count: int, prop_color: Color) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.4, 2.2, 1.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = prop_color
	mat.roughness = 0.85
	box.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BiomeProps"
	mmi.multimesh = mm

	var placed := 0
	var half := terrain_size * 0.42
	for _i in range(count * 2):
		if placed >= count:
			break
		var x := _rng.randf_range(-half, half)
		var z := _rng.randf_range(-half, half)
		if Vector2(x, z).length() < 9.0:
			continue
		var y := _sample_height(x, z)
		var s := Vector3(
			_rng.randf_range(0.6, 2.4),
			_rng.randf_range(0.5, 3.0),
			_rng.randf_range(0.6, 2.4)
		)
		var yaw := _rng.randf_range(0.0, TAU)
		var basis := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(s)
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, y + s.y * 0.8, z)))
		mm.set_instance_color(placed, Color(
			_rng.randf_range(0.8, 1.15),
			_rng.randf_range(0.8, 1.15),
			_rng.randf_range(0.8, 1.15)
		))
		placed += 1

	mm.visible_instance_count = placed
	add_child(mmi)


func _spawn_grapple_towers(count: int, accent_color: Color) -> void:
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.18, 0.2, 0.24)
	pillar_mat.metallic = 0.5
	pillar_mat.roughness = 0.4

	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = accent_color
	beacon_mat.emission_enabled = true
	beacon_mat.emission = accent_color
	beacon_mat.emission_energy_multiplier = 2.0

	for i in range(count):
		var angle := (TAU / float(max(count, 1))) * i + _rng.randf_range(-0.3, 0.3)
		var radius := _rng.randf_range(16.0, 38.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var y := _sample_height(x, z)
		var height := _rng.randf_range(7.0, 13.0)

		var tower := StaticBody3D.new()
		tower.name = "GrappleTower_%d" % i
		tower.position = Vector3(x, y, z)
		tower.add_to_group("grapple_point")

		var mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.35
		cyl.bottom_radius = 0.55
		cyl.height = height
		cyl.material = pillar_mat
		mesh.mesh = cyl
		mesh.position = Vector3(0.0, height * 0.5, 0.0)
		tower.add_child(mesh)

		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.5
		shape.height = height
		col.shape = shape
		col.position = Vector3(0.0, height * 0.5, 0.0)
		tower.add_child(col)

		var beacon := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.45
		sphere.height = 0.9
		sphere.material = beacon_mat
		beacon.mesh = sphere
		beacon.position = Vector3(0.0, height + 0.5, 0.0)
		tower.add_child(beacon)

		add_child(tower)


func _spawn_supply_crates(count: int) -> void:
	for i in range(count):
		var x := _rng.randf_range(-26.0, 26.0)
		var z := _rng.randf_range(-26.0, 26.0)
		if Vector2(x, z).length() < 7.0:
			x += 9.0
		var y := _sample_height(x, z)
		var crate := CRATE_SCENE.instantiate()
		crate.name = "SupplyCrate_%d" % i
		crate.position = Vector3(x, y + 0.5, z)
		add_child(crate)


func _spawn_enemies(count: int) -> void:
	var boss_interval := 12
	for i in range(count):
		var scene: PackedScene = CORP_DRONE_SCENE
		var kind := "CorpDrone"
		if (i + 1) % 3 == 0:
			scene = CORP_ENFORCER_SCENE
			kind = "CorpEnforcer"
		if (i + 1) % boss_interval == 0:
			scene = CORP_JUGGERNAUT_BOSS_SCENE
			kind = "CorpJuggernautBoss"
		var x := _rng.randf_range(-26.0, 26.0)
		var z := _rng.randf_range(-26.0, 26.0)
		if Vector2(x, z).length() < 7.0:
			x += 9.0
		var y := _sample_height(x, z)
		var enemy := scene.instantiate() as EnemyBase
		enemy.name = "%s_%d" % [kind, i]
		enemy.position = Vector3(x, y + 1.2, z)
		add_child(enemy)


func _spawn_return_terminal() -> void:
	var term := TERMINAL_SCENE.instantiate()
	term.name = "NexusReturnTerminal"
	var y := _sample_height(0.0, -3.5)
	term.position = Vector3(0.0, y + 0.9, -3.5)
	if "is_locked" in term:
		term.is_locked = false
	add_child(term)
