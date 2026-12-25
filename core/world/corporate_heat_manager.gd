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

const MAX_HEAT_LEVEL: int = 5
const COOLDOWN_DELAY: float = 14.0
const HEAT_DECAY_PER_SEC: float = 2.4
const LOS_CHECK_INTERVAL: float = 0.45
const BASE_EVADE_DURATION: float = 16.0
const INDOOR_EVADE_MULT: float = 1.45
const FAR_FROM_LKP_DIST: float = 35.0
const FAR_FROM_LKP_MULT: float = 1.35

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
		scaled = amount * _heat_gain_mult * locals_mult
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
	pursuit_state = "clear"
	evade_progress = 0.0
	_emit_heat(true)
	_emit_pursuit(true)
	if not reason.is_empty():
		_show_hud_toast("%s — COMPLIANCE HEAT CLEARED" % reason.to_upper(), 3.6)


func _on_sector_travel(map_id: String, _seed_val: int, _biome_id: String) -> void:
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

	var score := get_heat_score()
	var lvl := get_heat_level()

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
	pursuit_state = "clear"
	evade_progress = 0.0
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


func _deploy_reinforcements_for_tier(level: int) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var player := _get_player()
	if player == null:
		return

	var angle := randf() * TAU
	var dist := randf_range(14.0, 24.0)
	var drop_pos := player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	drop_pos.y = StateMapBuilder.sample_terrain_height(drop_pos.x, drop_pos.z, active_hub_id)

	var with_harvester := (level >= MAX_HEAT_LEVEL)
	OrbitalDropPodScript.spawn_drop(tree.current_scene, drop_pos, level, active_state_code, with_harvester)

	if level >= 4:
		_spawn_interceptor_cruiser(tree.current_scene, player.global_position, level)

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
