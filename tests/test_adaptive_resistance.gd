extends SceneTree

## Adaptive shield-core stacking resistance tests.
## Mechanic: +15% resistance per consecutive same-element incoming hit,
## on top of the base 35% (ADAPTIVE_RESIST_MULT = 0.65), capped at 85%.
## Run with: godot4 --headless -s res://tests/test_adaptive_resistance.gd

const ShieldSystemScript = preload("res://core/combat/shield_system.gd")

const EL_A := 1
const EL_B := 2

var _done := false
var _passed := 0
var _failed := 0

# NOTE: during SceneTree `_initialize()` the root viewport is NOT inside the
# tree yet, so nodes added there never receive `_ready()`. Defer the tests to
# the first process frame, when the tree is live.
func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		run_tests()
		quit()
	return true

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)

func _near(a: float, b: float, eps := 0.0001) -> bool:
	return absf(a - b) < eps

func run_tests() -> void:
	print("--- Starting Adaptive Resistance Stacking Tests ---")
	test_escalation_over_consecutive_hits()
	test_element_change_resets_stacks()
	test_decay_timeout_resets_stacks()
	test_query_api_matches_damage()
	test_non_adaptive_core_no_resist()
	print("--- Adaptive Resistance Tests: %d passed, %d failed ---" % [_passed, _failed])

func _make_system() -> Node:
	var sys: Node = ShieldSystemScript.new()
	root.add_child(sys)
	return sys

func test_escalation_over_consecutive_hits() -> void:
	print("Testing escalation over consecutive same-element hits...")
	var sys := _make_system()
	sys.call("equip_core", "adaptive")
	# Hit 1: chain registers, no resistance yet (matches legacy behavior).
	var d1: float = sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(_near(d1, 100.0), "first elemental hit should be unresisted, got %f" % d1)
	# Hits 2..5: each consecutive hit adds +15% resistance -> 0.65, 0.50, 0.35, 0.20.
	var expected := [0.65, 0.50, 0.35, 0.20]
	for i in expected.size():
		var d: float = sys.call("process_incoming_damage", 100.0, EL_A)
		_assert(_near(d, 100.0 * expected[i]), "consecutive hit %d expected mult %f, got %f" % [i + 2, expected[i], d / 100.0])
	# Hits 6+: resistance capped at 85% -> mult 0.15.
	var d6: float = sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(_near(d6, 15.0), "capped hit expected 15.0 damage, got %f" % d6)
	var d7: float = sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(_near(d7, 15.0), "cap should persist, got %f" % d7)
	sys.free()

func test_element_change_resets_stacks() -> void:
	print("Testing element change resets the stack chain...")
	var sys := _make_system()
	sys.call("equip_core", "adaptive")
	for i in 4:
		sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(sys.call("get_adaptive_stacks") == 3, "expected 3 stacked repeats of EL_A")
	# Switching element restarts the chain: first EL_B hit is unresisted.
	var dB: float = sys.call("process_incoming_damage", 100.0, EL_B)
	_assert(_near(dB, 100.0), "element change should reset resistance, got %f" % dB)
	_assert(sys.call("get_adaptive_stacks") == 0, "stacks should reset to 0 on element change")
	# Next EL_B hit gets the base 35% resistance again.
	var dB2: float = sys.call("process_incoming_damage", 100.0, EL_B)
	_assert(_near(dB2, 65.0), "second EL_B hit expected 65.0 damage, got %f" % dB2)
	sys.free()

func test_decay_timeout_resets_stacks() -> void:
	print("Testing decay timeout fully resets the chain...")
	var sys := _make_system()
	sys.call("equip_core", "adaptive")
	for i in 3:
		sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(sys.call("get_adaptive_stacks") == 2, "expected 2 stacked repeats before decay")
	# Advance past the decay window by driving _process manually.
	sys.call("_process", ShieldSystemScript.ADAPTIVE_DECAY_WINDOW + 0.1)
	_assert(sys.call("get_adaptive_stacks") == 0, "stacks should decay to 0 after window elapses")
	_assert(_near(sys.call("get_adaptive_resist_multiplier"), 1.0), "multiplier should be 1.0 after decay")
	# After decay, the next EL_A hit is unresisted again (chain restarts).
	var d: float = sys.call("process_incoming_damage", 100.0, EL_A)
	_assert(_near(d, 100.0), "post-decay hit should be unresisted, got %f" % d)
	sys.free()

func test_query_api_matches_damage() -> void:
	print("Testing query API consistency with applied damage...")
	var sys := _make_system()
	sys.call("equip_core", "adaptive")
	for i in 5:
		sys.call("process_incoming_damage", 100.0, EL_A)
		var mult: float = sys.call("get_adaptive_resist_multiplier")
		var stacks: int = sys.call("get_adaptive_stacks")
		var expected_mult := 1.0
		if stacks >= 1:
			expected_mult = maxf(1.0 - ShieldSystemScript.ADAPTIVE_MAX_RESIST, 1.0 - (0.35 + 0.15 * float(stacks - 1)))
		_assert(_near(mult, expected_mult, 0.001),
			"query multiplier %f inconsistent with stacks %d" % [mult, stacks])
	sys.free()

func test_non_adaptive_core_no_resist() -> void:
	print("Testing non-adaptive cores get no stacking resistance...")
	var sys := _make_system()
	sys.call("equip_core", "nova")
	for i in 5:
		var d: float = sys.call("process_incoming_damage", 100.0, EL_A)
		_assert(_near(d, 100.0), "nova core should not apply adaptive resistance, got %f" % d)
	_assert(sys.call("get_adaptive_stacks") == 0, "stacks must stay 0 for non-adaptive cores")
	sys.free()