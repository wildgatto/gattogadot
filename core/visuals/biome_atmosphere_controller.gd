class_name BiomeAtmosphereController
extends Node3D

## High-end Forward Plus biome atmosphere controller (RX 7800 XT target)
## with clean Laptop Low fallback (volumetric fog off, particle counts halved).
## Manages player-following weather GPUParticles3D, volumetric fog tinting,
## SSAO/glow preset toggles, cool northern rim lighting, and a smooth
## biome-tailored ProceduralSkyMaterial day/night sun cycle.

const PROFILE_BAYOU := "bayou_swamp"
const PROFILE_DESERT := "desert_canyon"
const PROFILE_MOUNTAIN := "mountain_northern"
const PROFILE_RAIN := "coastal_rain"
const PROFILE_ASH := "ash_motes"
const PROFILE_POLLEN := "pollen_motes"

@export var cycle_enabled: bool = true
@export var cycle_duration_seconds: float = 240.0
@export_range(0.0, 1.0) var time_of_day: float = 0.25

var hub_id: String = ""
var terrain_family: String = ""
var _weather_profile: String = PROFILE_POLLEN
var _follow_target: Node3D = null
var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _sky_mat: ProceduralSkyMaterial = null
var _panorama_sky_mat: PanoramaSkyMaterial = null
var _using_panorama_sky: bool = false
var _active_skybox_key: String = ""
var _siege_override: bool = false
var _rim_light: DirectionalLight3D = null

var _particle_emitters: Array[GPUParticles3D] = []
var _emitter_base_amounts: Array[int] = []
var _is_high_quality: bool = true
var _preset_check_accum: float = 0.0
var _configured: bool = false

# Biome base palette & lighting parameters
var _base_sky_top: Color = Color(0.28, 0.50, 0.80)
var _base_sky_horizon: Color = Color(0.84, 0.84, 0.78)
var _base_fog_color: Color = Color(0.72, 0.78, 0.80)
var _base_fog_density: float = 0.0015
var _base_volumetric_density: float = 0.0032
var _base_volumetric_anisotropy: float = 0.56
var _base_sun_color: Color = Color(1.0, 0.88, 0.70)
var _base_sun_energy: float = 1.62
var _base_azimuth_deg: float = -35.0
var _overcast_factor: float = 0.0
var _use_cool_rim: bool = false


func _ready() -> void:
	add_to_group("biome_atmosphere_controllers")
	_is_high_quality = CombatJuice.is_high_quality()
	_resolve_scene_refs()
	if not _configured and (not hub_id.is_empty() or not terrain_family.is_empty()):
		_build_atmosphere()
	elif _configured:
		_apply_environment_settings()
		_update_sun_and_sky(time_of_day)


func setup(
	target_hub_id: String,
	family: String = "",
	theme_info: Dictionary = {},
	follow_target: Node3D = null,
	env_node: WorldEnvironment = null,
	sun_node: DirectionalLight3D = null
) -> void:
	hub_id = target_hub_id
	terrain_family = family
	if follow_target != null:
		_follow_target = follow_target
	if env_node != null:
		_world_env = env_node
	if sun_node != null:
		_sun = sun_node
	_is_high_quality = CombatJuice.is_high_quality()
	_init_profile_from_biome(theme_info)
	if is_inside_tree():
		_resolve_scene_refs()
		_build_atmosphere()


func _resolve_scene_refs() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	if _follow_target == null or not is_instance_valid(_follow_target):
		var player := tree.get_first_node_in_group("player")
		if player is Node3D:
			_follow_target = player as Node3D
	if _world_env == null or not is_instance_valid(_world_env):
		var found_env := tree.root.find_child("WorldEnvironment", true, false)
		if found_env is WorldEnvironment:
			_world_env = found_env as WorldEnvironment
	if _sun == null or not is_instance_valid(_sun):
		var found_sun := tree.root.find_child("Sun", true, false)
		if found_sun is DirectionalLight3D:
			_sun = found_sun as DirectionalLight3D


func _init_profile_from_biome(theme_info: Dictionary) -> void:
	_weather_profile = _classify_weather_profile(hub_id, terrain_family)

	if theme_info.has("sky_top") and theme_info["sky_top"] is Color:
		_base_sky_top = theme_info["sky_top"] as Color
	if theme_info.has("sky_horizon") and theme_info["sky_horizon"] is Color:
		_base_sky_horizon = theme_info["sky_horizon"] as Color
	if theme_info.has("fog") and theme_info["fog"] is Color:
		_base_fog_color = theme_info["fog"] as Color
	if theme_info.has("fog_density"):
		_base_fog_density = clampf(float(theme_info["fog_density"]), 0.0012, 0.0018)

	_overcast_factor = 0.0
	_use_cool_rim = false
	match _weather_profile:
		PROFILE_BAYOU:
			time_of_day = 0.66
			_base_volumetric_density = 0.0055
			_base_volumetric_anisotropy = 0.62
			_base_sun_color = Color(1.0, 0.82, 0.56)
			_base_sun_energy = 1.45
			_base_azimuth_deg = -48.0
		PROFILE_DESERT:
			time_of_day = 0.22
			_base_volumetric_density = 0.0040
			_base_volumetric_anisotropy = 0.66
			_base_sun_color = Color(1.0, 0.78, 0.48)
			_base_sun_energy = 1.72
			_base_azimuth_deg = -32.0
		PROFILE_MOUNTAIN:
			time_of_day = 0.30
			_base_volumetric_density = 0.0030
			_base_volumetric_anisotropy = 0.54
			_base_sun_color = Color(0.94, 0.96, 1.0)
			_base_sun_energy = 1.58
			_base_azimuth_deg = -26.0
			_use_cool_rim = true
		PROFILE_RAIN:
			time_of_day = 0.44
			_base_volumetric_density = 0.0048
			_base_volumetric_anisotropy = 0.48
			_base_sun_color = Color(0.84, 0.90, 0.96)
			_base_sun_energy = 1.18
			_base_azimuth_deg = -40.0
			_overcast_factor = 0.52
		PROFILE_ASH:
			time_of_day = 0.58
			_base_volumetric_density = 0.0038
			_base_volumetric_anisotropy = 0.58
			_base_sun_color = Color(1.0, 0.74, 0.46)
			_base_sun_energy = 1.50
			_base_azimuth_deg = -36.0
		_:
			time_of_day = 0.34
			_base_volumetric_density = 0.0032
			_base_volumetric_anisotropy = 0.56
			_base_sun_color = Color(1.0, 0.88, 0.68)
			_base_sun_energy = 1.62
			_base_azimuth_deg = -35.0


static func _classify_weather_profile(target_hub_id: String, family: String) -> String:
	var fam := family.to_lower()
	match fam:
		"bayou_swamp":
			return PROFILE_BAYOU
		"red_rock_canyon", "desert_neon", "texas_plains":
			return PROFILE_DESERT
		"rockies_snow", "alaska_fjord", "great_lakes":
			return PROFILE_MOUNTAIN
		"pacific_nw", "new_england_lighthouse", "new_england_coast", "atlantic_coast":
			return PROFILE_RAIN
		"hawaii_caldera", "nyc_hero":
			return PROFILE_ASH
		"appalachian_ridge", "prairie_wind", "piedmont_skyline", "california_coast", "florida_bay":
			return PROFILE_POLLEN

	var key := target_hub_id.to_lower()
	if key.contains("bayou") or key.contains("swamp") or key.contains("louisiana") or key.contains("everglades"):
		return PROFILE_BAYOU
	if key.contains("desert") or key.contains("canyon") or key.contains("phoenix") or key.contains("vegas") or key.contains("texas"):
		return PROFILE_DESERT
	if key.contains("snow") or key.contains("rockies") or key.contains("alaska") or key.contains("denver") or key.contains("lakes"):
		return PROFILE_MOUNTAIN
	if key.contains("seattle") or key.contains("pacific") or key.contains("rain") or key.contains("maine") or key.contains("boston"):
		return PROFILE_RAIN
	if key.contains("hawaii") or key.contains("caldera") or key.contains("nyc"):
		return PROFILE_ASH
	return PROFILE_POLLEN


func _build_atmosphere() -> void:
	_clear_emitters()
	_spawn_weather_emitters()
	_setup_rim_light()
	_apply_environment_settings()
	_update_sun_and_sky(time_of_day)
	_follow_player_position()
	_configured = true


func _clear_emitters() -> void:
	for em in _particle_emitters:
		if is_instance_valid(em):
			em.queue_free()
	_particle_emitters.clear()
	_emitter_base_amounts.clear()
	if _rim_light != null and is_instance_valid(_rim_light):
		_rim_light.queue_free()
		_rim_light = null


func _spawn_weather_emitters() -> void:
	match _weather_profile:
		PROFILE_BAYOU:
			_add_particle_emitter(
				"BayouFireflies",
				120,
				5.2,
				Vector3(0.0, 2.6, 0.0),
				Vector3(26.0, 5.5, 26.0),
				Vector3(0.15, 0.12, 0.10),
				0.35, 1.15,
				Color(1.0, 0.86, 0.34, 0.92),
				Vector2(0.14, 0.14),
				true,
				false,
				false
			)
			_add_particle_emitter(
				"BayouMistRibbons",
				28,
				8.5,
				Vector3(0.0, 1.1, 0.0),
				Vector3(30.0, 1.2, 30.0),
				Vector3(0.28, 0.02, 0.14),
				0.20, 0.55,
				Color(0.76, 0.86, 0.72, 0.14),
				Vector2(8.5, 2.2),
				false,
				true,
				false
			)
		PROFILE_DESERT:
			_add_particle_emitter(
				"DesertSandDust",
				180,
				4.2,
				Vector3(0.0, 2.6, 0.0),
				Vector3(28.0, 6.0, 28.0),
				Vector3(3.8, -0.28, 1.2),
				1.8, 3.6,
				Color(0.95, 0.76, 0.48, 0.58),
				Vector2(0.12, 0.12),
				false,
				false,
				false
			)
			_add_particle_emitter(
				"DesertGoldenHaze",
				24,
				7.5,
				Vector3(0.0, 2.0, 0.0),
				Vector3(34.0, 2.4, 34.0),
				Vector3(1.4, 0.02, 0.45),
				0.6, 1.2,
				Color(0.98, 0.74, 0.42, 0.11),
				Vector2(10.0, 2.8),
				false,
				true,
				false
			)
		PROFILE_MOUNTAIN:
			_add_particle_emitter(
				"MountainSnowflakes",
				220,
				6.5,
				Vector3(0.0, 11.0, 0.0),
				Vector3(28.0, 5.5, 28.0),
				Vector3(0.65, -1.75, 0.35),
				0.25, 0.90,
				Color(0.92, 0.96, 1.0, 0.90),
				Vector2(0.16, 0.16),
				false,
				false,
				false
			)
		PROFILE_RAIN:
			_add_particle_emitter(
				"CoastalRainStreaks",
				260,
				1.35,
				Vector3(0.0, 14.0, 0.0),
				Vector3(26.0, 4.0, 26.0),
				Vector3(1.2, -18.0, 0.6),
				0.5, 1.4,
				Color(0.74, 0.84, 0.94, 0.48),
				Vector2(0.04, 0.95),
				false,
				true,
				true
			)
		PROFILE_ASH:
			_add_particle_emitter(
				"VolcanicAshMotes",
				120,
				5.8,
				Vector3(0.0, 3.8, 0.0),
				Vector3(26.0, 6.0, 26.0),
				Vector3(0.75, 0.32, 0.30),
				0.30, 0.85,
				Color(0.92, 0.62, 0.38, 0.72),
				Vector2(0.11, 0.11),
				true,
				false,
				false
			)
		_:
			_add_particle_emitter(
				"AtmosphericPollenMotes",
				110,
				6.2,
				Vector3(0.0, 3.4, 0.0),
				Vector3(26.0, 5.5, 26.0),
				Vector3(0.45, 0.08, 0.22),
				0.18, 0.65,
				Color(1.0, 0.94, 0.70, 0.62),
				Vector2(0.10, 0.10),
				true,
				false,
				false
			)


func _add_particle_emitter(
	emitter_name: String,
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
	y_billboard: bool,
	align_velocity: bool
) -> GPUParticles3D:
	var em := GPUParticles3D.new()
	em.name = emitter_name
	em.position = local_offset
	em.amount = _scaled_particle_count(base_amount)
	em.lifetime = lifetime
	em.preprocess = minf(lifetime * 0.5, 2.5)
	em.local_coords = false
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	em.visibility_aabb = AABB(Vector3(-42.0, -24.0, -42.0), Vector3(84.0, 48.0, 84.0))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = box_extents
	pmat.gravity = gravity
	pmat.initial_velocity_min = speed_min
	pmat.initial_velocity_max = speed_max
	pmat.direction = gravity.normalized() if gravity.length_squared() > 0.001 else Vector3.UP
	pmat.spread = 38.0 if not align_velocity else 8.0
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
	if align_velocity:
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	elif y_billboard:
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	else:
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.billboard_keep_scale = true
	quad.material = smat
	em.draw_pass_1 = quad

	add_child(em)
	_particle_emitters.append(em)
	_emitter_base_amounts.append(base_amount)
	return em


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


func _setup_rim_light() -> void:
	if not _use_cool_rim:
		return
	_rim_light = DirectionalLight3D.new()
	_rim_light.name = "CoolRimLight"
	_rim_light.light_color = Color(0.56, 0.80, 1.0)
	_rim_light.light_energy = 0.36
	_rim_light.shadow_enabled = false
	_rim_light.rotation_degrees = Vector3(-18.0, _base_azimuth_deg + 165.0, 0.0)
	_rim_light.visible = _is_high_quality
	add_child(_rim_light)


func _scaled_particle_count(base_amount: int) -> int:
	if _is_high_quality:
		return base_amount
	return maxi(int(round(float(base_amount) * 0.5)), 4)


func _apply_environment_settings() -> void:
	for i in range(_particle_emitters.size()):
		var em := _particle_emitters[i]
		if is_instance_valid(em):
			em.amount = _scaled_particle_count(_emitter_base_amounts[i])
	if _rim_light != null and is_instance_valid(_rim_light):
		_rim_light.visible = _is_high_quality

	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var env := _world_env.environment
		env.background_mode = Environment.BG_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 1.08
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 1.15
		env.ssao_radius = 0.85
		env.ssao_intensity = 0.95
		env.ssao_power = 1.2
		env.glow_intensity = 0.58
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.10
		env.fog_enabled = true
		env.fog_density = _base_fog_density
		env.fog_aerial_perspective = 0.45
		env.fog_sun_scatter = 0.34
		env.fog_sky_affect = 0.0
		env.volumetric_fog_density = _base_volumetric_density
		env.volumetric_fog_anisotropy = _base_volumetric_anisotropy
		env.volumetric_fog_sky_affect = 0.0

		var skybox_key := _resolve_skybox_key()
		var sky_tex: Texture2D = UIArtCatalog.get_skybox(skybox_key) if not skybox_key.is_empty() else null
		if sky_tex != null:
			var pano_sky := Sky.new()
			pano_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			_panorama_sky_mat = PanoramaSkyMaterial.new()
			_panorama_sky_mat.panorama = sky_tex
			pano_sky.sky_material = _panorama_sky_mat
			env.sky = pano_sky
			_sky_mat = null
			_using_panorama_sky = true
			_active_skybox_key = skybox_key
		else:
			_using_panorama_sky = false
			_panorama_sky_mat = null
			_active_skybox_key = ""
			if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
				env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_sky_mat = env.sky.sky_material as ProceduralSkyMaterial
			else:
				var sky := Sky.new()
				sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_sky_mat = ProceduralSkyMaterial.new()
				_sky_mat.sun_angle_max = 28.0
				_sky_mat.sun_curve = 0.12
				sky.sky_material = _sky_mat
				env.sky = sky

	if _sun != null and is_instance_valid(_sun):
		_sun.directional_shadow_blend_splits = true
		_sun.shadow_blur = 1.6
		_sun.shadow_bias = 0.025

	# Let SettingsMenu's selected/auto-detected preset always win for toggles & shadows
	if is_inside_tree() and get_tree() != null:
		var sm := get_tree().get_first_node_in_group("settings_menu")
		if sm != null and sm.has_method("apply_graphics_preset"):
			sm.call("apply_graphics_preset")


func _process(delta: float) -> void:
	_preset_check_accum += delta
	if _preset_check_accum >= 0.4:
		_preset_check_accum = 0.0
		var current_high := CombatJuice.is_high_quality()
		if current_high != _is_high_quality:
			apply_quality_preset(current_high)

	_follow_player_position()

	if cycle_enabled:
		var dur := maxf(cycle_duration_seconds, 10.0)
		time_of_day = fposmod(time_of_day + delta / dur, 1.0)
		_update_sun_and_sky(time_of_day)


func _follow_player_position() -> void:
	if _follow_target == null or not is_instance_valid(_follow_target):
		if is_inside_tree() and get_tree() != null:
			var player := get_tree().get_first_node_in_group("player")
			if player is Node3D:
				_follow_target = player as Node3D
	if _follow_target != null and is_instance_valid(_follow_target):
		global_position = _follow_target.global_position


func _update_sun_and_sky(t: float) -> void:
	var cyc := fposmod(t, 1.0)

	# 4-phase lighting keyframes: dawn (0.0), day (0.28), golden dusk (0.62), blue twilight (0.84)
	var dawn_top := _base_sky_top.lerp(Color(0.24, 0.30, 0.56), 0.55)
	var dawn_hor := Color(0.98, 0.68, 0.46)
	var dawn_sun := Color(1.0, 0.72, 0.44)

	var day_top := _base_sky_top
	var day_hor := _base_sky_horizon
	var day_sun := _base_sun_color

	var dusk_top := _base_sky_top.lerp(Color(0.22, 0.16, 0.36), 0.68)
	var dusk_hor := Color(0.96, 0.52, 0.34)
	var dusk_sun := Color(1.0, 0.60, 0.34)

	var night_top := Color(0.08, 0.13, 0.26)
	var night_hor := Color(0.20, 0.32, 0.48)
	var night_sun := Color(0.68, 0.82, 1.0)

	var cur_top := day_top
	var cur_hor := day_hor
	var cur_sun_col := day_sun
	var elev_deg := 34.0
	var energy_mult := 1.0

	if cyc < 0.28:
		var w := smoothstep(0.0, 0.28, cyc)
		cur_top = dawn_top.lerp(day_top, w)
		cur_hor = dawn_hor.lerp(day_hor, w)
		cur_sun_col = dawn_sun.lerp(day_sun, w)
		elev_deg = lerpf(15.0, 50.0, w)
		energy_mult = lerpf(0.84, 1.04, w)
	elif cyc < 0.62:
		var w := smoothstep(0.28, 0.62, cyc)
		cur_top = day_top.lerp(dusk_top, w)
		cur_hor = day_hor.lerp(dusk_hor, w)
		cur_sun_col = day_sun.lerp(dusk_sun, w)
		elev_deg = lerpf(50.0, 17.0, w)
		energy_mult = lerpf(1.04, 0.86, w)
	elif cyc < 0.84:
		var w := smoothstep(0.62, 0.84, cyc)
		cur_top = dusk_top.lerp(night_top, w)
		cur_hor = dusk_hor.lerp(night_hor, w)
		cur_sun_col = dusk_sun.lerp(night_sun, w)
		elev_deg = lerpf(17.0, 16.0, w)
		energy_mult = lerpf(0.86, 0.64, w)
	else:
		var w := smoothstep(0.84, 1.0, cyc)
		cur_top = night_top.lerp(dawn_top, w)
		cur_hor = night_hor.lerp(dawn_hor, w)
		cur_sun_col = night_sun.lerp(dawn_sun, w)
		elev_deg = lerpf(16.0, 15.0, w)
		energy_mult = lerpf(0.64, 0.84, w)

	if _overcast_factor > 0.0:
		var overcast_tint := Color(0.54, 0.60, 0.66)
		cur_top = cur_top.lerp(overcast_tint * 0.75, _overcast_factor)
		cur_hor = cur_hor.lerp(overcast_tint, _overcast_factor * 0.8)
		cur_sun_col = cur_sun_col.lerp(Color(0.88, 0.92, 0.96), _overcast_factor * 0.7)
		energy_mult *= lerpf(1.0, 0.78, _overcast_factor)

	var night_lift := clampf((1.0 - energy_mult) / 0.36, 0.0, 1.0)
	var cur_amb := Color(0.42, 0.48, 0.58).lerp(cur_hor, 0.28)
	if _using_panorama_sky:
		match _active_skybox_key:
			"siege_red_eclipse":
				cur_sun_col = cur_sun_col.lerp(Color(1.0, 0.28, 0.16), 0.72)
				cur_amb = Color(0.36, 0.10, 0.12)
				energy_mult = maxf(energy_mult, 0.85)
			"bayou_storm":
				cur_sun_col = cur_sun_col.lerp(Color(0.62, 0.86, 0.80), 0.48)
				cur_amb = Color(0.22, 0.42, 0.38)
			"redrock_sunset":
				cur_sun_col = cur_sun_col.lerp(Color(1.0, 0.62, 0.28), 0.46)
				cur_amb = Color(0.50, 0.30, 0.22)
			"neon_twilight":
				cur_sun_col = cur_sun_col.lerp(Color(0.46, 0.88, 1.0), 0.48)
				cur_amb = Color(0.32, 0.24, 0.50)

	var yaw_deg := _base_azimuth_deg + sin(cyc * TAU) * 32.0
	if _sun != null and is_instance_valid(_sun):
		_sun.rotation_degrees = Vector3(-elev_deg, yaw_deg, 0.0)
		_sun.light_color = cur_sun_col
		_sun.light_energy = _base_sun_energy * energy_mult

	if _rim_light != null and is_instance_valid(_rim_light):
		_rim_light.rotation_degrees = Vector3(-18.0, yaw_deg + 165.0, 0.0)
		_rim_light.light_color = Color(0.28, 0.92, 1.0) if _active_skybox_key == "neon_twilight" else Color(0.56, 0.80, 1.0)
		_rim_light.light_energy = 0.42 * lerpf(0.75, 1.0, energy_mult)

	if _sky_mat != null:
		_sky_mat.sky_top_color = cur_top
		_sky_mat.sky_horizon_color = cur_hor
		_sky_mat.ground_horizon_color = cur_hor.darkened(0.18)
		_sky_mat.ground_bottom_color = cur_top.darkened(0.62)
		_sky_mat.sky_energy_multiplier = lerpf(0.78, 1.08, clampf(energy_mult, 0.0, 1.0))

	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var blended_fog := _base_fog_color.lerp(cur_hor, 0.45)
		_world_env.environment.ambient_light_energy = lerpf(0.95, 1.20, night_lift)
		if _using_panorama_sky:
			match _active_skybox_key:
				"siege_red_eclipse":
					blended_fog = blended_fog.lerp(Color(0.28, 0.06, 0.07), 0.70)
				"bayou_storm":
					blended_fog = blended_fog.lerp(Color(0.22, 0.38, 0.34), 0.52)
				"redrock_sunset":
					blended_fog = blended_fog.lerp(Color(0.80, 0.44, 0.28), 0.45)
				"neon_twilight":
					blended_fog = blended_fog.lerp(Color(0.14, 0.12, 0.28), 0.50)
			_world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_world_env.environment.ambient_light_color = cur_amb
		else:
			_world_env.environment.ambient_light_energy = lerpf(0.95, 1.28, night_lift)
		_world_env.environment.fog_sky_affect = 0.0
		_world_env.environment.volumetric_fog_sky_affect = 0.0
		_world_env.environment.fog_light_color = blended_fog
		_world_env.environment.volumetric_fog_albedo = blended_fog.lerp(cur_sun_col, 0.22)


func set_quality_preset(preset: String) -> void:
	CombatJuice.set_quality_preset(preset)
	apply_quality_preset(CombatJuice.is_high_quality())


func apply_quality_preset(is_high: bool) -> void:
	_is_high_quality = is_high
	_apply_environment_settings()
	_update_sun_and_sky(time_of_day)


func set_time_of_day(t: float) -> void:
	time_of_day = fposmod(t, 1.0)
	_update_sun_and_sky(time_of_day)


func set_siege_mood(enabled: bool) -> void:
	if _siege_override == enabled:
		return
	_siege_override = enabled
	_apply_environment_settings()
	_update_sun_and_sky(time_of_day)


func _resolve_skybox_key() -> String:
	var h := hub_id.to_lower()
	var f := terrain_family.to_lower()
	if _siege_override or "siege" in h or "siege" in f or "hive_spire" in h or "boss" in h:
		return "siege_red_eclipse"
	match _weather_profile:
		PROFILE_DESERT:
			return "redrock_sunset"
		PROFILE_BAYOU, PROFILE_RAIN:
			return "bayou_storm"
		PROFILE_ASH:
			return "neon_twilight"
		_:
			if (time_of_day >= 0.60 or time_of_day < 0.12) and ("nyc" in h or "metro" in f or "coast" in f):
				return "neon_twilight"
			return ""


func get_weather_profile() -> String:
	return _weather_profile


func get_active_particle_count() -> int:
	var total := 0
	for em in _particle_emitters:
		if is_instance_valid(em):
			total += em.amount
	return total
