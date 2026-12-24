shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_g, filter_linear_mipmap, repeat_enable;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 slope_color : source_color = vec4(0.32, 0.28, 0.24, 1.0);
uniform float uv_scale = 0.14;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float slope_threshold : hint_range(0.0, 1.0) = 0.72;
uniform float cel_bands : hint_range(2.0, 8.0) = 4.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 sample_triplanar(sampler2D tex, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 0.0001);
	vec3 cx = texture(tex, p.zy * uv_scale).rgb;
	vec3 cy = texture(tex, p.xz * uv_scale).rgb;
	vec3 cz = texture(tex, p.xy * uv_scale).rgb;
	return cx * w.x + cy * w.y + cz * w.z;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 alb = sample_triplanar(albedo_tex, world_pos, n) * tint_color.rgb;
	vec3 nrm = sample_triplanar(normal_tex, world_pos, n);
	float rgh = sample_triplanar(rough_tex, world_pos, n).r;

	float flat_mask = smoothstep(slope_threshold - 0.12, slope_threshold + 0.08, n.y);
	ALBEDO = mix(slope_color.rgb * alb, alb, flat_mask);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(rgh, 0.25, 0.98);
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float banded = mix(ndl, floor(ndl * cel_bands) / cel_bands, 0.35);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * banded / PI;
}
