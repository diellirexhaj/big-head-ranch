// Big Head Ranch - toon foliage variant: same lighting/snow as toon.gdshader,
// plus alpha scissor (with alpha-to-coverage AA under MSAA), double-sided,
// and a gentle vertex wind sway that grows with the vertex's local height.
//
// Model foliage with its pivot at the base (y = 0 at the ground).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, alpha_to_coverage;

#include "res://shaders/toon/toon_common.gdshaderinc"

group_uniforms foliage;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;
uniform float wind_strength : hint_range(0.0, 0.5) = 0.04;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.1;
// Sway grows with (local height * wind_height_scale)^2.
uniform float wind_height_scale : hint_range(0.0, 2.0) = 0.35;
uniform vec2 wind_direction = vec2(1.0, 0.35);
group_uniforms;

void vertex() {
	float h = max(VERTEX.y, 0.0) * wind_height_scale;
	vec3 obj = NODE_POSITION_WORLD;
	float phase = dot(obj.xz, vec2(0.37, 0.71)) + VERTEX.x * 0.4 + VERTEX.z * 0.3;
	float sway = sin(TIME * wind_speed + phase) * 0.7 + sin(TIME * wind_speed * 2.3 + phase * 1.7) * 0.3;
	vec2 dir = normalize(wind_direction + vec2(0.0001));
	// Local-space offset (fine for props that are only rotated around Y).
	VERTEX.xz += dir * sway * wind_strength * h * h;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV * uv_scale);
	vec3 base = albedo.rgb * tex.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	float snow;
	float up;
	ALBEDO = toon_surface(base, NORMAL, VERTEX, INV_VIEW_MATRIX, snow, up);
	v_snow = snow;
	v_up = up;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.2;
	EMISSION = emission_color.rgb * emission_strength;
	ALPHA = albedo.a * tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * uv_scale * vec2(textureSize(albedo_tex, 0));
}
