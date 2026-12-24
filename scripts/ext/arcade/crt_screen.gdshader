shader_type spatial;
render_mode unshaded;
#include "crt_inc.gdshaderinc"
uniform sampler2D screen : filter_nearest, source_color;
uniform float power = 1.0;
void fragment() {
	ALBEDO = crt_look(screen, UV, TIME, 0.10, 120.0) * power;
}
