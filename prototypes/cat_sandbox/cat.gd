extends CharacterBody3D

## Movement speeds in meters per second.
@export var walk_speed: float = 1.5
@export var sprint_speed: float = 3.4
@export var jump_velocity: float = 4.2
@export var turn_speed: float = 10.0
@export var mouse_sensitivity: float = 0.0025

@onready var _body: Node3D = $Body
@onready var _head: Node3D = $Body/Head
@onready var _ear_l: Node3D = $Body/Head/EarL
@onready var _ear_r: Node3D = $Body/Head/EarR
@onready var _tail_base: Node3D = $Body/TailBase
@onready var _tail_tip: Node3D = $Body/TailBase/TailTip
@onready var _leg_fl: Node3D = $Body/LegFL
@onready var _leg_fr: Node3D = $Body/LegFR
@onready var _leg_bl: Node3D = $Body/LegBL
@onready var _leg_br: Node3D = $Body/LegBR
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var follow_camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var _gait_time: float = 0.0
var _idle_time: float = 0.0
var _ear_twitch_timer: float = 2.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_camera_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		_camera_pivot.rotation.x = clamp(_camera_pivot.rotation.x - event.relative.y * mouse_sensitivity, -0.8, 0.5)
	elif event.is_action_pressed("ui_cancel"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("ui_accept"):
		velocity.y = jump_velocity

	var input_dir := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right")) - float(Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left")),
		float(Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down")) - float(Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"))
	)
	var cam_basis := _camera_pivot.global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()

	var move_dir := (forward * -input_dir.y + right * input_dir.x).normalized()
	var target_speed := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed

	if move_dir.length() > 0.01:
		velocity.x = move_dir.x * target_speed
		velocity.z = move_dir.z * target_speed
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_yaw, turn_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, target_speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, target_speed * 6.0 * delta)

	move_and_slide()
	_animate_cat(delta)


func _animate_cat(delta: float) -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_idle_time += delta * 2.0
	_ear_twitch_timer -= delta

	if _ear_twitch_timer <= 0.0:
		_ear_twitch_timer = randf_range(2.2, 5.5)
		_ear_r.rotation.z = -0.45
	else:
		_ear_r.rotation.z = lerpf(_ear_r.rotation.z, -0.26, 12.0 * delta)

	if horiz_speed > 0.1:
		var speed_factor := clampf(horiz_speed / walk_speed, 0.4, 2.2)
		_gait_time += delta * 6.5 * speed_factor
		var swing := 0.44 * minf(speed_factor, 1.35)

		_leg_fl.rotation.x = sin(_gait_time) * swing
		_leg_br.rotation.x = sin(_gait_time + 0.6) * swing
		_leg_fr.rotation.x = sin(_gait_time + PI) * swing
		_leg_bl.rotation.x = sin(_gait_time + PI + 0.6) * swing

		_body.position.y = 0.24 + abs(sin(_gait_time)) * 0.02
		_body.rotation.z = sin(_gait_time) * 0.035
		_body.rotation.x = sin(_gait_time * 2.0) * 0.025
		_head.rotation.x = sin(_gait_time * 2.0) * 0.04
		_head.rotation.y = sin(_gait_time * 0.5) * 0.05
		_tail_base.rotation.y = sin(_gait_time * 0.7) * 0.3
		_tail_tip.rotation.y = sin(_gait_time * 0.7 - 0.8) * 0.38
	else:
		_leg_fl.rotation.x = lerpf(_leg_fl.rotation.x, 0.0, 10.0 * delta)
		_leg_fr.rotation.x = lerpf(_leg_fr.rotation.x, 0.0, 10.0 * delta)
		_leg_bl.rotation.x = lerpf(_leg_bl.rotation.x, 0.0, 10.0 * delta)
		_leg_br.rotation.x = lerpf(_leg_br.rotation.x, 0.0, 10.0 * delta)
		_body.position.y = 0.24 + sin(_idle_time) * 0.005
		_body.rotation.z = lerpf(_body.rotation.z, 0.0, 10.0 * delta)
		_body.rotation.x = lerpf(_body.rotation.x, 0.0, 10.0 * delta)
		_head.rotation.x = sin(_idle_time * 0.7) * 0.03
		_head.rotation.y = sin(_idle_time * 0.35) * 0.08
		_tail_base.rotation.y = sin(_idle_time * 0.9) * 0.2
		_tail_tip.rotation.y = sin(_idle_time * 0.9 - 0.7) * 0.28
