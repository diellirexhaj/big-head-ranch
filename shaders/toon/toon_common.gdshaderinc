// Big Head Ranch - shared toon lighting + snow code.
// Included by toon.gdshader and toon_foliage.gdshader. Not a material on its own.
//
// Requires the project-wide shader global (Project Settings > Shader Globals):
//   g_snow (float, 0..1) = world snow coverage.

// ---------------------------------------------------------------- surface
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec2 uv_scale = vec2(1.0);
uniform bool use_vertex_color = false;
// 1 = world props/terrain, 0 = characters, cars, anything that moves.
uniform float snow_receive : hint_range(0.0, 1.0) = 1.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength : hint_range(0.0, 16.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.25;

group_uniforms lighting;
// How far light wraps past the terminator (0 = lambert, 1 = half-lambert-ish).
uniform float wrap_amount : hint_range(0.0, 1.0) = 0.5;
uniform float band_count : hint_range(1.0, 5.0, 1.0) = 3.0;
// Width of the smooth step between bands (0.5 = no visible bands).
uniform float band_softness : hint_range(0.02, 0.5) = 0.2;
// 0 = continuous wrap shading, 1 = fully banded.
uniform float band_mix : hint_range(0.0, 1.0) = 0.6;
// Sunlight let through inside shadows (keeps shadows soft, never black).
uniform float shadow_lift : hint_range(0.0, 0.5) = 0.06;
// Warm tint multiplied into direct sunlight (omni lights keep their own colour).
uniform vec4 light_warmth : source_color = vec4(1.0, 0.96, 0.89, 1.0);
// Cool fill added on the side facing away from the sun / in shadow.
uniform vec4 shadow_fill : source_color = vec4(0.45, 0.55, 0.9, 1.0);
uniform float shadow_fill_strength : hint_range(0.0, 0.5) = 0.1;
// Optional faint soft highlight (0 = none).
uniform float specular_strength : hint_range(0.0, 1.0) = 0.0;

group_uniforms snow;
uniform vec4 snow_color : source_color = vec4(0.88, 0.91, 0.95, 1.0);
uniform float snow_noise_scale = 0.45;
uniform float snow_breakup : hint_range(0.0, 1.0) = 0.55;
uniform float snow_edge_softness : hint_range(0.005, 0.4) = 0.02;
group_uniforms;

global uniform float g_snow;

// fragment -> light
varying float v_snow;
varying float v_up;

// ---------------------------------------------------------------- noise
float toon_hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float toon_vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = toon_hash13(i);
	float n100 = toon_hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = toon_hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = toon_hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = toon_hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = toon_hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = toon_hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = toon_hash13(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

// 0..1, mean ~0.5
float toon_snow_noise(vec3 p) {
	float n = toon_vnoise3(p) * 0.55;
	n += toon_vnoise3(p * 2.7 + 11.3) * 0.28;
	n += toon_vnoise3(p * 7.9 + 3.7) * 0.17;
	return n;
}

// Snow amount 0..1 from world normal / world position; `receive` = how much snow this surface takes.
float toon_snow_mask_k(vec3 world_n, vec3 world_p, float receive) {
	float cover = clamp(g_snow * receive, 0.0, 1.0);
	if (cover <= 0.001) {
		return 0.0;
	}
	float n = toon_snow_noise(world_p * snow_noise_scale);
	// Higher coverage -> lower threshold -> steeper faces get snow too.
	float edge = mix(1.3, 0.55, cover);
	float m = world_n.y + (n - 0.5) * snow_breakup;
	// fairly crisp painterly edge, anti-aliased with the screen-space derivative
	float w = max(snow_edge_softness, fwidth(m) * 0.75);
	return smoothstep(edge - w, edge + w, m) * smoothstep(0.0, 0.1, cover);
}

float toon_snow_mask(vec3 world_n, vec3 world_p) {
	return toon_snow_mask_k(world_n, world_p, snow_receive);
}

// Shared fragment body. Returns final albedo; writes snow/up varyings via outs.
vec3 toon_surface_k(vec3 base, vec3 view_normal, vec3 view_pos, mat4 inv_view, float receive, out float snow, out float up) {
	vec3 wn = normalize((inv_view * vec4(view_normal, 0.0)).xyz);
	vec3 wp = (inv_view * vec4(view_pos, 1.0)).xyz;
	snow = toon_snow_mask_k(wn, wp, receive);
	up = wn.y;
	return mix(base, snow_color.rgb, snow);
}

vec3 toon_surface(vec3 base, vec3 view_normal, vec3 view_pos, mat4 inv_view, out float snow, out float up) {
	return toon_surface_k(base, view_normal, view_pos, inv_view, snow_receive, snow, up);
}

// ---------------------------------------------------------------- lighting
void light() {
	// Spot lights can hand over a tiny NEGATIVE attenuation just outside their cone (float
	// rounding); pow() of that is NaN, which glow then smears into big white blocks at night.
	float att = max(ATTENUATION, 0.0);
	float ndl = dot(NORMAL, LIGHT);
	// Snow scatters light: wrap a bit further on snow.
	float w = wrap_amount + v_snow * 0.15;
	float wrapped = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);

	// Gently smoothed bands.
	float x = wrapped * band_count;
	float banded = (floor(x) + smoothstep(0.5 - band_softness, 0.5 + band_softness, fract(x))) / band_count;
	float diffuse = mix(wrapped, banded, band_mix);

	float shade;
	vec3 tint;
	if (LIGHT_IS_DIRECTIONAL) {
		// ATTENUATION == shadow term for directional lights.
		float sh = mix(att, 1.0, shadow_lift);
		shade = diffuse * sh;
		tint = mix(vec3(1.0), light_warmth.rgb, shade);
	} else {
		// Omni/spot: ATTENUATION = distance falloff * shadow. Keep it, slightly softened.
		shade = diffuse * pow(att, 0.85);
		tint = vec3(1.0);
	}

	vec3 lc = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += lc * shade * tint;

	if (LIGHT_IS_DIRECTIONAL) {
		// Cool fill on the dark side (stronger on snow -> blue snow shadows).
		float lum = dot(lc, vec3(0.3333));
		DIFFUSE_LIGHT += lum * (1.0 - shade) * shadow_fill.rgb * shadow_fill_strength * (1.0 + v_snow * 0.8);
	}

	// Subtle rim, on the side facing the light. Suppressed on up-facing ground
	// so distant terrain at grazing angles doesn't glow.
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.6, 0.95, 1.0 - nv);
	rim *= 1.0 - smoothstep(0.45, 0.85, v_up);
	float facing = clamp(dot(LIGHT, -VIEW) * 0.35 + ndl * 0.5 + 0.45, 0.0, 1.0);
	float rim_att = LIGHT_IS_DIRECTIONAL ? mix(att, 1.0, 0.3) : att;
	DIFFUSE_LIGHT += lc * rim * rim_strength * facing * rim_att;

#ifdef TOON_WET
	// wet road sheen (shaders/road): lamp and moon light streak on the worn tyre lanes at night
	if (v_wet > 0.001) {
		vec3 hv = normalize(LIGHT + VIEW);
		float sp = pow(max(dot(NORMAL, hv), 0.0), 70.0);
		SPECULAR_LIGHT += lc * sp * v_wet * 1.6 * att;
	}
#endif

	if (specular_strength > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = smoothstep(0.55, 0.8, pow(max(dot(NORMAL, h), 0.0), 24.0));
		SPECULAR_LIGHT += lc * s * specular_strength * 0.35 * att;
	}
}
