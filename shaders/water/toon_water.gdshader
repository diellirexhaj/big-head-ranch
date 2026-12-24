// Big Head Ranch - running winter water: rivers, streams, the open middle of a half-frozen lake.
// Opaque and cheap on purpose: no transparency, no screen reads, no textures (use Toon.water_mat()).
// Lighting is the shared toon light, the soft reflection is the sky itself (free).
//
// Two ways to feed it:
//  - any flat mesh: leave uv_river off, set flow_dir (world x,z). The water runs that way everywhere.
//  - a river ribbon mesh: turn uv_river on. UV.x = 0 at one bank, 1 at the other; UV.y = metres along
//    the river (it runs toward +UV.y); set width_m. Then the banks get an ice shelf and foam.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/toon/toon_common.gdshaderinc"

uniform vec4 water_deep : source_color = vec4(0.08, 0.27, 0.44, 1.0);
uniform vec4 water_shallow : source_color = vec4(0.22, 0.50, 0.64, 1.0);
uniform vec4 foam_color : source_color = vec4(0.90, 0.96, 1.0, 1.0);
uniform vec4 bank_ice : source_color = vec4(0.82, 0.91, 0.97, 1.0);
uniform vec2 flow_dir = vec2(1.0, 0.0);
// metres per second
uniform float flow_speed = 1.4;
uniform bool uv_river = false;
uniform float width_m = 10.0;
// share of the width that is frozen along each bank (uv_river only), 0 = open water bank to bank
uniform float ice_edge : hint_range(0.0, 0.5) = 0.16;
uniform float reflect_amount : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(VERTEX);
	// s = metres along the flow, t = metres across it
	float s;
	float t;
	float bank = 1.0;
	if (uv_river) {
		s = UV.y;
		t = UV.x * width_m;
		bank = min(UV.x, 1.0 - UV.x);
	} else {
		vec2 d = normalize(flow_dir + vec2(0.00001, 0.0));
		s = dot(wp.xz, d);
		t = dot(wp.xz, vec2(-d.y, d.x));
	}
	float run = s - TIME * flow_speed;

	// long soft streaks pulled along the flow, two layers at different speeds
	float a = toon_vnoise3(vec3(t * 0.8, run * 0.16, 0.0));
	float b = toon_vnoise3(vec3(t * 2.1 + 4.0, (run - TIME * flow_speed * 0.6) * 0.42, 3.0));
	float band = a * 0.62 + b * 0.38;
	vec3 col = mix(water_deep.rgb, water_shallow.rgb, smoothstep(0.34, 0.68, band));

	// painted highlight lines riding on the current (fade with distance, never shimmer)
	float fade = 1.0 - smoothstep(50.0, 120.0, dist);
	float aa = fwidth(band);
	float line_w = 0.012;
	float hl = (1.0 - smoothstep(line_w, line_w + aa, abs(band - 0.6))) * clamp(line_w * 2.5 / (line_w + aa), 0.0, 1.0);
	col = mix(col, foam_color.rgb, hl * 0.55 * fade);

	float gloss = 1.0;
	if (uv_river && ice_edge > 0.0) {
		// ragged ice shelf along both banks, with a line of foam where the water meets it
		float edge_n = toon_vnoise3(vec3(s * 0.22, UV.x * 3.0, 5.0)) * 0.6 + toon_vnoise3(vec3(s * 0.9, UV.x * 7.0, 8.0)) * 0.4;
		float e = bank - ice_edge * (0.55 + edge_n * 0.9);
		float ew = max(fwidth(e), 0.002);
		float shelf = 1.0 - smoothstep(-ew, ew, e);
		float foam = (1.0 - smoothstep(0.0, 0.035, e)) * (1.0 - shelf) * (0.6 + 0.4 * b);
		col = mix(col, foam_color.rgb, foam * 0.8);
		// the shelf: pale ice, a little darker right at the wet edge
		vec3 ice = bank_ice.rgb * mix(0.86, 1.0, smoothstep(-0.05, -0.005, -abs(e) * shelf - (1.0 - shelf)));
		col = mix(col, ice, shelf);
		gloss = 1.0 - shelf * 0.8;
	}

	ALBEDO = col * albedo.rgb;
	v_snow = 0.0;
	v_up = 1.0;
	// tiny ripples tilt the mirror so the reflected sky wobbles a little
	vec3 tilt = vec3(a - 0.5, 0.0, b - 0.5) * 0.10 * gloss * fade;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt, 0.0)).xyz);
	ROUGHNESS = mix(0.7, 0.12, gloss);
	METALLIC = 0.0;
	SPECULAR = reflect_amount;
	EMISSION = emission_color.rgb * emission_strength;
}
