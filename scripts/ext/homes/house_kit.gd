class_name HouseKit
extends RefCounted
## Builds a complete suburban house from one number (homes seat). Five body types, many wall / roof / trim /
## door colours, three roof shapes, shutters, chimney, stoop or porch, garage door, windows that glow at night.
## One merged mesh + ONE box collider per house. The front of the house looks along +Z of the returned node.
## Same number -> same house on every PC (no random source except the number).

const TYPE_NAMES := ["ranch", "two-storey", "garage wing", "porch cottage", "townhouses"]
## Order in which the body types follow each other along a street (neighbours never match).
const TYPE_SEQ := [0, 1, 2, 3, 1, 4, 0, 2, 3, 1, 2]
const WALLS := ["#e8dcc6", "#c9d8e6", "#d9b9a0", "#b8cbb0", "#f0e2a8", "#c7b8d6", "#e3a79a", "#a9c4c9", "#f3efe6",
	"#b58a6e", "#8fa7bf", "#d6c7a1", "#c05a4a", "#7f9a82"]
const ROOFS := ["#5a4a44", "#3f4a5a", "#6e3b33", "#4d5a4a", "#77706a", "#2f3540", "#7a5a3c", "#55475e"]
const TRIMS := ["#fbf8f0", "#f1e6cf", "#3a3f4a"]
const DOORS := ["#b3362d", "#2f6b4a", "#2c4a7a", "#e0a43a", "#2f8a8a", "#6e3f6b", "#d9702e", "#2b2f36"]
const GLOWS := ["#ffd08a", "#ffe2a8", "#ffc070", "#fff0c8", "#ffd9a0", "#a9d0ff"]
const STONE := Color("#9da3ab")
const BRICK := Color("#9a5648")
const FOUND_Y := 0.3

static var _glass_mat: ShaderMaterial = null


## The look of house number n as plain values (used by the build, the decoration kit and the self-test).
static func plan(n: int) -> Dictionary:
	n = absi(n)
	var type: int = TYPE_SEQ[n % TYPE_SEQ.size()]
	return {
		"type": type,
		"wall": (n * 5) % WALLS.size(),
		"roof": (n * 3) % ROOFS.size(),
		"trim": (n + n / 3) % TRIMS.size(),
		"door": (n * 3 + 1) % DOORS.size(),
		"roof_shape": (n * 2 + n / 11) % 3,   # 0 ridge along the street, 1 front gable, 2 hip
		"shutters": n % 3 != 1,
		"mirror": (n / 2) % 2 == 1,
		"tall": (n / 3) % 2 == 0,
	}


## Short text that names the look; two neighbours must never have the same one.
static func signature(n: int) -> String:
	var p := plan(n)
	return "%d|%d|%d|%d" % [p.type, p.wall, p.roof, p.door]


## Width (x) and depth (z) the house of number n needs, porch and garage included.
static func footprint(n: int) -> Vector2:
	match int(plan(n).type):
		0:
			return Vector2(12.0, 6.6)
		1:
			return Vector2(9.0, 7.0)
		2:
			return Vector2(13.0, 8.0)
		3:
			return Vector2(8.6, 8.2)
	return Vector2(13.5, 7.0)


## Builds house number n under parent at pos (y = ground), front towards yaw (0 = +Z).
## glass: a shared SurfaceTool (Props.vc_begin()) that collects every window pane in PARENT space; commit it once
## per street with HouseKit.commit_glass(). Returns {node, size (width, wall height, depth), door (local),
## drive_x (local x of the driveway), eave_y, windows (front panes, local), chimney (local top), sig}.
static func build(parent: Node3D, pos: Vector3, yaw: float, n: int, glass: SurfaceTool) -> Dictionary:
	var p := plan(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (absi(n) + 3)
	var house := Node3D.new()
	house.name = "Home%d" % n
	house.position = pos
	house.rotation.y = yaw
	parent.add_child(house)
	var hx := house.transform
	var st := Props.vc_begin()
	var wall := Color(String(WALLS[p.wall]))
	var roof := Color(String(ROOFS[p.roof]))
	var trim := Color(String(TRIMS[p.trim]))
	var door := Color(String(DOORS[p.door]))
	var shut := door.lerp(roof, 0.35)
	var has_shut: bool = p.shutters
	var mir := -1.0 if p.mirror else 1.0
	var y0 := FOUND_Y
	var info := {"node": house, "sig": signature(n), "windows": [], "type": int(p.type)}
	var wins: Array = info.windows
	var size := Vector3.ZERO
	var col_size := Vector3.ZERO
	var col_c := Vector3.ZERO
	match int(p.type):
		0:  # ---------------------------------------------------------------- one-storey ranch house
			var w := 12.0
			var d := 6.6
			var h := 2.9
			_body(st, 0.0, 0.0, w, d, h, wall, trim)
			var zf := d * 0.5
			var dx := -1.6 * mir
			_door(st, dx, zf, door, trim)
			_win(st, glass, hx, Vector3(2.6 * mir, y0 + 1.55, zf), 0, 2.6, 1.5, trim, shut, has_shut, _glow(rng), wins)
			_win(st, glass, hx, Vector3(-4.3 * mir, y0 + 1.6, zf), 0, 1.2, 1.3, trim, shut, has_shut, _glow(rng), wins)
			for bx: float in [-3.8, 0.0, 3.8]:
				_win(st, glass, hx, Vector3(bx, y0 + 1.6, -zf), 1, 1.3, 1.2, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(w * 0.5, y0 + 1.6, 0.4), 2, 1.3, 1.2, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(-w * 0.5, y0 + 1.6, -0.4), 3, 1.3, 1.2, trim, shut, false, _glow(rng), [])
			var shape: int = p.roof_shape
			_roof(st, Transform3D(Basis(), Vector3(0, y0 + h, 0)), w, d, 1.5, shape == 2, roof, wall, trim, 0.5)
			info["chimney"] = _chimney(st, Vector3(3.6 * mir, y0 + h + 0.5, -1.2), 1.7)
			size = Vector3(w, h, d)
			info["door"] = Vector3(dx, 0, zf)
			info["drive_x"] = -(w * 0.5 + 1.9) * mir
			info["eaves"] = [[Vector3(-w * 0.5 - 0.5, y0 + h - 0.1, zf + 0.56), Vector3(w * 0.5 + 0.5, y0 + h - 0.1, zf + 0.56)]]
			col_size = Vector3(w, h + 1.2, d)
		1:  # ---------------------------------------------------------------- two-storey family house
			var w := 9.0
			var d := 7.0
			var h := 5.6
			_body(st, 0.0, 0.0, w, d, h, wall, trim)
			_b(st, Vector3(0, y0 + 2.85, 0), Vector3(w + 0.12, 0.16, d + 0.12), trim)
			var zf := d * 0.5
			var dx := -2.3 * mir if p.tall else 0.0
			_door(st, dx, zf, door, trim)
			# little roof on two posts over the front door
			_b(st, Vector3(dx, y0 + 2.5, zf + 0.75), Vector3(2.4, 0.14, 1.6), trim)
			_b(st, Vector3(dx, y0 + 2.64, zf + 0.75), Vector3(2.6, 0.14, 1.8), roof)
			for sx: float in [-1.0, 1.0]:
				_b(st, Vector3(dx + sx * 1.05, y0 + 1.25, zf + 1.4), Vector3(0.14, 2.5, 0.14), trim)
			if p.tall:
				_win(st, glass, hx, Vector3(1.6 * mir, y0 + 1.5, zf), 0, 2.2, 1.5, trim, shut, has_shut, _glow(rng), wins)
			else:
				for sx: float in [-1.0, 1.0]:
					_win(st, glass, hx, Vector3(sx * 2.9, y0 + 1.5, zf), 0, 1.3, 1.5, trim, shut, has_shut, _glow(rng), wins)
			for ux: float in [-2.9, 0.0, 2.9]:
				_win(st, glass, hx, Vector3(ux, y0 + 4.2, zf), 0, 1.2, 1.4, trim, shut, has_shut, _glow(rng), wins)
			for bx: float in [-2.6, 2.6]:
				_win(st, glass, hx, Vector3(bx, y0 + 1.5, -zf), 1, 1.3, 1.4, trim, shut, false, _glow(rng), [])
				_win(st, glass, hx, Vector3(bx, y0 + 4.2, -zf), 1, 1.2, 1.4, trim, shut, false, _glow(rng), [])
			for sy: float in [1.5, 4.2]:
				_win(st, glass, hx, Vector3(w * 0.5, y0 + sy, 0.8), 2, 1.2, 1.4, trim, shut, false, _glow(rng), [])
				_win(st, glass, hx, Vector3(-w * 0.5, y0 + sy, -0.8), 3, 1.2, 1.4, trim, shut, false, _glow(rng), [])
			var shape: int = p.roof_shape
			if shape == 1:
				_roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, y0 + h, 0)), d, w, 2.4, false, roof, wall, trim, 0.45)
			else:
				_roof(st, Transform3D(Basis(), Vector3(0, y0 + h, 0)), w, d, 2.2, shape == 2, roof, wall, trim, 0.45)
			# outside chimney up the side wall
			var cx := (w * 0.5 + 0.3) * -mir
			_b(st, Vector3(cx, y0 + 3.6, -1.0), Vector3(0.7, 7.2, 1.1), BRICK)
			_b(st, Vector3(cx, y0 + 7.26, -1.0), Vector3(0.9, 0.14, 1.3), Color("#3a3f4a"))
			info["chimney"] = Vector3(cx, y0 + 7.35, -1.0)
			size = Vector3(w, h, d)
			info["door"] = Vector3(dx, 0, zf)
			info["drive_x"] = (w * 0.5 + 2.2) * mir
			if shape == 1:
				info["eaves"] = [[Vector3(-w * 0.5 - 0.45, y0 + h, zf + 0.53), Vector3(0, y0 + h + 2.4, zf + 0.53)], [Vector3(0, y0 + h + 2.4, zf + 0.53), Vector3(w * 0.5 + 0.45, y0 + h, zf + 0.53)]]
			else:
				info["eaves"] = [[Vector3(-w * 0.5 - 0.45, y0 + h - 0.1, zf + 0.51), Vector3(w * 0.5 + 0.45, y0 + h - 0.1, zf + 0.51)]]
			col_size = Vector3(w, h + 1.6, d)
		2:  # ---------------------------------------------------------------- L-shape with a garage wing
			var mw := 7.5
			var gw := 5.5
			var d := 6.6
			var h := 5.6 if p.tall else 3.0
			var mcx := -2.75 * mir
			var gcx := 3.75 * mir
			var gz := 0.7
			_body(st, mcx, -0.7, mw, d, h, wall, trim)
			_body(st, gcx, gz, gw, d + 0.2, 2.8, wall, trim)
			var zf := -0.7 + d * 0.5
			var gzf := gz + (d + 0.2) * 0.5
			var dx := mcx + 1.9 * mir
			_door(st, dx, zf, door, trim)
			_win(st, glass, hx, Vector3(mcx - 1.3 * mir, y0 + 1.5, zf), 0, 2.2, 1.5, trim, shut, has_shut, _glow(rng), wins)
			if p.tall:
				for ux: float in [-1.9, 1.9]:
					_win(st, glass, hx, Vector3(mcx + ux, y0 + 4.2, zf), 0, 1.3, 1.4, trim, shut, has_shut, _glow(rng), wins)
				_win(st, glass, hx, Vector3(mcx, y0 + 4.2, -0.7 - d * 0.5), 1, 1.3, 1.4, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(mcx, y0 + 1.5, -0.7 - d * 0.5), 1, 1.6, 1.3, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(mcx - mw * 0.5 * mir, y0 + 1.5, -0.7), 3 if mir > 0.0 else 2, 1.3, 1.3, trim, shut, false, _glow(rng), [])
			# garage door: white panels with shadow lines, small windows along the top
			_b(st, Vector3(gcx, y0 + 1.1, gzf + 0.03), Vector3(4.1, 2.2, 0.1), trim.lerp(Color.WHITE, 0.3))
			_b(st, Vector3(gcx, y0 + 2.26, gzf + 0.02), Vector3(4.36, 0.14, 0.12), trim.darkened(0.25))
			for gy: float in [0.55, 1.1, 1.65]:
				_b(st, Vector3(gcx, y0 + gy, gzf + 0.085), Vector3(4.1, 0.04, 0.02), Color("#aeb4bd"))
			for gx: float in [-1.4, -0.47, 0.47, 1.4]:
				_pane(glass, hx, Transform3D(Basis(), Vector3(gcx + gx, y0 + 1.92, gzf + 0.09)), 0.6, 0.3, _glow(rng))
			_roof(st, Transform3D(Basis(), Vector3(mcx, y0 + h, -0.7)), mw, d, 1.9, false, roof, wall, trim, 0.45)
			_roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gcx, y0 + 2.8, gz)), d + 0.2, gw, 1.5, false, roof, wall, trim, 0.4)
			info["chimney"] = _chimney(st, Vector3(mcx - 2.0 * mir, y0 + h + 0.7, -1.4), 1.6)
			size = Vector3(mw + gw, h, d + 1.4)
			info["door"] = Vector3(dx, 0, zf)
			info["drive_x"] = gcx
			info["garage_z"] = gzf
			info["eaves"] = [[Vector3(mcx - mw * 0.5 - 0.45, y0 + h - 0.1, zf + 0.51), Vector3(mcx + mw * 0.5 + 0.45, y0 + h - 0.1, zf + 0.51)],
				[Vector3(gcx - gw * 0.5 - 0.4, y0 + 2.8, gzf + 0.47), Vector3(gcx, y0 + 4.3, gzf + 0.47)], [Vector3(gcx, y0 + 4.3, gzf + 0.47), Vector3(gcx + gw * 0.5 + 0.4, y0 + 2.8, gzf + 0.47)]]
			col_size = Vector3(mw + gw, h + 0.8, d + 1.2)
		3:  # ---------------------------------------------------------------- cottage with a front porch
			var w := 8.6
			var d := 6.4
			var h := 3.0
			var bz := -0.9
			_body(st, 0.0, bz, w, d, h, wall, trim)
			var zf := bz + d * 0.5
			_door(st, 0.0, zf, door, trim, false)
			for sx: float in [-1.0, 1.0]:
				_win(st, glass, hx, Vector3(sx * 2.7, y0 + 1.55, zf), 0, 1.4, 1.5, trim, shut, has_shut, _glow(rng), wins)
			for bx: float in [-2.4, 2.4]:
				_win(st, glass, hx, Vector3(bx, y0 + 1.55, bz - d * 0.5), 1, 1.3, 1.3, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(w * 0.5, y0 + 1.55, bz), 2, 1.3, 1.3, trim, shut, false, _glow(rng), [])
			_win(st, glass, hx, Vector3(-w * 0.5, y0 + 1.55, bz), 3, 1.3, 1.3, trim, shut, false, _glow(rng), [])
			# porch: wooden deck, four posts, rail, its own low roof, two steps
			var pd := 1.8
			var pz := zf + pd * 0.5
			var wood := Color("#8a6a4c")
			_b(st, Vector3(0, y0 - 0.06, pz), Vector3(w, 0.14, pd), wood)
			_b(st, Vector3(0, y0 * 0.5 - 0.08, pz), Vector3(w - 0.3, y0 - 0.1, pd - 0.2), wood.darkened(0.3))
			for px: float in [-w * 0.5 + 0.15, -1.1, 1.1, w * 0.5 - 0.15]:
				_b(st, Vector3(px, y0 + 1.25, zf + pd - 0.15), Vector3(0.16, 2.5, 0.16), trim)
			for sx: float in [-1.0, 1.0]:
				var rx := sx * (1.1 + (w * 0.5 - 0.15)) * 0.5
				var rl := w * 0.5 - 0.15 - 1.1
				_b(st, Vector3(rx, y0 + 0.85, zf + pd - 0.15), Vector3(rl, 0.08, 0.08), trim)
				_b(st, Vector3(rx, y0 + 0.3, zf + pd - 0.15), Vector3(rl, 0.06, 0.06), trim)
				var k := 0
				while k < 5:
					_b(st, Vector3(rx - rl * 0.5 + rl * (float(k) + 0.5) / 5.0, y0 + 0.55, zf + pd - 0.15), Vector3(0.05, 0.55, 0.05), trim)
					k += 1
			Props.vc_box(st, Vector3(w + 0.5, 0.12, pd + 0.55), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, y0 + 2.72, pz + 0.12)), roof)
			_b(st, Vector3(0, y0 * 0.75, zf + pd + 0.2), Vector3(1.8, y0 * 0.5, 0.4), STONE)
			_b(st, Vector3(0, y0 * 0.25, zf + pd + 0.55), Vector3(1.8, y0 * 0.5, 0.5), STONE)
			_roof(st, Transform3D(Basis(), Vector3(0, y0 + h, bz)), w, d, 2.9, false, roof, wall, trim, 0.4)
			# dormer window in the steep roof
			var dz := bz + 1.5
			_b(st, Vector3(0, y0 + h + 1.25, dz), Vector3(1.9, 1.5, 1.9), wall)
			_win(st, glass, hx, Vector3(0, y0 + h + 1.3, dz + 0.95), 0, 1.0, 0.9, trim, shut, false, _glow(rng), wins)
			_roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, y0 + h + 2.0, dz - 0.3)), 2.5, 1.9, 0.8, false, roof, wall, trim, 0.2)
			info["chimney"] = _chimney(st, Vector3(-2.6 * mir, y0 + h + 1.4, bz - 0.8), 2.3)
			size = Vector3(w, h, d + pd)
			info["door"] = Vector3(0, 0, zf)
			info["path_z"] = zf + pd + 0.8
			info["eaves"] = [[Vector3(-w * 0.5 - 0.25, y0 + 2.4, zf + pd + 0.42), Vector3(w * 0.5 + 0.25, y0 + 2.4, zf + pd + 0.42)]]
			info["drive_x"] = (w * 0.5 + 2.3) * mir
			info["porch"] = [w, zf + pd - 0.15, y0 + 0.85]
			col_size = Vector3(w, h + 2.0, d)
			col_c = Vector3(0, 0, bz)
		_:  # ---------------------------------------------------------------- row of three townhouses
			var uw := 4.5
			var d := 7.0
			var h := 5.8
			var zf := d * 0.5
			for u in 3:
				var ux := (float(u) - 1.0) * uw
				var uwall := Color(String(WALLS[(int(p.wall) + u * 3) % WALLS.size()]))
				var udoor := Color(String(DOORS[(int(p.door) + u * 3) % DOORS.size()]))
				_body(st, ux, 0.0, uw, d, h + 0.25 * float(u % 2), uwall, trim, u == 0, u == 2)
				var ddx := ux - 1.05 * mir
				_door(st, ddx, zf, udoor, trim)
				_win(st, glass, hx, Vector3(ux + 0.95 * mir, y0 + 1.5, zf), 0, 1.3, 1.5, trim, udoor.lerp(roof, 0.35), has_shut, _glow(rng), wins)
				for wx: float in [-1.0, 1.0]:
					_win(st, glass, hx, Vector3(ux + wx, y0 + 4.2, zf), 0, 1.0, 1.4, trim, udoor.lerp(roof, 0.35), false, _glow(rng), wins)
					_win(st, glass, hx, Vector3(ux + wx, y0 + 4.2, -zf), 1, 1.0, 1.4, trim, shut, false, _glow(rng), [])
				_win(st, glass, hx, Vector3(ux, y0 + 1.5, -zf), 1, 1.4, 1.4, trim, shut, false, _glow(rng), [])
				_roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(ux, y0 + h + 0.25 * float(u % 2), 0)), d, uw, 1.7, false, roof.lerp(uwall, 0.12 * float(u)), uwall, trim, 0.22)
			info["chimney"] = _chimney(st, Vector3(uw * 0.5, y0 + h + 0.3, -1.6), 2.0)
			_chimney(st, Vector3(-uw * 0.5, y0 + h + 0.3, -1.6), 2.0)
			size = Vector3(uw * 3.0, h, d)
			info["door"] = Vector3(-1.05 * mir, 0, zf)
			info["drive_x"] = (uw * 1.5 + 1.0) * mir
			info["units"] = 3
			info["eaves"] = [[Vector3(-uw * 1.5, y0 + h - 0.15, zf + 0.14), Vector3(uw * 1.5, y0 + h - 0.15, zf + 0.14)]]
			col_size = Vector3(uw * 3.0, h + 1.2, d)
	var mi := Props.vc_commit(st, house, 1.0, 380.0)
	mi.name = "Body"
	Props.collider_box(Vector3(col_size.x, col_size.y + 1.0, col_size.z), Transform3D(Basis(), col_c + Vector3(0, col_size.y * 0.5 - 0.5, 0)), house)
	info["size"] = size
	info["eave_y"] = y0 + size.y
	var door_v: Vector3 = info.door
	house.set_meta("home", {"n": n, "door": door_v, "floor_y": y0, "path_z": float(info.get("path_z", door_v.z + 1.65)), "drive_x": info.drive_x,
		"eaves": info.get("eaves", []), "windows": wins, "porch": info.get("porch", []), "units": info.get("units", 1)})
	return info


## One MeshInstance3D with every window pane collected in `glass` (warm glow as night falls).
static func commit_glass(glass: SurfaceTool, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "HomeGlass"
	mi.mesh = glass.commit()
	mi.material_override = glass_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 380.0 * Settings.view_scale()
	parent.add_child(mi)
	return mi


static func glass_mat() -> ShaderMaterial:
	if _glass_mat == null:
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = load("res://scripts/ext/homes/home_glass.gdshader")
	return _glass_mat


# ------------------------------------------------------------------------------------------------ parts
static func _glow(rng: RandomNumberGenerator) -> Color:
	var c := Color(String(GLOWS[rng.randi() % GLOWS.size()]))
	c.a = 1.0 if rng.randf() < 0.72 else 0.0   # alpha 1 = someone is home in this room tonight
	return c


static func _b(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	Props.vc_box(st, s, Transform3D(Basis(), c), col)


## Walls on a stone foundation with corner boards (cl / cr: put a board on the left / right corners).
static func _body(st: SurfaceTool, cx: float, cz: float, w: float, d: float, h: float, wall: Color, trim: Color, cl: bool = true, cr: bool = true) -> void:
	_b(st, Vector3(cx, FOUND_Y - 0.75, cz), Vector3(w + 0.14, 1.5, d + 0.14), STONE)
	_b(st, Vector3(cx, FOUND_Y + h * 0.5, cz), Vector3(w, h, d), wall)
	# clapboard shadow lines on the front and back
	var y := FOUND_Y + 0.5
	while y < FOUND_Y + h - 0.2:
		_b(st, Vector3(cx, y, cz), Vector3(w - 0.02, 0.035, d + 0.04), wall.darkened(0.1))
		y += 0.5
	for sx: float in [-1.0, 1.0]:
		if (sx < 0.0 and not cl) or (sx > 0.0 and not cr):
			continue
		for sz: float in [-1.0, 1.0]:
			_b(st, Vector3(cx + sx * w * 0.5, FOUND_Y + h * 0.5, cz + sz * d * 0.5), Vector3(0.2, h, 0.2), trim)


static func _door(st: SurfaceTool, x: float, zf: float, col: Color, trim: Color, stoop: bool = true) -> void:
	var y0 := FOUND_Y
	_b(st, Vector3(x, y0 + 1.11, zf + 0.01), Vector3(1.3, 2.26, 0.1), trim)
	_b(st, Vector3(x, y0 + 1.05, zf + 0.05), Vector3(1.02, 2.1, 0.1), col)
	_b(st, Vector3(x, y0 + 1.55, zf + 0.105), Vector3(0.62, 0.7, 0.02), col.darkened(0.18))
	_b(st, Vector3(x, y0 + 0.6, zf + 0.105), Vector3(0.62, 0.7, 0.02), col.darkened(0.18))
	_b(st, Vector3(x + 0.38, y0 + 1.05, zf + 0.13), Vector3(0.08, 0.08, 0.08), Color("#e0b84a"))
	if stoop:
		_b(st, Vector3(x, y0 * 0.5 - 0.2, zf + 0.6), Vector3(1.9, y0 + 0.4, 1.2), STONE)
		_b(st, Vector3(x, y0 * 0.25 - 0.2, zf + 1.4), Vector3(1.9, y0 * 0.5 + 0.4, 0.45), STONE)


## face: 0 front (+Z), 1 back (-Z), 2 right (+X), 3 left (-X). p = centre of the pane on the wall.
static func _win(st: SurfaceTool, glass: SurfaceTool, hx: Transform3D, p: Vector3, face: int, w: float, h: float, trim: Color, shut: Color, shutters: bool, glow: Color, out: Array) -> void:
	var ang: float = [0.0, PI, PI * 0.5, -PI * 0.5][face]
	var f := Transform3D(Basis(Vector3.UP, ang), p)
	Props.vc_box(st, Vector3(w + 0.24, h + 0.24, 0.1), f * Transform3D(Basis(), Vector3(0, 0, 0.02)), trim)
	Props.vc_box(st, Vector3(0.06, h, 0.03), f * Transform3D(Basis(), Vector3(0, 0, 0.09)), trim)
	Props.vc_box(st, Vector3(w, 0.06, 0.03), f * Transform3D(Basis(), Vector3(0, 0.08, 0.09)), trim)
	Props.vc_box(st, Vector3(w + 0.44, 0.09, 0.24), f * Transform3D(Basis(), Vector3(0, -h * 0.5 - 0.14, 0.1)), trim)
	if shutters:
		for sx: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.4, h + 0.12, 0.06), f * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.34), 0, 0.03)), shut)
	_pane(glass, hx, f * Transform3D(Basis(), Vector3(0, 0, 0.078)), w, h, glow)
	if face == 0:
		out.append(p + Vector3(0, -h * 0.5, 0.2))


## A glass rectangle (facing +Z of f) added to the shared glass mesh in the parent's space.
static func _pane(glass: SurfaceTool, hx: Transform3D, f: Transform3D, w: float, h: float, glow: Color) -> void:
	var x := hx * f
	var nrm := (x.basis * Vector3(0, 0, 1)).normalized()
	var a := x * Vector3(-w * 0.5, -h * 0.5, 0)
	var b := x * Vector3(w * 0.5, -h * 0.5, 0)
	var c := x * Vector3(w * 0.5, h * 0.5, 0)
	var d := x * Vector3(-w * 0.5, h * 0.5, 0)
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var pts := [a, b, c, d]
	for i: int in [0, 2, 1, 0, 3, 2]:
		glass.set_color(glow)
		glass.set_normal(nrm)
		glass.set_uv(uvs[i])
		glass.add_vertex(pts[i])


static func _chimney(st: SurfaceTool, base: Vector3, h: float) -> Vector3:
	_b(st, base + Vector3(0, h * 0.5 - 0.6, 0), Vector3(0.75, h + 1.2, 0.75), BRICK)
	_b(st, base + Vector3(0, h + 0.06, 0), Vector3(0.95, 0.14, 0.95), Color("#3a3f4a"))
	return base + Vector3(0, h + 0.15, 0)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3, two_sided: bool = false) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)
	if two_sided:
		for v: Vector3 in [a, c, b]:
			st.set_color(col.darkened(0.35))
			st.set_normal(-n)
			st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, hint: Vector3, two_sided: bool = false) -> void:
	_tri(st, a, b, c, col, hint, two_sided)
	_tri(st, a, c, d, col, hint, two_sided)


## Roof on a w (x) by d (z) box whose top centre is the origin of f; the ridge runs along x of f.
## hip = sloped on all four sides, otherwise a gable with wall-coloured triangles at both ends.
static func _roof(st: SurfaceTool, f: Transform3D, w: float, d: float, rise: float, hip: bool, roof: Color, wall: Color, trim: Color, o: float) -> void:
	var hw := w * 0.5 + o
	var hd := d * 0.5 + o
	var up := f.basis * Vector3.UP
	# eave board all round (closes the underside, reads as fascia)
	Props.vc_box(st, Vector3(hw * 2.0, 0.14, hd * 2.0), f * Transform3D(Basis(), Vector3(0, -0.02, 0)), trim)
	var y := 0.05
	var inset := minf(hd, hw * 0.8) if hip else 0.0
	var a1 := f * Vector3(-hw, y, hd)
	var a2 := f * Vector3(hw, y, hd)
	var b1 := f * Vector3(-hw, y, -hd)
	var b2 := f * Vector3(hw, y, -hd)
	var r1 := f * Vector3(-hw + inset, y + rise, 0)
	var r2 := f * Vector3(hw - inset, y + rise, 0)
	var fz := f.basis * Vector3(0, 0, 1)
	var fx := f.basis * Vector3(1, 0, 0)
	_quad(st, a1, a2, r2, r1, roof, up + fz * 0.3, not hip)
	_quad(st, b2, b1, r1, r2, roof, up - fz * 0.3, not hip)
	if hip:
		_tri(st, a2, b2, r2, roof, up + fx * 0.3)
		_tri(st, b1, a1, r1, roof, up - fx * 0.3)
	else:
		var gy := rise * (d * 0.5) / hd
		for sx: float in [-1.0, 1.0]:
			_tri(st, f * Vector3(sx * w * 0.5, 0.0, d * 0.5), f * Vector3(sx * w * 0.5, 0.0, -d * 0.5), f * Vector3(sx * w * 0.5, gy + 0.04, 0), wall, fx * sx)
			# barge boards along the sloping edges
			Props.vc_beam(st, f * Vector3(sx * hw, y - 0.03, hd), f * Vector3(sx * hw, y + rise - 0.03, 0), 0.14, trim)
			Props.vc_beam(st, f * Vector3(sx * hw, y - 0.03, -hd), f * Vector3(sx * hw, y + rise - 0.03, 0), 0.14, trim)
		Props.vc_beam(st, r1 + up * 0.02, r2 + up * 0.02, 0.16, roof.darkened(0.2))
