class_name LegendaryDatabase
extends RefCounted

## Loads and indexes the 50 state-exclusive Legendary weapons and 8 reusable perk IDs.

const DATA_PATH: String = "res://packs/base_campaign/data/legendary_weapons.json"

const VALID_PERK_IDS: Array[String] = [
	"gravity_vortex",
	"chain_lightning",
	"magma_mortar",
	"cryo_beam",
	"ricochet_prism",
	"corrosive_cloud",
	"homing_micro_missiles",
	"overcharge_rail",
]

static var _cache: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _by_state: Dictionary = {}


static func ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("LegendaryDatabase: missing %s" % DATA_PATH)
		return
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var list_v: Variant = (parsed as Dictionary).get("weapons", [])
	if not (list_v is Array):
		return
	_cache.clear()
	_by_id.clear()
	_by_state.clear()
	for entry in (list_v as Array):
		if entry is Dictionary:
			var d := (entry as Dictionary).duplicate(true)
			_cache.append(d)
			var wid := str(d.get("id", ""))
			var sc := str(d.get("state_code", "")).to_upper()
			if not wid.is_empty():
				_by_id[wid] = d
			if not sc.is_empty():
				_by_state[sc] = d


static func get_all() -> Array[Dictionary]:
	ensure_loaded()
	return _cache.duplicate(true)


static func get_by_id(weapon_id: String) -> Dictionary:
	ensure_loaded()
	return (_by_id.get(weapon_id, {}) as Dictionary).duplicate(true)


static func get_by_state(state_code: String) -> Dictionary:
	ensure_loaded()
	return (_by_state.get(state_code.to_upper(), {}) as Dictionary).duplicate(true)


static func is_valid_perk(perk_id: String) -> bool:
	return VALID_PERK_IDS.has(perk_id)


static func to_weapon_data(entry: Dictionary) -> ProceduralWeaponData:
	var w := ProceduralWeaponData.new()
	w.weapon_id = str(entry.get("id", "leg_unknown"))
	w.display_name = str(entry.get("display_name", "Unknown Legendary"))
	w.rarity = ProceduralWeaponData.Rarity.LEGENDARY
	w.damage = float(entry.get("damage", 60.0))
	w.fire_rate = float(entry.get("fire_rate", 3.0))
	w.magazine_size = int(entry.get("magazine_size", 12))
	w.reload_time = 1.4
	w.crit_chance = float(entry.get("crit_chance", 0.18))
	w.effective_range = float(entry.get("effective_range", 40.0))
	var perk_id := str(entry.get("perk_id", ""))
	if not perk_id.is_empty():
		w.quirk_ids.append(perk_id)
	var elem_str := str(entry.get("element", "KINETIC")).to_upper()
	var elem_idx := ProceduralWeaponData.ELEMENT_NAMES.find(elem_str)
	if elem_idx >= 0:
		w.element = elem_idx as DamageTypes.Element
	w.parts = {
		"receiver": {"id": w.weapon_id + "_rx", "name": w.display_name + " Receiver", "slot": "receiver", "damage_bonus": w.damage * 0.4, "rarity": 4},
		"barrel": {"id": w.weapon_id + "_br", "name": "Standard Barrel", "slot": "barrel", "damage_bonus": w.damage * 0.25, "rarity": 4},
		"scope": {"id": w.weapon_id + "_sc", "name": "Standard Scope", "slot": "scope", "crit_bonus": w.crit_chance, "range_bonus": w.effective_range * 0.5, "rarity": 4},
		"core": {"id": w.weapon_id + "_cr", "name": elem_str + " Core", "slot": "core", "element": int(w.element), "damage_bonus": w.damage * 0.2, "rarity": 4},
	}
	return w
