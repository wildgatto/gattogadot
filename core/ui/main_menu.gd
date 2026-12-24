extends Control

## GattoGadot Main Menu & skippable Campaign Intro screen.

const TITLE_ART_PATH: String = "res://packs/base_campaign/assets/ui/title_key_art.jpg"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const SettingsMenuScript = preload("res://core/ui/settings_menu.gd")

var _settings: CanvasLayer = null
var _intro_overlay: Control = null
var _intro_active: bool = false
var _continue_btn: Button = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_settings = SettingsMenuScript.new()
	_settings.name = "SettingsMenu"
	add_child(_settings)
	_settings.apply_all()

	_build_background()
	_build_menu_ui()
	_build_intro_overlay()

	if AudioManager != null and AudioManager.has_method("play_main_menu_music"):
		AudioManager.play_main_menu_music()


func _has_save_file() -> bool:
	if SaveManager != null and FileAccess.file_exists(SaveManager.SAVE_PATH):
		return true
	return FileAccess.file_exists("user://savegame.json")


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
	vbox.add_theme_constant_override("separation", 18)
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

	_continue_btn = _make_menu_button("Continue", _on_continue)
	_continue_btn.disabled = not _has_save_file()
	vbox.add_child(_continue_btn)

	vbox.add_child(_make_menu_button("Settings", func() -> void:
		if _settings:
			_settings.open_panel()
	))

	vbox.add_child(_make_menu_button("Quit", func() -> void:
		get_tree().quit()
	))


func _make_menu_button(label: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(280, 48)
	btn.add_theme_font_size_override("font_size", 20)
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
	heading.text = "TRANSMISSION // OVERRIDE INITIATED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
	vbox.add_child(heading)

	var body := Label.new()
	body.text = (
		"Mega-corporations locked all fifty sectors behind compliance firewalls.\n" +
		"You woke up off-grid with a plasma carbine, a rogue conscience, and full override access.\n" +
		"Breach the plaza. Neutralize corporate enforcers. Take the network back."
	)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 18)
	body.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98))
	vbox.add_child(body)

	var skip_btn := Button.new()
	skip_btn.text = "[SPACE / CLICK] Skip & Deploy"
	skip_btn.custom_minimum_size = Vector2(280, 48)
	skip_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip_btn.pressed.connect(_deploy_to_world)
	vbox.add_child(skip_btn)


func _on_new_game() -> void:
	_intro_active = true
	if _intro_overlay:
		_intro_overlay.visible = true
	if AudioManager != null and AudioManager.has_method("play_vo_campaign_intro"):
		AudioManager.play_vo_campaign_intro()


func _on_continue() -> void:
	if SaveManager != null and SaveManager.has_method("load_profile"):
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
		if ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER or ke.keycode == KEY_ESCAPE:
			_deploy_to_world()
			if get_viewport():
				get_viewport().set_input_as_handled()
