extends CharacterBody3D

signal interaction_prompt_changed(prompt_text: String)
signal interaction_triggered(target: Node, message: String)

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.5
@export var mouse_sensitivity: float = 0.0025
@export var jump_velocity: float = 4.5

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay

var _current_interactable: Node = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var current_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_speed)
		velocity.z = move_toward(velocity.z, 0.0, current_speed)

	move_and_slide()
	_check_interactable()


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
