extends Node
class_name CoreHealthComponent

## Tracks BIO, SHIELD, and ARMOR health for a unit.
## Emits signals for UI updates and gameplay events.

signal health_changed(current_bio: float, max_bio: float, current_shield: float, max_shield: float, current_armor: float, max_armor: float)
signal shield_changed(current_shield: float, max_shield: float)
signal armor_changed(current_armor: float, max_armor: float)
signal died(owner_node: Node, killer: Node)

@export var max_bio: float = 100.0
@export var max_shield: float = 50.0
@export var max_armor: float = 50.0

var current_bio: float = 100.0
var current_shield: float = 50.0
var current_armor: float = 50.0

var _owner: Node = null
var _killer: Node = null

## Simple status effects (DoT / Slow)
var _dot_timer: float = 0.0
var _dot_tick_timer: float = 0.0
var _dot_damage: float = 0.0
var _dot_element: DamageTypes.Element = DamageTypes.Element.KINETIC

func _ready() -> void:
	_owner = get_parent()
	current_bio = max_bio
	current_shield = max_shield
	current_armor = max_armor
	_emit_vitals()

func _process(delta: float) -> void:
	if _dot_timer > 0.0:
		_dot_timer -= delta
		_dot_tick_timer -= delta
		if _dot_tick_timer <= 0.0:
			apply_damage(_dot_damage, _dot_element, _owner)
			_dot_tick_timer = 1.0 
			if _dot_timer <= 0.0:
				_dot_timer = 0.0
				_dot_tick_timer = 0.0

func apply_damage(amount: float, element: DamageTypes.Element, source: Node) -> void:
	if current_bio <= 0.0 and current_shield <= 0.0 and current_armor <= 0.0:
		return
		
	_killer = source
	
	# 1. Shield first
	if current_shield > 0.0:
		var shield_mult = DamageTypes.get_multiplier(element, "SHIELD")
		var damage_to_shield = amount * shield_mult
		
		if damage_to_shield <= current_shield:
			current_shield -= damage_to_shield
			_emit_vitals()
			return
		else:
			amount -= (current_shield / shield_mult)
			current_shield = 0.0
			_emit_shield_changed()

	# 2. Armor second
	if current_armor > 0.0:
		var armor_mult = DamageTypes.get_multiplier(element, "ARMOR")
		var damage_to_armor = amount * armor_mult
		
		if damage_to_armor <= current_armor:
			current_armor -= damage_to_armor
			_emit_vitals()
			return
		else:
			amount -= (current_armor / armor_mult)
			current_armor = 0.0
			_emit_armor_changed()

	# 3. Bio last
	var bio_mult = DamageTypes.get_multiplier(element, "BIO")
	current_bio -= (amount * bio_mult)
	current_bio = maxf(0.0, current_bio)
	_emit_vitals()

	if current_bio <= 0.0 and current_shield <= 0.0 and current_armor <= 0.0:
		_on_death()

func _on_death() -> void:
	var owner_tags: PackedStringArray = []
	if _owner and _owner.has_method("get_tags"):
		owner_tags = _owner.get_tags()

	# Autoload identifiers do not resolve under `godot --script` test runs
	# (autoloads are not registered when a SceneTree script is the main loop),
	# so look the bus up at runtime and degrade gracefully when absent.
	var sb = get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("enemy_killed", "", owner_tags, _owner)
	died.emit(_owner, _killer)
	queue_free()

func _emit_vitals() -> void:
	health_changed.emit(current_bio, max_bio, current_shield, max_shield, current_armor, max_armor)

func _emit_shield_changed() -> void:
	shield_changed.emit(current_shield, max_shield)

func _emit_armor_changed() -> void:
	armor_changed.emit(current_armor, max_armor)

## Applies a Damage-over-Time effect
func apply_dot(amount: float, element: DamageTypes.Element, duration: float) -> void:
	var ticks = maxf(1.0, floor(duration))
	_dot_damage = amount / ticks
	_dot_element = element
	_dot_timer = duration
	_dot_tick_timer = 1.0
