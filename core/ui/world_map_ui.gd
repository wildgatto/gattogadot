extends CanvasLayer
class_name WorldMapUI

## Full-screen stylized sci-fi United States Tactical Map (toggle with N).
## Displays the contiguous US biome map, 12 Megacorp Hubs, glowing interstate
## hover-highway corridors, live player GPS marker, and 1-click Fast Travel.

signal fast_travel_requested(hub_id: String)
signal map_toggled(is_open: bool)

var is_open: bool = false
var handle_hotkey_internally: bool = true
var selected_hub_id: String = "nyc_spire"
var player_us_pos: Vector2 = Vector2.ZERO
var player_yaw_rad: float = 0.0
var active_hub_id: String = "nyc_spire"

var _panel: Panel = null
var _map_rect: TextureRect = null
var _highway_layer: Control = null
var _hub_buttons: Dictionary = {} # hub_id -> Button
var _detail_title: Label = null
var _detail_meta: Label = null
var _travel_btn: Button = null
var _sector_generator: Node = null
var _player_node: Node3D = null


func _ready() -> void:
	layer = 20
	visible = is_open
	player_us_pos = USWorldMap.get_hub_world_pos("nyc_spire")
	_build_ui()
	select_hub("nyc_spire")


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
		_refresh_detail_card()
		if _highway_layer:
			_highway_layer.queue_redraw()
	map_toggled.emit(is_open)


func _refresh_hub_badges() -> void:
	var liberated: Array = []
	if SaveManager != null and SaveManager.get("completed_mission_hubs") is Array:
		liberated = SaveManager.get("completed_mission_hubs")
	for hid in _hub_buttons.keys():
		var btn: Button = _hub_buttons[hid]
		if btn == null:
			continue
		if liberated.has(hid):
			btn.text = "✓"
			btn.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
		else:
			btn.text = "●"


func get_hub_button_count() -> int:
	return _hub_buttons.size()


func get_highway_edge_count() -> int:
	return USWorldMap.get_highway_edges().size()


func select_hub(hub_id: String) -> void:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return
	selected_hub_id = hub_id
	_refresh_detail_card()


func fast_travel_to(hub_id: String) -> bool:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return false
	selected_hub_id = hub_id
	active_hub_id = hub_id
	player_us_pos = h.get("world_pos", Vector2.ZERO)

	if SaveManager != null and SaveManager.has_method("discover_hub"):
		SaveManager.call("discover_hub", hub_id)

	if _sector_generator != null and _sector_generator.has_method("teleport_to_us_hub"):
		var spawn_pos: Vector3 = _sector_generator.call("teleport_to_us_hub", hub_id)
		if _player_node != null and is_instance_valid(_player_node):
			if _player_node.is_inside_tree():
				_player_node.global_position = spawn_pos
			else:
				_player_node.position = spawn_pos

	fast_travel_requested.emit(hub_id)
	_refresh_detail_card()
	if _highway_layer:
		_highway_layer.queue_redraw()
	return true


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.10, 0.90)
	add_child(bg)

	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 48.0
	_panel.offset_top = 48.0
	_panel.offset_right = -48.0
	_panel.offset_bottom = -48.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.09, 0.14, 0.95)
	style.border_color = Color(0.18, 0.90, 1.0, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var header := Label.new()
	header.text = "UNITED STATES TACTICAL NETWORK  [N TO CLOSE]"
	header.position = Vector2(24.0, 16.0)
	header.add_theme_color_override("font_color", Color(0.25, 0.92, 1.0))
	header.add_theme_font_size_override("font_size", 20)
	_panel.add_child(header)

	_map_rect = TextureRect.new()
	_map_rect.position = Vector2(24.0, 56.0)
	_map_rect.size = Vector2(820.0, 410.0)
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

	_hub_buttons.clear()
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		var wp: Vector2 = h.get("world_pos", Vector2.ZERO)
		var uv := _world_to_map_pos(wp)
		var btn := Button.new()
		btn.text = "●"
		btn.tooltip_text = str(h.get("name", hid))
		btn.custom_minimum_size = Vector2(26.0, 26.0)
		btn.position = uv - Vector2(13.0, 13.0)
		var bcol := USWorldMap.get_biome_color(str(h.get("biome", "")))
		btn.add_theme_color_override("font_color", bcol)
		btn.pressed.connect(func() -> void: select_hub(hid))
		_highway_layer.add_child(btn)
		_hub_buttons[hid] = btn

	var card := Panel.new()
	card.position = Vector2(868.0, 56.0)
	card.size = Vector2(290.0, 410.0)
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.07, 0.12, 0.18, 0.96)
	cstyle.border_color = Color(0.18, 0.90, 1.0, 0.65)
	cstyle.set_border_width_all(1)
	cstyle.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", cstyle)
	_panel.add_child(card)

	_detail_title = Label.new()
	_detail_title.position = Vector2(16.0, 16.0)
	_detail_title.size = Vector2(258.0, 36.0)
	_detail_title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_detail_title.add_theme_font_size_override("font_size", 18)
	card.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.position = Vector2(16.0, 62.0)
	_detail_meta.size = Vector2(258.0, 240.0)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.add_theme_color_override("font_color", Color(0.75, 0.90, 0.98))
	card.add_child(_detail_meta)

	_travel_btn = Button.new()
	_travel_btn.text = "FAST TRAVEL"
	_travel_btn.position = Vector2(16.0, 336.0)
	_travel_btn.size = Vector2(258.0, 48.0)
	_travel_btn.pressed.connect(func() -> void: fast_travel_to(selected_hub_id))
	card.add_child(_travel_btn)


func _world_to_map_pos(world_xz: Vector2) -> Vector2:
	var u := clampf((world_xz.x / USWorldMap.WORLD_WIDTH) + 0.5, 0.0, 1.0)
	var v := clampf((world_xz.y / USWorldMap.WORLD_HEIGHT) + 0.5, 0.0, 1.0)
	var sz := _map_rect.size if _map_rect else Vector2(820.0, 410.0)
	return Vector2(u * sz.x, v * sz.y)


func _on_draw_highways() -> void:
	if _highway_layer == null:
		return
	for edge in USWorldMap.get_highway_edges():
		var p1 := _world_to_map_pos(edge.get("from_pos", Vector2.ZERO))
		var p2 := _world_to_map_pos(edge.get("to_pos", Vector2.ZERO))
		_highway_layer.draw_line(p1, p2, Color(0.20, 0.95, 1.0, 0.55), 2.5, true)
	# Player GPS marker
	var pm := _world_to_map_pos(player_us_pos)
	_highway_layer.draw_circle(pm, 6.0, Color(1.0, 0.92, 0.25))
	_highway_layer.draw_arc(pm, 10.0, 0.0, TAU, 24, Color(1.0, 0.92, 0.25, 0.8), 2.0)


func _refresh_detail_card() -> void:
	if _detail_title == null or _detail_meta == null:
		return
	var h := USWorldMap.get_hub(selected_hub_id)
	if h.is_empty():
		return
	var hp: Vector2 = h.get("world_pos", Vector2.ZERO)
	var dist_km := player_us_pos.distance_to(hp) * 0.25
	var biome_id := str(h.get("biome", "corp_wasteland"))
	_detail_title.text = str(h.get("name", selected_hub_id)).to_upper()
	_detail_meta.text = (
		"REGION: %s\n\n" % str(h.get("region", "")) +
		"BIOME: %s\n\n" % USWorldMap.get_biome_label(biome_id) +
		"CONTROLLING CORP:\n%s\n\n" % str(h.get("corp", "")) +
		"DISTANCE: %.1f km" % dist_km
	)
