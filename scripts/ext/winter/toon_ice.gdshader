// Big Head Ranch - winter seat copy of the shared toon ice (gfx seat recipe, gfx_ice_water/README.md)
// plus two rink extras that are OFF by default: skate scratches and soft mirrored string lights.
// Big Head Ranch - frozen water: pond, lake, ice rink, frozen river.
// Opaque and cheap on purpose: no transparency, no screen reads, no textures. The pattern comes from
// the world position, so ONE material serves every ice surface in the game (use Toon.ice_mat()).
// Lighting is the shared toon light, the soft reflection is the sky itself (free).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/toon/toon_common.gdshaderinc"

// dark, clear ice you can look into
uniform vec4 ice_clear : source_color = vec4(0.33, 0.59, 0.84, 1.0);
// cloudy ice / wind-blown snow dust
uniform vec4 ice_frost : source_color = vec4(0.82, 0.91, 0.97, 1.0);
uniform float frost_amount : hint_range(0.0, 1.0) = 0.42;
// plates per metre (0.16 = plates about 6 m wide)
uniform float crack_scale = 0.16;
uniform float crack_strength : hint_range(0.0, 1.0) = 0.7;
// how much sky the surface mirrors at flat viewing angles
uniform float reflect_amount : hint_range(0.0, 1.0) = 0.7;
// optional, for a round pond: (centre x, centre z, radius, width of the snow-dusted rim). Radius 0 = off.
uniform vec4 round_shore = vec4(0.0);
// rink extras (winter seat): hairline skate scratches and the coloured string lights mirrored in the ice
uniform float scratch_amount : hint_range(0.0, 1.0) = 0.0;
uniform float lights_amount : hint_range(0.0, 2.0) = 0.0;
uniform float lights_height = 5.0;
global uniform float g_night;

float ice_h12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 ice_h22(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.xx + a.yz) * a.zy);
}

// 0 on a plate border, grows toward the middle of a plate
float ice_border(vec2 p) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + ice_h22(ip + g) - fp;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

// thin anti-aliased line where v is close to 0; fades instead of shimmering when it gets too small
float ice_line(float v, float width) {
	float aa = fwidth(v);
	return (1.0 - smoothstep(width, width + aa, v)) * clamp(width * 2.5 / (width + aa), 0.0, 1.0);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz;
	float dist = length(VERTEX);

	// cloudy patches and snow dust
	float n = toon_vnoise3(vec3(p * 0.09, 1.7)) * 0.6 + toon_vnoise3(vec3(p * 0.31, 7.1)) * 0.4;
	float lo = 0.72 - frost_amount * 0.5;
	float frost = smoothstep(lo, lo + 0.22, n);
	if (round_shore.z > 0.0) {
		float rim = smoothstep(round_shore.z - round_shore.w, round_shore.z, distance(p, round_shore.xy) + (n - 0.5) * 2.0);
		frost = max(frost, rim);
	}
	vec3 col = mix(ice_clear.rgb, ice_frost.rgb, frost * 0.9);

	// cracks: big plates with a slight wobble, plus hairlines inside the clear ice
	float fade = 1.0 - smoothstep(70.0, 160.0, dist);
	vec2 warp = vec2(toon_vnoise3(vec3(p * 0.35, 3.0)), toon_vnoise3(vec3(p * 0.35, 9.0))) - 0.5;
	float big = ice_line(ice_border((p + warp * 1.6) * crack_scale), 0.012);
	float fine = 0.0;
	if (dist < 45.0) {
		fine = ice_line(ice_border((p + warp * 0.8) * crack_scale * 3.7 + 17.0), 0.02) * (1.0 - smoothstep(25.0, 45.0, dist));
	}
	float cracks = max(big, fine * 0.45 * (1.0 - frost)) * crack_strength * fade;
	// a crack catches the light inside the ice: pale line with a soft halo
	col = mix(col, vec3(0.93, 0.97, 1.0), cracks);

	// skate scratches: four families of long curved hairlines, broken into strokes
	float sc = 0.0;
	if (scratch_amount > 0.0 && dist < 60.0) {
		for (int i = 0; i < 4; i++) {
			float a = float(i) * 0.83 + 0.3;
			vec2 d = vec2(cos(a), sin(a));
			vec2 q = vec2(dot(p, d), dot(p, vec2(-d.y, d.x)));
			q.y += sin(q.x * 0.31 + float(i) * 1.7) * 1.3;
			float gy = q.y * 1.3;
			float cell = floor(gy);
			float h = ice_h12(vec2(cell, float(i) * 7.0));
			float l = ice_line(abs(fract(gy) - 0.5), 0.012);
			float dash = step(0.5, ice_h12(vec2(floor(q.x * 0.22 + h * 9.0), cell + float(i) * 13.0)));
			sc += l * dash * step(0.25, h);
		}
		sc = clamp(sc, 0.0, 1.0) * scratch_amount * (1.0 - smoothstep(22.0, 60.0, dist));
		col = mix(col, vec3(0.95, 0.98, 1.0), sc * 0.55);
	}

	ALBEDO = col * albedo.rgb;
	v_snow = 0.0;
	v_up = 1.0;
	// clear ice is glossy, frosted ice is dull: the sky reflects softly at flat angles
	ROUGHNESS = mix(0.16, 0.7, max(max(frost, cracks), sc));
	METALLIC = 0.0;
	SPECULAR = reflect_amount;
	vec3 em = emission_color.rgb * emission_strength;
	if (lights_amount > 0.0) {
		// cheap fake mirror: where the mirrored view ray reaches the height of the string lights
		vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
		vec2 r = -v.xz / max(v.y, 0.06);
		vec2 g = (p + r * lights_height) / 2.6;
		vec2 id = floor(g);
		vec2 f = fract(g) - 0.5 + (vec2(ice_h12(id + 3.0), ice_h12(id + 9.0)) - 0.5) * 0.4;
		float hh = ice_h12(id);
		vec3 lc = hh < 0.25 ? vec3(1.0, 0.36, 0.30) : (hh < 0.5 ? vec3(1.0, 0.82, 0.40) : (hh < 0.75 ? vec3(0.36, 0.82, 0.54) : vec3(0.44, 0.71, 1.0)));
		float blob = smoothstep(0.36, 0.05, length(f)) * (1.0 - smoothstep(18.0, 55.0, length(r) * lights_height));
		float fres = pow(1.0 - clamp(v.y, 0.0, 1.0), 2.0);
		em += lc * blob * lights_amount * (0.35 + 0.65 * fres) * mix(0.06, 1.2, g_night) * (1.0 - frost * 0.6) * (1.0 - sc * 0.6);
	}
	EMISSION = em;
}
