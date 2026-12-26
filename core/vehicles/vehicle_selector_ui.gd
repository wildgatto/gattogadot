class_name VehicleSelectorUI
extends CanvasLayer

## Compact vehicle summon selector opened with [G] or the Hub Vehicle Pad.
## Lets the player pick between Hover Bike, Frontier Rover, and VTOL Skimmer.

signal vehicle_selected(vehicle_id: String)

const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const VEHICLES: Array[Dictionary] = [
	{
		"id": "hover_bike",
		"name": "HOVER BIKE",
		"desc": "Agile scout speeder • Boost [Shift] • Jump [Space]",
		"accent": Color(0.18, 0.92, 1.0),
	},
	{
		"id": "frontier_rover",
		"name": "FRONTIER ROVER",
		"desc": "Armored 4x4 buggy • Roof Autocannon [LMB] • Heavy Ram",
		"accent": Color(1.0, 0.72, 0.18),
	},
	{
		"id": "vtol_skimmer",
		"name": "VTOL SKIMMER",
		"desc": "3D flight craft • [Space]/[Ctrl] Alt • Twin Plasma [LMB]",
		"accent": Color(0.35, 1.0, 0.68),
	},
]

var selected_id: String = "hover_bike"
var _buttons: Dictionary = {}
var _panel: PanelContainer = null


func _ready() -> void:
	layer = 32
	visible = false
	_build_ui()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.06, 0.45)
	dimmer.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_menu()
	)
	root.add_child(dimmer)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -260.0
	_panel.offset_right = 260.0
	_panel.offset_top = -175.0
	_panel.offset_bottom = 175.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.96)
	sb.border_color = Color(0.18, 0.88, 1.0, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "VEHICLE SUMMON PAD  [G]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = Color(0.22, 0.92, 1.0)
	vbox.add_child(title)

	for i in range(VEHICLES.size()):
		var info: Dictionary = VEHICLES[i]
		var vid := str(info["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 62)
		btn.text = "[%d]  %s\n%s" % [i + 1, str(info["name"]), str(info["desc"])]
		var accent: Color = info["accent"] as Color
		btn.modulate = accent
		btn.pressed.connect(func() -> void: _pick(vid))
		vbox.add_child(btn)
		_buttons[vid] = btn

	var close_btn := Button.new()
	close_btn.text = "Cancel  [Esc / G]"
	close_btn.pressed.connect(close_menu)
	vbox.add_child(close_btn)


func open_menu(current_id: String = "") -> void:
	if not current_id.is_empty():
		selected_id = current_id
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_highlights()
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_menu() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_menu(current_id: String = "") -> void:
	if visible:
		close_menu()
	else:
		open_menu(current_id)


func _refresh_highlights() -> void:
	for info in VEHICLES:
		var vid := str(info["id"])
		var btn := _buttons.get(vid) as Button
		if btn == null:
			continue
		var accent: Color = info["accent"] as Color
		var active := vid == selected_id
		btn.modulate = accent if active else Color(0.75, 0.80, 0.86)


func _pick(vid: String) -> void:
	selected_id = vid
	close_menu()
	vehicle_selected.emit(vid)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_menu()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
	if code == KEY_ESCAPE or code == KEY_G:
		close_menu()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif code == KEY_1:
		_pick("hover_bike")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif code == KEY_2:
		_pick("frontier_rover")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif code == KEY_3:
		_pick("vtol_skimmer")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
