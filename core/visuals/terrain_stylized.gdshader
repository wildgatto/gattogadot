shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_peak_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_peak_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_peak_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 low_color : source_color = vec4(0.24, 0.36, 0.20, 1.0);
uniform vec4 mid_color : source_color = vec4(0.36, 0.44, 0.26, 1.0);
uniform vec4 high_color : source_color = vec4(0.46, 0.44, 0.40, 1.0);
uniform vec4 peak_color : source_color = vec4(0.90, 0.94, 0.98, 1.0);
uniform vec4 rock_color : source_color = vec4(0.34, 0.32, 0.30, 1.0);
uniform vec4 basin_color : source_color = vec4(0.16, 0.14, 0.11, 1.0);

uniform float max_height = 18.0;
uniform float water_level = -2.0;
uniform float has_water_plane = 0.0;
uniform float peak_snow_strength = 0.35;
uniform float near_uv_scale = 0.125;
uniform float far_uv_scale = 0.023;
uniform float normal_strength = 0.95;
uniform float cliff_normal_strength = 1.45;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

vec2 rotate_uv(vec2 uv, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(uv.x * c - uv.y * s, uv.x * s + uv.y * c);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 2; i++) {
		v += amp * value_noise(p);
		p = rotate_uv(p * 2.03, 0.52) + vec2(17.1, 31.7);
		amp *= 0.45;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	// Slope: 0 = flat, ~0.094 = 25 deg, 1 = vertical cliff
	float slope = clamp(1.0 - wn.y, 0.0, 1.0);

	// Dual-scale anti-tiling UV coordinates (near detail + rotated far macro)
	vec2 uv_near = v_world_pos.xz * near_uv_scale;
	vec2 uv_far = rotate_uv(v_world_pos.xz * far_uv_scale, 0.46) + vec2(0.37, 0.71);

	float moisture = fbm2(v_world_pos.xz * 0.018 + vec2(11.3, -7.9));
	float detail_var = fract(moisture * 1.73 + 0.27);

	// Sample ground 2K PBR maps (near + rotated far anti-tile blend)
	vec3 alb_near = texture(tex_albedo, uv_near).rgb;
	vec3 alb_far = texture(tex_albedo, uv_far).rgb;
	vec3 tex_alb = mix(alb_near, alb_far, mix(0.32, 0.50, detail_var));

	vec3 n_near = texture(tex_normal, uv_near).rgb;
	vec3 n_far_raw = texture(tex_normal, uv_far).rgb;
	// Counter-rotate tangent-space XY for the rotated far sample so normal direction stays world-consistent
	vec2 nf_xy = rotate_uv(n_far_raw.xy * 2.0 - 1.0, -0.46) * 0.5 + 0.5;
	vec3 n_far = vec3(nf_xy, n_far_raw.z);
	vec3 tex_nor = mix(n_near, n_far, 0.36);

	float r_near = texture(tex_rough, uv_near).r;
	float r_far = texture(tex_rough, uv_far).r;
	float tex_r = mix(r_near, r_far, 0.38);

	// Triplanar-style cliff projection only when slope > 0.12 (saves 6 anisotropic fetches on flat ground)
	vec3 side_alb = tex_alb;
	vec3 side_nor = tex_nor;
	float side_r = tex_r;
	if (slope > 0.12) {
		vec2 uv_side_x = v_world_pos.zy * near_uv_scale * 0.75;
		vec2 uv_side_z = v_world_pos.xy * near_uv_scale * 0.75;
		vec3 tri_weights = abs(wn);
		float side_blend = tri_weights.x / max(tri_weights.x + tri_weights.z, 0.001);
		side_alb = mix(texture(tex_albedo, uv_side_z).rgb, texture(tex_albedo, uv_side_x).rgb, side_blend);
		side_nor = mix(texture(tex_normal, uv_side_z).rgb, texture(tex_normal, uv_side_x).rgb, side_blend);
		side_r = mix(texture(tex_rough, uv_side_z).r, texture(tex_rough, uv_side_x).r, side_blend);
	}
	float strata = sin(v_world_pos.y * 2.4 + detail_var * 3.5) * 0.5 + 0.5;

	// Layer 1: Vibrant biome-tuned flat ground with moisture modulation
	float h_norm = clamp((v_world_pos.y - min(water_level, -1.0)) / max(max_height + 2.0, 4.0), 0.0, 1.0);
	vec3 ground_tint;
	if (h_norm < 0.38) {
		ground_tint = mix(low_color.rgb, mid_color.rgb, h_norm / 0.38);
	} else {
		ground_tint = mix(mid_color.rgb, high_color.rgb, (h_norm - 0.38) / 0.62);
	}
	ground_tint *= mix(0.92, 1.16, moisture);
	vec3 flat_col = ground_tint * mix(vec3(1.0), tex_alb * 1.48, 0.54);

	// Layer 3A: Low basins / damp mud & shoreline pebbles
	float near_water = 1.0 - smoothstep(water_level - 0.3, water_level + 2.2, v_world_pos.y);
	float basin_depression = (1.0 - smoothstep(0.0, 0.24, h_norm)) * smoothstep(0.42, 0.75, moisture);
	float basin_mask = clamp(max(near_water * (0.45 + 0.55 * has_water_plane), basin_depression * 0.85), 0.0, 1.0);
	vec3 mud_col = basin_color.rgb * mix(vec3(0.88), tex_alb * 1.30, 0.48);
	vec3 layer_ground = mix(flat_col, mud_col, basin_mask * (1.0 - smoothstep(0.12, 0.32, slope)));

	// Layer 2: Steep slopes (>25 deg: 1 - cos(25) ~= 0.094) -> stratified cliff rock
	float rock_mask = smoothstep(0.12, 0.26, slope + (detail_var - 0.5) * 0.04);
	vec3 strata_rock = rock_color.rgb * mix(0.84, 1.20, strata) * mix(vec3(1.0), side_alb * 1.42, 0.64);
	vec3 col = mix(layer_ground, strata_rock, rock_mask);

	// Layer 3B: High-peak snow/granite caps (alpine states or high peaks)
	vec3 peak_alb = mix(texture(tex_peak_albedo, uv_near * 1.1).rgb, texture(tex_peak_albedo, uv_far).rgb, 0.4);
	vec3 peak_nor = mix(texture(tex_peak_normal, uv_near * 1.1).rgb, texture(tex_peak_normal, uv_far).rgb, 0.35);
	float peak_r = texture(tex_peak_rough, uv_near * 1.1).r;
	float peak_height_mask = smoothstep(0.56, 0.84, h_norm + (moisture - 0.5) * 0.14);
	float peak_flat_mask = smoothstep(0.32, 0.10, slope);
	float peak_mask = clamp(peak_height_mask * peak_flat_mask * peak_snow_strength, 0.0, 1.0);
	vec3 snow_col = peak_color.rgb * mix(vec3(0.92), peak_alb * 1.12, 0.55);

	ALBEDO = mix(col, snow_col, peak_mask);

	// Normal map blending across ground, cliff triplanar, and peak cap
	vec3 base_nor = mix(tex_nor, side_nor, rock_mask * 0.85);
	NORMAL_MAP = mix(base_nor, peak_nor, peak_mask * 0.8);
	NORMAL_MAP_DEPTH = mix(mix(normal_strength, cliff_normal_strength, rock_mask), normal_strength * 0.65, peak_mask);

	// Roughness: wet basins are darker/glossier, cliffs & soil matte, snow moderately crisp
	float ground_r = clamp(tex_r * 0.88 + 0.16, 0.58, 0.96);
	float cliff_r = clamp(side_r * 0.86 + 0.18, 0.64, 0.96);
	float wet_r = mix(ground_r, 0.30, basin_mask * 0.85);
	float final_r = mix(wet_r, cliff_r, rock_mask);
	ROUGHNESS = mix(final_r, clamp(peak_r * 0.75 + 0.22, 0.45, 0.88), peak_mask);
	METALLIC = 0.02;
	AO = clamp(mix(0.74, 1.0, detail_var) * mix(1.0, 0.78, rock_mask * 0.5), 0.55, 1.0);
}
