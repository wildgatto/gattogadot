class_name ShieldSystem
extends Node3D

## Passive Shield Cores + Active Directional Holo-Shield ([X] toggle).
## Cores (persisted in SaveManager):
## - nova     : Releases an elemental shockwave blast when shields break.
## - absorb   : 25% chance to convert incoming hits into bonus weapon ammo.
## - amp      : At 100% shield, next shot deals +40% damage (drains small sliver).
## - adaptive : +35% damage resistance vs the last elemental damage type hit by.
##
## Active Directional Holo-Shield:
## - Projects a curved translucent cyan hexagonal barrier in front of player camera.
## - Turns amber (<55%) and red (<25%) as barrier pool depletes.
## - Blocks enemy fire up to a rechargeable pool; recharges 3.0s after lowering.

signal shield_core_changed(core_id: String)
signal holo_shield_toggled(active: bool)
signal ammo_absorbed(amount: int)
signal nova_triggered(origin: Vector3, element: int)

const CORE_SPECS: Dictionary = {
	"nova": {
		"name": "Nova Core",
		"desc": "Releases an elemental shockwave blast when shields break.",
		"color": Color(1.0, 0.54, 0.14),
		"scrap_cost": 25,
	},
	"absorb": {
		"name": "Absorb Core",
		"desc": "25% chance to convert incoming hits into bonus weapon ammo.",
		"color": Color(0.28, 1.0, 0.48),
		"scrap_cost": 25,
	},
	"amp": {
		"name": "Amp Core",
		"desc": "While shields are at 100%, next shot deals +40% damage (drains a sliver).",
		"color": Color(1.0, 0.88, 0.22),
		"scrap_cost": 30,
	},
	"adaptive": {
		"name": "Adaptive Core",
		"desc": "+35% damage resistance vs the last elemental damage type that hit you.",
		"color": Color(0.45, 0.72, 1.0),
		"scrap_cost": 30,
	},
}

const VALID_CORES: Array[String] = ["nova", "absorb", "amp", "adaptive"]
const HOLO_RECHARGE_DELAY: float = 3.0
const HOLO_RECHARGE_RATE: float = 34.0
const AMP_SHIELD_COST: float = 6.0
const AMP_DAMAGE_MULT: float = 1.40
const ADAPTIVE_RESIST_MULT: float = 0.65
## Stacking resistance: each consecutive same-element hit adds +15% resistance
## on top of the base 35%, capped at ADAPTIVE_MAX_RESIST.
const ADAPTIVE_STACK_STEP: float = 0.15
const ADAPTIVE_MAX_RESIST: float = 0.85
const ADAPTIVE_MAX_STACKS: int = 6
## Seconds without a same-element hit before the stack chain fully decays.
const ADAPTIVE_DECAY_WINDOW: float = 4.0
const ABSORB_CHANCE: float = 0.25
const NOVA_RADIUS: float = 10.0
const NOVA_DAMAGE: float = 42.0

@export var max_barrier: float = 120.0

var equipped_core_id: String = ""
var current_barrier: float = 120.0
var holo_active: bool = false
var last_element_hit: int = -1
var _adaptive_stacks: int = 0
var _adaptive_decay_timer: float = 0.0

var _player: Node3D = null
var _camera: Camera3D = null
var _health_component: Node = null
var _last_shield_val: float = -1.0
var _lowered_timer: float = 0.0
var _hud_timer: float = 0.0

var _holo_body: StaticBody3D = null
var _holo_mat: ShaderMaterial = null
var _holo_fallback_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("shield_system")
	current_barrier = max_barrier
	_build_holo_shield()
	sync_from_save()


func bind_player(player_node: Node3D, cam_node: Camera3D, health_node: Node) -> void:
	_player = player_node
	_camera = cam_node
	_health_component = health_node
	if _health_component != null and _health_component.has_signal("shield_changed"):
		if not _health_component.is_connected("shield_changed", _on_shield_changed):
			_health_component.connect("shield_changed", _on_shield_changed)
		if _health_component.get("current_shield") != null:
			_last_shield_val = float(_health_component.get("current_shield"))
	_push_hud()


func sync_from_save() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_equipped_shield_core"):
		var saved_core := str(sm.call("get_equipped_shield_core"))
		if saved_core in VALID_CORES:
			equipped_core_id = saved_core
	_push_hud()


func equip_core(core_id: String) -> void:
	var cid := core_id.to_lower().strip_edges()
	if not cid.is_empty() and cid not in VALID_CORES:
		return
	equipped_core_id = cid
	# Swapping cores breaks any in-progress adaptive stacking chain.
	reset_adaptive_stacks()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("equip_shield_core"):
		sm.call("equip_shield_core", cid)
	shield_core_changed.emit(cid)
	_push_hud()


func get_core_display_name(core_id: String = "") -> String:
	var cid := core_id if not core_id.is_empty() else equipped_core_id
	if CORE_SPECS.has(cid):
		return str((CORE_SPECS[cid] as Dictionary)["name"])
	return "NONE"


func is_amp_ready() -> bool:
	if equipped_core_id != "amp" or _health_component == null:
		return false
	var cur := float(_health_component.get("current_shield")) if _health_component.get("current_shield") != null else 0.0
	var mx := float(_health_component.get("max_shield")) if _health_component.get("max_shield") != null else 1.0
	return mx > 0.0 and cur >= (mx - 0.05)


func process_outgoing_shot_multiplier() -> float:
	if not is_amp_ready():
		return 1.0
	var cur := float(_health_component.get("current_shield"))
	var mx := float(_health_component.get("max_shield"))
	var drained := maxf(0.0, cur - AMP_SHIELD_COST)
	_health_component.set("current_shield", drained)
	if _health_component.has_signal("shield_changed"):
		_health_component.emit_signal("shield_changed", drained, mx)
	_last_shield_val = drained
	_push_hud()
	return AMP_DAMAGE_MULT


func process_incoming_damage(raw_amount: float, element: int) -> float:
	if raw_amount <= 0.0:
		return 0.0

	var remaining := raw_amount

	# 1. Active directional holo-shield absorbs incoming hits while raised
	if holo_active and current_barrier > 0.0:
		var absorbed := minf(current_barrier, remaining)
		current_barrier -= absorbed
		remaining -= absorbed
		_update_holo_color()
		if current_barrier <= 0.0:
			set_holo_active(false)
			var sb := get_node_or_null("/root/SignalBus")
			if sb != null and sb.has_signal("ai_log_message"):
				sb.emit_signal("ai_log_message", "[SHIELD] Directional Holo-Shield depleted! Recharging in 3s.")
		_push_hud()
		if remaining <= 0.0:
			return 0.0

	# 2. Absorb Core: 25% chance to convert incoming hit into bonus weapon ammo
	if equipped_core_id == "absorb" and randf() < ABSORB_CHANCE:
		var ammo_gain := maxi(2, int(round(remaining * 0.25)))
		ammo_absorbed.emit(ammo_gain)
		if _player != null and _player.has_method("add_ammo_to_active_weapon"):
			_player.call("add_ammo_to_active_weapon", ammo_gain)
		var sb2 := get_node_or_null("/root/SignalBus")
		if sb2 != null and sb2.has_signal("ai_log_message"):
			sb2.emit_signal("ai_log_message", "[ABSORB] Converted hit into +%d ammo!" % ammo_gain)
		return 0.0

	# 3. Adaptive Core: stacking resistance vs consecutive same-element hits.
	#    First hit of an element registers the chain; each further consecutive
	#    same-element hit adds +15% resistance on top of the base 35%,
	#    capped at ADAPTIVE_MAX_RESIST (85%).
	var adaptive_mult := 1.0
	if element >= 0:
		if element == last_element_hit and equipped_core_id == "adaptive":
			_adaptive_stacks = mini(_adaptive_stacks + 1, ShieldSystem.ADAPTIVE_MAX_STACKS)
		else:
			_adaptive_stacks = 0
		last_element_hit = element
		_adaptive_decay_timer = ShieldSystem.ADAPTIVE_DECAY_WINDOW
		if equipped_core_id == "adaptive" and _adaptive_stacks >= 1:
			var resist := minf((1.0 - ShieldSystem.ADAPTIVE_RESIST_MULT) + ShieldSystem.ADAPTIVE_STACK_STEP * float(_adaptive_stacks - 1), ShieldSystem.ADAPTIVE_MAX_RESIST)
			adaptive_mult = 1.0 - resist
			remaining *= adaptive_mult
	else:
		last_element_hit = -1
		_adaptive_stacks = 0

	return remaining


## Number of consecutive same-element hits currently stacked (0 = none).
func get_adaptive_stacks() -> int:
	return _adaptive_stacks


## Current effective multiplier applied to same-element damage by the
## adaptive stacking resistance (1.0 = no resistance).
func get_adaptive_resist_multiplier() -> float:
	if _adaptive_stacks < 1:
		return 1.0
	var resist := minf((1.0 - ShieldSystem.ADAPTIVE_RESIST_MULT) + ShieldSystem.ADAPTIVE_STACK_STEP * float(_adaptive_stacks - 1), ShieldSystem.ADAPTIVE_MAX_RESIST)
	return 1.0 - resist


## Reset the adaptive stacking chain (element change / decay / core swap).
func reset_adaptive_stacks() -> void:
	_adaptive_stacks = 0
	_adaptive_decay_timer = 0.0
	last_element_hit = -1


func _on_shield_changed(current: float, _maximum: float) -> void:
	if equipped_core_id == "nova" and _last_shield_val > 0.0 and current <= 0.0:
		_trigger_nova_blast()
	_last_shield_val = current
	_push_hud()


func _trigger_nova_blast() -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var origin := _player.global_position + Vector3(0.0, 0.8, 0.0)
	var elem := DamageTypes.Element.SHOCK
	nova_triggered.emit(origin, elem)

	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.emit_signal("ai_log_message", "[NOVA CORE] Shield break! Shockwave blast unleashed!")

	# Expanding shockwave ring VFX
	var host := get_tree().current_scene
	if host != null:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.65
		torus.outer_radius = 1.0
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.54, 0.14, 0.88)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.54, 0.14)
		mat.emission_energy_multiplier = 4.2
		torus.material = mat
		ring.mesh = torus
		host.add_child(ring)
		ring.global_position = origin
		var tw := ring.create_tween()
		tw.set_parallel(true)
		tw.tween_property(ring, "scale", Vector3(NOVA_RADIUS, 1.0, NOVA_RADIUS), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
		tw.chain().tween_callback(ring.queue_free)

	# Damage & knock back nearby enemies (never player or allies)
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if not enemy.is_inside_tree():
			continue
		if enemy.is_in_group("player") or enemy.is_in_group("allies") or enemy.is_in_group("subverted_allies"):
			continue
		if enemy.get("faction") != null and str(enemy.get("faction")) == "ALLY":
			continue
		var dist := origin.distance_to(enemy.global_position)
		if dist <= NOVA_RADIUS:
			if enemy.has_method("receive_hit"):
				enemy.call("receive_hit", NOVA_DAMAGE, elem, false, enemy.global_position + Vector3(0.0, 0.8, 0.0))
			if enemy is CharacterBody3D:
				var push := (enemy.global_position - origin)
				push.y = 0.0
				if push.length_squared() > 0.01:
					(enemy as CharacterBody3D).velocity += push.normalized() * 14.0 + Vector3.UP * 5.0


func toggle_holo_shield() -> void:
	set_holo_active(not holo_active)


func set_holo_active(active: bool) -> void:
	if active and current_barrier <= 2.0:
		holo_active = false
	else:
		holo_active = active
	if holo_active:
		_lowered_timer = 0.0
	if _holo_body != null:
		_holo_body.visible = holo_active
		var col := _holo_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if col != null:
			col.disabled = not holo_active
	_update_holo_color()
	holo_shield_toggled.emit(holo_active)
	_push_hud()


func _build_holo_shield() -> void:
	_holo_body = StaticBody3D.new()
	_holo_body.name = "ActiveHoloShield"
	_holo_body.collision_layer = 2
	_holo_body.collision_mask = 0
	_holo_body.visible = false
	add_child(_holo_body)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 1.35, 0.14)
	col.shape = box
	col.disabled = true
	_holo_body.add_child(col)

	# Procedural hex-grid shader for translucent cyan hexagonal energy shield
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 shield_color : source_color = vec4(0.16, 0.90, 1.0, 0.42);
void fragment() {
	vec2 uv = UV * vec2(12.0, 8.0);
	vec2 r = vec2(1.0, 1.732);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float edge = max(abs(gv.x), abs(gv.x) * 0.5 + abs(gv.y) * 0.866);
	float hex_line = smoothstep(0.41, 0.47, edge);
	float rim = pow(abs(UV.x - 0.5) * 2.0, 3.0) + pow(abs(UV.y - 0.5) * 2.0, 3.0);
	ALBEDO = shield_color.rgb;
	ALPHA = clamp(shield_color.a * (0.28 + hex_line * 0.95 + rim * 0.45), 0.0, 0.92);
}
"""
	_holo_mat = ShaderMaterial.new()
	_holo_mat.shader = shader
	_holo_mat.set_shader_parameter("shield_color", Color(0.16, 0.90, 1.0, 0.42))

	_holo_fallback_mat = StandardMaterial3D.new()
	_holo_fallback_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_holo_fallback_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_holo_fallback_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_holo_fallback_mat.albedo_color = Color(0.16, 0.90, 1.0, 0.34)

	# Curved 3-segment arc directly in front of camera
	var segments := [
		{"pos": Vector3(-0.62, 0.0, 0.14), "yaw": 20.0},
		{"pos": Vector3(0.0, 0.0, 0.0), "yaw": 0.0},
		{"pos": Vector3(0.62, 0.0, 0.14), "yaw": -20.0},
	]
	for seg in segments:
		var pane := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.70, 1.18)
		pane.mesh = qm
		pane.material_override = _holo_mat
		pane.position = seg["pos"] as Vector3
		pane.rotation_degrees = Vector3(0.0, float(seg["yaw"]), 0.0)
		_holo_body.add_child(pane)


func _update_holo_color() -> void:
	var ratio := clampf(current_barrier / maxf(max_barrier, 1.0), 0.0, 1.0)
	var col := Color(0.16, 0.90, 1.0, 0.42) # Cyan healthy
	if ratio < 0.25:
		col = Color(1.0, 0.20, 0.16, 0.56) # Red critical
	elif ratio < 0.55:
		col = Color(1.0, 0.68, 0.14, 0.48) # Amber damaged
	if _holo_mat != null:
		_holo_mat.set_shader_parameter("shield_color", col)
	if _holo_fallback_mat != null:
		_holo_fallback_mat.albedo_color = col


func _process(delta: float) -> void:
	_hud_timer += delta

	# Adaptive stacking resistance decay: if no same-element hit lands within
	# ADAPTIVE_DECAY_WINDOW seconds, the whole chain resets.
	if _adaptive_stacks > 0:
		_adaptive_decay_timer -= delta
		if _adaptive_decay_timer <= 0.0:
			reset_adaptive_stacks()

	# Position active curved holo-shield smoothly in front of camera
	if holo_active and _holo_body != null and is_inside_tree():
		var anchor: Node3D = _camera if (_camera != null and _camera.is_inside_tree()) else _player
		if anchor != null and anchor.is_inside_tree():
			var fwd := -anchor.global_transform.basis.z
			var target_pos := anchor.global_position + fwd * 1.45 - Vector3(0.0, 0.18, 0.0)
			_holo_body.global_position = target_pos
			_holo_body.global_transform = Transform3D(anchor.global_transform.basis, target_pos)
	elif not holo_active and current_barrier < max_barrier:
		var cd_mult := maxf(0.1, float(_player.get_meta("cooldown_speed_mult", 1.0))) if _player != null else 1.0
		_lowered_timer += delta * cd_mult
		if _lowered_timer >= HOLO_RECHARGE_DELAY:
			current_barrier = minf(max_barrier, current_barrier + HOLO_RECHARGE_RATE * cd_mult * delta)
			_update_holo_color()

	if _hud_timer >= 0.12:
		_hud_timer = 0.0
		_push_hud()


func _push_hud() -> void:
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_shield_system_hud"):
		var pct := (current_barrier / maxf(max_barrier, 1.0)) * 100.0
		hud.call("update_shield_system_hud", get_core_display_name(), holo_active, pct, is_amp_ready())
