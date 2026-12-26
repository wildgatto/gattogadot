class_name ProceduralLocomotion
extends RefCounted

## Lightweight procedural locomotion animator for both rigid GLB meshes and articulated rigs.
## Drives ground stride arcs, hip sway, counter-twist, sprint lean, cornering bank, idle breathing,
## jump/land squash-stretch, combat recoil/hit-flinch, and hover/flight pitch & figure-8 bob.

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

var phase: float = 0.0
var idle_time: float = 0.0
var recoil_impulse: float = 0.0
var flinch_impulse: float = 0.0
var flinch_side: float = 1.0
var squash_stretch: float = 0.0
var squash_vel: float = 0.0
var hop_offset: float = 0.0
var hop_vel: float = 0.0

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
	phase = 0.0
	idle_time = 0.0
	recoil_impulse = 0.0
	flinch_impulse = 0.0
	squash_stretch = 0.0
	squash_vel = 0.0
	hop_offset = 0.0
	hop_vel = 0.0
	_prev_vel = Vector3.ZERO
	_has_prev_yaw = false
	_smoothed_pos_offset = Vector3.ZERO
	_smoothed_rot_offset = Vector3.ZERO
	_smoothed_scale_mult = Vector3.ONE
	_smoothed_turn_rate = 0.0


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


func trigger_flinch(strength: float = 1.0, side: float = 0.0) -> void:
	flinch_impulse = clampf(flinch_impulse + strength, 0.0, 1.8)
	if absf(side) > 0.01:
		flinch_side = signf(side)
	else:
		flinch_side = -flinch_side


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
		}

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

	# Decay recoil & hit-flinch cleanly back to neutral
	recoil_impulse = move_toward(recoil_impulse, 0.0, dt * 6.8)
	flinch_impulse = move_toward(flinch_impulse, 0.0, dt * 5.6)

	# Spring-damped jump/landing squash-stretch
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
		var hover_pulse := sin(idle_time * 3.1) * (breath_amp * 0.85)
		target_scale = Vector3(1.0 - hover_pulse * 0.5, 1.0 + hover_pulse, 1.0 - hover_pulse * 0.5)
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
			# Speed-driven ground stride arc, hip sway, counter-twist, sprint lean, cornering bank
			var freq_mult := 1.32 if is_sprinting else (0.76 if is_crouching else 1.0)
			phase += dt * stride_freq * freq_mult * clampf(speed_ratio, 0.52, 1.55)
			var s_sin := sin(phase)
			var s_cos := cos(phase)
			var amp_scale := clampf(speed_ratio, 0.4, 1.3) * (1.28 if is_sprinting else (0.65 if is_crouching else 1.0))
			var fwd_sign := -1.0 if local_vel.z > 0.35 else 1.0
			target_pos.y = (absf(s_sin) * stride_bob_amp * amp_scale) + hop_offset
			target_pos.x = s_cos * stride_sway_amp * amp_scale
			target_rot.x = pitch_sign * forward_lean_max * clampf(speed_ratio * (1.15 if is_sprinting else 0.72), 0.0, 1.25) * fwd_sign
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

	# Combat reactions: weapon-fire recoil kickback & hit-stagger flinch
	if recoil_impulse > 0.001:
		target_pos.z += recoil_impulse * recoil_strength * (-pitch_sign)
		target_rot.x += recoil_impulse * (recoil_strength * 0.95) * (-pitch_sign)
	if flinch_impulse > 0.001:
		target_pos.z += flinch_impulse * flinch_strength * 0.35 * (-pitch_sign)
		target_rot.x += flinch_impulse * flinch_strength * 0.85 * (-pitch_sign)
		target_rot.z += flinch_impulse * flinch_strength * 0.65 * flinch_side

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
	}
