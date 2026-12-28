class_name HealthComponent
extends Node

signal health_changed(current: float, maximum: float)
signal shield_changed(current: float, maximum: float)
signal damaged(amount: float, element: WeaponData.Element, is_crit: bool, hit_position: Vector3)
signal died

@export var max_health: float = 100.0
@export var max_shield: float = 60.0
@export var shield_regen_rate: float = 18.0
@export var shield_regen_delay: float = 3.5
@export var is_armored: bool = false

var current_health: float = 100.0
var current_shield: float = 60.0
var _time_since_hit: float = 0.0
var _dead: bool = false


func _ready() -> void:
	current_health = max_health
	current_shield = max_shield
	health_changed.emit(current_health, max_health)
	shield_changed.emit(current_shield, max_shield)


func _process(delta: float) -> void:
	if _dead or max_shield <= 0.0:
		return
	_time_since_hit += delta
	if _time_since_hit >= shield_regen_delay and current_shield < max_shield:
		current_shield = min(max_shield, current_shield + shield_regen_rate * delta)
		shield_changed.emit(current_shield, max_shield)


func apply_damage(
	raw_amount: float,
	element: WeaponData.Element = WeaponData.Element.KINETIC,
	is_crit: bool = false,
	hit_position: Vector3 = Vector3.ZERO
) -> float:
	if _dead:
		return 0.0

	_time_since_hit = 0.0
	var remaining := raw_amount
	var total_dealt := 0.0

	if current_shield > 0.0:
		var shield_mult := _get_shield_multiplier(element)
		var shield_dmg := remaining * shield_mult
		var absorbed := minf(current_shield, shield_dmg)
		current_shield -= absorbed
		total_dealt += absorbed
		shield_changed.emit(current_shield, max_shield)
		if shield_dmg > absorbed:
			remaining = (shield_dmg - absorbed) / maxf(shield_mult, 0.01)
		else:
			remaining = 0.0

	if remaining > 0.0:
		var body_mult := _get_body_multiplier(element)
		var hp_dmg := remaining * body_mult
		current_health = maxf(0.0, current_health - hp_dmg)
		total_dealt += hp_dmg
		health_changed.emit(current_health, max_health)

	damaged.emit(total_dealt, element, is_crit, hit_position)

	if current_health <= 0.0 and not _dead:
		_dead = true
		died.emit()

	return total_dealt


func heal(amount: float) -> void:
	if _dead:
		return
	current_health = minf(max_health, current_health + amount)
	health_changed.emit(current_health, max_health)


func _get_shield_multiplier(element: WeaponData.Element) -> float:
	match element:
		WeaponData.Element.SHOCK: return 1.85
		WeaponData.Element.INCENDIARY: return 0.75
		WeaponData.Element.CORROSIVE: return 0.75
		_: return 1.0


func _get_body_multiplier(element: WeaponData.Element) -> float:
	if is_armored:
		match element:
			WeaponData.Element.CORROSIVE: return 1.75
			WeaponData.Element.CRYO: return 1.2
			WeaponData.Element.INCENDIARY: return 0.7
			_: return 0.85
	else:
		match element:
			WeaponData.Element.INCENDIARY: return 1.65
			WeaponData.Element.SHOCK: return 0.9
			WeaponData.Element.CORROSIVE: return 0.85
			_: return 1.0
