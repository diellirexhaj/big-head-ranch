class_name TrafficLights
extends Node3D
## Traffic lights at the busy crossings (downtown New Evergreen, the old town main street, where a
## neighbourhood street meets a main road).
## - Which junctions get lights is worked out from the lane graph, so every PC picks the same ones.
## - The colour is a pure function of the shared game clock: phase(junction, axis, t). Nothing is sent
##   over the network and a friend who joins late sees the same colours at once.
## - Opposite arms share a phase: green -> amber -> all red -> the crossing road green -> amber -> all red.
##   In the rush hours the main road gets a longer green (the cycle stays the same length).
## - Town cars stop at the line on red (and on amber when they can still stop), go on green, never
##   block the box (they need room after the junction, see TrafficCar._room). Players may run a red.
## Drawing: every pole, arm and housing is one batched mesh; the lamps are 6 MultiMeshes (3 colours,
## lit / dim), so all lights together cost about 7 draw calls.

const PlanLanes := preload("res://scripts/mapplan/plan_lanes.gd")   # --- mape seat --- lanes of the new map
const GREEN := 0
const AMBER := 1
const RED := 2
const GREEN_T := 14.0      # game minutes (= real seconds by day) of green per road
const AMBER_T := 3.0
const ALL_RED_T := 2.0
const RUSH_GREEN := 5.0    # in a full rush the main road gets this much more green, the side road less
const CYCLE := 2.0 * GREEN_T + 2.0 * (AMBER_T + ALL_RED_T)
const MAX_LIGHTS := 10
const SPACING := 35.0      # metres between two junctions with lights at least
const POLE_H := 5.6
const HEAD_Y := 5.0        # centre of the lamp housing over the lane

static var junctions: PackedInt32Array = PackedInt32Array()   # junction ids with lights
static var axis_of: Dictionary = {}     # incoming lane id -> 0 (main road) or 1 (crossing road)
static var t_override := NAN            # tests: force the light clock (game minutes)
# --- mape seat --- new map: the lights stand at the plan's signal junctions, each with times that suit it:
# junction id -> [green of the main road (s), green of the crossing road, extra for the main road in a full rush,
# when in the cycle its main road turns green (s)]. Both greens always add up to 2 x GREEN_T.
static var plan_times: Dictionary = {}
const WAVE_V := 11.0       # a car driving east down Main Street at this speed meets one green light after another
# --- end mape seat ---

var _lamps: Array = []      # [lane id, lamp Transform3D for red, amber, green]
var _mm: Array = []         # [colour][lit 0 / dim 1] -> MultiMesh
var _last := PackedByteArray()
var _tick := 0.0
var _log_t := -1.0


# ======================================================================== which junctions
static func pick() -> void:
	junctions = PackedInt32Array()
	axis_of.clear()
	plan_times.clear()
	if MapPlan.on():   # --- mape seat ---
		_pick_plan()
		return
	var bridges: Array = []
	if RiversExt.ON:
		for c in RiversExt.crossings():
			bridges.append((c as Dictionary)["pos"])
	var cands: Array = []
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.edges.size() < 3 or j.edges.size() > 4 or j.ins.size() < 3:
			continue
		var near_bridge := false
		for b in bridges:
			if j.pos.distance_to(b) < 28.0:
				near_bridge = true
		if near_bridge:
			continue
		var score := 0
		if CityExt.ON and CityPlan.ZONE.grow(4.0).has_point(j.pos):
			score += 100
		if MapBuilder.TOWN.grow(10.0).has_point(j.pos):
			score += 60
		var top := 0
		var low := 9
		for a in j.ins:
			top = maxi(top, (TrafficGraph.segs[a] as TrafficGraph.Seg).prio)
			low = mini(low, (TrafficGraph.segs[a] as TrafficGraph.Seg).prio)
		if top == 2 and low >= 1:
			score += 40   # a street meets the main road or the ring road
		if j.edges.size() == 4:
			score += 10
		if score >= 40:
			cands.append([score, j.id])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1])))
	for c in cands:
		if junctions.size() >= MAX_LIGHTS:
			break
		var j: TrafficGraph.Junction = TrafficGraph.nodes[int(c[1])]
		var ok := true
		for k in junctions:
			if (TrafficGraph.nodes[k] as TrafficGraph.Junction).pos.distance_to(j.pos) < SPACING:
				ok = false
		if ok:
			junctions.append(j.id)
			_axes(j)


## --- mape seat --- New map: every junction the plan calls a signal gets lights. Two main roads share the time
## evenly; where a street crosses a main road the main road gets the longer green; in the rush hours the main road
## gets more still. The lights along a road turn green one after the other (a green wave going east and south).
static func _pick_plan() -> void:
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.kind != PlanLanes.KIND_SIGNAL or j.ins.size() < 3:
			continue
		junctions.append(j.id)
		_axes(j)
		var top := [0, 0]
		for a in j.ins:
			var ax := int(axis_of[a])
			top[ax] = maxi(int(top[ax]), (TrafficGraph.segs[a] as TrafficGraph.Seg).prio)
		var g0 := GREEN_T
		var extra := 3.0
		if int(top[0]) > int(top[1]):
			g0 = GREEN_T + 4.0        # a street crosses a main road
			extra = 2.0
		elif j.ins.size() == 3:
			g0 = GREEN_T + 2.0        # a main road ends at a main road: the through road a little longer
		plan_times[j.id] = [g0, 2.0 * GREEN_T - g0, extra, fposmod((j.pos.x + j.pos.y * 0.6) / WAVE_V, CYCLE)]


## Opposite arms share a phase. Axis 0 = the main road (highest class, then fastest).
static func _axes(j: TrafficGraph.Junction) -> void:
	var ref := -1
	var best := -1.0
	for a in j.ins:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[a]
		var sc := float(sg.prio) * 1000.0 + sg.limit * 10.0 + (0.0 if sg.minor else 5.0)
		if sc > best:
			best = sc
			ref = a
	var rd := _arm_dir(ref)
	for a in j.ins:
		axis_of[a] = 0 if absf(_arm_dir(a).dot(rd)) > 0.6 else 1


static func _arm_dir(lane: int) -> Vector2:
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	return (sg.pts[sg.pts.size() - 1] - sg.pts[sg.pts.size() - 2]).normalized()


# ======================================================================== the colours
## The shared light clock: game minutes since day 1 (synced by the host every few seconds).
static func now() -> float:
	if not is_nan(t_override):
		return t_override
	if TrafficCar.fast or not Game.active:
		return 720.0 + TrafficCar._sim_t   # tests / fast-forward: the traffic's own clock
	return float(Game.day - 1) * 1440.0 + Game.minutes


## Colour of `axis` (0 main, 1 crossing) at junction `jid` at light-clock time t. Pure: same inputs,
## same answer on every PC.
static var _rush_t := NAN
static var _rush_r := 0.0


static func phase(jid: int, axis: int, t: float) -> int:
	if t != _rush_t:   # (many lights are asked at the same clock reading)
		_rush_t = t
		_rush_r = absf(TrafficCar.rush_at(fposmod(t / 60.0, 24.0)))
	var r := _rush_r
	var g0 := GREEN_T + RUSH_GREEN * r
	var g1 := GREEN_T - RUSH_GREEN * r
	var u := 0.0
	var pt: Variant = plan_times.get(jid) if not plan_times.is_empty() else null
	if pt != null:   # --- mape seat --- this junction's own times
		g0 = float(pt[0]) + float(pt[2]) * r
		g1 = float(pt[1]) - float(pt[2]) * r
		u = fposmod(t - float(pt[3]), CYCLE)
	else:
		u = fposmod(t + float(jid) * 7.3, CYCLE)
	var a_end := g0 + AMBER_T
	var b_start := a_end + ALL_RED_T
	var b_end := b_start + g1 + AMBER_T
	if axis == 0:
		if u < g0:
			return GREEN
		if u < a_end:
			return AMBER
		return RED
	if u >= b_start and u < b_start + g1:
		return GREEN
	if u >= b_start + g1 and u < b_end:
		return AMBER
	return RED


## The light a car on incoming lane `lane` sees right now; -1 = no light there.
static func state(lane: int) -> int:
	if not axis_of.has(lane):
		return -1
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	return phase(sg.node, int(axis_of[lane]), now())


## Same at light-clock time `t` (a round of junction decisions reads the clock once).
static func state_at(lane: int, t: float) -> int:
	var ax: Variant = axis_of.get(lane)
	if ax == null:
		return -1
	return phase((TrafficGraph.segs[lane] as TrafficGraph.Seg).node, int(ax), t)


static func has_light(jid: int) -> bool:
	return junctions.has(jid)


static func describe() -> String:
	var out := PackedStringArray()
	for k in junctions:
		var j: TrafficGraph.Junction = TrafficGraph.nodes[k]
		var arms := PackedStringArray()
		for a in j.ins:
			var sg: TrafficGraph.Seg = TrafficGraph.segs[a]
			var p := sg.pts[sg.pts.size() - 1]
			arms.append("stop line (%.1f, %.1f) axis %d" % [p.x, p.y, int(axis_of.get(a, -1))])
		out.append("J%d (%.0f, %.0f) %d arms: %s" % [k, j.pos.x, j.pos.y, j.edges.size(), ", ".join(arms)])
	return "\n".join(out)


# ======================================================================== drawing
static func spawn(parent: Node3D) -> TrafficLights:
	var tl := TrafficLights.new()
	tl.name = "TrafficLights"
	parent.add_child(tl)
	tl._build()
	if Net.is_host() and not TrafficCar.fast:
		print("[traffic] %d junctions with traffic lights:
%s" % [junctions.size(), describe()])
	return tl


func _build() -> void:
	var iron := Color("#2b3036")
	var housing := Color("#1f2a24")
	var snow := Color("#f4f7fb")
	var st := Props.vc_begin()
	_lamps.clear()
	for k in junctions:
		var j: TrafficGraph.Junction = TrafficGraph.nodes[k]
		for a in j.ins:
			var sg: TrafficGraph.Seg = TrafficGraph.segs[a]
			var d2 := _arm_dir(a)
			var stop := sg.pts[sg.pts.size() - 1]
			var right := Vector2(-d2.y, d2.x)
			var kerb := maxf(1.2, sg.width * 0.5 - TrafficGraph.LANE + 0.55)
			if MapPlan.on():
				# --- mape seat --- new map: the light stands where the cars stop (before the zebra), on the kerb
				var at := TrafficGraph.pos(a, sg.length - TrafficCar.line_stop(a) + TrafficCar.HALF + 0.9)
				stop = Vector2(at.x, at.z)
				kerb = sg.width * 0.5 - sg.off + 0.7
			var pole2 := stop + right * kerb
			var y0 := MapBuilder.height(pole2.x, pole2.y)
			var ly := MapBuilder.height(stop.x, stop.y)
			if MapPlan.on():
				y0 = MapPlan.height(pole2.x, pole2.y)
				ly = MapPlan.surface_height(stop.x, stop.y)
			var base := Vector3(pole2.x, y0, pole2.y)
			var d := Vector3(d2.x, 0, d2.y)
			var face := Basis.looking_at(d, Vector3.UP)   # -z of this basis points along the traffic
			# pole, arm out over the lane, housing facing the cars that come
			Props.vc_box(st, Vector3(0.2, POLE_H, 0.2), Transform3D(Basis(), base + Vector3(0, POLE_H * 0.5, 0)), iron)
			Props.vc_box(st, Vector3(0.3, 0.12, 0.3), Transform3D(Basis(), base + Vector3(0, POLE_H + 0.04, 0)), snow)
			var head := Vector3(stop.x, ly + HEAD_Y, stop.y)
			Props.vc_beam(st, base + Vector3(0, POLE_H - 0.15, 0), Vector3(head.x, base.y + POLE_H - 0.15, head.z), 0.12, iron)
			Props.vc_box(st, Vector3(0.05, base.y + POLE_H - 0.15 - head.y - 0.55, 0.05), Transform3D(Basis(), Vector3(head.x, (base.y + POLE_H - 0.15 + head.y + 0.55) * 0.5, head.z)), iron)
			# one head over the lane, one on the pole at the right-hand side of the approach
			_head(st, a, Transform3D(face, head), housing, snow)
			var side := Vector3(pole2.x, y0 + 3.1, pole2.y) - Vector3(right.x, 0, right.y) * 0.3
			_head(st, a, Transform3D(face, side), housing, snow)
	if not _lamps.is_empty():
		Props.vc_commit(st, self, 0.0, 0.0 if MapPlan.on() else 300.0, true)   # --- mape seat --- new map: the lights of the whole region are one mesh, so no draw distance (it is measured to the middle of the mesh)
	# lamps: one MultiMesh per colour, lit and dim
	var cols := [Color("#ff3b2f"), Color("#ffb21e"), Color("#36e070")]
	var sphere := SphereMesh.new()
	sphere.radius = 0.15
	sphere.height = 0.3
	sphere.radial_segments = 10
	sphere.rings = 5
	_mm.clear()
	for ci in 3:
		var pair: Array = []
		for lit in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = sphere
			mm.instance_count = _lamps.size()
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = Toon.mat(cols[ci], 0.0, 4.5) if lit == 0 else Toon.mat((cols[ci] as Color).darkened(0.8), 0.0, 0.0)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 0.0 if MapPlan.on() else 300.0   # --- mape seat --- (see above)
			add_child(mmi)
			pair.append(mm)
		_mm.append(pair)
	_last = PackedByteArray()
	_last.resize(_lamps.size())
	_last.fill(255)
	_refresh()


## A signal head: dark backplate, housing, three 30 cm lenses with a hood over each, snow on top.
func _head(st: SurfaceTool, lane: int, hx: Transform3D, housing: Color, snow: Color) -> void:
	Props.vc_box(st, Vector3(0.86, 1.72, 0.04), hx * Transform3D(Basis(), Vector3(0, 0, -0.2)), Color("#121417"))   # backplate
	Props.vc_box(st, Vector3(0.52, 1.42, 0.36), hx, housing)
	Props.vc_box(st, Vector3(0.62, 0.1, 0.46), hx * Transform3D(Basis(), Vector3(0, 0.76, 0)), snow)   # snow cap
	var lamps: Array = [lane]
	for i in 3:
		var ly2 := 0.44 - 0.44 * float(i)
		# hood over each lens, sticking out toward the cars
		Props.vc_box(st, Vector3(0.4, 0.05, 0.3), hx * Transform3D(Basis(), Vector3(0, ly2 + 0.19, 0.3)), housing)
		lamps.append(hx * Transform3D(Basis(), Vector3(0, ly2, 0.17)))
	_lamps.append(lamps)


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.15:
		return
	_tick = 0.0
	_refresh()
	# a line in the log every 15 game minutes, so two PCs can be compared
	if not junctions.is_empty():
		var t := now()
		var slot := floorf(t / 15.0)
		if slot != _log_t:
			_log_t = slot
			print("[traffic] light J%d at day %d %02d:%02d = main %s, crossing %s" % [junctions[0], Game.day, int(Game.minutes / 60.0) % 24, int(Game.minutes) % 60,
				["green", "amber", "red"][phase(junctions[0], 0, t)], ["green", "amber", "red"][phase(junctions[0], 1, t)]])


func _refresh() -> void:
	var zero := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in _lamps.size():
		var l: Array = _lamps[i]
		var st := state(int(l[0]))
		if st < 0 or _last[i] == st:
			continue
		_last[i] = st
		for ci in 3:
			var on := (ci == 0 and st == RED) or (ci == 1 and st == AMBER) or (ci == 2 and st == GREEN)
			var xf: Transform3D = l[1 + ci]
			(_mm[ci][0] as MultiMesh).set_instance_transform(i, xf if on else zero)
			(_mm[ci][1] as MultiMesh).set_instance_transform(i, zero if on else xf)
