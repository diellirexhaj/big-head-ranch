// Big Head Ranch - watercolor post-process (full-screen quad, Godot 4 Forward+).
// Use via res://scenes/fx/post_fx.tscn (a MeshInstance3D + 2x2 QuadMesh parented to the Camera3D).
//
// Effects (each has its own strength; effect_strength multiplies everything, 0 = passthrough):
//   a) soft ink outlines from depth + normal edges (darkened scene colour, fade with distance)
//   b) pigment pooling / edge darkening at colour boundaries (+ a touch of colour bleed)
//   c) procedural paper grain + fibres + low-frequency pigment 'wash' (screen-space, static)
//   d) hand-painted wobble: tiny static UV offset from low-frequency noise (<= 1.5 px)
//   e) soft grade: saturation lift, warm highlights / cool shadows, light vignette
//   f) optional small generalized Kuwahara (High only, off by default)
//   g) far things painted wet: soft shapes in the distance (blurred screen mips)
//   h) wet-in-wet diffusion: a wide soft copy of the picture bleeds darks into lights and lets lights glow
//   i) glazing: tones settle into a few soft layers of wash with a darker wet edge
//   j) brush streaks in the wash, brush-pen line weight, pooled pigment in the picture corners
//   k) ink speed lines at the picture edges (driven by the car speed), optional unpainted paper margin
//
// Works in linear HDR (before tonemapping), so it plays nicely with Filmic/AgX + glow.
// The quad renders in the transparent pass with render_priority -128 (set on the material),
// i.e. before other transparents: snow particles / glass draw on top unprocessed.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;

uniform float effect_strength : hint_range(0.0, 1.0) = 1.0;

group_uniforms outlines;
uniform float outline_strength : hint_range(0.0, 1.0) = 0.8;
// Line offset in pixels at 1080p (scaled with resolution, min 1 px).
uniform float outline_width : hint_range(0.5, 2.0) = 1.0;
// Ink = scene colour * ink_tint (darkened, slightly blue-violet, never black).
uniform vec3 ink_tint = vec3(0.40, 0.38, 0.50);
// Relative depth jump that counts as a silhouette.
uniform float depth_threshold : hint_range(0.005, 0.5) = 0.04;
// 1 - dot(n1, n2) that counts as a crease (0.3 ~ 45 deg).
uniform float normal_threshold : hint_range(0.05, 1.0) = 0.35;
uniform float outline_fade_start = 20.0;
uniform float outline_fade_end = 75.0;
// Brush-pen line: 0 = even line, 1 = the line swells and thins along its length.
uniform float line_weight_var : hint_range(0.0, 1.0) = 0.0;

group_uniforms pooling;
uniform float pooling_strength : hint_range(0.0, 1.0) = 0.0;
uniform float pooling_radius_px : hint_range(0.5, 4.0) = 1.75;
uniform float bleed_amount : hint_range(0.0, 0.5) = 0.18;

group_uniforms paper;
uniform float paper_strength : hint_range(0.0, 1.0) = 1.0;
// Overall paper texture contrast at paper_strength = 1.
uniform float paper_contrast : hint_range(0.0, 0.4) = 0.12;
// 1 = tuned for 900p; larger = coarser paper.
uniform float paper_scale : hint_range(0.25, 4.0) = 1.0;
// Uneven pigment density (watercolour 'wash'), applied with Bousseau's density model:
// whites (snow/paper) stay white, mid-tones get gently blotchy.
uniform float wash_strength : hint_range(0.0, 1.0) = 1.0;
uniform float wash_amount : hint_range(0.0, 1.0) = 0.3;
uniform float wash_wavelength : hint_range(20.0, 600.0) = 140.0;
// The wash fades out close to the camera so the near ground stays crisp (metres).
uniform float wash_near_start = 5.0;
uniform float wash_near_end = 45.0;
uniform float wash_near_keep : hint_range(0.0, 1.0) = 0.2;
// Share of the wash that the sky gets (a watercolour sky is a blotchy graded wash).
uniform float wash_sky : hint_range(0.0, 1.0) = 0.15;
// Share of long diagonal brush streaks inside the wash.
uniform float brush_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms wobble;
uniform float wobble_strength : hint_range(0.0, 1.0) = 0.0;
uniform float wobble_px : hint_range(0.0, 4.0) = 1.2;
// Share of a second, finer shake on top of the slow one.
uniform float wobble_fine : hint_range(0.0, 1.0) = 0.45;
// Wobble wavelength in pixels at 900p.
uniform float wobble_wavelength : hint_range(10.0, 400.0) = 70.0;

group_uniforms grade;
uniform float grade_strength : hint_range(0.0, 1.0) = 1.0;
uniform float saturation : hint_range(-0.5, 0.5) = 0.12;
uniform vec3 highlight_tint = vec3(1.04, 1.0, 0.93);
uniform vec3 shadow_tint = vec3(0.93, 0.97, 1.07);
uniform float vignette : hint_range(0.0, 1.0) = 0.22;
// Colour the picture corners are multiplied towards (pooled pigment, never plain black).
uniform vec3 vignette_tint = vec3(0.0, 0.0, 0.0);
// Darkest tone of the picture: a thin indigo ink instead of black (linear, added in the shadows).
uniform vec3 ink_floor = vec3(0.0, 0.0, 0.0);

group_uniforms soften;
// Far things are painted wet: soft shapes beyond soft_far_start metres.
uniform float soft_far_strength : hint_range(0.0, 1.0) = 0.0;
uniform float soft_far_start = 60.0;
uniform float soft_far_end = 240.0;
uniform float soft_far_lod : hint_range(0.0, 4.0) = 1.6;
// Wet-in-wet: a wide soft copy of the picture. dark = darks bleed into lights, light = lights glow into darks.
uniform float diffuse_dark : hint_range(0.0, 1.0) = 0.0;
uniform float diffuse_light : hint_range(0.0, 1.0) = 0.0;
uniform float diffuse_lod : hint_range(1.0, 7.0) = 4.5;

group_uniforms cartoon;
// Ink speed lines from the picture edges, 0..1 (set every frame from the car speed).
uniform float speed_lines : hint_range(0.0, 1.0) = 0.0;
// Unpainted paper margin with a ragged edge (share of the picture height). 0 = off.
uniform float paper_edge : hint_range(0.0, 1.0) = 0.0;
uniform float paper_edge_width : hint_range(0.0, 0.1) = 0.03;

group_uniforms glaze;
// Tones settle into a few layers of wash (soft steps with a wandering border).
uniform float glaze_strength : hint_range(0.0, 1.0) = 0.0;
uniform float glaze_bands : hint_range(3.0, 16.0) = 9.0;
// Darker wet edge where one layer of wash ends.
uniform float glaze_edge : hint_range(0.0, 0.5) = 0.0;

group_uniforms kuwahara;
// 0 = off (no cost). Small generalized Kuwahara, ~32 taps. High preset only.
uniform float kuwahara_strength : hint_range(0.0, 1.0) = 0.0;
uniform float kuwahara_radius_px : hint_range(1.0, 4.0) = 2.5;
group_uniforms;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// ------------------------------------------------------------------ helpers
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// p in reference pixels (900p). Returns ~0..1, mean ~0.5.
float paper_height(vec2 p) {
	float h = 0.0;
	// soft paper tooth (4-8 px); no pixel-size term, that reads as sensor noise
	h += vnoise(p * 0.21) * 0.26;
	h += vnoise(p * 0.47 + 13.1) * 0.18;
	// fibres: long thin streaks in a few orientations
	vec2 q1 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	vec2 q2 = mat2(vec2(0.28, -0.96), vec2(0.96, 0.28)) * p;
	vec2 q3 = mat2(vec2(-0.94, 0.34), vec2(-0.34, -0.94)) * p;
	h += vnoise(q1 * vec2(0.025, 0.45)) * 0.12;
	h += vnoise(q2 * vec2(0.02, 0.4) + 7.0) * 0.10;
	h += vnoise(q3 * vec2(0.03, 0.5) + 21.0) * 0.08;
	h += 0.13; // keep mean ~0.5
	return h;
}

// Small generalized Kuwahara (4 sectors x 8 taps, gaussian-free, cheap variant).
vec3 kuwahara(vec2 uv, vec2 texel, float radius) {
	vec3 mean[4];
	vec3 sq[4];
	for (int k = 0; k < 4; k++) {
		mean[k] = vec3(0.0);
		sq[k] = vec3(0.0);
	}
	// Offsets in a quarter disc, rotated per sector.
	const vec2 offs[8] = vec2[8](
		vec2(0.0, 0.0), vec2(0.5, 0.0), vec2(0.0, 0.5), vec2(0.5, 0.5),
		vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(1.0, 0.5), vec2(0.5, 1.0)
	);
	for (int k = 0; k < 4; k++) {
		vec2 sx = (k == 0 || k == 3) ? vec2(1.0, 0.0) : vec2(-1.0, 0.0);
		vec2 sy = (k < 2) ? vec2(0.0, 1.0) : vec2(0.0, -1.0);
		for (int i = 0; i < 8; i++) {
			vec2 o = (sx * offs[i].x + sy * offs[i].y) * radius * texel;
			vec3 c = textureLod(screen_tex, uv + o, 0.0).rgb;
			c = c / (1.0 + c); // compress HDR so highlights don't dominate variance
			mean[k] += c;
			sq[k] += c * c;
		}
	}
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int k = 0; k < 4; k++) {
		vec3 m = mean[k] / 8.0;
		vec3 v = abs(sq[k] / 8.0 - m * m);
		float s = v.r + v.g + v.b;
		float w = 1.0 / (1.0 + pow(s * 400.0, 4.0));
		acc += m * w;
		wsum += w;
	}
	vec3 r = acc / max(wsum, 1e-5);
	return r / max(1.0 - r, vec3(1e-3)); // expand back to HDR
}

void fragment() {
	vec2 vp = VIEWPORT_SIZE;
	vec2 texel = 1.0 / vp;
	vec2 uv = SCREEN_UV;
	float s = effect_strength;
	// reference-pixel coordinates (resolution independent, 900p)
	float ref_scale = 900.0 / vp.y;
	vec2 rp = FRAGCOORD.xy * ref_scale;

	// ---- d) wobble: static low-frequency UV offset
	float wob = wobble_strength * s;
	if (wob > 0.0) {
		vec2 wq = rp / wobble_wavelength;
		vec2 w = vec2(vnoise(wq), vnoise(wq + vec2(31.7, 17.3))) * 2.0 - 1.0;
		// a second, finer shake: straight edges read as drawn by hand
		vec2 wq2 = wq * 3.1 + vec2(4.7, 9.1);
		w += (vec2(vnoise(wq2), vnoise(wq2 + vec2(13.3, 41.9))) * 2.0 - 1.0) * wobble_fine;
		uv += w * wobble_px * wob * texel / ref_scale;
	}

	vec3 col = textureLod(screen_tex, uv, 0.0).rgb;
	// snap (possibly wobbled) uv to a pixel centre: depth/normal are point-sampled
	vec2 euv = (floor(uv * vp) + 0.5) * texel;
	float dc = textureLod(depth_tex, euv, 0.0).r;
	float is_sky = dc <= 1e-7 ? 1.0 : 0.0;
	// linear view depth (reversed-Z, Vulkan NDC); sky = very far
	float lin_depth = 1e5;
	if (is_sky < 0.5) {
		vec4 lv = INV_PROJECTION_MATRIX * vec4(euv * 2.0 - 1.0, dc, 1.0);
		lin_depth = -lv.z / lv.w;
	}

	// ---- g) far things are painted wet (soft shapes; also calms far shimmer)
	float far_w = soft_far_strength * s * mix(smoothstep(soft_far_start, soft_far_end, lin_depth), 0.6, is_sky);
	if (far_w > 0.0) {
		col = mix(col, textureLod(screen_tex, uv, soft_far_lod).rgb, far_w);
	}

	// ---- f) optional Kuwahara (painterly flattening)
	float kw = kuwahara_strength * s;
	if (kw > 0.0) {
		vec3 k = kuwahara(uv, texel, kuwahara_radius_px * max(1.0, vp.y / 1080.0));
		col = mix(col, k, kw);
	}

	// ---- b) pigment pooling / edge darkening + slight bleed
	float pool = pooling_strength * s;
	if (pool > 0.0) {
		vec2 o = pooling_radius_px * texel;
		vec3 c1 = textureLod(screen_tex, uv + vec2(-o.x, -o.y), 0.0).rgb;
		vec3 c2 = textureLod(screen_tex, uv + vec2(o.x, -o.y), 0.0).rgb;
		vec3 c3 = textureLod(screen_tex, uv + vec2(-o.x, o.y), 0.0).rgb;
		vec3 c4 = textureLod(screen_tex, uv + vec2(o.x, o.y), 0.0).rgb;
		vec3 blur = (c1 + c2 + c3 + c4) * 0.25;
		float lc = luma(col);
		float lb = luma(blur);
		float norm = 1.0 / (lb + 0.08);
		float grad = (length(c1 - c4) + length(c2 - c3)) * norm;
		// colour bleed: soften hard colour edges a touch
		col = mix(col, blur, bleed_amount * pool * smoothstep(0.05, 0.5, grad));
		// pooling: pigment collects on the darker side of an edge
		float darker = clamp((lb - lc) * norm, 0.0, 1.0);
		float edge_dark = smoothstep(0.08, 0.6, grad) * 0.12 + darker * 0.35;
		col *= 1.0 - pool * edge_dark;
	}

	// ---- h) wet-in-wet diffusion from a wide soft copy of the picture
	float df_d = diffuse_dark * s;
	float df_l = diffuse_light * s;
	if (df_d + df_l > 0.0) {
		vec3 soft = min(textureLod(screen_tex, uv, diffuse_lod).rgb, vec3(4.0));
		// lamps and other very bright things keep their punch
		float keep = 1.0 - smoothstep(1.5, 3.0, luma(col));
		col += df_l * max(soft - col, vec3(0.0)) - df_d * keep * max(col - soft, vec3(0.0));
	}

	// ---- a) soft outlines from depth (silhouettes) + normals (creases)
	float ol = outline_strength * s;
	if (ol > 0.0) {
		float w = max(1.0, outline_width * vp.y / 1080.0);
		// brush-pen weight: the line swells and thins along its length
		float lwn = vnoise(rp / 42.0 + vec2(2.3, 8.9));
		w *= mix(1.0, 0.65 + 0.8 * lwn, line_weight_var);
		vec2 px = max(w, 1.0) * texel;
		if (dc > 1e-7) { // not sky
			float dl = textureLod(depth_tex, euv - vec2(px.x, 0.0), 0.0).r;
			float dr = textureLod(depth_tex, euv + vec2(px.x, 0.0), 0.0).r;
			float dd = textureLod(depth_tex, euv - vec2(0.0, px.y), 0.0).r;
			float du = textureLod(depth_tex, euv + vec2(0.0, px.y), 0.0).r;
			// Reversed-Z raw depth ~ 1/z, which is linear in screen space on planes:
			// the 2nd difference is ~0 on flat/grazing surfaces and large at silhouettes.
			// Positive = this pixel is the near side of the jump -> 1 px line on the front object.
			float eh = (2.0 * dc - dl - dr) / dc;
			float ev = (2.0 * dc - dd - du) / dc;
			float depth_edge = smoothstep(depth_threshold, depth_threshold * 2.5, max(eh, ev));
			float depth_disc = max(abs(eh), abs(ev));

			// Creases from view-space normals (one-sided -> 1 px).
			vec3 nc = textureLod(normal_tex, euv, 0.0).xyz * 2.0 - 1.0;
			vec3 nr = textureLod(normal_tex, euv + vec2(px.x, 0.0), 0.0).xyz * 2.0 - 1.0;
			vec3 nu = textureLod(normal_tex, euv - vec2(0.0, px.y), 0.0).xyz * 2.0 - 1.0;
			float ne = max(1.0 - dot(nc, nr), 1.0 - dot(nc, nu));
			float normal_edge = smoothstep(normal_threshold, normal_threshold + 0.25, ne);
			// silhouettes are handled by depth; avoid double lines there
			normal_edge *= 1.0 - smoothstep(depth_threshold * 0.5, depth_threshold * 1.5, depth_disc);

			float fade = 1.0 - smoothstep(outline_fade_start, outline_fade_end, lin_depth);
			// inner crease lines stop at half the distance: far buildings keep a clean silhouette
			// line instead of a scribble of window and ledge lines
			float fade_in = 1.0 - smoothstep(outline_fade_start * 0.5, outline_fade_end * 0.5, lin_depth);

			float edge = max(depth_edge * fade, normal_edge * 0.75 * fade_in);
			// ink: darkened version of the local colour (wash, not black).
			// Darken in a compressed (reinhard) space so bright HDR snow still gets a visible line.
			vec3 cc = col / (1.0 + col);
			vec3 ink = cc * ink_tint;
			ink = ink / max(1.0 - ink, vec3(1e-3));
			col = mix(col, ink, edge * ol * mix(1.0, clamp(0.45 + 1.1 * lwn, 0.0, 1.0), line_weight_var));
		}
	}

	// ---- i) glazing: tones settle into layers of wash with a wandering border and a darker wet edge
	float gz = glaze_strength * s;
	if (gz > 0.0) {
		float l = luma(col);
		float lc = l / (1.0 + l);
		vec2 gq = rp / 120.0;
		float gn = vnoise(gq) * 0.65 + vnoise(gq * 2.7 + vec2(9.2, 3.3)) * 0.35;
		float t = lc * glaze_bands + (gn - 0.5) * 0.9;
		float fi = floor(t);
		float f = t - fi;
		float gw = 0.17;
		float q = clamp((fi + smoothstep(0.5 - gw, 0.5 + gw, f)) / glaze_bands, 0.0, 0.97);
		// the darkest tones and the lamps keep their own value
		float guard = smoothstep(0.6 / glaze_bands, 1.6 / glaze_bands, lc) * (1.0 - smoothstep(0.80, 0.92, lc));
		col *= mix(1.0, (q / (1.0 - q)) / max(l, 1e-4), gz * guard);
		float rim = exp(-pow((f - (0.5 - gw)) / (gw * 0.9), 2.0));
		col *= 1.0 - glaze_edge * gz * guard * rim * (1.0 - 0.6 * is_sky);
	}

	// ---- c) paper grain (static, screen-space)
	float pp = paper_strength * s;
	if (pp > 0.0) {
		float h = paper_height(rp / paper_scale);
		// darker pigment settles more into paper valleys (granulation)
		float l = luma(col);
		float tone = l / (l + 0.35);
		float amount = paper_contrast * pp * mix(1.0, 0.7, tone);
		// keep faces and hands close to the camera, and the sky, almost clean
		amount *= mix(0.45, 1.0, smoothstep(2.5, 25.0, lin_depth)) * (1.0 - 0.5 * is_sky);
		// apply in compressed space so the grain also shows on bright snow
		vec3 cc = col / (1.0 + col);
		cc *= 1.0 + (h - 0.5) * 2.0 * amount;
		cc = min(cc, vec3(0.995));
		col = cc / (1.0 - cc);
	}

	// ---- c2) pigment density wash (static, screen-space, low frequency)
	float wa = wash_strength * s * mix(wash_near_keep, 1.0, smoothstep(wash_near_start, wash_near_end, lin_depth));
	if (wa > 0.0) {
		vec2 q = rp / (wash_wavelength * paper_scale);
		// the sky is one big soft wash: larger blooms
		q *= mix(1.0, 0.45, is_sky);
		float n = vnoise(q) * 0.6 + vnoise(q * 2.3 + vec2(5.1, 1.7)) * 0.4;
		// long diagonal brush streaks
		vec2 bq = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * rp;
		float br = vnoise(bq * vec2(0.0045, 0.075)) * 0.6 + vnoise(bq * vec2(0.011, 0.19) + vec2(3.7, 11.0)) * 0.4;
		n = mix(n, br, brush_amount);
		float dens = 1.0 + (n - 0.5) * 2.0 * wash_amount * wa * mix(1.0, wash_sky, is_sky);
		vec3 cc = col / (1.0 + col);
		cc = cc - (cc - cc * cc) * (dens - 1.0);
		col = cc / max(1.0 - cc, vec3(1e-3));
	}

	// ---- e) soft grade
	float g = grade_strength * s;
	if (g > 0.0) {
		float l = luma(col);
		vec3 graded = max(mix(vec3(l), col, 1.0 + saturation), vec3(0.0));
		float tone = l / (l + 0.35);
		graded *= mix(shadow_tint, highlight_tint, smoothstep(0.2, 0.75, tone));
		graded += ink_floor * (1.0 - tone) * (1.0 - tone);
		vec2 d = (SCREEN_UV - 0.5) * vec2(vp.x / vp.y, 1.0);
		// pooled pigment in the corners, with an uneven hand-made border
		float vd = dot(d, d) * 1.6 + (vnoise(rp / 170.0 + vec2(7.7, 1.3)) - 0.5) * 0.22;
		graded *= mix(vec3(1.0), vignette_tint, vignette * smoothstep(0.15, 0.85, vd));
		col = mix(col, graded, g);
	}

	// ---- k) cartoon speed lines: tapered ink and white strokes from the picture edges, redrawn 14 times a second
	float sp = speed_lines * s;
	if (sp > 0.0) {
		vec2 c = (SCREEN_UV - 0.5) * vec2(vp.x / vp.y, 1.0);
		float r = length(c);
		float a = atan(c.y, c.x) / 6.2831853 * 150.0;
		float id = floor(a);
		float fa = a - id;
		float tick = floor(TIME * 14.0);
		float h1 = hash12(vec2(id, tick));
		float h2 = hash12(vec2(id + 17.0, tick * 1.7 + 3.0));
		float start = mix(0.44, 0.78, h2);
		float along = smoothstep(start, start + 0.3, r);
		float hw = 0.5 * along * mix(0.15, 0.42, h2);
		float ln = (1.0 - smoothstep(hw * 0.55, hw + 1e-4, abs(fa - 0.5))) * along * step(1.0 - 0.3 * sp, h1);
		float l = luma(col);
		vec3 light = col + (0.3 + l) * vec3(0.80, 0.86, 1.0);
		vec3 dark = col * ink_tint;
		col = mix(col, mix(light, dark, step(0.62, hash12(vec2(id, 91.0)))), ln * 0.7);
	}

	// ---- k) unpainted paper margin: the wash stops short of the sheet edge
	float pe = paper_edge * s;
	if (pe > 0.0) {
		vec2 ed = min(SCREEN_UV, 1.0 - SCREEN_UV) * vec2(vp.x / vp.y, 1.0);
		float rag = vnoise(rp / 46.0) * 0.6 + vnoise(rp / 13.0 + vec2(3.1, 7.7)) * 0.4;
		float wdt = paper_edge_width * (0.45 + 1.1 * rag);
		float m = 1.0 - smoothstep(wdt * 0.7, wdt, min(ed.x, ed.y));
		// the paper is lit like the scene: bright cream by day, dim at night
		float al = luma(min(textureLod(screen_tex, SCREEN_UV, 7.0).rgb, vec3(4.0)));
		vec3 sheet = vec3(1.0, 0.965, 0.87) * clamp(al * 1.5 + 0.02, 0.04, 1.6);
		col = mix(col, sheet, m * pe);
	}

	ALBEDO = col;
	ALPHA = 1.0;
}
