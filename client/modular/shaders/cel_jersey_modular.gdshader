shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 primary_color : source_color = vec4(0.14, 0.48, 0.92, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.96, 0.97, 0.98, 1.0);
uniform vec4 accent_color : source_color = vec4(0.96, 0.72, 0.10, 1.0);
uniform int pattern_id : hint_range(0, 7) = 0;

uniform vec4 shadow_tint : source_color = vec4(0.60, 0.64, 0.78, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.40;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

float aa_step(float edge, float val) {
	float w = max(fwidth(val), 0.0015);
	return smoothstep(edge - w, edge + w, val);
}

void fragment() {
	float u = fract(UV.x);
	// Flip V so glTF's inverted UV keeps hem at bottom and collar at top
	float v = 1.0 - clamp(UV.y, 0.0, 1.0);
	vec3 col = primary_color.rgb;

	// Centered distance from front (+Y at u=0.5) and back (-Y at u=0/1)
	float dist_front = abs(u - 0.5);
	float dist_back = min(u, 1.0 - u);
	float dist_side = abs(min(abs(u - 0.25), abs(u - 0.75)));

	if (pattern_id == 0) {
		// 0: Solid with slim contrasting collar & hem trim
		float hem = 1.0 - aa_step(0.07, v);
		float collar = aa_step(0.94, v);
		col = mix(col, secondary_color.rgb, max(hem, collar));
	} else if (pattern_id == 1) {
		// 1: Diagonal sash with thin accent border
		float s_pos = (u - 0.5) * 2.0;
		float diag = abs(s_pos - (v - 0.5) * 0.95);
		float band = 1.0 - aa_step(0.16, diag);
		float edge = (1.0 - aa_step(0.20, diag)) * (1.0 - band);
		col = mix(col, secondary_color.rgb, band);
		col = mix(col, accent_color.rgb, edge);
	} else if (pattern_id == 2) {
		// 2: Vertical stripes (symmetric periodic phase avoids wrap-around shimmer)
		float stripe_phase = abs(fract(u * 8.0) - 0.5);
		float fw_u = max(fwidth(u * 8.0), 0.002);
		float stripe = smoothstep(0.25 - fw_u, 0.25 + fw_u, stripe_phase);
		col = mix(col, secondary_color.rgb, stripe);
	} else if (pattern_id == 3) {
		// 3: Horizontal hoops (symmetric periodic phase avoids wrap-around shimmer)
		float hoop_phase = abs(fract(v * 4.0) - 0.5);
		float fw_v = max(fwidth(v * 4.0), 0.002);
		float hoop = smoothstep(0.25 - fw_v, 0.25 + fw_v, hoop_phase);
		col = mix(col, secondary_color.rgb, hoop);
	} else if (pattern_id == 4) {
		// 4: Vertical half-and-half split
		float half_mask = aa_step(0.5, u);
		col = mix(primary_color.rgb, secondary_color.rgb, half_mask);
		float mid_pip = 1.0 - aa_step(0.015, min(dist_front, dist_back));
		col = mix(col, accent_color.rgb, mid_pip);
	} else if (pattern_id == 5) {
		// 5: Contrasting sleeves / Raglan flanks
		float flank = 1.0 - aa_step(0.15, dist_side);
		float raglan_top = aa_step(0.76, v) * (1.0 - aa_step(0.22, dist_side));
		col = mix(col, secondary_color.rgb, max(flank, raglan_top));
		float seam = (1.0 - aa_step(0.17, dist_side)) * (1.0 - flank);
		col = mix(col, accent_color.rgb, seam * aa_step(0.15, v));
	} else if (pattern_id == 6) {
		// 6: Single horizontal chest band
		float band = aa_step(0.46, v) * (1.0 - aa_step(0.68, v));
		float trim_top = aa_step(0.68, v) * (1.0 - aa_step(0.72, v));
		float trim_bot = aa_step(0.42, v) * (1.0 - aa_step(0.46, v));
		col = mix(col, secondary_color.rgb, band);
		col = mix(col, accent_color.rgb, max(trim_top, trim_bot));
	} else {
		// 7: Chest Chevron / V
		float x_sym = min(dist_front, dist_back) * 4.0;
		float v_line = abs((v - 0.36) - x_sym * 0.42);
		float chev = 1.0 - aa_step(0.11, v_line);
		float trim = (1.0 - aa_step(0.145, v_line)) * (1.0 - chev);
		col = mix(col, secondary_color.rgb, chev);
		col = mix(col, accent_color.rgb, trim);
	}

	// Slim crisp collar rim across all patterns (leaves ample room above chest number)
	float top_rim = aa_step(0.96, v);
	col = mix(col, secondary_color.rgb, top_rim * 0.78);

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
