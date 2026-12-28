class_name ProceduralLocomotion
extends RefCounted

## Unified skeletal AnimationPlayer + procedural locomotion driver for both rigged and rigid GLBs.
## Auto-discovers AnimationPlayer nodes inside loaded GLB roots with case-insensitive state matching,
## smooth 0.15s crossfades, and speed-matched playback. Falls back to expressive procedural stride,
## sway, twist, sprint lean, cornering bank, idle breathing, squash-stretch, recoil/flinch, and hover
## flight physics when no AnimationPlayer is present (and retains subtle bank/recoil/flinch on rigs).

const DEFAULT_CROSSFADE: float = 0.15
const STATE_FALLBACKS: Dictionary = {
	"idle": ["idle", "stand", "breathe", "breathing"],
	"walk": ["walk", "walking", "move", "run", "idle"],
	"run": ["run", "running", "jog", "sprint", "walk", "idle"],
	"sprint": ["sprint", "sprinting", "run", "running", "walk", "idle"],
	"jump": ["jump", "jump_start", "leap", "air", "fall", "idle"],
	"fall": ["fall", "falling", "air", "jump", "idle"],
	"slide": ["slide", "sliding", "crouch_walk", "crouch", "run", "idle"],
	"wall_run": ["wall_run", "wallrun", "sprint", "run", "jump", "idle"],
	"shoot": ["shoot", "fire", "firing", "attack", "shot"],
	"fire": ["fire", "shoot", "firing", "attack", "shot"],
	"hit": ["hit", "hurt", "damage", "stagger", "flinch", "react"],
	"panic": ["panic", "flee", "sprint", "run", "walk", "idle"],
	"death": ["death", "die", "dead", "defeat", "ko"],
	"die": ["die", "death", "dead", "defeat", "ko"],
}
const ACTION_LOCK_TIMES: Dictionary = {
	"shoot": 0.24,
	"fire": 0.24,
	"hit": 0.28,
}
const LOD_CULL_DISTANCE: float = 70.0
const LOD_THROTTLED_INTERVAL: float = 0.25
const CANONICAL_CLIP_KEYS: Array[String] = [
	"idle", "walk", "run", "sprint", "jump", "fall",
	"slide", "wall_run", "shoot", "fire", "hit", "panic", "death", "die",
]

var base_position: Vector3 = Vector3.ZERO
var base_rotation: Vector3 = Vector3.ZERO
var base_scale: Vector3 = Vector3.ONE

var is_hover_unit: bool = false
var stride_freq: float = 9.2
var stride_bob_amp: float = 0.055
var stride_sway_amp: float = 0.024
var stride_roll_amp: float = 0.068
var stride_twist_amp: float = 0.058
var forward_lean_max: float = 0.26
var bank_strength: float = 0.14
var breath_amp: float = 0.018
var idle_sway_amp: float = 0.016
var hover_bob_amp: float = 0.15
var hover_sway_amp: float = 0.08
var hover_freq: float = 2.6
var recoil_strength: float = 0.12
var flinch_strength: float = 0.24
var pitch_sign: float = -1.0  # -1 leans forward toward -Z (Godot standard forward)
var crossfade_duration: float = DEFAULT_CROSSFADE

var phase: float = 0.0
var idle_time: float = 0.0
var recoil_impulse: float = 0.0
var flinch_impulse: float = 0.0
var flinch_side: float = 1.0
var squash_stretch: float = 0.0
var squash_vel: float = 0.0
var hop_offset: float = 0.0
var hop_vel: float = 0.0

var _anim_player: AnimationPlayer = null
var _clip_map: Dictionary = {}
var _active_clip: String = ""
var _active_state: String = ""
var _action_lock_timer: float = 0.0
var _is_dead: bool = false

var lod_enabled: bool = true
var _lod_camera: Camera3D = null
var _lod_skip_accum: float = 0.0

var _prev_vel: Vector3 = Vector3.ZERO
var _prev_yaw: float = 0.0
var _has_prev_yaw: bool = false
var _smoothed_pos_offset: Vector3 = Vector3.ZERO
var _smoothed_rot_offset: Vector3 = Vector3.ZERO
var _smoothed_scale_mult: Vector3 = Vector3.ONE
var _smoothed_turn_rate: float = 0.0


func reset(pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	base_position = pos
	base_rotation = rot
	base_scale = scl
	_lod_skip_accum = 0.0
	phase = 0.0
	idle_time = 0.0
	recoil_impulse = 0.0
	flinch_impulse = 0.0
	squash_stretch = 0.0
	squash_vel = 0.0
	hop_offset = 0.0
	hop_vel = 0.0
	_action_lock_timer = 0.0
	_is_dead = false
	_active_clip = ""
	_active_state = ""
	_prev_vel = Vector3.ZERO
	_has_prev_yaw = false
	_smoothed_pos_offset = Vector3.ZERO
	_smoothed_rot_offset = Vector3.ZERO
	_smoothed_scale_mult = Vector3.ONE
	_smoothed_turn_rate = 0.0


## Recursively searches root_node for an AnimationPlayer and builds a case-insensitive clip map.
## Returns true if a usable AnimationPlayer with at least one animation was bound.
func bind_animation_player(root_node: Node) -> bool:
	clear_animation_player()
	if root_node == null or not is_instance_valid(root_node):
		return false
	var found := _find_animation_player(root_node)
	if found == null:
		return false
	var anim_list := found.get_animation_list()
	if anim_list.is_empty():
		return false
	_anim_player = found
	_build_clip_map(anim_list)
	return true


func clear_animation_player() -> void:
	_anim_player = null
	_clip_map.clear()
	_active_clip = ""
	_active_state = ""
	_action_lock_timer = 0.0
	_is_dead = false


func has_animation_player() -> bool:
	return _anim_player != null and is_instance_valid(_anim_player) and not _clip_map.is_empty()


## Distance/off-screen LOD gate for procedural locomotion updates.
## Bind the player camera once via set_lod_camera(); distant (> LOD_CULL_DISTANCE)
## or behind-camera units get throttled to LOD_THROTTLED_INTERVAL catch-up updates.
func set_lod_camera(camera: Camera3D) -> void:
	_lod_camera = camera
	_lod_skip_accum = 0.0


func get_lod_camera() -> Camera3D:
	return _lod_camera if (_lod_camera != null and is_instance_valid(_lod_camera)) else null


func is_unit_lod_throttled(target_node: Node3D) -> bool:
	if not lod_enabled:
		return false
	var camera := get_lod_camera()
	if camera == null or target_node == null or not is_instance_valid(target_node):
		return false
	var to_unit := target_node.global_position - camera.global_position
	if to_unit.length() > LOD_CULL_DISTANCE:
		return true
	# Camera looks down its local -Z; a positive projection along +Z means behind the view plane.
	if camera.global_transform.basis.z.dot(to_unit) > 0.0:
		return true
	return false


func get_animation_player() -> AnimationPlayer:
	return _anim_player if (_anim_player != null and is_instance_valid(_anim_player)) else null


func get_active_clip() -> String:
	return _active_clip


func get_active_state() -> String:
	return _active_state


func resolve_clip(state_name: String) -> String:
	if _clip_map.is_empty():
		return ""
	var key := _normalize_anim_name(state_name)
	var chain: Array = STATE_FALLBACKS.get(key, [key]) as Array
	for candidate_v in chain:
		var candidate := _normalize_anim_name(str(candidate_v))
		if _clip_map.has(candidate):
			return str(_clip_map[candidate])
	return ""


func play_action(state_name: String, crossfade: float = -1.0, lock_duration: float = -1.0, speed_scale: float = 1.0) -> bool:
	if not has_animation_player() or _is_dead:
		return false
	var key := _normalize_anim_name(state_name)
	var clip := _find_exact_state_clip(key)
	if clip.is_empty():
		return false
	var blend_t := crossfade if crossfade >= 0.0 else minf(crossfade_duration, 0.10)
	_play_clip(clip, key, blend_t, speed_scale)
	var lock_t := lock_duration if lock_duration >= 0.0 else float(ACTION_LOCK_TIMES.get(key, 0.25))
	if key == "death" or key == "die":
		_is_dead = true
		_action_lock_timer = 999.0
	else:
		_action_lock_timer = maxf(_action_lock_timer, lock_t)
	return true


func trigger_death() -> bool:
	if not has_animation_player():
		return false
	if play_action("death", 0.10, 999.0, 1.0):
		return true
	return play_action("die", 0.10, 999.0, 1.0)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


static func _normalize_anim_name(raw_name: String) -> String:
	var s := raw_name.strip_edges().to_lower()
	var slash := s.rfind("/")
	if slash >= 0 and slash < s.length() - 1:
		s = s.substr(slash + 1)
	s = s.replace("-", "_").replace(" ", "_")
	while s.contains("__"):
		s = s.replace("__", "_")
	return s


func _build_clip_map(anim_list: PackedStringArray) -> void:
	_clip_map.clear()
	var normalized_entries: Array[Array] = []
	for raw in anim_list:
		var norm := _normalize_anim_name(raw)
		_clip_map[norm] = raw
		normalized_entries.append([norm, raw])
		var squashed := norm.replace("_", "")
		if not _clip_map.has(squashed):
			_clip_map[squashed] = raw
	# Map canonical keys via exact, squashed, and clean token/substring matching
	for canon in CANONICAL_CLIP_KEYS:
		if _clip_map.has(canon):
			continue
		var canon_sq := canon.replace("_", "")
		if _clip_map.has(canon_sq):
			_clip_map[canon] = _clip_map[canon_sq]
			continue
		for pair in normalized_entries:
			var norm_name: String = str(pair[0])
			var raw_name: String = str(pair[1])
			var tokens := norm_name.split("_", false)
			var matched := false
			for tok in tokens:
				if tok == canon or tok == canon_sq:
					matched = true
					break
			if matched or norm_name.replace("_", "").contains(canon_sq):
				# Guard against false matches like "non_idle" or "death" catching "eat"
				if canon == "idle" and (norm_name.contains("death") or norm_name.contains("die")):
					continue
				_clip_map[canon] = raw_name
				break


func _find_exact_state_clip(key: String) -> String:
	if _clip_map.is_empty():
		return ""
	if _clip_map.has(key):
		return str(_clip_map[key])
	var aliases: Dictionary = {
		"shoot": ["fire", "firing", "attack", "shot"],
		"fire": ["shoot", "firing", "attack", "shot"],
		"hit": ["hurt", "damage", "stagger", "flinch"],
		"death": ["die", "dead", "defeat", "ko"],
		"die": ["death", "dead", "defeat", "ko"],
	}
	var alt_list: Array = aliases.get(key, []) as Array
	for alt_v in alt_list:
		var alt := _normalize_anim_name(str(alt_v))
		if _clip_map.has(alt):
			return str(_clip_map[alt])
	return ""


func _play_clip(clip_name: String, state_name: String, crossfade: float, speed_scale: float) -> void:
	if _anim_player == null or not is_instance_valid(_anim_player) or clip_name.is_empty():
		return
	var clamped_speed := clampf(speed_scale, 0.35, 2.25)
	_anim_player.speed_scale = clamped_speed
	if _active_clip != clip_name or _anim_player.current_animation != clip_name or not _anim_player.is_playing():
		_anim_player.play(clip_name, maxf(crossfade, 0.0))
		_active_clip = clip_name
	_active_state = state_name


func configure_for_ground(freq: float = 9.2, bob_amp: float = 0.055, lean_max: float = 0.26) -> void:
	is_hover_unit = false
	stride_freq = freq
	stride_bob_amp = bob_amp
	forward_lean_max = lean_max


func configure_for_hover(freq: float = 2.6, bob_amp: float = 0.15, sway_amp: float = 0.08) -> void:
	is_hover_unit = true
	hover_freq = freq
	hover_bob_amp = bob_amp
	hover_sway_amp = sway_amp


func trigger_jump(strength: float = 1.0) -> void:
	var s := clampf(strength, 0.25, 2.0)
	squash_vel += 2.6 * s
	squash_stretch = maxf(squash_stretch, 0.08 * s)


func trigger_hop(height_vel: float = 2.6) -> void:
	if hop_offset <= 0.04:
		hop_vel = maxf(hop_vel, height_vel)
		trigger_jump(0.75)


func trigger_land(fall_speed: float) -> void:
	var impact := clampf(fall_speed / 12.0, 0.08, 1.4)
	squash_vel -= 3.2 * impact
	squash_stretch = minf(squash_stretch, -0.06 * impact)


func trigger_recoil(strength: float = 1.0) -> void:
	recoil_impulse = clampf(recoil_impulse + strength, 0.0, 1.8)
	if has_animation_player() and not _is_dead:
		play_action("shoot", 0.06, 0.22, 1.15)


func trigger_flinch(strength: float = 1.0, side: float = 0.0) -> void:
	flinch_impulse = clampf(flinch_impulse + strength, 0.0, 1.8)
	if absf(side) > 0.01:
		flinch_side = signf(side)
	else:
		flinch_side = -flinch_side
	if has_animation_player() and not _is_dead:
		play_action("hit", 0.06, 0.26, 1.0)


func step(delta: float, target_node: Node3D, world_vel: Vector3, owner_yaw: float, options: Dictionary = {}) -> Dictionary:
	var dt := clampf(delta, 0.0, 0.08)
	if dt <= 0.00001:
		return {
			"pos_offset": _smoothed_pos_offset,
			"rot_offset": _smoothed_rot_offset,
			"scale_mult": _smoothed_scale_mult,
			"stride_phase": phase,
			"bob_y": _smoothed_pos_offset.y,
			"turn_rate": _smoothed_turn_rate,
			"has_anim_player": has_animation_player(),
			"active_clip": _active_clip,
		}

	# Distance/off-screen LOD throttle: distant or behind-camera units only receive
	# a single coalesced catch-up update every LOD_THROTTLED_INTERVAL seconds.
	_lod_skip_accum += dt
	if is_unit_lod_throttled(target_node):
		if _lod_skip_accum < LOD_THROTTLED_INTERVAL:
			return {
				"pos_offset": _smoothed_pos_offset,
				"rot_offset": _smoothed_rot_offset,
				"scale_mult": _smoothed_scale_mult,
				"stride_phase": phase,
				"bob_y": _smoothed_pos_offset.y,
				"turn_rate": _smoothed_turn_rate,
				"has_anim_player": has_animation_player(),
				"active_clip": _active_clip,
				"lod_throttled": true,
			}
		_lod_skip_accum = 0.0
	else:
		_lod_skip_accum = 0.0

	idle_time += dt
	var on_floor := bool(options.get("on_floor", true))
	var max_speed := maxf(float(options.get("max_speed", 6.5)), 0.5)
	var is_sprinting := bool(options.get("is_sprinting", false))
	var is_sliding := bool(options.get("is_sliding", false))
	var is_crouching := bool(options.get("is_crouching", false))
	var is_wall_running := bool(options.get("is_wall_running", false))
	var wall_side := float(options.get("wall_side", 0.0))
	var hover_mode := bool(options.get("is_hover", is_hover_unit))
	var blend_speed := float(options.get("blend_speed", 12.5))
	var skip_pos_y := bool(options.get("skip_position_y", false))
	var apply_to_node := bool(options.get("apply_to_node", true))
	var ext_scale: Vector3 = options.get("scale_mult", Vector3.ONE) as Vector3
	var ext_pos_offset: Vector3 = options.get("pos_offset", Vector3.ZERO) as Vector3
	var ext_rot_offset: Vector3 = options.get("rot_offset", Vector3.ZERO) as Vector3
	var requested_state := str(options.get("anim_state", "")).strip_edges().to_lower()
	var is_panicking := requested_state == "panic"

	# Estimate yaw turn-rate for automatic cornering bank
	var raw_turn_rate := 0.0
	if _has_prev_yaw:
		raw_turn_rate = wrapf(owner_yaw - _prev_yaw, -PI, PI) / dt
	_prev_yaw = owner_yaw
	_has_prev_yaw = true
	_smoothed_turn_rate = lerpf(_smoothed_turn_rate, clampf(raw_turn_rate, -8.0, 8.0), clampf(dt * 10.0, 0.0, 1.0))

	# Convert world velocity & acceleration into owner-local frame (facing -Z)
	var inv_yaw := Basis(Vector3.UP, -owner_yaw)
	var local_vel := inv_yaw * world_vel
	var world_accel := (world_vel - _prev_vel) / dt
	var local_accel := inv_yaw * world_accel
	_prev_vel = world_vel

	var horiz_speed := Vector2(world_vel.x, world_vel.z).length()
	var speed_ratio := clampf(horiz_speed / max_speed, 0.0, 1.75)

	# Drive skeletal AnimationPlayer if present on the loaded GLB
	var has_rig := has_animation_player()
	if has_rig:
		if _action_lock_timer > 0.0 and not _is_dead:
			_action_lock_timer = maxf(0.0, _action_lock_timer - dt)
		if not _is_dead and _action_lock_timer <= 0.0:
			var desired_state := requested_state
			if desired_state.is_empty():
				if is_sliding:
					desired_state = "slide"
				elif is_wall_running:
					desired_state = "wall_run"
				elif not on_floor and not hover_mode:
					desired_state = "jump" if world_vel.y > -0.35 else "fall"
				elif horiz_speed > 0.28:
					if is_sprinting:
						desired_state = "sprint"
					elif speed_ratio >= 0.72 and max_speed >= 4.2:
						desired_state = "run"
					else:
						desired_state = "walk"
				else:
					desired_state = "idle"
			var clip_name := resolve_clip(desired_state)
			if not clip_name.is_empty():
				var anim_spd := 1.0
				if desired_state in ["walk", "run", "sprint", "panic", "wall_run"]:
					anim_spd = clampf(speed_ratio * (1.12 if is_sprinting or is_panicking else 1.0), 0.65, 1.85)
				_play_clip(clip_name, desired_state, crossfade_duration, anim_spd)

	# Decay recoil & hit-flinch cleanly back to neutral
	recoil_impulse = move_toward(recoil_impulse, 0.0, dt * 6.8)
	flinch_impulse = move_toward(flinch_impulse, 0.0, dt * 5.6)

	# Spring-damped jump/landing squash-stretch (used on rigid meshes)
	var sq_force := -120.0 * squash_stretch - 14.5 * squash_vel
	squash_vel += sq_force * dt
	squash_stretch = clampf(squash_stretch + squash_vel * dt, -0.30, 0.28)

	# Mini-hop arc for energetic ground followers
	if hop_offset > 0.0 or hop_vel > 0.0:
		hop_vel -= 15.0 * dt
		hop_offset += hop_vel * dt
		if hop_offset <= 0.0:
			if hop_vel < -1.0:
				trigger_land(-hop_vel * 2.5)
			hop_offset = 0.0
			hop_vel = 0.0

	var target_pos := Vector3.ZERO
	var target_rot := Vector3.ZERO
	var target_scale := Vector3.ONE

	if hover_mode:
		# Smooth figure-8 hover bob, accel pitch-forward / brake pitch-back, and turn banking
		var h_sin := sin(idle_time * hover_freq)
		var h_cos := cos(idle_time * hover_freq * 0.5)
		target_pos.y = h_sin * hover_bob_amp
		target_pos.x = sin(idle_time * hover_freq * 0.5) * hover_sway_amp
		var fwd_speed_norm := clampf(-local_vel.z / max_speed, -1.2, 1.5)
		var accel_pitch := clampf(local_accel.z * 0.012, -0.20, 0.20)
		var lateral_bank := clampf(-local_vel.x / max_speed, -1.2, 1.2) * bank_strength * 1.45
		var turn_bank := clampf(_smoothed_turn_rate * 0.045, -0.22, 0.22)
		target_rot.x = pitch_sign * (fwd_speed_norm * forward_lean_max * 0.95 - accel_pitch)
		target_rot.z = lateral_bank + turn_bank + h_cos * 0.045
		target_rot.y = h_sin * 0.035
		if not has_rig:
			var hover_pulse := sin(idle_time * 3.1) * (breath_amp * 0.85)
			target_scale = Vector3(1.0 - hover_pulse * 0.5, 1.0 + hover_pulse, 1.0 - hover_pulse * 0.5)
	elif has_rig:
		# Rigged GLB: skip rigid stride-wobble; keep subtle turn-banking & polish (plus hop arc if triggered)
		var turn_bank := clampf(_smoothed_turn_rate * 0.026, -0.11, 0.11)
		var lateral_bank := clampf(-local_vel.x / max_speed, -1.0, 1.0) * bank_strength * 0.45
		target_rot.z = turn_bank + lateral_bank
		if is_wall_running:
			target_rot.z += wall_side * 0.20
		target_pos.y = hop_offset
	else:
		var moving := horiz_speed > 0.28
		if is_sliding:
			# Low slide tilt with subtle lateral carve
			target_pos.y = -0.14
			target_rot.x = -pitch_sign * 0.42
			target_rot.y = -0.22
			target_rot.z = clampf(-local_vel.x * 0.025, -0.18, 0.18) + 0.14
			target_scale = Vector3(1.05, 0.74, 1.04)
		elif is_wall_running:
			# Crisp rhythmic wall-run cycle leaned away from the wall
			phase += dt * stride_freq * 1.48
			var w_sin := sin(phase)
			var w_cos := cos(phase)
			target_pos.y = absf(w_sin) * stride_bob_amp * 1.15
			target_pos.x = w_cos * stride_sway_amp * 0.8
			target_rot.x = pitch_sign * forward_lean_max * 0.95
			target_rot.y = w_cos * stride_twist_amp * 1.1 - wall_side * 0.16
			target_rot.z = wall_side * 0.24 + w_sin * 0.045
		elif not on_floor:
			# Airborne forward tilt & subtle drag posture
			var air_fwd := clampf(-local_vel.z / max_speed, -1.0, 1.5)
			var vert_tilt := clampf(world_vel.y * 0.022, -0.16, 0.18)
			target_rot.x = pitch_sign * (0.14 + air_fwd * 0.14 - vert_tilt * 0.5)
			target_rot.z = clampf(-local_vel.x / max_speed, -1.0, 1.0) * bank_strength
			target_pos.y = clampf(world_vel.y * 0.008, -0.04, 0.05)
		elif moving:
			# Speed-driven ground stride arc, hip sway, counter-twist, sprint/panic lean, cornering bank
			var sprint_or_panic := is_sprinting or is_panicking
			var freq_mult := 1.32 if sprint_or_panic else (0.76 if is_crouching else 1.0)
			phase += dt * stride_freq * freq_mult * clampf(speed_ratio, 0.52, 1.55)
			var s_sin := sin(phase)
			var s_cos := cos(phase)
			var amp_scale := clampf(speed_ratio, 0.4, 1.3) * (1.28 if sprint_or_panic else (0.65 if is_crouching else 1.0))
			var fwd_sign := -1.0 if local_vel.z > 0.35 else 1.0
			target_pos.y = (absf(s_sin) * stride_bob_amp * amp_scale) + hop_offset
			target_pos.x = s_cos * stride_sway_amp * amp_scale
			target_rot.x = pitch_sign * forward_lean_max * clampf(speed_ratio * (1.15 if sprint_or_panic else 0.72), 0.0, 1.25) * fwd_sign
			target_rot.y = s_cos * stride_twist_amp * amp_scale
			var lateral_bank := clampf(-local_vel.x / max_speed, -1.2, 1.2) * bank_strength
			var turn_bank := clampf(_smoothed_turn_rate * 0.036, -0.18, 0.18)
			target_rot.z = s_sin * stride_roll_amp * amp_scale + lateral_bank + turn_bank
			if is_crouching:
				target_scale.y = 0.82
		else:
			# Subtle idle breathing & weight shift so stationary characters never look frozen
			phase = move_toward(phase, roundf(phase / PI) * PI, dt * 5.0)
			var breath := sin(idle_time * 2.2)
			var shift := sin(idle_time * 1.15)
			target_pos.y = maxf(0.0, breath) * 0.014 + hop_offset
			target_pos.x = shift * idle_sway_amp
			target_rot.z = shift * 0.022
			target_rot.x = breath * 0.012
			var crouch_sy := 0.82 if is_crouching else 1.0
			target_scale = Vector3(1.0 - breath * breath_amp * 0.45, (1.0 + breath * breath_amp) * crouch_sy, 1.0 - breath * breath_amp * 0.45)

		# Apply spring-damped squash-stretch cleanly (volume-preserving)
		var sy := clampf(1.0 + squash_stretch, 0.70, 1.28)
		var sxz := clampf(1.0 / sqrt(maxf(sy, 0.4)), 0.78, 1.24)
		target_scale = Vector3(target_scale.x * sxz, target_scale.y * sy, target_scale.z * sxz)

	# Combat reactions: weapon-fire recoil kickback & hit-stagger flinch (kept on both rigid and rigged GLBs)
	if recoil_impulse > 0.001:
		var r_mult := 0.55 if has_rig else 1.0
		target_pos.z += recoil_impulse * recoil_strength * r_mult * (-pitch_sign)
		target_rot.x += recoil_impulse * (recoil_strength * 0.95) * r_mult * (-pitch_sign)
	if flinch_impulse > 0.001:
		var f_mult := 0.65 if has_rig else 1.0
		target_pos.z += flinch_impulse * flinch_strength * 0.35 * f_mult * (-pitch_sign)
		target_rot.x += flinch_impulse * flinch_strength * 0.85 * f_mult * (-pitch_sign)
		target_rot.z += flinch_impulse * flinch_strength * 0.65 * f_mult * flinch_side

	# Combine caller-provided overrides
	target_pos += ext_pos_offset
	target_rot += ext_rot_offset
	target_scale = Vector3(target_scale.x * ext_scale.x, target_scale.y * ext_scale.y, target_scale.z * ext_scale.z)
	if skip_pos_y:
		target_pos.y = 0.0

	var w := 1.0 - exp(-blend_speed * dt)
	_smoothed_pos_offset = _smoothed_pos_offset.lerp(target_pos, w)
	_smoothed_rot_offset = _smoothed_rot_offset.lerp(target_rot, w)
	_smoothed_scale_mult = _smoothed_scale_mult.lerp(target_scale, w)

	if apply_to_node and target_node != null and is_instance_valid(target_node):
		target_node.position = base_position + _smoothed_pos_offset
		target_node.rotation = base_rotation + _smoothed_rot_offset
		target_node.scale = Vector3(
			base_scale.x * _smoothed_scale_mult.x,
			base_scale.y * _smoothed_scale_mult.y,
			base_scale.z * _smoothed_scale_mult.z
		)

	return {
		"pos_offset": _smoothed_pos_offset,
		"rot_offset": _smoothed_rot_offset,
		"scale_mult": _smoothed_scale_mult,
		"stride_phase": phase,
		"bob_y": _smoothed_pos_offset.y,
		"turn_rate": _smoothed_turn_rate,
		"has_anim_player": has_rig,
		"active_clip": _active_clip,
	}
