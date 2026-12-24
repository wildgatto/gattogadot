extends StaticBody3D
class_name InteractableObject

@export var object_id: String = ""
@export var tags: PackedStringArray = PackedStringArray()
@export var display_name: String = "OmniSynergy Object"
@export var action_verb: String = "Examine"
@export_multiline var inspect_message: String = "A corporate relic left behind after the breach."
@export var is_locked: bool = false
@export var required_lockpick: int = 25
@export var opens_nexus_terminal: bool = false

@onready var mesh_instance: MeshInstance3D = get_node_or_null("MeshInstance3D")
var _base_material: StandardMaterial3D = null


func _ready() -> void:
	if mesh_instance and mesh_instance.get_active_material(0) is StandardMaterial3D:
		_base_material = mesh_instance.get_active_material(0).duplicate()
		mesh_instance.set_surface_override_material(0, _base_material)


func get_interaction_prompt() -> String:
	if is_locked:
		return "[E] Override %s (Hack %d)" % [display_name, required_lockpick]
	return "[E] %s %s" % [action_verb, display_name]


func set_highlighted(enabled: bool) -> void:
	if _base_material == null:
		return
	_base_material.emission_enabled = enabled
	if enabled:
		_base_material.emission = Color(0.2, 0.85, 0.35)
		_base_material.emission_energy_multiplier = 0.45


func interact(actor: Node) -> String:
	if is_locked:
		is_locked = false
		SignalBus.objective_event.emit("unlock", object_id, tags, actor)
		if opens_nexus_terminal:
			SignalBus.nexus_terminal_opened.emit(self)
		return "Bypassed lock on %s! %s" % [display_name, inspect_message]
	SignalBus.objective_event.emit("interact", object_id, tags, actor)
	if opens_nexus_terminal:
		SignalBus.nexus_terminal_opened.emit(self)
	return "%s: %s" % [display_name, inspect_message]
