shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 primary_color : source_color = vec4(0.14, 0.48, 0.92, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.96, 0.97, 0.98, 1.0);
uniform vec4 number_color : source_color = vec4(0.98, 0.98, 0.99, 1.0);
uniform int pattern_mode = 0; // 0=solid, 1=vertical_stripes, 2=horizontal_hoops, 3=diagonal_sash, 4=color_block(GK), 5=halves, 6=chest_band, 7=chevron, 8=raglan_sleeves

uniform sampler2D digits_atlas : source_color, filter_linear_mipmap, repeat_disable; // Strip 10x1 (0..9)
uniform int jersey_number = 10; // 0..99
uniform float torso_half_height = 0.115;
uniform float torso_radius = 0.165;

uniform vec4 shadow_tint : source_color = vec4(0.60, 0.64, 0.78, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.40;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_softness : hint_range(0.001, 0.08) = 0.015;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = NORMAL;
}

float sample_digit(int digit, vec2 local_uv) {
	if (local_uv.x < 0.0 || local_uv.x > 1.0 || local_uv.y < 0.0 || local_uv.y > 1.0) {
		return 0.0;
	}
	float u = (float(clamp(digit, 0, 9)) + clamp(local_uv.x, 0.01, 0.99)) / 10.0;
	return texture(digits_atlas, vec2(u, clamp(local_uv.y, 0.01, 0.99))).a;
}

float sample_jersey_number(int num, vec2 panel_uv) {
	int clamped = clamp(num, 0, 99);
	if (clamped < 10) {
		vec2 d_uv = vec2((panel_uv.x - 0.24) / 0.52, panel_uv.y);
		return sample_digit(clamped, d_uv);
	}
	int tens = clamped / 10;
	int ones = clamped - tens * 10;
	vec2 left_uv = vec2((panel_uv.x - 0.05) / 0.44, panel_uv.y);
	vec2 right_uv = vec2((panel_uv.x - 0.51) / 0.44, panel_uv.y);
	return max(sample_digit(tens, left_uv), sample_digit(ones, right_uv));
}

void fragment() {
	vec3 col = primary_color.rgb;
	float h_norm = clamp((v_local_pos.y + torso_half_height) / (2.0 * torso_half_height), 0.0, 1.0);
	float angle_u = atan(v_local_pos.z, v_local_pos.x) / (2.0 * PI) + 0.5;

	if (pattern_mode == 1) {
		float stripe_mask = step(0.5, fract(angle_u * 6.0));
		col = mix(primary_color.rgb, secondary_color.rgb, stripe_mask);
	} else if (pattern_mode == 2) {
		float hoop_mask = step(0.55, fract(h_norm * 3.0));
		col = mix(primary_color.rgb, secondary_color.rgb, hoop_mask);
	} else if (pattern_mode == 3) {
		// Seam-free diagonal sash wrapping smoothly across front, sides & back
		float z_norm = v_local_pos.z / max(length(v_local_pos.xz), 0.001);
		float diag = abs(-z_norm - (h_norm * 2.0 - 1.0) * 0.85);
		float sash_mask = 1.0 - smoothstep(0.19, 0.23, diag);
		col = mix(primary_color.rgb, secondary_color.rgb, sash_mask);
	} else if (pattern_mode == 4) {
		float panel_mask = step(0.56, abs(v_local_pos.z) / torso_radius);
		col = mix(primary_color.rgb, secondary_color.rgb, panel_mask);
	} else if (pattern_mode == 5) {
		// Half-and-half: clean vertical split left/right
		float half_mask = step(0.0, v_local_pos.z);
		col = mix(primary_color.rgb, secondary_color.rgb, half_mask);
	} else if (pattern_mode == 6) {
		// Single horizontal chest band
		float band_mask = smoothstep(0.44, 0.48, h_norm) * (1.0 - smoothstep(0.60, 0.64, h_norm));
		col = mix(primary_color.rgb, secondary_color.rgb, band_mask);
	} else if (pattern_mode == 7) {
		// Chest chevron (V) symmetric about the front center
		float a = angle_u - 0.5;
		a -= floor(a + 0.5);
		float x_sym = abs(a) * 4.0;
		float v_line = abs((h_norm - 0.30) - x_sym * 0.28);
		float chev_mask = 1.0 - smoothstep(0.09, 0.13, v_line);
		col = mix(primary_color.rgb, secondary_color.rgb, chev_mask);
	} else if (pattern_mode == 8) {
		// Raglan: contrasting shoulder yoke across the top of the torso
		float yoke = smoothstep(0.70, 0.78, h_norm);
		col = mix(primary_color.rgb, secondary_color.rgb, yoke);
	}

	// Clean rounded crewneck collar trim at top opening (slight U-dip at front chest)
	if (abs(v_local_normal.y) < 0.5) {
		float z_ratio = abs(v_local_pos.z) / max(length(v_local_pos.xz), 0.001);
		float front_dip = (v_local_pos.x > 0.0 ? 0.045 : 0.0) * (1.0 - smoothstep(0.0, 0.55, z_ratio));
		float collar_mask = smoothstep(0.86 - front_dip, 0.90 - front_dip, h_norm);
		col = mix(col, secondary_color.rgb, collar_mask);
	} else if (v_local_normal.y > 0.5) {
		col = secondary_color.rgb;
	}

	// High-contrast jersey number 0-99 on front (+X) and back (-X) side walls only (never caps)
	if (abs(v_local_normal.y) < 0.5 && abs(v_local_pos.x) > torso_radius * 0.35) {
		float is_front = v_local_pos.x > 0.0 ? 1.0 : 0.0;
		float yaw = is_front > 0.5
			? atan(-v_local_pos.z, v_local_pos.x)
			: atan(v_local_pos.z, -v_local_pos.x);
		float half_span = (clamp(jersey_number, 0, 99) < 10) ? 0.42 : 0.54;
		float u_panel = yaw / (2.0 * half_span) + 0.5;
		float v_panel = 1.0 - (h_norm - 0.16) / 0.58;
		if (u_panel >= 0.0 && u_panel <= 1.0 && v_panel >= 0.0 && v_panel <= 1.0) {
			float num_alpha = sample_jersey_number(jersey_number, vec2(u_panel, v_panel));
			col = mix(col, number_color.rgb, num_alpha);
		}
	}

	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndotl = dot(NORMAL, LIGHT);
		float term_band = step(cel_threshold, ndotl);
		float cast_band = step(0.5, ATTENUATION);
		float lit_band = term_band * cast_band;

		vec3 shadow_factor = mix(vec3(1.0), shadow_tint.rgb, shadow_strength);
		vec3 cel_factor = mix(shadow_factor, vec3(1.0), lit_band);
		vec3 key_light = (LIGHT_COLOR / PI) * light_scale;

		DIFFUSE_LIGHT += cel_factor * key_light;
	}
}
