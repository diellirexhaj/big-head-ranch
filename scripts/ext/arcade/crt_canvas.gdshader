shader_type canvas_item;
#include "crt_inc.gdshaderinc"
uniform sampler2D screen : filter_nearest, source_color;
void fragment() {
	COLOR = vec4(crt_look(screen, UV, TIME, 0.11, 120.0), 1.0);
}
