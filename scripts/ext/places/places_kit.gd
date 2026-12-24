class_name PlacesKit
extends RefCounted
## Places seat: the building kit. Everything a place is made of goes into a few merged meshes (one draw each):
## out (snow on top), inn (indoor, no snow), glow (warm emissive panes and lamps), plus ONE StaticBody3D with a
## box shape per solid piece. Numbers are in the place's own frame (its anchor: +Z looks at the street).
## Usage: var k := PlacesKit.new(); k.box(...); k.wall(...); k.commit(node, "School", 260.0)

var out := Props.vc_begin()
var inn := Props.vc_begin()
var glow := Props.vc_begin()
var cols: Array = []          # [size, Transform3D]
var n_out := 0
var n_inn := 0
var n_glow := 0
var tris := 0

const WOOD := Color("#6b4f3a")
const WOOD_DARK := Color("#4a3628")
const WOOD_OLD := Color("#7d6a58")
const STONE := Color("#8d8a86")
const STONE_DARK := Color("#6e6b68")
const BRICK := Color("#8a4b3c")
const IRON := Color("#2f3136")
const RUST := Color("#7a4a2c")
const SLATE := Color("#4f5560")
const SNOW := Color("#eef2f6")
const IVY := Color("#3f5a3a")
const WARM := Color("#ffc46b")
const PLASTER := Color("#c9bba3")
const CREAM := Color("#e9dcc0")

static var _glow_mat: Material = null


## A solid box. inside = indoor surface (no snow); col_too = also a collider.
func box(size: Vector3, xf: Transform3D, color: Color, inside: bool = false, col_too: bool = false) -> void:
	Props.vc_box(inn if inside else out, size, xf, color)
	if inside:
		n_inn += 1
	else:
		n_out += 1
	tris += 12
	if col_too:
		cols.append([size, xf])


## Shorthand: an axis-aligned box at p.
func b(size: Vector3, p: Vector3, color: Color, inside: bool = false, col_too: bool = false) -> void:
	box(size, Transform3D(Basis.IDENTITY, p), color, inside, col_too)


## A box turned about Y by yaw.
func by(size: Vector3, p: Vector3, yaw: float, color: Color, inside: bool = false, col_too: bool = false) -> void:
	box(size, Transform3D(Basis(Vector3.UP, yaw), p), color, inside, col_too)


func beam(a: Vector3, c: Vector3, thick: float, color: Color, inside: bool = false) -> void:
	Props.vc_beam(inn if inside else out, a, c, thick, color)
	tris += 12


func lit(size: Vector3, xf: Transform3D, color: Color = WARM) -> void:
	Props.vc_box(glow, size, xf, color)
	n_glow += 1
	tris += 12


func collider(size: Vector3, xf: Transform3D) -> void:
	cols.append([size, xf])


## A straight wall from a to c (x, z on the floor at y0), height h, thickness th. holes: [[u0, u1, v0, v1], ...]
## measured along the wall from a (u) and up from y0 (v): doorways and windows. Both faces get the wall colour;
## inner_col (when set) paints a thin indoor skin on the side of `toward` (the room's middle) so the room
## inside has no snow. Every solid piece is also a collider. keep (0..1 per metre, optional Callable) lets a ruin
## lose the top of the wall: keep.call(u) -> height left at u.
func wall(a: Vector2, c: Vector2, y0: float, h: float, th: float, color: Color, holes: Array = [], inner_col: Variant = null, keep: Callable = Callable(), toward: Vector2 = Vector2.INF) -> void:
	var d := c - a
	var ln := d.length()
	if ln < 0.05:
		return
	var dir := d / ln
	var yaw := atan2(dir.x, dir.y) - PI * 0.5   # +X of the piece runs along the wall
	var bas := Basis(Vector3.UP, yaw)
	var nrm := Vector2(-dir.y, dir.x)   # the indoor skin goes on the side of `toward` (the room's middle)
	if toward != Vector2.INF and nrm.dot(toward - (a + c) * 0.5) < 0.0:
		nrm = -nrm
	# cut the wall into columns at every hole edge
	var cuts: Array = [0.0, ln]
	for hl: Array in holes:
		cuts.append(clampf(float(hl[0]), 0.0, ln))
		cuts.append(clampf(float(hl[1]), 0.0, ln))
	if keep.is_valid():
		var step := 1.4
		var u := step
		while u < ln - 0.3:
			cuts.append(u)
			u += step
	cuts.sort()
	for i in cuts.size() - 1:
		var u0: float = cuts[i]
		var u1: float = cuts[i + 1]
		if u1 - u0 < 0.02:
			continue
		var um := (u0 + u1) * 0.5
		var top := h
		if keep.is_valid():
			top = clampf(float(keep.call(um)), 0.0, h)
		# the vertical spans of this column that are solid
		var spans: Array = [[0.0, top]]
		for hl: Array in holes:
			if um > float(hl[0]) and um < float(hl[1]):
				var nsp: Array = []
				for s: Array in spans:
					var v0 := float(hl[2])
					var v1 := float(hl[3])
					if v1 <= float(s[0]) or v0 >= float(s[1]):
						nsp.append(s)
						continue
					if v0 > float(s[0]):
						nsp.append([float(s[0]), v0])
					if v1 < float(s[1]):
						nsp.append([v1, float(s[1])])
				spans = nsp
		for s: Array in spans:
			var sh := float(s[1]) - float(s[0])
			if sh < 0.03:
				continue
			var mid2 := a + dir * um
			var p := Vector3(mid2.x, y0 + float(s[0]) + sh * 0.5, mid2.y)
			var size := Vector3(u1 - u0 + 0.004, sh, th)
			box(size, Transform3D(bas, p), color, false, true)
			if inner_col != null:
				var q := p + Vector3(nrm.x, 0, nrm.y) * (th * 0.5 + 0.012)
				box(Vector3(u1 - u0 + 0.004, sh, 0.02), Transform3D(bas, q), inner_col, true)


## A window frame in a wall hole: sill, frame bars, and either warm glass (lit), dark glass with a crack, or
## nothing but a few shards (broken). centre on the wall's middle line, yaw like wall() pieces.
func window(cen: Vector3, yaw: float, w: float, h: float, th: float, kind: String, frame: Color = WOOD_DARK) -> void:
	var bas := Basis(Vector3.UP, yaw)
	var xf := Transform3D(bas, cen)
	box(Vector3(w + 0.2, 0.08, th + 0.12), xf * Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.5 - 0.04, 0)), STONE)
	box(Vector3(w, 0.07, 0.08), xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5 - 0.035, 0)), frame)
	box(Vector3(0.07, h, 0.08), xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5 + 0.035, 0, 0)), frame)
	box(Vector3(0.07, h, 0.08), xf * Transform3D(Basis.IDENTITY, Vector3(w * 0.5 - 0.035, 0, 0)), frame)
	box(Vector3(0.06, h, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), frame)
	box(Vector3(w, 0.06, 0.06), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), frame)
	match kind:
		"lit":
			lit(Vector3(w - 0.1, h - 0.1, 0.03), xf, WARM)
		"dark":
			box(Vector3(w - 0.1, h - 0.1, 0.02), xf, Color("#2c3a4a"), true)
		"broken":
			# the lower panes still in, cracked and dark, with a jagged top; the upper ones gone to the snow
			box(Vector3(w * 0.5 - 0.1, h * 0.28, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.25, -h * 0.36, 0)), Color("#34424f"), true)
			box(Vector3(w * 0.22, h * 0.12, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.36, -h * 0.16, 0)), Color("#34424f"), true)
			box(Vector3(w * 0.5 - 0.1, h * 0.16, 0.02), xf * Transform3D(Basis.IDENTITY, Vector3(w * 0.25, -h * 0.42, 0)), Color("#3a4a58"), true)
		"boarded":
			for i in 3:
				box(Vector3(w + 0.1, 0.16, 0.04), xf * Transform3D(Basis(Vector3(0, 0, 1), 0.12 * float(i - 1)), Vector3(0, (float(i) - 1.0) * h * 0.3, th * 0.5 + 0.03)), WOOD_OLD)


## A pitched roof over a w x d box at height y (ridge along X), pitch rise r, eave overhang o. holes: [x0, x1]
## pieces of the roof that fell in (on both slopes). The underside is indoor.
func roof(cx: float, cz: float, w: float, d: float, y: float, r: float, o: float, color: Color, holes: Array = [], inside_col: Color = WOOD_DARK) -> void:
	var half := d * 0.5 + o
	var slope := sqrt(half * half + r * r)
	var ang := atan2(r, half)
	var segs: Array = [[cx - w * 0.5 - o, cx + w * 0.5 + o]]
	for hl: Array in holes:
		var nsg: Array = []
		for s: Array in segs:
			if float(hl[1]) <= float(s[0]) or float(hl[0]) >= float(s[1]):
				nsg.append(s)
				continue
			if float(hl[0]) > float(s[0]):
				nsg.append([float(s[0]), float(hl[0])])
			if float(hl[1]) < float(s[1]):
				nsg.append([float(hl[1]), float(s[1])])
		segs = nsg
	for s: Array in segs:
		var sw := float(s[1]) - float(s[0])
		var sx := (float(s[0]) + float(s[1])) * 0.5
		for side: float in [1.0, -1.0]:
			var bas := Basis(Vector3.RIGHT, ang * side)
			var p := Vector3(sx, y + r * 0.5, cz + side * half * 0.5)
			box(Vector3(sw, 0.16, slope), Transform3D(bas, p), color, false, true)
			box(Vector3(sw, 0.02, slope), Transform3D(bas, p - bas.y * 0.09), inside_col, true)
	# gable ends: triangles from stacked strips
	for gx: float in [cx - w * 0.5, cx + w * 0.5]:
		var on := false
		for s: Array in segs:
			if gx >= float(s[0]) - 0.01 and gx <= float(s[1]) + 0.01:
				on = true
		if not on:
			continue
		var steps := 6
		for i in steps:
			var t := (float(i) + 0.5) / float(steps)
			var ww := d * (1.0 - t)
			box(Vector3(0.3, r / float(steps) + 0.01, ww), Transform3D(Basis.IDENTITY, Vector3(gx, y + r * t, cz)), color.darkened(0.08), false, false)


## A heap of rubble (bricks, stone, a beam) on the floor at p, radius rad.
func rubble(p: Vector3, rad: float, seed_n: int, color: Color = STONE, inside: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9173 + seed_n * 31
	var n := int(rad * 7.0) + 3
	for i in n:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * rad
		var s := Vector3(rng.randf_range(0.2, 0.5), rng.randf_range(0.1, 0.3), rng.randf_range(0.15, 0.4))
		var q := p + Vector3(cos(a) * r, s.y * 0.5 * (1.0 - r / rad) + s.y * 0.3, sin(a) * r)
		box(s, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), q), color.darkened(rng.randf() * 0.2), inside)
	if seed_n % 2 == 0:
		var a2 := rng.randf() * TAU
		beam(p + Vector3(cos(a2), 0.1, sin(a2)) * rad, p + Vector3(-cos(a2) * rad * 0.6, rad * 0.5, -sin(a2) * rad * 0.6), 0.18, WOOD_OLD, inside)


## Ivy / creeper over a wall face: thin dark-green strips hanging from top at a point (nature taking it back).
func ivy(p: Vector3, yaw: float, w: float, h: float, seed_n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421 + seed_n * 17
	var bas := Basis(Vector3.UP, yaw)
	var n := int(w * 2.0) + 2
	for i in n:
		var x := (float(i) / float(n - 1) - 0.5) * w + rng.randf_range(-0.1, 0.1)
		var hh := h * rng.randf_range(0.35, 1.0)
		box(Vector3(rng.randf_range(0.18, 0.4), hh, 0.05), Transform3D(bas, p + bas * Vector3(x, -hh * 0.5, 0)), IVY.darkened(rng.randf() * 0.25))


## Weather on an outside wall face (its middle at p, facing yaw's +Z): boards gone missing (dark gaps), a few
## hanging loose, damp stains at the foot, a drift of snow against it.
func weather(p: Vector3, yaw: float, w: float, h: float, seed_n: int, avoid: Array = [], drift_too: bool = true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6113 + seed_n * 13
	var bas := Basis(Vector3.UP, yaw)
	var n := int(w * h / 3.0) + 3
	for i in n:
		var x := rng.randf_range(-w * 0.5 + 0.4, w * 0.5 - 0.4)
		var y := rng.randf_range(0.5, h - 0.4)
		var bad := false
		for a: Array in avoid:   # [x0, x1, y0, y1] openings in the face's own numbers
			if x > float(a[0]) - 0.6 and x < float(a[1]) + 0.6 and y > float(a[2]) - 0.3 and y < float(a[3]) + 0.3:
				bad = true
		if bad:
			continue
		var bw := rng.randf_range(0.5, 1.6)
		if i % 4 == 0:
			box(Vector3(bw, 0.17, 0.03), Transform3D(bas * Basis(Vector3(0, 0, 1), rng.randf_range(-0.35, 0.35)), p + bas * Vector3(x, y, 0.05)), WOOD_OLD)
		else:
			box(Vector3(bw, 0.16, 0.02), Transform3D(bas, p + bas * Vector3(x, y, 0.025)), Color("#3e352d"))
	for i in int(w / 2.5) + 1:
		var x2 := rng.randf_range(-w * 0.5 + 0.5, w * 0.5 - 0.5)
		box(Vector3(rng.randf_range(0.6, 1.4), rng.randf_range(0.3, 0.7), 0.015), Transform3D(bas, p + bas * Vector3(x2, 0.35, 0.02)), Color("#5f574c"))
	if drift_too:
		box(Vector3(w * 0.9, 0.35, 0.8), Transform3D(bas, p + bas * Vector3(0, -0.02 + 0.17, 0.45)), SNOW)


## A small spruce sapling growing out of a ruin (cone layers).
func sapling(p: Vector3, h: float, inside: bool = false) -> void:
	var col := Color("#2f4a36")
	b(Vector3(0.12, h * 0.3, 0.12), p + Vector3(0, h * 0.15, 0), WOOD_DARK, inside)
	for i in 3:
		var t := float(i) / 3.0
		var w := h * 0.55 * (1.0 - t * 0.7)
		by(Vector3(w, h * 0.28, w), p + Vector3(0, h * (0.3 + t * 0.55), 0), 0.4 * float(i), col.lightened(t * 0.1), inside)


## Snow drift lying on a floor / against a wall.
func drift(p: Vector3, size: Vector3) -> void:
	box(size, Transform3D(Basis.IDENTITY, p + Vector3(0, size.y * 0.5, 0)), SNOW, false)
	box(size * Vector3(0.7, 0.6, 0.7), Transform3D(Basis.IDENTITY, p + Vector3(0, size.y * 1.1, 0)), SNOW, false)


static func glow_mat() -> Material:
	if _glow_mat != null:
		return _glow_mat
	var m := Toon.mat(Color.WHITE, 0.0, 1.0)
	if m is ShaderMaterial:
		m = (m as ShaderMaterial).duplicate()
		(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
		(m as ShaderMaterial).set_shader_parameter("emission_from_color", true)
		(m as ShaderMaterial).set_shader_parameter("emission_strength", 1.6)
	else:
		(m as StandardMaterial3D).vertex_color_use_as_albedo = true
	_glow_mat = m
	return m


## Puts everything into `parent` (already at its anchor): up to three meshes and one body. vis = draw distance.
func commit(parent: Node3D, label: String, vis: float = 0.0, shadows: bool = true) -> void:
	if n_out > 0:
		var a := Props.vc_commit(out, parent, 1.0, vis, shadows)
		a.name = label + "_out"
	if n_inn > 0:
		var c := Props.vc_commit(inn, parent, 0.0, vis * 0.5 if vis > 0.0 else 0.0, false)
		c.name = label + "_in"
	if n_glow > 0:
		var g := MeshInstance3D.new()
		g.mesh = glow.commit()
		g.material_override = glow_mat()
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis > 0.0:
			g.visibility_range_end = vis * 1.6 * Settings.view_scale()
		g.name = label + "_glow"
		parent.add_child(g)
	if not cols.is_empty():
		var sb := StaticBody3D.new()
		sb.name = label + "_body"
		sb.collision_layer = 1
		sb.collision_mask = 0
		for cv: Array in cols:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = cv[0]
			cs.shape = bs
			cs.transform = cv[1]
			sb.add_child(cs)
		parent.add_child(sb)


## A gate that closes a road on purpose (the story opens it): the node and everything under it go into the
## group "road_gate", which the new-map audit leaves out of its "on the road" check.
static func mark_road_gate(n: Node) -> void:
	n.add_to_group("road_gate")
	for c: Node in n.get_children():
		mark_road_gate(c)


## A warm light (night only unless always): toggled with the world's night lights.
static func light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, always: bool = false) -> OmniLight3D:
	var ol := OmniLight3D.new()
	ol.position = pos
	ol.light_color = col
	ol.light_energy = energy
	ol.omni_range = rng
	ol.omni_attenuation = 1.3
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 80.0
	ol.distance_fade_length = 30.0
	if not always:
		ol.add_to_group("night_light")
		ol.visible = false
	parent.add_child(ol)
	return ol


## A model from the art seat, toon-lit, as one joined mesh.
static func model(parent: Node3D, path: String, xf: Transform3D, snow: float = 0.0, still: bool = true) -> Node3D:
	var n := Props.load_static(path, 1.0, snow) if still else Props.load_model(path, 1.0, snow)
	if n == null:
		return null
	parent.add_child(n)
	n.transform = xf * Transform3D(Basis.IDENTITY.scaled(n.scale), Vector3.ZERO) if n.scale != Vector3.ONE else xf
	return n


## A sign board with text (Label3D in our sign font), facing +Z of xf.
static func sign_text(parent: Node3D, text: String, xf: Transform3D, px: int = 64, color: Color = Color("#f3ead2")) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.006
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.shaded = false
	var f: Variant = load("res://assets/fonts/signs/BHRSignBold.ttf") if ResourceLoader.exists("res://assets/fonts/signs/BHRSignBold.ttf") else null
	if f is Font:
		l.font = f
	l.transform = xf
	l.visibility_range_end = 60.0
	parent.add_child(l)
	return l
