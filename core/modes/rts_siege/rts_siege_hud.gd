extends CanvasLayer
class_name RtsSiegeHUD

## Clean tactical RTS overlay HUD for Tactical Siege mode.
## Provides top resource/wave bar, bottom build/command bar, toast alerts,
## compact ground-combat view strip, and Victory/Defeat summary modal.

signal build_selected(structure_id: String)
signal rally_mode_requested()
signal view_toggle_requested()
signal call_wave_early_requested()
signal exit_siege_requested()
signal restart_siege_requested()

const RtsStructureScript = preload("res://core/modes/rts_siege/rts_structure.gd")

const COL_BG := Color(0.03, 0.06, 0.11, 0.90)
const COL_BORDER := Color(0.18, 0.62, 0.84, 0.82)
const COL_CYAN := Color(0.24, 0.92, 1.0)
const COL_AMBER := Color(1.0, 0.78, 0.24)
const COL_RED := Color(1.0, 0.30, 0.34)
const COL_GREEN := Color(0.22, 0.96, 0.64)

var _top_panel: PanelContainer = null
var _bottom_panel: PanelContainer = null
var _ground_strip: PanelContainer = null

var _scrap_lbl: Label = null
var _power_lbl: Label = null
var _core_hp_bar: ProgressBar = null
var _core_hp_lbl: Label = null
var _wave_lbl: Label = null
var _hives_lbl: Label = null
var _next_wave_lbl: Label = null
var _call_wave_btn: Button = null

var _ground_status_lbl: Label = null
var _toast_lbl: Label = null
var _toast_timer: float = 0.0

var _build_buttons: Dictionary = {}
var _rally_btn: Button = null
var _view_btn: Button = null
var _exit_btn: Button = null
var _hint_lbl: Label = null

var _modal_backdrop: ColorRect = null
var _modal_title: Label = null
var _modal_reason: Label = null
var _modal_stats: Label = null
var _modal_rewards: Label = null

var _active_build_id: String = ""
var _rally_active: bool = false
var _is_rts_view: bool = true


func _ready() -> void:
	layer = 24
	name = "RtsSiegeHUD"
	_build_top_bar()
	_build_bottom_bar()
	_build_ground_strip()
	_build_toast()
	_build_end_modal()
	set_rts_view(true)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false


func _make_panel_style(border_col: Color = COL_BORDER, bg_col: Color = COL_BG) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(8)
	return st


func _build_top_bar() -> void:
	_top_panel = PanelContainer.new()
	_top_panel.anchor_left = 0.0
	_top_panel.anchor_right = 1.0
	_top_panel.offset_left = 12.0
	_top_panel.offset_right = -12.0
	_top_panel.offset_top = 10.0
	_top_panel.offset_bottom = 64.0
	_top_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_top_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_panel.add_child(row)

	_scrap_lbl = Label.new()
	_scrap_lbl.text = "SCRAP: 260"
	_scrap_lbl.add_theme_font_size_override("font_size", 16)
	_scrap_lbl.add_theme_color_override("font_color", COL_AMBER)
	row.add_child(_scrap_lbl)

	_power_lbl = Label.new()
	_power_lbl.text = "POWER: 0/8"
	_power_lbl.add_theme_font_size_override("font_size", 16)
	_power_lbl.add_theme_color_override("font_color", COL_CYAN)
	row.add_child(_power_lbl)

	var core_box := HBoxContainer.new()
	core_box.add_theme_constant_override("separation", 6)
	row.add_child(core_box)
	_core_hp_lbl = Label.new()
	_core_hp_lbl.text = "CORE: 1800/1800"
	_core_hp_lbl.add_theme_font_size_override("font_size", 14)
	_core_hp_lbl.add_theme_color_override("font_color", COL_GREEN)
	core_box.add_child(_core_hp_lbl)

	_core_hp_bar = ProgressBar.new()
	_core_hp_bar.custom_minimum_size = Vector2(130.0, 18.0)
	_core_hp_bar.max_value = 100.0
	_core_hp_bar.value = 100.0
	_core_hp_bar.show_percentage = false
	_core_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	core_box.add_child(_core_hp_bar)

	_wave_lbl = Label.new()
	_wave_lbl.text = "WAVE 0/6"
	_wave_lbl.add_theme_font_size_override("font_size", 16)
	_wave_lbl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(_wave_lbl)

	_hives_lbl = Label.new()
	_hives_lbl.text = "ENEMY HIVES: 3"
	_hives_lbl.add_theme_font_size_override("font_size", 16)
	_hives_lbl.add_theme_color_override("font_color", COL_RED)
	row.add_child(_hives_lbl)

	_next_wave_lbl = Label.new()
	_next_wave_lbl.text = "NEXT WAVE: 18s"
	_next_wave_lbl.add_theme_font_size_override("font_size", 14)
	_next_wave_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	row.add_child(_next_wave_lbl)

	_call_wave_btn = Button.new()
	_call_wave_btn.text = "Call Wave Early (+50 Scrap)"
	_call_wave_btn.custom_minimum_size = Vector2(210.0, 32.0)
	_call_wave_btn.add_theme_font_size_override("font_size", 13)
	_call_wave_btn.add_theme_color_override("font_color", COL_AMBER)
	_call_wave_btn.pressed.connect(func() -> void: call_wave_early_requested.emit())
	row.add_child(_call_wave_btn)


func _build_bottom_bar() -> void:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.anchor_left = 0.0
	_bottom_panel.anchor_right = 1.0
	_bottom_panel.anchor_top = 1.0
	_bottom_panel.anchor_bottom = 1.0
	_bottom_panel.offset_left = 12.0
	_bottom_panel.offset_right = -12.0
	_bottom_panel.offset_top = -114.0
	_bottom_panel.offset_bottom = -10.0
	_bottom_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_bottom_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_bottom_panel.add_child(vbox)

	_hint_lbl = Label.new()
	_hint_lbl.text = "WASD/Arrows: Pan  |  Scroll: Zoom  |  LMB: Place / Confirm  |  RMB: Cancel / Rally Ping  |  [1]-[6]: Build  |  [V]: Ground Combat"
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", Color(0.72, 0.88, 0.98))
	vbox.add_child(_hint_lbl)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	for sid in RtsStructureScript.STRUCTURE_ORDER:
		var def: Dictionary = RtsStructureScript.get_def(sid)
		var btn := Button.new()
		var p_txt := ""
		var p_cost := int(def.get("power_cost", 0))
		var p_prov := int(def.get("power_provided", 0))
		if p_prov > 0:
			p_txt = " +%d⚡" % p_prov
		elif p_cost > 0:
			p_txt = " -%d⚡" % p_cost
		btn.text = "[%s] %s\n%d Scrap%s" % [
			str(def.get("hotkey", "")),
			str(def.get("name", sid)),
			int(def.get("cost", 0)),
			p_txt,
		]
		btn.tooltip_text = str(def.get("desc", ""))
		btn.custom_minimum_size = Vector2(138.0, 56.0)
		btn.add_theme_font_size_override("font_size", 12)
		var sid_copy := sid
		btn.pressed.connect(func() -> void: build_selected.emit(sid_copy))
		row.add_child(btn)
		_build_buttons[sid] = btn

	var sep := VSeparator.new()
	row.add_child(sep)

	_rally_btn = Button.new()
	_rally_btn.text = "[R] Set\nRally Point"
	_rally_btn.custom_minimum_size = Vector2(104.0, 56.0)
	_rally_btn.add_theme_font_size_override("font_size", 12)
	_rally_btn.pressed.connect(func() -> void: rally_mode_requested.emit())
	row.add_child(_rally_btn)

	_view_btn = Button.new()
	_view_btn.text = "[V] Ground\nCombat View"
	_view_btn.custom_minimum_size = Vector2(118.0, 56.0)
	_view_btn.add_theme_font_size_override("font_size", 12)
	_view_btn.add_theme_color_override("font_color", COL_CYAN)
	_view_btn.pressed.connect(func() -> void: view_toggle_requested.emit())
	row.add_child(_view_btn)

	_exit_btn = Button.new()
	_exit_btn.text = "[Esc] Exit\nSiege"
	_exit_btn.custom_minimum_size = Vector2(88.0, 56.0)
	_exit_btn.add_theme_font_size_override("font_size", 12)
	_exit_btn.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56))
	_exit_btn.pressed.connect(func() -> void: exit_siege_requested.emit())
	row.add_child(_exit_btn)


func _build_ground_strip() -> void:
	_ground_strip = PanelContainer.new()
	_ground_strip.anchor_left = 0.5
	_ground_strip.anchor_right = 0.5
	_ground_strip.offset_left = -330.0
	_ground_strip.offset_right = 330.0
	_ground_strip.offset_top = 10.0
	_ground_strip.offset_bottom = 52.0
	_ground_strip.add_theme_stylebox_override("panel", _make_panel_style(COL_CYAN, Color(0.03, 0.06, 0.11, 0.78)))
	_ground_strip.visible = false
	add_child(_ground_strip)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 18)
	_ground_strip.add_child(hbox)

	_ground_status_lbl = Label.new()
	_ground_status_lbl.text = "GROUND COMBAT  |  WAVE 0/6  |  HIVES: 3  |  CORE: 100%"
	_ground_status_lbl.add_theme_font_size_override("font_size", 14)
	_ground_status_lbl.add_theme_color_override("font_color", Color.WHITE)
	hbox.add_child(_ground_status_lbl)

	var ret_btn := Button.new()
	ret_btn.text = "[V] Commander View"
	ret_btn.add_theme_font_size_override("font_size", 12)
	ret_btn.pressed.connect(func() -> void: view_toggle_requested.emit())
	hbox.add_child(ret_btn)


func _build_toast() -> void:
	_toast_lbl = Label.new()
	_toast_lbl.anchor_left = 0.5
	_toast_lbl.anchor_right = 0.5
	_toast_lbl.offset_left = -280.0
	_toast_lbl.offset_right = 280.0
	_toast_lbl.offset_top = 74.0
	_toast_lbl.offset_bottom = 106.0
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 16)
	_toast_lbl.add_theme_color_override("font_color", COL_AMBER)
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_toast_lbl.add_theme_constant_override("outline_size", 4)
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.visible = false
	add_child(_toast_lbl)


func _build_end_modal() -> void:
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.color = Color(0.01, 0.02, 0.05, 0.78)
	_modal_backdrop.visible = false
	add_child(_modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520.0, 340.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(COL_CYAN, Color(0.04, 0.07, 0.13, 0.96)))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	_modal_title = Label.new()
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_title.add_theme_font_size_override("font_size", 34)
	vbox.add_child(_modal_title)

	_modal_reason = Label.new()
	_modal_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_reason.add_theme_font_size_override("font_size", 16)
	_modal_reason.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	vbox.add_child(_modal_reason)

	_modal_stats = Label.new()
	_modal_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_stats.add_theme_font_size_override("font_size", 15)
	_modal_stats.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(_modal_stats)

	_modal_rewards = Label.new()
	_modal_rewards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_rewards.add_theme_font_size_override("font_size", 16)
	_modal_rewards.add_theme_color_override("font_color", COL_AMBER)
	vbox.add_child(_modal_rewards)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var retry_btn := Button.new()
	retry_btn.text = "Play Again"
	retry_btn.custom_minimum_size = Vector2(150.0, 42.0)
	retry_btn.pressed.connect(func() -> void: restart_siege_requested.emit())
	btn_row.add_child(retry_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Exit Siege"
	exit_btn.custom_minimum_size = Vector2(150.0, 42.0)
	exit_btn.pressed.connect(func() -> void: exit_siege_requested.emit())
	btn_row.add_child(exit_btn)


func set_rts_view(rts_active: bool) -> void:
	_is_rts_view = rts_active
	if _top_panel != null:
		_top_panel.visible = rts_active
	if _bottom_panel != null:
		_bottom_panel.visible = rts_active
	if _ground_strip != null:
		_ground_strip.visible = not rts_active
	if _view_btn != null:
		_view_btn.text = "[V] Ground\nCombat View" if rts_active else "[V] Commander\nView"


func set_selection_state(active_build_id: String, rally_mode: bool) -> void:
	_active_build_id = active_build_id
	_rally_active = rally_mode
	for sid_k in _build_buttons.keys():
		var btn := _build_buttons[sid_k] as Button
		if btn != null:
			var is_sel := (str(sid_k) == _active_build_id)
			btn.modulate = COL_GREEN if is_sel else Color.WHITE
	if _rally_btn != null:
		_rally_btn.modulate = COL_CYAN if _rally_active else Color.WHITE


func update_stats(
	scrap: float,
	power_used: int,
	power_max: int,
	core_hp: float,
	core_max_hp: float,
	wave: int,
	max_waves: int,
	hives_alive: int,
	next_wave_sec: float,
	can_call_early: bool,
	enemies_alive: int
) -> void:
	if _scrap_lbl != null:
		_scrap_lbl.text = "SCRAP: %d" % int(floor(scrap))
	if _power_lbl != null:
		_power_lbl.text = "POWER: %d/%d" % [power_used, power_max]
		_power_lbl.add_theme_color_override("font_color", COL_RED if power_used > power_max else COL_CYAN)
	var pct := clampf((core_hp / maxf(core_max_hp, 1.0)) * 100.0, 0.0, 100.0)
	if _core_hp_bar != null:
		_core_hp_bar.value = pct
	if _core_hp_lbl != null:
		_core_hp_lbl.text = "CORE: %d/%d" % [int(ceil(core_hp)), int(round(core_max_hp))]
		_core_hp_lbl.add_theme_color_override("font_color", COL_RED if pct < 35.0 else COL_GREEN)
	if _wave_lbl != null:
		_wave_lbl.text = "WAVE %d/%d" % [wave, max_waves]
	if _hives_lbl != null:
		_hives_lbl.text = "ENEMY HIVES: %d" % hives_alive
	if _next_wave_lbl != null:
		if wave >= max_waves:
			_next_wave_lbl.text = "FINAL WAVE (%d LEFT)" % enemies_alive
		elif next_wave_sec > 0.0:
			_next_wave_lbl.text = "NEXT WAVE: %ds" % int(ceil(next_wave_sec))
		else:
			_next_wave_lbl.text = "ACTIVE (%d)" % enemies_alive
	if _call_wave_btn != null:
		_call_wave_btn.disabled = not can_call_early
		_call_wave_btn.visible = (wave < max_waves)
	if _ground_status_lbl != null:
		_ground_status_lbl.text = "GROUND COMBAT  |  SCRAP %d  |  WAVE %d/%d  |  HIVES: %d  |  CORE: %d%%" % [
			int(floor(scrap)), wave, max_waves, hives_alive, int(round(pct))
		]


func show_toast(msg: String, color: Color = COL_AMBER, duration: float = 2.6) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", color)
	_toast_lbl.visible = true
	_toast_timer = duration


func show_end_summary(
	victory: bool,
	reason: String,
	waves_cleared: int,
	structures_built: int,
	enemies_destroyed: int,
	hives_destroyed: int,
	credits: int,
	salvage: int,
	xp: int
) -> void:
	if _modal_backdrop == null:
		return
	_modal_backdrop.visible = true
	if _modal_title != null:
		_modal_title.text = "VICTORY — SIEGE BROKEN" if victory else "DEFEAT — CORE DESTROYED"
		_modal_title.add_theme_color_override("font_color", COL_GREEN if victory else COL_RED)
	if _modal_reason != null:
		_modal_reason.text = reason
	if _modal_stats != null:
		_modal_stats.text = "Waves Cleared: %d / 6   |   Structures Built: %d\nEvil AIs Destroyed: %d   |   Hive Spires Destroyed: %d / 3" % [
			waves_cleared, structures_built, enemies_destroyed, hives_destroyed
		]
	if _modal_rewards != null:
		_modal_rewards.text = "REWARDS:  +%d Credits   |   +%d Salvage Parts   |   +%d XP" % [credits, salvage, xp]


func hide_end_summary() -> void:
	if _modal_backdrop != null:
		_modal_backdrop.visible = false
