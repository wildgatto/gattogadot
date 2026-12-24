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

var _highlight_materials: Array[StandardMaterial3D] = []


func _ready() -> void:
	_collect_materials(self)


func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var count := mi.get_surface_override_material_count()
		for i in range(count):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var dup := (mat as StandardMaterial3D).duplicate()
				mi.set_surface_override_material(i, dup)
				_highlight_materials.append(dup)
	for child in node.get_children():
		_collect_materials(child)


func get_interaction_prompt() -> String:
	if is_locked:
		return "[E] Override %s (Hack %d)" % [display_name, required_lockpick]
	return "[E] %s %s" % [action_verb, display_name]


func set_highlighted(enabled: bool) -> void:
	for mat in _highlight_materials:
		mat.emission_enabled = enabled
		if enabled:
			mat.emission = Color(0.18, 0.92, 0.55)
			mat.emission_energy_multiplier = 0.65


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
