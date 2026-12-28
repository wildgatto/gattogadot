class_name ShatterExplosionFX
extends RefCounted

## Physical "explode into pieces" death FX helper for hostile NPCs.
## Respects CombatJuice quality preset:
## - High / RX 7800 XT: 14-16 debris chunks (24 for bosses)
## - Laptop Low: capped to 6 debris chunks
## Spawns:
## - RigidBody3D metallic/armor shards and glowing energy-core fragments
## - Expanding shockwave sphere/ring
## - Brief OmniLight3D flash
## - Sparks + dark smoke GPUParticles3D
## - Scorch mark decal/disc on the ground beneath the blast
## - Synthesized explosion SFX + subtle proximity-scaled camera shake

const CHUNK_LIFETIME: float = 4.0
const HIGH_MIN_CHUNKS: int = 12
const HIGH_MAX_CHUNKS: int = 16
const BOSS_CHUNKS: int = 24
const LOW_MAX_CHUNKS: int = 6


static func spawn(context_node: Node, world_pos: Vector3, palette_color: Color = Color(1.0, 0.42, 0.18), is_boss: bool = false, radius: float = 0.6) -> void:
	if context_node == null or not context_node.is_inside_tree():
		return
	var tree := context_node.get_tree()
	var parent := tree.current_scene as Node3D
	if parent == null:
		parent = context_node.get_parent() as Node3D
	if parent == null:
		return

	var high_q := CombatJuice.is_high_quality()
	var chunk_count := LOW_MAX_CHUNKS
	if high_q:
		chunk_count = BOSS_CHUNKS if is_boss else randi_range(HIGH_MIN_CHUNKS, HIGH_MAX_CHUNKS)

	_spawn_debris_chunks(parent, world_pos, palette_color, chunk_count, is_boss, radius)
	_spawn_shockwave(parent, world_pos, palette_color, is_boss)
	_spawn_flash_light(parent, world_pos, palette_color, is_boss)
	_spawn_sparks_and_smoke(parent, world_pos, palette_color, high_q, is_boss)
	_spawn_scorch_mark(parent, world_pos, is_boss)
	_play_explosion_sfx(tree, is_boss)
	_apply_camera_shake(tree, world_pos, is_boss)


static func _spawn_debris_chunks(parent: Node3D, world_pos: Vector3, palette_color: Color, count: int, is_boss: bool, radius: float) -> void:
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = palette_color.lerp(Color(0.22, 0.25, 0.30), 0.55)
	metal_mat.metallic = 0.72
	metal_mat.roughness = 0.38

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = palette_color
	core_mat.emission_enabled = true
	core_mat.emission = palette_color
	core_mat.emission_energy_multiplier = 3.2

	var scale_mult := 1.45 if is_boss else 1.0

	for i in range(count):
		var body := RigidBody3D.new()
		body.name = "DebrisChunk_%d" % i
		body.collision_layer = 0
		body.collision_mask = 1
		body.mass = randf_range(0.6, 1.8) * scale_mult
		body.linear_damp = 0.25
		body.angular_damp = 0.35

		var is_core := (i % 3 == 0)
		var size := Vector3(
			randf_range(0.14, 0.34),
			randf_range(0.08, 0.22),
			randf_range(0.16, 0.38)
		) * scale_mult

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = core_mat if is_core else metal_mat
		mi.mesh = bm
		body.add_child(mi)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		col.shape = box
		body.add_child(col)

		parent.add_child(body)
		var offset := Vector3(
			randf_range(-radius, radius),
			randf_range(-radius * 0.4, radius * 0.8),
			randf_range(-radius, radius)
		)
		body.global_position = world_pos + offset

		# Radial outward explosion impulse + upward pop + random spin
		var out_dir := offset.normalized() if offset.length_squared() > 0.001 else Vector3(randf_range(-1.0, 1.0), 0.3, randf_range(-1.0, 1.0)).normalized()
		var speed := randf_range(5.5, 11.5) * (1.25 if is_boss else 1.0)
		var impulse := Vector3(out_dir.x * speed, randf_range(4.0, 9.0) * (1.2 if is_boss else 1.0), out_dir.z * speed)
		body.apply_central_impulse(impulse)
		body.angular_velocity = Vector3(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0), randf_range(-12.0, 12.0))

		# Shrink and free after CHUNK_LIFETIME (4 seconds)
		var tw := body.create_tween()
		tw.tween_interval(CHUNK_LIFETIME - 0.6)
		tw.tween_property(body, "scale", Vector3.ONE * 0.02, 0.6)
		tw.tween_callback(body.queue_free)


static func _spawn_shockwave(parent: Node3D, world_pos: Vector3, palette_color: Color, is_boss: bool) -> void:
	var ring := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(palette_color.r, palette_color.g, palette_color.b, 0.72)
	mat.emission_enabled = true
	mat.emission = palette_color
	mat.emission_energy_multiplier = 4.2
	sphere.material = mat
	ring.mesh = sphere
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = world_pos
	var target_scale := 7.2 if is_boss else 4.2
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * target_scale, 0.28)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(ring.queue_free)


static func _spawn_flash_light(parent: Node3D, world_pos: Vector3, palette_color: Color, is_boss: bool) -> void:
	var light := OmniLight3D.new()
	light.light_color = palette_color.lerp(Color(1.0, 0.82, 0.45), 0.5)
	light.light_energy = 12.0 if is_boss else 7.5
	light.omni_range = 16.0 if is_boss else 10.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = world_pos
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.26)
	tw.tween_callback(light.queue_free)


static func _spawn_sparks_and_smoke(parent: Node3D, world_pos: Vector3, palette_color: Color, high_q: bool, is_boss: bool) -> void:
	# Sparks burst
	var sparks := GPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.lifetime = 0.55
	sparks.amount = (42 if is_boss else 26) if high_q else 10
	sparks.emitting = true
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3.UP
	sp.spread = 180.0
	sp.initial_velocity_min = 5.0
	sp.initial_velocity_max = 14.0
	sp.gravity = Vector3(0.0, -14.0, 0.0)
	sp.color = palette_color.lerp(Color(1.0, 0.9, 0.4), 0.6)
	sparks.process_material = sp
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.09, 0.09, 0.09)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = sp.color
	smat.emission_enabled = true
	smat.emission = sp.color
	smat.emission_energy_multiplier = 3.5
	smesh.material = smat
	sparks.draw_pass_1 = smesh
	parent.add_child(sparks)
	sparks.global_position = world_pos

	# Dark smoke puff
	var smoke := GPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.lifetime = 1.25
	smoke.amount = (18 if is_boss else 10) if high_q else 5
	smoke.emitting = true
	var mk := ParticleProcessMaterial.new()
	mk.direction = Vector3.UP
	mk.spread = 70.0
	mk.initial_velocity_min = 1.2
	mk.initial_velocity_max = 3.8
	mk.gravity = Vector3(0.0, 1.4, 0.0)
	mk.color = Color(0.14, 0.14, 0.16, 0.72)
	smoke.process_material = mk
	var kmesh := SphereMesh.new()
	kmesh.radius = 0.32 if is_boss else 0.22
	kmesh.height = kmesh.radius * 2.0
	var kmat := StandardMaterial3D.new()
	kmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	kmat.albedo_color = Color(0.12, 0.12, 0.14, 0.62)
	kmesh.material = kmat
	smoke.draw_pass_1 = kmesh
	parent.add_child(smoke)
	smoke.global_position = world_pos

	var tw := parent.create_tween()
	tw.tween_interval(1.6)
	tw.tween_callback(func() -> void:
		if is_instance_valid(sparks):
			sparks.queue_free()
		if is_instance_valid(smoke):
			smoke.queue_free()
	)


static func _spawn_scorch_mark(parent: Node3D, world_pos: Vector3, is_boss: bool) -> void:
	var space := parent.get_world_3d().direct_space_state
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(world_pos + Vector3(0.0, 1.0, 0.0), world_pos - Vector3(0.0, 8.0, 0.0))
	query.collision_mask = 1
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var scorch_pos: Vector3 = hit.get("position", world_pos) + Vector3(0.0, 0.03, 0.0)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.4 if is_boss else 1.25
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 0.02
	cyl.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.05, 0.05, 0.06, 0.68)
	mat.roughness = 1.0
	cyl.material = mat
	disc.mesh = cyl
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(disc)
	disc.global_position = scorch_pos
	var tw := disc.create_tween()
	tw.tween_interval(8.0)
	tw.tween_property(mat, "albedo_color:a", 0.0, 2.0)
	tw.tween_callback(disc.queue_free)


static func _play_explosion_sfx(tree: SceneTree, is_boss: bool) -> void:
	var audio := tree.get_first_node_in_group("procedural_sfx")
	if audio == null:
		audio = tree.root.find_child("ProceduralSFX", true, false)
	if audio != null and audio.has_method("play_explosion"):
		audio.call("play_explosion", is_boss)


static func _apply_camera_shake(tree: SceneTree, world_pos: Vector3, is_boss: bool) -> void:
	var cam := tree.root.get_camera_3d()
	if cam == null:
		return
	var dist := cam.global_position.distance_to(world_pos)
	var max_dist := 45.0 if is_boss else 28.0
	if dist > max_dist:
		return
	var intensity := (1.0 - dist / max_dist) * (0.28 if is_boss else 0.14)
	var base_h := cam.h_offset
	var base_v := cam.v_offset
	var tw := cam.create_tween()
	for _i in range(4):
		tw.tween_property(cam, "h_offset", base_h + randf_range(-intensity, intensity), 0.035)
		tw.parallel().tween_property(cam, "v_offset", base_v + randf_range(-intensity, intensity), 0.035)
	tw.tween_property(cam, "h_offset", base_h, 0.06)
	tw.parallel().tween_property(cam, "v_offset", base_v, 0.06)
