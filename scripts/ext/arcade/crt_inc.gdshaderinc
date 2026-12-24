// Old-TV look shared by the cabinet screen (3D) and the full-screen play view (2D): curved glass,
// scanlines, soft glow, darker corners, a faint reflection. Written for Big Head Ranch.
vec3 crt_look(sampler2D tex, vec2 uv0, float t, float curve, float lines) {
	vec2 c = uv0 * 2.0 - 1.0;
	c += c * (c.yx * c.yx) * curve;
	vec2 uv = c * 0.5 + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec3(0.0);
	}
	vec3 col = texture(tex, uv).rgb;
	// glow: a little of the neighbours bleeds in
	vec2 o = vec2(1.6 / 160.0, 1.6 / 120.0);
	vec3 blur = texture(tex, uv + vec2(o.x, 0.0)).rgb + texture(tex, uv - vec2(o.x, 0.0)).rgb
		+ texture(tex, uv + vec2(0.0, o.y)).rgb + texture(tex, uv - vec2(0.0, o.y)).rgb;
	col = col * 0.86 + blur * 0.085;
	// scanlines + a slow rolling band
	float s = 0.80 + 0.20 * sin(uv.y * lines * 6.28318);
	float roll = 1.0 + 0.03 * sin(uv.y * 9.0 - t * 2.2);
	col *= s * roll * (1.0 + 0.012 * sin(t * 47.0));
	// darker corners, soft edge
	float vig = 1.0 - 0.32 * dot(c, c) * 0.5;
	float edge = smoothstep(0.0, 0.025, uv.x) * smoothstep(1.0, 0.975, uv.x) * smoothstep(0.0, 0.03, uv.y) * smoothstep(1.0, 0.97, uv.y);
	col *= vig * edge;
	// glass reflection (top left)
	float refl = smoothstep(0.55, 0.0, length(uv0 - vec2(0.22, 0.12))) * 0.07;
	return col * 1.18 + vec3(refl);
}
