class_name PauseMenu
extends CanvasLayer

## In-game Pause Menu toggled by Esc.

signal resumed()
signal main_menu_requested()

const SettingsMenuScript = preload("res://core/ui/settings_menu.gd")
const ModManagerUIScript = preload("res://core/ui/mod_manager_ui.gd")
const MAIN_MENU_SCENE_PATH: String = "res://core/ui/main_menu.tscn"

var _settings: CanvasLayer = null
var _mod_ui: CanvasLayer = null
var _status_lbl: Label = null
var _music_btn: Button = null


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = SettingsMenuScript.new()
	_settings.name = "SettingsMenu"
	add_child(_settings)
	_mod_ui = ModManagerUIScript.new()
	_mod_ui.name = "ModManagerUI"
	add_child(_mod_ui)
	_build_ui()
	visible = false


func is_settings_open() -> bool:
	return (_settings != null and _settings.visible) or (_mod_ui != null and _mod_ui.visible)


func open_pause() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_music_button()
	if _status_lbl:
		_status_lbl.text = ""


func close_pause() -> void:
	if _settings != null and _settings.visible:
		_settings.close_panel()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resumed.emit()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.02, 0.04, 0.68)
	root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -210.0
	panel.offset_right = 210.0
	panel.offset_top = -215.0
	panel.offset_bottom = 215.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.18, 0.85, 1.0, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(0.22, 0.90, 1.0)
	vbox.add_child(title)

	var resume_btn := _make_btn("Resume", close_pause)
	vbox.add_child(resume_btn)

	var save_btn := _make_btn("Save Game", _on_save_game)
	vbox.add_child(save_btn)

	_music_btn = _make_btn("Mute Music", _on_toggle_music)
	vbox.add_child(_music_btn)
	_refresh_music_button()

	var settings_btn := _make_btn("Settings", func() -> void:
		if _settings:
			_settings.open_panel()
	)
	vbox.add_child(settings_btn)

	var mods_btn := _make_btn("Mods", func() -> void:
		if _mod_ui:
			_mod_ui.open_panel()
	)
	vbox.add_child(mods_btn)

	var menu_btn := _make_btn("Return to Main Menu", _on_main_menu)
	vbox.add_child(menu_btn)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.modulate = Color(0.35, 1.0, 0.55)
	_status_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_status_lbl)


func _make_btn(label: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(0, 42)
	btn.pressed.connect(callback)
	return btn


func _on_toggle_music() -> void:
	if AudioManager != null and AudioManager.has_method("toggle_music_mute"):
		var muted := bool(AudioManager.toggle_music_mute())
		_refresh_music_button()
		if _status_lbl:
			_status_lbl.text = "Music: MUTED" if muted else "Music: ON"


func _refresh_music_button() -> void:
	if _music_btn == null:
		return
	var muted := false
	if AudioManager != null and AudioManager.has_method("is_music_muted"):
		muted = bool(AudioManager.is_music_muted())
	_music_btn.text = "Unmute Music (F8)" if muted else "Mute Music (F8)"


func _on_save_game() -> void:
	var ok := false
	if SaveManager != null and SaveManager.has_method("save_profile"):
		ok = bool(SaveManager.save_profile())
	if _status_lbl:
		_status_lbl.text = "Game saved." if ok else "Save failed."


func _on_main_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main_menu_requested.emit()
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
