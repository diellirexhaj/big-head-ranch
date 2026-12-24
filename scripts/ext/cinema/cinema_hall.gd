class_name CinemaHall
extends Node3D
## "The Snow Globe Picture House" (cinema seat): a walk-in cinema north of New Evergreen, on Picture House Lane
## (off the road that comes up from the Grand Bridge). Front + marquee face south, the lane runs in front.
## Lobby with a popcorn counter and posters for made-up films, then the hall: rows of seats you can sit in
## (CitySeat, the same sitting as the coffee shop) and a big screen that plays the host's film for everyone.
## Everything is boxes + shared toon materials; the posters are drawn in code.

const NAME := "The Snow Globe Picture House"
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const FONT_XMAS := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const FONT_HAND := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"
const X0 := 240.0          # west wall
const X1 := 264.0          # east wall
const ZB := 219.0          # back (north) wall: the screen
const ZM := 243.0          # wall between hall and lobby
const ZF := 253.0          # front (south) wall: doors + marquee
const HH := 8.4            # wall height
const LOBBY_H := 4.4       # lobby ceiling
const DOOR_W := 3.4
const DOOR_H := 3.0
const LANE_Z := 262.0
const SCREEN_W := 11.2
const SCREEN_H := 6.3
const SCREEN_Y := 4.5      # middle of the picture
const ROWS := 6
const ROW_Z0 := 228.0      # front row
const ROW_STEP := 1.6
const ROW_RISE := 0.25    # each row sits this much higher than the one in front (on its own block)
const HALL_SEAT_R := 2.4  # hall seats can be taken from the aisles, so the reach is a bit longer
const SEAT_W := 0.66
const PER_SIDE := 6
const AISLE := 1.8
const C_WALL := Color("#7a2f35")
const C_TRIM := Color("#efe3c8")
const C_GOLD := Color("#d9a441")
const C_HALL := Color("#4a2a2c")
const C_CARPET := Color("#5a1d27")
const C_VELVET := Color("#9b2333")

var center := Vector3((X0 + X1) * 0.5, 0.0, (ZB + ZF) * 0.5)
var screen: CinemaScreen
var _body: StaticBody3D
var _gy := 0.0
var _marquee: Label3D
var _hall_lights: Array[OmniLight3D] = []
var _inside := false
var _world: Node


static func make(root: Node3D) -> CinemaHall:
	_clear_plot(root)
	var h := CinemaHall.new()
	h.name = "CinemaHall"
	h._world = root
	root.add_child(h)
	return h


## The "even more dense" filler (map_dense.gd) puts a few no-name shops on this ground before the plug-in seats
## are built. Take every filler piece standing on the cinema lot away again. Same result on every PC.
static func _clear_plot(root: Node3D) -> void:
	var dense := root.find_child("Dense", true, false) as Node3D
	if dense == null:
		return
	var lot := Rect2(X0 - 6.0, ZB - 4.0, 296.0 - X0, LANE_Z + 4.0 - ZB + 4.0)
	var gone := 0
	for c: Node in dense.get_children():
		var n := c as Node3D
		if n == null:
			continue
		var gp := n.global_position
		if lot.has_point(Vector2(gp.x, gp.z)):
			dense.remove_child(n)
			n.queue_free()
			gone += 1
	print("[cinema] cleared %d filler pieces from the cinema lot" % gone)


func _ready() -> void:
	if MapPlan.rehoused("cinema"):   # --- map seat --- the new map: the whole hall on its pad, today's numbers inside
		_gy = 0.0
		transform = MapPlan.rehouse_xf("cinema")
	else:
		_gy = MapBuilder.height(center.x, center.z)
		position = Vector3(0, _gy, 0)
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("surface", "wood")
	add_child(_body)
	_shell()
	_front()
	_lobby()
	_hall()
	screen = CinemaScreen.new()
	screen.hall = self
	screen.position = Vector3(center.x, SCREEN_Y, ZB + 0.42)
	add_child(screen)
	var proj := CinemaProjector.new()
	proj.hall = self
	proj.position = Vector3(X1 - 3.2, 0.0, ZM - 1.4)
	add_child(proj)
	var counter := CinemaProjector.new()
	counter.kind = "counter"
	counter.hall = self
	counter.position = Vector3(X1 - 3.2, 1.0, (ZM + ZF) * 0.5)
	add_child(counter)
	Game.ext_changed.connect(_on_ext)
	refresh()


## True when a point (world space) is inside the building.
func contains(p: Vector3) -> bool:
	var q := to_local(p) if is_inside_tree() else p - position   # --- map seat --- in the hall's own (today's) numbers, on either map
	return q.x > X0 and q.x < X1 and q.z > ZB and q.z < ZF and q.y < HH and q.y > -2.0


func in_hall(p: Vector3) -> bool:
	return contains(p) and p.z < ZM


func _process(_delta: float) -> void:
	# no snowfall or outdoor haze inside (the walk-in stores do the same in world.gd)
	var cam := get_viewport().get_camera_3d()
	var inside := cam != null and contains(cam.global_position)
	if inside != _inside:
		_inside = inside
		var sf: Variant = _world.get("_snowfall") if _world else null
		if sf is Node3D:
			(sf as Node3D).visible = not inside
		var env: Variant = _world.get("env") if _world else null
		if env is WorldEnvironment and (env as WorldEnvironment).environment:
			(env as WorldEnvironment).environment.fog_enabled = not inside
	# house lights down while a film runs
	var want := 0.25 if CinemaSync.playing and CinemaSync.film != "" else 1.6
	for l: OmniLight3D in _hall_lights:
		l.light_energy = move_toward(l.light_energy, want, _delta * 0.5)


func _on_ext(seat: String) -> void:
	if seat == "cinema":
		refresh()


func refresh() -> void:
	if _marquee:
		_marquee.text = "NOW SHOWING\n" + (CinemaSync.title(CinemaSync.film).to_upper() if CinemaSync.film != "" else "SNOW GLOBE CLASSICS")


# ======================================================================== helpers
func _box(size: Vector3, pos: Vector3, mat: Material, solid: bool = false, far: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if far > 0.0:
		mi.visibility_range_end = far
	(parent if parent else self).add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		_body.add_child(cs)
	return mi


func _label(text: String, pos: Vector3, yaw: float, size: int, px: float, col: Color, font: String = FONT, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.position = pos
	l.rotation.y = yaw
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(font):
		l.font = load(font)
	(parent if parent else self).add_child(l)
	return l


func _bulbs(spots: Array, col: Color, r: float = 0.09) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0, 2.6)
	mmi.visibility_range_end = 260.0
	add_child(mmi)


## A small decorated Christmas tree in a brass pot with a rim: trunk, three tiers in two greens, baubles, a star.
func _pot_tree(base: Vector3, sc: float) -> void:
	var brass := Toon.mat(C_GOLD.darkened(0.05), 0.0, 0.15)
	_cyl(base + Vector3(0, 0.22 * sc, 0), 0.26 * sc, 0.2 * sc, 0.44 * sc, brass)
	_cyl(base + Vector3(0, 0.46 * sc, 0), 0.3 * sc, 0.3 * sc, 0.07 * sc, Toon.mat(C_GOLD.lightened(0.1), 0.0, 0.2))
	_cyl(base + Vector3(0, 0.5 * sc, 0), 0.25 * sc, 0.25 * sc, 0.03 * sc, Toon.mat(Color("#4a3426"), 0.0))
	_cyl(base + Vector3(0, 0.62 * sc, 0), 0.06 * sc, 0.07 * sc, 0.28 * sc, Toon.mat(Color("#6b4630"), 0.0))
	var greens := [Color("#2a7a4b"), Color("#3c9a5e"), Color("#2a7a4b")]
	for j in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = (0.62 - j * 0.15) * sc
		cm.height = 0.7 * sc
		cm.radial_segments = 12
		cm.rings = 1
		cone.mesh = cm
		cone.material_override = Toon.mat(greens[j], 0.0)
		cone.position = base + Vector3(0, (0.95 + j * 0.42) * sc, 0)
		cone.rotation.y = j * 0.5
		cone.visibility_range_end = 60.0
		add_child(cone)
	var balls: Array = []
	var golds: Array = []
	for i in 9:
		var a := float(i) * 2.4
		var tier := i % 3
		var r := (0.5 - tier * 0.14) * sc
		var p := base + Vector3(cos(a) * r, (0.78 + tier * 0.42) * sc, sin(a) * r)
		(balls if i % 2 == 0 else golds).append(p)
	_bulbs(balls, Color("#d0303c"), 0.06 * sc)
	_bulbs(golds, Color("#ffd27a"), 0.05 * sc)
	_box(Vector3(0.14, 0.14, 0.14) * sc, base + Vector3(0, 2.05 * sc, 0), Toon.mat(Color("#ffd24a"), 0.0, 2.2), false, 60.0)


func _cyl(pos: Vector3, top: float, bottom: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 16
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = 60.0
	add_child(mi)


func _light(pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	add_child(l)
	return l


# ======================================================================== outside
func _shell() -> void:
	var cx := center.x
	var dx := X1 - X0
	var wall := Toon.mat(C_WALL, 0.0)
	var hall_in := Toon.mat(C_HALL, 0.0)
	var dz := ZF - ZB
	# floors: hall carpet, lobby carpet with a gold runner, pavement out to the lane
	_box(Vector3(dx, 0.12, ZM - ZB), Vector3(cx, 0.0, (ZB + ZM) * 0.5), Toon.mat(C_CARPET.darkened(0.25), 0.0), true)
	_box(Vector3(dx, 0.12, ZF - ZM), Vector3(cx, 0.0, (ZM + ZF) * 0.5), Toon.mat(C_CARPET, 0.0), true)
	_box(Vector3(2.5, 0.02, ZF - ZM - 0.3), Vector3(cx, 0.07, (ZM + ZF) * 0.5), Toon.mat(Color("#3a0f16"), 0.0), false, 60.0)
	_box(Vector3(2.0, 0.025, ZF - ZM - 0.3), Vector3(cx, 0.075, (ZM + ZF) * 0.5), Toon.mat(Color("#b3202e"), 0.0), false, 60.0)
	_box(Vector3(0.05, 0.03, ZF - ZM - 0.3), Vector3(cx - 0.9, 0.078, (ZM + ZF) * 0.5), Toon.mat(C_GOLD.darkened(0.2), 0.0), false, 60.0)
	_box(Vector3(0.05, 0.03, ZF - ZM - 0.3), Vector3(cx + 0.9, 0.078, (ZM + ZF) * 0.5), Toon.mat(C_GOLD.darkened(0.2), 0.0), false, 60.0)
	_box(Vector3(dx + 4.0, 0.14, LANE_Z - 3.5 - ZF), Vector3(cx, 0.0, (ZF + LANE_Z - 3.5) * 0.5), Toon.mat(Color("#9a958c"), 0.6), true)
	# Picture House Lane: the cinema's own paved drive from the Grand Bridge road to the doors (not a town road,
	# so traffic never turns into this dead end), with a dashed middle line and kerbs
	var lane_x0 := X0 - 4.0
	var lane_x1 := 290.5
	if MapPlan.rehoused("cinema"):   # --- map seat --- on the new map the doors open onto Main Street: no lane of its own
		lane_x1 = lane_x0 - 1.0
	var lane_c := (lane_x0 + lane_x1) * 0.5
	if lane_x1 > lane_x0:
		_box(Vector3(lane_x1 - lane_x0, 0.14, 7.0), Vector3(lane_c, 0.0, LANE_Z), Toon.mat(Color("#4d4b52"), 0.5), true)
	var dash := Toon.mat(Color("#e9c35a"), 0.2)
	var dx2 := lane_x0 + 2.0
	while dx2 < lane_x1 - 2.0:
		_box(Vector3(1.6, 0.02, 0.16), Vector3(dx2 + 0.8, 0.075, LANE_Z), dash, false, 120.0)
		dx2 += 3.6
	for kz: float in ([LANE_Z - 3.55, LANE_Z + 3.55] if lane_x1 > lane_x0 else []):
		_box(Vector3(lane_x1 - lane_x0, 0.18, 0.18), Vector3(lane_c, 0.05, kz), Toon.mat(Color("#b9b4aa"), 0.6), false, 120.0)
	# outer walls (front has the doorway)
	_box(Vector3(dx, HH, 0.3), Vector3(cx, HH * 0.5, ZB), wall, true)
	_box(Vector3(0.3, HH, dz), Vector3(X0, HH * 0.5, (ZB + ZF) * 0.5), wall, true)
	_box(Vector3(0.3, HH, dz), Vector3(X1, HH * 0.5, (ZB + ZF) * 0.5), wall, true)
	var seg := (dx - DOOR_W) * 0.5
	_box(Vector3(seg, HH, 0.3), Vector3(X0 + seg * 0.5, HH * 0.5, ZF), wall, true)
	_box(Vector3(seg, HH, 0.3), Vector3(X1 - seg * 0.5, HH * 0.5, ZF), wall, true)
	_box(Vector3(DOOR_W, HH - DOOR_H, 0.3), Vector3(cx, (HH + DOOR_H) * 0.5, ZF), wall, true)
	# inner wall between lobby and hall, with a wide opening in the middle (lines up with the aisle)
	var op := 3.0
	var s2 := (dx - op) * 0.5
	_box(Vector3(s2, HH, 0.3), Vector3(X0 + s2 * 0.5, HH * 0.5, ZM), hall_in, true)
	_box(Vector3(s2, HH, 0.3), Vector3(X1 - s2 * 0.5, HH * 0.5, ZM), hall_in, true)
	_box(Vector3(op, HH - 3.2, 0.3), Vector3(cx, (HH + 3.2) * 0.5, ZM), hall_in, true)
	# inside skins
	_box(Vector3(0.04, HH, ZM - ZB - 0.3), Vector3(X0 + 0.17, HH * 0.5, (ZB + ZM) * 0.5), hall_in)
	_box(Vector3(0.04, HH, ZM - ZB - 0.3), Vector3(X1 - 0.17, HH * 0.5, (ZB + ZM) * 0.5), hall_in)
	_box(Vector3(dx - 0.3, HH, 0.04), Vector3(cx, HH * 0.5, ZB + 0.17), Toon.mat(Color("#1a1420"), 0.0))
	_box(Vector3(dx - 0.3, 0.06, ZM - ZB), Vector3(cx, HH - 0.04, (ZB + ZM) * 0.5), Toon.mat(Color("#150f1a"), 0.0))
	var lob := Toon.mat(Color("#e8d7b5"), 0.0)
	_box(Vector3(0.04, LOBBY_H, ZF - ZM - 0.3), Vector3(X0 + 0.17, LOBBY_H * 0.5, (ZM + ZF) * 0.5), lob)
	_box(Vector3(0.04, LOBBY_H, ZF - ZM - 0.3), Vector3(X1 - 0.17, LOBBY_H * 0.5, (ZM + ZF) * 0.5), lob)
	_box(Vector3(dx - 0.3, 0.06, ZF - ZM - 0.3), Vector3(cx, LOBBY_H, (ZM + ZF) * 0.5), Toon.mat(Color("#26232e"), 0.0))
	var downs: Array = []
	for i in 7:
		for j in 2:
			downs.append(Vector3(X0 + 3.0 + i * 3.0, LOBBY_H - 0.06, ZM + 3.0 + j * 4.0))
	_bulbs(downs, Color("#ffe2a8"), 0.07)
	# lobby dado: deep burgundy panels up to 1.1 m, a brass rail, a dark wood skirting
	var dado := Toon.mat(Color("#5e1e28"), 0.0)
	var rail := Toon.mat(C_GOLD.darkened(0.1), 0.0, 0.15)
	var skirt := Toon.mat(Color("#3e281c"), 0.0)
	var lw := ZF - ZM - 0.4
	for xs: float in [X0 + 0.21, X1 - 0.21]:
		_box(Vector3(0.05, 1.1, lw), Vector3(xs, 0.55, (ZM + ZF) * 0.5), dado)
		_box(Vector3(0.09, 0.07, lw), Vector3(xs, 1.12, (ZM + ZF) * 0.5), rail)
		_box(Vector3(0.08, 0.16, lw), Vector3(xs, 0.14, (ZM + ZF) * 0.5), skirt)
	var fw := (dx - DOOR_W) * 0.5 - 0.4
	var mw := (dx - 3.0) * 0.5 - 0.4
	for zr: Array in [[ZF - 0.21, fw, DOOR_W], [ZM + 0.21, mw, 3.0]]:
		var zz: float = zr[0]
		var ww: float = zr[1]
		var gap: float = zr[2]
		for side: float in [-1.0, 1.0]:
			var mx := cx + side * (gap * 0.5 + 0.2 + ww * 0.5)
			_box(Vector3(ww, 1.1, 0.05), Vector3(mx, 0.55, zz), dado)
			_box(Vector3(ww, 0.07, 0.09), Vector3(mx, 1.12, zz), rail)
	# patterned carpet: small gold diamonds on the red
	var dia: Array = []
	for i in 19:
		for j in 8:
			if (i + j) % 2 == 0:
				dia.append(Vector3(X0 + 1.0 + i * 1.2, 0.068, ZM + 0.9 + j * 1.2))
	var dm := MultiMesh.new()
	dm.transform_format = MultiMesh.TRANSFORM_3D
	var dbm := BoxMesh.new()
	dbm.size = Vector3(0.22, 0.012, 0.22)
	dm.mesh = dbm
	dm.instance_count = dia.size()
	for i in dia.size():
		dm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI * 0.25), dia[i]))
	var dmi := MultiMeshInstance3D.new()
	dmi.multimesh = dm
	dmi.material_override = Toon.mat(C_GOLD.darkened(0.3), 0.0)
	dmi.visibility_range_end = 50.0
	add_child(dmi)
	# brass sconces every 3 m on the side walls
	for xs2: float in [X0 + 0.3, X1 - 0.3]:
		for k in 3:
			var sz2 := ZM + 2.0 + k * 3.0
			_box(Vector3(0.1, 0.34, 0.22), Vector3(xs2, 2.3, sz2), Toon.mat(Color("#ffd99a"), 0.0, 1.8), false, 50.0)
			_box(Vector3(0.14, 0.06, 0.3), Vector3(xs2, 2.1, sz2), rail, false, 50.0)
	# roof + cornice
	_box(Vector3(dx + 0.8, 0.35, dz + 0.8), Vector3(cx, HH + 0.17, (ZB + ZF) * 0.5), Toon.mat(Color("#4a3a3c"), 1.0), true)
	var trim := Toon.mat(C_TRIM, 1.0)
	_box(Vector3(dx + 1.1, 0.45, 0.5), Vector3(cx, HH + 0.4, ZF + 0.3), trim)
	_box(Vector3(dx + 1.1, 0.45, 0.5), Vector3(cx, HH + 0.4, ZB - 0.3), trim)
	_box(Vector3(0.5, 0.45, dz + 1.1), Vector3(X0 - 0.3, HH + 0.4, (ZB + ZF) * 0.5), trim)
	_box(Vector3(0.5, 0.45, dz + 1.1), Vector3(X1 + 0.3, HH + 0.4, (ZB + ZF) * 0.5), trim)
	# brick pilasters on the front corners
	for xc: float in [X0, X1]:
		_box(Vector3(0.7, HH, 0.7), Vector3(xc, HH * 0.5, ZF + 0.05), Toon.mat(C_TRIM.darkened(0.1), 0.0))
	# darker base course all round, brick pilasters along the sides, a cream string course
	var base := Toon.mat(C_WALL.darkened(0.45), 0.0)
	var seg2 := (dx - DOOR_W) * 0.5 - 0.3
	_box(Vector3(seg2, 0.9, 0.2), Vector3(X0 + seg2 * 0.5 + 0.1, 0.45, ZF + 0.2), base, false, 120.0)
	_box(Vector3(seg2, 0.9, 0.2), Vector3(X1 - seg2 * 0.5 - 0.1, 0.45, ZF + 0.2), base, false, 120.0)
	for xs: float in [X0 - 0.2, X1 + 0.2]:
		_box(Vector3(0.2, 0.9, dz), Vector3(xs, 0.45, (ZB + ZF) * 0.5), base, false, 120.0)
		_box(Vector3(0.16, 0.22, dz), Vector3(xs, 4.7, (ZB + ZF) * 0.5), Toon.mat(C_TRIM, 1.0), false, 160.0)
		for i in 8:
			_box(Vector3(0.3, HH - 0.9, 0.6), Vector3(xs, 0.9 + (HH - 0.9) * 0.5, ZB + 2.0 + i * 4.3), Toon.mat(C_WALL.darkened(0.12), 0.0), false, 160.0)
	_box(Vector3(dx + 0.3, 0.9, 0.2), Vector3(cx, 0.45, ZB - 0.2), base, false, 120.0)
	# lobby: cream skins on the inner faces of the front wall and the hall wall, a chandelier, a rug, an ottoman
	var skin := Toon.mat(Color("#e8d7b5"), 0.0)
	var sg := (dx - DOOR_W) * 0.5 - 0.3
	_box(Vector3(sg, LOBBY_H, 0.04), Vector3(X0 + 0.15 + sg * 0.5, LOBBY_H * 0.5, ZF - 0.17), skin)
	_box(Vector3(sg, LOBBY_H, 0.04), Vector3(X1 - 0.15 - sg * 0.5, LOBBY_H * 0.5, ZF - 0.17), skin)
	_box(Vector3(DOOR_W + 0.4, LOBBY_H - DOOR_H, 0.04), Vector3(cx, (LOBBY_H + DOOR_H) * 0.5, ZF - 0.17), skin)
	var sm2 := (dx - 3.0) * 0.5 - 0.3
	_box(Vector3(sm2, LOBBY_H, 0.04), Vector3(X0 + 0.15 + sm2 * 0.5, LOBBY_H * 0.5, ZM + 0.17), skin)
	_box(Vector3(sm2, LOBBY_H, 0.04), Vector3(X1 - 0.15 - sm2 * 0.5, LOBBY_H * 0.5, ZM + 0.17), skin)
	_box(Vector3(3.4, LOBBY_H - 3.2, 0.04), Vector3(cx, (LOBBY_H + 3.2) * 0.5, ZM + 0.17), skin)
	for zs: float in [ZM + 0.2, ZF - 0.2]:
		_box(Vector3(dx - 0.4, 0.18, 0.05), Vector3(cx, 0.15, zs), Toon.mat(Color("#5a3826"), 0.0), false, 50.0)
	var lzc := (ZM + ZF) * 0.5
	_box(Vector3(8.0, 0.02, 5.6), Vector3(cx - 3.6, 0.075, lzc), Toon.mat(C_GOLD.darkened(0.2), 0.0), false, 50.0)
	_box(Vector3(7.6, 0.025, 5.2), Vector3(cx - 3.6, 0.08, lzc), Toon.mat(Color("#3d2a4a"), 0.0), false, 50.0)
	var ot := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = 1.0
	om.bottom_radius = 1.05
	om.height = 0.45
	om.radial_segments = 20
	ot.mesh = om
	ot.material_override = Toon.mat(C_VELVET, 0.0)
	ot.position = Vector3(cx - 3.6, 0.3, lzc)
	add_child(ot)
	_pot_tree(Vector3(cx - 3.6, 0.52, lzc), 0.8)
	var ring: Array = []
	for i in 12:
		var a := TAU * float(i) / 12.0
		ring.append(Vector3(cx - 3.6 + cos(a) * 0.8, LOBBY_H - 0.9, lzc + sin(a) * 0.8))
	_bulbs(ring, Color("#ffe3a8"), 0.07)
	_box(Vector3(1.8, 0.06, 1.8), Vector3(cx - 3.6, LOBBY_H - 0.85, lzc), Toon.mat(C_GOLD, 0.0, 0.4), false, 50.0)
	_box(Vector3(0.05, 0.8, 0.05), Vector3(cx - 3.6, LOBBY_H - 0.42, lzc), Toon.mat(C_GOLD, 0.0), false, 50.0)
	# lobby lights (warm)
	_light(Vector3(center.x - 5.0, LOBBY_H - 0.6, (ZM + ZF) * 0.5), Color("#ffd9a0"), 1.6, 10.0)
	_light(Vector3(center.x + 5.0, LOBBY_H - 0.6, (ZM + ZF) * 0.5), Color("#ffd9a0"), 1.6, 10.0)
	_light(Vector3(center.x, LOBBY_H - 0.6, ZF - 1.5), Color("#ffd9a0"), 1.0, 8.0)


func _front() -> void:
	var cx := center.x
	var fz := ZF + 0.16         # outer face of the front wall
	var trim := Toon.mat(C_TRIM, 0.0)
	var gold := Toon.mat(C_GOLD, 0.0, 0.6)
	# door frame + two glass doors (dark, warm glow) + mat
	_box(Vector3(0.22, DOOR_H + 0.15, 0.36), Vector3(cx - DOOR_W * 0.5 - 0.1, (DOOR_H + 0.15) * 0.5, ZF), gold)
	_box(Vector3(0.22, DOOR_H + 0.15, 0.36), Vector3(cx + DOOR_W * 0.5 + 0.1, (DOOR_H + 0.15) * 0.5, ZF), gold)
	_box(Vector3(DOOR_W + 0.42, 0.22, 0.36), Vector3(cx, DOOR_H + 0.11, ZF), gold)
	_box(Vector3(2.4, 0.03, 1.4), Vector3(cx, 0.08, ZF + 1.0), Toon.mat(Color("#7a2230"), 0.0), false, 60.0)
	# canopy (the marquee) over the doors, with three rows of bulbs
	var cz := ZF + 1.7
	_box(Vector3(14.0, 0.45, 3.4), Vector3(cx, 4.35, cz), Toon.mat(Color("#2a2030"), 1.0))
	_box(Vector3(14.2, 0.16, 3.6), Vector3(cx, 4.62, cz), Toon.mat(C_TRIM, 1.0))
	_box(Vector3(13.4, 0.06, 3.0), Vector3(cx, 4.1, cz), Toon.mat(Color("#ffe6a8"), 0.0, 1.6))   # glowing underside
	# letter board on the canopy front (black letters on lit cream, like an old picture house)
	var bz := ZF + 3.45
	_box(Vector3(12.6, 1.7, 0.22), Vector3(cx, 5.45, bz), Toon.mat(Color("#fff3d6"), 0.0, 1.1))
	_box(Vector3(13.0, 0.14, 0.3), Vector3(cx, 6.35, bz), gold)
	_box(Vector3(13.0, 0.14, 0.3), Vector3(cx, 4.55, bz), gold)
	_marquee = _label("NOW SHOWING", Vector3(cx, 5.45, bz + 0.13), 0.0, 120, 0.0068, Color("#241a1c"), FONT)
	_marquee.line_spacing = -6.0
	var spots_a: Array = []
	var spots_b: Array = []
	for i in 33:
		var bx := cx - 6.4 + i * 0.4
		(spots_a if i % 2 == 0 else spots_b).append(Vector3(bx, 6.5, bz + 0.12))
		(spots_b if i % 2 == 0 else spots_a).append(Vector3(bx, 4.4, bz + 0.12))
	for j in 5:
		var by := 4.75 + j * 0.37
		(spots_a if j % 2 == 0 else spots_b).append(Vector3(cx - 6.55, by, bz + 0.12))
		(spots_b if j % 2 == 0 else spots_a).append(Vector3(cx + 6.55, by, bz + 0.12))
	for i in 9:   # sides of the canopy
		var sz := ZF + 0.3 + i * 0.36
		spots_a.append(Vector3(cx - 7.1, 4.35, sz))
		spots_a.append(Vector3(cx + 7.1, 4.35, sz))
	_bulbs(spots_a, Color("#ffd27a"))
	_bulbs(spots_b, Color("#fff1c9"))
	# the name sign on the facade above the canopy
	var ny := HH + 1.35
	_box(Vector3(X1 - X0 + 0.4, 3.0, 0.5), Vector3(center.x, HH + 1.5, ZF), Toon.mat(C_WALL, 0.0), true)
	_box(Vector3(X1 - X0 + 0.9, 0.3, 0.8), Vector3(center.x, HH + 3.1, ZF), Toon.mat(C_TRIM, 1.0))
	_box(Vector3(X1 - X0 + 0.6, 0.5, 0.62), Vector3(center.x, HH + 0.25, ZF + 0.02), Toon.mat(C_WALL.darkened(0.3), 0.0))
	_box(Vector3(19.0, 1.6, 0.3), Vector3(cx, ny, fz + 0.1), Toon.mat(Color("#1d2440"), 0.0))
	_box(Vector3(19.4, 0.12, 0.36), Vector3(cx, ny + 0.85, fz + 0.1), gold)
	_box(Vector3(19.4, 0.12, 0.36), Vector3(cx, ny - 0.85, fz + 0.1), gold)
	_label(NAME, Vector3(cx, ny + 0.02, fz + 0.27), 0.0, 150, 0.0062, Color("#ffd86b"), FONT_XMAS)
	var ring: Array = []
	for i in 31:
		ring.append(Vector3(cx - 9.3 + i * 0.62, ny + 0.98, fz + 0.2))
	_bulbs(ring, Color("#ffe08a"), 0.08)
	# a snow globe on the roof above the sign: white base, glass ball, a little tree and a house inside
	var gx := cx
	var gz := ZF - 1.2
	var gyb := HH + 3.25
	_box(Vector3(2.6, 3.65, 2.6), Vector3(gx, HH + 1.8, gz), Toon.mat(Color("#7a2f35"), 1.0))
	_box(Vector3(2.9, 0.18, 2.9), Vector3(gx, gyb + 0.85, gz), gold)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.7
	sm.height = 3.4
	ball.mesh = sm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.9, 1.0, 0.28)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.emission_enabled = true
	gm.emission = Color("#bfe6ff")
	gm.emission_energy_multiplier = 0.35
	gm.roughness = 0.1
	ball.material_override = gm
	ball.position = Vector3(gx, gyb + 2.45, gz)
	ball.visibility_range_end = 300.0
	add_child(ball)
	_box(Vector3(2.4, 0.3, 2.4), Vector3(gx, gyb + 1.05, gz), Toon.mat(Color("#f4f7fb"), 1.0))
	for j in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.6 - j * 0.15
		cm.height = 0.8
		cm.radial_segments = 10
		cm.rings = 1
		cone.mesh = cm
		cone.material_override = Toon.mat(Color("#2f8f5b"), 0.6)
		cone.position = Vector3(gx - 0.55, gyb + 1.55 + j * 0.42, gz)
		add_child(cone)
	_box(Vector3(0.7, 0.55, 0.6), Vector3(gx + 0.6, gyb + 1.47, gz), Toon.mat(Color("#c9573f"), 0.0))
	_box(Vector3(0.12, 0.12, 0.12), Vector3(gx - 0.55, gyb + 2.85, gz), Toon.mat(Color("#ffd24a"), 0.0, 2.0))
	# vertical blade sign at the west corner: P I C T U R E S
	var bxs := X0 + 0.9
	_box(Vector3(0.36, 5.6, 1.5), Vector3(bxs, 5.2, ZF + 1.0), Toon.mat(Color("#1d2440"), 0.0))
	_box(Vector3(0.42, 0.12, 1.6), Vector3(bxs, 8.05, ZF + 1.0), gold)
	_box(Vector3(0.42, 0.12, 1.6), Vector3(bxs, 2.35, ZF + 1.0), gold)
	for side: float in [-1.0, 1.0]:
		var vl := _label("P\nI\nC\nT\nU\nR\nE\nS", Vector3(bxs + side * 0.19, 5.2, ZF + 1.0), side * PI * 0.5, 72, 0.0085, Color("#ff7a6b"), FONT)
		vl.line_spacing = -18.0
	var vb: Array = []
	for i in 14:
		vb.append(Vector3(bxs, 2.6 + i * 0.4, ZF + 1.78))
	_bulbs(vb, Color("#ffd27a"), 0.08)
	# two lit poster cases either side of the doors
	_poster(Vector3(cx - 4.8, 2.0, fz + 0.06), 0.0, 0, true)
	_poster(Vector3(cx + 4.8, 2.0, fz + 0.06), 0.0, 1, true)
	# street lamps, a bench and a bin on the pavement, a wreath over the doors
	for side: float in [-1.0, 1.0]:
		var lx := cx + side * 9.5
		var lz2 := ZF + 4.6
		_box(Vector3(0.16, 3.6, 0.16), Vector3(lx, 1.8, lz2), Toon.mat(Color("#2a2a30"), 0.6), true, 160.0)
		_box(Vector3(0.5, 0.12, 0.5), Vector3(lx, 3.62, lz2), Toon.mat(Color("#2a2a30"), 1.0), false, 160.0)
		_box(Vector3(0.38, 0.42, 0.38), Vector3(lx, 3.35, lz2), Toon.mat(Color("#ffe1a6"), 0.0, 2.2), false, 200.0)
		_light(Vector3(lx, 3.1, lz2), Color("#ffd49a"), 0.9, 8.0)
	var bx2 := cx + 6.6
	_box(Vector3(2.0, 0.1, 0.5), Vector3(bx2, 0.48, ZF + 1.0), Toon.mat(Color("#6b3f2a"), 1.0), true, 80.0)
	_box(Vector3(2.0, 0.5, 0.08), Vector3(bx2, 0.85, ZF + 0.78), Toon.mat(Color("#6b3f2a"), 0.0), false, 80.0)
	for e: float in [-0.85, 0.85]:
		_box(Vector3(0.08, 0.48, 0.5), Vector3(bx2 + e, 0.24, ZF + 1.0), Toon.mat(Color("#2a2a30"), 0.0), false, 80.0)
	CitySeat.add(self, Vector3(bx2 - 0.45, 0.55, ZF + 1.05), 0.0)
	CitySeat.add(self, Vector3(bx2 + 0.45, 0.55, ZF + 1.05), 0.0)
	var bin := MeshInstance3D.new()
	var bnm := CylinderMesh.new()
	bnm.top_radius = 0.3
	bnm.bottom_radius = 0.26
	bnm.height = 0.9
	bin.mesh = bnm
	bin.material_override = Toon.mat(Color("#2f4a3a"), 1.0)
	bin.position = Vector3(cx - 6.6, 0.5, ZF + 1.0)
	bin.visibility_range_end = 80.0
	add_child(bin)
	var wr := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.62
	wr.mesh = tm
	wr.rotation.x = PI * 0.5
	wr.material_override = Toon.mat(Color("#2f7f52"), 0.3)
	wr.position = Vector3(cx, DOOR_H + 0.75, ZF + 0.32)
	wr.visibility_range_end = 90.0
	add_child(wr)
	_box(Vector3(0.3, 0.2, 0.08), Vector3(cx, DOOR_H + 0.3, ZF + 0.42), Toon.mat(Color("#b3273a"), 0.0), false, 90.0)
	# warm light under the canopy for the pavement at night
	_light(Vector3(cx, 3.6, ZF + 2.2), Color("#ffd49a"), 1.6, 10.0)
	# potted trees by the doors
	for side: float in [-1.0, 1.0]:
		var tx := cx + side * 2.6
		_box(Vector3(0.6, 0.55, 0.6), Vector3(tx, 0.3, ZF + 0.8), Toon.mat(Color("#b3273a"), 0.0), false, 80.0)
		for j in 3:
			var c2 := MeshInstance3D.new()
			var m2 := CylinderMesh.new()
			m2.top_radius = 0.0
			m2.bottom_radius = 0.5 - j * 0.12
			m2.height = 0.7
			m2.radial_segments = 10
			m2.rings = 1
			c2.mesh = m2
			c2.material_override = Toon.mat(Color("#2f8f5b"), 1.0)
			c2.position = Vector3(tx, 0.9 + j * 0.4, ZF + 0.8)
			c2.visibility_range_end = 80.0
			add_child(c2)


# ======================================================================== posters (drawn in code)
## Made-up films: [title, tagline, top colour, bottom colour, accent].
const POSTERS := [
	["Reindeer Run", "Nine hooves. One night.", "#1d3557", "#e07a5f", "#f2cc8f"],
	["Mittens at Midnight", "Lost one. Found love.", "#3d2c5c", "#c7718a", "#ffe3a3"],
	["Attack of the\nSnow Gnomes", "They came from the drift.", "#163b33", "#7fb7a4", "#f4f1de"],
	["The Long Sleigh Home", "A ranch. A storm. A promise.", "#40221f", "#d08c47", "#ffe8c2"],
	["Cocoa Cowboys", "Fastest mugs in the west.", "#5b2a1a", "#e9b872", "#fff4dc"],
	["Northern Lights Over\nBramble Creek", "Some nights glow.", "#0f2b3d", "#43b29d", "#e7f9ff"],
]


func _poster(pos: Vector3, yaw: float, idx: int, lit: bool) -> void:
	var p := Node3D.new()
	p.position = pos
	p.rotation.y = yaw
	add_child(p)
	var row: Array = POSTERS[idx % POSTERS.size()]
	var w := 1.5
	var h := 2.2
	_box(Vector3(w + 0.22, h + 0.22, 0.08), Vector3(0, 0, 0), Toon.mat(C_GOLD.darkened(0.15), 0.0, 0.3 if lit else 0.0), false, 70.0, p)
	var g := Gradient.new()
	g.set_color(0, Color(String(row[2])))
	g.set_color(1, Color(String(row[3])))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 8
	gt.height = 64
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	q.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = gt
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if lit else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	q.material_override = mat
	q.position = Vector3(0, 0, 0.045)
	q.visibility_range_end = 70.0
	p.add_child(q)
	var acc := Color(String(row[4]))
	# a big round moon / sun and a simple ground line with a few shapes
	var moon := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.34
	cm.bottom_radius = 0.34
	cm.height = 0.01
	cm.radial_segments = 24
	moon.mesh = cm
	moon.rotation.x = PI * 0.5
	moon.position = Vector3(0.25, 0.45, 0.055)
	moon.material_override = Toon.mat(acc, 0.0, 0.5)
	moon.visibility_range_end = 70.0
	p.add_child(moon)
	_box(Vector3(w, 0.32, 0.01), Vector3(0, -0.62, 0.056), Toon.mat(Color(String(row[2])).darkened(0.35), 0.0), false, 70.0, p)
	for k in 3:
		var t := MeshInstance3D.new()
		var tm := PrismMesh.new()
		tm.size = Vector3(0.28 + k * 0.05, 0.42 + k * 0.08, 0.01)
		t.mesh = tm
		t.position = Vector3(-0.5 + k * 0.42, -0.3 + k * 0.03, 0.057)
		t.material_override = Toon.mat(Color(String(row[2])).darkened(0.5), 0.0)
		t.visibility_range_end = 70.0
		p.add_child(t)
	_label(String(row[0]), Vector3(0, 0.82, 0.06), 0.0, 64, 0.0036, acc, FONT_XMAS, p)
	_label(String(row[1]), Vector3(0, -0.88, 0.06), 0.0, 40, 0.003, acc.lightened(0.3), FONT_HAND, p)


# ======================================================================== lobby
func _lobby() -> void:
	var lz := (ZM + ZF) * 0.5
	var wood := Toon.mat(Color("#6b3f2a"), 0.0)
	var cream := Toon.mat(C_TRIM, 0.0)
	# popcorn counter along the east wall
	var kx := X1 - 2.2
	_box(Vector3(1.1, 1.05, 6.0), Vector3(kx, 0.53, lz), wood, true)
	_box(Vector3(1.3, 0.08, 6.2), Vector3(kx, 1.08, lz), cream)
	_box(Vector3(0.04, 0.6, 5.6), Vector3(kx - 0.57, 0.55, lz), Toon.mat(C_VELVET, 0.0))
	# popcorn machine: red top, glass box full of popcorn
	_box(Vector3(0.75, 0.12, 0.75), Vector3(kx, 1.18, lz - 1.6), Toon.mat(Color("#b3273a"), 0.0))
	_box(Vector3(0.7, 0.45, 0.7), Vector3(kx, 1.45, lz - 1.6), Toon.mat(Color("#ffe9a8"), 0.0, 0.9))
	_box(Vector3(0.75, 0.25, 0.75), Vector3(kx, 1.8, lz - 1.6), Toon.mat(Color("#b3273a"), 0.0))
	_label("POPCORN", Vector3(kx - 0.39, 1.8, lz - 1.6), -PI * 0.5, 40, 0.0042, Color("#fff1c9"), FONT, null)
	# striped popcorn tubs + cocoa cups on the counter
	for i in 4:
		var tz := lz + 0.2 + i * 0.45
		_box(Vector3(0.26, 0.34, 0.26), Vector3(kx, 1.29, tz), Toon.mat(Color("#f4f1ea") if i % 2 == 0 else Color("#c92f3c"), 0.0), false, 40.0)
		_box(Vector3(0.24, 0.08, 0.24), Vector3(kx, 1.49, tz), Toon.mat(Color("#ffe08a"), 0.0), false, 40.0)
	for i in 3:
		_box(Vector3(0.14, 0.18, 0.14), Vector3(kx + 0.25, 1.21, lz + 2.3 - i * 0.22), Toon.mat(Color("#7a4a30"), 0.0), false, 40.0)
	# menu board on the east wall above the counter
	_box(Vector3(0.08, 1.3, 4.2), Vector3(X1 - 0.24, 2.9, lz), Toon.mat(Color("#2a2a2e"), 0.0))
	_box(Vector3(0.1, 1.42, 4.34), Vector3(X1 - 0.22, 2.9, lz), Toon.mat(C_GOLD, 0.0))
	_label("POPCORN  .  COCOA  .  CANDY CANES\nPEPPERMINT FIZZ  .  NACHOS", Vector3(X1 - 0.29, 2.9, lz), -PI * 0.5, 44, 0.0045, Color("#f4ecd8"), FONT_HAND)
	_label("Concessions", Vector3(X1 - 0.29, 3.85, lz), -PI * 0.5, 64, 0.005, Color("#ffd86b"), FONT_XMAS)
	# posters along the west wall + either side of the hall opening
	_poster(Vector3(X0 + 0.24, 2.3, lz - 2.2), PI * 0.5, 2, false)
	_poster(Vector3(X0 + 0.24, 2.3, lz + 1.6), PI * 0.5, 3, false)
	_poster(Vector3(center.x - 4.5, 2.3, ZM + 0.24), 0.0, 4, false)
	_poster(Vector3(center.x + 4.5, 2.3, ZM + 0.24), 0.0, 5, false)
	# little brass picture lights over each poster
	for pl: Array in [[Vector3(X0 + 0.42, 3.62, lz - 2.2), 0.0], [Vector3(X0 + 0.42, 3.62, lz + 1.6), 0.0], [Vector3(center.x - 4.5, 3.62, ZM + 0.42), 1.0], [Vector3(center.x + 4.5, 3.62, ZM + 0.42), 1.0]]:
		var pp: Vector3 = pl[0]
		var along_x: bool = float(pl[1]) > 0.5
		_box(Vector3(0.9, 0.08, 0.14) if along_x else Vector3(0.14, 0.08, 0.9), pp, Toon.mat(Color("#ffe6b0"), 0.0, 2.0), false, 50.0)
	# a velvet rope line + brass posts in front of the hall opening
	var brass := Toon.mat(C_GOLD, 0.0, 0.2)
	for i in 4:
		var px := center.x - 3.6 + i * 1.2 if i < 2 else center.x + 2.4 + (i - 2) * 1.2
		_box(Vector3(0.12, 0.95, 0.12), Vector3(px, 0.5, ZM + 1.6), brass, false, 50.0)
	_box(Vector3(1.1, 0.06, 0.06), Vector3(center.x - 3.0, 0.85, ZM + 1.6), Toon.mat(C_VELVET, 0.0), false, 50.0)
	_box(Vector3(1.1, 0.06, 0.06), Vector3(center.x + 3.0, 0.85, ZM + 1.6), Toon.mat(C_VELVET, 0.0), false, 50.0)
	# ticket desk on the west side by the doors, with a short rope line leading to it
	var tdx := X0 + 3.4
	var tdz := ZF - 2.6
	_box(Vector3(2.6, 1.1, 0.9), Vector3(tdx, 0.55, tdz), wood, true)
	_box(Vector3(2.8, 0.08, 1.05), Vector3(tdx, 1.12, tdz), cream)
	_box(Vector3(0.04, 0.5, 2.4), Vector3(tdx + 0.0, 0.6, tdz + 0.47), Toon.mat(C_VELVET, 0.0))
	_label("TICKETS", Vector3(tdx, 0.75, tdz + 0.48), 0.0, 48, 0.005, Color("#ffd86b"), FONT)
	_box(Vector3(0.5, 0.35, 0.35), Vector3(tdx - 0.6, 1.33, tdz - 0.1), Toon.mat(Color("#2e2b30"), 0.0))
	_box(Vector3(0.3, 0.02, 0.12), Vector3(tdx + 0.5, 1.17, tdz + 0.2), Toon.mat(Color("#f4ead2"), 0.0))
	for i in 3:
		_box(Vector3(0.1, 0.95, 0.1), Vector3(tdx + 1.9 + i * 1.3, 0.5, tdz + 0.4), brass, false, 50.0)
	_box(Vector3(2.6, 0.06, 0.06), Vector3(tdx + 3.2, 0.85, tdz + 0.4), Toon.mat(C_VELVET, 0.0), false, 50.0)
	# candy shelf on the east wall behind the counter, cup stacks on the counter
	_box(Vector3(0.35, 0.06, 2.4), Vector3(X1 - 0.4, 1.6, lz + 1.6), wood)
	var candy := [Color("#c92f3c"), Color("#2f8f5b"), Color("#f4ead2"), Color("#d9a441"), Color("#6a2b6f")]
	for i in 10:
		_box(Vector3(0.2, 0.22, 0.16), Vector3(X1 - 0.4, 1.74, lz + 0.55 + i * 0.22), Toon.mat(candy[i % candy.size()], 0.0), false, 40.0)
	for i in 3:
		for k in 4:
			_box(Vector3(0.12 - k * 0.005, 0.07, 0.12 - k * 0.005), Vector3(kx - 0.15 + i * 0.16, 1.16 + k * 0.07, lz + 2.75), Toon.mat(Color("#f4f1ea") if k % 2 == 0 else Color("#c92f3c"), 0.0), false, 40.0)
	# a second bench on the hall wall
	_box(Vector3(3.0, 0.45, 0.6), Vector3(center.x - 7.5, 0.25, ZM + 0.75), Toon.mat(C_VELVET, 0.0), true)
	CitySeat.add(self, Vector3(center.x - 8.2, 0.5, ZM + 0.75), 0.0)
	CitySeat.add(self, Vector3(center.x - 6.8, 0.5, ZM + 0.75), 0.0)
	# a bench for waiting
	_box(Vector3(0.6, 0.45, 3.0), Vector3(X0 + 1.2, 0.25, lz + 0.0), Toon.mat(C_VELVET, 0.0), true)
	CitySeat.add(self, Vector3(X0 + 1.2, 0.5, lz - 0.7), PI * 0.5)
	CitySeat.add(self, Vector3(X0 + 1.2, 0.5, lz + 0.7), PI * 0.5)
	# decorated trees in brass pots: the west corner, and a matching pair either side of the doors
	_pot_tree(Vector3(X0 + 1.2, 0.06, ZF - 1.2), 1.15)
	_pot_tree(Vector3(center.x - 2.8, 0.06, ZF - 0.9), 0.95)
	_pot_tree(Vector3(center.x + 2.8, 0.06, ZF - 0.9), 0.95)


# ======================================================================== hall
func _hall() -> void:
	var cx := center.x
	# stepped seat blocks: every row 0.25 m above the one in front. The aisles stay flat (nobody trips at the
	# hall door); a seat is taken from the aisle with E and the sitter is held on the seat (CitySeat).
	var hw := PER_SIDE * SEAT_W + 0.3
	for r in range(1, ROWS):
		var top := ROW_RISE * r
		var rz0 := ROW_Z0 + r * ROW_STEP
		for side: float in [-1.0, 1.0]:
			var mx0 := cx + side * (AISLE * 0.5 + hw * 0.5)
			_box(Vector3(hw, top, ROW_STEP), Vector3(mx0, 0.06 + top * 0.5, rz0), Toon.mat(C_CARPET.darkened(0.12 + 0.02 * r), 0.0), true, 70.0)
			_box(Vector3(hw, 0.04, 0.05), Vector3(mx0, 0.06 + top - 0.02, rz0 - ROW_STEP * 0.5 - 0.02), Toon.mat(C_GOLD.darkened(0.2), 0.0, 0.25), false, 50.0)
	# seats: velvet cushions, backs and dark arms - one MultiMesh per part
	var cushions: Array = []
	var backs: Array = []
	var arms: Array = []
	for r in ROWS:
		var rz := ROW_Z0 + r * ROW_STEP
		var fy := 0.06 + ROW_RISE * r
		for side: float in [-1.0, 1.0]:
			for k in PER_SIDE:
				var sx := cx + side * (AISLE * 0.5 + SEAT_W * 0.5 + k * SEAT_W)
				cushions.append(Vector3(sx, fy + 0.4, rz))
				backs.append(Vector3(sx, fy + 0.72, rz + 0.3))
				arms.append(Vector3(sx - SEAT_W * 0.5, fy + 0.5, rz + 0.05))
				if k == PER_SIDE - 1:
					arms.append(Vector3(sx + side * SEAT_W * 0.5, fy + 0.5, rz + 0.05) if side > 0.0 else Vector3(sx - SEAT_W * 0.5, fy + 0.5, rz + 0.05))
				if k == 0:
					arms.append(Vector3(sx + SEAT_W * 0.5, fy + 0.5, rz + 0.05))
				CitySeat.add(self, Vector3(sx, fy + 0.5, rz), PI)
				get_child(get_child_count() - 1).set("interact_radius", HALL_SEAT_R)
		# one solid low wall per half-row behind the backs, so people walk along the rows from the aisle
		for side: float in [-1.0, 1.0]:
			var w := PER_SIDE * SEAT_W
			var mx := cx + side * (AISLE * 0.5 + w * 0.5)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(w, 1.0, 0.12)
			cs.shape = bs
			cs.position = Vector3(mx, fy + 0.5, rz + 0.36)
			_body.add_child(cs)
	_multi(cushions, Vector3(SEAT_W - 0.08, 0.14, 0.52), C_VELVET)
	_multi(backs, Vector3(SEAT_W - 0.08, 0.7, 0.12), C_VELVET.darkened(0.12))
	_multi(arms, Vector3(0.07, 0.08, 0.5), Color("#3a2a24"))
	# screen frame, black masking and red curtains either side
	var sz := ZB + 0.3
	_box(Vector3(SCREEN_W + 0.6, SCREEN_H + 0.6, 0.12), Vector3(cx, SCREEN_Y, sz), Toon.mat(Color("#0c0b10"), 0.0))
	_box(Vector3(SCREEN_W + 1.0, 0.18, 0.2), Vector3(cx, SCREEN_Y + SCREEN_H * 0.5 + 0.4, sz + 0.05), Toon.mat(C_GOLD, 0.0, 0.3))
	_box(Vector3(SCREEN_W + 2.4, 0.9, 0.3), Vector3(cx, SCREEN_Y + SCREEN_H * 0.5 + 1.0, sz + 0.2), Toon.mat(C_VELVET.darkened(0.1), 0.0))
	for side: float in [-1.0, 1.0]:
		for f in 4:
			var fx := cx + side * (SCREEN_W * 0.5 + 0.35 + f * 0.32)
			_box(Vector3(0.3, HH - 0.6, 0.22 + 0.06 * (f % 2)), Vector3(fx, (HH - 0.6) * 0.5, sz + 0.25), Toon.mat(C_VELVET.darkened(0.05 * (f % 2)), 0.0))
	# a low stage in front of the screen
	_box(Vector3(SCREEN_W + 2.0, 0.6, 1.6), Vector3(cx, 0.3, ZB + 1.1), Toon.mat(Color("#3a2630"), 0.0), true)
	_box(Vector3(SCREEN_W + 2.1, 0.08, 0.1), Vector3(cx, 0.6, ZB + 1.92), Toon.mat(C_GOLD, 0.0, 0.3))
	# side wall drapes + little warm sconces
	for xw: float in [X0 + 0.22, X1 - 0.22]:
		for i in 5:
			var dz := ZB + 4.0 + i * 4.2
			_box(Vector3(0.12, HH - 1.2, 1.4), Vector3(xw, (HH - 1.2) * 0.5 + 0.3, dz), Toon.mat(C_WALL.darkened(0.35), 0.0), false, 60.0)
			_box(Vector3(0.14, 0.3, 0.3), Vector3(xw + (0.08 if xw < cx else -0.08), 3.0, dz + 2.1), Toon.mat(Color("#ffcf8a"), 0.0, 1.6), false, 60.0)
	# EXIT sign over the hall door and dim warm aisle lights along both edges of the middle aisle
	_box(Vector3(1.3, 0.42, 0.08), Vector3(cx, 3.55, ZM - 0.22), Toon.mat(Color("#123d24"), 0.0))
	_label("EXIT", Vector3(cx, 3.55, ZM - 0.27), PI, 64, 0.0055, Color("#5dff9a"), FONT)
	var aisle: Array = []
	for r in ROWS + 2:
		for side: float in [-1.0, 1.0]:
			aisle.append(Vector3(cx + side * (AISLE * 0.5 - 0.08), 0.1, ROW_Z0 - 1.0 + r * ROW_STEP))
	_bulbs(aisle, Color("#ffb46a"), 0.05)
	# projector window high on the back wall + a soft beam while the film runs
	_box(Vector3(1.0, 0.6, 0.1), Vector3(cx + 2.0, HH - 1.4, ZM - 0.2), Toon.mat(Color("#fff3d0"), 0.0, 1.4))
	# house lights
	for p: Vector3 in [Vector3(cx - 6.0, HH - 1.6, ZB + 6.0), Vector3(cx + 6.0, HH - 1.6, ZB + 6.0), Vector3(cx - 6.0, HH - 1.6, ZB + 16.0),
			Vector3(cx + 6.0, HH - 1.6, ZB + 16.0), Vector3(cx, HH - 2.0, ZB + 11.0)]:
		_hall_lights.append(_light(p, Color("#ffcf96"), 1.6, 15.0))
	for p2: Vector3 in [Vector3(X0 + 1.2, 2.4, ZB + 9.0), Vector3(X1 - 1.2, 2.4, ZB + 9.0), Vector3(X0 + 1.2, 2.4, ZB + 18.0), Vector3(X1 - 1.2, 2.4, ZB + 18.0)]:
		_light(p2, Color("#ffb877"), 0.7, 7.0)
	# ceiling: a warm plaster cove with a row of little star lights
	var stars: Array = []
	for i in 9:
		for j in 4:
			stars.append(Vector3(X0 + 2.0 + i * 2.5, HH - 0.12, ZB + 3.0 + j * 5.5))
	_bulbs(stars, Color("#ffe6b0"), 0.06)


func _multi(spots: Array, size: Vector3, col: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(col, 0.0)
	mmi.visibility_range_end = 90.0
	add_child(mmi)
