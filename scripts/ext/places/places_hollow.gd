class_name PlacesHollow
extends RefCounted
## Places seat: Hollowbrook, the ruined mill town (docs/full/GAME_DESIGN.md 13.5, 14.2, chapters 5 and 8).
## Everything stands where the map plan says: the fence on the plan's "ruin_fence" (2 m further out, so it never
## cuts a ruin), the chained gate where Old Mill Road crosses it, the square on the plan's "hb_square" rectangle,
## and the schoolhouse, the Thistle workshop, the clock tower and the old mill on their pads (MapPlan.anchor).
## The ruined houses along Hollow Street are the lots builder's; this file only puts search spots inside them.
## Built the same on every PC, in the same order (the search spots and plane parts are numbered by that order).

const K := preload("res://scripts/ext/places/places_kit.gd")
const ART := "res://assets/models/full/art/"
const CARS := ["sedan", "suv", "delivery", "sedan", "hatchback-sports", "suv", "sedan", "taxi"]
const FENCE_GROW := 1.02          # the plan's fence, scaled about its middle (about 2 m further out)
const GATE_W := 7.2               # the gate's opening

static var root: Node3D = null
static var gate_leaves: Array = []      # [hinge Node3D, closed yaw, open yaw]
static var gate_body: StaticBody3D = null
static var school_door: Node3D = null
static var school_door_body: StaticBody3D = null
static var cupboard_door: Node3D = null
static var chart_node: Node3D = null
static var part_nodes: Array = []       # Node3D per plane part (index = part number)
static var star_frame: Node3D = null
static var star_lit: Node3D = null
static var clockwork_top: Node3D = null
static var clockwork_rope: Node3D = null
static var crane_hook: Node3D = null
static var town_glow: Array = []        # lit windows that come on when the Star is lit
static var foot_parts: Dictionary = {}  # "bell" / "clockwork" / "lens" -> the part standing at the tower's foot
static var scaffold: Node3D = null
static var gate_pos := Vector3.ZERO     # middle of the gate opening, on the road
static var gate_out := Vector3.ZERO     # a step outside the gate (the story's hb_gate spot)
static var tower_xf := Transform3D.IDENTITY
static var school_xf := Transform3D.IDENTITY
static var shop_xf := Transform3D.IDENTITY
static var square_mid := Vector3.ZERO


static func on_map() -> bool:
	return MapPlan.on() and not MapPlan.place("hb_tower").is_empty()


static func build(world: Node3D) -> void:
	gate_leaves.clear()
	part_nodes.clear()
	town_glow.clear()
	root = Node3D.new()
	root.name = "Hollowbrook"
	world.add_child(root)
	_fence_and_gate()
	_square()
	school_xf = MapPlan.anchor("hb_school")
	_school(_pad_node("School", school_xf))
	shop_xf = MapPlan.anchor("hb_workshop")
	_workshop(_pad_node("Workshop", shop_xf))
	tower_xf = MapPlan.anchor("hb_tower")
	_tower(_pad_node("ClockTower", tower_xf))
	_mill(_pad_node("Mill", MapPlan.anchor("ruin_mill")))
	_ruin_spots()
	_street()
	_parts()
	# the story's spots, exact for what was built (the plan's numbers are the lot doors)
	Spots.put("hb_gate", gate_out)
	Spots.put("hb_school", school_xf * Vector3(0, 0, 9.6))
	Spots.put("hb_workshop", shop_xf * Vector3(0, 0, 9.2))
	Spots.put("hb_tower", tower_xf * Vector3(0, 0, 9.0))
	Spots.put("hb_square", square_mid)


static func _pad_node(nm: String, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	root.add_child(n)
	n.transform = xf
	return n


## Ground height in a pad's frame at local (x, z): the world's ground carried back.
static func _ly(xf: Transform3D, x: float, z: float) -> float:
	var w := xf * Vector3(x, 0, z)
	return (xf.affine_inverse() * Vector3(w.x, MapPlan.height(w.x, w.z), w.z)).y


# ================================================================================ the fence and the gate
static func _fence_pts() -> PackedVector2Array:
	var f := MapPlan.feature("ruin_fence")
	var src: Array = f.get("pts", [])
	var out := PackedVector2Array()
	var c := Vector2.ZERO
	for q: Array in src:
		c += Vector2(float(q[0]), float(q[1]))
	c /= maxf(1.0, float(src.size()))
	for q: Array in src:
		out.append(c + (Vector2(float(q[0]), float(q[1])) - c) * FENCE_GROW)
	return out


## Where Old Mill Road crosses the fence: [edge index, point, road direction (into the town)].
static func _gate_cross(pts: PackedVector2Array) -> Array:
	for e: Dictionary in MapPlan.edges():
		if String(e.get("name", "")) != "Old Mill Road":
			continue
		var rp: Array = e.get("pts", [])
		for i in rp.size() - 1:
			var a := Vector2(float(rp[i][0]), float(rp[i][1]))
			var c := Vector2(float(rp[i + 1][0]), float(rp[i + 1][1]))
			for j in pts.size():
				var x: Variant = Geometry2D.segment_intersects_segment(a, c, pts[j], pts[(j + 1) % pts.size()])
				if x is Vector2:
					return [j, x, (c - a).normalized()]
	# no road in the plan: the plan's gate point on the nearest edge
	var g := Vector2(1682.0, -970.0)
	var gate_f: Array = MapPlan.feature("hb_gate").get("pts", [])
	if not gate_f.is_empty():
		g = Vector2(float(gate_f[0][0]), float(gate_f[0][1]))
	var best := 0
	var bd := 1e9
	for j in pts.size():
		var q := Geometry2D.get_closest_point_to_segment(g, pts[j], pts[(j + 1) % pts.size()])
		if q.distance_to(g) < bd:
			bd = q.distance_to(g)
			best = j
	var qq := Geometry2D.get_closest_point_to_segment(g, pts[best], pts[(best + 1) % pts.size()])
	return [best, qq, (g - qq).normalized() if g.distance_to(qq) > 0.1 else Vector2(1, 0)]


static func _fence_and_gate() -> void:
	var pts := _fence_pts()
	if pts.size() < 3:
		return
	var cross := _gate_cross(pts)
	var ge: int = cross[0]
	var gp: Vector2 = cross[1]
	var rd: Vector2 = cross[2]
	var k := K.new()
	var n := pts.size()
	for j in n:
		var a := pts[j]
		var c := pts[(j + 1) % n]
		if j == ge:
			var dir := (c - a).normalized()
			_fence_run(k, a, gp - dir * GATE_W * 0.5, j)
			_fence_run(k, gp + dir * GATE_W * 0.5, c, j + 50)
		else:
			_fence_run(k, a, c, j)
	k.commit(root, "Fence", 0.0)
	# --- the gate: two stone pillars, an iron arch with the town's name, two leaves held by a chain
	var e0 := pts[ge]
	var e1 := pts[(ge + 1) % n]
	var along := (e1 - e0).normalized()
	var gy := MapPlan.surface_height(gp.x, gp.y)
	gate_pos = Vector3(gp.x, gy, gp.y)
	var into := rd
	var out2 := gp - into * 6.0
	gate_out = Vector3(out2.x, MapPlan.surface_height(out2.x, out2.y), out2.y)
	var gn := Node3D.new()
	gn.name = "Gate"
	root.add_child(gn)
	# gate frame: +X along the fence, +Z out of the town (towards the visitor)
	var yaw := atan2(-along.y, along.x)
	var xb := Basis(Vector3.UP, yaw)
	if (xb.z.x * -into.x + xb.z.z * -into.y) < 0.0:
		yaw += PI
		xb = Basis(Vector3.UP, yaw)
	gn.transform = Transform3D(xb, gate_pos)
	var g := K.new()
	var hw := GATE_W * 0.5
	for sx: float in [-1.0, 1.0]:
		var px := sx * (hw + 0.55)
		g.b(Vector3(1.1, 4.6, 1.1), Vector3(px, 2.1, 0), K.STONE, false, true)
		g.b(Vector3(1.3, 0.3, 1.3), Vector3(px, 4.5, 0), K.STONE_DARK)
		g.b(Vector3(0.5, 0.5, 0.5), Vector3(px, 4.9, 0), K.STONE)
		g.b(Vector3(0.7, 0.18, 0.7), Vector3(px, 5.2, 0), K.SNOW)
		g.ivy(Vector3(px, 3.3, 0.57), 0.0, 0.9, 2.2, int(sx + 3.0))
	# the iron arch over the road with the name board
	for i in 9:
		var t := float(i) / 8.0
		var x0 := lerpf(-hw, hw, t)
		var x1 := lerpf(-hw, hw, t + 0.125)
		if i < 8:
			g.beam(Vector3(x0, 4.75 + sin(t * PI) * 0.9, 0), Vector3(x1, 4.75 + sin((t + 0.125) * PI) * 0.9, 0), 0.12, K.IRON)
	g.b(Vector3(4.6, 0.72, 0.08), Vector3(0, 5.15, 0.05), Color("#3b3f45"))   # bottom at 4.8 m: over the 4.5 m a lorry needs
	g.commit(gn, "GateFrame", 0.0)
	var lbl := K.sign_text(gn, "HOLLOWBROOK", Transform3D(Basis.IDENTITY, Vector3(0, 5.16, 0.11)), 70, Color("#d9c9a3"))
	lbl.visibility_range_end = 120.0
	var lbl2 := K.sign_text(gn, "HOLLOWBROOK", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 5.16, -0.01)), 70, Color("#d9c9a3"))
	lbl2.visibility_range_end = 120.0
	# a Northlight board on the left pillar (the faceless company buying the ruins)
	var nb := K.new()
	nb.b(Vector3(1.3, 0.8, 0.05), Vector3(-hw - 0.55, 2.0, 0.58), Color("#e8e2d2"))
	nb.commit(gn, "NorthlightBoard")
	K.sign_text(gn, "PRIVATE LAND\nNorthlight Holdings\nKeep out", Transform3D(Basis.IDENTITY, Vector3(-hw - 0.55, 2.0, 0.61)), 28, Color("#3a3f4a"))
	# the leaves: each its own node turning on its hinge
	gate_body = StaticBody3D.new()
	gate_body.name = "GateBody"
	gn.add_child(gate_body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(GATE_W, 3.0, 0.3)
	cs.shape = bs
	cs.position = Vector3(0, 1.5, 0)
	gate_body.add_child(cs)
	for sx: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(sx * hw, 0, 0)
		gn.add_child(hinge)
		var lk := K.new()
		var lw := hw - 0.05
		var mid := -sx * lw * 0.5
		lk.b(Vector3(lw, 0.1, 0.08), Vector3(mid, 0.35, 0), K.IRON)
		lk.b(Vector3(lw, 0.1, 0.08), Vector3(mid, 2.6, 0), K.IRON)
		lk.b(Vector3(lw, 0.08, 0.06), Vector3(mid, 1.5, 0), K.IRON)
		var bars := 9
		for i in bars:
			var bx := -sx * (0.15 + float(i) * (lw - 0.25) / float(bars - 1))
			lk.b(Vector3(0.05, 2.5 + (0.25 if i % 2 == 0 else 0.0), 0.05), Vector3(bx, 1.5 + (0.12 if i % 2 == 0 else 0.0), 0), K.RUST if i % 3 == 0 else K.IRON)
		lk.b(Vector3(0.12, 2.8, 0.12), Vector3(-sx * 0.06, 1.45, 0), K.IRON)
		lk.commit(hinge, "Leaf", 0.0)
		gate_leaves.append([hinge, 0.0, sx * deg_to_rad(-100.0)])
	# the chain and the padlock (hidden when unlocked)
	var ch := Node3D.new()
	ch.name = "Chain"
	gn.add_child(ch)
	var ck := K.new()
	for i in 7:
		var t2 := float(i) / 6.0
		ck.by(Vector3(0.14, 0.08, 0.03), Vector3(lerpf(-0.45, 0.45, t2), 1.45 - sin(t2 * PI) * 0.18, 0.09), 0.5 * float(i % 2), Color("#55585e"))
	ck.b(Vector3(0.2, 0.24, 0.08), Vector3(0, 1.18, 0.12), Color("#9a7b3a"))
	ck.commit(ch, "ChainMesh")
	Interactable.make(gn, gate_pos + xb.z * 1.4 + Vector3(0, 1.0, 0), 3.2, _gate_prompt, _gate_use, "GateUse")
	# a paw sign stands at the way in (the hunt seat's chip says the rest)
	var sg := K.new()
	sg.b(Vector3(0.12, 1.6, 0.12), Vector3(hw + 2.4, 0.8, 1.6), K.WOOD)
	sg.b(Vector3(0.9, 0.6, 0.05), Vector3(hw + 2.4, 1.6, 1.66), K.WOOD_OLD)
	sg.commit(gn, "PawSign")
	K.sign_text(gn, "Wild dogs\nstay together", Transform3D(Basis.IDENTITY, Vector3(hw + 2.4, 1.6, 1.7)), 26, Color("#2b2a28"))
	K.mark_road_gate(gn)


## One straight run of the old town fence: stone footing, iron railings, a post every 3 m, mended here and
## there with chain-link (Northlight's work), ivy and leaning sections. Colliders in 12 m pieces.
static func _fence_run(k: PlacesKit, a: Vector2, c: Vector2, seed_n: int) -> void:
	var d := c - a
	var ln := d.length()
	if ln < 0.5:
		return
	var dir := d / ln
	var yaw := atan2(-dir.y, dir.x)
	var bas := Basis(Vector3.UP, yaw)
	var cnt := maxi(1, int(ceil(ln / 3.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717 + seed_n
	var prev := Vector3.ZERO
	for i in cnt + 1:
		var p2 := a + dir * (ln * float(i) / float(cnt))
		var y := MapPlan.height(p2.x, p2.y)
		var p := Vector3(p2.x, y, p2.y)
		var lean := rng.randf_range(-0.06, 0.06)
		k.box(Vector3(0.16, 2.4, 0.16), Transform3D(bas.rotated(bas.x, lean), p + Vector3(0, 1.1, 0)), K.IRON)
		k.box(Vector3(0.2, 0.12, 0.2), Transform3D(bas, p + Vector3(0, 2.35, 0)), K.RUST)
		if i > 0:
			var mid := (prev + p) * 0.5
			var sl := prev.distance_to(p)
			var tilt := atan2(p.y - prev.y, Vector2(p.x - prev.x, p.z - prev.z).length())
			var sb := bas.rotated(bas.z, tilt)
			k.box(Vector3(sl, 0.45, 0.42), Transform3D(sb, mid + Vector3(0, 0.05, 0)), K.STONE_DARK)
			k.box(Vector3(sl, 0.1, 0.48), Transform3D(sb, mid + Vector3(0, 0.3, 0)), K.STONE)
			var kind := rng.randi() % 7
			if kind == 0:
				# chain-link patch (newer, grey)
				k.box(Vector3(sl - 0.1, 1.7, 0.03), Transform3D(sb, mid + Vector3(0, 1.25, 0)), Color("#8d939a"))
			else:
				k.box(Vector3(sl, 0.07, 0.07), Transform3D(sb, mid + Vector3(0, 0.95, 0)), K.IRON)
				k.box(Vector3(sl, 0.07, 0.07), Transform3D(sb, mid + Vector3(0, 2.05, 0)), K.IRON)
				var bars := 6
				for bi in bars:
					var t := (float(bi) + 0.5) / float(bars)
					var q := prev.lerp(p, t)
					var bent := 0.25 if kind == 1 and bi == 2 else 0.0
					k.box(Vector3(0.04, 1.25, 0.04), Transform3D(bas.rotated(bas.x, bent), q + Vector3(0, 1.5, 0)), K.IRON)
			if kind == 2 or kind == 4:
				k.ivy(mid + Vector3(0, 2.1, 0.0), yaw, sl * 0.8, 1.6, seed_n * 100 + i)
		prev = p
	# the last colliders: one per 12 m piece, covering the run exactly
	var pieces := maxi(1, int(ceil(ln / 12.0)))
	for pi in pieces:
		var t0 := float(pi) / float(pieces)
		var t1 := float(pi + 1) / float(pieces)
		var q0 := a + d * t0
		var q1 := a + d * t1
		var qm := (q0 + q1) * 0.5
		var y0 := MapPlan.height(q0.x, q0.y)
		var y1 := MapPlan.height(q1.x, q1.y)
		var ym := MapPlan.height(qm.x, qm.y)
		var lo := minf(minf(y0, y1), ym)
		var hi := maxf(maxf(y0, y1), ym)
		k.collider(Vector3(ln / float(pieces) + 0.3, hi - lo + 4.0, 0.5), Transform3D(bas, Vector3(qm.x, lo + (hi - lo + 4.0) * 0.5 - 1.0, qm.y)))


static func _gate_prompt(_p: Node) -> String:
	if PlacesExt.gate_open:
		return ""
	if not StoryExt.open("hb_gate"):
		return "Locked with a heavy chain. Hattie might know who has the key."
	return "E: Unlock the chain with Hattie's key"


static func _gate_use(_p: Node) -> void:
	if PlacesExt.gate_open:
		return
	if not StoryExt.open("hb_gate"):
		Events.toast.emit("The padlock is rusted shut. Somebody in town must have the key.")
		return
	Game.request("places_gate", [])


## Called on every PC when the state changes.
static func show_gate(open: bool, animate: bool) -> void:
	for lv: Array in gate_leaves:
		var h: Node3D = lv[0]
		if not is_instance_valid(h):
			continue
		var want: float = lv[2] if open else lv[1]
		if animate and h.is_inside_tree():
			h.create_tween().tween_property(h, "rotation:y", want, 2.2).set_trans(Tween.TRANS_SINE)
		else:
			h.rotation.y = want
	if is_instance_valid(gate_body):
		gate_body.process_mode = Node.PROCESS_MODE_DISABLED if open else Node.PROCESS_MODE_INHERIT
		(gate_body.get_child(0) as CollisionShape3D).disabled = open
	if root and root.has_node("Gate/Chain"):
		root.get_node("Gate/Chain").visible = not open


# ================================================================================ the square
static func _square() -> void:
	var f := MapPlan.feature("hb_square")
	var r: Array = f.get("rect", [1750.0, -1086.0, 48, 44])
	var x0 := float(r[0])
	var z0 := float(r[1])
	var w := float(r[2])
	var dd := float(r[3])
	var cx := x0 + w * 0.5
	var cz := z0 + dd * 0.5
	var y := MapPlan.height(cx, cz)
	square_mid = Vector3(cx, y, cz)
	var n := Node3D.new()
	n.name = "Square"
	root.add_child(n)
	n.position = square_mid
	var k := K.new()
	# cobbles: a darker paving with lighter stones, snow drifts at the edges
	k.b(Vector3(w - 4.0, 0.08, dd - 4.0), Vector3(0, 0.04, 0), Color("#7b7570"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in 120:
		var px := rng.randf_range(-w * 0.5 + 2.5, w * 0.5 - 2.5)
		var pz := rng.randf_range(-dd * 0.5 + 2.5, dd * 0.5 - 2.5)
		k.by(Vector3(0.5, 0.05, 0.4), Vector3(px, 0.09, pz), rng.randf() * PI, Color("#8f8984").darkened(rng.randf() * 0.15))
	for i in 10:
		k.drift(Vector3(rng.randf_range(-w * 0.45, w * 0.45), 0.05, (dd * 0.5 - 2.8) * (1.0 if i % 2 == 0 else -1.0)), Vector3(rng.randf_range(2.0, 4.0), 0.35, 1.2))
	# the bandstand in the middle: eight posts, a round roof fallen half in, a stone base
	var R := 4.6
	k.b(Vector3(R * 2.2, 0.6, R * 2.2), Vector3(0, 0.3, 0), K.STONE)
	k.b(Vector3(R * 2.0, 0.08, R * 2.0), Vector3(0, 0.64, 0), Color("#7a6858"))
	for i in 8:
		var a := TAU * float(i) / 8.0
		var tall := 3.2 if i != 3 else 1.6
		k.b(Vector3(0.22, tall, 0.22), Vector3(cos(a) * R, 0.64 + tall * 0.5, sin(a) * R), Color("#e6e1d6"))
		k.box(Vector3(R * 0.9, 0.12, 0.08), Transform3D(Basis(Vector3.UP, -a - PI * 0.5), Vector3(cos(a + PI / 8) * R * 0.92, 1.5, sin(a + PI / 8) * R * 0.92)), Color("#d8d2c4"))
	for i in 8:
		var a := TAU * float(i) / 8.0
		if i == 3 or i == 4:
			continue
		var p := Vector3(cos(a + PI / 8) * R * 0.55, 4.25, sin(a + PI / 8) * R * 0.55)
		k.box(Vector3(R * 1.0, 0.14, R * 0.75), Transform3D(Basis(Vector3.UP, -a - PI / 8 - PI * 0.5).rotated(Vector3.UP, 0).rotated(Vector3(cos(a + PI / 8 + PI * 0.5), 0, sin(a + PI / 8 + PI * 0.5)), 0.38), p), Color("#9b4a3a"))
	k.rubble(Vector3(R * 0.4, 0.7, R * 0.6), 1.6, 21, Color("#9b4a3a"))
	k.sapling(Vector3(-1.2, 0.68, -1.0), 2.6)
	# benches, a frozen fountain trough, an old notice board, broken market stalls, dark lamps
	for bi in 4:
		var a := TAU * float(bi) / 4.0 + PI / 4.0
		var p := Vector3(cos(a) * 12.0, 0, sin(a) * 12.0)
		var by_ := -a + PI * 0.5
		k.by(Vector3(1.8, 0.08, 0.45), p + Vector3(0, 0.45, 0), by_, K.WOOD_OLD)
		k.by(Vector3(1.8, 0.4, 0.07), p + Vector3(0, 0.75, 0) + Vector3(cos(a), 0, sin(a)) * 0.2, by_, K.WOOD_OLD)
		k.by(Vector3(1.6, 0.18, 0.4), p + Vector3(0, 0.56, 0), by_, K.SNOW)
		for lx: float in [-0.75, 0.75]:
			k.box(Vector3(0.1, 0.45, 0.4), Transform3D(Basis(Vector3.UP, by_), p + Basis(Vector3.UP, by_) * Vector3(lx, 0.22, 0.05)), K.IRON)
	k.b(Vector3(3.2, 0.7, 1.4), Vector3(-15.0, 0.35, 8.0), K.STONE)
	k.b(Vector3(2.9, 0.06, 1.1), Vector3(-15.0, 0.62, 8.0), Color("#cfe3ef"))
	k.b(Vector3(0.4, 1.6, 0.4), Vector3(-15.0, 1.3, 8.0), K.STONE_DARK)
	# notice board ("Hollowbrook comes back" later): two posts and a roofed board
	k.b(Vector3(0.14, 2.4, 0.14), Vector3(13.0, 1.2, -9.0), K.WOOD)
	k.b(Vector3(0.14, 2.4, 0.14), Vector3(15.6, 1.2, -9.0), K.WOOD)
	k.b(Vector3(2.8, 1.4, 0.08), Vector3(14.3, 1.6, -9.0), K.WOOD_OLD)
	k.by(Vector3(3.2, 0.1, 0.7), Vector3(14.3, 2.45, -9.0), 0.0, K.SLATE)
	for s in 3:
		var sx := -12.0 + float(s) * 5.0
		var sz := -15.5
		k.b(Vector3(0.12, 2.2, 0.12), Vector3(sx - 1.6, 1.1, sz - 0.8), K.WOOD_OLD)
		k.b(Vector3(0.12, 2.2 if s != 1 else 1.0, 0.12), Vector3(sx + 1.6, 1.1 if s != 1 else 0.5, sz - 0.8), K.WOOD_OLD)
		k.b(Vector3(0.12, 1.9, 0.12), Vector3(sx - 1.6, 0.95, sz + 0.8), K.WOOD_OLD)
		k.b(Vector3(0.12, 1.9, 0.12), Vector3(sx + 1.6, 0.95, sz + 0.8), K.WOOD_OLD)
		k.b(Vector3(3.4, 0.08, 1.6), Vector3(sx, 0.9, sz), K.WOOD)
		if s != 1:
			k.box(Vector3(3.6, 0.06, 2.0), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(sx, 2.1, sz)), Color("#8a3a34") if s == 0 else Color("#3a5a7a"))
	k.commit(n, "Square", 0.0)
	K.sign_text(n, "HOLLOWBROOK\nTOWN NOTICES", Transform3D(Basis.IDENTITY, Vector3(14.3, 2.0, -8.95)), 30, Color("#efe6cf"))
	PlacesExt.add_search(n.global_transform * Vector3(-12.0, 1.0, -15.5), "the old market stall")
	PlacesExt.add_search(n.global_transform * Vector3(3.0, 1.0, -15.5), "a stall's crates")
	_lamps_round(n, w, dd)


static func _lamps_round(n: Node3D, w: float, dd: float) -> void:
	var k := K.new()
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var p := Vector3(cos(a) * (w * 0.5 - 1.5), 0, sin(a) * (dd * 0.5 - 1.5))
		var lean := 0.12 if i == 2 else 0.0
		var bas := Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), lean)
		k.box(Vector3(0.16, 3.6, 0.16), Transform3D(bas, p + bas * Vector3(0, 1.8, 0)), K.IRON)
		k.box(Vector3(0.4, 0.5, 0.4), Transform3D(bas, p + bas * Vector3(0, 3.8, 0)), Color("#3a3d42"))
		if i % 2 == 0:
			town_glow.append(n.global_transform * (p + bas * Vector3(0, 3.8, 0)))
	k.commit(n, "SquareLamps", 0.0)


# ================================================================================ the schoolhouse
## 51 Hollow Street. One big classroom behind a small porch, a bell cupola with no bell, half the roof fallen in
## over the back corner. The door is locked: Grandpa's brass key "H.S." opens it. Inside: desks in rows, the
## blackboard, the stove, the teacher's desk, and the Winter Star Club's cupboard.
static func _school(n: Node3D) -> void:
	var k := K.new()
	var X := 9.0
	var Z0 := -6.0
	var Z1 := 4.5
	var H := 4.2
	var th := 0.3
	var col := Color("#a3927a")      # weathered clapboard
	var inside := Color("#c8b48f")
	var mid := Vector2(0, (Z0 + Z1) * 0.5)
	# floor and footing
	k.b(Vector3(X * 2 + 0.6, 0.6, Z1 - Z0 + 0.6), Vector3(0, -0.2, (Z0 + Z1) * 0.5), K.STONE_DARK, false, true)
	k.b(Vector3(X * 2 - 0.2, 0.05, Z1 - Z0 - 0.2), Vector3(0, 0.12, (Z0 + Z1) * 0.5), Color("#7b6450"), true)
	# walls: front has the porch opening and two windows each side; back three windows; sides two
	var front_holes := [[X - 1.0, X + 1.0, 0.0, 2.6], [2.0, 3.6, 1.0, 2.8], [5.0, 6.6, 1.0, 2.8], [11.4, 13.0, 1.0, 2.8], [14.4, 16.0, 1.0, 2.8]]
	var back_holes := [[2.5, 4.3, 1.0, 3.0], [8.1, 9.9, 1.0, 3.0], [13.7, 15.5, 1.0, 3.0]]
	var side_holes := [[2.2, 3.8, 1.0, 2.9], [6.7, 8.3, 1.0, 2.9]]
	var rot := func(u: float) -> float: return H if u < 12.0 else H - (u - 12.0) * 0.35
	k.wall(Vector2(-X, Z1), Vector2(X, Z1), 0.15, H, th, col, front_holes, inside, Callable(), mid)
	var keep_back := func(u: float) -> float: return H if u > 6.0 else H - (6.0 - u) * 0.3
	k.wall(Vector2(X, Z0), Vector2(-X, Z0), 0.15, H, th, col, back_holes, inside, keep_back, mid)
	k.wall(Vector2(-X, Z0), Vector2(-X, Z1), 0.15, H, th, col, side_holes, inside, Callable(), mid)
	k.wall(Vector2(X, Z1), Vector2(X, Z0), 0.15, H, th, col, side_holes, inside, rot, mid)
	# windows: broken panes, a few boarded
	for i in front_holes.size():
		var hl: Array = front_holes[i]
		if i == 0:
			continue
		var u := (float(hl[0]) + float(hl[1])) * 0.5
		k.window(Vector3(-X + u, 0.15 + 1.9, Z1), 0.0, 1.6, 1.8, th, "boarded" if i == 2 else "broken")
	for i in back_holes.size():
		var hl: Array = back_holes[i]
		var u := (float(hl[0]) + float(hl[1])) * 0.5
		k.window(Vector3(X - u, 0.15 + 2.0, Z0), PI, 1.8, 2.0, th, "broken")
	for sx: float in [-1.0, 1.0]:
		for hl: Array in side_holes:
			var u := (float(hl[0]) + float(hl[1])) * 0.5
			k.window(Vector3(sx * X, 0.15 + 1.95, Z0 + u if sx < 0 else Z1 - u), PI * 0.5, 1.6, 1.9, th, "broken")
	# forty winters on the walls: gaps where boards fell, stains at the foot, drifts against them
	k.weather(Vector3(0, 0.15, Z1 + th * 0.5), 0.0, X * 2.0, H, 1, [[-1.0, 1.0, 0.0, 2.6], [-7.0, -5.4, 1.0, 2.8], [-4.0, -2.4, 1.0, 2.8], [2.4, 4.0, 1.0, 2.8], [5.4, 7.0, 1.0, 2.8]], false)
	k.weather(Vector3(-X - th * 0.5, 0.15, (Z0 + Z1) * 0.5), -PI * 0.5, Z1 - Z0, H, 2, [[-3.0, -1.4, 1.0, 2.9], [1.5, 3.1, 1.0, 2.9]])
	k.weather(Vector3(X + th * 0.5, 0.15, (Z0 + Z1) * 0.5), PI * 0.5, Z1 - Z0, H - 1.0, 3, [[-3.1, -1.5, 1.0, 2.9], [1.4, 3.0, 1.0, 2.9]])
	# the roof: slate on a ridge along X, fallen in over the right back
	k.roof(0, (Z0 + Z1) * 0.5, X * 2, Z1 - Z0, 0.15 + H, 2.6, 0.5, K.SLATE, [[3.0, 8.2]])
	k.rubble(Vector3(5.6, 0.15, -2.0), 1.9, 3, K.SLATE)
	k.beam(Vector3(3.5, 0.2, -4.5), Vector3(7.5, 3.2, -0.5), 0.22, K.WOOD_OLD, true)
	k.drift(Vector3(5.5, 0.15, -1.0), Vector3(3.6, 0.3, 3.4))
	k.sapling(Vector3(6.6, 0.15, -3.4), 2.4)
	# the porch with its door frame; the door itself is its own node
	k.b(Vector3(3.6, 0.3, 2.4), Vector3(0, 0.0, Z1 + 1.2), K.STONE, false, true)
	for sx: float in [-1.0, 1.0]:
		k.b(Vector3(0.22, 3.0, 0.22), Vector3(sx * 1.6, 1.6, Z1 + 2.2), Color("#e3dccd"))
	k.box(Vector3(4.0, 0.14, 2.8), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, 3.35, Z1 + 1.3)), K.SLATE)
	k.b(Vector3(2.4, 0.5, 0.06), Vector3(0, 3.0, Z1 + 0.2), Color("#2f4a3a"))
	# the bell cupola on the ridge: four posts and a pointed cap, empty
	for cx_: float in [-0.7, 0.7]:
		for cz_: float in [-0.7, 0.7]:
			k.b(Vector3(0.14, 1.6, 0.14), Vector3(cx_, H + 2.6 + 0.9, mid.y + cz_), Color("#e3dccd"))
	k.b(Vector3(1.8, 0.2, 1.8), Vector3(0, H + 2.6 + 0.2, mid.y), K.WOOD)
	k.box(Vector3(1.9, 1.0, 1.9), Transform3D(Basis(Vector3.UP, PI / 4), Vector3(0, H + 2.6 + 2.0, mid.y)), K.SLATE)
	# inside: twelve desks are the art seat's model (one multimesh); the blackboard, stove, teacher's desk
	var desks: Array = []
	for row in 3:
		for c in 4:
			if row == 2 and c == 3:
				continue   # the fallen corner
			desks.append(Transform3D(Basis(Vector3.UP, PI + (0.18 if (row + c) % 3 == 0 else 0.0)), Vector3(-6.0 + float(c) * 2.6, 0.15, -3.6 + float(row) * 2.2)))
	PlacesExt.multi(n, ART + "furn_school_desk.glb", desks, 0.0)
	# (desks face the blackboard on the left wall: turned so their benches look at -X)
	k.b(Vector3(0.08, 1.3, 2.6), Vector3(-X + 0.2, 2.1, -0.75), Color("#2d3b33"), true)
	k.b(Vector3(0.12, 0.08, 2.8), Vector3(-X + 0.25, 1.42, -0.75), K.WOOD, true)
	K.sign_text(n, "Winter Star Club\nmeets Fridays!", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-X + 0.26, 2.2, -0.75)), 30, Color("#e9ecef"))
	PlacesExt.model_at(n, ART + "furn_wood_stove.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(X - 1.0, 0.15, 2.2)))
	PlacesExt.model_at(n, ART + "furn_desk.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-X + 2.0, 0.15, 2.0)))
	PlacesExt.model_at(n, ART + "furn_wall_clock.glb", Transform3D(Basis.IDENTITY, Vector3(-2.8, 0.15, Z0 + 0.17)))
	PlacesExt.model_at(n, ART + "furn_bookshelf.glb", Transform3D(Basis.IDENTITY, Vector3(7.6, 0.15, Z0 + 0.45)))
	PlacesExt.model_at(n, ART + "furn_coat_hooks.glb", Transform3D(Basis(Vector3.UP, PI), Vector3(-3.6, 0.15, Z1 - 0.17)))
	PlacesExt.model_at(n, ART + "furn_rocking_horse.glb", Transform3D(Basis(Vector3.UP, -0.7), Vector3(4.5, 0.15, 3.4)))
	# the club cupboard on the back wall, right of the clock: tall, dark, a padlock; its door is a node
	var cb := Vector3(3.2, 0.15, Z0 + 0.45)
	k.b(Vector3(1.4, 2.3, 0.06), cb + Vector3(0, 1.15, -0.32), K.WOOD_DARK, true, true)
	for sx2: float in [-0.67, 0.67]:
		k.b(Vector3(0.06, 2.3, 0.7), cb + Vector3(sx2, 1.15, 0), K.WOOD_DARK, true, true)
	k.b(Vector3(1.4, 0.08, 0.7), cb + Vector3(0, 0.08, 0), K.WOOD_DARK, true)
	k.b(Vector3(1.3, 0.05, 0.6), cb + Vector3(0, 0.75, 0.0), K.WOOD, true)
	k.b(Vector3(1.6, 0.12, 0.8), cb + Vector3(0, 2.36, 0), K.WOOD, true)
	# what the boys kept: a tin star, a stack of comics, a jar of marbles
	k.b(Vector3(0.4, 0.12, 0.3), cb + Vector3(-0.35, 0.84, 0.0), Color("#c94f3a"), true)
	k.b(Vector3(0.18, 0.22, 0.18), cb + Vector3(0.35, 0.89, 0.0), Color("#8fb3c9"), true)
	cupboard_door = Node3D.new()
	cupboard_door.name = "ClubCupboardDoor"
	cupboard_door.position = cb + Vector3(-0.69, 0, 0.37)
	n.add_child(cupboard_door)
	var dk := K.new()
	dk.b(Vector3(1.3, 2.1, 0.05), Vector3(0.65, 1.12, 0), Color("#5a4232"), true)
	dk.b(Vector3(0.9, 0.5, 0.02), Vector3(0.65, 1.6, 0.03), Color("#c9b78f"), true)
	dk.commit(cupboard_door, "Door")
	K.sign_text(cupboard_door, "W.S.C.\nprivate!", Transform3D(Basis.IDENTITY, Vector3(0.65, 1.6, 0.05)), 22, Color("#3a2a20"))
	# the drawing and the note inside (seen when the door is open)
	k.b(Vector3(0.95, 0.75, 0.02), cb + Vector3(0, 1.6, -0.28), Color("#efe6cf"), true)
	k.b(Vector3(0.32, 0.22, 0.02), cb + Vector3(0.36, 1.28, -0.27), Color("#f6efdc"), true)
	for r in 5:
		k.box(Vector3(0.34, 0.035, 0.01), Transform3D(Basis(Vector3(0, 0, 1), float(r) * TAU / 5.0), cb + Vector3(-0.05, 1.7, -0.265)), Color("#c8902a"), true)
	Interactable.make(n, n.global_transform * (cb + Vector3(0, 1.0, 1.1)), 2.2, _cupboard_prompt, _cupboard_use, "CupboardUse")
	# the front door: locked until the brass key
	school_door = Node3D.new()
	school_door.name = "SchoolDoor"
	school_door.position = Vector3(-1.0, 0.15, Z1)
	n.add_child(school_door)
	var sd := K.new()
	sd.b(Vector3(2.0, 2.55, 0.08), Vector3(1.0, 1.28, 0), Color("#41604c"))
	sd.b(Vector3(0.12, 0.12, 0.12), Vector3(1.75, 1.2, 0.08), Color("#b08d3a"))
	sd.commit(school_door, "Door")
	school_door_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.0, 2.6, 0.2)
	cs.shape = bs
	cs.position = Vector3(1.0, 1.3, 0)
	school_door_body.add_child(cs)
	school_door.add_child(school_door_body)
	Interactable.make(n, n.global_transform * Vector3(0, 1.0, Z1 + 1.6), 2.6, _school_door_prompt, _school_door_use, "SchoolDoorUse")
	k.commit(n, "School", 0.0)
	K.light(n, Vector3(0, 3.0, -1.0), Color("#bcd2ff"), 0.25, 9.0, true)   # cold daylight through the hole
	# search spots: teacher's desk, the stove's wood box, the coat corner, the bookshelf
	PlacesExt.add_search(n.global_transform * Vector3(-X + 2.0, 0.9, 2.0), "the teacher's desk")
	PlacesExt.add_search(n.global_transform * Vector3(X - 1.0, 0.6, 3.3), "the stove's wood box")
	PlacesExt.add_search(n.global_transform * Vector3(-3.6, 1.0, Z1 - 0.6), "the coat corner")
	PlacesExt.add_search(n.global_transform * Vector3(7.6, 1.0, Z0 + 1.0), "the bookshelf")
	# a school sign by the street
	var sk := K.new()
	sk.b(Vector3(0.14, 1.8, 0.14), Vector3(-5.0, 0.9, 7.6), K.WOOD)
	sk.b(Vector3(0.14, 1.8, 0.14), Vector3(-2.6, 0.9, 7.6), K.WOOD)
	sk.b(Vector3(2.8, 0.7, 0.08), Vector3(-3.8, 1.6, 7.6), Color("#e0d7c2"))
	sk.commit(n, "SchoolSign")
	K.sign_text(n, "HOLLOWBROOK SCHOOL", Transform3D(Basis.IDENTITY, Vector3(-3.8, 1.6, 7.65)), 34, Color("#2f3a4a"))


static func _school_door_prompt(_p: Node) -> String:
	if PlacesExt.school_open:
		return ""
	return "E: Unlock the door with the brass key \"H.S.\""


static func _school_door_use(_p: Node) -> void:
	if not PlacesExt.school_open:
		Game.request("places_school", [])


static func _cupboard_prompt(_p: Node) -> String:
	if not PlacesExt.school_open:
		return ""
	if PlacesExt.cupboard_open:
		return "E: Read the Winter Star Club's drawing again"
	return "E: Open the club cupboard"


static func _cupboard_use(_p: Node) -> void:
	if PlacesExt.cupboard_open:
		PlacesExt.read_note("star_plan")
		return
	Game.request("places_cupboard", [])


static func show_school(door_open: bool, cup_open: bool, animate: bool) -> void:
	if is_instance_valid(school_door):
		var want := deg_to_rad(-105.0) if door_open else 0.0
		if animate and school_door.is_inside_tree():
			school_door.create_tween().tween_property(school_door, "rotation:y", want, 1.2).set_trans(Tween.TRANS_SINE)
		else:
			school_door.rotation.y = want
		if is_instance_valid(school_door_body):
			(school_door_body.get_child(0) as CollisionShape3D).disabled = door_open
	if is_instance_valid(cupboard_door):
		var w2 := deg_to_rad(110.0) if cup_open else 0.0
		if animate and cupboard_door.is_inside_tree():
			cupboard_door.create_tween().tween_property(cupboard_door, "rotation:y", w2, 0.8)
		else:
			cupboard_door.rotation.y = w2


# ================================================================================ the Thistle workshop
## 6 Mill Row. Grandpa's family mended half the town here: a brick workshop with a big sliding door (stuck half
## open), skylights, two workbenches, an engine on a stand, a propeller on the wall, and the flight chart on the
## drafting table.
static func _workshop(n: Node3D) -> void:
	var k := K.new()
	var X := 10.0
	var Z0 := -7.5
	var Z1 := 6.5
	var H := 5.0
	var th := 0.36
	var mid := Vector2(0, (Z0 + Z1) * 0.5)
	var inside := Color("#9c7b66")
	k.b(Vector3(X * 2 + 0.6, 0.6, Z1 - Z0 + 0.6), Vector3(0, -0.2, mid.y), K.STONE_DARK, false, true)
	k.b(Vector3(X * 2 - 0.2, 0.05, Z1 - Z0 - 0.2), Vector3(0, 0.12, mid.y), Color("#6b625a"), true)
	var front_holes := [[6.0, 11.0, 0.0, 3.8], [13.0, 14.0, 0.0, 2.3], [1.5, 4.5, 1.2, 3.4], [15.5, 18.5, 1.2, 3.4]]
	k.wall(Vector2(-X, Z1), Vector2(X, Z1), 0.15, H, th, K.BRICK, front_holes, inside, Callable(), mid)
	k.wall(Vector2(X, Z0), Vector2(-X, Z0), 0.15, H, th, K.BRICK, [[3.0, 6.0, 1.2, 3.4], [8.5, 11.5, 1.2, 3.4], [14.0, 17.0, 1.2, 3.4]], inside, Callable(), mid)
	k.wall(Vector2(-X, Z0), Vector2(-X, Z1), 0.15, H, th, K.BRICK, [[4.0, 6.5, 1.2, 3.4], [8.5, 11.0, 1.2, 3.4]], inside, Callable(), mid)
	var keep_side := func(u: float) -> float: return H if u < 8.0 else maxf(1.4, H - (u - 8.0) * 0.55)
	k.wall(Vector2(X, Z1), Vector2(X, Z0), 0.15, H, th, K.BRICK, [[4.0, 6.5, 1.2, 3.4]], inside, keep_side, mid)
	for hl: Array in [[1.5, 4.5], [15.5, 18.5]]:
		k.window(Vector3(-X + (float(hl[0]) + float(hl[1])) * 0.5, 0.15 + 2.3, Z1), 0.0, 3.0, 2.2, th, "broken")
	for hl: Array in [[3.0, 6.0], [8.5, 11.5], [14.0, 17.0]]:
		k.window(Vector3(X - (float(hl[0]) + float(hl[1])) * 0.5, 0.15 + 2.3, Z0), PI, 3.0, 2.2, th, "dark" if hl[0] == 8.5 else "broken")
	k.weather(Vector3(0, 0.15, Z1 + th * 0.5), 0.0, X * 2.0, H, 21, [[-4.0, 1.0, 0.0, 3.8], [3.0, 4.0, 0.0, 2.3], [-8.5, -5.5, 1.2, 3.4], [5.5, 8.5, 1.2, 3.4]], false)
	k.weather(Vector3(-X - th * 0.5, 0.15, mid.y), -PI * 0.5, Z1 - Z0, H, 22, [[-3.0, -0.5, 1.2, 3.4], [1.5, 4.0, 1.2, 3.4]])
	# the big sliding door, stuck half open on its rail
	k.b(Vector3(6.0, 0.16, 0.16), Vector3(-X + 8.5, 4.15, Z1 + 0.3), K.IRON)
	k.b(Vector3(2.6, 3.7, 0.12), Vector3(-X + 7.3, 2.0, Z1 + 0.32), Color("#5a6b5a"), false, true)
	# sawtooth roof with skylights, one bay fallen in
	for i in 4:
		var x0 := -X + float(i) * 5.0
		if i == 3:
			k.rubble(Vector3(x0 + 2.5, 0.15, -1.5), 2.0, 7, K.SLATE)
			k.drift(Vector3(x0 + 2.5, 0.15, 0.0), Vector3(3.6, 0.35, 4.0))
			k.beam(Vector3(x0 + 0.5, 0.3, -4.0), Vector3(x0 + 4.0, H, 2.0), 0.24, K.WOOD_OLD, true)
			continue
		k.box(Vector3(5.1, 0.18, Z1 - Z0 + 0.6), Transform3D(Basis(Vector3(0, 0, 1), 0.38), Vector3(x0 + 2.4, 0.15 + H + 0.95, mid.y)), K.SLATE, false, true)
		k.box(Vector3(0.1, 1.6, Z1 - Z0 - 0.6), Transform3D(Basis.IDENTITY, Vector3(x0 + 4.95, 0.15 + H + 1.0, mid.y)), Color("#6f8494"), true)
	k.b(Vector3(X * 2 + 0.6, 0.4, 0.5), Vector3(0, 0.15 + H + 0.2, Z1), K.BRICK.darkened(0.1))
	k.b(Vector3(X * 2 + 0.6, 0.4, 0.5), Vector3(0, 0.15 + H + 0.2, Z0), K.BRICK.darkened(0.1))
	# the faded sign over the door
	k.b(Vector3(7.0, 1.0, 0.1), Vector3(-X + 8.5, 4.75, Z1 + 0.25), Color("#d9cdb2"))
	K.sign_text(n, "THISTLE & SONS\nREPAIRS - ENGINES - CLOCKS", Transform3D(Basis.IDENTITY, Vector3(-X + 8.5, 4.75, Z1 + 0.31)), 44, Color("#6b2f2a"))
	# inside: two benches, the engine on its stand, a propeller on the wall, the drafting table with the chart
	PlacesExt.model_at(n, ART + "furn_workbench.glb", Transform3D(Basis(Vector3.UP, PI), Vector3(-6.0, 0.15, Z0 + 0.6)))
	PlacesExt.model_at(n, ART + "furn_workbench.glb", Transform3D(Basis(Vector3.UP, PI), Vector3(-2.0, 0.15, Z0 + 0.6)))
	PlacesExt.model_at(n, ART + "furn_old_shop_sign.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(X - 0.2, 0.15, 0.0)))
	PlacesExt.model_at(n, ART + "furn_grandfather_clock.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-X + 0.4, 0.15, -3.0)))
	k.b(Vector3(1.2, 0.9, 0.8), Vector3(2.0, 0.6, -2.0), K.IRON, true, true)
	k.b(Vector3(0.9, 0.7, 0.7), Vector3(2.0, 1.4, -2.0), Color("#5d6166"), true)
	for c in 4:
		k.b(Vector3(0.18, 0.3, 0.18), Vector3(1.7 + float(c % 2) * 0.6, 1.9, -2.2 + float(c / 2) * 0.4), Color("#8a8f96"), true)
	k.b(Vector3(0.12, 2.6, 0.3), Vector3(-X + 0.3, 3.0, 2.5), Color("#7a5a3a"), true)
	k.box(Vector3(0.1, 2.6, 0.26), Transform3D(Basis(Vector3.RIGHT, 1.25), Vector3(-X + 0.32, 3.0, 2.5)), Color("#7a5a3a"), true)
	k.b(Vector3(0.18, 0.4, 0.4), Vector3(-X + 0.3, 3.0, 2.5), Color("#a0a4aa"), true)
	# drafting table under the good window
	var dt := Vector3(5.5, 0.15, 3.6)
	k.b(Vector3(0.08, 0.95, 0.08), dt + Vector3(-0.7, 0.47, -0.45), K.WOOD_DARK, true)
	k.b(Vector3(0.08, 0.95, 0.08), dt + Vector3(0.7, 0.47, -0.45), K.WOOD_DARK, true)
	k.b(Vector3(0.08, 1.1, 0.08), dt + Vector3(-0.7, 0.55, 0.45), K.WOOD_DARK, true)
	k.b(Vector3(0.08, 1.1, 0.08), dt + Vector3(0.7, 0.55, 0.45), K.WOOD_DARK, true)
	k.box(Vector3(1.6, 0.05, 1.1), Transform3D(Basis(Vector3.RIGHT, -0.25), dt + Vector3(0, 1.08, 0)), K.WOOD, true, true)
	chart_node = PlacesExt.model_at(n, ART + "story_flight_chart.glb", Transform3D(Basis(Vector3.RIGHT, -0.25), dt + Vector3(0, 1.13, 0)))
	Interactable.make(n, n.global_transform * (dt + Vector3(0, 1.0, -1.2)), 2.2, _chart_prompt, _chart_use, "ChartUse")
	# Barnaby's list pinned above: "spares for the Swallow"
	k.b(Vector3(0.5, 0.65, 0.02), Vector3(5.5, 2.4, Z1 - 0.2), Color("#f3ead2"), true)
	K.sign_text(n, "spares for\nthe Swallow,\nif Juno\never asks\n- B.", Transform3D(Basis(Vector3.UP, PI), Vector3(5.5, 2.4, Z1 - 0.22)), 18, Color("#2b3a8c"))
	k.ivy(Vector3(X + 0.2, H, 2.0), PI * 0.5, 4.0, 3.4, 11)
	k.ivy(Vector3(-X + 2.0, H, Z1 + 0.2), 0.0, 3.0, 2.6, 12)
	k.sapling(Vector3(7.5, 0.15, -1.5), 3.0)
	k.commit(n, "Workshop", 0.0)
	PlacesExt.add_search(n.global_transform * Vector3(-6.0, 1.0, Z0 + 1.2), "the tool chest")
	PlacesExt.add_search(n.global_transform * Vector3(-2.0, 1.0, Z0 + 1.2), "the bench drawers")
	PlacesExt.add_search(n.global_transform * Vector3(2.0, 1.0, -0.9), "the engine stand")
	PlacesExt.add_search(n.global_transform * Vector3(X - 1.0, 1.0, -5.0), "a crate of spares")
	k = K.new()
	k.b(Vector3(1.1, 0.7, 0.8), Vector3(X - 1.0, 0.5, -5.6), K.WOOD_OLD, true, true)
	k.b(Vector3(1.0, 0.6, 0.7), Vector3(X - 1.1, 1.15, -5.6), K.WOOD, true)
	k.commit(n, "WorkshopCrates")


static func _chart_prompt(_p: Node) -> String:
	if PlacesExt.chart_taken:
		return "E: Look at Grandpa's flight chart again"
	return "E: Look at the chart on the drafting table"


static func _chart_use(_p: Node) -> void:
	if PlacesExt.chart_taken:
		PlacesExt.read_note("flight_chart")
		return
	Game.request("places_chart", [])


# ================================================================================ the clock tower
## 52 Hollow Street, the far east end. The old town hall with its clock tower; the Winter Star's iron frame
## still stands on the top. The only warm light in town burns up here. A ladder inside goes to the belfry,
## where the clockwork waits behind the louvres, and a hand crane hangs over the street side.
const TW := 3.2          # half width of the tower
const T_TOP := 21.0      # the platform on the top
const T_BELL := 16.5     # belfry floor
static func _tower(n: Node3D) -> void:
	var k := K.new()
	var hx := 8.5
	var Z0 := -7.0
	var Z1 := 2.0
	var H := 6.0
	var th := 0.4
	var mid := Vector2(0, (Z0 + Z1) * 0.5)
	var inside := Color("#b7a586")
	var col := Color("#a99a83")
	# the hall behind (roofless, the tower in front of it on the street side)
	k.b(Vector3(hx * 2 + 0.6, 0.6, Z1 - Z0 + 0.6), Vector3(0, -0.2, mid.y), K.STONE_DARK, false, true)
	k.b(Vector3(hx * 2 - 0.2, 0.05, Z1 - Z0 - 0.2), Vector3(0, 0.12, mid.y), Color("#6e6155"), true)
	var keep_hall := func(u: float) -> float: return maxf(2.0, H - absf(sin(u * 0.7)) * 2.5)
	k.wall(Vector2(-hx, Z1), Vector2(-TW, Z1), 0.15, H, th, col, [[1.5, 3.5, 1.2, 4.0]], inside, keep_hall, mid)
	k.wall(Vector2(TW, Z1), Vector2(hx, Z1), 0.15, H, th, col, [[1.5, 3.5, 1.2, 4.0]], inside, keep_hall, mid)
	k.wall(Vector2(hx, Z0), Vector2(-hx, Z0), 0.15, H, th, col, [[3.0, 5.0, 1.2, 4.0], [7.5, 9.5, 0.0, 3.0], [12.0, 14.0, 1.2, 4.0]], inside, keep_hall, mid)
	k.wall(Vector2(-hx, Z0), Vector2(-hx, Z1), 0.15, H, th, col, [[3.5, 5.5, 1.2, 4.0]], inside, keep_hall, mid)
	k.wall(Vector2(hx, Z1), Vector2(hx, Z0), 0.15, H, th, col, [[3.5, 5.5, 1.2, 4.0]], inside, keep_hall, mid)
	k.rubble(Vector3(-4.0, 0.15, -3.0), 2.2, 13)
	k.rubble(Vector3(4.5, 0.15, -4.5), 1.6, 14)
	k.sapling(Vector3(-5.5, 0.15, -5.0), 3.4)
	k.sapling(Vector3(5.0, 0.15, -2.0), 2.2)
	k.drift(Vector3(1.0, 0.15, -3.5), Vector3(5.0, 0.3, 4.0))
	# the tower: stone, front face on the street (+Z), door at the bottom, clock faces, louvred belfry
	var tz := Z1 + TW - 0.4
	var tc := Vector2(0, tz)
	for side in 4:
		var a2: Vector2
		var c2: Vector2
		match side:
			0:
				a2 = Vector2(-TW, tz + TW)
				c2 = Vector2(TW, tz + TW)
			1:
				a2 = Vector2(TW, tz + TW)
				c2 = Vector2(TW, tz - TW)
			2:
				a2 = Vector2(TW, tz - TW)
				c2 = Vector2(-TW, tz - TW)
			_:
				a2 = Vector2(-TW, tz - TW)
				c2 = Vector2(-TW, tz + TW)
		var holes: Array = [[TW - 0.7, TW + 0.7, 9.0, 10.6], [TW - 1.6, TW + 1.6, T_BELL + 0.3, T_BELL + 3.3]]
		if side == 0:
			holes.append([TW - 0.9, TW + 0.9, 0.0, 2.8])
			holes.append([TW - 0.6, TW + 0.6, 4.5, 6.2])
		if side == 2:
			holes.append([TW - 0.9, TW + 0.9, 0.0, 2.8])   # into the hall
		k.wall(a2, c2, 0.15, T_TOP - 0.15, 0.5, Color("#8c7d6c"), holes, Color("#b9ab93"), Callable(), tc)
	# lighter quoins up the corners
	for cxq: float in [-TW, TW]:
		for czq: float in [tz - TW, tz + TW]:
			for qi in 18:
				var qy := 0.6 + float(qi) * 1.15
				var big := qi % 2 == 0
				k.b(Vector3(0.7 if big else 0.45, 0.5, 0.45 if big else 0.7), Vector3(cxq + signf(cxq) * 0.02, qy, czq + signf(czq - tz) * 0.02), Color("#b8ab97"))
	# cornices, clock faces (dial, hands stopped at twenty to eight), the belfry louvres
	for lvl: float in [8.6, T_BELL, T_TOP]:
		k.b(Vector3(TW * 2 + 0.6, 0.3, TW * 2 + 0.6), Vector3(0, lvl, tz), K.STONE)
	for side in 4:
		var yaw := float(side) * PI * 0.5
		var bas := Basis(Vector3.UP, yaw)
		var out := bas * Vector3(0, 0, TW + 0.27)
		k.box(Vector3(2.2, 2.2, 0.1), Transform3D(bas, Vector3(0, 12.6, tz) + out), Color("#efe6cf"))
		k.box(Vector3(2.4, 2.4, 0.06), Transform3D(bas, Vector3(0, 12.6, tz) + out - bas.z * 0.04), Color("#3b3f45"))
		k.box(Vector3(0.08, 0.75, 0.04), Transform3D(bas * Basis(Vector3(0, 0, 1), deg_to_rad(-120.0)), Vector3(0, 12.6, tz) + out + bas.z * 0.06 + bas * (Basis(Vector3(0, 0, 1), deg_to_rad(-120.0)) * Vector3(0, 0.37, 0))), Color("#2b2a28"))
		k.box(Vector3(0.1, 0.55, 0.04), Transform3D(bas * Basis(Vector3(0, 0, 1), deg_to_rad(-240.0)), Vector3(0, 12.6, tz) + out + bas.z * 0.07 + bas * (Basis(Vector3(0, 0, 1), deg_to_rad(-240.0)) * Vector3(0, 0.27, 0))), Color("#2b2a28"))
		for li in 6:
			k.box(Vector3(3.0, 0.08, 0.4), Transform3D(bas * Basis(Vector3.RIGHT, -0.6), Vector3(0, T_BELL + 0.7 + float(li) * 0.45, tz) + bas * Vector3(0, 0, TW - 0.05)), K.WOOD_DARK)
		# the lower window glows: the only warm light in Hollowbrook
		if side == 0:
			k.lit(Vector3(1.0, 1.5, 0.05), Transform3D(bas, Vector3(0, 0.15 + 5.35, tz) + bas * Vector3(0, 0, TW - 0.1)), K.WARM)
	k.b(Vector3(TW * 2 + 0.2, 0.25, TW * 2 + 0.2), Vector3(0, T_BELL, tz), K.WOOD, true, true)
	for side in 4:   # nobody walks out of the belfry through the louvres
		var cb := Basis(Vector3.UP, float(side) * PI * 0.5)
		k.collider(Vector3(TW * 2.0, 3.2, 0.3), Transform3D(cb, Vector3(0, T_BELL + 1.8, tz) + cb * Vector3(0, 0, TW - 0.1)))
	k.b(Vector3(TW * 2 + 0.6, 0.35, TW * 2 + 0.6), Vector3(0, T_TOP + 0.25, tz), K.STONE_DARK, false, true)
	k.b(Vector3(TW * 2 - 0.2, 0.06, TW * 2 - 0.2), Vector3(0, T_TOP + 0.45, tz), K.SNOW)
	# a parapet round the top
	for side in 4:
		var bas := Basis(Vector3.UP, float(side) * PI * 0.5)
		k.box(Vector3(TW * 2 + 0.6, 0.9, 0.25), Transform3D(bas, Vector3(0, T_TOP + 0.85, tz) + bas * Vector3(0, 0, TW + 0.18)), K.STONE, false, true)
	# inside the tower at the bottom: a lantern on a crate, a chair, the ladder
	k.b(Vector3(0.6, 0.6, 0.6), Vector3(1.6, 0.45, tz - 1.4), K.WOOD, true)
	k.lit(Vector3(0.2, 0.3, 0.2), Transform3D(Basis.IDENTITY, Vector3(1.6, 0.95, tz - 1.4)), K.WARM)
	for li in 2:
		var lx := -1.2 + float(li) * 0.6
		k.b(Vector3(0.08, T_BELL, 0.08), Vector3(lx, T_BELL * 0.5, tz - TW + 0.35), K.WOOD, true)
	for r in int(T_BELL / 0.4):
		k.b(Vector3(0.6, 0.05, 0.05), Vector3(-0.9, 0.3 + float(r) * 0.4, tz - TW + 0.35), K.WOOD, true)
	k.commit(n, "Tower", 0.0)
	PlacesExt.model_at(n, ART + "furn_chair.glb", Transform3D(Basis(Vector3.UP, -0.6), Vector3(2.2, 0.15, tz + 0.6)))
	PlacesExt.model_at(n, ART + "furn_brass_lantern.glb", Transform3D(Basis.IDENTITY, Vector3(-2.0, T_BELL + 0.13, tz + 2.2)))
	# somebody camps down here now and then: a bedroll, a coffee tin (Grandpa's brand), the lit lantern
	PlacesExt.model_at(n, ART + "bedroll_open.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.3, 0.15, tz + 1.8)))
	PlacesExt.model_at(n, ART + "coffee_tin.glb", Transform3D(Basis.IDENTITY, Vector3(1.4, 0.75, tz - 1.25)))
	K.light(n, Vector3(1.6, 1.6, tz - 1.4), Color("#ffb86b"), 1.6, 7.0, true)
	K.light(n, Vector3(0, T_BELL + 1.6, tz), Color("#ffb86b"), 1.2, 8.0, true)
	# ladder ends: up at the bottom, down at the belfry
	Interactable.make(n, n.global_transform * Vector3(-0.9, 1.0, tz - TW + 1.1), 1.8, _say.bind("E: Climb the ladder to the belfry"), _climb.bind(true), "LadderUp")
	Interactable.make(n, n.global_transform * Vector3(-0.9, T_BELL + 1.1, tz - TW + 1.1), 1.8, _say.bind("E: Climb down"), _climb.bind(false), "LadderDown")
	# the clockwork on its beam, the hand crane over the street side
	clockwork_top = PlacesExt.model_at(n, ART + "story_clockwork.glb", Transform3D(Basis.IDENTITY, Vector3(0.6, T_BELL + 0.13, tz + 0.4)))
	var ck := K.new()
	ck.b(Vector3(0.22, 0.22, TW * 2), Vector3(0, T_BELL + 3.0, tz), K.WOOD_DARK, true)
	ck.b(Vector3(0.18, 2.6, 0.18), Vector3(1.6, T_BELL + 1.4, tz + TW - 0.3), K.IRON)
	ck.beam(Vector3(1.6, T_BELL + 2.7, tz + TW - 0.3), Vector3(1.6, T_BELL + 2.7, tz + TW + 1.8), 0.16, K.IRON)
	ck.b(Vector3(0.3, 0.3, 0.3), Vector3(1.6, T_BELL + 1.2, tz + TW - 0.6), Color("#5d6166"))
	ck.commit(n, "Crane")
	crane_hook = Node3D.new()
	crane_hook.position = Vector3(1.6, T_BELL + 2.5, tz + TW + 1.7)
	n.add_child(crane_hook)
	Interactable.make(n, n.global_transform * Vector3(0.6, T_BELL + 1.0, tz + 1.6), 2.0, _clock_prompt, _clock_use, "ClockworkUse")
	# the Star's frame on the top, and the lit Star (hidden until the night it is lit)
	star_frame = PlacesExt.model_at(n, ART + "story_winter_star_frame.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.8), Vector3(0, T_TOP + 0.45, tz)), 1.0)
	star_lit = PlacesExt.model_at(n, ART + "story_winter_star_lit.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.8), Vector3(0, T_TOP + 0.45, tz)), 0.0, false)
	if star_lit:
		star_lit.visible = false
		var sl := K.light(star_lit, Vector3(0, 2.5, 1.2), Color("#ffd27a"), 2.2, 34.0, true)
		sl.distance_fade_begin = 400.0
	# the raising scaffold at the foot of the tower (where the parts are brought): poles, boards, a gin wheel
	scaffold = Node3D.new()
	scaffold.name = "Scaffold"
	n.add_child(scaffold)
	var sk := K.new()
	var fz := tz + TW + 0.9
	for sx: float in [-2.6, 2.6]:
		for dz: float in [0.0, 1.6]:
			sk.b(Vector3(0.12, T_TOP - 1.0, 0.12), Vector3(sx, (T_TOP - 1.0) * 0.5, fz + dz), K.WOOD)
	for lv in 5:
		var ly := 3.0 + float(lv) * 4.0
		sk.b(Vector3(5.6, 0.08, 1.8), Vector3(0, ly, fz + 0.8), K.WOOD_OLD)
		sk.b(Vector3(5.4, 0.08, 0.08), Vector3(0, ly + 1.0, fz + 1.65), K.WOOD)
	sk.b(Vector3(0.5, 0.5, 0.15), Vector3(0, T_TOP - 0.6, fz + 1.7), K.IRON)
	sk.b(Vector3(0.03, T_TOP - 1.4, 0.03), Vector3(0.2, (T_TOP - 1.4) * 0.5 + 0.4, fz + 1.75), Color("#c9b78f"))
	sk.commit(scaffold, "Poles")
	scaffold.visible = false
	for row: Array in [["bell", "story_bell.glb", Vector3(-2.4, 0.15, tz + TW + 3.4)], ["clockwork", "story_clockwork.glb", Vector3(0.0, 0.15, tz + TW + 3.8)], ["lens", "story_lens_crate.glb", Vector3(2.4, 0.15, tz + TW + 3.4)]]:
		var fp := PlacesExt.model_at(n, ART + String(row[1]), Transform3D(Basis(Vector3.UP, 0.2), row[2]), 0.3)
		if fp:
			fp.visible = false
			foot_parts[String(row[0])] = fp
	Interactable.make(n, n.global_transform * Vector3(0, 1.0, tz + TW + 3.0), 3.0, _raise_prompt, _raise_use, "RaiseUse")
	PlacesExt.add_search(n.global_transform * Vector3(1.6, 0.8, tz - 0.8), "the crate by the lantern")
	PlacesExt.add_search(n.global_transform * Vector3(-5.0, 0.8, -5.5), "the town hall's cabinet")
	k = K.new()
	k.b(Vector3(1.0, 1.6, 0.5), Vector3(-5.0, 0.95, -6.4), K.WOOD_DARK, true, true)
	k.commit(n, "Cabinet")


## Where the parts of the Star are brought: the foot of the tower, street side.
static func tower_foot() -> Vector3:
	return tower_xf * Vector3(0, 0, 2.0 + TW * 2.0 + 3.0)


static func _climb(p: Node, up: bool) -> void:
	if not (p is Node3D):
		return
	var tz := 2.0 + TW - 0.4
	var to := Vector3(-0.9, (T_BELL + 0.4) if up else 0.4, tz - TW + 1.4)
	(p as Node3D).global_position = tower_xf * to
	if "velocity" in p:
		p.set("velocity", Vector3.ZERO)


static func _clock_prompt(_p: Node) -> String:
	match PlacesExt.cw:
		0, 1, 2, 3:
			if not StoryExt.open("hide_road_gate"):
				return "The Star's clockwork. Bolted fast to its beam."
			return "E: Knock out a bolt with the hammer (%d/4)" % PlacesExt.cw
		4:
			return "E: Lower the clockwork with the hand crane"
	return ""


static func _clock_use(p: Node) -> void:
	if PlacesExt.cw < 4 and p != null and p.has_method("use_tool"):
		p.call("use_tool", "hammer")
	if PlacesExt.cw < 5 and StoryExt.open("hide_road_gate"):
		Game.request("places_clockwork", [])


static func _raise_prompt(_p: Node) -> String:
	if PlacesExt.star_raised:
		return ""
	if not StoryExt.open("hide_road_gate"):
		return ""
	var have := PlacesExt.parts_home()
	if have.size() < 3:
		return "The Star needs its bell, clockwork and lens here (%d/3)" % have.size()
	return "E: Hammer the Winter Star together (%d/%d)" % [PlacesExt.blows, PlacesExt.BLOWS]


static func _raise_use(p: Node) -> void:
	if not PlacesExt.star_raised and PlacesExt.parts_home().size() >= 3:
		if p != null and p.has_method("use_tool"):
			p.call("use_tool", "hammer")
		SoundDirector.at("chop", tower_foot() + Vector3(0, 2.0, -1.0), 0.0, 1.25)
		Game.request("places_raise", [])


static func show_tower(cw: int, raised: bool, lit: bool, animate: bool) -> void:
	if is_instance_valid(clockwork_top):
		if cw >= 5 and animate and clockwork_top.visible and clockwork_top.is_inside_tree():
			var tw := clockwork_top.create_tween()
			var tz := 2.0 + TW - 0.4
			tw.tween_property(clockwork_top, "position", Vector3(1.6, T_BELL + 1.2, tz + TW + 1.7), 1.2)
			tw.tween_property(clockwork_top, "position", Vector3(1.6, 0.3, tz + TW + 1.7), 4.0).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void: clockwork_top.visible = false)
		else:
			clockwork_top.visible = cw < 5
	var working := StoryExt.open("hide_road_gate") and not raised
	if is_instance_valid(scaffold):
		scaffold.visible = working
	for k2: String in foot_parts:
		var fp: Node3D = foot_parts[k2]
		if is_instance_valid(fp):
			fp.visible = working and bool(PlacesExt.home.get(k2, false))
	if is_instance_valid(star_frame):
		star_frame.visible = not lit
	if is_instance_valid(star_lit):
		star_lit.visible = lit
		for c: Node in star_lit.get_children():
			if c is OmniLight3D:
				(c as OmniLight3D).visible = lit


# ================================================================================ the old mill
## 8 Mill Row, where the old branch line ends: three storeys of stone, the roof gone, the wheel frozen still
## in its dry race (the dam took the water forty winters ago).
static func _mill(n: Node3D) -> void:
	var k := K.new()
	var X := 12.0
	var Z0 := -9.0
	var Z1 := 7.0
	var H := 10.5
	var mid := Vector2(0, (Z0 + Z1) * 0.5)
	var col := Color("#8f8a80")
	var inside := Color("#a59d8f")
	k.b(Vector3(X * 2 + 0.6, 0.6, Z1 - Z0 + 0.6), Vector3(0, -0.2, mid.y), K.STONE_DARK, false, true)
	k.b(Vector3(X * 2 - 0.2, 0.05, Z1 - Z0 - 0.2), Vector3(0, 0.12, mid.y), Color("#6b625a"), true)
	var keep := func(u: float) -> float: return clampf(H - absf(sin(u * 0.33 + 1.0)) * 4.5 - (u * 0.12 if u > 14.0 else 0.0), 3.0, H)
	var fh: Array = []
	for i in 5:
		var u := 2.0 + float(i) * 4.5
		fh.append([u, u + 1.6, 1.2, 3.0])
		fh.append([u, u + 1.6, 4.6, 6.4])
		fh.append([u, u + 1.6, 8.0, 9.6])
	fh[4] = [11.2, 13.4, 0.0, 3.4]   # the door
	k.wall(Vector2(-X, Z1), Vector2(X, Z1), 0.15, H, 0.6, col, fh, inside, keep, mid)
	k.wall(Vector2(X, Z0), Vector2(-X, Z0), 0.15, H, 0.6, col, fh.slice(0, 4) + fh.slice(5), inside, keep, mid)
	var sh: Array = [[3.0, 4.6, 1.2, 3.0], [8.0, 9.6, 4.6, 6.4], [11.5, 13.1, 1.2, 3.0]]
	k.wall(Vector2(-X, Z0), Vector2(-X, Z1), 0.15, H, 0.6, col, sh, inside, keep, mid)
	k.wall(Vector2(X, Z1), Vector2(X, Z0), 0.15, H, 0.6, col, sh, inside, keep, mid)
	# what is left of the floors: beams across, a few boards
	for fl: float in [3.8, 7.3]:
		for i in 6:
			var bx := -X + 2.0 + float(i) * 4.0
			if (i + int(fl)) % 3 == 0:
				k.beam(Vector3(bx, fl, Z0 + 0.3), Vector3(bx + 0.8, fl - 2.6, Z0 + 4.0), 0.3, K.WOOD_OLD, true)
				continue
			k.b(Vector3(0.3, 0.35, Z1 - Z0 - 0.6), Vector3(bx, fl, mid.y), K.WOOD_OLD, true)
		k.b(Vector3(6.0, 0.08, Z1 - Z0 - 1.0), Vector3(-X + 4.0, fl + 0.2, mid.y), K.WOOD, true)
	k.rubble(Vector3(3.0, 0.15, -2.0), 3.0, 17)
	k.rubble(Vector3(-6.0, 0.15, 3.0), 2.2, 18, K.WOOD_OLD)
	k.sapling(Vector3(6.0, 0.15, 2.0), 4.5)
	k.sapling(Vector3(-2.0, 0.15, -5.0), 3.2)
	k.drift(Vector3(0.0, 0.15, -2.0), Vector3(8.0, 0.4, 7.0))
	# the millstones on the ground floor
	for i in 2:
		var mx := -8.0 + float(i) * 3.0
		var m := Transform3D(Basis.IDENTITY, Vector3(mx, 0.45, -5.5))
		for s in 8:
			k.box(Vector3(1.4, 0.3, 0.6), m * Transform3D(Basis(Vector3.UP, float(s) * PI / 8.0), Vector3.ZERO), Color("#b0aba2"), true)
	# the wheel on the east side, in its race (dry, snow in it)
	var wx := X + 1.6
	for rx: float in [-1.05, 1.05]:
		k.b(Vector3(0.3, 0.6, 9.0), Vector3(wx + rx, 0.3, -1.0), K.STONE_DARK, false, true)
	k.b(Vector3(1.8, 0.08, 8.6), Vector3(wx, 0.04, -1.0), K.SNOW)
	var R := 3.6
	for s in 16:
		var a := TAU * float(s) / 16.0
		var p := Vector3(wx, 4.4 + sin(a) * R, -1.0 + cos(a) * R)   # the lowest paddle clears the race floor
		k.box(Vector3(1.2, 0.12, 1.4), Transform3D(Basis(Vector3.RIGHT, -a), p), K.WOOD_OLD)
		k.beam(Vector3(wx - 0.5, 4.4, -1.0), p + Vector3(-0.5, 0, 0), 0.12, K.WOOD_DARK)
		k.beam(Vector3(wx + 0.5, 4.4, -1.0), p + Vector3(0.5, 0, 0), 0.12, K.WOOD_DARK)
	k.b(Vector3(1.8, 0.4, 0.4), Vector3(wx - 0.8, 4.4, -1.0), K.IRON)
	k.ivy(Vector3(X + 0.32, 8.0, 4.0), PI * 0.5, 5.0, 6.0, 31)
	k.ivy(Vector3(-X - 0.32, 7.0, -3.0), -PI * 0.5, 4.0, 5.0, 32)
	k.ivy(Vector3(-6.0, 6.5, Z1 + 0.32), 0.0, 5.0, 5.0, 33)
	k.commit(n, "Mill", 0.0)
	K.sign_text(n, "HOLLOWBROOK MILL  1882", Transform3D(Basis.IDENTITY, Vector3(0.0, 4.2, Z1 + 0.33)), 48, Color("#e4dccb"))
	PlacesExt.add_search(n.global_transform * Vector3(-8.0, 1.0, -4.0), "the millstone's bin")
	PlacesExt.add_search(n.global_transform * Vector3(-X + 1.2, 1.0, 5.0), "a sack store")
	PlacesExt.add_search(n.global_transform * Vector3(X - 1.2, 1.0, -7.5), "the miller's chest")
	PlacesExt.add_search(n.global_transform * Vector3(4.0, 1.0, 5.6), "a heap of old crates")
	k = K.new()
	k.b(Vector3(1.0, 0.6, 0.6), Vector3(X - 1.2, 0.45, -8.1), K.WOOD_DARK, true, true)
	k.b(Vector3(1.2, 0.8, 1.0), Vector3(4.0, 0.55, 6.0), K.WOOD_OLD, true, true)
	k.b(Vector3(1.0, 0.6, 0.8), Vector3(4.3, 1.25, 6.1), K.WOOD, true)
	k.commit(n, "MillCrates")


# ================================================================================ the ruined houses' search spots
## One spot inside each ruined house of the lots builder (its middle, on its floor).
static func _ruin_spots() -> void:
	var k := K.new()
	var lots := MapPlan.lots("ruins", "ruin")
	var words := ["a dresser", "a kitchen cupboard", "an old trunk", "a broken wardrobe", "a sideboard", "a box of rags"]
	var i := 0
	for li in lots.size():
		if li % 2 == 1:
			continue   # every other house: about forty spots in the whole town (design 13.5)
		var l: Dictionary = lots[li]
		var xf := MapPlan.lot_xform(l)
		var p := xf * Vector3(-1.4, 0.2, -0.6)
		var yaw := deg_to_rad(float(l.get("yaw", 0.0)))
		var bas := Basis(Vector3.UP, yaw)
		var col := K.WOOD_OLD.darkened(0.05 * float(i % 4))
		k.box(Vector3(1.1, 0.9, 0.55), Transform3D(bas, p + Vector3(0, 0.45, 0)), col, true, true)
		k.box(Vector3(1.0, 0.04, 0.02), Transform3D(bas, p + bas * Vector3(0, 0.65, 0.29)), K.WOOD_DARK, true)
		k.box(Vector3(1.0, 0.04, 0.02), Transform3D(bas, p + bas * Vector3(0, 0.35, 0.29)), K.WOOD_DARK, true)
		PlacesExt.add_search(p + Vector3(0, 0.9, 0) + bas.z * 0.6, String(words[i % words.size()]))
		i += 1
	k.commit(root, "RuinSpots", 120.0, false)


# ================================================================================ the streets
## Abandoned cars where they were left forty winters ago, dark street lamps, saplings in the gutters.
static func _street() -> void:
	var k := K.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var cars := 0
	for e: Dictionary in MapPlan.edges():
		var nm := String(e.get("name", ""))
		if nm != "Hollow Street" and nm != "Mill Row":
			continue
		var pts: Array = e.get("pts", [])
		var acc := 0.0
		var next_lamp := 12.0
		var next_car := 35.0 + rng.randf() * 30.0
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var c := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var sl := a.distance_to(c)
			var dir := (c - a) / maxf(0.01, sl)
			var side := Vector2(-dir.y, dir.x)
			while next_lamp < acc + sl:
				var q := a + dir * (next_lamp - acc) + side * 4.6
				if MapPlan.on_road(q.x, q.y, 1.0):
					next_lamp += 38.0
					continue   # by a junction: another road runs here
				var y := MapPlan.height(q.x, q.y)
				var lean := 0.15 if rng.randf() < 0.25 else 0.0
				var lb := Basis(Vector3(dir.x, 0, dir.y), lean)
				k.box(Vector3(0.14, 3.8, 0.14), Transform3D(lb, Vector3(q.x, y, q.y) + lb * Vector3(0, 1.9, 0)), K.IRON)
				k.box(Vector3(0.36, 0.45, 0.36), Transform3D(lb, Vector3(q.x, y, q.y) + lb * Vector3(0, 3.95, 0)), Color("#3a3d42"))
				town_glow.append(Vector3(q.x, y + 3.95, q.y))
				var sq2 := q + dir * 3.0
				if rng.randf() < 0.3 and not MapPlan.on_road(sq2.x, sq2.y, 1.2):
					k.sapling(Vector3(sq2.x, MapPlan.height(sq2.x, sq2.y), sq2.y), rng.randf_range(1.4, 2.8))
				next_lamp += 38.0
			while next_car < acc + sl and cars < 9:
				var q := a + dir * (next_car - acc) - side * 5.0   # on the verge across from the lamps, off the carriageway
				var clear := true
				for t3: float in [-2.4, 0.0, 2.4]:
					var c3 := q + dir * t3
					if MapPlan.on_road(c3.x, c3.y, 1.3):
						clear = false
				if not clear:
					next_car += 12.0
					continue   # a junction or another road: try a little further on
				var y := MapPlan.height(q.x, q.y)
				var yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.12, 0.12) + (PI if cars % 3 == 0 else 0.0)
				var car := Props.load_static(Props.K + "car-kit/" + String(CARS[cars % CARS.size()]) + ".glb", 1.6, 1.0, Color("#6e5747").lerp(Color("#5f6a68"), rng.randf() * 0.5))   # forty winters of rust and dirt
				if car:
					_rust(car, Color("#6e5747").lerp(Color("#5f6a68"), rng.randf() * 0.5))
					root.add_child(car)
					car.position = Vector3(q.x, y - 0.05, q.y)
					car.rotation = Vector3(rng.randf_range(-0.04, 0.04), yaw, rng.randf_range(-0.05, 0.05))
					Props.collider_box(Vector3(2.0, 1.6, 4.2), Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, y + 0.8, q.y)), root)
					var top := Props.bounds(car).end.y * 1.6
					k.box(Vector3(1.3, 0.14, 1.7), Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, y - 0.05 + top - 0.04, q.y)), K.SNOW)
					var boot := Vector3(q.x, y + 0.9, q.y) - Basis(Vector3.UP, yaw).z * 2.6
					PlacesExt.add_search(boot, "the car's boot")
				cars += 1
				next_car += 70.0 + rng.randf() * 40.0
			acc += sl
	# the old branch line's end: a buffer stop and a bit of platform with the halt's name
	var rail: Variant = MapPlan.data().get("rail", {})
	var rp: Variant = (rail as Dictionary).get("old_branch", []) if rail is Dictionary else []
	if rp is Array and (rp as Array).size() >= 2:
		var ra: Array = rp
		var e2 := Vector2(float(ra[-1][0]), float(ra[-1][1]))
		var e1 := Vector2(float(ra[-2][0]), float(ra[-2][1]))
		var rdir := (e2 - e1).normalized()
		var rside := Vector2(-rdir.y, rdir.x)
		var ry := MapPlan.height(e2.x, e2.y)
		var rb := Basis(Vector3.UP, atan2(rdir.x, rdir.y))
		var end3 := Vector3(e2.x, ry, e2.y)
		for sx: float in [-0.8, 0.8]:
			k.box(Vector3(0.25, 1.1, 0.25), Transform3D(rb, end3 + rb * Vector3(sx, 0.55, -0.6)), K.WOOD_DARK)
		k.box(Vector3(2.4, 0.35, 0.3), Transform3D(rb, end3 + rb * Vector3(0, 0.95, -0.4)), Color("#b03a2e"))
		k.box(Vector3(0.5, 0.36, 0.32), Transform3D(rb, end3 + rb * Vector3(0, 0.95, -0.38)), Color("#e8e2d2"))
		var pm := e2 - rdir * 14.0 + rside * 3.4
		var py := MapPlan.height(pm.x, pm.y)
		k.box(Vector3(3.0, 0.9, 22.0), Transform3D(rb, Vector3(pm.x, py + 0.3, pm.y)), K.STONE, true)
		k.box(Vector3(2.8, 0.1, 21.6), Transform3D(rb, Vector3(pm.x, py + 0.78, pm.y)), K.SNOW)
		var sp := Vector3(pm.x, py + 0.75, pm.y)
		for sz: float in [-1.8, 1.8]:
			k.box(Vector3(0.14, 2.4, 0.14), Transform3D(rb, sp + rb * Vector3(0.6, 1.2, sz)), K.IRON)
		k.box(Vector3(0.12, 0.7, 3.6), Transform3D(rb, sp + rb * Vector3(0.6, 2.3, 0)), Color("#2f4a3a"))
		K.sign_text(root, "HOLLOWBROOK", Transform3D(rb * Basis(Vector3.UP, -PI * 0.5), sp + rb * Vector3(0.53, 2.3, 0)), 40, Color("#e4dccb"))
	k.commit(root, "Street", 160.0)


# ================================================================================ the five plane parts
## Five fixed spots that glint: Grandpa's spares for the Barn Swallow, each in a stencilled crate.
static func _parts() -> void:
	var where: Array = [
		school_xf * Vector3(-7.4, 0.15, -5.0),
		shop_xf * Vector3(7.8, 0.15, 4.2),
		MapPlan.anchor("ruin_mill") * Vector3(-9.5, 0.15, -6.5),
		square_mid + Vector3(9.0, 0.08, 14.0),
		tower_xf * Vector3(-6.5, 0.15, -1.0),
	]
	for i in where.size():
		var p: Vector3 = where[i]
		var nd := Node3D.new()
		nd.name = "PlanePart%d" % i
		root.add_child(nd)
		nd.position = p
		nd.rotation.y = float(i) * 1.3
		nd.add_to_group("plane_part")
		var m := PlacesExt.model_at(nd, ART + "story_plane_part_crate.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.7), Vector3.ZERO), 0.4)
		Interactable.make(nd, p + Vector3(0, 0.8, 0), 2.2, _part_prompt.bind(i), _part_use.bind(i), "PartUse")
		part_nodes.append(nd)
		if i == where.size() - 1:
			_make_part_glints()
		if m == null:
			Props.box(Vector3(0.8, 0.5, 0.6), Color("#7a6040"), Vector3(0, 0.25, 0), nd, 0.4)


## Forty winters of rust and dirt on an abandoned car: its colour texture, darkened, on every surface.
static func _rust(car: Node3D, tint: Color) -> void:
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(si)
			if m == null:
				m = mi.mesh.surface_get_material(si)
			var tex: Variant = null
			if m is ShaderMaterial:
				tex = (m as ShaderMaterial).get_shader_parameter("albedo_tex")
			elif m is BaseMaterial3D:
				tex = (m as BaseMaterial3D).albedo_texture
			if tex is Texture2D:
				var tm := Toon.tex_mat(tex, tint, 1.0)
				if tm is ShaderMaterial:
					# the factory paint (red, blue, green, yellow ...) turns to rust: every saturated texel
					tm = (tm as ShaderMaterial).duplicate()
					for pf: Color in [Color("#d03a2c")]:
						(tm as ShaderMaterial).set_shader_parameter("paint_from", pf)
					(tm as ShaderMaterial).set_shader_parameter("paint_to", Color("#6a442c"))
					(tm as ShaderMaterial).set_shader_parameter("paint_tol", 0.5)
				mi.set_surface_override_material(si, tm)
			else:
				mi.set_surface_override_material(si, Toon.mat(tint, 1.0))


static func _say(_p: Node, text: String) -> String:
	return text


static func _part_prompt(_p: Node, i: int) -> String:
	return "" if PlacesExt.has_part(i) else "E: Take the plane part"


static func _part_use(_p: Node, i: int) -> void:
	if not PlacesExt.has_part(i):
		Game.request("places_part", [i])


## The glint over the five crates: a white-gold star of crossed bars, all five one MultiMesh (an effect of light,
## not a thing: it hangs over the lid), shrunk to nothing when its part is found.
static var _part_glints: MultiMeshInstance3D = null
static func _make_part_glints() -> void:
	var st := Props.vc_begin()
	for r in 4:
		Props.vc_box(st, Vector3(0.62, 0.06, 0.06), Transform3D(Basis(Vector3(0, 0, 1), float(r) * PI / 4.0), Vector3.ZERO), Color("#fff1b8"))
	Props.vc_box(st, Vector3(0.14, 0.14, 0.14), Transform3D(Basis(Vector3(1, 1, 0).normalized(), 0.6), Vector3.ZERO), Color("#ffffff"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = part_nodes.size()
	_part_glints = MultiMeshInstance3D.new()
	_part_glints.name = "PartGlints"
	_part_glints.add_to_group("fx_float")
	_part_glints.multimesh = mm
	_part_glints.material_override = PlacesKit.glow_mat()
	_part_glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_part_glints)


static func show_parts(mask: int) -> void:
	if _part_glints != null and is_instance_valid(_part_glints):
		for i in part_nodes.size():
			var found := (mask & (1 << i)) != 0
			var at := (part_nodes[i] as Node3D).global_position + Vector3(0, 0.78, 0)
			_part_glints.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (0.0001 if found else 1.0)), at))
	for i in part_nodes.size():
		var nd: Node3D = part_nodes[i]
		if not is_instance_valid(nd):
			continue
		var found := (mask & (1 << i)) != 0
		nd.visible = not found
		if found and nd.is_in_group("plane_part"):
			nd.remove_from_group("plane_part")
		elif not found and not nd.is_in_group("plane_part"):
			nd.add_to_group("plane_part")


## When the Star is lit the town wakes: warm light in the lamps of the square and the streets.
static var _glow_node: Node3D = null
static func show_awake(on: bool) -> void:
	if on and _glow_node == null and root != null and is_instance_valid(root):
		_glow_node = Node3D.new()
		_glow_node.name = "TownAwake"
		root.add_child(_glow_node)
		var k := K.new()
		for p: Vector3 in town_glow:
			k.lit(Vector3(0.3, 0.38, 0.3), Transform3D(Basis.IDENTITY, p), K.WARM)
		k.commit(_glow_node, "Lamps")
		K.light(_glow_node, square_mid + Vector3(0, 6, 0), Color("#ffc47a"), 2.0, 30.0, false)
	if _glow_node != null and is_instance_valid(_glow_node):
		_glow_node.visible = on
