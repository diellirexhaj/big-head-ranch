class_name CityHouse
extends RefCounted
## New Evergreen (city seat): one building - walls, windows with their own night pattern, shop front or stoop,
## fire escape, cornice, roof tank or tower crown. Geometry goes into the block's shared meshes.

const IRON := "#23262c"


static func make(city: Node3D, d: Dictionary, body: SurfaceTool, trim: SurfaceTool, glow: SurfaceTool, tanks: Array) -> void:
	var w: float = d["w"]
	var dep: float = d["d"]
	var floors: int = d["floors"]
	var facing: float = d["facing"]
	var h: float = CityPlan.G_H + CityPlan.F_H * float(floors - 1)
	var base := Transform3D(Basis(Vector3.UP, 0.0 if facing > 0.0 else PI), Vector3(d["cx"], CityPlan.SLAB_Y, d["cz"]))
	var wall := CityBuild.lin(d["wall"])
	var trimc := CityBuild.lin(d["trim"])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d["seed"])
	Props.vc_box(body, Vector3(w - 0.04, h, dep), base * CityBuild.T(0, h * 0.5, 0), wall)
	Props.collider_box(Vector3(w, h, dep), base * CityBuild.T(0, h * 0.5, 0), city)
	# parapet + cornice
	Props.vc_box(body, Vector3(w - 0.04, 0.6, 0.35), base * CityBuild.T(0, h + 0.3, dep * 0.5 - 0.175), wall)
	Props.vc_box(body, Vector3(w - 0.04, 0.6, 0.35), base * CityBuild.T(0, h + 0.3, -dep * 0.5 + 0.175), wall)
	Props.vc_box(body, Vector3(w + 0.1, 0.4, 0.55), base * CityBuild.T(0, h + 0.05, dep * 0.5 + 0.2), trimc)
	Props.vc_box(body, Vector3(w - 0.3, 0.18, 0.3), base * CityBuild.T(0, h - 0.3, dep * 0.5 + 0.12), trimc)
	# faces
	var front := base * CityBuild.T(0, 0, dep * 0.5)
	var back := base * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -dep * 0.5))
	var ground := "shop" if d["shop_f"] != "" else "blank"
	var first := 1 if ground == "shop" else 3
	_face(city, d, rng, front, w, first, ground, d["shop_f"], d["shop_kind"], body, trim, glow)
	if d["back"] == "stoop":
		_face(city, d, rng, back, w, 1, "stoop", "", "", body, trim, glow)
	elif d["back"] == "blank":
		_face(city, d, rng, back, w, 1, "plain", "", "", body, trim, glow)
	# exposed sides (row ends); a plaza cafe gets a shop front on its plaza side
	for side: float in [-1.0, 1.0]:
		var world_low: bool = (side < 0.0) == (facing > 0.0)
		var exposed: bool = d["end_l"] if world_low else d["end_r"]
		if not exposed and d["kind"] != "hotel":
			continue
		var sxf := base * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * w * 0.5, 0, 0))
		var is_cafe: bool = d["side_shop"] != "" and is_equal_approx(float(d["side_dir"]) * facing, side)
		if is_cafe:
			_face(city, d, rng, sxf, dep, 1, "shop", d["side_shop"], "cafe", body, trim, glow)
		else:
			_face(city, d, rng, sxf, dep, 1, "plain", "", "", body, trim, glow)
	if d["style"] == "brick" and floors >= 4 and d["kind"] == "row" and ground == "shop":
		_fire_escape(trim, front, w, floors, rng)
	CityDeco.dress(d, rng, front, w, h, ground == "blank", trim, glow)
	if d["style"] == "tower":
		_crown(body, glow, base, w, dep, h, d)
	elif d["tank"]:
		var tx := rng.randf_range(-w * 0.2, w * 0.2)
		var tz := rng.randf_range(-dep * 0.2, dep * 0.1)
		tanks.append(base * CityBuild.T(tx, h + 2.5, tz))
		for lx: float in [-0.8, 0.8]:
			for lz: float in [-0.8, 0.8]:
				Props.vc_box(trim, Vector3(0.14, 1.3, 0.14), base * CityBuild.T(tx + lx, h + 0.65, tz + lz), CityBuild.lin(IRON))


static func _lit(d: Dictionary, rng: RandomNumberGenerator, fl: int, c: int, floors: int) -> bool:
	var r := rng.randf()
	match int(d["litmode"]):
		0: return r < 0.55
		1: return (fl + c) % 2 == 0 or r < 0.15
		2: return r < 0.25 + 0.6 * float(fl) / float(maxi(floors - 1, 1))
		3: return (c + int(d["seed"]) % 3) % 3 != 0 and r < 0.85
		_: return (fl + int(d["seed"]) % 2) % 2 == 0 and r < 0.9 or r < 0.12
	return false


static func _window(d: Dictionary, rng: RandomNumberGenerator, xf: Transform3D, ww: float, wh: float, lit: bool, body: SurfaceTool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var trimc := CityBuild.lin(d["trim"])
	Props.vc_box(trim, Vector3(ww + 0.22, wh + 0.22, 0.1), xf * CityBuild.T(0, 0, 0.03), trimc)
	Props.vc_box(body, Vector3(ww + 0.4, 0.12, 0.32), xf * CityBuild.T(0, -wh * 0.5 - 0.12, 0.14), trimc)
	var col := Color(CityBuild.LIT[rng.randi_range(0, CityBuild.LIT.size() - 1)])
	if rng.randf() < 0.06:
		col = Color("#a9d4ff")
	col.a = 1.0 if lit else 0.0
	CityBuild.quad(glow, xf * CityBuild.T(0, 0, 0.085), ww, wh, col, Vector2(rng.randf(), rng.randf()))
	Props.vc_box(trim, Vector3(ww, 0.07, 0.03), xf * CityBuild.T(0, 0.05, 0.1), trimc)


static func _face(city: Node3D, d: Dictionary, rng: RandomNumberGenerator, fx: Transform3D, fw: float, first: int, ground: String, shop: String, kind: String, body: SurfaceTool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var floors: int = d["floors"]
	var trimc := CityBuild.lin(d["trim"])
	var n: int = maxi(1, int((fw - 1.0) / 2.5))
	var step := fw / float(n)
	for fl in range(first, floors):
		var y := CityPlan.G_H + float(fl - 1) * CityPlan.F_H + 1.85
		for c in n:
			var x := -fw * 0.5 + step * (float(c) + 0.5)
			_window(d, rng, fx * CityBuild.T(x, y, 0), 1.25, 1.8, _lit(d, rng, fl, c, floors), body, trim, glow)
	if ground == "blank":
		return
	Props.vc_box(body, Vector3(fw - 0.04, 0.3, 0.2), fx * CityBuild.T(0, CityPlan.G_H - 0.1, 0.08), trimc)
	if ground == "plain":
		for c in n:
			var x := -fw * 0.5 + step * (float(c) + 0.5)
			_window(d, rng, fx * CityBuild.T(x, 2.0, 0), 1.25, 1.9, rng.randf() < 0.6, body, trim, glow)
	elif ground == "stoop":
		_stoop(d, rng, fx, fw, n, step, body, trim, glow)
	else:
		_shop(city, d, rng, fx, fw, shop, kind, body, trim, glow)


## Brownstone entrance: a few steps up to a raised door with iron railings.
static func _stoop(d: Dictionary, rng: RandomNumberGenerator, fx: Transform3D, fw: float, n: int, step: float, body: SurfaceTool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var door_c := rng.randi_range(0, n - 1)
	var stone := CityBuild.lin("#a9a092")
	var doorc := CityBuild.lin(d["awn"]).darkened(0.25)
	for c in n:
		var x := -fw * 0.5 + step * (float(c) + 0.5)
		if c != door_c:
			_window(d, rng, fx * CityBuild.T(x, 2.5, 0), 1.25, 1.8, rng.randf() < 0.6, body, trim, glow)
			continue
		for s in 4:
			var sh := 0.2 * float(4 - s)
			Props.vc_box(body, Vector3(1.7, sh, 0.32), fx * CityBuild.T(x, sh * 0.5, 0.16 + 0.32 * float(s)), stone)
		Props.vc_box(trim, Vector3(1.45, 2.75, 0.12), fx * CityBuild.T(x, 0.8 + 1.375, 0.03), CityBuild.lin(d["trim"]))
		Props.vc_box(trim, Vector3(1.15, 2.2, 0.1), fx * CityBuild.T(x, 0.8 + 1.1, 0.07), doorc)
		var fan := Color(CityBuild.LIT[0])
		fan.a = 1.0
		CityBuild.quad(glow, fx * CityBuild.T(x, 3.25, 0.1), 1.1, 0.4, fan, Vector2(0.2, 0.1))
		CityStreet.wreath(trim, fx * CityBuild.T(x, 2.35, 0.16), 0.3)
		CityStreet.spill(fx * CityBuild.T(x, 0, 0.1), 2.6, 2.4, Color(CityBuild.LIT[0]))
		for sx: float in [-0.8, 0.8]:
			var iron := CityBuild.lin(IRON)
			Props.vc_beam(trim, fx * Vector3(x + sx, 1.7, 0.1), fx * Vector3(x + sx, 0.95, 1.25), 0.06, iron)
			Props.vc_beam(trim, fx * Vector3(x + sx, 0.0, 1.25), fx * Vector3(x + sx, 0.95, 1.25), 0.07, iron)


## Shop front: big lit window, door, awning with valance and a name board.
static func _shop(city: Node3D, d: Dictionary, rng: RandomNumberGenerator, fx: Transform3D, fw: float, shop: String, kind: String, body: SurfaceTool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var awn := CityBuild.lin(d["awn"])
	var dark := CityBuild.lin("#24272e")
	var frame := CityBuild.lin(d["trim"]).darkened(0.1)
	var door_x := 0.0 if fw < 7.5 or kind == "hotel" else (fw * 0.5 - 1.5) * (1.0 if rng.randf() < 0.5 else -1.0)
	var door_w := 2.4 if kind == "hotel" else 1.2
	var warm := Color(CityBuild.LIT[rng.randi_range(0, 3)])
	warm.a = 1.0
	if kind == "club":
		warm = Color("#7fa8ff")
		warm.a = 1.0
	# door
	Props.vc_box(trim, Vector3(door_w + 0.3, 2.75, 0.14), fx * CityBuild.T(door_x, 1.375, 0.03), frame)
	Props.vc_box(trim, Vector3(door_w, 2.5, 0.1), fx * CityBuild.T(door_x, 1.25, 0.08), awn.darkened(0.35))
	CityBuild.quad(glow, fx * CityBuild.T(door_x, 1.7, 0.135), door_w - 0.35, 1.2, warm)
	# windows left and right of the door
	var spans: Array[Vector2] = [Vector2(-fw * 0.5 + 0.45, door_x - door_w * 0.5 - 0.35), Vector2(door_x + door_w * 0.5 + 0.35, fw * 0.5 - 0.45)]
	for sp: Vector2 in spans:
		var ln := sp.y - sp.x
		if ln < 0.9:
			continue
		var cx := (sp.x + sp.y) * 0.5
		Props.vc_box(trim, Vector3(ln + 0.2, 3.0, 0.12), fx * CityBuild.T(cx, 1.6, 0.02), frame)
		Props.vc_box(trim, Vector3(ln + 0.24, 0.6, 0.2), fx * CityBuild.T(cx, 0.3, 0.06), dark if kind != "cafe" else awn.darkened(0.3))
		if kind == "club":
			Props.vc_box(trim, Vector3(ln, 2.3, 0.1), fx * CityBuild.T(cx, 1.8, 0.06), dark)
			CityBuild.quad(glow, fx * CityBuild.T(cx, 2.2, 0.12), minf(ln - 0.4, 1.6), 1.0, warm)
		else:
			var shopc := warm
			shopc.a = 0.9
			CityBuild.quad(glow, fx * CityBuild.T(cx, 1.8, 0.09), ln, 2.3, shopc, Vector2(ln, 2.3))
			CityStreet.spill(fx * CityBuild.T(cx, 0, 0.1), ln + 1.2, 3.3, warm)
			var bars := int(ln / 1.6)
			for b in bars:
				Props.vc_box(trim, Vector3(0.07, 2.3, 0.04), fx * CityBuild.T(sp.x + ln * float(b + 1) / float(bars + 1), 1.8, 0.1), frame)
	# awning (striped for food places) + valance
	var aw := fw - 0.5 if kind != "hotel" else 4.2
	var ad := 1.5 if kind != "hotel" else 4.0
	var tilt := 0.36 if kind != "hotel" else 0.04
	var axf := fx * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(door_x if kind == "hotel" else 0.0, 3.3, 0.05)) * CityBuild.T(0, 0, ad * 0.5)
	var stripes := int(aw / 0.8) if kind == "food" or kind == "cafe" else 1
	for s in stripes:
		var sw := aw / float(stripes)
		var col := awn if s % 2 == 0 else CityBuild.lin("#f1ead8")
		Props.vc_box(trim, Vector3(sw, 0.08, ad), axf * CityBuild.T(-aw * 0.5 + sw * (float(s) + 0.5), 0, 0), col)
		Props.vc_box(trim, Vector3(sw, 0.28, 0.05), axf * CityBuild.T(-aw * 0.5 + sw * (float(s) + 0.5), -0.16, ad * 0.5), col)
	if kind == "hotel":
		for px: float in [-1.9, 1.9]:
			Props.vc_box(trim, Vector3(0.1, 3.2, 0.1), fx * CityBuild.T(door_x + px, 1.6, 3.85), CityBuild.lin("#c9a24a"))
		Props.vc_box(trim, Vector3(3.2, 0.03, 4.0), fx * CityBuild.T(door_x, 0.02, 2.0), CityBuild.lin("#8a1f3a"))
	# name board with a thin glowing line above and below
	var bw := minf(fw - 0.8, 9.0)
	Props.vc_box(trim, Vector3(bw, 0.8, 0.14), fx * CityBuild.T(0, 3.93, 0.06), dark)
	var neon := Color(d["awn"]).lightened(0.35)
	neon.a = 0.5
	CityBuild.quad(glow, fx * CityBuild.T(0, 4.36, 0.14), bw, 0.05, neon)
	CityBuild.quad(glow, fx * CityBuild.T(0, 3.5, 0.14), bw, 0.05, neon)
	CityBuild.label(city, fx * CityBuild.T(0, 3.93, 0.15), shop, bw - 0.5, 0.62, Color("#ffe9b8"))


static func _fire_escape(trim: SurfaceTool, fx: Transform3D, fw: float, floors: int, rng: RandomNumberGenerator) -> void:
	var iron := CityBuild.lin(IRON)
	var n: int = maxi(1, int((fw - 1.0) / 2.5))
	var step := fw / float(n)
	var x := -fw * 0.5 + step * (float(rng.randi_range(0, n - 1)) + 0.5)
	for fl in range(1, floors):
		var y := CityPlan.G_H + float(fl - 1) * CityPlan.F_H + 0.75
		Props.vc_box(trim, Vector3(2.5, 0.06, 0.95), fx * CityBuild.T(x, y, 0.6), iron)
		Props.vc_box(trim, Vector3(2.5, 0.05, 0.05), fx * CityBuild.T(x, y + 0.95, 1.05), iron)
		for px: float in [-1.22, -0.6, 0.0, 0.6, 1.22]:
			Props.vc_box(trim, Vector3(0.04, 0.95, 0.04), fx * CityBuild.T(x + px, y + 0.475, 1.05), iron)
		if fl > 1:
			Props.vc_beam(trim, fx * Vector3(x - 1.0, y - CityPlan.F_H, 0.85), fx * Vector3(x + 1.0, y, 0.85), 0.07, iron)
			Props.vc_beam(trim, fx * Vector3(x - 1.0, y - CityPlan.F_H, 0.45), fx * Vector3(x + 1.0, y, 0.45), 0.07, iron)
	Props.vc_beam(trim, fx * Vector3(x - 1.0, CityPlan.G_H + 0.75, 0.9), fx * Vector3(x - 1.0, 3.4, 0.9), 0.06, iron)


## Tower top: a set-back crown with a band of light and a spire.
static func _crown(body: SurfaceTool, glow: SurfaceTool, base: Transform3D, w: float, dep: float, h: float, d: Dictionary) -> void:
	var wall := CityBuild.lin(d["wall"])
	var cw := w * 0.72
	var cd := dep * 0.72
	Props.vc_box(body, Vector3(cw, 3.0, cd), base * CityBuild.T(0, h + 1.5, 0), wall)
	Props.vc_box(body, Vector3(cw * 0.5, 2.0, cd * 0.5), base * CityBuild.T(0, h + 4.0, 0), wall.lightened(0.1))
	Props.vc_box(body, Vector3(0.18, 4.0, 0.18), base * CityBuild.T(0, h + 7.0, 0), CityBuild.lin("#c9a24a"))
	var lamp := Color("#ffd27a")
	lamp.a = 0.5
	Props.vc_box(glow, Vector3(cw + 0.12, 0.3, cd + 0.12), base * CityBuild.T(0, h + 2.6, 0), lamp)
	Props.vc_box(glow, Vector3(cw * 0.5 + 0.12, 0.25, cd * 0.5 + 0.12), base * CityBuild.T(0, h + 4.7, 0), lamp)
	var red := Color("#ff4a3a")
	red.a = 0.5
	Props.vc_box(glow, Vector3(0.4, 0.4, 0.4), base * CityBuild.T(0, h + 9.1, 0), red)
