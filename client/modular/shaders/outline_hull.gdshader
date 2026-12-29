shader_type spatial;
render_mode cull_front, unshaded;

uniform vec4 outline_color : source_color = vec4(0.04, 0.04, 0.04, 1.0);
uniform float outline_width : hint_range(0.0, 0.05) = 0.018;

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	if (outline_width <= 0.0001) {
		discard;
	}
	ALBEDO = outline_color.rgb;
}
