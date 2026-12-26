class_name JumpPad
extends Area3D

## Glowing cyan/amber kinetic jump pad that launches the player or HoverBike high into the air.

signal launched(body: Node3D)

@export var launch_velocity_y: float = 18.5
@export var launch_forward_boost: float = 6.0
@export var cooldown_seconds: float = 0.45

var _body_cooldowns: Dictionary = {}
var _ring_mesh: MeshInstance3D = null
var _pulse_light: OmniLight3D = null


func _ready() -> void:
	add_to_group("jump_pads")
	if collision_mask == 0:
		collision_mask = 1
	monitoring = true
	body_entered.connect(_on_body_entered)
	_build_visuals()


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.004
	if _ring_mesh != null:
		_ring_mesh.rotate_y(delta * 2.2)
		_ring_mesh.position.y = 0.28 + sin(t) * 0.08
	if _pulse_light != null:
		_pulse_light.light_energy = (2.4 if CombatJuice.is_high_quality() else 1.2) + sin(t * 1.6) * 0.55
	var expired: Array = []
	for key in _body_cooldowns.keys():
		var left := float(_body_cooldowns[key]) - delta
		if left <= 0.0:
			expired.append(key)
		else:
			_body_cooldowns[key] = left
	for key in expired:
		_body_cooldowns.erase(key)


func _on_body_entered(body: Node) -> void:
	if not (body is Node3D) or not is_instance_valid(body):
		return
	var is_valid_rider := body.is_in_group("player") or body.is_in_group("hover_bike")
	if not is_valid_rider:
		return
	var id := body.get_instance_id()
	if _body_cooldowns.has(id):
		return
	_body_cooldowns[id] = cooldown_seconds

	var node3 := body as Node3D
	var forward_xz := -node3.transform.basis.z
	forward_xz.y = 0.0
	forward_xz = forward_xz.normalized() if forward_xz.length_squared() > 0.001 else Vector3.FORWARD

	if body is CharacterBody3D:
		var cb := body as CharacterBody3D
		cb.velocity.y = maxf(cb.velocity.y, launch_velocity_y)
		cb.velocity.x += forward_xz.x * launch_forward_boost
		cb.velocity.z += forward_xz.z * launch_forward_boost
	elif body is RigidBody3D:
		var rb := body as RigidBody3D
		rb.linear_velocity.y = maxf(rb.linear_velocity.y, launch_velocity_y)
		rb.linear_velocity.x += forward_xz.x * launch_forward_boost
		rb.linear_velocity.z += forward_xz.z * launch_forward_boost

	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_jump_pad"):
		am.call("play_jump_pad")

	_spawn_launch_burst()
	launched.emit(node3)


func _spawn_launch_burst() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var fx := GPUParticles3D.new()
	fx.one_shot = true
	fx.explosiveness = 0.92
	fx.amount = 28 if CombatJuice.is_high_quality() else 14
	fx.lifetime = 0.65
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pmat.emission_ring_radius = 1.1
	pmat.emission_ring_inner_radius = 0.5
	pmat.direction = Vector3.UP
	pmat.spread = 18.0
	pmat.initial_velocity_min = 6.0
	pmat.initial_velocity_max = 14.0
	pmat.gravity = Vector3(0.0, -3.5, 0.0)
	pmat.color = Color(0.18, 0.92, 1.0, 0.95)
	fx.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.55)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_color = Color(0.18, 0.92, 1.0)
	qmat.emission_enabled = true
	qmat.emission = Color(1.0, 0.72, 0.16)
	qmat.emission_energy_multiplier = 2.8
	quad.material = qmat
	fx.draw_pass_1 = quad

	tree.current_scene.add_child(fx)
	fx.global_position = global_position + Vector3(0.0, 0.25, 0.0)
	fx.emitting = true
	var fx_ref: WeakRef = weakref(fx)
	tree.create_timer(0.9).timeout.connect(func() -> void:
		var p := fx_ref.get_ref() as Node
		if p != null and is_instance_valid(p):
			p.queue_free()
	)


func _build_visuals() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 1.65
		shape.height = 1.2
		col.shape = shape
		col.position = Vector3(0.0, 0.6, 0.0)
		add_child(col)

	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.75
	cyl.bottom_radius = 1.95
	cyl.height = 0.22
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.16, 0.20)
	bmat.metallic = 0.85
	bmat.roughness = 0.35
	cyl.material = bmat
	base.mesh = cyl
	base.position = Vector3(0.0, 0.11, 0.0)
	add_child(base)

	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.15
	cm.bottom_radius = 1.15
	cm.height = 0.06
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(1.0, 0.68, 0.14)
	cmat.emission_enabled = true
	cmat.emission = Color(1.0, 0.62, 0.10)
	cmat.emission_energy_multiplier = 2.6
	cm.material = cmat
	core.mesh = cm
	core.position = Vector3(0.0, 0.23, 0.0)
	add_child(core)

	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.28
	torus.outer_radius = 1.50
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.18, 0.92, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.18, 0.92, 1.0)
	rmat.emission_energy_multiplier = 3.2
	torus.material = rmat
	_ring_mesh.mesh = torus
	_ring_mesh.position = Vector3(0.0, 0.28, 0.0)
	add_child(_ring_mesh)

	_pulse_light = OmniLight3D.new()
	_pulse_light.light_color = Color(0.18, 0.92, 1.0)
	_pulse_light.light_energy = 2.4 if CombatJuice.is_high_quality() else 1.2
	_pulse_light.omni_range = 7.0
	_pulse_light.position = Vector3(0.0, 0.9, 0.0)
	add_child(_pulse_light)
