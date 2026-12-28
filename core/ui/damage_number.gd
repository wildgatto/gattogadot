class_name DamageNumber3D
extends Node3D

## M5 Phase 5B: Floating 3D combat number popup, color-coded by element with
## bold callouts for CRIT, SHIELD CRITICAL, and IMMUNE / RESIST.

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(1.0, 1.0, 1.0),
	"INCENDIARY": Color(1.0, 0.45, 0.12),
	"SHOCK": Color(0.18, 0.90, 1.0),
	"CORROSIVE": Color(0.55, 1.0, 0.2),
	"CRYO": Color(0.70, 0.95, 1.0),
	"RADIATION": Color(0.95, 0.25, 0.85),
}

@export var rise_speed: float = 1.65
@export var lifetime: float = 0.85

var _label: Label3D = null
var _elapsed: float = 0.0
var _drift: Vector3 = Vector3.ZERO


func _ready() -> void:
	_label = get_node_or_null("Label3D") as Label3D
	if _label == null:
		_label = Label3D.new()
		_label.name = "Label3D"
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.font_size = 44
		_label.outline_size = 8
		add_child(_label)
	_drift = Vector3(randf_range(-0.4, 0.4), rise_speed, randf_range(-0.4, 0.4))


static func get_element_color(element_name: String) -> Color:
	return ELEMENT_COLORS.get(element_name.to_upper(), Color.WHITE)


static func format_callout(amount: float, is_crit: bool = false, is_shield_crit: bool = false, resistance_tag: String = "") -> String:
	var upper_tag := resistance_tag.to_upper()
	if upper_tag == "IMMUNE":
		return "IMMUNE"
	var base := str(int(round(amount)))
	if is_shield_crit:
		return "SHIELD CRITICAL!\n%s" % base
	if is_crit:
		return "CRIT! %s" % base
	if upper_tag == "RESIST":
		return "RESIST %s" % base
	return base


func setup(amount: float, element_name: String = "KINETIC", is_crit: bool = false, is_shield_crit: bool = false, resistance_tag: String = "") -> void:
	if _label == null:
		_label = get_node_or_null("Label3D") as Label3D
	if _label == null:
		return
	var col := get_element_color(element_name)
	if resistance_tag.to_upper() == "IMMUNE":
		col = Color(0.75, 0.78, 0.85)
	elif is_crit:
		col = Color(1.0, 0.78, 0.12)
	_label.text = format_callout(amount, is_crit, is_shield_crit, resistance_tag)
	_label.modulate = col
	_label.outline_modulate = Color(0.06, 0.04, 0.08, 1.0)
	_label.outline_size = 14 if (is_crit or is_shield_crit) else 10
	_label.font_size = 64 if is_crit else (56 if is_shield_crit else 42)
	if is_crit or is_shield_crit:
		scale = Vector3.ONE * 1.45
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector3.ONE * 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		scale = Vector3.ONE


func _process(delta: float) -> void:
	_elapsed += delta
	global_position += _drift * delta
	_drift.y = maxf(_drift.y - 1.2 * delta, 0.25)
	if _label:
		var t := clampf(_elapsed / maxf(lifetime, 0.01), 0.0, 1.0)
		_label.modulate.a = 1.0 - t * t
	if _elapsed >= lifetime:
		queue_free()
