class_name EnterableBuilding
extends Node3D

## Procedural walk-in Megacorp Outpost / Roadside Bunker with solid StaticBody3D
## floor, 4 walls (wide open doorway + lintel), roof with interior skylight/neon
## strip light, cover crates, server racks, and a loot cache inside.

const InteriorActivitiesScript = preload("res://core/world/interior_activities.gd")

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

	# 8. Server racks lining the back corners (solid)
	for rx in [-3.4, -2.0, 2.0, 3.4]:
		_add_solid_box(Vector3(rx, 1.35, -depth * 0.5 + 1.15), Vector3(1.05, 2.4, 0.75), rack_mat, "ServerRack")
		_add_decor_box(Vector3(rx, 1.55, -depth * 0.5 + 1.56), Vector3(0.72, 0.12, 0.04), glow_mat)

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
	var sign_lbl := Label3D.new()
	sign_lbl.text = InteriorActivitiesScript.get_sign_title(interior_style)
	sign_lbl.position = Vector3(0.0, height - 0.35, depth * 0.5 + 0.14)
	sign_lbl.font_size = 28
	sign_lbl.pixel_size = 0.0085
	sign_lbl.modulate = accent_color
	sign_lbl.outline_size = 5
	add_child(sign_lbl)

	if spawn_guards:
		_spawn_interior_guard.call_deferred()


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
