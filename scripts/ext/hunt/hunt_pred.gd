class_name HuntPred
extends RefCounted
## Hunt seat: the predators' brain (wolves, wild dogs), run by the HOST inside HuntGame for areas of kind
## "wild" only (docs/full/GAME_DESIGN.md 13.2, 13.3). A pack rests near its den, WATCHES a player on foot
## within 60 m (one howl, so you know), FOLLOWS within 35 m by circling at 12 to 15 m for at least 8
## seconds, then ONE animal LUNGES: the player tumbles, loses a little energy, and the pack backs off and
## circles again. Never two tumbles within six seconds per player, nobody is ever hurt.
## A lunge only ever happens to a player INSIDE the signed area (following may reach a little past its edge).
## They keep away from: players in a vehicle, a horn (25 m, a minute), a flare (40 m, two minutes), a shot
## (30 m, half a minute), a hit (20 s), and anything within 10 m of a lit lantern. They never go further
## than a short stretch past the edge of their area. "Peaceful wildlife" (HuntExt.peace): they never lunge.

const TROT := 4.6


static func scare_one(a: HuntGame.Area, b: HuntGame.Beast, from: Vector3, secs: float) -> void:
	if a.thief == b:
		a.thief = null
	b.scared_t = maxf(b.scared_t, secs)
	b.scare_from = from
	b.st = HuntGame.SCARED
	if a.lunger == b:
		a.lunger = null


## How far from the centre a predator of this area may be.
static func reach(a: HuntGame.Area) -> float:
	return a.r + HuntZones.over(a.id)


## Keep a point inside the area's reach and out of every lantern's light.
static func fix(a: HuntGame.Area, p: Vector3) -> Vector3:
	var q := HuntZones.clamp_in(a.id, p, -HuntZones.over(a.id) + 3.0)     # (a running animal swings a little wide)
	if not HuntZones.free_at(q.x, q.z):
		q = HuntZones.free_near(a.id, q, 24.0, false)      # (never into a house lot: round it)
	for l: Vector3 in a.lights:
		var d := Vector3(q.x - l.x, 0.0, q.z - l.z)
		if d.length() < HuntDefs.LIGHT_M + 1.5:
			d = d.normalized() if d.length() > 0.1 else Vector3(1, 0, 0)
			q = Vector3(l.x, 0.0, l.z) + d * (HuntDefs.LIGHT_M + 1.5)
	return q


static func _lit(a: HuntGame.Area, p: Vector3) -> bool:
	for l: Vector3 in a.lights:
		if Vector2(p.x - l.x, p.z - l.z).length() < HuntDefs.LIGHT_M:
			return true
	return false


## May the pack lunge at this player right now?
static func can_lunge(g: HuntGame, a: HuntGame.Area, target: Player, ppl: Array, dogs: bool) -> bool:
	if HuntExt.peace or target == null or target.state != "walk" or target.seat_vehicle != null:
		return false
	if g._now() - float(g._tumble_t.get(target.peer_id, -100.0)) < HuntDefs.TUMBLE_GAP:
		return false
	var tp := target.global_position
	if HuntZones.edge_dist(a.id, tp) > 0.0 or _lit(a, tp):
		return false      # only inside the signed area itself: never at its sign, never on the way in
	if dogs:
		var together := 0
		for row: Array in ppl:
			if (row[1] as Vector3).distance_to(tp) < 10.0:
				together += 1
		if together >= HuntDefs.PACK_SAFE:
			return false
	return true


## 13.2: a meat quarter left on the ground inside the area for 20 seconds is taken: the nearest calm animal
## trots to it and runs off with it (the quarter is gone). Dropping one is a way out.
static func _bait(a: HuntGame.Area, dt: float) -> void:
	if a.thief != null and (not a.thief.alive or ItemsExt.row_of(a.bait_id).is_empty()):
		a.thief = null
	var seen := {}
	for sp: String in HuntDefs.SPECIES:
		if HuntDefs.cuts_per_quarter(sp) <= 0:
			continue
		for id: int in (ItemsExt.by_kind.get(HuntDefs.quarter_kind(sp), {}) as Dictionary):
			var r: Array = ItemsExt.rows[id]
			if String(r[ItemsExt.I_WHERE]) != "":
				continue
			var p := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
			if HuntZones.edge_dist(a.id, p) < 0.0 and not _lit(a, p):
				seen[id] = float(a.bait.get(id, 0.0)) + dt
	a.bait = seen
	if a.thief != null:
		return
	for id: int in seen:
		if float(seen[id]) < HuntDefs.BAIT_SECS:
			continue
		var r2 := ItemsExt.row_of(id)
		var at := Vector3(float(r2[ItemsExt.I_X]), float(r2[ItemsExt.I_Y]), float(r2[ItemsExt.I_Z]))
		var best: HuntGame.Beast = null
		for b: HuntGame.Beast in a.beasts:
			if b.alive and HuntDefs.is_predator(b.sp) and b.scared_t <= 0.0 and a.lunger != b \
					and (best == null or b.pos.distance_to(at) < best.pos.distance_to(at)):
				best = b
		if best:
			a.thief = best
			a.bait_id = id
			best.st = HuntGame.CIRCLE
			print("[hunt] a %s of %s goes for the quarter left on the ground" % [best.sp, a.id])
		return


## Four times a second per awake wild area: who the pack is after and what each animal does next.
static func think(g: HuntGame, a: HuntGame.Area, dt: float) -> void:
	a.lights = HuntExt.lights_in(a.c, reach(a) + HuntDefs.LIGHT_M)     # a lantern set down counts at once
	_bait(a, dt)
	var ppl := g.people()
	# the pack goes for the player on foot nearest to the middle of the animals that are not running away
	var mid := Vector3.ZERO
	var n := 0
	var dogs := false
	for b: HuntGame.Beast in a.beasts:
		if b.alive and HuntDefs.is_predator(b.sp):
			if b.sp == "dog":
				dogs = true
			if b.scared_t <= 0.0:
				mid += b.pos
				n += 1
	if n == 0:
		a.target_node = null
		a.circle_t = 0.0
		return
	mid /= float(n)
	var best: Player = null
	var best_d := INF
	for row: Array in ppl:
		if bool(row[3]):
			continue      # in a vehicle: they keep away
		var d := (row[1] as Vector3).distance_to(mid)
		if d < best_d:
			best_d = d
			best = row[0]
	a.target_node = best
	if best:
		a.target_pos = best.global_position
	var inside := best != null and HuntZones.edge_dist(a.id, a.target_pos) < HuntZones.over(a.id)
	var circling := 0
	# 13.1: wolves are bolder at night (21:30 to 06:00): they notice and follow from further, circle less long
	var hr := Game.hour()
	var bold := 1.25 if (hr >= 21.5 or hr < 6.0) else 1.0
	var nearest: HuntGame.Beast = null
	var nearest_d := INF
	for b: HuntGame.Beast in a.beasts:
		if not b.alive or not HuntDefs.is_predator(b.sp) or b.scared_t > 0.0 or a.lunger == b or a.thief == b:
			continue
		if b.st == HuntGame.BACK and b.t > 0.0:
			continue
		var d := b.pos.distance_to(a.target_pos) if best else INF
		if inside and d < HuntDefs.FOLLOW_M * bold:
			b.st = HuntGame.CIRCLE
			circling += 1
			if d < nearest_d:
				nearest_d = d
				nearest = b
		elif d < HuntDefs.WATCH_M * bold:
			b.st = HuntGame.ALERT
		elif b.st != HuntGame.GRAZE:
			b.st = HuntGame.GRAZE
			b.t = 1.0
	if circling > 0:
		a.circle_t += dt
	else:
		a.circle_t = maxf(0.0, a.circle_t - dt * 2.0)
	if a.lunger == null and nearest != null and a.circle_t >= HuntDefs.CIRCLE_SECS / bold and can_lunge(g, a, best, ppl, dogs):
		a.lunger = nearest
		a.lunge_t = 4.0
		nearest.st = HuntGame.LUNGE
		print("[hunt] a %s of %s lunges at %d" % [nearest.sp, a.id, best.peer_id])


## Every tick for every predator of an awake area.
static func move(g: HuntGame, a: HuntGame.Area, b: HuntGame.Beast, delta: float) -> void:
	var lk := HuntDefs.look(b.sp)
	var tgt := a.target_node
	var has := tgt != null and is_instance_valid(tgt)
	if has:
		a.target_pos = tgt.global_position
	if a.thief == b and b.scared_t <= 0.0:
		var r := ItemsExt.row_of(a.bait_id)
		if r.is_empty():
			a.thief = null
		else:
			b.st = HuntGame.CIRCLE
			b.goal = Vector3(float(r[ItemsExt.I_X]), 0.0, float(r[ItemsExt.I_Z]))
			if g._walk_to(b, TROT, delta, 0.9):
				# it has it: the quarter is gone and the animal runs off with it
				var at := b.goal
				ItemsExt.remove(a.bait_id)
				a.thief = null
				a.bait.erase(a.bait_id)
				scare_one(a, b, at - HuntDefs.forward(b.yaw) * 3.0, 15.0)
				g.stat_baits += 1
				print("[hunt] a %s of %s ran off with a quarter" % [b.sp, a.id])
			return
	if b.scared_t > 0.0:
		b.scared_t -= delta
		b.st = HuntGame.SCARED
		var away := Vector3(b.pos.x - b.scare_from.x, 0.0, b.pos.z - b.scare_from.z)
		var far := away.length()
		away = away.normalized() if far > 0.5 else HuntDefs.forward(b.yaw)
		if far < 45.0:
			b.goal = fix(a, b.pos + away * 12.0)
			if g._walk_to(b, float(lk.run), delta, 1.0) and far > 20.0:
				b.speed = move_toward(b.speed, 0.0, delta * 8.0)
		else:
			b.speed = move_toward(b.speed, 0.0, delta * 6.0)
			b.yaw = lerp_angle(b.yaw, atan2(-away.x, -away.z), minf(1.0, delta * 3.0))
		if b.scared_t <= 0.0:
			b.st = HuntGame.GRAZE
			b.t = 2.0
		return
	match b.st:
		HuntGame.GRAZE:
			if b.t > 0.0:
				b.t -= delta
				b.speed = move_toward(b.speed, 0.0, delta * 4.0)
				if b.t <= 0.0:
					var ang := g._rng.randf() * TAU
					b.goal = fix(a, a.den + Vector3(sin(ang), 0, cos(ang)) * g._rng.randf_range(2.0, 11.0))
			elif g._walk_to(b, float(lk.walk), delta, 0.6):
				b.t = g._rng.randf_range(3.0, 8.0)
		HuntGame.ALERT:
			b.speed = move_toward(b.speed, 0.0, delta * 6.0)
			if has:
				var to := a.target_pos - b.pos
				b.yaw = lerp_angle(b.yaw, atan2(to.x, to.z), minf(1.0, delta * 4.0))
		HuntGame.CIRCLE:
			if not has:
				b.st = HuntGame.GRAZE
				return
			# round the player on its own ring (12 to 15 m): it always heads for a point a little further
			# along the ring from where it is, so it comes in from the side and never runs through you;
			# too close, it backs out first. Now and then it stops and stares.
			var ring := lerpf(HuntDefs.CIRCLE_MIN, HuntDefs.CIRCLE_MAX, 0.5 + 0.5 * sin(b.phase * 3.0))
			var rel := Vector3(b.pos.x - a.target_pos.x, 0.0, b.pos.z - a.target_pos.z)
			var dist := rel.length()
			var bearing := atan2(rel.x, rel.z)
			var lead := 0.5 * (1.0 if b.slot % 2 == 0 else -1.0)
			if dist < ring - 1.5:
				lead *= 0.2
			elif dist > ring + 6.0:
				lead *= 0.4
			b.goal = fix(a, a.target_pos + Vector3(sin(bearing + lead), 0, cos(bearing + lead)) * ring)
			var stare := sin(g._clock * 0.7 + b.phase) > 0.72 and absf(dist - ring) < 2.5
			if stare or g._walk_to(b, TROT if dist > ring - 1.5 else float(lk.run), delta, 0.7):
				b.speed = move_toward(b.speed, 0.0, delta * 6.0)
				var to := a.target_pos - b.pos
				b.yaw = lerp_angle(b.yaw, atan2(to.x, to.z), minf(1.0, delta * 4.0))
		HuntGame.LUNGE:
			a.lunge_t -= delta
			if not has or a.lunge_t <= 0.0 or tgt.state != "walk" or tgt.seat_vehicle != null or _lit(a, a.target_pos) or HuntExt.peace \
					or HuntZones.edge_dist(a.id, a.target_pos) > 3.0:
				_back_off(a, b)
				return
			b.goal = a.target_pos
			if g._walk_to(b, float(lk.run), delta, 1.5):
				_knock(g, a, b, tgt)
				_back_off(a, b)
		HuntGame.BACK:
			b.t -= delta
			var from := a.target_pos if has else b.scare_from
			var away := Vector3(b.pos.x - from.x, 0.0, b.pos.z - from.z)
			away = away.normalized() if away.length() > 0.3 else HuntDefs.forward(b.yaw)
			b.goal = fix(a, b.pos + away * 8.0)
			g._walk_to(b, float(lk.run) * 0.8, delta, 0.5)
			if b.t <= 0.0:
				b.st = HuntGame.CIRCLE if has else HuntGame.GRAZE


static func _back_off(a: HuntGame.Area, b: HuntGame.Beast) -> void:
	b.st = HuntGame.BACK
	b.t = 2.6
	if a.lunger == b:
		a.lunger = null
	a.circle_t = 0.0


## The lunge lands: the player tumbles (the combat seat's knock-over: two seconds on the ground, five
## seconds in which nothing knocks them again), drops what they hold and loses a little energy.
static func _knock(g: HuntGame, a: HuntGame.Area, b: HuntGame.Beast, tgt: Player) -> void:
	var cn := CombatExt.net(g.get_tree())
	if cn == null:
		return
	var d := Vector3(tgt.global_position.x - b.pos.x, 0.0, tgt.global_position.z - b.pos.z)
	var dir := d.normalized() if d.length() > 0.05 else HuntDefs.forward(b.yaw)
	if not cn.host_swat(tgt, dir * CombatExt.PUSH + Vector3(0.0, CombatExt.PUSH_UP, 0.0), b.pos, "A %s knocked you over!" % HuntDefs.label(b.sp).to_lower()):
		return
	g._tumble_t[tgt.peer_id] = g._now()
	g.stat_tumbles += 1
	print("[hunt] a %s of %s knocked %d over" % [b.sp, a.id, tgt.peer_id])
	if tgt.peer_id == Net.my_id():
		g.lunged(HuntDefs.LUNGE_ENERGY)
	else:
		g.lunged.rpc_id(tgt.peer_id, HuntDefs.LUNGE_ENERGY)
	HuntExt.host_drop_held(tgt.peer_id, tgt.global_position)
