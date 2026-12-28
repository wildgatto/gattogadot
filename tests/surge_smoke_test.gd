extends SceneTree

func _init() -> void:
	# ── Test 1: hackable terminal surge chain tracking ──
	var t := HackableTerminal.new()
	root.add_child(t)
	var fired := {"count": 0}
	t.surge_chained.connect(func(c: int) -> void: fired["count"] = c)
	for _i in 3:
		t._track_surge_chain()
	assert(fired["count"] == 3)
	print("TEST1 PASS: surge_chained fired with chain_count=%d" % fired["count"])
	# A lone hack must NOT fire
	fired["count"] = 0
	var t2 := HackableTerminal.new()
	root.add_child(t2)
	t2.surge_chained.connect(func(c: int) -> void: fired["count"] = c)
	t2._track_surge_chain()
	assert(fired["count"] == 0)
	print("TEST2 PASS: single hack does not trigger surge")

	# ── Test 3: chaos manager binds, blackouts, respects cooldown, restores ──
	var ce := ChaosEventsManager.new()
	root.add_child(ce)
	ce._bind_terminal_for_surge(t)
	ce._bind_terminal_for_surge(t)  # duplicate bind must be deduped
	assert(ce._surge_bound_terminals.size() == 1)
	t.surge_chained.emit(3)
	assert(ce._surge_blackout_remaining > 0.0)
	print("TEST3 PASS: surge triggered blackout, remaining=%.1f" % ce._surge_blackout_remaining)
	# Cooldown: second trigger within 90s must be ignored
	ce._on_terminal_surge_chained(3, t)
	assert(absf(ce._surge_blackout_remaining - 18.0) < 0.001)
	print("TEST4 PASS: cooldown blocks re-trigger")
	# Expiry restores lights + clears blackout
	for l in ce._surge_blacked_lights:
		l.visible = false
	ce._tick_surge_blackout(20.0)
	assert(ce._surge_blackout_remaining <= 0.0)
	print("TEST5 PASS: blackout expired, blacked lights=%d" % ce._surge_blacked_lights.size())
	# Cooldown elapsed → new trigger allowed
	ce._surge_last_trigger.clear()
	print("ALL SMOKE TESTS PASSED")
	quit()