extends RefCounted
class_name StateBuildingAndInteriorBuilder

## Climbable structures (watchtowers with radar terminals, container stacks,
## overpasses, rock outcrops), interactive surface props, biome buildings/towers,
## and enterable walk-in outposts / cave-vault entrances.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const PlazaBuilder = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const WorldProps = preload("res://core/world/world_interactive_prop.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const BuildingDoorTriggerScript = preload("res://core/world/building_door_trigger.gd")


static func add_climbable_ladder(parent: Node3D, base_pos: Vector3, height: float, facing_yaw: float, rail_col: Color = Color(0.76, 0.62, 0.18)) -> void:
	var ladder := Node3D.new()
	ladder.name = "ClimbableLadder"
	ladder.position = base_pos
	ladder.rotation.y = facing_yaw
	parent.add_child(ladder)

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = rail_col
	rail_mat.metallic = 0.65
	rail_mat.roughness = 0.40

	var rung_mat := StandardMaterial3D.new()
	rung_mat.albedo_color = Color(0.84, 0.86, 0.90)
	rung_mat.metallic = 0.75
	rung_mat.roughness = 0.35

	for sx in [-0.42, 0.42]:
		var rail := MeshInstance3D.new()
		var rmesh := BoxMesh.new()
		rmesh.size = Vector3(0.08, height + 0.35, 0.08)
		rmesh.material = rail_mat
		rail.mesh = rmesh
		rail.position = Vector3(sx, (height + 0.35) * 0.5, 0.0)
		ladder.add_child(rail)

	var rung_step := 0.42
	var num_rungs := maxi(int(floor(height / rung_step)), 2)
	for r in range(1, num_rungs + 1):
		var ry := float(r) * rung_step
		if ry > height + 0.15:
			break
		var rung := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(0.84, 0.06, 0.06)
		rbm.material = rung_mat
		rung.mesh = rbm
		rung.position = Vector3(0.0, ry, 0.02)
		ladder.add_child(rung)

	var area := Area3D.new()
	area.name = "LadderClimbArea"
	area.add_to_group("climbable_ladder")
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	var cs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(1.35, height + 0.75, 1.25)
	cs.shape = bshape
	cs.position = Vector3(0.0, (height + 0.55) * 0.5, 0.42)
	area.add_child(cs)
	ladder.add_child(area)


static func build_stacked_containers(parent: Node3D, hub_id: String, center_xz: Vector2, tiers: int, yaw: float, rng: RandomNumberGenerator) -> void:
	var ground_y := TerrainBuilder.sample_terrain_height(center_xz.x, center_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	var poi := Node3D.new()
	poi.name = "ClimbableContainerStack"
	poi.position = Vector3(center_xz.x, ground_y, center_xz.y)
	poi.rotation.y = yaw
	parent.add_child(poi)

	var palette: Array[Color] = [
		Color(0.22, 0.34, 0.46),
		Color(0.54, 0.26, 0.18),
		Color(0.26, 0.38, 0.28),
		Color(0.38, 0.32, 0.20),
	]
	var c_len := 6.4
	var c_h := 2.8
	var c_w := 2.7

	PlazaBuilder.add_solid_box(poi, Vector3(0.0, -1.2, 0.0), Vector3(c_len + 0.4, 2.4, c_w + 0.4), Color(0.20, 0.22, 0.24), Vector3.ZERO, 0.1, 0.9)

	for t in range(tiers):
		var col := palette[posmod(rng.randi() + t, palette.size())]
		var off_x := 0.0 if t == 0 else rng.randf_range(-0.6, 0.6)
		var off_z := 0.0 if t == 0 else rng.randf_range(-0.2, 0.2)
		var rot_y := 0.0 if t == 0 else rng.randf_range(-10.0, 10.0)
		var cy := float(t) * c_h + c_h * 0.5
		PlazaBuilder.add_solid_box(poi, Vector3(off_x, cy, off_z), Vector3(c_len, c_h, c_w), col, Vector3(0.0, rot_y, 0.0), 0.55, 0.52)

	PlazaBuilder.add_solid_box(poi, Vector3(-c_len * 0.5 - 2.3, c_h * 0.48, 0.0), Vector3(5.6, 0.28, 2.2), Color(0.28, 0.31, 0.35), Vector3(0.0, 0.0, 26.0), 0.65, 0.45)

	var total_h := float(tiers) * c_h
	add_climbable_ladder(poi, Vector3(1.2, 0.0, c_w * 0.5 + 0.16), total_h, 0.0)

	var crate := LootCrateScript.new()
	crate.position = Vector3(0.0, total_h, 0.0)
	poi.add_child(crate)


static func build_watchtower(parent: Node3D, hub_id: String, center_xz: Vector2, yaw: float, state_name: String) -> void:
	var ground_y := TerrainBuilder.sample_terrain_height(center_xz.x, center_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	var tower := Node3D.new()
	tower.name = "CommsWatchtower"
	tower.position = Vector3(center_xz.x, ground_y, center_xz.y)
	tower.rotation.y = yaw
	parent.add_child(tower)

	var deck_h := 8.8
	var half_w := 2.4
	var steel_col := Color(0.22, 0.25, 0.29)
	var deck_col := Color(0.18, 0.21, 0.25)

	PlazaBuilder.add_solid_box(tower, Vector3(0.0, -1.0, 0.0), Vector3(6.2, 2.0, 6.2), Color(0.22, 0.23, 0.25), Vector3.ZERO, 0.1, 0.9)
	for lx in [-half_w, half_w]:
		for lz in [-half_w, half_w]:
			PlazaBuilder.add_solid_box(tower, Vector3(lx, deck_h * 0.5 - 0.8, lz), Vector3(0.36, deck_h + 1.6, 0.36), steel_col, Vector3.ZERO, 0.75, 0.42)

	PlazaBuilder.add_solid_box(tower, Vector3(0.0, deck_h * 0.48, -half_w), Vector3(half_w * 2.0, 0.28, 0.28), steel_col, Vector3.ZERO, 0.75, 0.42)
	PlazaBuilder.add_solid_box(tower, Vector3(-half_w, deck_h * 0.48, 0.0), Vector3(0.28, 0.28, half_w * 2.0), steel_col, Vector3.ZERO, 0.75, 0.42)
	PlazaBuilder.add_solid_box(tower, Vector3(half_w, deck_h * 0.48, 0.0), Vector3(0.28, 0.28, half_w * 2.0), steel_col, Vector3.ZERO, 0.75, 0.42)

	PlazaBuilder.add_solid_box(tower, Vector3(0.0, deck_h, 0.0), Vector3(5.6, 0.34, 5.6), deck_col, Vector3.ZERO, 0.70, 0.45)

	PlazaBuilder.add_solid_box(tower, Vector3(0.0, deck_h + 0.65, -2.68), Vector3(5.4, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)
	PlazaBuilder.add_solid_box(tower, Vector3(-2.68, deck_h + 0.65, 0.0), Vector3(0.16, 1.0, 5.4), steel_col, Vector3.ZERO, 0.7, 0.45)
	PlazaBuilder.add_solid_box(tower, Vector3(2.68, deck_h + 0.65, 0.0), Vector3(0.16, 1.0, 5.4), steel_col, Vector3.ZERO, 0.7, 0.45)
	PlazaBuilder.add_solid_box(tower, Vector3(-1.75, deck_h + 0.65, 2.68), Vector3(1.8, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)
	PlazaBuilder.add_solid_box(tower, Vector3(1.75, deck_h + 0.65, 2.68), Vector3(1.8, 1.0, 0.16), steel_col, Vector3.ZERO, 0.7, 0.45)

	PlazaBuilder.add_solid_box(tower, Vector3(-2.1, deck_h + 2.8, -2.1), Vector3(0.22, 4.8, 0.22), Color(0.55, 0.60, 0.66), Vector3.ZERO, 0.8, 0.3)
	PlazaBuilder.add_emissive_pillar(tower, Vector3(-2.1, deck_h + 5.4, -2.1), Color(1.0, 0.62, 0.16))

	add_climbable_ladder(tower, Vector3(0.0, 0.0, 2.88), deck_h + 0.18, 0.0)

	var radar := WorldProps.create_radar_terminal(Vector3(0.0, deck_h + 0.17, -1.1), state_name)
	tower.add_child(radar)


static func build_stepped_rock_outcrop(parent: Node3D, hub_id: String, center_xz: Vector2, rock_col: Color, yaw: float, rng: RandomNumberGenerator) -> void:
	var ground_y := TerrainBuilder.sample_terrain_height(center_xz.x, center_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	var outcrop := Node3D.new()
	outcrop.name = "SteppedRockOutcrop"
	outcrop.position = Vector3(center_xz.x, ground_y, center_xz.y)
	outcrop.rotation.y = yaw
	parent.add_child(outcrop)

	var steps := [
		{"pos": Vector3(-3.8, 0.2, 1.8), "sz": Vector3(4.2, 2.6, 3.8)},
		{"pos": Vector3(-1.4, 1.4, 0.8), "sz": Vector3(4.0, 3.4, 3.6)},
		{"pos": Vector3(1.2, 2.6, -0.4), "sz": Vector3(4.4, 4.2, 4.0)},
		{"pos": Vector3(3.4, 3.8, -1.6), "sz": Vector3(5.2, 5.2, 4.6)},
	]
	for idx in range(steps.size()):
		var st: Dictionary = steps[idx]
		var tint := rock_col.lightened(float(idx) * 0.04)
		PlazaBuilder.add_solid_box(outcrop, st["pos"], st["sz"], tint, Vector3(0.0, rng.randf_range(-8.0, 8.0), 0.0), 0.04, 0.94)

	var top_pos: Vector3 = steps[steps.size() - 1]["pos"]
	var top_sz: Vector3 = steps[steps.size() - 1]["sz"]
	var crate := LootCrateScript.new()
	crate.position = Vector3(top_pos.x, top_pos.y + top_sz.y * 0.5, top_pos.z)
	outcrop.add_child(crate)


static func build_broken_overpass(parent: Node3D, hub_id: String, center_xz: Vector2, yaw: float) -> void:
	var ground_y := TerrainBuilder.sample_terrain_height(center_xz.x, center_xz.y, hub_id) - TerrainBuilder.active_anchor_y
	var overpass := Node3D.new()
	overpass.name = "BrokenHighwayOverpass"
	overpass.position = Vector3(center_xz.x, ground_y, center_xz.y)
	overpass.rotation.y = yaw
	parent.add_child(overpass)

	var concrete := Color(0.36, 0.37, 0.38)
	var barrier_col := Color(0.45, 0.46, 0.44)
	var deck_h := 5.6

	for px in [-7.5, 5.5]:
		PlazaBuilder.add_solid_box(overpass, Vector3(px, deck_h * 0.5 - 1.0, 0.0), Vector3(2.2, deck_h + 2.0, 4.6), concrete, Vector3.ZERO, 0.05, 0.90)

	PlazaBuilder.add_solid_box(overpass, Vector3(-1.0, deck_h, 0.0), Vector3(21.0, 0.9, 6.4), concrete, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)
	PlazaBuilder.add_solid_box(overpass, Vector3(-1.0, deck_h + 0.85, -2.9), Vector3(20.5, 0.9, 0.5), barrier_col, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)
	PlazaBuilder.add_solid_box(overpass, Vector3(-1.0, deck_h + 0.85, 2.9), Vector3(20.5, 0.9, 0.5), barrier_col, Vector3(0.0, 0.0, 2.0), 0.05, 0.88)

	PlazaBuilder.add_solid_box(overpass, Vector3(-13.8, deck_h * 0.46, 0.0), Vector3(11.5, 0.8, 5.8), concrete, Vector3(0.0, 0.0, 24.0), 0.05, 0.90)
	PlazaBuilder.add_solid_box(overpass, Vector3(10.8, 1.2, 1.1), Vector3(3.0, 2.8, 2.8), barrier_col, Vector3(4.0, 15.0, -3.0), 0.05, 0.92)
	PlazaBuilder.add_solid_box(overpass, Vector3(9.6, 2.8, -0.8), Vector3(2.8, 3.2, 2.6), concrete, Vector3(-5.0, -12.0, 4.0), 0.05, 0.92)


static func build_climbable_structures(root: Node3D, hub_id: String, geo: Dictionary, rock_col: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 4242
	var state_name := str(geo.get("state_code", hub_id))
	var state_code := state_name.to_upper()
	var family := TerrainBuilder.get_state_terrain_family(hub_id)
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))
	var is_plains_midwest := state_code in ["KS", "NE", "IA", "IL", "IN", "OH", "MN", "ND", "SD", "OK", "TX", "MO", "WI"] or family in ["prairie_wind", "texas_plains"]

	var poi_types: Array[String] = [
		"containers_2", "watchtower", "rock_outcrop", "containers_3",
		"overpass", "watchtower", "water_tower", "grain_silo" if is_plains_midwest else "rock_outcrop",
	]
	for i in range(poi_types.size()):
		var base_ang := (TAU * float(i)) / float(poi_types.size()) + rng.randf_range(-0.22, 0.22)
		var radius := rng.randf_range(44.0, 148.0)
		var candidate := Vector2(cos(base_ang) * radius, sin(base_ang) * radius)
		for _step in range(10):
			if TerrainBuilder.is_clear_of_landmarks(candidate.x, candidate.y, geo, 24.0) and PlazaBuilder.min_distance_to_roads(candidate) >= PlazaBuilder.ROAD_CLEARANCE_BUILDING:
				var wy := TerrainBuilder.sample_terrain_height(candidate.x, candidate.y, hub_id) - TerrainBuilder.active_anchor_y
				if not has_water or wy >= water_level + 0.35:
					break
			base_ang += 0.35
			radius = clampf(radius + 14.0, 38.0, 175.0)
			candidate = Vector2(cos(base_ang) * radius, sin(base_ang) * radius)
		candidate = PlazaBuilder.push_clear_of_roads(candidate, PlazaBuilder.ROAD_CLEARANCE_BUILDING)

		var yaw := rng.randf() * TAU
		var yaw_deg := rad_to_deg(yaw)
		var gy := TerrainBuilder.sample_terrain_height(candidate.x, candidate.y, hub_id) - TerrainBuilder.active_anchor_y
		var wpos := Vector3(candidate.x, gy, candidate.y)
		match poi_types[i]:
			"containers_2":
				build_stacked_containers(root, hub_id, candidate, 2, yaw, rng)
			"containers_3":
				build_stacked_containers(root, hub_id, candidate, 3, yaw, rng)
			"watchtower":
				var tower_glb := PlazaBuilder.try_spawn_building_glb(
					root, ["props_and_units/prop_steel_watchtower.glb"], "tower", wpos, 12.0, yaw_deg, rng, true, true
				)
				if tower_glb == null:
					build_watchtower(root, hub_id, candidate, yaw, state_name)
				else:
					var radar := WorldProps.create_radar_terminal(Vector3(0.0, 9.6, 0.0), state_name)
					tower_glb.add_child(radar)
			"water_tower":
				var wt_glb := PlazaBuilder.try_spawn_building_glb(
					root, ["buildings/bldg_water_tower.glb", "props_and_units/prop_water_tower.glb"], "tower", wpos, 15.0, yaw_deg, rng, true, true
				)
				if wt_glb == null:
					build_stacked_containers(root, hub_id, candidate, 2, yaw, rng)
			"grain_silo":
				var silo_glb := PlazaBuilder.try_spawn_building_glb(
					root, ["props_and_units/prop_corrugated_grain_silo.glb"], "industrial", wpos, 11.0, yaw_deg, rng, true, true
				)
				if silo_glb == null:
					build_stepped_rock_outcrop(root, hub_id, candidate, rock_col, yaw, rng)
			"rock_outcrop":
				build_stepped_rock_outcrop(root, hub_id, candidate, rock_col, yaw, rng)
			"overpass":
				build_broken_overpass(root, hub_id, candidate, yaw)

	if is_plains_midwest and not PlazaBuilder.find_existing_world_glb(["props_and_units/prop_corrugated_grain_silo.glb"]).is_empty():
		var sang := rng.randf() * TAU
		var srad := rng.randf_range(58.0, 145.0)
		var sc := PlazaBuilder.push_clear_of_roads(Vector2(cos(sang) * srad, sin(sang) * srad), PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		if TerrainBuilder.is_clear_of_landmarks(sc.x, sc.y, geo, 24.0):
			var sy := TerrainBuilder.sample_terrain_height(sc.x, sc.y, hub_id) - TerrainBuilder.active_anchor_y
			PlazaBuilder.try_spawn_building_glb(root, ["props_and_units/prop_corrugated_grain_silo.glb"], "industrial", Vector3(sc.x, sy, sc.y), 11.0, rng.randf() * 360.0, rng, true, true)


static func build_interactive_props(root: Node3D, hub_id: String, geo: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 90210
	var state_name := str(geo.get("state_code", hub_id))
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))

	var snap_ground := func(min_r: float, max_r: float) -> Vector3:
		for _try in range(18):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(min_r, max_r)
			var wx := cos(ang) * rad
			var wz := sin(ang) * rad
			if not TerrainBuilder.is_clear_of_landmarks(wx, wz, geo, 13.0):
				continue
			if PlazaBuilder.min_distance_to_roads(Vector2(wx, wz)) < PlazaBuilder.ROAD_CLEARANCE_PROP + 1.5:
				continue
			var wy := TerrainBuilder.sample_terrain_height(wx, wz, hub_id) - TerrainBuilder.active_anchor_y
			if has_water and wy < water_level + 0.1:
				continue
			return Vector3(wx, wy, wz)
		var fang := rng.randf() * TAU
		var frad := rng.randf_range(min_r, max_r)
		var fxz := PlazaBuilder.push_clear_of_roads(Vector2(cos(fang) * frad, sin(fang) * frad), PlazaBuilder.ROAD_CLEARANCE_PROP + 1.5)
		return Vector3(fxz.x, TerrainBuilder.sample_terrain_height(fxz.x, fxz.y, hub_id) - TerrainBuilder.active_anchor_y, fxz.y)

	var hub_station_pos := Vector3(-11.5, TerrainBuilder.sample_terrain_height(-11.5, -9.0, hub_id) - TerrainBuilder.active_anchor_y, -9.0)
	root.add_child(WorldProps.create_recharge_station(hub_station_pos))

	var hub_terminal_pos := Vector3(-9.5, TerrainBuilder.sample_terrain_height(-9.5, 8.5, hub_id) - TerrainBuilder.active_anchor_y, 8.5)
	var hub_term := WorldProps.create_data_terminal(hub_terminal_pos, state_name, 0)
	hub_term.rotation.y = deg_to_rad(135.0)
	root.add_child(hub_term)

	var hub_pad_pos := Vector3(13.5, TerrainBuilder.sample_terrain_height(13.5, -8.5, hub_id) - TerrainBuilder.active_anchor_y, -8.5)
	root.add_child(WorldProps.create_jump_pad(hub_pad_pos, 19.2))

	root.add_child(WorldProps.create_recharge_station(snap_ground.call(52.0, 135.0)))

	for p_idx in range(3):
		var base_p: Vector3 = snap_ground.call(22.0 if p_idx == 0 else 40.0, 145.0)
		root.add_child(WorldProps.create_barrel(base_p))
		var p2 := Vector3(base_p.x + 2.4, TerrainBuilder.sample_terrain_height(base_p.x + 2.4, base_p.z + 1.2, hub_id) - TerrainBuilder.active_anchor_y, base_p.z + 1.2)
		root.add_child(WorldProps.create_barrel(p2))

	for _j in range(3):
		root.add_child(WorldProps.create_jump_pad(snap_ground.call(36.0, 142.0), 19.2))

	for t_idx in range(1, 4):
		var dt := WorldProps.create_data_terminal(snap_ground.call(28.0, 150.0), state_name, t_idx + hub_id.length())
		dt.rotation.y = rng.randf() * TAU
		root.add_child(dt)

	for s_idx in range(5):
		var sp := WorldProps.create_salvage_pile(snap_ground.call(22.0, 155.0), s_idx + hub_id.length())
		sp.rotation.y = rng.randf() * TAU
		root.add_child(sp)

	for c_idx in range(2):
		var crate := LootCrateScript.new()
		crate.name = "WildernessLootCrate_%d" % c_idx
		crate.position = snap_ground.call(45.0, 165.0)
		crate.rotation.y = rng.randf() * TAU
		root.add_child(crate)


static func spawn_biome_buildings_and_outposts(root: Node3D, hub_id: String, geo: Dictionary, family: String) -> void:
	var state_code := str(geo.get("state_code", "")).to_upper()
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() + 7711
	var water_level := float(geo.get("water_level", -4.0))
	var has_water := bool(geo.get("has_water", false))

	var pick_bldg_pos := func(min_r: float, max_r: float, road_clearance: float = PlazaBuilder.ROAD_CLEARANCE_BUILDING) -> Vector3:
		for _attempt in range(24):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(min_r, max_r)
			var wx := cos(ang) * rad
			var wz := sin(ang) * rad
			if not TerrainBuilder.is_clear_of_landmarks(wx, wz, geo, 22.0):
				continue
			if PlazaBuilder.min_distance_to_roads(Vector2(wx, wz)) < road_clearance:
				continue
			var wy := TerrainBuilder.sample_terrain_height(wx, wz, hub_id) - TerrainBuilder.active_anchor_y
			if has_water and wy < water_level + 0.35:
				continue
			return Vector3(wx, wy, wz)
		return Vector3.INF

	# Bunkers anchored near approach zones (always GLB-backed & clear of roads)
	var bunker_spots: Array[Vector2] = [Vector2(-24.0, -24.0), Vector2(26.0, -22.0)]
	for idx in range(bunker_spots.size()):
		var bxz := PlazaBuilder.push_clear_of_roads(bunker_spots[idx], PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		if not TerrainBuilder.is_clear_of_landmarks(bxz.x, bxz.y, geo, 18.0):
			var alt: Vector3 = pick_bldg_pos.call(36.0, 92.0, PlazaBuilder.ROAD_CLEARANCE_BUILDING)
			if alt == Vector3.INF:
				continue
			bxz = Vector2(alt.x, alt.z)
		var by := TerrainBuilder.sample_terrain_height(bxz.x, bxz.y, hub_id) - TerrainBuilder.active_anchor_y
		var bunker_glb := PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_megacorp_bunker.glb"], "bunker", Vector3(bxz.x, by, bxz.y), 7.0, 180.0 + float(idx) * 35.0, rng, true, false)
		if bunker_glb != null:
			_attach_glb_building_doorway(bunker_glb, "Megacorp Bunker", "bunker", Color(1.0, 0.56, 0.18), hub_id, "enter_interior")

	if state_code in ["AZ", "NM", "NV", "UT", "TX", "OK", "KS", "NE", "SD", "ND"] or family in ["red_rock_canyon", "desert_neon", "texas_plains", "prairie_wind"]:
		var gp: Vector3 = pick_bldg_pos.call(34.0, 96.0)
		if gp != Vector3.INF:
			var gas_glb := PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_desert_gas_station.glb"], "commercial", gp, 6.8, rng.randf() * 360.0, rng, true, false)
			if gas_glb != null:
				_attach_glb_building_doorway(gas_glb, "Roadside Gas Station", "black_market_shop", Color(1.0, 0.72, 0.22), hub_id, "enter_interior")

	if state_code in ["CO", "WY", "MT", "ID", "WA", "OR", "AK", "WV", "VA", "NC", "TN", "KY", "VT", "NH", "ME", "PA"] or family in ["rockies_snow", "appalachian_ridge", "pacific_nw", "alaska_fjord"]:
		var cp: Vector3 = pick_bldg_pos.call(34.0, 96.0)
		if cp != Vector3.INF:
			var cabin_glb := PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_mountain_ranger_cabin.glb"], "residential", cp, 6.8, rng.randf() * 360.0, rng, true, false)
			if cabin_glb != null:
				_attach_glb_building_doorway(cabin_glb, "Ranger Cabin", "bunker", Color(0.24, 0.92, 1.0), hub_id, "enter_interior")

	if state_code in ["IL", "IN", "OH", "MI", "WI", "MN", "PA", "NY", "NJ", "MD", "MO", "IA", "AL"] or family == "great_lakes":
		var wp: Vector3 = pick_bldg_pos.call(42.0, 118.0)
		if wp != Vector3.INF:
			var wh_glb := PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_industrial_warehouse.glb"], "industrial", wp, 9.5, rng.randf() * 360.0, rng, true, false)
			if wh_glb != null:
				_attach_glb_building_doorway(wh_glb, "Industrial Warehouse", "black_market_shop", Color(1.0, 0.64, 0.18), hub_id, "enter_interior")

	if family != "great_lakes" and state_code in ["NY", "IL", "CA", "WA", "FL", "TX", "GA", "PA", "MA", "MI", "OH", "VA", "MD", "NC", "CO", "NV", "AZ"]:
		for si in range(3):
			var sp: Vector3 = pick_bldg_pos.call(68.0, 145.0, PlazaBuilder.ROAD_CLEARANCE_SKYSCRAPER)
			if sp != Vector3.INF:
				PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_megacorp_skyscraper.glb", "props/buildings/00_hero_skyscraper.glb"], "skyscraper", sp, rng.randf_range(26.0, 44.0), float(si) * 90.0, rng, true, false)

	if family != "new_england_lighthouse" and (state_code in ["FL", "CA", "ME", "MA", "RI", "CT", "NH", "NC", "SC", "GA", "OR", "WA", "HI", "AK", "MD", "VA", "NJ", "DE"] or family in ["florida_bay", "california_coast", "new_england_coast", "atlantic_coast"]):
		var lp: Vector3 = pick_bldg_pos.call(52.0, 128.0)
		if lp != Vector3.INF:
			PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_coastal_lighthouse.glb"], "civic", lp, 18.0, rng.randf() * 360.0, rng, true, false)

	# Expanded regional city building pool — every entry falls back cleanly to real pool GLBs
	var city_pool: Array[Dictionary] = [
		{"rel": "buildings/bldg_neon_diner.glb", "cat": "commercial", "h": 7.5, "n": 1, "name": "Neon Diner", "style": "diner_bar", "accent": Color(0.20, 0.92, 1.0), "action": "enter_interior"},
		{"rel": "buildings/bldg_corner_bodega.glb", "cat": "commercial", "h": 7.2, "n": 2, "name": "Corner Bodega", "style": "black_market_shop", "accent": Color(0.24, 0.96, 0.76), "action": "enter_interior"},
		{"rel": "buildings/bldg_suburban_rowhouse.glb", "cat": "residential", "h": 8.8, "n": 2, "name": "Rowhouse Safehouse", "style": "corp_office", "accent": Color(0.24, 0.88, 1.0), "action": "enter_interior"},
		{"rel": "buildings/bldg_motel_neon.glb", "cat": "commercial", "h": 8.4, "n": 1, "name": "Neon Motel", "style": "diner_bar", "accent": Color(1.0, 0.52, 0.24), "action": "enter_interior"},
		{"rel": "buildings/bldg_chop_shop_garage.glb", "cat": "industrial", "h": 8.2, "n": 1, "name": "Chop-Shop Garage", "style": "black_market_shop", "accent": Color(1.0, 0.72, 0.16), "action": "chop_shop"},
		{"rel": "buildings/bldg_megacorp_bank.glb", "cat": "skyscraper", "h": 16.0, "n": 1, "name": "Megacorp Bank", "style": "corp_office", "accent": Color(0.20, 0.90, 1.0), "action": "enter_interior"},
		{"rel": "buildings/bldg_water_tower.glb", "cat": "tower", "h": 15.0, "n": 1},
	]
	for spec in city_pool:
		var rel_path := str(spec["rel"])
		var cat := str(spec["cat"])
		for _i in range(int(spec["n"])):
			var req_c := PlazaBuilder.ROAD_CLEARANCE_SKYSCRAPER if cat == "skyscraper" else PlazaBuilder.ROAD_CLEARANCE_BUILDING
			var bp: Vector3 = pick_bldg_pos.call(38.0, 122.0, req_c)
			if bp != Vector3.INF:
				var spawned_bldg := PlazaBuilder.try_spawn_building_glb(root, [rel_path], cat, bp, float(spec["h"]), rng.randf() * 360.0, rng, true, false)
				if spawned_bldg != null and spec.has("name"):
					_attach_glb_building_doorway(
						spawned_bldg,
						str(spec["name"]),
						str(spec.get("style", "corp_office")),
						spec.get("accent", Color(0.20, 0.92, 1.0)) as Color,
						hub_id,
						str(spec.get("action", "enter_interior"))
					)

	# Heartland / rural farm silo barn pool
	var is_heartland := state_code in ["KS", "NE", "IA", "IL", "IN", "OH", "MN", "ND", "SD", "OK", "TX", "MO", "WI", "KY", "TN", "AR"] or family in ["prairie_wind", "texas_plains"]
	if is_heartland:
		for _bi in range(2):
			var fp: Vector3 = pick_bldg_pos.call(44.0, 130.0)
			if fp != Vector3.INF:
				PlazaBuilder.try_spawn_building_glb(root, ["buildings/bldg_farm_silo_barn.glb", "props_and_units/prop_corrugated_grain_silo.glb"], "industrial", fp, 11.5, rng.randf() * 360.0, rng, true, false)


static func _attach_glb_building_doorway(
	bldg: Node3D,
	display_name: String,
	interior_style: String,
	accent: Color,
	hub_id: String,
	action_kind: String
) -> void:
	if bldg == null:
		return
	var prompt := "[E] Enter %s" % display_name
	if action_kind == "chop_shop":
		prompt = "[E] Enter %s (Safehouse / Respray)" % display_name
	var bldg_ref: WeakRef = weakref(bldg)
	var interior_state := {"node": null}
	var callback := func(actor: Node) -> String:
		var host := bldg_ref.get_ref() as Node3D
		if host == null or not is_instance_valid(host):
			return ""
		var tree := host.get_tree()
		if tree == null:
			return ""
		if action_kind == "chop_shop":
			var sh := tree.get_first_node_in_group("safehouse_manager")
			if sh != null and sh.has_method("open_menu"):
				sh.call("open_menu")
				return "Opened %s terminal." % display_name
		var player := actor as Node3D
		if player == null:
			player = tree.get_first_node_in_group("player") as Node3D
		if player == null or not is_instance_valid(player) or not player.is_inside_tree():
			return ""
		var existing_interior: Node3D = interior_state["node"] as Node3D
		if existing_interior == null or not is_instance_valid(existing_interior):
			var eb_script := load("res://core/world/enterable_building.gd") as Script
			if eb_script == null:
				return ""
			var room := eb_script.new() as Node3D
			room.name = "Interior_%s" % display_name.replace(" ", "_").replace("-", "_")
			room.set("hub_id", hub_id)
			room.set("interior_style", interior_style)
			room.set("accent_color", accent)
			room.set("spawn_guards", interior_style in ["bunker", "corp_office"])
			room.set("attach_exterior_glb", false)
			room.set("attach_door_trigger", false)
			room.set("custom_display_name", display_name.to_upper())
			var scene_parent: Node = host.get_parent() if host.get_parent() != null else tree.current_scene
			if scene_parent == null:
				return ""
			scene_parent.add_child(room)
			room.global_position = Vector3(host.global_position.x, -180.0, host.global_position.z)
			var return_pos := host.to_global(Vector3(0.0, 1.05, BuildingDoorTriggerScript.compute_front_collider_z(host, 2.0) + 2.4))
			BuildingDoorTriggerScript.attach_doorway_and_trigger(
				room,
				"Street Exit",
				"[E] Exit %s" % display_name,
				Color(0.28, 1.0, 0.62),
				func(exit_actor: Node) -> String:
					var ep := exit_actor as Node3D
					if ep == null and bldg_ref.get_ref() is Node:
						var ht := (bldg_ref.get_ref() as Node).get_tree()
						if ht != null:
							ep = ht.get_first_node_in_group("player") as Node3D
					if ep != null and is_instance_valid(ep):
						ep.global_position = return_pos
						if ep is CharacterBody3D:
							(ep as CharacterBody3D).velocity = Vector3.ZERO
					return "Exited %s." % display_name,
				{
					"fallback_front_z": 4.2,
					"exact_trigger_z": 3.4,
					"trigger_radius": 3.4,
					"add_frame": false,
					"add_label": true,
					"label_y": 2.4,
					"node_name": "ExitBuildingDoorTrigger",
				}
			)
			interior_state["node"] = room
			existing_interior = room
		var spawn_in := existing_interior.to_global(Vector3(0.0, 1.05, 1.8))
		player.global_position = spawn_in
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "ENTERED %s" % display_name.to_upper(), 2.4)
		return "Entered %s." % display_name

	BuildingDoorTriggerScript.attach_doorway_and_trigger(
		bldg,
		display_name,
		prompt,
		accent,
		callback,
		{
			"fallback_front_z": 2.2,
			"trigger_offset": 1.4,
			"trigger_radius": 3.6,
			"frame_width": 2.9,
			"frame_height": 3.0,
			"label_y": 3.9,
			"add_frame": true,
			"add_label": true,
			"node_name": "BuildingDoorTrigger",
		}
	)


static func spawn_walk_in_outposts_and_cave(root: Node3D, hub_id: String, anchor_y: float, geo: Dictionary, family: String) -> void:
	var outpost_script := load("res://core/world/enterable_building.gd") as Script
	if outpost_script != null:
		var outpost_spots: Array[Dictionary] = [
			{"xz": Vector2(-24.0, 12.0), "yaw": 35.0, "accent": Color(0.18, 0.90, 1.0)},
			{"xz": Vector2(26.0, 14.0), "yaw": -40.0, "accent": Color(1.0, 0.62, 0.16)},
		]
		var styles: Array[String] = ["corp_office", "diner_bar", "bunker", "black_market_shop"]
		var base_style_idx := absi(hub_id.hash()) % styles.size()
		var outpost_count := 1 if family == "nyc_hero" else 2
		for oi in range(outpost_count):
			var sp: Dictionary = outpost_spots[oi]
			var oxz: Vector2 = PlazaBuilder.push_clear_of_roads(sp["xz"] as Vector2, PlazaBuilder.ROAD_CLEARANCE_BUILDING)
			if TerrainBuilder.is_clear_of_landmarks(oxz.x, oxz.y, geo, 14.0):
				var oy := TerrainBuilder.sample_terrain_height(oxz.x, oxz.y, hub_id) - anchor_y
				var building := outpost_script.new() as Node3D
				if building != null:
					building.name = "WalkInOutpost_%d" % oi
					building.set("hub_id", hub_id)
					building.set("interior_style", styles[(base_style_idx + oi) % styles.size()])
					building.set("accent_color", sp["accent"])
					building.position = Vector3(oxz.x, oy, oxz.y)
					building.rotation_degrees.y = float(sp["yaw"])
					root.add_child(building)

	var cave_script := load("res://core/world/cave_dungeon.gd") as Script
	if cave_script != null:
		var cxz := Vector2(28.0, -24.0)
		if not TerrainBuilder.is_clear_of_landmarks(cxz.x, cxz.y, geo, 12.0):
			cxz = Vector2(-32.0, -18.0)
		cxz = PlazaBuilder.push_clear_of_roads(cxz, PlazaBuilder.ROAD_CLEARANCE_BUILDING)
		var cy := TerrainBuilder.sample_terrain_height(cxz.x, cxz.y, hub_id) - anchor_y
		var cave := cave_script.new() as Node3D
		if cave != null:
			cave.name = "CaveEntrance_%s" % hub_id
			cave.set("hub_id", hub_id)
			cave.set("is_vault", family in ["nyc_hero", "great_lakes", "piedmont_skyline", "desert_neon", "texas_plains"])
			cave.position = Vector3(cxz.x, cy, cxz.y)
			cave.rotation_degrees.y = -32.0
			root.add_child(cave)


static func build_detailed_tower(parent: Node3D, pos: Vector3, width: float, height: float, depth: float, neon_col: Color, concrete_col: Color = Color(0.09, 0.11, 0.15), allow_skyscraper_glb: bool = false) -> void:
	var cat := "skyscraper" if (allow_skyscraper_glb or height >= 16.0 or width >= 4.5) else "tower"
	var preferred: Array[String] = []
	if cat == "skyscraper":
		preferred = ["buildings/bldg_megacorp_skyscraper.glb", "props/buildings/00_hero_skyscraper.glb"]
	else:
		preferred = ["props_and_units/prop_comms_relay_tower.glb", "props_and_units/prop_steel_watchtower.glb", "buildings/bldg_coastal_lighthouse.glb"]
	var target_h := clampf(height, 10.0, 46.0)
	var spawned_glb := PlazaBuilder.try_spawn_building_glb(parent, preferred, cat, pos, target_h, 0.0, null, true, false, 0.0, 15.0, true, true)
	if spawned_glb != null:
		# Subtle neon rooftop beacon accent matching district/landmark color
		var beacon := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.55, 0.55)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = neon_col
		bmat.emission_enabled = true
		bmat.emission = neon_col
		bmat.emission_energy_multiplier = 2.8
		bm.material = bmat
		beacon.mesh = bm
		beacon.position = Vector3(0.0, target_h + 0.35, 0.0)
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spawned_glb.add_child(beacon)
		return
	var tower := Node3D.new()
	tower.position = pos
	parent.add_child(tower)

	var base_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.22, 0.24, 0.26), 0.90)
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.12, 0.14, 0.17), 0.75, 0.44)
	var facade_mat := PlazaBuilder.make_megacorp_glass_facade_mat(neon_col, concrete_col, clampf(height * 0.35, 6.0, 18.0))
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = neon_col
	beacon_mat.emission_enabled = true
	beacon_mat.emission = neon_col
	beacon_mat.emission_energy_multiplier = 2.8

	var plinth_h := maxf(height * 0.14, 2.4)
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, plinth_h * 0.5 - 1.5, 0.0), Vector3(width + 1.8, plinth_h + 1.5, depth + 1.8), base_mat)

	var shaft_h := height * 0.78
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, plinth_h + shaft_h * 0.5 - 0.5, 0.0), Vector3(width, shaft_h, depth), facade_mat)

	var pilaster_w := clampf(width * 0.14, 0.28, 0.95)
	for sx in [-width * 0.5, width * 0.5]:
		for sz in [-depth * 0.5, depth * 0.5]:
			PlazaBuilder.add_mesh_box(tower, Vector3(sx, plinth_h + shaft_h * 0.5 - 0.5, sz), Vector3(pilaster_w, shaft_h + 0.6, pilaster_w), steel_mat, Vector3.ZERO, false)

	var band_y := plinth_h + shaft_h * 0.5
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, band_y, 0.0), Vector3(width + 0.45, 0.55, depth + 0.45), steel_mat, Vector3.ZERO, false)
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, plinth_h + shaft_h - 0.4, 0.0), Vector3(width + 0.6, 0.65, depth + 0.6), steel_mat, Vector3.ZERO, false)

	var crown_h := maxf(height * 0.16, 1.8)
	var crown_y := plinth_h + shaft_h + crown_h * 0.5 - 0.4
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, crown_y, 0.0), Vector3(width * 0.66, crown_h, depth * 0.66), steel_mat)
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, crown_y + crown_h * 0.42, 0.0), Vector3(width * 0.69, 0.28, depth * 0.69), beacon_mat, Vector3.ZERO, false)

	var mast_h := maxf(height * 0.18, 3.2)
	var roof_y := crown_y + crown_h * 0.5
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, roof_y + mast_h * 0.5, 0.0), Vector3(0.24, mast_h, 0.24), steel_mat, Vector3.ZERO, false)
	PlazaBuilder.add_mesh_box(tower, Vector3(width * 0.18, roof_y + mast_h * 0.35, -depth * 0.18), Vector3(0.16, mast_h * 0.7, 0.16), steel_mat, Vector3.ZERO, false)
	PlazaBuilder.add_mesh_box(tower, Vector3(0.0, roof_y + mast_h + 0.25, 0.0), Vector3(0.55, 0.55, 0.55), beacon_mat, Vector3.ZERO, false)


static func build_industrial_holo_wall(parent: Node3D, pos: Vector3, size: Vector3, accent_col: Color) -> void:
	var holo_glb := PlazaBuilder.try_spawn_building_glb(
		parent,
		["buildings/bldg_industrial_warehouse.glb", "buildings/bldg_megacorp_bunker.glb"],
		"industrial",
		pos,
		maxf(size.y, 7.5),
		0.0,
		null,
		true,
		false,
		0.0,
		15.0,
		true,
		true
	)
	if holo_glb != null:
		PlazaBuilder.add_emissive_box(holo_glb, Vector3(0.0, maxf(size.y, 7.5) + 0.25, 0.0), Vector3(minf(size.x * 0.72, 9.0), 0.26, 0.35), accent_col)
		return
	var panel := Node3D.new()
	panel.position = pos
	parent.add_child(panel)

	var concrete_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.20, 0.22, 0.24), 0.90)
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.12, 0.14, 0.16), 0.74, 0.46)
	var facade_mat := PlazaBuilder.make_urban_facade_mat(accent_col, Color(0.07, 0.09, 0.12, 1.0), 6.0)

	PlazaBuilder.add_mesh_box(panel, Vector3(0.0, -0.5, 0.0), Vector3(size.x + 1.4, 2.2, size.z + 1.2), concrete_mat)
	PlazaBuilder.add_mesh_box(panel, Vector3(0.0, size.y * 0.5, 0.0), size, steel_mat)
	for bx in [-size.x * 0.46, 0.0, size.x * 0.46]:
		PlazaBuilder.add_mesh_box(panel, Vector3(bx, size.y * 0.5, 0.0), Vector3(0.55, size.y + 0.6, size.z + 0.45), steel_mat, Vector3.ZERO, false)
	PlazaBuilder.add_mesh_box(panel, Vector3(0.0, size.y * 0.52, size.z * 0.5 + 0.06), Vector3(size.x * 0.84, size.y * 0.68, 0.16), facade_mat, Vector3.ZERO, false)
	PlazaBuilder.add_emissive_box(panel, Vector3(0.0, size.y + 0.25, 0.0), Vector3(size.x * 0.92, 0.26, 0.35), accent_col)
