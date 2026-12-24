shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 low_color : source_color = vec4(0.28, 0.46, 0.26, 1.0);
uniform vec4 mid_color : source_color = vec4(0.42, 0.50, 0.30, 1.0);
uniform vec4 high_color : source_color = vec4(0.46, 0.44, 0.40, 1.0);
uniform vec4 peak_color : source_color = vec4(0.90, 0.94, 0.98, 1.0);
uniform vec4 rock_color : source_color = vec4(0.36, 0.34, 0.32, 1.0);

uniform float max_height = 18.0;
uniform float near_uv_scale = 0.085;
uniform float far_uv_scale = 0.017;
uniform float normal_strength = 0.75;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float slope = clamp(1.0 - wn.y, 0.0, 1.0);

	// Dual-scale UV tiling to break up repetition at mid/far distances
	vec2 uv_near = v_world_pos.xz * near_uv_scale;
	vec2 uv_far = v_world_pos.xz * far_uv_scale;

	vec3 alb_near = texture(tex_albedo, uv_near).rgb;
	vec3 alb_far = texture(tex_albedo, uv_far).rgb;
	vec3 tex_alb = mix(alb_near, alb_far, 0.38);

	// Subtle macro noise variation
	float macro = sin(v_world_pos.x * 0.024 + 0.7) * cos(v_world_pos.z * 0.021 - 0.5) * 0.5 + 0.5;
	tex_alb *= mix(0.84, 1.12, macro);

	// Triplanar-style slope rock blending using world-space normal
	vec2 uv_side_x = v_world_pos.zy * near_uv_scale * 0.85;
	vec2 uv_side_z = v_world_pos.xy * near_uv_scale * 0.85;
	vec3 side_alb = mix(texture(tex_albedo, uv_side_z).rgb, texture(tex_albedo, uv_side_x).rgb, abs(wn.x));

	// Height-based biome tint ramp
	float h_norm = clamp((v_world_pos.y + 2.0) / max(max_height + 2.0, 4.0), 0.0, 1.0);
	vec3 biome_tint;
	if (h_norm < 0.33) {
		biome_tint = mix(low_color.rgb, mid_color.rgb, h_norm / 0.33);
	} else if (h_norm < 0.68) {
		biome_tint = mix(mid_color.rgb, high_color.rgb, (h_norm - 0.33) / 0.35);
	} else {
		biome_tint = mix(high_color.rgb, peak_color.rgb, (h_norm - 0.68) / 0.32);
	}

	vec3 flat_col = biome_tint * mix(vec3(1.0), tex_alb * 1.45, 0.55);
	vec3 cliff_col = rock_color.rgb * mix(vec3(1.0), side_alb * 1.35, 0.65);

	float rock_mask = smoothstep(0.22, 0.56, slope);
	ALBEDO = mix(flat_col, cliff_col, rock_mask);

	// Blended PBR normal map
	vec3 n_near = texture(tex_normal, uv_near).rgb;
	vec3 n_far = texture(tex_normal, uv_far).rgb;
	NORMAL_MAP = mix(n_near, n_far, 0.32);
	NORMAL_MAP_DEPTH = normal_strength;

	// Roughness modulation from texture (no glossy orange plastic look)
	float r_near = texture(tex_rough, uv_near).r;
	float r_far = texture(tex_rough, uv_far).r;
	ROUGHNESS = clamp(mix(r_near, r_far, 0.35) * 0.92 + 0.14, 0.62, 0.96);
	METALLIC = 0.02;
}
