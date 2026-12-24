// Big Head Ranch - the far trees of the new map (map package B, scripts/mapplan/plan_forest.gd): the same toon
// light as toon.gdshader (toon_common), vertex colours, no snow layer (the colours carry it), and one extra rule:
// an instance whose chunk is nearer than hide_r to the camera is not drawn (its chunk shows the real model then).
// INSTANCE_CUSTOM.xyz = the middle of that chunk's real-model box, the very point the engine measures the
// chunk's visibility range from, so the swap is exact. This lets one MultiMesh hold the far trees of a 400 m
// block instead of one per 100 m chunk (a few dozen draws for the whole valley instead of hundreds).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/toon/toon_common.gdshaderinc"

uniform float hide_r = 145.0;

void vertex() {
	if (distance(CAMERA_POSITION_WORLD, INSTANCE_CUSTOM.xyz) < hide_r) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	float snow;
	float up;
	ALBEDO = toon_surface_k(base, NORMAL, VERTEX, INV_VIEW_MATRIX, 0.0, snow, up);
	v_snow = snow;
	v_up = up;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.2;
}
