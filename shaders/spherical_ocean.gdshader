shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Camera-relative 64-bit floating origin uniforms (32-bit GPU-safe offsets from R = 16,000,000.0m)
uniform vec3 camera_relative_chunk_offset = vec3(0.0);
uniform vec3 u_chunk_camera_offset = vec3(0.0);
uniform vec3 u_camera_planet_up = vec3(0.0, 1.0, 0.0);
uniform float u_planet_radius = 16000000.0;
uniform float u_time = 0.0;

// Maritime & Atmospheric Zone Parameters
uniform float u_calm_belt_factor : hint_range(0.0, 1.0) = 0.0;
uniform float u_storm_intensity : hint_range(0.0, 1.0) = 0.25;
uniform float u_sky_sea_blend : hint_range(0.0, 1.0) = 0.0;
uniform float u_abyss_depth_factor : hint_range(0.0, 1.0) = 0.0;
uniform float u_knock_up_vortex : hint_range(0.0, 1.0) = 0.0;

// Anime Wind Waker / One Piece Visual Palette Uniforms
uniform vec4 u_deep_blue_color : source_color = vec4(0.02, 0.24, 0.62, 1.0);
uniform vec4 u_shallow_turquoise_color : source_color = vec4(0.08, 0.72, 0.86, 1.0);
uniform vec4 u_calm_belt_color : source_color = vec4(0.08, 0.62, 0.58, 1.0);
uniform vec4 u_storm_crest_color : source_color = vec4(0.12, 0.34, 0.54, 1.0);
uniform vec4 u_foam_color : source_color = vec4(0.97, 0.99, 1.0, 1.0);
uniform vec4 u_sky_cloud_color : source_color = vec4(0.98, 0.98, 1.0, 1.0);
uniform vec4 u_sky_cloud_shadow : source_color = vec4(0.68, 0.78, 0.96, 1.0);
uniform vec4 u_abyss_eve_glow : source_color = vec4(0.16, 0.80, 0.88, 1.0);

varying vec3 v_world_rel_pos;
varying float v_wave_height;
varying float v_foam_factor;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453123);
}

// Stylized Voronoi distance for Wind Waker / anime sea-foam lattice & crests
float voronoi_foam(vec2 uv, float time_val) {
	vec2 n = floor(uv);
	vec2 f = fract(uv);
	float min_dist = 1.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			o = 0.5 + 0.42 * sin(time_val * 1.15 + 6.28318 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			min_dist = min(min_dist, d);
		}
	}
	return sqrt(min_dist);
}

float gerstner_wave(vec2 pos, vec2 dir, float steepness, float wavelength, float speed, float time_val) {
	float k = 6.28318530718 / max(wavelength, 0.5);
	float c = sqrt(9.81 / k) * speed;
	vec2 d = normalize(dir);
	float f = k * (dot(d, pos) - c * time_val);
	return steepness * sin(f);
}

void vertex() {
	vec3 chunk_offset = camera_relative_chunk_offset + u_chunk_camera_offset;
	vec3 local_pos = VERTEX + chunk_offset;

	// Planetary spherical curvature drop relative to tangent horizon: drop = d^2 / (2 * R)
	vec3 up_dir = normalize(u_camera_planet_up);
	vec3 horiz = local_pos - up_dir * dot(local_pos, up_dir);
	float horiz_dist_sq = dot(horiz, horiz);
	float curvature_drop = horiz_dist_sq / (2.0 * max(u_planet_radius, 1000.0));

	vec2 wave_uv = local_pos.xz * 0.045;
	float calm_damp = clamp(1.0 - u_calm_belt_factor, 0.0, 1.0);
	float amp_scale = mix(0.65, 3.8, u_storm_intensity) * calm_damp;

	float w1 = gerstner_wave(wave_uv, vec2(1.0, 0.35), 0.55 * amp_scale, 38.0, 1.0, u_time);
	float w2 = gerstner_wave(wave_uv, vec2(-0.6, 0.8), 0.35 * amp_scale, 21.0, 1.25, u_time);
	float w3 = gerstner_wave(wave_uv, vec2(0.25, -0.95), 0.22 * amp_scale, 11.0, 1.5, u_time);
	float sea_wave = w1 + w2 + w3;

	float cloud_billow = (
		sin(wave_uv.x * 0.35 + u_time * 0.4) * cos(wave_uv.y * 0.35 - u_time * 0.3) * 2.6
		+ sin((wave_uv.x + wave_uv.y) * 0.8 + u_time * 0.7) * 0.9
	) * u_sky_sea_blend;

	float radial_dist = length(horiz);
	float vortex_funnel = 0.0;
	if (u_knock_up_vortex > 0.01) {
		float funnel_mask = exp(-radial_dist * 0.00018);
		float swirl = sin(atan(horiz.z, horiz.x) * 6.0 - u_time * 4.5) * 2.5;
		vortex_funnel = (funnel_mask * 18.0 + swirl * funnel_mask) * u_knock_up_vortex;
	}

	float total_disp = mix(sea_wave, cloud_billow, u_sky_sea_blend) + vortex_funnel;
	VERTEX = local_pos + up_dir * (total_disp - curvature_drop);

	v_world_rel_pos = VERTEX;
	v_wave_height = total_disp;
	v_foam_factor = clamp((sea_wave / max(amp_scale * 0.95, 0.1)) * (0.35 + u_storm_intensity * 0.65), 0.0, 1.0);
}

void fragment() {
	vec3 view_dir = normalize(VIEW);
	vec3 norm = normalize(NORMAL);
	float fresnel = pow(1.0 - clamp(dot(norm, view_dir), 0.0, 1.0), 3.2);
	float calm_damp = 1.0 - u_calm_belt_factor;

	// Stepped anime turquoise-to-cobalt water bands
	float raw_band = clamp(v_wave_height * 0.18 + 0.45, 0.0, 1.0);
	float cel_band = floor(raw_band * 3.0 + 0.15) / 3.0;
	vec3 sea_base = mix(u_deep_blue_color.rgb, u_shallow_turquoise_color.rgb, cel_band);
	sea_base = mix(sea_base, u_storm_crest_color.rgb, u_storm_intensity * 0.45);
	sea_base = mix(sea_base, u_calm_belt_color.rgb, u_calm_belt_factor * 0.82);

	// Procedural Voronoi stylized white sea-foam crests
	vec2 foam_uv = v_world_rel_pos.xz * 0.08 + vec2(u_time * 0.18, -u_time * 0.12);
	float v_cell = voronoi_foam(foam_uv, u_time);
	float foam_lattice = smoothstep(0.56, 0.68, v_cell) * (0.38 + v_foam_factor * 0.62) * calm_damp;
	float crest_foam = step(0.62, v_foam_factor + u_knock_up_vortex * 0.45) * calm_damp;
	float total_foam = clamp(max(foam_lattice, crest_foam), 0.0, 1.0);
	sea_base = mix(sea_base, u_foam_color.rgb, total_foam);

	// Crisp cartoon sun sparkle glints across the water surface
	float sparkle_v = voronoi_foam(v_world_rel_pos.xz * 0.24 + vec2(-u_time * 0.35, u_time * 0.25), u_time * 1.4);
	float sparkle = step(0.91, 1.0 - abs(sparkle_v - 0.35)) * step(0.45, fresnel + cel_band * 0.5) * (1.0 - u_sky_sea_blend);

	// +7km/+10km White-White Sea stepped cel cloud-ocean
	float cloud_step = step(0.48, clamp(v_wave_height * 0.18 + 0.5, 0.0, 1.0));
	vec3 cloud_col = mix(u_sky_cloud_shadow.rgb, u_sky_cloud_color.rgb, cloud_step);

	vec3 final_albedo = mix(sea_base, cloud_col, u_sky_sea_blend);
	final_albedo = mix(final_albedo, u_abyss_eve_glow.rgb * 0.68, u_abyss_depth_factor * 0.62);

	ALBEDO = mix(final_albedo, vec3(0.78, 0.94, 1.0), step(0.55, fresnel) * 0.35 * (1.0 - u_sky_sea_blend));
	ROUGHNESS = mix(mix(0.18, 0.04, u_calm_belt_factor), 0.85, u_sky_sea_blend);
	METALLIC = 0.02;
	SPECULAR = mix(0.85, 0.12, u_sky_sea_blend);
	EMISSION = u_foam_color.rgb * (sparkle * 0.85 + u_knock_up_vortex * 0.15)
		+ u_abyss_eve_glow.rgb * (u_abyss_depth_factor * 0.42);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float stepped = ndl > 0.45 ? 1.0 : (ndl > 0.0 ? 0.72 : 0.42);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * stepped;

	vec3 half_vec = normalize(VIEW + LIGHT);
	float spec_dot = max(dot(NORMAL, half_vec), 0.0);
	float crisp_spec = step(0.96, pow(spec_dot, 48.0));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * crisp_spec * 0.75;
}
