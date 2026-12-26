class_name RadialWheelUI
extends CanvasLayer

## Hold-LB Radial Weapon & Gadget Wheel.
## Displays the 4 weapon slots + active gadget around a central ring, supports
## Right-Stick or mouse slice selection, applies subtle slow-mo (0.35), and
## strictly restores Engine.time_scale to 1.0 on release, pause, death, or exit.

signal wheel_opened()
signal wheel_closed(selected_index: int)
signal weapon_slot_selected(slot_index: int)
signal gadget_selected()

const SLOW_MO_SCALE: float = 0.35
const SLICE_COUNT: int = 5 # 0..3 = Weapons 1-4, 4 = Throw/Use Active Gadget
const OUTER_RADIUS: float = 195.0
const INNER_RADIUS: float = 68.0
const STICK_DEADZONE: float = 0.25
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(0.92, 0.96, 1.0),
	"INCENDIARY": Color(1.0, 0.45, 0.14),
	"SHOCK": Color(0.20, 0.72, 1.0),
	"CORROSIVE": Color(0.46, 1.0, 0.20),
	"CRYO": Color(0.76, 0.94, 1.0),
	"RADIATION": Color(0.14, 0.96, 0.90),
	"PLASMA": Color(0.14, 0.96, 0.90),
}

var is_open: bool = false
var selected_index: int = -1
var _slices: Array[Dictionary] = []
var _canvas: _WheelCanvas = null
var _opened_by_gamepad: bool = false


class _WheelCanvas extends Control:
	var wheel: RadialWheelUI = null

	func _draw() -> void:
		if wheel == null or not wheel.is_open:
			return
		var center := size * 0.5
		var slices: Array[Dictionary] = wheel._slices
		if slices.is_empty():
			return

		# Subtle dark backdrop ring.
		draw_circle(center, OUTER_RADIUS + 26.0, Color(0.02, 0.04, 0.08, 0.80))
		draw_arc(center, OUTER_RADIUS + 26.0, 0.0, TAU, 64, Color(0.20, 0.88, 1.0, 0.65), 2.5)

		var step := TAU / float(SLICE_COUNT)
		var start_offset := -PI * 0.5 - step * 0.5
		for i in range(SLICE_COUNT):
			var a0 := start_offset + float(i) * step + 0.035
			var a1 := start_offset + float(i + 1) * step - 0.035
			var is_sel := (i == wheel.selected_index)
			var data: Dictionary = slices[i] if i < slices.size() else {}
			var accent: Color = data.get("color", Color(0.22, 0.88, 1.0)) as Color
			var fill_col := Color(accent.r, accent.g, accent.b, 0.34 if is_sel else 0.12)
			var border_col := Color(accent.r, accent.g, accent.b, 0.98 if is_sel else 0.48)
			var r_out := OUTER_RADIUS + (12.0 if is_sel else 0.0)
			_draw_annular_slice(center, INNER_RADIUS, r_out, a0, a1, fill_col, border_col, 3.0 if is_sel else 1.5)

			var mid_a := (a0 + a1) * 0.5
			var label_pos := center + Vector2(cos(mid_a), sin(mid_a)) * ((INNER_RADIUS + r_out) * 0.52)
			var font := ThemeDB.fallback_font
			if font != null:
				var title := str(data.get("title", "SLOT %d" % (i + 1)))
				var sub := str(data.get("subtitle", ""))
				var t_size := font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
				draw_string(font, label_pos + Vector2(-t_size.x * 0.5, -2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE if is_sel else Color(0.84, 0.90, 0.96))
				if not sub.is_empty():
					var s_size := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
					draw_string(font, label_pos + Vector2(-s_size.x * 0.5, 14.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent if is_sel else Color(0.68, 0.78, 0.88))

		# Center hub readout.
		draw_circle(center, INNER_RADIUS - 4.0, Color(0.04, 0.07, 0.12, 0.95))
		draw_arc(center, INNER_RADIUS - 4.0, 0.0, TAU, 48, Color(0.20, 0.88, 1.0, 0.72), 2.0)
		var font_c := ThemeDB.fallback_font
		if font_c != null:
			var center_title := "RELEASE LB" if GamepadInputManagerScript.is_gamepad_active() else "RELEASE"
			var center_sub := "SELECT"
			if wheel.selected_index >= 0 and wheel.selected_index < slices.size():
				center_sub = str(slices[wheel.selected_index].get("short", "SELECT"))
			var ct_sz := font_c.get_string_size(center_title, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			var cs_sz := font_c.get_string_size(center_sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			draw_string(font_c, center + Vector2(-ct_sz.x * 0.5, -6.0), center_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.86, 0.96))
			draw_string(font_c, center + Vector2(-cs_sz.x * 0.5, 12.0), center_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.92, 0.42))

	func _draw_annular_slice(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, fill_col: Color, border_col: Color, border_w: float) -> void:
		var segs := 18
		var pts := PackedVector2Array()
		for i in range(segs + 1):
			var a := lerpf(a0, a1, float(i) / float(segs))
			pts.append(center + Vector2(cos(a), sin(a)) * r_out)
		for i in range(segs, -1, -1):
			var a := lerpf(a0, a1, float(i) / float(segs))
			pts.append(center + Vector2(cos(a), sin(a)) * r_in)
		draw_colored_polygon(pts, fill_col)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, border_col, border_w, true)


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("radial_wheel_ui")
	_canvas = _WheelCanvas.new()
	_canvas.name = "WheelCanvas"
	_canvas.wheel = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	visible = false


func _exit_tree() -> void:
	_restore_time_scale()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_open:
			close_wheel(false)
		else:
			_restore_time_scale()


func open_wheel() -> void:
	if is_open:
		return
	var scene := get_tree().current_scene if get_tree() != null else null
	if get_tree() != null and get_tree().paused:
		return
	if scene != null and scene.has_method("is_overlay_open") and bool(scene.call("is_overlay_open")):
		return

	_populate_slices()
	is_open = true
	visible = true
	_opened_by_gamepad = GamepadInputManagerScript.is_gamepad_active()
	var player := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	if player != null and player.has_method("get_active_slot"):
		selected_index = clampi(int(player.call("get_active_slot")), 0, 3)
	else:
		selected_index = 0
	Engine.time_scale = SLOW_MO_SCALE
	if _canvas != null:
		_canvas.queue_redraw()
	wheel_opened.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_wheel(false)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		close_wheel(true)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		selected_index = posmod(selected_index + 1, SLICE_COUNT)
		if _canvas != null:
			_canvas.queue_redraw()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		selected_index = posmod(selected_index - 1, SLICE_COUNT)
		if _canvas != null:
			_canvas.queue_redraw()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func close_wheel(confirm_selection: bool = true) -> void:
	if not is_open:
		_restore_time_scale()
		return
	var chosen := selected_index
	is_open = false
	visible = false
	_restore_time_scale()

	if confirm_selection and chosen >= 0:
		if chosen < 4:
			weapon_slot_selected.emit(chosen)
			var player := get_tree().get_first_node_in_group("player") if get_tree() != null else null
			if player != null and player.has_method("_select_slot"):
				player.call("_select_slot", chosen)
		elif chosen == 4:
			gadget_selected.emit()
			var wg := get_tree().get_first_node_in_group("wacky_gadgets") if get_tree() != null else null
			if wg != null and wg.has_method("throw_active_gadget"):
				wg.call("throw_active_gadget")
	wheel_closed.emit(chosen if confirm_selection else -1)


func force_close() -> void:
	close_wheel(false)


func _restore_time_scale() -> void:
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	if not is_open:
		return
	if get_tree() != null and get_tree().paused:
		close_wheel(false)
		return
	var player := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	if player != null:
		var hc: Variant = player.get("health_component")
		if hc != null and float(hc.get("current_health")) <= 0.0:
			close_wheel(false)
			return

	# Check release of LB.
	if InputMap.has_action("gamepad_radial_wheel") and not Input.is_action_pressed("gamepad_radial_wheel"):
		close_wheel(true)
		return

	var aim_vec := Vector2.ZERO
	var stick := GamepadInputManagerScript.get_right_stick_vector(STICK_DEADZONE)
	if stick.length_squared() > 0.01:
		aim_vec = stick
	elif _canvas != null and not _opened_by_gamepad:
		var mouse_off := _canvas.get_local_mouse_position() - (_canvas.size * 0.5)
		if mouse_off.length() >= 36.0:
			aim_vec = mouse_off.normalized()
	elif _canvas != null and not GamepadInputManagerScript.is_gamepad_active():
		var mouse_off := _canvas.get_local_mouse_position() - (_canvas.size * 0.5)
		if mouse_off.length() >= 36.0:
			aim_vec = mouse_off.normalized()

	if aim_vec.length_squared() > 0.01:
		var angle := fposmod(atan2(aim_vec.y, aim_vec.x) + PI * 0.5 + (TAU / float(SLICE_COUNT)) * 0.5, TAU)
		var new_idx := clampi(int(floor(angle / (TAU / float(SLICE_COUNT)))), 0, SLICE_COUNT - 1)
		if new_idx != selected_index:
			selected_index = new_idx
			if _canvas != null:
				_canvas.queue_redraw()


func _populate_slices() -> void:
	_slices.clear()
	var player := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	var loadout: Array = []
	if player != null and player.has_method("get_loadout_snapshot"):
		loadout = player.call("get_loadout_snapshot")

	for i in range(4):
		var item: Dictionary = loadout[i] if i < loadout.size() and loadout[i] is Dictionary else {}
		var elem := str(item.get("element", "KINETIC")).to_upper()
		var wname := str(item.get("name", "EMPTY"))
		var ammo := int(item.get("ammo", 0))
		var short_name := wname if wname.length() <= 14 else (wname.left(12) + "..")
		_slices.append({
			"title": short_name,
			"short": "SLOT %d" % (i + 1),
			"subtitle": "%s • %d" % [elem.left(4), ammo],
			"color": ELEMENT_COLORS.get(elem, Color(0.22, 0.88, 1.0)) as Color,
		})

	var gadget_label := "GADGET"
	var wg := get_tree().get_first_node_in_group("wacky_gadgets") if get_tree() != null else null
	if wg != null and wg.has_method("get_active_gadget_label"):
		gadget_label = str(wg.call("get_active_gadget_label"))
	var g_short := gadget_label if gadget_label.length() <= 14 else (gadget_label.left(12) + "..")
	_slices.append({
		"title": g_short,
		"short": "GADGET",
		"subtitle": "USE [RB]",
		"color": Color(1.0, 0.80, 0.22),
	})
