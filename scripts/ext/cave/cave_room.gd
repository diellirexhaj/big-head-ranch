class_name CaveRoom
extends Node3D
## The Hollow Note, inside: the cavern far off the map, plus the one manager node of the place.
## While your camera is in the cavern it is dim and cosy (no sun, no snowfall, no fog, soft blue fill,
## amber candles and stage light); everywhere else the whole cavern is hidden and does nothing.

const B := preload("res://scripts/ext/cave/cave_build.gd")

var world: Node3D
var cavern: Node3D
var board: Label3D
var _inside := false
var _snow_was := true
var _check_t := 0.0


static func create(root: Node3D) -> CaveRoom:
	var r := CaveRoom.new()
	r.name = "HollowNoteRoom"
	r.world = root
	root.add_child(r)
	r._build()
	return r


func _ready() -> void:
	process_priority = 100   # after the world's own day / night update, so the cave look wins inside
	Game.ext_changed.connect(_on_ext)


func _on_ext(seat: String) -> void:
	if seat == "cave":
		_refresh_board()


func _refresh_board() -> void:
	if board:
		board.text = "Tonight at %s\nThe Lantern Trio\n\nwarm mugs poured: %d" % [B.NAME, CaveExt.served]


func _process(delta: float) -> void:
	_check_t -= delta
	var cam := get_viewport().get_camera_3d()
	var inside := cam != null and B.cavern_has(cam.global_position)
	if inside != _inside:
		_inside = inside
		cavern.visible = inside
		var snow: Node3D = world.get("_snowfall") as Node3D if world else null
		var env: WorldEnvironment = world.get("env") as WorldEnvironment if world else null
		if inside:
			if snow:
				_snow_was = snow.visible
				snow.visible = false
			if env:
				env.environment.fog_enabled = false
		else:
			if snow:
				snow.visible = _snow_was
			if env:
				env.environment.fog_enabled = true
	if not _inside:
		return
	# the world sets sun + sky light every frame; inside the cave we overrule it (runs after the world)
	var sun: DirectionalLight3D = world.get("sun") as DirectionalLight3D
	if sun:
		sun.light_energy = 0.0
	var e: Environment = (world.get("env") as WorldEnvironment).environment
	e.ambient_light_energy = 0.36
	e.ambient_light_color = Color(0.62, 0.50, 0.50)
	e.ambient_light_sky_contribution = 0.0
	e.tonemap_exposure = 1.15
	e.glow_hdr_threshold = 0.9
	e.glow_intensity = 0.55


# ======================================================================== building
func _build() -> void:
	cavern = Node3D.new()
	cavern.name = "Cavern"
	cavern.position = B.C
	cavern.visible = false
	add_child(cavern)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41911
	var st := Props.vc_begin()
	var hx := B.HX
	var hz := B.HZ
	# shell: floor, ceiling and plain back walls behind the rocks (so no sky ever shows)
	Props.vc_box(st, Vector3(hx * 2.0 + 4.0, 0.4, hz * 2.0 + 4.0), B.T(0, -0.2, 0), Color("#241d1c"))
	Props.vc_box(st, Vector3(hx * 2.0 + 4.0, 0.6, hz * 2.0 + 4.0), B.T(0, B.CEIL + 0.3, 0), Color("#2a2224"))
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.6, B.CEIL, hz * 2.0 + 4.0), B.T(s * (hx + 1.8), B.CEIL * 0.5, 0), Color("#22242f"))
		Props.vc_box(st, Vector3(hx * 2.0 + 4.0, B.CEIL, 0.6), B.T(0, B.CEIL * 0.5, s * (hz + 1.8)), Color("#22242f"))
	# a worn rug path from the stairs to the tables
	Props.vc_box(st, Vector3(2.4, 0.02, 7.0), B.T(0, 0.01, 8.0), Color("#5a2e2a"))
	# entrance stairs going up into the dark at the back (south) wall
	for k in 5:
		Props.vc_box(st, Vector3(3.2, 0.25 * float(k + 1), 0.6), B.T(0, 0.125 * float(k + 1), hz - 0.3 + float(k) * 0.6), Color("#3a3640"))
	Props.vc_box(st, Vector3(3.6, 3.4, 0.3), B.T(0, 1.7, hz + 2.6), Color("#0d0e12"))
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.24, 3.2, 0.24), B.T(s * 1.75, 1.6, hz - 0.4), B.WOOD_DARK)
	Props.vc_box(st, Vector3(3.8, 0.26, 0.3), B.T(0, 3.2, hz - 0.4), B.WOOD_DARK)
	_stage(st)
	_bar(st)
	_tables(st)
	_cosy(st)
	Props.vc_commit(st, cavern, 0.0)
	_string_lights()
	_rocks(rng)
	_pool_and_glow(rng)
	_lights()
	_people()
	_sound()
	# solid walls, floor, stage, bar
	var body := StaticBody3D.new()
	body.name = "CavernSolid"
	body.collision_mask = 0
	body.set_meta("surface", "concrete")
	cavern.add_child(body)
	B._shape(body, Vector3(hx * 2.0 + 4.0, 0.4, hz * 2.0 + 4.0), B.T(0, -0.2, 0))
	for s: float in [-1.0, 1.0]:
		B._shape(body, Vector3(1.0, B.CEIL, hz * 2.0 + 4.0), B.T(s * (hx - 0.2), B.CEIL * 0.5, 0))
		B._shape(body, Vector3(hx * 2.0 + 4.0, B.CEIL, 1.0), B.T(0, B.CEIL * 0.5, s * (hz - 0.2) + (1.4 if s > 0.0 else 0.0)))
	B._shape(body, Vector3(9.0, B.STAGE_H, 4.6), B.T(B.STAGE.x, B.STAGE_H * 0.5, B.STAGE.z - 0.6))
	B._shape(body, Vector3(1.0, 1.1, 9.0), B.T(B.BAR_X - 0.5, 0.55, 0))
	B._shape(body, Vector3(7.6, 1.0, 7.6), B.T(11.0, 0.5, -8.5))   # the pool (keeps people out of the water)
	# doors
	Interactable.make(cavern, B.C + B.DOOR_IN, 2.2,
		func(p: Node) -> String: return "" if p.get("state") != "walk" else "E: Climb back up to the snow",
		func(p: Node) -> void: B.go_out(p as Node3D), "HollowNoteExit")
	# the bar: one spot at the counter opens the chalkboard drinks menu
	Interactable.make(cavern, B.C + B.BAR_FRONT + Vector3(0, 0.9, 0), 2.6,
		func(p: Node) -> String:
			if p.get("state") != "walk":
				return ""
			if str(p.get("carrying")) != "":
				return "Hands full - finish your drink first"
			return "E: Order a warm drink from Coal",
		func(p: Node) -> void:
			if str(p.get("carrying")) == "":
				CaveMenu.open(get_tree()), "HollowNoteBar")
	for bz: float in [3.5, 8.0]:
		for dz: float in [-0.6, 0.6]:
			CitySeat.add(cavern, Vector3(13.0, 0.5, bz + dz), -PI * 0.5)
	var spots: Array = B.seat_spots()
	for k in spots.size():
		if not k in B.GUEST_SEATS:
			CitySeat.add(cavern, (spots[k] as Array)[0], (spots[k] as Array)[1])
	_refresh_board()


## Stage at the north wall: wooden platform, velvet curtain, upright piano, the trio's stools.
func _stage(st: SurfaceTool) -> void:
	var s := B.STAGE
	Props.vc_box(st, Vector3(9.0, B.STAGE_H, 4.6), B.T(s.x, B.STAGE_H * 0.5, s.z - 0.6), Color("#7a5234"))
	Props.vc_box(st, Vector3(9.2, 0.08, 0.16), B.T(s.x, B.STAGE_H, s.z + 1.68), Color("#c9a24a"))
	for k in 9:
		Props.vc_box(st, Vector3(0.04, 0.02, 4.5), B.T(s.x - 4.0 + float(k), B.STAGE_H + 0.005, s.z - 0.6), Color("#5e3f28"))
	# curtain: deep red folds
	for k in 12:
		var x := s.x - 4.6 + float(k) * 0.84
		Props.vc_box(st, Vector3(0.9, 5.2, 0.25), B.T(x, B.STAGE_H + 2.6, s.z - 2.45 + 0.12 * float(k % 2)), Color("#6e1f26") if k % 2 == 0 else Color("#5a1820"))
	Props.vc_box(st, Vector3(10.4, 0.5, 0.5), B.T(s.x, B.STAGE_H + 5.3, s.z - 2.3), Color("#c9a24a"))
	Props.vc_box(st, Vector3(10.4, 5.4, 0.2), B.T(s.x, B.STAGE_H + 2.6, s.z - 2.75), Color("#3a1216"))
	# upright piano (stage left), keys toward the audience side
	var px := s.x - 2.9
	var pz := s.z - 1.2
	Props.vc_box(st, Vector3(1.55, 1.25, 0.6), B.T(px, B.STAGE_H + 0.63, pz - 0.3), Color("#2a1a14"))
	Props.vc_box(st, Vector3(1.6, 0.06, 0.66), B.T(px, B.STAGE_H + 1.28, pz - 0.3), Color("#3b2418"))
	Props.vc_box(st, Vector3(1.45, 0.05, 0.24), B.T(px, B.STAGE_H + 0.74, pz + 0.1), Color("#f3ecd8"))
	for k in 10:
		Props.vc_box(st, Vector3(0.05, 0.05, 0.13), B.T(px - 0.62 + float(k) * 0.14, B.STAGE_H + 0.78, pz + 0.05), Color("#141414"))
	Props.vc_box(st, Vector3(1.45, 0.08, 0.3), B.T(px, B.STAGE_H + 0.68, pz + 0.12), Color("#2a1a14"))
	Props.vc_box(st, Vector3(0.9, 0.08, 0.4), B.T(px, B.STAGE_H + 0.46, pz + 0.75), Color("#3b2418"))
	for a: float in [-0.35, 0.35]:
		Props.vc_box(st, Vector3(0.06, 0.42, 0.06), B.T(px + a, B.STAGE_H + 0.21, pz + 0.75), Color("#3b2418"))
	# sheet music
	Props.vc_box(st, Vector3(0.4, 0.28, 0.02), B.T(px, B.STAGE_H + 1.0, pz + 0.01), Color("#f3ecd8"))
	# bass player's stool + a little round rug for the sax
	Props.vc_box(st, Vector3(0.36, 0.7, 0.36), B.T(s.x + 0.6, B.STAGE_H + 0.35, s.z - 1.5), Color("#3b2418"))
	Props.vc_box(st, Vector3(1.6, 0.02, 1.4), B.T(s.x + 2.8, B.STAGE_H + 0.01, s.z - 0.4), Color("#2f4f6b"))


## Bar counter along the west wall, back shelf with bottles, a chalkboard with tonight's line-up.
func _bar(st: SurfaceTool) -> void:
	var x := B.BAR_X
	Props.vc_box(st, Vector3(0.9, 1.05, 9.0), B.T(x - 0.45, 0.525, 0), Color("#5a3a26"))
	Props.vc_box(st, Vector3(1.15, 0.08, 9.3), B.T(x - 0.5, 1.09, 0), Color("#8a5a36"))
	Props.vc_box(st, Vector3(0.08, 0.08, 9.0), B.T(x + 0.08, 0.2, 0), Color("#c9a24a"))   # foot rail
	for k in 6:
		Props.vc_box(st, Vector3(0.05, 0.9, 0.04), B.T(x + 0.01, 0.5, -4.0 + float(k) * 1.6), Color("#3f2a1e"))
	# back shelf
	Props.vc_box(st, Vector3(0.5, 2.6, 7.0), B.T(x - 3.1, 1.3, 0), Color("#3f2a1e"))
	for y: float in [1.2, 1.75, 2.3]:
		Props.vc_box(st, Vector3(0.5, 0.05, 7.0), B.T(x - 2.85, y, 0), Color("#6b4a32"))
	var cols: Array[Color] = [Color("#2f6b4a"), Color("#8a3b2a"), Color("#c9a24a"), Color("#3b4a8a"), Color("#6e2a4a")]
	for y: float in [1.2, 1.75, 2.3]:
		for k in 14:
			var c := cols[(k * 3 + int(y * 4.0)) % cols.size()]
			Props.vc_box(st, Vector3(0.12, 0.3, 0.12), B.T(x - 2.85, y + 0.17, -3.2 + float(k) * 0.48), c)
	# three mugs and a cider barrel on the counter
	for k in 3:
		Props.vc_box(st, Vector3(0.12, 0.14, 0.12), B.T(x - 0.4, 1.2, -2.4 + float(k) * 2.4), Color("#e8dcc4"))
	Props.vc_box(st, Vector3(0.7, 0.8, 0.7), B.T(x - 1.6, 0.4, 3.6), Color("#7a5234"))
	# bar stools in front
	for k in 5:
		var z := -3.6 + float(k) * 1.8
		Props.vc_box(st, Vector3(0.42, 0.06, 0.42), B.T(x + 0.75, 0.74, z), Color("#6e1f26"))
		Props.vc_box(st, Vector3(0.08, 0.72, 0.08), B.T(x + 0.75, 0.36, z), Color("#2b2b2b"))


func _tables(st: SurfaceTool) -> void:
	for t: Array in B.TABLES:
		var x := float(t[0])
		var z := float(t[1])
		Props.vc_box(st, Vector3(0.9, 0.05, 0.9), B.T(x, 0.74, z), Color("#6b4a32"))
		Props.vc_box(st, Vector3(0.1, 0.72, 0.1), B.T(x, 0.36, z), Color("#2b211b"))
		Props.vc_box(st, Vector3(0.5, 0.04, 0.5), B.T(x, 0.02, z), Color("#2b211b"))
		Props.vc_box(st, Vector3(0.8, 0.012, 0.8), B.T(x, 0.77, z), Color("#e8dcc4"))   # little cloth
		Props.vc_box(st, Vector3(0.07, 0.12, 0.07), B.T(x, 0.84, z), Color("#f3ecd8"))   # candle
	for row: Array in B.seat_spots():
		var p: Vector3 = row[0]
		var yaw: float = row[1]
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.z))
		Props.vc_box(st, Vector3(0.46, 0.06, 0.46), xf * B.T(0, 0.45, 0), Color("#7a5234"))
		Props.vc_box(st, Vector3(0.46, 0.5, 0.06), xf * B.T(0, 0.72, -0.22), Color("#5a3a26"))
		for a: Vector2 in [Vector2(-0.19, -0.19), Vector2(0.19, -0.19), Vector2(-0.19, 0.19), Vector2(0.19, 0.19)]:
			Props.vc_box(st, Vector3(0.05, 0.44, 0.05), xf * B.T(a.x, 0.22, a.y), Color("#3f2a1e"))


func _rocks(rng: RandomNumberGenerator) -> void:
	var hx := B.HX
	var hz := B.HZ
	var xs: Array[Transform3D] = []
	var warm: Array[Transform3D] = []
	# walls: two rows of lumpy boulders all the way round (gap for the stairs)
	var pts: Array[Vector3] = []
	var step := 2.6
	var x := -hx
	while x <= hx:
		pts.append(Vector3(x, 0, -hz))
		if absf(x) > 2.4:
			pts.append(Vector3(x, 0, hz))
		x += step
	var z := -hz + step
	while z < hz:
		pts.append(Vector3(-hx, 0, z))
		pts.append(Vector3(hx, 0, z))
		z += step
	for p: Vector3 in pts:
		var into := Vector3(-signf(p.x) if absf(p.x) >= hx - 0.1 else 0.0, 0, -signf(p.z) if absf(p.z) >= hz - 0.1 else 0.0)
		var base := p - into * 0.6
		(warm if rng.randf() < 0.35 else xs).append(B._rock_xf(rng, base + Vector3(0, 1.4, 0), rng.randf_range(1.9, 2.6), 1.1))
		xs.append(B._rock_xf(rng, base - into * 0.4 + Vector3(0, 4.6, 0), rng.randf_range(2.0, 2.8), 1.0))
		xs.append(B._rock_xf(rng, base - into * 0.8 + Vector3(0, 7.6, 0), rng.randf_range(2.2, 3.0), 0.8))
	# ceiling lumps
	for k in 22:
		xs.append(B._rock_xf(rng, Vector3(rng.randf_range(-hx, hx), B.CEIL + 0.2, rng.randf_range(-hz, hz)), rng.randf_range(2.0, 3.6), 0.45))
	B._multi(cavern, B._rock_mesh(), xs, Toon.mat(B.ROCK, 0.0))
	B._multi(cavern, B._rock_mesh(), warm, Toon.mat(B.ROCK_WARM, 0.0))
	# stalactites from the ceiling, a few stalagmites along the walls
	var cone := CylinderMesh.new()
	cone.top_radius = 0.32
	cone.bottom_radius = 0.0
	cone.height = 1.0
	cone.radial_segments = 6
	cone.rings = 1
	var down: Array[Transform3D] = []
	for k in 46:
		var px := rng.randf_range(-hx + 1.0, hx - 1.0)
		var pz := rng.randf_range(-hz + 1.0, hz - 1.0)
		var ln := rng.randf_range(0.8, 2.6)
		if absf(px) < 6.0 and pz > -13.0 and pz < -6.0:
			ln *= 0.5   # keep the stage view clear
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(0.7, 1.3), ln, rng.randf_range(0.7, 1.3)))
		down.append(Transform3D(b, Vector3(px, B.CEIL - 0.2 - ln * 0.5, pz)))
	var cone_up := CylinderMesh.new()
	cone_up.top_radius = 0.0
	cone_up.bottom_radius = 0.38
	cone_up.height = 1.0
	cone_up.radial_segments = 6
	cone_up.rings = 1
	var up: Array[Transform3D] = []
	for k in 16:
		var side := rng.randi() % 3
		var px := rng.randf_range(-hx + 1.5, hx - 1.5)
		var pz := -hz + 1.6
		if side == 1:
			px = hx - 1.6
			pz = rng.randf_range(-hz + 2.0, hz - 2.0)
		elif side == 2:
			px = -hx + 1.4
			pz = rng.randf_range(5.5, hz - 2.0)
		if absf(px) < 5.5 and pz < -8.0:
			continue
		var ln := rng.randf_range(0.6, 1.8)
		up.append(Transform3D(Basis().scaled(Vector3(1.0, ln, 1.0)), Vector3(px, ln * 0.5, pz)))
	B._multi(cavern, cone, down, Toon.mat(Color("#4c5368"), 0.0), 0.0, false)
	B._multi(cavern, cone_up, up, Toon.mat(Color("#4c5368"), 0.0), 0.0, false)


## Underground pool in the north-east corner, glowing crystals and mushrooms, candle flames.
func _pool_and_glow(rng: RandomNumberGenerator) -> void:
	var pc := Vector3(11.0, 0.0, -8.5)
	var disc := CylinderMesh.new()
	disc.top_radius = 3.5
	disc.bottom_radius = 3.5
	disc.height = 0.04
	disc.radial_segments = 20
	B._mesh(cavern, disc, pc + Vector3(0, 0.04, 0), Toon.mat(Color("#1f6f9a"), 0.0, 0.9))
	var rim: Array[Transform3D] = []
	for k in 14:
		var a := float(k) / 14.0 * TAU
		rim.append(B._rock_xf(rng, pc + Vector3(cos(a) * 3.7, 0.15, sin(a) * 3.7), rng.randf_range(0.5, 0.8), 0.6))
	B._multi(cavern, B._rock_mesh(), rim, Toon.mat(Color("#55607a"), 0.0), 0.0, false)
	# crystals: clusters by the pool, by the stairs and on the east wall
	var cry := CylinderMesh.new()
	cry.top_radius = 0.0
	cry.bottom_radius = 0.16
	cry.height = 1.0
	cry.radial_segments = 5
	cry.rings = 1
	var cx: Array[Transform3D] = []
	for c: Vector3 in [pc + Vector3(3.4, 0, 2.4), pc + Vector3(1.0, 0, -3.4), Vector3(-14.0, 0, 11.8), Vector3(14.0, 0, 11.8)]:
		for k in 6:
			var ln := rng.randf_range(0.5, 1.4)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			b = b.scaled(Vector3(1.0, ln, 1.0))
			cx.append(Transform3D(b, c + Vector3(rng.randf_range(-0.5, 0.5), ln * 0.45, rng.randf_range(-0.5, 0.5))))
	B._multi(cavern, cry, cx, Toon.mat(B.TEAL, 0.0, 0.9), 0.0, false)
	# mushrooms: pale stems, warm glowing caps
	var stem := CylinderMesh.new()
	stem.top_radius = 0.05
	stem.bottom_radius = 0.07
	stem.height = 1.0
	stem.radial_segments = 6
	stem.rings = 1
	var cap := SphereMesh.new()
	cap.radius = 1.0
	cap.height = 1.0
	cap.is_hemisphere = true
	cap.radial_segments = 10
	cap.rings = 3
	var stems: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	for c: Vector3 in [Vector3(-14.0, 0, -6.2), Vector3(-9.0, 0, 12.4), Vector3(8.5, 0, 12.6), Vector3(-14.0, 0, 7.5)]:
		for k in 5:
			var h := rng.randf_range(0.25, 0.7)
			var r := rng.randf_range(0.14, 0.3)
			var p := c + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
			stems.append(Transform3D(Basis().scaled(Vector3(1, h, 1)), p + Vector3(0, h * 0.5, 0)))
			caps.append(Transform3D(Basis().scaled(Vector3(r, r * 0.8, r)), p + Vector3(0, h, 0)))
	B._multi(cavern, stem, stems, Toon.mat(Color("#e8dcc4"), 0.0, 0.4), 0.0, false)
	B._multi(cavern, cap, caps, Toon.mat(Color("#ffa040"), 0.0, 2.0), 0.0, false)
	# candle flames on every table + two on the bar
	var flame := SphereMesh.new()
	flame.radius = 0.035
	flame.height = 0.1
	flame.radial_segments = 6
	flame.rings = 3
	var fl: Array[Transform3D] = []
	for t: Array in B.TABLES:
		fl.append(B.T(float(t[0]), 0.94, float(t[1])))
		B.glow_pool(cavern, Vector3(float(t[0]), 0.79, float(t[1])), 0.7, Color(1.0, 0.6, 0.22, 0.75))
		B.glow_pool(cavern, Vector3(float(t[0]), 0.03, float(t[1])), 2.0, Color(1.0, 0.55, 0.2, 0.32))
	for bz: float in [3.5, 8.0]:
		B._mesh(cavern, B._box_mesh(Vector3(0.24, 0.34, 0.24)), Vector3(13.45, 2.2, bz), Toon.mat(B.AMBER, 0.0, 2.6))
		B.glow_pool(cavern, Vector3(11.8, 0.04, bz), 1.8, Color(1.0, 0.55, 0.2, 0.3))
		fl.append(B.T(11.6, 0.94, bz))
		B.glow_pool(cavern, Vector3(11.6, 0.79, bz), 0.7, Color(1.0, 0.6, 0.22, 0.75))
	for bp: Vector3 in BARRELS:
		fl.append(B.T(bp.x, 1.22, bp.z))
		B.glow_pool(cavern, Vector3(bp.x, 1.09, bp.z), 0.55, Color(1.0, 0.6, 0.22, 0.75))
	for z: float in [-3.6, 3.6]:
		fl.append(B.T(B.BAR_X - 0.4, 1.25, z))
	B._multi(cavern, flame, fl, Toon.mat(Color("#ffc25a"), 0.0, 4.0), 0.0, false)
	# bar lamps: three little warm shades hanging over the counter
	for z: float in [-3.0, 0.0, 3.0]:
		B._mesh(cavern, B._box_mesh(Vector3(0.3, 0.2, 0.3)), Vector3(B.BAR_X - 0.4, 2.7, z), Toon.mat(B.AMBER, 0.0, 2.4))
	for y: float in [1.16, 1.71, 2.26]:
		B._mesh(cavern, B._box_mesh(Vector3(0.06, 0.04, 6.8)), Vector3(B.BAR_X - 2.62, y, 0.0), Toon.mat(B.AMBER, 0.0, 3.0))
	B.glow_pool(cavern, Vector3(B.BAR_X - 0.5, 1.15, 0.0), 2.4, Color(1.0, 0.6, 0.22, 0.45))
	# chalkboard by the stairs: tonight's line-up + mugs poured
	B._mesh(cavern, B._box_mesh(Vector3(1.8, 1.3, 0.08)), Vector3(-4.0, 1.6, B.HZ - 0.9), Toon.mat(Color("#20262a"), 0.0))
	board = B._label(cavern, "", Vector3(-4.0, 1.62, B.HZ - 0.95), PI, 26, Color("#f3ecd8"))
	board.pixel_size = 0.0075
	B._label(cavern, B.NAME, Vector3(B.STAGE.x, B.STAGE_H + 5.3, B.STAGE.z - 2.03), 0.0, 40, Color("#3b2418"))
	B._label(cavern, "warm drinks", Vector3(B.BAR_X - 3.3, 2.95, 0.0), PI * 0.5, 44, Color("#ffcf6a"))
	for i in B.DRINKS.size():
		B._label(cavern, "%s  %s" % [B.DRINKS[i][0], Defs.money(int(B.DRINKS[i][1]))], Vector3(B.BAR_X + 0.05, 1.45, -2.4 + float(i) * 2.4), PI * 0.5, 18, Color("#f3e6c8"))


func _lights() -> void:
	# [position, colour, energy, range]
	var rows: Array = [
		[Vector3(0.0, 3.6, -9.0), Color("#ffb45a"), 1.6, 8.0],      # stage fill
		[Vector3(B.BAR_X + 0.6, 2.6, 0.0), Color("#ffa848"), 2.0, 8.0],  # bar
		[Vector3(11.0, 2.2, -8.5), Color("#4fb8ff"), 0.7, 7.0],     # pool (blue accent)
		[Vector3(-3.5, 2.4, -2.5), Color("#ffa850"), 1.6, 8.0],     # tables west
		[Vector3(3.5, 2.4, -2.5), Color("#ffa850"), 1.6, 8.0],      # tables east
		[Vector3(9.0, 2.4, 6.0), Color("#ffa850"), 1.2, 8.0],       # booths + entrance
	]
	for r: Array in rows:
		var l := OmniLight3D.new()
		l.position = r[0]
		l.light_color = r[1]
		l.light_energy = float(r[2])
		l.omni_range = float(r[3])
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 40.0
		l.distance_fade_length = 10.0
		cavern.add_child(l)
	# two warm spotlights from the ceiling onto the trio
	for sx: float in [-3.5, 3.5]:
		var sp := SpotLight3D.new()
		sp.light_color = Color("#ffc070")
		sp.light_energy = 6.0
		sp.spot_range = 16.0
		sp.spot_angle = 24.0
		sp.spot_attenuation = 0.6
		sp.shadow_enabled = false
		sp.distance_fade_enabled = true
		sp.distance_fade_begin = 40.0
		sp.distance_fade_length = 10.0
		cavern.add_child(sp)
		sp.transform = Transform3D(Basis(), Vector3(sx, 7.6, -2.0)).looking_at(B.STAGE + Vector3(sx * 0.3, 1.0, -0.8), Vector3.UP)
	B.glow_pool(cavern, B.STAGE + Vector3(0.0, B.STAGE_H + 0.02, -0.6), 4.2, Color(1.0, 0.62, 0.28, 0.35))


func _people() -> void:
	var s := B.STAGE
	CaveFolk.add(cavern, Vector3(s.x - 2.9, B.STAGE_H + 0.48, s.z - 0.45), 0.0, "piano", 7101)
	CaveFolk.add(cavern, Vector3(s.x + 0.6, B.STAGE_H, s.z - 1.0), PI, "bass", 7102)
	CaveFolk.add(cavern, Vector3(s.x + 2.8, B.STAGE_H, s.z - 0.3), PI - 0.25, "sax", 7103)
	CaveFolk.add(cavern, Vector3(B.BAR_X - 1.4, 0.0, -0.8), -PI * 0.5, "bartender", 7104)
	# guests at three of the seven tables (the others stay free for players)
	var spots: Array = B.seat_spots()
	for k: int in B.GUEST_SEATS:
		var row: Array = spots[k]
		CaveFolk.add(cavern, row[0], row[1] + PI, "guest", 7200 + k)


func _sound() -> void:
	var band := Node3D.new()
	band.name = "Band"
	band.position = B.STAGE + Vector3(0, 1.5, 0)
	cavern.add_child(band)
	SoundDirector.loop(band, "jazz", true, 3.0)
	var crowd := Node3D.new()
	crowd.name = "Crowd"
	crowd.position = Vector3(1.0, 1.0, 3.0)
	cavern.add_child(crowd)
	SoundDirector.loop(crowd, "murmur", true, -4.0)

const BARRELS := [Vector3(-8.2, 0.0, 6.6), Vector3(-5.8, 0.0, 9.6), Vector3(5.6, 0.0, 9.4), Vector3(9.0, 0.0, 5.8)]


## Rugs under the tables, two cushioned booths on the east wall, barrel standing tables, a coat rack.
func _cosy(st: SurfaceTool) -> void:
	# rugs: a border colour under a slightly smaller field
	for r: Array in [[Vector3(0.0, 0.0, -3.6), Vector2(9.6, 5.2), Color("#7a2a26"), Color("#c9a24a")],
			[Vector3(-7.0, 0.0, -2.6), Vector2(3.6, 3.6), Color("#2f5a46"), Color("#d8c08a")],
			[Vector3(7.0, 0.0, -2.6), Vector2(3.6, 3.6), Color("#8a5a2a"), Color("#3a2a20")],
			[Vector3(0.0, 0.0, 0.6), Vector2(9.0, 2.6), Color("#5a2e40"), Color("#c9a24a")]]:
		var c: Vector3 = r[0]
		var sz: Vector2 = r[1]
		Props.vc_box(st, Vector3(sz.x, 0.02, sz.y), B.T(c.x, 0.012, c.z), r[3])
		Props.vc_box(st, Vector3(sz.x - 0.3, 0.02, sz.y - 0.3), B.T(c.x, 0.02, c.z), r[2])
	# booths: high padded back against the wall, a long seat with cushions, a table in front
	for bz: float in [3.5, 8.0]:
		Props.vc_box(st, Vector3(0.5, 1.5, 2.8), B.T(13.75, 0.75, bz), Color("#5a2a2a"))
		Props.vc_box(st, Vector3(0.36, 1.2, 2.6), B.T(13.45, 0.9, bz), Color("#8a3a34"))
		Props.vc_box(st, Vector3(0.9, 0.45, 2.8), B.T(13.1, 0.225, bz), Color("#4a3020"))
		for dz: float in [-0.6, 0.6]:
			Props.vc_box(st, Vector3(0.8, 0.14, 1.1), B.T(13.0, 0.52, bz + dz), Color("#b0543f") if dz < 0.0 else Color("#c9a24a"))
		for e: float in [-1.45, 1.45]:
			Props.vc_box(st, Vector3(1.2, 1.5, 0.12), B.T(13.3, 0.75, bz + e), Color("#4a3020"))
		Props.vc_box(st, Vector3(0.8, 0.05, 1.8), B.T(11.6, 0.74, bz), Color("#6b4a32"))
		Props.vc_box(st, Vector3(0.1, 0.72, 0.1), B.T(11.6, 0.36, bz), Color("#2b211b"))
		Props.vc_box(st, Vector3(0.06, 0.12, 0.06), B.T(11.6, 0.84, bz), Color("#f3ecd8"))
	for bz: float in [3.5, 8.0]:
		Props.vc_box(st, Vector3(3.0, 0.02, 3.2), B.T(11.5, 0.012, bz), Color("#c9a24a"))
		Props.vc_box(st, Vector3(2.7, 0.02, 2.9), B.T(11.5, 0.02, bz), Color("#6e2a3a"))
		Props.vc_box(st, Vector3(0.5, 0.06, 0.06), B.T(13.7, 2.35, bz), Color("#2b2b2b"))
	# rock ledges breaking the wall round the booths
	for lz: float in [0.8, 5.75, 10.6]:
		Props.vc_box(st, Vector3(1.4, 2.4, 1.2), Transform3D(Basis(Vector3.UP, 0.4), Vector3(14.3, 1.2, lz)), Color("#4a3e3c"))
		Props.vc_box(st, Vector3(1.0, 0.9, 1.0), Transform3D(Basis(Vector3.UP, 1.1), Vector3(13.9, 2.7, lz + 0.3)), Color("#5c4a40"))
	# barrels as standing tables
	for bp: Vector3 in BARRELS:
		for k in 6:
			var a := float(k) / 6.0 * TAU
			Props.vc_box(st, Vector3(0.36, 1.05, 0.12), Transform3D(Basis(Vector3.UP, a), bp + Vector3(cos(a) * 0.4, 0.525, -sin(a) * 0.4)), Color("#8a5a36"))
		Props.vc_box(st, Vector3(0.9, 0.06, 0.9), B.T(bp.x, 1.08, bp.z), Color("#6b4a32"))
		for y: float in [0.2, 0.85]:
			Props.vc_box(st, Vector3(0.92, 0.06, 0.92), B.T(bp.x, y, bp.z), Color("#3a3a3a"))
		Props.vc_box(st, Vector3(0.06, 0.12, 0.06), B.T(bp.x, 1.16, bp.z), Color("#f3ecd8"))
	# coat rack by the stairs with two coats and a hat
	var cr := Vector3(2.7, 0.0, 11.6)
	Props.vc_box(st, Vector3(0.08, 1.9, 0.08), B.T(cr.x, 0.95, cr.z), Color("#3f2a1e"))
	Props.vc_box(st, Vector3(0.5, 0.05, 0.5), B.T(cr.x, 0.03, cr.z), Color("#3f2a1e"))
	Props.vc_box(st, Vector3(0.6, 0.05, 0.05), B.T(cr.x, 1.8, cr.z), Color("#3f2a1e"))
	Props.vc_box(st, Vector3(0.36, 0.8, 0.16), B.T(cr.x - 0.25, 1.38, cr.z), Color("#2f4f6b"))
	Props.vc_box(st, Vector3(0.36, 0.75, 0.16), B.T(cr.x + 0.25, 1.4, cr.z), Color("#7a2a26"))
	Props.vc_box(st, Vector3(0.3, 0.14, 0.3), B.T(cr.x, 1.98, cr.z), Color("#2b2b2b"))


## Warm string lights swagged across the ceiling over the tables.
func _string_lights() -> void:
	var st := Props.vc_begin()
	var bulbs: Array[Transform3D] = []
	var swags: Array = [[Vector3(-14.0, 7.6, -6.0), Vector3(14.0, 7.6, -6.0)], [Vector3(-14.0, 7.6, -1.0), Vector3(14.0, 7.6, -1.0)],
		[Vector3(-14.0, 7.6, 4.0), Vector3(14.0, 7.6, 4.0)], [Vector3(-8.0, 7.6, -12.0), Vector3(8.0, 7.6, 8.0)], [Vector3(8.0, 7.6, -12.0), Vector3(-8.0, 7.6, 8.0)]]
	for sw: Array in swags:
		var a: Vector3 = sw[0]
		var b: Vector3 = sw[1]
		var n := int(a.distance_to(b) / 0.9)
		var prev := a
		for i in n + 1:
			var t := float(i) / float(n)
			var p := a.lerp(b, t) + Vector3(0, -1.6 * 4.0 * t * (1.0 - t), 0)
			if i > 0:
				Props.vc_beam(st, prev, p, 0.025, Color("#1e1a18"))
			prev = p
			if i % 1 == 0 and i > 0 and i < n:
				bulbs.append(B.T(p.x, p.y - 0.09, p.z))
	Props.vc_commit(st, cavern, 0.0, 0.0, false)
	var bm := SphereMesh.new()
	bm.radius = 0.07
	bm.height = 0.16
	bm.radial_segments = 6
	bm.rings = 3
	B._multi(cavern, bm, bulbs, Toon.mat(Color("#ffc46a"), 0.0, 3.2), 0.0, false)
