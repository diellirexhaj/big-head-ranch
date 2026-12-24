class_name AirfieldKit
extends RefCounted
## Airfield kit for the map builders: a few pieces to set down wherever the map wants an airfield. Each call
## returns one node (already added to `parent`), built from code with the shared toon look, a handful of draws
## per piece, nothing that runs per picture. `at` is the point on the ground, `yaw` turns the piece like a
## vehicle (yaw 0 looks north, -Z).
##
##   AirfieldKit.runway(parent, at, yaw, length, width, kind, threshold)
##       a flat strip piece, solid, `kind` "asphalt" (dark, painted) or "snow" (packed snow lane with flag
##       posts, for fields and lake ice). Pieces line up end to end: the next one sits at
##       at + forward * length. `threshold` paints the piano keys at the near end. The ground under it should
##       be flat (put the rectangle into your flat_rects); the slab is 12 cm proud of `at.y`.
##   AirfieldKit.windsock(parent, at, yaw)          pole with a striped sock blowing towards yaw
##   AirfieldKit.hangar(parent, at, yaw, width, depth, wall, roof, sign)
##       open-fronted hangar shell with a solid floor, walls and barrel roof; the door looks towards yaw.
##       Inside width - 2 m; the door is 4.8 m high (the three aircraft are at most 11 m wide, 2.9 m tall).
##   AirfieldKit.parking(parent, at, yaw, number)   painted stand with tie-down blocks, chocks and a number post
##   AirfieldKit.fuel(parent, at, yaw)              fuel pump; E on foot fills the nearest aircraft within 16 m
##       (the car code's "refuel" request, same price rule)
## An aircraft standing on a parking stand at the start of a new world: add a row with
## Game._add_vehicle("skylark", "#ffffff", stand + Vector3(0, 0.5, 0), yaw) where the map places its cars.

const ASPHALT := Color("#4a4d55")
const PAINT := Color("#f1ead8")
const YELLOW := Color("#d9a032")
const SNOW := Color("#f4f7fb")
const POST := Color("#3b2a20")
const ORANGE := Color("#e2652f")
const CONCRETE := Color("#9a9a98")


## Collects boxes by colour and turns them into one mesh with one surface per colour.
class Build:
	var tools: Dictionary = {}

	func box(size: Vector3, pos: Vector3, col: Color, snow: float = 0.0, rot: Basis = Basis.IDENTITY, glow: float = 0.0) -> void:
		var key := "%s|%.2f|%.2f" % [col.to_html(), snow, glow]
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = [st, col, snow, glow]
		var st2: SurfaceTool = tools[key][0]
		var h := size * 0.5
		var faces := [
			[Vector3(0, 0, 1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
			[Vector3(0, 0, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
			[Vector3(1, 0, 0), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)],
			[Vector3(-1, 0, 0), Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
			[Vector3(0, 1, 0), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)],
			[Vector3(0, -1, 0), Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)],
		]
		for f: Array in faces:
			var n: Vector3 = rot * (f[0] as Vector3)
			var c: Array = []
			for k in range(1, 5):
				c.append(pos + rot * ((f[k] as Vector3) * h))
			for idx: int in [0, 2, 1, 0, 3, 2]:
				st2.set_normal(n)
				st2.add_vertex(c[idx])

	func finish(parent: Node3D, name: String = "Mesh") -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		var mats: Array = []
		for key: String in tools:
			var e: Array = tools[key]
			(e[0] as SurfaceTool).commit(mesh)
			mats.append(Toon.mat(e[1], float(e[2]), float(e[3])))
		var mi := MeshInstance3D.new()
		mi.name = name
		mi.mesh = mesh
		for i in mats.size():
			mi.set_surface_override_material(i, mats[i])
		parent.add_child(mi)
		return mi


static func _root(parent: Node3D, at: Vector3, yaw: float, name: String, solid: bool) -> Node3D:
	var n: Node3D = StaticBody3D.new() if solid else Node3D.new()
	n.name = name
	parent.add_child(n)
	n.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if solid:
		(n as StaticBody3D).collision_layer = 1
		(n as StaticBody3D).collision_mask = 0
	return n


static func _solid(body: Node3D, size: Vector3, pos: Vector3, rot: Basis = Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(rot, pos)
	body.add_child(cs)


static func runway(parent: Node3D, at: Vector3, yaw: float, length: float = 60.0, width: float = 18.0, kind: String = "asphalt", threshold: bool = false) -> Node3D:
	var n := _root(parent, at, yaw, "AirfieldRunway", true)
	n.set_meta("surface", kind)
	var mid := -length * 0.5
	_solid(n, Vector3(width, 1.0, length), Vector3(0, -0.38, mid))
	var b := Build.new()
	if kind == "snow":
		# a packed lane: slightly grey snow, soft berms, orange flag posts every 20 m
		b.box(Vector3(width, 0.12, length), Vector3(0, 0.06, mid), Color("#dfe6ee"), 0.3)
		for sx: float in [-1.0, 1.0]:
			b.box(Vector3(1.6, 0.34, length), Vector3(sx * (width * 0.5 + 0.7), 0.1, mid), SNOW, 1.0)
			var z := -5.0
			while z > -length:
				b.box(Vector3(0.07, 1.1, 0.07), Vector3(sx * (width * 0.5 + 0.2), 0.6, z), POST)
				b.box(Vector3(0.04, 0.3, 0.45), Vector3(sx * (width * 0.5 + 0.2), 1.0, z - 0.25), ORANGE)
				z -= 20.0
	else:
		b.box(Vector3(width, 0.12, length), Vector3(0, 0.06, mid), ASPHALT, 0.12)
		for sx2: float in [-1.0, 1.0]:
			b.box(Vector3(0.3, 0.02, length), Vector3(sx2 * (width * 0.5 - 0.6), 0.125, mid), PAINT, 0.1)
			b.box(Vector3(2.0, 0.3, length), Vector3(sx2 * (width * 0.5 + 0.9), 0.08, mid), SNOW, 1.0)   # ploughed snow bank
			var z2 := -10.0
			while z2 > -length:
				b.box(Vector3(0.12, 0.35, 0.12), Vector3(sx2 * (width * 0.5 + 0.15), 0.3, z2), POST)
				b.box(Vector3(0.2, 0.12, 0.2), Vector3(sx2 * (width * 0.5 + 0.15), 0.52, z2), Color("#ffd98a"), 0.0, Basis.IDENTITY, 1.2)
				z2 -= 20.0
		var zd := -3.0
		while zd - 6.0 > -length:
			b.box(Vector3(0.36, 0.02, 6.0), Vector3(0, 0.125, zd - 3.0), PAINT, 0.1)
			zd -= 12.0
		if threshold:
			var bars := 8
			for i in bars:
				var x := (float(i) - (bars - 1) * 0.5) * (width - 3.0) / bars
				b.box(Vector3(0.9, 0.02, 7.0), Vector3(x, 0.126, -5.5), PAINT, 0.1)
	b.finish(n)
	return n


static func windsock(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	var n := _root(parent, at, yaw, "AirfieldWindsock", true)
	_solid(n, Vector3(0.3, 6.0, 0.3), Vector3(0, 3.0, 0))
	var b := Build.new()
	b.box(Vector3(0.9, 0.3, 0.9), Vector3(0, 0.15, 0), CONCRETE, 1.0)
	b.box(Vector3(0.14, 6.0, 0.14), Vector3(0, 3.0, 0), POST)
	b.box(Vector3(0.08, 0.08, 0.7), Vector3(0, 5.95, -0.3), POST)
	# the sock: five tapering rings, orange and cream, sagging a little towards the tip
	var z := -0.55
	var y := 5.95
	for i in 5:
		var r := 0.42 - i * 0.055
		var seg := 0.62
		var tilt := Basis(Vector3.RIGHT, -0.1 - i * 0.07)
		var c := ORANGE if i % 2 == 0 else PAINT
		var centre := Vector3(0, y, z) + tilt * Vector3(0, 0, -seg * 0.5)
		for k in 8:
			var a := TAU * k / 8.0
			var side := Basis(Vector3.FORWARD, a)
			b.box(Vector3(r * 0.83, 0.03, seg), centre + tilt * (side * Vector3(0, r, 0)), c, 0.0, tilt * side)
		var tip := tilt * Vector3(0, 0, -seg)
		y += tip.y
		z += tip.z
	b.finish(n)
	return n


static func hangar(parent: Node3D, at: Vector3, yaw: float, width: float = 17.0, depth: float = 15.0, wall: Color = Color("#e7d9bd"), roof: Color = Color("#a8443a"), sign: String = "", leaves: bool = true, through: bool = false) -> Node3D:
	var n := _root(parent, at, yaw, "AirfieldHangar", true)
	n.set_meta("surface", "asphalt")
	var b := Build.new()
	var hw := width * 0.5
	var eave := 4.8
	# floor and apron lip
	b.box(Vector3(width + 0.6, 0.14, depth + 0.6), Vector3(0, 0.07, depth * 0.5), Color("#8c8c8a"), 0.0)
	_solid(n, Vector3(width + 0.6, 1.0, depth + 0.6), Vector3(0, -0.36, depth * 0.5))
	# walls (door towards -Z at z = 0, back wall at z = depth)
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(0.3, eave, depth), Vector3(sx * hw, eave * 0.5, depth * 0.5), wall, 0.0)
		_solid(n, Vector3(0.3, eave, depth), Vector3(sx * hw, eave * 0.5, depth * 0.5))
		# corrugation ribs and a plinth
		var z := 0.75
		while z < depth:
			b.box(Vector3(0.36, eave - 0.5, 0.12), Vector3(sx * hw, eave * 0.5 + 0.25, z), wall.darkened(0.12), 0.0)
			z += 1.5
		b.box(Vector3(0.42, 0.5, depth + 0.1), Vector3(sx * hw, 0.25, depth * 0.5), CONCRETE, 0.3)
		# door post and the sliding door leaf, pushed open to the side
		b.box(Vector3(0.5, eave, 0.5), Vector3(sx * hw, eave * 0.5, 0.1), POST)
		if leaves:
			b.box(Vector3(3.6, eave - 0.3, 0.14), Vector3(sx * (hw + 1.9), (eave - 0.3) * 0.5 + 0.1, -0.2), wall.darkened(0.06), 0.0)
			b.box(Vector3(3.6, 0.2, 0.2), Vector3(sx * (hw + 1.9), eave - 0.25, -0.2), POST)
			_solid(n, Vector3(3.6, eave, 0.2), Vector3(sx * (hw + 1.9), eave * 0.5, -0.2))
		if through:
			b.box(Vector3(0.5, eave, 0.5), Vector3(sx * hw, eave * 0.5, depth - 0.1), POST)
	if through:
		# open at both ends: a header over the back opening as well, a lamp over it
		b.box(Vector3(width + 0.4, 0.4, 0.5), Vector3(0, eave + 0.05, depth), POST)
		b.box(Vector3(0.5, 0.22, 0.4), Vector3(0, eave - 0.3, depth + 0.25), Color("#ffe2a0"), 0.0, Basis.IDENTITY, 1.0)
		_solid(n, Vector3(width + 0.4, rise_of(width) + 0.4, 0.4), Vector3(0, eave + rise_of(width) * 0.5, depth))
	else:
		b.box(Vector3(width, eave, 0.3), Vector3(0, eave * 0.5, depth), wall, 0.0)
		_solid(n, Vector3(width, eave + 3.0, 0.3), Vector3(0, (eave + 3.0) * 0.5, depth))
		var x := -hw + 1.0
		while x < hw:
			b.box(Vector3(0.12, eave - 0.5, 0.36), Vector3(x, eave * 0.5 + 0.25, depth), wall.darkened(0.12), 0.0)
			x += 1.5
		# back windows
		for wx: float in [-hw * 0.5, 0.0, hw * 0.5]:
			b.box(Vector3(1.8, 1.1, 0.34), Vector3(wx, 3.3, depth), Color("#9fc4d8"), 0.0)
			b.box(Vector3(2.0, 0.12, 0.4), Vector3(wx, 2.7, depth), POST)
	# barrel roof: flat panels round an arc, snow lies on it
	var segs := 10
	var rise := rise_of(width)
	var prev := Vector3(-hw - 0.35, eave, 0)
	for i in range(1, segs + 1):
		var a := PI * float(i) / segs
		var cur := Vector3(-cos(a) * (hw + 0.35), eave + sin(a) * rise, 0)
		var mid := (prev + cur) * 0.5
		var d := cur - prev
		var rot := Basis(Vector3.BACK, atan2(d.y, d.x))
		b.box(Vector3(d.length() + 0.06, 0.16, depth + 1.2), Vector3(mid.x, mid.y, depth * 0.5), roof, 1.0, rot)
		_solid(n, Vector3(d.length() + 0.06, 0.16, depth + 1.2), Vector3(mid.x, mid.y, depth * 0.5), rot)
		prev = cur
	# gable above the door and at the back: stepped boards under the arc
	for gz: float in [0.0, depth]:
		var steps := 7
		for i2 in steps:
			var y0 := eave + rise * float(i2) / steps
			var y1 := eave + rise * float(i2 + 1) / steps
			var half := (hw + 0.2) * sqrt(maxf(1.0 - pow((y0 - eave) / rise, 2.0), 0.0))
			b.box(Vector3(half * 2.0, y1 - y0 + 0.02, 0.26), Vector3(0, (y0 + y1) * 0.5, gz), wall, 0.0)
	b.box(Vector3(width + 0.4, 0.4, 0.5), Vector3(0, eave + 0.05, 0.0), POST)   # door header
	_solid(n, Vector3(width + 0.4, rise + 0.4, 0.4), Vector3(0, eave + rise * 0.5, 0.0))
	# a lamp over the door and a plank for the name
	b.box(Vector3(0.5, 0.22, 0.4), Vector3(0, eave - 0.3, -0.25), Color("#ffe2a0"), 0.0, Basis.IDENTITY, 1.0)
	b.box(Vector3(6.4, 1.0, 0.12), Vector3(0, eave + 1.25, -0.2), Color("#f6ecda"), 0.0)
	b.box(Vector3(6.7, 1.3, 0.08), Vector3(0, eave + 1.25, -0.14), POST)
	b.finish(n)
	if sign != "":
		var l := Label3D.new()
		l.text = sign
		l.font_size = 150
		l.pixel_size = 0.004
		l.modulate = POST
		l.outline_size = 0
		l.shaded = false
		if ResourceLoader.exists("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"):
			l.font = load("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
		l.position = Vector3(0, eave + 1.25, -0.28)
		l.rotation.y = PI
		n.add_child(l)
	return n


static func rise_of(_width: float) -> float:
	return 2.6


static func parking(parent: Node3D, at: Vector3, yaw: float, number: int = 1) -> Node3D:
	var n := _root(parent, at, yaw, "AirfieldParking", false)
	var b := Build.new()
	# a painted T: the stem under the fuselage, the bar where the main wheels stop
	b.box(Vector3(0.3, 0.02, 7.0), Vector3(0, 0.02, 2.4), YELLOW, 0.1)
	b.box(Vector3(6.0, 0.02, 0.3), Vector3(0, 0.02, -0.9), YELLOW, 0.1)
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(0.5, 0.16, 0.5), Vector3(sx * 4.2, 0.08, 0.2), CONCRETE, 0.4)       # tie-down block
		b.box(Vector3(0.1, 0.14, 0.1), Vector3(sx * 4.2, 0.22, 0.2), POST)
		b.box(Vector3(0.5, 0.16, 0.2), Vector3(sx * 0.95, 0.09, -1.25), ORANGE)            # chocks
	b.box(Vector3(0.5, 0.16, 0.5), Vector3(0, 0.08, 4.6), CONCRETE, 0.4)
	b.box(Vector3(0.1, 1.0, 0.1), Vector3(5.2, 0.5, -1.4), POST)
	b.box(Vector3(0.6, 0.45, 0.06), Vector3(5.2, 1.05, -1.4), Color("#f6ecda"))
	b.finish(n)
	var l := Label3D.new()
	l.text = str(number)
	l.font_size = 96
	l.pixel_size = 0.004
	l.modulate = POST
	l.outline_size = 0
	l.shaded = false
	l.position = Vector3(5.2, 1.05, -1.44)
	l.rotation.y = PI
	n.add_child(l)
	return n


static func fuel(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	var n := _root(parent, at, yaw, "AirfieldFuel", true)
	_solid(n, Vector3(1.0, 1.9, 0.7), Vector3(0, 0.95, 0))
	var b := Build.new()
	b.box(Vector3(2.2, 0.2, 1.5), Vector3(0, 0.1, 0), CONCRETE, 0.4)
	b.box(Vector3(0.9, 1.5, 0.6), Vector3(0, 0.95, 0), Color("#a8443a"))
	b.box(Vector3(1.0, 0.25, 0.7), Vector3(0, 1.8, 0), Color("#f6ecda"), 1.0)
	b.box(Vector3(0.6, 0.4, 0.04), Vector3(0, 1.25, -0.31), Color("#f6ecda"))
	b.box(Vector3(0.08, 1.1, 0.08), Vector3(0.5, 0.75, 0), POST)   # the hose post stands on the base, against the pump
	b.box(Vector3(0.12, 0.12, 0.3), Vector3(0.5, 1.3, -0.12), POST)
	b.box(Vector3(0.7, 1.0, 0.7), Vector3(-1.3, 0.6, 0.1), Color("#4a6f8f"))   # the fuel drum next to it
	b.box(Vector3(0.74, 0.06, 0.74), Vector3(-1.3, 0.85, 0.1), POST)
	b.finish(n)
	Interactable.make(n, at_world(n, Vector3(0, 1.0, -0.9)), 3.2, func(_p: Node) -> String:
		var v := _nearest_plane(n.global_position, 16.0)
		if v == null:
			return "Fuel pump: taxi an aircraft up to it"
		var cost := int((1.0 - v.fuel) * 6000.0)
		if cost <= 0:
			return "%s: tank is full" % String(v.def.name)
		return "E: Fill up the %s (%s)" % [String(v.def.name), Defs.money(cost)],
		func(_p2: Node) -> void:
			var v2 := _nearest_plane(n.global_position, 16.0)
			if v2:
				Game.request("refuel", [String(v2.name)]))
	return n


## A point given in a piece's own frame, in world space (Interactable.make wants a world position).
static func at_world(n: Node3D, local: Vector3) -> Vector3:
	return (n.global_transform if n.is_inside_tree() else n.transform) * local


static func _nearest_plane(pos: Vector3, reach: float) -> Aircraft:
	var best: Aircraft = null
	var bd := reach
	var tree := Engine.get_main_loop() as SceneTree
	for a in tree.get_nodes_in_group("planes"):
		var d := (a as Node3D).global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = a as Aircraft
	return best
