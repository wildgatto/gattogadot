shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.16, 0.32, 0.11, 1.0);
uniform vec4 tip_color : source_color = vec4(0.32, 0.48, 0.18, 1.0);
uniform float wind_speed : hint_range(0.1, 5.0) = 1.6;
uniform float wind_strength : hint_range(0.0, 0.5) = 0.08;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.78;
uniform vec3 backlight_color : source_color = vec3(0.25, 0.38, 0.12);

varying float v_height_factor;
varying vec3 v_instance_tint;

void vertex() {
	v_height_factor = clamp(1.0 - UV.y, 0.0, 1.0);
	v_instance_tint = COLOR.rgb;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * wind_speed + world_pos.x * 0.9 + world_pos.z * 0.7)
		+ 0.5 * cos(TIME * wind_speed * 1.7 + world_pos.z * 1.3);

	VERTEX.x += gust * wind_strength * v_height_factor * v_height_factor;
	VERTEX.z += gust * wind_strength * 0.6 * v_height_factor * v_height_factor;
}

void fragment() {
	vec3 col = mix(base_color.rgb, tip_color.rgb, v_height_factor);
	ALBEDO = col * mix(vec3(1.0), v_instance_tint, 0.45);
	ROUGHNESS = roughness_val;
	BACKLIGHT = backlight_color;
}
