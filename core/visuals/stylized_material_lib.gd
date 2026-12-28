class_name StylizedMaterialLib
extends RefCounted

## Reusable stylized PBR + comic ink-outline material library for GattoGadot.
## Combines procedural NoiseTexture2D (FastNoiseLite) maps, crisp ImageTexture
## industrial graphics, existing campaign terrain textures when available,
## urban_facade.gdshader for background architecture, and inverted-hull
## next_pass ink outlines (hull_ink_outline.gdshader).

const HULL_OUTLINE_SHADER: Shader = preload("res://core/visuals/hull_ink_outline.gdshader")
const URBAN_FACADE_SHADER: Shader = preload("res://core/visuals/urban_facade.gdshader")

const TERRAIN_DIFF_PATH: String = "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_diff_2k.jpg"
const TERRAIN_NORM_PATH: String = "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_nor_gl_2k.jpg"
const TERRAIN_ROUGH_PATH: String = "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_rough_2k.jpg"

const TEX_ASPHALT_ROAD_PATH: String = "res://packs/base_campaign/assets/textures/tex_asphalt_road.jpg"
const TEX_SIDEWALK_CONCRETE_PATH: String = "res://packs/base_campaign/assets/textures/tex_sidewalk_concrete.jpg"
const TEX_DESERT_REDROCK_PATH: String = "res://packs/base_campaign/assets/textures/tex_desert_redrock.jpg"
const TEX_GRASS_HEARTLAND_PATH: String = "res://packs/base_campaign/assets/textures/tex_grass_heartland.jpg"
const TEX_SNOW_TUNDRA_PATH: String = "res://packs/base_campaign/assets/textures/tex_snow_tundra.jpg"
const TEX_BAYOU_MUD_PATH: String = "res://packs/base_campaign/assets/textures/tex_bayou_mud.jpg"
const TEX_METAL_SCRAP_WALL_PATH: String = "res://packs/base_campaign/assets/textures/tex_metal_scrap_wall.jpg"
const TEX_MEGACORP_GLASS_FACADE_PATH: String = "res://packs/base_campaign/assets/textures/tex_megacorp_glass_facade.jpg"

const DEFAULT_INK_COLOR := Color(0.03, 0.035, 0.06, 1.0)
const CEL_SHADER: Shader = preload("res://core/visuals/cel_material.gdshader")

## Cel-shaded look tuning (GattoGadot original).
## Hard-stepped toon bands; 4 crisp bands beat the shader default of 3 and kill
## muddy midtones without aliasing into noise.
const TOON_BAND_STEPS: int = 4
## Half-width of each band transition in ramp space; tiny = crisp cel steps.
const TOON_RAMP_FEATHER: float = 0.012
## Cool-blue tint applied to shadowed/unlit areas (cel shader shadow_tint).
const COOL_SHADOW_TINT := Color(0.16, 0.20, 0.34, 1.0)
## Warm bias multiplied into cel albedos so lit bands lean warm.
const WARM_HIGHLIGHT_TINT := Color(1.0, 0.97, 0.90, 1.0)
## Cleaner rim: slightly stronger and tighter than the shader default so the rim
## reads on bright surfaces without washing them out.
const RIM_COLOR := Color(0.40, 0.86, 1.0, 1.0)
const RIM_STRENGTH := 0.55
const RIM_THRESHOLD := 0.62
## Emissive energies above this knee are soft-compressed to stay tonemap-safe
## instead of clipping every channel to white.
const EMISSIVE_KNEE: float = 2.4
const EMISSIVE_KNEE_EXP: float = 0.72

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func is_high_quality() -> bool:
	return CombatJuice.is_high_quality()


## Soft-knee compression for HDR emissive energy: anything above EMISSIVE_KNEE is
## squashed so bright accents pop without blowing out through the tonemapper.
static func tonemap_safe_energy(energy: float) -> float:
	if energy <= EMISSIVE_KNEE:
		return energy
	return EMISSIVE_KNEE + pow(energy - EMISSIVE_KNEE, EMISSIVE_KNEE_EXP)


## Hard-stepped toon ramp: flat bands with near-instant transitions, so cel
## shading reads crisp instead of drifting through muddy midtones.
static func build_toon_ramp(
	color_a: Color,
	color_b: Color,
	steps: int = TOON_BAND_STEPS,
	feather: float = TOON_RAMP_FEATHER
) -> Gradient:
	var ramp := Gradient.new()
	var band := maxi(steps, 2)
	var span := float(maxi(band - 1, 1))
	var f := clampf(feather, 0.0005, 0.4 / float(band))
	var cols := PackedColorArray()
	var offs := PackedFloat32Array()
	cols.append(color_a)
	offs.append(0.0)
	for i in range(1, band):
		var t := float(i) / float(band)
		cols.append(color_a.lerp(color_b, float(i - 1) / span))
		offs.append(t - f)
		cols.append(color_a.lerp(color_b, float(i) / span))
		offs.append(t + f)
	cols.append(color_b)
	offs.append(1.0)
	ramp.colors = cols
	ramp.offsets = offs
	return ramp


## Low-magnitude temperature offset for albedos: darker tints lean cool (shadow
## side) while brighter tints lean warm (highlight side), giving the scene a
## cel-shaded cool-shadow / warm-highlight cast without per-light shader work.
static func cel_tint(color: Color) -> Color:
	var lum := color.get_luminance()
	if lum < 0.35:
		var cool := 1.0 - lum / 0.35
		return Color(
			clampf(color.r * (1.0 - 0.10 * cool), 0.0, 1.0),
			color.g,
			clampf(color.b * (1.0 + 0.16 * cool), 0.0, 1.0),
			color.a)
	if lum > 0.6:
		var warm := (lum - 0.6) / 0.4
		return Color(color.r, color.g, clampf(color.b * (1.0 - 0.12 * warm), 0.0, 1.0), color.a)
	return color


## Tuned cel-shaded ShaderMaterial (cel_material.gdshader): crisp toon bands,
## cool shadow tint, warm highlight bias, tonemap-safe emissive and a cleaner rim.
static func make_cel_toon_material(
	albedo: Color = Color(0.8, 0.82, 0.88),
	rim: Color = RIM_COLOR,
	emission: Color = Color(0.0, 0.0, 0.0),
	emission_energy: float = 0.0,
	band_steps: int = TOON_BAND_STEPS
) -> ShaderMaterial:
	var key := "cel_toon_%s_%s_%s_%s_%.2f_%d" % [
		albedo.to_html(false),
		rim.to_html(false),
		emission.to_html(false),
		CEL_SHADER.resource_path,
		emission_energy,
		band_steps]
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = CEL_SHADER
	var warm := albedo * WARM_HIGHLIGHT_TINT
	mat.set_shader_parameter("albedo_color", Color(
		clampf(warm.r, 0.0, 1.0),
		clampf(warm.g, 0.0, 1.0),
		clampf(warm.b, 0.0, 1.0),
		warm.a))
	mat.set_shader_parameter("shadow_tint", COOL_SHADOW_TINT)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("rim_strength", RIM_STRENGTH)
	mat.set_shader_parameter("rim_threshold", RIM_THRESHOLD)
	mat.set_shader_parameter("band_steps", float(clampi(band_steps, 2, 5)))
	mat.set_shader_parameter("emission_color", emission)
	mat.set_shader_parameter("emission_energy", clampf(tonemap_safe_energy(emission_energy), 0.0, 8.0))
	mat.set_shader_parameter("metallic_amount", 0.15)
	mat.set_shader_parameter("roughness_amount", 0.55)
	_mat_cache[key] = mat
	return mat


static func clear_caches() -> void:
	_tex_cache.clear()
	_mat_cache.clear()


## Attaches the per-object inverted-hull ink outline shader as next_pass.
## Note: core/visuals/ink_outline.gdshader is a full-screen post-process camera pass
## and cannot be placed directly on 3D mesh next_pass; hull_ink_outline.gdshader
## provides crisp per-mesh comic edges without breaking screen-space rendering.
static func apply_ink_outline(
	mat: BaseMaterial3D,
	thickness: float = 0.018,
	outline_color: Color = DEFAULT_INK_COLOR
) -> BaseMaterial3D:
	if mat == null or HULL_OUTLINE_SHADER == null:
		return mat
	var outline_key := "hull_outline_%s_%.4f" % [outline_color.to_html(false), thickness]
	var outline: ShaderMaterial
	if _mat_cache.has(outline_key):
		outline = _mat_cache[outline_key] as ShaderMaterial
	else:
		outline = ShaderMaterial.new()
		outline.shader = HULL_OUTLINE_SHADER
		outline.set_shader_parameter("outline_color", outline_color)
		outline.set_shader_parameter("outline_thickness", thickness)
		outline.set_shader_parameter("distance_scale", 0.0012)
		outline.set_shader_parameter("max_extrusion", maxf(0.03, thickness * 2.8))
		_mat_cache[outline_key] = outline
	mat.next_pass = outline
	return mat


## Builds a procedural NoiseTexture2D backed by FastNoiseLite (cached by key).
static func get_noise_texture(
	cache_key: String,
	size: int,
	frequency: float,
	seed_val: int,
	as_normal: bool = false,
	bump_strength: float = 4.0,
	noise_type: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
	fractal_octaves: int = 4,
	color_a: Color = Color(0.2, 0.2, 0.2),
	color_b: Color = Color(0.8, 0.8, 0.8)
) -> NoiseTexture2D:
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key] as NoiseTexture2D
	var noise := FastNoiseLite.new()
	noise.noise_type = noise_type
	noise.frequency = frequency
	noise.seed = seed_val
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = fractal_octaves

	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.seamless_blend_skirt = 0.12
	tex.noise = noise
	tex.as_normal_map = as_normal
	if as_normal:
		tex.bump_strength = bump_strength
	else:
		tex.color_ramp = build_toon_ramp(color_a, color_b)
	_tex_cache[cache_key] = tex
	return tex


## Generates a crisp diagonal industrial hazard-stripe ImageTexture with subtle wear.
static func get_hazard_stripe_texture(
	color_a: Color = Color(0.95, 0.68, 0.12),
	color_b: Color = Color(0.08, 0.09, 0.11),
	size: int = 256,
	stripes: int = 4
) -> ImageTexture:
	var key := "hazard_%s_%s_%d_%d" % [color_a.to_html(false), color_b.to_html(false), size, stripes]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var wear := FastNoiseLite.new()
	wear.seed = 9012
	wear.frequency = 0.06
	wear.fractal_octaves = 3
	var period := float(size) / float(maxi(1, stripes))
	for y in range(size):
		for x in range(size):
			var diag := fposmod(float(x + y), period) / period
			var base := color_a if diag < 0.5 else color_b
			var n := clampf(wear.get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			# Subtle scuffing / grime darkening
			var dirt := lerpf(0.76, 1.04, n)
			# Thin border grime along top/bottom edge
			var edge_v := minf(float(y) / float(size), float(size - 1 - y) / float(size))
			if edge_v < 0.08:
				dirt *= lerpf(0.62, 1.0, edge_v / 0.08)
			img.set_pixel(x, y, Color(
				clampf(base.r * dirt, 0.0, 1.0),
				clampf(base.g * dirt, 0.0, 1.0),
				clampf(base.b * dirt, 0.0, 1.0),
				1.0
			))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


## Generates a crisp tiled industrial concrete bay floor with expansion joints & oil scuffs.
static func get_garage_floor_texture(size: int = 512) -> ImageTexture:
	var key := "garage_floor_%d" % size
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var fine := FastNoiseLite.new()
	fine.seed = 1337
	fine.frequency = 0.045
	fine.fractal_octaves = 4
	var stains := FastNoiseLite.new()
	stains.seed = 4242
	stains.frequency = 0.014
	stains.fractal_octaves = 3
	var tile_sz := size / 4
	for y in range(size):
		for x in range(size):
			var n_f := fine.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n_s := stains.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var val := lerpf(0.14, 0.25, n_f)
			# Oil stain pools
			if n_s > 0.66:
				val *= lerpf(1.0, 0.52, clampf((n_s - 0.66) / 0.22, 0.0, 1.0))
			# Crisp expansion joints
			var lx := x % tile_sz
			var ly := y % tile_sz
			var is_seam := (lx < 3 or ly < 3)
			var is_bevel := (not is_seam and (lx < 5 or ly < 5 or lx > tile_sz - 3 or ly > tile_sz - 3))
			if is_seam:
				val *= 0.38
			elif is_bevel:
				val *= 1.18
			# Subtle corner tile variation
			var tid := int(x / tile_sz) * 7 + int(y / tile_sz) * 13
			var tint_shift := float((tid % 5) - 2) * 0.012
			var r := clampf(val + tint_shift + 0.004, 0.0, 1.0)
			var g := clampf(val + tint_shift + 0.010, 0.0, 1.0)
			var b := clampf(val + tint_shift + 0.022, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


## Generates a high-contrast sci-fi colosseum deck plate texture with seams & corner bolts.
static func get_arena_panel_texture(size: int = 512) -> ImageTexture:
	var key := "arena_panel_%d" % size
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var grit := FastNoiseLite.new()
	grit.seed = 7771
	grit.frequency = 0.05
	grit.fractal_octaves = 3
	var tile := size / 4
	for y in range(size):
		for x in range(size):
			var lx := x % tile
			var ly := y % tile
			var n := grit.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var base := lerpf(0.09, 0.16, n)
			# Subtle recessed inner bevel panel
			var d_edge := mini(mini(lx, tile - 1 - lx), mini(ly, tile - 1 - ly))
			if d_edge < 3:
				base *= 0.32
			elif d_edge < 6:
				base *= 1.32
			elif d_edge > 14 and d_edge < 17:
				base *= 0.58
			# Corner rivets
			for rx in [10, tile - 11]:
				for ry in [10, tile - 11]:
					if (lx - rx) * (lx - rx) + (ly - ry) * (ly - ry) <= 5:
						base = 0.34
			# Diagonal tech tread inside alternate tiles
			var alt := ((int(x / tile) + int(y / tile)) % 2) == 0
			if alt and d_edge >= 20 and ((lx + ly) % 16) < 2:
				base *= 1.18
			img.set_pixel(x, y, Color(base * 0.88, base * 0.98, base * 1.18, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


## Generates a vertical corrugated metal rib albedo + normal pair for industrial walls.
static func get_corrugated_normal_texture(size: int = 256, ribs: int = 16) -> ImageTexture:
	var key := "corrugated_norm_%d_%d" % [size, ribs]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var grit := FastNoiseLite.new()
	grit.seed = 2025
	grit.frequency = 0.14
	grit.fractal_octaves = 2
	for y in range(size):
		for x in range(size):
			var u := float(x) / float(size)
			var wave := sin(u * TAU * float(ribs))
			var nx := cos(u * TAU * float(ribs)) * 0.55
			var ny := grit.get_noise_2d(float(x), float(y)) * 0.08
			var nz := sqrt(maxf(0.05, 1.0 - nx * nx - ny * ny))
			# Map [-1, 1] -> [0, 1]
			var r := clampf(nx * 0.5 + 0.5 + wave * 0.02, 0.0, 1.0)
			var g := clampf(ny * 0.5 + 0.5, 0.0, 1.0)
			var b := clampf(nz * 0.5 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


## Generates a high-contrast ballistic target silhouette texture.
static func get_target_silhouette_texture(accent: Color, size: int = 256) -> ImageTexture:
	var key := "target_sil_%s_%d" % [accent.to_html(false), size]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var cx := float(size) * 0.5
	var cy := float(size) * 0.44
	for y in range(size):
		for x in range(size):
			var fx := float(x)
			var fy := float(y)
			var col := Color(0.08, 0.09, 0.12, 1.0)
			# Subtle grid lines
			if (x % 32 == 0 or y % 32 == 0):
				col = Color(0.14, 0.17, 0.21, 1.0)
			# Torso + head silhouette
			var in_head := Vector2(fx - cx, fy - float(size) * 0.22).length() < float(size) * 0.12
			var in_torso := absf(fx - cx) < float(size) * 0.22 and fy > float(size) * 0.34 and fy < float(size) * 0.88
			if in_head or in_torso:
				col = Color(0.18, 0.20, 0.24, 1.0)
			# Concentric bullseye rings
			var dist := Vector2(fx - cx, fy - cy).length() / (float(size) * 0.28)
			if dist < 1.0:
				var ring := int(dist * 4.0)
				if ring == 0:
					col = accent
				elif ring == 1:
					col = Color(0.95, 0.96, 0.98, 1.0)
				elif ring == 2:
					col = accent.darkened(0.25)
				else:
					col = Color(0.92, 0.94, 0.96, 1.0)
			# Crisp outer frame border
			if x < 6 or x >= size - 6 or y < 6 or y >= size - 6:
				col = accent.darkened(0.15)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


## Weathered concrete material using procedural NoiseTexture2D (+ optional campaign terrain normal/rough).
static func make_concrete_material(
	tint: Color = Color(0.20, 0.22, 0.25),
	uv_scale: Vector3 = Vector3(4.0, 4.0, 1.0),
	use_floor_grid: bool = false,
	add_outline: bool = false,
	outline_thickness: float = 0.016
) -> StandardMaterial3D:
	var key := "concrete_%s_%s_%s_%s_%.3f" % [tint.to_html(false), str(uv_scale), str(use_floor_grid), str(add_outline), outline_thickness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cel_tint(tint) if not use_floor_grid else Color(1.0, 1.0, 1.0).lerp(cel_tint(tint), 0.35)
	mat.roughness = 0.84
	mat.metallic = 0.10
	mat.uv1_scale = uv_scale
	if use_floor_grid:
		mat.albedo_texture = get_garage_floor_texture(512)
	elif ResourceLoader.exists(TEX_SIDEWALK_CONCRETE_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_SIDEWALK_CONCRETE_PATH) as Texture2D
		mat.albedo_color = cel_tint(tint.lightened(0.55))
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	elif ResourceLoader.exists(TERRAIN_DIFF_PATH):
		mat.albedo_texture = ResourceLoader.load(TERRAIN_DIFF_PATH) as Texture2D
		mat.albedo_color = cel_tint(tint.lightened(0.45))
	else:
		mat.albedo_texture = get_noise_texture("conc_alb", 256, 0.04, 101, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4, Color(0.55, 0.56, 0.58), Color(0.95, 0.96, 0.98))

	if ResourceLoader.exists(TERRAIN_NORM_PATH):
		mat.normal_enabled = true
		mat.normal_texture = ResourceLoader.load(TERRAIN_NORM_PATH) as Texture2D
		mat.normal_scale = 0.55
	else:
		mat.normal_enabled = true
		mat.normal_texture = get_noise_texture("conc_norm", 256, 0.055, 102, true, 3.2)

	if ResourceLoader.exists(TERRAIN_ROUGH_PATH):
		mat.roughness_texture = ResourceLoader.load(TERRAIN_ROUGH_PATH) as Texture2D
	else:
		mat.roughness_texture = get_noise_texture("conc_rough", 256, 0.045, 103, false, 1.0, FastNoiseLite.TYPE_CELLULAR, 3, Color(0.65, 0.65, 0.65), Color(0.96, 0.96, 0.96))

	if add_outline:
		apply_ink_outline(mat, outline_thickness)
	_mat_cache[key] = mat
	return mat


## Corrugated industrial metal wall material with NoiseTexture2D grime + vertical rib normals.
static func make_corrugated_metal_material(
	tint: Color = Color(0.14, 0.16, 0.21),
	uv_scale: Vector3 = Vector3(6.0, 2.0, 1.0),
	metallic: float = 0.62,
	roughness: float = 0.44,
	add_outline: bool = false,
	outline_thickness: float = 0.018
) -> StandardMaterial3D:
	var key := "corrugated_%s_%s_%.2f_%.2f_%s_%.3f" % [tint.to_html(false), str(uv_scale), metallic, roughness, str(add_outline), outline_thickness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cel_tint(tint)
	if ResourceLoader.exists(TEX_METAL_SCRAP_WALL_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_METAL_SCRAP_WALL_PATH) as Texture2D
		mat.albedo_color = cel_tint(tint.lightened(0.52))
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	else:
		mat.albedo_texture = get_noise_texture("metal_grime", 256, 0.05, 303, false, 1.0, FastNoiseLite.TYPE_PERLIN, 4, Color(0.62, 0.64, 0.68), Color(1.0, 1.0, 1.0))
	mat.normal_enabled = true
	mat.normal_texture = get_corrugated_normal_texture(256, 12)
	mat.normal_scale = 0.95
	mat.roughness_texture = get_noise_texture("metal_rough", 256, 0.06, 304, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3, Color(0.32, 0.32, 0.32), Color(0.78, 0.78, 0.78))
	mat.metallic = metallic
	mat.roughness = roughness
	if not mat.uv1_triplanar:
		mat.uv1_scale = uv_scale
	if add_outline:
		apply_ink_outline(mat, outline_thickness)
	_mat_cache[key] = mat
	return mat


## Stylized asphalt road material backed by tex_asphalt_road.jpg (with procedural fallback).
static func make_asphalt_material(
	tint: Color = Color(0.85, 0.85, 0.88),
	uv_scale: Vector3 = Vector3(0.18, 0.18, 0.18)
) -> StandardMaterial3D:
	var key := "asphalt_%s_%s" % [tint.to_html(false), str(uv_scale)]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cel_tint(tint)
	if ResourceLoader.exists(TEX_ASPHALT_ROAD_PATH):
		mat.albedo_texture = ResourceLoader.load(TEX_ASPHALT_ROAD_PATH) as Texture2D
		mat.uv1_triplanar = true
		mat.uv1_scale = uv_scale
	else:
		mat.albedo_texture = get_noise_texture("asphalt_alb", 256, 0.06, 411, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4, Color(0.14, 0.15, 0.17), Color(0.26, 0.27, 0.30))
		mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	mat.roughness = 0.88
	mat.metallic = 0.05
	_mat_cache[key] = mat
	return mat


## Stylized Megacorp glass facade material backed by tex_megacorp_glass_facade.jpg (with shader fallback).
static func make_megacorp_facade_material(
	neon_color: Color = Color(0.16, 0.88, 1.0),
	tint: Color = Color(0.88, 0.94, 1.0),
	uv_scale: Vector3 = Vector3(0.08, 0.08, 0.08)
) -> Material:
	if not ResourceLoader.exists(TEX_MEGACORP_GLASS_FACADE_PATH):
		return make_urban_facade_material(neon_color, Color(1.0, 0.68, 0.32), 10.0, 2.2)
	var key := "megacorp_facade_%s_%s_%s" % [neon_color.to_html(false), tint.to_html(false), str(uv_scale)]
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	var mat := StandardMaterial3D.new()
	var tex := ResourceLoader.load(TEX_MEGACORP_GLASS_FACADE_PATH) as Texture2D
	mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.uv1_scale = uv_scale
	mat.metallic = 0.62
	mat.roughness = 0.26
	mat.emission_enabled = true
	mat.emission = neon_color.lerp(Color(1.0, 1.0, 1.0), 0.35)
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 0.55 if is_high_quality() else 0.30
	_mat_cache[key] = mat
	return mat


## Brushed steel / dark gunmetal paneling material with procedural roughness/normal maps & ink outline.
static func make_gunmetal_material(
	tint: Color = Color(0.11, 0.13, 0.17),
	uv_scale: Vector3 = Vector3(2.0, 2.0, 1.0),
	metallic: float = 0.78,
	roughness: float = 0.34,
	use_arena_panels: bool = false,
	add_outline: bool = true,
	outline_thickness: float = 0.016
) -> StandardMaterial3D:
	var key := "gunmetal_%s_%s_%.2f_%.2f_%s_%s_%.3f" % [tint.to_html(false), str(uv_scale), metallic, roughness, str(use_arena_panels), str(add_outline), outline_thickness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cel_tint(tint) if not use_arena_panels else Color(1.0, 1.0, 1.0).lerp(cel_tint(tint), 0.35)
	if use_arena_panels:
		mat.albedo_texture = get_arena_panel_texture(512)
	else:
		mat.albedo_texture = get_noise_texture("brushed_steel", 256, 0.08, 505, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3, Color(0.66, 0.68, 0.74), Color(1.0, 1.0, 1.0))
	mat.normal_enabled = true
	mat.normal_texture = get_noise_texture("gunmetal_norm", 256, 0.09, 506, true, 1.8)
	mat.normal_scale = 0.48
	mat.roughness_texture = get_noise_texture("gunmetal_rough", 256, 0.06, 507, false, 1.0, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3, Color(0.28, 0.28, 0.28), Color(0.72, 0.72, 0.72))
	mat.metallic = metallic
	mat.roughness = roughness
	mat.uv1_scale = uv_scale
	if add_outline:
		apply_ink_outline(mat, outline_thickness)
	_mat_cache[key] = mat
	return mat


## Painted hazard metal trim material with diagonal stripes & optional ink outline.
static func make_hazard_material(
	color_a: Color = Color(0.96, 0.68, 0.12),
	color_b: Color = Color(0.08, 0.09, 0.11),
	uv_scale: Vector3 = Vector3(4.0, 1.0, 1.0),
	add_outline: bool = true,
	outline_thickness: float = 0.015
) -> StandardMaterial3D:
	var key := "hazard_%s_%s_%s_%s_%.3f" % [color_a.to_html(false), color_b.to_html(false), str(uv_scale), str(add_outline), outline_thickness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = get_hazard_stripe_texture(color_a, color_b, 256, 4)
	mat.normal_enabled = true
	mat.normal_texture = get_noise_texture("hazard_norm", 128, 0.12, 606, true, 1.4)
	mat.normal_scale = 0.35
	mat.roughness = 0.48
	mat.metallic = 0.38
	mat.uv1_scale = uv_scale
	if add_outline:
		apply_ink_outline(mat, outline_thickness)
	_mat_cache[key] = mat
	return mat


## High-contrast emissive trim/beacon/hologram material scaled for Forward Plus vs Laptop Low.
static func make_emissive_material(
	color: Color,
	energy: float = 2.4,
	transparent_alpha: float = 1.0,
	unshaded: bool = true
) -> StandardMaterial3D:
	var high_q := is_high_quality()
	var key := "emissive_%s_%.2f_%.2f_%s_%s" % [color.to_html(false), energy, transparent_alpha, str(unshaded), str(high_q)]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := color
	c.a = transparent_alpha
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = tonemap_safe_energy(energy) if high_q else tonemap_safe_energy(energy) * 0.55
	if transparent_alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = mat
	return mat


## Stylized cyberpunk building facade shader material for tall walls / towers.
static func make_urban_facade_material(
	neon_color: Color = Color(0.16, 0.88, 1.0),
	window_color: Color = Color(1.0, 0.68, 0.32),
	window_density: float = 10.0,
	emissive_strength: float = 2.2,
	concrete_color: Color = Color(0.08, 0.10, 0.14)
) -> ShaderMaterial:
	var high_q := is_high_quality()
	var key := "urban_facade_%s_%s_%.2f_%.2f_%s_%s" % [neon_color.to_html(false), window_color.to_html(false), window_density, emissive_strength, str(high_q), concrete_color.to_html(false)]
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = URBAN_FACADE_SHADER
	mat.set_shader_parameter("concrete_color", concrete_color)
	mat.set_shader_parameter("grime_color", Color(0.03, 0.035, 0.055, 1.0))
	mat.set_shader_parameter("window_color", window_color)
	mat.set_shader_parameter("neon_color", neon_color)
	mat.set_shader_parameter("window_density", window_density)
	mat.set_shader_parameter("emissive_strength", tonemap_safe_energy(emissive_strength) if high_q else tonemap_safe_energy(emissive_strength) * 0.55)
	_mat_cache[key] = mat
	return mat


## Attaches inverted-hull ink outlines onto any MeshInstance3D children that use BaseMaterial3D.
static func apply_ink_outline_recursive(
	node: Node,
	thickness: float = 0.014,
	outline_color: Color = DEFAULT_INK_COLOR
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat == null:
					continue
				if mat is BaseMaterial3D:
					var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					if dup != null:
						apply_ink_outline(dup, thickness, outline_color)
						mi.set_surface_override_material(s, dup)
	for ch in node.get_children():
		apply_ink_outline_recursive(ch, thickness, outline_color)
