extends RefCounted
class_name StateBiomeSetDressingBuilder

## State-specific biome horizon and coastal/mountain/urban set-dressing builders
## invoked by StateLandmarkAndPropBuilder.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const PlazaBuilder = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const ScatterBuilder = preload("res://core/world/builders/state_biome_scatter_builder.gd")
const BuildingBuilder = preload("res://core/world/builders/state_building_and_interior_builder.gd")


static func build_biome_set_dressing(root: Node3D, hub_id: String, family: String) -> void:
	match family:
		"florida_bay":
			_build_florida_coast(root, hub_id == "tampa_bay_node")
		"alaska_fjord":
			_build_alaska_fjord(root)
		"hawaii_caldera":
			_build_hawaii_caldera(root)
		"rockies_snow":
			_build_rockies(root)
		"pacific_nw":
			_build_pacific_nw(root)
		"red_rock_canyon", "desert_neon":
			_build_desert_canyon(root, family == "desert_neon")
		"california_coast":
			_build_california_coast(root)
		"great_lakes":
			_build_great_lakes_skyline(root)
		"texas_plains":
			_build_texas_plains(root)
		"bayou_swamp":
			_build_bayou_swamp(root)
		"prairie_wind":
			_build_prairie_wind(root)
		"new_england_lighthouse":
			_build_new_england_lighthouse(root)
		"new_england_coast", "atlantic_coast":
			_build_new_england_harbor(root)
		"appalachian_ridge":
			_build_appalachian_ridge(root)
		"piedmont_skyline":
			_build_capitol_plaza(root)
		"nyc_hero":
			pass
		_:
			_build_prairie_wind(root)


static func _build_florida_coast(root: Node3D, include_causeway: bool) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(0.0, -0.6, -55.0), Vector2(220.0, 140.0), Color(0.06, 0.72, 0.78, 0.82), "florida_bay")
	if include_causeway:
		var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.24, 0.27, 0.30), 0.65, 0.45)
		PlazaBuilder.add_mesh_box(root, Vector3(0.0, 1.8, -48.0), Vector3(84.0, 0.8, 7.0), steel_mat)
		for px in [-28.0, 0.0, 28.0]:
			BuildingBuilder.build_detailed_tower(root, Vector3(px, 0.0, -48.0), 2.2, 16.0, 2.2, Color(0.18, 0.90, 0.92))
	var palm_spots := [
		Vector3(-18.0, 0.0, -8.0), Vector3(-26.0, 0.0, -18.0),
		Vector3(19.0, 0.0, -10.0), Vector3(28.0, 0.0, -20.0),
		Vector3(-10.0, 0.0, -26.0), Vector3(12.0, 0.0, -28.0),
	]
	for p in palm_spots:
		ScatterBuilder.add_palm(root, p)


static func _build_rockies(root: Node3D) -> void:
	var peaks := [
		{"pos": Vector3(-55.0, 26.0, -68.0), "r": 26.0, "h": 58.0},
		{"pos": Vector3(-24.0, 32.0, -78.0), "r": 30.0, "h": 72.0},
		{"pos": Vector3(12.0, 28.0, -74.0), "r": 28.0, "h": 64.0},
		{"pos": Vector3(48.0, 22.0, -66.0), "r": 24.0, "h": 52.0},
		{"pos": Vector3(-68.0, 20.0, -34.0), "r": 22.0, "h": 46.0},
	]
	for pk in peaks:
		PlazaBuilder.add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.32, 0.36, 0.44), Color(0.92, 0.96, 1.0))
	var pine_spots := [
		Vector3(-16.0, 0.0, -18.0), Vector3(-22.0, 0.0, -28.0),
		Vector3(18.0, 0.0, -16.0), Vector3(26.0, 0.0, -24.0),
		Vector3(-12.0, 0.0, -38.0), Vector3(14.0, 0.0, -36.0),
	]
	for p in pine_spots:
		ScatterBuilder.add_pine(root, p)


static func _build_pacific_nw(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(-42.0, -0.5, -40.0), Vector2(120.0, 160.0), Color(0.14, 0.32, 0.40, 0.86), "pacific_nw")
	PlazaBuilder.add_mountain_peak(root, Vector3(46.0, 30.0, -82.0), 34.0, 74.0, Color(0.28, 0.32, 0.36), Color(0.90, 0.93, 0.96))
	for i in range(8):
		var angle := float(i) * 0.78
		var pos := Vector3(cos(angle) * 26.0 + 10.0, 0.0, sin(angle) * 22.0 - 24.0)
		ScatterBuilder.add_pine(root, pos)


static func _build_desert_canyon(root: Node3D, neon_strip: bool) -> void:
	var mesa_mesh := ScatterBuilder.create_angular_rock_cluster_mesh(Color(0.68, 0.34, 0.20), 404)
	var mesas := [
		{"pos": Vector3(-42.0, 4.0, -54.0), "scale": Vector3(12.0, 10.0, 9.0)},
		{"pos": Vector3(42.0, 5.0, -58.0), "scale": Vector3(14.0, 12.0, 10.0)},
		{"pos": Vector3(0.0, 6.0, -78.0), "scale": Vector3(22.0, 14.0, 11.0)},
	]
	for m in mesas:
		var mp: Vector3 = m["pos"]
		if PlazaBuilder.min_distance_to_roads(Vector2(mp.x, mp.z)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesa_mesh
		mi.position = mp
		mi.scale = m["scale"]
		root.add_child(mi)
		mi.create_trimesh_collision()
	if neon_strip:
		for nx in [-14.0, 14.0]:
			if PlazaBuilder.min_distance_to_roads(Vector2(nx, -24.0)) >= PlazaBuilder.ROAD_CLEARANCE_PROP:
				PlazaBuilder.add_emissive_pillar(root, Vector3(nx, 6.0, -24.0), Color(1.0, 0.16, 0.62))


static func _build_california_coast(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(-52.0, -0.8, -32.0), Vector2(120.0, 160.0), Color(0.08, 0.42, 0.68, 0.85), "california_coast")
	var bridge_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.76, 0.24, 0.16), 0.65, 0.44)
	PlazaBuilder.add_mesh_box(root, Vector3(-28.0, 6.0, -52.0), Vector3(68.0, 1.0, 6.0), bridge_mat)
	for px in [-42.0, -14.0]:
		BuildingBuilder.build_detailed_tower(root, Vector3(px, 0.0, -52.0), 2.4, 24.0, 2.4, Color(1.0, 0.42, 0.18))
	for p in [Vector3(16.0, 0.0, -16.0), Vector3(24.0, 0.0, -26.0)]:
		ScatterBuilder.add_palm(root, p)


static func _build_great_lakes_skyline(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(48.0, -0.5, -36.0), Vector2(120.0, 160.0), Color(0.16, 0.36, 0.56, 0.84), "great_lakes")
	var accents := [Color(0.20, 0.88, 1.0), Color(1.0, 0.62, 0.18), Color(0.20, 0.88, 1.0), Color(1.0, 0.24, 0.58), Color(0.20, 0.88, 1.0)]
	for i in range(5):
		var h := 24.0 + float((i * 11) % 24)
		var wx := -42.0 + float(i) * 18.0
		var wz := -82.0 - float((i % 2) * 14)
		var cxz := PlazaBuilder.push_clear_of_roads(Vector2(wx, wz), PlazaBuilder.ROAD_CLEARANCE_SKYSCRAPER)
		var wy := TerrainBuilder.sample_terrain_height(cxz.x, cxz.y) - TerrainBuilder.active_anchor_y
		BuildingBuilder.build_detailed_tower(root, Vector3(cxz.x, wy, cxz.y), 9.5, h, 9.5, accents[i], Color(0.09, 0.11, 0.15), true)


static func _build_texas_plains(root: Node3D) -> void:
	var mesa_mesh := ScatterBuilder.create_angular_rock_cluster_mesh(Color(0.56, 0.40, 0.26), 515)
	var ridge := MeshInstance3D.new()
	ridge.mesh = mesa_mesh
	ridge.position = Vector3(0.0, 2.0, -82.0)
	ridge.scale = Vector3(32.0, 8.0, 10.0)
	root.add_child(ridge)
	ridge.create_trimesh_collision()
	for rx in [-28.0, 28.0]:
		BuildingBuilder.build_detailed_tower(root, Vector3(rx, 0.0, -34.0), 2.6, 16.0, 2.6, Color(0.95, 0.55, 0.16))


static func _build_new_england_harbor(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(42.0, -0.5, -42.0), Vector2(120.0, 150.0), Color(0.12, 0.28, 0.42, 0.85), "new_england_coast")
	var brick_facade := PlazaBuilder.make_urban_facade_mat(Color(1.0, 0.72, 0.30), Color(0.32, 0.14, 0.11, 1.0), 7.0)
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.14, 0.15, 0.18), 0.7, 0.5)
	for bx in [-26.0, -8.0]:
		if PlazaBuilder.min_distance_to_roads(Vector2(bx, -56.0)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		PlazaBuilder.add_mesh_box(root, Vector3(bx, 6.0, -56.0), Vector3(14.0, 12.0, 10.0), brick_facade)
		PlazaBuilder.add_mesh_box(root, Vector3(bx, 12.4, -56.0), Vector3(14.8, 0.8, 10.8), steel_mat)


static func _build_capitol_plaza(root: Node3D) -> void:
	var stone_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.56, 0.56, 0.58), 0.84)
	BuildingBuilder.build_detailed_tower(root, Vector3(0.0, 0.0, -76.0), 5.2, 38.0, 5.2, Color(1.0, 0.76, 0.24), Color(0.24, 0.25, 0.28, 1.0), true)
	for cx in [-18.0, -9.0, 9.0, 18.0]:
		PlazaBuilder.add_mesh_box(root, Vector3(cx, 5.0, -56.0), Vector3(2.2, 11.0, 2.2), stone_mat)
		PlazaBuilder.add_emissive_box(root, Vector3(cx, 10.8, -56.0), Vector3(2.4, 0.35, 2.4), Color(1.0, 0.76, 0.24))


static func _build_alaska_fjord(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(0.0, -0.6, -54.0), Vector2(220.0, 150.0), Color(0.08, 0.34, 0.52, 0.88), "alaska_fjord")
	var glacier_peaks := [
		{"pos": Vector3(-52.0, 26.0, -72.0), "r": 28.0, "h": 62.0},
		{"pos": Vector3(0.0, 32.0, -82.0), "r": 32.0, "h": 76.0},
		{"pos": Vector3(52.0, 24.0, -68.0), "r": 26.0, "h": 58.0},
	]
	for pk in glacier_peaks:
		PlazaBuilder.add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.42, 0.62, 0.78), Color(0.94, 0.98, 1.0))
	for px in [-20.0, 20.0]:
		PlazaBuilder.add_emissive_pillar(root, Vector3(px, 18.0, -66.0), Color(0.22, 0.95, 0.62))


static func _build_hawaii_caldera(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(0.0, -0.8, -48.0), Vector2(240.0, 180.0), Color(0.06, 0.52, 0.76, 0.86), "hawaii_caldera")
	PlazaBuilder.add_mountain_peak(root, Vector3(0.0, 20.0, -66.0), 36.0, 44.0, Color(0.22, 0.18, 0.16), Color(0.96, 0.36, 0.10))
	PlazaBuilder.add_emissive_pillar(root, Vector3(0.0, 28.0, -66.0), Color(1.0, 0.38, 0.08))
	for p in [Vector3(-18.0, 0.0, -14.0), Vector3(18.0, 0.0, -14.0), Vector3(-24.0, 0.0, -24.0), Vector3(24.0, 0.0, -24.0)]:
		ScatterBuilder.add_palm(root, p)


static func _build_bayou_swamp(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(0.0, -0.45, -36.0), Vector2(200.0, 140.0), Color(0.14, 0.32, 0.22, 0.82), "bayou_swamp")
	var timber_mat := PlazaBuilder.make_bark_mat(Color(0.32, 0.22, 0.13))
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.16, 0.18, 0.20), 0.6, 0.5)
	for sx in [-22.0, 22.0]:
		var shack_xz := PlazaBuilder.push_clear_of_roads(Vector2(sx, -26.0), PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		var shack_y := TerrainBuilder.sample_terrain_height(shack_xz.x, shack_xz.y) - TerrainBuilder.active_anchor_y
		var shack_glb := PlazaBuilder.try_spawn_building_glb(
			root, ["buildings/bldg_bayou_stilt_shack.glb"], "residential", Vector3(shack_xz.x, maxf(shack_y, -0.6), shack_xz.y), 7.5, 18.0 if sx < 0.0 else -18.0, null, true, false
		)
		if shack_glb != null:
			continue
		PlazaBuilder.add_box(root, Vector3(sx, 2.2, -26.0), Vector3(9.0, 0.8, 7.0), Color(0.36, 0.24, 0.14), true)
		for lx in [-3.5, 3.5]:
			for lz in [-2.6, 2.6]:
				PlazaBuilder.add_mesh_box(root, Vector3(sx + lx, 0.6, -26.0 + lz), Vector3(0.55, 3.6, 0.55), timber_mat)
		PlazaBuilder.add_mesh_box(root, Vector3(sx, 4.0, -28.0), Vector3(6.2, 2.8, 3.6), steel_mat)
		PlazaBuilder.add_emissive_box(root, Vector3(sx + 3.2, 3.0, -23.0), Vector3(0.4, 0.5, 0.4), Color(1.0, 0.72, 0.22))


static func _build_prairie_wind(root: Node3D) -> void:
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.34, 0.37, 0.41), 0.72, 0.42)
	var concrete_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.32, 0.33, 0.34), 0.88)
	for sx in [-32.0, 32.0]:
		if PlazaBuilder.min_distance_to_roads(Vector2(sx, -54.0)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		PlazaBuilder.add_mesh_box(root, Vector3(sx, 5.5, -54.0), Vector3(5.2, 12.0, 5.2), concrete_mat)
		PlazaBuilder.add_mesh_box(root, Vector3(sx, 11.8, -54.0), Vector3(5.6, 0.8, 5.6), steel_mat)
	for tx in [-16.0, 16.0]:
		if PlazaBuilder.min_distance_to_roads(Vector2(tx, -62.0)) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		PlazaBuilder.add_mesh_box(root, Vector3(tx, 10.5, -62.0), Vector3(0.95, 22.0, 0.95), steel_mat)
		for b_rot in [0.0, 120.0, 240.0]:
			PlazaBuilder.add_mesh_box(root, Vector3(tx, 21.5, -61.0), Vector3(10.0, 0.55, 0.28), steel_mat, Vector3(0.0, 0.0, b_rot), false)


static func _build_new_england_lighthouse(root: Node3D) -> void:
	if not bool(TerrainBuilder.active_geo.get("has_water", false)):
		TerrainBuilder.add_water_plane(root, Vector3(44.0, -0.5, -44.0), Vector2(130.0, 150.0), Color(0.10, 0.28, 0.44, 0.86), "new_england_lighthouse")
	var lh_xz := PlazaBuilder.push_clear_of_roads(Vector2(24.0, -52.0), PlazaBuilder.ROAD_CLEARANCE_BUILDING)
	var lh_y := TerrainBuilder.sample_terrain_height(lh_xz.x, lh_xz.y) - TerrainBuilder.active_anchor_y
	var lh_glb := PlazaBuilder.try_spawn_building_glb(
		root, ["buildings/bldg_coastal_lighthouse.glb"], "tower", Vector3(lh_xz.x, lh_y, lh_xz.y), 18.0, -25.0, null, true, false
	)
	if lh_glb != null:
		return
	PlazaBuilder.add_mesh_box(root, Vector3(24.0, 6.5, -52.0), Vector3(4.5, 14.0, 4.5), PlazaBuilder.make_pbr_concrete_mat(Color(0.54, 0.55, 0.58), 0.88))
	PlazaBuilder.add_mesh_box(root, Vector3(24.0, 11.0, -52.0), Vector3(4.7, 3.0, 4.7), PlazaBuilder.make_weathered_steel_mat(Color(0.68, 0.16, 0.14), 0.3, 0.65), Vector3.ZERO, false)
	PlazaBuilder.add_emissive_box(root, Vector3(24.0, 14.8, -52.0), Vector3(2.4, 2.0, 2.4), Color(1.0, 0.92, 0.45))


static func _build_appalachian_ridge(root: Node3D) -> void:
	var ridges := [
		{"pos": Vector3(-48.0, 14.0, -64.0), "r": 26.0, "h": 34.0},
		{"pos": Vector3(0.0, 18.0, -72.0), "r": 32.0, "h": 42.0},
		{"pos": Vector3(48.0, 13.0, -62.0), "r": 24.0, "h": 32.0},
	]
	for rg in ridges:
		PlazaBuilder.add_mountain_peak(root, rg["pos"], float(rg["r"]), float(rg["h"]), Color(0.22, 0.36, 0.28), Color(0.32, 0.48, 0.36))
	for p in [Vector3(-18.0, 0.0, -20.0), Vector3(18.0, 0.0, -20.0), Vector3(-28.0, 0.0, -34.0), Vector3(28.0, 0.0, -34.0)]:
		ScatterBuilder.add_pine(root, p)
