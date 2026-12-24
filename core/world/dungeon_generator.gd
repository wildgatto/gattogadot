class_name DungeonGenerator
extends Node3D

## T08: Modular indoor corporate vault dungeon generator.
## Stitches Entry Hall, Server Corridor, Security Arena, and Boss Vault rooms
## via Marker3D ExitConnector/EntryConnector anchors.

const TERMINAL_SCENE: PackedScene = preload("res://scenes/bunker_terminal.tscn")
const CRATE_SCENE: PackedScene = preload("res://scenes/supply_crate.tscn")
const CORP_DRONE_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_drone.tscn")
const CORP_ENFORCER_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_enforcer.tscn")
const CORP_JUGGERNAUT_BOSS_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_juggernaut_boss.tscn")
const ENCORE_TERMINAL_SCENE: PackedScene = preload("res://scenes/encore_terminal.tscn")

enum RoomType {
	ENTRY_HALL,
	SERVER_CORRIDOR,
	SECURITY_ARENA,
	BOSS_VAULT,
}

var _rng := RandomNumberGenerator.new()


func generate_dungeon(seed_value: int, corridor_count: int = 2) -> Vector3:
	_rng.seed = seed_value
	for child in get_children():
		remove_child(child)
		child.queue_free()

	var sequence: Array[RoomType] = [RoomType.ENTRY_HALL]
	for i in range(maxi(corridor_count, 1)):
		sequence.append(RoomType.SERVER_CORRIDOR if i % 2 == 0 else RoomType.SECURITY_ARENA)
	sequence.append(RoomType.BOSS_VAULT)

	var cursor_pos := Vector3.ZERO
	for idx in sequence.size():
		var room := _build_room(sequence[idx], idx)
		room.position = cursor_pos
		add_child(room)
		var exit_marker := room.get_node_or_null("ExitConnector") as Marker3D
		if exit_marker != null:
			cursor_pos = room.position + exit_marker.position

	return Vector3(0.0, 1.4, 3.0)


func _build_room(room_type: RoomType, index: int) -> Node3D:
	var room := Node3D.new()
	var size := Vector3(14.0, 5.0, 14.0)
	var wall_color := Color(0.16, 0.19, 0.24)
	var accent_color := Color(0.15, 0.85, 1.0)

	match room_type:
		RoomType.ENTRY_HALL:
			room.name = "EntryHall_%d" % index
			size = Vector3(12.0, 5.0, 12.0)
			accent_color = Color(0.2, 0.9, 0.65)
		RoomType.SERVER_CORRIDOR:
			room.name = "ServerCorridor_%d" % index
			size = Vector3(8.0, 4.5, 18.0)
			accent_color = Color(0.15, 0.85, 1.0)
		RoomType.SECURITY_ARENA:
			room.name = "SecurityArena_%d" % index
			size = Vector3(20.0, 6.5, 20.0)
			accent_color = Color(1.0, 0.55, 0.15)
		RoomType.BOSS_VAULT:
			room.name = "BossVault_%d" % index
			size = Vector3(24.0, 8.0, 24.0)
			accent_color = Color(1.0, 0.2, 0.35)

	_add_room_shell(room, size, wall_color, accent_color)

	var entry_marker := Marker3D.new()
	entry_marker.name = "EntryConnector"
	entry_marker.position = Vector3(0.0, 0.0, size.z * 0.5)
	room.add_child(entry_marker)

	var exit_marker := Marker3D.new()
	exit_marker.name = "ExitConnector"
	exit_marker.position = Vector3(0.0, 0.0, -size.z)
	room.add_child(exit_marker)

	# Room-specific contents
	if room_type == RoomType.ENTRY_HALL:
		var term := TERMINAL_SCENE.instantiate() as Node3D
		if term:
			term.position = Vector3(3.2, 0.9, -2.0)
			if "is_locked" in term:
				term.is_locked = false
			room.add_child(term)
	elif room_type == RoomType.SECURITY_ARENA:
		_spawn_enemy(room, CORP_ENFORCER_SCENE, Vector3(-4.0, 0.2, -size.z * 0.5))
		_spawn_enemy(room, CORP_DRONE_SCENE, Vector3(4.0, 0.2, -size.z * 0.5))
		_spawn_crate(room, Vector3(0.0, 0.5, -size.z * 0.5))
	elif room_type == RoomType.SERVER_CORRIDOR:
		_spawn_enemy(room, CORP_DRONE_SCENE, Vector3(0.0, 0.2, -size.z * 0.5))
	elif room_type == RoomType.BOSS_VAULT:
		_spawn_enemy(room, CORP_JUGGERNAUT_BOSS_SCENE, Vector3(0.0, 0.2, -size.z * 0.55))
		_spawn_crate(room, Vector3(-6.0, 0.5, -size.z * 0.35))
		_spawn_crate(room, Vector3(6.0, 0.5, -size.z * 0.35))
		var encore := ENCORE_TERMINAL_SCENE.instantiate() as Node3D
		if encore != null:
			encore.position = Vector3(-4.5, 0.0, -2.5)
			room.add_child(encore)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, size.y - 1.2, -size.z * 0.5)
	light.light_color = accent_color
	light.light_energy = 3.2
	light.omni_range = maxf(size.x, size.z) * 1.1
	room.add_child(light)

	return room


func _add_room_shell(room: Node3D, size: Vector3, wall_color: Color, accent_color: Color) -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = wall_color.darkened(0.25)
	floor_mat.metallic = 0.35
	floor_mat.roughness = 0.6

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wall_color
	wall_mat.metallic = 0.4
	wall_mat.roughness = 0.5

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = accent_color
	trim_mat.emission_enabled = true
	trim_mat.emission = accent_color
	trim_mat.emission_energy_multiplier = 2.0

	var half_z := -size.z * 0.5
	# Floor
	_add_slab(room, Vector3(size.x, 0.4, size.z), Vector3(0.0, -0.2, half_z), floor_mat)
	# Ceiling
	_add_slab(room, Vector3(size.x, 0.4, size.z), Vector3(0.0, size.y, half_z), floor_mat)
	# Side walls
	_add_slab(room, Vector3(0.5, size.y, size.z), Vector3(-size.x * 0.5, size.y * 0.5, half_z), wall_mat)
	_add_slab(room, Vector3(0.5, size.y, size.z), Vector3(size.x * 0.5, size.y * 0.5, half_z), wall_mat)
	# Neon floor trim strips
	_add_slab(room, Vector3(0.18, 0.12, size.z), Vector3(-size.x * 0.5 + 0.35, 0.08, half_z), trim_mat, false)
	_add_slab(room, Vector3(0.18, 0.12, size.z), Vector3(size.x * 0.5 - 0.35, 0.08, half_z), trim_mat, false)


func _add_slab(parent: Node3D, slab_size: Vector3, pos: Vector3, mat: Material, with_collision: bool = true) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = slab_size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = slab_size
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)


func _spawn_enemy(room: Node3D, scene: PackedScene, pos: Vector3) -> void:
	var e := scene.instantiate() as Node3D
	if e:
		e.position = pos
		room.add_child(e)


func _spawn_crate(room: Node3D, pos: Vector3) -> void:
	var c := CRATE_SCENE.instantiate() as Node3D
	if c:
		c.position = pos
		room.add_child(c)
