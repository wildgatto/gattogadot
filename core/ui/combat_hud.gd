class_name CombatHUD
extends CanvasLayer

## M5 Phase 5B: Polished sci-fi combat HUD with:
## - Top-Left TacticalMinimap
## - Bottom-Left AI-UNIT // ROGUE HP & Shield bars with shield-break flash
## - Bottom-Right 4-slot elemental loadout strip ([1]-[4]) + ammo/reserve
## - Top-Right mission objective tracker + OMNI stock ticker

const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(0.97, 0.98, 1.0),
	"INCENDIARY": Color(1.0, 0.45, 0.12),
	"SHOCK": Color(0.20, 0.68, 1.0),
	"CORROSIVE": Color(0.46, 1.0, 0.18),
	"CRYO": Color(0.76, 0.94, 1.0),
	"RADIATION": Color(0.12, 0.96, 0.92),
	"PLASMA": Color(0.12, 0.96, 0.92),
}


## Lightweight custom CanvasItem overlay for reticle expansion, double-ring gold
## crit/boss-kill hitmarkers, radial directional damage arcs, and HP/Shield vignette pulses.
class _CombatFeedbackOverlay extends Control:
	var hud: CombatHUD = null

	func _draw() -> void:
		if hud == null:
			return
		var rect_size := size
		var center := rect_size * 0.5

		# 1. Screen-edge vignette pulses (Red = HP, Cyan = Shield)
		if hud._hp_vignette_alpha > 0.005:
			_draw_edge_vignette(rect_size, Color(1.0, 0.16, 0.14), hud._hp_vignette_alpha * 0.42)
		if hud._shield_vignette_alpha > 0.005:
			_draw_edge_vignette(rect_size, Color(0.14, 0.88, 1.0), hud._shield_vignette_alpha * 0.36)

		# 2. Dynamic expanding reticle ticks around center dot
		var gap := 7.0 + hud._reticle_expand * 16.0
		var tick_len := 7.5 + hud._reticle_expand * 3.5
		var ret_col := Color(0.92, 0.98, 1.0, 0.84)
		var ret_shadow := Color(0.0, 0.0, 0.0, 0.48)
		var dirs: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
		for d in dirs:
			var p0 := center + d * gap
			var p1 := center + d * (gap + tick_len)
			draw_line(p0, p1, ret_shadow, 4.0)
			draw_line(p0, p1, ret_col, 2.0)

		# 3. Crisp hitmarker X + double-ring gold burst on crit/boss kills
		if hud._hitmarker_timer > 0.0:
			var frac := clampf(hud._hitmarker_timer / maxf(hud._hitmarker_duration, 0.01), 0.0, 1.0)
			var progress := 1.0 - frac
			var gold := Color(1.0, 0.82, 0.16, frac)
			var base_col := gold if (hud._hitmarker_crit or hud._hitmarker_double_ring) else Color(hud._hitmarker_color.r, hud._hitmarker_color.g, hud._hitmarker_color.b, frac)
			var inner_r := lerpf(6.0, 9.0, progress) + (4.0 if hud._hitmarker_crit else 0.0)
			var outer_r := inner_r + (11.0 if hud._hitmarker_double_ring else (8.0 if hud._hitmarker_crit else 5.5))
			var width := 3.2 if hud._hitmarker_double_ring else (2.6 if hud._hitmarker_crit else 2.0)
			for i in range(4):
				var ang := PI * 0.25 + float(i) * PI * 0.5
				var dir := Vector2(cos(ang), sin(ang))
				draw_line(center + dir * inner_r, center + dir * outer_r, Color(0.0, 0.0, 0.0, frac * 0.55), width + 2.0)
				draw_line(center + dir * inner_r, center + dir * outer_r, base_col, width)
			if hud._hitmarker_double_ring:
				var r1 := lerpf(16.0, 42.0, 1.0 - pow(1.0 - progress, 2.0))
				var r2 := lerpf(24.0, 62.0 if hud._hitmarker_boss_kill else 54.0, 1.0 - pow(1.0 - progress, 2.2))
				draw_arc(center, r1, 0.0, TAU, 36, Color(1.0, 0.88, 0.28, frac), 3.0)
				draw_arc(center, r2, 0.0, TAU, 40, Color(1.0, 0.66, 0.12, frac * 0.88), 2.2)

		# 4. Radial directional damage indicators pointing toward attacker
		for arc in hud._damage_arcs:
			var age := float(arc["age"])
			var life := maxf(float(arc["life"]), 0.01)
			var a := clampf(1.0 - (age / life), 0.0, 1.0)
			# angle_rad == 0 means straight ahead (screen UP = -PI/2 in draw_arc coords)
			var draw_angle := float(arc["angle"]) - PI * 0.5
			var arc_col: Color = arc["color"] as Color
			var col_out := Color(arc_col.r, arc_col.g, arc_col.b, a * 0.95)
			var radius := 84.0
			var half_span := 0.34
			draw_arc(center, radius, draw_angle - half_span, draw_angle + half_span, 18, Color(0.0, 0.0, 0.0, a * 0.45), 9.0)
			draw_arc(center, radius, draw_angle - half_span, draw_angle + half_span, 18, col_out, 5.5)
			var tip := center + Vector2(cos(draw_angle), sin(draw_angle)) * (radius + 15.0)
			var left_pt := center + Vector2(cos(draw_angle - 0.14), sin(draw_angle - 0.14)) * (radius + 3.0)
			var right_pt := center + Vector2(cos(draw_angle + 0.14), sin(draw_angle + 0.14)) * (radius + 3.0)
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), col_out)

	func _draw_edge_vignette(sz: Vector2, col: Color, alpha: float) -> void:
		var thickness := minf(sz.x, sz.y) * 0.16
		var steps := 5
		for i in range(steps):
			var t := float(i) / float(steps)
			var band := thickness / float(steps)
			var a := alpha * (1.0 - t) * (1.0 - t)
			var c := Color(col.r, col.g, col.b, a)
			var off := t * thickness
			# Top
			draw_rect(Rect2(0.0, off, sz.x, band), c)
			# Bottom
			draw_rect(Rect2(0.0, sz.y - off - band, sz.x, band), c)
			# Left
			draw_rect(Rect2(off, 0.0, band, sz.y), c)
			# Right
			draw_rect(Rect2(sz.x - off - band, 0.0, band, sz.y), c)

var active_slot: int = 0
var slots: Array[Dictionary] = [
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
]

const ELEMENT_SHORT: Dictionary = {
	"KINETIC": "KIN",
	"INCENDIARY": "FIRE",
	"SHOCK": "SHOCK",
	"CORROSIVE": "CORR",
	"CRYO": "CRYO",
	"RADIATION": "RAD",
}

var _shield_break_flash: float = 0.0
var _last_shield: float = -1.0
var _main_objective_text: String = ""
var _side_objective_text: String = ""
var _hitmarker_timer: float = 0.0
var _hitmarker_duration: float = 0.12
var _hitmarker_crit: bool = false
var _hitmarker_double_ring: bool = false
var _hitmarker_boss_kill: bool = false
var _hitmarker_color: Color = Color.WHITE
var _reticle_expand: float = 0.0
var _hp_vignette_alpha: float = 0.0
var _shield_vignette_alpha: float = 0.0
var _damage_arc_timer: float = 0.0
var _damage_arc_angle: float = 0.0
var _damage_arcs: Array[Dictionary] = []
var _feedback_overlay: _CombatFeedbackOverlay = null
var _hitmarker_label: Label = null
var _floating_damage_entries: Array[Dictionary] = []
var _waypoint_labels: Dictionary = {}
var _damage_arc_label: Label = null
var _ability_bar: HBoxContainer = null
var _ability_labels: Dictionary = {}
var _vehicle_bar: HBoxContainer = null
var _vehicle_boost_lbl: Label = null
var _vehicle_jump_lbl: Label = null
var _vehicle_shield_lbl: Label = null
var _crosshair_label: Label = null
var _prompt_label: Label = null
var _keybind_strip: Label = null
var _help_overlay: PanelContainer = null
var _target_backdrop: PanelContainer = null
var _target_name_label: Label = null
var _target_faction_label: Label = null
var _target_shield_bar: ProgressBar = null
var _target_hp_bar: ProgressBar = null
var _target_hp_text: Label = null
var _target_hide_timer: float = 0.0
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _stage_banner_panel: PanelContainer = null
var _stage_banner_title: Label = null
var _stage_banner_subtitle: Label = null
var _stage_banner_timer: float = 0.0
var _stage_banner_duration: float = 2.5
var _boss_armor_bar: ProgressBar = null
var _boss_vitals_label: Label = null
var _heat_panel: PanelContainer = null
var _heat_stars_label: Label = null
var _heat_bonus_label: Label = null
var _heat_state_label: Label = null
var _heat_evade_bar: ProgressBar = null
var _pursuit_state: String = "clear"
var _pursuit_evade_progress: float = 0.0
var _pursuit_pulse_time: float = 0.0
var _sidekick_panel: PanelContainer = null
var _sidekick_name_label: Label = null
var _sidekick_status_label: Label = null
var _sidekick_hp_bar: ProgressBar = null
var _shield_sys_label: Label = null
var _overclock_panel: PanelContainer = null
var _overclock_bar: ProgressBar = null
var _overclock_label: Label = null
var _camera_mode_pill: Label = null
var _camera_pill_flash_timer: float = 0.0
var _last_camera_mode_idx: int = 0
var _last_camera_shoulder_sign: float = 1.0
var _raw_prompt_text: String = ""
var _help_body_label: Label = null
var _input_mode: String = "kbm"
var _unlock_banner: PanelContainer = null
var _unlock_portrait: TextureRect = null
var _unlock_badge: Label = null
var _unlock_title: Label = null
var _unlock_sub: Label = null
var _unlock_perk: Label = null
var _unlock_equip_btn: Button = null
var _unlock_banner_timer: float = 0.0
var _unlock_banner_id: String = ""
var _unlock_banner_hovered: bool = false
var _radio_pill_panel: PanelContainer = null
var _radio_station_label: Label = null
var _radio_track_label: Label = null
var _radio_chyron_panel: PanelContainer = null
var _radio_chyron_header: Label = null
var _radio_chyron_body: Label = null
var _radio_chyron_avatar: TextureRect = null
var _radio_chyron_timer: float = 0.0
var _gatto_ticker_panel: PanelContainer = null
var _gatto_ticker_label: Label = null
var _gatto_ticker_timer: float = 0.0
var _gatto_ticker_enabled: bool = true
var _atmosphere_panel: PanelContainer = null
var _atmosphere_label: Label = null
var _perf_panel: PanelContainer = null
var _perf_label: Label = null
var _perf_overlay_enabled: bool = false
var _perf_update_timer: float = 0.0
var _perf_smoothed_frame_ms: float = 16.6

@onready var _boss_backdrop: PanelContainer = get_node_or_null("%BossBackdrop") as PanelContainer
@onready var _boss_name_label: Label = get_node_or_null("%BossNameLabel") as Label
@onready var _boss_hp_bar: ProgressBar = get_node_or_null("%BossHpBar") as ProgressBar
@onready var _boss_shield_bar: ProgressBar = get_node_or_null("%BossShieldBar") as ProgressBar
@onready var _hp_bar: ProgressBar = get_node_or_null("%HpBar") as ProgressBar
@onready var _shield_bar: ProgressBar = get_node_or_null("%ShieldBar") as ProgressBar
@onready var _hp_text: Label = get_node_or_null("%HpText") as Label
@onready var _shield_text: Label = get_node_or_null("%ShieldText") as Label
@onready var _ammo_label: Label = get_node_or_null("%AmmoLabel") as Label
@onready var _mission_label: Label = get_node_or_null("%MissionLabel") as Label
@onready var _stock_label: Label = get_node_or_null("%StockLabel") as Label
@onready var _slot_labels: Array[Label] = [
	get_node_or_null("%Slot1") as Label,
	get_node_or_null("%Slot2") as Label,
	get_node_or_null("%Slot3") as Label,
	get_node_or_null("%Slot4") as Label,
]


func _ready() -> void:
	add_to_group("combat_hud")
	_apply_hud_styles()
	_build_milestone10_overlays()
	_build_heat_indicator()
	_build_sidekick_unlock_banner()
	_build_phase4_overlays()
	_load_gatto_ticker_setting()
	_load_perf_overlay_setting()
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message") and not sb.ai_log_message.is_connected(show_log):
		sb.ai_log_message.connect(show_log)
	_connect_gamepad_manager()
	call_deferred("_connect_gamepad_manager")


func _connect_gamepad_manager() -> void:
	_input_mode = GamepadInputManagerScript.get_input_mode()
	_apply_input_mode_glyphs(_input_mode)
	if get_tree() == null:
		return
	var mgr := get_tree().get_first_node_in_group("gamepad_input_manager")
	if mgr != null and mgr.has_signal("input_mode_changed"):
		if not mgr.is_connected("input_mode_changed", _on_input_mode_changed):
			mgr.connect("input_mode_changed", _on_input_mode_changed)


func _on_input_mode_changed(mode: String) -> void:
	_input_mode = mode
	_apply_input_mode_glyphs(mode)


func _apply_input_mode_glyphs(mode: String) -> void:
	var is_pad := (mode == "gamepad")
	if _keybind_strip != null:
		if is_pad:
			_keybind_strip.text = "[RT] Fire | [LT] Aim | [X] Interact/Reload | [LB] Wheel | [RB] Gadget | [B] Holo | [D-Up] Map | [D-Down] Vehicles | [Start] Pause"
		else:
			_keybind_strip.text = "LMB/RMB Fire/Aim | E Interact | G Vehicles | V Summon | [ ] Radio | F4 POV | F6 Shoulder | F10 Perf | H Help"
	if _help_body_label != null:
		if is_pad:
			_help_body_label.text = (
				"CONTROLS (GAMEPAD / STEAM DECK)\n\n" +
				"Left Stick: Move / Steer    |    L3: Sprint    |    A: Jump / Glide\n" +
				"Right Stick: Look / Aim    |    RT: Fire / Gas    |    LT: ADS / Brake\n" +
				"X: Interact / Hijack / Reload    |    Y: Cycle Weapon\n" +
				"LB (Hold): Radial Wheel    |    RB: Throw Gadget    |    B: Holo / Exit\n" +
				"R3: Camera View    |    D-Up: Map    |    D-Down: Vehicles\n" +
				"D-Left/Right: Radio (Driving) / Gadget (Foot)\n" +
				"Start: Pause    |    Back/View: GattoFeed"
			)
		else:
			_help_body_label.text = _get_kbm_controls_text()
	set_camera_mode_display(_last_camera_mode_idx, _last_camera_shoulder_sign, false)
	if not _raw_prompt_text.is_empty():
		set_prompt(_raw_prompt_text)


func _make_panel_style(border_color: Color = Color(0.18, 0.85, 1.0, 0.65)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.72)
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	return sb


func _make_bar_style(fill_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.set_corner_radius_all(2)
	return sb


func _get_kbm_controls_text() -> String:
	return (
		"CONTROLS & KINETIC PARKOUR\n\n" +
		"MOVEMENT & PARKOUR\n" +
		"  WASD: Move  |  Shift: Sprint  |  Ctrl / C: Slide  |  Ctrl/C + Space: Slide-Hop\n" +
		"  Space: Double-Jump / Hold-to-Glide  |  Jump at wall + Space: Wall-Run & Wall-Kick\n" +
		"  A / D (midair): Air-Strafe\n\n" +
		"COMBAT\n" +
		"  LMB / RMB: Fire / Aim  |  R: Reload  |  1-4 / Tab: Weapons\n" +
		"  Q: Target-Lock  |  X: Holo-Shield  |  Shift+J: Air Support\n\n" +
		"CAMERA & HUD\n" +
		"  F4: POV (1P / 3P)  |  F6: Swap Shoulder  |  F10: Perf Overlay  |  H: Help  |  Esc: Pause\n\n" +
		"SANDBOX & WORLD\n" +
		"  E: Interact / Carjack / City History / Enter Building  |  G: Vehicle Menu\n" +
		"  V: Quick-Summon Vehicle  |  [ / ]: Radio  |  M / N: Map  |  I / B: Workbench  |  J: GattoFeed"
	)


func _apply_hud_styles() -> void:
	for panel_name in ["MissionBackdrop", "VitalsBackdrop", "LoadoutBackdrop"]:
		var p := get_node_or_null(panel_name) as PanelContainer
		if p != null:
			p.add_theme_stylebox_override("panel", _make_panel_style())
	# Ensure bottom-left VitalsBackdrop has >= 20px safe padding and clears the keybind strip.
	var vitals := get_node_or_null("VitalsBackdrop") as PanelContainer
	if vitals != null:
		vitals.offset_left = 20.0
		vitals.offset_right = 310.0
		vitals.offset_top = -142.0
		vitals.offset_bottom = -44.0
	if _hp_bar != null:
		_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.06, 0.14, 0.08, 0.85)))
		_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.18, 0.92, 0.42, 0.95)))
	if _shield_bar != null:
		_shield_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.05, 0.12, 0.18, 0.85)))
		_shield_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.16, 0.86, 1.0, 0.95)))


func _process(delta: float) -> void:
	if _shield_break_flash > 0.0:
		_shield_break_flash = maxf(_shield_break_flash - delta * 2.5, 0.0)
		if _shield_bar:
			_shield_bar.modulate = Color(1.0, 0.25, 0.25).lerp(Color.WHITE, 1.0 - _shield_break_flash)
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
		if _hitmarker_label != null:
			_hitmarker_label.visible = false
	if _reticle_expand > 0.0:
		_reticle_expand = maxf(0.0, _reticle_expand - delta * 4.8)
	if _hp_vignette_alpha > 0.0:
		_hp_vignette_alpha = maxf(0.0, _hp_vignette_alpha - delta * 2.4)
	if _shield_vignette_alpha > 0.0:
		_shield_vignette_alpha = maxf(0.0, _shield_vignette_alpha - delta * 2.8)
	for i in range(_damage_arcs.size() - 1, -1, -1):
		var arc: Dictionary = _damage_arcs[i]
		arc["age"] = float(arc["age"]) + delta
		if float(arc["age"]) >= float(arc["life"]):
			_damage_arcs.remove_at(i)
	if _feedback_overlay != null:
		_feedback_overlay.queue_redraw()
	_tick_floating_damage(delta)
	_update_3d_waypoints()
	if _damage_arc_timer > 0.0:
		_damage_arc_timer = maxf(_damage_arc_timer - delta, 0.0)
		if _damage_arc_label != null:
			_damage_arc_label.visible = false
			_damage_arc_label.rotation = _damage_arc_angle
	if _target_hide_timer > 0.0:
		_target_hide_timer = maxf(_target_hide_timer - delta, 0.0)
		if _target_hide_timer <= 0.0 and _target_backdrop != null:
			_target_backdrop.visible = false
	if _toast_timer > 0.0:
		_toast_timer = maxf(_toast_timer - delta, 0.0)
		if _toast_label != null:
			_toast_label.visible = _toast_timer > 0.0
			_toast_label.modulate = Color(1.0, 1.0, 1.0, clampf(_toast_timer / 0.65, 0.0, 1.0))
	if _stage_banner_timer > 0.0:
		_stage_banner_timer = maxf(_stage_banner_timer - delta, 0.0)
		if _stage_banner_panel != null:
			_stage_banner_panel.visible = _stage_banner_timer > 0.0
			var fade_in := clampf((_stage_banner_duration - _stage_banner_timer) / 0.22, 0.0, 1.0)
			var fade_out := clampf(_stage_banner_timer / 0.45, 0.0, 1.0)
			_stage_banner_panel.modulate = Color(1.0, 1.0, 1.0, minf(fade_in, fade_out))
	if _unlock_banner_timer > 0.0 and not _unlock_banner_hovered:
		_unlock_banner_timer = maxf(_unlock_banner_timer - delta, 0.0)
		if _unlock_banner != null:
			_unlock_banner.visible = _unlock_banner_timer > 0.0
			var alpha := clampf(_unlock_banner_timer / 0.8, 0.0, 1.0)
			_unlock_banner.modulate = Color(1.0, 1.0, 1.0, alpha)
	if _camera_pill_flash_timer > 0.0:
		_camera_pill_flash_timer = maxf(_camera_pill_flash_timer - delta, 0.0)
		if _camera_mode_pill != null:
			var t := clampf(_camera_pill_flash_timer / 0.65, 0.0, 1.0)
			var base_border := Color(0.18, 0.85, 1.0, 0.65)
			var flash_border := Color(0.45, 1.0, 1.0, 1.0)
			_camera_mode_pill.add_theme_stylebox_override("normal", _make_panel_style(base_border.lerp(flash_border, t)))
			_camera_mode_pill.modulate = Color.WHITE.lerp(Color(0.55, 1.0, 1.0), t * 0.85)
	_tick_heat_pursuit_pulse(delta)
	if _radio_chyron_timer > 0.0:
		_radio_chyron_timer = maxf(_radio_chyron_timer - delta, 0.0)
		if _radio_chyron_panel != null:
			_radio_chyron_panel.visible = _radio_chyron_timer > 0.0
			_radio_chyron_panel.modulate = Color(1.0, 1.0, 1.0, clampf(_radio_chyron_timer / 0.75, 0.0, 1.0))
	if _gatto_ticker_timer > 0.0:
		_gatto_ticker_timer = maxf(_gatto_ticker_timer - delta, 0.0)
		if _gatto_ticker_panel != null:
			_gatto_ticker_panel.visible = _gatto_ticker_enabled and _gatto_ticker_timer > 0.0
			_gatto_ticker_panel.modulate = Color(1.0, 1.0, 1.0, clampf(_gatto_ticker_timer / 0.65, 0.0, 1.0))
	if _perf_overlay_enabled and _perf_panel != null:
		_perf_smoothed_frame_ms = lerpf(_perf_smoothed_frame_ms, delta * 1000.0, clampf(delta * 8.0, 0.05, 1.0))
		_perf_update_timer += delta
		if _perf_update_timer >= 0.25:
			_perf_update_timer = 0.0
			_refresh_perf_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_F10 or ke.physical_keycode == KEY_F10):
			toggle_perf_overlay()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
	if _unlock_banner == null or not _unlock_banner.visible or _unlock_banner_id.is_empty():
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_Y or ke.physical_keycode == KEY_Y):
			_equip_unlocked_sidekick()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()


func _build_milestone10_overlays() -> void:
	_feedback_overlay = _CombatFeedbackOverlay.new()
	_feedback_overlay.name = "CombatFeedbackOverlay"
	_feedback_overlay.hud = self
	_feedback_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_feedback_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feedback_overlay)

	_hitmarker_label = Label.new()
	_hitmarker_label.name = "HitmarkerLabel"
	_hitmarker_label.text = "X"
	_hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hitmarker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	_hitmarker_label.offset_left = -24.0
	_hitmarker_label.offset_right = 24.0
	_hitmarker_label.offset_top = -24.0
	_hitmarker_label.offset_bottom = 24.0
	_hitmarker_label.pivot_offset = Vector2(24.0, 24.0)
	_hitmarker_label.add_theme_font_size_override("font_size", 24)
	_hitmarker_label.visible = false
	_hitmarker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hitmarker_label)

	_damage_arc_label = Label.new()
	_damage_arc_label.name = "DamageArcLabel"
	_damage_arc_label.text = "^"
	_damage_arc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_arc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_damage_arc_label.set_anchors_preset(Control.PRESET_CENTER)
	_damage_arc_label.offset_left = -16.0
	_damage_arc_label.offset_right = 16.0
	_damage_arc_label.offset_top = -72.0
	_damage_arc_label.offset_bottom = -40.0
	_damage_arc_label.pivot_offset = Vector2(16.0, 56.0)
	_damage_arc_label.visible = false
	_damage_arc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_arc_label)

	_ability_bar = HBoxContainer.new()
	_ability_bar.name = "AbilityBar"
	_ability_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ability_bar.offset_left = -150.0
	_ability_bar.offset_right = 150.0
	_ability_bar.offset_top = -60.0
	_ability_bar.offset_bottom = -16.0
	_ability_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_ability_bar.add_theme_constant_override("separation", 10)
	add_child(_ability_bar)

	var defs := [
		["hijack", "[Q] LOCK"],
		["emp", "[F] EMP"],
		["ping", "[C] PING"],
	]
	for d in defs:
		var lbl := Label.new()
		lbl.text = d[1]
		lbl.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.90, 1.0, 0.8)))
		_ability_bar.add_child(lbl)
		_ability_labels[d[0]] = lbl

	_vehicle_bar = HBoxContainer.new()
	_vehicle_bar.name = "VehicleHUD"
	_vehicle_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_vehicle_bar.offset_left = -180.0
	_vehicle_bar.offset_right = 180.0
	_vehicle_bar.offset_top = -104.0
	_vehicle_bar.offset_bottom = -68.0
	_vehicle_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_vehicle_bar.add_theme_constant_override("separation", 10)
	_vehicle_bar.visible = false
	add_child(_vehicle_bar)

	_vehicle_boost_lbl = Label.new()
	_vehicle_boost_lbl.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.92, 1.0, 0.85)))
	_vehicle_bar.add_child(_vehicle_boost_lbl)
	_vehicle_jump_lbl = Label.new()
	_vehicle_jump_lbl.add_theme_stylebox_override("normal", _make_panel_style(Color(1.0, 0.78, 0.18, 0.85)))
	_vehicle_bar.add_child(_vehicle_jump_lbl)
	_vehicle_shield_lbl = Label.new()
	_vehicle_shield_lbl.add_theme_stylebox_override("normal", _make_panel_style(Color(0.45, 1.0, 0.55, 0.85)))
	_vehicle_bar.add_child(_vehicle_shield_lbl)

	# Compact Sidekick HP / status mini-bar (bottom-left above vitals)
	_sidekick_panel = PanelContainer.new()
	_sidekick_panel.name = "SidekickMiniBar"
	_sidekick_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_sidekick_panel.offset_left = 20.0
	_sidekick_panel.offset_right = 250.0
	_sidekick_panel.offset_top = -207.0
	_sidekick_panel.offset_bottom = -150.0
	_sidekick_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.90, 1.0, 0.78)))
	_sidekick_panel.visible = false
	_sidekick_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sidekick_panel)

	var sk_vbox := VBoxContainer.new()
	sk_vbox.add_theme_constant_override("separation", 3)
	_sidekick_panel.add_child(sk_vbox)

	var sk_hdr := HBoxContainer.new()
	sk_vbox.add_child(sk_hdr)
	_sidekick_name_label = Label.new()
	_sidekick_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidekick_name_label.add_theme_font_size_override("font_size", 12)
	_sidekick_name_label.text = "SCRAPJAW"
	sk_hdr.add_child(_sidekick_name_label)
	_sidekick_status_label = Label.new()
	_sidekick_status_label.add_theme_font_size_override("font_size", 11)
	_sidekick_status_label.modulate = Color(0.75, 0.94, 1.0)
	_sidekick_status_label.text = "ONLINE"
	sk_hdr.add_child(_sidekick_status_label)

	_sidekick_hp_bar = ProgressBar.new()
	_sidekick_hp_bar.custom_minimum_size = Vector2(0, 8)
	_sidekick_hp_bar.show_percentage = false
	_sidekick_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.06, 0.12, 0.16, 0.9)))
	_sidekick_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.22, 0.96, 0.62, 0.95)))
	sk_vbox.add_child(_sidekick_hp_bar)

	# Compact Shield Core & Holo-Shield status chip
	_shield_sys_label = Label.new()
	_shield_sys_label.name = "ShieldSystemChip"
	_shield_sys_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_shield_sys_label.offset_left = 20.0
	_shield_sys_label.offset_right = 280.0
	_shield_sys_label.offset_top = -239.0
	_shield_sys_label.offset_bottom = -213.0
	_shield_sys_label.add_theme_font_size_override("font_size", 11)
	_shield_sys_label.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.88, 1.0, 0.72)))
	_shield_sys_label.text = "CORE: NONE  |  [X] HOLO 100%"
	_shield_sys_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shield_sys_label)

	# Compact Camera View & Shoulder Swap indicator pill (above ShieldSystemChip)
	_camera_mode_pill = Label.new()
	_camera_mode_pill.name = "CameraModePill"
	_camera_mode_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_camera_mode_pill.offset_left = 20.0
	_camera_mode_pill.offset_right = 340.0
	_camera_mode_pill.offset_top = -271.0
	_camera_mode_pill.offset_bottom = -245.0
	_camera_mode_pill.add_theme_font_size_override("font_size", 11)
	_camera_mode_pill.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.85, 1.0, 0.65)))
	_camera_mode_pill.text = "[F4] CAM: 1ST PERSON"
	_camera_mode_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_camera_mode_pill)

	# Compact Cyan Overclock Energy bar (above CameraModePill)
	_overclock_panel = PanelContainer.new()
	_overclock_panel.name = "OverclockEnergyPanel"
	_overclock_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_overclock_panel.offset_left = 20.0
	_overclock_panel.offset_right = 250.0
	_overclock_panel.offset_top = -309.0
	_overclock_panel.offset_bottom = -277.0
	var ocsb := _make_panel_style(Color(0.16, 0.94, 1.0, 0.85))
	ocsb.set_content_margin_all(5)
	_overclock_panel.add_theme_stylebox_override("panel", ocsb)
	_overclock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overclock_panel)

	var oc_hb := HBoxContainer.new()
	oc_hb.add_theme_constant_override("separation", 6)
	_overclock_panel.add_child(oc_hb)

	_overclock_label = Label.new()
	_overclock_label.text = "[Q] OVC 100"
	_overclock_label.add_theme_font_size_override("font_size", 10)
	_overclock_label.modulate = Color(0.26, 0.96, 1.0)
	oc_hb.add_child(_overclock_label)

	_overclock_bar = ProgressBar.new()
	_overclock_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overclock_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_overclock_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_overclock_bar.max_value = 100.0
	_overclock_bar.value = 100.0
	_overclock_bar.show_percentage = false
	_overclock_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.04, 0.12, 0.18, 0.9)))
	_overclock_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.16, 0.94, 1.0, 0.98)))
	oc_hb.add_child(_overclock_bar)

	# Crisp center crosshair dot (dynamic ticks drawn by _feedback_overlay)
	_crosshair_label = Label.new()
	_crosshair_label.name = "Crosshair"
	_crosshair_label.text = "·"
	_crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair_label.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_label.offset_left = -16.0
	_crosshair_label.offset_right = 16.0
	_crosshair_label.offset_top = -16.0
	_crosshair_label.offset_bottom = 16.0
	_crosshair_label.add_theme_font_size_override("font_size", 20)
	_crosshair_label.modulate = Color(0.92, 0.99, 1.0, 0.92)
	_crosshair_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_label)

	# Center-bottom [E] interaction prompt
	_prompt_label = Label.new()
	_prompt_label.name = "InteractionPrompt"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_label.offset_left = -220.0
	_prompt_label.offset_right = 220.0
	_prompt_label.offset_top = -148.0
	_prompt_label.offset_bottom = -114.0
	_prompt_label.add_theme_stylebox_override("normal", _make_panel_style(Color(1.0, 0.82, 0.24, 0.9)))
	_prompt_label.add_theme_font_size_override("font_size", 16)
	_prompt_label.visible = false
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt_label)

	# Compact bottom-left keybind strip (safe padding >= 20px left, >= 18px bottom)
	_keybind_strip = Label.new()
	_keybind_strip.name = "KeybindStrip"
	_keybind_strip.text = "LMB/RMB Fire/Aim | E Interact | G Vehicles | V Summon | [ ] Radio | F4 POV | F6 Shoulder | F10 Perf | H Help"
	_keybind_strip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_keybind_strip.offset_left = 20.0
	_keybind_strip.offset_right = 820.0
	_keybind_strip.offset_top = -40.0
	_keybind_strip.offset_bottom = -18.0
	_keybind_strip.add_theme_font_size_override("font_size", 13)
	_keybind_strip.modulate = Color(0.86, 0.92, 0.98, 0.78)
	_keybind_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keybind_strip)

	# Toggleable controls help overlay (H)
	_help_overlay = PanelContainer.new()
	_help_overlay.name = "ControlsHelpOverlay"
	_help_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_help_overlay.offset_left = -350.0
	_help_overlay.offset_right = 350.0
	_help_overlay.offset_top = -200.0
	_help_overlay.offset_bottom = 200.0
	_help_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.85, 1.0, 0.9)))
	_help_overlay.visible = false
	add_child(_help_overlay)

	var help_lbl := Label.new()
	_help_body_label = help_lbl
	help_lbl.text = _get_kbm_controls_text()
	help_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	help_lbl.add_theme_font_size_override("font_size", 13)
	_help_overlay.add_child(help_lbl)

	# Top-Center Target Gauge (shows hovered/damaged hostile NPC)
	_target_backdrop = PanelContainer.new()
	_target_backdrop.name = "TargetGauge"
	_target_backdrop.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_target_backdrop.offset_left = -210.0
	_target_backdrop.offset_right = 210.0
	_target_backdrop.offset_top = 18.0
	_target_backdrop.offset_bottom = 94.0
	_target_backdrop.add_theme_stylebox_override("panel", _make_panel_style(Color(1.0, 0.34, 0.24, 0.85)))
	_target_backdrop.visible = false
	_target_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_target_backdrop)

	var tvbox := VBoxContainer.new()
	tvbox.add_theme_constant_override("separation", 4)
	_target_backdrop.add_child(tvbox)

	var thbox := HBoxContainer.new()
	tvbox.add_child(thbox)

	_target_name_label = Label.new()
	_target_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_name_label.add_theme_font_size_override("font_size", 15)
	_target_name_label.modulate = Color(1.0, 0.96, 0.94, 1.0)
	thbox.add_child(_target_name_label)

	_target_faction_label = Label.new()
	_target_faction_label.add_theme_font_size_override("font_size", 12)
	_target_faction_label.modulate = Color(1.0, 0.45, 0.35, 0.95)
	thbox.add_child(_target_faction_label)

	_target_shield_bar = ProgressBar.new()
	_target_shield_bar.custom_minimum_size = Vector2(0, 7)
	_target_shield_bar.show_percentage = false
	_target_shield_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.05, 0.14, 0.22, 0.9)))
	_target_shield_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.14, 0.90, 1.0, 0.98)))
	tvbox.add_child(_target_shield_bar)

	_target_hp_bar = ProgressBar.new()
	_target_hp_bar.custom_minimum_size = Vector2(0, 11)
	_target_hp_bar.show_percentage = false
	_target_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.16, 0.05, 0.06, 0.9)))
	_target_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.95, 0.24, 0.20, 0.98)))
	tvbox.add_child(_target_hp_bar)

	_target_hp_text = Label.new()
	_target_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_target_hp_text.add_theme_font_size_override("font_size", 11)
	_target_hp_text.modulate = Color(0.92, 0.94, 0.98, 0.9)
	tvbox.add_child(_target_hp_text)

	_toast_label = Label.new()
	_toast_label.name = "ToastBanner"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -310.0
	_toast_label.offset_right = 310.0
	_toast_label.offset_top = 104.0
	_toast_label.offset_bottom = 148.0
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_stylebox_override("normal", _make_panel_style(Color(0.22, 0.92, 1.0, 0.88)))
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.visible = false
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_label)

	# Centered sci-fi Stage Complete / Next Objective banner (2.5s transition)
	_stage_banner_panel = PanelContainer.new()
	_stage_banner_panel.name = "StageTransitionBanner"
	_stage_banner_panel.set_anchors_preset(Control.PRESET_CENTER)
	_stage_banner_panel.offset_left = -290.0
	_stage_banner_panel.offset_right = 290.0
	_stage_banner_panel.offset_top = -148.0
	_stage_banner_panel.offset_bottom = -64.0
	var banner_style := _make_panel_style(Color(0.24, 0.94, 1.0, 0.95))
	banner_style.bg_color = Color(0.03, 0.07, 0.14, 0.88)
	banner_style.set_border_width_all(2)
	banner_style.set_content_margin_all(14)
	_stage_banner_panel.add_theme_stylebox_override("panel", banner_style)
	_stage_banner_panel.visible = false
	_stage_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage_banner_panel)

	var sb_vbox := VBoxContainer.new()
	sb_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sb_vbox.add_theme_constant_override("separation", 4)
	_stage_banner_panel.add_child(sb_vbox)

	_stage_banner_title = Label.new()
	_stage_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_banner_title.add_theme_font_size_override("font_size", 22)
	_stage_banner_title.modulate = Color(1.0, 0.86, 0.24)
	sb_vbox.add_child(_stage_banner_title)

	_stage_banner_subtitle = Label.new()
	_stage_banner_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_banner_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_banner_subtitle.add_theme_font_size_override("font_size", 14)
	_stage_banner_subtitle.modulate = Color(0.84, 0.96, 1.0)
	sb_vbox.add_child(_stage_banner_subtitle)

	# Optional armored bar & numeric readout inside BossPanel
	if _boss_backdrop != null:
		var boss_panel := _boss_backdrop.get_node_or_null("BossPanel") as VBoxContainer
		if boss_panel != null:
			_boss_armor_bar = ProgressBar.new()
			_boss_armor_bar.name = "BossArmorBar"
			_boss_armor_bar.custom_minimum_size = Vector2(440, 7)
			_boss_armor_bar.show_percentage = false
			_boss_armor_bar.visible = false
			_boss_armor_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.14, 0.10, 0.04, 0.88)))
			_boss_armor_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(1.0, 0.72, 0.14, 0.96)))
			boss_panel.add_child(_boss_armor_bar)
			var hp_idx := _boss_hp_bar.get_index() if _boss_hp_bar != null else boss_panel.get_child_count() - 1
			boss_panel.move_child(_boss_armor_bar, maxi(0, hp_idx))

			_boss_vitals_label = Label.new()
			_boss_vitals_label.name = "BossVitalsLabel"
			_boss_vitals_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_boss_vitals_label.add_theme_font_size_override("font_size", 11)
			_boss_vitals_label.modulate = Color(0.92, 0.95, 1.0, 0.92)
			boss_panel.add_child(_boss_vitals_label)


func _build_heat_indicator() -> void:
	_heat_panel = PanelContainer.new()
	_heat_panel.name = "CorporateHeatPanel"
	_heat_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_heat_panel.offset_left = -270.0
	_heat_panel.offset_right = -18.0
	_heat_panel.offset_top = 128.0
	_heat_panel.offset_bottom = 204.0
	_heat_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(1.0, 0.36, 0.14, 0.85)))
	_heat_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	_heat_stars_label = Label.new()
	_heat_stars_label.text = "☆☆☆☆☆"
	_heat_stars_label.add_theme_font_size_override("font_size", 16)
	_heat_stars_label.modulate = Color(1.0, 0.56, 0.14)
	hb.add_child(_heat_stars_label)
	_heat_bonus_label = Label.new()
	_heat_bonus_label.text = "+0% LOOT"
	_heat_bonus_label.add_theme_font_size_override("font_size", 11)
	_heat_bonus_label.modulate = Color(1.0, 0.88, 0.32)
	hb.add_child(_heat_bonus_label)
	vb.add_child(hb)

	_heat_state_label = Label.new()
	_heat_state_label.text = ""
	_heat_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heat_state_label.add_theme_font_size_override("font_size", 11)
	_heat_state_label.visible = false
	vb.add_child(_heat_state_label)

	_heat_evade_bar = ProgressBar.new()
	_heat_evade_bar.custom_minimum_size = Vector2(0, 8)
	_heat_evade_bar.max_value = 100.0
	_heat_evade_bar.value = 0.0
	_heat_evade_bar.show_percentage = false
	_heat_evade_bar.visible = false
	_heat_evade_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.10, 0.08, 0.02, 0.9)))
	_heat_evade_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(1.0, 0.84, 0.22, 0.98)))
	vb.add_child(_heat_evade_bar)

	_heat_panel.add_child(vb)
	add_child(_heat_panel)


func _build_sidekick_unlock_banner() -> void:
	_unlock_banner = PanelContainer.new()
	_unlock_banner.name = "SidekickUnlockBanner"
	_unlock_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_unlock_banner.offset_left = -430.0
	_unlock_banner.offset_right = -18.0
	_unlock_banner.offset_top = 186.0
	_unlock_banner.offset_bottom = 304.0
	var sb := _make_panel_style(Color(1.0, 0.82, 0.26, 0.96))
	sb.bg_color = Color(0.04, 0.07, 0.13, 0.94)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_unlock_banner.add_theme_stylebox_override("panel", sb)
	_unlock_banner.visible = false
	_unlock_banner.mouse_entered.connect(func() -> void: _unlock_banner_hovered = true)
	_unlock_banner.mouse_exited.connect(func() -> void: _unlock_banner_hovered = false)
	add_child(_unlock_banner)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	_unlock_banner.add_child(hbox)

	var art_box := PanelContainer.new()
	art_box.custom_minimum_size = Vector2(74, 92)
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	asb.set_corner_radius_all(4)
	art_box.add_theme_stylebox_override("panel", asb)
	hbox.add_child(art_box)

	_unlock_portrait = TextureRect.new()
	_unlock_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_unlock_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_unlock_portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_box.add_child(_unlock_portrait)

	_unlock_badge = Label.new()
	_unlock_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unlock_badge.add_theme_font_size_override("font_size", 18)
	_unlock_badge.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_box.add_child(_unlock_badge)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 3)
	hbox.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "SIDEKICK UNLOCKED"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.modulate = Color(1.0, 0.84, 0.28)
	vbox.add_child(hdr)

	_unlock_title = Label.new()
	_unlock_title.add_theme_font_size_override("font_size", 15)
	_unlock_title.modulate = Color.WHITE
	vbox.add_child(_unlock_title)

	_unlock_sub = Label.new()
	_unlock_sub.add_theme_font_size_override("font_size", 11)
	_unlock_sub.modulate = Color(0.72, 0.90, 1.0)
	vbox.add_child(_unlock_sub)

	_unlock_perk = Label.new()
	_unlock_perk.add_theme_font_size_override("font_size", 11)
	_unlock_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unlock_perk.modulate = Color(0.86, 0.94, 0.98)
	vbox.add_child(_unlock_perk)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	_unlock_equip_btn = Button.new()
	_unlock_equip_btn.text = "Equip Now [Y]"
	_unlock_equip_btn.custom_minimum_size = Vector2(124, 24)
	_unlock_equip_btn.pressed.connect(_equip_unlocked_sidekick)
	btn_row.add_child(_unlock_equip_btn)

	var dismiss_btn := Button.new()
	dismiss_btn.text = "Dismiss"
	dismiss_btn.custom_minimum_size = Vector2(72, 24)
	dismiss_btn.pressed.connect(func() -> void:
		_unlock_banner_timer = 0.0
		_unlock_banner_hovered = false
		_unlock_banner.visible = false
	)
	btn_row.add_child(dismiss_btn)


func show_sidekick_unlock_banner(data: Dictionary, duration: float = 9.0) -> void:
	if _unlock_banner == null or data.is_empty():
		return
	var sid := str(data.get("id", ""))
	if sid.is_empty():
		return
	_unlock_banner_id = sid
	_unlock_banner_hovered = false
	var accent: Color = Color.from_string(str(data.get("accent_color", "#FFD166")), Color(1.0, 0.82, 0.26))
	var sb := _make_panel_style(accent)
	sb.bg_color = Color(0.04, 0.07, 0.13, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_unlock_banner.add_theme_stylebox_override("panel", sb)

	var num_lbl := str(data.get("number_label", ""))
	var sname := str(data.get("name", sid))
	if _unlock_title != null:
		_unlock_title.text = "%s %s" % [num_lbl, sname]
		_unlock_title.modulate = accent
	if _unlock_sub != null:
		_unlock_sub.text = "%s  •  %s  •  %s" % [str(data.get("role", "Vanguard")), str(data.get("era", "")), str(data.get("home_state", ""))]
	if _unlock_perk != null:
		_unlock_perk.text = "%s: %s" % [str(data.get("perk_name", "")), str(data.get("perk_description", ""))]

	var tex := SidekickCatalogScript.load_portrait_texture(sid)
	if _unlock_portrait != null:
		_unlock_portrait.texture = tex
		_unlock_portrait.visible = tex != null
	if _unlock_badge != null:
		_unlock_badge.text = num_lbl
		_unlock_badge.modulate = accent
		_unlock_badge.visible = tex == null

	_unlock_banner_timer = maxf(duration, 2.0)
	_unlock_banner.modulate = Color.WHITE
	_unlock_banner.visible = true


func _equip_unlocked_sidekick() -> void:
	if _unlock_banner_id.is_empty():
		return
	var sid := _unlock_banner_id
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("set_active_sidekick"):
		scene.call("set_active_sidekick", sid)
	_unlock_banner_timer = 0.0
	_unlock_banner_hovered = false
	if _unlock_banner != null:
		_unlock_banner.visible = false
	show_toast("Equipped %s!" % sid.replace("_", " ").to_upper(), 3.0)


func update_heat(level: int, loot_bonus_pct: int) -> void:
	if _heat_panel == null or _heat_stars_label == null or _heat_bonus_label == null:
		return
	var clamped := clampi(level, 0, 5)
	_heat_panel.visible = clamped > 0
	var filled := ""
	for i in range(5):
		filled += "★" if i < clamped else "☆"
	_heat_stars_label.text = "HEAT " + filled
	_heat_stars_label.modulate = Color(1.0, 0.22, 0.18) if clamped >= 5 else Color(1.0, 0.62, 0.18)
	_heat_bonus_label.text = "+%d%% LOOT" % loot_bonus_pct
	if clamped <= 0:
		_pursuit_state = "clear"
		_pursuit_evade_progress = 0.0
		if _heat_state_label != null:
			_heat_state_label.visible = false
		if _heat_evade_bar != null:
			_heat_evade_bar.visible = false


func update_pursuit(state: String, evade_progress: float, heat_level: int) -> void:
	_pursuit_state = state.to_lower().strip_edges()
	_pursuit_evade_progress = clampf(evade_progress, 0.0, 1.0)
	if _heat_panel == null:
		return
	if heat_level <= 0 or _pursuit_state == "clear":
		_heat_panel.visible = heat_level > 0
		if _heat_state_label != null:
			_heat_state_label.visible = false
		if _heat_evade_bar != null:
			_heat_evade_bar.visible = false
		return
	_heat_panel.visible = true
	if _pursuit_state == "spotted":
		if _heat_state_label != null:
			_heat_state_label.text = "COMPLIANCE ALERT — PURSUED"
			_heat_state_label.modulate = Color(1.0, 0.28, 0.22)
			_heat_state_label.visible = true
		if _heat_evade_bar != null:
			_heat_evade_bar.visible = false
	elif _pursuit_state == "evading":
		if _heat_state_label != null:
			_heat_state_label.text = "EVADING  %d%%" % int(round(_pursuit_evade_progress * 100.0))
			_heat_state_label.modulate = Color(1.0, 0.86, 0.24)
			_heat_state_label.visible = true
		if _heat_evade_bar != null:
			_heat_evade_bar.visible = true
			_heat_evade_bar.value = _pursuit_evade_progress * 100.0


func show_evasion_toast(xp_bonus: int, credit_bonus: int) -> void:
	show_stage_banner(
		"COMPLIANCE EVADED",
		"EVASION BONUS: +%d XP  |  +%d CR" % [xp_bonus, credit_bonus],
		3.0
	)
	show_toast("COMPLIANCE EVADED — +%d XP  |  +%d CR" % [xp_bonus, credit_bonus], 4.5)


func _tick_heat_pursuit_pulse(delta: float) -> void:
	if _heat_panel == null or not _heat_panel.visible:
		return
	if _pursuit_state == "spotted":
		_pursuit_pulse_time += delta
		var wave := 0.5 + 0.5 * sin(_pursuit_pulse_time * 10.0)
		var col := Color(1.0, 0.20, 0.20).lerp(Color(0.18, 0.90, 1.0), wave)
		_heat_panel.add_theme_stylebox_override("panel", _make_panel_style(col))
		if _heat_stars_label != null:
			_heat_stars_label.modulate = col
	elif _pursuit_state == "evading":
		_pursuit_pulse_time += delta
		var wave := 0.5 + 0.5 * sin(_pursuit_pulse_time * 6.0)
		var gold := Color(0.95, 0.72, 0.14).lerp(Color(1.0, 0.96, 0.55), wave)
		_heat_panel.add_theme_stylebox_override("panel", _make_panel_style(gold))
		if _heat_stars_label != null:
			_heat_stars_label.modulate = gold


func update_sidekick_hud(snapshot: Dictionary) -> void:
	if _sidekick_panel == null:
		return
	if snapshot.is_empty():
		_sidekick_panel.visible = false
		return
	_sidekick_panel.visible = true
	var accent: Color = snapshot.get("accent", Color(0.24, 0.92, 1.0)) as Color
	_sidekick_panel.add_theme_stylebox_override("panel", _make_panel_style(accent))
	if _sidekick_name_label != null:
		_sidekick_name_label.text = str(snapshot.get("name", "SIDEKICK"))
		_sidekick_name_label.modulate = accent
	if _sidekick_status_label != null:
		_sidekick_status_label.text = str(snapshot.get("status", "ONLINE"))
	if _sidekick_hp_bar != null:
		var max_hp := maxf(float(snapshot.get("max_hp", 100.0)), 1.0)
		var cur_hp := clampf(float(snapshot.get("hp", max_hp)), 0.0, max_hp)
		_sidekick_hp_bar.max_value = max_hp
		_sidekick_hp_bar.value = cur_hp
		var fill_col := Color(1.0, 0.28, 0.22) if bool(snapshot.get("downed", false)) else accent
		_sidekick_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(fill_col))


func update_shield_system_hud(core_name: String, holo_active: bool, holo_pct: float, amp_ready: bool = false) -> void:
	if _shield_sys_label == null:
		return
	var core_txt := core_name.to_upper() if not core_name.is_empty() else "NONE"
	if amp_ready:
		core_txt += " [AMP]"
	var state_txt := "ON" if holo_active else "[X]"
	_shield_sys_label.text = "CORE: %s  |  %s HOLO %d%%" % [core_txt, state_txt, int(round(clampf(holo_pct, 0.0, 100.0)))]
	var border := Color(1.0, 0.32, 0.22, 0.85) if holo_pct < 25.0 else (Color(1.0, 0.72, 0.16, 0.85) if holo_pct < 55.0 else Color(0.18, 0.92, 1.0, 0.85))
	_shield_sys_label.add_theme_stylebox_override("normal", _make_panel_style(border))


func set_camera_mode_display(mode_index: int, shoulder_sign: float, flash: bool = false) -> void:
	_last_camera_mode_idx = clampi(mode_index, 0, 2)
	_last_camera_shoulder_sign = shoulder_sign
	if _camera_mode_pill == null:
		return
	var cam_key := "[R3]" if _input_mode == "gamepad" else "[F4]"
	var side := "R" if shoulder_sign >= 0.0 else "L"
	match _last_camera_mode_idx:
		1:
			_camera_mode_pill.text = "%s CAM: 3RD SHOULDER (%s)  |  [F6] SWAP" % [cam_key, side]
		2:
			_camera_mode_pill.text = "%s CAM: 3RD WIDE (%s)  |  [F6] SWAP" % [cam_key, side]
		_:
			_camera_mode_pill.text = "%s CAM: 1ST PERSON" % cam_key
	if flash:
		_camera_pill_flash_timer = 0.65
		_camera_mode_pill.add_theme_stylebox_override("normal", _make_panel_style(Color(0.45, 1.0, 1.0, 1.0)))
		_camera_mode_pill.modulate = Color(0.55, 1.0, 1.0)
	elif _camera_pill_flash_timer <= 0.0:
		_camera_mode_pill.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.85, 1.0, 0.65)))
		_camera_mode_pill.modulate = Color.WHITE


func update_vehicle_hud(mounted: bool, boost_pct: float, jump_pct: float, shield_pct: float) -> void:
	if _vehicle_bar == null:
		return
	_vehicle_bar.visible = mounted
	if mounted:
		_vehicle_boost_lbl.text = "BOOST %d%%" % int(round(clampf(boost_pct, 0.0, 100.0)))
		_vehicle_jump_lbl.text = "JUMP %d%%" % int(round(clampf(jump_pct, 0.0, 100.0)))
		_vehicle_shield_lbl.text = "SHD %d%%" % int(round(clampf(shield_pct, 0.0, 100.0)))


func pulse_reticle(amount: float = 0.45) -> void:
	_reticle_expand = clampf(_reticle_expand + amount, 0.0, 1.65)
	if _feedback_overlay != null:
		_feedback_overlay.queue_redraw()


func show_hitmarker(is_crit: bool = false, element_name: String = "KINETIC", is_kill: bool = false, is_boss_kill: bool = false) -> void:
	_hitmarker_crit = is_crit
	_hitmarker_double_ring = (is_crit and is_kill) or is_boss_kill
	_hitmarker_boss_kill = is_boss_kill
	_hitmarker_duration = 0.42 if is_boss_kill else (0.32 if _hitmarker_double_ring else (0.22 if is_crit else 0.13))
	_hitmarker_timer = _hitmarker_duration
	_hitmarker_color = ELEMENT_COLORS.get(element_name.to_upper(), Color.WHITE)
	if is_kill or is_boss_kill:
		pulse_reticle(1.15 if is_boss_kill else 0.85)
	elif is_crit:
		pulse_reticle(0.55)
	if _feedback_overlay != null:
		_feedback_overlay.queue_redraw()


## Projects a 3D hit location to screen space and floats a rising damage number.
## White for normal kinetic hits, larger gold/orange pop-scale for CRIT!, element-tinted for elements/status ticks.
func spawn_floating_damage(world_pos: Vector3, amount: float, is_crit: bool = false, element_name: String = "KINETIC", is_status_tick: bool = false) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos):
		return
	var screen_pos := cam.unproject_position(world_pos)
	var lbl := Label.new()
	var dmg_int := maxi(1, int(round(amount)))
	if is_crit:
		lbl.text = "%d CRIT!" % dmg_int
	else:
		lbl.text = str(dmg_int)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var font_sz := 26 if is_crit else (14 if is_status_tick else 18)
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_constant_override("outline_size", 5 if is_crit else 3)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.90))
	var col: Color
	if is_crit:
		col = Color(1.0, 0.78, 0.14)
	elif is_status_tick or element_name.to_upper() != "KINETIC":
		col = CombatVFX.get_element_color(element_name)
	else:
		col = Color(0.97, 0.98, 1.0)
	lbl.modulate = col
	lbl.pivot_offset = Vector2(36.0 if is_crit else 20.0, 14.0)
	lbl.scale = Vector2(1.55, 1.55) if is_crit else (Vector2(0.92, 0.92) if is_status_tick else Vector2(1.12, 1.12))
	lbl.position = screen_pos + Vector2(randf_range(-20.0, 20.0), -22.0 if is_crit else -16.0)
	add_child(lbl)
	_floating_damage_entries.append({
		"label": lbl,
		"age": 0.0,
		"lifetime": 0.86 if is_crit else (0.58 if is_status_tick else 0.64),
		"vel": Vector2(randf_range(-26.0, 26.0), -86.0 if is_crit else (-44.0 if is_status_tick else -66.0)),
		"color": col,
		"is_crit": is_crit,
		"is_status": is_status_tick,
	})


func _tick_floating_damage(delta: float) -> void:
	for i in range(_floating_damage_entries.size() - 1, -1, -1):
		var entry: Dictionary = _floating_damage_entries[i]
		var lbl := entry.get("label") as Label
		if lbl == null or not is_instance_valid(lbl):
			_floating_damage_entries.remove_at(i)
			continue
		var age := float(entry["age"]) + delta
		var lifetime := float(entry["lifetime"])
		if age >= lifetime:
			lbl.queue_free()
			_floating_damage_entries.remove_at(i)
			continue
		entry["age"] = age
		var t := clampf(age / lifetime, 0.0, 1.0)
		var vel: Vector2 = entry["vel"]
		lbl.position += vel * delta
		entry["vel"] = Vector2(vel.x * 0.93, vel.y * 0.95)
		var is_crit := bool(entry.get("is_crit", false))
		if is_crit:
			var pop_t := clampf(age / 0.16, 0.0, 1.0)
			var s := lerpf(1.62, 1.06, 1.0 - pow(1.0 - pop_t, 3.0))
			lbl.scale = Vector2(s, s)
		elif not bool(entry.get("is_status", false)):
			var pop_n := clampf(age / 0.10, 0.0, 1.0)
			var sn := lerpf(1.16, 0.98, pop_n)
			lbl.scale = Vector2(sn, sn)
		var col: Color = entry["color"]
		var alpha := clampf(1.0 - pow(t, 1.8), 0.0, 1.0)
		lbl.modulate = Color(col.r, col.g, col.b, alpha)


func _ensure_waypoint_label(key: String, color: Color) -> Label:
	if _waypoint_labels.has(key):
		return _waypoint_labels[key] as Label
	var lbl := Label.new()
	lbl.name = "Waypoint_%s" % key
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	lbl.modulate = color
	lbl.visible = false
	add_child(lbl)
	_waypoint_labels[key] = lbl
	return lbl


func _update_3d_waypoints() -> void:
	var vp := get_viewport()
	if vp == null or get_tree() == null:
		return
	var cam := vp.get_camera_3d()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if cam == null or player == null or not is_instance_valid(player) or not player.is_inside_tree():
		for k in _waypoint_labels:
			var l := _waypoint_labels[k] as Label
			if l != null:
				l.visible = false
		return
	var vp_size := vp.get_visible_rect().size
	var origin := player.global_position
	var targets := [
		{"key": "obj", "icon": "◆ OBJ", "col": Color(1.0, 0.88, 0.20), "groups": ["objectives", "uplink_zones", "relay_towers"], "filter_hack": false},
		{"key": "hack", "icon": "⬡ HACK", "col": Color(1.0, 0.62, 0.16), "groups": ["hackable_terminals"], "filter_hack": true},
		{"key": "bike", "icon": "▲ BIKE", "col": Color(0.18, 0.95, 1.0), "groups": ["hover_bike"], "filter_hack": false},
	]
	for t in targets:
		var lbl := _ensure_waypoint_label(str(t["key"]), t["col"] as Color)
		var nearest: Node3D = null
		var best_dist := INF
		for g in (t["groups"] as Array):
			for n in get_tree().get_nodes_in_group(str(g)):
				if not (n is Node3D) or not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
					continue
				if bool(t["filter_hack"]) and (bool(n.get("_completed")) or bool(n.get("_hacking"))):
					continue
				var d := origin.distance_to((n as Node3D).global_position)
				if d < best_dist:
					best_dist = d
					nearest = n as Node3D
		if nearest == null or best_dist < 4.5:
			lbl.visible = false
			continue
		var world_pt := nearest.global_position + Vector3(0.0, 2.6, 0.0)
		var behind := cam.is_position_behind(world_pt)
		var screen_pt := cam.unproject_position(world_pt)
		if behind:
			screen_pt = Vector2(vp_size.x - screen_pt.x, vp_size.y - 44.0)
		var pad := 44.0
		screen_pt.x = clampf(screen_pt.x, pad, maxf(pad, vp_size.x - pad - 80.0))
		screen_pt.y = clampf(screen_pt.y, pad, maxf(pad, vp_size.y - pad - 24.0))
		lbl.visible = true
		lbl.text = "%s\n%dm" % [str(t["icon"]), int(round(best_dist))]
		lbl.position = screen_pt - Vector2(36.0, 18.0)


func show_damage_direction(angle_rad: float, is_shield: bool = false) -> void:
	_damage_arc_angle = angle_rad
	_damage_arc_timer = 0.65
	if _damage_arcs.size() >= 4:
		_damage_arcs.remove_at(0)
	var arc_col := Color(0.16, 0.90, 1.0) if is_shield else Color(1.0, 0.20, 0.16)
	_damage_arcs.append({
		"angle": angle_rad,
		"age": 0.0,
		"life": 0.65,
		"color": arc_col,
	})
	if _feedback_overlay != null:
		_feedback_overlay.queue_redraw()


func pulse_damage_vignette(hit_shield: bool, hit_hp: bool, intensity: float = 0.9) -> void:
	var amp := clampf(intensity, 0.35, 1.0)
	if hit_hp:
		_hp_vignette_alpha = maxf(_hp_vignette_alpha, amp)
	if hit_shield:
		_shield_vignette_alpha = maxf(_shield_vignette_alpha, amp)
	if _feedback_overlay != null:
		_feedback_overlay.queue_redraw()


## Computes the attacker angle relative to the active camera forward vector and flashes directional arc + vignette.
func show_damage_from_world(attacker_pos: Vector3, hit_shield: bool = false, hit_hp: bool = false) -> void:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			var to_attacker := attacker_pos - cam.global_position
			to_attacker.y = 0.0
			if to_attacker.length_squared() > 0.001:
				var fwd := -cam.global_transform.basis.z
				fwd.y = 0.0
				fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
				var right := cam.global_transform.basis.x
				right.y = 0.0
				right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
				var n_to := to_attacker.normalized()
				var rel_angle := atan2(n_to.dot(right), n_to.dot(fwd))
				show_damage_direction(rel_angle, hit_shield and not hit_hp)
	pulse_damage_vignette(hit_shield, hit_hp, 1.0 if hit_hp else 0.8)


func update_ability_cooldown(ability_id: String, remaining: float) -> void:
	var lbl := _ability_labels.get(ability_id) as Label
	if lbl == null:
		return
	var key_map := {"hijack": "Q", "emp": "F", "ping": "C"}
	var name_map := {"hijack": "LOCK", "emp": "EMP", "ping": "PING"}
	var k := str(key_map.get(ability_id, "?"))
	var n := str(name_map.get(ability_id, ability_id.to_upper()))
	if remaining <= 0.05:
		lbl.text = "[%s] %s" % [k, n]
		lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	else:
		lbl.text = "[%s] %.1fs" % [k, remaining]
		lbl.modulate = Color(0.55, 0.62, 0.72, 0.75)


func update_overclock_energy(current: float, max_val: float = 100.0) -> void:
	if _overclock_bar != null:
		_overclock_bar.max_value = maxf(max_val, 1.0)
		_overclock_bar.value = clampf(current, 0.0, _overclock_bar.max_value)
	if _overclock_label != null:
		var ready := current >= 25.0
		_overclock_label.text = "[Q] OVC %d" % int(round(clampf(current, 0.0, max_val)))
		_overclock_label.modulate = Color(0.26, 0.96, 1.0) if ready else Color(0.55, 0.68, 0.76)


func update_vitals(hp: float, max_hp: float, shield: float, max_shield: float) -> void:
	if _last_shield > 0.0 and shield <= 0.0:
		_shield_break_flash = 1.0
	_last_shield = shield
	if _hp_bar:
		_hp_bar.max_value = maxf(max_hp, 1.0)
		_hp_bar.value = clampf(hp, 0.0, _hp_bar.max_value)
	if _hp_text:
		_hp_text.text = "HP  %d / %d" % [int(round(hp)), int(round(max_hp))]
	if _shield_bar:
		_shield_bar.max_value = maxf(max_shield, 1.0)
		_shield_bar.value = clampf(shield, 0.0, _shield_bar.max_value)
	if _shield_text:
		_shield_text.text = "SHD  %d / %d" % [int(round(shield)), int(round(max_shield))]


func sync_loadout(slot_list: Array, current_index: int) -> void:
	active_slot = clampi(current_index, 0, 3)
	for i in range(4):
		if i < slot_list.size() and slot_list[i] is Dictionary:
			slots[i] = (slot_list[i] as Dictionary).duplicate()
		else:
			slots[i] = {"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0}
	_refresh_slot_ui()


func update_region_readout(hub_name: String, biome_label: String) -> void:
	if _mission_label:
		_mission_label.text = "SECTOR: %s // %s" % [hub_name.to_upper(), biome_label.to_upper()]


func update_mission_tracker(objective_text: String, relay_progress: String = "", stock_price: float = -1.0) -> void:
	_main_objective_text = objective_text
	if _mission_label:
		var text := objective_text
		if not relay_progress.is_empty():
			text += "\nRELAY CHAIN: %s" % relay_progress
		if not _side_objective_text.is_empty():
			text += "\n%s" % _side_objective_text
		_mission_label.text = text
	if _stock_label:
		if stock_price >= 0.0:
			_stock_label.visible = true
			_stock_label.text = "OMNI  $%.2f  ▼" % stock_price
		else:
			_stock_label.visible = false


func update_side_mission_tracker(side_text: String) -> void:
	_side_objective_text = side_text
	update_mission_tracker(_main_objective_text)


func _refresh_slot_ui() -> void:
	for i in range(4):
		var lbl := _slot_labels[i]
		if lbl == null:
			continue
		var s: Dictionary = slots[i]
		var elem := str(s.get("element", "KINETIC")).to_upper()
		var short_name: String = str(ELEMENT_SHORT.get(elem, elem.left(4)))
		var col: Color = ELEMENT_COLORS.get(elem, Color.WHITE)
		var mod_tags_v: Variant = s.get("mod_tags", [])
		var mod_badge := ""
		if mod_tags_v is Array and not (mod_tags_v as Array).is_empty():
			mod_badge = " ·" + str((mod_tags_v as Array).size()) + "M"
		lbl.text = "[%d] %s%s" % [i + 1, short_name, mod_badge]
		var elem_tex := UIArtCatalog.get_element_emblem(elem)
		var icon_node := lbl.get_node_or_null("ElemEmblemIcon") as TextureRect
		if icon_node == null and elem_tex != null:
			icon_node = TextureRect.new()
			icon_node.name = "ElemEmblemIcon"
			icon_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_node.custom_minimum_size = Vector2(18.0, 18.0)
			icon_node.size = Vector2(18.0, 18.0)
			icon_node.position = Vector2(3.0, 3.0)
			icon_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.add_child(icon_node)
		if icon_node != null:
			icon_node.texture = elem_tex
			icon_node.visible = (elem_tex != null)
		var card := StyleBoxFlat.new()
		card.bg_color = Color(0.08, 0.13, 0.22, 0.92) if i == active_slot else Color(0.04, 0.06, 0.11, 0.65)
		card.border_color = col if i == active_slot else Color(col.r, col.g, col.b, 0.35)
		card.set_border_width_all(2 if i == active_slot else 1)
		card.set_corner_radius_all(3)
		card.set_content_margin_all(5)
		lbl.add_theme_stylebox_override("normal", card)
		lbl.modulate = col if i == active_slot else Color(col.r, col.g, col.b, 0.68)
	if _ammo_label:
		var cur: Dictionary = slots[active_slot]
		var tags_arr: Variant = cur.get("mod_tags", [])
		var tags_str := ""
		if tags_arr is Array and not (tags_arr as Array).is_empty():
			var joined: Array[String] = []
			for t in (tags_arr as Array):
				joined.append(str(t))
			tags_str = "  [%s]" % "·".join(joined)
		_ammo_label.text = "%d / %d%s" % [int(cur.get("ammo", 0)), int(cur.get("reserve", 0)), tags_str]


func set_prompt(prompt_text: String) -> void:
	_raw_prompt_text = prompt_text.strip_edges()
	if _prompt_label == null:
		return
	var display_txt := _raw_prompt_text
	if _input_mode == "gamepad" and not display_txt.is_empty():
		display_txt = display_txt.replace("[E]", "[X]")
	_prompt_label.text = display_txt
	_prompt_label.visible = not display_txt.is_empty()


func toggle_controls_help() -> void:
	if _help_overlay != null:
		_help_overlay.visible = not _help_overlay.visible


func show_toast(message: String, duration: float = 4.2) -> void:
	if _toast_label == null or message.strip_edges().is_empty():
		return
	_toast_label.text = message.strip_edges()
	_toast_label.visible = true
	_toast_label.modulate = Color.WHITE
	_toast_timer = maxf(duration, 1.0)


func show_log(message: String) -> void:
	show_toast(message, 4.0)


func set_mission(mission_title: String, objective_text: String) -> void:
	update_mission_tracker("%s — %s" % [mission_title, objective_text])


func get_minimap() -> TacticalMinimap:
	return get_node_or_null("TacticalMinimap") as TacticalMinimap


func show_stage_banner(completed_text: String, next_objective_text: String, duration: float = 2.5) -> void:
	if _stage_banner_panel == null:
		return
	if _stage_banner_title != null:
		_stage_banner_title.text = completed_text.to_upper()
	if _stage_banner_subtitle != null:
		_stage_banner_subtitle.text = next_objective_text
	_stage_banner_duration = maxf(duration, 1.0)
	_stage_banner_timer = _stage_banner_duration
	_stage_banner_panel.visible = true
	_stage_banner_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)


func show_boss_bar(boss_name: String, hp: float, max_hp: float, shield: float = 0.0, max_shield: float = 0.0, accent: Color = Color(1.0, 0.35, 0.2), armor: float = 0.0, max_armor: float = 0.0) -> void:
	if _boss_backdrop == null:
		return
	_boss_backdrop.visible = true
	_boss_backdrop.add_theme_stylebox_override("panel", _make_panel_style(accent))
	if _boss_name_label != null:
		_boss_name_label.text = boss_name.to_upper()
		_boss_name_label.modulate = accent
	if _boss_hp_bar != null:
		_boss_hp_bar.max_value = maxf(max_hp, 1.0)
		_boss_hp_bar.value = clampf(hp, 0.0, _boss_hp_bar.max_value)
		_boss_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(accent))
	if _boss_shield_bar != null:
		_boss_shield_bar.visible = max_shield > 0.0
		_boss_shield_bar.max_value = maxf(max_shield, 1.0)
		_boss_shield_bar.value = clampf(shield, 0.0, _boss_shield_bar.max_value)
	if _boss_armor_bar != null:
		_boss_armor_bar.visible = max_armor > 0.0
		_boss_armor_bar.max_value = maxf(max_armor, 1.0)
		_boss_armor_bar.value = clampf(armor, 0.0, _boss_armor_bar.max_value)
	if _boss_vitals_label != null:
		var parts: Array[String] = []
		if max_shield > 0.0:
			parts.append("SHD %d/%d" % [int(ceil(shield)), int(ceil(max_shield))])
		if max_armor > 0.0:
			parts.append("ARM %d/%d" % [int(ceil(armor)), int(ceil(max_armor))])
		parts.append("HP %d/%d" % [int(ceil(hp)), int(ceil(max_hp))])
		_boss_vitals_label.text = "  |  ".join(parts)


func hide_boss_bar() -> void:
	if _boss_backdrop != null:
		_boss_backdrop.visible = false


func show_target_gauge(target_node: Node, duration: float = 2.5) -> void:
	if _target_backdrop == null or target_node == null or not is_instance_valid(target_node):
		return
	var h := target_node.get("health") as Node
	if h == null:
		return
	var max_hp := float(h.get("max_bio")) if h.get("max_bio") != null else float(h.get("max_health"))
	var hp := float(h.get("current_bio")) if h.get("current_bio") != null else float(h.get("current_health"))
	var max_shd := float(h.get("max_shield")) if h.get("max_shield") != null else 0.0
	var shd := float(h.get("current_shield")) if h.get("current_shield") != null else 0.0

	var t_name := ""
	if target_node.has_method("get_display_name"):
		t_name = str(target_node.call("get_display_name"))
	elif target_node.get("display_name") != null and not str(target_node.get("display_name")).is_empty():
		t_name = str(target_node.get("display_name"))
	elif target_node.get("enemy_id") != null:
		t_name = str(target_node.get("enemy_id")).replace("_", " ").capitalize()
	else:
		t_name = target_node.name

	var faction := str(target_node.get("faction")) if target_node.get("faction") != null else "HOSTILE"
	_target_backdrop.visible = true
	_target_hide_timer = duration
	if _target_name_label != null:
		_target_name_label.text = t_name.to_upper()
	if _target_faction_label != null:
		_target_faction_label.text = "[%s]" % faction.to_upper()
		_target_faction_label.modulate = Color(0.18, 0.92, 1.0) if faction == "ALLY" else Color(1.0, 0.36, 0.26)
	if _target_shield_bar != null:
		_target_shield_bar.visible = max_shd > 0.0
		_target_shield_bar.max_value = maxf(max_shd, 1.0)
		_target_shield_bar.value = clampf(shd, 0.0, _target_shield_bar.max_value)
	if _target_hp_bar != null:
		_target_hp_bar.max_value = maxf(max_hp, 1.0)
		_target_hp_bar.value = clampf(hp, 0.0, _target_hp_bar.max_value)
		var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		var fill_col := Color(1.0, 0.16, 0.14) if ratio < 0.35 else (Color(1.0, 0.62, 0.14) if ratio < 0.7 else Color(0.95, 0.24, 0.20))
		_target_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(fill_col))
	if _target_hp_text != null:
		if max_shd > 0.0:
			_target_hp_text.text = "SHD %d/%d  |  HP %d/%d" % [int(ceil(shd)), int(ceil(max_shd)), int(ceil(hp)), int(ceil(max_hp))]
		else:
			_target_hp_text.text = "HP %d / %d" % [int(ceil(hp)), int(ceil(max_hp))]


func hide_target_gauge() -> void:
	_target_hide_timer = 0.0
	if _target_backdrop != null:
		_target_backdrop.visible = false


func _load_gatto_ticker_setting() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		_gatto_ticker_enabled = bool(cfg.get_value("hud", "gatto_feed_ticker_enabled", true))
	else:
		_gatto_ticker_enabled = true


func _build_phase4_overlays() -> void:
	# Pirate Radio Station Pill (bottom-right above LoadoutBackdrop, only visible in vehicle)
	_radio_pill_panel = PanelContainer.new()
	_radio_pill_panel.name = "PirateRadioPill"
	_radio_pill_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_radio_pill_panel.offset_left = -384.0
	_radio_pill_panel.offset_right = -24.0
	_radio_pill_panel.offset_top = -176.0
	_radio_pill_panel.offset_bottom = -126.0
	var rsb := _make_panel_style(Color(0.22, 0.94, 1.0, 0.85))
	rsb.set_content_margin_all(7)
	_radio_pill_panel.add_theme_stylebox_override("panel", rsb)
	_radio_pill_panel.visible = false
	_radio_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_radio_pill_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 1)
	_radio_pill_panel.add_child(rv)

	_radio_station_label = Label.new()
	_radio_station_label.text = "[ / ]  REBEL SYNTH"
	_radio_station_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio_station_label.add_theme_font_size_override("font_size", 12)
	_radio_station_label.modulate = Color(0.22, 0.94, 1.0)
	rv.add_child(_radio_station_label)

	_radio_track_label = Label.new()
	_radio_track_label.text = "Neon Asphalt Drift"
	_radio_track_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio_track_label.clip_text = true
	_radio_track_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_radio_track_label.add_theme_font_size_override("font_size", 11)
	_radio_track_label.modulate = Color(0.86, 0.92, 0.98)
	rv.add_child(_radio_track_label)

	# Breaking-News Radio Chyron (right above Radio Pill, only while driving)
	_radio_chyron_panel = PanelContainer.new()
	_radio_chyron_panel.name = "RadioBulletinChyron"
	_radio_chyron_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_radio_chyron_panel.offset_left = -416.0
	_radio_chyron_panel.offset_right = -24.0
	_radio_chyron_panel.offset_top = -246.0
	_radio_chyron_panel.offset_bottom = -182.0
	var csb := _make_panel_style(Color(1.0, 0.78, 0.22, 0.95))
	csb.bg_color = Color(0.08, 0.05, 0.03, 0.90)
	csb.set_border_width_all(2)
	csb.set_content_margin_all(8)
	_radio_chyron_panel.add_theme_stylebox_override("panel", csb)
	_radio_chyron_panel.visible = false
	_radio_chyron_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_radio_chyron_panel)

	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 8)
	_radio_chyron_panel.add_child(ch_row)

	_radio_chyron_avatar = TextureRect.new()
	_radio_chyron_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_radio_chyron_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_radio_chyron_avatar.custom_minimum_size = Vector2(36.0, 36.0)
	_radio_chyron_avatar.visible = false
	ch_row.add_child(_radio_chyron_avatar)

	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 2)
	ch_row.add_child(cv)

	_radio_chyron_header = Label.new()
	_radio_chyron_header.text = "● BREAKING BULLETIN"
	_radio_chyron_header.add_theme_font_size_override("font_size", 11)
	_radio_chyron_header.modulate = Color(1.0, 0.80, 0.22)
	cv.add_child(_radio_chyron_header)

	_radio_chyron_body = Label.new()
	_radio_chyron_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_chyron_body.add_theme_font_size_override("font_size", 11)
	_radio_chyron_body.modulate = Color(0.98, 0.96, 0.92)
	cv.add_child(_radio_chyron_body)

	# GattoFeed Breaking-News Ticker strip (top-left below TacticalMinimap, toggleable in Settings)
	_gatto_ticker_panel = PanelContainer.new()
	_gatto_ticker_panel.name = "GattoFeedTicker"
	_gatto_ticker_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_gatto_ticker_panel.offset_left = 20.0
	_gatto_ticker_panel.offset_right = 382.0
	_gatto_ticker_panel.offset_top = 180.0
	_gatto_ticker_panel.offset_bottom = 224.0
	var tsb := _make_panel_style(Color(0.22, 0.96, 0.72, 0.90))
	tsb.bg_color = Color(0.03, 0.08, 0.11, 0.90)
	tsb.set_content_margin_all(7)
	_gatto_ticker_panel.add_theme_stylebox_override("panel", tsb)
	_gatto_ticker_panel.visible = false
	_gatto_ticker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gatto_ticker_panel)

	_gatto_ticker_label = Label.new()
	_gatto_ticker_label.text = ""
	_gatto_ticker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gatto_ticker_label.add_theme_font_size_override("font_size", 11)
	_gatto_ticker_label.modulate = Color(0.88, 1.0, 0.95)
	_gatto_ticker_panel.add_child(_gatto_ticker_label)

	# Compact Time + Weather readout beside TacticalMinimap (top-left)
	_atmosphere_panel = PanelContainer.new()
	_atmosphere_panel.name = "AtmosphereReadout"
	_atmosphere_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_atmosphere_panel.offset_left = 178.0
	_atmosphere_panel.offset_right = 342.0
	_atmosphere_panel.offset_top = 20.0
	_atmosphere_panel.offset_bottom = 50.0
	var asb := _make_panel_style(Color(0.24, 0.86, 1.0, 0.62))
	asb.bg_color = Color(0.04, 0.07, 0.12, 0.72)
	asb.set_content_margin_all(5)
	_atmosphere_panel.add_theme_stylebox_override("panel", asb)
	_atmosphere_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_atmosphere_panel)

	_atmosphere_label = Label.new()
	_atmosphere_label.text = "16:30 // CLEAR"
	_atmosphere_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_atmosphere_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_atmosphere_label.add_theme_font_size_override("font_size", 11)
	_atmosphere_label.modulate = Color(0.92, 0.96, 1.0, 0.92)
	_atmosphere_panel.add_child(_atmosphere_label)

	# Compact F10 Performance Overlay (top-right, cleanly below location/mission badge)
	_perf_panel = PanelContainer.new()
	_perf_panel.name = "PerformanceOverlay"
	_perf_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_perf_panel.offset_left = -310.0
	_perf_panel.offset_right = -18.0
	_perf_panel.offset_top = 120.0
	_perf_panel.offset_bottom = 216.0
	var psb := _make_panel_style(Color(0.20, 0.96, 0.62, 0.85))
	psb.bg_color = Color(0.02, 0.05, 0.08, 0.84)
	psb.set_content_margin_all(8)
	_perf_panel.add_theme_stylebox_override("panel", psb)
	_perf_panel.visible = _perf_overlay_enabled
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_perf_panel)

	_perf_label = Label.new()
	_perf_label.name = "PerformanceLabel"
	_perf_label.add_theme_font_size_override("font_size", 11)
	_perf_label.modulate = Color(0.76, 1.0, 0.88, 0.96)
	_perf_panel.add_child(_perf_label)
	_refresh_perf_overlay()


func _load_perf_overlay_setting() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		_perf_overlay_enabled = bool(cfg.get_value("video", "show_fps_overlay", false))
	else:
		_perf_overlay_enabled = false
	if _perf_panel != null:
		_perf_panel.visible = _perf_overlay_enabled
	if _heat_panel != null:
		_heat_panel.offset_top = 224.0 if _perf_overlay_enabled else 128.0
		_heat_panel.offset_bottom = 300.0 if _perf_overlay_enabled else 204.0
	if _perf_overlay_enabled:
		_refresh_perf_overlay()


func _persist_perf_overlay_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("video", "show_fps_overlay", _perf_overlay_enabled)
	cfg.save("user://settings.cfg")


func set_perf_overlay_enabled(enabled: bool) -> void:
	_perf_overlay_enabled = enabled
	_perf_update_timer = 0.0
	if _perf_panel != null:
		_perf_panel.visible = enabled
	if _heat_panel != null:
		_heat_panel.offset_top = 224.0 if enabled else 128.0
		_heat_panel.offset_bottom = 300.0 if enabled else 204.0
	if enabled:
		_refresh_perf_overlay()


func toggle_perf_overlay() -> void:
	set_perf_overlay_enabled(not _perf_overlay_enabled)
	_persist_perf_overlay_setting()


func is_perf_overlay_enabled() -> bool:
	return _perf_overlay_enabled


func _refresh_perf_overlay() -> void:
	if _perf_label == null:
		return
	var fps := int(Engine.get_frames_per_second())
	var frame_ms := _perf_smoothed_frame_ms
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	var gpu_name := "Headless"
	if DisplayServer.get_name() != "headless":
		var detected := RenderingServer.get_video_adapter_name().strip_edges()
		if not detected.is_empty():
			gpu_name = detected
	if gpu_name.length() > 30:
		gpu_name = gpu_name.substr(0, 27) + "..."
	_perf_label.text = (
		"[F10] PERF  |  %d FPS (%.1f ms)\n" % [fps, frame_ms] +
		"Calls: %d  |  Prims: %s\n" % [draw_calls, _format_perf_count(primitives)] +
		"VRAM: %.0f MB\n" % vram_mb +
		"GPU: %s" % gpu_name
	)


func _format_perf_count(val: int) -> String:
	if val >= 1000000:
		return "%.2fM" % (float(val) / 1000000.0)
	if val >= 1000:
		return "%.1fK" % (float(val) / 1000.0)
	return str(val)


func update_radio_hud(is_visible_now: bool, station_name: String, subtitle: String, accent_color: Color = Color(0.22, 0.94, 1.0)) -> void:
	if _radio_pill_panel == null:
		return
	_radio_pill_panel.visible = is_visible_now
	if not is_visible_now:
		_radio_chyron_timer = 0.0
		if _radio_chyron_panel != null:
			_radio_chyron_panel.visible = false
		return
	var sb := _make_panel_style(accent_color)
	sb.set_content_margin_all(7)
	_radio_pill_panel.add_theme_stylebox_override("panel", sb)
	if _radio_station_label != null:
		_radio_station_label.text = "[ / ]  %s" % station_name.to_upper()
		_radio_station_label.modulate = accent_color
	if _radio_track_label != null:
		_radio_track_label.text = subtitle


func show_radio_bulletin(headline: String, station_name: String = "OMNISYNERGY BREAKING", duration: float = 8.0, avatar_key: String = "") -> void:
	if _radio_chyron_panel == null or headline.strip_edges().is_empty():
		return
	if _radio_chyron_avatar != null:
		var resolved_key := avatar_key.strip_edges().to_lower()
		if resolved_key.is_empty():
			var lower_st := station_name.to_lower()
			if "omni" in lower_st or "market" in lower_st or "compliance" in lower_st:
				resolved_key = "gattofeed_anchor"
			elif "hack" in lower_st or "leak" in lower_st or "heist" in lower_st:
				resolved_key = "gattofeed_hacker"
			elif "outlaw" in lower_st or "overdrive" in lower_st or "desert" in lower_st or "frontier" in lower_st:
				resolved_key = "radio_desert_hawk"
			else:
				resolved_key = "radio_dj_static"
		var tex := UIArtCatalog.get_avatar(resolved_key)
		_radio_chyron_avatar.texture = tex
		_radio_chyron_avatar.visible = (tex != null)
	if _radio_chyron_header != null:
		_radio_chyron_header.text = "● %s" % station_name.to_upper()
	if _radio_chyron_body != null:
		_radio_chyron_body.text = headline.strip_edges()
	_radio_chyron_timer = maxf(duration, 2.0)
	_radio_chyron_panel.modulate = Color.WHITE
	_radio_chyron_panel.visible = true


func show_gatto_feed_ticker(headline: String, accent_color: Color = Color(0.22, 0.96, 0.72), duration: float = 6.5) -> void:
	if not _gatto_ticker_enabled or _gatto_ticker_panel == null or headline.strip_edges().is_empty():
		return
	var tsb := _make_panel_style(accent_color)
	tsb.bg_color = Color(0.03, 0.08, 0.11, 0.90)
	tsb.set_content_margin_all(7)
	_gatto_ticker_panel.add_theme_stylebox_override("panel", tsb)
	if _gatto_ticker_label != null:
		_gatto_ticker_label.text = "%s  [J]" % headline.strip_edges()
	_gatto_ticker_timer = maxf(duration, 2.0)
	_gatto_ticker_panel.modulate = Color.WHITE
	_gatto_ticker_panel.visible = true


func set_gatto_feed_ticker_enabled(enabled: bool) -> void:
	_gatto_ticker_enabled = enabled
	if not enabled and _gatto_ticker_panel != null:
		_gatto_ticker_timer = 0.0
		_gatto_ticker_panel.visible = false


func set_atmosphere_readout_visible(show: bool) -> void:
	if _atmosphere_panel != null:
		_atmosphere_panel.visible = show


func update_atmosphere_readout(time_str: String, weather_label: String, is_night: bool, is_visible_now: bool = true) -> void:
	if _atmosphere_panel == null or _atmosphere_label == null:
		return
	_atmosphere_panel.visible = is_visible_now
	if not is_visible_now:
		return
	var clean_weather := weather_label.to_upper().strip_edges()
	_atmosphere_label.text = "%s // %s" % [time_str, clean_weather]
	var accent := Color(0.32, 0.78, 1.0, 0.72) if is_night else Color(1.0, 0.80, 0.42, 0.68)
	if clean_weather in ["RAIN", "STORM"]:
		accent = Color(0.36, 0.76, 1.0, 0.82)
	elif clean_weather == "DUST":
		accent = Color(1.0, 0.64, 0.28, 0.82)
	elif clean_weather == "SNOW":
		accent = Color(0.78, 0.92, 1.0, 0.82)
	var asb := _make_panel_style(accent)
	asb.bg_color = Color(0.04, 0.07, 0.12, 0.72)
	asb.set_content_margin_all(5)
	_atmosphere_panel.add_theme_stylebox_override("panel", asb)
	_atmosphere_label.modulate = Color(0.84, 0.94, 1.0, 0.95) if is_night else Color(0.98, 0.94, 0.86, 0.95)
