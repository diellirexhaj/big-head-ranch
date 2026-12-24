extends RefCounted
## Map package D (helper of plan_lots.gd): one lot of the plan in its own frame, and the record of what was
## built on every lot.
## The frame: origin in the middle of the lot's building box on the floor (MapPlan.lot_xform), +Z towards the
## street, +X along the frontage. All yard, building and fence code works in these numbers; nothing types a world
## coordinate, and a thing placed through g() always stands on the ground MapPlan gives.
## No class_name (parts of the new map are loaded by path): const Site := preload("res://scripts/mapplan/plan_lot_site.gd")

static var _info: Dictionary = {}       # lot id -> what stands there (see plan_lots.gd info())

var d: Dictionary
var id := ""
var kind := ""
var use := ""
var xf := Transform3D()
var hw := 0.0          # half the frontage
var cx := 0.0          # the lot's middle in its own x (0 for ordinary lots)
var front_z := 0.0     # the lot's front line
var back_z := 0.0
var bw := 0.0          # building box
var bd := 0.0
var n := 0             # the lot's number: every choice on the lot comes from it
var yaw := 0.0
var has_drive := false # the plan gives house, workshop and farm lots a driveway: kerb point -> its end beside the building
var drive_a := Vector2.ZERO   # at the kerb (own x / z)
var drive_b := Vector2.ZERO   # its end
var drive_w := 3.2
var h: Dictionary = {} # what the building tells the yard and the fences (door, path_z, side, wall_z ...)


func _init(lot: Dictionary) -> void:
	d = lot
	id = String(lot["id"])
	kind = String(lot["kind"])
	use = String(lot.get("use", kind))
	xf = MapPlan.lot_xform(lot)
	yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	var inv := xf.affine_inverse()
	var c := inv * Vector3(float(lot["x"]), xf.origin.y, float(lot["z"]))
	cx = c.x
	hw = float(lot["w"]) * 0.5
	front_z = c.z + float(lot["d"]) * 0.5
	back_z = c.z - float(lot["d"]) * 0.5
	var b: Dictionary = lot["bld"]
	bw = float(b["w"])
	bd = float(b["d"])
	n = number_of(lot)
	if lot.has("drive_end") and lot.has("curb"):
		var cu: Array = lot["curb"]
		var de: Array = lot["drive_end"]
		var a3 := inv * Vector3(float(cu[0]), xf.origin.y, float(cu[1]))
		var b3 := inv * Vector3(float(de[0]), xf.origin.y, float(de[1]))
		drive_a = Vector2(a3.x, a3.z)
		drive_b = Vector2(b3.x, b3.z)
		drive_w = float(lot.get("drive_w", 3.2))
		has_drive = drive_a.distance_to(drive_b) > 2.0


## The one number every choice on a lot comes from. Neighbours on a street have numbers two apart (odd side,
## even side), which the house and decoration tables turn into different looks.
static func number_of(lot: Dictionary) -> int:
	var road := String(lot.get("road", ""))
	if lot.has("number"):
		return int(lot["number"]) + int(road.hash() % 400) * 2
	return int(String(lot["id"]).hash() % 9973)


## A point given in the building's own space (y above the floor) as a world point.
func at(v: Vector3) -> Vector3:
	return xf * v


## A point of the lot as a world point ON THE GROUND (plus `up`).
func g(lx: float, lz: float, up: float = 0.0) -> Vector3:
	var w := xf * Vector3(lx, 0.0, lz)
	if absf(lx) < bw * 0.5 - 0.02 and absf(lz) < bd * 0.5 - 0.02:
		# inside the building box the plan's ground IS the level pad (MapPlan._pads: no blend inside a box)
		w.y = xf.origin.y + up
		h_fast += 1
		return w
	w.y = ground(w.x, w.z) + up
	return w


## MapPlan.height through a memo on a 6 cm grid (pavement strips, fence runs and gate posts of neighbours ask the
## same points again; 6 cm sideways changes a height by millimetres). build_areas() clears it when done.
static func ground(x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 16.0), roundi(z * 16.0))
	var v: Variant = _hmemo.get(key)
	if v != null:
		h_hits += 1
		return float(v)
	var t0 := Time.get_ticks_usec()
	var y := MapPlan.height(x, z)
	h_usec += Time.get_ticks_usec() - t0
	h_calls += 1
	_hmemo[key] = y
	return y


static var _hmemo: Dictionary = {}
static var h_hits := 0


static var h_calls := 0      # build profile: how often and how long the lots asked MapPlan for the ground
static var h_usec := 0
static var h_fast := 0       # ... and how often the pad answered without asking


func w2(lx: float, lz: float) -> Vector2:
	var w := xf * Vector3(lx, 0.0, lz)
	return Vector2(w.x, w.z)


## Placement of a model standing on the ground at lx / lz, turned by `turn` from the lot's facing.
func gx(lx: float, lz: float, turn: float, s: float, up: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + turn).scaled(Vector3.ONE * s), g(lx, lz, up))


func basis(turn: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw + turn)


## The z (own space) where a path that runs to the street at lx meets the sidewalk (the edge of the road's
## corridor). The road builder owns everything beyond it.
func reach(lx: float) -> float:
	var z := front_z - 0.3
	var last_ok := z
	while z < front_z + 2.6:
		var w := xf * Vector3(lx, 0.0, z)
		if MapPlan.road_dist(w.x, w.z) <= 0.02:
			return last_ok
		last_ok = z
		z += 0.1
	return front_z + 0.55


## Where the plan's driveway leaves the lot's side of the sidewalk (own x / z): the point on its line nearest
## the kerb that is still outside the road's corridor.
func drive_start() -> Vector2:
	var total := drive_a.distance_to(drive_b)
	var dir := (drive_a - drive_b) / maxf(total, 0.001)
	var t := 0.0
	var last_ok := drive_b
	var side := Vector2(-dir.y, dir.x) * (drive_w * 0.5 + 0.05)
	while t <= total:
		var q := drive_b + dir * t
		var w := xf * Vector3(q.x, 0.0, q.y)
		if MapPlan.road_dist(w.x, w.z) <= 0.02:
			break
		# both edges of the driveway must stay out of the corridor too (a turning circle's kerb is curved)
		var wl := xf * Vector3(q.x + side.x, 0.0, q.y + side.y)
		var wr := xf * Vector3(q.x - side.x, 0.0, q.y - side.y)
		if MapPlan.road_dist(wl.x, wl.z) <= 0.02 or MapPlan.road_dist(wr.x, wr.z) <= 0.02:
			break
		last_ok = q
		t += 0.1 if t > total - 7.0 else 0.5
	return last_ok


## The driveway's x (own space) where it crosses the line z.
func drive_x_at(z: float) -> float:
	var dz := drive_a.y - drive_b.y
	if absf(dz) < 0.01:
		return drive_b.x
	return lerpf(drive_b.x, drive_a.x, clampf((z - drive_b.y) / dz, 0.0, 1.0))


## Writes down what stands on this lot (see plan_lots.gd info()).
func note(family: String, door_local: Vector3, size: Vector3, more: Dictionary = {}) -> void:
	var row := {"kind": kind, "family": family, "door": xf * door_local, "yaw": yaw, "size": size, "units": 1,
		"address": String(d.get("address", "")), "district": String(d.get("district", ""))}
	for k: String in more:
		row[k] = more[k]
	_info[id] = row


static func info(lot_id: String) -> Dictionary:
	return _info.get(lot_id, {})


static func all_info() -> Dictionary:
	return _info
