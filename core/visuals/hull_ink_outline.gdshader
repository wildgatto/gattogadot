shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled, fog_disabled;

// Lightweight per-object inverted-hull ink outline shader for `next_pass`.
// Scales extrusion gently with view distance so hero edges stay crisp without
// bloating silhouettes far away or interfering with the full-screen camera pass.

uniform vec4 outline_color : source_color = vec4(0.03, 0.035, 0.06, 1.0);
uniform float outline_thickness : hint_range(0.002, 0.08) = 0.018;
uniform float distance_scale : hint_range(0.0, 0.02) = 0.0014;
uniform float max_extrusion : hint_range(0.01, 0.16) = 0.055;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = distance(CAMERA_POSITION_WORLD, world_pos);
	float extrude = clamp(outline_thickness + dist * distance_scale, outline_thickness, max_extrusion);
	VERTEX += normalize(NORMAL) * extrude;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
