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

## Derived combat stats (post part-sum and quirk multipliers).
var damage: float = 0.0
var fire_rate: float = 0.0 # rounds per second
var magazine_size: int = 0
var reload_time: float = 0.0 # seconds
var crit_chance: float = 0.0 # 0..1
var effective_range: float = 0.0
var element: DamageTypes.Element = DamageTypes.Element.KINETIC


static func rarity_name(r: Rarity) -> String:
	match r:
		Rarity.COMMON: return "Common"
		Rarity.UNCOMMON: return "Uncommon"
		Rarity.RARE: return "Rare"
		Rarity.EPIC: return "Epic"
		Rarity.LEGENDARY: return "Legendary"
		_: return "Unknown"


func get_part(slot_id: String) -> Dictionary:
	return parts.get(slot_id, {})


func has_quirk(quirk_id: String) -> bool:
	return quirk_ids.has(quirk_id)


func to_dict() -> Dictionary:
	var parts_out: Dictionary = {}
	for slot_id in parts:
		parts_out[slot_id] = parts[slot_id]
	return {
		"weapon_id": weapon_id,
		"display_name": display_name,
		"rarity": rarity,
		"rarity_name": rarity_name(rarity),
		"element": ELEMENT_NAMES[element] if element >= 0 and element < ELEMENT_NAMES.size() else "KINETIC",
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
	}


func _to_string() -> String:
	return "<ProceduralWeaponData %s (rarity %d, element %d)>" % [display_name, rarity, element]