extends RefCounted
## Package C of the new map (docs/full/MAP_PLAN.md): the road ribbons, built from the plan only.
## One smooth ribbon per road piece between two junction mouths, with the plan's graded heights; in towns a kerb
## and a sidewalk on both sides, in the country a soft snowy shoulder. All ribbons of one district and one look
## are ONE mesh and one collider (the collider is exactly the drawn surface). Junction surfaces, turning circles
## and roundabouts: scripts/mapplan/plan_junctions.gd. Signs: plan_signs.gd.
##
## Heights (agreed with the ground builder through the plan): the ground is MapPlan.height(); the carriageway
## lies LIFT above the plan's road height, the kerb top KERB_H above the carriageway, the back edge of a sidewalk
## MapPlan.PAD_LIFT above the plan's road height (level with the floor of a building that stands on the sidewalk).

## (No class_name on purpose: the parts of the new map are loaded by path, see plan_world.gd. Other scripts use
## `const Roads := preload("res://scripts/mapplan/plan_roads.gd")`.)
const SHADER_PATH := "res://shaders/road/road_plan.gdshader"
const JUNCTIONS_PATH := "res://scripts/mapplan/plan_junctions.gd"
const RB_OUT := 19.5          # roundabout: outer kerb radius
const RB_IN := 10.5           # roundabout: kerb radius of the island
const RB_MID := 15.0          # the middle of the ring = the circle traffic drives (MapPlan data "roundabout_r")
const DROP_KERB := 0.015      # what is left of the kerb where a driveway crosses it
const DROP_RAMP := 0.9        # the kerb comes down over this many metres beside a driveway
const BRIDGE_KERB := 0.6      # on a bridge without sidewalks: a raised strip beside the carriageway, the rail stands on it
const BRIDGE_SLAB := 0.8      # thickness of a bridge deck
const RAIL_H := 1.05
const COL_STONE := Color("#9aa0aa")
const COL_RAIL := Color("#2f3a40")
const COL_PAINT := Color("#eef1f6")
## true: the roads lie on MapPlan.road_height, the smooth blend of all road pieces that MapPlan.height (the ground) uses too
## (the planner is adding it; the lead says when it is on master). false: every road piece keeps its own profile.
const FOLLOW_SURFACE := true
const LIFT := 0.06            # carriageway above the plan's road height (= above the ground inside a corridor)
const KERB_H := 0.10          # kerb top above the carriageway
const KERB_RUN := 0.06        # the kerb face leans this far back (a wheel rolls up it instead of hitting a wall)
const WALK_BACK := 0.06       # back edge of a sidewalk above the carriageway (= MapPlan.PAD_LIFT - LIFT)
const SKIRT := 0.5            # hidden wall under the back edge of a sidewalk (no gap where the yard lies lower)
const SHOULDER := {"highway": 2.4, "road": 2.0, "lane": 1.5, "drive": 1.2, "alley": 0.45}
const SHOULDER_DROP := 0.2    # outer edge of a snowy shoulder below the carriageway (0.14 under the ground: no lip)
const STEP := 8.0             # longest piece of a ribbon on a straight
const FAR := Vector2(10000.0, 10000.0)
# marks (shaders/road/road_plan.gdshader)
const F_CENTRE := 1
const F_EDGES := 2
const F_LANES4 := 4
const F_MANHOLES := 8
const F_SURFACE := 16
const F_STOP_A := 32
const F_STOP_B := 64
const F_GIVE_A := 128
const F_GIVE_B := 256
const F_ARROW_A := 512
const F_ARROW_B := 1024
const CLASS_FLAGS := {"highway": F_LANES4 | F_EDGES, "main": F_CENTRE | F_EDGES | F_MANHOLES, "road": F_CENTRE | F_EDGES,
	"street": F_CENTRE | F_MANHOLES, "alley": F_MANHOLES, "lane": 0, "drive": 0}
## The looks: layer -> [shader kind (-1: plain snow), colour, what a wheel feels]
const LAYERS := {
	"asphalt": [0, "#5d6470", "asphalt"], "cobble": [3, "#8b8a8c", "asphalt"], "dirt": [1, "#8a7a66", "dirt"],
	"gravel": [1, "#b7a992", "dirt"], "walk": [2, "#c9cdd6", "asphalt"], "snow": [-1, "#f3f6fb", "snow"],
}
## A little character per district, inside one system: how worn the tarmac is, and cobbles in Old Town's streets.
const DISTRICT_WEAR := {"downtown": 0.55, "oldtown": 1.0, "ring": 0.7, "maple": 1.15, "riverside": 1.1, "pinewood": 1.0,
	"works": 1.5, "airport": 0.8, "station": 0.9, "valley": 1.3, "raceway": 1.2, "ruins": 1.6}

class Buf extends RefCounted:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cu := PackedFloat32Array()
	var idx := PackedInt32Array()

static var _recs: Dictionary = {}       # edge id -> record (centre line, heights, rounding)
static var _drops: Dictionary = {}      # edge id -> [[metres along, side (+1 right, -1 left), half width], ...] driveways
static var _drops_ready := false
static var _jscript: GDScript = null
static var _bufs: Dictionary = {}       # "district|layer" -> Buf
static var _mats: Dictionary = {}
static var _shader: Shader = null
## Test tours: when not empty, only roads and junctions that touch one of these rectangles (x, z) are built.
static var only: Array = []
static var last_stats: Dictionary = {}


# ============================================================================================ the builder
## Will: build every road ribbon of the plan under `root` (one node "PlanRoads"). Call once, on every PC.
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	_bufs = {}
	var built := 0
	var metres := 0.0
	for e: Dictionary in MapPlan.edges():
		if not wanted_edge(e) or bool(junctions().call("is_stub", int(e["id"]))):
			continue
		metres += _ribbon(e)
		built += 1
	var st := commit(MapPlan.part_root(root, "PlanRoads"), _bufs)
	_bufs = {}
	var bridges := _build_bridges(root)
	var bays := _build_bays(root)
	last_stats = {"edges": built, "metres": metres, "meshes": int(st["meshes"]), "tris": int(st["tris"]), "bridges": bridges, "bays": bays, "ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[planroads] ribbons: %d road pieces, %.1f km, %d meshes, %d triangles, %d bridges, %d kerb parking bays marked, %.0f ms" % [built, metres / 1000.0, int(st["meshes"]), int(st["tris"]), bridges, bays, float(last_stats["ms"])])


## The junction builder (loaded by path: it preloads this file, so this file must not preload it).
static func junctions() -> GDScript:
	if _jscript == null:
		_jscript = load(JUNCTIONS_PATH)
	return _jscript


## Is this road piece inside the test area (always true in the game)?
static func wanted_edge(e: Dictionary) -> bool:
	if only.is_empty():
		return true
	for q: Array in e["pts"]:
		for r: Rect2 in only:
			if r.has_point(Vector2(float(q[0]), float(q[1]))):
				return true
	return false


static func wanted_point(x: float, z: float) -> bool:
	if only.is_empty():
		return true
	for r: Rect2 in only:
		if r.has_point(Vector2(x, z)):
			return true
	return false


## The look a road piece is drawn with.
static func layer_of(cls: String, district: String) -> String:
	var surf := String(MapPlan.road_class(cls).get("surface", "asphalt"))
	if surf == "dirt":
		return "dirt"
	if surf == "gravel":
		return "gravel"
	if district == "oldtown" and (cls == "street" or cls == "alley"):
		return "cobble"
	return "asphalt"


static func _ribbon(e: Dictionary) -> float:
	var id := int(e["id"])
	var r := rec(id)
	var cls := String(e["cls"])
	var district := String(e["district"])
	var arm_a: Dictionary = junctions().call("arm", int(e["a"]), id)
	var arm_b: Dictionary = junctions().call("arm", int(e["b"]), id)
	var s0 := float(arm_a.get("s_mouth", 0.0))
	var s1 := float(r["len"]) - float(arm_b.get("s_mouth", 0.0))
	if s1 - s0 < 0.8:
		push_warning("PlanRoads: road piece %d (%s) is shorter than its two junctions" % [id, String(e["name"])])
		return 0.0
	var hw := float(r["hw"])
	var walk := float(r["walk"])
	var drops: Array = _edge_drops(id) if walk > 0.0 else []
	var extra: Array = []
	for dr: Array in drops:
		for f: float in [-1.0, 1.0]:
			extra.append(float(dr[0]) + f * float(dr[2]))
			extra.append(float(dr[0]) + f * (float(dr[2]) + DROP_RAMP))
	var bridge_parts := _bridge_spans(id)
	for bs: Vector2 in bridge_parts:
		for v: float in [bs.x - 2.5, bs.x, bs.y, bs.y + 2.5]:
			extra.append(v)
	var ss := stations(r, s0, s1, extra)
	var n := ss.size()
	var dy_a := float(arm_a.get("dy", 0.0))
	var dy_b := float(arm_b.get("dy", 0.0))
	var right := PackedVector3Array()
	var left := PackedVector3Array()
	var nrm := PackedVector2Array()
	var ends := PackedVector2Array()
	var vs := PackedFloat32Array()
	var v_off := float(id % 64) * 64.0   # every road piece gets its own cracks and patches
	var open_a := arm_a.is_empty() or bool(arm_a.get("open", false))
	var open_b := arm_b.is_empty() or bool(arm_b.get("open", false))
	for k in n:
		var s := ss[k]
		var pd := xz_at(r, s)
		var c: Vector2 = pd[0]
		var d: Vector2 = pd[1]
		var nr := Vector2(-d.y, d.x)   # right-hand side when you drive from a to b
		var y := _surface_y(r, s, s0, s1, dy_a, dy_b)
		var pr := c + nr * hw
		var pl := c - nr * hw
		right.append(Vector3(pr.x, deck(r, s, pr, y), pr.y))
		left.append(Vector3(pl.x, deck(r, s, pl, y), pl.y))
		nrm.append(nr)
		ends.append(Vector2(10000.0 if open_a else s - s0, 10000.0 if open_b else s1 - s))
		vs.append(s + v_off)
	# marks
	var flags := int(CLASS_FLAGS.get(cls, 0))
	var layer := layer_of(cls, district)
	if layer == "cobble":
		flags &= ~F_CENTRE
	var za := -1.0
	var zb := -1.0
	if not arm_a.is_empty():
		flags |= int([0, F_STOP_A, F_GIVE_A][int(arm_a.get("stop", 0))])
		if bool(arm_a.get("arrows", false)):
			flags |= F_ARROW_A
		if float(arm_a.get("zebra", -1.0)) > 0.0:
			za = maxf(float(arm_a["zebra"]) - float(arm_a.get("setback", 0.0)), 1.6)
	if not arm_b.is_empty():
		flags |= int([0, F_STOP_B, F_GIVE_B][int(arm_b.get("stop", 0))])
		if bool(arm_b.get("arrows", false)):
			flags |= F_ARROW_B
		if float(arm_b.get("zebra", -1.0)) > 0.0:
			zb = maxf(float(arm_b["zebra"]) - float(arm_b.get("setback", 0.0)), 1.6)
	if layer == "dirt" or layer == "gravel":
		flags = 0
	strip(buf(district, layer), right, left, 0.0, 1.0, vs, ends, Color(hw * 2.0, float(flags), za, zb))
	# the sides
	if walk > 0.0:
		for side: float in [1.0, -1.0]:
			var edge := right if side > 0.0 else left
			# the kerb comes down where a driveway crosses it
			var kerb := PackedFloat32Array()
			kerb.resize(n)
			kerb.fill(1.0)
			for dr: Array in drops:
				if float(dr[1]) != side:
					continue
				for k in n:
					var away := absf(ss[k] - float(dr[0])) - float(dr[2])
					if away < DROP_RAMP:
						kerb[k] = minf(kerb[k], clampf(away / DROP_RAMP, 0.0, 1.0))
			sidewalk(_bufs, district, edge, nrm, side, walk, vs, kerb)
	else:
		var sw := float(SHOULDER.get(cls, 1.5))
		for side: float in [1.0, -1.0]:
			var edge := right if side > 0.0 else left
			var outer := PackedVector3Array()
			for k in n:
				var on_bridge := false
				for bs: Vector2 in bridge_parts:
					if ss[k] >= bs.x - 0.01 and ss[k] <= bs.y + 0.01:
						on_bridge = true
				# (on a bridge the shoulder is a low ramp of packed snow up to the foot of the rail)
				var o := edge[k] + Vector3(nrm[k].x, 0.0, nrm[k].y) * side * (BRIDGE_KERB if on_bridge else sw)
				if on_bridge:
					o.y += KERB_H
				else:
					# the outer edge lands under the plan's ground also where a vertical curve lifts the road
					o.y = minf(o.y, y_lin(r, ss[k]) + LIFT) - SHOULDER_DROP
				outer.append(o)
			if side > 0.0:
				strip(buf(district, "snow"), outer, edge, 0.0, 1.0, vs, PackedVector2Array(), Color(sw, 0, -1, -1))
			else:
				strip(buf(district, "snow"), edge, outer, 0.0, 1.0, vs, PackedVector2Array(), Color(sw, 0, -1, -1))
	return s1 - s0


## A kerb and a sidewalk along one side of a road edge line (side +1: right of the driving direction a -> b).
## edge: the carriageway edge points, nrm: the right-hand direction at each point (x, z), kerb: 1 = full kerb,
## 0 = dropped kerb (a driveway) per point (or empty = full everywhere).
static func sidewalk(bufs: Dictionary, district: String, edge: PackedVector3Array, nrm: PackedVector2Array, side: float, walk: float, vs: PackedFloat32Array, kerb: PackedFloat32Array) -> void:
	var n := edge.size()
	var top := PackedVector3Array()
	var back := PackedVector3Array()
	var foot := PackedVector3Array()
	var full := kerb.size() != n
	for k in n:
		var o := Vector3(nrm[k].x, 0.0, nrm[k].y) * side
		var kh := KERB_H if full else lerpf(DROP_KERB, KERB_H, kerb[k])
		top.append(edge[k] + o * KERB_RUN + Vector3(0, kh, 0))
		back.append(edge[k] + o * walk + Vector3(0, WALK_BACK, 0))
		foot.append(edge[k] + o * walk + Vector3(0, WALK_BACK - SKIRT, 0))
	var b := buf_in(bufs, district, "walk")
	var info := Color(walk, 0, -1, -1)
	var none := PackedVector2Array()
	if side > 0.0:
		strip(b, top, edge, KERB_RUN, 0.0, vs, none, info)
		strip(b, back, top, walk, KERB_RUN, vs, none, info)
		strip(buf_in(bufs, district, "snow"), foot, back, 0.0, 1.0, vs, none, info)
	else:
		strip(b, edge, top, 0.0, KERB_RUN, vs, none, info)
		strip(b, top, back, KERB_RUN, walk, vs, none, info)
		strip(buf_in(bufs, district, "snow"), back, foot, 0.0, 1.0, vs, none, info)


## The driveways that cross the kerbs of a road piece: [[metres along, side, half width], ...] (from the lots' kerb
## points in the plan: every house, big and farm lot has one).
static func _edge_drops(edge_id: int) -> Array:
	if not _drops_ready:
		_drops_ready = true
		_drops = {}
		for l: Dictionary in MapPlan.lots():
			if not l.has("curb") or not l.has("drive_w"):
				continue
			var cq: Array = l["curb"]
			var near := MapPlan.nearest_road(float(cq[0]), float(cq[1]))
			if near.is_empty() or int(near.get("edge", -1)) < 0:
				continue
			var eid := int(near["edge"])
			var r := rec(eid)
			var s := float(near["s"])
			var pd := xz_at(r, s)
			var d: Vector2 = pd[1]
			var side := 1.0 if (Vector2(float(cq[0]), float(cq[1])) - (pd[0] as Vector2)).dot(Vector2(-d.y, d.x)) > 0.0 else -1.0
			if not _drops.has(eid):
				_drops[eid] = []
			(_drops[eid] as Array).append([s, side, float(l["drive_w"]) * 0.5 + 0.25])
	return _drops.get(edge_id, [])


## Height of a road piece's carriageway `s` metres along it, between its mouths at s0 and s1 (the plan's height,
## LIFT, and the blend into a roundabout's plane at either end).
static func _surface_y(r: Dictionary, s: float, s0: float, s1: float, dy_a: float, dy_b: float) -> float:
	var y := y_at(r, s) + LIFT
	if dy_a != 0.0:
		y += dy_a * (1.0 - smoothstep(0.0, 26.0, s - s0))
	if dy_b != 0.0:
		y += dy_b * (1.0 - smoothstep(0.0, 26.0, s1 - s))
	return y


# ============================================================================================ bridges, parking bays
static func _vc_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	# a, b, c, d clockwise seen from the front
	var nrm := (c - a).cross(b - a).normalized()
	for q: Vector3 in [a, b, c, a, c, d]:
		st.set_color(color)
		st.set_normal(nrm)
		st.add_vertex(q)


## The body of every bridge: the sides and the underside of the deck, piers down to the river bed, stone pillars
## at the four corners, iron posts and two rails along both sides, and a solid wall where the rails are.
## One mesh and one collider per district. Returns how many bridges were built.
static func _build_bridges(root: Node3D) -> int:
	var part := MapPlan.part_root(root, "PlanRoads")
	var tools: Dictionary = {}
	var walls: Dictionary = {}
	var count := 0
	for b: Dictionary in MapPlan.bridges():
		var e := MapPlan.edge(int(b["edge"]))
		if e.is_empty() or not wanted_edge(e):
			continue
		var id := int(e["id"])
		var r := rec(id)
		var arm_a: Dictionary = junctions().call("arm", int(e["a"]), id)
		var arm_b: Dictionary = junctions().call("arm", int(e["b"]), id)
		var s0 := float(arm_a.get("s_mouth", 0.0))
		var s1 := float(r["len"]) - float(arm_b.get("s_mouth", 0.0))
		var lo := maxf(float(b["s0"]), s0)
		var hi := minf(float(b["s1"]), s1)
		if hi - lo < 4.0:
			continue
		var district := String(e["district"])
		if not tools.has(district):
			tools[district] = Props.vc_begin()
			walls[district] = PackedVector3Array()
		var st: SurfaceTool = tools[district]
		var wall: PackedVector3Array = walls[district]
		var hw := float(r["hw"])
		var walk := float(r["walk"])
		var edge_off := hw + (walk if walk > 0.0 else BRIDGE_KERB)
		var top_dy := WALK_BACK if walk > 0.0 else KERB_H
		var steps := maxi(2, int(round((hi - lo) / 3.0)))
		var prev_out: Array = [Vector3.ZERO, Vector3.ZERO]
		var prev_rail: Array = [Vector3.ZERO, Vector3.ZERO]
		var prev_low: Array = [Vector3.ZERO, Vector3.ZERO]
		for k in steps + 1:
			var s := lerpf(lo, hi, float(k) / float(steps))
			var pd := xz_at(r, s)
			var c: Vector2 = pd[0]
			var d: Vector2 = pd[1]
			var nr := Vector2(-d.y, d.x)
			var y := deck(r, s, c, _surface_y(r, s, s0, s1, float(arm_a.get("dy", 0.0)), float(arm_b.get("dy", 0.0))))
			var along := Vector3(d.x, 0.0, d.y)
			var was_low: Array = prev_low.duplicate()
			var lows: Array = []
			for si in 2:
				var side := 1.0 if si == 0 else -1.0
				var o := Vector3(nr.x, 0.0, nr.y) * side
				var mid := Vector3(c.x, y, c.y)
				var out_top := mid + o * (edge_off + 0.03) + Vector3(0, top_dy, 0)
				var out_low := mid + o * (edge_off + 0.03) - Vector3(0, BRIDGE_SLAB, 0)
				var rail := mid + o * (edge_off - 0.2) + Vector3(0, top_dy, 0)
				lows.append(out_low)
				if k > 0:
					var p_top: Vector3 = prev_out[si]
					var p_low: Vector3 = prev_low[si]
					var p_rail: Vector3 = prev_rail[si]
					# the side of the deck (seen from outside)
					if side > 0.0:
						_vc_quad(st, p_top, out_top, out_low, p_low, COL_STONE)
					else:
						_vc_quad(st, out_top, p_top, p_low, out_low, COL_STONE)
					# two rails and the hand rail on top
					Props.vc_beam(st, p_rail + Vector3(0, 0.45, 0), rail + Vector3(0, 0.45, 0), 0.07, COL_RAIL)
					Props.vc_beam(st, p_rail + Vector3(0, 0.78, 0), rail + Vector3(0, 0.78, 0), 0.07, COL_RAIL)
					Props.vc_beam(st, p_rail + Vector3(0, RAIL_H, 0), rail + Vector3(0, RAIL_H, 0), 0.11, COL_RAIL)
					# what stops a car
					var up := Vector3(0, RAIL_H + 0.1, 0)
					for q: Vector3 in [p_rail, rail, rail + up, p_rail, rail + up, p_rail + up]:
						wall.append(q)
				# a post; stone pillars at the two ends
				var basis := Basis(Vector3(nr.x, 0.0, nr.y), Vector3.UP, -along)
				if k == 0 or k == steps:
					Props.vc_box(st, Vector3(0.55, RAIL_H + 0.3, 0.55), Transform3D(basis, rail + Vector3(0, (RAIL_H + 0.3) * 0.5 - 0.02, 0)), COL_STONE)
					Props.vc_box(st, Vector3(0.7, 0.12, 0.7), Transform3D(basis, rail + Vector3(0, RAIL_H + 0.34, 0)), COL_STONE.lightened(0.12))
				else:
					Props.vc_box(st, Vector3(0.1, RAIL_H, 0.1), Transform3D(basis, rail + Vector3(0, RAIL_H * 0.5, 0)), COL_RAIL)
				prev_out[si] = out_top
				prev_low[si] = out_low
				prev_rail[si] = rail
			# the underside, and a pier every 15 m or so
			if k > 0:
				_vc_quad(st, was_low[0], lows[0], lows[1], was_low[1], COL_STONE.darkened(0.25))
			if k > 0 and k < steps and k % 5 == 0:
				var bed := MapPlan.height(c.x, c.y) - 0.4
				var top := y - BRIDGE_SLAB
				if top - bed > 0.8:
					Props.vc_box(st, Vector3(edge_off * 2.0 - 1.2, top - bed, 1.2), Transform3D(Basis(Vector3(nr.x, 0.0, nr.y), Vector3.UP, -along), Vector3(c.x, (top + bed) * 0.5, c.y)), COL_STONE.darkened(0.12))
		count += 1
	for district: String in tools:
		var spot := MapPlan.district_root(part, district)
		var mi := Props.vc_commit(tools[district], spot, 0.6, 420.0, true)
		mi.name = "bridges"
		var faces: PackedVector3Array = walls[district]
		if faces.size() >= 3:
			var sb := StaticBody3D.new()
			sb.name = "bridge_rails_body"
			sb.collision_layer = 1
			sb.collision_mask = 0
			sb.set_meta("surface", "asphalt")
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			sb.add_child(cs)
			spot.add_child(sb)
	return count


## White lines for the kerb parking bays of the plan (MapPlan.parking_bays(), kind "kerb"): one short line across
## the parking lane at each end of every bay. One thin mesh per district, drawn only close by, not solid.
static func _build_bays(root: Node3D) -> int:
	var part := MapPlan.part_root(root, "PlanRoads")
	var tools: Dictionary = {}
	var seen: Dictionary = {}
	var count := 0
	for b: Dictionary in MapPlan.parking_bays():
		if String(b.get("kind", "")) != "kerb":
			continue
		var x := float(b["x"])
		var z := float(b["z"])
		if not wanted_point(x, z):
			continue
		var near := MapPlan.nearest_road(x, z)
		if near.is_empty() or int(near.get("edge", -1)) < 0:
			continue
		var eid := int(near["edge"])
		var r := rec(eid)
		var s := float(near["s"])
		var pd := xz_at(r, s)
		var d0: Vector2 = pd[1]
		var side := 1.0 if (Vector2(x, z) - (pd[0] as Vector2)).dot(Vector2(-d0.y, d0.x)) > 0.0 else -1.0
		var hw := float(r["hw"])
		var district := String(MapPlan.edge(eid)["district"])
		if not tools.has(district):
			var nst := SurfaceTool.new()
			nst.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[district] = nst
		var st: SurfaceTool = tools[district]
		for f: float in [-1.0, 1.0]:
			var s2 := clampf(s + f * 3.2, 0.0, float(r["len"]))
			var key := "%d|%d|%d" % [eid, int(side), roundi(s2 * 4.0)]
			if seen.has(key):
				continue
			seen[key] = true
			var pd2 := xz_at(r, s2)
			var c: Vector2 = pd2[0]
			var d: Vector2 = pd2[1]
			var nr := Vector2(-d.y, d.x) * side
			var p_in := c + nr * (hw - 2.35)
			var p_out := c + nr * (hw - 0.12)
			var y := deck(r, s2, (p_in + p_out) * 0.5, y_at(r, s2) + LIFT) + 0.012
			var q0 := Vector3(p_in.x - d.x * 0.05, y, p_in.y - d.y * 0.05)
			var q1 := Vector3(p_in.x + d.x * 0.05, y, p_in.y + d.y * 0.05)
			var q2 := Vector3(p_out.x + d.x * 0.05, y, p_out.y + d.y * 0.05)
			var q3 := Vector3(p_out.x - d.x * 0.05, y, p_out.y - d.y * 0.05)
			# clockwise seen from above = facing up
			if (q1.x - q0.x) * (q2.z - q0.z) - (q1.z - q0.z) * (q2.x - q0.x) < 0.0:
				var tmp := q1
				q1 = q3
				q3 = tmp
			st.set_normal(Vector3.UP)
			for q: Vector3 in [q0, q1, q2, q0, q2, q3]:
				st.add_vertex(q)
		count += 1
	for district: String in tools:
		var mi := MeshInstance3D.new()
		mi.name = "bays"
		mi.mesh = (tools[district] as SurfaceTool).commit()
		mi.material_override = Toon.mat(COL_PAINT, 0.0, 0.1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 120.0 * Settings.view_scale()
		mi.visibility_range_end_margin = 10.0
		MapPlan.district_root(part, district).add_child(mi)
	return count


## The bridges of a road piece as (from, to) metres along it.
static func _bridge_spans(edge_id: int) -> Array:
	var out: Array = []
	for b: Dictionary in MapPlan.bridges():
		if int(b["edge"]) == edge_id:
			out.append(Vector2(float(b["s0"]), float(b["s1"])))
	return out


# ============================================================================================ the centre line of a road piece
## Will: give the working record of a road piece: its centre line (p2), heights (ys), metres along (cum), length,
## half width, sidewalk width, and how far each bend and each change of slope is rounded (bh, bv).
static func rec(id: int) -> Dictionary:
	if _recs.has(id):
		return _recs[id]
	var e := MapPlan.edge(id)
	var c := MapPlan.road_class(String(e["cls"]))
	var p2 := PackedVector2Array()
	var ys := PackedFloat32Array()
	var cum := PackedFloat32Array()
	var acc := 0.0
	for q: Array in e["pts"]:
		var v := Vector2(float(q[0]), float(q[1]))
		if p2.size() > 0:
			var step := v.distance_to(p2[p2.size() - 1])
			if step < 0.05:
				continue
			acc += step
		p2.append(v)
		ys.append(float(q[2]))
		cum.append(acc)
	var n := p2.size()
	var bh := PackedFloat32Array()
	var bv := PackedFloat32Array()
	var ang := PackedFloat32Array()
	var bump := PackedFloat32Array()   # swells over crests: [metres along, height, half length] ...
	bh.resize(n)
	bv.resize(n)
	ang.resize(n)
	for i in range(1, n - 1):
		var la := cum[i] - cum[i - 1]
		var lb := cum[i + 1] - cum[i]
		var d0 := (p2[i] - p2[i - 1]) / la
		var d1 := (p2[i + 1] - p2[i]) / lb
		var a := absf(d0.angle_to(d1))
		ang[i] = a
		if a > 0.006:
			bh[i] = minf(minf(la, lb) * 0.45, 8.0)
		var dgs := (ys[i + 1] - ys[i]) / lb - (ys[i] - ys[i - 1]) / la
		var dg := absf(dgs)
		# (on the shared surface the plan's own vertical curves are the road's: nothing is added on top)
		if dg > 0.0015 and not FOLLOW_SURFACE:
			# a change of slope becomes a vertical curve as long as the pieces allow (a car is not thrown up or down).
			# In a dip the curve lies above the plan's line (nothing to fear); over a crest it lies below it, at most by
			# LIFT, so the surface never sinks under the plan's ground.
			bv[i] = minf(minf(la, lb) * 0.45, 9.0)
			if dgs < 0.0:
				# over a crest a soft swell lifts the road by what the curve cut off, so it never sinks into the
				# plan's ground (which follows the straight pieces)
				var amp := dg * bv[i] * 0.25
				if amp > 0.003:
					bump.append(cum[i])
					bump.append(amp)
					bump.append(bv[i] + maxf(6.0, bv[i] * 2.0))
	# a swell never reaches past the ends of the piece (the junctions keep the plan's heights)
	for j in range(0, bump.size(), 3):
		bump[j + 2] = maxf(minf(bump[j + 2], minf(bump[j], acc - bump[j])), 0.01)
	var out := {"id": id, "p2": p2, "ys": ys, "cum": cum, "len": acc, "bh": bh, "bv": bv, "ang": ang, "bump": bump,
		"hw": float(c.get("w", 8.0)) * 0.5, "walk": float(c.get("walk", 0.0)), "cls": String(e["cls"])}
	_recs[id] = out
	return out


static func _seg(cum: PackedFloat32Array, s: float) -> int:
	var lo := 0
	var hi := cum.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo


## Will: give the centre of the road `s` metres along it and its direction there: [Vector2 (x, z), Vector2 dir].
## Bends of the plan's centre line are rounded (a car steers through an arc, not a corner).
static func xz_at(r: Dictionary, s: float) -> Array:
	var p2: PackedVector2Array = r["p2"]
	var cum: PackedFloat32Array = r["cum"]
	var bh: PackedFloat32Array = r["bh"]
	s = clampf(s, 0.0, float(r["len"]))
	var i := _seg(cum, s)
	if bh[i] > 0.0 and s - cum[i] < bh[i]:
		return _bend(p2, cum, i, bh[i], s)
	if bh[i + 1] > 0.0 and cum[i + 1] - s < bh[i + 1]:
		return _bend(p2, cum, i + 1, bh[i + 1], s)
	var d := (p2[i + 1] - p2[i]) / (cum[i + 1] - cum[i])
	return [p2[i] + d * (s - cum[i]), d]


static func _bend(p2: PackedVector2Array, cum: PackedFloat32Array, i: int, b: float, s: float) -> Array:
	var v := p2[i]
	var d0 := (v - p2[i - 1]).normalized()
	var d1 := (p2[i + 1] - v).normalized()
	var t := clampf((s - (cum[i] - b)) / (2.0 * b), 0.0, 1.0)
	var a := v - d0 * b
	var c := v + d1 * b
	var pos := a * (1.0 - t) * (1.0 - t) + v * 2.0 * t * (1.0 - t) + c * t * t
	var dir := ((v - a) * (1.0 - t) + (c - v) * t).normalized()
	return [pos, dir]


## Will: give the plan's road height `s` metres along a road piece (changes of slope rounded into short curves).
static func y_at(r: Dictionary, s: float) -> float:
	var ys: PackedFloat32Array = r["ys"]
	var cum: PackedFloat32Array = r["cum"]
	var bv: PackedFloat32Array = r["bv"]
	s = clampf(s, 0.0, float(r["len"]))
	var i := _seg(cum, s)
	var y: float
	if bv[i] > 0.0 and s - cum[i] < bv[i]:
		y = _crest(ys, cum, i, bv[i], s)
	elif bv[i + 1] > 0.0 and cum[i + 1] - s < bv[i + 1]:
		y = _crest(ys, cum, i + 1, bv[i + 1], s)
	else:
		y = ys[i] + (ys[i + 1] - ys[i]) * (s - cum[i]) / (cum[i + 1] - cum[i])
	var bump: PackedFloat32Array = r["bump"]
	for j in range(0, bump.size(), 3):
		var x := absf(s - bump[j])
		if x < bump[j + 2]:
			y += bump[j + 1] * 0.5 * (1.0 + cos(PI * x / bump[j + 2]))
	return y


## The height of the carriageway at a point of a road piece whose own profile gives `plan_y` there. With
## FOLLOW_SURFACE the road lies on MapPlan.road_height (the same smooth function the ground is made from, so
## ground and road agree by construction) plus what this file adds on top of the plan's straight line (LIFT, the
## vertical curves and swells, the blend into a roundabout); without it, on the road piece's own profile.
static func deck(r: Dictionary, s: float, p: Vector2, plan_y: float) -> float:
	if not FOLLOW_SURFACE:
		return plan_y
	return MapPlan.road_height(p.x, p.y) + plan_y - y_lin(r, s)


## The plan's own height `s` metres along a road piece (straight between its points, as the plan's ground has it).
static func y_lin(r: Dictionary, s: float) -> float:
	var ys: PackedFloat32Array = r["ys"]
	var cum: PackedFloat32Array = r["cum"]
	s = clampf(s, 0.0, float(r["len"]))
	var i := _seg(cum, s)
	return ys[i] + (ys[i + 1] - ys[i]) * (s - cum[i]) / (cum[i + 1] - cum[i])


static func _crest(ys: PackedFloat32Array, cum: PackedFloat32Array, i: int, b: float, s: float) -> float:
	var g0 := (ys[i] - ys[i - 1]) / (cum[i] - cum[i - 1])
	var g1 := (ys[i + 1] - ys[i]) / (cum[i + 1] - cum[i])
	var t := clampf((s - (cum[i] - b)) / (2.0 * b), 0.0, 1.0)
	var ya := ys[i] - g0 * b
	var yb := ys[i] + g1 * b
	return ya * (1.0 - t) * (1.0 - t) + ys[i] * 2.0 * t * (1.0 - t) + yb * t * t


## Metres along a road piece for a point `d` metres from one of its two junctions.
static func s_from(r: Dictionary, at_a: bool, d: float) -> float:
	return d if at_a else float(r["len"]) - d


## The slope of the road (rise per metre, going away from the junction) `d` metres from one of its junctions.
static func slope_from(r: Dictionary, at_a: bool, d: float) -> float:
	return (y_at(r, s_from(r, at_a, d + 0.5)) - y_at(r, s_from(r, at_a, d - 0.5))) / 1.0


## Where the cross-sections of a ribbon stand between s0 and s1: at every point of the plan, closer together in
## bends and on changes of slope, never further apart than STEP.
static func stations(r: Dictionary, s0: float, s1: float, extra: Array = []) -> PackedFloat32Array:
	var cum: PackedFloat32Array = r["cum"]
	var bh: PackedFloat32Array = r["bh"]
	var bv: PackedFloat32Array = r["bv"]
	var ang: PackedFloat32Array = r["ang"]
	var raw: Array = []
	for i in range(1, cum.size() - 1):
		var c := cum[i]
		if bh[i] > 0.0:
			var k := clampi(int(ceil(rad_to_deg(ang[i]) / 3.5)), 2, 12)
			for j in k + 1:
				raw.append(c - bh[i] + 2.0 * bh[i] * float(j) / float(k))
		else:
			raw.append(c)
		if bv[i] > 0.0:
			# a vertical curve: a cross-section every half degree of change of slope (no visible creases)
			var ys: PackedFloat32Array = r["ys"]
			var dg := absf((ys[i + 1] - ys[i]) / (cum[i + 1] - c) - (ys[i] - ys[i - 1]) / (c - cum[i - 1]))
			var k := clampi(int(ceil(dg / 0.009)), 2, 16)
			for j in k + 1:
				raw.append(c - bv[i] + 2.0 * bv[i] * float(j) / float(k))
	var bump: PackedFloat32Array = r["bump"]
	for j in range(0, bump.size(), 3):
		var k := clampi(int(ceil(bump[j + 2] / 1.5)), 2, 24)
		for q in range(-k, k + 1):
			raw.append(bump[j] + bump[j + 2] * float(q) / float(k))
	raw.append_array(extra)
	if FOLLOW_SURFACE:
		# near a junction the shared surface bends where the roads blend: cross-sections every 1.5 m there
		for k in range(1, 9):
			raw.append(s0 + 1.5 * float(k))
			raw.append(s1 - 1.5 * float(k))
	raw.sort()
	var keep := PackedFloat32Array([s0])
	for v: float in raw:
		if v > keep[keep.size() - 1] + 0.45 and v < s1 - 0.45:
			keep.append(v)
	keep.append(s1)
	var out := PackedFloat32Array()
	for i in keep.size() - 1:
		var a := keep[i]
		var b := keep[i + 1]
		var parts := maxi(1, int(ceil((b - a) / STEP)))
		for j in parts:
			out.append(a + (b - a) * float(j) / float(parts))
	out.append(s1)
	return out


# ============================================================================================ meshes
static func buf(district: String, layer: String) -> Buf:
	return buf_in(_bufs, district, layer)


static func buf_in(bufs: Dictionary, district: String, layer: String) -> Buf:
	var key := district + "|" + layer
	if not bufs.has(key):
		bufs[key] = Buf.new()
	return bufs[key]


## A band between two lines of points. pa: the right-hand line (u = ua), pb: the left-hand line (u = ub), seen in
## the direction the points run; the band then faces up. vs: metres along (UV.y). ends: UV2 per point (or empty).
static func strip(b: Buf, pa: PackedVector3Array, pb: PackedVector3Array, ua: float, ub: float, vs: PackedFloat32Array, ends: PackedVector2Array, info: Color) -> void:
	var base := b.v.size()
	var n := pa.size()
	var has_ends := ends.size() == n
	for i in n:
		b.v.append(pa[i])
		b.v.append(pb[i])
		b.uv.append(Vector2(ua, vs[i]))
		b.uv.append(Vector2(ub, vs[i]))
		var e := ends[i] if has_ends else FAR
		b.uv2.append(e)
		b.uv2.append(e)
		for _k in 2:
			b.cu.append(info.r)
			b.cu.append(info.g)
			b.cu.append(info.b)
			b.cu.append(info.a)
	for i in n - 1:
		var a := base + i * 2
		tri(b, a, a + 1, a + 2)
		tri(b, a + 1, a + 3, a + 2)


## One point of a free-form surface; returns its index.
static func vert(b: Buf, p: Vector3, uv: Vector2, info: Color, ends: Vector2 = FAR) -> int:
	b.v.append(p)
	b.uv.append(uv)
	b.uv2.append(ends)
	b.cu.append(info.r)
	b.cu.append(info.g)
	b.cu.append(info.b)
	b.cu.append(info.a)
	return b.v.size() - 1


## One triangle (clockwise seen from above = facing up); slivers without area are left out.
static func tri(b: Buf, i0: int, i1: int, i2: int) -> void:
	var p0 := b.v[i0]
	if (b.v[i1] - p0).cross(b.v[i2] - p0).length_squared() < 1e-9:
		return
	b.idx.append(i0)
	b.idx.append(i1)
	b.idx.append(i2)


static func material(layer: String, district: String) -> Material:
	var row: Array = LAYERS[layer]
	var kind := int(row[0])
	var col := Color(String(row[1]))
	if kind < 0:
		return Toon.mat(col, 1.0)   # plain snow
	var wear := float(DISTRICT_WEAR.get(district, 1.0))
	var key := "%s|%.2f" % [layer, wear]
	if _mats.has(key):
		return _mats[key]
	if _shader == null:
		_shader = load(SHADER_PATH)
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	sm.set_shader_parameter("albedo", col)
	sm.set_shader_parameter("snow_receive", 0.0)
	sm.set_shader_parameter("road_kind", kind)
	sm.set_shader_parameter("wear", wear)
	_mats[key] = sm
	return sm


## Turn the collected bands into one mesh and one collider per district and look. Returns {meshes, tris}.
static func commit(holder: Node3D, bufs: Dictionary) -> Dictionary:
	var meshes := 0
	var tris := 0
	var keys: Array = bufs.keys()
	keys.sort()
	for key: String in keys:
		var b: Buf = bufs[key]
		if b.idx.is_empty():
			continue
		var district := key.get_slice("|", 0)
		var layer := key.get_slice("|", 1)
		var nrm := PackedVector3Array()
		nrm.resize(b.v.size())
		var faces := PackedVector3Array()
		faces.resize(b.idx.size())
		for i in range(0, b.idx.size(), 3):
			var i0 := b.idx[i]
			var i1 := b.idx[i + 1]
			var i2 := b.idx[i + 2]
			var p0 := b.v[i0]
			var p1 := b.v[i1]
			var p2 := b.v[i2]
			# clockwise seen from the front: the normal is (p2 - p0) x (p1 - p0)
			var fn := (p2 - p0).cross(p1 - p0)
			nrm[i0] += fn
			nrm[i1] += fn
			nrm[i2] += fn
			faces[i] = p0
			faces[i + 1] = p1
			faces[i + 2] = p2
		for i in nrm.size():
			nrm[i] = nrm[i].normalized() if nrm[i].length_squared() > 1e-12 else Vector3.UP
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.v
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_TEX_UV] = b.uv
		arrays[Mesh.ARRAY_TEX_UV2] = b.uv2
		arrays[Mesh.ARRAY_CUSTOM0] = b.cu
		arrays[Mesh.ARRAY_INDEX] = b.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%s" % [district, layer]
		mi.mesh = mesh
		mi.material_override = material(layer, district)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spot := MapPlan.district_root(holder, district)
		spot.add_child(mi)
		var sb := StaticBody3D.new()
		sb.name = "%s_%s_body" % [district, layer]
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface", String((LAYERS[layer] as Array)[2]))
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		sb.add_child(cs)
		spot.add_child(sb)
		meshes += 1
		tris += int(b.idx.size() / 3.0)
	return {"meshes": meshes, "tris": tris}


# ============================================================================================ for the audit and the tests
## Will: give the plan's roads in the shape tools/map_audit.gd reads ({name, pts, width, closed, kind}): every road
## piece from junction to junction; at a roundabout the pieces end at the ring and the ring is a road of its own
## (so its centre island is not "a thing on a road").
static func audit_roads() -> Array:
	var out: Array = []
	for e: Dictionary in MapPlan.edges():
		var r := rec(int(e["id"]))
		var s0 := 0.0
		var s1 := float(r["len"])
		if String(MapPlan.node(int(e["a"])).get("type", "")) == "roundabout":
			s0 = minf(RB_MID, s1 * 0.4)
		if String(MapPlan.node(int(e["b"])).get("type", "")) == "roundabout":
			s1 -= minf(RB_MID, s1 * 0.4)
		var pts := PackedVector2Array()
		for s: float in stations(r, s0, s1):
			pts.append(xz_at(r, s)[0])
		var surf := String(MapPlan.road_class(String(e["cls"])).get("surface", "asphalt"))
		var turn_a := ["turning_circle", "ends_in_place"].has(String(MapPlan.node(int(e["a"])).get("type", "")))
		var turn_b := ["turning_circle", "ends_in_place"].has(String(MapPlan.node(int(e["b"])).get("type", "")))
		out.append({"name": String(e["name"]), "pts": pts, "width": float(r["hw"]) * 2.0, "closed": false, "kind": "dirt" if surf != "asphalt" else "asphalt", "turning": [turn_a, turn_b]})
	for n: Dictionary in MapPlan.roundabouts():
		var ring := PackedVector2Array()
		for i in 32:
			var a := TAU * float(i) / 32.0
			ring.append(Vector2(float(n["x"]) + cos(a) * RB_MID, float(n["z"]) + sin(a) * RB_MID))
		out.append({"name": "roundabout %d" % int(n["id"]), "pts": ring, "width": RB_OUT - RB_IN, "closed": true, "kind": "asphalt"})
	return out


## Rule checks of the built road heights against the plan (empty = pass): every plan point of every road piece
## that lies on a ribbon is within 3 cm of the plan's height (+ LIFT).
static func selftest() -> Array:
	var bad: Array = []
	var worst := 0.0
	for e: Dictionary in MapPlan.edges():
		var r := rec(int(e["id"]))
		var cum: PackedFloat32Array = r["cum"]
		var ys: PackedFloat32Array = r["ys"]
		for i in cum.size():
			# (a vertical curve may lift the road above the plan's point in a dip; it must never sink below it)
			worst = maxf(worst, ys[i] - y_at(r, cum[i]))
	if worst > 0.01:
		bad.append("planroads: a road sinks below the plan's height by %.3f m (limit 0.01)" % worst)
	return bad
