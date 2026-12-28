class_name OrbitalDropPod
extends Node3D

## Glowing orbital reinforcement pod that drops from 45m up with a smoky reentry
## trail, ground warning ring, impact shockwave, and flash, spawning an elite
## megacorp squad (and at Heat 5, an Evil AI Harvester hunter).

signal impacted(pod: OrbitalDropPod, spawn_pos: Vector3)

const ORBITAL_DROP_POD_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_orbital_drop_pod.glb"
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const MAX_LIVE_HOSTILES_HIGH: int = 14
const MAX_LIVE_HOSTILES_LOW: int = 8
const MAX_HEAT_REINFORCEMENTS_HIGH: int = 8
const MAX_HEAT_REINFORCEMENTS_LOW: int = 4
const MAX_HEAT_HARVESTERS: int = 1


static func count_live_hostiles(tree: SceneTree) -> Dictionary:
	var seen_hostiles: Dictionary = {}
	var heat_reinforcements := 0
	var heat_harvesters := 0
	if tree == null:
		return {
			"hostiles": 0,
			"heat_reinforcements": 0,
			"evil_ai_harvesters": 0,
			"heat_harvesters": 0,
		}
	var harvesters := 0
	for n in tree.get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n.is_inside_tree() and n.get("_dead") != true:
			seen_hostiles[n.get_instance_id()] = true
	for n in tree.get_nodes_in_group("evil_ai_harvesters"):
		if is_instance_valid(n) and n.is_inside_tree() and n.get("_dead") != true:
			harvesters += 1
			seen_hostiles[n.get_instance_id()] = true
	for n in tree.get_nodes_in_group("heat_reinforcements"):
		if is_instance_valid(n) and n.is_inside_tree() and n.get("_dead") != true:
			heat_reinforcements += 1
			if n.is_in_group("evil_ai_harvesters"):
				heat_harvesters += 1
	return {
		"hostiles": seen_hostiles.size(),
		"heat_reinforcements": heat_reinforcements,
		"evil_ai_harvesters": harvesters,
		"heat_harvesters": heat_harvesters,
	}

@export var drop_height: float = 45.0
@export var fall_speed: float = 34.0
@export var squad_size: int = 2
@export var spawn_harvester: bool = false
@export var state_code: String = "NY"
@export var heat_level: int = 2

var _target_pos: Vector3 = Vector3.ZERO
var _pod_mesh: Node3D = null
var _warning_ring: MeshInstance3D = null
var _trail: GPUParticles3D = null
var _impacted: bool = false
var _fall_time: float = 0.0
var _despawn_timer: float = 0.0


static func spawn_drop(parent: Node, target_pos: Vector3, level: int = 2, state_cd: String = "NY", with_harvester: bool = false) -> Node3D:
	if parent == null:
		return null
	var script_res := load("res://core/world/orbital_drop_pod.gd") as Script
	var pod := script_res.new() as Node3D
	pod.name = "OrbitalDropPod_H%d" % level
	pod.heat_level = level
	pod.squad_size = clampi(level, 2, 4)
	pod.state_code = state_cd
	pod.spawn_harvester = with_harvester
	pod._target_pos = target_pos
	parent.add_child(pod)
	pod.global_position = target_pos + Vector3(0.0, pod.drop_height, 0.0)
	return pod


func _ready() -> void:
	if _target_pos == Vector3.ZERO and is_inside_tree():
		_target_pos = global_position - Vector3(0.0, drop_height, 0.0)
	_build_pod_visuals()
	_build_warning_ring()


func _build_pod_visuals() -> void:
	_pod_mesh = Node3D.new()
	_pod_mesh.name = "PodHull"
	add_child(_pod_mesh)

	var accent := Color(1.0, 0.45, 0.1) if not spawn_harvester else Color(1.0, 0.15, 0.42)
	var used_glb := false
	if ResourceLoader.exists(ORBITAL_DROP_POD_GLB_PATH):
		var pod_glb := GLBModelLoaderScript.load_glb(ORBITAL_DROP_POD_GLB_PATH)
		if pod_glb != null:
			used_glb = true
			pod_glb.name = "OrbitalDropPodGLB"
			_pod_mesh.add_child(pod_glb)
			GLBModelLoaderScript.auto_scale_and_ground_footprint(pod_glb, 3.2, 2.4, true)
			AssetResolver.apply_cel_style(pod_glb, accent)
			StylizedMaterialLibScript.apply_ink_outline_recursive(pod_glb, 0.018)

	if not used_glb:
		var hull := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.65
		cyl.bottom_radius = 1.15
		cyl.height = 3.2
		cyl.radial_segments = 8
		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.14, 0.16, 0.22)
		hull_mat.metallic = 0.85
		hull_mat.roughness = 0.28
		hull_mat.emission_enabled = true
		hull_mat.emission = Color(1.0, 0.36, 0.12)
		hull_mat.emission_energy_multiplier = 1.4
		cyl.material = hull_mat
		hull.mesh = cyl
		hull.position = Vector3(0.0, 1.6, 0.0)
		_pod_mesh.add_child(hull)

		var glow_ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.05
		tm.outer_radius = 1.28
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = accent
		rm.emission_enabled = true
		rm.emission = rm.albedo_color
		rm.emission_energy_multiplier = 4.0
		tm.material = rm
		glow_ring.mesh = tm
		glow_ring.position = Vector3(0.0, 0.35, 0.0)
		_pod_mesh.add_child(glow_ring)

	var beacon := OmniLight3D.new()
	beacon.light_color = Color(1.0, 0.42, 0.12)
	beacon.light_energy = 5.0
	beacon.omni_range = 14.0
	beacon.position = Vector3(0.0, 0.6, 0.0)
	_pod_mesh.add_child(beacon)

	_trail = GPUParticles3D.new()
	_trail.name = "ReentryTrail"
	_trail.amount = 28
	_trail.lifetime = 0.75
	_trail.emitting = true
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 22.0
	pmat.initial_velocity_min = 2.0
	pmat.initial_velocity_max = 6.0
	pmat.gravity = Vector3(0.0, 1.2, 0.0)
	pmat.scale_min = 0.4
	pmat.scale_max = 1.4
	_trail.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.85, 0.52, 0.25, 0.65)
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = qm
	_trail.draw_pass_1 = q
	_trail.position = Vector3(0.0, 0.4, 0.0)
	add_child(_trail)


func _build_warning_ring() -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	_warning_ring = MeshInstance3D.new()
	_warning_ring.name = "DropWarningRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 2.4
	torus.outer_radius = 2.85
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.28, 0.14, 0.85) if not spawn_harvester else Color(1.0, 0.12, 0.52, 0.92)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 3.8
	torus.material = mat
	_warning_ring.mesh = torus
	host.add_child(_warning_ring)
	_warning_ring.global_position = _target_pos + Vector3(0.0, 0.12, 0.0)


func _physics_process(delta: float) -> void:
	if _impacted:
		_despawn_timer += delta
		if _despawn_timer >= 9.0:
			queue_free()
		return
	if not is_inside_tree():
		return

	_fall_time += delta
	var cur_speed := fall_speed + _fall_time * 18.0
	var next_y := global_position.y - cur_speed * delta
	if _warning_ring != null and is_instance_valid(_warning_ring):
		var pulse := 0.85 + 0.18 * sin(_fall_time * 18.0)
		_warning_ring.scale = Vector3(pulse, 1.0, pulse)

	if next_y <= _target_pos.y:
		global_position = _target_pos
		_on_impact()
	else:
		global_position.y = next_y


func _on_impact() -> void:
	_impacted = true
	if _trail != null and is_instance_valid(_trail):
		_trail.emitting = false
	if _warning_ring != null and is_instance_valid(_warning_ring):
		_warning_ring.queue_free()
		_warning_ring = null

	_spawn_impact_shockwave()
	_spawn_reinforcements()
	impacted.emit(self, _target_pos)


func _spawn_impact_shockwave() -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.56, 0.18, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.48, 0.12)
	mat.emission_energy_multiplier = 4.5
	torus.material = mat
	ring.mesh = torus
	host.add_child(ring)
	ring.global_position = _target_pos + Vector3(0.0, 0.18, 0.0)
	ring.scale = Vector3(0.5, 0.5, 0.5)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(8.5, 1.0, 8.5), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(ring.queue_free)

	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.62, 0.2)
	flash.light_energy = 14.0
	flash.omni_range = 20.0
	host.add_child(flash)
	flash.global_position = _target_pos + Vector3(0.0, 1.6, 0.0)
	var ltw := flash.create_tween()
	ltw.tween_property(flash, "light_energy", 0.0, 0.55)
	ltw.tween_callback(flash.queue_free)


func _spawn_reinforcements() -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var tier_roles: Array[String] = []
	match clampi(heat_level, 1, 5):
		1:
			tier_roles = ["corp_trooper", "corp_sniper_drone"]
		2:
			tier_roles = ["corp_trooper", "corp_sniper_drone"]
		3:
			tier_roles = ["corp_heavy_riot", "corp_trooper", "corp_sniper_drone"]
		4:
			tier_roles = ["corp_heavy_riot", "cyber_hound", "corp_sniper_drone", "corp_trooper"]
		_:
			tier_roles = ["corp_heavy_riot", "cyber_hound", "corp_sniper_drone", "corp_trooper"]
	var high_q := CombatJuice.is_high_quality()
	var max_hostiles := MAX_LIVE_HOSTILES_HIGH if high_q else MAX_LIVE_HOSTILES_LOW
	var max_heat_units := MAX_HEAT_REINFORCEMENTS_HIGH if high_q else MAX_HEAT_REINFORCEMENTS_LOW
	var counts := count_live_hostiles(get_tree())
	var avail_hostiles := maxi(0, max_hostiles - int(counts["hostiles"]))
	var avail_heat := maxi(0, max_heat_units - int(counts["heat_reinforcements"]))
	var spawn_count := mini(mini(squad_size, tier_roles.size()), mini(avail_hostiles, avail_heat))
	for i in range(spawn_count):
		var role := tier_roles[i]
		var angle := (TAU * float(i)) / float(maxi(spawn_count, 1))
		var offset := Vector3(cos(angle) * 2.8, 0.2, sin(angle) * 2.8)
		var unit := EnemyBase.new()
		var is_heavy := (role == "corp_heavy_riot")
		var is_hound := (role == "cyber_hound")
		var is_drone := (role == "corp_sniper_drone")
		unit.enemy_id = "%s_elite" % role
		unit.faction = "HOSTILE"
		unit.max_bio = (165.0 if is_heavy else (110.0 if is_hound else (95.0 if is_drone else 120.0))) + float(heat_level) * 20.0
		unit.max_shield = (85.0 if is_heavy else (30.0 if is_hound else (50.0 if is_drone else 45.0))) + float(heat_level) * 12.0
		unit.max_armor = 70.0 if is_heavy else (20.0 if is_drone else 35.0)
		unit.move_speed = 4.2 if is_heavy else (7.6 if is_hound else (5.8 if is_drone else 4.9))
		unit.attack_damage = (14.0 if is_heavy else (16.0 if is_drone else 11.5)) + float(heat_level) * 2.2
		unit.body_color = Color(1.0, 0.18, 0.12) if is_heavy else (Color(0.98, 0.56, 0.14) if is_hound else (Color(0.24, 0.84, 1.0) if is_drone else Color(0.95, 0.35, 0.12)))
		unit.body_height = 2.05 if is_heavy else (1.05 if is_hound else (1.28 if is_drone else 1.82))
		unit.body_radius = 0.56 if is_heavy else (0.38 if is_hound else (0.42 if is_drone else 0.48))
		unit._aggro_forced = true
		unit._spawn_aggro_delay = 0.0
		unit.add_to_group("heat_reinforcements")
		host.add_child(unit)
		unit.global_position = _target_pos + offset

	if spawn_harvester and int(counts["heat_harvesters"]) < MAX_HEAT_HARVESTERS:
		if spawn_count < avail_hostiles and spawn_count < avail_heat:
			var harvester := EvilAIHarvester.new()
			harvester.name = "Heat5HarvesterHunter"
			harvester.configure(state_code, clampi(heat_level, 4, 8), null)
			harvester.add_to_group("heat_reinforcements")
			host.add_child(harvester)
			harvester.global_position = _target_pos + Vector3(0.0, 0.3, -3.5)
