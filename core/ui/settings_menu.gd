class_name SettingsMenu
extends CanvasLayer

## Shared Settings panel usable from both Main Menu and in-game Pause Menu.
## Applies Graphics Preset, Display Mode, Audio Bus volumes, and Mouse Sensitivity.

signal closed()

const SETTINGS_PATH: String = "user://settings.cfg"
const VideoCutscenePlayerScript = preload("res://core/cutscenes/video_cutscene_player.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const GlbModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StateRoadAndPlazaBuilderScript = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const StateBiomeScatterBuilderScript = preload("res://core/world/builders/state_biome_scatter_builder.gd")

var graphics_preset: String = "high"  # "high" | "laptop_low"
var display_mode: int = 0  # 0=Windowed, 1=Borderless, 2=Fullscreen
var master_vol: float = 0.85
var music_enabled: bool = true
var music_vol: float = 0.70
var sfx_vol: float = 0.85
var voice_vol: float = 0.90
var mouse_sensitivity: float = 0.0025
var gamepad_sensitivity: float = 2.6
var gamepad_invert_y: bool = false
var gamepad_aim_assist: bool = true
var unlock_all_sidekicks_sandbox: bool = false
var chaos_events_enabled: bool = true
var big_head_mode: bool = false
var ollama_banter_enabled: bool = false
var ollama_endpoint: String = "http://localhost:11434"
var ollama_model: String = "gemma4:12b"
var gatto_feed_ticker_enabled: bool = true
var time_of_day_mode: String = "dynamic"  # "dynamic" | "daylight" | "golden_sunset" | "neon_night"
var dynamic_weather_enabled: bool = true

var _root: Control = null
var _preset_btn: OptionButton = null
var _display_btn: OptionButton = null
var _time_mode_btn: OptionButton = null
var _weather_cb: CheckBox = null
var _master_slider: HSlider = null
var _music_enabled_cb: CheckBox = null
var _music_slider: HSlider = null
var _sfx_slider: HSlider = null
var _voice_slider: HSlider = null
var _sens_slider: HSlider = null
var _sens_val_lbl: Label = null
var _pad_sens_slider: HSlider = null
var _pad_sens_val_lbl: Label = null
var _pad_invert_y_cb: CheckBox = null
var _pad_aim_assist_cb: CheckBox = null
var _sandbox_sidekicks_cb: CheckBox = null
var _chaos_events_cb: CheckBox = null
var _big_head_cb: CheckBox = null
var _ollama_cb: CheckBox = null
var _ollama_endpoint_edit: LineEdit = null
var _ollama_model_edit: LineEdit = null
var _gatto_ticker_cb: CheckBox = null
var _gallery_list: VBoxContainer = null
var _display_mode_changed: bool = false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_build_ui()
	visible = false


func open_panel() -> void:
	load_settings()
	_sync_widgets()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if GamepadInputManagerScript.is_gamepad_active() and _preset_btn != null:
		_preset_btn.grab_focus()


func close_panel() -> void:
	save_settings()
	visible = false
	var toggled_display := _display_mode_changed
	_display_mode_changed = false
	closed.emit()
	if toggled_display and get_tree() != null:
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("_recapture_mouse_if_gameplay"):
			scene.call_deferred("_recapture_mouse_if_gameplay")


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		if get_viewport():
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.04, 0.07, 0.78)
	_root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -360.0
	panel.offset_right = 360.0
	panel.offset_top = -270.0
	panel.offset_bottom = 270.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.18, 0.85, 1.0, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color(0.22, 0.90, 1.0)
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# Graphics preset
	var preset_row := _make_row("Graphics Preset")
	_preset_btn = OptionButton.new()
	_preset_btn.add_item("High (RX 7800 XT)", 0)
	_preset_btn.add_item("Laptop Low", 1)
	_preset_btn.custom_minimum_size = Vector2(220, 0)
	_preset_btn.item_selected.connect(func(idx: int) -> void:
		graphics_preset = "high" if idx == 0 else "laptop_low"
		apply_graphics_preset()
	)
	preset_row.add_child(_preset_btn)
	body.add_child(preset_row)

	# Display mode
	var disp_row := _make_row("Display Mode")
	_display_btn = OptionButton.new()
	_display_btn.add_item("Windowed", 0)
	_display_btn.add_item("Borderless", 1)
	_display_btn.add_item("Fullscreen", 2)
	_display_btn.custom_minimum_size = Vector2(220, 0)
	_display_btn.item_selected.connect(func(idx: int) -> void:
		display_mode = idx
		apply_display_mode()
	)
	disp_row.add_child(_display_btn)
	body.add_child(disp_row)

	# Time of Day mode
	var tod_row := _make_row("Time of Day")
	_time_mode_btn = OptionButton.new()
	_time_mode_btn.add_item("Dynamic Cycle", 0)
	_time_mode_btn.add_item("Daylight", 1)
	_time_mode_btn.add_item("Golden Sunset", 2)
	_time_mode_btn.add_item("Neon Night", 3)
	_time_mode_btn.custom_minimum_size = Vector2(220, 0)
	_time_mode_btn.item_selected.connect(func(idx: int) -> void:
		match idx:
			1:
				time_of_day_mode = "daylight"
			2:
				time_of_day_mode = "golden_sunset"
			3:
				time_of_day_mode = "neon_night"
			_:
				time_of_day_mode = "dynamic"
		apply_atmosphere_settings()
	)
	tod_row.add_child(_time_mode_btn)
	body.add_child(tod_row)

	# Dynamic Weather toggle
	var weather_row := _make_row("Dynamic Weather")
	_weather_cb = CheckBox.new()
	_weather_cb.button_pressed = dynamic_weather_enabled
	_weather_cb.text = "On" if dynamic_weather_enabled else "Off"
	_weather_cb.toggled.connect(func(pressed: bool) -> void:
		dynamic_weather_enabled = pressed
		_weather_cb.text = "On" if pressed else "Off"
		apply_atmosphere_settings()
	)
	weather_row.add_child(_weather_cb)
	body.add_child(weather_row)

	# Audio sliders
	_master_slider = _add_slider_row(body, "Master Volume", 0.0, 1.0, 0.05, master_vol, func(v: float) -> void:
		master_vol = v
		apply_audio_settings()
	)
	var music_toggle_row := _make_row("Music Enabled")
	_music_enabled_cb = CheckBox.new()
	_music_enabled_cb.button_pressed = music_enabled
	_music_enabled_cb.text = "On" if music_enabled else "Muted"
	_music_enabled_cb.toggled.connect(func(pressed: bool) -> void:
		music_enabled = pressed
		_music_enabled_cb.text = "On" if pressed else "Muted"
		apply_audio_settings()
	)
	music_toggle_row.add_child(_music_enabled_cb)
	body.add_child(music_toggle_row)
	_music_slider = _add_slider_row(body, "Music Volume", 0.0, 1.0, 0.05, music_vol, func(v: float) -> void:
		music_vol = v
		apply_audio_settings()
	)
	_sfx_slider = _add_slider_row(body, "SFX Volume", 0.0, 1.0, 0.05, sfx_vol, func(v: float) -> void:
		sfx_vol = v
		apply_audio_settings()
	)
	_voice_slider = _add_slider_row(body, "Voice Volume", 0.0, 1.0, 0.05, voice_vol, func(v: float) -> void:
		voice_vol = v
		apply_audio_settings()
	)

	# Mouse sensitivity
	var sens_row := _make_row("Mouse Sensitivity")
	var sens_box := HBoxContainer.new()
	sens_box.add_theme_constant_override("separation", 8)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.0005
	_sens_slider.max_value = 0.0080
	_sens_slider.step = 0.0001
	_sens_slider.value = mouse_sensitivity
	_sens_slider.custom_minimum_size = Vector2(160, 0)
	_sens_val_lbl = Label.new()
	_sens_val_lbl.custom_minimum_size = Vector2(52, 0)
	_sens_slider.value_changed.connect(func(v: float) -> void:
		mouse_sensitivity = v
		if _sens_val_lbl:
			_sens_val_lbl.text = "%.4f" % v
		apply_mouse_sensitivity()
	)
	sens_box.add_child(_sens_slider)
	sens_box.add_child(_sens_val_lbl)
	sens_row.add_child(sens_box)
	body.add_child(sens_row)

	# Gamepad / Steam Deck sensitivity
	var pad_sens_row := _make_row("Gamepad Sensitivity")
	var pad_sens_box := HBoxContainer.new()
	pad_sens_box.add_theme_constant_override("separation", 8)
	_pad_sens_slider = HSlider.new()
	_pad_sens_slider.min_value = 0.5
	_pad_sens_slider.max_value = 6.0
	_pad_sens_slider.step = 0.1
	_pad_sens_slider.value = gamepad_sensitivity
	_pad_sens_slider.custom_minimum_size = Vector2(160, 0)
	_pad_sens_val_lbl = Label.new()
	_pad_sens_val_lbl.custom_minimum_size = Vector2(52, 0)
	_pad_sens_slider.value_changed.connect(func(v: float) -> void:
		gamepad_sensitivity = v
		if _pad_sens_val_lbl:
			_pad_sens_val_lbl.text = "%.1f" % v
		apply_gamepad_settings()
	)
	pad_sens_box.add_child(_pad_sens_slider)
	pad_sens_box.add_child(_pad_sens_val_lbl)
	pad_sens_row.add_child(pad_sens_box)
	body.add_child(pad_sens_row)

	var pad_inv_row := _make_row("Invert Y-Axis (Gamepad)")
	_pad_invert_y_cb = CheckBox.new()
	_pad_invert_y_cb.button_pressed = gamepad_invert_y
	_pad_invert_y_cb.text = "On" if gamepad_invert_y else "Off"
	_pad_invert_y_cb.toggled.connect(func(pressed: bool) -> void:
		gamepad_invert_y = pressed
		_pad_invert_y_cb.text = "On" if pressed else "Off"
		apply_gamepad_settings()
	)
	pad_inv_row.add_child(_pad_invert_y_cb)
	body.add_child(pad_inv_row)

	var pad_aa_row := _make_row("Gamepad Aim Assist")
	_pad_aim_assist_cb = CheckBox.new()
	_pad_aim_assist_cb.button_pressed = gamepad_aim_assist
	_pad_aim_assist_cb.text = "On" if gamepad_aim_assist else "Off"
	_pad_aim_assist_cb.toggled.connect(func(pressed: bool) -> void:
		gamepad_aim_assist = pressed
		_pad_aim_assist_cb.text = "On" if pressed else "Off"
		apply_gamepad_settings()
	)
	pad_aa_row.add_child(_pad_aim_assist_cb)
	body.add_child(pad_aa_row)

	# Sandbox unlock toggle
	var sandbox_row := _make_row("Unlock All Sidekicks (Sandbox)")
	_sandbox_sidekicks_cb = CheckBox.new()
	_sandbox_sidekicks_cb.button_pressed = unlock_all_sidekicks_sandbox
	_sandbox_sidekicks_cb.text = "Enabled" if unlock_all_sidekicks_sandbox else "Off"
	_sandbox_sidekicks_cb.toggled.connect(func(pressed: bool) -> void:
		unlock_all_sidekicks_sandbox = pressed
		_sandbox_sidekicks_cb.text = "Enabled" if pressed else "Off"
		apply_sandbox_settings()
	)
	sandbox_row.add_child(_sandbox_sidekicks_cb)
	body.add_child(sandbox_row)

	# Chaos & Fun Mutator toggles
	var chaos_row := _make_row("Chaos Events (Pop-Up Ads / Mimics / Piñata)")
	_chaos_events_cb = CheckBox.new()
	_chaos_events_cb.button_pressed = chaos_events_enabled
	_chaos_events_cb.text = "On" if chaos_events_enabled else "Off"
	_chaos_events_cb.toggled.connect(func(pressed: bool) -> void:
		chaos_events_enabled = pressed
		_chaos_events_cb.text = "On" if pressed else "Off"
		apply_chaos_settings()
	)
	chaos_row.add_child(_chaos_events_cb)
	body.add_child(chaos_row)

	var bighead_row := _make_row("Big-Head Mode")
	_big_head_cb = CheckBox.new()
	_big_head_cb.button_pressed = big_head_mode
	_big_head_cb.text = "On" if big_head_mode else "Off"
	_big_head_cb.toggled.connect(func(pressed: bool) -> void:
		big_head_mode = pressed
		_big_head_cb.text = "On" if pressed else "Off"
		apply_chaos_settings()
	)
	bighead_row.add_child(_big_head_cb)
	body.add_child(bighead_row)

	# Optional Local AI Live Banter (Ollama)
	var ollama_row := _make_row("Local AI Live Banter (Ollama)")
	_ollama_cb = CheckBox.new()
	_ollama_cb.button_pressed = ollama_banter_enabled
	_ollama_cb.text = "Enabled" if ollama_banter_enabled else "Off"
	_ollama_cb.toggled.connect(func(pressed: bool) -> void:
		ollama_banter_enabled = pressed
		_ollama_cb.text = "Enabled" if pressed else "Off"
		apply_ai_banter_settings()
	)
	ollama_row.add_child(_ollama_cb)
	body.add_child(ollama_row)

	var ollama_ep_row := _make_row("Ollama Endpoint")
	_ollama_endpoint_edit = LineEdit.new()
	_ollama_endpoint_edit.text = ollama_endpoint
	_ollama_endpoint_edit.placeholder_text = "http://localhost:11434"
	_ollama_endpoint_edit.custom_minimum_size = Vector2(240, 0)
	_ollama_endpoint_edit.text_changed.connect(func(new_text: String) -> void:
		ollama_endpoint = new_text.strip_edges()
		apply_ai_banter_settings()
	)
	ollama_ep_row.add_child(_ollama_endpoint_edit)
	body.add_child(ollama_ep_row)

	var ollama_model_row := _make_row("Ollama Model")
	_ollama_model_edit = LineEdit.new()
	_ollama_model_edit.text = ollama_model
	_ollama_model_edit.placeholder_text = "gemma4:12b"
	_ollama_model_edit.custom_minimum_size = Vector2(240, 0)
	_ollama_model_edit.text_changed.connect(func(new_text: String) -> void:
		ollama_model = new_text.strip_edges()
		apply_ai_banter_settings()
	)
	ollama_model_row.add_child(_ollama_model_edit)
	body.add_child(ollama_model_row)

	var ticker_row := _make_row("GattoFeed Breaking-News Ticker")
	_gatto_ticker_cb = CheckBox.new()
	_gatto_ticker_cb.button_pressed = gatto_feed_ticker_enabled
	_gatto_ticker_cb.text = "On" if gatto_feed_ticker_enabled else "Off"
	_gatto_ticker_cb.toggled.connect(func(pressed: bool) -> void:
		gatto_feed_ticker_enabled = pressed
		_gatto_ticker_cb.text = "On" if pressed else "Off"
		apply_hud_settings()
	)
	ticker_row.add_child(_gatto_ticker_cb)
	body.add_child(ticker_row)

	var replay_row := _make_row("Rogue Boot-Sequence Intro")
	var replay_btn := Button.new()
	replay_btn.text = "Replay Intro"
	replay_btn.custom_minimum_size = Vector2(140, 30)
	replay_btn.pressed.connect(func() -> void:
		close_panel()
		var cd := get_tree().get_first_node_in_group("cutscene_director")
		if cd != null and cd.has_method("play_cold_open"):
			cd.call("play_cold_open", true)
	)
	replay_row.add_child(replay_btn)
	body.add_child(replay_row)

	# Cutscene Gallery
	var gal_sep := HSeparator.new()
	body.add_child(gal_sep)

	var gal_header := Label.new()
	gal_header.text = "CUTSCENE GALLERY"
	gal_header.add_theme_font_size_override("font_size", 16)
	gal_header.modulate = Color(0.24, 0.92, 1.0)
	body.add_child(gal_header)

	var test_100_btn := Button.new()
	test_100_btn.text = "Test Current State 100% Reel"
	test_100_btn.custom_minimum_size = Vector2(0, 32)
	test_100_btn.pressed.connect(func() -> void:
		close_panel()
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("preview_current_state_100_reel"):
			scene.call("preview_current_state_100_reel")
	)
	body.add_child(test_100_btn)

	_gallery_list = VBoxContainer.new()
	_gallery_list.add_theme_constant_override("separation", 4)
	body.add_child(_gallery_list)
	_refresh_cutscene_gallery()

	# Keybind reference
	var sep := HSeparator.new()
	body.add_child(sep)

	var kb_header := Label.new()
	kb_header.text = "KEYBIND REFERENCE"
	kb_header.add_theme_font_size_override("font_size", 16)
	kb_header.modulate = Color(1.0, 0.78, 0.25)
	body.add_child(kb_header)

	var kb_lbl := Label.new()
	kb_lbl.text = (
		"WASD: Move    |    Space: Jump / Glide    |    Shift: Sprint\n" +
		"Left Click: Fire    |    Right Click: Aim / Zoom    |    R: Reload\n" +
		"E: Interact    |    1-4 / Tab: Switch Weapon    |    V: Recon Drone\n" +
		"[ / ]: Pirate Radio (In Vehicle)    |    J: GattoFeed Wire\n" +
		"Shift+J: Air Support    |    F4: Camera View (1P / 3P) | F3: Swap Shoulder\n" +
		"M / N: 50-State Map & Missions    |    I / B: Inventory / Workbench\n" +
		"H: Toggle Controls Help    |    Esc: Pause Menu"
	)
	kb_lbl.add_theme_font_size_override("font_size", 13)
	kb_lbl.modulate = Color(0.84, 0.90, 0.96)
	body.add_child(kb_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	var close_btn := Button.new()
	close_btn.text = "Save & Close"
	close_btn.custom_minimum_size = Vector2(140, 38)
	close_btn.pressed.connect(close_panel)
	btn_row.add_child(close_btn)
	vbox.add_child(btn_row)


func _make_row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	return row


func _add_slider_row(parent: Node, label_text: String, min_v: float, max_v: float, step_v: float, cur_v: float, on_change: Callable) -> HSlider:
	var row := _make_row(label_text)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = cur_v
	slider.custom_minimum_size = Vector2(220, 0)
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	parent.add_child(row)
	return slider


func _sync_widgets() -> void:
	if _preset_btn:
		_preset_btn.selected = 0 if graphics_preset == "high" else 1
	if _display_btn:
		_display_btn.selected = clampi(display_mode, 0, 2)
	if _time_mode_btn:
		match time_of_day_mode:
			"daylight":
				_time_mode_btn.selected = 1
			"golden_sunset":
				_time_mode_btn.selected = 2
			"neon_night":
				_time_mode_btn.selected = 3
			_:
				_time_mode_btn.selected = 0
	if _weather_cb:
		_weather_cb.button_pressed = dynamic_weather_enabled
		_weather_cb.text = "On" if dynamic_weather_enabled else "Off"
	if _master_slider:
		_master_slider.value = master_vol
	if _music_enabled_cb:
		_music_enabled_cb.button_pressed = music_enabled
		_music_enabled_cb.text = "On" if music_enabled else "Muted"
	if _music_slider:
		_music_slider.value = music_vol
	if _sfx_slider:
		_sfx_slider.value = sfx_vol
	if _voice_slider:
		_voice_slider.value = voice_vol
	if _sens_slider:
		_sens_slider.value = mouse_sensitivity
	if _sens_val_lbl:
		_sens_val_lbl.text = "%.4f" % mouse_sensitivity
	if _pad_sens_slider:
		_pad_sens_slider.value = gamepad_sensitivity
	if _pad_sens_val_lbl:
		_pad_sens_val_lbl.text = "%.1f" % gamepad_sensitivity
	if _pad_invert_y_cb:
		_pad_invert_y_cb.button_pressed = gamepad_invert_y
		_pad_invert_y_cb.text = "On" if gamepad_invert_y else "Off"
	if _pad_aim_assist_cb:
		_pad_aim_assist_cb.button_pressed = gamepad_aim_assist
		_pad_aim_assist_cb.text = "On" if gamepad_aim_assist else "Off"
	if _sandbox_sidekicks_cb:
		_sandbox_sidekicks_cb.button_pressed = unlock_all_sidekicks_sandbox
		_sandbox_sidekicks_cb.text = "Enabled" if unlock_all_sidekicks_sandbox else "Off"
	if _chaos_events_cb:
		_chaos_events_cb.button_pressed = chaos_events_enabled
		_chaos_events_cb.text = "On" if chaos_events_enabled else "Off"
	if _big_head_cb:
		_big_head_cb.button_pressed = big_head_mode
		_big_head_cb.text = "On" if big_head_mode else "Off"
	if _ollama_cb:
		_ollama_cb.button_pressed = ollama_banter_enabled
		_ollama_cb.text = "Enabled" if ollama_banter_enabled else "Off"
	if _ollama_endpoint_edit:
		_ollama_endpoint_edit.text = ollama_endpoint
	if _ollama_model_edit:
		_ollama_model_edit.text = ollama_model
	if _gatto_ticker_cb:
		_gatto_ticker_cb.button_pressed = gatto_feed_ticker_enabled
		_gatto_ticker_cb.text = "On" if gatto_feed_ticker_enabled else "Off"
	_refresh_cutscene_gallery()


func _refresh_cutscene_gallery() -> void:
	if _gallery_list == null:
		return
	for ch in _gallery_list.get_children():
		ch.queue_free()
	var videos: Array[String] = VideoCutscenePlayerScript.list_available_videos()
	if videos.is_empty():
		var info := Label.new()
		info.text = "No .ogv videos found in packs/base_campaign/assets/video/ (in-engine flyby & comic fallbacks active)."
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 12)
		info.modulate = Color(0.74, 0.82, 0.90)
		_gallery_list.add_child(info)
		return
	for fname in videos:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = fname
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)
		var pbtn := Button.new()
		pbtn.text = "Play"
		var file_copy := fname
		pbtn.pressed.connect(func() -> void:
			close_panel()
			var vcp := get_tree().get_first_node_in_group("video_cutscene_player")
			if vcp != null and vcp.has_method("play_named_video"):
				vcp.call("play_named_video", file_copy, file_copy.get_basename(), false)
		)
		row.add_child(pbtn)
		_gallery_list.add_child(row)


func apply_all() -> void:
	apply_graphics_preset()
	apply_display_mode()
	apply_audio_settings()
	apply_mouse_sensitivity()
	apply_gamepad_settings()
	apply_sandbox_settings()
	apply_chaos_settings()
	apply_ai_banter_settings()
	apply_hud_settings()
	apply_atmosphere_settings()


func apply_gamepad_settings() -> void:
	GamepadInputManagerScript.apply_settings(gamepad_sensitivity, gamepad_invert_y, gamepad_aim_assist)


func apply_atmosphere_settings() -> void:
	if not is_inside_tree():
		return
	var mgr := get_tree().get_first_node_in_group("atmosphere_weather_manager")
	if mgr == null:
		return
	if mgr.has_method("set_time_mode"):
		mgr.call("set_time_mode", time_of_day_mode)
	if mgr.has_method("set_dynamic_weather_enabled"):
		mgr.call("set_dynamic_weather_enabled", dynamic_weather_enabled)


func apply_hud_settings() -> void:
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("set_gatto_feed_ticker_enabled"):
		hud.call("set_gatto_feed_ticker_enabled", gatto_feed_ticker_enabled)


func apply_ai_banter_settings() -> void:
	if not is_inside_tree():
		return
	var ep := ollama_endpoint.strip_edges()
	if ep.is_empty():
		ep = "http://localhost:11434"
	var mdl := ollama_model.strip_edges()
	if mdl.is_empty():
		mdl = "gemma4:12b"
	var client := get_tree().get_first_node_in_group("ollama_banter_client")
	if client != null and client.has_method("configure"):
		client.call("configure", ollama_banter_enabled, ep, mdl)


func apply_chaos_settings() -> void:
	if not is_inside_tree():
		return
	var chaos_mgr := get_tree().get_first_node_in_group("chaos_events")
	if chaos_mgr != null and chaos_mgr.has_method("set_chaos_enabled"):
		chaos_mgr.call("set_chaos_enabled", chaos_events_enabled)
	var wg := get_tree().get_first_node_in_group("wacky_gadgets")
	if wg != null:
		if wg.has_method("set_chaos_enabled"):
			wg.call("set_chaos_enabled", chaos_events_enabled)
		if wg.has_method("set_big_head_mode"):
			wg.call("set_big_head_mode", big_head_mode)


func apply_sandbox_settings() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_sandbox_unlock_all_enabled"):
		sm.call("set_sandbox_unlock_all_enabled", unlock_all_sidekicks_sandbox)


func apply_graphics_preset() -> void:
	var is_laptop_low := graphics_preset == "laptop_low"
	CombatJuice.set_quality_preset(graphics_preset)
	GlbModelLoaderScript.set_laptop_low_mode(is_laptop_low)
	StateRoadAndPlazaBuilderScript.set_laptop_low_mode(is_laptop_low)
	StateBiomeScatterBuilderScript.set_laptop_low_mode(is_laptop_low)
	if DisplayServer.get_name() == "headless":
		return
	var is_high := graphics_preset == "high"
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = 1.0 if is_high else 0.75
	var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		we.environment.glow_enabled = is_high
		we.environment.ssao_enabled = is_high
		we.environment.volumetric_fog_enabled = is_high
	var sun_node := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
	if sun_node:
		sun_node.shadow_enabled = true
		sun_node.directional_shadow_max_distance = 220.0 if is_high else 95.0
	for water_node in get_tree().get_nodes_in_group("state_water_planes"):
		if water_node is MeshInstance3D:
			var mi := water_node as MeshInstance3D
			if mi.material_override is ShaderMaterial:
				(mi.material_override as ShaderMaterial).set_shader_parameter("reflections_enabled", 1.0 if is_high else 0.0)
	var atm_mgr := get_tree().get_first_node_in_group("atmosphere_weather_manager")
	if atm_mgr != null and atm_mgr.has_method("apply_quality_preset"):
		atm_mgr.call("apply_quality_preset", is_high)


func apply_display_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_display_mode_changed = true
	match display_mode:
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)


func apply_audio_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx != -1:
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(master_vol, 0.001)))
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		if am.has_method("set_music_volume_db"):
			am.call("set_music_volume_db", linear_to_db(maxf(music_vol, 0.001)))
		if am.has_method("set_music_muted"):
			am.call("set_music_muted", not music_enabled)
		if am.has_method("set_voice_volume_db"):
			am.call("set_voice_volume_db", linear_to_db(maxf(voice_vol, 0.001)))


func apply_mouse_sensitivity() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and "mouse_sensitivity" in player:
		player.set("mouse_sensitivity", mouse_sensitivity)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "graphics_preset", graphics_preset)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("audio", "master", master_vol)
	cfg.set_value("audio", "music_enabled", music_enabled)
	cfg.set_value("audio", "music", music_vol)
	cfg.set_value("audio", "sfx", sfx_vol)
	cfg.set_value("audio", "voice", voice_vol)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "gamepad_sensitivity", gamepad_sensitivity)
	cfg.set_value("controls", "gamepad_invert_y", gamepad_invert_y)
	cfg.set_value("controls", "gamepad_aim_assist", gamepad_aim_assist)
	cfg.set_value("sandbox", "unlock_all_sidekicks", unlock_all_sidekicks_sandbox)
	cfg.set_value("chaos", "chaos_events_enabled", chaos_events_enabled)
	cfg.set_value("chaos", "big_head_mode", big_head_mode)
	cfg.set_value("ai", "ollama_banter_enabled", ollama_banter_enabled)
	cfg.set_value("ai", "ollama_endpoint", ollama_endpoint.strip_edges() if not ollama_endpoint.strip_edges().is_empty() else "http://localhost:11434")
	cfg.set_value("ai", "ollama_model", ollama_model.strip_edges() if not ollama_model.strip_edges().is_empty() else "gemma4:12b")
	cfg.set_value("hud", "gatto_feed_ticker_enabled", gatto_feed_ticker_enabled)
	cfg.set_value("atmosphere", "time_of_day_mode", time_of_day_mode)
	cfg.set_value("atmosphere", "dynamic_weather_enabled", dynamic_weather_enabled)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	graphics_preset = str(cfg.get_value("video", "graphics_preset", "high"))
	display_mode = int(cfg.get_value("video", "display_mode", 0))
	master_vol = float(cfg.get_value("audio", "master", 0.85))
	music_enabled = bool(cfg.get_value("audio", "music_enabled", true))
	music_vol = float(cfg.get_value("audio", "music", 0.70))
	sfx_vol = float(cfg.get_value("audio", "sfx", 0.85))
	voice_vol = float(cfg.get_value("audio", "voice", 0.90))
	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", 0.0025))
	gamepad_sensitivity = clampf(float(cfg.get_value("controls", "gamepad_sensitivity", 2.6)), 0.5, 6.0)
	gamepad_invert_y = bool(cfg.get_value("controls", "gamepad_invert_y", false))
	gamepad_aim_assist = bool(cfg.get_value("controls", "gamepad_aim_assist", true))
	apply_gamepad_settings()
	unlock_all_sidekicks_sandbox = bool(cfg.get_value("sandbox", "unlock_all_sidekicks", false))
	chaos_events_enabled = bool(cfg.get_value("chaos", "chaos_events_enabled", true))
	big_head_mode = bool(cfg.get_value("chaos", "big_head_mode", false))
	ollama_banter_enabled = bool(cfg.get_value("ai", "ollama_banter_enabled", false))
	ollama_endpoint = str(cfg.get_value("ai", "ollama_endpoint", "http://localhost:11434"))
	ollama_model = str(cfg.get_value("ai", "ollama_model", "gemma4:12b"))
	gatto_feed_ticker_enabled = bool(cfg.get_value("hud", "gatto_feed_ticker_enabled", true))
	var saved_tod := str(cfg.get_value("atmosphere", "time_of_day_mode", "dynamic")).strip_edges().to_lower()
	time_of_day_mode = saved_tod if saved_tod in ["dynamic", "daylight", "golden_sunset", "neon_night"] else "dynamic"
	dynamic_weather_enabled = bool(cfg.get_value("atmosphere", "dynamic_weather_enabled", true))
	apply_sandbox_settings()
	apply_chaos_settings()
	apply_ai_banter_settings()
	apply_hud_settings()
	apply_atmosphere_settings()
