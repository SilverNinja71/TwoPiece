shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Camera-relative 64-bit floating origin uniforms (32-bit GPU-safe offsets from R = 16,000,000.0m)
uniform vec3 camera_relative_chunk_offset = vec3(0.0);
uniform vec3 u_chunk_camera_offset = vec3(0.0);
uniform vec3 u_camera_planet_up = vec3(0.0, 1.0, 0.0);
uniform float u_planet_radius = 16000000.0;

// Macro-Geographic & Biome Weights
uniform float u_red_line_mask : hint_range(0.0, 1.0) = 0.0;
uniform float u_altitude_m = 0.0;
uniform float u_biome_sand : hint_range(0.0, 1.0) = 0.0;
uniform float u_biome_jungle : hint_range(0.0, 1.0) = 0.35;
uniform float u_biome_snow : hint_range(0.0, 1.0) = 0.0;
uniform float u_biome_volcanic : hint_range(0.0, 1.0) = 0.0;
uniform float u_biome_totto_candy : hint_range(0.0, 1.0) = 0.0;
uniform float u_biome_wano_ink : hint_range(0.0, 1.0) = 0.0;

// Canonical Anime Palette Colors
uniform vec4 u_red_line_crimson_rock : source_color = vec4(0.68, 0.18, 0.13, 1.0);
uniform vec4 u_red_line_ochre_strata : source_color = vec4(0.84, 0.38, 0.19, 1.0);
uniform vec4 u_red_line_summit_grass : source_color = vec4(0.32, 0.56, 0.24, 1.0);
uniform vec4 u_alabasta_sand : source_color = vec4(0.92, 0.78, 0.46, 1.0);
uniform vec4 u_little_garden_jungle : source_color = vec4(0.18, 0.52, 0.22, 1.0);
uniform vec4 u_drum_snow : source_color = vec4(0.94, 0.97, 1.0, 1.0);
uniform vec4 u_volcanic_basalt : source_color = vec4(0.18, 0.14, 0.16, 1.0);
uniform vec4 u_totto_confection : source_color = vec4(0.94, 0.60, 0.74, 1.0);
uniform vec4 u_wano_ink_slate : source_color = vec4(0.14, 0.16, 0.20, 1.0);
uniform vec4 u_golden_rim_color : source_color = vec4(1.0, 0.86, 0.45, 1.0);

varying vec3 v_rel_pos;
varying vec3 v_local_normal;
varying float v_local_alt_m;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	vec3 chunk_offset = camera_relative_chunk_offset + u_chunk_camera_offset;
	vec3 local_pos = VERTEX + chunk_offset;

	vec3 up_dir = normalize(u_camera_planet_up);
	vec3 horiz = local_pos - up_dir * dot(local_pos, up_dir);
	float horiz_dist_sq = dot(horiz, horiz);
	float curvature_drop = horiz_dist_sq / (2.0 * max(u_planet_radius, 1000.0));

	VERTEX = local_pos - up_dir * curvature_drop;
	v_rel_pos = local_pos;
	v_local_normal = normalize(NORMAL);
	v_local_alt_m = u_altitude_m + dot(local_pos, up_dir);
}

void fragment() {
	vec3 up_dir = normalize(u_camera_planet_up);
	float slope = 1.0 - clamp(abs(dot(normalize(v_local_normal), up_dir)), 0.0, 1.0);

	float rock_noise = value_noise(v_rel_pos.xz * 0.025) * 0.6 + value_noise(v_rel_pos.xz * 0.11) * 0.4;
	float strata_band = step(0.48, sin(v_local_alt_m * 0.045 + rock_noise * 4.2) * 0.5 + 0.5);

	// Bold hand-inked contour lines along the +10,000m Red Line sedimentary strata
	float strata_fract = fract(v_local_alt_m / 620.0 + rock_noise * 0.35);
	float ink_contour = (1.0 - smoothstep(0.0, 0.08, min(strata_fract, 1.0 - strata_fract))) * smoothstep(0.25, 0.65, slope);

	vec3 rl_rock = mix(u_red_line_crimson_rock.rgb, u_red_line_ochre_strata.rgb, strata_band);
	rl_rock = mix(rl_rock, vec3(0.10, 0.03, 0.03), ink_contour * 0.85);
	float plateau_top = smoothstep(9600.0, 10000.0, v_local_alt_m) * (1.0 - smoothstep(0.15, 0.45, slope));
	vec3 red_line_col = mix(rl_rock, u_red_line_summit_grass.rgb, plateau_top * 0.85);

	vec3 biome_col = u_little_garden_jungle.rgb;
	biome_col = mix(biome_col, u_alabasta_sand.rgb, u_biome_sand);
	biome_col = mix(biome_col, u_little_garden_jungle.rgb, u_biome_jungle);
	biome_col = mix(biome_col, u_drum_snow.rgb, u_biome_snow);
	biome_col = mix(biome_col, u_volcanic_basalt.rgb, u_biome_volcanic);
	biome_col = mix(biome_col, u_totto_confection.rgb, u_biome_totto_candy);

	float ink_rim = smoothstep(0.42, 0.82, slope) * max(u_biome_wano_ink, 0.25);
	biome_col = mix(biome_col, u_wano_ink_slate.rgb, ink_rim * 0.65);

	float alt_snow = smoothstep(4200.0, 5200.0, v_local_alt_m) * (1.0 - u_red_line_mask) * (1.0 - slope * 0.7);
	biome_col = mix(biome_col, u_drum_snow.rgb, alt_snow);

	vec3 cliff_tint = mix(biome_col, rl_rock * 0.9, smoothstep(0.35, 0.75, slope) * 0.65);
	vec3 final_col = mix(cliff_tint, red_line_col, u_red_line_mask);
	final_col *= (0.90 + 0.18 * step(0.5, rock_noise));

	ALBEDO = final_col;
	ROUGHNESS = mix(0.84, 0.40, u_biome_snow * (1.0 - slope));
	METALLIC = 0.02;
}

void light() {
	// 3-band stepped anime cel-shading
	float ndl = dot(NORMAL, LIGHT);
	float cel_factor = ndl > 0.55 ? 1.05 : (ndl > 0.05 ? 0.74 : 0.40);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * cel_factor;

	// Warm golden anime rim highlight along sun-grazing edges
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float rim_pop = step(0.58, rim * max(ndl + 0.35, 0.0));
	SPECULAR_LIGHT += u_golden_rim_color.rgb * LIGHT_COLOR * ATTENUATION * rim_pop * 0.42;
}
