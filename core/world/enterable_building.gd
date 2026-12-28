class_name EnterableBuilding
extends Node3D

## Procedural walk-in Megacorp Outpost / Roadside Bunker with solid StaticBody3D
## floor, 4 walls (wide open doorway + lintel), roof with interior skylight/neon
## strip light, cover crates, server racks, and a loot cache inside.

const InteriorActivitiesScript = preload("res://core/world/interior_activities.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const BuildingDoorTriggerScript = preload("res://core/world/building_door_trigger.gd")

const PROP_DINER_BOOTH_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_diner_booth.glb"
const PROP_NEON_BAR_COUNTER_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_neon_bar_counter.glb"
const PROP_ARCADE_CABINET_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_arcade_cabinet.glb"
const PROP_POOL_TABLE_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_pool_table.glb"
const PROP_WEAPON_RACK_WALL_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_weapon_rack_wall.glb"
const PROP_HOLO_WAR_TABLE_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_holo_war_table.glb"
const PROP_SERVER_RACK_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_server_rack.glb"
const PROP_BED_BUNK_POD_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_bed_bunk_pod.glb"

@export var width: float = 11.0
@export var depth: float = 9.0
@export var height: float = 4.6
@export var wall_thickness: float = 0.45
@export var door_width: float = 3.4
@export var door_height: float = 3.0
@export var accent_color: Color = Color(0.18, 0.90, 1.0)
@export var hub_id: String = "nyc_spire"
@export var interior_style: String = "corp_office" # "corp_office" | "diner_bar" | "bunker" | "black_market_shop"
@export var spawn_guards: bool = true
@export var attach_exterior_glb: bool = true
@export var attach_door_trigger: bool = true
@export var custom_display_name: String = ""

var _built: bool = false


func _ready() -> void:
	add_to_group("enterable_buildings")
	if not _built:
		build_structure()


func build_structure() -> void:
	if _built:
		return
	_built = true

	var wall_mat := _make_mat(Color(0.16, 0.19, 0.24), 0.25, 0.80)
	var floor_mat := _make_mat(Color(0.11, 0.13, 0.16), 0.35, 0.72)
	var trim_mat := _make_mat(Color(0.24, 0.27, 0.32), 0.65, 0.44)
	var glow_mat := _make_emissive_mat(accent_color, 2.8)
	var crate_mat := _make_mat(Color(0.28, 0.24, 0.18), 0.20, 0.78)
	var rack_mat := _make_mat(Color(0.08, 0.10, 0.14), 0.72, 0.36)

	# 1. Solid deep foundation floor (extends 2.2m downward to prevent terrain gaps)
	_add_solid_box(Vector3(0.0, -0.95, 0.0), Vector3(width + 0.6, 2.2, depth + 0.6), floor_mat, "FoundationFloor")

	# 2. Front entry ramp threshold
	_add_solid_box(Vector3(0.0, 0.04, depth * 0.5 + 0.75), Vector3(door_width + 0.8, 0.22, 1.6), trim_mat, "EntryRamp")

	# 3. Back wall (solid)
	_add_solid_box(Vector3(0.0, height * 0.5, -depth * 0.5 + wall_thickness * 0.5), Vector3(width, height, wall_thickness), wall_mat, "WallBack")

	# 4. Left & Right side walls (solid)
	_add_solid_box(Vector3(-width * 0.5 + wall_thickness * 0.5, height * 0.5, 0.0), Vector3(wall_thickness, height, depth), wall_mat, "WallLeft")
	_add_solid_box(Vector3(width * 0.5 - wall_thickness * 0.5, height * 0.5, 0.0), Vector3(wall_thickness, height, depth), wall_mat, "WallRight")

	# 5. Front wall split around wide open doorway + overhead lintel
	var side_w := (width - door_width) * 0.5
	var fz := depth * 0.5 - wall_thickness * 0.5
	_add_solid_box(Vector3(-(door_width * 0.5 + side_w * 0.5), height * 0.5, fz), Vector3(side_w, height, wall_thickness), wall_mat, "WallFrontLeft")
	_add_solid_box(Vector3(door_width * 0.5 + side_w * 0.5, height * 0.5, fz), Vector3(side_w, height, wall_thickness), wall_mat, "WallFrontRight")
	var lintel_h := maxf(0.4, height - door_height)
	_add_solid_box(Vector3(0.0, door_height + lintel_h * 0.5, fz), Vector3(door_width + 0.1, lintel_h, wall_thickness), trim_mat, "DoorLintel")

	# Exterior doorway neon framing
	_add_decor_box(Vector3(0.0, door_height + 0.12, depth * 0.5 + 0.06), Vector3(door_width + 0.4, 0.16, 0.12), glow_mat)
	_add_decor_box(Vector3(-door_width * 0.5 - 0.08, door_height * 0.5, depth * 0.5 + 0.06), Vector3(0.14, door_height, 0.12), glow_mat)
	_add_decor_box(Vector3(door_width * 0.5 + 0.08, door_height * 0.5, depth * 0.5 + 0.06), Vector3(0.14, door_height, 0.12), glow_mat)

	# 6. Roof with skylight cutout rim (two solid roof slabs leaving a central skylight strip)
	var skylight_w := 2.4
	var slab_w := (width + 0.8 - skylight_w) * 0.5
	_add_solid_box(Vector3(-(skylight_w * 0.5 + slab_w * 0.5), height + 0.18, 0.0), Vector3(slab_w, 0.36, depth + 0.8), trim_mat, "RoofLeft")
	_add_solid_box(Vector3(skylight_w * 0.5 + slab_w * 0.5, height + 0.18, 0.0), Vector3(slab_w, 0.36, depth + 0.8), trim_mat, "RoofRight")
	_add_decor_box(Vector3(0.0, height + 0.06, 0.0), Vector3(skylight_w, 0.06, depth - 1.2), _make_emissive_mat(Color(0.65, 0.90, 1.0), 1.35))

	# Interior neon ceiling strips + warm/cyan point light
	_add_decor_box(Vector3(0.0, height - 0.08, -depth * 0.25), Vector3(width * 0.55, 0.10, 0.22), glow_mat)
	_add_decor_box(Vector3(0.0, height - 0.08, depth * 0.20), Vector3(width * 0.55, 0.10, 0.22), glow_mat)
	var light := OmniLight3D.new()
	light.light_color = accent_color.lerp(Color.WHITE, 0.45)
	light.light_energy = 3.2
	light.omni_range = maxf(width, depth) * 1.15
	light.position = Vector3(0.0, height - 0.75, 0.0)
	add_child(light)

	# 7. Interior cover crates (solid)
	_add_solid_box(Vector3(-2.4, 0.72, 1.0), Vector3(1.5, 1.15, 1.2), crate_mat, "CoverCrateA")
	_add_solid_box(Vector3(2.5, 0.72, 0.6), Vector3(1.6, 1.15, 1.1), crate_mat, "CoverCrateB")

	# 8. Server racks lining the back corners (solid) — Pack F GLB with procedural fallback
	var has_server_rack_glb := ResourceLoader.exists(PROP_SERVER_RACK_GLB)
	for rx in [-3.4, -2.0, 2.0, 3.4]:
		if has_server_rack_glb:
			_try_spawn_interior_prop(
				PROP_SERVER_RACK_GLB,
				Vector3(rx, 0.0, -depth * 0.5 + 1.15),
				2.35,
				1.15,
				0.0,
				Vector3(1.05, 2.4, 0.75),
				"ServerRack"
			)
		else:
			_add_solid_box(Vector3(rx, 1.35, -depth * 0.5 + 1.15), Vector3(1.05, 2.4, 0.75), rack_mat, "ServerRack")
			_add_decor_box(Vector3(rx, 1.55, -depth * 0.5 + 1.56), Vector3(0.72, 0.12, 0.04), glow_mat)

	# 8b. Style-matched Pack F interior & safehouse props (guarded by ResourceLoader.exists)
	_populate_pack_f_props(accent_color)

	# 9. Loot cache inside rear center
	var cache_script := load("res://core/world/supply_cache.gd") as Script
	if cache_script != null:
		var cache := cache_script.new() as Node3D
		if cache != null:
			cache.name = "OutpostLootCache"
			cache.position = Vector3(0.0, 0.22, -depth * 0.5 + 1.8)
			add_child(cache)

	# 9b. Interactive micro-activities inside shops, diners, bunkers, and corporate offices
	InteriorActivitiesScript.populate_interior(self, interior_style, hub_id, accent_color)

	# 10. Optional outpost signage above doorway
	var display_title := custom_display_name if not custom_display_name.is_empty() else InteriorActivitiesScript.get_sign_title(interior_style)
	var sign_lbl := Label3D.new()
	sign_lbl.text = display_title
	sign_lbl.position = Vector3(0.0, height - 0.35, depth * 0.5 + 0.14)
	sign_lbl.font_size = 28
	sign_lbl.pixel_size = 0.0085
	sign_lbl.shaded = false
	sign_lbl.modulate = accent_color
	sign_lbl.outline_size = 8
	sign_lbl.outline_modulate = Color(0.02, 0.05, 0.08)
	add_child(sign_lbl)

	# 10b. Dress exterior skyline silhouette with a real building GLB behind the walkable room
	# so the structure never reads as a bare concrete box from afar while keeping interiors open.
	if attach_exterior_glb:
		_attach_exterior_facade_glb()

	# 10c. Attach generous [E] doorway trigger & glowing entrance frame cleanly outside front face
	if attach_door_trigger:
		BuildingDoorTriggerScript.attach_doorway_and_trigger(
			self,
			display_title,
			"[E] Enter %s" % display_title,
			accent_color,
			func(actor: Node) -> String: return _step_player_inside(actor, display_title),
			{
				"fallback_front_z": depth * 0.5,
				"front_face_z_override": depth * 0.5,
				"trigger_offset": 1.4,
				"trigger_radius": 3.5,
				"frame_width": door_width + 0.15,
				"frame_height": door_height,
				"label_y": door_height + 0.9,
				"add_frame": true,
				"add_label": true,
				"node_name": "EnterBuildingDoorTrigger",
			}
		)

	if spawn_guards:
		_spawn_interior_guard.call_deferred()


func _step_player_inside(actor: Node, display_title: String) -> String:
	var p := actor as Node3D
	if p == null and get_tree() != null:
		p = get_tree().get_first_node_in_group("player") as Node3D
	if p != null and is_instance_valid(p) and p.is_inside_tree() and is_inside_tree():
		var dest := to_global(Vector3(0.0, 1.05, depth * 0.5 - 2.2))
		p.global_position = dest
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
	return "Entered %s." % display_title


func _attach_exterior_facade_glb() -> void:
	var cat := "commercial"
	match interior_style:
		"corp_office":
			cat = "skyscraper"
		"bunker":
			cat = "bunker"
		"black_market_shop":
			cat = "industrial"
		_:
			cat = "commercial"
	var res_path := GLBModelLoaderScript.pick_building_glb(cat, null, "%s_%s" % [hub_id, interior_style])
	if res_path.is_empty():
		return
	var facade_glb := GLBModelLoaderScript.load_glb(res_path)
	if facade_glb == null:
		return
	facade_glb.name = "ExteriorFacadeGLB"
	var target_h := 13.5 if cat == "skyscraper" else (7.8 if cat == "bunker" else 8.6)
	var max_span := maxf(width * 0.92, 9.5)
	add_child(facade_glb)
	GLBModelLoaderScript.auto_scale_and_ground_footprint(facade_glb, target_h, max_span, true)
	# Compute actual scaled Z half-depth so the facade sits cleanly behind the back wall
	# and never overlaps the interior room or blocks the front doorway.
	var half_d := max_span * 0.5
	var f_z_offset := -(depth * 0.5 + half_d + 0.35)
	facade_glb.position = Vector3(facade_glb.position.x, facade_glb.position.y, f_z_offset)
	StylizedMaterialLibScript.apply_ink_outline_recursive(facade_glb, 0.018)


func _spawn_interior_guard() -> void:
	if not is_inside_tree():
		return
	var guard := EnemyBase.new()
	guard.name = "OutpostGuard"
	guard.enemy_id = "corp_drone"
	guard.faction = "HOSTILE"
	guard.max_bio = 95.0
	guard.max_shield = 40.0
	guard.body_color = Color(0.95, 0.32, 0.20)
	guard.position = Vector3(0.0, 0.25, -1.0)
	add_child(guard)


func _add_solid_box(pos: Vector3, sz: Vector3, mat: Material, node_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	return body


func _add_decor_box(pos: Vector3, sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _populate_pack_f_props(prop_accent: Color) -> void:
	match interior_style:
		"diner_bar":
			_try_spawn_interior_prop(
				PROP_DINER_BOOTH_GLB,
				Vector3(-3.3, 0.0, 2.1),
				1.35,
				2.3,
				90.0,
				Vector3(1.9, 1.3, 1.4),
				"DinerBoothLeft",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_NEON_BAR_COUNTER_GLB,
				Vector3(0.0, 0.0, -depth * 0.5 + 2.65),
				1.18,
				3.8,
				0.0,
				Vector3(3.4, 1.15, 1.1),
				"NeonBarCounter",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_ARCADE_CABINET_GLB,
				Vector3(width * 0.5 - 1.25, 0.0, 2.15),
				1.92,
				1.05,
				-90.0,
				Vector3(0.85, 1.9, 0.85),
				"ArcadeCabinet",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_POOL_TABLE_GLB,
				Vector3(0.0, 0.0, 1.4),
				0.92,
				2.6,
				0.0,
				Vector3(2.4, 0.9, 1.35),
				"PoolTable",
				prop_accent
			)
		"bunker":
			_try_spawn_interior_prop(
				PROP_WEAPON_RACK_WALL_GLB,
				Vector3(-width * 0.5 + 0.72, 0.0, 1.8),
				2.25,
				2.4,
				90.0,
				Vector3(0.45, 2.2, 2.2),
				"WeaponRackWall",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_HOLO_WAR_TABLE_GLB,
				Vector3(0.0, 0.0, 0.8),
				1.08,
				2.5,
				0.0,
				Vector3(2.2, 1.05, 1.5),
				"HoloWarTable",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_BED_BUNK_POD_GLB,
				Vector3(width * 0.5 - 1.45, 0.0, 1.9),
				2.15,
				2.3,
				-90.0,
				Vector3(1.15, 2.1, 2.2),
				"BedBunkPod",
				prop_accent
			)
		"black_market_shop":
			_try_spawn_interior_prop(
				PROP_WEAPON_RACK_WALL_GLB,
				Vector3(-width * 0.5 + 0.72, 0.0, 1.9),
				2.25,
				2.4,
				90.0,
				Vector3(0.45, 2.2, 2.2),
				"WeaponRackWall",
				prop_accent
			)
			_try_spawn_interior_prop(
				PROP_ARCADE_CABINET_GLB,
				Vector3(width * 0.5 - 1.25, 0.0, 2.15),
				1.92,
				1.05,
				-90.0,
				Vector3(0.85, 1.9, 0.85),
				"ArcadeCabinet",
				prop_accent
			)
		_:
			# "corp_office" default
			_try_spawn_interior_prop(
				PROP_HOLO_WAR_TABLE_GLB,
				Vector3(0.0, 0.0, 0.55),
				1.08,
				2.5,
				0.0,
				Vector3(2.2, 1.05, 1.5),
				"HoloWarTable",
				prop_accent
			)


func _try_spawn_interior_prop(
	res_path: String,
	pos: Vector3,
	target_h: float,
	max_footprint: float,
	yaw_deg: float,
	col_size: Vector3,
	node_name: String,
	cel_accent: Color = Color.TRANSPARENT
) -> StaticBody3D:
	if not ResourceLoader.exists(res_path):
		return null
	var model := GLBModelLoaderScript.load_glb(res_path)
	if model == null:
		return null
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = col_size
	cs.shape = bs
	cs.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	body.add_child(cs)
	body.add_child(model)
	GLBModelLoaderScript.auto_scale_and_ground_footprint(model, target_h, max_footprint, true)
	if cel_accent.a > 0.01:
		AssetResolver.apply_cel_style(model, cel_accent)
	StylizedMaterialLibScript.apply_ink_outline_recursive(model, 0.014)
	add_child(body)
	return body


func _make_mat(col: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	return m


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
