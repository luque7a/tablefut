shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec3 grass_color_light : source_color = vec3(0.24, 0.68, 0.28);
uniform vec3 grass_color_dark : source_color = vec3(0.18, 0.57, 0.23);
uniform vec3 wear_color : source_color = vec3(0.46, 0.45, 0.24);
uniform float cross_stripe_strength = 0.06;
uniform float grain_strength = 0.025;
uniform float wear_strength = 0.16;
uniform vec2 field_min = vec2(-0.5, -0.5);
uniform vec2 field_size = vec2(23.0, 13.0);

uniform vec4 cast_shadow_tint : source_color = vec4(0.48, 0.62, 0.56, 1.0);
uniform float cast_shadow_strength : hint_range(0.0, 1.0) = 0.44;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 pitch_xy = field_min + UV * field_size;
	float col_x = pitch_xy.x + 0.5;
	float row_y = pitch_xy.y + 0.5;

	float col_even = mod(floor(col_x), 2.0);
	float fw = max(fwidth(col_x), 0.015);
	float f_frac = fract(col_x);
	float edge_blend = smoothstep(0.0, fw, f_frac) * (1.0 - smoothstep(1.0 - fw, 1.0, f_frac));
	float band_mask = mix(0.5, 1.0 - col_even, edge_blend);

	float row_even = mod(floor(row_y), 2.0);
	float cross_cut = mix(-cross_stripe_strength, cross_stripe_strength, row_even);

	vec3 base_turf = mix(grass_color_dark, grass_color_light, band_mask);
	base_turf *= (1.0 + cross_cut * 0.45);

	// Tactile miniature matte grain
	float grain = hash12(floor(pitch_xy * 26.0)) - 0.5;
	base_turf += vec3(grain * grain_strength);

	// Subtle goalmouth wear
	float d_left = length((pitch_xy - vec2(0.1, 6.0)) * vec2(1.15, 0.55));
	float d_right = length((pitch_xy - vec2(21.9, 6.0)) * vec2(1.15, 0.55));
	float wear = (1.0 - smoothstep(0.35, 1.75, d_left)) + (1.0 - smoothstep(0.35, 1.75, d_right));
	wear = clamp(wear, 0.0, 1.0) * wear_strength;
	base_turf = mix(base_turf, wear_color, wear);

	vec2 edge_uv = abs(UV - vec2(0.5)) * 2.0;
	float edge_dim = smoothstep(0.90, 1.02, max(edge_uv.x, edge_uv.y));
	base_turf *= (1.0 - edge_dim * 0.08);

	ALBEDO = clamp(base_turf, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Clean matte flat pitch keeping cast shadows crisp & graphic like tabletop reference
		float cast_band = smoothstep(0.45, 0.55, ATTENUATION);
		vec3 shadow_factor = mix(vec3(1.0), cast_shadow_tint.rgb, cast_shadow_strength);
		vec3 cel_factor = mix(shadow_factor, vec3(1.0), cast_band);
		vec3 key_light = (LIGHT_COLOR / PI) * light_scale;
		DIFFUSE_LIGHT += cel_factor * key_light;
	}
}
