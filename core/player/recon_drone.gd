class_name ReconDrone
extends Node3D

## Deployable Recon Companion Drone toggled with [V].
## Floats above the player's left shoulder with a glowing eye/ring chassis,
## scans every 4s to ping nearby enemies & supply caches, and fires periodic
## low-damage Shock shield-disruptor zaps scaled by player level / Tech ranks.

signal deployed_changed(is_deployed: bool)

const BASE_SCAN_INTERVAL: float = 4.0
const BASE_SCAN_RANGE: float = 24.0
const BASE_ZAP_COOLDOWN: float = 3.2
const BASE_ZAP_DAMAGE: float = 12.0

var is_deployed: bool = true
var _player_ref: Node3D = null
var _hover_time: float = 0.0
var _scan_timer: float = 2.0
var _zap_timer: float = 1.8
var _ring_mesh: MeshInstance3D = null
var _eye_mat: StandardMaterial3D = null


func _ready() -> void:
	name = "ReconDrone"
	add_to_group("recon_drone")
	_build_chassis()
	visible = is_deployed


func bind_player(player_node: Node3D) -> void:
	_player_ref = player_node
	if _player_ref != null and _player_ref.is_inside_tree() and is_inside_tree():
		global_position = _get_desired_position()


func toggle_deploy() -> bool:
	is_deployed = not is_deployed
	visible = is_deployed
	deployed_changed.emit(is_deployed)
	var tree := get_tree()
	if tree != null:
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "RECON DRONE: %s" % ("DEPLOYED" if is_deployed else "STOWED"))
	return is_deployed


func _build_chassis() -> void:
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.48
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.14, 0.18, 0.24)
	cmat.metallic = 0.85
	cmat.roughness = 0.28
	sm.material = cmat
	core.mesh = sm
	add_child(core)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.11
	em.height = 0.22
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.18, 0.94, 1.0)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(0.18, 0.94, 1.0)
	_eye_mat.emission_energy_multiplier = 3.8
	em.material = _eye_mat
	eye.mesh = em
	eye.position = Vector3(0.0, 0.0, -0.20)
	add_child(eye)

	_ring_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.41
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.20, 0.88, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.20, 0.88, 1.0)
	rmat.emission_energy_multiplier = 2.6
	tm.material = rmat
	_ring_mesh.mesh = tm
	_ring_mesh.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	add_child(_ring_mesh)

	var light := OmniLight3D.new()
	light.light_color = Color(0.18, 0.92, 1.0)
	light.light_energy = 1.6
	light.omni_range = 4.5
	add_child(light)


func _get_scaling() -> Dictionary:
	var level := 1
	var tech_ranks := 0
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var st := tree.current_scene.get_node_or_null("SkillTree")
		if st != null:
			var lv: Variant = st.get("level")
			if lv != null:
				level = maxi(1, int(lv))
			var unlocked: Variant = st.get("unlocked")
			if unlocked is Dictionary:
				for k in (unlocked as Dictionary).keys():
					if str(k).to_lower().contains("tech") or str(k).to_lower().contains("hack") or str(k).to_lower().contains("drone"):
						tech_ranks += 1
	var scan_range := BASE_SCAN_RANGE + float(level - 1) * 1.5 + float(tech_ranks) * 3.0
	var zap_cd := maxf(1.2, BASE_ZAP_COOLDOWN - float(level - 1) * 0.08 - float(tech_ranks) * 0.25)
	var zap_dmg := BASE_ZAP_DAMAGE + float(level - 1) * 2.0 + float(tech_ranks) * 4.0
	return {"scan_range": scan_range, "zap_cd": zap_cd, "zap_dmg": zap_dmg}


func _get_desired_position() -> Vector3:
	if _player_ref == null or not is_instance_valid(_player_ref) or not _player_ref.is_inside_tree():
		return global_position
	var basis := _player_ref.global_transform.basis
	var bob := sin(_hover_time * 3.1) * 0.14
	return _player_ref.global_position + (-basis.x * 1.12) + (basis.z * 0.38) + Vector3(0.0, 2.05 + bob, 0.0)


func _process(delta: float) -> void:
	if not is_deployed or not is_inside_tree():
		return
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
	if _player_ref == null or not _player_ref.is_inside_tree():
		return

	_hover_time += delta
	var target_pos := _get_desired_position()
	global_position = global_position.lerp(target_pos, clampf(delta * 7.5, 0.0, 1.0))
	global_rotation.y = lerp_angle(global_rotation.y, _player_ref.global_rotation.y, clampf(delta * 6.0, 0.0, 1.0))
	if _ring_mesh != null:
		_ring_mesh.rotation.y += delta * 2.2

	var scaling := _get_scaling()
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = BASE_SCAN_INTERVAL
		_perform_scan(float(scaling["scan_range"]))

	_zap_timer -= delta
	if _zap_timer <= 0.0:
		var did_zap := _try_zap_enemy(float(scaling["scan_range"]), float(scaling["zap_dmg"]))
		_zap_timer = float(scaling["zap_cd"]) if did_zap else 0.75


func _perform_scan(scan_range: float) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	_spawn_ping_ring(global_position, Color(0.18, 0.94, 1.0), minf(scan_range * 0.45, 10.0), 0.75)
	for grp in ["enemies", "supply_caches", "loot_crates"]:
		for n in get_tree().get_nodes_in_group(grp):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			var n3 := n as Node3D
			if not n3.is_inside_tree():
				continue
			if n3.global_position.distance_to(global_position) <= scan_range:
				var ping_col := Color(1.0, 0.28, 0.22) if grp == "enemies" else Color(1.0, 0.88, 0.22)
				_spawn_ping_ring(n3.global_position + Vector3(0.0, 0.6, 0.0), ping_col, 2.2, 1.1)


func _try_zap_enemy(scan_range: float, dmg: float) -> bool:
	var best: Node3D = null
	var best_dist := scan_range
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		if str(n.get("faction")) != "HOSTILE":
			continue
		var n3 := n as Node3D
		if not n3.is_inside_tree():
			continue
		var d := global_position.distance_to(n3.global_position)
		if d <= best_dist:
			best_dist = d
			best = n3
	if best == null:
		return false

	var dest := best.global_position + Vector3(0.0, 1.0, 0.0)
	_spawn_zap_beam(global_position, dest)
	if best.has_method("receive_hit"):
		best.call("receive_hit", dmg, DamageTypes.Element.SHOCK, false, dest)
	elif best.has_method("take_damage"):
		best.call("take_damage", dmg, DamageTypes.Element.SHOCK, false)
	return true


func _spawn_zap_beam(origin: Vector3, dest: Vector3) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := dest - origin
	var length := maxf(diff.length(), 0.2)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.03
	cyl.height = length
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.24, 0.94, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.94, 1.0)
	mat.emission_energy_multiplier = 4.5
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (origin + dest) * 0.5
	beam.look_at(dest, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	tw.tween_callback(beam.queue_free)


func _spawn_ping_ring(pos: Vector3, col: Color, target_scale: float, duration: float) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.78
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.75)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	torus.material = mat
	ring.mesh = torus
	host.add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3(0.2, 0.2, 0.2)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_scale, 1.0, target_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)
