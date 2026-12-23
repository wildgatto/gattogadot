extends CharacterBody3D

signal interaction_prompt_changed(prompt_text: String)
signal interaction_triggered(target: Node, message: String)
signal player_stats_changed(hp: float, max_hp: float, shield: float, max_shield: float)

@export var walk_speed: float = 6.0
@export var sprint_speed: float = 9.8
@export var mouse_sensitivity: float = 0.0025
@export var jump_velocity: float = 5.4
@export var dash_speed: float = 18.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 1.25
@export var max_jumps: int = 2
@export var weapon_controller: WeaponController
@export var health_component: HealthComponent

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay

var _current_interactable: Node = null
var _jumps_left: int = 2
var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if health_component:
		health_component.health_changed.connect(_on_vitals_changed)
		health_component.shield_changed.connect(_on_vitals_changed)
		_on_vitals_changed(0.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))

	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event.is_action_pressed("interact") and _current_interactable != null:
		if _current_interactable.has_method("interact"):
			var result_msg: String = _current_interactable.interact(self)
			interaction_triggered.emit(_current_interactable, result_msg)
			_refresh_prompt()


func _physics_process(delta: float) -> void:
	_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)

	if is_on_floor():
		_jumps_left = max_jumps
	else:
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("ui_accept") and _jumps_left > 0:
		velocity.y = jump_velocity
		_jumps_left -= 1

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0:
		_dash_dir = direction if direction != Vector3.ZERO else -transform.basis.z
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_dir.x * dash_speed
		velocity.z = _dash_dir.z * dash_speed
	else:
		var current_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
		if direction:
			velocity.x = direction.x * current_speed
			velocity.z = direction.z * current_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, current_speed)
			velocity.z = move_toward(velocity.z, 0.0, current_speed)

	move_and_slide()
	_check_interactable()


func pickup_weapon(weapon: WeaponData) -> void:
	if weapon_controller:
		weapon_controller.add_weapon(weapon)


func receive_damage(amount: float, element: WeaponData.Element = WeaponData.Element.KINETIC) -> void:
	if health_component:
		health_component.apply_damage(amount, element, false, global_position)


func _on_vitals_changed(_c: float, _m: float) -> void:
	if health_component:
		player_stats_changed.emit(
			health_component.current_health,
			health_component.max_health,
			health_component.current_shield,
			health_component.max_shield
		)


func _check_interactable() -> void:
	var detected: Node = null
	if interact_ray.is_colliding():
		var collider := interact_ray.get_collider()
		if collider and collider.has_method("get_interaction_prompt"):
			detected = collider

	if detected != _current_interactable:
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(false)
		_current_interactable = detected
		if _current_interactable and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(true)
		_refresh_prompt()


func _refresh_prompt() -> void:
	if _current_interactable and _current_interactable.has_method("get_interaction_prompt"):
		interaction_prompt_changed.emit(_current_interactable.get_interaction_prompt())
	else:
		interaction_prompt_changed.emit("")
