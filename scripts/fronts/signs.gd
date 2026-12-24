class_name Signs
extends RefCounted
## The sign maker (art seat; docs/full/ART_UI_PLAN.md 8.2). One call per sign, six families:
##   "fascia"   long framed board over a shop door, painted letters, goose-neck lamps
##   "hanging"  iron bracket with a wooden board hanging across the pavement, lettered on both sides
##   "neon"     downtown: glowing tube letters on a dark box (make() glows; add() only colours)
##   "board"    country: planks on two posts, hand lettering, optional arrow and second line
##   "number"   street-number plate beside a door
##   "window"   lettering on shop-window glass
##
##   Signs.make(kind, text, opts) -> Node3D        its own small mesh (named places, one-off signs)
##   Signs.add(st, xf, kind, text, opts) -> Vector2  appends board AND letters to the caller's SurfaceTool
##                                                   (Props.vc_begin / vc_commit): a district of signs = one draw
## Where its origin sits (+Z points out of the wall / to the reader):
##   fascia, neon, number: middle of the back face.   hanging: where the bracket meets the wall (the board
##   hangs below and out).   board: the ground between the posts.   window: the middle of the lettering.
## opts (all optional): n (the lot's number: picks colours and shapes), w (widest allowed, metres),
##   h (board height, or letter height for "window"), sub (second, smaller line), font ("bold", "hand",
##   "festive", "body"), board / ink (colours), shape ("plank", "round", "shield", "oval"), lamps (bool),
##   arrow (-1 left, 1 right), post_h, snow (0..1), vis (metres it is drawn to; make() only).

const BOARDS: Array = ["#2f4a3a", "#6b2b2b", "#24364f", "#3a3532", "#70511f", "#2f5560"]
const NEONS: Array = [["#ffe9b0", "#ff5a4f"], ["#ff6a5c", "#4fd6c8"], ["#4fd6c8", "#ffe9b0"]]
const SHAPES: Array = ["plank", "round", "shield", "oval"]


static func make(kind: String, text: String, opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "Sign_" + kind
	var st := Props.vc_begin()
	add(st, Transform3D.IDENTITY, kind, text, opts)
	var mi := Props.vc_commit(st, root, float(opts.get("snow", 1.0)), float(opts.get("vis", 110.0)), kind in ["board", "hanging"])
	mi.name = "Body"
	if kind == "neon":
		_neon_glow(root, text, opts)
	return root


static func add(st: SurfaceTool, xf: Transform3D, kind: String, text: String, opts: Dictionary = {}) -> Vector2:
	match kind:
		"fascia":
			return _fascia(st, xf, text, opts)
		"hanging":
			return _hanging(st, xf, text, opts)
		"neon":
			return _neon(st, xf, text, opts, true)
		"board":
			return _board(st, xf, text, opts)
		"number":
			return _number(st, xf, text, opts)
		"window":
			return _window(st, xf, text, opts)
	push_warning("Signs: unknown kind " + kind)
	return Vector2.ZERO


static func _col(opts: Dictionary, key: String, fallback: Color) -> Color:
	var v: Variant = opts.get(key, null)
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


static func _at(pos: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


# ---------------------------------------------------------------- fascia board
static func _fascia(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary) -> Vector2:
	var n := int(opts.get("n", 0))
	var h := float(opts.get("h", 0.72))
	var font := String(opts.get("font", "bold"))
	var cap := h * 0.46
	var max_w := float(opts.get("w", 4.0))
	var w := clampf(FrontGeo.text_width(text, font, cap) + h * 1.2, minf(1.6, max_w), max_w)
	var light := FrontGeo.chance(n, 31, 0.25)                 # one in four: cream board, ink letters
	var board := _col(opts, "board", FrontGeo.CREAM.darkened(0.06) if light else Color.html(FrontGeo.pick(n, 32, BOARDS)))
	var ink := _col(opts, "ink", FrontGeo.INK if light else FrontGeo.CREAM)
	var trim := FrontGeo.INK.lightened(0.1) if light else Color("#d9a441")
	FrontGeo.box(st, xf, Vector3(w, h, 0.07), Vector3(0, 0, 0.035), board)
	var e := 0.045
	for sy: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(w + 0.06, e, 0.10), Vector3(0, sy * (h * 0.5 - e * 0.5 + 0.01), 0.05), trim)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(e, h, 0.10), Vector3(sx * (w * 0.5 - e * 0.5 + 0.01), 0, 0.05), trim)
	# a thin inner line makes it look sign-written
	var il := 0.012
	for sy: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(w - 0.26, il, 0.012), Vector3(0, sy * (h * 0.5 - 0.105), 0.074), ink.lerp(board, 0.35))
	FrontGeo.text(st, xf, _at(Vector3(0, 0, 0.078)), text, font, cap, ink, w - h * 0.9, 0.0)
	if bool(opts.get("lamps", w >= 2.0)):
		for sx: float in [-1.0, 1.0]:
			var x := sx * w * 0.28
			FrontGeo.beam(st, xf, Vector3(x, h * 0.5, 0.03), Vector3(x, h * 0.5 + 0.2, 0.12), 0.025, FrontGeo.IRON)
			FrontGeo.beam(st, xf, Vector3(x, h * 0.5 + 0.2, 0.12), Vector3(x, h * 0.5 + 0.16, 0.34), 0.025, FrontGeo.IRON)
			FrontGeo.prism(st, xf, Transform3D(Basis.from_euler(Vector3(PI, 0, 0)), Vector3(x, h * 0.5 + 0.2, 0.36)), 0.035, 0.1, 0.09, 6, FrontGeo.IRON, FrontGeo.GLASS_LIT)
	return Vector2(w, h)


# ---------------------------------------------------------------- hanging sign
static func _lines(text: String) -> Array:
	var t := text.strip_edges()
	if t.length() <= 9 or not t.contains(" "):
		return [t]
	var best := -1
	var mid := t.length() * 0.5
	for i in t.length():
		if t[i] == " " and (best < 0 or absf(i - mid) < absf(best - mid)):
			best = i
	return [t.substr(0, best), t.substr(best + 1)]


static func _hanging(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary) -> Vector2:
	var n := int(opts.get("n", 0))
	var bw := float(opts.get("w", 0.95))
	var bh := float(opts.get("h", 0.70))
	var font := String(opts.get("font", "bold"))
	var shape := String(opts.get("shape", FrontGeo.pick(n, 41, SHAPES)))
	var light := FrontGeo.chance(n, 42, 0.3)
	var board := _col(opts, "board", FrontGeo.WOOD_PALE if light else Color.html(FrontGeo.pick(n, 43, BOARDS)))
	var ink := _col(opts, "ink", FrontGeo.INK if light else FrontGeo.CREAM)
	var arm := bw + 0.30
	var iron := FrontGeo.IRON
	# bracket: arm, brace, a curl at the tip, a wall plate
	FrontGeo.box(st, xf, Vector3(0.10, 0.34, 0.03), Vector3(0, -0.10, 0.015), iron)
	FrontGeo.beam(st, xf, Vector3(0, 0, 0), Vector3(0, 0, arm), 0.04, iron)
	FrontGeo.beam(st, xf, Vector3(0, -0.24, 0.02), Vector3(0, -0.01, 0.34), 0.03, iron)
	FrontGeo.beam(st, xf, Vector3(0, 0, arm), Vector3(0, 0.09, arm + 0.05), 0.03, iron)
	FrontGeo.box(st, xf, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.11, arm + 0.02), iron)
	var cz := 0.16 + bw * 0.5                     # middle of the board along the arm
	var top := -0.13
	for dz: float in [-bw * 0.32, bw * 0.32]:
		FrontGeo.beam(st, xf, Vector3(0, 0, cz + dz), Vector3(0, top, cz + dz), 0.02, iron)
	var cy := top - bh * 0.5
	var th := 0.05
	var tilt := (FrontGeo.rnd(n, 44) - 0.5) * 0.06       # hangs a hair off level, fixed (nothing swings)
	var bt := Transform3D(Basis(Vector3(1, 0, 0), tilt), Vector3(0, cy, cz))
	var edge := board.darkened(0.3)
	match shape:
		"round", "oval":
			var rz := bw * 0.5 if shape == "oval" else minf(bw, bh) * 0.5
			var ry := bh * 0.5 if shape == "oval" else rz
			var disc := Basis(Vector3(0, 0, 1), -PI * 0.5)
			var sc := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, ry / rz, 0), Vector3(0, 0, 1)), Vector3.ZERO)
			FrontGeo.prism(st, xf * bt * sc, Transform3D(disc, Vector3(-th * 0.5 - 0.008, 0, 0)), rz + 0.03, rz + 0.03, th + 0.016, 12, edge)
			FrontGeo.prism(st, xf * bt * sc, Transform3D(disc, Vector3(-th * 0.5 - 0.012, 0, 0)), rz - 0.02, rz - 0.02, th + 0.024, 12, board)
		"shield":
			FrontGeo.box(st, xf * bt, Vector3(th, bh * 0.72, bw), Vector3(0, bh * 0.14, 0), board)
			FrontGeo.box(st, xf * bt, Vector3(th * 0.98, bw * 0.7, bw * 0.7), Vector3(0, -bh * 0.20, 0), board, Vector3(PI * 0.25, 0, 0))
			FrontGeo.box(st, xf * bt, Vector3(th + 0.02, 0.05, bw + 0.05), Vector3(0, bh * 0.5 - 0.025, 0), edge)
		_:
			FrontGeo.box(st, xf * bt, Vector3(th, bh, bw), Vector3.ZERO, board)
			for sy: float in [-1.0, 1.0]:
				FrontGeo.box(st, xf * bt, Vector3(th + 0.02, 0.045, bw + 0.04), Vector3(0, sy * (bh * 0.5 - 0.02), 0), edge)
	var lines := _lines(text)
	var cap := minf(bh * (0.26 if lines.size() == 1 else 0.19), 0.2)
	var ty := 0.04 if shape == "shield" else 0.0
	for side: float in [-1.0, 1.0]:
		var face := Basis(Vector3.UP, side * PI * 0.5)
		for li in lines.size():
			var y := ty + (float(lines.size() - 1) * 0.5 - float(li)) * cap * 1.5
			FrontGeo.text(st, xf * bt, Transform3D(face, Vector3(side * (th * 0.5 + 0.017), y, 0)), String(lines[li]), font, cap, ink, bw * (0.66 if shape != "plank" else 0.84), 0.0)
	return Vector2(bw, bh)


# ---------------------------------------------------------------- neon
static func _neon(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary, letters: bool) -> Vector2:
	var n := int(opts.get("n", 0))
	var h := float(opts.get("h", 0.9))
	var font := String(opts.get("font", "bold"))
	var pair: Array = FrontGeo.pick(n, 51, NEONS)
	var a := _col(opts, "ink", Color.html(pair[0]))
	var b := Color.html(pair[1])
	var sub := String(opts.get("sub", ""))
	var cap := h * (0.42 if sub == "" else 0.34)
	var max_w := float(opts.get("w", 5.0))
	var w := clampf(FrontGeo.text_width(text, font, cap) + h * 0.9, minf(1.8, max_w), max_w)
	FrontGeo.box(st, xf, Vector3(w, h, 0.10), Vector3(0, 0, 0.05), _col(opts, "board", Color("#1f2228")))
	var m := 0.07
	var z := 0.115
	var c := [Vector3(-w * 0.5 + m, -h * 0.5 + m, z), Vector3(w * 0.5 - m, -h * 0.5 + m, z), Vector3(w * 0.5 - m, h * 0.5 - m, z), Vector3(-w * 0.5 + m, h * 0.5 - m, z)]
	for i in 4:
		FrontGeo.beam(st, xf, c[i], c[(i + 1) % 4], 0.03, b)
	if letters:
		var y := 0.0 if sub == "" else h * 0.12
		FrontGeo.text(st, xf, _at(Vector3(0, y, 0.102)), text, font, cap, a, w - h * 0.7, 0.03)
		if sub != "":
			FrontGeo.text(st, xf, _at(Vector3(0, -h * 0.25, 0.102)), sub, font, cap * 0.5, b, w - h * 0.7, 0.02)
	return Vector2(w, h)


## The glowing letters of a neon sign as their own small mesh (emission cannot ride in the merged mesh).
static func _neon_glow(root: Node3D, text: String, opts: Dictionary) -> void:
	var n := int(opts.get("n", 0))
	var pair: Array = FrontGeo.pick(n, 51, NEONS)
	var st := Props.vc_begin()
	var h := float(opts.get("h", 0.9))
	var font := String(opts.get("font", "bold"))
	var sub := String(opts.get("sub", ""))
	var cap := h * (0.42 if sub == "" else 0.34)
	var max_w := float(opts.get("w", 5.0))
	var w := clampf(FrontGeo.text_width(text, font, cap) + h * 0.9, minf(1.8, max_w), max_w)
	FrontGeo.text(st, Transform3D.IDENTITY, _at(Vector3(0, 0.0 if sub == "" else h * 0.12, 0.104)), text, font, cap, Color.WHITE, w - h * 0.7, 0.034)
	var mi := MeshInstance3D.new()
	mi.name = "Glow"
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(_col(opts, "ink", Color.html(pair[0])), 0.0, 2.4)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(opts.get("vis", 110.0)) * Settings.view_scale()
	root.add_child(mi)


# ---------------------------------------------------------------- country board
static func _board(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary) -> Vector2:
	var n := int(opts.get("n", 0))
	var font := String(opts.get("font", "hand"))
	var sub := String(opts.get("sub", ""))
	var cap := float(opts.get("h", 0.2))
	var max_w := float(opts.get("w", 3.2))
	var w := clampf(maxf(FrontGeo.text_width(text, font, cap), FrontGeo.text_width(sub, font, cap * 0.62)) + 0.5, 1.1, max_w)
	var post_h := float(opts.get("post_h", 1.9))
	var arrow := int(opts.get("arrow", 0))
	var wood := _col(opts, "board", FrontGeo.WOOD_PALE.darkened(FrontGeo.rnd(n, 61) * 0.18))
	var ink := _col(opts, "ink", FrontGeo.INK)
	var post := FrontGeo.WOOD_DARK
	var px := w * 0.5 - 0.16
	for sx: float in [-1.0, 1.0]:
		var lean := (FrontGeo.rnd(n, 62 + int(sx)) - 0.5) * 0.05
		FrontGeo.box(st, xf, Vector3(0.11, post_h + 0.3, 0.11), Vector3(sx * px, post_h * 0.5 - 0.15, 0), post, Vector3(0, 0, lean))
		FrontGeo.box(st, xf, Vector3(0.15, 0.04, 0.15), Vector3(sx * px, post_h + 0.01, 0), post.darkened(0.15))
	var ph := cap * 1.9
	var y := post_h - 0.12 - ph * 0.5
	var rows: Array = [[text, cap]]
	if sub != "":
		rows.append([sub, cap * 0.62])
	for ri in rows.size():
		var rh := ph if ri == 0 else ph * 0.72
		var tilt := (FrontGeo.rnd(n, 64 + ri) - 0.5) * 0.045
		var pw := w + 0.12 - FrontGeo.rnd(n, 66 + ri) * 0.1
		var pt := Transform3D(Basis(Vector3(0, 0, 1), tilt), Vector3(0, y, 0.075))
		FrontGeo.box(st, xf * pt, Vector3(pw, rh, 0.045), Vector3.ZERO, wood.darkened(0.05 * ri))
		FrontGeo.box(st, xf * pt, Vector3(pw, 0.012, 0.05), Vector3(0, rh * 0.22, 0.0), wood.darkened(0.16))   # a plank joint
		if arrow != 0 and ri == 0:
			var ax := float(arrow) * (pw * 0.5)
			FrontGeo.box(st, xf * pt, Vector3(rh * 0.707, rh * 0.707, 0.044), Vector3(ax, 0, 0), wood, Vector3(0, 0, PI * 0.25))
		for sx: float in [-1.0, 1.0]:      # nail heads
			FrontGeo.box(st, xf * pt, Vector3(0.03, 0.03, 0.01), Vector3(sx * px, 0, 0.026), FrontGeo.IRON)
		FrontGeo.text(st, xf * pt, _at(Vector3(0, 0, 0.026)), String(rows[ri][0]), font, float(rows[ri][1]), ink, pw - 0.42, 0.0)
		y -= rh * 0.5 + ph * 0.36 + 0.03
	return Vector2(w, post_h)


# ---------------------------------------------------------------- street-number plate
static func _number(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary) -> Vector2:
	var n := int(opts.get("n", 0))
	var h := float(opts.get("h", 0.19))
	var cap := h * 0.52
	var w := maxf(h * 1.25, FrontGeo.text_width(text, "bold", cap) + h * 0.7)
	var enamel := FrontGeo.chance(n, 71, 0.6)
	var plate := _col(opts, "board", Color("#24364f") if enamel else FrontGeo.WOOD_DARK)
	var ink := _col(opts, "ink", FrontGeo.CREAM if enamel else FrontGeo.BRASS)
	FrontGeo.box(st, xf, Vector3(w + 0.03, h + 0.03, 0.016), Vector3(0, 0, 0.008), ink.darkened(0.1))
	FrontGeo.box(st, xf, Vector3(w, h, 0.022), Vector3(0, 0, 0.011), plate)
	FrontGeo.text(st, xf, _at(Vector3(0, 0, 0.0235)), text, "bold", cap, ink, w - h * 0.4, 0.0)
	return Vector2(w, h)


# ---------------------------------------------------------------- lettering on glass
static func _window(st: SurfaceTool, xf: Transform3D, text: String, opts: Dictionary) -> Vector2:
	var cap := float(opts.get("h", 0.16))
	var max_w := float(opts.get("w", 1.6))
	var font := String(opts.get("font", "bold"))
	var ink := _col(opts, "ink", Color("#ecd9a0"))
	var sub := String(opts.get("sub", ""))
	var size := FrontGeo.text(st, xf, _at(Vector3(0, 0.0 if sub == "" else cap * 0.55, 0.004)), text, font, cap, ink, max_w, 0.0)
	if sub != "":
		var lw := minf(size.x, max_w) * 0.5
		FrontGeo.box(st, xf, Vector3(lw, 0.012, 0.004), Vector3(0, -cap * 0.28, 0.004), ink)
		FrontGeo.text(st, xf, _at(Vector3(0, -cap * 0.85, 0.004)), sub, font, cap * 0.55, ink, max_w * 0.8, 0.0)
	return size
