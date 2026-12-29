shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

uniform vec3 net_color : source_color = vec3(0.95, 0.96, 0.98);
uniform float cell_density = 14.0;
uniform float thread_width = 0.12;
uniform float base_alpha = 0.72;

void fragment() {
	vec2 grid_uv = fract(UV * cell_density);
	float dist_x = min(grid_uv.x, 1.0 - grid_uv.x);
	float dist_y = min(grid_uv.y, 1.0 - grid_uv.y);
	float thread_x = 1.0 - smoothstep(thread_width * 0.6, thread_width * 1.2, dist_x);
	float thread_y = 1.0 - smoothstep(thread_width * 0.6, thread_width * 1.2, dist_y);
	float thread_mask = clamp(max(thread_x, thread_y), 0.0, 1.0);

	ALBEDO = net_color;
	ALPHA = mix(0.05, base_alpha, thread_mask);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (LIGHT_COLOR / PI) * 0.96;
	}
}
