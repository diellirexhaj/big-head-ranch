class_name LandFx
extends RefCounted
## Land seat: the looks. Meshes made in code (stumps, logs, wood chips), the tree model as a node of its own
## while it is being chopped or falls, and the little effects (chips, snow off the branches, a puff where the
## tree lands, the "Timber!" call). Everything goes through Toon / Burst like the rest of the game.

const BARK := Color("#4a2c1c")
const BARK_DARK := Color("#3a2216")
const WOOD_CUT := Color("#e2c48f")
const WOOD_RING := Color("#c69a62")
const CHIP := Color("#d8b47a")
const SNOW := Color(0.95, 0.97, 1.0)
const DIRT := Color("#6f5644")
const ROCK_DUST := Color("#b9bdc4")

static var _h_cache: Dictionary = {}
static var _stump: ArrayMesh = null
static var _log: ArrayMesh = null
static var _chip: ArrayMesh = null
static var _trunk: ArrayMesh = null
static var _crown: ArrayMesh = null
static var _trunk_mat: Material = null
static var _pick: Node3D = null

## The snowy pine: its own trunk is cut away (see pine_crown) and replaced by a real one of ours.
const FOLIAGE_Y := 1.02                    # lowest needles of the pine model at scale 1
const CROWN_XZ := 0.86                     # crowns a little slimmer than the model: a forest, not a row of lids
const TRUNK_R := [0.175, 0.22, 0.275]      # trunk radius at chest height, by size (0.35 / 0.44 / 0.55 m thick)
const BRANCH_Y := [2.2, 2.4, 2.6]          # where the lowest branches start, by size
const HIT_Y := 0.95                        # where the axe bites
const PINE_TRUNK_COL := Color(0.4731, 0.3318, 0.2717)   # the pine model's own bark (its trunk material)


static func is_pine(it: Dictionary) -> bool:
	return not it.is_empty() and it.kind == "tree" and int(it.tk) != 4


static func model_path(it: Dictionary) -> String:
	if it.kind == "rock":
		return String(LandPlan.ROCKS[int(it.rk)][0])
	return String(LandPlan.KINDS[int(it.tk)][0])


## Height of the model at scale 1 (from its mesh bounds), cached per model.
static func _model_h(path: String) -> float:
	if not _h_cache.has(path):
		var h := 0.0
		for pt: Array in MapDressing.parts(path, 1.0):
			var ab := (pt[1] as Transform3D) * (pt[0] as Mesh).get_aabb()
			h = maxf(h, ab.end.y)
		_h_cache[path] = h if h > 0.5 else 3.0
	return float(_h_cache[path])


## The pine's crown without its stubby trunk (that surface is dropped; its material dresses our trunk).
static func pine_crown() -> ArrayMesh:
	if _crown != null:
		return _crown
	_crown = ArrayMesh.new()
	var parts := MapDressing.parts(LandPlan.PINE, 1.0)
	if parts.is_empty():
		return _crown
	var m := parts[0][0] as Mesh
	for si in m.get_surface_count():
		var arr := m.surface_get_arrays(si)
		var top := -1e9
		for v: Vector3 in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			top = maxf(top, v.y)
		if top < FOLIAGE_Y + 0.1:
			_trunk_mat = m.surface_get_material(si)   # the trunk: lowest part, never higher than the first needles
			continue
		# the white undersides of the snow layers would hang over a chopper like a ceiling: from below
		# you see the needles instead (faces turned down are left out)
		var col: Variant = (m.surface_get_material(si) as ShaderMaterial).get_shader_parameter("albedo") if m.surface_get_material(si) is ShaderMaterial else null
		if col is Color and (col as Color).r > 0.9 and (col as Color).g > 0.9 and arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_NORMAL] != null:
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for t in range(0, idx.size() - 2, 3):
				var ny := (nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]).y / 3.0
				if ny > -0.6:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			arr[Mesh.ARRAY_INDEX] = keep
		_crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_crown.surface_set_material(_crown.get_surface_count() - 1, m.surface_get_material(si))
	if _trunk_mat == null:
		_trunk_mat = Toon.mat(PINE_TRUNK_COL, 0.0)
	return _crown


static func trunk_mat() -> Material:
	pine_crown()
	return _trunk_mat


## Trunk radius at chest height (stump, notch, colliders). Rocks: their size.
static func trunk_r(it: Dictionary) -> float:
	if it.is_empty():
		return 0.3
	if it.kind == "rock":
		return 0.62 * float(LandPlan.ROCKS[int(it.rk)][1]) * float(it.sc)
	if not is_pine(it):
		return 0.26 * float(it.sc) * 0.8
	return float(TRUNK_R[clampi(int(it.get("cls", 1)), 0, 2)])


## How high the crown is lifted above the model's own place, so the lowest branches start at BRANCH_Y.
static func lift(it: Dictionary) -> float:
	if not is_pine(it):
		return 0.0
	return float(BRANCH_Y[clampi(int(it.get("cls", 1)), 0, 2)]) - FOLIAGE_Y * float(it.sc)


## Height of our trunk: from the snow up into the crown.
static func trunk_h(it: Dictionary) -> float:
	return lift(it) + FOLIAGE_Y * float(it.sc) + 0.9 * float(it.sc)


static func tree_height(it: Dictionary) -> float:
	if it.is_empty() or it.kind != "tree":
		return 2.0
	return _model_h(model_path(it)) * float(it.sc) + lift(it)


static func _lean_basis(it: Dictionary) -> Basis:
	var lean: Vector2 = it.lean
	var axis := Vector3(lean.y, 0, -lean.x).normalized()   # tipping round this axis moves the top along `lean`
	return Basis(axis, 0.03)


## The crown (pines) or the whole model (birches): standing, turned, leaning a touch.
static func tree_xf(it: Dictionary) -> Transform3D:
	var p: Vector2 = it.pos
	var lb := _lean_basis(it)
	var s := float(it.sc)
	var sc := Vector3(s * CROWN_XZ, s, s * CROWN_XZ) if is_pine(it) else Vector3.ONE * s
	return Transform3D(lb * Basis(Vector3.UP, float(it.yaw)) * Basis.from_scale(sc), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.1, p.y) + lb * Vector3(0, lift(it), 0))


## Our trunk (unit trunk mesh: radius 1 at chest height, height 1).
static func trunk_xf(it: Dictionary) -> Transform3D:
	var p: Vector2 = it.pos
	var r := trunk_r(it)
	return Transform3D(_lean_basis(it) * Basis(Vector3.UP, float(it.yaw)) * Basis.from_scale(Vector3(r, trunk_h(it), r)), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.12, p.y))


## Logs of a felled tree: radius and length (by the size of the trunk).
static func log_r(it: Dictionary) -> float:
	return clampf(trunk_r(it) * 0.82, 0.13, 0.25)


static func log_len(it: Dictionary) -> float:
	return clampf(1.0 + trunk_r(it) * 1.6, 1.1, 1.6)


## Where the log pile of a felled tree lies: beside the stump, along the way it fell, inside its parcel.
static func pile_spot(it: Dictionary) -> Vector2:
	var p: Vector2 = it.pos
	var fall := LandExt.fall_dir(int(it.uid))
	var across := Vector2(-fall.y, fall.x)
	var d := trunk_r(it) + log_r(it) * 3.0 + 0.5
	var rc := LandPlan.rect(int(it.uid) / 100).grow(-0.9)
	var a := p + across * d + fall * 0.6
	var b := p - across * d + fall * 0.6
	var pick := a if (int(it.uid) % 2 == 0) else b
	if not rc.has_point(pick):
		pick = b if pick == a else a
	return Vector2(clampf(pick.x, rc.position.x, rc.end.x), clampf(pick.y, rc.position.y, rc.end.y))


static func rock_xf(it: Dictionary) -> Transform3D:
	var p: Vector2 = it.pos
	var s := float(LandPlan.ROCKS[int(it.rk)][1]) * float(it.sc)
	return Transform3D(Basis(Vector3.UP, float(it.yaw)).scaled(Vector3.ONE * s), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.15, p.y))


# ------------------------------------------------------------------ meshes made in code
## A forest pine's trunk, unit size (radius 1 at chest height, height 1): root flare in the snow with a few
## buttress roots, a gentle taper, three short dead branch stubs. Dressed in the pine model's own bark.
static func trunk_mesh() -> ArrayMesh:
	if _trunk != null:
		return _trunk
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var hs := [0.0, 0.035, 0.08, 0.15, 0.35, 0.6, 0.85, 1.0]
	var rs := [1.7, 1.38, 1.15, 1.03, 0.97, 0.86, 0.7, 0.55]
	var rings: Array = []
	for j in hs.size():
		var ring: Array = []
		for k in n:
			var a := float(k) / n * TAU
			var r: float = rs[j]
			if j <= 2:   # roots: lumps round the foot
				r += (0.42 - 0.14 * j) * maxf(0.0, cos(a * 5.0 + 0.4))
			ring.append(Vector3(cos(a) * r, hs[j], sin(a) * r))
		rings.append(ring)
	for j in hs.size() - 1:
		for k in n:
			var a0: Vector3 = rings[j][k]
			var a1: Vector3 = rings[j][(k + 1) % n]
			var b1: Vector3 = rings[j + 1][(k + 1) % n]
			var b0: Vector3 = rings[j + 1][k]
			var nrm := Vector3(a0.x + a1.x, 0, a0.z + a1.z).normalized()
			_quad(st, a0, a1, b1, b0, nrm, Color.WHITE, false)
	# dead branch stubs (thin, short, slightly up)
	for sb: Array in [[0.44, 0.7, 1.9], [0.58, 2.8, 1.6], [0.71, 4.6, 1.75]]:
		var y: float = sb[0]
		var a: float = sb[1]
		var ln: float = sb[2]
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var base := out * 0.8 + Vector3(0, y, 0)
		var tip := out * (0.8 + ln) + Vector3(0, y + 0.035, 0)
		var w := 0.16
		var t := 0.012
		var c := [base + side * w + Vector3(0, t, 0), base - side * w + Vector3(0, t, 0), base - side * w - Vector3(0, t, 0), base + side * w - Vector3(0, t, 0)]
		var e := [tip + side * w * 0.35 + Vector3(0, t * 0.4, 0), tip - side * w * 0.35 + Vector3(0, t * 0.4, 0), tip - side * w * 0.35 - Vector3(0, t * 0.4, 0), tip + side * w * 0.35 - Vector3(0, t * 0.4, 0)]
		for k in 4:
			var k2 := (k + 1) % 4
			var mid: Vector3 = ((c[k] as Vector3) + (c[k2] as Vector3)) * 0.5 - base
			_quad(st, c[k], c[k2], e[k2], e[k], mid.normalized(), Color.WHITE, false)
		_quad(st, e[0], e[1], e[2], e[3], out, Color.WHITE, false)
	st.index()
	_trunk = st.commit()
	return _trunk


## A stump along +Y (radius 1 at the cut, height 1, base at 0): bark sides flaring at the foot, a pale cut
## face with a ring, and a little snow settled on one side of it.
static func stump_mesh() -> ArrayMesh:
	if _stump != null:
		return _stump
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for k in n:
		var a0 := float(k) / n * TAU
		var a1 := float(k + 1) / n * TAU
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var c := PINE_TRUNK_COL if k % 3 else PINE_TRUNK_COL.darkened(0.15)
		var f0 := 1.35 + 0.3 * maxf(0.0, cos(a0 * 5.0 + 0.4))
		var f1 := 1.35 + 0.3 * maxf(0.0, cos(a1 * 5.0 + 0.4))
		var top0 := p0 + Vector3(0, 1.0 - 0.06 * float(k % 3), 0)
		var top1 := p1 + Vector3(0, 1.0 - 0.06 * float((k + 1) % 3), 0)
		_quad(st, p0 * f0, p1 * f1, top1, top0, ((p0 + p1) * 0.5).normalized(), c)
		# cut face: pale middle, a darker ring, snow on the north-west third
		var snow := k >= 7 and k <= 10
		var inner0 := top0 * Vector3(0.66, 1, 0.66)
		var inner1 := top1 * Vector3(0.66, 1, 0.66)
		_tri(st, Vector3(0, 0.99, 0), inner0, inner1, Vector3.UP, SNOW if snow else WOOD_CUT)
		_quad(st, inner0, inner1, top1, top0, Vector3.UP, SNOW if snow and k != 7 else WOOD_RING)
	st.index()
	_stump = st.commit()
	return _stump


## A log along +X (length 1 centred on 0, radius 1): bark round, cut ends with a ring.
static func log_mesh() -> ArrayMesh:
	if _log != null:
		return _log
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	for k in n:
		var a0 := float(k) / n * TAU
		var a1 := float(k + 1) / n * TAU
		var y0 := cos(a0)
		var z0 := sin(a0)
		var y1 := cos(a1)
		var z1 := sin(a1)
		var nrm := Vector3(0, (y0 + y1) * 0.5, (z0 + z1) * 0.5).normalized()
		_quad(st, Vector3(-0.5, y0, z0), Vector3(0.5, y0, z0), Vector3(0.5, y1, z1), Vector3(-0.5, y1, z1), nrm, PINE_TRUNK_COL if k % 3 else PINE_TRUNK_COL.darkened(0.15))
		for sx in [-0.5, 0.5]:
			var c0 := Vector3(sx, y0, z0)
			var c1 := Vector3(sx, y1, z1)
			var m0 := Vector3(sx, y0 * 0.62, z0 * 0.62)
			var m1 := Vector3(sx, y1 * 0.62, z1 * 0.62)
			_tri(st, Vector3(sx, 0, 0), m0, m1, Vector3(signf(sx), 0, 0), WOOD_CUT)
			_quad(st, m0, c0, c1, m1, Vector3(signf(sx), 0, 0), WOOD_RING)
	st.index()
	_log = st.commit()
	return _log


## A small flat wood chip (for the chip bursts).
static func chip_mesh() -> ArrayMesh:
	if _chip != null:
		return _chip
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(-0.5, 0, -0.3), Vector3(0.5, 0, -0.2), Vector3(0.45, 0, 0.3), Vector3(-0.4, 0, 0.25), Vector3.UP, WOOD_CUT)
	_quad(st, Vector3(-0.4, -0.12, 0.25), Vector3(0.45, -0.12, 0.3), Vector3(0.5, -0.12, -0.2), Vector3(-0.5, -0.12, -0.3), Vector3.DOWN, WOOD_RING)
	_chip = st.commit()
	return _chip


## One triangle facing `n` (Godot draws the side where the corners run clockwise; the order is fixed here).
## Vertex colours are written in linear light, like the materials' own colours, so a bark colour here
## looks the same as the same colour on a model.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, colour: bool = true) -> void:
	var order: Array = [a, c, b] if (b - a).cross(c - a).dot(n) > 0.0 else [a, b, c]
	for v: Vector3 in order:
		if colour:
			st.set_color(col.srgb_to_linear())
		st.set_normal(n)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, colour: bool = true) -> void:
	_tri(st, a, b, c, n, col, colour)
	_tri(st, a, c, d, n, col, colour)


# ------------------------------------------------------------------ the tree as a node of its own
## The tree, ready to shake and fall: a pivot at the foot of the trunk.
static func make_tree(it: Dictionary, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Tree%d" % int(it.uid)
	parent.add_child(root)
	var p: Vector2 = it.pos
	root.global_transform = Transform3D(Basis(), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.1, p.y))
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var lb := _lean_basis(it)
	var crown := Node3D.new()
	crown.name = "Crown"
	body.add_child(crown)
	var cx := tree_xf(it)
	crown.transform = Transform3D(cx.basis, cx.origin - root.global_position)
	if is_pine(it):
		var mi := MeshInstance3D.new()
		mi.mesh = pine_crown()
		crown.add_child(mi)
		var tr := MeshInstance3D.new()
		tr.name = "Trunk"
		tr.mesh = trunk_mesh()
		tr.material_override = trunk_mat()
		var tx := trunk_xf(it)
		tr.transform = Transform3D(tx.basis, tx.origin - root.global_position)
		body.add_child(tr)
	else:
		for pt: Array in MapDressing.parts(model_path(it), 1.0):
			var mi := MeshInstance3D.new()
			mi.mesh = pt[0]
			mi.transform = pt[1]
			crown.add_child(mi)
	# the notch the axe cuts where the blade lands: a pale wound with a dark rim, growing with every blow
	var notch := Node3D.new()
	notch.name = "Notch"
	notch.visible = false
	root.add_child(notch)
	for k in 2:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 1.0
		cm.radial_segments = 14
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = Toon.mat(Color("#2a170d") if k == 0 else WOOD_CUT, 0.0)
		mi.scale = Vector3(1.0, 1.0, 1.0) if k == 0 else Vector3(0.74, 1.8, 0.62)
		notch.add_child(mi)
	if lb != Basis():
		pass
	return root


## Show the notch: `f` 0..1 of the way through the trunk, facing the chopper (dir = from tree to chopper).
static func set_notch(tree: Node3D, it: Dictionary, f: float, dir: Vector2) -> void:
	var notch := tree.get_node_or_null("Notch") as Node3D
	if notch == null:
		return
	var r := trunk_r(it)
	if dir.length() < 0.01:
		dir = -(it.lean as Vector2)
	dir = dir.normalized()
	var f2 := clampf(f, 0.0, 1.0)
	var out := Vector3(dir.x, 0, dir.y)
	# the disc's axis (local Y) points out of the trunk towards the chopper; wider than tall, growing per blow
	var y := out
	var x := Vector3.UP.cross(y).normalized()
	var z := x.cross(y).normalized()
	var w := r * (0.95 + 0.6 * f2)
	var h := 0.16 + 0.14 * f2
	notch.visible = f > 0.0
	notch.transform = Transform3D(Basis(x * w, y * 0.035, z * h), out * (r * 0.95) + Vector3(0, HIT_Y + 0.1, 0))


# ------------------------------------------------------------------ tools and rocks
## Top of a rock above the ground (where the pickaxe lands).
static func rock_top(it: Dictionary) -> float:
	return 1.13 * float(LandPlan.ROCKS[int(it.rk)][1]) * float(it.sc) * 0.82


## A pickaxe built in code, in the axe model's frame (handle along +Y, the grip near 0, the head at the top
## pointing both ways along Z), so the hands hold it exactly like the axe.
static func make_pickaxe() -> Node3D:
	var root := Node3D.new()
	root.name = "Pickaxe"
	var wood := Toon.mat(Color("#9a6a44"), 0.0)
	var steel := Toon.mat(Color("#7d8590"), 0.0)
	var edge := Toon.mat(Color("#c9cfd6"), 0.0)
	var handle := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.021
	hm.bottom_radius = 0.026
	hm.height = 0.86
	hm.radial_segments = 8
	handle.mesh = hm
	handle.material_override = wood
	handle.position = Vector3(0, 0.155, 0)
	root.add_child(handle)
	var socket := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.055, 0.075, 0.075)
	socket.mesh = sm
	socket.material_override = steel
	socket.position = Vector3(0, 0.57, 0)
	root.add_child(socket)
	for sgn: float in [-1.0, 1.0]:
		# each prong curves down a little and ends in a bright point
		var prong := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.004
		pm.bottom_radius = 0.026
		pm.height = 0.25
		pm.radial_segments = 6
		prong.mesh = pm
		prong.material_override = steel
		prong.rotation = Vector3(sgn * (PI * 0.5 - 0.22), 0, 0)
		prong.position = Vector3(0, 0.555, sgn * 0.15)
		root.add_child(prong)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.002
		tm.bottom_radius = 0.009
		tm.height = 0.05
		tm.radial_segments = 6
		tip.mesh = tm
		tip.material_override = edge
		tip.rotation = prong.rotation
		tip.position = Vector3(0, 0.555 - 0.115 * sin(0.22), sgn * (0.15 + 0.12))
		root.add_child(tip)
	return root


## Sparks off steel on stone: a few bright, quick, glowing specks.
static func sparks(parent: Node, pos: Vector3, toward: Vector3) -> void:
	var b := Burst.spawn(parent, pos, Color(1.0, 0.78, 0.35), 9, 5.5, 0.05, 0.32, -14.0, 3.0)
	if b != null and toward.length() > 0.01:
		var v := b.vel
		for k in v.size():
			v[k] = v[k] * 0.7 + toward.normalized() * 2.0 + Vector3(0, 2.4, 0)
		b.vel = v


# ------------------------------------------------------------------ effects
static func chips(parent: Node, pos: Vector3, toward: Vector3, col: Color = CHIP, count: int = 14) -> void:
	var b := Burst.spawn(parent, pos, col, count, 4.2, 0.09, 0.75, -14.0, 0.0)
	if b != null and toward.length() > 0.01:
		# fling them out of the cut toward the chopper, not all round
		var v := b.vel
		for k in v.size():
			v[k] = v[k] * 0.55 + toward.normalized() * 3.2 + Vector3(0, 1.8, 0)
		b.vel = v


static func snow_off(parent: Node, top: Vector3, spread: float, amount: int = 18) -> void:
	var b := Burst.spawn(parent, top, SNOW, amount, 1.4 + spread, 0.16, 1.3, -5.0, 0.0)
	if b != null:
		b.drag = 2.4


static func puff(parent: Node, pos: Vector3, col: Color, size: float, count: int = 16) -> void:
	Burst.spawn(parent, pos, col, count, 3.4 * size, 0.32 * size, 0.9, -3.0, 0.0)


## A short call in the air ("Timber!") in the calm journal style: cream letters, ink outline, fades away.
static func call_out(parent: Node3D, pos: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.outline_size = 14
	l.pixel_size = 0.006
	l.modulate = Color("#fdf8ec")
	l.outline_modulate = Color("#2b3a8c")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	var f: Font = load("res://assets/fonts/fredoka/Fredoka-Variable.ttf") if ResourceLoader.exists("res://assets/fonts/fredoka/Fredoka-Variable.ttf") else null
	if f:
		l.font = f
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", pos + Vector3(0, 1.2, 0), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.6).set_delay(0.6)
	tw.tween_callback(l.queue_free)
