extends CharacterBody3D
class_name RtsUnit

## Lightweight RTS unit for Tactical Siege:
## - Allied Rebel Combat Drone (hovers, shoots enemies, marches to rally point, attacks Hives)
## - Evil AI Siege Enemy (loads evil_ai_t1.glb..evil_ai_t8.glb via GLBModelLoader with ink fallback)

signal unit_died(unit: RtsUnit, is_enemy: bool, tier: int, world_pos: Vector3)

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const REBEL_DRONE_GLB: String = "rts_rebel_drone.glb"

const EVIL_AI_TIERS: Array[Dictionary] = [
	{"tier": 1, "name": "SCRAPPER", "glb": "evil_ai_t1.glb", "hp": 65.0, "shield": 15.0, "speed": 7.6, "range": 4.2, "dmg": 10.0, "cd": 0.95, "height": 2.0, "color": Color(1.0, 0.42, 0.16), "flying": false},
	{"tier": 2, "name": "BROKER", "glb": "evil_ai_t2.glb", "hp": 95.0, "shield": 35.0, "speed": 6.4, "range": 13.0, "dmg": 11.0, "cd": 1.05, "height": 2.3, "color": Color(0.96, 0.82, 0.18), "flying": false},
	{"tier": 3, "name": "WARDEN", "glb": "evil_ai_t3.glb", "hp": 185.0, "shield": 75.0, "speed": 4.9, "range": 5.2, "dmg": 18.0, "cd": 1.10, "height": 2.7, "color": Color(1.0, 0.24, 0.26), "flying": false},
	{"tier": 4, "name": "SIREN", "glb": "evil_ai_t4.glb", "hp": 125.0, "shield": 65.0, "speed": 7.2, "range": 16.5, "dmg": 14.0, "cd": 0.90, "height": 2.5, "color": Color(0.84, 0.28, 1.0), "flying": true},
	{"tier": 5, "name": "FOUNDRY", "glb": "evil_ai_t5.glb", "hp": 265.0, "shield": 95.0, "speed": 4.4, "range": 18.0, "dmg": 28.0, "cd": 1.65, "height": 3.0, "color": Color(1.0, 0.56, 0.12), "flying": false},
	{"tier": 6, "name": "MIRAGE", "glb": "evil_ai_t6.glb", "hp": 160.0, "shield": 110.0, "speed": 7.8, "range": 15.0, "dmg": 20.0, "cd": 0.85, "height": 2.5, "color": Color(0.20, 0.92, 1.0), "flying": false},
	{"tier": 7, "name": "SOVEREIGN", "glb": "evil_ai_t7.glb", "hp": 360.0, "shield": 170.0, "speed": 5.2, "range": 19.0, "dmg": 30.0, "cd": 1.15, "height": 3.3, "color": Color(1.0, 0.86, 0.30), "flying": true},
	{"tier": 8, "name": "APEX OVERMIND", "glb": "evil_ai_t8.glb", "hp": 720.0, "shield": 320.0, "speed": 4.3, "range": 22.0, "dmg": 46.0, "cd": 1.35, "height": 4.4, "color": Color(1.0, 0.14, 0.38), "flying": true},
]

static var _shared_mats: Dictionary = {}

var is_enemy: bool = true
var is_boss: bool = false
var tier: int = 1
var unit_name: String = "Unit"
var max_hp: float = 80.0
var hp: float = 80.0
var max_shield: float = 0.0
var shield: float = 0.0
var move_speed: float = 6.0
var attack_range: float = 12.0
var attack_damage: float = 12.0
var attack_cooldown: float = 1.0
var is_flying: bool = false
var accent_color: Color = Color(1.0, 0.36, 0.22)
var rally_point: Vector3 = Vector3(0.0, 0.0, 0.0)
var has_rally_order: bool = false
var owner_bay: Node3D = null
var default_core: Node3D = null
var _dead: bool = false

var _visual_root: Node3D = null
var _hp_bar_root: Node3D = null
var _hp_fill_mesh: MeshInstance3D = null
var _time: float = 0.0
var _fire_timer: float = 0.25
var _target_scan_timer: float = 0.0
var _cached_target: Node3D = null
var _slow_mult: float = 1.0
var _slow_timer: float = 0.0
var _base_y: float = 0.0
var _low_quality: bool = false


static func _get_emissive_mat(key: String, col: Color, energy: float = 2.6) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_mats[key] = m
	return m


static func _get_ink_mat(key: String, col: Color, metallic: float = 0.55) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = 0.38
	StylizedMaterialLibScript.apply_ink_outline(m, 0.022)
	_shared_mats[key] = m
	return m


static func clear_shared_materials() -> void:
	_shared_mats.clear()


func setup_ally_drone(spawn_pos: Vector3, bay: Node3D, initial_rally: Vector3, rally_active: bool) -> void:
	is_enemy = false
	is_boss = false
	tier = 0
	unit_name = "Rebel Combat Drone"
	max_hp = 115.0
	hp = max_hp
	max_shield = 40.0
	shield = max_shield
	move_speed = 11.5
	attack_range = 22.0
	attack_damage = 16.0
	attack_cooldown = 0.55
	is_flying = true
	accent_color = Color(0.20, 0.96, 0.82)
	owner_bay = bay
	rally_point = initial_rally
	has_rally_order = rally_active
	position = spawn_pos
	_base_y = 2.7
	name = "RebelDrone_%d" % (randi() % 99999)


func setup_evil_ai(tier_num: int, spawn_pos: Vector3, core_ref: Node3D) -> void:
	is_enemy = true
	tier = clampi(tier_num, 1, 8)
	var cfg: Dictionary = EVIL_AI_TIERS[tier - 1]
	unit_name = "Evil AI T%d %s" % [tier, str(cfg["name"])]
	max_hp = float(cfg["hp"])
	hp = max_hp
	max_shield = float(cfg["shield"])
	shield = max_shield
	move_speed = float(cfg["speed"])
	attack_range = float(cfg["range"])
	attack_damage = float(cfg["dmg"])
	attack_cooldown = float(cfg["cd"])
	is_flying = bool(cfg["flying"])
	is_boss = (tier == 8)
	accent_color = cfg["color"] as Color
	default_core = core_ref
	position = spawn_pos
	_base_y = 3.2 if is_flying else 0.0
	name = "SiegeEvilAI_T%d_%d" % [tier, randi() % 99999]


func set_rally_point(point: Vector3) -> void:
	rally_point = point
	has_rally_order = true


func apply_slow(mult: float, duration: float) -> void:
	if not is_enemy or _dead:
		return
	_slow_mult = minf(_slow_mult, clampf(mult, 0.35, 1.0))
	_slow_timer = maxf(_slow_timer, duration)


func _ready() -> void:
	_low_quality = not CombatJuice.is_high_quality()
	add_to_group("rts_units")
	if is_enemy:
		add_to_group("enemies")
		add_to_group("hurtables")
		add_to_group("rts_enemies")
		if is_boss:
			add_to_group("bosses")
	else:
		add_to_group("allies")
		add_to_group("rts_drones")

	var col_h := 1.4 if not is_enemy else float(EVIL_AI_TIERS[tier - 1]["height"])
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = clampf(col_h * 0.34, 0.55, 1.45)
	cap.height = maxf(1.2, col_h)
	col.shape = cap
	col.position.y = col_h * 0.5
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if is_enemy:
		_build_evil_ai_visual(col_h)
	else:
		_build_ally_drone_visual()

	_build_hp_bar(col_h)
	_time = randf() * TAU


func _build_ally_drone_visual() -> void:
	var drone_glb_path := GLBModelLoader.PROPS_AND_UNITS_DIR.path_join(REBEL_DRONE_GLB)
	if ResourceLoader.exists(drone_glb_path) or FileAccess.file_exists(ProjectSettings.globalize_path(drone_glb_path)):
		var model := GLBModelLoader.load_glb(drone_glb_path)
		if model != null:
			model.name = "RebelDroneGLB"
			_visual_root.add_child(model)
			GLBModelLoader.auto_scale_and_ground_footprint(model, 1.35, 1.85, true)
			model.position.y -= 0.55
			AssetResolver.apply_cel_style(model, accent_color)
			StylizedMaterialLibScript.apply_ink_outline_recursive(model, 0.022)
			return

	var hull_mat := _get_ink_mat("rts_drone_hull", Color(0.18, 0.30, 0.44), 0.65)
	var glow_mat := _get_emissive_mat("rts_drone_glow", accent_color, 2.5)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.15, 0.48, 1.45)
	bm.material = hull_mat
	body.mesh = bm
	_visual_root.add_child(body)

	var eye := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.48
	sm.material = glow_mat
	eye.mesh = sm
	eye.position = Vector3(0.0, 0.0, -0.72)
	_visual_root.add_child(eye)

	for sx in [-0.78, 0.78]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.30
		tm.outer_radius = 0.42
		tm.material = glow_mat
		ring.mesh = tm
		ring.position = Vector3(sx, 0.14, 0.0)
		_visual_root.add_child(ring)


func _build_evil_ai_visual(target_h: float) -> void:
	var cfg: Dictionary = EVIL_AI_TIERS[tier - 1]
	var glb_path := GLBModelLoader.EVIL_AI_DIR.path_join(str(cfg["glb"]))
	var model := GLBModelLoader.load_glb(glb_path)
	if model != null:
		_visual_root.add_child(model)
		GLBModelLoader.auto_scale_and_ground(model, target_h)
		return

	# Stylized ink-outlined fallback geometry
	var hull_mat := _get_ink_mat("rts_ai_fb_%d" % tier, accent_color.darkened(0.28), 0.55)
	var glow_mat := _get_emissive_mat("rts_ai_glow_%d" % tier, accent_color, 2.5)
	var torso := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(target_h * 0.58, target_h * 0.78, target_h * 0.52)
	bm.material = hull_mat
	torso.mesh = bm
	torso.position.y = target_h * 0.5
	_visual_root.add_child(torso)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(target_h * 0.42, target_h * 0.14, 0.16)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, target_h * 0.68, -target_h * 0.28)
	_visual_root.add_child(visor)


func _build_hp_bar(height: float) -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, height + 0.75, 0.0)
	add_child(_hp_bar_root)

	var bw := 2.4 if is_boss else 1.55
	var bh := 0.28 if is_boss else 0.20

	var bg := MeshInstance3D.new()
	var bg_q := QuadMesh.new()
	bg_q.size = Vector2(bw + 0.12, bh + 0.10)
	var bg_m := StandardMaterial3D.new()
	bg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_m.albedo_color = Color(0.04, 0.06, 0.10, 0.88)
	bg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_q.material = bg_m
	bg.mesh = bg_q
	_hp_bar_root.add_child(bg)

	_hp_fill_mesh = MeshInstance3D.new()
	var fg_q := QuadMesh.new()
	fg_q.size = Vector2(bw, bh)
	var fg_m := StandardMaterial3D.new()
	fg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fg_m.albedo_color = accent_color if is_enemy else Color(0.20, 0.96, 0.78)
	fg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fg_q.material = fg_m
	_hp_fill_mesh.mesh = fg_q
	_hp_fill_mesh.position.z = 0.02
	_hp_bar_root.add_child(_hp_fill_mesh)

	_hp_bar_root.visible = is_boss


func _update_hp_bar() -> void:
	if _hp_bar_root == null or _hp_fill_mesh == null:
		return
	var total := maxf(max_hp + max_shield, 1.0)
	var cur := clampf(hp + shield, 0.0, total)
	var ratio := clampf(cur / total, 0.0, 1.0)
	_hp_bar_root.visible = is_boss or ratio < 0.999
	_hp_fill_mesh.scale.x = maxf(0.001, ratio)
	var mat := (_hp_fill_mesh.mesh as QuadMesh).material as StandardMaterial3D
	if mat != null and _slow_timer > 0.0:
		mat.albedo_color = Color(0.55, 0.90, 1.0)
	elif mat != null:
		mat.albedo_color = accent_color if is_enemy else Color(0.20, 0.96, 0.78)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_time += delta
	_fire_timer -= delta
	_target_scan_timer -= delta

	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow_mult = 1.0
			_update_hp_bar()

	if _target_scan_timer <= 0.0 or _cached_target == null or not is_instance_valid(_cached_target) or bool(_cached_target.get("_dead")):
		_target_scan_timer = 0.35
		_cached_target = _acquire_target()

	if is_enemy:
		_tick_enemy(delta)
	else:
		_tick_drone(delta)


func _acquire_target() -> Node3D:
	if is_enemy:
		return _acquire_enemy_target()
	return _acquire_drone_target()


func _acquire_enemy_target() -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var my_pos := global_position

	# Check nearby blocking rebel structures, turrets, drones, player
	for group_name in ["rts_ally_structures", "rts_drones"]:
		for n in get_tree().get_nodes_in_group(group_name):
			if not (n is Node3D) or not is_instance_valid(n) or bool(n.get("_dead")):
				continue
			var n3 := n as Node3D
			var d := my_pos.distance_to(n3.global_position)
			var is_core := n3.is_in_group("rts_command_core")
			var weight := d * (0.95 if not is_core else 1.15)
			if not is_core and d > 24.0:
				continue
			if weight < best_score:
				best_score = weight
				best = n3

	# Notice player if close and fighting on the ground
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p != null and is_instance_valid(p):
		var dp := my_pos.distance_to(p.global_position)
		if dp < 18.0 and dp * 0.90 < best_score:
			best = p

	if best == null and default_core != null and is_instance_valid(default_core) and not bool(default_core.get("_dead")):
		best = default_core
	return best


func _acquire_drone_target() -> Node3D:
	var best: Node3D = null
	var best_d2 := INF
	var ref_pos := rally_point if has_rally_order else global_position

	# Prioritize Evil AI enemies near drone or rally point
	for n in get_tree().get_nodes_in_group("rts_enemies"):
		if not (n is Node3D) or not is_instance_valid(n) or bool(n.get("_dead")):
			continue
		var n3 := n as Node3D
		var d2 := global_position.distance_squared_to(n3.global_position)
		if d2 <= 28.0 * 28.0 and d2 < best_d2:
			best_d2 = d2
			best = n3
	if best != null:
		return best

	# If rallying or idle, attack nearest Evil AI Hive Spire
	best_d2 = INF
	for h in get_tree().get_nodes_in_group("rts_hives"):
		if not (h is Node3D) or not is_instance_valid(h) or bool(h.get("_dead")):
			continue
		var h3 := h as Node3D
		var d2 := ref_pos.distance_squared_to(h3.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = h3
	return best


func _tick_enemy(delta: float) -> void:
	if _cached_target == null or not is_instance_valid(_cached_target):
		return
	var target_pos := _cached_target.global_position
	var to_t := target_pos - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	var eff_range := attack_range + (float(_cached_target.get("radius")) if _cached_target.get("radius") != null else 0.8)

	if dist > 0.05:
		var target_yaw := atan2(-to_t.x, -to_t.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 6.0, 0.0, 1.0))

	if dist > eff_range:
		var dir := to_t / maxf(dist, 0.001)
		var spd := move_speed * _slow_mult
		global_position.x = clampf(global_position.x + dir.x * spd * delta, -66.0, 66.0)
		global_position.z = clampf(global_position.z + dir.z * spd * delta, -66.0, 66.0)
	elif _fire_timer <= 0.0:
		_fire_timer = attack_cooldown * (1.35 if _slow_timer > 0.0 else 1.0)
		_fire_at_target(_cached_target, accent_color)

	# Keep grounded or hovering smoothly
	if is_flying:
		global_position.y = _base_y + sin(_time * 2.6) * 0.45
	else:
		global_position.y = 0.0


func _tick_drone(delta: float) -> void:
	var move_dest := global_position
	var combat_target := _cached_target
	var engaging := false

	if combat_target != null and is_instance_valid(combat_target):
		var d_enemy := global_position.distance_to(combat_target.global_position)
		if combat_target.is_in_group("rts_enemies") and d_enemy <= attack_range + 4.0:
			engaging = true
		elif combat_target.is_in_group("rts_hives") and (not has_rally_order or global_position.distance_to(rally_point) < 18.0 or d_enemy < 26.0):
			engaging = true

	if engaging and combat_target != null:
		var to_t := combat_target.global_position - global_position
		to_t.y = 0.0
		var dist := to_t.length()
		var eff_range := attack_range + (float(combat_target.get("radius")) if combat_target.get("radius") != null else 0.6)
		if dist > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(-to_t.x, -to_t.z), clampf(delta * 8.0, 0.0, 1.0))
		if dist > eff_range * 0.85:
			var dir := to_t / maxf(dist, 0.001)
			global_position.x += dir.x * move_speed * delta
			global_position.z += dir.z * move_speed * delta
		if dist <= eff_range and _fire_timer <= 0.0:
			_fire_timer = attack_cooldown
			_fire_at_target(combat_target, accent_color)
	else:
		if has_rally_order:
			move_dest = rally_point
		elif owner_bay != null and is_instance_valid(owner_bay):
			move_dest = owner_bay.global_position + Vector3(cos(_time * 0.9) * 6.0, 0.0, sin(_time * 0.9) * 6.0)
		var to_m := move_dest - global_position
		to_m.y = 0.0
		var dm := to_m.length()
		if dm > 2.4:
			var dir := to_m / dm
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 7.0, 0.0, 1.0))
			global_position.x = clampf(global_position.x + dir.x * move_speed * delta, -66.0, 66.0)
			global_position.z = clampf(global_position.z + dir.z * move_speed * delta, -66.0, 66.0)

	global_position.y = _base_y + sin(_time * 3.8) * 0.30


func _fire_at_target(target: Node3D, col: Color) -> void:
	if target == null or not is_instance_valid(target):
		return
	var start_p := global_position + Vector3(0.0, 1.4 if not is_flying else 0.0, 0.0)
	var end_p := target.global_position + Vector3(0.0, 1.2, 0.0)
	_spawn_tracer(start_p, end_p, col, 0.08 if not is_boss else 0.16, 0.09)

	if target.has_method("receive_hit"):
		target.call("receive_hit", attack_damage, 0, false, end_p)
	elif target.has_method("take_damage"):
		target.call("take_damage", attack_damage, end_p, "energy")
	elif target.get("health_component") != null:
		var hc: Variant = target.get("health_component")
		if hc != null and hc.has_method("apply_damage"):
			hc.call("apply_damage", attack_damage, 0, false, start_p)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, col: Color, thickness: float, duration: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, thickness, dist)
	bm.material = _get_emissive_mat("rts_unit_tracer_%s" % col.to_html(false), col, 2.8)
	mi.mesh = bm
	parent.add_child(mi)
	mi.global_position = from_pos + diff * 0.5
	mi.look_at(to_pos, Vector3.UP)
	var tw := parent.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.1, 0.1, 1.0), duration)
	tw.tween_callback(mi.queue_free)


func receive_hit(amount: float, _element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> bool:
	return _apply_damage(amount)


func take_damage(amount: float, _arg1: Variant = 0, _arg2: Variant = false) -> bool:
	return _apply_damage(amount)


func _apply_damage(amount: float) -> bool:
	if _dead or amount <= 0.0:
		return _dead
	var rem := amount
	if shield > 0.0:
		var abs_dmg := minf(shield, rem)
		shield -= abs_dmg
		rem -= abs_dmg
	if rem > 0.0:
		hp = maxf(0.0, hp - rem)
	_update_hp_bar()
	if hp <= 0.0:
		_die()
		return true
	return false


func _die() -> void:
	if _dead:
		return
	_dead = true
	var parent := get_parent()
	if parent != null:
		var shards := 3 if _low_quality else 6
		var burst_mat := _get_emissive_mat("rts_die_%s" % accent_color.to_html(false), accent_color, 2.2)
		for i in range(shards):
			var sh := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * randf_range(0.18, 0.42)
			bm.material = burst_mat
			sh.mesh = bm
			parent.add_child(sh)
			sh.global_position = global_position + Vector3(randf_range(-0.4, 0.4), randf_range(0.4, 1.5), randf_range(-0.4, 0.4))
			var tw := parent.create_tween()
			var dest := sh.global_position + Vector3(randf_range(-3.0, 3.0), randf_range(0.8, 3.2), randf_range(-3.0, 3.0))
			tw.tween_property(sh, "global_position", dest, 0.40)
			tw.parallel().tween_property(sh, "scale", Vector3.ZERO, 0.40)
			tw.tween_callback(sh.queue_free)
	unit_died.emit(self, is_enemy, tier, global_position)
	queue_free()
