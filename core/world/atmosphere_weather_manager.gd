class_name AtmosphereWeatherManager
extends Node3D

## Dynamic 24-hour Day/Night cycle and biome-aware weather manager for GattoGadot's
## 50-state open world. Smoothly drives Sun (DirectionalLight3D), WorldEnvironment
## (ProceduralSkyMaterial, fog, ambient light, night glow boost), player-anchored
## weather GPUParticles3D, distant storm lightning, vehicle headlights, and world
## neon facade emissive intensity.

signal night_mode_changed(is_night: bool)
signal weather_changed(weather_id: String, weather_label: String)

const SETTINGS_PATH: String = "user://settings.cfg"
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")

const FULL_DAY_SECONDS: float = 720.0  # ~12 real minutes per 24-hour cycle
const DEFAULT_START_HOUR: float = 16.5  # Late afternoon
const DUSK_HOUR: float = 19.5
const DAWN_HOUR: float = 5.5
const WEATHER_TRANSITION_SEC: float = 6.0
const WEATHER_MIN_HOLD_SEC: float = 120.0  # 2 minutes
const WEATHER_MAX_HOLD_SEC: float = 240.0  # 4 minutes

const MODE_DYNAMIC: String = "dynamic"
const MODE_DAYLIGHT: String = "daylight"
const MODE_GOLDEN_SUNSET: String = "golden_sunset"
const MODE_NEON_NIGHT: String = "neon_night"

const WEATHER_CLEAR: String = "clear"
const WEATHER_RAIN: String = "rain"
const WEATHER_CYBER_STORM: String = "cyber_storm"
const WEATHER_DUST_STORM: String = "dust_storm"
const WEATHER_SNOW: String = "snow"
const WEATHER_WINDY: String = "windy"

const BIOME_COASTAL: String = "coastal"
const BIOME_METRO: String = "metro"
const BIOME_BAYOU: String = "bayou"
const BIOME_DESERT: String = "desert"
const BIOME_MOUNTAIN: String = "mountain"
const BIOME_PLAINS: String = "plains"

const KEYFRAME_DAWN_HOUR: float = 6.0
const KEYFRAME_DAY_HOUR: float = 12.5
const KEYFRAME_SUNSET_HOUR: float = 18.0
const KEYFRAME_NIGHT_HOUR: float = 22.5

const LOW_PARTICLE_SCALE: float = 0.30
const NIGHT_NEON_BOOST_MULT: float = 1.48

const SUSPENDED_MODES: PackedStringArray = ["scrapyard_hub", "harvester_gauntlet", "dungeon"]
const DUPLICATE_STORM_EMITTERS: PackedStringArray = [
	"CoastalRainStreaks",
	"MountainSnowflakes",
	"DesertSandDust",
	"DesertGoldenHaze",
]

@export var time_of_day: float = DEFAULT_START_HOUR
@export var cycle_duration_seconds: float = FULL_DAY_SECONDS

var time_mode: String = MODE_DYNAMIC
var dynamic_weather_enabled: bool = true
var active_hub_id: String = "nyc_spire"
var active_biome_category: String = BIOME_METRO
var active_weather: String = WEATHER_CLEAR
var target_weather: String = WEATHER_CLEAR
var weather_blend: float = 0.0  # 0.0 = clear, 1.0 = full target/active weather

var _suspended: bool = false
var _is_night: bool = false
var _is_high_quality: bool = true
var _weather_timer: float = 150.0
var _transition_progress: float = 1.0
var _lightning_timer: float = 14.0
var _lightning_flash: float = 0.0
var _hud_update_accum: float = 0.0
var _lighting_update_accum: float = 0.0
var _preset_check_accum: float = 0.0
var _initialized: bool = false

var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _follow_target: Node3D = null
var _hud: Node = null
var _sky_mat: ProceduralSkyMaterial = null
var _panorama_sky_mat: PanoramaSkyMaterial = null
var _active_skybox_key: String = ""
var _last_tried_skybox_key: String = ""
var _siege_override: bool = false

var _biome_sky_tint: Color = Color(0.28, 0.44, 0.72)
var _biome_horizon_tint: Color = Color(0.84, 0.78, 0.72)
var _biome_fog_tint: Color = Color(0.68, 0.70, 0.74)
var _biome_fog_density: float = 0.0024
var _biome_accent_tint: Color = Color(0.22, 0.88, 1.0)
var _base_azimuth_deg: float = -35.0

var _weather_emitters: Dictionary = {}  # weather_id -> GPUParticles3D
var _emitter_base_amounts: Dictionary = {}  # weather_id -> int
var _cached_facade_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	add_to_group("atmosphere_weather_manager")
	_is_high_quality = CombatJuice.is_high_quality()
	_load_persisted_settings()
	_build_weather_emitters()
	_resolve_scene_refs()
	_sync_night_state(false)
	_weather_timer = _pick_weather_hold_duration()
	_initialized = true


func bind_scene_refs(
	env_node: WorldEnvironment,
	sun_node: DirectionalLight3D,
	player_node: Node3D = null,
	hud_node: Node = null
) -> void:
	_world_env = env_node
	_sun = sun_node
	if player_node != null:
		_follow_target = player_node
	if hud_node != null:
		_hud = hud_node
	_apply_sky_material_if_active()


func _load_persisted_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var saved_mode := str(cfg.get_value("atmosphere", "time_of_day_mode", MODE_DYNAMIC)).strip_edges().to_lower()
	if saved_mode in [MODE_DYNAMIC, MODE_DAYLIGHT, MODE_GOLDEN_SUNSET, MODE_NEON_NIGHT]:
		time_mode = saved_mode
	dynamic_weather_enabled = bool(cfg.get_value("atmosphere", "dynamic_weather_enabled", true))
	var preset := str(cfg.get_value("video", "graphics_preset", "high")).strip_edges().to_lower()
	CombatJuice.set_quality_preset(preset)
	_is_high_quality = CombatJuice.is_high_quality()
	match time_mode:
		MODE_DAYLIGHT:
			time_of_day = KEYFRAME_DAY_HOUR
		MODE_GOLDEN_SUNSET:
			time_of_day = KEYFRAME_SUNSET_HOUR
		MODE_NEON_NIGHT:
			time_of_day = KEYFRAME_NIGHT_HOUR


func _resolve_scene_refs() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	if _follow_target == null or not is_instance_valid(_follow_target):
		var p := tree.get_first_node_in_group("player")
		if p is Node3D:
			_follow_target = p as Node3D
	if _world_env == null or not is_instance_valid(_world_env):
		var found_env := tree.root.find_child("WorldEnvironment", true, false)
		if found_env is WorldEnvironment:
			_world_env = found_env as WorldEnvironment
	if _sun == null or not is_instance_valid(_sun):
		var found_sun := tree.root.find_child("Sun", true, false)
		if found_sun is DirectionalLight3D:
			_sun = found_sun as DirectionalLight3D
	if _hud == null or not is_instance_valid(_hud):
		_hud = tree.get_first_node_in_group("combat_hud")


func set_hub_context(hub_id: String, biome: BiomeProfile = null, state_code: String = "") -> void:
	active_hub_id = hub_id
	if hub_id in SUSPENDED_MODES:
		set_suspended(true)
		return

	var theme: Dictionary = StateMapBuilderScript.get_state_theme(hub_id)
	var family: String = StateMapBuilderScript.get_state_terrain_family(hub_id)
	var resolved_state := state_code.to_upper().strip_edges()
	if resolved_state.is_empty():
		var hub_data: Dictionary = USWorldMap.get_hub(hub_id)
		resolved_state = str(hub_data.get("state_code", hub_data.get("state", ""))).to_upper()

	active_biome_category = classify_biome_category(hub_id, family, biome, resolved_state)
	_extract_biome_tints(theme, biome)

	# Keep weather matched to the new state if currently running a storm
	if active_weather != WEATHER_CLEAR:
		var matched := _pick_biome_weather(active_biome_category)
		if matched != active_weather:
			active_weather = WEATHER_CLEAR
			target_weather = matched if dynamic_weather_enabled else WEATHER_CLEAR
			weather_blend = 0.0
			_transition_progress = 0.0 if dynamic_weather_enabled else 1.0
	_weather_timer = _pick_weather_hold_duration()

	_suppress_competing_atmosphere_controllers()
	_last_tried_skybox_key = ""
	_refresh_facade_material_cache()
	set_suspended(false)
	_apply_sky_material_if_active()
	_apply_lighting_and_weather()
	_apply_world_neon_boost()
	_apply_vehicle_night_lights()
	_push_hud_readout()


func set_suspended(suspended: bool) -> void:
	if _suspended == suspended and _initialized:
		_update_hud_visibility()
		return
	_suspended = suspended
	if _suspended:
		_lightning_flash = 0.0
		for wid in _weather_emitters:
			var em := _weather_emitters[wid] as GPUParticles3D
			if em != null and is_instance_valid(em):
				em.emitting = false
				em.visible = false
		_sky_mat = null
		_panorama_sky_mat = null
		_active_skybox_key = ""
		_last_tried_skybox_key = ""
	else:
		_resolve_scene_refs()
		_suppress_competing_atmosphere_controllers()
		_apply_sky_material_if_active()
		_sync_weather_emitters()
		_apply_lighting_and_weather()
		_apply_world_neon_boost()
		_apply_vehicle_night_lights()
	_update_hud_visibility()


func is_suspended() -> bool:
	return _suspended


func is_night() -> bool:
	return _is_night


func set_time_mode(mode: String) -> void:
	var clean := mode.strip_edges().to_lower()
	if clean not in [MODE_DYNAMIC, MODE_DAYLIGHT, MODE_GOLDEN_SUNSET, MODE_NEON_NIGHT]:
		clean = MODE_DYNAMIC
	time_mode = clean
	match time_mode:
		MODE_DAYLIGHT:
			time_of_day = KEYFRAME_DAY_HOUR
		MODE_GOLDEN_SUNSET:
			time_of_day = KEYFRAME_SUNSET_HOUR
		MODE_NEON_NIGHT:
			time_of_day = KEYFRAME_NIGHT_HOUR
	_sync_night_state(true)
	if not _suspended:
		_apply_lighting_and_weather()
		_push_hud_readout()


func set_dynamic_weather_enabled(enabled: bool) -> void:
	dynamic_weather_enabled = enabled
	if not dynamic_weather_enabled:
		if target_weather != WEATHER_CLEAR or active_weather != WEATHER_CLEAR:
			target_weather = WEATHER_CLEAR
			_transition_progress = 0.0
	else:
		_weather_timer = minf(_weather_timer, _pick_weather_hold_duration())
	if not _suspended:
		_sync_weather_emitters()
		_push_hud_readout()


func set_quality_preset(preset: String) -> void:
	CombatJuice.set_quality_preset(preset)
	apply_quality_preset(CombatJuice.is_high_quality())


func apply_quality_preset(is_high: bool) -> void:
	_is_high_quality = is_high
	_apply_particle_quality_counts()
	_apply_vehicle_night_lights()
	if not _suspended:
		_apply_lighting_and_weather()


func set_weather_immediate(weather_id: String) -> void:
	var clean := weather_id.strip_edges().to_lower()
	if clean != WEATHER_CLEAR and not _weather_emitters.has(clean):
		return
	active_weather = clean
	target_weather = clean
	weather_blend = 0.0 if clean == WEATHER_CLEAR else 1.0
	_transition_progress = 1.0
	weather_changed.emit(active_weather, get_weather_label())
	if not _suspended:
		_sync_weather_emitters()
		_apply_lighting_and_weather()
		_push_hud_readout()


func set_time_of_day(hour: float) -> void:
	time_of_day = fposmod(hour, 24.0)
	_sync_night_state(true)
	if not _suspended:
		_apply_lighting_and_weather()
		_push_hud_readout()


func get_time_string() -> String:
	var total_minutes := int(floor(fposmod(time_of_day, 24.0) * 60.0))
	var hh := (total_minutes / 60) % 24
	var mm := total_minutes % 60
	return "%02d:%02d" % [hh, mm]


func get_weather_label() -> String:
	var shown := target_weather if weather_blend >= 0.45 else active_weather
	match shown:
		WEATHER_RAIN:
			return "RAIN"
		WEATHER_CYBER_STORM:
			return "STORM"
		WEATHER_DUST_STORM:
			return "DUST"
		WEATHER_SNOW:
			return "SNOW"
		WEATHER_WINDY:
			return "WINDY"
		_:
			return "CLEAR"


func get_hud_readout() -> String:
	return "%s // %s" % [get_time_string(), get_weather_label()]


func get_active_weather_particle_count() -> int:
	var total := 0
	for wid in _weather_emitters:
		var em := _weather_emitters[wid] as GPUParticles3D
		if em != null and is_instance_valid(em) and em.emitting:
			total += em.amount
	return total


static func classify_biome_category(
	hub_id: String,
	terrain_family: String,
	biome: BiomeProfile = null,
	state_code: String = ""
) -> String:
	var sc := state_code.to_upper()
	if sc == "AK" or terrain_family in ["rockies_snow", "alaska_fjord", "great_lakes"]:
		return BIOME_MOUNTAIN
	if terrain_family == "bayou_swamp":
		return BIOME_BAYOU
	if terrain_family in ["red_rock_canyon", "desert_neon"]:
		return BIOME_DESERT
	if terrain_family in ["pacific_nw", "california_coast", "florida_bay", "new_england_lighthouse", "new_england_coast", "atlantic_coast", "hawaii_caldera"]:
		return BIOME_COASTAL
	if terrain_family in ["nyc_hero", "piedmont_skyline"] or hub_id == "nyc_spire":
		return BIOME_METRO
	if terrain_family in ["prairie_wind", "texas_plains", "appalachian_ridge"]:
		return BIOME_PLAINS

	if biome != null:
		var bid := biome.biome_id.to_lower()
		if bid.contains("cryo") or bid.contains("tundra") or bid.contains("snow"):
			return BIOME_MOUNTAIN
		if bid.contains("swamp") or bid.contains("bayou"):
			return BIOME_BAYOU
		if bid.contains("wasteland") or bid.contains("desert") or bid.contains("volcanic"):
			return BIOME_DESERT
		if bid.contains("megacity") or bid.contains("metro") or bid.contains("urban"):
			return BIOME_METRO
	return BIOME_PLAINS


func _extract_biome_tints(theme: Dictionary, biome: BiomeProfile) -> void:
	if theme.has("sky_top") and theme["sky_top"] is Color:
		_biome_sky_tint = theme["sky_top"] as Color
	elif biome != null:
		_biome_sky_tint = biome.sky_top_color
	else:
		_biome_sky_tint = Color(0.28, 0.44, 0.72)

	if theme.has("sky_horizon") and theme["sky_horizon"] is Color:
		_biome_horizon_tint = theme["sky_horizon"] as Color
	elif biome != null:
		_biome_horizon_tint = biome.sky_horizon_color
	else:
		_biome_horizon_tint = Color(0.84, 0.78, 0.72)

	if theme.has("fog") and theme["fog"] is Color:
		_biome_fog_tint = theme["fog"] as Color
	elif biome != null:
		_biome_fog_tint = biome.fog_color
	else:
		_biome_fog_tint = Color(0.68, 0.70, 0.74)

	if theme.has("fog_density"):
		_biome_fog_density = clampf(float(theme["fog_density"]), 0.0012, 0.0028)
	elif biome != null:
		_biome_fog_density = clampf(biome.fog_density, 0.0012, 0.0028)
	else:
		_biome_fog_density = 0.0015

	if biome != null:
		_biome_accent_tint = biome.accent_color
	else:
		match active_biome_category:
			BIOME_DESERT:
				_biome_accent_tint = Color(1.0, 0.56, 0.22)
			BIOME_MOUNTAIN:
				_biome_accent_tint = Color(0.32, 0.84, 1.0)
			BIOME_BAYOU:
				_biome_accent_tint = Color(0.28, 0.92, 0.58)
			BIOME_COASTAL:
				_biome_accent_tint = Color(0.22, 0.82, 1.0)
			BIOME_METRO:
				_biome_accent_tint = Color(0.18, 0.90, 1.0)
			_:
				_biome_accent_tint = Color(0.95, 0.76, 0.34)

	match active_biome_category:
		BIOME_DESERT:
			_base_azimuth_deg = -32.0
		BIOME_MOUNTAIN:
			_base_azimuth_deg = -26.0
		BIOME_BAYOU:
			_base_azimuth_deg = -46.0
		BIOME_COASTAL:
			_base_azimuth_deg = -40.0
		_:
			_base_azimuth_deg = -35.0


func _pick_biome_weather(biome_cat: String) -> String:
	match biome_cat:
		BIOME_METRO:
			return WEATHER_CYBER_STORM
		BIOME_COASTAL, BIOME_BAYOU:
			return WEATHER_RAIN
		BIOME_DESERT:
			return WEATHER_DUST_STORM
		BIOME_MOUNTAIN:
			return WEATHER_SNOW
		BIOME_PLAINS:
			return WEATHER_RAIN if randf() < 0.35 else WEATHER_WINDY
		_:
			return WEATHER_CLEAR


func _pick_weather_hold_duration() -> float:
	return randf_range(WEATHER_MIN_HOLD_SEC, WEATHER_MAX_HOLD_SEC)


func _suppress_competing_atmosphere_controllers() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	for node in get_tree().get_nodes_in_group("biome_atmosphere_controllers"):
		if node == null or not is_instance_valid(node):
			continue
		if "cycle_enabled" in node:
			node.set("cycle_enabled", false)
		for child in node.get_children():
			if child is GPUParticles3D and child.name in DUPLICATE_STORM_EMITTERS:
				(child as GPUParticles3D).emitting = false
				(child as GPUParticles3D).visible = false


func set_siege_mood(enabled: bool) -> void:
	if _siege_override == enabled:
		return
	_siege_override = enabled
	_last_tried_skybox_key = ""
	if not _suspended:
		_apply_sky_material_if_active()
		_apply_lighting_and_weather()


func _resolve_skybox_key() -> String:
	var h := active_hub_id.to_lower()
	if _siege_override or "siege" in h or "hive_spire" in h or "boss" in h:
		return "siege_red_eclipse"
	var cur_w := target_weather if weather_blend >= 0.35 else active_weather
	if active_biome_category == BIOME_BAYOU or cur_w in [WEATHER_RAIN, WEATHER_CYBER_STORM]:
		if active_biome_category == BIOME_BAYOU or cur_w == WEATHER_RAIN:
			return "bayou_storm"
	if active_biome_category == BIOME_DESERT:
		return "redrock_sunset"
	if active_biome_category in [BIOME_METRO, BIOME_COASTAL] and (_is_night or time_of_day >= 18.0 or time_of_day < 6.0):
		return "neon_twilight"
	return ""


func _apply_sky_material_if_active() -> void:
	if _suspended or _world_env == null or not is_instance_valid(_world_env) or _world_env.environment == null:
		return
	var env := _world_env.environment
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.15
	env.ssao_radius = 0.85
	env.ssao_intensity = 0.95
	env.ssao_power = 1.2
	env.sdfgi_enabled = false
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.35

	var desired_key := _resolve_skybox_key()
	if desired_key != _active_skybox_key or (desired_key.is_empty() and _sky_mat == null):
		if not desired_key.is_empty() and desired_key != _last_tried_skybox_key:
			_last_tried_skybox_key = desired_key
			var sky_tex: Texture2D = UIArtCatalog.get_skybox(desired_key)
			if sky_tex != null:
				var pano_sky := Sky.new()
				pano_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_panorama_sky_mat = PanoramaSkyMaterial.new()
				_panorama_sky_mat.panorama = sky_tex
				pano_sky.sky_material = _panorama_sky_mat
				env.sky = pano_sky
				_sky_mat = null
				_active_skybox_key = desired_key
				return
			_active_skybox_key = ""
			_panorama_sky_mat = null
		elif desired_key.is_empty():
			_active_skybox_key = ""
			_last_tried_skybox_key = ""
			_panorama_sky_mat = null

	if _panorama_sky_mat == null:
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			_sky_mat = env.sky.sky_material as ProceduralSkyMaterial
		else:
			var sky := Sky.new()
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			_sky_mat = ProceduralSkyMaterial.new()
			_sky_mat.sky_curve = 0.16
			_sky_mat.ground_curve = 0.08
			_sky_mat.sun_angle_max = 26.0
			_sky_mat.sun_curve = 0.12
			sky.sky_material = _sky_mat
			env.sky = sky


func _process(delta: float) -> void:
	_preset_check_accum += delta
	if _preset_check_accum >= 0.4:
		_preset_check_accum = 0.0
		var current_high := CombatJuice.is_high_quality()
		if current_high != _is_high_quality:
			apply_quality_preset(current_high)

	if _suspended:
		return

	_follow_player_position()

	# Advance day/night clock
	if time_mode == MODE_DYNAMIC:
		var hours_per_sec := 24.0 / maxf(cycle_duration_seconds, 60.0)
		time_of_day = fposmod(time_of_day + delta * hours_per_sec, 24.0)
		_sync_night_state(true)

	# Advance biome-aware weather cycle
	_update_weather_cycle(delta)

	# Update distant sky lightning during rain / cyber-storm
	_update_lightning(delta)

	# Apply interpolated sun, sky, fog, ambient, and glow (~2 Hz)
	_lighting_update_accum += delta
	if _lighting_update_accum >= 0.5:
		_lighting_update_accum = 0.0
		_apply_lighting_and_weather()

	# Update HUD readout cleanly (~4 Hz)
	_hud_update_accum += delta
	if _hud_update_accum >= 0.25:
		_hud_update_accum = 0.0
		_push_hud_readout()


func _follow_player_position() -> void:
	if _follow_target == null or not is_instance_valid(_follow_target):
		if is_inside_tree() and get_tree() != null:
			var p := get_tree().get_first_node_in_group("player")
			if p is Node3D:
				_follow_target = p as Node3D
	if _follow_target != null and is_instance_valid(_follow_target):
		global_position = _follow_target.global_position


func _sync_night_state(emit_if_changed: bool) -> void:
	var now_night := (time_of_day >= DUSK_HOUR or time_of_day < DAWN_HOUR)
	if now_night == _is_night:
		return
	_is_night = now_night
	_apply_vehicle_night_lights()
	_apply_world_neon_boost()
	if emit_if_changed:
		night_mode_changed.emit(_is_night)


func _update_weather_cycle(delta: float) -> void:
	if _transition_progress < 1.0:
		_transition_progress = minf(1.0, _transition_progress + delta / WEATHER_TRANSITION_SEC)
		var smooth := smoothstep(0.0, 1.0, _transition_progress)
		if target_weather == WEATHER_CLEAR:
			weather_blend = 1.0 - smooth
		else:
			weather_blend = smooth
		if _transition_progress >= 1.0:
			var prev_weather := active_weather
			active_weather = target_weather
			weather_blend = 0.0 if active_weather == WEATHER_CLEAR else 1.0
			_sync_weather_emitters()
			if prev_weather != active_weather:
				weather_changed.emit(active_weather, get_weather_label())
		else:
			_sync_weather_emitters()
		return

	if not dynamic_weather_enabled:
		if active_weather != WEATHER_CLEAR:
			target_weather = WEATHER_CLEAR
			_transition_progress = 0.0
		return

	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = _pick_weather_hold_duration()
		if active_weather == WEATHER_CLEAR:
			target_weather = _pick_biome_weather(active_biome_category)
		else:
			target_weather = WEATHER_CLEAR
		_transition_progress = 0.0
		_sync_weather_emitters()
		weather_changed.emit(target_weather, get_weather_label())


func _update_lightning(delta: float) -> void:
	_lightning_flash = maxf(0.0, _lightning_flash - delta * 4.5)
	var cur_w := target_weather if weather_blend >= 0.35 else active_weather
	if cur_w not in [WEATHER_RAIN, WEATHER_CYBER_STORM] or weather_blend < 0.35:
		return
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = randf_range(9.0, 22.0) if cur_w == WEATHER_CYBER_STORM else randf_range(14.0, 28.0)
		_lightning_flash = randf_range(0.75, 1.0)


func _apply_lighting_and_weather() -> void:
	if _suspended:
		return
	var h := fposmod(time_of_day, 24.0)

	# 4 rich keyframes blended with each state's BiomeProfile tint:
	# Dawn (6.0), Crisp Day (12.5), Golden Sunset (18.0), Neon Night (22.5)
	var dawn_top := Color(0.18, 0.24, 0.48).lerp(_biome_sky_tint, 0.40)
	var dawn_hor := Color(0.96, 0.62, 0.42).lerp(_biome_horizon_tint, 0.28)
	var dawn_gnd := Color(0.16, 0.14, 0.18).lerp(_biome_fog_tint, 0.25)
	var dawn_sun := Color(1.0, 0.72, 0.46)
	var dawn_fog := Color(0.84, 0.58, 0.44).lerp(_biome_fog_tint, 0.38)
	var dawn_amb := Color(0.42, 0.38, 0.48)

	var day_top := Color(0.22, 0.48, 0.84).lerp(_biome_sky_tint, 0.58)
	var day_hor := Color(0.78, 0.86, 0.94).lerp(_biome_horizon_tint, 0.55)
	var day_gnd := Color(0.26, 0.28, 0.26).lerp(_biome_fog_tint, 0.35)
	var day_sun := Color(1.0, 0.94, 0.84).lerp(_biome_horizon_tint, 0.18)
	var day_fog := _biome_fog_tint.lerp(day_hor, 0.30)
	var day_amb := Color(0.56, 0.62, 0.68).lerp(_biome_horizon_tint, 0.20)

	var sunset_top := Color(0.20, 0.14, 0.34).lerp(_biome_sky_tint, 0.34)
	var sunset_hor := Color(1.0, 0.50, 0.28).lerp(_biome_horizon_tint, 0.22)
	var sunset_gnd := Color(0.18, 0.11, 0.12).lerp(_biome_fog_tint, 0.20)
	var sunset_sun := Color(1.0, 0.58, 0.30)
	var sunset_fog := Color(0.90, 0.52, 0.34).lerp(_biome_fog_tint, 0.30)
	var sunset_amb := Color(0.48, 0.32, 0.34)

	var night_top := Color(0.03, 0.05, 0.14).lerp(_biome_sky_tint * 0.22, 0.35)
	var night_hor := Color(0.08, 0.14, 0.28).lerp(_biome_accent_tint * 0.32, 0.42)
	var night_gnd := Color(0.03, 0.04, 0.08)
	var night_sun := Color(0.48, 0.68, 1.0)
	var night_fog := Color(0.06, 0.10, 0.20).lerp(_biome_fog_tint * 0.28, 0.38)
	var night_amb := Color(0.18, 0.26, 0.42).lerp(_biome_accent_tint * 0.30, 0.28)

	var cur_top := day_top
	var cur_hor := day_hor
	var cur_gnd := day_gnd
	var cur_sun := day_sun
	var cur_fog := day_fog
	var cur_amb := day_amb
	var sun_pitch_deg := -42.0
	var sun_energy := 1.65
	var amb_energy := 0.48
	var sky_energy := 1.0
	var exposure := 1.08
	var glow_boost := 0.0
	var night_factor := 0.0

	if h >= KEYFRAME_DAWN_HOUR and h < KEYFRAME_DAY_HOUR:
		var w := smoothstep(KEYFRAME_DAWN_HOUR, KEYFRAME_DAY_HOUR, h)
		cur_top = dawn_top.lerp(day_top, w)
		cur_hor = dawn_hor.lerp(day_hor, w)
		cur_gnd = dawn_gnd.lerp(day_gnd, w)
		cur_sun = dawn_sun.lerp(day_sun, w)
		cur_fog = dawn_fog.lerp(day_fog, w)
		cur_amb = dawn_amb.lerp(day_amb, w)
		sun_pitch_deg = lerpf(-12.0, -56.0, w)
		sun_energy = lerpf(0.92, 1.72, w)
		amb_energy = lerpf(0.36, 0.52, w)
		sky_energy = lerpf(0.76, 1.04, w)
		exposure = lerpf(1.06, 1.08, w)
		glow_boost = lerpf(0.08, 0.0, w)
		night_factor = lerpf(0.30, 0.0, w)
	elif h >= KEYFRAME_DAY_HOUR and h < KEYFRAME_SUNSET_HOUR:
		var w := smoothstep(KEYFRAME_DAY_HOUR, KEYFRAME_SUNSET_HOUR, h)
		cur_top = day_top.lerp(sunset_top, w)
		cur_hor = day_hor.lerp(sunset_hor, w)
		cur_gnd = day_gnd.lerp(sunset_gnd, w)
		cur_sun = day_sun.lerp(sunset_sun, w)
		cur_fog = day_fog.lerp(sunset_fog, w)
		cur_amb = day_amb.lerp(sunset_amb, w)
		sun_pitch_deg = lerpf(-56.0, -14.0, w)
		sun_energy = lerpf(1.72, 1.18, w)
		amb_energy = lerpf(0.52, 0.38, w)
		sky_energy = lerpf(1.04, 0.80, w)
		exposure = lerpf(1.08, 1.05, w)
		glow_boost = lerpf(0.0, 0.10, w)
		night_factor = lerpf(0.0, 0.25, w)
	elif h >= KEYFRAME_SUNSET_HOUR and h < KEYFRAME_NIGHT_HOUR:
		var w := smoothstep(KEYFRAME_SUNSET_HOUR, KEYFRAME_NIGHT_HOUR, h)
		cur_top = sunset_top.lerp(night_top, w)
		cur_hor = sunset_hor.lerp(night_hor, w)
		cur_gnd = sunset_gnd.lerp(night_gnd, w)
		cur_sun = sunset_sun.lerp(night_sun, w)
		cur_fog = sunset_fog.lerp(night_fog, w)
		cur_amb = sunset_amb.lerp(night_amb, w)
		sun_pitch_deg = lerpf(-14.0, -28.0, w)
		sun_energy = lerpf(1.18, 0.44, w)
		amb_energy = lerpf(0.38, 0.34, w)
		sky_energy = lerpf(0.80, 0.56, w)
		exposure = lerpf(1.05, 1.10, w)
		glow_boost = lerpf(0.10, 0.22, w)
		night_factor = lerpf(0.25, 1.0, w)
	else:
		# Night wrap: 22.5..24.0 -> 0.0..6.0 (7.5 hours total)
		var wrapped := (h - KEYFRAME_NIGHT_HOUR) if h >= KEYFRAME_NIGHT_HOUR else (h + 24.0 - KEYFRAME_NIGHT_HOUR)
		var w := smoothstep(0.0, 7.5, wrapped)
		cur_top = night_top.lerp(dawn_top, w)
		cur_hor = night_hor.lerp(dawn_hor, w)
		cur_gnd = night_gnd.lerp(dawn_gnd, w)
		cur_sun = night_sun.lerp(dawn_sun, w)
		cur_fog = night_fog.lerp(dawn_fog, w)
		cur_amb = night_amb.lerp(dawn_amb, w)
		sun_pitch_deg = lerpf(-28.0, -12.0, w)
		sun_energy = lerpf(0.44, 0.92, w)
		amb_energy = lerpf(0.34, 0.36, w)
		sky_energy = lerpf(0.56, 0.76, w)
		exposure = lerpf(1.10, 1.06, w)
		glow_boost = lerpf(0.22, 0.08, w)
		night_factor = lerpf(1.0, 0.30, w)

	# Apply smooth weather modulation (fog density, haze tint, overcast dimming)
	var fog_density := _biome_fog_density
	var vol_density := _biome_fog_density * 1.18
	var weather_type := target_weather if (weather_blend > 0.01 and target_weather != WEATHER_CLEAR) else active_weather
	var wb := clampf(weather_blend, 0.0, 1.0)
	if wb > 0.005 and weather_type != WEATHER_CLEAR:
		match weather_type:
			WEATHER_RAIN, WEATHER_CYBER_STORM:
				var storm_tint := Color(0.24, 0.30, 0.40) if weather_type == WEATHER_CYBER_STORM else Color(0.38, 0.46, 0.54)
				cur_top = cur_top.lerp(storm_tint * lerpf(0.85, 0.45, night_factor), wb * 0.65)
				cur_hor = cur_hor.lerp(storm_tint, wb * 0.62)
				cur_fog = cur_fog.lerp(storm_tint, wb * 0.60)
				cur_sun = cur_sun.lerp(Color(0.76, 0.86, 1.0), wb * 0.45)
				sun_energy *= lerpf(1.0, 0.68, wb)
				fog_density = lerpf(fog_density, maxf(fog_density * 2.25, 0.0068), wb)
				vol_density = lerpf(vol_density, 0.0085, wb)
				glow_boost += 0.06 * wb
			WEATHER_DUST_STORM:
				var amber_haze := Color(0.86, 0.54, 0.28).lerp(Color(0.32, 0.18, 0.10), night_factor)
				cur_top = cur_top.lerp(amber_haze * 0.82, wb * 0.58)
				cur_hor = cur_hor.lerp(amber_haze, wb * 0.72)
				cur_fog = cur_fog.lerp(amber_haze, wb * 0.75)
				cur_sun = cur_sun.lerp(Color(1.0, 0.70, 0.38), wb * 0.55)
				sun_energy *= lerpf(1.0, 0.78, wb)
				fog_density = lerpf(fog_density, maxf(fog_density * 2.6, 0.0088), wb)
				vol_density = lerpf(vol_density, 0.0105, wb)
			WEATHER_SNOW:
				var snow_tint := Color(0.72, 0.82, 0.94).lerp(Color(0.18, 0.26, 0.40), night_factor)
				cur_top = cur_top.lerp(snow_tint * 0.88, wb * 0.55)
				cur_hor = cur_hor.lerp(snow_tint, wb * 0.65)
				cur_fog = cur_fog.lerp(snow_tint, wb * 0.68)
				sun_energy *= lerpf(1.0, 0.80, wb)
				fog_density = lerpf(fog_density, maxf(fog_density * 2.15, 0.0064), wb)
				vol_density = lerpf(vol_density, 0.0078, wb)
			WEATHER_WINDY:
				var wind_tint := _biome_horizon_tint.lerp(Color(0.72, 0.74, 0.70), 0.35)
				cur_fog = cur_fog.lerp(wind_tint, wb * 0.30)
				fog_density = lerpf(fog_density, fog_density * 1.38, wb)
				vol_density = lerpf(vol_density, vol_density * 1.45, wb)

	# Distant lightning flash pulse
	if _lightning_flash > 0.01:
		var flash_col := Color(0.72, 0.86, 1.0)
		var fl := _lightning_flash * _lightning_flash
		cur_hor = cur_hor.lerp(flash_col, fl * 0.58)
		cur_top = cur_top.lerp(flash_col, fl * 0.40)
		cur_fog = cur_fog.lerp(flash_col, fl * 0.32)
		sun_energy += fl * 1.45
		amb_energy += fl * 0.45
		sky_energy += fl * 0.55

	# Ensure active sky panorama tracks biome/time/weather/siege transitions smoothly
	_apply_sky_material_if_active()

	# Harmonize directional sun, ambient tint, and fog color with active skybox mood
	match _active_skybox_key:
		"siege_red_eclipse":
			cur_sun = cur_sun.lerp(Color(1.0, 0.28, 0.16), 0.72)
			cur_amb = cur_amb.lerp(Color(0.36, 0.10, 0.12), 0.65)
			cur_fog = cur_fog.lerp(Color(0.28, 0.06, 0.07), 0.70)
			sun_energy = maxf(sun_energy, 1.05)
			glow_boost = maxf(glow_boost, 0.18)
		"bayou_storm":
			cur_sun = cur_sun.lerp(Color(0.62, 0.86, 0.80), 0.48)
			cur_amb = cur_amb.lerp(Color(0.18, 0.38, 0.34), 0.55)
			cur_fog = cur_fog.lerp(Color(0.22, 0.38, 0.34), 0.52)
			fog_density = maxf(fog_density, 0.0044)
		"redrock_sunset":
			cur_sun = cur_sun.lerp(Color(1.0, 0.62, 0.28), 0.46)
			cur_amb = cur_amb.lerp(Color(0.50, 0.30, 0.22), 0.38)
			cur_fog = cur_fog.lerp(Color(0.80, 0.44, 0.28), 0.45)
		"neon_twilight":
			cur_sun = cur_sun.lerp(Color(0.46, 0.88, 1.0), 0.48)
			cur_amb = cur_amb.lerp(Color(0.26, 0.16, 0.42), 0.52)
			cur_fog = cur_fog.lerp(Color(0.14, 0.12, 0.28), 0.50)

	# Drive DirectionalLight3D (Sun / Moon) — respect SettingsMenu shadow settings
	if _sun != null and is_instance_valid(_sun):
		var yaw_deg := _base_azimuth_deg + ((h / 24.0) - 0.5) * 140.0
		_sun.rotation_degrees = Vector3(sun_pitch_deg, yaw_deg, 0.0)
		_sun.light_color = cur_sun
		_sun.light_energy = sun_energy

	# Drive ProceduralSkyMaterial
	if _sky_mat != null:
		_sky_mat.sky_top_color = cur_top
		_sky_mat.sky_horizon_color = cur_hor
		_sky_mat.ground_horizon_color = cur_hor.lerp(cur_gnd, 0.48)
		_sky_mat.ground_bottom_color = cur_gnd
		_sky_mat.sky_energy_multiplier = sky_energy

	# Drive WorldEnvironment fog, ambient, glow intensity, and tonemap
	# (never override SettingsMenu toggles for ssao_enabled / volumetric_fog_enabled / shadows)
	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var env := _world_env.environment
		env.tonemap_exposure = exposure
		env.fog_enabled = true
		env.fog_light_color = cur_fog
		env.fog_density = fog_density
		env.fog_aerial_perspective = lerpf(0.45, 0.32, wb)
		env.fog_sun_scatter = lerpf(0.32, 0.14, night_factor)
		env.ambient_light_color = cur_amb
		env.ambient_light_energy = amb_energy
		if env.glow_enabled:
			env.glow_intensity = 0.58 + glow_boost
			env.glow_bloom = 0.11 + glow_boost * 0.35
			env.glow_hdr_threshold = 1.08 - glow_boost * 0.35
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = vol_density
			env.volumetric_fog_albedo = cur_fog.lerp(cur_sun, 0.18)


func _build_weather_emitters() -> void:
	_weather_emitters.clear()
	_emitter_base_amounts.clear()

	# Rain streaks (coastal & bayou)
	_register_emitter(
		WEATHER_RAIN,
		320,
		1.20,
		Vector3(0.0, 14.5, 0.0),
		Vector3(26.0, 3.5, 26.0),
		Vector3(2.8, -21.0, 1.2),
		0.8,
		1.8,
		Color(0.72, 0.84, 0.96, 0.50),
		Vector2(0.045, 1.05),
		false,
		true
	)

	# Cyber-Storm angled heavier rain (metro)
	_register_emitter(
		WEATHER_CYBER_STORM,
		380,
		1.05,
		Vector3(0.0, 15.0, 0.0),
		Vector3(26.0, 3.5, 26.0),
		Vector3(5.2, -24.0, 2.0),
		1.2,
		2.4,
		Color(0.62, 0.86, 1.0, 0.58),
		Vector2(0.05, 1.25),
		true,
		true
	)

	# Dust Storm (desert)
	_register_emitter(
		WEATHER_DUST_STORM,
		260,
		3.8,
		Vector3(0.0, 2.8, 0.0),
		Vector3(28.0, 5.5, 28.0),
		Vector3(5.6, -0.35, 1.8),
		2.4,
		5.2,
		Color(0.95, 0.72, 0.42, 0.52),
		Vector2(0.24, 0.18),
		false,
		false
	)

	# Snowfall (mountain & AK)
	_register_emitter(
		WEATHER_SNOW,
		280,
		6.2,
		Vector3(0.0, 12.0, 0.0),
		Vector3(28.0, 5.0, 28.0),
		Vector3(0.85, -1.85, 0.40),
		0.3,
		1.0,
		Color(0.94, 0.97, 1.0, 0.88),
		Vector2(0.18, 0.18),
		false,
		false
	)

	# Windy motes (plains)
	_register_emitter(
		WEATHER_WINDY,
		180,
		4.0,
		Vector3(0.0, 3.2, 0.0),
		Vector3(28.0, 5.0, 28.0),
		Vector3(4.2, -0.25, 1.4),
		1.5,
		3.4,
		Color(0.92, 0.88, 0.72, 0.46),
		Vector2(0.16, 0.08),
		false,
		true
	)


func _register_emitter(
	weather_id: String,
	base_amount: int,
	lifetime: float,
	local_offset: Vector3,
	box_extents: Vector3,
	gravity: Vector3,
	speed_min: float,
	speed_max: float,
	color: Color,
	quad_size: Vector2,
	additive: bool,
	align_velocity: bool
) -> void:
	var em := GPUParticles3D.new()
	em.name = "Weather_%s" % weather_id
	em.position = local_offset
	em.amount = _scaled_particle_count(base_amount)
	em.lifetime = lifetime
	em.preprocess = minf(lifetime * 0.4, 1.8)
	em.local_coords = false
	em.emitting = false
	em.visible = false
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	em.visibility_aabb = AABB(Vector3(-42.0, -24.0, -42.0), Vector3(84.0, 48.0, 84.0))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = box_extents
	pmat.gravity = gravity
	pmat.initial_velocity_min = speed_min
	pmat.initial_velocity_max = speed_max
	pmat.direction = gravity.normalized() if gravity.length_squared() > 0.001 else Vector3.DOWN
	pmat.spread = 8.0 if align_velocity else 34.0
	pmat.color = color
	pmat.scale_min = 0.75
	pmat.scale_max = 1.25
	if align_velocity:
		pmat.particle_flag_align_y = true

	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 0.0))
	grad.add_point(0.18, color)
	grad.add_point(0.82, color)
	grad.set_color(grad.get_point_count() - 1, Color(color.r, color.g, color.b, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex
	em.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = quad_size
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color.WHITE
	smat.albedo_texture = _make_soft_particle_texture(align_velocity)
	if additive:
		smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.billboard_keep_scale = true
	quad.material = smat
	em.draw_pass_1 = quad

	add_child(em)
	_weather_emitters[weather_id] = em
	_emitter_base_amounts[weather_id] = base_amount


func _make_soft_particle_texture(is_streak: bool) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 16 if is_streak else 32
	tex.height = 64 if is_streak else 32
	return tex


func _scaled_particle_count(base_amount: int) -> int:
	if _is_high_quality:
		return base_amount
	return maxi(int(round(float(base_amount) * LOW_PARTICLE_SCALE)), 6)


func _apply_particle_quality_counts() -> void:
	for wid in _weather_emitters:
		var em := _weather_emitters[wid] as GPUParticles3D
		if em != null and is_instance_valid(em):
			em.amount = _scaled_particle_count(int(_emitter_base_amounts.get(wid, 64)))


func _sync_weather_emitters() -> void:
	var active_id := target_weather if weather_blend > 0.04 else WEATHER_CLEAR
	if _suspended or active_id == WEATHER_CLEAR:
		for wid in _weather_emitters:
			var em := _weather_emitters[wid] as GPUParticles3D
			if em != null and is_instance_valid(em):
				em.emitting = false
				if weather_blend <= 0.02 or _suspended:
					em.visible = false
		return

	for wid in _weather_emitters:
		var em := _weather_emitters[wid] as GPUParticles3D
		if em == null or not is_instance_valid(em):
			continue
		var should_emit: bool = (str(wid) == active_id)
		em.visible = should_emit or em.emitting
		em.emitting = should_emit
		if should_emit:
			em.amount_ratio = clampf(weather_blend, 0.12, 1.0)


func _apply_vehicle_night_lights() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var seen: Dictionary = {}
	for group_name in ["vehicles", "traffic_vehicles"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node == null or not is_instance_valid(node) or seen.has(node):
				continue
			seen[node] = true
			if node.has_method("set_night_lights"):
				node.call("set_night_lights", _is_night and not _suspended, _is_high_quality)


func register_facade_material(smat: ShaderMaterial) -> void:
	if smat == null or not is_instance_valid(smat):
		return
	if _cached_facade_mats.has(smat):
		return
	if not smat.has_meta("base_emissive_strength"):
		var raw_val: Variant = smat.get_shader_parameter("emissive_strength")
		smat.set_meta("base_emissive_strength", float(raw_val) if raw_val != null else 2.2)
	_cached_facade_mats.append(smat)
	var mult := NIGHT_NEON_BOOST_MULT if (_is_night and not _suspended) else 1.0
	var base_val := float(smat.get_meta("base_emissive_strength", 2.2))
	smat.set_shader_parameter("emissive_strength", base_val * mult)


func _refresh_facade_material_cache() -> void:
	_cached_facade_mats.clear()
	if not is_inside_tree() or get_tree() == null or get_tree().current_scene == null:
		return
	var seen: Dictionary = {}
	var stack: Array[Node] = [get_tree().current_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat := mi.material_override
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.get_active_material(0)
			if mat is ShaderMaterial:
				var smat := mat as ShaderMaterial
				if not seen.has(smat) and smat.shader != null and smat.shader.resource_path.ends_with("urban_facade.gdshader"):
					seen[smat] = true
					if not smat.has_meta("base_emissive_strength"):
						var raw_val: Variant = smat.get_shader_parameter("emissive_strength")
						smat.set_meta("base_emissive_strength", float(raw_val) if raw_val != null else 2.2)
					_cached_facade_mats.append(smat)
		for child in cur.get_children():
			stack.append(child)


func _apply_world_neon_boost() -> void:
	var mult := NIGHT_NEON_BOOST_MULT if (_is_night and not _suspended) else 1.0
	for smat in _cached_facade_mats:
		if smat == null or not is_instance_valid(smat):
			continue
		var base_val := float(smat.get_meta("base_emissive_strength", 2.2))
		smat.set_shader_parameter("emissive_strength", base_val * mult)


func _update_hud_visibility() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	if _hud.has_method("set_atmosphere_readout_visible"):
		_hud.call("set_atmosphere_readout_visible", not _suspended)


func _push_hud_readout() -> void:
	if _hud == null or not is_instance_valid(_hud):
		if is_inside_tree() and get_tree() != null:
			_hud = get_tree().get_first_node_in_group("combat_hud")
	if _hud == null or not is_instance_valid(_hud):
		return
	if _hud.has_method("update_atmosphere_readout"):
		_hud.call("update_atmosphere_readout", get_time_string(), get_weather_label(), _is_night, not _suspended)
