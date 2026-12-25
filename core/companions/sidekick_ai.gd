class_name SidekickAI
extends CharacterBody3D

## Selectable Combat Sidekick AI (in group "allies").
## Follows the player across terrain (teleporting cleanly if >40m away),
## engages nearby enemies, and never harms the player.
## Supports 3 distinct archetypes with optional GLB auto-swap from models/sidekicks/:
## - scrapjaw : Cyber-Hound melee brawler (lunges, draws aggro, applies CORR armor-shred)
## - patch9   : Hovering Medic Bot (green healing beam below 70% player HP, drops shield cells)
## - bastionx : Heavy Walker mini-mech (suppressing plasma bursts, temporary cover barrier)

signal sidekick_changed(sidekick_id: String)
signal status_updated(snapshot: Dictionary)

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")

const VALID_IDS: Array[String] = ["scrapjaw", "patch9", "bastionx"]
const TELEPORT_DISTANCE: float = 40.0

const SIDEKICK_SPECS: Dictionary = {
	"scrapjaw": {
		"name": "SCRAPJAW",
		"role": "CYBER-HOUND",
		"max_hp": 180.0,
		"speed": 11.5,
		"follow_dist": 4.2,
		"hover_offset": 0.0,
		"accent": Color(1.0, 0.58, 0.16),
		"models": [
			"res://models/sidekicks/sidekick_scrapjaw.glb",
			"res://models/sidekicks/scrapjaw.glb",
			"res://packs/base_campaign/assets/models/sidekicks/sidekick_scrapjaw.glb",
		],
	},
	"patch9": {
		"name": "PATCH-9",
		"role": "MEDIC BOT",
		"max_hp": 140.0,
		"speed": 9.5,
		"follow_dist": 3.4,
		"hover_offset": 1.85,
		"accent": Color(0.22, 1.0, 0.54),
		"models": [
			"res://models/sidekicks/sidekick_patch9.glb",
			"res://models/sidekicks/patch9.glb",
			"res://packs/base_campaign/assets/models/sidekicks/sidekick_patch9.glb",
		],
	},
	"bastionx": {
		"name": "BASTION-X",
		"role": "HEAVY WALKER",
		"max_hp": 290.0,
		"speed": 7.0,
		"follow_dist": 5.2,
		"hover_offset": 0.0,
		"accent": Color(0.24, 0.86, 1.0),
		"models": [
			"res://models/sidekicks/sidekick_bastionx.glb",
			"res://models/sidekicks/bastionx.glb",
			"res://packs/base_campaign/assets/models/sidekicks/sidekick_bastionx.glb",
		],
	},
}

@export var sidekick_id: String = "scrapjaw"

var max_hp: float = 180.0
var current_hp: float = 180.0
var status_text: String = "ONLINE"
var is_downed: bool = false

var _player: Node3D = null
var _visual_root: Node3D = null
var _ground_ray: RayCast3D = null
var _heal_beam: MeshInstance3D = null
var _target_enemy: Node3D = null

var _attack_cd: float = 0.0
var _special_cd: float = 4.0
var _burst_left: int = 0
var _burst_timer: float = 0.0
var _reboot_timer: float = 0.0
var _hud_timer: float = 0.0
var _bob_time: float = 0.0
var _active_cover: StaticBody3D = null


func _ready() -> void:
	add_to_group("allies")
	add_to_group("sidekick")
	collision_layer = 0
	collision_mask = 1
	_ensure_collision()
	_ensure_ground_ray()
	if sidekick_id not in VALID_IDS:
		sidekick_id = "scrapjaw"
	apply_archetype(sidekick_id)


func _ensure_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.42
		cap.height = 1.25
		col.shape = cap
		col.position = Vector3(0.0, 0.65, 0.0)
		add_child(col)


func _ensure_ground_ray() -> void:
	_ground_ray = get_node_or_null("GroundRay") as RayCast3D
	if _ground_ray == null:
		_ground_ray = RayCast3D.new()
		_ground_ray.name = "GroundRay"
		_ground_ray.position = Vector3(0.0, 1.8, 0.0)
		_ground_ray.target_position = Vector3(0.0, -8.0, 0.0)
		_ground_ray.enabled = true
		add_child(_ground_ray)


func bind_player(player_node: Node3D) -> void:
	_player = player_node
	if _player != null and is_inside_tree() and _player.is_inside_tree():
		var side_offset := _player.global_transform.basis.x * 3.0 + Vector3(0.0, 0.2, 0.0)
		global_position = _player.global_position + side_offset
		if _player is CollisionObject3D:
			add_collision_exception_with(_player as CollisionObject3D)


func apply_archetype(new_id: String) -> void:
	var clean_id := new_id.to_lower().strip_edges()
	if not SIDEKICK_SPECS.has(clean_id):
		clean_id = "scrapjaw"
	sidekick_id = clean_id
	var spec: Dictionary = SIDEKICK_SPECS[sidekick_id]
	max_hp = float(spec["max_hp"])
	current_hp = max_hp
	is_downed = false
	_reboot_timer = 0.0
	_attack_cd = 0.4
	_special_cd = 5.0 if sidekick_id == "patch9" else 7.0
	_burst_left = 0
	status_text = "ONLINE"
	_rebuild_visuals(spec)
	_set_heal_beam_visible(false)
	sidekick_changed.emit(sidekick_id)
	_push_hud()


func get_display_name() -> String:
	var spec: Dictionary = SIDEKICK_SPECS.get(sidekick_id, SIDEKICK_SPECS["scrapjaw"])
	return str(spec["name"])


func get_role_label() -> String:
	var spec: Dictionary = SIDEKICK_SPECS.get(sidekick_id, SIDEKICK_SPECS["scrapjaw"])
	return str(spec["role"])


func get_status_snapshot() -> Dictionary:
	var spec: Dictionary = SIDEKICK_SPECS.get(sidekick_id, SIDEKICK_SPECS["scrapjaw"])
	return {
		"id": sidekick_id,
		"name": str(spec["name"]),
		"role": str(spec["role"]),
		"hp": current_hp,
		"max_hp": max_hp,
		"status": status_text,
		"downed": is_downed,
		"accent": spec["accent"] as Color,
	}


func receive_damage(amount: float, _element: int = 0) -> void:
	if is_downed or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	if current_hp <= 0.0:
		is_downed = true
		_reboot_timer = 10.0
		status_text = "REBOOTING"
		_set_heal_beam_visible(false)
	_push_hud()


func _try_load_custom_glb(paths: Array) -> Node3D:
	for p in paths:
		var path := str(p)
		var gpath := ProjectSettings.globalize_path(path)
		if ResourceLoader.exists(path) or FileAccess.file_exists(gpath) or FileAccess.file_exists(path):
			var model := GLBModelLoader.load_glb(path)
			if model != null:
				var h := 0.95 if sidekick_id == "scrapjaw" else (0.9 if sidekick_id == "patch9" else 1.7)
				GLBModelLoader.auto_scale_and_ground(model, h)
				return model
	return null


func _rebuild_visuals(spec: Dictionary) -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom := _try_load_custom_glb(spec.get("models", []) as Array)
	if custom != null:
		custom.name = "SidekickGLB"
		_visual_root.add_child(custom)
		_build_nameplate(spec)
		return

	var accent: Color = spec["accent"] as Color
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.16, 0.19, 0.24) if sidekick_id != "patch9" else Color(0.86, 0.92, 0.96)
	hull_mat.metallic = 0.68
	hull_mat.roughness = 0.34

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = accent
	glow_mat.emission_enabled = true
	glow_mat.emission = accent
	glow_mat.emission_energy_multiplier = 2.8

	match sidekick_id:
		"scrapjaw":
			_build_scrapjaw_mesh(hull_mat, glow_mat)
		"patch9":
			_build_patch9_mesh(hull_mat, glow_mat)
		_:
			_build_bastionx_mesh(hull_mat, glow_mat)

	_build_nameplate(spec)


func _build_scrapjaw_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	# Sleek armored cyber-hound body
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.46, 0.38, 0.98)
	tm.material = hull_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 0.52, 0.0)
	_visual_root.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.32, 0.28, 0.42)
	hm.material = hull_mat
	head.mesh = hm
	head.position = Vector3(0.0, 0.72, -0.58)
	head.rotation_degrees = Vector3(12.0, 0.0, 0.0)
	_visual_root.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.28, 0.08, 0.08)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, 0.74, -0.78)
	_visual_root.add_child(visor)

	for sx in [-0.20, 0.20]:
		for sz in [-0.34, 0.34]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.11, 0.44, 0.14)
			lm.material = hull_mat
			leg.mesh = lm
			leg.position = Vector3(sx, 0.22, sz)
			_visual_root.add_child(leg)

	var tail := MeshInstance3D.new()
	var tailm := BoxMesh.new()
	tailm.size = Vector3(0.06, 0.06, 0.38)
	tailm.material = glow_mat
	tail.mesh = tailm
	tail.position = Vector3(0.0, 0.74, 0.62)
	tail.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	_visual_root.add_child(tail)


func _build_patch9_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.38
	sm.height = 0.76
	sm.material = hull_mat
	orb.mesh = sm
	orb.position = Vector3(0.0, 0.2, 0.0)
	_visual_root.add_child(orb)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.46
	rm.outer_radius = 0.54
	rm.material = glow_mat
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.2, 0.0)
	_visual_root.add_child(ring)

	var eye := MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.top_radius = 0.14
	em.bottom_radius = 0.14
	em.height = 0.12
	em.material = glow_mat
	eye.mesh = em
	eye.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	eye.position = Vector3(0.0, 0.24, -0.35)
	_visual_root.add_child(eye)


func _build_bastionx_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	# Bulky mini-mech walker
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.95, 0.88, 0.82)
	tm.material = hull_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.18, 0.0)
	_visual_root.add_child(torso)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.62, 0.18, 0.08)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.32, -0.43)
	_visual_root.add_child(visor)

	for sx in [-0.34, 0.34]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.28, 0.78, 0.34)
		lm.material = hull_mat
		leg.mesh = lm
		leg.position = Vector3(sx, 0.39, 0.0)
		_visual_root.add_child(leg)

		var cannon := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.08
		cm.bottom_radius = 0.11
		cm.height = 0.92
		cm.material = glow_mat
		cannon.mesh = cm
		cannon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cannon.position = Vector3(sx * 1.9, 1.38, -0.42)
		_visual_root.add_child(cannon)


func _build_nameplate(spec: Dictionary) -> void:
	var lbl := Label3D.new()
	lbl.text = str(spec["name"])
	lbl.position = Vector3(0.0, 2.05 if sidekick_id == "bastionx" else 1.25, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 22
	lbl.pixel_size = 0.0065
	lbl.outline_size = 5
	lbl.modulate = spec["accent"] as Color
	_visual_root.add_child(lbl)


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	if not _player.is_inside_tree():
		return

	_bob_time += delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_special_cd = maxf(0.0, _special_cd - delta)
	_hud_timer += delta

	# Safe teleport if stuck > 40m from player
	var dist_to_player := global_position.distance_to(_player.global_position)
	if dist_to_player > TELEPORT_DISTANCE:
		var warp_pos := _player.global_position + _player.global_transform.basis.x * 2.8 + Vector3(0.0, 0.6, 0.0)
		global_position = Vector3(clampf(warp_pos.x, -280.0, 280.0), warp_pos.y, clampf(warp_pos.z, -280.0, 280.0))
		velocity = Vector3.ZERO

	if is_downed:
		_reboot_timer -= delta
		current_hp = minf(max_hp, max_hp * (1.0 - maxf(_reboot_timer, 0.0) / 10.0))
		status_text = "REBOOT %ds" % int(ceil(maxf(_reboot_timer, 0.0)))
		if _reboot_timer <= 0.0:
			is_downed = false
			current_hp = max_hp
			status_text = "ONLINE"
		_follow_player(delta)
		if _hud_timer >= 0.2:
			_hud_timer = 0.0
			_push_hud()
		return

	# Slow passive nanite regen out of danger
	current_hp = minf(max_hp, current_hp + 2.5 * delta)

	match sidekick_id:
		"scrapjaw":
			_tick_scrapjaw(delta)
		"patch9":
			_tick_patch9(delta)
		"bastionx":
			_tick_bastionx(delta)

	if _hud_timer >= 0.2:
		_hud_timer = 0.0
		_push_hud()


func _find_nearest_enemy(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_range
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if not enemy.is_inside_tree():
			continue
		# Never target player, allies, or subverted units
		if enemy == _player or enemy.is_in_group("player") or enemy.is_in_group("allies") or enemy.is_in_group("subverted_allies"):
			continue
		if enemy.get("faction") != null and str(enemy.get("faction")) == "ALLY":
			continue
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		var d := global_position.distance_to(enemy.global_position)
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _follow_player(delta: float, hover_offset: float = 0.0) -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var spec: Dictionary = SIDEKICK_SPECS[sidekick_id]
	var move_speed := float(spec["speed"])
	var desired_dist := float(spec["follow_dist"])
	var offset_dir := (_player.global_transform.basis.x * 0.8 + _player.global_transform.basis.z * 0.6).normalized()
	var target_pos := _player.global_position + offset_dir * desired_dist
	var diff := target_pos - global_position
	var horiz := Vector3(diff.x, 0.0, diff.z)
	if horiz.length() > 1.2:
		var dir := horiz.normalized()
		var spd := move_speed if horiz.length() > 8.0 else move_speed * 0.72
		velocity.x = move_toward(velocity.x, dir.x * spd, 28.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, 28.0 * delta)
		_face_direction(dir, delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)

	_apply_vertical_grounding(delta, hover_offset)
	move_and_slide()


func _apply_vertical_grounding(delta: float, hover_offset: float) -> void:
	if hover_offset > 0.01:
		var target_y := _player.global_position.y + hover_offset + sin(_bob_time * 3.0) * 0.16
		velocity.y = clampf((target_y - global_position.y) * 8.0, -10.0, 10.0)
	elif _ground_ray != null and _ground_ray.is_colliding():
		var gy := _ground_ray.get_collision_point().y
		velocity.y = clampf((gy - global_position.y) * 14.0, -12.0, 12.0)
	else:
		velocity.y -= 20.0 * delta


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 8.0, 1.0))


func _tick_scrapjaw(delta: float) -> void:
	_set_heal_beam_visible(false)
	_target_enemy = _find_nearest_enemy(22.0)
	if _target_enemy == null:
		status_text = "FOLLOWING"
		_follow_player(delta)
		return
	var to_enemy := _target_enemy.global_position - global_position
	var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
	var dist := horiz.length()
	if dist > 2.4:
		var dir := horiz.normalized()
		var lunge_speed := 15.5 if dist < 12.0 else 11.5
		status_text = "LUNGING" if dist < 12.0 else "PURSUING"
		velocity.x = move_toward(velocity.x, dir.x * lunge_speed, 38.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * lunge_speed, 38.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
		if _attack_cd <= 0.0:
			_attack_cd = 1.1
			status_text = "SHREDDING [CORR]"
			_damage_enemy(_target_enemy, 22.0, DamageTypes.Element.CORROSIVE)
			# Draw enemy aggro onto Scrapjaw
			if _target_enemy.get("_target") != null:
				_target_enemy.set("_target", self)


func _tick_patch9(delta: float) -> void:
	_follow_player(delta, 1.85)
	if _visual_root != null:
		_visual_root.rotate_y(delta * 1.4)

	var hc := _player.get_node_or_null("HealthComponent")
	var player_hp_ratio := 1.0
	if hc != null and hc.get("current_health") != null and hc.get("max_health") != null:
		var cur_hp := float(hc.get("current_health"))
		var max_p_hp := maxf(float(hc.get("max_health")), 1.0)
		player_hp_ratio = cur_hp / max_p_hp
		if player_hp_ratio < 0.70 and cur_hp > 0.0:
			status_text = "HEALING"
			if hc.has_method("heal"):
				hc.call("heal", 9.0 * delta)
			_update_heal_beam(_player.global_position + Vector3(0.0, 0.5, 0.0))
			_set_heal_beam_visible(true)
		else:
			status_text = "ESCORTING"
			_set_heal_beam_visible(false)
	else:
		status_text = "ESCORTING"
		_set_heal_beam_visible(false)

	# Periodically drop a shield recharge cell near player
	if _special_cd <= 0.0:
		_special_cd = 14.0
		_drop_shield_cell()
		status_text = "SHIELD CELL DROPPED"


func _tick_bastionx(delta: float) -> void:
	_set_heal_beam_visible(false)
	_target_enemy = _find_nearest_enemy(28.0)
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0 and _target_enemy != null and is_instance_valid(_target_enemy):
			_burst_left -= 1
			_burst_timer = 0.16
			_fire_plasma_bolt(_target_enemy, 16.0)
	if _target_enemy == null:
		status_text = "FOLLOWING"
		_follow_player(delta)
		return
	var to_enemy := _target_enemy.global_position - global_position
	var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
	_face_direction(horiz.normalized(), delta)
	if horiz.length() > 16.0:
		_follow_player(delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()

	if _attack_cd <= 0.0:
		_attack_cd = 2.1
		_burst_left = 3
		_burst_timer = 0.0
		status_text = "SUPPRESSING"

	# Occasionally deploy temporary ground cover barrier
	if _special_cd <= 0.0 and (_active_cover == null or not is_instance_valid(_active_cover)):
		_special_cd = 18.0
		_deploy_cover_barrier()
		status_text = "COVER DEPLOYED"


func _damage_enemy(enemy: Node3D, amount: float, element: DamageTypes.Element) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy == _player or enemy.is_in_group("player"):
		return
	if enemy.has_method("receive_hit"):
		enemy.call("receive_hit", amount, element, false, enemy.global_position + Vector3(0.0, 0.8, 0.0))
	else:
		var hc := enemy.get_node_or_null("HealthComponent")
		if hc != null and hc.has_method("apply_damage"):
			hc.call("apply_damage", amount, element, self)


func _fire_plasma_bolt(target_node: Node3D, dmg: float) -> void:
	if not is_inside_tree() or not target_node.is_inside_tree() or get_tree().current_scene == null:
		return
	if target_node == _player or target_node.is_in_group("player"):
		return
	var origin := global_position + Vector3(0.0, 1.38, 0.0)
	var dest := target_node.global_position + Vector3(0.0, 0.9, 0.0)
	var host := get_tree().current_scene
	var diff := dest - origin
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = clampf(diff.length(), 0.4, 36.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.24, 0.92, 1.0, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.92, 1.0)
	mat.emission_energy_multiplier = 3.8
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (origin + dest) * 0.5
	if beam.is_inside_tree() and diff.length_squared() > 0.01:
		beam.look_at(dest, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tw.tween_callback(beam.queue_free)
	_damage_enemy(target_node, dmg, DamageTypes.Element.SHOCK)


func _ensure_heal_beam() -> void:
	if _heal_beam != null and is_instance_valid(_heal_beam):
		return
	_heal_beam = MeshInstance3D.new()
	_heal_beam.name = "HealBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.065
	cyl.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 1.0, 0.48, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 1.0, 0.48)
	mat.emission_energy_multiplier = 3.6
	cyl.material = mat
	_heal_beam.mesh = cyl
	_heal_beam.visible = false
	if get_tree().current_scene != null:
		get_tree().current_scene.add_child(_heal_beam)
	else:
		add_child(_heal_beam)


func _set_heal_beam_visible(show_beam: bool) -> void:
	if _heal_beam != null and is_instance_valid(_heal_beam):
		_heal_beam.visible = show_beam


func _update_heal_beam(target_pos: Vector3) -> void:
	_ensure_heal_beam()
	if _heal_beam == null or not is_instance_valid(_heal_beam) or not _heal_beam.is_inside_tree():
		return
	var start_pos := global_position + Vector3(0.0, 0.2, 0.0)
	var diff := target_pos - start_pos
	var len_val := maxf(diff.length(), 0.2)
	_heal_beam.global_position = (start_pos + target_pos) * 0.5
	_heal_beam.scale = Vector3(1.0, len_val, 1.0)
	if diff.length_squared() > 0.01:
		_heal_beam.look_at(target_pos, Vector3.UP)
		_heal_beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)


func _drop_shield_cell() -> void:
	if not is_inside_tree() or get_tree().current_scene == null or _player == null or not _player.is_inside_tree():
		return
	var host := get_tree().current_scene
	var cell := Area3D.new()
	cell.name = "ShieldRechargeCell"
	var col := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.6
	col.shape = sp
	cell.add_child(col)

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.26
	sm.height = 0.52
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.18, 0.92, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.92, 1.0)
	mat.emission_energy_multiplier = 3.2
	sm.material = mat
	mesh.mesh = sm
	cell.add_child(mesh)

	host.add_child(cell)
	var drop_pos := _player.global_position + _player.global_transform.basis.x * randf_range(-2.2, 2.2) + Vector3(0.0, 0.35, 0.0)
	cell.global_position = drop_pos
	cell.body_entered.connect(func(body: Node) -> void:
		if body != null and body.is_in_group("player"):
			var hc := body.get_node_or_null("HealthComponent")
			if hc != null and hc.get("current_shield") != null and hc.get("max_shield") != null:
				var cur_s := float(hc.get("current_shield"))
				var max_s := float(hc.get("max_shield"))
				var new_s := minf(max_s, cur_s + 30.0)
				hc.set("current_shield", new_s)
				if hc.has_signal("shield_changed"):
					hc.emit_signal("shield_changed", new_s, max_s)
			if is_instance_valid(cell):
				cell.queue_free()
	)
	get_tree().create_timer(16.0).timeout.connect(func() -> void:
		if is_instance_valid(cell):
			cell.queue_free()
	)


func _deploy_cover_barrier() -> void:
	if not is_inside_tree() or get_tree().current_scene == null or _player == null or not _player.is_inside_tree():
		return
	var host := get_tree().current_scene
	var barrier := StaticBody3D.new()
	barrier.name = "BastionCoverBarrier"
	barrier.add_to_group("cover")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 1.65, 0.25)
	col.shape = box
	col.position = Vector3(0.0, 0.825, 0.0)
	barrier.add_child(col)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.4, 1.65, 0.22)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.86, 1.0, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.86, 1.0)
	mat.emission_energy_multiplier = 2.0
	bm.material = mat
	mesh.mesh = bm
	mesh.position = Vector3(0.0, 0.825, 0.0)
	barrier.add_child(mesh)

	host.add_child(barrier)
	var fwd := -_player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	barrier.global_position = _player.global_position + fwd * 3.2 - Vector3(0.0, 0.9, 0.0)
	barrier.rotation.y = atan2(-fwd.x, -fwd.z)
	_active_cover = barrier

	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if is_instance_valid(barrier):
			barrier.queue_free()
	)


func _push_hud() -> void:
	var snap := get_status_snapshot()
	status_updated.emit(snap)
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_sidekick_hud"):
		hud.call("update_sidekick_hud", snap)


func _exit_tree() -> void:
	if _heal_beam != null and is_instance_valid(_heal_beam) and _heal_beam.get_parent() != self:
		_heal_beam.queue_free()
