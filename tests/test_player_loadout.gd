extends SceneTree

## T03 integration test: procedural 4-slot loadout, hitscan damage, reload,
## weapon cycling and the HUD readout, all exercised headlessly.

var _failures: int = 0
var _loadout_events: Array[Dictionary] = []


func _initialize() -> void:
	_run_tests()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  [PASS] %s" % message)
	else:
		_failures += 1
		printerr("  [FAIL] %s" % message)


func _on_weapon_loadout_changed(
	_slots: Array,
	active_slot: int,
	ammo_in_mag: int,
	magazine_size: int,
	reloading: bool,
	weapon_name: String,
	rarity_name: String,
	element_name: String
) -> void:
	_loadout_events.append({
		"slot_count": _slots.size(),
		"active_slot": active_slot,
		"ammo": ammo_in_mag,
		"magazine": magazine_size,
		"reloading": reloading,
		"weapon_name": weapon_name,
		"rarity_name": rarity_name,
		"element_name": element_name,
	})


func _run_tests() -> void:
	print("--- Starting Player Loadout Tests ---")
	# Autoload singletons are registered by the main loop after the first frames,
	# and the `-s` main script cannot resolve them as compile-time identifiers.
	for _i in 3:
		await process_frame
	var bus: Node = root.get_node("/root/SignalBus")
	bus.weapon_loadout_changed.connect(_on_weapon_loadout_changed)

	var scene := Node3D.new()
	scene.name = "TestScene"
	root.add_child(scene)
	current_scene = scene

	var player = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	for _i in 3:
		await process_frame

	# 1. Procedural 4-slot loadout is generated and fully loaded.
	_check(player._loadout.size() == 4, "loadout contains 4 procedural weapons")
	_check(player._ammo_in_mag.size() == 4, "one ammo pool per slot")
	var ammo_ok := true
	for i in 4:
		if player._ammo_in_mag[i] != player._loadout[i].magazine_size:
			ammo_ok = false
	_check(ammo_ok, "each slot starts fully loaded")
	_check(not _loadout_events.is_empty() and _loadout_events[0]["active_slot"] == 0,
		"weapon_loadout_changed emitted at startup")
	_check(_loadout_events[0]["slot_count"] == 4, "startup event reports 4 slots")
	_check(player._weapon_vm != null, "viewmodel attached to camera")

	# 2. Hitscan fire drains the enemy's shield/health and decrements the magazine.
	# Aim the camera precisely at the raider: the headless player free-falls a
	# load-dependent amount before we freeze it, so the camera height varies run
	# to run. A fixed pitch could place the ray under/over the capsule (flaky
	# 135 -> 135 misses); solving for the pitch through the enemy keeps it solid.
	player.set_physics_process(false)
	var enemy = load("res://scenes/enemy_raider.tscn").instantiate()
	scene.add_child(enemy)
	enemy.global_position = Vector3(0.0, 0.0, -4.0)
	enemy.set_physics_process(false)
	for _i in 2:
		await process_frame
	var cam: Camera3D = player.get_node("Head/Camera3D")
	var aim_delta: Vector3 = enemy.global_position + Vector3(0.0, 0.45, 0.0) - cam.global_position
	cam.rotation.x = asin(aim_delta.y / aim_delta.length())
	var total_before: float = enemy.health.current_shield + enemy.health.current_health
	var mag_before: int = player._ammo_in_mag[0]
	var shots := 6
	for _shot in shots:
		player._fire_cd_timer = 0.0
		player._try_fire()
	var total_after: float = enemy.health.current_shield + enemy.health.current_health
	_check(total_after < total_before,
		"hitscan fire depleted enemy shield/health (%.1f -> %.1f)" % [total_before, total_after])
	_check(player._ammo_in_mag[0] == mag_before - shots or player._is_reloading(),
		"magazine decremented per shot (auto-reload kicks in when dry)")

	# 3. Manual reload (R) refills the active slot.
	player._ammo_in_mag[0] = 1
	player._start_reload()
	_check(player._is_reloading(), "reload starts on a partially emptied magazine")
	player._tick_combat(player._current_weapon().reload_time + 0.05)
	_check(not player._is_reloading(), "reload completes after reload_time")
	_check(player._ammo_in_mag[0] == player._current_weapon().magazine_size,
		"magazine refilled after reload")

	# 4. Weapon cycling (Tab) walks through every slot and wraps.
	var seen_slots: Array[int] = []
	for _step in 4:
		seen_slots.append(player._active_slot)
		player._cycle_slot(1)
	_check(seen_slots == [0, 1, 2, 3], "cycling walks slots 1->2->3->4 (got %s)" % str(seen_slots))
	_check(player._active_slot == 0, "cycling wraps back to slot 1")
	var last_event = _loadout_events.back()
	_check(last_event["active_slot"] == 0, "loadout event tracks the active slot")
	_check(last_event["weapon_name"] == player._current_weapon().display_name,
		"loadout event carries the active weapon name")
	_check(last_event["element_name"] in ProceduralWeaponData.ELEMENT_NAMES,
		"loadout event carries a valid element name (%s)" % last_event["element_name"])

	# 5. HUD readout reflects the active weapon.
	var hud = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	player._cycle_slot(1)
	await process_frame
	var label_text: String = hud.weapon_label.text
	_check(label_text.contains(player._current_weapon().display_name),
		"HUD shows the active weapon name: %s" % label_text)
	_check(label_text.contains("AMMO"), "HUD shows an ammo readout")
	_check(label_text.contains("SLOT 2/4"), "HUD shows the slot index (2/4)")
	# Rarity must be checked against the *currently displayed* weapon (slot 1 after
	# the cycle above), not the stale pre-cycle event.
	var cur_rarity := ProceduralWeaponData.rarity_name(player._current_weapon().rarity)
	_check(label_text.contains(cur_rarity) or label_text.contains(cur_rarity.to_upper()),
		"HUD shows the rarity tier (%s)" % cur_rarity)

	print("--- Player Loadout Tests: %d failure(s) ---" % _failures)
	quit(1 if _failures > 0 else 0)