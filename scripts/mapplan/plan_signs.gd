extends RefCounted
## Package C of the new map: street-name signs at the corners of the plan's junctions, and a stop or give-way
## sign wherever the plan makes a road wait (traffic lights at signal junctions belong to the traffic builder).
## One slim iron post per junction corner with one green blade per street, each blade along its own street and
## readable from both sides. All posts, blades and sign plates of a district are ONE mesh with a draw distance;
## the lettering is only drawn close by. Nothing here runs per picture.

## (No class_name on purpose: the parts of the new map are loaded by path, see plan_world.gd.)
const Roads := preload("res://scripts/mapplan/plan_roads.gd")
const Junctions := preload("res://scripts/mapplan/plan_junctions.gd")
const FONT := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"
const POST_H := 3.05
const BLADE_H := 0.22
const PX := 0.0034            # metres per font pixel (48 px letters: about 13 cm tall)
const VIS_POST := 150.0
const VIS_TEXT := 60.0
const COL_POST := Color("#2c3338")
const COL_BLADE := Color("#1f5a45")
const COL_TRIM := Color("#f1e8d2")
const COL_TEXT := Color("#f6efdc")
const COL_STOP := Color("#b5332d")
const COL_PLATE := Color("#f3f1ea")
const COL_BACK := Color("#8b9197")

static var _font: Font = null
static var last_stats: Dictionary = {}


## Will: build the street-name signs of every junction of the plan under `root` (one node "PlanSigns").
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	if _font == null and ResourceLoader.exists(FONT):
		_font = load(FONT)
	var holder := MapPlan.part_root(root, "PlanSigns")
	var tools: Dictionary = {}    # district -> SurfaceTool
	var texts: Dictionary = {}    # district -> Node3D
	var posts := 0
	var blades := 0
	for n: Dictionary in MapPlan.nodes():
		if not Roads.wanted_point(float(n["x"]), float(n["z"])):
			continue
		var lay := Junctions.layout(int(n["id"]))
		var arms: Array = lay["arms"]
		var m := arms.size()
		if m < 2 or String(lay["type"]) == "roundabout" or (lay["corners"] as Array).size() != m:
			continue
		var district := String(lay["district"])
		# corners where two differently named streets meet; a crossing gets two posts (diagonal), a T one
		var picks: Array = []
		for k in m:
			var a: Dictionary = arms[k]
			var b: Dictionary = arms[(k + 1) % m]
			if String((lay["corners"] as Array)[k]["kind"]) != "fillet":
				continue
			if not _signed(String(a["name"])) or not _signed(String(b["name"])) or String(a["name"]) == String(b["name"]):
				continue
			picks.append(k)
		if picks.is_empty():
			continue
		var use: Array = [picks[0]]
		if m >= 4 and picks.size() >= 3:
			use.append(picks[2])
		for k: int in use:
			var a: Dictionary = arms[k]
			var b: Dictionary = arms[(k + 1) % m]
			var path := Junctions.corner_path(lay, k)
			var pp: PackedVector2Array = path["p"]
			var pn: PackedVector2Array = path["n"]
			var py: PackedFloat32Array = path["y"]
			var mid := pp.size() >> 1
			var pos2: Vector2
			var y: float
			if float(path["walk"]) > 0.0:
				# on the sidewalk, half a metre inside its back corner
				var back: Vector2 = (path["o"] as PackedVector2Array)[mid]
				pos2 = back + (pp[mid] - back).normalized() * 0.55
				y = float((path["oy"] as PackedFloat32Array)[mid]) + 0.01
			else:
				var off := minf(1.3, float((path["room"] as PackedFloat32Array)[mid]))
				pos2 = pp[mid] + pn[mid] * off
				y = py[mid] - Roads.SHOULDER_DROP * off / maxf(float(path["sw"]), 0.5) - 0.05
			if not tools.has(district):
				tools[district] = Props.vc_begin()
				texts[district] = MapPlan.district_root(holder, district)
			var st: SurfaceTool = tools[district]
			var base := Vector3(pos2.x, y, pos2.y)
			Props.vc_box(st, Vector3(0.075, POST_H, 0.075), Transform3D(Basis.IDENTITY, base + Vector3(0, POST_H * 0.5, 0)), COL_POST)
			Props.vc_box(st, Vector3(0.16, 0.05, 0.16), Transform3D(Basis.IDENTITY, base + Vector3(0, 0.025, 0)), COL_POST)
			Props.vc_box(st, Vector3(0.11, 0.11, 0.11), Transform3D(Basis(Vector3.UP, PI * 0.25), base + Vector3(0, POST_H + 0.05, 0)), COL_POST)
			posts += 1
			var h := POST_H - 0.16
			for arm_d: Dictionary in [a, b]:
				_blade(st, texts[district], base + Vector3(0, h, 0), arm_d["u"], String(arm_d["name"]))
				h -= BLADE_H + 0.05
				blades += 1
	# stop and give-way signs: on the right of the lane that drives up to the junction, level with its line
	var stops := 0
	var gives := 0
	for n: Dictionary in MapPlan.nodes():
		if not Roads.wanted_point(float(n["x"]), float(n["z"])):
			continue
		var lay := Junctions.layout(int(n["id"]))
		if String(lay["type"]) == "signal":
			continue
		for a: Dictionary in lay["arms"]:
			var kind := int(a["stop"])
			if kind == 0:
				continue
			var d := Junctions.stop_distance(int(lay["id"]), int(a["edge"]))
			var pd := Junctions.arm_xz(a, d)
			var u: Vector2 = pd[1]
			var nn := Vector2(-u.y, u.x)
			var walk := float(a["walk"])
			var off := 0.8 if walk > 0.0 else 1.15
			var pos2: Vector2 = (pd[0] as Vector2) - nn * (float(a["hw"]) + off)
			var y := Junctions.arm_y(a, d)
			var ra := Roads.rec(int(a["edge"]))
			y = Roads.deck(ra, Roads.s_from(ra, bool(a["at_a"]), maxf(d - float(a["off"]), 0.0)), (pd[0] as Vector2) - nn * float(a["hw"]), y)
			if walk > 0.0:
				y += lerpf(Roads.KERB_H, Roads.WALK_BACK, off / walk)
			else:
				y -= Roads.SHOULDER_DROP * off / float(Roads.SHOULDER.get(String(a["cls"]), 1.5)) + 0.03
			var district := String(lay["district"])
			if not tools.has(district):
				tools[district] = Props.vc_begin()
				texts[district] = MapPlan.district_root(holder, district)
			var st: SurfaceTool = tools[district]
			var base := Vector3(pos2.x, y, pos2.y)
			Props.vc_box(st, Vector3(0.065, 2.35, 0.065), Transform3D(Basis.IDENTITY, base + Vector3(0, 1.175, 0)), COL_POST)
			# the plate looks along the road, at the driver who comes up to the junction
			var bz := Vector3(u.x, 0.0, u.y)
			var basis := Basis(Vector3.UP.cross(bz), Vector3.UP, bz)
			var centre := base + Vector3(0, 2.05, 0) + bz * 0.045
			if kind == 1:
				_plate(st, centre - bz * 0.006, basis, 0.4, 8, PI / 8.0, COL_PLATE)
				_plate(st, centre, basis, 0.355, 8, PI / 8.0, COL_STOP)
				_plate(st, centre - bz * 0.012, Basis(-basis.x, basis.y, -basis.z), 0.4, 8, PI / 8.0, COL_BACK)
				FrontGeo.text(st, Transform3D(basis, centre + bz * 0.004), Transform3D.IDENTITY, "STOP", "bold", 0.17, COL_PLATE, 0.58)
				stops += 1
			else:
				# give way: a white triangle standing on its point, with a red rim
				_plate(st, centre - bz * 0.006, basis, 0.47, 3, -PI * 0.5, COL_STOP)
				_plate(st, centre + Vector3(0, 0.012, 0), basis, 0.3, 3, -PI * 0.5, COL_PLATE)
				_plate(st, centre - bz * 0.012, Basis(-basis.x, basis.y, -basis.z), 0.47, 3, -PI * 0.5, COL_BACK)
				gives += 1
	for district: String in tools:
		var mi := Props.vc_commit(tools[district], MapPlan.district_root(holder, district), 0.25, VIS_POST, false)
		mi.name = "signs"
	last_stats = {"posts": posts, "blades": blades, "stops": stops, "gives": gives, "ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[planroads] signs: %d street-name posts with %d blades, %d stop signs, %d give-way signs, %.0f ms" % [posts, blades, stops, gives, float(last_stats["ms"])])


## A flat sign plate with `sides` corners (8: a stop sign, 3: a give-way triangle), facing the basis' +Z.
static func _plate(st: SurfaceTool, centre: Vector3, basis: Basis, radius: float, sides: int, turn: float, color: Color) -> void:
	var pts: Array = []
	for i in sides:
		var a := turn - TAU * float(i) / float(sides)   # clockwise for whoever looks at the front
		pts.append(centre + basis.x * cos(a) * radius + basis.y * sin(a) * radius)
	for i in range(1, sides - 1):
		for q: Vector3 in [pts[0], pts[i], pts[i + 1]]:
			st.set_color(color)
			st.set_normal(basis.z)
			st.add_vertex(q)


## A street with a name people may read (the hidden lane to Starfall House has none on purpose).
static func _signed(road_name: String) -> bool:
	return road_name != "" and not road_name.begins_with("(")


## A street-name blade pointing along `along`, lettered on both faces with the signs kit's geometry letters (same
## mesh, same draw as the post).
static func _blade(st: SurfaceTool, _text_parent: Node3D, centre: Vector3, along: Vector2, text: String) -> void:
	var yaw := atan2(-along.y, along.x)
	var basis := Basis(Vector3.UP, yaw)
	var cap := BLADE_H * 0.5
	var bw := FrontGeo.text_width(text, "body", cap) + 0.22
	# the blade reaches out along its own street, away from the junction (never over the other road)
	var xf := Transform3D(basis, centre + Vector3(along.x, 0.0, along.y) * (bw * 0.5 - 0.06))
	Props.vc_box(st, Vector3(bw + 0.04, BLADE_H + 0.04, 0.016), xf, COL_TRIM)
	Props.vc_box(st, Vector3(bw, BLADE_H, 0.028), xf, COL_BLADE)
	for side in 2:
		var face := Transform3D(Basis(Vector3.UP, PI * float(side)), Vector3(0, 0, 0.0145 * (1.0 if side == 0 else -1.0)))
		FrontGeo.text(st, xf, face, text, "body", cap, COL_TEXT)
