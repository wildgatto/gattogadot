extends CanvasLayer
class_name TutorialHUD

## Compact, top-left 5-step interactive Boot Camp Tutorial Checklist HUD.
## Tracks live player actions and always offers a Skip button to jump straight
## to the 50-State Starting State Selector.

signal skip_to_state_selector_requested()
signal tutorial_step_completed(step_index: int)
signal tutorial_completed()

const STEPS: Array[String] = [
	"1. Move & Look: WASD to move, Space to jump",
	"2. Combat & Elements: Press 1–4 to switch, LMB to engage",
	"3. Rogue AI Abilities: [Q] Hijack, [F] EMP, or [C] Ping",
	"4. Loot & Interact: Press [E] on a Crate or Terminal",
	"5. Strategic Map: Press [M] to choose your first state",
]

var is_active: bool = false
var _completed: Array[bool] = [false, false, false, false, false]
var _moved: bool = false
var _jumped: bool = false
var _switched_element: bool = false
var _fired_or_killed: bool = false
var _used_ability: bool = false
var _interacted: bool = false
var _opened_map: bool = false

const BANNER_STEPS: Array[String] = [
	"BOOT CAMP — STEP 1/5: Walk to the Glowing Waypoint [WASD + Space]",
	"BOOT CAMP — STEP 2/5: Eliminate the Marked Corporate Bot [LMB, 1–4 Elements]",
	"BOOT CAMP — STEP 3/5: Test a Rogue AI Ability [Q] / [F] / [C]",
	"BOOT CAMP — STEP 4/5: Talk to the Governor or Ride the Hover Bike [E]",
	"BOOT CAMP — STEP 5/5: Press [M] to Open the 50-State Liberation Map",
]

var _panel: PanelContainer = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _step_labels: Array[Label] = []
var _skip_btn: Button = null
var _status_label: Label = null
var _beacon: MeshInstance3D = null
var _beacon_pulse: float = 0.0


func _ready() -> void:
	layer = 18
	visible = is_active
	_build_ui()
	_refresh_ui()
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if not SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.disconnect(_on_objective_event)


func start_tutorial() -> void:
	is_active = true
	visible = true
	for i in range(_completed.size()):
		_completed[i] = false
	_moved = false
	_jumped = false
	_switched_element = false
	_fired_or_killed = false
	_used_ability = false
	_interacted = false
	_opened_map = false
	_refresh_ui()


func stop_tutorial() -> void:
	is_active = false
	visible = false


func mark_interacted() -> void:
	if not is_active:
		return
	_interacted = true
	if not _completed[3]:
		_complete_step(3)


func mark_map_opened() -> void:
	if not is_active:
		return
	_opened_map = true
	if not _completed[4]:
		_complete_step(4)


func _on_objective_event(event_type: String, _object_id: String, _tags: PackedStringArray, _actor: Node) -> void:
	if not is_active:
		return
	if event_type == "enemy_killed" or event_type == "enemy_subverted":
		_fired_or_killed = true
		if _switched_element and not _completed[1]:
			_complete_step(1)
		if event_type == "enemy_subverted" and not _completed[2]:
			_complete_step(2)


func _input(event: InputEvent) -> void:
	if not is_active or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
	if code == KEY_TAB or code == KEY_K:
		skip_to_state_selector_requested.emit()
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if code == KEY_W or code == KEY_A or code == KEY_S or code == KEY_D:
		_moved = true
		_check_step_0()
	elif code == KEY_SPACE:
		_jumped = true
		_check_step_0()
	elif code == KEY_1 or code == KEY_2 or code == KEY_3 or code == KEY_4:
		_switched_element = true
		if _fired_or_killed and not _completed[1]:
			_complete_step(1)
	elif code == KEY_Q or code == KEY_F or code == KEY_C:
		_used_ability = true
		if not _completed[2]:
			_complete_step(2)
	elif code == KEY_E:
		_interacted = true
		if not _completed[3]:
			_complete_step(3)
	elif code == KEY_M or code == KEY_N:
		_opened_map = true
		if not _completed[4]:
			_complete_step(4)


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_fired_or_killed = true
		if _switched_element and not _completed[1]:
			_complete_step(1)


func _check_step_0() -> void:
	if _moved and _jumped and not _completed[0]:
		_complete_step(0)


func _complete_step(idx: int) -> void:
	if idx < 0 or idx >= _completed.size() or _completed[idx]:
		return
	_completed[idx] = true
	tutorial_step_completed.emit(idx)
	_refresh_ui()
	var all_done := true
	for c in _completed:
		if not c:
			all_done = false
			break
	if all_done:
		tutorial_completed.emit()


func _build_ui() -> void:
	# Top-Center unmistakable objective banner
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_panel.position = Vector2(0.0, 14.0)
	_banner_panel.custom_minimum_size = Vector2(620.0, 48.0)
	var bstyle := StyleBoxFlat.new()
	bstyle.bg_color = Color(0.03, 0.09, 0.16, 0.92)
	bstyle.border_color = Color(0.0, 0.92, 1.0, 0.95)
	bstyle.set_border_width_all(2)
	bstyle.set_corner_radius_all(8)
	bstyle.set_content_margin_all(10)
	_banner_panel.add_theme_stylebox_override("panel", bstyle)
	add_child(_banner_panel)

	var b_hbox := VBoxContainer.new()
	b_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	b_hbox.add_theme_constant_override("separation", 2)
	_banner_panel.add_child(b_hbox)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 17)
	_banner_label.add_theme_color_override("font_color", Color(0.88, 0.98, 1.0))
	b_hbox.add_child(_banner_label)

	var skip_hint := Label.new()
	skip_hint.text = "[K] Skip Tutorial  |  [TAB] State Selector"
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skip_hint.add_theme_font_size_override("font_size", 11)
	skip_hint.add_theme_color_override("font_color", Color(0.55, 0.85, 0.98))
	b_hbox.add_child(skip_hint)

	_panel = PanelContainer.new()
	_panel.position = Vector2(18.0, 18.0)
	_panel.custom_minimum_size = Vector2(390.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.14, 0.88)
	style.border_color = Color(0.24, 0.90, 1.0, 0.80)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "BOOT CAMP TUTORIAL"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
	vbox.add_child(title)

	_step_labels.clear()
	for i in range(STEPS.size()):
		var lbl := Label.new()
		lbl.text = "[ ] " + STEPS[i]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(lbl)
		_step_labels.append(lbl)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.30, 1.0, 0.55))
	vbox.add_child(_status_label)

	_skip_btn = Button.new()
	_skip_btn.text = "[TAB] Skip Tutorial -> Choose State"
	_skip_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_skip_btn.add_theme_font_size_override("font_size", 12)
	_skip_btn.pressed.connect(func() -> void: skip_to_state_selector_requested.emit())
	vbox.add_child(_skip_btn)


func _refresh_ui() -> void:
	var done_count := 0
	for i in range(_step_labels.size()):
		var done := _completed[i]
		if done:
			done_count += 1
		var lbl := _step_labels[i]
		lbl.text = ("%s %s" % ["[✓]" if done else "[ ]", STEPS[i]])
		lbl.add_theme_color_override(
			"font_color",
			Color(0.30, 1.0, 0.55) if done else Color(0.88, 0.93, 0.98)
		)
	if _status_label != null:
		_status_label.text = "Progress: %d / %d" % [done_count, STEPS.size()]
	if _banner_label != null:
		var current_idx := _get_current_step_index()
		if current_idx >= 0 and current_idx < BANNER_STEPS.size():
			_banner_label.text = BANNER_STEPS[current_idx]
		else:
			_banner_label.text = "BOOT CAMP COMPLETE — Press [M] to Deploy!"


func _get_current_step_index() -> int:
	for i in range(_completed.size()):
		if not _completed[i]:
			return i
	return -1


func _process(delta: float) -> void:
	if not is_active:
		if _beacon != null:
			_beacon.visible = false
		return
	_beacon_pulse += delta * 3.5
	var idx := _get_current_step_index()
	if idx < 0 or idx >= 4:
		if _beacon != null:
			_beacon.visible = false
		return
	_ensure_beacon()
	if _beacon == null:
		return
	var target_pos := _resolve_waypoint_position(idx)
	if target_pos == Vector3.INF:
		_beacon.visible = false
		return
	_beacon.visible = true
	_beacon.global_position = target_pos + Vector3(0.0, 6.0, 0.0)
	var s := 0.85 + sin(_beacon_pulse) * 0.2
	_beacon.scale = Vector3(s, 1.0, s)


func _ensure_beacon() -> void:
	if _beacon != null and is_instance_valid(_beacon):
		return
	if get_tree() == null or get_tree().current_scene == null:
		return
	_beacon = MeshInstance3D.new()
	_beacon.name = "TutorialWaypointBeacon"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.65
	cyl.height = 12.0
	cyl.radial_segments = 12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.92, 1.0, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(0.0, 0.95, 1.0)
	mat.emission_energy_multiplier = 2.6
	cyl.material = mat
	_beacon.mesh = cyl
	get_tree().current_scene.add_child(_beacon)


func _resolve_waypoint_position(step_idx: int) -> Vector3:
	if get_tree() == null:
		return Vector3.INF
	match step_idx:
		0:
			var p := get_tree().get_first_node_in_group("player") as Node3D
			if p != null:
				return p.global_position + (-p.global_transform.basis.z * 8.0)
		1, 2:
			var e := get_tree().get_first_node_in_group("enemies") as Node3D
			if e != null:
				return e.global_position
		3:
			var g := get_tree().get_first_node_in_group("governors") as Node3D
			if g != null:
				return g.global_position
			var v := get_tree().get_first_node_in_group("vehicles") as Node3D
			if v != null:
				return v.global_position
	return Vector3.INF
