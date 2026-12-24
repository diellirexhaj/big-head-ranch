extends RefCounted
## Winter seat: builds the winter village (huge rink, boards, lights, log cabins, fire pit, skate hut,
## hot-chocolate stand, seated townspeople) and the frozen lake. Everything is made from code: merged
## vertex-colour boxes (two draw calls for the whole village), a few shared Toon materials, MultiMeshes.

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const Sitter := preload("res://scripts/ext/winter/winter_sitter.gd")
const Skate := preload("res://scripts/ext/winter/winter_skate.gd")
const ICE_SHADER := preload("res://scripts/ext/winter/toon_ice.gdshader")
const Board := preload("res://scripts/ext/winter/winter_board.gd")
const KIT := "res://assets/models/cartoon/kaykit-holiday-bits/"

const LOG_A := Color("#8a5a3a")
const LOG_B := Color("#74492e")
const PLANK := Color("#b98a5a")
const ROOF := Color("#7c3a2c")
const CREAM := Color("#f3ead6")
const RED := Color("#c8402f")
const GREEN := Color("#2f7d4f")
const DARK := Color("#2f3340")
const STONE := Color("#8d8f98")
const GOLD := Color("#d9a441")
const WARM := Color("#ffd27a")
const SNOW := Color("#f4f7fb")
const SEAT_Y := 0.515


static func _t(p: Vector3) -> Transform3D:
	return Transform3D(Basis(), p)


static func _col(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)


static func _col_cyl(body: StaticBody3D, radius: float, height: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


static func _body(parent: Node3D, surface: String = "") -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	if surface != "":
		b.set_meta("surface", surface)
	parent.add_child(b)
	return b


## One material per KIND of ice (gfx seat recipe): the rink is clean with skate scratches and mirrored
## string lights, the lake is wilder with more frost and cracks.
static func _ice_material(rink: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ICE_SHADER
	m.set_shader_parameter("specular_strength", 0.4)
	m.set_shader_parameter("rim_strength", 0.0)
	if rink:
		m.set_shader_parameter("frost_amount", 0.25)
		m.set_shader_parameter("crack_scale", 0.1)
		m.set_shader_parameter("crack_strength", 0.3)
		m.set_shader_parameter("scratch_amount", 0.55)
		m.set_shader_parameter("lights_amount", 0.14)
		m.set_shader_parameter("lights_height", 5.0)
	else:
		m.set_shader_parameter("frost_amount", 0.6)
		m.set_shader_parameter("crack_strength", 0.7)
	return m


static func _prompt(parent: Node3D, pos: Vector3, radius: float, p_fn: Callable, a_fn: Callable) -> void:
	var it := Interactable.new()
	it.interact_radius = radius
	it.prompt_fn = p_fn
	it.action_fn = a_fn
	it.add_to_group("interactable")
	it.position = pos
	parent.add_child(it)


static func _text(parent: Node3D, xf: Transform3D, text: String, size: int, col: Color, vis: float = 90.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		l.font = load(MapBuilder.SIGN_FONT)
	l.transform = xf
	l.visibility_range_end = vis
	parent.add_child(l)
	return l


# ============================================================================ entry
static func build(root: Node3D) -> void:
	var v := Node3D.new()
	v.name = "WinterVillage"
	root.add_child(v)
	var ctrl: Node3D = Skate.new()
	ctrl.name = "WinterCtrl"
	var st := Props.vc_begin()       # gets snow on top (roofs, stones)
	var st2 := Props.vc_begin()      # stays clean (boards, furniture, walls)
	var glow := Props.vc_begin()     # lantern glass, lamp heads
	var body := _body(v)
	var folk: Array = []             # rows [pos, yaw, seed, standing, chat_yaw]
	var mugs: Array = []
	# --- rh2 seat --- split (new map with the plan's ice anchor): the rink in its own node on the lake ice
	var split := Geo.split()
	var ice := v
	var ist := st
	var ist2 := st2
	var iglow := glow
	var ibody := body
	if split:
		ice = Node3D.new()
		ice.name = "WinterRink"
		root.add_child(ice)
		ist = Props.vc_begin()
		ist2 = Props.vc_begin()
		iglow = Props.vc_begin()
		ibody = _body(ice)
	_rink(ice, ist, ist2, ibody)
	_lights(ice, ist2, iglow)
	_scoreboard(ice, ist2, ctrl)
	_course(ice, ist, ist2, ibody, ctrl)
	var npcs := [2, 3, 2, 3, 2, 2]
	if split:
		_shore_layout(v, st, st2, glow, body, ctrl, folk, mugs, npcs)
	else:
		var base := Vector3(Geo.RINK_C.x, Geo.L, Geo.RINK_C.y)
		for i in 3:
			var lx := -27.0 + 27.0 * i
			_cabin(v, st, st2, glow, body, base + Vector3(lx, 0, -27.5), 0.0, i, ctrl, folk, mugs, npcs[i])
			_cabin(v, st, st2, glow, body, base + Vector3(lx, 0, 27.5), PI, 3 + i, ctrl, folk, mugs, npcs[3 + i])
		_fire_pit(v, st, st2, body, ctrl, folk, Vector3(-306.0, Geo.L, 148.0))   # clear of the neighbour farm's field (z 161..185)
		_skate_hut(v, st, st2, glow, body, ctrl, Vector3(-205.0, Geo.L, 175.0), PI)
		_cocoa_stand(v, st, st2, glow, body, folk, mugs, Vector3(-205.0, Geo.L, 157.0), 0.0)
		ctrl.add_roof(Transform3D(Basis(Vector3.UP, PI), Vector3(-205.0, Geo.L, 175.0)), 2.7, 2.2, 2.6)
		ctrl.add_roof(Transform3D(Basis(), Vector3(-205.0, Geo.L, 157.0) + Vector3(0, 0, 0.15)), 1.6, 1.45, 2.5)
	Props.vc_commit(st, v, 1.0)
	Props.vc_commit(st2, v, 0.0)
	var gm := Props.vc_commit(glow, v, 0.0, 0.0, false)
	gm.material_override = Toon.mat(Color("#ffbf6a"), 0.0, 1.7)
	if split:
		Props.vc_commit(ist, ice, 1.0)
		Props.vc_commit(ist2, ice, 0.0)
		var igm := Props.vc_commit(iglow, ice, 0.0, 0.0, false)
		igm.material_override = Toon.mat(Color("#ffbf6a"), 0.0, 1.7)
	_mugs(v, mugs)
	ice.add_child(ctrl)   # the controller's own numbers are the rink's (skating, course, marks)
	for i in ctrl.seats.size():
		var s: Dictionary = ctrl.seats[i]
		_prompt(v, (s.pos as Vector3) + Vector3(0, 0.5, 0), 1.3, func(_p: Node) -> String: return ctrl.seat_prompt(i), func(_p: Node) -> void: ctrl.sit(i))
	if not OS.get_cmdline_user_args().has("--no-folk"):
		for row in folk:
			var n: Node3D = Sitter.new()
			n.position = row[0]
			n.rotation.y = row[1]
			v.add_child(n)
			n.setup(int(row[2]), bool(row[3]), float(row[4]))
	_rehouse(v, ctrl, ice)   # --- rh2 seat --- built in today's numbers; now the village (and the rink) move onto the new map
	Geo.sync()
	if Geo.LAKE_ON and not Geo.PLAN_LAKE:   # --- rh2 seat --- on the new map the plan's lake replaces the winter seat's own (lead, 12:10)
		load("res://scripts/ext/winter/winter_lake.gd").build(root, ctrl)
	elif Geo.PLAN_LAKE:   # --- rh2 seat --- ice-fishing huts on the plan's lake and holes on its rivers (lead, 15:20)
		(load("res://scripts/ext/rh2/rh2_fishing.gd") as GDScript).call("build", root, ctrl)


## --- rh2 seat --- Re-housing (docs/full/MAP_PLAN.md section 5): the village was built in today's numbers under v;
## carry what the controller keeps in world numbers (seats, roofs, fire), then move v once. Identity on today's map.
## On the new map the village (160 x 63 m) is deeper than the land between Lakeshore Drive and the shore: its lake
## side stands on a snow terrace built out onto the ice (tiles only where the ground is below the village floor).
static func _rehouse(v: Node3D, ctrl: Node3D, ice: Node3D) -> void:
	if not MapPlan.rehoused("rink"):
		return
	var xf := Geo.vxf()   # the village's frame: its pad (split: the pad's own numbers)
	var yaw := xf.basis.get_euler().y
	for s: Dictionary in ctrl.seats:
		s["pos"] = xf * (s["pos"] as Vector3)
		s["yaw"] = float(s["yaw"]) + yaw
		if s.has("out"):
			s["out"] = xf.basis * (s["out"] as Vector3)
	var inv := xf.affine_inverse()
	for r: Array in ctrl.roofs:
		r[0] = (r[0] as Transform3D) * inv
	ctrl.fire_pos = xf * ctrl.fire_pos
	v.transform = xf
	if ice != v:
		ice.transform = Geo._ice_xf
		_ice_path(v, xf)
		return
	_terrace(v, xf)


## --- rh2 seat --- the split layout on the shore pad (pad numbers, +Z to Lakeshore Drive, y = L on the floor): six
## cabins in two rows of three looking out over the lake, the skate hut and the cocoa stand either side of the path
## down to the ice, the fire pit by the road. The rink stands out on the ice (_rink etc. under WinterRink).
static func _shore_layout(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, ctrl: Node3D, folk: Array, mugs: Array, npcs: Array) -> void:
	var y := Geo.L
	var xs := [-22.6, -16.6, -10.6, 10.6, 16.6, 22.6]
	for i in 6:
		_cabin(v, st, st2, glow, body, Vector3(xs[i], y, -3.0), PI, i, ctrl, folk, mugs, npcs[i])
	_fire_pit(v, st, st2, body, ctrl, folk, Vector3(-16.6, y, 6.6))
	var hut := Vector3(-5.6, y, 5.6)
	_skate_hut(v, st, st2, glow, body, ctrl, hut, PI * 0.5)
	_cocoa_stand(v, st, st2, glow, body, folk, mugs, Geo.SHORE_COCOA, -PI * 0.5)
	ctrl.add_roof(Transform3D(Basis(Vector3.UP, PI * 0.5), hut), 2.7, 2.2, 2.6)
	ctrl.add_roof(Transform3D(Basis(Vector3.UP, -PI * 0.5), Geo.SHORE_COCOA) * Transform3D(Basis(), Vector3(0, 0, 0.15)), 1.6, 1.45, 2.5)


## --- rh2 seat --- a plank path from the shore pad down to the rink's south side on the ice (world numbers).
static func _ice_path(v: Node3D, xf: Transform3D) -> void:
	var a3 := xf * Vector3(0.0, Geo.L, -6.0)
	var b3 := Geo.rw(Vector3(Geo.RINK_C.x, Geo.L, Geo.RINK_C.y + Geo.HZ + 1.2))
	var pts: Array = [Vector2(a3.x, a3.z)]
	var pf: Dictionary = {}
	for f: Dictionary in MapPlan.features():
		if String(f.get("id", "")) == "rink_path":
			pf = f
	if pf.get("pts") is Array:   # the plan's path from the pad down to the ice
		pts = []
		for q: Array in pf["pts"]:
			pts.append(Vector2(float(q[0]), float(q[1])))
	pts.append(Vector2(b3.x, b3.z))
	var st := Props.vc_begin()
	var k := 0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if a.distance_to(b) < 0.5:
			continue
		var dir := (b - a).normalized()
		var yaw := atan2(dir.x, dir.y)
		var steps := int(a.distance_to(b) / 0.7)
		for j in steps:
			var q := a.lerp(b, (float(j) + 0.5) / float(maxi(steps, 1)))
			var gy := MapPlan.surface_height(q.x, q.y)
			Props.vc_box(st, Vector3(1.6, 0.06, 0.5), Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, gy + 0.03, q.y)), PLANK if k % 3 != 0 else LOG_A)
			k += 1
	var root := v.get_parent() as Node3D
	var n := Node3D.new()
	n.name = "WinterIcePath"
	root.add_child(n)
	Props.vc_commit(st, n, 0.0)


## --- rh2 seat --- Snow terrace tiles (4 m) under the village wherever the plan's ground lies below its floor.
static func _terrace(v: Node3D, xf: Transform3D) -> void:
	var st := Props.vc_begin()
	var body := _body(v)
	body.name = "Terrace"
	var cell := 4.0
	var n := 0
	var floor_y := Geo.L - 0.03
	var x0 := Geo.VILLAGE.position.x - 2.0
	var z0 := Geo.VILLAGE.position.y - 2.0
	var nx := int(ceil((Geo.VILLAGE.size.x + 4.0) / cell))
	var nz := int((Geo.VILLAGE.size.y + 2.0) / cell)   # stops at the front edge: the ramp takes the street side
	for ix in nx:
		for iz in nz:
			n += _tile(st, body, xf, Vector3(x0 + (ix + 0.5) * cell, 0.0, z0 + (iz + 0.5) * cell), cell, floor_y)
	# a gentle ramp along the street side: from the terrace down to the pad and the sidewalk
	var rise := Geo.L - 0.03 - (xf.affine_inverse() * MapPlan.door("rink")).y
	if rise > 0.02:
		var run := 3.2
		var tilt := atan2(rise, run)
		var rx := Geo.VILLAGE.size.x + 4.0
		var rc := Vector3(Geo.VILLAGE.position.x + Geo.VILLAGE.size.x * 0.5, floor_y - rise * 0.5 - 0.05, Geo.VILLAGE.end.y + run * 0.5)
		var rxf := Transform3D(Basis(Vector3.RIGHT, tilt), rc)
		Props.vc_box(st, Vector3(rx, 0.1, run / cos(tilt)), rxf, SNOW)
		_col(body, Vector3(rx, 0.1, run / cos(tilt)), rxf)
	if n == 0:
		return
	Props.vc_commit(st, v, 1.0)
	print("[rh2] rink terrace: %d tiles of %.0f m out over the low shore and the ice" % [n, cell])


## --- rh2 seat --- one terrace tile (or four smaller ones where the ground under it falls away fast, as on the lake's
## bank, so no tile is mostly buried). Returns the number of tiles laid.
static func _tile(st: SurfaceTool, body: StaticBody3D, xf: Transform3D, c: Vector3, size: float, floor_y: float) -> int:
	var lo := INF
	var hi := -INF
	for o: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]:
		var w := xf * (c + Vector3(o.x, 0.0, o.y) * size * 0.5)
		var gy := (xf.affine_inverse() * Vector3(w.x, MapPlan.surface_height(w.x, w.z), w.z)).y
		lo = minf(lo, gy)
		hi = maxf(hi, gy)
	if lo > floor_y - 0.06:
		return 0
	if hi - lo > 0.35 and size > 1.1:
		var k := 0
		for o: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			k += _tile(st, body, xf, c + Vector3(o.x, 0.0, o.y) * size * 0.25, size * 0.5, floor_y)
		return k
	var bottom := lo - 0.12
	var h := floor_y - bottom
	Props.vc_box(st, Vector3(size - 0.03, h, size - 0.03), _t(Vector3(c.x, bottom + h * 0.5, c.z)), SNOW)
	_col(body, Vector3(size, h, size), _t(Vector3(c.x, bottom + h * 0.5, c.z)))
	return 1


# ============================================================================ the rink
static func _rink(v: Node3D, st: SurfaceTool, st2: SurfaceTool, body: StaticBody3D) -> void:
	var c := Vector3(Geo.RINK_C.x, 0.0, Geo.RINK_C.y)
	var pts := Geo.outline(8)
	var ist := SurfaceTool.new()
	ist.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size():
		for q in [Vector2.ZERO, pts[i], pts[(i + 1) % pts.size()]]:
			ist.set_normal(Vector3.UP)
			ist.add_vertex(Vector3(c.x + (q as Vector2).x, Geo.ICE_Y, c.z + (q as Vector2).y))
	var ice := MeshInstance3D.new()
	ice.name = "RinkIce"
	ice.mesh = ist.commit()
	ice.material_override = _ice_material(true)
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(ice)
	var ib := _body(v, "ice")
	var cy := Geo.ICE_Y - 0.25
	_col(ib, Vector3(Geo.HX * 2.0, 0.5, (Geo.HZ - Geo.CR) * 2.0), _t(Vector3(c.x, cy, c.z)))
	_col(ib, Vector3((Geo.HX - Geo.CR) * 2.0, 0.5, Geo.HZ * 2.0), _t(Vector3(c.x, cy, c.z)))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_col_cyl(ib, Geo.CR, 0.5, Vector3(c.x + sx * (Geo.HX - Geo.CR), cy, c.z + sz * (Geo.HZ - Geo.CR)))
	# boards: corners in short pieces, straights split around a gate in the middle of each side
	var bp := Geo.outline(8, 0.12)
	for k in 4:
		for i in 8:
			_board(st2, body, _w(bp[k * 9 + i]), _w(bp[k * 9 + i + 1]))
		var a: Vector2 = bp[k * 9 + 8]
		var b: Vector2 = bp[((k + 1) % 4) * 9]
		var d := (b - a).normalized()
		var m := (a + b) * 0.5
		var gap := 1.7 if k % 2 == 0 else 2.1
		_board(st2, body, _w(a), _w(m - d * gap))
		_board(st2, body, _w(m + d * gap), _w(b))
		for s in [-1.0, 1.0]:
			var gp := _w(m + d * gap * s)
			Props.vc_box(st2, Vector3(0.3, 1.7, 0.3), _t(gp + Vector3(0, 0.85, 0)), RED)
			Props.vc_box(st2, Vector3(0.36, 0.1, 0.36), _t(gp + Vector3(0, 1.75, 0)), CREAM)
	# snow island with the big tree
	var isl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = Geo.ISLAND_R - 0.35
	cm.bottom_radius = Geo.ISLAND_R
	cm.height = 0.45
	cm.radial_segments = 20
	isl.mesh = cm
	isl.material_override = Toon.mat(SNOW, 1.0)
	isl.position = Vector3(c.x, Geo.ICE_Y + 0.22, c.z)
	v.add_child(isl)
	_col_cyl(body, Geo.ISLAND_R, 1.1, Vector3(c.x, Geo.ICE_Y + 0.5, c.z))
	_col_cyl(body, 1.3, 6.0, Vector3(c.x, Geo.ICE_Y + 3.0, c.z))
	var tree := Props.load_model(KIT + "christmas_tree_decorated.glb", 2.4, 0.25)
	if tree:
		tree.position = Vector3(c.x, Geo.ICE_Y + 0.42, c.z)
		v.add_child(tree)
	var pres := ["present_A_red.glb", "present_B_green.glb", "present_C_blue.glb", "present_D_red.glb", "present_E_green.glb"]
	for i in pres.size():
		var pm := Props.load_model(KIT + pres[i], 1.5, 0.2)
		if pm:
			var a2 := 0.6 + i * 1.25
			pm.position = Vector3(c.x + cos(a2) * 2.2, Geo.ICE_Y + 0.44, c.z + sin(a2) * 2.2)
			pm.rotation.y = a2 * 1.7
			Props.set_vis_range(pm, 70.0)
			v.add_child(pm)


static func _w(q: Vector2) -> Vector3:
	return Vector3(Geo.RINK_C.x + q.x, Geo.L, Geo.RINK_C.y + q.y)


static func _board(st: SurfaceTool, body: StaticBody3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var ln := d.length()
	if ln < 0.05:
		return
	var z := d / ln
	var bas := Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)
	var mid := (a + b) * 0.5
	Props.vc_box(st, Vector3(0.2, 1.0, ln + 0.04), Transform3D(bas, mid + Vector3(0, 0.5, 0)), CREAM)
	Props.vc_box(st, Vector3(0.3, 0.09, ln + 0.07), Transform3D(bas, mid + Vector3(0, 1.04, 0)), RED)
	Props.vc_box(st, Vector3(0.26, 0.2, ln + 0.05), Transform3D(bas, mid + Vector3(0, 0.1, 0)), Color("#efc54a"))
	_col(body, Vector3(0.3, 1.2, ln + 0.1), Transform3D(bas, mid + Vector3(0, 0.6, 0)))


# ============================================================================ lights, speakers
const POSTS := [Vector2(40.9, 11), Vector2(30, 22.9), Vector2(10, 22.9), Vector2(-10, 22.9), Vector2(-30, 22.9), Vector2(-40.9, 11),
	Vector2(-40.9, -11), Vector2(-30, -22.9), Vector2(-10, -22.9), Vector2(10, -22.9), Vector2(30, -22.9), Vector2(40.9, -11)]


static func _lights(v: Node3D, st2: SurfaceTool, glow: SurfaceTool) -> void:
	var tops: Array = []
	for q in POSTS:
		var p := _w(q)
		Props.vc_box(st2, Vector3(0.16, 5.4, 0.16), _t(p + Vector3(0, 2.7, 0)), Color("#2d4a3a"))
		Props.vc_box(st2, Vector3(0.42, 0.08, 0.42), _t(p + Vector3(0, 5.42, 0)), Color("#2d4a3a"))
		Props.vc_box(glow, Vector3(0.3, 0.32, 0.3), _t(p + Vector3(0, 5.2, 0)), WARM)
		tops.append(p + Vector3(0, 5.3, 0))
	var per: Array = []
	var rad: Array = []
	var top := Vector3(Geo.RINK_C.x, Geo.ICE_Y + 8.4, Geo.RINK_C.y)
	for i in tops.size():
		per.append([tops[i], tops[(i + 1) % tops.size()]])
		var tp: Vector3 = tops[i]
		rad.append([tp, top + (tp - top).normalized() * 0.5])
	MapBuilder.string_lights(v, per, 0.8, 0.9, true)
	MapBuilder.string_lights(v, rad, 1.3, 1.0, true)
	for q in [Vector2(-26, -11), Vector2(26, -11), Vector2(-26, 11), Vector2(26, 11), Vector2(0, -13), Vector2(0, 13)]:
		MapBuilder._night_light(v, _w(q) + Vector3(0, 5.0, 0), Color("#ffe6bd"), 1.7, 26.0)
	# speakers on the four corner posts, pointing at the ice
	for i in [1, 4, 7, 10]:
		var p2 := _w(POSTS[i]) + Vector3(0, 4.2, 0)
		var to_c := (Vector3(Geo.RINK_C.x, p2.y, Geo.RINK_C.y) - p2).normalized()
		var bas := Basis(Vector3.UP.cross(to_c).normalized(), Vector3.UP, to_c)
		Props.vc_box(st2, Vector3(0.5, 0.7, 0.4), Transform3D(bas, p2 + to_c * 0.3), DARK)
		Props.vc_box(st2, Vector3(0.34, 0.34, 0.05), Transform3D(bas, p2 + to_c * 0.52 + Vector3(0, -0.12, 0)), Color("#6c7284"))
		Props.vc_box(st2, Vector3(0.16, 0.16, 0.05), Transform3D(bas, p2 + to_c * 0.52 + Vector3(0, 0.2, 0)), Color("#6c7284"))


static func _scoreboard(v: Node3D, st2: SurfaceTool, ctrl: Node3D) -> void:
	var p := _w(Vector2(20.0, -(Geo.HZ + 1.5)))
	for sx in [-2.7, 2.7]:
		Props.vc_box(st2, Vector3(0.22, 2.4, 0.22), _t(p + Vector3(sx, 1.2, 0)), Color("#2d4a3a"))
	Props.vc_box(st2, Vector3(6.4, 3.0, 0.2), _t(p + Vector3(0, 3.8, 0)), DARK)
	Props.vc_box(st2, Vector3(6.7, 0.16, 0.3), _t(p + Vector3(0, 5.36, 0)), GOLD)
	Props.vc_box(st2, Vector3(6.7, 0.16, 0.3), _t(p + Vector3(0, 2.24, 0)), GOLD)
	_text(v, _t(p + Vector3(0, 4.85, 0.12)), "BEST COURSE TIMES", 72, GOLD, 140.0)
	var l := _text(v, _t(p + Vector3(0, 3.55, 0.12)), "", 46, CREAM, 110.0)
	l.line_spacing = -6.0
	ctrl.board_label = l


# ============================================================================ cabins
static func _shell(st: SurfaceTool, st2: SurfaceTool, body: StaticBody3D, xf: Transform3D, w: float, d: float) -> void:
	Props.vc_box(st2, Vector3(w, 0.06, d), xf * _t(Vector3(0, 0.03, 0)), Color("#5a3b26"))
	for k in int(w / 0.5):
		Props.vc_box(st2, Vector3(0.025, 0.004, d - 0.1), xf * _t(Vector3(-w * 0.5 + 0.5 * (k + 0.5), 0.062, 0)), Color("#3f2818"))
	for i in 8:
		var ca := LOG_A if i % 2 == 0 else LOG_B
		var cb := LOG_B if i % 2 == 0 else LOG_A
		var y := 0.155 + i * 0.31
		Props.vc_box(st2, Vector3(w + 0.3, 0.31, 0.3), xf * _t(Vector3(0, y, -d * 0.5 + 0.15)), ca)
		for sx in [-1.0, 1.0]:
			var x: float = sx * (w * 0.5 - 0.15)
			if i >= 3 and i <= 5:
				Props.vc_box(st2, Vector3(0.3, 0.31, 0.95), xf * _t(Vector3(x, y, -d * 0.5 + 0.475)), cb)
				Props.vc_box(st2, Vector3(0.3, 0.31, 0.95), xf * _t(Vector3(x, y, d * 0.5 - 0.475)), cb)
			else:
				Props.vc_box(st2, Vector3(0.3, 0.31, d + 0.3), xf * _t(Vector3(x, y, 0)), cb)
	Props.vc_box(st2, Vector3(w + 0.3, 0.31, 0.3), xf * _t(Vector3(0, 2.325, d * 0.5 - 0.15)), LOG_A)
	for k in 4:
		var hh := 0.155 + k * 0.31
		var half := d * 0.5 - hh / 0.627
		for sx in [-1.0, 1.0]:
			Props.vc_box(st2, Vector3(0.3, 0.31, half * 2.0), xf * _t(Vector3(sx * (w * 0.5 - 0.15), 2.48 + hh, 0)), LOG_A if k % 2 == 0 else LOG_B)
	# snowy roof, ridge beam, chimney
	var pitch := 0.56
	var run := d * 0.5 + 0.45
	var slope := run / cos(pitch) + 0.06
	var yc := 2.56 - 0.45 * 0.627 + run * 0.627 * 0.5
	Props.vc_box(st, Vector3(w + 0.9, 0.16, slope), xf * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, yc, run * 0.5)), ROOF)
	Props.vc_box(st, Vector3(w + 0.9, 0.16, slope), xf * Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0, yc, -run * 0.5)), ROOF)
	Props.vc_box(st, Vector3(w + 1.0, 0.2, 0.34), xf * _t(Vector3(0, yc + run * 0.627 * 0.5 + 0.05, 0)), LOG_B)
	Props.vc_box(st, Vector3(0.7, 1.7, 0.7), xf * _t(Vector3(w * 0.5 - 1.3, 3.5, -1.0)), STONE)
	Props.vc_box(st, Vector3(0.86, 0.14, 0.86), xf * _t(Vector3(w * 0.5 - 1.3, 4.4, -1.0)), Color("#6f717a"))
	_col(body, Vector3(w, 2.5, 0.3), xf * _t(Vector3(0, 1.25, -d * 0.5 + 0.15)))
	for sx in [-1.0, 1.0]:
		_col(body, Vector3(0.3, 2.5, d), xf * _t(Vector3(sx * (w * 0.5 - 0.15), 1.25, 0)))
	# a plank ceiling with two beams, so nobody inside looks up into the snowy roof
	Props.vc_box(st2, Vector3(w - 0.3, 0.05, d - 0.3), xf * _t(Vector3(0, 2.5, 0)), Color("#d8c3a0"))
	for bz in [-d * 0.22, d * 0.22]:
		Props.vc_box(st2, Vector3(w - 0.3, 0.14, 0.16), xf * _t(Vector3(0, 2.42, bz)), LOG_B)


## One flat quad facing out of r x u (seen from outside only: from inside you look through it).
static func _quad(st: SurfaceTool, xf: Transform3D, c: Vector3, r: Vector3, u: Vector3, col: Color) -> void:
	var p := [c - r - u, c + r - u, c + r + u, c - r + u]
	var n := (xf.basis * r.cross(u)).normalized()
	for idx in [0, 2, 1, 0, 3, 2]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(xf * (p[idx] as Vector3))


## Closes the front of a _shell: log wall with a door opening (door leaf swung open), two windows,
## warm glass in every window (glows from outside, clear from inside), a wreath over the door.
static func _front_wall(st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, xf: Transform3D, w: float, d: float) -> void:
	var z := d * 0.5 - 0.15
	var dh := 0.65                                  # half door width
	var wx0 := 1.2
	var wx1 := minf(2.05, w * 0.5 - 0.55)
	var ends := w * 0.5 + 0.15
	for i in 7:
		var ca := LOG_A if i % 2 == 1 else LOG_B
		var y := 0.155 + i * 0.31
		var segs: Array = [[-ends, -dh], [dh, ends]]
		if i >= 3 and i <= 5:
			segs = [[-ends, -wx1], [-wx0, -dh], [dh, wx0], [wx1, ends]]
		for sg: Array in segs:
			var a: float = sg[0]
			var b: float = sg[1]
			Props.vc_box(st2, Vector3(b - a, 0.31, 0.3), xf * _t(Vector3((a + b) * 0.5, y, z)), ca)
	# door frame and the open door leaf
	for sx in [-1.0, 1.0]:
		Props.vc_box(st2, Vector3(0.12, 2.17, 0.36), xf * _t(Vector3(sx * (dh + 0.02), 1.085, z)), PLANK)
	Props.vc_box(st2, Vector3(1.54, 0.12, 0.36), xf * _t(Vector3(0, 2.15, z)), PLANK)
	var hinge := Vector3(-dh, 0, z + 0.18)
	var leaf := Basis(Vector3.UP, -1.2)
	Props.vc_box(st2, Vector3(1.26, 2.05, 0.07), xf * Transform3D(leaf, hinge + leaf * Vector3(0.63, 1.04, 0.04)), Color("#5b4636"))
	Props.vc_box(st2, Vector3(0.08, 0.08, 0.08), xf * Transform3D(leaf, hinge + leaf * Vector3(1.1, 1.0, 0.1)), GOLD)
	# wreath over the door
	for k in 10:
		var a2 := TAU * k / 10.0
		Props.vc_box(st2, Vector3(0.1, 0.1, 0.06), xf * _t(Vector3(1.0 + cos(a2) * 0.16, 1.55 + sin(a2) * 0.16, z + 0.19)), GREEN)
	Props.vc_box(st2, Vector3(0.09, 0.09, 0.05), xf * _t(Vector3(1.0, 1.4, z + 0.23)), RED)
	# window glass (front: two, sides: one each) with cream crosses
	for sx in [-1.0, 1.0]:
		var wc := Vector3(sx * (wx0 + wx1) * 0.5, 1.4, d * 0.5 - 0.05)
		_quad(glow, xf, wc, Vector3((wx1 - wx0) * 0.5, 0, 0), Vector3(0, 0.465, 0), WARM)
		Props.vc_box(st2, Vector3(wx1 - wx0, 0.06, 0.06), xf * _t(wc + Vector3(0, 0, 0.03)), CREAM)
		Props.vc_box(st2, Vector3(0.06, 0.93, 0.06), xf * _t(wc + Vector3(0, 0, 0.03)), CREAM)
		var sc := Vector3(sx * (w * 0.5 - 0.02), 1.4, 0)
		var half := d * 0.5 - 0.95
		_quad(glow, xf, sc, Vector3(0, 0, -half * sx), Vector3(0, 0.465, 0), WARM)
		Props.vc_box(st2, Vector3(0.06, 0.06, half * 2.0), xf * _t(sc + Vector3(sx * 0.03, 0, 0)), CREAM)
		Props.vc_box(st2, Vector3(0.06, 0.93, 0.06), xf * _t(sc + Vector3(sx * 0.03, 0, 0)), CREAM)
		_col(body, Vector3(ends - dh, 2.5, 0.3), xf * _t(Vector3(sx * (ends + dh) * 0.5, 1.25, z)))


static func _lantern(st2: SurfaceTool, glow: SurfaceTool, xf: Transform3D, p: Vector3, drop: float) -> void:
	Props.vc_box(st2, Vector3(0.03, drop, 0.03), xf * _t(p + Vector3(0, drop * 0.5 + 0.17, 0)), DARK)
	Props.vc_box(st2, Vector3(0.26, 0.05, 0.26), xf * _t(p + Vector3(0, 0.17, 0)), DARK)
	Props.vc_box(glow, Vector3(0.2, 0.28, 0.2), xf * _t(p), WARM)
	Props.vc_box(st2, Vector3(0.24, 0.04, 0.24), xf * _t(p + Vector3(0, -0.16, 0)), DARK)


static func _sign_plank(v: Node3D, st2: SurfaceTool, xf: Transform3D, p: Vector3, text: String, width: float) -> void:
	Props.vc_box(st2, Vector3(width, 0.62, 0.08), xf * _t(p), CREAM)
	Props.vc_box(st2, Vector3(width + 0.14, 0.08, 0.12), xf * _t(p + Vector3(0, 0.35, 0)), GOLD)
	Props.vc_box(st2, Vector3(width + 0.14, 0.08, 0.12), xf * _t(p + Vector3(0, -0.35, 0)), GOLD)
	_text(v, xf * _t(p + Vector3(0, 0, 0.05)), text, 44, Color("#2b3a8c"), 70.0)


static func _cabin(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, pos: Vector3, yaw: float, idx: int, ctrl: Node3D, folk: Array, mugs: Array, npcs: int) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var w := 5.4
	var d := 4.4
	_shell(st, st2, body, xf, w, d)
	_front_wall(st2, glow, body, xf, w, d)
	ctrl.add_roof(xf, w * 0.5, d * 0.5, 2.5)
	_lantern(st2, glow, xf, Vector3(0, 1.95, 1.55), 0.2)
	_lantern(st2, glow, xf, Vector3(0, 2.25, -0.4), 0.5)
	MapBuilder._night_light(v, xf * Vector3(0, 2.0, 0.6), Color("#ffc98a"), 1.5, 8.5)
	# table and two benches
	var tz := -0.25
	Props.vc_box(st2, Vector3(0.8, 0.07, 2.1), xf * _t(Vector3(0, 0.8, tz)), PLANK)
	for sx in [-0.3, 0.3]:
		for sz in [-0.9, 0.9]:
			Props.vc_box(st2, Vector3(0.09, 0.74, 0.09), xf * _t(Vector3(sx, 0.4, tz + sz)), LOG_B)
	_col(body, Vector3(0.8, 0.83, 2.1), xf * _t(Vector3(0, 0.415, tz)))
	var blanket := [RED, GREEN, Color("#3d6fb0"), Color("#c98a2f")]
	for side in 2:
		var bx := -0.95 if side == 0 else 0.95
		Props.vc_box(st2, Vector3(0.4, 0.07, 2.1), xf * _t(Vector3(bx, SEAT_Y - 0.035, tz)), PLANK)
		for sz in [-0.85, 0.85]:
			Props.vc_box(st2, Vector3(0.34, SEAT_Y - 0.07, 0.09), xf * _t(Vector3(bx, (SEAT_Y - 0.07) * 0.5, tz + sz)), LOG_B)
		_col(body, Vector3(0.4, SEAT_Y, 2.1), xf * _t(Vector3(bx, SEAT_Y * 0.5, tz)))
		# a folded blanket over the back end of each bench
		var bc: Color = blanket[(idx + side) % blanket.size()]
		Props.vc_box(st2, Vector3(0.44, 0.035, 0.42), xf * _t(Vector3(bx, SEAT_Y + 0.018, tz - 0.02)), bc)
		Props.vc_box(st2, Vector3(0.035, 0.26, 0.42), xf * _t(Vector3(bx + signf(bx) * 0.22, SEAT_Y - 0.1, tz - 0.02)), bc)
		Props.vc_box(st2, Vector3(0.45, 0.037, 0.06), xf * _t(Vector3(bx, SEAT_Y + 0.019, tz - 0.02)), CREAM)
	# cosy inside: a rug under the table, a shelf of jars and mugs, a framed winter picture, a little tree
	Props.vc_box(st2, Vector3(2.7, 0.02, 3.1), xf * _t(Vector3(0, 0.07, tz)), Color("#a8483a"))
	Props.vc_box(st2, Vector3(2.3, 0.024, 2.7), xf * _t(Vector3(0, 0.072, tz)), Color("#8e3a30"))
	Props.vc_box(st2, Vector3(2.0, 0.026, 0.08), xf * _t(Vector3(0, 0.074, tz - 1.2)), CREAM)
	Props.vc_box(st2, Vector3(2.0, 0.026, 0.08), xf * _t(Vector3(0, 0.074, tz + 1.2)), CREAM)
	var back := -d * 0.5 + 0.3
	Props.vc_box(st2, Vector3(1.6, 0.06, 0.26), xf * _t(Vector3(1.3, 1.5, back + 0.13)), PLANK)
	for sx in [0.65, 1.95]:
		Props.vc_box(st2, Vector3(0.05, 0.2, 0.2), xf * _t(Vector3(sx, 1.38, back + 0.1)), LOG_B)
	var jar := [Color("#c98a2f"), RED, CREAM, GREEN, Color("#3d6fb0"), Color("#d9a441")]
	for k in 6:
		var hh := 0.14 + 0.05 * (k % 3)
		Props.vc_box(st2, Vector3(0.13, hh, 0.13), xf * _t(Vector3(0.65 + 0.24 * k, 1.53 + hh * 0.5, back + 0.13)), jar[(k + idx) % jar.size()])
	Props.vc_box(st2, Vector3(0.9, 0.66, 0.05), xf * _t(Vector3(-1.2, 1.75, back + 0.03)), Color("#6b4426"))
	Props.vc_box(st2, Vector3(0.76, 0.3, 0.05), xf * _t(Vector3(-1.2, 1.86, back + 0.05)), Color("#9cc3e6"))
	Props.vc_box(st2, Vector3(0.76, 0.22, 0.05), xf * _t(Vector3(-1.2, 1.6, back + 0.05)), Color("#f1f4f8"))
	Props.vc_box(st2, Vector3(0.12, 0.2, 0.05), xf * _t(Vector3(-1.0, 1.78, back + 0.06)), GREEN)
	for k in 4:
		var tw := 0.62 - k * 0.14
		Props.vc_box(st2, Vector3(tw, 0.26, tw), xf * _t(Vector3(-w * 0.5 + 0.6, 0.45 + k * 0.24, back + 0.35)), GREEN if k % 2 == 0 else Color("#2a6a44"))
	Props.vc_box(st2, Vector3(0.3, 0.3, 0.3), xf * _t(Vector3(-w * 0.5 + 0.6, 0.2, back + 0.35)), RED)
	Props.vc_box(glow, Vector3(0.1, 0.1, 0.1), xf * _t(Vector3(-w * 0.5 + 0.6, 1.42, back + 0.35)), GOLD)
	# a little iron wood stove with a glowing door in the front corner, window sills inside
	Props.vc_box(st2, Vector3(0.62, 0.72, 0.56), xf * _t(Vector3(w * 0.5 - 0.55, 0.42, d * 0.5 - 0.75)), DARK)
	Props.vc_box(st2, Vector3(0.7, 0.06, 0.64), xf * _t(Vector3(w * 0.5 - 0.55, 0.8, d * 0.5 - 0.75)), Color("#22252c"))
	Props.vc_box(glow, Vector3(0.04, 0.22, 0.3), xf * _t(Vector3(w * 0.5 - 0.87, 0.4, d * 0.5 - 0.75)), Color("#ff9a4a"))
	Props.vc_box(st2, Vector3(0.14, 1.75, 0.14), xf * _t(Vector3(w * 0.5 - 0.55, 1.65, d * 0.5 - 0.75)), Color("#3a3d42"))
	Props.vc_box(st2, Vector3(0.9, 0.04, 0.9), xf * _t(Vector3(w * 0.5 - 0.55, 0.075, d * 0.5 - 0.75)), STONE)
	for sx in [-1.0, 1.0]:
		Props.vc_box(st2, Vector3(1.0, 0.06, 0.2), xf * _t(Vector3(sx * 1.625, 0.9, d * 0.5 - 0.38)), PLANK)
		Props.vc_box(st2, Vector3(0.2, 0.06, d - 1.7), xf * _t(Vector3(sx * (w * 0.5 - 0.38), 0.9, 0)), PLANK)
	# a porch plank and a doormat outside, a lantern by the door
	Props.vc_box(st2, Vector3(2.2, 0.1, 1.0), xf * _t(Vector3(0, 0.05, d * 0.5 + 0.5)), PLANK)
	Props.vc_box(st2, Vector3(0.9, 0.03, 0.55), xf * _t(Vector3(0, 0.115, d * 0.5 + 0.4)), Color("#7a3a2c"))
	_lantern(st2, glow, xf, Vector3(-1.05, 2.05, d * 0.5 + 0.25), 0.15)
	# seats: 0 = left back, 1 = right back, 2 = left front, 3 = right front
	var chat := [-0.3, 0.3, 0.5, -0.5]
	for s in 4:
		var left := s % 2 == 0
		var lp := Vector3(-0.95 if left else 0.95, SEAT_Y, tz + (-0.62 if s < 2 else 0.62))
		var lyaw := -PI * 0.5 if left else PI * 0.5
		if s < npcs:
			folk.append([xf * lp, yaw + lyaw, 4100 + idx * 37 + s * 11, false, chat[s]])
			var mx := -0.2 if left else 0.2
			mugs.append(xf * _t(Vector3(mx, 0.835, lp.z + (0.12 if left else -0.1))))
		else:
			ctrl.seats.append({"pos": xf * lp, "yaw": yaw + lyaw})


static func _mugs(v: Node3D, mugs: Array) -> void:
	var path := KIT + "hot_chocolate.glb"
	var probe := Props.load_model(path, 1.0, 0.0)
	if probe == null:
		return
	var h := Props.bounds(probe).size.y
	probe.free()
	var s := 0.15 / maxf(h, 0.01)
	var out: Array = []
	for i in mugs.size():
		var m: Transform3D = mugs[i]
		out.append(Transform3D(m.basis.rotated(Vector3.UP, i * 1.9).scaled(Vector3.ONE * s), m.origin))
	MapDressing.scatter(v, path, out, 0.0, false, 45.0)


# ============================================================================ fire pit
static func _fire_pit(v: Node3D, st: SurfaceTool, st2: SurfaceTool, body: StaticBody3D, ctrl: Node3D, folk: Array, c: Vector3) -> void:
	for i in 11:
		var a := TAU * i / 11.0
		Props.vc_box(st, Vector3(0.5, 0.34, 0.36), Transform3D(Basis(Vector3.UP, -a), c + Vector3(cos(a) * 1.05, 0.17, sin(a) * 1.05)), STONE if i % 2 == 0 else Color("#7b7d86"))
	_col_cyl(body, 1.2, 0.5, c + Vector3(0, 0.25, 0))
	Props.vc_beam(st2, c + Vector3(-0.6, 0.12, -0.2), c + Vector3(0.6, 0.3, 0.2), 0.2, LOG_B)
	Props.vc_beam(st2, c + Vector3(0.2, 0.12, -0.6), c + Vector3(-0.2, 0.3, 0.6), 0.2, LOG_A)
	Props.vc_beam(st2, c + Vector3(-0.45, 0.14, 0.45), c + Vector3(0.45, 0.34, -0.45), 0.18, Color("#3a2a22"))
	var cols := [Color("#ff7a2a"), Color("#ffb03a"), Color("#ffe07a")]
	var sizes := [Vector2(0.5, 1.15), Vector2(0.36, 0.9), Vector2(0.22, 0.65)]
	var offs := [Vector3(0, 0, 0), Vector3(0.16, 0, 0.1), Vector3(-0.12, 0, -0.08)]
	for i in 3:
		var fl := Node3D.new()
		fl.position = c + (offs[i] as Vector3) + Vector3(0, 0.22, 0)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = (sizes[i] as Vector2).x
		cm.height = (sizes[i] as Vector2).y
		cm.radial_segments = 7
		cm.rings = 1
		mi.mesh = cm
		mi.position.y = (sizes[i] as Vector2).y * 0.5
		mi.material_override = Toon.mat(cols[i], 0.0, 3.2)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 120.0
		fl.add_child(mi)
		v.add_child(fl)
		ctrl.flames.append(fl)
	var ol := OmniLight3D.new()
	ol.position = c + Vector3(0, 1.1, 0)
	ol.light_color = Color("#ff9a4a")
	ol.light_energy = 2.4
	ol.omni_range = 11.0
	ol.omni_attenuation = 1.2
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 70.0
	ol.distance_fade_length = 20.0
	v.add_child(ol)
	ctrl.fire_light = ol
	ctrl.fire_pos = c
	# four log benches around the fire
	var n := 0
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * i
		var rdir := Vector3(cos(a), 0, sin(a))
		var tang := Vector3(-rdir.z, 0, rdir.x)
		var bc := c + rdir * 2.9
		var bas := Basis(tang, Vector3.UP, tang.cross(Vector3.UP))
		Props.vc_box(st, Vector3(2.0, 0.42, 0.46), Transform3D(bas, bc + Vector3(0, 0.21, 0)), LOG_A if i % 2 == 0 else LOG_B)
		Props.vc_box(st2, Vector3(0.05, 0.36, 0.36), Transform3D(bas, bc + tang * 1.01 + Vector3(0, 0.21, 0)), Color("#d9b98a"))
		Props.vc_box(st2, Vector3(0.05, 0.36, 0.36), Transform3D(bas, bc - tang * 1.01 + Vector3(0, 0.21, 0)), Color("#d9b98a"))
		_col(body, Vector3(2.0, 0.42, 0.46), Transform3D(bas, bc + Vector3(0, 0.21, 0)))
		var yaw := atan2(rdir.x, rdir.z)   # node -Z looks at the fire
		for s in [-0.5, 0.5]:
			var sp: Vector3 = bc + tang * s + Vector3(0, 0.42, 0)
			if n < 3:
				folk.append([sp, yaw, 5200 + n * 53, false, 0.45 if s < 0.0 else -0.45])
			else:
				ctrl.seats.append({"pos": sp, "yaw": yaw})
			n += 1


# ============================================================================ skate hut and cocoa stand
static func _skate_hut(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, ctrl: Node3D, pos: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	_shell(st, st2, body, xf, 5.4, 4.4)
	_lantern(st2, glow, xf, Vector3(-1.6, 1.95, 1.75), 0.2)
	_lantern(st2, glow, xf, Vector3(1.6, 1.95, 1.75), 0.2)
	MapBuilder._night_light(v, xf * Vector3(0, 2.0, 0.8), Color("#ffc98a"), 1.5, 8.5)
	# counter across the front, shelves of skates at the back
	Props.vc_box(st2, Vector3(3.6, 0.9, 0.55), xf * _t(Vector3(0, 0.45, 1.3)), LOG_A)
	Props.vc_box(st2, Vector3(3.8, 0.07, 0.7), xf * _t(Vector3(0, 0.93, 1.3)), PLANK)
	_col(body, Vector3(3.6, 0.95, 0.6), xf * _t(Vector3(0, 0.475, 1.3)))
	var boots := [CREAM, Color("#3d6fb0"), RED, CREAM, GREEN, Color("#3a3a44")]
	for row in 3:
		var y := 0.75 + row * 0.55
		Props.vc_box(st2, Vector3(4.4, 0.05, 0.4), xf * _t(Vector3(0, y, -1.75)), PLANK)
		for i in 7:
			var x := -1.8 + i * 0.6
			var bc: Color = boots[(i + row * 2) % boots.size()]
			Props.vc_box(st2, Vector3(0.14, 0.2, 0.26), xf * _t(Vector3(x, y + 0.17, -1.78)), bc)
			Props.vc_box(st2, Vector3(0.14, 0.09, 0.12), xf * _t(Vector3(x, y + 0.115, -1.6)), bc)
			Props.vc_box(st2, Vector3(0.03, 0.05, 0.36), xf * _t(Vector3(x, y + 0.045, -1.72)), Color("#c9d2dc"))
	# a pair on the counter
	for sx in [-0.12, 0.12]:
		Props.vc_box(st2, Vector3(0.14, 0.2, 0.26), xf * _t(Vector3(1.1 + sx, 1.12, 1.25)), CREAM)
		Props.vc_box(st2, Vector3(0.03, 0.05, 0.36), xf * _t(Vector3(1.1 + sx, 0.995, 1.3)), Color("#c9d2dc"))
	_sign_plank(v, st2, xf, Vector3(0, 2.9, 2.5), "SKATE HUT  -  free skates", 4.2)
	_prompt(v, xf * Vector3(0, 1.0, 2.1), 2.4, ctrl.skate_prompt, func(_p: Node) -> void: Board.open(v, "skates", ctrl))


static func _cocoa_stand(v: Node3D, st: SurfaceTool, st2: SurfaceTool, glow: SurfaceTool, body: StaticBody3D, folk: Array, mugs: Array, pos: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	Props.vc_box(st2, Vector3(3.2, 0.06, 2.4), xf * _t(Vector3(0, 0.03, 0)), PLANK)
	Props.vc_box(st2, Vector3(3.0, 0.92, 0.6), xf * _t(Vector3(0, 0.46, 0.8)), RED)
	Props.vc_box(st2, Vector3(3.0, 0.2, 0.62), xf * _t(Vector3(0, 0.3, 0.8)), CREAM)
	Props.vc_box(st2, Vector3(3.2, 0.07, 0.8), xf * _t(Vector3(0, 0.955, 0.8)), PLANK)
	_col(body, Vector3(3.0, 0.98, 0.7), xf * _t(Vector3(0, 0.49, 0.8)))
	Props.vc_box(st2, Vector3(3.0, 2.3, 0.12), xf * _t(Vector3(0, 1.15, -1.1)), LOG_A)
	_col(body, Vector3(3.0, 2.3, 0.2), xf * _t(Vector3(0, 1.15, -1.1)))
	Props.vc_box(st2, Vector3(2.6, 0.05, 0.3), xf * _t(Vector3(0, 1.5, -0.95)), PLANK)
	for sx in [-1.5, 1.5]:
		for sz in [-1.1, 1.15]:
			Props.vc_box(st2, Vector3(0.12, 2.5, 0.12), xf * _t(Vector3(sx, 1.25, sz)), CREAM)
	# striped awning
	for i in 8:
		var x := -1.4 + i * 0.4
		Props.vc_box(st, Vector3(0.4, 0.06, 2.9), xf * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(x, 2.6, 0.15)), RED if i % 2 == 0 else CREAM)
	# the big pot and a row of mugs
	Props.vc_box(st2, Vector3(0.55, 0.42, 0.55), xf * _t(Vector3(-0.95, 1.2, 0.8)), DARK)
	Props.vc_box(st2, Vector3(0.47, 0.03, 0.47), xf * _t(Vector3(-0.95, 1.412, 0.8)), Color("#5a3a26"))
	for i in 4:
		mugs.append(xf * _t(Vector3(0.1 + i * 0.32, 0.99, 0.85)))
	for i in 5:
		mugs.append(xf * _t(Vector3(-0.9 + i * 0.42, 1.525, -0.95)))
	_lantern(st2, glow, xf, Vector3(1.2, 2.15, 0.9), 0.2)
	_lantern(st2, glow, xf, Vector3(-1.2, 2.15, 0.9), 0.2)
	MapBuilder._night_light(v, xf * Vector3(0, 2.1, 0.6), Color("#ffc98a"), 1.4, 7.5)
	_sign_plank(v, st2, xf, Vector3(0, 3.25, 1.4), "HOT CHOCOLATE  %s" % Geo.price_text(Geo.COCOA_PRICE), 3.4)
	folk.append([xf * Vector3(0.2, 0.06, -0.1), yaw + PI, 6300, true, 0.0])
	_prompt(v, xf * Vector3(0, 1.0, 1.6), 2.3, func(_p: Node) -> String: return "E: Hot chocolate (%s)" % Geo.price_text(Geo.COCOA_PRICE), func(_p: Node) -> void: Board.open(v, "cocoa", null))


static func _lantern_post(st2: SurfaceTool, glow: SurfaceTool, p: Vector3) -> void:
	Props.vc_box(st2, Vector3(0.1, 1.3, 0.1), _t(p + Vector3(0, 0.65, 0)), DARK)
	Props.vc_box(glow, Vector3(0.22, 0.28, 0.22), _t(p + Vector3(0, 1.44, 0)), WARM)
	Props.vc_box(st2, Vector3(0.28, 0.05, 0.28), _t(p + Vector3(0, 1.6, 0)), DARK)


# ============================================================================ the obstacle course
static func _c(q: Vector2) -> Vector3:
	return Vector3(Geo.RINK_C.x + q.x, Geo.ICE_Y, Geo.RINK_C.y + q.y)


static func _stripe_pole(st: SurfaceTool, base: Vector3, h: float, thick: float, ca: Color, cb: Color) -> void:
	var n := int(ceil(h / 0.24))
	var hh := h / n
	for i in n:
		Props.vc_box(st, Vector3(thick, hh, thick), _t(base + Vector3(0, hh * (i + 0.5), 0)), ca if i % 2 == 0 else cb)


static func _paint(st: SurfaceTool, q: Vector2, size: Vector2, col: Color, yaw: float = 0.0) -> void:
	Props.vc_box(st, Vector3(size.x, 0.02, size.y), Transform3D(Basis(Vector3.UP, yaw), _c(q) + Vector3(0, 0.012, 0)), col)


static func _course(v: Node3D, st: SurfaceTool, st2: SurfaceTool, body: StaticBody3D, ctrl: Node3D) -> void:
	var blue := Color("#3d6fb0")
	# painted lines: lane split, dashed border to the free-skate half, arrows in both lanes
	_paint(st2, Vector2(-1.5, Geo.LANE_SPLIT), Vector2(55.0, 0.14), RED)
	for i in 21:
		var dx := -30.0 + i * 3.0
		if absf(dx) > 5.0:
			_paint(st2, Vector2(dx, -3.9), Vector2(1.6, 0.12), blue)
	for x in [24.0, 12.5, -3.0, -13.5]:
		_paint(st2, Vector2(x + 0.3, Geo.LANE_OUT - 0.3), Vector2(1.1, 0.14), blue, 0.7)
		_paint(st2, Vector2(x + 0.3, Geo.LANE_OUT + 0.3), Vector2(1.1, 0.14), blue, -0.7)
	for x in [-27.5, -10.5, 5.5, 24.0]:
		_paint(st2, Vector2(x - 0.3, Geo.LANE_IN - 0.3), Vector2(1.1, 0.14), blue, -0.7)
		_paint(st2, Vector2(x - 0.3, Geo.LANE_IN + 0.3), Vector2(1.1, 0.14), blue, 0.7)
	# START / FINISH gate: three striped posts, one beam, a green start line and a chequered finish line
	var gx := 28.0
	for z in [-21.75, Geo.LANE_SPLIT, -3.9]:
		_stripe_pole(st2, _c(Vector2(gx, z)), 3.5, 0.26, RED, CREAM)
		_col(body, Vector3(0.3, 3.5, 0.3), _t(_c(Vector2(gx, z)) + Vector3(0, 1.75, 0)))
	Props.vc_box(st2, Vector3(0.3, 0.9, 18.2), _t(_c(Vector2(gx, -12.82)) + Vector3(0, 3.75, 0)), DARK)
	Props.vc_box(st2, Vector3(0.36, 0.1, 18.4), _t(_c(Vector2(gx, -12.82)) + Vector3(0, 4.25, 0)), GOLD)
	Props.vc_box(st2, Vector3(0.36, 0.1, 18.4), _t(_c(Vector2(gx, -12.82)) + Vector3(0, 3.25, 0)), GOLD)
	_text(v, Transform3D(Basis(Vector3.UP, PI * 0.5), _c(Vector2(gx + 0.17, Geo.LANE_OUT)) + Vector3(0, 3.75, 0)), "START", 80, CREAM, 120.0)
	_text(v, Transform3D(Basis(Vector3.UP, -PI * 0.5), _c(Vector2(gx - 0.17, Geo.LANE_IN)) + Vector3(0, 3.75, 0)), "FINISH", 80, CREAM, 120.0)
	_text(v, Transform3D(Basis(Vector3.UP, -PI * 0.5), _c(Vector2(gx - 0.17, Geo.LANE_OUT)) + Vector3(0, 3.75, 0)), "OBSTACLE COURSE", 56, GOLD, 120.0)
	_text(v, Transform3D(Basis(Vector3.UP, PI * 0.5), _c(Vector2(gx + 0.17, Geo.LANE_IN)) + Vector3(0, 3.75, 0)), "WELL SKATED!", 56, GOLD, 120.0)
	_paint(st2, Vector2(gx, Geo.LANE_OUT - 0.1), Vector2(0.4, 8.0), GREEN)
	for i in 16:
		for j in 2:
			_paint(st2, Vector2(gx - 0.2 + j * 0.4, -11.7 + i * 0.48), Vector2(0.4, 0.48), DARK if (i + j) % 2 == 0 else CREAM)
	# 1. candy-cane slalom
	for i in Geo.SLALOM.size():
		var cp := _c(Geo.SLALOM[i])
		_stripe_pole(st2, cp, 1.7, 0.18, RED, CREAM)
		var hd := 1.0 if i % 2 == 0 else -1.0
		var top := cp + Vector3(0, 1.66, 0)
		var hook := [Vector3(0, 0, 0), Vector3(0, 0.2, 0.1 * hd), Vector3(0, 0.3, 0.3 * hd), Vector3(0, 0.2, 0.5 * hd), Vector3(0, 0.0, 0.56 * hd)]
		for k in hook.size() - 1:
			Props.vc_beam(st2, top + (hook[k] as Vector3), top + (hook[k + 1] as Vector3), 0.18, CREAM if k % 2 == 0 else RED)
		_col(body, Vector3(0.3, 1.9, 0.3), _t(cp + Vector3(0, 0.95, 0)))
	# 2. low jump ramps (one per lane)
	for r in Geo.RAMPS:
		var rc := _c(r[0])
		var dir := float(r[1])
		var ang := atan2(0.55, 3.0)
		var rb := Basis(Vector3.BACK, dir * ang)
		var up := rb * Vector3.UP
		var ctr := rc + Vector3(0, 0.255, 0)
		for k in 6:
			var off := rb * Vector3(-1.27 + k * 0.508, 0, 0)
			Props.vc_box(st2, Vector3(0.508, 0.1, 3.4), Transform3D(rb, ctr + off - up * 0.05), RED if k % 2 == 0 else CREAM)
		_col(body, Vector3(3.05, 0.3, 3.4), Transform3D(rb, ctr - up * 0.15))
		Props.vc_box(st2, Vector3(0.16, 0.5, 3.4), _t(rc + Vector3(dir * 1.44, 0.25, 0)), DARK)
		for sz in [-1.7, 1.7]:
			Props.vc_box(st2, Vector3(1.5, 0.26, 0.1), _t(rc + Vector3(dir * 0.72, 0.13, sz)), DARK)
	# 3. the arch tunnel with its own little lights
	var runs: Array = []
	for i in Geo.TUNNEL_X.size():
		var tx: float = Geo.TUNNEL_X[i]
		var col := GREEN if i % 2 == 0 else RED
		for sz in [-1.85, 1.85]:
			var pp := _c(Vector2(tx, Geo.LANE_OUT + sz))
			Props.vc_box(st2, Vector3(0.22, 2.3, 0.22), _t(pp + Vector3(0, 1.15, 0)), col)
			_col(body, Vector3(0.26, 2.4, 0.26), _t(pp + Vector3(0, 1.2, 0)))
			Props.vc_beam(st2, pp + Vector3(0, 1.75, 0), pp + Vector3(0, 2.4, -signf(sz) * 0.65), 0.18, col)
		Props.vc_box(st2, Vector3(0.22, 0.22, 3.92), _t(_c(Vector2(tx, Geo.LANE_OUT)) + Vector3(0, 2.41, 0)), col)
		if i > 0:
			var px: float = Geo.TUNNEL_X[i - 1]
			for sz in [-1.85, 1.85]:
				runs.append([_c(Vector2(px, Geo.LANE_OUT + sz)) + Vector3(0, 2.3, 0), _c(Vector2(tx, Geo.LANE_OUT + sz)) + Vector3(0, 2.3, 0)])
	MapBuilder.string_lights(v, runs, 0.25, 0.45, false)
	# 4. the snowman you skate around
	var tp := _c(Geo.TURN_POST)
	var sm := Props.load_model(KIT + "snowman_A.glb", 1.0, 0.3)
	if sm:
		var sb := Props.bounds(sm)
		sm.scale = Vector3.ONE * (2.0 / maxf(sb.size.y, 0.01))
		sm.position = tp
		sm.rotation.y = PI * 0.5
		v.add_child(sm)
	else:
		_stripe_pole(st2, tp, 2.0, 0.4, RED, CREAM)
	_col_cyl(body, 0.75, 2.0, tp + Vector3(0, 1.0, 0))
	# 5. limbo bars: striped bars at head height
	for lx in Geo.LIMBO_X:
		for z in [-12.2, -4.05]:
			var lp := _c(Vector2(lx, z))
			Props.vc_box(st2, Vector3(0.16, 1.95, 0.16), _t(lp + Vector3(0, 0.975, 0)), blue)
			Props.vc_box(st2, Vector3(0.5, 0.08, 0.5), _t(lp + Vector3(0, 0.04, 0)), DARK)
			_col(body, Vector3(0.22, 1.95, 0.22), _t(lp + Vector3(0, 0.975, 0)))
		for k in 16:
			Props.vc_box(st2, Vector3(0.11, 0.11, 0.51), _t(_c(Vector2(lx, -11.95 + k * 0.51 + 0.12)) + Vector3(0, 1.72, 0)), Color("#efc54a") if k % 2 == 0 else DARK)
	# 6. barrels to weave through
	for b in Geo.BARRELS:
		var bp := _c(b)
		for k in 4:
			var bb := Basis(Vector3.UP, k * PI * 0.25)
			Props.vc_box(st, Vector3(0.88, 0.95, 0.365), Transform3D(bb, bp + Vector3(0, 0.475, 0)), Color("#a8642c"))
			Props.vc_box(st2, Vector3(0.93, 0.07, 0.385), Transform3D(bb, bp + Vector3(0, 0.2, 0)), DARK)
			Props.vc_box(st2, Vector3(0.93, 0.07, 0.385), Transform3D(bb, bp + Vector3(0, 0.75, 0)), DARK)
		_col_cyl(body, 0.5, 0.95, bp + Vector3(0, 0.475, 0))
	# 7. the slow spinning snowflake gate (the turning and the bump live in winter_skate.gd)
	var fp := _c(Geo.FLAKE)
	Props.vc_box(st2, Vector3(0.3, Geo.FLAKE_H + 0.5, 0.3), _t(fp + Vector3(0, (Geo.FLAKE_H + 0.5) * 0.5, 0)), blue)
	Props.vc_box(st2, Vector3(0.7, 0.1, 0.7), _t(fp + Vector3(0, 0.05, 0)), DARK)
	_col_cyl(body, 0.3, Geo.FLAKE_H + 0.5, fp + Vector3(0, (Geo.FLAKE_H + 0.5) * 0.5, 0))
	var spin := Node3D.new()
	spin.name = "SnowflakeGate"
	spin.position = fp + Vector3(0, Geo.FLAKE_H, 0)
	v.add_child(spin)
	var sf := Props.vc_begin()
	var pale := Color("#d8f0ff")
	var icy := Color("#8fd0f5")
	Props.vc_box(sf, Vector3(0.6, 0.3, 0.6), Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO), icy)
	for k in Geo.FLAKE_ARMS:
		var a := TAU * k / Geo.FLAKE_ARMS
		var d := Vector3(cos(a), 0, sin(a))
		Props.vc_beam(sf, d * 0.2, d * Geo.FLAKE_R, 0.15, pale)
		for t in [0.5, 0.78]:
			for sgn in [-1.0, 1.0]:
				var d2 := d.rotated(Vector3.UP, sgn * 0.9)
				Props.vc_beam(sf, d * Geo.FLAKE_R * t, d * Geo.FLAKE_R * t + d2 * (0.7 if t < 0.6 else 0.45), 0.11, icy)
	Props.vc_commit(sf, spin, 0.0, 160.0, false)
	ctrl.flake = spin
