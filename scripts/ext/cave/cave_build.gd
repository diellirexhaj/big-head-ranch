class_name CaveBuild
extends RefCounted
## The Hollow Note (cave seat): a jazz bar inside a dark cave in the northern mountains, behind Hearthstone
## Terrace at the end of Holly Street.
## Outside: a rocky snow hill (CaveExt.height_offset), a dirt road with parking, a dark cave mouth with
## lanterns and a small glowing sign, a short tunnel with a wooden door at its dark end.
## Inside (built far off the map, like the walk-in shops): a cavern with stalactites, an underground pool,
## glowing crystals and mushrooms, candle-lit tables with real seats, a bar and a stage with a jazz trio.
## Cheap to draw: furniture = ONE vertex-colour mesh, rocks / stalactites / crystals = one MultiMesh each,
## 7 small lights inside and 3 outside, and the cavern is hidden unless your camera is in it.

const NAME := "The Hollow Note"
## Where the outside stands: SITE = the middle of the cave mouth on the map (y from L). The outside is built in a
## local frame (mouth at the origin, tunnel along local +z, path and road along local -z) and turned by SITE_YAW,
## so the mouth looks south, down Holly Street. World rects (PAD, ZONE, HILL_C) are in map coordinates.
const SITE := Vector3(0.0, 0.0, -404.0)
const SITE_YAW := PI
## the levelled pad in front of the cave (x -26..26, z -420..-389) and the whole claimed zone (pad + slope behind)
const PAD := Rect2(-26.0, -420.0, 52.0, 31.0)
const PAD_BLEND := 6.0
const ZONE := Rect2(-50.0, -446.0, 100.0, 64.0)
const L := 11.0                                 # ground height on the pad
const HILL_C := Vector2(0.0, -432.0)            # a rocky knoll on the mountain behind the mouth
const HILL_H := 6.0
const HILL_S := 6.0
const LANE_Z := -391.0                          # map z of the road lane / parking along the pad
const MOUTH := Vector3(0.0, L, 0.0)             # local: middle of the cave mouth, on the ground
const TUN_HW := 2.5                             # tunnel half width
const TUN_H := 4.0
const TUN_END := 10.0                           # local z of the door at the warm end
const DOOR_OUT := Vector3(0.0, L + 0.8, 8.0)    # local
const OUT_SPOT := Vector3(0.0, L + 0.25, 5.9)   # local
## the cavern, far outside the map (floor at y = 0)
const C := Vector3(-2600.0, 0.0, 2600.0)
const HX := 16.0
const HZ := 14.0
const CEIL := 9.0
const IN_SPOT := Vector3(0.0, 0.25, 10.4)       # relative to C
const DOOR_IN := Vector3(0.0, 0.8, 12.4)
const BAR_X := -11.6                            # front face of the bar counter
const BAR_FRONT := Vector3(-10.4, 0.0, 0.0)     # relative to C
const STAGE := Vector3(0.0, 0.0, -10.0)
const STAGE_H := 0.32
## [x, z] of every table (relative to C): a tight half circle in front of the stage; chairs sit around them
const TABLES := [[-3.8, -4.6], [0.0, -2.8], [3.8, -4.6], [-7.2, -3.0], [-3.0, 0.4], [3.0, 0.4], [7.2, -3.0]]
## chairs (index into seat_spots()) where a townsperson already sits; every other chair is a real seat
const GUEST_SEATS := [0, 1, 6, 7, 9, 18]
## [name, price in cents, food item in Defs.ITEMS] - each comes as a warm mug through the normal eat / drink path
const DRINKS := [["Warm apple cider", 400, "cider"], ["Hot cocoa", 300, "cocoa"], ["Root beer", 200, "root_beer"]]
const ROCK := Color("#4a4044")
const ROCK_WARM := Color("#5c4a40")
const WOOD := Color("#6b4a32")
const WOOD_DARK := Color("#3f2a1e")
const AMBER := Color("#ffb04a")
const TEAL := Color("#5fd8ea")
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"


## Local outside position -> map position.
static func world(p: Vector3) -> Vector3:
	return site_xf() * p


static func local(p: Vector3) -> Vector3:
	return site_xf().affine_inverse() * p


## --- map seat --- where the cave's own frame stands: SITE on today's map, its pad on the new map (MapPlan).
static func site_xf() -> Transform3D:
	return MapPlan.rehouse_xf("cavebar") * Transform3D(Basis(Vector3.UP, SITE_YAW), SITE)


static func T(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


## The base map's own big shapes at (x, z) (Sled Hill bump + rising edge), so the pad can cancel them.
static func base_shape(x: float, z: float) -> float:
	var sh := Vector2(x, z).distance_to(MapBuilder.SLED_HILL)
	var h := 26.0 * exp(-(sh * sh) / (2.0 * 42.0 * 42.0))
	return h + smoothstep(362.0, 448.0, maxf(absf(x), absf(z))) * 45.0


static func cavern_has(p: Vector3) -> bool:
	return absf(p.x - C.x) < HX + 2.0 and absf(p.z - C.z) < HZ + 2.0 and p.y > C.y - 4.0 and p.y < C.y + CEIL + 2.0


static func seat_spots() -> Array:
	var out: Array = []
	for t: Array in TABLES:
		var c := Vector2(float(t[0]), float(t[1]))
		for k in 3:
			var a := float(k) / 3.0 * TAU + float(t[0]) * 0.37
			var p := c + Vector2(cos(a), sin(a)) * 0.95
			var dir := c - p
			out.append([Vector3(p.x, 0.48, p.y), atan2(dir.x, dir.y)])
	return out


# ======================================================================== outside
static func build_outside(root: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = "HollowNoteMouth"
	root.add_child(n)
	n.transform = site_xf()   # --- map seat --- SITE and SITE_YAW today, the pad on the new map
	var st := Props.vc_begin()
	var zc := (MOUTH.z + TUN_END) * 0.5
	var zl := TUN_END - MOUTH.z
	var mx := MOUTH.x
	var mz := MOUTH.z
	var timber := Color("#5e3d26")
	# tunnel: plank floor, timber-lined walls, roof, the door at the warm end
	Props.vc_box(st, Vector3(TUN_HW * 2.0, 0.12, zl), T(mx, L + 0.03, zc), Color("#6b4f3a"))
	for k in 9:
		Props.vc_box(st, Vector3(TUN_HW * 2.0, 0.01, 0.05), T(mx, L + 0.095, mz + 0.6 + float(k)), Color("#4a3426"))
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.6, TUN_H + 0.4, zl), T(mx + s * (TUN_HW + 0.3), L + TUN_H * 0.5, zc), Color("#5a4636"))
		for k in 4:
			var z := mz + 1.2 + float(k) * 2.6
			Props.vc_box(st, Vector3(0.24, TUN_H, 0.24), T(mx + s * (TUN_HW - 0.12), L + TUN_H * 0.5, z), WOOD_DARK)
	for k in 4:
		Props.vc_box(st, Vector3(TUN_HW * 2.0, 0.24, 0.26), T(mx, L + TUN_H - 0.12, mz + 1.2 + float(k) * 2.6), WOOD_DARK)
	Props.vc_box(st, Vector3(TUN_HW * 2.0 + 1.2, 0.6, zl), T(mx, L + TUN_H + 0.3, zc), Color("#3a2e26"))
	Props.vc_box(st, Vector3(TUN_HW * 2.0, TUN_H, 0.3), T(mx, L + TUN_H * 0.5, TUN_END + 0.15), Color("#3a2a20"))
	Props.vc_box(st, Vector3(1.7, 2.5, 0.12), T(mx, L + 1.25, TUN_END - 0.02), WOOD)
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.14, 2.7, 0.2), T(mx + s * 0.92, L + 1.35, TUN_END - 0.05), WOOD_DARK)
	Props.vc_box(st, Vector3(2.0, 0.16, 0.2), T(mx, L + 2.68, TUN_END - 0.05), WOOD_DARK)
	# the timber door frame at the mouth: two thick posts, a lintel with a snow cap
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.5, TUN_H + 0.6, 0.5), T(mx + s * (TUN_HW + 0.15), L + (TUN_H + 0.6) * 0.5, mz - 0.15), timber)
		Props.vc_box(st, Vector3(0.62, 0.3, 0.62), T(mx + s * (TUN_HW + 0.15), L + 0.15, mz - 0.15), Color("#3a2a20"))
	Props.vc_box(st, Vector3(TUN_HW * 2.0 + 1.6, 0.55, 0.6), T(mx, L + TUN_H + 0.37, mz - 0.15), timber)
	Props.vc_box(st, Vector3(TUN_HW * 2.0 + 1.7, 0.16, 0.7), T(mx, L + TUN_H + 0.72, mz - 0.15), Color("#f4f8fb"))
	# the sign standing on the lintel: dark wood board, gold trim, snow on top
	Props.vc_box(st, Vector3(5.6, 1.25, 0.16), T(mx, L + TUN_H + 1.45, mz - 0.5), Color("#3b2618"))
	Props.vc_box(st, Vector3(5.8, 0.1, 0.22), T(mx, L + TUN_H + 2.1, mz - 0.5), Color("#c9a24a"))
	Props.vc_box(st, Vector3(5.8, 0.1, 0.22), T(mx, L + TUN_H + 0.8, mz - 0.5), Color("#c9a24a"))
	Props.vc_box(st, Vector3(5.8, 0.1, 0.3), T(mx, L + TUN_H + 2.2, mz - 0.5), Color("#f4f8fb"))
	# a trodden path from the road to the mouth, lantern posts along it
	Props.vc_box(st, Vector3(2.8, 0.04, 9.4), T(mx, L + 0.02, mz - 4.8), Color("#9a8c80"))
	for k in 2:
		for s: float in [-1.0, 1.0]:
			var pz := mz - 3.0 - float(k) * 3.8
			Props.vc_box(st, Vector3(0.14, 1.7, 0.14), T(mx + s * 2.1, L + 0.85, pz), WOOD_DARK)
			Props.vc_box(st, Vector3(0.4, 0.08, 0.08), T(mx + s * 1.95, L + 1.68, pz), WOOD_DARK)
			Props.vc_box(st, Vector3(0.3, 0.06, 0.3), T(mx + s * 1.8, L + 1.66, pz), Color("#2b2b2b"))
	# A-board with chalk by the door (right), two barrels (left)
	var ab := Vector3(mx + 3.3, L, mz - 2.2)
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.9, 1.15, 0.06), Transform3D(Basis(Vector3.RIGHT, 0.2 * s), ab + Vector3(0, 0.56, -0.12 * s)), Color("#1f2925"))
	Props.vc_box(st, Vector3(1.0, 0.06, 0.1), T(ab.x, L + 1.12, ab.z), WOOD)
	Props.vc_commit(st, n, 0.0, 260.0)
	var bar_m := CylinderMesh.new()
	bar_m.top_radius = 0.4
	bar_m.bottom_radius = 0.4
	bar_m.height = 0.95
	bar_m.radial_segments = 12
	var band := CylinderMesh.new()
	band.top_radius = 0.42
	band.bottom_radius = 0.42
	band.height = 0.07
	band.radial_segments = 12
	for bp: Vector3 in [Vector3(mx - 3.2, L, mz - 1.9), Vector3(mx - 4.0, L, mz - 0.9)]:
		_mesh(n, bar_m, bp + Vector3(0, 0.48, 0), Toon.mat(Color("#8a5a36"), 1.0), 160.0)
		for y: float in [0.18, 0.78]:
			_mesh(n, band, bp + Vector3(0, y, 0), Toon.mat(Color("#3a3a3a"), 0.0), 120.0)
	var chalk := _label(n, "LIVE JAZZ\ntonight\n~ warm cider ~", ab + Vector3(0, 0.62, -0.26), PI, 26, Color("#efe9dc"), 60.0)
	chalk.rotation.x = -0.2
	# glowing bits: path lanterns, frame lanterns, the warm door at the end, the big gold note on the sign
	var glow := Toon.mat(AMBER, 0.0, 2.6)
	var lan: Array[Transform3D] = []
	for k in 2:
		for s: float in [-1.0, 1.0]:
			lan.append(T(mx + s * 1.8, L + 1.42, mz - 3.0 - float(k) * 3.8))
	for s: float in [-1.0, 1.0]:
		lan.append(T(mx + s * (TUN_HW + 0.55), L + 2.6, mz - 0.55))
	lan.append(T(mx - TUN_HW + 0.3, L + 2.6, mz + 5.0))
	lan.append(T(mx + TUN_HW - 0.3, L + 2.6, mz + 9.0))
	_multi(n, _box_mesh(Vector3(0.24, 0.36, 0.24)), lan, glow, 260.0, false)
	_mesh(n, _box_mesh(Vector3(1.5, 0.06, 0.05)), Vector3(mx, L + 0.05, TUN_END - 0.1), glow, 120.0)
	_mesh(n, _box_mesh(Vector3(0.36, 0.5, 0.05)), Vector3(mx, L + 1.75, TUN_END - 0.1), glow, 120.0)
	var gold := Toon.mat(Color("#ffc94d"), 0.0, 2.2)
	var head := SphereMesh.new()
	head.radius = 0.3
	head.height = 0.6
	var nb := Vector3(mx + 2.0, L + TUN_H + 2.75, mz - 0.6)
	_mesh(n, head, nb, gold, 260.0).scale = Vector3(1.25, 0.85, 0.5)
	_mesh(n, _box_mesh(Vector3(0.1, 1.3, 0.1)), nb + Vector3(0.33, 0.62, 0), gold, 260.0)
	var flag := _mesh(n, _box_mesh(Vector3(0.12, 0.6, 0.1)), nb + Vector3(0.52, 1.05, 0), gold, 260.0)
	flag.rotation.z = 0.9
	_label(n, NAME, Vector3(mx - 0.25, L + TUN_H + 1.5, mz - 0.6), PI, 58, Color("#ffd27a"), 300.0)
	_label(n, "live jazz  ~  warm drinks", Vector3(mx - 0.25, L + TUN_H + 1.05, mz - 0.6), PI, 26, Color("#f3e6c8"), 120.0)
	_label(n, "E: go down", Vector3(mx, L + 2.2, TUN_END - 0.12), PI, 22, Color("#ffcf6a"), 30.0)
	# warm light pouring out of the mouth onto the snow (always), lanterns at night
	glow_pool(n, Vector3(mx, L + 0.06, mz - 2.0), 3.6, Color(1.0, 0.62, 0.25, 0.55))
	_mesh(n, _box_mesh(Vector3(1.8, 0.04, 1.0)), Vector3(mx, L + 0.1, mz + 0.5), Toon.mat(Color("#7a3a2a"), 0.0), 120.0)
	glow_pool(n, Vector3(mx, L + 0.13, mz + 0.5), 1.6, Color(1.0, 0.62, 0.25, 0.6))
	for k in 2:
		for s: float in [-1.0, 1.0]:
			glow_pool(n, Vector3(mx + s * 1.8, L + 0.07, mz - 3.0 - float(k) * 3.8), 1.3, Color(1.0, 0.65, 0.3, 0.4))
	var ml := OmniLight3D.new()
	ml.light_color = Color("#ffa850")
	ml.light_energy = 1.8
	ml.omni_range = 9.0
	ml.distance_fade_enabled = true
	ml.distance_fade_begin = 40.0
	ml.distance_fade_length = 10.0
	ml.position = Vector3(mx, L + 2.6, mz + 1.2)
	n.add_child(ml)
	for s: float in [-1.0, 1.0]:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffb85c")
		l.light_energy = 1.4
		l.omni_range = 8.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 40.0
		l.distance_fade_length = 10.0
		l.position = Vector3(mx + s * 1.8, L + 1.9, mz - 4.9)
		l.add_to_group("night_light")
		l.visible = false
		n.add_child(l)
	var tl := OmniLight3D.new()
	tl.light_color = Color("#ff9a3c")
	tl.light_energy = 1.2
	tl.omni_range = 6.0
	tl.distance_fade_enabled = true
	tl.distance_fade_begin = 40.0
	tl.distance_fade_length = 10.0
	tl.position = Vector3(mx, L + 2.6, TUN_END - 2.5)
	n.add_child(tl)
	# icicles along the lintel
	var ice := CylinderMesh.new()
	ice.top_radius = 0.07
	ice.bottom_radius = 0.0
	ice.height = 1.0
	ice.radial_segments = 5
	ice.rings = 1
	var ic: Array[Transform3D] = []
	var irng := RandomNumberGenerator.new()
	irng.seed = 41909
	var ix := -TUN_HW - 0.8
	while ix < TUN_HW + 0.8:
		var ln := irng.randf_range(0.18, 0.6)
		ic.append(Transform3D(Basis().scaled(Vector3(1, ln, 1)), Vector3(mx + ix, L + TUN_H + 0.1 - ln * 0.5, mz - 0.42)))
		ix += irng.randf_range(0.18, 0.34)
	ix = -2.8
	while ix < 2.8:
		var ln2 := irng.randf_range(0.12, 0.38)
		ic.append(Transform3D(Basis().scaled(Vector3(0.8, ln2, 0.8)), Vector3(mx + ix, L + TUN_H + 2.25 - ln2 * 0.5 + 0.0, mz - 0.66)))
		ix += irng.randf_range(0.22, 0.4)
	_multi(n, ice, ic, Toon.mat(Color("#d4f0fb"), 0.0, 0.35), 120.0, false)
	# rocks in three grey-brown tones with snow caps: the outcrop round the tunnel + boulders on the hill
	var rng := RandomNumberGenerator.new()
	rng.seed = 41907
	var tones: Array = [[], [], []]
	for k in 5:
		var z := mz + 0.8 + float(k) * 2.4
		for s: float in [-1.0, 1.0]:
			(tones[rng.randi() % 3] as Array).append(_rock_xf(rng, Vector3(mx + s * (TUN_HW + 3.4), L + 1.6, z), 2.4, 1.3))
			(tones[rng.randi() % 3] as Array).append(_rock_xf(rng, Vector3(mx + s * (TUN_HW + 2.8), L + 4.6, z), 2.0, 1.0))
		(tones[rng.randi() % 3] as Array).append(_rock_xf(rng, Vector3(mx + rng.randf_range(-1.0, 1.0), L + TUN_H + 2.8, z + 1.2), 2.8, 0.75))
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(8.0, 24.0)
		var px := HILL_C.x + cos(a) * r
		var pz := HILL_C.y + sin(a) * r
		var lp := local(Vector3(px, 0.0, pz))
		if lp.z < TUN_END + 3.0 or absf(px) > 46.0:
			continue
		var wp := world(lp)   # --- map seat --- the ground under the rock, in the cave's own frame on either map
		lp.y = local(Vector3(wp.x, MapBuilder.height(wp.x, wp.z), wp.z)).y + 0.3
		(tones[rng.randi() % 3] as Array).append(_rock_xf(rng, lp, rng.randf_range(1.2, 2.6), 0.75))
	var cols: Array[Color] = [Color("#7a7064"), Color("#655d55"), Color("#8c8274")]
	for i in 3:
		var arr: Array[Transform3D] = []
		arr.assign(tones[i])
		_multi(n, _rock_mesh(), arr, Toon.mat(cols[i], 1.0), 320.0)
	# solid: the outcrop is three boxes around the tunnel
	var body := StaticBody3D.new()
	body.name = "HollowNoteRock"
	body.collision_mask = 0
	n.add_child(body)
	for s: float in [-1.0, 1.0]:
		_shape(body, Vector3(3.6, 6.0, zl + 1.0), T(MOUTH.x + s * (TUN_HW + 1.8), L + 3.0, zc))
	_shape(body, Vector3(TUN_HW * 2.0 + 1.0, 1.4, zl), T(MOUTH.x, L + TUN_H + 0.7, zc))
	_shape(body, Vector3(TUN_HW * 2.0, TUN_H, 0.6), T(MOUTH.x, L + TUN_H * 0.5, TUN_END + 0.3))
	# faint jazz drifting out of the dark end of the tunnel
	var music := Node3D.new()
	music.name = "HollowNoteMusic"
	music.position = Vector3(MOUTH.x, L + 1.5, TUN_END - 1.0)
	n.add_child(music)
	SoundDirector.loop(music, "jazz", true, -6.0)
	Interactable.make(n, world(DOOR_OUT), 2.4,
		func(p: Node) -> String: return "" if p.get("state") != "walk" else "E: Go down into %s" % NAME,
		func(p: Node) -> void: go_in(p as Node3D), "HollowNoteDoor")
	return n


# ======================================================================== in / out
## Through the door at the end of the tunnel, down into the cavern (the local player moves themself).
static func go_in(p: Node3D) -> void:
	if p == null:
		return
	p.global_position = C + IN_SPOT
	p.set("velocity", Vector3.ZERO)
	p.rotation.y = 0.0
	if p.get("_facing") != null:
		p.set("_facing", 0.0)
	SoundDirector.at("mug_clink", C + IN_SPOT, -4.0, 0.7)


static func go_out(p: Node3D) -> void:
	if p == null:
		return
	p.global_position = world(OUT_SPOT)
	p.set("velocity", Vector3.ZERO)
	var yaw := site_xf().basis.get_euler().y   # --- map seat --- SITE_YAW, turned with the pad on the new map
	p.rotation.y = yaw
	if p.get("_facing") != null:
		p.set("_facing", yaw)


# ======================================================================== small helpers
static var _pool_mats: Dictionary = {}


## A soft round pool of light lying on a surface (candle on a table, lamp on the snow): additive, unshaded.
static func glow_pool(parent: Node3D, pos: Vector3, r: float, col: Color) -> MeshInstance3D:
	var key := col.to_html()
	if not _pool_mats.has(key):
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = gt
		m.albedo_color = col
		m.disable_receive_shadows = true
		_pool_mats[key] = m
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 2.0, r * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _pool_mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	Props.set_vis_range(mi, 120.0)
	return mi
static func _box_mesh(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm


static func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, vis: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if vis > 0.0:
		Props.set_vis_range(mi, vis)
	return mi


static func _label(parent: Node3D, text: String, pos: Vector3, yaw: float, size: int, col: Color, vis: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.outline_size = 0
	l.modulate = col
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	if ResourceLoader.exists(FONT):
		l.font = load(FONT)
	if vis > 0.0:
		l.visibility_range_end = vis * Settings.view_scale()
	parent.add_child(l)
	return l


static func _rock_mesh() -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 7
	sm.rings = 4
	return sm


static func _rock_xf(rng: RandomNumberGenerator, at: Vector3, size: float, flat: float) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
	b = b.scaled(Vector3(size * rng.randf_range(0.85, 1.2), size * flat * rng.randf_range(0.8, 1.1), size * rng.randf_range(0.85, 1.2)))
	return Transform3D(b, at)


static func _multi(parent: Node3D, mesh: Mesh, xs: Array[Transform3D], mat: Material, vis: float = 0.0, shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis > 0.0:
		mmi.visibility_range_end = vis * Settings.view_scale()
	parent.add_child(mmi)
	return mmi


static func _shape(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)
