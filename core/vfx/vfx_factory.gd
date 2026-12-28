class_name VFXFactory
extends RefCounted

## T17: Lightweight Combat & Traversal VFX Factory.
## Spawns auto-freed GPUParticles3D bursts and a reusable grapple tether beam.


static func spawn_element_hit(parent: Node, world_pos: Vector3, color: Color = Color(0.3, 0.9, 1.0)) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _make_burst(color, 12, 0.25, 4.5, 0.08)
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	_auto_free(p, 0.5)


static func spawn_explosion(parent: Node, world_pos: Vector3, color: Color = Color(1.0, 0.45, 0.12)) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _make_burst(color, 28, 0.55, 8.5, 0.18)
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	_auto_free(p, 0.9)


static func spawn_dash_burst(parent: Node, world_pos: Vector3, direction: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _make_burst(Color(0.4, 0.95, 1.0), 16, 0.28, 6.0, 0.06)
	var mat := p.process_material as ParticleProcessMaterial
	if mat != null and direction.length_squared() > 0.001:
		mat.direction = -direction.normalized()
		mat.spread = 28.0
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	_auto_free(p, 0.55)


static func create_grapple_beam(parent: Node) -> MeshInstance3D:
	var beam := MeshInstance3D.new()
	beam.name = "GrappleTetherBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.03
	cyl.height = 1.0
	cyl.radial_segments = 6
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 0.95, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.95, 1.0)
	mat.emission_energy_multiplier = 3.0
	beam.material_override = mat
	beam.visible = false
	parent.add_child(beam)
	return beam


static func update_grapple_beam(beam: MeshInstance3D, start_pos: Vector3, end_pos: Vector3) -> void:
	if beam == null:
		return
	var delta := end_pos - start_pos
	var dist := delta.length()
	if dist < 0.05:
		beam.visible = false
		return
	beam.visible = true
	beam.global_position = start_pos.lerp(end_pos, 0.5)
	beam.scale = Vector3(1.0, dist, 1.0)
	var up := delta.normalized()
	var axis := Vector3.UP.cross(up)
	if axis.length_squared() < 0.0001:
		beam.rotation = Vector3.ZERO if up.y >= 0.0 else Vector3(PI, 0.0, 0.0)
	else:
		var angle := acos(clampf(Vector3.UP.dot(up), -1.0, 1.0))
		beam.basis = Basis(axis.normalized(), angle)


static func _make_burst(color: Color, amount: int, lifetime: float, speed: float, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = lifetime

	var mat := ParticleProcessMaterial.new()
	mat.spread = 180.0
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0.0, -9.8, 0.0)
	mat.scale_min = 0.5
	mat.scale_max = 1.2
	mat.color = color
	p.process_material = mat

	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = color
	smat.emission_enabled = true
	smat.emission = color
	smat.emission_energy_multiplier = 2.5
	mesh.material = smat
	p.draw_pass_1 = mesh
	return p


static func _auto_free(node: Node, delay: float) -> void:
	var tree := node.get_tree()
	if tree == null:
		node.queue_free()
		return
	var timer := tree.create_timer(delay)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free()
	)
