class_name CombatJuice
extends Node

## Milestone 10: High-impact Forward Plus combat VFX & juice helpers.
## Provides:
## - Dynamic OmniLight3D muzzle flash bursts
## - GPUParticles3D elemental impact bursts
## - Glowing plasma / elemental bullet tracers
## - Shield-shatter expanding rings
## - Enemy destruction debris / spark showers
## - Subtle hitstop helper & quality preset toggle ("High / RX 7800 XT" vs "Laptop Low")

const QUALITY_HIGH := "high"
const QUALITY_LOW := "low"

static var quality_preset: String = QUALITY_HIGH

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(1.0, 0.96, 0.85),
	"INCENDIARY": Color(1.0, 0.42, 0.10),
	"SHOCK": Color(0.16, 0.92, 1.0),
	"CORROSIVE": Color(0.50, 1.0, 0.18),
	"CRYO": Color(0.66, 0.94, 1.0),
	"RADIATION": Color(0.95, 0.22, 0.88),
}


static func set_quality_preset(preset: String) -> void:
	quality_preset = QUALITY_LOW if preset.to_lower().contains("low") else QUALITY_HIGH


static func is_high_quality() -> bool:
	return quality_preset == QUALITY_HIGH


static func get_element_color(element_name: String) -> Color:
	return ELEMENT_COLORS.get(element_name.to_upper(), Color(0.2, 0.92, 1.0))


static func spawn_muzzle_flash(parent: Node3D, world_pos: Vector3, color: Color = Color(1.0, 0.78, 0.32), duration: float = 0.06) -> OmniLight3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.5 if is_high_quality() else 2.8
	light.omni_range = 8.0 if is_high_quality() else 4.5
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = world_pos
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration)
	tw.tween_callback(light.queue_free)
	return light


static func spawn_bullet_tracer(parent: Node3D, from_pos: Vector3, to_pos: Vector3, element_name: String = "KINETIC", duration: float = 0.08) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.1:
		return null
	var col := get_element_color(element_name)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.028
	cyl.bottom_radius = 0.028
	cyl.height = dist
	cyl.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.2 if is_high_quality() else 2.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material = mat
	mi.mesh = cyl
	parent.add_child(mi)
	var mid := (from_pos + to_pos) * 0.5
	mi.global_position = mid
	mi.look_at(to_pos, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.15, 1.0, 0.15), duration)
	tw.tween_callback(mi.queue_free)
	return mi


static func spawn_impact_burst(parent: Node3D, world_pos: Vector3, element_name: String = "KINETIC") -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var col := get_element_color(element_name)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = 0.35
	p.amount = 24 if is_high_quality() else 10
	p.emitting = true
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 180.0
	proc.initial_velocity_min = 3.5
	proc.initial_velocity_max = 9.0
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	proc.scale_min = 0.4
	proc.scale_max = 1.1
	proc.color = col
	p.process_material = proc
	var quad := BoxMesh.new()
	quad.size = Vector3(0.09, 0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.global_position = world_pos
	var tw := p.create_tween()
	tw.tween_interval(0.55)
	tw.tween_callback(p.queue_free)
	return p


static func spawn_shield_shatter_ring(parent: Node3D, world_pos: Vector3, color: Color = Color(0.18, 0.92, 1.0)) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.88
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = mat
	mi.mesh = torus
	parent.add_child(mi)
	mi.global_position = world_pos
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(3.8, 3.8, 3.8), 0.34)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tw.chain().tween_callback(mi.queue_free)
	return mi


static func spawn_destruction_debris(parent: Node3D, world_pos: Vector3, color: Color = Color(1.0, 0.55, 0.15)) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.65
	p.amount = 36 if is_high_quality() else 14
	p.emitting = true
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 180.0
	proc.initial_velocity_min = 4.5
	proc.initial_velocity_max = 12.0
	proc.gravity = Vector3(0.0, -14.0, 0.0)
	proc.angular_velocity_min = -180.0
	proc.angular_velocity_max = 180.0
	proc.color = color
	p.process_material = proc
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.16, 0.12, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.8
	chunk.material = mat
	p.draw_pass_1 = chunk
	parent.add_child(p)
	p.global_position = world_pos
	var tw := p.create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(p.queue_free)
	return p


static func trigger_hitstop(tree: SceneTree, duration: float = 0.035, time_scale: float = 0.2) -> void:
	if tree == null or not is_high_quality():
		return
	Engine.time_scale = time_scale
	var timer := tree.create_timer(duration, true, false, true)
	timer.timeout.connect(func() -> void: Engine.time_scale = 1.0)
