// Big Head Ranch - window panes of the neighbourhood houses (homes seat).
// By day: cool sky-blue glass. As night falls (global g_night) the rooms where somebody is home
// (vertex colour alpha = 1) glow in their own warm colour; the others stay dark.
shader_type spatial;
render_mode cull_back;

global uniform float g_night;

void fragment() {
	vec3 day = mix(vec3(0.34, 0.47, 0.62), vec3(0.62, 0.76, 0.9), UV.y * 0.8 + 0.1);
	// a soft diagonal glint
	day += vec3(0.12) * smoothstep(0.08, 0.0, abs(UV.x + UV.y - 0.9));
	float lit = COLOR.a;
	vec3 warm = COLOR.rgb;
	// curtains: a slightly darker band at both sides of a lit room
	float curtain = 1.0 - 0.25 * smoothstep(0.3, 0.5, abs(UV.x - 0.5));
	vec3 night = mix(vec3(0.05, 0.07, 0.11), warm * curtain, lit);
	ALBEDO = mix(day, night, g_night);
	EMISSION = warm * curtain * lit * g_night * 1.6;
	ROUGHNESS = 0.25;
	SPECULAR = 0.4;
}
