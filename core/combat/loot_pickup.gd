class_name CoreLootPickup
extends StaticBody3D

## T05 + M5 Phase 5A: Procedural loot drop — tall translucent additive rarity beam,
## pulsing ground ring, bobbing weapon box, and a weapon-compare prompt.

const ShieldSystemScript = preload("res://core/combat/shield_system.gd")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const WeaponViewmodelScript = preload("res://core/combat/weapon_viewmodel.gd")

const AMMO_CRATE_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_ammo_crate.glb"
const MED_INJECTOR_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_med_injector.glb"
const LEGENDARY_CHEST_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_loot_chest_legendary.glb"

var weapon: ProceduralWeaponData = null
var shield_core_id: String = ""
var pickup_kind: String = "weapon" # "weapon" | "ammo" | "med" | "shield_core"

@onready var _weapon_box: MeshInstance3D = get_node_or_null("WeaponBox") as MeshInstance3D
@onready var _beam: MeshInstance3D = get_node_or_null("RarityBeam") as MeshInstance3D
@onready var _ground_ring: MeshInstance3D = get_node_or_null("GroundRing") as MeshInstance3D

var _time: float = 0.0
var _beam_base_emission: float = 3.6
var _beam_highlight_emission: float = 5.2
var _current_rarity_color: Color = Color.WHITE
var _pickup_card: Label3D = null


func _ready() -> void:
	add_to_group("loot_pickups")
	if weapon == null and shield_core_id.is_empty():
		weapon = ProceduralWeaponGenerator.generate()
	_apply_rarity_visuals()
	_build_pickup_card()


func _process(delta: float) -> void:
	_time += delta
	if _weapon_box:
		_weapon_box.position.y = 0.35 + sin(_time * 2.4) * 0.06
		_weapon_box.rotate_y(delta * 1.6)
	if _ground_ring:
		var pulse := 1.0 + sin(_time * 3.8) * 0.14
		_ground_ring.scale = Vector3(pulse, 1.0, pulse)
	_update_pickup_card()


static func get_rarity_beam_color(rarity: int) -> Color:
	match rarity:
		0: return Color(0.86, 0.88, 0.92) # Common (white/gray)
		1: return Color(0.18, 0.92, 0.44) # Uncommon (emerald green)
		2: return Color(0.16, 0.62, 1.0)  # Rare (electric blue)
		3: return Color(0.72, 0.28, 1.0)  # Epic (violet)
		4: return Color(1.0, 0.68, 0.10)  # Legendary (orange/gold)
		_: return Color(0.86, 0.88, 0.92)


func _build_pickup_card() -> void:
	_pickup_card = Label3D.new()
	_pickup_card.name = "FloatingPickupCard"
	_pickup_card.position = Vector3(0.0, 1.45, 0.0)
	_pickup_card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_pickup_card.font_size = 24
	_pickup_card.pixel_size = 0.0065
	_pickup_card.outline_size = 6
	_pickup_card.visible = false
	add_child(_pickup_card)


func _update_pickup_card() -> void:
	if _pickup_card == null or not is_inside_tree():
		return
	if weapon == null and shield_core_id.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		_pickup_card.visible = false
		return
	var dist := global_position.distance_to(player.global_position)
	if dist > 7.5:
		_pickup_card.visible = false
		return
	_pickup_card.visible = true
	if not shield_core_id.is_empty():
		var spec: Dictionary = ShieldSystemScript.CORE_SPECS.get(shield_core_id, {})
		_pickup_card.modulate = spec.get("color", Color(0.22, 0.92, 1.0)) as Color
		_pickup_card.text = "%s\n[SHIELD CORE]\n[E] Equip & Unlock" % str(spec.get("name", shield_core_id.capitalize())).to_upper()
		return
	var elem_name := "KINETIC"
	if weapon.element >= 0 and weapon.element < ProceduralWeaponData.ELEMENT_NAMES.size():
		elem_name = ProceduralWeaponData.ELEMENT_NAMES[weapon.element]
	_pickup_card.modulate = _current_rarity_color.lerp(Color.WHITE, 0.25)
	_pickup_card.text = "%s\n[%s] %s | DPS %.1f%s\n[E] Pick Up" % [
		weapon.display_name,
		ProceduralWeaponData.rarity_name(weapon.rarity).to_upper(),
		elem_name,
		_dps(weapon),
		_compare_text(),
	]


func get_interaction_prompt() -> String:
	if not shield_core_id.is_empty():
		var spec: Dictionary = ShieldSystemScript.CORE_SPECS.get(shield_core_id, {})
		return "[E] Equip Shield Core: %s" % str(spec.get("name", shield_core_id.capitalize()))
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
		var mult := 1.8 if enabled else 1.25
		mat.albedo_color = Color(_current_rarity_color.r * mult, _current_rarity_color.g * mult, _current_rarity_color.b * mult, 0.7)


func interact(interactor: Node) -> String:
	if not shield_core_id.is_empty():
		var cid := shield_core_id
		shield_core_id = ""
		var spec: Dictionary = ShieldSystemScript.CORE_SPECS.get(cid, {})
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("equip_shield_core"):
			sm.call("equip_shield_core", cid)
		if interactor != null and interactor.has_method("equip_shield_core"):
			interactor.call("equip_shield_core", cid)
		queue_free()
		return "Equipped Shield Core: %s." % str(spec.get("name", cid.capitalize()))
	var drop := weapon
	weapon = null
	queue_free()
	if interactor and interactor.has_method("pickup_procedural_weapon"):
		interactor.call("pickup_procedural_weapon", drop)
		if drop:
			return "Recovered %s %s." % [ProceduralWeaponData.rarity_name(drop.rarity), drop.display_name]
	return ""


func _apply_rarity_visuals() -> void:
	if not shield_core_id.is_empty():
		var spec: Dictionary = ShieldSystemScript.CORE_SPECS.get(shield_core_id, {})
		_current_rarity_color = spec.get("color", Color(0.22, 0.92, 1.0)) as Color
	elif weapon != null:
		_current_rarity_color = get_rarity_beam_color(int(weapon.rarity))
	else:
		return
	if _weapon_box:
		var glb_path := ""
		if pickup_kind == "ammo":
			glb_path = AMMO_CRATE_GLB_PATH
		elif pickup_kind == "med":
			glb_path = MED_INJECTOR_GLB_PATH
		elif weapon != null:
			var arch: String = WeaponViewmodelScript.resolve_weapon_archetype(weapon)
			if not arch.is_empty() and WeaponViewmodelScript.ARCHETYPE_GLBS.has(arch):
				var candidate := str(WeaponViewmodelScript.ARCHETYPE_GLBS[arch])
				if ResourceLoader.exists(candidate):
					glb_path = candidate
			if glb_path.is_empty() and int(weapon.rarity) >= 4:
				glb_path = LEGENDARY_CHEST_GLB_PATH
		if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
			var glb_node := GLBModelLoader.load_glb(glb_path)
			if glb_node != null:
				glb_node.name = "PickupGLB"
				GLBModelLoader.auto_scale_and_ground(glb_node, 0.72 if pickup_kind != "weapon" else 0.90)
				if weapon != null:
					AssetResolver.apply_cel_style(glb_node, _current_rarity_color)
				add_child(glb_node)
				_weapon_box.visible = false
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _current_rarity_color
		mat.emission_enabled = true
		mat.emission = _current_rarity_color
		mat.emission_energy_multiplier = 1.4
		_weapon_box.material_override = mat
	if _beam == null:
		_beam = MeshInstance3D.new()
		_beam.name = "RarityBeam"
		add_child(_beam)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.22
	cyl.height = 8.5
	_beam.mesh = cyl
	_beam.position = Vector3(0.0, 4.25, 0.0)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(_current_rarity_color.r * 1.25, _current_rarity_color.g * 1.25, _current_rarity_color.b * 1.25, 0.7)
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.render_priority = 1
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.material_override = beam_mat
	if _ground_ring:
		var ring_mat := StandardMaterial3D.new()
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.albedo_color = Color(_current_rarity_color.r * 1.2, _current_rarity_color.g * 1.2, _current_rarity_color.b * 1.2, 0.6)
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mat.render_priority = 1
		_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ground_ring.material_override = ring_mat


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
