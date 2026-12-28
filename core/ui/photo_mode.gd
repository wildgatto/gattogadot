class_name PhotoMode
extends CanvasLayer

## Free-Cam Photo Mode toggled with [P] (when not typing in a UI text input).
## Pauses gameplay, hides the HUD, enables a smooth WASD + mouse free-camera
## clamped within 35m of the player, and offers FOV, Roll, Sun Angle sliders,
## [H] Hide UI toggle, and [Space] / Snap Postcard PNG capture.

signal photo_mode_changed(active: bool)

const MAX_DISTANCE_FROM_PLAYER: float = 35.0
const MOVE_SPEED: float = 12.0
const MOUSE_SENS: float = 0.0028
const SCREENSHOT_DIR: String = "user://screenshots"

var is_active: bool = false
var _ui_hidden: bool = false
var _cam: Camera3D = null
var _prev_cam: Camera3D = null
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _anchor_pos: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _pitch: float = 0.0
var _roll_deg: float = 0.0
var _sun_light: DirectionalLight3D = null
var _orig_sun_rot_x: float = -45.0
var _bar_panel: PanelContainer = null
var _fov_slider: HSlider = null
var _roll_slider: HSlider = null
var _sun_slider: HSlider = null
var _toast_label: Label = null
var _toast_timer: float = 0.0


func _ready() -> void:
	name = "PhotoMode"
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	_bar_panel = PanelContainer.new()
	_bar_panel.name = "PhotoModeBar"
	_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar_panel.offset_left = -430.0
	_bar_panel.offset_right = 430.0
	_bar_panel.offset_top = -84.0
	_bar_panel.offset_bottom = -16.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.14, 0.86)
	style.border_color = Color(0.20, 0.88, 1.0, 0.78)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	_bar_panel.add_theme_stylebox_override("panel", style)
	add_child(_bar_panel)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	_bar_panel.add_child(hb)

	# FOV Slider
	var fov_box := VBoxContainer.new()
	var fov_lbl := Label.new()
	fov_lbl.text = "FOV"
	fov_lbl.add_theme_font_size_override("font_size", 11)
	fov_box.add_child(fov_lbl)
	_fov_slider = HSlider.new()
	_fov_slider.min_value = 40.0
	_fov_slider.max_value = 110.0
	_fov_slider.step = 1.0
	_fov_slider.value = 75.0
	_fov_slider.custom_minimum_size = Vector2(120.0, 18.0)
	_fov_slider.value_changed.connect(_on_fov_changed)
	fov_box.add_child(_fov_slider)
	hb.add_child(fov_box)

	# Roll Slider
	var roll_box := VBoxContainer.new()
	var roll_lbl := Label.new()
	roll_lbl.text = "ROLL"
	roll_lbl.add_theme_font_size_override("font_size", 11)
	roll_box.add_child(roll_lbl)
	_roll_slider = HSlider.new()
	_roll_slider.min_value = -30.0
	_roll_slider.max_value = 30.0
	_roll_slider.step = 0.5
	_roll_slider.value = 0.0
	_roll_slider.custom_minimum_size = Vector2(120.0, 18.0)
	_roll_slider.value_changed.connect(_on_roll_changed)
	roll_box.add_child(_roll_slider)
	hb.add_child(roll_box)

	# Sun Angle Slider
	var sun_box := VBoxContainer.new()
	var sun_lbl := Label.new()
	sun_lbl.text = "SUN ANGLE"
	sun_lbl.add_theme_font_size_override("font_size", 11)
	sun_box.add_child(sun_lbl)
	_sun_slider = HSlider.new()
	_sun_slider.min_value = -85.0
	_sun_slider.max_value = -10.0
	_sun_slider.step = 1.0
	_sun_slider.value = -45.0
	_sun_slider.custom_minimum_size = Vector2(120.0, 18.0)
	_sun_slider.value_changed.connect(_on_sun_changed)
	sun_box.add_child(_sun_slider)
	hb.add_child(sun_box)

	var hide_btn := Button.new()
	hide_btn.text = "[H] Hide UI"
	hide_btn.pressed.connect(_toggle_ui)
	hb.add_child(hide_btn)

	var snap_btn := Button.new()
	snap_btn.text = "[Space] Snap Postcard"
	snap_btn.pressed.connect(capture_postcard)
	hb.add_child(snap_btn)

	var exit_btn := Button.new()
	exit_btn.text = "[P/Esc] Exit"
	exit_btn.pressed.connect(exit_photo_mode)
	hb.add_child(exit_btn)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -160.0
	_toast_label.offset_right = 160.0
	_toast_label.offset_top = 42.0
	_toast_label.offset_bottom = 82.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 20)
	_toast_label.modulate = Color(0.28, 1.0, 0.72)
	_toast_label.visible = false
	add_child(_toast_label)


func _is_typing_in_ui() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus := vp.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func toggle_photo_mode() -> void:
	if is_active:
		exit_photo_mode()
	else:
		if _is_typing_in_ui():
			return
		enter_photo_mode()


func enter_photo_mode() -> void:
	if is_active:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	is_active = true
	_ui_hidden = false
	_prev_mouse_mode = Input.mouse_mode
	_prev_cam = get_viewport().get_camera_3d() if get_viewport() != null else null

	var player := tree.get_first_node_in_group("player") as Node3D
	if player != null and player.is_inside_tree():
		_anchor_pos = player.global_position + Vector3(0.0, 1.6, 0.0)
	elif _prev_cam != null and _prev_cam.is_inside_tree():
		_anchor_pos = _prev_cam.global_position
	else:
		_anchor_pos = Vector3.ZERO

	_cam = Camera3D.new()
	_cam.name = "PhotoModeCamera"
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.current_scene.add_child(_cam)
	if _prev_cam != null and _prev_cam.is_inside_tree():
		_cam.global_transform = _prev_cam.global_transform
		_cam.fov = _prev_cam.fov
	else:
		_cam.global_position = _anchor_pos + Vector3(0.0, 1.5, 5.0)
	_yaw = _cam.rotation.y
	_pitch = _cam.rotation.x
	_roll_deg = 0.0
	if _fov_slider != null:
		_fov_slider.value = clampf(_cam.fov, 40.0, 110.0)
	if _roll_slider != null:
		_roll_slider.value = 0.0
	_cam.make_current()

	_sun_light = _find_directional_light(tree.current_scene)
	if _sun_light != null:
		_orig_sun_rot_x = _sun_light.rotation_degrees.x
		if _sun_slider != null:
			_sun_slider.value = clampf(_orig_sun_rot_x, -85.0, -10.0)

	var hud := tree.get_first_node_in_group("combat_hud")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	visible = true
	if _bar_panel != null:
		_bar_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.paused = true
	photo_mode_changed.emit(true)


func exit_photo_mode() -> void:
	if not is_active:
		return
	is_active = false
	var tree := get_tree()
	if _sun_light != null and is_instance_valid(_sun_light):
		_sun_light.rotation_degrees.x = _orig_sun_rot_x
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
		_cam = null
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud is CanvasLayer:
			(hud as CanvasLayer).visible = true
		tree.paused = false
	visible = false
	Input.mouse_mode = _prev_mouse_mode
	photo_mode_changed.emit(false)


func _find_directional_light(root: Node) -> DirectionalLight3D:
	if root is DirectionalLight3D:
		return root as DirectionalLight3D
	for child in root.get_children():
		var found := _find_directional_light(child)
		if found != null:
			return found
	return null


func _input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
			if code == KEY_P or code == KEY_ESCAPE:
				exit_photo_mode()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			elif code == KEY_H:
				_toggle_ui()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			elif code == KEY_SPACE:
				capture_postcard()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_yaw -= mm.relative.x * MOUSE_SENS
			_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENS, deg_to_rad(-82.0), deg_to_rad(82.0))


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_label != null:
			_toast_label.visible = _toast_timer > 0.0
			_toast_label.modulate.a = clampf(_toast_timer / 0.6, 0.0, 1.0)
	if not is_active or _cam == null or not is_instance_valid(_cam) or not _cam.is_inside_tree():
		return

	_cam.rotation = Vector3(_pitch, _yaw, deg_to_rad(_roll_deg))
	var move_dir := Vector3.ZERO
	var basis := _cam.global_transform.basis
	if Input.is_physical_key_pressed(KEY_W):
		move_dir -= basis.z
	if Input.is_physical_key_pressed(KEY_S):
		move_dir += basis.z
	if Input.is_physical_key_pressed(KEY_A):
		move_dir -= basis.x
	if Input.is_physical_key_pressed(KEY_D):
		move_dir += basis.x
	if Input.is_physical_key_pressed(KEY_E):
		move_dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		move_dir -= Vector3.UP
	if move_dir.length_squared() > 0.01:
		var next_pos := _cam.global_position + move_dir.normalized() * MOVE_SPEED * delta
		var offset := next_pos - _anchor_pos
		if offset.length() > MAX_DISTANCE_FROM_PLAYER:
			next_pos = _anchor_pos + offset.normalized() * MAX_DISTANCE_FROM_PLAYER
		_cam.global_position = next_pos


func _toggle_ui() -> void:
	_ui_hidden = not _ui_hidden
	if _bar_panel != null:
		_bar_panel.visible = not _ui_hidden


func _on_fov_changed(val: float) -> void:
	if _cam != null and is_instance_valid(_cam):
		_cam.fov = val


func _on_roll_changed(val: float) -> void:
	_roll_deg = val


func _on_sun_changed(val: float) -> void:
	if _sun_light != null and is_instance_valid(_sun_light):
		_sun_light.rotation_degrees.x = val


func capture_postcard() -> void:
	if get_viewport() == null or get_viewport().get_texture() == null:
		return
	var prev_vis := _bar_panel.visible if _bar_panel != null else false
	if _bar_panel != null:
		_bar_panel.visible = false
	var img := get_viewport().get_texture().get_image()
	if _bar_panel != null:
		_bar_panel.visible = prev_vis
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)
	var ts := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := "%s/postcard_%s.png" % [SCREENSHOT_DIR, ts]
	var err := img.save_png(path)
	if err == OK:
		_show_toast("Postcard saved!")
	else:
		_show_toast("Save failed (%d)" % err)


func _show_toast(msg: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_label.modulate.a = 1.0
	_toast_timer = 2.2
