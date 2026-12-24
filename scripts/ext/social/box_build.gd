class_name SocialBoxBuild
extends RefCounted
## Snowglove Gym, the building (social seat): a warm brick hall with a raised boxing ring in the middle,
## benches along both sides, a heavy bag, lamps over the ring, the champion's board on the back wall.
## Built in its own numbers (origin = middle of the floor, +Z = the street / the door) inside one node that
## is put at MapPlan.anchor("gym") (or at a stand-in spot in the test yard). Everything that does not move is
## two merged meshes (outside with snow on top, inside without) plus a few labels and three lamps.

const HALL := Vector3(28.0, 6.2, 17.0)      # outer size
const WALL := 0.3
const DOOR_W := 4.2
const DOOR_H := 3.4
const RING_Z := -1.2                         # ring middle (hall numbers)
const DECK := 0.62                           # ring floor above the hall floor
const DECK_HALF := 3.6                       # the ring's deck, half size
const ROPE_HALF := 3.05                      # ropes and posts, half size
const ROPE_H := [0.45, 0.85, 1.25]           # above the deck
const FLOOR := 0.08                          # hall floor top above the pad
const BAG := Vector3(11.8, FLOOR, -6.5)      # the heavy bag (hall numbers)

const BRICK := Color("#9a4b3b")
const BRICK2 := Color("#86402f")
const TRIM := Color("#efe2c4")
const ROOF := Color("#4c4f5a")
const WOOD := Color("#b98a5a")
const WOOD2 := Color("#9c6f45")
const CANVAS := Color("#e9e2d2")
const SKIRT := Color("#2c3e63")
const RED := Color("#b8352b")
const BLUE := Color("#2f5d9a")
const ROPE := Color("#f4efe4")
const GOLD := Color("#d9962b")
const WARM := Color("#ffd9a0")


## Builds the hall under `g` (hall numbers). Returns {"champ": Label3D, "score": Label3D}.
static func build(g: Node3D, with_hall: bool) -> Dictionary:
	var out_st := Props.vc_begin()
	var in_st := Props.vc_begin()
	var hx := HALL.x * 0.5
	var hz := HALL.z * 0.5
	if with_hall:
		# floor (wooden boards in two tones)
		for i in 14:
			var x0 := -hx + WALL + float(i) * (HALL.x - WALL * 2.0) / 14.0
			var w := (HALL.x - WALL * 2.0) / 14.0
			Props.vc_box(in_st, Vector3(w - 0.02, 0.1, HALL.z - WALL * 2.0), Transform3D(Basis(), Vector3(x0 + w * 0.5, FLOOR - 0.05, 0)), WOOD if i % 2 == 0 else WOOD2)
		Props.collider_box(Vector3(HALL.x, 0.3, HALL.z), Transform3D(Basis(), Vector3(0, FLOOR - 0.15, 0)), g, "wood")
		# the test yard's stand-in: a stone plinth meets the ground where it slopes (the real pad is level)
		if Settings.cl_yard:
			Props.vc_box(out_st, Vector3(HALL.x + 0.2, 1.6, HALL.z + 0.2), Transform3D(Basis(), Vector3(0, -0.8, 0)), Color("#6f6a63"))
		# walls: brick outside, plaster inside, a darker plinth; the front wall has the door
		_wall(out_st, in_st, g, Vector3(-hx + WALL * 0.5, 0, 0), Vector3(WALL, HALL.y, HALL.z), true)
		_wall(out_st, in_st, g, Vector3(hx - WALL * 0.5, 0, 0), Vector3(WALL, HALL.y, HALL.z), true)
		_wall(out_st, in_st, g, Vector3(0, 0, -hz + WALL * 0.5), Vector3(HALL.x, HALL.y, WALL), false)
		var side_w := (HALL.x - DOOR_W) * 0.5
		_wall(out_st, in_st, g, Vector3(-hx + side_w * 0.5, 0, hz - WALL * 0.5), Vector3(side_w, HALL.y, WALL), false)
		_wall(out_st, in_st, g, Vector3(hx - side_w * 0.5, 0, hz - WALL * 0.5), Vector3(side_w, HALL.y, WALL), false)
		Props.vc_box(out_st, Vector3(DOOR_W, HALL.y - DOOR_H, WALL), Transform3D(Basis(), Vector3(0, DOOR_H + (HALL.y - DOOR_H) * 0.5, hz - WALL * 0.5)), BRICK)
		Props.collider_box(Vector3(DOOR_W, HALL.y - DOOR_H, WALL), Transform3D(Basis(), Vector3(0, DOOR_H + (HALL.y - DOOR_H) * 0.5, hz - WALL * 0.5)), g)
		# door frame and the open double doors folded back against the wall
		Props.vc_box(out_st, Vector3(DOOR_W + 0.5, 0.3, 0.42), Transform3D(Basis(), Vector3(0, DOOR_H + 0.15, hz)), TRIM)
		for s: float in [-1.0, 1.0]:
			Props.vc_box(out_st, Vector3(0.25, DOOR_H, 0.42), Transform3D(Basis(), Vector3(s * (DOOR_W * 0.5 + 0.12), DOOR_H * 0.5, hz)), TRIM)
			Props.vc_box(out_st, Vector3(0.08, DOOR_H - 0.2, DOOR_W * 0.5 - 0.1), Transform3D(Basis(), Vector3(s * (DOOR_W * 0.5 + 0.3), DOOR_H * 0.5, hz + DOOR_W * 0.25 + 0.1)), Color("#5b3a28"))
		# step and mat at the door
		Props.vc_box(out_st, Vector3(DOOR_W + 1.0, 0.12, 1.4), Transform3D(Basis(), Vector3(0, FLOOR - 0.06, hz + 0.7)), Color("#a9a39a"))
		# windows: warm glass in cream frames along both long walls and the front
		for i in 4:
			var wz := -hz + 2.6 + float(i) * 3.9
			for s: float in [-1.0, 1.0]:
				_window(out_st, in_st, Vector3(s * hx, 3.6, wz), true, s)
		for s: float in [-1.0, 1.0]:
			_window(out_st, in_st, Vector3(s * (DOOR_W * 0.5 + 4.2), 3.0, hz), false, 1.0)
			_window(out_st, in_st, Vector3(s * (DOOR_W * 0.5 + 8.6), 3.0, hz), false, 1.0)
		# roof: a ceiling inside, a low gable outside (snow on it)
		# a boarded wooden ceiling (it reads as a ceiling in the painted light) with dark beams across
		for i in 10:
			var cz := -hz + WALL + (HALL.z - WALL * 2.0) * (float(i) + 0.5) / 10.0
			Props.vc_box(in_st, Vector3(HALL.x - WALL * 2.0, 0.2, (HALL.z - WALL * 2.0) / 10.0 - 0.03), Transform3D(Basis(), Vector3(0, HALL.y - 0.1, cz)), Color("#8a6446") if i % 2 == 0 else Color("#7b583d"))
		for i in 6:
			Props.vc_box(in_st, Vector3(0.32, 0.45, HALL.z - WALL * 2.0), Transform3D(Basis(), Vector3(-hx + 2.4 + float(i) * 4.65, HALL.y - 0.42, 0)), Color("#4a3426"))
		Props.vc_box(out_st, Vector3(HALL.x + 0.6, 0.35, HALL.z + 0.6), Transform3D(Basis(), Vector3(0, HALL.y + 0.17, 0)), ROOF)
		var gable := Props.prism(Vector3(HALL.z + 0.4, 1.8, HALL.x + 0.4), ROOF, Vector3(0, HALL.y + 0.35 + 0.9, 0), g, 1.0)
		gable.rotation.y = PI * 0.5
		gable.visibility_range_end = 400.0
		Props.collider_box(Vector3(HALL.x, 0.4, HALL.z), Transform3D(Basis(), Vector3(0, HALL.y + 0.2, 0)), g)
		# the name board over the door, a glove on each side of it
		Props.vc_box(out_st, Vector3(9.2, 1.3, 0.2), Transform3D(Basis(), Vector3(0, DOOR_H + 1.25, hz + 0.18)), Color("#2b2522"))
		Props.vc_box(out_st, Vector3(9.5, 1.5, 0.12), Transform3D(Basis(), Vector3(0, DOOR_H + 1.25, hz + 0.1)), GOLD)
		var nm := _label(g, "SNOWGLOVE GYM", Vector3(0, DOOR_H + 1.3, hz + 0.3), 0.0, 150, Color("#f6ecda"))
		nm.outline_size = 0
		var sub := _label(g, "boxing  ·  est. 1952", Vector3(0, DOOR_H + 0.82, hz + 0.3), 0.0, 52, Color("#e7c27a"))
		sub.outline_size = 0
		for s: float in [-1.0, 1.0]:
			_glove(out_st, Vector3(s * 5.3, DOOR_H + 1.25, hz + 0.35), RED)
		# lamps on the front either side of the door
		for s: float in [-1.0, 1.0]:
			Props.vc_box(out_st, Vector3(0.3, 0.45, 0.3), Transform3D(Basis(), Vector3(s * (DOOR_W * 0.5 + 0.9), 2.7, hz + 0.25)), Color("#2b2522"))
			Props.vc_box(out_st, Vector3(0.22, 0.3, 0.22), Transform3D(Basis(), Vector3(s * (DOOR_W * 0.5 + 0.9), 2.7, hz + 0.27)), WARM)
	# --- the ring ---
	var rz := RING_Z
	var deck_y := FLOOR + DECK
	Props.vc_box(in_st, Vector3(DECK_HALF * 2.0, DECK - 0.08, DECK_HALF * 2.0), Transform3D(Basis(), Vector3(0, FLOOR + (DECK - 0.08) * 0.5, rz)), SKIRT)
	Props.vc_box(in_st, Vector3(DECK_HALF * 2.0 + 0.06, 0.1, DECK_HALF * 2.0 + 0.06), Transform3D(Basis(), Vector3(0, deck_y - 0.05, rz)), CANVAS)
	Props.vc_box(in_st, Vector3(1.6, 0.012, 1.6), Transform3D(Basis(), Vector3(0, deck_y + 0.006, rz)), Color("#c9a35a"))   # the gym's star in the middle
	Props.collider_box(Vector3(DECK_HALF * 2.0, DECK, DECK_HALF * 2.0), Transform3D(Basis(), Vector3(0, FLOOR + DECK * 0.5, rz)), g, "wood")
	# corner posts: red (front left), blue (back right), white neutral corners
	var corners: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var post_col: Array[Color] = [RED, TRIM, BLUE, TRIM]
	for i in 4:
		var c := corners[i] * ROPE_HALF
		Props.vc_box(in_st, Vector3(0.2, 1.5, 0.2), Transform3D(Basis(), Vector3(c.x, deck_y + 0.75, rz + c.y)), post_col[i])
		Props.vc_box(in_st, Vector3(0.3, 0.9, 0.3), Transform3D(Basis(), Vector3(c.x, deck_y + 0.75, rz + c.y)), post_col[i].darkened(0.1))
		# corner stools for the breaks
		Props.vc_box(in_st, Vector3(0.45, 0.06, 0.45), Transform3D(Basis(), Vector3(c.x * 0.86, deck_y + 0.5, rz + c.y * 0.86)), WOOD2)
		Props.vc_box(in_st, Vector3(0.06, 0.5, 0.06), Transform3D(Basis(), Vector3(c.x * 0.86, deck_y + 0.25, rz + c.y * 0.86)), WOOD2)
	# ropes on all four sides (three each) and their collider: nobody walks in or falls out
	for k in 4:
		var a: Vector2 = corners[k] * ROPE_HALF
		var b: Vector2 = corners[(k + 1) % 4] * ROPE_HALF
		for h: float in ROPE_H:
			Props.vc_beam(in_st, Vector3(a.x, deck_y + h, rz + a.y), Vector3(b.x, deck_y + h, rz + b.y), 0.05, ROPE if h != ROPE_H[1] else Color("#c93a2e"))
		var mid := (a + b) * 0.5
		var size := Vector3(absf(b.x - a.x) + 0.2, 1.7, absf(b.y - a.y) + 0.2)
		var rope := Props.collider_box(size, Transform3D(Basis(), Vector3(mid.x, deck_y + 0.85, rz + mid.y)), g)
		rope.collision_layer = 64   # players only: the camera and the ragdoll pass the ropes
	# steps at the red and blue corners (looks only: the boxers are let in by the referee)
	for i: int in [0, 2]:
		var c2: Vector2 = corners[i] * (DECK_HALF + 0.35)
		for st in 2:
			var sy := FLOOR + DECK * (0.33 + 0.33 * float(st))
			var off := corners[i] * (0.45 - 0.42 * float(st))
			Props.vc_box(in_st, Vector3(0.9, 0.12, 0.42), Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(c2.x + off.x, sy - 0.06, rz + c2.y + off.y)), WOOD)
	if with_hall:
		# benches along both sides, facing the ring
		for s: float in [-1.0, 1.0]:
			for row in 2:
				var bx := s * (7.2 + float(row) * 2.2)
				var by := FLOOR + 0.45 + float(row) * 0.4
				Props.vc_box(in_st, Vector3(0.5, 0.08, 8.5), Transform3D(Basis(), Vector3(bx, by, rz)), WOOD)
				if row == 1:
					Props.vc_box(in_st, Vector3(0.9, 0.4, 8.5), Transform3D(Basis(), Vector3(bx, FLOOR + 0.2, rz)), WOOD2)
				for lz: float in [-3.8, 0.0, 3.8]:
					Props.vc_box(in_st, Vector3(0.08, by - FLOOR, 0.08), Transform3D(Basis(), Vector3(bx, FLOOR + (by - FLOOR) * 0.5, rz + lz)), WOOD2)
				Props.collider_box(Vector3(0.6, by - FLOOR + 0.05, 8.5), Transform3D(Basis(), Vector3(bx, FLOOR + (by - FLOOR) * 0.5, rz)), g)
		# the heavy bag's beam (the bag itself swings: SocialBag) and a rack of gloves
		var bag := BAG
		Props.vc_box(in_st, Vector3(0.12, 0.12, 2.2), Transform3D(Basis(), Vector3(bag.x, HALL.y - 0.5, bag.z + 0.9)), Color("#3a3a3a"))
		Props.vc_box(in_st, Vector3(2.4, 0.08, 0.4), Transform3D(Basis(), Vector3(-hx + 0.5, 1.6, -hz + 3.4)), WOOD2)
		for i in 4:
			_glove(in_st, Vector3(-hx + 0.55, 1.45, -hz + 2.6 + float(i) * 0.5), RED if i % 2 == 0 else BLUE, 0.6)
		# posters and the champion's board on the back wall
		Props.vc_box(in_st, Vector3(5.2, 2.4, 0.08), Transform3D(Basis(), Vector3(0, 3.6, -hz + WALL + 0.05)), Color("#2b2522"))
		Props.vc_box(in_st, Vector3(5.4, 2.6, 0.05), Transform3D(Basis(), Vector3(0, 3.6, -hz + WALL + 0.02)), GOLD)
		for s: float in [-1.0, 1.0]:
			Props.vc_box(in_st, Vector3(1.6, 2.2, 0.05), Transform3D(Basis(), Vector3(s * 6.5, 3.4, -hz + WALL + 0.03)), Color("#efe2c4"))
			Props.vc_box(in_st, Vector3(1.3, 0.7, 0.06), Transform3D(Basis(), Vector3(s * 6.5, 3.9, -hz + WALL + 0.04)), RED if s < 0 else BLUE)
			var pl := _label(g, "FRIDAY\nNIGHT\nBOUTS" if s < 0 else "GLOVES\nUP,\nFRIENDS", Vector3(s * 6.5, 3.05, -hz + WALL + 0.09), 0.0, 44, Color("#3b2a20"))
			pl.outline_size = 0
		# lamps over the ring (and their light: three lamps, no shadows, fade out with distance)
		for lx: float in [-1.6, 1.6]:
			Props.vc_box(in_st, Vector3(1.0, 0.25, 0.5), Transform3D(Basis(), Vector3(lx, HALL.y - 1.3, rz)), Color("#2b2522"))
			Props.vc_box(in_st, Vector3(0.9, 0.04, 0.42), Transform3D(Basis(), Vector3(lx, HALL.y - 1.44, rz)), WARM)
			Props.vc_beam(in_st, Vector3(lx, HALL.y - 0.2, rz), Vector3(lx, HALL.y - 1.2, rz), 0.02, Color("#3a3a3a"))
		_light(g, Vector3(0, HALL.y - 1.8, rz), 2.6, 11.0)
		_light(g, Vector3(-9.0, HALL.y - 1.5, rz), 1.6, 10.0)
		_light(g, Vector3(9.0, HALL.y - 1.5, rz), 1.6, 10.0)
		_light(g, Vector3(0, HALL.y - 1.5, hz - 3.0), 1.2, 9.0)
		# hanging lamps over the benches (looks) to go with the lights
		for lx2: float in [-9.0, 9.0]:
			Props.vc_box(in_st, Vector3(0.6, 0.3, 0.6), Transform3D(Basis(), Vector3(lx2, HALL.y - 1.3, rz)), Color("#2b2522"))
			Props.vc_box(in_st, Vector3(0.5, 0.04, 0.5), Transform3D(Basis(), Vector3(lx2, HALL.y - 1.46, rz)), WARM)
			Props.vc_beam(in_st, Vector3(lx2, HALL.y - 0.2, rz), Vector3(lx2, HALL.y - 1.15, rz), 0.02, Color("#3a3a3a"))
	var outer := Props.vc_commit(out_st, g, 1.0, 400.0)
	var inner := Props.vc_commit(in_st, g, 0.0, 160.0, false)
	if outer:
		outer.name = "GymOutside"
	if inner:
		inner.name = "GymInside"
	var champ := _label(g, "", Vector3(0, 3.62, -hz + WALL + 0.12), 0.0, 60, Color("#f6ecda")) if with_hall else _label(g, "", Vector3(0, deck_y + 3.0, rz - ROPE_HALF - 0.6), 0.0, 60, Color("#f6ecda"))
	champ.outline_size = 0
	# a scoreboard hanging over the ring, readable from both benches
	var score := _label(g, "", Vector3(0, deck_y + 4.3, rz), 0.0, 52, Color("#f6ecda"))
	score.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	score.font = load("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf") as Font   # has the stars
	score.outline_size = 10
	score.outline_modulate = Color("#2b2522")
	return {"champ": champ, "score": score}


static func _wall(out_st: SurfaceTool, in_st: SurfaceTool, g: Node3D, at: Vector3, size: Vector3, side: bool) -> void:
	var c := Vector3(at.x, size.y * 0.5, at.z)
	Props.vc_box(out_st, size, Transform3D(Basis(), c), BRICK)
	# brick courses: thin darker bands on the outside
	var n := int(size.y / 0.9)
	for i in n:
		var band := Vector3(size.x + 0.02, 0.06, size.z + 0.02)
		Props.vc_box(out_st, band, Transform3D(Basis(), Vector3(at.x, 0.45 + float(i) * 0.9, at.z)), BRICK2)
	Props.vc_box(out_st, Vector3(size.x + 0.06, 0.7, size.z + 0.06), Transform3D(Basis(), Vector3(at.x, 0.35, at.z)), Color("#6f6a63"))
	Props.vc_box(out_st, Vector3(size.x + 0.08, 0.22, size.z + 0.08), Transform3D(Basis(), Vector3(at.x, size.y - 0.11, at.z)), TRIM)
	# the inside face: plaster above, wood panelling below
	var inward := Vector3(-signf(at.x), 0, 0) if side else Vector3(0, 0, -signf(at.z))
	var face := Vector3(0.02, 0, size.z) if side else Vector3(size.x, 0, 0.02)
	var fc := Vector3(at.x, 0, at.z) + inward * (WALL * 0.5 + 0.01)
	Props.vc_box(in_st, Vector3(face.x, size.y - 1.4, face.z), Transform3D(Basis(), fc + Vector3(0, 1.4 + (size.y - 1.4) * 0.5, 0)), Color("#e9cfa6"))
	Props.vc_box(in_st, Vector3(face.x, 1.4, face.z), Transform3D(Basis(), fc + Vector3(0, 0.7, 0)), Color("#8a5d3b"))
	Props.collider_box(size, Transform3D(Basis(), c), g)


static func _window(out_st: SurfaceTool, in_st: SurfaceTool, at: Vector3, side: bool, s: float) -> void:
	var sz := Vector3(0.36, 1.6, 2.0) if side else Vector3(2.0, 1.6, 0.36)
	var glass := Vector3(0.38, 1.36, 1.76) if side else Vector3(1.76, 1.36, 0.38)
	Props.vc_box(out_st, sz, Transform3D(Basis(), at), TRIM)
	Props.vc_box(out_st, glass, Transform3D(Basis(), at), Color("#f5c97e"))
	Props.vc_box(out_st, (Vector3(0.4, 1.36, 0.08) if side else Vector3(0.08, 1.36, 0.4)), Transform3D(Basis(), at), TRIM)
	Props.vc_box(in_st, (Vector3(0.05, 1.36, 1.76) if side else Vector3(1.76, 1.36, 0.05)), Transform3D(Basis(), at - (Vector3(s * 0.2, 0, 0) if side else Vector3(0, 0, 0.2))), Color("#cfe0ea"))


static func _glove(st: SurfaceTool, at: Vector3, col: Color, k: float = 1.0) -> void:
	Props.vc_box(st, Vector3(0.62, 0.7, 0.42) * k, Transform3D(Basis(), at), col)
	Props.vc_box(st, Vector3(0.5, 0.52, 0.48) * k, Transform3D(Basis(), at + Vector3(0, 0.02, 0.02) * k), col.lightened(0.08))
	Props.vc_box(st, Vector3(0.22, 0.3, 0.36) * k, Transform3D(Basis(), at + Vector3(-0.38, -0.05, 0) * k), col)
	Props.vc_box(st, Vector3(0.5, 0.22, 0.44) * k, Transform3D(Basis(), at + Vector3(0, -0.45, 0) * k), TRIM)


static func _cyl(st: SurfaceTool, at: Vector3, r: float, h: float, col: Color) -> void:
	# an eight-sided column out of two crossed boxes and two diagonal ones
	for i in 4:
		var b := Basis(Vector3.UP, PI * 0.25 * float(i))
		Props.vc_box(st, Vector3(r * 2.0 * 0.83, h, r * 2.0 * 0.83), Transform3D(b, at), col)


static func _label(g: Node3D, text: String, at: Vector3, yaw: float, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf") as Font
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = col
	l.outline_size = 8
	l.outline_modulate = Color("#2b2522")
	l.double_sided = false
	l.position = at
	l.rotation.y = yaw
	l.visibility_range_end = 60.0
	g.add_child(l)
	return l


static func _light(g: Node3D, at: Vector3, energy: float, rng: float) -> void:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = Color("#ffd9a8")
	o.light_energy = energy
	o.omni_range = rng
	o.shadow_enabled = false
	o.distance_fade_enabled = true
	o.distance_fade_begin = 50.0
	o.distance_fade_length = 15.0
	g.add_child(o)
