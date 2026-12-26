class_name SaveLoadPanel
extends CanvasLayer

## Reusable multi-slot Save / Load modal shared by MainMenu and PauseMenu.
## Displays Quick Save, Auto Save, and manual Slots 1-5 with location, timestamp, and stats.

signal slot_load_requested(slot_id: String)
signal slot_saved(slot_id: String, label: String)
signal slot_deleted(slot_id: String)
signal closed()

const TOTAL_STATES: int = 50
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const TOTAL_PRESIDENTS: int = 45

var _mode: String = "load" # "load" | "save"
var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _slots_box: VBoxContainer = null
var _status_lbl: Label = null
var _confirm_overlay: Control = null
var _confirm_text_lbl: Label = null
var _pending_action: String = "" # "overwrite" | "delete"
var _pending_slot_id: String = ""
var _pending_slot_label: String = ""


func _ready() -> void:
	layer = 46
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func open_panel(mode: String = "load") -> void:
	_mode = "save" if mode.to_lower() == "save" else "load"
	_close_confirm()
	if _status_lbl != null:
		_status_lbl.text = ""
	if _title_lbl != null:
		_title_lbl.text = "SAVE GAME" if _mode == "save" else "LOAD GAME"
	if _subtitle_lbl != null:
		_subtitle_lbl.text = (
			"Choose a slot to save your exact location, stats, and progression."
			if _mode == "save"
			else "Select a save slot to resume at its exact saved hub and coordinates."
		)
	refresh_slots()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GamepadInputManagerScript.focus_first_visible_control(self)
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_panel() -> void:
	_close_confirm()
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		if _confirm_overlay != null and _confirm_overlay.visible:
			_close_confirm()
		else:
			close_panel()
		if get_viewport():
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.06, 0.84)
	root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -410.0
	panel.offset_right = 410.0
	panel.offset_top = -310.0
	panel.offset_bottom = 310.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.13, 0.98)
	sb.border_color = Color(0.18, 0.85, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 2)
	header.add_child(title_stack)

	_title_lbl = Label.new()
	_title_lbl.text = "LOAD GAME"
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(0.22, 0.92, 1.0))
	title_stack.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.add_theme_font_size_override("font_size", 13)
	_subtitle_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
	title_stack.add_child(_subtitle_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(96.0, 36.0)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_slots_box)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.62))
	vbox.add_child(_status_lbl)

	_build_confirm_overlay(root)


func _build_confirm_overlay(parent: Control) -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.visible = false
	parent.add_child(_confirm_overlay)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.0, 0.0, 0.0, 0.58)
	_confirm_overlay.add_child(shade)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -210.0
	card.offset_right = 210.0
	card.offset_top = -82.0
	card.offset_bottom = 82.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.11, 0.17, 0.99)
	sb.border_color = Color(1.0, 0.72, 0.22, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", sb)
	_confirm_overlay.add_child(card)

	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 14)
	card.add_child(cv)

	_confirm_text_lbl = Label.new()
	_confirm_text_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text_lbl.add_theme_font_size_override("font_size", 16)
	_confirm_text_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	cv.add_child(_confirm_text_lbl)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	cv.add_child(row)

	var yes_btn := Button.new()
	yes_btn.text = "Confirm"
	yes_btn.custom_minimum_size = Vector2(120.0, 36.0)
	yes_btn.modulate = Color(1.0, 0.80, 0.30)
	yes_btn.pressed.connect(_on_confirm_accepted)
	row.add_child(yes_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120.0, 36.0)
	cancel_btn.pressed.connect(_close_confirm)
	row.add_child(cancel_btn)


func _open_confirm(action: String, slot_id: String, slot_label: String, prompt_text: String) -> void:
	_pending_action = action
	_pending_slot_id = slot_id
	_pending_slot_label = slot_label
	if _confirm_text_lbl != null:
		_confirm_text_lbl.text = prompt_text
	if _confirm_overlay != null:
		_confirm_overlay.visible = true


func _close_confirm() -> void:
	_pending_action = ""
	_pending_slot_id = ""
	_pending_slot_label = ""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false


func _on_confirm_accepted() -> void:
	var action := _pending_action
	var slot_id := _pending_slot_id
	var slot_label := _pending_slot_label
	_close_confirm()
	if action == "overwrite":
		_perform_save(slot_id, slot_label)
	elif action == "delete":
		_perform_delete(slot_id, slot_label)


func refresh_slots() -> void:
	if _slots_box == null:
		return
	for child in _slots_box.get_children():
		_slots_box.remove_child(child)
		child.queue_free()

	var sm := get_node_or_null("/root/SaveManager")
	var slots: Array = []
	if sm != null and sm.has_method("list_save_slots"):
		slots = sm.call("list_save_slots") as Array

	var latest_slot := ""
	if sm != null and sm.has_method("get_latest_save_slot"):
		latest_slot = str(sm.call("get_latest_save_slot"))

	for entry_v in slots:
		if not (entry_v is Dictionary):
			continue
		var entry := entry_v as Dictionary
		_slots_box.add_child(_build_slot_row(entry, str(entry.get("slot_id", "")) == latest_slot))


func _build_slot_row(meta: Dictionary, is_latest: bool) -> PanelContainer:
	var slot_id := str(meta.get("slot_id", ""))
	var exists := bool(meta.get("exists", false))
	var slot_label := str(meta.get("label", slot_id))
	var state_name := str(meta.get("state_name", "Empty Slot"))
	var formatted_time := str(meta.get("formatted_time", "--"))
	var level := int(meta.get("level", 1))
	var states_lib := int(meta.get("states_liberated", 0))
	var pres := int(meta.get("presidents_unlocked", 0))
	var scrap := int(meta.get("scrap_parts", 0))

	var row_panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.13, 0.21, 0.96) if exists else Color(0.05, 0.08, 0.13, 0.72)
	if slot_id == "quicksave":
		sb.border_color = Color(0.28, 0.92, 1.0, 0.85 if exists else 0.35)
	elif slot_id == "autosave":
		sb.border_color = Color(1.0, 0.76, 0.24, 0.85 if exists else 0.35)
	else:
		sb.border_color = Color(0.32, 0.65, 0.86, 0.68 if exists else 0.28)
	sb.set_border_width_all(2 if is_latest and exists else 1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	row_panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	row_panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	hbox.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 10)
	info.add_child(top_line)

	var title_lbl := Label.new()
	title_lbl.text = slot_label
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0) if exists else Color(0.58, 0.66, 0.76))
	top_line.add_child(title_lbl)

	if is_latest and exists:
		var badge := Label.new()
		badge.text = "[LATEST]"
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", Color(0.32, 1.0, 0.62))
		top_line.add_child(badge)

	var time_spacer := Control.new()
	time_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(time_spacer)

	var time_lbl := Label.new()
	time_lbl.text = formatted_time if exists else "Empty"
	time_lbl.add_theme_font_size_override("font_size", 12)
	time_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.92))
	top_line.add_child(time_lbl)

	var loc_lbl := Label.new()
	if exists:
		loc_lbl.text = "%s  —  Lv.%d  |  States: %d/%d  |  Cyber-Presidents: %d/%d  |  Scrap: %d" % [
			state_name,
			level,
			states_lib,
			TOTAL_STATES,
			pres,
			TOTAL_PRESIDENTS,
			scrap,
		]
		loc_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 0.98))
	else:
		loc_lbl.text = "No save data in this slot."
		loc_lbl.add_theme_color_override("font_color", Color(0.46, 0.54, 0.64))
	loc_lbl.add_theme_font_size_override("font_size", 13)
	info.add_child(loc_lbl)

	var btn_box := HBoxContainer.new()
	btn_box.alignment = BoxContainer.ALIGNMENT_END
	btn_box.add_theme_constant_override("separation", 8)
	hbox.add_child(btn_box)

	if _mode == "save":
		var save_btn := Button.new()
		save_btn.custom_minimum_size = Vector2(108.0, 36.0)
		if slot_id == "autosave":
			save_btn.text = "Auto Only"
			save_btn.disabled = true
		else:
			save_btn.text = "Overwrite" if exists else "Save Here"
			save_btn.pressed.connect(func() -> void:
				if exists:
					_open_confirm("overwrite", slot_id, slot_label, "Overwrite %s (%s)?" % [slot_label, state_name])
				else:
					_perform_save(slot_id, slot_label)
			)
		btn_box.add_child(save_btn)
	else:
		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.custom_minimum_size = Vector2(88.0, 36.0)
		load_btn.disabled = not exists
		load_btn.pressed.connect(func() -> void:
			slot_load_requested.emit(slot_id)
		)
		btn_box.add_child(load_btn)

		var del_btn := Button.new()
		del_btn.text = "Delete"
		del_btn.custom_minimum_size = Vector2(78.0, 36.0)
		del_btn.disabled = not exists
		del_btn.modulate = Color(1.0, 0.62, 0.62) if exists else Color(0.6, 0.6, 0.6)
		del_btn.pressed.connect(func() -> void:
			_open_confirm("delete", slot_id, slot_label, "Delete %s (%s)?" % [slot_label, state_name])
		)
		btn_box.add_child(del_btn)

	return row_panel


func _perform_save(slot_id: String, slot_label: String) -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("save_to_slot"):
		return
	var ok := bool(sm.call("save_to_slot", slot_id, slot_label))
	if _status_lbl != null:
		if ok:
			_status_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.62))
			_status_lbl.text = "Saved to %s." % slot_label
		else:
			_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
			_status_lbl.text = "Failed to save to %s." % slot_label
	refresh_slots()
	if ok:
		slot_saved.emit(slot_id, slot_label)


func _perform_delete(slot_id: String, slot_label: String) -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("delete_slot"):
		return
	var ok := bool(sm.call("delete_slot", slot_id))
	if _status_lbl != null:
		if ok:
			_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
			_status_lbl.text = "Deleted %s." % slot_label
		else:
			_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
			_status_lbl.text = "Could not delete %s." % slot_label
	refresh_slots()
	if ok:
		slot_deleted.emit(slot_id)
