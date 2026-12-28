class_name PauseMenu
extends CanvasLayer

## In-game Pause Menu toggled by Esc.

signal resumed()
signal main_menu_requested()
signal sidekick_selected(sidekick_id: String)
signal war_room_map_requested()
signal gatto_feed_requested()
signal scrapyard_hub_requested()
signal restart_mission_requested()
signal reset_all_missions_requested()

const SettingsMenuScript = preload("res://core/ui/settings_menu.gd")
const ModManagerUIScript = preload("res://core/ui/mod_manager_ui.gd")
const SidekickSelectorUIScript = preload("res://core/ui/sidekick_selector_ui.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const CodexPanelScript = preload("res://core/ui/codex_panel.gd")
const SaveLoadPanelScript = preload("res://core/ui/save_load_panel.gd")
const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const MAIN_MENU_SCENE_PATH: String = "res://core/ui/main_menu.tscn"

var _settings: CanvasLayer = null
var _mod_ui: CanvasLayer = null
var _sidekick_selector: CanvasLayer = null
var _codex_overlay: CanvasLayer = null
var _codex_panel: CodexPanelScript = null
var _save_load_panel: CanvasLayer = null
var _resume_btn: Button = null
var _roster_btn: Button = null
var _status_lbl: Label = null
var _music_btn: Button = null
var _reset_missions_btn: Button = null
var _reset_confirm_armed: bool = false
var _reset_confirm_timer: Timer = null
var _sidekick_btns: Dictionary = {}


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_confirm_timer = Timer.new()
	_reset_confirm_timer.name = "ResetConfirmTimer"
	_reset_confirm_timer.one_shot = true
	_reset_confirm_timer.wait_time = 5.0
	_reset_confirm_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_confirm_timer.timeout.connect(_disarm_reset_confirm)
	add_child(_reset_confirm_timer)
	_settings = SettingsMenuScript.new()
	_settings.name = "SettingsMenu"
	add_child(_settings)
	_mod_ui = ModManagerUIScript.new()
	_mod_ui.name = "ModManagerUI"
	add_child(_mod_ui)
	_sidekick_selector = SidekickSelectorUIScript.new()
	_sidekick_selector.name = "SidekickSelectorUI"
	_sidekick_selector.connect("sidekick_selected", func(sid: String) -> void:
		_refresh_sidekick_buttons()
		sidekick_selected.emit(sid)
	)
	add_child(_sidekick_selector)
	_save_load_panel = SaveLoadPanelScript.new()
	_save_load_panel.name = "SaveLoadPanel"
	_save_load_panel.connect("slot_load_requested", _on_load_slot_requested)
	_save_load_panel.connect("slot_saved", _on_slot_saved)
	add_child(_save_load_panel)
	_build_codex_overlay()
	_build_ui()
	visible = false


func is_settings_open() -> bool:
	return (
		(_settings != null and _settings.visible)
		or (_mod_ui != null and _mod_ui.visible)
		or (_sidekick_selector != null and _sidekick_selector.visible)
		or (_codex_overlay != null and _codex_overlay.visible)
		or (_save_load_panel != null and _save_load_panel.visible)
	)


func _build_codex_overlay() -> void:
	_codex_overlay = CanvasLayer.new()
	_codex_overlay.name = "CodexOverlay"
	_codex_overlay.layer = 44
	_codex_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_codex_overlay.visible = false
	add_child(_codex_overlay)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.06, 0.90)
	_codex_overlay.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48.0
	panel.offset_right = -48.0
	panel.offset_top = 34.0
	panel.offset_bottom = -34.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.043, 0.075, 0.125, 0.98)
	sb.border_color = Color(0.20, 0.85, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	_codex_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var top := HBoxContainer.new()
	vbox.add_child(top)
	var heading := Label.new()
	heading.text = "CODEX, ACHIEVEMENTS & COSMETICS"
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color(0.20, 0.90, 1.0))
	top.add_child(heading)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(100.0, 32.0)
	close_btn.pressed.connect(func() -> void: _codex_overlay.visible = false)
	top.add_child(close_btn)

	_codex_panel = CodexPanelScript.new()
	_codex_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_codex_panel)


func open_pause() -> void:
	var wheel := get_tree().get_first_node_in_group("radial_wheel_ui") if get_tree() != null else null
	if wheel != null and wheel.has_method("force_close"):
		wheel.call("force_close")
	CombatVFX.restore_time_scale()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_disarm_reset_confirm()
	_refresh_music_button()
	_refresh_sidekick_buttons()
	if _status_lbl:
		_status_lbl.text = ""
	if GamepadInputManagerScript.is_gamepad_active() and _resume_btn != null:
		_resume_btn.grab_focus()


func close_pause() -> void:
	CombatVFX.restore_time_scale()
	_disarm_reset_confirm()
	if _settings != null and _settings.visible:
		_settings.close_panel()
	if _codex_overlay != null and _codex_overlay.visible:
		_codex_overlay.visible = false
	if _save_load_panel != null and _save_load_panel.visible:
		_save_load_panel.close_panel()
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
	panel.offset_left = -265.0
	panel.offset_right = 265.0
	panel.offset_top = -375.0
	panel.offset_bottom = 375.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.18, 0.85, 1.0, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color(0.22, 0.90, 1.0)
	vbox.add_child(title)

	_resume_btn = _make_btn("Resume", close_pause)
	vbox.add_child(_resume_btn)

	var garage_btn := _make_btn("Return to Scrapyard Garage", _on_scrapyard_garage)
	garage_btn.modulate = Color(1.0, 0.82, 0.30)
	vbox.add_child(garage_btn)

	var map_btn := _make_btn("War-Room Map [M]", func() -> void:
		close_pause()
		war_room_map_requested.emit()
	)
	vbox.add_child(map_btn)

	var feed_btn := _make_btn("GattoFeed Wire [J]", func() -> void:
		close_pause()
		gatto_feed_requested.emit()
	)
	feed_btn.modulate = Color(0.24, 0.94, 1.0)
	vbox.add_child(feed_btn)

	var mission_row := HBoxContainer.new()
	mission_row.add_theme_constant_override("separation", 6)
	var restart_btn := Button.new()
	restart_btn.text = "Restart State Mission"
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.custom_minimum_size = Vector2(0, 34)
	restart_btn.pressed.connect(_on_restart_state_mission)
	mission_row.add_child(restart_btn)

	_reset_missions_btn = Button.new()
	_reset_missions_btn.text = "Reset All Missions"
	_reset_missions_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_missions_btn.custom_minimum_size = Vector2(0, 34)
	_reset_missions_btn.pressed.connect(_on_reset_all_missions_pressed)
	mission_row.add_child(_reset_missions_btn)
	vbox.add_child(mission_row)

	var codex_btn := _make_btn("Codex / Achievements / Cosmetics", func() -> void:
		if _codex_overlay != null:
			_codex_overlay.visible = true
			if _codex_panel != null:
				_codex_panel.show_subtab("codex")
	)
	vbox.add_child(codex_btn)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	var quick_save_btn := Button.new()
	quick_save_btn.text = "Quick Save (F5)"
	quick_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_save_btn.custom_minimum_size = Vector2(0, 36)
	quick_save_btn.pressed.connect(_on_quick_save)
	save_row.add_child(quick_save_btn)

	var save_btn := Button.new()
	save_btn.text = "Save Game"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.custom_minimum_size = Vector2(0, 36)
	save_btn.pressed.connect(_on_save_game)
	save_row.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "Load Game"
	load_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_btn.custom_minimum_size = Vector2(0, 36)
	load_btn.pressed.connect(_on_load_game)
	save_row.add_child(load_btn)
	vbox.add_child(save_row)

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

	var intro_btn := _make_btn("Replay Intro", func() -> void:
		close_pause()
		var cd := get_tree().get_first_node_in_group("cutscene_director")
		if cd != null and cd.has_method("play_cold_open"):
			cd.call("play_cold_open", true)
	)
	vbox.add_child(intro_btn)

	var sk_label := Label.new()
	sk_label.text = "COMBAT SIDEKICK"
	sk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sk_label.add_theme_font_size_override("font_size", 12)
	sk_label.modulate = Color(0.55, 0.92, 1.0)
	vbox.add_child(sk_label)

	var sk_row := HBoxContainer.new()
	sk_row.add_theme_constant_override("separation", 6)
	sk_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for spec in [
		{"id": "scrapjaw", "label": "Scrapjaw"},
		{"id": "patch9", "label": "Patch-9"},
		{"id": "bastionx", "label": "Bastion-X"},
	]:
		var sid := str(spec["id"])
		var sbtn := Button.new()
		sbtn.text = str(spec["label"])
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.custom_minimum_size = Vector2(0, 34)
		sbtn.pressed.connect(func() -> void: _on_pick_sidekick(sid))
		sk_row.add_child(sbtn)
		_sidekick_btns[sid] = sbtn
	vbox.add_child(sk_row)

	_roster_btn = _make_btn("Browse All Sidekicks (0 / 45)", func() -> void:
		if _sidekick_selector != null and _sidekick_selector.has_method("open_panel"):
			_sidekick_selector.call("open_panel")
	)
	vbox.add_child(_roster_btn)
	_refresh_sidekick_buttons()

	var menu_btn := _make_btn("Save & Quit to Menu", _on_main_menu)
	vbox.add_child(menu_btn)

	var quick_ref := Label.new()
	quick_ref.name = "ControlsQuickRef"
	quick_ref.text = (
		"PARKOUR: Shift Sprint | Ctrl/C Slide | Ctrl/C+Space Hop | Space Jump/Glide | Wall+Space Run/Kick | A/D Air-Strafe\n" +
		"COMBAT: LMB/RMB Fire/Aim | R Reload | 1-4/Tab Switch | Q Lock | X Holo | Shift+J Air Support\n" +
		"CAMERA & WORLD: F4 POV | F3 Shoulder | F9 Perf | E Interact/Enter | G Vehicles | V Summon | [ / ] Radio"
	)
	quick_ref.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quick_ref.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quick_ref.add_theme_font_size_override("font_size", 10)
	quick_ref.modulate = Color(0.76, 0.88, 0.96, 0.9)
	vbox.add_child(quick_ref)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.modulate = Color(0.35, 1.0, 0.55)
	_status_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_status_lbl)


func _make_btn(label: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(0, 36)
	btn.pressed.connect(callback)
	return btn


func _on_scrapyard_garage() -> void:
	close_pause()
	scrapyard_hub_requested.emit()


func _on_restart_state_mission() -> void:
	close_pause()
	restart_mission_requested.emit()


func _on_reset_all_missions_pressed() -> void:
	if not _reset_confirm_armed:
		_reset_confirm_armed = true
		if _reset_missions_btn != null:
			_reset_missions_btn.text = "Confirm Reset All Missions? (Keeps Gear)"
			_reset_missions_btn.modulate = Color(1.0, 0.42, 0.28)
		if _reset_confirm_timer != null:
			_reset_confirm_timer.start(5.0)
		return
	_disarm_reset_confirm()
	close_pause()
	reset_all_missions_requested.emit()


func _disarm_reset_confirm() -> void:
	_reset_confirm_armed = false
	if _reset_confirm_timer != null and not _reset_confirm_timer.is_stopped():
		_reset_confirm_timer.stop()
	if _reset_missions_btn != null:
		_reset_missions_btn.text = "Reset All Missions"
		_reset_missions_btn.modulate = Color.WHITE


func open_sidekick_selector() -> void:
	if _sidekick_selector != null and _sidekick_selector.has_method("open_panel"):
		_sidekick_selector.call("open_panel")


func _on_pick_sidekick(sidekick_id: String) -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_selected_sidekick"):
		sm.call("set_selected_sidekick", sidekick_id)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	_refresh_sidekick_buttons()
	sidekick_selected.emit(sidekick_id)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("set_active_sidekick"):
		scene.call("set_active_sidekick", sidekick_id)
	if _status_lbl != null:
		_status_lbl.text = "Sidekick active: %s" % sidekick_id.to_upper()


func _refresh_sidekick_buttons() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var active := "scrapjaw"
	var unlocked_pres := 0
	if sm != null:
		if sm.has_method("get_selected_sidekick"):
			active = str(sm.call("get_selected_sidekick"))
		if sm.has_method("get_unlocked_president_count"):
			unlocked_pres = int(sm.call("get_unlocked_president_count"))
	for sid in _sidekick_btns.keys():
		var btn := _sidekick_btns[sid] as Button
		if btn != null:
			var is_cur := str(sid) == active
			btn.modulate = Color(0.28, 1.0, 0.72) if is_cur else Color(0.75, 0.80, 0.88)
	if _roster_btn != null:
		var total_pres := SidekickCatalogScript.get_president_count()
		_roster_btn.text = "Browse All Sidekicks (%d / %d Presidents)" % [unlocked_pres, total_pres]


func _on_toggle_music() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("toggle_music_mute"):
		var muted := bool(am.call("toggle_music_mute"))
		_refresh_music_button()
		if _status_lbl:
			_status_lbl.text = "Music: MUTED" if muted else "Music: ON"


func _refresh_music_button() -> void:
	if _music_btn == null:
		return
	var muted := false
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("is_music_muted"):
		muted = bool(am.call("is_music_muted"))
	_music_btn.text = "Unmute Music (F8)" if muted else "Mute Music (F8)"


func _on_quick_save() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("save_to_slot"):
		return
	var ok := bool(sm.call("save_to_slot", "quicksave", "Quick Save"))
	var state_label := ""
	if sm.has_method("get_state_display_name"):
		state_label = str(sm.call("get_state_display_name", str(sm.get("current_hub_id"))))
	var msg := ("Quick Saved — %s" % state_label) if ok else "Quick Save failed."
	if _status_lbl != null:
		_status_lbl.text = msg
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg, 3.0)


func _on_save_game() -> void:
	if _save_load_panel != null and _save_load_panel.has_method("open_panel"):
		_save_load_panel.call("open_panel", "save")


func _on_load_game() -> void:
	if _save_load_panel != null and _save_load_panel.has_method("open_panel"):
		_save_load_panel.call("open_panel", "load")


func _on_slot_saved(_slot_id: String, label: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = "Saved: %s" % label


func _on_load_slot_requested(slot_id: String) -> void:
	if _save_load_panel != null and _save_load_panel.visible:
		_save_load_panel.close_panel()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("restore_from_save_slot"):
		scene.call("restore_from_save_slot", slot_id)
		return
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("load_from_slot"):
		if bool(sm.call("load_from_slot", slot_id)):
			close_pause()


func _on_main_menu() -> void:
	CombatVFX.restore_time_scale()
	CombatVFX.clear_pools()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("save_to_slot"):
		sm.call("save_to_slot", "autosave", "Auto Save")
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main_menu_requested.emit()
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
