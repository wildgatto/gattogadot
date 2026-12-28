extends CharacterBody3D

signal interaction_prompt_changed(prompt_text: String)
signal interaction_triggered(target: Node, message: String)
signal player_stats_changed(hp: float, max_hp: float, shield: float, max_shield: float)
signal camera_view_changed(mode_index: int, shoulder_sign: float)

@export var walk_speed: float = 6.2
@export var sprint_speed: float = 10.2
@export var mouse_sensitivity: float = 0.0025
@export var jump_velocity: float = 6.0
@export var max_jumps: int = 2
@export var glide_max_fall_speed: float = 2.6
@export var dash_speed: float = 19.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 1.25
@export var grapple_range: float = 34.0
@export var grapple_speed: float = 24.0
@export var grapple_cooldown: float = 2.5
@export var ordnance_cooldown: float = 8.0
@export var repkit_cooldown: float = 12.0
@export var slide_duration: float = 0.65
@export var slide_speed_burst: float = 13.8
@export var slide_min_speed: float = 4.2
@export var slide_cooldown: float = 0.25
@export var slide_head_drop: float = 0.55
@export var slide_camera_roll_deg: float = 6.5
@export var slide_jump_forward_boost: float = 1.15
@export var wall_run_speed: float = 14.0
@export var wall_run_camera_roll_deg: float = 12.0
@export var wall_kick_out_speed: float = 7.8
@export var wall_kick_up_mult: float = 1.15
@export var wall_kick_forward_boost: float = 3.2
@export var wall_reattach_cooldown: float = 0.35
@export var wall_min_height: float = 0.45
@export var wall_min_speed: float = 3.5
@export var wall_probe_distance: float = 0.90
@export var max_speed_fov_kick: float = 11.0
@export var strafe_camera_roll_deg: float = 2.0
@export var head_bob_walk_amp: float = 0.040
@export var head_bob_sprint_amp: float = 0.068
@export var wall_bob_amp: float = 0.052
@export var air_strafe_steer_rate: float = 4.6
@export var air_momentum_land_decay: float = 22.0
@export var double_jump_forward_surge: float = 2.4
# --- Ground Slam (midair dive attack, Ctrl/C) ---
@export var slam_damage: float = 60.0
@export var slam_radius: float = 6.5
@export var slam_knockback_force: float = 9.0
@export var slam_knockback_up: float = 2.2
@export var slam_stun_duration: float = 0.45
@export var slam_down_speed: float = 34.0
@export var slam_cooldown: float = 2.2
@export var slam_min_air_height: float = 2.5
@export var weapon_controller: WeaponController
@export var health_component: HealthComponent

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay

enum CameraMode {
	FIRST_PERSON = 0,
	THIRD_PERSON_SHOULDER = 1,
	THIRD_PERSON_WIDE = 2,
}

const OUTLINE_SHADER: Shader = preload("res://core/visuals/ink_outline.gdshader")
const WEAPON_VM_SCRIPT: Script = preload("res://core/combat/weapon_viewmodel.gd")
const PLAYER_BODY_VISUAL_SCRIPT: Script = preload("res://core/player/player_body_visual.gd")
const HOVER_BIKE_SCENE: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const FRONTIER_ROVER_SCRIPT: Script = preload("res://core/vehicles/frontier_rover.gd")
const VTOL_SKIMMER_SCRIPT: Script = preload("res://core/vehicles/vtol_skimmer.gd")
const SHIELD_SYSTEM_SCRIPT: Script = preload("res://core/combat/shield_system.gd")
const OVERCLOCK_TARGETING_SCRIPT: Script = preload("res://core/combat/overclock_targeting.gd")
const OVERCLOCK_TARGET_UI_SCRIPT: Script = preload("res://core/ui/overclock_target_ui.gd")
const WeaponPersonalityScript = preload("res://core/combat/weapon_personality.gd")
const WackyGadgetsScript = preload("res://core/combat/wacky_gadgets.gd")
const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const LOADOUT_SIZE := 4
const HITSCAN_SPREAD_DEG := 1.2
const CRIT_MULTIPLIER := 2.0
const MANTLE_MAX_HEIGHT := 2.05
const MANTLE_MIN_HEIGHT := 0.45
const MANTLE_DURATION := 0.22
const MANTLE_RAY_LENGTH := 0.92
const MANTLE_MIN_NORMAL_Y := 0.65
const LADDER_REGRAB_COOLDOWN := 0.25
const LADDER_DEFAULT_UP_SPEED := 5.8
const LADDER_DEFAULT_DOWN_SPEED := 4.5
const LADDER_DEFAULT_KICK_SPEED := 7.2
const LADDER_DEFAULT_KICK_UP := 5.2
const SLIDE_CAPSULE_HEIGHT := 1.1
const CAM_MARGIN: float = 0.22
const CAM_FP_FOV: float = 75.0
const CAM_FP_ADS_FOV: float = 48.0
const CAM_SHOULDER_DIST: float = 3.1
const CAM_SHOULDER_OFFSET: Vector3 = Vector3(0.62, 0.24, 0.0)
const CAM_SHOULDER_ADS_DIST: float = 1.95
const CAM_SHOULDER_ADS_OFFSET: Vector3 = Vector3(0.52, 0.18, 0.0)
const CAM_SHOULDER_ADS_FOV: float = 58.0
const CAM_WIDE_DIST: float = 5.4
const CAM_WIDE_OFFSET: Vector3 = Vector3(0.22, 0.55, 0.0)
const CAM_LERP_SPEED: float = 12.0
const CAM_MODE_SMOOTH: float = 10.5
const CAM_SHOULDER_SMOOTH: float = 12.5
const CAM_ADS_SMOOTH: float = 15.0
const CAM_WALL_RECOVER_SPEED: float = 9.0
const BASE_INTERACT_RANGE: float = 5.0

var _current_interactable: Node = null
var _jumps_left: int = 2
var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO

var _is_grappling: bool = false
var _grapple_target: Vector3 = Vector3.ZERO
var _grapple_cd_timer: float = 0.0
var _ordnance_cd_timer: float = 0.0
var _repkit_cd_timer: float = 0.0
var _outline_quad: MeshInstance3D = null
var _weapon_vm: WeaponViewmodel = null
var _body_visual: Node3D = null
var _spring_arm: SpringArm3D = null
var _spring_target: Node3D = null
var _camera_mode: CameraMode = CameraMode.FIRST_PERSON
var _camera_shoulder_sign: float = 1.0
var _current_arm_length: float = 0.0
var _effective_arm_length: float = 0.0
var _current_cam_offset: Vector3 = Vector3.ZERO
var _effective_cam_offset: Vector3 = Vector3.ZERO
var _cam_probe_shape: SphereShape3D = null
var _spawned_bike: Node3D = null
var _boundary_last_warn_ms: int = -1000000000
var _selected_vehicle_type: String = "hover_bike"
var _shield_system: Node3D = null
var _overclock_targeting: Node = null
var _overclock_target_ui: CanvasLayer = null
const VEHICLE_ORDER: Array[String] = ["hover_bike", "frontier_rover", "vtol_skimmer"]

# Procedural 4-slot loadout (T03)
var _loadout: Array[ProceduralWeaponData] = []
var _ammo_in_mag: Array[int] = []
var _active_slot: int = 0
var _fire_cd_timer: float = 0.0
var _reload_timer: float = -1.0  # -1 = not reloading
var _temp_fire_rate_bonus: float = 0.0
var _temp_fire_rate_timer: float = 0.0
var _consecutive_misses: int = 0
var _low_ammo_warned_slot: int = -1
var _shot_rng := RandomNumberGenerator.new()
var _spawn_invuln_timer: float = 3.0
var _is_mantling: bool = false
var _mantle_timer: float = 0.0
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_target: Vector3 = Vector3.ZERO
var _base_head_y: float = 0.65
var _is_climbing_ladder: bool = false
var _last_climb_dir: float = 0.0
var _near_ladder_prompt: bool = false
var _ladder_regrab_timer: float = 0.0
var _is_sliding: bool = false
var _slide_timer: float = 0.0
var _slide_cd_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _slide_speed: float = 0.0
var _slide_roll_dir: float = -1.0
var _slide_carry_vel: Vector3 = Vector3.ZERO
var _was_crouch_pressed: bool = false
var _collision_shape: CollisionShape3D = null
var _player_capsule: CapsuleShape3D = null
var _base_capsule_height: float = 1.8
var _base_col_y: float = 0.0
var _player_airtime_sec: float = 0.0

# High-momentum parkour state
var _is_wall_running: bool = false
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_side: float = 0.0  # -1 = left wall, +1 = right wall
var _wall_reattach_timer: float = 0.0
var _last_wall_normal: Vector3 = Vector3.ZERO
var _wall_run_timer: float = 0.0
var _wall_bob_phase: float = 0.0
var _air_momentum_speed: float = 0.0
var _double_jump_burst_timer: float = 0.0
var _just_jumped_frame: bool = false
var _just_double_jumped_frame: bool = false
var _prev_on_floor: bool = true
var _prev_vertical_vel: float = 0.0
var _last_landing_impact: float = 0.0
var _landing_dip: float = 0.0
var _landing_dip_vel: float = 0.0
var _head_bob_phase: float = 0.0
var _head_bob_offset: float = 0.0

# --- Ground Slam state ---
var _is_slamming: bool = false
var _slam_air_timer: float = 0.0
var _slam_cd_timer: float = 0.0

# Gunplay juice: spring-damped camera recoil + FOV kick
var _cam_recoil_pitch: float = 0.0
var _cam_recoil_pitch_vel: float = 0.0
var _cam_recoil_yaw: float = 0.0
var _cam_recoil_yaw_vel: float = 0.0
var _fov_kick: float = 0.0
var _fov_motion_offset: float = 0.0
var _is_ads_active: bool = false


func _ready() -> void:
	add_to_group("player")
	_spawn_invuln_timer = 3.0
	if head != null:
		_base_head_y = head.position.y
	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision_shape != null:
		_base_col_y = _collision_shape.position.y
		if _collision_shape.shape is CapsuleShape3D:
			_player_capsule = (_collision_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
			_collision_shape.shape = _player_capsule
			_base_capsule_height = _player_capsule.height
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if health_component:
		health_component.health_changed.connect(_on_vitals_changed)
		health_component.shield_changed.connect(_on_vitals_changed)
		if health_component.has_signal("died"):
			health_component.died.connect(_on_player_died)
		_on_vitals_changed(0.0, 0.0)
	_setup_outline_pass()
	_setup_weapon_viewmodel()
	_setup_camera_rig()
	_setup_body_visual()
	_setup_shield_system()
	_setup_overclock_targeting()
	_setup_loadout()
	_restore_camera_preferences_from_save()
	_emit_cooldowns()
	if interact_ray != null:
		interact_ray.target_position = Vector3(0.0, 0.0, -(BASE_INTERACT_RANGE + _effective_arm_length))
		interact_ray.enabled = true


func _exit_tree() -> void:
	if _overclock_targeting != null and is_instance_valid(_overclock_targeting):
		_overclock_targeting.call("force_cancel_and_restore")
	CombatVFX.restore_time_scale()


func _on_player_died() -> void:
	if _overclock_targeting != null and is_instance_valid(_overclock_targeting):
		_overclock_targeting.call("force_cancel_and_restore")
	CombatVFX.restore_time_scale()
	_is_slamming = false
	_slam_air_timer = 0.0
	_slam_cd_timer = 0.0


func _get_weapon_recoil_profile(weapon: ProceduralWeaponData) -> Dictionary:
	if weapon == null:
		return {"vm_kick": 1.0, "cam_pitch": 0.018, "cam_yaw": 0.008, "fov_kick": 0.8, "flash_scale": 1.0, "tracer_thick": 0.022, "class": "rifle"}
	var lower_name := weapon.display_name.to_lower()
	if "launcher" in lower_name or "rocket" in lower_name or "mortar" in lower_name or "cannon" in lower_name:
		return {"vm_kick": 1.75, "cam_pitch": 0.052, "cam_yaw": 0.020, "fov_kick": 4.2, "flash_scale": 1.65, "tracer_thick": 0.042, "class": "launcher"}
	if "sniper" in lower_name or "rail" in lower_name or (weapon.effective_range >= 48.0 and weapon.fire_rate <= 2.6):
		return {"vm_kick": 1.55, "cam_pitch": 0.044, "cam_yaw": 0.014, "fov_kick": 3.4, "flash_scale": 1.4, "tracer_thick": 0.032, "class": "sniper"}
	if "shotgun" in lower_name or "scatter" in lower_name or (weapon.damage >= 34.0 and weapon.fire_rate <= 3.0):
		return {"vm_kick": 1.65, "cam_pitch": 0.048, "cam_yaw": 0.024, "fov_kick": 3.8, "flash_scale": 1.5, "tracer_thick": 0.034, "class": "shotgun"}
	if "smg" in lower_name or "carbine" in lower_name or weapon.fire_rate >= 7.8:
		return {"vm_kick": 0.72, "cam_pitch": 0.010, "cam_yaw": 0.007, "fov_kick": 0.45, "flash_scale": 0.85, "tracer_thick": 0.018, "class": "smg"}
	return {"vm_kick": 1.05, "cam_pitch": 0.020, "cam_yaw": 0.009, "fov_kick": 1.1, "flash_scale": 1.05, "tracer_thick": 0.024, "class": "rifle"}


func _apply_shot_recoil(weapon: ProceduralWeaponData) -> void:
	var profile := _get_weapon_recoil_profile(weapon)
	var mod_recoil := weapon.recoil_mult if weapon != null else 1.0
	var ads_mult := 0.58 if _is_ads_active else 1.0
	var pitch_kick := float(profile["cam_pitch"]) * ads_mult * mod_recoil
	var yaw_kick := _shot_rng.randf_range(-1.0, 1.0) * float(profile["cam_yaw"]) * ads_mult * mod_recoil
	_cam_recoil_pitch_vel += pitch_kick * 14.5
	_cam_recoil_yaw_vel += yaw_kick * 12.5
	_fov_kick = minf(_fov_kick + float(profile["fov_kick"]) * (0.65 if _is_ads_active else 1.0) * mod_recoil, 6.5)


func _tick_camera_recoil_and_fov(delta: float, is_ads: bool) -> void:
	var dt := minf(delta, 0.05)
	var p_acc := -125.0 * _cam_recoil_pitch - 19.0 * _cam_recoil_pitch_vel
	_cam_recoil_pitch_vel += p_acc * dt
	_cam_recoil_pitch = clampf(_cam_recoil_pitch + _cam_recoil_pitch_vel * dt, -0.025, 0.14)

	var y_acc := -115.0 * _cam_recoil_yaw - 18.0 * _cam_recoil_yaw_vel
	_cam_recoil_yaw_vel += y_acc * dt
	_cam_recoil_yaw = clampf(_cam_recoil_yaw + _cam_recoil_yaw_vel * dt, -0.08, 0.08)

	_fov_kick = move_toward(_fov_kick, 0.0, 16.0 * dt)
	var target_motion_fov := 0.0
	if not is_ads:
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		var speed_span := maxf(grapple_speed - walk_speed, 1.0)
		var speed_norm := clampf((horiz_speed - walk_speed) / speed_span, 0.0, 1.0)
		target_motion_fov = speed_norm * max_speed_fov_kick
		if _is_grappling:
			target_motion_fov = maxf(target_motion_fov, max_speed_fov_kick)
		elif _dash_timer > 0.0:
			target_motion_fov = maxf(target_motion_fov, max_speed_fov_kick * 0.92)
		elif _is_wall_running:
			target_motion_fov = maxf(target_motion_fov, 8.8)
		elif _is_sliding:
			target_motion_fov = maxf(target_motion_fov, 8.5)
		elif Input.is_action_pressed("sprint") and horiz_speed > walk_speed * 0.9:
			target_motion_fov = maxf(target_motion_fov, 5.2)
		target_motion_fov = clampf(target_motion_fov, 0.0, max_speed_fov_kick)
	_fov_motion_offset = lerpf(_fov_motion_offset, target_motion_fov, clampf(dt * 9.5, 0.0, 1.0))

	if camera != null:
		camera.rotation.x = _cam_recoil_pitch
		camera.rotation.y = _cam_recoil_yaw


func _get_muzzle_world_position() -> Vector3:
	if _camera_mode != CameraMode.FIRST_PERSON and _body_visual != null and is_instance_valid(_body_visual):
		return _body_visual.get_muzzle_global_position()
	if _weapon_vm != null and is_instance_valid(_weapon_vm) and _weapon_vm.has_method("get_muzzle_global_position"):
		return _weapon_vm.get_muzzle_global_position()
	if camera != null:
		return camera.global_position + (-camera.global_transform.basis.z * 0.72) + (camera.global_transform.basis.x * 0.24) - (camera.global_transform.basis.y * 0.14)
	return global_position + Vector3(0.0, 1.4, 0.0)


func _setup_outline_pass() -> void:
	if camera == null:
		return
	_outline_quad = MeshInstance3D.new()
	_outline_quad.name = "InkOutlineQuad"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	quad.material = mat
	_outline_quad.mesh = quad
	_outline_quad.extra_cull_margin = 16384.0
	camera.add_child(_outline_quad)


func _setup_weapon_viewmodel() -> void:
	if camera == null:
		return
	_weapon_vm = WEAPON_VM_SCRIPT.new()
	_weapon_vm.name = "WeaponViewmodel"
	camera.add_child(_weapon_vm)


func _setup_camera_rig() -> void:
	_cam_probe_shape = SphereShape3D.new()
	_cam_probe_shape.radius = CAM_MARGIN
	if head == null:
		return
	_spring_arm = head.get_node_or_null("CameraSpringArm") as SpringArm3D
	if _spring_arm == null:
		_spring_arm = SpringArm3D.new()
		_spring_arm.name = "CameraSpringArm"
		head.add_child(_spring_arm)
	_spring_arm.collision_mask = 1
	_spring_arm.margin = CAM_MARGIN
	_spring_arm.spring_length = 0.0
	_spring_arm.add_excluded_object(get_rid())
	_spring_target = _spring_arm.get_node_or_null("SpringTarget") as Node3D
	if _spring_target == null:
		_spring_target = Node3D.new()
		_spring_target.name = "SpringTarget"
		_spring_arm.add_child(_spring_target)


func _setup_body_visual() -> void:
	if _body_visual != null and is_instance_valid(_body_visual):
		return
	var existing := get_node_or_null("PlayerBodyVisual") as Node3D
	if existing != null:
		_body_visual = existing
	else:
		_body_visual = PLAYER_BODY_VISUAL_SCRIPT.new() as Node3D
		_body_visual.name = "PlayerBodyVisual"
		add_child(_body_visual)
	_apply_camera_mode_visibility()


func _restore_camera_preferences_from_save() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.get("camera_shoulder_sign") != null:
			_camera_shoulder_sign = -1.0 if float(sm.get("camera_shoulder_sign")) < 0.0 else 1.0
		if sm.get("camera_perspective") != null:
			var saved_mode := clampi(int(sm.get("camera_perspective")), 0, 2)
			_camera_mode = saved_mode as CameraMode
	_apply_camera_mode_visibility()
	_update_camera_rig(0.0, false, true)


func _sync_camera_mode_to_save() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		sm.set("camera_perspective", int(_camera_mode))


func _sync_shoulder_to_save() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		sm.set("camera_shoulder_sign", _camera_shoulder_sign)


func get_camera_mode() -> int:
	return int(_camera_mode)


func set_camera_mode(mode: int, show_toast: bool = false, snap: bool = false) -> void:
	var clamped := clampi(mode, 0, 2)
	_camera_mode = clamped as CameraMode
	_apply_camera_mode_visibility()
	_sync_camera_mode_to_save()
	if snap:
		_update_camera_rig(0.0, false, true)
	camera_view_changed.emit(int(_camera_mode), _camera_shoulder_sign)
	if show_toast:
		var label := "Camera: First-Person"
		match _camera_mode:
			CameraMode.THIRD_PERSON_SHOULDER:
				label = "Camera: Third-Person Shoulder"
			CameraMode.THIRD_PERSON_WIDE:
				label = "Camera: Third-Person Wide"
		_show_camera_toast(label)


func cycle_camera_mode() -> void:
	var next_mode := (int(_camera_mode) + 1) % 3
	set_camera_mode(next_mode, true, false)


func get_camera_shoulder_sign() -> float:
	return _camera_shoulder_sign


func set_camera_shoulder_sign(sign_val: float, show_toast: bool = false) -> void:
	_camera_shoulder_sign = -1.0 if sign_val < 0.0 else 1.0
	_sync_shoulder_to_save()
	camera_view_changed.emit(int(_camera_mode), _camera_shoulder_sign)
	if show_toast:
		var side := "Right" if _camera_shoulder_sign > 0.0 else "Left"
		_show_camera_toast("Camera Shoulder: %s" % side)


func toggle_camera_shoulder() -> void:
	set_camera_shoulder_sign(-_camera_shoulder_sign, _camera_mode != CameraMode.FIRST_PERSON)


func _show_camera_toast(message: String) -> void:
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", message, 2.0)
	if SignalBus != null and SignalBus.has_signal("ai_log_message"):
		SignalBus.ai_log_message.emit("[OVERRIDE] %s" % message)


func _apply_camera_mode_visibility() -> void:
	var is_fp := (_camera_mode == CameraMode.FIRST_PERSON)
	if _weapon_vm != null:
		_weapon_vm.visible = is_fp
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.set_first_person_shadows_only(is_fp)


func _update_camera_rig(delta: float, is_ads: bool, snap: bool = false) -> void:
	if camera == null:
		return
	var active_w := _current_weapon()
	var ads_zoom_bonus := active_w.ads_zoom_bonus if active_w != null else 0.0
	var ads_speed_mult := active_w.ads_speed_mult if active_w != null else 1.0
	var target_dist := 0.0
	var target_offset := Vector3.ZERO
	var target_fov := (maxf(CAM_FP_ADS_FOV - ads_zoom_bonus, 24.0)) if is_ads else CAM_FP_FOV
	match _camera_mode:
		CameraMode.THIRD_PERSON_SHOULDER:
			if is_ads:
				target_dist = CAM_SHOULDER_ADS_DIST
				target_offset = Vector3(CAM_SHOULDER_ADS_OFFSET.x * _camera_shoulder_sign, CAM_SHOULDER_ADS_OFFSET.y, 0.0)
				target_fov = maxf(CAM_SHOULDER_ADS_FOV - ads_zoom_bonus, 24.0)
			else:
				target_dist = CAM_SHOULDER_DIST
				target_offset = Vector3(CAM_SHOULDER_OFFSET.x * _camera_shoulder_sign, CAM_SHOULDER_OFFSET.y, 0.0)
				target_fov = CAM_FP_FOV
		CameraMode.THIRD_PERSON_WIDE:
			target_dist = CAM_WIDE_DIST
			target_offset = Vector3(CAM_WIDE_OFFSET.x * _camera_shoulder_sign, CAM_WIDE_OFFSET.y, 0.0)
			target_fov = CAM_FP_FOV

	var mode_w := 1.0 if snap else (1.0 - exp(-CAM_MODE_SMOOTH * delta))
	var shoulder_w := 1.0 if snap else (1.0 - exp(-CAM_SHOULDER_SMOOTH * delta))
	var ads_w := 1.0 if snap else (1.0 - exp(-CAM_ADS_SMOOTH * ads_speed_mult * delta))
	var wall_recover_w := 1.0 if snap else (1.0 - exp(-CAM_WALL_RECOVER_SPEED * delta))

	_current_arm_length = lerpf(_current_arm_length, target_dist, ads_w if is_ads else mode_w)
	_current_cam_offset.x = lerpf(_current_cam_offset.x, target_offset.x, shoulder_w)
	_current_cam_offset.y = lerpf(_current_cam_offset.y, target_offset.y, mode_w)
	_current_cam_offset.z = lerpf(_current_cam_offset.z, target_offset.z, mode_w)
	if absf(_current_arm_length) < 0.004 and target_dist == 0.0:
		_current_arm_length = 0.0
	if _current_cam_offset.length_squared() < 0.000016 and target_offset == Vector3.ZERO:
		_current_cam_offset = Vector3.ZERO

	camera.fov = lerpf(camera.fov, target_fov + _fov_motion_offset + _fov_kick, ads_w)

	var safe_offset := _current_cam_offset
	var resolved_len := _current_arm_length
	var space: PhysicsDirectSpaceState3D = null
	if is_inside_tree() and get_world_3d() != null:
		space = get_world_3d().direct_space_state
	var col_mask := _spring_arm.collision_mask if _spring_arm != null else 1

	if head != null and space != null and is_inside_tree():
		# 1. Sweep lateral/vertical shoulder offset so the spring arm root never starts inside a side wall.
		if safe_offset.length_squared() > 0.0001:
			var head_pos := head.global_position
			var target_world := head.to_global(safe_offset)
			var sq := PhysicsRayQueryParameters3D.create(head_pos, target_world, col_mask)
			sq.exclude = [get_rid()]
			var s_hit := space.intersect_ray(sq)
			if not s_hit.is_empty():
				var dist_full := head_pos.distance_to(target_world)
				var dist_hit := head_pos.distance_to(s_hit.get("position") as Vector3)
				var safe_frac := clampf((dist_hit - CAM_MARGIN) / maxf(dist_full, 0.001), 0.0, 1.0)
				safe_offset *= safe_frac

		# 2. Sphere-cast backward boom along +Z matching SpringArm3D margin for wall pullback.
		if resolved_len > 0.01 and _cam_probe_shape != null:
			var arm_origin := head.to_global(safe_offset)
			var back_vec := head.global_transform.basis.z * resolved_len
			var sp := PhysicsShapeQueryParameters3D.new()
			sp.shape = _cam_probe_shape
			sp.transform = Transform3D(head.global_transform.basis, arm_origin)
			sp.motion = back_vec
			sp.collision_mask = col_mask
			sp.exclude = [get_rid()]
			var cast_res := space.cast_motion(sp)
			if cast_res.size() >= 1:
				var safe_t := clampf(float(cast_res[0]), 0.0, 1.0)
				resolved_len *= safe_t

	# Asymmetric damping: pull in immediately so camera never clips inside walls,
	# then smoothly spring back outward once clear of obstruction.
	if snap or resolved_len <= _effective_arm_length:
		_effective_arm_length = resolved_len
	else:
		_effective_arm_length = lerpf(_effective_arm_length, resolved_len, wall_recover_w)
	if snap or safe_offset.length_squared() <= _effective_cam_offset.length_squared():
		_effective_cam_offset = safe_offset
	else:
		_effective_cam_offset = _effective_cam_offset.lerp(safe_offset, wall_recover_w)

	if _spring_arm != null:
		_spring_arm.position = _effective_cam_offset
		_spring_arm.spring_length = _current_arm_length

	camera.position = _effective_cam_offset + Vector3(0.0, 0.0, _effective_arm_length)
	if interact_ray != null:
		interact_ray.target_position.z = -(BASE_INTERACT_RANGE + _effective_arm_length)


func _setup_shield_system() -> void:
	_shield_system = SHIELD_SYSTEM_SCRIPT.new() as Node3D
	_shield_system.name = "ShieldSystem"
	add_child(_shield_system)
	if _shield_system.has_method("bind_player"):
		_shield_system.call("bind_player", self, camera, health_component)


func _setup_overclock_targeting() -> void:
	if _overclock_targeting != null and is_instance_valid(_overclock_targeting):
		return
	_overclock_targeting = OVERCLOCK_TARGETING_SCRIPT.new() as Node
	_overclock_targeting.name = "OverclockTargeting"
	add_child(_overclock_targeting)
	_overclock_targeting.call("bind_player", self, camera)
	_overclock_targeting.connect("energy_changed", func(cur: float, max_v: float) -> void:
		if get_tree() != null:
			var hud_node := get_tree().get_first_node_in_group("combat_hud")
			if hud_node != null and hud_node.has_method("update_overclock_energy"):
				hud_node.call("update_overclock_energy", cur, max_v)
	)
	_overclock_target_ui = OVERCLOCK_TARGET_UI_SCRIPT.new() as CanvasLayer
	_overclock_target_ui.name = "OverclockTargetUI"
	add_child(_overclock_target_ui)
	_overclock_target_ui.call("bind_targeting", _overclock_targeting)


func is_overclock_active() -> bool:
	return _overclock_targeting != null and is_instance_valid(_overclock_targeting) and bool(_overclock_targeting.get("is_active"))


func equip_shield_core(core_id: String) -> void:
	if _shield_system != null and _shield_system.has_method("equip_core"):
		_shield_system.call("equip_core", core_id)


func add_ammo_to_active_weapon(amount: int) -> void:
	if amount <= 0 or _loadout.is_empty() or _active_slot >= _ammo_in_mag.size():
		return
	var weapon := _current_weapon()
	if weapon == null:
		return
	_ammo_in_mag[_active_slot] = mini(weapon.magazine_size + 12, _ammo_in_mag[_active_slot] + amount)
	_emit_loadout()


# ---------------------------------------------------------------------------
# Procedural 4-slot loadout (T03)
# ---------------------------------------------------------------------------

func _setup_loadout() -> void:
	_shot_rng.randomize()
	var starter_elements: Array[int] = [
		DamageTypes.Element.SHOCK,
		DamageTypes.Element.INCENDIARY,
		DamageTypes.Element.RADIATION,
		DamageTypes.Element.CORROSIVE,
	]
	_loadout.clear()
	_ammo_in_mag.clear()
	for i in range(LOADOUT_SIZE):
		var w := ProceduralWeaponGenerator.generate(_shot_rng)
		if w == null:
			w = ProceduralWeaponGenerator.generate()
		w.element = starter_elements[i]
		if w.magazine_size <= 0:
			w.magazine_size = 24
		_loadout.append(w)
		_ammo_in_mag.append(w.magazine_size)
	_active_slot = 0
	_reload_timer = -1.0
	_apply_active_weapon()
	_emit_loadout()


func get_loadout_snapshot() -> Array[Dictionary]:
	var snap: Array[Dictionary] = []
	for i in range(_loadout.size()):
		var w := _loadout[i]
		var elem_name := "KINETIC"
		var mod_tags: Array[String] = []
		var paint_id := ""
		if w != null:
			elem_name = w.get_element_display_name()
			mod_tags = w.get_installed_mod_tags()
			paint_id = w.paint_id
		snap.append({
			"name": w.display_name if w != null else "EMPTY",
			"element": elem_name,
			"ammo": _ammo_in_mag[i] if i < _ammo_in_mag.size() else 0,
			"reserve": (w.magazine_size * 4) if w != null else 0,
			"mod_tags": mod_tags,
			"paint_id": paint_id,
		})
	return snap


func get_equipped_weapons() -> Array[ProceduralWeaponData]:
	return _loadout


func get_active_weapon_heat_mult() -> float:
	var w := _current_weapon()
	return w.heat_gain_mult if w != null else 1.0


func refresh_active_weapon_visuals() -> void:
	_apply_active_weapon()
	_emit_loadout()


func get_active_slot() -> int:
	return _active_slot


func _current_weapon() -> ProceduralWeaponData:
	if _active_slot >= 0 and _active_slot < _loadout.size():
		return _loadout[_active_slot]
	return null


func _is_reloading() -> bool:
	return _reload_timer >= 0.0


func _tick_combat(delta: float) -> void:
	_fire_cd_timer = maxf(0.0, _fire_cd_timer - delta)
	if _temp_fire_rate_timer > 0.0:
		_temp_fire_rate_timer = maxf(0.0, _temp_fire_rate_timer - delta)
		if _temp_fire_rate_timer <= 0.0:
			_temp_fire_rate_bonus = 0.0
	if _reload_timer >= 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()


func apply_temp_fire_rate_buff(bonus_ratio: float, duration: float) -> void:
	_temp_fire_rate_bonus = maxf(_temp_fire_rate_bonus, bonus_ratio)
	_temp_fire_rate_timer = maxf(_temp_fire_rate_timer, duration)


func _try_fire() -> void:
	var weapon := _current_weapon()
	if weapon == null or _is_reloading() or _fire_cd_timer > 0.0:
		return
	if _ammo_in_mag[_active_slot] <= 0:
		SignalBus.ai_log_message.emit("[OVERRIDE] Magazine dry. Press R to reload.")
		_fire_cd_timer = 0.2
		return
	_fire_cd_timer = 1.0 / maxf(weapon.fire_rate * (1.0 + _get_sidekick_perk_bonus("fire_rate_mult", 0.0) + _temp_fire_rate_bonus), 0.5)
	_ammo_in_mag[_active_slot] -= 1
	if _ammo_in_mag[_active_slot] > 0 and _ammo_in_mag[_active_slot] <= maxi(2, int(floor(float(weapon.magazine_size) * 0.2))):
		if _low_ammo_warned_slot != _active_slot and not weapon.personality_chip.is_empty():
			_low_ammo_warned_slot = _active_slot
			WeaponPersonalityScript.try_speak(get_tree(), weapon.personality_chip, "low_ammo")
	var profile := _get_weapon_recoil_profile(weapon)
	if _weapon_vm:
		_weapon_vm.fire(float(profile["vm_kick"]), _is_ads_active)
	if _body_visual:
		_body_visual.trigger_weapon_fire()
	_apply_shot_recoil(weapon)
	var hud_node := get_tree().get_first_node_in_group("combat_hud")
	if hud_node != null and hud_node.has_method("pulse_reticle"):
		hud_node.call("pulse_reticle", 0.35 * float(profile["vm_kick"]) * (0.65 if _is_ads_active else 1.0))
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		var receiver_mfg := str(weapon.get_part("receiver").get("manufacturer", ""))
		if not receiver_mfg.is_empty() and am.has_method("play_corp_weapon_fire"):
			am.call("play_corp_weapon_fire", receiver_mfg, int(weapon.element))
		elif am.has_method("play_weapon_fire"):
			am.call("play_weapon_fire", int(weapon.element))
	_spawn_muzzle_flash(weapon)
	_fire_hitscan(weapon)
	if _ammo_in_mag[_active_slot] == 0:
		_start_reload()
	else:
		_emit_loadout()


func _spawn_muzzle_flash(weapon: ProceduralWeaponData) -> void:
	if camera == null or get_tree() == null or get_tree().current_scene == null:
		return
	var elem_name := CombatVFX.element_name_from_index(int(weapon.element) if weapon != null else 0)
	var profile := _get_weapon_recoil_profile(weapon)
	var flash_pos := _get_muzzle_world_position()
	var fwd := -camera.global_transform.basis.z
	CombatVFX.spawn_muzzle_flash(
		get_tree().current_scene,
		flash_pos,
		fwd,
		elem_name,
		float(profile["flash_scale"]),
		0.055,
		true
	)


func _fire_hitscan(weapon: ProceduralWeaponData) -> void:
	if camera == null:
		return
	var origin := camera.global_position
	var mod_spread := weapon.spread_mult if weapon != null else 1.0
	var spread := deg_to_rad(HITSCAN_SPREAD_DEG * (0.52 if _is_ads_active else 1.0) * mod_spread)
	var jitter := Vector3(_shot_rng.randf_range(-spread, spread), _shot_rng.randf_range(-spread, spread), 0.0)
	var dir: Vector3 = (camera.global_transform.basis * (Vector3(0.0, 0.0, -1.0) + jitter)).normalized()
	var max_range := maxf(weapon.effective_range, 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var aim_point: Vector3 = hit.get("position") as Vector3 if not hit.is_empty() else (origin + dir * max_range)
	var elem_name := CombatVFX.element_name_from_index(int(weapon.element) if weapon != null else 0)
	var profile := _get_weapon_recoil_profile(weapon)
	if get_tree() != null and get_tree().current_scene != null:
		var muzzle_pos := _get_muzzle_world_position()
		CombatVFX.spawn_bullet_tracer(
			get_tree().current_scene,
			muzzle_pos,
			aim_point,
			elem_name,
			0.075,
			float(profile["tracer_thick"])
		)
	if hit.is_empty():
		_consecutive_misses += 1
		if _consecutive_misses >= 3 and not weapon.personality_chip.is_empty():
			_consecutive_misses = 0
			WeaponPersonalityScript.try_speak(get_tree(), weapon.personality_chip, "miss_streak")
		return
	var hit_normal: Vector3 = hit.get("normal") as Vector3 if hit.has("normal") else -dir
	var is_crit := _shot_rng.randf() < clampf(weapon.crit_chance + _get_sidekick_perk_bonus("crit_chance_add", 0.0), 0.0, 0.95)
	if is_crit and weapon.crit_refund_chance > 0.0 and _shot_rng.randf() < weapon.crit_refund_chance:
		_ammo_in_mag[_active_slot] = mini(weapon.magazine_size, _ammo_in_mag[_active_slot] + 1)
	var hit_enemy := _apply_hitscan_damage(hit.get("collider") as Node, weapon, is_crit, aim_point, hit_normal, dir)
	if not hit_enemy and get_tree() != null and get_tree().current_scene != null:
		CombatVFX.spawn_hit_sparks(get_tree().current_scene, aim_point, hit_normal, elem_name, false)
		CombatVFX.spawn_impact_puff(get_tree().current_scene, aim_point, hit_normal, elem_name)
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_hit_impact"):
			am.call("play_hit_impact", int(weapon.element), false)


func _get_skill_bonus(stat_key: String, default_val: float) -> float:
	if get_tree() == null or get_tree().current_scene == null:
		return default_val
	var st := get_tree().current_scene.get_node_or_null("SkillTree")
	if st != null and st.has_method("get_bonuses"):
		var b: Dictionary = st.call("get_bonuses")
		return float(b.get(stat_key, default_val))
	return default_val


func _get_sidekick_perk_bonus(stat_key: String, default_val: float = 0.0) -> float:
	if get_tree() == null:
		return default_val
	var sk := get_tree().get_first_node_in_group("sidekick")
	if sk != null and sk.has_method("get_perk_bonus"):
		return float(sk.call("get_perk_bonus", stat_key, default_val))
	return default_val


func _apply_hitscan_damage(target: Node, weapon: ProceduralWeaponData, is_crit: bool, hit_pos: Vector3, hit_normal: Vector3 = Vector3.UP, shot_dir: Vector3 = Vector3.FORWARD) -> bool:
	var dmg_mult := _get_skill_bonus("damage_mult", 1.0) * (1.0 + _get_sidekick_perk_bonus("damage_mult", 0.0))
	if _shield_system != null and _shield_system.has_method("process_outgoing_shot_multiplier"):
		dmg_mult *= float(_shield_system.call("process_outgoing_shot_multiplier"))
	var crit_mult := CRIT_MULTIPLIER + (weapon.crit_damage_bonus if weapon != null else 0.0) + _get_skill_bonus("crit_mult_add", 0.0) + _get_sidekick_perk_bonus("crit_mult_add", 0.0)
	var amount := weapon.damage * dmg_mult * (crit_mult if is_crit else 1.0)
	var elem_name := CombatVFX.element_name_from_index(int(weapon.element))
	var node := target
	while node != null:
		if node.has_method("receive_hit"):
			_consecutive_misses = 0
			var hc_target: Variant = node.get("health")
			if hc_target is Node:
				if float((hc_target as Node).get("current_armor")) > 0.0:
					amount *= (1.0 + _get_sidekick_perk_bonus("armor_shred", 0.0))
				if float((hc_target as Node).get("current_shield")) > 0.0:
					amount *= (1.0 + _get_sidekick_perk_bonus("shield_shred", 0.0))
			if bool(node.get_meta("disco_vuln", false)):
				is_crit = true
				amount *= 2.0
			if not weapon.mutator_id.is_empty() and node is Node3D and node != self:
				var mut_scale := 2.2 if weapon.mutator_id == "cranial_inflation" else 0.55
				WackyGadgetsScript.apply_head_scale_mutator(node as Node3D, mut_scale, true)
			var was_dead := bool(node.get("_dead")) if node.get("_dead") != null else false
			var is_boss := (bool(node.get("is_boss")) if node.get("is_boss") != null else false) or node.is_in_group("bosses")
			var hit_res: Variant = node.call("receive_hit", amount, weapon.element, is_crit, hit_pos)
			var is_dead_now := (bool(hit_res) if hit_res is bool else false) or (bool(node.get("_dead")) if node.get("_dead") != null else false)
			var killed := is_dead_now and not was_dead
			var is_boss_kill := killed and is_boss
			if get_tree() != null and get_tree().current_scene != null:
				CombatVFX.spawn_hit_sparks(get_tree().current_scene, hit_pos, hit_normal, elem_name, is_crit)
				CombatVFX.spawn_impact_puff(get_tree().current_scene, hit_pos, hit_normal, elem_name)
			if node is CharacterBody3D and node != self and not is_dead_now:
				var kb_base := 3.6 if is_crit else 1.8
				var kb_mult := 1.0 + _get_sidekick_perk_bonus("knockback_mult", 0.0) * 1.8
				if is_boss:
					kb_base *= 0.18
				var push := Vector3(shot_dir.x, 0.0, shot_dir.z)
				if push.length_squared() < 0.001:
					push = (node as Node3D).global_position - global_position
					push.y = 0.0
				if push.length_squared() > 0.001:
					(node as CharacterBody3D).velocity += push.normalized() * kb_base * kb_mult
			if is_crit and get_tree() != null:
				var codex := get_tree().get_first_node_in_group("codex_achievements")
				if codex != null and codex.has_method("record_crit_damage"):
					codex.call("record_crit_damage", amount)
			if is_crit and killed and not weapon.personality_chip.is_empty():
				WeaponPersonalityScript.try_speak(get_tree(), weapon.personality_chip, "crit_kill")
			if (is_crit and killed) or is_boss_kill:
				CombatVFX.trigger_hitstop(get_tree(), 0.035, 0.25)
			var stagger_chance := _get_sidekick_perk_bonus("sonic_stagger_chance", 0.0)
			if stagger_chance > 0.0 and node.get("_stun_timer") != null and _shot_rng.randf() < stagger_chance:
				node.set("_stun_timer", maxf(float(node.get("_stun_timer")), 1.2))
			var chain_chance := _get_sidekick_perk_bonus("chain_lightning_chance", 0.0)
			if chain_chance > 0.0 and node is Node3D and _shot_rng.randf() < chain_chance:
				_trigger_sidekick_chain_shock(node as Node3D, amount * 0.45)
			var am := get_node_or_null("/root/AudioManager")
			if am != null:
				if am.has_method("play_hit_impact"):
					am.call("play_hit_impact", int(weapon.element), is_crit)
				if am.has_method("play_hitmarker"):
					am.call("play_hitmarker", is_crit, killed)
			var hud_node := get_tree().get_first_node_in_group("combat_hud")
			if hud_node != null:
				if hud_node.has_method("show_hitmarker"):
					hud_node.call("show_hitmarker", is_crit, elem_name, killed, is_boss_kill)
				if hud_node.has_method("pulse_reticle"):
					hud_node.call("pulse_reticle", 0.95 if (is_crit or killed) else 0.45)
				if hud_node.has_method("show_target_gauge"):
					hud_node.call("show_target_gauge", node)
			return true
		node = node.get_parent()
	return false


func _trigger_sidekick_chain_shock(origin_enemy: Node3D, arc_damage: float) -> void:
	if origin_enemy == null or not is_instance_valid(origin_enemy) or get_tree() == null:
		return
	var origin_pos := origin_enemy.global_position
	var chained := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if chained >= 2 or not (n is Node3D) or not is_instance_valid(n):
			continue
		var other := n as Node3D
		if other == origin_enemy or other == self or other.is_in_group("allies"):
			continue
		if other.get("_dead") != null and bool(other.get("_dead")):
			continue
		if other.global_position.distance_to(origin_pos) <= 9.0 and other.has_method("receive_hit"):
			other.call("receive_hit", arc_damage, DamageTypes.Element.SHOCK, false, other.global_position + Vector3(0.0, 0.8, 0.0))
			chained += 1


func _start_reload() -> void:
	var weapon := _current_weapon()
	if weapon == null or _is_reloading():
		return
	if _ammo_in_mag[_active_slot] >= weapon.magazine_size:
		return
	_reload_timer = maxf(weapon.reload_time * _get_skill_bonus("reload_mult", 1.0) * maxf(0.4, 1.0 + _get_sidekick_perk_bonus("reload_mult", 0.0)), 0.1)
	if not weapon.personality_chip.is_empty():
		WeaponPersonalityScript.try_speak(get_tree(), weapon.personality_chip, "reload")
	if _weapon_vm:
		_weapon_vm.set_reloading(true)
	SignalBus.ai_log_message.emit("[OVERRIDE] Reloading %s ..." % weapon.display_name)
	_emit_loadout()


func _finish_reload() -> void:
	var weapon := _current_weapon()
	_reload_timer = -1.0
	if weapon == null:
		return
	_ammo_in_mag[_active_slot] = weapon.magazine_size
	_low_ammo_warned_slot = -1
	if _weapon_vm:
		_weapon_vm.set_reloading(false)
	_emit_loadout()


func _cycle_slot(direction: int = 1) -> void:
	if _loadout.is_empty():
		return
	if _is_reloading():
		# Swapping weapons cancels the in-flight reload without refilling.
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_active_slot = (_active_slot + direction) % _loadout.size()
	if _active_slot < 0:
		_active_slot += _loadout.size()
	_apply_active_weapon()
	SignalBus.ai_log_message.emit("[OVERRIDE] Equipping %s" % _current_weapon().display_name)
	_emit_loadout()


func _select_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _loadout.size() or slot_idx == _active_slot:
		return
	if _is_reloading():
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_active_slot = slot_idx
	_apply_active_weapon()
	SignalBus.ai_log_message.emit("[OVERRIDE] Equipping %s" % _current_weapon().display_name)
	_emit_loadout()


func _is_any_overlay_open() -> bool:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("is_overlay_open"):
		return bool(scene.call("is_overlay_open"))
	if get_parent() != null and get_parent().has_method("is_overlay_open"):
		return bool(get_parent().call("is_overlay_open"))
	return false


func _apply_active_weapon() -> void:
	_fire_cd_timer = 0.0
	var active_wpn := _current_weapon()
	if _weapon_vm:
		_weapon_vm.set_weapon(active_wpn)
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.set_weapon_data(active_wpn)


func _emit_loadout() -> void:
	var names: Array[String] = []
	for weapon in _loadout:
		names.append(weapon.display_name)
	var weapon := _current_weapon()
	var element_name := "KINETIC"
	if weapon != null and weapon.element >= 0 and weapon.element < ProceduralWeaponData.ELEMENT_NAMES.size():
		element_name = ProceduralWeaponData.ELEMENT_NAMES[weapon.element]
	SignalBus.weapon_loadout_changed.emit(
		names,
		_active_slot,
		_ammo_in_mag[_active_slot] if not _ammo_in_mag.is_empty() else 0,
		weapon.magazine_size if weapon != null else 0,
		_is_reloading(),
		weapon.display_name if weapon != null else "",
		ProceduralWeaponData.rarity_name(weapon.rarity) if weapon != null else "",
		element_name
	)


func _unhandled_input(event: InputEvent) -> void:
	if is_overclock_active():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _is_any_overlay_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))
		if _weapon_vm:
			_weapon_vm.add_sway(event.relative)

	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F7:
		if _outline_quad:
			_outline_quad.visible = not _outline_quad.visible
			SignalBus.ai_log_message.emit("[OVERRIDE] Ink outline pass: %s" % ("ON" if _outline_quad.visible else "OFF"))

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or GamepadInputManagerScript.is_gamepad_active():
		if event.is_action_pressed("reload") and not _is_any_overlay_open():
			_start_reload()

	var overlay_open: bool = _is_any_overlay_open()
	var is_key_press: bool = event is InputEventKey and bool((event as InputEventKey).pressed) and not bool((event as InputEventKey).echo)
	var key_code: int = 0
	if is_key_press:
		var ke := event as InputEventKey
		key_code = ke.keycode if ke.keycode != 0 else ke.physical_keycode

	var air_targeting := false
	if get_tree() != null:
		var air_mgr := get_tree().get_first_node_in_group("air_support_manager")
		if air_mgr != null and air_mgr.has_method("is_targeting"):
			air_targeting = bool(air_mgr.call("is_targeting"))
	if not overlay_open and not air_targeting:
		if event.is_action_pressed("weapon_wheel") or event.is_action_pressed("gamepad_cycle_weapon") or key_code == KEY_TAB:
			_cycle_slot(1)
		elif key_code >= KEY_1 and key_code <= KEY_4:
			_select_slot(key_code - KEY_1)

	# Context-smart Gamepad [X]: interact/hijack if a prompt is active, else reload.
	if not overlay_open and event.is_action_pressed("gamepad_interact_reload"):
		if _current_interactable != null and _current_interactable.has_method("interact"):
			var g_res: Variant = _current_interactable.interact(self)
			var g_msg: String = str(g_res) if g_res != null else ""
			interaction_triggered.emit(_current_interactable, g_msg)
			if not g_msg.is_empty():
				SignalBus.ai_log_message.emit(g_msg)
			_refresh_prompt()
		else:
			_start_reload()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	# Gamepad [B]: toggle Holo-Shield on foot when no overlay is open.
	if not overlay_open and event.is_action_pressed("gamepad_holo_cancel"):
		if _shield_system != null and _shield_system.has_method("toggle_holo_shield"):
			_shield_system.call("toggle_holo_shield")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	# Gamepad [RB]: throw active gadget.
	if not overlay_open and event.is_action_pressed("gamepad_throw_gadget"):
		if get_tree() != null:
			var wg := get_tree().get_first_node_in_group("wacky_gadgets")
			if wg != null and wg.has_method("throw_active_gadget"):
				wg.call("throw_active_gadget")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if (event.is_action_pressed("interact") or key_code == KEY_E) and not overlay_open and _current_interactable != null:
		if _current_interactable.has_method("interact"):
			var res: Variant = _current_interactable.interact(self)
			var result_msg: String = str(res) if res != null else ""
			interaction_triggered.emit(_current_interactable, result_msg)
			if not result_msg.is_empty():
				SignalBus.ai_log_message.emit(result_msg)
			_refresh_prompt()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()

	if not overlay_open and (event.is_action_pressed("toggle_camera_view") or key_code == KEY_F4):
		cycle_camera_mode()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if not overlay_open and (event.is_action_pressed("swap_camera_shoulder") or key_code == KEY_F6):
		var in_tp := (_camera_mode != CameraMode.FIRST_PERSON)
		toggle_camera_shoulder()
		if in_tp and get_viewport() != null:
			get_viewport().set_input_as_handled()
			return

	if not overlay_open and (event.is_action_pressed("summon_vehicle") or key_code == KEY_V):
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		if cur_scene == null or str(cur_scene.get("_active_mode")) != "tactical_siege":
			summon_vehicle(_selected_vehicle_type)

	if not overlay_open and key_code == KEY_G:
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("toggle_vehicle_selector"):
			scene.call("toggle_vehicle_selector")
		else:
			cycle_and_summon_vehicle()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if not overlay_open and key_code == KEY_X:
		if _shield_system != null and _shield_system.has_method("toggle_holo_shield"):
			_shield_system.call("toggle_holo_shield")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("grapple") and _grapple_cd_timer <= 0.0:
		_try_grapple()

	if event.is_action_pressed("ordnance") and key_code != KEY_G and _ordnance_cd_timer <= 0.0:
		_ordnance_cd_timer = ordnance_cooldown
		SignalBus.ai_log_message.emit("[OVERRIDE] Ordnance stub triggered. Pretend something exploded expensively.")

	if event.is_action_pressed("repkit") and _repkit_cd_timer <= 0.0:
		_repkit_cd_timer = repkit_cooldown
		if health_component:
			health_component.current_health = minf(health_component.max_health, health_component.current_health + health_component.max_health * 0.4)
			_on_vitals_changed(0.0, 0.0)
		SignalBus.ai_log_message.emit("[OVERRIDE] Repkit injected. Chassis integrity reluctantly restored.")


## Resolves the hub_id for the active state; returns "" when none can be
## determined so boundary work is skipped (interior scenes, cutscenes).
func _resolve_boundary_hub_id() -> String:
	var tree := get_tree()
	if tree == null:
		return ""
	var scene: Node = tree.current_scene
	if scene != null and "_active_hub_id" in scene:
		var hub_id := str(scene.get("_active_hub_id"))
		if not hub_id.is_empty():
			return USWorldMap.resolve_hub_id(hub_id)
	var sm: Node = tree.get_root().get_node_or_null("SaveManager")
	if sm != null and "current_hub_id" in sm:
		var hub_id := str(sm.get("current_hub_id"))
		if not hub_id.is_empty():
			return USWorldMap.resolve_hub_id(hub_id)
	return ""


## Soft world/state boundary: gently clamps the player (and their summoned
## ride) back inside the active state's state_outline footprint and warns via
## the combat HUD toast. Runs at the top of _physics_process so it also covers
## the grapple/ladder/overclock early-return paths without fighting them.
func _apply_soft_state_boundary(delta: float) -> void:
	var hub_id := _resolve_boundary_hub_id()
	if hub_id.is_empty() or not USWorldMap.state_has_footprint(hub_id):
		return
	var result := USWorldMap.evaluate_state_boundary(
		hub_id, Vector2(global_position.x, global_position.z), delta)
	if not bool(result.get("active", false)):
		return
	var correction: Vector2 = result.get("correction_xz", Vector2.ZERO)
	if correction != Vector2.ZERO:
		global_position += Vector3(correction.x, 0.0, correction.y)
		_cancel_outward_velocity(self, result.get("outward_xz", Vector2.ZERO))
	var ride := _spawned_bike
	if ride != null and is_instance_valid(ride):
		var ride_pos: Vector3 = (ride as Node3D).global_position
		var ride_result := USWorldMap.evaluate_state_boundary(
			hub_id, Vector2(ride_pos.x, ride_pos.z), delta)
		if bool(ride_result.get("active", false)):
			var ride_correction: Vector2 = ride_result.get("correction_xz", Vector2.ZERO)
			if ride_correction != Vector2.ZERO:
				(ride as Node3D).global_position += Vector3(ride_correction.x, 0.0, ride_correction.y)
				_cancel_outward_velocity(ride, ride_result.get("outward_xz", Vector2.ZERO))
	if float(result.get("outside_dist", 0.0)) >= USWorldMap.SOFT_BOUNDARY_WARN_MARGIN:
		var now_ms := Time.get_ticks_msec()
		if now_ms - _boundary_last_warn_ms >= USWorldMap.SOFT_BOUNDARY_WARN_COOLDOWN_MS:
			_boundary_last_warn_ms = now_ms
			_show_boundary_toast(hub_id)


func _show_boundary_toast(hub_id: String) -> void:
	var label := USWorldMap.get_state_code(hub_id)
	if label.is_empty():
		label = hub_id
	var tree := get_tree()
	if tree == null:
		return
	var sm: Node = tree.get_root().get_node_or_null("SaveManager")
	if sm != null and sm.has_method("get_state_display_name"):
		var display_name := str(sm.call("get_state_display_name", hub_id))
		if not display_name.is_empty():
			label = display_name
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "State boundary — you're drifting outside %s." % label, 3.0)


## Removes the component of a body's velocity pointing outward from the state.
func _cancel_outward_velocity(body: Node, outward: Vector2) -> void:
	if body == null or outward == Vector2.ZERO or not ("velocity" in body):
		return
	var v: Vector3 = body.get("velocity")
	var o := Vector3(outward.x, 0.0, outward.y)
	var outward_speed := v.dot(o)
	if outward_speed > 0.0:
		body.set("velocity", v - o * outward_speed)


func _physics_process(delta: float) -> void:
	_apply_soft_state_boundary(delta)
	var cd_mult := maxf(0.1, float(get_meta("cooldown_speed_mult", 1.0)))
	_spawn_invuln_timer = maxf(0.0, _spawn_invuln_timer - delta)
	_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta * cd_mult)
	_grapple_cd_timer = maxf(0.0, _grapple_cd_timer - delta * cd_mult)
	_ordnance_cd_timer = maxf(0.0, _ordnance_cd_timer - delta * cd_mult)
	_repkit_cd_timer = maxf(0.0, _repkit_cd_timer - delta * cd_mult)
	_slide_cd_timer = maxf(0.0, _slide_cd_timer - delta * cd_mult)
	_slam_cd_timer = maxf(0.0, _slam_cd_timer - delta * cd_mult)
	_ladder_regrab_timer = maxf(0.0, _ladder_regrab_timer - delta)
	_wall_reattach_timer = maxf(0.0, _wall_reattach_timer - delta)
	_double_jump_burst_timer = maxf(0.0, _double_jump_burst_timer - delta)
	_just_jumped_frame = false
	_just_double_jumped_frame = false
	_last_landing_impact = 0.0
	_tick_landing_dip_spring(delta)
	var crouch_pressed := _is_crouch_input_pressed()
	var crouch_just_pressed := crouch_pressed and not _was_crouch_pressed
	_was_crouch_pressed = crouch_pressed
	_tick_combat(delta)
	# Ground-Slam safety: cancel a dive if movement state changed underneath us
	# (early-return paths like grapple/ladder/overclock never reach the landing check).
	if _is_slamming and (_is_grappling or _is_climbing_ladder or _is_mantling or is_overclock_active()):
		_is_slamming = false
		_slam_air_timer = 0.0
	var air_targeting := false
	if get_tree() != null:
		var air_mgr := get_tree().get_first_node_in_group("air_support_manager")
		if air_mgr != null and air_mgr.has_method("is_targeting"):
			air_targeting = bool(air_mgr.call("is_targeting"))
	var overlay_now := _is_any_overlay_open()
	if overlay_now:
		if _overclock_targeting != null and is_instance_valid(_overclock_targeting) and bool(_overclock_targeting.get("is_active")):
			_overclock_targeting.call("cancel_lock")
		CombatVFX.restore_time_scale()
	if is_overclock_active():
		return
	var radial_wheel := get_tree().get_first_node_in_group("radial_wheel_ui") if get_tree() != null else null
	var radial_open := radial_wheel != null and bool(radial_wheel.get("is_open"))
	var input_active := not overlay_now and not radial_open and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or GamepadInputManagerScript.is_gamepad_active())
	var is_ads := not air_targeting and input_active and Input.is_action_pressed("alt_fire")
	var is_firing := not air_targeting and input_active and Input.is_action_pressed("fire")
	_is_ads_active = is_ads
	if input_active:
		_process_gamepad_look_and_aim_assist(delta, is_ads, is_firing)
	_tick_camera_recoil_and_fov(delta, is_ads)
	_update_camera_rig(delta, is_ads, false)
	if is_firing:
		_try_fire()
	if is_on_floor():
		if not _prev_on_floor and _prev_vertical_vel < -2.2:
			_last_landing_impact = clampf(-_prev_vertical_vel / 16.0, 0.12, 1.35)
			_landing_dip_vel -= _last_landing_impact * 2.6
			if _weapon_vm != null and is_instance_valid(_weapon_vm) and _weapon_vm.has_method("trigger_landing_impact"):
				_weapon_vm.call("trigger_landing_impact", _last_landing_impact)
		if _player_airtime_sec >= 0.45 and get_tree() != null:
			var codex_air := get_tree().get_first_node_in_group("codex_achievements")
			if codex_air != null and codex_air.has_method("record_vehicle_airtime"):
				codex_air.call("record_vehicle_airtime", _player_airtime_sec)
		_player_airtime_sec = 0.0
		_is_wall_running = false
	else:
		_player_airtime_sec += delta
	_prev_on_floor = is_on_floor()
	_prev_vertical_vel = velocity.y
	_emit_cooldowns()

	if _is_grappling:
		if _is_sliding:
			_end_slide(true)
		_is_wall_running = false
		var to_target := _grapple_target - global_position
		if to_target.length() < 2.5 or Input.is_action_just_pressed("ui_accept"):
			_is_grappling = false
			velocity.y = maxf(velocity.y, jump_velocity * 0.85)
			_air_momentum_speed = maxf(_air_momentum_speed, Vector2(velocity.x, velocity.z).length())
		else:
			velocity = to_target.normalized() * grapple_speed
		_update_camera_posture(delta, _base_head_y + _landing_dip, 0.0)
		move_and_slide()
		_update_body_visual_motion(delta, is_ads, crouch_pressed, false)
		_check_interactable()
		return

	if _is_mantling:
		_is_wall_running = false
		_process_mantle(delta)
		_update_body_visual_motion(delta, is_ads, crouch_pressed, false)
		_check_interactable()
		return

	var ladder_area := _find_overlapping_ladder()
	if not _is_climbing_ladder and _ladder_regrab_timer <= 0.0 and ladder_area != null:
		var wants_climb_up := Input.is_action_pressed("move_forward")
		var wants_climb_down := Input.is_action_pressed("move_back") and not is_on_floor()
		if wants_climb_up or wants_climb_down:
			if _is_sliding:
				_end_slide(true)
			_is_wall_running = false
			_slide_carry_vel = Vector3.ZERO
			_air_momentum_speed = 0.0
			_is_climbing_ladder = true

	if _is_climbing_ladder:
		if ladder_area == null:
			_is_climbing_ladder = false
			if _last_climb_dir > 0.0:
				var vault_fwd := -transform.basis.z
				vault_fwd.y = 0.0
				vault_fwd = vault_fwd.normalized() if vault_fwd.length_squared() > 0.001 else Vector3.FORWARD
				velocity = vault_fwd * 4.0 + Vector3(0.0, 3.8, 0.0)
				_jumps_left = max_jumps
		else:
			_process_ladder_climb(ladder_area, delta)
			_update_body_visual_motion(delta, is_ads, crouch_pressed, false)
			_check_interactable()
			return

	# Ground-Slam trigger: Ctrl/C while airborne above a safe height (takes priority over slide)
	if (
		crouch_just_pressed
		and input_active
		and not _is_slamming
		and not _is_sliding
		and not _is_mantling
		and not _is_climbing_ladder
		and not _is_grappling
		and not _is_wall_running
		and _slam_cd_timer <= 0.0
		and not is_on_floor()
		and _measure_air_height() >= slam_min_air_height
	):
		_start_ground_slam()

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var move_mult := _get_skill_bonus("move_speed_mult", 1.0) * (1.0 + _get_sidekick_perk_bonus("move_speed_mult", 0.0))
	var base_target_speed := (sprint_speed if Input.is_action_pressed("sprint") else walk_speed) * move_mult

	var is_gliding := false
	var on_floor_now := is_on_floor()
	var launched_slide := false
	if (
		crouch_just_pressed
		and not _is_sliding
		and _slide_cd_timer <= 0.0
		and on_floor_now
		and Input.is_action_pressed("sprint")
		and not _is_any_overlay_open()
		and _dash_timer <= 0.0
	):
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		if direction.length_squared() > 0.001 or horiz_speed > walk_speed * 0.85:
			_start_slide(direction, input_dir)
			launched_slide = true

	if on_floor_now:
		_jumps_left = max_jumps
		_is_wall_running = false
		_wall_run_timer = 0.0
		if _slide_carry_vel.length_squared() > 0.01 and not _is_sliding:
			_slide_carry_vel = _slide_carry_vel.move_toward(Vector3.ZERO, air_momentum_land_decay * delta)
		if _air_momentum_speed > base_target_speed and not _is_sliding:
			_air_momentum_speed = move_toward(_air_momentum_speed, base_target_speed, air_momentum_land_decay * delta)
		elif not _is_sliding:
			_air_momentum_speed = 0.0
	else:
		# Probe runnable left/right vertical walls when airborne & moving forward
		var wants_wall_run := input_dir.y < -0.1 or Vector2(velocity.x, velocity.z).length() >= wall_min_speed
		var wall_info := _detect_runnable_wall() if (wants_wall_run and not _is_sliding and _dash_timer <= 0.0) else {}
		if not wall_info.is_empty():
			_is_wall_running = true
			_wall_normal = wall_info["normal"] as Vector3
			_wall_side = float(wall_info["side"])
			_wall_run_timer += delta
			_jumps_left = maxi(_jumps_left, 1)
			# Cap downward velocity near 0 for a crisp gentle arc along the wall
			if velocity.y < -0.35:
				velocity.y = move_toward(velocity.y, -0.25, 28.0 * delta)
			else:
				velocity.y = maxf(velocity.y - 3.6 * delta, -0.35)
		else:
			if _is_wall_running:
				_is_wall_running = false
				_wall_run_timer = 0.0
			var grav_mult := clampf(float(get_meta("gravity_scale_mult", 1.0)), 0.1, 3.0)
			velocity += get_gravity() * grav_mult * delta
			# Glide-pack: hold Jump while falling to slow descent
			var eff_glide_fall := glide_max_fall_speed * maxf(0.45, 1.0 - _get_sidekick_perk_bonus("jump_boost", 0.0))
			if Input.is_action_pressed("ui_accept") and velocity.y < -eff_glide_fall:
				velocity.y = move_toward(velocity.y, -eff_glide_fall, 22.0 * delta)
				is_gliding = true

	var jumped_out_of_slide := false
	var jump_boost_mult := 1.0 + _get_sidekick_perk_bonus("jump_boost", 0.0)
	if Input.is_action_just_pressed("ui_accept"):
		if _is_wall_running:
			# Crisp Wall-Kick: upward pop + outward impulse + forward boost + air-jump refresh
			var wall_fwd := _get_wall_tangent(_wall_normal)
			var cur_h := Vector2(velocity.x, velocity.z).length()
			var kick_fwd_speed := maxf(cur_h, wall_run_speed) + wall_kick_forward_boost
			var kick_vel := wall_fwd * kick_fwd_speed + _wall_normal * wall_kick_out_speed
			velocity.x = kick_vel.x
			velocity.z = kick_vel.z
			velocity.y = jump_velocity * wall_kick_up_mult * jump_boost_mult
			_air_momentum_speed = maxf(_air_momentum_speed, Vector2(kick_vel.x, kick_vel.z).length())
			_slide_carry_vel = Vector3(kick_vel.x, 0.0, kick_vel.z)
			_last_wall_normal = _wall_normal
			_wall_reattach_timer = wall_reattach_cooldown
			_is_wall_running = false
			_wall_run_timer = 0.0
			_jumps_left = maxi(1, max_jumps - 1)
			_just_jumped_frame = true
			_double_jump_burst_timer = 0.22
		elif _jumps_left > 0:
			var is_air_jump := (not on_floor_now) and (not _is_sliding)
			if _is_sliding:
				var carry_speed := maxf(Vector2(velocity.x, velocity.z).length(), sprint_speed) * slide_jump_forward_boost
				_slide_carry_vel = _slide_dir * carry_speed
				_air_momentum_speed = maxf(_air_momentum_speed, carry_speed)
				_end_slide(true)
				jumped_out_of_slide = true
			if is_air_jump:
				# Snappy double-jump jet-boost impulse + slight forward surge
				velocity.y = maxf(velocity.y * 0.15, 0.0) + jump_velocity * 1.12 * jump_boost_mult
				var surge_dir := direction if direction.length_squared() > 0.001 else (-transform.basis.z)
				surge_dir.y = 0.0
				surge_dir = surge_dir.normalized() if surge_dir.length_squared() > 0.001 else Vector3.FORWARD
				var boosted_h := Vector3(velocity.x, 0.0, velocity.z) + surge_dir * double_jump_forward_surge
				velocity.x = boosted_h.x
				velocity.z = boosted_h.z
				_air_momentum_speed = maxf(_air_momentum_speed, boosted_h.length())
				_slide_carry_vel = Vector3(boosted_h.x, 0.0, boosted_h.z)
				_double_jump_burst_timer = 0.30
				_just_double_jumped_frame = true
			else:
				velocity.y = jump_velocity * jump_boost_mult
				_air_momentum_speed = maxf(_air_momentum_speed, Vector2(velocity.x, velocity.z).length())
			_just_jumped_frame = true
			_jumps_left -= 1

	# Ledge-Mantle: airborne or pressing Jump facing a climbable obstacle/roof/rock up to ~2.0m above feet
	if not _is_sliding and not _is_wall_running and not _is_slamming and (not on_floor_now or Input.is_action_pressed("ui_accept")) and (input_dir.y < -0.1 or Input.is_action_pressed("ui_accept")):
		if _try_start_ledge_mantle():
			_check_interactable()
			return

	if _is_sliding:
		_process_slide(delta)
		move_and_slide()
		_update_viewmodel_motion(input_dir.x, is_ads)
		_update_body_visual_motion(delta, is_ads, crouch_pressed, false)
		_check_interactable()
		return

	if not launched_slide and Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0:
		_dash_dir = direction if direction != Vector3.ZERO else -transform.basis.z
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown * maxf(0.4, 1.0 - _get_sidekick_perk_bonus("dash_cdr", 0.0))
		_is_wall_running = false
		_slide_carry_vel = Vector3.ZERO
		_air_momentum_speed = dash_speed * 0.78
		SignalBus.ai_log_message.emit("[OVERRIDE] Vector dash engaged. Warranty voided.")

	var target_head_y := _base_head_y + _landing_dip
	var target_cam_roll := deg_to_rad(-input_dir.x * strafe_camera_roll_deg)

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_dir.x * dash_speed
		velocity.z = _dash_dir.z * dash_speed
		target_cam_roll = deg_to_rad(-input_dir.x * strafe_camera_roll_deg * 1.4)
	elif _is_wall_running:
		var wall_tangent := _get_wall_tangent(_wall_normal)
		var target_wall_spd := maxf(wall_run_speed * move_mult, Vector2(velocity.x, velocity.z).length())
		var hug_vec := -_wall_normal * 1.35
		velocity.x = wall_tangent.x * target_wall_spd + hug_vec.x
		velocity.z = wall_tangent.z * target_wall_spd + hug_vec.z
		_air_momentum_speed = maxf(_air_momentum_speed, target_wall_spd)
		_wall_bob_phase += delta * 14.0
		target_head_y += sin(_wall_bob_phase) * wall_bob_amp
		target_cam_roll = deg_to_rad(_wall_side * wall_run_camera_roll_deg)
	elif jumped_out_of_slide or not on_floor_now:
		# Momentum-preserving airborne steering: A/D strafing arcs velocity smoothly without killing forward speed
		var cur_h_vec := Vector3(velocity.x, 0.0, velocity.z)
		var cur_h_spd := cur_h_vec.length()
		var keep_spd := maxf(cur_h_spd, maxf(_air_momentum_speed, _slide_carry_vel.length()))
		if direction.length_squared() > 0.001:
			var steer_target_spd := maxf(keep_spd, base_target_speed)
			if cur_h_spd > 0.35:
				var cur_dir := cur_h_vec / cur_h_spd
				var arced_dir := cur_dir.lerp(direction, clampf(delta * air_strafe_steer_rate, 0.0, 1.0)).normalized()
				var new_h := arced_dir * steer_target_spd
				velocity.x = new_h.x
				velocity.z = new_h.z
				_slide_carry_vel = new_h
				_air_momentum_speed = steer_target_spd
			else:
				var start_h := direction * base_target_speed
				velocity.x = start_h.x
				velocity.z = start_h.z
				_slide_carry_vel = start_h
				_air_momentum_speed = base_target_speed
		elif cur_h_spd > 0.01:
			_slide_carry_vel = cur_h_vec
			_air_momentum_speed = cur_h_spd
	else:
		var eff_speed := base_target_speed
		if _air_momentum_speed > eff_speed:
			eff_speed = _air_momentum_speed
		if direction:
			velocity.x = direction.x * eff_speed
			velocity.z = direction.z * eff_speed
			var is_sprinting_now := Input.is_action_pressed("sprint")
			var bob_freq := 13.8 if is_sprinting_now else 9.2
			var bob_amp := (head_bob_sprint_amp if is_sprinting_now else head_bob_walk_amp) * (0.28 if is_ads else 1.0)
			_head_bob_phase += delta * bob_freq * clampf(eff_speed / maxf(sprint_speed if is_sprinting_now else walk_speed, 1.0), 0.65, 1.35)
			_head_bob_offset = sin(_head_bob_phase) * bob_amp
		else:
			velocity.x = move_toward(velocity.x, 0.0, eff_speed)
			velocity.z = move_toward(velocity.z, 0.0, eff_speed)
			_head_bob_offset = lerpf(_head_bob_offset, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		target_head_y += _head_bob_offset

	if _is_slamming:
		_slam_air_timer += delta
		var slam_horiz := Vector3(velocity.x, 0.0, velocity.z)
		var slam_horiz_cap := maxf(sprint_speed, slam_horiz.length())
		slam_horiz = slam_horiz.limit_length(slam_horiz_cap)
		velocity.x = slam_horiz.x
		velocity.z = slam_horiz.z
		velocity.y = -slam_down_speed

	_update_camera_posture(delta, target_head_y, target_cam_roll)
	move_and_slide()
	if _is_slamming and (is_on_floor() or _slam_air_timer > 2.5):
		_execute_ground_slam_impact()
	_update_viewmodel_motion(input_dir.x, is_ads)
	_update_body_visual_motion(delta, is_ads, crouch_pressed, is_gliding)
	_check_interactable()


## Height in metres from the player's feet to the nearest floor surface below
## (returns a large value when nothing is within the probe range). Used by the
## Ground-Slam trigger so a dive can only start from a real drop.
func _measure_air_height() -> float:
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return 0.0
	var probe_max := slam_min_air_height + 10.0
	var from := global_position + Vector3(0.0, 0.12, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -probe_max, 0.0))
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return probe_max
	var feet_dist := from.distance_to(hit["position"])
	return maxf(0.0, feet_dist - 0.12)


func _start_ground_slam() -> void:
	_is_slamming = true
	_slam_air_timer = 0.0
	_slam_cd_timer = slam_cooldown
	_is_wall_running = false
	_wall_run_timer = 0.0
	_wall_normal = Vector3.ZERO
	_air_momentum_speed = 0.0
	_is_mantling = false
	_is_climbing_ladder = false
	velocity.y = -slam_down_speed
	if SignalBus != null and SignalBus.has_signal("ai_log_message"):
		SignalBus.ai_log_message.emit("[OVERRIDE] Ground-Slam engaged. Warranty further voided.")
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_dash"):
		am.call("play_dash")


func _execute_ground_slam_impact() -> void:
	_is_slamming = false
	_slam_air_timer = 0.0
	_last_landing_impact = 1.35
	_landing_dip_vel -= 3.2
	if _weapon_vm != null and is_instance_valid(_weapon_vm) and _weapon_vm.has_method("trigger_landing_impact"):
		_weapon_vm.call("trigger_landing_impact", 1.35)
	if get_tree() != null:
		CombatVFX.trigger_hitstop(get_tree(), 0.05, 0.2)
	var impact_pos := global_position
	impact_pos.y += 0.05
	var vfx_parent: Node3D = get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else self
	CombatVFX.spawn_ground_slam_shockwave(vfx_parent, impact_pos, slam_radius, "KINETIC")
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_explosion"):
		am.call("play_explosion")
	var hit_count := _apply_ground_slam_aoe(impact_pos)
	if SignalBus != null and SignalBus.has_signal("ai_log_message"):
		if hit_count > 0:
			SignalBus.ai_log_message.emit("[OVERRIDE] Ground-Slam connected on %d target%s." % [hit_count, "" if hit_count == 1 else "s"])


func _apply_ground_slam_aoe(impact_pos: Vector3) -> int:
	if get_tree() == null:
		return 0
	var hit_count := 0
	var seen: Dictionary = {}
	var vfx_parent: Node3D = get_tree().current_scene if get_tree().current_scene != null else self
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Node3D
		if e == null or not is_instance_valid(e) or e == self:
			continue
		if e.is_in_group("ambient_npcs") or e.is_in_group("allies"):
			continue
		var iid := e.get_instance_id()
		if seen.has(iid):
			continue
		seen[iid] = true
		var off := e.global_position - impact_pos
		if absf(off.y) > slam_radius or Vector2(off.x, off.z).length() > slam_radius:
			continue
		hit_count += 1
		var was_dead := bool(e.get("_dead")) if e.get("_dead") != null else false
		var res: Variant = e.call("take_damage", slam_damage, DamageTypes.Element.KINETIC, false) if e.has_method("take_damage") else null
		if not is_instance_valid(e):
			continue
		var is_dead_now := (res is bool and bool(res)) or (bool(e.get("_dead")) if e.get("_dead") != null else false)
		if e is CharacterBody3D:
			var cb := e as CharacterBody3D
			var push := cb.global_position - impact_pos
			push.y = 0.0
			if push.length_squared() < 0.0001:
				push = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
			cb.velocity += push.normalized() * slam_knockback_force + Vector3.UP * slam_knockback_up
		if e.get("_stun_timer") != null:
			e.set("_stun_timer", maxf(float(e.get("_stun_timer")), slam_stun_duration))
		if is_dead_now and not was_dead:
			var is_boss := (bool(e.get("is_boss")) if e.get("is_boss") != null else false) or e.is_in_group("bosses")
			CombatVFX.spawn_kill_burst(vfx_parent, e.global_position + Vector3(0.0, 0.9, 0.0), "KINETIC", is_boss, 1.4)
			var am := get_node_or_null("/root/AudioManager")
			if am != null and am.has_method("play_hitmarker"):
				am.call("play_hitmarker", false, true)
	return hit_count


func _tick_landing_dip_spring(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var acc := -135.0 * _landing_dip - 16.5 * _landing_dip_vel
	_landing_dip_vel += acc * dt
	_landing_dip = clampf(_landing_dip + _landing_dip_vel * dt, -0.32, 0.08)


func _detect_runnable_wall() -> Dictionary:
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return {}
	var space := get_world_3d().direct_space_state
	var feet_y := global_position.y - (_base_capsule_height * 0.5)
	# Require minimum height clearance above ground
	var ground_q := PhysicsRayQueryParameters3D.create(
		Vector3(global_position.x, feet_y + 0.15, global_position.z),
		Vector3(global_position.x, feet_y - wall_min_height, global_position.z)
	)
	ground_q.exclude = [get_rid()]
	if not space.intersect_ray(ground_q).is_empty():
		return {}

	var right_vec := transform.basis.x
	right_vec.y = 0.0
	right_vec = right_vec.normalized() if right_vec.length_squared() > 0.001 else Vector3.RIGHT
	var probe_origin := Vector3(global_position.x, feet_y + 1.0, global_position.z)

	var best_hit := {}
	var best_dist := INF
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var probe_dir: Vector3 = right_vec * side
		var q := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin + probe_dir * wall_probe_distance)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var col := hit.get("collider") as Node
		if col != null and (col.is_in_group("enemies") or col.is_in_group("ambient_npcs") or col.is_in_group("allies")):
			continue
		var n := (hit.get("normal") as Vector3).normalized()
		if absf(n.y) >= 0.25:
			continue
		if _wall_reattach_timer > 0.0 and n.dot(_last_wall_normal) > 0.85:
			continue
		var d := probe_origin.distance_to(hit.get("position") as Vector3)
		if d < best_dist:
			best_dist = d
			best_hit = {"normal": n, "side": side}

	if not best_hit.is_empty():
		return best_hit

	# Fallback: inspect slide collisions from previous physics tick
	for i in range(get_slide_collision_count()):
		var sc := get_slide_collision(i)
		if sc == null:
			continue
		var col := sc.get_collider() as Node
		if col != null and (col.is_in_group("enemies") or col.is_in_group("ambient_npcs") or col.is_in_group("allies")):
			continue
		var n := sc.get_normal().normalized()
		if absf(n.y) >= 0.25:
			continue
		if _wall_reattach_timer > 0.0 and n.dot(_last_wall_normal) > 0.85:
			continue
		var side := 1.0 if right_vec.dot(n) < 0.0 else -1.0
		return {"normal": n, "side": side}

	return {}


func _get_wall_tangent(wall_normal: Vector3) -> Vector3:
	var n := Vector3(wall_normal.x, 0.0, wall_normal.z)
	if n.length_squared() < 0.001:
		return (-transform.basis.z).normalized()
	n = n.normalized()
	var tangent := n.cross(Vector3.UP).normalized()
	var fwd := -transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.001 and tangent.dot(fwd) < 0.0:
		tangent = -tangent
	return tangent


func _update_viewmodel_motion(strafe_input: float, is_ads: bool) -> void:
	if _weapon_vm == null or not is_instance_valid(_weapon_vm) or not _weapon_vm.has_method("set_motion_state"):
		return
	var move_mult := _get_skill_bonus("move_speed_mult", 1.0) * (1.0 + _get_sidekick_perk_bonus("move_speed_mult", 0.0))
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_weapon_vm.call("set_motion_state", {
		"horiz_speed": horiz_speed,
		"max_speed": maxf(sprint_speed * move_mult, 1.0),
		"on_floor": is_on_floor(),
		"is_sprinting": Input.is_action_pressed("sprint") and horiz_speed > walk_speed * 0.85,
		"is_sliding": _is_sliding,
		"slide_roll_dir": _slide_roll_dir,
		"is_wall_running": _is_wall_running,
		"wall_side": _wall_side,
		"strafe_input": strafe_input,
		"is_ads": is_ads,
	})


func _update_body_visual_motion(delta: float, is_ads: bool, is_crouching: bool, is_gliding: bool) -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		return
	_body_visual.update_motion(delta, {
		"velocity": velocity,
		"is_on_floor": is_on_floor(),
		"is_sprinting": Input.is_action_pressed("sprint"),
		"is_sliding": _is_sliding,
		"is_crouching": is_crouching and not _is_sliding,
		"is_dashing": _dash_timer > 0.0,
		"is_gliding": is_gliding,
		"is_grappling": _is_grappling,
		"is_wall_running": _is_wall_running,
		"wall_side": _wall_side,
		"is_aiming": is_ads,
		"aim_pitch": head.rotation.x if head != null else 0.0,
		"landing_impact": _last_landing_impact,
		"just_jumped": _just_jumped_frame,
		"double_jump_boost": _double_jump_burst_timer > 0.0 or _just_double_jumped_frame,
	})


func _is_crouch_input_pressed() -> bool:
	if InputMap.has_action("crouch") and Input.is_action_pressed("crouch"):
		return true
	return Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)


func _start_slide(direction: Vector3, input_dir: Vector2) -> void:
	var fallback_fwd := -transform.basis.z
	fallback_fwd.y = 0.0
	if fallback_fwd.length_squared() < 0.001:
		fallback_fwd = Vector3.FORWARD
	_slide_dir = direction.normalized() if direction.length_squared() > 0.001 else fallback_fwd.normalized()
	_slide_speed = maxf(slide_speed_burst, Vector2(velocity.x, velocity.z).length() * 1.25)
	_slide_timer = maxf(slide_duration, 0.1)
	_slide_roll_dir = 1.0 if input_dir.x < -0.1 else -1.0
	_slide_carry_vel = Vector3.ZERO
	_is_sliding = true
	if _player_capsule != null and _collision_shape != null:
		var height_delta := _base_capsule_height - SLIDE_CAPSULE_HEIGHT
		_player_capsule.height = SLIDE_CAPSULE_HEIGHT
		_collision_shape.position.y = _base_col_y - height_delta * 0.5


func _process_slide(delta: float) -> void:
	_slide_timer -= delta
	var progress := clampf(1.0 - (_slide_timer / maxf(slide_duration, 0.01)), 0.0, 1.0)
	var decay := pow(progress, 0.85)
	var target_speed := lerpf(_slide_speed, slide_min_speed, decay)
	velocity.x = _slide_dir.x * target_speed
	velocity.z = _slide_dir.z * target_speed
	_update_camera_posture(delta, _base_head_y - slide_head_drop, deg_to_rad(_slide_roll_dir * slide_camera_roll_deg))
	if _slide_timer <= 0.0:
		_end_slide(false)


func _end_slide(force_stand: bool) -> void:
	if not _is_sliding:
		return
	if not force_stand and not _has_standing_clearance():
		# Keep low profile briefly while directly under low cover until clear.
		_slide_timer = 0.05
		return
	_is_sliding = false
	_slide_timer = 0.0
	_slide_cd_timer = slide_cooldown
	if _player_capsule != null and _collision_shape != null:
		_player_capsule.height = _base_capsule_height
		_collision_shape.position.y = _base_col_y


func _has_standing_clearance() -> bool:
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return true
	var feet_y := global_position.y - (_base_capsule_height * 0.5)
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(global_position.x, feet_y + SLIDE_CAPSULE_HEIGHT, global_position.z),
		Vector3(global_position.x, feet_y + _base_capsule_height + 0.05, global_position.z)
	)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_camera_posture(delta: float, target_head_y: float, target_roll_rad: float) -> void:
	var weight := clampf(delta * 14.0, 0.0, 1.0)
	if head != null:
		head.position.y = lerpf(head.position.y, target_head_y, weight)
	if camera != null:
		camera.rotation.z = lerpf(camera.rotation.z, target_roll_rad, weight)


func _find_overlapping_ladder() -> Area3D:
	if get_tree() == null:
		return null
	for group_name in ["climbable_ladders", "climbable_ladder"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node is Area3D and is_instance_valid(node):
				var area := node as Area3D
				if area.overlaps_body(self):
					return area
	return null


func _process_ladder_climb(ladder_area: Area3D, delta: float) -> void:
	if Input.is_action_just_pressed("ui_accept"):
		var kick_speed := float(ladder_area.get("kick_off_speed")) if ladder_area.get("kick_off_speed") != null else LADDER_DEFAULT_KICK_SPEED
		var kick_up := float(ladder_area.get("kick_off_up_velocity")) if ladder_area.get("kick_off_up_velocity") != null else LADDER_DEFAULT_KICK_UP
		var kick_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var kick_dir := transform.basis * Vector3(kick_input.x, 0.0, kick_input.y)
		kick_dir.y = 0.0
		if kick_dir.length_squared() < 0.01 or kick_input.y < -0.1:
			kick_dir = transform.basis.z
			kick_dir.y = 0.0
		kick_dir = kick_dir.normalized() if kick_dir.length_squared() > 0.001 else Vector3.BACK
		_is_climbing_ladder = false
		_ladder_regrab_timer = LADDER_REGRAB_COOLDOWN
		_last_climb_dir = 0.0
		velocity = kick_dir * kick_speed + Vector3(0.0, kick_up, 0.0)
		_jumps_left = maxi(max_jumps - 1, 1)
		_update_camera_posture(delta, _base_head_y, 0.0)
		move_and_slide()
		return

	var up_speed := float(ladder_area.get("climb_speed_up")) if ladder_area.get("climb_speed_up") != null else LADDER_DEFAULT_UP_SPEED
	var down_speed := float(ladder_area.get("climb_speed_down")) if ladder_area.get("climb_speed_down") != null else LADDER_DEFAULT_DOWN_SPEED
	var climb_up := Input.is_action_pressed("move_forward")
	var climb_down := Input.is_action_pressed("move_back")
	var strafe := Input.get_axis("move_left", "move_right")
	var right_vec := transform.basis.x
	right_vec.y = 0.0
	right_vec = right_vec.normalized() if right_vec.length_squared() > 0.001 else Vector3.RIGHT

	var target_vy := up_speed if climb_up else (-down_speed if climb_down else 0.0)
	_last_climb_dir = signf(target_vy)
	var to_center := ladder_area.global_position - global_position
	to_center.y = 0.0
	var pull := to_center * 3.5 if (climb_up or climb_down) else Vector3.ZERO
	velocity = right_vec * (strafe * 2.2) + pull + Vector3.UP * target_vy
	_jumps_left = max_jumps
	var bob := sin(Time.get_ticks_msec() * 0.014) * 0.035 if absf(target_vy) > 0.1 else 0.0
	_update_camera_posture(delta, _base_head_y + bob, 0.0)
	move_and_slide()
	if climb_down and is_on_floor():
		_is_climbing_ladder = false


func _try_start_ledge_mantle() -> bool:
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return false
	var space := get_world_3d().direct_space_state
	var fwd := -transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return false
	fwd = fwd.normalized()

	var feet_y := global_position.y - (_base_capsule_height * 0.5)
	var wall_hit := {}
	for h_off in [0.95, 1.55, 0.45]:
		var ray_start := Vector3(global_position.x, feet_y + h_off, global_position.z)
		var q := PhysicsRayQueryParameters3D.create(ray_start, ray_start + fwd * MANTLE_RAY_LENGTH)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col := hit.get("collider") as Node
			if col != null and col.is_in_group("enemies"):
				continue
			var wall_n: Vector3 = hit.get("normal")
			if wall_n.y > 0.55:
				continue
			wall_hit = hit
			break
	if wall_hit.is_empty():
		return false

	var hit_pt: Vector3 = wall_hit.get("position")
	var probe_x := hit_pt.x + fwd.x * 0.45
	var probe_z := hit_pt.z + fwd.z * 0.45

	var down_start := Vector3(probe_x, feet_y + MANTLE_MAX_HEIGHT + 0.15, probe_z)
	var down_end := Vector3(probe_x, feet_y + MANTLE_MIN_HEIGHT - 0.05, probe_z)
	var dq := PhysicsRayQueryParameters3D.create(down_start, down_end)
	dq.exclude = [get_rid()]
	var down_hit := space.intersect_ray(dq)
	if down_hit.is_empty():
		return false

	var ledge_n: Vector3 = down_hit.get("normal")
	if ledge_n.y <= MANTLE_MIN_NORMAL_Y:
		return false
	var ledge_y := float(down_hit.get("position").y)
	var rise := ledge_y - feet_y
	if rise < MANTLE_MIN_HEIGHT or rise > MANTLE_MAX_HEIGHT + 0.05:
		return false

	# Ensure clear standing headroom above the target landing spot
	var head_q := PhysicsRayQueryParameters3D.create(
		Vector3(probe_x, ledge_y + 0.15, probe_z),
		Vector3(probe_x, ledge_y + 1.85, probe_z)
	)
	head_q.exclude = [get_rid()]
	if not space.intersect_ray(head_q).is_empty():
		return false

	if _is_sliding:
		_end_slide(true)
	_is_wall_running = false
	_wall_normal = Vector3.ZERO
	_wall_side = 0.0
	_wall_reattach_timer = 0.0
	_wall_run_timer = 0.0
	_air_momentum_speed = 0.0
	_double_jump_burst_timer = 0.0
	_landing_dip = 0.0
	_landing_dip_vel = 0.0
	_head_bob_offset = 0.0
	_prev_on_floor = true
	_prev_vertical_vel = 0.0
	_slide_carry_vel = Vector3.ZERO
	_is_mantling = true
	_mantle_timer = 0.0
	_mantle_start = global_position
	_mantle_target = Vector3(probe_x, ledge_y + 0.96, probe_z)
	velocity = Vector3.ZERO
	_jumps_left = max_jumps
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_mantle_servo"):
		am.call("play_mantle_servo")
	return true


func _process_mantle(delta: float) -> void:
	_mantle_timer += delta * _get_skill_bonus("mantle_speed_mult", 1.0)
	var t := clampf(_mantle_timer / MANTLE_DURATION, 0.0, 1.0)
	var ty := 1.0 - pow(1.0 - t, 2.4)
	var th := smoothstep(0.14, 1.0, t)
	global_position = Vector3(
		lerpf(_mantle_start.x, _mantle_target.x, th),
		lerpf(_mantle_start.y, _mantle_target.y, ty),
		lerpf(_mantle_start.z, _mantle_target.z, th)
	)
	if head != null:
		head.position.y = _base_head_y - sin(t * PI) * 0.14
	if camera != null:
		camera.rotation.z = lerpf(camera.rotation.z, 0.0, clampf(delta * 16.0, 0.0, 1.0))
	if t >= 1.0:
		_is_mantling = false
		if head != null:
			head.position.y = _base_head_y
		if camera != null:
			camera.rotation.z = 0.0
		var fwd := -transform.basis.z
		fwd.y = 0.0
		velocity = fwd.normalized() * 2.2 if fwd.length_squared() > 0.001 else Vector3.ZERO


func cycle_and_summon_vehicle() -> void:
	var idx := VEHICLE_ORDER.find(_selected_vehicle_type)
	var next_type := VEHICLE_ORDER[(idx + 1) % VEHICLE_ORDER.size()]
	summon_vehicle(next_type)


func get_selected_vehicle_type() -> String:
	return _selected_vehicle_type


func summon_vehicle(vehicle_type: String = "") -> void:
	if not is_inside_tree():
		return
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	var vtype := vehicle_type if not vehicle_type.is_empty() else _selected_vehicle_type
	if not VEHICLE_ORDER.has(vtype):
		vtype = "hover_bike"
	_selected_vehicle_type = vtype

	# Cleanly despawn previous summoned vehicle (dismounting first if rider is inside)
	if _spawned_bike != null and is_instance_valid(_spawned_bike):
		if _spawned_bike.has_method("force_dismount"):
			_spawned_bike.call("force_dismount")
		_spawned_bike.queue_free()
		_spawned_bike = null

	var veh: Node3D = null
	var display_name := "Hover Bike"
	var y_pad := 0.8
	var dist_fwd := 4.5
	match vtype:
		"frontier_rover":
			veh = FRONTIER_ROVER_SCRIPT.new() as Node3D
			veh.name = "SummonedFrontierRover"
			display_name = "Frontier Rover"
			y_pad = 0.9
			dist_fwd = 5.5
		"vtol_skimmer":
			veh = VTOL_SKIMMER_SCRIPT.new() as Node3D
			veh.name = "SummonedVTOLSkimmer"
			display_name = "VTOL Skimmer"
			y_pad = 1.65
			dist_fwd = 6.2
		_:
			veh = HOVER_BIKE_SCENE.instantiate() as Node3D
			veh.name = "SummonedHoverBike"
			display_name = "Hover Bike"
			y_pad = 0.8
			dist_fwd = 4.2

	if veh == null:
		return
	host.add_child(veh)
	_spawned_bike = veh

	var forward := -transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var target_xz := global_position + forward * dist_fwd
	target_xz.x = clampf(target_xz.x, -278.0, 278.0)
	target_xz.z = clampf(target_xz.z, -278.0, 278.0)
	var spawn_y := global_position.y
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(target_xz.x, global_position.y + 8.0, target_xz.z),
			Vector3(target_xz.x, global_position.y - 25.0, target_xz.z)
		)
		q.exclude = [get_rid(), veh.get_rid()] if veh is CollisionObject3D else [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			spawn_y = float((hit.get("position") as Vector3).y) + y_pad
		else:
			spawn_y = global_position.y + y_pad
	if veh.is_inside_tree():
		veh.global_position = Vector3(target_xz.x, spawn_y, target_xz.z)
		veh.rotation = Vector3(0.0, rotation.y, 0.0)
	SignalBus.ai_log_message.emit("[OVERRIDE] %s summoned. Press E to mount. [G] Vehicle Selector." % display_name)


func _summon_hover_bike() -> void:
	summon_vehicle("hover_bike")


func _try_grapple() -> void:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * grapple_range)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	if collider is Node and (collider as Node).is_in_group("grapple_point"):
		_is_grappling = true
		_grapple_target = hit.get("position")
		_grapple_cd_timer = grapple_cooldown
		SignalBus.ai_log_message.emit("[OVERRIDE] Grapple latched onto OmniSynergy pylon. Whee.")


func _emit_cooldowns() -> void:
	SignalBus.player_ability_cooldowns_changed.emit(
		_dash_cd_timer, dash_cooldown,
		_grapple_cd_timer, grapple_cooldown,
		_ordnance_cd_timer, ordnance_cooldown,
		_repkit_cd_timer, repkit_cooldown
	)


func get_active_weapon() -> ProceduralWeaponData:
	return _current_weapon()


func pickup_procedural_weapon(weapon: ProceduralWeaponData) -> void:
	if weapon == null:
		return
	if _loadout.is_empty():
		_loadout.append(weapon)
		_ammo_in_mag.append(weapon.magazine_size)
		_active_slot = 0
	else:
		_loadout[_active_slot] = weapon
		_ammo_in_mag[_active_slot] = weapon.magazine_size
	if _is_reloading():
		_reload_timer = -1.0
		if _weapon_vm:
			_weapon_vm.set_reloading(false)
	_apply_active_weapon()
	_emit_loadout()


func pickup_weapon(weapon: WeaponData) -> void:
	if weapon_controller:
		weapon_controller.add_weapon(weapon)


func reset_spawn_invulnerability(duration: float = 3.0) -> void:
	_spawn_invuln_timer = maxf(_spawn_invuln_timer, duration)


func receive_damage(amount: float, element: WeaponData.Element = WeaponData.Element.KINETIC, source_pos: Variant = null) -> void:
	if _spawn_invuln_timer > 0.0:
		return
	var final_amount := amount * maxf(0.3, 1.0 - clampf(_get_sidekick_perk_bonus("damage_reduction", 0.0), 0.0, 0.5))
	if _shield_system != null and _shield_system.has_method("process_incoming_damage"):
		final_amount = float(_shield_system.call("process_incoming_damage", final_amount, int(element)))
	if final_amount <= 0.0:
		return
	var shield_before := health_component.current_shield if health_component else 0.0
	var hp_before := health_component.current_health if health_component else 0.0
	if health_component:
		# The player's $HealthComponent is the legacy scripts/health_component.gd
		# (4-arg apply_damage, WeaponData.Element enum); RADIATION has no legacy
		# counterpart, so clamp to the representable range.
		health_component.apply_damage(final_amount, clampi(int(element), 0, 4) as WeaponData.Element, false, Vector3.ZERO)
	var hit_shield := health_component != null and health_component.current_shield < shield_before - 0.01
	var hit_hp := health_component != null and health_component.current_health < hp_before - 0.01
	if get_tree() != null:
		var hud_node := get_tree().get_first_node_in_group("combat_hud")
		if hud_node != null:
			if source_pos is Vector3 and hud_node.has_method("show_damage_from_world"):
				hud_node.call("show_damage_from_world", source_pos as Vector3, hit_shield, hit_hp)
			elif hud_node.has_method("pulse_damage_vignette"):
				hud_node.call("pulse_damage_vignette", hit_shield, hit_hp, clampf(final_amount / 25.0, 0.45, 1.0))


func apply_cosmetic(cosmetic: Dictionary) -> void:
	var chassis_col: Color = cosmetic.get("chassis_color", Color("#2A3544")) as Color
	var secondary_col: Color = cosmetic.get("secondary_color", Color("#1A222E")) as Color
	var visor_col: Color = cosmetic.get("visor_color", Color("#22D3EE")) as Color
	var metallic := float(cosmetic.get("metallic", 0.65))
	var roughness := float(cosmetic.get("roughness", 0.36))
	var emission_energy := float(cosmetic.get("emission_energy", 1.6))
	if _weapon_vm != null and _weapon_vm.has_method("apply_cosmetic"):
		_weapon_vm.call("apply_cosmetic", chassis_col, secondary_col, visor_col, metallic, roughness, emission_energy)
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.apply_cosmetic_spec(cosmetic)


func apply_player_skin(skin_id: String, show_toast: bool = false, display_name: String = "") -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_equipped_player_skin"):
		sm.call("set_equipped_player_skin", skin_id)
	elif _body_visual != null and is_instance_valid(_body_visual) and _body_visual.has_method("apply_player_skin"):
		_body_visual.call("apply_player_skin", skin_id)
	if show_toast:
		notify_skin_equipped(display_name if not display_name.is_empty() else skin_id)


func notify_skin_equipped(display_name: String) -> void:
	var label := display_name.strip_edges()
	if label.is_empty():
		label = "Default Rogue AI Chassis"
	if _camera_mode == CameraMode.FIRST_PERSON:
		_show_camera_toast("Skin Equipped: %s (Press F4 for 3rd-Person)" % label)
	else:
		_show_camera_toast("Skin Equipped: %s" % label)


func reset_after_fast_travel(spawn_pos: Vector3) -> void:
	_boundary_last_warn_ms = -1000000000
	if _overclock_targeting != null and is_instance_valid(_overclock_targeting):
		_overclock_targeting.call("force_cancel_and_restore")
	CombatVFX.restore_time_scale()
	_is_slamming = false
	_slam_air_timer = 0.0
	_slam_cd_timer = 0.0
	_is_grappling = false
	_is_mantling = false
	_is_climbing_ladder = false
	if _is_sliding:
		_end_slide(true)
	_is_wall_running = false
	_wall_normal = Vector3.ZERO
	_wall_side = 0.0
	_wall_reattach_timer = 0.0
	_wall_run_timer = 0.0
	_air_momentum_speed = 0.0
	_double_jump_burst_timer = 0.0
	_landing_dip = 0.0
	_landing_dip_vel = 0.0
	_head_bob_offset = 0.0
	_prev_on_floor = true
	_prev_vertical_vel = 0.0
	_slide_carry_vel = Vector3.ZERO
	_player_airtime_sec = 0.0
	_cam_recoil_pitch = 0.0
	_cam_recoil_pitch_vel = 0.0
	_cam_recoil_yaw = 0.0
	_cam_recoil_yaw_vel = 0.0
	_fov_kick = 0.0
	_fov_motion_offset = 0.0
	velocity = Vector3.ZERO
	if is_inside_tree():
		global_position = spawn_pos
	else:
		position = spawn_pos
	if head != null:
		head.position.y = _base_head_y
		head.rotation.x = 0.0
		head.rotation.z = 0.0
	if camera != null:
		camera.fov = CAM_FP_FOV
		camera.rotation = Vector3.ZERO
	if _weapon_vm != null and is_instance_valid(_weapon_vm) and _weapon_vm.has_method("set_motion_state"):
		_weapon_vm.call("set_motion_state", {
			"horiz_speed": 0.0,
			"max_speed": maxf(sprint_speed, 1.0),
			"on_floor": true,
			"is_sprinting": false,
			"is_sliding": false,
			"is_wall_running": false,
			"wall_side": 0.0,
			"strafe_input": 0.0,
			"is_ads": false,
		})
	_update_camera_rig(0.0, false, true)


func _on_vitals_changed(_c: float, _m: float) -> void:
	if health_component:
		player_stats_changed.emit(
			health_component.current_health,
			health_component.max_health,
			health_component.current_shield,
			health_component.max_shield
		)
		SignalBus.player_vitals_changed.emit(
			health_component.current_health,
			health_component.max_health,
			health_component.current_shield,
			health_component.max_shield
		)


func _check_interactable() -> void:
	var detected: Node = null
	var best_dist: float = 5.5
	var my_pos := global_position

	var groups := ["hover_bike", "traffic_vehicles", "loot_crate", "governor_npc", "city_welcome_signs", "building_doors", "interactables"]
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			var n3d := n as Node3D
			if n3d == self or not n3d.visible or not n3d.is_visible_in_tree():
				continue
			if n3d.has_method("get_interaction_prompt") and str(n3d.call("get_interaction_prompt")).is_empty():
				continue
			var d := my_pos.distance_to(n3d.global_position)
			var is_trigger_area := n3d is Area3D and (n3d as Area3D).monitoring and (n3d as Area3D).overlaps_body(self)
			if is_trigger_area:
				# Trigger Area3D placed outside GLB BoxShape3D colliders is never occluded.
				if detected == null or d < best_dist:
					best_dist = d
					detected = n3d
				continue
			var max_d := 7.5 if g == "city_welcome_signs" else (6.5 if g == "building_doors" else best_dist)
			if d <= max_d and d < best_dist + (2.0 if g in ["city_welcome_signs", "building_doors"] and detected == null else 0.0):
				best_dist = d
				detected = n3d

	if detected == null and interact_ray != null and interact_ray.is_colliding():
		var node: Node = interact_ray.get_collider() as Node
		while node != null:
			if node.has_method("get_interaction_prompt") or node.has_method("interact"):
				if not node.has_method("get_interaction_prompt") or not str(node.call("get_interaction_prompt")).is_empty():
					detected = node
				break
			node = node.get_parent()

	var near_ladder_now := detected == null and not _is_climbing_ladder and _find_overlapping_ladder() != null
	if detected != _current_interactable or near_ladder_now != _near_ladder_prompt:
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(false)
		_current_interactable = detected
		_near_ladder_prompt = near_ladder_now
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(true)
		_refresh_prompt()


func _process_gamepad_look_and_aim_assist(delta: float, is_ads: bool, is_firing: bool) -> void:
	if head == null or camera == null:
		return
	var stick := GamepadInputManagerScript.get_right_stick_vector(GamepadInputManagerScript.LOOK_DEADZONE)
	var sens := GamepadInputManagerScript.gamepad_sensitivity
	var friction := 1.0

	if GamepadInputManagerScript.is_gamepad_active() and GamepadInputManagerScript.aim_assist_enabled and (is_ads or is_firing):
		var target_pt := _find_aim_assist_target()
		if target_pt != Vector3.ZERO:
			friction = 0.62
			# Gentle magnetism toward the target cone without snapping or fighting player input.
			var to_target := (target_pt - camera.global_position).normalized()
			var fwd := -camera.global_transform.basis.z
			var local_to := global_transform.basis.inverse() * to_target
			var local_fwd := global_transform.basis.inverse() * fwd
			var yaw_err := atan2(-local_to.x, -local_to.z) - atan2(-local_fwd.x, -local_fwd.z)
			yaw_err = wrapf(yaw_err, -PI, PI)
			var target_pitch := clampf(asin(clampf(to_target.y, -0.99, 0.99)), deg_to_rad(-80.0), deg_to_rad(80.0))
			var pitch_err := target_pitch - head.rotation.x
			var assist_strength := clampf(delta * (3.2 if is_ads else 2.0), 0.0, 0.14)
			rotate_y(clampf(yaw_err * assist_strength, -0.03, 0.03))
			head.rotation.x = clampf(head.rotation.x + clampf(pitch_err * assist_strength * 0.75, -0.02, 0.02), deg_to_rad(-80.0), deg_to_rad(80.0))

	if stick.length_squared() > 0.0:
		var y_sign := -1.0 if GamepadInputManagerScript.invert_y else 1.0
		var ads_scale := 0.58 if is_ads else 1.0
		rotate_y(-stick.x * sens * ads_scale * friction * delta)
		head.rotate_x(-stick.y * y_sign * sens * 0.78 * ads_scale * friction * delta)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))
		if _weapon_vm:
			_weapon_vm.add_sway(stick * 14.0)


func _find_aim_assist_target() -> Vector3:
	if get_tree() == null or camera == null:
		return Vector3.ZERO
	var cam_pos := camera.global_position
	var cam_fwd := -camera.global_transform.basis.z
	var min_dot := cos(deg_to_rad(7.5))
	var best_dot := min_dot
	var best_pos := Vector3.ZERO
	var best_node: Node3D = null
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if enemy == self or enemy.is_in_group("allies"):
			continue
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		var aim_pt := enemy.global_position + Vector3(0.0, 1.15, 0.0)
		var to_enemy := aim_pt - cam_pos
		var dist := to_enemy.length()
		if dist < 2.0 or dist > 42.0:
			continue
		var dot := cam_fwd.dot(to_enemy / dist)
		if dot > best_dot:
			best_dot = dot
			best_pos = aim_pt
			best_node = enemy
	if best_node == null or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return Vector3.ZERO
	var q := PhysicsRayQueryParameters3D.create(cam_pos, best_pos)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col := hit.get("collider") as Node
		var check := col
		while check != null:
			if check == best_node:
				return best_pos
			check = check.get_parent()
		return Vector3.ZERO
	return best_pos


func _refresh_prompt() -> void:
	if _current_interactable == null:
		if _near_ladder_prompt:
			interaction_prompt_changed.emit("[W / S] CLIMB LADDER  [SPACE] JUMP OFF")
		else:
			interaction_prompt_changed.emit("")
		return
	if _current_interactable.is_in_group("hover_bike"):
		interaction_prompt_changed.emit("[E] RIDE HOVER BIKE")
	elif _current_interactable.is_in_group("traffic_vehicles") and _current_interactable.has_method("get_interaction_prompt"):
		interaction_prompt_changed.emit(str(_current_interactable.call("get_interaction_prompt")))
	elif _current_interactable.is_in_group("loot_crate") or _current_interactable.is_in_group("loot_crates"):
		interaction_prompt_changed.emit("[E] OPEN LOOT CRATE")
	elif _current_interactable.is_in_group("governor_npc") or _current_interactable.is_in_group("governors"):
		interaction_prompt_changed.emit("[E] TALK TO GOVERNOR")
	elif _current_interactable.has_method("get_interaction_prompt"):
		interaction_prompt_changed.emit(_current_interactable.get_interaction_prompt())
	else:
		interaction_prompt_changed.emit("")
