extends RefCounted
## Rivers seat: builds the water, the bridges and the river dressing. Called from RiversExt.build().
## Everything is deterministic (fixed numbers and fixed seeds) so every player sees the same river.

## The graphics seat's shared river water (ice shelves at the banks, drifting foam, sky reflection).
const WATER_SHADER := "res://scripts/ext/rivers/toon_water.gdshader"
const Dress := preload("res://scripts/ext/rivers/river_dress.gd")
const TOP := 0.10          # pavement top over the old ground (the road surface is at 0.085)
const BOTTOM := -2.4       # the bridge block reaches below the river bed
const RAMP := 1.8          # length of the little ramp at each end of a pavement
const STONE := Color("#a9825a")          # warm mid sandstone (reads against the snow)
const STONE_LIGHT := Color("#c4a076")    # caps, ring stones
const STONE_DARK := Color("#3f3530")     # charcoal-brown granite base course
const ARCH_DARK := Color("#0e1620")
const WOOD := Color("#7a5236")
const WOOD_DARK := Color("#56392a")
const BARN_RED := Color("#9c3b33")
const TRIM := Color("#efe6d2")
const ROOF := Color("#4d4038")
const STEEL := Color("#4a1a1c")          # ALL steelwork: deep oxblood red
const WARM := Color(1.0, 0.78, 0.5)

static var _water_mats: Dictionary = {}   # one shared water material per river width


static func build(root: Node3D) -> void:
	_clear_bed(root)
	var holder := Node3D.new()
	holder.name = "Rivers"
	root.add_child(holder)
	_water(holder)
	for c: Dictionary in RiversExt.crossings():
		_bridge(holder, c)
	_heads(holder)
	Dress.dress(root, holder)


# ---------------------------------------------------------------- nothing stands in a river
## True when any part of this patch of ground is river water or the strip right at the water's edge.
static func wet(r: Rect2) -> bool:
	for i in 5:
		for j in 5:
			if RiversExt.height_offset(r.position.x + r.size.x * i * 0.25, r.position.y + r.size.y * j * 0.25) < -0.15:
				return true
	return false


## Ground footprint of a scenery node (model or solid block). Empty when it has none.
static func _foot(n: Node) -> Rect2:
	if n is StaticBody3D:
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
			else:
				continue
			var xf: Transform3D = (n as Node3D).transform * cs.transform
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var w := xf * Vector3(h.x * sx, 0.0, h.z * sz)
					mn = Vector2(minf(mn.x, w.x), minf(mn.y, w.z))
					mx = Vector2(maxf(mx.x, w.x), maxf(mx.y, w.z))
		return Rect2(mn, mx - mn) if mn.x < INF else Rect2()
	if n is Node3D:
		var ab := MapBuilder._world_aabb(n as Node3D)
		return Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)
	return Rect2()


## The house placer runs before the rivers and does not know them, so now and then it drops a house,
## a yard tree or a snowman into a river bed. Those are cleared away here (the thing itself, its solid
## block and whatever was attached to it), so the water is always open and nobody gets walled in.
static func _clear_bed(root: Node3D) -> void:
	var dense := root.get_node_or_null("Dressing/Dense")
	if dense == null:
		dense = root.find_child("Dense", true, false)
	if dense == null:
		return
	var kids := dense.get_children()
	var out: Array = []
	var rects: Array = []
	var trees := 0
	for ch: Node in kids:
		if ch is MultiMeshInstance3D:
			var mm := (ch as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			for i in mm.instance_count:
				var t := mm.get_instance_transform(i)
				if wet(Rect2(t.origin.x - 1.2, t.origin.z - 1.2, 2.4, 2.4)):
					mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), t.origin + Vector3.DOWN * 60.0))
					trees += 1
			continue
		var r := _foot(ch)
		if r.size.x > 0.0 and r.size.x < 40.0 and r.size.y < 40.0 and wet(r):
			out.append(ch)
			rects.append(r.grow(1.0))
	for ch: Node in kids:
		if ch is MultiMeshInstance3D or out.has(ch):
			continue
		var r := _foot(ch)
		if r.size.x <= 0.0 or r.size.x > 40.0 or r.size.y > 40.0:
			continue
		for big: Rect2 in rects:
			if big.has_point(r.get_center()):
				out.append(ch)
				break
	for ch: Node in out:
		if not (ch is StaticBody3D):
			var fr := _foot(ch)
			print("[rivers] cleared out of a river: %s at x %.0f..%.0f z %.0f..%.0f" % [ch.name, fr.position.x, fr.end.x, fr.position.y, fr.end.y])
		ch.free()
	if out.size() + trees > 0:
		print("[rivers] cleared %d scenery pieces and %d yard trees that stood in a river" % [out.size(), trees])


# ---------------------------------------------------------------- helpers
static func _b(st: SurfaceTool, xf: Transform3D, centre: Vector3, size: Vector3, col: Color) -> void:
	Props.vc_box(st, size, xf * Transform3D(Basis(), centre), col)


## One triangle that faces `outward` whatever order the corners come in.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(outward)
		st.add_vertex(p)


# ---------------------------------------------------------------- water
static func _water_mat(width: float) -> Material:
	var key := roundi(width * 100.0)
	if _water_mats.has(key):
		return _water_mats[key]
	var m: Material
	if ResourceLoader.exists(WATER_SHADER):
		var sm := ShaderMaterial.new()
		sm.shader = load(WATER_SHADER)
		sm.set_shader_parameter("specular_strength", 0.3)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("uv_river", true)
		sm.set_shader_parameter("width_m", width)
		m = sm
	else:
		m = Toon.mat(Color("#14465f"), 0.0)
	_water_mats[key] = m
	return m


## One flat sheet per river piece, corners mitred so no two sheets overlap. UV.x runs bank to bank (0..1 at
## the two waterlines), UV.y is metres along the flow - that is what the water shader asks for.
static func _water(holder: Node3D) -> void:
	var count := 0
	for w: Array in RiversExt.water():
		var half: float = w[0]
		var wl: float = w[1]
		var pts: Array = w[2]
		var left: Array = []
		var right: Array = []
		var dist: Array = []
		var run := 0.0
		for i in pts.size():
			var p: Vector2 = pts[i]
			var d_in: Vector2 = (p - (pts[i - 1] as Vector2)).normalized() if i > 0 else ((pts[1] as Vector2) - p).normalized()
			var d_out: Vector2 = ((pts[i + 1] as Vector2) - p).normalized() if i < pts.size() - 1 else d_in
			var n_in := Vector2(-d_in.y, d_in.x)
			var n_out := Vector2(-d_out.y, d_out.x)
			var m := (n_in + n_out).normalized()
			var k := half / maxf(0.3, m.dot(n_in))
			if i > 0:
				run += p.distance_to(pts[i - 1])
			left.append(p - m * k)
			right.append(p + m * k)
			dist.append(run)
		var u0 := (wl - half) / (2.0 * wl)
		var u1 := (wl + half) / (2.0 * wl)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in pts.size() - 1:
			var corners: Array = [
				[left[i], Vector2(u0, dist[i])], [right[i], Vector2(u1, dist[i])],
				[right[i + 1], Vector2(u1, dist[i + 1])], [left[i + 1], Vector2(u0, dist[i + 1])],
			]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				var p2: Vector2 = corners[idx][0]
				st.set_normal(Vector3.UP)
				st.set_uv(corners[idx][1])
				st.add_vertex(Vector3(p2.x, RiversExt.WATER_Y, p2.y))
		var mi := MeshInstance3D.new()
		mi.name = "RiverWater%d" % count
		count += 1
		mi.mesh = st.commit()
		mi.material_override = _water_mat(wl * 2.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)


# ---------------------------------------------------------------- bridges
static func _bridge(holder: Node3D, c: Dictionary) -> void:
	var pos: Vector2 = c["pos"]
	var rv: Vector2 = c["river"]
	var hw: float = c["hw"]
	var f: float = c["block"]          # half-width of the block along the river
	var foot: float = c["foot"]
	var style: String = c["style"]
	var l := foot + (3.0 if style == "grand" else 1.0)   # half-length along the road
	var x_axis := Vector3(rv.x, 0, rv.y)
	var z_axis := x_axis.cross(Vector3.UP)
	var y0 := MapBuilder.height(pos.x, pos.y)
	var xf := Transform3D(Basis(x_axis, Vector3.UP, z_axis), Vector3(pos.x, y0, pos.y))
	var node := Node3D.new()
	node.name = "Bridge_" + String(c["name"]).replace(" ", "")
	holder.add_child(node)
	var wall := STONE if style != "wood" else WOOD_DARK
	var cap := STONE_LIGHT if style != "wood" else WOOD
	var st := Props.vc_begin()
	var wl := foot - RiversExt.GRID + RiversExt.BANK      # waterline, metres from the river centre
	for s: float in [-1.0, 1.0]:
		# pavement block from the road edge out to the face that stands in the water
		var w := f - hw
		var slab_c := Vector3(s * (hw + w * 0.5), (TOP + BOTTOM) * 0.5, 0)
		_b(st, xf, slab_c, Vector3(w, TOP - BOTTOM, l * 2.0), STONE)
		Props.collider_box(Vector3(w, TOP - BOTTOM, l * 2.0), xf * Transform3D(Basis(), slab_c), node, "asphalt")
		# a gentle ramp at both ends, so feet, hooves and wheels never meet a kerb edge
		for e: float in [-1.0, 1.0]:
			var ramp := xf * Transform3D(Basis(Vector3(1, 0, 0), e * atan2(TOP + 0.03, RAMP)), Vector3(s * (hw + w * 0.5), TOP * 0.5 - 0.075, e * (l + RAMP * 0.5 - 0.02)))
			Props.vc_box(st, Vector3(w, 0.12, RAMP), ramp, STONE)
			Props.collider_box(Vector3(w, 0.12, RAMP), ramp, node, "asphalt")
		# kerb line between road and pavement
		_b(st, xf, Vector3(s * (hw + 0.14), TOP + 0.02, 0), Vector3(0.28, 0.06, l * 2.0), STONE_LIGHT)
		# parapet wall + cap stone
		_b(st, xf, Vector3(s * (f - 0.3), TOP + 0.45, 0), Vector3(0.5, 0.9, l * 2.0), wall)
		_b(st, xf, Vector3(s * (f - 0.3), TOP + 0.96, 0), Vector3(0.68, 0.12, l * 2.0 + 0.1), cap)
		Props.collider_box(Vector3(0.5, 1.7, l * 2.0), xf * Transform3D(Basis(), Vector3(s * (f - 0.3), TOP + 0.85, 0)), node)
		# a string course under the parapet and end piers
		_b(st, xf, Vector3(s * (f + 0.02), TOP - 0.1, 0), Vector3(0.16, 0.16, l * 2.0), STONE_LIGHT)
		for e: float in [-1.0, 1.0]:
			_b(st, xf, Vector3(s * (f - 0.3), TOP + 0.65, e * (l - 0.45)), Vector3(0.9, 1.3, 0.9), wall)
			_b(st, xf, Vector3(s * (f - 0.3), TOP + 1.37, e * (l - 0.45)), Vector3(1.06, 0.14, 1.06), cap)
		_arches(st, xf, s, f, wl)
	Props.vc_commit(st, node, 1.0, 420.0)
	match style:
		"wood":
			_covered(node, xf, hw, l)
		"grand":
			_grand(node, xf, hw, f, l)
		_:
			_lamps(node, xf, f, l)
	# name plates on both approaches, on the right-hand pavement
	var yaw := atan2(z_axis.x, z_axis.z)
	for e: float in [-1.0, 1.0]:
		var sp := xf * Vector3(-e * (hw + 2.3), TOP, e * (l + 2.5))
		MapBuilder._sign(node, sp, String(c["name"]), yaw if e > 0.0 else yaw + PI, 0.8, 1.9)
	_plaques(node, xf, String(c["name"]), f, l, style)


## The bridge's name carved into a stone tablet set in the inside of each parapet, near both ends.
static func _plaques(node: Node3D, xf: Transform3D, title: String, f: float, l: float, style: String) -> void:
	if style == "wood":
		return
	var st := Props.vc_begin()
	var w := clampf(title.length() * 0.17 + 0.5, 1.6, 3.2)
	for s: float in [-1.0, 1.0]:
		for z: float in ([0.0] if style == "grand" else [-(l - 2.4), l - 2.4]):
			var at := Vector3(s * (f - 0.6), TOP + 0.55, z)
			_b(st, xf, at, Vector3(0.06, 0.5, w), STONE_LIGHT)
			_b(st, xf, at + Vector3(s * 0.01, 0, 0), Vector3(0.05, 0.56, w + 0.08), STONE_DARK)
			var lbl := Label3D.new()
			lbl.text = title.to_upper()
			lbl.font_size = 48
			lbl.pixel_size = 0.0042
			lbl.outline_size = 0
			lbl.modulate = Color("#3b3733")
			lbl.shaded = true
			lbl.double_sided = false
			if ResourceLoader.exists(MapBuilder.SIGN_FONT):
				lbl.font = load(MapBuilder.SIGN_FONT)
			var face := xf.basis * Vector3(-s, 0, 0)
			lbl.transform = Transform3D(Basis.looking_at(-face, Vector3.UP), xf * (at + Vector3(-s * 0.045, 0, 0)))
			lbl.visibility_range_end = 60.0
			node.add_child(lbl)
	Props.vc_commit(st, node, 0.0, 120.0, false)


## Low stone arches on the face of the block: dark openings where the water goes "through".
static func _arches(st: SurfaceTool, xf: Transform3D, s: float, f: float, wl: float) -> void:
	var span := wl * 2.0 - 0.5
	var n := maxi(1, roundi(span / 2.3))
	var pier := 0.55
	var aw := (span - float(n - 1) * pier) / float(n)
	var rise := 0.28
	var out := xf.basis * Vector3(s, 0, 0)
	var wy := RiversExt.WATER_Y
	for i in n:
		var zc := -span * 0.5 + aw * 0.5 + float(i) * (aw + pier)
		for layer in 2:
			# layer 0 = pale ring stones, layer 1 = the dark opening
			var grow := 0.13 if layer == 0 else 0.0
			var col := STONE_LIGHT if layer == 0 else ARCH_DARK
			var x := s * (f + 0.012 + 0.012 * float(layer))
			var centre := xf * Vector3(x, wy - 0.3, zc)
			var prev := xf * Vector3(x, wy - 0.3, zc + aw * 0.5 + grow)
			for k in 13:
				var ang := PI * float(k) / 12.0
				var p := xf * Vector3(x, wy + sin(ang) * (rise + grow), zc + cos(ang) * (aw * 0.5 + grow))
				_tri(st, centre, prev, p, out, col)
				prev = p
			_tri(st, centre, prev, xf * Vector3(x, wy - 0.3, zc - aw * 0.5 - grow), out, col)
		# cutwater: the pointed foot of each pier
		if i < n - 1:
			var pz := zc + aw * 0.5 + pier * 0.5
			_b(st, xf, Vector3(s * (f + 0.22), wy - 0.25, pz), Vector3(0.44, 0.9, pier), STONE_DARK)
			_b(st, xf, Vector3(s * (f + 0.22), wy + 0.23, pz), Vector3(0.5, 0.08, pier + 0.08), STONE_LIGHT)


## Four lamp posts with a garland of lights along each pavement.
static func _lamps(node: Node3D, xf: Transform3D, f: float, l: float) -> void:
	var segs: Array = []
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			MapBuilder._lamp(node, xf * Vector3(s * (f - 1.15), TOP, e * (l - 1.2)), WARM)
		segs.append([xf * Vector3(s * (f - 1.15), 3.25, -(l - 1.2)), xf * Vector3(s * (f - 1.15), 3.25, l - 1.2)])
		MapBuilder._night_light(node, xf * Vector3(s * (f - 1.6), 3.2, 0), WARM, 1.5, 13.0)
	MapBuilder.string_lights(node, segs, 0.7, 0.8, true)


## Covered wooden bridge (dirt roads): red plank walls, timber posts, a snowy gable roof, a lantern inside.
static func _covered(node: Node3D, xf: Transform3D, hw: float, l: float) -> void:
	var st := Props.vc_begin()
	var wx := hw + 1.0           # wall line, a metre outside the road edge
	var eave := 4.5
	var ridge := 6.5
	var len := l * 2.0 - 0.6
	for s: float in [-1.0, 1.0]:
		var z := -len * 0.5
		while z <= len * 0.5 + 0.01:
			_b(st, xf, Vector3(s * wx, TOP + eave * 0.5, z), Vector3(0.3, eave, 0.3), WOOD_DARK)
			z += len / 6.0
		_b(st, xf, Vector3(s * wx, TOP + 0.7, 0), Vector3(0.16, 1.4, len), BARN_RED)
		_b(st, xf, Vector3(s * wx, TOP + 1.44, 0), Vector3(0.24, 0.1, len), TRIM)
		_b(st, xf, Vector3(s * wx, TOP + eave - 0.45, 0), Vector3(0.16, 0.9, len), BARN_RED)
		_b(st, xf, Vector3(s * wx, TOP + eave - 0.94, 0), Vector3(0.24, 0.1, len), TRIM)
		Props.collider_box(Vector3(0.3, 2.2, len), xf * Transform3D(Basis(), Vector3(s * wx, TOP + 1.1, 0)), node)
		# roof slab (leans from the ridge down past the wall)
		var run := wx + 0.7
		var slope := atan2(ridge - eave, run)
		var slab_len := sqrt(run * run + (ridge - eave) * (ridge - eave)) + 0.25
		var mid := Vector3(s * run * 0.5, TOP + (eave + ridge) * 0.5 + 0.1, 0)
		Props.vc_box(st, Vector3(slab_len, 0.18, len + 1.2), xf * Transform3D(Basis(Vector3(0, 0, 1), -s * slope), mid), ROOF)
	for e: float in [-1.0, 1.0]:
		# portal at each end: cross beam, gable board, corner braces
		_b(st, xf, Vector3(0, TOP + eave + 0.1, e * len * 0.5), Vector3(wx * 2.0 + 0.3, 0.3, 0.3), WOOD_DARK)
		var steps := 5
		for k in steps:
			var t := float(k) / float(steps)
			var half := (wx + 0.1) * (1.0 - t)
			_b(st, xf, Vector3(0, TOP + eave + 0.25 + (ridge - eave) * (t + 0.5 / float(steps)) - 0.02, e * len * 0.5), Vector3(half * 2.0, (ridge - eave) / float(steps) + 0.02, 0.14), BARN_RED)
		for s: float in [-1.0, 1.0]:
			Props.vc_beam(st, xf * Vector3(s * wx, TOP + eave - 1.3, e * len * 0.5), xf * Vector3(s * (wx - 1.3), TOP + eave, e * len * 0.5), 0.2, WOOD)
	_b(st, xf, Vector3(0, TOP + ridge + 0.22, 0), Vector3(0.3, 0.2, len + 1.3), WOOD_DARK)
	Props.vc_commit(st, node, 1.0, 420.0)
	# lanterns under the roof + a garland along both eaves
	var lantern := Props.box(Vector3(0.3, 0.4, 0.3), Color("#ffd58a"), Vector3.ZERO, node, 0.0)
	lantern.material_override = Toon.mat(Color("#ffd58a"), 0.0, 3.0)
	lantern.transform = xf * Transform3D(Basis(), Vector3(0, TOP + eave - 0.35, 0))
	lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MapBuilder._night_light(node, xf * Vector3(0, TOP + eave - 0.7, 0), WARM, 1.8, 13.0)
	var segs: Array = []
	for s: float in [-1.0, 1.0]:
		segs.append([xf * Vector3(s * (wx + 0.75), TOP + eave - 0.25, -len * 0.5), xf * Vector3(s * (wx + 0.75), TOP + eave - 0.25, len * 0.5)])
	MapBuilder.string_lights(node, segs, 0.35, 0.7, false)


## The Grand Bridge: two stone gate towers, hanging cables, strings of lights - the landmark into downtown.
static func _grand(node: Node3D, xf: Transform3D, hw: float, f: float, l: float) -> void:
	var st := Props.vc_begin()
	# tower legs stand ON the parapet line, mostly outside the bridge: the pavement stays open (at least 3.9 m
	# wide beside a tower), walkers pass inside the legs, cars pass under the gate beams
	var px := f - 0.1
	var tz := l - 3.6            # towers at both ends of the water
	var top := 11.0
	var segs: Array = []
	for e: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			var base := Vector3(s * px, TOP, e * tz)
			_b(st, xf, base + Vector3(0, (BOTTOM + 1.4 - TOP) * 0.5, 0), Vector3(2.1, 1.4 - BOTTOM + TOP, 2.1), STONE_DARK)
			_b(st, xf, base + Vector3(0, 1.46, 0), Vector3(2.3, 0.14, 2.3), STONE_LIGHT)
			_b(st, xf, base + Vector3(0, top * 0.5, 0), Vector3(1.5, top, 1.5), STONE)
			_b(st, xf, base + Vector3(0, top + 0.1, 0), Vector3(1.9, 0.24, 1.9), STONE_LIGHT)
			_b(st, xf, base + Vector3(0, top + 0.55, 0), Vector3(1.3, 0.7, 1.3), STONE)
			_b(st, xf, base + Vector3(0, top + 1.15, 0), Vector3(0.8, 0.5, 0.8), STONE_DARK)
			Props.collider_box(Vector3(2.1, top, 2.1), xf * Transform3D(Basis(), base + Vector3(0, top * 0.5, 0)), node)
			# lantern on top
			var lan := Props.box(Vector3(0.42, 0.55, 0.42), Color("#ffd58a"), Vector3.ZERO, node, 0.0)
			lan.material_override = Toon.mat(Color("#ffd58a"), 0.0, 3.5)
			lan.transform = xf * Transform3D(Basis(), base + Vector3(0, top + 1.65, 0))
			lan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# back stay down to the end pier of the parapet
			var t_top := base + Vector3(0, top - 0.3, 0)
			var anchor := Vector3(s * px, TOP + 0.9, e * (l - 0.3))
			Props.vc_beam(st, xf * t_top, xf * anchor, 0.18, STEEL)
			_b(st, xf, anchor - Vector3(0, 0.45, 0), Vector3(1.2, 0.9, 0.8), STONE_DARK)
			segs.append([xf * (t_top - Vector3(0, 0.25, 0)), xf * (anchor - Vector3(0, 0.1, 0)), 0.0])
		# two cross beams make each tower a gate
		_b(st, xf, Vector3(0, TOP + 7.2, e * tz), Vector3(px * 2.0, 0.9, 1.1), STONE)
		_b(st, xf, Vector3(0, TOP + 7.72, e * tz), Vector3(px * 2.0 + 0.3, 0.14, 1.3), STONE_LIGHT)
		_b(st, xf, Vector3(0, TOP + top - 0.6, e * tz), Vector3(px * 2.0, 0.8, 1.0), STONE)
		MapBuilder._night_light(node, xf * Vector3(0, TOP + 6.0, e * tz), WARM, 2.2, 20.0)
	# main cables hang between the towers, with hangers down to a kerb rail
	var drop := 5.6
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * px, TOP + top - 0.3, -tz)
		var b := Vector3(s * px, TOP + top - 0.3, tz)
		var prev := a
		var n := 14
		for i in range(1, n + 1):
			var t := float(i) / float(n)
			var p := a.lerp(b, t) - Vector3(0, drop * 4.0 * t * (1.0 - t), 0)
			Props.vc_beam(st, xf * prev, xf * p, 0.18, STEEL)
			if i < n:
				Props.vc_beam(st, xf * p, xf * Vector3(p.x, TOP + 1.1, p.z), 0.07, STEEL)
			prev = p
		# steel hand rail on the parapet cap, where the hangers end
		_b(st, xf, Vector3(s * px, TOP + 1.14, 0), Vector3(0.22, 0.16, tz * 2.0 - 2.1), STEEL)
		segs.append([xf * (a - Vector3(0, 0.25, 0)), xf * (b - Vector3(0, 0.25, 0)), drop])
	Props.vc_commit(st, node, 1.0, 600.0)
	var hang: Array = []
	var stays: Array = []
	for sg: Array in segs:
		if float(sg[2]) > 0.0:
			hang.append([sg[0], sg[1]])
		else:
			stays.append([sg[0], sg[1]])
	MapBuilder.string_lights(node, hang, drop, 0.75, false)
	MapBuilder.string_lights(node, stays, 0.0, 0.75, false)
	_lamps(node, xf, f, l)


# ---------------------------------------------------------------- river heads
## A tumble of snowy rocks where a river comes out of the ground (and where it leaves).
static func _heads(holder: Node3D) -> void:
	var st := Props.vc_begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for hd: Array in RiversExt.heads():
		var c: Vector2 = hd[0]
		var half: float = hd[1]
		var along_x: bool = hd[2]
		if hd.size() > 3 and String(hd[3]) == "culvert":
			_culvert(holder, c, along_x)
			continue
		for i in 14:
			var off := Vector2(rng.randf_range(-3.2, 3.2), rng.randf_range(-half * 0.75, half * 0.75))
			var p := c + (off if along_x else Vector2(off.y, off.x))
			var sz := Vector3(rng.randf_range(1.2, 2.8), rng.randf_range(0.9, 2.4), rng.randf_range(1.2, 2.6))
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
			var y := MapBuilder.height(p.x, p.y) + sz.y * 0.22
			Props.vc_box(st, sz, Transform3D(basis, Vector3(p.x, y, p.y)), STONE_DARK.lerp(STONE, rng.randf()))
		var csz := Vector3(6.4, 3.0, half * 1.5) if along_x else Vector3(half * 1.5, 3.0, 6.4)
		Props.collider_box(csz, Transform3D(Basis(), Vector3(c.x, MapBuilder.height(c.x, c.y) + 1.0, c.y)), holder)
	Props.vc_commit(st, holder, 1.0, 380.0)


## A town river end: a sandstone headwall across the bed with a round arch where the water runs on under
## the street (dark inside, an iron grate), a little weir with foam in front, rocks and reeds at the sides.
static func _culvert(holder: Node3D, c: Vector2, along_x: bool) -> void:
	var along := Vector2(1, 0) if along_x else Vector2(0, 1)
	var face := 1.0 if RiversExt.in_water(c.x + along.x * 8.0, c.y + along.y * 8.0) else -1.0
	var fwd := Vector3(along.x, 0, along.y) * face      # from the wall towards the open water
	var side := Vector3.UP.cross(fwd)
	var xf := Transform3D(Basis(side, Vector3.UP, fwd), Vector3(c.x, 0.0, c.y))   # local z = towards the water
	var wy := RiversExt.WATER_Y
	var top := 2.1
	var half_w := 10.5
	var r := 1.9
	var st := Props.vc_begin()
	# the wall (local z <= 0), base course, coping, end piers
	_b(st, xf, Vector3(0, (top - 1.4) * 0.5, -0.7), Vector3(half_w * 2.0, top + 1.4, 1.4), STONE)
	_b(st, xf, Vector3(0, -0.05, 0.02), Vector3(half_w * 2.0, 0.9, 0.12), STONE_DARK)
	_b(st, xf, Vector3(0, top + 0.08, -0.65), Vector3(half_w * 2.0 + 0.3, 0.16, 1.7), STONE_LIGHT)
	for s: float in [-1.0, 1.0]:
		_b(st, xf, Vector3(s * (half_w - 0.4), (top + 0.4 - 1.4) * 0.5, -0.55), Vector3(1.0, top + 0.4 + 1.4, 1.7), STONE)
		_b(st, xf, Vector3(s * (half_w - 0.4), top + 0.5, -0.55), Vector3(1.2, 0.16, 1.9), STONE_LIGHT)
	# the arch: pale ring stones, then the dark opening (a half disc on a short rectangle down into the water)
	var out := xf.basis * Vector3(0, 0, 1)
	for layer in 2:
		var grow := 0.32 if layer == 0 else 0.0
		var col := STONE_LIGHT if layer == 0 else ARCH_DARK
		var z := 0.09 + 0.02 * float(layer)
		var spring := wy + 0.35
		var centre := xf * Vector3(0, spring, z)
		var prev := xf * Vector3(r + grow, spring, z)
		for k in range(1, 17):
			var ang := PI * float(k) / 16.0
			var p := xf * Vector3(cos(ang) * (r + grow), spring + sin(ang) * (r + grow), z)
			_tri(st, centre, prev, p, out, col)
			prev = p
		var a := xf * Vector3(-(r + grow), spring, z)
		var b := xf * Vector3(r + grow, spring, z)
		var a2 := xf * Vector3(-(r + grow), wy - 0.5, z)
		var b2 := xf * Vector3(r + grow, wy - 0.5, z)
		_tri(st, a, b, b2, out, col)
		_tri(st, a, b2, a2, out, col)
	# iron grate in the arch
	var x := -r + 0.3
	while x < r - 0.2:
		var h := sqrt(maxf(0.0, r * r - x * x))
		Props.vc_beam(st, xf * Vector3(x, wy - 0.4, 0.18), xf * Vector3(x, wy + 0.35 + h - 0.05, 0.18), 0.07, STEEL)
		x += 0.34
	Props.vc_beam(st, xf * Vector3(-r + 0.1, wy + 0.95, 0.2), xf * Vector3(r - 0.1, wy + 0.95, 0.2), 0.08, STEEL)
	Props.vc_beam(st, xf * Vector3(-r + 0.05, wy + 0.2, 0.2), xf * Vector3(r - 0.05, wy + 0.2, 0.2), 0.08, STEEL)
	# keystone
	_b(st, xf, Vector3(0, wy + 0.35 + r + 0.2, 0.14), Vector3(0.55, 0.6, 0.16), STONE_LIGHT)
	# the weir: a low stone sill across the water with a white foam / ice lip on its edge
	var ww := 3.0 + RiversExt.BANK + 0.5
	_b(st, xf, Vector3(0, wy - 0.3, 1.9), Vector3(ww * 2.0, 0.66, 0.7), STONE_DARK)
	_b(st, xf, Vector3(0, wy + 0.06, 1.9), Vector3(ww * 2.0, 0.08, 0.72), STONE_LIGHT)
	var foam := Color("#f4fbff")
	_b(st, xf, Vector3(0, wy + 0.03, 2.45), Vector3(ww * 2.0 - 0.4, 0.07, 0.5), foam)
	_b(st, xf, Vector3(0, wy + 0.02, 3.0), Vector3(ww * 2.0 - 1.4, 0.05, 0.45), foam)
	# rocks and reeds where the wall meets the banks
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.x * 7.0 + c.y * 13.0)
	for s: float in [-1.0, 1.0]:
		for i in 4:
			var lp := Vector3(s * rng.randf_range(5.6, 8.6), 0, rng.randf_range(0.6, 3.6))
			var wp := xf * lp
			var sz := Vector3(rng.randf_range(0.8, 1.6), rng.randf_range(0.6, 1.2), rng.randf_range(0.8, 1.5))
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
			Props.vc_box(st, sz, Transform3D(bs, Vector3(wp.x, MapBuilder.height(wp.x, wp.z) + sz.y * 0.2, wp.z)), STONE_DARK.lerp(Color("#7d7470"), rng.randf()))
		for i in 18:
			var lp := Vector3(s * rng.randf_range(4.6, 6.6), 0, rng.randf_range(0.4, 4.5))
			var wp := xf * lp
			var hgt := rng.randf_range(0.7, 1.4)
			var g := MapBuilder.height(wp.x, wp.z)
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.15, 0.15)))
			Props.vc_box(st, Vector3(0.035, hgt, 0.035), Transform3D(bs, Vector3(wp.x, g + hgt * 0.5, wp.z)), Color("#b39a62") if i % 3 else Color("#8a7444"))
	Props.vc_commit(st, holder, 1.0, 420.0)
	Props.collider_box(Vector3(half_w * 2.0, top + 1.4, 1.4), xf * Transform3D(Basis(), Vector3(0, (top - 1.4) * 0.5, -0.7)), holder)


# ---------------------------------------------------------------- pictures + rule checks
## [name, camera position, look-at point]
const VIEWS := [
	["willow", Vector3(52, 2.2, 150), Vector3(75, 0.3, 162)],
	["willow_road", Vector3(75, 1.9, 136), Vector3(75, 1.0, 162)],
	["willow_walk", Vector3(83.5, 1.7, 150), Vector3(82.5, 1.0, 166)],
	["creek_walk", Vector3(96, 1.7, 157.5), Vector3(130, -0.4, 161.5)],
	["creek_end", Vector3(128, 2.4, 154), Vector3(146, -0.2, 162)],
	["spring", Vector3(27, 2.6, 153), Vector3(11, -0.2, 162)],
]
## City river views (`--shot ext_rivers_city`, `ext_rivers_city_night`): [name, camera, look-at, player spot]
const CITY_VIEWS := [
	["city_river_side", Vector3(268, 1.6, 274.5), Vector3(296, 3.0, 284), Vector3(286.5, 0, 271)],
	["grand_bridge_walkers", Vector3(286.6, 1.75, 262.5), Vector3(287.5, 1.2, 285), Vector3(287.2, 0, 270)],
	["grand_bridge_road", Vector3(295, 2.0, 240), Vector3(295, 2.5, 279), Vector3(292, 0, 262)],
	["riverside_bridge", Vector3(52, 2.4, 266), Vector3(75, 0.6, 279), Vector3(67.5, 0, 272)],
	["riverside_houses", Vector3(36, 2.2, 287.5), Vector3(48, 0.8, 270), Vector3(30, 0, 289)],
	["city_banks", Vector3(110, 2.2, 287.5), Vector3(135, -0.2, 279), Vector3(104, 0, 289)],
	["grand_bridge_plaque", Vector3(288.6, 1.5, 275.0), Vector3(285.2, 0.7, 279.0), Vector3(289.0, 0, 271)],
	["city_quay", Vector3(258, 2.4, 290), Vector3(280, 0.2, 274), Vector3(256, 0, 292)],
	["rowboat", Vector3(33, 1.8, 279), Vector3(38, -0.2, 284.5), Vector3(30, 0, 270)],
	["culvert_end", Vector3(270, 2.0, 291), Vector3(255, 0.4, 279), Vector3(266, 0, 294)],
]
## Straight-down pictures: [name, centre, metres shown top to bottom]
const TOPS := [
	["top", Vector3(78, 160, 162), 170.0],
	["top_bridge", Vector3(75, 120, 162), 70.0],
]
const CITY_TOPS := [
	["city_river_top", Vector3(295, 120, 279), 90.0],
	["city_river_top_riverside", Vector3(75, 120, 279), 90.0],
	["city_river_top_all", Vector3(120, 250, 279), 260.0],
]


static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode.ends_with("test"):
		var fails := RiversExt.selftest()
		if fails.is_empty():
			print("[rivers] SELFTEST PASS (%d deep points, %d bridges)" % [RiversExt._nodes.size(), RiversExt.crossings().size()])
		for t: String in fails:
			print("[rivers] SELFTEST FAIL: ", t)
		tree.quit()
		return
	if mode.contains("scan"):
		_scan(main)
		tree.quit()
		return
	if mode.contains("safety"):
		await _safety(main, player)
		tree.quit()
		return
	if mode.contains("traffic"):
		await _traffic_watch(main, player)
		tree.quit()
		return
	var night := mode.contains("night")
	Game.minutes = (22.5 if night else 11.5) * 60.0
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 1500.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var tag := "night_" if night else ""
	var city := mode.contains("city")
	var quick := mode.contains("quay")   # --shot ext_rivers_city_quay: only the quay and the bridge side view
	for v: Array in (CITY_VIEWS if city else VIEWS):
		if quick and not (String(v[0]).contains("quay") or String(v[0]) == "city_river_side"):
			continue
		var cp: Vector3 = v[1]
		player.global_position = Vector3(cp.x, MapBuilder.height(cp.x, cp.z - 30.0) + 0.3, cp.z - 30.0)
		if v.size() > 3:
			var pp: Vector3 = v[3]
			player.global_position = Vector3(pp.x, MapBuilder.height(pp.x, pp.z) + 0.3, pp.z)
			player.look_at(Vector3(cp.x, player.global_position.y, cp.z), Vector3.UP, true)
		cam.global_position = cp
		cam.look_at(v[2])
		for i in 24:
			await tree.process_frame
		main._save_shot(tag + String(v[0]))
	# map pictures from straight above, without the winter haze
	var env := cam.get_world_3d().environment
	if env:
		var clear := env.duplicate() as Environment
		clear.fog_enabled = false
		clear.volumetric_fog_enabled = false
		cam.environment = clear
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees = Vector3(-90, 0, 0)
	for tv: Array in ([] if quick else (CITY_TOPS if city else TOPS)):
		var tc: Vector3 = tv[1]
		cam.size = tv[2]
		cam.global_position = tc
		player.global_position = Vector3(tc.x, 0.5, tc.z - 60.0)
		for i in 24:
			await tree.process_frame
		main._save_shot(tag + String(tv[0]))
	tree.quit()


## Developer check: lists every visible thing that stands in a river bed or on its banks.
static func _scan(main: Node) -> void:
	var out: PackedStringArray = []
	var stack: Array = [main.world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "Rivers":
			continue
		for ch in n.get_children():
			stack.append(ch)
		var boxes: Array = []
		if n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
			var mm: MultiMesh = n.multimesh
			var ab: AABB = mm.mesh.get_aabb()
			for i in mm.instance_count:
				boxes.append((n as Node3D).global_transform * mm.get_instance_transform(i) * ab)
		elif n is MeshInstance3D and n.mesh:
			boxes.append((n as Node3D).global_transform * (n.mesh as Mesh).get_aabb())
		for bx: AABB in boxes:
			if bx.size.x > 40.0 or bx.size.z > 40.0:
				continue
			var wet_here := wet(Rect2(bx.position.x, bx.position.z, bx.size.x, bx.size.z))
			if wet_here:
				out.append("%.1f %.1f %.1f %.1f h%.1f %s" % [bx.position.x, bx.end.x, bx.position.z, bx.end.z, bx.size.y, String(main.world.get_path_to(n)).left(70)])
	for line: String in out:
		print("[rivers] in the river: ", line)
	print("[rivers] scan: %d things stand in a river bed or on its bank" % out.size())
	# planning help: bridges, dry gaps and other seats' ground along the rivers
	for c: Dictionary in RiversExt.crossings():
		print("[rivers] bridge: %s at %s style %s surface %s road half-width %.1f block %.1f" % [c["name"], c["pos"], c["style"], c["surface"], float(c["hw"]), float(c["block"])])
	for sg: Array in RiversExt._segments():
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var dry: PackedStringArray = []
		var steps := int(a.distance_to(b) / 6.0)
		for i in steps + 1:
			var p := a.lerp(b, float(i) / float(maxi(1, steps)))
			if RiversExt.height_offset(p.x, p.y) > -0.3:
				dry.append("%d" % int(p.x if absf(b.x - a.x) > absf(b.y - a.y) else p.y))
		print("[rivers] dry points along %s -> %s: %s" % [a, b, ", ".join(dry)])
		for sr: Array in RiversExt.dam_roads():
			var ra: Vector2 = sr[0][0]
			var rb: Vector2 = sr[0][1]
			if Geometry2D.segment_intersects_segment(a, b, ra, rb) != null:
				print("[rivers] road crosses: %s -> %s width %.1f %s" % [ra, rb, float(sr[1]), sr[2]])
	var mine := RiversExt.flat_rects()
	for r: Rect2 in Ext.flat_rects() + MapBuilder.EXTRA_FLAT:
		if mine.has(r):
			continue
		var cnt := 0
		var x0 := INF
		var x1 := -INF
		for k: int in RiversExt._nodes:
			var p := Vector2(float(k / 4096) * 6.0 - 450.0, float(k % 4096) * 6.0 - 450.0)
			if r.has_point(p):
				cnt += 1
				x0 = minf(x0, p.x)
				x1 = maxf(x1, p.x)
		if cnt > 0:
			print("[rivers] cuts into reserved ground %s: %d points, x %.0f..%.0f" % [r, cnt, x0, x1])


## Town traffic over the bridges: the player stands beside each bridge for 30 s with all traffic out, and every
## NPC car seen on the bridge deck is counted with its lowest and highest height (the deck is at road level).
static func _traffic_watch(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	TrafficCar.level_override = 1.0
	var total := 0
	for c: Dictionary in RiversExt.crossings():
		var cp: Vector2 = c["pos"]
		var hw: float = c["hw"]
		player.global_position = Vector3(cp.x + hw + 9.0, MapBuilder.height(cp.x + hw + 9.0, cp.y - 18.0) + 0.5, cp.y - 18.0)
		var seen := {}
		var lo := 99.0
		var hi := -99.0
		for k in 120:
			await tree.create_timer(0.25).timeout
			for car: Node in TrafficCar.cars:
				var tc := car as TrafficCar
				if tc == null or not tc.active or not tc.visible:
					continue
				var p := tc.global_position
				if absf(p.x - cp.x) < hw and absf(p.z - cp.y) < 10.0:
					seen[tc.id] = true
					lo = minf(lo, p.y)
					hi = maxf(hi, p.y)
		total += seen.size()
		print("[rivers] traffic over %s: %d cars in 30 s, car height on the deck %.3f .. %.3f m" % [c["name"], seen.size(), lo if seen.size() > 0 else 0.0, hi if seen.size() > 0 else 0.0])
	print("[rivers] traffic watch done: %d cars crossed a bridge" % total)
	TrafficCar.level_override = -1.0


## True when nothing solid stands on the line a -> b (two rays, `side` metres left and right, 1.2 m above the ground).
static func _line_clear(space: PhysicsDirectSpaceState3D, a: Vector2, b: Vector2, side: float) -> bool:
	var n := (b - a).normalized().orthogonal() * side
	for sd: float in [-1.0, 1.0]:
		var p := a + n * sd
		var q := b + n * sd
		var prm := PhysicsRayQueryParameters3D.create(Vector3(p.x, MapBuilder.height(p.x, p.y) + 1.2, p.y), Vector3(q.x, MapBuilder.height(q.x, q.y) + 1.2, q.y), 1 | 4 | 64)
		prm.hit_from_inside = true
		if not space.intersect_ray(prm).is_empty():
			return false
	return true


## Safety check with real physics: test walkers (same body as a player) and real cars cross the bridge,
## wade through the creek and climb out of the bed. Prints [rivers] SAFETY PASS or one FAIL line per problem.
static func _safety(main: Node, _player: Node3D) -> void:
	var tree := main.get_tree()
	var fails: Array = []
	for i in 30:
		await tree.physics_frame
	# --- walkers: [name, from, to]
	var walks := [
		["bridge pavement west", Vector2(67, 146), Vector2(67, 180)],
		["bridge pavement east, back", Vector2(85.5, 180), Vector2(85.5, 146)],
		["bridge road", Vector2(75, 146), Vector2(75, 180)],
		["onto the pavement from the road", Vector2(75, 150), Vector2(84, 166)],
		["wade the creek", Vector2(102, 152), Vector2(102, 170)],
		["wade back", Vector2(40, 174), Vector2(40, 150)],
		["out of the bed beside the bridge", Vector2(89, 162), Vector2(93, 150)],
		["along the bed and out", Vector2(100, 162), Vector2(124, 169)],
		["over the spring rocks side", Vector2(20, 152), Vector2(20, 172)],
	]
	if RiversExt.CITY:
		walks.append_array([
			["Riverside Bridge pavement west", Vector2(67, 267), Vector2(67, 291)],
			["Riverside Bridge pavement east, back", Vector2(85.5, 291), Vector2(85.5, 267)],
			["Riverside Bridge road", Vector2(75, 262), Vector2(75, 296)],
			["Grand Bridge pavement west", Vector2(287.3, 267), Vector2(287.3, 291)],
			["Grand Bridge pavement east, back", Vector2(302.7, 291), Vector2(302.7, 267)],
			["Grand Bridge pavement, hugging the towers", Vector2(286.3, 291), Vector2(286.3, 267)],
			["Grand Bridge road", Vector2(295, 262), Vector2(295, 296)],
			["out of the river beside Riverside Bridge", Vector2(92, 279), Vector2(95, 268), true],
			["out of the river beside Grand Bridge", Vector2(276, 279), Vector2(273, 268), true],
			["wade the river at 0", Vector2(0, 266), Vector2(0, 292), true],
			["wade the river at 30", Vector2(30, 292), Vector2(30, 266), true],
			["wade the river at 120", Vector2(120, 266), Vector2(120, 292), true],
			["wade the river at -30", Vector2(-30, 292), Vector2(-30, 266), true],
			["wade the river at 270", Vector2(270, 266), Vector2(270, 292), true],
		])
	if RiversExt.CITY and RiversExt.LINK:
		walks.append_array([
			["wade the bend at 180", Vector2(180, 242), Vector2(180, 267), true],
			["wade the bend at 230, back", Vector2(230, 267), Vector2(230, 242), true],
			["wade the north-running piece", Vector2(141, 266), Vector2(165, 266), true],
			["wade the east bend", Vector2(274, 265), Vector2(249, 265), true],
		])
	# out of the water through the first opening of every quay railing (both banks); these must pass
	for qy: Array in Dress.quays():
		var gx: float = (qy[0] as Vector2).x + 7.2
		walks.append(["out through the quay railing opening, north bank", Vector2(gx, 279), Vector2(gx, 266)])
		walks.append(["out through the quay railing opening, south bank", Vector2(gx, 279), Vector2(gx, 292)])
	# lines marked true are skipped when a house or fence already stands on them
	var space := (main.world as Node3D).get_world_3d().direct_space_state
	var kept: Array = []
	for w: Array in walks:
		if w.size() > 3 and not _line_clear(space, w[1], w[2], 0.45):
			print("[rivers] walker \"%s\": skipped, something stands on that line" % w[0])
			continue
		kept.append(w)
	walks = kept
	var bodies: Array = []
	var done: Array = []
	var low: Array = []
	for w: Array in walks:
		var cb := CharacterBody3D.new()
		cb.collision_layer = 0
		cb.collision_mask = 1 | 4 | 64
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.32
		cap.height = 1.5
		cs.shape = cap
		cs.position.y = 0.75
		cb.add_child(cs)
		main.world.add_child(cb)
		var a: Vector2 = w[1]
		cb.global_position = Vector3(a.x, MapBuilder.height(a.x, a.y) + 0.4, a.y)
		bodies.append(cb)
		done.append(false)
		low.append(9.0)
	for f in 60 * 22:
		await tree.physics_frame
		for i in walks.size():
			var cb: CharacterBody3D = bodies[i]
			var goal: Vector2 = walks[i][2]
			var here := Vector2(cb.global_position.x, cb.global_position.z)
			low[i] = minf(low[i], cb.global_position.y)
			if here.distance_to(goal) < 0.8:
				done[i] = true
			if done[i]:
				continue
			var dir := (goal - here).normalized()
			var vy := cb.velocity.y - 22.0 / 60.0
			if cb.is_on_floor():
				vy = -1.0
			cb.velocity = Vector3(dir.x * 4.5, vy, dir.y * 4.5)
			cb.move_and_slide()
	for i in walks.size():
		var cb: CharacterBody3D = bodies[i]
		print("[rivers] walker \"%s\": %s, lowest point %.2f m, ended at %s" % [walks[i][0], "arrived" if done[i] else "STUCK", low[i], cb.global_position.snappedf(0.1)])
		if not done[i]:
			var hit := cb.get_last_slide_collision()
			if hit and hit.get_collider():
				print("[rivers]   blocked by: ", (hit.get_collider() as Node).get_path())
			fails.append("walker \"%s\" got stuck at %s" % [walks[i][0], cb.global_position.snappedf(0.1)])
		if low[i] < -2.2:
			fails.append("walker \"%s\" fell through the ground (%.2f)" % [walks[i][0], low[i]])
		cb.queue_free()
	# --- cars: [name, start, heading, seconds allowed, z to reach, must stay on the road]
	var cars: Array = []
	var seen: Dictionary = {}
	for n in tree.get_nodes_in_group("vehicles"):
		if not seen.has(n.vtype) and cars.size() < 3:
			seen[n.vtype] = true
			cars.append(n)
	var drives := [
		["over Willow Bridge", Vector3(75, 0.9, 132), PI, 12.0, 186.0, true, false],
		["ford the creek", Vector3(110, 0.9, 151), PI, 14.0, 168.5, false, true],
		["climb out of the creek from standstill", Vector3(110, 0.1, 162.5), PI, 14.0, 168.5, false, true],
	]
	if RiversExt.CITY:
		var fx := -1000.0
		for cx: float in [100.0, 120.0, 30.0, 0.0, -30.0, 270.0, 132.0, 48.0]:
			if _line_clear(space, Vector2(cx, 261), Vector2(cx, 293), 1.4):
				fx = cx
				break
		if RiversExt.LINK:
			drives.append(["ford the bend at x=200", Vector3(200, 0.9, 244), PI, 14.0, 264.5, false, false])
		drives.append(["over Riverside Bridge", Vector3(75, 0.9, 259), PI, 12.0, 297.0, true, false])
		drives.append(["over Grand Bridge", Vector3(295, 0.9, 248), PI, 12.0, 297.0, true, false])
		if fx < -900.0:
			fails.append("no clear place to drive a car through the river")
		else:
			drives.append(["ford the river at x=%d" % int(fx), Vector3(fx, 0.9, 264), PI, 14.0, 289.0, false, false])
			drives.append(["climb out of the river from standstill", Vector3(fx, 0.1, 279.5), PI, 14.0, 289.0, false, false])
	for car: Node in cars:
		var v := car as RigidBody3D
		var home := v.global_transform
		for d: Array in drives:
			if bool(d[6]) and car != cars[0]:
				continue
			var start: Vector3 = d[1]
			v.set("fuel", 1.0)
			v.set("test_input", {})
			v.linear_velocity = Vector3.ZERO
			v.angular_velocity = Vector3.ZERO
			v.global_transform = Transform3D(Basis(Vector3.UP, float(d[2])), start)
			for i in 40:
				await tree.physics_frame
			v.set("test_input", {"t": 1.0})
			var ok := false
			var worst_x := 0.0
			var min_y := 9.0
			var min_up := 1.0
			var frames := int(float(d[3]) * 60.0)
			for i in frames:
				await tree.physics_frame
				worst_x = maxf(worst_x, absf(v.global_position.x - start.x))
				min_y = minf(min_y, v.global_position.y)
				min_up = minf(min_up, v.global_transform.basis.y.dot(Vector3.UP))
				if v.global_position.z > float(d[4]):
					ok = true
					break
			v.set("test_input", {"b": 1.0})
			print("[rivers] %s \"%s\": %s, lowest %.2f m, sideways drift %.1f m, most tilt %.2f, ended at %s" % [String(car.vtype), d[0], "made it" if ok else "STUCK", min_y, worst_x, min_up, v.global_position.snappedf(0.1)])
			if not ok:
				fails.append("%s \"%s\" did not get across (ended at %s)" % [String(car.vtype), d[0], v.global_position.snappedf(0.1)])
			if min_y < -2.6:
				fails.append("%s \"%s\" sank into the ground (%.2f)" % [String(car.vtype), d[0], min_y])
			if bool(d[5]) and (worst_x > 3.0 or min_y < -0.2 or min_up < 0.9):
				fails.append("%s \"%s\" left the road level (drift %.1f, lowest %.2f, tilt %.2f)" % [String(car.vtype), d[0], worst_x, min_y, min_up])
			for i in 60:
				await tree.physics_frame
		v.set("test_input", {})
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v.global_transform = home
	if fails.is_empty():
		print("[rivers] SAFETY PASS (%d walkers, %d cars x %d drives)" % [walks.size(), cars.size(), drives.size()])
	for t: String in fails:
		print("[rivers] SAFETY FAIL: ", t)
