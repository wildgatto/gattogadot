extends RefCounted
class_name StateBiomeScatterBuilder

## Biome-matched procedural foliage, rocks, GLB scatter batches, and wind-swaying
## MultiMesh clutter for state hubs.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const PlazaBuilder = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const FOLIAGE_WIND_SHADER: Shader = preload("res://shaders/foliage_wind.gdshader")

const CULL_SMALL_PROP: float = PlazaBuilder.CULL_DISTANCE_SMALL      # 110m High / ~66m laptop_low
const CULL_MEDIUM_PROP: float = PlazaBuilder.CULL_DISTANCE_MEDIUM    # 185m High / ~111m laptop_low
const CULL_LARGE_PROP: float = PlazaBuilder.CULL_DISTANCE_LARGE      # 340m High / ~204m laptop_low
const LAPTOP_LOW_DENSITY_SCALE: float = 0.55

static var laptop_low_mode: bool = false


static func set_laptop_low_mode(enabled: bool) -> void:
	laptop_low_mode = enabled


static func set_draw_distance_scale(scale_val: float) -> void:
	PlazaBuilder.set_draw_distance_scale(scale_val)


static func _apply_multimesh_culling(mmi: MultiMeshInstance3D, cull_distance: float, fade_margin: float = 15.0) -> void:
	if mmi == null or cull_distance <= 0.0:
		return
	var cull_scale := PlazaBuilder.get_draw_distance_scale()
	mmi.visibility_range_end = cull_distance * cull_scale
	mmi.visibility_range_end_margin = fade_margin * cull_scale
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


static func _disable_gi_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in node.get_children():
		_disable_gi_recursive(child)


static func make_grass_clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_count := 10
	for idx in range(blade_count):
		var ang := (TAU * float(idx)) / float(blade_count) + float(idx % 3) * 0.21
		var rad_off := 0.06 + float(idx % 3) * 0.07
		var ox := cos(ang) * rad_off
		var oz := sin(ang) * rad_off
		var w_base := 0.055
		var w_mid := 0.032
		var h := 0.42 + float(idx % 4) * 0.11
		var lean := 0.16 + float(idx % 3) * 0.06
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz
		var pz := dx

		var b0 := Vector3(ox - px * w_base, 0.0, oz - pz * w_base)
		var b1 := Vector3(ox + px * w_base, 0.0, oz + pz * w_base)
		var m0 := Vector3(ox - px * w_mid + dx * (lean * 0.42), h * 0.52, oz - pz * w_mid + dz * (lean * 0.42))
		var m1 := Vector3(ox + px * w_mid + dx * (lean * 0.42), h * 0.52, oz + pz * w_mid + dz * (lean * 0.42))
		var tip := Vector3(ox + dx * lean, h, oz + dz * lean)

		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)

		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)
		st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(m0)

		st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(m0)
		st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(m1)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


static func append_faceted_rock_lobe(st: SurfaceTool, offset: Vector3, radii: Vector3, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var rings := 4
	var segs := 6
	var ring_verts: Array = []
	for r in range(rings + 1):
		var v_t := float(r) / float(rings)
		var phi := v_t * PI
		var y_base := cos(phi)
		var ring_r := sin(phi)
		var row: Array[Vector3] = []
		for s in range(segs):
			var theta := (TAU * float(s)) / float(segs)
			var disp := 1.0
			if r > 0 and r < rings:
				disp = rng.randf_range(0.68, 1.24)
			var vx := cos(theta) * ring_r * radii.x * disp
			var vy := y_base * radii.y * rng.randf_range(0.84, 1.12)
			var vz := sin(theta) * ring_r * radii.z * disp
			row.append(offset + Vector3(vx, vy, vz))
		ring_verts.append(row)

	for r in range(rings):
		var row_a: Array = ring_verts[r]
		var row_b: Array = ring_verts[r + 1]
		for s in range(segs):
			var sn := (s + 1) % segs
			var a0: Vector3 = row_a[s]
			var a1: Vector3 = row_a[sn]
			var b0: Vector3 = row_b[s]
			var b1: Vector3 = row_b[sn]
			var n1 := (a1 - a0).cross(b0 - a0).normalized()
			if n1.length_squared() < 0.001:
				n1 = Vector3.UP
			st.set_normal(n1)
			st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a0)
			st.set_normal(n1)
			st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(a1)
			st.set_normal(n1)
			st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)

			var n2 := (a1 - b0).cross(b1 - b0).normalized()
			if n2.length_squared() < 0.001:
				n2 = Vector3.UP
			st.set_normal(n2)
			st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(a1)
			st.set_normal(n2)
			st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b1)
			st.set_normal(n2)
			st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b0)


static func create_angular_rock_cluster_mesh(rock_col: Color, seed_val: int = 77) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_faceted_rock_lobe(st, Vector3(0.0, 0.28, 0.0), Vector3(1.10, 0.85, 0.95), seed_val)
	append_faceted_rock_lobe(st, Vector3(0.75, 0.08, 0.42), Vector3(0.68, 0.56, 0.64), seed_val + 31)
	append_faceted_rock_lobe(st, Vector3(-0.66, 0.02, -0.35), Vector3(0.58, 0.48, 0.55), seed_val + 67)
	st.generate_tangents()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = rock_col.lightened(0.32)
	mat.albedo_texture = TerrainBuilder.TERRAIN_DIFF_TEX
	mat.normal_enabled = true
	mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	mat.normal_scale = 1.1
	mat.roughness_texture = TerrainBuilder.TERRAIN_ROUGH_TEX
	mat.roughness = 0.92
	mat.metallic = 0.04
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	mesh.surface_set_material(0, mat)
	return mesh


static func append_tapered_tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int = 7, flute_amp: float = 0.0, flute_freq: float = 5.0) -> void:
	var axis := p1 - p0
	var len_val := axis.length()
	if len_val < 0.001:
		return
	var up := axis / len_val
	var ref := Vector3.RIGHT if absf(up.x) < 0.85 else Vector3.FORWARD
	var tangent := up.cross(ref).normalized()
	var bitangent := up.cross(tangent).normalized()

	var bot_ring: Array[Vector3] = []
	var top_ring: Array[Vector3] = []
	for s in range(segs):
		var ang := (TAU * float(s)) / float(segs)
		var flute := 1.0 + flute_amp * sin(ang * flute_freq)
		var dir := tangent * cos(ang) + bitangent * sin(ang)
		bot_ring.append(p0 + dir * (r0 * flute))
		top_ring.append(p1 + dir * r1)

	for s in range(segs):
		var sn := (s + 1) % segs
		var b0 := bot_ring[s]
		var b1 := bot_ring[sn]
		var t0 := top_ring[s]
		var t1 := top_ring[sn]
		st.set_uv(Vector2(float(s) / float(segs), 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(float(s + 1) / float(segs), 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(float(s + 1) / float(segs), 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(float(s) / float(segs), 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(float(s + 1) / float(segs), 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(float(s) / float(segs), 0.0)); st.add_vertex(t0)


static func append_foliage_cluster(st: SurfaceTool, center: Vector3, radii: Vector3, seed_val: int, jagged: float = 0.25) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var rings := 3
	var segs := 8
	var rows: Array = []
	for r in range(rings + 1):
		var vt := float(r) / float(rings)
		var phi := vt * PI
		var yb := cos(phi)
		var rr := sin(phi)
		var row: Array[Vector3] = []
		for s in range(segs):
			var ang := (TAU * float(s)) / float(segs)
			var lobe := 1.0 + jagged * sin(ang * 4.0 + float(seed_val)) * rng.randf_range(0.75, 1.25)
			row.append(center + Vector3(cos(ang) * rr * radii.x * lobe, yb * radii.y, sin(ang) * rr * radii.z * lobe))
		rows.append(row)
	for r in range(rings):
		var ra: Array = rows[r]
		var rb: Array = rows[r + 1]
		var uv_ya := float(r) / float(rings)
		var uv_yb := float(r + 1) / float(rings)
		for s in range(segs):
			var sn := (s + 1) % segs
			st.set_uv(Vector2(0.0, uv_ya)); st.add_vertex(ra[s])
			st.set_uv(Vector2(1.0, uv_ya)); st.add_vertex(ra[sn])
			st.set_uv(Vector2(0.0, uv_yb)); st.add_vertex(rb[s])
			st.set_uv(Vector2(1.0, uv_ya)); st.add_vertex(ra[sn])
			st.set_uv(Vector2(1.0, uv_yb)); st.add_vertex(rb[sn])
			st.set_uv(Vector2(0.0, uv_yb)); st.add_vertex(rb[s])


static func append_pine_bough_tier(st: SurfaceTool, base_pos: Vector3, bottom_r: float, height: float, offset_xz: Vector2, rot_y: float, segs: int = 9) -> void:
	var apex := base_pos + Vector3(offset_xz.x * 0.45, height, offset_xz.y * 0.45)
	var rim_pts: Array[Vector3] = []
	for s in range(segs):
		var ang := rot_y + (TAU * float(s)) / float(segs)
		var scallop := 1.0 + 0.24 * sin(ang * 5.0 + rot_y * 2.0)
		var droop := -0.22 * (1.0 if (s % 2 == 0) else -0.35)
		var r := bottom_r * scallop
		rim_pts.append(base_pos + Vector3(offset_xz.x + cos(ang) * r, droop, offset_xz.y + sin(ang) * r))
	for s in range(segs):
		var sn := (s + 1) % segs
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(rim_pts[s])
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(rim_pts[sn])
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(apex)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(rim_pts[sn])
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(rim_pts[s])
		st.set_uv(Vector2(0.5, 0.8)); st.add_vertex(base_pos + Vector3(offset_xz.x, height * 0.15, offset_xz.y))


static func make_foliage_wind_mat(base_col: Color, tip_col: Color, wind_spd: float, wind_str: float, backlight: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE_WIND_SHADER
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("tip_color", tip_col)
	mat.set_shader_parameter("wind_speed", wind_spd)
	mat.set_shader_parameter("wind_strength", wind_str)
	mat.set_shader_parameter("roughness_val", 0.84)
	mat.set_shader_parameter("backlight_color", Vector3(backlight.r, backlight.g, backlight.b))
	return mat


static func create_cypress_meshes() -> Dictionary:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_tapered_tube(trunk_st, Vector3(0.0, -0.3, 0.0), Vector3(0.08, 2.2, 0.04), 0.78, 0.36, 8, 0.30, 5.0)
	append_tapered_tube(trunk_st, Vector3(0.08, 2.15, 0.04), Vector3(-0.18, 4.6, 0.12), 0.36, 0.24, 7, 0.10, 4.0)
	append_tapered_tube(trunk_st, Vector3(-0.18, 4.5, 0.12), Vector3(0.05, 6.6, -0.05), 0.24, 0.12, 6, 0.0, 1.0)
	append_tapered_tube(trunk_st, Vector3(-0.10, 4.1, 0.08), Vector3(2.1, 5.4, 0.8), 0.16, 0.07, 6)
	append_tapered_tube(trunk_st, Vector3(-0.14, 4.3, 0.10), Vector3(-2.0, 5.5, -0.7), 0.16, 0.07, 6)
	append_tapered_tube(trunk_st, Vector3(0.0, 4.9, 0.0), Vector3(0.5, 6.2, -2.0), 0.14, 0.06, 6)
	append_tapered_tube(trunk_st, Vector3(0.0, 5.0, 0.0), Vector3(-0.6, 6.1, 2.1), 0.14, 0.06, 6)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, PlazaBuilder.make_bark_mat(Color(0.25, 0.20, 0.15)))

	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_foliage_cluster(crown_st, Vector3(0.0, 7.1, 0.0), Vector3(2.4, 1.05, 2.3), 101, 0.28)
	append_foliage_cluster(crown_st, Vector3(2.1, 5.8, 0.9), Vector3(1.85, 0.82, 1.75), 202, 0.30)
	append_foliage_cluster(crown_st, Vector3(-2.0, 5.9, -0.7), Vector3(1.9, 0.85, 1.75), 303, 0.26)
	append_foliage_cluster(crown_st, Vector3(0.5, 6.4, -2.0), Vector3(1.75, 0.78, 1.8), 404, 0.28)
	append_foliage_cluster(crown_st, Vector3(-0.6, 6.3, 2.1), Vector3(1.75, 0.80, 1.7), 505, 0.28)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()

	var moss_st := SurfaceTool.new()
	moss_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var moss_anchors: Array[Vector3] = [
		Vector3(2.4, 5.4, 0.9), Vector3(1.6, 5.5, 1.4), Vector3(2.6, 5.2, 0.2),
		Vector3(-2.2, 5.5, -0.8), Vector3(-1.5, 5.6, -1.3), Vector3(-2.5, 5.3, 0.1),
		Vector3(0.6, 6.0, -2.2), Vector3(-0.2, 6.1, -1.8), Vector3(-0.8, 5.9, 2.2),
		Vector3(0.4, 5.8, 2.0), Vector3(1.1, 6.3, -0.4), Vector3(-1.1, 6.4, 0.5),
	]
	for idx in range(moss_anchors.size()):
		var a: Vector3 = moss_anchors[idx]
		var mh := 1.45 + float(idx % 3) * 0.45
		var mw := 0.16
		var ang := float(idx) * 0.85
		var px := cos(ang) * mw
		var pz := sin(ang) * mw
		moss_st.set_uv(Vector2(0.0, 1.0)); moss_st.add_vertex(a + Vector3(-px, 0.0, -pz))
		moss_st.set_uv(Vector2(1.0, 1.0)); moss_st.add_vertex(a + Vector3(px, 0.0, pz))
		moss_st.set_uv(Vector2(0.5, 0.0)); moss_st.add_vertex(a + Vector3(0.0, -mh, 0.0))
	moss_st.generate_normals()
	var moss_mesh := moss_st.commit()

	return {"trunk": trunk_mesh, "crown": crown_mesh, "moss": moss_mesh}


static func create_multi_tier_pine_meshes() -> Dictionary:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_tapered_tube(trunk_st, Vector3(0.0, -0.3, 0.0), Vector3(0.06, 4.4, -0.04), 0.38, 0.20, 7, 0.12, 5.0)
	append_tapered_tube(trunk_st, Vector3(0.06, 4.35, -0.04), Vector3(0.0, 8.2, 0.0), 0.20, 0.06, 6)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, PlazaBuilder.make_bark_mat(Color(0.22, 0.14, 0.09)))

	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_pine_bough_tier(crown_st, Vector3(0.0, 2.5, 0.0), 2.35, 2.6, Vector2(0.14, -0.10), 0.15, 9)
	append_pine_bough_tier(crown_st, Vector3(0.0, 4.1, 0.0), 1.95, 2.4, Vector2(-0.16, 0.12), 1.05, 9)
	append_pine_bough_tier(crown_st, Vector3(0.0, 5.6, 0.0), 1.48, 2.1, Vector2(0.10, 0.14), 2.10, 8)
	append_pine_bough_tier(crown_st, Vector3(0.0, 7.0, 0.0), 0.96, 1.8, Vector2(-0.06, -0.08), 3.05, 7)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()
	return {"trunk": trunk_mesh, "crown": crown_mesh}


static func create_palm_meshes() -> Dictionary:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(0.0, -0.3, 0.0),
		Vector3(0.14, 1.2, 0.05),
		Vector3(0.40, 2.7, 0.12),
		Vector3(0.75, 4.2, 0.18),
		Vector3(1.06, 5.6, 0.16),
		Vector3(1.24, 6.9, 0.10),
	]
	var radii: Array[float] = [0.34, 0.28, 0.24, 0.21, 0.18, 0.15]
	for i in range(pts.size() - 1):
		append_tapered_tube(trunk_st, pts[i], pts[i + 1], radii[i], radii[i + 1], 7)
	trunk_st.generate_normals()
	var trunk_mesh := trunk_st.commit()
	trunk_mesh.surface_set_material(0, PlazaBuilder.make_bark_mat(Color(0.38, 0.28, 0.19)))

	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := pts[pts.size() - 1]
	var frond_count := 9
	for f in range(frond_count):
		var ang := (TAU * float(f)) / float(frond_count) + float(f % 2) * 0.18
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz
		var pz := dx
		var len_f := 2.6 + float(f % 3) * 0.35
		var lift := 0.72 if (f % 2 == 0) else 0.35
		var p0 := apex
		var p1 := apex + Vector3(dx * len_f * 0.45, lift, dz * len_f * 0.45)
		var p2 := apex + Vector3(dx * len_f, -0.45 + lift * 0.2, dz * len_f)
		var w0 := 0.18
		var w1 := 0.42
		crown_st.set_uv(Vector2(0.0, 1.0)); crown_st.add_vertex(p0 + Vector3(-px * w0, 0.0, -pz * w0))
		crown_st.set_uv(Vector2(1.0, 1.0)); crown_st.add_vertex(p0 + Vector3(px * w0, 0.0, pz * w0))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))

		crown_st.set_uv(Vector2(0.0, 1.0)); crown_st.add_vertex(p0 + Vector3(-px * w0, 0.0, -pz * w0))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))
		crown_st.set_uv(Vector2(0.0, 0.45)); crown_st.add_vertex(p1 + Vector3(-px * w1, 0.0, -pz * w1))

		crown_st.set_uv(Vector2(0.0, 0.45)); crown_st.add_vertex(p1 + Vector3(-px * w1, 0.0, -pz * w1))
		crown_st.set_uv(Vector2(1.0, 0.45)); crown_st.add_vertex(p1 + Vector3(px * w1, 0.0, pz * w1))
		crown_st.set_uv(Vector2(0.5, 0.0)); crown_st.add_vertex(p2)
	crown_st.generate_normals()
	var crown_mesh := crown_st.commit()
	return {"trunk": trunk_mesh, "crown": crown_mesh}


static func create_saguaro_meshes() -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_tapered_tube(st, Vector3(0.0, -0.3, 0.0), Vector3(0.0, 3.8, 0.0), 0.30, 0.27, 8, 0.14, 8.0)
	append_tapered_tube(st, Vector3(0.0, 3.8, 0.0), Vector3(0.0, 4.15, 0.0), 0.27, 0.08, 8)
	append_tapered_tube(st, Vector3(0.18, 1.8, 0.0), Vector3(0.75, 1.95, 0.0), 0.20, 0.18, 7, 0.10, 6.0)
	append_tapered_tube(st, Vector3(0.75, 1.90, 0.0), Vector3(0.82, 3.35, 0.0), 0.18, 0.14, 7, 0.10, 6.0)
	append_tapered_tube(st, Vector3(-0.18, 2.35, 0.05), Vector3(-0.68, 2.48, 0.05), 0.18, 0.16, 7, 0.10, 6.0)
	append_tapered_tube(st, Vector3(-0.68, 2.44, 0.05), Vector3(-0.74, 3.55, 0.05), 0.16, 0.12, 7, 0.10, 6.0)
	st.generate_normals()
	var c_mesh := st.commit()
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.20, 0.40, 0.18)
	cmat.roughness = 0.86
	cmat.normal_enabled = true
	cmat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	cmat.normal_scale = 0.45
	c_mesh.surface_set_material(0, cmat)

	var mesa_st := SurfaceTool.new()
	mesa_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_faceted_rock_lobe(mesa_st, Vector3(0.0, 1.6, 0.0), Vector3(1.5, 2.6, 1.3), 808)
	append_faceted_rock_lobe(mesa_st, Vector3(0.25, 3.8, -0.15), Vector3(0.95, 2.2, 0.88), 809)
	mesa_st.generate_tangents()
	var spire_mesh := mesa_st.commit()
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.68, 0.34, 0.21)
	smat.albedo_texture = TerrainBuilder.TERRAIN_DIFF_TEX
	smat.normal_enabled = true
	smat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	smat.normal_scale = 1.2
	smat.roughness_texture = TerrainBuilder.TERRAIN_ROUGH_TEX
	smat.roughness = 0.92
	smat.uv1_triplanar = true
	smat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	spire_mesh.surface_set_material(0, smat)

	return {"trunk": c_mesh, "crown": spire_mesh}


static func add_pine(parent: Node3D, pos: Vector3) -> void:
	if PlazaBuilder.min_distance_to_roads(Vector2(pos.x, pos.z)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
		return
	var gy := TerrainBuilder.sample_terrain_height(pos.x, pos.z) - TerrainBuilder.active_anchor_y
	var pine_glb := PlazaBuilder.try_spawn_world_glb(
		parent,
		["props_and_units/prop_pine_tree_stylized.glb", "props_and_units/prop_mountain_pine_tree.glb"],
		Vector3(pos.x, gy, pos.z),
		12.0,
		float(pos.x * 13.7 + pos.z * 7.3),
		true,
		false,
		CULL_MEDIUM_PROP,
		15.0,
		true,
		false
	)
	if pine_glb != null:
		return
	var pack := create_multi_tier_pine_meshes()
	var tree := Node3D.new()
	tree.position = Vector3(pos.x, gy, pos.z)
	var trunk := MeshInstance3D.new()
	trunk.mesh = pack["trunk"]
	tree.add_child(trunk)
	trunk.create_trimesh_collision()
	var crown := MeshInstance3D.new()
	crown.mesh = pack["crown"]
	crown.material_override = make_foliage_wind_mat(Color(0.08, 0.22, 0.12), Color(0.17, 0.35, 0.19), 1.15, 0.028, Color(0.16, 0.30, 0.14))
	tree.add_child(crown)
	parent.add_child(tree)


static func add_palm(parent: Node3D, pos: Vector3) -> void:
	if PlazaBuilder.min_distance_to_roads(Vector2(pos.x, pos.z)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
		return
	var gy := TerrainBuilder.sample_terrain_height(pos.x, pos.z) - TerrainBuilder.active_anchor_y
	var palm_glb := PlazaBuilder.try_spawn_world_glb(
		parent,
		["props_and_units/prop_palm_tree_stylized.glb", "props_and_units/prop_coastal_palm_tree.glb"],
		Vector3(pos.x, gy, pos.z),
		11.0,
		float(pos.x * 17.3 + pos.z * 11.1),
		true,
		false,
		CULL_MEDIUM_PROP,
		15.0,
		true,
		false
	)
	if palm_glb != null:
		return
	var pack := create_palm_meshes()
	var tree := Node3D.new()
	tree.position = Vector3(pos.x, gy, pos.z)
	var trunk := MeshInstance3D.new()
	trunk.mesh = pack["trunk"]
	tree.add_child(trunk)
	trunk.create_trimesh_collision()
	var crown := MeshInstance3D.new()
	crown.mesh = pack["crown"]
	crown.material_override = make_foliage_wind_mat(Color(0.14, 0.38, 0.15), Color(0.28, 0.56, 0.21), 1.55, 0.065, Color(0.28, 0.48, 0.16))
	tree.add_child(crown)
	parent.add_child(tree)


static func get_foliage_biome_mode(state_code: String, family: String) -> String:
	var sc := state_code.to_upper()
	if sc in ["LA", "MS", "AR"] or family == "bayou_swamp":
		return "swamp_bayou"
	if sc in ["FL", "HI", "CA", "AL", "SC", "GA"] or family in ["florida_bay", "california_coast", "hawaii_caldera"]:
		return "coastal_tropical"
	if sc in ["AZ", "NM", "NV", "UT", "TX"] or family in ["red_rock_canyon", "desert_neon"]:
		return "desert_southwest"
	if sc in ["CO", "WY", "MT", "ID", "WA", "OR", "AK"] or family in ["rockies_snow", "alaska_fjord", "pacific_nw"]:
		return "mountain_pnw"
	return "northeast_midwest_appalachian"


static func scatter_glb_batch(
	root: Node3D,
	rel_path: String,
	count: int,
	min_h: float,
	max_h: float,
	min_r: float,
	max_r: float,
	pick_spot: Callable,
	rng: RandomNumberGenerator,
	allow_shallow: bool = false,
	add_trimesh: bool = true,
	add_ladder_zone: bool = false,
	cull_distance: float = CULL_MEDIUM_PROP,
	fade_margin: float = 15.0,
	cast_shadows: bool = true,
	is_small_prop: bool = false
) -> int:
	var effective_count := count
	if laptop_low_mode and count > 0:
		effective_count = maxi(1, int(round(float(count) * LAPTOP_LOW_DENSITY_SCALE)))
	if effective_count <= 0 or PlazaBuilder.find_existing_world_glb([rel_path]).is_empty():
		return 0
	var allow_shadows := cast_shadows and not (laptop_low_mode and is_small_prop)
	var spawned := 0
	for _i in range(effective_count):
		var sp: Vector3 = pick_spot.call(min_r, max_r, allow_shallow, PlazaBuilder.ROAD_CLEARANCE_PROP)
		if sp == Vector3.INF:
			continue
		if PlazaBuilder.min_distance_to_roads(Vector2(sp.x, sp.z)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		var h := rng.randf_range(min_h, max_h)
		var yaw_deg := rng.randf() * 360.0
		var use_trimesh := add_trimesh and add_ladder_zone
		var node := PlazaBuilder.try_spawn_world_glb(
			root, [rel_path], sp, h, yaw_deg, use_trimesh, add_ladder_zone,
			cull_distance, fade_margin, allow_shadows, is_small_prop
		)
		if node != null:
			_disable_gi_recursive(node)
			if add_trimesh and not use_trimesh:
				var body := StaticBody3D.new()
				body.name = "ScatterBoxCollider"
				var cs := CollisionShape3D.new()
				var is_tree_or_pole := rel_path.contains("tree") or rel_path.contains("cactus") or rel_path.contains("tower") or rel_path.contains("pillar")
				if is_tree_or_pole:
					var cyl := CylinderShape3D.new()
					cyl.radius = clampf(h * 0.055, 0.35, 1.1)
					cyl.height = h * 0.85
					cs.shape = cyl
					cs.position = Vector3(0.0, cyl.height * 0.5, 0.0)
				else:
					var bounds := PlazaBuilder.compute_combined_aabb(node)
					var box := BoxShape3D.new()
					if bounds.size.length_squared() > 0.001:
						box.size = Vector3(
							clampf(bounds.size.x, 0.5, 14.0),
							clampf(bounds.size.y, 0.5, 18.0),
							clampf(bounds.size.z, 0.5, 14.0)
						)
						cs.position = bounds.position + bounds.size * 0.5
					else:
						box.size = Vector3(clampf(h * 0.9, 1.0, 7.5), h * 0.85, clampf(h * 0.9, 1.0, 7.5))
						cs.position = Vector3(0.0, box.size.y * 0.5, 0.0)
					cs.shape = box
				body.add_child(cs)
				node.add_child(body)
			spawned += 1
	return spawned


static func build_environmental_scatter(root: Node3D, hub_id: String, geo: Dictionary, grass_col: Color, rock_col: Color) -> void:
	var is_high := CombatJuice.is_high_quality()
	var rock_count := 165 if is_high else 40
	var grass_count := 1150 if is_high else 220
	var tree_count := 130 if is_high else 32
	var debris_count := 90 if is_high else 20

	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))
	var state_code := str(geo.get("state_code", "")).to_upper()
	var family := TerrainBuilder.get_state_terrain_family(hub_id)
	var foliage_mode := get_foliage_biome_mode(state_code, family)

	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash()

	var pick_spot := func(min_r: float, max_r: float, allow_shallow: bool = false, road_clear: float = PlazaBuilder.ROAD_CLEARANCE_PROP) -> Vector3:
		for _attempt in range(22):
			var angle := rng.randf() * TAU
			var radius := rng.randf_range(min_r, max_r)
			var wx := cos(angle) * radius
			var wz := sin(angle) * radius
			if not TerrainBuilder.is_clear_of_landmarks(wx, wz, geo, 15.0):
				continue
			if PlazaBuilder.min_distance_to_roads(Vector2(wx, wz)) < road_clear:
				continue
			var wy := TerrainBuilder.sample_terrain_height(wx, wz, hub_id) - TerrainBuilder.active_anchor_y
			var min_wl := water_level - 0.55 if allow_shallow else water_level + 0.08
			if has_water and wy < min_wl:
				continue
			return Vector3(wx, wy, wz)
		return Vector3.INF

	var boulder_max_h := 4.5 if foliage_mode in ["mountain_pnw", "desert_southwest"] else 4.0
	var boulder_glb_count := 0
	var boulder_rel := "props_and_units/prop_rocky_boulder_cluster.glb"
	if foliage_mode == "desert_southwest":
		if ResourceLoader.exists("res://packs/base_campaign/assets/models/props_and_units/prop_boulder_cluster_redrock.glb"):
			boulder_rel = "props_and_units/prop_boulder_cluster_redrock.glb"
	elif foliage_mode in ["swamp_bayou", "mountain_pnw", "northeast_midwest_appalachian"]:
		if ResourceLoader.exists("res://packs/base_campaign/assets/models/props_and_units/prop_boulder_cluster_mossy.glb"):
			boulder_rel = "props_and_units/prop_boulder_cluster_mossy.glb"
	if foliage_mode in ["swamp_bayou", "mountain_pnw", "northeast_midwest_appalachian", "desert_southwest"]:
		boulder_glb_count = scatter_glb_batch(
			root, boulder_rel,
			14 if is_high else 6, 2.5, boulder_max_h, 20.0, 210.0, pick_spot, rng,
			foliage_mode == "swamp_bayou", true, false,
			CULL_SMALL_PROP, 15.0, not laptop_low_mode, true
		)
	if boulder_glb_count == 0:
		var rock_mm := MultiMesh.new()
		rock_mm.transform_format = MultiMesh.TRANSFORM_3D
		rock_mm.instance_count = rock_count
		rock_mm.mesh = create_angular_rock_cluster_mesh(rock_col, hub_id.hash() + 17)

		for i in range(rock_count):
			var sp: Vector3 = pick_spot.call(19.0, 235.0, true, PlazaBuilder.ROAD_CLEARANCE_PROP)
			if sp == Vector3.INF:
				continue
			var s := rng.randf_range(0.55, 2.45)
			var tilt_x := rng.randf_range(-0.18, 0.18)
			var tilt_z := rng.randf_range(-0.18, 0.18)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, tilt_x).rotated(Vector3.FORWARD, tilt_z).scaled(Vector3(s * rng.randf_range(0.85, 1.35), s * rng.randf_range(0.65, 1.25), s * rng.randf_range(0.85, 1.35)))
			rock_mm.set_instance_transform(i, Transform3D(b, Vector3(sp.x, sp.y - 0.14 * s, sp.z)))

		var rock_mmi := MultiMeshInstance3D.new()
		rock_mmi.name = "ScatterRocks"
		rock_mmi.multimesh = rock_mm
		rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_multimesh_culling(rock_mmi, CULL_SMALL_PROP)
		root.add_child(rock_mmi)

	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.use_colors = true
	grass_mm.instance_count = grass_count
	grass_mm.mesh = make_grass_clump_mesh()

	var base_g := grass_col.darkened(0.25)
	var tip_g := grass_col.lightened(0.22)
	if foliage_mode == "desert_southwest":
		base_g = Color(0.28, 0.30, 0.14)
		tip_g = Color(0.46, 0.44, 0.22)
	elif foliage_mode == "swamp_bayou":
		base_g = Color(0.10, 0.24, 0.10)
		tip_g = Color(0.26, 0.44, 0.18)

	var grass_placed := 0
	for i in range(grass_count):
		var sp: Vector3 = pick_spot.call(16.5, 195.0, false, PlazaBuilder.ROAD_CLEARANCE_GRASS)
		if sp == Vector3.INF:
			continue
		var s := rng.randf_range(0.65, 1.55)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.3), s * rng.randf_range(0.75, 1.35), s * rng.randf_range(0.9, 1.3)))
		grass_mm.set_instance_transform(grass_placed, Transform3D(b, Vector3(sp.x, sp.y - 0.04, sp.z)))
		grass_mm.set_instance_color(grass_placed, Color(
			rng.randf_range(0.72, 1.24),
			rng.randf_range(0.80, 1.22),
			rng.randf_range(0.68, 1.10)
		))
		grass_placed += 1
	grass_mm.visible_instance_count = grass_placed

	var grass_mmi := MultiMeshInstance3D.new()
	grass_mmi.name = "ScatterShrubs"
	grass_mmi.multimesh = grass_mm
	grass_mmi.material_override = make_foliage_wind_mat(base_g, tip_g, 1.75, 0.075, tip_g)
	grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_multimesh_culling(grass_mmi, CULL_SMALL_PROP)
	root.add_child(grass_mmi)

	var tree_glb_rel := "props_and_units/prop_mountain_pine_tree.glb"
	var tree_min_h := 10.0
	var tree_max_h := 15.0
	match foliage_mode:
		"swamp_bayou":
			if ResourceLoader.exists("res://packs/base_campaign/assets/models/props_and_units/prop_cypress_swamp_tree.glb"):
				tree_glb_rel = "props_and_units/prop_cypress_swamp_tree.glb"
			else:
				tree_glb_rel = "props_and_units/prop_bayou_cypress_tree.glb"
			tree_min_h = 10.0
			tree_max_h = 14.0
		"coastal_tropical":
			if not PlazaBuilder.find_existing_world_glb(["props_and_units/prop_palm_tree_stylized.glb"]).is_empty():
				tree_glb_rel = "props_and_units/prop_palm_tree_stylized.glb"
			else:
				tree_glb_rel = "props_and_units/prop_coastal_palm_tree.glb"
			tree_min_h = 9.0
			tree_max_h = 13.0
		"northeast_midwest_appalachian":
			if ResourceLoader.exists("res://packs/base_campaign/assets/models/props_and_units/prop_deciduous_oak_tree.glb"):
				tree_glb_rel = "props_and_units/prop_deciduous_oak_tree.glb"
			elif not PlazaBuilder.find_existing_world_glb(["props_and_units/prop_pine_tree_stylized.glb"]).is_empty():
				tree_glb_rel = "props_and_units/prop_pine_tree_stylized.glb"
			else:
				tree_glb_rel = "props_and_units/prop_autumn_oak_tree.glb"
			tree_min_h = 9.0
			tree_max_h = 13.0
		"desert_southwest":
			if not PlazaBuilder.find_existing_world_glb(["props_and_units/prop_saguaro_cactus_stylized.glb"]).is_empty():
				tree_glb_rel = "props_and_units/prop_saguaro_cactus_stylized.glb"
			else:
				tree_glb_rel = "props_and_units/prop_desert_saguaro_cactus.glb"
			tree_min_h = 5.0
			tree_max_h = 8.0
		_:
			if not PlazaBuilder.find_existing_world_glb(["props_and_units/prop_pine_tree_stylized.glb"]).is_empty():
				tree_glb_rel = "props_and_units/prop_pine_tree_stylized.glb"
			else:
				tree_glb_rel = "props_and_units/prop_mountain_pine_tree.glb"
			tree_min_h = 10.0
			tree_max_h = 15.0

	var tree_glb_count := scatter_glb_batch(
		root, tree_glb_rel,
		22 if is_high else 10, tree_min_h, tree_max_h, 22.0, 195.0, pick_spot, rng,
		foliage_mode == "swamp_bayou", true, false,
		CULL_MEDIUM_PROP, 15.0, true, false
	)

	if foliage_mode in ["swamp_bayou", "mountain_pnw", "northeast_midwest_appalachian"]:
		scatter_glb_batch(
			root, "props_and_units/prop_mossy_fallen_log.glb",
			8 if is_high else 4, 1.8, 1.8, 22.0, 175.0, pick_spot, rng,
			foliage_mode == "swamp_bayou", true, false,
			CULL_SMALL_PROP, 15.0, not laptop_low_mode, true
		)
	if foliage_mode == "mountain_pnw" or state_code in ["HI", "WA", "OR", "AK"] or family == "hawaii_caldera":
		scatter_glb_batch(
			root, "props_and_units/prop_volcanic_basalt_pillars.glb",
			6 if is_high else 3, 3.5, 5.5, 26.0, 195.0, pick_spot, rng,
			false, true, false,
			CULL_MEDIUM_PROP, 15.0, true, false
		)
	var mesa_glb_count := 0
	if foliage_mode == "desert_southwest":
		mesa_glb_count = scatter_glb_batch(
			root, "props_and_units/prop_red_rock_mesa_arch.glb",
			5 if is_high else 2, 6.0, 9.0, 32.0, 200.0, pick_spot, rng,
			false, true, false,
			CULL_LARGE_PROP, 25.0, true, false
		)

	if tree_glb_count == 0 or (foliage_mode == "desert_southwest" and mesa_glb_count == 0):
		var trunk_mm := MultiMesh.new()
		trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
		trunk_mm.instance_count = tree_count

		var crown_mm := MultiMesh.new()
		crown_mm.transform_format = MultiMesh.TRANSFORM_3D
		crown_mm.use_colors = (foliage_mode != "desert_southwest")
		crown_mm.instance_count = tree_count

		var moss_mm: MultiMesh = null
		var tree_pack: Dictionary = {}
		var crown_wind_mat: ShaderMaterial = null
		var moss_wind_mat: ShaderMaterial = null

		match foliage_mode:
			"swamp_bayou":
				tree_pack = create_cypress_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = make_foliage_wind_mat(Color(0.11, 0.25, 0.12), Color(0.24, 0.42, 0.18), 1.1, 0.032, Color(0.22, 0.36, 0.14))
				moss_mm = MultiMesh.new()
				moss_mm.transform_format = MultiMesh.TRANSFORM_3D
				moss_mm.use_colors = true
				moss_mm.instance_count = tree_count
				moss_mm.mesh = tree_pack["moss"]
				moss_wind_mat = make_foliage_wind_mat(Color(0.38, 0.44, 0.32), Color(0.54, 0.60, 0.46), 0.95, 0.10, Color(0.45, 0.50, 0.38))
			"coastal_tropical":
				tree_pack = create_palm_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = make_foliage_wind_mat(Color(0.14, 0.38, 0.15), Color(0.28, 0.56, 0.21), 1.55, 0.065, Color(0.28, 0.48, 0.16))
			"desert_southwest":
				tree_pack = create_saguaro_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
			_:
				tree_pack = create_multi_tier_pine_meshes()
				trunk_mm.mesh = tree_pack["trunk"]
				crown_mm.mesh = tree_pack["crown"]
				crown_wind_mat = make_foliage_wind_mat(Color(0.08, 0.22, 0.12), Color(0.17, 0.35, 0.19), 1.15, 0.028, Color(0.16, 0.30, 0.14))

		var tree_placed := 0
		for i in range(tree_count):
			var sp: Vector3 = pick_spot.call(22.0, 220.0, foliage_mode == "swamp_bayou", PlazaBuilder.ROAD_CLEARANCE_PROP)
			if sp == Vector3.INF:
				continue
			var s := rng.randf_range(0.82, 1.52)
			var yaw := rng.randf() * TAU
			var lean_x := rng.randf_range(-0.07, 0.07)
			var lean_z := rng.randf_range(-0.07, 0.07)
			var tb := Basis().rotated(Vector3.UP, yaw).rotated(Vector3.RIGHT, lean_x).rotated(Vector3.FORWARD, lean_z).scaled(Vector3.ONE * s)
			var xf := Transform3D(tb, sp)
			trunk_mm.set_instance_transform(tree_placed, xf)

			if foliage_mode == "desert_southwest":
				var mesa_sp: Vector3 = pick_spot.call(26.0, 230.0, false, PlazaBuilder.ROAD_CLEARANCE_PROP)
				if mesa_sp == Vector3.INF:
					continue
				var ms := rng.randf_range(0.95, 2.35)
				var mb := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(ms, ms * rng.randf_range(0.85, 1.45), ms))
				crown_mm.set_instance_transform(tree_placed, Transform3D(mb, Vector3(mesa_sp.x, mesa_sp.y - 0.35, mesa_sp.z)))
			else:
				crown_mm.set_instance_transform(tree_placed, xf)
				crown_mm.set_instance_color(tree_placed, Color(
					rng.randf_range(0.82, 1.16),
					rng.randf_range(0.86, 1.18),
					rng.randf_range(0.80, 1.12)
				))
				if moss_mm != null:
					moss_mm.set_instance_transform(tree_placed, xf)
					moss_mm.set_instance_color(tree_placed, Color(
						rng.randf_range(0.85, 1.12),
						rng.randf_range(0.88, 1.12),
						rng.randf_range(0.82, 1.08)
					))
			tree_placed += 1
		trunk_mm.visible_instance_count = tree_placed
		crown_mm.visible_instance_count = tree_placed
		if moss_mm != null:
			moss_mm.visible_instance_count = tree_placed

		if tree_glb_count == 0:
			var trunk_mmi := MultiMeshInstance3D.new()
			trunk_mmi.name = "ScatterTreeTrunks"
			trunk_mmi.multimesh = trunk_mm
			trunk_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_apply_multimesh_culling(trunk_mmi, CULL_MEDIUM_PROP)
			root.add_child(trunk_mmi)

		if tree_glb_count == 0 or (foliage_mode == "desert_southwest" and mesa_glb_count == 0):
			var crown_mmi := MultiMeshInstance3D.new()
			crown_mmi.name = "ScatterTreeCrowns"
			crown_mmi.multimesh = crown_mm
			if crown_wind_mat != null:
				crown_mmi.material_override = crown_wind_mat
			crown_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_apply_multimesh_culling(crown_mmi, CULL_MEDIUM_PROP)
			root.add_child(crown_mmi)

		if moss_mm != null and tree_glb_count == 0:
			var moss_mmi := MultiMeshInstance3D.new()
			moss_mmi.name = "ScatterSpanishMoss"
			moss_mmi.multimesh = moss_mm
			moss_mmi.material_override = moss_wind_mat
			moss_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_apply_multimesh_culling(moss_mmi, CULL_MEDIUM_PROP)
			root.add_child(moss_mmi)

	var is_plains_midwest := state_code in ["KS", "NE", "IA", "IL", "IN", "OH", "MN", "ND", "SD", "OK", "TX", "MO", "WI"] or family in ["prairie_wind", "texas_plains"]
	var is_industrial := state_code in ["IL", "IN", "OH", "MI", "WI", "PA", "NY", "NJ", "MD"] or family == "great_lakes"
	var roadside_specs: Array[Dictionary] = [
		{"rel": "props_and_units/prop_shipping_container.glb", "h": 3.0, "n": (5 if is_industrial else 3) if is_high else 2, "cull": CULL_MEDIUM_PROP, "small": false},
		{"rel": "props_and_units/prop_rusted_pickup_truck.glb", "h": 2.2, "n": (4 if is_plains_midwest else 3) if is_high else 2, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_concrete_highway_barrier.glb", "h": 1.2, "n": 6 if is_high else 3, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_concrete_jersey_barrier.glb", "h": 1.15, "n": 6 if is_high else 3, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_highway_gantry_sign.glb", "h": 9.5, "n": 2 if is_high else 1, "cull": CULL_LARGE_PROP, "small": false},
		{"rel": "props_and_units/prop_power_pylon_tower.glb", "h": 18.5, "n": (4 if is_industrial or is_plains_midwest else 2) if is_high else 1, "cull": CULL_LARGE_PROP, "small": false},
		{"rel": "props_and_units/prop_solar_generator_trailer.glb", "h": 3.2, "n": 3 if is_high else 1, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_retro_highway_sign.glb", "h": 6.5, "n": (3 if is_plains_midwest or foliage_mode == "desert_southwest" else 2) if is_high else 1, "cull": CULL_MEDIUM_PROP, "small": false},
		{"rel": "props_and_units/prop_roadside_diner.glb", "h": 5.5, "n": 2 if is_plains_midwest or foliage_mode == "desert_southwest" else 1, "cull": CULL_LARGE_PROP, "small": false},
		{"rel": "props_and_units/prop_comms_relay_tower.glb", "h": 16.0, "n": 2 if is_high else 1, "cull": CULL_LARGE_PROP, "small": false},
		# Pack A — City street furniture (ResourceLoader.exists()-guarded inside scatter_glb_batch)
		{"rel": "props_and_units/prop_cyber_streetlight.glb", "h": 7.5, "n": 8 if is_high else 4, "cull": CULL_MEDIUM_PROP, "small": false},
		{"rel": "props_and_units/prop_traffic_signal.glb", "h": 6.2, "n": 4 if is_high else 2, "cull": CULL_MEDIUM_PROP, "small": false},
		{"rel": "props_and_units/prop_neon_billboard.glb", "h": 8.5, "n": 4 if is_high else 2, "cull": CULL_MEDIUM_PROP, "small": false},
		{"rel": "props_and_units/prop_vending_kiosk.glb", "h": 2.6, "n": 4 if is_high else 2, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_trash_dumpster.glb", "h": 1.7, "n": 5 if is_high else 2, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_fire_hydrant_bollard.glb", "h": 1.0, "n": 6 if is_high else 3, "cull": CULL_SMALL_PROP, "small": true},
		{"rel": "props_and_units/prop_bus_shelter.glb", "h": 3.2, "n": 3 if is_high else 1, "cull": CULL_MEDIUM_PROP, "small": false},
		# Pack L — Open-World Highway & Signal Landmarks (guarded by ResourceLoader.exists)
		{"rel": "props_and_units/prop_neon_sign_pylon.glb", "h": 9.0, "n": 2 if is_high else 1, "cull": CULL_LARGE_PROP, "small": false},
		{"rel": "props_and_units/prop_chainlink_security_gate.glb", "h": 3.6, "n": (3 if is_industrial else 2) if is_high else 1, "cull": CULL_SMALL_PROP, "small": true},
	]
	for rspec in roadside_specs:
		var h_val: float = float(rspec["h"])
		var cull_val: float = float(rspec.get("cull", CULL_MEDIUM_PROP))
		var is_small: bool = bool(rspec.get("small", false))
		var fade_val: float = 25.0 if cull_val >= CULL_LARGE_PROP else 15.0
		scatter_glb_batch(
			root, str(rspec["rel"]), int(rspec["n"]), h_val, h_val, 30.0, 170.0, pick_spot, rng,
			false, true, false, cull_val, fade_val, not (laptop_low_mode and is_small), is_small
		)

	# Pack L interactive landmarks: Gas Station Canopy (with explosive pump) & Pirate Radio Tower (claimable terminal)
	var gas_rel := "buildings/bldg_gas_station_canopy.glb"
	if ResourceLoader.exists(AssetResolver.MODELS_ROOT.path_join(gas_rel)):
		var gas_spot: Vector3 = pick_spot.call(38.0, 155.0, false, PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		if gas_spot != Vector3.INF:
			var gas_node := PlazaBuilder.try_spawn_world_glb(
				root, [gas_rel], gas_spot, 6.2, rng.randf() * 360.0, true, false,
				CULL_LARGE_PROP, 25.0, true, false
			)
			if gas_node != null:
				var barrel_script := load("res://core/world/explosive_barrel.gd") as Script
				if barrel_script != null:
					var pump := barrel_script.new() as Node3D
					if pump != null:
						pump.name = "ExplosiveFuelPump"
						pump.position = Vector3(1.8, 0.0, 0.0)
						gas_node.add_child(pump)

	var tower_rel := "props_and_units/prop_pirate_radio_tower.glb"
	if ResourceLoader.exists(AssetResolver.MODELS_ROOT.path_join(tower_rel)):
		var tower_spot: Vector3 = pick_spot.call(42.0, 165.0, false, PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		if tower_spot != Vector3.INF:
			var tower_node := PlazaBuilder.try_spawn_world_glb(
				root, [tower_rel], tower_spot, 16.5, rng.randf() * 360.0, true, false,
				CULL_LARGE_PROP, 25.0, true, false
			)
			if tower_node != null:
				var wip_script := load("res://core/world/world_interactive_prop.gd") as Script
				if wip_script != null and wip_script.has_method("create_pirate_radio_tower"):
					var radio_term := wip_script.call("create_pirate_radio_tower", Vector3(0.0, 0.0, 3.2), hub_id, hub_id.replace("_", " ").capitalize()) as Node3D
					if radio_term != null:
						radio_term.name = "PirateRadioClaimTerminal"
						radio_term.set_meta("pirate_radio_tower", true)
						tower_node.add_child(radio_term)

	var debris_mm := MultiMesh.new()
	debris_mm.transform_format = MultiMesh.TRANSFORM_3D
	debris_mm.instance_count = debris_count
	var debris_mesh := BoxMesh.new()
	debris_mesh.size = Vector3(1.15, 0.34, 0.68)
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.24, 0.26, 0.28)
	debris_mat.normal_enabled = true
	debris_mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
	debris_mat.normal_scale = 0.5
	debris_mat.roughness_texture = TerrainBuilder.TERRAIN_ROUGH_TEX
	debris_mat.roughness = 0.86
	debris_mat.metallic = 0.16
	debris_mesh.material = debris_mat
	debris_mm.mesh = debris_mesh

	var debris_placed := 0
	for i in range(debris_count):
		var sp: Vector3 = pick_spot.call(20.0, 185.0, false, PlazaBuilder.ROAD_CLEARANCE_PROP)
		if sp == Vector3.INF:
			continue
		var s := rng.randf_range(0.65, 1.45)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.14, 0.14)).scaled(Vector3(s, s, s))
		debris_mm.set_instance_transform(debris_placed, Transform3D(b, Vector3(sp.x, sp.y + 0.08 * s, sp.z)))
		debris_placed += 1
	debris_mm.visible_instance_count = debris_placed

	var debris_mmi := MultiMeshInstance3D.new()
	debris_mmi.name = "ScatterDebris"
	debris_mmi.multimesh = debris_mm
	debris_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_multimesh_culling(debris_mmi, CULL_SMALL_PROP)
	root.add_child(debris_mmi)
