// Big Head Ranch - car window glass (every vehicle: Kenney car-kit cabins and the project-made models).
// From OUTSIDE it reads as a pane of glass, not a hole: a dark blue-grey tint you can still make the
// driver out through, a soft sky sheen that grows at a glancing angle, one soft reflection line that
// slides over the pane as you walk around, and a small sun glint. The far-side windows are seen through
// the near ones with the same tint, so you never look straight through the whole car.
// From INSIDE (the camera stands in the glass box, i.e. first person in the seat) it is almost clear.
// Dims with the daylight like the rest (lit by the sun, sheen fades with g_night).
// Toon.glass_mat() hands out the one shared material; Toon.fit_glass() sets the box per vehicle.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.09, 0.13, 0.18, 1.0);
uniform vec4 sheen : source_color = vec4(0.78, 0.87, 0.97, 1.0);
uniform float alpha_face = 0.7;
uniform float alpha_edge = 0.93;
uniform float line_period = 2.6;   // metres between reflection lines
// cabin box in the mesh's own space (the camera inside it = looking out of the car)
instance uniform vec3 cab_min = vec3(0.0);
instance uniform vec3 cab_max = vec3(0.0);
global uniform float g_night;

varying vec3 world_pos;
varying flat float cam_inside;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	bool inside = all(greaterThan(cam, cab_min)) && all(lessThan(cam, cab_max)) && cab_max.x > cab_min.x;
	cam_inside = inside ? 1.0 : 0.0;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(abs(dot(n, normalize(VIEW))), 0.0, 1.0);
	float f = pow(1.0 - facing, 2.0);
	// world-space reflection direction: panes that look up at the sky (windscreens) get more sheen
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 vd = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 r = reflect(vd, wn);
	float sky = smoothstep(-0.15, 0.7, r.y);
	// the reflection line: a soft diagonal stripe (plus a thin partner) that moves with the view
	vec3 rel = world_pos - NODE_POSITION_WORLD;
	float s = (rel.x + rel.z) * 0.5 + rel.y * 1.15 + (r.x + r.z) * 0.25;
	float ph = fract(s / line_period);
	float wide = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.08, 0.15, ph));
	float thin = smoothstep(0.19, 0.205, ph) * (1.0 - smoothstep(0.215, 0.235, ph));
	float line = wide * 0.85 + thin * 0.6;
	float day = 1.0 - clamp(g_night, 0.0, 1.0) * 0.85;
	if (cam_inside > 0.5) {
		// looking out from the seat: keep the view clear, just a light tint and a faint line
		ALBEDO = mix(tint.rgb, sheen.rgb, 0.3);
		ALPHA = 0.08 + line * 0.05 * day;
		ROUGHNESS = 0.3;
		SPECULAR = 0.2;
	} else {
		float sh = clamp(f * 0.5 + sky * 0.1, 0.0, 1.0);
		ALBEDO = mix(tint.rgb, sheen.rgb, sh);
		EMISSION = sheen.rgb * (sky * 0.04 + line * 0.3) * day;
		ALPHA = clamp(mix(alpha_face, alpha_edge, f) + line * 0.22, 0.0, 0.97);
		if (!FRONT_FACING) {
			ALPHA = min(ALPHA + 0.2, 0.97);  // a far-side pane seen through the car: tinted, not a hole
		}
		ROUGHNESS = 0.24;
		SPECULAR = 0.3;
	}
}
