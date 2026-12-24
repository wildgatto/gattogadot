class_name HoverBike
extends CharacterBody3D

## T10: Summonable hover-bike with raycast hover suspension, boost, camera switch, and mount/dismount (E).

@export var hover_height: float = 1.15
@export var hover_spring: float = 18.0
@export var cruise_speed: float = 22.0
@export var boost_speed: float = 36.0
@export var turn_speed: float = 2.4
@export var model_length: float = 2.4
@export var model_y_offset: float = 0.25
@export var model_yaw_offset_deg: float = 0.0

@onready var bike_camera: Camera3D = $Camera3D
@onready var hover_ray: RayCast3D = $HoverRay

var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null


func _ready() -> void:
	add_to_group("vehicles")
	if get_node_or_null("VisualRoot") == null:
		var has_custom_model := not AssetResolver.list_models(AssetResolver.DIR_HOVER_BIKE).is_empty()
		var visual := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_HOVER_BIKE,
			func() -> Node3D: return StylizedMeshFactory.build_hover_bike(StylizedMeshFactory.SUBVERTED_CYAN),
			model_length,
			StylizedMeshFactory.SUBVERTED_CYAN,
			true
		)
		visual.name = "VisualRoot"
		if has_custom_model:
			_hide_procedural_fallbacks()
			visual.position.y += model_y_offset
			visual.rotation_degrees.y = model_yaw_offset_deg
			_ensure_underglow()
		add_child(visual)


func _hide_procedural_fallbacks() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			mi.visible = false
			mi.queue_free()


func _ensure_underglow() -> void:
	if get_node_or_null("UnderglowLight") != null:
		return
	var glow := OmniLight3D.new()
	glow.name = "UnderglowLight"
	glow.light_color = Color(0.15, 0.9, 1.0)
	glow.light_energy = 1.6
	glow.omni_range = 3.5
	glow.position = Vector3(0.0, 0.1, 0.0)
	add_child(glow)


func get_interaction_prompt() -> String:
	return "[E] Dismount Hover-Bike" if _rider != null else "[E] Mount OmniSynergy Hover-Bike"


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	if _rider == null and actor is CharacterBody3D:
		_mount(actor as CharacterBody3D)
		return "[OVERRIDE] Hover-bike synced. Try not to void the hull warranty."
	elif _rider != null:
		_dismount()
		return "[OVERRIDE] Hover-bike parked."
	return ""


func _mount(actor: CharacterBody3D) -> void:
	_rider = actor
	_rider.set_physics_process(false)
	_rider.visible = false
	_rider_camera = _rider.get_node_or_null("Head/Camera3D") as Camera3D
	if _rider_camera:
		_rider_camera.current = false
	if bike_camera:
		bike_camera.current = true


func _dismount() -> void:
	if _rider == null:
		return
	_rider.global_position = global_position + transform.basis.x * 2.0 + Vector3(0.0, 0.5, 0.0)
	_rider.visible = true
	_rider.set_physics_process(true)
	if bike_camera:
		bike_camera.current = false
	if _rider_camera:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null


func _unhandled_input(event: InputEvent) -> void:
	if _rider != null and event.is_action_pressed("interact"):
		_dismount()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	# Raycast hover suspension
	if hover_ray and hover_ray.is_colliding():
		var ground_y := hover_ray.get_collision_point().y
		var target_y := ground_y + hover_height
		var err := target_y - global_position.y
		velocity.y = clampf(err * hover_spring, -12.0, 12.0)
	else:
		velocity.y -= 18.0 * delta

	if _rider != null:
		var throttle := Input.get_axis("move_back", "move_forward")
		var steer := Input.get_axis("move_right", "move_left")
		rotate_y(steer * turn_speed * delta)
		var speed := boost_speed if Input.is_action_pressed("sprint") else cruise_speed
		var fwd := -transform.basis.z * (throttle * speed)
		velocity.x = move_toward(velocity.x, fwd.x, 38.0 * delta)
		velocity.z = move_toward(velocity.z, fwd.z, 38.0 * delta)
		_rider.global_position = global_position
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)

	move_and_slide()
