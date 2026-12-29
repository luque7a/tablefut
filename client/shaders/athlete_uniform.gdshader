shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 primary_color : source_color = vec4(0.16, 0.45, 0.92, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.95, 0.95, 0.95, 1.0);
uniform int pattern_mode = 0; // 0 = solid, 1 = vertical_stripes, 2 = horizontal_hoops, 3 = diagonal_sash, 4 = color_block

uniform vec4 shadow_tint : source_color = vec4(0.60, 0.64, 0.78, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.40;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_softness : hint_range(0.001, 0.08) = 0.015;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	vec3 col = primary_color.rgb;
	float u = UV.x;
	float v = UV.y;

	if (pattern_mode == 1) {
		float stripe_val = fract(u * 6.0);
		float mask = step(0.5, stripe_val);
		col = mix(primary_color.rgb, secondary_color.rgb, mask);
	} else if (pattern_mode == 2) {
		float hoop_val = fract(v * 4.5);
		float mask = step(0.55, hoop_val);
		col = mix(primary_color.rgb, secondary_color.rgb, mask);
	} else if (pattern_mode == 3) {
		float diag = abs(fract(u + v * 0.75) - 0.5);
		float mask = 1.0 - smoothstep(0.10, 0.14, diag);
		col = mix(primary_color.rgb, secondary_color.rgb, mask);
	} else if (pattern_mode == 4) {
		float mask = step(0.5, abs(u - 0.5) * 2.0);
		col = mix(primary_color.rgb, secondary_color.rgb, mask);
	} else {
		float collar_mask = 1.0 - smoothstep(0.10, 0.16, v);
		col = mix(primary_color.rgb, secondary_color.rgb, collar_mask * 0.85);
	}

	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndotl = dot(NORMAL, LIGHT);
		float term_band = smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl);
		float cast_band = smoothstep(0.45, 0.55, ATTENUATION);
		float lit_band = term_band * cast_band;

		vec3 shadow_factor = mix(vec3(1.0), shadow_tint.rgb, shadow_strength);
		vec3 cel_factor = mix(shadow_factor, vec3(1.0), lit_band);
		vec3 key_light = (LIGHT_COLOR / PI) * light_scale;

		DIFFUSE_LIGHT += cel_factor * key_light;
	}
}
