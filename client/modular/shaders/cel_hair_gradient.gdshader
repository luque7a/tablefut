shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 root_color : source_color = vec4(0.18, 0.10, 0.05, 1.0);
uniform vec4 tip_color : source_color = vec4(0.52, 0.30, 0.14, 1.0);
uniform float gradient_pos : hint_range(0.0, 1.0) = 0.45;
uniform float gradient_softness : hint_range(0.01, 0.5) = 0.18;

uniform vec4 shadow_tint : source_color = vec4(0.58, 0.62, 0.76, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.40;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	// Flip V so glTF's inverted UV maps 0.0 = root/bottom -> 1.0 = tip/top
	float v = 1.0 - clamp(UV.y, 0.0, 1.0);
	float t = smoothstep(gradient_pos - gradient_softness, gradient_pos + gradient_softness, v);
	ALBEDO = mix(root_color.rgb, tip_color.rgb, t);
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
