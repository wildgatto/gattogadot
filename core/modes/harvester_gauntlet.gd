class_name HarvesterGauntlet
extends Node3D

## Endless "Harvester Gauntlet" Arena & Boss Rush mode.
## Compact enclosed sci-fi arena with cover crates, jump pads, supply terminals,
## selectable chaos mutators, megacorp squad waves (Waves 1-4), and Harvester Boss Rush
## rounds every 5th wave with a guaranteed Legendary loot chest on clear.

signal return_to_garage_requested()
signal run_ended(wave: int, score: int, new_record: bool)

const JumpPadScript = preload("res://core/world/jump_pad.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const EvilAIHarvesterScript = preload("res://core/enemies/evil_ai_harvester.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const WackyGadgetsScript = preload("res://core/combat/wacky_gadgets.gd")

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

	_build_arena_shell()
	_build_tactical_props()
	_build_lighting()
	_build_selector_ui()
	_build_gauntlet_hud()
	_build_end_ui()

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
# Arena Construction
# ---------------------------------------------------------------------------

func _build_arena_shell() -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.11, 0.13, 0.17)
	floor_mat.roughness = 0.62
	floor_mat.metallic = 0.34

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.08, 0.10, 0.14)
	wall_mat.roughness = 0.58
	wall_mat.metallic = 0.52

	var trim_red := StandardMaterial3D.new()
	trim_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trim_red.albedo_color = Color(1.0, 0.24, 0.28)
	trim_red.emission_enabled = true
	trim_red.emission = Color(1.0, 0.20, 0.24)
	trim_red.emission_energy_multiplier = 2.0 if _is_high_quality else 1.0

	var trim_cyan := StandardMaterial3D.new()
	trim_cyan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trim_cyan.albedo_color = Color(0.18, 0.90, 1.0)
	trim_cyan.emission_enabled = true
	trim_cyan.emission = Color(0.18, 0.90, 1.0)
	trim_cyan.emission_energy_multiplier = 1.9 if _is_high_quality else 1.0

	# Enclosed floor
	_add_solid_box("ArenaFloor", Vector3(ARENA_HALF * 2.0, 1.0, ARENA_HALF * 2.0), Vector3(0.0, -0.5, 0.0), floor_mat)

	# 4 solid perimeter containment walls
	var wh := 11.0
	_add_solid_box("WallN", Vector3(ARENA_HALF * 2.0, wh, 1.6), Vector3(0.0, wh * 0.5, -ARENA_HALF), wall_mat)
	_add_solid_box("WallS", Vector3(ARENA_HALF * 2.0, wh, 1.6), Vector3(0.0, wh * 0.5, ARENA_HALF), wall_mat)
	_add_solid_box("WallW", Vector3(1.6, wh, ARENA_HALF * 2.0), Vector3(-ARENA_HALF, wh * 0.5, 0.0), wall_mat)
	_add_solid_box("WallE", Vector3(1.6, wh, ARENA_HALF * 2.0), Vector3(ARENA_HALF, wh * 0.5, 0.0), wall_mat)

	# Glowing containment trim strips
	_add_visual_box("TrimN", Vector3(ARENA_HALF * 1.9, 0.22, 0.2), Vector3(0.0, 5.2, -ARENA_HALF + 0.9), trim_red)
	_add_visual_box("TrimS", Vector3(ARENA_HALF * 1.9, 0.22, 0.2), Vector3(0.0, 5.2, ARENA_HALF - 0.9), trim_cyan)
	_add_visual_box("TrimW", Vector3(0.2, 0.22, ARENA_HALF * 1.9), Vector3(-ARENA_HALF + 0.9, 5.2, 0.0), trim_red)
	_add_visual_box("TrimE", Vector3(0.2, 0.22, ARENA_HALF * 1.9), Vector3(ARENA_HALF - 0.9, 5.2, 0.0), trim_cyan)

	# Center ring combat landmark
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 6.2
	tm.outer_radius = 6.6
	tm.material = trim_red
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.04, 0.0)
	add_child(ring)

	# Overhead structural truss beams framing the open-top combat pit
	for z_pos in [-16.0, 0.0, 16.0]:
		_add_visual_box("Truss_%d" % int(z_pos), Vector3(ARENA_HALF * 2.0, 0.8, 0.8), Vector3(0.0, 11.4, z_pos), wall_mat)

	# 4 elevated corner catwalk platforms
	for corner in [
		Vector3(-20.5, 3.2, -20.5),
		Vector3(20.5, 3.2, -20.5),
		Vector3(-20.5, 3.2, 20.5),
		Vector3(20.5, 3.2, 20.5),
	]:
		_add_solid_box("CornerPlatform", Vector3(8.5, 0.6, 8.5), corner, wall_mat)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "HARVESTER GAUNTLET"
	sign_lbl.font_size = 64
	sign_lbl.pixel_size = 0.013
	sign_lbl.outline_size = 10
	sign_lbl.modulate = Color(1.0, 0.28, 0.30)
	sign_lbl.position = Vector3(0.0, 8.2, -ARENA_HALF + 1.2)
	add_child(sign_lbl)


func _build_tactical_props() -> void:
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.24, 0.27, 0.32)
	crate_mat.metallic = 0.45
	crate_mat.roughness = 0.48

	# 8 armored cover crates for fast flanking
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
	for i in range(crate_specs.size()):
		var spec: Dictionary = crate_specs[i]
		_add_solid_box("CoverCrate_%d" % i, spec["sz"] as Vector3, spec["pos"] as Vector3, crate_mat)

	# 4 Jump Pads for vertical air combat
	for jp_pos in [
		Vector3(-12.5, 0.0, -12.5),
		Vector3(12.5, 0.0, -12.5),
		Vector3(-12.5, 0.0, 12.5),
		Vector3(12.5, 0.0, 12.5),
	]:
		var jp := JumpPadScript.new() as Area3D
		jp.position = jp_pos
		jp.set("launch_velocity_y", 20.0)
		add_child(jp)

	# 3 Interactive Supply Terminals (turn into Mimic-Bots when All Mimics mutator is active)
	var term_positions := [
		Vector3(-21.0, 0.0, 0.0),
		Vector3(21.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -21.5),
	]
	for i in range(term_positions.size()):
		var term := GauntletSupplyTerminal.new()
		term.name = "SupplyTerminal_%d" % i
		term.position = term_positions[i]
		term.setup(self)
		add_child(term)
		_supply_terminals.append(term)


func _build_lighting() -> void:
	var light_specs := [
		{"pos": Vector3(0.0, 9.5, 0.0), "color": Color(1.0, 0.36, 0.28), "energy": 3.4, "range": 34.0},
		{"pos": Vector3(-18.0, 7.5, -16.0), "color": Color(0.24, 0.88, 1.0), "energy": 2.6, "range": 26.0},
		{"pos": Vector3(18.0, 7.5, -16.0), "color": Color(0.24, 0.88, 1.0), "energy": 2.6, "range": 26.0},
		{"pos": Vector3(0.0, 7.5, 18.0), "color": Color(1.0, 0.72, 0.26), "energy": 2.4, "range": 26.0},
	]
	var count := light_specs.size() if _is_high_quality else 2
	for i in range(count):
		var s: Dictionary = light_specs[i]
		var l := OmniLight3D.new()
		l.position = s["pos"] as Vector3
		l.light_color = s["color"] as Color
		l.light_energy = float(s["energy"]) if _is_high_quality else float(s["energy"]) * 0.75
		l.omni_range = float(s["range"])
		l.shadow_enabled = false
		add_child(l)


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
# Wave Loop & Spawning
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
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
	chest.position = Vector3(0.0, 0.0, -3.5)
	_loot_container.add_child(chest)

	if LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			w.rarity = ProceduralWeaponData.Rarity.LEGENDARY
			pickup.weapon = w
			pickup.position = Vector3(0.0, 0.35, 0.0)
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

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.12, 0.16, 0.20)
		hull_mat.metallic = 0.72
		hull_mat.roughness = 0.34

		_screen_mat = StandardMaterial3D.new()
		_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_screen_mat.albedo_color = Color(0.24, 1.0, 0.56)
		_screen_mat.emission_enabled = true
		_screen_mat.emission = Color(0.24, 1.0, 0.56)
		_screen_mat.emission_energy_multiplier = 2.0

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 1.75, 0.72)
		bm.material = hull_mat
		body.mesh = bm
		body.position = Vector3(0.0, 0.875, 0.0)
		add_child(body)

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
		_label.position = Vector3(0.0, 2.25, 0.0)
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
