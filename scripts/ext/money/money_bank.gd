class_name MoneyBank
extends RefCounted
## The Snowcap Savings branch: a classic small-town bank in warm limestone. A stone plinth with three wide
## steps, a portico of four round columns carrying a dark green band with SNOWCAP SAVINGS in gold capitals
## and a pediment with a clock, a tall double door set back into the wall, tall arched windows with warm
## light, quoins, a cornice with a snow cap, a green roof. Lanterns, a brass night-deposit hatch, a bench,
## a planter, a flag pole and a garland make it lived in. Built from boxes, cylinders and prisms in code,
## every surface through Toon (most of it merged into one vertex-colour mesh).

const LIME := Color("#b48c5c")        # limestone walls (clearly darker than snow)
const LIME_LIGHT := Color("#cfb48a")  # columns, quoins, window surrounds
const BASE := Color("#7a5e42")        # base course and plinth
const STEP := Color("#8f7b62")
const PAVE := Color("#9a8b76")
const ROOF := Color("#2f5446")
const GREEN := Color("#24453a")       # the name band
const WOOD := Color("#4a2f22")        # door
const FRAME := Color("#5a3d2b")       # window frames and glazing bars
const GOLD := Color("#d9a640")
const SNOW := Color("#f4f6f8")
const GLASS := Color("#ffd28a")
const TITLE_FONT := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"

const P := 0.6          # plinth height (three 0.2 m steps)
const EAVE := 6.6       # top of the walls / name band
const COL_Z := 7.0      # column centre line (local z; the front wall is at D / 2)


static func build(root: Node3D) -> void:
	var b := Node3D.new()
	b.name = "SnowcapSavings"
	root.add_child(b)
	var gy := MapBuilder.height(MoneyExt.SPOT.x, MoneyExt.SPOT.y)
	b.position = Vector3(MoneyExt.SPOT.x, gy, MoneyExt.SPOT.y)
	b.rotation.y = MoneyExt.FACE_YAW
	if MapPlan.rehoused("bank_hq"):   # --- rh1 seat --- the bank's own frame carried onto its pad of the new map
		b.transform = MapPlan.rehouse_xf("bank_hq") * Transform3D(Basis(Vector3.UP, MoneyExt.FACE_YAW), Vector3(MoneyExt.SPOT.x, 0.0, MoneyExt.SPOT.y))
	var w := MoneyExt.W
	var hw := w * 0.5
	var fz := MoneyExt.D * 0.5     # front wall face
	var bz := -MoneyExt.D * 0.5    # back wall face
	var st := Props.vc_begin()
	var I := Basis()
	var box := func(size: Vector3, pos: Vector3, col: Color) -> void:
		Props.vc_box(st, size, Transform3D(I, pos), col)
	# ---- ground: forecourt joining the plaza, plinth, three wide steps
	box.call(Vector3(w + 2.0, 0.06, 3.2), Vector3(0, 0.03, 9.6), PAVE)
	box.call(Vector3(w + 0.8, P, COL_Z + 0.6 - bz + 0.4), Vector3(0, P * 0.5, (COL_Z + 0.6 + bz - 0.4) * 0.5), BASE)
	for k in 3:
		var z0 := COL_Z + 0.6 + 0.4 * k
		box.call(Vector3(10.4, P - 0.2 * k, 0.4), Vector3(0, (P - 0.2 * k) * 0.5, z0 + 0.2), STEP)
	# ---- walls: a body set back, and a front skin with the door opening (so the door sits 0.4 m deep)
	var wall_h := EAVE - P
	box.call(Vector3(w, wall_h, MoneyExt.D - 0.4), Vector3(0, P + wall_h * 0.5, -0.2), LIME)
	var door_w := 2.6
	var door_h := 3.4
	box.call(Vector3(hw - door_w * 0.5, wall_h, 0.4), Vector3(-(hw + door_w * 0.5) * 0.5, P + wall_h * 0.5, fz - 0.2), LIME)
	box.call(Vector3(hw - door_w * 0.5, wall_h, 0.4), Vector3((hw + door_w * 0.5) * 0.5, P + wall_h * 0.5, fz - 0.2), LIME)
	box.call(Vector3(door_w, wall_h - door_h, 0.4), Vector3(0, P + door_h + (wall_h - door_h) * 0.5, fz - 0.2), LIME)
	# darker base course all round, quoins at the corners
	var bc := 0.9
	box.call(Vector3(w + 0.16, bc, 0.2), Vector3(0, P + bc * 0.5, bz + 0.02), BASE)
	for sx in [-1.0, 1.0]:
		box.call(Vector3(0.2, bc, MoneyExt.D + 0.16), Vector3(sx * (hw - 0.02), P + bc * 0.5, 0), BASE)
		var fw := hw - door_w * 0.5 - 0.35
		box.call(Vector3(fw + 0.08, bc, 0.2), Vector3(sx * (hw + 0.08 - (fw + 0.08) * 0.5), P + bc * 0.5, fz - 0.02), BASE)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var y := P + 0.9
			var k := 0
			while y + 0.55 <= EAVE:
				var long := k % 2 == 0
				var qx: float = 0.9 if long else 0.55
				var qz: float = 0.55 if long else 0.9
				box.call(Vector3(qx, 0.5, qz), Vector3(sx * (hw - qx * 0.5 + 0.06), y + 0.25, sz * (MoneyExt.D * 0.5 - qz * 0.5 + 0.06)), LIME_LIGHT)
				y += 0.56
				k += 1
	# ---- door: stone surround, two tall dark leaves with raised panels and brass handles, a transom
	box.call(Vector3(door_w + 0.7, 0.45, 0.16), Vector3(0, P + door_h + 0.22, fz + 0.06), LIME_LIGHT)
	for sx in [-1.0, 1.0]:
		box.call(Vector3(0.35, door_h, 0.16), Vector3(sx * (door_w * 0.5 + 0.17), P + door_h * 0.5, fz + 0.06), LIME_LIGHT)
		var lx: float = sx * door_w * 0.25
		box.call(Vector3(door_w * 0.5 - 0.04, door_h - 0.5, 0.1), Vector3(lx, P + (door_h - 0.5) * 0.5, fz - 0.4), WOOD)
		for py in [0.9, 2.1]:
			box.call(Vector3(door_w * 0.5 - 0.4, 0.8, 0.06), Vector3(lx, P + py, fz - 0.33), WOOD.lightened(0.12))
		box.call(Vector3(0.07, 0.42, 0.08), Vector3(sx * 0.18, P + 1.55, fz - 0.31), GOLD)
	box.call(Vector3(door_w - 0.1, 0.4, 0.08), Vector3(0, P + door_h - 0.25, fz - 0.38), FRAME)
	# night-deposit hatch: a brass plate with a dark slot, right of the door
	box.call(Vector3(0.62, 0.4, 0.06), Vector3(2.05, P + 1.25, fz + 0.03), GOLD)
	box.call(Vector3(0.42, 0.06, 0.04), Vector3(2.05, P + 1.3, fz + 0.07), Color("#2a1c10"))
	# ---- windows: tall with an arched top, surround, sill, glazing bars, a keystone
	var wins: Array = []
	for sx in [-1.0, 1.0]:
		wins.append(Transform3D(I, Vector3(sx * 3.65, 0, fz)))
	for sx in [-1.0, 1.0]:
		for wz in [-2.8, 1.2]:
			wins.append(Transform3D(Basis(Vector3.UP, sx * PI * 0.5), Vector3(sx * hw, 0, wz)))
	var ww := 1.5
	var wy0 := P + 1.2
	var wy1 := P + 3.6
	for xf: Transform3D in wins:
		var f := func(size: Vector3, local: Vector3, col: Color) -> void:
			Props.vc_box(st, size, xf * Transform3D(I, local), col)
		f.call(Vector3(ww + 0.36, wy1 - wy0 + 0.1, 0.12), Vector3(0, (wy0 + wy1) * 0.5, 0.06), LIME_LIGHT)
		f.call(Vector3(ww + 0.6, 0.14, 0.3), Vector3(0, wy0 - 0.1, 0.13), LIME_LIGHT)
		f.call(Vector3(ww, wy1 - wy0, 0.06), Vector3(0, (wy0 + wy1) * 0.5, 0.1), GLASS)
		f.call(Vector3(0.08, wy1 - wy0 + ww * 0.5, 0.05), Vector3(0, (wy0 + wy1 + ww * 0.5) * 0.5, 0.15), FRAME)
		for gy2 in [wy0 + 0.8, wy0 + 1.6, wy1]:
			f.call(Vector3(ww, 0.07, 0.05), Vector3(0, gy2, 0.15), FRAME)
		f.call(Vector3(0.34, 0.4, 0.16), Vector3(0, wy1 + ww * 0.5 + 0.12, 0.1), LIME_LIGHT)
	# ---- portico: four round columns (square base and capital), the green name band, cornice, pediment
	var col_xs := [-5.3, -1.85, 1.85, 5.3]
	for cx: float in col_xs:
		box.call(Vector3(1.15, 0.35, 1.15), Vector3(cx, P + 0.175, COL_Z), LIME_LIGHT)
		box.call(Vector3(1.15, 0.3, 1.15), Vector3(cx, P + 4.85, COL_Z), LIME_LIGHT)
		box.call(Vector3(0.95, 0.12, 0.95), Vector3(cx, P + 4.64, COL_Z), LIME_LIGHT)
	var band_z0 := fz
	var band_z1 := COL_Z + 0.62
	box.call(Vector3(w + 0.6, 1.0, band_z1 - bz), Vector3(0, P + 5.0 + 0.5, (band_z1 + bz) * 0.5), GREEN)
	box.call(Vector3(w + 0.64, 0.07, 0.06), Vector3(0, P + 5.06, band_z1 + 0.02), GOLD)
	box.call(Vector3(w + 0.64, 0.07, 0.06), Vector3(0, P + 5.94, band_z1 + 0.02), GOLD)
	# cornice with a snow cap
	var top := P + 6.0
	box.call(Vector3(w + 1.0, 0.3, band_z1 - bz + 0.5), Vector3(0, top + 0.15, (band_z1 + bz) * 0.5), LIME_LIGHT)
	box.call(Vector3(w + 1.04, 0.08, band_z1 - bz + 0.54), Vector3(0, top + 0.33, (band_z1 + bz) * 0.5), SNOW)
	# portico ceiling between band and wall
	box.call(Vector3(w + 0.4, 0.2, band_z1 - band_z0), Vector3(0, P + 4.95, (band_z0 + band_z1) * 0.5), LIME_LIGHT)
	# wall lanterns either side of the door (the glass glows, see below)
	for sx in [-1.0, 1.0]:
		box.call(Vector3(0.1, 0.1, 0.3), Vector3(sx * 1.925, P + 2.75, fz + 0.15), Color("#2a2420"))
		box.call(Vector3(0.36, 0.08, 0.36), Vector3(sx * 1.925, P + 2.95, fz + 0.32), Color("#2a2420"))
		box.call(Vector3(0.3, 0.06, 0.3), Vector3(sx * 1.925, P + 2.43, fz + 0.32), Color("#2a2420"))
	# bench on the forecourt (left), planter (right), flag pole base and flag
	box.call(Vector3(2.0, 0.08, 0.5), Vector3(-5.6, 0.5, 9.9), Color("#7a5236"))
	box.call(Vector3(2.0, 0.5, 0.08), Vector3(-5.6, 0.8, 9.66), Color("#7a5236"))
	for sx in [-0.8, 0.8]:
		box.call(Vector3(0.12, 0.46, 0.5), Vector3(-5.6 + sx, 0.23, 9.9), Color("#2a2420"))
	box.call(Vector3(1.3, 0.7, 1.3), Vector3(5.6, 0.35, 10.0), BASE)
	box.call(Vector3(1.1, 0.06, 1.1), Vector3(5.6, 0.72, 10.0), Color("#5a4632"))
	box.call(Vector3(0.6, 0.3, 0.6), Vector3(hw + 1.2, 0.15, 9.8), BASE)
	box.call(Vector3(1.4, 0.9, 0.04), Vector3(hw + 1.2 + 0.72, 7.6, 9.8), GREEN)
	box.call(Vector3(1.4, 0.12, 0.05), Vector3(hw + 1.2 + 0.72, 7.6, 9.8), GOLD)
	var body := Props.vc_commit(st, b, 0.6, 360.0)
	body.name = "Body"
	# ---- round parts: column shafts, arch tops, flag pole, clock
	for cx: float in col_xs:
		_cyl(b, 0.45, 4.3, LIME_LIGHT, Transform3D(I, Vector3(cx, P + 0.35 + 2.15, COL_Z)), 0.0, 16)
	var up := Basis(Vector3.RIGHT, PI * 0.5)
	for xf: Transform3D in wins:
		_cyl(b, ww * 0.5 + 0.18, 0.12, LIME_LIGHT, xf * Transform3D(up, Vector3(0, wy1, 0.06)), 0.0, 20)
		_cyl(b, ww * 0.5, 0.06, GLASS, xf * Transform3D(up, Vector3(0, wy1, 0.1)), 0.5, 20)
		var bar := Props.box(Vector3(ww, 0.07, 0.05), FRAME, Vector3.ZERO, b, 0.0)
		bar.transform = xf * Transform3D(I, Vector3(0, wy1 + ww * 0.27, 0.15))
	_cyl(b, 0.07, 8.4, Color("#3a3a3a"), Transform3D(I, Vector3(hw + 1.2, 4.2, 9.8)), 0.0, 8)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	ball.mesh = sm
	ball.material_override = Toon.mat(GOLD, 0.0)
	ball.position = Vector3(hw + 1.2, 8.48, 9.8)
	b.add_child(ball)
	# lantern glass (glows)
	var gst := Props.vc_begin()
	for sx in [-1.0, 1.0]:
		Props.vc_box(gst, Vector3(0.26, 0.42, 0.26), Transform3D(I, Vector3(sx * 1.925, P + 2.69, fz + 0.32)), GLASS)
	var glow := MeshInstance3D.new()
	glow.mesh = gst.commit()
	glow.material_override = Toon.mat(GLASS, 0.0, 1.6)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(glow)
	# ---- roof: a gable whose triangle (the pediment) faces the street, a lighter tympanum with a clock
	var roof_d := band_z1 - bz + 0.6
	var roof := Props.prism(Vector3(w + 1.1, 2.5, roof_d), ROOF, Vector3(0, top + 0.37 + 1.25, (band_z1 + bz) * 0.5), b, 1.0)
	roof.name = "Roof"
	var tym := Props.prism(Vector3(w - 0.4, 1.95, 0.12), LIME, Vector3(0, top + 0.42 + 0.975, band_z1 + 0.32), b, 0.0)
	tym.name = "Pediment"
	var cz := band_z1 + 0.4
	_cyl(b, 0.62, 0.1, GOLD, Transform3D(up, Vector3(0, top + 1.05, cz)), 0.0, 24)
	_cyl(b, 0.52, 0.1, Color("#f6efe0"), Transform3D(up, Vector3(0, top + 1.05, cz + 0.03)), 0.25, 24)
	Props.box(Vector3(0.06, 0.34, 0.03), Color("#2a1c10"), Vector3(0, top + 1.05 + 0.15, cz + 0.1), b, 0.0)
	var hand2 := Props.box(Vector3(0.05, 0.44, 0.03), Color("#2a1c10"), Vector3(0.19, top + 1.12, cz + 0.11), b, 0.0)
	hand2.rotation.z = -1.2
	# garland along the two raking edges of the pediment, with red and gold baubles
	var gl := Props.vc_begin()
	var apex := Vector3(0, top + 0.37 + 2.45, band_z1 + 0.42)
	for sx in [-1.0, 1.0]:
		var foot := Vector3(sx * (w * 0.5 + 0.3), top + 0.45, band_z1 + 0.42)
		Props.vc_beam(gl, foot, apex, 0.24, Color("#2f6b45"))
		for i in 6:
			var t := (float(i) + 0.5) / 6.0
			var p := foot.lerp(apex, t) + Vector3(0, -0.14, 0.1)
			Props.vc_box(gl, Vector3(0.18, 0.18, 0.18), Transform3D(Basis(Vector3.UP, 0.7), p), Color("#b23a30") if i % 2 == 0 else GOLD)
	Props.vc_commit(gl, b, 0.3, 200.0)
	# ---- the name in gold capitals on the green band (lit: drawn unshaded, plus a soft light at night)
	var name_l := Label3D.new()
	name_l.text = MoneyExt.BANK.to_upper()
	if ResourceLoader.exists(TITLE_FONT):
		name_l.font = load(TITLE_FONT)
	name_l.font_size = 96
	name_l.pixel_size = 0.0088
	name_l.modulate = Color("#f0c25a")
	name_l.outline_size = 14
	name_l.outline_modulate = Color("#1a120b")
	name_l.shaded = false
	name_l.double_sided = false
	name_l.position = Vector3(0, P + 5.48, band_z1 + 0.06)
	name_l.visibility_range_end = 220.0
	b.add_child(name_l)
	# ---- a wreath on the door, decorated trees by the steps and in the planter, a street lamp
	var wreath := Props.load_model("res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", 1.3, 0.3)
	if wreath:
		b.add_child(wreath)
		wreath.position = Vector3(0, P + door_h + 0.75, fz + 0.2)
	for sp: Vector3 in [Vector3(-6.55, P, 6.5), Vector3(6.55, P, 6.5), Vector3(5.6, 0.72, 10.0)]:
		var tr := Props.load_model("res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", 0.95 if sp.z > 9.0 else 1.2, 0.3)
		if tr:
			b.add_child(tr)
			tr.position = sp
			Props.set_vis_range(tr, 200.0)
	MapBuilder._lamp(root, b.position + b.basis * Vector3(-hw - 0.6, 0, 10.4), Color("#ffcf7a"))
	# night: the door lanterns, a pool of light on the steps, the name band lit from below, warm windows
	MapBuilder._night_light(b, Vector3(0, P + 3.2, fz + 1.4), Color("#ffc98a"), 2.6, 9.0)
	MapBuilder._night_light(b, Vector3(0, P + 4.3, band_z1 + 1.6), Color("#ffd9a0"), 1.6, 8.0)
	for xf: Transform3D in wins.slice(2):
		MapBuilder._night_light(b, xf * Vector3(0, P + 2.6, 1.2), Color("#ffc98a"), 1.2, 6.0)
	# ---- solid parts: the building, the portico floor, a ramp under the steps, the columns, bench, planter
	var g := b.get_parent() as Node3D
	var bx := b.basis
	Props.collider_box(Vector3(w + 0.2, EAVE + 1.0, MoneyExt.D + 0.2), Transform3D(bx, b.position + bx * Vector3(0, (EAVE + 1.0) * 0.5, 0)), g)
	Props.collider_box(Vector3(w + 0.8, P, COL_Z + 0.6 - fz), Transform3D(bx, b.position + bx * Vector3(0, P * 0.5, (COL_Z + 0.6 + fz) * 0.5)), g)
	var run := 1.2
	var a := atan2(P, run)
	var tilt := Basis(Vector3.RIGHT, a)
	var mid := Vector3(0, P * 0.5, COL_Z + 0.6 + run * 0.5) - tilt * Vector3(0, 0.06, 0)
	Props.collider_box(Vector3(10.4, 0.12, sqrt(run * run + P * P)), Transform3D(bx * tilt, b.position + bx * mid), g)
	for cx: float in col_xs:
		Props.collider_box(Vector3(0.9, 5.0, 0.9), Transform3D(bx, b.position + bx * Vector3(cx, P + 2.5, COL_Z)), g)
	Props.collider_box(Vector3(2.0, 1.0, 0.6), Transform3D(bx, b.position + bx * Vector3(-5.6, 0.5, 9.8)), g)
	Props.collider_box(Vector3(1.3, 1.2, 1.3), Transform3D(bx, b.position + bx * Vector3(5.6, 0.6, 10.0)), g)


## A round part (column shaft, disc) through Toon.
static func _cyl(parent: Node3D, r: float, h: float, col: Color, xf: Transform3D, glow: float, segs: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Toon.mat(col, 0.0 if glow > 0.0 else 0.6, glow)
	mi.transform = xf
	parent.add_child(mi)
	return mi
