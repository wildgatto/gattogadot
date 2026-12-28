class_name CombatVFX
extends Node

## Lightweight pooled/self-cleaning elemental VFX and safe micro-hitstop helper.
## Provides:
## - Dynamic shadowless OmniLight3D muzzle flash + stylized emissive flash mesh + spark burst
## - Elemental bullet-tracer streaks
## - Elemental hit-sparks and surface impact puffs (GPUParticles3D)
## - Dramatic elemental kill bursts (GPUParticles3D + expanding shockwave ring)
## - Guarded, non-stacking micro-hitstop with guaranteed Engine.time_scale restoration
##
## Scales particle counts and pool caps cleanly when CombatJuice is on "laptop_low".

const QUALITY_HIGH: String = "high"
const QUALITY_LOW: String = "low"

const MAX_POOLED_LIGHTS_HIGH: int = 4
const MAX_POOLED_LIGHTS_LOW: int = 2
const MAX_POOLED_FLASHES_HIGH: int = 4
const MAX_POOLED_FLASHES_LOW: int = 2

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(1.0, 0.72, 0.24),      # Amber Kinetic
	"INCENDIARY": Color(1.0, 0.42, 0.10),   # Fiery Orange-Amber
	"SHOCK": Color(0.20, 0.68, 1.0),        # Electric Blue Shock
	"CORROSIVE": Color(0.46, 1.0, 0.18),    # Toxic Green Corrosive
	"CRYO": Color(0.76, 0.94, 1.0),         # Icy White-Blue Cryo
	"RADIATION": Color(0.12, 0.96, 0.92),   # Cyan Plasma
	"PLASMA": Color(0.12, 0.96, 0.92),      # Cyan Plasma
}

static var _light_pool: Array[OmniLight3D] = []
static var _flash_pool: Array[Node3D] = []
static var _busy_lights: Dictionary = {}
static var _busy_flashes: Dictionary = {}
static var _hitstop_active: bool = false
static var _hitstop_token: int = 0
static var _rng := RandomNumberGenerator.new()
static var _rng_ready: bool = false

## PERF: Shared resource caches. Meshes are cached once per geometry key and
## shared across every transient VFX spawn; emissive StandardMaterial3D instances
## are cached per (usage, element color) key. Steady-state per-shot allocation is
## zero after warm-up. NOTE: materials shared across concurrent instances mean the
## short alpha-fade tweens drive one shared material; for these sub-second effects
## the visual difference is negligible and each spawn resets the fade on acquire.
static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

## PERF: Hard cap on simultaneously active transient VFX bursts (sparks, tracers,
## impact puffs, kill bursts). Spawns beyond the cap are dropped until an active
## burst frees its slot via tree_exited when its nodes are freed.
const MAX_ACTIVE_TRANSIENT_VFX_HIGH: int = 96
const MAX_ACTIVE_TRANSIENT_VFX_LOW: int = 48
static var _active_transient_vfx: int = 0


static func _ensure_rng() -> void:
	if not _rng_ready:
		_rng.randomize()
		_rng_ready = true


static func _get_box_mesh(cache_key: String, size: Vector3) -> BoxMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as BoxMesh
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_cylinder_mesh(cache_key: String, top_radius: float, bottom_radius: float, height: float, radial_segments: int) -> CylinderMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as CylinderMesh
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_sphere_mesh(cache_key: String, radius: float, height: float, radial_segments: int, rings: int) -> SphereMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as SphereMesh
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	mesh.rings = rings
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_torus_mesh(cache_key: String, inner_radius: float, outer_radius: float, rings: int, ring_segments: int) -> TorusMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as TorusMesh
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = rings
	mesh.ring_segments = ring_segments
	_mesh_cache[cache_key] = mesh
	return mesh


## Returns a cached unshaded emissive StandardMaterial3D, configuring it on every
## acquire so quality-preset switches at runtime are reflected immediately.
static func _get_emissive_material(
	cache_key: String,
	albedo: Color,
	emission: Color,
	emission_energy: float,
	alpha_transparent: bool = false
) -> StandardMaterial3D:
	if _mat_cache.has(cache_key):
		var mat := _mat_cache[cache_key] as StandardMaterial3D
		mat.albedo_color = albedo
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
		return mat
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha_transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = emission_energy
	_mat_cache[cache_key] = mat
	return mat


static func _transient_vfx_cap() -> int:
	return MAX_ACTIVE_TRANSIENT_VFX_HIGH if is_high_quality() else MAX_ACTIVE_TRANSIENT_VFX_LOW


static func _try_acquire_transient_slot() -> bool:
	if _active_transient_vfx >= _transient_vfx_cap():
		return false
	_active_transient_vfx += 1
	return true


static func _release_transient_slot() -> void:
	_active_transient_vfx = maxi(0, _active_transient_vfx - 1)


static func is_high_quality() -> bool:
	return CombatJuice.is_high_quality()


static func set_quality_preset(preset: String) -> void:
	CombatJuice.set_quality_preset(preset)
	if not is_high_quality():
		_trim_pools(MAX_POOLED_LIGHTS_LOW, MAX_POOLED_FLASHES_LOW)


static func element_name_from_index(element: int) -> String:
	if element >= 0 and element < ProceduralWeaponData.ELEMENT_NAMES.size():
		return ProceduralWeaponData.ELEMENT_NAMES[element]
	return "KINETIC"


static func get_element_color(element_name: String) -> Color:
	return ELEMENT_COLORS.get(element_name.to_upper(), ELEMENT_COLORS["KINETIC"])


static func clear_pools() -> void:
	for light in _light_pool:
		if is_instance_valid(light):
			light.queue_free()
	for flash in _flash_pool:
		if is_instance_valid(flash):
			flash.queue_free()
	_light_pool.clear()
	_flash_pool.clear()
	_busy_lights.clear()
	_busy_flashes.clear()


static func _trim_pools(max_lights: int, max_flashes: int) -> void:
	while _light_pool.size() > max_lights:
		var light := _light_pool.pop_back() as OmniLight3D
		if is_instance_valid(light):
			_busy_lights.erase(light.get_instance_id())
			light.queue_free()
	while _flash_pool.size() > max_flashes:
		var flash := _flash_pool.pop_back() as Node3D
		if is_instance_valid(flash):
			_busy_flashes.erase(flash.get_instance_id())
			flash.queue_free()


static func _acquire_muzzle_light(parent: Node3D) -> OmniLight3D:
	var cap := MAX_POOLED_LIGHTS_HIGH if is_high_quality() else MAX_POOLED_LIGHTS_LOW
	for i in range(_light_pool.size() - 1, -1, -1):
		var candidate := _light_pool[i]
		if not is_instance_valid(candidate):
			_light_pool.remove_at(i)
			continue
		var id := candidate.get_instance_id()
		if not _busy_lights.get(id, false):
			if candidate.get_parent() != parent:
				if candidate.get_parent() != null:
					candidate.get_parent().remove_child(candidate)
				parent.add_child(candidate)
			_busy_lights[id] = true
			return candidate
	if _light_pool.size() < cap:
		var light := OmniLight3D.new()
		light.name = "CombatVFXMuzzleLight"
		light.shadow_enabled = false
		parent.add_child(light)
		_light_pool.append(light)
		_busy_lights[light.get_instance_id()] = true
		return light
	# Recycle the oldest light if the pool is at capacity.
	var recycled := _light_pool[0]
	if is_instance_valid(recycled):
		if recycled.get_parent() != parent:
			if recycled.get_parent() != null:
				recycled.get_parent().remove_child(recycled)
			parent.add_child(recycled)
		_busy_lights[recycled.get_instance_id()] = true
		return recycled
	return null


static func _acquire_flash_mesh(parent: Node3D) -> Node3D:
	var cap := MAX_POOLED_FLASHES_HIGH if is_high_quality() else MAX_POOLED_FLASHES_LOW
	for i in range(_flash_pool.size() - 1, -1, -1):
		var candidate := _flash_pool[i]
		if not is_instance_valid(candidate):
			_flash_pool.remove_at(i)
			continue
		var id := candidate.get_instance_id()
		if not _busy_flashes.get(id, false):
			if candidate.get_parent() != parent:
				if candidate.get_parent() != null:
					candidate.get_parent().remove_child(candidate)
				parent.add_child(candidate)
			_busy_flashes[id] = true
			return candidate
	if _flash_pool.size() < cap:
		var root := _build_flash_mesh_node()
		parent.add_child(root)
		_flash_pool.append(root)
		_busy_flashes[root.get_instance_id()] = true
		return root
	var recycled := _flash_pool[0]
	if is_instance_valid(recycled):
		if recycled.get_parent() != parent:
			if recycled.get_parent() != null:
				recycled.get_parent().remove_child(recycled)
			parent.add_child(recycled)
		_busy_flashes[recycled.get_instance_id()] = true
		return recycled
	return null


static func _build_flash_mesh_node() -> Node3D:
	var root := Node3D.new()
	root.name = "CombatVFXMuzzleFlash"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 4.5
	mat.albedo_color = Color(1.0, 0.85, 0.45, 0.92)
	mat.emission = Color(1.0, 0.85, 0.45)

	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(0.08, 0.08, 0.24)
	core_mesh.material = mat
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.mesh = core_mesh
	root.add_child(core)

	var spike_a := MeshInstance3D.new()
	spike_a.name = "SpikeA"
	var s_mesh := BoxMesh.new()
	s_mesh.size = Vector3(0.28, 0.045, 0.045)
	s_mesh.material = mat
	spike_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spike_a.mesh = s_mesh
	root.add_child(spike_a)

	var spike_b := MeshInstance3D.new()
	spike_b.name = "SpikeB"
	spike_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spike_b.mesh = s_mesh
	spike_b.rotation.z = PI * 0.5
	root.add_child(spike_b)

	root.set_meta("flash_mat", mat)
	root.visible = false
	return root


static func _orient_node_along_dir(node: Node3D, dir: Vector3) -> void:
	var n_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(n_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	node.look_at(node.global_position + n_dir, up_ref)


## Spawns a brief shadowless OmniLight3D muzzle flash, stylized emissive flash star, and optional spark burst.
static func spawn_muzzle_flash(
	parent: Node3D,
	world_pos: Vector3,
	forward_dir: Vector3 = Vector3.FORWARD,
	element_name: String = "KINETIC",
	scale_mult: float = 1.0,
	duration: float = 0.055,
	spawn_sparks: bool = true
) -> OmniLight3D:
	if parent == null or not parent.is_inside_tree():
		return null
	_ensure_rng()
	var high_q := is_high_quality()
	var col := get_element_color(element_name)
	var eff_dur := maxf(duration, 0.03)

	var light := _acquire_muzzle_light(parent)
	if light != null and is_instance_valid(light):
		light.shadow_enabled = false
		light.light_color = col
		light.light_energy = (5.2 if high_q else 2.6) * clampf(scale_mult, 0.65, 1.8)
		light.omni_range = (7.2 if high_q else 4.0) * clampf(scale_mult, 0.7, 1.6)
		light.visible = true
		light.global_position = world_pos
		var light_id := light.get_instance_id()
		var light_ref: WeakRef = weakref(light)
		var ltw := light.create_tween()
		ltw.set_ignore_time_scale(true)
		ltw.tween_property(light, "light_energy", 0.0, eff_dur)
		ltw.tween_callback(func() -> void:
			_busy_lights[light_id] = false
			var l := light_ref.get_ref() as OmniLight3D
			if l != null and is_instance_valid(l):
				l.visible = false
				l.light_energy = 0.0
		)

	var flash := _acquire_flash_mesh(parent)
	if flash != null and is_instance_valid(flash):
		var mat := flash.get_meta("flash_mat") as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(col.r, col.g, col.b, 0.94)
			mat.emission = col
			mat.emission_energy_multiplier = 4.8 if high_q else 2.6
		flash.visible = true
		flash.global_position = world_pos
		_orient_node_along_dir(flash, forward_dir)
		flash.rotate_object_local(Vector3.FORWARD, _rng.randf_range(0.0, PI))
		var base_s := clampf(scale_mult, 0.6, 1.9) * _rng.randf_range(0.85, 1.2)
		flash.scale = Vector3.ONE * base_s
		var flash_id := flash.get_instance_id()
		var flash_ref: WeakRef = weakref(flash)
		var ftw := flash.create_tween()
		ftw.set_ignore_time_scale(true)
		ftw.set_parallel(true)
		ftw.tween_property(flash, "scale", Vector3.ONE * (base_s * 0.2), eff_dur)
		if mat != null:
			ftw.tween_property(mat, "albedo_color:a", 0.0, eff_dur)
		ftw.chain().tween_callback(func() -> void:
			_busy_flashes[flash_id] = false
			var f := flash_ref.get_ref() as Node3D
			if f != null and is_instance_valid(f):
				f.visible = false
		)

	if spawn_sparks:
		_spawn_muzzle_sparks(parent, world_pos, forward_dir, col, high_q)
	return light


static func _spawn_muzzle_sparks(parent: Node3D, world_pos: Vector3, forward_dir: Vector3, col: Color, high_q: bool) -> void:
	if not _try_acquire_transient_slot():
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.16
	p.amount = 10 if high_q else 4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	var n_dir := forward_dir.normalized() if forward_dir.length_squared() > 0.0001 else Vector3.FORWARD
	proc.direction = n_dir
	proc.spread = 32.0
	proc.initial_velocity_min = 4.5
	proc.initial_velocity_max = 10.5
	proc.gravity = Vector3(0.0, -4.0, 0.0)
	proc.scale_min = 0.35
	proc.scale_max = 0.85
	proc.color = col
	p.process_material = proc
	var elem_hex := col.to_html(false)
	var spark_mesh := _get_box_mesh("muzzle_spark_box_%s" % elem_hex, Vector3(0.03, 0.03, 0.11))
	spark_mesh.material = _get_emissive_material("muzzle_spark_%s" % elem_hex, col, col, 3.6 if high_q else 2.2)
	p.draw_pass_1 = spark_mesh
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.tree_exited.connect(_release_transient_slot)
	_auto_free(p, 0.32)


static func spawn_bullet_tracer(
	parent: Node3D,
	from_pos: Vector3,
	to_pos: Vector3,
	element_name: String = "KINETIC",
	duration: float = 0.075,
	thickness: float = 0.022
) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.25:
		return null
	if not _try_acquire_transient_slot():
		return null
	var high_q := is_high_quality()
	var col := get_element_color(element_name)
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# PERF: One cached unit cylinder shared by every tracer; per-tracer radius and
	# length are expressed via node scale so no mesh/material is allocated per shot.
	var r := maxf(thickness, 0.012)
	var segs := 6 if high_q else 4
	var cyl := _get_cylinder_mesh("tracer_cyl_%d" % segs, 0.65, 1.0, 1.0, segs)
	var mat := _get_emissive_material(
		"tracer_%s" % col.to_html(false),
		Color(col.r, col.g, col.b, 0.92), col, 4.2 if high_q else 2.4, true
	)
	mi.mesh = cyl
	mi.material_override = mat
	mi.scale = Vector3(r, dist, r)
	parent.add_child(mi)
	mi.global_position = (from_pos + to_pos) * 0.5
	_orient_node_along_dir(mi, to_pos - from_pos)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.12 * r, dist, 0.12 * r), duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	mi.tree_exited.connect(_release_transient_slot)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## Spawns crisp elemental hit sparks oriented away from the impact normal.
static func spawn_hit_sparks(
	parent: Node3D,
	world_pos: Vector3,
	normal: Vector3 = Vector3.UP,
	element_name: String = "KINETIC",
	is_crit: bool = false
) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if not _try_acquire_transient_slot():
		return null
	var high_q := is_high_quality()
	var col := Color(1.0, 0.84, 0.22) if is_crit else get_element_color(element_name)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.30 if is_crit else 0.24
	p.amount = (28 if is_crit else 18) if high_q else (10 if is_crit else 7)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	var n_dir := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	proc.direction = n_dir
	proc.spread = 65.0 if is_crit else 52.0
	proc.initial_velocity_min = 4.0
	proc.initial_velocity_max = 11.5 if is_crit else 8.2
	proc.gravity = Vector3(0.0, -11.5, 0.0)
	proc.scale_min = 0.55 if is_crit else 0.35
	proc.scale_max = 1.25 if is_crit else 0.85
	proc.color = col
	p.process_material = proc
	var elem_hex := col.to_html(false)
	var box_size := Vector3(0.055, 0.055, 0.14) if is_crit else Vector3(0.045, 0.045, 0.10)
	var mesh := _get_box_mesh("hit_spark_box_%s_%s" % [elem_hex, "crit" if is_crit else "norm"], box_size)
	mesh.material = _get_emissive_material(
		"hit_spark_%s_%s" % [elem_hex, "crit" if is_crit else "norm"],
		col, col, 4.2 if is_crit else 3.2
	)
	p.draw_pass_1 = mesh
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.tree_exited.connect(_release_transient_slot)
	_auto_free(p, 0.55)
	return p


## Spawns a brief stylized surface impact puff tinted lightly by the active element.
static func spawn_impact_puff(
	parent: Node3D,
	world_pos: Vector3,
	normal: Vector3 = Vector3.UP,
	element_name: String = "KINETIC"
) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if not _try_acquire_transient_slot():
		return null
	var high_q := is_high_quality()
	var elem_col := get_element_color(element_name)
	var puff_col := Color(0.76, 0.78, 0.82, 0.65).lerp(Color(elem_col.r, elem_col.g, elem_col.b, 0.72), 0.38)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.88
	p.lifetime = 0.38
	p.amount = 10 if high_q else 4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	var n_dir := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	proc.direction = n_dir
	proc.spread = 48.0
	proc.initial_velocity_min = 1.1
	proc.initial_velocity_max = 3.2
	proc.gravity = Vector3(0.0, 1.4, 0.0)
	proc.damping_min = 2.0
	proc.damping_max = 4.0
	proc.scale_min = 0.65
	proc.scale_max = 1.5
	proc.color = puff_col
	p.process_material = proc
	var sphere := _get_sphere_mesh(
		"puff_sphere_%d_%d" % [6 if high_q else 4, 4 if high_q else 3],
		0.085, 0.17, 6 if high_q else 4, 4 if high_q else 3
	)
	var mat := _get_emissive_material("puff_%s" % elem_col.to_html(false), puff_col, elem_col, 0.85, true)
	sphere.material = mat
	p.draw_pass_1 = sphere
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.tree_exited.connect(_release_transient_slot)
	_auto_free(p, 0.6)
	return p


## Spawns a dramatic elemental kill burst (GPU particles + shockwave ring + optional shadowless flash).
static func spawn_kill_burst(
	parent: Node3D,
	world_pos: Vector3,
	element_name: String = "KINETIC",
	is_boss: bool = false,
	radius: float = 1.0
) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if not _try_acquire_transient_slot():
		return null
	var high_q := is_high_quality()
	var col := get_element_color(element_name)
	var scale_f := clampf(radius, 0.7, 3.0) * (1.55 if is_boss else 1.0)

	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.96
	p.lifetime = 0.72 if is_boss else 0.50
	p.amount = (46 if is_boss else 28) if high_q else (16 if is_boss else 10)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 180.0
	proc.initial_velocity_min = 4.2 * scale_f
	proc.initial_velocity_max = 12.5 * scale_f
	proc.gravity = Vector3(0.0, -9.5, 0.0)
	proc.scale_min = 0.6
	proc.scale_max = 1.45 * (1.2 if is_boss else 1.0)
	proc.color = col
	p.process_material = proc
	var elem_hex := col.to_html(false)
	var chunk := _get_box_mesh(
		"kill_chunk_box_%s_%s" % [elem_hex, "boss" if is_boss else "norm"],
		Vector3(0.11, 0.11, 0.22) * (1.3 if is_boss else 1.0)
	)
	chunk.material = _get_emissive_material("kill_chunk_%s" % elem_hex, col, col, 4.4 if high_q else 2.5)
	p.draw_pass_1 = chunk
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.tree_exited.connect(_release_transient_slot)
	_auto_free(p, 1.05 if is_boss else 0.80)

	# Expanding elemental shockwave ring
	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus := _get_torus_mesh(
		"kill_ring_%d_%d" % [16 if high_q else 10, 8 if high_q else 6],
		0.55, 0.78, 16 if high_q else 10, 8 if high_q else 6
	)
	var rmat := _get_emissive_material(
		"kill_ring_%s" % elem_hex,
		Color(col.r, col.g, col.b, 0.90), col, 4.8 if high_q else 2.8, true
	)
	# PERF: The torus mesh is shared across all kill rings, so the per-element
	# material is applied via MeshInstance3D.material_override instead of
	# mutating the shared mesh's material.
	ring.mesh = torus
	ring.material_override = rmat
	parent.add_child(ring)
	ring.global_position = world_pos
	var ring_target := (4.8 if is_boss else 2.8) * scale_f
	var rtw := ring.create_tween()
	rtw.set_ignore_time_scale(true)
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector3(ring_target, ring_target * 0.4, ring_target), 0.34 if is_boss else 0.24)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.34 if is_boss else 0.24)
	rtw.chain().tween_callback(ring.queue_free)

	# Dynamic shadowless flash light on kill (high quality or boss kill)
	if high_q or is_boss:
		spawn_muzzle_flash(parent, world_pos, Vector3.UP, element_name, 1.55 if is_boss else 1.2, 0.14 if is_boss else 0.10, false)
	return p


## Ground-Slam impact: flat radial debris scatter + expanding flattened shockwave ring(s)
## + shadowless flash light. Transient-slot budget is respected (one slot for the scatter).
static func spawn_ground_slam_shockwave(
	parent: Node3D,
	world_pos: Vector3,
	radius: float = 6.5,
	element_name: String = "KINETIC"
) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if not _try_acquire_transient_slot():
		return null
	var high_q := is_high_quality()
	var col := get_element_color(element_name)
	var elem_hex := col.to_html(false)
	var scale_f := clampf(radius, 1.5, 12.0) / 6.5

	# Flat radial debris scatter (kill-burst-style chunks, flatter and wider)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.98
	p.lifetime = 0.55
	p.amount = 40 if high_q else 16
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 168.0
	proc.initial_velocity_min = 4.0 * scale_f
	proc.initial_velocity_max = 9.5 * scale_f
	proc.gravity = Vector3(0.0, -13.0, 0.0)
	proc.scale_min = 0.5
	proc.scale_max = 1.25
	proc.color = col
	p.process_material = proc
	var chunk := _get_box_mesh("slam_chunk_box_%s" % elem_hex, Vector3(0.16, 0.10, 0.30))
	chunk.material = _get_emissive_material("slam_chunk_%s" % elem_hex, col, col, 3.4 if high_q else 2.4)
	p.draw_pass_1 = chunk
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.tree_exited.connect(_release_transient_slot)
	_auto_free(p, 0.85)

	# Flattened expanding ground ring (shared cached torus mesh; per-element
	# material applied per-instance via material_override)
	var ring_mesh := _get_torus_mesh(
		"slam_ring_%d_%d" % [16 if high_q else 10, 8 if high_q else 6],
		0.84, 1.0, 16 if high_q else 10, 8 if high_q else 6
	)
	var rmat := _get_emissive_material(
		"slam_ring_%s" % elem_hex,
		Color(col.r, col.g, col.b, 0.92), col, 5.0 if high_q else 3.0, true
	)
	var ring_target := 4.6 * scale_f

	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.mesh = ring_mesh
	ring.material_override = rmat
	parent.add_child(ring)
	ring.global_position = world_pos + Vector3(0.0, 0.10, 0.0)
	ring.scale = Vector3(0.30, 0.06, 0.30)
	var rtw := ring.create_tween()
	rtw.set_ignore_time_scale(true)
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector3(ring_target, 0.05, ring_target), 0.40)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.40)
	rtw.chain().tween_callback(ring.queue_free)

	# Secondary delayed ring on high quality for extra punch
	if high_q:
		var ring2 := MeshInstance3D.new()
		ring2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring2.mesh = ring_mesh
		ring2.material_override = rmat
		parent.add_child(ring2)
		ring2.global_position = world_pos + Vector3(0.0, 0.05, 0.0)
		ring2.scale = Vector3(0.10, 0.05, 0.10)
		var r2tw := ring2.create_tween()
		r2tw.set_ignore_time_scale(true)
		r2tw.tween_interval(0.07)
		r2tw.tween_property(ring2, "scale", Vector3(ring_target * 0.72, 0.05, ring_target * 0.72), 0.44)
		r2tw.chain().tween_callback(ring2.queue_free)

	# Shadowless flash light at the impact point
	spawn_muzzle_flash(parent, world_pos + Vector3(0.0, 0.5, 0.0), Vector3.UP, element_name, 1.8, 0.14, false)
	return p


static func _auto_free(node: Node, delay: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tw := node.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay)
	tw.tween_callback(node.queue_free)


## Guarded, non-stacking micro-hitstop (~0.035s dip to 0.25).
## Never stacks, skips paused/overlay/cutscene states, and always restores Engine.time_scale to 1.0.
static func trigger_hitstop(tree: SceneTree, duration: float = 0.035, time_scale: float = 0.25) -> void:
	if tree == null or _hitstop_active or tree.paused:
		return
	var scene := tree.current_scene
	if scene != null and scene.has_method("is_overlay_open") and bool(scene.call("is_overlay_open")):
		restore_time_scale()
		return
	_hitstop_active = true
	_hitstop_token += 1
	var my_token := _hitstop_token
	Engine.time_scale = clampf(time_scale, 0.1, 1.0)
	var timer := tree.create_timer(clampf(duration, 0.015, 0.12), true, false, true)
	timer.timeout.connect(func() -> void:
		if my_token == _hitstop_token:
			_hitstop_active = false
			Engine.time_scale = 1.0
	)


static func restore_time_scale() -> void:
	_hitstop_token += 1
	_hitstop_active = false
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0
