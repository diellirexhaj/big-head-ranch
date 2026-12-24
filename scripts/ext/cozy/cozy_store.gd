class_name CozyStore
extends RefCounted
## Cozy seat: Hearth & Home, the furniture store (design 10.3 / 11.4). On the new map its shop front stands on
## its pad (MapPlan.anchor("furniture"), 100 Main Street); on today's map and in the test yard a small catalogue
## shed by the ranch gate stands in. Both doors open into the same showroom (CozyRooms "furniture"): every
## piece set out on rugs as in a home, a price tag on each, E buys it (host: "cozy_buy") and it goes into your
## hands - carry it out, load it on the pickup, place it at home.

const STAND_IN := Vector3(-180.0, 0.0, -12.0)     # today's map / yard: by the ranch gate, north of the drive
const PAD := "furniture"
const COL_WALL := Color("#b5664f")
const COL_TRIM := Color("#f1e6cf")
const COL_ROOF := Color("#4a3a33")

## What the showroom sells and where it stands: [kind, x, z, turn, pattern] (room numbers: door at +Z).
const SHOW := [
	# living room (back left)
	["f_sofa", -5.4, -5.4, 0, 0], ["f_armchair", -7.3, -3.6, 1, 0], ["f_rocking_chair", -3.4, -3.4, 3, 0],
	["f_coffee_table", -5.4, -3.9, 0, 0], ["f_rug", -5.4, -3.0, 0, 0], ["f_floor_lamp", -7.4, -5.6, 0, 0],
	["f_wood_stove", -8.5, -1.9, 1, 0], ["f_radio", -3.3, -5.7, 0, 0],
	# kitchen (back middle)
	["f_cook_stove", -0.4, -5.95, 0, 0], ["f_counter", 1.3, -6.0, 0, 0], ["f_pantry", 3.1, -6.1, 0, 0],
	["f_table", 0.6, -3.4, 0, 0], ["f_chair", 0.6, -4.1, 0, 0], ["f_cold_box", -1.7, -6.0, 0, 0], ["f_bench", 0.6, -2.4, 2, 0],
	# bedroom (back right)
	["f_bed", 5.2, -5.4, 0, 0], ["f_bed_double", 7.2, -5.3, 0, 0], ["f_nightstand", 8.4, -6.05, 0, 0],
	["f_bedside_lamp", 4.25, -6.1, 0, 0], ["f_wardrobe", 8.55, -2.6, 3, 0], ["f_chest", 5.2, -3.6, 0, 0], ["f_bunk", 7.7, 0.4, 3, 0],
	# den and bath (front left)
	["f_bookshelf", -8.6, 1.3, 1, 0], ["f_desk", -5.4, 0.7, 0, 0], ["f_map_board", -8.85, 3.3, 1, 0], ["f_wall_clock", -8.85, -0.3, 1, 0],
	["f_bath", -5.2, 3.4, 0, 0], ["f_wash_stand", -3.4, 2.2, 3, 0], ["f_rug", -6.3, 2.2, 0, 1],
	# porch and festive (front middle)
	["f_porch_swing", 0.6, 0.3, 0, 0], ["f_christmas_tree", 2.6, 2.6, 0, 0], ["f_stockings", -3.0, 6.5, 2, 0],
	["f_potted_fir", -1.4, 2.8, 0, 0], ["f_welcome_mat", 0.6, 2.8, 0, 0], ["f_dog_bed", -1.2, 1.4, 0, 0],
	["f_coat_hooks", -1.7, 6.5, 2, 0], ["f_firewood_rack", 4.0, 1.6, 3, 0], ["f_workbench", 3.7, 3.9, 2, 0], ["f_rug", 2.0, 1.2, 0, 2],
]


## The door [world point in front of it, yaw it looks]: the pad on the new map, the stand-in otherwise.
static func door() -> Array:
	if _on_pad():
		var xf := MapPlan.anchor(PAD)
		var d := MapPlan.door(PAD)
		if d == Vector3.ZERO:
			d = xf * Vector3(0, 0, 7.4)
		return [d, atan2(xf.basis.z.x, xf.basis.z.z)]
	var p := STAND_IN
	p.y = MapBuilder.height(p.x, p.z)
	return [p + Vector3(0, 0, 1.6), 0.0]


static func _on_pad() -> bool:
	return MapPlan.on() and not Settings.cl_yard and not MapPlan.place(PAD).is_empty()


## The outside: on the pad a proper shop front; otherwise the catalogue shed by the ranch gate.
static func build_front(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "HearthAndHome"
	parent.add_child(root)
	if _on_pad():
		_front_pad(root)
	else:
		_front_shed(root)


static func _front_pad(root: Node3D) -> void:
	var xf := MapPlan.anchor(PAD)
	var lot := MapPlan.place(PAD)
	var w := 19.0
	var dd := 13.6
	var b: Dictionary = MapPlan.lot(String(lot.get("lot", ""))).get("bld", {})
	if not b.is_empty():
		w = float(b.get("w", w)) - 0.4
		dd = float(b.get("d", dd)) - 0.4
	var y0 := 0.0
	var h := 6.2
	root.transform = xf
	var st := Props.vc_begin()
	var hz := dd * 0.5
	var hx := w * 0.5
	# walls: brick red with cream trim, a stone plinth
	Props.vc_box(st, Vector3(w, 0.5, dd), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 0.25 - 0.1, 0)), Color("#9da3ab"))
	Props.vc_box(st, Vector3(w, h, dd - 0.3), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h * 0.5, -0.15)), COL_WALL)
	# front: pillars between three big windows and the door in the middle
	var fz := hz
	Props.vc_box(st, Vector3(w, h, 0.3), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h * 0.5, fz - 0.15)), COL_WALL)
	for i in 5:
		var px := -hx + 0.4 + float(i) * (w - 0.8) / 4.0
		Props.vc_box(st, Vector3(0.6, h, 0.2), Transform3D(Basis.IDENTITY, Vector3(px, y0 + h * 0.5, fz + 0.06)), COL_WALL.darkened(0.12))
	Props.vc_box(st, Vector3(w + 0.3, 0.35, 0.5), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h + 0.15, fz)), COL_TRIM)
	Props.vc_box(st, Vector3(w + 0.3, 0.2, 0.4), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 3.55, fz + 0.05)), COL_TRIM)
	# pitched roof in two tilted slabs + gables
	var pitch := 0.42
	var half := dd * 0.5 + 0.5
	var rl := half / cos(pitch)
	for s: float in [-1.0, 1.0]:
		var bas := Basis(Vector3.RIGHT, -s * pitch)
		Props.vc_box(st, Vector3(w + 0.8, 0.25, rl), Transform3D(bas, Vector3(0, y0 + h + sin(pitch) * rl * 0.5 + 0.1, s * half * 0.5)), COL_ROOF)
	var ridge := tan(pitch) * dd * 0.5
	for s: float in [-1.0, 1.0]:
		for k in 8:
			var f := (float(k) + 0.5) / 8.0
			Props.vc_box(st, Vector3(0.2, ridge / 8.0 + 0.02, dd * (1.0 - f)), Transform3D(Basis.IDENTITY, Vector3(s * (hx - 0.1), y0 + h + ridge * f, 0)), COL_WALL)
	# chimney
	Props.vc_box(st, Vector3(0.9, 2.4, 0.9), Transform3D(Basis.IDENTITY, Vector3(hx - 2.2, y0 + h + 2.0, -1.8)), COL_WALL.darkened(0.2))
	# the door (double, green) with a step and a canopy
	Props.vc_box(st, Vector3(2.4, 2.8, 0.12), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 1.4, fz + 0.04)), Color("#2f5a43"))
	Props.vc_box(st, Vector3(0.05, 2.7, 0.14), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 1.4, fz + 0.06)), Color("#d6b25a"))
	Props.vc_box(st, Vector3(3.2, 0.18, 1.2), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 3.0, fz + 0.6)), COL_TRIM)
	Props.vc_box(st, Vector3(3.0, 0.16, 1.0), Transform3D(Basis.IDENTITY, Vector3(0, y0 + 0.06, fz + 0.5)), Color("#9da3ab"))
	Props.vc_commit(st, root, 1.0)
	# the shop windows: warm light with furniture shapes behind the glass
	var gl := Props.vc_begin()
	var sh := Props.vc_begin()
	for i in 4:
		var cx := -hx + 0.4 + (float(i) + 0.5) * (w - 0.8) / 4.0
		if absf(cx) < 1.6:
			continue
		var ww := (w - 0.8) / 4.0 - 0.8
		Props.vc_box(gl, Vector3(ww, 2.3, 0.04), Transform3D(Basis.IDENTITY, Vector3(cx, y0 + 1.85, fz + 0.02)), Color("#e8b56a"))
		Props.vc_box(sh, Vector3(ww * 0.7, 0.75, 0.06), Transform3D(Basis.IDENTITY, Vector3(cx, y0 + 1.1, fz + 0.05)), Color("#7a3b33"))
		Props.vc_box(sh, Vector3(ww + 0.2, 0.12, 0.2), Transform3D(Basis.IDENTITY, Vector3(cx, y0 + 0.62, fz + 0.1)), COL_TRIM)
		# a striped awning over each window
		for k in 6:
			Props.vc_box(sh, Vector3(ww / 6.0, 0.06, 1.1), Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(cx - ww * 0.5 + (float(k) + 0.5) * ww / 6.0, y0 + 3.25, fz + 0.5)), COL_TRIM if k % 2 == 0 else Color("#2f5a43"))
	var gm := Props.vc_commit(gl, root, 0.0, 0.0, false)
	var em := (Toon.mat(Color.WHITE, 0.0, 0.8) as Material).duplicate()
	if em is ShaderMaterial:
		(em as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
	gm.material_override = em
	Props.vc_commit(sh, root, 0.0)
	# solid
	Props.collider_box(Vector3(w, h, dd), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h * 0.5, 0)), root)
	# the name board over the door and a lamp
	MapBuilder._sign(root, Vector3(0, y0 + 0.001, fz + 0.25), "Hearth & Home", 0.0, 1.6, 4.7)
	var ol := OmniLight3D.new()
	ol.position = Vector3(0, y0 + 3.4, fz + 1.4)
	ol.light_color = Color("#ffb46a")
	ol.light_energy = 1.4
	ol.omni_range = 8.0
	ol.add_to_group("night_light")
	root.add_child(ol)


static func _front_shed(root: Node3D) -> void:
	var p := STAND_IN
	p.y = MapBuilder.height(p.x, p.z)
	root.position = p
	var st := Props.vc_begin()
	var wood := Color("#8a5a3a")
	Props.vc_box(st, Vector3(3.6, 0.2, 2.6), Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0)), Color("#6b4a32"))
	Props.vc_box(st, Vector3(3.4, 2.5, 2.4), Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0)), wood)
	for k in 7:
		Props.vc_box(st, Vector3(3.42, 0.04, 2.42), Transform3D(Basis.IDENTITY, Vector3(0, 0.3 + float(k) * 0.33, 0)), wood.darkened(0.18))
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(4.0, 0.16, 1.7), Transform3D(Basis(Vector3.RIGHT, s * 0.5), Vector3(0, 2.85, s * 0.68)), Color("#4a3a33"))
	Props.vc_box(st, Vector3(1.0, 2.0, 0.08), Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 1.22)), Color("#2f5a43"))
	Props.vc_box(st, Vector3(0.08, 0.08, 0.08), Transform3D(Basis.IDENTITY, Vector3(0.36, 1.0, 1.28)), Color("#d6b25a"))
	Props.vc_box(st, Vector3(1.1, 0.04, 0.6), Transform3D(Basis.IDENTITY, Vector3(0, 0.11, 1.6)), Color("#a8443a"))
	Props.vc_commit(st, root, 1.0)
	var gl := Props.vc_begin()
	Props.vc_box(gl, Vector3(0.8, 0.7, 0.04), Transform3D(Basis.IDENTITY, Vector3(1.05, 1.55, 1.21)), Color("#ffd99a"))
	var gm := Props.vc_commit(gl, root, 0.0, 0.0, false)
	gm.material_override = Toon.mat(Color("#ffd99a"), 0.0, 1.4)
	Props.collider_box(Vector3(3.4, 2.5, 2.4), Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0)), root)
	MapBuilder._sign(root, Vector3(-1.4, 0.001, 2.3), "Hearth & Home\nfurniture", 0.0, 0.8, 1.6)
	var ol := OmniLight3D.new()
	ol.position = Vector3(0, 2.4, 1.6)
	ol.light_color = Color("#ffb46a")
	ol.light_energy = 1.0
	ol.omni_range = 5.0
	ol.add_to_group("night_light")
	root.add_child(ol)


## Into the built showroom: every piece for sale at its spot, a price tag, E to buy.
static func stock(room: Node3D) -> void:
	for s: Array in SHOW:
		var kind := String(s[0])
		var data := int(s[4])
		var path := CozyFurn.model_path(kind, data)
		var m := Props.load_static(path, 1.0, 0.0)
		if m == null:
			continue
		var t := int(s[3])
		var pos := Vector3(float(s[1]), 0.0, float(s[2]))
		m.transform = Transform3D(Basis(Vector3.UP, float(t) * PI * 0.5), pos)
		if kind in ["f_rug", "f_welcome_mat"]:
			m.position.y = 0.015
		room.add_child(m)
		var a := Transform3D(Basis(Vector3.UP, float(t) * PI * 0.5), pos) * CozyRooms._aabb_of(path)
		if a.size.y > 0.15 and not (kind in ["f_map_board", "f_wall_clock", "f_stockings", "f_coat_hooks"]):
			Props.collider_box(a.size - Vector3(0.08, 0, 0.08), Transform3D(Basis.IDENTITY, a.get_center()), room)
		# the tag: name and price on a little card in front
		var front := Basis(Vector3.UP, float(t) * PI * 0.5) * Vector3(0, 0, 1)
		var tag_at := pos + front * (a.size.z * 0.5 + 0.25 if t % 2 == 0 else a.size.x * 0.5 + 0.25)
		if kind in ["f_map_board", "f_wall_clock", "f_stockings", "f_coat_hooks"]:
			tag_at = pos + front * 0.35 + Vector3(0, -0.6, 0)
		var name_txt := CozyFurn.name_of(kind)
		if kind == "f_rug":
			name_txt = ["Braided rug", "Striped rug", "Patchwork rug"][data]
		# --- art seat --- the price tags in the kit's world-label look, only the ones near you
		var l: Label3D = preload("res://scripts/ui/ui_kit.gd").label3d("%s\n%s" % [name_txt, Defs.money(CozyFurn.price(kind))], 0.13, 5.0)
		l.position = tag_at + Vector3(0, 1.25 if a.size.y < 1.0 else a.size.y + 0.35, 0)
		# --- end art seat ---
		room.add_child(l)
		var k2 := kind
		var d2 := data
		var cost := CozyFurn.price(kind)
		Interactable.make(room, room.global_position + tag_at + Vector3(0, 0.9, 0), 1.6,
			func(pp: Node) -> String:
				if pp is Player and (pp as Player).carrying != "":
					return ""
				return "E: Buy %s (%s)" % [name_txt, Defs.money(cost)],
			func(_pp: Node) -> void: Game.request("cozy_buy", [k2, d2]), "Buy_" + kind)
