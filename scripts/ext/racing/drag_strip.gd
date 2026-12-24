class_name DragStrip
extends RefCounted
## Snowblast Dragway: a two-lane drag strip on a shelf cut into the east hills (x 362..386).
## Cars line up at the south end and race north. Built from code, the same on every PC.

const NAME := "Snowblast Dragway"
const STRIP_X := 377.0        # centre line of the strip (14 m wide: two 6 m lanes)
const STRIP_W := 14.0
const LANE_X := [373.5, 380.5]
const LANE_NAMES := ["left lane", "right lane"]
const SERVICE_X := 365.0      # return road beside the strip
const Z_SOUTH := 255.0
const Z_NORTH := -225.0
const START_Z := 215.0
const FINISH_Z := -85.0
const LENGTH := 300.0
# the middle of a car has to stand between BOX_FRONT and BOX_DEPTH behind the start line (its nose is about
# 2.2 m further forward); the middle crossing JUMP_Z before the green light is a jump start
const BOX_DEPTH := 9.0
const BOX_FRONT := 2.6
const JUMP_Z := START_Z + 1.2
const PAINT_FRONT := 0.4      # the painted box: from just behind the line ...
const PAINT_BACK := 11.2      # ... to behind the tail of a car parked at the back
const TURN_Z := SAND_Z + 9.0  # turn-off to the return road, just before the sand
const SAND_Z := -203.0        # the sand trap starts here
const BOARD := Vector3(369.6, 0.0, 228.0)   # start board + records
# the shelf: the mountain rim is cut away inside, and comes back over BLEND metres outside
const SHELF := Rect2(358.0, -229.0, 34.0, 488.0)
const BLEND := 26.0

const AMBER := Color("#f2b23a")
const GREEN := Color("#58d36b")
const RED := Color("#e5484d")
const LAMP_OFF := Color("#2a2d33")

static var _lamps: Array = []      # [lane][row] MeshInstance3D, rows 0..2 amber, 3 green, 4 red
static var _board_label: Label3D
static var _font: Font


## --- rh2 seat --- a world point in the strip's own (today's) numbers: the plan's Snowblast Dragway on the new map
## (MapPlan.rehouse_xf("dragstrip"): the start line on the plan strip's east end, the run going west), unchanged today.
static func tt(pos: Vector3) -> Vector3:
	return MapPlan.to_today("dragstrip", pos)


## --- rh2 seat --- a point of the strip in today's numbers, `up` metres over its ground, in the world (tests, tours).
static func w(x: float, up: float, z: float) -> Vector3:
	if MapPlan.rehoused("dragstrip"):
		return MapPlan.from_today("dragstrip", Vector3(x, up, z))
	return Vector3(x, MapBuilder.height(x, z) + up, z)


## --- rh2 seat --- the strip, the return road and the staging links as surfaces, for a framed build on the new map
## (today MapBuilder builds them from roads()). Called inside the strip's frame: heights are the frame's.
static func build_surfaces(parent: Node3D) -> void:
	var asphalt := Color("#4d4b52")
	for r: Array in _road_rows():
		var pts: Array = r[0]
		var line := PackedVector2Array()
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[1]
		var steps := maxi(1, int(a.distance_to(b) / 8.0))
		for k in steps + 1:
			line.append(a.lerp(b, float(k) / float(steps)))
		MapBuilder._ribbon(line, float(r[1]), 0.06, asphalt, false, parent, "asphalt", true)


static func roads() -> Array:
	if MapPlan.rehoused("dragstrip"):
		return []   # --- rh2 seat --- built in the strip's frame (build_surfaces)
	return _road_rows()


static func _road_rows() -> Array:
	return [
		[[Vector2(330.0, 0.0), Vector2(SERVICE_X, 0.0)], 7.0, "asphalt"],                    # from the end of the main road
		[[Vector2(SERVICE_X, TURN_Z), Vector2(SERVICE_X, Z_SOUTH - 10.0)], 5.0, "asphalt"],   # return road
		[[Vector2(STRIP_X, Z_NORTH), Vector2(STRIP_X, Z_SOUTH)], STRIP_W, "asphalt"],       # the strip
		[[Vector2(SERVICE_X, Z_SOUTH - 10.0), Vector2(STRIP_X - STRIP_W * 0.5 + 1.0, Z_SOUTH - 10.0)], 6.0, "asphalt"],   # into the staging lanes
		[[Vector2(SERVICE_X, TURN_Z), Vector2(STRIP_X - STRIP_W * 0.5 + 1.0, TURN_Z)], 6.0, "asphalt"],   # turn-off after the braking zone
	]


static func flat_rects() -> Array:
	if MapPlan.on():
		return []   # --- rh2 seat --- the plan levels the dragway itself
	return [Rect2(361.0, Z_NORTH - 2.0, 27.0, Z_SOUTH - Z_NORTH + 4.0)]


## Takes the mountain rim away under the shelf (the rim starts at x = 362 and would lift the far lane by 8 m).
static func height_offset(x: float, z: float) -> float:
	if MapPlan.on():
		return 0.0   # --- rh2 seat ---
	if x < 362.0 or z < SHELF.position.y - BLEND or z > SHELF.end.y + BLEND:
		return 0.0
	var rim := smoothstep(362.0, 448.0, maxf(absf(x), absf(z))) * 45.0
	var dx := maxf(x - SHELF.end.x, 0.0)
	var dz := maxf(maxf(SHELF.position.y - z, z - SHELF.end.y), 0.0)
	var d := sqrt(dx * dx + dz * dz)
	if d >= BLEND:
		return 0.0
	return -rim * (1.0 - smoothstep(0.0, BLEND, d))


## Which start box is this spot in? -1 = none.
static func box_at(pos: Vector3) -> int:
	if pos.z < START_Z + BOX_FRONT or pos.z > START_Z + BOX_DEPTH:
		return -1
	for i in LANE_X.size():
		if absf(pos.x - float(LANE_X[i])) <= 2.6:
			return i
	return -1


static func box_centre(lane: int) -> Vector3:
	var x := float(LANE_X[clampi(lane, 0, 1)])
	var z := START_Z + (BOX_FRONT + BOX_DEPTH) * 0.5
	return Vector3(x, MapBuilder.height(x, z), z)


static func font() -> Font:
	if _font == null and ResourceLoader.exists("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"):
		_font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	return _font


static func _text(parent: Node3D, text: String, pos: Vector3, yaw: float, px: float, color: Color, outline: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 96
	lbl.pixel_size = px
	lbl.outline_size = 12
	lbl.modulate = color
	lbl.outline_modulate = outline
	lbl.double_sided = false
	lbl.position = pos
	lbl.rotation.y = yaw
	if font():
		lbl.font = font()
	parent.add_child(lbl)
	return lbl


static func build(root: Node3D) -> void:
	var venue := Node3D.new()
	venue.name = "DragStrip"
	root.add_child(venue)
	_lamps = []
	var y := MapBuilder.height(STRIP_X, START_Z) + 0.085   # road surface
	var white := Color("#f4f1e8")
	var ink := Color("#3b2a20")
	var wood := Color("#8a5a3a")
	var steel := Color("#5b6470")
	var st := Props.vc_begin()
	# --- paint on the road: start line, start boxes, finish chequers
	Props.vc_box(st, Vector3(STRIP_W - 0.6, 0.02, 0.45), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 0.012, START_Z)), white)
	for lane in 2:
		var lx := float(LANE_X[lane])
		var zc := START_Z + (PAINT_FRONT + PAINT_BACK) * 0.5
		var zl := PAINT_BACK - PAINT_FRONT
		for sx in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.18, 0.02, zl), Transform3D(Basis.IDENTITY, Vector3(lx + sx * 2.6, y + 0.012, zc)), AMBER)
		Props.vc_box(st, Vector3(5.38, 0.02, 0.18), Transform3D(Basis.IDENTITY, Vector3(lx, y + 0.012, START_Z + PAINT_BACK)), AMBER)
	for row in 3:
		for col in 20:
			if (row + col) % 2 == 0:
				Props.vc_box(st, Vector3(0.66, 0.02, 0.66), Transform3D(Basis.IDENTITY, Vector3(STRIP_X - 6.27 + col * 0.66, y + 0.012, FINISH_Z - row * 0.66)), white)
			else:
				Props.vc_box(st, Vector3(0.66, 0.02, 0.66), Transform3D(Basis.IDENTITY, Vector3(STRIP_X - 6.27 + col * 0.66, y + 0.012, FINISH_Z - row * 0.66)), ink)
	# distance marks every 100 m
	for k in [1, 2]:
		Props.vc_box(st, Vector3(STRIP_W - 0.6, 0.02, 0.2), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 0.012, START_Z - 100.0 * k)), white)
	# --- low walls: between the strip and the return road, and along the hill side
	var wall_x := [STRIP_X - STRIP_W * 0.5 - 0.75, STRIP_X + STRIP_W * 0.5 + 0.75]
	var wall_from := [TURN_Z + 5.0, Z_NORTH]
	var wall_to := [Z_SOUTH - 16.0, Z_SOUTH]
	for w in 2:
		var z := float(wall_from[w])
		var n := 0
		while z < float(wall_to[w]) - 0.1:
			var seg_len := minf(4.0, float(wall_to[w]) - z)
			Props.vc_box(st, Vector3(0.5, 0.8, seg_len - 0.08), Transform3D(Basis.IDENTITY, Vector3(float(wall_x[w]), y + 0.4, z + seg_len * 0.5)), white if n % 2 == 0 else RED)
			z += seg_len
			n += 1
		var wl := float(wall_to[w]) - float(wall_from[w])
		Props.collider_box(Vector3(0.5, 1.2, wl), Transform3D(Basis.IDENTITY, Vector3(float(wall_x[w]), y + 0.6, float(wall_from[w]) + wl * 0.5)), venue)
	# --- sand trap and the tyre wall at the very end
	Props.vc_box(st, Vector3(STRIP_W, 0.1, SAND_Z - Z_NORTH - 1.0), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 0.03, (SAND_Z + Z_NORTH + 1.0) * 0.5)), Color("#d8c59a"))
	Props.collider_box(Vector3(STRIP_W, 0.1, SAND_Z - Z_NORTH - 1.0), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 0.03, (SAND_Z + Z_NORTH + 1.0) * 0.5)), venue, "sand")
	for i in 14:
		for layer in 2:
			Props.vc_box(st, Vector3(0.95, 0.42, 0.95), Transform3D(Basis(Vector3.UP, 0.4 * ((i + layer) % 3)), Vector3(STRIP_X - 6.5 + i * 1.0, y + 0.21 + layer * 0.44, Z_NORTH + 0.6)), ink if (i + layer) % 2 == 0 else Color("#4a4f58"))
	Props.collider_box(Vector3(STRIP_W + 2.0, 1.6, 1.2), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 0.8, Z_NORTH + 0.6)), venue)
	# --- the start lights ("Christmas tree") between the lanes, a little way down the strip
	var tree_pos := Vector3(STRIP_X, y, START_Z - 7.0)
	Props.vc_box(st, Vector3(0.22, 3.4, 0.22), Transform3D(Basis.IDENTITY, tree_pos + Vector3(0, 1.7, 0)), steel)
	Props.vc_box(st, Vector3(1.5, 2.5, 0.2), Transform3D(Basis.IDENTITY, tree_pos + Vector3(0, 2.25, 0.02)), ink)
	Props.vc_box(st, Vector3(0.7, 0.25, 0.7), Transform3D(Basis.IDENTITY, tree_pos + Vector3(0, 0.125, 0)), steel)
	Props.collider_box(Vector3(0.5, 3.4, 0.5), Transform3D(Basis.IDENTITY, tree_pos + Vector3(0, 1.7, 0)), venue)
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.17
	lamp_mesh.height = 0.34
	lamp_mesh.radial_segments = 12
	lamp_mesh.rings = 6
	for lane in 2:
		var column: Array = []
		for row in 5:
			var mi := MeshInstance3D.new()
			mi.mesh = lamp_mesh
			mi.position = tree_pos + Vector3(-0.4 + lane * 0.8, 3.25 - row * 0.46, 0.14)
			mi.material_override = Toon.mat(LAMP_OFF, 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			venue.add_child(mi)
			column.append(mi)
		_lamps.append(column)
	# --- start arch and finish gantry
	for gz in [START_Z + BOX_DEPTH + 6.0, FINISH_Z]:
		for sx in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(0.5, 6.2, 0.5), Transform3D(Basis.IDENTITY, Vector3(STRIP_X + sx * (STRIP_W * 0.5 + 0.2), y + 3.1, gz)), steel)
		Props.vc_box(st, Vector3(STRIP_W + 0.9, 1.5, 0.35), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 6.3, gz)), Color("#2f5d41"))
		Props.vc_box(st, Vector3(STRIP_W + 0.9, 0.14, 0.45), Transform3D(Basis.IDENTITY, Vector3(STRIP_X, y + 5.5, gz)), AMBER)
	_text(venue, "SNOWBLAST DRAGWAY", Vector3(STRIP_X, y + 6.33, START_Z + BOX_DEPTH + 6.0 + 0.19), 0.0, 0.0105, Color("#fff7e8"), Color("#1d3a29"))
	_text(venue, "FINISH", Vector3(STRIP_X, y + 6.33, FINISH_Z + 0.19), 0.0, 0.0125, Color("#fff7e8"), Color("#1d3a29"))
	# --- start board with the records, beside the left start box (facing the staging lanes)
	var bp := Vector3(BOARD.x, y, BOARD.z)
	for sz in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.16, 2.9, 0.16), Transform3D(Basis.IDENTITY, bp + Vector3(0, 1.45, sz * 1.55)), wood)
	Props.vc_box(st, Vector3(0.12, 2.0, 3.3), Transform3D(Basis.IDENTITY, bp + Vector3(0, 1.85, 0)), Color("#f6ecda"))
	Props.vc_box(st, Vector3(0.2, 0.16, 3.5), Transform3D(Basis.IDENTITY, bp + Vector3(0, 2.92, 0)), wood)
	_board_label = _text(venue, "", bp + Vector3(0.07, 1.85, 0), PI * 0.5, 0.0034, ink, Color(0.96, 0.92, 0.85, 0.0))
	_board_label.outline_size = 0
	_board_label.line_spacing = 6.0
	Props.collider_box(Vector3(0.3, 2.9, 3.4), Transform3D(Basis.IDENTITY, bp + Vector3(0, 1.45, 0)), venue)
	var mesh := Props.vc_commit(st, venue, 0.0)
	mesh.name = "DragStripMesh"
	# floodlights over the start (they come on with the other night lights)
	for sx in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(STRIP_X + sx * 5.0, y + 5.2, START_Z + 4.0)
		lamp.omni_range = 22.0
		lamp.light_energy = 2.2
		lamp.light_color = Color("#ffe6b8")
		lamp.shadow_enabled = false
		lamp.add_to_group("night_light")
		venue.add_child(lamp)
	set_lights(-1, false, [false, false])
	refresh_board()


## The start lights. step: -1 all off, 0..2 that many + 1 ambers lit, 3 green. jumped[lane]: red for that lane.
static func set_lights(step: int, green: bool, jumped: Array) -> void:
	for lane in _lamps.size():
		var column: Array = _lamps[lane]
		for row in column.size():
			var mi := column[row] as MeshInstance3D
			if mi == null or not is_instance_valid(mi):
				continue
			var on := false
			var c := AMBER
			if row < 3:
				on = step >= row and not green
			elif row == 3:
				c = GREEN
				on = green
			else:
				c = RED
				on = bool(jumped[lane]) if lane < jumped.size() else false
			mi.material_override = Toon.mat(c, 0.0, 2.6) if on else Toon.mat(LAMP_OFF, 0.0)


static func refresh_board() -> void:
	if _board_label == null or not is_instance_valid(_board_label):
		return
	var text := "SNOWBLAST DRAGWAY\n300 m - best times\n"
	var rows: Array = RacingExt.drag_board
	if rows.is_empty():
		text += "\nNo times yet.\nBe the first!"
	for i in rows.size():
		var r: Array = rows[i]
		text += "\n%d. %s  %s  %d km/h" % [i + 1, String(r[0]).substr(0, 14), RaceRules.time_text(int(r[1])), int(r[2])]
	text += "\n\nPark in a start box to race"
	_board_label.text = text
