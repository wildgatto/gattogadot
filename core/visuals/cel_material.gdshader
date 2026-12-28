shader_type spatial;
render_mode diffuse_toon, specular_toon;

// Stepped cel-shaded toon shader with crisp emissive accents for enemies,
// vehicles, weapons, and relay towers.

uniform vec4 albedo_color : source_color = vec4(0.8, 0.82, 0.88, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform sampler2D normal_texture : hint_normal;
uniform bool use_normal_map = false;
uniform vec4 shadow_tint : source_color = vec4(0.16, 0.20, 0.34, 1.0);
uniform vec4 rim_color : source_color = vec4(0.40, 0.86, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.55;
uniform float rim_threshold : hint_range(0.1, 0.95) = 0.62;

uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

uniform float band_steps : hint_range(2.0, 5.0) = 4.0;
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
	// Cleaner rim: narrow smoothstep instead of a hard step() so the rim falls
	// off smoothly and reads crisply without jagged aliasing on bright surfaces.
	float rim = smoothstep(rim_threshold, rim_threshold + 0.15, 1.0 - ndotv) * rim_strength;

	vec3 emissive = emission_color.rgb * emission_energy + rim_color.rgb * rim;
	// Tonemap-safe emissive: soft-knee compression keeps bright accents from
	// clipping every channel to white through the tonemapper.
	float em_lum = dot(emissive, vec3(0.2126, 0.7152, 0.0722));
	const float KNEE = 2.4;
	if (em_lum > KNEE) {
		emissive *= (KNEE + pow(em_lum - KNEE, 0.72)) / em_lum;
	}
	EMISSION = emissive;
}

void light() {
	float wrapped = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	// Crisper cel steps: contrast-boost the wrap lighting around mid-gray so band
	// boundaries stay tight instead of drifting through muddy midtones.
	float ndotl = clamp((wrapped - 0.5) * 1.6 + 0.5, 0.0, 1.0);
	float stepped = floor(ndotl * band_steps) / max(band_steps - 1.0, 1.0);
	stepped = clamp(stepped, 0.0, 1.0);

	// Cool-shadow / warm-highlight tint: dark bands stay cool, fully lit bands
	// lean subtly warm instead of flat white.
	vec3 lit = mix(shadow_tint.rgb, vec3(1.0, 0.97, 0.90), stepped);
	DIFFUSE_LIGHT += ALBEDO * lit * LIGHT_COLOR * ATTENUATION * (1.0 / PI);
}
