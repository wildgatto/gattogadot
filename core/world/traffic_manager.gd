class_name TrafficManager
extends Node3D

## Spawns and recycles ambient autonomous TrafficVehicles along each US state's
## road loops. Caps active vehicles for performance (6 on High, 3 on laptop_low)
## and recycles unmounted vehicles beyond 180m from the player.

const TrafficVehicleScript = preload("res://core/vehicles/traffic_vehicle.gd")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")

const MAX_VEHICLES_HIGH: int = 6
const MAX_VEHICLES_LOW: int = 3
const RECYCLE_DISTANCE: float = 180.0
const MIN_SPAWN_DIST_FROM_PLAYER: float = 24.0
const MAX_SPAWN_DIST_FROM_PLAYER: float = 128.0
const CHECK_INTERVAL: float = 0.85
const RIGHT_LANE_OFFSET: float = 2.2
const HIGHWAY_BASE_Y_OFFSET: float = 0.08
const HIGHWAY_LOOP_LAYER_STEP: float = 0.025

var active_hub_id: String = ""
var megacorp_name: String = "OmniSynergy Dynamics"
var anchor_y: float = 0.0

var _active: bool = false
var _road_loops: Array = []
var _vehicles: Array[Node3D] = []
var _check_timer: float = 0.0
var _spawn_serial: int = 0


func _ready() -> void:
	add_to_group("traffic_manager")


func start_for_hub(hub_id: String, road_loops: Array, p_megacorp: String, p_anchor_y: float = 0.0) -> void:
	clear_all()
	active_hub_id = hub_id
	megacorp_name = p_megacorp if not p_megacorp.is_empty() else "OmniSynergy Dynamics"
	anchor_y = p_anchor_y
	_road_loops = _sanitize_loops(road_loops, hub_id, p_anchor_y)
	_active = not _road_loops.is_empty()
	_check_timer = 0.0
	if _active:
		_populate_initial_traffic()


func clear_all() -> void:
	_active = false
	for v in _vehicles:
		if v != null and is_instance_valid(v):
			if v.has_method("is_mounted") and bool(v.call("is_mounted")) and v.has_method("force_dismount"):
				v.call("force_dismount")
			v.queue_free()
	_vehicles.clear()
	for child in get_children():
		if is_instance_valid(child):
			child.queue_free()
	_road_loops.clear()
	active_hub_id = ""


func get_active_count() -> int:
	var count := 0
	for v in _vehicles:
		if v != null and is_instance_valid(v):
			count += 1
	return count


func get_max_vehicles() -> int:
	return MAX_VEHICLES_HIGH if CombatJuice.is_high_quality() else MAX_VEHICLES_LOW


func _sanitize_loops(raw_loops: Array, hub_id: String, p_anchor_y: float) -> Array:
	var out: Array = []
	for entry in raw_loops:
		if entry is Array and (entry as Array).size() >= 3:
			var pts: Array[Vector3] = []
			for p in (entry as Array):
				if p is Vector3:
					pts.append(p as Vector3)
			if pts.size() >= 3:
				out.append(pts)
	if out.is_empty():
		out.append(_build_fallback_loop(hub_id, p_anchor_y))
	return out


func _build_fallback_loop(hub_id: String, p_anchor_y: float) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var count := 16
	var radius := 64.0
	for i in range(count):
		var a := (TAU * float(i)) / float(count)
		var x := cos(a) * radius
		var z := sin(a) * radius - 8.0
		var y := StateMapBuilderScript.sample_terrain_height(x, z, hub_id) if not hub_id.is_empty() else p_anchor_y
		pts.append(Vector3(x, y, z))
	return pts


func _populate_initial_traffic() -> void:
	var cap := get_max_vehicles()
	for _i in range(cap):
		_spawn_vehicle(true)


func _process(delta: float) -> void:
	if not _active:
		return
	_check_timer += delta
	if _check_timer < CHECK_INTERVAL:
		return
	_check_timer = 0.0
	_recycle_and_refill()


func _recycle_and_refill() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	var has_player := (player != null and is_instance_valid(player) and player.is_inside_tree())
	var ppos := player.global_position if has_player else Vector3.ZERO

	var i := _vehicles.size() - 1
	while i >= 0:
		var v := _vehicles[i]
		if v == null or not is_instance_valid(v):
			_vehicles.remove_at(i)
			i -= 1
			continue
		var is_mounted := v.has_method("is_mounted") and bool(v.call("is_mounted"))
		var is_hijacked := v.has_method("is_hijacked") and bool(v.call("is_hijacked"))
		if has_player and not is_mounted and not is_hijacked:
			if v.global_position.distance_to(ppos) > RECYCLE_DISTANCE:
				v.queue_free()
				_vehicles.remove_at(i)
		i -= 1

	var cap := get_max_vehicles()
	if _vehicles.size() < cap:
		_spawn_vehicle(false)


func _pick_archetype() -> int:
	var roll := randf()
	if roll < 0.56:
		return TrafficVehicleScript.Archetype.CIVILIAN
	if roll < 0.85:
		return TrafficVehicleScript.Archetype.PATROL
	return TrafficVehicleScript.Archetype.HAULER


func _spawn_vehicle(initial_fill: bool) -> Node3D:
	if _road_loops.is_empty():
		return null

	var loop_idx := randi() % _road_loops.size()
	var loop_pts: Array[Vector3] = _road_loops[loop_idx]
	if loop_pts.size() < 3:
		return null

	var player := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	var has_player := (player != null and is_instance_valid(player) and player.is_inside_tree())
	var ppos := player.global_position if has_player else Vector3.ZERO

	var chosen_idx := randi() % loop_pts.size()
	if has_player:
		var best_idx := chosen_idx
		var found := false
		for _attempt in range(10):
			var cand_idx := randi() % loop_pts.size()
			var dist := loop_pts[cand_idx].distance_to(ppos)
			var min_d := 18.0 if initial_fill else MIN_SPAWN_DIST_FROM_PLAYER
			if dist >= min_d and dist <= MAX_SPAWN_DIST_FROM_PLAYER:
				var clear := true
				for other in _vehicles:
					if other != null and is_instance_valid(other) and other.global_position.distance_to(loop_pts[cand_idx]) < 14.0:
						clear = false
						break
				if clear:
					best_idx = cand_idx
					found = true
					break
		if not found and not initial_fill:
			return null
		chosen_idx = best_idx

	var dir := 1 if (randf() < 0.5) else -1
	var lane_off := RIGHT_LANE_OFFSET  # Always +2.2m to the right of the travel tangent
	var arch := _pick_archetype()
	var hover_variant := (arch == TrafficVehicleScript.Archetype.CIVILIAN and randf() < 0.25)

	var n := loop_pts.size()
	var prev_pt := loop_pts[posmod(chosen_idx - dir, n)]
	var spawn_pt := loop_pts[chosen_idx]
	var next_pt := loop_pts[posmod(chosen_idx + dir, n)]
	var f_prev := spawn_pt - prev_pt
	var f_next := next_pt - spawn_pt
	f_prev.y = 0.0
	f_next.y = 0.0
	var fwd := ((f_prev.normalized() if f_prev.length_squared() > 0.0001 else Vector3.ZERO) + (f_next.normalized() if f_next.length_squared() > 0.0001 else Vector3.ZERO))
	if fwd.length_squared() < 0.0001:
		fwd = f_next if f_next.length_squared() > 0.0001 else Vector3.FORWARD
	fwd = fwd.normalized()
	var right_n := fwd.cross(Vector3.UP).normalized()
	var road_y_off := HIGHWAY_BASE_Y_OFFSET + float(loop_idx) * HIGHWAY_LOOP_LAYER_STEP
	var world_pos := spawn_pt + right_n * lane_off
	world_pos.y = StateMapBuilderScript.sample_terrain_height(world_pos.x, world_pos.z, active_hub_id) + road_y_off

	# Avoid spawning directly on top of another active vehicle in the same lane
	for other in _vehicles:
		if other != null and is_instance_valid(other) and other.global_position.distance_to(world_pos) < 12.0:
			if not initial_fill:
				return null

	var veh := TrafficVehicleScript.new()
	_spawn_serial += 1
	veh.name = "TrafficVehicle_%d" % _spawn_serial
	veh.configure(arch, megacorp_name, active_hub_id, loop_pts, posmod(chosen_idx + dir, n), dir, lane_off, hover_variant)
	veh.ride_height = road_y_off
	if arch == TrafficVehicleScript.Archetype.CIVILIAN and not hover_variant:
		var variants: Array[String] = TrafficVehicleScript.CIVILIAN_VARIANT_IDS
		if not variants.is_empty():
			veh.set_civilian_variant(variants[randi() % variants.size()])
	add_child(veh)
	veh.global_position = world_pos
	veh.rotation.y = atan2(-fwd.x, -fwd.z)
	veh.destroyed.connect(_on_vehicle_destroyed)
	_vehicles.append(veh)
	return veh


func _on_vehicle_destroyed(veh: Node, _world_pos: Vector3) -> void:
	var idx := _vehicles.find(veh as Node3D)
	if idx >= 0:
		_vehicles.remove_at(idx)
