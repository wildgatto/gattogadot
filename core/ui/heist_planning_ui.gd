class_name HeistPlanningUI
extends CanvasLayer

## Regional Megacorp Vault Heist Planning Board UI.
## Accessible from Scrapyard Garage and the Strategic War-Room Map.
## Lets players pick one of 5 regional heists, select Stealth Override vs
## Loud Breach (+25% payout), and assign a 2-President Crew using real
## persona specialties from PresidentPersonaBehaviors.

signal launch_heist_requested(heist_id: String, approach: String, crew_ids: Array)
signal closed()

const HeistManagerScript = preload("res://core/missions/heist_manager.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const PresidentPersonaScript = preload("res://core/companions/president_persona_behaviors.gd")

const COL_BG := Color(0.032, 0.056, 0.10, 0.97)
const COL_CARD := Color(0.058, 0.095, 0.16, 0.96)
const COL_BORDER := Color(1.0, 0.64, 0.16, 0.80)
const COL_GOLD := Color(1.0, 0.84, 0.26)
const COL_CYAN := Color(0.22, 0.92, 1.0)
const COL_RED := Color(1.0, 0.30, 0.24)
const COL_GREEN := Color(0.28, 0.96, 0.56)

var selected_heist_id: String = "heist_ne_omni"
var selected_approach: String = "stealth"
var selected_crew_ids: Array[String] = []

var _heist_list_box: VBoxContainer = null
var _crew_list_box: VBoxContainer = null
var _detail_title: Label = null
var _detail_meta: Label = null
var _bonus_label: Label = null
var _btn_stealth: Button = null
var _btn_loud: Button = null
var _launch_btn: Button = null


func _ready() -> void:
	layer = 32
	visible = false
	_build_ui()
	refresh()


func open_board() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_board() -> void:
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_board()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _make_style(bg: Color, border: Color, border_w: int = 1, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.86)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var shell := PanelContainer.new()
	shell.add_theme_stylebox_override("panel", _make_style(COL_BG, COL_BORDER, 2, 16))
	margin.add_child(shell)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	shell.add_child(root)

	# Header
	var hdr := HBoxContainer.new()
	root.add_child(hdr)
	var title := Label.new()
	title.text = "HEIST PLANNING BOARD // REGIONAL MEGACORP VAULTS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = COL_GOLD
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.custom_minimum_size = Vector2(110, 30)
	close_btn.pressed.connect(close_board)
	hdr.add_child(close_btn)

	# Body 3-column layout
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	# Col 1: 5 Regional Heists
	var col1 := PanelContainer.new()
	col1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col1.size_flags_stretch_ratio = 1.15
	col1.add_theme_stylebox_override("panel", _make_style(COL_CARD, Color(0.24, 0.56, 0.78, 0.65), 1, 10))
	body.add_child(col1)

	var c1_v := VBoxContainer.new()
	c1_v.add_theme_constant_override("separation", 6)
	col1.add_child(c1_v)
	var c1_h := Label.new()
	c1_h.text = "1. SELECT TARGET VAULT"
	c1_h.add_theme_font_size_override("font_size", 13)
	c1_h.modulate = COL_CYAN
	c1_v.add_child(c1_h)

	var h_scroll := ScrollContainer.new()
	h_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c1_v.add_child(h_scroll)
	_heist_list_box = VBoxContainer.new()
	_heist_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heist_list_box.add_theme_constant_override("separation", 6)
	h_scroll.add_child(_heist_list_box)

	# Col 2: Approach + Target Details + Launch
	var col2 := PanelContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col2.size_flags_stretch_ratio = 1.25
	col2.add_theme_stylebox_override("panel", _make_style(COL_CARD, COL_BORDER, 1, 12))
	body.add_child(col2)

	var c2_v := VBoxContainer.new()
	c2_v.add_theme_constant_override("separation", 10)
	col2.add_child(c2_v)
	var c2_h := Label.new()
	c2_h.text = "2. BRIEFING & APPROACH"
	c2_h.add_theme_font_size_override("font_size", 13)
	c2_h.modulate = COL_GOLD
	c2_v.add_child(c2_h)

	_detail_title = Label.new()
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_size_override("font_size", 19)
	_detail_title.modulate = Color.WHITE
	c2_v.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_meta.add_theme_font_size_override("font_size", 13)
	_detail_meta.modulate = Color(0.84, 0.92, 0.98)
	c2_v.add_child(_detail_meta)

	var app_row := HBoxContainer.new()
	app_row.add_theme_constant_override("separation", 8)
	c2_v.add_child(app_row)

	_btn_stealth = Button.new()
	_btn_stealth.text = "STEALTH OVERRIDE\nLow Heat • Fast Hack"
	_btn_stealth.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_stealth.custom_minimum_size = Vector2(0, 56)
	_btn_stealth.pressed.connect(func() -> void:
		selected_approach = "stealth"
		refresh()
	)
	app_row.add_child(_btn_stealth)

	_btn_loud = Button.new()
	_btn_loud.text = "LOUD BREACH\n4★ Heat • +25% Payout"
	_btn_loud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_loud.custom_minimum_size = Vector2(0, 56)
	_btn_loud.pressed.connect(func() -> void:
		selected_approach = "loud"
		refresh()
	)
	app_row.add_child(_btn_loud)

	_bonus_label = Label.new()
	_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonus_label.add_theme_font_size_override("font_size", 12)
	_bonus_label.modulate = COL_GREEN
	c2_v.add_child(_bonus_label)

	_launch_btn = Button.new()
	_launch_btn.text = "LAUNCH HEIST"
	_launch_btn.custom_minimum_size = Vector2(0, 46)
	_launch_btn.modulate = COL_GOLD
	_launch_btn.pressed.connect(_on_launch_pressed)
	c2_v.add_child(_launch_btn)

	# Col 3: 2-President Crew Picker
	var col3 := PanelContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col3.size_flags_stretch_ratio = 1.15
	col3.add_theme_stylebox_override("panel", _make_style(COL_CARD, Color(0.24, 0.56, 0.78, 0.65), 1, 10))
	body.add_child(col3)

	var c3_v := VBoxContainer.new()
	c3_v.add_theme_constant_override("separation", 6)
	col3.add_child(c3_v)
	var c3_h := Label.new()
	c3_h.text = "3. ASSIGN 2-PRESIDENT CREW"
	c3_h.add_theme_font_size_override("font_size", 13)
	c3_h.modulate = COL_CYAN
	c3_v.add_child(c3_h)

	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c3_v.add_child(c_scroll)
	_crew_list_box = VBoxContainer.new()
	_crew_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_list_box.add_theme_constant_override("separation", 5)
	c_scroll.add_child(_crew_list_box)


func refresh() -> void:
	if _heist_list_box == null or _crew_list_box == null:
		return

	var sm := get_node_or_null("/root/SaveManager")
	var completed_list: Array = []
	if sm != null and sm.get("completed_heists") is Array:
		completed_list = sm.get("completed_heists") as Array

	for c in _heist_list_box.get_children():
		_heist_list_box.remove_child(c)
		c.queue_free()

	var catalog := HeistManagerScript.get_catalog()
	for h in catalog:
		var hid := str(h.get("id", ""))
		var done := completed_list.has(hid)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 62)
		btn.text = "%s [%s]%s\n%s • Base %d CR" % [
			str(h.get("name", hid)),
			str(h.get("corp_ticker", "OMNI")),
			" ✓" if done else "",
			str(h.get("region", "")),
			int(h.get("base_payout", 2500)),
		]
		var is_sel := (hid == selected_heist_id)
		btn.modulate = COL_GOLD if is_sel else Color(0.84, 0.90, 0.98)
		var hid_copy := hid
		btn.pressed.connect(func() -> void:
			selected_heist_id = hid_copy
			refresh()
		)
		_heist_list_box.add_child(btn)

	# Briefing details
	var active := HeistManagerScript.get_heist_by_id(selected_heist_id)
	var base_pay := int(active.get("base_payout", 2500))
	var final_pay := int(round(float(base_pay) * (1.25 if selected_approach == "loud" else 1.0)))
	if _detail_title != null:
		_detail_title.text = "%s (%s)" % [str(active.get("name", "")), str(active.get("region", ""))]
	if _detail_meta != null:
		_detail_meta.text = (
			"TARGET MEGACORP: %s [%s]\n" % [str(active.get("corp_name", "")), str(active.get("corp_ticker", ""))] +
			"STATE HUB: %s\n" % str(active.get("state_code", "")) +
			"APPROACH: %s\n" % ("STEALTH OVERRIDE" if selected_approach == "stealth" else "LOUD BREACH (+25% PAYOUT)") +
			"EST. PAYOUT: %d CR  +  HIGH-RARITY LOOT DROP\n" % final_pay +
			"MARKET IMPACT: %s CRASH -%.0f%%\n\n" % [str(active.get("corp_ticker", "")), float(active.get("crash_pct", 25.0))] +
			"%s\n\n" % str(active.get("description", "")) +
			"STAGES:\n  1) Override/Breach 2 Security Relays\n  2) Crack the Megacorp Vault Core\n  3) Reach Extraction Beacon or Escape Pursuit"
		)

	if _btn_stealth != null:
		_btn_stealth.modulate = COL_CYAN if selected_approach == "stealth" else Color(0.75, 0.82, 0.90)
	if _btn_loud != null:
		_btn_loud.modulate = COL_RED if selected_approach == "loud" else Color(0.75, 0.82, 0.90)

	# Crew picker populated from unlocked US Presidents
	for c in _crew_list_box.get_children():
		_crew_list_box.remove_child(c)
		c.queue_free()

	SidekickCatalogScript.ensure_loaded()
	var unlocked_pres: Array[Dictionary] = []
	for p in SidekickCatalogScript.get_presidents():
		var pid := str(p.get("id", ""))
		if sm == null or (sm.has_method("is_sidekick_unlocked") and bool(sm.call("is_sidekick_unlocked", pid))):
			unlocked_pres.append(p)

	if unlocked_pres.is_empty():
		var hint := Label.new()
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.text = "No Cyber-Presidents unlocked yet.\nDefend state landmarks to recruit Presidents for crew bonuses! You may still launch solo."
		hint.modulate = Color(0.84, 0.78, 0.56)
		_crew_list_box.add_child(hint)
	else:
		for p in unlocked_pres:
			var pid := str(p.get("id", ""))
			var prof := PresidentPersonaScript.get_profile(pid)
			var stance := str(prof.get("stance", "tactical_commander"))
			var st_info: Dictionary = HeistManagerScript.STANCE_BONUSES.get(stance, HeistManagerScript.STANCE_BONUSES["tactical_commander"])
			var picked := selected_crew_ids.has(pid)
			var cb := Button.new()
			cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			cb.custom_minimum_size = Vector2(0, 50)
			cb.text = "%s %s %s\n%s" % [
				"✓" if picked else "○",
				str(p.get("number_label", "")),
				str(p.get("name", pid)),
				str(st_info.get("label", stance)),
			]
			cb.modulate = COL_GREEN if picked else Color(0.84, 0.90, 0.98)
			var pid_copy := pid
			cb.pressed.connect(func() -> void: _toggle_crew(pid_copy))
			_crew_list_box.add_child(cb)

	var bonuses := HeistManagerScript.compute_crew_bonuses(selected_crew_ids)
	if _bonus_label != null:
		var lines := "CREW (%d/2): Hack +%.0f%%  |  Armor +%.0f%%  |  Heat -%.0f%%" % [
			selected_crew_ids.size(),
			float(bonuses["hack_speed"]) * 100.0,
			float(bonuses["armor_bonus"]) * 100.0,
			float(bonuses["heat_reduction"]) * 100.0,
		]
		var sums: Array = bonuses.get("summaries", []) as Array
		if not sums.is_empty():
			lines += "\n" + "\n".join(PackedStringArray(sums))
		_bonus_label.text = lines

	if _launch_btn != null:
		_launch_btn.text = "LAUNCH HEIST — %d CR PAYOUT" % final_pay


func _toggle_crew(pid: String) -> void:
	if selected_crew_ids.has(pid):
		selected_crew_ids.erase(pid)
	elif selected_crew_ids.size() < 2:
		selected_crew_ids.append(pid)
	else:
		selected_crew_ids.pop_front()
		selected_crew_ids.append(pid)
	refresh()


func _on_launch_pressed() -> void:
	var crew_copy := selected_crew_ids.duplicate()
	var hid := selected_heist_id
	var app := selected_approach
	close_board()
	launch_heist_requested.emit(hid, app, crew_copy)
