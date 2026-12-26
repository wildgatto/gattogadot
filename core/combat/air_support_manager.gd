class_name AirSupportManager
extends Node3D

## Modular Tactical Air Support System for GattoGadot (Godot 4.7.1, Forward Plus).
## Features:
## - 4 selectable tactical aircraft strikes via [J] quick-picker (1-4 or click)
## - Live ground targeting beacon & directional flight-path arrow (up to 140m raycast)
## - 300-second (5:00) shared cooldown persisted across fast-travel / scene switches
##   (respects Harvester Gauntlet "Turbo Cooldowns" mutator: 2x cooldown speed)
## - Visible 3D overhead flyover aircraft with automatic .glb hot-swap from
##   res://packs/base_campaign/assets/models/vehicles/<id>.glb and bold stylized
##   procedural fallbacks matching each craft's silhouette
## - Thruster trails, nav lights, headlights, Doppler-style procedural engine audio
## - Laptop Low quality scaling (reduced particles / shadowless flashes)
## - Distinct combat effects for all 4 craft + PA Comms HUD radio confirmation

signal strike_called(strike_id: String, target_pos: Vector3, heading: Vector3)
signal strike_completed(strike_id: String)
signal cooldown_changed(remaining_sec: float, effective_remaining_sec: float, turbo_active: bool)
signal selector_toggled(is_open: bool)
signal targeting_changed(is_active: bool, strike_id: String)

const GlbModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

const COOLDOWN_SECONDS: float = 300.0
const TARGET_MAX_RANGE: float = 140.0
const SPAWN_DISTANCE: float = 260.0
const VEHICLES_DIR: String = "res://packs/base_campaign/assets/models/vehicles/"

const STRIKE_ORDER: Array[String] = [
	"air_warthog_strafer",
	"air_stealth_bomber",
	"air_emp_valkyrie",
	"air_cargo_lifter",
]

const STRIKE_SPECS: Dictionary = {
	"air_warthog_strafer": {
		"index": 1,
		"id": "air_warthog_strafer",
		"name": "A-99 Ironjaw",
		"callsign": "IRONJAW-1",
		"role": "Strafing Run",
		"desc": "Low-pass plasma-gatling corridor (60m x 14m) • Shreds armor & shields",
		"comms": "IRONJAW-1 INBOUND — CLEAR THE CORRIDOR!",
		"accent": Color(0.16, 0.90, 1.0),
		"wingspan": 16.5,
		"altitude": 28.0,
		"speed": 72.0,
		"engine_hz": 128.0,
		"engine_type": "jet",
	},
	"air_stealth_bomber": {
		"index": 2,
		"id": "air_stealth_bomber",
		"name": "Nightwing-X",
		"callsign": "NIGHTWING-X",
		"role": "Carpet Bombing",
		"desc": "High-alt rolling stick of 8 concussion bombs spaced 9m apart",
		"comms": "NIGHTWING-X ON FINAL APPROACH — BRACE FOR SHOCKWAVE!",
		"accent": Color(1.0, 0.54, 0.14),
		"wingspan": 22.0,
		"altitude": 55.0,
		"speed": 58.0,
		"engine_hz": 78.0,
		"engine_type": "bomber",
	},
	"air_emp_valkyrie": {
		"index": 3,
		"id": "air_emp_valkyrie",
		"name": "Sky-Valkyrie",
		"callsign": "VALKYRIE-2",
		"role": "EMP & Shield Orbit",
		"desc": "12s tight orbit • Blue arc EMP pulses strip shields, stun & +20% player shield",
		"comms": "VALKYRIE-2 ON STATION — EMP OVERCHARGE CYCLING!",
		"accent": Color(0.32, 0.68, 1.0),
		"wingspan": 15.5,
		"altitude": 35.0,
		"speed": 46.0,
		"engine_hz": 96.0,
		"engine_type": "rotor",
	},
	"air_cargo_lifter": {
		"index": 4,
		"id": "air_cargo_lifter",
		"name": "Atlas-7",
		"callsign": "ATLAS-7",
		"role": "Supply & Turret Drop",
		"desc": "Armored Supply Pod • Full refill + 2 defense turrets (30s) + Rare/Epic loot",
		"comms": "ATLAS-7 DROPPING SUPPLY POD — STAND CLEAR OF LZ!",
		"accent": Color(1.0, 0.80, 0.24),
		"wingspan": 18.5,
		"altitude": 30.0,
		"speed": 44.0,
		"engine_hz": 68.0,
		"engine_type": "heavy",
	},
}

# Persisted across scene reloads / fast-travel within the current runtime session.
static var _persisted_cooldown_remaining: float = 0.0

var cooldown_remaining: float = 0.0
var _player: CharacterBody3D = null
var _hud: CanvasLayer = null
var _comms_banner: CanvasLayer = null
var _effects_root: Node3D = null

var _selector_open: bool = false
var _targeting_active: bool = false
var _selected_strike_id: String = ""
var _target_pos: Vector3 = Vector3.ZERO
var _target_heading: Vector3 = Vector3.FORWARD
var _target_valid: bool = false

# UI nodes
var _status_layer: CanvasLayer = null
var _status_panel: PanelContainer = null
var _status_title_label: Label = null
var _status_timer_label: Label = null
var _status_bar: ProgressBar = null
var _status_border_style: StyleBoxFlat = null
var _selector_layer: CanvasLayer = null
var _selector_status_lbl: Label = null
var _selector_buttons: Dictionary = {}
var _targeting_bar_layer: CanvasLayer = null
var _targeting_bar_lbl: Label = null

# Targeting beacon visual
var _beacon_root: Node3D = null
var _beacon_ring: MeshInstance3D = null
var _beacon_pillar: MeshInstance3D = null
var _beacon_arrow: Node3D = null
var _beacon_light: OmniLight3D = null
var _beacon_corridor: Node3D = null
var _beacon_corridor_strike: String = ""
var _beacon_mat: StandardMaterial3D = null
var _beacon_pulse_t: float = 0.0

# Active strikes / projectiles / turrets / shake
var _active_aircraft: Array[Dictionary] = []
var _active_bombs: Array[Dictionary] = []
var _active_pods: Array[Dictionary] = []
var _active_turrets: Array[Dictionary] = []
var _active_flares: Array[Node3D] = []
var _shake_intensity: float = 0.0
var _shake_rng := RandomNumberGenerator.new()
var _rng := RandomNumberGenerator.new()
var _audio_cache: Dictionary = {}
var _ui_refresh_acc: float = 0.0
var _last_emitted_sec: int = -1
var _last_turbo_state: bool = false


func _ready() -> void:
	name = "AirSupportManager"
	add_to_group("air_support_manager")
	_rng.randomize()
	_shake_rng.randomize()
	cooldown_remaining = maxf(0.0, _persisted_cooldown_remaining)

	_effects_root = Node3D.new()
	_effects_root.name = "AirSupportEffects"
	add_child(_effects_root)

	_build_status_hud()
	_build_selector_hud()
	_build_targeting_bar()
	_build_targeting_beacon()
	_refresh_status_hud(true)


func _exit_tree() -> void:
	_persisted_cooldown_remaining = cooldown_remaining
	_reset_camera_shake()
	cleanup_active_strikes()


func bind_runtime(player_node: CharacterBody3D, hud_node: CanvasLayer = null, comms_node: CanvasLayer = null) -> void:
	_player = player_node
	if hud_node != null:
		_hud = hud_node
	if comms_node != null:
		_comms_banner = comms_node


func is_selector_open() -> bool:
	return _selector_open


func is_targeting() -> bool:
	return _targeting_active


func is_ready() -> bool:
	return cooldown_remaining <= 0.001


func get_cooldown_multiplier() -> float:
	var p := _get_player()
	if p != null and p.has_meta("cooldown_speed_mult"):
		var meta_mult := float(p.get_meta("cooldown_speed_mult", 1.0))
		if meta_mult > 1.01:
			return maxf(0.1, meta_mult)
	if is_inside_tree() and get_tree() != null:
		var gauntlet := get_tree().get_first_node_in_group("harvester_gauntlet")
		if gauntlet != null and is_instance_valid(gauntlet):
			var muts: Variant = gauntlet.get("mutators")
			if muts is Dictionary and bool((muts as Dictionary).get("turbo_cooldowns", false)):
				return 2.0
	return 1.0


func get_effective_cooldown_remaining() -> float:
	if cooldown_remaining <= 0.0:
		return 0.0
	return cooldown_remaining / maxf(get_cooldown_multiplier(), 0.1)


func toggle_selector() -> void:
	if _targeting_active:
		cancel_targeting()
		return
	if _selector_open:
		close_selector()
	else:
		open_selector()


func open_selector() -> void:
	if _is_external_overlay_open():
		return
	if _targeting_active:
		cancel_targeting()
	_selector_open = true
	_refresh_selector_hud()
	if _selector_layer != null:
		_selector_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	selector_toggled.emit(true)


func close_selector(restore_mouse: bool = true) -> void:
	if not _selector_open:
		return
	_selector_open = false
	if _selector_layer != null:
		_selector_layer.visible = false
	if restore_mouse and not _targeting_active and not _is_external_overlay_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	selector_toggled.emit(false)


func select_strike(strike_id: String) -> bool:
	if not STRIKE_SPECS.has(strike_id):
		return false
	if not is_ready():
		var eff := get_effective_cooldown_remaining()
		_toast("Air Support cooling down: %s" % _format_mmss(eff), 2.5)
		return false
	_selected_strike_id = strike_id
	close_selector(false)
	_enter_targeting_mode(strike_id)
	return true


func cancel_targeting() -> void:
	if not _targeting_active:
		return
	_targeting_active = false
	_selected_strike_id = ""
	if _beacon_root != null:
		_beacon_root.visible = false
	if _targeting_bar_layer != null:
		_targeting_bar_layer.visible = false
	if not _is_external_overlay_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	targeting_changed.emit(false, "")


func cleanup_active_strikes() -> void:
	cancel_targeting()
	close_selector(false)
	_reset_camera_shake()

	for entry in _active_aircraft:
		var n := entry.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_active_aircraft.clear()

	for entry in _active_bombs:
		var n := entry.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_active_bombs.clear()

	for entry in _active_pods:
		var n := entry.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_active_pods.clear()

	for entry in _active_turrets:
		var n := entry.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_active_turrets.clear()

	for flare in _active_flares:
		if flare != null and is_instance_valid(flare):
			flare.queue_free()
	_active_flares.clear()

	if _effects_root != null and is_instance_valid(_effects_root):
		for child in _effects_root.get_children():
			child.queue_free()


func call_strike_at(strike_id: String, world_pos: Vector3, heading: Vector3, consume_cooldown: bool = true) -> bool:
	if not STRIKE_SPECS.has(strike_id):
		return false
	if consume_cooldown and not is_ready():
		return false

	var spec: Dictionary = STRIKE_SPECS[strike_id]
	var flat_heading := Vector3(heading.x, 0.0, heading.z)
	if flat_heading.length_squared() < 0.001:
		flat_heading = Vector3.FORWARD
	else:
		flat_heading = flat_heading.normalized()

	if consume_cooldown:
		cooldown_remaining = COOLDOWN_SECONDS
		_persisted_cooldown_remaining = cooldown_remaining
		_refresh_status_hud(true)

	_spawn_signal_flare(world_pos, spec["accent"] as Color)
	_broadcast_comms(spec)
	_spawn_aircraft_run(spec, world_pos, flat_heading)
	strike_called.emit(strike_id, world_pos, flat_heading)
	return true


# ---------------------------------------------------------------------------
# Input handling
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("air_support"):
		if not _is_external_overlay_open():
			toggle_selector()
			_consume_input()
			return

	if _selector_open:
		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo:
				var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
				if code == KEY_ESCAPE or code == KEY_J:
					close_selector(true)
					_consume_input()
					return
				if code >= KEY_1 and code <= KEY_4:
					var idx := code - KEY_1
					if idx < STRIKE_ORDER.size():
						select_strike(STRIKE_ORDER[idx])
					_consume_input()
					return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				close_selector(true)
				_consume_input()
				return
		return

	if _targeting_active:
		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo:
				var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
				if code == KEY_ESCAPE:
					cancel_targeting()
					_consume_input()
					return
				if code >= KEY_1 and code <= KEY_4:
					var idx := code - KEY_1
					if idx < STRIKE_ORDER.size() and is_ready():
						_selected_strike_id = STRIKE_ORDER[idx]
						_enter_targeting_mode(_selected_strike_id)
					_consume_input()
					return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					_confirm_targeting()
					_consume_input()
					return
				elif mb.button_index == MOUSE_BUTTON_RIGHT:
					cancel_targeting()
					_consume_input()
					return


func _consume_input() -> void:
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Process & Physics loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	var cd_mult := get_cooldown_multiplier()
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta * cd_mult)
		_persisted_cooldown_remaining = cooldown_remaining

	_ui_refresh_acc += delta
	if _ui_refresh_acc >= 0.12:
		_ui_refresh_acc = 0.0
		_refresh_status_hud(false)
		if _selector_open:
			_refresh_selector_hud()

	if _targeting_active:
		_update_targeting_beacon(delta)

	_update_camera_shake(delta)


func _physics_process(delta: float) -> void:
	if _is_external_overlay_open() and (_selector_open or _targeting_active):
		cancel_targeting()
		close_selector(false)

	_tick_aircraft(delta)
	_tick_bombs(delta)
	_tick_pods(delta)
	_tick_turrets(delta)


# ---------------------------------------------------------------------------
# Phase 1: HUD, Selector & Targeting Beacon
# ---------------------------------------------------------------------------

func _build_status_hud() -> void:
	_status_layer = CanvasLayer.new()
	_status_layer.name = "AirSupportStatusHUD"
	_status_layer.layer = 14
	add_child(_status_layer)

	_status_panel = PanelContainer.new()
	_status_panel.name = "AirSupportBadge"
	_status_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_status_panel.offset_left = -250.0
	_status_panel.offset_right = -18.0
	_status_panel.offset_top = 186.0
	_status_panel.offset_bottom = 232.0
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_status_border_style = StyleBoxFlat.new()
	_status_border_style.bg_color = Color(0.04, 0.07, 0.13, 0.86)
	_status_border_style.border_color = Color(0.18, 0.90, 1.0, 0.82)
	_status_border_style.set_border_width_all(1)
	_status_border_style.set_corner_radius_all(5)
	_status_border_style.set_content_margin_all(7)
	_status_panel.add_theme_stylebox_override("panel", _status_border_style)
	_status_layer.add_child(_status_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_status_panel.add_child(vbox)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vbox.add_child(row)

	_status_title_label = Label.new()
	_status_title_label.text = "AIR SUPPORT READY"
	_status_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_title_label.add_theme_font_size_override("font_size", 11)
	_status_title_label.modulate = Color(0.24, 0.94, 1.0)
	row.add_child(_status_title_label)

	_status_timer_label = Label.new()
	_status_timer_label.text = "[J]"
	_status_timer_label.add_theme_font_size_override("font_size", 11)
	_status_timer_label.modulate = Color(0.92, 0.97, 1.0)
	row.add_child(_status_timer_label)

	_status_bar = ProgressBar.new()
	_status_bar.min_value = 0.0
	_status_bar.max_value = COOLDOWN_SECONDS
	_status_bar.value = COOLDOWN_SECONDS
	_status_bar.show_percentage = false
	_status_bar.custom_minimum_size = Vector2(0.0, 4.0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.14, 0.22, 0.9)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.18, 0.92, 1.0)
	fill.set_corner_radius_all(2)
	_status_bar.add_theme_stylebox_override("background", bg)
	_status_bar.add_theme_stylebox_override("fill", fill)
	vbox.add_child(_status_bar)


func _build_selector_hud() -> void:
	_selector_layer = CanvasLayer.new()
	_selector_layer.name = "AirSupportSelectorHUD"
	_selector_layer.layer = 34
	_selector_layer.visible = false
	add_child(_selector_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_selector_layer.add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.07, 0.48)
	dimmer.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_selector(true)
	)
	root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -350.0
	panel.offset_right = 350.0
	panel.offset_top = -195.0
	panel.offset_bottom = 195.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.13, 0.96)
	sb.border_color = Color(0.20, 0.90, 1.0, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "TACTICAL AIR SUPPORT  [J]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	title.modulate = Color(0.24, 0.92, 1.0)
	hdr.add_child(title)

	_selector_status_lbl = Label.new()
	_selector_status_lbl.text = "READY"
	_selector_status_lbl.add_theme_font_size_override("font_size", 13)
	_selector_status_lbl.modulate = Color(0.32, 1.0, 0.64)
	hdr.add_child(_selector_status_lbl)

	var sub := Label.new()
	sub.text = "Press [1]-[4] or click a strike package, then Left-Click ground to launch beacon (5:00 shared cooldown)."
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.76, 0.84, 0.94)
	vbox.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	for sid in STRIKE_ORDER:
		var spec: Dictionary = STRIKE_SPECS[sid]
		var accent: Color = spec["accent"] as Color
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(310.0, 96.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "[%d] %s — %s\n%s" % [int(spec["index"]), str(spec["name"]), str(spec["role"]), str(spec["desc"])]
		btn.add_theme_font_size_override("font_size", 12)

		var btn_sb := StyleBoxFlat.new()
		btn_sb.bg_color = Color(0.08, 0.12, 0.20, 0.95)
		btn_sb.border_color = accent
		btn_sb.set_border_width_all(2)
		btn_sb.set_corner_radius_all(6)
		btn_sb.set_content_margin_all(10)
		var btn_hover := btn_sb.duplicate() as StyleBoxFlat
		btn_hover.bg_color = Color(0.12, 0.19, 0.30, 0.98)
		btn.add_theme_stylebox_override("normal", btn_sb)
		btn.add_theme_stylebox_override("hover", btn_hover)
		btn.add_theme_stylebox_override("pressed", btn_hover)
		btn.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
		btn.pressed.connect(func() -> void: select_strike(sid))
		grid.add_child(btn)
		_selector_buttons[sid] = btn

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel  [Esc / J / RMB]"
	cancel_btn.pressed.connect(func() -> void: close_selector(true))
	vbox.add_child(cancel_btn)


func _build_targeting_bar() -> void:
	_targeting_bar_layer = CanvasLayer.new()
	_targeting_bar_layer.name = "AirSupportTargetingBar"
	_targeting_bar_layer.layer = 18
	_targeting_bar_layer.visible = false
	add_child(_targeting_bar_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -260.0
	panel.offset_right = 260.0
	panel.offset_top = -152.0
	panel.offset_bottom = -112.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.14, 0.90)
	sb.border_color = Color(0.20, 0.92, 1.0, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	_targeting_bar_layer.add_child(panel)

	_targeting_bar_lbl = Label.new()
	_targeting_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_targeting_bar_lbl.add_theme_font_size_override("font_size", 13)
	_targeting_bar_lbl.modulate = Color(0.95, 0.98, 1.0)
	panel.add_child(_targeting_bar_lbl)


func _build_targeting_beacon() -> void:
	_beacon_root = Node3D.new()
	_beacon_root.name = "AirSupportTargetingBeacon"
	_beacon_root.visible = false
	add_child(_beacon_root)

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.albedo_color = Color(0.18, 0.92, 1.0, 0.92)
	_beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_beacon_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.6
	torus.outer_radius = 3.05
	torus.material = _beacon_mat
	_beacon_ring.mesh = torus
	_beacon_ring.position = Vector3(0.0, 0.18, 0.0)
	_beacon_root.add_child(_beacon_ring)

	var inner_ring := MeshInstance3D.new()
	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = 0.75
	inner_torus.outer_radius = 0.95
	inner_torus.material = _beacon_mat
	inner_ring.mesh = inner_torus
	inner_ring.position = Vector3(0.0, 0.18, 0.0)
	_beacon_root.add_child(inner_ring)

	_beacon_pillar = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.42
	cyl.height = 46.0
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pmat.albedo_color = Color(0.18, 0.92, 1.0, 0.28)
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cyl.material = pmat
	_beacon_pillar.mesh = cyl
	_beacon_pillar.position = Vector3(0.0, 23.0, 0.0)
	_beacon_root.add_child(_beacon_pillar)

	_beacon_arrow = Node3D.new()
	_beacon_arrow.name = "FlightPathArrow"
	_beacon_root.add_child(_beacon_arrow)

	var shaft := MeshInstance3D.new()
	var shaft_box := BoxMesh.new()
	shaft_box.size = Vector3(0.9, 0.12, 16.0)
	shaft_box.material = _beacon_mat
	shaft.mesh = shaft_box
	shaft.position = Vector3(0.0, 0.22, -10.5)
	_beacon_arrow.add_child(shaft)

	var head := MeshInstance3D.new()
	var cone := PrismMesh.new()
	cone.size = Vector3(3.6, 4.2, 0.14)
	cone.material = _beacon_mat
	head.mesh = cone
	head.position = Vector3(0.0, 0.22, -20.2)
	head.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_beacon_arrow.add_child(head)

	_beacon_corridor = Node3D.new()
	_beacon_corridor.name = "CorridorOverlay"
	_beacon_arrow.add_child(_beacon_corridor)

	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = Color(0.18, 0.92, 1.0)
	_beacon_light.light_energy = 5.0
	_beacon_light.omni_range = 18.0
	_beacon_light.shadow_enabled = false
	_beacon_light.position = Vector3(0.0, 2.2, 0.0)
	_beacon_root.add_child(_beacon_light)


func _rebuild_corridor_overlay(strike_id: String, accent: Color) -> void:
	if _beacon_corridor == null or _beacon_corridor_strike == strike_id:
		return
	_beacon_corridor_strike = strike_id
	for ch in _beacon_corridor.get_children():
		ch.queue_free()

	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.62)

	match strike_id:
		"air_warthog_strafer":
			# 60m x 14m strafing corridor rails
			for sx in [-7.0, 7.0]:
				var rail := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.45, 0.10, 60.0)
				box.material = line_mat
				rail.mesh = box
				rail.position = Vector3(sx, 0.16, 0.0)
				_beacon_corridor.add_child(rail)
		"air_stealth_bomber":
			# 8 bomb drop markers spaced 9m apart along path
			for i in range(8):
				var z_off := -31.5 + float(i) * 9.0
				var marker := MeshInstance3D.new()
				var ring := TorusMesh.new()
				ring.inner_radius = 1.6
				ring.outer_radius = 2.0
				ring.material = line_mat
				marker.mesh = ring
				marker.position = Vector3(0.0, 0.16, z_off)
				_beacon_corridor.add_child(marker)
		"air_emp_valkyrie":
			# 35m EMP pulse radius ring
			var emp_ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 34.4
			tm.outer_radius = 35.0
			tm.rings = 16
			tm.ring_segments = 48
			tm.material = line_mat
			emp_ring.mesh = tm
			emp_ring.position = Vector3(0.0, 0.18, 0.0)
			_beacon_corridor.add_child(emp_ring)
		"air_cargo_lifter":
			# LZ drop circle
			var lz := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 5.4
			tm.outer_radius = 6.0
			tm.material = line_mat
			lz.mesh = tm
			lz.position = Vector3(0.0, 0.18, 0.0)
			_beacon_corridor.add_child(lz)


func _enter_targeting_mode(strike_id: String) -> void:
	var spec: Dictionary = STRIKE_SPECS[strike_id]
	var accent: Color = spec["accent"] as Color
	_targeting_active = true
	_selected_strike_id = strike_id
	_beacon_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.92)
	var pmat := (_beacon_pillar.mesh as CylinderMesh).material as StandardMaterial3D
	if pmat != null:
		pmat.albedo_color = Color(accent.r, accent.g, accent.b, 0.28)
	if _beacon_light != null:
		_beacon_light.light_color = accent
		_beacon_light.visible = CombatJuice.is_high_quality()
	_beacon_corridor_strike = ""
	_rebuild_corridor_overlay(strike_id, accent)

	if _targeting_bar_lbl != null:
		_targeting_bar_lbl.text = "%s TARGETING   •   [LMB] CALL STRIKE   •   [RMB / Esc] CANCEL" % str(spec["name"]).to_upper()
		_targeting_bar_lbl.modulate = accent.lerp(Color.WHITE, 0.35)
	if _targeting_bar_layer != null:
		_targeting_bar_layer.visible = true
	if _beacon_root != null:
		_beacon_root.visible = true

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	targeting_changed.emit(true, strike_id)


func _update_targeting_beacon(delta: float) -> void:
	var cam := _get_camera()
	var p := _get_player()
	if cam == null or p == null:
		return

	_beacon_pulse_t += delta
	var origin := cam.global_position
	var forward := -cam.global_transform.basis.z
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() < 0.0001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()

	var hit_pos := origin + forward * TARGET_MAX_RANGE
	var found_ground := false
	var world_3d := get_world_3d()
	if world_3d != null:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * TARGET_MAX_RANGE)
		query.exclude = [p.get_rid()]
		query.collide_with_areas = false
		var hit := world_3d.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			hit_pos = hit["position"] as Vector3
			found_ground = true

	if not found_ground:
		# Fallback intersection with horizontal plane at player feet so sky-aiming still tracks cleanly.
		var plane_y := p.global_position.y
		if forward.y < -0.02:
			var t := clampf((plane_y - origin.y) / forward.y, 4.0, TARGET_MAX_RANGE)
			hit_pos = origin + forward * t
		else:
			hit_pos = p.global_position + flat_fwd * 45.0
			hit_pos.y = plane_y

	_target_pos = hit_pos
	_target_heading = flat_fwd
	_target_valid = true

	if _beacon_root != null:
		_beacon_root.global_position = _target_pos
	if _beacon_ring != null:
		var pulse := 1.0 + sin(_beacon_pulse_t * 6.5) * 0.12
		_beacon_ring.scale = Vector3(pulse, 1.0, pulse)
		_beacon_ring.rotation.y += delta * 1.6
	if _beacon_arrow != null:
		_beacon_arrow.look_at(_target_pos + _target_heading * 10.0, Vector3.UP)


func _confirm_targeting() -> void:
	if not _targeting_active or not _target_valid or _selected_strike_id.is_empty():
		return
	var sid := _selected_strike_id
	var pos := _target_pos
	var heading := _target_heading
	cancel_targeting()
	call_strike_at(sid, pos, heading, true)


func _refresh_status_hud(force: bool) -> void:
	var eff := get_effective_cooldown_remaining()
	var sec := int(ceilf(eff))
	var turbo := get_cooldown_multiplier() > 1.05
	if not force and sec == _last_emitted_sec and turbo == _last_turbo_state:
		return
	_last_emitted_sec = sec
	_last_turbo_state = turbo

	var ready := is_ready()
	if _status_title_label != null:
		if ready:
			_status_title_label.text = "AIR SUPPORT READY"
			_status_title_label.modulate = Color(0.24, 0.96, 1.0)
		else:
			_status_title_label.text = "AIR SUPPORT: %s" % _format_mmss(eff)
			_status_title_label.modulate = Color(1.0, 0.68, 0.22)
	if _status_timer_label != null:
		if ready:
			_status_timer_label.text = "[J] ×2" if turbo else "[J]"
			_status_timer_label.modulate = Color(0.45, 1.0, 0.68) if turbo else Color(0.88, 0.96, 1.0)
		else:
			_status_timer_label.text = "TURBO ×2" if turbo else "REARM"
			_status_timer_label.modulate = Color(0.45, 1.0, 0.68) if turbo else Color(0.95, 0.72, 0.36)
	if _status_border_style != null:
		_status_border_style.border_color = Color(0.20, 0.92, 1.0, 0.85) if ready else Color(1.0, 0.58, 0.16, 0.78)
	if _status_bar != null:
		_status_bar.max_value = COOLDOWN_SECONDS
		_status_bar.value = COOLDOWN_SECONDS - cooldown_remaining
		var fill := _status_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill != null:
			fill.bg_color = Color(0.18, 0.92, 1.0) if ready else Color(1.0, 0.58, 0.16)

	cooldown_changed.emit(cooldown_remaining, eff, turbo)


func _refresh_selector_hud() -> void:
	var ready := is_ready()
	var eff := get_effective_cooldown_remaining()
	var turbo := get_cooldown_multiplier() > 1.05
	if _selector_status_lbl != null:
		if ready:
			_selector_status_lbl.text = "READY  (TURBO ×2)" if turbo else "READY"
			_selector_status_lbl.modulate = Color(0.32, 1.0, 0.64)
		else:
			_selector_status_lbl.text = "COOLDOWN: %s%s" % [_format_mmss(eff), "  (TURBO ×2)" if turbo else ""]
			_selector_status_lbl.modulate = Color(1.0, 0.64, 0.20)
	for sid in _selector_buttons.keys():
		var btn := _selector_buttons[sid] as Button
		if btn != null:
			btn.disabled = not ready
			btn.modulate = Color.WHITE if ready else Color(0.62, 0.66, 0.72, 0.85)


# ---------------------------------------------------------------------------
# Phase 2: Signal Flare, .glb Hot-Swap & Procedural 3D Aircraft Meshes
# ---------------------------------------------------------------------------

func _spawn_signal_flare(pos: Vector3, color: Color) -> void:
	var flare := Node3D.new()
	flare.name = "SignalFlare"
	_effects_root.add_child(flare)
	flare.global_position = pos
	_active_flares.append(flare)

	# Smoke canister
	var can := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.14
	cm.height = 0.45
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = color
	cmat.emission_enabled = true
	cmat.emission = color
	cmat.emission_energy_multiplier = 4.0
	cm.material = cmat
	can.mesh = cm
	can.position = Vector3(0.0, 0.22, 0.0)
	flare.add_child(can)

	# Tall vertical laser/flare beam
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.22
	bm.height = 55.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.material = bmat
	beam.mesh = bm
	beam.position = Vector3(0.0, 27.5, 0.0)
	flare.add_child(beam)

	# Colored smoke plume scaled for Laptop Low
	var smoke := GPUParticles3D.new()
	smoke.amount = 36 if CombatJuice.is_high_quality() else 12
	smoke.lifetime = 2.6
	smoke.emitting = true
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.15, 1.0, 0.08)
	proc.spread = 18.0
	proc.initial_velocity_min = 4.0
	proc.initial_velocity_max = 9.0
	proc.gravity = Vector3(0.6, 0.8, 0.2)
	proc.scale_min = 0.6
	proc.scale_max = 2.1
	proc.color = Color(color.r, color.g, color.b, 0.72)
	smoke.process_material = proc
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 0.85)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = Color(color.r, color.g, color.b, 0.52)
	q.material = qm
	smoke.draw_pass_1 = q
	smoke.position = Vector3(0.0, 0.4, 0.0)
	flare.add_child(smoke)

	if CombatJuice.is_high_quality():
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 7.0
		light.omni_range = 20.0
		light.shadow_enabled = false
		light.position = Vector3(0.0, 1.4, 0.0)
		flare.add_child(light)

	var flare_ref: WeakRef = weakref(flare)
	var self_ref: WeakRef = weakref(self)
	var tw := flare.create_tween()
	tw.tween_interval(14.0)
	tw.tween_callback(func() -> void:
		var fl := flare_ref.get_ref() as Node
		if fl != null and is_instance_valid(fl):
			var mgr := self_ref.get_ref() as Node
			if mgr != null and is_instance_valid(mgr):
				var flares: Array = mgr.get("_active_flares")
				flares.erase(fl)
			fl.queue_free()
	)


func _build_aircraft_visual(spec: Dictionary) -> Dictionary:
	var craft_id := str(spec["id"])
	var target_span := float(spec["wingspan"])
	var accent: Color = spec["accent"] as Color
	var root := Node3D.new()
	root.name = "Aircraft_%s" % craft_id

	var glb_path := VEHICLES_DIR + craft_id + ".glb"
	var loaded_model: Node3D = null
	if ResourceLoader.exists(glb_path):
		var res := ResourceLoader.load(glb_path)
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate()
			if inst is Node3D:
				loaded_model = inst as Node3D
	if loaded_model == null:
		loaded_model = GlbModelLoaderScript.load_glb(glb_path)

	var rotors: Array[Node3D] = []
	var thruster_offsets: Array[Vector3] = []

	if loaded_model != null:
		_auto_scale_wingspan(loaded_model, target_span)
		root.add_child(loaded_model)
		thruster_offsets = [Vector3(-target_span * 0.14, 0.0, target_span * 0.32), Vector3(target_span * 0.14, 0.0, target_span * 0.32)]
	else:
		var built := _build_procedural_aircraft(craft_id, accent)
		root.add_child(built["node"] as Node3D)
		rotors = built["rotors"] as Array[Node3D]
		thruster_offsets = built["thrusters"] as Array[Vector3]

	# Nav lights (red port / green starboard + strobe)
	for side in [-1.0, 1.0]:
		var nav := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.24
		sm.height = 0.48
		var nm := StandardMaterial3D.new()
		nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		nm.albedo_color = Color(1.0, 0.18, 0.16) if side < 0.0 else Color(0.18, 1.0, 0.42)
		sm.material = nm
		nav.mesh = sm
		nav.position = Vector3(side * target_span * 0.48, 0.0, 0.0)
		root.add_child(nav)

	# Thruster trails (scaled for Laptop Low)
	var is_high := CombatJuice.is_high_quality()
	for offset in thruster_offsets:
		var trail := GPUParticles3D.new()
		trail.amount = 28 if is_high else 10
		trail.lifetime = 0.85
		trail.emitting = true
		var pmat := ParticleProcessMaterial.new()
		pmat.direction = Vector3(0.0, 0.0, 1.0)
		pmat.spread = 8.0
		pmat.initial_velocity_min = 6.0
		pmat.initial_velocity_max = 12.0
		pmat.scale_min = 0.5
		pmat.scale_max = 1.6
		pmat.color = Color(accent.r, accent.g, accent.b, 0.72)
		trail.process_material = pmat
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 0.75)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.albedo_color = Color(accent.r, accent.g, accent.b, 0.65)
		q.material = qm
		trail.draw_pass_1 = q
		trail.position = offset
		root.add_child(trail)

	# Nose headlight / searchlight (High preset)
	if is_high:
		var spot := SpotLight3D.new()
		spot.light_color = accent.lerp(Color.WHITE, 0.5)
		spot.light_energy = 10.0
		spot.spot_range = 75.0
		spot.spot_angle = 26.0
		spot.shadow_enabled = false
		spot.position = Vector3(0.0, -0.8, -target_span * 0.28)
		spot.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		root.add_child(spot)

	# Doppler-style engine audio
	var engine_audio := AudioStreamPlayer3D.new()
	engine_audio.name = "EngineAudio"
	engine_audio.max_distance = 360.0
	engine_audio.unit_size = 42.0
	engine_audio.volume_db = -3.0
	engine_audio.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	if DisplayServer.get_name() != "headless":
		engine_audio.stream = _get_engine_wav(str(spec["engine_type"]), float(spec["engine_hz"]))
		engine_audio.autoplay = true
	root.add_child(engine_audio)

	return {"node": root, "rotors": rotors, "audio": engine_audio}


func _auto_scale_wingspan(model: Node3D, target_span: float) -> void:
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for cx in [0.0, 1.0]:
					for cy in [0.0, 1.0]:
						for cz in [0.0, 1.0]:
							var corner := aabb.position + Vector3(aabb.size.x * cx, aabb.size.y * cy, aabb.size.z * cz)
							var wc: Vector3 = xf * corner
							min_v = Vector3(minf(min_v.x, wc.x), minf(min_v.y, wc.y), minf(min_v.z, wc.z))
							max_v = Vector3(maxf(max_v.x, wc.x), maxf(max_v.y, wc.y), maxf(max_v.z, wc.z))
							found = true
		for ch in cur.get_children():
			stack.append(ch)
	if not found:
		return
	var span_x := max_v.x - min_v.x
	var span_z := max_v.z - min_v.z
	var raw_span := maxf(span_x, span_z)
	if raw_span > 0.01:
		var s := target_span / raw_span
		model.scale = Vector3.ONE * s
		# Align longer wingspan across X so nose faces -Z.
		if span_z > span_x * 1.15:
			model.rotation.y = PI * 0.5


func _make_hull_mat(color: Color, metallic: float = 0.68, roughness: float = 0.34, emission_col: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
	return m


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 12
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build_procedural_aircraft(craft_id: String, accent: Color) -> Dictionary:
	var g := Node3D.new()
	var rotors: Array[Node3D] = []
	var thrusters: Array[Vector3] = []
	var glow_mat := _make_hull_mat(accent, 0.1, 0.2, accent, 4.2)

	match craft_id:
		"air_warthog_strafer":
			# Twin-engine straight-wing heavy strafer (nose faces -Z)
			var hull := _make_hull_mat(Color(0.24, 0.28, 0.34), 0.72, 0.36)
			var trim := _make_hull_mat(Color(0.12, 0.16, 0.22), 0.80, 0.28)
			_add_box(g, Vector3(2.2, 1.9, 13.5), Vector3(0.0, 0.0, 0.0), hull)
			_add_cyl(g, 0.35, 1.05, 3.2, Vector3(0.0, -0.05, -8.2), trim, Vector3(-90.0, 0.0, 0.0))
			# Nose gatling barrel
			_add_cyl(g, 0.28, 0.28, 2.2, Vector3(0.0, -0.55, -9.2), glow_mat, Vector3(-90.0, 0.0, 0.0))
			# Canopy
			_add_box(g, Vector3(1.5, 0.95, 3.4), Vector3(0.0, 1.15, -3.2), glow_mat)
			# Straight heavy wings
			_add_box(g, Vector3(16.6, 0.48, 2.7), Vector3(0.0, -0.1, 0.4), hull)
			# Tailplane & twin vertical stabilizers
			_add_box(g, Vector3(6.8, 0.36, 1.8), Vector3(0.0, 0.25, 6.2), hull)
			for s in [-1.0, 1.0]:
				_add_box(g, Vector3(0.38, 2.8, 2.2), Vector3(s * 3.1, 1.3, 6.1), trim)
				# High-mounted twin rear turbofans
				_add_cyl(g, 0.95, 0.95, 3.8, Vector3(s * 2.1, 1.1, 3.8), trim, Vector3(-90.0, 0.0, 0.0))
				_add_cyl(g, 0.72, 0.72, 0.35, Vector3(s * 2.1, 1.1, 5.75), glow_mat, Vector3(-90.0, 0.0, 0.0))
				thrusters.append(Vector3(s * 2.1, 1.1, 6.0))
		"air_stealth_bomber":
			# Wide obsidian flying-wing stealth bomber (nose faces -Z)
			var obsidian := _make_hull_mat(Color(0.07, 0.08, 0.11), 0.78, 0.24)
			var edge := _make_hull_mat(Color(0.14, 0.16, 0.20), 0.85, 0.22)
			# Center fuselage diamond
			_add_box(g, Vector3(6.4, 1.4, 8.8), Vector3(0.0, 0.0, -1.0), obsidian)
			_add_cyl(g, 0.15, 2.8, 4.2, Vector3(0.0, -0.05, -6.4), obsidian, Vector3(-90.0, 0.0, 0.0))
			# Swept wide flying wings
			for s in [-1.0, 1.0]:
				_add_box(g, Vector3(11.6, 0.55, 4.6), Vector3(s * 6.4, -0.1, 1.1), obsidian, Vector3(0.0, -s * 26.0, 0.0))
				_add_box(g, Vector3(10.8, 0.20, 0.55), Vector3(s * 6.3, -0.1, -0.9), glow_mat, Vector3(0.0, -s * 26.0, 0.0))
				# Dorsal recessed engine ducts
				_add_box(g, Vector3(2.2, 0.8, 4.2), Vector3(s * 2.4, 0.6, 0.4), edge)
				_add_box(g, Vector3(1.8, 0.32, 0.35), Vector3(s * 2.4, 0.45, 3.2), glow_mat)
				thrusters.append(Vector3(s * 2.4, 0.45, 3.6))
			# Slit cockpit & ventral bomb-bay strip
			_add_box(g, Vector3(2.8, 0.42, 1.4), Vector3(0.0, 0.72, -3.5), glow_mat)
			_add_box(g, Vector3(1.6, 0.18, 5.2), Vector3(0.0, -0.74, 0.0), glow_mat)
		"air_emp_valkyrie":
			# Twin-rotor EMP gunship with ventral pulse coil (nose faces -Z)
			var hull := _make_hull_mat(Color(0.16, 0.22, 0.32), 0.74, 0.30)
			var dark := _make_hull_mat(Color(0.08, 0.12, 0.18), 0.82, 0.26)
			_add_box(g, Vector3(3.0, 2.2, 9.6), Vector3(0.0, 0.0, 0.0), hull)
			_add_box(g, Vector3(2.2, 1.2, 2.8), Vector3(0.0, 0.4, -4.8), glow_mat)
			# High tilt-wing & twin tail booms
			_add_box(g, Vector3(12.2, 0.55, 2.2), Vector3(0.0, 1.0, -0.4), hull)
			for s in [-1.0, 1.0]:
				_add_box(g, Vector3(0.75, 0.85, 6.2), Vector3(s * 2.2, 0.4, 5.8), dark)
				# Wingtip rotor nacelle
				_add_cyl(g, 1.05, 0.95, 2.4, Vector3(s * 6.4, 0.8, -0.4), dark)
				var rotor := Node3D.new()
				rotor.position = Vector3(s * 6.4, 2.15, -0.4)
				_add_box(rotor, Vector3(6.2, 0.12, 0.55), Vector3.ZERO, glow_mat)
				_add_box(rotor, Vector3(0.55, 0.12, 6.2), Vector3.ZERO, glow_mat)
				g.add_child(rotor)
				rotors.append(rotor)
				thrusters.append(Vector3(s * 6.4, -0.4, 0.4))
			_add_box(g, Vector3(5.2, 0.35, 1.2), Vector3(0.0, 1.2, 8.6), hull)
			# Ventral EMP coil ring
			var coil := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 1.4
			tm.outer_radius = 1.85
			tm.material = glow_mat
			coil.mesh = tm
			coil.position = Vector3(0.0, -1.45, -0.4)
			g.add_child(coil)
		_:
			# Atlas-7: 4-thruster industrial amber dropship (nose faces -Z)
			var amber := _make_hull_mat(Color(0.86, 0.56, 0.12), 0.58, 0.42)
			var slate := _make_hull_mat(Color(0.16, 0.19, 0.24), 0.78, 0.32)
			_add_box(g, Vector3(5.6, 3.2, 11.4), Vector3(0.0, 0.5, 0.0), amber)
			_add_box(g, Vector3(4.2, 1.8, 2.8), Vector3(0.0, 0.9, -6.5), slate)
			_add_box(g, Vector3(3.4, 0.85, 0.5), Vector3(0.0, 1.25, -7.85), glow_mat)
			# Side cargo sponsons + 4 angled thruster nacelles
			for sx in [-1.0, 1.0]:
				_add_box(g, Vector3(3.6, 0.7, 3.4), Vector3(sx * 4.4, 1.4, -2.5), slate)
				_add_box(g, Vector3(3.6, 0.7, 3.4), Vector3(sx * 4.4, 1.4, 2.8), slate)
				for sz in [-2.8, 2.8]:
					_add_cyl(g, 1.05, 1.25, 2.8, Vector3(sx * 6.8, 0.6, sz), slate)
					_add_cyl(g, 0.9, 0.9, 0.32, Vector3(sx * 6.8, -0.85, sz), glow_mat)
					thrusters.append(Vector3(sx * 6.8, -0.95, sz))
			# Rear ramp & ventral drop cradle
			_add_box(g, Vector3(4.6, 0.4, 3.2), Vector3(0.0, -0.9, 6.8), slate, Vector3(-18.0, 0.0, 0.0))
			_add_box(g, Vector3(3.4, 0.8, 3.4), Vector3(0.0, -1.35, 0.2), glow_mat)

	return {"node": g, "rotors": rotors, "thrusters": thrusters}


func _spawn_aircraft_run(spec: Dictionary, target_pos: Vector3, heading: Vector3) -> void:
	var visual := _build_aircraft_visual(spec)
	var node := visual["node"] as Node3D
	_effects_root.add_child(node)

	var alt := float(spec["altitude"])
	var start_pos := target_pos - heading * SPAWN_DISTANCE + Vector3(0.0, alt + 28.0, 0.0)
	var end_pos := target_pos + heading * SPAWN_DISTANCE + Vector3(0.0, alt + 36.0, 0.0)
	node.global_position = start_pos
	node.look_at(target_pos + Vector3(0.0, alt, 0.0), Vector3.UP)

	var entry: Dictionary = {
		"id": str(spec["id"]),
		"spec": spec,
		"node": node,
		"rotors": visual["rotors"],
		"audio": visual["audio"],
		"target_pos": target_pos,
		"heading": heading,
		"right": heading.cross(Vector3.UP).normalized(),
		"alt": alt,
		"speed": float(spec["speed"]),
		"start_pos": start_pos,
		"end_pos": end_pos,
		"prev_pos": start_pos,
		"phase": "approach", # approach | action | orbit | exit
		"progress": -SPAWN_DISTANCE,
		"orbit_time": 0.0,
		"orbit_angle": atan2(-heading.z, -heading.x),
		"action_timer": 0.0,
		"bombs_dropped": 0,
		"pod_dropped": false,
		"emp_pulses": 0,
	}
	_active_aircraft.append(entry)


func _tick_aircraft(delta: float) -> void:
	var cam := _get_camera()
	var i := _active_aircraft.size() - 1
	while i >= 0:
		var a := _active_aircraft[i]
		var node := a["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_active_aircraft.remove_at(i)
			i -= 1
			continue

		var spec: Dictionary = a["spec"]
		var sid := str(a["id"])
		var target_pos: Vector3 = a["target_pos"]
		var heading: Vector3 = a["heading"]
		var right: Vector3 = a["right"]
		var alt := float(a["alt"])
		var spd := float(a["speed"])
		var prev_pos := node.global_position

		# Spin gunship rotors
		for r in (a["rotors"] as Array):
			if r is Node3D and is_instance_valid(r):
				(r as Node3D).rotate_y(delta * 24.0)

		var next_pos := prev_pos
		var look_target := prev_pos + heading * 20.0
		var bank_rad := 0.0

		if sid == "air_emp_valkyrie" and str(a["phase"]) == "orbit":
			var ot := float(a["orbit_time"]) + delta
			a["orbit_time"] = ot
			var ang := float(a["orbit_angle"]) + delta * 1.15
			a["orbit_angle"] = ang
			var radius := 18.0
			next_pos = target_pos + Vector3(cos(ang) * radius, alt, sin(ang) * radius)
			var tangent := Vector3(-sin(ang), 0.0, cos(ang))
			look_target = next_pos + tangent * 12.0
			bank_rad = deg_to_rad(28.0)

			# Fire EMP pulse every 2.0s for 12s (6 pulses)
			var act_t := float(a["action_timer"]) - delta
			if act_t <= 0.0 and int(a["emp_pulses"]) < 6:
				act_t = 2.0
				a["emp_pulses"] = int(a["emp_pulses"]) + 1
				_fire_emp_pulse(next_pos, target_pos)
			a["action_timer"] = act_t

			if ot >= 12.0:
				a["phase"] = "exit"
				a["progress"] = 0.0
		else:
			var prog := float(a["progress"]) + spd * delta
			a["progress"] = prog

			var y_off := 0.0
			if prog < -55.0:
				var k := clampf((-55.0 - prog) / (SPAWN_DISTANCE - 55.0), 0.0, 1.0)
				y_off = k * k * 28.0
				bank_rad = sin(k * PI) * deg_to_rad(14.0)
			elif prog > 55.0:
				var k := clampf((prog - 55.0) / (SPAWN_DISTANCE - 55.0), 0.0, 1.0)
				y_off = k * k * 36.0
				bank_rad = -sin(k * PI) * deg_to_rad(16.0)

			next_pos = target_pos + heading * prog + Vector3(0.0, alt + y_off, 0.0)
			var lateral_lead := right * sin(prog * 0.02) * (1.8 if sid == "air_warthog_strafer" else 0.0)
			next_pos += lateral_lead
			look_target = target_pos + heading * (prog + 22.0) + Vector3(0.0, alt + y_off * 1.08, 0.0)

			# Distinct strike action triggers along corridor
			match sid:
				"air_warthog_strafer":
					# Low strafing plasma-gatling sweep across 60m corridor
					if prog >= -34.0 and prog <= 30.0:
						var act_t := float(a["action_timer"]) - delta
						if act_t <= 0.0:
							act_t = 0.048
							_fire_ironjaw_burst(next_pos, target_pos, heading, right, prog)
						a["action_timer"] = act_t
				"air_stealth_bomber":
					# 8 concussion bombs spaced every 9m centered on target (-31.5 .. +31.5)
					var dropped := int(a["bombs_dropped"])
					if dropped < 8:
						var drop_prog := -31.5 + float(dropped) * 9.0
						if prog >= drop_prog:
							a["bombs_dropped"] = dropped + 1
							_spawn_concussion_bomb(next_pos - Vector3(0.0, 1.6, 0.0), heading * (spd * 0.28), dropped)
				"air_emp_valkyrie":
					if str(a["phase"]) == "approach" and prog >= -18.0:
						a["phase"] = "orbit"
						a["orbit_time"] = 0.0
						a["action_timer"] = 0.15
				"air_cargo_lifter":
					if not bool(a["pod_dropped"]) and prog >= -4.0:
						a["pod_dropped"] = true
						_spawn_supply_pod(next_pos - Vector3(0.0, 2.2, 0.0), target_pos)

			if prog >= SPAWN_DISTANCE:
				node.queue_free()
				_active_aircraft.remove_at(i)
				strike_completed.emit(sid)
				i -= 1
				continue

		node.global_position = next_pos
		if next_pos.distance_squared_to(look_target) > 0.1:
			node.look_at(look_target, Vector3.UP)
			node.rotate_object_local(Vector3.FORWARD, bank_rad)

		# Doppler-style pitch shift based on radial speed relative to player camera
		var audio := a["audio"] as AudioStreamPlayer3D
		if audio != null and is_instance_valid(audio) and cam != null and delta > 0.0001:
			var vel := (next_pos - prev_pos) / delta
			var to_cam := (cam.global_position - next_pos)
			var dist := maxf(to_cam.length(), 1.0)
			var approach_speed := vel.dot(to_cam / dist)
			var pitch := clampf(1.0 + (approach_speed / 260.0), 0.72, 1.38)
			audio.pitch_scale = lerpf(audio.pitch_scale, pitch, clampf(delta * 6.0, 0.0, 1.0))

		i -= 1


# ---------------------------------------------------------------------------
# Phase 3: Distinct Combat Effects
# ---------------------------------------------------------------------------

func _fire_ironjaw_burst(craft_pos: Vector3, target_pos: Vector3, heading: Vector3, right: Vector3, prog: float) -> void:
	# Sweep hits across the 60m x 14m corridor ahead of the aircraft.
	var hit_z := clampf(prog + 22.0, -30.0, 30.0)
	var hit_x := _rng.randf_range(-6.6, 6.6)
	var impact_pos := target_pos + heading * hit_z + right * hit_x
	impact_pos.y = _sample_ground_y(impact_pos, target_pos.y)

	var muzzle := craft_pos + Vector3(0.0, -0.7, 0.0)
	CombatJuice.spawn_bullet_tracer(_effects_root, muzzle, impact_pos, "SHOCK", 0.12)
	CombatJuice.spawn_impact_burst(_effects_root, impact_pos, "SHOCK")
	if CombatJuice.is_high_quality() and _rng.randf() < 0.45:
		CombatJuice.spawn_muzzle_flash(_effects_root, impact_pos + Vector3(0.0, 0.5, 0.0), Color(0.18, 0.92, 1.0), 0.09)

	_apply_aoe_damage(impact_pos, 5.2, 46.0, DamageTypes.Element.CORROSIVE, 0.0, true)
	_add_shake_near(impact_pos, 55.0, 0.24)
	if _rng.randf() < 0.35:
		_play_sfx("plasma", DamageTypes.Element.SHOCK)


func _spawn_concussion_bomb(spawn_pos: Vector3, init_vel: Vector3, idx: int) -> void:
	var bomb := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.42
	cm.height = 1.65
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.18, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.48, 0.12)
	mat.emission_energy_multiplier = 3.2
	cm.material = mat
	bomb.mesh = cm
	_effects_root.add_child(bomb)
	bomb.global_position = spawn_pos

	var target_ground_y := _sample_ground_y(spawn_pos, spawn_pos.y - 55.0)
	_active_bombs.append({
		"node": bomb,
		"vel": init_vel + Vector3(0.0, -6.0, 0.0),
		"ground_y": target_ground_y,
		"element": DamageTypes.Element.INCENDIARY if (idx % 2 == 0) else DamageTypes.Element.RADIATION,
	})


func _tick_bombs(delta: float) -> void:
	var i := _active_bombs.size() - 1
	while i >= 0:
		var b := _active_bombs[i]
		var node := b["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_active_bombs.remove_at(i)
			i -= 1
			continue
		var vel: Vector3 = b["vel"]
		vel.y -= 28.0 * delta
		b["vel"] = vel
		var next_pos := node.global_position + vel * delta
		node.global_position = next_pos
		if vel.length_squared() > 0.1:
			node.look_at(next_pos + vel, Vector3.UP)
			node.rotate_object_local(Vector3.RIGHT, PI * 0.5)

		var gy := float(b["ground_y"])
		if next_pos.y <= gy + 0.3:
			var blast_pos := Vector3(next_pos.x, gy + 0.2, next_pos.z)
			_detonate_concussion_bomb(blast_pos, int(b["element"]))
			node.queue_free()
			_active_bombs.remove_at(i)
		i -= 1


func _detonate_concussion_bomb(pos: Vector3, elem: int) -> void:
	var is_high := CombatJuice.is_high_quality()
	var col := Color(1.0, 0.45, 0.10) if elem == DamageTypes.Element.INCENDIARY else Color(1.0, 0.72, 0.18)

	# Fiery expanding shock ring
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 2.4
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = col
	rmat.emission_enabled = true
	rmat.emission = col
	rmat.emission_energy_multiplier = 4.6
	torus.material = rmat
	ring.mesh = torus
	_effects_root.add_child(ring)
	ring.global_position = pos + Vector3(0.0, 0.35, 0.0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(6.5, 1.5, 6.5), 0.48)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.48)
	tw.chain().tween_callback(ring.queue_free)

	# Fireball debris scaled for Laptop Low
	var fire := GPUParticles3D.new()
	fire.one_shot = true
	fire.explosiveness = 0.96
	fire.lifetime = 0.75
	fire.amount = 44 if is_high else 14
	fire.emitting = true
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3.UP
	pmat.spread = 110.0
	pmat.initial_velocity_min = 6.0
	pmat.initial_velocity_max = 18.0
	pmat.gravity = Vector3(0.0, -9.0, 0.0)
	pmat.scale_min = 0.7
	pmat.scale_max = 2.4
	pmat.color = col
	fire.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = col
	q.material = qm
	fire.draw_pass_1 = q
	_effects_root.add_child(fire)
	fire.global_position = pos
	var ftw := fire.create_tween()
	ftw.tween_interval(1.1)
	ftw.tween_callback(fire.queue_free)

	if is_high:
		CombatJuice.spawn_muzzle_flash(_effects_root, pos + Vector3(0.0, 2.0, 0.0), col, 0.22)

	_apply_aoe_damage(pos, 11.5, 165.0, elem, 0.0, false)
	_add_shake_near(pos, 85.0, 0.52)
	_play_sfx("explosion", elem)


func _fire_emp_pulse(craft_pos: Vector3, ground_center: Vector3) -> void:
	var emp_col := Color(0.20, 0.74, 1.0)
	var pulse_ground := Vector3(ground_center.x, _sample_ground_y(ground_center, ground_center.y), ground_center.z)

	# Jagged downward arc-lightning segments from gunship coil to ground
	var pts := 6
	var prev := craft_pos + Vector3(0.0, -1.6, 0.0)
	for s in range(1, pts + 1):
		var t := float(s) / float(pts)
		var next := prev.lerp(pulse_ground, t)
		if s < pts:
			next += Vector3(_rng.randf_range(-2.4, 2.4), 0.0, _rng.randf_range(-2.4, 2.4))
		else:
			next = pulse_ground
		CombatJuice.spawn_bullet_tracer(_effects_root, prev, next, "SHOCK", 0.34)
		prev = next

	# Expanding ground EMP ring (35m radius)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.8
	torus.outer_radius = 2.15
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = emp_col
	rmat.emission_enabled = true
	rmat.emission = emp_col
	rmat.emission_energy_multiplier = 4.4
	torus.material = rmat
	ring.mesh = torus
	_effects_root.add_child(ring)
	ring.global_position = pulse_ground + Vector3(0.0, 0.4, 0.0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(17.5, 2.0, 17.5), 0.55)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)

	if CombatJuice.is_high_quality():
		CombatJuice.spawn_muzzle_flash(_effects_root, pulse_ground + Vector3(0.0, 3.0, 0.0), emp_col, 0.25)

	# Strip enemy shields & stun mechs/drones within 35m
	_apply_emp_effects(pulse_ground, 35.0)

	# Restore +20% player shield per pulse within 35m
	var p := _get_player()
	if p != null and p.global_position.distance_to(pulse_ground) <= 35.0:
		var hc: Node = p.get("health_component") as Node
		if hc != null:
			var max_sh := float(hc.get("max_shield"))
			var cur_sh := float(hc.get("current_shield"))
			if max_sh > 0.0:
				hc.set("current_shield", minf(max_sh, cur_sh + max_sh * 0.20))
				if p.has_method("_on_vitals_changed"):
					p.call("_on_vitals_changed", 0.0, 0.0)

	_add_shake_near(pulse_ground, 50.0, 0.22)
	_play_sfx("ability", 0)


func _spawn_supply_pod(spawn_pos: Vector3, target_pos: Vector3) -> void:
	var pod := Node3D.new()
	pod.name = "AtlasSupplyPod"
	_effects_root.add_child(pod)
	pod.global_position = Vector3(target_pos.x, spawn_pos.y, target_pos.z)

	var amber := _make_hull_mat(Color(0.92, 0.64, 0.14), 0.65, 0.38)
	var slate := _make_hull_mat(Color(0.14, 0.18, 0.24), 0.80, 0.30)
	var glow := _make_hull_mat(Color(0.24, 0.96, 0.72), 0.1, 0.2, Color(0.24, 0.96, 0.72), 3.4)

	_add_box(pod, Vector3(2.4, 2.2, 2.4), Vector3(0.0, 1.1, 0.0), amber)
	_add_box(pod, Vector3(2.6, 0.35, 2.6), Vector3(0.0, 2.25, 0.0), slate)
	_add_box(pod, Vector3(1.8, 0.45, 0.18), Vector3(0.0, 1.1, 1.22), glow)
	_add_box(pod, Vector3(1.8, 0.45, 0.18), Vector3(0.0, 1.1, -1.22), glow)

	# Deployed parachute canopy
	var chute := Node3D.new()
	chute.name = "Chute"
	chute.position = Vector3(0.0, 5.2, 0.0)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.8
	sm.height = 1.8
	sm.material = _make_hull_mat(Color(0.95, 0.72, 0.18), 0.1, 0.7)
	dome.mesh = sm
	chute.add_child(dome)
	pod.add_child(chute)

	# Retro-thruster braking jet
	var retro := GPUParticles3D.new()
	retro.amount = 24 if CombatJuice.is_high_quality() else 8
	retro.lifetime = 0.45
	retro.emitting = true
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, -1.0, 0.0)
	pmat.spread = 22.0
	pmat.initial_velocity_min = 6.0
	pmat.initial_velocity_max = 12.0
	pmat.color = Color(0.24, 0.96, 1.0, 0.85)
	retro.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = Color(0.24, 0.96, 1.0, 0.8)
	q.material = qm
	retro.draw_pass_1 = q
	retro.position = Vector3(0.0, 0.1, 0.0)
	pod.add_child(retro)

	var gy := _sample_ground_y(target_pos, target_pos.y)
	_active_pods.append({
		"node": pod,
		"chute": chute,
		"retro": retro,
		"ground_y": gy,
		"landed": false,
		"lifetime": 30.0,
		"speed": 9.5,
	})


func _tick_pods(delta: float) -> void:
	var i := _active_pods.size() - 1
	while i >= 0:
		var pd := _active_pods[i]
		var node := pd["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_active_pods.remove_at(i)
			i -= 1
			continue

		if not bool(pd["landed"]):
			var spd := float(pd["speed"])
			var next_y := node.global_position.y - spd * delta
			var gy := float(pd["ground_y"])
			if next_y <= gy:
				node.global_position.y = gy
				pd["landed"] = true
				var chute := pd["chute"] as Node3D
				if chute != null and is_instance_valid(chute):
					chute.queue_free()
				var retro := pd["retro"] as GPUParticles3D
				if retro != null and is_instance_valid(retro):
					retro.emitting = false
				_on_supply_pod_landed(node.global_position)
			else:
				node.global_position.y = next_y
		else:
			var life := float(pd["lifetime"]) - delta
			pd["lifetime"] = life
			if life <= 0.0:
				node.queue_free()
				_active_pods.remove_at(i)
		i -= 1


func _on_supply_pod_landed(pos: Vector3) -> void:
	CombatJuice.spawn_shield_shatter_ring(_effects_root, pos + Vector3(0.0, 0.25, 0.0), Color(0.24, 1.0, 0.72))
	CombatJuice.spawn_impact_burst(_effects_root, pos + Vector3(0.0, 0.4, 0.0), "KINETIC")
	_add_shake_near(pos, 50.0, 0.36)
	_play_sfx("explosion", 0)

	# Full refill for player HP, shields & ammo across all weapons
	var p := _get_player()
	if p != null:
		var hc: Node = p.get("health_component") as Node
		if hc != null:
			hc.set("current_health", float(hc.get("max_health")))
			hc.set("current_shield", float(hc.get("max_shield")))
			if p.has_method("_on_vitals_changed"):
				p.call("_on_vitals_changed", 0.0, 0.0)
		var loadout: Variant = p.get("_loadout")
		var ammo_arr: Variant = p.get("_ammo_in_mag")
		if loadout is Array and ammo_arr is Array:
			var l_arr := loadout as Array
			var a_arr := ammo_arr as Array
			for idx in range(mini(l_arr.size(), a_arr.size())):
				var w := l_arr[idx] as ProceduralWeaponData
				if w != null:
					a_arr[idx] = w.magazine_size + 12
			if p.has_method("_emit_loadout"):
				p.call("_emit_loadout")
		elif p.has_method("add_ammo_to_active_weapon"):
			p.call("add_ammo_to_active_weapon", 99)

	# Deploy 2 temporary automated defense turrets (30s lifetime)
	for side in [-1.0, 1.0]:
		var t_pos := pos + Vector3(side * 3.4, 0.0, 1.2)
		t_pos.y = _sample_ground_y(t_pos, pos.y)
		_spawn_defense_turret(t_pos, 30.0)

	# Pop a Rare/Epic weapon loot drop
	_spawn_rare_or_epic_loot(pos + Vector3(0.0, 0.2, 2.8))
	_toast("ATLAS-7 SUPPLY POD: HP, Shields & Ammo Refilled + 2 Defense Turrets (30s)", 4.0)


func _spawn_defense_turret(pos: Vector3, lifetime: float) -> void:
	var turret := Node3D.new()
	turret.name = "AtlasDefenseTurret"
	_effects_root.add_child(turret)
	turret.global_position = pos

	var slate := _make_hull_mat(Color(0.14, 0.18, 0.24), 0.80, 0.30)
	var amber := _make_hull_mat(Color(0.95, 0.68, 0.18), 0.62, 0.38)
	var glow := _make_hull_mat(Color(0.18, 0.94, 1.0), 0.1, 0.2, Color(0.18, 0.94, 1.0), 3.8)

	_add_cyl(turret, 0.45, 0.72, 0.75, Vector3(0.0, 0.38, 0.0), slate)
	var head := Node3D.new()
	head.name = "TurretHead"
	head.position = Vector3(0.0, 1.05, 0.0)
	_add_box(head, Vector3(0.65, 0.48, 0.82), Vector3.ZERO, amber)
	_add_cyl(head, 0.09, 0.11, 1.05, Vector3(-0.16, 0.0, -0.68), slate, Vector3(90.0, 0.0, 0.0))
	_add_cyl(head, 0.09, 0.11, 1.05, Vector3(0.16, 0.0, -0.68), slate, Vector3(90.0, 0.0, 0.0))
	_add_box(head, Vector3(0.32, 0.12, 0.12), Vector3(0.0, 0.18, -0.44), glow)
	turret.add_child(head)

	_active_turrets.append({
		"node": turret,
		"head": head,
		"lifetime": lifetime,
		"fire_cd": 0.4,
	})


func _tick_turrets(delta: float) -> void:
	var i := _active_turrets.size() - 1
	while i >= 0:
		var t := _active_turrets[i]
		var node := t["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_active_turrets.remove_at(i)
			i -= 1
			continue

		var life := float(t["lifetime"]) - delta
		t["lifetime"] = life
		if life <= 0.0:
			CombatJuice.spawn_impact_burst(_effects_root, node.global_position + Vector3(0.0, 0.8, 0.0), "SHOCK")
			node.queue_free()
			_active_turrets.remove_at(i)
			i -= 1
			continue

		var head := t["head"] as Node3D
		var target := _find_nearest_enemy(node.global_position, 42.0)
		var fire_cd := float(t["fire_cd"]) - delta
		if target != null:
			var aim_pos := target.global_position + Vector3(0.0, 1.0, 0.0)
			if head != null:
				head.look_at(aim_pos, Vector3.UP)
			if fire_cd <= 0.0:
				fire_cd = 0.28
				var muzzle := head.global_position if head != null else (node.global_position + Vector3(0.0, 1.1, 0.0))
				CombatJuice.spawn_bullet_tracer(_effects_root, muzzle, aim_pos, "SHOCK", 0.09)
				_damage_enemy(target, 18.0, DamageTypes.Element.SHOCK, aim_pos, false)
				_play_sfx("plasma", DamageTypes.Element.SHOCK)
		t["fire_cd"] = fire_cd
		i -= 1


func _spawn_rare_or_epic_loot(pos: Vector3) -> void:
	var host: Node = get_tree().current_scene if (is_inside_tree() and get_tree() != null) else self
	var pickup := LootPickupScene.instantiate() as Node3D
	if pickup == null:
		return
	var target_rarity := int(ProceduralWeaponData.Rarity.EPIC) if _rng.randf() < 0.4 else int(ProceduralWeaponData.Rarity.RARE)
	var weapon: ProceduralWeaponData = null
	for _try in range(25):
		var cand := ProceduralWeaponGenerator.generate(_rng)
		if cand != null and int(cand.rarity) == target_rarity:
			weapon = cand
			break
	if weapon == null:
		weapon = ProceduralWeaponGenerator.generate(_rng)
		if weapon != null:
			weapon.rarity = target_rarity
	pickup.set("weapon", weapon)
	host.add_child(pickup)
	pickup.global_position = pos
	_play_sfx("loot", target_rarity)


# ---------------------------------------------------------------------------
# Damage / EMP Helpers
# ---------------------------------------------------------------------------

func _collect_enemies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_inside_tree() or get_tree() == null:
		return out
	for grp in ["enemies", "evil_ai_harvesters", "bosses"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n is Node3D and is_instance_valid(n) and not out.has(n as Node3D):
				out.append(n as Node3D)
	return out


func _find_nearest_enemy(origin: Vector3, max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	for e in _collect_enemies():
		if str(e.get("faction")) == "ALLY":
			continue
		if bool(e.get("_dead")):
			continue
		var d := origin.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _apply_aoe_damage(center: Vector3, radius: float, damage: float, element: int, stun_sec: float = 0.0, armor_shred: bool = false) -> void:
	for e in _collect_enemies():
		if str(e.get("faction")) == "ALLY" or bool(e.get("_dead")):
			continue
		var dist := center.distance_to(e.global_position)
		if dist > radius:
			continue
		var falloff := lerpf(1.0, 0.45, clampf(dist / maxf(radius, 0.1), 0.0, 1.0))
		var final_dmg := damage * falloff
		if armor_shred:
			var hc: Node = e.get("health") as Node
			if hc != null and float(hc.get("current_armor")) > 0.0:
				hc.set("current_armor", maxf(0.0, float(hc.get("current_armor")) - final_dmg * 0.85))
		_damage_enemy(e, final_dmg, element, e.global_position + Vector3(0.0, 1.0, 0.0), dist <= radius * 0.45)
		if stun_sec > 0.0 and "_stun_timer" in e:
			e.set("_stun_timer", maxf(float(e.get("_stun_timer")), stun_sec))


func _apply_emp_effects(center: Vector3, radius: float) -> void:
	for e in _collect_enemies():
		if str(e.get("faction")) == "ALLY" or bool(e.get("_dead")):
			continue
		if center.distance_to(e.global_position) > radius:
			continue
		var hc: Node = e.get("health") as Node
		if hc != null:
			var cur_sh := float(hc.get("current_shield"))
			if cur_sh > 0.0:
				hc.set("current_shield", 0.0)
				if hc.has_signal("shield_changed"):
					hc.emit_signal("shield_changed", 0.0, float(hc.get("max_shield")))
				if hc.has_method("_emit_vitals"):
					hc.call("_emit_vitals")
		_damage_enemy(e, 34.0, DamageTypes.Element.SHOCK, e.global_position + Vector3(0.0, 1.1, 0.0), false)
		if "_stun_timer" in e:
			e.set("_stun_timer", maxf(float(e.get("_stun_timer")), 2.6))
		CombatJuice.spawn_shield_shatter_ring(_effects_root, e.global_position + Vector3(0.0, 1.0, 0.0), Color(0.20, 0.88, 1.0))


func _damage_enemy(enemy: Node3D, amount: float, element: int, hit_pos: Vector3, is_crit: bool) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.has_method("receive_hit"):
		enemy.call("receive_hit", amount, element, is_crit, hit_pos)
	elif enemy.has_method("take_damage"):
		enemy.call("take_damage", amount, element, is_crit)


# ---------------------------------------------------------------------------
# Audio, Camera Shake, Comms & Utility Helpers
# ---------------------------------------------------------------------------

func _get_engine_wav(engine_type: String, base_hz: float) -> AudioStreamWAV:
	if _audio_cache.has(engine_type):
		return _audio_cache[engine_type] as AudioStreamWAV
	var sample_rate := 16000
	var length_samples := sample_rate # 1.0s seamless loop
	var data := PackedByteArray()
	data.resize(length_samples * 2)
	var noise_state := 0.13
	for i in range(length_samples):
		var t := float(i) / float(sample_rate)
		var lfo := 1.0 + 0.08 * sin(TAU * 2.0 * t)
		var wave := 0.0
		match engine_type:
			"rotor":
				var chop := 0.45 + 0.55 * maxf(0.0, sin(TAU * 14.0 * t))
				wave = (sin(TAU * base_hz * t) * 0.4 + sin(TAU * base_hz * 2.0 * t) * 0.25) * chop
			"bomber":
				wave = sin(TAU * base_hz * t) * 0.55 + sin(TAU * (base_hz * 1.5) * t) * 0.22
			"heavy":
				wave = sin(TAU * base_hz * t) * 0.5 + sin(TAU * (base_hz * 2.0) * t) * 0.28 + sin(TAU * 18.0 * t) * 0.12
			_:
				wave = sin(TAU * base_hz * lfo * t) * 0.35 + sin(TAU * (base_hz * 2.02) * t) * 0.22
		# Light turbine noise hiss
		noise_state = fmod(noise_state * 1.71 + 0.37 + float(i) * 0.00013, 2.0) - 1.0
		wave += noise_state * (0.28 if engine_type == "jet" else 0.18)
		var sample := int(clampf(wave * 0.48, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = length_samples
	wav.data = data
	_audio_cache[engine_type] = wav
	return wav


func _play_sfx(kind: String, arg: int = 0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree() or get_tree() == null:
		return
	var sfx := get_tree().get_first_node_in_group("procedural_sfx")
	if sfx == null or not is_instance_valid(sfx):
		return
	match kind:
		"plasma":
			if sfx.has_method("play_plasma_shot"):
				sfx.call("play_plasma_shot", arg)
		"explosion":
			if sfx.has_method("play_explosion"):
				sfx.call("play_explosion", false)
		"ability":
			if sfx.has_method("play_ability_cast"):
				sfx.call("play_ability_cast", "emp")
		"loot":
			if sfx.has_method("play_loot_beam_chime"):
				sfx.call("play_loot_beam_chime", arg)


func _broadcast_comms(spec: Dictionary) -> void:
	var callsign := str(spec["callsign"])
	var line := str(spec["comms"])
	var comms := _comms_banner
	if (comms == null or not is_instance_valid(comms)) and is_inside_tree() and get_tree() != null:
		comms = get_tree().get_first_node_in_group("comms_banner") as CanvasLayer
	if comms != null and comms.has_method("queue_transmission"):
		comms.call("queue_transmission", "AIR SUPPORT // %s" % callsign, line, "", "default", 4.4)
	var sig_bus: Node = get_tree().root.get_node_or_null("/root/SignalBus") if (is_inside_tree() and get_tree() != null) else null
	if sig_bus != null and sig_bus.has_signal("ai_log_message"):
		sig_bus.emit_signal("ai_log_message", "[COMMS %s] %s" % [callsign, line])


func _toast(msg: String, duration: float = 2.6) -> void:
	var h := _hud
	if (h == null or not is_instance_valid(h)) and is_inside_tree() and get_tree() != null:
		h = get_tree().get_first_node_in_group("combat_hud") as CanvasLayer
	if h != null and h.has_method("show_toast"):
		h.call("show_toast", msg, duration)


func _add_shake_near(pos: Vector3, max_dist: float, strength: float) -> void:
	var cam := _get_camera()
	if cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	if d >= max_dist:
		return
	var falloff := 1.0 - (d / max_dist)
	_shake_intensity = maxf(_shake_intensity, strength * falloff)


func _update_camera_shake(delta: float) -> void:
	var cam := _get_camera()
	if cam == null:
		return
	if _shake_intensity > 0.002:
		cam.h_offset = _shake_rng.randf_range(-1.0, 1.0) * _shake_intensity * 0.45
		cam.v_offset = _shake_rng.randf_range(-1.0, 1.0) * _shake_intensity * 0.45
		_shake_intensity = maxf(0.0, _shake_intensity - delta * 1.4)
	elif cam.h_offset != 0.0 or cam.v_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _reset_camera_shake() -> void:
	_shake_intensity = 0.0
	var cam := _get_camera()
	if cam != null:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _sample_ground_y(pos: Vector3, fallback_y: float) -> float:
	var w := get_world_3d()
	if w == null:
		return fallback_y
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 60.0, 0.0), pos - Vector3(0.0, 80.0, 0.0))
	q.collide_with_areas = false
	var hit := w.direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return fallback_y


func _get_player() -> CharacterBody3D:
	if _player != null and is_instance_valid(_player):
		return _player
	if is_inside_tree() and get_tree() != null:
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	return _player


func _get_camera() -> Camera3D:
	var p := _get_player()
	if p != null:
		var c: Variant = p.get("camera")
		if c is Camera3D and is_instance_valid(c):
			return c as Camera3D
	if get_viewport() != null:
		return get_viewport().get_camera_3d()
	return null


func _is_external_overlay_open() -> bool:
	var scene := get_tree().current_scene if (is_inside_tree() and get_tree() != null) else null
	if scene == null:
		return false
	for prop in ["pause_menu", "vehicle_selector_ui", "workbench_ui", "skill_tree_ui", "mod_manager_ui"]:
		var n: Variant = scene.get(prop)
		if n is CanvasLayer and is_instance_valid(n) and (n as CanvasLayer).visible:
			return true
	if scene.has_method("_is_world_map_open") and bool(scene.call("_is_world_map_open")):
		return true
	if scene.has_method("_is_cutscene_playing") and bool(scene.call("_is_cutscene_playing")):
		return true
	var hub_node: Variant = scene.get("_active_hub_node")
	if hub_node is Node and is_instance_valid(hub_node) and (hub_node as Node).has_method("is_popup_open") and bool((hub_node as Node).call("is_popup_open")):
		return true
	var gauntlet_node: Variant = scene.get("_active_gauntlet_node")
	if gauntlet_node is Node and is_instance_valid(gauntlet_node) and (gauntlet_node as Node).has_method("is_overlay_open") and bool((gauntlet_node as Node).call("is_overlay_open")):
		return true
	return false


func _format_mmss(seconds: float) -> String:
	var total := maxi(0, int(ceilf(seconds)))
	var mins := total / 60
	var secs := total % 60
	return "%02d:%02d" % [mins, secs]
