class_name WeaponWorkbench
extends Node

## M5 Phase 5C: Modular weapon part-swapping workbench.
## Salvages weapons into 5 procedural parts (receiver, barrel, magazine, scope, core)
## and swaps parts onto an equipped weapon, recalculating stats, element, quirk, and rarity.

const PART_SLOTS: Array[String] = ["receiver", "barrel", "magazine", "scope", "core"]
const WeaponModCatalogScript = preload("res://core/combat/weapon_mod_catalog.gd")
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")

signal inventory_changed(part_count: int)
signal weapon_modified(weapon: ProceduralWeaponData)
signal spare_weapons_changed(count: int)

## slot_id -> Array[Dictionary]
var salvaged_parts: Dictionary = {
	"receiver": [],
	"barrel": [],
	"magazine": [],
	"scope": [],
	"core": [],
}
## Spare weapons available to dismantle at the Workbench for Salvage Parts.
var spare_weapons: Array[ProceduralWeaponData] = []


func _ready() -> void:
	for s in PART_SLOTS:
		if not salvaged_parts.has(s):
			salvaged_parts[s] = []


static func _map_slot_name(raw_slot: String) -> String:
	match raw_slot:
		"grip": return "scope"
		"optic": return "core"
		_: return raw_slot


func salvage_weapon(weapon: ProceduralWeaponData) -> Array[Dictionary]:
	var extracted: Array[Dictionary] = []
	if weapon == null:
		return extracted
	for slot_id in PART_SLOTS:
		var part: Dictionary = weapon.parts.get(slot_id, {})
		if part.is_empty():
			# Map legacy generator slot names ("grip"/"optic") to workbench slots
			if slot_id == "scope":
				part = weapon.parts.get("grip", {})
			elif slot_id == "core":
				part = weapon.parts.get("optic", {})
		if part.is_empty():
			part = {
				"id": "%s_%s_%d" % [weapon.weapon_id, slot_id, randi() % 1000],
				"name": "%s %s" % [weapon.display_name, slot_id.capitalize()],
				"slot": slot_id,
				"damage_bonus": roundf(weapon.damage * 0.2),
				"fire_rate_bonus": roundf(weapon.fire_rate * 0.1 * 100.0) / 100.0,
				"rarity": int(weapon.rarity),
				"element": int(weapon.element),
			}
		var stored := part.duplicate(true)
		stored["slot"] = slot_id
		if not salvaged_parts.has(slot_id):
			salvaged_parts[slot_id] = []
		(salvaged_parts[slot_id] as Array).append(stored)
		extracted.append(stored)
	inventory_changed.emit(get_total_part_count())
	return extracted


func swap_part(weapon: ProceduralWeaponData, slot_id: String, part_index: int) -> bool:
	if weapon == null or not salvaged_parts.has(slot_id):
		return false
	var pool: Array = salvaged_parts[slot_id]
	if part_index < 0 or part_index >= pool.size():
		return false
	var new_part: Dictionary = (pool[part_index] as Dictionary).duplicate(true)
	var old_part: Dictionary = weapon.parts.get(slot_id, {}).duplicate(true)
	pool.remove_at(part_index)
	if not old_part.is_empty():
		pool.append(old_part)
	weapon.parts[slot_id] = new_part
	recalculate_stats(weapon)
	inventory_changed.emit(get_total_part_count())
	weapon_modified.emit(weapon)
	return true


static func recalculate_stats(weapon: ProceduralWeaponData) -> void:
	if weapon == null:
		return
	var dmg := 12.0
	var rof := 2.0
	var mag := 12
	var reload := 1.6
	var crit := 0.08
	var rng := 32.0
	var max_rarity := 0
	for slot_id in weapon.parts:
		var p: Dictionary = weapon.parts[slot_id]
		dmg += float(p.get("damage_bonus", p.get("damage", 0.0)))
		rof += float(p.get("fire_rate_bonus", p.get("fire_rate", 0.0)))
		mag += int(p.get("magazine_bonus", p.get("magazine_size", 0)))
		reload += float(p.get("reload_bonus", p.get("reload_time", 0.0)))
		crit += float(p.get("crit_bonus", p.get("crit_chance", 0.0)))
		rng += float(p.get("range_bonus", p.get("effective_range", 0.0)))
		max_rarity = maxi(max_rarity, int(p.get("rarity", 0)))
		if p.has("element") and typeof(p["element"]) == TYPE_INT:
			weapon.element = int(p["element"]) as DamageTypes.Element
		if p.has("quirk") and str(p["quirk"]) != "" and not weapon.quirk_ids.has(str(p["quirk"])):
			weapon.quirk_ids.append(str(p["quirk"]))
	weapon.damage = maxf(dmg, 1.0)
	weapon.fire_rate = maxf(rof, 0.5)
	weapon.magazine_size = maxi(mag, 1)
	weapon.reload_time = maxf(reload, 0.4)
	weapon.crit_chance = clampf(crit, 0.0, 1.0)
	weapon.effective_range = maxf(rng, 5.0)
	weapon.rarity = clampi(max_rarity, 0, 4) as ProceduralWeaponData.Rarity
	weapon.capture_base_stats(true)
	weapon.recompute_stats_from_mods()


func add_spare_weapon(weapon: ProceduralWeaponData) -> void:
	if weapon == null:
		return
	spare_weapons.append(weapon)
	spare_weapons_changed.emit(spare_weapons.size())


func ensure_starter_spare_weapons() -> void:
	if not spare_weapons.is_empty():
		return
	var w1 := ProceduralWeaponGenerator.generate()
	var w2 := ProceduralWeaponGenerator.generate()
	if w1 != null:
		spare_weapons.append(w1)
	if w2 != null:
		spare_weapons.append(w2)
	spare_weapons_changed.emit(spare_weapons.size())


func dismantle_spare_weapon(index: int, save_mgr: Node = null) -> int:
	if index < 0 or index >= spare_weapons.size():
		return 0
	var weapon: ProceduralWeaponData = spare_weapons[index]
	spare_weapons.remove_at(index)
	var gained := WeaponModCatalogScript.get_dismantle_salvage_value(int(weapon.rarity))
	salvage_weapon(weapon)
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_salvage_parts"):
			sm.call("add_salvage_parts", gained)
		FactionReputationScript.grant(get_tree(), "syndicate", 5, "Weapon Salvaged")
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	spare_weapons_changed.emit(spare_weapons.size())
	return gained


func craft_and_install_mod(weapon: ProceduralWeaponData, slot_id: String, mod_id: String, save_mgr: Node = null) -> bool:
	if weapon == null or not WeaponModCatalogScript.MOD_SLOTS.has(slot_id):
		return false
	var mod_def: Dictionary = WeaponModCatalogScript.get_mod(mod_id)
	if mod_def.is_empty() or str(mod_def.get("slot", "")) != slot_id:
		return false
	var disc_mult := FactionReputationScript.get_perk_mult(get_tree(), "syndicate")
	var cr_cost := maxi(0, int(round(float(mod_def.get("credits_cost", 0)) * disc_mult)))
	var sal_cost := maxi(0, int(round(float(mod_def.get("salvage_cost", 0)) * disc_mult)))
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		var cur_cr := int(sm.get("mission_credits")) if sm.get("mission_credits") != null else 0
		var cur_sal := int(sm.get("salvage_parts")) if sm.get("salvage_parts") != null else 0
		if cur_cr < cr_cost or cur_sal < sal_cost:
			return false
		sm.set("mission_credits", cur_cr - cr_cost)
		if sm.has_method("spend_salvage_parts"):
			sm.call("spend_salvage_parts", sal_cost)
		else:
			sm.set("salvage_parts", maxi(0, cur_sal - sal_cost))
	weapon.install_mod(slot_id, mod_id)
	if sm != null and sm.has_method("save_profile"):
		sm.call("save_profile")
	weapon_modified.emit(weapon)
	return true


func apply_paint_finish(weapon: ProceduralWeaponData, paint_id: String, save_mgr: Node = null) -> bool:
	if weapon == null:
		return false
	var paint_def: Dictionary = WeaponModCatalogScript.get_paint(paint_id)
	if paint_def.is_empty():
		return false
	var paint_disc := FactionReputationScript.get_perk_mult(get_tree(), "syndicate")
	var cr_cost := maxi(0, int(round(float(paint_def.get("credits_cost", 0)) * paint_disc)))
	var sal_cost := maxi(0, int(round(float(paint_def.get("salvage_cost", 0)) * paint_disc)))
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		var cur_cr := int(sm.get("mission_credits")) if sm.get("mission_credits") != null else 0
		var cur_sal := int(sm.get("salvage_parts")) if sm.get("salvage_parts") != null else 0
		if cur_cr < cr_cost or cur_sal < sal_cost:
			return false
		sm.set("mission_credits", cur_cr - cr_cost)
		if sm.has_method("spend_salvage_parts"):
			sm.call("spend_salvage_parts", sal_cost)
		else:
			sm.set("salvage_parts", maxi(0, cur_sal - sal_cost))
	weapon.paint_id = paint_id
	if sm != null and sm.has_method("save_profile"):
		sm.call("save_profile")
	weapon_modified.emit(weapon)
	return true


func get_total_part_count() -> int:
	var total := 0
	for s in salvaged_parts:
		total += (salvaged_parts[s] as Array).size()
	return total


func to_save_dict() -> Dictionary:
	return salvaged_parts.duplicate(true)


func from_save_dict(data: Dictionary) -> void:
	for s in PART_SLOTS:
		var arr: Variant = data.get(s, [])
		salvaged_parts[s] = (arr as Array).duplicate(true) if arr is Array else []
	inventory_changed.emit(get_total_part_count())
