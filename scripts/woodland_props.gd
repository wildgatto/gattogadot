extends Node3D

const FOLIAGE_SHADER := preload("res://shaders/foliage_wind.gdshader")

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4219
	_spawn_grass()
	_spawn_vine_leaves()
	_spawn_ferns()
	_spawn_brush_pile()
	_spawn_spanish_moss()
	_spawn_pollen_motes()


func _make_blade_mesh(width: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2-segment tapered blade anchored at y=0, tip at y=height
	var hw := width * 0.5
	var mw := width * 0.32
	var mid_y := height * 0.55

	# Lower quad
	st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(-hw, 0.0, 0.0))
	st.set_uv(Vector2(1, 1)); st.add_vertex(Vector3(hw, 0.0, 0.0))
	st.set_uv(Vector2(1, 0.45)); st.add_vertex(Vector3(mw, mid_y, 0.02))

	st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(-hw, 0.0, 0.0))
	st.set_uv(Vector2(1, 0.45)); st.add_vertex(Vector3(mw, mid_y, 0.02))
	st.set_uv(Vector2(0, 0.45)); st.add_vertex(Vector3(-mw, mid_y, 0.02))

	# Upper tip triangle
	st.set_uv(Vector2(0, 0.45)); st.add_vertex(Vector3(-mw, mid_y, 0.02))
	st.set_uv(Vector2(1, 0.45)); st.add_vertex(Vector3(mw, mid_y, 0.02))
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(Vector3(0.0, height, 0.06))

	st.generate_normals()
	return st.commit()


func _make_foliage_material(base: Color, tip: Color, wind_spd: float, wind_str: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE_SHADER
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("tip_color", tip)
	mat.set_shader_parameter("wind_speed", wind_spd)
	mat.set_shader_parameter("wind_strength", wind_str)
	return mat


func _spawn_grass() -> void:
	var count := 3800
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _make_blade_mesh(0.045, 0.19)
	mm.instance_count = count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GrassField"
	mmi.multimesh = mm
	mmi.material_override = _make_foliage_material(
		Color(0.14, 0.28, 0.09),
		Color(0.34, 0.50, 0.16),
		1.8,
		0.055
	)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 3:
		attempts += 1
		var x := _rng.randf_range(-9.5, 9.5)
		var z := _rng.randf_range(-17.0, 6.5)

		# Leave sparse bare dirt right under the main oak roots
		var dist_oak := Vector2(x + 1.7, z - 1.4).length()
		if dist_oak < 1.35 and _rng.randf() < 0.85:
			continue

		var scale_y := _rng.randf_range(0.65, 1.45)
		var scale_x := _rng.randf_range(0.8, 1.3)
		var yaw := _rng.randf_range(0.0, TAU)
		var tilt := _rng.randf_range(-0.2, 0.2)

		var basis := Basis.from_euler(Vector3(tilt, yaw, 0.0)).scaled(Vector3(scale_x, scale_y, 1.0))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, 0.0, z)))

		var tint := Color(
			_rng.randf_range(0.75, 1.15),
			_rng.randf_range(0.85, 1.2),
			_rng.randf_range(0.7, 1.05)
		)
		mm.set_instance_color(placed, tint)
		placed += 1

	mm.visible_instance_count = placed
	add_child(mmi)


func _spawn_vine_leaves() -> void:
	# Climbing heart-leaf vines on background trees (matches photo's pothos/philodendron vines)
	var tree_anchors: Array[Vector3] = [
		Vector3(-1.6, 0.5, -5.5),
		Vector3(1.5, 0.5, -4.8),
		Vector3(0.8, 0.5, -9.5),
		Vector3(0.2, 0.8, -6.8),
		Vector3(-0.6, 1.0, -8.2),
	]
	var leaves_per_tree := 95
	var total := tree_anchors.size() * leaves_per_tree

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _make_blade_mesh(0.22, 0.34)
	mm.instance_count = total

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ClimbingVines"
	mmi.multimesh = mm
	mmi.material_override = _make_foliage_material(
		Color(0.09, 0.22, 0.08),
		Color(0.20, 0.36, 0.14),
		1.2,
		0.035
	)

	var idx := 0
	for anchor in tree_anchors:
		for i in leaves_per_tree:
			var t := float(i) / float(leaves_per_tree)
			var angle := t * TAU * 4.5 + _rng.randf_range(-0.4, 0.4)
			var r := _rng.randf_range(0.28, 0.48)
			var pos := anchor + Vector3(cos(angle) * r, t * 7.2, sin(angle) * r)
			var basis := Basis.from_euler(Vector3(_rng.randf_range(0.5, 1.2), -angle + PI * 0.5, _rng.randf_range(-0.3, 0.3)))
			var s := _rng.randf_range(0.75, 1.35)
			mm.set_instance_transform(idx, Transform3D(basis.scaled(Vector3(s, s, s)), pos))
			mm.set_instance_color(idx, Color(_rng.randf_range(0.8, 1.1), _rng.randf_range(0.9, 1.15), _rng.randf_range(0.8, 1.0)))
			idx += 1

	add_child(mmi)


func _spawn_ferns() -> void:
	# Arching fern clusters along the left undergrowth
	var cluster_centers: Array[Vector3] = [
		Vector3(-3.3, 0.0, -1.8),
		Vector3(-3.8, 0.0, -3.2),
		Vector3(-2.9, 0.0, -5.0),
		Vector3(-2.6, 0.0, -7.2),
		Vector3(-4.2, 0.0, -0.4),
	]
	var fronds_per_cluster := 24
	var total := cluster_centers.size() * fronds_per_cluster

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _make_blade_mesh(0.24, 0.95)
	mm.instance_count = total

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FernUndergrowth"
	mmi.multimesh = mm
	mmi.material_override = _make_foliage_material(
		Color(0.12, 0.28, 0.09),
		Color(0.26, 0.45, 0.16),
		1.4,
		0.07
	)

	var idx := 0
	for center in cluster_centers:
		for i in fronds_per_cluster:
			var yaw := (float(i) / float(fronds_per_cluster)) * TAU + _rng.randf_range(-0.2, 0.2)
			var pitch := _rng.randf_range(0.45, 0.95)
			var offset := Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
			var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
			var s := _rng.randf_range(0.75, 1.3)
			mm.set_instance_transform(idx, Transform3D(basis.scaled(Vector3(s, s, s)), center + offset))
			mm.set_instance_color(idx, Color(_rng.randf_range(0.85, 1.1), 1.0, _rng.randf_range(0.8, 1.05)))
			idx += 1

	add_child(mmi)


func _spawn_brush_pile() -> void:
	# Tangled dead-branch pile on the right behind the cypress
	var count := 90
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.015
	cyl.bottom_radius = 0.032
	cyl.height = 1.8

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.18, 0.14)
	mat.roughness = 0.96

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cyl
	mm.instance_count = count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BrushPileBranches"
	mmi.multimesh = mm
	mmi.material_override = mat

	var pile_center := Vector3(3.3, 0.35, -1.6)
	for i in count:
		var offset := Vector3(
			_rng.randf_range(-1.2, 1.4),
			_rng.randf_range(-0.25, 0.65),
			_rng.randf_range(-1.4, 1.4)
		)
		var euler := Vector3(
			_rng.randf_range(0.6, 1.5),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(-0.5, 0.5)
		)
		var s := _rng.randf_range(0.6, 1.4)
		var basis := Basis.from_euler(euler).scaled(Vector3(1.0, s, 1.0))
		mm.set_instance_transform(i, Transform3D(basis, pile_center + offset))

	add_child(mmi)


func _spawn_spanish_moss() -> void:
	var count := 38
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _make_blade_mesh(0.14, 1.8)
	mm.instance_count = count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SpanishMossStrands"
	mmi.multimesh = mm
	mmi.material_override = _make_foliage_material(
		Color(0.46, 0.50, 0.39),
		Color(0.62, 0.66, 0.54),
		0.9,
		0.11
	)

	for i in count:
		var pos := Vector3(
			_rng.randf_range(-2.2, 2.5),
			_rng.randf_range(3.2, 5.2),
			_rng.randf_range(-8.0, 0.8)
		)
		# Hang downward (flip X by PI)
		var basis := Basis.from_euler(Vector3(PI, _rng.randf_range(0.0, TAU), 0.0))
		var s := _rng.randf_range(0.7, 1.4)
		mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3(s, s, s)), pos))
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0))

	add_child(mmi)


func _spawn_pollen_motes() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "PollenMotes"
	particles.amount = 140
	particles.lifetime = 8.0
	particles.preprocess = 4.0
	particles.visibility_aabb = AABB(Vector3(-8, 0, -14), Vector3(16, 6, 20))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(6.0, 2.5, 8.0)
	pmat.gravity = Vector3(0.03, 0.015, 0.02)
	pmat.initial_velocity_min = 0.05
	pmat.initial_velocity_max = 0.14
	pmat.scale_min = 0.6
	pmat.scale_max = 1.4
	particles.process_material = pmat

	var sphere := SphereMesh.new()
	sphere.radius = 0.012
	sphere.height = 0.024
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.96, 0.82, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere.material = mat
	particles.draw_pass_1 = sphere
	particles.position = Vector3(0.0, 1.8, -3.0)

	add_child(particles)
