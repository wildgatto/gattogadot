shader_type spatial;

// Procedural dark concrete facade with lit cyberpunk window grids,
// horizontal neon accent strips, and bottom grime gradient.

uniform vec4 concrete_color : source_color = vec4(0.08, 0.09, 0.13, 1.0);
uniform vec4 grime_color : source_color = vec4(0.04, 0.03, 0.05, 1.0);
uniform vec4 window_color : source_color = vec4(1.0, 0.68, 0.32, 1.0);
uniform vec4 neon_color : source_color = vec4(0.16, 0.88, 1.0, 1.0);
uniform float window_density : hint_range(2.0, 24.0) = 10.0;
uniform float emissive_strength : hint_range(0.0, 6.0) = 2.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV * vec2(window_density, window_density * 2.2);
	vec2 cell = floor(uv);
	vec2 f = fract(uv);

	float lit_seed = hash21(cell);
	float win_mask = step(0.18, f.x) * step(f.x, 0.82) * step(0.24, f.y) * step(f.y, 0.78);
	float is_lit = step(0.58, lit_seed);

	float neon_band = step(0.94, fract(UV.y * 5.0));
	float grime = smoothstep(0.0, 0.45, UV.y);

	ALBEDO = mix(grime_color.rgb, concrete_color.rgb, grime);
	METALLIC = 0.25;
	ROUGHNESS = 0.62;
	EMISSION = window_color.rgb * win_mask * is_lit * emissive_strength
		+ neon_color.rgb * neon_band * (emissive_strength * 1.15);
}
