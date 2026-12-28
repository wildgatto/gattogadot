extends CanvasLayer
class_name LandmarkInfoUI

## Interactive Holo-History Plaque UI with two tabs:
## 1. History Tab: real-world history, city/region, year established, summary & fun fact
## 2. Evil AI Scheme Tab: Governor briefing, threat status & Track/Start button
## First-time inspection marks the landmark discovered in SaveManager and awards +75 Credits.

signal plaque_opened(landmark_id: String)
signal plaque_closed()
signal landmark_discovered(landmark_id: String, bonus_credits: int)
signal city_discovered(city_id: String, city_name: String, bonus_xp: int)
signal track_mission_requested(mission_id: String)

const LANDMARK_HISTORY_PATH: String = "res://packs/base_campaign/data/landmark_history.json"
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const EXPLORER_BONUS_CREDITS: int = 75
const CITY_DISCOVERY_XP: int = 25

static var _history_loaded: bool = false
static var _history_by_id: Dictionary = {}
static var _session_discovered_cities: Dictionary = {}

var is_open: bool = false
var current_landmark_id: String = ""
var current_mission_id: String = ""
var active_tab: String = "history"

var _panel: Panel = null
var _header_badge: Label = null
var _title_label: Label = null
var _tab_history_btn: Button = null
var _tab_scheme_btn: Button = null
var _history_box: VBoxContainer = null
var _scheme_box: VBoxContainer = null
var _history_meta: Label = null
var _history_summary: Label = null
var _history_fact: Label = null
var _scheme_briefing: Label = null
var _scheme_status: Label = null
var _track_btn: Button = null


static func _ensure_history_loaded() -> void:
	if _history_loaded:
		return
	_history_loaded = true
	_history_by_id.clear()
	if not FileAccess.file_exists(LANDMARK_HISTORY_PATH):
		return
	var f := FileAccess.open(LANDMARK_HISTORY_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var lm_dict: Variant = (parsed as Dictionary).get("landmarks", {})
		if lm_dict is Dictionary:
			_history_by_id = lm_dict as Dictionary


static func get_landmark_history(landmark_id: String) -> Dictionary:
	_ensure_history_loaded()
	if _history_by_id.has(landmark_id):
		return (_history_by_id[landmark_id] as Dictionary).duplicate(true)
	return {}


static func get_all_history_ids() -> Array[String]:
	_ensure_history_loaded()
	var out: Array[String] = []
	for k in _history_by_id.keys():
		out.append(str(k))
	out.sort()
	return out


func _ready() -> void:
	layer = 25
	visible = is_open
	add_to_group("landmark_info_ui")
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.05, 0.10, 0.72)
	add_child(bg)

	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -310.0
	_panel.offset_top = -220.0
	_panel.offset_right = 310.0
	_panel.offset_bottom = 220.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.10, 0.16, 0.97)
	style.border_color = Color(0.18, 0.92, 1.0, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	_header_badge = Label.new()
	_header_badge.text = "HOLO-HISTORY PLAQUE"
	_header_badge.position = Vector2(20.0, 14.0)
	_header_badge.add_theme_color_override("font_color", Color(0.18, 0.92, 1.0))
	_header_badge.add_theme_font_size_override("font_size", 12)
	_panel.add_child(_header_badge)

	_title_label = Label.new()
	_title_label.position = Vector2(20.0, 32.0)
	_title_label.size = Vector2(540.0, 34.0)
	_title_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_title_label.add_theme_font_size_override("font_size", 22)
	_panel.add_child(_title_label)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.position = Vector2(574.0, 14.0)
	close_btn.size = Vector2(32.0, 30.0)
	close_btn.pressed.connect(close_plaque)
	_panel.add_child(close_btn)

	_tab_history_btn = Button.new()
	_tab_history_btn.text = "HISTORY"
	_tab_history_btn.position = Vector2(20.0, 74.0)
	_tab_history_btn.size = Vector2(140.0, 32.0)
	_tab_history_btn.pressed.connect(func() -> void: set_tab("history"))
	_panel.add_child(_tab_history_btn)

	_tab_scheme_btn = Button.new()
	_tab_scheme_btn.text = "EVIL AI SCHEME"
	_tab_scheme_btn.position = Vector2(170.0, 74.0)
	_tab_scheme_btn.size = Vector2(160.0, 32.0)
	_tab_scheme_btn.pressed.connect(func() -> void: set_tab("scheme"))
	_panel.add_child(_tab_scheme_btn)

	_history_box = VBoxContainer.new()
	_history_box.position = Vector2(20.0, 120.0)
	_history_box.size = Vector2(580.0, 290.0)
	_history_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_history_box)

	_history_meta = Label.new()
	_history_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history_meta.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	_history_meta.add_theme_font_size_override("font_size", 14)
	_history_box.add_child(_history_meta)

	_history_summary = Label.new()
	_history_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history_summary.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98))
	_history_summary.add_theme_font_size_override("font_size", 15)
	_history_box.add_child(_history_summary)

	_history_fact = Label.new()
	_history_fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history_fact.add_theme_color_override("font_color", Color(0.45, 0.95, 0.85))
	_history_fact.add_theme_font_size_override("font_size", 14)
	_history_box.add_child(_history_fact)

	_scheme_box = VBoxContainer.new()
	_scheme_box.position = Vector2(20.0, 120.0)
	_scheme_box.size = Vector2(580.0, 290.0)
	_scheme_box.add_theme_constant_override("separation", 14)
	_scheme_box.visible = false
	_panel.add_child(_scheme_box)

	_scheme_status = Label.new()
	_scheme_status.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42))
	_scheme_status.add_theme_font_size_override("font_size", 15)
	_scheme_box.add_child(_scheme_status)

	_scheme_briefing = Label.new()
	_scheme_briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scheme_briefing.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96))
	_scheme_briefing.add_theme_font_size_override("font_size", 15)
	_scheme_box.add_child(_scheme_briefing)

	_track_btn = Button.new()
	_track_btn.text = "TRACK / START SIDE MISSION"
	_track_btn.custom_minimum_size = Vector2(240.0, 38.0)
	_track_btn.pressed.connect(func() -> void:
		if not current_mission_id.is_empty():
			track_mission_requested.emit(current_mission_id)
	)
	_scheme_box.add_child(_track_btn)


func set_tab(tab_name: String) -> void:
	active_tab = tab_name
	if _history_box != null:
		_history_box.visible = (tab_name == "history")
	if _scheme_box != null:
		_scheme_box.visible = (tab_name == "scheme")
	if is_open:
		GamepadInputManagerScript.focus_first_visible_control(self)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_plaque()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_tab_prev") or event.is_action_pressed("ui_tab_next"):
		set_tab("scheme" if active_tab == "history" else "history")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


## Opens the plaque for a landmark. Returns true if this was a first-time discovery.
func open_plaque(landmark_id: String, mission_data: Dictionary = {}, is_liberated: bool = false, save_mgr: Node = null) -> bool:
	current_landmark_id = landmark_id
	current_mission_id = str(mission_data.get("id", ""))
	var hist := get_landmark_history(landmark_id)
	if _header_badge != null:
		_header_badge.text = "HOLO-HISTORY PLAQUE"
		_header_badge.add_theme_color_override("font_color", Color(0.18, 0.92, 1.0))
	if _tab_history_btn != null:
		_tab_history_btn.visible = true
	if _tab_scheme_btn != null:
		_tab_scheme_btn.visible = true
	if _title_label != null:
		_title_label.text = str(hist.get("real_world_name", landmark_id))
	if _history_meta != null:
		_history_meta.text = "%s  •  Established: %s" % [str(hist.get("city_region", "")), str(hist.get("year_established", ""))]
	if _history_summary != null:
		_history_summary.text = str(hist.get("history_summary", "Historical record pending."))
	if _history_fact != null:
		_history_fact.text = "FUN FACT: %s" % str(hist.get("fun_fact", ""))

	if _scheme_status != null:
		_scheme_status.text = "LANDMARK LIBERATED ✓" if is_liberated else "ACTIVE EVIL AI THREAT"
		_scheme_status.add_theme_color_override("font_color", Color(0.28, 1.0, 0.45) if is_liberated else Color(1.0, 0.42, 0.42))
	if _scheme_briefing != null:
		_scheme_briefing.text = str(mission_data.get("governor_briefing", "No active briefing available."))
	if _track_btn != null:
		_track_btn.visible = not is_liberated and not current_mission_id.is_empty()

	set_tab("history")
	is_open = true
	visible = true
	GamepadInputManagerScript.focus_first_visible_control(self)

	var target_save := save_mgr
	if target_save == null and is_inside_tree():
		target_save = get_node_or_null("/root/SaveManager")
	var newly_discovered := false
	if target_save != null and target_save.has_method("discover_landmark"):
		newly_discovered = bool(target_save.call("discover_landmark", landmark_id, EXPLORER_BONUS_CREDITS))
	if newly_discovered:
		var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
		if audio_mgr != null:
			if audio_mgr.has_method("play_codex_chime"):
				audio_mgr.call("play_codex_chime")
			if audio_mgr.has_method("play_vo_landmark_discovered"):
				audio_mgr.call("play_vo_landmark_discovered")
		landmark_discovered.emit(landmark_id, EXPLORER_BONUS_CREDITS)

	plaque_opened.emit(landmark_id)
	return newly_discovered


## Opens the modal for a roadside "Welcome to [City]" history sign.
## Awards +25 XP once per city (tracked via SaveManager and session fallback).
func open_city_plaque(city_data: Dictionary, state_code: String, state_name: String = "", save_mgr: Node = null) -> bool:
	var cname := str(city_data.get("name", "Unknown City")).strip_edges()
	var sc := state_code.strip_edges().to_upper()
	var st_display := state_name.strip_edges() if not state_name.strip_edges().is_empty() else sc
	var city_id := str(city_data.get("city_id", "%s_%s" % [sc.to_lower(), cname.to_lower().replace(" ", "_").replace("'", "")])).strip_edges().to_lower()
	var nickname := str(city_data.get("nickname", "")).strip_edges()
	var founded_val: Variant = city_data.get("founded", "")
	var founded_str := str(founded_val).strip_edges()
	var summary := str(city_data.get("summary", "Historical record pending.")).strip_edges()
	var fun_fact := str(city_data.get("fun_fact", "")).strip_edges()

	current_landmark_id = city_id
	current_mission_id = ""
	if _header_badge != null:
		_header_badge.text = "CITY HISTORY MARKER  •  %s" % sc
		_header_badge.add_theme_color_override("font_color", Color(0.98, 0.84, 0.34))
	if _title_label != null:
		_title_label.text = "Welcome to %s, %s" % [cname, st_display]
	var meta_parts: Array[String] = []
	if not nickname.is_empty():
		meta_parts.append("\"%s\"" % nickname)
	if not founded_str.is_empty():
		meta_parts.append("Founded: %s" % founded_str)
	if _history_meta != null:
		_history_meta.text = "  •  ".join(meta_parts) if not meta_parts.is_empty() else st_display
	if _history_summary != null:
		_history_summary.text = summary
	if _history_fact != null:
		_history_fact.text = "HISTORICAL HIGHLIGHT: %s" % fun_fact if not fun_fact.is_empty() else ""
	if _tab_history_btn != null:
		_tab_history_btn.visible = true
	if _tab_scheme_btn != null:
		_tab_scheme_btn.visible = false
	if _track_btn != null:
		_track_btn.visible = false

	set_tab("history")
	is_open = true
	visible = true
	GamepadInputManagerScript.focus_first_visible_control(self)

	var target_save := save_mgr
	if target_save == null and is_inside_tree():
		target_save = get_node_or_null("/root/SaveManager")
	var newly_discovered := false
	if target_save != null and target_save.has_method("discover_city"):
		newly_discovered = bool(target_save.call("discover_city", city_id, CITY_DISCOVERY_XP))
	elif not _session_discovered_cities.has(city_id):
		_session_discovered_cities[city_id] = true
		newly_discovered = true
		if is_inside_tree():
			var st := get_tree().current_scene.get_node_or_null("SkillTree") if get_tree().current_scene != null else null
			if st != null and st.has_method("add_xp"):
				st.call("add_xp", CITY_DISCOVERY_XP)

	if newly_discovered:
		if is_inside_tree():
			var audio_mgr := get_node_or_null("/root/AudioManager")
			if audio_mgr != null and audio_mgr.has_method("play_codex_chime"):
				audio_mgr.call("play_codex_chime")
			var hud := get_tree().get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", "+%d XP — Discovered %s, %s!" % [CITY_DISCOVERY_XP, cname, sc], 3.5)
		if is_inside_tree():
			var sig_bus := get_node_or_null("/root/SignalBus")
			if sig_bus != null and sig_bus.has_signal("ai_log_message"):
				sig_bus.emit_signal("ai_log_message", "[DISCOVERY] +%d XP — Discovered %s, %s!" % [CITY_DISCOVERY_XP, cname, sc])
		city_discovered.emit(city_id, cname, CITY_DISCOVERY_XP)

	plaque_opened.emit(city_id)
	return newly_discovered


func close_plaque() -> void:
	is_open = false
	visible = false
	plaque_closed.emit()
