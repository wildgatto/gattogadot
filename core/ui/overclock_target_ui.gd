class_name OverclockTargetUI
extends CanvasLayer

## Tactical Slow-Mo Target-Lock Overlay UI.
## - Subtle cyan scanlines & edge vignette while Overclock Target-Lock is active
## - Projects 4 clickable target-zone cards onto the locked hostile enemy with live
##   Hit % and Energy Cost (Optic/Head, Power Core, Weapon Arm, Thruster/Legs)
## - Cycle enemies (A/D / Wheel), queue up to 4 shots, EXECUTE (E/Space/Enter), or CANCEL (Esc/RMB/B).

const OverclockTargetingScript = preload("res://core/combat/overclock_targeting.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")


class _ScanlineOverlay extends Control:
	var active: bool = false
	var target_screen_pos: Vector2 = Vector2.ZERO
	var zone_screen_points: Array[Dictionary] = []

	func _draw() -> void:
		if not active:
			return
		var sz := size
		# Subtle cyan tactical tint + thin horizontal scanlines
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.14, 0.22, 0.20))
		var line_col := Color(0.16, 0.90, 1.0, 0.055)
		var y := 0.0
		while y < sz.y:
			draw_line(Vector2(0.0, y), Vector2(sz.x, y), line_col, 1.0)
			y += 5.0

		# Soft cyan edge vignette
		var edge_w := minf(sz.x, sz.y) * 0.13
		for i in range(4):
			var t := float(i) / 4.0
			var band := edge_w / 4.0
			var alpha := 0.26 * (1.0 - t) * (1.0 - t)
			var c := Color(0.08, 0.88, 1.0, alpha)
			var off := t * edge_w
			draw_rect(Rect2(0.0, off, sz.x, band), c)
			draw_rect(Rect2(0.0, sz.y - off - band, sz.x, band), c)
			draw_rect(Rect2(off, 0.0, band, sz.y), c)
			draw_rect(Rect2(sz.x - off - band, 0.0, band, sz.y), c)

		# Reticle lock ring + connector lines to each zone card
		if target_screen_pos != Vector2.ZERO:
			draw_arc(target_screen_pos, 32.0, 0.0, TAU, 32, Color(0.20, 0.95, 1.0, 0.55), 1.8)
			for pt in zone_screen_points:
				var wp: Vector2 = pt.get("anchor", Vector2.ZERO) as Vector2
				var cp: Vector2 = pt.get("card", Vector2.ZERO) as Vector2
				var col: Color = pt.get("color", Color(0.20, 0.95, 1.0)) as Color
				draw_line(wp, cp, Color(col.r, col.g, col.b, 0.65), 1.6)
				draw_circle(wp, 4.5, col)


var _targeting: Node = null
var _overlay: _ScanlineOverlay = null
var _top_panel: PanelContainer = null
var _target_label: Label = null
var _energy_bar: ProgressBar = null
var _energy_label: Label = null
var _bottom_panel: PanelContainer = null
var _queue_label: Label = null
var _execute_btn: Button = null
var _undo_btn: Button = null
var _cancel_btn: Button = null
var _zone_buttons: Dictionary = {}


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("overclock_target_ui")
	visible = false
	_build_ui()


func bind_targeting(targeting_node: Node) -> void:
	_targeting = targeting_node
	if _targeting == null:
		return
	if _targeting.has_signal("lock_state_changed") and not _targeting.is_connected("lock_state_changed", _on_lock_state_changed):
		_targeting.connect("lock_state_changed", _on_lock_state_changed)
	if _targeting.has_signal("target_changed") and not _targeting.is_connected("target_changed", _on_target_changed):
		_targeting.connect("target_changed", _on_target_changed)
	if _targeting.has_signal("queue_changed") and not _targeting.is_connected("queue_changed", _on_queue_changed):
		_targeting.connect("queue_changed", _on_queue_changed)
	if _targeting.has_signal("energy_changed") and not _targeting.is_connected("energy_changed", _on_energy_changed):
		_targeting.connect("energy_changed", _on_energy_changed)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_overlay = _ScanlineOverlay.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_overlay)

	# Top Locked Target Header
	_top_panel = PanelContainer.new()
	_top_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top_panel.offset_left = -250.0
	_top_panel.offset_right = 250.0
	_top_panel.offset_top = 24.0
	_top_panel.offset_bottom = 96.0
	_top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.94, 1.0, 0.92)))
	root.add_child(_top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 4)
	_top_panel.add_child(top_vb)

	_target_label = Label.new()
	_target_label.text = "OVERCLOCK TARGET-LOCK"
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.add_theme_font_size_override("font_size", 15)
	_target_label.modulate = Color(0.28, 0.96, 1.0)
	top_vb.add_child(_target_label)

	var en_row := HBoxContainer.new()
	en_row.add_theme_constant_override("separation", 8)
	top_vb.add_child(en_row)

	_energy_bar = ProgressBar.new()
	_energy_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_energy_bar.custom_minimum_size = Vector2(0.0, 12.0)
	_energy_bar.max_value = OverclockTargetingScript.MAX_ENERGY
	_energy_bar.show_percentage = false
	_energy_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.04, 0.12, 0.18, 0.92)))
	_energy_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.18, 0.94, 1.0, 0.96)))
	en_row.add_child(_energy_bar)

	_energy_label = Label.new()
	_energy_label.text = "100 / 100 EN"
	_energy_label.add_theme_font_size_override("font_size", 12)
	_energy_label.modulate = Color(0.84, 0.98, 1.0)
	en_row.add_child(_energy_label)

	# 4 Floating Zone Cards
	for i in range(OverclockTargetingScript.ZONE_ORDER.size()):
		var zid := OverclockTargetingScript.ZONE_ORDER[i]
		var def: Dictionary = OverclockTargetingScript.ZONE_DEFS[zid]
		var accent: Color = def["accent"] as Color
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(188.0, 56.0)
		btn.size = Vector2(188.0, 56.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_stylebox_override("normal", _make_panel_style(accent))
		var hover_sb := _make_panel_style(accent.lightened(0.28))
		hover_sb.bg_color = Color(0.08, 0.18, 0.28, 0.94)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", hover_sb)
		var zone_copy := zid
		btn.pressed.connect(func() -> void:
			if _targeting != null:
				_targeting.queue_zone(zone_copy)
		)
		root.add_child(btn)
		_zone_buttons[zid] = btn

	# Bottom Execute / Cancel Bar
	_bottom_panel = PanelContainer.new()
	_bottom_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bottom_panel.offset_left = -290.0
	_bottom_panel.offset_right = 290.0
	_bottom_panel.offset_top = -102.0
	_bottom_panel.offset_bottom = -28.0
	_bottom_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.94, 1.0, 0.92)))
	root.add_child(_bottom_panel)

	var bot_vb := VBoxContainer.new()
	bot_vb.add_theme_constant_override("separation", 6)
	_bottom_panel.add_child(bot_vb)

	_queue_label = Label.new()
	_queue_label.text = "QUEUE: 0 / 4   |   [A/D] OR WHEEL: CYCLE TARGET   |   [1-4]: QUICK QUEUE"
	_queue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_queue_label.add_theme_font_size_override("font_size", 12)
	_queue_label.modulate = Color(0.86, 0.96, 1.0)
	bot_vb.add_child(_queue_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	bot_vb.add_child(btn_row)

	_execute_btn = Button.new()
	_execute_btn.text = "EXECUTE [E / SPACE]"
	_execute_btn.custom_minimum_size = Vector2(200.0, 32.0)
	_execute_btn.modulate = Color(0.28, 1.0, 0.72)
	_execute_btn.pressed.connect(func() -> void:
		if _targeting != null:
			_targeting.execute_queue()
	)
	btn_row.add_child(_execute_btn)

	_undo_btn = Button.new()
	_undo_btn.text = "UNDO"
	_undo_btn.custom_minimum_size = Vector2(88.0, 32.0)
	_undo_btn.pressed.connect(func() -> void:
		if _targeting != null:
			_targeting.undo_last_shot()
	)
	btn_row.add_child(_undo_btn)

	_cancel_btn = Button.new()
	_cancel_btn.text = "CANCEL [ESC / RMB]"
	_cancel_btn.custom_minimum_size = Vector2(180.0, 32.0)
	_cancel_btn.modulate = Color(1.0, 0.56, 0.44)
	_cancel_btn.pressed.connect(func() -> void:
		if _targeting != null:
			_targeting.cancel_lock()
	)
	btn_row.add_child(_cancel_btn)


func _make_panel_style(border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.08, 0.14, 0.88)
	sb.border_color = border_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	return sb


func _make_bar_style(fill_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.set_corner_radius_all(2)
	return sb


func _on_lock_state_changed(active: bool) -> void:
	visible = active
	if _overlay != null:
		_overlay.active = active
		_overlay.queue_redraw()
	if active:
		_refresh_header_and_queue()
		GamepadInputManagerScript.focus_first_visible_control(self)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _targeting == null:
		return
	if event.is_action_pressed("ui_cancel"):
		if _targeting.has_method("cancel_lock"):
			_targeting.call("cancel_lock")
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_tab_prev") or event.is_action_pressed("ui_tab_next"):
		var step := -1 if event.is_action_pressed("ui_tab_prev") else 1
		if _targeting.has_method("cycle_target"):
			_targeting.call("cycle_target", step)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _on_target_changed(_target: Node3D, _index: int, _total: int) -> void:
	_refresh_header_and_queue()


func _on_queue_changed(_queued_shots: Array) -> void:
	_refresh_header_and_queue()


func _on_energy_changed(_cur: float, _max_val: float) -> void:
	if visible:
		_refresh_header_and_queue()


func _refresh_header_and_queue() -> void:
	if _targeting == null:
		return
	var target: Node3D = _targeting.call("get_locked_target") as Node3D
	if _target_label != null:
		if target != null:
			var tname: String = str(target.call("get_display_name")) if target.has_method("get_display_name") else target.name
			_target_label.text = "LOCKED: %s   (%d / %d)   •   [A/D] CYCLE" % [
				tname.to_upper(),
				int(_targeting.call("get_target_index")) + 1,
				maxi(1, int(_targeting.call("get_target_count"))),
			]
		else:
			_target_label.text = "OVERCLOCK TARGET-LOCK"

	var avail := float(_targeting.call("get_available_energy"))
	if _energy_bar != null:
		_energy_bar.value = avail
	if _energy_label != null:
		_energy_label.text = "%d / %d EN" % [int(floor(avail)), int(OverclockTargetingScript.MAX_ENERGY)]

	var q: Array = _targeting.call("get_queued_shots") as Array
	if _queue_label != null:
		var tags: Array[String] = []
		for s in q:
			var zid := str(s.get("zone_id", "core"))
			tags.append(str(OverclockTargetingScript.ZONE_DEFS.get(zid, {}).get("short", zid.to_upper())))
		var summary := " -> ".join(tags) if not tags.is_empty() else "SELECT ZONES [1-4 OR CLICK]"
		_queue_label.text = "QUEUE %d/4:  %s" % [q.size(), summary]
	if _execute_btn != null:
		_execute_btn.disabled = q.is_empty()
		_execute_btn.text = "EXECUTE (%d) [E / SPACE]" % q.size() if not q.is_empty() else "EXECUTE [E / SPACE]"
	if _undo_btn != null:
		_undo_btn.disabled = q.is_empty()


func _process(_delta: float) -> void:
	if not visible or _targeting == null or not bool(_targeting.get("is_active")):
		return
	var target: Node3D = _targeting.call("get_locked_target") as Node3D
	var vp := get_viewport()
	if target == null or vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return

	var vp_size := vp.get_visible_rect().size
	var center_world: Vector3 = _targeting.call("get_zone_world_position", target, "core") as Vector3
	var center_screen := vp_size * 0.5
	if not cam.is_position_behind(center_world):
		center_screen = cam.unproject_position(center_world)
	center_screen.x = clampf(center_screen.x, 220.0, maxf(220.0, vp_size.x - 220.0))
	center_screen.y = clampf(center_screen.y, 160.0, maxf(160.0, vp_size.y - 180.0))

	# Clean radial layout around the locked enemy so the 4 clickable cards never overlap.
	var offsets := {
		"optic": Vector2(-248.0, -118.0),
		"core": Vector2(68.0, -118.0),
		"arm": Vector2(76.0, 26.0),
		"legs": Vector2(-256.0, 26.0),
	}

	var zones: Array = _targeting.call("get_zone_snapshot", target) as Array
	var line_pts: Array[Dictionary] = []
	for i in range(zones.size()):
		var z: Dictionary = zones[i]
		var zid := str(z["id"])
		var btn := _zone_buttons.get(zid) as Button
		if btn == null:
			continue
		var wp: Vector3 = z["world_pos"] as Vector3
		var anchor_2d := center_screen
		if not cam.is_position_behind(wp):
			anchor_2d = cam.unproject_position(wp)
		var card_pos := center_screen + (offsets.get(zid, Vector2.ZERO) as Vector2)
		card_pos.x = clampf(card_pos.x, 18.0, maxf(18.0, vp_size.x - 208.0))
		card_pos.y = clampf(card_pos.y, 108.0, maxf(108.0, vp_size.y - 172.0))
		btn.position = card_pos

		var q_cnt := int(z["queued_count"])
		var badge := "  [x%d]" % q_cnt if q_cnt > 0 else ""
		btn.text = "[%d] %s%s\n%d%% HIT  •  %d EN  •  %s" % [
			i + 1,
			str(z["label"]),
			badge,
			int(z["hit_pct"]),
			int(z["energy_cost"]),
			str(z["tag"]),
		]
		var hit_pct := int(z["hit_pct"])
		var text_col := Color(0.32, 1.0, 0.68) if hit_pct >= 80 else (Color(0.28, 0.94, 1.0) if hit_pct >= 62 else Color(1.0, 0.78, 0.28))
		btn.modulate = text_col if bool(z["can_afford"]) or q_cnt > 0 else Color(0.55, 0.62, 0.70, 0.75)

		var card_center := card_pos + Vector2(btn.size.x * 0.5, btn.size.y * 0.5)
		line_pts.append({"anchor": anchor_2d, "card": card_center, "color": z["accent"] as Color})

	if _overlay != null:
		_overlay.target_screen_pos = center_screen
		_overlay.zone_screen_points = line_pts
		_overlay.queue_redraw()
