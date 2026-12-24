class_name CozyFront
extends RefCounted
## Cozy Threads boutique front on Main Street (the shop building, awning and name board come from
## the town; this adds what makes it a clothes boutique): two bay display windows either side of the
## door with dressed mannequins on round plinths, warm display lights, a plum hang-tag blade sign
## with the name (lit at night), a garland with little lights over the windows, a plum doormat, and
## an "E: window shopping" spot that opens the outfit picker.

const PLUM := Color("#7d4a5c")
const PLUM_D := Color("#5a3342")
const CREAM := Color("#f3e6d6")
const BRASS := Color("#c9a24a")
const DISPLAY := ["formal", "winter_parka", "xmas_sweater", "elf"]


## The shop's building in the town (null when the town has no Cozy Threads).
static func _building(root: Node3D, spot: Array) -> Node3D:
	var town := root.get_node_or_null("Town")
	if root.name.begins_with("PlanShop_"):   # --- rh1 seat --- the shop's own frame on the new map
		town = root
	if town == null:
		town = root.find_child("Town", true, false)
	if town == null:
		return null
	var want := Vector3(float(spot[0]), 0, float(spot[1]) - float(spot[2]) * 5.5)
	var best: Node3D = null
	var bd := 2.0
	for c in town.get_children():
		if c is Node3D and not (c is MeshInstance3D):
			var d := Vector2((c as Node3D).position.x - want.x, (c as Node3D).position.z - want.z).length()
			if d < bd:
				bd = d
				best = c
	return best


static func make(root: Node3D) -> void:
	if MapPlan.rehoused("clothes"):   # --- rh1 seat --- built in today's numbers inside the shop's frame, then moved with it
		var f := root.get_node_or_null("PlanShop_clothes") as Node3D
		if f == null:
			return
		var xf := f.transform
		f.transform = Transform3D.IDENTITY
		_make(f, MapBuilder.SHOP_SPOTS_TODAY["clothes"])
		var cs := f.find_child("CozySign", true, false)   # the new map's fascia and blade sign name it (place_signs.gd)
		if cs:
			cs.free()
		f.transform = xf
		return
	_make(root, MapBuilder.SHOP_SPOTS.get("clothes", []))


static func _make(root: Node3D, spot: Array) -> void:
	if spot.is_empty():
		return
	var b := _building(root, spot)
	var face := float(spot[2])
	var a: AABB
	if b:
		a = MapBuilder._world_aabb(b)
	else:
		a = AABB(Vector3(float(spot[0]) - 6.0, 0, float(spot[1]) - face * 5.5 - 6.0), Vector3(12, 9, 12))
	var front := a.end.z if face > 0.0 else a.position.z
	var cx := a.get_center().x
	var half := a.size.x * 0.5
	var out := Vector3(0, 0, face)            # from the wall out to the street
	var yaw := 0.0 if face > 0.0 else PI      # local +Z = out to the street
	var bas := Basis(Vector3.UP, yaw)
	var n := Node3D.new()
	n.name = "CozyThreadsFront"
	root.add_child(n)
	n.position = Vector3(cx, a.position.y, front)
	n.rotation.y = yaw
	# in n's space: x along the facade, +z out to the street, y up from the pavement
	var st := Props.vc_begin()
	var bay_w := clampf(half * 0.42, 1.8, 2.5)
	var bay_x := clampf(half * 0.55, 2.4, 3.4)
	var depth := 1.05
	var h := 2.25
	for sx in [-1.0, 1.0]:
		var bx: float = sx * bay_x
		# plinth / base course, the window floor, frame posts, top box with a plum fascia
		Props.vc_box(st, Vector3(bay_w + 0.2, 0.55, depth + 0.1), Transform3D(Basis(), Vector3(bx, 0.275, depth * 0.5)), PLUM_D)
		Props.vc_box(st, Vector3(bay_w, 0.04, depth - 0.08), Transform3D(Basis(), Vector3(bx, 0.57, depth * 0.5 - 0.02)), Color("#b48a64"))
		for px in [-1.0, 1.0]:
			# (--- rh1 seat --- the frame posts go down through the plinth to the ground: same look, they stand on something)
			Props.vc_box(st, Vector3(0.12, h, 0.12), Transform3D(Basis(), Vector3(bx + px * (bay_w * 0.5 + 0.04), h * 0.5, depth - 0.02)), PLUM)
			Props.vc_box(st, Vector3(0.08, h, depth), Transform3D(Basis(), Vector3(bx + px * (bay_w * 0.5 + 0.06), h * 0.5, depth * 0.5)), PLUM)
		Props.vc_box(st, Vector3(bay_w + 0.28, 0.32, depth + 0.14), Transform3D(Basis(), Vector3(bx, h + 0.16, depth * 0.5 + 0.02)), PLUM)
		Props.vc_box(st, Vector3(bay_w + 0.34, 0.05, depth + 0.2), Transform3D(Basis(), Vector3(bx, h + 0.345, depth * 0.5 + 0.02)), BRASS)
		# warm back wall of the display (reads through the open front as a lit window)
		Props.vc_box(st, Vector3(bay_w, h - 0.6, 0.04), Transform3D(Basis(), Vector3(bx, 0.6 + (h - 0.6) * 0.5, 0.03)), Color("#f6dcc8"))
		# glazing bars: a slim cross-bar and two thin glints, so the open front reads as glass
		Props.vc_box(st, Vector3(bay_w, 0.05, 0.04), Transform3D(Basis(), Vector3(bx, h - 0.42, depth - 0.02)), PLUM)
		for g in 2:
			var gx := bx - bay_w * 0.28 + g * 0.18
			Props.vc_box(st, Vector3(0.03, 0.55, 0.01), Transform3D(Basis(Vector3.BACK, 0.6), Vector3(gx, 1.55 + g * 0.1, depth - 0.01)), Color(1, 1, 1))
		# round plinth for the mannequin
		var pl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.36
		cm.bottom_radius = 0.4
		cm.height = 0.12
		pl.mesh = cm
		pl.material_override = Toon.mat(CREAM, 0.0)
		pl.position = Vector3(bx, 0.65, depth * 0.48)
		n.add_child(pl)
		# warm display light (on at night with the other shop lights)
		var ol := OmniLight3D.new()
		ol.position = Vector3(bx, h - 0.2, depth * 0.7)
		ol.light_color = Color("#ffcf9a")
		ol.light_energy = 1.3
		ol.omni_range = 3.4
		ol.add_to_group("night_light")
		n.add_child(ol)
	# plum doormat and a brass threshold
	Props.vc_box(st, Vector3(1.6, 0.03, 0.9), Transform3D(Basis(), Vector3(0, 0.015, 0.55)), PLUM)
	Props.vc_box(st, Vector3(1.2, 0.035, 0.55), Transform3D(Basis(), Vector3(0, 0.02, 0.55)), Color("#a8687a"))
	# garland along the top of both windows with little warm bulbs
	var bulbs: Array = []
	for sx in [-1.0, 1.0]:
		var bx2: float = sx * bay_x
		var k := 9
		for i in k:
			var t := float(i) / float(k - 1)
			var x := bx2 - bay_w * 0.55 + t * bay_w * 1.1
			var sag := sin(t * PI) * 0.18
			Props.vc_box(st, Vector3(0.26, 0.16, 0.16), Transform3D(Basis(Vector3.UP, t * 3.0), Vector3(x, h + 0.42 - sag + 0.1, depth + 0.12)), Color("#2e6b4f") if i % 2 == 0 else Color("#3f7d5c"))
			if i % 2 == 1:
				bulbs.append(Vector3(x, h + 0.42 - sag, depth + 0.2))
	Props.vc_commit(st, n, 0.6, 160.0)
	for i in bulbs.size():
		var bm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		bm.mesh = sm
		bm.material_override = Toon.mat([Color("#ffcf6a"), Color("#d84a4a"), Color("#f3e6d6")][i % 3], 0.0, 2.0)
		bm.position = bulbs[i]
		n.add_child(bm)
	# the mannequins: real outfits from the picker on still figures
	for i in 2:
		var app := Settings.sanitize_appearance({"char": ["suit", "casual"][i], "skin": "#e9dccd", "glasses": false})
		app = OutfitsExt.wear_preset(app, DISPLAY[i])
		var r := CharacterRig.new()
		r.name = "Mannequin%d" % i
		n.add_child(r)
		r.position = Vector3((-1.0 if i == 0 else 1.0) * bay_x, 0.71, depth * 0.48)
		r.rotation.y = PI + (0.35 if i == 0 else -0.35)   # turned a little toward the door
		r.build(app)
		r.scale = Vector3.ONE * 0.86
	# hang-tag blade sign on a brass bracket at the corner, readable along the street
	var sx2 := half - 0.4
	var sign := Node3D.new()
	sign.name = "CozySign"
	n.add_child(sign)
	sign.position = Vector3(sx2, 3.0, 1.0)
	var bst := Props.vc_begin()
	Props.vc_box(bst, Vector3(0.06, 0.06, 1.25), Transform3D(Basis(), Vector3(0, 0.62, -0.38)), BRASS)
	Props.vc_box(bst, Vector3(0.05, 0.5, 0.05), Transform3D(Basis(), Vector3(0, 0.38, -0.98)), BRASS)
	# the tag: plum board, cut corners at the top, cream inner line
	Props.vc_box(bst, Vector3(0.1, 1.05, 1.3), Transform3D(Basis(), Vector3(0, -0.05, 0.0)), PLUM)
	Props.vc_box(bst, Vector3(0.12, 0.95, 1.2), Transform3D(Basis(), Vector3(0, -0.05, 0.0)), PLUM_D)
	Props.vc_box(bst, Vector3(0.13, 0.86, 1.1), Transform3D(Basis(), Vector3(0, -0.05, 0.0)), PLUM)
	for sz in [-1.0, 1.0]:
		Props.vc_box(bst, Vector3(0.1, 0.32, 0.32), Transform3D(Basis(Vector3.RIGHT, PI * 0.25), Vector3(0, 0.47, sz * 0.65)), PLUM)
		Props.vc_box(bst, Vector3(0.02, 0.6, 0.02), Transform3D(Basis(Vector3.RIGHT, sz * 0.5), Vector3(0, 0.62, sz * 0.22)), BRASS)
	Props.vc_commit(bst, sign, 0.6, 160.0)
	# eyelet
	var eye := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.05
	tm.outer_radius = 0.08
	eye.mesh = tm
	eye.rotation.z = PI * 0.5
	eye.position = Vector3(0, 0.32, 0)
	eye.material_override = Toon.mat(BRASS, 0.0)
	sign.add_child(eye)
	for side in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "Cozy\nThreads"
		l.font_size = 64
		l.pixel_size = 0.0042
		l.line_spacing = -8.0
		l.font = Boutique.serif()
		l.modulate = Color("#fbf3ee")
		l.outline_size = 0
		l.position = Vector3(side * 0.075, -0.07, 0)
		l.rotation.y = side * PI * 0.5
		l.double_sided = false
		sign.add_child(l)
		var sub := Label3D.new()
		sub.text = "boutique & tailoring"
		sub.font_size = 28
		sub.pixel_size = 0.0042
		sub.font = Boutique.serif(true)
		sub.modulate = Color("#e8c9a0")
		sub.outline_size = 0
		sub.position = Vector3(side * 0.075, -0.42, 0)
		sub.rotation.y = side * PI * 0.5
		sub.double_sided = false
		sign.add_child(sub)
	# a small lamp either side of the tag so the name reads at night
	for lx in [-0.7, 0.7]:
		var sl := OmniLight3D.new()
		sl.position = Vector3(lx, 0.25, 0.0)
		sl.light_color = Color("#ffd9a8")
		sl.light_energy = 1.6
		sl.omni_range = 2.2
		sl.add_to_group("night_light")
		sign.add_child(sl)
	# colliders: the two window bays
	for sx in [-1.0, 1.0]:
		var c := (Transform3D(bas, n.position)) * Vector3(sx * bay_x, 1.2, depth * 0.5)
		Props.collider_box(Vector3(bay_w + 0.3, 2.4, depth + 0.15), Transform3D(bas, c), root)
	# window shopping: stand at a display window and press E to open the outfit picker
	var spot_pos := (Transform3D(bas, n.position)) * Vector3(-bay_x, 0, depth + 0.9)
	Interactable.make(root, spot_pos, 1.8,
		func(_p: Node) -> String: return "E: Window shopping at Cozy Threads (change your outfit)",
		func(_p: Node) -> void: Events.open_creator.emit(true), "CozyWindow")
	print("[outfits] Cozy Threads front at (%.1f, %.1f) facing %s, windows %.1f m wide" % [cx, front, "south" if face > 0 else "north", bay_w])
	if out.length() < 0.0:
		return
