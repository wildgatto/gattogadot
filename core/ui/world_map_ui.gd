extends CanvasLayer
class_name WorldMapUI

## Full-screen responsive sci-fi United States Tactical War-Room Map.
## Displays all 50 US states (48 continental + Alaska & Hawaii silhouette insets),
## subtle interstate corridors, faction tinting, crisp 2-letter state codes with
## dense NE callout offsets, hover tooltips clamped to map bounds, and 1-click deploy.

signal fast_travel_requested(hub_id: String)
signal map_toggled(is_open: bool)
signal federal_core_selected()
signal chaos_tier_selected(tier: int)

const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const STATE_GEOGRAPHY_PATH: String = "res://packs/base_campaign/data/state_geography.json"
const RECOMMENDED_STARTER_HUB: String = "nyc_spire"
const REGION_FILTERS: Array[String] = ["ALL", "NE", "SE", "MW", "SW", "W"]

# Tactical War-Room Palette
const COL_OCEAN := Color("#0B1320")
const COL_GRID := Color(0.086, 0.149, 0.239, 0.25) # #16263D @ 25%
const COL_LAND := Color("#18283D")
const COL_BORDER := Color("#3B5E82")
const COL_HIGHWAY := Color(0.24, 0.90, 1.0, 0.25)
const COL_OMNI := Color(0.20, 0.85, 1.0, 0.25)
const COL_VEKTOR := Color(1.0, 0.68, 0.18, 0.25)
const COL_NULLFORGE := Color(0.95, 0.24, 0.30, 0.25)
const COL_LIBERATED := Color(0.18, 0.90, 0.45, 0.28)
const COL_TEXT_OUTLINE := Color("#080D16")
const COL_SELECTED := Color(0.24, 0.95, 1.0, 1.0)
const COL_SELECTED_GOLD := Color(1.0, 0.84, 0.28, 0.95)

# Stylized normalized continental US silhouette (u, v in [0, 1])
const CONUS_POLY: Array[Vector2] = [
	Vector2(0.06, 0.13), Vector2(0.14, 0.11), Vector2(0.26, 0.12), Vector2(0.38, 0.12),
	Vector2(0.50, 0.12), Vector2(0.56, 0.16), Vector2(0.62, 0.20), Vector2(0.66, 0.21),
	Vector2(0.71, 0.20), Vector2(0.75, 0.24), Vector2(0.80, 0.22), Vector2(0.86, 0.17),
	Vector2(0.91, 0.14), Vector2(0.94, 0.19), Vector2(0.91, 0.25), Vector2(0.92, 0.29),
	Vector2(0.88, 0.34), Vector2(0.85, 0.38), Vector2(0.82, 0.44), Vector2(0.80, 0.52),
	Vector2(0.75, 0.60), Vector2(0.73, 0.67), Vector2(0.77, 0.78), Vector2(0.78, 0.86),
	Vector2(0.74, 0.87), Vector2(0.70, 0.77), Vector2(0.65, 0.74), Vector2(0.58, 0.76),
	Vector2(0.52, 0.79), Vector2(0.47, 0.84), Vector2(0.42, 0.88), Vector2(0.38, 0.80),
	Vector2(0.32, 0.77), Vector2(0.27, 0.73), Vector2(0.18, 0.71), Vector2(0.12, 0.64),
	Vector2(0.08, 0.52), Vector2(0.05, 0.37), Vector2(0.04, 0.23),
]

# Stylized Alaska silhouette (normalized within inset box)
const ALASKA_POLY: Array[Vector2] = [
	Vector2(0.28, 0.18), Vector2(0.48, 0.15), Vector2(0.68, 0.20), Vector2(0.72, 0.38),
	Vector2(0.74, 0.62), Vector2(0.84, 0.78), Vector2(0.78, 0.84), Vector2(0.66, 0.70),
	Vector2(0.58, 0.62), Vector2(0.46, 0.66), Vector2(0.30, 0.76), Vector2(0.16, 0.80),
	Vector2(0.22, 0.62), Vector2(0.18, 0.44), Vector2(0.22, 0.28),
]

# Stylized Hawaii island chain (multiple small polygons normalized in inset box)
const HAWAII_ISLANDS: Array = [
	[Vector2(0.18, 0.30), Vector2(0.26, 0.28), Vector2(0.28, 0.35), Vector2(0.20, 0.37)],
	[Vector2(0.32, 0.39), Vector2(0.42, 0.37), Vector2(0.44, 0.44), Vector2(0.34, 0.46)],
	[Vector2(0.48, 0.48), Vector2(0.57, 0.46), Vector2(0.59, 0.52), Vector2(0.50, 0.54)],
	[Vector2(0.62, 0.56), Vector2(0.72, 0.54), Vector2(0.74, 0.61), Vector2(0.64, 0.63)],
	[Vector2(0.74, 0.68), Vector2(0.86, 0.65), Vector2(0.88, 0.78), Vector2(0.76, 0.82)],
]

# Callout label offsets (px) for dense Northeast states
const NE_LABEL_OFFSETS: Dictionary = {
	"MA": Vector2(22.0, -8.0),
	"RI": Vector2(24.0, 5.0),
	"CT": Vector2(18.0, 14.0),
	"NJ": Vector2(20.0, 6.0),
	"DE": Vector2(20.0, 14.0),
	"MD": Vector2(-18.0, 16.0),
}

var is_open: bool = false
var starting_state_mode: bool = false
var handle_hotkey_internally: bool = true
var selected_hub_id: String = "nyc_spire"
var hovered_hub_id: String = ""
var player_us_pos: Vector2 = Vector2.ZERO
var player_yaw_rad: float = 0.0
var active_hub_id: String = "nyc_spire"
var active_region_filter: String = "ALL"

var _panel: PanelContainer = null
var _header_label: Label = null
var _liberated_label: Label = null
var _map_canvas: Control = null
var _tooltip_panel: PanelContainer = null
var _tooltip_label: Label = null
var _hub_buttons: Dictionary = {} # hub_id -> bool/Control tracking
var _sidebar_list: VBoxContainer = null
var _detail_title: Label = null
var _detail_meta: Label = null
var _travel_btn: Button = null
var _quick_start_btn: Button = null
var _federal_core_btn: Button = null
var _chaos_box: HBoxContainer = null
var _endgame_manager: Node = null
var _sector_generator: Node = null
var _player_node: Node3D = null
var _governors_by_hub: Dictionary = {}
var _landmarks_by_hub: Dictionary = {}
var _pulse_time: float = 0.0


func _ready() -> void:
	layer = 20
	visible = is_open
	player_us_pos = USWorldMap.get_hub_world_pos("nyc_spire")
	_load_governor_names()
	_load_state_landmarks()
	_build_ui()
	_refresh_hub_badges()
	_rebuild_sidebar_list()
	select_hub("nyc_spire")


func _process(delta: float) -> void:
	if not is_open:
		return
	_pulse_time += delta
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func _load_governor_names() -> void:
	_governors_by_hub.clear()
	if not FileAccess.file_exists(GOVERNORS_PATH):
		return
	var f := FileAccess.open(GOVERNORS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var list: Variant = (parsed as Dictionary).get("governors", [])
		if list is Array:
			for g in (list as Array):
				if g is Dictionary:
					_governors_by_hub[str((g as Dictionary).get("hub_id", ""))] = g


func _load_state_landmarks() -> void:
	_landmarks_by_hub.clear()
	if not FileAccess.file_exists(STATE_GEOGRAPHY_PATH):
		return
	var f := FileAccess.open(STATE_GEOGRAPHY_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var states_v: Variant = (parsed as Dictionary).get("states", {})
		var entries: Array = []
		if states_v is Dictionary:
			entries = (states_v as Dictionary).values()
		elif states_v is Array:
			entries = states_v as Array
		for s in entries:
			if s is Dictionary:
				var sd: Dictionary = s
				var hid := str(sd.get("hub_id", ""))
				if hid.is_empty():
					continue
				var names: Array[String] = []
				var lm_list: Variant = sd.get("landmarks", [])
				if lm_list is Array:
					for lm in (lm_list as Array):
						if lm is Dictionary:
							var n := str((lm as Dictionary).get("landmark_name", ""))
							if not n.is_empty():
								names.append(n)
				_landmarks_by_hub[hid] = names


func set_starting_state_mode(enabled: bool) -> void:
	starting_state_mode = enabled
	if _header_label != null:
		_header_label.text = (
			"CHOOSE STARTING STATE"
			if starting_state_mode
			else "50-STATE LIBERATION MAP"
		)
	if _quick_start_btn != null:
		_quick_start_btn.visible = starting_state_mode
	_refresh_detail_card()


func bind_world(sector_gen: Node, player: Node3D) -> void:
	_sector_generator = sector_gen
	_player_node = player


func bind_endgame(endgame_mgr: Node) -> void:
	_endgame_manager = endgame_mgr
	_refresh_endgame_controls()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		set_open(false)
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if not handle_hotkey_internally:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_N:
			toggle_map()
			if get_viewport():
				get_viewport().set_input_as_handled()


func toggle_map() -> void:
	set_open(not is_open)


func set_open(open_state: bool) -> void:
	is_open = open_state
	visible = is_open
	if is_open:
		_refresh_hub_badges()
		_rebuild_sidebar_list()
		_refresh_detail_card()
		if _map_canvas:
			_map_canvas.queue_redraw()
		GamepadInputManagerScript.focus_first_visible_control(self)
	else:
		if _tooltip_panel:
			_tooltip_panel.visible = false
	map_toggled.emit(is_open)


func _get_liberated_hubs() -> Array:
	if SaveManager != null and SaveManager.get("completed_mission_hubs") is Array:
		return SaveManager.get("completed_mission_hubs")
	return []


func _refresh_hub_badges() -> void:
	var liberated := _get_liberated_hubs()
	var side_done_list: Array = SaveManager.completed_side_mission_hubs if SaveManager != null else []
	if _liberated_label != null:
		_liberated_label.text = "LIBERATED: %d/50  |  SIDE MISSIONS: %d/50" % [liberated.size(), side_done_list.size()]
	_refresh_endgame_controls()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func _refresh_endgame_controls() -> void:
	if _panel == null:
		return
	var unlocked := false
	var defeated := false
	var current_tier := 0
	if _endgame_manager != null:
		unlocked = _endgame_manager.is_federal_core_unlocked
		defeated = _endgame_manager.is_overmind_defeated
		current_tier = _endgame_manager.chaos_tier
	elif SaveManager != null:
		unlocked = bool(SaveManager.get("federal_core_unlocked"))
		defeated = bool(SaveManager.get("overmind_defeated"))
		current_tier = int(SaveManager.get("chaos_tier"))

	if _federal_core_btn != null:
		_federal_core_btn.visible = unlocked
	if _chaos_box != null:
		_chaos_box.visible = defeated
		_chaos_box.tooltip_text = "Active Chaos Tier: %d" % current_tier


func get_hub_button_count() -> int:
	return USWorldMap.get_all_hubs().size()


func get_highway_edge_count() -> int:
	return USWorldMap.get_highway_edges().size()


func select_hub(hub_id: String) -> void:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return
	selected_hub_id = str(h.get("id", hub_id))
	_refresh_detail_card()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func fast_travel_to(hub_id: String) -> bool:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return false
	var rid := str(h.get("id", hub_id))
	selected_hub_id = rid
	active_hub_id = rid
	player_us_pos = h.get("world_pos", Vector2.ZERO)

	if SaveManager != null and SaveManager.has_method("discover_hub"):
		SaveManager.call("discover_hub", rid)

	if _sector_generator != null and _sector_generator.has_method("teleport_to_us_hub"):
		var spawn_pos: Vector3 = _sector_generator.call("teleport_to_us_hub", rid)
		if _player_node != null and is_instance_valid(_player_node):
			if _player_node.is_inside_tree():
				_player_node.global_position = spawn_pos
			else:
				_player_node.position = spawn_pos

	fast_travel_requested.emit(rid)
	_refresh_detail_card()
	if _map_canvas:
		_map_canvas.queue_redraw()
	return true


func set_region_filter(region_code: String) -> void:
	active_region_filter = region_code
	_rebuild_sidebar_list()


func _rebuild_sidebar_list() -> void:
	if _sidebar_list == null:
		return
	for c in _sidebar_list.get_children():
		_sidebar_list.remove_child(c)
		c.queue_free()
	var liberated := _get_liberated_hubs()
	var side_done_list: Array = SaveManager.completed_side_mission_hubs if SaveManager != null else []
	if _liberated_label != null:
		_liberated_label.text = "LIBERATED: %d/50  |  SIDE MISSIONS: %d/50" % [liberated.size(), side_done_list.size()]
	var hubs := USWorldMap.get_all_hubs()
	hubs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("state_code", "")) < str(b.get("state_code", ""))
	)
	for h in hubs:
		var freg := str(h.get("filter_region", "ALL"))
		if active_region_filter != "ALL" and freg != active_region_filter:
			continue
		var hid := str(h.get("id", ""))
		var code := str(h.get("state_code", ""))
		var is_lib := liberated.has(hid)
		var is_side := side_done_list.has(hid)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var badge := "★" if (is_lib and is_side) else ("✓" if is_lib else "•")
		btn.text = "%s %s — %s" % [badge, code, str(h.get("name", hid))]
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 12)
		if is_lib and is_side:
			btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
		elif is_lib:
			btn.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
		btn.pressed.connect(func() -> void: select_hub(hid))
		_sidebar_list.add_child(btn)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.08, 0.92)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.043, 0.075, 0.125, 0.98)
	style.border_color = Color(0.23, 0.37, 0.51, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(root_vbox)

	# 1) Responsive Header Bar (zero overlap)
	var header_bar := HBoxContainer.new()
	header_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_bar)

	_header_label = Label.new()
	_header_label.text = "50-STATE LIBERATION MAP"
	_header_label.add_theme_color_override("font_color", Color(0.24, 0.92, 1.0))
	_header_label.add_theme_font_size_override("font_size", 19)
	header_bar.add_child(_header_label)

	_federal_core_btn = Button.new()
	_federal_core_btn.name = "FederalCoreButton"
	_federal_core_btn.text = "★ THE FEDERAL CORE"
	_federal_core_btn.visible = false
	_federal_core_btn.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	_federal_core_btn.pressed.connect(func() -> void: federal_core_selected.emit())
	header_bar.add_child(_federal_core_btn)

	_chaos_box = HBoxContainer.new()
	_chaos_box.name = "ChaosTierSelector"
	_chaos_box.visible = false
	_chaos_box.add_theme_constant_override("separation", 4)
	for t in range(1, 6):
		var tb := Button.new()
		tb.text = "C%d" % t
		var tier_copy := t
		tb.pressed.connect(func() -> void:
			if _endgame_manager != null:
				_endgame_manager.set_chaos_tier(tier_copy, SaveManager)
			chaos_tier_selected.emit(tier_copy)
		)
		_chaos_box.add_child(tb)
	header_bar.add_child(_chaos_box)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_bar.add_child(header_spacer)

	_liberated_label = Label.new()
	_liberated_label.text = "LIBERATED: 0/50  |  SIDE MISSIONS: 0/50"
	_liberated_label.add_theme_color_override("font_color", Color(0.28, 0.95, 0.52))
	_liberated_label.add_theme_font_size_override("font_size", 15)
	header_bar.add_child(_liberated_label)

	# 2) Responsive Split Body (Map 2.2 : Sidebar 1.0)
	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body)

	# Left column: Tactical Map + Legend Bar
	var map_col := VBoxContainer.new()
	map_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_col.size_flags_stretch_ratio = 2.2
	map_col.add_theme_constant_override("separation", 8)
	body.add_child(map_col)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mstyle := StyleBoxFlat.new()
	mstyle.bg_color = COL_OCEAN
	mstyle.border_color = COL_BORDER
	mstyle.set_border_width_all(1)
	mstyle.set_corner_radius_all(6)
	mstyle.set_content_margin_all(0)
	map_frame.add_theme_stylebox_override("panel", mstyle)
	map_col.add_child(map_frame)

	_map_canvas = Control.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.clip_contents = true
	_map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_canvas.draw.connect(_on_draw_map)
	_map_canvas.gui_input.connect(_on_map_gui_input)
	_map_canvas.mouse_exited.connect(func() -> void:
		hovered_hub_id = ""
		if _tooltip_panel:
			_tooltip_panel.visible = false
		if _map_canvas:
			_map_canvas.queue_redraw()
	)
	map_frame.add_child(_map_canvas)

	# Floating dark-glass hover tooltip clamped inside map bounds
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tstyle := StyleBoxFlat.new()
	tstyle.bg_color = Color(0.03, 0.06, 0.11, 0.94)
	tstyle.border_color = Color(0.24, 0.90, 1.0, 0.75)
	tstyle.set_border_width_all(1)
	tstyle.set_corner_radius_all(4)
	tstyle.set_content_margin_all(6)
	_tooltip_panel.add_theme_stylebox_override("panel", tstyle)
	_map_canvas.add_child(_tooltip_panel)

	_tooltip_label = Label.new()
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label.add_theme_font_size_override("font_size", 11)
	_tooltip_label.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_tooltip_panel.add_child(_tooltip_label)
	for tip_child in _tooltip_panel.get_children():
		if tip_child is Control:
			(tip_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bottom Legend Bar
	var legend := Label.new()
	legend.text = "● Contested   ● Liberated   ◎ Selected   |   Click any state or pick from the list -> Deploy"
	legend.add_theme_font_size_override("font_size", 12)
	legend.add_theme_color_override("font_color", Color(0.65, 0.78, 0.90))
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_col.add_child(legend)

	# Right column: Detail Card + Quick Start + Region Filter + 50-State List
	var sidebar := VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.size_flags_stretch_ratio = 1.0
	sidebar.custom_minimum_size = Vector2(360.0, 0.0)
	sidebar.add_theme_constant_override("separation", 10)
	body.add_child(sidebar)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.06, 0.10, 0.16, 0.96)
	cstyle.border_color = Color(0.24, 0.65, 0.85, 0.65)
	cstyle.set_border_width_all(1)
	cstyle.set_corner_radius_all(6)
	cstyle.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", cstyle)
	sidebar.add_child(card)

	var card_vbox := VBoxContainer.new()
	card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vbox.add_theme_constant_override("separation", 8)
	card.add_child(card_vbox)

	_detail_title = Label.new()
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_detail_title.add_theme_font_size_override("font_size", 16)
	card_vbox.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_meta.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96))
	_detail_meta.add_theme_font_size_override("font_size", 12)
	card_vbox.add_child(_detail_meta)

	_travel_btn = Button.new()
	_travel_btn.text = "FAST TRAVEL"
	_travel_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_travel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_travel_btn.pressed.connect(func() -> void: _on_deploy_or_travel_pressed(selected_hub_id))
	card_vbox.add_child(_travel_btn)

	_quick_start_btn = Button.new()
	_quick_start_btn.text = "QUICK START (NY — STARTER)"
	_quick_start_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_quick_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_start_btn.visible = starting_state_mode
	_quick_start_btn.pressed.connect(func() -> void: _on_deploy_or_travel_pressed(RECOMMENDED_STARTER_HUB))
	sidebar.add_child(_quick_start_btn)

	# Region filter bar (6 evenly distributed buttons)
	var filter_bar := HBoxContainer.new()
	filter_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filter_bar.add_theme_constant_override("separation", 4)
	sidebar.add_child(filter_bar)
	for rc in REGION_FILTERS:
		var fb := Button.new()
		fb.text = rc
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.add_theme_font_size_override("font_size", 11)
		var captured := rc
		fb.pressed.connect(func() -> void: set_region_filter(captured))
		filter_bar.add_child(fb)

	# Scrollable 50-state directory
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(scroll)

	_sidebar_list = VBoxContainer.new()
	_sidebar_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidebar_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_sidebar_list)


func _on_deploy_or_travel_pressed(hub_id: String) -> void:
	if starting_state_mode:
		set_starting_state_mode(false)
		if SaveManager != null and SaveManager.has_method("discover_hub"):
			SaveManager.call("discover_hub", hub_id)
		if SaveManager != null and SaveManager.has_method("save_profile"):
			SaveManager.call("save_profile", "user://savegame.json")
	fast_travel_to(hub_id)


func _recommended_tier_label(region: String) -> String:
	match region:
		"NE", "SE":
			return "Tier I (Starter)"
		"MW":
			return "Tier II (Moderate)"
		"SW", "W":
			return "Tier III (Veteran)"
		_:
			return "Tier IV (Frontier)"


func _refresh_detail_card() -> void:
	if _detail_title == null or _detail_meta == null:
		return
	var h := USWorldMap.get_hub(selected_hub_id)
	if h.is_empty():
		return
	var hid := str(h.get("id", selected_hub_id))
	var state_code := str(h.get("state_code", ""))
	var state_name := str(h.get("name", hid))
	var gov: Dictionary = _governors_by_hub.get(hid, {})
	var gov_name := str(gov.get("name", "Governor"))
	var hp: Vector2 = h.get("world_pos", Vector2.ZERO)
	var dist_km := player_us_pos.distance_to(hp) * 0.25
	var biome_id := str(h.get("biome", "corp_wasteland"))
	var region := str(h.get("filter_region", ""))
	var is_lib := _get_liberated_hubs().has(hid)
	var sc_prefix := "side_%s_" % state_code.to_lower()
	var saved_lm := 0
	if SaveManager != null and SaveManager.get("completed_side_mission_ids") is Array:
		for mid in (SaveManager.get("completed_side_mission_ids") as Array):
			if str(mid).begins_with(sc_prefix):
				saved_lm += 1
	var lm_names: Array = _landmarks_by_hub.get(hid, [])
	var lm_line := ", ".join(lm_names.slice(0, 3)) if not lm_names.is_empty() else "3 Sector Landmarks"
	_detail_title.text = "%s — %s" % [state_code, state_name.to_upper()]
	_detail_meta.text = (
		"BIOME: %s  |  %s\n" % [USWorldMap.get_biome_label(biome_id), _recommended_tier_label(region)] +
		"CORP: %s\n" % str(h.get("corp", "")) +
		"GOVERNOR: %s\n" % gov_name +
		"LANDMARKS: %s\n" % lm_line +
		"STATUS: %s  |  Saved: %d/3  |  %.1f km" % [("LIBERATED ✓" if is_lib else "CONTESTED"), saved_lm, dist_km]
	)
	if _travel_btn != null:
		_travel_btn.text = ("DEPLOY TO %s" % state_name.to_upper()) if starting_state_mode else "FAST TRAVEL"


# ---------------------------------------------------------------------------
# Tactical Map Rendering & Hit-Testing
# ---------------------------------------------------------------------------

func _get_ak_rect(sz: Vector2) -> Rect2:
	return Rect2(14.0, sz.y - 108.0, 128.0, 94.0)


func _get_hi_rect(sz: Vector2) -> Rect2:
	return Rect2(154.0, sz.y - 96.0, 114.0, 82.0)


func _hub_screen_pos(h: Dictionary, sz: Vector2) -> Vector2:
	var inset := str(h.get("inset", ""))
	if inset == "alaska":
		var r := _get_ak_rect(sz)
		return r.position + Vector2(r.size.x * 0.52, r.size.y * 0.45)
	if inset == "hawaii":
		var r := _get_hi_rect(sz)
		return r.position + Vector2(r.size.x * 0.55, r.size.y * 0.52)
	var wp: Vector2 = h.get("world_pos", Vector2.ZERO)
	var u := clampf((wp.x / USWorldMap.WORLD_WIDTH) + 0.5, 0.06, 0.94)
	var v := clampf((wp.y / USWorldMap.WORLD_HEIGHT) + 0.5, 0.12, 0.88)
	return Vector2(u * sz.x, v * sz.y)


func _faction_tint(corp_name: String, is_lib: bool) -> Color:
	if is_lib:
		return COL_LIBERATED
	var cl := corp_name.to_lower()
	if cl.contains("vektor"):
		return COL_VEKTOR
	if cl.contains("null"):
		return COL_NULLFORGE
	return COL_OMNI


func _on_draw_map() -> void:
	if _map_canvas == null:
		return
	var sz := _map_canvas.size
	if sz.x < 10.0 or sz.y < 10.0:
		return

	# Deep navy tactical grid
	var grid_step := 40.0
	var gx := 0.0
	while gx < sz.x:
		_map_canvas.draw_line(Vector2(gx, 0.0), Vector2(gx, sz.y), COL_GRID, 1.0)
		gx += grid_step
	var gy := 0.0
	while gy < sz.y:
		_map_canvas.draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), COL_GRID, 1.0)
		gy += grid_step

	# Continental US silhouette
	var conus_pts := PackedVector2Array()
	for p in CONUS_POLY:
		conus_pts.append(Vector2(p.x * sz.x, p.y * sz.y))
	_map_canvas.draw_colored_polygon(conus_pts, COL_LAND)
	conus_pts.append(conus_pts[0])
	_map_canvas.draw_polyline(conus_pts, COL_BORDER, 1.6, true)

	# Alaska inset box & silhouette
	var ak_r := _get_ak_rect(sz)
	_map_canvas.draw_rect(ak_r, Color(0.05, 0.09, 0.15, 0.92), true)
	_map_canvas.draw_rect(ak_r, COL_BORDER, false, 1.2)
	var ak_pts := PackedVector2Array()
	for p in ALASKA_POLY:
		ak_pts.append(ak_r.position + Vector2(p.x * ak_r.size.x, p.y * ak_r.size.y))
	_map_canvas.draw_colored_polygon(ak_pts, COL_LAND)
	ak_pts.append(ak_pts[0])
	_map_canvas.draw_polyline(ak_pts, COL_BORDER, 1.2, true)
	var font := ThemeDB.fallback_font
	if font != null:
		_map_canvas.draw_string(font, ak_r.position + Vector2(6.0, 14.0), "ALASKA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.80, 0.95))

	# Hawaii inset box & island silhouettes
	var hi_r := _get_hi_rect(sz)
	_map_canvas.draw_rect(hi_r, Color(0.05, 0.09, 0.15, 0.92), true)
	_map_canvas.draw_rect(hi_r, COL_BORDER, false, 1.2)
	for isl in HAWAII_ISLANDS:
		var i_pts := PackedVector2Array()
		for p in isl:
			i_pts.append(hi_r.position + Vector2(p.x * hi_r.size.x, p.y * hi_r.size.y))
		_map_canvas.draw_colored_polygon(i_pts, COL_LAND)
		i_pts.append(i_pts[0])
		_map_canvas.draw_polyline(i_pts, COL_BORDER, 1.1, true)
	if font != null:
		_map_canvas.draw_string(font, hi_r.position + Vector2(6.0, 14.0), "HAWAII", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.80, 0.95))

	# Soft interstate routes (25% alpha cyan)
	for edge in USWorldMap.get_highway_edges():
		var h1 := USWorldMap.get_hub(str(edge.get("from_id", "")))
		var h2 := USWorldMap.get_hub(str(edge.get("to_id", "")))
		if not str(h1.get("inset", "")).is_empty() or not str(h2.get("inset", "")).is_empty():
			continue
		var p1 := _hub_screen_pos(h1, sz)
		var p2 := _hub_screen_pos(h2, sz)
		_map_canvas.draw_line(p1, p2, COL_HIGHWAY, 1.2, true)

	# State markers & crisp 2-letter codes
	var liberated := _get_liberated_hubs()
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 4.0)
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		var code := str(h.get("state_code", hid.left(2).to_upper()))
		var pos := _hub_screen_pos(h, sz)
		var is_lib := liberated.has(hid)
		var is_sel := hid == selected_hub_id
		var is_hov := hid == hovered_hub_id
		var tint := _faction_tint(str(h.get("corp", "")), is_lib)

		# Subtle faction halo + core marker
		_map_canvas.draw_circle(pos, 11.5 if is_hov else 9.5, tint)
		var core_col := Color(0.24, 0.95, 0.52) if is_lib else Color(0.76, 0.88, 0.98)
		if is_hov:
			core_col = Color(1.0, 1.0, 1.0)
		_map_canvas.draw_circle(pos, 4.5 if is_hov else 3.8, core_col)

		# Selected pulsing ring
		if is_sel:
			var ring_r := 11.0 + pulse * 3.5
			_map_canvas.draw_arc(pos, ring_r, 0.0, TAU, 28, COL_SELECTED, 2.0, true)
			_map_canvas.draw_arc(pos, 8.0, 0.0, TAU, 24, COL_SELECTED_GOLD, 1.4, true)

		# High-contrast 2-letter state code with NE callout tick if dense
		var offset: Vector2 = NE_LABEL_OFFSETS.get(code, Vector2(0.0, -9.0))
		if NE_LABEL_OFFSETS.has(code):
			_map_canvas.draw_line(pos, pos + offset * 0.72, Color(0.45, 0.65, 0.82, 0.65), 1.0, true)
		if font != null:
			var lpos := pos + offset + Vector2(-7.0, 4.0)
			_map_canvas.draw_string_outline(font, lpos, code, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 2, COL_TEXT_OUTLINE)
			var text_col := COL_SELECTED if is_sel else (Color(0.35, 1.0, 0.60) if is_lib else Color(0.92, 0.96, 1.0))
			_map_canvas.draw_string(font, lpos, code, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, text_col)


func _find_hub_at(mouse_pos: Vector2) -> String:
	if _map_canvas == null:
		return ""
	var sz := _map_canvas.size
	var best_id := ""
	var best_d := 18.0 # generous hit radius
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		var pos := _hub_screen_pos(h, sz)
		var d := mouse_pos.distance_to(pos)
		if d <= best_d:
			best_d = d
			best_id = hid
	return best_id


func _on_map_gui_input(event: InputEvent) -> void:
	if _map_canvas == null:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hit_id := _find_hub_at(mm.position)
		if hit_id != hovered_hub_id:
			hovered_hub_id = hit_id
			_map_canvas.queue_redraw()
		if not hit_id.is_empty() and _tooltip_panel != null and _tooltip_label != null:
			var h := USWorldMap.get_hub(hit_id)
			var gov: Dictionary = _governors_by_hub.get(hit_id, {})
			var is_lib := _get_liberated_hubs().has(hit_id)
			_tooltip_label.text = "%s — %s\n%s  |  %s" % [
				str(h.get("state_code", "")),
				str(h.get("name", hit_id)),
				str(gov.get("name", "Governor")),
				"LIBERATED" if is_lib else "CONTESTED",
			]
			_tooltip_panel.visible = true
			_tooltip_panel.reset_size()
			var tsz := _tooltip_panel.size
			var tx := clampf(mm.position.x + 14.0, 8.0, _map_canvas.size.x - tsz.x - 8.0)
			var ty := clampf(mm.position.y - tsz.y - 10.0, 8.0, _map_canvas.size.y - tsz.y - 8.0)
			_tooltip_panel.position = Vector2(tx, ty)
		elif _tooltip_panel != null:
			_tooltip_panel.visible = false
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var hit_id := _find_hub_at(mb.position)
			if not hit_id.is_empty():
				select_hub(hit_id)
				_map_canvas.accept_event()
