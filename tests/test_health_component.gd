extends SceneTree

var _done := false

# NOTE: during SceneTree `_initialize()` the root viewport is NOT inside the
# tree yet, so nodes added there never receive `_ready()` (which initializes
# current_* from max_*). Defer the tests to the first process frame.
func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		run_tests()
		quit()
	return true

func run_tests() -> void:
	print("--- Starting HealthComponent Tests ---")
	
	test_damage_types()
	test_basic_damage()
	test_elemental_multipliers()
	test_shield_depletion()
	test_armor_depletion()
	test_dot()
	
	print("--- All Tests Completed ---")

func test_damage_types() -> void:
	print("Testing DamageTypes...")
	assert(DamageTypes.get_multiplier(DamageTypes.Element.INCENDIARY, "BIO") == 1.5, "Incendiary BIO multiplier failed")
	assert(DamageTypes.get_multiplier(DamageTypes.Element.SHOCK, "SHIELD") == 1.5, "Shock SHIELD multiplier failed")
	assert(DamageTypes.get_multiplier(DamageTypes.Element.CORROSIVE, "ARMOR") == 1.5, "Corrosive ARMOR multiplier failed")
	assert(DamageTypes.get_multiplier(DamageTypes.Element.KINETIC, "BIO") == 1.0, "Kinetic BIO multiplier failed")
	print("  [PASS] DamageTypes")

func test_basic_damage() -> void:
	print("Testing Basic Damage...")
	var health = CoreHealthComponent.new()
	health.max_bio = 100.0
	health.max_shield = 0.0
	health.max_armor = 0.0
	root.add_child(health) # _ready() copies max_* into current_*
	health.current_bio = 100.0
	
	health.apply_damage(20.0, DamageTypes.Element.KINETIC, null)
	assert(health.current_bio == 80.0, "Basic damage failed: expected 80, got %f" % health.current_bio)
	print("  [PASS] Basic Damage")

func test_elemental_multipliers() -> void:
	print("Testing Elemental Multipliers...")
	var health = CoreHealthComponent.new()
	health.max_bio = 100.0
	health.max_shield = 0.0
	health.max_armor = 0.0
	root.add_child(health) # _ready() copies max_* into current_*
	health.current_bio = 100.0
	
	# Incendiary vs BIO (1.5x)
	health.apply_damage(10.0, DamageTypes.Element.INCENDIARY, null)
	assert(health.current_bio == 85.0, "Incendiary BIO multiplier failed: expected 85, got %f" % health.current_bio)
	print("  [PASS] Elemental Multipliers")

func test_shield_depletion() -> void:
	print("Testing Shield Depletion...")
	var health = CoreHealthComponent.new()
	health.max_bio = 100.0
	health.max_shield = 50.0
	health.max_armor = 0.0
	root.add_child(health) # _ready() copies max_* into current_*
	health.current_bio = 100.0
	health.current_shield = 50.0
	
	# 40 damage kinetic to 50 shield -> 10 shield left
	health.apply_damage(40.0, DamageTypes.Element.KINETIC, null)
	assert(health.current_shield == 10.0, "Shield depletion failed: expected 10, got %f" % health.current_shield)
	
	# 20 damage kinetic to 10 shield -> 10 shield depleted, 10 damage to bio
	# Wait, let's check the logic: 
	# damage_to_shield = 20 * 1.0 = 20
	# damage_to_shield (20) > current_shield (10)
	# amount -= (current_shield / shield_mult) => amount -= (10 / 1.0) = 10
	# current_shield = 0
	# Then it proceeds to bio? No, the code says:
	# if damage_to_shield <= current_shield: ... return
	# else: amount -= (current_shield / shield_mult); current_shield = 0.0; _emit_shield_changed()
	# AND THEN IT CONTINUES to Armor and Bio.
	
	# Let's re-verify the logic in health_component.gd
	# If shield is depleted, 'amount' is reduced and it continues to next stage.
	
	health.apply_damage(20.0, DamageTypes.Element.KINETIC, null)
	assert(health.current_shield == 0.0, "Shield depletion failed: expected 0, got %f" % health.current_shield)
	assert(health.current_bio == 90.0, "Damage spillover to bio failed: expected 90, got %f" % health.current_bio)
	print("  [PASS] Shield Depletion")

func test_armor_depletion() -> void:
	print("Testing Armor Depletion...")
	var health = CoreHealthComponent.new()
	health.max_bio = 100.0
	health.max_shield = 0.0
	health.max_armor = 50.0
	root.add_child(health) # _ready() copies max_* into current_*
	health.current_bio = 100.0
	health.current_armor = 50.0
	
	# 40 damage kinetic to 50 armor -> 10 armor left
	health.apply_damage(40.0, DamageTypes.Element.KINETIC, null)
	assert(health.current_armor == 10.0, "Armor depletion failed: expected 10, got %f" % health.current_armor)
	
	# 20 damage kinetic to 10 armor -> 10 armor depleted, 10 damage to bio
	health.apply_damage(20.0, DamageTypes.Element.KINETIC, null)
	assert(health.current_armor == 0.0, "Armor depletion failed: expected 0, got %f" % health.current_armor)
	assert(health.current_bio == 90.0, "Damage spillover to bio failed: expected 90, got %f" % health.current_bio)
	print("  [PASS] Armor Depletion")

func test_dot() -> void:
	print("Testing DoT (Mocking _process)...")
	# Since we can't easily run _process in a unit test without a full scene tree, 
	# we will manually call the logic or just test the setup.
	# For now, let's just ensure apply_dot doesn't crash.
	var health = CoreHealthComponent.new()
	health.apply_dot(50.0, DamageTypes.Element.INCENDIARY, 5.0)
	assert(health._dot_damage == 10.0, "DoT damage calculation failed: expected 10, got %f" % health._dot_damage)
	assert(health._dot_timer == 5.0, "DoT timer failed")
	print("  [PASS] DoT Setup")
