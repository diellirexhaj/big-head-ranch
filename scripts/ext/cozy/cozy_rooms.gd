class_name CozyRooms
extends RefCounted
## Cozy seat: one furnished interior, built on demand (docs/full/GAME_DESIGN.md 11, brief decision 4).
## build(family, n, info) gives a room node in its own frame: origin on the floor in the middle, the door in the
## +Z wall at x = 0 (you come in looking towards -Z). Families: "small house", "big house", "flat", "office",
## "shop", "workshop" and "furniture" (the Hearth & Home showroom). Every room comes from its number `n`: the
## layout (several per family), mirroring, palette and the bits on the shelves - so friends who walk into the same
## building get the same room. Cheap: the shell, trim and shelf stock are ONE vertex-colour mesh, furniture is
## the art seat's models joined per model (Props.load_static), two or three warm lights, no snow anywhere.

const ART := "res://assets/models/full/art/"
const BAKED := "res://assets/models/cartoon/tinytreats-baked-goods/"
const HOLI := "res://assets/models/cartoon/kaykit-holiday-bits/"
const CITY := "res://assets/models/cartoon/kaykit-city-builder-bits/"
const WALL_T := 0.16

## Palettes: wall, wainscot, floor, trim, rug, ceiling.
const PALETTES := [
	["#d8b77f", "#6e4a30", "#a5774b", "#f1e3c4", "#a8443a", "#8a6440"],   # honey wallpaper
	["#a9b98f", "#44583c", "#b98a55", "#efe5cc", "#8a3b34", "#8f6a45"],   # sage
	["#9fb3c4", "#34465e", "#9b7350", "#efe8da", "#c99a3e", "#7d5c3f"],   # cornflower
	["#e0c27a", "#7a3b33", "#a5774b", "#f6ecd2", "#2f4f7a", "#8a6440"],   # mustard
	["#cf9f8f", "#5a3d29", "#b98a55", "#f3e6da", "#3f6b55", "#7d5c3f"],   # rose
	["#b98a5c", "#5a3d29", "#7b5536", "#e8d6b4", "#a8443a", "#6e4a30"],   # log cabin
	["#c9b69a", "#2f5f6b", "#9a8c7c", "#f3ece0", "#b3362d", "#8f7a62"],   # greige and teal
	["#b7c4a4", "#6b4e3a", "#a87e56", "#f1e8d4", "#6e3f6b", "#86603f"],   # moss
]
const BOOK_COLS := ["#a8443a", "#2f4f7a", "#3f6b55", "#c99a3e", "#6e3f6b", "#e6d8bb", "#5a3d29", "#2f8a8a", "#d9702e", "#3a3f4a"]

## Size of a room by family: [width, depth, height].
const SIZES := {
	"small house": Vector3(9.0, 3.0, 7.5), "big house": Vector3(12.0, 3.2, 9.0), "flat": Vector3(8.5, 2.9, 7.0),
	"office": Vector3(12.0, 3.1, 8.5), "shop": Vector3(10.0, 3.6, 8.0), "workshop": Vector3(14.0, 4.6, 10.0),
	"furniture": Vector3(18.0, 3.8, 13.0), "lobby": Vector3(7.5, 3.2, 6.5),
}

var room: Node3D
var W := 9.0
var D := 7.5
var H := 3.0
var n := 0
var rng := RandomNumberGenerator.new()
var flip := 1.0                 # -1: the whole layout mirrored left / right
var pal: Array = []
var st: SurfaceTool
var glow_st: SurfaceTool        # emissive boxes (window panes, screens, bulbs)
var bodies: StaticBody3D
var family := ""
var kind := ""                  # a shop's or firm's trade ("bakery", "garage" ...)
var title := ""
var seats: Array = []           # [Vector3, yaw] where you can sit (CitySeat)
var tags: Array = []            # [Vector3, text] small labels (prices, shop name)
var models := 0                 # furniture pieces placed (tours count them)
var npc: Array = []             # [pos, yaw, role] where somebody stands (a shopkeeper, a resident)
var units: Array = []           # a block's stairwell: [pos in front of the flat's door, its name]
static var _aabbs: Dictionary = {}


## A finished room under a new Node3D (not yet in the tree). info: the lot's row (shop_kind, shop_name ...).
static func build(fam: String, num: int, info: Dictionary = {}) -> Node3D:
	var r := CozyRooms.new()
	return r._build(fam, num, info)


func _build(fam: String, num: int, info: Dictionary) -> Node3D:
	family = fam if SIZES.has(fam) else "small house"
	n = absi(num)
	rng.seed = hash("cozy_room_%d_%s" % [n, family])
	var sz: Vector3 = SIZES[family]
	W = sz.x
	H = sz.y
	D = sz.z
	if family in ["small house", "big house", "flat"]:
		W += float(rng.randi_range(0, 2)) * 0.5
		D += float(rng.randi_range(0, 2)) * 0.5
	# the room follows the building it is in (a little smaller than its outside, within sensible bounds)
	if info.get("size") is Vector3 and family in ["small house", "big house", "shop", "workshop", "office"]:
		var bs: Vector3 = info["size"]
		W = clampf(snappedf(bs.x - 1.2, 0.5), sz.x - 0.5, sz.x + 3.0)
		D = clampf(snappedf(bs.z - 1.2, 0.5), sz.z - 0.5, sz.z + 2.5)
	flip = -1.0 if rng.randf() < 0.5 else 1.0
	pal = PALETTES[rng.randi() % PALETTES.size()]
	kind = String(info.get("shop_kind", info.get("kind_name", "")))
	title = String(info.get("shop_name", info.get("building_name", "")))
	room = Node3D.new()
	room.name = "CozyRoom"
	st = Props.vc_begin()
	glow_st = Props.vc_begin()
	bodies = StaticBody3D.new()
	bodies.name = "Solid"
	bodies.collision_layer = 1
	bodies.collision_mask = 0
	room.add_child(bodies)
	match family:
		"small house", "big house":
			_house()
		"flat":
			_flat()
		"office":
			_office()
		"shop":
			_shop()
		"workshop":
			_workshop()
		"furniture":
			_showroom()
		"lobby":
			_lobby()
	Props.vc_commit(st, room, 0.0)
	var g := Props.vc_commit(glow_st, room, 0.0, 0.0, false)
	var gm := (Toon.mat(Color.WHITE, 0.0, 1.0) as Material).duplicate()
	if gm is ShaderMaterial:
		(gm as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
		(gm as ShaderMaterial).set_shader_parameter("emission_strength", 1.0)
	g.material_override = gm
	for s: Array in seats:
		CitySeat.add(room, s[0], float(s[1]))
	room.set_meta("models", models)
	room.set_meta("tags", tags)
	room.set_meta("npc", npc)
	room.set_meta("units", units)
	room.set_meta("n", n)
	room.set_meta("size", Vector3(W, H, D))
	return room


# ============================================================================== building blocks
func _c(hex: String) -> Color:
	return Color(hex)


## A coloured box (no collider).
func bx(size: Vector3, pos: Vector3, col: Color, yaw: float = 0.0) -> void:
	Props.vc_box(st, size, Transform3D(Basis(Vector3.UP, yaw), pos), col)


## A box you bump into.
func solid(size: Vector3, pos: Vector3, col: Color, yaw: float = 0.0) -> void:
	bx(size, pos, col, yaw)
	_shape(size, Transform3D(Basis(Vector3.UP, yaw), pos))


func glow(size: Vector3, pos: Vector3, col: Color, yaw: float = 0.0) -> void:
	Props.vc_box(glow_st, size, Transform3D(Basis(Vector3.UP, yaw), pos), col)


func _shape(size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	bodies.add_child(cs)


## x mirrored with the layout.
func fx(x: float) -> float:
	return x * flip


## A turn (quarter turns: 0 = the use side looks at +Z / the door, 1 = +X, 2 = -Z, 3 = -X) mirrored with the layout.
func ft(t: int) -> int:
	if flip > 0.0:
		return t
	return [0, 3, 2, 1][posmod(t, 4)]


static func _aabb_of(path: String) -> AABB:
	if _aabbs.has(path):
		return _aabbs[path]
	var a := AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
	var m := Props.load_static(path, 1.0, 0.0)
	if m != null:
		a = Props.bounds(m)
		m.free()
	_aabbs[path] = a
	return a


static func path_of(piece: String) -> String:
	if piece.begins_with("res://"):
		return piece
	return ART + "furn_" + piece + ".glb"


## A model at (x, z) (already mirrored by the caller or not: see put / wall), turned t quarter turns, standing
## on height y. Solid unless told. Returns its AABB in the room (for things that stand on it).
func place(piece: String, x: float, z: float, t: int, y: float = 0.0, hit: bool = true, scl: float = 1.0) -> AABB:
	var path := path_of(piece)
	var m := Props.load_static(path, scl, 0.0)
	if m == null:
		return AABB()
	var yaw := float(t) * PI * 0.5
	m.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scl), Vector3(x, y, z))
	room.add_child(m)
	models += 1
	var a := _aabb_of(path)
	var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scl)
	var wa := Transform3D(b, Vector3(x, y, z)) * a
	if hit and a.size.y > 0.12:
		_shape(Vector3(wa.size.x, wa.size.y, wa.size.z) - Vector3(0.06, 0, 0.06), Transform3D(Basis.IDENTITY, wa.get_center()))
	return wa


## A model in the layout's own numbers (x is mirrored with the layout).
func put(piece: String, x: float, z: float, t: int, y: float = 0.0, hit: bool = true) -> AABB:
	return place(piece, fx(x), z, ft(t), y, hit)


## A model with its back to a wall: side "N" (the back wall, -Z), "W" (-X), "E" (+X), "S" (the door wall, +Z);
## `along` = where along that wall (x for N / S, z for W / E). Mirrored with the layout.
func wall(piece: String, side: String, along: float, hit: bool = true, gap: float = 0.03) -> AABB:
	var a := _aabb_of(path_of(piece))
	var depth_back := -a.position.z          # from the origin to the back face (+Z is the use side)
	var s := side
	if flip < 0.0:
		s = {"W": "E", "E": "W"}.get(side, side)
	var inner := gap
	match s:
		"N":
			return place(piece, fx(along), -D * 0.5 + inner + depth_back, 0, 0.0, hit)
		"S":
			return place(piece, fx(along), D * 0.5 - inner - depth_back, 2, 0.0, hit)
		"W":
			return place(piece, -W * 0.5 + inner + depth_back, along, 1, 0.0, hit)
		_:
			return place(piece, W * 0.5 - inner - depth_back, along, 3, 0.0, hit)


## A seat to sit on (the player faces the way the seat looks).
func seat(pos: Vector3, t: int) -> void:
	seats.append([pos, float(t) * PI * 0.5])


func _sit_spots(_piece: String, a: AABB, t: int, count: int, seat_h: float) -> void:
	var yaw := float(t) * PI * 0.5
	var b := Basis(Vector3.UP, yaw)
	var c := a.get_center()
	var across := maxf(a.size.x, a.size.z)
	for i in count:
		var off := 0.0 if count == 1 else (float(i) - float(count - 1) * 0.5) * (across * 0.7 / float(count))
		var p := Vector3(c.x, seat_h, c.z) + b * Vector3(off, 0, 0.1)
		seat(p, t)


## The same as wall() + seats on it.
func wall_seat(piece: String, side: String, along: float, count: int, seat_h: float = 0.45) -> AABB:
	var a := wall(piece, side, along)
	var s := side
	if flip < 0.0:
		s = {"W": "E", "E": "W"}.get(side, side)
	var t: int = {"N": 0, "S": 2, "W": 1, "E": 3}[s]
	_sit_spots(piece, a, t, count, seat_h)
	return a


func put_seat(piece: String, x: float, z: float, t: int, count: int = 1, seat_h: float = 0.45) -> AABB:
	var a := put(piece, x, z, t)
	_sit_spots(piece, a, ft(t), count, seat_h)
	return a


# ============================================================================== the shell
## Floor, walls with wainscot and trim, ceiling, the door (inside) and the way out. windows: list of
## [side, along, width] (side as wall()).
func shell(floor_kind: String, windows: Array, beams: bool = false) -> void:
	var wallc := _c(pal[0]).lerp(Color("#e3b47c"), 0.22 if family != "workshop" else 0.1)
	var wains := _c(pal[1])
	var floorc := _c(pal[2])
	var trim := _c(pal[3])
	var ceil := _c(pal[5])
	# ---- floor
	solid(Vector3(W + 0.4, 0.2, D + 0.4), Vector3(0, -0.1, 0), floorc.darkened(0.25))
	match floor_kind:
		"planks":
			var pw := 0.24
			var k := 0
			var z := -D * 0.5
			while z < D * 0.5 - 0.01:
				var w := minf(pw, D * 0.5 - z)
				var shade := [0.0, 0.06, -0.05, 0.03, -0.08][(k * 7 + n) % 5] as float
				bx(Vector3(W, 0.02, w - 0.012), Vector3(0, 0.005, z + w * 0.5), floorc.lightened(shade) if shade > 0.0 else floorc.darkened(-shade))
				z += pw
				k += 1
		"tiles":
			var ts := 0.6
			var i := 0
			var x := -W * 0.5
			while x < W * 0.5 - 0.01:
				var z2 := -D * 0.5
				var j := 0
				while z2 < D * 0.5 - 0.01:
					var col := floorc if (i + j) % 2 == 0 else trim
					bx(Vector3(minf(ts, W * 0.5 - x) - 0.01, 0.02, minf(ts, D * 0.5 - z2) - 0.01), Vector3(x + minf(ts, W * 0.5 - x) * 0.5, 0.005, z2 + minf(ts, D * 0.5 - z2) * 0.5), col)
					z2 += ts
					j += 1
				x += ts
				i += 1
		"concrete":
			bx(Vector3(W, 0.02, D), Vector3(0, 0.005, 0), floorc)
			for i in int(W / 3.0):
				bx(Vector3(0.03, 0.022, D), Vector3(-W * 0.5 + 3.0 * float(i + 1), 0.006, 0), floorc.darkened(0.12))
		_:   # carpet
			bx(Vector3(W, 0.03, D), Vector3(0, 0.01, 0), floorc)
	# ---- walls (each a solid slab), wainscot, chair rail, skirting, crown
	var hw := W * 0.5
	var hd := D * 0.5
	var t := WALL_T
	solid(Vector3(W + t * 2.0, H, t), Vector3(0, H * 0.5, -hd - t * 0.5), wallc)
	solid(Vector3(t, H, D), Vector3(-hw - t * 0.5, H * 0.5, 0), wallc)
	solid(Vector3(t, H, D), Vector3(hw + t * 0.5, H * 0.5, 0), wallc)
	# the door wall: two pieces and a lintel round the doorway (1.2 wide, 2.3 high)
	var dw := 1.2
	var side_w := (W - dw) * 0.5
	solid(Vector3(side_w + t, H, t), Vector3(-hw + side_w * 0.5 - t * 0.5, H * 0.5, hd + t * 0.5), wallc)
	solid(Vector3(side_w + t, H, t), Vector3(hw - side_w * 0.5 + t * 0.5, H * 0.5, hd + t * 0.5), wallc)
	bx(Vector3(dw, H - 2.3, t), Vector3(0, 2.3 + (H - 2.3) * 0.5, hd + t * 0.5), wallc)
	# the door itself, shut (you leave through it with E): leaf, panels, knob, frame
	solid(Vector3(dw, 2.3, 0.08), Vector3(0, 1.15, hd + t + 0.02), wains.darkened(0.15))
	for py: float in [0.65, 1.65]:
		bx(Vector3(0.36, 0.7, 0.03), Vector3(-0.24, py, hd + t - 0.03), wains.lightened(0.08))
		bx(Vector3(0.36, 0.7, 0.03), Vector3(0.24, py, hd + t - 0.03), wains.lightened(0.08))
	bx(Vector3(0.07, 0.07, 0.08), Vector3(0.44, 1.05, hd + t - 0.06), Color("#d6b25a"))
	bx(Vector3(dw + 0.24, 0.12, 0.06), Vector3(0, 2.36, hd - 0.02), trim)
	for sx: float in [-1.0, 1.0]:
		bx(Vector3(0.12, 2.36, 0.06), Vector3(sx * (dw * 0.5 + 0.06), 1.18, hd - 0.02), trim)
	# a mat inside the door
	bx(Vector3(1.3, 0.025, 0.8), Vector3(0, 0.02, hd - 0.6), _c(pal[4]).darkened(0.2))
	if family in ["small house", "big house", "flat", "furniture"]:
		_wainscot(wains, trim, hw, hd)
	else:
		for s: Array in [[Vector3(W, 0.12, 0.03), Vector3(0, 0.06, -hd + 0.015)], [Vector3(0.03, 0.12, D), Vector3(-hw + 0.015, 0.06, 0)], [Vector3(0.03, 0.12, D), Vector3(hw - 0.015, 0.06, 0)]]:
			bx(s[0], s[1], wains)
	# crown moulding
	for s: Array in [[Vector3(W, 0.1, 0.06), Vector3(0, H - 0.05, -hd + 0.03)], [Vector3(0.06, 0.1, D), Vector3(-hw + 0.03, H - 0.05, 0)], [Vector3(0.06, 0.1, D), Vector3(hw - 0.03, H - 0.05, 0)], [Vector3(W, 0.1, 0.06), Vector3(0, H - 0.05, hd - 0.03)]]:
		bx(s[0], s[1], trim)
	# ---- ceiling (+ beams): boards in homes and shops
	solid(Vector3(W + 0.4, 0.2, D + 0.4), Vector3(0, H + 0.1, 0), ceil)
	if family in ["small house", "big house", "flat", "shop", "furniture"]:
		var zc := -hd
		var kb := 0
		while zc < hd - 0.01:
			bx(Vector3(W, 0.02, 0.2), Vector3(0, H - 0.005, zc + 0.11), ceil.lightened(0.05) if kb % 2 == 0 else ceil.darkened(0.06))
			zc += 0.22
			kb += 1
	_wall_texture(wallc, hw, hd)
	if beams:
		var bc := _c(pal[1]).darkened(0.1)
		var x := -hw + 1.2
		while x < hw - 0.6:
			bx(Vector3(0.18, 0.2, D), Vector3(x, H - 0.1, 0), bc)
			x += 1.8
	for wdef: Array in windows:
		window(String(wdef[0]), float(wdef[1]), float(wdef[2]))


## Something on every big wall so it never reads as a bare box: wallpaper stripes in homes, wooden boards in
## shops, ribbed metal in workshops, a dado line in offices. All in the one merged mesh.
func _wall_texture(wallc: Color, hw: float, hd: float) -> void:
	var style := "stripes"
	match family:
		"shop", "furniture":
			style = "boards"
		"workshop":
			style = "ribs"
		"office":
			style = "plain"
	if family in ["small house", "big house", "flat"] and n % 3 == 0:
		style = "boards"
	if style == "plain":
		return
	var y0 := 0.95 if family in ["small house", "big house", "flat", "furniture"] else 0.12
	var hh := H - y0 - 0.1
	var step := 0.3 if style == "stripes" else (0.22 if style == "boards" else 0.5)
	var wd := 0.08 if style == "stripes" else (0.012 if style == "boards" else 0.06)
	var col := wallc.darkened(0.09) if style == "stripes" else wallc.darkened(0.22)
	if style == "ribs":
		col = wallc.lightened(0.08)
	var x := -hw + step * 0.5
	while x < hw:
		bx(Vector3(wd, hh, 0.012), Vector3(x, y0 + hh * 0.5, -hd + 0.006), col)
		if absf(x) > 0.75:
			bx(Vector3(wd, hh, 0.012), Vector3(x, y0 + hh * 0.5, hd - 0.006), col)
		x += step
	var z := -hd + step * 0.5
	while z < hd:
		bx(Vector3(0.012, hh, wd), Vector3(-hw + 0.006, y0 + hh * 0.5, z), col)
		bx(Vector3(0.012, hh, wd), Vector3(hw - 0.006, y0 + hh * 0.5, z), col)
		z += step


func _wainscot(wains: Color, trim: Color, hw: float, hd: float) -> void:
	var wh := 0.95
	for s: Array in [[Vector3(W, wh, 0.03), Vector3(0, wh * 0.5, -hd + 0.015)], [Vector3(0.03, wh, D), Vector3(-hw + 0.015, wh * 0.5, 0)], [Vector3(0.03, wh, D), Vector3(hw - 0.015, wh * 0.5, 0)]]:
		bx(s[0], s[1], wains)
	var fw := (W - 1.2) * 0.5
	for sx: float in [-1.0, 1.0]:
		bx(Vector3(fw - 0.12, wh, 0.03), Vector3(sx * (0.6 + 0.12 + (fw - 0.12) * 0.5), wh * 0.5, hd - 0.015), wains)
	# rail and skirting
	for s: Array in [[Vector3(W, 0.06, 0.06), Vector3(0, wh, -hd + 0.03)], [Vector3(0.06, 0.06, D), Vector3(-hw + 0.03, wh, 0)], [Vector3(0.06, 0.06, D), Vector3(hw - 0.03, wh, 0)]]:
		bx(s[0], s[1], trim)
		bx(Vector3((s[0] as Vector3).x, 0.14, (s[0] as Vector3).z), Vector3((s[1] as Vector3).x, 0.07, (s[1] as Vector3).z), wains.darkened(0.3))


## A window in a wall: frame, cross bars, sill, curtains and the outside as a glowing pane (day / night).
func window(side: String, along: float, w: float) -> void:
	var s := side
	var a := along
	if flip < 0.0:
		s = {"W": "E", "E": "W"}.get(side, side)
		if side == "N" or side == "S":
			a = -along
	var hgt := 1.3
	var y := 1.55
	var trim := _c(pal[3])
	var sky := sky_colour()
	var inner := 0.0
	var xf := Transform3D()
	match s:
		"N":
			inner = -D * 0.5
			xf = Transform3D(Basis.IDENTITY, Vector3(a, 0, inner))
		"S":
			inner = D * 0.5
			xf = Transform3D(Basis(Vector3.UP, PI), Vector3(a, 0, inner))
		"W":
			xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5, 0, a))
		_:
			xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(W * 0.5, 0, a))
	# in the window's frame: +Z points into the room, the wall face is z = 0
	Props.vc_box(glow_st, Vector3(w, hgt, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0.012)), sky)
	# snow on the far sill and a fir silhouette outside (behind the pane, drawn dark)
	Props.vc_box(st, Vector3(w + 0.2, 0.08, 0.12), xf * Transform3D(Basis.IDENTITY, Vector3(0, y - hgt * 0.5 - 0.04, 0.07)), trim)
	Props.vc_box(st, Vector3(w + 0.14, 0.08, 0.05), xf * Transform3D(Basis.IDENTITY, Vector3(0, y + hgt * 0.5 + 0.04, 0.03)), trim)
	for sx: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.07, hgt + 0.16, 0.05), xf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + 0.035), y, 0.03)), trim)
	Props.vc_box(st, Vector3(0.04, hgt, 0.035), xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0.035)), trim)
	Props.vc_box(st, Vector3(w, 0.04, 0.035), xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0.035)), trim)
	Props.vc_box(glow_st, Vector3(w - 0.1, 0.1, 0.012), xf * Transform3D(Basis.IDENTITY, Vector3(0, y - hgt * 0.5 + 0.06, 0.024)), Color("#f4f8fb"))
	# two firs out in the snow, seen through the glass
	var fir := sky.darkened(0.55).lerp(Color("#2e4a48"), 0.6)
	for k in 2:
		var tx := (-0.28 + 0.5 * float(k) + 0.08 * float((n + k) % 3)) * w
		var base := y - hgt * 0.5 + 0.1
		for t in 3:
			var tw := 0.26 - 0.08 * float(t)
			Props.vc_box(st, Vector3(tw, 0.12, 0.006), xf * Transform3D(Basis.IDENTITY, Vector3(tx, base + 0.06 + 0.1 * float(t), 0.026)), fir)
	if family in ["small house", "big house", "flat"]:
		var cc := _c(pal[4]).lightened(0.15)
		for sx: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.32, hgt + 0.45, 0.05), xf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + 0.2), y - 0.12, 0.09)), cc)
		Props.vc_box(st, Vector3(w + 0.9, 0.05, 0.05), xf * Transform3D(Basis.IDENTITY, Vector3(0, y + hgt * 0.5 + 0.2, 0.1)), Color("#5a3d29"))


## The outside seen through a window, from the game clock when the room is built.
static func sky_colour() -> Color:
	var h := fmod(Game.minutes / 60.0, 24.0)
	var day := smoothstep(6.0, 8.0, h) * (1.0 - smoothstep(16.5, 18.5, h))
	return Color("#1b2850").lerp(Color("#b9d3ea"), day)


## A warm light (a real one) plus a glowing bulb under a shade hanging from the ceiling.
func lamp(x: float, z: float, energy: float = 1.5, rng_m: float = 0.0, pendant: bool = true) -> void:
	var px := fx(x)
	if pendant:
		bx(Vector3(0.02, 0.6, 0.02), Vector3(px, H - 0.3, z), Color("#2b2620"))
		bx(Vector3(0.34, 0.05, 0.34), Vector3(px, H - 0.62, z), Color("#b08a4a"))
		bx(Vector3(0.42, 0.14, 0.42), Vector3(px, H - 0.71, z), Color("#f1e3c4"))
		glow(Vector3(0.22, 0.07, 0.22), Vector3(px, H - 0.8, z), Color("#ffd98f"))
	var l := OmniLight3D.new()
	l.light_color = Color("#ffc98a")
	l.light_energy = energy * 0.6
	l.omni_range = rng_m if rng_m > 0.0 else maxf(W, D) * 0.8
	l.omni_attenuation = 0.9
	l.shadow_enabled = false
	l.position = Vector3(px, H - 1.0, z)
	room.add_child(l)


## An inner wall along X at z (doorway of 1.1 m at door_x), from x0 to x1 (layout numbers, mirrored).
func partition_x(z: float, x0: float, x1: float, door_x: float) -> void:
	var a := minf(fx(x0), fx(x1))
	var b := maxf(fx(x0), fx(x1))
	var d := fx(door_x)
	var wc := _c(pal[0]).darkened(0.04)
	if d - 0.55 > a:
		solid(Vector3(d - 0.55 - a, H, 0.12), Vector3((a + d - 0.55) * 0.5, H * 0.5, z), wc)
	if b > d + 0.55:
		solid(Vector3(b - d - 0.55, H, 0.12), Vector3((b + d + 0.55) * 0.5, H * 0.5, z), wc)
	bx(Vector3(1.1, H - 2.25, 0.12), Vector3(d, 2.25 + (H - 2.25) * 0.5, z), wc)
	var trim := _c(pal[3])
	_inner_dress(Vector2(a, d - 0.6), Vector2(d + 0.6, b), z, true)
	bx(Vector3(1.3, 0.1, 0.16), Vector3(d, 2.27, z), trim)
	for sx: float in [-1.0, 1.0]:
		bx(Vector3(0.1, 2.27, 0.16), Vector3(d + sx * 0.6, 1.135, z), trim)


## Wainscot, rail and wallpaper stripes on both faces of an inner wall (two runs beside its doorway).
## along_x: the wall runs along X at `at` (z); else along Z at `at` (x).
func _inner_dress(r1: Vector2, r2: Vector2, at: float, along_x: bool) -> void:
	var wains := _c(pal[1])
	var trim := _c(pal[3])
	var stripe := _c(pal[0]).darkened(0.09)
	for r: Vector2 in [r1, r2]:
		var ln := r.y - r.x
		if ln < 0.1:
			continue
		var mid := (r.x + r.y) * 0.5
		for side: float in [-1.0, 1.0]:
			var off := side * 0.065
			if along_x:
				bx(Vector3(ln, 0.95, 0.02), Vector3(mid, 0.475, at + off), wains)
				bx(Vector3(ln, 0.06, 0.04), Vector3(mid, 0.95, at + off), trim)
			else:
				bx(Vector3(0.02, 0.95, ln), Vector3(at + off, 0.475, mid), wains)
				bx(Vector3(0.04, 0.06, ln), Vector3(at + off, 0.95, mid), trim)
			var k := r.x + 0.15
			while k < r.y - 0.05:
				if along_x:
					bx(Vector3(0.08, H - 1.1, 0.012), Vector3(k, 0.95 + (H - 1.1) * 0.5, at + side * 0.062), stripe)
				else:
					bx(Vector3(0.012, H - 1.1, 0.08), Vector3(at + side * 0.062, 0.95 + (H - 1.1) * 0.5, k), stripe)
				k += 0.3


## An inner wall along Z at x (doorway at door_z), from z0 to z1.
func partition_z(x: float, z0: float, z1: float, door_z: float) -> void:
	var px := fx(x)
	var wc := _c(pal[0]).darkened(0.04)
	if door_z - 0.55 > z0:
		solid(Vector3(0.12, H, door_z - 0.55 - z0), Vector3(px, H * 0.5, (z0 + door_z - 0.55) * 0.5), wc)
	if z1 > door_z + 0.55:
		solid(Vector3(0.12, H, z1 - door_z - 0.55), Vector3(px, H * 0.5, (z1 + door_z + 0.55) * 0.5), wc)
	bx(Vector3(0.12, H - 2.25, 1.1), Vector3(px, 2.25 + (H - 2.25) * 0.5, door_z), wc)
	var trim := _c(pal[3])
	_inner_dress(Vector2(z0, door_z - 0.6), Vector2(door_z + 0.6, z1), px, false)
	bx(Vector3(0.16, 0.1, 1.3), Vector3(px, 2.27, door_z), trim)
	for sz: float in [-1.0, 1.0]:
		bx(Vector3(0.16, 2.27, 0.1), Vector3(px, 1.135, door_z + sz * 0.6), trim)


## A rug (the art seat's three, or a plain coloured one).
func rug(x: float, z: float, t: int = 0) -> void:
	var r := ["rug_braided", "rug_stripe", "rug_patch"][(n / 3) % 3] as String
	put(r, x, z, t, 0.012, false)


## A picture frame on a wall (layout numbers): a coloured canvas in a wooden frame.
func picture(side: String, along: float, y: float = 1.65, w: float = 0.7, h: float = 0.5) -> void:
	var s := side
	var a := along
	if flip < 0.0:
		s = {"W": "E", "E": "W"}.get(side, side)
		if side == "N" or side == "S":
			a = -along
	var xf := Transform3D()
	match s:
		"N":
			xf = Transform3D(Basis.IDENTITY, Vector3(a, y, -D * 0.5))
		"S":
			xf = Transform3D(Basis(Vector3.UP, PI), Vector3(a, y, D * 0.5))
		"W":
			xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5, y, a))
		_:
			xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(W * 0.5, y, a))
	var c1 := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()])
	var c2 := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()])
	Props.vc_box(st, Vector3(w + 0.08, h + 0.08, 0.04), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02)), Color("#5a3d29"))
	Props.vc_box(st, Vector3(w, h, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.045)), Color("#e9dcc0"))
	# a little painted landscape: sky, hills, a house
	Props.vc_box(st, Vector3(w - 0.08, h * 0.45, 0.01), xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.18, 0.058)), Color("#9fc0d8"))
	Props.vc_box(st, Vector3(w - 0.08, h * 0.35, 0.01), xf * Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.2, 0.058)), c1.lightened(0.2))
	Props.vc_box(st, Vector3(w * 0.2, h * 0.22, 0.01), xf * Transform3D(Basis.IDENTITY, Vector3(w * 0.15, -h * 0.05, 0.062)), c2)


## A shelf unit against a wall with stock: style "books", "jars", "boxes", "bread", "gifts", "tools", "clothes".
func shelf_unit(side: String, along: float, width: float, height: float, style: String, depth: float = 0.45) -> void:
	var s := side
	var a := along
	if flip < 0.0:
		s = {"W": "E", "E": "W"}.get(side, side)
		if side == "N" or side == "S":
			a = -along
	var xf := Transform3D()
	match s:
		"N":
			xf = Transform3D(Basis.IDENTITY, Vector3(a, 0, -D * 0.5))
		"S":
			xf = Transform3D(Basis(Vector3.UP, PI), Vector3(a, 0, D * 0.5))
		"W":
			xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5, 0, a))
		_:
			xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(W * 0.5, 0, a))
	var wood := _c(pal[1]).lightened(0.05)
	var back := wood.darkened(0.25)
	var dd := depth
	Props.vc_box(st, Vector3(width, height, 0.03), xf * Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5, 0.03)), back)
	for sx: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.05, height, dd), xf * Transform3D(Basis.IDENTITY, Vector3(sx * (width * 0.5 - 0.025), height * 0.5, dd * 0.5 + 0.02)), wood)
	_shape(Vector3(width, height, dd), xf * Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5, dd * 0.5 + 0.02)))
	var levels := maxi(2, int(height / 0.42))
	var gap := (height - 0.1) / float(levels)
	for i in levels + 1:
		var y := 0.06 + float(i) * gap
		Props.vc_box(st, Vector3(width - 0.1, 0.035, dd), xf * Transform3D(Basis.IDENTITY, Vector3(0, y, dd * 0.5 + 0.02)), wood)
		if i < levels:
			_stock(xf, width - 0.14, y + 0.02, gap - 0.06, dd, style)


## Things on one shelf board (in the shelf's frame: x across, y = board top, z out of the wall).
func _stock(xf: Transform3D, width: float, y: float, room_h: float, dd: float, style: String) -> void:
	var x := -width * 0.5
	match style:
		"books":
			while x < width * 0.5 - 0.05:
				var bw := rng.randf_range(0.035, 0.07)
				var bh := minf(room_h, rng.randf_range(0.2, 0.32))
				if rng.randf() < 0.08:
					x += 0.12
					continue
				Props.vc_box(st, Vector3(bw, bh, dd * 0.7), xf * Transform3D(Basis.IDENTITY, Vector3(x + bw * 0.5, y + bh * 0.5, dd * 0.4 + 0.02)), _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()]))
				x += bw + 0.004
		"jars":
			while x < width * 0.5 - 0.12:
				var c := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()])
				Props.vc_box(st, Vector3(0.09, 0.13, 0.09), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.06, y + 0.065, dd * 0.5)), c.lightened(0.35))
				Props.vc_box(st, Vector3(0.1, 0.03, 0.1), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.06, y + 0.145, dd * 0.5)), c.darkened(0.2))
				x += 0.13
		"pots":
			while x < width * 0.5 - 0.12:
				var pc := _c(["#c0703f", "#a8443a", "#d9b48a", "#3f6b55", "#2f4f7a", "#e6d8bb"][rng.randi() % 6])
				var ph := minf(room_h, rng.randf_range(0.12, 0.3))
				var pw := rng.randf_range(0.12, 0.2)
				Props.vc_box(st, Vector3(pw, ph, pw), xf * Transform3D(Basis.IDENTITY, Vector3(x + pw * 0.5 + 0.02, y + ph * 0.5, dd * 0.5)), pc)
				Props.vc_box(st, Vector3(pw * 0.7, 0.03, pw * 0.7), xf * Transform3D(Basis.IDENTITY, Vector3(x + pw * 0.5 + 0.02, y + ph + 0.015, dd * 0.5)), pc.darkened(0.25))
				x += pw + 0.07
		"clothes":
			while x < width * 0.5 - 0.1:
				var c := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()])
				Props.vc_box(st, Vector3(0.22, 0.07, dd * 0.75), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.12, y + 0.035, dd * 0.45)), c)
				Props.vc_box(st, Vector3(0.22, 0.06, dd * 0.75), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.12, y + 0.1, dd * 0.45)), c.lightened(0.15))
				x += 0.27
		"tools":
			while x < width * 0.5 - 0.15:
				var c := _c(["#c8362d", "#2c4a7a", "#e0a43a", "#3a3f4a", "#2f6b4a"][rng.randi() % 5])
				Props.vc_box(st, Vector3(0.24, 0.16, 0.2), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.13, y + 0.08, dd * 0.5)), c)
				Props.vc_box(st, Vector3(0.1, 0.03, 0.04), xf * Transform3D(Basis.IDENTITY, Vector3(x + 0.13, y + 0.175, dd * 0.5)), Color("#2b2f36"))
				x += 0.3
		_:   # boxes and tins
			while x < width * 0.5 - 0.1:
				var bw := rng.randf_range(0.14, 0.26)
				var bh := minf(room_h, rng.randf_range(0.1, 0.24))
				var c := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()]).lightened(0.1)
				Props.vc_box(st, Vector3(bw, bh, dd * 0.6), xf * Transform3D(Basis.IDENTITY, Vector3(x + bw * 0.5, y + bh * 0.5, dd * 0.45)), c)
				Props.vc_box(st, Vector3(bw * 0.6, bh * 0.35, 0.005), xf * Transform3D(Basis.IDENTITY, Vector3(x + bw * 0.5, y + bh * 0.5, dd * 0.75 + 0.003)), Color("#f3ead6"))
				x += bw + 0.02


# ============================================================================== houses
func _house() -> void:
	var big := family == "big house"
	var v := rng.randi() % 4
	var hd := D * 0.5
	var hw := W * 0.5
	var fl := "planks" if v != 2 else "carpet"
	var wins := [["N", (-hw * 0.8) if big else (hw * 0.45), 1.3], ["E", -hd + 1.5, 1.1], ["S", 2.4, 1.2]]
	shell(fl, wins, v == 0 or v == 3)
	# the back third is the bedroom behind a wall with a doorway (big houses: two bedrooms)
	var bz := -hd + 3.0
	partition_x(bz, -hw, hw, hw * 0.55)
	if big:
		partition_z(-0.6, -hd, bz, -hd + 1.6)
	# ---- bedroom(s)
	var bed := "double_bed" if (n % 3) != 0 else "single_bed"
	wall(bed, "N", -hw * 0.5 + 0.2 if big else -hw * 0.25)
	wall("nightstand", "N", -hw * 0.5 + 1.35 if big else -hw * 0.25 + 1.25, true)
	put("bedside_lamp", -hw * 0.5 + 1.35 if big else -hw * 0.25 + 1.25, -hd + 0.35, 0, 0.62, false)
	var bedx := -hw * 0.5 + 0.2 if big else -hw * 0.25
	picture("N", bedx, 1.95, 0.8, 0.5)
	if bed == "double_bed" and bedx - 1.3 > -hw + 0.9:
		wall("nightstand", "N", bedx - 1.25, true)
	wall("wardrobe", "W", -hd + 1.0 if big else -hd + 1.2)
	if not big:
		wall("chest", "N", hw - 1.3)
		if n % 2 == 0:
			wall("dog_bed", "E", -hd + 1.2, false)
	else:
		wall("bunk_bed" if n % 2 == 0 else "single_bed", "N", hw * 0.35)
		wall("chest", "E", -hd + 2.2)
		lamp(hw * 0.4, -hd + 1.5, 0.9, 5.0, false)
	lamp(-hw * 0.45, -hd + 1.5, 0.9, 5.0, false)
	# ---- living room (the front two thirds): stove, sofa, armchair, rug, lamp, radio, shelf, tree
	var lz := (bz + hd) * 0.5
	wall("wood_stove", "W", lz - 0.3)
	_stove_glow(-hw + 0.5, lz - 0.3)
	wall("firewood_rack", "W", bz + 0.85, false)
	var kx := hw * 0.55
	match v:
		0, 2:
			rug(-hw * 0.25, lz - 0.1, 1)
			put_seat("sofa", -hw * 0.25 + 1.5, lz - 0.1, 3, 3)
			put("coffee_table", -hw * 0.25, lz - 0.1, 1)
			put_seat("armchair", -hw * 0.25 - 0.1, lz + 1.35, 2, 1)
			put("radio", -hw * 0.25, lz - 0.1, 1, 0.42, false)
			put("bookshelf", -hw + 1.45, bz + 0.3, 0)
		_:
			rug(-hw * 0.15, lz + 0.1, 0)
			put_seat("sofa", -hw * 0.15, bz + 0.6, 0, 3)
			put("coffee_table", -hw * 0.15, lz + 0.15, 0)
			put_seat("rocking_chair", -hw + 1.45, lz - 0.45, 1, 1, 0.44)
			put("radio", -hw * 0.15 + 0.3, lz + 0.15, 0, 0.42, false)
	wall("floor_lamp", "S", -hw + 1.75, false)
	# a Christmas tree in the corner (most homes), stockings by the door, a clock, a picture
	if n % 4 != 1:
		put("christmas_tree", -hw + 0.75, hd - 1.0, 0)
		fairy_lights(bz + 0.08, hd - 0.05)
	else:
		put("potted_fir", -hw + 0.55, hd - 0.6, 0)
	wall("stockings", "S", -1.45, false)
	wall("coat_hooks", "S", 1.35, false)
	wall("wall_clock", "W", bz + 0.85, false)
	picture("E", lz + 0.4)
	# ---- kitchen (front right): cook stove and counter along the right wall, pantry by the door, a table
	wall("cook_stove", "E", bz + 0.72)
	wall("counter_sink", "E", bz + 2.15)
	wall("pantry_shelf", "S", hw - 0.95)
	var tz := lz + 0.35
	put("table", kx - 0.75, tz, 0)
	put_seat("chair", kx - 0.75, tz - 0.62, 0, 1)
	put_seat("chair", kx - 0.75, tz + 0.62, 2, 1)
	if big:
		put_seat("chair", kx - 1.8, tz, 1, 1)
		wall("cold_box", "S", hw - 2.3)
	if n % 3 != 2:
		npc = [Vector3(fx(kx + 0.55), 0.0, tz + 1.2), PI * 0.8 * (1.0 if flip > 0.0 else -1.0), "home"]
	lamp(-hw * 0.3, lz, 1.5)
	lamp(hw * 0.45, lz, 1.2)


## A string of little coloured bulbs under the ceiling along both side walls, from z0 to z1.
func fairy_lights(z0: float, z1: float) -> void:
	var cols := [Color("#ffcf6a"), Color("#e8553f"), Color("#5fbf6a"), Color("#5f8fe0"), Color("#fff2c8")]
	for sx: float in [-1.0, 1.0]:
		var z := z0
		var k := 0
		while z < z1:
			var sag := 0.08 * sin(fposmod(z - z0, 0.9) / 0.9 * PI)
			glow(Vector3(0.05, 0.07, 0.05), Vector3(sx * (W * 0.5 - 0.06), H - 0.2 - sag, z), cols[(k + n) % cols.size()])
			z += 0.3
			k += 1


## A small warm glow and light in a stove's firebox.
func _stove_glow(x: float, z: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color("#ff9a4a")
	l.light_energy = 1.1
	l.omni_range = 3.5
	l.shadow_enabled = false
	l.position = Vector3(fx(x) + 0.3 * flip, 0.5, z)
	room.add_child(l)


func _flat() -> void:
	var hd := D * 0.5
	var hw := W * 0.5
	var v := rng.randi() % 3
	shell("planks" if v != 1 else "carpet", [["N", hw * 0.3, 1.4], ["W", -0.6, 1.1]], false)
	# a bathroom box in the back corner, the bed beside it
	partition_z(hw - 2.4, -hd, -hd + 2.3, -hd + 1.7)
	partition_x(-hd + 2.3, hw - 2.4, hw, hw - 1.2)
	if v != 2:
		put("bathtub", hw - 1.2, -hd + 0.55, 0)
		wall("wash_stand", "E", -hd + 1.75)
	else:
		wall("wash_stand", "E", -hd + 1.0)
	wall("double_bed" if v != 1 else "single_bed", "N", -hw * 0.25)
	wall("nightstand", "N", -hw * 0.25 + 1.25)
	put("bedside_lamp", -hw * 0.25 + 1.25, -hd + 0.35, 0, 0.62, false)
	wall("wardrobe", "W", -hd + 0.9)
	# the living corner
	rug(-hw * 0.3, 0.9, 0)
	put_seat("sofa", -hw * 0.3, 0.1, 0, 3)
	put("coffee_table", -hw * 0.3, 1.1, 0)
	put("radio", -hw * 0.3 + 0.3, 1.1, 0, 0.42, false)
	wall("floor_lamp", "W", 1.2, false)
	wall("bookshelf", "S", -hw + 1.3)
	# kitchenette and table by the window side
	wall("counter_sink", "E", 0.4)
	wall("cook_stove", "E", 1.9 if hd > 3.3 else -0.6)
	put("table", hw - 2.2, 1.4, 0)
	put_seat("chair", hw - 2.85, 1.4, 1, 1)
	put_seat("chair", hw - 1.55, 1.4, 3, 1)
	if n % 3 == 0:
		put("christmas_tree", -hw + 0.7, hd - 1.15, 0)
	else:
		put("potted_fir", -hw + 0.5, hd - 0.5, 0)
	picture("N", -hw * 0.25, 1.85, 0.9, 0.55)
	wall("coat_hooks", "S", 1.4, false)
	if n % 2 == 0:
		npc = [Vector3(fx(hw - 2.2), 0.0, 2.45), 0.0, "home"]
	lamp(-hw * 0.3, 0.6, 1.4)
	lamp(hw * 0.4, 0.8, 1.1)
	lamp(-hw * 0.25, -hd + 1.2, 0.8, 4.5, false)


# ============================================================================== work places
func _office() -> void:
	var hd := D * 0.5
	var hw := W * 0.5
	pal = [["#dcd3c0", "#56606b", "#6f7f93", "#f4efe4", "#2c4a7a", "#efe9dc"], ["#e3d2b4", "#6b4e3a", "#7d6b58", "#fbf3e2", "#2f6b4a", "#f1e8d6"]][n % 2]
	shell("carpet", [["N", -hw * 0.5, 1.6], ["N", hw * 0.5, 1.6], ["W", 0.0, 1.4]], false)
	# reception desk by the door, a glass meeting corner at the back, rows of desks
	solid(Vector3(2.2, 1.05, 0.6), Vector3(fx(-hw + 2.2), 0.525, hd - 1.9), _c(pal[1]))
	bx(Vector3(2.3, 0.05, 0.7), Vector3(fx(-hw + 2.2), 1.07, hd - 1.9), _c(pal[3]))
	npc = [Vector3(fx(-hw + 2.2), 0.0, hd - 2.65), PI, "office"]
	for row in 2:
		for col in 3:
			var x := -hw + 2.0 + float(col) * 2.6
			var z := -hd + 1.6 + float(row) * 2.3
			if row == 1 and col == 0:
				continue
			var a := put("desk", x, z, 0)
			put_seat("chair", x, z + 0.75, 2, 1)
			# a screen on the desk
			var top := a.end.y
			bx(Vector3(0.5, 0.32, 0.04), Vector3(fx(x), top + 0.24, z - 0.1), Color("#2b2f36"))
			glow(Vector3(0.44, 0.26, 0.01), Vector3(fx(x), top + 0.24, z - 0.075), Color("#9fd0e8"))
			bx(Vector3(0.05, 0.1, 0.05), Vector3(fx(x), top + 0.05, z - 0.12), Color("#2b2f36"))
	for i in 3:
		solid(Vector3(0.5, 1.3, 0.6), Vector3(fx(hw - 0.4), 0.65, -hd + 0.6 + float(i) * 0.55), Color("#8d99a6"))
		bx(Vector3(0.2, 0.03, 0.02), Vector3(fx(hw - 0.66), 1.0, -hd + 0.6 + float(i) * 0.55), Color("#2b2f36"))
	wall("map_board", "E", 1.8, false)
	wall("bookshelf", "W", -hd + 1.2)
	# a meeting table at the side, a waiting sofa by the door, rugs under the desks
	if W >= 11.5:
		put("table", hw - 2.4, 0.4, 1)
		put_seat("chair", hw - 3.05, 0.0, 1, 1)
		put_seat("chair", hw - 3.05, 0.8, 1, 1)
		put_seat("chair", hw - 1.75, 0.0, 3, 1)
		put_seat("chair", hw - 1.75, 0.8, 3, 1)
	wall_seat("sofa", "S", 2.6, 3)
	bx(Vector3(7.6, 0.02, 4.6), Vector3(fx(-hw + 4.6), 0.02, -hd + 2.75), _c(pal[4]).lightened(0.3))
	put("potted_fir", hw - 0.5, hd - 0.5, 0)
	put("potted_fir", -hw + 0.5, -hd + 0.5, 0)
	# water cooler
	solid(Vector3(0.36, 1.0, 0.36), Vector3(fx(hw - 0.5), 0.5, hd - 1.6), Color("#e9e9e4"))
	glow(Vector3(0.28, 0.38, 0.28), Vector3(fx(hw - 0.5), 1.2, hd - 1.6), Color("#8fc8ea"))
	wall("wall_clock", "N", 0.0, false)
	for x: float in [-hw * 0.5, hw * 0.5]:
		for z: float in [-hd * 0.4, hd * 0.4]:
			glow(Vector3(1.2, 0.05, 0.3), Vector3(x, H - 0.03, z), Color("#fff4dc"))
	lamp(-hw * 0.5, 0.0, 1.5, 0.0, false)
	lamp(hw * 0.5, 0.0, 1.5, 0.0, false)


## A shop stocked to its name: counter with a till, shelves of what it sells, a display table.
func _shop() -> void:
	var hd := D * 0.5
	var hw := W * 0.5
	var theme := shop_theme(kind)
	var floor_k := "tiles" if theme in ["bread", "cafe", "jars"] else "planks"
	shell(floor_k, [["S", -hw * 0.55, 1.9], ["S", hw * 0.55, 1.9]], false)
	# the counter across the back left, the till, a bell; the shopkeeper's side is behind it
	var cx := -hw * 0.35
	var cz := -hd + 1.7
	var cc := _c(pal[1])
	solid(Vector3(3.2, 1.0, 0.7), Vector3(fx(cx), 0.5, cz), cc)
	bx(Vector3(3.35, 0.06, 0.8), Vector3(fx(cx), 1.03, cz), _c(pal[3]).darkened(0.15))
	bx(Vector3(3.1, 0.7, 0.02), Vector3(fx(cx), 0.5, cz + 0.36), cc.lightened(0.12))
	bx(Vector3(0.42, 0.22, 0.32), Vector3(fx(cx - 0.9), 1.17, cz), Color("#3a3f4a"))
	glow(Vector3(0.3, 0.12, 0.02), Vector3(fx(cx - 0.9), 1.24, cz + 0.15), Color("#a8e0b0"))
	bx(Vector3(0.1, 0.08, 0.1), Vector3(fx(cx + 0.9), 1.1, cz), Color("#d6b25a"))
	npc = [Vector3(fx(cx), 0.0, cz - 0.75), PI, "shop"]
	# a rug before the counter, a garland of lights, shelves along the walls by the trade
	bx(Vector3(2.6, 0.02, 1.6), Vector3(fx(cx), 0.012, cz + 1.6), _c(pal[4]).lightened(0.1))
	bx(Vector3(2.3, 0.022, 1.3), Vector3(fx(cx), 0.014, cz + 1.6), _c(pal[4]).darkened(0.1))
	fairy_lights(-hd + 0.3, hd - 0.3)
	var side := ["boxes", "jars", "books", "clothes", "tools", "jars", "boxes", "jars"][n % 8] as String
	match theme:
		"bread", "cafe":
			shelf_unit("N", -hw * 0.35, 3.0, 2.0, "jars")
			shelf_unit("W", -0.6, 3.4, 1.8, "jars")
			_baked_on_counter(cx, cz)
			for i in 3:
				var tx := hw * 0.45
				var tz := -hd + 1.5 + float(i) * 1.9
				if tz > hd - 1.5:
					break
				put("table", tx, tz, 1)
				put_seat("chair", tx - 0.62, tz, 1, 1)
				put_seat("chair", tx + 0.62, tz, 3, 1)
		"books":
			shelf_unit("N", -hw * 0.35, 3.2, 2.4, "books")
			shelf_unit("N", hw * 0.45, 3.2, 2.4, "books")
			shelf_unit("E", 0.4, 4.0, 2.2, "books")
			shelf_unit("W", 0.4, 3.6, 2.2, "books")
			_display_table(hw * 0.1, 1.0, "books")
			put_seat("armchair", hw * 0.5, hd - 1.4, 3, 1)
		"clothes":
			shelf_unit("N", -hw * 0.35, 3.0, 2.2, "clothes")
			shelf_unit("W", 0.2, 3.6, 1.9, "clothes")
			for i in 2:
				_clothes_rail(hw * 0.3, -1.0 + float(i) * 2.2)
			wall("wardrobe", "E", 1.6)
			_display_table(-hw * 0.2, 1.3, "clothes")
		"plants":
			shelf_unit("N", -hw * 0.35, 3.0, 1.6, "jars")
			shelf_unit("W", 0.2, 3.6, 1.4, "jars")
			for i in 7:
				put("potted_fir", hw * 0.05 + float(i % 4) * 1.0, -1.6 + float(i / 4) * 1.6, 0)
			_display_table(-hw * 0.3, 1.3, "plants")
		"tools":
			shelf_unit("N", -hw * 0.35, 3.0, 2.4, "tools")
			shelf_unit("E", 0.0, 4.4, 2.4, "tools")
			shelf_unit("W", 0.4, 3.6, 2.2, "boxes")
			put("workbench", hw * 0.25, 1.0, 2)
		"pots":
			shelf_unit("N", -hw * 0.35, 3.0, 2.2, "pots")
			shelf_unit("W", 0.4, 3.6, 2.0, "pots")
			shelf_unit("E", 0.4, 3.6, 2.0, "pots")
			_display_table(hw * 0.15, 1.1, "pots")
			# the potter's wheel with a pot on it, a stool, a clay bin
			var wx := hw * 0.3
			solid(Vector3(0.7, 0.55, 0.7), Vector3(fx(wx), 0.275, -1.3), Color("#8a6440"))
			_cyl(Vector3(fx(wx), 0.6, -1.3), 0.32, 0.08, Color("#6f7f93"))
			_cyl(Vector3(fx(wx), 0.75, -1.3), 0.13, 0.22, Color("#c0703f"))
			_cyl(Vector3(fx(wx), 0.25, -0.6), 0.18, 0.5, Color("#5a3d29"))
			solid(Vector3(0.6, 0.7, 0.5), Vector3(fx(wx + 1.0), 0.35, -1.6), Color("#9a8c7c"))
		"antiques":
			shelf_unit("N", -hw * 0.35, 3.0, 2.2, "boxes")
			shelf_unit("W", 0.4, 3.0, 1.9, "jars")
			put("grandfather_clock", hw - 0.6, -hd + 0.4, 0)
			put("gramophone", hw * 0.3, -0.5, 0)
			put("rocking_horse", hw * 0.3, 1.4, 1)
			put_seat("rocking_chair", -hw * 0.05, 1.5, 2, 1)
			wall("wall_clock", "E", 0.5, false)
			wall("wall_clock", "E", -1.2, false)
			put("brass_lantern", -hw * 0.35 + 1.1, cz, 0, 1.06, false)
		"gifts":
			shelf_unit("N", -hw * 0.35, 3.0, 2.2, "boxes")
			shelf_unit("E", 0.4, 3.6, 2.0, "jars")
			shelf_unit("W", 0.4, 3.6, 2.0, side)
			_presents(hw * 0.1, 1.0)
			put("christmas_tree", hw - 0.9, hd - 1.1, 0)
		_:   # a general shop: boxes and jars
			shelf_unit("N", -hw * 0.35, 3.0, 2.2, "boxes")
			shelf_unit("E", 0.4, 3.6, 2.0, "jars")
			shelf_unit("W", 0.4, 3.6, 2.0, side)
			_display_table(hw * 0.1, 1.0, "boxes")
	put("potted_fir", -hw + 0.5, hd - 0.6, 0)
	if title != "":
		tags.append([Vector3(fx(cx), 2.55, -hd + 0.12), title])
	lamp(-hw * 0.3, 0.0, 1.6)
	lamp(hw * 0.35, 0.0, 1.4)


## Which stock a trade gets on its shelves.
static func shop_theme(trade: String) -> String:
	match trade:
		"bakery", "sweet shop", "bagel shop", "cheese shop", "deli", "grocer":
			return "bread"
		"cafe", "tea room", "tea shop", "noodle bar":
			return "cafe"
		"bookshop", "stationer", "print shop", "record shop", "game shop", "music shop", "travel agent":
			return "books"
		"tailor", "hat shop", "shoe shop", "wool shop", "cobbler", "laundry", "launderette", "barber":
			return "clothes"
		"florist":
			return "plants"
		"bike shop", "ski repair", "camera shop", "optician":
			return "tools"
		"pottery":
			return "pots"
		"antiques", "clockmaker", "jeweller", "photo studio":
			return "antiques"
		"gift shop", "candle shop", "apothecary", "pharmacy", "pet shop":
			return "gifts"
	return "general"


func _baked_on_counter(cx: float, cz: float) -> void:
	var goods := ["bread", "baguette", "croissant", "cinnamon_roll", "cupcake", "donut_pink", "pie_apple", "cake_chocolate", "cookie", "bread_roll", "pie_cherry", "cake_strawberry"]
	# a glass display case on the counter
	var x0 := fx(cx) - 1.2
	for i in 6:
		var g := String(goods[(n + i) % goods.size()])
		var p := BAKED + g + ".glb"
		var m := Props.load_static(p, 0.9, 0.0)
		if m != null:
			m.position = Vector3(x0 + float(i) * 0.48, 1.06, cz + 0.05)
			room.add_child(m)
			models += 1
	glow(Vector3(3.0, 0.02, 0.6), Vector3(fx(cx), 1.42, cz), Color("#fff2d8"))


func _display_table(x: float, z: float, style: String) -> void:
	var tw := 1.6
	solid(Vector3(tw, 0.8, 0.9), Vector3(fx(x), 0.4, z), _c(pal[1]).lightened(0.1))
	bx(Vector3(tw + 0.1, 0.05, 1.0), Vector3(fx(x), 0.82, z), _c(pal[3]).darkened(0.1))
	var xf := Transform3D(Basis.IDENTITY, Vector3(fx(x), 0.0, z - 0.45))
	match style:
		"books":
			for i in 6:
				var c := _c(BOOK_COLS[(n + i) % BOOK_COLS.size()])
				bx(Vector3(0.22, 0.05 + 0.03 * float(i % 3), 0.3), Vector3(fx(x) - 0.6 + float(i) * 0.24, 0.87 + 0.015 * float(i % 3), z), c)
		"clothes":
			for i in 5:
				var c := _c(BOOK_COLS[(n + i * 2) % BOOK_COLS.size()])
				bx(Vector3(0.28, 0.08, 0.32), Vector3(fx(x) - 0.6 + float(i) * 0.3, 0.88, z - 0.15), c)
				bx(Vector3(0.28, 0.08, 0.32), Vector3(fx(x) - 0.6 + float(i) * 0.3, 0.88, z + 0.2), c.lightened(0.2))
		"pots":
			_stock(xf, tw - 0.2, 0.845, 0.35, 0.9, "pots")
		"plants":
			for i in 3:
				var m := Props.load_static(path_of("potted_fir"), 0.5, 0.0)
				if m != null:
					m.position = Vector3(fx(x) - 0.5 + float(i) * 0.5, 0.845, z)
					room.add_child(m)
		_:
			_stock(xf, tw - 0.2, 0.845, 0.3, 0.9, "boxes")


func _clothes_rail(x: float, z: float) -> void:
	var px := fx(x)
	for sx: float in [-0.8, 0.8]:
		bx(Vector3(0.05, 1.5, 0.05), Vector3(px + sx, 0.75, z), Color("#3a3f4a"))
		bx(Vector3(0.5, 0.04, 0.05), Vector3(px + sx, 0.02, z), Color("#3a3f4a"))
	bx(Vector3(1.7, 0.04, 0.04), Vector3(px, 1.48, z), Color("#3a3f4a"))
	_shape(Vector3(1.7, 1.5, 0.5), Transform3D(Basis.IDENTITY, Vector3(px, 0.75, z)))
	var x2 := px - 0.7
	while x2 < px + 0.72:
		var c := _c(BOOK_COLS[rng.randi() % BOOK_COLS.size()])
		bx(Vector3(0.05, 0.8, 0.42), Vector3(x2, 1.02, z), c)
		bx(Vector3(0.02, 0.06, 0.02), Vector3(x2, 1.44, z), Color("#2b2f36"))
		x2 += 0.1


func _presents(x: float, z: float) -> void:
	_display_table(x, z, "none")
	var cols := ["red", "green", "blue"]
	for i in 5:
		var p := HOLI + "present_%s_%s.glb" % [["A", "B", "C", "D", "E"][i], cols[(n + i) % 3]]
		var m := Props.load_static(p, 1.0, 0.0)
		if m != null:
			m.position = Vector3(fx(x) - 0.6 + float(i) * 0.3, 0.845, z + (0.15 if i % 2 == 0 else -0.15))
			m.rotation.y = float(i) * 0.7
			room.add_child(m)
			models += 1


## A workshop or firm's hall: concrete floor, workbenches, tool wall, stock by the trade.
func _workshop() -> void:
	var hd := D * 0.5
	var hw := W * 0.5
	pal = ["#c9c2b4", "#4d5866", "#9a9590", "#e4e0d6", "#c8362d", "#d9d5cc"]
	shell("concrete", [["S", -hw * 0.55, 2.0], ["E", -1.5, 2.0]], false)
	# steel roof trusses
	var x := -hw + 2.0
	while x < hw - 1.0:
		bx(Vector3(0.14, 0.3, D), Vector3(x, H - 0.2, 0), Color("#5d6670"))
		x += 3.0
	wall("workbench", "W", -1.5)
	wall("workbench", "W", 0.6)
	npc = [Vector3(fx(-hw + 1.6), 0.0, -0.45), PI * 0.5 * (-1.0 if flip > 0.0 else 1.0) + PI, "workshop"]
	shelf_unit("N", -hw * 0.5, 3.6, 2.6, "tools", 0.6)
	_tool_wall(hw * 0.5, -hd)
	match kind:
		"timber yard", "joinery", "sign maker":
			put("res://assets/models/full/art/plank_pile_40.glb", hw * 0.3, 0.5, 0)
			put("res://assets/models/full/art/plank_pile_20.glb", hw * 0.3, 2.0, 0)
			put("res://assets/models/full/art/log_pile_12.glb", hw - 1.2, 3.0, 1)
			put("res://assets/models/full/art/saw_bench.glb", -hw * 0.2, 1.0, 1)
		"feed store":
			for i in 4:
				put("res://assets/models/full/art/feed_pile_10.glb", hw * 0.2 + float(i % 2) * 1.2, -0.5 + float(i / 2) * 1.3, 0)
			shelf_unit("E", 1.0, 4.0, 2.0, "boxes", 0.6)
		"brewery":
			for i in 6:
				put("res://assets/models/full/items/barrel.glb", hw * 0.1 + float(i % 3) * 0.9, -0.4 + float(i / 3) * 1.0, 0)
			shelf_unit("E", 1.0, 4.0, 2.0, "jars", 0.6)
		_:
			# a car in for repair, a tyre stack, oil drums
			var car := Props.kenney("car-kit", ["sedan", "van", "truck", "suv", "hatchback-sports", "taxi"][n % 6], 1.6, 0.0)
			if car != null:
				car.position = Vector3(fx(hw * 0.15), 0.0, 0.2)
				car.rotation.y = PI * 0.5 + (0.12 if n % 2 == 0 else -0.08)
				room.add_child(car)
				models += 1
				_shape(Vector3(4.4, 1.6, 2.2), Transform3D(Basis.IDENTITY, Vector3(fx(hw * 0.15), 0.8, 0.2)))
			# a jack and a wheel off the car, a red tool chest
			_tyre(Vector3(fx(hw * 0.15 - 1.0), 0.12, 1.6))
			solid(Vector3(0.9, 1.1, 0.5), Vector3(fx(-hw + 3.4), 0.55, -hd + 0.35), Color("#b3362d"))
			for k in 4:
				bx(Vector3(0.84, 0.02, 0.02), Vector3(fx(-hw + 3.4), 0.3 + float(k) * 0.22, -hd + 0.61), Color("#2b2f36"))
			for i in 4:
				_tyre(Vector3(fx(hw - 0.8), 0.12 + float(i) * 0.24, hd - 1.6))
			for i in 3:
				solid(Vector3(0.58, 0.88, 0.58), Vector3(fx(-hw + 0.5 + float(i) * 0.62), 0.44, hd - 0.7), _c(["#2c4a7a", "#c8362d", "#2f6b4a"][i]))
	# a little office corner by the door, more shelves, a hoist over the floor, oil stains, a calendar
	wall("desk", "S", -hw + 4.0)
	put_seat("chair", -hw + 4.0, hd - 1.15, 0, 1)
	shelf_unit("W", -hd + 0.95, 1.6, 2.2, "boxes", 0.5)
	shelf_unit("N", hw * 0.05, 2.4, 1.8, "jars", 0.45)
	bx(Vector3(0.06, H - 2.3, 0.06), Vector3(fx(hw * 0.15), H - (H - 2.3) * 0.5, 0.2), Color("#3a3f4a"))
	bx(Vector3(0.3, 0.12, 0.2), Vector3(fx(hw * 0.15), 2.25, 0.2), Color("#e0a43a"))
	bx(Vector3(3.0, 0.08, 0.12), Vector3(fx(hw * 0.15), H - 0.25, 0.2), Color("#4d5866"))
	for k2 in 3:
		bx(Vector3(0.6 + 0.3 * float(k2), 0.012, 0.4 + 0.2 * float(k2)), Vector3(fx(hw * 0.15 - 1.0 + float(k2) * 1.1), 0.016, 1.2 - float(k2) * 0.7), Color("#7a7570"))
	picture("W", 2.4, 1.8, 0.5, 0.65)
	# the big roller door in the front wall (shut), crates and a pallet along the walls
	var sx := fx(hw * 0.5)
	bx(Vector3(4.0, 3.6, 0.06), Vector3(sx, 1.8, hd - 0.04), Color("#8d99a6"))
	var ry := 0.15
	while ry < 3.6:
		bx(Vector3(4.0, 0.03, 0.08), Vector3(sx, ry, hd - 0.05), Color("#6f7f93"))
		ry += 0.18
	bx(Vector3(4.3, 0.25, 0.3), Vector3(sx, 3.75, hd - 0.15), Color("#4d5866"))
	put("res://assets/models/full/items/heavy_crate.glb", hw - 0.8, -hd + 1.2, 0)
	put("res://assets/models/full/items/crate.glb", hw - 0.7, -hd + 2.3, 1)
	put("res://assets/models/full/items/barrel.glb", -hw + 0.6, hd - 2.0, 0)
	bx(Vector3(1.2, 0.14, 1.0), Vector3(fx(hw - 1.0), 0.07, 2.4), Color("#b08a5a"))
	# big strip lights
	for xx: float in [-hw * 0.5, 0.0, hw * 0.5]:
		bx(Vector3(0.2, 0.08, 2.0), Vector3(xx, H - 0.45, 0), Color("#3a3f4a"))
		glow(Vector3(0.14, 0.04, 1.9), Vector3(xx, H - 0.5, 0), Color("#fff6e0"))
	if n % 2 == 0:
		put("potted_fir", -hw + 0.6, hd - 0.6, 0)
	else:
		wall("coat_hooks", "S", -hw + 2.0, false)
	lamp(-hw * 0.4, 0.0, 1.8, W * 0.7, false)
	lamp(hw * 0.4, 0.0, 1.8, W * 0.7, false)


func _cyl(p: Vector3, r: float, h: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 0.9
	cm.height = h
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = Toon.mat(col, 0.0)
	mi.position = p
	room.add_child(mi)


func _tyre(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.34
	cm.bottom_radius = 0.34
	cm.height = 0.22
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = Toon.mat(Color("#2b2b2e"), 0.0)
	mi.position = p
	room.add_child(mi)


func _tool_wall(x: float, z_wall: float) -> void:
	var px := fx(x)
	var z := z_wall + 0.02
	bx(Vector3(3.0, 1.4, 0.03), Vector3(px, 1.75, z), Color("#c9a66b"))
	var tools := [["#3a3f4a", Vector3(0.05, 0.5, 0.03)], ["#c8362d", Vector3(0.06, 0.35, 0.03)], ["#2c4a7a", Vector3(0.3, 0.06, 0.03)], ["#e0a43a", Vector3(0.05, 0.45, 0.03)], ["#5d6670", Vector3(0.4, 0.12, 0.03)]]
	for i in 10:
		var t: Array = tools[(i + n) % tools.size()]
		bx(t[1], Vector3(px - 1.3 + float(i % 5) * 0.62, 2.1 - float(i / 5) * 0.6, z + 0.03), _c(t[0]))


# ============================================================================== a block's stairwell
## The hall of a block of flats: tiled floor, the stairs going up, mailboxes, the lift, three flat doors (each
## opens into its own flat, see CozyWorld.enter_unit).
func _lobby() -> void:
	var hd := D * 0.5
	var hw := W * 0.5
	pal = PALETTES[n % PALETTES.size()]
	var hotel := title.ends_with("Hotel")
	shell("tiles", [["S", -2.3, 1.0]], false)
	if hotel:
		# a reception desk with a bell by the stairs, a little sofa
		solid(Vector3(1.8, 1.05, 0.6), Vector3(fx(0.6), 0.525, 0.4), _c(pal[1]))
		bx(Vector3(1.9, 0.05, 0.7), Vector3(fx(0.6), 1.07, 0.4), _c(pal[3]))
		bx(Vector3(0.1, 0.08, 0.1), Vector3(fx(1.2), 1.13, 0.45), Color("#d6b25a"))
		npc = [Vector3(fx(0.6), 0.0, -0.3), PI, "hotel"]
		tags.append([Vector3(fx(0.6), 1.6, -0.1), title])
	var wood := _c(pal[1])
	# the stairs along the left wall, rising towards the back, into the ceiling (to the floors above)
	var steps := 10
	for i in steps:
		var z := hd - 1.4 - float(i) * 0.3
		solid(Vector3(1.2, 0.3 * float(i + 1), 0.3), Vector3(fx(-hw + 0.6), 0.15 * float(i + 1), z), wood.lightened(0.1) if i % 2 == 0 else wood)
	for i in steps + 1:
		var z2 := hd - 1.4 - float(i) * 0.3 + 0.15
		bx(Vector3(0.04, 0.9, 0.04), Vector3(fx(-hw + 1.18), 0.3 * float(mini(i, steps - 1) + 1) + 0.45, z2), wood.darkened(0.3))
	var rail_a := Vector3(fx(-hw + 1.18), 1.35, hd - 1.25)
	var rail_b := Vector3(fx(-hw + 1.18), 1.35 + 0.3 * float(steps - 1), hd - 1.4 - float(steps - 1) * 0.3)
	Props.vc_beam(st, rail_a, rail_b, 0.06, wood.darkened(0.2))
	# mailboxes beside the front door
	var mx := fx(1.9)
	bx(Vector3(1.6, 1.0, 0.18), Vector3(mx, 1.45, hd - 0.1), Color("#8d99a6"))
	for r in 3:
		for c in 4:
			var px := mx - 0.6 + float(c) * 0.4
			bx(Vector3(0.34, 0.26, 0.03), Vector3(px, 1.1 + float(r) * 0.32, hd - 0.2), Color("#c9b08a") if (r + c + n) % 3 else Color("#d6b25a"))
			bx(Vector3(0.2, 0.025, 0.035), Vector3(px, 1.17 + float(r) * 0.32, hd - 0.22), Color("#2b2f36"))
	# the lift at the back right
	var lx := fx(hw - 1.2)
	bx(Vector3(1.5, 2.4, 0.06), Vector3(lx, 1.2, -hd + 0.04), Color("#6f7f93"))
	bx(Vector3(0.04, 2.3, 0.08), Vector3(lx, 1.15, -hd + 0.06), Color("#3a3f4a"))
	bx(Vector3(1.6, 0.25, 0.08), Vector3(lx, 2.55, -hd + 0.06), Color("#3a3f4a"))
	glow(Vector3(0.6, 0.12, 0.02), Vector3(lx, 2.55, -hd + 0.11), Color("#ffb46a"))
	glow(Vector3(0.08, 0.08, 0.03), Vector3(lx + 0.95 * flip, 1.2, -hd + 0.08), Color("#ffe3a8"))
	# three flat doors: one at the back, two on the right wall
	var trim := _c(pal[3])
	var leaf := wood.darkened(0.15)
	var defs := [["N", 0.2], ["E", -1.4], ["E", 1.3]]
	for u in defs.size():
		var side := String(defs[u][0])
		var along := float(defs[u][1])
		var s2 := side
		if flip < 0.0:
			s2 = {"E": "W", "W": "E"}.get(side, side)
		var xf := Transform3D()
		match s2:
			"N":
				xf = Transform3D(Basis.IDENTITY, Vector3(fx(along), 0, -hd))
			"E":
				xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(hw, 0, along))
			_:
				xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-hw, 0, along))
		Props.vc_box(st, Vector3(1.0, 2.15, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.075, 0.03)), leaf)
		Props.vc_box(st, Vector3(1.2, 0.1, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.2, 0.04)), trim)
		for sx2: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.1, 2.2, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(sx2 * 0.55, 1.1, 0.04)), trim)
		Props.vc_box(st, Vector3(0.06, 0.06, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(0.36, 1.05, 0.08)), Color("#d6b25a"))
		Props.vc_box(st, Vector3(0.3, 0.16, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.75, 0.07)), Color("#f1e3c4"))
		Props.vc_box(st, Vector3(0.9, 0.02, 0.55), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0.4)), _c(BOOK_COLS[(n + u * 3) % BOOK_COLS.size()]))
		var name_u := ("Room %d" % (100 * (1 + n % 3) + 2 + u * 2)) if hotel else ("Flat %d%s" % [1 + (n % 4), ["A", "B", "C"][u]])
		var front := xf * Vector3(0, 0, 0.75)
		units.append([front, name_u])
		tags.append([xf * Vector3(0, 1.75, 0.08), name_u, xf.basis.get_euler().y])
	put("potted_fir", hw - 0.5, hd - 0.5, 0)
	solid(Vector3(0.9, 0.6, 0.12), Vector3(fx(-hw + 2.0), 0.4, -hd + 0.08), Color("#e6e1d6"))   # radiator
	picture("N", -1.5, 1.7, 0.6, 0.45)
	lamp(0.0, 0.0, 1.4)


# ============================================================================== Hearth & Home
## The furniture showroom: rooms set out on rugs (living room, kitchen, bedroom), every piece for sale.
## The pieces for sale and their spots come from CozyFurn.SHOWROOM (the store adds price tags and E to buy).
func _showroom() -> void:
	pal = ["#efe3c8", "#6e4a30", "#a5774b", "#f4ecdc", "#a8443a", "#f6efe2"]
	flip = 1.0
	shell("planks", [["W", -2.5, 1.6], ["W", 2.5, 1.6], ["E", -2.5, 1.6], ["E", 2.5, 1.6]], true)
	var hw := W * 0.5
	var hd := D * 0.5
	# the till by the door
	solid(Vector3(2.4, 1.0, 0.7), Vector3(hw - 2.2, 0.5, hd - 2.3), _c(pal[1]))
	bx(Vector3(2.5, 0.06, 0.8), Vector3(hw - 2.2, 1.03, hd - 2.3), _c(pal[3]).darkened(0.15))
	bx(Vector3(0.42, 0.22, 0.32), Vector3(hw - 2.8, 1.17, hd - 2.3), Color("#3a3f4a"))
	npc = [Vector3(hw - 2.2, 0.0, hd - 3.05), PI, "furniture"]
	glow(Vector3(0.3, 0.12, 0.02), Vector3(hw - 2.8, 1.24, hd - 2.15), Color("#a8e0b0"))
	# three "rooms" on big rugs
	for r: Array in [[-hw + 3.6, -hd + 3.0, "#a8443a"], [0.6, -hd + 3.0, "#3f6b55"], [hw - 3.2, -hd + 3.0, "#2f4f7a"], [-hw + 3.6, 1.6, "#c99a3e"], [0.6, 1.6, "#6e3f6b"]]:
		bx(Vector3(4.8, 0.02, 4.2), Vector3(float(r[0]), 0.012, float(r[1])), _c(String(r[2])).lightened(0.25))
	lamp(-hw * 0.5, -hd * 0.4, 1.4)
	lamp(hw * 0.4, -hd * 0.4, 1.4)
	lamp(-hw * 0.5, hd * 0.35, 1.3)
	lamp(hw * 0.4, hd * 0.35, 1.3)
	tags.append([Vector3(0, 2.9, -hd + 0.12), "Hearth & Home"])
