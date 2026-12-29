shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 base_color : source_color = vec4(0.18, 0.13, 0.10, 1.0);
uniform vec4 tip_color : source_color = vec4(0.36, 0.24, 0.16, 1.0);
uniform float gradient_height : hint_range(-0.5, 0.6) = 0.16;
uniform float gradient_softness : hint_range(0.005, 0.35) = 0.08;

uniform vec4 shadow_tint : source_color = vec4(0.58, 0.62, 0.76, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.40;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_softness : hint_range(0.001, 0.08) = 0.015;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float grad_t = smoothstep(
		gradient_height - gradient_softness,
		gradient_height + gradient_softness,
		v_local_y
	);
	ALBEDO = mix(base_color.rgb, tip_color.rgb, grad_t);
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
