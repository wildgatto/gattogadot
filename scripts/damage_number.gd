class_name DamageNumber
extends Label3D

@export var lifetime: float = 0.85
@export var rise_speed: float = 1.6

var _age: float = 0.0
var _velocity: Vector3 = Vector3.ZERO


static func spawn(
	parent: Node,
	world_pos: Vector3,
	amount: float,
	element: WeaponData.Element,
	is_crit: bool
) -> void:
	var label := DamageNumber.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 54 if is_crit else 38
	label.outline_size = 10
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.95)
	var text_val := str(int(round(amount)))
	if is_crit:
		label.text = "CRIT %s!" % text_val
		label.modulate = Color(1.0, 0.9, 0.15)
	else:
		label.text = text_val
		label.modulate = WeaponData.get_element_color(element)
	parent.add_child(label)
	label.global_position = world_pos + Vector3(randf_range(-0.25, 0.25), 0.25, randf_range(-0.25, 0.25))
	label._velocity = Vector3(randf_range(-0.6, 0.6), label.rise_speed, randf_range(-0.6, 0.6))


func _process(delta: float) -> void:
	_age += delta
	global_position += _velocity * delta
	_velocity.y = move_toward(_velocity.y, 0.2, delta * 2.2)
	var alpha := clampf(1.0 - (_age / lifetime), 0.0, 1.0)
	modulate.a = alpha
	outline_modulate.a = alpha
	if _age >= lifetime:
		queue_free()
