// New Evergreen (city seat): warm pools of light painted on the ground under street lamps and in front of
// shop windows. Costs almost nothing (no real lamps): flat pieces that add their colour after dark.
// UV2.x = 0: round pool (lamp)   UV2.x = 1: light spilling out of a shop window (bright at UV.y = 0, the wall)
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

global uniform float g_night;
uniform float strength = 0.55;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float round_pool = pow(clamp(1.0 - length(d), 0.0, 1.0), 1.6);
	float spill = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.8) * smoothstep(0.0, 0.18, 1.0 - abs(d.x));
	float a = mix(round_pool, spill, step(0.5, UV2.x));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * a * strength * clamp(g_night, 0.0, 1.0);
}
