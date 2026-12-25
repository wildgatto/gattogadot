class_name ProceduralWeaponData
extends RefCounted

## Immutable-ish data object describing a single procedurally generated weapon.
## Populated by WeaponGenerator; consumed by viewmodel/player code (T03).

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

## Ordered generation slots every generated weapon fills.
const SLOT_IDS: Array[String] = ["receiver", "barrel", "magazine", "grip", "optic"]

## Element names indexed by DamageTypes.Element value.
const ELEMENT_NAMES: Array[String] = ["KINETIC", "INCENDIARY", "SHOCK", "CORROSIVE", "CRYO", "RADIATION"]

var weapon_id: String = ""
var display_name: String = ""
var rarity: Rarity = Rarity.COMMON
## slot_id -> part Dictionary as found in weapon_parts.json
var parts: Dictionary = {}
## quirk ids applied by corp quirks (may be empty)
var quirk_ids: Array[String] = []
## optional sentient weapon personality chip id (rolled on Rare+ drops)
var personality_chip: String = ""
## optional fun mutator id ("cranial_inflation" | "micro_chassis")
var mutator_id: String = ""

const WeaponModCatalogScript = preload("res://core/combat/weapon_mod_catalog.gd")

## Optional installed functional mods (barrel, core, magazine, optic) and paint finish id.
var installed_mods: Dictionary = {"barrel": "", "core": "", "magazine": "", "optic": ""}
var paint_id: String = ""

## Snapshot of un-modded base stats so recalculating mods is always deterministic.
var base_damage: float = 0.0
var base_fire_rate: float = 0.0
var base_magazine_size: int = 0
var base_reload_time: float = 0.0
var base_crit_chance: float = 0.0
var base_effective_range: float = 0.0
var base_element: DamageTypes.Element = DamageTypes.Element.KINETIC
var _base_stats_captured: bool = false

## Derived combat stats (post part-sum, quirk multipliers, and installed_mods).
var damage: float = 0.0
var fire_rate: float = 0.0 # rounds per second
var magazine_size: int = 0
var reload_time: float = 0.0 # seconds
var crit_chance: float = 0.0 # 0..1
var effective_range: float = 0.0
var element: DamageTypes.Element = DamageTypes.Element.KINETIC

## Derived mod multipliers & special flags (never mutated cumulatively).
var recoil_mult: float = 1.0
var spread_mult: float = 1.0
var heat_gain_mult: float = 1.0
var crit_damage_bonus: float = 0.0
var crit_refund_chance: float = 0.0
var ads_speed_mult: float = 1.0
var ads_zoom_bonus: float = 0.0
var threat_highlight: bool = false


static func rarity_name(r: Rarity) -> String:
	match r:
		Rarity.COMMON: return "Common"
		Rarity.UNCOMMON: return "Uncommon"
		Rarity.RARE: return "Rare"
		Rarity.EPIC: return "Epic"
		Rarity.LEGENDARY: return "Legendary"
		_: return "Unknown"


static func _element_from_variant(raw: Variant) -> DamageTypes.Element:
	if raw is int or raw is float:
		var idx := clampi(int(raw), 0, ELEMENT_NAMES.size() - 1)
		return idx as DamageTypes.Element
	var s := str(raw).to_upper().strip_edges()
	if s == "PLASMA":
		return DamageTypes.Element.RADIATION
	var found := ELEMENT_NAMES.find(s)
	if found >= 0:
		return found as DamageTypes.Element
	return DamageTypes.Element.KINETIC


func ensure_mod_slots() -> void:
	for slot_id in ["barrel", "core", "magazine", "optic"]:
		if not installed_mods.has(slot_id):
			installed_mods[slot_id] = ""


func capture_base_stats(force: bool = false) -> void:
	if _base_stats_captured and not force:
		return
	base_damage = damage
	base_fire_rate = fire_rate
	base_magazine_size = magazine_size
	base_reload_time = reload_time
	base_crit_chance = crit_chance
	base_effective_range = effective_range
	base_element = element
	_base_stats_captured = true


func recompute_stats_from_mods() -> void:
	ensure_mod_slots()
	capture_base_stats(false)
	var eff: Dictionary = WeaponModCatalogScript.compute_effective_stats(self, installed_mods)
	if eff.is_empty():
		return
	damage = float(eff["damage"])
	fire_rate = float(eff["fire_rate"])
	magazine_size = int(eff["magazine_size"])
	reload_time = float(eff["reload_time"])
	crit_chance = float(eff["crit_chance"])
	effective_range = float(eff["effective_range"])
	element = int(eff["element"]) as DamageTypes.Element
	recoil_mult = float(eff["recoil_mult"])
	spread_mult = float(eff["spread_mult"])
	heat_gain_mult = float(eff["heat_gain_mult"])
	crit_damage_bonus = float(eff["crit_damage_bonus"])
	crit_refund_chance = float(eff["crit_refund_chance"])
	ads_speed_mult = float(eff["ads_speed_mult"])
	ads_zoom_bonus = float(eff["ads_zoom_bonus"])
	threat_highlight = bool(eff["threat_highlight"])


func install_mod(slot_id: String, mod_id: String) -> void:
	ensure_mod_slots()
	if not installed_mods.has(slot_id):
		return
	capture_base_stats(false)
	installed_mods[slot_id] = mod_id
	recompute_stats_from_mods()


func get_installed_mod_tags() -> Array[String]:
	ensure_mod_slots()
	var tags: Array[String] = []
	for slot_id in ["barrel", "core", "magazine", "optic"]:
		var mid := str(installed_mods.get(slot_id, ""))
		if not mid.is_empty():
			var t: String = WeaponModCatalogScript.get_short_tag(mid)
			if not t.is_empty():
				tags.append(t)
	return tags


func get_element_display_name() -> String:
	var core_id := str(installed_mods.get("core", ""))
	if core_id == "core_plasma":
		return "PLASMA"
	return ELEMENT_NAMES[element] if element >= 0 and element < ELEMENT_NAMES.size() else "KINETIC"


func get_part(slot_id: String) -> Dictionary:
	return parts.get(slot_id, {})


func has_quirk(quirk_id: String) -> bool:
	return quirk_ids.has(quirk_id)


func to_dict() -> Dictionary:
	ensure_mod_slots()
	capture_base_stats(false)
	var parts_out: Dictionary = {}
	for slot_id in parts:
		parts_out[slot_id] = parts[slot_id]
	return {
		"weapon_id": weapon_id,
		"display_name": display_name,
		"rarity": rarity,
		"rarity_name": rarity_name(rarity),
		"element": ELEMENT_NAMES[element] if element >= 0 and element < ELEMENT_NAMES.size() else "KINETIC",
		"base_element": ELEMENT_NAMES[base_element] if base_element >= 0 and base_element < ELEMENT_NAMES.size() else "KINETIC",
		"parts": parts_out,
		"quirks": quirk_ids.duplicate(),
		"personality_chip": personality_chip,
		"mutator_id": mutator_id,
		"damage": damage,
		"fire_rate": fire_rate,
		"magazine_size": magazine_size,
		"reload_time": reload_time,
		"crit_chance": crit_chance,
		"effective_range": effective_range,
		"base_damage": base_damage,
		"base_fire_rate": base_fire_rate,
		"base_magazine_size": base_magazine_size,
		"base_reload_time": base_reload_time,
		"base_crit_chance": base_crit_chance,
		"base_effective_range": base_effective_range,
		"installed_mods": installed_mods.duplicate(true),
		"paint_id": paint_id,
	}


func from_dict(data: Dictionary) -> void:
	weapon_id = str(data.get("weapon_id", ""))
	display_name = str(data.get("display_name", "Prototype Blaster"))
	rarity = clampi(int(data.get("rarity", 0)), 0, 4) as Rarity
	var parts_v: Variant = data.get("parts", {})
	parts = (parts_v as Dictionary).duplicate(true) if parts_v is Dictionary else {}
	quirk_ids.clear()
	var quirks_v: Variant = data.get("quirks", [])
	if quirks_v is Array:
		for q in (quirks_v as Array):
			var qs := str(q)
			if not qs.is_empty():
				quirk_ids.append(qs)
	personality_chip = str(data.get("personality_chip", ""))
	mutator_id = str(data.get("mutator_id", ""))

	damage = float(data.get("damage", 12.0))
	fire_rate = float(data.get("fire_rate", 4.0))
	magazine_size = maxi(1, int(data.get("magazine_size", 24)))
	reload_time = maxf(0.25, float(data.get("reload_time", 1.5)))
	crit_chance = clampf(float(data.get("crit_chance", 0.08)), 0.0, 0.95)
	effective_range = maxf(5.0, float(data.get("effective_range", 32.0)))
	element = _element_from_variant(data.get("element", "KINETIC"))

	# Restore base stats deterministically if saved; otherwise use loaded stats as base.
	base_damage = float(data.get("base_damage", damage))
	base_fire_rate = float(data.get("base_fire_rate", fire_rate))
	base_magazine_size = maxi(1, int(data.get("base_magazine_size", magazine_size)))
	base_reload_time = maxf(0.25, float(data.get("base_reload_time", reload_time)))
	base_crit_chance = clampf(float(data.get("base_crit_chance", crit_chance)), 0.0, 0.95)
	base_effective_range = maxf(5.0, float(data.get("base_effective_range", effective_range)))
	base_element = _element_from_variant(data.get("base_element", element))
	_base_stats_captured = true

	installed_mods = {"barrel": "", "core": "", "magazine": "", "optic": ""}
	var mods_v: Variant = data.get("installed_mods", {})
	if mods_v is Dictionary:
		for slot_id in ["barrel", "core", "magazine", "optic"]:
			var mid := str((mods_v as Dictionary).get(slot_id, ""))
			if WeaponModCatalogScript.has_mod(mid):
				installed_mods[slot_id] = mid
	paint_id = str(data.get("paint_id", ""))
	if not paint_id.is_empty() and not WeaponModCatalogScript.has_paint(paint_id):
		paint_id = ""

	recompute_stats_from_mods()


func _to_string() -> String:
	return "<ProceduralWeaponData %s (rarity %d, element %d)>" % [display_name, rarity, element]