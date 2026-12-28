shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec3 grass_color : source_color = vec3(0.21, 0.34, 0.12);
uniform vec3 clover_color : source_color = vec3(0.27, 0.43, 0.15);
uniform vec3 dry_grass_color : source_color = vec3(0.35, 0.32, 0.18);
uniform vec3 dirt_color : source_color = vec3(0.19, 0.15, 0.10);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_macro = v_world_pos.xz * 0.08;
	vec2 uv_micro = v_world_pos.xz * 0.45;

	float n1 = texture(noise_tex, uv_macro).r;
	float n2 = texture(noise_tex, uv_micro).r;

	// Blend clover green, lush grass, and dry thatch
	vec3 lawn = mix(grass_color, clover_color, smoothstep(0.35, 0.7, n1));
	lawn = mix(lawn, dry_grass_color, smoothstep(0.55, 0.85, n2) * 0.55);

	// Bare dirt/leaf-litter patch around the main oak base (-1.8, 1.4) and along foreground edge
	float dist_oak = length(v_world_pos.xz - vec2(-1.7, 1.4));
	float oak_dirt = 1.0 - smoothstep(1.1, 2.5, dist_oak + (n1 - 0.5) * 0.8);

	// Subtle worn path winding from foreground toward distant clearing
	float path_center_x = sin(v_world_pos.z * 0.18) * 0.4 - 0.15;
	float dist_path = abs(v_world_pos.x - path_center_x);
	float path_wear = (1.0 - smoothstep(0.4, 1.5, dist_path)) * smoothstep(0.35, 0.75, n2) * 0.45;

	float dirt_mask = clamp(max(oak_dirt, path_wear), 0.0, 1.0);
	ALBEDO = mix(lawn, dirt_color, dirt_mask);
	ROUGHNESS = mix(0.92, 0.98, dirt_mask);
	NORMAL_MAP = texture(normal_tex, uv_micro).rgb;
	NORMAL_MAP_DEPTH = 0.85;
}
