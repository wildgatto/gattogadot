extends CanvasLayer
class_name WorldMapUI

## Full-screen stylized sci-fi United States Tactical Map (toggle with N).
## Displays all 50 US states (48 continental + framed Alaska & Hawaii insets),
## glowing interstate corridors, liberation counter, hover tooltips,
## a scrollable state list sidebar with region filters, and 1-click Fast Travel.

signal fast_travel_requested(hub_id: String)
signal map_toggled(is_open: bool)
signal federal_core_selected()
signal chaos_tier_selected(tier: int)

const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const STATE_GEOGRAPHY_PATH: String = "res://packs/base_campaign/data/state_geography.json"
const RECOMMENDED_STARTER_HUB: String = "nyc_spire"
const REGION_FILTERS: Array[String] = ["ALL", "NE", "SE", "MW", "SW", "W", "AK/HI"]

var is_open: bool = false
var starting_state_mode: bool = false
var handle_hotkey_internally: bool = true
var selected_hub_id: String = "nyc_spire"
var player_us_pos: Vector2 = Vector2.ZERO
var player_yaw_rad: float = 0.0
var active_hub_id: String = "nyc_spire"
var active_region_filter: String = "ALL"

var _panel: Panel = null
var _map_rect: TextureRect = null
var _highway_layer: Control = null
var _hub_buttons: Dictionary = {} # hub_id -> Button
var _sidebar_list: VBoxContainer = null
var _header_label: Label = null
var _liberated_label: Label = null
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
			"CHOOSE YOUR STARTING STATE  —  50-STATE LIBERATION MAP"
			if starting_state_mode
			else "UNITED STATES TACTICAL NETWORK  [N TO CLOSE]"
		)
	if _quick_start_btn != null:
		_quick_start_btn.visible = starting_state_mode
	_refresh_detail_card()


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


func bind_world(sector_gen: Node, player: Node3D) -> void:
	_sector_generator = sector_gen
	_player_node = player


func _unhandled_input(event: InputEvent) -> void:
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
		if _highway_layer:
			_highway_layer.queue_redraw()
	map_toggled.emit(is_open)


func _get_liberated_hubs() -> Array:
	if SaveManager != null and SaveManager.get("completed_mission_hubs") is Array:
		return SaveManager.get("completed_mission_hubs")
	return []


func _refresh_hub_badges() -> void:
	var liberated := _get_liberated_hubs()
	var total := USWorldMap.get_all_hubs().size()
	var lib_count := 0
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		var is_lib := liberated.has(hid)
		if is_lib:
			lib_count += 1
		var btn: Button = _hub_buttons.get(hid, null)
		if btn == null:
			continue
		var gov: Dictionary = _governors_by_hub.get(hid, {})
		var gov_name := str(gov.get("name", "Governor"))
		var status_text := "LIBERATED ✓" if is_lib else "CONTESTED"
		btn.tooltip_text = "%s — %s — %s — %s" % [
			str(h.get("state_code", hid)),
			str(h.get("name", hid)),
			gov_name,
			status_text,
		]
		if is_lib:
			btn.text = "✓"
			btn.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
		else:
			btn.text = "●"
			btn.add_theme_color_override("font_color", USWorldMap.get_biome_color(str(h.get("biome", ""))))
	if _liberated_label != null:
		var acts_done := 0
		if SaveManager != null and SaveManager.get("unlocked_act_perks") is Array:
			acts_done = (SaveManager.get("unlocked_act_perks") as Array).size()
		_liberated_label.text = "STATES LIBERATED: %d / %d  |  ACTS: %d / 5" % [lib_count, total, acts_done]
	_refresh_endgame_controls()


func bind_endgame(endgame_mgr: Node) -> void:
	_endgame_manager = endgame_mgr
	_refresh_endgame_controls()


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

	if _federal_core_btn == null:
		_federal_core_btn = Button.new()
		_federal_core_btn.name = "FederalCoreButton"
		_federal_core_btn.text = "★ THE FEDERAL CORE (BOSS)"
		_federal_core_btn.position = Vector2(20.0, 44.0)
		_federal_core_btn.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
		_federal_core_btn.pressed.connect(func() -> void: federal_core_selected.emit())
		_panel.add_child(_federal_core_btn)
	_federal_core_btn.visible = unlocked

	if _chaos_box == null:
		_chaos_box = HBoxContainer.new()
		_chaos_box.name = "ChaosTierSelector"
		_chaos_box.position = Vector2(260.0, 44.0)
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
		_panel.add_child(_chaos_box)
	_chaos_box.visible = defeated
	_chaos_box.tooltip_text = "Active Chaos Tier: %d" % current_tier


func get_hub_button_count() -> int:
	return _hub_buttons.size()


func get_highway_edge_count() -> int:
	return USWorldMap.get_highway_edges().size()


func select_hub(hub_id: String) -> void:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return
	selected_hub_id = str(h.get("id", hub_id))
	_refresh_detail_card()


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
	if _highway_layer:
		_highway_layer.queue_redraw()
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
	var side_done_list: Array[String] = SaveManager.completed_side_mission_hubs if SaveManager != null else []
	if _liberated_label != null:
		_liberated_label.text = "STATES LIBERATED: %d / 50   |   SIDE MISSIONS: %d / 50" % [liberated.size(), side_done_list.size()]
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
		btn.add_theme_font_size_override("font_size", 12)
		if is_lib and is_side:
			btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
		elif is_lib:
			btn.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
		btn.pressed.connect(func() -> void: select_hub(hid))
		_sidebar_list.add_child(btn)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.10, 0.90)
	add_child(bg)

	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 24.0
	_panel.offset_top = 24.0
	_panel.offset_right = -24.0
	_panel.offset_bottom = -24.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.09, 0.14, 0.96)
	style.border_color = Color(0.18, 0.90, 1.0, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	_header_label = Label.new()
	_header_label.text = "UNITED STATES TACTICAL NETWORK  [N TO CLOSE]"
	_header_label.position = Vector2(20.0, 12.0)
	_header_label.add_theme_color_override("font_color", Color(0.25, 0.92, 1.0))
	_header_label.add_theme_font_size_override("font_size", 18)
	_panel.add_child(_header_label)

	_liberated_label = Label.new()
	_liberated_label.text = "STATES LIBERATED: 0 / 50"
	_liberated_label.position = Vector2(540.0, 12.0)
	_liberated_label.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
	_liberated_label.add_theme_font_size_override("font_size", 18)
	_panel.add_child(_liberated_label)

	_map_rect = TextureRect.new()
	_map_rect.position = Vector2(20.0, 48.0)
	_map_rect.size = Vector2(780.0, 420.0)
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	var bimg := USWorldMap.get_biome_image()
	if bimg != null:
		_map_rect.texture = ImageTexture.create_from_image(bimg)
	_panel.add_child(_map_rect)

	_highway_layer = Control.new()
	_highway_layer.position = _map_rect.position
	_highway_layer.size = _map_rect.size
	_highway_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_highway_layer.draw.connect(_on_draw_highways)
	_panel.add_child(_highway_layer)

	# Bottom-left framed inset boxes for Alaska & Hawaii
	var ak_box := _create_inset_box("ALASKA", Rect2(10.0, 326.0, 118.0, 84.0))
	_highway_layer.add_child(ak_box)
	var hi_box := _create_inset_box("HAWAII", Rect2(138.0, 336.0, 108.0, 74.0))
	_highway_layer.add_child(hi_box)

	_hub_buttons.clear()
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		var inset_kind := str(h.get("inset", ""))
		var btn := Button.new()
		btn.text = "●"
		btn.flat = true
		btn.custom_minimum_size = Vector2(18.0, 18.0)
		btn.size = Vector2(18.0, 18.0)
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
		btn.pressed.connect(func() -> void: select_hub(hid))
		if inset_kind == "alaska":
			btn.position = Vector2(50.0, 36.0)
			ak_box.add_child(btn)
		elif inset_kind == "hawaii":
			btn.position = Vector2(45.0, 32.0)
			hi_box.add_child(btn)
		else:
			var wp: Vector2 = h.get("world_pos", Vector2.ZERO)
			var uv := _world_to_map_pos(wp)
			btn.position = uv - Vector2(9.0, 9.0)
			_highway_layer.add_child(btn)
		_hub_buttons[hid] = btn

	# Right-side detail card + scrollable 50-state directory
	var card := Panel.new()
	card.position = Vector2(816.0, 48.0)
	card.size = Vector2(360.0, 220.0)
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.07, 0.12, 0.18, 0.96)
	cstyle.border_color = Color(0.18, 0.90, 1.0, 0.65)
	cstyle.set_border_width_all(1)
	cstyle.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", cstyle)
	_panel.add_child(card)

	_detail_title = Label.new()
	_detail_title.position = Vector2(14.0, 10.0)
	_detail_title.size = Vector2(332.0, 30.0)
	_detail_title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_detail_title.add_theme_font_size_override("font_size", 16)
	card.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.position = Vector2(14.0, 38.0)
	_detail_meta.size = Vector2(332.0, 128.0)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.add_theme_color_override("font_color", Color(0.75, 0.90, 0.98))
	_detail_meta.add_theme_font_size_override("font_size", 12)
	card.add_child(_detail_meta)

	_travel_btn = Button.new()
	_travel_btn.text = "FAST TRAVEL"
	_travel_btn.position = Vector2(14.0, 170.0)
	_travel_btn.size = Vector2(332.0, 38.0)
	_travel_btn.pressed.connect(func() -> void: _on_deploy_or_travel_pressed(selected_hub_id))
	card.add_child(_travel_btn)

	_quick_start_btn = Button.new()
	_quick_start_btn.text = "Quick Start (Recommended: NY)"
	_quick_start_btn.position = Vector2(816.0, 274.0)
	_quick_start_btn.size = Vector2(360.0, 30.0)
	_quick_start_btn.visible = starting_state_mode
	_quick_start_btn.pressed.connect(func() -> void: _on_deploy_or_travel_pressed(RECOMMENDED_STARTER_HUB))
	_panel.add_child(_quick_start_btn)

	# Region filter bar
	var filter_bar := HBoxContainer.new()
	filter_bar.position = Vector2(816.0, 310.0)
	filter_bar.size = Vector2(360.0, 28.0)
	_panel.add_child(filter_bar)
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
	scroll.position = Vector2(816.0, 342.0)
	scroll.size = Vector2(360.0, 126.0)
	_panel.add_child(scroll)

	_sidebar_list = VBoxContainer.new()
	_sidebar_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_sidebar_list)


func _create_inset_box(title: String, rect: Rect2) -> Panel:
	var box := Panel.new()
	box.position = rect.position
	box.size = rect.size
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.14, 0.22, 0.92)
	st.border_color = Color(0.25, 0.92, 1.0, 0.85)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", st)
	var lbl := Label.new()
	lbl.text = title
	lbl.position = Vector2(6.0, 4.0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.60, 0.92, 1.0))
	box.add_child(lbl)
	return box


func _world_to_map_pos(world_xz: Vector2) -> Vector2:
	var u := clampf((world_xz.x / USWorldMap.WORLD_WIDTH) + 0.5, 0.0, 1.0)
	var v := clampf((world_xz.y / USWorldMap.WORLD_HEIGHT) + 0.5, 0.0, 1.0)
	var sz := _map_rect.size if _map_rect else Vector2(780.0, 420.0)
	return Vector2(u * sz.x, v * sz.y)


func _on_draw_highways() -> void:
	if _highway_layer == null:
		return
	for edge in USWorldMap.get_highway_edges():
		var h1 := USWorldMap.get_hub(str(edge.get("from_id", "")))
		var h2 := USWorldMap.get_hub(str(edge.get("to_id", "")))
		if not str(h1.get("inset", "")).is_empty() or not str(h2.get("inset", "")).is_empty():
			continue
		var p1 := _world_to_map_pos(edge.get("from_pos", Vector2.ZERO))
		var p2 := _world_to_map_pos(edge.get("to_pos", Vector2.ZERO))
		_highway_layer.draw_line(p1, p2, Color(0.20, 0.95, 1.0, 0.35), 1.6, true)
	# Player GPS marker
	var active_h := USWorldMap.get_hub(active_hub_id)
	if str(active_h.get("inset", "")).is_empty():
		var pm := _world_to_map_pos(player_us_pos)
		_highway_layer.draw_circle(pm, 5.5, Color(1.0, 0.92, 0.25))
		_highway_layer.draw_arc(pm, 9.0, 0.0, TAU, 24, Color(1.0, 0.92, 0.25, 0.8), 1.8)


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
