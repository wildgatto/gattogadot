shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

uniform vec4 outline_color : source_color = vec4(0.05, 0.04, 0.06, 0.90);
uniform float depth_threshold : hint_range(0.05, 3.0) = 0.58;
uniform float normal_threshold : hint_range(0.1, 4.0) = 1.45;
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.05;
uniform float max_distance : hint_range(8.0, 60.0) = 18.0;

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

vec4 get_normal_rough(vec2 uv) {
	vec4 nr = texture(normal_roughness_texture, uv);
	return vec4(normalize(nr.xyz * 2.0 - 1.0), nr.w);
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

		if (center_depth > max_distance) {
			ALBEDO = base_color;
		} else {
			float d_l = get_linear_depth(SCREEN_UV + vec2(-texel.x, 0.0), INV_PROJECTION_MATRIX);
			float d_r = get_linear_depth(SCREEN_UV + vec2(texel.x, 0.0), INV_PROJECTION_MATRIX);
			float d_u = get_linear_depth(SCREEN_UV + vec2(0.0, -texel.y), INV_PROJECTION_MATRIX);
			float d_d = get_linear_depth(SCREEN_UV + vec2(0.0, texel.y), INV_PROJECTION_MATRIX);

			vec4 nr_c = get_normal_rough(SCREEN_UV);
			vec3 view_dir = normalize(-view.xyz);
			vec3 view_normal = nr_c.xyz;
			vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(view_normal, 0.0)).xyz);

			float grazing = 1.0 - abs(dot(view_dir, view_normal));
			float grazing_scale = 1.0 + grazing * grazing * 18.0;
			float scaled_depth_threshold = depth_threshold * grazing_scale;

			float lap_d = abs(d_l + d_r + d_u + d_d - 4.0 * center_depth);
			float depth_metric = lap_d / max(center_depth * 0.12, 0.30);
			float depth_edge = smoothstep(scaled_depth_threshold, scaled_depth_threshold * 1.75, depth_metric);

			vec3 n_l = get_normal_rough(SCREEN_UV + vec2(-texel.x, 0.0)).xyz;
			vec3 n_r = get_normal_rough(SCREEN_UV + vec2(texel.x, 0.0)).xyz;
			vec3 n_u = get_normal_rough(SCREEN_UV + vec2(0.0, -texel.y)).xyz;
			vec3 n_d = get_normal_rough(SCREEN_UV + vec2(0.0, texel.y)).xyz;

			float normal_diff = length(n_l - n_r) + length(n_u - n_d);
			float upward_suppress = smoothstep(0.45, 0.78, world_normal.y);
			float rough_suppress = smoothstep(0.62, 0.85, nr_c.w);
			float terrain_mask = clamp(upward_suppress * 0.75 + rough_suppress * 0.45, 0.0, 1.0);
			float effective_normal_thresh = normal_threshold * mix(1.0, 2.8, terrain_mask);
			float normal_edge = smoothstep(effective_normal_thresh, effective_normal_thresh * 1.55, normal_diff);
			normal_edge *= (1.0 - terrain_mask * (1.0 - smoothstep(0.04, 0.22, depth_metric)));

			float dist_fade = 1.0 - smoothstep(max_distance * 0.50, max_distance, center_depth);
			float edge = clamp(max(depth_edge, normal_edge), 0.0, 1.0) * dist_fade;

			ALBEDO = mix(base_color, outline_color.rgb, edge * outline_color.a);
		}
	}
}
