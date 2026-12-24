// Big Head Ranch - road surface look for the new map (scripts/mapplan/plan_roads.gd, plan_junctions.gd).
// The same look as shaders/road/road.gdshader (asphalt wear, cracks, patches, potholes, manholes, lines, zebras,
// dirt ruts, sidewalk paving) - but everything a road needs to know travels in the mesh, so all roads of a
// district share ONE mesh and ONE draw:
//   UV      u = across (0..1, u = 0 is the right-hand side when you drive towards +v), v = metres along the road
//           sidewalks: u = metres from the kerb line
//   UV2     x = metres from the road's first junction mouth, y = metres to its last junction mouth
//   CUSTOM0 x = width (m), y = flags, z / w = metres from the first / last mouth to the middle of a zebra (-1: none)
// flags: 1 centre line, 2 edge lines, 4 four lanes, 8 manholes and drains, 16 junction surface (no lanes),
//        32 / 64 stop line at the first / last mouth, 128 / 256 give-way line, 512 / 1024 arrows, 4096 ring lane line
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#define TOON_WET
varying float v_wet;
#include "res://shaders/toon/toon_common.gdshaderinc"

global uniform float g_night;
// 0 asphalt, 1 dirt / gravel, 2 sidewalk paving, 3 cobbles (setts)
uniform int road_kind = 0;
// district character: how old the tarmac is (0 fresh and dark .. 1 normal .. 1.6 patched and cracked)
uniform float wear = 1.0;
uniform float seed = 3.1;
uniform vec4 paint_white : source_color = vec4(0.93, 0.94, 0.95, 1.0);
uniform vec4 paint_yellow : source_color = vec4(0.95, 0.77, 0.27, 1.0);

varying vec4 v_info;
varying vec2 v_ends;

void vertex() {
	v_info = CUSTOM0;
	v_ends = UV2;
}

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
	float w = max(v_info.x, 0.5);
	int flags = int(v_info.y + 0.5);
	float hw = w * 0.5;
	float s = UV.y;
	float x = (UV.x - 0.5) * w;          // metres from the centre line, - = right-hand lane for +v traffic
	float ax = abs(x);
	float fw = max(fwidth(UV.x) * w, 0.0015);   // metres per pixel
	float fs = max(fwidth(s), 0.0015);
	float far_fade = clamp(1.0 - fw * 18.0, 0.0, 1.0);   // tiny detail fades out before it can shimmer
	bool surface = (flags & 16) != 0;    // a junction surface: no lanes, nothing that runs along a road

	// ------------------------------------------------ junction mouths (from the mesh)
	float near_d = min(v_ends.x, v_ends.y);                 // metres to the nearer junction mouth
	float near_dir = v_ends.y < v_ends.x ? 1.0 : -1.0;      // +1: that mouth is ahead for +v traffic (right-hand lane x < 0)
	float fd = max(fwidth(near_d), 0.0015);
	float zebra_d = near_dir > 0.0 ? v_info.w : v_info.z;   // metres from that mouth to the middle of its zebra
	bool stop_here = (flags & (near_dir > 0.0 ? 64 : 32)) != 0;
	bool give_here = (flags & (near_dir > 0.0 ? 256 : 128)) != 0;
	bool arrow_here = (flags & (near_dir > 0.0 ? 1024 : 512)) != 0;

	vec3 base = albedo.rgb;
	vec3 em = vec3(0.0);
	float wet = 0.0;
	vec3 snow_c = vec3(0.86, 0.89, 0.95);
	if (road_kind == 0 || road_kind == 3) {
		float lane_c = hw >= 3.6 ? hw * 0.5 : 0.0;
		if ((flags & 4) != 0) {
			lane_c = hw * 0.25 + (ax > hw * 0.5 ? hw * 0.5 : 0.0);   // four lanes: the middle of the lane this pixel is in
		}
		float lx = abs(ax - lane_c);
		float tracks = exp(-pow((lx - 0.82) / 0.32, 2.0));
		if (lane_c == 0.0) {
			tracks = exp(-pow((ax - 0.82) / 0.32, 2.0));
		}
		if (surface) {
			tracks = 0.0;
		}
		if (road_kind == 0) {
			// ---------------------------------------- asphalt
			// older (lighter, bleached) and newer (darker) stretches of tarmac, soft blotches inside them
			float big = smoothstep(0.35, 0.65, rn(p * 0.03 + seed));
			float mid = rn(p * 0.21 + 3.0) * 0.6 + rn(p * 0.77 + 8.0) * 0.4;
			base *= mix(vec3(0.9, 0.9, 0.92), vec3(1.07, 1.06, 1.05), big * clamp(wear, 0.0, 1.0));
			base *= 0.95 + mid * 0.1;
			base *= 1.0 + (rn(p * 9.0) - 0.5) * 0.1 * far_fade;
			base *= 1.0 + (rn(p * 31.0) - 0.5) * 0.14 * clamp(1.0 - fw * 45.0, 0.0, 1.0);   // aggregate, close up only
		} else {
			// ---------------------------------------- cobbles (setts): rows across the road, every stone its own tone
			float row = floor(s / 0.17);
			float sx = x / 0.26 + mod(row, 2.0) * 0.5;
			vec2 cell = vec2(row, floor(sx));
			float tone = rh(cell + seed);
			base *= 0.82 + tone * 0.34;
			base *= mix(vec3(1.0), vec3(1.06, 1.0, 0.94), rh(cell + 7.0) * 0.6);
			float jr = 1.0 - aa_box(fract(s / 0.17) - 0.5, 0.42, fs / 0.17);
			float jc = 1.0 - aa_box(fract(sx) - 0.5, 0.44, fw / 0.26);
			float joint = max(jr, jc) * far_fade;
			base = mix(base, base * 0.55, joint * 0.8);
			base = mix(base, snow_c * 0.9, joint * smoothstep(0.45, 0.75, rn(p * 0.8 + 5.0)) * 0.55);   // snow packed into the joints
			base *= 0.96 + rn(p * 0.3 + 2.0) * 0.08;
		}
		// worn tyre lanes: darker, smoother, a little wet
		base *= 1.0 - tracks * 0.22;
		wet = tracks;
		// slush tracks: thin streaks pressed along the lane middle, and grey slush in the gutter
		float streak = rn(vec2(s * 0.12, x * 3.0) + 11.0) * rn(vec2(s * 0.5, x * 6.0) + 2.0);
		float ridge = surface ? 0.0 : exp(-pow(lx / 0.32, 2.0)) * smoothstep(0.25, 0.55, streak);
		// grey slush band (about 0.4 m) where the asphalt meets the kerb or the snow: ragged inner edge, white crumbs outside
		float rag = (rn(p * 0.7 + seed) - 0.5) * 0.3 + (rn(p * 2.9 + 9.0) - 0.5) * 0.1;
		float gutter = clamp((ax - (hw - 0.45 + rag)) / max(fw * 1.5, 0.05), 0.0, 1.0);
		float crumbs = smoothstep(hw - 0.2, hw, ax + (rn(p * 4.0) - 0.5) * 0.25);
		base = mix(base, snow_c * 0.75, clamp(ridge * 0.14, 0.0, 1.0));
		vec3 slush_c = vec3(0.2, 0.215, 0.24) * (0.9 + 0.2 * rn(p * 1.7));
		base = mix(base, slush_c, gutter);
		base = mix(base, snow_c * 0.8, crumbs * 0.6);
		wet = max(wet, gutter * 0.6);
		if (road_kind == 0) {
			// cross cracks: thin wandering lines across one lane every few metres
			float cc = floor(s / 7.0);
			float chh = rh(vec2(cc, seed + 21.0));
			if (chh > 1.0 - 0.5 * wear && !surface) {
				float cs = (cc + 0.2 + chh * 0.6) * 7.0 + (rn(vec2(x * 1.3, cc)) - 0.5) * 0.6;
				float side3 = rh(vec2(cc, seed + 22.0)) > 0.5 ? 1.0 : -1.0;
				float span = step(0.0, x * side3) * step(ax, hw - 0.3) * step(0.25, ax);
				base *= 1.0 - aa_box(s - cs, 0.018, fs) * span * 0.35 * clamp(1.0 - fs * 6.0, 0.0, 1.0);
			}
			// fine cracks: thin wandering lines in old stretches
			float old = smoothstep(0.55, 0.75, rn(p * 0.035 + 7.0 + seed));
			float cr = abs(rn(p * 0.42) - 0.5);
			float cr2 = abs(rn(p * 1.1 + 19.0) - 0.5);
			old = max(old, 0.55) * clamp(wear, 0.0, 1.3);
			float crack = max(1.0 - smoothstep(0.0, 0.006 + fwidth(cr) * 1.2, cr), (1.0 - smoothstep(0.0, 0.005 + fwidth(cr2) * 1.2, cr2)) * 0.6);
			// (only short pieces of the lines show, faintly: long dark loops across the lane read as scribbles)
			crack *= smoothstep(0.62, 0.82, rn(p * 0.9 + 3.0));
			base *= 1.0 - crack * old * 0.3 * far_fade;
			// repair patches with a tar seam
			float pc = floor(s / 11.0);
			float ph = rh(vec2(pc, seed + 1.7));
			if (ph > 1.0 - 0.5 * wear && !surface && near_d > 6.0) {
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
			if (hh > 1.0 - 0.4 * wear && !surface && near_d > 6.0) {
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
		}
		// drain grates in the gutter of town streets
		if ((flags & 8) != 0 && !surface && near_d > 4.0) {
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
		if ((flags & 8) != 0 && !surface && near_d > 5.0) {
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
		worn *= mix(1.0, smoothstep(0.32, 0.5, rn(p * vec2(1.6, 1.6) + 40.0)), smoothstep(0.45, 0.65, rn(p * 0.06 + seed + 2.0)) * far_fade * clamp(wear, 0.0, 1.0));
		float dash = clamp((1.6 - abs(fract(s / 6.0) * 6.0 - 3.0)) / fs + 0.5, 0.0, 1.0);
		dash = mix(dash, 0.55, clamp(fs * 0.6, 0.0, 1.0));
		if ((flags & 4) != 0) {
			// four lanes: double solid line in the middle, dashed white lines between the lanes of each side
			paint_y = max(aa_box(x - 0.13, 0.055, fw), aa_box(x + 0.13, 0.055, fw));
			paint_w = max(paint_w, aa_box(ax - hw * 0.5, 0.06, fw) * (near_d < 14.0 ? 1.0 : dash));
		} else if ((flags & 1) != 0) {
			if (near_d < 18.0) {
				// no overtaking near junctions: double solid line
				paint_y = max(aa_box(x - 0.13, 0.055, fw), aa_box(x + 0.13, 0.055, fw));
			} else {
				paint_y = aa_box(x, 0.07, fw) * dash;
			}
		}
		if ((flags & 4096) != 0) {
			// the ring of a roundabout: one dashed white line between its two lanes
			paint_w = max(paint_w, aa_box(x, 0.06, fw) * clamp((1.0 - abs(fract(s / 4.0) * 4.0 - 2.0)) / fs + 0.5, 0.0, 1.0));
		}
		if ((flags & 2) != 0) {
			float eo = hw - 0.72;
			paint_w = max(paint_w, aa_box(ax - eo, 0.06, fw));
		}
		float lane_x = -near_dir * hw * 0.5;   // centre of the lane that drives up to the junction
		bool in_lane = x * near_dir < 0.0;
		float stop_at = zebra_d >= 0.0 ? zebra_d + 2.15 : 0.95;
		if (stop_here && in_lane) {
			// stop line across the incoming lane (behind the zebra when there is one)
			paint_w = max(paint_w, aa_box(near_d - stop_at, 0.2, fd) * step(ax, hw - 0.25) * step(0.18, ax));
		}
		if (give_here && in_lane) {
			// give-way line: a row of short bars across the incoming lane
			float bars = aa_box(fract(x / 0.9) - 0.5, 0.3, fw / 0.9);
			paint_w = max(paint_w, aa_box(near_d - 0.8, 0.16, fd) * bars * step(ax, hw - 0.25) * step(0.18, ax));
		}
		if (zebra_d >= 0.0) {
			// zebra crossing over the whole road where the plan has one
			float bar = aa_box(fract(x / 1.0 + 0.5) - 0.5, 0.25, fw);
			paint_w = max(paint_w, bar * aa_box(near_d - zebra_d, 1.5, fd) * step(ax, hw - 0.3));
		}
		if (arrow_here && in_lane && near_d > stop_at + 2.4 && near_d < stop_at + 8.9) {
			// straight-on arrow in the incoming lane, pointing at the junction
			float ad = near_d - stop_at;
			float dx = x - lane_x;
			float shaft = aa_box(dx, 0.11, fw) * step(4.8, ad) * step(ad, 8.4);
			float head_t = clamp((ad - 2.8) / 2.0, 0.0, 1.0);
			float head = aa_box(dx, 0.48 * head_t, fw) * step(2.8, ad) * step(ad, 4.8);
			paint_w = max(paint_w, max(shaft, head));
		}
		base = mix(base, paint_yellow.rgb, clamp(paint_y * worn, 0.0, 1.0));
		base = mix(base, paint_white.rgb, clamp(paint_w * worn, 0.0, 1.0));
		wet *= 1.0 - max(paint_w, paint_y);
		// a faint glow in the paint at night so lines stay readable (retro-reflective road paint)
		em = (paint_white.rgb * paint_w + paint_yellow.rgb * paint_y) * worn * g_night * 0.05;
	} else if (road_kind == 1) {
		// ---------------------------------------- dirt and gravel: ruts, stones, frozen puddles
		float big = rn(p * 0.06 + 2.0);
		base *= 0.9 + big * 0.18;
		float tx = hw >= 3.2 ? 0.95 : 0.8;
		float ruts = surface ? 0.0 : exp(-pow((ax - tx) / 0.3, 2.0));
		base *= 1.0 - ruts * 0.2;
		wet = ruts * 0.7;
		float hump = surface ? 0.0 : exp(-pow(x / 0.42, 2.0)) * smoothstep(0.3, 0.6, rn(p * 0.5));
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
		// ---------------------------------------- sidewalk: granite kerb at the road, paving slabs, snow at the back
		float xk = UV.x;                       // metres from the kerb line
		float fk = max(fwidth(xk), 0.0015);
		float jx = 1.0 - aa_box(fract((xk - 0.3) / 1.2) - 0.5, 0.47, fk / 1.2);
		float jy = 1.0 - aa_box(fract(s / 1.2) - 0.5, 0.47, fs / 1.2);
		float fade2 = clamp(1.0 - fk * 18.0, 0.0, 1.0);
		base *= 0.96 + rh(floor(vec2(s, xk - 0.3) / 1.2) + seed) * 0.08;
		base *= 1.0 - max(jx, jy) * 0.12 * fade2;
		float kerb = 1.0 - smoothstep(0.27, 0.31, xk);
		float kj = 1.0 - aa_box(fract(s / 0.9) - 0.5, 0.485, fs / 0.9);
		vec3 kerb_c = vec3(0.62, 0.63, 0.65) * (0.95 + 0.1 * rh(vec2(floor(s / 0.9), seed)));
		base = mix(base, kerb_c * (1.0 - kj * 0.25 * fade2), kerb);
		float back = smoothstep(0.35, 0.7, rn(p * 0.5)) * smoothstep(w - 1.3, w - 0.3, xk) * (1.0 - kerb);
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
