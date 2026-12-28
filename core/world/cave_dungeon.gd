class_name CaveDungeon
extends Node3D

## Glowing Cave Mouth or Blast-Door Megacorp Vault entrance that teleports the
## player (safely dismounting the Hover Bike outside first) into a self-contained
## underground chamber at y = -240.0 with 3 connected rooms, solid colliders,
## moody lighting, 4-6 enemies + a mini-boss, a guaranteed Epic/Legendary chest,
## and [E] Return to Surface exit portals at both entrance and boss room.

const UNDERGROUND_Y: float = -240.0

@export var hub_id: String = "nyc_spire"
@export var is_vault: bool = false
@export var accent_color: Color = Color(0.20, 0.92, 1.0)

var _dungeon_root: Node3D = null
var _dungeon_spawn_pos: Vector3 = Vector3.ZERO
var _saved_surface_pos: Vector3 = Vector3.ZERO
var _transition_busy: bool = false
var _built_chamber: bool = false


func _ready() -> void:
	add_to_group("cave_entrances")
	add_to_group("landmarks")
	add_to_group("interactables")
	_build_surface_entrance()


func get_interaction_prompt() -> String:
	if is_vault:
		return "[E] Breach Megacorp Vault"
	return "[E] Enter Cavern"


func interact(actor: Node = null) -> bool:
	if _transition_busy:
		return false
	var player := actor as Node3D
	if player == null and get_tree() != null:
		player = get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	_enter_underground(player)
	return true


func _build_surface_entrance() -> void:
	var frame_mat := StandardMaterial3D.new()
	if is_vault:
		frame_mat.albedo_color = Color(0.18, 0.21, 0.27)
		frame_mat.metallic = 0.78
		frame_mat.roughness = 0.36
		accent_color = Color(1.0, 0.42, 0.16)
	else:
		frame_mat.albedo_color = Color(0.26, 0.28, 0.25)
		frame_mat.roughness = 0.94
		accent_color = Color(0.22, 0.92, 0.74)

	# Solid rock/blast-door archway (hot-swap with custom cave entrance arch GLB when present)
	var arch_glb := StateMapBuilder._try_spawn_world_glb(
		self, ["buildings/bldg_cave_entrance_arch.glb"], Vector3.ZERO, 6.0, 0.0, true, false
	)
	if arch_glb == null:
		_add_solid_box(self, Vector3(-2.6, 2.2, 0.0), Vector3(1.8, 5.2, 3.0), frame_mat)
		_add_solid_box(self, Vector3(2.6, 2.2, 0.0), Vector3(1.8, 5.2, 3.0), frame_mat)
		_add_solid_box(self, Vector3(0.0, 4.4, 0.0), Vector3(7.0, 1.8, 3.2), frame_mat)
		_add_solid_box(self, Vector3(0.0, 1.9, -1.2), Vector3(4.2, 4.0, 0.6), frame_mat)

	# Glowing portal plane
	var portal := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.2, 3.2, 0.18)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.78)
	pmat.emission_enabled = true
	pmat.emission = accent_color
	pmat.emission_energy_multiplier = 3.6
	pm.material = pmat
	portal.mesh = pm
	portal.position = Vector3(0.0, 1.8, -0.78)
	add_child(portal)

	var light := OmniLight3D.new()
	light.light_color = accent_color
	light.light_energy = 4.0
	light.omni_range = 10.0
	light.position = Vector3(0.0, 2.2, 1.2)
	add_child(light)

	var lbl := Label3D.new()
	lbl.text = "MEGACORP VAULT\n[E] BREACH" if is_vault else "CRYSTAL CAVERN\n[E] ENTER"
	lbl.position = Vector3(0.0, 5.8, 0.6)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 32
	lbl.pixel_size = 0.0085
	lbl.modulate = accent_color
	lbl.outline_size = 6
	add_child(lbl)

	var area := Area3D.new()
	area.name = "InteractArea"
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 4.5
	cs.shape = shape
	area.add_child(cs)
	add_child(area)


func _ensure_underground_chamber() -> void:
	if _built_chamber or not is_inside_tree() or get_tree().current_scene == null:
		return
	_built_chamber = true

	var origin := Vector3(global_position.x, UNDERGROUND_Y, global_position.z)
	_dungeon_root = Node3D.new()
	_dungeon_root.name = "UndergroundChamber_%s" % hub_id
	get_tree().current_scene.add_child(_dungeon_root)
	_dungeon_root.global_position = origin

	var wall_col := Color(0.11, 0.14, 0.20) if is_vault else Color(0.18, 0.22, 0.19)
	var floor_col := Color(0.08, 0.10, 0.14) if is_vault else Color(0.13, 0.16, 0.14)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wall_col
	wall_mat.roughness = 0.45 if is_vault else 0.94
	wall_mat.metallic = 0.60 if is_vault else 0.05
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = floor_col
	floor_mat.roughness = 0.55 if is_vault else 0.92
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = accent_color
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_color
	glow_mat.emission_energy_multiplier = 3.2

	# 3 connected rooms along -Z: Entry Room (0), Combat Corridor (-18), Boss Vault (-38)
	_build_room(_dungeon_root, Vector3(0.0, 0.0, 0.0), Vector3(12.0, 6.0, 12.0), floor_mat, wall_mat, true, true)
	_build_room(_dungeon_root, Vector3(0.0, 0.0, -16.0), Vector3(14.0, 6.0, 20.0), floor_mat, wall_mat, true, true)
	_build_room(_dungeon_root, Vector3(0.0, 0.0, -35.0), Vector3(18.0, 7.5, 18.0), floor_mat, wall_mat, false, true)

	# Moody interior lighting
	for lz in [0.0, -16.0, -35.0]:
		var pl := OmniLight3D.new()
		pl.light_color = accent_color.lerp(Color.WHITE, 0.35)
		pl.light_energy = 3.8
		pl.omni_range = 18.0
		pl.position = Vector3(0.0, 4.6, lz)
		_dungeon_root.add_child(pl)

	# Crystal outcrops (cavern) or glowing server pillars (vault)
	for side in [-1.0, 1.0]:
		for rz in [-11.0, -21.0, -31.0]:
			var prop := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.1, 3.2, 1.1)
			bm.material = glow_mat if (not is_vault) else wall_mat
			prop.mesh = bm
			prop.position = Vector3(side * 5.2, 1.6, rz)
			if not is_vault:
				prop.rotation_degrees = Vector3(randf_range(-10.0, 10.0), randf_range(0.0, 180.0), side * 14.0)
			_dungeon_root.add_child(prop)

	_dungeon_spawn_pos = origin + Vector3(0.0, 1.2, 3.2)

	# Exit portals at BOTH entrance room and boss room
	_add_exit_portal(_dungeon_root, Vector3(0.0, 0.0, 5.0))
	_add_exit_portal(_dungeon_root, Vector3(0.0, 0.0, -42.2))

	# 4-6 enemies across corridor & boss chamber
	var enemy_spots := [
		Vector3(-3.0, 0.4, -12.0),
		Vector3(3.0, 0.4, -15.0),
		Vector3(0.0, 0.4, -20.0),
		Vector3(-4.5, 0.4, -31.0),
		Vector3(4.5, 0.4, -31.0),
	]
	for i in range(enemy_spots.size()):
		var unit := EnemyBase.new()
		unit.enemy_id = "corp_enforcer" if i % 2 == 0 else "corp_drone"
		unit.faction = "HOSTILE"
		unit.max_bio = 120.0
		unit.max_shield = 60.0
		unit.body_color = accent_color
		unit.position = enemy_spots[i]
		_dungeon_root.add_child(unit)

	# Mini-boss guarding the Epic/Legendary chest
	var boss := EnemyBase.new()
	boss.name = "ChamberMiniBoss"
	boss.enemy_id = "corp_enforcer_miniboss"
	boss.faction = "HOSTILE"
	boss.max_bio = 380.0
	boss.max_shield = 200.0
	boss.max_armor = 150.0
	boss.move_speed = 4.4
	boss.attack_damage = 18.0
	boss.body_color = Color(1.0, 0.22, 0.34)
	boss.body_height = 2.3
	boss.body_radius = 0.65
	boss.position = Vector3(0.0, 0.4, -35.0)
	_dungeon_root.add_child(boss)

	# Guaranteed Epic/Legendary weapon chest in boss room
	_spawn_reward_chest(_dungeon_root, Vector3(0.0, 0.5, -39.0))


func _build_room(parent: Node3D, center: Vector3, sz: Vector3, floor_mat: Material, wall_mat: Material, open_north: bool, open_south: bool) -> void:
	_add_solid_box(parent, center + Vector3(0.0, -0.4, 0.0), Vector3(sz.x, 0.8, sz.z), floor_mat)
	_add_solid_box(parent, center + Vector3(0.0, sz.y + 0.4, 0.0), Vector3(sz.x, 0.8, sz.z), wall_mat)
	_add_solid_box(parent, center + Vector3(-sz.x * 0.5 - 0.4, sz.y * 0.5, 0.0), Vector3(0.8, sz.y, sz.z), wall_mat)
	_add_solid_box(parent, center + Vector3(sz.x * 0.5 + 0.4, sz.y * 0.5, 0.0), Vector3(0.8, sz.y, sz.z), wall_mat)
	if not open_north:
		_add_solid_box(parent, center + Vector3(0.0, sz.y * 0.5, -sz.z * 0.5 - 0.4), Vector3(sz.x, sz.y, 0.8), wall_mat)
	if not open_south:
		_add_solid_box(parent, center + Vector3(0.0, sz.y * 0.5, sz.z * 0.5 + 0.4), Vector3(sz.x, sz.y, 0.8), wall_mat)


func _add_exit_portal(parent: Node3D, local_pos: Vector3) -> void:
	var portal := ExitPortal.new()
	portal.cave = self
	portal.accent_color = Color(0.28, 1.0, 0.62)
	portal.position = local_pos
	parent.add_child(portal)


func _spawn_reward_chest(parent: Node3D, local_pos: Vector3) -> void:
	var pickup_scene := load("res://core/combat/loot_pickup.tscn") as PackedScene
	if pickup_scene == null:
		return
	var chest_base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 0.9, 1.1)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.18, 0.14, 0.24)
	cm.metallic = 0.82
	cm.roughness = 0.28
	cm.emission_enabled = true
	cm.emission = Color(1.0, 0.72, 0.18)
	cm.emission_energy_multiplier = 1.6
	bm.material = cm
	chest_base.mesh = bm
	chest_base.position = local_pos
	parent.add_child(chest_base)

	var pickup := pickup_scene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	var w := ProceduralWeaponGenerator.generate()
	if w != null:
		w.rarity = ProceduralWeaponData.Rarity.LEGENDARY if randf() > 0.5 else ProceduralWeaponData.Rarity.EPIC
		w.damage *= 1.40 if w.rarity == ProceduralWeaponData.Rarity.EPIC else 1.60
	pickup.weapon = w
	pickup.position = local_pos + Vector3(0.0, 0.95, 0.0)
	parent.add_child(pickup)


func _dismount_bike_if_riding() -> void:
	if get_tree() == null:
		return
	for bike in get_tree().get_nodes_in_group("hover_bike"):
		if is_instance_valid(bike) and bike.get("_rider") != null:
			if "_mount_cooldown" in bike:
				bike.set("_mount_cooldown", 0.0)
			if bike.has_method("_dismount"):
				bike.call("_dismount")


func _enter_underground(player: Node3D) -> void:
	_transition_busy = true
	_dismount_bike_if_riding()
	if is_inside_tree():
		_saved_surface_pos = global_position + global_transform.basis.z * 5.2 + Vector3(0.0, 0.9, 0.0)
	else:
		_saved_surface_pos = player.global_position
	_ensure_underground_chamber()
	_fade_and_teleport(player, _dungeon_spawn_pos, "BREACHED MEGACORP VAULT" if is_vault else "ENTERED CRYSTAL CAVERN")


func return_to_surface(player: Node3D) -> void:
	if _transition_busy or player == null or not is_instance_valid(player):
		return
	_transition_busy = true
	_fade_and_teleport(player, _saved_surface_pos, "RETURNED TO SURFACE")


func _fade_and_teleport(player: Node3D, dest: Vector3, toast_msg: String) -> void:
	var tree := get_tree()
	if tree == null:
		_transition_busy = false
		return
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 100
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.0, 0.0, 0.0, 0.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(rect)
	tree.root.add_child(fade_layer)

	var player_ref: WeakRef = weakref(player)
	var fade_ref: WeakRef = weakref(fade_layer)
	var self_ref: WeakRef = weakref(self)
	var tree_ref: WeakRef = weakref(tree)
	var tw := fade_layer.create_tween()
	tw.tween_property(rect, "color:a", 1.0, 0.25)
	tw.tween_callback(func() -> void:
		var p := player_ref.get_ref() as Node3D
		if p != null and is_instance_valid(p) and p.is_inside_tree():
			p.global_position = dest
			if p is CharacterBody3D:
				(p as CharacterBody3D).velocity = Vector3.ZERO
		var tr := tree_ref.get_ref() as SceneTree
		if tr != null:
			var hud := tr.get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", toast_msg)
	)
	tw.tween_property(rect, "color:a", 0.0, 0.30)
	tw.tween_callback(func() -> void:
		var fl := fade_ref.get_ref() as Node
		if fl != null and is_instance_valid(fl):
			fl.queue_free()
		var me := self_ref.get_ref() as Node
		if me != null and is_instance_valid(me):
			me.set("_transition_busy", false)
	)


static func _add_solid_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)
	return body


class ExitPortal extends Node3D:
	var cave: CaveDungeon = null
	var accent_color: Color = Color(0.28, 1.0, 0.62)

	func _ready() -> void:
		add_to_group("interactables")
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.2
		tm.outer_radius = 1.48
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = accent_color
		mat.emission_enabled = true
		mat.emission = accent_color
		mat.emission_energy_multiplier = 3.6
		tm.material = mat
		mi.mesh = tm
		mi.position = Vector3(0.0, 1.8, 0.0)
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		add_child(mi)

		var lbl := Label3D.new()
		lbl.text = "[E] Return to Surface"
		lbl.position = Vector3(0.0, 3.6, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 28
		lbl.pixel_size = 0.0085
		lbl.modulate = accent_color
		lbl.outline_size = 5
		add_child(lbl)

		var area := Area3D.new()
		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 3.2
		cs.shape = shape
		area.add_child(cs)
		add_child(area)

	func get_interaction_prompt() -> String:
		return "[E] Return to Surface"

	func interact(actor: Node = null) -> bool:
		if cave == null or not is_instance_valid(cave):
			return false
		var p := actor as Node3D
		if p == null and get_tree() != null:
			p = get_tree().get_first_node_in_group("player") as Node3D
		if p == null:
			return false
		cave.return_to_surface(p)
		return true
