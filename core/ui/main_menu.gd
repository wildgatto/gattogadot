extends Control

## GattoGadot Main Menu & skippable Campaign Intro screen.

const TITLE_ART_PATH: String = "res://packs/base_campaign/assets/ui/title_key_art.jpg"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const SettingsMenuScript = preload("res://core/ui/settings_menu.gd")
const ModManagerUIScript = preload("res://core/ui/mod_manager_ui.gd")
const SaveLoadPanelScript = preload("res://core/ui/save_load_panel.gd")

var _settings: CanvasLayer = null
var _mod_ui: CanvasLayer = null
var _save_load_panel: CanvasLayer = null
var _intro_overlay: Control = null
var _intro_active: bool = false
var _continue_btn: Button = null
var _load_btn: Button = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_settings = SettingsMenuScript.new()
	_settings.name = "SettingsMenu"
	add_child(_settings)
	_settings.apply_all()

	_mod_ui = ModManagerUIScript.new()
	_mod_ui.name = "ModManagerUI"
	add_child(_mod_ui)

	_save_load_panel = SaveLoadPanelScript.new()
	_save_load_panel.name = "SaveLoadPanel"
	_save_load_panel.connect("slot_load_requested", _on_load_slot_selected)
	_save_load_panel.connect("slot_deleted", func(_sid: String) -> void: _refresh_save_buttons())
	add_child(_save_load_panel)

	_build_background()
	_build_menu_ui()
	_build_intro_overlay()

	if AudioManager != null and AudioManager.has_method("play_main_menu_music"):
		AudioManager.play_main_menu_music()


func _has_save_file() -> bool:
	if SaveManager != null:
		if SaveManager.has_method("has_any_save") and bool(SaveManager.call("has_any_save")):
			return true
		if FileAccess.file_exists(SaveManager.SAVE_PATH):
			return true
	return FileAccess.file_exists("user://savegame.json")


func _refresh_save_buttons() -> void:
	var has_save := _has_save_file()
	if _continue_btn != null:
		_continue_btn.disabled = not has_save
	if _load_btn != null:
		_load_btn.disabled = not has_save


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 1.0)
	add_child(bg)

	if ResourceLoader.exists(TITLE_ART_PATH):
		var tex := ResourceLoader.load(TITLE_ART_PATH) as Texture2D
		if tex != null:
			var tr := TextureRect.new()
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			add_child(tr)

	# Dark readable gradient overlay
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.02, 0.04, 0.08, 0.88), Color(0.02, 0.04, 0.08, 0.42), Color(0.02, 0.04, 0.08, 0.25)])
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	var overlay := TextureRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.texture = gtex
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)


func _build_menu_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	vbox.custom_minimum_size = Vector2(360, 0)
	vbox.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "GATTOGADOT"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.20, 0.32, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "ROGUE AI // 50-STATE REBELLION"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
	vbox.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	vbox.add_child(spacer)

	vbox.add_child(_make_menu_button("New Game", _on_new_game))

	vbox.add_child(_make_menu_button("Boot Camp Tutorial", _start_tutorial))

	_continue_btn = _make_menu_button("Continue", _on_continue)
	vbox.add_child(_continue_btn)

	_load_btn = _make_menu_button("Load Game", func() -> void:
		if _save_load_panel != null and _save_load_panel.has_method("open_panel"):
			_save_load_panel.call("open_panel", "load")
	)
	vbox.add_child(_load_btn)
	_refresh_save_buttons()

	vbox.add_child(_make_menu_button("Return to Scrapyard Garage", _on_scrapyard_garage))

	vbox.add_child(_make_menu_button("Harvester Gauntlet", _on_harvester_gauntlet))

	vbox.add_child(_make_menu_button("Settings", func() -> void:
		if _settings:
			_settings.open_panel()
	))

	vbox.add_child(_make_menu_button("Mods", func() -> void:
		if _mod_ui:
			_mod_ui.open_panel()
	))

	vbox.add_child(_make_menu_button("Quit", func() -> void:
		get_tree().quit()
	))


func _make_menu_button(label: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(310, 44)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(callback)
	return btn


func _build_intro_overlay() -> void:
	_intro_overlay = Control.new()
	_intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro_overlay.visible = false
	add_child(_intro_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.06, 0.94)
	_intro_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(680, 0)
	vbox.add_theme_constant_override("separation", 20)
	center.add_child(vbox)

	var heading := Label.new()
	heading.text = "DEPLOYMENT BRIEFING // 50-STATE REBELLION"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
	vbox.add_child(heading)

	var body := Label.new()
	body.text = (
		"All 50 US states are locked under the control of OmniSynergy Dynamics, VektorCore, NullForge,\n" +
		"and the Evil AI Harvesters. You woke up off-grid with a plasma carbine, rogue override access,\n" +
		"and a mission to liberate every state—one sector at a time."
	)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 18)
	body.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98))
	vbox.add_child(body)

	var btn_row := VBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(btn_row)

	var tut_btn := Button.new()
	tut_btn.text = "Start Boot Camp Tutorial  (Recommended)"
	tut_btn.custom_minimum_size = Vector2(360, 50)
	tut_btn.add_theme_font_size_override("font_size", 18)
	tut_btn.pressed.connect(_start_tutorial)
	btn_row.add_child(tut_btn)

	var skip_btn := Button.new()
	skip_btn.text = "Skip Tutorial — Choose Starting State"
	skip_btn.custom_minimum_size = Vector2(360, 46)
	skip_btn.add_theme_font_size_override("font_size", 16)
	skip_btn.pressed.connect(_skip_to_state_selector)
	btn_row.add_child(skip_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Menu"
	back_btn.custom_minimum_size = Vector2(200, 36)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_close_intro_overlay)
	btn_row.add_child(back_btn)


func _on_new_game() -> void:
	_intro_active = false
	if _intro_overlay:
		_intro_overlay.visible = false
	if SaveManager != null:
		SaveManager.pending_restore_player_state = {}
		SaveManager.pending_starting_hub_id = ""
		SaveManager.pending_start_mode = "war_room"
	_deploy_to_world()


func _close_intro_overlay() -> void:
	_intro_active = false
	if _intro_overlay:
		_intro_overlay.visible = false


func _start_tutorial() -> void:
	if SaveManager != null:
		SaveManager.pending_restore_player_state = {}
		SaveManager.pending_start_mode = "tutorial"
		SaveManager.pending_starting_hub_id = "nyc_spire"
	_deploy_to_world()


func _skip_to_state_selector() -> void:
	if SaveManager != null:
		SaveManager.pending_restore_player_state = {}
		SaveManager.pending_start_mode = "war_room"
		SaveManager.pending_starting_hub_id = ""
	_deploy_to_world()


func _on_continue() -> void:
	if SaveManager != null:
		SaveManager.pending_start_mode = "resume"
		SaveManager.pending_starting_hub_id = ""
		var loaded := false
		if SaveManager.has_method("load_latest_save"):
			loaded = bool(SaveManager.call("load_latest_save"))
		if not loaded and SaveManager.has_method("load_profile"):
			SaveManager.load_profile()
	_deploy_to_world()


func _on_load_slot_selected(slot_id: String) -> void:
	if SaveManager == null or not SaveManager.has_method("load_from_slot"):
		return
	if bool(SaveManager.call("load_from_slot", slot_id)):
		SaveManager.pending_start_mode = "resume"
		SaveManager.pending_starting_hub_id = ""
		if _save_load_panel != null and _save_load_panel.has_method("close_panel"):
			_save_load_panel.call("close_panel")
		_deploy_to_world()


func _on_scrapyard_garage() -> void:
	if SaveManager != null:
		SaveManager.pending_start_mode = "scrapyard_hub"
		SaveManager.pending_starting_hub_id = ""
		if SaveManager.has_method("load_profile"):
			SaveManager.load_profile()
	_deploy_to_world()


func _on_harvester_gauntlet() -> void:
	if SaveManager != null:
		SaveManager.pending_start_mode = "harvester_gauntlet"
		SaveManager.pending_starting_hub_id = ""
		if SaveManager.has_method("load_profile"):
			SaveManager.load_profile()
	_deploy_to_world()


func _deploy_to_world() -> void:
	_intro_active = false
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if not _intro_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			_close_intro_overlay()
			if get_viewport():
				get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER:
			_start_tutorial()
			if get_viewport():
				get_viewport().set_input_as_handled()
