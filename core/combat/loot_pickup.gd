class_name CoreLootPickup
extends StaticBody3D

## T05: Procedural loot drop — rarity beam, bobbing weapon box, and a
## weapon-compare prompt. Enemy deaths (core/enemies/enemy_base.gd) and
## supply crates (core/combat/supply_crate.gd) spawn instances of the
## paired scene. The player's interact ray drives
## get_interaction_prompt()/set_highlighted(); interact() feeds the
## weapon into the player's 4-slot loadout.

@export var weapon: ProceduralWeaponData = null

@onready var _weapon_box: MeshInstance3D = get_node_or_null("WeaponBox") as MeshInstance3D
@onready var _beam: MeshInstance3D = get_node_or_null("RarityBeam") as MeshInstance3D

var _time: float = 0.0
var _beam_base_emission: float = 0.6
var _beam_highlight_emission: float = 1.6


func _ready() -> void:
	add_to_group("loot_pickups")
	if weapon == null:
		weapon = ProceduralWeaponGenerator.generate()
	_apply_rarity_visuals()


func _process(delta: float) -> void:
	_time += delta
	if _weapon_box:
		_weapon_box.position.y = 0.35 + sin(_time * 2.4) * 0.06
		_weapon_box.rotate_y(delta * 1.6)


func get_interaction_prompt() -> String:
	if weapon == null:
		return ""
	var drop_dps := _dps(weapon)
	return "[E] Pick up %s %s | DPS %.1f%s" % [
		ProceduralWeaponData.rarity_name(weapon.rarity),
		weapon.display_name,
		drop_dps,
		_compare_text(),
	]


func set_highlighted(enabled: bool) -> void:
	if _beam == null:
		return
	var mat := _beam.material_override as StandardMaterial3D
	if mat:
		mat.emission_energy_multiplier = _beam_highlight_emission if enabled else _beam_base_emission


func interact(interactor: Node) -> String:
	var drop := weapon
	weapon = null
	queue_free()
	if interactor and interactor.has_method("pickup_procedural_weapon"):
		interactor.call("pickup_procedural_weapon", drop)
		if drop:
			return "Recovered %s %s." % [ProceduralWeaponData.rarity_name(drop.rarity), drop.display_name]
	return ""


func _apply_rarity_visuals() -> void:
	if weapon == null:
		return
	var color := WeaponData.get_rarity_color(int(weapon.rarity))
	if _weapon_box:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.2
		_weapon_box.material_override = mat
	if _beam:
		var beam_mat := StandardMaterial3D.new()
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
		beam_mat.emission_enabled = true
		beam_mat.emission = color
		beam_mat.emission_energy_multiplier = _beam_base_emission
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam.material_override = beam_mat


func _dps(w: ProceduralWeaponData) -> float:
	return w.damage * w.fire_rate


func _compare_text() -> String:
	var current := _player_active_weapon()
	if current == null:
		return "  (no weapon equipped)"
	var current_dps := _dps(current)
	var delta := _dps(weapon) - current_dps
	var pct := 0.0 if is_zero_approx(current_dps) else (delta / current_dps) * 100.0
	return "  vs %s: %+.1f DPS (%+.1f%%)" % [current.display_name, delta, pct]


func _player_active_weapon() -> ProceduralWeaponData:
	if get_tree() == null:
		return null
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_method("get_active_weapon"):
		return player.call("get_active_weapon") as ProceduralWeaponData
	return null