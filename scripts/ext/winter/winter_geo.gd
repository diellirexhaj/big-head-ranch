extends RefCounted
## Winter seat: the numbers and the small maths every winter file shares (rink outline, lake shape, ground offsets).
## Pure functions only - same answer on every PC.

const L := 0.5                               # ground level of the whole winter village
const RINK_C := Vector2(-252.0, 166.0)       # rink centre (x, z)
const HX := 40.0                             # rink half length (80 m)
const HZ := 22.0                             # rink half width (44 m)
const CR := 9.0                              # corner radius
const ICE_Y := 0.55                          # top of the rink ice
const ISLAND_R := 3.6                        # snow island with the big tree
const VILLAGE := Rect2(-326.0, 134.0, 160.0, 63.0)
const SLED_HILL := Vector2(-268.0, 268.0)    # same numbers as MapBuilder (the hill would bury the village)

## Glimmerfrost Lake: a big irregular frozen lake in the far south-west corner, at the foot of the
## mountains (free ground: no road, farm, house or other seat inside; checked by WinterExt.selftest()).
const LAKE_ON := true
## --- rh2 seat --- the lake's numbers are static vars: on the new map (MapPlan) sync() swaps them for the plan's
## Glimmerfrost Lake (an ellipse without wobble, its ice height) and the shore things move to its south-west shore.
static var LAKE_C := Vector2(-300.0, 356.0)
static var LAKE_R := Vector2(70.0, 20.0)     # shoreline radii before the wobble
static var LAKE_ICE_Y := 0.12                # top of the lake ice
static var WOBBLE := 1.0                     # 0 on the new map: the plan's lake is a plain ellipse
static var PLAN_LAKE := false                # true once sync() moved the lake onto the plan's
static var _synced := -1
const LAKE_BED_Y := -0.7                     # ground under the ice in the middle
const LAKE_SHORE_Y := 0.55                   # the flat shore band round the lake
const LAKE_FADE := Vector2(16.0, 34.0)       # shore band ends / natural ground is back (metres from the shore)
const LAKE_FLAT := Rect2(-394.0, 312.0, 194.0, 88.0)   # lake + shore band: flat, no forest
const LAKE_BOX := Rect2(-412.0, 290.0, 228.0, 130.0)   # height_offset works inside this box only
## Where things stand round the lake: angle (radians, in the lake's own stretched space) + metres from the shore
static var LAKE_JETTY := [-1.05, 14.0]       # jetty root angle, length out onto the ice
static var LAKE_WARM := [-1.45, 7.5]         # warming hut on the north shore
static var LAKE_SIGN := [-0.62, 12.0]        # carved welcome sign by the parking
static var LAKE_HUTS := [[-2.35, -9.0], [1.2, -8.0]]   # two ice-fishing huts out on the ice
static var LAKE_ROAD_END := Vector2(-226.0, 333.0)
static var LAKE_LANTERNS := [-2.05, -1.7, -1.25, -0.85, -0.3, 0.35]   # lantern posts round the shore
static var LAKE_BENCHES := [-0.88, -1.22]    # two benches looking out over the ice
static var LAKE_FIRE := -1.95                # the shore campfire


## --- rh2 seat --- Today's lake on today's map; on the new map the plan's Glimmerfrost Lake (its south-west shore,
## between the rink's terrace and the lake park, Lakeshore Drive 60 m south). Cheap: call it before lake questions.
static func sync() -> void:
	var want := 1 if MapPlan.on() else 0
	if _synced == want:
		return
	_synced = want
	var lk: Dictionary = (MapPlan.data().get("water", {}) as Dictionary).get("lake", {}) if want == 1 else {}
	if lk.is_empty():
		return
	PLAN_LAKE = true
	LAKE_C = Vector2(float(lk["c"][0]), float(lk["c"][1]))
	LAKE_R = Vector2(float(lk["rx"]), float(lk["rz"]))
	LAKE_ICE_Y = float(lk.get("y", 0.0))
	WOBBLE = 0.0
	LAKE_SIGN = [2.22, 12.0]
	LAKE_JETTY = [2.36, 14.0]
	LAKE_WARM = [2.50, 7.5]
	LAKE_HUTS = [[2.30, -9.0], [2.62, -8.0]]
	LAKE_LANTERNS = [2.16, 2.29, 2.43, 2.56, 2.70]
	LAKE_BENCHES = [2.31, 2.42]
	LAKE_FIRE = 2.63
	LAKE_ROAD_END = Vector2(163.0, -629.0)   # just off Lakeshore Drive's verge


## --- rh2 seat --- Where the rink and the village stand. Today: both at today's numbers. New map: the village on its
## shore pad ("rink", TODAY_FRAMES); once the plan has an anchor for the ice rink (centre + yaw on the frozen lake), the
## rink stands there on the ice and the cabins, hut, cocoa stand and fire go on the shore pad in their own layout (split).
static var _split := -1
static var _ice_xf := Transform3D.IDENTITY
const SHORE_COCOA := Vector3(5.6, 0.5, 6.0)   # the cocoa stand on the shore pad (pad numbers, y = L), split layout


static func split() -> bool:
	if _split < 0:
		_split = 0
		if MapPlan.rehoused("rink"):
			var a: Variant = ice_anchor()
			if a is Transform3D:
				_split = 1
				_ice_xf = (a as Transform3D) * Transform3D(Basis(), Vector3(RINK_C.x, L, RINK_C.y)).affine_inverse()
	return _split == 1


## The plan's anchor for the ice rink (origin on the ice at the rink's centre, +Z = the rink's south side today), or
## null while the plan has none.
static func ice_anchor() -> Variant:
	for id: String in ["rink_ice", "rinkice", "ice_rink"]:
		if not MapPlan.place(id).is_empty():
			return MapPlan.anchor(id)
	for f: Dictionary in MapPlan.features():
		var fid := String(f.get("id", ""))
		if fid in ["rink_ice", "rinkice", "ice_rink"]:
			if f.get("rect") is Array and (f["rect"] as Array).size() >= 4:   # [x0, z0, w, d] (MapPlan.feature_xf)
				var r: Array = f["rect"]
				var cx := float(r[0]) + float(r[2]) * 0.5
				var cz := float(r[1]) + float(r[3]) * 0.5
				return Transform3D(Basis(Vector3.UP, deg_to_rad(float(f.get("yaw", 0.0)))), Vector3(cx, MapPlan.surface_height(cx, cz), cz))
			var c: Variant = f.get("c", f.get("centre", f.get("center", null)))
			if c == null and f.get("pts") is Array and (f["pts"] as Array).size() > 0:
				c = f["pts"][0]
			if c is Array and (c as Array).size() >= 2:
				var x := float(c[0])
				var z := float(c[1])
				var yaw := deg_to_rad(float(f.get("yaw", 0.0)))
				var y := float(f.get("y", MapPlan.surface_height(x, z)))
				return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))
	return null


## The rink's frame: a point in today's numbers (round RINK_C, y from L) -> the world, and back.
static func rw(p: Vector3) -> Vector3:
	if split():
		return _ice_xf * p
	return MapPlan.from_today("rink", p)


static func rt(p: Vector3) -> Vector3:
	if split():
		return _ice_xf.affine_inverse() * p
	return MapPlan.to_today("rink", p)


## The village's frame (cabins, hut, cocoa stand, fire): today's numbers today and before the split; after the split
## the shore pad's own numbers with y = L on the pad's floor.
static func vxf() -> Transform3D:
	if split():
		return MapPlan.anchor("rink") * Transform3D(Basis(), Vector3(0.0, -L, 0.0))
	return MapPlan.rehouse_xf("rink")


static func vt(p: Vector3) -> Vector3:
	return vxf().affine_inverse() * p


## Where the cocoa stand is, in the village's numbers.
static func cocoa_local() -> Vector3:
	return SHORE_COCOA if split() else Vector3(-205.0, L, 157.0)


## --- rh2 seat --- on any ice (the lake or the rink) from a WORLD point; on today's map the same as on_ice(x, z).
static func on_ice_w(w: Vector3) -> bool:
	if on_lake(w.x, w.z):
		return true
	var q := rt(w)
	return on_rink(q.x, q.z)

const COCOA_PRICE := 250                     # cents
const TIME_MIN_MS := 9000
const TIME_MAX_MS := 600000

# ---- obstacle course on the north half of the rink. Rink-local metres: x = east, z = south (north = minus z).
# Out along the outer lane (heading west), round the snowman, back along the inner lane (heading east).
const LANE_OUT := -17.0
const LANE_IN := -8.1
const LANE_SPLIT := -12.5
## Lines the skater must cross in this order: [from, to, direction of travel]. First = START, last = FINISH.
const GATES := [
	[Vector2(28.0, -21.6), Vector2(28.0, -12.9), Vector2(-1, 0)],
	[Vector2(-21.0, -18.7), Vector2(-21.0, -15.3), Vector2(-1, 0)],
	[Vector2(-40.0, -12.5), Vector2(-31.5, -12.5), Vector2(0, 1)],
	[Vector2(-19.0, -12.1), Vector2(-19.0, -4.2), Vector2(1, 0)],
	[Vector2(28.0, -12.1), Vector2(28.0, -4.0), Vector2(1, 0)],
]
const GATE_NAMES := ["START", "the arch tunnel", "the snowman turn", "the limbo bars", "FINISH"]
const SLALOM := [Vector2(21.0, -15.3), Vector2(15.5, -18.7), Vector2(10.0, -15.3), Vector2(4.5, -18.7), Vector2(-1.0, -15.3)]
## Jump ramps: [centre, +1 = rises towards east / -1 = rises towards west]
const RAMPS := [[Vector2(-8.5, -17.0), -1.0], [Vector2(19.5, -8.1), 1.0]]
const TUNNEL_X := [-17.0, -19.0, -21.0, -23.0, -25.0]
const TURN_POST := Vector2(-31.5, -12.5)
const LIMBO_X := [-25.0, -19.0, -13.0]
const BARRELS := [Vector2(-7.5, -6.0), Vector2(-3.5, -10.0), Vector2(0.5, -6.4), Vector2(4.0, -10.4)]
const FLAKE := Vector2(11.5, -8.1)           # the slow spinning snowflake gate
const FLAKE_R := 3.3
const FLAKE_ARMS := 6
const FLAKE_SPEED := 0.45                    # radians per second
const FLAKE_H := 0.8                         # arm height above the ice


## Signed distance to the rink outline (negative = on the rink).
static func rink_sd(x: float, z: float) -> float:
	var qx := absf(x - RINK_C.x) - (HX - CR)
	var qz := absf(z - RINK_C.y) - (HZ - CR)
	return Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length() + minf(maxf(qx, qz), 0.0) - CR


static func on_rink(x: float, z: float) -> bool:
	if absf(x - RINK_C.x) > HX or absf(z - RINK_C.y) > HZ:
		return false
	return rink_sd(x, z) < 0.0 and Vector2(x, z).distance_to(RINK_C) > ISLAND_R


## The lake's wobble: shoreline radius factor at angle a (stretched space). Fixed numbers = same on every PC.
static func lake_f(a: float) -> float:
	return 1.0 + WOBBLE * (0.10 * sin(3.0 * a + 0.7) + 0.06 * sin(5.0 * a + 2.1) + 0.05 * sin(2.0 * a + 4.0))


## 0 in the middle of the lake, 1 on the shoreline.
static func lake_e(x: float, z: float) -> float:
	var u := (x - LAKE_C.x) / LAKE_R.x
	var w := (z - LAKE_C.y) / LAKE_R.y
	return sqrt(u * u + w * w) / lake_f(atan2(w, u))


## About how many metres (x, z) is from the shoreline: negative = out on the lake.
static func lake_sd(x: float, z: float) -> float:
	var u := (x - LAKE_C.x) / LAKE_R.x
	var w := (z - LAKE_C.y) / LAKE_R.y
	var r := sqrt(u * u + w * w)
	if r < 0.01:
		return -LAKE_R.y
	var f := lake_f(atan2(w, u))
	var g := sqrt(u * u / (LAKE_R.x * LAKE_R.x) + w * w / (LAKE_R.y * LAKE_R.y))
	return (r / f - 1.0) * f * r / g


## A point at angle a (stretched space), `out` metres outside the shoreline (negative = on the ice).
static func lake_point(a: float, out: float) -> Vector2:
	var dir := Vector2(cos(a) * LAKE_R.x, sin(a) * LAKE_R.y)
	var rim := LAKE_C + dir * lake_f(a)
	return rim + lake_normal(a) * out


## Outward direction of the shoreline at angle a.
static func lake_normal(a: float) -> Vector2:
	var p0 := Vector2(cos(a - 0.01) * LAKE_R.x, sin(a - 0.01) * LAKE_R.y) * lake_f(a - 0.01)
	var p1 := Vector2(cos(a + 0.01) * LAKE_R.x, sin(a + 0.01) * LAKE_R.y) * lake_f(a + 0.01)
	var t := (p1 - p0).normalized()
	return Vector2(t.y, -t.x)


## Shoreline as world (x, z) points going round once.
static func lake_outline(n: int = 96, out: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(lake_point(TAU * float(i) / float(n), out))
	return pts


static func on_lake(x: float, z: float) -> bool:
	if not LAKE_ON or absf(z - LAKE_C.y) > LAKE_R.y * 1.3 or absf(x - LAKE_C.x) > LAKE_R.x * 1.3:
		return false
	return lake_sd(x, z) < -0.4


## Ice-fishing holes on the lake: one in front of each hut door.
static func lake_holes() -> Array:
	var out: Array = []
	for h: Array in LAKE_HUTS:
		var a: float = h[0]
		out.append(lake_point(a, float(h[1]) - 2.6))
	return out


## Lake basin: metres to add so the ground sits at the planned level (bed under the ice, flat shore).
static func lake_offset(x: float, z: float) -> float:
	var sd := lake_sd(x, z)
	if sd >= LAKE_FADE.y:
		return 0.0
	var want := 0.0
	if sd < 0.0:
		want = lerpf(LAKE_ICE_Y - 0.06, LAKE_BED_Y, smoothstep(0.0, -9.0, sd))
	else:
		want = lerpf(LAKE_ICE_Y - 0.06, LAKE_SHORE_Y, smoothstep(0.0, 5.0, sd))
	# what the base map puts here (the lake rect keeps its noise away): Sled Hill's tail + the mountain rim
	var sh := Vector2(x, z).distance_to(SLED_HILL)
	var base := 26.0 * exp(-(sh * sh) / (2.0 * 42.0 * 42.0))
	base += smoothstep(362.0, 448.0, maxf(absf(x), absf(z))) * 45.0
	return (want - base) * (1.0 - smoothstep(LAKE_FADE.x, LAKE_FADE.y, sd))


static func on_ice(x: float, z: float) -> bool:
	return on_lake(x, z) if z > 300.0 else on_rink(x, z)


## Metres added to the base ground (see WinterExt.height_offset).
static func height_offset(x: float, z: float) -> float:
	if z > LAKE_BOX.position.y:
		return lake_height(x, z)
	if x > -150.0 or x < -350.0:
		return 0.0
	if z > 120.0 and z < 211.0:
		# the village terrace: take Sled Hill's foot away and stand everything on one level
		var dx := maxf(maxf(VILLAGE.position.x - x, x - VILLAGE.end.x), 0.0)
		var dz := maxf(maxf(VILLAGE.position.y - z, z - VILLAGE.end.y), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		if d >= 13.0:
			return 0.0
		var mask := 1.0 - smoothstep(0.0, 13.0, d)
		var sh := Vector2(x, z).distance_to(SLED_HILL)
		var hill := 26.0 * exp(-(sh * sh) / (2.0 * 42.0 * 42.0))
		var h := (L - hill) * mask
		if d <= 0.0:
			var sd := rink_sd(x, z)
			if sd < -2.0:
				h -= 0.45 * smoothstep(-2.0, -8.0, sd)   # ground sits under the ice slab
		return h
	return 0.0


## Lake part of the ground offsets (first a cheap box test).
static func lake_height(x: float, z: float) -> float:
	if not LAKE_ON or x < LAKE_BOX.position.x or x > LAKE_BOX.end.x or z < LAKE_BOX.position.y or z > LAKE_BOX.end.y:
		return 0.0
	return lake_offset(x, z)


## Rink outline as local (x, z) points going round once; `seg` pieces per corner.
static func outline(seg: int = 8, grow: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cx := HX - CR
	var cz := HZ - CR
	var centres := [Vector2(cx, cz), Vector2(-cx, cz), Vector2(-cx, -cz), Vector2(cx, -cz)]
	for k in 4:
		for i in seg + 1:
			var a := (float(k) + float(i) / float(seg)) * PI * 0.5
			pts.append((centres[k] as Vector2) + Vector2(cos(a), sin(a)) * (CR + grow))
	return pts


static func plausible_time(ms: int) -> bool:
	return ms >= TIME_MIN_MS and ms <= TIME_MAX_MS


## Angle of the snowflake gate right now. It follows the game clock, which the host sends to everyone,
## so every player sees the arms in the same place (FLAKE_SPEED radians per game minute).
static func flake_angle() -> float:
	return fmod((float(Game.day) * 1440.0 + Game.minutes) * FLAKE_SPEED, TAU)


## Money with cents when there are any: 250 -> "$2.50", 300 -> "$3".
static func price_text(cents: int) -> String:
	if cents % 100 == 0:
		return Defs.money(cents)
	return "%s.%02d" % [Defs.money(cents), absi(cents) % 100]


## True when the step p0 -> p1 (rink-local) crosses gate `idx` in the right direction.
static func crossed(idx: int, p0: Vector2, p1: Vector2) -> bool:
	var g: Array = GATES[idx]
	if (p1 - p0).dot(g[2] as Vector2) <= 0.0:
		return false
	return Geometry2D.segment_intersects_segment(p0, p1, g[0], g[1]) != null


static func local(x: float, z: float) -> Vector2:
	return Vector2(x - RINK_C.x, z - RINK_C.y)


static func time_text(ms: int) -> String:
	@warning_ignore("integer_division")
	var mins := ms / 60000
	return "%d:%05.2f" % [mins, float(ms % 60000) / 1000.0]
