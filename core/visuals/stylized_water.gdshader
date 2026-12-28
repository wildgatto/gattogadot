shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized-realistic Forward Plus water shader with animated ripples,
// depth-based murky emerald/teal absorption, and Fresnel sky reflections.

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.42, 0.36, 0.72);
uniform vec4 deep_color : source_color = vec4(0.04, 0.16, 0.14, 0.94);
uniform vec4 sky_reflect_color : source_color = vec4(0.72, 0.84, 0.90, 1.0);
uniform vec4 foam_color : source_color = vec4(0.68, 0.78, 0.72, 0.65);

uniform float ripple_scale : hint_range(0.05, 2.0) = 0.38;
uniform float ripple_speed : hint_range(0.1, 4.0) = 1.15;
uniform float ripple_strength : hint_range(0.01, 0.6) = 0.18;
uniform float absorption_depth : hint_range(0.5, 12.0) = 3.2;
uniform float reflections_enabled : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world_pos;

float wave_height(vec2 p, float t) {
	float w1 = sin(p.x * 1.15 + t * 1.30 + sin(p.y * 0.7) * 0.6);
	float w2 = cos(p.y * 1.45 - t * 1.05 + cos(p.x * 0.9) * 0.5);
	float w3 = sin((p.x + p.y) * 2.35 + t * 1.85) * 0.45;
	float w4 = cos((p.x - p.y) * 3.10 - t * 2.15) * 0.30;
	return w1 + w2 + w3 + w4;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle subtle surface swell
	float swell = sin(v_world_pos.x * 0.28 + TIME * 0.9) * cos(v_world_pos.z * 0.24 - TIME * 0.75);
	VERTEX.y += swell * 0.035;
}

void fragment() {
	vec2 wp = v_world_pos.xz * ripple_scale;
	float t = TIME * ripple_speed;

	// Finite-difference ripple normal (2-octave on High, single cheap wave on Low)
	float eps = 0.12;
	float h_c = wave_height(wp, t);
	float h_x = wave_height(wp + vec2(eps, 0.0), t);
	float h_z = wave_height(wp + vec2(0.0, eps), t);
	vec3 ripple_n = normalize(vec3((h_c - h_x) * ripple_strength, 1.0, (h_c - h_z) * ripple_strength));

	// Depth absorption via depth buffer
	float raw_scene_depth = texture(depth_texture, SCREEN_UV).r;
	float water_depth = 2.0;
	if (raw_scene_depth > 0.0001) {
		vec3 scene_ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_scene_depth);
		vec4 scene_view = INV_PROJECTION_MATRIX * vec4(scene_ndc, 1.0);
		scene_view.xyz /= scene_view.w;
		float scene_dist = -scene_view.z;
		float surf_dist = -VERTEX.z;
		water_depth = max(scene_dist - surf_dist, 0.0);
	}

	float absorb = 1.0 - exp(-water_depth / max(absorption_depth, 0.2));
	vec3 water_alb = mix(shallow_color.rgb, deep_color.rgb, clamp(absorb, 0.0, 1.0));
	float water_alpha = mix(shallow_color.a, deep_color.a, clamp(absorb, 0.0, 1.0));

	// Subtle shoreline foam lip
	float shore_foam = (1.0 - smoothstep(0.02, 0.42, water_depth)) * (0.55 + 0.45 * sin(h_c * 2.2 + t));
	water_alb = mix(water_alb, foam_color.rgb, clamp(shore_foam * foam_color.a, 0.0, 0.65));

	// View-space perturbed normal for specular & Fresnel reflections
	vec3 world_n = mix(vec3(0.0, 1.0, 0.0), ripple_n, mix(0.35, 1.0, reflections_enabled));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0) * reflections_enabled;

	ALBEDO = mix(water_alb, sky_reflect_color.rgb, fresnel * 0.58);
	ALPHA = clamp(water_alpha + fresnel * 0.18, 0.35, 0.96);
	ROUGHNESS = mix(0.48, 0.06, reflections_enabled);
	METALLIC = mix(0.05, 0.38, reflections_enabled);
	SPECULAR = mix(0.18, 0.88, reflections_enabled);
}
