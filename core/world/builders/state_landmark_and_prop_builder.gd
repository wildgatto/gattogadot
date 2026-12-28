extends RefCounted
class_name StateLandmarkAndPropBuilder

## Signature state landmarks, biome set-dressing, encounter props, scheme props,
## resource veins, harvester waves, plaques, side-mission terminals, and twists.

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const PlazaBuilder = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const ScatterBuilder = preload("res://core/world/builders/state_biome_scatter_builder.gd")
const BuildingBuilder = preload("res://core/world/builders/state_building_and_interior_builder.gd")
const SetDressingBuilder = preload("res://core/world/builders/state_biome_set_dressing_builder.gd")
const HackableTerminalScript = preload("res://core/world/hackable_terminal.gd")
const JumpPadScript = preload("res://core/world/jump_pad.gd")
const SupplyCacheScript = preload("res://core/world/supply_cache.gd")

## Props shorter than this (meters) do not cast shadows, matching the small-prop
## dressing rule used across the world builders.
const SMALL_PROP_SHADOW_MAX_HEIGHT: float = 1.5


static func scatter_encounter_props(root: Node3D, hub_id: String, anchor_y: float, geo: Dictionary) -> Dictionary:
	var placed: Array[Vector2] = []
	var terminals: Array[Node3D] = []
	var jump_pads: Array[Node3D] = []
	var caches: Array[Node3D] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hub_id.hash()) ^ 0x5EEDBEEF

	var has_water := bool(geo.get("has_water", false))
	var water_level := float(geo.get("water_level", -0.5))
	var min_radius := TerrainBuilder.PLATEAU_OUTER_RADIUS + 4.0
	var max_radius := 96.0

	var specs := [
		{"kind": "terminal", "count": rng.randi_range(2, 3), "script": HackableTerminalScript, "prefix": "HackableTerminal", "target": terminals},
		{"kind": "jump_pad", "count": rng.randi_range(2, 3), "script": JumpPadScript, "prefix": "JumpPad", "target": jump_pads},
		{"kind": "cache", "count": rng.randi_range(2, 3), "script": SupplyCacheScript, "prefix": "SupplyCache", "target": caches},
	]

	for spec in specs:
		var count: int = int(spec["count"])
		var prop_script: GDScript = spec["script"] as GDScript
		var prefix: String = str(spec["prefix"])
		var target_list: Array = spec["target"] as Array
		for i in range(count):
			var chosen := Vector2.ZERO
			var found := false
			for _attempt in range(36):
				var angle := rng.randf_range(0.0, TAU)
				var radius := rng.randf_range(min_radius, max_radius)
				var cand := Vector2(cos(angle) * radius, sin(angle) * radius)
				if PlazaBuilder.min_distance_to_roads(cand) < 12.0:
					continue
				var y_local := TerrainBuilder.sample_terrain_height(cand.x, cand.y, hub_id) - anchor_y
				if has_water and y_local < water_level + 0.35:
					continue
				var too_close := false
				for prev in placed:
					if prev.distance_to(cand) < 10.5:
						too_close = true
						break
				if not too_close:
					chosen = cand
					found = true
					break
			if not found:
				var fallback_angle := TAU * float(placed.size()) / 9.0
				chosen = Vector2(cos(fallback_angle) * (min_radius + 8.0), sin(fallback_angle) * (min_radius + 8.0))
			chosen = PlazaBuilder.push_clear_of_roads(chosen, 12.0)
			placed.append(chosen)
			var y_ground := TerrainBuilder.sample_terrain_height(chosen.x, chosen.y, hub_id) - anchor_y
			var node := prop_script.new() as Node3D
			node.name = "%s_%d" % [prefix, i]
			node.position = Vector3(chosen.x, y_ground, chosen.y)
			node.rotation.y = rng.randf_range(0.0, TAU)
			root.add_child(node)
			target_list.append(node)

	return {
		"terminals": terminals,
		"jump_pads": jump_pads,
		"supply_caches": caches,
	}


static func get_scheme_prop_type(hub_id: String, landmark_id: String = "") -> String:
	var sm_path := "res://packs/base_campaign/data/side_missions.json"
	if not FileAccess.file_exists(sm_path):
		return "energy_beam"
	var f := FileAccess.open(sm_path, FileAccess.READ)
	if f == null:
		return "energy_beam"
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return "energy_beam"
	var rid := USWorldMap.resolve_hub_id(hub_id)
	for entry in (parsed as Dictionary).get("side_missions", []):
		if entry is Dictionary:
			var ed := entry as Dictionary
			if not landmark_id.is_empty() and str(ed.get("landmark_id", "")) == landmark_id:
				return str(ed.get("scheme_prop_type", "energy_beam"))
			var ehid := str(ed.get("hub_id", ""))
			if landmark_id.is_empty() and (ehid == hub_id or ehid == rid):
				return str(ed.get("scheme_prop_type", "energy_beam"))
	return "energy_beam"


static func build_scheme_prop(parent: Node3D, hub_id: String, pos: Vector3, prop_type: String = "", landmark_id: String = "", mission_id: String = "") -> Node3D:
	var resolved_type := prop_type if not prop_type.is_empty() else get_scheme_prop_type(hub_id, landmark_id)
	var prop := Node3D.new()
	prop.name = "SchemeProp_%s" % (landmark_id if not landmark_id.is_empty() else hub_id)
	prop.position = pos
	prop.set_meta("scheme_prop_type", resolved_type)
	prop.set_meta("hub_id", hub_id)
	if not landmark_id.is_empty():
		prop.set_meta("landmark_id", landmark_id)
	if not mission_id.is_empty():
		prop.set_meta("mission_id", mission_id)
	prop.add_to_group("scheme_props")

	var col := Color(0.72, 0.20, 1.0)
	match resolved_type:
		"wormhole_portal":
			col = Color(0.65, 0.18, 1.0)
			var disc := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 4.2
			torus.outer_radius = 5.4
			var mat := StandardMaterial3D.new()
			mat.albedo_color = col
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 3.2
			torus.material = mat
			disc.mesh = torus
			disc.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			disc.position = Vector3(0.0, 6.2, 0.0)
			prop.add_child(disc)
		"ewaste_dump":
			col = Color(0.32, 1.0, 0.18)
			for i in range(3):
				PlazaBuilder.add_emissive_box(prop, Vector3(float(i - 1) * 2.8, 0.9, 2.2), Vector3(1.8, 1.6, 1.6), col)
		"laser_chisel":
			col = Color(1.0, 0.16, 0.22)
			PlazaBuilder.add_emissive_cylinder(prop, Vector3(0.0, 5.0, 3.0), 0.22, 10.0, col)
		"geyser_cap":
			col = Color(1.0, 0.56, 0.12)
			PlazaBuilder.add_emissive_cylinder(prop, Vector3(0.0, 2.2, 0.0), 1.4, 2.4, col)
		"heat_sink":
			col = Color(1.0, 0.38, 0.08)
			for i in range(3):
				PlazaBuilder.add_emissive_box(prop, Vector3(float(i - 1) * 1.4, 4.0, 0.0), Vector3(0.45, 7.5, 2.6), col)
		"rocket_thrusters":
			col = Color(1.0, 0.68, 0.14)
			for i in range(2):
				PlazaBuilder.add_emissive_cylinder(prop, Vector3((float(i) * 2.0 - 1.0) * 1.8, 1.8, 0.0), 0.85, 3.6, col)
		"sonic_ring":
			col = Color(0.16, 0.90, 1.0)
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 4.6
			torus.outer_radius = 5.1
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = col
			rmat.emission_enabled = true
			rmat.emission = col
			rmat.emission_energy_multiplier = 2.6
			torus.material = rmat
			ring.mesh = torus
			ring.position = Vector3(0.0, 4.5, 0.0)
			prop.add_child(ring)
		"tesla_coil":
			col = Color(0.32, 0.72, 1.0)
			PlazaBuilder.add_emissive_cylinder(prop, Vector3(0.0, 5.2, 0.0), 0.35, 9.5, col)
		"liquid_cooling":
			col = Color(0.12, 0.88, 0.96)
			for i in range(2):
				PlazaBuilder.add_emissive_cylinder(prop, Vector3((float(i) * 2.0 - 1.0) * 2.6, 2.4, 2.0), 0.55, 4.8, col)
		"plasma_reactor":
			col = Color(1.0, 0.82, 0.12)
			PlazaBuilder.add_emissive_cylinder(prop, Vector3(0.0, 3.2, 0.0), 1.8, 5.0, col)
		_:
			col = Color(1.0, 0.25, 0.78)
			PlazaBuilder.add_emissive_cylinder(prop, Vector3(0.0, 6.0, 0.0), 0.45, 12.0, col)

	parent.add_child(prop)
	return prop


static func destroy_scheme_prop(prop: Node3D) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	var parent := prop.get_parent() as Node3D
	if parent != null:
		var burst := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 2.6
		sph.height = 5.2
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.9, 0.35, 0.65)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.85, 0.25)
		mat.emission_energy_multiplier = 3.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sph.material = mat
		burst.mesh = sph
		burst.position = prop.position + Vector3(0.0, 3.0, 0.0)
		parent.add_child(burst)
		burst.queue_free()
	prop.visible = false
	prop.queue_free()


static func add_landmark_plaque(parent: Node3D, pos: Vector3, lm_id: String, lm_name: String) -> void:
	var plaque := Label3D.new()
	plaque.name = "LandmarkPlaque_%s" % lm_id
	plaque.text = "★ %s" % lm_name.to_upper()
	plaque.position = pos
	plaque.modulate = Color(1.0, 0.82, 0.28)
	plaque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plaque.font_size = 36
	parent.add_child(plaque)


static func spawn_side_mission_terminal(parent: Node3D, hub_id: String, pos: Vector3, lm_name: String) -> Node3D:
	var term := Node3D.new()
	term.name = "SideMissionTerminal_%s" % hub_id
	var ground_y := TerrainBuilder.sample_terrain_height(pos.x, pos.z, hub_id) - TerrainBuilder.active_anchor_y
	term.position = Vector3(pos.x, ground_y, pos.z)
	term.set_meta("side_mission_hub_id", hub_id)
	term.add_to_group("side_mission_terminals")

	PlazaBuilder.add_box(term, Vector3(0.0, 1.1, 0.0), Vector3(1.1, 2.2, 0.7), Color(0.22, 0.18, 0.12), true)
	var amber := Color(1.0, 0.68, 0.12)
	var glow := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(0.85, 0.9, 0.18)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = amber
	gmat.emission_enabled = true
	gmat.emission = amber
	gmat.emission_energy_multiplier = 2.8
	gbox.material = gmat
	glow.mesh = gbox
	glow.position = Vector3(0.0, 1.45, 0.36)
	term.add_child(glow)

	var lbl := Label3D.new()
	lbl.text = "[E] LANDMARK SIDE MISSION\n%s" % lm_name.to_upper()
	lbl.position = Vector3(0.0, 3.0, 0.0)
	lbl.modulate = amber
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24
	term.add_child(lbl)

	parent.add_child(term)
	return term


static func build_signature_landmark(root: Node3D, lm_type: String, pos: Vector3) -> void:
	var lm_xz := PlazaBuilder.push_clear_of_roads(Vector2(pos.x, pos.z), PlazaBuilder.ROAD_CLEARANCE_BUILDING)
	var lm_pos := Vector3(lm_xz.x, pos.y, lm_xz.y)
	if lm_xz != Vector2(pos.x, pos.z) and not TerrainBuilder.active_geo.is_empty():
		var ah := str(TerrainBuilder.active_geo.get("hub_id", ""))
		lm_pos.y = TerrainBuilder.sample_terrain_height(lm_xz.x, lm_xz.y, ah) - TerrainBuilder.active_anchor_y
	var node := Node3D.new()
	node.name = "SignatureLandmark_%s" % lm_type
	node.position = lm_pos
	root.add_child(node)

	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.14, 0.16, 0.19), 0.76, 0.44)
	var concrete_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.24, 0.25, 0.27), 0.90)
	var timber_mat := PlazaBuilder.make_bark_mat(Color(0.30, 0.20, 0.12))

	match lm_type:
		"riverboat_dock", "paddle_terminal":
			var rb_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_bayou_stilt_shack.glb", "buildings/bldg_industrial_warehouse.glb"], "residential", Vector3.ZERO, 10.5, 0.0, null, true, false)
			if rb_glb != null:
				PlazaBuilder.add_emissive_box(node, Vector3(0.6, 2.8, 4.6), Vector3(0.45, 0.55, 0.45), Color(1.0, 0.72, 0.22))
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 1.4, 0.0), Vector3(16.0, 0.55, 10.0), timber_mat)
			for px in [-7.0, -2.5, 2.5, 7.0]:
				for pz in [-4.2, 4.2]:
					PlazaBuilder.add_mesh_box(node, Vector3(px, -0.4, pz), Vector3(0.55, 4.2, 0.55), timber_mat)
			var shed_facade := PlazaBuilder.make_urban_facade_mat(Color(1.0, 0.68, 0.22), Color(0.10, 0.13, 0.15, 1.0), 6.0)
			PlazaBuilder.add_mesh_box(node, Vector3(-3.2, 3.6, -1.6), Vector3(7.6, 3.8, 5.2), shed_facade)
			PlazaBuilder.add_mesh_box(node, Vector3(-3.2, 5.7, -1.6), Vector3(8.4, 0.45, 5.8), steel_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(4.2, 2.1, 1.8), Vector3(6.8, 1.6, 3.6), steel_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(4.2, 3.6, 1.8), Vector3(4.6, 1.6, 2.8), shed_facade)
			for sx in [3.2, 5.2]:
				PlazaBuilder.add_mesh_box(node, Vector3(sx, 5.6, 1.8), Vector3(0.55, 3.6, 0.55), steel_mat)
			PlazaBuilder.add_emissive_box(node, Vector3(0.6, 2.8, 4.6), Vector3(0.45, 0.55, 0.45), Color(1.0, 0.72, 0.22))
			PlazaBuilder.add_emissive_box(node, Vector3(-6.8, 2.8, 4.6), Vector3(0.45, 0.55, 0.45), Color(0.22, 0.90, 0.82))
		"harbor_fort", "harbor_battery", "naval_drydock", "submarine_drydock", "ore_dock":
			var fort_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_megacorp_bunker.glb", "buildings/bldg_industrial_warehouse.glb"], "bunker", Vector3.ZERO, 12.0, 0.0, null, true, false)
			if fort_glb != null:
				PlazaBuilder.add_emissive_box(node, Vector3(0.0, 12.6, 0.0), Vector3(1.2, 0.5, 1.2), Color(1.0, 0.52, 0.14))
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 1.8, 0.0), Vector3(22.0, 5.2, 10.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 4.8, 0.0), Vector3(22.6, 0.7, 10.6), steel_mat)
			var dock_facade := PlazaBuilder.make_urban_facade_mat(Color(0.20, 0.88, 1.0), Color(0.09, 0.11, 0.14, 1.0), 8.0)
			PlazaBuilder.add_mesh_box(node, Vector3(-4.5, 6.8, -1.0), Vector3(8.0, 4.0, 6.0), dock_facade)
			for gx in [4.0, 9.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(gx, 9.0, 0.0), Vector3(1.1, 12.0, 1.1), steel_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(6.5, 14.8, 0.0), Vector3(8.5, 1.1, 1.6), steel_mat)
			PlazaBuilder.add_emissive_box(node, Vector3(6.5, 15.6, 0.0), Vector3(1.2, 0.5, 1.2), Color(1.0, 0.52, 0.14))
		"aero_hangar":
			var hangar_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_industrial_warehouse.glb"], "industrial", Vector3.ZERO, 13.5, 0.0, null, true, false)
			if hangar_glb != null:
				PlazaBuilder.add_emissive_box(node, Vector3(0.0, 13.8, 0.0), Vector3(6.0, 0.45, 0.45), Color(0.20, 0.90, 1.0))
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 0.2, 0.0), Vector3(24.0, 1.4, 18.0), concrete_mat)
			var h_facade := PlazaBuilder.make_urban_facade_mat(Color(0.22, 0.90, 1.0), Color(0.11, 0.13, 0.16, 1.0), 8.0)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 4.8, 0.0), Vector3(20.0, 8.2, 14.0), h_facade)
			for rx in [-8.0, 0.0, 8.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(rx, 5.2, 0.0), Vector3(0.9, 9.4, 14.8), steel_mat)
			PlazaBuilder.add_emissive_box(node, Vector3(0.0, 9.4, 7.2), Vector3(16.0, 0.45, 0.35), Color(0.20, 0.90, 1.0))
		"canyon_dam":
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 6.0, 0.0), Vector3(36.0, 14.0, 8.0), concrete_mat)
			for bx in [-13.0, -4.5, 4.5, 13.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(bx, 5.2, 4.2), Vector3(2.4, 12.0, 3.6), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 13.4, 0.0), Vector3(37.0, 1.2, 9.2), steel_mat)
			BuildingBuilder.build_detailed_tower(node, Vector3(0.0, 13.5, 0.0), 5.0, 7.5, 4.0, Color(0.20, 0.88, 1.0))
		"rocket_test_stand", "launch_pad":
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 1.2, 0.0), Vector3(11.0, 3.6, 11.0), concrete_mat)
			BuildingBuilder.build_detailed_tower(node, Vector3(-2.8, 2.5, 0.0), 3.6, 20.0, 3.6, Color(1.0, 0.48, 0.14))
			var core_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.76, 0.24, 0.14), 0.45, 0.48)
			PlazaBuilder.add_mesh_box(node, Vector3(2.0, 11.0, 0.0), Vector3(2.4, 16.0, 2.4), core_mat)
			PlazaBuilder.add_emissive_box(node, Vector3(2.0, 19.6, 0.0), Vector3(1.6, 1.2, 1.6), Color(1.0, 0.55, 0.16))
		"glacier_pipeline":
			var pipe_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.32, 0.38, 0.44), 0.72, 0.38)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 3.8, 0.0), Vector3(38.0, 1.8, 1.8), pipe_mat)
			for px in [-14.0, 0.0, 14.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(px, 1.5, 0.0), Vector3(1.8, 4.6, 2.2), concrete_mat)
				PlazaBuilder.add_emissive_box(node, Vector3(px, 4.9, 0.0), Vector3(0.6, 0.4, 0.6), Color(0.22, 0.90, 1.0))
		"canyon_span", "causeway_bridge", "twin_tower_bridge", "gorge_bridge", "foundry_bridge", "suspension_bridge_red":
			var bridge_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.74, 0.24, 0.16) if lm_type == "suspension_bridge_red" else Color(0.26, 0.30, 0.34), 0.65, 0.46)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 5.5, 0.0), Vector3(44.0, 1.2, 5.4), bridge_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 6.2, 0.0), Vector3(44.2, 0.35, 5.8), steel_mat, Vector3.ZERO, false)
			for px in [-14.0, 14.0]:
				BuildingBuilder.build_detailed_tower(node, Vector3(px, 0.0, 0.0), 3.0, 18.0, 3.4, Color(1.0, 0.52, 0.18) if lm_type == "suspension_bridge_red" else Color(0.22, 0.88, 1.0))
		"diamond_dome", "peach_dome", "cheese_dome":
			var dome_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_megacorp_skyscraper.glb", "buildings/bldg_megacorp_bunker.glb"], "civic", Vector3.ZERO, 16.5, 0.0, null, true, false)
			if dome_glb != null:
				return
			var dcol := Color(0.86, 0.52, 0.22) if lm_type == "peach_dome" else (Color(0.84, 0.72, 0.24) if lm_type == "cheese_dome" else Color(0.32, 0.48, 0.60))
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(20.0, 2.4, 20.0), concrete_mat)
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 9.0
			sm.height = 10.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = dcol
			mat.roughness = 0.34
			mat.metallic = 0.42
			mat.normal_enabled = true
			mat.normal_texture = TerrainBuilder.TERRAIN_NOR_TEX
			mat.normal_scale = 0.35
			sm.material = mat
			dome.mesh = sm
			dome.position = Vector3(0.0, 4.2, 0.0)
			node.add_child(dome)
			dome.create_trimesh_collision()
		"summit_observatory", "space_needle", "colonial_spire", "toll_spire", "radar_tower":
			var accent := Color(0.22, 0.92, 1.0) if lm_type in ["space_needle", "radar_tower"] else Color(1.0, 0.68, 0.22)
			var spire_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_coastal_lighthouse.glb", "props_and_units/prop_comms_relay_tower.glb", "buildings/bldg_megacorp_skyscraper.glb"], "tower", Vector3.ZERO, 24.0, 0.0, null, true, false)
			if spire_glb != null:
				PlazaBuilder.add_emissive_box(node, Vector3(0.0, 24.5, 0.0), Vector3(0.9, 0.9, 0.9), accent)
				return
			BuildingBuilder.build_detailed_tower(node, Vector3.ZERO, 4.2, 22.0, 4.2, accent)
			var pod := MeshInstance3D.new()
			var pod_cyl := CylinderMesh.new()
			pod_cyl.top_radius = 4.8
			pod_cyl.bottom_radius = 3.6
			pod_cyl.height = 2.4
			pod_cyl.radial_segments = 12
			pod_cyl.material = PlazaBuilder.make_urban_facade_mat(accent, Color(0.08, 0.10, 0.14, 1.0), 8.0)
			pod.mesh = pod_cyl
			pod.position = Vector3(0.0, 17.5, 0.0)
			node.add_child(pod)
			pod.create_trimesh_collision()
		"volcanic_caldera", "crater_overlook", "geyser_basin":
			PlazaBuilder.add_mountain_peak(node, Vector3(0.0, 8.0, 0.0), 16.0, 18.0, Color(0.24, 0.20, 0.18), Color(1.0, 0.38, 0.12))
			PlazaBuilder.add_emissive_pillar(node, Vector3(0.0, 16.0, 0.0), Color(1.0, 0.42, 0.10))
		"lighthouse":
			var lh_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_coastal_lighthouse.glb"], "tower", Vector3.ZERO, 18.0, 0.0, null, true, false)
			if lh_glb != null:
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 0.6, 0.0), Vector3(8.5, 2.4, 8.5), concrete_mat)
			var body := MeshInstance3D.new()
			var lcyl := CylinderMesh.new()
			lcyl.top_radius = 1.6
			lcyl.bottom_radius = 2.6
			lcyl.height = 15.0
			lcyl.radial_segments = 10
			lcyl.material = PlazaBuilder.make_pbr_concrete_mat(Color(0.56, 0.56, 0.58), 0.88)
			body.mesh = lcyl
			body.position = Vector3(0.0, 8.5, 0.0)
			node.add_child(body)
			body.create_trimesh_collision()
			var band := MeshInstance3D.new()
			var bcyl := CylinderMesh.new()
			bcyl.top_radius = 1.98
			bcyl.bottom_radius = 2.24
			bcyl.height = 3.8
			bcyl.radial_segments = 10
			bcyl.material = PlazaBuilder.make_weathered_steel_mat(Color(0.68, 0.16, 0.14), 0.3, 0.65)
			band.mesh = bcyl
			band.position = Vector3(0.0, 10.5, 0.0)
			node.add_child(band)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 16.2, 0.0), Vector3(4.2, 0.55, 4.2), steel_mat)
			PlazaBuilder.add_emissive_box(node, Vector3(0.0, 17.6, 0.0), Vector3(2.2, 2.2, 2.2), Color(1.0, 0.90, 0.40))
		"ferris_pier":
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(14.0, 2.0, 8.0), concrete_mat)
			for fx in [-2.8, 2.8]:
				PlazaBuilder.add_mesh_box(node, Vector3(fx, 6.2, 0.0), Vector3(0.8, 12.0, 1.2), steel_mat)
			var wheel := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 8.5
			tm.outer_radius = 9.5
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(1.0, 0.32, 0.68)
			wm.emission_enabled = true
			wm.emission = Color(1.0, 0.32, 0.68)
			wm.emission_energy_multiplier = 2.0
			tm.material = wm
			wheel.mesh = tm
			wheel.position = Vector3(0.0, 11.0, 0.0)
			node.add_child(wheel)
			wheel.create_trimesh_collision()
		"wind_turbine_array", "oil_windmill":
			var mast_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.38, 0.41, 0.45), 0.72, 0.40)
			for tx in [-10.0, 0.0, 10.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(tx, 0.4, 0.0), Vector3(3.2, 1.6, 3.2), concrete_mat)
				var mast := MeshInstance3D.new()
				var mcyl := CylinderMesh.new()
				mcyl.top_radius = 0.32
				mcyl.bottom_radius = 0.62
				mcyl.height = 18.0
				mcyl.material = mast_mat
				mast.mesh = mcyl
				mast.position = Vector3(tx, 9.0, 0.0)
				node.add_child(mast)
				mast.create_trimesh_collision()
				PlazaBuilder.add_mesh_box(node, Vector3(tx, 18.0, 0.4), Vector3(1.4, 1.4, 2.8), steel_mat)
				for b_rot in [0.0, 120.0, 240.0]:
					PlazaBuilder.add_mesh_box(node, Vector3(tx, 18.0, 1.8), Vector3(8.5, 0.48, 0.22), mast_mat, Vector3(0.0, 0.0, b_rot), false)
		"dish_array":
			for dx in [-10.0, 0.0, 10.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(dx, 2.6, 0.0), Vector3(2.2, 5.6, 2.2), concrete_mat)
				var dish := MeshInstance3D.new()
				var dcyl := CylinderMesh.new()
				dcyl.top_radius = 3.2
				dcyl.bottom_radius = 0.6
				dcyl.height = 1.6
				dcyl.radial_segments = 12
				dcyl.material = PlazaBuilder.make_weathered_steel_mat(Color(0.46, 0.49, 0.54), 0.68, 0.38)
				dish.mesh = dcyl
				dish.position = Vector3(dx, 6.2, 0.5)
				dish.rotation_degrees = Vector3(38.0, 0.0, 0.0)
				node.add_child(dish)
				dish.create_trimesh_collision()
		"refinery_derrick", "energy_derrick":
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 0.8, 0.0), Vector3(9.0, 2.2, 9.0), concrete_mat)
			BuildingBuilder.build_detailed_tower(node, Vector3.ZERO, 3.4, 19.0, 3.4, Color(1.0, 0.55, 0.16))
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 21.0, 0.0), Vector3(7.6, 1.4, 1.6), steel_mat)
		"neon_marquee", "music_amphitheater":
			BuildingBuilder.build_industrial_holo_wall(node, Vector3.ZERO, Vector3(20.0, 9.5, 2.2), Color(1.0, 0.20, 0.68))
			PlazaBuilder.add_emissive_pillar(node, Vector3(-11.2, 6.5, 1.0), Color(1.0, 0.18, 0.68))
			PlazaBuilder.add_emissive_pillar(node, Vector3(11.2, 6.5, 1.0), Color(0.18, 0.92, 1.0))
		"cliff_monument":
			var cliff_mesh := ScatterBuilder.create_angular_rock_cluster_mesh(Color(0.44, 0.40, 0.36), 919)
			for idx in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = cliff_mesh
				mi.position = Vector3(float(idx - 1) * 7.5, 2.0 + float(idx % 2) * 1.2, 0.0)
				mi.scale = Vector3(5.8, 7.2 + float((idx + 1) % 2) * 2.4, 4.4)
				node.add_child(mi)
				mi.create_trimesh_collision()
		"cliff_mansion":
			var man_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_mountain_ranger_cabin.glb", "buildings/bldg_megacorp_bunker.glb"], "residential", Vector3.ZERO, 11.5, 0.0, null, true, false)
			if man_glb != null:
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 1.2, 0.0), Vector3(22.0, 3.0, 12.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 5.2, 0.0), Vector3(18.0, 5.6, 9.0), PlazaBuilder.make_urban_facade_mat(Color(1.0, 0.72, 0.32), Color(0.12, 0.13, 0.16, 1.0), 8.0))
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 8.4, 0.0), Vector3(19.6, 0.8, 10.2), steel_mat)
		"cog_rail_summit", "rail_viaduct":
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 5.8, 0.0), Vector3(36.0, 1.4, 4.4), steel_mat)
			for vx in [-14.0, -7.0, 0.0, 7.0, 14.0]:
				PlazaBuilder.add_mesh_box(node, Vector3(vx, 2.5, 0.0), Vector3(2.2, 6.8, 4.0), concrete_mat)
		"covered_bridge":
			var barn_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.48, 0.16, 0.13), 0.12, 0.82)
			PlazaBuilder.add_mesh_box(node, Vector3(-11.0, 1.2, 0.0), Vector3(4.0, 3.6, 6.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(11.0, 1.2, 0.0), Vector3(4.0, 3.6, 6.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 3.6, 0.0), Vector3(22.0, 3.8, 5.2), barn_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 5.8, 0.0), Vector3(23.0, 0.9, 6.0), steel_mat)
		"derby_grandstand", "speedway_oval":
			var stand_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_industrial_warehouse.glb"], "commercial", Vector3.ZERO, 12.0, 0.0, null, true, false)
			if stand_glb != null:
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 2.4, 0.0), Vector3(26.0, 5.2, 8.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 6.2, 0.0), Vector3(24.0, 3.6, 6.2), PlazaBuilder.make_urban_facade_mat(Color(1.0, 0.76, 0.22), Color(0.10, 0.12, 0.16, 1.0), 10.0))
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 8.4, 1.2), Vector3(26.0, 0.7, 9.0), steel_mat)
		"glacier_overlook":
			var ov_glb := PlazaBuilder.try_spawn_building_glb(node, ["buildings/bldg_mountain_ranger_cabin.glb", "buildings/bldg_coastal_lighthouse.glb"], "civic", Vector3.ZERO, 10.5, 0.0, null, true, false)
			if ov_glb != null:
				return
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 2.5, 0.0), Vector3(14.0, 0.8, 8.0), steel_mat)
			for px in [-5.5, 5.5]:
				PlazaBuilder.add_mesh_box(node, Vector3(px, 0.6, 0.0), Vector3(1.4, 4.4, 6.0), concrete_mat)
			PlazaBuilder.add_mesh_box(node, Vector3(0.0, 4.8, -1.5), Vector3(9.0, 3.8, 4.2), PlazaBuilder.make_urban_facade_mat(Color(0.22, 0.92, 1.0), Color(0.09, 0.12, 0.16, 1.0), 6.0))
		"cloud_mirror":
			var bean := MeshInstance3D.new()
			var bs := SphereMesh.new()
			bs.radius = 6.5
			bs.height = 8.0
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.68, 0.74, 0.82)
			bmat.metallic = 0.95
			bmat.roughness = 0.10
			bs.material = bmat
			bean.mesh = bs
			bean.position = Vector3(0.0, 4.0, 0.0)
			node.add_child(bean)
			bean.create_trimesh_collision()
		_:
			BuildingBuilder.build_industrial_holo_wall(node, Vector3.ZERO, Vector3(12.0, 8.0, 2.0), Color(0.20, 0.88, 1.0))
			BuildingBuilder.build_detailed_tower(node, Vector3(-7.5, 0.0, -1.5), 2.8, 13.0, 2.8, Color(0.20, 0.88, 1.0))


static func build_resource_vein(parent: Node3D, state_code: String, pos: Vector3) -> Node3D:
	var sdata := EvilAIHarvester.get_state_resource(state_code)
	var col := Color.from_string(str(sdata.get("resource_color", "#00F0FF")), Color(0.0, 0.94, 1.0))
	var res_name := str(sdata.get("short_resource", "Mineral")).to_upper()

	var vein := Node3D.new()
	vein.name = "ResourceVein_%s" % state_code.to_upper()
	var snapped_y := TerrainBuilder.sample_terrain_height(pos.x, pos.z)
	vein.position = Vector3(pos.x, snapped_y, pos.z)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4

	var crystal := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.25
	prism.bottom_radius = 1.35
	prism.height = 3.6
	prism.radial_segments = 6
	prism.material = mat
	crystal.mesh = prism
	crystal.position = Vector3(0.0, 1.8, 0.0)
	vein.add_child(crystal)

	var label := Label3D.new()
	label.text = "%s VEIN — EXTRACTION IN PROGRESS" % res_name
	label.position = Vector3(0.0, 4.4, 0.0)
	label.modulate = col
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vein.add_child(label)

	parent.add_child(vein)
	return vein


static func spawn_state_harvester_wave(parent: Node3D, state_code: String, center: Vector3, tiers: Array[int]) -> Dictionary:
	var vein := build_resource_vein(parent, state_code, center)
	var units: Array[EvilAIHarvester] = []
	var count := maxi(tiers.size(), 1)
	for i in range(tiers.size()):
		var angle := (TAU * float(i)) / float(count)
		var radius := 6.5 + float(i % 2) * 2.5
		var unit := EvilAIHarvester.new()
		unit.configure(state_code, tiers[i], vein)
		var ux := center.x + cos(angle) * radius
		var uz := center.z + sin(angle) * radius
		unit.position = Vector3(ux, TerrainBuilder.sample_terrain_height(ux, uz), uz)
		parent.add_child(unit)
		units.append(unit)
	return {"vein": vein, "harvesters": units}


static func build_biome_set_dressing(root: Node3D, hub_id: String, family: String) -> void:
	SetDressingBuilder.build_biome_set_dressing(root, hub_id, family)


static func build_gateway_arch(root: Node3D, pos: Vector3) -> void:
	var arch := MeshInstance3D.new()
	arch.name = "GatewayArchLandmark"
	var torus := TorusMesh.new()
	torus.inner_radius = 16.0
	torus.outer_radius = 18.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.88, 0.94)
	mat.metallic = 0.8
	mat.roughness = 0.22
	torus.material = mat
	arch.mesh = torus
	arch.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	arch.position = pos + Vector3(0.0, 2.0, 0.0)
	root.add_child(arch)
	arch.create_trimesh_collision()


static func build_red_rock_arch(root: Node3D, pos: Vector3) -> void:
	var arch := MeshInstance3D.new()
	arch.name = "RedRockArchLandmark"
	var torus := TorusMesh.new()
	torus.inner_radius = 9.0
	torus.outer_radius = 12.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.34, 0.18)
	mat.roughness = 0.92
	torus.material = mat
	arch.mesh = torus
	arch.position = pos + Vector3(0.0, 1.5, 0.0)
	root.add_child(arch)
	arch.create_trimesh_collision()


static func spawn_environmental_twist(parent: Node3D, twist_id: String, center: Vector3) -> Node3D:
	var twist_root := Node3D.new()
	twist_root.name = "EnvironmentalTwist_%s" % twist_id
	twist_root.position = center
	twist_root.set_meta("twist_id", twist_id)
	twist_root.add_to_group("environmental_twists")

	var col: Color = Color(0.18, 0.92, 1.0)
	match twist_id:
		"volcanic_vents":
			col = Color(1.0, 0.32, 0.08)
		"storm_shock_chain":
			col = Color(0.32, 0.82, 1.0)
		"blizzard_whiteout":
			col = Color(0.82, 0.94, 1.0)
		"canyon_jump_pads":
			col = Color(1.0, 0.72, 0.18)
		"prairie_tailwind":
			col = Color(0.45, 1.0, 0.52)
		"emp_billboards":
			col = Color(1.0, 0.20, 0.78)

	PlazaBuilder.add_emissive_pillar(twist_root, Vector3(-12.0, 2.5, -6.0), col)
	PlazaBuilder.add_emissive_pillar(twist_root, Vector3(12.0, 2.5, -6.0), col)

	var area := Area3D.new()
	area.name = "TwistTrigger"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(28.0, 6.0, 18.0)
	cs.shape = box
	area.add_child(cs)
	twist_root.add_child(area)

	parent.add_child(twist_root)
	return twist_root


## Grounded street/landmark dressing: bollard rows, planter rows, and glowing
## kiosk/sign posts clustered around a landmark. Every prop is snapped to the
## live terrain height, kept clear of road corridors, and spaced away from its
## neighbors; props shorter than SMALL_PROP_SHADOW_MAX_HEIGHT do not cast shadows.
static func build_grounded_street_prop_cluster(root: Node3D, hub_id: String, center: Vector3, rng: RandomNumberGenerator) -> void:
	var anchor_y := TerrainBuilder.active_anchor_y
	var has_water := bool(TerrainBuilder.active_geo.get("has_water", false))
	var water_level := float(TerrainBuilder.active_geo.get("water_level", -0.5))
	var steel_mat := PlazaBuilder.make_weathered_steel_mat(Color(0.15, 0.17, 0.21), 0.78, 0.4)
	var concrete_mat := PlazaBuilder.make_pbr_concrete_mat(Color(0.30, 0.30, 0.32), 0.9)
	var glow_mat := make_cluster_emissive_mat(Color(0.20, 0.94, 1.0))
	var hedge_mat := make_cluster_emissive_mat(Color(0.24, 0.72, 0.30))

	var bollard_mesh := CylinderMesh.new()
	bollard_mesh.top_radius = 0.11
	bollard_mesh.bottom_radius = 0.15
	bollard_mesh.height = 0.95
	bollard_mesh.radial_segments = 8
	bollard_mesh.material = steel_mat

	var bollard_cap_mesh := CylinderMesh.new()
	bollard_cap_mesh.top_radius = 0.12
	bollard_cap_mesh.bottom_radius = 0.12
	bollard_cap_mesh.height = 0.07
	bollard_cap_mesh.radial_segments = 8
	bollard_cap_mesh.material = glow_mat

	var planter_mesh := BoxMesh.new()
	planter_mesh.size = Vector3(1.15, 0.85, 1.15)
	planter_mesh.material = concrete_mat

	var hedge_mesh := BoxMesh.new()
	hedge_mesh.size = Vector3(0.85, 0.50, 0.85)
	hedge_mesh.material = hedge_mat

	var kiosk_post_mesh := BoxMesh.new()
	kiosk_post_mesh.size = Vector3(0.42, 2.30, 0.42)
	kiosk_post_mesh.material = steel_mat

	var kiosk_sign_mesh := BoxMesh.new()
	kiosk_sign_mesh.size = Vector3(1.15, 0.72, 0.16)
	kiosk_sign_mesh.material = glow_mat

	var placed: Array[Vector2] = []
	var base_angle := rng.randf_range(0.0, TAU)

	# Bollard row: flanks the landmark approach like a street edge.
	for i in range(5):
		var bxz := find_cluster_slot(base_angle, 4.5 + float(i) * 1.75, rng, placed, hub_id, has_water, water_level, anchor_y)
		if bxz == Vector2.INF:
			continue
		var b_ground := TerrainBuilder.sample_terrain_height(bxz.x, bxz.y, hub_id) - anchor_y
		add_cluster_prop_instance(root, bollard_mesh, bxz, b_ground + 0.475, 1.02, 0.0)
		add_cluster_prop_instance(root, bollard_cap_mesh, bxz, b_ground + 0.985, 1.02, 0.0)

	# Planter row: perpendicular to the bollards, forming an L-shaped street corner.
	for i in range(3):
		var pxz := find_cluster_slot(base_angle + PI * 0.5, 5.0 + float(i) * 2.6, rng, placed, hub_id, has_water, water_level, anchor_y)
		if pxz == Vector2.INF:
			continue
		var p_ground := TerrainBuilder.sample_terrain_height(pxz.x, pxz.y, hub_id) - anchor_y
		add_cluster_prop_instance(root, planter_mesh, pxz, p_ground + 0.425, 1.35, rng.randf_range(0.0, TAU))
		add_cluster_prop_instance(root, hedge_mesh, pxz, p_ground + 1.10, 1.35, rng.randf_range(0.0, TAU))

	# Glowing kiosk/sign posts bookend the cluster; at 2.66 m tall they follow
	# the global high-quality shadow rule instead of the small-prop exemption.
	for i in range(2):
		var kangle := base_angle - 0.30 if i == 0 else base_angle + PI * 0.5 - 0.30
		var kxz := find_cluster_slot(kangle, 12.5, rng, placed, hub_id, has_water, water_level, anchor_y)
		if kxz == Vector2.INF:
			continue
		var k_ground := TerrainBuilder.sample_terrain_height(kxz.x, kxz.y, hub_id) - anchor_y
		var krot := rng.randf_range(0.0, TAU)
		add_cluster_prop_instance(root, kiosk_post_mesh, kxz, k_ground + 1.15, 2.66, krot)
		add_cluster_prop_instance(root, kiosk_sign_mesh, kxz, k_ground + 2.66, 2.66, krot)


## Rejection-samples a jittered slot near (base_angle, radius) that clears active
## road corridors, stays above water, and keeps spacing from already-placed props.
## Appends the chosen XZ to placed; returns Vector2.INF when no slot was found.
static func find_cluster_slot(base_angle: float, radius: float, rng: RandomNumberGenerator, placed: Array[Vector2], hub_id: String, has_water: bool, water_level: float, anchor_y: float) -> Vector2:
	for _attempt in range(14):
		var angle := base_angle + rng.randf_range(-0.18, 0.18)
		var r := radius + rng.randf_range(-0.9, 0.9)
		var cand := Vector2(cos(angle) * r, sin(angle) * r)
		if PlazaBuilder.min_distance_to_roads(cand) < PlazaBuilder.ROAD_CLEARANCE_PROP:
			continue
		var y_local := TerrainBuilder.sample_terrain_height(cand.x, cand.y, hub_id) - anchor_y
		if has_water and y_local < water_level + 0.35:
			continue
		var too_close := false
		for prev in placed:
			if prev.distance_to(cand) < 2.1:
				too_close = true
				break
		if not too_close:
			placed.append(cand)
			return cand
	return Vector2.INF


## Spawns one MeshInstance3D prop part grounded at (xz.x, xz.y). Props whose total
## height is below SMALL_PROP_SHADOW_MAX_HEIGHT never cast shadows; taller props
## follow the global high-quality shadow rule, matching add_mesh_box conventions.
static func add_cluster_prop_instance(parent: Node3D, mesh: Mesh, xz: Vector2, world_y: float, prop_height: float, rot_y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(xz.x, world_y, xz.y)
	mi.rotation.y = rot_y
	if prop_height < SMALL_PROP_SHADOW_MAX_HEIGHT:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if CombatJuice.is_high_quality() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func make_cluster_emissive_mat(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	return mat
