shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;

// Full-screen depth + color Sobel ink-outline post-processing shader
// Compatible with both Godot 4.3 Forward+ and WebGL2 (gl_compatibility).
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

uniform vec4 outline_color : source_color = vec4(0.06, 0.05, 0.09, 1.0);
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.25;
uniform float depth_threshold : hint_range(0.001, 0.5) = 0.045;
uniform float color_threshold : hint_range(0.05, 2.0) = 0.38;
uniform float outline_opacity : hint_range(0.0, 1.0) = 0.88;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linearize_depth(float raw_depth, mat4 inv_proj, vec2 suv) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_depth);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	view.xyz /= max(abs(view.w), 0.0001);
	return -view.z;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 texel = outline_thickness / VIEWPORT_SIZE;
	vec3 base_col = texture(screen_texture, uv).rgb;
	float center_raw_d = texture(depth_texture, uv).r;

	// Skip distant skybox pixels so clouds/horizon remain clean
	if (center_raw_d <= 0.00001 || center_raw_d >= 0.99995) {
		ALBEDO = base_col;
		ALPHA = 1.0;
	} else {
		float center_d = linearize_depth(center_raw_d, INV_PROJECTION_MATRIX, uv);

		vec2 offsets[8] = vec2[](
			vec2(-1.0, -1.0), vec2(0.0, -1.0), vec2(1.0, -1.0),
			vec2(-1.0,  0.0),                  vec2(1.0,  0.0),
			vec2(-1.0,  1.0), vec2(0.0,  1.0), vec2(1.0,  1.0)
		);

		float d_samples[8];
		vec3 c_samples[8];
		for (int i = 0; i < 8; i++) {
			vec2 suv = uv + offsets[i] * texel;
			d_samples[i] = linearize_depth(texture(depth_texture, suv).r, INV_PROJECTION_MATRIX, suv);
			c_samples[i] = texture(screen_texture, suv).rgb;
		}

		// Sobel depth gradient normalized by view distance
		float gx_d = -d_samples[0] + d_samples[2] - 2.0 * d_samples[3] + 2.0 * d_samples[4] - d_samples[5] + d_samples[7];
		float gy_d = -d_samples[0] - 2.0 * d_samples[1] - d_samples[2] + d_samples[5] + 2.0 * d_samples[6] + d_samples[7];
		float depth_edge = sqrt(gx_d * gx_d + gy_d * gy_d) / max(center_d, 1.0);

		// Sobel color contrast gradient (WebGL2 + Forward+ safe)
		vec3 gx_c = -c_samples[0] + c_samples[2] - 2.0 * c_samples[3] + 2.0 * c_samples[4] - c_samples[5] + c_samples[7];
		vec3 gy_c = -c_samples[0] - 2.0 * c_samples[1] - c_samples[2] + c_samples[5] + 2.0 * c_samples[6] + c_samples[7];
		float color_edge = length(gx_c) + length(gy_c);

		float edge_d_mask = smoothstep(depth_threshold, depth_threshold * 2.2, depth_edge);
		float edge_c_mask = smoothstep(color_threshold, color_threshold * 1.8, color_edge);
		float ink_mask = clamp(max(edge_d_mask, edge_c_mask * 0.65) * outline_opacity, 0.0, 1.0);

		ALBEDO = mix(base_col, outline_color.rgb, ink_mask);
		ALPHA = 1.0;
	}
}
