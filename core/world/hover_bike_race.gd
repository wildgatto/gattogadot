class_name HoverBikeRace
extends Node3D

## Glowing Hover Bike Time-Trial starter beacon. Interacting ([E]) spawns
## 9 neon checkpoint gates looping across the state's terrain with a live
## lap timer, directional next-gate arrow, and Gold/Silver/Bronze payouts
## (scrap_parts + mission_credits persisted in SaveManager).

signal race_started(hub_id: String)
signal race_finished(hub_id: String, elapsed_sec: float, medal: String)

const GATE_COUNT: int = 9
const GOLD_TIME: float = 32.0
const SILVER_TIME: float = 48.0
const BRONZE_TIME: float = 65.0
const TIME_LIMIT: float = 95.0

@export var hub_id: String = "nyc_spire"
@export var gate_radius: float = 5.5
@export var loop_radius: float = 46.0

var _active: bool = false
var _elapsed: float = 0.0
var _current_gate_idx: int = 0
var _gates: Array[Node3D] = []
var _gate_positions: Array[Vector3] = []
var _arrow_node: Node3D = null
var _hud_layer: CanvasLayer = null
var _timer_label: Label = null
var _beacon_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("hover_bike_races")
	add_to_group("interactables")
	_build_starter_beacon()
	_build_race_hud()


func get_interaction_prompt() -> String:
	if _active:
		return "[E] Abort Hover Bike Time Trial"
	return "[E] Start Hover Bike Time Trial"


func interact(_actor: Node = null) -> bool:
	if _active:
		_cancel_race()
	else:
		start_race()
	return true


func _build_starter_beacon() -> void:
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 1.15
	cyl.height = 0.55
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.17, 0.22)
	bmat.metallic = 0.72
	bmat.roughness = 0.38
	cyl.material = bmat
	base.mesh = cyl
	base.position = Vector3(0.0, 0.28, 0.0)
	add_child(base)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.32
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.albedo_color = Color(0.18, 0.94, 1.0)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(0.18, 0.94, 1.0)
	_beacon_mat.emission_energy_multiplier = 3.2
	tm.material = _beacon_mat
	ring.mesh = tm
	ring.position = Vector3(0.0, 2.2, 0.0)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(ring)

	var lbl := Label3D.new()
	lbl.text = "TIME TRIAL\n[E] START"
	lbl.position = Vector3(0.0, 4.1, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 32
	lbl.pixel_size = 0.0085
	lbl.modulate = Color(0.24, 0.95, 1.0)
	lbl.outline_size = 6
	add_child(lbl)

	var area := Area3D.new()
	area.name = "InteractArea"
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 4.2
	cs.shape = shape
	area.add_child(cs)
	add_child(area)


func _build_race_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 14
	_hud_layer.visible = false
	_timer_label = Label.new()
	_timer_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timer_label.offset_left = -160.0
	_timer_label.offset_right = 160.0
	_timer_label.offset_top = 64.0
	_timer_label.offset_bottom = 112.0
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 22)
	_timer_label.modulate = Color(0.24, 0.96, 1.0)
	_hud_layer.add_child(_timer_label)
	add_child(_hud_layer)


func start_race() -> void:
	if not is_inside_tree():
		return
	_clear_gates()
	_active = true
	_elapsed = 0.0
	_current_gate_idx = 0
	var center := global_position

	for i in range(GATE_COUNT):
		var angle := (TAU * float(i)) / float(GATE_COUNT)
		var r := loop_radius * (0.85 + 0.28 * sin(angle * 2.0))
		var gx := center.x + cos(angle) * r
		var gz := center.z + sin(angle) * r - loop_radius * 0.5
		var gy := StateMapBuilder.sample_terrain_height(gx, gz, hub_id) + 2.8
		var gpos := Vector3(gx, gy, gz)
		_gate_positions.append(gpos)
		var gate := _create_gate_node(i, gpos, angle)
		get_tree().current_scene.add_child(gate)
		gate.global_position = gpos
		_gates.append(gate)

	_build_arrow_node()
	_highlight_current_gate()
	if _hud_layer != null:
		_hud_layer.visible = true
	race_started.emit(hub_id)
	_notify_hud("TIME TRIAL STARTED! Hit all %d gates!" % GATE_COUNT)


func _create_gate_node(idx: int, pos: Vector3, angle: float) -> Node3D:
	var g := Node3D.new()
	g.name = "RaceGate_%d" % idx
	g.rotation.y = -angle
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = gate_radius - 0.55
	torus.outer_radius = gate_radius
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.90, 1.0, 0.65)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.90, 1.0)
	mat.emission_energy_multiplier = 3.2
	torus.material = mat
	mi.mesh = torus
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mi.name = "GateRing"
	g.add_child(mi)
	g.set_meta("gate_pos", pos)
	return g


func _build_arrow_node() -> void:
	if _arrow_node != null and is_instance_valid(_arrow_node):
		_arrow_node.queue_free()
	_arrow_node = Node3D.new()
	_arrow_node.name = "NextGateArrow"
	var cone := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.38
	cyl.height = 1.25
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.88, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.88, 0.18)
	mat.emission_energy_multiplier = 3.8
	cyl.material = mat
	cone.mesh = cyl
	cone.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_arrow_node.add_child(cone)
	if get_tree().current_scene != null:
		get_tree().current_scene.add_child(_arrow_node)


func _highlight_current_gate() -> void:
	for i in range(_gates.size()):
		var g := _gates[i]
		if not is_instance_valid(g):
			continue
		var ring := g.get_node_or_null("GateRing") as MeshInstance3D
		if ring == null or not (ring.mesh is TorusMesh):
			continue
		var mat := (ring.mesh as TorusMesh).material as StandardMaterial3D
		if mat == null:
			continue
		if i < _current_gate_idx:
			g.visible = false
		elif i == _current_gate_idx:
			g.visible = true
			mat.albedo_color = Color(1.0, 0.88, 0.18, 0.95)
			mat.emission = Color(1.0, 0.88, 0.18)
			mat.emission_energy_multiplier = 4.6
		else:
			g.visible = true
			mat.albedo_color = Color(0.18, 0.86, 1.0, 0.32)
			mat.emission = Color(0.18, 0.86, 1.0)
			mat.emission_energy_multiplier = 1.6


func _process(delta: float) -> void:
	if not _active or not is_inside_tree():
		return
	_elapsed += delta
	if _elapsed >= TIME_LIMIT:
		_cancel_race("TIME UP! Trial failed.")
		return

	var remaining := maxf(0.0, TIME_LIMIT - _elapsed)
	if _timer_label != null:
		_timer_label.text = "GATE %d/%d  |  %.2fs  (LEFT: %.1fs)" % [
			_current_gate_idx + 1,
			GATE_COUNT,
			_elapsed,
			remaining,
		]

	var racer := _get_racer_node()
	if racer == null or not racer.is_inside_tree():
		return
	if _current_gate_idx >= _gate_positions.size():
		return
	var target := _gate_positions[_current_gate_idx]

	if _arrow_node != null and is_instance_valid(_arrow_node) and _arrow_node.is_inside_tree():
		_arrow_node.global_position = racer.global_position + Vector3(0.0, 3.2, 0.0)
		var dir := target - _arrow_node.global_position
		if dir.length_squared() > 0.2:
			_arrow_node.look_at(target, Vector3.UP)

	if racer.global_position.distance_to(target) <= gate_radius + 2.4:
		_current_gate_idx += 1
		if _current_gate_idx >= GATE_COUNT:
			_complete_race()
		else:
			_highlight_current_gate()
			_notify_hud("GATE %d/%d CLEARED!" % [_current_gate_idx, GATE_COUNT])


func _get_racer_node() -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and is_instance_valid(player):
		return player
	return null


func _complete_race() -> void:
	_active = false
	var medal := "NONE"
	var scrap_reward := 5
	var credit_reward := 50
	if _elapsed <= GOLD_TIME:
		medal = "GOLD"
		scrap_reward = 45
		credit_reward = 300
	elif _elapsed <= SILVER_TIME:
		medal = "SILVER"
		scrap_reward = 28
		credit_reward = 180
	elif _elapsed <= BRONZE_TIME:
		medal = "BRONZE"
		scrap_reward = 15
		credit_reward = 100

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		sm.set("scrap_parts", int(sm.get("scrap_parts")) + scrap_reward)
		if sm.has_method("add_credits"):
			sm.call("add_credits", credit_reward)
		if sm.has_method("save_profile"):
			sm.call("save_profile")

	if _hud_layer != null:
		_hud_layer.visible = false
	_clear_gates()
	race_finished.emit(hub_id, _elapsed, medal)
	_notify_hud("TRIAL COMPLETE: %.2fs — %s (+%d SCRAP, +%d CR)" % [_elapsed, medal, scrap_reward, credit_reward])


func _cancel_race(msg: String = "Time Trial cancelled.") -> void:
	_active = false
	if _hud_layer != null:
		_hud_layer.visible = false
	_clear_gates()
	_notify_hud(msg)


func _clear_gates() -> void:
	for g in _gates:
		if is_instance_valid(g):
			g.queue_free()
	_gates.clear()
	_gate_positions.clear()
	if _arrow_node != null and is_instance_valid(_arrow_node):
		_arrow_node.queue_free()
		_arrow_node = null


func _notify_hud(msg: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit(msg)
