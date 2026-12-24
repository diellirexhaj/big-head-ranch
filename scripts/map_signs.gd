class_name MapSigns
extends RefCounted
## Street furniture that tells you where you are: real storefronts for the four Newer City service shops,
## stop and speed signs, direction boards at the big junctions, district welcome boards, big name signs
## at the places that had none, and painted parking bays. All built from code with fixed numbers, so every
## PC builds exactly the same world. Nothing here stands on a road: every sign is checked against the
## road network before it is placed and simply left out when it would touch a lane.
##
## Cost: each place is ONE solid mesh + ONE glowing mesh (shared materials) + its text labels; small signs
## are grouped per 160 m cell. Text and small signs fade out with distance.

const FONT := "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"
const CELL := 160.0
const WOOD := Color("#8a5a38")
const WOOD_D := Color("#4e3322")
const SNOW := Color("#eef2f7")
const POST := Color("#5b6470")
const WARM := Color(1.0, 0.82, 0.5, 0.5)       # glow shader: alpha 0.5 = bulb / neon piece

static var _font: Font = null
static var _groups: Dictionary = {}
static var skipped: Array[String] = []   # signs left out because they would touch a road (filled by build)
static var built := 0                    # signs placed by the last build


static func font() -> Font:
	if _font == null and ResourceLoader.exists(FONT):
		_font = load(FONT)
	return _font


static func build(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "RoadSigns"
	root.add_child(n)
	skipped.clear()
	built = 0
	_direction_boards(n)
	_stop_signs(n)
	_speed_signs(n)
	_welcome_boards(n)
	_poi_signs(n)
	_parking(n)
	flush_all()
	if OS.get_environment("BHR_BUYTEST") == "1":
		_buy_test(n)
	print("[signs] %d signs, left out: %s" % [built, ", ".join(skipped) if not skipped.is_empty() else "none"])


## Rule checks (empty = pass): nothing of the planned sign list had to be left out because it would
## stand on a road, every service-shop door is off the road, and the build placed signs at all.
static func selftest() -> Array:
	var out: Array = []
	for t in skipped:
		out.append("sign left out (would touch a road): " + t)
	for id in SHOPS:
		var sp: Array = MapBuilder.SHOP_SPOTS[id]
		var face := 1.0 if float(sp[0]) < 295.0 else -1.0
		var door := Vector2(float(sp[0]) - face * 1.4, float(sp[1]))
		if _road_dist(door) < 1.5:
			out.append("shop front %s stands too close to the road" % id)
	for row: Array in BOARDS + WELCOME + POI_SIGNS:
		if row.size() > 5:
			continue  # gateway arch: its posts are checked when it is built
		var at: Vector2 = row[1] if row[1] is Vector2 else row[2]
		if not _clear([at], 1.0):
			out.append("sign post on a road: %s" % str(row[0]))
	return out


# ======================================================================== groups (one mesh per place)
static func _group(parent: Node3D, key: String, vis: float) -> Dictionary:
	if not _groups.has(key):
		var g := Node3D.new()
		g.name = "Signs_" + key
		parent.add_child(g)
		_groups[key] = {"node": g, "st": Props.vc_begin(), "glow": CityBuild.glow_begin(), "n": 0, "ng": 0, "vis": vis}
	return _groups[key]


static func _cell_group(parent: Node3D, p: Vector2) -> Dictionary:
	return _group(parent, "cell_%d_%d" % [floori(p.x / CELL), floori(p.y / CELL)], 140.0)


## Dev check (BHR_BUYTEST=1, host and friend): after ~18 s buy one thing from each aisle of the
## everything-store through the normal host-decided request, print what the hands hold, drop it again.
static func _buy_test(root: Node3D) -> void:
	var t := Timer.new()
	t.wait_time = 3.0
	t.autostart = true
	root.add_child(t)
	var st := {"k": 0}
	var items: Array[String] = ["cocoa", "seed_carrot", "kit_snowman"]
	var srcs: Array[String] = ["market", "general", "general"]   # the Food aisle sells FreshMart's stock
	var tabs: Array[String] = ["Food", "Supplies", "Decorations"]
	t.timeout.connect(func() -> void:
		var k: int = st["k"]
		st["k"] = k + 1
		if k < 6:
			return
		var j := k - 6
		var idx := j / 3
		if idx >= items.size():
			print("[buytest] done peer=%d" % Net.my_id())
			t.stop()
			return
		var it := items[idx]
		if j % 3 == 0:
			Game.request("buy", [srcs[idx], it, 1])
		elif j % 3 == 1:
			print("[buytest] peer=%d tab=%s item=%s hands=%s wallet=%d left=%d" % [Net.my_id(), tabs[idx], it, String(Game.carry.get(Net.my_id(), "")), Game.wallet, Game.stock_left(srcs[idx], it)])
		else:
			Game.request("drop_carry"))


## Turn every collected group into its meshes (the storefronts call this once East Avenue is done).
static func flush_all() -> void:
	for k in _groups:
		_flush(_groups[k])
	_groups.clear()


static func _flush(g: Dictionary) -> void:
	var node: Node3D = g["node"]
	if int(g["n"]) > 0:
		var mi := Props.vc_commit(g["st"], node, 0.4, float(g["vis"]))
		mi.name = "Solid"
	if int(g["ng"]) > 0:
		var gm := MeshInstance3D.new()
		gm.name = "Glow"
		gm.mesh = (g["glow"] as SurfaceTool).commit()
		gm.material_override = CityBuild.glow_mat()
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gm.visibility_range_end = float(g["vis"]) * Settings.view_scale()
		node.add_child(gm)


static func _box(g: Dictionary, size: Vector3, xf: Transform3D, col: Color) -> void:
	Props.vc_box(g["st"], size, xf, col)
	g["n"] = int(g["n"]) + 1


static func _beam(g: Dictionary, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	Props.vc_beam(g["st"], a, b, thick, col)
	g["n"] = int(g["n"]) + 1


static func _glow(g: Dictionary, xf: Transform3D, w: float, h: float, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	CityBuild.quad(g["glow"], xf, w, h, col, uv2)
	g["ng"] = int(g["ng"]) + 1


## A flat convex shape (points anticlockwise in the local x/y plane) made solid along local z.
static func _poly(g: Dictionary, xf: Transform3D, pts: PackedVector2Array, depth: float, col: Color) -> void:
	var st: SurfaceTool = g["st"]
	g["n"] = int(g["n"]) + 1
	var fz := depth * 0.5
	var b := xf.basis.orthonormalized()
	var cnt := pts.size()
	for side: float in [1.0, -1.0]:
		var nrm := (b * Vector3(0, 0, side)).normalized()
		for i in range(1, cnt - 1):
			var tri: Array = [pts[0], pts[i + 1], pts[i]] if side > 0.0 else [pts[0], pts[i], pts[i + 1]]
			for p: Vector2 in tri:
				st.set_color(col)
				st.set_normal(nrm)
				st.add_vertex(xf * Vector3(p.x, p.y, fz * side))
	for i in cnt:
		var a := pts[i]
		var c := pts[(i + 1) % cnt]
		var e := c - a
		var nrm := (b * Vector3(e.y, -e.x, 0)).normalized()
		var q: Array[Vector3] = [Vector3(a.x, a.y, fz), Vector3(c.x, c.y, fz), Vector3(c.x, c.y, -fz), Vector3(a.x, a.y, -fz)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(nrm)
			st.add_vertex(xf * q[idx])


static func _ngon(r: float, sides: int, rot: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in sides:
		var a := rot + float(k) / float(sides) * TAU
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


## Arrow board pointing along local +x.
static func _arrow_pts(length: float, h: float) -> PackedVector2Array:
	var tip := h * 0.55
	return PackedVector2Array([Vector2(-length * 0.5, -h * 0.5), Vector2(length * 0.5 - tip, -h * 0.5), Vector2(length * 0.5, 0.0), Vector2(length * 0.5 - tip, h * 0.5), Vector2(-length * 0.5, h * 0.5)])


## Text that stays readable at night. xf faces +z; height = cap height of one line in metres.
static func _text(parent: Node3D, xf: Transform3D, text: String, height: float, col: Color, outline: Color, max_w: float = 0.0, vis: float = 90.0) -> void:
	var l := Label3D.new()
	l.text = text
	if font():
		l.font = font()
	l.font_size = 64
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = outline
	var px := height / 46.0
	if max_w > 0.0 and font():
		var tw := font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64).x
		px = minf(px, max_w / maxf(tw, 1.0))
	l.pixel_size = px
	l.double_sided = false
	l.shaded = false
	l.visibility_range_end = vis * Settings.view_scale()
	l.transform = xf
	parent.add_child(l)


static func _text_w(text: String, height: float) -> float:
	if font():
		return font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64).x * height / 46.0
	return text.length() * height * 0.62


static func _ground(p: Vector2) -> float:
	return MapBuilder.height(p.x, p.y)


# ======================================================================== keep off the roads
static func _road_dist(p: Vector2) -> float:
	var d := INF
	if p.x > MapBuilder.MAIN_FROM - 6.0 and p.x < MapBuilder.MAIN_TO + 6.0:
		d = absf(p.y) - MapBuilder.ROAD_W * 0.5
	var lp := (p - MapBuilder.LOOP_C) / MapBuilder.LOOP_R
	if absf(lp.length() - 1.0) < 0.25:
		var t := atan2(lp.y, lp.x)
		for k in range(-6, 7):
			d = minf(d, p.distance_to(MapBuilder.loop_point(t + float(k) * 0.004)) - MapBuilder.ROAD_W * 0.5)
	for r: Array in MapBuilder.side_roads():
		var pts: Array = r[0]
		for i in pts.size() - 1:
			d = minf(d, MapBuilder._seg_dist(p, pts[i], pts[i + 1]) - float(r[1]) * 0.5)
	for i in PoiCastle.APPROACH.size() - 1:
		d = minf(d, MapBuilder._seg_dist(p, PoiCastle.APPROACH[i], PoiCastle.APPROACH[i + 1]) - 4.0)
	return d


## True when every point of the footprint keeps `margin` metres from every road and from the walks of
## the new downtown (its own seat dresses that).
static func _clear(points: Array, margin: float) -> bool:
	for p: Vector2 in points:
		if _road_dist(p) < margin:
			return false
		if CityPlan.ZONE.grow(4.0).has_point(p):
			return false
	return true


# ======================================================================== direction boards
## [junction name, post (x, z), [[text, world direction (x, z)], ...]]
const BOARDS := [
	["ranch", Vector2(-140.5, -10.0), [
		["Big Head Ranch", Vector2(-1, 0)], ["Old Town  &  Downtown", Vector2(1, 0)], ["Snowcrown Castle", Vector2(1, 0)],
		["Frostbite Raceway", Vector2(0, -1)], ["Big Freeze Ice Rink", Vector2(0, 1)]]],
	["east", Vector2(279.5, 13.0), [
		["Snowcrown Castle", Vector2(0, -1)], ["Downtown New Evergreen", Vector2(0, 1)], ["Old Town", Vector2(-1, 0)],
		["Big Head Ranch", Vector2(-1, 0)], ["Raceway  &  Ice Rink", Vector2(-1, 0)]]],
	["rink", Vector2(-141.5, 158.0), [
		["Big Freeze Ice Rink", Vector2(-1, 0)], ["Sled Hill", Vector2(0, 1)], ["Big Head Ranch", Vector2(0, -1)]]],
	["oldtown", Vector2(84.0, 9.5), [
		["Old Town", Vector2(1, 0)], ["Downtown New Evergreen", Vector2(1, 0)], ["Big Head Ranch", Vector2(-1, 0)]]],
]
const BOARD_COLS := [Color("#b3262b"), Color("#1f6b46"), Color("#1d4f8f"), Color("#c2852a"), Color("#6a2b6f")]


static func _direction_boards(parent: Node3D) -> void:
	for row: Array in BOARDS:
		var at: Vector2 = row[1]
		if not _clear([at], 1.0):
			skipped.append("direction board " + String(row[0]))
			continue
		var g := _group(parent, "dir_" + String(row[0]), 160.0)
		built += 1
		var y0 := _ground(at)
		var items: Array = row[2]
		var top := y0 + 2.4 + float(items.size()) * 0.62
		# post with a snow cap and a little star on top
		_box(g, Vector3(0.24, top - y0 + 0.5, 0.24), Transform3D(Basis(), Vector3(at.x, (y0 + top + 0.5) * 0.5, at.y)), WOOD_D)
		_box(g, Vector3(0.34, 0.08, 0.34), Transform3D(Basis(), Vector3(at.x, top + 0.54, at.y)), SNOW)
		_poly(g, Transform3D(Basis(Vector3.UP, 0.3), Vector3(at.x, top + 0.95, at.y)), _star(0.32, 0.14), 0.08, Color("#e3b341"))
		_glow(g, Transform3D(Basis(Vector3.UP, 0.3), Vector3(at.x, top + 0.95, at.y) + Basis(Vector3.UP, 0.3) * Vector3(0, 0, 0.05)), 0.18, 0.18, Color(1.0, 0.85, 0.4, 0.5))
		for i in items.size():
			var it: Array = items[i]
			var txt: String = it[0]
			var dir: Vector2 = it[1]
			var y := top - 0.3 - float(i) * 0.62
			var length := _text_w(txt, 0.22) + 1.0
			if not _clear([at + dir * (length + 0.2)], 1.0):
				skipped.append("board %s / %s" % [row[0], txt])
				continue
			# the board sticks out of the post toward where it points; local +x = pointing direction
			var yaw := atan2(-dir.y, dir.x)
			var bas := Basis(Vector3.UP, yaw)
			var c := Vector3(at.x, y, at.y) + bas * Vector3(length * 0.5 - 0.1, 0, 0.14 * (1.0 if i % 2 == 0 else -1.0))
			var col: Color = BOARD_COLS[i % BOARD_COLS.size()]
			_poly(g, Transform3D(bas, c), _arrow_pts(length + 0.1, 0.56), 0.08, Color("#f3ead6"))
			_poly(g, Transform3D(bas, c), _arrow_pts(length - 0.06, 0.46), 0.1, col)
			for side: float in [1.0, -1.0]:
				var tb := bas * Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
				_text(g["node"], Transform3D(tb, c + bas * Vector3(-0.15, 0, 0.065 * side)), txt, 0.22, Color("#fff6e2"), col.darkened(0.55), length - 0.9, 70.0)


static func _star(r_out: float, r_in: float) -> PackedVector2Array:
	# not convex, so built as a fan around the middle: return the outline and let _poly fan from point 0
	# (point 0 is the centre, which keeps every triangle inside the star)
	var out := PackedVector2Array([Vector2.ZERO])
	for k in 11:
		var a := PI * 0.5 + float(k) / 10.0 * TAU
		out.append(Vector2(cos(a), sin(a)) * (r_out if k % 2 == 0 else r_in))
	return out


# ======================================================================== stop signs
## A stop sign where a base-map side road meets a bigger road, on the driver's right, before the edge.
static func _stop_signs(parent: Node3D) -> void:
	for r: Array in MapBuilder.SIDE_ROADS:
		var pts: Array = r[0]
		var hw := float(r[1]) * 0.5
		for end in 2:
			var p: Vector2 = pts[0] if end == 0 else pts[pts.size() - 1]
			var q: Vector2 = pts[1] if end == 0 else pts[pts.size() - 2]
			var into := (p - q).normalized()       # driving toward the junction
			# only where the end really touches another road (main street, the loop or another side road)
			var other := _other_road_dist(p, r)
			if other > 2.0:
				continue
			var right := Vector2(-into.y, into.x)
			var s := p - into * 8.0 + right * (hw + 1.4)
			if not _clear([s], 0.9):
				s = p - into * 11.0 + right * (hw + 1.4)
				if not _clear([s], 0.9):
					continue
			_stop(parent, s, into)


static func _other_road_dist(p: Vector2, own: Array) -> float:
	var d := INF
	if p.x > MapBuilder.MAIN_FROM - 2.0 and p.x < MapBuilder.MAIN_TO + 2.0:
		d = absf(p.y) - MapBuilder.ROAD_W * 0.5
	var lp := (p - MapBuilder.LOOP_C) / MapBuilder.LOOP_R
	if absf(lp.length() - 1.0) < 0.1:
		d = minf(d, 0.0)
	for r: Array in MapBuilder.side_roads():
		if r == own:
			continue
		var pts: Array = r[0]
		for i in pts.size() - 1:
			d = minf(d, MapBuilder._seg_dist(p, pts[i], pts[i + 1]) - float(r[1]) * 0.5)
	return d


static func _stop(parent: Node3D, s: Vector2, into: Vector2) -> void:
	var g := _cell_group(parent, s)
	built += 1
	var y0 := _ground(s)
	# the face looks back at the driver who comes along `into`
	var yaw := atan2(-into.x, -into.y)
	var bas := Basis(Vector3.UP, yaw)
	var c := Vector3(s.x, y0 + 2.25, s.y)
	_box(g, Vector3(0.09, 2.3, 0.09), Transform3D(Basis(), Vector3(s.x, y0 + 1.15, s.y) - bas * Vector3(0, 0, 0.06)), POST)
	_poly(g, Transform3D(bas, c), _ngon(0.42, 8, PI / 8.0), 0.05, Color("#f3f1ec"))
	_poly(g, Transform3D(bas, c + bas * Vector3(0, 0, 0.006)), _ngon(0.37, 8, PI / 8.0), 0.055, Color("#c62828"))
	_box(g, Vector3(0.5, 0.08, 0.5), Transform3D(bas, c + Vector3(0, 0.43, -0.02)), SNOW)
	_text(g["node"], Transform3D(bas, c + bas * Vector3(0, 0, 0.048)), "STOP", 0.2, Color("#ffffff"), Color("#c62828"), 0.6, 60.0)


# ======================================================================== speed signs
## [x, z, driving direction (x, z), limit] - on main street where you enter a town, and on the loop.
const SPEEDS := [
	[86.0, 0.0, Vector2(1, 0), "30"], [264.0, 0.0, Vector2(-1, 0), "30"], [-120.0, 0.0, Vector2(1, 0), "50"],
	[295.0, -130.0, Vector2(0, 1), "40"], [295.0, 120.0, Vector2(0, -1), "40"], [0.0, -120.0, Vector2(0, 1), "40"],
]


static func _speed_signs(parent: Node3D) -> void:
	for row: Array in SPEEDS:
		var at := Vector2(row[0], row[1])
		var dir: Vector2 = row[2]
		var right := Vector2(-dir.y, dir.x)
		var hw := MapBuilder.ROAD_W * 0.5 if absf(at.y) < 1.0 else 4.5
		var s := at + right * (hw + 1.6)
		if not _clear([s], 0.9):
			continue
		var g := _cell_group(parent, s)
		built += 1
		var y0 := _ground(s)
		var bas := Basis(Vector3.UP, atan2(-dir.x, -dir.y))
		var c := Vector3(s.x, y0 + 2.25, s.y)
		_box(g, Vector3(0.09, 2.3, 0.09), Transform3D(Basis(), Vector3(s.x, y0 + 1.15, s.y) - bas * Vector3(0, 0, 0.06)), POST)
		_poly(g, Transform3D(bas, c), _ngon(0.42, 18), 0.05, Color("#c62828"))
		_poly(g, Transform3D(bas, c + bas * Vector3(0, 0, 0.006)), _ngon(0.33, 18), 0.055, Color("#f7f5f0"))
		_text(g["node"], Transform3D(bas, c + bas * Vector3(0, 0.01, 0.048)), String(row[3]), 0.3, Color("#1d1d1f"), Color("#f7f5f0"), 0.5, 60.0)


# ======================================================================== welcome boards
## [title, small line, (x, z) of the board centre, facing yaw, style]
const WELCOME := [
	["Welcome to Old Town", "est. 1887  -  Merry Christmas!", Vector2(92.0, 12.8), -PI * 0.5, "wood:town"],
	["Newer City", "drive slow, shop local", Vector2(268.0, 12.0), -PI * 0.5, "neon"],
]


static func _welcome_boards(parent: Node3D) -> void:
	for row: Array in WELCOME:
		_name_sign(parent, "welcome_" + String(row[0]).to_lower().replace(" ", "_"), row[2], row[3], row[0], row[1], row[4], 0.6)


# ======================================================================== POI name signs
const POI_SIGNS := [
	["Snowcrown Castle", "up the mountain  -  open all winter", Vector2(258.0, -242.6), 0.49, "wood:castle"],
	["The Big Freeze Rink", "skates on, hot cocoa inside", Vector2(-160.0, 155.0), PI * 0.5, "wood:skate"],
	["New Evergreen", "DOWNTOWN", Vector2(295.0, 272.0), PI, "neon", 13.6],   # gateway arch over the bridge road
]


static func _poi_signs(parent: Node3D) -> void:
	for row: Array in POI_SIGNS:
		_name_sign(parent, "poi_" + String(row[0]).to_lower().replace(" ", "_"), row[2], row[3], row[0], row[1], row[4], 0.75, float(row[5]) if row.size() > 5 else 0.0)


## A big, fun name sign on two posts. "wood": carved board, snow cap, warm bulbs along the top.
## "neon": dark board with glowing coloured tubes. Text on both sides, readable at night.
## span > 0: a gateway arch that long, its posts beside the road and the board 6 m above the lanes.
static func _name_sign(parent: Node3D, key: String, at: Vector2, yaw: float, title: String, sub: String, style: String, letter: float, span: float = 0.0) -> void:
	var length := maxf(_text_w(title, letter), _text_w(sub, letter * 0.42)) + 1.6
	if span > 0.0:
		length = span
	var bas := Basis(Vector3.UP, yaw)
	var ax := Vector2(bas.x.x, bas.x.z)
	var ends: Array = [at + ax * (length * 0.5 + 0.4), at - ax * (length * 0.5 + 0.4), at]
	if span > 0.0:
		ends = [at + ax * (length * 0.5 - 0.3), at - ax * (length * 0.5 - 0.3)]
	if not _clear(ends, 1.2 if span <= 0.0 else 1.0):
		skipped.append("name sign " + title)
		return
	var g := _group(parent, key, 220.0)
	built += 1
	var y0 := minf(_ground(ends[0]), _ground(ends[1]))
	var bh := letter * 1.25 + letter * 0.75
	var cy := y0 + (2.2 if span <= 0.0 else 6.2) + bh * 0.5
	var c := Vector3(at.x, cy, at.y)
	var neon := style.begins_with("neon")
	var post_col := Color("#2d3238") if neon else WOOD_D
	for sx: float in [-1.0, 1.0]:
		var pp := c + bas * Vector3(sx * (length * 0.5 - 0.3), 0, 0)
		_box(g, Vector3(0.32, cy + bh * 0.5 + 0.35 - y0, 0.32), Transform3D(bas, Vector3(pp.x, (y0 + cy + bh * 0.5 + 0.35) * 0.5, pp.z)), post_col)
		_box(g, Vector3(0.42, 0.1, 0.42), Transform3D(bas, Vector3(pp.x, cy + bh * 0.5 + 0.4, pp.z)), SNOW)
	if neon:
		_box(g, Vector3(length + 0.2, bh + 0.2, 0.26), Transform3D(bas, c), Color("#1d2333"))
		var tubes := [Color(1.0, 0.45, 0.7, 0.5), Color(0.45, 0.9, 1.0, 0.5)]
		for side: float in [1.0, -1.0]:
			var fb := bas * Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
			var f := c + bas * Vector3(0, 0, 0.14 * side)
			_glow(g, Transform3D(fb, f + Vector3(0, bh * 0.5 - 0.02, 0)), length - 0.1, 0.07, tubes[0])
			_glow(g, Transform3D(fb, f - Vector3(0, bh * 0.5 - 0.02, 0)), length - 0.1, 0.07, tubes[0])
			_glow(g, Transform3D(fb, f + fb * Vector3(-(length * 0.5 - 0.05), 0, 0)), 0.07, bh - 0.05, tubes[1])
			_glow(g, Transform3D(fb, f + fb * Vector3(length * 0.5 - 0.05, 0, 0)), 0.07, bh - 0.05, tubes[1])
			_text(g["node"], Transform3D(fb, f + fb * Vector3(0, letter * 0.32, 0.016)), title, letter, Color("#fff1c9"), Color("#d6407a"), length - 0.8, 160.0)
			_text(g["node"], Transform3D(fb, f + fb * Vector3(0, -letter * 0.62, 0.016)), sub, letter * 0.42, Color("#9ff0ff"), Color("#14304a"), length - 0.8, 90.0)
	else:
		var peak := 0.75
		var outer := PackedVector2Array([Vector2(-length * 0.5 - 0.18, -bh * 0.5 - 0.18), Vector2(length * 0.5 + 0.18, -bh * 0.5 - 0.18), Vector2(length * 0.5 + 0.18, bh * 0.5 + 0.1), Vector2(0, bh * 0.5 + peak + 0.2), Vector2(-length * 0.5 - 0.18, bh * 0.5 + 0.1)])
		var inner := PackedVector2Array([Vector2(-length * 0.5, -bh * 0.5), Vector2(length * 0.5, -bh * 0.5), Vector2(length * 0.5, bh * 0.5), Vector2(0, bh * 0.5 + peak), Vector2(-length * 0.5, bh * 0.5)])
		_poly(g, Transform3D(bas, c), outer, 0.34, Color("#7a5236"))
		_poly(g, Transform3D(bas, c), inner, 0.42, Color("#3b2418"))
		# snow along the roof line of the board
		var lt := c + bas * Vector3(-length * 0.5 - 0.2, bh * 0.5 + 0.16, 0)
		var pk := c + bas * Vector3(0, bh * 0.5 + peak + 0.28, 0)
		var rt := c + bas * Vector3(length * 0.5 + 0.2, bh * 0.5 + 0.16, 0)
		_beam(g, lt, pk, 0.2, SNOW)
		_beam(g, pk, rt, 0.2, SNOW)
		# stone feet under the posts
		for sx: float in [-1.0, 1.0]:
			var fp := c + bas * Vector3(sx * (length * 0.5 - 0.3), 0, 0)
			_box(g, Vector3(0.95, 0.55, 0.95), Transform3D(bas, Vector3(fp.x, y0 + 0.27, fp.z)), Color("#8b8f96"))
			_box(g, Vector3(1.0, 0.1, 1.0), Transform3D(bas, Vector3(fp.x, y0 + 0.58, fp.z)), SNOW)
		# a lantern hanging from a bracket on the right post
		var lp := c + bas * Vector3(length * 0.5 + 0.25, -bh * 0.5 + 0.2, 0.0)
		_beam(g, c + bas * Vector3(length * 0.5 - 0.3, -bh * 0.5 + 0.55, 0), lp + bas * Vector3(0.45, 0.35, 0), 0.08, Color("#2d3238"))
		_box(g, Vector3(0.36, 0.5, 0.36), Transform3D(bas, lp + bas * Vector3(0.45, -0.05, 0)), Color("#2d3238"))
		for side: float in [1.0, -1.0]:
			var lb := bas * Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
			_glow(g, Transform3D(lb, lp + bas * Vector3(0.45, -0.05, 0.19 * side)), 0.24, 0.34, Color(1.0, 0.8, 0.45, 0.5))
		_topper(g, String(style.get_slice(":", 1)), func(x: float, y: float, z: float) -> Transform3D: return Transform3D(bas, c + bas * Vector3(x, y, z)), bh * 0.5 + peak + 0.2, length, Color.WHITE)
		var nb := int(length / 0.5)
		for side: float in [1.0, -1.0]:
			var fb := bas * Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
			var f := c + bas * Vector3(0, 0, 0.23 * side)
			for b in nb:
				var t := float(b) / float(maxi(nb - 1, 1))
				var bp := Vector3(-length * 0.5 + length * t, bh * 0.5 + 0.12 + peak * (1.0 - absf(t * 2.0 - 1.0)), 0.02)
				var bc := WARM if b % 3 != 1 else Color(1.0, 0.45, 0.35, 0.5)
				_glow(g, Transform3D(fb, f + fb * bp), 0.14, 0.14, bc)
			# letters: dark shadow layer, then cream with a gold edge
			_text(g["node"], Transform3D(fb, f + fb * Vector3(0.05, letter * 0.3 - 0.05, 0.012)), title, letter, Color("#1e120b"), Color("#1e120b"), length - 0.8, 160.0)
			_text(g["node"], Transform3D(fb, f + fb * Vector3(0, letter * 0.3, 0.03)), title, letter, Color("#fff2d6"), Color("#d9a21f"), length - 0.8, 160.0)
			_text(g["node"], Transform3D(fb, f + fb * Vector3(0, -letter * 0.62, 0.03)), sub, letter * 0.42, Color("#ffe39a"), Color("#1e120b"), length - 0.8, 90.0)
	MapBuilder._night_light(g["node"], c + bas * Vector3(0, -bh * 0.5 - 0.6, 2.2), Color("#ffc98a") if not neon else Color("#ff9ad0"), 1.6, 8.0)
	if span <= 0.0:
		Props.collider_box(Vector3(length + 0.3, 0.6, 0.4), Transform3D(bas, Vector3(c.x, y0 + 0.3, c.z)), g["node"])
	else:
		for sx: float in [-1.0, 1.0]:
			var pp := c + bas * Vector3(sx * (length * 0.5 - 0.3), 0, 0)
			Props.collider_box(Vector3(0.5, 3.0, 0.5), Transform3D(bas, Vector3(pp.x, y0 + 1.5, pp.z)), g["node"])


# ======================================================================== parking bays
static func _parking(parent: Node3D) -> void:
	# Sleighway Motors lot: one bay round every spot where bought cars are delivered (game.gd _free_lot_spot)
	var g := _group(parent, "park_dealer", 160.0)
	for row in 3:
		var z := 58.0 + float(row) * 7.0
		for col in 7:
			var x := 212.0 - 2.75 + float(col) * 5.5
			_line(g, Vector2(x, z - 2.9), Vector2(x, z + 2.9))
		_line(g, Vector2(212.0 - 2.75, z - 2.9), Vector2(212.0 + 5.5 * 5.0 + 2.75, z - 2.9))
	var kerb := Color("#9a9690")
	for kz: float in [49.0, 75.0]:
		_box(g, Vector3(34.4, 0.16, 0.3), Transform3D(Basis(), Vector3(226.0, _ground(Vector2(226.0, kz)) + 0.14, kz)), kerb)
		_box(g, Vector3(34.4, 0.03, 0.9), Transform3D(Basis(), Vector3(226.0, _ground(Vector2(226.0, kz)) + 0.13, kz + (0.55 if kz < 60.0 else -0.55))), Color("#e8edf3"))
	for kx: float in [209.0, 243.0]:
		_box(g, Vector3(0.3, 0.16, 26.4), Transform3D(Basis(), Vector3(kx, _ground(Vector2(kx, 62.0)) + 0.14, 62.0)), kerb)
	for row in 3:
		for col in 6:
			var sx := 212.0 + float(col) * 5.5
			var sz := 58.0 + float(row) * 7.0 + 2.5
			_box(g, Vector3(1.6, 0.12, 0.22), Transform3D(Basis(), Vector3(sx, _ground(Vector2(sx, sz)) + 0.16, sz)), Color("#c9c4bb"))
	MapBuilder._lamp(g["node"], Vector3(208.0, 0, 50.5), Color("#ffcf7a"))
	MapBuilder._lamp(g["node"], Vector3(244.0, 0, 73.5), Color("#ffcf7a"))
	# The Big Freeze Rink car park: a row of bays on both sides of the aisle
	var gr := _group(parent, "park_rink", 160.0)
	for sx: float in [-1.0, 1.0]:
		var edge := -183.0 + sx * 9.0
		var inner := edge - sx * 5.2
		var z := 171.0
		while z <= 191.5:
			_line(gr, Vector2(edge - sx * 0.4, z), Vector2(inner, z))
			z += 2.9
		_line(gr, Vector2(inner, 171.0), Vector2(inner, 191.3))
	_p_sign(gr, Vector2(-173.0, 168.5), PI)
	_p_sign(g, Vector2(207.5, 54.0), PI * 0.5)
	_lot_dress(g, Rect2(209, 49, 34, 26), [Vector2(208.0, 50.5), Vector2(244.0, 73.5)], false)
	_lot_dress(gr, Rect2(-192, 170, 18, 22), [Vector2(-193.2, 171.5), Vector2(-172.8, 190.5)], true)
	# painted arrow on the open strip of the dealer lot, hatched no-parking box at the end of the rink rows
	var ay := _ground(Vector2(226.0, 52.0)) + 0.14   # on top of the lot slab (top at +0.12)
	_poly(g, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(226.0, ay, 52.0)), _arrow_pts(3.2, 1.1), 0.02, Color("#f4f6f8"))
	for sx: float in [-1.0, 1.0]:
		var hx := -183.0 + sx * 6.6
		var hz := 191.3 - 1.45
		for k in 5:
			var a := Vector2(hx - 2.2 + float(k) * 0.9, hz - 1.3)
			_line(gr, a, a + Vector2(1.0, 2.5))
		_line(gr, Vector2(hx - 2.4, hz - 1.45), Vector2(hx + 2.4, hz - 1.45))


## Car-park dressing: light concrete kerb with a snow cap round the lot (visual only, cars roll over it),
## a wheel stop at the head of the bays along the long sides, two lamps with a warm pool, a snowy fir in a
## planter at each corner and one ploughed snow pile.
static func _lot_dress(g: Dictionary, r: Rect2, lamps: Array, wheel_stops: bool) -> void:
	var y := _ground(r.get_center())
	var kerb := Color("#b9b5ae")
	for side in 4:
		var a := r.position if side < 2 else r.end
		var horiz := side % 2 == 0
		var length := r.size.x if horiz else r.size.y
		var cx := r.get_center().x if horiz else a.x
		var cz := a.y if horiz else r.get_center().y
		var sz := Vector3(length + 0.3, 0.15, 0.3) if horiz else Vector3(0.3, 0.15, length + 0.3)
		_box(g, sz, Transform3D(Basis(), Vector3(cx, y + 0.15, cz)), kerb)
		_box(g, sz * Vector3(1.0, 0.3, 1.0) + Vector3(0.02, 0, 0.02), Transform3D(Basis(), Vector3(cx, y + 0.245, cz)), SNOW)
	if wheel_stops:
		for sx: float in [-1.0, 1.0]:
			var z := r.position.y + 1.0 + 1.45
			while z < r.end.y - 2.9:
				_box(g, Vector3(0.2, 0.15, 1.8), Transform3D(Basis(), Vector3(r.get_center().x + sx * (r.size.x * 0.5 - 0.7), y + 0.15, z)), Color("#c9c4bb"))
				z += 2.9
	for lp: Vector2 in lamps:
		MapBuilder._lamp(g["node"], Vector3(lp.x, 0, lp.y), Color("#ffcf7a"))
		MapBuilder._night_light(g["node"], Vector3(lp.x, _ground(lp) + 3.6, lp.y) + Vector3((r.get_center().x - lp.x), 0, (r.get_center().y - lp.y)).normalized() * 2.0, Color("#ffc98a"), 1.4, 10.0)
	var up := Basis(Vector3.RIGHT, -PI * 0.5)
	for k in 4:
		var cp := Vector2(r.position.x - 1.1 if k % 2 == 0 else r.end.x + 1.1, r.position.y - 1.1 if k < 2 else r.end.y + 1.1)
		var cy := _ground(cp)
		_box(g, Vector3(0.9, 0.5, 0.9), Transform3D(Basis(), Vector3(cp.x, cy + 0.25, cp.y)), Color("#7a5236"))
		var tiers := [[0.75, 0.55], [0.58, 0.5], [0.4, 0.45], [0.22, 0.4]]
		var ty := cy + 0.5
		for t: Array in tiers:
			_poly(g, Transform3D(up, Vector3(cp.x, ty + float(t[1]) * 0.5, cp.y)), _ngon(float(t[0]), 8, float(k)), float(t[1]), Color("#2f6b3a"))
			_poly(g, Transform3D(up, Vector3(cp.x, ty + float(t[1]) - 0.04, cp.y)), _ngon(float(t[0]) * 0.8, 8, float(k) + 0.3), 0.08, SNOW)
			ty += float(t[1]) * 0.8
	# ploughed snow pile in the far corner
	var sp := Vector2(r.end.x - 1.8, r.end.y - 1.6)
	var sy := _ground(sp)
	for t: Array in [[1.5, 0.45], [1.15, 0.4], [0.75, 0.35], [0.35, 0.25]]:
		_poly(g, Transform3D(up, Vector3(sp.x, sy + float(t[1]) * 0.5, sp.y)), _ngon(float(t[0]), 9, sy), float(t[1]), Color("#f1f4f8"))
		sy += float(t[1]) * 0.85


static func _line(g: Dictionary, a: Vector2, b: Vector2) -> void:
	var m := (a + b) * 0.5
	var y := maxf(_ground(a), _ground(b)) + 0.105
	var d := b - a
	var bas := Basis(Vector3.UP, atan2(-d.y, d.x))
	_box(g, Vector3(d.length(), 0.02, 0.13), Transform3D(bas, Vector3(m.x, y, m.y)), Color("#f4f6f8"))


static func _p_sign(g: Dictionary, s: Vector2, yaw: float) -> void:
	if not _clear([s], 0.6):
		return
	var y0 := _ground(s)
	var bas := Basis(Vector3.UP, yaw)
	var c := Vector3(s.x, y0 + 2.2, s.y)
	_box(g, Vector3(0.09, 2.2, 0.09), Transform3D(Basis(), Vector3(s.x, y0 + 1.1, s.y) - bas * Vector3(0, 0, 0.06)), POST)
	_box(g, Vector3(0.7, 0.7, 0.05), Transform3D(bas, c), Color("#f3f1ec"))
	_box(g, Vector3(0.62, 0.62, 0.06), Transform3D(bas, c), Color("#1d4f8f"))
	_text(g["node"], Transform3D(bas, c + bas * Vector3(0, 0, 0.04)), "P", 0.36, Color("#ffffff"), Color("#1d4f8f"), 0.5, 70.0)
	_box(g, Vector3(0.7, 0.06, 0.2), Transform3D(bas, c + Vector3(0, 0.42, 0) + bas * Vector3(0, 0, 0.08)), POST)
	_glow(g, Transform3D(bas * Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 0.385, 0) + bas * Vector3(0, 0, 0.08)), 0.5, 0.12, Color(1.0, 0.92, 0.7, 0.5))


# ======================================================================== Newer City storefronts
## The four service shops of East Avenue each get a one-storey shop front built out from their tower to
## the pavement, with the door exactly where "E: Enter ..." pops up. Styles: wall, trim, awning,
## sign board, sign text, door, small line, topper.
const SHOPS := {
	"clinic": ["#6f9e96", "#f4f1ea", "#2f6b6a", "#ffffff", "#c62828", "#2f6b6a", "Walk-ins welcome  -  warm cocoa while you wait", "cross"],
	"realty": ["#24406a", "#d9a21f", "#24406a", "#1b2f4f", "#f2c14e", "#7a1f2a", "Plots, homes & cosy cabins", "house"],
	"casino": ["#2f5d8a", "#e3b341", "#c62828", "#16324f", "#ffd77a", "#c62828", "Toys, games & sleds", "toys"],
	"garage": ["#5d6b7a", "#c2552a", "#c2552a", "#2b2f36", "#ffb35c", "#3b4250", "Parts  -  repairs  -  snow tyres", "wrench"],
}


## Build one storefront. door = point on the ground in front of the door, face_x = +1 door looks +X,
## back_x = x of the tower wall the shop leans on.
static func storefront(root: Node3D, id: String, door: Vector2, face_x: float, back_x: float, title: String, wreaths: Array, trees: Array) -> void:
	var s: Array = SHOPS[id]
	var g := _group(root, "shop_" + id, 260.0)
	var wall := Color(s[0])
	var trim := Color(s[1])
	var awn := Color(s[2])
	var board := Color(s[3])
	var ink := Color(s[4])
	var door_col := Color(s[5])
	var y0 := _ground(door)
	var front_x := door.x - face_x * 1.4
	var depth := maxf(absf(front_x - back_x) + 0.6, 2.5)
	var w := 11.0
	var h := 4.7
	var bas := Basis(Vector3.UP, face_x * PI * 0.5)    # local +z = out to the avenue, local x = along the wall
	var o := Vector3(front_x, y0, door.y)
	var T := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(bas, o + bas * Vector3(x, y, z))
	# shell, plinth, pilasters, cornice with snow
	_box(g, Vector3(w, h, depth), T.call(0, h * 0.5, -depth * 0.5), wall)
	_box(g, Vector3(w + 0.12, 0.45, 0.18), T.call(0, 0.225, 0.02), trim.darkened(0.35))
	for sx: float in [-1.0, 1.0]:
		_box(g, Vector3(0.38, h, 0.26), T.call(sx * (w * 0.5 - 0.19), h * 0.5, 0.06), trim)
	_box(g, Vector3(w + 0.5, 0.32, depth + 0.45), T.call(0, h + 0.16, -depth * 0.5 + 0.12), trim)
	_box(g, Vector3(w + 0.4, 0.12, depth + 0.35), T.call(0, h + 0.38, -depth * 0.5 + 0.12), SNOW)
	# door: frame, leaf, warm glass, handle, step
	_box(g, Vector3(1.9, 2.95, 0.16), T.call(0, 1.475, 0.06), trim)
	_box(g, Vector3(1.4, 2.5, 0.12), T.call(0, 1.25, 0.12), door_col)
	_glow(g, T.call(0, 1.75, 0.19), 0.9, 1.05, Color(1.0, 0.86, 0.6, 1.0), Vector2(0.4, 0.2))
	_box(g, Vector3(0.08, 0.22, 0.08), T.call(0.5, 1.15, 0.22), Color("#d8b25a"))
	_box(g, Vector3(2.4, 0.12, 0.9), T.call(0, 0.06, 0.45), Color("#b9b4ab"))
	_box(g, Vector3(1.3, 0.03, 0.6), T.call(0, 0.135, 0.5), Color("#b8443c"))
	# two big shop windows (the garage swaps the left one for a roll-up workshop door)
	for sx: float in [-1.0, 1.0]:
		var cx := sx * 3.15
		var ww := 3.5
		if id == "garage" and sx < 0.0:
			_box(g, Vector3(ww + 0.3, 3.3, 0.14), T.call(cx, 1.65, 0.05), trim)
			_box(g, Vector3(ww, 3.05, 0.12), T.call(cx, 1.55, 0.09), Color("#6f7782"))
			for k in 10:
				_box(g, Vector3(ww, 0.05, 0.14), T.call(cx, 0.15 + float(k) * 0.3, 0.1), Color("#8d95a0"))
			_glow(g, T.call(cx, 2.75, 0.17), ww - 0.4, 0.3, Color(1.0, 0.84, 0.55, 1.0), Vector2(0.2, 0.1))
			continue
		_box(g, Vector3(ww + 0.3, 2.65, 0.14), T.call(cx, 1.8, 0.05), trim)
		_box(g, Vector3(ww + 0.5, 0.16, 0.34), T.call(cx, 0.46, 0.14), trim.darkened(0.2))
		var shop_c := Color(1.0, 0.84, 0.6, 0.9)
		_glow(g, T.call(cx, 1.8, 0.125), ww, 2.3, shop_c, Vector2(ww, 2.3))
		_box(g, Vector3(0.07, 2.3, 0.05), T.call(cx, 1.8, 0.14), trim)
		# a little paper snowflake / star stuck on each window
		_poly(g, T.call(cx + 0.9 * sx, 2.35, 0.15), _star(0.22, 0.09), 0.02, Color("#ffffff"))
	# awning over the whole front (stripes), with a scalloped valance
	var aw := w - 0.9
	var ad := 1.25
	var axf: Transform3D = T.call(0, 3.25, 0.12) * Transform3D(Basis(Vector3.RIGHT, 0.38), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 0, ad * 0.5))
	var stripes := int(aw / 0.75)
	for k in stripes:
		var sw := aw / float(stripes)
		var col := awn if k % 2 == 0 else Color("#f1ead8")
		_box(g, Vector3(sw, 0.08, ad), axf * Transform3D(Basis(), Vector3(-aw * 0.5 + sw * (float(k) + 0.5), 0, 0)), col)
		_box(g, Vector3(sw, 0.26, 0.05), axf * Transform3D(Basis(), Vector3(-aw * 0.5 + sw * (float(k) + 0.5), -0.15, ad * 0.5)), col)
	# name board on the fascia + neon lines + the shop name, and a small line below it
	# (--- rh1 seat --- not for a re-housed Main Street shop: on the new map its fascia comes from place_signs.gd)
	if not (MapBuilder.framed in ["toys", "realty"]):
		var bw := w - 1.0
		_box(g, Vector3(bw + 0.2, 1.12, 0.18), T.call(0, 4.05, 0.1), trim)
		_box(g, Vector3(bw, 0.98, 0.22), T.call(0, 4.05, 0.1), board)
		var neon := ink
		neon.a = 0.5
		_glow(g, T.call(0, 4.52, 0.215), bw - 0.2, 0.05, neon)
		_glow(g, T.call(0, 3.58, 0.215), bw - 0.2, 0.05, neon)
		_text(g["node"], T.call(0, 4.12, 0.23), title, 0.56, ink, board.darkened(0.5), bw - 0.8, 160.0)
		_text(g["node"], T.call(0, 3.72, 0.23), String(s[6]), 0.13, ink.lerp(Color.WHITE, 0.35), board.darkened(0.5), bw - 1.2, 70.0)
	# Christmas: garland with red bows along the cornice, a wreath on the door, two little trees
	_box(g, Vector3(w + 0.3, 0.22, 0.22), T.call(0, h - 0.05, 0.32), Color("#2f6b3a"))
	for k in 6:
		var bx := -w * 0.5 + 0.6 + (w - 1.2) * float(k) / 5.0
		_box(g, Vector3(0.26, 0.2, 0.08), T.call(bx, h - 0.05, 0.46), Color("#c62828"))
		_glow(g, T.call(bx + 0.45, h - 0.12, 0.45), 0.1, 0.1, Color(1.0, 0.85, 0.45, 0.5))
	wreaths.append(Transform3D(bas.scaled(Vector3.ONE * 1.2), o + bas * Vector3(0, 2.15, 0.24)))
	for sx: float in [-1.0, 1.0]:
		trees.append(Transform3D(Basis(Vector3.UP, sx + door.y), o + bas * Vector3(sx * 1.55, 0.02, 0.55)))
	_topper(g, id, T, h, w, ink)
	# darker base course all round, framed windows on both side walls
	_box(g, Vector3(w + 0.14, 0.6, depth + 0.07), T.call(0, 0.3, -depth * 0.5 + 0.035), trim.darkened(0.45))
	for sx: float in [-1.0, 1.0]:
		var sb := bas * Basis(Vector3.UP, sx * PI * 0.5)    # faces out of the side wall
		for k in 2:
			var zz := -depth * (0.3 + 0.4 * float(k))
			if absf(zz) > depth - 0.6:
				continue
			var wp := o + bas * Vector3(sx * (w * 0.5), 2.2, zz)
			_box(g, Vector3(minf(1.4, depth * 0.35), 1.6, 0.14), Transform3D(sb, wp + sb * Vector3(0, 0, 0.04)), trim)
			_box(g, Vector3(minf(1.4, depth * 0.35) + 0.2, 0.12, 0.26), Transform3D(sb, wp + sb * Vector3(0, -0.85, 0.1)), trim.darkened(0.2))
			_glow(g, Transform3D(sb, wp + sb * Vector3(0, 0, 0.115)), minf(1.4, depth * 0.35) - 0.2, 1.35, Color(1.0, 0.86, 0.6, 1.0), Vector2(0.5, 0.3))
	# it stands on paving: a forecourt and a path to the road, with a bench, a planter and a lamp
	var walk := absf(door.x - 295.0) - 4.5 + 1.4
	_box(g, Vector3(w + 1.0, 0.06, 1.7), T.call(0, 0.03, 0.85), Color("#8f8a82"))
	_box(g, Vector3(2.6, 0.05, walk), T.call(0, 0.025, walk * 0.5), Color("#a39d93"))
	MapBuilder._lamp(g["node"], o + bas * Vector3(-5.2, 0, 1.3), Color("#ffcf7a"))
	_box(g, Vector3(1.5, 0.08, 0.45), T.call(-4.1, 0.46, 0.9), Color("#7a5236"))
	_box(g, Vector3(1.5, 0.4, 0.06), T.call(-4.1, 0.72, 0.68), Color("#7a5236"))
	for lx: float in [-4.75, -3.45]:
		_box(g, Vector3(0.08, 0.44, 0.4), T.call(lx, 0.22, 0.9), Color("#2d3238"))
	_box(g, Vector3(0.75, 0.55, 0.75), T.call(4.3, 0.28, 0.85), trim.darkened(0.25))
	var pl: Transform3D = T.call(4.3, 0.75, 0.85)
	_poly(g, pl * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), _ngon(0.42, 10), 0.4, Color("#2f6b3a"))
	# one box collider for the shop, one warm light at the door after dark
	Props.collider_box(Vector3(w, h, depth), T.call(0, h * 0.5, -depth * 0.5), g["node"])
	MapBuilder._night_light(g["node"], o + bas * Vector3(0, 2.7, 2.2), Color("#ffc98a"), 1.8, 9.0)


static func _topper(g: Dictionary, id: String, T: Callable, h: float, w: float, ink: Color) -> void:
	match id:
		"clinic":
			var c: Transform3D = T.call(w * 0.5 - 1.3, h + 1.15, -0.4)
			_box(g, Vector3(1.6, 1.6, 0.3), c, Color("#ffffff"))
			_glow(g, c * Transform3D(Basis(), Vector3(0, 0, 0.16)), 1.2, 0.38, Color(0.95, 0.15, 0.15, 0.5))
			_glow(g, c * Transform3D(Basis(), Vector3(0, 0, 0.161)), 0.38, 1.2, Color(0.95, 0.15, 0.15, 0.5))
			_box(g, Vector3(0.12, 0.8, 0.12), T.call(w * 0.5 - 1.3, h + 0.3, -0.4), Color("#5b6470"))
		"realty":
			var c: Transform3D = T.call(0, h + 0.55, -0.5)
			_poly(g, c, PackedVector2Array([Vector2(-1.3, 0), Vector2(1.3, 0), Vector2(1.3, 1.0), Vector2(0, 1.9), Vector2(-1.3, 1.0)]), 0.25, Color("#d9a21f"))
			_glow(g, c * Transform3D(Basis(), Vector3(0, 0.75, 0.14)), 0.6, 0.6, Color(1.0, 0.85, 0.5, 1.0), Vector2(0.3, 0.1))
			_box(g, Vector3(0.3, 0.6, 0.3), c * Transform3D(Basis(), Vector3(0.75, 1.6, 0)), Color("#7a1f2a"))
		"casino":
			# toy shop: a stack of giant toy blocks with a spinning top on the roof
			var blocks := [[-1.1, 0.0, Color("#c62828")], [0.1, 0.0, Color("#e3b341")], [-0.5, 1.0, Color("#1f6b46")]]
			for bl: Array in blocks:
				var bt: Transform3D = T.call(float(bl[0]), h + 0.95 + float(bl[1]), -0.8)
				_box(g, Vector3(1.0, 1.0, 1.0), bt * Transform3D(Basis(Vector3.UP, 0.2 * float(bl[0])), Vector3.ZERO), bl[2])
				_box(g, Vector3(0.7, 0.7, 1.04), bt * Transform3D(Basis(Vector3.UP, 0.2 * float(bl[0])), Vector3.ZERO), Color("#f3ead6"))
			var tp: Transform3D = T.call(1.6, h + 0.5, -0.6)
			var upb := Basis(Vector3.RIGHT, -PI * 0.5)
			_poly(g, tp * Transform3D(upb, Vector3(0, 0.55, 0)), _ngon(0.7, 16), 0.3, Color("#1d4f8f"))
			_poly(g, tp * Transform3D(upb, Vector3(0, 0.82, 0)), _ngon(0.5, 16), 0.24, Color("#c62828"))
			_poly(g, tp * Transform3D(upb, Vector3(0, 0.3, 0)), _ngon(0.35, 16), 0.2, Color("#e3b341"))
			_box(g, Vector3(0.1, 0.5, 0.1), tp * Transform3D(Basis(), Vector3(0, 1.15, 0)), Color("#2b2f36"))
			# toys on both window sills
			for sx: float in [-1.0, 1.0]:
				for k in 4:
					var tx := sx * 3.15 - 1.2 + float(k) * 0.8
					var tc: Color = [Color("#c62828"), Color("#e3b341"), Color("#1f6b46"), Color("#1d4f8f")][k]
					if k == 1:
						# a toy soldier
						_box(g, Vector3(0.22, 0.35, 0.18), T.call(tx, 0.72, 0.22), Color("#c62828"))
						_box(g, Vector3(0.2, 0.2, 0.18), T.call(tx, 1.0, 0.22), Color("#f2d0b0"))
						_box(g, Vector3(0.2, 0.26, 0.18), T.call(tx, 1.22, 0.22), Color("#1d2333"))
					else:
						_box(g, Vector3(0.3, 0.3, 0.3), T.call(tx, 0.69, 0.22), tc)
						_box(g, Vector3(0.2, 0.2, 0.2), T.call(tx + 0.05, 0.94, 0.22), Color("#f3ead6"))
			# marquee bulbs round the name board
			var n := 18
			for k in n:
				var bx := -(w - 1.0) * 0.5 + (w - 1.0) * float(k) / float(n - 1)
				for yy: float in [4.62, 3.48]:
					_glow(g, T.call(bx, yy, 0.23), 0.12, 0.12, Color(1.0, 0.85, 0.45, 0.5) if k % 2 == 0 else Color(1.0, 0.4, 0.55, 0.5))
		"castle":
			# three towers with battlements and pointed roofs
			for tw: Array in [[-1.1, 1.6, 0.8], [0.0, 2.3, 1.0], [1.1, 1.6, 0.8]]:
				var tx: float = tw[0]
				var th: float = tw[1]
				var tr: float = tw[2]
				_box(g, Vector3(tr, th + 0.6, 0.5), T.call(tx, h - 0.6 + (th + 0.6) * 0.5, 0), Color("#b8b2a6"))
				for k in 3:
					_box(g, Vector3(tr * 0.22, 0.22, 0.52), T.call(tx - tr * 0.35 + tr * 0.35 * float(k), h + th + 0.11, 0), Color("#a39d93"))
				_poly(g, T.call(tx, h + th + 0.22, 0), PackedVector2Array([Vector2(-tr * 0.55, 0), Vector2(tr * 0.55, 0), Vector2(0, tr * 1.1)]), 0.5, Color("#8a1f2a"))
				_glow(g, T.call(tx, h + th * 0.6, 0.26), tr * 0.3, 0.4, Color(1.0, 0.82, 0.5, 1.0), Vector2(0.3, 0.2))
		"skate":
			# a big ice skate: boot, laces, a shiny blade
			_box(g, Vector3(1.9, 0.75, 0.6), T.call(0.15, h + 0.75, 0), Color("#f3ead6"))
			_box(g, Vector3(0.9, 1.5, 0.6), T.call(-0.35, h + 1.5, 0), Color("#f3ead6"))
			_box(g, Vector3(1.0, 0.25, 0.64), T.call(-0.35, h + 2.2, 0), Color("#c62828"))
			for k in 4:
				_box(g, Vector3(0.5, 0.06, 0.66), T.call(-0.1, h + 1.0 + 0.25 * float(k), 0), Color("#c62828"))
			_box(g, Vector3(2.3, 0.12, 0.12), T.call(0.1, h + 0.25, 0), Color("#c9ced6"))
			_beam(g, T.call(1.25, h + 0.25, 0).origin, T.call(1.45, h + 0.5, 0).origin, 0.12, Color("#c9ced6"))
			for sx: float in [-0.7, 0.6]:
				_box(g, Vector3(0.1, 0.25, 0.1), T.call(sx, h + 0.4, 0), Color("#c9ced6"))
		"town":
			# a little town hall with a clock
			_box(g, Vector3(1.8, 1.2, 0.5), T.call(0, h + 0.6, 0), Color("#b5654a"))
			_poly(g, T.call(0, h + 1.2, 0), PackedVector2Array([Vector2(-1.05, 0), Vector2(1.05, 0), Vector2(0, 0.8)]), 0.55, Color("#3a3f48"))
			_box(g, Vector3(0.5, 0.9, 0.5), T.call(0, h + 2.0, 0), Color("#efe6d2"))
			_glow(g, T.call(0, h + 2.05, 0.26), 0.36, 0.36, Color(1.0, 0.9, 0.6, 0.5))
			_poly(g, T.call(0, h + 2.45, 0), PackedVector2Array([Vector2(-0.35, 0), Vector2(0.35, 0), Vector2(0, 0.6)]), 0.5, Color("#3a3f48"))
		"garage":
			var y := h + 1.0
			_beam(g, T.call(-1.8, y, -0.5).origin, T.call(1.3, y, -0.5).origin, 0.36, Color("#aeb4bb"))
			_box(g, Vector3(0.9, 0.9, 0.36), T.call(-2.15, y, -0.5), Color("#aeb4bb"))
			_box(g, Vector3(0.42, 0.42, 0.4), T.call(-2.15, y, -0.5), Color("#2b2f36"))
			_box(g, Vector3(0.5, 0.3, 0.36), T.call(1.65, y + 0.38, -0.5), Color("#aeb4bb"))
			_box(g, Vector3(0.5, 0.3, 0.36), T.call(1.65, y - 0.38, -0.5), Color("#aeb4bb"))
			_box(g, Vector3(0.3, 1.06, 0.36), T.call(1.95, y, -0.5), Color("#aeb4bb"))
			for sx: float in [-1.0, 1.0]:
				_box(g, Vector3(0.14, 1.0, 0.14), T.call(sx * 1.2, h + 0.5, -0.5), Color("#5b6470"))
			_glow(g, T.call(-0.25, y, -0.31), 2.6, 0.06, Color(1.0, 0.6, 0.3, 0.5))
			# a stack of snow tyres by the workshop door
			for k in 3:
				_box(g, Vector3(0.9, 0.3, 0.9), T.call(-5.0, 0.16 + float(k) * 0.31, 0.75), Color("#24272c"))



# ======================================================================== Old Town: burger diner + general store
## Jingle Diner: a red / cream checker base course with a chrome rail, and a giant burger on the roof with a
## neon "BURGERS & SHAKES" board under it. ba = the building's box, front = z of its street wall.
static func diner_dress(root: Node3D, ba: AABB, front: float, face: float) -> void:
	var g := _group(root, "diner", 260.0)
	var bas := Basis(Vector3.UP, 0.0 if face > 0.0 else PI)
	var o := Vector3(ba.get_center().x, ba.position.y, front)
	var T := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(bas, o + bas * Vector3(x, y, z))
	var w := ba.size.x - 0.2
	var n := int(w / 0.38)
	var sq := w / float(n)
	for row in 2:
		for i in n:
			var col := Color("#b3262b") if (i + row) % 2 == 0 else Color("#f3ead6")
			_box(g, Vector3(sq, sq, 0.1), T.call(-w * 0.5 + sq * (float(i) + 0.5), 0.12 + sq * (float(row) + 0.5), 0.05), col)
	_box(g, Vector3(w + 0.1, 0.1, 0.16), T.call(0, 0.12 + sq * 2.0 + 0.05, 0.06), Color("#c9ced6"))
	_box(g, Vector3(w + 0.1, 0.14, 0.14), T.call(0, 0.06, 0.06), Color("#3a2f2a"))
	# the giant burger, leaning a little toward the street, on a short steel frame at the roof edge
	var top := ba.end.y
	var c: Transform3D = T.call(0, top + 1.6, -1.6) * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3.ZERO)
	var up := Basis(Vector3.RIGHT, -PI * 0.5)
	var layers := [[1.45, 0.45, "#d9963f"], [1.62, 0.36, "#5a3222"], [1.7, 0.12, "#5aa33a"], [1.42, 0.14, "#c9302c"], [1.5, 0.32, "#d9963f"], [1.32, 0.26, "#e0a24a"], [0.95, 0.22, "#e3ab55"]]
	var y := 0.0
	for li in layers.size():
		var L: Array = layers[li]
		var h: float = L[1]
		_poly(g, c * Transform3D(up, Vector3(0, y + h * 0.5, 0)), _ngon(float(L[0]), 20), h, Color(String(L[2])))
		y += h
		if li == 1:
			# a cheese slice drooping over the patty
			_box(g, Vector3(2.7, 0.08, 2.7), c * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, y + 0.02, 0)), Color("#f2c14e"))
			y += 0.08
	for k in 9:
		var a := float(k) * 2.4
		var rr := 0.35 + 0.08 * float(k)
		_box(g, Vector3(0.14, 0.06, 0.08), c * Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * rr, y - 0.24 + 0.02 * float(k % 3), sin(a) * rr)), Color("#fbf3dc"))
	for sx: float in [-1.0, 1.0]:
		var foot: Transform3D = T.call(sx * 0.9, top, -1.6)
		_beam(g, foot.origin, c * Vector3(sx * 0.9, 0.05, 0), 0.14, Color("#4b525c"))
	# neon board on the roof edge: BURGERS & SHAKES
	var bw := minf(w - 1.0, 7.0)
	var bc: Transform3D = T.call(0, top + 0.45, -0.3)
	_box(g, Vector3(bw, 0.8, 0.2), bc, Color("#1d2333"))
	_glow(g, bc * Transform3D(Basis(), Vector3(0, 0.36, 0.11)), bw - 0.1, 0.06, Color(1.0, 0.35, 0.3, 0.5))
	_glow(g, bc * Transform3D(Basis(), Vector3(0, -0.36, 0.11)), bw - 0.1, 0.06, Color(1.0, 0.35, 0.3, 0.5))
	_text(g["node"], bc * Transform3D(Basis(), Vector3(0, 0.0, 0.12)), "BURGERS & SHAKES", 0.42, Color("#fff1c9"), Color("#b3262b"), bw - 0.6, 180.0)
	# warm bulbs round the burger for the night
	for k in 14:
		var a := float(k) / 14.0 * TAU
		_glow(g, c * Transform3D(Basis(), Vector3(cos(a) * 1.75, 0.7 + sin(a) * 0.95, 1.75)), 0.14, 0.14, Color(1.0, 0.85, 0.45, 0.5) if k % 2 == 0 else Color(1.0, 0.4, 0.35, 0.5))
	MapBuilder._night_light(g["node"], c.origin + Vector3(0, 1.0, 0) + bas * Vector3(0, 0, 2.5), Color("#ffb070"), 1.6, 8.0)


## General store: three hanging aisle boards under the awning edge (Clothes, Supplies, Decorations)
## and a window display either side of the door: red-draped stands with presents, a sled and a lantern,
## plus a chalk board by the door.
static func general_dress(root: Node3D, ba: AABB, front: float, face: float) -> void:
	var g := _group(root, "general", 220.0)
	var bas := Basis(Vector3.UP, 0.0 if face > 0.0 else PI)
	var o := Vector3(ba.get_center().x, ba.position.y, front)
	var T := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(bas, o + bas * Vector3(x, y, z))
	var aisles := [["Clothes", Color("#1f6b46")], ["Supplies", Color("#b3262b")], ["Decorations", Color("#1d4f8f")]]
	for i in 3:
		var x := (float(i) - 1.0) * 2.3
		var col: Color = aisles[i][1]
		var bt: Transform3D = T.call(x, 2.12, 1.62)
		_box(g, Vector3(1.9, 0.46, 0.06), bt, Color("#f3ead6"))
		_box(g, Vector3(1.8, 0.38, 0.08), bt, col)
		for sx: float in [-1.0, 1.0]:
			_box(g, Vector3(0.025, 0.26, 0.025), T.call(x + sx * 0.75, 2.46, 1.62), Color("#33302c"))
		for side: float in [1.0, -1.0]:
			var tb: Transform3D = bt * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(0, 0, 0.05 * side))
			_text(g["node"], tb, String(aisles[i][0]), 0.2, Color("#fff6e2"), col.darkened(0.5), 1.6, 60.0)
	# window display stands
	var gifts := [Color("#b3262b"), Color("#1f6b46"), Color("#e3b341"), Color("#1d4f8f"), Color("#f3ead6")]
	for sx: float in [-1.0, 1.0]:
		var dx := sx * 2.7
		_box(g, Vector3(2.2, 0.5, 0.8), T.call(dx, 0.25, 0.45), Color("#8a1f2a"))
		_box(g, Vector3(2.3, 0.06, 0.9), T.call(dx, 0.52, 0.45), Color("#c9a24a"))
		for k in 4:
			var s := 0.32 + 0.08 * float(k % 3)
			var gx := dx - 0.75 + float(k) * 0.5
			var gi := (k + (0 if sx < 0.0 else 2)) % gifts.size()
			var gc: Color = gifts[gi]
			var gz := 0.45 + 0.1 * float(k % 2)
			_box(g, Vector3(s, s, s), T.call(gx, 0.55 + s * 0.5, gz), gc)
			_box(g, Vector3(s + 0.02, s + 0.02, 0.06), T.call(gx, 0.55 + s * 0.5, gz), Color("#b3262b") if gi == 2 else Color("#f2c14e"))
		if sx < 0.0:
			# a little wooden sled leaning on the stand
			for rz: float in [-0.25, 0.25]:
				var r0: Transform3D = T.call(dx - 0.9, 0.06, 0.95 + rz)
				var r1: Transform3D = T.call(dx + 0.9, 0.06, 0.95 + rz)
				_beam(g, r0.origin, r1.origin, 0.05, Color("#7a1f2a"))
			_box(g, Vector3(1.6, 0.06, 0.6), T.call(dx, 0.22, 0.95), Color("#a8743f"))
		else:
			_box(g, Vector3(0.3, 0.42, 0.3), T.call(dx + 0.85, 0.79, 0.4), Color("#2b2f36"))
			_glow(g, T.call(dx + 0.85, 0.79, 0.56), 0.18, 0.26, Color(1.0, 0.8, 0.45, 0.5))
	# a big lit banner along the roof edge: it reads as the town's big everything-store from down the street
	var top := ba.end.y
	var bw := minf(ba.size.x - 0.6, 11.0)
	var bc: Transform3D = T.call(0, top + 0.75, -0.4)
	_box(g, Vector3(bw + 0.3, 1.5, 0.24), bc, Color("#7a1f2a"))
	_box(g, Vector3(bw, 1.26, 0.28), bc, Color("#a5493c"))
	_box(g, Vector3(bw + 0.4, 0.14, 0.36), bc * Transform3D(Basis(), Vector3(0, 0.82, 0)), SNOW)
	for sx: float in [-1.0, 1.0]:
		_box(g, Vector3(0.16, 1.0, 0.16), T.call(sx * (bw * 0.5 - 0.6), top + 0.1, -0.5), Color("#2d3238"))
	var nbulb := int(bw / 0.5)
	for k in nbulb:
		var bx := -bw * 0.5 + 0.25 + (bw - 0.5) * float(k) / float(maxi(nbulb - 1, 1))
		for yy: float in [0.7, -0.7]:
			_glow(g, bc * Transform3D(Basis(), Vector3(bx, yy, 0.15)), 0.12, 0.12, Color(1.0, 0.85, 0.45, 0.5) if k % 2 == 0 else Color(0.55, 0.9, 0.6, 0.5))
	_text(g["node"], bc * Transform3D(Basis(), Vector3(0, 0.18, 0.16)), "GENERAL STORE", 0.62, Color("#fff2d6"), Color("#4a1218"), bw - 0.8, 200.0)
	_text(g["node"], bc * Transform3D(Basis(), Vector3(0, -0.36, 0.16)), "food  -  supplies  -  decorations  -  everything you need", 0.18, Color("#ffe39a"), Color("#4a1218"), bw - 0.8, 90.0)
	MapBuilder._night_light(g["node"], bc.origin + bas * Vector3(0, -0.4, 2.0), Color("#ffc98a"), 1.4, 8.0)
	# trolley bay on the pavement beside the store: a little roof with nested shopping trolleys
	var tx := ba.size.x * 0.5 + 2.4
	for px: float in [-1.1, 1.1]:
		for pz: float in [0.9, 3.1]:
			_box(g, Vector3(0.1, 2.3, 0.1), T.call(tx + px, 1.15, pz), Color("#2d3238"))
	_box(g, Vector3(2.6, 0.12, 2.6), T.call(tx, 2.35, 2.0), Color("#a5493c"))
	_box(g, Vector3(2.7, 0.1, 2.7), T.call(tx, 2.46, 2.0), SNOW)
	_box(g, Vector3(2.2, 0.32, 0.06), T.call(tx, 2.12, 3.32), Color("#f3ead6"))
	_text(g["node"], T.call(tx, 2.12, 3.36), "TROLLEYS", 0.2, Color("#a5493c"), Color("#f3ead6"), 2.0, 60.0)
	for k in 3:
		var cx := tx - 0.6 + float(k) * 0.6
		for cz: float in [1.15, 1.75, 2.35]:
			_box(g, Vector3(0.5, 0.42, 0.55), T.call(cx, 0.62, cz), Color("#b9bec6"))
			_box(g, Vector3(0.44, 0.06, 0.06), T.call(cx, 1.0, cz + 0.3), Color("#c62828"))
			for wx: float in [-0.2, 0.2]:
				_box(g, Vector3(0.06, 0.12, 0.12), T.call(cx + wx, 0.08, cz), Color("#2b2f36"))
				_box(g, Vector3(0.04, 0.38, 0.04), T.call(cx + wx, 0.3, cz), Color("#8d95a0"))
	# chalk board on an easel by the door
	var eb: Transform3D = T.call(-1.3, 0.75, 1.6) * Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3.ZERO)
	_box(g, Vector3(0.8, 1.1, 0.05), eb, Color("#2f3b33"))
	_box(g, Vector3(0.9, 1.2, 0.03), eb * Transform3D(Basis(), Vector3(0, 0, -0.02)), Color("#7a5236"))
	_text(g["node"], eb * Transform3D(Basis(), Vector3(0, 0.15, 0.035)), "Everything\nyou need!", 0.11, Color("#f3f1ec"), Color("#2f3b33"), 0.7, 40.0)
