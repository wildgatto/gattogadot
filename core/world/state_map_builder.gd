extends RefCounted
class_name StateMapBuilder

## Public facade for geography-matched US state hub set-pieces.
## Delegates geometry, terrain, foliage scatter, buildings/interiors, and
## landmarks/props to cohesive modules under res://core/world/builders/.

const GovernorNPCScene: PackedScene = preload("res://core/npcs/governor_npc.tscn")
const BiomeAtmosphereControllerScript = preload("res://core/visuals/biome_atmosphere_controller.gd")

const TerrainBuilder = preload("res://core/world/builders/state_terrain_builder.gd")
const PlazaBuilder = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const ScatterBuilder = preload("res://core/world/builders/state_biome_scatter_builder.gd")
const BuildingBuilder = preload("res://core/world/builders/state_building_and_interior_builder.gd")
const LandmarkBuilder = preload("res://core/world/builders/state_landmark_and_prop_builder.gd")

const STATE_GEOGRAPHY_PATH: String = TerrainBuilder.STATE_GEOGRAPHY_PATH
const TERRAIN_SIZE: float = TerrainBuilder.TERRAIN_SIZE
const TERRAIN_GRID: int = TerrainBuilder.TERRAIN_GRID
const TERRAIN_GRID_LOW: int = TerrainBuilder.TERRAIN_GRID_LOW
const PLATEAU_INNER_RADIUS: float = TerrainBuilder.PLATEAU_INNER_RADIUS
const PLATEAU_OUTER_RADIUS: float = TerrainBuilder.PLATEAU_OUTER_RADIUS
const LANDMARK_PLATEAU_INNER: float = TerrainBuilder.LANDMARK_PLATEAU_INNER
const LANDMARK_PLATEAU_OUTER: float = TerrainBuilder.LANDMARK_PLATEAU_OUTER
const DROP_PAD_TOP_Y: float = TerrainBuilder.DROP_PAD_TOP_Y
const DROP_PAD_BASE_Y: float = TerrainBuilder.DROP_PAD_BASE_Y


static func get_effective_terrain_grid() -> int:
	return TerrainBuilder.get_effective_terrain_grid()


## Checks AssetResolver for models/landmarks/<landmark_id> (both <id>.glb and <id>/*.glb).
static func resolve_landmark_model(landmark_id: String, hub_id: String, world_xz: Vector2, target_height: float = 18.0) -> Node3D:
	return PlazaBuilder.resolve_landmark_model(landmark_id, hub_id, world_xz, target_height)


## Attaches an interactive Area3D + glowing Landmark Console (E prompt) to every state landmark.
static func attach_landmark_console(root: Node3D, hub_id: String, world_xz: Vector2, landmark_id: String = "", mission_id: String = "") -> Area3D:
	return PlazaBuilder.attach_landmark_console(root, hub_id, world_xz, landmark_id, mission_id)


## Retained for external callers such as cave_dungeon.gd.
static func _try_spawn_world_glb(
	parent: Node3D,
	rel_candidates: Array[String],
	world_pos: Vector3,
	target_height: float,
	yaw_deg: float = 0.0,
	add_trimesh: bool = true,
	add_ladder_zone: bool = false
) -> Node3D:
	return PlazaBuilder.try_spawn_world_glb(parent, rel_candidates, world_pos, target_height, yaw_deg, add_trimesh, add_ladder_zone)


static func get_state_geography(hub_id: String) -> Dictionary:
	return TerrainBuilder.get_state_geography(hub_id)


static func sample_terrain_height(x: float, z: float, hub_id: String = "") -> float:
	return TerrainBuilder.sample_terrain_height(x, z, hub_id)


static func get_state_terrain_family(hub_id: String) -> String:
	return TerrainBuilder.get_state_terrain_family(hub_id)


static func get_state_theme(hub_id: String) -> Dictionary:
	return TerrainBuilder.get_state_theme(hub_id)


static func build_scheme_prop(parent: Node3D, hub_id: String, pos: Vector3, prop_type: String = "", landmark_id: String = "", mission_id: String = "") -> Node3D:
	return LandmarkBuilder.build_scheme_prop(parent, hub_id, pos, prop_type, landmark_id, mission_id)


static func destroy_scheme_prop(prop: Node3D) -> void:
	LandmarkBuilder.destroy_scheme_prop(prop)


## Spawns a glowing Natural Resource Vein / Extraction Rig tinted with the state's resource_color.
static func build_resource_vein(parent: Node3D, state_code: String, pos: Vector3) -> Node3D:
	return LandmarkBuilder.build_resource_vein(parent, state_code, pos)


## Spawns a state's progressive Evil AI Harvester wave (Tiers 1..8) around a glowing resource vein.
static func spawn_state_harvester_wave(parent: Node3D, state_code: String, center: Vector3, tiers: Array[int]) -> Dictionary:
	return LandmarkBuilder.spawn_state_harvester_wave(parent, state_code, center, tiers)


## Spawns a lightweight live State Environmental Twist trigger node.
static func spawn_environmental_twist(parent: Node3D, twist_id: String, center: Vector3) -> Node3D:
	return LandmarkBuilder.spawn_environmental_twist(parent, twist_id, center)


static func build_hub_set_piece(parent: Node3D, hub_id: String, anchor_y: float = 0.0) -> Dictionary:
	var root := Node3D.new()
	root.name = "StateSetPiece_%s" % hub_id
	root.position = Vector3(0.0, anchor_y, 0.0)
	parent.add_child(root)

	var geo := TerrainBuilder.get_state_geography(hub_id)
	TerrainBuilder.active_geo = geo
	TerrainBuilder.active_anchor_y = anchor_y

	var terrain_mesh: MeshInstance3D = null
	var family := TerrainBuilder.get_state_terrain_family(hub_id)
	var has_terrain_water := bool(geo.get("has_water", false))
	# Build road_loops FIRST and cache them in PlazaBuilder so every building, landmark,
	# set-dressing piece, tree, rock, prop, and grass tuft clears the paved highway corridor.
	var road_net := PlazaBuilder.build_road_network(hub_id, geo, anchor_y, root)
	var road_loops: Array = road_net.get("road_loops", [])
	var road_waypoints: Array = road_net.get("road_waypoints", [])
	var highway_routes: Array = road_net.get("highway_routes", [])
	if not geo.is_empty() and str(geo.get("landmark_type", "")) != "nyc_hero":
		var built_terrain := TerrainBuilder.build_heightmap_terrain(root, hub_id, geo)
		terrain_mesh = built_terrain["terrain_mesh"] as MeshInstance3D
		var low_col: Color = built_terrain["low_col"]
		var rock_col: Color = built_terrain["rock_col"]
		ScatterBuilder.build_environmental_scatter(root, hub_id, geo, low_col, rock_col)
		BuildingBuilder.build_climbable_structures(root, hub_id, geo, rock_col)
		BuildingBuilder.build_interactive_props(root, hub_id, geo)
		if has_terrain_water:
			var wl := float(geo.get("water_level", -0.5))
			TerrainBuilder.add_water_plane(root, Vector3(0.0, wl, 0.0), Vector2(TERRAIN_SIZE, TERRAIN_SIZE), Color(0.08, 0.42, 0.62, 0.78), family, hub_id)

	var landmark_id := str(geo.get("landmark_id", ""))
	var landmark_glb := PlazaBuilder.resolve_landmark_model(landmark_id, hub_id, Vector2(0.0, -38.0))
	if landmark_glb != null:
		root.add_child(landmark_glb)
	var _landmark_console := PlazaBuilder.attach_landmark_console(root, hub_id, Vector2(4.0, -14.0))

	var pad := PlazaBuilder.build_tactical_drop_pad()
	root.add_child(pad)

	var theme_info := TerrainBuilder.get_state_theme(hub_id)
	var atmosphere := BiomeAtmosphereControllerScript.new()
	atmosphere.name = "BiomeAtmosphereController"
	root.add_child(atmosphere)
	atmosphere.setup(hub_id, family, theme_info)

	LandmarkBuilder.build_biome_set_dressing(root, hub_id, family)

	var gov_pos := Vector3(0.0, anchor_y + DROP_PAD_TOP_Y, -4.2)
	var lm_type := str(geo.get("landmark_type", ""))
	var lm_name := str(geo.get("landmark_name", ""))
	var lm_id := str(geo.get("landmark_id", ""))
	var lm_xz := Vector2(0.0, -48.0)
	var lm_y := TerrainBuilder.sample_terrain_height(lm_xz.x, lm_xz.y, hub_id) - anchor_y
	var lm_pos := Vector3(lm_xz.x, lm_y, lm_xz.y)

	var state_code := str(geo.get("state_code", "")).to_lower()
	var landmarks_list: Array = []
	var raw_lms: Variant = geo.get("landmarks", [])
	if raw_lms is Array and not (raw_lms as Array).is_empty():
		landmarks_list = raw_lms as Array
	elif not lm_id.is_empty():
		landmarks_list = [{"landmark_id": lm_id, "landmark_name": lm_name, "landmark_type": lm_type, "offset": [0.0, -48.0]}]

	var scheme_prop: Node3D = null
	var landmark_positions: Array[Dictionary] = []
	for idx in range(landmarks_list.size()):
		var lm_entry: Dictionary = landmarks_list[idx] if landmarks_list[idx] is Dictionary else {}
		var entry_id := str(lm_entry.get("landmark_id", lm_id))
		var entry_name := str(lm_entry.get("landmark_name", lm_name))
		var entry_type := str(lm_entry.get("landmark_type", lm_type))
		var entry_off: Variant = lm_entry.get("offset", [0.0, -48.0])
		var exz := Vector2(0.0, -48.0)
		if entry_off is Array and (entry_off as Array).size() >= 2:
			exz = Vector2(float(entry_off[0]), float(entry_off[1]))
		var ey := TerrainBuilder.sample_terrain_height(exz.x, exz.y, hub_id) - anchor_y
		var epos := Vector3(exz.x, ey, exz.y)
		var entry_mission_id := "side_%s_%s" % [state_code, entry_id] if not state_code.is_empty() else ""

		if idx > 0:
			var extra_glb := PlazaBuilder.resolve_landmark_model(entry_id, hub_id, exz)
			if extra_glb != null:
				root.add_child(extra_glb)
			else:
				LandmarkBuilder.build_signature_landmark(root, entry_type, epos)
			PlazaBuilder.attach_landmark_console(root, hub_id, exz + Vector2(4.0, 10.0), entry_id, entry_mission_id)
		else:
			lm_pos = epos
			if hub_id == "st_louis_arch_gate" or hub_id == "st_louis_gateway_node" or entry_type == "gateway_arch":
				LandmarkBuilder.build_gateway_arch(root, epos)
			elif entry_type == "red_rock_arch":
				LandmarkBuilder.build_red_rock_arch(root, epos)
			elif not entry_type.is_empty() and entry_type != "nyc_hero":
				LandmarkBuilder.build_signature_landmark(root, entry_type, epos)

		if not entry_name.is_empty() and entry_type != "nyc_hero":
			LandmarkBuilder.add_landmark_plaque(root, epos + Vector3(0.0, 9.5, 6.0), entry_id, entry_name)
			LandmarkBuilder.spawn_side_mission_terminal(root, hub_id, epos + Vector3(6.0, 0.0, 12.0), entry_name)
			var ep := LandmarkBuilder.build_scheme_prop(root, hub_id, epos, "", entry_id, entry_mission_id)
			if idx == 0:
				ep.name = "SchemeProp_%s" % hub_id
				scheme_prop = ep

		landmark_positions.append({
			"landmark_id": entry_id,
			"landmark_name": entry_name,
			"mission_id": entry_mission_id,
			"position": epos + Vector3(0.0, anchor_y, 0.0),
		})

	var encounter_props := LandmarkBuilder.scatter_encounter_props(root, hub_id, anchor_y, geo)
	BuildingBuilder.spawn_biome_buildings_and_outposts(root, hub_id, geo, family)
	BuildingBuilder.spawn_walk_in_outposts_and_cave(root, hub_id, anchor_y, geo, family)

	var zones := {
		"outpost": Vector3(0.0, TerrainBuilder.sample_terrain_height(0.0, -28.0, hub_id), -28.0),
		"relays": [
			Vector3(-22.0, TerrainBuilder.sample_terrain_height(-22.0, -24.0, hub_id), -24.0),
			Vector3(0.0, TerrainBuilder.sample_terrain_height(0.0, -38.0, hub_id), -38.0),
			Vector3(24.0, TerrainBuilder.sample_terrain_height(24.0, -22.0, hub_id), -22.0),
		],
		"convoy_start": Vector3(-34.0, TerrainBuilder.sample_terrain_height(-34.0, -26.0, hub_id) + 0.5, -26.0),
		"convoy_end": Vector3(34.0, TerrainBuilder.sample_terrain_height(34.0, -26.0, hub_id) + 0.5, -26.0),
		"boss_arena": Vector3(0.0, TerrainBuilder.sample_terrain_height(0.0, -34.0, hub_id), -34.0),
		"landmark": lm_pos + Vector3(0.0, anchor_y, 0.0),
	}

	return {
		"root": root,
		"governor_pos": gov_pos,
		"zones": zones,
		"road_loops": road_loops,
		"road_waypoints": road_waypoints,
		"highway_routes": highway_routes,
		"theme": theme_info,
		"terrain_family": family,
		"terrain_mesh": terrain_mesh,
		"atmosphere_controller": atmosphere,
		"encounter_props": encounter_props,
		"geography": geo,
		"landmark_id": lm_id,
		"landmark_name": lm_name,
		"landmarks": landmark_positions,
		"scheme_prop": scheme_prop,
	}
