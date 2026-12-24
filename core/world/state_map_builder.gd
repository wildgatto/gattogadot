extends RefCounted
class_name StateMapBuilder

## Builds lightweight, geography-matched procedural set-pieces around each of the
## 12 US state hubs in USWorldMap. Optimized for Intel Iris Xe (no heavy shaders/shadows).

const GovernorNPCScene: PackedScene = preload("res://core/npcs/governor_npc.tscn")

static func build_hub_set_piece(parent: Node3D, hub_id: String, anchor_y: float = 0.0) -> Dictionary:
	var root := Node3D.new()
	root.name = "StateSetPiece_%s" % hub_id
	root.position = Vector3(0.0, anchor_y, 0.0)
	parent.add_child(root)

	# Marked Fast Travel arrival pad with collision
	var pad := StaticBody3D.new()
	pad.name = "ArrivalPad"
	var pmesh := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 6.5
	pcyl.bottom_radius = 7.2
	pcyl.height = 0.35
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.14, 0.18, 0.25)
	pmat.metallic = 0.55
	pmat.roughness = 0.35
	pcyl.material = pmat
	pmesh.mesh = pcyl
	pmesh.position = Vector3(0.0, -0.175, 0.0)
	pad.add_child(pmesh)

	var pcol := CollisionShape3D.new()
	var pshape := CylinderShape3D.new()
	pshape.radius = 7.0
	pshape.height = 0.4
	pcol.shape = pshape
	pcol.position = Vector3(0.0, -0.2, 0.0)
	pad.add_child(pcol)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 6.1
	torus.outer_radius = 6.45
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.18, 0.90, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.18, 0.90, 1.0)
	rmat.emission_energy_multiplier = 2.0
	torus.material = rmat
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.03, 0.0)
	pad.add_child(ring)
	root.add_child(pad)

	var theme_info := get_state_theme(hub_id)
	var family := get_state_terrain_family(hub_id)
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

	var gov_pos := Vector3(0.0, anchor_y, -4.2)
	# Signature state-specific landmark accents
	if hub_id == "st_louis_gateway_node":
		_build_gateway_arch(root, Vector3(0.0, 0.0, -48.0))
	elif family == "red_rock_canyon":
		_build_red_rock_arch(root, Vector3(0.0, 0.0, -44.0))

	var zones := {
		"outpost": Vector3(0.0, anchor_y, -28.0),
		"relays": [
			Vector3(-22.0, anchor_y, -24.0),
			Vector3(0.0, anchor_y, -38.0),
			Vector3(24.0, anchor_y, -22.0),
		],
		"convoy_start": Vector3(-34.0, anchor_y + 0.5, -26.0),
		"convoy_end": Vector3(34.0, anchor_y + 0.5, -26.0),
		"boss_arena": Vector3(0.0, anchor_y, -34.0),
	}

	return {
		"root": root,
		"governor_pos": gov_pos,
		"zones": zones,
		"theme": theme_info,
		"terrain_family": family,
	}


## Spawns a glowing Natural Resource Vein / Extraction Rig tinted with the state's
## signature resource_color and labeled for the player.
static func build_resource_vein(parent: Node3D, state_code: String, pos: Vector3) -> Node3D:
	var sdata := EvilAIHarvester.get_state_resource(state_code)
	var col := Color.from_string(str(sdata.get("resource_color", "#00F0FF")), Color(0.0, 0.94, 1.0))
	var res_name := str(sdata.get("short_resource", "Mineral")).to_upper()

	var vein := Node3D.new()
	vein.name = "ResourceVein_%s" % state_code.to_upper()
	vein.position = pos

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


## Spawns a state's progressive Evil AI Harvester wave (Tiers 1..8) around a glowing resource vein.
static func spawn_state_harvester_wave(parent: Node3D, state_code: String, center: Vector3, tiers: Array[int]) -> Dictionary:
	var vein := build_resource_vein(parent, state_code, center)
	var units: Array[EvilAIHarvester] = []
	var count := maxi(tiers.size(), 1)
	for i in range(tiers.size()):
		var angle := (TAU * float(i)) / float(count)
		var radius := 6.5 + float(i % 2) * 2.5
		var unit := EvilAIHarvester.new()
		unit.configure(state_code, tiers[i], vein)
		unit.position = center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		parent.add_child(unit)
		units.append(unit)
	return {"vein": vein, "harvesters": units}


static func get_state_terrain_family(hub_id: String) -> String:
	var h := USWorldMap.get_hub(hub_id)
	if not h.is_empty():
		var tf := str(h.get("terrain_family", ""))
		if not tf.is_empty():
			return tf
	match hub_id:
		"tampa_bay_node", "miami_bio_swamp":
			return "florida_bay"
		"denver_cryo_peak":
			return "rockies_snow"
		"seattle_geothermal_foundry":
			return "pacific_nw"
		"vegas_orbital_scrapyard":
			return "desert_neon"
		"phoenix_sun_forge":
			return "red_rock_canyon"
		"la_neon_basin":
			return "california_coast"
		"chicago_cryo_hub":
			return "great_lakes"
		"dallas_wasteland_depot":
			return "texas_plains"
		"boston_relay":
			return "new_england_lighthouse"
		"nyc_spire":
			return "nyc_hero"
		_:
			return "prairie_wind"


static func get_state_theme(hub_id: String) -> Dictionary:
	var family := get_state_terrain_family(hub_id)
	match family:
		"florida_bay":
			return {"sky_top": Color(0.18, 0.58, 0.88), "sky_horizon": Color(0.85, 0.90, 0.78), "fog": Color(0.65, 0.88, 0.86), "fog_density": 0.0028}
		"alaska_fjord":
			return {"sky_top": Color(0.05, 0.14, 0.28), "sky_horizon": Color(0.16, 0.68, 0.58), "fog": Color(0.55, 0.80, 0.90), "fog_density": 0.0024}
		"hawaii_caldera":
			return {"sky_top": Color(0.12, 0.50, 0.86), "sky_horizon": Color(0.95, 0.62, 0.42), "fog": Color(0.86, 0.72, 0.64), "fog_density": 0.0024}
		"rockies_snow":
			return {"sky_top": Color(0.22, 0.52, 0.85), "sky_horizon": Color(0.80, 0.92, 1.0), "fog": Color(0.75, 0.88, 0.98), "fog_density": 0.0022}
		"pacific_nw":
			return {"sky_top": Color(0.32, 0.40, 0.46), "sky_horizon": Color(0.62, 0.68, 0.70), "fog": Color(0.55, 0.64, 0.66), "fog_density": 0.0045}
		"red_rock_canyon", "desert_neon":
			return {"sky_top": Color(0.72, 0.40, 0.20), "sky_horizon": Color(0.95, 0.74, 0.46), "fog": Color(0.90, 0.62, 0.35), "fog_density": 0.0026}
		"california_coast":
			return {"sky_top": Color(0.38, 0.48, 0.78), "sky_horizon": Color(0.98, 0.66, 0.44), "fog": Color(0.92, 0.62, 0.45), "fog_density": 0.0024}
		"great_lakes":
			return {"sky_top": Color(0.28, 0.42, 0.62), "sky_horizon": Color(0.70, 0.80, 0.90), "fog": Color(0.62, 0.74, 0.86), "fog_density": 0.0032}
		"bayou_swamp":
			return {"sky_top": Color(0.24, 0.36, 0.32), "sky_horizon": Color(0.62, 0.72, 0.58), "fog": Color(0.52, 0.66, 0.54), "fog_density": 0.0052}
		"prairie_wind":
			return {"sky_top": Color(0.32, 0.56, 0.86), "sky_horizon": Color(0.94, 0.86, 0.64), "fog": Color(0.86, 0.82, 0.68), "fog_density": 0.0020}
		"texas_plains":
			return {"sky_top": Color(0.45, 0.52, 0.68), "sky_horizon": Color(0.92, 0.76, 0.56), "fog": Color(0.86, 0.68, 0.48), "fog_density": 0.0020}
		"appalachian_ridge":
			return {"sky_top": Color(0.26, 0.42, 0.62), "sky_horizon": Color(0.72, 0.80, 0.86), "fog": Color(0.58, 0.68, 0.76), "fog_density": 0.0036}
		_:
			return {"sky_top": Color(0.26, 0.36, 0.54), "sky_horizon": Color(0.74, 0.72, 0.68), "fog": Color(0.66, 0.68, 0.72), "fog_density": 0.0026}


static func _build_florida_coast(root: Node3D, include_causeway: bool) -> void:
	# Turquoise bay water plane
	_add_water_plane(root, Vector3(0.0, -0.6, -55.0), Vector2(220.0, 140.0), Color(0.06, 0.72, 0.78, 0.82))
	# Sandy shoreline strip
	_add_box(root, Vector3(0.0, -0.25, -14.0), Vector3(110.0, 0.5, 42.0), Color(0.90, 0.82, 0.60), true)
	# Suspension causeway bridge
	if include_causeway:
		_add_box(root, Vector3(0.0, 1.8, -48.0), Vector3(84.0, 0.8, 7.0), Color(0.72, 0.74, 0.78), true)
		for px in [-28.0, 0.0, 28.0]:
			_add_box(root, Vector3(px, 8.0, -48.0), Vector3(1.6, 16.0, 1.8), Color(0.88, 0.90, 0.94), false)
	# Stylized palm silhouettes
	var palm_spots := [
		Vector3(-18.0, 0.0, -8.0), Vector3(-26.0, 0.0, -18.0),
		Vector3(19.0, 0.0, -10.0), Vector3(28.0, 0.0, -20.0),
		Vector3(-10.0, 0.0, -26.0), Vector3(12.0, 0.0, -28.0),
	]
	for p in palm_spots:
		_add_palm(root, p)


static func _build_rockies(root: Node3D) -> void:
	# Jagged snow-capped mountain range wall to the west/north
	var peaks := [
		{"pos": Vector3(-55.0, 26.0, -68.0), "r": 26.0, "h": 58.0},
		{"pos": Vector3(-24.0, 32.0, -78.0), "r": 30.0, "h": 72.0},
		{"pos": Vector3(12.0, 28.0, -74.0), "r": 28.0, "h": 64.0},
		{"pos": Vector3(48.0, 22.0, -66.0), "r": 24.0, "h": 52.0},
		{"pos": Vector3(-68.0, 20.0, -34.0), "r": 22.0, "h": 46.0},
	]
	for pk in peaks:
		_add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.32, 0.36, 0.44), Color(0.92, 0.96, 1.0))
	# Stylized pine clusters
	var pine_spots := [
		Vector3(-16.0, 0.0, -18.0), Vector3(-22.0, 0.0, -28.0),
		Vector3(18.0, 0.0, -16.0), Vector3(26.0, 0.0, -24.0),
		Vector3(-12.0, 0.0, -38.0), Vector3(14.0, 0.0, -36.0),
	]
	for p in pine_spots:
		_add_pine(root, p)


static func _build_pacific_nw(root: Node3D) -> void:
	# Puget Sound water inlet
	_add_water_plane(root, Vector3(-42.0, -0.5, -40.0), Vector2(120.0, 160.0), Color(0.14, 0.32, 0.40, 0.86))
	# Distant volcanic snow peak silhouette
	_add_mountain_peak(root, Vector3(46.0, 30.0, -82.0), 34.0, 74.0, Color(0.28, 0.32, 0.36), Color(0.90, 0.93, 0.96))
	# Evergreen hillside trees
	for i in range(8):
		var angle := float(i) * 0.78
		var pos := Vector3(cos(angle) * 26.0 + 10.0, 0.0, sin(angle) * 22.0 - 24.0)
		_add_pine(root, pos)


static func _build_desert_canyon(root: Node3D, neon_strip: bool) -> void:
	var mesa_col := Color(0.76, 0.36, 0.22)
	var mesas := [
		{"pos": Vector3(-38.0, 8.0, -44.0), "size": Vector3(28.0, 16.0, 18.0)},
		{"pos": Vector3(36.0, 10.0, -48.0), "size": Vector3(32.0, 20.0, 20.0)},
		{"pos": Vector3(0.0, 12.0, -68.0), "size": Vector3(54.0, 24.0, 22.0)},
	]
	for m in mesas:
		_add_box(root, m["pos"], m["size"], mesa_col, false)
	if neon_strip:
		for nx in [-14.0, 14.0]:
			_add_emissive_pillar(root, Vector3(nx, 6.0, -24.0), Color(1.0, 0.16, 0.62))


static func _build_california_coast(root: Node3D) -> void:
	_add_water_plane(root, Vector3(-52.0, -0.8, -32.0), Vector2(120.0, 160.0), Color(0.08, 0.42, 0.68, 0.85))
	# Golden bridge silhouette
	_add_box(root, Vector3(-28.0, 6.0, -52.0), Vector3(68.0, 1.0, 6.0), Color(0.84, 0.26, 0.18), false)
	for px in [-42.0, -14.0]:
		_add_box(root, Vector3(px, 14.0, -52.0), Vector3(1.8, 28.0, 2.0), Color(0.88, 0.30, 0.20), false)
	for p in [Vector3(16.0, 0.0, -16.0), Vector3(24.0, 0.0, -26.0)]:
		_add_palm(root, p)


static func _build_great_lakes_skyline(root: Node3D) -> void:
	_add_water_plane(root, Vector3(48.0, -0.5, -36.0), Vector2(120.0, 160.0), Color(0.16, 0.36, 0.56, 0.84))
	for i in range(5):
		var h := 22.0 + float((i * 11) % 24)
		_add_box(root, Vector3(-36.0 + float(i) * 14.0, h * 0.5, -58.0), Vector3(10.0, h, 10.0), Color(0.18, 0.24, 0.34), false)


static func _build_texas_plains(root: Node3D) -> void:
	_add_box(root, Vector3(0.0, 5.0, -68.0), Vector3(88.0, 10.0, 20.0), Color(0.68, 0.52, 0.34), false)
	# Energy / oil rig silhouettes
	for rx in [-28.0, 28.0]:
		_add_box(root, Vector3(rx, 8.0, -30.0), Vector3(2.4, 16.0, 2.4), Color(0.28, 0.24, 0.20), false)
		_add_box(root, Vector3(rx, 16.5, -30.0), Vector3(6.5, 1.4, 1.4), Color(0.95, 0.55, 0.16), false)


static func _build_new_england_harbor(root: Node3D) -> void:
	_add_water_plane(root, Vector3(42.0, -0.5, -42.0), Vector2(120.0, 150.0), Color(0.12, 0.28, 0.42, 0.85))
	# Red-brick harbor warehouse silhouettes
	for bx in [-26.0, -8.0]:
		_add_box(root, Vector3(bx, 6.0, -52.0), Vector3(14.0, 12.0, 10.0), Color(0.52, 0.22, 0.18), false)


static func _build_capitol_plaza(root: Node3D) -> void:
	# Monumental white marble obelisk & columns
	_add_box(root, Vector3(0.0, 22.0, -64.0), Vector3(6.0, 44.0, 6.0), Color(0.90, 0.90, 0.92), false)
	for cx in [-18.0, -9.0, 9.0, 18.0]:
		_add_box(root, Vector3(cx, 5.5, -52.0), Vector3(2.0, 11.0, 2.0), Color(0.86, 0.86, 0.88), false)


static func _build_alaska_fjord(root: Node3D) -> void:
	_add_water_plane(root, Vector3(0.0, -0.6, -54.0), Vector2(220.0, 150.0), Color(0.08, 0.34, 0.52, 0.88))
	var glacier_peaks := [
		{"pos": Vector3(-52.0, 26.0, -72.0), "r": 28.0, "h": 62.0},
		{"pos": Vector3(0.0, 32.0, -82.0), "r": 32.0, "h": 76.0},
		{"pos": Vector3(52.0, 24.0, -68.0), "r": 26.0, "h": 58.0},
	]
	for pk in glacier_peaks:
		_add_mountain_peak(root, pk["pos"], float(pk["r"]), float(pk["h"]), Color(0.42, 0.62, 0.78), Color(0.94, 0.98, 1.0))
	for px in [-20.0, 20.0]:
		_add_emissive_pillar(root, Vector3(px, 18.0, -66.0), Color(0.22, 0.95, 0.62))


static func _build_hawaii_caldera(root: Node3D) -> void:
	_add_water_plane(root, Vector3(0.0, -0.8, -48.0), Vector2(240.0, 180.0), Color(0.06, 0.52, 0.76, 0.86))
	_add_mountain_peak(root, Vector3(0.0, 20.0, -66.0), 36.0, 44.0, Color(0.22, 0.18, 0.16), Color(0.96, 0.36, 0.10))
	_add_emissive_pillar(root, Vector3(0.0, 28.0, -66.0), Color(1.0, 0.38, 0.08))
	for p in [Vector3(-18.0, 0.0, -14.0), Vector3(18.0, 0.0, -14.0), Vector3(-24.0, 0.0, -24.0), Vector3(24.0, 0.0, -24.0)]:
		_add_palm(root, p)


static func _build_bayou_swamp(root: Node3D) -> void:
	_add_water_plane(root, Vector3(0.0, -0.45, -36.0), Vector2(200.0, 140.0), Color(0.14, 0.32, 0.22, 0.82))
	for sx in [-22.0, 22.0]:
		_add_box(root, Vector3(sx, 2.2, -26.0), Vector3(9.0, 0.8, 7.0), Color(0.42, 0.28, 0.16), true)
		_add_box(root, Vector3(sx - 3.5, 0.8, -26.0), Vector3(0.6, 2.8, 0.6), Color(0.32, 0.20, 0.10), false)
		_add_box(root, Vector3(sx + 3.5, 0.8, -26.0), Vector3(0.6, 2.8, 0.6), Color(0.32, 0.20, 0.10), false)
	for p in [Vector3(-14.0, 0.0, -18.0), Vector3(14.0, 0.0, -18.0)]:
		_add_pine(root, p)


static func _build_prairie_wind(root: Node3D) -> void:
	_add_box(root, Vector3(0.0, -0.35, -36.0), Vector3(140.0, 0.4, 90.0), Color(0.76, 0.66, 0.34), true)
	# Grain silos & wind turbine masts
	for sx in [-30.0, 30.0]:
		_add_box(root, Vector3(sx, 6.0, -48.0), Vector3(5.0, 12.0, 5.0), Color(0.82, 0.84, 0.86), false)
	for tx in [-16.0, 16.0]:
		_add_box(root, Vector3(tx, 11.0, -56.0), Vector3(0.9, 22.0, 0.9), Color(0.92, 0.94, 0.96), false)
		_add_box(root, Vector3(tx, 22.0, -55.0), Vector3(10.0, 0.7, 0.5), Color(0.96, 0.98, 1.0), false)


static func _build_new_england_lighthouse(root: Node3D) -> void:
	_add_water_plane(root, Vector3(44.0, -0.5, -44.0), Vector2(130.0, 150.0), Color(0.10, 0.28, 0.44, 0.86))
	# Red & white striped lighthouse
	_add_box(root, Vector3(24.0, 7.0, -48.0), Vector3(4.5, 14.0, 4.5), Color(0.92, 0.92, 0.94), false)
	_add_box(root, Vector3(24.0, 11.0, -48.0), Vector3(4.7, 3.0, 4.7), Color(0.82, 0.16, 0.16), false)
	_add_emissive_pillar(root, Vector3(24.0, 15.5, -48.0), Color(1.0, 0.92, 0.45))


static func _build_appalachian_ridge(root: Node3D) -> void:
	var ridges := [
		{"pos": Vector3(-48.0, 14.0, -64.0), "r": 26.0, "h": 34.0},
		{"pos": Vector3(0.0, 18.0, -72.0), "r": 32.0, "h": 42.0},
		{"pos": Vector3(48.0, 13.0, -62.0), "r": 24.0, "h": 32.0},
	]
	for rg in ridges:
		_add_mountain_peak(root, rg["pos"], float(rg["r"]), float(rg["h"]), Color(0.22, 0.36, 0.28), Color(0.32, 0.48, 0.36))
	for p in [Vector3(-18.0, 0.0, -20.0), Vector3(18.0, 0.0, -20.0), Vector3(-28.0, 0.0, -34.0), Vector3(28.0, 0.0, -34.0)]:
		_add_pine(root, p)


static func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.85
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		mi.position = Vector3.ZERO
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		body.add_child(cs)
		parent.add_child(body)
	else:
		parent.add_child(mi)


static func _add_water_plane(parent: Node3D, pos: Vector3, sz: Vector2, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.18
	mat.metallic = 0.25
	pm.material = mat
	mi.mesh = pm
	mi.position = pos
	parent.add_child(mi)


static func _add_mountain_peak(parent: Node3D, pos: Vector3, radius: float, height: float, rock_col: Color, snow_col: Color) -> void:
	var rock := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.18
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 7
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = rock_col
	rmat.roughness = 0.95
	cyl.material = rmat
	rock.mesh = cyl
	rock.position = pos
	parent.add_child(rock)

	var cap := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.5
	scyl.bottom_radius = radius * 0.42
	scyl.height = height * 0.34
	scyl.radial_segments = 7
	var smat := StandardMaterial3D.new()
	smat.albedo_color = snow_col
	smat.roughness = 0.72
	scyl.material = smat
	cap.mesh = scyl
	cap.position = pos + Vector3(0.0, height * 0.38, 0.0)
	parent.add_child(cap)


static func _add_pine(parent: Node3D, pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.22
	tm.bottom_radius = 0.30
	tm.height = 3.0
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.32, 0.20, 0.12)
	tm.material = tmat
	trunk.mesh = tm
	trunk.position = pos + Vector3(0.0, 1.5, 0.0)
	parent.add_child(trunk)

	var crown := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 2.0
	cm.height = 5.5
	cm.radial_segments = 6
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.10, 0.34, 0.20)
	cmat.roughness = 0.9
	cm.material = cmat
	crown.mesh = cm
	crown.position = pos + Vector3(0.0, 4.8, 0.0)
	parent.add_child(crown)


static func _add_palm(parent: Node3D, pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.18
	tm.bottom_radius = 0.30
	tm.height = 7.0
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.48, 0.36, 0.22)
	tm.material = tmat
	trunk.mesh = tm
	trunk.position = pos + Vector3(0.0, 3.5, 0.0)
	parent.add_child(trunk)

	var fronds := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 2.1
	fm.height = 1.1
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.18, 0.62, 0.28)
	fmat.roughness = 0.85
	fm.material = fmat
	fronds.mesh = fm
	fronds.position = pos + Vector3(0.0, 7.1, 0.0)
	parent.add_child(fronds)


static func _build_gateway_arch(root: Node3D, pos: Vector3) -> void:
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


static func _build_red_rock_arch(root: Node3D, pos: Vector3) -> void:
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


## Spawns a lightweight live State Environmental Twist trigger node.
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

	_add_emissive_pillar(twist_root, Vector3(-12.0, 2.5, -6.0), col)
	_add_emissive_pillar(twist_root, Vector3(12.0, 2.5, -6.0), col)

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


static func _add_emissive_pillar(parent: Node3D, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 12.0, 1.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.8
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
