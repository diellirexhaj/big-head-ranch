// Big Head Ranch - winter sky.
// Day: pale blue horizon -> deep clear blue overhead, soft sunlit clouds.
// Dusk: gold toward the sun, rose band, lavender dome, big warm sun, lit cloud edges.
// Night: deep blue, twinkling stars, a soft milky way, a gibbous moon with a halo and,
// on some nights, northern lights.
//
// No TIME is used on purpose (TIME makes Godot treat the sky as "realtime" and re-render
// the radiance map at full rate). Animation comes from the global g_sky_time set by
// world.gd; stars, moon detail and aurora are skipped in the radiance (ambient) pass.
// Scenes that only set day_amount / sunset_amount (menu backdrop) get the sun from LIGHT0.
shader_type sky;

uniform float day_amount : hint_range(0.0, 1.0) = 1.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sky_energy : hint_range(0.0, 4.0) = 1.0;
// World-space direction TO the sun / moon. Zero = use LIGHT0 as the sun.
uniform vec3 sun_dir = vec3(0.0);
uniform vec3 moon_dir = vec3(0.35, 0.78, 0.51);
uniform float moon_vis : hint_range(0.0, 1.0) = 0.0;
// Seconds, set from script. A global on purpose: changing it does not make Godot
// re-render the ambient light map the way a material uniform would.
global uniform float g_sky_time;
// 0 = no northern lights tonight.
uniform float aurora_amount : hint_range(0.0, 1.0) = 0.0;
// false on the Low preset: no twinkle, aurora, milky way or moon detail.
uniform bool fancy = true;

group_uniforms day;
uniform vec4 day_zenith : source_color = vec4(0.22, 0.46, 0.86, 1.0);
uniform vec4 day_horizon : source_color = vec4(0.74, 0.85, 0.96, 1.0);

group_uniforms sunset;
uniform vec4 sunset_horizon : source_color = vec4(1.0, 0.60, 0.26, 1.0);
uniform vec4 sunset_high : source_color = vec4(0.99, 0.66, 0.55, 1.0);
uniform vec4 sunset_sun : source_color = vec4(1.0, 0.78, 0.32, 1.0);

group_uniforms night;
uniform vec4 night_zenith : source_color = vec4(0.012, 0.028, 0.095, 1.0);
uniform vec4 night_horizon : source_color = vec4(0.07, 0.125, 0.30, 1.0);
uniform float star_density : hint_range(0.0, 1.0) = 0.45;
uniform float star_brightness : hint_range(0.0, 10.0) = 3.0;

group_uniforms sun;
uniform vec4 sun_color : source_color = vec4(1.0, 0.93, 0.80, 1.0);
uniform vec4 moon_color : source_color = vec4(0.82, 0.88, 1.0, 1.0);
// Angular radius in radians (0.03 ~ 1.7 deg, a soft stylised disc).
uniform float sun_size : hint_range(0.005, 0.2) = 0.035;
uniform float sun_disc_energy : hint_range(0.0, 20.0) = 5.0;
uniform float sun_glow : hint_range(0.0, 2.0) = 0.45;
uniform float moon_size : hint_range(0.005, 0.2) = 0.052;
uniform float moon_energy : hint_range(0.0, 10.0) = 2.4;

group_uniforms ground;
uniform vec4 ground_color : source_color = vec4(0.80, 0.84, 0.90, 1.0);

group_uniforms clouds;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_softness : hint_range(0.05, 0.6) = 0.3;
uniform float cloud_scale : hint_range(0.1, 4.0) = 1.0;
uniform vec2 cloud_offset = vec2(0.0);
// Drift in cloud-plane units per second of g_sky_time.
uniform vec2 cloud_wind = vec2(0.006, 0.002);
uniform vec4 cloud_color : source_color = vec4(1.0, 0.99, 0.97, 1.0);
group_uniforms;

float sky_hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float sky_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float sky_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(sky_hash12(i), sky_hash12(i + vec2(1.0, 0.0)), u.x),
			mix(sky_hash12(i + vec2(0.0, 1.0)), sky_hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float sky_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += sky_vnoise(p) * a;
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v / 0.9375;
}

vec3 sky_gradient(float y, float sun_az) {
	float yh = clamp(y, 0.0, 1.0);
	vec3 day = mix(day_horizon.rgb, day_zenith.rgb, pow(yh, 0.5));
	// a touch deeper straight overhead, like a clear frosty day
	day *= mix(1.0, 0.86, smoothstep(0.35, 1.0, yh));
	vec3 night = mix(night_horizon.rgb, night_zenith.rgb, pow(yh, 0.42));
	vec3 col = mix(night, day, day_amount);
	if (sunset_amount > 0.001) {
		// the afterglow dims as the light goes
		float dim = mix(0.30, 1.0, smoothstep(0.0, 0.5, day_amount));
		// the dome deepens to a dusky blue with a breath of violet
		vec3 dome = mix(col, col * vec3(0.76, 0.84, 1.0) + vec3(0.02, 0.01, 0.03) * dim, sunset_amount * 0.7);
		// warm band: rose above, orange at the horizon, gold toward the sun
		vec3 warm = mix(sunset_high.rgb, sunset_horizon.rgb, exp(-yh * 7.0));
		warm = mix(warm, sunset_sun.rgb, pow(sun_az, 2.5) * exp(-yh * 5.0));
		float w = sunset_amount * exp(-yh * 4.2) * mix(0.50, 1.0, sun_az);
		col = mix(dome, warm * dim, clamp(w, 0.0, 1.0));
	}
	return col;
}

vec3 sky_stars(vec3 d, float scale, float density, float size) {
	vec3 p = d * scale;
	vec3 id = floor(p);
	float h = sky_hash13(id);
	if (h < 1.0 - density) {
		return vec3(0.0);
	}
	vec3 f = fract(p);
	vec3 c = vec3(sky_hash13(id + 1.3), sky_hash13(id + 2.7), sky_hash13(id + 4.1)) * 0.6 + 0.2;
	float mag = 0.35 + 0.65 * sky_hash13(id + 9.1);
	float twinkle = 1.0;
	if (fancy) {
		twinkle = 0.70 + 0.30 * sin(g_sky_time * (1.5 + 3.5 * sky_hash13(id + 6.3)) + h * 300.0);
	}
	float st = smoothstep(size, 0.0, length(f - c)) * mag * twinkle;
	vec3 tint = mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.93, 0.80), sky_hash13(id + 5.5));
	return st * tint;
}

// Northern lights: two layers of slowly waving curtains with fine vertical rays,
// green at the bottom and violet at the top.
vec3 sky_aurora(vec3 d) {
	float h = d.y;
	float mask = smoothstep(0.04, 0.22, h) * (1.0 - smoothstep(0.50, 0.95, h));
	// strongest to the north (-Z), none to the south where the moon hangs
	mask *= smoothstep(-0.45, 0.55, -d.z);
	if (mask < 0.002) {
		return vec3(0.0);
	}
	vec2 p = d.xz / (h + 0.30);
	float t = g_sky_time;
	float a = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 q = p * (0.8 + fi * 0.55) + vec2(fi * 7.3, fi * 3.1);
		float wv = sky_vnoise(q * 0.7 + vec2(t * 0.02, fi));
		float fold = sin(q.y * 2.4 + wv * 7.0 + t * (0.05 + fi * 0.02));
		float curtain = pow(1.0 - abs(fold), 5.0);
		float rays = 0.45 + 0.55 * sky_vnoise(vec2(q.x * 9.0 + wv * 4.0, t * 0.15 + fi * 5.0));
		float patchy = smoothstep(0.25, 0.65, sky_vnoise(q * 0.35 + vec2(-t * 0.01, 4.0 + fi)));
		a += curtain * rays * patchy * (1.0 - fi * 0.35);
	}
	vec3 col = mix(vec3(0.12, 1.0, 0.50), vec3(0.50, 0.28, 0.95), smoothstep(0.12, 0.55, h));
	return col * a * mask;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 l0 = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.3, -1.0);
	vec3 sdir = dot(sun_dir, sun_dir) > 0.25 ? normalize(sun_dir) : l0;
	vec3 mdir = normalize(moon_dir);
	float y = d.y;
	float sun_az = 0.5;
	if (length(d.xz) > 1e-4 && length(sdir.xz) > 1e-4) {
		sun_az = clamp(dot(normalize(d.xz), normalize(sdir.xz)) * 0.5 + 0.5, 0.0, 1.0);
	}
	vec3 col = sky_gradient(y, sun_az);
	float night = (1.0 - smoothstep(0.0, 0.35, day_amount)) * (1.0 - sunset_amount * 0.75);

	// below the horizon: soft snowy ground haze (blue at night so ambient light stays blue)
	if (y < 0.0) {
		vec3 gnd = mix(vec3(0.05, 0.08, 0.18), ground_color.rgb, day_amount);
		gnd = mix(gnd, gnd * vec3(1.05, 0.92, 0.9), sunset_amount * 0.4);
		col = mix(col, gnd, smoothstep(0.0, -0.12, y));
	}

	float sd = max(dot(d, sdir), 0.0);
	float sun_vis = smoothstep(-0.12, 0.02, sdir.y);
	vec3 sun_col = mix(sun_color.rgb, sunset_sun.rgb, sunset_amount * 0.8);

	// milky way + stars (not baked into ambient / radiance)
	vec3 star_col = vec3(0.0);
	if (!AT_CUBEMAP_PASS && night > 0.01 && y > 0.0) {
		float lift = smoothstep(0.02, 0.3, y);
		vec3 st = sky_stars(d, 190.0, star_density * 0.075, 0.26);
		if (fancy) {
			// a few big bright ones
			st += sky_stars(d, 64.0, star_density * 0.022, 0.11) * 2.6;
			// milky way: a soft band across the sky with extra star dust
			float band = dot(d, normalize(vec3(0.42, 0.48, -0.77)));
			float mw = exp(-band * band * 11.0);
			if (mw > 0.02) {
				float dust = sky_vnoise(d.xz * 5.0 + d.y * 3.0) * 0.6 + sky_vnoise(d.zy * 11.0 + 3.7) * 0.4;
				mw *= smoothstep(0.25, 0.8, dust);
				st += sky_stars(d, 310.0, 0.16, 0.30) * mw * 0.8;
				col += vec3(0.035, 0.045, 0.085) * mw * night * lift;
			}
		}
		star_col = st * star_brightness * night * night * lift;
	}

	// clouds: plane projection, slow drift, lit from the sun (or moon) side
	float cloud_a = 0.0;
	if (cloud_coverage > 0.0 && y > 0.0) {
		vec2 cuv = d.xz / (y + 0.14) * 0.55 * cloud_scale + cloud_offset + cloud_wind * g_sky_time;
		float n = sky_fbm(cuv);
		float thr = mix(0.74, 0.34, cloud_coverage);
		float c = smoothstep(thr, thr + cloud_softness * 0.55, n);
		c *= smoothstep(0.015, 0.20, y); // fade toward the horizon
		if (c > 0.002) {
			float light_side = 0.6;
			if (!AT_CUBEMAP_PASS) {
				vec3 ldir = (day_amount > 0.12 || sunset_amount > 0.3) ? sdir : mdir;
				vec2 l2 = ldir.xz / max(length(ldir.xz), 1e-3);
				float n2 = sky_fbm(cuv + l2 * 0.20);
				light_side = clamp((n - n2) * 4.0 + 0.55, 0.0, 1.0);
			}
			// day: white tops, blue-grey undersides
			vec3 lit = cloud_color.rgb * 1.15;
			vec3 shade = cloud_color.rgb * vec3(0.66, 0.74, 0.90);
			// dusk: gold / coral lit edges, violet bodies
			float warm_side = mix(0.55, 1.0, sun_az);
			lit = mix(lit, vec3(1.25, 0.72, 0.42) * warm_side, sunset_amount * 0.9);
			shade = mix(shade, vec3(0.44, 0.40, 0.60), sunset_amount * 0.85);
			// night: dark blue with a moonlit edge
			float dn = smoothstep(0.0, 0.45, day_amount);
			lit = mix(vec3(0.16, 0.21, 0.36) * mix(0.6, 1.0, moon_vis), lit, dn);
			shade = mix(vec3(0.035, 0.055, 0.12), shade, dn);
			vec3 cc = mix(shade, lit, light_side);
			// silver / gold lining close to the sun
			cc += sun_col * pow(sd, 10.0) * 0.45 * sun_vis * max(day_amount, 0.2);
			cloud_a = c * 0.94;
			col = mix(col, cc, cloud_a);
		}
	}
	col += star_col * (1.0 - cloud_a);

	// northern lights (behind the clouds)
	if (fancy && !AT_CUBEMAP_PASS && aurora_amount > 0.001 && night > 0.05 && y > 0.0) {
		col += sky_aurora(d) * aurora_amount * night * (1.0 - cloud_a * 0.85) * 0.85;
	}

	// sun: wide warm halo + disc (bigger and golden when low)
	float halo = pow(sd, 64.0) * 0.55 + pow(sd, 8.0) * 0.22;
	col += sun_col * halo * sun_glow * (1.0 + sunset_amount) * sun_vis * max(day_amount, sunset_amount * 0.3);
	if (!AT_CUBEMAP_PASS && sun_vis > 0.001) {
		float ang = acos(clamp(dot(d, sdir), -1.0, 1.0));
		float size = sun_size * (1.0 + 0.45 * sunset_amount);
		float disc = 1.0 - smoothstep(size * 0.82, size, ang);
		disc *= smoothstep(-0.015, 0.0, y) * sun_vis * (1.0 - cloud_a * 0.6);
		col = mix(col, sun_col * sun_disc_energy * mix(0.5, 1.0, day_amount), disc);
	}

	// moon: halo + gibbous disc with soft grey seas
	if (moon_vis > 0.001) {
		float md = max(dot(d, mdir), 0.0);
		col += moon_color.rgb * (pow(md, 400.0) * 0.30 + pow(md, 28.0) * 0.07) * moon_vis * (1.0 - cloud_a * 0.5);
		if (!AT_CUBEMAP_PASS && md > 0.99) {
			vec3 up = abs(mdir.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
			vec3 mr = normalize(cross(up, mdir));
			vec3 mu = cross(mdir, mr);
			vec2 lp = vec2(dot(d, mr), dot(d, mu)) / moon_size;
			float r = length(lp);
			if (r < 1.0) {
				float nz = sqrt(max(1.0 - r * r, 0.0));
				float phase = smoothstep(-0.30, 0.12, dot(vec3(lp, nz), normalize(vec3(0.62, 0.30, 0.55))));
				float seas = 0.0;
				if (fancy) {
					seas = smoothstep(0.45, 0.72, sky_vnoise(lp * 2.2 + 4.0)) * 0.24 + smoothstep(0.5, 0.8, sky_vnoise(lp * 5.0 + 9.0)) * 0.10;
				}
				vec3 mc = moon_color.rgb * moon_energy * (1.0 - seas) * mix(0.05, 1.0, phase) * mix(0.82, 1.0, nz);
				float edge = 1.0 - smoothstep(0.90, 1.0, r);
				col = mix(col, mc, edge * moon_vis * (1.0 - cloud_a * 0.7));
			}
		}
	}

	COLOR = col * sky_energy;
}
