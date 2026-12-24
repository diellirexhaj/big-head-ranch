// New Evergreen (city seat): one material for every window, shop window, lantern, bulb and lit sign.
// The vertex colour is the light colour; its alpha says what the piece is:
//   1.0 = flat window that lights up warm after dark (UV2 = two random numbers for curtains / blinds / a tree)
//   0.9 = shop window, lit a little by day and fully at night (UV2 = width and height in metres)
//   0.5 = lamp / bulb / neon piece (keeps its colour by day, glows at night)
//   0.0 = window that stays dark (plain glass)
shader_type spatial;
render_mode cull_back;

global uniform float g_night;
uniform float energy = 0.62;
uniform float lamp_energy = 2.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 lit = pow(COLOR.rgb, vec3(2.2));
	float kind = COLOR.a;
	float is_shop = step(0.8, kind) * (1.0 - step(0.95, kind));
	float is_win = step(0.95, kind);
	float is_lamp = step(0.25, kind) * (1.0 - step(0.8, kind));
	float n = clamp(g_night, 0.0, 1.0);
	vec2 uv = UV;

	// plain glass: darker at the bottom, a bit of sky at the top and at flat angles
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 glass = mix(vec3(0.05, 0.08, 0.13), vec3(0.36, 0.5, 0.68), clamp(uv.y * 0.55 + fres * 0.6, 0.0, 1.0));
	glass *= 1.0 - 0.6 * n;

	// ---- home window: lamp glow, curtains at the sides, sometimes a blind or a little lit tree
	float ra = UV2.x;
	float rb = UV2.y;
	float room = 0.7 + 0.45 * exp(-pow((uv.x - 0.5 - (ra - 0.5) * 0.5) * 1.7, 2.0) - pow((uv.y - 0.7) * 1.5, 2.0));
	float curtain = step(0.5 - 0.08 - 0.17 * ra, abs(uv.x - 0.5));
	room *= mix(1.0, 0.5, curtain);
	float blind_h = max(rb - 0.6, 0.0) * 1.6;
	float blind = step(1.0 - blind_h, uv.y);
	room *= mix(1.0, 0.62 + 0.14 * step(0.5, fract(uv.y * 16.0)), blind);
	vec3 win = lit * room;
	float has_tree = step(0.78, fract(ra * 7.31 + rb * 3.17));
	float tw = (0.66 - uv.y) * 0.36;
	float tree = has_tree * step(abs(uv.x - 0.5), tw) * step(0.06, uv.y) * (1.0 - blind);
	vec2 cell = floor(uv * vec2(11.0, 15.0));
	float dot_on = step(0.62, hash(cell + ra * 31.0));
	vec3 dot_col = mix(vec3(1.0, 0.25, 0.2), vec3(1.0, 0.85, 0.3), hash(cell + 3.7));
	vec3 tree_col = mix(vec3(0.03, 0.16, 0.07), dot_col * 2.2, dot_on);
	win = mix(win, tree_col, tree);

	// ---- shop window: a warm room with shelves of goods and hanging lamps
	vec2 m = uv * max(UV2, vec2(0.5));
	float top = max(UV2.y, 0.5);
	vec3 shop = lit * vec3(1.0, 0.8, 0.55) * (0.3 + 0.24 * uv.y);
	float shelf_i = floor((m.y - 0.55) / 0.62);
	float shelf_y = m.y - 0.55 - shelf_i * 0.62;
	float col_i = floor(m.x / 0.26);
	float item_h = 0.12 + 0.36 * hash(vec2(col_i, shelf_i + 9.0));
	float in_item = step(0.04, fract(m.x / 0.26)) * step(fract(m.x / 0.26), 0.9) * step(0.05, shelf_y) * step(shelf_y, 0.05 + item_h);
	in_item *= step(0.55, m.y) * step(m.y, top - 0.55) * step(0.25, hash(vec2(col_i * 1.7, shelf_i)));
	float hsel = hash(vec2(col_i, shelf_i * 5.0 + 2.0));
	vec3 item_col = mix(mix(vec3(0.55, 0.1, 0.08), vec3(0.1, 0.32, 0.16), step(0.4, hsel)), vec3(0.8, 0.55, 0.15), step(0.75, hsel));
	shop = mix(shop, item_col * 0.6, in_item);
	float board = step(0.55, m.y) * step(shelf_y, 0.05) * step(m.y, top - 0.5);
	shop = mix(shop, lit * 0.12, board);
	shop = mix(shop, lit * 0.16, step(m.y, 0.55) * 0.75);
	float lx = (fract(m.x / 1.3) - 0.5) * 1.3;
	float lamp_glow = exp(-(lx * lx + pow(m.y - (top - 0.35), 2.0)) * 22.0);
	shop += lit * lamp_glow * 0.7;

	vec3 col = glass;
	vec3 em = vec3(0.0);
	// home windows: by day mostly glass with a hint of the room, at night the room
	col = mix(col, mix(mix(glass, win, 0.2), win, n), is_win);
	em += win * energy * n * is_win;
	// shops: lit all day, stronger after dark
	col = mix(col, mix(mix(glass, shop, 0.72), shop, n), is_shop);
	em += shop * energy * (0.22 + 0.68 * n) * is_shop;
	// lamps
	col = mix(col, lit, is_lamp);
	em += lit * lamp_energy * (0.18 + 1.1 * n) * is_lamp;
	// after dark the glow carries the picture: a dark base keeps nearby street lamps from washing the glass out
	ALBEDO = col * mix(1.0, 0.1, n * max(is_win, is_shop));
	ROUGHNESS = mix(0.22, 0.6, is_lamp);
	SPECULAR = 0.5;
	EMISSION = em;
}
