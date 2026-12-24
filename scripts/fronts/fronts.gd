class_name Fronts
extends RefCounted
## Building fronts as a kit (art seat; docs/full/ART_UI_PLAN.md 8.1): the parts that give a plain building
## box depth and character - porch with steps and posts, stoop, door with frame and wreath, windows with
## frames, shutters and boxes, shop window with goods in it, bay window, awning, chimney, cornice, roof
## clutter, yard pieces - and recipes that pick and place them by the kind of lot, varied from ONE number.
##
##   Fronts.add(st, xf, size, kind, n, opts)    appends the whole front of one building to the caller's
##                                              SurfaceTool (Props.vc_begin / vc_commit): a district = one draw
##   Fronts.make(size, kind, n, opts) -> Node3D the same as its own mesh (for a single building or a test)
##
## xf   = the building's place: origin in the middle of its box on the floor, +Z to its street
##        (exactly MapPlan.lot_xform(lot)).      size = its box: frontage, height, depth (metres).
## kind = the lot kind: "house", "rural", "shop", "block", "big", "ruin" (anything else: nothing).
## n    = any whole number that stays the same for this lot (its index): every choice comes from it.
## opts (all optional):
##   facade (bool, default true)  true: the kit also draws door and windows (for a plain box).
##                                false: only what never needs to know where a model's own windows are
##                                (porch or stoop, awning, signs, chimney, cornice, roof clutter, yard).
##   door_x (metres from the middle of the front; default picked)   wall_h (height of the wall under the roof)
##   sign (the shop's name: fascia and hanging sign)   number (house number text)   window_text
##   yard (metres of free ground in front, default 2.4 houses / 1.3 shops)   porch, awning, chimney (bool to force)
## Each part is also a function of its own (door, window, shop_window, bay_window, awning, porch, stoop,
## chimney, cornice, roof_clutter, lamp and the yard pieces) for builders that place parts by hand; their
## first frame `wf` has its origin ON THE WALL with +Z pointing out of it.

const TRIMS: Array = ["#f3ead6", "#ebe6dc", "#dccdaa", "#f3ead6"]
const DOORS: Array = ["#7a2e2a", "#2f4a3a", "#24364f", "#b0792e", "#4a3426", "#56707c"]
const STRIPES: Array = [["#b8473d", "#f3ead6"], ["#3e6b52", "#f3ead6"], ["#2f4668", "#f3ead6"], ["#c9952f", "#f3ead6"], ["#6e3b52", "#f3ead6"]]
const GOODS: Array = ["#b8473d", "#c9952f", "#3e6b52", "#2f4668", "#d9c9a3", "#6e3b52", "#e6e2d6"]
const TERRACOTTA := Color("#a0522d")


## Night glow (opt-in): set `Fronts.glow_st = Props.vc_begin()` before a batch of add() calls and the lit window
## panes go there instead; then `Fronts.commit_glow(parent)` makes them one more mesh that glows warm at night
## (the toon shader's emission, tamed by day). Left null, lit panes are plain colour as before.
static var glow_st: SurfaceTool = null


static func commit_glow(parent: Node3D, vis_end: float = 0.0) -> MeshInstance3D:
	if glow_st == null:
		return null
	var mi := Props.vc_commit(glow_st, parent, 0.0, vis_end, false)
	var m := Toon.mat(Color.WHITE, 0.0, 1.4)
	if m is ShaderMaterial:
		m = (m as ShaderMaterial).duplicate()
		(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
		(m as ShaderMaterial).set_shader_parameter("emission_from_color", true)
	mi.material_override = m
	mi.name = "FrontsGlow"
	glow_st = null
	return mi


static func make(size: Vector3, kind: String, n: int, opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "Front_" + kind
	var st := Props.vc_begin()
	add(st, Transform3D.IDENTITY, size, kind, n, opts)
	Props.vc_commit(st, root, float(opts.get("snow", 1.0)), float(opts.get("vis", 140.0)), true)
	return root


static func add(st: SurfaceTool, xf: Transform3D, size: Vector3, kind: String, n: int, opts: Dictionary = {}) -> void:
	match kind:
		"house", "rural":
			_house(st, xf, size, kind, n, opts)
		"shop":
			_shop(st, xf, size, n, opts)
		"block":
			_block(st, xf, size, n, opts)
		"big":
			_big(st, xf, size, n, opts)
		"ruin":
			_ruin(st, xf, size, n, opts)


static func _wall(xf: Transform3D, x: float, y: float, zf: float) -> Transform3D:
	return xf * Transform3D(Basis.IDENTITY, Vector3(x, y, zf))


static func _c(hex: Variant) -> Color:
	return Color.html(String(hex))


# ============================================================================================ recipes
static func _house(st: SurfaceTool, xf: Transform3D, size: Vector3, kind: String, n: int, opts: Dictionary) -> void:
	var w := size.x
	var zf := size.z * 0.5
	var facade := bool(opts.get("facade", true))
	var wall_h := float(opts.get("wall_h", size.y * 0.62))
	var trim := _c(FrontGeo.pick(n, 1, TRIMS))
	var dcol := _c(FrontGeo.pick(n, 2, DOORS))
	var door_x := float(opts.get("door_x", 0.0 if w < 5.0 else float(FrontGeo.pick(n, 3, [-0.22, 0.0, 0.22])) * w))
	door_x = clampf(door_x, -w * 0.5 + 1.0, w * 0.5 - 1.0)
	var has_porch := bool(opts.get("porch", kind == "rural" or FrontGeo.chance(n, 4, 0.6)))
	if facade:
		# depth for a plain box: corner boards, a stone or painted plinth, an eave board under the roof
		var plinth := FrontGeo.STONE if FrontGeo.chance(n, 16, 0.5) else trim.darkened(0.35)
		FrontGeo.box(st, _wall(xf, 0.0, 0.0, zf), Vector3(w + 0.08, 0.42, 0.08), Vector3(0, 0.21, 0.04), plinth)
		for side: float in [-1.0, 1.0]:
			FrontGeo.box(st, _wall(xf, side * (w * 0.5 - 0.07), 0.0, zf), Vector3(0.18, wall_h, 0.07), Vector3(0, wall_h * 0.5, 0.045), trim)
		FrontGeo.box(st, _wall(xf, 0.0, wall_h, zf), Vector3(w + 0.1, 0.22, 0.08), Vector3(0, -0.11, 0.05), trim)
		if FrontGeo.chance(n, 17, 0.7):     # gutter along the eave and a downpipe at the corner away from the door
			var gcol := Color("#5d6168") if FrontGeo.chance(n, 18, 0.5) else trim.darkened(0.2)
			FrontGeo.box(st, _wall(xf, 0.0, wall_h, zf), Vector3(w + 0.3, 0.11, 0.13), Vector3(0, -0.02, 0.17), gcol)
			var px := (-1.0 if door_x > 0.0 else 1.0) * (w * 0.5 - 0.32)
			FrontGeo.box(st, _wall(xf, px, 0.0, zf), Vector3(0.08, wall_h, 0.08), Vector3(0, wall_h * 0.5, 0.15), gcol)
			FrontGeo.box(st, _wall(xf, px, 0.0, zf), Vector3(0.1, 0.06, 0.26), Vector3(0, 0.08, 0.24), gcol)
		door(st, _wall(xf, door_x, 0.0, zf), n, {"col": dcol, "trim": trim, "wreath": FrontGeo.chance(n, 5, 0.6)})
		# windows: one each side of the door where there is room, the same again on every upper floor
		var floors := maxi(1, int(round(wall_h / 3.0)))
		var spots: Array = []
		for side: float in [-1.0, 1.0]:
			var edge := side * w * 0.5
			var room := absf(edge - door_x) - 0.75
			if room >= 1.5:
				spots.append(door_x + side * (0.75 + room * 0.5))
		for fl in floors:
			var xs: Array = spots.duplicate()
			if fl > 0:
				xs.append(door_x)
			for i in xs.size():
				var ww := 1.15 if fl == 0 else 1.0
				window(st, _wall(xf, float(xs[i]), 1.55 + 3.0 * fl, zf), ww, 1.3, n + i * 7 + fl * 13,
					{"trim": trim, "shutters": FrontGeo.chance(n, 6, 0.65), "shutter_col": dcol.darkened(0.1),
					"lit": FrontGeo.chance(n + i + fl * 3, 7, 0.4), "box": fl == 0 and FrontGeo.chance(n + i, 8, 0.35)})
	if has_porch:
		var pw := clampf(maxf(2.8, w * 0.62), 2.4, w - 0.4)
		var px := clampf(door_x, -w * 0.5 + pw * 0.5 + 0.1, w * 0.5 - pw * 0.5 - 0.1)
		porch(st, _wall(xf, px, 0.0, zf), pw, 1.7 if kind == "rural" else 1.45, 2.5, n, {"trim": trim, "step_x": door_x - px, "bench": FrontGeo.chance(n, 9, 0.45)})
	else:
		stoop(st, _wall(xf, door_x, 0.0, zf), 1.1, n)
		lamp(st, _wall(xf, door_x + 0.85, 1.85, zf), n)
	var num := String(opts.get("number", ""))
	if num != "":
		Signs.add(st, _wall(xf, door_x - 0.82, 1.62, zf), "number", num, {"n": n})
	if bool(opts.get("chimney", kind == "rural" or FrontGeo.chance(n, 10, 0.75))):
		var cx := (1.0 if FrontGeo.chance(n, 11, 0.5) else -1.0) * w * 0.27
		var foot := wall_h * 0.9
		chimney(st, xf * Transform3D(Basis.IDENTITY, Vector3(cx, foot, -size.z * 0.12)), size.y - foot + 0.85, n)
	var yd := float(opts.get("yard", 2.4))
	if yd >= 1.0:
		_yard_house(st, xf, w, zf, yd, door_x, has_porch, kind, n)


static func _shop(st: SurfaceTool, xf: Transform3D, size: Vector3, n: int, opts: Dictionary) -> void:
	var w := size.x
	var zf := size.z * 0.5
	var facade := bool(opts.get("facade", true))
	var wall_h := float(opts.get("wall_h", size.y))
	var trim := _c(FrontGeo.pick(n, 1, TRIMS))
	var dcol := _c(FrontGeo.pick(n, 2, DOORS))
	var name := String(opts.get("sign", ""))
	var centred := w >= 7.0 and FrontGeo.chance(n, 3, 0.5)
	var door_x := float(opts.get("door_x", 0.0 if centred else (1.0 if FrontGeo.chance(n, 12, 0.5) else -1.0) * (w * 0.5 - 1.05)))
	var top := 2.55                                   # top of the shop windows and the door frame
	if facade:
		for side: float in [-1.0, 1.0]:     # corner pilasters and a string course over the shop front
			FrontGeo.box(st, _wall(xf, side * (w * 0.5 - 0.12), 0.0, zf), Vector3(0.26, wall_h, 0.09), Vector3(0, wall_h * 0.5, 0.05), trim.darkened(0.06))
		if wall_h >= 4.2:
			FrontGeo.box(st, _wall(xf, 0.0, top + 1.25, zf), Vector3(w + 0.06, 0.16, 0.12), Vector3(0, 0, 0.06), trim)
		door(st, _wall(xf, door_x, 0.0, zf), n, {"col": dcol, "trim": trim, "glass": true, "h": 2.15})
		var spans: Array = []                         # [from, to] along the front, left and right of the door
		if door_x - 0.75 - (-w * 0.5 + 0.35) >= 1.2:
			spans.append([-w * 0.5 + 0.35, door_x - 0.75])
		if (w * 0.5 - 0.35) - (door_x + 0.75) >= 1.2:
			spans.append([door_x + 0.75, w * 0.5 - 0.35])
		for si in spans.size():
			var a := float(spans[si][0])
			var b := float(spans[si][1])
			var txt := String(opts.get("window_text", "")) if si == 0 else ""
			shop_window(st, _wall(xf, (a + b) * 0.5, 0.0, zf), b - a, top - 0.05, n + si * 5, {"trim": trim, "panel": dcol.darkened(0.12), "text": txt})
		# upper floors
		var floors := int(floor((wall_h - 3.6) / 3.0))
		for fl in maxi(0, floors):
			var cnt := maxi(2, int(round(w / 2.6)))
			for i in cnt:
				var x := -w * 0.5 + w * (float(i) + 0.5) / float(cnt)
				window(st, _wall(xf, x, 5.0 + 3.0 * fl, zf), 1.0, 1.35, n + i * 3 + fl * 17,
					{"trim": trim, "shutters": FrontGeo.chance(n, 6, 0.3), "shutter_col": dcol.darkened(0.1), "lit": FrontGeo.chance(n + i + fl, 7, 0.45)})
	var has_awning := bool(opts.get("awning", FrontGeo.chance(n, 13, 0.75)))
	if has_awning:
		awning(st, _wall(xf, 0.0, top + 0.28, zf), w - 0.5, n, {})
	var sign_y := top + (0.82 if has_awning else 0.55)
	if name != "" and wall_h >= sign_y + 0.4:
		Signs.add(st, _wall(xf, 0.0, sign_y, zf), "fascia", name, {"n": n, "w": w - 0.7, "lamps": not has_awning})
	if name != "" and FrontGeo.chance(n, 14, 0.6) and wall_h >= 3.6:
		var hx := (-1.0 if door_x > 0.0 else 1.0) * (w * 0.5 - 0.2)
		Signs.add(st, _wall(xf, hx, minf(wall_h - 0.2, 3.75), zf), "hanging", name, {"n": n + 3})
	if not has_awning:
		lamp(st, _wall(xf, door_x + (0.8 if door_x <= 0.0 else -0.8), 2.0, zf), n)
	if wall_h >= 3.4 and FrontGeo.chance(n, 15, 0.8):
		cornice(st, _wall(xf, 0.0, wall_h, zf), w, n, trim)
	var num := String(opts.get("number", ""))
	if num != "":
		Signs.add(st, _wall(xf, door_x + (0.72 if door_x <= 0.0 else -0.72), 1.7, zf), "number", num, {"n": n})
	var yd := float(opts.get("yard", 1.3))
	if yd >= 0.9:
		_yard_shop(st, xf, w, zf, yd, door_x, n)


static func _block(st: SurfaceTool, xf: Transform3D, size: Vector3, n: int, opts: Dictionary) -> void:
	var w := size.x
	var zf := size.z * 0.5
	var facade := bool(opts.get("facade", true))
	var wall_h := float(opts.get("wall_h", size.y))
	var trim := _c(FrontGeo.pick(n, 1, TRIMS))
	var bays := maxi(2, int(round(w / 4.6)))
	var bw := w / float(bays)
	var name := String(opts.get("sign", ""))
	var top := 2.7
	for b in bays:
		var cx := -w * 0.5 + bw * (float(b) + 0.5)
		var bn := n + b * 11
		var dcol := _c(FrontGeo.pick(bn, 2, DOORS))
		if facade:
			var dx := cx - bw * 0.5 + 0.95
			door(st, _wall(xf, dx, 0.0, zf), bn, {"col": dcol, "trim": trim, "glass": true, "h": 2.2})
			shop_window(st, _wall(xf, cx + 0.75, 0.0, zf), bw - 2.3, top - 0.05, bn, {"trim": trim, "panel": dcol.darkened(0.12)})
			# piers between the bays
			FrontGeo.box(st, _wall(xf, cx - bw * 0.5, 0.0, zf), Vector3(0.34, 3.5, 0.16), Vector3(0, 1.75, 0.08), trim.darkened(0.08))
		if FrontGeo.chance(bn, 13, 0.7):
			awning(st, _wall(xf, cx + 0.15, top + 0.3, zf), bw - 0.7, bn, {})
		else:
			lamp(st, _wall(xf, cx - bw * 0.5 + 1.7, 2.3, zf), bn)
	if facade:
		FrontGeo.box(st, _wall(xf, w * 0.5, 0.0, zf), Vector3(0.34, 3.5, 0.16), Vector3(0, 1.75, 0.08), trim.darkened(0.08))
		# string course over the shops, then rows of windows
		FrontGeo.box(st, _wall(xf, 0.0, 3.62, zf), Vector3(w + 0.1, 0.2, 0.2), Vector3(0, 0, 0.1), trim)
		var floors := int(floor((wall_h - 4.8) / 3.0))
		for fl in maxi(0, floors):
			var cnt := maxi(2, int(round(w / 2.4)))
			for i in cnt:
				var x := -w * 0.5 + w * (float(i) + 0.5) / float(cnt)
				window(st, _wall(xf, x, 5.9 + 3.0 * fl, zf), 1.05, 1.5, n + i * 3 + fl * 17, {"trim": trim, "lit": FrontGeo.chance(n + i * 5 + fl, 7, 0.4), "sill_only": true})
	if name != "":
		Signs.add(st, _wall(xf, 0.0, minf(wall_h - 0.7, 4.35), zf), "neon", name, {"n": n, "w": minf(w - 1.0, 6.0), "sub": String(opts.get("sub", ""))})
	cornice(st, _wall(xf, 0.0, wall_h, zf), w, n, trim)
	if bool(opts.get("roof", true)):
		roof_clutter(st, xf * Transform3D(Basis.IDENTITY, Vector3(0, size.y, 0)), w, size.z, n)
	var num := String(opts.get("number", ""))
	if num != "":
		Signs.add(st, _wall(xf, -w * 0.5 + 0.45, 2.2, zf), "number", num, {"n": n})


static func _big(st: SurfaceTool, xf: Transform3D, size: Vector3, n: int, opts: Dictionary) -> void:
	var w := size.x
	var zf := size.z * 0.5
	var wall_h := float(opts.get("wall_h", size.y))
	var trim := _c(FrontGeo.pick(n, 1, TRIMS))
	if bool(opts.get("facade", true)):
		# a roller door with a dock bumper, and a small door for people
		var rx := -w * 0.18
		var rw := minf(3.6, w * 0.4)
		var rh := minf(3.4, wall_h - 0.8)
		FrontGeo.box(st, _wall(xf, rx, 0.0, zf), Vector3(rw, rh, 0.05), Vector3(0, rh * 0.5, 0.02), Color("#8d9198"))
		var y := 0.2
		while y < rh:
			FrontGeo.box(st, _wall(xf, rx, 0.0, zf), Vector3(rw, 0.03, 0.02), Vector3(0, y, 0.05), Color("#6c7077"))
			y += 0.28
		for sx: float in [-1.0, 1.0]:
			FrontGeo.box(st, _wall(xf, rx, 0.0, zf), Vector3(0.16, rh + 0.16, 0.14), Vector3(sx * (rw * 0.5 + 0.08), (rh + 0.16) * 0.5, 0.07), trim.darkened(0.25))
		FrontGeo.box(st, _wall(xf, rx, 0.0, zf), Vector3(rw + 0.32, 0.18, 0.16), Vector3(0, rh + 0.09, 0.08), trim.darkened(0.25))
		FrontGeo.box(st, _wall(xf, rx, 0.0, zf), Vector3(rw + 0.6, 0.22, 0.2), Vector3(0, 0.55, 0.1), Color("#c9952f"))
		door(st, _wall(xf, w * 0.5 - 1.3, 0.0, zf), n, {"col": _c(FrontGeo.pick(n, 2, DOORS)), "trim": trim})
		lamp(st, _wall(xf, w * 0.5 - 0.55, 2.2, zf), n)
	var name := String(opts.get("sign", ""))
	if name != "":
		Signs.add(st, _wall(xf, w * 0.12, minf(wall_h - 1.05, 4.5), zf), "fascia", name, {"n": n, "w": w * 0.6, "h": 1.25})   # a big shed reads from the car park
	cornice(st, _wall(xf, 0.0, wall_h, zf), w, n, trim.darkened(0.15), false)
	if bool(opts.get("roof", true)):
		roof_clutter(st, xf * Transform3D(Basis.IDENTITY, Vector3(0, size.y, 0)), w, size.z, n + 5)
	var yd := float(opts.get("yard", 2.0))
	if yd >= 1.2:
		crates(st, _wall(xf, w * 0.22, 0.0, zf + 0.7), n)
		barrel(st, _wall(xf, w * 0.22 + 1.2, 0.0, zf + 0.5), n)


static func _ruin(st: SurfaceTool, xf: Transform3D, size: Vector3, n: int, opts: Dictionary) -> void:
	var w := size.x
	var zf := size.z * 0.5
	var wall_h := float(opts.get("wall_h", size.y * 0.62))
	var trim := Color("#b9b2a2")
	var door_x := float(opts.get("door_x", float(FrontGeo.pick(n, 3, [-0.2, 0.0, 0.2])) * w))
	if bool(opts.get("facade", true)):
		door(st, _wall(xf, door_x, 0.0, zf), n, {"col": Color("#5a5148"), "trim": trim, "ajar": true})
		for side: float in [-1.0, 1.0]:
			var room := absf(side * w * 0.5 - door_x) - 0.75
			if room >= 1.5:
				window(st, _wall(xf, door_x + side * (0.75 + room * 0.5), 1.55, zf), 1.1, 1.3, n + int(side),
					{"trim": trim, "boarded": FrontGeo.chance(n + int(side), 21, 0.7), "shutters": true, "shutter_col": Color("#5d6a62"), "hang": true})
	# a porch that lost a post, a chimney that leans, rubble taken back by ivy
	if FrontGeo.chance(n, 4, 0.5):
		porch(st, _wall(xf, clampf(door_x, -w * 0.5 + 1.6, w * 0.5 - 1.6), 0.0, zf), 3.0, 1.4, 2.5, n, {"trim": trim, "broken": true, "step_x": 0.0})
	if FrontGeo.chance(n, 10, 0.7):
		var lean := Basis(Vector3(0, 0, 1), (FrontGeo.rnd(n, 22) - 0.5) * 0.16)
		chimney(st, xf * Transform3D(lean, Vector3(w * 0.27, wall_h * 0.9, -size.z * 0.12)), size.y - wall_h * 0.9 + 0.7, n)
	var yd := float(opts.get("yard", 2.0))
	if yd >= 1.0:
		rubble(st, _wall(xf, -door_x * 0.5 + w * 0.2, 0.0, zf + 0.6), n)
		if FrontGeo.chance(n, 23, 0.5):
			crates(st, _wall(xf, -w * 0.3, 0.0, zf + 0.5), n + 2)


# ============================================================================================ parts
## Door in its frame. wf = bottom middle of the doorway on the wall.
## opts: col, trim, w (0.95), h (2.05), glass (shop door), wreath, ajar (ruins).
static func door(st: SurfaceTool, wf: Transform3D, n: int, opts: Dictionary = {}) -> void:
	var w := float(opts.get("w", 0.95))
	var h := float(opts.get("h", 2.05))
	var col: Color = opts.get("col", _c(FrontGeo.pick(n, 2, DOORS)))
	var trim: Color = opts.get("trim", FrontGeo.CREAM)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(0.1, h + 0.1, 0.09), Vector3(sx * (w * 0.5 + 0.05), (h + 0.1) * 0.5, 0.045), trim)
	FrontGeo.box(st, wf, Vector3(w + 0.34, 0.14, 0.12), Vector3(0, h + 0.07, 0.06), trim)
	FrontGeo.box(st, wf, Vector3(w + 0.44, 0.05, 0.16), Vector3(0, h + 0.165, 0.08), trim.darkened(0.08))
	FrontGeo.box(st, wf, Vector3(w + 0.36, 0.08, 0.36), Vector3(0, -0.02, 0.18), FrontGeo.STONE)
	var leaf := wf
	if bool(opts.get("ajar", false)):
		leaf = wf * Transform3D(Basis(Vector3.UP, -0.5), Vector3(-w * 0.5, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(w * 0.5, 0, 0))
		FrontGeo.box(st, wf, Vector3(w, h, 0.02), Vector3(0, h * 0.5, -0.02), Color("#1c1a1c"))
	FrontGeo.box(st, leaf, Vector3(w, h, 0.045), Vector3(0, h * 0.5, 0.012), col)
	var dark := col.darkened(0.16)
	if bool(opts.get("glass", false)):
		FrontGeo.box(st, leaf, Vector3(w * 0.68, h * 0.5, 0.012), Vector3(0, h * 0.63, 0.036), FrontGeo.GLASS)
		FrontGeo.box(st, leaf, Vector3(w * 0.68, h * 0.2, 0.012), Vector3(0, h * 0.2, 0.036), dark)
		FrontGeo.box(st, leaf, Vector3(0.03, h * 0.34, 0.03), Vector3(w * 0.36, h * 0.5, 0.06), FrontGeo.BRASS)
	else:
		FrontGeo.box(st, leaf, Vector3(w * 0.64, h * 0.3, 0.012), Vector3(0, h * 0.24, 0.036), dark)
		if FrontGeo.chance(n, 31, 0.5):
			FrontGeo.box(st, leaf, Vector3(w * 0.64, h * 0.36, 0.012), Vector3(0, h * 0.68, 0.036), dark)
		else:     # three small lights in the top of the door
			FrontGeo.box(st, leaf, Vector3(w * 0.64, h * 0.2, 0.012), Vector3(0, h * 0.58, 0.036), dark)
			for i in 3:
				FrontGeo.box(st, leaf, Vector3(w * 0.17, h * 0.1, 0.012), Vector3((float(i) - 1.0) * w * 0.235, h * 0.83, 0.036), FrontGeo.GLASS_LIT)
		FrontGeo.box(st, leaf, Vector3(0.055, 0.055, 0.05), Vector3(w * 0.36, h * 0.47, 0.055), FrontGeo.BRASS)
	if bool(opts.get("wreath", false)):
		var c := Vector3(0, h * 0.7, 0.07)
		for i in 10:
			var a := TAU * float(i) / 10.0
			FrontGeo.box(st, leaf, Vector3(0.1, 0.1, 0.06), c + Vector3(cos(a), sin(a), 0) * 0.17, FrontGeo.FIR.darkened(0.12 if i % 2 == 0 else 0.0), Vector3(0, 0, a + 0.5))
		for a: float in [0.6, 2.4, 4.0]:
			FrontGeo.box(st, leaf, Vector3(0.04, 0.04, 0.04), c + Vector3(cos(a), sin(a), 0) * 0.17 + Vector3(0, 0, 0.04), FrontGeo.BERRY)
		FrontGeo.box(st, leaf, Vector3(0.14, 0.06, 0.03), c + Vector3(0, -0.2, 0.04), FrontGeo.BERRY)
		FrontGeo.box(st, leaf, Vector3(0.04, 0.12, 0.03), c + Vector3(-0.04, -0.27, 0.04), FrontGeo.BERRY, Vector3(0, 0, -0.3))
		FrontGeo.box(st, leaf, Vector3(0.04, 0.12, 0.03), c + Vector3(0.04, -0.27, 0.04), FrontGeo.BERRY, Vector3(0, 0, 0.3))


## Wall lantern. wf = where it is fixed to the wall.
static func lamp(st: SurfaceTool, wf: Transform3D, _n: int) -> void:
	FrontGeo.box(st, wf, Vector3(0.08, 0.14, 0.02), Vector3(0, 0, 0.01), FrontGeo.IRON)
	FrontGeo.beam(st, wf, Vector3(0, 0.03, 0.01), Vector3(0, 0.1, 0.17), 0.025, FrontGeo.IRON)
	FrontGeo.box(st, wf, Vector3(0.13, 0.2, 0.13), Vector3(0, -0.04, 0.18), FrontGeo.GLASS_LIT)
	FrontGeo.box(st, wf, Vector3(0.17, 0.03, 0.17), Vector3(0, -0.15, 0.18), FrontGeo.IRON)
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0.18)), 0.12, 0.0, 0.1, 4, FrontGeo.IRON)


## Window with frame, bars and sill. wf = the middle of the window on the wall.
## opts: trim, lit, shutters, shutter_col, box (window box with fir), boarded, hang (a shutter hangs loose), sill_only.
static func window(st: SurfaceTool, wf: Transform3D, w: float, h: float, n: int, opts: Dictionary = {}) -> void:
	var trim: Color = opts.get("trim", FrontGeo.CREAM)
	var lit := bool(opts.get("lit", false))
	FrontGeo.box(glow_st if (lit and glow_st != null) else st, wf, Vector3(w, h, 0.02), Vector3(0, 0, 0.005), FrontGeo.GLASS_LIT if lit else FrontGeo.GLASS)
	if lit:      # curtains
		for sx: float in [-1.0, 1.0]:
			FrontGeo.box(st, wf, Vector3(w * 0.2, h, 0.008), Vector3(sx * w * 0.38, 0, 0.019), Color("#e9c9b0"))
	else:        # a pale slant of sky in the glass
		FrontGeo.quad(st, wf, Vector3(-w * 0.34, -h * 0.3, 0.017), Vector3(-w * 0.2, -h * 0.3, 0.017), Vector3(w * 0.06, h * 0.32, 0.017), Vector3(-w * 0.08, h * 0.32, 0.017), FrontGeo.GLASS.lightened(0.16))
	var f := 0.075
	for sy: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(w + f * 2.0, f, 0.07), Vector3(0, sy * (h * 0.5 + f * 0.5), 0.035), trim)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(f, h, 0.07), Vector3(sx * (w * 0.5 + f * 0.5), 0, 0.035), trim)
	FrontGeo.box(st, wf, Vector3(0.035, h, 0.035), Vector3(0, 0, 0.03), trim)
	FrontGeo.box(st, wf, Vector3(w, 0.035, 0.035), Vector3(0, h * 0.14, 0.03), trim)
	FrontGeo.box(st, wf, Vector3(w + 0.3, 0.06, 0.17), Vector3(0, -h * 0.5 - f - 0.03, 0.085), trim.darkened(0.06))
	if bool(opts.get("sill_only", false)):
		return
	if bool(opts.get("shutters", false)):
		var sc: Color = opts.get("shutter_col", _c(FrontGeo.pick(n, 2, DOORS)))
		var sw := w * 0.46
		for sx: float in [-1.0, 1.0]:
			var sf := wf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + f + sw * 0.5 + 0.02), 0, 0.03))
			if bool(opts.get("hang", false)) and sx > 0.0:
				sf = sf * Transform3D(Basis(Vector3(0, 0, 1), -0.3), Vector3(0.06, -0.12, 0.02))
			FrontGeo.box(st, sf, Vector3(sw, h + 0.1, 0.045), Vector3.ZERO, sc)
			for i in 4:
				FrontGeo.box(st, sf, Vector3(sw - 0.1, 0.022, 0.012), Vector3(0, (float(i) - 1.5) * (h * 0.22), 0.026), sc.darkened(0.22))
	if bool(opts.get("box", false)):
		FrontGeo.box(st, wf, Vector3(w + 0.1, 0.17, 0.2), Vector3(0, -h * 0.5 - f - 0.16, 0.14), FrontGeo.WOOD)
		for i in 4:
			FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3((float(i) - 1.5) * w * 0.26, -h * 0.5 - f - 0.08, 0.14)), 0.085, 0.0, 0.24, 5, FrontGeo.FIR)
	if bool(opts.get("boarded", false)):
		for i in 3:
			var r := (FrontGeo.rnd(n, 40 + i) - 0.5) * 0.5
			FrontGeo.box(st, wf, Vector3(w + 0.34, 0.15, 0.03), Vector3(0, (float(i) - 1.0) * h * 0.3, 0.09), FrontGeo.WOOD_PALE.darkened(0.25 + 0.08 * i), Vector3(0, 0, r))


## Shop window with a panelled base and goods in it. wf = bottom middle on the wall; h = its whole height.
## opts: trim, panel (base colour), text (lettering on the glass).
static func shop_window(st: SurfaceTool, wf: Transform3D, w: float, h: float, n: int, opts: Dictionary = {}) -> void:
	var trim: Color = opts.get("trim", FrontGeo.CREAM)
	var panel: Color = opts.get("panel", FrontGeo.WOOD_DARK)
	var base := 0.5
	var gh := h - base
	FrontGeo.box(st, wf, Vector3(w, base, 0.1), Vector3(0, base * 0.5, 0.05), panel)
	var np := maxi(1, int(round(w / 1.1)))
	for i in np:
		FrontGeo.box(st, wf, Vector3(w / float(np) - 0.16, base - 0.18, 0.012), Vector3(-w * 0.5 + w * (float(i) + 0.5) / float(np), base * 0.5, 0.104), panel.lightened(0.1))
	var glass := Color("#2e4a55")
	FrontGeo.box(st, wf, Vector3(w, gh, 0.02), Vector3(0, base + gh * 0.5, 0.01), glass)
	FrontGeo.quad(st, wf, Vector3(-w * 0.36, base + gh * 0.1, 0.022), Vector3(-w * 0.26, base + gh * 0.1, 0.022), Vector3(-w * 0.04, base + gh * 0.92, 0.022), Vector3(-w * 0.14, base + gh * 0.92, 0.022), glass.lightened(0.14))
	FrontGeo.quad(st, wf, Vector3(-w * 0.2, base + gh * 0.1, 0.022), Vector3(-w * 0.17, base + gh * 0.1, 0.022), Vector3(w * 0.05, base + gh * 0.92, 0.022), Vector3(w * 0.02, base + gh * 0.92, 0.022), glass.lightened(0.1))
	var f := 0.08
	FrontGeo.box(st, wf, Vector3(w + f * 2.0, f, 0.1), Vector3(0, h + f * 0.5, 0.05), trim)
	FrontGeo.box(st, wf, Vector3(w + f * 2.0, 0.07, 0.16), Vector3(0, base, 0.08), trim)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(f, h, 0.1), Vector3(sx * (w * 0.5 + f * 0.5), h * 0.5, 0.05), trim)
	var bars := maxi(0, int(round(w / 1.5)) - 1)
	for i in bars:
		FrontGeo.box(st, wf, Vector3(0.045, gh, 0.05), Vector3(-w * 0.5 + w * float(i + 1) / float(bars + 1), base + gh * 0.5, 0.035), trim)
	# goods standing on the shelf, low relief in front of the glass
	var x := -w * 0.5 + 0.3
	var gi := 0
	var y0 := base + 0.035
	while x < w * 0.5 - 0.25:
		var col := _c(FrontGeo.pick(n + gi * 3, 51, GOODS))
		match int(FrontGeo.rnd(n + gi, 52) * 5.0):
			0:      # bottle
				FrontGeo.box(st, wf, Vector3(0.08, 0.22, 0.03), Vector3(x, y0 + 0.11, 0.035), col)
				FrontGeo.box(st, wf, Vector3(0.035, 0.08, 0.03), Vector3(x, y0 + 0.26, 0.035), col.darkened(0.15))
			1:      # box with a band
				FrontGeo.box(st, wf, Vector3(0.22, 0.17, 0.03), Vector3(x, y0 + 0.085, 0.035), col)
				FrontGeo.box(st, wf, Vector3(0.22, 0.035, 0.034), Vector3(x, y0 + 0.1, 0.035), FrontGeo.CREAM)
			2:      # loaf / wheel
				FrontGeo.box(st, wf, Vector3(0.27, 0.12, 0.03), Vector3(x, y0 + 0.06, 0.035), Color("#c58b4a"))
				FrontGeo.box(st, wf, Vector3(0.2, 0.03, 0.034), Vector3(x, y0 + 0.125, 0.035), Color("#a86f36"))
			3:      # jar with a lid
				FrontGeo.box(st, wf, Vector3(0.12, 0.16, 0.03), Vector3(x, y0 + 0.08, 0.035), col.lightened(0.15))
				FrontGeo.box(st, wf, Vector3(0.14, 0.035, 0.034), Vector3(x, y0 + 0.175, 0.035), FrontGeo.BRASS)
			_:      # two stacked tins
				FrontGeo.box(st, wf, Vector3(0.14, 0.11, 0.03), Vector3(x, y0 + 0.055, 0.035), col)
				FrontGeo.box(st, wf, Vector3(0.14, 0.11, 0.03), Vector3(x + 0.02, y0 + 0.17, 0.035), _c(FrontGeo.pick(n + gi * 3 + 1, 51, GOODS)))
		x += 0.34 + FrontGeo.rnd(n + gi, 53) * 0.14
		gi += 1
	var txt := String(opts.get("text", ""))
	if txt != "":
		Signs.add(st, wf * Transform3D(Basis.IDENTITY, Vector3(0, base + gh * 0.66, 0.021)), "window", txt, {"w": w * 0.8, "h": minf(0.2, gh * 0.12)})


## Bay window standing out of the wall. wf = middle of its foot on the wall (at sill height).
static func bay_window(st: SurfaceTool, wf: Transform3D, w: float, h: float, n: int, opts: Dictionary = {}) -> void:
	var trim: Color = opts.get("trim", FrontGeo.CREAM)
	var p := 0.5
	var cw := w * 0.56
	FrontGeo.box(st, wf, Vector3(cw, h, p), Vector3(0, h * 0.5, p * 0.5), trim)
	for sx: float in [-1.0, 1.0]:
		var a := Vector3(sx * cw * 0.5, 0, p)
		var b := Vector3(sx * w * 0.5, 0, 0)
		FrontGeo.quad(st, wf, a, b, b + Vector3(0, h, 0), a + Vector3(0, h, 0), trim.darkened(0.06), true, trim.darkened(0.06))
		var m := (a + b) * 0.5 + Vector3(0, h * 0.5, 0)
		var out := Vector3(sx * p, 0, (w - cw) * 0.5).normalized() * 0.012
		var along := (a - b).normalized() * ((a - b).length() * 0.32)
		FrontGeo.quad(st, wf, m - along - Vector3(0, h * 0.34, 0) + out, m + along - Vector3(0, h * 0.34, 0) + out, m + along + Vector3(0, h * 0.34, 0) + out, m - along + Vector3(0, h * 0.34, 0) + out, FrontGeo.GLASS, true, FrontGeo.GLASS)
	window(st, wf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, p)), cw - 0.34, h - 0.42, n, {"trim": trim, "lit": FrontGeo.chance(n, 7, 0.5), "sill_only": true})
	FrontGeo.box(st, wf, Vector3(cw + 0.12, 0.08, p + 0.08), Vector3(0, h + 0.04, p * 0.5 + 0.02), FrontGeo.SLATE)
	FrontGeo.quad(st, wf, Vector3(-cw * 0.5, h + 0.08, p), Vector3(cw * 0.5, h + 0.08, p), Vector3(w * 0.5, h + 0.4, 0), Vector3(-w * 0.5, h + 0.4, 0), FrontGeo.SLATE, true)
	FrontGeo.box(st, wf, Vector3(cw * 0.7, 0.2, p * 0.6), Vector3(0, -0.1, p * 0.3), trim.darkened(0.12))


## Striped cloth awning with a scalloped edge. wf = middle of its top edge on the wall.
## opts: depth (1.1), drop (0.45), stripes ([colour, colour]).
static func awning(st: SurfaceTool, wf: Transform3D, w: float, n: int, opts: Dictionary = {}) -> void:
	var depth := float(opts.get("depth", 1.1))
	var drop := float(opts.get("drop", 0.45))
	var pair: Array = opts.get("stripes", FrontGeo.pick(n, 61, STRIPES))
	var ca := _c(pair[0])
	var cb := _c(pair[1])
	var ns := maxi(3, int(round(w / 0.42)))
	if ns % 2 == 0:
		ns += 1
	var sw := w / float(ns)
	var val := 0.19
	for i in ns:
		var x0 := -w * 0.5 + sw * float(i)
		var x1 := x0 + sw
		var col := ca if i % 2 == 0 else cb
		FrontGeo.quad(st, wf, Vector3(x0, -drop, depth), Vector3(x1, -drop, depth), Vector3(x1, 0, 0.02), Vector3(x0, 0, 0.02), col, true, col.darkened(0.35))
		FrontGeo.quad(st, wf, Vector3(x0, -drop - val, depth), Vector3(x1, -drop - val, depth), Vector3(x1, -drop, depth), Vector3(x0, -drop, depth), col.darkened(0.06), true, col.darkened(0.35))
		FrontGeo.tri(st, wf, Vector3(x0, -drop - val, depth), Vector3((x0 + x1) * 0.5, -drop - val - 0.09, depth), Vector3(x1, -drop - val, depth), col.darkened(0.06), true)
	for sx: float in [-1.0, 1.0]:
		var x := sx * w * 0.5
		FrontGeo.tri(st, wf, Vector3(x, 0, 0.02), Vector3(x, -drop, depth), Vector3(x, -drop, 0.02), ca.darkened(0.2), true)
		FrontGeo.beam(st, wf, Vector3(x - sx * 0.04, -drop - 0.5, 0.03), Vector3(x - sx * 0.04, -drop - 0.02, depth - 0.04), 0.028, FrontGeo.IRON)
	FrontGeo.beam(st, wf, Vector3(-w * 0.5, -drop - 0.02, depth - 0.02), Vector3(w * 0.5, -drop - 0.02, depth - 0.02), 0.03, FrontGeo.IRON)
	FrontGeo.box(st, wf, Vector3(w + 0.06, 0.07, 0.07), Vector3(0, 0.02, 0.035), FrontGeo.IRON)


## Porch: deck, step, posts, roof, rail. wf = the ground at the wall, middle of the porch.
## opts: trim, step_x (where the step is, from the porch middle), bench, broken (ruins).
static func porch(st: SurfaceTool, wf: Transform3D, w: float, depth: float, h: float, n: int, opts: Dictionary = {}) -> void:
	var trim: Color = opts.get("trim", FrontGeo.CREAM)
	var broken := bool(opts.get("broken", false))
	var wood := FrontGeo.WOOD.darkened(FrontGeo.rnd(n, 71) * 0.15)
	var deck := 0.3
	var sx0 := clampf(float(opts.get("step_x", 0.0)), -w * 0.5 + 0.9, w * 0.5 - 0.9)
	FrontGeo.box(st, wf, Vector3(w, 0.1, depth), Vector3(0, deck - 0.05, depth * 0.5), wood)
	FrontGeo.box(st, wf, Vector3(w, deck - 0.1, 0.05), Vector3(0, (deck - 0.1) * 0.5, depth - 0.025), FrontGeo.WOOD_DARK)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(0.05, deck - 0.1, depth), Vector3(sx * (w * 0.5 - 0.025), (deck - 0.1) * 0.5, depth * 0.5), FrontGeo.WOOD_DARK)
	var bi := 0                       # deck boards: thin dark joints
	var bx := -w * 0.5 + 0.42
	while bx < w * 0.5 - 0.1:
		FrontGeo.box(st, wf, Vector3(0.015, 0.012, depth - 0.04), Vector3(bx, deck + 0.004, depth * 0.5), wood.darkened(0.22))
		bx += 0.42
		bi += 1
	FrontGeo.box(st, wf, Vector3(1.5, 0.15, 0.34), Vector3(sx0, 0.075, depth + 0.17), FrontGeo.STONE)
	# posts under a lintel
	var posts: Array = [-w * 0.5 + 0.12, w * 0.5 - 0.12]
	if w > 4.4:
		posts.append(sx0 - 0.9)
		posts.append(sx0 + 0.9)
	var pz := depth - 0.12
	for i in posts.size():
		var px := float(posts[i])
		var pf := wf
		var ph := h - deck
		if broken and i == 1:      # one post has gone over
			pf = wf * Transform3D(Basis(Vector3(0, 0, 1), -0.5), Vector3(px + 0.5, deck, pz + 0.3)) * Transform3D(Basis.IDENTITY, Vector3(-px, -deck, -pz))
			ph *= 0.8
		FrontGeo.box(st, pf, Vector3(0.13, ph, 0.13), Vector3(px, deck + ph * 0.5, pz), trim)
		FrontGeo.box(st, pf, Vector3(0.2, 0.08, 0.2), Vector3(px, deck + 0.04, pz), trim.darkened(0.06))
		FrontGeo.box(st, pf, Vector3(0.2, 0.07, 0.2), Vector3(px, deck + ph - 0.035, pz), trim.darkened(0.06))
	FrontGeo.box(st, wf, Vector3(w, 0.13, 0.12), Vector3(0, h + 0.065, pz), trim)
	# roof: slopes to the street, slate on top, wood under it
	var sag := -0.18 if broken else 0.0
	var rw := w + 0.36
	var rz := depth + 0.3
	FrontGeo.quad(st, wf, Vector3(-rw * 0.5, h + 0.14 + sag, rz), Vector3(rw * 0.5, h + 0.14, rz), Vector3(rw * 0.5, h + 0.62, 0.0), Vector3(-rw * 0.5, h + 0.62, 0.0), FrontGeo.SLATE, true, wood.darkened(0.1))
	FrontGeo.box(st, wf, Vector3(rw, 0.12, 0.05), Vector3(0, h + 0.1 + sag * 0.5, rz), trim)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.tri(st, wf, Vector3(sx * rw * 0.5, h + 0.13, rz), Vector3(sx * rw * 0.5, h + 0.62, 0.0), Vector3(sx * rw * 0.5, h + 0.13, 0.0), trim.darkened(0.04), true)
	# rail with balusters, open at the step
	var top := deck + 0.82
	var runs: Array = []          # [from, to] points on the deck plan (x, z)
	runs.append([Vector2(-w * 0.5 + 0.12, 0.06), Vector2(-w * 0.5 + 0.12, pz)])
	runs.append([Vector2(w * 0.5 - 0.12, 0.06), Vector2(w * 0.5 - 0.12, pz)])
	if sx0 - 0.8 - (-w * 0.5 + 0.12) > 0.4:
		runs.append([Vector2(-w * 0.5 + 0.12, pz), Vector2(sx0 - 0.8, pz)])
	if (w * 0.5 - 0.12) - (sx0 + 0.8) > 0.4:
		runs.append([Vector2(sx0 + 0.8, pz), Vector2(w * 0.5 - 0.12, pz)])
	for ri in runs.size():
		if broken and ri % 2 == 1:
			continue
		var a: Vector2 = runs[ri][0]
		var b: Vector2 = runs[ri][1]
		FrontGeo.beam(st, wf, Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), 0.06, trim)
		FrontGeo.beam(st, wf, Vector3(a.x, deck + 0.12, a.y), Vector3(b.x, deck + 0.12, b.y), 0.04, trim)
		var cnt := maxi(1, int((b - a).length() / 0.3))
		for k in cnt:
			var q := a.lerp(b, (float(k) + 0.5) / float(cnt))
			FrontGeo.box(st, wf, Vector3(0.035, top - deck - 0.12, 0.035), Vector3(q.x, (top + deck + 0.12) * 0.5, q.y), trim)
	if bool(opts.get("bench", false)) and w > 3.0 and not broken:
		var bxp := -sx0 if absf(sx0) > 0.3 else w * 0.5 - 0.9
		bench(st, wf * Transform3D(Basis.IDENTITY, Vector3(clampf(bxp, -w * 0.5 + 0.8, w * 0.5 - 0.8), deck, 0.3)), n, 1.1)


## Two steps up to a door, with an iron hand rail now and then. wf = the ground at the wall under the door.
static func stoop(st: SurfaceTool, wf: Transform3D, w: float, n: int) -> void:
	FrontGeo.box(st, wf, Vector3(w + 0.7, 0.16, 0.75), Vector3(0, -0.02, 0.375), FrontGeo.STONE)
	FrontGeo.box(st, wf, Vector3(w + 0.4, 0.14, 0.34), Vector3(0, -0.11, 0.9), FrontGeo.STONE.darkened(0.05))
	if FrontGeo.chance(n, 81, 0.5):
		for sx: float in [-1.0, 1.0]:
			var x := sx * (w * 0.5 + 0.27)
			FrontGeo.beam(st, wf, Vector3(x, 0.05, 0.1), Vector3(x, 0.9, 0.1), 0.03, FrontGeo.IRON)
			FrontGeo.beam(st, wf, Vector3(x, 0.0, 0.7), Vector3(x, 0.82, 0.7), 0.03, FrontGeo.IRON)
			FrontGeo.beam(st, wf, Vector3(x, 0.9, 0.1), Vector3(x, 0.82, 0.74), 0.035, FrontGeo.IRON)


## Chimney with a rim and pots. bf = its foot (put it inside the roof so it can never float), +Y up.
static func chimney(st: SurfaceTool, bf: Transform3D, h: float, n: int) -> void:
	var brick := FrontGeo.chance(n, 91, 0.6)
	var col := FrontGeo.BRICK.darkened(FrontGeo.rnd(n, 92) * 0.12) if brick else FrontGeo.STONE.darkened(0.08)
	FrontGeo.box(st, bf, Vector3(0.62, h, 0.52), Vector3(0, h * 0.5, 0), col)
	if brick:      # a few course lines
		var y := h - 0.25
		while y > h * 0.35:
			FrontGeo.box(st, bf, Vector3(0.63, 0.018, 0.53), Vector3(0, y, 0), col.darkened(0.22))
			y -= 0.22
	FrontGeo.box(st, bf, Vector3(0.76, 0.1, 0.66), Vector3(0, h + 0.05, 0), FrontGeo.STONE.lightened(0.06))
	var pots := 2 if FrontGeo.chance(n, 93, 0.5) else 1
	for i in pots:
		var x := 0.0 if pots == 1 else (float(i) - 0.5) * 0.3
		FrontGeo.prism(st, bf, Transform3D(Basis.IDENTITY, Vector3(x, h + 0.1, 0)), 0.1, 0.08, 0.24, 6, TERRACOTTA, Color("#2a2320"))


## Cornice along the top of a front. wf = middle of the wall's top edge.
static func cornice(st: SurfaceTool, wf: Transform3D, w: float, _n: int, trim: Color = FrontGeo.CREAM, dentils: bool = true) -> void:
	FrontGeo.box(st, wf, Vector3(w + 0.34, 0.2, 0.32), Vector3(0, -0.1, 0.16), trim)
	FrontGeo.box(st, wf, Vector3(w + 0.18, 0.1, 0.2), Vector3(0, -0.25, 0.1), trim.darkened(0.08))
	if dentils:
		var cnt := maxi(2, int(w / 0.42))
		for i in cnt:
			FrontGeo.box(st, wf, Vector3(0.15, 0.12, 0.13), Vector3(-w * 0.5 + w * (float(i) + 0.5) / float(cnt), -0.36, 0.065), trim)


## What stands on a flat roof. rf = the middle of the roof.
static func roof_clutter(st: SurfaceTool, rf: Transform3D, w: float, d: float, n: int) -> void:
	var grey := Color("#8d8a84")
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, rf, Vector3(0.22, 0.4, d), Vector3(sx * (w * 0.5 - 0.11), 0.2, 0), grey)
		FrontGeo.box(st, rf, Vector3(w, 0.4, 0.22), Vector3(0, 0.2, sx * (d * 0.5 - 0.11)), grey)
	var ax := (FrontGeo.rnd(n, 101) - 0.5) * (w - 3.0)
	var az := -d * 0.15
	FrontGeo.box(st, rf, Vector3(1.3, 0.75, 0.95), Vector3(ax, 0.42, az), Color("#b9bcc0"))
	FrontGeo.box(st, rf, Vector3(1.0, 0.45, 0.03), Vector3(ax, 0.42, az + 0.48), Color("#5d6168"))
	FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(ax, 0.8, az)), 0.3, 0.3, 0.05, 8, Color("#5d6168"))
	for i in 2:
		var vx := ax + (1.4 + 0.5 * float(i)) * (1.0 if ax < 0.0 else -1.0)
		FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(vx, 0.0, az + 0.6 * float(i))), 0.11, 0.11, 0.7, 6, Color("#77797d"))
		FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(vx, 0.7, az + 0.6 * float(i))), 0.19, 0.0, 0.14, 6, Color("#5d6168"))
	if w * d > 70.0 and FrontGeo.chance(n, 102, 0.6):      # a wooden water tank on legs
		var tx := -ax * 0.6
		var tz := d * 0.18
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				FrontGeo.beam(st, rf, Vector3(tx + sx * 0.55, 0, tz + sz * 0.55), Vector3(tx + sx * 0.5, 1.1, tz + sz * 0.5), 0.1, FrontGeo.IRON)
		FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(tx, 1.1, tz)), 0.85, 0.85, 1.25, 10, FrontGeo.WOOD)
		FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(tx, 1.45, tz)), 0.87, 0.87, 0.06, 10, FrontGeo.IRON)
		FrontGeo.prism(st, rf, Transform3D(Basis.IDENTITY, Vector3(tx, 2.35, tz)), 0.95, 0.0, 0.5, 10, FrontGeo.SLATE)
	if FrontGeo.chance(n, 103, 0.5):                       # skylight
		var kx := -ax * 0.4
		FrontGeo.box(st, rf, Vector3(1.4, 0.3, 1.0), Vector3(kx, 0.15, -d * 0.3), grey.lightened(0.1))
		FrontGeo.box(st, rf, Vector3(1.2, 0.04, 0.8), Vector3(kx, 0.31, -d * 0.3), FrontGeo.GLASS.lightened(0.1))


# ============================================================================================ yard pieces
# each: wf = the ground where it stands, +Z to the street
static func mailbox(st: SurfaceTool, wf: Transform3D, n: int) -> void:
	FrontGeo.box(st, wf, Vector3(0.09, 1.05, 0.09), Vector3(0, 0.525, 0), FrontGeo.WOOD_DARK)
	var col := _c(FrontGeo.pick(n, 111, DOORS))
	FrontGeo.box(st, wf, Vector3(0.2, 0.2, 0.44), Vector3(0, 1.15, 0.06), col)
	FrontGeo.box(st, wf, Vector3(0.21, 0.06, 0.45), Vector3(0, 1.27, 0.06), col.darkened(0.15))
	FrontGeo.box(st, wf, Vector3(0.02, 0.16, 0.05), Vector3(0.11, 1.25, 0.14), FrontGeo.BERRY)


static func woodpile(st: SurfaceTool, wf: Transform3D, n: int, length: float = 1.4) -> void:
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(0.07, 0.95, 0.07), Vector3(sx * (length * 0.5 + 0.05), 0.475, 0.2), FrontGeo.WOOD_DARK)
	var lie := Basis(Vector3(1, 0, 0), PI * 0.5)       # logs lie with their pale ends to the street
	var cols := maxi(3, int(length / 0.19))
	for row in 4:
		for i in cols - (row % 2):
			var x := -length * 0.5 + 0.1 + (float(i) + 0.5 * float(row % 2)) * (length - 0.2) / float(cols - 1)
			var r := 0.085 + FrontGeo.rnd(n + i * 7 + row, 121) * 0.02
			FrontGeo.prism(st, wf, Transform3D(lie, Vector3(x, 0.1 + float(row) * 0.165, 0.0)), r, r, 0.42, 6, FrontGeo.WOOD_DARK.lightened(FrontGeo.rnd(n + i + row * 3, 122) * 0.12), FrontGeo.WOOD_PALE)


static func bench(st: SurfaceTool, wf: Transform3D, n: int, length: float = 1.3) -> void:
	var wood := FrontGeo.WOOD.lightened(FrontGeo.rnd(n, 131) * 0.1)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, wf, Vector3(0.07, 0.45, 0.4), Vector3(sx * (length * 0.5 - 0.1), 0.225, 0.2), FrontGeo.IRON)
		FrontGeo.box(st, wf, Vector3(0.07, 0.5, 0.06), Vector3(sx * (length * 0.5 - 0.1), 0.68, 0.03), FrontGeo.IRON)
	for i in 3:
		FrontGeo.box(st, wf, Vector3(length, 0.04, 0.11), Vector3(0, 0.46, 0.07 + 0.13 * float(i)), wood)
	for i in 2:
		FrontGeo.box(st, wf, Vector3(length, 0.11, 0.035), Vector3(0, 0.66 + 0.16 * float(i), 0.04), wood)


static func barrel(st: SurfaceTool, wf: Transform3D, _n: int) -> void:
	FrontGeo.prism(st, wf, Transform3D.IDENTITY, 0.27, 0.31, 0.38, 10, FrontGeo.WOOD)
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, 0.38, 0)), 0.31, 0.27, 0.38, 10, FrontGeo.WOOD, FrontGeo.WOOD_DARK)
	for y: float in [0.14, 0.58]:
		FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), 0.305, 0.305, 0.045, 10, FrontGeo.IRON)


static func crates(st: SurfaceTool, wf: Transform3D, n: int) -> void:
	var cnt := 2 + int(FrontGeo.rnd(n, 141) * 2.0)
	for i in cnt:
		var s := 0.5 - 0.06 * float(i)
		var pos := Vector3(0.0 if i != 1 else 0.56, s * 0.5 + (0.5 if i == 2 else 0.0), 0.0 if i != 1 else 0.05)
		var rot := Vector3(0, (FrontGeo.rnd(n + i, 142) - 0.5) * 0.5, 0)
		var wood := FrontGeo.WOOD_PALE.darkened(FrontGeo.rnd(n + i, 143) * 0.15)
		FrontGeo.box(st, wf, Vector3(s, s, s), pos, wood, rot)
		for sy: float in [-1.0, 1.0]:
			FrontGeo.box(st, wf, Vector3(s + 0.03, 0.07, s + 0.03), pos + Vector3(0, sy * (s * 0.5 - 0.035), 0), wood.darkened(0.2), rot)


static func potted_fir(st: SurfaceTool, wf: Transform3D, n: int) -> void:
	FrontGeo.prism(st, wf, Transform3D.IDENTITY, 0.15, 0.2, 0.3, 8, TERRACOTTA)
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)), 0.04, 0.04, 0.16, 5, FrontGeo.WOOD_DARK)
	var k := 0.9 + FrontGeo.rnd(n, 151) * 0.3
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)), 0.3 * k, 0.0, 0.5 * k, 6, FrontGeo.FIR.darkened(0.1))
	FrontGeo.prism(st, wf, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 0.4 + 0.3 * k, 0)), 0.24 * k, 0.0, 0.45 * k, 6, FrontGeo.FIR)
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0, 0.4 + 0.58 * k, 0)), 0.16 * k, 0.0, 0.4 * k, 6, FrontGeo.FIR.lightened(0.06))


static func sled(st: SurfaceTool, wf: Transform3D, _n: int) -> void:
	var lf := wf * Transform3D(Basis(Vector3(1, 0, 0), -0.28), Vector3(0, 0, 0.12))     # leaning on the wall
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, lf, Vector3(0.035, 1.1, 0.06), Vector3(sx * 0.2, 0.55, 0.0), FrontGeo.BERRY)
		FrontGeo.box(st, lf, Vector3(0.035, 0.06, 0.16), Vector3(sx * 0.2, 1.1, 0.05), FrontGeo.BERRY)
	for i in 4:
		FrontGeo.box(st, lf, Vector3(0.5, 0.1, 0.025), Vector3(0, 0.2 + 0.22 * float(i), 0.045), FrontGeo.WOOD_PALE)


static func bins(st: SurfaceTool, wf: Transform3D, n: int) -> void:
	for i in 2:
		var col := Color("#3d5a48") if (i + n) % 2 == 0 else Color("#55585e")
		FrontGeo.box(st, wf, Vector3(0.5, 0.85, 0.55), Vector3(float(i) * 0.6, 0.425, 0), col)
		FrontGeo.box(st, wf, Vector3(0.56, 0.07, 0.6), Vector3(float(i) * 0.6, 0.88, 0), col.darkened(0.2))


static func lantern_post(st: SurfaceTool, wf: Transform3D, _n: int) -> void:
	FrontGeo.prism(st, wf, Transform3D.IDENTITY, 0.07, 0.05, 2.3, 6, FrontGeo.IRON)
	FrontGeo.beam(st, wf, Vector3(0, 2.25, 0), Vector3(0.36, 2.35, 0), 0.04, FrontGeo.IRON)
	FrontGeo.box(st, wf, Vector3(0.16, 0.24, 0.16), Vector3(0.36, 2.16, 0), FrontGeo.GLASS_LIT)
	FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3(0.36, 2.28, 0)), 0.15, 0.0, 0.12, 4, FrontGeo.IRON)


## A-frame board on the pavement ("OPEN").
static func sandwich_board(st: SurfaceTool, wf: Transform3D, n: int, text: String = "OPEN") -> void:
	for s: float in [-1.0, 1.0]:
		var f := wf * Transform3D(Basis(Vector3(1, 0, 0), -s * 0.2), Vector3(0, 0, s * 0.17))
		FrontGeo.box(st, f, Vector3(0.56, 0.86, 0.03), Vector3(0, 0.43, 0), FrontGeo.INK.lightened(0.08))
		FrontGeo.box(st, f, Vector3(0.6, 0.05, 0.04), Vector3(0, 0.84, 0), FrontGeo.WOOD_PALE)
		var face := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
		FrontGeo.text(st, f, Transform3D(face, Vector3(0, 0.56, s * 0.017)), text, "hand", 0.13, FrontGeo.CREAM, 0.46, 0.0)
		FrontGeo.box(st, f, Vector3(0.3, 0.012, 0.004), Vector3(0, 0.4, s * 0.017), Color("#d9a441"))
	var _unused := n


static func rubble(st: SurfaceTool, wf: Transform3D, n: int) -> void:
	for i in 7:
		var s := 0.18 + FrontGeo.rnd(n + i, 161) * 0.3
		var pos := Vector3((FrontGeo.rnd(n + i, 162) - 0.5) * 1.6, s * 0.3, (FrontGeo.rnd(n + i, 163) - 0.5) * 0.9)
		FrontGeo.box(st, wf, Vector3(s * 1.4, s * 0.7, s), pos, FrontGeo.STONE.darkened(FrontGeo.rnd(n + i, 164) * 0.25), Vector3(FrontGeo.rnd(n + i, 165) * 0.5, FrontGeo.rnd(n + i, 166) * 3.0, 0.2))
	for i in 3:      # ivy taking it back
		FrontGeo.prism(st, wf, Transform3D(Basis.IDENTITY, Vector3((FrontGeo.rnd(n + i, 167) - 0.5) * 1.4, 0.0, (FrontGeo.rnd(n + i, 168) - 0.5) * 0.7)), 0.28, 0.0, 0.3, 5, FrontGeo.FIR.darkened(0.15))


static func _yard_house(st: SurfaceTool, xf: Transform3D, w: float, zf: float, yd: float, door_x: float, has_porch: bool, kind: String, n: int) -> void:
	# along the wall, away from the door: one or two cosy things; by the street: the mailbox
	var free_side := -1.0 if door_x > 0.0 else 1.0
	var wx := free_side * (w * 0.5 - 1.0)
	var z0 := zf + (0.3 if not has_porch else 0.0)
	var picks: Array = ["woodpile", "bench", "barrel", "sled", "firs", "bins"]
	var first := String(FrontGeo.pick(n, 171, picks)) if kind != "rural" else "woodpile"
	if has_porch and absf(wx - door_x) < w * 0.5:
		z0 = zf + 1.9
	match first:
		"woodpile":
			woodpile(st, _wall(xf, wx, 0.0, zf + (0.24 if not has_porch else 1.9)), n, 1.3)
		"bench":
			bench(st, _wall(xf, wx, 0.0, z0), n)
		"barrel":
			barrel(st, _wall(xf, wx, 0.0, z0 + 0.35), n)
		"sled":
			if not has_porch:
				sled(st, _wall(xf, wx, 0.0, zf), n)
			else:
				barrel(st, _wall(xf, wx, 0.0, z0 + 0.35), n)
		"firs":
			potted_fir(st, _wall(xf, wx, 0.0, z0 + 0.3), n)
		"bins":
			bins(st, _wall(xf, free_side * (w * 0.5 - 0.9) - 0.3, 0.0, z0 + 0.35), n)
	if not has_porch and FrontGeo.chance(n, 172, 0.6):      # a pair of little firs by the steps
		for sx: float in [-1.0, 1.0]:
			potted_fir(st, _wall(xf, door_x + sx * 1.15, 0.0, zf + 0.45), n + int(sx))
	# street things stand clear of the porch and its step (they stood in front of the steps)
	var pd := ((1.7 if kind == "rural" else 1.45) + 0.45) if has_porch else 0.0
	var mz := zf + yd - 0.25
	if yd >= 2.0 and (not has_porch or yd - 0.25 >= pd + 0.35):
		var mx := door_x - free_side * 0.95 if not has_porch else -free_side * (w * 0.5 - 0.35)
		mailbox(st, xf * Transform3D(Basis(Vector3.UP, PI * 0.5 * -free_side), Vector3(mx, 0.0, mz)), n)
	if kind == "rural" and yd >= 2.0:
		var lx := door_x + free_side * 1.9 if not has_porch else free_side * (w * 0.5 - 0.3)
		if not has_porch or yd - 0.3 >= pd + 0.35:
			lantern_post(st, _wall(xf, lx, 0.0, zf + yd - 0.3), n)
		barrel(st, _wall(xf, -wx, 0.0, zf + 0.4), n)


static func _yard_shop(st: SurfaceTool, xf: Transform3D, w: float, zf: float, yd: float, door_x: float, n: int) -> void:
	var free_side := -1.0 if door_x > 0.0 else 1.0
	var z := zf + minf(yd - 0.45, 0.75)
	match int(FrontGeo.rnd(n, 181) * 4.0):
		0:
			bench(st, _wall(xf, free_side * w * 0.22, 0.0, zf + 0.12), n, 1.4)
		1:
			crates(st, _wall(xf, free_side * (w * 0.5 - 0.8), 0.0, zf + 0.4), n)
		2:
			barrel(st, _wall(xf, free_side * (w * 0.5 - 0.6), 0.0, zf + 0.42), n)
			potted_fir(st, _wall(xf, free_side * (w * 0.5 - 1.35), 0.0, zf + 0.4), n)
		_:
			for sx: float in [-1.0, 1.0]:
				potted_fir(st, _wall(xf, door_x + sx * 0.95, 0.0, zf + 0.4), n + int(sx))
	if yd >= 1.2 and FrontGeo.chance(n, 182, 0.5):
		sandwich_board(st, xf * Transform3D(Basis(Vector3.UP, 0.25 * free_side), Vector3(door_x - free_side * 1.2, 0.0, z + 0.2)), n)
