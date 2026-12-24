class_name PlaneRules
extends RefCounted
## The flying rules as plain sums (no nodes): one set of numbers for the flight model (plane.gd), the read-out,
## the flight check tool and the unit tests. fp = the "plane" part of a Defs.VEHICLES row.
##
## FEEL RULES (what the numbers are tuned to, so the feel can be kept):
##  1. Let go of everything and the plane flies on, wings level, neither climbing nor sinking.
##  2. Hold a turn key and it banks, turns and holds its height by itself; let go and it rolls level.
##  3. It cannot be stalled by pulling: the nose stops rising a little before the wing gives up, with a buzz.
##  4. Engine off and hands off, it floats down nose-high at walking-pace sink and lands itself on flat ground.
##  5. Near the ground the air gets thick (cushion): the last metres are slower than the metres before.
##  6. Hitting anything never kills: a hard arrival bounces or tips the plane in a puff of snow, and R puts it back.

const G := 9.8
const RHO_K := 1.0   # air "thickness" factor; the ceiling thins it out

## landing marks
const GOOD := 0
const ROUGH := 1
const BAD := 2


static func stall_angle(fp: Dictionary) -> float:
	return (float(fp.clmax) - float(fp.cl0)) / float(fp.cla)


## Lift number of the wing for an angle of attack (radians). Straight line up to the stall; past it the lift only
## sags (to 70 %) and then fades like a flat board, so a stalled plane mushes down instead of dropping.
static func cl(alpha: float, fp: Dictionary) -> float:
	var clmax := float(fp.clmax)
	var a_st := stall_angle(fp)
	if alpha > a_st:
		var over := alpha - a_st
		return clmax * (1.0 - 0.3 * smoothstep(0.0, 0.21, over)) * clampf(1.0 - (alpha - 0.6) / 0.97, 0.0, 1.0)
	var lin := float(fp.cl0) + float(fp.cla) * alpha
	var clmin := -0.6 * clmax
	if lin < clmin:
		var a_neg := (clmin - float(fp.cl0)) / float(fp.cla)
		return clmin * clampf(1.0 - (a_neg - alpha - 0.2) / 0.97, 0.0, 1.0)
	return lin


## Drag number: skin + what making lift costs + a flat-board term at big angles (a mushing plane is slowed).
static func cd(alpha: float, lift_c: float, fp: Dictionary) -> float:
	var s := sin(alpha)
	return float(fp.cd0) + float(fp.ki) * lift_c * lift_c + 1.1 * s * s * smoothstep(0.2, 0.5, absf(alpha))


## Newtons of lift (or drag) per unit of coefficient at 1 m/s: chosen so that the plane carries its own
## weight exactly at the stall speed with the wing at its best.
static func q_area(mass: float, fp: Dictionary) -> float:
	return mass * G / (float(fp.vs) * float(fp.vs) * float(fp.clmax))


## Pull of the propeller at a throttle (0..1) and a forward air speed.
static func thrust(throttle: float, v_fwd: float, fp: Dictionary) -> float:
	return float(fp.thrust) * clampf(throttle, 0.0, 1.0) * clampf(1.0 - v_fwd / float(fp.v0), 0.0, 1.0)


## How much the controls bite at an air speed (0 = none, 1 = at the stall speed, a little more above).
static func authority(speed: float, fp: Dictionary) -> float:
	var r := speed / float(fp.vs)
	return clampf(r * r, 0.0, 1.5)


## Turn rate (radians per second) of a balanced turn at a bank angle and speed.
static func turn_rate(bank: float, speed: float) -> float:
	return G * tan(bank) / maxf(speed, 1.0)


static func turn_radius(bank: float, speed: float) -> float:
	return speed * speed / maxf(G * tan(absf(bank)), 0.01)


## Level-flight sums for one speed: [lift number needed, drag in N, pull at full throttle in N].
static func level_at(v: float, mass: float, fp: Dictionary) -> Array:
	var qa := q_area(mass, fp)
	var need := mass * G / (qa * v * v)
	var alpha := (need - float(fp.cl0)) / float(fp.cla)
	return [need, qa * v * v * cd(alpha, need, fp), thrust(1.0, v, fp)]


## Fastest level speed at full throttle (m/s), by halving.
static func top_speed(mass: float, fp: Dictionary) -> float:
	var lo := float(fp.vs)
	var hi := float(fp.v0)
	for _i in 40:
		var mid := (lo + hi) * 0.5
		var l := level_at(mid, mass, fp)
		if float(l[2]) > float(l[1]):
			lo = mid
		else:
			hi = mid
	return lo


## Best climb in m/s at full throttle and the speed it happens at: [climb, speed].
static func best_climb(mass: float, fp: Dictionary) -> Array:
	var best := 0.0
	var at := float(fp.vs)
	var v := float(fp.vs) * 1.05
	while v < float(fp.v0):
		var l := level_at(v, mass, fp)
		var c := (float(l[2]) - float(l[1])) * v / (mass * G)
		if c > best:
			best = c
			at = v
		v += 0.5
	return [best, at]


## Best glide with the engine off: [metres forward per metre down, speed].
static func best_glide(mass: float, fp: Dictionary) -> Array:
	var best := 0.0
	var at := float(fp.vs)
	var v := float(fp.vs) * 1.05
	while v < float(fp.v0):
		var l := level_at(v, mass, fp)
		var r := mass * G / float(l[1])
		if r > best:
			best = r
			at = v
		v += 0.5
	return [best, at]


## The mark for a touchdown. sink = metres per second downwards, bank / pitch in degrees (pitch: nose up +),
## slip = sideways speed over the ground, speed = forward speed. "Roughly level and slow enough" is GOOD.
static func grade_landing(sink: float, bank_deg: float, pitch_deg: float, slip: float, speed: float, fp: Dictionary) -> int:
	var soft := float(fp.get("soft", 1.0))   # bush planes forgive more
	var vs := float(fp.vs)
	if sink > 6.0 * soft or absf(bank_deg) > 28.0 or pitch_deg < -12.0 or pitch_deg > 30.0 or absf(slip) > 9.0 or speed > vs * 3.2:
		return BAD
	if sink > 3.0 * soft or absf(bank_deg) > 12.0 or pitch_deg < -4.0 or pitch_deg > 19.0 or absf(slip) > 4.5 or speed > vs * 2.2:
		return ROUGH
	return GOOD


static func grade_name(g: int) -> String:
	return ["good", "rough", "bad"][clampi(g, 0, 2)]


## The turn-back at the edge of the map: 0 inside, rising to 1 over `margin` metres past the line.
static func edge_push(pos: Vector2, half: float, margin: float) -> float:
	var over := maxf(absf(pos.x), absf(pos.y)) - half
	return clampf(over / maxf(margin, 1.0), 0.0, 1.0)


## The same for any rectangle (the new map is not a square round the origin).
static func edge_push_rect(pos: Vector2, r: Rect2, margin: float) -> float:
	var over := maxf(maxf(r.position.x - pos.x, pos.x - r.end.x), maxf(r.position.y - pos.y, pos.y - r.end.y))
	return clampf(over / maxf(margin, 1.0), 0.0, 1.0)


## How much nose-up is left under the ceiling: 1 well below, 0 at the ceiling.
static func ceiling_room(alt: float, ceiling: float, band: float) -> float:
	return clampf((ceiling - alt) / maxf(band, 1.0), 0.0, 1.0)
