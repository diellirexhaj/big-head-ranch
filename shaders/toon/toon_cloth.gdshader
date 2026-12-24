// Big Head Ranch - cloth for character outfits: the same soft toon light as toon.gdshader
// (shared toon_common include) plus simple woven patterns in the body's own space (metres,
// +Y up from the feet, +Z forward), so a pattern stays put on the character as it walks.
// pattern: 0 plain, 1 stripes, 2 checks (buffalo plaid), 3 knit (Christmas sweater rows),
//          4 racing stripe, 5 pinstripes, 6 polka dots
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/toon/toon_common.gdshaderinc"

uniform int pattern = 0;
uniform vec4 pat_color : source_color = vec4(1.0);
uniform vec4 pat_color2 : source_color = vec4(1.0);
uniform mat4 to_body = mat4(1.0);

global uniform float g_night;

varying vec3 v_bp;

void vertex() {
	v_bp = (to_body * vec4(VERTEX, 1.0)).xyz;
}

float cloth_mask(vec3 p, out float second) {
	second = 0.0;
	float u = atan(p.x, p.z) * 0.17;   // metres around the body
	if (pattern == 1) {
		return step(0.5, fract(p.y * 8.0));
	} else if (pattern == 2) {
		float a = step(0.5, fract(p.y * 6.0));
		float b = step(0.5, fract(u * 6.0 + 0.25));
		return (a + b) * 0.5;
	} else if (pattern == 3) {
		float yy = fract(p.y / 0.24);
		float zz = abs(fract(u * 16.0) - 0.5) * 0.22;
		float zig = 1.0 - step(0.035, abs(yy - 0.3 - zz));
		float band = step(0.82, yy) * step(yy, 0.95);
		vec2 c = vec2(fract(u * 12.0), fract(p.y / 0.24 * 2.0 + 0.1));
		float dots = (1.0 - step(0.18, length(c - vec2(0.5)))) * step(yy, 0.62) * step(0.48, yy);
		second = dots;
		return max(zig, band);
	} else if (pattern == 4) {
		return 1.0 - step(0.035, abs(p.x));
	} else if (pattern == 5) {
		return 1.0 - step(0.006, abs(fract(u * 18.0) - 0.5) / 18.0);
	} else if (pattern == 6) {
		vec2 c = vec2(fract(u * 9.0 + floor(p.y * 9.0) * 0.5), fract(p.y * 9.0));
		return 1.0 - step(0.22, length(c - vec2(0.5)));
	}
	return 0.0;
}

void fragment() {
	vec3 base = albedo.rgb;
	if (pattern > 0) {
		float second;
		float m = cloth_mask(v_bp, second);
		base = mix(base, pat_color.rgb, m);
		base = mix(base, pat_color2.rgb, second);
		if (pattern == 3) {
			// knitted texture: tiny rows of stitches
			float u = atan(v_bp.x, v_bp.z) * 0.17;
			float st = step(0.5, fract(u * 70.0 + abs(fract(v_bp.y * 45.0) - 0.5) * 1.6));
			base *= 0.93 + 0.07 * st;
		}
	}
	float snow;
	float up;
	ALBEDO = toon_surface(base, NORMAL, VERTEX, INV_VIEW_MATRIX, snow, up);
	v_snow = snow;
	v_up = up;
	vec3 extra_em = vec3(0.0);
	if (rim_strength > 0.0) {
		float fr = smoothstep(0.55, 1.0, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		vec3 sky_tint = mix(vec3(0.19, 0.22, 0.30), vec3(0.07, 0.11, 0.26), g_night);
		extra_em += sky_tint * fr * rim_strength * 2.0 * (0.45 + 0.55 * clamp(up * 0.5 + 0.5, 0.0, 1.0));
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.2;
	EMISSION = extra_em;
}
