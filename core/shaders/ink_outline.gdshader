shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

uniform vec4 outline_color : source_color = vec4(0.05, 0.04, 0.06, 1.0);
uniform float depth_threshold : hint_range(0.01, 2.0) = 0.25;
uniform float normal_threshold : hint_range(0.05, 2.0) = 0.55;
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.15;
uniform float max_distance : hint_range(10.0, 400.0) = 140.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float get_linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_texture, uv).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	view.xyz /= view.w;
	return -view.z;
}

vec3 get_normal(vec2 uv) {
	return texture(normal_roughness_texture, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 texel = (1.0 / VIEWPORT_SIZE) * outline_thickness;
	vec3 base_color = texture(screen_texture, SCREEN_UV).rgb;
	float raw_depth = texture(depth_texture, SCREEN_UV).r;

	if (raw_depth <= 0.0001) {
		ALBEDO = base_color;
	} else {
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
		vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view.xyz /= view.w;
		float center_depth = -view.z;

		if (center_depth > 80.0) {
			ALBEDO = base_color;
		} else {
			float d_l = get_linear_depth(SCREEN_UV + vec2(-texel.x, 0.0), INV_PROJECTION_MATRIX);
			float d_r = get_linear_depth(SCREEN_UV + vec2(texel.x, 0.0), INV_PROJECTION_MATRIX);
			float d_u = get_linear_depth(SCREEN_UV + vec2(0.0, -texel.y), INV_PROJECTION_MATRIX);
			float d_d = get_linear_depth(SCREEN_UV + vec2(0.0, texel.y), INV_PROJECTION_MATRIX);

			vec3 view_dir = normalize(-view.xyz);
			vec3 view_normal = normalize(get_normal(SCREEN_UV));
			float grazing = 1.0 - abs(dot(view_dir, view_normal));
			float grazing_scale = 1.0 + grazing * grazing * 12.0;
			float scaled_depth_threshold = depth_threshold * grazing_scale;

			float depth_diff = abs(d_l - d_r) + abs(d_u - d_d);
			float depth_edge = smoothstep(scaled_depth_threshold, scaled_depth_threshold * 1.8, depth_diff / max(center_depth * 0.08, 0.2));

			vec3 n_l = get_normal(SCREEN_UV + vec2(-texel.x, 0.0));
			vec3 n_r = get_normal(SCREEN_UV + vec2(texel.x, 0.0));
			vec3 n_u = get_normal(SCREEN_UV + vec2(0.0, -texel.y));
			vec3 n_d = get_normal(SCREEN_UV + vec2(0.0, texel.y));

			float normal_diff = length(n_l - n_r) + length(n_u - n_d);
			float normal_edge = smoothstep(normal_threshold, normal_threshold * 1.6, normal_diff);

			float dist_fade = 1.0 - smoothstep(45.0, 80.0, center_depth);
			float edge = clamp(max(depth_edge, normal_edge), 0.0, 1.0) * dist_fade;

			ALBEDO = mix(base_color, outline_color.rgb, edge * outline_color.a);
		}
	}
}
