class_name RanchV2
extends RefCounted
## Layout V2 of the player's ranch (switch: RanchSpots.V2): the dense fir/pine belt that rings the clearing,
## the perimeter rail fence with the back gate and the woodland trail, the gravel parking pad, the four plot
## beds with paths between them, pen shelters, the orchard row, the tool shed, the porch roof over the camp bed,
## string lights. Every position comes from RanchSpots. Cheap: trees are MultiMeshes (MapDressing.scatter, a
## few per 180 m block), the timber is merged into a handful of vertex-colour meshes. Same on every PC.

const PINE := "res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb"
const TT := "res://assets/models/cartoon/tinytreats-homely-house/"
const CF := "res://assets/models/cartoon/kaykit-forest-nature/"
## Belt tree kinds: [model, base scale]. Kind index comes from RanchSpots.belt_trees().
const KINDS := [[PINE, 2.0], [PINE, 2.6], [PINE, 2.3], [TT + "tree_large.glb", 2.0], [CF + "Tree_Bare_2_B_Color1.glb", 1.35]]
const WOOD := Color("#7b5234")
const WOOD_DARK := Color("#5e3d27")
const SOIL := Color("#6f5644")


static func build(r: Node3D, house_box: AABB) -> void:
	# Ext.lap(...) only reads the clock for the "[yard]" report of where the build time went
	_belt(r)
	Ext.lap("ranch: tree belt")
	_perimeter(r)
	Ext.lap("ranch: fence and back gate")
	_ground(r)
	_timber(r, house_box)
	_orchard(r)
	Ext.lap("ranch: ground, timber, orchard")
	_lights(r)
	_pond(r)
	_yard(r)


# ---------------------------------------------------------------- the forest wall
static func _belt(r: Node3D) -> void:
	# one MultiMesh per model part for the whole belt (a handful of draw calls; the belt is one connected shape)
	var by_model: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = RanchSpots.BELT_SEED + 7
	for t in RanchSpots.belt_trees():
		var p: Vector2 = t[0]
		var k: int = t[2]
		if LandExt.ON and LandPlan.in_any(p):
			rng.randf()
			continue   # wild land: the land seat draws (and fells) these trees
		var path := String(KINDS[k][0])
		var s: float = float(KINDS[k][1]) * float(t[1])
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
		if not by_model.has(path):
			by_model[path] = []
		by_model[path].append(Transform3D(b, Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.1, p.y)))
	var n := 0
	for path in by_model:
		var xfs: Array = by_model[path]
		n += xfs.size()
		for part in MapDressing.parts(path, 1.0):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, (xfs[i] as Transform3D) * (part[1] as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "RanchBelt"
			mmi.multimesh = mm
			r.add_child(mmi)
	print("[ranch] tree belt: %d trees" % n)


# ---------------------------------------------------------------- perimeter fence, back gate, trail
static func _perimeter(r: Node3D) -> void:
	var a := RanchSpots.AREA
	var x0 := a.position.x
	var x1 := a.end.x
	var z0 := a.position.y
	var z1 := a.end.y
	var eh := RanchSpots.ENTRANCE_HALF
	var bh := RanchSpots.BACK_GATE_HALF
	var st := Props.vc_begin()
	# the land seat builds the fence and the back gate from the ranch outline (it moves out when land is claimed)
	var own_fence := not LandExt.ON
	if own_fence:
		MapBuilder._rail_fence(st, r, Vector2(x0, z0), Vector2(x1, z0))
		MapBuilder._rail_fence(st, r, Vector2(x0, z1), Vector2(x1, z1))
		MapBuilder._rail_fence(st, r, Vector2(x0, z0), Vector2(x0, -bh))
		MapBuilder._rail_fence(st, r, Vector2(x0, bh), Vector2(x0, z1))
		MapBuilder._rail_fence(st, r, Vector2(x1, z0), Vector2(x1, -eh))
		MapBuilder._rail_fence(st, r, Vector2(x1, eh), Vector2(x1, z1))
		# back gate: two posts, a cross bar and a little roof, open (the gate leaf stands swung back)
		for sz in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.32, 2.9, 0.32), Transform3D(Basis(), Vector3(x0, 1.45, sz * (bh + 0.1))), WOOD)
		Props.vc_box(st, Vector3(0.28, 0.28, bh * 2.0 + 1.0), Transform3D(Basis(), Vector3(x0, 2.75, 0)), WOOD_DARK)
		Props.vc_box(st, Vector3(1.1, 0.1, bh * 2.0 + 1.4), Transform3D(Basis(Vector3.FORWARD, 0.0), Vector3(x0, 3.0, 0)), Color("#eef2f7"))
		Props.vc_box(st, Vector3(2.0, 1.0, 0.1), Transform3D(Basis(Vector3.UP, 0.5), Vector3(x0 + 0.95, 0.75, bh + 0.75)), WOOD)
	# carved gate arch upgrade: a second, taller cross log and fat corner posts by the entrance
	# --- start seat --- in its own mesh "ArchUpgrade": the run-down start takes it away with the finished arch
	var ast := Props.vc_begin()
	var ax := RanchSpots.ARCH_X
	for sz in [-1.0, 1.0]:
		Props.vc_box(ast, Vector3(1.0, 1.0, 1.0), Transform3D(Basis(), Vector3(ax, 0.5, sz * 5.3)), Color("#8f939a"))
		Props.vc_box(ast, Vector3(0.45, 1.6, 0.45), Transform3D(Basis(), Vector3(ax, 7.1, sz * 5.3)), WOOD)
		Props.vc_box(ast, Vector3(0.6, 0.18, 0.6), Transform3D(Basis(), Vector3(ax, 7.95, sz * 5.3)), Color("#eef2f7"))
	Props.vc_box(ast, Vector3(0.5, 0.55, 13.4), Transform3D(Basis(), Vector3(ax, 7.55, 0)), WOOD_DARK)
	Props.vc_box(ast, Vector3(0.55, 0.14, 13.5), Transform3D(Basis(), Vector3(ax, 7.88, 0)), Color("#eef2f7"))
	for i in 9:
		var zz := -4.8 + i * 1.2
		Props.vc_box(ast, Vector3(0.14, 0.14, 0.7), Transform3D(Basis(Vector3.RIGHT, 0.6 if i % 2 else -0.6), Vector3(ax, 6.85, zz)), WOOD_DARK)
	Props.vc_commit(ast, r, 1.0, 700.0).name = "ArchUpgrade"
	Props.vc_commit(st, r, 1.0, 700.0)
	if own_fence:
		MapBuilder._sign(r, Vector3(x0 + 4.5, 0, -bh - 2.0), "Woodland trail", PI * 0.5, 0.8, 1.8)


# ---------------------------------------------------------------- gravel: paths, pad, plot beds
static func _ground(r: Node3D) -> void:
	# every path, the parking pad and the woodland trail in ONE flat vertex-colour mesh (1 draw call)
	var gst := Props.vc_begin()
	var edge := Color("#5f4d3c")      # packed earth: a slightly darker edge strip round a 2.6 m tread
	var gravel := Color("#7a6450")
	for pth in RanchSpots.PATHS:
		_strip(gst, pth, 3.2, 0.056, edge)
		_strip(gst, pth, 2.6, 0.07, gravel)
	for pth in RanchSpots.FIELD_PATHS:
		_strip(gst, pth, 1.7, 0.07, gravel.lightened(0.06))
	var pad := RanchSpots.PAD
	var pl := [Vector2(pad.get_center().x, pad.position.y), Vector2(pad.get_center().x, pad.end.y)]
	_strip(gst, pl, pad.size.x + 1.4, 0.054, edge, false)
	_strip(gst, pl, pad.size.x, 0.068, gravel, false)
	_strip(gst, RanchSpots.TRAIL, 2.6, 0.06, edge)
	_strip(gst, RanchSpots.TRAIL, 1.8, 0.075, Color("#8a7a66"))
	# trodden straw and mud inside the pens (not white snow)
	for pid in RanchSpots.PENS:
		var pr: Rect2 = (RanchSpots.PENS[pid] as Rect2).grow(-0.25)
		_strip(gst, [Vector2(pr.position.x, pr.get_center().y), Vector2(pr.end.x, pr.get_center().y)], pr.size.y, 0.05, Color("#9c8257"), false)
		_strip(gst, [Vector2(pr.position.x + 1.5, pr.position.y + 2.5), Vector2(pr.end.x - 2.0, pr.end.y - 2.0)], 2.6, 0.062, Color("#6e5a45"), false)
		_strip(gst, [Vector2(pr.end.x - 1.5, pr.position.y + 3.0), Vector2(pr.position.x + 3.0, pr.end.y - 1.5)], 1.8, 0.062, Color("#c2a46a"), false)
	# storage apron in front of the barn doors and a forecourt at the porch
	_strip(gst, [Vector2(-241, 23), Vector2(-241, 37)], 7.0, 0.064, gravel.lightened(0.05), false)
	_strip(gst, [Vector2(-238.5, -36.5), Vector2(-238.5, -27.5)], 5.5, 0.064, gravel.lightened(0.05), false)
	Props.vc_commit(gst, r, 0.0, 0.0, false)
	# soil beds of the field
	var st := Props.vc_begin()
	for b in RanchSpots.field_beds():
		var rc: Rect2 = b
		var c := rc.get_center()
		Props.vc_box(st, Vector3(rc.size.x, 0.06, rc.size.y), Transform3D(Basis(), Vector3(c.x, 0.035, c.y)), SOIL)
		# low plank edging round each bed
		for side in [[Vector2(rc.position.x, rc.position.y), Vector2(rc.end.x, rc.position.y)], [Vector2(rc.position.x, rc.end.y), Vector2(rc.end.x, rc.end.y)],
				[Vector2(rc.position.x, rc.position.y), Vector2(rc.position.x, rc.end.y)], [Vector2(rc.end.x, rc.position.y), Vector2(rc.end.x, rc.end.y)]]:
			Props.vc_beam(st, Vector3(side[0].x, 0.12, side[0].y), Vector3(side[1].x, 0.12, side[1].y), 0.16, WOOD)
	Props.vc_commit(st, r, 0.3, 260.0)


## Flat strip of width w along a polyline, lying y_off above the ground (segments overlap at the joints).
static func _strip(st: SurfaceTool, pth: Array, w: float, y_off: float, col: Color, caps: bool = true) -> void:
	for i in pth.size() - 1:
		var a: Vector2 = pth[i]
		var b: Vector2 = pth[i + 1]
		var d := (b - a).normalized()
		var steps := maxi(1, int(a.distance_to(b) / 3.0))
		for k in steps:
			var p0 := a.lerp(b, float(k) / float(steps)) - (d * w * 0.5 if k == 0 and caps else Vector2.ZERO)
			var p1 := a.lerp(b, float(k + 1) / float(steps)) + (d * w * 0.5 if k == steps - 1 and caps else Vector2.ZERO)
			var nrm := Vector2(-d.y, d.x) * w * 0.5
			var q := [p0 - nrm, p0 + nrm, p1 + nrm, p1 - nrm]
			var v: Array = []
			for c: Vector2 in q:
				v.append(Vector3(c.x, MapBuilder.height(c.x, c.y) + y_off, c.y))
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.add_vertex(v[idx])


# ---------------------------------------------------------------- timber: shelters, shed, porch roof, wheel stops
static func _timber(r: Node3D, house_box: AABB) -> void:
	var st := Props.vc_begin()
	var roof := Color("#8c3b32")
	# pen shelters: an open lean-to in the back corner of the cow pasture and of the pig pen
	# --- start seat --- (with the tractor shed below, in their own mesh "PenSheds": a run-down ranch has none)
	var sst := Props.vc_begin()
	var cow: Rect2 = RanchSpots.PENS.cow
	_lean_to(sst, Vector3(cow.position.x + 3.6, 0, cow.end.y - 1.8), 6.0, 3.0, roof)
	var pig: Rect2 = RanchSpots.PENS.pig
	_lean_to(sst, Vector3(pig.end.x - 2.6, 0, pig.end.y - 1.6), 4.2, 2.6, roof)
	# tool shed (door to the west, toward the plots) with a tool rack and a barrel
	var s := RanchSpots.SHED
	Props.vc_box(st, Vector3(3.6, 2.5, 4.0), Transform3D(Basis(), s + Vector3(0, 1.25, 0)), Color("#9a6a44"))
	for k in 6:
		Props.vc_box(st, Vector3(3.64, 0.06, 4.04), Transform3D(Basis(), s + Vector3(0, 0.35 + k * 0.4, 0)), Color("#85583a"))
	for sx in [-1.0, 1.0]:
		var rb := Basis(Vector3.FORWARD, sx * 0.55)
		Props.vc_box(st, Vector3(2.3, 0.14, 4.5), Transform3D(rb, s + Vector3(sx * 0.95, 3.0, 0)), roof)
	Props.vc_box(st, Vector3(0.08, 1.9, 1.3), Transform3D(Basis(), s + Vector3(-1.82, 0.95, 0)), WOOD_DARK)       # door
	Props.vc_box(st, Vector3(0.1, 0.12, 1.5), Transform3D(Basis(), s + Vector3(-1.85, 1.95, 0)), Color("#eef2f7"))
	for k in 3:   # rakes / shovels leaning by the door
		Props.vc_beam(st, s + Vector3(-1.95, 0.0, 1.1 + k * 0.25), s + Vector3(-1.85, 1.6, 1.0 + k * 0.25), 0.05, WOOD)
	Props.collider_box(Vector3(3.6, 2.5, 4.0), Transform3D(Basis(), s + Vector3(0, 1.25, 0)), r)
	# porch roof over the camp bed deck (the house front comes from the real house model)
	var bed := RanchSpots.BED
	var front := house_box.end.x if house_box.size.x > 0.1 else bed.x - 3.0
	var px := bed.x + 2.6
	var pst := Props.vc_begin()   # --- start seat --- its own mesh "PorchRoof" (the run-down start takes it away)
	for pz in [-1.75, 1.75]:
		Props.vc_box(pst, Vector3(0.2, 2.75, 0.2), Transform3D(Basis(), Vector3(px, 1.37, bed.z + pz)), Color("#efe6d6"))
	var depth := px - front + 0.5
	Props.vc_box(pst, Vector3(depth, 0.14, 4.2), Transform3D(Basis(Vector3.FORWARD, -0.12), Vector3((front + px) * 0.5 + 0.2, 2.95, bed.z)), roof)
	Props.vc_box(pst, Vector3(0.16, 0.16, 3.7), Transform3D(Basis(), Vector3(px, 2.72, bed.z)), Color("#efe6d6"))
	Props.vc_commit(pst, r, 1.0, 320.0).name = "PorchRoof"
	# low fence round the plot block, open where the field paths go in (visual only, players can step over it)
	var beds: Array = RanchSpots.field_beds()
	var fb: Rect2 = beds[0]
	for b in beds:
		fb = fb.merge(b)
	fb = fb.grow(1.3)
	var mx := (RanchSpots.FIELD_PATHS[0][0] as Vector2).x
	var mz := (RanchSpots.FIELD_PATHS[1][0] as Vector2).y
	for seg in [[Vector2(fb.position.x, fb.position.y), Vector2(mx - 1.2, fb.position.y)], [Vector2(mx + 1.2, fb.position.y), Vector2(fb.end.x, fb.position.y)],
			[Vector2(fb.position.x, fb.end.y), Vector2(mx - 1.2, fb.end.y)], [Vector2(mx + 1.2, fb.end.y), Vector2(fb.end.x, fb.end.y)],
			[Vector2(fb.position.x, fb.position.y), Vector2(fb.position.x, mz - 1.2)], [Vector2(fb.position.x, mz + 1.2), Vector2(fb.position.x, fb.end.y)],
			[Vector2(fb.end.x, fb.position.y), Vector2(fb.end.x, mz - 1.2)], [Vector2(fb.end.x, mz + 1.2), Vector2(fb.end.x, fb.end.y)]]:
		var a2: Vector2 = seg[0]
		var b2: Vector2 = seg[1]
		var posts := maxi(1, int(a2.distance_to(b2) / 2.0))
		for k in posts + 1:
			var q := a2.lerp(b2, float(k) / float(posts))
			Props.vc_box(st, Vector3(0.14, 0.75, 0.14), Transform3D(Basis(), Vector3(q.x, 0.37, q.y)), WOOD_DARK)
		Props.vc_beam(st, Vector3(a2.x, 0.6, a2.y), Vector3(b2.x, 0.6, b2.y), 0.09, WOOD)
	# post-and-rail fences along the back-gate path (with colliders: nothing crosses there)
	for sz in [-2.6, 2.6]:
		MapBuilder._rail_fence(st, r, Vector2(-241.0, sz), Vector2(-266.0, sz))
	# tractor shed: an open timber roof over the two south bays of the parking pad
	var pad0 := RanchSpots.PAD
	for zz in [42.0, 49.0, 56.0]:
		for xx in [pad0.position.x - 0.2, pad0.end.x + 0.2]:
			Props.vc_box(sst, Vector3(0.3, 4.4, 0.3), Transform3D(Basis(), Vector3(xx, 2.2, zz)), WOOD)
	Props.vc_box(sst, Vector3(pad0.size.x + 1.6, 0.18, 15.6), Transform3D(Basis(Vector3.FORWARD, 0.08), Vector3(pad0.get_center().x, 4.55, 49.0)), roof)
	Props.vc_box(sst, Vector3(pad0.size.x + 0.6, 0.25, 0.25), Transform3D(Basis(), Vector3(pad0.get_center().x, 4.3, 42.0)), WOOD_DARK)
	Props.vc_box(sst, Vector3(pad0.size.x + 0.6, 1.4, 0.12), Transform3D(Basis(), Vector3(pad0.get_center().x, 3.6, 56.2)), WOOD_DARK)   # back wall
	Props.vc_commit(sst, r, 1.0, 320.0).name = "PenSheds"
	# log wheel stops along the back of the parking pad
	var pad := RanchSpots.PAD
	for i in RanchSpots.PARKING.size():
		var pk: Vector3 = RanchSpots.parking(i)[0]
		Props.vc_box(st, Vector3(0.3, 0.25, 2.0), Transform3D(Basis(), Vector3(pad.position.x + 0.4, 0.12, pk.z)), WOOD_DARK)
	Props.vc_commit(st, r, 1.0, 320.0)


static func _lean_to(st: SurfaceTool, c: Vector3, w: float, d: float, roof: Color) -> void:
	for sx in [-0.5, 0.5]:
		Props.vc_box(st, Vector3(0.18, 2.3, 0.18), Transform3D(Basis(), c + Vector3(sx * (w - 0.3), 1.15, -d * 0.5 + 0.15)), WOOD)
		Props.vc_box(st, Vector3(0.18, 1.7, 0.18), Transform3D(Basis(), c + Vector3(sx * (w - 0.3), 0.85, d * 0.5 - 0.15)), WOOD)
	Props.vc_box(st, Vector3(w + 0.3, 0.12, d + 0.5), Transform3D(Basis(Vector3.RIGHT, -0.2), c + Vector3(0, 2.05, 0)), roof)
	Props.vc_box(st, Vector3(w - 0.3, 1.1, 0.08), Transform3D(Basis(), c + Vector3(0, 0.55, d * 0.5 - 0.1)), WOOD_DARK)   # back wall
	Props.vc_box(st, Vector3(w - 0.6, 0.3, d * 0.6), Transform3D(Basis(), c + Vector3(0, 0.15, 0.1)), Color("#d9b85c"))   # straw bed


# ---------------------------------------------------------------- orchard row
static func _orchard(r: Node3D) -> void:
	var xf: Array = []
	var i := 0
	for p: Vector2 in RanchSpots.ORCHARD:
		xf.append(Transform3D(Basis(Vector3.UP, i * 1.3).scaled(Vector3.ONE * (1.5 + 0.2 * (i % 2))), Vector3(p.x, 0, p.y)))
		i += 1
	MapDressing.scatter(r, TT + "tree.glb", xf, 1.0, true, 400.0)
	MapBuilder._sign(r, RanchSpots.SHED + Vector3(-2.6, 0, -2.4), "Tool shed", PI * 0.5, 0.8, 1.6)


# ---------------------------------------------------------------- yard: bench ring round the tree, props along walls
static func _yard(r: Node3D) -> void:
	var st := Props.vc_begin()
	var yc := RanchSpots.YARD_C
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		var p := yc + Vector2(cos(a), sin(a)) * 6.2
		var b := Basis(Vector3.UP, -a + PI * 0.5)
		var o := Vector3(p.x, 0, p.y)
		Props.vc_box(st, Vector3(1.9, 0.09, 0.5), Transform3D(b, o + Vector3(0, 0.47, 0)), WOOD)
		Props.vc_box(st, Vector3(1.9, 0.42, 0.08), Transform3D(b, o + b * Vector3(0, 0.78, 0.25)), WOOD_DARK)
		for sx in [-0.8, 0.8]:
			Props.vc_box(st, Vector3(0.1, 0.45, 0.45), Transform3D(b, o + b * Vector3(sx, 0.22, 0)), Color("#3b3b3b"))
	# a tool rack against the shed and a water trough by the well
	var s := RanchSpots.SHED
	Props.vc_box(st, Vector3(0.15, 1.6, 2.4), Transform3D(Basis(), s + Vector3(-1.95, 0.8, -1.0)), WOOD_DARK)
	Props.vc_box(st, Vector3(0.9, 0.5, 2.2), Transform3D(Basis(), RanchSpots.WELL + Vector3(2.4, 0.25, 0)), Color("#7b5234"))
	Props.vc_box(st, Vector3(0.75, 0.06, 2.05), Transform3D(Basis(), RanchSpots.WELL + Vector3(2.4, 0.48, 0)), Color("#bfe3f2"))
	Props.vc_commit(st, r, 1.0, 220.0)
	var CF := "res://assets/models/cartoon/"
	var props := [
		[CF + "kaykit-medieval-hexagon/barrel.glb", -199.0, -33.5, 0.3, 5.0],
		[CF + "kaykit-medieval-hexagon/crate_A_big.glb", -196.5, -40.8, 0.1, 5.0],
		[CF + "kaykit-medieval-hexagon/crate_open.glb", -172.6, -16.0, 0.5, 5.0],
		[CF + "quaternius-extras/market_cart.glb", -246.5, 19.0, 1.2, 2.1],
	]
	for pr in props:
		var m := Props.load_model(String(pr[0]), float(pr[4]), 0.6)
		if m == null:
			continue
		r.add_child(m)
		m.position = Vector3(pr[1], 0, pr[2])
		m.rotation.y = pr[3]
		Props.set_vis_range(m, 180.0)
	var hay: Array = []
	for hp in [Vector3(-221.0, 0, 37.6), Vector3(-222.6, 0, 37.8), Vector3(-200.6, 0, 20.5)]:
		hay.append(Transform3D(Basis(Vector3.UP, hp.x * 0.3).scaled(Vector3.ONE * 1.2), hp))
	MapDressing.scatter(r, "res://assets/models/props/hay_bale.glb", hay, 1.0, true, 220.0)


# ---------------------------------------------------------------- little frozen pond with a jetty
static func _pond(r: Node3D) -> void:
	var c := RanchSpots.POND
	var rad := RanchSpots.POND_R
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rad
	cm.bottom_radius = rad
	cm.height = 0.14
	cm.radial_segments = 28
	mi.mesh = cm
	mi.material_override = Toon.ice_mat(Vector4(c.x, c.z, rad, 2.0))
	mi.position = Vector3(c.x, 0.02, c.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(mi)
	var st := Props.vc_begin()
	# stone rim and reeds
	for i in 26:
		var a := float(i) / 26.0 * TAU
		var p := Vector2(c.x, c.z) + Vector2(cos(a), sin(a)) * (rad + 0.35)
		Props.vc_box(st, Vector3(0.9, 0.3, 0.6), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(p.x, 0.12, p.y)), Color("#8f939a") if i % 3 else Color("#a3a6ab"))
	for i in 9:
		var a := 2.2 + i * 0.16
		var p := Vector2(c.x, c.z) + Vector2(cos(a), sin(a)) * (rad - 0.4)
		Props.vc_box(st, Vector3(0.06, 0.9 + (i % 3) * 0.2, 0.06), Transform3D(Basis(Vector3.RIGHT, 0.12 * (i % 2)), Vector3(p.x, 0.5, p.y)), Color("#b8a46c"))
	# jetty from the west bank out over the ice
	var j0 := Vector2(c.x - rad - 2.2, c.z)
	var j1 := Vector2(c.x - 0.8, c.z)
	var n := int(j0.distance_to(j1) / 0.45)
	for k in n:
		var q := j0.lerp(j1, (float(k) + 0.5) / float(n))
		Props.vc_box(st, Vector3(0.4, 0.08, 1.7), Transform3D(Basis(), Vector3(q.x, 0.42, q.y)), WOOD if k % 2 else WOOD.lightened(0.08))
	for k in 3:
		var q := j0.lerp(j1, float(k) / 2.0)
		for sz in [-0.75, 0.75]:
			Props.vc_box(st, Vector3(0.16, 0.9, 0.16), Transform3D(Basis(), Vector3(q.x, 0.2, q.y + sz)), WOOD_DARK)
	Props.vc_commit(st, r, 0.6, 260.0)
	Props.collider_box(Vector3(j0.distance_to(j1), 0.4, 1.7), Transform3D(Basis(), Vector3((j0.x + j1.x) * 0.5, 0.26, c.z)), r)
	MapBuilder._sign(r, Vector3(c.x - rad - 2.6, 0, c.z + 2.0), "Skating pond", PI * 0.5, 0.8, 1.6)


# ---------------------------------------------------------------- string lights on poles
static func _lights(r: Node3D) -> void:
	var st := Props.vc_begin()
	var poles: Array = []
	# along the pen fronts: from the barn path to the parking lane
	for x in [-238.0, -225.0, -218.5, -206.0, -198.0]:
		poles.append(Vector3(x, 0, 18.3))
	for p: Vector3 in poles:
		Props.vc_box(st, Vector3(0.18, 3.2, 0.18), Transform3D(Basis(), p + Vector3(0, 1.6, 0)), WOOD_DARK)
	Props.vc_commit(st, r, 1.0, 260.0)
	var segs: Array = []
	for i in poles.size() - 1:
		segs.append([poles[i] + Vector3(0, 3.1, 0), poles[i + 1] + Vector3(0, 3.1, 0)])
	# over the drive from the arch to the yard, both sides
	for sz in [-6.4, 6.4]:
		segs.append([Vector3(RanchSpots.ARCH_X - 0.4, 5.6, sz * 0.82), Vector3(-189.0, 2.7, sz)])
	segs.append([Vector3(-189.0, 2.7, -6.4), Vector3(-207.0, 2.7, -6.4)])
	segs.append([Vector3(-194.0, 2.7, 6.4), Vector3(-207.0, 2.7, 6.4)])
	MapBuilder.string_lights(r, segs, 0.35, 0.75)
	MapBuilder._night_light(r, Vector3(-218.0, 3.2, 17.0), Color(1.0, 0.78, 0.5), 1.0, 12.0)
	MapBuilder._night_light(r, RanchSpots.SHED + Vector3(-2.4, 2.6, 0), Color(1.0, 0.76, 0.46), 0.8, 8.0)
