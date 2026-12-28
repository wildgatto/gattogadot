extends SceneTree

const DRONE_SCENE := "res://packs/base_campaign/enemies/corp_drone.tscn"
const ENFORCER_SCENE := "res://packs/base_campaign/enemies/corp_enforcer.tscn"
const BOSS_SCENE := "res://packs/base_campaign/enemies/corp_juggernaut_boss.tscn"

var _done := false

# NOTE: during SceneTree `_initialize()` the root viewport is NOT inside the
# tree yet, so nodes added there never receive `_ready()`. Defer the tests to
# the first process frame, when the tree is live.
func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		run_tests()
		quit()
	return true

func run_tests() -> void:
	print("--- Starting EnemyBase Tests ---")

	test_scenes_load()
	test_group_membership()
	test_receive_hit()
	test_lethal_hit()
	print("--- All Tests Completed ---")

func test_scenes_load() -> void:
	print("Testing enemy scenes load...")
	for path in [DRONE_SCENE, ENFORCER_SCENE, BOSS_SCENE]:
		var scene: PackedScene = load(path)
		assert(scene != null, "Scene failed to load: %s" % path)
		var enemy := scene.instantiate()
		assert(enemy is EnemyBase, "Root node is not EnemyBase: %s" % path)
		root.add_child(enemy)
		assert(enemy.is_inside_tree(), "Enemy not in tree: %s" % path)
		assert(enemy.health != null, "Health component missing on: %s" % path)
	print("  [PASS] Scene load")

func test_group_membership() -> void:
	print("Testing enemy group membership and stats...")
	var drone: EnemyBase = load(DRONE_SCENE).instantiate()
	var enforcer: EnemyBase = load(ENFORCER_SCENE).instantiate()
	var boss: EnemyBase = load(BOSS_SCENE).instantiate()
	root.add_child(drone)
	root.add_child(enforcer)
	root.add_child(boss)
	assert(drone.is_in_group("enemies"), "Drone not in 'enemies' group")
	assert(enforcer.is_in_group("enemies"), "Enforcer not in 'enemies' group")
	assert(boss.is_in_group("enemies"), "Boss not in 'enemies' group")
	assert(drone.health.max_bio == 40.0, "Drone max_bio wrong")
	assert(enforcer.health.max_bio == 120.0, "Enforcer max_bio wrong")
	assert(boss.health.max_bio == 600.0, "Boss max_bio wrong")
	assert(boss.health.max_shield == 200.0, "Boss max_shield wrong")
	assert(boss.health.max_armor == 150.0, "Boss max_armor wrong")
	print("  [PASS] Group + stats")

func test_receive_hit() -> void:
	print("Testing receive_hit contract...")
	var drone: EnemyBase = load(DRONE_SCENE).instantiate()
	root.add_child(drone)
	assert(drone.has_method("receive_hit"), "Enemy lacks receive_hit method")
	var before := drone.health.current_bio
	var drone_shield_before := drone.health.current_shield
	# 30 kinetic: drone shield (15) absorbs the first 15, remaining 15 lands on bio.
	drone.receive_hit(30.0, DamageTypes.Element.KINETIC, false, drone.global_position)
	assert(drone.health.current_shield < drone_shield_before, "Drone shield did not deplete")
	assert(drone.health.current_bio == before - 15.0, "Kinetic damage not applied to bio")
	var enforcer: EnemyBase = load(ENFORCER_SCENE).instantiate()
	root.add_child(enforcer)
	var shield_before := enforcer.health.current_shield
	enforcer.receive_hit(10.0, DamageTypes.Element.KINETIC, false, enforcer.global_position)
	assert(enforcer.health.current_shield < shield_before, "Shield did not deplete on enforcer")
	print("  [PASS] receive_hit")

func test_lethal_hit() -> void:
	print("Testing lethal hit -> death...")
	var drone: EnemyBase = load(DRONE_SCENE).instantiate()
	root.add_child(drone)
	var died := {"fired": false}
	drone.enemy_died.connect(func(_e: EnemyBase) -> void: died.fired = true)
	drone.receive_hit(9999.0, DamageTypes.Element.KINETIC, false, drone.global_position)
	assert(drone._dead, "Enemy not marked dead after lethal hit")
	assert(died.fired, "enemy_died signal not emitted")
	print("  [PASS] lethal hit")