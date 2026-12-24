extends RefCounted
## Winter seat: Glimmerfrost Lake in the far south-west corner. A big irregular sheet of dark clear ice
## (frost drifts and cracks drawn by the ice shader, a few real snow drifts on top), reeds and snowy pines
## on the shore, a wooden jetty, two ice-fishing huts with holes (the normal fishing minigame), a warming
## hut with a stove, skates and a bench, lanterns and a carved welcome sign by the end of the dirt road.
## Everything is placed from fixed numbers / fixed seeds: the same lake on every PC.

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const B := preload("res://scripts/ext/winter/winter_build.gd")
const ICE_SHADER := preload("res://scripts/ext/winter/toon_ice.gdshader")
const PINE := "res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb"
const REED := [Color("#b59a62"), Color("#9c8350"), Color("#7f7444"), Color("#c8b27a")]
const HUT_COLS := [Color("#b8443c"), Color("#2f5f8f")]


static func build(root: Node3D, ctrl: Node3D) -> void:
	var v := Node3D.new()
	v.name = "GlimmerfrostLake"
	root.add_child(v)
	var st := Props.vc_begin()       # snow on top
	var st2 := Props.vc_begin()      # clean
	var glow := Props.vc_begin()     # lantern glass, warm windows
	var body := B._body(v)
	Geo.sync()
	if not Geo.PLAN_LAKE:   # --- rh2 seat --- the new map's ground and water builders make the ice, shore and trees
		_ice(v)
		_drifts(v)
		_rim(v)
		_reeds(st2)
		_pines(v, body)
	_jetty(v, st, st2, glow, body)
	_warming_hut(v, st, st2, glow, body, ctrl)
	for i in Geo.LAKE_HUTS.size():
		_fishing_hut(v, st, st2, glow, body, i)
		var hh: Array = Geo.LAKE_HUTS[i]
		var hq := Geo.lake_point(float(hh[0]), float(hh[1]))
		var hn := Geo.lake_normal(float(hh[0]))
		ctrl.add_roof(Transform3D(Basis(Vector3.UP, _yaw_to(-hn)), Vector3(hq.x, Geo.LAKE_ICE_Y, hq.y)), 1.2, 1.2, 2.2)
	_sign(v, st, st2, glow)
	_boardwalk(st2, glow)
	_shore_life(v, st, st2, glow, body, ctrl)
	Props.vc_commit(st, v, 1.0, 300.0)
	Props.vc_commit(st2, v, 0.0, 260.0)
	var gm := Props.vc_commit(glow, v, 0.0, 320.0, false)
	gm.material_override = Toon.mat(B.WARM, 0.0, 2.6)


static func _g(q: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(q.x, MapBuilder.height(q.x, q.y) + lift, q.y)


## Yaw that turns a node's +Z towards the world direction d (x, z).
static func _yaw_to(d: Vector2) -> float:
	return atan2(d.x, d.y)


# ------------------------------------------------------------------ ice
static func _ice(v: Node3D) -> void:
	var c := Vector3(Geo.LAKE_C.x, Geo.LAKE_ICE_Y, Geo.LAKE_C.y)
	var ring := Geo.lake_outline(120, 3.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := ring.size()
	for i in n:
		var a := Vector3(ring[i].x, Geo.LAKE_ICE_Y, ring[i].y)
		var b := Vector3(ring[(i + 1) % n].x, Geo.LAKE_ICE_Y, ring[(i + 1) % n].y)
		for p in [c, a, b]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
			faces.append(p)
	var ice := MeshInstance3D.new()
	ice.name = "LakeIce"
	ice.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = ICE_SHADER
	m.set_shader_parameter("ice_clear", Color(0.17, 0.33, 0.5))
	m.set_shader_parameter("ice_frost", Color(0.86, 0.93, 0.98))
	m.set_shader_parameter("frost_amount", 0.16)
	m.set_shader_parameter("crack_scale", 0.12)
	m.set_shader_parameter("crack_strength", 0.6)
	m.set_shader_parameter("specular_strength", 0.45)
	m.set_shader_parameter("rim_strength", 0.0)
	ice.material_override = m
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(ice)
	var ib := B._body(v, "ice")
	ib.name = "LakeIceBody"
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	ib.add_child(cs)


## Low wind-blown snow drifts lying on the ice (one MultiMesh).
static func _drifts(v: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77104
	var xfs: Array = []
	for i in 26:
		var a := rng.randf() * TAU
		var q := Geo.lake_point(a, -rng.randf_range(0.8, 5.0))
		if not Geo.on_lake(q.x, q.y):
			continue
		# long and low, lying along the shore like wind-blown snow
		var t := Geo.lake_normal(a)
		var yaw := atan2(t.x, t.y) + PI * 0.5 + rng.randf_range(-0.25, 0.25)
		var bas := Basis(Vector3.UP, yaw).scaled(Vector3(rng.randf_range(3.5, 7.0), rng.randf_range(0.07, 0.13), rng.randf_range(0.7, 1.3)))
		xfs.append(Transform3D(bas, Vector3(q.x, Geo.LAKE_ICE_Y - 0.03, q.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radial_segments = 20
	sm.rings = 6
	sm.radius = 1.0
	sm.height = 2.0
	sm.is_hemisphere = true
	mm.mesh = sm
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SnowDrifts"
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(Color("#f4f8fc"), 1.0)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	v.add_child(mmi)


## A clean band of packed snow round the ice edge (one mesh), so the lake reads as a tidy sheet of ice.
static func _rim(v: Node3D) -> void:
	var inner := Geo.lake_outline(120, -2.2)
	var outer := Geo.lake_outline(120, 1.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := inner.size()
	for i in n:
		var j := (i + 1) % n
		var a := Vector3(inner[i].x, Geo.LAKE_ICE_Y + 0.025, inner[i].y)
		var b := Vector3(inner[j].x, Geo.LAKE_ICE_Y + 0.025, inner[j].y)
		var c := Vector3(outer[i].x, Geo.LAKE_ICE_Y + 0.07, outer[i].y)
		var d := Vector3(outer[j].x, Geo.LAKE_ICE_Y + 0.07, outer[j].y)
		for q in [a, c, b, b, c, d]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q)
	var mi := MeshInstance3D.new()
	mi.name = "SnowRim"
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#f4f8fc"), 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(mi)


## Reed clumps along the shoreline (thin merged blades, no colliders).
static func _reeds(st2: SurfaceTool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77105
	for k in 46:
		var a := TAU * float(k) / 46.0 + rng.randf_range(-0.05, 0.05)
		if _busy(a):
			continue
		var q := Geo.lake_point(a, rng.randf_range(0.2, 1.8))
		var gy := MapBuilder.height(q.x, q.y)
		for b in 7:
			var off := Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7))
			var h := rng.randf_range(0.7, 1.5)
			var lean := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
			var base := Vector3(q.x + off.x, maxf(gy, Geo.LAKE_ICE_Y) - 0.05, q.y + off.y)
			var col: Color = REED[rng.randi() % REED.size()]
			Props.vc_box(st2, Vector3(0.035, h, 0.035), Transform3D(lean, base + lean * Vector3(0, h * 0.5, 0)), col)
			if b % 3 == 0:
				Props.vc_box(st2, Vector3(0.07, 0.2, 0.07), Transform3D(lean, base + lean * Vector3(0, h - 0.08, 0)), Color("#5a3a26"))


## Angles kept clear for the jetty, the warming hut, the sign and the road end.
static func _busy(a: float) -> bool:
	for c: float in [float(Geo.LAKE_JETTY[0]), float(Geo.LAKE_WARM[0]), float(Geo.LAKE_SIGN[0])]:
		if absf(wrapf(a - c, -PI, PI)) < 0.12:
			return true
	return false


## Snowy pines on the shore band (one MultiMesh, a trunk collider each).
static func _pines(v: Node3D, body: StaticBody3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77106
	var xfs: Array = []
	for k in 54:
		var a := TAU * float(k) / 54.0 + rng.randf_range(-0.04, 0.04)
		if absf(wrapf(a - float(Geo.LAKE_SIGN[0]), -PI, PI)) < 0.32 or absf(wrapf(a - float(Geo.LAKE_WARM[0]), -PI, PI)) < 0.2 or absf(wrapf(a - float(Geo.LAKE_JETTY[0]), -PI, PI)) < 0.12:
			continue
		var q := Geo.lake_point(a, rng.randf_range(9.0, 26.0))
		if not Geo.LAKE_FLAT.has_point(q) or _taken(q, 7.0):
			continue
		var s := rng.randf_range(1.7, 2.6)
		var p := _g(q, -0.1)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p))
		B._col_cyl(body, 0.45, 3.0, p + Vector3(0, 1.5, 0))
	MapDressing.scatter(v, PINE, xfs, 1.0, true, 340.0)


## True when q is on (or within `pad` metres of) a road or a base-map flat zone such as Sled Hill.
static func _taken(q: Vector2, pad: float) -> bool:
	for r: Rect2 in MapBuilder.EXTRA_FLAT:
		if r.grow(pad).has_point(q):
			return true
	for sr: Array in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			if MapBuilder._seg_dist(q, pts[i], pts[i + 1]) < float(sr[1]) * 0.5 + pad:
				return true
	return false


# ------------------------------------------------------------------ jetty
static func _jetty(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D) -> void:
	var a: float = Geo.LAKE_JETTY[0]
	var length: float = Geo.LAKE_JETTY[1]
	var nrm := Geo.lake_normal(a)
	var root2 := Geo.lake_point(a, 3.0)
	var inward := Vector3(-nrm.x, 0, -nrm.y)
	var bas := Basis(Vector3.UP, _yaw_to(-nrm))          # local +Z runs out over the ice
	var deck_y := Geo.LAKE_ICE_Y + (0.62 if Geo.PLAN_LAKE else 0.35)   # --- rh2 seat --- the plan's bank stands 0.8 m over the ice
	var r3 := Vector3(root2.x, deck_y, root2.y)
	var planks := int(length / 0.98)
	for i in planks:
		var p := r3 + inward * (0.5 + i * 0.98)
		Props.vc_box(st, Vector3(2.4, 0.08, 0.9), Transform3D(bas, p), B.PLANK if i % 2 == 0 else Color("#a87c50"))
	for t in [0.6, length * 0.35, length * 0.7, length - 0.4]:
		for sx in [-1.1, 1.1]:
			var pp: Vector3 = r3 + inward * t + bas.x * sx
			Props.vc_box(st, Vector3(0.22, 1.3, 0.22), Transform3D(bas, pp + Vector3(0, -0.35, 0)), B.LOG_B)
	# side rails along the outer half
	for sx in [-1.15, 1.15]:
		Props.vc_beam(st2, r3 + inward * (length * 0.45) + bas.x * sx + Vector3(0, 0.75, 0), r3 + inward * (length - 0.4) + bas.x * sx + Vector3(0, 0.75, 0), 0.09, B.LOG_A)
		for t in [length * 0.45, length * 0.7, length - 0.4]:
			Props.vc_box(st2, Vector3(0.1, 0.8, 0.1), Transform3D(bas, r3 + inward * t + bas.x * sx + Vector3(0, 0.38, 0)), B.LOG_B)
	B._col(body, Vector3(2.4, 0.4, length), Transform3D(bas, r3 + inward * (length * 0.5) + Vector3(0, -0.16, 0)))
	var tip := r3 + inward * (length - 0.4)
	for sx in [-1.15, 1.15]:
		B._lantern_post(st2, glow, tip + bas.x * sx)
	var segs: Array = []
	for sx in [-1.15, 1.15]:
		var a0: Vector3 = r3 + inward * 0.6 + bas.x * sx + Vector3(0, 1.5, 0)
		segs.append([a0, tip + bas.x * sx + Vector3(0, 1.5, 0)])
	MapBuilder.string_lights(v, segs, 0.35, 0.7, false)
	MapBuilder._night_light(v, tip + Vector3(0, 1.9, 0), Color("#ffc98a"), 1.4, 10.0)


# ------------------------------------------------------------------ warming hut
static func _warming_hut(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, ctrl: Node3D) -> void:
	var a: float = Geo.LAKE_WARM[0]
	var q := Geo.lake_point(a, float(Geo.LAKE_WARM[1]))
	var nrm := Geo.lake_normal(a)
	var pos := Vector3(q.x, Geo.LAKE_SHORE_Y, q.y)
	if Geo.PLAN_LAKE:
		pos.y = MapBuilder.height(q.x, q.y)   # --- rh2 seat --- the plan's shore height
	var yaw := _yaw_to(-nrm)                             # the door looks at the lake
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var w := 4.6
	var d := 3.8
	Props.vc_box(st2, Vector3(w + 1.6, 0.16, d + 2.4), xf * B._t(Vector3(0, -0.05, 0.6)), Color("#8a6040"))
	for k in 9:
		Props.vc_box(st2, Vector3(w + 1.62, 0.02, 0.04), xf * B._t(Vector3(0, 0.035, -d * 0.5 - 0.5 + k * ((d + 2.4) / 8.0))), Color("#5e3f27"))
	B._col(body, Vector3(w + 1.6, 0.16, d + 2.4), xf * B._t(Vector3(0, -0.05, 0.6)))
	B._shell(st, st2, body, xf, w, d)
	B._front_wall(st2, glow, body, xf, w, d)
	ctrl.add_roof(xf, w * 0.5, d * 0.5, 2.5)
	B._lantern(st2, glow, xf, Vector3(0, 2.2, 0.0), 0.3)
	MapBuilder._night_light(v, xf * Vector3(0, 1.9, 0.2), Color("#ffb877"), 1.5, 7.5)
	# iron stove in the back corner with a glowing door, stovepipe through the roof
	Props.vc_box(st2, Vector3(0.7, 0.8, 0.6), xf * B._t(Vector3(-1.4, 0.46, -1.2)), B.DARK)
	Props.vc_box(glow, Vector3(0.36, 0.26, 0.04), xf * B._t(Vector3(-1.4, 0.42, -0.89)), Color("#ff9a4a"))
	Props.vc_box(st2, Vector3(0.16, 2.6, 0.16), xf * B._t(Vector3(-1.4, 2.1, -1.2)), Color("#3a3d42"))
	# bench along the back wall inside (two seats) and a skate rack by the door
	Props.vc_box(st2, Vector3(2.2, 0.07, 0.42), xf * B._t(Vector3(0.6, B.SEAT_Y - 0.035, -1.35)), B.PLANK)
	for sx in [-0.4, 1.6]:
		Props.vc_box(st2, Vector3(0.09, B.SEAT_Y - 0.07, 0.36), xf * B._t(Vector3(sx, (B.SEAT_Y - 0.07) * 0.5, -1.35)), B.LOG_B)
	Props.vc_box(st2, Vector3(0.6, 0.035, 0.44), xf * B._t(Vector3(1.2, B.SEAT_Y + 0.018, -1.35)), B.RED)
	B._col(body, Vector3(2.2, B.SEAT_Y, 0.42), xf * B._t(Vector3(0.6, B.SEAT_Y * 0.5, -1.35)))
	Props.vc_box(st2, Vector3(0.08, 1.2, 1.2), xf * B._t(Vector3(w * 0.5 - 0.36, 1.2, 0.6)), B.PLANK)
	for i in 4:
		var bc: Color = [B.CREAM, Color("#3d6fb0"), B.RED, B.GREEN][i]
		Props.vc_box(st2, Vector3(0.24, 0.2, 0.14), xf * B._t(Vector3(w * 0.5 - 0.48, 0.95 + (i % 2) * 0.45, 0.25 + floorf(i / 2.0) * 0.55)), bc)
	# bench outside along the front wall, looking at the ice
	var bz := d * 0.5 + 0.45
	Props.vc_box(st, Vector3(2.0, 0.08, 0.46), xf * B._t(Vector3(-1.2, 0.45, bz)), B.PLANK)
	for sx in [-2.0, -0.4]:
		Props.vc_box(st2, Vector3(0.1, 0.45, 0.4), xf * B._t(Vector3(sx, 0.225, bz)), B.LOG_B)
	B._col(body, Vector3(2.0, 0.49, 0.46), xf * B._t(Vector3(-1.2, 0.245, bz)))
	B._lantern_post(st2, glow, xf * Vector3(1.9, 0, bz + 0.5))
	var fwd := xf.basis * Vector3(0, 0, 0.6)             # stand up towards the lake side
	var seats: Array = [
		[xf * Vector3(-0.2, B.SEAT_Y, -1.35), yaw + PI],
		[xf * Vector3(1.3, B.SEAT_Y, -1.35), yaw + PI],
		[xf * Vector3(-1.7, 0.49, bz), yaw + PI],
		[xf * Vector3(-0.7, 0.49, bz), yaw + PI],
	]
	for s: Array in seats:
		var idx: int = ctrl.seats.size()
		ctrl.seats.append({"pos": s[0], "yaw": s[1], "out": fwd})
		B._prompt(v, (s[0] as Vector3) + Vector3(0, 0.5, 0), 1.2, func(_p: Node) -> String: return ctrl.seat_prompt(idx), func(_p: Node) -> void: ctrl.sit(idx))
	B._prompt(v, xf * Vector3(w * 0.5 - 0.9, 1.0, 0.6), 1.6, ctrl.skate_prompt, func(_p: Node) -> void: B.Board.open(v, "skates", ctrl))
	B._sign_plank(v, st2, xf, Vector3(0, 2.75, d * 0.5 + 0.2), "WARMING HUT", 2.6)


# ------------------------------------------------------------------ ice-fishing huts
static func _fishing_hut(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, i: int) -> void:
	var h: Array = Geo.LAKE_HUTS[i]
	var a: float = h[0]
	var q := Geo.lake_point(a, float(h[1]))
	var nrm := Geo.lake_normal(a)
	var pos := Vector3(q.x, Geo.LAKE_ICE_Y, q.y)
	var bas := Basis(Vector3.UP, _yaw_to(-nrm))           # +Z = door side, looks at the hole
	var xf := Transform3D(bas, pos)
	var col: Color = HUT_COLS[i % HUT_COLS.size()]
	# a plank deck under the hut and out to the hole
	Props.vc_box(st2, Vector3(3.0, 0.08, 3.4), xf * B._t(Vector3(0, 0.04, 0.3)), Color("#8a6040"))
	for k in 6:
		Props.vc_box(st2, Vector3(3.02, 0.012, 0.04), xf * B._t(Vector3(0, 0.083, -1.35 + k * 0.68)), Color("#5e3f27"))
	# a trodden snow path from the jetty tip out to the hut (no jetty on the plan's lake: --- rh2 seat ---)
	var jt := Geo.lake_point(float(Geo.LAKE_JETTY[0]), -float(Geo.LAKE_JETTY[1]) + 2.5)
	var door := Vector2(pos.x, pos.z) + Vector2(-nrm.x, -nrm.y) * 2.4
	var steps := int(jt.distance_to(door) / 1.1) if not Geo.PLAN_LAKE else 0
	var pd := (door - jt).normalized()
	for k in steps:
		var qq := jt.lerp(door, (float(k) + 0.5) / float(steps))
		if Geo.on_lake(qq.x, qq.y) and qq.distance_to(Vector2(pos.x, pos.z)) > 2.2:
			Props.vc_box(st, Vector3(1.0, 0.03, 1.15), Transform3D(Basis(Vector3.UP, atan2(pd.x, pd.y) + sin(k * 1.7) * 0.15), Vector3(qq.x, Geo.LAKE_ICE_Y + 0.012, qq.y)), Color("#e3e9f0"))
	var dark := col.darkened(0.25)
	# plank walls (alternating boards), cream corner posts, snowy pitched roof
	for k in 8:
		var y := 0.14 + k * 0.27
		var c2 := col if k % 2 == 0 else dark
		Props.vc_box(st2, Vector3(2.4, 0.27, 0.1), xf * B._t(Vector3(0, y, -1.15)), c2)
		for sx in [-1.15, 1.15]:
			if k >= 3 and k <= 5 and sx > 0.0:
				Props.vc_box(st2, Vector3(0.1, 0.27, 0.5), xf * B._t(Vector3(sx, y, -0.95)), c2)
				Props.vc_box(st2, Vector3(0.1, 0.27, 0.5), xf * B._t(Vector3(sx, y, 0.95)), c2)
			else:
				Props.vc_box(st2, Vector3(0.1, 0.27, 2.4), xf * B._t(Vector3(sx, y, 0)), c2)
		if k <= 6:
			Props.vc_box(st2, Vector3(0.8, 0.27, 0.1), xf * B._t(Vector3(-0.8, y, 1.15)), c2)
			Props.vc_box(st2, Vector3(0.8, 0.27, 0.1), xf * B._t(Vector3(0.8, y, 1.15)), c2)
		else:
			Props.vc_box(st2, Vector3(2.4, 0.27, 0.1), xf * B._t(Vector3(0, y, 1.15)), c2)
	for cx in [-1.18, 1.18]:
		for cz in [-1.18, 1.18]:
			Props.vc_box(st2, Vector3(0.14, 2.2, 0.14), xf * B._t(Vector3(cx, 1.1, cz)), B.CREAM)
	# door (dark planks, a little ajar) and its frame, a warm window on the side
	var leaf := Basis(Vector3.UP, 1.2)
	Props.vc_box(st2, Vector3(0.8, 1.86, 0.06), xf * Transform3D(leaf, Vector3(0.4, 0, 1.2) + leaf * Vector3(-0.4, 0.95, 0.03)), Color("#5b4636"))
	Props.vc_box(st2, Vector3(0.95, 0.1, 0.14), xf * B._t(Vector3(0, 1.93, 1.15)), B.CREAM)
	Props.vc_box(glow, Vector3(0.06, 0.66, 0.86), xf * B._t(Vector3(1.15, 1.1, 0)), Color("#ffd27a"))
	Props.vc_box(st2, Vector3(0.1, 0.06, 0.95), xf * B._t(Vector3(1.19, 1.1, 0)), B.CREAM)
	Props.vc_box(st2, Vector3(0.1, 0.8, 0.06), xf * B._t(Vector3(1.19, 1.1, 0)), B.CREAM)
	for sz in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(2.9, 0.12, 1.75), xf * Transform3D(Basis(Vector3.RIGHT, sz * 0.62), Vector3(0, 2.62, sz * 0.66)), Color("#f1ede2"))
	for gx in [-1.15, 1.15]:
		for gs: Vector2 in [Vector2(2.29, 2.2), Vector2(2.54, 1.45), Vector2(2.79, 0.8), Vector2(2.96, 0.3)]:
			Props.vc_box(st2, Vector3(0.1, 0.25, gs.y), xf * B._t(Vector3(gx, gs.x, 0)), dark)
	Props.vc_box(st2, Vector3(0.16, 1.0, 0.16), xf * B._t(Vector3(-0.6, 3.2, -0.5)), Color("#3a3d42"))
	# inside: a stool and a bucket
	Props.vc_box(st2, Vector3(0.4, 0.45, 0.4), xf * B._t(Vector3(-0.5, 0.23, -0.4)), B.PLANK)
	Props.vc_box(st2, Vector3(0.3, 0.3, 0.3), xf * B._t(Vector3(1.6, 0.15, 1.6)), Color("#7d8794"))
	B._col(body, Vector3(2.4, 2.4, 0.2), xf * B._t(Vector3(0, 1.2, -1.15)))
	for sx in [-1.15, 1.15]:
		B._col(body, Vector3(0.2, 2.4, 2.4), xf * B._t(Vector3(sx, 1.2, 0)))
	MapBuilder._night_light(v, xf * Vector3(0.8, 1.7, 1.9), Color("#ffc98a"), 1.0, 6.5)
	# the hole in front of the door: dark water, a rim of shovelled snow, sawn ice blocks, a tip-up flag
	if Geo.PLAN_LAKE:
		return   # --- rh2 seat --- on the new map FishingSession.build_holes draws it and rh2_fishing.gd adds the prompt
	var hq: Vector2 = Geo.lake_holes()[i]
	var hp := Vector3(hq.x, Geo.LAKE_ICE_Y, hq.y)
	var hole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.02
	cm.radial_segments = 20
	hole.mesh = cm
	hole.material_override = Toon.mat(Color("#173450"), 0.0)
	hole.position = hp + Vector3(0, 0.015, 0)
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.visibility_range_end = 160.0
	v.add_child(hole)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.48
	tm.outer_radius = 0.74
	tm.rings = 20
	tm.ring_segments = 6
	rim.mesh = tm
	rim.material_override = Toon.mat(Color("#f4f8fc"), 1.0)
	rim.position = hp + Vector3(0, 0.02, 0)
	rim.scale = Vector3(1, 0.42, 1)
	rim.visibility_range_end = 160.0
	v.add_child(rim)
	for k in 3:
		var ka := float(k) * 1.37 + float(i) * 0.9 + 2.2
		Props.vc_box(st2, Vector3(0.24 - 0.03 * k, 0.14, 0.17), Transform3D(Basis(Vector3.UP, ka * 1.7), hp + Vector3(cos(ka) * 0.95, 0.07, sin(ka) * 0.95)), Color("#cfe8f7"))
	var fa := float(i) * 0.9 + 0.7
	Props.vc_box(st2, Vector3(0.03, 0.95, 0.03), B._t(hp + Vector3(cos(fa) * 0.9, 0.475, sin(fa) * 0.9)), B.LOG_B)
	Props.vc_box(st2, Vector3(0.3, 0.18, 0.02), B._t(hp + Vector3(cos(fa) * 0.9 + 0.16, 0.85, sin(fa) * 0.9)), B.RED)
	var spot := hp
	Interactable.make(v, hp + Vector3(0, 0.6, 0), 2.4,
		func(p: Node) -> String:
			var pl := p as Player
			if pl == null or pl.state != "walk" or pl.seat_vehicle or pl.carrying != "":
				return ""
			return "E: Ice fish (catch fish to sell)",
		func(p: Node) -> void:
			var pl := p as Player
			if pl:
				pl.start_fishing(spot))


# ------------------------------------------------------------------ campfire, benches and lantern posts on the shore
static func _shore_life(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, ctrl: Node3D) -> void:
	# lantern posts round the shore (glow only, no real lights)
	for a: float in Geo.LAKE_LANTERNS:
		B._lantern_post(st2, glow, _g(Geo.lake_point(a, 3.2)))
	# two benches looking out over the ice
	for a: float in Geo.LAKE_BENCHES:
		var q := Geo.lake_point(a, 4.2)
		var nrm := Geo.lake_normal(a)
		var yaw := _yaw_to(nrm)
		var bas := Basis(Vector3.UP, yaw)
		var p := _g(q)
		Props.vc_box(st, Vector3(2.0, 0.08, 0.46), Transform3D(bas, p + Vector3(0, 0.45, 0)), B.PLANK)
		Props.vc_box(st2, Vector3(2.0, 0.42, 0.08), Transform3D(bas, p + bas * Vector3(0, 0.78, 0.24)), B.PLANK)
		for sx in [-0.85, 0.85]:
			Props.vc_box(st2, Vector3(0.1, 0.9, 0.46), Transform3D(bas, p + bas * Vector3(sx, 0.45, 0.02)), B.LOG_B)
		B._col(body, Vector3(2.0, 0.49, 0.46), Transform3D(bas, p + Vector3(0, 0.245, 0)))
		for sx in [-0.45, 0.45]:
			var sp := p + bas * Vector3(sx, 0.49, 0)
			var idx: int = ctrl.seats.size()
			ctrl.seats.append({"pos": sp, "yaw": yaw, "out": Vector3(-nrm.x, 0, -nrm.y) * 0.6})
			B._prompt(v, sp + Vector3(0, 0.5, 0), 1.1, func(_p: Node) -> String: return ctrl.seat_prompt(idx), func(_p: Node) -> void: ctrl.sit(idx))
	# campfire with log seats, a warm glow and two townsfolk warming their hands
	var fa: float = Geo.LAKE_FIRE
	var c := _g(Geo.lake_point(fa, 9.0))
	ctrl.lake_fire_pos = c
	for k in 9:
		var a2 := TAU * k / 9.0
		Props.vc_box(st, Vector3(0.42, 0.3, 0.32), Transform3D(Basis(Vector3.UP, -a2), c + Vector3(cos(a2) * 0.85, 0.15, sin(a2) * 0.85)), B.STONE if k % 2 == 0 else Color("#7b7d86"))
	Props.vc_beam(st2, c + Vector3(-0.5, 0.1, -0.15), c + Vector3(0.5, 0.26, 0.15), 0.17, B.LOG_B)
	Props.vc_beam(st2, c + Vector3(0.15, 0.1, -0.5), c + Vector3(-0.15, 0.26, 0.5), 0.17, B.LOG_A)
	B._col_cyl(body, 1.0, 0.45, c + Vector3(0, 0.22, 0))
	var cols := [Color("#ff7a2a"), Color("#ffb03a"), Color("#ffe07a")]
	var sizes := [Vector2(0.4, 0.95), Vector2(0.28, 0.72), Vector2(0.17, 0.5)]
	for k in 3:
		var fl := Node3D.new()
		fl.position = c + Vector3(0.1 * k - 0.1, 0.18, 0.06 * k)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = (sizes[k] as Vector2).x
		cm.height = (sizes[k] as Vector2).y
		cm.radial_segments = 7
		cm.rings = 1
		mi.mesh = cm
		mi.position.y = (sizes[k] as Vector2).y * 0.5
		mi.material_override = Toon.mat(cols[k], 0.0, 3.2)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 140.0
		fl.add_child(mi)
		v.add_child(fl)
		ctrl.flames.append(fl)
	var ol := OmniLight3D.new()
	ol.position = c + Vector3(0, 1.0, 0)
	ol.light_color = Color("#ff9a4a")
	ol.light_energy = 2.2
	ol.omni_range = 10.0
	ol.omni_attenuation = 1.2
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 40.0
	ol.distance_fade_length = 10.0
	v.add_child(ol)
	var n := 0
	for k in 3:
		var a3 := PI * 0.3 + TAU * k / 3.0
		var rdir := Vector3(cos(a3), 0, sin(a3))
		var tang := Vector3(-rdir.z, 0, rdir.x)
		var bc := c + rdir * 2.4
		var bas2 := Basis(tang, Vector3.UP, tang.cross(Vector3.UP))
		Props.vc_box(st, Vector3(1.8, 0.4, 0.44), Transform3D(bas2, bc + Vector3(0, 0.2, 0)), B.LOG_A if k % 2 == 0 else B.LOG_B)
		B._col(body, Vector3(1.8, 0.4, 0.44), Transform3D(bas2, bc + Vector3(0, 0.2, 0)))
		var yaw2 := atan2(rdir.x, rdir.z)
		for sx in [-0.45, 0.45]:
			var sp2: Vector3 = bc + tang * sx + Vector3(0, 0.4, 0)
			if n < 2:
				var folk: Node3D = B.Sitter.new()
				folk.position = sp2
				folk.rotation.y = yaw2
				v.add_child(folk)
				folk.setup(7300 + n * 41, false, 0.4 if n == 0 else -0.4)
			else:
				var idx2: int = ctrl.seats.size()
				ctrl.seats.append({"pos": sp2, "yaw": yaw2, "out": rdir * 0.6})
				B._prompt(v, sp2 + Vector3(0, 0.5, 0), 1.1, func(_p: Node) -> String: return ctrl.seat_prompt(idx2), func(_p: Node) -> void: ctrl.sit(idx2))
			n += 1


# ------------------------------------------------------------------ boardwalk from the road to the jetty and the hut
static func _boardwalk(st2: SurfaceTool, glow: SurfaceTool) -> void:
	var nodes: Array = [
		Geo.LAKE_ROAD_END + Vector2(-3.0, 3.0),
		Geo.lake_point(float(Geo.LAKE_SIGN[0]) - 0.1, 7.0),
		Geo.lake_point(float(Geo.LAKE_JETTY[0]), 5.5),
		Geo.lake_point(float(Geo.LAKE_WARM[0]) + 0.05, 5.0),
	]
	var n := 0
	for i in nodes.size() - 1:
		var a: Vector2 = nodes[i]
		var b: Vector2 = nodes[i + 1]
		var dir := (b - a).normalized()
		var yaw := atan2(dir.x, dir.y)
		var steps := int(a.distance_to(b) / 0.62)
		for k in steps:
			var q := a.lerp(b, (float(k) + 0.5) / float(steps))
			if Geo.lake_sd(q.x, q.y) < 2.0:
				continue
			var col := B.PLANK if n % 3 != 0 else Color("#a87c50")
			Props.vc_box(st2, Vector3(1.5, 0.07, 0.48), Transform3D(Basis(Vector3.UP, yaw), _g(q, 0.035)), col)
			if n % 22 == 11:
				B._lantern_post(st2, glow, _g(q + Vector2(dir.y, -dir.x) * 1.1))
			n += 1


# ------------------------------------------------------------------ carved welcome sign
static func _sign(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool) -> void:
	var a: float = Geo.LAKE_SIGN[0]
	var q := Geo.lake_point(a, float(Geo.LAKE_SIGN[1]))
	# face the dirt road coming in from the north-east
	var to_road := (Geo.LAKE_ROAD_END + Vector2(10.0, -14.0) - q).normalized()
	var bas := Basis(Vector3.UP, _yaw_to(to_road))
	var p := _g(q)
	var xf := Transform3D(bas, p)
	for sx in [-1.75, 1.75]:
		Props.vc_box(st2, Vector3(0.24, 2.6, 0.24), xf * B._t(Vector3(sx, 1.3, 0)), B.LOG_B)
		Props.vc_box(st, Vector3(0.32, 0.12, 0.32), xf * B._t(Vector3(sx, 2.66, 0)), B.LOG_A)
	Props.vc_box(st2, Vector3(3.6, 1.1, 0.16), xf * B._t(Vector3(0, 1.85, 0)), Color("#9a6a42"))
	Props.vc_box(st2, Vector3(3.8, 0.12, 0.22), xf * B._t(Vector3(0, 2.44, 0)), B.LOG_B)
	Props.vc_box(st2, Vector3(3.8, 0.12, 0.22), xf * B._t(Vector3(0, 1.27, 0)), B.LOG_B)
	Props.vc_box(st, Vector3(3.9, 0.1, 0.34), xf * B._t(Vector3(0, 2.53, 0)), B.SNOW)
	# carved letters: dark burnt wood, a hair in front of the board, both sides
	for side in [1.0, -1.0]:
		var fx := xf * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(0, 0, 0.09 * side))
		B._text(v, fx * B._t(Vector3(0, 1.98, 0)), "Glimmerfrost Lake", 58, Color("#3a2416"), 90.0)
		B._text(v, fx * B._t(Vector3(0, 1.58, 0)), "skating  -  ice fishing  -  warming hut", 26, Color("#4a2e1c"), 50.0)
	# a lantern hanging from a bracket over the board, and a small warm pool of light on it at night
	Props.vc_box(st2, Vector3(0.08, 0.08, 0.7), xf * B._t(Vector3(0, 2.75, 0.3)), B.DARK)
	B._lantern(st2, glow, xf, Vector3(0, 2.45, 0.62), 0.1)
	MapBuilder._night_light(v, xf * Vector3(0, 2.3, 1.4), Color("#ffc98a"), 1.3, 6.0)
	# a little fir garland under the board
	for k in 9:
		Props.vc_box(st, Vector3(0.34, 0.16, 0.2), xf * B._t(Vector3(-1.6 + k * 0.4, 1.17, 0.06)), B.GREEN if k % 2 == 0 else Color("#2a6a44"))
