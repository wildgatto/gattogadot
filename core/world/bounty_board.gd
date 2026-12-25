class_name BountyBoard
extends Node3D

## State High-Value Target (HVT) Bounty terminal. Interacting ([E]) spawns a
## named elite miniboss somewhere in the state with a custom waypoint beacon
## and guarantees a Rare/Epic/Legendary weapon drop on elimination.

signal bounty_started(target_name: String, target_node: Node3D)
signal bounty_completed(target_name: String)

const HVT_NAMES: Array[String] = [
	"VICE-PREX KARN",
	"AUDITOR VEX-9",
	"NULL-WARDEN SABLE",
	"DIRECTOR HELIOS",
	"IRON-SYNTH MARA",
	"PROXY OMEGA-4",
]

@export var hub_id: String = "nyc_spire"
@export var spawn_distance_min: float = 34.0
@export var spawn_distance_max: float = 54.0

var _active_target: EnemyBase = null
var _active_name: String = ""
var _waypoint_marker: MeshInstance3D = null


func _ready() -> void:
	add_to_group("bounty_boards")
	add_to_group("interactables")
	_build_board_visual()


func get_interaction_prompt() -> String:
	if _active_target != null and is_instance_valid(_active_target):
		return "[E] Track Active Bounty: %s" % _active_name
	return "[E] Accept High-Value Target Bounty"


func interact(_actor: Node = null) -> bool:
	if _active_target != null and is_instance_valid(_active_target):
		_notify_hud("Bounty Active: Eliminate %s!" % _active_name)
		return true
	spawn_bounty()
	return true


func _build_board_visual() -> void:
	var pillar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 2.6, 0.45)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.16, 0.22)
	mat.metallic = 0.72
	mat.roughness = 0.35
	bm.material = mat
	pillar.mesh = bm
	pillar.position = Vector3(0.0, 1.3, 0.0)
	add_child(pillar)

	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.15, 1.45, 0.1)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.28, 0.22)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.28, 0.22)
	smat.emission_energy_multiplier = 2.6
	sm.material = smat
	screen.mesh = sm
	screen.position = Vector3(0.0, 1.55, 0.26)
	add_child(screen)

	var lbl := Label3D.new()
	lbl.text = "HVT BOUNTY\n[E] ACCEPT"
	lbl.position = Vector3(0.0, 3.4, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 30
	lbl.pixel_size = 0.0085
	lbl.modulate = Color(1.0, 0.38, 0.24)
	lbl.outline_size = 6
	add_child(lbl)

	var area := Area3D.new()
	area.name = "InteractArea"
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 4.0
	cs.shape = shape
	area.add_child(cs)
	add_child(area)


func spawn_bounty() -> Node3D:
	if not is_inside_tree() or get_tree().current_scene == null:
		return null
	var host := get_tree().current_scene
	var angle := randf() * TAU
	var dist := randf_range(spawn_distance_min, spawn_distance_max)
	var bx := global_position.x + cos(angle) * dist
	var bz := global_position.z + sin(angle) * dist
	var by := StateMapBuilder.sample_terrain_height(bx, bz, hub_id) + 0.4
	var bpos := Vector3(bx, by, bz)

	_active_name = HVT_NAMES[randi() % HVT_NAMES.size()]
	var boss := EnemyBase.new()
	boss.name = "HVT_%s" % _active_name.replace(" ", "_")
	boss.enemy_id = "corp_enforcer_hvt"
	boss.set_meta("display_name", _active_name)
	boss.set_meta("is_bounty_hvt", true)
	boss.faction = "HOSTILE"
	boss.max_bio = 420.0
	boss.max_shield = 220.0
	boss.max_armor = 160.0
	boss.move_speed = 4.8
	boss.attack_damage = 20.0
	boss.body_color = Color(1.0, 0.18, 0.36)
	boss.body_height = 2.35
	boss.body_radius = 0.65
	boss.loot_drop_chance = 0.0 # We spawn guaranteed Rare/Epic/Legendary manually
	boss.enemy_died.connect(_on_bounty_killed)
	host.add_child(boss)
	boss.global_position = bpos
	_active_target = boss

	_attach_waypoint_beacon(boss)
	bounty_started.emit(_active_name, boss)
	_notify_hud("BOUNTY MARKED: %s — Eliminate for Rare+ weapon!" % _active_name)
	return boss


func _attach_waypoint_beacon(target: Node3D) -> void:
	if _waypoint_marker != null and is_instance_valid(_waypoint_marker):
		_waypoint_marker.queue_free()
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.22
	cyl.height = 38.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.22, 0.32, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.22, 0.32)
	mat.emission_energy_multiplier = 3.2
	cyl.material = mat
	pillar.mesh = cyl
	pillar.position = Vector3(0.0, 19.0, 0.0)
	target.add_child(pillar)
	_waypoint_marker = pillar


func _on_bounty_killed(enemy: EnemyBase) -> void:
	var drop_pos := enemy.global_position if (enemy != null and enemy.is_inside_tree()) else global_position
	_spawn_guaranteed_bounty_loot(drop_pos)
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_credits"):
			sm.call("add_credits", 250)
		if sm.has_method("add_xp"):
			sm.call("add_xp", 120)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("bounty_killed", _active_name, PackedStringArray(["hvt", hub_id]), enemy)
	_notify_hud("BOUNTY ELIMINATED: %s (+250 CR, Guaranteed Rare+ Drop!)" % _active_name)
	bounty_completed.emit(_active_name)
	_active_target = null
	_waypoint_marker = null


func _spawn_guaranteed_bounty_loot(pos: Vector3) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var pickup_scene := load("res://core/combat/loot_pickup.tscn") as PackedScene
	if pickup_scene == null:
		return
	var pickup := pickup_scene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	var roll := randf()
	var forced_rarity := ProceduralWeaponData.Rarity.RARE
	if roll > 0.80:
		forced_rarity = ProceduralWeaponData.Rarity.LEGENDARY
	elif roll > 0.40:
		forced_rarity = ProceduralWeaponData.Rarity.EPIC
	var w := ProceduralWeaponGenerator.generate()
	if w != null:
		w.rarity = forced_rarity
		var mult := 1.15 if forced_rarity == ProceduralWeaponData.Rarity.RARE else (1.30 if forced_rarity == ProceduralWeaponData.Rarity.EPIC else 1.50)
		w.damage *= mult
	pickup.weapon = w
	tree.current_scene.add_child(pickup)
	pickup.global_position = pos + Vector3(0.0, 0.8, 0.0)


func _notify_hud(msg: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg)
