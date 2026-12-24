extends RefCounted
## Package C of the new map: what lies where roads meet (docs/full/MAP_PLAN.md 2.3).
## - an ordinary junction (signal, stop, give way, all-way stop, apron, bend) is ONE surface: every road ends at
##   its "mouth" a few metres before the junction, the surface joins the mouths with rounded kerb corners, and the
##   sidewalks run round the corners. No strips lie over each other, there is no gap and no step.
## - a turning circle is a round surface with the road flaring into it.
## - a roundabout is a ring round a raised snowy island; every road flares into the ring.
## layout(node) works out the mouths once; PlanRoads asks arm() for where its ribbon ends and what is painted there.

## (No class_name on purpose: the parts of the new map are loaded by path, see plan_world.gd.)
const Roads := preload("res://scripts/mapplan/plan_roads.gd")
const FILLET := 2.7           # kerb radius at a corner with sidewalks
const FILLET_OPEN := 5.0      # corner radius where no sidewalk runs round it
const FILLET_SMALL := 1.5     # an alley or a private drive joins
const FILLET_BEND := 9.0      # inner kerb radius where one road simply turns a corner
const OUTER_BEND := 2.0        # kerb radius on the outside of a road that turns a corner
const RB_COLS := 5             # points across a roundabout's ring and across each flare
const RB_FLARE := 6.0         # radius of the kerb where a road opens into the ring
const CIRCLE_FLARE := 3.0     # the same at a turning circle
const STUB := 16.0            # a road piece shorter than this between a junction and a mere change of road class is part of the junction
const PRIO := {"highway": 3, "main": 2, "road": 2, "street": 1, "lane": 0, "alley": -1, "drive": -1}

static var _lay: Dictionary = {}
static var _zebra: Dictionary = {}   # "node|edge" -> metres from the node to the middle of the zebra
static var _host: Dictionary = {}    # a node that is only a change of road class right next to a junction -> that junction
static var _stub: Dictionary = {}    # the short road piece between the two -> true
static var _prepared := false
static var last_stats: Dictionary = {}


## Forget everything worked out (tests; a new plan).
static func reset() -> void:
	_lay = {}
	_zebra = {}
	_host = {}
	_stub = {}
	_prepared = false


# ============================================================================================ layout
## Will: give the worked-out shape of a junction: {id, type, c (Vector2), y, district, arms: [...], corners: [...]}.
## An arm: {edge, at_a (the road piece starts here), off (metres of a swallowed stub before the piece begins),
## c, u, n (its straight line: origin, direction away from the junction, right-hand side looking away), hw, walk,
## cls, name, ang, setback (metres from the junction to the mouth), s_mouth (the same along its own road piece),
## mc (middle of the mouth), zebra (metres from the junction to the middle of its zebra, -1: none),
## stop (0 none, 1 stop line, 2 give-way line), arrows, dy (how far the mouth lies above the plan), open}.
static func layout(nid: int) -> Dictionary:
	if _lay.has(nid):
		return _lay[nid]
	_prepare()
	var n := MapPlan.node(nid)
	var out := {"id": nid, "type": String(n.get("type", "")), "c": Vector2(float(n.get("x", 0.0)), float(n.get("z", 0.0))), "y": float(n.get("y", 0.0)), "arms": [], "corners": [], "district": ""}
	_lay[nid] = out
	if n.is_empty():
		return out
	if _host.has(nid):
		out["type"] = "swallowed"
		return out
	var c: Vector2 = out["c"]
	var arms: Array = []
	var seen: Dictionary = {}
	for ev: Variant in n["arms"]:
		var eid := int(ev)
		if seen.has(eid):
			continue
		seen[eid] = true
		var e := MapPlan.edge(eid)
		for at_a: bool in [true, false]:
			if int(e["a" if at_a else "b"]) != nid:
				continue
			var use := eid
			var use_a := at_a
			var off := 0.0
			if _stub.has(eid):
				# the stub leads to a node that only changes the road class: the road beyond it is this junction's arm
				var far := int(e["b" if at_a else "a"])
				for ev2: Variant in MapPlan.node(far)["arms"]:
					if int(ev2) != eid:
						use = int(ev2)
				use_a = int(MapPlan.edge(use)["a"]) == far
				off = float(Roads.rec(eid)["len"])
			var e2 := MapPlan.edge(use)
			var r := Roads.rec(use)
			var a := {"edge": use, "at_a": use_a, "off": off, "c": c, "hw": float(r["hw"]), "walk": float(r["walk"]), "cls": String(e2["cls"]),
				"name": String(e2["name"]), "district": String(e2["district"]), "len": float(r["len"]), "setback": 0.0, "s_mouth": 0.0, "mc": c,
				"zebra": float(_zebra.get("%d|%d" % [nid, use], -1.0)), "stop": 0, "arrows": false, "dy": 0.0, "open": false, "rf": 0.0, "alpha": 0.0}
			_aim(a, off)
			a["c"] = c
			arms.append(a)
	arms.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["ang"]) < float(q["ang"]))
	out["arms"] = arms
	# the district the junction is drawn with: that of its biggest road
	var best := -99999
	for a: Dictionary in arms:
		var pr := int(PRIO.get(String(a["cls"]), 0)) * 1000 - int(a["edge"])
		if pr > best:
			best = pr
			out["district"] = String(a["district"])
	var type := String(out["type"])
	if type == "roundabout" and arms.size() >= 2:
		_lay_roundabout(out)
	elif type == "turning_circle" and arms.size() == 1:
		_lay_circle(out)
	elif arms.size() >= 2:
		_lay_cross(out)
	else:
		for a: Dictionary in arms:
			a["open"] = true   # the road ends in a place: no junction mouth, nothing painted
	return out


## Will: give one arm of a junction: the end of road piece `eid` at node `nid` ({} if it does not end there).
static func arm(nid: int, eid: int) -> Dictionary:
	_prepare()
	if _host.has(nid):
		nid = int(_host[nid])
	for a: Dictionary in layout(nid)["arms"]:
		if int(a["edge"]) == eid:
			return a
	return {}


## Will: say whether a road piece is a short stub inside a junction (it gets no ribbon of its own).
static func is_stub(eid: int) -> bool:
	_prepare()
	return _stub.has(eid)


## Will: give how far before the junction the lane of a road piece stops (metres from the junction's middle to
## the stop line), for the traffic builder. 0 when nothing stops there.
static func stop_distance(nid: int, eid: int) -> float:
	var a := arm(nid, eid)
	if a.is_empty() or int(a["stop"]) == 0:
		return 0.0
	if float(a["zebra"]) > 0.0:
		return maxf(float(a["zebra"]), float(a["setback"]) + 1.6) + 2.15
	return float(a["setback"]) + 0.95


static func _prepare() -> void:
	if _prepared:
		return
	_prepared = true
	for z: Dictionary in MapPlan.crossings():
		var n := MapPlan.node(int(z["node"]))
		if n.is_empty():
			continue
		_zebra["%d|%d" % [int(z["node"]), int(z["edge"])]] = Vector2(float(z["x"]) - float(n["x"]), float(z["z"]) - float(n["z"])).length()
	for e: Dictionary in MapPlan.edges():
		if float(e["len"]) >= STUB:
			continue
		var na := MapPlan.node(int(e["a"]))
		var nb := MapPlan.node(int(e["b"]))
		var bend_a := String(na["type"]) == "bend" and (na["arms"] as Array).size() == 2
		var bend_b := String(nb["type"]) == "bend" and (nb["arms"] as Array).size() == 2
		if bend_a and not bend_b:
			_host[int(na["id"])] = int(nb["id"])
			_stub[int(e["id"])] = true
		elif bend_b and not bend_a:
			_host[int(nb["id"])] = int(na["id"])
			_stub[int(e["id"])] = true


## Point and direction (away from the junction) of an arm's centre line `d` metres from the junction.
static func arm_xz(a: Dictionary, d: float) -> Array:
	var r := Roads.rec(int(a["edge"]))
	var at_a := bool(a["at_a"])
	var pd := Roads.xz_at(r, Roads.s_from(r, at_a, maxf(d - float(a["off"]), 0.0)))
	var dir: Vector2 = pd[1]
	return [pd[0], dir if at_a else -dir]


## Set an arm's straight line from its real centre line `d` metres out (roads curve: the mouth must fit the ribbon).
static func _aim(a: Dictionary, d: float) -> void:
	var pd := arm_xz(a, d)
	var u: Vector2 = pd[1]
	a["u"] = u
	a["n"] = Vector2(-u.y, u.x)
	a["ang"] = atan2(u.y, u.x)
	a["mc"] = pd[0]
	a["c"] = (pd[0] as Vector2) - u * d
	a["s_mouth"] = maxf(d - float(a["off"]), 0.0)


## Height of an arm's road surface `d` metres from the junction (the plan's height + LIFT + the arm's blend).
static func arm_y(a: Dictionary, d: float) -> float:
	var r := Roads.rec(int(a["edge"]))
	var y := Roads.y_at(r, Roads.s_from(r, bool(a["at_a"]), maxf(d - float(a["off"]), 0.0))) + Roads.LIFT
	var dy := float(a["dy"])
	if dy != 0.0:
		y += dy * (1.0 - smoothstep(0.0, 26.0, d - float(a["setback"])))
	return y


## Where two straight lines meet: metres along the first (x) and along the second (y) from their start points.
static func _meet(pa: Vector2, da: Vector2, pb: Vector2, db: Vector2) -> Vector2:
	var rhs := pb - pa
	var det := -(da.x * db.y - da.y * db.x)
	if absf(det) < 0.0001:
		return Vector2.ZERO
	return Vector2((-rhs.x * db.y + db.x * rhs.y) / det, (da.x * rhs.y - da.y * rhs.x) / det)


static func _lay_cross(out: Dictionary) -> void:
	var arms: Array = out["arms"]
	var m := arms.size()
	var type := String(out["type"])
	for a: Dictionary in arms:
		var lim := float(a["off"]) + float(a["len"]) * 0.45
		if float(a["zebra"]) > 0.0:
			lim = minf(lim, float(a["zebra"]) - 1.8)
		a["lim"] = lim
	# the mouths: worked out on straight lines, then the lines are laid on the real (curving) roads and worked out again
	for _pass in 3:
		for a: Dictionary in arms:
			a["setback"] = 0.0
		_corners(out, true)
		for k in m:
			var a: Dictionary = arms[k]
			if float(a["setback"]) <= 0.0:
				# no corner on either side (a change of road class): a short piece where the width changes
				var other: Dictionary = arms[(k + 1) % m]
				a["setback"] = minf(3.0 + absf(float(a["hw"]) - float(other["hw"])) * 2.0, float(a["lim"]))
			a["setback"] = maxf(float(a["setback"]), float(a["off"]) + 0.5)
			_aim(a, float(a["setback"]))
	_corners(out, false)
	# who stops
	var top := -9
	for a: Dictionary in arms:
		top = maxi(top, int(PRIO.get(String(a["cls"]), 0)))
	var stem := -1
	if type == "t_give_way" and m == 3:
		# the two arms that lie most nearly in one line are the through road; the third gives way
		var best := -2.0
		for k in m:
			var u0: Vector2 = arms[(k + 1) % m]["u"]
			var u1: Vector2 = arms[(k + 2) % m]["u"]
			if -u0.dot(u1) > best:
				best = -u0.dot(u1)
				stem = k
	for k in m:
		var a: Dictionary = arms[k]
		var pr := int(PRIO.get(String(a["cls"]), 0))
		if pr < 0 or String(MapPlan.road_class(String(a["cls"])).get("surface", "asphalt")) != "asphalt":
			continue   # nothing is painted on dirt, gravel and alleys
		match type:
			"signal":
				a["stop"] = 1
				a["arrows"] = String(a["cls"]) == "main"
			"all_way_stop":
				a["stop"] = 1
			"stop_side_road":
				if pr < top:
					a["stop"] = 1
			"t_give_way":
				if pr < top or (k == stem and pr == top):
					a["stop"] = 2


## The corners between neighbouring arms (clockwise). grow: also push the mouths out to where the corners end.
static func _corners(out: Dictionary, grow: bool) -> void:
	var arms: Array = out["arms"]
	var m := arms.size()
	var corners: Array = []
	corners.resize(m)
	# inner corners first: they decide where the mouths are
	for k in m:
		var a: Dictionary = arms[k]
		var b: Dictionary = arms[(k + 1) % m]
		var phi := fposmod(float(b["ang"]) - float(a["ang"]), TAU)
		corners[k] = {"kind": "join", "phi": phi}
		if phi > deg_to_rad(15.0) and phi < deg_to_rad(165.0):
			var ts := _meet((a["c"] as Vector2) + (a["n"] as Vector2) * float(a["hw"]), a["u"], (b["c"] as Vector2) - (b["n"] as Vector2) * float(b["hw"]), b["u"])
			# (with sidewalks the kerb radius is a little more than the wider sidewalk, so its back corner stays inside the corner)
			var r := maxf(FILLET, maxf(float(a["walk"]), float(b["walk"])) + 0.3)
			if float(a["walk"]) <= 0.0 or float(b["walk"]) <= 0.0:
				r = FILLET_OPEN
			if m == 2 and (float(a["walk"]) <= 0.0 or float(b["walk"]) <= 0.0):
				# (a country road turns in a wide sweep; a town street turns at an ordinary kerbed corner, so its
				# sidewalk stays inside the plan's corridor, where the lots begin)
				r = FILLET_BEND
			if int(PRIO.get(String(a["cls"]), 0)) < 0 or int(PRIO.get(String(b["cls"]), 0)) < 0:
				r = FILLET_SMALL
			var tn := tan(phi * 0.5)
			r = clampf(minf((float(a["lim"]) - ts.x) * tn, (float(b["lim"]) - ts.y) * tn), 0.3, r)
			if not grow:
				# the mouths stand now: the arc must end before them on both roads (else it would not meet their kerbs)
				var fit := minf((float(a["setback"]) - ts.x) * tn, (float(b["setback"]) - ts.y) * tn)
				if fit < 0.2:
					continue
				r = minf(r, fit)
			corners[k] = {"kind": "fillet", "t": ts.x, "t2": ts.y, "r": r, "tl": r / tn, "phi": phi}
			if grow:
				a["setback"] = maxf(float(a["setback"]), ts.x + r / tn)
				b["setback"] = maxf(float(b["setback"]), ts.y + r / tn)
	# outer corners (the outside of a bend): the biggest arc that fits between the two mouths
	if not grow:
		for k in m:
			var a: Dictionary = arms[k]
			var b: Dictionary = arms[(k + 1) % m]
			var phi := float(corners[k]["phi"])
			if phi > deg_to_rad(195.0) and phi < deg_to_rad(345.0):
				var ts := _meet((a["c"] as Vector2) + (a["n"] as Vector2) * float(a["hw"]), a["u"], (b["c"] as Vector2) - (b["n"] as Vector2) * float(b["hw"]), b["u"])
				var tn := tan((phi - PI) * 0.5)
				var r := minf(float(a["setback"]) - ts.x, float(b["setback"]) - ts.y) / tn
				if m == 2:
					# a road that turns a corner keeps the plan's full corridor on the outside: only the tip is rounded
					r = minf(r, OUTER_BEND)
				if r > 0.5:
					corners[k] = {"kind": "outer", "t": ts.x, "t2": ts.y, "r": r, "tl": r * tn, "phi": phi}
	out["corners"] = corners


static func _lay_circle(out: Dictionary) -> void:
	var a: Dictionary = out["arms"][0]
	var c: Vector2 = out["c"]
	var radius := 11.0
	for ci: Dictionary in MapPlan.circles():
		if Vector2(float(ci["x"]), float(ci["z"])).distance_to(c) < 1.0:
			radius = float(ci["r"])
	var rf := CIRCLE_FLARE
	var df := radius + rf
	var lat := float(a["hw"]) + rf
	out["R"] = radius
	out["rf"] = rf
	out["alpha"] = asin(clampf(lat / df, 0.0, 0.95))
	a["setback"] = minf(sqrt(maxf(df * df - lat * lat, 1.0)), float(a["len"]) * 0.6)
	_aim(a, float(a["setback"]))
	a["open"] = true


static func _lay_roundabout(out: Dictionary) -> void:
	var arms: Array = out["arms"]
	var m := arms.size()
	# how wide every road opens into the ring; neighbours that would run into each other open less
	for a: Dictionary in arms:
		a["rf"] = RB_FLARE
	for _pass in 12:
		var clash := false
		for k in m:
			var a: Dictionary = arms[k]
			var b: Dictionary = arms[(k + 1) % m]
			var gap := fposmod(float(b["ang"]) - float(a["ang"]), TAU)
			var need := _rb_alpha(a) + _rb_alpha(b) + deg_to_rad(1.5)
			if need > gap and (float(a["rf"]) > 0.3 or float(b["rf"]) > 0.3):
				a["rf"] = maxf(0.3, float(a["rf"]) * 0.7)
				b["rf"] = maxf(0.3, float(b["rf"]) * 0.7)
				clash = true
		if not clash:
			break
	for a: Dictionary in arms:
		var df := Roads.RB_OUT + float(a["rf"])
		var lat := float(a["hw"]) + float(a["rf"])
		a["alpha"] = _rb_alpha(a)
		a["setback"] = maxf(minf(sqrt(maxf(df * df - lat * lat, 1.0)), float(a["off"]) + float(a["len"]) * 0.45), float(a["off"]) + 0.5)
		_aim(a, float(a["setback"]))
	# the ring lies in one plane, as near as can be to the heights the roads arrive with
	var sxx := 1.0
	var szz := 1.0
	var sxz := 0.0
	var sx := 0.0
	var sz := 0.0
	var s1 := 1.0
	var sxy := 0.0
	var szy := 0.0
	var sy := 0.0   # heights are taken relative to the node (keeps the numbers small)
	var c: Vector2 = out["c"]
	for a: Dictionary in arms:
		for d: float in [Roads.RB_OUT, float(a["setback"])]:
			var q: Vector2 = (arm_xz(a, d)[0] as Vector2) - c
			var y := arm_y(a, d) - Roads.LIFT - float(out["y"])
			sxx += q.x * q.x
			szz += q.y * q.y
			sxz += q.x * q.y
			sx += q.x
			sz += q.y
			s1 += 1.0
			sxy += q.x * y
			szy += q.y * y
			sy += y
	var sol := Basis(Vector3(sxx, sxz, sx), Vector3(sxz, szz, sz), Vector3(sx, sz, s1)).inverse() * Vector3(sxy, szy, sy)
	out["gx"] = sol.x
	out["gz"] = sol.y
	out["y0"] = float(out["y"]) + sol.z
	for a: Dictionary in arms:
		var q: Vector2 = (a["mc"] as Vector2) - c
		var plane := float(out["y0"]) + sol.x * q.x + sol.y * q.y
		a["dy"] = 0.0 if Roads.FOLLOW_SURFACE else plane - (arm_y(a, float(a["setback"])) - Roads.LIFT)
		if String(MapPlan.road_class(String(a["cls"])).get("surface", "asphalt")) == "asphalt":
			a["stop"] = 2   # give way to the ring
	out["corners"] = []


static func _rb_alpha(a: Dictionary) -> float:
	return asin(clampf((float(a["hw"]) + float(a["rf"])) / (Roads.RB_OUT + float(a["rf"])), 0.0, 0.95))


# ============================================================================================ the builder
## Will: build every junction surface, turning circle and roundabout of the plan under `root` (one node
## "PlanJunctions"). Call once, on every PC, after or before Roads.build (they do not depend on each other).
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	var bufs: Dictionary = {}
	var count := {"cross": 0, "circle": 0, "roundabout": 0}
	for n: Dictionary in MapPlan.nodes():
		if not Roads.wanted_point(float(n["x"]), float(n["z"])):
			continue
		var lay := layout(int(n["id"]))
		var arms: Array = lay["arms"]
		var type := String(lay["type"])
		if type == "roundabout" and arms.size() >= 2:
			_build_roundabout(lay, bufs)
			count["roundabout"] = int(count["roundabout"]) + 1
		elif type == "turning_circle" and arms.size() == 1:
			_build_circle(lay, bufs)
			count["circle"] = int(count["circle"]) + 1
		elif arms.size() >= 2:
			_build_cross(lay, bufs)
			count["cross"] = int(count["cross"]) + 1
	var st := Roads.commit(MapPlan.part_root(root, "PlanJunctions"), bufs)
	last_stats = {"cross": int(count["cross"]), "circles": int(count["circle"]), "roundabouts": int(count["roundabout"]), "meshes": int(st["meshes"]), "tris": int(st["tris"]),
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[planroads] junctions: %d surfaces, %d turning circles, %d roundabouts, %d meshes, %d triangles, %.0f ms" % [int(count["cross"]), int(count["circle"]), int(count["roundabout"]),
		int(st["meshes"]), int(st["tris"]), float(last_stats["ms"])])


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _surface_layer(arms: Array) -> String:
	var kinds: Dictionary = {}
	for a: Dictionary in arms:
		kinds[Roads.layer_of(String(a["cls"]), String(a["district"]))] = true
	if kinds.has("asphalt"):
		return "asphalt"
	if kinds.has("cobble"):
		return "cobble"
	return "dirt" if kinds.has("dirt") else "gravel"


# ------------------------------------------------------------------ an ordinary junction
static func _build_cross(lay: Dictionary, bufs: Dictionary) -> void:
	var arms: Array = lay["arms"]
	var m := arms.size()
	if m == 2:
		_build_through(lay, bufs)
		return
	var district := String(lay["district"])
	var hw_ref := 0.0
	var mid := Vector2.ZERO
	var mid_y := 0.0
	var lo := INF
	var hi := -INF
	for a: Dictionary in arms:
		var ya := arm_y(a, float(a["setback"]))
		hw_ref = maxf(hw_ref, float(a["hw"]))
		mid += (a["c"] as Vector2) / float(m)
		mid_y += ya / float(m)
		lo = minf(lo, ya)
		hi = maxf(hi, ya)
	var info := Color(hw_ref * 2.0, float(Roads.F_SURFACE), -1.0, -1.0)
	var b := Roads.buf_in(bufs, district, _surface_layer(arms))
	var ring: Array = []
	var ring2 := PackedVector2Array()
	for k in m:
		var a: Dictionary = arms[k]
		var nn: Vector2 = a["n"]
		var hw := float(a["hw"])
		var ya := arm_y(a, float(a["setback"]))
		var mc: Vector2 = a["mc"]
		var ra := Roads.rec(int(a["edge"]))
		var sa := Roads.s_from(ra, bool(a["at_a"]), maxf(float(a["setback"]) - float(a["off"]), 0.0))
		# (the road piece's ribbon is straight across between its two edges: the middle of the mouth lies on that
		# line too, so the seam between ribbon and junction has no step)
		var y_r := Roads.deck(ra, sa, mc - nn * hw, ya)
		var y_l := Roads.deck(ra, sa, mc + nn * hw, ya)
		for q: Array in [[mc - nn * hw, 1.0, y_r], [mc, 0.5, (y_r + y_l) * 0.5], [mc + nn * hw, 1.0, y_l]]:
			ring.append(Roads.vert(b, _v3(q[0], float(q[2])), Vector2(float(q[1]), 0.0), info))
			ring2.append(q[0])
		var path := corner_path(lay, k)
		var pp: PackedVector2Array = path["p"]
		var py: PackedFloat32Array = path["y"]
		for j in range(1, pp.size() - 1):
			ring.append(Roads.vert(b, _v3(pp[j], py[j]), Vector2(1.0, 0.0), info))
			ring2.append(pp[j])
		_band(bufs, district, path)
	# the middle of the fan: where the roads' lines meet; if the surface cannot be seen whole from there (roads that
	# bend hard right at the junction), the middle of the surface itself
	var centre := mid
	if not _sees_all(centre, ring2):
		var area := 0.0
		var cen := Vector2.ZERO
		for j in ring2.size():
			var p0 := ring2[j]
			var p1 := ring2[(j + 1) % ring2.size()]
			var w := p0.x * p1.y - p1.x * p0.y
			area += w
			cen += (p0 + p1) * w
		if absf(area) > 0.001:
			centre = cen / (3.0 * area)
		if not _sees_all(centre, ring2):
			push_warning("PlanJunctions: junction %d has a shape its surface cannot fill cleanly" % int(lay["id"]))
	# the middle: at the plan's height where the mouths agree with it, never a dent or a bump between them
	var yc := clampf(float(lay["y"]) + Roads.LIFT, minf(lo, mid_y), maxf(hi, mid_y))
	if Roads.FOLLOW_SURFACE:
		yc = MapPlan.road_height(centre.x, centre.y) + Roads.LIFT
	var nr := ring.size()
	if Roads.FOLLOW_SURFACE:
		# rings at three quarters, half and a quarter of the way in, each on the shared surface: the junction
		# follows the surface's curve where its roads blend (a plain fan would put a crease at every mouth)
		var outer: Array = ring
		for f: float in [0.75, 0.5, 0.25]:
			var inner: Array = []
			for j in nr:
				var p := centre + (ring2[j] - centre) * f
				inner.append(Roads.vert(b, _v3(p, MapPlan.road_height(p.x, p.y) + Roads.LIFT), Vector2(0.5, 0.0), info))
			for j in nr:
				var j2 := (j + 1) % nr
				Roads.tri(b, int(inner[j]), int(outer[j]), int(outer[j2]))
				Roads.tri(b, int(inner[j]), int(outer[j2]), int(inner[j2]))
			outer = inner
		ring = outer
	var ci := Roads.vert(b, _v3(centre, yc), Vector2(0.5, 0.0), info)
	for j in nr:
		Roads.tri(b, ci, int(ring[j]), int(ring[(j + 1) % nr]))


## Can every edge of a ring of points (clockwise) be seen from a point inside it?
static func _sees_all(c: Vector2, ring: PackedVector2Array) -> bool:
	for j in ring.size():
		var p := ring[j] - c
		var q := ring[(j + 1) % ring.size()] - c
		if p.x * q.y - q.x * p.y < -0.01:
			return false
	return true


## A point `f` (0..1) of the way along a line of points: Vector3(x, height, z).
static func _along(pp: PackedVector2Array, py: PackedFloat32Array, f: float) -> Vector3:
	var total := 0.0
	for i in pp.size() - 1:
		total += pp[i].distance_to(pp[i + 1])
	var want := total * clampf(f, 0.0, 1.0)
	var acc := 0.0
	for i in pp.size() - 1:
		var step := pp[i].distance_to(pp[i + 1])
		if acc + step >= want or i == pp.size() - 2:
			var t := clampf((want - acc) / maxf(step, 0.0001), 0.0, 1.0)
			var q := pp[i].lerp(pp[i + 1], t)
			return Vector3(q.x, lerpf(py[i], py[i + 1], t), q.y)
		acc += step
	return Vector3(pp[0].x, py[0], pp[0].y)


## Two roads that are really one (a bend, or a change of road class): the surface is a short ribbon from one
## mouth to the other between the two kerb lines, so a bend is a true curve and a change of width a taper.
static func _build_through(lay: Dictionary, bufs: Dictionary) -> void:
	var arms: Array = lay["arms"]
	var district := String(lay["district"])
	var hw_ref := maxf(float(arms[0]["hw"]), float(arms[1]["hw"]))
	var info := Color(hw_ref * 2.0, float(Roads.F_SURFACE), -1.0, -1.0)
	var b := Roads.buf_in(bufs, district, _surface_layer(arms))
	var path0 := corner_path(lay, 0)   # from arm 0's right-hand mouth corner to arm 1's left-hand mouth corner
	var path1 := corner_path(lay, 1)   # from arm 1's right-hand mouth corner back to arm 0's left-hand mouth corner
	_band(bufs, district, path0)
	_band(bufs, district, path1)
	# driving from arm 0's mouth to arm 1's mouth, path0 is the left kerb and path1 (backwards) the right kerb
	var lp: PackedVector2Array = path0["p"]
	var ly: PackedFloat32Array = path0["y"]
	var rp: PackedVector2Array = (path1["p"] as PackedVector2Array).duplicate()
	var ry: PackedFloat32Array = (path1["y"] as PackedFloat32Array).duplicate()
	rp.reverse()
	ry.reverse()
	var steps := maxi(2, maxi(lp.size(), rp.size()) - 1)
	var right := PackedVector3Array()
	var mid := PackedVector3Array()
	var left := PackedVector3Array()
	var vs := PackedFloat32Array()
	var acc := 0.0
	for j in steps + 1:
		var f := float(j) / float(steps)
		var l3 := _along(lp, ly, f)
		var r3 := _along(rp, ry, f)
		var m3 := (l3 + r3) * 0.5
		if Roads.FOLLOW_SURFACE:
			m3.y = MapPlan.road_height(m3.x, m3.z) + Roads.LIFT
		if j > 0:
			acc += m3.distance_to(mid[mid.size() - 1])
		right.append(r3)
		mid.append(m3)
		left.append(l3)
		vs.append(acc)
	Roads.strip(b, right, mid, 0.0, 0.5, vs, PackedVector2Array(), info)
	Roads.strip(b, mid, left, 0.5, 1.0, vs, PackedVector2Array(), info)


## The kerb line round one corner: from the right-hand mouth corner of arm k (looking away from the junction)
## clockwise to the left-hand mouth corner of the next arm. {p (x, z), y (road height there), n (outward),
## room (how far the outside may reach), o (back edge of the sidewalk), oy, walk (0: a snowy shoulder), sw}.
static func corner_path(lay: Dictionary, k: int) -> Dictionary:
	var arms: Array = lay["arms"]
	var m := arms.size()
	var a: Dictionary = arms[k]
	var b: Dictionary = arms[(k + 1) % m]
	var cn: Dictionary = lay["corners"][k]
	var ca: Vector2 = a["c"]
	var cb: Vector2 = b["c"]
	var ua: Vector2 = a["u"]
	var na: Vector2 = a["n"]
	var ub: Vector2 = b["u"]
	var nb: Vector2 = b["n"]
	var hwa := float(a["hw"])
	var hwb := float(b["hw"])
	var sba := float(a["setback"])
	var sbb := float(b["setback"])
	var wa := float(a["walk"])
	var wb := float(b["walk"])
	var both := wa > 0.0 and wb > 0.0
	var pp := PackedVector2Array()
	var py := PackedFloat32Array()
	var pn := PackedVector2Array()
	var room := PackedFloat32Array()
	var po := PackedVector2Array()
	var oy := PackedFloat32Array()
	var p_start := ca + ua * sba + na * hwa
	var y_start := arm_y(a, sba)
	var p_end := cb + ub * sbb - nb * hwb
	var y_end := arm_y(b, sbb)
	var kind := String(cn["kind"])
	if kind == "fillet" or kind == "outer":
		var r := float(cn["r"])
		var ta := float(cn["t"]) + float(cn["tl"])
		var tb := float(cn["t2"]) + float(cn["tl"])
		var phi := float(cn["phi"])
		var inner := kind == "fillet"
		# the back edge: round with the kerb when the kerb radius leaves room for it, else one sharp back corner
		var concentric := (not inner) or r - maxf(wa, wb) >= 0.6
		var to := _meet(ca + na * (hwa + wa), ua, cb - nb * (hwb + wb), ub)   # where the two back edges meet
		to = Vector2(minf(to.x, sba), minf(to.y, sbb))                         # (never past a mouth: there the road's own sidewalk begins)
		var xo_a := ca + na * (hwa + wa) + ua * to.x
		var xo_b := cb - nb * (hwb + wb) + ub * to.y
		var y0 := y_start
		var y1 := y_end
		var long_a := sba > ta + 0.05
		var long_b := sbb > tb + 0.05
		if long_a:
			y0 = arm_y(a, ta)
		if long_b:
			y1 = arm_y(b, tb)
		var yx := (y0 + y1) * 0.5 + Roads.WALK_BACK
		pp.append(p_start)
		py.append(y_start)
		pn.append(na)
		room.append(100.0)
		if concentric:
			po.append(p_start + na * wa)
			oy.append(y_start + Roads.WALK_BACK)
		else:
			po.append(ca + na * (hwa + wa) + ua * maxf(sba, to.x))
			oy.append(y_start + Roads.WALK_BACK if sba > to.x + 0.01 else yx)
		var p0 := ca + na * hwa + ua * minf(ta, sba)
		if long_a:
			pp.append(p0)
			py.append(y0)
			pn.append(na)
			room.append(100.0)
			if concentric:
				po.append(p0 + na * wa)
				oy.append(y0 + Roads.WALK_BACK)
			else:
				po.append(ca + na * (hwa + wa) + ua * maxf(ta, to.x))
				oy.append(y0 + Roads.WALK_BACK if ta > to.x + 0.01 else yx)
		var p1 := cb - nb * hwb + ub * minf(tb, sbb)
		# the arc: an inner corner turns round a middle on the sidewalk side, the outside of a bend round one on the road side
		var o := p0 + na * r if inner else p0 - na * r
		var sweep := (PI - phi) if inner else (phi - PI)
		var segs := maxi(2, int(ceil(rad_to_deg(sweep) / (15.0 if inner else 7.5))))
		var a0 := (p0 - o).angle()
		for j in range(1, segs):
			var f := float(j) / float(segs)
			var ang := a0 - sweep * f if inner else a0 + sweep * f
			var q := o + Vector2(cos(ang), sin(ang)) * r
			var outward := (o - q).normalized() if inner else (q - o).normalized()
			var w_here := lerpf(wa, wb, f)
			pp.append(q)
			py.append(lerpf(y0, y1, f))
			pn.append(outward)
			room.append(r * 0.85 if inner else 100.0)
			if concentric:
				po.append(q + outward * w_here)
				oy.append(lerpf(y0, y1, f) + Roads.WALK_BACK)
			else:
				po.append(xo_a if j * 2 <= segs else xo_b)
				oy.append(yx)
		if long_b:
			pp.append(p1)
			py.append(y1)
			pn.append(-nb)
			room.append(100.0)
			if concentric:
				po.append(p1 - nb * wb)
				oy.append(y1 + Roads.WALK_BACK)
			else:
				po.append(cb - nb * (hwb + wb) + ub * maxf(tb, to.y))
				oy.append(y1 + Roads.WALK_BACK if tb > to.y + 0.01 else yx)
		pp.append(p_end)
		py.append(y_end)
		pn.append(-nb)
		room.append(100.0)
		if concentric:
			po.append(p_end - nb * wb)
			oy.append(y_end + Roads.WALK_BACK)
		else:
			po.append(cb - nb * (hwb + wb) + ub * maxf(sbb, to.y))
			oy.append(y_end + Roads.WALK_BACK if sbb > to.y + 0.01 else yx)
	else:
		pp.append(p_start)
		py.append(y_start)
		pn.append(na)
		room.append(100.0)
		po.append(p_start + na * wa)
		oy.append(y_start + Roads.WALK_BACK)
		pp.append(p_end)
		py.append(y_end)
		pn.append(-nb)
		room.append(100.0)
		po.append(p_end - nb * wb)
		oy.append(y_end + Roads.WALK_BACK)
	if Roads.FOLLOW_SURFACE and pp.size() >= 2:
		# no straight piece of a kerb line longer than 2 m: the surface curves under it (a long straight kerb
		# across a dip would stand above the road)
		var np2 := PackedVector2Array()
		var nn2 := PackedVector2Array()
		var nr2 := PackedFloat32Array()
		var no2 := PackedVector2Array()
		var ny2 := PackedFloat32Array()
		var noy := PackedFloat32Array()
		for j in pp.size():
			if j > 0:
				var parts := int(ceil(pp[j - 1].distance_to(pp[j]) / 2.0))
				for q in range(1, parts):
					var f := float(q) / float(parts)
					np2.append(pp[j - 1].lerp(pp[j], f))
					nn2.append(pn[j - 1].lerp(pn[j], f).normalized())
					nr2.append(minf(room[j - 1], room[j]))
					no2.append(po[j - 1].lerp(po[j], f))
					ny2.append(lerpf(py[j - 1], py[j], f))
					noy.append(lerpf(oy[j - 1], oy[j], f))
			np2.append(pp[j])
			nn2.append(pn[j])
			nr2.append(room[j])
			no2.append(po[j])
			ny2.append(py[j])
			noy.append(oy[j])
		pp = np2
		pn = nn2
		room = nr2
		po = no2
		py = ny2
		oy = noy
		# on the shared ground surface, keeping what each road adds above the plan's straight line at its mouth
		var ra := Roads.rec(int(a["edge"]))
		var rb := Roads.rec(int(b["edge"]))
		var o_a := y_start - Roads.y_lin(ra, Roads.s_from(ra, bool(a["at_a"]), maxf(sba - float(a["off"]), 0.0)))
		var o_b := y_end - Roads.y_lin(rb, Roads.s_from(rb, bool(b["at_a"]), maxf(sbb - float(b["off"]), 0.0)))
		for j in pp.size():
			var ny := MapPlan.road_height(pp[j].x, pp[j].y) + lerpf(o_a, o_b, float(j) / float(pp.size() - 1))
			var dlt := ny - py[j]
			py[j] = ny
			oy[j] += dlt
	var sw := minf(float(Roads.SHOULDER.get(String(a["cls"]), 1.5)), float(Roads.SHOULDER.get(String(b["cls"]), 1.5)))
	return {"p": pp, "y": py, "n": pn, "room": room, "o": po, "oy": oy, "walk": maxf(wa, wb) if both else 0.0, "sw": sw}


## What runs along the outside of a kerb line that goes clockwise round its junction (the road is on its right):
## a kerb, a sidewalk and its hidden back wall, or a snowy shoulder.
static func _band(bufs: Dictionary, district: String, path: Dictionary) -> void:
	var pp: PackedVector2Array = path["p"]
	var py: PackedFloat32Array = path["y"]
	var pn: PackedVector2Array = path["n"]
	var room: PackedFloat32Array = path["room"]
	var n := pp.size()
	if n < 2:
		return
	var walk := float(path["walk"])
	var edge := PackedVector3Array()
	var vs := PackedFloat32Array()
	var acc := 0.0
	for k in n:
		if k > 0:
			acc += pp[k].distance_to(pp[k - 1])
		vs.append(acc)
		edge.append(_v3(pp[k], py[k]))
	var none := PackedVector2Array()
	if walk > 0.0:
		var po: PackedVector2Array = path["o"]
		var oy: PackedFloat32Array = path["oy"]
		var top := PackedVector3Array()
		var back := PackedVector3Array()
		var foot := PackedVector3Array()
		for k in n:
			top.append(_v3(pp[k] + pn[k] * minf(Roads.KERB_RUN, room[k]), py[k] + Roads.KERB_H))
			back.append(_v3(po[k], oy[k]))
			foot.append(_v3(po[k], oy[k] - Roads.SKIRT))
		var b := Roads.buf_in(bufs, district, "walk")
		var info := Color(walk, 0.0, -1.0, -1.0)
		Roads.strip(b, edge, top, 0.0, Roads.KERB_RUN, vs, none, info)
		Roads.strip(b, top, back, Roads.KERB_RUN, walk, vs, none, info)
		Roads.strip(Roads.buf_in(bufs, district, "snow"), back, foot, 0.0, 1.0, vs, none, info)
	else:
		var sw := float(path["sw"])
		var outer := PackedVector3Array()
		for k in n:
			outer.append(_v3(pp[k] + pn[k] * minf(sw, room[k]), py[k] - Roads.SHOULDER_DROP))
		Roads.strip(Roads.buf_in(bufs, district, "snow"), edge, outer, 0.0, 1.0, vs, none, Color(sw, 0.0, -1.0, -1.0))


# ------------------------------------------------------------------ a turning circle
## Height of the round surface: level at the junction's height on the far half; on the half towards the road it
## bends smoothly into the slope the road arrives with - one sweep, no crease. (The plan keeps the last metres of
## a road before its circle level, so this is nearly flat.)
static func _circle_y(lay: Dictionary, p: Vector2) -> float:
	if Roads.FOLLOW_SURFACE:
		return MapPlan.road_height(p.x, p.y) + Roads.LIFT
	var a: Dictionary = lay["arms"][0]
	var tm := float(lay["tm"])
	var ax := (p - (lay["c"] as Vector2)).dot(lay["uf"])
	var yc := float(lay["y"]) + Roads.LIFT
	if ax <= 0.0:
		return yc
	var q := minf(ax / tm, 1.0)
	var drop := arm_y(a, float(a["setback"])) - yc
	var r := Roads.rec(int(a["edge"]))
	var g := Roads.slope_from(r, bool(a["at_a"]), float(a["s_mouth"]) + 0.6) * tm
	return yc + (3.0 * drop - g) * q * q + (g - 2.0 * drop) * q * q * q


static func _build_circle(lay: Dictionary, bufs: Dictionary) -> void:
	var a: Dictionary = lay["arms"][0]
	var c: Vector2 = lay["c"]
	var mc: Vector2 = a["mc"]
	var tm := mc.distance_to(c)
	var u := (mc - c) / tm            # the circle's own line to the middle of the mouth
	var nn := Vector2(-u.y, u.x)
	lay["tm"] = tm
	lay["uf"] = u
	var hw := float(a["hw"])
	var radius := float(lay["R"])
	var rf := float(lay["rf"])
	var alpha := float(lay["alpha"])
	var district := String(lay["district"])
	var info := Color(hw * 2.0, float(Roads.F_SURFACE), -1.0, -1.0)
	var b := Roads.buf_in(bufs, district, _surface_layer([a]))
	# the kerb line, clockwise from the right-hand mouth corner round the circle to the left-hand mouth corner
	var pp := PackedVector2Array()
	var pn := PackedVector2Array()
	var room := PackedFloat32Array()
	var base := u.angle()
	var segs_f := 5
	var of_r := c + u * tm + nn * (hw + rf)
	for j in segs_f + 1:
		var ang := (base - PI * 0.5) - (PI * 0.5 - alpha) * float(j) / float(segs_f)
		var q := of_r + Vector2(cos(ang), sin(ang)) * rf
		pp.append(q)
		pn.append((of_r - q).normalized())
		room.append(rf * 0.8)
	var arc := TAU - 2.0 * alpha
	var segs_c := maxi(8, int(ceil(rad_to_deg(arc) / 9.0)))
	for j in range(1, segs_c):
		var ang := base + alpha + arc * float(j) / float(segs_c)
		var dir := Vector2(cos(ang), sin(ang))
		pp.append(c + dir * radius)
		pn.append(dir)
		room.append(100.0)
	var of_l := c + u * tm - nn * (hw + rf)
	for j in segs_f + 1:
		var ang := (base + PI - alpha) - (PI * 0.5 - alpha) * float(j) / float(segs_f)
		var q := of_l + Vector2(cos(ang), sin(ang)) * rf
		pp.append(q)
		pn.append((of_l - q).normalized())
		room.append(rf * 0.8)
	# the two ends are exactly the corners of the road's ribbon
	var mn: Vector2 = a["n"]
	pp[0] = mc + mn * hw
	pn[0] = mn
	pp[pp.size() - 1] = mc - mn * hw
	pn[pp.size() - 1] = -mn
	var py := PackedFloat32Array()
	for q: Vector2 in pp:
		py.append(_circle_y(lay, q))
	py[0] = arm_y(a, float(a["setback"]))
	py[pp.size() - 1] = py[0]
	var y_mc := py[0]
	if Roads.FOLLOW_SURFACE:
		var rc := Roads.rec(int(a["edge"]))
		var sc := Roads.s_from(rc, bool(a["at_a"]), float(a["s_mouth"]))
		var ya := py[0]
		py[0] = Roads.deck(rc, sc, pp[0], ya)
		py[pp.size() - 1] = Roads.deck(rc, sc, pp[pp.size() - 1], ya)
		y_mc = (py[0] + py[pp.size() - 1]) * 0.5
	# the surface: a fan from the middle with one ring half way, so the bend of the surface is drawn smoothly
	var ci := Roads.vert(b, _v3(c, _circle_y(lay, c)), Vector2(0.5, 0.0), info)
	var ring: Array = []
	ring.append(Roads.vert(b, _v3(mc, y_mc), Vector2(0.5, 0.0), info))
	for k in pp.size():
		ring.append(Roads.vert(b, _v3(pp[k], py[k]), Vector2(1.0, 0.0), info))
	var inner: Array = []
	for k in ring.size():
		var p3: Vector3 = b.v[int(ring[k])]
		var half := c.lerp(Vector2(p3.x, p3.z), 0.5)
		var uvx := 0.5 + (b.uv[int(ring[k])].x - 0.5) * 0.5
		inner.append(Roads.vert(b, _v3(half, _circle_y(lay, half)), Vector2(uvx, 0.0), info))
	var rn := ring.size()
	for k in rn:
		var k2 := (k + 1) % rn
		Roads.tri(b, ci, int(inner[k]), int(inner[k2]))
		Roads.tri(b, int(inner[k]), int(ring[k]), int(ring[k2]))
		Roads.tri(b, int(inner[k]), int(ring[k2]), int(inner[k2]))
	# kerb and sidewalk (or shoulder) all the way round
	var walk := float(a["walk"])
	var po := PackedVector2Array()
	var oy := PackedFloat32Array()
	for k in pp.size():
		po.append(pp[k] + pn[k] * minf(walk, room[k]))
		oy.append(py[k] + Roads.WALK_BACK)
	po[0] = pp[0] + mn * walk
	po[pp.size() - 1] = pp[pp.size() - 1] - mn * walk
	_band(bufs, district, {"p": pp, "y": py, "n": pn, "room": room, "o": po, "oy": oy, "walk": walk, "sw": float(Roads.SHOULDER.get(String(a["cls"]), 1.5))})


# ------------------------------------------------------------------ a roundabout
static func _rb_y(lay: Dictionary, p: Vector2) -> float:
	if Roads.FOLLOW_SURFACE:
		return MapPlan.road_height(p.x, p.y) + Roads.LIFT
	var q := p - (lay["c"] as Vector2)
	return float(lay["y0"]) + float(lay["gx"]) * q.x + float(lay["gz"]) * q.y + Roads.LIFT


static func _build_roundabout(lay: Dictionary, bufs: Dictionary) -> void:
	var arms: Array = lay["arms"]
	var m := arms.size()
	var c: Vector2 = lay["c"]
	var district := String(lay["district"])
	var ring_w := Roads.RB_OUT - Roads.RB_IN
	var info := Color(ring_w, float(Roads.F_SURFACE), -1.0, -1.0)
	var b := Roads.buf_in(bufs, district, "asphalt")
	# every road opens into the ring round the line from the middle to the middle of its mouth
	for a: Dictionary in arms:
		var mc: Vector2 = a["mc"]
		a["tm"] = mc.distance_to(c)
		a["uf"] = (mc - c) / float(a["tm"])
		a["af"] = (a["uf"] as Vector2).angle()
	# the angles of the ring's cross-sections: fixed ones at every road opening, even steps between
	var angs: Array = []       # [angle, inside an opening]
	var open_arcs: Array = []  # per arm: its angles
	for k in m:
		var a: Dictionary = arms[k]
		var nx: Dictionary = arms[(k + 1) % m]
		var al := float(a["alpha"])
		var th := float(a["af"])
		var mine := PackedFloat32Array()
		var steps := maxi(4, int(ceil(rad_to_deg(2.0 * al) / 6.0)))
		for j in steps + 1:
			var ang := th - al + 2.0 * al * float(j) / float(steps)
			mine.append(ang)
			angs.append([ang, j > 0 and j < steps])
		open_arcs.append(mine)
		var from := th + al
		var gap := fposmod(float(nx["af"]) - th, TAU) - al - float(nx["alpha"])
		if gap > 0.001:
			var gsteps := maxi(1, int(ceil(rad_to_deg(gap) / 6.0)))
			for j in range(1, gsteps):
				angs.append([from + gap * float(j) / float(gsteps), false])
	# the ring (driven anticlockwise; built clockwise: the island is on the right)
	var inner := PackedVector3Array()
	var vs := PackedFloat32Array()
	var count := angs.size()
	var base := b.v.size()
	for k in count + 1:
		var row: Array = angs[k % count]
		var ang := float(row[0])
		var dir := Vector2(cos(ang), sin(ang))
		var pi := c + dir * Roads.RB_IN
		var po := c + dir * Roads.RB_OUT
		var v := fposmod(ang - float(angs[0][0]), TAU) * Roads.RB_MID if k < count else TAU * Roads.RB_MID
		inner.append(_v3(pi, _rb_y(lay, pi)))
		vs.append(v)
		# (u = 0 at the island kerb; at the outer kerb u = 1, but 0.5 inside a road opening: no gutter slush across a mouth)
		var u_out := 0.5 if bool(row[1]) else 1.0
		for col in RB_COLS:
			var t := float(col) / float(RB_COLS - 1)
			var pq := c + dir * lerpf(Roads.RB_IN, Roads.RB_OUT, t)
			Roads.vert(b, _v3(pq, _rb_y(lay, pq)), Vector2(u_out * t, v), info)
	# (five points across the ring, 2.25 m apart: it follows the shared surface's curve from the island to the kerb)
	for k in count:
		var i0 := base + k * RB_COLS
		for q in RB_COLS - 1:
			Roads.tri(b, i0 + q, i0 + q + 1, i0 + q + RB_COLS)
			Roads.tri(b, i0 + q + 1, i0 + q + 1 + RB_COLS, i0 + q + RB_COLS)
	# every road flares into the ring
	for k in m:
		var a: Dictionary = arms[k]
		var u: Vector2 = a["uf"]
		var nn := Vector2(-u.y, u.x)
		var mn: Vector2 = a["n"]
		var hw := float(a["hw"])
		var rf := float(a["rf"])
		var al := float(a["alpha"])
		var tm := float(a["tm"])
		var lat_f := hw + rf
		var ainfo := Color(hw * 2.0, float(Roads.F_SURFACE), -1.0, -1.0)
		# the cap between the ring's outer circle and the straight line across the opening
		var mine: PackedFloat32Array = open_arcs[k]
		var a0 := Roads.RB_OUT * cos(al)
		var cm := c + u * a0
		var cmi := Roads.vert(b, _v3(cm, _rb_y(lay, cm)), Vector2(0.5, 0.0), ainfo)
		var arc_idx: Array = []
		for ang: float in mine:
			var q := c + Vector2(cos(ang), sin(ang)) * Roads.RB_OUT
			arc_idx.append(Roads.vert(b, _v3(q, _rb_y(lay, q)), Vector2(0.5, 0.0), ainfo))
		for j in arc_idx.size() - 1:
			Roads.tri(b, cmi, int(arc_idx[j]), int(arc_idx[j + 1]))
		# the flare: cross-sections from that line out to the mouth, the kerbs swinging in on both sides
		var segs := 6
		var right := PackedVector3Array()
		var mid := PackedVector3Array()
		var left := PackedVector3Array()
		var rq := PackedVector3Array()
		var lq := PackedVector3Array()
		var fvs := PackedFloat32Array()
		var kerb_r := PackedVector2Array()   # from the ring to the mouth
		var kerb_l := PackedVector2Array()
		var kerb_ry := PackedFloat32Array()
		var kerb_ly := PackedFloat32Array()
		var ym := arm_y(a, float(a["setback"]))
		for j in segs + 1:
			var f := float(j) / float(segs)
			var psi := (PI * 0.5 - al) * (1.0 - f)
			var ax := lerpf(a0, tm, 1.0 - sin(psi) / maxf(sin(PI * 0.5 - al), 0.001))
			var lat := lat_f - rf * cos(psi)
			var side := nn.lerp(mn, f).normalized()   # from the ring's own line to the direction of the road's ribbon
			var pc := c + u * ax
			var pr := pc + side * lat
			var pl := pc - side * lat
			# the ring lies in its (tilted) plane, the road's ribbon is level across: the flare turns one into the other
			var yj := _rb_y(lay, pc) if j < segs else ym
			var yr := lerpf(_rb_y(lay, pr), yj, f * f)
			var yl := lerpf(_rb_y(lay, pl), yj, f * f)
			if Roads.FOLLOW_SURFACE:
				# on the shared surface; the last row is exactly the ribbon's end
				var ra := Roads.rec(int(a["edge"]))
				var sa := Roads.s_from(ra, bool(a["at_a"]), float(a["s_mouth"]))
				var o := (ym - Roads.y_lin(ra, sa)) * f * f + Roads.LIFT * (1.0 - f * f)
				yr = MapPlan.road_height(pr.x, pr.y) + o
				yl = MapPlan.road_height(pl.x, pl.y) + o
				yj = MapPlan.road_height(pc.x, pc.y) + o if j < segs else (yr + yl) * 0.5
			right.append(_v3(pr, yr))
			mid.append(_v3(pc, yj))
			left.append(_v3(pl, yl))
			# the points half way to each kerb (on the shared surface; on the ribbon's straight line at the mouth)
			var prq := pc + side * lat * 0.5
			var plq := pc - side * lat * 0.5
			var yrq := (yr + yj) * 0.5
			var ylq := (yl + yj) * 0.5
			if Roads.FOLLOW_SURFACE and j < segs:
				var ra2 := Roads.rec(int(a["edge"]))
				var o2 := (ym - Roads.y_lin(ra2, Roads.s_from(ra2, bool(a["at_a"]), float(a["s_mouth"])))) * f * f + Roads.LIFT * (1.0 - f * f)
				yrq = MapPlan.road_height(prq.x, prq.y) + o2
				ylq = MapPlan.road_height(plq.x, plq.y) + o2
			rq.append(_v3(prq, yrq))
			lq.append(_v3(plq, ylq))
			fvs.append(ax)
			kerb_r.append(pr)
			kerb_l.append(pl)
			kerb_ry.append(yr)
			kerb_ly.append(yl)
		Roads.strip(b, right, rq, 0.0, 0.25, fvs, PackedVector2Array(), ainfo)
		Roads.strip(b, rq, mid, 0.25, 0.5, fvs, PackedVector2Array(), ainfo)
		Roads.strip(b, mid, lq, 0.5, 0.75, fvs, PackedVector2Array(), ainfo)
		Roads.strip(b, lq, left, 0.75, 1.0, fvs, PackedVector2Array(), ainfo)
		a["kerb_r"] = kerb_r
		a["kerb_l"] = kerb_l
		a["kerb_ry"] = kerb_ry
		a["kerb_ly"] = kerb_ly
	# the outside between two roads: kerb line from the right-hand mouth corner of one road, along its flare, round
	# the ring and along the next road's flare to its left-hand mouth corner - with a snowy shoulder
	for k in m:
		var a: Dictionary = arms[k]
		var nx: Dictionary = arms[(k + 1) % m]
		var pp := PackedVector2Array()
		var pn := PackedVector2Array()
		var room := PackedFloat32Array()
		var py := PackedFloat32Array()
		var kr: PackedVector2Array = a["kerb_r"]
		var kry: PackedFloat32Array = a["kerb_ry"]
		var ua: Vector2 = a["uf"]
		var of_a := c + ua * float(a["tm"]) + Vector2(-ua.y, ua.x) * (float(a["hw"]) + float(a["rf"]))
		for j in range(kr.size() - 1, -1, -1):
			pp.append(kr[j])
			py.append(kry[j])
			pn.append((of_a - kr[j]).normalized())
			room.append(float(a["rf"]) * 0.8)
		var from := float(a["af"]) + float(a["alpha"])
		var gap := fposmod(float(nx["af"]) - float(a["af"]), TAU) - float(a["alpha"]) - float(nx["alpha"])
		if gap > 0.001:
			var gsteps := maxi(1, int(ceil(rad_to_deg(gap) / 6.0)))
			for j in range(1, gsteps):
				var ang := from + gap * float(j) / float(gsteps)
				var dir := Vector2(cos(ang), sin(ang))
				pp.append(c + dir * Roads.RB_OUT)
				py.append(_rb_y(lay, c + dir * Roads.RB_OUT))
				pn.append(dir)
				room.append(100.0)
		var kl: PackedVector2Array = nx["kerb_l"]
		var kly: PackedFloat32Array = nx["kerb_ly"]
		var ub: Vector2 = nx["uf"]
		var of_b := c + ub * float(nx["tm"]) - Vector2(-ub.y, ub.x) * (float(nx["hw"]) + float(nx["rf"]))
		for j in kl.size():
			pp.append(kl[j])
			py.append(kly[j])
			pn.append((of_b - kl[j]).normalized())
			room.append(float(nx["rf"]) * 0.8)
		_band(bufs, district, {"p": pp, "y": py, "n": pn, "room": room, "o": PackedVector2Array(), "oy": PackedFloat32Array(), "walk": 0.0, "sw": 2.2})
	# the island: a granite kerb, a ring of setts for long trucks, and a mound of snow
	var wb := Roads.buf_in(bufs, district, "walk")
	var cb := Roads.buf_in(bufs, district, "cobble")
	var sb := Roads.buf_in(bufs, district, "snow")
	var winfo := Color(1.6, 0.0, -1.0, -1.0)
	var top := PackedVector3Array()
	var apron := PackedVector3Array()
	for k in count + 1:
		var ang := float(angs[k % count][0])
		var dir := Vector2(cos(ang), sin(ang))
		var pt := c + dir * (Roads.RB_IN - Roads.KERB_RUN)
		var pa := c + dir * (Roads.RB_IN - 1.7)
		top.append(_v3(pt, _rb_y(lay, pt) + 0.07))
		apron.append(_v3(pa, _rb_y(lay, pa) + 0.11))
	Roads.strip(wb, top, inner, 0.3, 0.0, vs, PackedVector2Array(), winfo)
	Roads.strip(cb, apron, top, 0.0, 1.0, vs, PackedVector2Array(), Color(3.2, float(Roads.F_SURFACE), -1.0, -1.0))
	var rings := [Roads.RB_IN - 1.7, Roads.RB_IN - 1.85, Roads.RB_IN - 3.2, Roads.RB_IN - 5.0, Roads.RB_IN - 7.0, 1.6]
	var rise := [0.11, 0.3, 0.75, 1.15, 1.42, 1.6]
	var prev := apron
	for ri in range(1, rings.size()):
		var cur := PackedVector3Array()
		for k in count + 1:
			var ang := float(angs[k % count][0])
			var q := c + Vector2(cos(ang), sin(ang)) * float(rings[ri])
			cur.append(_v3(q, _rb_y(lay, q) + float(rise[ri])))
		Roads.strip(sb, cur, prev, 0.0, 1.0, vs, PackedVector2Array(), winfo)
		prev = cur
	var ti := Roads.vert(sb, _v3(c, _rb_y(lay, c) + 1.66), Vector2(0.5, 0.0), winfo)
	var base2 := sb.v.size()
	for k in count + 1:
		Roads.vert(sb, prev[k], Vector2(0.5, 0.0), winfo)
	for k in count:
		Roads.tri(sb, ti, base2 + k, base2 + k + 1)
