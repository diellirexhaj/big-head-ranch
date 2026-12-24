class_name FrontGeo
extends RefCounted
## Shared drawing helpers of the fronts and signs kit (scripts/fronts/): everything is appended to ONE
## SurfaceTool as coloured, flat-shaded triangles (Props.vc_begin / vc_commit), so a whole district of
## porches, awnings, shop windows and sign boards WITH their lettering is one mesh and one draw.
## Frame of a building: origin = middle of its box on the floor, +Z to the street, +X along the front.

const CREAM := Color("#f3ead6")
const INK := Color("#3b2a20")
const IRON := Color("#2b2b30")
const WOOD := Color("#8a5a36")
const WOOD_DARK := Color("#5f4027")
const WOOD_PALE := Color("#c9a26b")
const STONE := Color("#9a958a")
const BRICK := Color("#8a4a3a")
const SLATE := Color("#4a4e57")
const GLASS := Color("#2f4456")
const GLASS_LIT := Color("#f2c66a")
const BRASS := Color("#c9a03f")
const FIR := Color("#2f6b46")
const BERRY := Color("#b8372f")
const SNOW := Color("#f4f6f8")

## Sign fonts: the game's fonts with every overlapping outline merged (tools/sign_fonts.py), so TextMesh can fill
## every letter - Fredoka's "8" printed "Convex decomposing failed" and vanished.
const FONTS := {
	"bold": "res://assets/fonts/signs/BHRSignBold.ttf",
	"hand": "res://assets/fonts/signs/BHRSignHand.ttf",
	"festive": "res://assets/fonts/signs/BHRSignFestive.ttf",
	"body": "res://assets/fonts/signs/BHRSignBody.ttf",
}

static var _fonts: Dictionary = {}
static var _text: Dictionary = {}     # "font|text|raised" -> {v, n, i, lo, hi}
static var _letters: Dictionary = {}  # "font|letter|raised" -> {v, n, i}
static var _cap: Dictionary = {}      # font -> height of a capital H at the cache size
static var _cap_mid: Dictionary = {}  # font -> where the middle of a capital sits in a centred line


## The same 0..1 number on every PC from a lot's number and a "which choice is this" salt.
static func rnd(n: int, salt: int) -> float:
	var x := ((n + 1) * 73856093) ^ ((salt + 7) * 19349663)
	x = (x ^ (x >> 13)) & 0x7fffffff
	x = (x * 1274126177) & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffff) / 65535.0


static func pick(n: int, salt: int, from: Array) -> Variant:
	return from[mini(int(rnd(n, salt) * from.size()), from.size() - 1)]


static func chance(n: int, salt: int, p: float) -> bool:
	return rnd(n, salt) < p


static func box(st: SurfaceTool, xf: Transform3D, size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	Props.vc_box(st, size, xf * Transform3D(Basis.from_euler(rot), pos), col)


static func beam(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	Props.vc_beam(st, xf * a, xf * b, thick, col)


## A flat four-corner face; corners counter-clockwise as seen from its front. both = also its back.
static func quad(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, both := false, back_col := Color(0, 0, 0, 0)) -> void:
	var nrm := (xf.basis * (b - a).cross(d - a)).normalized()
	for p: Vector3 in [a, c, b, a, d, c]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(xf * p)
	if both:
		var bc := back_col if back_col.a > 0.0 else col.darkened(0.25)
		for p: Vector3 in [a, b, c, a, c, d]:
			st.set_color(bc)
			st.set_normal(-nrm)
			st.add_vertex(xf * p)


static func tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, col: Color, both := false) -> void:
	var nrm := (xf.basis * (b - a).cross(c - a)).normalized()
	for p: Vector3 in [a, c, b]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(xf * p)
	if both:
		for p: Vector3 in [a, b, c]:
			st.set_color(col.darkened(0.25))
			st.set_normal(-nrm)
			st.add_vertex(xf * p)


## A many-sided post, barrel, pot or cone: axis = the local Y of `at` (origin = middle of its bottom).
## r1 = 0 makes a cone. Flat sides (the packs' look).
static func prism(st: SurfaceTool, xf: Transform3D, at: Transform3D, r0: float, r1: float, h: float, sides: int, col: Color, top_col := Color(0, 0, 0, 0)) -> void:
	var t := xf * at
	var tc := top_col if top_col.a > 0.0 else col
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		var b0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		if r1 > 0.0001:
			quad(st, t, b1, b0, t0, t1, col)
			tri(st, t, Vector3(0, h, 0), t1, t0, tc)
		else:
			tri(st, t, b1, b0, Vector3(0, h, 0), col)
		tri(st, t, Vector3.ZERO, b0, b1, col.darkened(0.2))


static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var p: String = FONTS.get(kind, FONTS["bold"])
		_fonts[kind] = load(p) as Font if ResourceLoader.exists(p) else null
		if _fonts.size() == 1:   # let go of the fonts when the game closes (a font held by a static leaks at exit)
			var tree := Engine.get_main_loop() as SceneTree
			if tree and tree.root:
				tree.root.tree_exiting.connect(forget, CONNECT_ONE_SHOT)
	return _fonts[kind]


## Drops every cached font and letter (called when the game closes; a builder may call it after a big build).
static func forget() -> void:
	_fonts.clear()
	_letters.clear()
	_text.clear()


static func _glyphs(kind: String, s: String, raised: bool) -> Dictionary:
	var key := "%s|%s|%d" % [kind, s, 1 if raised else 0]
	if _text.has(key):
		return _text[key]
	# a line is put together from single letters, each made ONCE per font (fast for hundreds of signs, and
	# letters can never touch and merge into an outline TextMesh cannot fill - "ll" in Fredoka did)
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var f := font(kind)
	var pen := 0.0
	if f != null:
		for ch in s:
			if ch != " ":
				var g := _letter(kind, ch, raised)
				var gv: PackedVector3Array = g["v"]
				var gn: PackedVector3Array = g["n"]
				var gi: PackedInt32Array = g["i"]
				var has_n := gn.size() == gv.size()
				if gi.size() > 0:
					for j in gi:
						v.append(gv[j] + Vector3(pen, 0, 0))
						nn.append(gn[j] if has_n else Vector3(0, 0, 1))
				else:
					for j in gv.size():
						v.append(gv[j] + Vector3(pen, 0, 0))
						nn.append(gn[j] if has_n else Vector3(0, 0, 1))
			pen += f.get_char_size(ch.unicode_at(0), 64).x * 0.01 + 0.03
	var out := {"v": v, "n": nn, "i": PackedInt32Array(), "lo": Vector3.ZERO, "hi": Vector3.ZERO}
	if v.size() > 0:
		var lo := v[0]
		var hi := v[0]
		for p in v:
			lo = lo.min(p)
			hi = hi.max(p)
		out["lo"] = lo
		out["hi"] = hi
	_text[key] = out
	return out


## One letter as triangles (cached per font and depth). Origin = its pen position on the base line.
static func _letter(kind: String, ch: String, raised: bool) -> Dictionary:
	var key := "%s|%s|%d" % [kind, ch, 1 if raised else 0]
	if _letters.has(key):
		return _letters[key]
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array()}
	var f := font(kind)
	if f != null:
		var tm := TextMesh.new()
		tm.font = f
		tm.font_size = 64
		tm.pixel_size = 0.01
		tm.depth = 0.05 if raised else 0.0
		tm.curve_step = 2.5
		tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		tm.text = ch
		var arr := tm.get_mesh_arrays()
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_VERTEX] != null:
			out["v"] = arr[Mesh.ARRAY_VERTEX]
			out["n"] = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			out["i"] = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if (out["v"] as PackedVector3Array).is_empty() and ch.strip_edges() != "" and ch != "-" and ch != ".":
			print("[frontgeo] the letter '%s' of the %s sign font has no shape" % [ch, kind])
	_letters[key] = out
	return out


static func _cap_of(kind: String) -> float:
	if not _cap.has(kind):
		var g := _glyphs(kind, "H", false)
		_cap[kind] = maxf(0.05, (g["hi"] as Vector3).y - (g["lo"] as Vector3).y)
		_cap_mid[kind] = ((g["hi"] as Vector3).y + (g["lo"] as Vector3).y) * 0.5
	return _cap[kind]


## Width a text takes at a capital height (metres), before any squeeze.
static func text_width(s: String, kind: String, cap_h: float) -> float:
	var g := _glyphs(kind, s, false)
	return ((g["hi"] as Vector3).x - (g["lo"] as Vector3).x) * cap_h / _cap_of(kind)


## Lettering as real geometry in the same mesh: `at` = where the middle of the line sits (its +Z is the
## way the letters face, +X the reading direction). cap_h = height of a capital letter in metres;
## max_w squeezes a long name to fit; depth > 0 = raised letters. Returns the size drawn (w, h).
static func text(st: SurfaceTool, xf: Transform3D, at: Transform3D, s: String, kind: String, cap_h: float, col: Color, max_w := 0.0, depth := 0.0) -> Vector2:
	var g := _glyphs(kind, s, depth > 0.0)
	var v: PackedVector3Array = g["v"]
	var idx: PackedInt32Array = g["i"]
	if v.is_empty():
		return Vector2.ZERO
	var nn: PackedVector3Array = g["n"]
	var lo: Vector3 = g["lo"]
	var hi: Vector3 = g["hi"]
	var cap := _cap_of(kind)
	var k := cap_h / cap
	var kx := k
	var w := (hi.x - lo.x) * k
	if max_w > 0.0 and w > max_w:
		kx = k * max_w / w
		if kx < k * 0.72:            # a very long name: shrink the height too instead of squashing the letters
			k = kx / 0.72
		w = max_w
	var kz := (depth / 0.05) if depth > 0.0 else 1.0
	var off := Vector3(-(lo.x + hi.x) * 0.5 * kx, -float(_cap_mid.get(kind, 0.0)) * k, 0.0)
	var t := xf * at
	var nb := t.basis.orthonormalized()
	var has_n := nn.size() == v.size()
	var count := idx.size() if idx.size() > 0 else v.size()
	for j in count:
		var vi := idx[j] if idx.size() > 0 else j
		var p := v[vi]
		st.set_color(col)
		st.set_normal(nb * (nn[vi] if has_n else Vector3(0, 0, 1)))
		st.add_vertex(t * (Vector3(p.x * kx, p.y * k, p.z * kz) + off))
	return Vector2(w, cap_h)
