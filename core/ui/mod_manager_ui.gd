extends CanvasLayer
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

## Sci-Fi In-Game Mod Manager UI (accessible from Main Menu, Pause Menu, or hotkey).
## Lists user://mods/ folder mods & .pck/.zip packs with enable/disable toggles,
## load-order up/down controls, Open Mods Folder, and Reload / Apply.

signal closed()

var _list_box: VBoxContainer = null
var _status_label: Label = null
var _restart_note: Label = null


func _ready() -> void:
	layer = 42
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mod_manager"):
		toggle()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close_panel()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif visible and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE):
			close_panel()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()


func open_panel() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_panel() -> void:
	visible = false
	closed.emit()


func toggle() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func _get_mod_manager() -> Node:
	return get_node_or_null("/root/ModManager")


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.09, 0.88)
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(860.0, 520.0)
	panel.offset_left = -430.0
	panel.offset_right = 430.0
	panel.offset_top = -260.0
	panel.offset_bottom = 260.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.18, 0.88, 1.0, 0.82)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var header := Label.new()
	header.text = "USER MOD MANAGER  //  user://mods/"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 24)
	header.modulate = Color(0.22, 0.92, 1.0)
	vbox.add_child(header)

	_restart_note = Label.new()
	_restart_note.text = "Restart required after enabling or disabling .pck/.zip packs."
	_restart_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_restart_note.add_theme_font_size_override("font_size", 12)
	_restart_note.modulate = Color(1.0, 0.78, 0.25)
	_restart_note.visible = false
	vbox.add_child(_restart_note)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 8)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.modulate = Color(0.45, 1.0, 0.65)
	vbox.add_child(_status_label)

	var btn_bar := HBoxContainer.new()
	btn_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_bar.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_bar)

	var open_btn := Button.new()
	open_btn.text = "Open Mods Folder"
	open_btn.custom_minimum_size = Vector2(180.0, 38.0)
	open_btn.pressed.connect(func() -> void:
		var mm := _get_mod_manager()
		if mm != null and mm.has_method("open_mods_folder"):
			mm.call("open_mods_folder")
		else:
			OS.shell_open(ProjectSettings.globalize_path("user://mods"))
	)
	btn_bar.add_child(open_btn)

	var reload_btn := Button.new()
	reload_btn.text = "Reload / Apply"
	reload_btn.custom_minimum_size = Vector2(160.0, 38.0)
	reload_btn.pressed.connect(func() -> void:
		var mm := _get_mod_manager()
		if mm != null and mm.has_method("reload_mods"):
			mm.call("reload_mods", false)
		_refresh()
		if _status_label != null:
			var needs_r := mm != null and mm.has_method("needs_restart") and bool(mm.call("needs_restart"))
			_status_label.text = "Mods reloaded. Restart needed for .pck/.zip changes." if needs_r else "Mods reloaded & saved."
	)
	btn_bar.add_child(reload_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120.0, 38.0)
	close_btn.pressed.connect(close_panel)
	btn_bar.add_child(close_btn)


func _refresh() -> void:
	if _list_box == null:
		return
	for child in _list_box.get_children():
		child.queue_free()

	var mm := _get_mod_manager()
	var mods: Array = []
	if mm != null and mm.has_method("get_mods"):
		mods = mm.call("get_mods")
		if _restart_note != null and mm.has_method("needs_restart"):
			_restart_note.visible = bool(mm.call("needs_restart"))

	if mods.is_empty():
		var empty := Label.new()
		empty.text = "No mods discovered in user://mods/. Click 'Open Mods Folder' to add mods."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.modulate = Color(0.72, 0.78, 0.86)
		_list_box.add_child(empty)
		return

	for i in range(mods.size()):
		var info: Dictionary = mods[i]
		var mid := str(info.get("id", ""))
		var row_panel := PanelContainer.new()
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(0.09, 0.13, 0.20, 0.90)
		rs.border_color = Color(0.20, 0.82, 1.0, 0.35) if bool(info.get("enabled", false)) else Color(0.32, 0.36, 0.42, 0.45)
		rs.set_border_width_all(1)
		rs.set_corner_radius_all(5)
		rs.set_content_margin_all(10)
		row_panel.add_theme_stylebox_override("panel", rs)
		_list_box.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_panel.add_child(row)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_col)

		var title := Label.new()
		title.text = "%s  v%s  by %s  [%s]" % [
			str(info.get("name", mid)),
			str(info.get("version", "0.1.0")),
			str(info.get("author", "Unknown")),
			str(info.get("type", "folder")).to_upper(),
		]
		title.add_theme_font_size_override("font_size", 15)
		title.modulate = Color(0.95, 0.98, 1.0) if bool(info.get("enabled", false)) else Color(0.62, 0.68, 0.74)
		text_col.add_child(title)

		var desc := Label.new()
		desc.text = str(info.get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.modulate = Color(0.72, 0.80, 0.88)
		text_col.add_child(desc)

		var up_btn := Button.new()
		up_btn.text = "▲"
		up_btn.disabled = (i == 0)
		up_btn.custom_minimum_size = Vector2(36.0, 32.0)
		up_btn.pressed.connect(func() -> void:
			if mm != null and mm.has_method("move_mod"):
				mm.call("move_mod", mid, -1)
			_refresh()
		)
		row.add_child(up_btn)

		var dn_btn := Button.new()
		dn_btn.text = "▼"
		dn_btn.disabled = (i == mods.size() - 1)
		dn_btn.custom_minimum_size = Vector2(36.0, 32.0)
		dn_btn.pressed.connect(func() -> void:
			if mm != null and mm.has_method("move_mod"):
				mm.call("move_mod", mid, 1)
			_refresh()
		)
		row.add_child(dn_btn)

		var toggle_btn := CheckButton.new()
		toggle_btn.button_pressed = bool(info.get("enabled", false))
		toggle_btn.text = "ON" if toggle_btn.button_pressed else "OFF"
		toggle_btn.toggled.connect(func(pressed: bool) -> void:
			if mm != null and mm.has_method("set_mod_enabled"):
				mm.call("set_mod_enabled", mid, pressed)
			toggle_btn.text = "ON" if pressed else "OFF"
			if _restart_note != null and mm != null and mm.has_method("needs_restart"):
				_restart_note.visible = bool(mm.call("needs_restart"))
			_refresh()
		)
		row.add_child(toggle_btn)
