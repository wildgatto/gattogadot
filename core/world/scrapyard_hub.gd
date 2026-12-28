class_name ScrapyardHub
extends Node3D

## Playable Home Base Hub: "The Scrapyard Garage"
## Industrial rebel hangar featuring 4 stylized ink-outlined interactive zones:
##   1. Vehicle Bay (Hover Bike, Frontier Rover, VTOL Skimmer + Convoy Hauler showcase on beveled rotating turntables)
##   2. Cyber-President Trophy Hall (recessed backlit 50-state alcove + up to 6 patrolling presidents)
##   3. Workbench & Cosmetics Terminal (detailed desk, tool rack, monitors, work-lamp, welding sparks)
##   4. Live DPS Firing Range (lane dividers, 15m/30m/50m markers, ballistic baffles, silhouettes, 3 dummies)
## Uses Forward Plus styling with Laptop Low scaling via CombatJuice.is_high_quality().

signal gauntlet_requested()
signal war_room_map_requested()
signal workbench_requested()
signal skill_tree_requested()
signal cosmetics_requested()
signal sidekick_selector_requested()
signal market_terminal_requested()
signal heist_board_requested()

const HOVER_BIKE_SCENE: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const FRONTIER_ROVER_SCRIPT: Script = preload("res://core/vehicles/frontier_rover.gd")
const VTOL_SKIMMER_SCRIPT: Script = preload("res://core/vehicles/vtol_skimmer.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const BuildingDoorTriggerScript = preload("res://core/world/building_door_trigger.gd")

const FLOOR_HALF_W: float = 30.0
const FLOOR_HALF_D: float = 28.0
const DPS_WINDOW_SEC: float = 5.0
const MAX_LOUNGE_PRESIDENTS: int = 6

const SHIPPING_CONTAINER_REL: String = "props_and_units/prop_shipping_container.glb"
const POSTERS_DIR: String = "res://packs/base_campaign/assets/ui/posters"
const PROPS_DIR_PRIMARY: String = "res://packs/base_campaign/assets/models/props"
const PROPS_DIR_SECONDARY: String = "res://packs/base_campaign/assets/models/props_and_units"

const ROOF_EAVE_Y: float = 11.6
const ROOF_RIDGE_Y: float = 14.2
const TRUSS_BOTTOM_Y: float = 11.1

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
var _turntable_decks: Array[Node3D] = []
var _holo_rings: Array[MeshInstance3D] = []
var _anim_time: float = 0.0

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
var _chop_shop_layer: CanvasLayer = null
var _chop_shop_status_lbl: Label = null
var _is_high_quality: bool = true

# Shared stylized materials
var _mat_concrete_floor: StandardMaterial3D = null
var _mat_concrete_dark: StandardMaterial3D = null
var _mat_wall_corrugated: StandardMaterial3D = null
var _mat_steel: StandardMaterial3D = null
var _mat_steel_outlined: StandardMaterial3D = null
var _mat_gunmetal: StandardMaterial3D = null
var _mat_hazard: StandardMaterial3D = null
var _mat_emissive_amber: StandardMaterial3D = null
var _mat_emissive_cyan: StandardMaterial3D = null
var _mat_emissive_green: StandardMaterial3D = null
var _mat_emissive_red: StandardMaterial3D = null
var _mat_emissive_warm_bulb: StandardMaterial3D = null


func _ready() -> void:
	name = "ScrapyardGarage"
	add_to_group("scrapyard_hub")
	_is_high_quality = CombatJuice.is_high_quality()

	_init_materials()
	_build_garage_shell()
	_build_lighting()
	_build_vehicle_bay()
	_build_trophy_hall()
	_build_workbench_and_terminals()
	_build_firing_range()
	_build_posters_and_signs()
	_build_hero_props()
	_build_range_hud()
	_build_terminal_popup()
	_build_chop_shop_popup()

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
	if _chop_shop_layer != null and is_instance_valid(_chop_shop_layer):
		_chop_shop_layer.queue_free()
	_chop_shop_layer = null
	_parked_vehicles.clear()
	_lounge_presidents.clear()
	_dummies.clear()
	_turntable_decks.clear()
	_holo_rings.clear()


func is_popup_open() -> bool:
	var term_open := _terminal_popup_layer != null and is_instance_valid(_terminal_popup_layer) and _terminal_popup_layer.visible
	var chop_open := _chop_shop_layer != null and is_instance_valid(_chop_shop_layer) and _chop_shop_layer.visible
	return term_open or chop_open


func close_popups() -> void:
	if _terminal_popup_layer != null and is_instance_valid(_terminal_popup_layer):
		_terminal_popup_layer.visible = false
	if _chop_shop_layer != null and is_instance_valid(_chop_shop_layer):
		_chop_shop_layer.visible = false


func _process(delta: float) -> void:
	_anim_time += delta
	for i in range(_turntable_decks.size()):
		var deck := _turntable_decks[i]
		if deck != null and is_instance_valid(deck):
			var speed := 0.24 if (i % 2 == 0) else -0.20
			deck.rotate_y(delta * speed)
	for j in range(_holo_rings.size()):
		var ring := _holo_rings[j]
		if ring != null and is_instance_valid(ring):
			ring.position.y = 0.26 + sin(_anim_time * 2.2 + float(j) * 1.1) * 0.05
	_prune_dps_history()
	for p in _lounge_presidents:
		if p != null and is_instance_valid(p):
			p.tick_patrol(delta)
	_refresh_dps_readout()


# ---------------------------------------------------------------------------
# Stylized Material Palette
# ---------------------------------------------------------------------------

func _init_materials() -> void:
	_mat_concrete_floor = StylizedMaterialLibScript.make_concrete_material(
		Color(0.24, 0.26, 0.30), Vector3(12.0, 11.0, 1.0), true, false
	)
	_mat_concrete_floor.roughness = 0.72
	_mat_concrete_floor.metallic = 0.16

	_mat_concrete_dark = StylizedMaterialLibScript.make_concrete_material(
		Color(0.14, 0.16, 0.20), Vector3(6.0, 3.0, 1.0), false, true, 0.014
	)

	_mat_wall_corrugated = StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.16, 0.18, 0.24), Vector3(10.0, 2.2, 1.0), 0.56, 0.46, true, 0.018
	)

	_mat_steel = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.11, 0.13, 0.17), Vector3(3.0, 1.0, 1.0), 0.80, 0.34, false, false
	)

	_mat_steel_outlined = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.11, 0.13, 0.17), Vector3(2.0, 2.0, 1.0), 0.80, 0.32, false, true, 0.016
	)

	_mat_gunmetal = StylizedMaterialLibScript.make_gunmetal_material(
		Color(0.14, 0.17, 0.22), Vector3(2.0, 2.0, 1.0), 0.72, 0.36, true, true, 0.016
	)

	_mat_hazard = StylizedMaterialLibScript.make_hazard_material(
		Color(0.96, 0.68, 0.12), Color(0.08, 0.09, 0.11), Vector3(6.0, 1.0, 1.0), true, 0.014
	)

	_mat_emissive_amber = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.66, 0.14), 2.1)
	_mat_emissive_cyan = StylizedMaterialLibScript.make_emissive_material(Color(0.16, 0.90, 1.0), 2.3)
	_mat_emissive_green = StylizedMaterialLibScript.make_emissive_material(Color(0.28, 1.0, 0.62), 2.0)
	_mat_emissive_red = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.24, 0.26), 2.2)
	_mat_emissive_warm_bulb = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.84, 0.56), 3.0)


# ---------------------------------------------------------------------------
# Garage Shell & Industrial Hangar Architecture
# ---------------------------------------------------------------------------

func _build_garage_shell() -> void:
	# Weathered concrete bay floor with expansion joints & oil/scuff detail
	_add_solid_box("GarageFloor", Vector3(FLOOR_HALF_W * 2.0, 1.0, FLOOR_HALF_D * 2.0), Vector3(0.0, -0.5, 0.0), _mat_concrete_floor)

	# Painted bay floor lane markings & safety borders
	_build_floor_markings()

	# Ribbed/corrugated perimeter hangar walls (preserving exact original collisions)
	var wall_h := 5.8
	_add_solid_box("NorthWall", Vector3(FLOOR_HALF_W * 2.0, 8.6, 1.2), Vector3(0.0, 4.3, -FLOOR_HALF_D), _mat_wall_corrugated)
	_add_solid_box("SouthWall", Vector3(FLOOR_HALF_W * 2.0, wall_h, 1.2), Vector3(0.0, wall_h * 0.5, FLOOR_HALF_D), _mat_wall_corrugated)
	_add_solid_box("WestWall", Vector3(1.2, 8.0, FLOOR_HALF_D * 2.0), Vector3(-FLOOR_HALF_W, 4.0, 0.0), _mat_wall_corrugated)
	_add_solid_box("EastWall", Vector3(1.2, 8.0, FLOOR_HALF_D * 2.0), Vector3(FLOOR_HALF_W, 4.0, 0.0), _mat_wall_corrugated)

	# Hazard base skirting & wainscot steel rails around interior perimeter
	_add_visual_box("HazardSkirtN", Vector3(FLOOR_HALF_W * 1.96, 0.58, 0.16), Vector3(0.0, 0.29, -FLOOR_HALF_D + 0.68), _mat_hazard)
	_add_visual_box("HazardSkirtS", Vector3(FLOOR_HALF_W * 1.96, 0.58, 0.16), Vector3(0.0, 0.29, FLOOR_HALF_D - 0.68), _mat_hazard)
	_add_visual_box("HazardSkirtW", Vector3(0.16, 0.58, FLOOR_HALF_D * 1.96), Vector3(-FLOOR_HALF_W + 0.68, 0.29, 0.0), _mat_hazard)
	_add_visual_box("HazardSkirtE", Vector3(0.16, 0.58, FLOOR_HALF_D * 1.96), Vector3(FLOOR_HALF_W - 0.68, 0.29, 0.0), _mat_hazard)

	# Vertical steel structural pilasters along all 4 walls rising to roof eaves
	for wx in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		_add_visual_box("PilasterN_%d" % int(wx), Vector3(0.75, ROOF_EAVE_Y + 0.2, 0.85), Vector3(wx, (ROOF_EAVE_Y + 0.2) * 0.5, -FLOOR_HALF_D + 0.8), _mat_steel_outlined)
		_add_visual_box("PilasterS_%d" % int(wx), Vector3(0.75, ROOF_EAVE_Y + 0.2, 0.85), Vector3(wx, (ROOF_EAVE_Y + 0.2) * 0.5, FLOOR_HALF_D - 0.8), _mat_steel_outlined)
	for wz in [-24.0, -14.0, -4.0, 6.0, 16.0]:
		_add_visual_box("PilasterW_%d" % int(wz), Vector3(0.85, ROOF_EAVE_Y + 0.2, 0.75), Vector3(-FLOOR_HALF_W + 0.8, (ROOF_EAVE_Y + 0.2) * 0.5, wz), _mat_steel_outlined)
		_add_visual_box("PilasterE_%d" % int(wz), Vector3(0.85, ROOF_EAVE_Y + 0.2, 0.75), Vector3(FLOOR_HALF_W - 0.8, (ROOF_EAVE_Y + 0.2) * 0.5, wz), _mat_steel_outlined)

	# Full enclosed industrial hangar roof, gables, I-beam trusses & recessed skylights
	_build_enclosed_hangar_roof()

	# Upper metal catwalk / railing framing West, North, and East walls
	_build_catwalk_run("WestCatwalk", Vector3(-FLOOR_HALF_W + 2.1, 4.75, 0.0), Vector3(2.4, 0.16, 48.0), "east")
	_build_catwalk_run("EastCatwalk", Vector3(FLOOR_HALF_W - 2.1, 4.75, 4.0), Vector3(2.4, 0.16, 40.0), "west")
	_build_catwalk_run("NorthCatwalkW", Vector3(-20.5, 4.75, -FLOOR_HALF_D + 2.1), Vector3(14.0, 0.16, 2.4), "south")
	_build_catwalk_run("NorthCatwalkE", Vector3(20.5, 4.75, -FLOOR_HALF_D + 2.1), Vector3(14.0, 0.16, 2.4), "south")

	# Massive shuttered hangar bay doors with subtle warm exterior rim light
	_build_hangar_door("SouthHangarDoor", Vector3(0.0, 0.0, FLOOR_HALF_D - 0.92), 16.0, 5.2, 0.0)
	_build_hangar_door("WestHangarDoor", Vector3(-FLOOR_HALF_W + 0.92, 0.0, 0.0), 14.0, 4.8, 90.0)

	# Distant skyline towers using urban_facade.gdshader outside the open bay courtyard
	_build_background_skyline()

	# North Trophy Hall roof overhang + lit fascia trim
	_add_visual_box("TrophyCanopy", Vector3(30.0, 0.52, 11.2), Vector3(0.0, 8.1, -22.5), _mat_steel_outlined)
	_add_visual_box("TrophyCanopyLip", Vector3(30.4, 0.28, 0.45), Vector3(0.0, 7.82, -16.8), _mat_gunmetal)
	_add_visual_box("TrophyNeonTrim", Vector3(29.2, 0.14, 0.22), Vector3(0.0, 7.66, -16.95), _mat_emissive_cyan)

	# Overhead garage sign with lit steel frame backing
	_add_visual_box("MainSignBacking", Vector3(13.8, 1.85, 0.35), Vector3(0.0, 7.1, -27.05), _mat_steel_outlined)
	_add_visual_box("MainSignTrimTop", Vector3(14.1, 0.14, 0.42), Vector3(0.0, 8.05, -27.02), _mat_emissive_amber)
	var sign_lbl := Label3D.new()
	sign_lbl.text = "THE SCRAPYARD GARAGE"
	sign_lbl.font_size = 64
	sign_lbl.pixel_size = 0.012
	sign_lbl.outline_size = 10
	sign_lbl.modulate = Color(1.0, 0.80, 0.24)
	sign_lbl.position = Vector3(0.0, 7.1, -26.78)
	add_child(sign_lbl)

	# Zone arches / signposts for fast visual orientation
	_add_zone_sign("VEHICLE BAY\nTest-Drive [E]", Vector3(-18.5, 4.9, -12.8), Color(0.18, 0.92, 1.0))
	_add_zone_sign("TROPHY HALL\n50-State Wall & Presidents", Vector3(0.0, 6.2, -16.8), Color(1.0, 0.84, 0.30))
	_add_zone_sign("LIVE DPS RANGE\nTest Loadout & Combos", Vector3(17.5, 5.2, -12.0), Color(1.0, 0.48, 0.20))
	_add_zone_sign("WORKBENCH & DEPLOY", Vector3(-8.5, 4.0, 14.5), Color(0.32, 1.0, 0.64))

	# Corner shipping containers & scrapyard props (AssetResolver GLB with stylized fallback)
	_add_container_prop("ScrapContainerSW", Vector3(-25.5, 1.4, 18.0), Vector3(6.0, 2.8, 2.6), Color(0.72, 0.30, 0.12), 0.0)
	_add_container_prop("ScrapContainerSE", Vector3(24.5, 1.4, 18.5), Vector3(5.6, 2.8, 2.6), Color(0.12, 0.38, 0.46), 180.0)
	_add_container_prop("ToolStackNW", Vector3(-26.8, 1.1, -22.5), Vector3(2.8, 2.2, 2.2), Color(0.16, 0.38, 0.44), 90.0)

	# Stacked oil drums near workbench & south bay for industrial silhouette breakup
	var drum_mat := StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.62, 0.22, 0.14), Vector3(2.0, 1.0, 1.0), 0.45, 0.55, true, 0.015
	)
	for dpos in [
		Vector3(-13.0, 0.55, 15.8),
		Vector3(-12.2, 0.55, 16.4),
		Vector3(-12.6, 1.65, 16.1),
		Vector3(26.2, 0.55, 12.2),
		Vector3(26.8, 0.55, 13.0),
	]:
		var drum := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.36
		cm.bottom_radius = 0.36
		cm.height = 1.1
		cm.radial_segments = 12
		cm.material = drum_mat
		drum.mesh = cm
		drum.position = dpos
		add_child(drum)


func _build_floor_markings() -> void:
	var lane_yellow := StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.68, 0.16), 1.35)
	var lane_cyan := StylizedMaterialLibScript.make_emissive_material(Color(0.16, 0.88, 1.0), 1.45)

	# Main guidance lanes separating zones
	_add_visual_box("LaneWest", Vector3(0.28, 0.025, 30.0), Vector3(-11.0, 0.018, -2.0), lane_yellow)
	_add_visual_box("LaneWestHazard", Vector3(0.75, 0.015, 30.0), Vector3(-11.6, 0.012, -2.0), _mat_hazard)
	_add_visual_box("LaneEast", Vector3(0.28, 0.025, 30.0), Vector3(7.0, 0.018, -2.0), lane_cyan)
	_add_visual_box("LaneEastHazard", Vector3(0.75, 0.015, 30.0), Vector3(7.6, 0.012, -2.0), _mat_hazard)
	_add_visual_box("LaneNorth", Vector3(20.0, 0.025, 0.28), Vector3(-2.0, 0.018, -11.5), lane_cyan)

	# Central spawn apron circle
	var apron := MeshInstance3D.new()
	apron.name = "SpawnApron"
	var ap_m := CylinderMesh.new()
	ap_m.top_radius = 3.2
	ap_m.bottom_radius = 3.35
	ap_m.height = 0.03
	ap_m.radial_segments = 24
	ap_m.material = _mat_gunmetal
	apron.mesh = ap_m
	apron.position = Vector3(0.0, 0.015, 11.5)
	add_child(apron)

	var apron_ring := MeshInstance3D.new()
	var ar_t := TorusMesh.new()
	ar_t.inner_radius = 3.05
	ar_t.outer_radius = 3.22
	ar_t.material = lane_cyan
	apron_ring.mesh = ar_t
	apron_ring.position = Vector3(0.0, 0.032, 11.5)
	add_child(apron_ring)

	# Dashed runway stripes leading from spawn to Hangar Door & Trophy Hall
	for dz in [2.0, -2.0, -6.0, -10.0]:
		_add_visual_box("CenterDash_%d" % int(dz), Vector3(0.45, 0.02, 1.8), Vector3(-2.0, 0.016, dz), lane_yellow)


func _build_enclosed_hangar_roof() -> void:
	# Upper metal wall extensions sealing the garage cleanly up to the pitched roof eaves
	_add_visual_box("NorthWallUpper", Vector3(FLOOR_HALF_W * 2.0, ROOF_EAVE_Y - 8.6 + 0.4, 1.2), Vector3(0.0, 8.6 + (ROOF_EAVE_Y - 8.6 + 0.4) * 0.5, -FLOOR_HALF_D), _mat_wall_corrugated)
	_add_visual_box("SouthWallUpper", Vector3(FLOOR_HALF_W * 2.0, ROOF_EAVE_Y - 5.8 + 0.4, 1.2), Vector3(0.0, 5.8 + (ROOF_EAVE_Y - 5.8 + 0.4) * 0.5, FLOOR_HALF_D), _mat_wall_corrugated)
	_add_visual_box("WestWallUpper", Vector3(1.2, ROOF_EAVE_Y - 8.0 + 0.5, FLOOR_HALF_D * 2.0), Vector3(-FLOOR_HALF_W, 8.0 + (ROOF_EAVE_Y - 8.0 + 0.5) * 0.5, 0.0), _mat_wall_corrugated)
	_add_visual_box("EastWallUpper", Vector3(1.2, ROOF_EAVE_Y - 8.0 + 0.5, FLOOR_HALF_D * 2.0), Vector3(FLOOR_HALF_W, 8.0 + (ROOF_EAVE_Y - 8.0 + 0.5) * 0.5, 0.0), _mat_wall_corrugated)

	# Heavy exposed roof-truss steel girder spanning garage gable bases + pitched gable triangles
	var gable_rise := ROOF_RIDGE_Y - ROOF_EAVE_Y
	for side_z in [-FLOOR_HALF_D, FLOOR_HALF_D]:
		var g_name := "NorthGable" if side_z < 0.0 else "SouthGable"
		_add_visual_box("%sTieBeam" % g_name, Vector3(FLOOR_HALF_W * 2.0, 0.48, 1.35), Vector3(0.0, ROOF_EAVE_Y, side_z), _mat_steel_outlined)
		_add_gable_triangle_wall("%sWall" % g_name, Vector3(0.0, ROOF_EAVE_Y, side_z), FLOOR_HALF_W, gable_rise + 0.28, 1.15)

	# Corrugated dark-steel pitched roof deck with recessed frosted-glass skylight strips
	var roof_mat := StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.11, 0.13, 0.17), Vector3(10.0, 4.0, 1.0), 0.62, 0.48, false, 0.0
	)
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var skylight_mat := StylizedMaterialLibScript.make_emissive_material(Color(0.68, 0.84, 1.0), 1.35 if _is_high_quality else 0.85, 0.90)
	skylight_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roof_len_z := FLOOR_HALF_D * 2.0 + 2.0
	var slope_angle := atan2(gable_rise, FLOOR_HALF_W)
	var cos_a := cos(slope_angle)
	var deck_thick := 0.36

	# Slope bands along horizontal distance from ridge (0..FLOOR_HALF_W + 0.8)
	# Gaps at [8.5..11.5] and [19.5..22.5] become recessed frosted-glass skylight strips
	var deck_bands := [
		{"r0": 0.0, "r1": 8.5, "skylight": false},
		{"r0": 8.5, "r1": 11.5, "skylight": true},
		{"r0": 11.5, "r1": 19.5, "skylight": false},
		{"r0": 19.5, "r1": 22.5, "skylight": true},
		{"r0": 22.5, "r1": FLOOR_HALF_W + 0.9, "skylight": false},
	]
	var roof_root := Node3D.new()
	roof_root.name = "HangarRoofDeck"
	add_child(roof_root)
	for side_sign in [-1.0, 1.0]:
		var side_tag := "W" if side_sign < 0.0 else "E"
		for bi in range(deck_bands.size()):
			var b: Dictionary = deck_bands[bi]
			var r0 := float(b["r0"])
			var r1 := float(b["r1"])
			var r_mid := (r0 + r1) * 0.5
			var run_w := r1 - r0
			var slope_w := run_w / maxf(cos_a, 0.5)
			var y_mid := ROOF_RIDGE_Y - (r_mid / FLOOR_HALF_W) * gable_rise
			var is_sky := bool(b["skylight"])
			var seg := MeshInstance3D.new()
			seg.name = "Roof%s_%s_%d" % [side_tag, "Skylight" if is_sky else "Deck", bi]
			var bm := BoxMesh.new()
			if is_sky:
				bm.size = Vector3(slope_w, 0.14, roof_len_z - 1.2)
				bm.material = skylight_mat
				seg.position = Vector3(side_sign * r_mid, y_mid + 0.34, 0.0)
			else:
				bm.size = Vector3(slope_w + 0.12, deck_thick, roof_len_z)
				bm.material = roof_mat
				seg.position = Vector3(side_sign * r_mid, y_mid + deck_thick * 0.5, 0.0)
			seg.mesh = bm
			seg.rotation.z = -side_sign * slope_angle
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_sky else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			roof_root.add_child(seg)

			# Recessed steel curb framing and transverse mullions for each skylight strip
			if is_sky:
				for edge_r: float in [r0, r1]:
					var ey: float = ROOF_RIDGE_Y - (edge_r / FLOOR_HALF_W) * gable_rise
					var curb := _add_child_box(roof_root, Vector3(0.32, 0.56, roof_len_z - 0.8), Vector3(side_sign * edge_r, ey + 0.16, 0.0), _mat_steel_outlined)
					curb.rotation.z = -side_sign * slope_angle
				for mz in [-24.0, -19.0, -14.0, -9.0, -4.0, 1.0, 6.0, 11.0, 16.0, 21.0, 24.0]:
					var mull := _add_child_box(roof_root, Vector3(slope_w + 0.25, 0.26, 0.22), Vector3(side_sign * r_mid, y_mid + 0.22, mz), _mat_steel)
					mull.rotation.z = -side_sign * slope_angle

	# Heavy full-width exposed steel I-beam roof trusses spanning garage width
	for z_pos in [-24.0, -14.0, -4.0, 6.0, 16.0, 24.0]:
		_build_full_span_roof_truss("RoofTruss_%d" % int(z_pos), float(z_pos))

	# Central ridge beam & longitudinal purlins tying trusses together
	_add_visual_box("RoofRidgeBeam", Vector3(0.65, 0.68, roof_len_z - 0.6), Vector3(0.0, ROOF_RIDGE_Y - 0.24, 0.0), _mat_steel_outlined)
	for px in [-24.0, -16.0, -8.5, 8.5, 16.0, 24.0]:
		var py := ROOF_RIDGE_Y - (absf(px) / FLOOR_HALF_W) * gable_rise - 0.18
		_add_visual_box("RoofPurlin_%d" % int(px), Vector3(0.30, 0.34, roof_len_z - 0.8), Vector3(px, py, 0.0), _mat_steel)


func _add_gable_triangle_wall(node_name: String, base_center: Vector3, half_w: float, rise: float, thick: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := thick * 0.5
	var p_bl := Vector3(-half_w, 0.0, hz)
	var p_br := Vector3(half_w, 0.0, hz)
	var p_t := Vector3(0.0, rise, hz)
	var b_bl := Vector3(-half_w, 0.0, -hz)
	var b_br := Vector3(half_w, 0.0, -hz)
	var b_t := Vector3(0.0, rise, -hz)
	# Front face
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_t)
	# Back face
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b_br)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b_bl)
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(b_t)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.position = base_center
	var mat := _mat_wall_corrugated.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)


func _build_full_span_roof_truss(node_name: String, z_pos: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = Vector3(0.0, 0.0, z_pos)
	add_child(root)

	var span_x := FLOOR_HALF_W * 2.0 - 1.2
	var half_span := span_x * 0.5
	var rise := ROOF_RIDGE_Y - ROOF_EAVE_Y
	var slope_angle := atan2(rise, FLOOR_HALF_W)
	var rafter_len := half_span / maxf(cos(slope_angle), 0.5)

	# Heavy horizontal bottom chord I-beam (clear interior height >= 11.1m)
	_add_child_box(root, Vector3(span_x, 0.16, 0.78), Vector3(0.0, TRUSS_BOTTOM_Y - 0.18, 0.0), _mat_steel_outlined)
	_add_child_box(root, Vector3(span_x, 0.42, 0.24), Vector3(0.0, TRUSS_BOTTOM_Y + 0.08, 0.0), _mat_steel)
	_add_child_box(root, Vector3(span_x, 0.14, 0.74), Vector3(0.0, TRUSS_BOTTOM_Y + 0.34, 0.0), _mat_steel_outlined)

	# Sloped top chord rafters meeting at ridge
	for side_sign: float in [-1.0, 1.0]:
		var mid_x: float = side_sign * (half_span * 0.5)
		var mid_y := ROOF_RIDGE_Y - (absf(mid_x) / FLOOR_HALF_W) * rise - 0.18
		var rafter := _add_child_box(root, Vector3(rafter_len + 0.2, 0.38, 0.62), Vector3(mid_x, mid_y, 0.0), _mat_steel_outlined)
		rafter.rotation.z = -side_sign * slope_angle

	# Vertical king/queen posts & diagonal lattice web bracing inside truss
	var stations := [-24.0, -18.0, -12.0, -6.0, 0.0, 6.0, 12.0, 18.0, 24.0]
	for i in range(stations.size()):
		var sx := float(stations[i])
		var top_y := ROOF_RIDGE_Y - (absf(sx) / FLOOR_HALF_W) * rise - 0.25
		var post_h := maxf(0.45, top_y - TRUSS_BOTTOM_Y)
		_add_child_box(root, Vector3(0.24, post_h, 0.24), Vector3(sx, TRUSS_BOTTOM_Y + post_h * 0.5, 0.0), _mat_steel_outlined)
		if i < stations.size() - 1:
			var nx := float(stations[i + 1])
			var n_top_y := ROOF_RIDGE_Y - (absf(nx) / FLOOR_HALF_W) * rise - 0.25
			var p_a := Vector3(sx, TRUSS_BOTTOM_Y + 0.25 if (i % 2 == 0) else top_y - 0.12, 0.0)
			var p_b := Vector3(nx, n_top_y - 0.12 if (i % 2 == 0) else TRUSS_BOTTOM_Y + 0.25, 0.0)
			var diff := p_b - p_a
			var brace := _add_child_box(root, Vector3(diff.length(), 0.16, 0.18), (p_a + p_b) * 0.5, _mat_steel)
			brace.rotation.z = atan2(diff.y, diff.x)


func _build_catwalk_run(node_name: String, pos: Vector3, deck_size: Vector3, rail_side: String) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	add_child(root)

	_add_child_box(root, deck_size, Vector3.ZERO, _mat_gunmetal)

	var is_ew := (rail_side == "east" or rail_side == "west")
	var edge_off := Vector3.ZERO
	if rail_side == "east":
		edge_off = Vector3(deck_size.x * 0.46, 0.0, 0.0)
	elif rail_side == "west":
		edge_off = Vector3(-deck_size.x * 0.46, 0.0, 0.0)
	elif rail_side == "south":
		edge_off = Vector3(0.0, 0.0, deck_size.z * 0.46)

	var rail_len := deck_size.z if is_ew else deck_size.x
	var top_sz := Vector3(0.09, 0.09, rail_len) if is_ew else Vector3(rail_len, 0.09, 0.09)
	_add_child_box(root, top_sz, edge_off + Vector3(0.0, 1.08, 0.0), _mat_steel_outlined)
	_add_child_box(root, top_sz, edge_off + Vector3(0.0, 0.56, 0.0), _mat_steel)

	# Glowing subtle edge trim along catwalk toe-board
	var trim_sz := Vector3(0.08, 0.14, rail_len) if is_ew else Vector3(rail_len, 0.14, 0.08)
	_add_child_box(root, trim_sz, edge_off + Vector3(0.0, -0.02, 0.0), _mat_hazard)

	var post_count := int(maxf(3.0, rail_len / 5.0))
	for i in range(post_count + 1):
		var t := (float(i) / float(post_count)) - 0.5
		var p_off := edge_off + (Vector3(0.0, 0.55, t * (rail_len - 0.4)) if is_ew else Vector3(t * (rail_len - 0.4), 0.55, 0.0))
		_add_child_box(root, Vector3(0.10, 1.15, 0.10), p_off, _mat_steel_outlined)
		if i % 2 == 0:
			var knee := _add_child_box(root, Vector3(0.22, 1.9, 0.22), p_off + Vector3(0.0, -1.25, 0.0) - edge_off * 0.55, _mat_steel)
			if rail_side == "east":
				knee.rotation_degrees.z = -38.0
			elif rail_side == "west":
				knee.rotation_degrees.z = 38.0
			elif rail_side == "south":
				knee.rotation_degrees.x = 38.0


func _build_hangar_door(node_name: String, base_pos: Vector3, width: float, height: float, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = base_pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)

	# Heavy steel frame jambs & lintel
	_add_child_box(root, Vector3(0.75, height + 0.5, 0.9), Vector3(-width * 0.5, (height + 0.5) * 0.5, 0.0), _mat_steel_outlined)
	_add_child_box(root, Vector3(0.75, height + 0.5, 0.9), Vector3(width * 0.5, (height + 0.5) * 0.5, 0.0), _mat_steel_outlined)
	_add_child_box(root, Vector3(width + 1.5, 0.85, 1.05), Vector3(0.0, height + 0.2, 0.0), _mat_hazard)

	# Horizontal ribbed shutter slats
	var slat_count := 8
	var slat_h := (height - 0.15) / float(slat_count)
	for i in range(slat_count):
		var sy := 0.22 + (float(i) + 0.5) * slat_h
		var mat_use := _mat_gunmetal if (i % 2 == 0) else _mat_wall_corrugated
		_add_child_box(root, Vector3(width - 0.4, slat_h * 0.90, 0.36), Vector3(0.0, sy, 0.08), mat_use)

	# Subtle warm exterior rim light seeping under the shuttered bay door
	var rim_mat := StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.62, 0.24), 2.8 if _is_high_quality else 1.4)
	_add_child_box(root, Vector3(width - 0.6, 0.12, 0.26), Vector3(0.0, 0.08, -0.05), rim_mat)
	# Overhead beacon bars flanking lintel
	_add_child_box(root, Vector3(1.2, 0.22, 0.32), Vector3(-width * 0.36, height + 0.72, -0.25), _mat_emissive_amber)
	_add_child_box(root, Vector3(1.2, 0.22, 0.32), Vector3(width * 0.36, height + 0.72, -0.25), _mat_emissive_amber)

	# Hazard safety bollards protecting door jambs
	for bx in [-width * 0.5 - 0.65, width * 0.5 + 0.65]:
		var bollard := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.26
		cyl.height = 1.15
		cyl.radial_segments = 10
		cyl.material = _mat_hazard
		bollard.mesh = cyl
		bollard.position = Vector3(bx, 0.575, -0.95)
		root.add_child(bollard)


func _build_background_skyline() -> void:
	var pool := GLBModelLoaderScript.get_building_glb_pool()
	var sky_pool: Array = pool.get("skyscraper", [])
	var ind_pool: Array = pool.get("industrial", [])
	var all_pool: Array = pool.get("all", [])
	var tower_specs := [
		{"pos": Vector3(-52.0, 0.0, -48.0), "h": 44.0, "yaw": 18.0, "cat": "skyscraper"},
		{"pos": Vector3(-18.0, 0.0, -56.0), "h": 56.0, "yaw": -12.0, "cat": "skyscraper"},
		{"pos": Vector3(24.0, 0.0, -54.0), "h": 52.0, "yaw": 34.0, "cat": "skyscraper"},
		{"pos": Vector3(54.0, 0.0, -42.0), "h": 40.0, "yaw": -28.0, "cat": "skyscraper"},
		{"pos": Vector3(-56.0, 0.0, 22.0), "h": 34.0, "yaw": 90.0, "cat": "industrial"},
		{"pos": Vector3(56.0, 0.0, 24.0), "h": 36.0, "yaw": -90.0, "cat": "industrial"},
	]
	for i in range(tower_specs.size()):
		var spec: Dictionary = tower_specs[i]
		var chosen_list: Array = sky_pool if (str(spec["cat"]) == "skyscraper" and not sky_pool.is_empty()) else (ind_pool if not ind_pool.is_empty() else all_pool)
		if chosen_list.is_empty():
			continue
		var res_path := str(chosen_list[i % chosen_list.size()])
		var inst := GLBModelLoaderScript.load_glb(res_path)
		if inst == null:
			continue
		inst.name = "SkylineTowerGLB_%d" % i
		inst.position = spec["pos"] as Vector3
		inst.rotation_degrees.y = float(spec["yaw"])
		add_child(inst)
		GLBModelLoaderScript.auto_scale_and_ground(inst, float(spec["h"]))
		StylizedMaterialLibScript.apply_ink_outline_recursive(inst, 0.02)


func _add_container_prop(node_name: String, pos: Vector3, sz: Vector3, tint: Color, yaw_deg: float) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)

	var glb_path := AssetResolver.MODELS_ROOT.path_join(SHIPPING_CONTAINER_REL)
	var loaded := false
	if ResourceLoader.exists(glb_path):
		var inst := GLBModelLoaderScript.load_glb(glb_path)
		if inst != null:
			AssetResolver.normalize_bounds(inst, maxf(sz.x, sz.z))
			StylizedMaterialLibScript.apply_ink_outline_recursive(inst, 0.014)
			inst.position.y = -sz.y * 0.5
			body.add_child(inst)
			loaded = true

	if not loaded:
		var cmat := StylizedMaterialLibScript.make_corrugated_metal_material(
			tint, Vector3(4.0, 1.5, 1.0), 0.42, 0.56, true, 0.018
		)
		_add_child_box(body, sz, Vector3.ZERO, cmat)
		_add_child_box(body, Vector3(sz.x + 0.08, 0.22, sz.z + 0.08), Vector3(0.0, -sz.y * 0.5 + 0.16, 0.0), _mat_hazard)
		_add_child_box(body, Vector3(sz.x + 0.06, 0.18, sz.z + 0.06), Vector3(0.0, sz.y * 0.5 - 0.12, 0.0), _mat_steel_outlined)

	add_child(body)


# ---------------------------------------------------------------------------
# Atmosphere, Hanging Pendants, SpotLight Pools & Dust Motes
# ---------------------------------------------------------------------------

func _build_lighting() -> void:
	# Hanging industrial pendant fixtures suspended from the overhead roof trusses
	var pendant_specs := [
		{"pos": Vector3(-18.5, 7.2, -4.0), "color": Color(0.28, 0.90, 1.0), "energy": 7.0, "range": 19.0, "angle": 56.0, "shadow": true},
		{"pos": Vector3(-18.5, 7.2, 6.0), "color": Color(0.32, 0.92, 1.0), "energy": 5.5, "range": 17.0, "angle": 54.0, "shadow": false},
		{"pos": Vector3(0.0, 7.5, -20.0), "color": Color(1.0, 0.84, 0.48), "energy": 7.8, "range": 22.0, "angle": 56.0, "shadow": true},
		{"pos": Vector3(-9.5, 6.4, 14.2), "color": Color(1.0, 0.72, 0.34), "energy": 6.4, "range": 15.0, "angle": 50.0, "shadow": false},
		{"pos": Vector3(17.5, 7.2, -4.0), "color": Color(1.0, 0.64, 0.32), "energy": 6.5, "range": 20.0, "angle": 58.0, "shadow": false},
		{"pos": Vector3(17.5, 7.2, 4.0), "color": Color(1.0, 0.74, 0.42), "energy": 5.4, "range": 18.0, "angle": 54.0, "shadow": false},
	]
	var max_spots := pendant_specs.size() if _is_high_quality else 2
	for i in range(pendant_specs.size()):
		var spec: Dictionary = pendant_specs[i]
		var ppos: Vector3 = spec["pos"] as Vector3
		var pcol: Color = spec["color"] as Color
		_build_pendant_fixture("Pendant_%d" % i, ppos, pcol)

		if i < max_spots:
			var spot := SpotLight3D.new()
			spot.name = "PoolSpot_%d" % i
			spot.position = ppos + Vector3(0.0, -0.35, 0.0)
			spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			spot.light_color = pcol
			spot.light_energy = float(spec["energy"]) if _is_high_quality else float(spec["energy"]) * 0.75
			spot.spot_range = float(spec["range"])
			spot.spot_angle = float(spec["angle"])
			spot.spot_attenuation = 1.12
			spot.shadow_enabled = _is_high_quality and bool(spec["shadow"])
			add_child(spot)

	# Subtle cool daylight bleed from recessed frosted-glass roof skylights
	if _is_high_quality:
		for si in range(2):
			var sky_x := -10.0 if si == 0 else 10.0
			var sky_fill := OmniLight3D.new()
			sky_fill.name = "SkylightDaylight_%d" % si
			sky_fill.position = Vector3(sky_x, ROOF_EAVE_Y + 0.2, -2.0)
			sky_fill.light_color = Color(0.68, 0.84, 1.0)
			sky_fill.light_energy = 1.85
			sky_fill.omni_range = 34.0
			sky_fill.shadow_enabled = false
			add_child(sky_fill)

	# Focused cyan/amber rim accent lights (low intensity for moody depth separation)
	var rim_specs := [
		{"pos": Vector3(-24.0, 3.8, -19.5), "color": Color(0.18, 0.90, 1.0), "energy": 2.4, "range": 16.0},
		{"pos": Vector3(0.0, 2.2, FLOOR_HALF_D - 2.6), "color": Color(1.0, 0.62, 0.24), "energy": 2.8, "range": 16.0},
	]
	if _is_high_quality:
		for r_idx in range(rim_specs.size()):
			var rs: Dictionary = rim_specs[r_idx]
			var rim := OmniLight3D.new()
			rim.name = "RimAccent_%d" % r_idx
			rim.position = rs["pos"] as Vector3
			rim.light_color = rs["color"] as Color
			rim.light_energy = float(rs["energy"])
			rim.omni_range = float(rs["range"])
			rim.shadow_enabled = false
			add_child(rim)

	# Drifting workshop dust motes (GPUParticles3D scaled for Laptop Low)
	var dust := GPUParticles3D.new()
	dust.name = "WorkshopDustMotes"
	dust.amount = 140 if _is_high_quality else 36
	dust.lifetime = 8.0
	dust.preprocess = 3.0
	dust.visibility_aabb = AABB(Vector3(-32, -2, -30), Vector3(64, 14, 60))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(24.0, 3.8, 22.0)
	pmat.direction = Vector3(0.4, 0.15, 0.2)
	pmat.spread = 180.0
	pmat.initial_velocity_min = 0.08
	pmat.initial_velocity_max = 0.28
	pmat.gravity = Vector3(0.0, -0.02, 0.0)
	pmat.scale_min = 0.55
	pmat.scale_max = 1.25
	dust.process_material = pmat
	var dmesh := BoxMesh.new()
	dmesh.size = Vector3(0.06, 0.06, 0.06)
	dmesh.material = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.90, 0.72), 1.4, 0.42)
	dust.draw_pass_1 = dmesh
	dust.position = Vector3(0.0, 4.0, 0.0)
	add_child(dust)


func _build_pendant_fixture(node_name: String, pos: Vector3, glow_color: Color) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	add_child(root)

	var drop_h := maxf(1.5, TRUSS_BOTTOM_Y - pos.y)
	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.055
	rm.bottom_radius = 0.055
	rm.height = drop_h
	rm.material = _mat_steel
	rod.mesh = rm
	rod.position = Vector3(0.0, drop_h * 0.5, 0.0)
	root.add_child(rod)

	var mount := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.32, 0.22, 0.32)
	mm.material = _mat_steel_outlined
	mount.mesh = mm
	mount.position = Vector3(0.0, drop_h, 0.0)
	root.add_child(mount)

	var shade := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.35
	sm.bottom_radius = 0.95
	sm.height = 0.48
	sm.radial_segments = 12
	sm.material = _mat_steel_outlined
	shade.mesh = sm
	shade.position = Vector3(0.0, 0.0, 0.0)
	root.add_child(shade)

	var bulb := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.55
	bm.bottom_radius = 0.55
	bm.height = 0.08
	bm.radial_segments = 12
	bm.material = StylizedMaterialLibScript.make_emissive_material(glow_color, 3.0 if _is_high_quality else 1.6)
	bulb.mesh = bm
	bulb.position = Vector3(0.0, -0.22, 0.0)
	root.add_child(bulb)


# ---------------------------------------------------------------------------
# Zone 1: Vehicle Bay (Beveled Rotating Turntables + AssetResolver Showcase)
# ---------------------------------------------------------------------------

func _build_vehicle_bay() -> void:
	for spec in VEHICLE_PAD_SPECS:
		var pos: Vector3 = spec["pos"] as Vector3
		var accent: Color = spec["color"] as Color
		_build_turntable_pad("VehiclePad_%s" % str(spec["id"]), pos, 3.05, accent)

		var plaque := Label3D.new()
		plaque.text = "%s\n%s" % [str(spec["label"]), str(spec["sub"])]
		plaque.position = pos + Vector3(3.6, 1.65, 0.0)
		plaque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		plaque.font_size = 24
		plaque.pixel_size = 0.0068
		plaque.outline_size = 6
		plaque.modulate = accent
		add_child(plaque)

	reset_parked_vehicles()

	# Dedicated Convoy Hauler showcase turntable loaded via AssetResolver
	var hauler_pos := Vector3(-20.5, 0.0, -19.5)
	var hauler_deck := _build_turntable_pad("ConvoyShowcasePad", hauler_pos, 3.65, Color(1.0, 0.68, 0.16))
	var hauler_vis := AssetResolver.instantiate_first_or_fallback(
		AssetResolver.DIR_CONVOY_HAULER,
		func() -> Node3D: return StylizedMeshFactory.build_convoy_hauler(),
		4.8,
		Color(1.0, 0.68, 0.16),
		false
	)
	hauler_vis.name = "ShowcaseConvoyHauler"
	hauler_vis.position = Vector3(0.0, 0.18, 0.0)
	StylizedMaterialLibScript.apply_ink_outline_recursive(hauler_vis, 0.015)
	hauler_deck.add_child(hauler_vis)

	var h_lbl := Label3D.new()
	h_lbl.text = "CONVOY HAULER\nCaptured Megacorp Rig"
	h_lbl.position = hauler_pos + Vector3(0.0, 3.4, 0.0)
	h_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	h_lbl.font_size = 22
	h_lbl.pixel_size = 0.0068
	h_lbl.outline_size = 5
	h_lbl.modulate = Color(1.0, 0.72, 0.22)
	add_child(h_lbl)

	var reset_term := HubInteractTerminal.new()
	reset_term.setup("RESET VEHICLES", "[E] Recall Parked Vehicles to Pads", Color(0.18, 0.92, 1.0), reset_parked_vehicles)
	reset_term.position = Vector3(-13.2, 0.0, 11.2)
	add_child(reset_term)

	var chop_term := HubInteractTerminal.new()
	chop_term.setup(
		"CHOP-SHOP &\nRESPRAY",
		"[E] Salvage Vouchers / Transponder Respray",
		Color(1.0, 0.72, 0.16),
		_open_chop_shop_popup,
		"res://packs/base_campaign/assets/models/props_and_units/prop_safehouse_kiosk.glb"
	)
	chop_term.position = Vector3(-13.2, 0.0, 4.2)
	add_child(chop_term)


func _build_turntable_pad(node_name: String, pos: Vector3, radius: float, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	add_child(root)

	# Outer beveled octagonal hazard curb
	var curb := MeshInstance3D.new()
	var curb_m := CylinderMesh.new()
	curb_m.top_radius = radius + 0.18
	curb_m.bottom_radius = radius + 0.42
	curb_m.height = 0.14
	curb_m.radial_segments = 16
	curb_m.material = _mat_hazard
	curb.mesh = curb_m
	curb.position = Vector3(0.0, 0.07, 0.0)
	root.add_child(curb)

	# Rotating beveled deck with radial gunmetal spokes
	var deck := Node3D.new()
	deck.name = "RotatingDeck"
	deck.position = Vector3(0.0, 0.14, 0.0)
	root.add_child(deck)
	_turntable_decks.append(deck)

	var plate := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = radius - 0.12
	pm.bottom_radius = radius + 0.02
	pm.height = 0.08
	pm.radial_segments = 16
	pm.material = _mat_gunmetal
	plate.mesh = pm
	plate.position = Vector3(0.0, 0.04, 0.0)
	deck.add_child(plate)

	var spoke_emissive := StylizedMaterialLibScript.make_emissive_material(accent, 1.8)
	for s_idx in range(4):
		var spoke := _add_child_box(deck, Vector3(radius * 1.85, 0.03, 0.14), Vector3(0.0, 0.09, 0.0), spoke_emissive)
		spoke.rotation_degrees.y = float(s_idx) * 45.0

	# Glowing solid rim ring + floating cyan holographic halo ring
	var ring_mat := StylizedMaterialLibScript.make_emissive_material(accent, 2.5 if _is_high_quality else 1.2)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.18
	tm.outer_radius = radius + 0.02
	tm.material = ring_mat
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.18, 0.0)
	root.add_child(ring)

	var holo_mat := StylizedMaterialLibScript.make_emissive_material(Color(0.18, 0.92, 1.0), 2.1, 0.50)
	var holo := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = radius + 0.08
	hm.outer_radius = radius + 0.18
	hm.material = holo_mat
	holo.mesh = hm
	holo.position = Vector3(0.0, 0.26, 0.0)
	root.add_child(holo)
	_holo_rings.append(holo)

	return deck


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
					veh.position = pos + Vector3(0.0, 0.80, 0.0)
			"frontier_rover":
				veh = FRONTIER_ROVER_SCRIPT.new() as Node3D
				veh.position = pos + Vector3(0.0, 1.02, 0.0)
			"vtol_skimmer":
				veh = VTOL_SKIMMER_SCRIPT.new() as Node3D
				veh.position = pos + Vector3(0.0, 1.42, 0.0)
		if veh != null:
			veh.name = "HubParked_%s" % vid
			veh.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			add_child(veh)
			_parked_vehicles.append(veh)


# ---------------------------------------------------------------------------
# Zone 2: Cyber-President Trophy Hall (Recessed Backlit Alcove)
# ---------------------------------------------------------------------------

func _build_trophy_hall() -> void:
	# Recessed backlit alcove housing the 50-state liberation wall
	_add_solid_box("TrophyWallBacking", Vector3(22.5, 6.2, 0.45), Vector3(0.0, 3.3, -26.5), _mat_gunmetal)

	# Metallic framing pilasters + alcove side reveals + top valance
	_add_visual_box("TrophyFrameL", Vector3(1.1, 7.2, 1.55), Vector3(-11.6, 3.6, -26.05), _mat_steel_outlined)
	_add_visual_box("TrophyFrameR", Vector3(1.1, 7.2, 1.55), Vector3(11.6, 3.6, -26.05), _mat_steel_outlined)
	_add_visual_box("TrophyFrameTop", Vector3(24.4, 0.9, 1.65), Vector3(0.0, 6.85, -26.0), _mat_steel_outlined)
	_add_visual_box("TrophyBacklightL", Vector3(0.16, 6.2, 0.16), Vector3(-10.95, 3.3, -25.95), _mat_emissive_amber)
	_add_visual_box("TrophyBacklightR", Vector3(0.16, 6.2, 0.16), Vector3(10.95, 3.3, -25.95), _mat_emissive_amber)
	_add_visual_box("TrophyBacklightTop", Vector3(22.2, 0.14, 0.22), Vector3(0.0, 6.42, -25.72), _mat_emissive_amber)

	# Raised marble/gunmetal stage curb in front of the Trophy Wall
	_add_visual_box("TrophyStage", Vector3(22.0, 0.22, 4.6), Vector3(0.0, 0.11, -23.6), _mat_concrete_dark)
	_add_visual_box("TrophyStageEdge", Vector3(22.2, 0.08, 0.16), Vector3(0.0, 0.22, -21.26), _mat_emissive_amber)

	# Flanking backlit display pedestals
	for px in [-9.8, 9.8]:
		_add_visual_box("TrophyPedestal_%d" % int(px), Vector3(1.5, 1.35, 1.5), Vector3(px, 0.675, -22.2), _mat_steel_outlined)
		_add_visual_box("TrophyPedTrim_%d" % int(px), Vector3(1.6, 0.10, 1.6), Vector3(px, 1.36, -22.2), _mat_emissive_cyan)
		_add_visual_box("TrophyPedBase_%d" % int(px), Vector3(1.85, 0.16, 1.85), Vector3(px, 0.08, -22.2), _mat_hazard)

	_trophy_header_label = Label3D.new()
	_trophy_header_label.text = "0 / 50 STATES LIBERATED  •  0 / 45 PRESIDENTS UNLOCKED"
	_trophy_header_label.font_size = 30
	_trophy_header_label.pixel_size = 0.0082
	_trophy_header_label.outline_size = 6
	_trophy_header_label.modulate = Color(1.0, 0.86, 0.32)
	_trophy_header_label.position = Vector3(0.0, 5.95, -26.05)
	add_child(_trophy_header_label)

	# 10x5 grid of glowing state liberation plaques with metallic bevel trim
	var cols := 10
	var spacing_x := 2.05
	var spacing_y := 0.94
	var start_x := -((float(cols - 1)) * spacing_x) * 0.5
	var start_y := 4.95
	var plaque_tex := StylizedMaterialLibScript.get_noise_texture(
		"plaque_grain", 128, 0.1, 808, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 2,
		Color(0.75, 0.78, 0.84), Color(1.0, 1.0, 1.0)
	)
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
		mat.albedo_texture = plaque_tex
		mat.metallic = 0.42
		mat.roughness = 0.36
		mat.emission_enabled = true
		mat.emission = Color(0.45, 0.12, 0.14)
		mat.emission_energy_multiplier = 0.55
		StylizedMaterialLibScript.apply_ink_outline(mat, 0.012)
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
# Zone 3: Workbench (Tool Rack, Monitors, Lamp, Welding Sparks) & Terminals
# ---------------------------------------------------------------------------

func _build_workbench_and_terminals() -> void:
	# Collision body preserved at exact original position/size; visual swaps to prop_workbench_station.glb
	var desk_body := StaticBody3D.new()
	desk_body.name = "WorkbenchDesk"
	desk_body.position = Vector3(-9.5, 0.0, 14.5)
	var desk_col := CollisionShape3D.new()
	var desk_bs := BoxShape3D.new()
	desk_bs.size = Vector3(4.2, 1.05, 1.6)
	desk_col.shape = desk_bs
	desk_col.position = Vector3(0.0, 0.525, 0.0)
	desk_body.add_child(desk_col)
	var desk_vis := _load_hero_prop_or_fallback(
		"prop_workbench_station",
		2.85,
		4.3,
		_build_fallback_workbench_mesh,
		Vector3.ZERO
	)
	desk_vis.rotation_degrees.y = 180.0
	desk_body.add_child(desk_vis)
	add_child(desk_body)

	# Supporting frame stanchion for the weapon blueprint poster behind the workbench
	_add_visual_box("BlueprintStanchionL", Vector3(0.14, 5.4, 0.14), Vector3(-11.15, 2.7, 15.32), _mat_steel_outlined)
	_add_visual_box("BlueprintStanchionR", Vector3(0.14, 5.4, 0.14), Vector3(-7.85, 2.7, 15.32), _mat_steel_outlined)

	# Subtle welding-spark GPUParticles3D rising from the workbench vise
	var sparks := GPUParticles3D.new()
	sparks.name = "WorkbenchWeldingSparks"
	sparks.amount = 28 if _is_high_quality else 8
	sparks.lifetime = 0.85
	sparks.explosiveness = 0.25
	sparks.position = Vector3(-9.5, 1.18, 14.35)
	var spmat := ParticleProcessMaterial.new()
	spmat.direction = Vector3(0.0, 1.0, -0.3)
	spmat.spread = 58.0
	spmat.initial_velocity_min = 1.6
	spmat.initial_velocity_max = 3.8
	spmat.gravity = Vector3(0.0, -7.8, 0.0)
	spmat.scale_min = 0.5
	spmat.scale_max = 1.1
	sparks.process_material = spmat
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.04, 0.04, 0.09)
	smesh.material = StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.78, 0.26), 3.6)
	sparks.draw_pass_1 = smesh
	add_child(sparks)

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

	var heist_term := HubInteractTerminal.new()
	heist_term.setup("HEIST\nPLANNING BOARD", "[E] Plan Regional Megacorp Vault Heist", Color(1.0, 0.64, 0.16), func() -> void:
		heist_board_requested.emit()
	)
	heist_term.position = Vector3(-5.8, 0.0, 18.2)
	add_child(heist_term)

	var market_term := HubInteractTerminal.new()
	market_term.setup("MEGACORP\nMARKET", "[E] Trade & Short-Sell OMNI/VKTR/NLFG/SCRP", Color(0.28, 1.0, 0.56), func() -> void:
		market_terminal_requested.emit()
	)
	market_term.position = Vector3(11.8, 0.0, 18.2)
	add_child(market_term)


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


func _build_chop_shop_popup() -> void:
	_chop_shop_layer = CanvasLayer.new()
	_chop_shop_layer.name = "HubChopShopPopup"
	_chop_shop_layer.layer = 34
	_chop_shop_layer.visible = false
	add_child(_chop_shop_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chop_shop_layer.add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.58)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_close_terminal_popup_to_play()
	)
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -240.0
	panel.offset_right = 240.0
	panel.offset_top = -175.0
	panel.offset_bottom = 175.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.13, 0.97)
	sb.border_color = Color(1.0, 0.72, 0.16, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "CHOP-SHOP & TRANSPONDER RESPRAY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = Color(1.0, 0.78, 0.22)
	vb.add_child(title)

	_chop_shop_status_lbl = Label.new()
	_chop_shop_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chop_shop_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chop_shop_status_lbl.add_theme_font_size_override("font_size", 13)
	vb.add_child(_chop_shop_status_lbl)

	var salvage_btn := Button.new()
	salvage_btn.text = "Salvage Vehicle Voucher (+450 CR, +25 Scrap, +10 Alloy)"
	salvage_btn.custom_minimum_size = Vector2(0, 44)
	salvage_btn.pressed.connect(_on_chop_shop_salvage)
	vb.add_child(salvage_btn)

	var respray_btn := Button.new()
	respray_btn.text = "Transponder Respray — Wipe Heat (150 CR)"
	respray_btn.custom_minimum_size = Vector2(0, 44)
	respray_btn.pressed.connect(_on_chop_shop_respray)
	vb.add_child(respray_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(0, 36)
	close_btn.pressed.connect(_close_terminal_popup_to_play)
	vb.add_child(close_btn)


func _open_chop_shop_popup() -> void:
	if _chop_shop_layer == null:
		return
	_refresh_chop_shop_status()
	_chop_shop_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _refresh_chop_shop_status() -> void:
	if _chop_shop_status_lbl == null:
		return
	var sm := get_node_or_null("/root/SaveManager")
	var vouchers := int(sm.get("vehicle_vouchers")) if (sm != null and sm.get("vehicle_vouchers") != null) else 0
	var cr := int(sm.get("mission_credits")) if sm != null else 0
	var scrap := int(sm.get("scrap_parts")) if sm != null else 0
	var heat_lvl := 0
	if get_tree() != null:
		var hm := get_tree().get_first_node_in_group("corporate_heat_manager")
		if hm != null and hm.has_method("get_heat_level"):
			heat_lvl = int(hm.call("get_heat_level"))
	_chop_shop_status_lbl.text = "VOUCHERS: %d   |   CREDITS: %d CR   |   SCRAP: %d   |   HEAT: %d★" % [vouchers, cr, scrap, heat_lvl]


func _on_chop_shop_salvage() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var hud := get_tree().get_first_node_in_group("combat_hud") if get_tree() != null else null
	if sm == null or not sm.has_method("spend_vehicle_voucher") or not bool(sm.call("spend_vehicle_voucher", 1)):
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "No captured vehicle vouchers! Hijack Megacorp cruisers or convoys to earn vouchers.", 3.5)
		return
	if sm.has_method("add_credits"):
		sm.call("add_credits", 450)
	if sm.has_method("add_scrap_parts"):
		sm.call("add_scrap_parts", 25)
	if sm.has_method("add_salvage_parts"):
		sm.call("add_salvage_parts", 35)
	if sm.has_method("add_resource"):
		sm.call("add_resource", "alloy", 10)
	if sm.has_method("save_profile"):
		sm.call("save_profile")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "CHOP-SHOP SALVAGE: +450 CR, +25 Scrap, +35 Salvage, +10 Alloy!", 3.5)
	_refresh_chop_shop_status()


func _on_chop_shop_respray() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var hud := get_tree().get_first_node_in_group("combat_hud") if get_tree() != null else null
	if sm == null or int(sm.get("mission_credits")) < 150:
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Need 150 CR for Transponder Respray!", 3.0)
		return
	var hm := get_tree().get_first_node_in_group("corporate_heat_manager") if get_tree() != null else null
	sm.set("mission_credits", int(sm.get("mission_credits")) - 150)
	if hm != null and hm.has_method("clear_heat_instant"):
		hm.call("clear_heat_instant", "TRANSPONDER RESPRAY")
	if sm.has_method("save_profile"):
		sm.call("save_profile")
	_refresh_chop_shop_status()


# ---------------------------------------------------------------------------
# Zone 4: Live DPS Firing Range (Lanes, 15m/30m/50m, Baffles, Silhouettes)
# ---------------------------------------------------------------------------

func _build_firing_range() -> void:
	# Textured gunmetal shooting bench + hazard edge trim
	_add_solid_box("RangeShootingBench", Vector3(14.0, 1.05, 0.9), Vector3(17.5, 0.525, 3.0), _mat_gunmetal)
	_add_visual_box("RangeBenchTrim", Vector3(14.1, 0.12, 0.98), Vector3(17.5, 1.02, 3.0), _mat_hazard)

	# Textured ballistic backstop wall + angled steel ricochet baffles
	_add_solid_box("RangeBackstop", Vector3(15.5, 5.2, 0.8), Vector3(17.5, 2.6, -15.5), _mat_concrete_dark)
	_add_visual_box("RangeBackstopHazard", Vector3(15.7, 0.45, 0.25), Vector3(17.5, 0.24, -15.02), _mat_hazard)
	for b_idx in range(4):
		var bz := -1.5 - float(b_idx) * 3.8
		var baffle := _add_visual_box("BallisticBaffle_%d" % b_idx, Vector3(14.6, 0.22, 1.25), Vector3(17.5, 4.35, bz), _mat_wall_corrugated)
		baffle.rotation_degrees.x = -24.0
		_add_visual_box("BaffleTrim_%d" % b_idx, Vector3(14.6, 0.06, 0.08), Vector3(17.5, 4.08, bz + 0.54), _mat_emissive_amber)

	# Illuminated lane dividers separating the 3 firing lanes
	for lx in [10.6, 15.2, 19.8, 24.4]:
		_add_visual_box("LaneCurb_%d" % int(lx * 10.0), Vector3(0.20, 0.12, 17.5), Vector3(lx, 0.06, -6.2), _mat_steel_outlined)
		_add_visual_box("LaneGlow_%d" % int(lx * 10.0), Vector3(0.08, 0.04, 17.4), Vector3(lx, 0.13, -6.2), _mat_emissive_cyan)

	# Crisp glowing distance markers (15m / 30m / 50m)
	var dist_specs := [
		{"label": "15m", "z": -2.0, "color": Color(0.22, 0.96, 1.0)},
		{"label": "30m", "z": -7.2, "color": Color(1.0, 0.78, 0.20)},
		{"label": "50m", "z": -12.6, "color": Color(1.0, 0.34, 0.24)},
	]
	for ds in dist_specs:
		var dz := float(ds["z"])
		var dcol: Color = ds["color"] as Color
		var dmat := StylizedMaterialLibScript.make_emissive_material(dcol, 2.2)
		_add_visual_box("RangeMarkerLine_%s" % str(ds["label"]), Vector3(13.6, 0.03, 0.18), Vector3(17.5, 0.02, dz), dmat)
		_add_visual_box("RangeMarkerPost_%s" % str(ds["label"]), Vector3(0.18, 1.65, 0.18), Vector3(10.35, 0.825, dz), _mat_steel_outlined)
		var dlbl := Label3D.new()
		dlbl.text = str(ds["label"])
		dlbl.font_size = 36
		dlbl.pixel_size = 0.009
		dlbl.outline_size = 6
		dlbl.modulate = dcol
		dlbl.position = Vector3(10.35, 1.88, dz)
		dlbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(dlbl)

	# High-contrast target silhouettes mounted on the ballistic backstop
	var sil_specs := [
		{"x": 13.0, "color": Color(1.0, 0.30, 0.26)},
		{"x": 17.5, "color": Color(0.20, 0.86, 1.0)},
		{"x": 22.0, "color": Color(1.0, 0.76, 0.18)},
	]
	for s_idx in range(sil_specs.size()):
		var ss: Dictionary = sil_specs[s_idx]
		var sil_mat := StandardMaterial3D.new()
		sil_mat.albedo_texture = StylizedMaterialLibScript.get_target_silhouette_texture(ss["color"] as Color, 256)
		sil_mat.roughness = 0.70
		sil_mat.metallic = 0.18
		StylizedMaterialLibScript.apply_ink_outline(sil_mat, 0.014)
		_add_visual_box("TargetSilhouette_%d" % s_idx, Vector3(2.2, 2.8, 0.12), Vector3(float(ss["x"]), 2.1, -14.95), sil_mat)

	# Overhead digital scoreboard gantry hung directly from the overhead roof truss
	var hanger_top := TRUSS_BOTTOM_Y
	var hanger_bot := 6.08
	var hanger_h := hanger_top - hanger_bot
	_add_visual_box("ScoreboardHangerL", Vector3(0.22, hanger_h, 0.22), Vector3(12.2, hanger_bot + hanger_h * 0.5, -11.5), _mat_steel_outlined)
	_add_visual_box("ScoreboardHangerR", Vector3(0.22, hanger_h, 0.22), Vector3(22.8, hanger_bot + hanger_h * 0.5, -11.5), _mat_steel_outlined)
	_add_visual_box("ScoreboardPanel", Vector3(12.6, 2.25, 0.38), Vector3(17.5, 4.95, -11.5), _mat_steel_outlined)
	_add_visual_box("ScoreboardBorderT", Vector3(12.8, 0.12, 0.44), Vector3(17.5, 6.08, -11.48), _mat_emissive_cyan)
	_add_visual_box("ScoreboardBorderB", Vector3(12.8, 0.12, 0.44), Vector3(17.5, 3.82, -11.48), _mat_emissive_cyan)

	_scoreboard_label_3d = Label3D.new()
	_scoreboard_label_3d.text = "LAST HIT: --   |   5S DPS: 0.0\nPEAK CRIT: 0   |   COMBO: None"
	_scoreboard_label_3d.font_size = 28
	_scoreboard_label_3d.pixel_size = 0.0085
	_scoreboard_label_3d.outline_size = 6
	_scoreboard_label_3d.modulate = Color(0.24, 0.96, 1.0)
	_scoreboard_label_3d.position = Vector3(17.5, 4.95, -11.24)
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
# Framed 2D Posters & Signs
# ---------------------------------------------------------------------------

func _build_posters_and_signs() -> void:
	# Large illuminated neon hangar marquee high above the main South hangar bay door
	var sign_node := _mount_framed_poster(
		"PosterScrapyardSign",
		"poster_scrapyard_sign.jpg",
		Vector2(6.5, 3.65),
		Vector3(0.0, 8.2, FLOOR_HALF_D - 0.72),
		180.0,
		0.0,
		1.25 if _is_high_quality else 0.72,
		Color(0.24, 0.88, 1.0)
	)
	if sign_node != null and _is_high_quality:
		var marquee_glow := OmniLight3D.new()
		marquee_glow.name = "MarqueeGlowWash"
		marquee_glow.position = Vector3(0.0, 0.0, 0.9)
		marquee_glow.light_color = Color(1.0, 0.72, 0.28)
		marquee_glow.light_energy = 2.0
		marquee_glow.omni_range = 13.0
		marquee_glow.shadow_enabled = false
		sign_node.add_child(marquee_glow)

	# Weapon blueprint poster mounted directly behind/above the Weapon Workbench, lightly backlit
	_mount_framed_poster(
		"PosterWeaponBlueprint",
		"poster_weapon_blueprint.jpg",
		Vector2(3.4, 1.91),
		Vector3(-9.5, 4.35, 15.18),
		180.0,
		0.0,
		0.68 if _is_high_quality else 0.42,
		Color(0.20, 0.86, 1.0)
	)

	# Wanted Rogue AI poster near Trophy Hall / North wall, slightly crooked for rebel character
	_mount_framed_poster(
		"PosterWantedRogueAI",
		"poster_wanted_rogue_ai.jpg",
		Vector2(1.5, 2.0),
		Vector3(-14.2, 2.65, -FLOOR_HALF_D + 0.72),
		0.0,
		-4.5,
		0.18 if _is_high_quality else 0.10,
		Color(1.0, 0.36, 0.28)
	)

	# Garage Rules poster on East wall beside the Firing Range shooting bench
	_mount_framed_poster(
		"PosterGarageRules",
		"poster_garage_rules.jpg",
		Vector2(1.5, 2.0),
		Vector3(FLOOR_HALF_W - 0.72, 2.65, 2.0),
		-90.0,
		1.5,
		0.18 if _is_high_quality else 0.10,
		Color(1.0, 0.74, 0.22)
	)


func _load_poster_texture(filename: String) -> Texture2D:
	var res_path := POSTERS_DIR.path_join(filename)
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var global_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img := Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


func _mount_framed_poster(
	node_name: String,
	filename: String,
	size_wh: Vector2,
	pos: Vector3,
	yaw_deg: float,
	roll_deg: float,
	emission_energy: float,
	trim_color: Color
) -> Node3D:
	var tex := _load_poster_texture(filename)
	if tex == null:
		return null

	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation_degrees = Vector3(0.0, yaw_deg, roll_deg)
	add_child(root)

	var frame_thick := 0.14 if size_wh.x < 4.0 else 0.24
	var frame_depth := 0.14
	var back_w := size_wh.x + frame_thick * 2.0
	var back_h := size_wh.y + frame_thick * 2.0

	# Solid beveled dark-steel backing plate + 4 perimeter border rails (with ink outline)
	_add_child_box(root, Vector3(back_w, back_h, frame_depth), Vector3(0.0, 0.0, -frame_depth * 0.5), _mat_steel_outlined)
	_add_child_box(root, Vector3(back_w + 0.08, frame_thick, frame_depth + 0.08), Vector3(0.0, size_wh.y * 0.5 + frame_thick * 0.5, 0.02), _mat_gunmetal)
	_add_child_box(root, Vector3(back_w + 0.08, frame_thick, frame_depth + 0.08), Vector3(0.0, -size_wh.y * 0.5 - frame_thick * 0.5, 0.02), _mat_gunmetal)
	_add_child_box(root, Vector3(frame_thick, size_wh.y, frame_depth + 0.08), Vector3(-size_wh.x * 0.5 - frame_thick * 0.5, 0.0, 0.02), _mat_gunmetal)
	_add_child_box(root, Vector3(frame_thick, size_wh.y, frame_depth + 0.08), Vector3(size_wh.x * 0.5 + frame_thick * 0.5, 0.0, 0.02), _mat_gunmetal)

	# Subtle emissive top/bottom accent bar matching poster mood
	var accent_mat := StylizedMaterialLibScript.make_emissive_material(trim_color, 1.8 if _is_high_quality else 1.0)
	_add_child_box(root, Vector3(back_w + 0.04, 0.055, 0.05), Vector3(0.0, back_h * 0.5 + 0.02, 0.06), accent_mat)

	# Poster QuadMesh facing +Z
	var quad_mi := MeshInstance3D.new()
	quad_mi.name = "ArtworkQuad"
	var qm := QuadMesh.new()
	qm.size = size_wh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_texture = tex
	pmat.roughness = 0.52
	pmat.metallic = 0.08
	if emission_energy > 0.0:
		pmat.emission_enabled = true
		pmat.emission_texture = tex
		pmat.emission_energy_multiplier = emission_energy
	qm.material = pmat
	quad_mi.mesh = qm
	quad_mi.position = Vector3(0.0, 0.0, 0.045)
	root.add_child(quad_mi)

	return root


# ---------------------------------------------------------------------------
# 3D GLB Hero Props (with Clean Stylized Procedural Fallbacks)
# ---------------------------------------------------------------------------

func _build_hero_props() -> void:
	# 3 rolling tool chests beside the workbench and vehicle bays
	var cabinet_specs := [
		{"name": "ToolCabinet_Bench", "pos": Vector3(-6.4, 0.0, 14.6), "yaw": 180.0},
		{"name": "ToolCabinet_BayMid", "pos": Vector3(-25.8, 0.0, -3.6), "yaw": 90.0},
		{"name": "ToolCabinet_BaySouth", "pos": Vector3(-25.8, 0.0, 4.2), "yaw": 90.0},
	]
	for cs in cabinet_specs:
		var cab := _load_hero_prop_or_fallback(
			"prop_tool_cabinet", 1.35, 1.5, _build_fallback_tool_cabinet, Vector3(1.4, 1.35, 0.72)
		)
		cab.name = str(cs["name"])
		cab.position = cs["pos"] as Vector3
		cab.rotation_degrees.y = float(cs["yaw"])
		add_child(cab)

	# Engine hoist beside the Vehicle Bay turntables
	var hoist := _load_hero_prop_or_fallback(
		"prop_engine_hoist", 3.2, 2.5, _build_fallback_engine_hoist, Vector3(1.6, 2.9, 2.1)
	)
	hoist.name = "EngineHoist_Bay"
	hoist.position = Vector3(-13.8, 0.0, -3.8)
	hoist.rotation_degrees.y = -65.0
	add_child(hoist)

	# Welding cart near the workbench / bay corner with subtle spark particles
	var cart := _load_hero_prop_or_fallback(
		"prop_welding_cart", 1.55, 1.25, _build_fallback_welding_cart, Vector3(1.05, 1.5, 0.85)
	)
	cart.name = "WeldingCart_Corner"
	cart.position = Vector3(-12.3, 0.0, 14.2)
	cart.rotation_degrees.y = 155.0
	add_child(cart)

	var cart_sparks := GPUParticles3D.new()
	cart_sparks.name = "WeldingCartSparks"
	cart_sparks.amount = 18 if _is_high_quality else 6
	cart_sparks.lifetime = 0.65
	cart_sparks.explosiveness = 0.35
	cart_sparks.position = Vector3(0.18, 1.15, 0.32)
	var csp := ParticleProcessMaterial.new()
	csp.direction = Vector3(0.2, 1.0, 0.4)
	csp.spread = 52.0
	csp.initial_velocity_min = 1.1
	csp.initial_velocity_max = 2.6
	csp.gravity = Vector3(0.0, -7.8, 0.0)
	csp.scale_min = 0.45
	csp.scale_max = 0.95
	cart_sparks.process_material = csp
	var csm := BoxMesh.new()
	csm.size = Vector3(0.035, 0.035, 0.07)
	csm.material = StylizedMaterialLibScript.make_emissive_material(Color(0.68, 0.92, 1.0), 3.6)
	cart_sparks.draw_pass_1 = csm
	cart.add_child(cart_sparks)

	# 4 rotated scrap piles in garage corners and along outer walls
	var pile_specs := [
		{"name": "ScrapPile_NE", "pos": Vector3(26.5, 0.0, -23.5), "yaw": 35.0, "h": 1.65},
		{"name": "ScrapPile_NW", "pos": Vector3(-26.2, 0.0, -14.8), "yaw": -48.0, "h": 1.45},
		{"name": "ScrapPile_SE", "pos": Vector3(26.2, 0.0, 23.8), "yaw": 142.0, "h": 1.75},
		{"name": "ScrapPile_SW", "pos": Vector3(-22.5, 0.0, 24.4), "yaw": -125.0, "h": 1.50},
	]
	for ps in pile_specs:
		var pile := _load_hero_prop_or_fallback(
			"prop_scrap_pile", float(ps["h"]), 3.2, _build_fallback_scrap_pile, Vector3(2.8, 1.2, 2.2)
		)
		pile.name = str(ps["name"])
		pile.position = ps["pos"] as Vector3
		pile.rotation_degrees.y = float(ps["yaw"])
		add_child(pile)


func _find_hero_prop_path(prop_name: String) -> String:
	var fname := prop_name if prop_name.ends_with(".glb") else "%s.glb" % prop_name
	for dir_path: String in [PROPS_DIR_PRIMARY, PROPS_DIR_SECONDARY]:
		var candidate: String = dir_path.path_join(fname)
		if ResourceLoader.exists(candidate) or FileAccess.file_exists(ProjectSettings.globalize_path(candidate)):
			return candidate
	return ""


func _load_hero_prop_or_fallback(
	prop_name: String,
	target_height: float,
	target_footprint: float,
	fallback_builder: Callable,
	collision_size: Vector3 = Vector3.ZERO
) -> Node3D:
	var container := Node3D.new()
	var visual: Node3D = null

	var glb_path := _find_hero_prop_path(prop_name)
	if not glb_path.is_empty():
		var inst := GLBModelLoaderScript.load_glb(glb_path)
		if inst != null:
			_normalize_and_ground_prop(inst, target_height, target_footprint)
			StylizedMaterialLibScript.apply_ink_outline_recursive(inst, 0.014)
			visual = inst

	if visual == null and fallback_builder.is_valid():
		visual = fallback_builder.call() as Node3D

	if visual != null:
		container.add_child(visual)

	if collision_size != Vector3.ZERO:
		var body := StaticBody3D.new()
		body.name = "PropCollider"
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = collision_size
		col.shape = bs
		col.position = Vector3(0.0, collision_size.y * 0.5, 0.0)
		body.add_child(col)
		container.add_child(body)

	return container


func _normalize_and_ground_prop(model: Node3D, target_height: float, target_footprint: float) -> void:
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for corner in [
					aabb.position,
					aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
					aabb.position + Vector3(0.0, aabb.size.y, 0.0),
					aabb.position + Vector3(0.0, 0.0, aabb.size.z),
					aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
					aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
					aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
					aabb.position + aabb.size,
				]:
					var wc: Vector3 = xf * corner
					min_v = Vector3(minf(min_v.x, wc.x), minf(min_v.y, wc.y), minf(min_v.z, wc.z))
					max_v = Vector3(maxf(max_v.x, wc.x), maxf(max_v.y, wc.y), maxf(max_v.z, wc.z))
				found = true
		for ch in cur.get_children():
			stack.append(ch)
	if not found:
		return
	var dims := max_v - min_v
	var scale_h := target_height / maxf(dims.y, 0.01) if target_height > 0.0 else INF
	var raw_fp := maxf(dims.x, dims.z)
	var scale_fp := target_footprint / maxf(raw_fp, 0.01) if target_footprint > 0.0 else INF
	var s := minf(scale_h, scale_fp)
	if not is_finite(s) or s <= 0.0:
		s = 1.0
	model.scale = Vector3.ONE * s
	model.position = Vector3(
		-(min_v.x + max_v.x) * 0.5 * s,
		-min_v.y * s,
		-(min_v.z + max_v.z) * 0.5 * s
	)


func _build_fallback_workbench_mesh() -> Node3D:
	# Built in local space facing +Z (rotated 180 deg by caller so front faces -Z)
	var root := Node3D.new()
	_add_child_box(root, Vector3(4.2, 1.05, 1.6), Vector3(0.0, 0.525, 0.0), _mat_gunmetal)
	_add_child_box(root, Vector3(4.32, 0.10, 1.72), Vector3(0.0, 1.08, 0.0), _mat_hazard)
	_add_child_box(root, Vector3(4.1, 0.06, 0.06), Vector3(0.0, 1.00, 0.82), _mat_emissive_green)

	# Backboard & tools at local -Z
	_add_child_box(root, Vector3(4.2, 2.05, 0.14), Vector3(0.0, 2.1, -0.72), _mat_steel_outlined)
	_add_child_box(root, Vector3(4.36, 0.16, 0.24), Vector3(0.0, 3.15, -0.70), _mat_hazard)
	_add_child_box(root, Vector3(3.6, 0.10, 0.08), Vector3(0.0, 2.65, -0.60), _mat_emissive_amber)
	for tx in [-1.4, -0.9, -0.4, 0.1]:
		_add_child_box(root, Vector3(0.08, 0.65, 0.06), Vector3(tx, 2.18, -0.61), _mat_steel_outlined)
	_add_child_box(root, Vector3(1.15, 0.28, 0.16), Vector3(1.3, 2.12, -0.58), _mat_gunmetal)

	# Dual angled diagnostic monitors
	for mx in [-1.25, 1.25]:
		var mon := _add_child_box(root, Vector3(0.95, 0.60, 0.06), Vector3(mx, 1.56, -0.45), _mat_steel_outlined)
		mon.rotation_degrees = Vector3(12.0, -18.0 if mx < 0.0 else 18.0, 0.0)
		var scr := _add_child_box(root, Vector3(0.84, 0.48, 0.03), Vector3(mx, 1.56, -0.41), _mat_emissive_cyan if mx < 0.0 else _mat_emissive_green)
		scr.rotation_degrees = mon.rotation_degrees

	# Articulated warm work-lamp
	_add_child_box(root, Vector3(0.10, 1.85, 0.10), Vector3(0.0, 2.0, -0.58), _mat_steel_outlined)
	_add_child_box(root, Vector3(0.10, 0.10, 0.95), Vector3(0.0, 2.9, -0.15), _mat_steel_outlined)
	_add_child_box(root, Vector3(1.35, 0.22, 0.46), Vector3(0.0, 2.82, 0.28), _mat_hazard)
	_add_child_box(root, Vector3(1.15, 0.07, 0.28), Vector3(0.0, 2.68, 0.28), _mat_emissive_warm_bulb)
	return root


func _build_fallback_tool_cabinet() -> Node3D:
	var root := Node3D.new()
	var red_mat := StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.68, 0.14, 0.14), Vector3(1.5, 1.5, 1.0), 0.55, 0.38, true, 0.015
	)
	# Casters
	for cx in [-0.58, 0.58]:
		for cz in [-0.26, 0.26]:
			_add_child_box(root, Vector3(0.12, 0.12, 0.12), Vector3(cx, 0.06, cz), _mat_steel)
	# Cabinet hull + rubber work mat top
	_add_child_box(root, Vector3(1.38, 1.12, 0.68), Vector3(0.0, 0.68, 0.0), red_mat)
	_add_child_box(root, Vector3(1.42, 0.08, 0.72), Vector3(0.0, 1.28, 0.0), _mat_steel_outlined)
	# Recessed horizontal drawer pulls facing +Z
	for dy in [0.28, 0.50, 0.72, 0.94, 1.12]:
		_add_child_box(root, Vector3(1.18, 0.045, 0.04), Vector3(0.0, dy, 0.35), _mat_hazard)
	# Side push handle
	_add_child_box(root, Vector3(0.06, 0.08, 0.52), Vector3(0.75, 1.08, 0.0), _mat_steel_outlined)
	return root


func _build_fallback_engine_hoist() -> Node3D:
	var root := Node3D.new()
	var yellow_mat := StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.92, 0.64, 0.10), Vector3(1.0, 2.0, 1.0), 0.45, 0.42, true, 0.015
	)
	# Stabilizer base legs & wheels
	for lx in [-0.62, 0.62]:
		_add_child_box(root, Vector3(0.14, 0.14, 1.95), Vector3(lx, 0.16, 0.22), yellow_mat)
		_add_child_box(root, Vector3(0.18, 0.16, 0.18), Vector3(lx, 0.08, 1.12), _mat_steel)
		_add_child_box(root, Vector3(0.18, 0.16, 0.18), Vector3(lx, 0.08, -0.68), _mat_steel)
	_add_child_box(root, Vector3(1.38, 0.16, 0.22), Vector3(0.0, 0.16, -0.62), _mat_hazard)
	# Upright hydraulic mast
	var mast := _add_child_box(root, Vector3(0.20, 2.15, 0.22), Vector3(0.0, 1.22, -0.58), yellow_mat)
	mast.rotation_degrees.x = 6.0
	# Cantilevered lifting boom + diagonal ram piston
	var boom := _add_child_box(root, Vector3(0.18, 0.20, 2.25), Vector3(0.0, 2.55, 0.35), yellow_mat)
	boom.rotation_degrees.x = -18.0
	var ram := _add_child_box(root, Vector3(0.10, 1.15, 0.10), Vector3(0.0, 1.80, -0.02), _mat_steel_outlined)
	ram.rotation_degrees.x = -34.0
	# Hanging chain & lift hook
	_add_child_box(root, Vector3(0.06, 0.95, 0.06), Vector3(0.0, 2.38, 1.32), _mat_steel_outlined)
	_add_child_box(root, Vector3(0.26, 0.22, 0.18), Vector3(0.0, 1.86, 1.32), _mat_hazard)
	return root


func _build_fallback_welding_cart() -> Node3D:
	var root := Node3D.new()
	# Rolling chassis + rear wheels
	_add_child_box(root, Vector3(0.86, 0.10, 0.96), Vector3(0.0, 0.16, 0.0), _mat_steel_outlined)
	for wx in [-0.46, 0.46]:
		var wheel := MeshInstance3D.new()
		var wm := CylinderMesh.new()
		wm.top_radius = 0.18
		wm.bottom_radius = 0.18
		wm.height = 0.08
		wm.radial_segments = 12
		wm.material = _mat_steel
		wheel.mesh = wm
		wheel.rotation_degrees.z = 90.0
		wheel.position = Vector3(wx, 0.18, -0.26)
		root.add_child(wheel)
	# Twin pressurized gas cylinders (cyan O2 + amber acetylene)
	for cyl_spec in [
		{"x": -0.20, "col": Color(0.14, 0.62, 0.78), "h": 1.32},
		{"x": 0.20, "col": Color(0.82, 0.48, 0.12), "h": 1.18},
	]:
		var cmat := StylizedMaterialLibScript.make_corrugated_metal_material(
			cyl_spec["col"] as Color, Vector3(1.0, 1.0, 1.0), 0.48, 0.36, true, 0.014
		)
		var ch := float(cyl_spec["h"])
		var tank := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.14
		tm.bottom_radius = 0.14
		tm.height = ch
		tm.radial_segments = 12
		tm.material = cmat
		tank.mesh = tm
		tank.position = Vector3(float(cyl_spec["x"]), 0.20 + ch * 0.5, -0.20)
		root.add_child(tank)
	# Arc welder power box + glowing status indicator
	_add_child_box(root, Vector3(0.56, 0.46, 0.42), Vector3(0.0, 0.44, 0.24), _mat_gunmetal)
	_add_child_box(root, Vector3(0.18, 0.08, 0.04), Vector3(0.0, 0.54, 0.46), _mat_emissive_cyan)
	_add_child_box(root, Vector3(0.66, 0.06, 0.06), Vector3(0.0, 0.92, -0.44), _mat_hazard)
	return root


func _build_fallback_scrap_pile() -> Node3D:
	var root := Node3D.new()
	var rust_mat := StylizedMaterialLibScript.make_corrugated_metal_material(
		Color(0.46, 0.24, 0.14), Vector3(2.0, 2.0, 1.0), 0.48, 0.62, true, 0.016
	)
	var plate_specs := [
		{"sz": Vector3(2.3, 0.24, 1.8), "pos": Vector3(0.0, 0.12, 0.0), "rot": Vector3(0.0, 12.0, 0.0), "mat": _mat_gunmetal},
		{"sz": Vector3(1.6, 0.18, 1.3), "pos": Vector3(-0.45, 0.42, 0.18), "rot": Vector3(18.0, -24.0, 22.0), "mat": rust_mat},
		{"sz": Vector3(1.9, 0.22, 0.34), "pos": Vector3(0.32, 0.62, -0.22), "rot": Vector3(-14.0, 36.0, -28.0), "mat": _mat_steel_outlined},
		{"sz": Vector3(1.1, 0.65, 0.9), "pos": Vector3(0.62, 0.36, 0.38), "rot": Vector3(8.0, -18.0, 6.0), "mat": _mat_hazard},
		{"sz": Vector3(0.42, 0.38, 0.42), "pos": Vector3(-0.18, 0.78, -0.10), "rot": Vector3(24.0, 40.0, -16.0), "mat": _mat_emissive_amber},
	]
	for sp in plate_specs:
		var m := _add_child_box(root, sp["sz"] as Vector3, sp["pos"] as Vector3, sp["mat"] as Material)
		m.rotation_degrees = sp["rot"] as Vector3
	return root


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


func _add_child_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)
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
	var _glb_path: String = ""

	func setup(title_txt: String, prompt_txt: String, accent_col: Color, callback: Callable, glb_path: String = "") -> void:
		_title = title_txt
		_prompt = prompt_txt
		_accent = accent_col
		_callback = callback
		_glb_path = glb_path

	func _ready() -> void:
		add_to_group("interactables")
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.1, 1.75, 0.85)
		col.shape = bs
		col.position = Vector3(0.0, 0.875, 0.0)
		add_child(col)

		var glb_loaded := false
		if not _glb_path.is_empty():
			var kiosk_glb := GLBModelLoaderScript.load_glb_if_exists(_glb_path)
			if kiosk_glb != null:
				kiosk_glb.name = "TerminalGLB"
				add_child(kiosk_glb)
				GLBModelLoaderScript.auto_scale_and_ground_footprint(kiosk_glb, 1.85, 1.35, true)
				AssetResolver.apply_cel_style(kiosk_glb, _accent)
				StylizedMaterialLibScript.apply_ink_outline_recursive(kiosk_glb, 0.016)
				glb_loaded = true

		if not glb_loaded:
			var hull_mat := StylizedMaterialLibScript.make_gunmetal_material(
				Color(0.11, 0.14, 0.19), Vector3(1.0, 1.0, 1.0), 0.78, 0.32, false, true, 0.015
			)
			var hazard_mat := StylizedMaterialLibScript.make_hazard_material(
				Color(0.96, 0.68, 0.12), Color(0.08, 0.09, 0.11), Vector3(2.0, 1.0, 1.0), true, 0.012
			)
			var screen_mat := StylizedMaterialLibScript.make_emissive_material(_accent, 2.2)

			var base := MeshInstance3D.new()
			var base_m := BoxMesh.new()
			base_m.size = Vector3(1.18, 0.16, 0.88)
			base_m.material = hazard_mat
			base.mesh = base_m
			base.position = Vector3(0.0, 0.08, 0.0)
			add_child(base)

			var ped := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.95, 1.25, 0.65)
			pm.material = hull_mat
			ped.mesh = pm
			ped.position = Vector3(0.0, 0.72, 0.0)
			add_child(ped)

			for sx in [-0.52, 0.52]:
				var fin := MeshInstance3D.new()
				var fm := BoxMesh.new()
				fm.size = Vector3(0.08, 0.75, 0.38)
				fm.material = screen_mat
				fin.mesh = fm
				fin.position = Vector3(sx, 0.85, 0.12)
				add_child(fin)

			var bezel := MeshInstance3D.new()
			var bz := BoxMesh.new()
			bz.size = Vector3(0.96, 0.64, 0.10)
			bz.material = hull_mat
			bezel.mesh = bz
			bezel.position = Vector3(0.0, 1.50, 0.12)
			bezel.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
			add_child(bezel)

			var scr := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.84, 0.50, 0.06)
			sm.material = screen_mat
			scr.mesh = sm
			scr.position = Vector3(0.0, 1.50, 0.16)
			scr.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
			add_child(scr)

		var lbl := Label3D.new()
		lbl.text = _title
		lbl.font_size = 24
		lbl.pixel_size = 0.0068
		lbl.shaded = false
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.02, 0.05, 0.08)
		lbl.modulate = _accent
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, 2.30, 0.0)
		add_child(lbl)

		var clean_name := _title.replace("\n", " ").strip_edges()
		BuildingDoorTriggerScript.attach_doorway_and_trigger(
			self,
			clean_name,
			_prompt,
			_accent,
			func(_actor: Node) -> String: return interact(_actor),
			{
				"fallback_front_z": 0.45,
				"trigger_offset": 1.4,
				"trigger_radius": 3.4,
				"frame_width": 1.9,
				"frame_height": 2.25,
				"label_y": 2.95,
				"add_frame": not _glb_path.is_empty(),
				"add_label": false,
				"add_floor_pad": true,
				"node_name": "TerminalInteractTrigger",
			}
		)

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
				StylizedMaterialLibScript.apply_ink_outline_recursive(model, 0.014)
				add_child(model)
				built_model = true

		if not built_model:
			var hull_mat := StylizedMaterialLibScript.make_gunmetal_material(
				Color(0.20, 0.24, 0.30), Vector3(1.0, 1.0, 1.0), 0.72, 0.32, false, true, 0.016
			)
			var glow_mat := StylizedMaterialLibScript.make_emissive_material(accent, 2.1)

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
		var kind := str(_spec.get("kind", "trooper"))
		var base_mat := StylizedMaterialLibScript.make_hazard_material(
			Color(0.95, 0.68, 0.12), Color(0.09, 0.10, 0.12), Vector3(2.0, 1.0, 1.0), true, 0.014
		)
		var body_mat := StylizedMaterialLibScript.make_gunmetal_material(
			accent.darkened(0.28), Vector3(1.5, 1.5, 1.0), 0.62, 0.36, false, true, 0.016
		)
		var crit_mat := StylizedMaterialLibScript.make_emissive_material(Color(1.0, 0.90, 0.22), 2.8)

		# Weighted steel target stand base
		var stand := MeshInstance3D.new()
		var st_m := CylinderMesh.new()
		st_m.top_radius = 0.68 if kind == "trooper" else 0.88
		st_m.bottom_radius = 0.78 if kind == "trooper" else 0.98
		st_m.height = 0.16
		st_m.radial_segments = 12
		st_m.material = base_mat
		stand.mesh = st_m
		stand.position = Vector3(0.0, 0.08, 0.0)
		_mesh_pivot.add_child(stand)

		var body := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.42 if kind == "trooper" else 0.62
		bm.bottom_radius = 0.50 if kind == "trooper" else 0.72
		bm.height = 1.62
		bm.radial_segments = 12
		bm.material = body_mat
		body.mesh = bm
		body.position = Vector3(0.0, 0.96, 0.0)
		_mesh_pivot.add_child(body)

		# Armor bullseye chest ring
		var chest_ring := MeshInstance3D.new()
		var cr_t := TorusMesh.new()
		cr_t.inner_radius = 0.20 if kind == "trooper" else 0.30
		cr_t.outer_radius = 0.27 if kind == "trooper" else 0.39
		cr_t.material = crit_mat
		chest_ring.mesh = cr_t
		chest_ring.rotation_degrees.x = 90.0
		chest_ring.position = Vector3(0.0, 1.32, 0.46 if kind == "trooper" else 0.66)
		_mesh_pivot.add_child(chest_ring)

		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.38 if kind == "boss_core" else 0.28
		sm.height = sm.radius * 2.0
		sm.material = crit_mat
		head.mesh = sm
		head.position = Vector3(0.0, 2.02 if kind != "boss_core" else 1.58, 0.0)
		_mesh_pivot.add_child(head)

		_hp_label = Label3D.new()
		_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hp_label.font_size = 22
		_hp_label.pixel_size = 0.0068
		_hp_label.outline_size = 5
		_hp_label.position = Vector3(0.0, 2.80, 0.0)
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
