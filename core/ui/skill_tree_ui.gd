extends CanvasLayer
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

## Minimal overlay UI for the Rogue-AI Skill Tree (toggled with K).

var skill_tree: Node = null
var _header_label: Label = null
var _grid: GridContainer = null
var _buttons: Dictionary = {}


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func bind_skill_tree(tree: Node) -> void:
	skill_tree = tree
	if skill_tree != null and skill_tree.has_signal("progression_changed"):
		if not skill_tree.progression_changed.is_connected(_refresh):
			skill_tree.progression_changed.connect(_refresh)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		toggle()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_skill_tree"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	if visible:
		_refresh()
		GamepadInputManagerScript.focus_first_visible_control(self)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.06, 0.1, 0.84)
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(760, 420)
	panel.position = Vector2(-380, -210)
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_header_label = Label.new()
	_header_label.text = "ROGUE-AI SKILL TREE  |  [K] Close"
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_header_label)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(_grid)

	var skills_dict: Dictionary = preload("res://core/progression/skill_tree.gd").SKILLS
	for skill_id in skills_dict.keys():
		var s: Dictionary = skills_dict[skill_id]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 56)
		btn.text = "[%s]\n%s — %s" % [str(s["branch"]), str(s["name"]), str(s["desc"])]
		btn.pressed.connect(func() -> void:
			if skill_tree != null and skill_tree.has_method("unlock_skill"):
				skill_tree.unlock_skill(skill_id)
		)
		_grid.add_child(btn)
		_buttons[skill_id] = btn


func _refresh(_lvl: int = 0, _xp: int = 0, _next: int = 0, _pts: int = 0) -> void:
	if skill_tree == null or _header_label == null:
		return
	_header_label.text = "ROGUE-AI SKILL TREE  |  LVL %d  (%d/%d XP)  |  Points: %d  |  [K] Close" % [
		int(skill_tree.level),
		int(skill_tree.xp),
		int(skill_tree.xp_to_next),
		int(skill_tree.skill_points),
	]
	for skill_id in _buttons.keys():
		var btn: Button = _buttons[skill_id]
		var is_unlocked: bool = bool(skill_tree.unlocked.get(skill_id, false))
		btn.disabled = is_unlocked or int(skill_tree.skill_points) <= 0
		if is_unlocked:
			btn.modulate = Color(0.45, 1.0, 0.65)
		else:
			btn.modulate = Color.WHITE
