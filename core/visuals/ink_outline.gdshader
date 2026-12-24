shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

// Lightweight Godot 4.7 Forward Plus depth/normal Sobel ink-outline post-process shader.
// Attach to a full-screen QuadMesh child of the player Camera3D.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

uniform vec4 outline_color : source_color = vec4(0.04, 0.03, 0.06, 0.90);
uniform float depth_threshold : hint_range(0.05, 3.0) = 0.58;
uniform float normal_threshold : hint_range(0.1, 4.0) = 1.45;
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.05;
uniform float max_distance : hint_range(8.0, 60.0) = 18.0;
uniform bool enabled = true;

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
	vec3 base_color = texture(screen_texture, SCREEN_UV).rgb;
	if (!enabled) {
		ALBEDO = base_color;
	} else {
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
				vec2 texel = (1.0 / VIEWPORT_SIZE) * outline_thickness;

				// 3x3 Sobel depth gradient
				float d_tl = get_linear_depth(SCREEN_UV + vec2(-texel.x, -texel.y), INV_PROJECTION_MATRIX);
				float d_t  = get_linear_depth(SCREEN_UV + vec2(0.0, -texel.y), INV_PROJECTION_MATRIX);
				float d_tr = get_linear_depth(SCREEN_UV + vec2(texel.x, -texel.y), INV_PROJECTION_MATRIX);
				float d_l  = get_linear_depth(SCREEN_UV + vec2(-texel.x, 0.0), INV_PROJECTION_MATRIX);
				float d_r  = get_linear_depth(SCREEN_UV + vec2(texel.x, 0.0), INV_PROJECTION_MATRIX);
				float d_bl = get_linear_depth(SCREEN_UV + vec2(-texel.x, texel.y), INV_PROJECTION_MATRIX);
				float d_b  = get_linear_depth(SCREEN_UV + vec2(0.0, texel.y), INV_PROJECTION_MATRIX);
				float d_br = get_linear_depth(SCREEN_UV + vec2(texel.x, texel.y), INV_PROJECTION_MATRIX);

				float gx_d = -d_tl - 2.0 * d_l - d_bl + d_tr + 2.0 * d_r + d_br;
				float gy_d = -d_tl - 2.0 * d_t - d_tr + d_bl + 2.0 * d_b + d_br;
				float depth_grad = sqrt(gx_d * gx_d + gy_d * gy_d);

				// Second-order depth discontinuity so smooth slopes don't trigger depth outlines
				float lap_d = abs(d_t + d_b + d_l + d_r - 4.0 * center_depth);

				vec4 nr_c = get_normal_rough(SCREEN_UV);
				vec3 view_dir = normalize(-view.xyz);
				vec3 view_normal = nr_c.xyz;
				vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(view_normal, 0.0)).xyz);

				float grazing = 1.0 - abs(dot(view_dir, view_normal));
				float grazing_scale = 1.0 + grazing * grazing * 18.0;
				float scaled_depth_threshold = depth_threshold * grazing_scale;

				float depth_metric = min(depth_grad, lap_d * 2.2) / max(center_depth * 0.16, 0.35);
				float depth_edge = smoothstep(
					scaled_depth_threshold,
					scaled_depth_threshold * 1.75,
					depth_metric
				);

				// Cross normal gradient, suppressed on terrain/grass (upward-facing rough surfaces & shallow angles)
				vec3 n_l = get_normal_rough(SCREEN_UV + vec2(-texel.x, 0.0)).xyz;
				vec3 n_r = get_normal_rough(SCREEN_UV + vec2(texel.x, 0.0)).xyz;
				vec3 n_u = get_normal_rough(SCREEN_UV + vec2(0.0, -texel.y)).xyz;
				vec3 n_d = get_normal_rough(SCREEN_UV + vec2(0.0, texel.y)).xyz;

				float normal_diff = length(n_l - n_r) + length(n_u - n_d);
				// Suppress normal-map micro-speckles on upward-facing terrain/foliage and rough matte ground
				float upward_suppress = smoothstep(0.45, 0.78, world_normal.y);
				float rough_suppress = smoothstep(0.62, 0.85, nr_c.w);
				float terrain_mask = clamp(upward_suppress * 0.75 + rough_suppress * 0.45, 0.0, 1.0);
				float effective_normal_thresh = normal_threshold * mix(1.0, 2.8, terrain_mask);
				float normal_edge = smoothstep(effective_normal_thresh, effective_normal_thresh * 1.55, normal_diff);
				// Require at least slight depth separation or sharp crease so flat PBR rock bumps stay clean
				normal_edge *= (1.0 - terrain_mask * (1.0 - smoothstep(0.04, 0.22, depth_metric)));

				float dist_fade = 1.0 - smoothstep(max_distance * 0.50, max_distance, center_depth);
				float edge = clamp(max(depth_edge, normal_edge), 0.0, 1.0) * dist_fade;

				ALBEDO = mix(base_color, outline_color.rgb, edge * outline_color.a);
			}
		}
	}
}
