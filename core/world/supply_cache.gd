class_name SupplyCache
extends StaticBody3D

## Roadside Supply Cache ([E] interactable).
## Pops open with a light flare, restores partial ammo & shields, and drops currency or weapon loot.
## Loads prop_megacorp_loot_crate.glb via AssetResolver if present, falling back to a glowing crate mesh.

signal cache_opened(cache: SupplyCache, summary: String)

const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const PROPS_DIR: String = "res://packs/base_campaign/assets/models/props"
const PROPS_AND_UNITS_DIR: String = "res://packs/base_campaign/assets/models/props_and_units"
const AMMO_CRATE_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_ammo_crate.glb"
const LEGENDARY_CHEST_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_loot_chest_legendary.glb"
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")

var is_opened: bool = false
var _crate_visual: Node3D = null
var _flare_light: OmniLight3D = null
var _seal_ring: MeshInstance3D = null


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("supply_caches")
	_build_visuals()


func get_interaction_prompt() -> String:
	return "" if is_opened else "[E] OPEN SUPPLY CACHE"


func interact(actor: Node = null) -> String:
	if is_opened:
		return ""
	is_opened = true
	remove_from_group("interactables")
	remove_from_group("supply_caches")
	_play_open_flare()

	var player := actor
	if player == null and get_tree() != null:
		player = get_tree().get_first_node_in_group("player")

	_restore_ammo_and_shields(player)
	if is_inside_tree():
		var chaos_mgr := get_tree().get_first_node_in_group("chaos_events")
		if chaos_mgr != null and chaos_mgr.has_method("try_trigger_mimic"):
			if bool(chaos_mgr.call("try_trigger_mimic", global_position, get_parent())):
				cache_opened.emit(self, "AMBUSH! Vending Kiosk turned into a Mimic-Bot!")
				return "AMBUSH! Vending Kiosk turned into a Mimic-Bot!"
	var reward_summary := _grant_bonus_reward()
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_recharge_chime"):
		am.call("play_recharge_chime")

	var msg := "Supply Cache opened: +Ammo, +Shields, %s" % reward_summary
	cache_opened.emit(self, msg)
	return msg


func _restore_ammo_and_shields(player: Node) -> void:
	if player == null:
		return
	var hc: Variant = player.get("health_component")
	if hc != null:
		var max_shd: float = float(hc.get("max_shield"))
		var cur_shd: float = float(hc.get("current_shield"))
		hc.set("current_shield", minf(max_shd, cur_shd + max_shd * 0.35))
		if player.has_method("_on_vitals_changed"):
			player.call("_on_vitals_changed", 0.0, 0.0)

	var ammo_arr: Variant = player.get("_ammo_in_mag")
	var loadout_arr: Variant = player.get("_loadout")
	if ammo_arr is Array and loadout_arr is Array:
		var ammos := ammo_arr as Array
		var loadout := loadout_arr as Array
		for i in range(mini(ammos.size(), loadout.size())):
			var w: Variant = loadout[i]
			if w != null:
				var mag := int(w.get("magazine_size"))
				ammos[i] = mini(mag, int(ammos[i]) + maxi(int(ceil(float(mag) * 0.5)), 1))
		if player.has_method("_emit_loadout"):
			player.call("_emit_loadout")


func _grant_bonus_reward() -> String:
	var sm := get_node_or_null("/root/SaveManager")
	if randf() < 0.6:
		var credits := randi_range(35, 80)
		if sm != null:
			if sm.has_method("add_credits"):
				sm.call("add_credits", credits)
			if sm.has_method("add_xp"):
				sm.call("add_xp", 20)
		return "+%d CR" % credits
	_drop_weapon_mod_pickup()
	return "Weapon Mod Drop"


func _drop_weapon_mod_pickup() -> void:
	var parent := get_parent()
	if parent == null and get_tree() != null:
		parent = get_tree().current_scene
	if parent == null or LootPickupScene == null:
		return
	var pickup := LootPickupScene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	var w := ProceduralWeaponGenerator.generate()
	if w.rarity < ProceduralWeaponData.Rarity.UNCOMMON:
		w.rarity = ProceduralWeaponData.Rarity.UNCOMMON
	pickup.weapon = w
	parent.add_child(pickup)
	var start_pos := global_position + Vector3(0.0, 1.0, 0.0)
	var land_pos := global_position + Vector3(randf_range(-1.2, 1.2), 0.12, randf_range(0.9, 1.8))
	pickup.global_position = start_pos
	var tw := parent.create_tween()
	tw.tween_property(pickup, "global_position:x", land_pos.x, 0.38)
	tw.parallel().tween_property(pickup, "global_position:z", land_pos.z, 0.38)
	tw.parallel().tween_property(pickup, "global_position:y", start_pos.y + 1.1, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pickup, "global_position:y", land_pos.y, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _play_open_flare() -> void:
	if _seal_ring != null:
		_seal_ring.visible = false
	if _crate_visual != null:
		var pop_tw := create_tween()
		pop_tw.tween_property(_crate_visual, "scale", Vector3(1.16, 0.86, 1.16), 0.10)
		pop_tw.tween_property(_crate_visual, "scale", Vector3(1.0, 0.92, 1.0), 0.18)
	if _flare_light != null:
		_flare_light.light_energy = 8.5 if CombatJuice.is_high_quality() else 4.2
		var ltw := create_tween()
		ltw.tween_property(_flare_light, "light_energy", 0.4, 0.85)


func _build_visuals() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(1.25, 0.92, 0.92)
		col.shape = bshape
		col.position = Vector3(0.0, 0.46, 0.0)
		add_child(col)

	if ResourceLoader.exists(LEGENDARY_CHEST_GLB_PATH) and (name.to_lower().contains("legendary") or name.to_lower().contains("boss")):
		_crate_visual = GLBModelLoader.load_glb(LEGENDARY_CHEST_GLB_PATH)
		if _crate_visual != null:
			GLBModelLoader.auto_scale_and_ground(_crate_visual, 1.0)
	if _crate_visual == null and ResourceLoader.exists(AMMO_CRATE_GLB_PATH):
		_crate_visual = GLBModelLoader.load_glb(AMMO_CRATE_GLB_PATH)
		if _crate_visual != null:
			GLBModelLoader.auto_scale_and_ground(_crate_visual, 0.92)
	if _crate_visual == null:
		_crate_visual = AssetResolver.instantiate_preferred_or_fallback(
			PROPS_DIR,
			["prop_megacorp_loot_crate*"],
			_build_fallback_crate_mesh,
			0.92,
			Color(0.18, 0.92, 1.0),
			false
		)
	_crate_visual.name = "SupplyCacheMesh"
	add_child(_crate_visual)

	_seal_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56
	torus.outer_radius = 0.66
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.18, 0.92, 1.0, 0.82)
	rmat.emission_enabled = true
	rmat.emission = Color(0.18, 0.92, 1.0)
	rmat.emission_energy_multiplier = 2.8
	torus.material = rmat
	_seal_ring.mesh = torus
	_seal_ring.position = Vector3(0.0, 0.96, 0.0)
	add_child(_seal_ring)

	_flare_light = OmniLight3D.new()
	_flare_light.light_color = Color(0.24, 0.92, 1.0)
	_flare_light.light_energy = 1.6 if CombatJuice.is_high_quality() else 0.8
	_flare_light.omni_range = 7.5
	_flare_light.position = Vector3(0.0, 1.25, 0.0)
	add_child(_flare_light)


func _build_fallback_crate_mesh() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.16, 0.82, 0.82)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.16, 0.20, 0.26)
	bmat.metallic = 0.78
	bmat.roughness = 0.34
	bmesh.material = bmat
	body.mesh = bmesh
	body.position = Vector3(0.0, 0.41, 0.0)
	root.add_child(body)

	var glow_trim := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(1.20, 0.10, 0.86)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(0.20, 0.92, 1.0)
	tmat.emission_enabled = true
	tmat.emission = Color(0.20, 0.92, 1.0)
	tmat.emission_energy_multiplier = 2.6
	tmesh.material = tmat
	glow_trim.mesh = tmesh
	glow_trim.position = Vector3(0.0, 0.76, 0.0)
	root.add_child(glow_trim)
	return root
