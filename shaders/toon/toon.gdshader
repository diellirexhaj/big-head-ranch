// Big Head Ranch - soft toon material for (almost) everything in the world.
// Soft wrap lighting + gently smoothed bands, warm light / cool shadow, subtle rim,
// procedural world-space snow on up-facing surfaces (driven by global g_snow).
//
// Characters & vehicles: set snow_receive = 0.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/toon/toon_common.gdshaderinc"

// Paint swap for palette-textured vehicles: texels close to paint_from become paint_to.
uniform vec4 paint_from : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 paint_to : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float paint_tol = 0.0;
// Warm lit windows at night on palette-textured buildings (glass texels light up as g_night rises).
uniform float window_glow = 0.0;
global uniform float g_night;
// Procedural surface detail for big flat areas: 0 none, 1 snowy ground, 2 asphalt road, 3 dirt road.
// Roads carry UV: u = across (0..1), v = metres along the road.
uniform int detail_mode = 0;
// Squiggly hand-drawn wobble rippling through the mesh (characters). Model-space metres.
uniform float wiggle = 0.0;
// Glow in the colour of each copy (strings of coloured bulbs drawn as ONE MultiMesh with a colour per bulb,
// colours given in linear space); use_vertex_color must be on too.
uniform bool emission_from_color = false;
// Props joined into one mesh (StaticMerge): vertex colour = the prop's colour as typed (sRGB), vertex alpha =
// how much snow it takes (its snow_receive); both give exactly the look the prop had on its own.
uniform bool vertex_color_srgb = false;

vec3 bhr_srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	if (wiggle > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float ph = TIME * 5.5 + wp.y * 11.0 + wp.x * 4.0 + wp.z * 3.0;
		VERTEX.x += sin(ph) * wiggle;
		VERTEX.z += cos(ph * 1.27 + 1.3) * wiggle * 0.8;
		VERTEX.y += sin(ph * 0.73 + 2.1) * wiggle * 0.5;
	}
}

float bhr_h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float bhr_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(bhr_h21(i), bhr_h21(i + vec2(1.0, 0.0)), f.x), mix(bhr_h21(i + vec2(0.0, 1.0)), bhr_h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 surface_detail(vec3 base, vec3 wp, vec2 uv, float view_dist, vec3 cam, out float sparkle) {
	vec2 p = wp.xz;
	sparkle = 0.0;
	if (detail_mode == 1) {
		// big soft drifts: hollows lean blue, crests stay bright, so a wide field is never one flat fill
		float n = bhr_vnoise(p * 0.035) * 0.55 + bhr_vnoise(p * 0.13 + 5.0) * 0.45;
		base *= mix(vec3(0.89, 0.93, 1.0), vec3(1.04, 1.03, 1.01), smoothstep(0.22, 0.78, n));
		float rip = sin(p.x * 0.85 + p.y * 0.4 + bhr_vnoise(p * 0.18) * 6.0);
		rip = smoothstep(0.82, 1.0, rip) * smoothstep(0.35, 0.7, bhr_vnoise(p * 0.05));
		base = mix(base, base * vec3(0.84, 0.9, 1.04), rip * 0.35);
		// glints: pin-point sparkles near the camera that wink as you walk past
		if (view_dist < 20.0) {
			vec2 gp = p * 26.0;
			// wrapped so the hash stays well mixed far from the middle of the map
			float h = bhr_h21(mod(floor(gp), 1024.0));
			if (h > 0.986) {
				float dot_mask = smoothstep(0.34, 0.10, length(fract(gp) - 0.5));
				float wink = 0.5 + 0.5 * sin(TIME * 1.7 + h * 900.0 + dot(cam.xz - p, vec2(1.3, 0.9)) * 2.5);
				sparkle = dot_mask * smoothstep(0.35, 1.0, wink) * smoothstep(20.0, 5.0, view_dist);
			}
		}
	} else if (detail_mode == 2) {
		float u = uv.x;
		float grain = bhr_h21(floor(p * 20.0)) * 0.07 - 0.035;
		base *= 1.0 + grain;
		float wear = exp(-pow((u - 0.3) * 8.0, 2.0)) + exp(-pow((u - 0.7) * 8.0, 2.0));
		base *= 1.0 - wear * 0.08;
		float slush = smoothstep(0.13, 0.0, u) + smoothstep(0.87, 1.0, u);
		slush *= 0.55 + 0.45 * bhr_vnoise(p * 0.6);
		base = mix(base, vec3(0.86, 0.89, 0.95), clamp(slush, 0.0, 1.0) * 0.6);
		float crack = abs(bhr_vnoise(p * 0.3) - 0.5);
		base *= 1.0 - smoothstep(0.007, 0.0, crack) * 0.14 * step(0.72, bhr_vnoise(p * 0.04 + 7.0));
		float patch = step(0.88, bhr_h21(vec2(floor(uv.y / 6.0), floor(u * 2.0))));
		base *= 1.0 - patch * 0.07;
	} else if (detail_mode == 3) {
		float u = uv.x;
		float ruts = exp(-pow((u - 0.3) * 7.0, 2.0)) + exp(-pow((u - 0.7) * 7.0, 2.0));
		base *= 1.0 - ruts * 0.12;
		float peb = step(0.9, bhr_h21(floor(p * 14.0)));
		base = mix(base, base * vec3(1.25, 1.2, 1.15), peb * 0.5);
		float snowp = smoothstep(0.55, 0.75, bhr_vnoise(p * 0.22)) * (1.0 - ruts * 0.8);
		base = mix(base, vec3(0.9, 0.92, 0.96), snowp * 0.7);
	}
	return base;
}

vec3 rgb2hsv_bhr(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV * uv_scale);
	vec3 base = albedo.rgb * tex.rgb;
	if (paint_tol > 0.0) {
		vec3 hs = rgb2hsv_bhr(tex.rgb);
		vec3 hf = rgb2hsv_bhr(paint_from.rgb);
		float dh = abs(hs.x - hf.x);
		dh = min(dh, 1.0 - dh);
		if (dh < paint_tol * 0.35 && hs.y > 0.22) {
			float l_src = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			float l_from = max(dot(paint_from.rgb, vec3(0.299, 0.587, 0.114)), 0.02);
			base = paint_to.rgb * clamp(l_src / l_from, 0.55, 1.5);
		}
	}
	if (use_vertex_color) {
		base *= vertex_color_srgb ? bhr_srgb_to_linear(COLOR.rgb) : COLOR.rgb;
	}
	vec3 extra_em = vec3(0.0);
	if (detail_mode > 0) {
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float sparkle;
		base = surface_detail(base, wp, UV, length(VERTEX), CAMERA_POSITION_WORLD, sparkle);
		extra_em = vec3(1.0, 0.96, 0.88) * sparkle * mix(1.5, 0.3, g_night);
	}
	if (window_glow > 0.0 && g_night > 0.01) {
		vec3 hw = rgb2hsv_bhr(tex.rgb);
		// the whole light-blue glass strip of the city-kit palette (dark end to pale end)
		if (hw.x > 0.58 && hw.x < 0.675 && hw.y > 0.25 && hw.y < 0.66 && hw.z > 0.68 && hw.z < 0.975) {
			base = mix(base, vec3(1.0, 0.82, 0.5), g_night * 0.85);
			extra_em = vec3(1.0, 0.68, 0.34) * 1.8 * g_night * window_glow;
		}
	}
	float snow;
	float up;
	float receive = vertex_color_srgb ? COLOR.a : snow_receive;
	ALBEDO = toon_surface_k(base, NORMAL, VERTEX, INV_VIEW_MATRIX, receive, snow, up);
	v_snow = snow;
	v_up = up;
	if (receive < 0.5 && rim_strength > 0.0) {
		// soft sky-coloured edge light on people, animals and vehicles: they stay readable against
		// snow, in shade and at night (it does not depend on any lamp). Faces stay clean: it only
		// shows where the surface turns away from the camera.
		float fr = smoothstep(0.55, 1.0, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		vec3 sky_tint = mix(vec3(0.19, 0.22, 0.30), vec3(0.07, 0.11, 0.26), g_night);
		extra_em += sky_tint * fr * rim_strength * 2.0 * (0.45 + 0.55 * clamp(up * 0.5 + 0.5, 0.0, 1.0));
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = mix(0.2, 0.3, snow);
	// strong emissive bulbs: full power at night so they bloom, tamed by day so they keep
	// their colour instead of burning out to white (hue is preserved)
	vec3 em = (emission_from_color ? COLOR.rgb : emission_color.rgb) * emission_strength;
	float em_peak = max(em.r, max(em.g, em.b));
	em *= min(1.0, mix(1.5, 8.0, g_night) / max(em_peak, 0.001));
	EMISSION = em + extra_em;
}
