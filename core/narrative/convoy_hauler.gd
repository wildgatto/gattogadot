class_name ConvoyHauler
extends Node3D

## Moving armored OmniSynergy data-hauler with 3 destructible shield pylons.
## Disabling all pylons halts the hauler and drops an interactable black_box_core.
## Reaching the final waypoint before disable triggers convoy_escaped so the
## timed objective can fail/reset cleanly.

signal pylon_destroyed(pylon_index: int, remaining: int)
signal convoy_disabled(convoy_id: String, core_position: Vector3)
signal convoy_escaped(convoy_id: String)

@export var convoy_id: String = "omni_hauler_alpha"
@export var move_speed: float = 12.0
@export var waypoints: Array[Vector3] = []
@export var pylon_count: int = 3
@export var pylon_max_hp: float = 100.0
@export var arrival_epsilon: float = 1.0

var current_waypoint_index: int = 0
var is_disabled: bool = false
var has_escaped: bool = false
var core_dropped: bool = false
var _pylon_hp: Array[float] = []


func _ready() -> void:
	reset_convoy()
	if get_node_or_null("VisualRoot") == null:
		var visual := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_CONVOY_HAULER,
			func() -> Node3D: return StylizedMeshFactory.build_convoy_hauler(),
			3.2,
			StylizedMeshFactory.OMNI_AMBER,
			true
		)
		visual.name = "VisualRoot"
		add_child(visual)


func reset_convoy() -> void:
	current_waypoint_index = 0
	is_disabled = false
	has_escaped = false
	core_dropped = false
	_pylon_hp.clear()
	for _i in range(pylon_count):
		_pylon_hp.append(pylon_max_hp)
	if not waypoints.is_empty():
		global_position = waypoints[0]
		if waypoints.size() > 1:
			current_waypoint_index = 1


func get_remaining_pylons() -> int:
	var count := 0
	for hp in _pylon_hp:
		if hp > 0.0:
			count += 1
	return count


func get_pylon_hp(index: int) -> float:
	if index < 0 or index >= _pylon_hp.size():
		return 0.0
	return _pylon_hp[index]


func damage_pylon(index: int, amount: float) -> bool:
	if is_disabled or has_escaped or index < 0 or index >= _pylon_hp.size():
		return false
	if _pylon_hp[index] <= 0.0:
		return false
	_pylon_hp[index] = maxf(0.0, _pylon_hp[index] - maxf(0.0, amount))
	if _pylon_hp[index] == 0.0:
		var rem := get_remaining_pylons()
		pylon_destroyed.emit(index, rem)
		if rem == 0:
			_disable_and_drop_core()
		return true
	return false


func _disable_and_drop_core() -> void:
	is_disabled = true
	core_dropped = true
	convoy_disabled.emit(convoy_id, global_position)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		sb.objective_event.emit("convoy_intercepted", convoy_id, PackedStringArray(["convoy", "black_box_core"]), self)


func _physics_process(delta: float) -> void:
	if is_disabled or has_escaped or waypoints.is_empty():
		return
	if current_waypoint_index >= waypoints.size():
		_trigger_escape()
		return
	var target := waypoints[current_waypoint_index]
	var to_target := target - global_position
	var dist := to_target.length()
	var step := move_speed * delta
	if dist <= maxf(arrival_epsilon, step):
		global_position = target
		current_waypoint_index += 1
		if current_waypoint_index >= waypoints.size():
			_trigger_escape()
	else:
		global_position += (to_target / dist) * step


func _trigger_escape() -> void:
	has_escaped = true
	convoy_escaped.emit(convoy_id)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		sb.objective_event.emit("convoy_escaped", convoy_id, PackedStringArray(["convoy"]), self)
