class_name LootPickup
extends StaticBody3D

@export var weapon: WeaponData

@onready var beam_mesh: MeshInstance3D = $RarityBeam
@onready var crate_mesh: MeshInstance3D = $WeaponBox

var _highlighted: bool = false
var _bob_time: float = 0.0
var _base_y: float = 0.0


func _ready() -> void:
	if weapon == null:
		weapon = WeaponGenerator.generate(1)
	_base_y = crate_mesh.position.y
	_apply_rarity_visuals()


func _process(delta: float) -> void:
	_bob_time += delta
	crate_mesh.position.y = _base_y + sin(_bob_time * 3.0) * 0.08
	crate_mesh.rotate_y(delta * 1.4)


func _apply_rarity_visuals() -> void:
	var c := WeaponData.get_rarity_color(weapon.rarity)
	if beam_mesh:
		var beam_mat := StandardMaterial3D.new()
		beam_mat.albedo_color = Color(c.r, c.g, c.b, 0.42)
		beam_mat.emission_enabled = true
		beam_mat.emission = c
		beam_mat.emission_energy_multiplier = 2.6
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam_mesh.material_override = beam_mat
	if crate_mesh:
		var box_mat := StandardMaterial3D.new()
		box_mat.albedo_color = c
		box_mat.roughness = 0.35
		box_mat.metallic = 0.4
		box_mat.emission_enabled = _highlighted
		box_mat.emission = c
		box_mat.emission_energy_multiplier = 1.4
		crate_mesh.material_override = box_mat


func get_interaction_prompt() -> String:
	var r := WeaponData.get_rarity_name(weapon.rarity)
	return "[E] Pick up %s %s (%s, %.0f DPS)" % [
		r, weapon.display_name, weapon.manufacturer, weapon.get_dps()
	]


func set_highlighted(enabled: bool) -> void:
	_highlighted = enabled
	_apply_rarity_visuals()


func interact(interactor: Node) -> String:
	var msg := "Picked up %s (%s)" % [weapon.display_name, WeaponData.get_rarity_name(weapon.rarity)]
	if interactor and interactor.has_method("pickup_weapon"):
		interactor.pickup_weapon(weapon)
	queue_free()
	return msg
