extends SceneTree

## Smoke test for police roadblocks (3-5★ corporate heat). Run:
##   godot --headless --path . --script res://tests/qa/qa_roadblock_smoke.gd
## Exits 0 when all checks pass, 1 otherwise.

const CorporateHeatManagerScript = preload("res://core/world/corporate_heat_manager.gd")

var _started := false
var _frame := 0
var _hm: Node = null
var _player: Node3D = null
var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_setup()
	_frame += 1
	# Travel the player along -Z so a travel vector exists
	if is_instance_valid(_player):
		_player.global_position.z -= 0.25
	# Keep heat pinned at 4★ so evasion completion cannot interfere
	if _frame % 10 == 0:
		_hm.call("add_heat", 6.0)
	if _frame == 2:
		_hm.call("set_heat_level_min", 4)
		_hm.set("_drop_pod_timer", 1000000.0)
		_assert(_hm.call("get_heat_level") == 4, "heat level should be 4 after set_heat_level_min(4)")
	if _frame in [3, 5, 7, 9, 11]:
		# Cheat the spawn cadence to force roadblock drops quickly
		_hm.set("_roadblock_timer", 0.0)
	if _frame == 30:
		_check_roadblocks_spawned()
	if _frame == 40:
		_hm.call("clear_heat_instant")
		_assert(_hm.call("get_heat_level") == 0, "heat level should drop to 0 after clear_heat_instant")
	if _frame == 60:
		_check_roadblocks_despawned()
		print("\n=== ROADBLOCK SMOKE: %d passed, %d failed ===" % [_passed, _failed])
		quit(0 if _failed == 0 else 1)
	return false


func _setup() -> void:
	# The heat manager's spawn gate requires a current scene; SceneTree scripts
	# boot with none, so stage a minimal one (applies deferred, next tick).
	var scene := Node3D.new()
	scene.name = "RoadblockSmokeScene"
	change_scene_to_node(scene)
	_player = Node3D.new()
	_player.name = "Player"
	_player.add_to_group("player")
	root.add_child(_player)
	_hm = CorporateHeatManagerScript.new()
	_hm.name = "CorporateHeatManager"
	root.add_child(_hm)
	_assert(_hm.is_inside_tree(), "heat manager added to tree")


func _check_roadblocks_spawned() -> void:
	var members: Array[Node] = []
	for n in get_nodes_in_group("heat_roadblocks"):
		members.append(n)
	_assert(members.size() == 3, "exactly ROADBLOCK_MAX_LIVE (3) roadblocks alive, got %d" % members.size())
	for b in members:
		var body_found := false
		for c in b.get_children():
			if c is StaticBody3D:
				body_found = true
		_assert(body_found, "roadblock has a physical blocker StaticBody3D")
		# Player travels along -Z; roadblocks must spawn AHEAD of the player
		var ahead_ok := false
		var dist := 0.0
		if b is Node3D:
			ahead_ok = (b as Node3D).global_position.z < _player.global_position.z - 15.0
			dist = (b as Node3D).global_position.distance_to(_player.global_position)
		_assert(ahead_ok, "roadblock spawns ahead of travel vector (-Z)")
		_assert(dist > 10.0 and dist < 60.0, "roadblock placed within sane lookhead range (got %.1f)" % dist)


func _check_roadblocks_despawned() -> void:
	var members := 0
	for n in get_nodes_in_group("heat_roadblocks"):
		if is_instance_valid(n):
			members += 1
	_assert(members == 0, "all roadblocks despawned after heat cleared, %d remain" % members)