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
const StylizedMeshFactoryScript = preload("res://core/visuals/stylized_mesh_factory.gd")

const BASE_VIEWPORT_SIZE: Vector2i = Vector2i(1920, 1080)
const PRESET_IDS: Array[String] = ["ultra", "high", "medium", "laptop_low", "custom"]
const RESOLUTION_IDS: Array[String] = [
	"auto",
	"1280x720",
	"1280x800",
	"1600x900",
	"1920x1080",
	"2560x1440",
	"3840x2160",
]
const RESOLUTION_LABELS: Array[String] = [
	"Auto (Native)",
	"1280x720",
	"1280x800",
	"1600x900",
	"1920x1080",
	"2560x1440",
	"3840x2160",
]
const RENDER_SCALE_VALUES: Array[float] = [1.0, 0.85, 0.75, 0.60]
const INK_OUTLINE_IDS: Array[String] = ["sobel", "sobel_hull", "off"]
const SHADOW_MODE_IDS: Array[String] = ["high", "medium", "off"]
const DRAW_DISTANCE_IDS: Array[String] = ["far", "normal", "near"]

var graphics_preset: String = "high"  # "ultra" | "high" | "medium" | "laptop_low" | "custom"
var display_mode: int = 0  # 0=Windowed, 1=Borderless, 2=Fullscreen
var resolution_id: String = "auto"
var vsync_enabled: bool = true
var render_scale: float = 1.0
var ink_outlines_mode: String = "sobel"  # "sobel" | "sobel_hull" | "off"
var shadows_mode: String = "high"  # "high" | "medium" | "off"
var ssao_enabled: bool = true
var sdfgi_enabled: bool = false
var volumetric_fog_enabled: bool = false
var draw_distance_mode: String = "normal"  # "far" | "normal" | "near"
var show_fps_overlay: bool = false
var detected_gpu_name: String = "Unknown"
var detected_gpu_vendor: String = ""
var recommended_preset: String = "laptop_low"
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
var _gpu_info_lbl: Label = null
var _auto_detect_btn: Button = null
var _preset_btn: OptionButton = null
var _display_btn: OptionButton = null
var _resolution_btn: OptionButton = null
var _vsync_cb: CheckBox = null
var _render_scale_btn: OptionButton = null
var _ink_outlines_btn: OptionButton = null
var _shadows_btn: OptionButton = null
var _ssao_cb: CheckBox = null
var _sdfgi_cb: CheckBox = null
var _volumetric_fog_cb: CheckBox = null
var _draw_distance_btn: OptionButton = null
var _fps_overlay_cb: CheckBox = null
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
	add_to_group("settings_menu")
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

	# GPU auto-detection header
	_refresh_detected_gpu_info()
	var gpu_row := HBoxContainer.new()
	gpu_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gpu_row.add_theme_constant_override("separation", 8)
	_gpu_info_lbl = Label.new()
	_gpu_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gpu_info_lbl.add_theme_font_size_override("font_size", 13)
	_gpu_info_lbl.modulate = Color(0.68, 0.90, 1.0)
	_gpu_info_lbl.text = _format_gpu_info_text()
	gpu_row.add_child(_gpu_info_lbl)
	_auto_detect_btn = Button.new()
	_auto_detect_btn.text = "Auto-Detect"
	_auto_detect_btn.focus_mode = Control.FOCUS_ALL
	_auto_detect_btn.custom_minimum_size = Vector2(120, 28)
	_auto_detect_btn.pressed.connect(func() -> void:
		run_gpu_auto_detect(true)
	)
	gpu_row.add_child(_auto_detect_btn)
	body.add_child(gpu_row)

	# Graphics preset
	var preset_row := _make_row("Quality Preset")
	_preset_btn = OptionButton.new()
	_preset_btn.focus_mode = Control.FOCUS_ALL
	_preset_btn.add_item("Ultra", 0)
	_preset_btn.add_item("High", 1)
	_preset_btn.add_item("Medium", 2)
	_preset_btn.add_item("Low (Laptop)", 3)
	_preset_btn.add_item("Custom", 4)
	_preset_btn.custom_minimum_size = Vector2(220, 0)
	_preset_btn.item_selected.connect(func(idx: int) -> void:
		var chosen := PRESET_IDS[clampi(idx, 0, PRESET_IDS.size() - 1)]
		graphics_preset = chosen
		if chosen != "custom":
			_apply_preset_defaults(chosen)
		_sync_widgets()
		apply_graphics_preset()
		save_settings()
	)
	preset_row.add_child(_preset_btn)
	body.add_child(preset_row)

	# Display / Window mode
	var disp_row := _make_row("Window Mode")
	_display_btn = OptionButton.new()
	_display_btn.focus_mode = Control.FOCUS_ALL
	_display_btn.add_item("Fullscreen", 2)
	_display_btn.add_item("Borderless", 1)
	_display_btn.add_item("Windowed", 0)
	_display_btn.custom_minimum_size = Vector2(220, 0)
	_display_btn.item_selected.connect(func(idx: int) -> void:
		display_mode = _display_btn.get_item_id(idx)
		apply_display_mode()
		save_settings()
	)
	disp_row.add_child(_display_btn)
	body.add_child(disp_row)

	# Resolution
	var res_row := _make_row("Resolution")
	_resolution_btn = OptionButton.new()
	_resolution_btn.focus_mode = Control.FOCUS_ALL
	for i in range(RESOLUTION_IDS.size()):
		_resolution_btn.add_item(RESOLUTION_LABELS[i], i)
	_resolution_btn.custom_minimum_size = Vector2(220, 0)
	_resolution_btn.item_selected.connect(func(idx: int) -> void:
		resolution_id = RESOLUTION_IDS[clampi(idx, 0, RESOLUTION_IDS.size() - 1)]
		apply_display_mode()
		save_settings()
	)
	res_row.add_child(_resolution_btn)
	body.add_child(res_row)

	# VSync
	var vsync_row := _make_row("VSync")
	_vsync_cb = CheckBox.new()
	_vsync_cb.focus_mode = Control.FOCUS_ALL
	_vsync_cb.button_pressed = vsync_enabled
	_vsync_cb.text = "On" if vsync_enabled else "Off"
	_vsync_cb.toggled.connect(func(pressed: bool) -> void:
		vsync_enabled = pressed
		_vsync_cb.text = "On" if pressed else "Off"
		apply_display_mode()
		save_settings()
	)
	vsync_row.add_child(_vsync_cb)
	body.add_child(vsync_row)

	# 3D Render Scale
	var scale_row := _make_row("3D Render Scale")
	_render_scale_btn = OptionButton.new()
	_render_scale_btn.focus_mode = Control.FOCUS_ALL
	_render_scale_btn.add_item("100%", 0)
	_render_scale_btn.add_item("85%", 1)
	_render_scale_btn.add_item("75%", 2)
	_render_scale_btn.add_item("60%", 3)
	_render_scale_btn.custom_minimum_size = Vector2(220, 0)
	_render_scale_btn.item_selected.connect(func(idx: int) -> void:
		render_scale = RENDER_SCALE_VALUES[clampi(idx, 0, RENDER_SCALE_VALUES.size() - 1)]
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	scale_row.add_child(_render_scale_btn)
	body.add_child(scale_row)

	# Ink Outlines
	var ink_row := _make_row("Ink Outlines")
	_ink_outlines_btn = OptionButton.new()
	_ink_outlines_btn.focus_mode = Control.FOCUS_ALL
	_ink_outlines_btn.add_item("Screen Sobel", 0)
	_ink_outlines_btn.add_item("Sobel + Hull", 1)
	_ink_outlines_btn.add_item("Off", 2)
	_ink_outlines_btn.custom_minimum_size = Vector2(220, 0)
	_ink_outlines_btn.item_selected.connect(func(idx: int) -> void:
		ink_outlines_mode = INK_OUTLINE_IDS[clampi(idx, 0, INK_OUTLINE_IDS.size() - 1)]
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	ink_row.add_child(_ink_outlines_btn)
	body.add_child(ink_row)

	# Shadows
	var shadow_row := _make_row("Shadows")
	_shadows_btn = OptionButton.new()
	_shadows_btn.focus_mode = Control.FOCUS_ALL
	_shadows_btn.add_item("High", 0)
	_shadows_btn.add_item("Medium", 1)
	_shadows_btn.add_item("Off", 2)
	_shadows_btn.custom_minimum_size = Vector2(220, 0)
	_shadows_btn.item_selected.connect(func(idx: int) -> void:
		shadows_mode = SHADOW_MODE_IDS[clampi(idx, 0, SHADOW_MODE_IDS.size() - 1)]
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	shadow_row.add_child(_shadows_btn)
	body.add_child(shadow_row)

	# SSAO
	var ssao_row := _make_row("SSAO")
	_ssao_cb = CheckBox.new()
	_ssao_cb.focus_mode = Control.FOCUS_ALL
	_ssao_cb.button_pressed = ssao_enabled
	_ssao_cb.text = "On" if ssao_enabled else "Off"
	_ssao_cb.toggled.connect(func(pressed: bool) -> void:
		ssao_enabled = pressed
		_ssao_cb.text = "On" if pressed else "Off"
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	ssao_row.add_child(_ssao_cb)
	body.add_child(ssao_row)

	# SDFGI
	var sdfgi_row := _make_row("SDFGI")
	_sdfgi_cb = CheckBox.new()
	_sdfgi_cb.focus_mode = Control.FOCUS_ALL
	_sdfgi_cb.button_pressed = sdfgi_enabled
	_sdfgi_cb.text = "On" if sdfgi_enabled else "Off"
	_sdfgi_cb.toggled.connect(func(pressed: bool) -> void:
		sdfgi_enabled = pressed
		_sdfgi_cb.text = "On" if pressed else "Off"
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	sdfgi_row.add_child(_sdfgi_cb)
	body.add_child(sdfgi_row)

	# Volumetric Fog
	var vfog_row := _make_row("Volumetric Fog")
	_volumetric_fog_cb = CheckBox.new()
	_volumetric_fog_cb.focus_mode = Control.FOCUS_ALL
	_volumetric_fog_cb.button_pressed = volumetric_fog_enabled
	_volumetric_fog_cb.text = "On" if volumetric_fog_enabled else "Off"
	_volumetric_fog_cb.toggled.connect(func(pressed: bool) -> void:
		volumetric_fog_enabled = pressed
		_volumetric_fog_cb.text = "On" if pressed else "Off"
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	vfog_row.add_child(_volumetric_fog_cb)
	body.add_child(vfog_row)

	# Draw Distance
	var draw_row := _make_row("Draw Distance")
	_draw_distance_btn = OptionButton.new()
	_draw_distance_btn.focus_mode = Control.FOCUS_ALL
	_draw_distance_btn.add_item("Far", 0)
	_draw_distance_btn.add_item("Normal", 1)
	_draw_distance_btn.add_item("Near", 2)
	_draw_distance_btn.custom_minimum_size = Vector2(220, 0)
	_draw_distance_btn.item_selected.connect(func(idx: int) -> void:
		draw_distance_mode = DRAW_DISTANCE_IDS[clampi(idx, 0, DRAW_DISTANCE_IDS.size() - 1)]
		_mark_custom_preset()
		apply_graphics_preset()
		save_settings()
	)
	draw_row.add_child(_draw_distance_btn)
	body.add_child(draw_row)

	# Show FPS Overlay (synced with F10)
	var fps_row := _make_row("Show FPS Overlay (F10)")
	_fps_overlay_cb = CheckBox.new()
	_fps_overlay_cb.focus_mode = Control.FOCUS_ALL
	_fps_overlay_cb.button_pressed = show_fps_overlay
	_fps_overlay_cb.text = "On" if show_fps_overlay else "Off"
	_fps_overlay_cb.toggled.connect(func(pressed: bool) -> void:
		show_fps_overlay = pressed
		_fps_overlay_cb.text = "On" if pressed else "Off"
		apply_fps_overlay_setting()
		save_settings()
	)
	fps_row.add_child(_fps_overlay_cb)
	body.add_child(fps_row)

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
		"PARKOUR: WASD Move  |  Shift Sprint  |  Ctrl/C Slide  |  Ctrl/C+Space Slide-Hop\n" +
		"  Space Double-Jump / Hold-to-Glide  |  Jump at wall + Space Wall-Run & Wall-Kick  |  A/D Air-Strafe\n" +
		"COMBAT: LMB/RMB Fire/Aim  |  R Reload  |  1-4/Tab Switch  |  Q Target-Lock  |  X Holo  |  Shift+J Air Support\n" +
		"CAMERA & HUD: F4 POV (1P/3P)  |  F6 Shoulder  |  F10 Perf  |  H Help  |  Esc Pause\n" +
		"SANDBOX: E Interact / Carjack / City History / Enter Building  |  G Vehicle Menu  |  V Quick-Summon\n" +
		"  [ / ] Radio  |  J GattoFeed Wire  |  M / N Map  |  I / B Workbench"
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
	_refresh_detected_gpu_info()
	if _gpu_info_lbl:
		_gpu_info_lbl.text = _format_gpu_info_text()
	if _preset_btn:
		var p_idx := PRESET_IDS.find(graphics_preset)
		_preset_btn.selected = p_idx if p_idx >= 0 else 1
	if _display_btn:
		var target_id := clampi(display_mode, 0, 2)
		var d_idx := _display_btn.get_item_index(target_id)
		_display_btn.selected = d_idx if d_idx >= 0 else 0
	if _resolution_btn:
		var r_idx := RESOLUTION_IDS.find(resolution_id)
		_resolution_btn.selected = r_idx if r_idx >= 0 else 0
	if _vsync_cb:
		_vsync_cb.set_pressed_no_signal(vsync_enabled)
		_vsync_cb.text = "On" if vsync_enabled else "Off"
	if _render_scale_btn:
		_render_scale_btn.selected = _render_scale_to_index(render_scale)
	if _ink_outlines_btn:
		var ink_idx := INK_OUTLINE_IDS.find(ink_outlines_mode)
		_ink_outlines_btn.selected = ink_idx if ink_idx >= 0 else 0
	if _shadows_btn:
		var sh_idx := SHADOW_MODE_IDS.find(shadows_mode)
		_shadows_btn.selected = sh_idx if sh_idx >= 0 else 0
	if _ssao_cb:
		_ssao_cb.set_pressed_no_signal(ssao_enabled)
		_ssao_cb.text = "On" if ssao_enabled else "Off"
	if _sdfgi_cb:
		_sdfgi_cb.set_pressed_no_signal(sdfgi_enabled)
		_sdfgi_cb.text = "On" if sdfgi_enabled else "Off"
	if _volumetric_fog_cb:
		_volumetric_fog_cb.set_pressed_no_signal(volumetric_fog_enabled)
		_volumetric_fog_cb.text = "On" if volumetric_fog_enabled else "Off"
	if _draw_distance_btn:
		var dd_idx := DRAW_DISTANCE_IDS.find(draw_distance_mode)
		_draw_distance_btn.selected = dd_idx if dd_idx >= 0 else 1
	if _fps_overlay_cb:
		_fps_overlay_cb.set_pressed_no_signal(show_fps_overlay)
		_fps_overlay_cb.text = "On" if show_fps_overlay else "Off"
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


static func get_detected_gpu_name() -> String:
	if DisplayServer.get_name() == "headless":
		return "Headless"
	var raw_name := RenderingServer.get_video_adapter_name().strip_edges()
	return raw_name if not raw_name.is_empty() else "Unknown GPU"


static func get_detected_gpu_vendor() -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	return RenderingServer.get_video_adapter_vendor().strip_edges()


static func detect_recommended_preset(adapter_name: String) -> String:
	var n := adapter_name.to_lower().strip_edges()
	if n.is_empty() or n.contains("llvmpipe") or n.contains("headless") or n.contains("swiftshader"):
		return "laptop_low"
	# Ultra: high-end 12-16GB+ dGPUs
	for token in [
		"rx 7800", "rx 7900", "rx 9070", "rx 6900", "rx 6950",
		"rtx 3080", "rtx 3090", "rtx 4070", "rtx 4080", "rtx 4090",
		"rtx 5070", "rtx 5080", "rtx 5090",
	]:
		if n.contains(token):
			return "ultra"
	# High: midrange 8GB dGPUs
	for token in [
		"rx 7600", "rx 7700", "rx 6600", "rx 6700", "rx 6800",
		"rtx 3060", "rtx 3070", "rtx 4060", "rtx 2070", "rtx 2080",
		"arc a750", "arc a770", "arc b580", "arc b570",
	]:
		if n.contains(token):
			return "high"
	# Medium: older dGPUs & strong handheld/APUs
	for token in [
		"780m", "880m", "890m", "vangogh", "steam deck",
		"gtx 1060", "gtx 1070", "gtx 1080", "gtx 1660", "gtx 1650",
		"rtx 2060", "rtx 3050", "rx 580", "rx 590", "rx 5600", "rx 5700",
	]:
		if n.contains(token):
			return "medium"
	# Low (Laptop): integrated/low-power GPUs or unknown fallback
	return "laptop_low"


static func preset_display_name(preset_id: String) -> String:
	match preset_id:
		"ultra":
			return "Ultra"
		"high":
			return "High"
		"medium":
			return "Medium"
		"laptop_low":
			return "Low (Laptop)"
		"custom":
			return "Custom"
		_:
			return "Low (Laptop)"


func _refresh_detected_gpu_info() -> void:
	detected_gpu_name = get_detected_gpu_name()
	detected_gpu_vendor = get_detected_gpu_vendor()
	recommended_preset = detect_recommended_preset(detected_gpu_name)


func _format_gpu_info_text() -> String:
	return "Detected GPU: %s (Recommended: %s)" % [detected_gpu_name, preset_display_name(recommended_preset)]


func _render_scale_to_index(val: float) -> int:
	var best_idx := 0
	var best_diff := INF
	for i in range(RENDER_SCALE_VALUES.size()):
		var d := absf(val - RENDER_SCALE_VALUES[i])
		if d < best_diff:
			best_diff = d
			best_idx = i
	return best_idx


func _mark_custom_preset() -> void:
	if graphics_preset != "custom":
		graphics_preset = "custom"
		if _preset_btn:
			var c_idx := PRESET_IDS.find("custom")
			if c_idx >= 0:
				_preset_btn.selected = c_idx


func _apply_preset_defaults(preset_id: String) -> void:
	match preset_id:
		"ultra":
			render_scale = 1.0
			ink_outlines_mode = "sobel_hull"
			shadows_mode = "high"
			ssao_enabled = true
			sdfgi_enabled = true
			volumetric_fog_enabled = true
			draw_distance_mode = "far"
		"high":
			render_scale = 1.0
			ink_outlines_mode = "sobel"
			shadows_mode = "high"
			ssao_enabled = true
			sdfgi_enabled = false
			volumetric_fog_enabled = false
			draw_distance_mode = "normal"
		"medium":
			render_scale = 0.85
			ink_outlines_mode = "sobel"
			shadows_mode = "medium"
			ssao_enabled = false
			sdfgi_enabled = false
			volumetric_fog_enabled = false
			draw_distance_mode = "normal"
		"laptop_low":
			render_scale = 0.75
			ink_outlines_mode = "off"
			shadows_mode = "off"
			ssao_enabled = false
			sdfgi_enabled = false
			volumetric_fog_enabled = false
			draw_distance_mode = "near"


func run_gpu_auto_detect(apply_and_save: bool = true) -> String:
	_refresh_detected_gpu_info()
	graphics_preset = recommended_preset
	_apply_preset_defaults(graphics_preset)
	if apply_and_save:
		_sync_widgets()
		apply_graphics_preset()
		save_settings()
	return graphics_preset


func apply_fps_overlay_setting() -> void:
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("set_perf_overlay_enabled"):
		hud.call("set_perf_overlay_enabled", show_fps_overlay)


func _draw_distance_scale_for_mode(mode_id: String) -> float:
	match mode_id:
		"far":
			return 1.25
		"near":
			return 0.60
		_:
			return 1.0


func _apply_screen_sobel_toggle(enabled: bool) -> void:
	StylizedMeshFactoryScript.set_outline_enabled(enabled)
	if not is_inside_tree():
		return
	var root := get_tree().root
	if root == null:
		return
	var nodes := root.find_children("InkOutlinePostProcess", "MeshInstance3D", true, false)
	for n in nodes:
		if n is MeshInstance3D:
			StylizedMeshFactoryScript.apply_outline_toggle(n as MeshInstance3D, enabled)


func apply_graphics_preset() -> void:
	var is_laptop_low := graphics_preset == "laptop_low"
	var is_ultra := graphics_preset == "ultra"
	var is_high_tier := graphics_preset in ["ultra", "high", "medium", "custom"] and not is_laptop_low
	CombatJuice.set_quality_preset("low" if is_laptop_low else "high")
	GlbModelLoaderScript.set_laptop_low_mode(is_laptop_low)
	GlbModelLoaderScript.set_hull_outline_enabled(ink_outlines_mode == "sobel_hull")
	StateRoadAndPlazaBuilderScript.set_laptop_low_mode(is_laptop_low)
	StateRoadAndPlazaBuilderScript.set_draw_distance_scale(_draw_distance_scale_for_mode(draw_distance_mode))
	StateBiomeScatterBuilderScript.set_laptop_low_mode(is_laptop_low)
	StateBiomeScatterBuilderScript.set_draw_distance_scale(_draw_distance_scale_for_mode(draw_distance_mode))
	_apply_screen_sobel_toggle(ink_outlines_mode != "off")
	apply_fps_overlay_setting()
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = _compute_effective_3d_scale()
		if vp.scaling_3d_scale < 0.999:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.use_taa = false
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		match graphics_preset:
			"ultra":
				vp.msaa_3d = Viewport.MSAA_4X
				vp.use_debanding = true
			"high":
				vp.msaa_3d = Viewport.MSAA_4X
				vp.use_debanding = true
			"medium":
				vp.msaa_3d = Viewport.MSAA_2X
				vp.use_debanding = true
			"laptop_low":
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.use_debanding = false
			_:
				vp.msaa_3d = Viewport.MSAA_4X if is_high_tier else Viewport.MSAA_DISABLED
				vp.use_debanding = is_high_tier
	var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		we.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		we.environment.tonemap_exposure = 1.08
		we.environment.adjustment_enabled = true
		we.environment.adjustment_contrast = 1.10
		we.environment.adjustment_saturation = 1.14
		we.environment.ssao_radius = 0.85
		we.environment.ssao_intensity = 0.95
		we.environment.ssao_power = 1.2
		we.environment.glow_enabled = is_high_tier
		we.environment.ssao_enabled = ssao_enabled
		we.environment.sdfgi_enabled = sdfgi_enabled
		we.environment.volumetric_fog_enabled = volumetric_fog_enabled
	var sun_node := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
	if sun_node:
		match shadows_mode:
			"off":
				sun_node.shadow_enabled = false
			"medium":
				sun_node.shadow_enabled = true
				sun_node.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun_node.directional_shadow_max_distance = 80.0
			_:
				sun_node.shadow_enabled = true
				if is_ultra:
					sun_node.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
					sun_node.directional_shadow_max_distance = 160.0
				else:
					sun_node.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
					sun_node.directional_shadow_max_distance = 110.0
	for water_node in get_tree().get_nodes_in_group("state_water_planes"):
		if water_node is MeshInstance3D:
			var mi := water_node as MeshInstance3D
			if mi.material_override is ShaderMaterial:
				(mi.material_override as ShaderMaterial).set_shader_parameter("reflections_enabled", 1.0 if is_high_tier else 0.0)
	var atm_mgr := get_tree().get_first_node_in_group("atmosphere_weather_manager")
	if atm_mgr != null and atm_mgr.has_method("apply_quality_preset"):
		atm_mgr.call("apply_quality_preset", is_high_tier)


static func parse_resolution_id(res_id: String) -> Vector2i:
	var normalized := res_id.strip_edges().to_lower()
	if normalized.is_empty() or normalized == "auto":
		return Vector2i.ZERO
	var parts := normalized.split("x")
	if parts.size() != 2:
		return Vector2i.ZERO
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	var w := int(parts[0])
	var h := int(parts[1])
	if w <= 0 or h <= 0:
		return Vector2i.ZERO
	return Vector2i(w, h)


func _compute_effective_3d_scale() -> float:
	var base_scale := clampf(render_scale, 0.5, 1.0)
	if DisplayServer.get_name() == "headless":
		return base_scale
	if display_mode == 0:
		return base_scale
	var target_res := parse_resolution_id(resolution_id)
	if target_res == Vector2i.ZERO:
		return base_scale
	var screen_idx := DisplayServer.window_get_current_screen()
	var native_size := DisplayServer.screen_get_size(screen_idx)
	if native_size.x <= 0 or native_size.y <= 0:
		return base_scale
	var ratio_w := float(target_res.x) / float(native_size.x)
	var ratio_h := float(target_res.y) / float(native_size.y)
	var res_ratio := clampf(minf(ratio_w, ratio_h), 0.5, 1.0)
	return clampf(minf(base_scale, res_ratio), 0.5, 1.0)


func apply_content_scale() -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	if root == null:
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = BASE_VIEWPORT_SIZE


func apply_display_mode() -> void:
	apply_content_scale()
	if DisplayServer.get_name() == "headless":
		return
	_display_mode_changed = true
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx)
	var native_size := DisplayServer.screen_get_size(screen_idx)
	if native_size.x <= 0 or native_size.y <= 0:
		native_size = usable.size
	match display_mode:
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var target_size := parse_resolution_id(resolution_id)
			if target_size == Vector2i.ZERO:
				if native_size.x > 0 and native_size.y > 0:
					target_size = Vector2i(
						mini(int(round(native_size.x * 0.85)), BASE_VIEWPORT_SIZE.x),
						mini(int(round(native_size.y * 0.85)), BASE_VIEWPORT_SIZE.y)
					)
				else:
					target_size = BASE_VIEWPORT_SIZE
			if usable.size.x > 0 and usable.size.y > 0:
				target_size.x = clampi(target_size.x, mini(640, usable.size.x), usable.size.x)
				target_size.y = clampi(target_size.y, mini(360, usable.size.y), usable.size.y)
			DisplayServer.window_set_size(target_size)
			if usable.size.x > 0 and usable.size.y > 0:
				var centered_pos := usable.position + (usable.size - target_size) / 2
				DisplayServer.window_set_position(centered_pos)
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = _compute_effective_3d_scale()
		if vp.scaling_3d_scale < 0.999:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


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
	cfg.load(SETTINGS_PATH)
	cfg.set_value("video", "graphics_preset", graphics_preset)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "resolution_id", resolution_id)
	cfg.set_value("video", "vsync_enabled", vsync_enabled)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "ink_outlines_mode", ink_outlines_mode)
	cfg.set_value("video", "shadows_mode", shadows_mode)
	cfg.set_value("video", "ssao_enabled", ssao_enabled)
	cfg.set_value("video", "sdfgi_enabled", sdfgi_enabled)
	cfg.set_value("video", "volumetric_fog_enabled", volumetric_fog_enabled)
	cfg.set_value("video", "draw_distance_mode", draw_distance_mode)
	cfg.set_value("video", "show_fps_overlay", show_fps_overlay)
	cfg.set_value("video", "gpu_auto_detected", true)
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
	_refresh_detected_gpu_info()
	var cfg := ConfigFile.new()
	var loaded := cfg.load(SETTINGS_PATH) == OK
	var has_saved_video := loaded and cfg.has_section_key("video", "graphics_preset")
	if not has_saved_video:
		run_gpu_auto_detect(false)
		save_settings()
		if not loaded:
			return
	else:
		var saved_preset := str(cfg.get_value("video", "graphics_preset", recommended_preset)).strip_edges().to_lower()
		graphics_preset = saved_preset if saved_preset in PRESET_IDS else recommended_preset
		if graphics_preset != "custom":
			_apply_preset_defaults(graphics_preset)
	display_mode = int(cfg.get_value("video", "display_mode", 0))
	var saved_res := str(cfg.get_value("video", "resolution_id", "auto")).strip_edges().to_lower()
	resolution_id = saved_res if saved_res in RESOLUTION_IDS else "auto"
	vsync_enabled = bool(cfg.get_value("video", "vsync_enabled", true))
	render_scale = clampf(float(cfg.get_value("video", "render_scale", render_scale)), 0.5, 1.0)
	var saved_ink := str(cfg.get_value("video", "ink_outlines_mode", ink_outlines_mode)).strip_edges().to_lower()
	ink_outlines_mode = saved_ink if saved_ink in INK_OUTLINE_IDS else "sobel"
	var saved_sh := str(cfg.get_value("video", "shadows_mode", shadows_mode)).strip_edges().to_lower()
	shadows_mode = saved_sh if saved_sh in SHADOW_MODE_IDS else "high"
	ssao_enabled = bool(cfg.get_value("video", "ssao_enabled", ssao_enabled))
	sdfgi_enabled = bool(cfg.get_value("video", "sdfgi_enabled", sdfgi_enabled))
	volumetric_fog_enabled = bool(cfg.get_value("video", "volumetric_fog_enabled", volumetric_fog_enabled))
	var saved_dd := str(cfg.get_value("video", "draw_distance_mode", draw_distance_mode)).strip_edges().to_lower()
	draw_distance_mode = saved_dd if saved_dd in DRAW_DISTANCE_IDS else "normal"
	show_fps_overlay = bool(cfg.get_value("video", "show_fps_overlay", false))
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
