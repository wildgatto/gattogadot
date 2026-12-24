shader_type spatial;
render_mode diffuse_toon, specular_toon;

// Stepped cel-shaded toon shader with crisp emissive accents for enemies,
// vehicles, weapons, and relay towers.

uniform vec4 albedo_color : source_color = vec4(0.8, 0.82, 0.88, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform sampler2D normal_texture : hint_normal;
uniform bool use_normal_map = false;
uniform vec4 shadow_tint : source_color = vec4(0.22, 0.2, 0.32, 1.0);
uniform vec4 rim_color : source_color = vec4(0.35, 0.85, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.45;
uniform float rim_threshold : hint_range(0.1, 0.95) = 0.68;

uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

uniform float band_steps : hint_range(2.0, 5.0) = 3.0;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.15;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	if (use_normal_map) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
	}
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = step(rim_threshold, 1.0 - ndotv) * rim_strength;

	EMISSION = emission_color.rgb * emission_energy + rim_color.rgb * rim;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float stepped = floor(ndotl * band_steps) / max(band_steps - 1.0, 1.0);
	stepped = clamp(stepped, 0.0, 1.0);

	vec3 lit = mix(shadow_tint.rgb, vec3(1.0), stepped);
	DIFFUSE_LIGHT += ALBEDO * lit * LIGHT_COLOR * ATTENUATION * (1.0 / PI);
}
