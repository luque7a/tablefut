shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 panel_white : source_color = vec4(0.97, 0.97, 0.96, 1.0);
uniform vec4 panel_dark : source_color = vec4(0.14, 0.15, 0.19, 1.0);
uniform vec4 seam_color : source_color = vec4(0.55, 0.57, 0.62, 1.0);
uniform float patch_radius = 0.855; // dot threshold for 12 crisp pentagon patches

uniform vec4 shadow_tint : source_color = vec4(0.62, 0.66, 0.78, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.36;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_softness : hint_range(0.001, 0.08) = 0.015;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

varying vec3 v_local_dir;

void vertex() {
	v_local_dir = normalize(VERTEX);
}

void fragment() {
	vec3 p = normalize(v_local_dir);
	float phi = 1.61803399;
	float inv_len = inversesqrt(1.0 + phi * phi);
	float a = inv_len;
	float b = phi * inv_len;

	// 12 icosahedron vertices give classic 12-pentagon soccer ball layout
	float max_d = -1.0;
	max_d = max(max_d, dot(p, vec3( 0.0,  a,  b)));
	max_d = max(max_d, dot(p, vec3( 0.0, -a,  b)));
	max_d = max(max_d, dot(p, vec3( 0.0,  a, -b)));
	max_d = max(max_d, dot(p, vec3( 0.0, -a, -b)));
	max_d = max(max_d, dot(p, vec3( a,  b,  0.0)));
	max_d = max(max_d, dot(p, vec3(-a,  b,  0.0)));
	max_d = max(max_d, dot(p, vec3( a, -b,  0.0)));
	max_d = max(max_d, dot(p, vec3(-a, -b,  0.0)));
	max_d = max(max_d, dot(p, vec3( b,  0.0,  a)));
	max_d = max(max_d, dot(p, vec3(-b,  0.0,  a)));
	max_d = max(max_d, dot(p, vec3( b,  0.0, -a)));
	max_d = max(max_d, dot(p, vec3(-b,  0.0, -a)));

	float patch_mask = smoothstep(patch_radius - 0.012, patch_radius + 0.012, max_d);
	float seam_ring = smoothstep(patch_radius - 0.024, patch_radius - 0.012, max_d) * (1.0 - patch_mask);
	vec3 col = mix(panel_white.rgb, seam_color.rgb, seam_ring * 0.55);
	col = mix(col, panel_dark.rgb, patch_mask);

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
