class_name GamepadInputManager
extends Node

## Manages Xbox / Steam Deck gamepad bindings, automatic input-mode detection
## ("kbm" vs "gamepad"), persistent controller settings, and global helper APIs.

signal input_mode_changed(mode: String)

const SETTINGS_PATH: String = "user://settings.cfg"
const MODE_DETECTION_DEADZONE: float = 0.25
const LOOK_DEADZONE: float = 0.15
const DEFAULT_SENSITIVITY: float = 2.6
const DEFAULT_INVERT_Y: bool = false
const DEFAULT_AIM_ASSIST: bool = true

static var current_mode: String = "kbm"
static var gamepad_sensitivity: float = DEFAULT_SENSITIVITY
static var invert_y: bool = DEFAULT_INVERT_Y
static var aim_assist_enabled: bool = DEFAULT_AIM_ASSIST
static var _bindings_installed: bool = false
static var _settings_loaded: bool = false


func _ready() -> void:
	add_to_group("gamepad_input_manager")
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_bindings()
	if not _settings_loaded:
		load_settings()


func _input(event: InputEvent) -> void:
	var detected := _classify_event_mode(event)
	if detected.is_empty() or detected == current_mode:
		return
	current_mode = detected
	input_mode_changed.emit(current_mode)


func _classify_event_mode(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			return "gamepad"
		return ""
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if absf(jm.axis_value) >= MODE_DETECTION_DEADZONE:
			return "gamepad"
		return ""
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			return "kbm"
		return ""
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			return "kbm"
		return ""
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.relative.length_squared() >= 9.0:
			return "kbm"
		return ""
	return ""


static func is_gamepad_active() -> bool:
	return current_mode == "gamepad"


static func get_input_mode() -> String:
	return current_mode


static func set_input_mode(mode: String, tree: SceneTree = null) -> void:
	var clean := "gamepad" if mode == "gamepad" else "kbm"
	if clean == current_mode:
		return
	current_mode = clean
	if tree != null:
		var mgr := tree.get_first_node_in_group("gamepad_input_manager")
		if mgr != null and mgr.has_signal("input_mode_changed"):
			mgr.emit_signal("input_mode_changed", current_mode)


static func load_settings() -> void:
	_settings_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	gamepad_sensitivity = clampf(float(cfg.get_value("controls", "gamepad_sensitivity", DEFAULT_SENSITIVITY)), 0.5, 6.0)
	invert_y = bool(cfg.get_value("controls", "gamepad_invert_y", DEFAULT_INVERT_Y))
	aim_assist_enabled = bool(cfg.get_value("controls", "gamepad_aim_assist", DEFAULT_AIM_ASSIST))


static func apply_settings(sensitivity: float, p_invert_y: bool, p_aim_assist: bool) -> void:
	gamepad_sensitivity = clampf(sensitivity, 0.5, 6.0)
	invert_y = p_invert_y
	aim_assist_enabled = p_aim_assist
	_settings_loaded = true


## Reads a joypad stick vector with radial deadzone and exponential response curve.
static func get_right_stick_vector(deadzone: float = LOOK_DEADZONE, device: int = 0) -> Vector2:
	if Input.get_connected_joypads().is_empty():
		return Vector2.ZERO
	var raw := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
	)
	var mag := raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var norm := clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.001), 0.0, 1.0)
	# Smooth exponential response curve for fine micro-aiming + fast turns.
	var curved := pow(norm, 1.65)
	return (raw / mag) * curved


static func get_left_stick_vector(deadzone: float = 0.18, device: int = 0) -> Vector2:
	if Input.get_connected_joypads().is_empty():
		return Vector2.ZERO
	var raw := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
	)
	var mag := raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var norm := clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.001), 0.0, 1.0)
	return (raw / mag) * norm


## Returns analog throttle in [-1, 1] combining keyboard/arrow/stick move axis with RT/LT triggers.
static func get_vehicle_throttle(device: int = 0) -> float:
	var axis_val := Input.get_axis("move_back", "move_forward")
	var arrow_val := (1.0 if Input.is_physical_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_DOWN) else 0.0)
	if absf(arrow_val) > absf(axis_val):
		axis_val = arrow_val
	if Input.get_connected_joypads().is_empty():
		return axis_val
	var rt := maxf(0.0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT))
	var lt := maxf(0.0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT))
	var trig_val := 0.0
	if rt > 0.08 or lt > 0.08:
		trig_val = clampf(rt - lt, -1.0, 1.0)
	if absf(trig_val) > absf(axis_val):
		return trig_val
	return axis_val


static func get_vehicle_steer(device: int = 0) -> float:
	var axis_val := Input.get_axis("move_right", "move_left")
	var arrow_val := (1.0 if Input.is_physical_key_pressed(KEY_LEFT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_RIGHT) else 0.0)
	if absf(arrow_val) > absf(axis_val):
		axis_val = arrow_val
	if Input.get_connected_joypads().is_empty():
		return axis_val
	var stick_x := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	if absf(stick_x) > 0.14:
		var sign_x := -signf(stick_x)
		var norm := clampf((absf(stick_x) - 0.14) / 0.86, 0.0, 1.0)
		var stick_steer := sign_x * pow(norm, 1.2)
		if absf(stick_steer) > absf(axis_val):
			return stick_steer
	return axis_val


static func ensure_bindings() -> void:
	if _bindings_installed:
		return
	_bindings_installed = true

	# Augment existing KB/M actions without removing any existing events.
	_add_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0, 0.2)
	_add_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0, 0.2)
	_add_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0, 0.2)
	_add_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0, 0.2)

	_add_joy_button("sprint", JOY_BUTTON_LEFT_STICK)
	_add_joy_axis("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0, 0.25)
	_add_joy_axis("alt_fire", JOY_AXIS_TRIGGER_LEFT, 1.0, 0.25)
	_add_joy_button("toggle_camera_view", JOY_BUTTON_RIGHT_STICK)
	_add_joy_button("toggle_war_room_map", JOY_BUTTON_DPAD_UP)

	# Standard UI / Jump / Cancel buttons.
	_add_joy_button("ui_accept", JOY_BUTTON_A)
	_add_joy_button("ui_cancel", JOY_BUTTON_B)
	_add_joy_button("ui_up", JOY_BUTTON_DPAD_UP)
	_add_joy_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_add_joy_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0, 0.5)
	_add_joy_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0, 0.5)
	_add_joy_axis("ui_left", JOY_AXIS_LEFT_X, -1.0, 0.5)
	_add_joy_axis("ui_right", JOY_AXIS_LEFT_X, 1.0, 0.5)
	_add_joy_button("ui_tab_prev", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER)

	# Dedicated Xbox / Steam Deck actions.
	_add_joy_button("gamepad_interact_reload", JOY_BUTTON_X)
	_add_joy_button("gamepad_cycle_weapon", JOY_BUTTON_Y)
	_add_joy_button("gamepad_holo_cancel", JOY_BUTTON_B)
	_add_joy_button("gamepad_throw_gadget", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button("gamepad_radial_wheel", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("gamepad_vehicle_selector", JOY_BUTTON_DPAD_DOWN)
	_add_joy_button("gamepad_dpad_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button("gamepad_dpad_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button("gamepad_pause", JOY_BUTTON_START)
	_add_joy_button("gamepad_gatto_feed", JOY_BUTTON_BACK)


static func make_focus_stylebox(accent: Color = Color(0.22, 0.94, 1.0, 0.95)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.16)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(4)
	return sb


## Walks root depth-first and calls grab_focus() deferred on the first visible,
## enabled BaseButton (or falls back to the first visible focusable Control).
static func focus_first_visible_control(root: Node) -> Control:
	if root == null or not is_instance_valid(root):
		return null
	var target := _find_first_focusable(root, true)
	if target == null:
		target = _find_first_focusable(root, false)
	if target == null:
		return null
	if target is BaseButton and not target.has_theme_stylebox_override("focus"):
		target.add_theme_stylebox_override("focus", make_focus_stylebox())
	if target.is_inside_tree():
		target.call_deferred("grab_focus")
	return target


static func _find_first_focusable(node: Node, buttons_only: bool) -> Control:
	if node is Control:
		var ctrl := node as Control
		if not ctrl.visible:
			return null
		if ctrl.focus_mode != Control.FOCUS_NONE:
			if ctrl is BaseButton:
				var btn := ctrl as BaseButton
				if not btn.disabled:
					return btn
			elif not buttons_only:
				return ctrl
	elif node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return null
	for child in node.get_children():
		var found := _find_first_focusable(child, buttons_only)
		if found != null:
			return found
	return null


static func _ensure_action(action_name: String, deadzone: float = 0.25) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, deadzone)


static func _add_joy_button(action_name: String, button_index: JoyButton) -> void:
	_ensure_action(action_name)
	for existing in InputMap.action_get_events(action_name):
		if existing is InputEventJoypadButton and (existing as InputEventJoypadButton).button_index == button_index:
			return
	var ev := InputEventJoypadButton.new()
	ev.device = -1
	ev.button_index = button_index
	InputMap.action_add_event(action_name, ev)


static func _add_joy_axis(action_name: String, axis: JoyAxis, axis_value: float, deadzone: float = 0.2) -> void:
	_ensure_action(action_name, deadzone)
	for existing in InputMap.action_get_events(action_name):
		if existing is InputEventJoypadMotion:
			var jm := existing as InputEventJoypadMotion
			if jm.axis == axis and is_equal_approx(signf(jm.axis_value), signf(axis_value)):
				return
	var ev := InputEventJoypadMotion.new()
	ev.device = -1
	ev.axis = axis
	ev.axis_value = axis_value
	InputMap.action_add_event(action_name, ev)
