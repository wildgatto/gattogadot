class_name NpcCrowdManager
extends Node3D

## Spawns and manages ambient/regional NPC crowds in each US state hub.
## Caps at 6 NPCs on High quality and 3 on laptop_low.
## Prioritizes state-specific local(s), then biome local, then a varied
## spread of IQ 1-12 profession archetypes. Broadcasts chaos events (gunfire,
## explosions, nearby enemies, vehicle hijacks) to nearby NPCs.

const NpcCatalogScript = preload("res://core/npcs/npc_catalog.gd")
const AmbientNPCScript = preload("res://core/npcs/ambient_npc.gd")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")

const CROWD_CAP_HIGH: int = 6
const CROWD_CAP_LOW: int = 3
const MIN_DROP_PAD_RADIUS: float = 14.0
const MAX_SPAWN_RADIUS: float = 42.0
const MIN_NPC_SPACING: float = 9.0
const GOVERNOR_CLEAR_RADIUS: float = 10.0
const CHAOS_ALERT_RADIUS: float = 38.0
const SCAN_INTERVAL: float = 1.4

var active_hub_id: String = ""
var active_state_code: String = ""
var active_biome_id: String = ""

var _active: bool = false
var _npcs: Array[Node3D] = []
var _scan_timer: float = 0.0
var _connected_vehicles: Dictionary = {}


func _ready() -> void:
	add_to_group("npc_crowd_manager")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.disconnect(_on_objective_event)


func start_for_hub(hub_id: String, state_code: String, biome_id: String, _road_loops: Array = [], anchor_y: float = 0.0) -> void:
	clear_all()
	active_hub_id = hub_id
	active_state_code = state_code.to_upper().strip_edges()
	active_biome_id = biome_id.to_lower().strip_edges()
	_active = true
	_scan_timer = 0.8

	var cap := CROWD_CAP_HIGH if CombatJuice.is_high_quality() else CROWD_CAP_LOW
	var roster := _build_roster(active_state_code, active_biome_id, cap)
	var positions := _pick_spawn_positions(roster.size(), anchor_y)

	for i in range(roster.size()):
		var spec := roster[i]
		var pos := positions[i] if i < positions.size() else Vector3(float(i) * 3.0, anchor_y, -12.0)
		var npc := AmbientNPCScript.new() as Node3D
		npc.call("configure", str(spec["id"]), hub_id, pos)
		add_child(npc)
		npc.global_position = pos
		_npcs.append(npc)


func clear_all() -> void:
	_active = false
	_connected_vehicles.clear()
	for n in _npcs:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_npcs.clear()
	for ch in get_children():
		if is_instance_valid(ch):
			ch.queue_free()
	active_hub_id = ""
	active_state_code = ""
	active_biome_id = ""


func get_active_count() -> int:
	var c := 0
	for n in _npcs:
		if n != null and is_instance_valid(n):
			c += 1
	return c


func notify_chaos_event(event_type: String, origin: Vector3, radius: float = CHAOS_ALERT_RADIUS) -> void:
	if not _active:
		return
	for n in _npcs:
		if n == null or not is_instance_valid(n):
			continue
		if n.global_position.distance_to(origin) <= radius and n.has_method("react_to_chaos"):
			n.call("react_to_chaos", event_type, origin)


func _build_roster(state_code: String, biome_id: String, cap: int) -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	var used_ids: Dictionary = {}

	# 1. State-specific local(s) first
	for st_local in NpcCatalogScript.get_state_locals(state_code):
		var sid := str(st_local.get("id", ""))
		if not sid.is_empty() and not used_ids.has(sid) and roster.size() < cap:
			roster.append(st_local)
			used_ids[sid] = true

	# 2. Biome local next
	var b_local := NpcCatalogScript.get_biome_local(biome_id)
	if not b_local.is_empty() and roster.size() < cap:
		var bid := str(b_local.get("id", ""))
		if not used_ids.has(bid):
			roster.append(b_local)
			used_ids[bid] = true

	# 3. Ensure balanced spread across IQ 1-3, IQ 4-7, IQ 8-12 professions
	var profs := NpcCatalogScript.get_profession_archetypes()
	var low_iq: Array[Dictionary] = []
	var mid_iq: Array[Dictionary] = []
	var high_iq: Array[Dictionary] = []
	for p in profs:
		var iq := int(p.get("iq_tier", 5))
		if iq <= 3:
			low_iq.append(p)
		elif iq <= 7:
			mid_iq.append(p)
		else:
			high_iq.append(p)

	low_iq.shuffle()
	mid_iq.shuffle()
	high_iq.shuffle()

	var buckets: Array = [low_iq, high_iq, mid_iq]
	var safety := 0
	while roster.size() < cap and safety < 30:
		safety += 1
		var added_any := false
		for bucket in buckets:
			if roster.size() >= cap:
				break
			var arr := bucket as Array[Dictionary]
			while not arr.is_empty():
				var cand: Dictionary = arr.pop_front()
				var cid := str(cand.get("id", ""))
				if not used_ids.has(cid):
					roster.append(cand)
					used_ids[cid] = true
					added_any = true
					break
		if not added_any:
			break

	return roster


func _is_spawn_spot_clear(x: float, y: float, z: float, clear_cyl: CylinderShape3D) -> bool:
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return true
	var space := get_world_3d().direct_space_state
	var ray_q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 18.0, z), Vector3(x, y - 4.0, z), 1)
	var hit := space.intersect_ray(ray_q)
	if not hit.is_empty():
		var hit_y := (hit.get("position") as Vector3).y
		if absf(hit_y - y) > 1.5:
			return false
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = clear_cyl
	shape_q.collision_mask = 1
	shape_q.transform = Transform3D(Basis.IDENTITY, Vector3(x, y + 1.05, z))
	return space.intersect_shape(shape_q, 1).is_empty()


func _pick_spawn_positions(count: int, anchor_y: float) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var ring_offsets: Array[float] = [2.5, 11.5, 20.5]
	var clear_cyl := CylinderShape3D.new()
	clear_cyl.radius = 0.85
	clear_cyl.height = 1.8
	for i in range(count):
		var base_angle := TAU * (float(i) + 0.5) / maxf(float(count), 1.0)
		var ring_base := MIN_DROP_PAD_RADIUS + ring_offsets[i % ring_offsets.size()]
		var placed := false
		for attempt in range(48):
			var spread_t := float(attempt) / 47.0
			var angle_span := lerpf(0.22, PI * 0.85, spread_t)
			var rad_min := lerpf(-2.5, -10.0, spread_t)
			var rad_max := lerpf(5.5, 14.0, spread_t)
			var angle := base_angle + randf_range(-angle_span, angle_span)
			var dist := clampf(ring_base + randf_range(rad_min, rad_max), MIN_DROP_PAD_RADIUS, MAX_SPAWN_RADIUS)
			var x := cos(angle) * dist
			var z := sin(angle) * dist
			# Enforce >= 14.0m from hub drop pad (0, 0) and generous clearance from Governor (~0, -4.2)
			if Vector2(x, z).length() < MIN_DROP_PAD_RADIUS:
				continue
			if Vector2(x, z + 4.2).length() < GOVERNOR_CLEAR_RADIUS:
				continue
			var y := StateMapBuilderScript.sample_terrain_height(x, z, active_hub_id) if not active_hub_id.is_empty() else anchor_y
			var cand := Vector3(x, y, z)
			var clear := true
			for existing in pts:
				if existing.distance_to(cand) < MIN_NPC_SPACING:
					clear = false
					break
			if not clear:
				continue
			if not _is_spawn_spot_clear(x, y, z, clear_cyl):
				continue
			pts.append(cand)
			placed = true
			break
		if not placed:
			var fdist := maxf(MIN_DROP_PAD_RADIUS + 4.0, ring_base)
			var fx := cos(base_angle) * fdist
			var fz := sin(base_angle) * fdist
			var fy := StateMapBuilderScript.sample_terrain_height(fx, fz, active_hub_id) if not active_hub_id.is_empty() else anchor_y
			var chosen := Vector3(fx, fy, fz)
			if not _is_spawn_spot_clear(fx, fy, fz, clear_cyl):
				var found_fallback := false
				var perim_r := MIN_DROP_PAD_RADIUS + 2.0
				var cur_r := fdist - 2.0
				while cur_r >= perim_r:
					var nx := cos(base_angle) * cur_r
					var nz := sin(base_angle) * cur_r
					var ny := StateMapBuilderScript.sample_terrain_height(nx, nz, active_hub_id) if not active_hub_id.is_empty() else anchor_y
					if _is_spawn_spot_clear(nx, ny, nz, clear_cyl):
						chosen = Vector3(nx, ny, nz)
						found_fallback = true
						break
					cur_r -= 2.0
				if not found_fallback:
					for ang_step in range(12):
						var a := base_angle + float(ang_step) * (TAU / 12.0)
						var px := cos(a) * perim_r
						var pz := sin(a) * perim_r
						if Vector2(px, pz + 4.2).length() < GOVERNOR_CLEAR_RADIUS:
							continue
						var py := StateMapBuilderScript.sample_terrain_height(px, pz, active_hub_id) if not active_hub_id.is_empty() else anchor_y
						if _is_spawn_spot_clear(px, py, pz, clear_cyl):
							chosen = Vector3(px, py, pz)
							found_fallback = true
							break
				if not found_fallback:
					var px := cos(base_angle) * perim_r
					var pz := sin(base_angle) * perim_r
					var py := StateMapBuilderScript.sample_terrain_height(px, pz, active_hub_id) if not active_hub_id.is_empty() else anchor_y
					chosen = Vector3(px, py, pz)
			pts.append(chosen)
	return pts


func _process(delta: float) -> void:
	if not _active:
		return
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer = SCAN_INTERVAL
	_bind_traffic_hijack_signals()
	_scan_for_nearby_combat()


func _bind_traffic_hijack_signals() -> void:
	if get_tree() == null:
		return
	for v in get_tree().get_nodes_in_group("traffic_vehicles"):
		if v == null or not is_instance_valid(v):
			continue
		var iid := v.get_instance_id()
		if _connected_vehicles.has(iid):
			continue
		if v.has_signal("hijacked"):
			_connected_vehicles[iid] = true
			v.connect("hijacked", func(veh: Node, _actor: Node) -> void:
				if veh is Node3D and is_instance_valid(veh):
					notify_chaos_event("vehicle_hijack", (veh as Node3D).global_position, CHAOS_ALERT_RADIUS)
			)


func _scan_for_nearby_combat() -> void:
	if get_tree() == null:
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		notify_chaos_event("combat", enemy.global_position, 24.0)


func _on_objective_event(event_type: String, _object_id: String, _tags: PackedStringArray, actor: Node) -> void:
	if not _active:
		return
	if event_type in ["enemy_killed", "explosion", "bounty_killed", "gunfire"]:
		var pos := Vector3.ZERO
		if actor is Node3D and is_instance_valid(actor):
			pos = (actor as Node3D).global_position
		elif get_tree() != null:
			var p := get_tree().get_first_node_in_group("player") as Node3D
			if p != null:
				pos = p.global_position
		notify_chaos_event(event_type, pos, CHAOS_ALERT_RADIUS)
