shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Reusable 3-band stepped anime toon shader with crisp cel shadow tinting,
// sharp specular pop, and bright Fresnel rim highlight.
uniform vec4 albedo_color : source_color = vec4(0.92, 0.24, 0.22, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.32, 0.26, 0.44, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);
uniform float cel_threshold_1 : hint_range(-1.0, 1.0) = 0.08;
uniform float cel_threshold_2 : hint_range(-1.0, 1.0) = 0.52;
uniform float cel_smoothness : hint_range(0.001, 0.25) = 0.03;
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.65;
uniform float specular_size : hint_range(0.01, 0.99) = 0.88;
uniform float specular_strength : hint_range(0.0, 2.0) = 0.45;

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.45;
	METALLIC = 0.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band_mid = smoothstep(cel_threshold_1 - cel_smoothness, cel_threshold_1 + cel_smoothness, ndotl);
	float band_lit = smoothstep(cel_threshold_2 - cel_smoothness, cel_threshold_2 + cel_smoothness, ndotl);

	vec3 shadow_col = ALBEDO * shadow_tint.rgb;
	vec3 mid_col = ALBEDO * 0.82;
	vec3 lit_col = ALBEDO * 1.12;
	vec3 cel_col = mix(shadow_col, mid_col, band_mid);
	cel_col = mix(cel_col, lit_col, band_lit);

	DIFFUSE_LIGHT += cel_col * LIGHT_COLOR * ATTENUATION * 0.85;

	// Sharp anime specular pop
	vec3 half_vec = normalize(VIEW + LIGHT);
	float ndoth = dot(NORMAL, half_vec);
	float spec_mask = step(specular_size, ndoth) * band_lit;
	SPECULAR_LIGHT += LIGHT_COLOR * spec_mask * specular_strength * ATTENUATION;

	// Bright Fresnel rim highlight on lit edge
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_mask = smoothstep(0.45, 0.65, fresnel) * smoothstep(-0.15, 0.35, ndotl);
	SPECULAR_LIGHT += rim_color.rgb * rim_mask * rim_strength * ATTENUATION;
}
