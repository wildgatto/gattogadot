class_name PooledDecalManager
extends Node3D

## Pooled 3D Decal scorch / plasma impact marks capped for RX 7800 XT and Laptop Low presets.

var max_decals: int = 64
var _pool: Array[Decal] = []
var _next_idx: int = 0


func set_laptop_low_mode(enabled: bool) -> void:
	max_decals = 16 if enabled else 64
	while _pool.size() > max_decals:
		var old: Decal = _pool.pop_back()
		if is_instance_valid(old):
			old.queue_free()


func spawn_scorch(world_pos: Vector3, normal: Vector3 = Vector3.UP, size: float = 1.4) -> Decal:
	if max_decals <= 0:
		return null
	var d: Decal = null
	if _pool.size() < max_decals:
		d = Decal.new()
		d.size = Vector3(size, 0.6, size)
		d.modulate = Color(0.15, 0.14, 0.18, 0.85)
		add_child(d)
		_pool.append(d)
	else:
		d = _pool[_next_idx % _pool.size()]
		_next_idx = (_next_idx + 1) % _pool.size()
	d.global_position = world_pos + normal * 0.05
	d.size = Vector3(size, 0.6, size)
	return d
