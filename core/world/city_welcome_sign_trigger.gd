extends Area3D
class_name CityWelcomeSignTrigger

## [E]-interactable trigger mounted on each "Welcome to [City]" roadside sign.
## Opens LandmarkInfoUI in City History mode and awards a one-time +25 XP bonus.

const LandmarkInfoUIScript = preload("res://core/ui/landmark_info_ui.gd")

@export var city_id: String = ""
@export var city_name: String = ""
@export var state_code: String = ""
@export var state_name: String = ""

var city_data: Dictionary = {}
var _highlighted: bool = false
var _highlight_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("city_welcome_signs")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	if not city_name.is_empty():
		set_meta("prompt", get_interaction_prompt())


func configure(p_city_data: Dictionary, p_state_code: String, p_state_name: String, p_city_id: String, highlight_mat: StandardMaterial3D = null) -> void:
	city_data = p_city_data.duplicate(true)
	city_name = str(p_city_data.get("name", "")).strip_edges()
	state_code = p_state_code.to_upper()
	state_name = p_state_name
	city_id = p_city_id
	_highlight_mat = highlight_mat
	set_meta("city_id", city_id)
	set_meta("city_name", city_name)
	set_meta("state_code", state_code)
	set_meta("prompt", get_interaction_prompt())


func get_interaction_prompt() -> String:
	return "[E] Read City History: %s" % city_name if not city_name.is_empty() else "[E] Read City History"


func set_highlighted(enabled: bool) -> void:
	_highlighted = enabled
	if _highlight_mat != null:
		_highlight_mat.emission_energy_multiplier = 3.2 if enabled else 1.35


func interact(_player: Node = null) -> String:
	var ui := _find_or_create_landmark_ui()
	if ui == null:
		return "[CITY] %s, %s" % [city_name, state_code]
	var payload := city_data.duplicate(true)
	payload["city_id"] = city_id
	var save_mgr := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var newly_discovered := bool(ui.call("open_city_plaque", payload, state_code, state_name, save_mgr))
	if newly_discovered:
		return "[DISCOVERY] +25 XP — Discovered %s, %s!" % [city_name, state_code]
	return "[HISTORY] Reading %s, %s historical marker." % [city_name, state_code]


func _find_or_create_landmark_ui() -> Node:
	if not is_inside_tree():
		return null
	var existing := get_tree().get_first_node_in_group("landmark_info_ui")
	if existing != null and is_instance_valid(existing):
		return existing
	var scene := get_tree().current_scene
	if scene != null:
		var ui := LandmarkInfoUIScript.new()
		ui.name = "LandmarkInfoUI"
		scene.add_child(ui)
		return ui
	return null
