extends SceneTree

const EXPECTED_SLOTS := ["receiver", "barrel", "magazine", "grip", "optic"]
const SAMPLE_COUNT := 200

func _init() -> void:
	run_tests()
	quit()

func run_tests() -> void:
	print("--- Starting ProceduralWeaponGenerator Tests ---")

	test_table_structure()
	test_generation_shape()
	test_seeded_determinism()
	test_stat_bounds()
	test_rarity_distribution()
	test_quirk_validity()
	test_generate_many()
	test_data_serialization()

	print("--- All Tests Completed ---")

func test_table_structure() -> void:
	print("Testing weapon parts table structure...")
	var table := ProceduralWeaponGenerator.get_table()
	assert(not table.is_empty(), "Loot table is empty")
	var slots: Array = table.get("slots", [])
	assert(slots.size() == 5, "Expected 5 slots, got %d" % slots.size())
	for slot in slots:
		assert(EXPECTED_SLOTS.has(slot.get("id", "")), "Unexpected slot id in table")
		assert(slot.get("parts", []).size() == 5, "Slot %s does not have 5 parts" % slot.get("id", ""))
	var quirks: Array = table.get("corp_quirks", [])
	assert(quirks.size() >= 1, "No corp quirks in table")
	print("  [PASS] Table structure (5 slots x 5 parts, %d quirks)" % quirks.size())

func test_generation_shape() -> void:
	print("Testing generated weapon shape...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42424
	for i in 20:
		var weapon := ProceduralWeaponGenerator.generate(rng)
		assert(weapon.parts.size() == 5, "Weapon missing slots: %s" % weapon.display_name)
		for slot_id in EXPECTED_SLOTS:
			assert(weapon.parts.has(slot_id), "Missing slot %s on weapon" % slot_id)
			var part: Dictionary = weapon.parts[slot_id]
			assert(part.size() > 0, "Empty part for slot %s" % slot_id)
			assert(part.has("name") and part.has("rarity") and part.has("stats"),
				"Part missing required keys in slot %s" % slot_id)
			assert(int(part.get("rarity", 0)) <= weapon.rarity,
				"Part rarity exceeds weapon rarity in slot %s" % slot_id)
		assert(not weapon.weapon_id.is_empty(), "Weapon has no id")
		assert(not weapon.display_name.is_empty(), "Weapon has no display name")
	print("  [PASS] Generated weapon shape")

func test_seeded_determinism() -> void:
	print("Testing seeded determinism...")
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 777
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 777
	for i in 10:
		var wa := ProceduralWeaponGenerator.generate(rng_a)
		var wb := ProceduralWeaponGenerator.generate(rng_b)
		assert(wa.weapon_id == wb.weapon_id, "Seeded ids differ: %s vs %s" % [wa.weapon_id, wb.weapon_id])
		assert(wa.display_name == wb.display_name, "Seeded names differ")
		assert(wa.damage == wb.damage and wa.fire_rate == wb.fire_rate, "Seeded stats differ")
		assert(wa.magazine_size == wb.magazine_size, "Seeded magazine differs")
		assert(wa.element == wb.element, "Seeded element differs")
	print("  [PASS] Seeded determinism")

func test_stat_bounds() -> void:
	print("Testing stat bounds...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	for i in SAMPLE_COUNT:
		var weapon := ProceduralWeaponGenerator.generate(rng)
		assert(weapon.damage > 0.0, "Damage must be positive, got %f" % weapon.damage)
		assert(weapon.fire_rate >= 0.5, "Fire rate below floor: %f" % weapon.fire_rate)
		assert(weapon.magazine_size >= 1, "Magazine below floor: %d" % weapon.magazine_size)
		assert(weapon.reload_time >= 0.1, "Reload below floor: %f" % weapon.reload_time)
		assert(weapon.crit_chance >= 0.0 and weapon.crit_chance <= 1.0, "Crit chance out of bounds: %f" % weapon.crit_chance)
		assert(weapon.effective_range > 0.0, "Range must be positive")
		assert(weapon.element >= 0 and weapon.element < ProceduralWeaponData.ELEMENT_NAMES.size(), "Element out of range")
	print("  [PASS] Stat bounds (%d samples)" % SAMPLE_COUNT)

func test_rarity_distribution() -> void:
	print("Testing rarity distribution...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var counts: Dictionary = {}
	for i in SAMPLE_COUNT:
		var weapon := ProceduralWeaponGenerator.generate(rng)
		counts[weapon.rarity] = int(counts.get(weapon.rarity, 0)) + 1
	assert(counts.size() == 5, "Expected all 5 rarity tiers to appear, got %s" % counts)
	var common: int = counts.get(ProceduralWeaponData.Rarity.COMMON, 0)
	var legendary: int = counts.get(ProceduralWeaponData.Rarity.LEGENDARY, 0)
	assert(common > legendary, "Common weapons should outnumber legendary (%d vs %d)" % [common, legendary])
	print("  [PASS] Rarity distribution %s" % counts)

func test_quirk_validity() -> void:
	print("Testing corp quirk validity...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var table := ProceduralWeaponGenerator.get_table()
	var valid_ids: Array = []
	for quirk in table.get("corp_quirks", []):
		valid_ids.append(quirk.get("id", ""))
	var quirked := 0
	for i in SAMPLE_COUNT:
		var weapon := ProceduralWeaponGenerator.generate(rng)
		if weapon.quirk_ids.is_empty():
			continue
		quirked += 1
		for qid in weapon.quirk_ids:
			assert(valid_ids.has(qid), "Unknown quirk id applied: %s" % qid)
	assert(quirked > 0, "Expected some weapons to carry quirks across %d samples" % SAMPLE_COUNT)
	print("  [PASS] Corp quirk validity (%d/%d weapons quirked)" % [quirked, SAMPLE_COUNT])

func test_generate_many() -> void:
	print("Testing generate_many...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var weapons := ProceduralWeaponGenerator.generate_many(10, rng)
	assert(weapons.size() == 10, "generate_many returned %d weapons" % weapons.size())
	for weapon in weapons:
		assert(weapon is ProceduralWeaponData, "generate_many produced non-ProceduralWeaponData entry")
		assert(weapon.parts.size() == 5, "generate_many weapon missing slots")
	print("  [PASS] generate_many")

func test_data_serialization() -> void:
	print("Testing ProceduralWeaponData serialization...")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var weapon := ProceduralWeaponGenerator.generate(rng)
	var dict := weapon.to_dict()
	assert(dict.get("weapon_id") == weapon.weapon_id, "Serialized weapon_id mismatch")
	assert(dict.get("display_name") == weapon.display_name, "Serialized display_name mismatch")
	assert(dict.get("rarity_name") == ProceduralWeaponData.rarity_name(weapon.rarity), "Serialized rarity_name mismatch")
	assert(dict.get("parts") is Dictionary, "Serialized parts must be a Dictionary")
	assert(dict.get("parts").size() == 5, "Serialized parts should have 5 slots")
	print("  [PASS] ProceduralWeaponData serialization")
