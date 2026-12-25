class_name ScrapyardHub
extends Node3D

## Playable Home Base Hub: "The Scrapyard Garage"
## Compact walkable 3D garage & courtyard featuring 4 interactive zones:
##   1. Vehicle Bay (Hover Bike, Frontier Rover, VTOL Skimmer on illuminated pads)
##   2. Cyber-President Trophy Hall (50-state liberation wall + up to 6 patrolling presidents)
##   3. Workbench & Cosmetics Terminal (Weapon Workbench, Skill Tree, Cosmetics)
##   4. Live DPS Firing Range (3 armored dummies + live 5s DPS scoreboard + Reset)
## Uses Forward Plus styling with Laptop Low scaling via CombatJuice.is_high_quality().

signal gauntlet_requested()
signal war_room_map_requested()
signal workbench_requested()
signal skill_tree_requested()
signal cosmetics_requested()
signal sidekick_selector_requested()

const HOVER_BIKE_SCENE: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const FRONTIER_ROVER_SCRIPT: Script = preload("res://core/vehicles/frontier_rover.gd")
const VTOL_SKIMMER_SCRIPT: Script = preload("res://core/vehicles/vtol_skimmer.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")

const FLOOR_HALF_W: float = 30.0
const FLOOR_HALF_D: float = 28.0
const DPS_WINDOW_SEC: float = 5.0
const MAX_LOUNGE_PRESIDENTS: int = 6

const VEHICLE_PAD_SPECS: Array[Dictionary] = [
	{"id": "hover_bike", "label": "HOVER BIKE", "sub": "Fast Recon Speeder  |  [E] Test-Drive", "pos": Vector3(-18.5, 0.0, -7.5), "yaw_deg": 90.0, "color": Color(0.18, 0.92, 1.0)},
	{"id": "frontier_rover", "label": "FRONTIER ROVER", "sub": "Armored 4x4 + Autocannon  |  [E] Test-Drive", "pos": Vector3(-18.5, 0.0, 0.0), "yaw_deg": 90.0, "color": Color(1.0, 0.72, 0.18)},
	{"id": "vtol_skimmer", "label": "VTOL SKIMMER", "sub": "3D Hover Flight Craft  |  [E] Test-Drive", "pos": Vector3(-18.5, 0.0, 7.5), "yaw_deg": 90.0, "color": Color(0.32, 1.0, 0.64)},
]

const STATE_CODES: Array[String] = [
	"AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA",
	"HI", "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD",
	"MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ",
	"NM", "NY", "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC",
	"SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV", "WI", "WY",
]

const STATE_CODE_TO_HUB: Dictionary = {
	"AL": "al_birmingham", "AK": "ak_anchorage", "AZ": "az_phoenix", "AR": "ar_littlerock",
	"CA": "ca_la", "CO": "co_denver", "CT": "ct_hartford", "DE": "de_dover",
	"FL": "fl_miami", "GA": "ga_atlanta", "HI": "hi_honolulu", "ID": "id_boise",
	"IL": "il_chicago", "IN": "in_indy", "IA": "ia_desmoines", "KS": "ks_wichita",
	"KY": "ky_louisville", "LA": "la_nola", "ME": "me_portland", "MD": "md_baltimore",
	"MA": "ma_boston", "MI": "mi_detroit", "MN": "mn_twincities", "MS": "ms_jackson",
	"MO": "mo_stlouis", "MT": "mt_bozeman", "NE": "ne_omaha", "NV": "nv_vegas",
	"NH": "nh_manchester", "NJ": "nj_newark", "NM": "nm_albuquerque", "NY": "nyc_spire",
	"NC": "nc_charlotte", "ND": "nd_fargo", "OH": "oh_columbus", "OK": "ok_okc",
	"OR": "or_portland", "PA": "pa_philly", "RI": "ri_providence", "SC": "sc_charleston",
	"SD": "sd_rapidcity", "TN": "tn_nashville", "TX": "tx_houston", "UT": "ut_slc",
	"VT": "vt_burlington", "VA": "va_richmond", "WA": "wa_seattle", "WV": "wv_charleston",
	"WI": "wi_milwaukee", "WY": "wy_jackson",
}

var spawn_point: Vector3 = Vector3(0.0, 1.15, 11.5)

var _parked_vehicles: Array[Node3D] = []
var _lounge_presidents: Array[HubPresidentNPC] = []
var _state_plaques: Dictionary = {}
var _trophy_header_label: Label3D = null
var _dummies: Array[HubTargetDummy] = []

# Live DPS telemetry
var _hit_history: Array[Dictionary] = []
var _last_hit_text: String = "--"
var _peak_crit: float = 0.0
var _last_combo_text: String = "None"
var _last_combo_color: Color = Color(0.75, 0.85, 0.96)
var _scoreboard_label_3d: Label3D = null

# Hub UI layers
var _range_hud_layer: CanvasLayer = null
var _hud_last_hit: Label = null
var _hud_dps: Label = null
var _hud_peak_crit: Label = null
var _hud_combo: Label = null
var _terminal_popup_layer: CanvasLayer = null
var _is_high_quality: bool = true


func _ready() -> void:
	name = "ScrapyardGarage"
	add_to_group("scrapyard_hub")
	_is_high_quality = CombatJuice.is_high_quality()

	_build_garage_shell()
	_build_lighting()
	_build_vehicle_bay()
	_build_trophy_hall()
	_build_workbench_and_terminals()
	_build_firing_range()
	_build_range_hud()
	_build_terminal_popup()

	refresh_trophy_hall()
	_refresh_dps_readout()


func _exit_tree() -> void:
	cleanup()


func cleanup() -> void:
	if _range_hud_layer != null and is_instance_valid(_range_hud_layer):
		_range_hud_layer.queue_free()
	_range_hud_layer = null
	if _terminal_popup_layer != null and is_instance_valid(_terminal_popup_layer):
		_terminal_popup_layer.queue_free()
	_terminal_popup_layer = null
	_parked_vehicles.clear()
	_lounge_presidents.clear()
	_dummies.clear()


func is_popup_open() -> bool:
	return _terminal_popup_layer != null and is_instance_valid(_terminal_popup_layer) and _terminal_popup_layer.visible


func close_popups() -> void:
	if _terminal_popup_layer != null and is_instance_valid(_terminal_popup_layer):
		_terminal_popup_layer.visible = false


func _process(delta: float) -> void:
	_prune_dps_history()
	for p in _lounge_presidents:
		if p != null and is_instance_valid(p):
			p.tick_patrol(delta)
	_refresh_dps_readout()


# ---------------------------------------------------------------------------
# Garage Shell & Courtyard Architecture
# ---------------------------------------------------------------------------

func _build_garage_shell() -> void:
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.18, 0.20, 0.23)
	concrete_mat.roughness = 0.80
	concrete_mat.metallic = 0.14

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.13, 0.15, 0.19)
	wall_mat.roughness = 0.72
	wall_mat.metallic = 0.28

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.09, 0.11, 0.14)
	steel_mat.metallic = 0.82
	steel_mat.roughness = 0.34

	var stripe_amber := StandardMaterial3D.new()
	stripe_amber.albedo_color = Color(1.0, 0.68, 0.16)
	stripe_amber.emission_enabled = true
	stripe_amber.emission = Color(1.0, 0.64, 0.12)
	stripe_amber.emission_energy_multiplier = 1.6 if _is_high_quality else 0.9

	var stripe_cyan := StandardMaterial3D.new()
	stripe_cyan.albedo_color = Color(0.16, 0.88, 1.0)
	stripe_cyan.emission_enabled = true
	stripe_cyan.emission = Color(0.16, 0.88, 1.0)
	stripe_cyan.emission_energy_multiplier = 1.8 if _is_high_quality else 0.9

	# Solid courtyard + garage floor
	_add_solid_box("GarageFloor", Vector3(FLOOR_HALF_W * 2.0, 1.0, FLOOR_HALF_D * 2.0), Vector3(0.0, -0.5, 0.0), concrete_mat)

	# Perimeter walls (open sky courtyard feel with industrial corrugated parapet)
	var wall_h := 5.8
	_add_solid_box("NorthWall", Vector3(FLOOR_HALF_W * 2.0, 8.6, 1.2), Vector3(0.0, 4.3, -FLOOR_HALF_D), wall_mat)
	_add_solid_box("SouthWall", Vector3(FLOOR_HALF_W * 2.0, wall_h, 1.2), Vector3(0.0, wall_h * 0.5, FLOOR_HALF_D), wall_mat)
	_add_solid_box("WestWall", Vector3(1.2, 8.0, FLOOR_HALF_D * 2.0), Vector3(-FLOOR_HALF_W, 4.0, 0.0), wall_mat)
	_add_solid_box("EastWall", Vector3(1.2, 8.0, FLOOR_HALF_D * 2.0), Vector3(FLOOR_HALF_W, 4.0, 0.0), wall_mat)

	# Structural steel roof trusses spanning garage wings (keeps central courtyard bright and open)
	for z_pos in [-24.0, -14.0, -4.0, 6.0]:
		_add_visual_box("WestCanopyBeam_%d" % int(z_pos), Vector3(19.0, 0.55, 0.65), Vector3(-20.0, 7.6, z_pos), steel_mat)
		_add_visual_box("EastCanopyBeam_%d" % int(z_pos), Vector3(20.0, 0.55, 0.65), Vector3(19.5, 7.6, z_pos), steel_mat)

	# North Trophy Hall roof overhang + neon fascia bar
	_add_visual_box("TrophyCanopy", Vector3(30.0, 0.5, 11.0), Vector3(0.0, 8.1, -22.5), steel_mat)
	_add_visual_box("TrophyNeonTrim", Vector3(29.0, 0.16, 0.2), Vector3(0.0, 7.75, -17.0), stripe_cyan)

	# Floor guidance stripes separating zones
	_add_visual_box("LaneWest", Vector3(0.25, 0.03, 30.0), Vector3(-11.0, 0.02, -2.0), stripe_amber)
	_add_visual_box("LaneEast", Vector3(0.25, 0.03, 30.0), Vector3(7.0, 0.02, -2.0), stripe_cyan)
	_add_visual_box("LaneNorth", Vector3(20.0, 0.03, 0.25), Vector3(-2.0, 0.02, -11.5), stripe_cyan)

	# Overhead garage sign
	var sign_lbl := Label3D.new()
	sign_lbl.text = "THE SCRAPYARD GARAGE"
	sign_lbl.font_size = 64
	sign_lbl.pixel_size = 0.012
	sign_lbl.outline_size = 10
	sign_lbl.modulate = Color(1.0, 0.80, 0.24)
	sign_lbl.position = Vector3(0.0, 7.1, -26.8)
	add_child(sign_lbl)

	# Zone arches / signposts for fast visual orientation
	_add_zone_sign("VEHICLE BAY\nTest-Drive [E]", Vector3(-18.5, 4.9, -12.8), Color(0.18, 0.92, 1.0))
	_add_zone_sign("TROPHY HALL\n50-State Wall & Presidents", Vector3(0.0, 6.2, -16.8), Color(1.0, 0.84, 0.30))
	_add_zone_sign("LIVE DPS RANGE\nTest Loadout & Combos", Vector3(17.5, 5.2, -12.0), Color(1.0, 0.48, 0.20))
	_add_zone_sign("WORKBENCH & DEPLOY", Vector3(-8.5, 4.0, 14.5), Color(0.32, 1.0, 0.64))

	# Compact corner shipping containers / scrapyard props for silhouette depth
	var crate_orange := StandardMaterial3D.new()
	crate_orange.albedo_color = Color(0.72, 0.30, 0.12)
	crate_orange.roughness = 0.62
	crate_orange.metallic = 0.25
	var crate_teal := StandardMaterial3D.new()
	crate_teal.albedo_color = Color(0.12, 0.36, 0.44)
	crate_teal.roughness = 0.60
	crate_teal.metallic = 0.28
	_add_solid_box("ScrapContainerSW", Vector3(6.0, 2.8, 2.6), Vector3(-25.5, 1.4, 18.0), crate_orange)
	_add_solid_box("ScrapContainerSE", Vector3(5.6, 2.8, 2.6), Vector3(24.5, 1.4, 18.5), crate_teal)
	_add_solid_box("ToolStackNW", Vector3(2.8, 2.2, 2.2), Vector3(-26.8, 1.1, -22.5), crate_teal)


func _build_lighting() -> void:
	var light_specs := [
		{"pos": Vector3(-16.0, 6.8, 0.0), "color": Color(0.35, 0.88, 1.0), "energy": 3.0, "range": 22.0},
		{"pos": Vector3(0.0, 6.8, -20.0), "color": Color(1.0, 0.82, 0.48), "energy": 3.2, "range": 24.0},
		{"pos": Vector3(16.5, 6.8, -6.0), "color": Color(1.0, 0.66, 0.36), "energy": 2.8, "range": 24.0},
		{"pos": Vector3(-4.0, 6.2, 12.0), "color": Color(0.45, 0.96, 0.82), "energy": 2.4, "range": 20.0},
	]
	var max_lights := light_specs.size() if _is_high_quality else 2
	for i in range(max_lights):
		var spec: Dictionary = light_specs[i]
		var l := OmniLight3D.new()
		l.position = spec["pos"] as Vector3
		l.light_color = spec["color"] as Color
		l.light_energy = float(spec["energy"]) if _is_high_quality else float(spec["energy"]) * 0.72
		l.omni_range = float(spec["range"])
		l.shadow_enabled = false
		add_child(l)


# ---------------------------------------------------------------------------
# Zone 1: Vehicle Bay
# ---------------------------------------------------------------------------

func _build_vehicle_bay() -> void:
	for spec in VEHICLE_PAD_SPECS:
		var pos: Vector3 = spec["pos"] as Vector3
		var accent: Color = spec["color"] as Color
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.11, 0.13, 0.17)
		base_mat.metallic = 0.80
		base_mat.roughness = 0.32

		var pad := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 2.9
		cm.bottom_radius = 3.1
		cm.height = 0.14
		cm.material = base_mat
		pad.mesh = cm
		pad.position = pos + Vector3(0.0, 0.07, 0.0)
		add_child(pad)

		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.albedo_color = accent
		ring_mat.emission_enabled = true
		ring_mat.emission = accent
		ring_mat.emission_energy_multiplier = 2.4 if _is_high_quality else 1.2

		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 2.68
		tm.outer_radius = 2.92
		tm.material = ring_mat
		ring.mesh = tm
		ring.position = pos + Vector3(0.0, 0.16, 0.0)
		add_child(ring)

		var plaque := Label3D.new()
		plaque.text = "%s\n%s" % [str(spec["label"]), str(spec["sub"])]
		plaque.position = pos + Vector3(3.4, 1.55, 0.0)
		plaque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		plaque.font_size = 24
		plaque.pixel_size = 0.0068
		plaque.outline_size = 6
		plaque.modulate = accent
		add_child(plaque)

	reset_parked_vehicles()

	var reset_term := HubInteractTerminal.new()
	reset_term.setup("RESET VEHICLES", "[E] Recall Parked Vehicles to Pads", Color(0.18, 0.92, 1.0), reset_parked_vehicles)
	reset_term.position = Vector3(-13.2, 0.0, 11.2)
	add_child(reset_term)


func reset_parked_vehicles() -> void:
	for v in _parked_vehicles:
		if v != null and is_instance_valid(v):
			if v.get("_rider") != null and v.has_method("_dismount"):
				v.call("_dismount")
			v.queue_free()
	_parked_vehicles.clear()

	for spec in VEHICLE_PAD_SPECS:
		var vid := str(spec["id"])
		var pos: Vector3 = spec["pos"] as Vector3
		var yaw_deg := float(spec["yaw_deg"])
		var veh: Node3D = null
		match vid:
			"hover_bike":
				if HOVER_BIKE_SCENE != null:
					veh = HOVER_BIKE_SCENE.instantiate() as Node3D
					veh.position = pos + Vector3(0.0, 0.72, 0.0)
			"frontier_rover":
				veh = FRONTIER_ROVER_SCRIPT.new() as Node3D
				veh.position = pos + Vector3(0.0, 0.95, 0.0)
			"vtol_skimmer":
				veh = VTOL_SKIMMER_SCRIPT.new() as Node3D
				veh.position = pos + Vector3(0.0, 1.35, 0.0)
		if veh != null:
			veh.name = "HubParked_%s" % vid
			veh.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			add_child(veh)
			_parked_vehicles.append(veh)


# ---------------------------------------------------------------------------
# Zone 2: Cyber-President Trophy Hall
# ---------------------------------------------------------------------------

func _build_trophy_hall() -> void:
	# Angled sleek display backing frame on the North wall
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.06, 0.09, 0.14)
	frame_mat.metallic = 0.78
	frame_mat.roughness = 0.30
	_add_solid_box("TrophyWallBacking", Vector3(22.5, 6.2, 0.45), Vector3(0.0, 3.3, -26.5), frame_mat)

	_trophy_header_label = Label3D.new()
	_trophy_header_label.text = "0 / 50 STATES LIBERATED  •  0 / 45 PRESIDENTS UNLOCKED"
	_trophy_header_label.font_size = 30
	_trophy_header_label.pixel_size = 0.0082
	_trophy_header_label.outline_size = 6
	_trophy_header_label.modulate = Color(1.0, 0.86, 0.32)
	_trophy_header_label.position = Vector3(0.0, 5.95, -26.15)
	add_child(_trophy_header_label)

	# 10x5 grid of glowing state liberation plaques
	var cols := 10
	var spacing_x := 2.05
	var spacing_y := 0.94
	var start_x := -((float(cols - 1)) * spacing_x) * 0.5
	var start_y := 4.95
	for i in range(STATE_CODES.size()):
		var code := STATE_CODES[i]
		var col_idx := i % cols
		var row_idx := i / cols
		var plaque_pos := Vector3(start_x + float(col_idx) * spacing_x, start_y - float(row_idx) * spacing_y, -26.15)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.75, 0.72, 0.14)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.08, 0.10)
		mat.emission_enabled = true
		mat.emission = Color(0.45, 0.12, 0.14)
		mat.emission_energy_multiplier = 0.55
		bm.material = mat
		mi.mesh = bm
		mi.position = plaque_pos
		add_child(mi)

		var lbl := Label3D.new()
		lbl.text = code
		lbl.font_size = 32
		lbl.pixel_size = 0.0082
		lbl.outline_size = 5
		lbl.position = plaque_pos + Vector3(0.0, 0.0, 0.10)
		lbl.modulate = Color(0.85, 0.56, 0.56)
		add_child(lbl)

		_state_plaques[code] = {"mesh": mi, "mat": mat, "label": lbl}

	# Sidekick Swap Terminal in front of the Trophy Hall
	var sk_term := HubInteractTerminal.new()
	sk_term.setup("SIDEKICK ROSTER", "[E] Swap Active Combat Sidekick", Color(1.0, 0.84, 0.30), func() -> void:
		sidekick_selector_requested.emit()
	)
	sk_term.position = Vector3(-5.8, 0.0, -16.8)
	add_child(sk_term)


func refresh_trophy_hall() -> void:
	var liberated_hubs: Array = []
	var completed_100: Array = []
	var unlocked_ids: Array = ["scrapjaw", "patch9", "bastionx"]
	var unlocked_pres_count := 0

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.get("completed_mission_hubs") is Array:
			liberated_hubs = sm.get("completed_mission_hubs") as Array
		if sm.get("completed_100_states") is Array:
			completed_100 = sm.get("completed_100_states") as Array
		if sm.get("unlocked_sidekicks") is Array:
			unlocked_ids = sm.get("unlocked_sidekicks") as Array
		if sm.has_method("get_unlocked_president_count"):
			unlocked_pres_count = int(sm.call("get_unlocked_president_count"))

	var lib_count := 0
	for code in STATE_CODES:
		var hub_id := str(STATE_CODE_TO_HUB.get(code, ""))
		var is_100 := completed_100.has(code)
		var is_lib := is_100 or (not hub_id.is_empty() and liberated_hubs.has(hub_id))
		if is_lib:
			lib_count += 1
		var entry: Dictionary = _state_plaques.get(code, {})
		if entry.is_empty():
			continue
		var mat := entry["mat"] as StandardMaterial3D
		var lbl := entry["label"] as Label3D
		if is_100:
			mat.albedo_color = Color(0.95, 0.78, 0.18)
			mat.emission = Color(1.0, 0.84, 0.24)
			mat.emission_energy_multiplier = 2.4 if _is_high_quality else 1.2
			lbl.modulate = Color(1.0, 0.96, 0.72)
		elif is_lib:
			mat.albedo_color = Color(0.10, 0.62, 0.78)
			mat.emission = Color(0.18, 0.90, 1.0)
			mat.emission_energy_multiplier = 1.9 if _is_high_quality else 1.0
			lbl.modulate = Color(0.86, 0.98, 1.0)
		else:
			mat.albedo_color = Color(0.24, 0.08, 0.10)
			mat.emission = Color(0.45, 0.10, 0.12)
			mat.emission_energy_multiplier = 0.45
			lbl.modulate = Color(0.75, 0.48, 0.50)

	if _trophy_header_label != null:
		_trophy_header_label.text = "%d / 50 STATES LIBERATED  •  %d / %d PRESIDENTS UNLOCKED" % [
			lib_count,
			unlocked_pres_count,
			SidekickCatalogScript.get_president_count(),
		]

	_respawn_lounge_presidents(unlocked_ids)


func _respawn_lounge_presidents(unlocked_ids: Array) -> void:
	for p in _lounge_presidents:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_lounge_presidents.clear()

	SidekickCatalogScript.ensure_loaded()
	var pres_specs: Array[Dictionary] = []
	for uid in unlocked_ids:
		var sid := str(uid).to_lower().strip_edges()
		if SidekickCatalogScript.is_president(sid):
			var spec := SidekickCatalogScript.get_sidekick(sid)
			if not spec.is_empty():
				pres_specs.append(spec)
				if pres_specs.size() >= MAX_LOUNGE_PRESIDENTS:
					break

	# Friendly placeholder info plaque when no presidents are unlocked yet
	var existing_empty := get_node_or_null("EmptyTrophyNote")
	if existing_empty != null:
		existing_empty.queue_free()
	if pres_specs.is_empty():
		var note := Label3D.new()
		note.name = "EmptyTrophyNote"
		note.text = "Defend US Landmarks to summon\nCyber-Presidents to your Trophy Hall!"
		note.position = Vector3(0.0, 1.85, -20.5)
		note.font_size = 24
		note.pixel_size = 0.0075
		note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		note.modulate = Color(0.76, 0.86, 0.98)
		add_child(note)
		return

	var base_positions := [
		Vector3(-6.2, 0.0, -21.2),
		Vector3(-3.2, 0.0, -22.4),
		Vector3(0.0, 0.0, -21.0),
		Vector3(3.2, 0.0, -22.4),
		Vector3(6.2, 0.0, -21.2),
		Vector3(0.0, 0.0, -18.2),
	]
	for i in range(pres_specs.size()):
		var spec := pres_specs[i]
		var npc := HubPresidentNPC.new()
		npc.setup(spec, base_positions[i % base_positions.size()], float(i) * 1.1)
		add_child(npc)
		_lounge_presidents.append(npc)


# ---------------------------------------------------------------------------
# Zone 3: Workbench, Cosmetics & Mode Launch Terminals
# ---------------------------------------------------------------------------

func _build_workbench_and_terminals() -> void:
	# Workbench physical desk + glow strips
	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.14, 0.17, 0.22)
	bench_mat.metallic = 0.72
	bench_mat.roughness = 0.36
	_add_solid_box("WorkbenchDesk", Vector3(4.2, 1.05, 1.6), Vector3(-9.5, 0.525, 14.5), bench_mat)

	var wb_term := HubInteractTerminal.new()
	wb_term.setup("WORKBENCH &\nCOSMETICS", "[E] Open Workbench, Skill Tree & Cosmetics", Color(0.32, 1.0, 0.64), _open_terminal_popup)
	wb_term.position = Vector3(-9.5, 0.0, 12.6)
	add_child(wb_term)

	var gauntlet_term := HubInteractTerminal.new()
	gauntlet_term.setup("HARVESTER\nGAUNTLET", "[E] Launch Endless Wave & Boss Rush", Color(1.0, 0.32, 0.36), func() -> void:
		gauntlet_requested.emit()
	)
	gauntlet_term.position = Vector3(0.0, 0.0, 18.2)
	add_child(gauntlet_term)

	var map_term := HubInteractTerminal.new()
	map_term.setup("50-STATE\nWAR-ROOM MAP", "[E] Open Map & Deploy to a State", Color(0.20, 0.90, 1.0), func() -> void:
		war_room_map_requested.emit()
	)
	map_term.position = Vector3(6.2, 0.0, 18.2)
	add_child(map_term)


func _build_terminal_popup() -> void:
	_terminal_popup_layer = CanvasLayer.new()
	_terminal_popup_layer.name = "HubWorkbenchPopup"
	_terminal_popup_layer.layer = 34
	_terminal_popup_layer.visible = false
	add_child(_terminal_popup_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_terminal_popup_layer.add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.56)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_close_terminal_popup_to_play()
	)
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -220.0
	panel.offset_right = 220.0
	panel.offset_top = -175.0
	panel.offset_bottom = 175.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.085, 0.14, 0.97)
	sb.border_color = Color(0.28, 1.0, 0.68, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "GARAGE TECH TERMINAL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = Color(0.32, 1.0, 0.68)
	vbox.add_child(title)

	var btn_wb := Button.new()
	btn_wb.text = "Weapon Workbench  [B]"
	btn_wb.custom_minimum_size = Vector2(0, 44)
	btn_wb.pressed.connect(func() -> void:
		close_popups()
		workbench_requested.emit()
	)
	vbox.add_child(btn_wb)

	var btn_sk := Button.new()
	btn_sk.text = "Skill Tree  [K]"
	btn_sk.custom_minimum_size = Vector2(0, 44)
	btn_sk.pressed.connect(func() -> void:
		close_popups()
		skill_tree_requested.emit()
	)
	vbox.add_child(btn_sk)

	var btn_cos := Button.new()
	btn_cos.text = "Chassis & Visor Cosmetics"
	btn_cos.custom_minimum_size = Vector2(0, 44)
	btn_cos.pressed.connect(func() -> void:
		close_popups()
		cosmetics_requested.emit()
	)
	vbox.add_child(btn_cos)

	var btn_close := Button.new()
	btn_close.text = "Close"
	btn_close.custom_minimum_size = Vector2(0, 36)
	btn_close.pressed.connect(_close_terminal_popup_to_play)
	vbox.add_child(btn_close)


func _open_terminal_popup() -> void:
	if _terminal_popup_layer != null:
		_terminal_popup_layer.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_terminal_popup_to_play() -> void:
	close_popups()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------------------
# Zone 4: Live DPS Firing Range
# ---------------------------------------------------------------------------

func _build_firing_range() -> void:
	# Waist-high shooting bench separating player stance from target lane
	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.16, 0.19, 0.24)
	bench_mat.metallic = 0.65
	bench_mat.roughness = 0.40
	_add_solid_box("RangeShootingBench", Vector3(14.0, 1.05, 0.9), Vector3(17.5, 0.525, 3.0), bench_mat)

	# Range safety backstop wall behind dummies
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.10, 0.12, 0.16)
	back_mat.roughness = 0.85
	_add_solid_box("RangeBackstop", Vector3(15.5, 5.2, 0.8), Vector3(17.5, 2.6, -15.5), back_mat)

	# Range distance stripes (5m, 10m, 15m)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(1.0, 0.55, 0.18)
	stripe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for dz in [-2.0, -7.0, -12.0]:
		_add_visual_box("RangeStripe_%d" % int(dz), Vector3(13.6, 0.03, 0.14), Vector3(17.5, 0.02, dz), stripe_mat)

	# Overhead digital scoreboard gantry
	var gantry_mat := StandardMaterial3D.new()
	gantry_mat.albedo_color = Color(0.05, 0.08, 0.12)
	gantry_mat.metallic = 0.82
	gantry_mat.roughness = 0.28
	_add_visual_box("ScoreboardPanel", Vector3(12.4, 2.1, 0.35), Vector3(17.5, 4.95, -11.5), gantry_mat)

	_scoreboard_label_3d = Label3D.new()
	_scoreboard_label_3d.text = "LAST HIT: --   |   5S DPS: 0.0\nPEAK CRIT: 0   |   COMBO: None"
	_scoreboard_label_3d.font_size = 28
	_scoreboard_label_3d.pixel_size = 0.0085
	_scoreboard_label_3d.outline_size = 6
	_scoreboard_label_3d.modulate = Color(0.24, 0.96, 1.0)
	_scoreboard_label_3d.position = Vector3(17.5, 4.95, -11.25)
	add_child(_scoreboard_label_3d)

	# 3 Armored Target Dummies
	var dummy_specs := [
		{"name": "Standard Trooper", "pos": Vector3(13.0, 0.0, -10.5), "bio": 450.0, "shield": 0.0, "armor": 0.0, "color": Color(0.86, 0.26, 0.24), "kind": "trooper"},
		{"name": "Shielded Heavy", "pos": Vector3(17.5, 0.0, -12.0), "bio": 350.0, "shield": 300.0, "armor": 220.0, "color": Color(0.20, 0.68, 1.0), "kind": "heavy"},
		{"name": "Boss Crit-Core", "pos": Vector3(22.0, 0.0, -13.2), "bio": 500.0, "shield": 250.0, "armor": 650.0, "color": Color(1.0, 0.72, 0.16), "kind": "boss_core"},
	]
	for spec in dummy_specs:
		var dummy := HubTargetDummy.new()
		dummy.setup(spec, self)
		dummy.position = spec["pos"] as Vector3
		add_child(dummy)
		_dummies.append(dummy)

	# In-world "Reset Dummies" kiosk button beside the shooting bench
	var reset_btn := HubInteractTerminal.new()
	reset_btn.setup("RESET\nDUMMIES", "[E] Reset Firing Range Dummies & DPS", Color(1.0, 0.48, 0.20), reset_firing_range)
	reset_btn.position = Vector3(11.4, 0.0, 4.8)
	add_child(reset_btn)


func _build_range_hud() -> void:
	_range_hud_layer = CanvasLayer.new()
	_range_hud_layer.name = "ScrapyardRangeHUD"
	_range_hud_layer.layer = 14
	add_child(_range_hud_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -350.0
	panel.offset_right = -18.0
	panel.offset_top = 86.0
	panel.offset_bottom = 248.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.075, 0.13, 0.86)
	sb.border_color = Color(1.0, 0.56, 0.20, 0.78)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	_range_hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "SCRAPYARD FIRING RANGE"
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.modulate = Color(1.0, 0.72, 0.24)
	vbox.add_child(hdr)

	_hud_last_hit = Label.new()
	_hud_last_hit.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_hud_last_hit)

	_hud_dps = Label.new()
	_hud_dps.add_theme_font_size_override("font_size", 13)
	_hud_dps.modulate = Color(0.24, 0.96, 1.0)
	vbox.add_child(_hud_dps)

	_hud_peak_crit = Label.new()
	_hud_peak_crit.add_theme_font_size_override("font_size", 12)
	_hud_peak_crit.modulate = Color(1.0, 0.86, 0.28)
	vbox.add_child(_hud_peak_crit)

	_hud_combo = Label.new()
	_hud_combo.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_hud_combo)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Dummies"
	reset_btn.custom_minimum_size = Vector2(0, 26)
	reset_btn.pressed.connect(reset_firing_range)
	vbox.add_child(reset_btn)


func record_dummy_hit(amount: float, element: int, is_crit: bool, combo_name: String = "", combo_color: Color = Color(1.0, 0.75, 0.2)) -> void:
	var now_sec := float(Time.get_ticks_msec()) / 1000.0
	_hit_history.append({"time": now_sec, "amount": amount})
	var elem_name := _element_name(element)
	_last_hit_text = "%d (%s%s)" % [int(round(amount)), elem_name, " CRIT!" if is_crit else ""]
	if is_crit and amount > _peak_crit:
		_peak_crit = amount
	if not combo_name.is_empty():
		_last_combo_text = combo_name
		_last_combo_color = combo_color
	_refresh_dps_readout()


func _prune_dps_history() -> void:
	var cutoff := float(Time.get_ticks_msec()) / 1000.0 - DPS_WINDOW_SEC
	while not _hit_history.is_empty() and float(_hit_history[0]["time"]) < cutoff:
		_hit_history.pop_front()


func _compute_live_dps() -> float:
	if _hit_history.is_empty():
		return 0.0
	var total := 0.0
	for h in _hit_history:
		total += float(h["amount"])
	return total / DPS_WINDOW_SEC


func _refresh_dps_readout() -> void:
	var dps := _compute_live_dps()
	if _scoreboard_label_3d != null:
		_scoreboard_label_3d.text = "LAST HIT: %s   |   5S DPS: %.1f\nPEAK CRIT: %d   |   COMBO: %s" % [
			_last_hit_text, dps, int(round(_peak_crit)), _last_combo_text,
		]
	if _hud_last_hit != null:
		_hud_last_hit.text = "Last Hit: %s" % _last_hit_text
	if _hud_dps != null:
		_hud_dps.text = "Live 5s DPS: %.1f" % dps
	if _hud_peak_crit != null:
		_hud_peak_crit.text = "Peak Crit: %d" % int(round(_peak_crit))
	if _hud_combo != null:
		_hud_combo.text = "Elemental Combo: %s" % _last_combo_text
		_hud_combo.modulate = _last_combo_color


func reset_firing_range() -> void:
	_hit_history.clear()
	_last_hit_text = "--"
	_peak_crit = 0.0
	_last_combo_text = "None"
	_last_combo_color = Color(0.75, 0.85, 0.96)
	for d in _dummies:
		if d != null and is_instance_valid(d):
			d.reset_vitals()
	_refresh_dps_readout()
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Firing Range Dummies & DPS Scoreboard Reset", 2.0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

static func _element_name(elem: int) -> String:
	match elem:
		DamageTypes.Element.INCENDIARY: return "FIRE"
		DamageTypes.Element.SHOCK: return "SHOCK"
		DamageTypes.Element.CORROSIVE: return "CORR"
		DamageTypes.Element.CRYO: return "CRYO"
		DamageTypes.Element.RADIATION: return "RAD"
		_: return "KIN"


func _add_solid_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	add_child(body)
	return body


func _add_visual_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	add_child(mi)
	return mi


func _add_zone_sign(text: String, pos: Vector3, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = 32
	lbl.pixel_size = 0.0085
	lbl.outline_size = 6
	lbl.modulate = color
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)


# ---------------------------------------------------------------------------
# Inner Classes (unique names, never shadow global class_names)
# ---------------------------------------------------------------------------

class HubInteractTerminal extends StaticBody3D:
	var _title: String = "TERMINAL"
	var _prompt: String = "[E] Interact"
	var _accent: Color = Color(0.2, 0.9, 1.0)
	var _callback: Callable = Callable()

	func setup(title_txt: String, prompt_txt: String, accent_col: Color, callback: Callable) -> void:
		_title = title_txt
		_prompt = prompt_txt
		_accent = accent_col
		_callback = callback

	func _ready() -> void:
		add_to_group("interactables")
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.1, 1.75, 0.85)
		col.shape = bs
		col.position = Vector3(0.0, 0.875, 0.0)
		add_child(col)

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.11, 0.14, 0.18)
		hull_mat.metallic = 0.78
		hull_mat.roughness = 0.30

		var screen_mat := StandardMaterial3D.new()
		screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		screen_mat.albedo_color = _accent
		screen_mat.emission_enabled = true
		screen_mat.emission = _accent
		screen_mat.emission_energy_multiplier = 2.0

		var ped := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.95, 1.25, 0.65)
		pm.material = hull_mat
		ped.mesh = pm
		ped.position = Vector3(0.0, 0.625, 0.0)
		add_child(ped)

		var scr := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.86, 0.54, 0.06)
		sm.material = screen_mat
		scr.mesh = sm
		scr.position = Vector3(0.0, 1.46, 0.14)
		scr.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
		add_child(scr)

		var lbl := Label3D.new()
		lbl.text = _title
		lbl.font_size = 24
		lbl.pixel_size = 0.0068
		lbl.outline_size = 5
		lbl.modulate = _accent
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, 2.25, 0.0)
		add_child(lbl)

	func get_interaction_prompt() -> String:
		return _prompt

	func set_highlighted(_enabled: bool) -> void:
		pass

	func interact(_actor: Node = null) -> String:
		if _callback.is_valid():
			_callback.call()
		return _title.replace("\n", " ") + " activated."


class HubPresidentNPC extends Node3D:
	var _anchor: Vector3 = Vector3.ZERO
	var _phase: float = 0.0
	var _spec: Dictionary = {}

	func setup(spec: Dictionary, anchor_pos: Vector3, phase_offset: float) -> void:
		_spec = spec
		_anchor = anchor_pos
		_phase = phase_offset
		position = anchor_pos

	func _ready() -> void:
		var accent: Color = _spec.get("accent", Color(0.24, 0.88, 1.0)) as Color
		var glb_path := SidekickCatalogScript.resolve_glb_path(str(_spec.get("id", "")))
		var built_model := false
		if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
			var model := GLBModelLoaderScript.load_glb(glb_path)
			if model != null:
				GLBModelLoaderScript.auto_scale_and_ground(model, float(_spec.get("target_height", 1.75)))
				add_child(model)
				built_model = true

		if not built_model:
			var hull_mat := StandardMaterial3D.new()
			hull_mat.albedo_color = Color(0.18, 0.22, 0.28)
			hull_mat.metallic = 0.72
			hull_mat.roughness = 0.30
			var glow_mat := StandardMaterial3D.new()
			glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow_mat.albedo_color = accent
			glow_mat.emission_enabled = true
			glow_mat.emission = accent
			glow_mat.emission_energy_multiplier = 2.0

			var torso := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.30
			tm.bottom_radius = 0.38
			tm.height = 1.25
			tm.material = hull_mat
			torso.mesh = tm
			torso.position = Vector3(0.0, 0.85, 0.0)
			add_child(torso)

			var head := MeshInstance3D.new()
			var hm := SphereMesh.new()
			hm.radius = 0.24
			hm.height = 0.48
			hm.material = hull_mat
			head.mesh = hm
			head.position = Vector3(0.0, 1.70, 0.0)
			add_child(head)

			var visor := MeshInstance3D.new()
			var vm := BoxMesh.new()
			vm.size = Vector3(0.32, 0.09, 0.14)
			vm.material = glow_mat
			visor.mesh = vm
			visor.position = Vector3(0.0, 1.72, 0.18)
			add_child(visor)

		var lbl := Label3D.new()
		lbl.text = "%s %s" % [str(_spec.get("number_label", "")), str(_spec.get("name", "PRESIDENT"))]
		lbl.font_size = 20
		lbl.pixel_size = 0.0065
		lbl.outline_size = 5
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = accent
		lbl.position = Vector3(0.0, 2.25, 0.0)
		add_child(lbl)

	func tick_patrol(delta: float) -> void:
		_phase += delta * 0.55
		var target := _anchor + Vector3(sin(_phase) * 1.15, 0.0, cos(_phase * 0.7) * 0.65)
		var dir := target - position
		if dir.length_squared() > 0.0001:
			rotation.y = atan2(dir.x, dir.z)
		position = target


class HubTargetDummy extends StaticBody3D:
	var health: CoreHealthComponent = null
	var display_name: String = "Target Dummy"
	var faction: String = "HOSTILE"
	var _dead: bool = false
	var _hub: ScrapyardHub = null
	var _spec: Dictionary = {}
	var _primer_element: int = -1
	var _primer_timer: float = 0.0
	var _hp_label: Label3D = null
	var _mesh_pivot: Node3D = null

	func setup(spec: Dictionary, hub_ref: ScrapyardHub) -> void:
		_spec = spec
		_hub = hub_ref
		display_name = str(spec.get("name", "Target Dummy"))

	func _ready() -> void:
		add_to_group("firing_range_dummies")
		health = CoreHealthComponent.new()
		health.name = "HealthComponent"
		health.max_bio = float(_spec.get("bio", 400.0))
		health.max_shield = float(_spec.get("shield", 0.0))
		health.max_armor = float(_spec.get("armor", 0.0))
		add_child(health)
		reset_vitals()

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.62 if str(_spec.get("kind", "trooper")) == "trooper" else 0.85
		cyl.height = 2.15
		col.shape = cyl
		col.position = Vector3(0.0, 1.075, 0.0)
		add_child(col)

		_mesh_pivot = Node3D.new()
		add_child(_mesh_pivot)

		var accent: Color = _spec.get("color", Color(1.0, 0.4, 0.2)) as Color
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = accent.darkened(0.25)
		body_mat.metallic = 0.55
		body_mat.roughness = 0.35

		var kind := str(_spec.get("kind", "trooper"))
		var body := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.42 if kind == "trooper" else 0.62
		bm.bottom_radius = 0.50 if kind == "trooper" else 0.72
		bm.height = 1.65
		bm.material = body_mat
		body.mesh = bm
		body.position = Vector3(0.0, 0.90, 0.0)
		_mesh_pivot.add_child(body)

		var crit_mat := StandardMaterial3D.new()
		crit_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		crit_mat.albedo_color = Color(1.0, 0.92, 0.22)
		crit_mat.emission_enabled = true
		crit_mat.emission = Color(1.0, 0.86, 0.16)
		crit_mat.emission_energy_multiplier = 2.8

		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.38 if kind == "boss_core" else 0.28
		sm.height = sm.radius * 2.0
		sm.material = crit_mat
		head.mesh = sm
		head.position = Vector3(0.0, 1.98 if kind != "boss_core" else 1.55, 0.0)
		_mesh_pivot.add_child(head)

		_hp_label = Label3D.new()
		_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hp_label.font_size = 22
		_hp_label.pixel_size = 0.0068
		_hp_label.outline_size = 5
		_hp_label.position = Vector3(0.0, 2.75, 0.0)
		_hp_label.modulate = accent
		add_child(_hp_label)
		_refresh_label()

	func _process(delta: float) -> void:
		if _primer_timer > 0.0:
			_primer_timer = maxf(0.0, _primer_timer - delta)
			if _primer_timer <= 0.0:
				_primer_element = -1

	func reset_vitals() -> void:
		_dead = false
		_primer_element = -1
		_primer_timer = 0.0
		if health == null:
			health = CoreHealthComponent.new()
			health.name = "HealthComponent"
			add_child(health)
		health.max_bio = float(_spec.get("bio", 400.0))
		health.max_shield = float(_spec.get("shield", 0.0))
		health.max_armor = float(_spec.get("armor", 0.0))
		health.current_bio = health.max_bio
		health.current_shield = health.max_shield
		health.current_armor = health.max_armor
		_refresh_label()

	func receive_hit(amount: float, element: int = 0, is_crit: bool = false, hit_pos: Vector3 = Vector3.ZERO) -> bool:
		var combo_name := ""
		var combo_col := Color(1.0, 0.72, 0.2)
		var final_amount := amount
		if is_crit:
			final_amount *= 1.15

		if _primer_element != -1 and _primer_timer > 0.0 and _primer_element != element:
			var pair := [_primer_element, element]
			if pair.has(DamageTypes.Element.INCENDIARY) and pair.has(DamageTypes.Element.CRYO):
				combo_name = "THERMAL MELTDOWN"
				combo_col = Color(1.0, 0.44, 0.10)
			elif pair.has(DamageTypes.Element.SHOCK) and pair.has(DamageTypes.Element.CORROSIVE):
				combo_name = "ELECTRO-CORROSION"
				combo_col = Color(0.24, 1.0, 0.48)
			elif pair.has(DamageTypes.Element.SHOCK) and pair.has(DamageTypes.Element.CRYO):
				combo_name = "SUPERCONDUCT SHATTER"
				combo_col = Color(0.32, 0.90, 1.0)
			elif pair.has(DamageTypes.Element.RADIATION) and pair.has(DamageTypes.Element.INCENDIARY):
				combo_name = "PLASMA IGNITION"
				combo_col = Color(0.95, 0.36, 1.0)
			if not combo_name.is_empty():
				final_amount *= 1.35
				_primer_element = -1
				_primer_timer = 0.0
		elif element != DamageTypes.Element.KINETIC:
			_primer_element = element
			_primer_timer = 5.0

		# Apply damage without freeing the dummy (so DPS testing is continuous)
		var rem := final_amount
		if health.current_shield > 0.0:
			var sm := DamageTypes.get_multiplier(clampi(element, 0, 5) as DamageTypes.Element, "SHIELD")
			var dmg_s := rem * sm
			if dmg_s <= health.current_shield:
				health.current_shield -= dmg_s
				rem = 0.0
			else:
				rem -= health.current_shield / sm
				health.current_shield = 0.0
		if rem > 0.0 and health.current_armor > 0.0:
			var am := DamageTypes.get_multiplier(clampi(element, 0, 5) as DamageTypes.Element, "ARMOR")
			var dmg_a := rem * am
			if dmg_a <= health.current_armor:
				health.current_armor -= dmg_a
				rem = 0.0
			else:
				rem -= health.current_armor / am
				health.current_armor = 0.0
		if rem > 0.0:
			var bm := DamageTypes.get_multiplier(clampi(element, 0, 5) as DamageTypes.Element, "BIO")
			health.current_bio = maxf(0.0, health.current_bio - rem * bm)

		# Auto-refill when depleted so continuous DPS bursts never stall
		if health.current_bio <= 0.0:
			health.current_bio = health.max_bio
			health.current_shield = health.max_shield
			health.current_armor = health.max_armor

		if _mesh_pivot != null:
			var tw := create_tween()
			tw.tween_property(_mesh_pivot, "rotation_degrees:x", -10.0, 0.05)
			tw.tween_property(_mesh_pivot, "rotation_degrees:x", 0.0, 0.14)

		if _hub != null and is_instance_valid(_hub):
			_hub.record_dummy_hit(final_amount, element, is_crit, combo_name, combo_col)

		if get_tree() != null:
			var hud := get_tree().get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("spawn_floating_damage"):
				var pos := hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0.0, 1.8, 0.0)
				var en := "KIN"
				if _hub != null and is_instance_valid(_hub):
					en = str(_hub._element_name(element))
				hud.call("spawn_floating_damage", pos, final_amount, is_crit, en)

		_refresh_label()
		return true

	func _refresh_label() -> void:
		if _hp_label == null or health == null:
			return
		_hp_label.text = "%s\nSHD %d | ARM %d | HP %d" % [
			display_name.to_upper(),
			int(ceil(health.current_shield)),
			int(ceil(health.current_armor)),
			int(ceil(health.current_bio)),
		]
