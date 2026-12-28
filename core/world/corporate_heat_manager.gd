class_name CorporateHeatManager
extends Node

## Tracks a 1-5 star Megacorp Compliance Alert (Corporate Heat) level per active state
## with an active pursuit & line-of-sight escape state machine:
##   - "clear"   : Heat 0, not pursued
##   - "spotted" : Hostile unit / cruiser has range + LOS to player; resets evade_progress
##                 and escalates reinforcements by star tier (1-5★)
##   - "evading" : Out of sight/range; fills evade_progress 0.0 -> 1.0 over ~12-18s
##                 (faster indoors or far from last_known_pos) and clears Heat with bonus payout

signal heat_changed(level: int, loot_bonus_pct: int, state_hub_id: String)
signal pursuit_state_changed(state: String, evade_progress: float, heat_level: int)

const OrbitalDropPodScript := preload("res://core/world/orbital_drop_pod.gd")
const TrafficVehicleScript := preload("res://core/vehicles/traffic_vehicle.gd")
const GLBModelLoaderScript := preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript := preload("res://core/visuals/stylized_material_lib.gd")

const PURSUIT_VTOL_GLB_PATH: String = "res://packs/base_campaign/assets/models/vehicles/veh_corp_pursuit_vtol.glb"

const MAX_HEAT_LEVEL: int = 5
const COOLDOWN_DELAY: float = 14.0
const HEAT_DECAY_PER_SEC: float = 2.4
const LOS_CHECK_INTERVAL: float = 0.45
const BASE_EVADE_DURATION: float = 16.0
const INDOOR_EVADE_MULT: float = 1.45
const FAR_FROM_LKP_DIST: float = 35.0
const FAR_FROM_LKP_MULT: float = 1.35
const CLEANUP_INTERVAL: float = 4.0
const FAR_CLEANUP_DIST: float = 120.0
const ROADBLOCK_MIN_LEVEL: int = 3
const ROADBLOCK_MAX_LIVE: int = 3
const ROADBLOCK_LOOKHEAD_DIST: float = 30.0
const ROADBLOCK_FIRST_DELAY: float = 12.0

var active_hub_id: String = "nyc_spire"
var active_state_code: String = "NY"

# Active pursuit state machine
var pursuit_state: String = "clear" # "clear" | "spotted" | "evading"
var evade_progress: float = 0.0
var last_known_pos: Vector3 = Vector3.ZERO

var _heat_by_state: Dictionary = {}
var _combat_calm_timer: float = 0.0
var _drop_pod_timer: float = 18.0
var _los_check_timer: float = 0.0
var _last_emitted_level: int = -1
var _last_emitted_state: String = ""
var _last_emitted_progress: float = -1.0
var _heat_gain_mult: float = 1.0
var _evade_speed_mult: float = 1.0
var _evasion_grace_timer: float = 0.0
var _cleanup_timer: float = CLEANUP_INTERVAL

# Police roadblock tracking (3-5★ alerts)
var _roadblock_timer: float = ROADBLOCK_FIRST_DELAY
var _prev_player_pos: Vector3 = Vector3.ZERO
var _has_prev_player_pos: bool = false
var _travel_dir: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("corporate_heat_manager")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		if sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.connect(_on_objective_event)
		if sb.has_signal("sector_travel_requested") and not sb.sector_travel_requested.is_connected(_on_sector_travel):
			sb.sector_travel_requested.connect(_on_sector_travel)
	_emit_heat(true)
	_emit_pursuit(true)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		if sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.disconnect(_on_objective_event)
		if sb.has_signal("sector_travel_requested") and sb.sector_travel_requested.is_connected(_on_sector_travel):
			sb.sector_travel_requested.disconnect(_on_sector_travel)


func set_active_state(hub_id: String, state_code: String = "") -> void:
	active_hub_id = hub_id
	if not state_code.is_empty():
		active_state_code = state_code.to_upper()
	var lvl := get_heat_level()
	if lvl <= 0:
		pursuit_state = "clear"
		evade_progress = 0.0
	elif pursuit_state == "clear":
		pursuit_state = "evading"
		evade_progress = 0.0
	_emit_heat(true)
	_emit_pursuit(true)


func set_crew_modifiers(heat_gain_mult: float = 1.0, evade_speed_mult: float = 1.0) -> void:
	_heat_gain_mult = clampf(heat_gain_mult, 0.35, 2.0)
	_evade_speed_mult = clampf(evade_speed_mult, 0.5, 2.5)


func get_heat_score(hub_id: String = "") -> float:
	var key := active_hub_id if hub_id.is_empty() else hub_id
	return float(_heat_by_state.get(key, 0.0))


func get_heat_level(hub_id: String = "") -> int:
	var score := get_heat_score(hub_id)
	if score >= 85.0:
		return 5
	if score >= 62.0:
		return 4
	if score >= 42.0:
		return 3
	if score >= 22.0:
		return 2
	if score >= 8.0:
		return 1
	return 0


func get_loot_rarity_bonus_pct() -> int:
	return get_heat_level() * 20


func set_heat_level_min(min_level: int, hub_id: String = "") -> void:
	var target_score := 0.0
	match clampi(min_level, 0, MAX_HEAT_LEVEL):
		1: target_score = 12.0
		2: target_score = 26.0
		3: target_score = 46.0
		4: target_score = 68.0
		5: target_score = 92.0
	var key := active_hub_id if hub_id.is_empty() else hub_id
	var cur := float(_heat_by_state.get(key, 0.0))
	if target_score > cur:
		add_heat((target_score - cur) / maxf(_heat_gain_mult, 0.1), key)


func add_heat(amount: float, hub_id: String = "") -> void:
	var key := active_hub_id if hub_id.is_empty() else hub_id
	var scaled := amount
	if amount > 0.0:
		var locals_mult := 1.0
		var fac_script := load("res://core/rpg/faction_reputation.gd") as Script
		if fac_script != null and fac_script.has_method("get_perk_mult"):
			locals_mult = float(fac_script.call("get_perk_mult", get_tree(), "locals"))
		var tower_mult := 1.0
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("get_radio_tower_heat_mult"):
			tower_mult = float(sm.call("get_radio_tower_heat_mult", key))
		scaled = amount * _heat_gain_mult * locals_mult * tower_mult
	var cur := clampf(float(_heat_by_state.get(key, 0.0)) + scaled, 0.0, 100.0)
	_heat_by_state[key] = cur
	_combat_calm_timer = COOLDOWN_DELAY

	if key == active_hub_id and get_heat_level(key) >= 1 and scaled > 0.0:
		pursuit_state = "spotted"
		evade_progress = 0.0
		_evasion_grace_timer = 1.5
		var player := _get_player()
		if player != null:
			last_known_pos = player.global_position
		_emit_pursuit(true)

	_emit_heat(false)


func clear_heat_instant(reason: String = "") -> void:
	_heat_by_state[active_hub_id] = 0.0
	_combat_calm_timer = 0.0
	_drop_pod_timer = 18.0
	_evasion_grace_timer = 0.0
	_roadblock_timer = ROADBLOCK_FIRST_DELAY
	_travel_dir = Vector3.ZERO
	_has_prev_player_pos = false
	pursuit_state = "clear"
	evade_progress = 0.0
	_cleanup_heat_units(false)
	_emit_heat(true)
	_emit_pursuit(true)
	if not reason.is_empty():
		_show_hud_toast("%s — COMPLIANCE HEAT CLEARED" % reason.to_upper(), 3.6)


func _on_sector_travel(map_id: String, _seed_val: int, _biome_id: String) -> void:
	_cleanup_heat_units(false)
	_roadblock_timer = ROADBLOCK_FIRST_DELAY
	_travel_dir = Vector3.ZERO
	_has_prev_player_pos = false
	active_hub_id = map_id
	_emit_heat(true)
	_emit_pursuit(true)


func _on_objective_event(event_type: String, _object_id: String, _tags: PackedStringArray, _actor: Node) -> void:
	match event_type:
		"enemy_killed":
			var suppressor_mult := 1.0
			if is_inside_tree() and get_tree() != null:
				var p := get_tree().get_first_node_in_group("player")
				if p != null and p.has_method("get_active_weapon_heat_mult"):
					suppressor_mult = float(p.call("get_active_weapon_heat_mult"))
			add_heat(9.0 * suppressor_mult)
		"terminal_hacked", "hack_complete":
			add_heat(16.0)
		"bounty_killed":
			add_heat(24.0)
		"convoy_intercepted", "convoy_destroyed":
			add_heat(28.0)


func _process(delta: float) -> void:
	if active_hub_id == "scrapyard_hub":
		return

	_cleanup_timer -= delta
	if _cleanup_timer <= 0.0:
		_cleanup_timer = CLEANUP_INTERVAL
		_cleanup_heat_units(true)

	var score := get_heat_score()
	var lvl := get_heat_level()

	# Police roadblocks deployed ahead of the travel vector during 3-5★ alerts
	if lvl >= ROADBLOCK_MIN_LEVEL:
		_track_player_travel_vector()
		_roadblock_timer -= delta
		if _roadblock_timer <= 0.0:
			_roadblock_timer = _get_roadblock_interval(lvl)
			_spawn_police_roadblock(lvl)
	else:
		_roadblock_timer = ROADBLOCK_FIRST_DELAY
		_travel_dir = Vector3.ZERO
		_has_prev_player_pos = false

	if _evasion_grace_timer > 0.0:
		_evasion_grace_timer = maxf(0.0, _evasion_grace_timer - delta)

	# Sub-star residual heat decays cleanly when clear
	if lvl == 0:
		if score > 0.0:
			_heat_by_state[active_hub_id] = maxf(0.0, score - HEAT_DECAY_PER_SEC * delta)
		if pursuit_state != "clear" or evade_progress != 0.0:
			pursuit_state = "clear"
			evade_progress = 0.0
			_emit_pursuit(true)
		_drop_pod_timer = 18.0
		_emit_heat(false)
		return

	# Active pursuit LOS check when heat_level >= 1
	_los_check_timer -= delta
	if _los_check_timer <= 0.0:
		_los_check_timer = LOS_CHECK_INTERVAL
		var spotted_now := _check_enemy_line_of_sight(lvl)
		if spotted_now:
			var player := _get_player()
			if player != null:
				last_known_pos = player.global_position
			if pursuit_state != "spotted" or evade_progress > 0.0:
				pursuit_state = "spotted"
				evade_progress = 0.0
				_emit_pursuit(true)
			_combat_calm_timer = COOLDOWN_DELAY
		elif _evasion_grace_timer <= 0.0:
			if pursuit_state != "evading":
				pursuit_state = "evading"
				_emit_pursuit(true)

	if pursuit_state == "evading":
		var rate := _compute_evade_rate()
		evade_progress = clampf(evade_progress + rate * delta, 0.0, 1.0)
		if evade_progress >= 1.0:
			_complete_evasion(lvl)
			return
		_emit_pursuit(false)
	elif pursuit_state == "spotted":
		# Escalate reinforcements by star tier while spotted
		_drop_pod_timer -= delta
		if _drop_pod_timer <= 0.0:
			_drop_pod_timer = _get_reinforcement_interval(lvl)
			_deploy_reinforcements_for_tier(lvl)
		_emit_pursuit(false)

	# Keep gentle calm timer decay while still in spotted/no-contact transition
	if _combat_calm_timer > 0.0:
		_combat_calm_timer = maxf(0.0, _combat_calm_timer - delta)


func _get_reinforcement_interval(level: int) -> float:
	match clampi(level, 1, MAX_HEAT_LEVEL):
		1: return 32.0
		2: return 26.0
		3: return 22.0
		4: return 17.5
		_: return 13.5


func _compute_evade_rate() -> float:
	var rate := (1.0 / BASE_EVADE_DURATION) * _evade_speed_mult
	var player := _get_player()
	if player != null:
		if last_known_pos != Vector3.ZERO and player.global_position.distance_to(last_known_pos) >= FAR_FROM_LKP_DIST:
			rate *= FAR_FROM_LKP_MULT
		if _is_player_indoors(player):
			rate *= INDOOR_EVADE_MULT
	return rate


func _is_player_indoors(player: Node3D) -> bool:
	if player == null or not player.is_inside_tree():
		return false
	var world := player.get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	var from := player.global_position + Vector3(0.0, 1.4, 0.0)
	var to := from + Vector3(0.0, 12.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()] if player is CollisionObject3D else []
	var hit := world.direct_space_state.intersect_ray(q)
	return not hit.is_empty()


func _check_enemy_line_of_sight(heat_lvl: int) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var player := _get_player()
	if player == null:
		return false
	var detect_range := 28.0 + float(heat_lvl) * 4.5
	var detect_range_sq := detect_range * detect_range
	var player_eye := player.global_position + Vector3(0.0, 1.35, 0.0)
	var world := player.get_world_3d()
	var space := world.direct_space_state if world != null else null

	var candidates: Array[Node] = []
	for grp in ["enemies", "evil_ai_harvesters", "traffic_vehicles"]:
		for n in tree.get_nodes_in_group(grp):
			candidates.append(n)

	for n in candidates:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var unit := n as Node3D
		if not unit.is_inside_tree() or not unit.visible:
			continue
		# Skip allies or hijacked/civilian vehicles
		if unit.is_in_group("subverted_allies") or unit.get("is_subverted") == true:
			continue
		if unit.get("faction") == "ALLY":
			continue
		if unit.is_in_group("traffic_vehicles"):
			if unit.has_method("is_hijacked") and bool(unit.call("is_hijacked")):
				continue
			var arch: Variant = unit.get("archetype")
			if arch != null and int(arch) == 0: # CIVILIAN
				continue

		var dist_sq := unit.global_position.distance_squared_to(player.global_position)
		if dist_sq > detect_range_sq:
			continue

		if space == null:
			return true

		var from := unit.global_position + Vector3(0.0, 1.5, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, player_eye)
		var excl: Array[RID] = []
		if player is CollisionObject3D:
			excl.append((player as CollisionObject3D).get_rid())
		if unit is CollisionObject3D:
			excl.append((unit as CollisionObject3D).get_rid())
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return true
		var collider: Variant = hit.get("collider")
		if collider == player:
			return true

	return false


func _complete_evasion(prev_level: int) -> void:
	var xp_bonus := 100 + prev_level * 75
	var credit_bonus := 150 + prev_level * 120
	_heat_by_state[active_hub_id] = 0.0
	_combat_calm_timer = 0.0
	_drop_pod_timer = 18.0
	_roadblock_timer = ROADBLOCK_FIRST_DELAY
	_travel_dir = Vector3.ZERO
	_has_prev_player_pos = false
	pursuit_state = "clear"
	evade_progress = 0.0
	_cleanup_heat_units(false)
	_emit_heat(true)
	_emit_pursuit(true)

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_xp"):
			sm.call("add_xp", xp_bonus)
		if sm.has_method("add_credits"):
			sm.call("add_credits", credit_bonus)

	var tree := get_tree()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null:
			if hud.has_method("show_evasion_toast"):
				hud.call("show_evasion_toast", xp_bonus, credit_bonus)
			elif hud.has_method("show_toast"):
				hud.call("show_toast", "COMPLIANCE EVADED — EVASION BONUS: +%d XP | +%d CR" % [xp_bonus, credit_bonus], 4.8)

	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit("[OVERRIDE] Compliance Evaded! Bonus: +%d XP, +%d CR." % [xp_bonus, credit_bonus])
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("pursuit_evaded", active_hub_id, PackedStringArray([str(prev_level), active_state_code]), self)


func _cleanup_heat_units(only_far: bool = false) -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not only_far:
		for grp in ["heat_reinforcements", "heat_interceptors", "heat_pursuit_vtols", "heat_roadblocks"]:
			for n in tree.get_nodes_in_group(grp):
				if is_instance_valid(n):
					n.queue_free()
		return
	var player := _get_player()
	if player == null:
		return
	var max_dist_sq := FAR_CLEANUP_DIST * FAR_CLEANUP_DIST
	for grp in ["heat_reinforcements", "heat_interceptors", "heat_roadblocks"]:
		for n in tree.get_nodes_in_group(grp):
			if not is_instance_valid(n) or not (n is Node3D) or not n.is_inside_tree():
				continue
			if (n as Node3D).global_position.distance_squared_to(player.global_position) > max_dist_sq:
				n.queue_free()


func _deploy_reinforcements_for_tier(level: int) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var player := _get_player()
	if player == null:
		return

	var high_q := CombatJuice.is_high_quality()
	var max_hostiles := OrbitalDropPodScript.MAX_LIVE_HOSTILES_HIGH if high_q else OrbitalDropPodScript.MAX_LIVE_HOSTILES_LOW
	var max_heat_units := OrbitalDropPodScript.MAX_HEAT_REINFORCEMENTS_HIGH if high_q else OrbitalDropPodScript.MAX_HEAT_REINFORCEMENTS_LOW
	var counts := OrbitalDropPodScript.count_live_hostiles(tree)
	var live_hostiles := int(counts["hostiles"])
	var live_heat := int(counts["heat_reinforcements"])
	var live_heat_harvesters := int(counts["heat_harvesters"])
	if live_hostiles >= max_hostiles or live_heat >= max_heat_units:
		_drop_pod_timer = 10.0
		return

	var angle := randf() * TAU
	var dist := randf_range(14.0, 24.0)
	var drop_pos := player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	drop_pos.y = StateMapBuilder.sample_terrain_height(drop_pos.x, drop_pos.z, active_hub_id)

	var with_harvester := (level >= MAX_HEAT_LEVEL and live_heat_harvesters < OrbitalDropPodScript.MAX_HEAT_HARVESTERS)
	OrbitalDropPodScript.spawn_drop(tree.current_scene, drop_pos, level, active_state_code, with_harvester)

	if level >= 4:
		_spawn_interceptor_cruiser(tree.current_scene, player.global_position, level)
		_spawn_pursuit_vtol_patrol(tree.current_scene, player.global_position, level)

	var msg := ""
	match level:
		1, 2:
			msg = "ALERT %d★: PATROL SQUAD INBOUND!" % level
		3:
			msg = "ALERT 3★: HEAVY ENFORCER DROP POD INBOUND!"
		4:
			msg = "ALERT 4★: INTERCEPTOR CRUISER & ELITE SQUAD!"
		_:
			msg = "HEAT 5★: HARVESTER VANGUARD WAVE INBOUND!"
	_show_hud_toast(msg, 3.8)


func _spawn_interceptor_cruiser(host: Node, player_pos: Vector3, heat_lvl: int) -> void:
	if host == null:
		return
	# Cap simultaneous pursuing interceptors to stay crisp on laptops
	var tree := get_tree()
	if tree != null:
		var count := 0
		for v in tree.get_nodes_in_group("heat_interceptors"):
			if is_instance_valid(v):
				count += 1
		if count >= 2:
			return
	var angle := randf() * TAU
	var spawn_pos := player_pos + Vector3(cos(angle) * 32.0, 0.0, sin(angle) * 32.0)
	spawn_pos.y = StateMapBuilder.sample_terrain_height(spawn_pos.x, spawn_pos.z, active_hub_id) + 0.6
	var cruiser := TrafficVehicleScript.new() as Node3D
	cruiser.name = "HeatSwatAPC_H%d" % heat_lvl if heat_lvl >= 4 else "HeatInterceptorCruiser_H%d" % heat_lvl
	cruiser.add_to_group("heat_interceptors")
	if heat_lvl >= 4 and cruiser.has_method("set_swat_apc"):
		cruiser.call("set_swat_apc", heat_lvl)
	else:
		if "archetype" in cruiser:
			cruiser.set("archetype", TrafficVehicleScript.Archetype.PATROL)
		if "max_hp" in cruiser:
			cruiser.set("max_hp", 280.0 + float(heat_lvl) * 50.0)
	host.add_child(cruiser)
	cruiser.global_position = spawn_pos


func _spawn_pursuit_vtol_patrol(host: Node, player_pos: Vector3, heat_lvl: int) -> void:
	if host == null:
		return
	var tree := get_tree()
	if tree != null:
		for v in tree.get_nodes_in_group("heat_pursuit_vtols"):
			if is_instance_valid(v):
				return
	var vtol := _PursuitVTOLPatrol.new()
	vtol.name = "CorpPursuitVTOL_H%d" % heat_lvl
	vtol.orbit_center = player_pos
	vtol.heat_level = heat_lvl
	host.add_child(vtol)
	vtol.global_position = player_pos + Vector3(24.0, 18.0, -18.0)


func _get_roadblock_interval(level: int) -> float:
	match clampi(level, ROADBLOCK_MIN_LEVEL, MAX_HEAT_LEVEL):
		3: return 21.0
		4: return 16.0
		_: return 11.5


func _track_player_travel_vector() -> void:
	var player := _get_player()
	if player == null:
		return
	var flat_step := Vector3(
		player.global_position.x - _prev_player_pos.x,
		0.0,
		player.global_position.z - _prev_player_pos.z)
	if _has_prev_player_pos and flat_step.length_squared() > 0.0004:
		var step_dir := flat_step.normalized()
		if _travel_dir.length_squared() < 0.000001:
			_travel_dir = step_dir
		else:
			_travel_dir = _travel_dir.lerp(step_dir, 0.3).normalized()
	_prev_player_pos = player.global_position
	_has_prev_player_pos = true


func _spawn_police_roadblock(heat_lvl: int) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var player := _get_player()
	if player == null:
		return
	var live := 0
	for n in tree.get_nodes_in_group("heat_roadblocks"):
		if is_instance_valid(n):
			live += 1
	if live >= ROADBLOCK_MAX_LIVE:
		_roadblock_timer = 8.0
		return

	var dir := _travel_dir
	if dir.length_squared() < 0.000001:
		dir = -player.global_transform.basis.z
		dir.y = 0.0
		if dir.length_squared() < 0.000001:
			dir = Vector3.FORWARD
		dir = dir.normalized()

	var spawn_pos := player.global_position + dir * ROADBLOCK_LOOKHEAD_DIST
	spawn_pos.y = StateMapBuilder.sample_terrain_height(spawn_pos.x, spawn_pos.z, active_hub_id)

	var barrier := _PoliceRoadblockBarricade.new()
	barrier.name = "CorpRoadblock_H%d" % heat_lvl
	barrier.heat_level = heat_lvl
	barrier._heat_mgr_ref = self
	tree.current_scene.add_child(barrier)
	barrier.global_position = spawn_pos
	barrier.rotation.y = atan2(dir.x, dir.z)

	var msg := ""
	match heat_lvl:
		3:
			msg = "ALERT 3★: POLICE ROADBLOCK AHEAD — BREAK THE LINE!"
		4:
			msg = "ALERT 4★: HEAVY ROADBLOCK AHEAD — SWITCH LANES!"
		_:
			msg = "HEAT 5★: MAX-SECURITY ROADBLOCK AHEAD — SHOOT THROUGH!"
	_show_hud_toast(msg, 3.2)


class _PoliceRoadblockBarricade extends Node3D:
	var heat_level: int = 3
	var _blink_timer: float = 0.0
	var _light_red: OmniLight3D = null
	var _light_blue: OmniLight3D = null
	var _heat_mgr_ref: CorporateHeatManager = null
	var _player_ref: Node3D = null

	func _ready() -> void:
		add_to_group("heat_roadblocks")
		_cache_refs()
		_build_visuals()

	func _cache_refs() -> void:
		var tree := get_tree()
		if tree == null:
			return
		if _heat_mgr_ref == null or not is_instance_valid(_heat_mgr_ref):
			_heat_mgr_ref = tree.get_first_node_in_group("corporate_heat_manager") as CorporateHeatManager
		if _player_ref == null or not is_instance_valid(_player_ref):
			_player_ref = tree.get_first_node_in_group("player") as Node3D

	func _build_visuals() -> void:
		var mat_frame := StandardMaterial3D.new()
		mat_frame.albedo_color = Color(0.10, 0.13, 0.24)
		mat_frame.metallic = 0.65
		mat_frame.roughness = 0.35
		var mat_red := StandardMaterial3D.new()
		mat_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_red.albedo_color = Color(0.95, 0.16, 0.14)
		var mat_white := StandardMaterial3D.new()
		mat_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_white.albedo_color = Color(0.92, 0.94, 0.96)

		# Physical blocker so the barricade actually obstructs travel
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(6.2, 1.5, 0.5)
		col.shape = shape
		col.position = Vector3(0.0, 0.75, 0.0)
		body.add_child(col)
		add_child(body)

		# Main barricade board with alternating hazard chevrons
		var board := MeshInstance3D.new()
		var board_mesh := BoxMesh.new()
		board_mesh.size = Vector3(6.0, 0.85, 0.16)
		board_mesh.material = mat_frame
		board.mesh = board_mesh
		board.position = Vector3(0.0, 1.02, 0.0)
		add_child(board)
		for i in range(6):
			var stripe := MeshInstance3D.new()
			var stripe_mesh := BoxMesh.new()
			stripe_mesh.size = Vector3(0.85, 0.62, 0.04)
			stripe_mesh.material = mat_red if i % 2 == 0 else mat_white
			stripe.mesh = stripe_mesh
			stripe.position = Vector3(-2.5 + float(i) * 1.0, 1.02, -0.11)
			add_child(stripe)

		# Ground spikes along the front edge
		for i in range(5):
			var spike := MeshInstance3D.new()
			var spike_mesh := CylinderMesh.new()
			spike_mesh.top_radius = 0.0
			spike_mesh.bottom_radius = 0.22
			spike_mesh.height = 0.75
			spike_mesh.material = mat_frame
			spike.mesh = spike_mesh
			spike.position = Vector3(-2.4 + float(i) * 1.2, 0.38, -0.55)
			add_child(spike)

		# End posts with flashing red/blue compliance lights
		for side in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var post_mesh := BoxMesh.new()
			post_mesh.size = Vector3(0.14, 1.7, 0.14)
			post_mesh.material = mat_frame
			post.mesh = post_mesh
			post.position = Vector3(side * 3.05, 0.85, 0.0)
			add_child(post)

		_light_red = OmniLight3D.new()
		_light_red.light_color = Color(1.0, 0.18, 0.16)
		_light_red.light_energy = 6.0
		_light_red.omni_range = 14.0
		_light_red.position = Vector3(-3.05, 1.85, 0.0)
		add_child(_light_red)
		_light_blue = OmniLight3D.new()
		_light_blue.light_color = Color(0.2, 0.55, 1.0)
		_light_blue.light_energy = 0.4
		_light_blue.omni_range = 14.0
		_light_blue.position = Vector3(3.05, 1.85, 0.0)
		add_child(_light_blue)

	func _process(delta: float) -> void:
		var tree := get_tree()
		if tree == null:
			return
		if _heat_mgr_ref == null or not is_instance_valid(_heat_mgr_ref) \
				or _player_ref == null or not is_instance_valid(_player_ref):
			_cache_refs()
		var hm := _heat_mgr_ref
		if hm != null and hm.has_method("get_heat_level") and int(hm.call("get_heat_level")) < ROADBLOCK_MIN_LEVEL:
			queue_free()
			return
		var player := _player_ref
		if player != null and is_instance_valid(player):
			if global_position.distance_squared_to(player.global_position) > FAR_CLEANUP_DIST * FAR_CLEANUP_DIST:
				queue_free()
				return
		if delta <= 0.0:
			return
		_blink_timer += delta
		var phase := int(fmod(_blink_timer * 5.0, 2.0))
		if _light_red != null:
			_light_red.light_energy = 6.0 if phase == 0 else 0.4
		if _light_blue != null:
			_light_blue.light_energy = 6.0 if phase == 1 else 0.4


class _PursuitVTOLPatrol extends Node3D:
	var orbit_center: Vector3 = Vector3.ZERO
	var heat_level: int = 4
	var _angle: float = 0.0
	var _spot: SpotLight3D = null
	var _beam: MeshInstance3D = null

	func _ready() -> void:
		add_to_group("heat_pursuit_vtols")
		var accent := Color(1.0, 0.22, 0.16) if heat_level >= 5 else Color(0.22, 0.88, 1.0)
		var used_glb := false
		if ResourceLoader.exists(PURSUIT_VTOL_GLB_PATH):
			var glb := GLBModelLoaderScript.load_glb(PURSUIT_VTOL_GLB_PATH)
			if glb != null:
				used_glb = true
				glb.name = "PursuitVTOLGLB"
				add_child(glb)
				GLBModelLoaderScript.auto_scale_and_ground_footprint(glb, 3.6, 8.5, true)
				AssetResolver.apply_cel_style(glb, accent)
				StylizedMaterialLibScript.apply_ink_outline_recursive(glb, 0.020)
		if not used_glb:
			var hull := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3.4, 1.3, 6.2)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.12, 0.15, 0.22)
			mat.metallic = 0.78
			mat.roughness = 0.30
			bm.material = mat
			hull.mesh = bm
			add_child(hull)
			var rotor_l := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 1.6
			rm.bottom_radius = 1.6
			rm.height = 0.14
			rm.material = mat
			rotor_l.mesh = rm
			rotor_l.position = Vector3(-2.8, 0.35, 0.0)
			add_child(rotor_l)
			var rotor_r := rotor_l.duplicate() as MeshInstance3D
			rotor_r.position = Vector3(2.8, 0.35, 0.0)
			add_child(rotor_r)

		_spot = SpotLight3D.new()
		_spot.light_color = accent.lerp(Color.WHITE, 0.55)
		_spot.light_energy = 8.0
		_spot.spot_range = 42.0
		_spot.spot_angle = 26.0
		_spot.position = Vector3(0.0, -0.7, -1.2)
		_spot.rotation_degrees = Vector3(-72.0, 0.0, 0.0)
		add_child(_spot)

		_beam = MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.35
		cone.bottom_radius = 4.6
		cone.height = 18.0
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bmat.albedo_color = Color(accent.r, accent.g, accent.b, 0.16)
		cone.material = bmat
		_beam.mesh = cone
		_beam.position = Vector3(0.0, -9.2, -2.5)
		_beam.rotation_degrees = Vector3(12.0, 0.0, 0.0)
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_beam)

	func _process(delta: float) -> void:
		var tree := get_tree()
		if tree == null:
			return
		var hm := tree.get_first_node_in_group("corporate_heat_manager")
		if hm != null and hm.has_method("get_heat_level") and int(hm.call("get_heat_level")) < 4:
			queue_free()
			return
		var player := tree.get_first_node_in_group("player") as Node3D
		if player != null and is_instance_valid(player):
			orbit_center = orbit_center.lerp(player.global_position, clampf(delta * 1.4, 0.0, 1.0))
		_angle += delta * 0.42
		var target_pos := orbit_center + Vector3(cos(_angle) * 26.0, 18.5 + sin(_angle * 2.0) * 1.2, sin(_angle) * 26.0)
		global_position = global_position.lerp(target_pos, clampf(delta * 2.5, 0.0, 1.0))
		look_at(orbit_center, Vector3.UP)


func _get_player() -> Node3D:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var p := tree.get_first_node_in_group("player") as Node3D
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	return p


func _show_hud_toast(msg: String, duration: float = 3.5) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg, duration)


func _emit_heat(force: bool) -> void:
	var lvl := get_heat_level()
	var bonus := get_loot_rarity_bonus_pct()
	if not force and lvl == _last_emitted_level:
		return
	_last_emitted_level = lvl
	heat_changed.emit(lvl, bonus, active_hub_id)
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("update_heat"):
			hud.call("update_heat", lvl, bonus)


func _emit_pursuit(force: bool) -> void:
	var lvl := get_heat_level()
	var snapped_prog := snappedf(evade_progress, 0.01)
	if not force and pursuit_state == _last_emitted_state and is_equal_approx(snapped_prog, _last_emitted_progress):
		return
	_last_emitted_state = pursuit_state
	_last_emitted_progress = snapped_prog
	pursuit_state_changed.emit(pursuit_state, evade_progress, lvl)
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("update_pursuit"):
			hud.call("update_pursuit", pursuit_state, evade_progress, lvl)
