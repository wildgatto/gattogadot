extends CanvasLayer
class_name DialogueUI

## Clean stylized dialogue panel for State Governor NPC interactions.
## Shows name/state title, stylized emblem badge, dialogue text, and action buttons.

signal accept_mission_pressed(hub_id: String)
signal turn_in_mission_pressed(hub_id: String)
signal closed()

const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

var is_open: bool = false
var current_hub_id: String = ""

var _panel: PanelContainer = null
var _badge: ColorRect = null
var _badge_icon: TextureRect = null
var _badge_lbl: Label = null
var _name_lbl: Label = null
var _title_lbl: Label = null
var _catchphrase_lbl: Label = null
var _body_lbl: Label = null
var _accept_btn: Button = null
var _turn_in_btn: Button = null
var _skill_check_btn: Button = null
var _leave_btn: Button = null
var _gov_skill_spec: Dictionary = {}
var _used_gov_skill_hubs: Dictionary = {}


func _ready() -> void:
	layer = 25
	visible = false
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_dialogue()
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
		if code == KEY_ESCAPE:
			close_dialogue()
			if get_viewport():
				get_viewport().set_input_as_handled()


func open_for_governor(gov_data: Dictionary, mission_state: String, mission_title: String = "") -> void:
	if _panel == null:
		_build_ui()
	current_hub_id = str(gov_data.get("hub_id", ""))
	var palette: Dictionary = gov_data.get("palette", {})
	var accent := Color.from_string(str(palette.get("accent", "#00e5ff")), Color(0.0, 0.9, 1.0))
	var primary := Color.from_string(str(palette.get("primary", "#1c2233")), Color(0.11, 0.13, 0.2))

	if _badge != null:
		_badge.color = primary
	var gov_emblem := UIArtCatalog.get_faction_emblem(str(gov_data.get("faction", "rebels")))
	if _badge_icon != null:
		_badge_icon.texture = gov_emblem
		_badge_icon.visible = (gov_emblem != null)
	if _badge_lbl != null:
		_badge_lbl.text = str(gov_data.get("state", "US")).left(2).to_upper()
		_badge_lbl.add_theme_color_override("font_color", accent)
		_badge_lbl.visible = (gov_emblem == null)
	if _name_lbl != null:
		_name_lbl.text = "%s  //  %s" % [str(gov_data.get("name", "Governor")).to_upper(), str(gov_data.get("state", "")).to_upper()]
		_name_lbl.add_theme_color_override("font_color", accent)
	if _title_lbl != null:
		_title_lbl.text = str(gov_data.get("title", ""))
	if _catchphrase_lbl != null:
		_catchphrase_lbl.text = "\"%s\"" % str(gov_data.get("catchphrase", ""))

	var body_text := ""
	match mission_state:
		"available":
			body_text = "%s\n\n[MISSION: %s]\n%s" % [
				str(gov_data.get("greeting", "")),
				mission_title.to_upper(),
				str(gov_data.get("briefing", "")),
			]
			_accept_btn.visible = true
			_turn_in_btn.visible = false
		"in_progress":
			body_text = "%s\n\n[ACTIVE: %s]" % [
				str(gov_data.get("in_progress", "")),
				mission_title.to_upper(),
			]
			_accept_btn.visible = false
			_turn_in_btn.visible = false
		"ready_to_turn_in":
			body_text = "%s\n\n[READY TO TURN IN: %s]" % [
				str(gov_data.get("completion", "")),
				mission_title.to_upper(),
			]
			_accept_btn.visible = false
			_turn_in_btn.visible = true
		"completed":
			body_text = "%s\n\n[STATE LIBERATED ✓]" % str(gov_data.get("completion", ""))
			_accept_btn.visible = false
			_turn_in_btn.visible = false
		_:
			body_text = str(gov_data.get("greeting", ""))
			_accept_btn.visible = false
			_turn_in_btn.visible = false

	if _body_lbl != null:
		_body_lbl.text = body_text
	_configure_governor_skill_check(current_hub_id, mission_state)

	is_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GamepadInputManagerScript.focus_first_visible_control(self)


func open_for_side_mission(gov_data: Dictionary, side_mission: Dictionary, side_state: String) -> void:
	if _panel == null:
		_build_ui()
	current_hub_id = str(side_mission.get("hub_id", gov_data.get("hub_id", "")))
	var accent := Color(1.0, 0.72, 0.16)
	var primary := Color(0.22, 0.14, 0.08)

	if _badge != null:
		_badge.color = primary
	var side_emblem := UIArtCatalog.get_faction_emblem("megacorp")
	if _badge_icon != null:
		_badge_icon.texture = side_emblem
		_badge_icon.visible = (side_emblem != null)
	if _badge_lbl != null:
		_badge_lbl.text = str(side_mission.get("state_code", "US")).left(2).to_upper()
		_badge_lbl.add_theme_color_override("font_color", accent)
		_badge_lbl.visible = (side_emblem == null)
	if _name_lbl != null:
		_name_lbl.text = "%s  //  LANDMARK ALERT" % str(gov_data.get("name", "Governor")).to_upper()
		_name_lbl.add_theme_color_override("font_color", accent)
	if _title_lbl != null:
		_title_lbl.text = str(side_mission.get("title", "Evil AI Scheme"))
	if _catchphrase_lbl != null:
		_catchphrase_lbl.text = str(side_mission.get("description", ""))

	var body_text := ""
	match side_state:
		"available":
			body_text = str(side_mission.get("governor_briefing", side_mission.get("description", "")))
			_accept_btn.visible = true
			_turn_in_btn.visible = false
		"ready_to_turn_in":
			body_text = str(side_mission.get("governor_completion", "Scheme neutralized!"))
			_accept_btn.visible = false
			_turn_in_btn.visible = true
		"completed":
			body_text = "%s\n\n[SCHEME NEUTRALIZED ★]" % str(side_mission.get("governor_completion", ""))
			_accept_btn.visible = false
			_turn_in_btn.visible = false
		_:
			body_text = str(side_mission.get("governor_briefing", side_mission.get("description", "")))
			_accept_btn.visible = false
			_turn_in_btn.visible = false

	if _body_lbl != null:
		_body_lbl.text = body_text
	if _skill_check_btn != null:
		_skill_check_btn.visible = false

	is_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_dialogue() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.08, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -380.0
	_panel.offset_right = 380.0
	_panel.offset_top = -310.0
	_panel.offset_bottom = -36.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.09, 0.15, 0.96)
	style.border_color = Color(0.18, 0.90, 1.0, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 14)
	vbox.add_child(header_row)

	_badge = ColorRect.new()
	_badge.custom_minimum_size = Vector2(58.0, 58.0)
	_badge.color = Color(0.12, 0.18, 0.30)
	header_row.add_child(_badge)

	_badge_icon = TextureRect.new()
	_badge_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_badge_icon.visible = false
	_badge.add_child(_badge_icon)

	_badge_lbl = Label.new()
	_badge_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_lbl.add_theme_font_size_override("font_size", 22)
	_badge.add_child(_badge_lbl)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(name_col)

	_name_lbl = Label.new()
	_name_lbl.add_theme_font_size_override("font_size", 20)
	name_col.add_child(_name_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	_title_lbl.add_theme_font_size_override("font_size", 13)
	name_col.add_child(_title_lbl)

	_catchphrase_lbl = Label.new()
	_catchphrase_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_catchphrase_lbl.add_theme_font_size_override("font_size", 13)
	name_col.add_child(_catchphrase_lbl)

	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	_body_lbl.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_body_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	_accept_btn = Button.new()
	_accept_btn.text = "ACCEPT MISSION"
	_accept_btn.custom_minimum_size = Vector2(160.0, 38.0)
	_accept_btn.pressed.connect(func() -> void:
		accept_mission_pressed.emit(current_hub_id)
		close_dialogue()
	)
	btn_row.add_child(_accept_btn)

	_turn_in_btn = Button.new()
	_turn_in_btn.text = "TURN IN MISSION"
	_turn_in_btn.custom_minimum_size = Vector2(160.0, 38.0)
	_turn_in_btn.pressed.connect(func() -> void:
		turn_in_mission_pressed.emit(current_hub_id)
		close_dialogue()
	)
	btn_row.add_child(_turn_in_btn)

	_skill_check_btn = Button.new()
	_skill_check_btn.name = "GovernorSkillCheckButton"
	_skill_check_btn.custom_minimum_size = Vector2(210.0, 38.0)
	_skill_check_btn.visible = false
	_skill_check_btn.pressed.connect(_on_governor_skill_check_pressed)
	btn_row.add_child(_skill_check_btn)

	_leave_btn = Button.new()
	_leave_btn.text = "LEAVE"
	_leave_btn.custom_minimum_size = Vector2(110.0, 38.0)
	_leave_btn.pressed.connect(close_dialogue)
	btn_row.add_child(_leave_btn)


func _configure_governor_skill_check(hub_id: String, mission_state: String) -> void:
	if _skill_check_btn == null:
		return
	if mission_state != "available" and mission_state != "in_progress":
		_skill_check_btn.visible = false
		return
	var skills := FactionReputationScript.compute_rpg_skills(get_tree())
	var use_hacking := (absi(hub_id.hash()) % 2 == 0)
	var skill_key := "hacking" if use_hacking else "charisma"
	var req_val := 2
	var cur_val := int(skills.get(skill_key, 1))
	var label := "Intel Bypass (Weaken Garrison)" if use_hacking else "Rally Supply Bonus (+CR/Salvage)"
	var used := bool(_used_gov_skill_hubs.get(hub_id, false))
	_gov_skill_spec = {
		"hub_id": hub_id,
		"skill": skill_key,
		"current": cur_val,
		"req": req_val,
		"label": label,
		"reward": "weaken_garrison" if use_hacking else "bonus_supplies",
	}
	_skill_check_btn.visible = true
	if used:
		_skill_check_btn.text = "[%s] INTEL APPLIED" % skill_key.to_upper()
		_skill_check_btn.disabled = true
		_skill_check_btn.modulate = Color(0.55, 0.68, 0.76, 0.75)
	elif cur_val >= req_val:
		_skill_check_btn.text = "[%s %d/%d] %s" % [skill_key.to_upper(), cur_val, req_val, label]
		_skill_check_btn.disabled = false
		_skill_check_btn.modulate = Color(0.32, 1.0, 0.62)
	else:
		_skill_check_btn.text = "[%s %d/%d] %s" % [skill_key.to_upper(), cur_val, req_val, label]
		_skill_check_btn.disabled = false
		_skill_check_btn.modulate = Color(0.86, 0.64, 0.28, 0.85)


func _on_governor_skill_check_pressed() -> void:
	var hub_id := str(_gov_skill_spec.get("hub_id", current_hub_id))
	if bool(_used_gov_skill_hubs.get(hub_id, false)):
		return
	var skill_key := str(_gov_skill_spec.get("skill", "hacking"))
	var cur_val := int(_gov_skill_spec.get("current", 1))
	var req_val := int(_gov_skill_spec.get("req", 2))
	if cur_val < req_val:
		if _body_lbl != null:
			_body_lbl.text += "\n\n[%s CHECK FAILED: Need %d, have %d]" % [skill_key.to_upper(), req_val, cur_val]
		return

	_used_gov_skill_hubs[hub_id] = true
	var reward := str(_gov_skill_spec.get("reward", "bonus_supplies"))
	var sm := get_node_or_null("/root/SaveManager")
	var msg := ""
	if reward == "weaken_garrison":
		var mm := get_tree().get_first_node_in_group("mission_manager") if get_tree() != null else null
		if mm != null and mm.has_method("apply_garrison_intel_weakening"):
			mm.call("apply_garrison_intel_weakening", hub_id)
		if sm != null and sm.has_method("add_salvage_parts"):
			sm.call("add_salvage_parts", 15)
		msg = "INTEL BYPASS: Outpost garrison weakened & +15 Salvage secured!"
	else:
		if sm != null:
			if sm.has_method("add_credits"):
				sm.call("add_credits", 160)
			if sm.has_method("add_salvage_parts"):
				sm.call("add_salvage_parts", 20)
		msg = "COALITION GRANT: +160 Credits & +20 Salvage Parts awarded!"

	FactionReputationScript.grant(get_tree(), "rebels", 6, "Governor Check")
	if _body_lbl != null:
		_body_lbl.text += "\n\n[%s PASSED] %s" % [skill_key.to_upper(), msg]
	_configure_governor_skill_check(hub_id, "available")
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", msg, 4.0)
