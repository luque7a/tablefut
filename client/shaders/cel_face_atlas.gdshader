shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;

uniform vec4 skin_color : source_color = vec4(0.95, 0.78, 0.64, 1.0);
uniform vec4 blush_color : source_color = vec4(0.95, 0.54, 0.48, 0.65);
uniform bool show_blush = true;

uniform sampler2D face_atlas : source_color, filter_linear, repeat_disable;
uniform int expression_id = 0;       // Col: 0=neutral, 1=focused, 2=slide, 3=save, 4=goal
uniform int face_style = 0;          // Row: 0=round, 1=sharp_brows, 2=cheerful, 3=lashes
uniform float atlas_cols = 5.0;
uniform float atlas_rows = 4.0;
uniform vec2 face_scale = vec2(1.12, 1.02);
uniform vec2 face_offset = vec2(0.0, -0.10);

uniform int bandage_mode = 0;        // 0=none, 1=nose, 2=left_cheek, 3=right_cheek
uniform vec4 bandage_color : source_color = vec4(0.96, 0.87, 0.74, 1.0);
uniform vec4 bandage_pad_color : source_color = vec4(0.89, 0.77, 0.62, 1.0);

uniform vec4 shadow_tint : source_color = vec4(0.68, 0.64, 0.74, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.34;
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_softness : hint_range(0.001, 0.08) = 0.015;
uniform float light_scale : hint_range(0.5, 1.5) = 1.0;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

float sd_rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void fragment() {
	vec3 col = skin_color.rgb;
	vec3 dir = normalize(v_local_pos);

	// Uniform spherical yaw/pitch projection on front hemisphere (+X local = forward, +Z = right, -Z = left)
	if (dir.x > 0.18) {
		float yaw = atan(-dir.z, dir.x);
		float pitch = asin(clamp(dir.y, -1.0, 1.0));
		vec2 face_uv = vec2(
			yaw / face_scale.x + 0.5 + face_offset.x,
			-(pitch - face_offset.y) / face_scale.y + 0.5
		);

		if (face_uv.x >= 0.0 && face_uv.x <= 1.0 && face_uv.y >= 0.0 && face_uv.y <= 1.0) {
			if (show_blush) {
				float d_l = length((face_uv - vec2(0.21, 0.63)) * vec2(1.0, 1.25));
				float d_r = length((face_uv - vec2(0.79, 0.63)) * vec2(1.0, 1.25));
				float b_mask = max(1.0 - smoothstep(0.075, 0.105, d_l), 1.0 - smoothstep(0.075, 0.105, d_r));
				col = mix(col, blush_color.rgb, b_mask * blush_color.a);
			}

			vec2 cell_size = vec2(1.0 / atlas_cols, 1.0 / atlas_rows);
			vec2 cell_origin = vec2(float(clamp(expression_id, 0, 4)), float(clamp(face_style, 0, 3))) * cell_size;
			vec2 clamped_uv = clamp(face_uv, vec2(0.01), vec2(0.99));
			vec4 decal = texture(face_atlas, cell_origin + clamped_uv * cell_size);
			col = mix(col, decal.rgb, decal.a);

			if (bandage_mode > 0) {
				vec2 bp = vec2(0.0);
				float ang = 0.0;
				vec2 b_half = vec2(0.095, 0.042);
				if (bandage_mode == 1) {
					bp = face_uv - vec2(0.50, 0.55);
					ang = 0.0;
				} else if (bandage_mode == 2) {
					bp = face_uv - vec2(0.24, 0.67);
					ang = -0.35;
				} else {
					bp = face_uv - vec2(0.76, 0.67);
					ang = 0.35;
				}
				float c = cos(ang);
				float s = sin(ang);
				vec2 rp = mat2(vec2(c, -s), vec2(s, c)) * bp;
				float d_outer = sd_rounded_box(rp, b_half, 0.025);
				float d_pad = sd_rounded_box(rp, b_half * vec2(0.42, 0.72), 0.008);
				float m_outer = 1.0 - smoothstep(-0.005, 0.006, d_outer);
				float m_pad = 1.0 - smoothstep(-0.004, 0.005, d_pad);
				vec3 b_col = mix(bandage_color.rgb, bandage_pad_color.rgb, m_pad);
				col = mix(col, b_col, m_outer);
			}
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
		float term_band = smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl);
		float cast_band = smoothstep(0.45, 0.55, ATTENUATION);
		float lit_band = term_band * cast_band;

		vec3 shadow_factor = mix(vec3(1.0), shadow_tint.rgb, shadow_strength);
		vec3 cel_factor = mix(shadow_factor, vec3(1.0), lit_band);
		vec3 key_light = (LIGHT_COLOR / PI) * light_scale;

		DIFFUSE_LIGHT += cel_factor * key_light;
	}
}
