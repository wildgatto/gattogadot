class_name HarvesterGauntlet
extends Node3D

## Endless "Harvester Gauntlet" Cyber-Colosseum Arena & Boss Rush mode.
## High-contrast ink-outlined sci-fi combat colosseum with paneled metallic deck,
## converging energy conduits, raised Harvester spawn pad, buttressed retaining walls,
## spectator catwalks, corner floodlight towers, animated holo perimeter barrier rings,
## glowing supply pad markers, live Harvester Tier holographic banners, pulsing crimson
## beacons, and rising plasma-ember particles (scaled for Laptop Low).

signal return_to_garage_requested()
signal run_ended(wave: int, score: int, new_record: bool)

const JumpPadScript = preload("res://core/world/jump_pad.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const EvilAIHarvesterScript = preload("res://core/enemies/evil_ai_harvester.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const WackyGadgetsScript = preload("res://core/combat/wacky_gadgets.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const ARENA_HALF: float = 28.0
const INTERMISSION_SEC: float = 3.5

const MUTATOR_DEFS: Array[Dictionary] = [
	{"id": "low_gravity", "label": "Low Gravity", "desc": "0.45× gravity — massive air combat", "mult_bonus": 0.35},
	{"id": "big_head", "label": "Big-Head Chaos", "desc": "3× enemy head scale", "mult_bonus": 0.25},
	{"id": "all_mimics", "label": "All Mimics", "desc": "Every supply terminal/crate is a hostile Mimic-Bot", "mult_bonus": 0.50},
	{"id": "turbo_cooldowns", "label": "Turbo Cooldowns", "desc": "2× faster gadgets, shields & vehicle boost", "mult_bonus": 0.20},
]

const CORP_PALETTES: Array[Dictionary] = [
	{"id": "omnisynergy", "name": "OmniSynergy", "color": Color(1.0, 0.56, 0.16)},
	{"id": "vektorcore", "name": "VektorCore", "color": Color(0.66, 0.32, 1.0)},
	{"id": "nullforge", "name": "NullForge", "color": Color(1.0, 0.24, 0.30)},
]

const STATE_CODES: Array[String] = ["NY", "TX", "CA", "FL", "OH", "WA", "CO", "NV", "IL", "MI"]

var spawn_point: Vector3 = Vector3(0.0, 1.2, 16.0)

var mutators: Dictionary = {
	"low_gravity": false,
	"big_head": false,
	"all_mimics": false,
	"turbo_cooldowns": false,
}

var is_run_active: bool = false
var is_ended: bool = false
var current_wave: int = 0
var score: int = 0
var _enemies_alive: Array[Node3D] = []
var _wave_container: Node3D = null
var _loot_container: Node3D = null
var _intermission_timer: float = 0.0
var _waiting_next_wave: bool = false
var _player_ref: CharacterBody3D = null
var _is_high_quality: bool = true

# Animated arena visuals
var _anim_time: float = 0.0
var _barrier_rings: Array[MeshInstance3D] = []
var _beacon_mats: Array[StandardMaterial3D] = []
var _beacon_lights: Array[OmniLight3D] = []
var _center_pad_ring: MeshInstance3D = null
var _banner_labels: Array[Label3D] = []

# Shared stylized materials
var _mat_floor_panel: StandardMaterial3D = null
var _mat_wall_corrugated: StandardMaterial3D = null
var _mat_steel: StandardMaterial3D = null
var _mat_steel_outlined: StandardMaterial3D = null
var _mat_gunmetal: StandardMaterial3D = null
var _mat_hazard_amber: StandardMaterial3D = null
var _mat_hazard_red: StandardMaterial3D = null
var _mat_trim_red: StandardMaterial3D = null
var _mat_trim_cyan: StandardMaterial3D = null
var _mat_trim_green: StandardMaterial3D = null

# UI layers
var _selector_layer: CanvasLayer = null
var _hud_layer: CanvasLayer = null
var _end_layer: CanvasLayer = null
var _mult_label: Label = null
var _best_label: Label = null
var _hud_wave_lbl: Label = null
var _hud_enemy_lbl: Label = null
var _hud_score_lbl: Label = null
var _hud_mut_lbl: Label = null
var _end_summary_lbl: Label = null
var _end_record_lbl: Label = null
var _checkboxes: Dictionary = {}
var _supply_terminals: Array[GauntletSupplyTerminal] = []


func _ready() -> void:
	name = "HarvesterGauntletArena"
	add_to_group("harvester_gauntlet")
	_is_high_quality = CombatJuice.is_high_quality()

	_wave_container = Node3D.new()
	_wave_container.name = "WaveEnemies"
	add_child(_wave_container)

	_loot_container = Node3D.new()
	_loot_container.name = "WaveLoot"
	add_child(_loot_container)

	_init_materials()
	_build_arena_shell()
	_build_tactical_props()
	_build_lighting()
	_build_selector_ui()
	_build_gauntlet_hud()
	_build_end_ui()
	_refresh_tier_banners()

	open_mutator_selector()


func _exit_tree() -> void:
	cleanup()


func bind_player(player_node: CharacterBody3D) -> void:
	_player_ref = player_node


func is_overlay_open() -> bool:
	return (
		(_selector_layer != null and is_instance_valid(_selector_layer) and _selector_layer.visible)
		or (_end_layer != null and is_instance_valid(_end_layer) and _end_layer.visible)
	)


func get_score_multiplier() -> float:
	var mult := 1.0
	for def in MUTATOR_DEFS:
		var mid := str(def["id"])
		if bool(mutators.get(mid, false)):
			mult += float(def["mult_bonus"])
	return mult


func cleanup() -> void:
	_reset_mutator_effects()
	Engine.time_scale = 1.0
	_clear_wave_nodes()
	_clear_loot_nodes()
	_barrier_rings.clear()
	_beacon_mats.clear()
	_beacon_lights.clear()
	_banner_labels.clear()
	for layer_node in [_selector_layer, _hud_layer, _end_layer]:
		if layer_node != null and is_instance_valid(layer_node):
			layer_node.queue_free()
	_selector_layer = null
	_hud_layer = null
	_end_layer = null


func _apply_mutator_effects() -> void:
	var player := _get_player()
	if player != null:
		player.set_meta("gravity_scale_mult", 0.45 if bool(mutators["low_gravity"]) else 1.0)
		player.set_meta("cooldown_speed_mult", 2.0 if bool(mutators["turbo_cooldowns"]) else 1.0)
	var gadgets := get_tree().get_first_node_in_group("wacky_gadgets") if get_tree() != null else null
	if gadgets != null and gadgets.has_method("set_big_head_scale_override"):
		gadgets.call("set_big_head_scale_override", 3.0 if bool(mutators["big_head"]) else 0.0)


func _reset_mutator_effects() -> void:
	var player := _get_player()
	if player != null and is_instance_valid(player):
		player.set_meta("gravity_scale_mult", 1.0)
		player.set_meta("cooldown_speed_mult", 1.0)
	if get_tree() != null:
		var gadgets := get_tree().get_first_node_in_group("wacky_gadgets")
		if gadgets != null and gadgets.has_method("set_big_head_scale_override"):
			gadgets.call("set_big_head_scale_override", 0.0)


func _get_player() -> CharacterBody3D:
	if _player_ref != null and is_instance_valid(_player_ref):
		return _player_ref
	if get_tree() != null:
		_player_ref = get_tree().get_first_node_in_group("player") as CharacterBody3D
	return _player_ref


# ---------------------------------------------------------------------------
# Stylized Material Palette
# ---------------------------------------------------------------------------

func _init_materials() -> void:
	_mat_floor_panel = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.16, 0.19, 0.25), Vector3(11.0, 11.0, 1.0), 0.54, 0.46, true, false
	)
	_mat_wall_corrugated = StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.09, 0.11, 0.16), Vector3(9.0, 2.5, 1.0), 0.64, 0.42, true, 0.020
	)
	_mat_steel = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.09, 0.11, 0.15), Vector3(3.0, 1.0, 1.0), 0.82, 0.34, false, false
	)
	_mat_steel_outlined = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.10, 0.12, 0.17), Vector3(2.0, 2.0, 1.0), 0.80, 0.32, false, true, 0.018
	)
	_mat_gunmetal = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.15, 0.18, 0.24), Vector3(2.0, 2.0, 1.0), 0.72, 0.36, true, true, 0.016
	)
	_mat_hazard_amber = StylizedMaterialLibScript.make_hazard_material(
		Color(0.96, 0.68, 0.12), Color(0.08, 0.09, 0.12), Vector3(5.0, 1.0, 1.0), true, 0.014
	)
	_mat_hazard_red = StylizedMaterialLibScript.make_hazard_material(
		Color(0.98, 0.20, 0.24), Color(0.07, 0.08, 0.11), Vector3(4.0, 1.0, 1.0), true, 0.014
	)
	_mat_trim_red = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.22, 0.26), 2.5)
	_mat_trim_cyan = StylizedMaterialLibScript.make_emissive_material(Color(0.18, 0.92, 1.0), 2.3)
	_mat_trim_green = StylizedMaterialLibScript.make_emissive_material(Color(0.24, 1.0, 0.56), 2.2)


# ---------------------------------------------------------------------------
# Cyber-Colosseum Arena Construction
# ---------------------------------------------------------------------------

func _build_arena_shell() -> void:
	# Paneled metallic arena deck (preserves exact collision footprint)
	_add_solid_box("ArenaFloor", Vector3(ARENA_HALF * 2.0, 1.0, ARENA_HALF * 2.0), Vector3(0.0, -0.5, 0.0), _mat_floor_panel)

	# 8 recessed glowing energy conduits converging on the central spawn pad
	for i in range(8):
		var ang_deg := float(i) * 45.0
		var conduit := Node3D.new()
		conduit.name = "EnergyConduit_%d" % i
		conduit.rotation_degrees.y = ang_deg
		add_child(conduit)
		var len_c := 20.5 if (i % 2 == 0) else 28.0
		var glow_m := _mat_trim_red if (i % 2 == 0) else _mat_trim_cyan
		_add_child_box(conduit, Vector3(0.62, 0.03, len_c), Vector3(0.0, 0.012, 6.2 + len_c * 0.5), _mat_steel)
		_add_child_box(conduit, Vector3(0.20, 0.036, len_c), Vector3(0.0, 0.022, 6.2 + len_c * 0.5), glow_m)

	# Raised central Harvester boss spawn pad
	var pad := Node3D.new()
	pad.name = "CenterHarvesterPad"
	add_child(pad)

	var plinth := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 5.9
	pm.bottom_radius = 6.7
	pm.height = 0.22
	pm.radial_segments = 16
	pm.material = _mat_gunmetal
	plinth.mesh = pm
	plinth.position = Vector3(0.0, 0.11, 0.0)
	pad.add_child(plinth)

	var rim_base := MeshInstance3D.new()
	var rb := CylinderMesh.new()
	rb.top_radius = 6.8
	rb.bottom_radius = 7.05
	rb.height = 0.08
	rb.radial_segments = 16
	rb.material = _mat_hazard_red
	rim_base.mesh = rb
	rim_base.position = Vector3(0.0, 0.04, 0.0)
	pad.add_child(rim_base)

	var core_disk := MeshInstance3D.new()
	var cd := CylinderMesh.new()
	cd.top_radius = 2.6
	cd.bottom_radius = 2.9
	cd.height = 0.06
	cd.radial_segments = 16
	cd.material = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.18, 0.24), 2.4, 0.78)
	core_disk.mesh = cd
	core_disk.position = Vector3(0.0, 0.23, 0.0)
	pad.add_child(core_disk)

	_center_pad_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 6.2
	tm.outer_radius = 6.6
	tm.material = _mat_trim_red
	_center_pad_ring.mesh = tm
	_center_pad_ring.position = Vector3(0.0, 0.24, 0.0)
	pad.add_child(_center_pad_ring)

	# 4 solid ribbed perimeter retaining walls (exact original collision bounds)
	var wh := 11.0
	_add_solid_box("WallN", Vector3(ARENA_HALF * 2.0, wh, 1.6), Vector3(0.0, wh * 0.5, -ARENA_HALF), _mat_wall_corrugated)
	_add_solid_box("WallS", Vector3(ARENA_HALF * 2.0, wh, 1.6), Vector3(0.0, wh * 0.5, ARENA_HALF), _mat_wall_corrugated)
	_add_solid_box("WallW", Vector3(1.6, wh, ARENA_HALF * 2.0), Vector3(-ARENA_HALF, wh * 0.5, 0.0), _mat_wall_corrugated)
	_add_solid_box("WallE", Vector3(1.6, wh, ARENA_HALF * 2.0), Vector3(ARENA_HALF, wh * 0.5, 0.0), _mat_wall_corrugated)

	# Hazard base skirting & glowing containment trim bands
	_add_visual_box("SkirtN", Vector3(ARENA_HALF * 1.94, 0.75, 0.2), Vector3(0.0, 0.375, -ARENA_HALF + 0.90), _mat_hazard_red)
	_add_visual_box("SkirtS", Vector3(ARENA_HALF * 1.94, 0.75, 0.2), Vector3(0.0, 0.375, ARENA_HALF - 0.90), _mat_hazard_amber)
	_add_visual_box("SkirtW", Vector3(0.2, 0.75, ARENA_HALF * 1.94), Vector3(-ARENA_HALF + 0.90, 0.375, 0.0), _mat_hazard_red)
	_add_visual_box("SkirtE", Vector3(0.2, 0.75, ARENA_HALF * 1.94), Vector3(ARENA_HALF - 0.90, 0.375, 0.0), _mat_hazard_amber)

	_add_visual_box("TrimN", Vector3(ARENA_HALF * 1.9, 0.22, 0.2), Vector3(0.0, 5.2, -ARENA_HALF + 0.92), _mat_trim_red)
	_add_visual_box("TrimS", Vector3(ARENA_HALF * 1.9, 0.22, 0.2), Vector3(0.0, 5.2, ARENA_HALF - 0.92), _mat_trim_cyan)
	_add_visual_box("TrimW", Vector3(0.2, 0.22, ARENA_HALF * 1.9), Vector3(-ARENA_HALF + 0.92, 5.2, 0.0), _mat_trim_red)
	_add_visual_box("TrimE", Vector3(0.2, 0.22, ARENA_HALF * 1.9), Vector3(ARENA_HALF - 0.92, 5.2, 0.0), _mat_trim_cyan)

	# Angled structural buttresses bracing all 4 colosseum walls
	for offset in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		_add_buttress("ButtressN_%d" % int(offset), Vector3(offset, 0.0, -ARENA_HALF + 1.5), 0.0)
		_add_buttress("ButtressS_%d" % int(offset), Vector3(offset, 0.0, ARENA_HALF - 1.5), 180.0)
		_add_buttress("ButtressW_%d" % int(offset), Vector3(-ARENA_HALF + 1.5, 0.0, offset), 90.0)
		_add_buttress("ButtressE_%d" % int(offset), Vector3(ARENA_HALF - 1.5, 0.0, offset), -90.0)

	# Elevated perimeter spectator gantry / catwalk ring
	_build_perimeter_gantry("GantryN", Vector3(0.0, 6.2, -ARENA_HALF + 2.35), Vector3(ARENA_HALF * 1.92, 0.24, 2.2), "south")
	_build_perimeter_gantry("GantryS", Vector3(0.0, 6.2, ARENA_HALF - 2.35), Vector3(ARENA_HALF * 1.92, 0.24, 2.2), "north")
	_build_perimeter_gantry("GantryW", Vector3(-ARENA_HALF + 2.35, 6.2, 0.0), Vector3(2.2, 0.24, ARENA_HALF * 1.78), "east")
	_build_perimeter_gantry("GantryE", Vector3(ARENA_HALF - 2.35, 6.2, 0.0), Vector3(2.2, 0.24, ARENA_HALF * 1.78), "west")

	# Overhead structural truss beams framing the open-top combat pit
	for z_pos in [-16.0, 0.0, 16.0]:
		_build_overhead_truss("Truss_%d" % int(z_pos), Vector3(0.0, 11.4, z_pos), ARENA_HALF * 2.0)

	# 4 elevated corner catwalk platforms (preserving exact original collisions)
	for corner in [
		Vector3(-20.5, 3.2, -20.5),
		Vector3(20.5, 3.2, -20.5),
		Vector3(-20.5, 3.2, 20.5),
		Vector3(20.5, 3.2, 20.5),
	]:
		_add_solid_box("CornerPlatform", Vector3(8.5, 0.6, 8.5), corner, _mat_gunmetal)
		_add_visual_box("CornerTrim", Vector3(8.7, 0.14, 8.7), corner + Vector3(0.0, 0.28, 0.0), _mat_hazard_amber)
		_add_visual_box("CornerSupport", Vector3(1.2, 3.1, 1.2), Vector3(corner.x, 1.55, corner.z), _mat_steel_outlined)

	# 4 corner stadium floodlight towers
	for corner_t in [
		{"pos": Vector3(-ARENA_HALF + 1.2, 0.0, -ARENA_HALF + 1.2), "look": Vector3(0.0, 0.0, 0.0)},
		{"pos": Vector3(ARENA_HALF - 1.2, 0.0, -ARENA_HALF + 1.2), "look": Vector3(0.0, 0.0, 0.0)},
		{"pos": Vector3(-ARENA_HALF + 1.2, 0.0, ARENA_HALF - 1.2), "look": Vector3(0.0, 0.0, 0.0)},
		{"pos": Vector3(ARENA_HALF - 1.2, 0.0, ARENA_HALF - 1.2), "look": Vector3(0.0, 0.0, 0.0)},
	]:
		_build_floodlight_tower(corner_t["pos"] as Vector3, corner_t["look"] as Vector3)

	# Animated crimson / cyan holographic perimeter barrier rings above the walls
	var ring_specs := [
		{"y": 12.2, "r": ARENA_HALF - 0.8, "color": Color(1.0, 0.20, 0.28), "alpha": 0.42},
		{"y": 15.6, "r": ARENA_HALF - 1.4, "color": Color(0.18, 0.90, 1.0), "alpha": 0.34},
	]
	for rs_idx in range(ring_specs.size()):
		var rs: Dictionary = ring_specs[rs_idx]
		var rmat := StylizedMaterialLibScript.make_emissive_material(
			rs["color"] as Color, 2.6 if _is_high_quality else 1.4, float(rs["alpha"])
		)
		var ring := MeshInstance3D.new()
		ring.name = "HoloPerimeterRing_%d" % rs_idx
		var r_mesh := CylinderMesh.new()
		var rad := float(rs["r"])
		r_mesh.top_radius = rad
		r_mesh.bottom_radius = rad
		r_mesh.height = 0.55 if rs_idx == 0 else 0.35
		r_mesh.radial_segments = 48
		r_mesh.cap_top = false
		r_mesh.cap_bottom = false
		r_mesh.material = rmat
		ring.mesh = r_mesh
		ring.position = Vector3(0.0, float(rs["y"]), 0.0)
		add_child(ring)
		_barrier_rings.append(ring)

	# Distant cyber-colosseum skyline silhouettes using urban_facade.gdshader
	_build_colosseum_backdrop()

	# Hero arena signage + live holographic Harvester Tier banners on N & W/E walls
	var sign_lbl := Label3D.new()
	sign_lbl.text = "HARVESTER GAUNTLET"
	sign_lbl.font_size = 64
	sign_lbl.pixel_size = 0.013
	sign_lbl.outline_size = 10
	sign_lbl.modulate = Color(1.0, 0.28, 0.30)
	sign_lbl.position = Vector3(0.0, 9.4, -ARENA_HALF + 1.4)
	add_child(sign_lbl)

	_build_tier_banner("BannerN", Vector3(0.0, 7.6, -ARENA_HALF + 1.45), 0.0)
	_build_tier_banner("BannerW", Vector3(-ARENA_HALF + 1.45, 7.6, 0.0), 90.0)
	_build_tier_banner("BannerE", Vector3(ARENA_HALF - 1.45, 7.6, 0.0), -90.0)


func _add_buttress(node_name: String, base_pos: Vector3, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = base_pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)

	var rib := _add_child_box(root, Vector3(1.15, 11.4, 1.45), Vector3(0.0, 5.5, 0.45), _mat_steel_outlined)
	rib.rotation_degrees.x = -12.0
	_add_child_box(root, Vector3(1.4, 0.9, 1.9), Vector3(0.0, 0.45, 0.72), _mat_hazard_amber)
	_add_child_box(root, Vector3(0.24, 4.6, 0.14), Vector3(0.0, 3.8, 1.28), _mat_trim_red)


func _build_perimeter_gantry(node_name: String, pos: Vector3, sz: Vector3, rail_side: String) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	add_child(root)
	_add_child_box(root, sz, Vector3.ZERO, _mat_gunmetal)

	var is_ew := (rail_side == "east" or rail_side == "west")
	var edge := Vector3.ZERO
	if rail_side == "south":
		edge = Vector3(0.0, 0.0, sz.z * 0.46)
	elif rail_side == "north":
		edge = Vector3(0.0, 0.0, -sz.z * 0.46)
	elif rail_side == "east":
		edge = Vector3(sz.x * 0.46, 0.0, 0.0)
	elif rail_side == "west":
		edge = Vector3(-sz.x * 0.46, 0.0, 0.0)

	var rlen := sz.z if is_ew else sz.x
	var rsz := Vector3(0.10, 0.10, rlen) if is_ew else Vector3(rlen, 0.10, 0.10)
	_add_child_box(root, rsz, edge + Vector3(0.0, 1.05, 0.0), _mat_steel_outlined)
	_add_child_box(root, rsz, edge + Vector3(0.0, 0.54, 0.0), _mat_steel)
	_add_child_box(root, Vector3(0.08, 0.12, rlen) if is_ew else Vector3(rlen, 0.12, 0.08), edge + Vector3(0.0, -0.04, 0.0), _mat_trim_cyan)


func _build_overhead_truss(node_name: String, center: Vector3, span_x: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = center
	add_child(root)
	_add_child_box(root, Vector3(span_x, 0.18, 0.95), Vector3(0.0, -0.35, 0.0), _mat_steel_outlined)
	_add_child_box(root, Vector3(span_x, 0.65, 0.24), Vector3(0.0, 0.0, 0.0), _mat_steel)
	_add_child_box(root, Vector3(span_x, 0.18, 0.95), Vector3(0.0, 0.36, 0.0), _mat_steel_outlined)


func _build_floodlight_tower(pos: Vector3, look_target: Vector3) -> void:
	var tower := Node3D.new()
	tower.name = "FloodlightTower"
	tower.position = pos
	add_child(tower)

	_add_child_box(tower, Vector3(1.5, 19.5, 1.5), Vector3(0.0, 9.75, 0.0), _mat_steel_outlined)
	_add_child_box(tower, Vector3(2.2, 0.85, 2.2), Vector3(0.0, 0.425, 0.0), _mat_hazard_red)

	var head := Node3D.new()
	head.position = Vector3(0.0, 19.2, 0.0)
	tower.add_child(head)
	head.look_at(look_target + Vector3(0.0, 1.0, 0.0), Vector3.UP)

	_add_child_box(head, Vector3(4.6, 1.65, 0.65), Vector3.ZERO, _mat_steel_outlined)
	var lens_mat := StylizedMaterialLibScript.make_emissive_material(Color(0.88, 0.94, 1.0), 3.4 if _is_high_quality else 1.8)
	_add_child_box(head, Vector3(4.0, 1.05, 0.18), Vector3(0.0, 0.0, -0.35), lens_mat)

	# Subtle additive-style volumetric beam cone on High preset
	if _is_high_quality:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.6
		cm.bottom_radius = 6.2
		cm.height = 22.0
		cm.radial_segments = 16
		cm.cap_top = false
		cm.cap_bottom = false
		var bmat := StylizedMaterialLibScript.make_emissive_material(Color(0.55, 0.78, 1.0), 0.75, 0.055)
		cm.material = bmat
		cone.mesh = cm
		cone.rotation_degrees.x = 90.0
		cone.position = Vector3(0.0, 0.0, -11.5)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(cone)


func _build_colosseum_backdrop() -> void:
	var specs := [
		{"pos": Vector3(-52.0, 26.0, -52.0), "sz": Vector3(18.0, 56.0, 18.0), "neon": Color(1.0, 0.22, 0.28)},
		{"pos": Vector3(0.0, 32.0, -58.0), "sz": Vector3(22.0, 68.0, 18.0), "neon": Color(0.18, 0.90, 1.0)},
		{"pos": Vector3(52.0, 26.0, -52.0), "sz": Vector3(18.0, 56.0, 18.0), "neon": Color(1.0, 0.22, 0.28)},
		{"pos": Vector3(-56.0, 22.0, 0.0), "sz": Vector3(16.0, 48.0, 20.0), "neon": Color(0.95, 0.42, 0.16)},
		{"pos": Vector3(56.0, 22.0, 0.0), "sz": Vector3(16.0, 48.0, 20.0), "neon": Color(0.18, 0.90, 1.0)},
	]
	for i in range(specs.size()):
		var s: Dictionary = specs[i]
		var fmat := StylizedMaterialLibScript.make_urban_facade_material(
			s["neon"] as Color, Color(1.0, 0.36, 0.30), 10.0, 2.1, Color(0.04, 0.05, 0.09)
		)
		_add_visual_box("ColosseumTower_%d" % i, s["sz"] as Vector3, s["pos"] as Vector3, fmat)


func _build_tier_banner(node_name: String, pos: Vector3, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)

	var bg_mat := StylizedMaterialLibScript.make_emissive_material(Color(0.14, 0.02, 0.04), 1.4, 0.86)
	_add_child_box(root, Vector3(11.6, 1.85, 0.12), Vector3.ZERO, bg_mat)
	_add_child_box(root, Vector3(11.8, 0.14, 0.18), Vector3(0.0, 0.96, 0.0), _mat_trim_red)
	_add_child_box(root, Vector3(11.8, 0.14, 0.18), Vector3(0.0, -0.96, 0.0), _mat_trim_cyan)

	var lbl := Label3D.new()
	lbl.text = "HARVESTER TIER: STANDING BY"
	lbl.font_size = 38
	lbl.pixel_size = 0.0095
	lbl.outline_size = 7
	lbl.modulate = Color(1.0, 0.36, 0.34)
	lbl.position = Vector3(0.0, 0.0, 0.12)
	root.add_child(lbl)
	_banner_labels.append(lbl)


func _refresh_tier_banners() -> void:
	var text := "HARVESTER TIER: T4 READY"
	var col := Color(0.24, 0.94, 1.0)
	if current_wave > 0:
		var is_boss := (current_wave % 5 == 0)
		var tier := clampi(4 + int(current_wave / 5.0), 4, 8)
		if is_boss:
			text = "WAVE %d  •  HARVESTER BOSS TIER %d" % [current_wave, tier]
			col = Color(1.0, 0.28, 0.28)
		else:
			text = "WAVE %d  •  NEXT BOSS: TIER %d" % [current_wave, tier]
			col = Color(1.0, 0.78, 0.24)
	for lbl in _banner_labels:
		if lbl != null and is_instance_valid(lbl):
			lbl.text = text
			lbl.modulate = col


# ---------------------------------------------------------------------------
# Tactical Cover, Jump Pads & Supply Terminals
# ---------------------------------------------------------------------------

func _build_tactical_props() -> void:
	# 8 layered sci-fi armored barricades (exact original collision footprints)
	var crate_specs := [
		{"pos": Vector3(-8.5, 0.9, -7.5), "sz": Vector3(3.4, 1.8, 1.2)},
		{"pos": Vector3(8.5, 0.9, -7.5), "sz": Vector3(3.4, 1.8, 1.2)},
		{"pos": Vector3(-8.5, 0.9, 7.5), "sz": Vector3(3.4, 1.8, 1.2)},
		{"pos": Vector3(8.5, 0.9, 7.5), "sz": Vector3(3.4, 1.8, 1.2)},
		{"pos": Vector3(0.0, 0.9, -14.0), "sz": Vector3(5.0, 1.8, 1.4)},
		{"pos": Vector3(0.0, 0.9, 10.5), "sz": Vector3(4.2, 1.8, 1.2)},
		{"pos": Vector3(-15.5, 0.9, 0.0), "sz": Vector3(1.5, 1.8, 4.4)},
		{"pos": Vector3(15.5, 0.9, 0.0), "sz": Vector3(1.5, 1.8, 4.4)},
	]
	var has_barrier_glb := not AssetResolver.list_models(AssetResolver.DIR_COVER).is_empty()
	for i in range(crate_specs.size()):
		var spec: Dictionary = crate_specs[i]
		_build_armored_barricade("CoverCrate_%d" % i, spec["pos"] as Vector3, spec["sz"] as Vector3, has_barrier_glb, (i % 2 == 0))

	# 4 Jump Pads with glowing beveled frame rings
	for jp_pos in [
		Vector3(-12.5, 0.0, -12.5),
		Vector3(12.5, 0.0, -12.5),
		Vector3(-12.5, 0.0, 12.5),
		Vector3(12.5, 0.0, 12.5),
	]:
		var ring := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 1.35
		rm.outer_radius = 1.62
		rm.material = _mat_trim_cyan
		ring.mesh = rm
		ring.position = jp_pos + Vector3(0.0, 0.05, 0.0)
		add_child(ring)

		var jp := JumpPadScript.new() as Area3D
		jp.position = jp_pos
		jp.set("launch_velocity_y", 20.0)
		add_child(jp)

	# 3 Interactive Supply Terminals with glowing floor supply pads
	var term_positions := [
		Vector3(-21.0, 0.0, 0.0),
		Vector3(21.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -21.5),
	]
	for i in range(term_positions.size()):
		var tp: Vector3 = term_positions[i]
		var pad := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 2.0
		pm.bottom_radius = 2.25
		pm.height = 0.08
		pm.radial_segments = 8
		pm.material = _mat_gunmetal
		pad.mesh = pm
		pad.position = tp + Vector3(0.0, 0.04, 0.0)
		add_child(pad)

		var sring := MeshInstance3D.new()
		var st := TorusMesh.new()
		st.inner_radius = 1.78
		st.outer_radius = 1.98
		st.material = _mat_trim_green
		sring.mesh = st
		sring.position = tp + Vector3(0.0, 0.09, 0.0)
		add_child(sring)

		var term := GauntletSupplyTerminal.new()
		term.name = "SupplyTerminal_%d" % i
		term.position = tp
		term.setup(self)
		add_child(term)
		_supply_terminals.append(term)


func _build_armored_barricade(node_name: String, pos: Vector3, sz: Vector3, use_glb: bool, cyan_accent: bool) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)

	var is_wide_z := sz.z > sz.x
	var accent_mat := _mat_trim_cyan if cyan_accent else _mat_trim_red

	if use_glb:
		var barrier_vis := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_COVER,
			func() -> Node3D: return Node3D.new(),
			maxf(sz.x, sz.z),
			Color.TRANSPARENT,
			false
		)
		if barrier_vis.get_child_count() > 0:
			StylizedMaterialLibScript.apply_ink_outline_recursive(barrier_vis, 0.015)
			if is_wide_z:
				barrier_vis.rotation_degrees.y = 90.0
			barrier_vis.position.y = -sz.y * 0.5
			body.add_child(barrier_vis)

	# Layered beveled armor frame + hazard cap + glowing marker strips
	_add_child_box(body, Vector3(sz.x * 1.04, 0.34, sz.z * 1.08), Vector3(0.0, -sz.y * 0.5 + 0.17, 0.0), _mat_hazard_amber)
	_add_child_box(body, Vector3(sz.x * 0.94, sz.y * 0.66, sz.z * 0.90), Vector3(0.0, -0.02, 0.0), _mat_gunmetal)
	_add_child_box(body, Vector3(sz.x * 0.98, 0.20, sz.z * 0.98), Vector3(0.0, sz.y * 0.5 - 0.12, 0.0), _mat_steel_outlined)
	_add_child_box(body, Vector3(sz.x * 0.90, 0.08, sz.z * 1.02), Vector3(0.0, sz.y * 0.26, 0.0), accent_mat)

	# Side armor buttress end-caps
	if is_wide_z:
		for ez in [-sz.z * 0.44, sz.z * 0.44]:
			_add_child_box(body, Vector3(sz.x * 1.08, sz.y * 0.88, 0.28), Vector3(0.0, -0.04, ez), _mat_steel_outlined)
	else:
		for ex in [-sz.x * 0.44, sz.x * 0.44]:
			_add_child_box(body, Vector3(0.28, sz.y * 0.88, sz.z * 1.08), Vector3(ex, -0.04, 0.0), _mat_steel_outlined)

	add_child(body)


# ---------------------------------------------------------------------------
# Dramatic Stadium Lighting, Pulsing Beacons & Rising Plasma Embers
# ---------------------------------------------------------------------------

func _build_lighting() -> void:
	# Overhead stadium SpotLight3D beams converging on the central Harvester pad
	var spot_specs := [
		{"pos": Vector3(-24.0, 18.2, -24.0), "color": Color(0.68, 0.86, 1.0), "energy": 9.5, "shadow": true},
		{"pos": Vector3(24.0, 18.2, -24.0), "color": Color(1.0, 0.52, 0.46), "energy": 9.5, "shadow": true},
		{"pos": Vector3(-24.0, 18.2, 24.0), "color": Color(1.0, 0.58, 0.44), "energy": 7.5, "shadow": false},
		{"pos": Vector3(24.0, 18.2, 24.0), "color": Color(0.64, 0.88, 1.0), "energy": 7.5, "shadow": false},
	]
	var max_spots := spot_specs.size() if _is_high_quality else 2
	for i in range(max_spots):
		var s: Dictionary = spot_specs[i]
		var sp := SpotLight3D.new()
		sp.name = "StadiumSpot_%d" % i
		sp.position = s["pos"] as Vector3
		sp.look_at_from_position(sp.position, Vector3(0.0, 0.5, 0.0), Vector3.UP)
		sp.light_color = s["color"] as Color
		sp.light_energy = float(s["energy"]) if _is_high_quality else float(s["energy"]) * 0.72
		sp.spot_range = 48.0
		sp.spot_angle = 36.0
		sp.spot_attenuation = 0.85
		sp.shadow_enabled = _is_high_quality and bool(s["shadow"])
		add_child(sp)

	# Pulsing crimson warning beacons around perimeter retaining walls
	var beacon_positions := [
		Vector3(-18.0, 10.6, -ARENA_HALF + 1.2),
		Vector3(18.0, 10.6, -ARENA_HALF + 1.2),
		Vector3(-18.0, 10.6, ARENA_HALF - 1.2),
		Vector3(18.0, 10.6, ARENA_HALF - 1.2),
	]
	for b_idx in range(beacon_positions.size()):
		var bpos: Vector3 = beacon_positions[b_idx]
		var bmat := StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.16, 0.20), 3.4 if _is_high_quality else 1.8)
		_beacon_mats.append(bmat)

		var dome := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.45
		sm.height = 0.90
		sm.material = bmat
		dome.mesh = sm
		dome.position = bpos
		add_child(dome)

		if _is_high_quality or b_idx < 2:
			var bl := OmniLight3D.new()
			bl.position = bpos + Vector3(0.0, -0.6, 0.0)
			bl.light_color = Color(1.0, 0.20, 0.22)
			bl.light_energy = 2.6 if _is_high_quality else 1.6
			bl.omni_range = 20.0
			bl.shadow_enabled = false
			add_child(bl)
			_beacon_lights.append(bl)

	# Center pad dramatic crimson uplight
	var center_uplight := OmniLight3D.new()
	center_uplight.name = "CenterPadUplight"
	center_uplight.position = Vector3(0.0, 1.4, 0.0)
	center_uplight.light_color = Color(1.0, 0.24, 0.26)
	center_uplight.light_energy = 3.8 if _is_high_quality else 2.2
	center_uplight.omni_range = 18.0
	center_uplight.shadow_enabled = false
	add_child(center_uplight)

	# Rising plasma-ember GPUParticles3D drifting up from arena floor
	var embers := GPUParticles3D.new()
	embers.name = "ArenaPlasmaEmbers"
	embers.amount = 160 if _is_high_quality else 42
	embers.lifetime = 5.5
	embers.preprocess = 2.5
	embers.visibility_aabb = AABB(Vector3(-30, -2, -30), Vector3(60, 26, 60))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(22.0, 0.8, 22.0)
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 22.0
	pmat.initial_velocity_min = 1.1
	pmat.initial_velocity_max = 2.8
	pmat.gravity = Vector3(0.0, 0.45, 0.0)
	pmat.scale_min = 0.6
	pmat.scale_max = 1.4
	embers.process_material = pmat
	var emesh := BoxMesh.new()
	emesh.size = Vector3(0.08, 0.14, 0.08)
	emesh.material = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.34, 0.22), 3.4)
	embers.draw_pass_1 = emesh
	embers.position = Vector3(0.0, 0.4, 0.0)
	add_child(embers)


# ---------------------------------------------------------------------------
# Pre-Run Mutator Selector, Combat HUD & End Screen
# ---------------------------------------------------------------------------

func _build_selector_ui() -> void:
	_selector_layer = CanvasLayer.new()
	_selector_layer.name = "GauntletMutatorSelector"
	_selector_layer.layer = 36
	_selector_layer.visible = false
	add_child(_selector_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.06, 0.82)
	_selector_layer.add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -290.0
	panel.offset_right = 290.0
	panel.offset_top = -250.0
	panel.offset_bottom = 250.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.98)
	sb.border_color = Color(1.0, 0.30, 0.34, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	_selector_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "HARVESTER GAUNTLET // MUTATORS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(1.0, 0.38, 0.34)
	vbox.add_child(title)

	_best_label = Label.new()
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.add_theme_font_size_override("font_size", 14)
	_best_label.modulate = Color(1.0, 0.84, 0.28)
	vbox.add_child(_best_label)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	for def in MUTATOR_DEFS:
		var mid := str(def["id"])
		var cb := CheckBox.new()
		var pct := int(round(float(def["mult_bonus"]) * 100.0))
		cb.text = "%s (+%d%% Score) — %s" % [str(def["label"]), pct, str(def["desc"])]
		cb.button_pressed = bool(mutators.get(mid, false))
		cb.toggled.connect(func(pressed: bool) -> void:
			mutators[mid] = pressed
			_refresh_selector_labels()
		)
		vbox.add_child(cb)
		_checkboxes[mid] = cb

	_mult_label = Label.new()
	_mult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mult_label.add_theme_font_size_override("font_size", 18)
	_mult_label.modulate = Color(0.24, 0.96, 1.0)
	vbox.add_child(_mult_label)

	var start_btn := Button.new()
	start_btn.text = "START GAUNTLET"
	start_btn.custom_minimum_size = Vector2(0, 48)
	start_btn.add_theme_font_size_override("font_size", 18)
	start_btn.modulate = Color(1.0, 0.42, 0.36)
	start_btn.pressed.connect(start_run)
	vbox.add_child(start_btn)

	var back_btn := Button.new()
	back_btn.text = "Return to Garage"
	back_btn.custom_minimum_size = Vector2(0, 38)
	back_btn.pressed.connect(func() -> void:
		cleanup()
		return_to_garage_requested.emit()
	)
	vbox.add_child(back_btn)

	_refresh_selector_labels()


func _refresh_selector_labels() -> void:
	if _mult_label != null:
		_mult_label.text = "Score Multiplier: %.2f×" % get_score_multiplier()
	var best_w := 0
	var best_s := 0
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		best_w = int(sm.get("gauntlet_best_wave"))
		best_s = int(sm.get("gauntlet_high_score"))
	if _best_label != null:
		_best_label.text = "Best Wave: %d   •   High Score: %d" % [best_w, best_s]


func _build_gauntlet_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "GauntletHUD"
	_hud_layer.layer = 14
	_hud_layer.visible = false
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -320.0
	panel.offset_right = -18.0
	panel.offset_top = 86.0
	panel.offset_bottom = 228.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.11, 0.86)
	sb.border_color = Color(1.0, 0.30, 0.34, 0.82)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	_hud_wave_lbl = Label.new()
	_hud_wave_lbl.add_theme_font_size_override("font_size", 16)
	_hud_wave_lbl.modulate = Color(1.0, 0.42, 0.36)
	vbox.add_child(_hud_wave_lbl)

	_hud_enemy_lbl = Label.new()
	_hud_enemy_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_hud_enemy_lbl)

	_hud_score_lbl = Label.new()
	_hud_score_lbl.add_theme_font_size_override("font_size", 14)
	_hud_score_lbl.modulate = Color(0.24, 0.96, 1.0)
	vbox.add_child(_hud_score_lbl)

	_hud_mut_lbl = Label.new()
	_hud_mut_lbl.add_theme_font_size_override("font_size", 11)
	_hud_mut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_mut_lbl.modulate = Color(1.0, 0.84, 0.28)
	vbox.add_child(_hud_mut_lbl)


func _build_end_ui() -> void:
	_end_layer = CanvasLayer.new()
	_end_layer.name = "GauntletEndScreen"
	_end_layer.layer = 38
	_end_layer.visible = false
	add_child(_end_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.02, 0.04, 0.86)
	_end_layer.add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -250.0
	panel.offset_right = 250.0
	panel.offset_top = -185.0
	panel.offset_bottom = 185.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.14, 0.98)
	sb.border_color = Color(1.0, 0.34, 0.28, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	_end_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "GAUNTLET RUN COMPLETE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color(1.0, 0.42, 0.32)
	vbox.add_child(title)

	_end_record_lbl = Label.new()
	_end_record_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_record_lbl.add_theme_font_size_override("font_size", 16)
	_end_record_lbl.modulate = Color(1.0, 0.88, 0.26)
	vbox.add_child(_end_record_lbl)

	_end_summary_lbl = Label.new()
	_end_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_summary_lbl.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_end_summary_lbl)

	var retry_btn := Button.new()
	retry_btn.text = "Retry"
	retry_btn.custom_minimum_size = Vector2(0, 44)
	retry_btn.pressed.connect(open_mutator_selector)
	vbox.add_child(retry_btn)

	var garage_btn := Button.new()
	garage_btn.text = "Return to Garage"
	garage_btn.custom_minimum_size = Vector2(0, 42)
	garage_btn.pressed.connect(func() -> void:
		cleanup()
		return_to_garage_requested.emit()
	)
	vbox.add_child(garage_btn)


func open_mutator_selector() -> void:
	is_run_active = false
	is_ended = false
	_waiting_next_wave = false
	_clear_wave_nodes()
	_reset_mutator_effects()
	_refresh_selector_labels()
	_refresh_tier_banners()
	if _hud_layer != null:
		_hud_layer.visible = false
	if _end_layer != null:
		_end_layer.visible = false
	if _selector_layer != null:
		_selector_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func start_run() -> void:
	is_run_active = true
	is_ended = false
	_waiting_next_wave = false
	current_wave = 0
	score = 0
	_clear_wave_nodes()
	_clear_loot_nodes()
	for term in _supply_terminals:
		if term != null and is_instance_valid(term):
			term.reset_terminal()

	var player := _get_player()
	if player != null:
		if player.has_method("reset_after_fast_travel"):
			player.call("reset_after_fast_travel", spawn_point)
		else:
			player.global_position = spawn_point
			player.velocity = Vector3.ZERO
		if player.get("health_component") != null:
			var hc = player.health_component
			hc.current_health = hc.max_health
			hc.current_shield = hc.max_shield
			if player.has_method("_on_vitals_changed"):
				player.call("_on_vitals_changed", 0.0, 0.0)
	_apply_mutator_effects()

	if _selector_layer != null:
		_selector_layer.visible = false
	if _end_layer != null:
		_end_layer.visible = false
	if _hud_layer != null:
		_hud_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_spawn_next_wave()


func end_run() -> void:
	if is_ended:
		return
	is_ended = true
	is_run_active = false
	_waiting_next_wave = false
	_reset_mutator_effects()

	var new_record := false
	var best_w := current_wave
	var best_s := score
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("record_gauntlet_result"):
		new_record = bool(sm.call("record_gauntlet_result", current_wave, score))
		best_w = int(sm.get("gauntlet_best_wave"))
		best_s = int(sm.get("gauntlet_high_score"))

	if _hud_layer != null:
		_hud_layer.visible = false
	if _end_layer != null:
		_end_layer.visible = true
	if _end_record_lbl != null:
		_end_record_lbl.text = "★ NEW RECORD! ★" if new_record else "RUN COMPLETE"
	if _end_summary_lbl != null:
		_end_summary_lbl.text = "Wave Reached: %d  (Best: %d)\nFinal Score: %d  (High Score: %d)\nMultiplier: %.2f×" % [
			current_wave, best_w, score, best_s, get_score_multiplier(),
		]
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	run_ended.emit(current_wave, score, new_record)


# ---------------------------------------------------------------------------
# Wave Loop, Ambient Arena Animation & Spawning
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_anim_time += delta
	for i in range(_barrier_rings.size()):
		var ring := _barrier_rings[i]
		if ring != null and is_instance_valid(ring):
			ring.rotate_y(delta * (0.14 if i == 0 else -0.18))
			ring.position.y = (12.2 if i == 0 else 15.6) + sin(_anim_time * 1.4 + float(i) * 1.6) * 0.22
	if _center_pad_ring != null and is_instance_valid(_center_pad_ring):
		_center_pad_ring.position.y = 0.24 + sin(_anim_time * 2.6) * 0.04
	var pulse := 0.55 + 0.45 * sin(_anim_time * 3.8)
	for bm in _beacon_mats:
		if bm != null:
			bm.emission_energy_multiplier = (1.6 + pulse * 2.6) if _is_high_quality else (1.0 + pulse * 1.2)
	for bl in _beacon_lights:
		if bl != null and is_instance_valid(bl):
			bl.light_energy = (1.4 + pulse * 2.2) if _is_high_quality else (0.9 + pulse * 1.0)

	if not is_run_active or is_ended:
		return

	# Check player defeat cleanly without fighting main.gd
	var player := _get_player()
	if player != null and player.get("health_component") != null:
		if float(player.health_component.current_health) <= 0.0:
			end_run()
			return

	# Prune defeated enemies
	var remaining: Array[Node3D] = []
	for e in _enemies_alive:
		if e != null and is_instance_valid(e) and not bool(e.get("_dead")):
			remaining.append(e)
	_enemies_alive = remaining

	if _waiting_next_wave:
		_intermission_timer -= delta
		if _intermission_timer <= 0.0:
			_waiting_next_wave = false
			_spawn_next_wave()
	elif _enemies_alive.is_empty():
		_on_wave_cleared()

	_refresh_hud()


func _spawn_next_wave() -> void:
	current_wave += 1
	var is_boss_wave := (current_wave % 5 == 0)
	if is_boss_wave:
		_spawn_boss_rush_wave()
	else:
		_spawn_squad_wave()

	_apply_mutator_effects()
	_refresh_hud()
	_refresh_tier_banners()

	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		if is_boss_wave:
			hud.call("show_toast", "WAVE %d — HARVESTER BOSS RUSH!" % current_wave, 4.0)
		else:
			hud.call("show_toast", "WAVE %d — MEGACORP SQUAD INCOMING!" % current_wave, 3.0)


func _spawn_squad_wave() -> void:
	var count := mini(14, 3 + current_wave * 2)
	var hp_mult := 1.0 + float(current_wave - 1) * 0.16
	for i in range(count):
		var corp: Dictionary = CORP_PALETTES[(current_wave + i) % CORP_PALETTES.size()]
		var enemy := EnemyBaseScript.new()
		var is_enforcer := (i % 3 == 0)
		enemy.enemy_id = "corp_enforcer" if is_enforcer else "corp_drone"
		enemy.megacorp_tactic = str(corp["id"])
		enemy.body_color = corp["color"] as Color
		enemy.max_bio = (110.0 if is_enforcer else 72.0) * hp_mult
		enemy.max_shield = (45.0 if is_enforcer else 25.0) * hp_mult
		enemy.max_armor = (35.0 if is_enforcer else 0.0) * hp_mult
		enemy.attack_damage = (11.0 if is_enforcer else 8.0) * (1.0 + float(current_wave - 1) * 0.06)
		enemy.move_speed = 4.6 if is_enforcer else 5.8
		enemy.loot_drop_chance = 0.25
		enemy.position = _random_spawn_pos(i, count)
		_wave_container.add_child(enemy)
		if bool(mutators["big_head"]):
			WackyGadgetsScript.apply_head_scale_mutator(enemy, 3.0, false)
		_enemies_alive.append(enemy)

	# Occasional Mimic-Bot or Pop-Up Ad chaos on squad waves
	if current_wave >= 2 and randf() < 0.45:
		var chaos := get_tree().get_first_node_in_group("chaos_events")
		if chaos != null:
			if randf() < 0.5 and chaos.has_method("spawn_mimic_bot"):
				var mimic := chaos.call("spawn_mimic_bot", _random_spawn_pos(0, 1), _wave_container) as Node3D
				if mimic != null:
					_enemies_alive.append(mimic)
			elif chaos.has_method("spawn_popup_ad_now"):
				chaos.call("spawn_popup_ad_now")


func _spawn_boss_rush_wave() -> void:
	var boss_count := 1 + int((current_wave - 5) / 10.0)
	var base_tier := clampi(4 + int(current_wave / 5.0), 4, 8)
	var hp_mult := 1.0 + maxf(0.0, float(current_wave - 5)) * 0.10
	for i in range(boss_count):
		var harv := EvilAIHarvesterScript.new()
		harv.force_boss = true
		var state_code := STATE_CODES[(current_wave + i) % STATE_CODES.size()]
		harv.configure(state_code, clampi(base_tier + i, 4, 8), null)
		harv.max_bio *= hp_mult
		harv.max_shield *= hp_mult
		harv.max_armor *= hp_mult
		harv.position = _random_spawn_pos(i, boss_count)
		_wave_container.add_child(harv)
		if bool(mutators["big_head"]):
			WackyGadgetsScript.apply_head_scale_mutator(harv, 3.0, false)
		_enemies_alive.append(harv)

	# Add escort drones alongside boss on higher waves
	var escorts := mini(4, int(current_wave / 5.0) + 1)
	for j in range(escorts):
		var drone := EnemyBaseScript.new()
		drone.enemy_id = "corp_drone"
		drone.megacorp_tactic = "omnisynergy"
		drone.body_color = Color(1.0, 0.56, 0.16)
		drone.position = _random_spawn_pos(j, escorts) + Vector3(2.5, 0.0, 0.0)
		_wave_container.add_child(drone)
		if bool(mutators["big_head"]):
			WackyGadgetsScript.apply_head_scale_mutator(drone, 3.0, false)
		_enemies_alive.append(drone)


func _on_wave_cleared() -> void:
	var is_boss_wave := (current_wave % 5 == 0)
	var base_pts := 500 if is_boss_wave else (150 + current_wave * 45)
	score += int(round(float(base_pts) * get_score_multiplier()))

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("record_gauntlet_result"):
		sm.call("record_gauntlet_result", current_wave, score)

	if is_boss_wave:
		_spawn_legendary_reward_chest()

	_waiting_next_wave = true
	_intermission_timer = INTERMISSION_SEC
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		var msg := "WAVE %d CLEARED! +%d pts" % [current_wave, int(round(float(base_pts) * get_score_multiplier()))]
		if is_boss_wave:
			msg += "  •  LEGENDARY CHEST SPAWNED!"
		hud.call("show_toast", msg, 3.2)


func _spawn_legendary_reward_chest() -> void:
	var chest := LootCrateScript.new()
	chest.name = "GauntletLegendaryChest_W%d" % current_wave
	chest.position = Vector3(0.0, 0.22, -3.5)
	_loot_container.add_child(chest)

	if LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			w.rarity = ProceduralWeaponData.Rarity.LEGENDARY
			pickup.weapon = w
			pickup.position = Vector3(0.0, 0.48, 0.0)
			_loot_container.add_child(pickup)


func trigger_supply_terminal(term: GauntletSupplyTerminal) -> String:
	var pos := term.global_position
	if bool(mutators["all_mimics"]):
		var chaos := get_tree().get_first_node_in_group("chaos_events")
		if chaos != null and chaos.has_method("spawn_mimic_bot"):
			var mimic := chaos.call("spawn_mimic_bot", pos, _wave_container) as Node3D
			if mimic != null:
				if bool(mutators["big_head"]):
					WackyGadgetsScript.apply_head_scale_mutator(mimic, 3.0, false)
				_enemies_alive.append(mimic)
		return "ALL MIMICS! Supply terminal was a hostile Mimic-Bot!"

	var player := _get_player()
	if player != null:
		if player.get("health_component") != null:
			var hc = player.health_component
			hc.current_health = minf(hc.max_health, hc.current_health + hc.max_health * 0.55)
			hc.current_shield = hc.max_shield
			if player.has_method("_on_vitals_changed"):
				player.call("_on_vitals_changed", 0.0, 0.0)
		if player.has_method("add_ammo_to_active_weapon"):
			player.call("add_ammo_to_active_weapon", 30)
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_recharge_chime"):
		am.call("play_recharge_chime")
	return "Supply Terminal: +HP, +Shield & +Ammo!"


func _random_spawn_pos(idx: int, total: int) -> Vector3:
	var ang := (float(idx) / maxf(1.0, float(total))) * TAU + randf_range(-0.25, 0.25)
	var radius := randf_range(13.0, 21.0)
	return Vector3(cos(ang) * radius, 0.5, sin(ang) * radius)


func _clear_wave_nodes() -> void:
	_enemies_alive.clear()
	if _wave_container != null and is_instance_valid(_wave_container):
		for ch in _wave_container.get_children():
			ch.queue_free()


func _clear_loot_nodes() -> void:
	if _loot_container != null and is_instance_valid(_loot_container):
		for ch in _loot_container.get_children():
			ch.queue_free()


func _refresh_hud() -> void:
	if _hud_wave_lbl != null:
		var is_boss := (current_wave > 0 and current_wave % 5 == 0)
		_hud_wave_lbl.text = "WAVE %d%s" % [current_wave, "  [BOSS RUSH]" if is_boss else ""]
	if _hud_enemy_lbl != null:
		if _waiting_next_wave:
			_hud_enemy_lbl.text = "Next wave in %.1fs..." % maxf(0.0, _intermission_timer)
		else:
			_hud_enemy_lbl.text = "Hostiles Remaining: %d" % _enemies_alive.size()
	if _hud_score_lbl != null:
		_hud_score_lbl.text = "Score: %d  (%.2f×)" % [score, get_score_multiplier()]
	if _hud_mut_lbl != null:
		var active_names: Array[String] = []
		for def in MUTATOR_DEFS:
			if bool(mutators.get(str(def["id"]), false)):
				active_names.append(str(def["label"]))
		_hud_mut_lbl.text = "Mutators: %s" % (", ".join(active_names) if not active_names.is_empty() else "None")


# ---------------------------------------------------------------------------
# Helpers & Inner Supply Terminal Class (unique name, no shadowing)
# ---------------------------------------------------------------------------

func _add_solid_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	add_child(body)
	return body


func _add_visual_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	add_child(mi)
	return mi


func _add_child_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)
	return mi


class GauntletSupplyTerminal extends StaticBody3D:
	var _arena: HarvesterGauntlet = null
	var _cooldown: float = 0.0
	var _label: Label3D = null
	var _screen_mat: StandardMaterial3D = null

	func setup(arena_ref: HarvesterGauntlet) -> void:
		_arena = arena_ref

	func _ready() -> void:
		add_to_group("interactables")
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.15, 1.85, 0.85)
		col.shape = bs
		col.position = Vector3(0.0, 0.925, 0.0)
		add_child(col)

		var hull_mat := StylizedMaterialLibScript.make_gunmetal_material(
			Color(0.12, 0.16, 0.21), Vector3(1.0, 1.0, 1.0), 0.76, 0.34, false, true, 0.015
		)
		var hazard_mat := StylizedMaterialLibScript.make_hazard_material(
			Color(0.96, 0.68, 0.12), Color(0.08, 0.09, 0.12), Vector3(2.0, 1.0, 1.0), true, 0.012
		)
		_screen_mat = StylizedMaterialLibScript.make_emissive_material(Color(0.24, 1.0, 0.56), 2.2)

		var base := MeshInstance3D.new()
		var base_m := BoxMesh.new()
		base_m.size = Vector3(1.20, 0.18, 0.88)
		base_m.material = hazard_mat
		base.mesh = base_m
		base.position = Vector3(0.0, 0.09, 0.0)
		add_child(base)

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 1.65, 0.72)
		bm.material = hull_mat
		body.mesh = bm
		body.position = Vector3(0.0, 0.95, 0.0)
		add_child(body)

		for sx in [-0.54, 0.54]:
			var fin := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.08, 1.15, 0.42)
			fm.material = _screen_mat
			fin.mesh = fm
			fin.position = Vector3(sx, 0.95, 0.0)
			add_child(fin)

		var screen := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.76, 0.62, 0.08)
		sm.material = _screen_mat
		screen.mesh = sm
		screen.position = Vector3(0.0, 1.25, 0.36)
		add_child(screen)

		_label = Label3D.new()
		_label.text = "SUPPLY TERMINAL\n[E] Resupply"
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 22
		_label.pixel_size = 0.0068
		_label.outline_size = 5
		_label.modulate = Color(0.24, 1.0, 0.56)
		_label.position = Vector3(0.0, 2.30, 0.0)
		add_child(_label)

	func reset_terminal() -> void:
		_cooldown = 0.0
		_refresh_visual()

	func _process(delta: float) -> void:
		if _cooldown > 0.0:
			_cooldown = maxf(0.0, _cooldown - delta)
			if _cooldown <= 0.0:
				_refresh_visual()

	func get_interaction_prompt() -> String:
		if _cooldown > 0.0:
			return "Supply recharging (%.0fs)" % ceil(_cooldown)
		return "[E] Open Supply Terminal"

	func set_highlighted(_enabled: bool) -> void:
		pass

	func interact(_actor: Node = null) -> String:
		if _cooldown > 0.0:
			return "Supply terminal recharging..."
		_cooldown = 20.0
		_refresh_visual()
		if _arena != null and is_instance_valid(_arena):
			return _arena.trigger_supply_terminal(self)
		return "Supply terminal online."

	func _refresh_visual() -> void:
		var ready := (_cooldown <= 0.0)
		if _screen_mat != null:
			var col := Color(0.24, 1.0, 0.56) if ready else Color(0.45, 0.48, 0.52)
			_screen_mat.albedo_color = col
			_screen_mat.emission = col
		if _label != null:
			_label.text = "SUPPLY TERMINAL\n[E] Resupply" if ready else "RECHARGING..."
			_label.modulate = Color(0.24, 1.0, 0.56) if ready else Color(0.7, 0.72, 0.76)
