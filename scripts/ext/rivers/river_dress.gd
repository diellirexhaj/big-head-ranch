extends RefCounted
## Rivers seat: the dressing along the water - reeds, snow banks, a stone quay with railings and lamps in the
## city, and a couple of moored rowboats. Called from river_build.gd after the water and the bridges.
## Deterministic (fixed seeds) so every player sees the same river. Cheap: one MultiMesh per kind per
## 100 m block, colliders only on the quay railings (long boxes, with gaps to climb out) and the boats.

const REED := Color("#b39a62")
const REED_DARK := Color("#8a7444")
const CATTAIL := Color("#5b3a24")
const SNOW := Color("#eef3f8")
const QUAY := Color("#8c8178")        # mid warm grey stone deck
const QUAY_LIGHT := Color("#9a8e84")
const IRON := Color("#4a1a1c")   # same oxblood as the bridge steel
const HULL := Color("#7a5236")
const HULL_PAINT := Color("#2f5d73")
const PLANK := Color("#9b7650")
const ROPE := Color("#d8c9a3")

## Stone quays (city embankments): [from, to] on a river line; both banks get stone, a railing and lamps.
const QUAYS := [
	[Vector2(262, 279), Vector2(283, 279)],
]
## Moored rowboats: [centre on the water, yaw, side of the bank the jetty goes to (+1 = +z bank)]
const BOATS := [
	[Vector2(38, 284.2), 0.08, 1.0],
	[Vector2(108, 273.8), -0.06, -1.0],
]


static func dress(root: Node3D, holder: Node3D) -> void:
	var keep := _keepout(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 271828
	var stalks := {}
	var dark := {}
	var heads := {}
	var mounds := {}
	for w: Array in RiversExt.water():
		var wl: float = w[1]
		var pts: Array = w[2]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var d := (b - a).normalized()
			var n := Vector2(-d.y, d.x)
			var t := 8.0
			while t < a.distance_to(b) - 8.0:
				t += rng.randf_range(1.0, 2.0)
				var p := a + d * t
				if _near_bridge(p, d, n) or _on_quay(p):
					continue
				for s: float in [-1.0, 1.0]:
					# reeds: a clump at the water's edge, partly standing in the shallows
					if rng.randf() < 0.42:
						var q := p + n * s * (wl + rng.randf_range(-1.0, 0.45))
						if not _blocked(keep, q, 0.8):
							var cnt := rng.randi_range(6, 11)
							for k in cnt:
								var o := q + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
								var h := rng.randf_range(0.7, 1.45)
								var g := MapBuilder.height(o.x, o.y) - 0.05
								var bs := Basis.from_euler(Vector3(rng.randf_range(-0.14, 0.14), rng.randf() * TAU, rng.randf_range(-0.14, 0.14)))
								var up := bs * Vector3.UP
								_put(stalks if k % 3 != 0 else dark, o, Transform3D(bs * Basis.from_scale(Vector3(1, h, 1)), Vector3(o.x, g, o.y) + up * h * 0.5))
								if rng.randf() < 0.25:
									_put(heads, o, Transform3D(bs, Vector3(o.x, g, o.y) + up * (h - 0.12)))
					# snow banks: soft drifts on the bank top
					if rng.randf() < 0.3:
						var m := p + n * s * (wl + rng.randf_range(1.4, 3.6))
						if not _blocked(keep, m, 2.0):
							var sz := Vector3(rng.randf_range(2.0, 4.2), rng.randf_range(0.35, 0.7), rng.randf_range(1.2, 2.0))
							var yaw := atan2(d.y, d.x)
							_put(mounds, m, Transform3D(Basis(Vector3.UP, -yaw + rng.randf_range(-0.2, 0.2)) * Basis.from_scale(sz), Vector3(m.x, MapBuilder.height(m.x, m.y) - sz.y * 0.18, m.y)))
	var reed_mesh := BoxMesh.new()
	reed_mesh.size = Vector3(0.035, 1.0, 0.035)
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.075, 0.22, 0.075)
	var mound_mesh := SphereMesh.new()
	mound_mesh.radius = 0.5
	mound_mesh.height = 1.0
	mound_mesh.radial_segments = 10
	mound_mesh.rings = 5
	var holder2 := Node3D.new()
	holder2.name = "RiverDressing"
	holder.add_child(holder2)
	_emit(holder2, stalks, reed_mesh, Toon.mat(REED, 0.2), 140.0)
	_emit(holder2, dark, reed_mesh, Toon.mat(REED_DARK, 0.2), 140.0)
	_emit(holder2, heads, head_mesh, Toon.mat(CATTAIL, 0.3), 110.0)
	_emit(holder2, mounds, mound_mesh, Toon.mat(SNOW, 0.0), 220.0)
	for qy: Array in quays():
		_quay(holder2, keep, qy[0], qy[1])
	for bt: Array in BOATS:
		_boat(holder2, bt[0], float(bt[1]), float(bt[2]))


# ---------------------------------------------------------------- helpers
## Ground already taken (houses, fences, bridges, rock piles): footprints of every solid block near a river.
static func _keepout(root: Node3D) -> Array:
	var band: Array = []
	for r: Rect2 in RiversExt.flat_rects():
		band.append(r.grow(6.0))
	var out: Array = []
	for sb: Node in root.find_children("*", "StaticBody3D", true, false):
		var c := (sb as Node3D).global_position
		var near := false
		for r: Rect2 in band:
			if r.grow(30.0).has_point(Vector2(c.x, c.z)):
				near = true
				break
		if not near:
			continue
		var f := _foot(sb as StaticBody3D)
		if f.size.x <= 0.0 or f.size.x > 60.0 or f.size.y > 60.0:
			continue
		out.append(f)
	return out


static func _foot(n: StaticBody3D) -> Rect2:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for c in n.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var h := Vector3.ZERO
		if cs.shape is BoxShape3D:
			h = (cs.shape as BoxShape3D).size * 0.5
		elif cs.shape is CylinderShape3D:
			h = Vector3.ONE * (cs.shape as CylinderShape3D).radius
		elif cs.shape is CapsuleShape3D:
			h = Vector3.ONE * (cs.shape as CapsuleShape3D).radius
		else:
			continue
		var xf: Transform3D = n.global_transform * cs.transform
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var w := xf * Vector3(h.x * sx, 0.0, h.z * sz)
				mn = Vector2(minf(mn.x, w.x), minf(mn.y, w.z))
				mx = Vector2(maxf(mx.x, w.x), maxf(mx.y, w.z))
	return Rect2(mn, mx - mn) if mn.x < INF else Rect2()


static func _blocked(keep: Array, p: Vector2, r: float) -> bool:
	for k: Rect2 in keep:
		if k.grow(r).has_point(p):
			return true
	return false


static func _near_bridge(p: Vector2, d: Vector2, n: Vector2) -> bool:
	for c: Dictionary in RiversExt.crossings():
		var o := p - (c["pos"] as Vector2)
		if absf(o.dot(d)) < float(c["block"]) + 2.0 and absf(o.dot(n)) < 25.0:
			return true
	return false


## With the joined river (RiversExt.LINK) the water turns the corner at x 261, so the quay starts after it.
static func quays() -> Array:
	if RiversExt.CITY and RiversExt.LINK:
		return [[Vector2(271, 279), Vector2(283, 279)]]
	return QUAYS


static func _on_quay(p: Vector2) -> bool:
	for qy: Array in quays():
		var a: Vector2 = qy[0]
		var b: Vector2 = qy[1]
		if MapBuilder._seg_dist(p, a, b) < 14.0:
			return true
	return false


static func _put(bins: Dictionary, p: Vector2, xf: Transform3D) -> void:
	var key := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
	if not bins.has(key):
		bins[key] = []
	(bins[key] as Array).append(xf)


static func _emit(parent: Node3D, bins: Dictionary, mesh: Mesh, mat: Material, vis: float) -> void:
	for key: Vector2i in bins:
		var arr: Array = bins[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
		Props.set_vis_range(mmi, vis)


# ---------------------------------------------------------------- city quay
## Pitched stone lining on the bank slope (follows the ground, so feet and wheels never meet an edge), a
## granite kerb at the top, an iron railing with a gap every few metres (so anyone in the water can climb
## out), lamp posts and a string of lights between them.
static func _quay(parent: Node3D, keep: Array, a: Vector2, b: Vector2) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var length := a.distance_to(b)
	var wl := 3.0 + RiversExt.BANK
	var top := wl + 2.75          # where the bank slope meets the flat ground
	var st := Props.vc_begin()
	var lamps: Array = []
	var segs: Array = []
	var slope := atan2(RiversExt.DEPTH, RiversExt.GRID)
	for s: float in [-1.0, 1.0]:
		# stone slabs on the slope, one course per 1.5 m, alternating shades so it reads as masonry
		var t := 0.0
		var k := 0
		while t < length - 0.01:
			var piece := minf(1.5, length - t)
			var mid := a + d * (t + piece * 0.5)
			var off := (wl - 1.2 + top) * 0.5
			var c2 := mid + n * s * off
			var y := MapBuilder.height(c2.x, c2.y) + 0.04
			var bs := Basis(Vector3(d.x, 0, d.y), -s * slope) if absf(d.x) > 0.5 else Basis(Vector3(d.x, 0, d.y), s * slope)
			var w := top - (wl - 1.2) + 0.2
			var size := Vector3(piece - 0.04, 0.08, w) if absf(d.x) > 0.5 else Vector3(w, 0.08, piece - 0.04)
			Props.vc_box(st, size, Transform3D(bs, Vector3(c2.x, y, c2.y)), QUAY if k % 2 == 0 else QUAY.lerp(QUAY_LIGHT, 0.35))
			t += 1.5
			k += 1
		# darker base course where the stone meets the water
		var bc := (a + b) * 0.5 + n * s * (wl - 0.1)
		var bsz := Vector3(length, 0.3, 0.7) if absf(d.x) > 0.5 else Vector3(0.7, 0.3, length)
		Props.vc_box(st, bsz + Vector3(0, 0.9, 0), Transform3D(Basis(), Vector3(bc.x, RiversExt.WATER_Y - 0.35, bc.y)), Color("#3f3530"))
		# granite kerb along the top of the slope
		var kc := (a + b) * 0.5 + n * s * (top + 0.25)
		var ksz := Vector3(length, 0.22, 0.5) if absf(d.x) > 0.5 else Vector3(0.5, 0.22, length)
		Props.vc_box(st, ksz, Transform3D(Basis(), Vector3(kc.x, MapBuilder.height(kc.x, kc.y) + 0.09, kc.y)), Color("#6e655e"))
		# reeds in the shallows in front of the stone, and thin ice floes moored along the edge
		var frng := RandomNumberGenerator.new()
		frng.seed = 5150 + int(s * 10.0)
		for f in 3:
			var fp := a + d * frng.randf_range(2.0, length - 2.0) + n * s * (wl - frng.randf_range(1.2, 2.6))
			var fs := Vector3(frng.randf_range(1.4, 2.6), 0.08, frng.randf_range(0.9, 1.6))
			Props.vc_box(st, fs, Transform3D(Basis(Vector3.UP, frng.randf() * TAU), Vector3(fp.x, RiversExt.WATER_Y + 0.02, fp.y)), Color("#e8f2f8"))
		for f in 2:
			var rp := a + d * frng.randf_range(1.5, length - 1.5) + n * s * (wl - 0.7)
			for kk in 9:
				var o := rp + Vector2(frng.randf_range(-0.5, 0.5), frng.randf_range(-0.4, 0.4))
				var hgt := frng.randf_range(0.7, 1.3)
				var g := MapBuilder.height(o.x, o.y)
				var bs := Basis.from_euler(Vector3(frng.randf_range(-0.15, 0.15), frng.randf() * TAU, frng.randf_range(-0.15, 0.15)))
				Props.vc_box(st, Vector3(0.035, hgt, 0.035), Transform3D(bs, Vector3(o.x, g + hgt * 0.5, o.y)), REED if kk % 3 else REED_DARK)
		# railing: 6 m runs with a 1.6 m opening between them
		var r0 := 0.4
		while r0 < length - 1.0:
			var r1 := minf(r0 + 6.0, length - 0.4)
			var pa := a + d * r0 + n * s * (top + 0.25)
			var pb := a + d * r1 + n * s * (top + 0.25)
			if _blocked(keep, (pa + pb) * 0.5, 0.0):
				r0 = r1 + 1.6
				continue
			var ya := MapBuilder.height(pa.x, pa.y) + 0.2
			var yb := MapBuilder.height(pb.x, pb.y) + 0.2
			var A := Vector3(pa.x, ya, pa.y)
			var B := Vector3(pb.x, yb, pb.y)
			Props.vc_beam(st, A + Vector3(0, 0.95, 0), B + Vector3(0, 0.95, 0), 0.07, IRON)
			Props.vc_beam(st, A + Vector3(0, 0.5, 0), B + Vector3(0, 0.5, 0), 0.04, IRON)
			var np := maxi(2, int((r1 - r0) / 1.2) + 1)
			for j in np:
				var pp := A.lerp(B, float(j) / float(np - 1))
				Props.vc_beam(st, pp, pp + Vector3(0, 1.0, 0), 0.06 if j == 0 or j == np - 1 else 0.035, IRON)
			var cen := (A + B) * 0.5 + Vector3(0, 0.55, 0)
			var csz := Vector3(r1 - r0, 1.1, 0.2) if absf(d.x) > 0.5 else Vector3(0.2, 1.1, r1 - r0)
			Props.collider_box(csz, Transform3D(Basis(), cen), parent)
			r0 = r1 + 1.6
		# lamps every 12 m just behind the railing, lights strung between them
		var lt := 2.0
		var prev := Vector3.INF
		while lt < length:
			var lp := a + d * lt + n * s * (top + 1.1)
			if not _blocked(keep, lp, 0.4):
				var lv := Vector3(lp.x, 0, lp.y)
				lamps.append(lv)
				MapBuilder._night_light(parent, Vector3(lp.x, MapBuilder.height(lp.x, lp.y) + 3.2, lp.y), Color(1.0, 0.78, 0.5), 1.6, 11.0)
				var bulb := Vector3(lp.x, MapBuilder.height(lp.x, lp.y) + 3.45, lp.y)
				if prev != Vector3.INF:
					segs.append([prev, bulb])
				prev = bulb
			else:
				prev = Vector3.INF
			lt += 12.0
	Props.vc_commit(st, parent, 0.35, 260.0)
	if not lamps.is_empty():
		MapExpansion._lamps(parent, lamps)
		MapBuilder.string_lights(parent, segs, 0.6, 0.8, true)


# ---------------------------------------------------------------- rowboats
## A little wooden rowboat on the water, tied to a short plank jetty that reaches up the bank.
static func _boat(parent: Node3D, c: Vector2, yaw: float, side: float) -> void:
	var st := Props.vc_begin()
	var wy := RiversExt.WATER_Y
	var bs := Basis(Vector3.UP, yaw)
	var xf := Transform3D(bs, Vector3(c.x, wy - 0.12, c.y))
	var L := 3.4
	var W := 1.3
	# hull: flat bottom, two flared sides, a transom at the back, a pointed bow made of short planks
	Props.vc_box(st, Vector3(L - 0.6, 0.1, W - 0.35), xf * Transform3D(Basis(), Vector3(-0.15, 0.0, 0)), HULL)
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(L - 0.7, 0.5, 0.08), xf * Transform3D(Basis(Vector3(1, 0, 0), -s * 0.32), Vector3(-0.2, 0.25, s * (W * 0.5 - 0.12))), HULL_PAINT)
		Props.vc_box(st, Vector3(L - 0.6, 0.07, 0.12), xf * Transform3D(Basis(), Vector3(-0.2, 0.52, s * (W * 0.5 - 0.04))), PLANK)
		# bow planks closing to a point
		var p0 := Vector3(L * 0.5 - 0.55, 0.25, s * (W * 0.5 - 0.12))
		var p1 := Vector3(L * 0.5 + 0.2, 0.32, 0)
		Props.vc_beam(st, xf * p0, xf * p1, 0.42, HULL_PAINT)
		Props.vc_beam(st, xf * (p0 + Vector3(0, 0.27, 0.04 * s)), xf * (p1 + Vector3(0, 0.22, 0)), 0.08, PLANK)
	Props.vc_box(st, Vector3(0.08, 0.5, W - 0.1), xf * Transform3D(Basis(), Vector3(-L * 0.5 + 0.12, 0.27, 0)), HULL_PAINT)
	# two seats and a pair of oars resting across them
	for sx: float in [-0.7, 0.45]:
		Props.vc_box(st, Vector3(0.3, 0.06, W - 0.2), xf * Transform3D(Basis(), Vector3(sx, 0.38, 0)), PLANK)
	for s: float in [-1.0, 1.0]:
		Props.vc_beam(st, xf * Vector3(-1.2, 0.48, s * 0.25), xf * Vector3(1.0, 0.46, s * 0.4), 0.05, PLANK)
		Props.vc_box(st, Vector3(0.5, 0.03, 0.14), xf * Transform3D(Basis(), Vector3(1.15, 0.46, s * 0.42)), PLANK)
	# jetty: planks from the bank top down to beside the boat, on posts in the water
	var n := Vector3(0, 0, side)
	var j0 := Vector3(0.3, 0, side * (W * 0.5 + 0.2))
	var jl := 3.2
	var jc := Transform3D(bs, Vector3(c.x, wy + 0.42, c.y)) * Transform3D(Basis(), j0 + n * jl * 0.5)
	Props.vc_box(st, Vector3(1.2, 0.08, jl), jc, PLANK)
	for e: float in [-1.0, 1.0]:
		for f: float in [-0.5, 0.5]:
			var post := Transform3D(bs, Vector3(c.x, wy, c.y)) * Transform3D(Basis(), j0 + n * jl * (0.5 + f * 0.9) + Vector3(e * 0.55, 0.0, 0))
			Props.vc_box(st, Vector3(0.14, 1.4, 0.14), post, PLANK.darkened(0.25))
	# mooring rope from the bow to the jetty
	Props.vc_beam(st, xf * Vector3(L * 0.5 - 0.3, 0.55, 0), Transform3D(bs, Vector3(c.x, wy + 0.5, c.y)) * (j0 + n * 0.3 + Vector3(0.55, 0, 0)), 0.03, ROPE)
	Props.vc_commit(st, parent, 0.6, 200.0)
	Props.collider_box(Vector3(L, 0.7, W), xf * Transform3D(Basis(), Vector3(0, 0.3, 0)), parent)
