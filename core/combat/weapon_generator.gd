class_name ProceduralWeaponGenerator
extends RefCounted

## Procedural 5-slot weapon generator (Milestone 2, T02).
##
## Rolls a weapon rarity, picks one part per generation slot (receiver, barrel,
## magazine, grip, optic) from the `base:weapon_parts` loot table, sums part
## stat deltas onto a base weapon profile, then applies a corp quirk roll.
##
## The parts table is read through the ContentRegistry autoload when available
## (registered from packs/base_campaign/manifest.json by ModLoader), falling
## back to the bundled res:// JSON so the generator also works headless.

const DEFAULT_TABLE_PATH := "res://packs/base_campaign/loot/weapon_parts.json"
const TABLE_ID := "base:weapon_parts"
const WeaponPersonalityScript = preload("res://core/combat/weapon_personality.gd")

## Base weapon profile before part deltas (kinetic sidearm-ish baseline).
const BASE_DAMAGE := 10.0
const BASE_FIRE_RATE := 6.0 # rounds per second
const BASE_MAGAZINE := 24
const BASE_RELOAD_TIME := 1.5
const BASE_CRIT_CHANCE := 0.05
const BASE_RANGE := 20.0

## Weighted rarity roll: common dominates, legendary is rare.
const RARITY_WEIGHTS: Array[float] = [55.0, 25.0, 13.0, 5.5, 1.5]

## Chance a generated weapon carries a corp quirk, indexed by rarity.
const QUIRK_CHANCE: Array[float] = [0.0, 0.05, 0.15, 0.35, 0.75]

static var _table_cache: Dictionary = {}


## Returns the weapon parts table (cached). Prefers ContentRegistry so that
## community packs overriding this table id are respected.
static func get_table() -> Dictionary:
	if not _table_cache.is_empty():
		return _table_cache
	var registry := _content_registry()
	if registry != null and registry.get("loot_tables") != null:
		var registered: Dictionary = registry.get("loot_tables").get(TABLE_ID, {})
		if not registered.is_empty():
			_table_cache = registered
			return _table_cache
	_table_cache = _load_table_file(DEFAULT_TABLE_PATH)
	return _table_cache


static func _content_registry() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("/root/ContentRegistry")
	return null


static func _load_table_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("ProceduralWeaponGenerator: parts table missing at %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("ProceduralWeaponGenerator: failed to parse %s" % path)
	return {}


## Rolls a full weapon. `rng` may be null, in which case a fresh RNG is used.
static func generate(rng: RandomNumberGenerator = null) -> ProceduralWeaponData:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var table := get_table()
	var weapon := ProceduralWeaponData.new()
	if table.is_empty():
		return weapon
	weapon.rarity = _roll_rarity(rng, table)
	weapon.parts = _roll_all_parts(rng, table, weapon.rarity)
	weapon.display_name = _build_name(weapon)
	weapon.weapon_id = _make_id(rng, weapon)
	weapon.element = _pick_element(rng, weapon.rarity)
	weapon.damage = BASE_DAMAGE
	weapon.fire_rate = BASE_FIRE_RATE
	weapon.magazine_size = BASE_MAGAZINE
	weapon.reload_time = BASE_RELOAD_TIME
	weapon.crit_chance = BASE_CRIT_CHANCE
	weapon.effective_range = BASE_RANGE
	_apply_part_deltas(weapon)
	_roll_quirk(rng, weapon, table)
	_apply_quirk_effects(weapon, table)
	weapon.personality_chip = WeaponPersonalityScript.roll_chip_for_rarity(int(weapon.rarity), rng)
	if int(weapon.rarity) >= int(ProceduralWeaponData.Rarity.RARE) and rng.randf() < 0.12:
		weapon.mutator_id = "cranial_inflation" if rng.randf() < 0.5 else "micro_chassis"
	return weapon
static func _roll_rarity(rng: RandomNumberGenerator, table: Dictionary) -> int:
	var weights: Array = table.get("rarity_weights", RARITY_WEIGHTS)
	var total := 0.0
	for w in weights:
		total += float(w)
	var roll := rng.randf() * total
	var acc := 0.0
	for i in weights.size():
		acc += float(weights[i])
		if roll <= acc:
			return i
	return weights.size() - 1


static func _roll_all_parts(rng: RandomNumberGenerator, table: Dictionary, rarity: int) -> Dictionary:
	var out: Dictionary = {}
	var slots: Array = table.get("slots", [])
	for slot in slots:
		var slot_id: String = slot.get("id", "")
		if slot_id.is_empty():
			continue
		out[slot_id] = _pick_part(rng, slot, rarity)
	return out


## Picks a part from a slot entry, allowing parts up to the weapon rarity.
## Higher-rarity parts are possible within a lower-rarity weapon (rare spice).
static func _pick_part(rng: RandomNumberGenerator, slot: Dictionary, rarity: int) -> Dictionary:
	var candidates: Array = slot.get("parts", [])
	var pool: Array[Dictionary] = []
	for part in candidates:
		if int(part.get("rarity", 0)) <= rarity:
			pool.append(part)
	if pool.is_empty():
		return {}
	# Bias toward the rolled rarity tier.
	var weights: Array[float] = []
	for part in pool:
		weights.append(1.0 + float(part.get("rarity", 0)) * 0.5)
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	var acc := 0.0
	for i in weights.size():
		acc += weights[i]
		if roll <= acc:
			return pool[i]
	return pool[pool.size() - 1]


static func _apply_part_deltas(weapon: ProceduralWeaponData) -> void:
	for slot_id in weapon.parts:
		var stats: Dictionary = weapon.parts[slot_id].get("stats", {})
		weapon.damage += float(stats.get("damage", 0.0))
		weapon.fire_rate += float(stats.get("fire_rate", 0.0))
		weapon.magazine_size += int(stats.get("magazine_size", 0))
		weapon.reload_time += float(stats.get("reload_time", 0.0))
		weapon.crit_chance += float(stats.get("crit_chance", 0.0))
		weapon.effective_range += float(stats.get("effective_range", 0.0))
	weapon.damage = maxf(weapon.damage, 1.0)
	weapon.magazine_size = maxi(weapon.magazine_size, 1)
	weapon.effective_range = maxf(weapon.effective_range, 5.0)
	weapon.reload_time = maxf(weapon.reload_time, 0.1)
	weapon.fire_rate = maxf(weapon.fire_rate, 0.5)
	weapon.crit_chance = clampf(weapon.crit_chance, 0.0, 1.0)


## Higher rarity weapons are more likely to carry a corp quirk.
static func _roll_quirk(rng: RandomNumberGenerator, weapon: ProceduralWeaponData, table: Dictionary) -> void:
	var quirks: Array = table.get("corp_quirks", [])
	if quirks.is_empty():
		return
	var chance := 0.0
	if weapon.rarity >= 0 and weapon.rarity < QUIRK_CHANCE.size():
		chance = QUIRK_CHANCE[weapon.rarity]
	if rng.randf() < chance:
		var quirk: Dictionary = quirks[rng.randi_range(0, quirks.size() - 1)]
		weapon.quirk_ids.append(quirk.get("id", ""))


static func _apply_quirk_effects(weapon: ProceduralWeaponData, table: Dictionary) -> void:
	if weapon.quirk_ids.is_empty():
		return
	var quirks: Array = table.get("corp_quirks", [])
	for quirk in quirks:
		if not weapon.quirk_ids.has(quirk.get("id", "")):
			continue
		var effects: Dictionary = quirk.get("effects", {})
		weapon.damage *= float(effects.get("damage_mult", 1.0))
		weapon.fire_rate *= float(effects.get("fire_rate_mult", 1.0))
		weapon.magazine_size = int(round(float(weapon.magazine_size) * float(effects.get("magazine_size_mult", 1.0))))
		weapon.crit_chance += float(effects.get("crit_chance_add", 0.0))
		weapon.crit_chance = clampf(weapon.crit_chance, 0.0, 1.0)


static func _build_name(weapon: ProceduralWeaponData) -> String:
	var receiver: Dictionary = weapon.get_part("receiver")
	var barrel: Dictionary = weapon.get_part("barrel")
	var receiver_name: String = receiver.get("name", "Field Weapon")
	var barrel_name: String = barrel.get("name", "")
	var display := receiver_name
	if not barrel_name.is_empty():
		display = "%s (%s)" % [receiver_name, barrel_name]
	return "%s [%s]" % [display, ProceduralWeaponData.rarity_name(weapon.rarity)]


static func _pick_element(rng: RandomNumberGenerator, rarity: int) -> int:
	# Higher rarity weapons skew toward the exotic elements.
	var roll := rng.randf()
	if roll < 0.5 and rarity < ProceduralWeaponData.Rarity.RARE:
		return DamageTypes.Element.KINETIC
	var elements: Array = DamageTypes.Element.values()
	return elements[rng.randi_range(0, elements.size() - 1)]


static func _make_id(rng: RandomNumberGenerator, weapon: ProceduralWeaponData) -> String:
	var rarity_prefix := ProceduralWeaponData.rarity_name(weapon.rarity).substr(0, 2).to_lower()
	return "wpn_%s_%08x" % [rarity_prefix, rng.randi()]


## Convenience for future tasks (T18 mass-rolls, vendor stock, etc.).
static func generate_many(count: int, rng: RandomNumberGenerator = null) -> Array[ProceduralWeaponData]:
	var out: Array[ProceduralWeaponData] = []
	out.resize(count)
	for i in count:
		out[i] = generate(rng)
	return out