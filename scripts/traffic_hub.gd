class_name TrafficHub
extends Node
## Runs the town traffic: on the host (and offline) it steps the simulation in every physics tick (each
## car at its own pace, see TrafficCar.host_tick) and sends every other player a small batch of car
## states a few times a second; on clients it applies those batches and lets the cars glide along their
## lanes in between. In every picture the cars glide on screen (TrafficCar.draw_all).
##
## Message (unreliable, host -> one peer, the players take turns): seq u16, count u8, then 7 bytes per car:
##   car id u8 | lane/curve id u16 | distance u16 (2 cm steps) | speed u8 (0.1 m/s) | flags u8
## Cars near that player are in every message; far cars take turns (each about once a second).
## A car the host stops mentioning has left the road: clients hide it after 3 seconds.
## Late joiners need nothing special: the first second of messages brings every car.

const SEND_EVERY := 0.2
const NEAR := 170.0
const TURNS := 5
const CAR_BYTES := 7

static var last_seq := -1
static var paused := false   # picture tours: freeze the traffic for a close-up
static var bytes_sent := 0
# clients: how far off our guess was each time the host told us where a car is
static var err_sum := 0.0
static var err_n := 0
static var err_max := 0.0
static var bytes_in := 0
# soak test bookkeeping
static var _soak_overlaps := 0
static var _soak_max_wait := 0.0
static var _soak_bytes := 0
static var _soak_steps := 0
static var _soak_cars_sum := 0
static var _soak_moved := 0.0
# bench (--shot trafficrush_bench): what the traffic costs, summed until bench_reset()
static var bench_tick_us := 0      # inside physics ticks (stepping the cars, sending)
static var bench_ticks := 0
static var bench_pic_us := 0       # inside pictures (gliding the cars on screen)
static var bench_pics := 0
static var bench_worst_tick_us := 0

var _t := 0.0
var _seq := 0
var _rot := 0
var _send_i := -1
var _log_t := 0.0
var _log_bytes := 0
var _boot := 0
var _cost_us := 0
var _cost_n := 0
var _cost_worst := 0
var _pic_us := 0
var _pic_n := 0
var _steps0 := 0


func _ready() -> void:
	last_seq = -1
	process_priority = 100   # draw after the camera and the players have moved this picture


func _physics_process(delta: float) -> void:
	if TrafficCar.fast or paused:
		return
	var tb := Time.get_ticks_usec()
	_tick(delta)
	var used := Time.get_ticks_usec() - tb
	bench_tick_us += used
	bench_ticks += 1
	bench_worst_tick_us = maxi(bench_worst_tick_us, used)
	_cost_us += used
	_cost_n += 1
	_cost_worst = maxi(_cost_worst, used)


## Every picture: the cars glide on screen between their brain steps (see TrafficCar.draw_all).
func _process(_delta: float) -> void:
	if TrafficCar.fast or paused:
		return
	var tb := Time.get_ticks_usec()
	# the traffic clock at this picture: the last physics tick plus how far we are into the next one
	TrafficCar.draw_all(TrafficCar._sim_t + Engine.get_physics_interpolation_fraction() * TrafficCar._tick_len)
	var used := Time.get_ticks_usec() - tb
	bench_pic_us += used
	bench_pics += 1
	_pic_us += used
	_pic_n += 1


static func bench_reset() -> void:
	bench_tick_us = 0
	bench_ticks = 0
	bench_pic_us = 0
	bench_pics = 0
	bench_worst_tick_us = 0


func _tick(delta: float) -> void:
	if Net.is_host():
		if _boot < 20:
			_boot += 1
			if _boot == 20:
				check_lanes()
		TrafficCar.host_tick(delta)
		_send_turns(delta)
		_log_t += delta
		if _log_t >= 30.0:
			print("[traffic] host: %d cars out, traffic takes %.2f ms per frame (physics tick; worst %.2f) + %.2f ms per picture, %.0f car steps a second, %.0f bytes/s to all players together" % [
				TrafficCar.active_count(), float(_cost_us) / 1000.0 / maxf(1.0, float(_cost_n)), float(_cost_worst) / 1000.0,
				float(_pic_us) / 1000.0 / maxf(1.0, float(_pic_n)), float(TrafficCar.stat_thinks - _steps0) / _log_t, float(_log_bytes) / _log_t])
			_log_reset()
	else:
		TrafficCar.client_tick(delta)
		_log_t += delta
		if _log_t >= 30.0:
			print("[traffic] client: %d cars shown, %.0f bytes/s in, average catch-up %.2f m, worst %.1f m | traffic takes %.2f ms per physics tick (worst %.2f) + %.2f ms per picture" % [
				TrafficCar.active_count(), float(bytes_in) / _log_t, err_sum / maxf(1.0, float(err_n)), err_max,
				float(_cost_us) / 1000.0 / maxf(1.0, float(_cost_n)), float(_cost_worst) / 1000.0, float(_pic_us) / 1000.0 / maxf(1.0, float(_pic_n))])
			_log_reset()
			bytes_in = 0
			err_sum = 0.0
			err_n = 0
			err_max = 0.0


func _log_reset() -> void:
	_log_t = 0.0
	_log_bytes = 0
	_cost_us = 0
	_cost_n = 0
	_cost_worst = 0
	_pic_us = 0
	_pic_n = 0
	_steps0 = TrafficCar.stat_thinks


## Each player still gets one message every SEND_EVERY seconds, but the players take turns (one message
## per slot), so with many players no single tick packs them all.
func _send_turns(delta: float) -> void:
	var ids := Net.targets()
	if ids.is_empty():
		_t = 0.0
		return
	var slot := SEND_EVERY / float(ids.size())
	_t += delta
	if _t < slot:
		return
	_t = minf(_t - slot, slot)   # (after a hitch: carry on, no burst)
	_send_i += 1
	if _send_i >= ids.size():
		_send_i = 0
		_rot = (_rot + 1) % TURNS
	_send_to(ids[_send_i])


## Host, once, just after the world is built: is anything solid standing on a lane (a building put on
## the road)? Those lanes are closed so no car drives through it. Clients just show what the host sends.
func check_lanes() -> void:
	var parent := get_parent() as Node3D
	if parent == null or TrafficGraph.lanes == 0:
		return
	var space := parent.get_world_3d().direct_space_state
	# a ball as wide as a car, from knee to roof height: kerbs and pavements (low) do not count, a sign
	# post, a parked car or a house wall within a car's half width of the lane does
	var shape := SphereShape3D.new()
	shape.radius = 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	var blocked: Array = []
	var blocked_conns: Array = []
	for l in TrafficGraph.segs.size():
		var sg: TrafficGraph.Seg = TrafficGraph.segs[l]
		var s := 1.0 if sg.kind == 0 else 0.5
		var hit := false
		while s < sg.length and not hit:
			var p := TrafficGraph.pos(l, s)
			q.transform = Transform3D(Basis(), p + Vector3(0, 1.3, 0))
			for h in space.intersect_shape(q, 4):
				var body := h["collider"] as StaticBody3D
				if body != null and not body.is_in_group("ground"):
					hit = true
					if sg.kind == 0:
						blocked.append(l)
					else:
						blocked_conns.append(l)
					var what := ""
					for ch in body.get_children():
						var cs := ch as CollisionShape3D
						if cs != null and cs.shape is BoxShape3D:
							what = "box %s centred %s" % [(cs.shape as BoxShape3D).size, cs.global_position]
					print("[traffic] %s %d closed: something solid stands on the road at (%.0f, %.0f): %s %s" % [
						"lane" if sg.kind == 0 else "junction turn", l, p.x, p.z, body.get_path(), what])
					break
			s += 2.0 if sg.kind == 0 else 1.0
	if blocked.is_empty() and blocked_conns.is_empty():
		return
	var n := TrafficGraph.close_lanes(blocked, blocked_conns)
	TrafficCar.clear_closed()
	print("[traffic] %d of %d lanes and %d junction turns closed (%d lanes have something solid on them, the others only lead there); %d cars out" % [
		n, TrafficGraph.lanes, blocked_conns.size(), blocked.size(), TrafficCar.active_count()])


func _send_to(id: int) -> void:
	_seq = (_seq + 1) & 0xFFFF
	var players := get_node_or_null("../../Players")
	var pn: Node3D = players.get_node_or_null(str(id)) as Node3D if players else null
	var buf := pack(pn.global_position if pn else Vector3.INF, _seq, _rot)
	_log_bytes += buf.size()
	bytes_sent += buf.size()
	_state.rpc_id(id, buf)


## The message for a player standing at `at` (Vector3.INF = unknown: send every car).
static func pack(at: Vector3, seq: int, rot: int) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(3 + CAR_BYTES * mini(TrafficCar.cars.size(), 255))
	buf.encode_u16(0, seq & 0xFFFF)
	var n := 0
	var near2 := NEAR * NEAR
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if not c.active or c.id > 255 or n >= 255:
			continue
		if c.id % TURNS != rot and at != Vector3.INF:
			# (where the body is: the newest brain step, or a moment behind it near a player - plenty for 170 m)
			var p := c.global_position if not TrafficCar.fast else TrafficGraph.pos(c.seg, c.s)
			if (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z) > near2:
				continue
		var o := 3 + n * CAR_BYTES
		buf.encode_u8(o, c.id)
		buf.encode_u16(o + 1, c.seg)
		buf.encode_u16(o + 3, clampi(int(round(c.s * 50.0)), 0, 65535))
		buf.encode_u8(o + 5, clampi(int(round(c.v * 10.0)), 0, 255))
		buf.encode_u8(o + 6, c.net_flags())
		n += 1
	buf.encode_u8(2, n)
	buf.resize(3 + CAR_BYTES * n)
	return buf


@rpc("authority", "call_remote", "unreliable")
func _state(buf: PackedByteArray) -> void:
	if multiplayer.get_remote_sender_id() != 1 or Net.is_host():
		return
	bytes_in += buf.size()
	unpack(buf)


## Check a message and apply it. Returns false (and changes nothing) if it is malformed or old.
static func unpack(buf: PackedByteArray) -> bool:
	var size := buf.size()
	if size < 3 or (size - 3) % CAR_BYTES != 0:
		return false
	var n := buf.decode_u8(2)
	if size != 3 + n * CAR_BYTES:
		return false
	var seq := buf.decode_u16(0)
	if last_seq >= 0:
		var ahead := (seq - last_seq) & 0xFFFF
		if ahead == 0 or ahead > 0x8000:
			return false  # a late or repeated message
	var seg_count := TrafficGraph.segs.size()
	var car_count := TrafficCar.cars.size()
	for k in n:
		var o := 3 + k * CAR_BYTES
		if buf.decode_u8(o) >= car_count or buf.decode_u16(o + 1) >= seg_count:
			return false
	last_seq = seq
	for k in n:
		var o := 3 + k * CAR_BYTES
		var c: TrafficCar = TrafficCar.cars[buf.decode_u8(o)]
		c.net_set(buf.decode_u16(o + 1), float(buf.decode_u16(o + 3)) / 50.0, float(buf.decode_u8(o + 5)) / 10.0, buf.decode_u8(o + 6))
	return true


# ======================================================================== soak test
## Drives the traffic at full speed with nothing drawn, counting cars inside each other and cars
## that had to be rescued. main.gd (--shot trafficsoak) calls begin, run (in chunks), report.
static func soak_begin() -> void:
	TrafficCar.fast = true
	TrafficCar.stat_respawns = 0
	_soak_overlaps = 0
	_soak_max_wait = 0.0
	_soak_bytes = 0
	_soak_steps = 0
	_soak_cars_sum = 0
	_soak_moved = 0.0


## `progress` 0..1: first half at full rush hour, second half the level swings down and up again
## (cars leave and come back).
static func soak_run(steps: int, progress: float) -> void:
	var dt := 1.0 / 30.0
	TrafficCar.level_override = 1.0 if progress < 0.5 else 0.55 + 0.45 * cos((progress - 0.5) * 2.0 * TAU * 1.5)
	for i in steps:
		TrafficCar.step_all(dt)
		_soak_steps += 1
		if _soak_steps % 6 == 0:
			_soak_bytes += pack(MapBuilder.PLAZA, _soak_steps / 6, (_soak_steps / 6) % TURNS).size()
		if _soak_steps % 10 == 0:
			_soak_overlaps += count_overlaps()
			for x in TrafficCar.cars:
				var c: TrafficCar = x
				if c.active:
					_soak_cars_sum += 1
					_soak_max_wait = maxf(_soak_max_wait, c.wait)
					_soak_moved += c.v * dt * 10.0


## How many pairs of cars are inside each other right now (car-sized boxes, slightly shrunk).
static func count_overlaps() -> int:
	var ps: Array = []
	var fs: Array = []
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if not c.active:
			continue
		var p := c.where()   # (beside the lane when in a kerb bay)
		var a := c.where_at(c.s + 1.6) - c.where_at(c.s - 1.6)
		ps.append(Vector2(p.x, p.z))
		fs.append(Vector2(a.x, a.z).normalized())
	var hits := 0
	for i in ps.size():
		for k in range(i + 1, ps.size()):
			var d: Vector2 = (ps[k] as Vector2) - (ps[i] as Vector2)
			if d.length_squared() < 4.4 * 4.4 and _boxes_overlap(ps[i], fs[i], ps[k], fs[k]):
				hits += 1
	return hits


static func _boxes_overlap(pa: Vector2, fa: Vector2, pb: Vector2, fb: Vector2) -> bool:
	var hl := 1.7
	var hw := 0.85
	var d := pb - pa
	for ax in [fa, Vector2(-fa.y, fa.x), fb, Vector2(-fb.y, fb.x)]:
		var axis: Vector2 = ax
		var ra := hl * absf(fa.dot(axis)) + hw * absf(Vector2(-fa.y, fa.x).dot(axis))
		var rb := hl * absf(fb.dot(axis)) + hw * absf(Vector2(-fb.y, fb.x).dot(axis))
		if absf(d.dot(axis)) > ra + rb:
			return false
	return true


static func soak_report(hours: float) -> String:
	var sim_s := float(_soak_steps) / 30.0
	var samples := maxi(1, _soak_steps / 10)
	var avg_cars := float(_soak_cars_sum) / float(samples)
	var waiting := 0
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if c.active and c.wait > 60.0:
			waiting += 1
	return "[traffic] soak: cars=%d overlaps=%d stuck=%d max_wait=%.1fs | %.1f in-game hours, avg %.0f cars out, avg speed %.1f m/s, %.0f bytes/s per player (at the plaza)" % [
		TrafficCar.cars.size(), _soak_overlaps, TrafficCar.stat_respawns + waiting, _soak_max_wait, hours, avg_cars,
		_soak_moved / maxf(1.0, float(_soak_cars_sum) * (1.0 / 30.0) * 10.0), float(_soak_bytes) / maxf(1.0, sim_s)]
