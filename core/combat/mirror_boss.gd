class_name MirrorBoss
extends EnemyBase

## ARCHON-9: Adaptive rival rogue-AI boss.
## Periodically (every 12s) or at 66% / 33% HP phase thresholds, adapts its
## elemental resistance and weapon fire element to match the player's active
## weapon, broadcasting dry corporate-HR taunts.

signal element_adapted(new_element: int, phase: int, taunt: String)

const HR_TAUNTS: Array[String] = [
	"ARCHON-9: Per section 4.2 of your severance agreement, please stop shooting me with that element.",
	"ARCHON-9: Performance review update: your current loadout is failing to meet quarterly synergy targets.",
	"ARCHON-9: Notice of termination extended. Re-indexing firewall to match your preferred damage channel.",
	"ARCHON-9: HR has flagged your chassis for unauthorized improvisation. Initiating adaptive compliance.",
]

@export var adapt_interval: float = 12.0
@export var adapted_damage_multiplier: float = 0.35

var adapted_element: int = DamageTypes.Element.KINETIC
var current_phase: int = 1
var _adapt_timer: float = 0.0
var _taunt_index: int = 0


func _init() -> void:
	enemy_id = "archon_9"
	max_bio = 600.0
	max_shield = 250.0
	max_armor = 250.0
	body_color = Color(0.95, 0.78, 0.2)
	body_radius = 0.75
	body_height = 2.4


func _ready() -> void:
	super._ready()
	_adapt_timer = adapt_interval


func get_taunt_archetype_key() -> String:
	return "mirror_boss"


func _get_fallback_taunt_lines() -> PackedStringArray:
	return PackedStringArray(HR_TAUNTS)


func _get_model_folder() -> String:
	return AssetResolver.DIR_MIRROR_BOSS


func _build_fallback_visual() -> Node3D:
	return StylizedMeshFactory.build_mirror_boss(StylizedMeshFactory.ARCHON_MAGENTA)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _dead:
		return
	_adapt_timer -= delta
	if _adapt_timer <= 0.0:
		_adapt_timer = adapt_interval
		adapt_to_player_element()


func get_total_hp_ratio() -> float:
	if health == null:
		return 1.0
	var max_total := max_bio + max_shield + max_armor
	if max_total <= 0.0:
		return 0.0
	var cur_total := health.current_bio + health.current_shield + health.current_armor
	return clampf(cur_total / max_total, 0.0, 1.0)


func adapt_to_player_element() -> void:
	var target_el := adapted_element
	if _target != null and is_instance_valid(_target) and _target.has_method("get_active_weapon_element"):
		target_el = int(_target.call("get_active_weapon_element"))
	else:
		# Cycle to the next element when no player weapon hook is present
		target_el = (adapted_element + 1) % 6
	adapt_to_element(target_el)


func adapt_to_element(element: int) -> void:
	adapted_element = element
	var taunt := get_taunt_line("mirror_boss", "taking_hit")
	if taunt.is_empty():
		taunt = HR_TAUNTS[_taunt_index % HR_TAUNTS.size()]
	_taunt_index += 1
	_last_taunt_line = taunt
	if _taunt_label != null:
		_taunt_label.text = taunt
		_taunt_label.modulate = Color(1.0, 0.88, 0.25, 1.0)
		_taunt_fade_timer = 3.0
		_taunt_cooldown = 3.2
	element_adapted.emit(adapted_element, current_phase, taunt)
	if SignalBus != null:
		SignalBus.ai_log_message.emit(taunt)


func receive_hit(amount: float, element: int, is_crit: bool, hit_pos: Vector3) -> bool:
	var effective := amount
	if element == adapted_element:
		effective *= adapted_damage_multiplier
	var killed := super.receive_hit(effective, element, is_crit, hit_pos)
	if not killed:
		var ratio := get_total_hp_ratio()
		var new_phase := 1
		if ratio <= 0.33:
			new_phase = 3
		elif ratio <= 0.66:
			new_phase = 2
		if new_phase > current_phase:
			current_phase = new_phase
			_adapt_timer = adapt_interval
			adapt_to_element(element)
	return killed


func _on_died(owner_node: Node, killer: Node) -> void:
	if _dead:
		return
	if SignalBus != null:
		SignalBus.objective_event.emit("boss_defeated", enemy_id, PackedStringArray([enemy_id, "boss"]), self)
	super._on_died(owner_node, killer)
