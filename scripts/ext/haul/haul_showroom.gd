class_name HaulShowroom
extends RefCounted
## Haul seat: the Sleighway Motors showroom at 2 Motor Mile (new map). A long, low showroom with a glass front you
## can see two cars through, a red fascia band with the sign (Signs), the art seat's fronts kit for the door,
## cornice and lamps, and the lot in front of it. Built once on every PC: one merged mesh for the walls and trim,
## one for the glass, the sign's own mesh, two car models inside and one collision box. Far away: not drawn.

const W := 30.0           # frontage
const D := 14.0           # depth
const H := 6.0            # wall height
const GLASS_H := 4.0      # the windows, from the kick base up
const BASE_H := 0.45
const WALL := Color("#efe8da")
const RED := Color("#8c2f28")
const FLOOR := Color("#d8d3c6")
const SHOW_R := 260.0


## Builds the showroom under `parent` (the lot's node); `at` = the middle of its floor in the parent's frame, its
## glass front facing +Z (the street).
static func build(parent: Node3D, at: Vector3, n: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Showroom"
	parent.add_child(root)
	root.position = at
	var st := Props.vc_begin()
	var o := Transform3D.IDENTITY
	var zf := D * 0.5
	# floor, back and side walls, roof
	FrontGeo.box(st, o, Vector3(W, 0.2, D), Vector3(0, 0.1, 0), FLOOR)
	FrontGeo.box(st, o, Vector3(W, H, 0.3), Vector3(0, H * 0.5, -zf + 0.15), WALL)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, o, Vector3(0.3, H, D), Vector3(sx * (W * 0.5 - 0.15), H * 0.5, 0), WALL)
		FrontGeo.box(st, o, Vector3(0.7, H + 0.1, 0.55), Vector3(sx * (W * 0.5 - 0.1), (H + 0.1) * 0.5, zf), RED)   # corner pillars
	FrontGeo.box(st, o, Vector3(W + 0.6, 0.35, D + 0.6), Vector3(0, H + 0.17, 0), Color("#8f969c"))
	# the front: kick base, mullions, the red band the sign hangs on
	FrontGeo.box(st, o, Vector3(W - 0.6, BASE_H, 0.4), Vector3(0, BASE_H * 0.5, zf - 0.05), RED.darkened(0.2))
	FrontGeo.box(st, o, Vector3(W, H - BASE_H - GLASS_H, 0.45), Vector3(0, BASE_H + GLASS_H + (H - BASE_H - GLASS_H) * 0.5, zf), RED)
	var bays := 8
	for i in bays + 1:
		var x := -W * 0.5 + 0.35 + (W - 0.7) * float(i) / float(bays)
		FrontGeo.box(st, o, Vector3(0.16, GLASS_H, 0.22), Vector3(x, BASE_H + GLASS_H * 0.5, zf), Color("#3a3f45"))
	FrontGeo.box(st, o, Vector3(W - 0.6, 0.12, 0.26), Vector3(0, BASE_H + GLASS_H, zf), Color("#3a3f45"))
	# the kit's parts: a glass door in the middle bay, the cornice on top, two wall lamps
	Fronts.door(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.0, zf + 0.14)), n, {"col": RED, "trim": FrontGeo.CREAM, "glass": true, "w": 1.9, "h": 2.5})
	Fronts.cornice(st, Transform3D(Basis.IDENTITY, Vector3(0, H + 0.35, zf + 0.25)), W + 0.6, n, FrontGeo.CREAM, false)
	for sx: float in [-1.0, 1.0]:
		Fronts.lamp(st, Transform3D(Basis.IDENTITY, Vector3(sx * (W * 0.5 - 1.2), BASE_H + GLASS_H + 0.2, zf + 0.25)), n)
	var body := Props.vc_commit(st, root, 0.0, SHOW_R, true)
	body.name = "Walls"
	# the glass front (see-through: the cars inside show)
	var glass := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(W - 0.8, GLASS_H, 0.05)
	glass.mesh = gm
	glass.material_override = Toon.glass_mat()
	glass.position = Vector3(0, BASE_H + GLASS_H * 0.5, zf - 0.02)
	glass.visibility_range_end = SHOW_R
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass)
	# the sign on the red band
	var board := Signs.make("fascia", "SLEIGHWAY MOTORS", {"n": n, "w": W * 0.62, "h": 1.25, "font": "bold", "sub": "cars - trucks - trailers", "snow": 0.0, "vis": SHOW_R})
	board.position = Vector3(0, BASE_H + GLASS_H + (H - BASE_H - GLASS_H) * 0.5 - 0.05, zf + 0.24)
	root.add_child(board)
	# two cars on show inside, turned to the window
	for pair: Array in [["zephyr", -W * 0.25, 0.5], ["rallycar", W * 0.25, -0.5]]:
		var def: Dictionary = Defs.VEHICLES.get(String(pair[0]), {})
		var m := Toon.model(String(def.get("model", "")))
		if m == null:
			continue
		m.scale = Vector3.ONE * float(def.get("scale", Vehicle.MODEL_SCALE))
		m.position = Vector3(float(pair[1]), 0.2, 0.5)
		m.rotation.y = float(pair[2])
		root.add_child(m)
		Toon.apply(m, 0.0)
		Props.set_vis_range(m, 120.0, false)
	# solid: one box, nobody walks through the walls
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(W, H, D)
	cs.shape = bs
	cs.position = Vector3(0, H * 0.5, 0)
	sb.add_child(cs)
	root.add_child(sb)
	return root
