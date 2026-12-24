shader_type spatial;
render_mode unshaded, cull_back;
// Lit machine screens and the painted wheel face of The Lucky Reindeer (they glow a little, like a lamp-lit sign).
uniform sampler2D screen : filter_linear, source_color;
uniform bool cut_alpha = false;
uniform float power = 0.92;
void fragment() {
	vec4 c = texture(screen, UV);
	if (cut_alpha && c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * power;
}
