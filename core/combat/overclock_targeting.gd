class_name OverclockTargeting
extends Node

## Tactical Overclock Slow-Mo Target-Lock System.
## - Regenerating Overclock Energy pool (0..100, +12/sec outside slow-mo/execute)
## - Press Q (overclock_lock) or LB+RB on gamepad while on foot with an enemy in view (~45m)
## - Smoothly drops Engine.time_scale to 0.15; STRICTLY restored to 1.0 on execute,
##   cancel, pause, death, overlay open, vehicle mount, or scene exit.
## - Cycle locked enemies with A/D, Arrow Left/Right, Mouse Wheel, or D-Pad Left/Right.
## - Queue up to 4 targeted weakspot shots across 4 zones (Optic, Power Core, Weapon Arm, Thruster/Legs).
## - Execute fires a rapid cinematic burst of tracer shots with floating status popups.

signal energy_changed(current: float, max_val: float)
signal lock_state_changed(active: bool)
signal target_changed(target: Node3D, index: int, total: int)
signal queue_changed(queued_shots: Array)
signal zone_hit_popup(world_pos: Vector3, text: String, color: Color)

const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const MAX_ENERGY: float = 100.0
const ENERGY_REGEN_PER_SEC: float = 12.0
const SLOWMO_TIME_SCALE: float = 0.15
const LOCK_RANGE: float = 45.0
const MAX_QUEUED_SHOTS: int = 4
const BURST_INTERVAL_REAL_SEC: float = 0.11
const DEBUFF_DURATION_SEC: float = 6.0

const ZONE_ORDER: Array[String] = ["optic", "core", "arm", "legs"]

const ZONE_DEFS: Dictionary = {
	"optic": {
		"id": "optic",
		"label": "OPTIC / HEAD",
		"short": "OPTIC",
		"tag": "2.2x CRIT",
		"energy_cost": 35.0,
		"base_hit": 0.62,
		"dmg_mult": 2.2,
		"shield_shred_mult": 1.0,
		"height_frac": 0.86,
		"side_offset": 0.0,
		"accent": Color(1.0, 0.78, 0.18),
	},
	"core": {
		"id": "core",
		"label": "POWER CORE",
		"short": "CORE",
		"tag": "+SHD SHRED",
		"energy_cost": 25.0,
		"base_hit": 0.90,
		"dmg_mult": 1.15,
		"shield_shred_mult": 1.75,
		"height_frac": 0.56,
		"side_offset": 0.0,
		"accent": Color(0.20, 0.94, 1.0),
	},
	"arm": {
		"id": "arm",
		"label": "WEAPON ARM",
		"short": "ARM",
		"tag": "DISARM -40%",
		"energy_cost": 28.0,
		"base_hit": 0.75,
		"dmg_mult": 1.0,
		"shield_shred_mult": 1.0,
		"height_frac": 0.58,
		"side_offset": 0.85,
		"accent": Color(1.0, 0.44, 0.18),
	},
	"legs": {
		"id": "legs",
		"label": "THRUSTER / LEGS",
		"short": "LEGS",
		"tag": "CRIPPLE -50%",
		"energy_cost": 26.0,
		"base_hit": 0.78,
		"dmg_mult": 1.0,
		"shield_shred_mult": 1.0,
		"height_frac": 0.24,
		"side_offset": -0.35,
		"accent": Color(0.66, 0.48, 1.0),
	},
}

var energy: float = MAX_ENERGY
var is_active: bool = false
var is_executing: bool = false

var _player: Node3D = null
var _camera: Camera3D = null
var _targets: Array[Node3D] = []
var _target_index: int = 0
var _queued_shots: Array[Dictionary] = []
var _last_real_usec: int = 0
var _time_scale_target: float = 1.0
var _rng := RandomNumberGenerator.new()
var _lb_held: bool = false
var _rb_held: bool = false
var _chord_latched: bool = false
var _burst_timer_real: float = 0.0
var _pending_burst: Array[Dictionary] = []
var _owns_time_scale: bool = false


func _ready() -> void:
	add_to_group("overclock_targeting")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_last_real_usec = Time.get_ticks_usec()
	_force_restore_time_scale()


func _exit_tree() -> void:
	force_cancel_and_restore()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		_force_restore_time_scale()


func bind_player(player_node: Node3D, cam_node: Camera3D) -> void:
	_player = player_node
	_camera = cam_node
	if _player != null:
		var hc := _player.get("health_component") as Node
		if hc != null and hc.has_signal("died"):
			if not hc.is_connected("died", _on_player_died):
				hc.connect("died", _on_player_died)


func _on_player_died() -> void:
	force_cancel_and_restore()


func get_energy() -> float:
	return energy


func get_reserved_energy() -> float:
	var total := 0.0
	for shot in _queued_shots:
		total += float(shot.get("energy_cost", 0.0))
	return total


func get_available_energy() -> float:
	return maxf(0.0, energy - get_reserved_energy())


func get_locked_target() -> Node3D:
	if not is_active or _targets.is_empty():
		return null
	if _target_index < 0 or _target_index >= _targets.size():
		return null
	var t := _targets[_target_index]
	return t if is_instance_valid(t) else null


func get_target_count() -> int:
	return _targets.size()


func get_target_index() -> int:
	return _target_index


func get_queued_shots() -> Array[Dictionary]:
	return _queued_shots.duplicate(true)


func get_zone_queue_count(zone_id: String, target: Node3D = null) -> int:
	var t := target if target != null else get_locked_target()
	var count := 0
	for shot in _queued_shots:
		if str(shot.get("zone_id", "")) == zone_id and (t == null or shot.get("target") == t):
			count += 1
	return count


func get_zone_world_position(target: Node3D, zone_id: String) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	var def: Dictionary = ZONE_DEFS.get(zone_id, ZONE_DEFS["core"])
	var h := float(target.get("body_height")) if target.get("body_height") != null else 1.7
	var r := float(target.get("body_radius")) if target.get("body_radius") != null else 0.45
	var right_vec := Vector3.RIGHT
	if _camera != null and is_instance_valid(_camera):
		right_vec = _camera.global_transform.basis.x
		right_vec.y = 0.0
		right_vec = right_vec.normalized() if right_vec.length_squared() > 0.001 else Vector3.RIGHT
	var side := float(def.get("side_offset", 0.0)) * r
	return target.global_position + Vector3(0.0, h * float(def.get("height_frac", 0.56)), 0.0) + right_vec * side


func calculate_zone_hit_chance(target: Node3D, zone_id: String) -> float:
	if target == null or not is_instance_valid(target) or _player == null or not is_instance_valid(_player):
		return 0.0
	var def: Dictionary = ZONE_DEFS.get(zone_id, ZONE_DEFS["core"])
	var base := float(def.get("base_hit", 0.75))
	var dist := _player.global_position.distance_to(target.global_position)
	var dist_penalty := clampf(dist / LOCK_RANGE, 0.0, 1.0) * 0.24

	var weapon: ProceduralWeaponData = null
	if _player.has_method("get_active_weapon"):
		weapon = _player.call("get_active_weapon") as ProceduralWeaponData

	var accuracy_bonus := 0.0
	var optic_bonus := 0.0
	if weapon != null:
		# Tighter spread & longer effective range improve lock-on precision.
		accuracy_bonus += clampf((1.0 - weapon.spread_mult) * 0.14, -0.08, 0.12)
		if weapon.effective_range > 32.0:
			accuracy_bonus += clampf((weapon.effective_range - 32.0) / 140.0, 0.0, 0.08)
		accuracy_bonus += clampf(weapon.crit_chance * 0.12, 0.0, 0.06)

		var optic_id := str(weapon.installed_mods.get("optic", ""))
		match optic_id:
			"reflex_holo":
				optic_bonus = 0.08
			"threat_scanner":
				optic_bonus = 0.12
			"rail_sniper_optic":
				optic_bonus = 0.16
				dist_penalty *= 0.45

	return clampf(base - dist_penalty + accuracy_bonus + optic_bonus, 0.25, 0.99)


func get_zone_snapshot(target: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for zid in ZONE_ORDER:
		var def: Dictionary = ZONE_DEFS[zid]
		var cost := float(def["energy_cost"])
		var hit_pct := int(round(calculate_zone_hit_chance(target, zid) * 100.0))
		out.append({
			"id": zid,
			"label": str(def["label"]),
			"short": str(def["short"]),
			"tag": str(def["tag"]),
			"energy_cost": cost,
			"hit_pct": hit_pct,
			"world_pos": get_zone_world_position(target, zid),
			"accent": def["accent"] as Color,
			"queued_count": get_zone_queue_count(zid, target),
			"can_afford": get_available_energy() >= cost and _queued_shots.size() < MAX_QUEUED_SHOTS,
		})
	return out


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_real_usec) / 1000000.0, 0.0, 0.1)
	_last_real_usec = now_usec

	# Guard: never keep slow-mo when paused, dead, in vehicle, or behind an overlay.
	if get_tree() == null or get_tree().paused:
		if is_active or is_executing or _owns_time_scale:
			force_cancel_and_restore()
		return

	if _is_blocked_state():
		if is_active:
			cancel_lock()
		elif _owns_time_scale and not is_executing:
			_force_restore_time_scale()

	# Smoothly transition Engine.time_scale in real-time.
	if _owns_time_scale or is_active:
		var cur_ts := Engine.time_scale
		if not is_equal_approx(cur_ts, _time_scale_target):
			var next_ts := move_toward(cur_ts, _time_scale_target, real_dt * 6.5)
			Engine.time_scale = clampf(next_ts, SLOWMO_TIME_SCALE, 1.0)
			if is_equal_approx(Engine.time_scale, 1.0) and _time_scale_target >= 1.0:
				_owns_time_scale = false

	# Regenerate energy outside slow-mo & burst execution.
	if not is_active and not is_executing:
		if energy < MAX_ENERGY:
			energy = minf(MAX_ENERGY, energy + ENERGY_REGEN_PER_SEC * real_dt)
			energy_changed.emit(energy, MAX_ENERGY)

	# Keep active target list valid during lock-on.
	if is_active:
		_prune_dead_targets()
		if _targets.is_empty():
			cancel_lock()

	# Drive rapid cinematic burst in real-time.
	if is_executing:
		_burst_timer_real -= real_dt
		if _burst_timer_real <= 0.0:
			if _pending_burst.is_empty():
				is_executing = false
				_time_scale_target = 1.0
				_force_restore_time_scale()
			else:
				var shot: Dictionary = _pending_burst.pop_front()
				_fire_queued_shot(shot)
				_burst_timer_real = BURST_INTERVAL_REAL_SEC


func _unhandled_input(event: InputEvent) -> void:
	# Track LB + RB chord cleanly for gamepad activation.
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_lb_held = jb.pressed
		elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_rb_held = jb.pressed
		if _lb_held and _rb_held and not _chord_latched:
			_chord_latched = true
			if not is_active and not is_executing:
				if try_enter_lock():
					_consume_input()
			elif is_active:
				cancel_lock()
				_consume_input()
			return
		elif not (_lb_held and _rb_held):
			_chord_latched = false

	if is_active:
		_handle_active_input(event)
		return

	if is_executing:
		return

	if event.is_action_pressed("overclock_lock"):
		if try_enter_lock():
			_consume_input()


func _handle_active_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
			if code == KEY_ESCAPE or code == KEY_Q:
				cancel_lock()
				_consume_input()
			elif code == KEY_E or code == KEY_SPACE or code == KEY_ENTER or code == KEY_KP_ENTER:
				execute_queue()
				_consume_input()
			elif code == KEY_A or code == KEY_LEFT:
				cycle_target(-1)
				_consume_input()
			elif code == KEY_D or code == KEY_RIGHT:
				cycle_target(1)
				_consume_input()
			elif code == KEY_1:
				queue_zone("optic")
				_consume_input()
			elif code == KEY_2:
				queue_zone("core")
				_consume_input()
			elif code == KEY_3:
				queue_zone("arm")
				_consume_input()
			elif code == KEY_4:
				queue_zone("legs")
				_consume_input()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_lock()
				_consume_input()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				cycle_target(-1)
				_consume_input()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cycle_target(1)
				_consume_input()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				cancel_lock()
				_consume_input()
			elif jb.button_index == JOY_BUTTON_A:
				execute_queue()
				_consume_input()
			elif jb.button_index == JOY_BUTTON_DPAD_LEFT:
				cycle_target(-1)
				_consume_input()
			elif jb.button_index == JOY_BUTTON_DPAD_RIGHT:
				cycle_target(1)
				_consume_input()


func _consume_input() -> void:
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


func _is_blocked_state() -> bool:
	if get_tree() == null:
		return true
	if get_tree().paused:
		return true
	if _player == null or not is_instance_valid(_player):
		return true
	var hc := _player.get("health_component") as Node
	if hc != null:
		var cur_hp: Variant = hc.get("current_health")
		if cur_hp != null and float(cur_hp) <= 0.0:
			return true
	# Block while mounted in a vehicle
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v != null and is_instance_valid(v) and v.get("_rider") == _player:
			return true
	# Block when any overlay / menu / cutscene is open
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("is_overlay_open") and bool(scene.call("is_overlay_open")):
		return true
	return false


func try_enter_lock() -> bool:
	if is_active or is_executing or _is_blocked_state():
		return false
	if energy < 25.0:
		_show_toast("OVERCLOCK LOW — NEED 25 EN", 1.8)
		return false
	_targets = _collect_visible_enemies()
	if _targets.is_empty():
		_show_toast("NO HOSTILE TARGETS IN RANGE (45m)", 1.6)
		return false
	_target_index = 0
	_queued_shots.clear()
	is_active = true
	_owns_time_scale = true
	_time_scale_target = SLOWMO_TIME_SCALE
	_last_real_usec = Time.get_ticks_usec()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	lock_state_changed.emit(true)
	target_changed.emit(_targets[0], 0, _targets.size())
	queue_changed.emit(_queued_shots)
	energy_changed.emit(energy, MAX_ENERGY)
	return true


func cycle_target(direction: int) -> void:
	if not is_active or _targets.is_empty():
		return
	_prune_dead_targets()
	if _targets.is_empty():
		cancel_lock()
		return
	_target_index = (_target_index + direction) % _targets.size()
	if _target_index < 0:
		_target_index += _targets.size()
	target_changed.emit(_targets[_target_index], _target_index, _targets.size())


func queue_zone(zone_id: String) -> bool:
	if not is_active or not ZONE_DEFS.has(zone_id):
		return false
	if _queued_shots.size() >= MAX_QUEUED_SHOTS:
		_show_toast("QUEUE FULL (4/4) — PRESS E TO EXECUTE", 1.2)
		return false
	var target := get_locked_target()
	if target == null:
		return false
	var def: Dictionary = ZONE_DEFS[zone_id]
	var cost := float(def["energy_cost"])
	if get_available_energy() < cost:
		_show_toast("NOT ENOUGH OVERCLOCK ENERGY", 1.2)
		return false
	var hit_chance := calculate_zone_hit_chance(target, zone_id)
	_queued_shots.append({
		"target": target,
		"zone_id": zone_id,
		"label": str(def["label"]),
		"energy_cost": cost,
		"hit_chance": hit_chance,
	})
	queue_changed.emit(_queued_shots)
	energy_changed.emit(energy, MAX_ENERGY)
	return true


func undo_last_shot() -> void:
	if not is_active or _queued_shots.is_empty():
		return
	_queued_shots.pop_back()
	queue_changed.emit(_queued_shots)
	energy_changed.emit(energy, MAX_ENERGY)


func execute_queue() -> void:
	if not is_active:
		return
	if _queued_shots.is_empty():
		cancel_lock()
		return
	var spend := get_reserved_energy()
	energy = clampf(energy - spend, 0.0, MAX_ENERGY)
	_pending_burst = _queued_shots.duplicate(true)
	_queued_shots.clear()
	is_active = false
	is_executing = true
	_burst_timer_real = 0.0
	_time_scale_target = 1.0
	_force_restore_time_scale()
	if not GamepadInputManagerScript.is_gamepad_active() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_changed.emit(_queued_shots)
	energy_changed.emit(energy, MAX_ENERGY)
	lock_state_changed.emit(false)


func cancel_lock() -> void:
	if not is_active and not _owns_time_scale:
		return
	is_active = false
	_queued_shots.clear()
	_targets.clear()
	_time_scale_target = 1.0
	_force_restore_time_scale()
	if not _is_blocked_state() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_changed.emit(_queued_shots)
	energy_changed.emit(energy, MAX_ENERGY)
	lock_state_changed.emit(false)


func force_cancel_and_restore() -> void:
	var was_active := is_active
	is_active = false
	is_executing = false
	_queued_shots.clear()
	_pending_burst.clear()
	_targets.clear()
	_time_scale_target = 1.0
	_force_restore_time_scale()
	if was_active:
		queue_changed.emit(_queued_shots)
		lock_state_changed.emit(false)


func _force_restore_time_scale() -> void:
	_owns_time_scale = false
	_time_scale_target = 1.0
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0
	CombatVFX.restore_time_scale()


func _fire_queued_shot(shot: Dictionary) -> void:
	var target := shot.get("target") as Node3D
	if target == null or not is_instance_valid(target):
		return
	if target.get("_dead") != null and bool(target.get("_dead")):
		return

	var zone_id := str(shot.get("zone_id", "core"))
	var def: Dictionary = ZONE_DEFS.get(zone_id, ZONE_DEFS["core"])
	var hit_chance := float(shot.get("hit_chance", 0.75))
	var hit_pos := get_zone_world_position(target, zone_id)

	var weapon: ProceduralWeaponData = null
	if _player != null and _player.has_method("get_active_weapon"):
		weapon = _player.call("get_active_weapon") as ProceduralWeaponData
	var elem_idx := int(weapon.element) if weapon != null else DamageTypes.Element.SHOCK
	var elem_name := CombatVFX.element_name_from_index(elem_idx)

	var muzzle_pos := _player.global_position + Vector3(0.0, 1.4, 0.0) if _player != null else hit_pos
	if _player != null and _player.has_method("_get_muzzle_world_position"):
		muzzle_pos = _player.call("_get_muzzle_world_position") as Vector3
	if get_tree() != null and get_tree().current_scene != null:
		CombatVFX.spawn_bullet_tracer(get_tree().current_scene, muzzle_pos, hit_pos, elem_name, 0.14, 0.045)
		CombatVFX.spawn_muzzle_flash(get_tree().current_scene, muzzle_pos, (hit_pos - muzzle_pos).normalized(), elem_name, 1.25, 0.07, true)

	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_weapon_fire"):
		am.call("play_weapon_fire", elem_idx)

	if _rng.randf() > hit_chance:
		_spawn_world_popup(hit_pos, "MISS", Color(0.75, 0.80, 0.88))
		return

	var base_dmg := weapon.damage if weapon != null else 28.0
	var dmg_mult := float(def.get("dmg_mult", 1.0))
	if _player != null and _player.has_method("_get_skill_bonus"):
		dmg_mult *= float(_player.call("_get_skill_bonus", "damage_mult", 1.0))
	var final_dmg := base_dmg * dmg_mult
	var is_crit := (zone_id == "optic")

	# Bonus shield shred for Power Core shots.
	var hc := target.get("health") as Node
	if zone_id == "core" and hc != null and hc.get("current_shield") != null:
		var cur_shd := float(hc.get("current_shield"))
		if cur_shd > 0.0:
			final_dmg *= float(def.get("shield_shred_mult", 1.75))
			_spawn_world_popup(hit_pos + Vector3(0.0, 0.45, 0.0), "SHIELD SHRED!", Color(0.20, 0.94, 1.0))

	if target.has_method("receive_hit"):
		target.call("receive_hit", final_dmg, elem_idx, is_crit, hit_pos)

	if is_crit:
		_spawn_world_popup(hit_pos + Vector3(0.0, 0.55, 0.0), "CRIT!", Color(1.0, 0.82, 0.16))
	elif zone_id == "arm":
		if target.has_method("apply_disarmed"):
			target.call("apply_disarmed", DEBUFF_DURATION_SEC)
		else:
			target.set_meta("disarmed_until", Time.get_ticks_msec() * 0.001 + DEBUFF_DURATION_SEC)
		_spawn_world_popup(hit_pos + Vector3(0.0, 0.5, 0.0), "DISARMED!", Color(1.0, 0.48, 0.18))
	elif zone_id == "legs":
		if target.has_method("apply_crippled"):
			target.call("apply_crippled", DEBUFF_DURATION_SEC)
		else:
			target.set_meta("crippled_until", Time.get_ticks_msec() * 0.001 + DEBUFF_DURATION_SEC)
		_spawn_world_popup(hit_pos + Vector3(0.0, 0.5, 0.0), "CRIPPLED!", Color(0.72, 0.52, 1.0))

	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null:
			if hud.has_method("show_hitmarker"):
				hud.call("show_hitmarker", is_crit, elem_name, false, false)
			if hud.has_method("show_target_gauge") and is_instance_valid(target):
				hud.call("show_target_gauge", target)


func _spawn_world_popup(world_pos: Vector3, text: String, color: Color) -> void:
	zone_hit_popup.emit(world_pos, text, color)
	if get_tree() == null or get_tree().current_scene == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 46
	lbl.pixel_size = 0.009
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.modulate = color
	get_tree().current_scene.add_child(lbl)
	lbl.global_position = world_pos
	var tw := lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", world_pos.y + 1.6, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.95).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)


func _collect_visible_enemies() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if get_tree() == null or _player == null or not is_instance_valid(_player):
		return found
	var cam := _camera if (_camera != null and is_instance_valid(_camera)) else get_viewport().get_camera_3d()
	if cam == null:
		return found
	var origin := cam.global_position
	var cam_fwd := -cam.global_transform.basis.z
	var space: PhysicsDirectSpaceState3D = null
	if _player.is_inside_tree() and _player.get_world_3d() != null:
		space = _player.get_world_3d().direct_space_state

	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if enemy == _player or str(enemy.get("faction")) == "ALLY":
			continue
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		var target_pt := enemy.global_position + Vector3(0.0, 1.0, 0.0)
		var dist := origin.distance_to(target_pt)
		if dist > LOCK_RANGE:
			continue
		if cam.is_position_behind(target_pt):
			continue
		var dir := (target_pt - origin).normalized()
		if cam_fwd.dot(dir) < 0.25:
			continue
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(origin, target_pt)
			q.exclude = [_player.get_rid()] if _player is CollisionObject3D else []
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var col := hit.get("collider") as Node
				var is_self_enemy := false
				var walker := col
				while walker != null:
					if walker == enemy:
						is_self_enemy = true
						break
					walker = walker.get_parent()
				if not is_self_enemy:
					continue
		found.append(enemy)

	found.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _player.global_position.distance_squared_to(a.global_position) < _player.global_position.distance_squared_to(b.global_position)
	)
	return found


func _prune_dead_targets() -> void:
	var kept: Array[Node3D] = []
	for t in _targets:
		if is_instance_valid(t) and (t.get("_dead") == null or not bool(t.get("_dead"))):
			kept.append(t)
	_targets = kept
	if _targets.is_empty():
		_target_index = 0
	elif _target_index >= _targets.size():
		_target_index = 0


func _show_toast(message: String, duration: float = 2.0) -> void:
	if get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", message, duration)
