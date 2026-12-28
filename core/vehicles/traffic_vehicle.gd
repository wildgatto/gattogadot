class_name TrafficVehicle
extends CharacterBody3D

## Autonomous road traffic vehicle with on-the-fly [E] hijacking,
## driver ejection, damage stages (smoke/fire/2.5s critical countdown),
## bail-out, stylized explosion, and optional lootable corp cargo.

signal hijacked(vehicle: TrafficVehicle, actor: Node)
signal destroyed(vehicle: TrafficVehicle, world_pos: Vector3)
signal driver_ejected(vehicle: TrafficVehicle, spawned_actor: Node3D)

enum Archetype {
	CIVILIAN = 0,
	PATROL = 1,
	HAULER = 2,
}

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const VEHICLES_DIR: String = "res://packs/base_campaign/assets/models/vehicles"
const CIVILIAN_SEDAN_GLB_PATHS: Array[String] = [
	"res://packs/base_campaign/assets/models/vehicles/veh_civilian_sedan.glb",
	"res://models/vehicles/veh_civilian_sedan.glb",
]
const CORP_CRUISER_GLB_PATHS: Array[String] = [
	"res://packs/base_campaign/assets/models/vehicles/veh_corp_cruiser.glb",
	"res://models/vehicles/veh_corp_cruiser.glb",
]
const ROVER_GLB_PATHS: Array[String] = [
	"res://packs/base_campaign/assets/models/vehicles/veh_frontier_rover.glb",
	"res://models/vehicles/veh_frontier_rover.glb",
]
const SWAT_APC_GLB_PATHS: Array[String] = [
	"res://packs/base_campaign/assets/models/vehicles/veh_swat_apc.glb",
	"res://models/vehicles/veh_swat_apc.glb",
]

# Pack C — Civilian traffic variety archetypes with sensible speed/handling/health presets
const CIVILIAN_VARIANT_SPECS: Dictionary = {
	"muscle_coupe": {
		"name": "Muscle Coupe",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_muscle_coupe.glb",
		"hp": 145.0,
		"cruise_min": 12.0,
		"cruise_max": 15.2,
		"drive_max": 30.0,
		"boost": 41.0,
		"turn": 2.65,
		"size": Vector3(2.15, 1.38, 4.45),
	},
	"cargo_box_truck": {
		"name": "Cargo Box Truck",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_cargo_box_truck.glb",
		"hp": 260.0,
		"cruise_min": 7.6,
		"cruise_max": 9.6,
		"drive_max": 20.0,
		"boost": 26.5,
		"turn": 1.85,
		"size": Vector3(2.65, 2.95, 6.45),
	},
	"city_taxi": {
		"name": "City Taxi",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_city_taxi.glb",
		"hp": 150.0,
		"cruise_min": 10.6,
		"cruise_max": 13.4,
		"drive_max": 25.5,
		"boost": 35.0,
		"turn": 2.50,
		"size": Vector3(2.15, 1.52, 4.35),
	},
	"offroad_pickup": {
		"name": "Offroad Pickup",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_offroad_pickup.glb",
		"hp": 210.0,
		"cruise_min": 9.8,
		"cruise_max": 12.2,
		"drive_max": 24.0,
		"boost": 32.5,
		"turn": 2.20,
		"size": Vector3(2.35, 1.88, 5.10),
	},
	"cyber_motorcycle": {
		"name": "Cyber Motorcycle",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_cyber_motorcycle.glb",
		"hp": 95.0,
		"cruise_min": 13.2,
		"cruise_max": 16.5,
		"drive_max": 33.0,
		"boost": 44.0,
		"turn": 3.10,
		"size": Vector3(1.20, 1.25, 2.65),
	},
	"city_bus": {
		"name": "City Bus",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_city_bus.glb",
		"hp": 360.0,
		"cruise_min": 6.8,
		"cruise_max": 8.6,
		"drive_max": 18.0,
		"boost": 24.0,
		"turn": 1.60,
		"size": Vector3(2.85, 3.05, 8.60),
	},
	"corp_hover_van": {
		"name": "Corp Hover Van",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_corp_hover_van.glb",
		"hp": 225.0,
		"cruise_min": 10.2,
		"cruise_max": 13.0,
		"drive_max": 26.5,
		"boost": 36.0,
		"turn": 2.35,
		"size": Vector3(2.40, 2.05, 5.05),
	},
	"civilian_sedan": {
		"name": "Civic Sedan",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_civilian_sedan.glb",
		"hp": 140.0,
		"cruise_min": 9.8,
		"cruise_max": 12.6,
		"drive_max": 24.5,
		"boost": 34.0,
		"turn": 2.35,
		"size": Vector3(2.15, 1.48, 4.25),
	},
	"retro_hatchback": {
		"name": "Retro Hatchback",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_retro_hatchback.glb",
		"hp": 130.0,
		"cruise_min": 9.6,
		"cruise_max": 12.4,
		"drive_max": 24.0,
		"boost": 33.0,
		"turn": 2.55,
		"size": Vector3(2.00, 1.46, 3.85),
	},
	"sports_roadster": {
		"name": "Sports Roadster",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_sports_roadster.glb",
		"hp": 125.0,
		"cruise_min": 12.8,
		"cruise_max": 16.0,
		"drive_max": 32.0,
		"boost": 43.0,
		"turn": 2.85,
		"size": Vector3(2.10, 1.24, 4.30),
	},
	"ambulance_medvan": {
		"name": "Ambulance Medvan",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_ambulance_medvan.glb",
		"hp": 250.0,
		"cruise_min": 9.8,
		"cruise_max": 12.8,
		"drive_max": 25.0,
		"boost": 34.5,
		"turn": 2.05,
		"size": Vector3(2.45, 2.55, 5.65),
	},
	"food_truck": {
		"name": "Food Truck",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_food_truck.glb",
		"hp": 240.0,
		"cruise_min": 7.4,
		"cruise_max": 9.4,
		"drive_max": 19.5,
		"boost": 26.0,
		"turn": 1.85,
		"size": Vector3(2.55, 2.85, 6.10),
	},
	"flatbed_tow": {
		"name": "Flatbed Tow",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_flatbed_tow.glb",
		"hp": 275.0,
		"cruise_min": 7.8,
		"cruise_max": 10.0,
		"drive_max": 21.0,
		"boost": 28.0,
		"turn": 1.80,
		"size": Vector3(2.55, 2.35, 6.60),
	},
	"dune_buggy": {
		"name": "Dune Buggy",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_dune_buggy.glb",
		"hp": 115.0,
		"cruise_min": 11.4,
		"cruise_max": 14.5,
		"drive_max": 28.5,
		"boost": 38.5,
		"turn": 2.90,
		"size": Vector3(2.05, 1.55, 3.65),
	},
	"armored_cash_van": {
		"name": "Armored Cash Van",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_armored_cash_van.glb",
		"hp": 340.0,
		"cruise_min": 8.0,
		"cruise_max": 10.4,
		"drive_max": 21.5,
		"boost": 29.0,
		"turn": 1.90,
		"size": Vector3(2.55, 2.45, 5.75),
	},
	"delivery_keivan": {
		"name": "Delivery Keivan",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_delivery_keivan.glb",
		"hp": 120.0,
		"cruise_min": 8.8,
		"cruise_max": 11.4,
		"drive_max": 22.0,
		"boost": 30.0,
		"turn": 2.70,
		"size": Vector3(1.75, 1.92, 3.55),
	},
	"classic_station_wagon": {
		"name": "Classic Station Wagon",
		"glb": "res://packs/base_campaign/assets/models/vehicles/veh_classic_station_wagon.glb",
		"hp": 165.0,
		"cruise_min": 9.4,
		"cruise_max": 12.0,
		"drive_max": 24.0,
		"boost": 32.5,
		"turn": 2.25,
		"size": Vector3(2.15, 1.52, 4.85),
	},
}
const CIVILIAN_VARIANT_IDS: Array[String] = [
	"muscle_coupe",
	"cargo_box_truck",
	"city_taxi",
	"offroad_pickup",
	"cyber_motorcycle",
	"city_bus",
	"corp_hover_van",
	"civilian_sedan",
	"retro_hatchback",
	"sports_roadster",
	"ambulance_medvan",
	"food_truck",
	"flatbed_tow",
	"dune_buggy",
	"armored_cash_van",
	"delivery_keivan",
	"classic_station_wagon",
]

const CIVILIAN_PAINTS: Array[Color] = [
	Color(0.20, 0.56, 0.84), # Cobalt
	Color(0.84, 0.36, 0.22), # Terracotta
	Color(0.28, 0.66, 0.44), # Sage Green
	Color(0.92, 0.72, 0.20), # Ochre Yellow
	Color(0.76, 0.78, 0.82), # Silver Cloud
	Color(0.68, 0.26, 0.48), # Plum
	Color(0.22, 0.70, 0.74), # Teal
]

const CIVILIAN_NAMES: Array[String] = [
	"Civic Runner",
	"Metro Sedan",
	"Strider Coupe",
	"Transit Compact",
	"Wayfarer Hatch",
]

const CRITICAL_COUNTDOWN_SEC: float = 2.5
const SMOKE_THRESHOLD: float = 0.40
const CRITICAL_THRESHOLD: float = 0.15
const EXPLOSION_RADIUS: float = 9.5
const EXPLOSION_ENEMY_DAMAGE: float = 130.0
const CHASE_CAM_OFFSET: Vector3 = Vector3(0.0, 3.1, 6.8)
const CHASE_CAM_FOV: float = 74.0
const FREELOOK_SENS: float = 0.0024
const MAX_CHASSIS_ROLL_DEG: float = 6.5
const MAX_CHASSIS_PITCH_DEG: float = 4.2
const MAX_ROAD_PITCH_DEG: float = 22.0
const MAX_ROAD_ROLL_DEG: float = 16.0
const STEER_SMOOTH_RATE: float = 9.0
const HANDBRAKE_MIN_SPEED: float = 6.5
const HANDBRAKE_YAW_MULT: float = 1.9
const HANDBRAKE_SLIDE_RETAIN: float = 0.65
const WEAPON_RANGE: float = 110.0
const LIGHT_WEAPON_DAMAGE: float = 24.0
const LIGHT_WEAPON_COOLDOWN: float = 0.15
const HEAVY_WEAPON_DAMAGE: float = 42.0
const HEAVY_WEAPON_COOLDOWN: float = 0.24
const MAP_BOUND: float = 285.0
const RIGHT_LANE_OFFSET: float = 2.2
const WAYPOINT_ARRIVAL_RADIUS: float = 3.5
const LOOKAHEAD_DISTANCE: float = 7.5
const HEADWAY_DISTANCE: float = 10.0
const FAR_RAY_SAMPLE_DISTANCE: float = 60.0
const FAR_RAY_SAMPLE_INTERVAL: float = 0.1
const HEADWAY_STOP_DISTANCE: float = 5.2
const HEADWAY_LANE_WIDTH: float = 2.2

@export var archetype: Archetype = Archetype.CIVILIAN
@export var megacorp_name: String = "OmniSynergy Dynamics"
@export var hub_id: String = ""
@export var cruise_speed: float = 10.5
@export var drive_max_speed: float = 24.0
@export var drive_boost_speed: float = 34.0
@export var turn_speed: float = 2.35
@export var ride_height: float = 0.09
@export var is_cargo_hauler: bool = false
@export var is_encounter_unit: bool = false
@export var use_hover_bike_variant: bool = false
@export var civilian_variant_id: String = ""
@export var is_swat_apc: bool = false

var max_health: float = 140.0
var health: float = 140.0
var vehicle_display_name: String = "Civic Runner"
var loop_waypoints: Array[Vector3] = []
var loop_index: int = 0
var loop_direction: int = 1
var lane_offset: float = 0.0
var ai_enabled: bool = true
var cargo_dropped: bool = false
var _dead: bool = false
var _hijacked: bool = false
var _driver_ejected: bool = false
var _panicked: bool = false
var _panic_timer: float = 0.0
var _honk_cooldown: float = 0.0
var _heat_hit_cooldown: float = 0.0
var _critical_active: bool = false
var _critical_timer: float = CRITICAL_COUNTDOWN_SEC
var _critical_warned: bool = false
var _smoke_active: bool = false
var _detonating: bool = false
var _despawn_timer: float = 0.0
var _stalled: bool = false

var _rider: CharacterBody3D = null
var _rider_camera: Camera3D = null
var _rider_collision_layer: int = 0
var _rider_collision_mask: int = 0
var _mount_cooldown: float = 0.0
var _boost_energy: float = 100.0
var _ram_cooldown: float = 0.0
var _steer_smoothed: float = 0.0
var _prev_forward_speed: float = 0.0
var _handbrake_drift: bool = false
var _tire_smoke_particles: Array[GPUParticles3D] = []
var _visual_pitch: float = 0.0
var _visual_roll: float = 0.0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _cockpit_view: bool = true
var _mouse_look_idle_timer: float = 0.0
var _wheel_spin: float = 0.0
var _siren_time: float = 0.0
var _brake_factor: float = 1.0
var _weapon_cooldown: float = 0.0
var _muzzle_timer: float = 0.0
var _turret_recoil: float = 0.0
var _loaded_glb_path: String = ""
static var _discovered_vehicle_glbs: Array[String] = []
static var _glb_discovery_done: bool = false

var _using_glb: bool = false

var _visual_root: Node3D = null
var _chassis_pivot: Node3D = null
var _camera_pivot: Node3D = null
var _camera: Camera3D = null
var _weapon_pivot: Node3D = null
var _weapon_barrel: Node3D = null
var _weapon_muzzle: Node3D = null
var _muzzle_light: OmniLight3D = null
var _collision_shape: CollisionShape3D = null
var _obstacle_ray: RayCast3D = null
var _ground_ray: RayCast3D = null
var _far_ray_timer: float = 0.0
var _player_ref: Node3D = null
var _smoke_particles: GPUParticles3D = null
var _fire_particles: GPUParticles3D = null
var _lightbar_left: MeshInstance3D = null
var _lightbar_right: MeshInstance3D = null
var _badge_label: Label3D = null
var _wheels: Array[Node3D] = []
var _front_wheel_pivots: Array[Node3D] = []
var _headlight_spot: SpotLight3D = null
var _headlight_lens_mats: Array[StandardMaterial3D] = []
var _paint_color: Color = Color(0.20, 0.56, 0.84)
var _accent_color: Color = Color(1.0, 0.58, 0.14)
var _collider_size: Vector3 = Vector3(2.2, 1.55, 4.4)
var _hood_local_pos: Vector3 = Vector3(0.0, 1.25, -1.35)
var _base_cam_offset: Vector3 = CHASE_CAM_OFFSET
var _fleeing_civilians: Array[Node3D] = []


static func get_megacorp_palette(corp_name: String) -> Dictionary:
	var lower := corp_name.to_lower()
	if lower.contains("vektor"):
		return {
			"short": "VektorCore",
			"body": Color(0.09, 0.14, 0.22),
			"accent": Color(0.18, 0.88, 1.0),
			"light_a": Color(0.18, 0.90, 1.0),
			"light_b": Color(0.95, 0.98, 1.0),
		}
	if lower.contains("nullforge") or lower.contains("null"):
		return {
			"short": "NullForge",
			"body": Color(0.15, 0.10, 0.14),
			"accent": Color(1.0, 0.22, 0.28),
			"light_a": Color(1.0, 0.20, 0.26),
			"light_b": Color(1.0, 0.72, 0.16),
		}
	return {
		"short": "OmniSynergy",
		"body": Color(0.16, 0.17, 0.21),
		"accent": Color(1.0, 0.58, 0.14),
		"light_a": Color(1.0, 0.56, 0.12),
		"light_b": Color(1.0, 0.24, 0.22),
	}


func configure(
	p_archetype: Archetype,
	p_corp: String,
	p_hub_id: String,
	p_waypoints: Array[Vector3] = [],
	p_start_idx: int = 0,
	p_direction: int = 1,
	p_lane_offset: float = 0.0,
	p_hover_bike_variant: bool = false
) -> void:
	archetype = p_archetype
	megacorp_name = p_corp
	hub_id = p_hub_id
	loop_waypoints = p_waypoints.duplicate()
	loop_direction = 1 if p_direction >= 0 else -1
	loop_index = posmod(p_start_idx, maxi(loop_waypoints.size(), 1))
	lane_offset = p_lane_offset
	use_hover_bike_variant = p_hover_bike_variant

	var pal := get_megacorp_palette(megacorp_name)
	var corp_short := str(pal["short"])

	match archetype:
		Archetype.PATROL:
			max_health = 240.0
			cruise_speed = randf_range(11.5, 13.8)
			drive_max_speed = 28.0
			drive_boost_speed = 38.0
			vehicle_display_name = "%s Patrol Cruiser" % corp_short
			_paint_color = pal["body"] as Color
			_accent_color = pal["accent"] as Color
			_collider_size = Vector3(2.3, 1.65, 4.55)
			_hood_local_pos = Vector3(0.0, 1.32, -1.45)
			_base_cam_offset = Vector3(0.0, 3.25, 7.2)
		Archetype.HAULER:
			max_health = 420.0
			cruise_speed = randf_range(7.2, 8.8)
			drive_max_speed = 19.5
			drive_boost_speed = 26.5
			is_cargo_hauler = true
			vehicle_display_name = "%s Armored Hauler" % corp_short
			_paint_color = (pal["body"] as Color).lightened(0.08)
			_accent_color = pal["accent"] as Color
			_collider_size = Vector3(2.85, 2.55, 6.8)
			_hood_local_pos = Vector3(0.0, 1.85, -2.55)
			_base_cam_offset = Vector3(0.0, 4.4, 9.6)
		_:
			max_health = 140.0
			cruise_speed = randf_range(9.5, 12.6)
			drive_max_speed = 24.5
			drive_boost_speed = 34.0
			if use_hover_bike_variant:
				vehicle_display_name = "Street Hover Bike"
				_collider_size = Vector3(1.5, 1.25, 3.1)
				_hood_local_pos = Vector3(0.0, 0.95, -0.95)
				_base_cam_offset = Vector3(0.0, 2.55, 5.4)
			else:
				vehicle_display_name = CIVILIAN_NAMES[randi() % CIVILIAN_NAMES.size()]
				_collider_size = Vector3(2.15, 1.48, 4.25)
				_hood_local_pos = Vector3(0.0, 1.15, -1.35)
				_base_cam_offset = Vector3(0.0, 3.0, 6.6)
			_paint_color = CIVILIAN_PAINTS[randi() % CIVILIAN_PAINTS.size()]
			_accent_color = Color(0.95, 0.85, 0.45)

	health = max_health


func set_stalled(stalled: bool, start_smoking: bool = true) -> void:
	_stalled = stalled
	ai_enabled = not stalled
	if start_smoking and _smoke_particles != null:
		_smoke_active = true
		_smoke_particles.emitting = true


func _ready() -> void:
	add_to_group("traffic_vehicles")
	add_to_group("vehicles")
	add_to_group("interactables")
	if is_cargo_hauler:
		add_to_group("convoy_haulers")
	collision_layer = 1
	collision_mask = 1
	health = max_health
	_ensure_nodes()
	_build_visuals()
	_build_night_headlights()
	_build_damage_particles()
	_build_tire_smoke_particles()
	_sync_night_lights_from_manager()
	if _stalled and _smoke_particles != null:
		_smoke_active = true
		_smoke_particles.emitting = true


func _ensure_nodes() -> void:
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = _collider_size
	_collision_shape.shape = box
	_collision_shape.position = Vector3(0.0, _collider_size.y * 0.5, 0.0)
	add_child(_collision_shape)

	_ground_ray = RayCast3D.new()
	_ground_ray.name = "GroundRay"
	_ground_ray.position = Vector3(0.0, 1.2, 0.0)
	_ground_ray.target_position = Vector3(0.0, -5.5, 0.0)
	_ground_ray.collision_mask = 1
	_ground_ray.enabled = false
	add_child(_ground_ray)

	_obstacle_ray = RayCast3D.new()
	_obstacle_ray.name = "ObstacleRay"
	_obstacle_ray.position = Vector3(0.0, 1.0, -_collider_size.z * 0.5 - 0.1)
	_obstacle_ray.target_position = Vector3(0.0, 0.0, -10.5)
	_obstacle_ray.collision_mask = 1
	_obstacle_ray.enabled = true
	add_child(_obstacle_ray)

	_camera_pivot = Node3D.new()
	_camera_pivot.name = "ChaseCameraPivot"
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.position = _base_cam_offset
	_camera.fov = CHASE_CAM_FOV
	_camera_pivot.add_child(_camera)
	_camera.look_at_from_position(_base_cam_offset, Vector3(0.0, 1.35, -3.0), Vector3.UP)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_chassis_pivot = Node3D.new()
	_chassis_pivot.name = "ChassisPivot"
	_visual_root.add_child(_chassis_pivot)

	var loaded := _try_load_glb_for_archetype()
	if loaded != null:
		_using_glb = true
		loaded.name = "VehicleGLB"
		_chassis_pivot.add_child(loaded)
		if archetype == Archetype.PATROL:
			_attach_patrol_lightbar(_collider_size.y + 0.15, -0.25)
			_attach_corp_badge(_collider_size.y + 0.65)
		elif archetype == Archetype.HAULER:
			_attach_corp_badge(_collider_size.y + 0.85)
		_build_mounted_weapon_if_armed()
		return

	match archetype:
		Archetype.HAULER:
			_build_procedural_hauler()
		Archetype.PATROL:
			_build_procedural_patrol()
		_:
			if use_hover_bike_variant:
				_build_procedural_bike()
			else:
				_build_procedural_civilian()
	_build_mounted_weapon_if_armed()


static func _glb_file_exists(path: String) -> bool:
	if path.is_empty():
		return false
	var gpath := ProjectSettings.globalize_path(path)
	return ResourceLoader.exists(path) or FileAccess.file_exists(gpath) or FileAccess.file_exists(path)


static func _discover_all_vehicle_glbs() -> Array[String]:
	if _glb_discovery_done:
		return _discovered_vehicle_glbs
	_glb_discovery_done = true
	_discovered_vehicle_glbs.clear()
	var seen: Dictionary = {}
	var search_dirs: Array[String] = [
		VEHICLES_DIR,
		AssetResolver.DIR_CONVOY_HAULER,
		AssetResolver.DIR_HOVER_BIKE,
	]
	for d in search_dirs:
		for path in AssetResolver.list_models(d):
			if not seen.has(path):
				seen[path] = true
				_discovered_vehicle_glbs.append(path)
		var dir := DirAccess.open(d)
		if dir != null:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while not fname.is_empty():
				if not dir.current_is_dir():
					var lower := fname.to_lower()
					if lower.ends_with(".glb") or lower.ends_with(".gltf"):
						var full_path := d.path_join(fname)
						if not seen.has(full_path):
							seen[full_path] = true
							_discovered_vehicle_glbs.append(full_path)
				fname = dir.get_next()
			dir.list_dir_end()
	_discovered_vehicle_glbs.sort()
	return _discovered_vehicle_glbs


static func _is_air_vehicle_glb(path: String) -> bool:
	return path.get_file().to_lower().begins_with("air_")


static func _is_bike_glb(path: String) -> bool:
	var f := path.get_file().to_lower()
	return "bike" in f or "cycle" in f or "motor" in f


static func _is_heavy_glb(path: String) -> bool:
	var f := path.get_file().to_lower()
	return "hauler" in f or "convoy" in f or "truck" in f or "bus" in f or "apc" in f or "cargo_lifter" in f


static func _pick_fallback_vehicle_glb(size_class: String, variant_hint: String = "") -> String:
	var all_glbs := _discover_all_vehicle_glbs()
	if all_glbs.is_empty():
		return ""
	var ground_all: Array[String] = []
	for p in all_glbs:
		if not _is_air_vehicle_glb(p):
			ground_all.append(p)
	var pool_tier_1: Array[String] = []
	var pool_tier_2: Array[String] = []
	var pool_tier_3: Array[String] = []
	var hint_tokens := variant_hint.to_lower().split("_", false)

	match size_class:
		"heavy":
			for p in ground_all:
				if _is_heavy_glb(p):
					pool_tier_1.append(p)
				elif not _is_bike_glb(p):
					pool_tier_2.append(p)
			for p in all_glbs:
				if _is_air_vehicle_glb(p) and ("cargo" in p.get_file().to_lower() or "lifter" in p.get_file().to_lower()):
					pool_tier_3.append(p)
		"bike":
			for p in ground_all:
				var fl := p.get_file().to_lower()
				if _is_bike_glb(p):
					pool_tier_1.append(p)
				elif "skimmer" in fl or "rover" in fl:
					pool_tier_2.append(p)
		_:
			for p in ground_all:
				var fl := p.get_file().to_lower()
				var hint_hit := false
				for tok in hint_tokens:
					if tok.length() >= 3 and tok in fl:
						hint_hit = true
						break
				if hint_hit:
					pool_tier_1.append(p)
				elif not _is_bike_glb(p) and not _is_heavy_glb(p):
					pool_tier_2.append(p)
				elif not _is_bike_glb(p):
					pool_tier_3.append(p)

	var chosen_pool: Array[String] = []
	if not pool_tier_1.is_empty():
		chosen_pool = pool_tier_1
	elif not pool_tier_2.is_empty():
		chosen_pool = pool_tier_2
	elif not pool_tier_3.is_empty():
		chosen_pool = pool_tier_3
	elif not ground_all.is_empty():
		chosen_pool = ground_all
	else:
		chosen_pool = all_glbs

	if chosen_pool.size() == 1:
		return chosen_pool[0]
	var idx := (absi(variant_hint.hash()) % chosen_pool.size()) if not variant_hint.is_empty() else (randi() % chosen_pool.size())
	return chosen_pool[idx]


func _apply_vehicle_style(node: Node3D, paint: Color, accent: Color) -> void:
	var has_textured_surface := false
	var scan_stack: Array[Node] = [node]
	while not scan_stack.is_empty():
		var cur_scan: Node = scan_stack.pop_back()
		if cur_scan is MeshInstance3D:
			var mi_scan := cur_scan as MeshInstance3D
			if mi_scan.mesh != null:
				for s in range(mi_scan.mesh.get_surface_count()):
					var m_scan := mi_scan.get_active_material(s)
					if m_scan is StandardMaterial3D and (m_scan as StandardMaterial3D).albedo_texture != null:
						has_textured_surface = true
						break
		if has_textured_surface:
			break
		for ch in cur_scan.get_children():
			scan_stack.append(ch)

	# Only apply cel-shader conversion to untextured procedural/fallback meshes, not textured vehicle GLBs.
	if not has_textured_surface:
		AssetResolver.apply_cel_style(node, accent)

	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(s)
					if mat is BaseMaterial3D:
						var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						if dup != null:
							if dup is StandardMaterial3D:
								var std := dup as StandardMaterial3D
								if std.albedo_texture != null:
									std.albedo_color = Color.WHITE
									if std.emission_texture == null:
										std.emission_enabled = false
										std.emission = Color.BLACK
										std.emission_energy_multiplier = 0.0
								else:
									std.albedo_color = std.albedo_color.lerp(paint, 0.45)
									if has_textured_surface:
										if std.emission_texture == null:
											std.emission_enabled = false
											std.emission = Color.BLACK
											std.emission_energy_multiplier = 0.0
									elif std.emission_enabled:
										std.emission = std.emission.lerp(accent, 0.55)
							StylizedMaterialLibScript.apply_ink_outline(dup, 0.018)
							mi.set_surface_override_material(s, dup)
					elif mat is ShaderMaterial:
						var smat := (mat as ShaderMaterial).duplicate() as ShaderMaterial
						if smat != null:
							smat.set_shader_parameter("rim_color", accent)
							mi.set_surface_override_material(s, smat)
		for ch in cur.get_children():
			stack.append(ch)


func _instantiate_vehicle_glb(path: String, target_height: float, max_footprint: float, paint: Color, accent: Color) -> Node3D:
	if not _glb_file_exists(path):
		return null
	var node := GLBModelLoader.load_glb(path)
	if node == null:
		return null
	_loaded_glb_path = path
	var oriented := GLBModelLoader.auto_orient_and_scale_vehicle(node, target_height, max_footprint)
	_apply_vehicle_style(oriented, paint, accent)
	return oriented


func _load_vehicle_glb_from_paths(paths: Array[String], target_height: float, max_footprint: float, accent: Color) -> Node3D:
	for path in paths:
		var node := _instantiate_vehicle_glb(path, target_height, max_footprint, _paint_color, accent)
		if node != null:
			return node
	return null


func _try_load_glb_for_archetype() -> Node3D:
	var target_h := _collider_size.y
	var max_fp := _collider_size.z

	if archetype == Archetype.HAULER:
		var hauler_models := AssetResolver.list_models(AssetResolver.DIR_CONVOY_HAULER)
		if not hauler_models.is_empty():
			var hnode := _instantiate_vehicle_glb(hauler_models[0], target_h, max_fp, _paint_color, _accent_color)
			if hnode != null:
				return hnode
		var hfallback := _pick_fallback_vehicle_glb("heavy", "hauler")
		if not hfallback.is_empty():
			return _instantiate_vehicle_glb(hfallback, target_h, max_fp, _paint_color, _accent_color)
		return null

	if archetype == Archetype.PATROL:
		if is_swat_apc:
			var apc := _load_vehicle_glb_from_paths(SWAT_APC_GLB_PATHS, target_h, max_fp, _accent_color)
			if apc != null:
				return apc
		var cruiser := _load_vehicle_glb_from_paths(CORP_CRUISER_GLB_PATHS, target_h, max_fp, _accent_color)
		if cruiser != null:
			return cruiser
		var rover := _load_vehicle_glb_from_paths(ROVER_GLB_PATHS, target_h, max_fp, _accent_color)
		if rover != null:
			return rover
		var pclass := "heavy" if is_swat_apc else "sedan"
		var phint := "apc" if is_swat_apc else "cruiser_rover"
		var pfallback := _pick_fallback_vehicle_glb(pclass, phint)
		if not pfallback.is_empty():
			return _instantiate_vehicle_glb(pfallback, target_h, max_fp, _paint_color, _accent_color)
		return null

	if not civilian_variant_id.is_empty() and CIVILIAN_VARIANT_SPECS.has(civilian_variant_id):
		var vspec: Dictionary = CIVILIAN_VARIANT_SPECS[civilian_variant_id]
		var vglb: String = str(vspec.get("glb", ""))
		if not vglb.is_empty():
			var vnode := _instantiate_vehicle_glb(vglb, target_h, max_fp, _paint_color, _accent_color)
			if vnode != null:
				return vnode

	if use_hover_bike_variant or civilian_variant_id == "cyber_motorcycle":
		var bike_models := AssetResolver.list_models(AssetResolver.DIR_HOVER_BIKE)
		if not bike_models.is_empty():
			var bnode := _instantiate_vehicle_glb(bike_models[0], target_h, max_fp, _paint_color, _accent_color)
			if bnode != null:
				return bnode
		var bfallback := _pick_fallback_vehicle_glb("bike", "bike_cycle")
		if not bfallback.is_empty():
			return _instantiate_vehicle_glb(bfallback, target_h, max_fp, _paint_color, _accent_color)
		return null

	var sedan := _load_vehicle_glb_from_paths(CIVILIAN_SEDAN_GLB_PATHS, target_h, max_fp, _accent_color)
	if sedan != null:
		return sedan

	var size_class := "sedan"
	if civilian_variant_id in [
		"cargo_box_truck",
		"city_bus",
		"ambulance_medvan",
		"food_truck",
		"flatbed_tow",
		"armored_cash_van",
	]:
		size_class = "heavy"
	var cfallback := _pick_fallback_vehicle_glb(size_class, civilian_variant_id)
	if not cfallback.is_empty():
		return _instantiate_vehicle_glb(cfallback, target_h, max_fp, _paint_color, _accent_color)
	return null


func set_civilian_variant(variant_id: String) -> void:
	if not CIVILIAN_VARIANT_SPECS.has(variant_id):
		return
	civilian_variant_id = variant_id
	var spec: Dictionary = CIVILIAN_VARIANT_SPECS[variant_id]
	max_health = float(spec.get("hp", 140.0))
	health = max_health
	cruise_speed = randf_range(float(spec.get("cruise_min", 9.5)), float(spec.get("cruise_max", 12.6)))
	drive_max_speed = float(spec.get("drive_max", 24.5))
	drive_boost_speed = float(spec.get("boost", 34.0))
	turn_speed = float(spec.get("turn", 2.35))
	vehicle_display_name = str(spec.get("name", vehicle_display_name))
	_collider_size = spec.get("size", _collider_size) as Vector3
	_hood_local_pos = Vector3(0.0, _collider_size.y * 0.72, -_collider_size.z * 0.34)
	_base_cam_offset = Vector3(0.0, maxf(2.8, _collider_size.y * 1.8), maxf(5.6, _collider_size.z * 1.55))


func set_swat_apc(heat_lvl: int = 4) -> void:
	archetype = Archetype.PATROL
	is_swat_apc = true
	max_health = 420.0 + float(heat_lvl) * 80.0
	health = max_health
	cruise_speed = 13.5
	drive_max_speed = 25.0
	drive_boost_speed = 34.0
	turn_speed = 1.95
	vehicle_display_name = "SWAT Compliance APC"
	_paint_color = Color(0.08, 0.10, 0.14)
	_accent_color = Color(1.0, 0.22, 0.22)
	_collider_size = Vector3(2.85, 2.55, 6.20)
	_hood_local_pos = Vector3(0.0, 1.85, -2.25)
	_base_cam_offset = Vector3(0.0, 4.4, 9.6)


func _make_ink_mat(col: Color, metallic: float = 0.28, roughness: float = 0.42) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_outline_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.albedo_color = Color(0.03, 0.04, 0.06)
	return mat


func _add_outlined_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, outline_pad: float = 0.06) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if CombatJuice.is_high_quality() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	var hull := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = sz + Vector3(outline_pad, outline_pad, outline_pad)
	om.material = _make_outline_mat()
	hull.mesh = om
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(hull)
	return mi


func _add_glow_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, energy: float = 2.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_wheel_set(offsets: Array[Dictionary], radius: float, width: float, rim_col: Color) -> void:
	_wheels.clear()
	_front_wheel_pivots.clear()
	var tire_mat := _make_ink_mat(Color(0.06, 0.07, 0.09), 0.1, 0.9)
	var rim_mat := _make_ink_mat(rim_col, 0.72, 0.3)
	for wd in offsets:
		var pivot := Node3D.new()
		pivot.position = wd["pos"] as Vector3
		_chassis_pivot.add_child(pivot)
		if bool(wd.get("front", false)):
			_front_wheel_pivots.append(pivot)
		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius
		cyl.bottom_radius = radius
		cyl.height = width
		cyl.radial_segments = 12
		cyl.material = tire_mat
		wheel.mesh = cyl
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		pivot.add_child(wheel)
		var hub := MeshInstance3D.new()
		var hcyl := CylinderMesh.new()
		hcyl.top_radius = radius * 0.52
		hcyl.bottom_radius = radius * 0.52
		hcyl.height = width + 0.04
		hcyl.radial_segments = 10
		hcyl.material = rim_mat
		hub.mesh = hcyl
		wheel.add_child(hub)
		_wheels.append(wheel)


func _build_procedural_civilian() -> void:
	var body_mat := _make_ink_mat(_paint_color, 0.32, 0.38)
	var trim_mat := _make_ink_mat(Color(0.12, 0.14, 0.17), 0.55, 0.5)
	var glass_mat := _make_ink_mat(Color(0.10, 0.22, 0.30), 0.85, 0.14)

	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.58, 0.0), Vector3(1.96, 0.62, 4.05), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.12, 0.15), Vector3(1.66, 0.52, 2.05), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.10, -0.78), Vector3(1.52, 0.42, 0.52), glass_mat, Vector3(-28.0, 0.0, 0.0), 0.03)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.10, 1.08), Vector3(1.48, 0.40, 0.42), glass_mat, Vector3(26.0, 0.0, 0.0), 0.03)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.42, -2.06), Vector3(2.04, 0.26, 0.22), trim_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.44, 2.06), Vector3(2.02, 0.26, 0.20), trim_mat)

	for sx in [-0.66, 0.66]:
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.66, -2.04), Vector3(0.42, 0.12, 0.06), Color(1.0, 0.96, 0.82), 2.4)
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.68, 2.04), Vector3(0.46, 0.12, 0.06), Color(1.0, 0.16, 0.18), 2.6)

	_add_wheel_set([
		{"pos": Vector3(-1.02, 0.38, -1.26), "front": true},
		{"pos": Vector3(1.02, 0.38, -1.26), "front": true},
		{"pos": Vector3(-1.02, 0.38, 1.24), "front": false},
		{"pos": Vector3(1.02, 0.38, 1.24), "front": false},
	], 0.38, 0.28, Color(0.75, 0.78, 0.82))


func _build_procedural_bike() -> void:
	var body_mat := _make_ink_mat(_paint_color, 0.48, 0.32)
	var trim_mat := _make_ink_mat(Color(0.08, 0.10, 0.13), 0.7, 0.42)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.62, 0.0), Vector3(0.95, 0.48, 2.85), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.86, -0.82), Vector3(0.78, 0.28, 0.92), trim_mat, Vector3(16.0, 0.0, 0.0))
	_add_glow_box(_chassis_pivot, Vector3(0.0, 0.68, -1.46), Vector3(0.55, 0.10, 0.08), Color(1.0, 0.94, 0.78), 3.0)
	_add_glow_box(_chassis_pivot, Vector3(0.0, 0.62, 1.46), Vector3(0.58, 0.14, 0.08), Color(0.18, 0.92, 1.0), 3.2)


func _build_procedural_patrol() -> void:
	var body_mat := _make_ink_mat(_paint_color, 0.64, 0.34)
	var accent_mat := _make_ink_mat(_accent_color, 0.35, 0.38)
	var glass_mat := _make_ink_mat(Color(0.06, 0.12, 0.18), 0.9, 0.12)

	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.64, 0.0), Vector3(2.14, 0.68, 4.38), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.66, 0.0), Vector3(2.18, 0.18, 2.40), accent_mat, Vector3.ZERO, 0.04)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.24, 0.12), Vector3(1.80, 0.56, 2.15), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.20, -0.85), Vector3(1.66, 0.44, 0.55), glass_mat, Vector3(-24.0, 0.0, 0.0), 0.03)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.52, -2.26), Vector3(2.26, 0.42, 0.28), accent_mat)

	for sx in [-0.72, 0.72]:
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.74, -2.20), Vector3(0.42, 0.14, 0.07), _accent_color, 3.2)
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.74, 2.20), Vector3(0.48, 0.14, 0.07), Color(1.0, 0.18, 0.22), 2.8)

	_attach_patrol_lightbar(1.64, 0.0)
	_attach_corp_badge(2.25)

	_add_wheel_set([
		{"pos": Vector3(-1.12, 0.44, -1.36), "front": true},
		{"pos": Vector3(1.12, 0.44, -1.36), "front": true},
		{"pos": Vector3(-1.12, 0.44, 1.34), "front": false},
		{"pos": Vector3(1.12, 0.44, 1.34), "front": false},
	], 0.44, 0.34, _accent_color)


func _build_procedural_hauler() -> void:
	var body_mat := _make_ink_mat(_paint_color, 0.58, 0.46)
	var accent_mat := _make_ink_mat(_accent_color, 0.42, 0.40)
	var dark_mat := _make_ink_mat(Color(0.08, 0.09, 0.11), 0.65, 0.6)

	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.15, -2.15), Vector3(2.45, 1.65, 2.15), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.38, 0.95), Vector3(2.75, 2.10, 4.35), body_mat)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 1.38, 0.95), Vector3(2.82, 0.30, 3.85), accent_mat, Vector3.ZERO, 0.04)
	_add_outlined_box(_chassis_pivot, Vector3(0.0, 0.65, -3.32), Vector3(2.65, 0.55, 0.34), dark_mat)
	for sx in [-0.88, 0.88]:
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.98, -3.24), Vector3(0.45, 0.16, 0.08), _accent_color, 3.0)
		_add_glow_box(_chassis_pivot, Vector3(sx, 0.92, 3.16), Vector3(0.50, 0.16, 0.08), Color(1.0, 0.18, 0.22), 2.8)

	_attach_corp_badge(3.05)

	_add_wheel_set([
		{"pos": Vector3(-1.38, 0.58, -2.2), "front": true},
		{"pos": Vector3(1.38, 0.58, -2.2), "front": true},
		{"pos": Vector3(-1.38, 0.58, 0.45), "front": false},
		{"pos": Vector3(1.38, 0.58, 0.45), "front": false},
		{"pos": Vector3(-1.38, 0.58, 2.15), "front": false},
		{"pos": Vector3(1.38, 0.58, 2.15), "front": false},
	], 0.58, 0.42, _accent_color)


func _attach_patrol_lightbar(y_pos: float, z_pos: float) -> void:
	var pal := get_megacorp_palette(megacorp_name)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.22, 0.12, 0.28)
	bm.material = _make_ink_mat(Color(0.08, 0.09, 0.12), 0.7, 0.4)
	base.mesh = bm
	base.position = Vector3(0.0, y_pos, z_pos)
	_chassis_pivot.add_child(base)

	_lightbar_left = _add_glow_box(_chassis_pivot, Vector3(-0.36, y_pos + 0.09, z_pos), Vector3(0.42, 0.14, 0.22), pal["light_a"] as Color, 4.2)
	_lightbar_right = _add_glow_box(_chassis_pivot, Vector3(0.36, y_pos + 0.09, z_pos), Vector3(0.42, 0.14, 0.22), pal["light_b"] as Color, 4.2)


func _attach_corp_badge(y_pos: float) -> void:
	var pal := get_megacorp_palette(megacorp_name)
	_badge_label = Label3D.new()
	_badge_label.text = str(pal["short"]).to_upper()
	_badge_label.font_size = 28
	_badge_label.pixel_size = 0.011
	_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_badge_label.modulate = pal["accent"] as Color
	_badge_label.outline_size = 6
	_badge_label.position = Vector3(0.0, y_pos, 0.0)
	_chassis_pivot.add_child(_badge_label)


func _build_night_headlights() -> void:
	_headlight_lens_mats.clear()
	var front_z := -_collider_size.z * 0.5 - 0.04
	var lens_y := 0.94 if archetype == Archetype.HAULER else 0.72
	var lens_x := 0.84 if archetype == Archetype.HAULER else (0.0 if use_hover_bike_variant else 0.68)
	var positions: Array[Vector3] = []
	if use_hover_bike_variant:
		positions.append(Vector3(0.0, lens_y, front_z))
	else:
		positions.append(Vector3(-lens_x, lens_y, front_z))
		positions.append(Vector3(lens_x, lens_y, front_z))
	for lp in positions:
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(1.0, 0.96, 0.84)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.94, 0.78)
		lm.emission_energy_multiplier = 1.4
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42 if not use_hover_bike_variant else 0.52, 0.12, 0.06)
		bm.material = lm
		mi.mesh = bm
		mi.position = lp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_chassis_pivot.add_child(mi)
		_headlight_lens_mats.append(lm)

	_headlight_spot = SpotLight3D.new()
	_headlight_spot.name = "TrafficHeadlightSpot"
	_headlight_spot.position = Vector3(0.0, lens_y + 0.05, front_z - 0.08)
	_headlight_spot.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
	_headlight_spot.light_color = Color(1.0, 0.94, 0.80)
	_headlight_spot.light_energy = 3.8
	_headlight_spot.spot_range = 28.0 if archetype != Archetype.HAULER else 34.0
	_headlight_spot.spot_angle = 32.0
	_headlight_spot.spot_attenuation = 1.35
	_headlight_spot.shadow_enabled = false  # Keep AI traffic lightweight on all presets
	_headlight_spot.visible = false
	_chassis_pivot.add_child(_headlight_spot)


func _sync_night_lights_from_manager() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var mgr := get_tree().get_first_node_in_group("atmosphere_weather_manager")
	if mgr != null and mgr.has_method("is_night"):
		var active_night := bool(mgr.call("is_night"))
		if mgr.has_method("is_suspended") and bool(mgr.call("is_suspended")):
			active_night = false
		set_night_lights(active_night, CombatJuice.is_high_quality())


func set_night_lights(is_night: bool, is_high_quality: bool) -> void:
	for lm in _headlight_lens_mats:
		if lm != null:
			lm.emission_energy_multiplier = 4.4 if is_night else 1.1
	if _headlight_spot != null and is_instance_valid(_headlight_spot):
		_headlight_spot.shadow_enabled = false
		_headlight_spot.visible = is_night and is_high_quality


func _build_damage_particles() -> void:
	_smoke_particles = GPUParticles3D.new()
	_smoke_particles.name = "EngineSmokeParticles"
	_smoke_particles.amount = 18 if CombatJuice.is_high_quality() else 10
	_smoke_particles.lifetime = 1.1
	_smoke_particles.emitting = false
	var smat := ParticleProcessMaterial.new()
	smat.direction = Vector3(0.0, 1.0, 0.2)
	smat.spread = 28.0
	smat.initial_velocity_min = 1.8
	smat.initial_velocity_max = 3.8
	smat.gravity = Vector3(0.0, 1.6, 0.0)
	smat.scale_min = 0.55
	smat.scale_max = 1.45
	smat.color = Color(0.14, 0.14, 0.16, 0.72)
	_smoke_particles.process_material = smat
	var squ := QuadMesh.new()
	squ.size = Vector2(0.75, 0.75)
	var sqm := StandardMaterial3D.new()
	sqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sqm.albedo_color = Color(0.18, 0.18, 0.20, 0.65)
	sqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	squ.material = sqm
	_smoke_particles.draw_pass_1 = squ
	_smoke_particles.position = _hood_local_pos
	_chassis_pivot.add_child(_smoke_particles)

	_fire_particles = GPUParticles3D.new()
	_fire_particles.name = "EngineFireParticles"
	_fire_particles.amount = 24 if CombatJuice.is_high_quality() else 12
	_fire_particles.lifetime = 0.55
	_fire_particles.emitting = false
	var fmat := ParticleProcessMaterial.new()
	fmat.direction = Vector3(0.0, 1.0, 0.0)
	fmat.spread = 42.0
	fmat.initial_velocity_min = 2.6
	fmat.initial_velocity_max = 6.2
	fmat.gravity = Vector3(0.0, 3.2, 0.0)
	fmat.scale_min = 0.35
	fmat.scale_max = 1.05
	fmat.color = Color(1.0, 0.45, 0.08, 0.95)
	_fire_particles.process_material = fmat
	var fqu := QuadMesh.new()
	fqu.size = Vector2(0.58, 0.58)
	var fqm := StandardMaterial3D.new()
	fqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fqm.albedo_color = Color(1.0, 0.58, 0.12, 0.92)
	fqm.emission_enabled = true
	fqm.emission = Color(1.0, 0.42, 0.06)
	fqm.emission_energy_multiplier = 4.0
	fqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fqu.material = fqm
	_fire_particles.draw_pass_1 = fqu
	_fire_particles.position = _hood_local_pos + Vector3(0.0, 0.15, 0.0)
	_chassis_pivot.add_child(_fire_particles)


func _set_handbrake_smoke(active: bool) -> void:
	_handbrake_drift = active
	for ps in _tire_smoke_particles:
		if ps != null and is_instance_valid(ps):
			ps.emitting = active


func _build_tire_smoke_particles() -> void:
	_tire_smoke_particles.clear()
	var smoke_col := Color(0.62, 0.62, 0.66, 0.55)
	var track_width := _collider_size.x * 0.44
	for sx in [-1.0, 1.0]:
		var ps := GPUParticles3D.new()
		ps.name = "TireSmokeParticles"
		ps.amount = 20 if CombatJuice.is_high_quality() else 10
		ps.lifetime = 0.45
		ps.emitting = false
		ps.draw_pass_1 = QuadMesh.new()
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(sx * 0.35, 0.85, 0.35)
		pm.spread = 32.0
		pm.initial_velocity_min = 1.2
		pm.initial_velocity_max = 2.6
		pm.gravity = Vector3(0.0, 0.9, 0.0)
		pm.scale_min = 0.22
		pm.scale_max = 0.6
		pm.color = smoke_col
		ps.process_material = pm
		var qm := ps.draw_pass_1 as QuadMesh
		qm.size = Vector2(0.5, 0.5)
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.albedo_color = smoke_col
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qmat.billboard_keep_scale = true
		qm.material = qmat
		ps.position = Vector3(sx * track_width, 0.28, _collider_size.z * 0.3)
		_chassis_pivot.add_child(ps)
		_tire_smoke_particles.append(ps)


func has_mounted_weapon() -> bool:
	if archetype == Archetype.PATROL or is_swat_apc or archetype == Archetype.HAULER:
		return true
	var fname := _loaded_glb_path.get_file().to_lower()
	if fname.is_empty():
		return false
	for kw in ["apc", "cruiser", "technical", "armored", "patrol", "hauler", "turret", "gun", "vtol"]:
		if kw in fname:
			return true
	return false


func _is_heavy_armed_vehicle() -> bool:
	if is_swat_apc or archetype == Archetype.HAULER:
		return true
	var fname := _loaded_glb_path.get_file().to_lower()
	return "apc" in fname or "hauler" in fname or "armored" in fname


func _get_mounted_weapon_stats() -> Dictionary:
	if _is_heavy_armed_vehicle():
		return {"damage": HEAVY_WEAPON_DAMAGE, "cooldown": HEAVY_WEAPON_COOLDOWN}
	return {"damage": LIGHT_WEAPON_DAMAGE, "cooldown": LIGHT_WEAPON_COOLDOWN}


func _build_mounted_weapon_if_armed() -> void:
	if not has_mounted_weapon() or _chassis_pivot == null:
		return
	var is_heavy := _is_heavy_armed_vehicle()
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "MountedWeaponPivot"
	var mount_y := _collider_size.y + (0.06 if is_heavy else 0.02)
	var mount_z := -_collider_size.z * (0.08 if is_heavy else 0.14)
	_weapon_pivot.position = Vector3(0.0, mount_y, mount_z)
	_chassis_pivot.add_child(_weapon_pivot)

	var gun_mat := _make_ink_mat(Color(0.12, 0.14, 0.18), 0.82, 0.30)
	var trim_mat := _make_ink_mat(_accent_color, 0.45, 0.35)

	var base := MeshInstance3D.new()
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 0.24 if is_heavy else 0.16
	bmesh.bottom_radius = 0.30 if is_heavy else 0.20
	bmesh.height = 0.16
	bmesh.radial_segments = 10
	bmesh.material = gun_mat
	base.mesh = bmesh
	_weapon_pivot.add_child(base)

	_weapon_barrel = Node3D.new()
	_weapon_barrel.name = "WeaponBarrelAssembly"
	_weapon_barrel.position = Vector3(0.0, 0.12, -0.25)
	_weapon_pivot.add_child(_weapon_barrel)

	var housing := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(0.28, 0.20, 0.62) if is_heavy else Vector3(0.20, 0.15, 0.48)
	hmesh.material = gun_mat
	housing.mesh = hmesh
	_weapon_barrel.add_child(housing)

	var barrel_len := 1.42 if is_heavy else 1.08
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.065 if is_heavy else 0.045
	cyl.bottom_radius = 0.08 if is_heavy else 0.055
	cyl.height = barrel_len
	cyl.radial_segments = 10
	cyl.material = trim_mat
	barrel.mesh = cyl
	barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	barrel.position = Vector3(0.0, 0.0, -barrel_len * 0.55)
	_weapon_barrel.add_child(barrel)

	_weapon_muzzle = Node3D.new()
	_weapon_muzzle.name = "WeaponMuzzle"
	_weapon_muzzle.position = Vector3(0.0, 0.0, -barrel_len - 0.12)
	_weapon_barrel.add_child(_weapon_muzzle)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "WeaponMuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.72, 0.22) if is_heavy else _accent_color
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 8.0
	_weapon_muzzle.add_child(_muzzle_light)


func _get_cockpit_cam_offset() -> Vector3:
	if _using_glb:
		return Vector3(0.0, _collider_size.y * 0.86, -_collider_size.z * 0.38)
	return Vector3(0.0, _collider_size.y * 0.72, -_collider_size.z * 0.18)


func _apply_camera_mode() -> void:
	if _camera_pivot == null or _camera == null:
		return
	if _cockpit_view:
		_camera_pivot.position = _get_cockpit_cam_offset()
		_camera.position = Vector3.ZERO
		_camera.rotation = Vector3.ZERO
		_camera.near = 0.08
	else:
		_camera_pivot.position = Vector3.ZERO
		_camera.position = _base_cam_offset
		_camera.look_at_from_position(_base_cam_offset, Vector3(0.0, 1.35, -3.0), Vector3.UP)
		_camera.near = 0.1
	_camera_pivot.rotation = Vector3(_look_pitch, _look_yaw, 0.0)


func is_hijacked() -> bool:
	return _hijacked


func is_mounted() -> bool:
	return _rider != null


func is_dead() -> bool:
	return _dead


func get_interaction_prompt() -> String:
	if _dead or _detonating:
		return ""
	if _rider != null:
		if _critical_active:
			return "[E] BAIL OUT!"
		if has_mounted_weapon():
			return "[E] Exit %s  |  [LMB] Fire Weapon  |  [F4] View" % vehicle_display_name
		return "[E] Exit %s  |  [F4] View" % vehicle_display_name
	return "[E] Hijack %s" % vehicle_display_name


func get_interact_prompt() -> String:
	return get_interaction_prompt()


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	if _dead or _detonating:
		return ""
	if _rider == null and actor is CharacterBody3D:
		_hijack_and_mount(actor as CharacterBody3D)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		if has_mounted_weapon():
			return "[OVERRIDE] Hijacked %s! [LMB] Fire Weapon  [F4] View  [SHIFT] Boost  [SPACE] Drift  [E] Exit." % vehicle_display_name
		return "[OVERRIDE] Hijacked %s! [F4] View  [SHIFT] Boost  [SPACE] Drift  [E] Exit." % vehicle_display_name
	elif _rider != null and _mount_cooldown <= 0.0:
		_dismount(false)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return "[OVERRIDE] Exited %s." % vehicle_display_name
	return ""


func _hijack_and_mount(actor: CharacterBody3D) -> void:
	if not is_inside_tree() or not actor.is_inside_tree():
		return
	var first_hijack := not _hijacked
	_hijacked = true
	ai_enabled = false
	_panicked = false
	_mount_cooldown = 0.35

	if first_hijack and not _driver_ejected and not _stalled:
		_eject_driver(actor)

	if first_hijack and archetype != Archetype.CIVILIAN:
		_report_corporate_heat(24.0 if archetype == Archetype.HAULER else 18.0)
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("add_vehicle_voucher"):
			sm.call("add_vehicle_voucher", 1)
		if get_tree() != null:
			var hud := get_tree().get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", "+1 VEHICLE VOUCHER — Salvage at Scrapyard Chop-Shop!", 3.8)

	if first_hijack:
		hijacked.emit(self, actor)
		var sb := get_node_or_null("/root/SignalBus")
		if sb != null and sb.has_signal("objective_event"):
			var arch_tag := "patrol" if archetype == Archetype.PATROL else ("hauler" if archetype == Archetype.HAULER else "civilian")
			sb.objective_event.emit("vehicle_hijacked", vehicle_display_name, PackedStringArray([arch_tag, megacorp_name]), actor)

	_rider = actor
	_rider_collision_layer = _rider.collision_layer
	_rider_collision_mask = _rider.collision_mask
	_rider.collision_layer = 0
	_rider.collision_mask = 0
	add_collision_exception_with(_rider)
	if _collision_shape != null:
		_collision_shape.position.y = _collider_size.y * 0.5 + 0.18
	if _ground_ray != null:
		_ground_ray.enabled = true
		_ground_ray.add_exception(_rider)
	if _obstacle_ray != null:
		_obstacle_ray.add_exception(_rider)

	_rider.velocity = Vector3.ZERO
	_rider.set_physics_process(false)
	_rider.set_process_unhandled_input(false)
	_rider.visible = false
	_rider_camera = _rider.get_node_or_null("Head/Camera3D") as Camera3D
	if _rider_camera != null:
		_rider_camera.current = false

	_rider.global_position = global_position
	_rider.global_rotation.y = global_rotation.y
	_cockpit_view = true
	_look_yaw = 0.0
	_look_pitch = 0.0
	_mouse_look_idle_timer = 0.0
	_apply_camera_mode()
	if _camera != null:
		_camera.fov = CHASE_CAM_FOV
		_camera.current = true
	_push_hud(true)
	if has_mounted_weapon():
		_set_hud_prompt("[LMB] Fire Weapon  |  [F4] View  |  [E] Exit %s" % vehicle_display_name)
	else:
		_set_hud_prompt("[F4] View  |  [E] Exit %s" % vehicle_display_name)


func _eject_driver(actor: Node3D) -> void:
	_driver_ejected = true
	var parent_node := get_parent()
	if parent_node == null and get_tree() != null:
		parent_node = get_tree().current_scene
	if parent_node == null or not is_inside_tree():
		return

	var side := -transform.basis.x.normalized()
	if side.length_squared() < 0.01:
		side = Vector3.LEFT
	var eject_pos := global_position + side * (_collider_size.x * 0.5 + 1.8) + Vector3(0.0, 0.35, 0.0)
	if not hub_id.is_empty():
		eject_pos.y = maxf(eject_pos.y, StateMapBuilderScript.sample_terrain_height(eject_pos.x, eject_pos.z, hub_id) + 0.1)

	if archetype == Archetype.CIVILIAN:
		var civ := _spawn_fleeing_civilian(parent_node, eject_pos, actor.global_position)
		driver_ejected.emit(self, civ)
		_show_hud_toast("Driver bailed out — watch the curb!", 2.4)
	else:
		var enforcer := EnemyBaseScript.new()
		enforcer.name = "EjectedCorpEnforcer"
		enforcer.enemy_id = "corp_enforcer"
		enforcer.faction = "HOSTILE"
		var pal := get_megacorp_palette(megacorp_name)
		enforcer.body_color = pal["accent"] as Color
		enforcer.max_bio = 125.0
		enforcer.max_shield = 45.0
		enforcer.max_armor = 30.0
		enforcer.body_height = 1.88
		enforcer.body_radius = 0.5
		enforcer.set("_aggro_forced", true)
		enforcer.set("_spawn_aggro_delay", 0.0)
		parent_node.add_child(enforcer)
		enforcer.global_position = eject_pos + Vector3(0.0, 0.9, 0.0)
		driver_ejected.emit(self, enforcer)
		_show_hud_toast("HOSTILE DRIVER EJECTED — %s HEAT UP!" % str(pal["short"]).to_upper(), 2.8)


func _spawn_fleeing_civilian(parent_node: Node, spawn_pos: Vector3, threat_pos: Vector3) -> Node3D:
	var civ := Node3D.new()
	civ.name = "FleeingCivilian"
	parent_node.add_child(civ)
	civ.global_position = spawn_pos

	var shirt_mat := _make_ink_mat(CIVILIAN_PAINTS[randi() % CIVILIAN_PAINTS.size()], 0.1, 0.8)
	var skin_mat := _make_ink_mat(Color(0.84, 0.68, 0.56), 0.05, 0.72)

	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.24
	tm.height = 1.15
	tm.material = shirt_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 0.78, 0.0)
	civ.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.20
	hm.height = 0.40
	hm.material = skin_mat
	head.mesh = hm
	head.position = Vector3(0.0, 1.56, 0.0)
	civ.add_child(head)

	var flee_dir := spawn_pos - threat_pos
	flee_dir.y = 0.0
	if flee_dir.length_squared() < 0.01:
		flee_dir = -transform.basis.x
	flee_dir = flee_dir.normalized()
	civ.set_meta("flee_dir", flee_dir)
	civ.set_meta("flee_life", 10.0)
	civ.set_meta("bob_phase", randf() * TAU)
	_fleeing_civilians.append(civ)
	return civ


func _report_corporate_heat(amount: float) -> void:
	if get_tree() == null:
		return
	var hm := get_tree().get_first_node_in_group("corporate_heat_manager")
	if hm != null and hm.has_method("add_heat"):
		hm.call("add_heat", amount, hub_id)


func _find_safe_dismount_position() -> Vector3:
	var half_w := _collider_size.x * 0.5
	var half_h := _collider_size.y * 0.5
	var half_l := _collider_size.z * 0.5
	var side_dist := half_w + 1.95
	var back_dist := half_l + 2.15
	var fallback := global_position + transform.basis.x * side_dist + Vector3(0.0, 1.05, 0.0)
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return fallback
	var space := get_world_3d().direct_space_state
	var ray_exclude: Array[RID] = [get_rid()]
	var shape_exclude: Array[RID] = []
	if _rider != null and is_instance_valid(_rider):
		ray_exclude.append(_rider.get_rid())
		shape_exclude.append(_rider.get_rid())
	var diag_z := half_l * 0.55
	var candidates: Array[Vector3] = [
		-transform.basis.x * side_dist,
		transform.basis.x * side_dist,
		-transform.basis.x * side_dist + transform.basis.z * diag_z,
		transform.basis.x * side_dist + transform.basis.z * diag_z,
		-transform.basis.x * side_dist - transform.basis.z * diag_z,
		transform.basis.x * side_dist - transform.basis.z * diag_z,
		transform.basis.z * back_dist,
		-transform.basis.z * back_dist,
		-transform.basis.x * (side_dist + 2.0),
		transform.basis.x * (side_dist + 2.0),
	]
	var origin := global_position + Vector3(0.0, maxf(1.15, half_h), 0.0)
	var rider_cap := CapsuleShape3D.new()
	rider_cap.radius = 0.45
	rider_cap.height = 1.8
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = rider_cap
	shape_q.collision_mask = 1
	shape_q.exclude = shape_exclude
	for off in candidates:
		var cand := origin + off
		var sq := PhysicsRayQueryParameters3D.create(origin, cand, 1)
		sq.exclude = ray_exclude
		if not space.intersect_ray(sq).is_empty():
			continue
		var gq := PhysicsRayQueryParameters3D.create(
			cand + Vector3(0.0, maxf(3.0, half_h + 1.5), 0.0),
			cand + Vector3(0.0, -10.0, 0.0),
			1
		)
		gq.exclude = ray_exclude
		var ghit := space.intersect_ray(gq)
		var ey := float((ghit.get("position") as Vector3).y) + 1.05 if not ghit.is_empty() else (
			StateMapBuilderScript.sample_terrain_height(cand.x, cand.z, hub_id) + 1.05 if not hub_id.is_empty() else maxf(global_position.y + 0.8, 1.05)
		)
		var exit_pos := Vector3(cand.x, ey, cand.z)
		shape_q.transform = Transform3D(Basis.IDENTITY, exit_pos)
		if not space.intersect_shape(shape_q, 1).is_empty():
			continue
		return exit_pos
	# Last-resort roof exit strictly above the raised mounted collider height + rider clearance.
	return global_position + Vector3(0.0, _collider_size.y + 1.5, 0.0)


func _dismount(is_bailout: bool) -> void:
	if _rider == null:
		return
	var exit_pos := _find_safe_dismount_position()
	var rider_ref := _rider
	if is_inside_tree() and rider_ref.is_inside_tree():
		rider_ref.global_position = exit_pos
		if is_bailout:
			var out_dir := exit_pos - global_position
			out_dir.y = 0.0
			if out_dir.length_squared() < 0.01:
				out_dir = -transform.basis.x
			rider_ref.velocity = out_dir.normalized() * 11.5 + Vector3(0.0, 6.2, 0.0)
		else:
			rider_ref.velocity = Vector3.ZERO
	rider_ref.collision_layer = _rider_collision_layer
	rider_ref.collision_mask = _rider_collision_mask
	remove_collision_exception_with(rider_ref)
	if _collision_shape != null:
		_collision_shape.position.y = _collider_size.y * 0.5
	if _ground_ray != null:
		_ground_ray.remove_exception(rider_ref)
		_ground_ray.enabled = false
	if _obstacle_ray != null:
		_obstacle_ray.remove_exception(rider_ref)
	rider_ref.visible = true
	rider_ref.set_physics_process(true)
	rider_ref.set_process_unhandled_input(true)
	if _camera != null:
		_camera.current = false
	if _rider_camera != null:
		_rider_camera.current = true
	_rider = null
	_rider_camera = null
	_steer_smoothed = 0.0
	_set_handbrake_smoke(false)
	_visual_pitch = 0.0
	_visual_roll = 0.0
	_push_hud(false)
	_set_hud_prompt("")


func force_dismount() -> void:
	_mount_cooldown = 0.0
	_dismount(false)


func receive_hit(amount: float, element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> bool:
	if _dead or _detonating:
		return false
	receive_damage(amount, element)
	return true


func receive_damage(amount: float, _element: int = 0, _source_pos: Variant = null) -> void:
	if _dead or _detonating or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)

	# Civilian AI panics and accelerates away when shot.
	if ai_enabled and not _hijacked:
		if archetype == Archetype.CIVILIAN:
			if not _panicked:
				_play_horn()
			_panicked = true
			_panic_timer = 7.5
		elif archetype == Archetype.PATROL and _heat_hit_cooldown <= 0.0:
			_heat_hit_cooldown = 3.0
			_report_corporate_heat(5.0)

	_evaluate_damage_stages()


func _evaluate_damage_stages() -> void:
	var ratio := health / maxf(max_health, 1.0)
	if ratio < SMOKE_THRESHOLD and not _smoke_active:
		_smoke_active = true
		if _smoke_particles != null:
			_smoke_particles.emitting = true

	if ratio < CRITICAL_THRESHOLD and not _critical_active:
		_critical_active = true
		_critical_timer = CRITICAL_COUNTDOWN_SEC
		if _fire_particles != null:
			_fire_particles.emitting = true
		if _rider != null and not _critical_warned:
			_critical_warned = true
			_show_hud_toast("ENGINE CRITICAL — [E] BAIL OUT!", 2.5)
			_set_hud_prompt("ENGINE CRITICAL — [E] BAIL OUT! (%.1fs)" % _critical_timer)

	if health <= 0.0 and not _detonating:
		_detonate()


func _detonate() -> void:
	if _detonating or _dead:
		return
	_detonating = true
	_dead = true
	ai_enabled = false
	remove_from_group("interactables")
	remove_from_group("traffic_vehicles")
	remove_from_group("convoy_haulers")

	var blast_pos := global_position

	# Safely eject mounted player with brief knockback impulse instead of instant death.
	if _rider != null:
		var rider_ref := _rider
		_dismount(true)
		if rider_ref.has_method("receive_damage"):
			rider_ref.call("receive_damage", 12.0, 0)
		_show_hud_toast("VEHICLE DESTROYED — EMERGENCY EJECT!", 2.8)

	# Stylized explosion VFX & SFX
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_explosion"):
		am.call("play_explosion")

	if is_inside_tree() and get_tree().current_scene != null:
		var host := get_tree().current_scene
		CombatJuice.spawn_destruction_debris(host, blast_pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.48, 0.12))
		_spawn_explosion_flash_and_ring(host, blast_pos)

	# Damage nearby hostile enemies
	if get_tree() != null:
		for n in get_tree().get_nodes_in_group("enemies"):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			var enemy := n as Node3D
			var dist := blast_pos.distance_to(enemy.global_position)
			if dist <= EXPLOSION_RADIUS and enemy.has_method("receive_hit"):
				var falloff := clampf(1.0 - (dist / EXPLOSION_RADIUS) * 0.55, 0.35, 1.0)
				enemy.call("receive_hit", EXPLOSION_ENEMY_DAMAGE * falloff, DamageTypes.Element.INCENDIARY, false, enemy.global_position + Vector3(0.0, 1.0, 0.0))

	if is_cargo_hauler and not cargo_dropped:
		drop_cargo_loot(blast_pos)

	if _chassis_pivot != null:
		_chassis_pivot.visible = false
	if _smoke_particles != null:
		_smoke_particles.emitting = false
	if _fire_particles != null:
		_fire_particles.emitting = false
	_set_handbrake_smoke(false)

	destroyed.emit(self, blast_pos)
	_despawn_timer = 0.75


func drop_cargo_loot(at_pos: Vector3) -> void:
	if cargo_dropped:
		return
	cargo_dropped = true
	var parent_node := get_parent()
	if parent_node == null and get_tree() != null:
		parent_node = get_tree().current_scene
	if parent_node == null:
		return

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("add_credits"):
		sm.call("add_credits", 120)
	if sm != null and sm.has_method("add_xp"):
		sm.call("add_xp", 110)

	if LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as Node3D
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			if w != null:
				w.rarity = ProceduralWeaponData.Rarity.EPIC if randf() < 0.72 else ProceduralWeaponData.Rarity.LEGENDARY
				pickup.set("weapon", w)
			parent_node.add_child(pickup)
			pickup.global_position = at_pos + Vector3(0.0, 0.35, 0.0)
	_show_hud_toast("CONVOY CARGO RECOVERED: +120 CR & High-Tier Weapon!", 3.2)


func _spawn_explosion_flash_and_ring(host: Node, blast_pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.8
	torus.outer_radius = 1.25
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.56, 0.16, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.44, 0.10)
	mat.emission_energy_multiplier = 4.6
	torus.material = mat
	ring.mesh = torus
	host.add_child(ring)
	ring.global_position = blast_pos + Vector3(0.0, 0.35, 0.0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(8.5, 1.4, 8.5), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(ring.queue_free)

	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.62, 0.20)
	flash.light_energy = 12.0
	flash.omni_range = 18.0
	host.add_child(flash)
	flash.global_position = blast_pos + Vector3(0.0, 1.8, 0.0)
	var ltw := flash.create_tween()
	ltw.tween_property(flash, "light_energy", 0.0, 0.5)
	ltw.tween_callback(flash.queue_free)


func _play_horn() -> void:
	if _honk_cooldown > 0.0:
		return
	_honk_cooldown = 3.2
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("_play_tone"):
		am.call("_play_tone", 320.0 if archetype != Archetype.HAULER else 145.0, 290.0 if archetype != Archetype.HAULER else 135.0, 0.22, 0.18, 0.02)


func _show_hud_toast(msg: String, dur: float = 2.8) -> void:
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", msg, dur)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit(msg)


func _set_hud_prompt(prompt: String) -> void:
	if get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("set_prompt"):
		hud.call("set_prompt", prompt)


func _push_hud(mounted: bool) -> void:
	if get_tree() == null:
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_vehicle_hud"):
		var hp_pct := (health / maxf(max_health, 1.0)) * 100.0
		hud.call("update_vehicle_hud", mounted, _boost_energy, 100.0, hp_pct)


func _unhandled_input(event: InputEvent) -> void:
	if _rider == null:
		return
	var is_key_e := false
	if event is InputEventKey:
		var ke := event as InputEventKey
		is_key_e = ke.pressed and not ke.echo and (ke.keycode == KEY_E or ke.physical_keycode == KEY_E)
	if event.is_action_pressed("interact") or event.is_action_pressed("gamepad_holo_cancel") or is_key_e:
		if _mount_cooldown <= 0.0:
			_dismount(_critical_active)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_camera_view") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_F4):
		_cockpit_view = not _cockpit_view
		_look_yaw = 0.0
		_look_pitch = 0.0
		_mouse_look_idle_timer = 0.0
		_apply_camera_mode()
		_show_hud_toast("CAMERA: %s" % ("INSIDE COCKPIT" if _cockpit_view else "3RD-PERSON CHASE"), 1.6)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_look_yaw = clampf(_look_yaw - motion.relative.x * FREELOOK_SENS, deg_to_rad(-55.0), deg_to_rad(55.0))
		_look_pitch = clampf(_look_pitch - motion.relative.y * FREELOOK_SENS, deg_to_rad(-16.0), deg_to_rad(18.0))
		_mouse_look_idle_timer = 0.0


func _process(delta: float) -> void:
	_update_fleeing_civilians(delta)
	if _detonating:
		_despawn_timer -= delta
		if _despawn_timer <= 0.0:
			queue_free()
		return

	# Flashing lightbar beacons for Megacorp patrol cruisers.
	if archetype == Archetype.PATROL and _lightbar_left != null and _lightbar_right != null:
		var speed_mul := 11.0 if (_panicked or _hijacked or _stalled) else 4.2
		_siren_time += delta * speed_mul
		var pulse_a := 0.5 + 0.5 * sin(_siren_time)
		var pulse_b := 0.5 + 0.5 * sin(_siren_time + PI)
		var ml := _lightbar_left.get_active_material(0)
		var mr := _lightbar_right.get_active_material(0)
		if ml is StandardMaterial3D:
			(ml as StandardMaterial3D).emission_energy_multiplier = 0.6 + pulse_a * 4.4
		if mr is StandardMaterial3D:
			(mr as StandardMaterial3D).emission_energy_multiplier = 0.6 + pulse_b * 4.4

	if _critical_active and _rider != null:
		_set_hud_prompt("ENGINE CRITICAL — [E] BAIL OUT! (%.1fs)" % maxf(_critical_timer, 0.0))


func _update_fleeing_civilians(delta: float) -> void:
	var i := _fleeing_civilians.size() - 1
	while i >= 0:
		var civ := _fleeing_civilians[i]
		if civ == null or not is_instance_valid(civ):
			_fleeing_civilians.remove_at(i)
			i -= 1
			continue
		var life := float(civ.get_meta("flee_life", 0.0)) - delta
		civ.set_meta("flee_life", life)
		if life <= 0.0:
			civ.queue_free()
			_fleeing_civilians.remove_at(i)
			i -= 1
			continue
		var dir: Vector3 = civ.get_meta("flee_dir", Vector3.RIGHT)
		var phase := float(civ.get_meta("bob_phase", 0.0)) + delta * 14.0
		civ.set_meta("bob_phase", phase)
		civ.global_position += dir * 6.8 * delta
		if not hub_id.is_empty():
			var gy := StateMapBuilderScript.sample_terrain_height(civ.global_position.x, civ.global_position.z, hub_id)
			civ.global_position.y = gy + absf(sin(phase)) * 0.18
		civ.look_at(civ.global_position + dir, Vector3.UP)
		i -= 1


## Soft world/state boundary: gently clamps the vehicle back inside the active
## state's state_outline footprint. The player script owns the toast warning.
func _apply_soft_state_boundary(delta: float) -> void:
	var hub_id := USWorldMap.resolve_active_hub_id()
	if hub_id.is_empty() or not USWorldMap.state_has_footprint(hub_id):
		return
	var result := USWorldMap.evaluate_state_boundary(
		hub_id, Vector2(global_position.x, global_position.z), delta)
	if not bool(result.get("active", false)):
		return
	var correction: Vector2 = result.get("correction_xz", Vector2.ZERO)
	if correction == Vector2.ZERO:
		return
	global_position += Vector3(correction.x, 0.0, correction.y)
	var outward: Vector2 = result.get("outward_xz", Vector2.ZERO)
	var o := Vector3(outward.x, 0.0, outward.y)
	var outward_speed := velocity.dot(o)
	if outward_speed > 0.0:
		velocity -= o * outward_speed


func _physics_process(delta: float) -> void:
	_apply_soft_state_boundary(delta)
	if _dead or _detonating or not is_inside_tree():
		return

	_mount_cooldown = maxf(0.0, _mount_cooldown - delta)
	_honk_cooldown = maxf(0.0, _honk_cooldown - delta)
	_heat_hit_cooldown = maxf(0.0, _heat_hit_cooldown - delta)
	_ram_cooldown = maxf(0.0, _ram_cooldown - delta)
	_weapon_cooldown = maxf(0.0, _weapon_cooldown - delta)
	_turret_recoil = move_toward(_turret_recoil, 0.0, delta * 1.9)
	if _weapon_barrel != null:
		_weapon_barrel.position.z = -0.25 + _turret_recoil
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		if _muzzle_light != null:
			_muzzle_light.light_energy = 5.6 * (_muzzle_timer / 0.07)
	elif _muzzle_light != null:
		_muzzle_light.light_energy = 0.0

	if _critical_active:
		_critical_timer -= delta
		if _critical_timer <= 0.0:
			_detonate()
			return

	rotation.x = 0.0
	rotation.z = 0.0

	if _rider != null:
		if _ground_ray != null and not _ground_ray.enabled:
			_ground_ray.enabled = true
		# Ground alignment / gravity for player-driven vehicle
		if _ground_ray != null and _ground_ray.is_colliding():
			var gy := _ground_ray.get_collision_point().y
			var err := (gy + ride_height) - global_position.y
			velocity.y = clampf(err * 18.0, -14.0, 14.0)
		elif not hub_id.is_empty():
			var ty := StateMapBuilderScript.sample_terrain_height(global_position.x, global_position.z, hub_id) + ride_height
			var err := ty - global_position.y
			velocity.y = clampf(err * 14.0, -18.0, 14.0)
		else:
			velocity.y -= 24.0 * delta

		_step_player_driving(delta)
		move_and_slide()
		global_position.x = clampf(global_position.x, -MAP_BOUND, MAP_BOUND)
		global_position.z = clampf(global_position.z, -MAP_BOUND, MAP_BOUND)
		if _rider != null and is_instance_valid(_rider) and _rider.is_inside_tree():
			_rider.global_position = global_position
			_rider.global_rotation.y = global_rotation.y
	else:
		if _ground_ray != null and _ground_ray.enabled:
			_ground_ray.enabled = false
		_update_obstacle_ray_throttle(delta)
		if ai_enabled and not loop_waypoints.is_empty():
			_step_ai_traffic(delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			_align_chassis_to_road(delta, 0.0, 0.0)

		global_position.x = clampf(global_position.x + velocity.x * delta, -MAP_BOUND, MAP_BOUND)
		global_position.z = clampf(global_position.z + velocity.z * delta, -MAP_BOUND, MAP_BOUND)
		if not hub_id.is_empty():
			var target_y := StateMapBuilderScript.sample_terrain_height(global_position.x, global_position.z, hub_id) + ride_height
			global_position.y = lerpf(global_position.y, target_y, clampf(delta * 20.0, 0.0, 1.0))
		else:
			global_position.y = lerpf(global_position.y, ride_height, clampf(delta * 20.0, 0.0, 1.0))
		velocity.y = 0.0

	# Spin wheels with forward speed
	var fwd_spd := velocity.dot(-transform.basis.z)
	_wheel_spin += fwd_spd * delta * 2.1
	for w in _wheels:
		w.rotation.x = _wheel_spin

	if _rider != null and absf(fwd_spd) > 9.5 and _ram_cooldown <= 0.0:
		_check_ram_hit(absf(fwd_spd))


func _step_player_driving(delta: float) -> void:
	var throttle := GamepadInputManagerScript.get_vehicle_throttle()
	var steer_in := GamepadInputManagerScript.get_vehicle_steer()
	var rstick := GamepadInputManagerScript.get_right_stick_vector()
	if rstick.length_squared() > 0.0:
		var y_sign := -1.0 if GamepadInputManagerScript.invert_y else 1.0
		_look_yaw = clampf(_look_yaw - rstick.x * GamepadInputManagerScript.gamepad_sensitivity * 0.7 * delta, deg_to_rad(-55.0), deg_to_rad(55.0))
		_look_pitch = clampf(_look_pitch - rstick.y * y_sign * GamepadInputManagerScript.gamepad_sensitivity * 0.55 * delta, deg_to_rad(-16.0), deg_to_rad(18.0))
		_mouse_look_idle_timer = 0.0
	else:
		_mouse_look_idle_timer += delta
	_steer_smoothed = lerpf(_steer_smoothed, steer_in, 1.0 - exp(-STEER_SMOOTH_RATE * delta))

	var fwd_spd_pre := velocity.dot(-transform.basis.z)
	var pre_rot_fwd := -transform.basis.z
	var steer_dir := -1.0 if fwd_spd_pre < -0.5 else 1.0
	var steer_scale := 0.45 if absf(throttle) < 0.05 else 1.0
	var handbrake_held := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_select")
	_handbrake_drift = handbrake_held and absf(fwd_spd_pre) >= HANDBRAKE_MIN_SPEED
	var yaw_rate := turn_speed
	if _handbrake_drift:
		yaw_rate *= HANDBRAKE_YAW_MULT
	rotate_y(_steer_smoothed * steer_dir * yaw_rate * delta * steer_scale)
	for ps in _tire_smoke_particles:
		if ps != null and is_instance_valid(ps):
			ps.emitting = _handbrake_drift

	for p in _front_wheel_pivots:
		p.rotation.y = lerpf(p.rotation.y, _steer_smoothed * deg_to_rad(25.0), 1.0 - exp(-12.0 * delta))

	var wants_boost := Input.is_action_pressed("sprint") and _boost_energy > 4.0 and throttle > 0.05
	var max_spd := drive_boost_speed if wants_boost else drive_max_speed
	if wants_boost:
		_boost_energy = maxf(0.0, _boost_energy - 28.0 * delta)
	else:
		_boost_energy = minf(100.0, _boost_energy + 18.0 * delta)

	var vel_dir := -transform.basis.z
	if _handbrake_drift:
		vel_dir = pre_rot_fwd.normalized().lerp(vel_dir.normalized(), 1.0 - HANDBRAKE_SLIDE_RETAIN).normalized()
	var desired_vel := vel_dir * (throttle * max_spd)
	var accel_rate := 32.0 if absf(throttle) > 0.05 else 16.0
	velocity.x = move_toward(velocity.x, desired_vel.x, accel_rate * delta)
	velocity.z = move_toward(velocity.z, desired_vel.z, accel_rate * delta)

	var fwd_spd := velocity.dot(-transform.basis.z)
	var accel := (fwd_spd - _prev_forward_speed) / maxf(delta, 0.001)
	_prev_forward_speed = fwd_spd

	if throttle > 0.05 and _mouse_look_idle_timer > 0.35:
		var recenter_w := minf(delta * 2.8 * throttle, 1.0)
		_look_yaw = lerpf(_look_yaw, 0.0, recenter_w)
		_look_pitch = lerpf(_look_pitch, 0.0, recenter_w)

	var turn_factor := clampf(absf(fwd_spd) / maxf(drive_max_speed, 1.0), 0.25, 1.25)
	var extra_roll := _steer_smoothed * deg_to_rad(MAX_CHASSIS_ROLL_DEG) * turn_factor
	var extra_pitch := clampf(-accel / 36.0, -1.0, 1.0) * deg_to_rad(MAX_CHASSIS_PITCH_DEG)
	_align_chassis_to_road(delta, extra_pitch, extra_roll)

	if _camera_pivot != null:
		_camera_pivot.rotation.y = lerpf(_camera_pivot.rotation.y, _look_yaw, 1.0 - exp(-10.0 * delta))
		_camera_pivot.rotation.x = lerpf(_camera_pivot.rotation.x, _look_pitch, 1.0 - exp(-10.0 * delta))
	if _weapon_pivot != null:
		_weapon_pivot.rotation.y = _look_yaw
	if _camera != null:
		var target_fov := CHASE_CAM_FOV + (8.0 if wants_boost else 0.0)
		_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-7.5 * delta))

	if has_mounted_weapon() and (Input.is_action_pressed("fire") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("gamepad_throw_gadget")):
		_fire_mounted_weapon()

	if _rider != null and is_instance_valid(_rider) and _rider.is_inside_tree():
		_rider.global_position = global_position
		_rider.global_rotation.y = global_rotation.y

	_push_hud(true)


func _fire_mounted_weapon() -> void:
	if _weapon_cooldown > 0.0 or not is_inside_tree():
		return
	var stats := _get_mounted_weapon_stats()
	var dmg := float(stats["damage"])
	_weapon_cooldown = float(stats["cooldown"])
	_muzzle_timer = 0.07
	_turret_recoil = 0.20 if _is_heavy_armed_vehicle() else 0.14
	if _muzzle_light != null:
		_muzzle_light.light_energy = 5.6

	var origin: Vector3 = _camera.global_position if (_camera != null and _camera.is_inside_tree()) else (global_position + Vector3(0.0, _collider_size.y + 0.2, 0.0))
	var forward: Vector3 = -_camera.global_transform.basis.z if (_camera != null and _camera.is_inside_tree()) else -global_transform.basis.z
	var target_pos: Vector3 = origin + forward * WEAPON_RANGE
	var did_hit := false

	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(origin, target_pos)
		var exclude_rids: Array[RID] = [get_rid()]
		if _rider != null and is_instance_valid(_rider):
			exclude_rids.append(_rider.get_rid())
		query.exclude = exclude_rids
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			did_hit = true
			target_pos = hit.get("position") as Vector3
			var col := hit.get("collider") as Node
			_apply_weapon_hit(col, dmg, target_pos)

	var muzzle_pos := _weapon_muzzle.global_position if (_weapon_muzzle != null and _weapon_muzzle.is_inside_tree()) else (origin + forward * 1.1)
	_spawn_weapon_tracer(muzzle_pos, target_pos)
	if did_hit:
		_spawn_impact_sparks(target_pos)


func _apply_weapon_hit(target: Node, damage: float, hit_pos: Vector3) -> void:
	var node := target
	while node != null:
		if node == self or node == _rider:
			return
		if node.has_method("receive_hit"):
			node.call("receive_hit", damage, DamageTypes.Element.KINETIC, false, hit_pos)
			return
		if node.has_method("receive_damage"):
			node.call("receive_damage", damage, DamageTypes.Element.KINETIC, global_position)
			return
		if node.has_method("take_damage"):
			node.call("take_damage", damage)
			return
		node = node.get_parent()


func _spawn_weapon_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := end_pos - start_pos
	var length := clampf(diff.length(), 0.5, WEAPON_RANGE)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	var rad := 0.048 if _is_heavy_armed_vehicle() else 0.032
	cyl.top_radius = rad
	cyl.bottom_radius = rad
	cyl.height = length
	var col := Color(1.0, 0.72, 0.22) if _is_heavy_armed_vehicle() else _accent_color
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.2
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (start_pos + end_pos) * 0.5
	if beam.is_inside_tree() and diff.length_squared() > 0.01:
		beam.look_at(end_pos, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(beam.queue_free)


func _spawn_impact_sparks(hit_pos: Vector3) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var spark := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22 if _is_heavy_armed_vehicle() else 0.14
	sph.height = sph.radius * 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.84, 0.36, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.16)
	mat.emission_energy_multiplier = 4.8
	sph.material = mat
	spark.mesh = sph
	host.add_child(spark)
	spark.global_position = hit_pos
	var tw := spark.create_tween()
	tw.set_parallel(true)
	tw.tween_property(spark, "scale", Vector3(2.2, 2.2, 2.2), 0.12)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tw.chain().tween_callback(spark.queue_free)


func _align_chassis_to_road(delta: float, extra_pitch: float, extra_roll: float) -> void:
	if _chassis_pivot == null:
		return
	var road_pitch := 0.0
	var road_roll := 0.0
	if not hub_id.is_empty():
		var fwd := -transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var half_len := maxf(_collider_size.z * 0.42, 0.85)
		var half_w := maxf(_collider_size.x * 0.42, 0.65)
		var pf := global_position + fwd * half_len
		var pb := global_position - fwd * half_len
		var pl := global_position - right * half_w
		var pr := global_position + right * half_w
		var h_front := StateMapBuilderScript.sample_terrain_height(pf.x, pf.z, hub_id)
		var h_back := StateMapBuilderScript.sample_terrain_height(pb.x, pb.z, hub_id)
		var h_left := StateMapBuilderScript.sample_terrain_height(pl.x, pl.z, hub_id)
		var h_right := StateMapBuilderScript.sample_terrain_height(pr.x, pr.z, hub_id)
		road_pitch = clampf(atan2(h_front - h_back, half_len * 2.0), deg_to_rad(-MAX_ROAD_PITCH_DEG), deg_to_rad(MAX_ROAD_PITCH_DEG))
		road_roll = clampf(atan2(h_right - h_left, half_w * 2.0), deg_to_rad(-MAX_ROAD_ROLL_DEG), deg_to_rad(MAX_ROAD_ROLL_DEG))
	var w := 1.0 - exp(-10.0 * delta)
	_visual_pitch = lerpf(_visual_pitch, road_pitch + extra_pitch, w)
	_visual_roll = lerpf(_visual_roll, road_roll + extra_roll, w)
	_chassis_pivot.rotation.x = _visual_pitch
	_chassis_pivot.rotation.z = _visual_roll


func _get_lane_point(idx: int) -> Vector3:
	var n := loop_waypoints.size()
	if n == 0:
		return global_position
	var i := posmod(idx, n)
	var curr := loop_waypoints[i]
	if absf(lane_offset) < 0.001 or n < 3:
		return curr
	var prev := loop_waypoints[posmod(i - loop_direction, n)]
	var next := loop_waypoints[posmod(i + loop_direction, n)]
	var d_prev := curr - prev
	var d_next := next - curr
	d_prev.y = 0.0
	d_next.y = 0.0
	var f_prev := d_prev.normalized() if d_prev.length_squared() > 0.0001 else Vector3.ZERO
	var f_next := d_next.normalized() if d_next.length_squared() > 0.0001 else f_prev
	var tangent := f_prev + f_next
	if tangent.length_squared() < 0.0001:
		tangent = f_next if f_next.length_squared() > 0.0001 else Vector3.FORWARD
	tangent = tangent.normalized()
	var right_n := tangent.cross(Vector3.UP).normalized()
	return curr + right_n * lane_offset


func _compute_headway_speed_cap(base_speed: float) -> float:
	if get_tree() == null:
		return base_speed
	var my_fwd := -transform.basis.z
	my_fwd.y = 0.0
	if my_fwd.length_squared() < 0.0001:
		return base_speed
	my_fwd = my_fwd.normalized()
	var my_right := my_fwd.cross(Vector3.UP).normalized()

	var cap_speed := base_speed
	var closest_dist := HEADWAY_DISTANCE
	for node in get_tree().get_nodes_in_group("traffic_vehicles"):
		if not (node is Node3D) or not is_instance_valid(node) or node == self:
			continue
		var other := node as Node3D
		var rel := other.global_position - global_position
		rel.y = 0.0
		var fwd_dist := rel.dot(my_fwd)
		if fwd_dist <= 0.0 or fwd_dist >= closest_dist:
			continue
		var lat_dist := absf(rel.dot(my_right))
		if lat_dist > HEADWAY_LANE_WIDTH:
			continue
		var other_fwd := -other.transform.basis.z
		other_fwd.y = 0.0
		if other_fwd.length_squared() > 0.0001 and other_fwd.normalized().dot(my_fwd) < 0.35:
			continue
		closest_dist = fwd_dist
		var other_speed := 0.0
		if other is CharacterBody3D:
			other_speed = maxf(0.0, (other as CharacterBody3D).velocity.dot(my_fwd))
		if fwd_dist <= HEADWAY_STOP_DISTANCE:
			cap_speed = minf(cap_speed, 0.0)
		else:
			var t := clampf((fwd_dist - HEADWAY_STOP_DISTANCE) / maxf(HEADWAY_DISTANCE - HEADWAY_STOP_DISTANCE, 0.1), 0.0, 1.0)
			cap_speed = minf(cap_speed, lerpf(0.0, maxf(other_speed, base_speed * 0.25), t))
		if archetype == Archetype.CIVILIAN and not _panicked and fwd_dist < 6.5:
			_play_horn()
	return cap_speed


func _update_obstacle_ray_throttle(delta: float) -> void:
	if _obstacle_ray == null:
		return
	var is_far := false
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
	if _player_ref != null:
		var far_dist_sq := FAR_RAY_SAMPLE_DISTANCE * FAR_RAY_SAMPLE_DISTANCE
		is_far = global_position.distance_squared_to(_player_ref.global_position) > far_dist_sq
	if is_far:
		_far_ray_timer -= delta
		if _far_ray_timer > 0.0:
			_obstacle_ray.enabled = false
			return
		_far_ray_timer = FAR_RAY_SAMPLE_INTERVAL
		_obstacle_ray.enabled = true
		_obstacle_ray.force_raycast_update()
	else:
		_far_ray_timer = 0.0
		_obstacle_ray.enabled = true


func _step_ai_traffic(delta: float) -> void:
	if _panic_timer > 0.0:
		_panic_timer = maxf(0.0, _panic_timer - delta)
		if _panic_timer <= 0.0:
			_panicked = false

	var n := loop_waypoints.size()
	var lane_target := _get_lane_point(loop_index)
	var to_target := lane_target - global_position
	to_target.y = 0.0

	# Advance tightly along the subdivided highway curve (never cut corners across grass/buildings)
	for _adv in range(3):
		var next_idx := posmod(loop_index + loop_direction, n)
		var next_lane := _get_lane_point(next_idx)
		var seg_dir := next_lane - lane_target
		seg_dir.y = 0.0
		var passed := false
		if seg_dir.length_squared() > 0.01:
			passed = (global_position - lane_target).dot(seg_dir.normalized()) > 0.5 and to_target.length() < 12.0
		if to_target.length() < WAYPOINT_ARRIVAL_RADIUS or passed:
			loop_index = next_idx
			lane_target = next_lane
			to_target = lane_target - global_position
			to_target.y = 0.0
		else:
			break

	# Smooth look-ahead target strictly along the right-hand lane polyline
	var look_pt := lane_target
	var rem := maxf(LOOKAHEAD_DISTANCE - to_target.length(), 0.0)
	var scan_idx := loop_index
	var cur_pt := lane_target
	for _s in range(4):
		if rem <= 0.1:
			break
		var nxt_idx := posmod(scan_idx + loop_direction, n)
		var nxt_pt := _get_lane_point(nxt_idx)
		var seg := nxt_pt - cur_pt
		seg.y = 0.0
		var seg_len := seg.length()
		if seg_len < 0.01:
			scan_idx = nxt_idx
			continue
		if seg_len >= rem:
			look_pt = cur_pt + seg * (rem / seg_len)
			rem = 0.0
			break
		rem -= seg_len
		cur_pt = nxt_pt
		look_pt = nxt_pt
		scan_idx = nxt_idx

	var to_look := look_pt - global_position
	to_look.y = 0.0
	var desired_dir := to_look.normalized() if to_look.length_squared() > 0.05 else -transform.basis.z
	var target_yaw := atan2(-desired_dir.x, -desired_dir.z)
	var yaw_diff := wrapf(target_yaw - rotation.y, -PI, PI)
	rotation.y += clampf(yaw_diff, -3.6 * delta, 3.6 * delta)

	# Forward headway spacing + raycast obstacle check
	var speed_mult := 1.72 if _panicked else 1.0
	var base_spd := cruise_speed * speed_mult
	var headway_cap := base_spd if _panicked else _compute_headway_speed_cap(base_spd)

	var ray_blocked := false
	if _obstacle_ray != null and _obstacle_ray.is_colliding():
		var col := _obstacle_ray.get_collider() as Node
		if col != null and col != self:
			var dist := global_position.distance_to(_obstacle_ray.get_collision_point())
			if dist < HEADWAY_DISTANCE and (col.is_in_group("player") or col.is_in_group("traffic_vehicles")):
				ray_blocked = true
				if archetype == Archetype.CIVILIAN and not _panicked:
					_play_horn()

	var desired_factor := 0.0 if (ray_blocked and not _panicked) else 1.0
	_brake_factor = move_toward(_brake_factor, desired_factor, delta * 3.8)
	var spd := minf(base_spd * _brake_factor, headway_cap)
	var fwd := -transform.basis.z * spd
	velocity.x = move_toward(velocity.x, fwd.x, 18.0 * delta)
	velocity.z = move_toward(velocity.z, fwd.z, 18.0 * delta)

	# Ground-aligned pitch & roll plus subtle cornering bank
	var bank := clampf(yaw_diff * 0.35, -deg_to_rad(4.5), deg_to_rad(4.5))
	_align_chassis_to_road(delta, 0.0, bank)


func _check_ram_hit(speed: float) -> void:
	if get_tree() == null:
		return
	var ram_dmg := 42.0 if archetype == Archetype.HAULER else (32.0 if archetype == Archetype.PATROL else 24.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if global_position.distance_to(enemy.global_position) < (_collider_size.x * 0.7 + 1.15):
			_ram_cooldown = 0.45
			if enemy.has_method("receive_hit"):
				enemy.call("receive_hit", ram_dmg * clampf(speed / 14.0, 0.8, 1.8), DamageTypes.Element.KINETIC, false, enemy.global_position + Vector3(0.0, 1.0, 0.0))
			if enemy is CharacterBody3D:
				var push := (enemy.global_position - global_position)
				push.y = 0.0
				(enemy as CharacterBody3D).velocity += push.normalized() * 18.0 + Vector3(0.0, 4.5, 0.0)
			return
