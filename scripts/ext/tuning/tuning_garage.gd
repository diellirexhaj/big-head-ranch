class_name TuningGarage
extends RefCounted
## The tuner workshop "Tinsel & Torque" on the west side of East Avenue (zone x 240..288, z 174..212).
## An open hall with three bays facing the avenue: a lift (north bay), the tuning pad (middle bay) and a
## spray booth (south bay), plus a forecourt with parking. Everything is built in code from merged
## vertex-colour boxes (a few draw calls) and is the same on every PC (no randomness).

const WALL := Color("#30343f")
const WALL_LOW := Color("#232630")
const TRIM := Color("#d9962b")
const CONCRETE := Color("#8b8e94")
const ASPHALT := Color("#474a52")
const STEEL := Color("#9aa0a8")
const NEON_PINK := Color("#ff4fa3")
const NEON_CYAN := Color("#59e0ff")
const HALL_X0 := 244.0   # back wall (west)
const HALL_X1 := 262.0   # open front (east)
const HALL_Z0 := 179.0
const HALL_Z1 := 207.0
const HALL_H := 6.0
const FLOOR_UP := 0.09   # hall floor above the ground
const COURT_UP := 0.07   # forecourt above the ground (same as a road surface)


static func build(root: Node3D) -> Node3D:
	var g := Node3D.new()
	g.name = "TuningGarage"
	root.add_child(g)
	var moved := MapPlan.rehoused("tuning")   # --- rh1 seat --- built in today's numbers on floor 0, then moved onto its pad
	if not moved:
		_clear_plot(root)
	var h := 0.0 if moved else MapBuilder.height(TuningExt.PAD.x, TuningExt.PAD.y)
	_shell(g, h)
	_inside(g, h)
	_pad(g, h)
	_forecourt(g, h)
	_sign(g, h)
	if moved:
		g.transform = MapPlan.rehouse_xf("tuning")
	return g


## The base world has no-name filler buildings on this plot (two avenue offices, three back-street houses).
## They and their wall boxes are taken away so the garage can stand here. Same result on every PC.
## The avenue's street lamps and walkers (x 287 and further east) stay.
static func _clear_plot(root: Node3D) -> void:
	var z := TuningExt.ZONE
	for holder_name: String in ["EastAvenue", "Dense"]:
		var holder := root.find_child(holder_name, true, false) as Node3D
		if holder == null:
			continue
		for c: Node in holder.get_children():
			var n := c as Node3D
			if n == null or n is MultiMeshInstance3D:
				continue
			var p := n.position
			if p.x >= z.position.x - 0.5 and p.x <= 286.0 and p.z >= z.position.y and p.z <= z.end.y:
				holder.remove_child(n)
				n.queue_free()


static func _xf(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


static func _shell(g: Node3D, h: float) -> void:
	var cx := (HALL_X0 + HALL_X1) * 0.5
	var cz := (HALL_Z0 + HALL_Z1) * 0.5
	var depth := HALL_X1 - HALL_X0
	var width := HALL_Z1 - HALL_Z0
	# outside: walls, roof, front pillars and the beam over the doors (roof gets snow)
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(0.4, HALL_H, width), _xf(Vector3(HALL_X0 + 0.2, h + HALL_H * 0.5, cz)), WALL)
	for z: float in [HALL_Z0 + 0.2, HALL_Z1 - 0.2]:
		Props.vc_box(st, Vector3(depth, HALL_H, 0.4), _xf(Vector3(cx, h + HALL_H * 0.5, z)), WALL)
	Props.vc_box(st, Vector3(depth + 1.6, 0.35, width + 1.2), _xf(Vector3(cx + 0.4, h + HALL_H + 0.17, cz)), Color("#3a3f4c"))
	Props.vc_box(st, Vector3(0.6, 1.5, width), _xf(Vector3(HALL_X1 - 0.3, h + HALL_H - 0.75, cz)), WALL)
	for i in 4:
		var pz := lerpf(HALL_Z0 + 0.3, HALL_Z1 - 0.3, float(i) / 3.0)
		Props.vc_box(st, Vector3(0.7, HALL_H, 0.7), _xf(Vector3(HALL_X1 - 0.35, h + HALL_H * 0.5, pz)), WALL_LOW)
		# hazard stripes at bumper height so the pillars read at night
		Props.vc_box(st, Vector3(0.74, 0.5, 0.74), _xf(Vector3(HALL_X1 - 0.35, h + 0.9, pz)), TRIM)
	# gold stripe all around the outside
	Props.vc_box(st, Vector3(0.46, 0.22, width + 0.06), _xf(Vector3(HALL_X0 + 0.2, h + 3.4, cz)), TRIM)
	for z2: float in [HALL_Z0 + 0.2, HALL_Z1 - 0.2]:
		Props.vc_box(st, Vector3(depth + 0.06, 0.22, 0.46), _xf(Vector3(cx, h + 3.4, z2)), TRIM)
	Props.vc_commit(st, g, 1.0)
	# rolled-up doors under the beam (one drum + a short curtain per bay)
	var st2 := Props.vc_begin()
	for b in 3:
		var bz := lerpf(HALL_Z0 + 0.3, HALL_Z1 - 0.3, (float(b) + 0.5) / 3.0)
		Props.vc_box(st2, Vector3(0.55, 0.45, 8.3), _xf(Vector3(HALL_X1 - 0.6, h + 4.3, bz)), STEEL)
		for s in 3:
			Props.vc_box(st2, Vector3(0.08, 0.1, 8.3), _xf(Vector3(HALL_X1 - 0.32, h + 4.02 - 0.13 * s, bz)), STEEL.darkened(0.12 * (s % 2)))
	# floors: hall (concrete) and forecourt (asphalt)
	Props.vc_box(st2, Vector3(depth, 0.5, width), _xf(Vector3(cx, h + FLOOR_UP - 0.25, cz)), CONCRETE)
	Props.vc_commit(st2, g, 0.0)
	var st3 := Props.vc_begin()
	Props.vc_box(st3, Vector3(28.6, 0.5, 32.0), _xf(Vector3(HALL_X1 + 14.3, h + COURT_UP - 0.25, cz)), ASPHALT)
	Props.vc_commit(st3, g, 0.12)
	# solid things
	Props.collider_box(Vector3(depth, 0.5, width), _xf(Vector3(cx, h + FLOOR_UP - 0.25, cz)), g, "asphalt")
	Props.collider_box(Vector3(28.6, 0.5, 32.0), _xf(Vector3(HALL_X1 + 14.3, h + COURT_UP - 0.25, cz)), g, "asphalt")
	Props.collider_box(Vector3(0.4, HALL_H, width), _xf(Vector3(HALL_X0 + 0.2, h + HALL_H * 0.5, cz)), g)
	for z3: float in [HALL_Z0 + 0.2, HALL_Z1 - 0.2]:
		Props.collider_box(Vector3(depth, HALL_H, 0.4), _xf(Vector3(cx, h + HALL_H * 0.5, z3)), g)
	for i2 in 4:
		var pz2 := lerpf(HALL_Z0 + 0.3, HALL_Z1 - 0.3, float(i2) / 3.0)
		Props.collider_box(Vector3(0.7, HALL_H, 0.7), _xf(Vector3(HALL_X1 - 0.35, h + HALL_H * 0.5, pz2)), g)
	Props.collider_box(Vector3(depth + 1.6, 0.35, width + 1.2), _xf(Vector3(cx + 0.4, h + HALL_H + 0.17, cz)), g)


static func _inside(g: Node3D, h: float) -> void:
	var f := h + FLOOR_UP
	var st := Props.vc_begin()
	# inner wall panels: dark below, lighter above, so cars stand out
	Props.vc_box(st, Vector3(0.06, 1.3, 27.2), _xf(Vector3(HALL_X0 + 0.43, f + 0.65, 193.0)), WALL_LOW)
	Props.vc_box(st, Vector3(0.06, 4.2, 27.2), _xf(Vector3(HALL_X0 + 0.43, f + 3.4, 193.0)), Color("#4a5060"))
	for z: float in [HALL_Z0 + 0.43, HALL_Z1 - 0.43]:
		Props.vc_box(st, Vector3(17.2, 1.3, 0.06), _xf(Vector3(253.0, f + 0.65, z)), WALL_LOW)
		Props.vc_box(st, Vector3(17.2, 4.2, 0.06), _xf(Vector3(253.0, f + 3.4, z)), Color("#4a5060"))
	# painted lane lines between the bays
	for lz: float in [188.3, 197.7]:
		Props.vc_box(st, Vector3(15.0, 0.012, 0.14), _xf(Vector3(254.0, f + 0.006, lz)), TRIM)
	# --- lift in the north bay: two posts, four arms, a cross beam
	for pz: float in [181.9, 185.5]:
		Props.vc_box(st, Vector3(0.34, 3.4, 0.34), _xf(Vector3(251.0, f + 1.7, pz)), Color("#b8443c"))
		Props.vc_box(st, Vector3(0.7, 0.06, 0.6), _xf(Vector3(251.0, f + 0.03, pz)), Color("#2a2c33"))
		for ax: float in [-1.0, 1.0]:
			var inward := 1.0 if pz < 183.0 else -1.0
			Props.vc_box(st, Vector3(1.5, 0.1, 0.14), Transform3D(Basis(Vector3.UP, ax * inward * 0.5), Vector3(251.0 + ax * 0.65, f + 0.32, pz + inward * 0.45)), Color("#2a2c33"))
	Props.vc_box(st, Vector3(0.2, 0.2, 3.9), _xf(Vector3(251.0, f + 3.5, 183.7)), Color("#b8443c"))
	# --- back wall, middle bay: workbench, peg board with tools, tool chest
	Props.vc_box(st, Vector3(0.8, 0.86, 6.4), _xf(Vector3(HALL_X0 + 0.9, f + 0.43, 193.0)), Color("#6b4a32"))
	Props.vc_box(st, Vector3(0.9, 0.07, 6.6), _xf(Vector3(HALL_X0 + 0.9, f + 0.9, 193.0)), Color("#2f323a"))
	Props.vc_box(st, Vector3(0.05, 1.7, 6.2), _xf(Vector3(HALL_X0 + 0.49, f + 2.3, 193.0)), Color("#c9b08a"))
	var tool_cols := [Color("#b8443c"), Color("#3f6e55"), Color("#2f4f7a"), STEEL, TRIM, Color("#2a2c33")]
	for t in 14:
		var tz := 190.3 + float(t) * 0.42
		var th := 0.28 + 0.16 * float((t * 5) % 4)
		Props.vc_box(st, Vector3(0.05, th, 0.1), _xf(Vector3(HALL_X0 + 0.54, f + 2.75 - th * 0.5, tz)), tool_cols[t % tool_cols.size()])
		Props.vc_box(st, Vector3(0.05, 0.12, 0.24), _xf(Vector3(HALL_X0 + 0.54, f + 1.75, tz)), tool_cols[(t + 3) % tool_cols.size()])
	Props.vc_box(st, Vector3(0.7, 1.05, 1.1), _xf(Vector3(HALL_X0 + 0.85, f + 0.53, 189.0)), Color("#b8443c"))
	for d in 4:
		Props.vc_box(st, Vector3(0.03, 0.03, 0.8), _xf(Vector3(HALL_X0 + 1.21, f + 0.25 + 0.22 * d, 189.0)), STEEL)
	# --- spray booth in the south bay: white frame, shelves with paint cans
	for bx: float in [247.0, 256.5]:
		for bz: float in [199.9, 206.3]:
			Props.vc_box(st, Vector3(0.18, 4.0, 0.18), _xf(Vector3(bx, f + 2.0, bz)), Color("#e8ecf0"))
	for bz2: float in [199.9, 206.3]:
		Props.vc_box(st, Vector3(9.7, 0.18, 0.18), _xf(Vector3(251.75, f + 4.0, bz2)), Color("#e8ecf0"))
	for bx2: float in [247.0, 256.5]:
		Props.vc_box(st, Vector3(0.18, 0.18, 6.6), _xf(Vector3(bx2, f + 4.0, 203.1)), Color("#e8ecf0"))
	Props.vc_box(st, Vector3(0.5, 0.06, 5.0), _xf(Vector3(HALL_X0 + 0.75, f + 1.2, 203.1)), Color("#6b4a32"))
	Props.vc_box(st, Vector3(0.5, 0.06, 5.0), _xf(Vector3(HALL_X0 + 0.75, f + 1.9, 203.1)), Color("#6b4a32"))
	for c in 16:
		var col := Color(TuningExt.PALETTE[c % TuningExt.PALETTE.size()])
		Props.vc_box(st, Vector3(0.26, 0.3, 0.24), _xf(Vector3(HALL_X0 + 0.75, f + 1.38 + 0.7 * float(c / 8), 201.0 + 0.6 * float(c % 8))), col)
	Props.vc_commit(st, g, 0.0, 140.0)
	Props.collider_box(Vector3(0.9, 0.95, 6.6), _xf(Vector3(HALL_X0 + 0.9, f + 0.47, 193.0)), g)
	for pz2: float in [181.9, 185.5]:
		Props.collider_box(Vector3(0.34, 3.4, 0.34), _xf(Vector3(251.0, f + 1.7, pz2)), g)
	# lights: bright strips under the roof (always on) + three soft lamps so the hall is never a dark box
	var strips := Props.vc_begin()
	for sz: float in [183.7, 193.0, 202.3]:
		Props.vc_box(strips, Vector3(9.0, 0.08, 0.3), _xf(Vector3(252.5, f + 5.75, sz)), Color.WHITE)
	for bz3: float in [200.05, 206.15]:
		Props.vc_box(strips, Vector3(9.0, 0.12, 0.06), _xf(Vector3(251.75, f + 3.2, bz3)), Color.WHITE)
	var strip_mi := Props.vc_commit(strips, g, 0.0, 160.0, false)
	strip_mi.material_override = Toon.mat(Color("#fff3d6"), 0.0, 2.6)
	for lz2: float in [183.7, 193.0, 202.3]:
		var ol := OmniLight3D.new()
		ol.position = Vector3(252.5, f + 4.9, lz2)
		ol.light_color = Color("#ffeccc")
		ol.light_energy = 1.5
		ol.omni_range = 13.0
		ol.omni_attenuation = 1.1
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 70.0
		ol.distance_fade_length = 20.0
		g.add_child(ol)
	# tyre racks along the north wall (one MultiMesh)
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.2
	tyre.outer_radius = 0.37
	tyre.rings = 14
	tyre.ring_segments = 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tyre
	var spots: Array[Transform3D] = []
	for row in 3:
		for i in 8:
			spots.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(246.0 + 0.8 * i, f + 0.5 + 0.85 * row, HALL_Z0 + 0.85)))
	# loose stacks on the forecourt, lying flat
	for stack: Vector3 in [Vector3(263.6, 0, 179.6), Vector3(264.5, 0, 180.1), Vector3(263.7, 0, 206.5)]:
		for i2 in 4:
			spots.append(Transform3D(Basis.IDENTITY, Vector3(stack.x, h + COURT_UP + 0.17 + 0.33 * i2, stack.z)))
	mm.instance_count = spots.size()
	for i3 in spots.size():
		mm.set_instance_transform(i3, spots[i3])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Toon.mat(Color("#1d1e23"), 0.0)
	mmi.visibility_range_end = 150.0
	g.add_child(mmi)
	var rack := Props.vc_begin()
	for row2 in 3:
		Props.vc_box(rack, Vector3(6.8, 0.06, 0.5), _xf(Vector3(248.8, f + 0.1 + 0.85 * row2, HALL_Z0 + 0.85)), STEEL)
	for rx: float in [245.5, 252.1]:
		Props.vc_box(rack, Vector3(0.08, 2.75, 0.5), _xf(Vector3(rx, f + 1.37, HALL_Z0 + 0.85)), STEEL)
	Props.vc_commit(rack, g, 0.0, 120.0)
	Props.collider_box(Vector3(6.8, 2.75, 0.8), _xf(Vector3(248.8, f + 1.37, HALL_Z0 + 0.85)), g)


## The marked pad in the middle bay: stop on it and the tuning screen opens.
static func _pad(g: Node3D, h: float) -> void:
	var f := h + FLOOR_UP
	var c := Vector3(TuningExt.PAD.x, f, TuningExt.PAD.y)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = TuningExt.PAD_R - 0.3
	cm.bottom_radius = TuningExt.PAD_R - 0.3
	cm.height = 0.03
	cm.radial_segments = 40
	disc.mesh = cm
	disc.material_override = Toon.mat(Color("#23262e"), 0.0)
	disc.position = c + Vector3(0, 0.015, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(disc)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = TuningExt.PAD_R - 0.36
	tm.outer_radius = TuningExt.PAD_R
	tm.rings = 48
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = Toon.mat(TRIM, 0.0, 1.0)
	ring.position = c + Vector3(0, 0.02, 0)
	ring.scale = Vector3(1, 0.25, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(ring)
	# gold arrows on the floor leading in from the door
	var st := Props.vc_begin()
	for i in 3:
		var ax := c.x + TuningExt.PAD_R + 1.0 + 1.3 * i
		for s: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.9, 0.012, 0.16), Transform3D(Basis(Vector3.UP, s * 0.7), Vector3(ax, f + 0.008, c.z + s * 0.3)), TRIM)
	Props.vc_commit(st, g, 0.0, 90.0, false)
	var lbl := Label3D.new()
	lbl.text = "Stop on the gold ring to tune your car"
	lbl.font_size = 48
	lbl.pixel_size = 0.006
	lbl.outline_size = 10
	lbl.modulate = Color("#fff3d6")
	lbl.outline_modulate = Color("#23262e")
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = c + Vector3(0, 3.3, 0)
	lbl.visibility_range_end = 30.0
	lbl.name = "PadHint"
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		lbl.font = load(MapBuilder.SIGN_FONT)
	g.add_child(lbl)


static func _forecourt(g: Node3D, h: float) -> void:
	var y := h + COURT_UP
	var st := Props.vc_begin()
	# parking bays on the north and south side of the forecourt, clear lane to the doors in the middle
	for side: float in [-1.0, 1.0]:
		var z0 := 193.0 + side * 15.4
		for i in 6:
			Props.vc_box(st, Vector3(0.12, 0.012, 5.0), _xf(Vector3(268.0 + 3.0 * i, y + 0.007, z0 - side * 2.5)), Color("#e8e4d8"))
	# a low kerb with a gap at the avenue
	for kz: float in [177.2, 208.8]:
		Props.vc_box(st, Vector3(26.0, 0.16, 0.3), _xf(Vector3(275.6, y + 0.08, kz)), Color("#b9bcc2"))
	Props.vc_commit(st, g, 0.15, 160.0, false)
	MapBuilder._lamp(g, Vector3(266.0, y, 178.0), Color("#ffd9a0"))
	MapBuilder._lamp(g, Vector3(266.0, y, 208.0), Color("#ffd9a0"))
	MapBuilder._night_light(g, Vector3(270.0, h + 4.5, 193.0), Color("#ffd9a0"), 1.4, 20.0)
	if not MapPlan.rehoused("tuning"):   # --- rh1 seat --- the new map's place sign names it
		MapBuilder._sign(g, Vector3(288.0, 0.0, 176.6), "Tinsel & Torque\nCar Tuning", 0.0, 1.3, 2.4)


## Neon-style roof sign facing the avenue.
static func _sign(g: Node3D, h: float) -> void:
	var top := h + HALL_H
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(0.3, 2.5, 19.0), _xf(Vector3(HALL_X1 + 0.1, top + 1.5, 193.0)), Color("#1b1d25"))
	for pz: float in [186.0, 200.0]:
		Props.vc_box(st, Vector3(0.2, 0.5, 0.2), _xf(Vector3(HALL_X1 + 0.1, top + 0.3, pz)), STEEL)
	Props.vc_commit(st, g, 0.6)
	var tubes := Props.vc_begin()
	for ty: float in [0.34, 2.66]:
		Props.vc_box(tubes, Vector3(0.08, 0.08, 18.6), _xf(Vector3(HALL_X1 + 0.3, top + ty, 193.0)), Color.WHITE)
	for tz: float in [183.7, 202.3]:
		Props.vc_box(tubes, Vector3(0.08, 2.4, 0.08), _xf(Vector3(HALL_X1 + 0.3, top + 1.5, tz)), Color.WHITE)
	var tube_mi := Props.vc_commit(tubes, g, 0.0, 0.0, false)
	tube_mi.material_override = Toon.mat(NEON_CYAN, 0.0, 3.2)
	var font: Font = null
	if ResourceLoader.exists("res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"):
		font = load("res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf")
	var title := Label3D.new()
	title.text = "Tinsel & Torque"
	title.font_size = 150
	title.pixel_size = 0.0105
	title.outline_size = 22
	title.modulate = Color("#ffe3f1")
	title.outline_modulate = NEON_PINK
	title.shaded = false
	title.double_sided = false
	title.rotation.y = PI * 0.5
	title.position = Vector3(HALL_X1 + 0.3, top + 1.72, 193.0)
	title.visibility_range_end = 320.0
	if font:
		title.font = font
	g.add_child(title)
	var sub := Label3D.new()
	sub.text = "TUNING  -  PAINT  -  PERFORMANCE"
	sub.font_size = 56
	sub.pixel_size = 0.0085
	sub.outline_size = 10
	sub.modulate = Color("#e6fbff")
	sub.outline_modulate = NEON_CYAN.darkened(0.25)
	sub.shaded = false
	sub.double_sided = false
	sub.rotation.y = PI * 0.5
	sub.position = Vector3(HALL_X1 + 0.3, top + 0.72, 193.0)
	sub.visibility_range_end = 200.0
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		sub.font = load(MapBuilder.SIGN_FONT)
	g.add_child(sub)
	MapBuilder._night_light(g, Vector3(HALL_X1 + 3.5, top + 0.5, 193.0), NEON_PINK, 1.6, 16.0)
