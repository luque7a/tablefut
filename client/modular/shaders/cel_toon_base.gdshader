shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 albedo_color : source_color = vec4(0.95, 0.76, 0.61, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_texture = false;

uniform vec4 shadow_tint : source_color = vec4(0.62, 0.64, 0.76, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.38;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	if (use_texture) {
		vec4 tex_col = texture(albedo_tex, UV);
		if (tex_col.a < 0.45) {
			discard;
		}
		ALBEDO = tex_col.rgb;
	} else {
		ALBEDO = albedo_color.rgb;
	}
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
