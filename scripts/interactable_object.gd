extends StaticBody3D
class_name InteractableObject

@export var display_name: String = "Wasteland Object"
@export var action_verb: String = "Examine"
@export_multiline var inspect_message: String = "A rusted relic from before the bombs fell."
@export var is_locked: bool = false
@export var required_lockpick: int = 25

@onready var mesh_instance: MeshInstance3D = get_node_or_null("MeshInstance3D")
var _base_material: StandardMaterial3D = null


func _ready() -> void:
	if mesh_instance and mesh_instance.get_active_material(0) is StandardMaterial3D:
		_base_material = mesh_instance.get_active_material(0).duplicate()
		mesh_instance.set_surface_override_material(0, _base_material)


func get_interaction_prompt() -> String:
	if is_locked:
		return "[E] Unlock %s (Lockpick %d)" % [display_name, required_lockpick]
	return "[E] %s %s" % [action_verb, display_name]


func set_highlighted(enabled: bool) -> void:
	if _base_material == null:
		return
	_base_material.emission_enabled = enabled
	if enabled:
		_base_material.emission = Color(0.2, 0.85, 0.35)
		_base_material.emission_energy_multiplier = 0.45


func interact(_actor: Node) -> String:
	if is_locked:
		is_locked = false
		return "Bypassed lock on %s! %s" % [display_name, inspect_message]
	return "%s: %s" % [display_name, inspect_message]
