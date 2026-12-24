// Big Head Ranch - road surface look (asphalt, dirt / cobbles, sidewalk paving) in the shared toon light.
// Everything is drawn on the road ribbon itself: no extra geometry, nothing above the driving surface.
// Road ribbons carry UV: u = across (0..1, u = 0 is the right-hand side when you drive towards +v),
// v = metres along the road. Junctions come from cuts_tex (one row per road, see scripts/road_look.gd).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#define TOON_WET
varying float v_wet;
#include "res://shaders/toon/toon_common.gdshaderinc"

global uniform float g_night;
// 0 asphalt, 1 dirt / gravel / cobbles, 2 sidewalk paving
uniform int road_kind = 0;
// RGBA float, one row per road, up to 32 texels: (from metres, to metres, mask, 0); unused texels x = -1.
// mask: 1 right edge line off, 2 left edge line off, 4 no centre markings, 8 another road lies on top (hidden).
uniform sampler2D cuts_tex : filter_nearest;
uniform vec4 paint_white : source_color = vec4(0.93, 0.94, 0.95, 1.0);
uniform vec4 paint_yellow : source_color = vec4(0.95, 0.77, 0.27, 1.0);
// row in cuts_tex (-1 = no junctions)
instance uniform float road_row = -1.0;
// x width (m), y flags (1 centre line, 2 edge lines, 4 stop lines, 8 turn arrows, 16 zebras, 32 manholes), z seed
instance uniform vec4 road_info = vec4(8.0, 0.0, 0.0, 0.0);

float rh(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float rn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rh(i), rh(i + vec2(1.0, 0.0)), f.x), mix(rh(i + vec2(0.0, 1.0)), rh(i + vec2(1.0, 1.0)), f.x), f.y);
}

// anti-aliased box: 1 inside |d| < half, soft over one pixel (fw = metres per pixel), so far lines fade instead of flicker
float aa_box(float d, float half_w, float fw) {
	return clamp((half_w - abs(d)) / fw + 0.5, 0.0, 1.0) * clamp(half_w * 2.0 / fw, 0.0, 1.0);
}

// anti-aliased disc
float aa_disc(vec2 d, float r, float fw) {
	return clamp((r - length(d)) / fw + 0.5, 0.0, 1.0);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz;
	float w = road_info.x;
	int flags = int(road_info.y + 0.5);
	float seed = road_info.z;
	float hw = w * 0.5;
	float s = UV.y;
	float x = (UV.x - 0.5) * w;          // metres from the centre line, - = right-hand lane for +v traffic
	float ax = abs(x);
	float fw = max(fwidth(x), 0.0015);   // metres per pixel
	float fs = max(fwidth(s), 0.0015);
	float far_fade = clamp(1.0 - fw * 18.0, 0.0, 1.0);   // tiny detail fades out before it can shimmer

	// ------------------------------------------------ junctions
	int mask = 0;
	float near_d = 1.0e5;   // metres to the next junction ahead / behind
	float near_dir = 0.0;   // +1: the junction is ahead for +v traffic (right-hand lane x < 0)
	if (road_row >= 0.0) {
		int row = int(road_row + 0.5);
		for (int k = 0; k < 32; k++) {
			vec4 c = texelFetch(cuts_tex, ivec2(k, row), 0);
			if (c.x < -0.5) {
				break;
			}
			int m = int(c.z + 0.5);
			if (s >= c.x && s <= c.y) {
				mask |= m;
			}
			if ((m & 12) != 0) {
				if (c.x - s > 0.0 && c.x - s < near_d) {
					near_d = c.x - s;
					near_dir = 1.0;
				}
				if (s - c.y > 0.0 && s - c.y < near_d) {
					near_d = s - c.y;
					near_dir = -1.0;
				}
			}
		}
	}
	if ((mask & 8) != 0) {
		discard;   // a bigger road lies here: it draws the junction, so nothing doubles up or flickers
	}

	vec3 base = albedo.rgb;
	vec3 em = vec3(0.0);
	float wet = 0.0;
	vec3 snow_c = vec3(0.86, 0.89, 0.95);
	if (road_kind == 0) {
		// ---------------------------------------- asphalt
		// older (lighter, bleached) and newer (darker) stretches of tarmac, soft blotches inside them
		float big = smoothstep(0.35, 0.65, rn(p * 0.03 + seed));
		float mid = rn(p * 0.21 + 3.0) * 0.6 + rn(p * 0.77 + 8.0) * 0.4;
		base *= mix(vec3(0.9, 0.9, 0.92), vec3(1.07, 1.06, 1.05), big);
		base *= 0.95 + mid * 0.1;
		base *= 1.0 + (rn(p * 9.0) - 0.5) * 0.1 * far_fade;
		base *= 1.0 + (rn(p * 31.0) - 0.5) * 0.14 * clamp(1.0 - fw * 45.0, 0.0, 1.0);   // aggregate, close up only
		// worn tyre lanes: darker, smoother, a little wet
		float lane_c = hw >= 3.6 ? hw * 0.5 : 0.0;
		float lx = abs(ax - lane_c);
		float tracks = exp(-pow((lx - 0.82) / 0.32, 2.0));
		if (lane_c == 0.0) {
			tracks = exp(-pow((ax - 0.82) / 0.32, 2.0));
		}
		base *= 1.0 - tracks * 0.22;
		wet = tracks;
		// slush tracks: thin streaks pressed along the lane middle, and grey slush in the gutter
		float streak = rn(vec2(s * 0.12, x * 3.0) + 11.0) * rn(vec2(s * 0.5, x * 6.0) + 2.0);
		float ridge = exp(-pow(lx / 0.32, 2.0)) * smoothstep(0.25, 0.55, streak);
		// grey slush band (about 0.4 m) where the asphalt meets the snow: ragged inner edge, white crumbs at the outside
		float rag = (rn(vec2(s * 0.7, 3.0 + seed)) - 0.5) * 0.3 + (rn(vec2(s * 2.9, 9.0)) - 0.5) * 0.1;
		float gutter = clamp((ax - (hw - 0.45 + rag)) / max(fw * 1.5, 0.05), 0.0, 1.0);
		float crumbs = smoothstep(hw - 0.2, hw, ax + (rn(vec2(s * 4.0, x * 4.0)) - 0.5) * 0.25);
		base = mix(base, snow_c * 0.75, clamp(ridge * 0.14, 0.0, 1.0));
		vec3 slush_c = vec3(0.2, 0.215, 0.24) * (0.9 + 0.2 * rn(p * 1.7));
		base = mix(base, slush_c, gutter);
		base = mix(base, snow_c * 0.8, crumbs * 0.6);
		wet = max(wet, gutter * 0.6);
		// cross cracks: thin wandering lines across one lane every few metres
		float cc = floor(s / 7.0);
		float chh = rh(vec2(cc, seed + 21.0));
		if (chh > 0.5) {
			float cs = (cc + 0.2 + chh * 0.6) * 7.0 + (rn(vec2(x * 1.3, cc)) - 0.5) * 0.6;
			float side3 = rh(vec2(cc, seed + 22.0)) > 0.5 ? 1.0 : -1.0;
			float span = step(0.0, x * side3) * step(ax, hw - 0.3) * step(0.25, ax);
			base *= 1.0 - aa_box(s - cs, 0.018, fs) * span * 0.35 * clamp(1.0 - fs * 6.0, 0.0, 1.0);
		}
		// fine cracks: thin wandering lines in old stretches
		float old = smoothstep(0.55, 0.75, rn(p * 0.035 + 7.0 + seed));
		float cr = abs(rn(p * 0.42) - 0.5);
		float cr2 = abs(rn(p * 1.1 + 19.0) - 0.5);
		old = max(old, 0.55);
		float crack = max(1.0 - smoothstep(0.0, 0.006 + fwidth(cr) * 1.2, cr), (1.0 - smoothstep(0.0, 0.005 + fwidth(cr2) * 1.2, cr2)) * 0.6);
		base *= 1.0 - crack * old * 0.45 * far_fade;
		// repair patches with a tar seam
		float pc = floor(s / 11.0);
		float ph = rh(vec2(pc, seed + 1.7));
		if (ph > 0.5 && (mask & 4) == 0) {
			float ps = (pc + 0.25 + rh(vec2(pc, seed + 4.1)) * 0.5) * 11.0;
			float side = rh(vec2(pc, seed + 9.3)) > 0.5 ? 1.0 : -1.0;
			float px0 = side * min(lane_c + 0.4, hw - 1.4);
			vec2 hs = vec2(0.9 + ph * 1.6, 0.55 + rh(vec2(pc, seed + 2.2)) * 0.45);
			vec2 d = abs(vec2(s - ps, x - px0)) - hs;
			float inside = clamp(-max(d.x, d.y) / fw + 0.5, 0.0, 1.0);
			float seam = clamp((0.05 - abs(max(d.x, d.y))) / fw + 0.5, 0.0, 1.0) * clamp(0.1 / fw, 0.0, 1.0);
			base = mix(base, base * (ph > 0.8 ? vec3(0.84, 0.85, 0.88) : vec3(1.1, 1.1, 1.12)), inside);
			base = mix(base, vec3(0.15, 0.16, 0.18), seam * 0.8);
		}
		// small shallow potholes with a skin of ice (drawn only)
		float hc = floor(s / 17.0);
		float hh = rh(vec2(hc, seed + 5.5));
		if (hh > 0.6 && (mask & 4) == 0) {
			float hs2 = (hc + 0.2 + rh(vec2(hc, seed + 6.6)) * 0.6) * 17.0;
			float side2 = rh(vec2(hc, seed + 8.8)) > 0.5 ? 1.0 : -1.0;
			float hx = side2 * (lane_c + (rh(vec2(hc, 3.3)) - 0.5) * 1.6);
			vec2 hd = vec2((s - hs2) / 1.25, x - hx);
			float wob = 1.0 + (rn(hd * 4.0 + hc) - 0.5) * 0.35;
			float rr = (0.28 + hh * 0.3) * wob;
			float rim = aa_disc(hd, rr + 0.07, fw);
			float hole = aa_disc(hd, rr, fw);
			float ice = aa_disc(hd + vec2(0.05, -0.03), rr * 0.62, fw);
			base = mix(base, base * 1.12, rim - hole);
			base = mix(base, vec3(0.16, 0.17, 0.2), hole);
			base = mix(base, vec3(0.62, 0.7, 0.8), ice * 0.85);
			wet = max(wet, hole);
		}
		// drain grates in the gutter of town streets
		if ((flags & 32) != 0 && (mask & 3) == 0) {
			float gc = floor(s / 23.0);
			if (rh(vec2(gc, seed + 30.0)) > 0.35) {
				float gs = (gc + 0.5) * 23.0;
				float gside = rh(vec2(gc, seed + 31.0)) > 0.5 ? 1.0 : -1.0;
				vec2 gd = vec2(s - gs, x - gside * (hw - 0.33));
				float frame = aa_box(gd.x, 0.45, fs) * aa_box(gd.y, 0.24, fw);
				float slots = step(0.5, fract(gd.x * 6.0)) * aa_box(gd.x, 0.38, fs) * aa_box(gd.y, 0.17, fw) * far_fade;
				base = mix(base, vec3(0.3, 0.31, 0.33), frame);
				base = mix(base, vec3(0.08, 0.09, 0.1), slots);
				wet = max(wet, frame * 0.5);
			}
		}
		// manhole covers in town streets
		if ((flags & 32) != 0 && (mask & 4) == 0) {
			float mc = floor(s / 31.0);
			if (rh(vec2(mc, seed + 12.0)) > 0.45) {
				float ms = (mc + 0.5) * 31.0;
				float mx = (rh(vec2(mc, seed + 13.0)) > 0.5 ? 1.0 : -1.0) * lane_c;
				vec2 md = vec2(s - ms, x - mx);
				float disc = aa_disc(md, 0.34, fw);
				float ring = disc - aa_disc(md, 0.29, fw);
				float grid = step(0.5, fract((md.x + md.y) * 7.0)) * aa_disc(md, 0.26, fw) * far_fade;
				base = mix(base, vec3(0.24, 0.25, 0.27), disc);
				base = mix(base, vec3(0.36, 0.37, 0.39), ring + grid * 0.5);
				wet = max(wet, disc * 0.6);
			}
		}
		// ---------------------------------------- markings
		float paint_w = 0.0;
		float paint_y = 0.0;
		// worn paint: rubbed thin in the tyre lanes, and here and there flaked off in patches
		float worn = (0.72 + 0.28 * rn(p * 2.3)) * (1.0 - tracks * 0.45);
		worn *= mix(1.0, smoothstep(0.32, 0.5, rn(p * vec2(1.6, 1.6) + 40.0)), smoothstep(0.45, 0.65, rn(p * 0.06 + seed + 2.0)) * far_fade);
		if ((flags & 1) != 0 && (mask & 4) == 0) {
			if (near_d < 18.0) {
				// no overtaking near junctions: double solid line
				paint_y = max(aa_box(x - 0.13, 0.055, fw), aa_box(x + 0.13, 0.055, fw));
			} else {
				float dash = clamp((1.6 - abs(fract(s / 6.0) * 6.0 - 3.0)) / fs + 0.5, 0.0, 1.0);
				paint_y = aa_box(x, 0.07, fw) * mix(dash, 0.55, clamp(fs * 0.6, 0.0, 1.0));
			}
		}
		if ((flags & 2) != 0) {
			float eo = hw - 0.72;
			float r_on = (mask & 1) != 0 ? 0.0 : 1.0;
			float l_on = (mask & 2) != 0 ? 0.0 : 1.0;
			paint_w = max(paint_w, aa_box(x + eo, 0.06, fw) * r_on);
			paint_w = max(paint_w, aa_box(x - eo, 0.06, fw) * l_on);
		}
		float lane_x = -near_dir * hw * 0.5;   // centre of the lane that drives up to the junction
		bool in_lane = near_dir != 0.0 && x * near_dir < 0.0;
		if ((flags & 4) != 0 && in_lane && near_d < 6.0) {
			// stop line across the incoming lane (behind the zebra when there is one)
			float stop_at = (flags & 16) != 0 ? 4.6 : 1.1;
			paint_w = max(paint_w, aa_box(near_d - stop_at, 0.2, fs) * step(ax, hw - 0.25) * step(0.18, ax));
		}
		if ((flags & 16) != 0 && near_dir != 0.0 && near_d < 3.9) {
			// zebra crossing over the whole road, just before the junction
			float bar = aa_box(fract(x / 1.0 + 0.5) - 0.5, 0.25, fw);
			paint_w = max(paint_w, bar * aa_box(near_d - 2.25, 1.45, fs) * step(ax, hw - 0.3));
		}
		if ((flags & 8) != 0 && in_lane && near_d > 7.0 && near_d < 13.5) {
			// straight-on arrow in the incoming lane, pointing at the junction
			float dx = x - lane_x;
			float shaft = aa_box(dx, 0.11, fw) * step(9.4, near_d) * step(near_d, 13.0);
			float head_t = clamp((near_d - 7.4) / 2.0, 0.0, 1.0);
			float head = aa_box(dx, 0.48 * head_t, fw) * step(7.4, near_d) * step(near_d, 9.4);
			paint_w = max(paint_w, max(shaft, head));
		}
		base = mix(base, paint_yellow.rgb, clamp(paint_y * worn, 0.0, 1.0));
		base = mix(base, paint_white.rgb, clamp(paint_w * worn, 0.0, 1.0));
		wet *= 1.0 - max(paint_w, paint_y);
		// a faint glow in the paint at night so lines stay readable (retro-reflective road paint)
		em = (paint_white.rgb * paint_w + paint_yellow.rgb * paint_y) * worn * g_night * 0.05;
	} else if (road_kind == 1) {
		// ---------------------------------------- dirt, gravel and cobbles: ruts, stones, frozen puddles
		float big = rn(p * 0.06 + 2.0);
		base *= 0.9 + big * 0.18;
		float tx = hw >= 3.4 ? 0.95 : 0.8;
		float ruts = exp(-pow((ax - tx) / 0.3, 2.0));
		base *= 1.0 - ruts * 0.2;
		wet = ruts * 0.7;
		float hump = exp(-pow(x / 0.42, 2.0)) * smoothstep(0.3, 0.6, rn(p * 0.5));
		float edge = smoothstep(hw - 1.1, hw - 0.1, ax) * smoothstep(0.25, 0.65, rn(p * 0.35 + 4.0));
		base = mix(base, snow_c, clamp(hump * 0.55 + edge * 0.8, 0.0, 1.0));
		// gravel speckle, then loose stones (each with a small shadow so it sits on the track)
		base *= 1.0 + (rn(p * 7.0) - 0.5) * 0.14 * far_fade;
		vec2 gp = p * 5.0;
		vec2 gi = floor(gp);
		float g = rh(gi + 31.0);
		if (g > 0.8) {
			vec2 off = vec2(rh(gi + 7.0), rh(gi + 9.0)) * 0.5 + 0.25;
			vec2 sd = (fract(gp) - off) / 5.0;
			float rr = (0.012 + (g - 0.8) * 0.22) * (0.8 + 0.4 * rn(sd * 90.0 + gi));
			float shade = aa_disc(sd - vec2(0.012, 0.01), rr, fw) * far_fade;
			float st = aa_disc(sd, rr, fw) * far_fade;
			vec3 tone = mix(vec3(0.72, 0.7, 0.68), vec3(1.25, 1.22, 1.18), rh(gi + 3.0));
			base = mix(base, base * 0.7, shade * 0.6 * (1.0 - ruts * 0.7));
			base = mix(base, base * tone, st * (1.0 - ruts * 0.7));
		}
		// frozen puddles in the ruts
		float pud = smoothstep(0.66, 0.7, rn(p * vec2(0.45, 0.45) + 17.0)) * ruts;
		base = mix(base, vec3(0.6, 0.68, 0.78), pud * 0.8);
		wet = max(wet, pud);
	} else {
		// ---------------------------------------- sidewalk: paving slabs, granite kerb, snow at the back
		float sy = fract(s / 1.2);
		float jx = 1.0 - aa_box(fract(x / 1.2) - 0.5, 0.47, fw / 1.2);
		float jy = 1.0 - aa_box(sy - 0.5, 0.47, fs / 1.2);
		base *= 0.96 + rh(floor(vec2(s, x) / 1.2) + seed) * 0.08;
		base *= 1.0 - max(jx, jy) * 0.12 * far_fade;
		float kerb = smoothstep(hw - 0.3, hw - 0.25, ax);
		base = mix(base, vec3(0.62, 0.63, 0.65), kerb);
		float back = smoothstep(0.35, 0.7, rn(p * 0.5)) * smoothstep(hw - 1.4, hw - 0.4, ax) * (1.0 - kerb);
		base = mix(base, snow_c * 1.05, back * 0.6);
	}
	// wet sheen: only at night (lamp light streaks on the tyre lanes and puddles), plus a faint cool sky glint
	v_wet = clamp(wet, 0.0, 1.0) * g_night;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	base += vec3(0.05, 0.07, 0.12) * fres * v_wet;
	// cheap wet sheen: the night sky mirrored in the wet tyre lanes, stronger the flatter you look along the road
	em += vec3(0.5, 0.62, 0.95) * v_wet * (0.012 + 0.11 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0));
	float snow;
	float up;
	ALBEDO = toon_surface(base, NORMAL, VERTEX, INV_VIEW_MATRIX, snow, up);
	v_snow = snow;
	v_up = up;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.2;
	EMISSION = em;
}
