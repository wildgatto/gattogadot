class_name LegendaryPerkVFX
extends Node3D

## Reusable GPUParticles3D + emissive shader VFX and gameplay hooks for the 8 Legendary perk behaviors.

const PERK_COLORS: Dictionary = {
	"gravity_vortex": Color(0.65, 0.22, 1.0),
	"chain_lightning": Color(0.18, 0.92, 1.0),
	"magma_mortar": Color(1.0, 0.38, 0.08),
	"cryo_beam": Color(0.55, 0.94, 1.0),
	"ricochet_prism": Color(1.0, 0.88, 0.25),
	"corrosive_cloud": Color(0.45, 1.0, 0.18),
	"homing_micro_missiles": Color(1.0, 0.55, 0.16),
	"overcharge_rail": Color(0.28, 0.72, 1.0),
}

const EMISSIVE_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add;
uniform vec4 tint_color : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform float pulse_speed = 4.0;
void fragment() {
	float pulse = 0.65 + 0.35 * sin(TIME * pulse_speed);
	ALBEDO = tint_color.rgb * (2.2 * pulse);
	ALPHA = tint_color.a * pulse;
}
"""


static func spawn_perk_effect(parent: Node, perk_id: String, world_pos: Vector3, targets: Array = []) -> Node3D:
	var root := Node3D.new()
	root.name = "PerkVFX_%s" % perk_id
	root.position = world_pos
	var color: Color = PERK_COLORS.get(perk_id, Color.WHITE)

	var core_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.45 if perk_id != "gravity_vortex" else 1.2
	sphere.height = sphere.radius * 2.0
	core_mesh.mesh = sphere

	var shader := Shader.new()
	shader.code = EMISSIVE_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint_color", color)
	mat.set_shader_parameter("pulse_speed", 7.0 if perk_id == "chain_lightning" else 4.0)
	core_mesh.material_override = mat
	root.add_child(core_mesh)

	var particles := GPUParticles3D.new()
	particles.amount = 24
	particles.lifetime = 0.75
	particles.one_shot = perk_id in ["magma_mortar", "overcharge_rail", "ricochet_prism"]
	var pmat := ParticleProcessMaterial.new()
	pmat.spread = 180.0
	pmat.initial_velocity_min = 2.0
	pmat.initial_velocity_max = 8.0
	if perk_id == "gravity_vortex":
		pmat.radial_accel_min = -18.0
		pmat.radial_accel_max = -10.0
	elif perk_id == "corrosive_cloud":
		pmat.gravity = Vector3(0.0, 0.8, 0.0)
	else:
		pmat.gravity = Vector3(0.0, -4.5, 0.0)
	particles.process_material = pmat
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_color = color
	qmat.emission_enabled = true
	qmat.emission = color
	qmat.emission_energy_multiplier = 2.4
	quad.material = qmat
	particles.draw_pass_1 = quad
	root.add_child(particles)

	if perk_id == "gravity_vortex":
		for t in targets:
			if t is Node3D:
				var tn := t as Node3D
				var dir := (world_pos - tn.global_position)
				if dir.length() > 0.5 and dir.length() < 12.0:
					tn.global_position += dir.normalized() * 1.25

	if parent != null:
		parent.add_child(root)
		var timer := parent.get_tree().create_timer(1.2)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(root):
				root.queue_free()
		)
	return root


static func get_perk_color(perk_id: String) -> Color:
	return PERK_COLORS.get(perk_id, Color.WHITE)
