class_name LifeWash
extends Node3D
## Life seat: the wash corner south of the camp beds - a washstand (basin, mirror, mug with brushes, towel,
## lantern) and a small wooden shower cabin (slatted floor, shower head, curtain, steam, warm light).
## One node runs the corner on every screen: it starts the brushing / shower moves on the right player
## (from the host-decided "busy" list in LifeExt) and draws the cabin's curtain, water and steam.

const BRUSH_T := 5.2        # seconds a tooth-brushing takes
const SHOWER_T := 7.5       # seconds a shower takes (step in .. step out)
const WOOD := Color("#8a6a4a")
const WOOD_DARK := Color("#5e4330")

var _cabins: Dictionary = {}     # spot -> {curtain, water, steam, light}
var _started: Dictionary = {}    # peer -> start time already handed to that player's body


## Wash spots: [kind, centre at deck-top height]. The user stands north of it and faces south (+Z).
static func spots() -> Array:
	var b := RanchSpots.BED + Vector3(0.0, 0.1, 0.0)
	return [["brush", b + Vector3(-0.9, 0.0, 6.2)], ["shower", b + Vector3(1.5, 0.0, 6.4)]]


static func length(kind: String) -> float:
	return BRUSH_T if kind == "brush" else SHOWER_T


## Where the user stands before starting (north of the washstand / in front of the cabin).
static func stand_point(spot: int) -> Vector3:
	var row: Array = spots()[spot]
	return (row[1] as Vector3) + Vector3(0.0, 0.0, -0.62 if row[0] == "brush" else -1.05)


static func build(root: Node3D) -> LifeWash:
	var w := LifeWash.new()
	w.name = "LifeWash"
	root.add_child(w)
	var all := spots()
	# a small deck under the corner
	var a: Vector3 = all[0][1]
	var b: Vector3 = all[1][1]
	Props.box(Vector3(b.x - a.x + 2.2, 0.1, 2.6), Color("#8a6a4a"), (a + b) * 0.5 + Vector3(0, -0.05, -0.3), w, 0.0)
	for i in all.size():
		var row: Array = all[i]
		if row[0] == "brush":
			w._washstand(row[1])
		else:
			w._cabin(i, row[1])
		var spot := i
		Interactable.make(root, stand_point(i) + Vector3(0, 0.6, 0), 1.4,
			func(p: Node) -> String:
				if p.get("state") != "walk" or p.get("carrying") != "" or LifeExt.spot_busy(spot):
					return ""
				return "E: Brush your teeth" if all[spot][0] == "brush" else "E: Take a hot shower",
			func(p: Node) -> void:
				var lm: LifeMoves = p.get("_life")
				if lm:
					lm.go_wash(spot), "LifeWash%d" % i)
	Game.ext_changed.connect(w._on_ext)
	return w


# ---------------------------------------------------------------- washstand
func _washstand(c: Vector3) -> void:
	var r := Node3D.new()
	r.name = "Washstand"
	add_child(r)
	r.position = c
	# table: four legs and a top, a shelf low down
	for x in [-0.32, 0.32]:
		for z in [-0.18, 0.18]:
			Props.box(Vector3(0.06, 0.82, 0.06), WOOD_DARK, Vector3(x, 0.41, z), r, 0.0)
	Props.box(Vector3(0.78, 0.07, 0.46), WOOD, Vector3(0, 0.85, 0), r, 0.0)
	Props.box(Vector3(0.7, 0.04, 0.38), WOOD, Vector3(0, 0.25, 0), r, 0.0)
	# enamel basin with a dark rim
	var basin := _cyl(0.2, 0.12, 0.12, Color("#e8e4da"), Vector3(0, 0.94, 0.02), r)
	basin.name = "Basin"
	_cyl(0.205, 0.205, 0.02, Color("#2f3b45"), Vector3(0, 1.0, 0.02), r)
	_cyl(0.17, 0.17, 0.01, Color("#a8d8f0"), Vector3(0, 0.975, 0.02), r)     # water in it
	# mirror on a back board, facing the user (north)
	Props.box(Vector3(0.8, 0.9, 0.05), WOOD_DARK, Vector3(0, 1.3, 0.22), r, 0.0)
	Props.box(Vector3(0.5, 0.6, 0.04), WOOD, Vector3(0, 1.45, 0.195), r, 0.0)
	var mirror := Props.box(Vector3(0.42, 0.52, 0.02), Color("#cfe3ea"), Vector3(0, 1.45, 0.17), r, 0.0)
	mirror.material_override = Toon.mat(Color("#a9c3cf"), 0.0, 0.08)
	Props.box(Vector3(0.84, 0.06, 0.12), WOOD_DARK, Vector3(0, 1.78, 0.18), r, 0.0)     # little top shelf
	# mug with two brushes, soap, towel on a rail at the side
	_cyl(0.045, 0.04, 0.1, Color("#c0392b"), Vector3(0.27, 0.94, -0.06), r)
	for k in 2:
		Props.box(Vector3(0.016, 0.16, 0.016), Color("#3a7bd5") if k == 0 else Color("#e6b422"), Vector3(0.26 + 0.02 * k, 1.02, -0.06 + 0.012 * k), r, 0.0)
	Props.box(Vector3(0.09, 0.04, 0.06), Color("#f3efe2"), Vector3(-0.27, 0.91, -0.08), r, 0.0)
	Props.box(Vector3(0.04, 0.04, 0.4), WOOD_DARK, Vector3(-0.42, 0.78, 0.0), r, 0.0)
	Props.box(Vector3(0.02, 0.36, 0.3), Color("#f3efe2"), Vector3(-0.44, 0.62, 0.0), r, 0.0)
	Props.box(Vector3(0.022, 0.05, 0.3), Color("#a8323a"), Vector3(-0.44, 0.52, 0.0), r, 0.0)
	# lantern on a post beside it, with a warm light
	Props.box(Vector3(0.08, 1.9, 0.08), WOOD_DARK, Vector3(0.52, 0.95, 0.15), r, 0.0)
	Props.box(Vector3(0.22, 0.04, 0.04), WOOD_DARK, Vector3(0.43, 1.86, 0.15), r, 0.0)
	var lamp := Props.box(Vector3(0.12, 0.16, 0.12), Color("#ffcf7a"), Vector3(0.36, 1.74, 0.15), r, 0.0)
	lamp.material_override = Toon.mat(Color("#ffcf7a"), 0.0, 1.6)
	Props.box(Vector3(0.15, 0.03, 0.15), Color("#2b2b30"), Vector3(0.36, 1.835, 0.15), r, 0.0)
	var l := OmniLight3D.new()
	l.light_color = Color("#ffc87a")
	l.light_energy = 0.9
	l.omni_range = 3.2
	l.position = Vector3(0.36, 1.6, -0.1)
	r.add_child(l)
	Props.collider_box(Vector3(0.8, 1.0, 0.5), Transform3D(Basis(), c + Vector3(0, 0.5, 0)), self)


# ---------------------------------------------------------------- shower cabin
func _cabin(spot: int, c: Vector3) -> void:
	var r := Node3D.new()
	r.name = "ShowerCabin"
	add_child(r)
	r.position = c
	var hw := 0.62
	# slatted floor
	for k in 6:
		Props.box(Vector3(1.2, 0.05, 0.15), WOOD, Vector3(0, 0.1, -0.5 + 0.2 * k), r, 0.0)
	Props.box(Vector3(1.24, 0.08, 1.24), WOOD_DARK, Vector3(0, 0.04, 0), r, 0.0)
	# corner posts, back and side walls (shoulder high), roof, a warm lamp
	for x in [-hw, hw]:
		for z in [-hw, hw]:
			Props.box(Vector3(0.09, 2.35, 0.09), WOOD_DARK, Vector3(x, 1.175, z), r, 0.0)
	Props.box(Vector3(1.24, 1.38, 0.05), WOOD, Vector3(0, 0.84, hw), r, 0.0)
	for x in [-hw, hw]:
		Props.box(Vector3(0.05, 1.38, 1.24), WOOD, Vector3(x, 0.84, 0), r, 0.0)
	for y in [0.4, 0.9, 1.4]:          # plank lines
		Props.box(Vector3(1.26, 0.025, 0.06), WOOD_DARK, Vector3(0, y, hw + 0.005), r, 0.0)
		for x in [-hw, hw]:
			Props.box(Vector3(0.06, 0.025, 1.26), WOOD_DARK, Vector3(x * 1.008, y, 0), r, 0.0)
	Props.box(Vector3(1.5, 0.08, 1.5), Color("#5b3a2a"), Vector3(0, 2.38, 0), r, 0.0)
	Props.box(Vector3(1.56, 0.05, 1.56), Color("#f4f6fa"), Vector3(0, 2.44, 0), r, 0.0)        # snow on the roof
	# water tank on the roof, pipe and shower head
	_cyl(0.22, 0.22, 0.4, Color("#6f7a83"), Vector3(0.2, 2.65, 0.25), r)
	_cyl(0.018, 0.018, 0.34, Color("#9aa4ad"), Vector3(0, 2.18, 0.05), r)
	_cyl(0.11, 0.07, 0.05, Color("#9aa4ad"), Vector3(0, 2.0, 0.05), r)
	# curtain rod across the open front, curtain bunched at the left post
	Props.box(Vector3(1.3, 0.025, 0.025), Color("#9aa4ad"), Vector3(0, 1.56, -hw), r, 0.0)
	var cp := Node3D.new()
	cp.name = "Curtain"
	cp.position = Vector3(-hw + 0.04, 0.0, -hw)
	r.add_child(cp)
	var cm := MeshInstance3D.new()
	cm.mesh = _curtain_mesh(1.2, 0.3, 1.55)
	cm.material_override = Toon.char_mat(Color("#f1ead8"))
	cp.add_child(cm)
	var stripe := MeshInstance3D.new()
	stripe.mesh = _curtain_mesh(1.2, 1.3, 1.38)
	stripe.material_override = Toon.char_mat(Color("#a8323a"))
	stripe.position = Vector3(0, 0, -0.004)
	cp.add_child(stripe)
	cp.scale = Vector3(0.18, 1.0, 1.0)
	# water and steam (off until somebody showers)
	var water := CPUParticles3D.new()
	water.name = "Water"
	water.emitting = false
	water.amount = 70
	water.lifetime = 0.32
	var drop := CylinderMesh.new()
	drop.top_radius = 0.008
	drop.bottom_radius = 0.008
	drop.height = 0.16
	drop.radial_segments = 4
	drop.rings = 1
	drop.material = Toon.mat(Color("#bfe6ff"), 0.0, 0.5)
	water.mesh = drop
	water.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	water.emission_sphere_radius = 0.09
	water.direction = Vector3.DOWN
	water.spread = 8.0
	water.initial_velocity_min = 3.0
	water.initial_velocity_max = 3.6
	water.gravity = Vector3(0, -9.8, 0)
	water.position = Vector3(0, 1.97, 0.05)
	r.add_child(water)
	var steam := CPUParticles3D.new()
	steam.name = "Steam"
	steam.emitting = false
	steam.amount = 12
	steam.lifetime = 2.2
	var puff := SphereMesh.new()
	puff.radius = 0.09
	puff.height = 0.11
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = Toon.mat(Color("#dfe7ec"), 0.0, 0.05)
	steam.mesh = puff
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	steam.emission_box_extents = Vector3(0.45, 0.1, 0.45)
	steam.direction = Vector3.UP
	steam.spread = 25.0
	steam.initial_velocity_min = 0.35
	steam.initial_velocity_max = 0.6
	steam.gravity = Vector3(0, 0.15, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.3))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	steam.scale_amount_curve = curve
	steam.scale_amount_min = 0.7
	steam.scale_amount_max = 1.3
	steam.position = Vector3(0, 1.5, 0)
	r.add_child(steam)
	var lamp := Props.box(Vector3(0.1, 0.12, 0.1), Color("#ffcf7a"), Vector3(-hw + 0.08, 2.2, hw - 0.08), r, 0.0)
	lamp.material_override = Toon.mat(Color("#ffcf7a"), 0.0, 1.6)
	var l := OmniLight3D.new()
	l.light_color = Color("#ffc87a")
	l.light_energy = 0.8
	l.omni_range = 2.8
	l.position = Vector3(0, 2.0, 0)
	r.add_child(l)
	for x in [-hw, hw]:
		Props.collider_box(Vector3(0.08, 2.3, 1.3), Transform3D(Basis(), c + Vector3(x, 1.15, 0)), self)
	Props.collider_box(Vector3(1.3, 2.3, 0.08), Transform3D(Basis(), c + Vector3(0, 1.15, hw)), self)
	_cabins[spot] = {"curtain": cp, "water": water, "steam": steam}


## A hanging curtain with soft folds: x from 0 to width, y from y0 to y1, in the XY plane.
static func _curtain_mesh(width: float, y0: float, y1: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for i in n:
		var xa := width * float(i) / float(n)
		var xb := width * float(i + 1) / float(n)
		var za := 0.035 * sin(float(i) / float(n) * TAU * 4.0)
		var zb := 0.035 * sin(float(i + 1) / float(n) * TAU * 4.0)
		var q := [Vector3(xa, y0, za), Vector3(xb, y0, zb), Vector3(xb, y1, zb), Vector3(xa, y1, za)]
		for idx in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
			st.add_vertex(q[idx])
	st.generate_normals()
	return st.commit()


func _cyl(top: float, bottom: float, h: float, col: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Toon.mat(col, 0.0)
	mi.position = pos
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- runtime (every screen)
func _on_ext(seat: String) -> void:
	if seat == "life":
		_started.clear()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var shower_t: Dictionary = {}
	for row in LifeExt.rows():
		var peer: int = row[0]
		var kind: String = row[1]
		var spot: int = row[2]
		var t: float = now - float(row[3])
		if t < 0.0 or t > length(kind):
			continue
		if kind == "shower":
			shower_t[spot] = t
		if _started.get(peer, -1.0) == float(row[3]):
			continue
		var p := _player(peer)
		var lm: LifeMoves = p.get("_life") if p else null
		if lm:
			_started[peer] = float(row[3])
			lm.play_wash(kind, spot, t)
	for spot in _cabins:
		var cab: Dictionary = _cabins[spot]
		var t: float = shower_t.get(spot, -1.0)
		var closed := 0.0
		if t >= 0.0:
			closed = smoothstep(1.3, 1.8, t) * (1.0 - smoothstep(6.3, 6.8, t))
		# (only touched when it changes: setting the scale re-places the curtain every picture otherwise)
		var sx := lerpf(0.18, 1.0, closed)
		var cur := cab.curtain as Node3D
		if cur.scale.x != sx:
			cur.scale.x = sx
		(cab.water as CPUParticles3D).emitting = t >= 1.8 and t < 6.3
		(cab.steam as CPUParticles3D).emitting = t >= 2.1 and t < 6.6


func _player(peer: int) -> Node:
	for n in get_tree().get_nodes_in_group("players"):
		if (n as Node).name == str(peer):
			return n
	return null
