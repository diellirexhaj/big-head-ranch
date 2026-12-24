class_name HuntGame
extends Node3D
## Hunt seat: every game animal (deer) and every predator (wolves, wild dogs) of the hunting grounds and
## wild areas. One per world, fixed name "HuntGame", built by HuntExt.build on every PC so the remote
## calls find it everywhere.
## The HOST moves them and decides everything (who notices whom, who runs, who lunges, what a shot does);
## friends near an area get its animals' places about ten times a second and glide between them. An area
## nobody is near is asleep: no ticking, no sending, its animals not even built. Which animals were taken
## today lives in HuntExt state (saved, sent to late joiners); they are back at 05:00.
## Deer brain here; the predators' brain is scripts/ext/hunt/hunt_pred.gd (HuntPred).

static var inst: HuntGame = null

const GRAZE := 0     # deer: grazing; predators: resting near the den
const ALERT := 1     # head up, watching a player
const FLEE := 2      # deer: running to a new place
const CIRCLE := 3    # predators: following, circling a player
const LUNGE := 4     # predators: one of them jumps
const SCARED := 5    # predators: running from a horn, a flare, a shot
const BACK := 6      # predators: backing off after a lunge

const WAKE_M := 45.0         # host: a player this close to an area's edge and it is awake (deer notice at 45 m)
const SEE_M := 80.0          # this PC: the camera this close to the edge and its animals are built and shown
const FAR_ANIM := 0.2        # seconds between two moves of an animal's legs while its area is asleep
const SEND_EVERY := 0.1
const THINK_EVERY := 0.25
const LOOK_EVERY := 0.5


class Beast:
	var ai := 0
	var slot := 0            # index inside its area's list (what the save remembers as "gone")
	var zone := ""
	var sp := "deer"
	var model := "deer"
	var group := 0
	var alive := true
	var pos := Vector3.ZERO
	var yaw := 0.0
	var st := 0
	var hp := 1
	# host brain
	var goal := Vector3.ZERO
	var t := 0.0
	var speed := 0.0
	var scared_t := 0.0
	var scare_from := Vector3.ZERO
	var phase := 0.0
	var avoid := 0.0
	var avoid_t := 0.0
	var hy := Vector3.INF     # where the ground height was last asked
	# what this PC shows
	var node: Node3D = null
	var body: HumanBody = null
	var to_pos := Vector3.ZERO
	var to_yaw := 0.0
	var shown := Vector3.ZERO
	var shown_st := -1
	var vspd := 0.0
	var eat_t := 0.0
	# the boar's one charge (9.1): it runs at the shooter once, they tumble, no harm
	var charged := false
	var charge_peer := 0


class Area:
	var id := ""
	var c := Vector3.ZERO
	var r := 0.0
	var wild := false
	var beasts: Array = []
	var anchors: Array = []      # deer: one grazing place per group
	var awake := false           # host: a player is near
	var seen := false            # this PC: the camera is near
	var send_t := 0.0
	var think_t := 0.0
	var packet_t := -100.0       # friend: when the host last sent this area
	var anim_acc := 0.0          # this PC: time saved up for the animals' legs while the area is asleep
	# the pack (HuntPred)
	var circle_t := 0.0
	var lunger: Beast = null
	var lunge_t := 0.0
	var bait: Dictionary = {}    # host: item id of a meat quarter lying inside the area -> seconds it has lain there
	var thief: Beast = null      # host: the animal trotting to take it
	var bait_id := 0
	var target_node: Player = null
	var target_pos := Vector3.ZERO
	var den := Vector3.ZERO
	var lights: Array = []
	var howl_t := 0.0


var areas: Array = []            # Area, in HuntZones.ORDER
var beasts: Array = []           # every Beast, index = ai
var _look: Timer
var _build_queue: Array = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _tumble_t: Dictionary = {}   # host: peer -> time of the last lunge that knocked them over
## (tests) lunges that knocked a player over, shots that landed, on the host
var stat_tumbles := 0
var stat_baits := 0              # (tests) quarters a predator ran off with
var stat_hits := 0


func _ready() -> void:
	inst = self
	_rng.seed = 60606
	_make_roster()
	set_process(false)
	set_physics_process(false)
	_look = Timer.new()
	_look.wait_time = LOOK_EVERY
	_look.timeout.connect(_on_look)
	add_child(_look)
	_look.start()
	Game.ext_changed.connect(_on_ext)


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------ who lives where
func _make_roster() -> void:
	areas.clear()
	beasts.clear()
	for zid: String in HuntZones.ORDER:
		if not HuntZones.has_zone(zid):
			continue
		var a := Area.new()
		a.id = zid
		a.c = HuntZones.center(zid)
		a.r = HuntZones.radius(zid)
		a.wild = HuntZones.is_wild(zid)
		a.den = HuntZones.free_near(zid, a.c)      # (the pack rests off every lot and road)
		var herd: Dictionary = Defs.FULL_HERDS.get(HuntZones.herd_key(zid), {})
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(zid) + 77
		for sp: String in herd:
			if not HuntExt.lives(sp):
				continue
			var n := HuntDefs.herd_count(sp, int(herd[sp]))
			var models: Array = HuntDefs.models_of(sp)
			var pred := HuntDefs.is_predator(sp)
			for i in n:
				var b := Beast.new()
				b.ai = beasts.size()
				b.slot = a.beasts.size()
				b.zone = zid
				b.sp = sp
				b.model = String(models[i % models.size()]) if not models.is_empty() else "deer"
				b.hp = HuntDefs.hit_points(sp)
				b.phase = rng.randf() * TAU
				if pred:
					b.group = -1
				else:
					b.group = a.anchors.size() + i * int(ceil(n / 3.0)) / n      # deer graze in twos and threes
				a.beasts.append(b)
				beasts.append(b)
			if not pred:
				for g in int(ceil(n / 3.0)):
					a.anchors.append(_open_spot(a, rng))
		for b: Beast in a.beasts:
			_place(a, b, rng)
		areas.append(a)
	_apply_gone()


## A grazing place: deer like the open (away from the trees, never on a road), well inside the ground.
func _open_spot(a: Area, rng: RandomNumberGenerator) -> Vector3:
	var best := a.c
	var best_s := INF
	for k in 14:
		var ang := rng.randf() * TAU
		var d := sqrt(rng.randf()) * a.r * 0.75
		var x := a.c.x + sin(ang) * d
		var z := a.c.z + cos(ang) * d
		if HuntZones._on_road(x, z) or not HuntZones.free_at(x, z, true):
			continue      # (on the new map: never a grazing place on a road, a house lot or water)
		var s := MapBuilder.flat_dist(x, z) + rng.randf() * 4.0
		for o: Vector3 in a.anchors:
			if o.distance_to(Vector3(x, o.y, z)) < 22.0:
				s += 30.0
		if s < best_s:
			best_s = s
			best = Vector3(x, 0.0, z)
	best.y = MapBuilder.height(best.x, best.z)
	return best


func _place(a: Area, b: Beast, rng: RandomNumberGenerator) -> void:
	var home: Vector3 = a.anchors[b.group] if b.group >= 0 and b.group < a.anchors.size() else a.den
	var ang := rng.randf() * TAU
	var d := rng.randf_range(1.5, 6.0)
	b.pos = _ground(Vector3(home.x + sin(ang) * d, 0.0, home.z + cos(ang) * d))
	if not HuntZones.free_at(b.pos.x, b.pos.z):
		b.pos = _ground(HuntZones.free_near(a.id, b.pos, 30.0, false))
	b.yaw = rng.randf() * TAU
	b.goal = b.pos
	b.t = rng.randf_range(0.5, 5.0)
	b.st = GRAZE
	b.to_pos = b.pos
	b.to_yaw = b.yaw
	b.shown = b.pos


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)


func area_of(zid: String) -> Area:
	for a: Area in areas:
		if a.id == zid:
			return a
	return null


# ------------------------------------------------------------------ taken today (HuntExt state)
func _on_ext(seat: String) -> void:
	if seat == "hunt":
		_apply_gone()


## Animals in HuntExt.gone are not there today; the others are (a new day brings them back).
func _apply_gone() -> void:
	for a: Area in areas:
		var gone: Array = HuntExt.gone.get(a.id, [])
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(a.id) + Game.day * 31
		for b: Beast in a.beasts:
			var is_gone := gone.has(b.slot)
			if is_gone and b.alive:
				b.alive = false
				if a.lunger == b:
					a.lunger = null
				if b.node:
					b.node.visible = false
					if b.body:
						b.body.process_mode = Node.PROCESS_MODE_DISABLED
			elif not is_gone and not b.alive:
				b.alive = true
				b.hp = HuntDefs.hit_points(b.sp)
				b.scared_t = 0.0
				if multiplayer.is_server():
					_place(a, b, rng)
				if b.node and a.seen:
					b.node.visible = true
					b.node.position = b.pos
					if b.body:
						b.body.process_mode = Node.PROCESS_MODE_INHERIT


# ------------------------------------------------------------------ asleep / awake
## Twice a second: which areas have somebody near? Only those tick, send and show their animals.
func _on_look() -> void:
	var host := multiplayer.is_server()
	var cam := get_viewport().get_camera_3d()
	var any := false
	if host:
		HuntExt.host_day_check()
		HuntExt.host_items_check()
	var players: Array = get_tree().get_nodes_in_group("players") if host else []
	for a: Area in areas:
		if host:
			var near := false
			var lim := a.r + WAKE_M
			for n in players:
				var o := n as Node3D
				if o and Vector2(o.global_position.x - a.c.x, o.global_position.z - a.c.z).length_squared() < lim * lim:
					near = true
					break
			if near != a.awake:
				a.awake = near
				if not near:
					_send(a)      # where they stand while nobody looks
		var see := false
		if cam and DisplayServer.get_name() != "headless":
			var cp := cam.global_position
			var sl := a.r + SEE_M
			see = Vector2(cp.x - a.c.x, cp.z - a.c.z).length_squared() < sl * sl
			if not see:
				# (an animal can stand nearer the camera than its area's middle says: measure to the animals too)
				for b: Beast in a.beasts:
					var bp: Vector3 = b.pos if host else b.to_pos
					if b.alive and Vector2(cp.x - bp.x, cp.z - bp.z).length_squared() < SEE_M * SEE_M:
						see = true
						break
		if see != a.seen:
			a.seen = see
			_show_area(a, see)
		if a.awake or a.seen:
			any = true
	if any != is_processing():
		set_process(any)
		set_physics_process(any and host)


func _show_area(a: Area, on: bool) -> void:
	for b: Beast in a.beasts:
		if on:
			if b.alive and b.node == null and not _build_queue.has(b):
				_build_queue.append(b)
			elif b.node:
				b.node.visible = b.alive
				b.node.position = b.pos if multiplayer.is_server() else b.to_pos
				b.shown = b.node.position
				if b.body:
					b.body.process_mode = Node.PROCESS_MODE_INHERIT if b.alive else Node.PROCESS_MODE_DISABLED
		elif b.node:
			b.node.visible = false
			if b.body:
				b.body.process_mode = Node.PROCESS_MODE_DISABLED


## One animal's body per picture (a skinned model each: never nine in one picture).
func _build_one() -> void:
	var b: Beast = _build_queue.pop_front()
	if b.node != null or not b.alive or not HumanBody.available():
		return
	var n := Node3D.new()
	n.name = "Beast%d" % b.ai
	add_child(n)
	var body := HumanBody.new()
	n.add_child(body)
	body.build({"char": b.model})
	Props.set_vis_range(body, 170.0)
	if body.anim:
		body.anim.advance(b.phase)
	b.node = n
	b.body = body
	n.position = b.pos if multiplayer.is_server() else b.to_pos
	n.rotation.y = b.yaw if multiplayer.is_server() else b.to_yaw
	b.shown = n.position
	var a := area_of(b.zone)
	n.visible = a != null and a.seen


# ------------------------------------------------------------------ every picture (only while somebody is near)
func _process(delta: float) -> void:
	_clock += delta
	if not _build_queue.is_empty():
		_build_one()
	var host := multiplayer.is_server()
	var now := _now()
	for a: Area in areas:
		if not a.seen:
			continue
		# an area nobody is near (the host lets it sleep): the animals stand; their breathing is moved on
		# five times a second instead of every picture
		var live := a.awake if host else now - a.packet_t < 1.5
		var dt := delta
		if not live:
			a.anim_acc += delta
			if a.anim_acc < FAR_ANIM:
				continue
			dt = a.anim_acc
		a.anim_acc = 0.0
		var k := minf(1.0, dt * 10.0)
		for b: Beast in a.beasts:
			if not b.alive or b.node == null:
				continue
			var n := b.node
			if host:
				n.position = b.pos
				n.rotation.y = b.yaw
			else:
				if n.position.distance_squared_to(b.to_pos) > 400.0:
					n.position = b.to_pos
				n.position = n.position.lerp(b.to_pos, k)
				n.rotation.y = lerp_angle(n.rotation.y, b.to_yaw, k)
			var moved := n.position - b.shown
			moved.y = 0.0
			b.shown = n.position
			b.vspd = lerpf(b.vspd, minf(moved.length() / maxf(dt, 0.001), 12.0), 1.0 - exp(-8.0 * dt))
			if b.st != b.shown_st:
				_on_state(a, b, b.shown_st, b.st)
				b.shown_st = b.st
			if b.body:
				if b.st == GRAZE and b.vspd < 0.15 and not HuntDefs.is_predator(b.sp):
					b.eat_t -= dt
					if b.eat_t <= 0.0:
						b.eat_t = 5.0 + fmod(_clock * 3.7 + b.phase, 5.0)
						b.body.play_emote("eat")
				b.body.animate(dt, Vector3(0, 0, b.vspd if b.vspd > 0.12 else 0.0), true, "walk", "")


## A mood change, on every PC: the right sound for it.
func _on_state(a: Area, b: Beast, from: int, to: int) -> void:
	if from < 0:
		return
	var at := b.node.position + Vector3(0, 0.7, 0)
	if HuntDefs.is_predator(b.sp):
		if to == ALERT and from == GRAZE and _now() - a.howl_t > 20.0:
			a.howl_t = _now()          # one howl or bark, so you know they have seen you
			SoundDirector.at("wolf" if b.sp == "wolf" else "dog", at, 2.0, 1.0)
		elif to == LUNGE:
			SoundDirector.at("dog", at, 2.0, 0.7 if b.sp == "wolf" else 1.0)
		elif to == SCARED:
			SoundDirector.at("dog", at, 0.0, 1.5)      # a yelp
	if b.body and to != GRAZE:
		b.body._emote_anim = ""       # head up at once
		if to == ALERT and b.body._names.has("Alert"):
			b.body._emote_anim = "Alert"      # the art seat's ears-up, looking clip
			b.body._emote_t = 2.5


# ------------------------------------------------------------------ the host's tick
func _physics_process(delta: float) -> void:
	for a: Area in areas:
		if not a.awake:
			continue
		a.think_t -= delta
		var think := a.think_t <= 0.0
		if think:
			a.think_t = THINK_EVERY
			_think_deer(a)
			if a.wild:
				HuntPred.think(self, a, THINK_EVERY)
		for b: Beast in a.beasts:
			if not b.alive:
				continue
			if HuntDefs.is_predator(b.sp):
				HuntPred.move(self, a, b, delta)
			else:
				_move_deer(a, b, delta)
		a.send_t -= delta
		if a.send_t <= 0.0:
			a.send_t = SEND_EVERY
			_send(a)


## Players the animals can notice: [node, position, speed, in a vehicle].
func people() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or not Net.players.has(o.peer_id):
			continue
		if o.state != "walk" and o.state != "drive" and o.seat_vehicle == null:
			continue
		var v: Vector3 = o.velocity if o.is_local else o._net_vel
		out.append([o, o.global_position, Vector2(v.x, v.z).length(), o.seat_vehicle != null])
	return out


func _covered(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.0, 0), to + Vector3(0, 1.2, 0), 1)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and hit.collider is StaticBody3D


## Deer: who notices whom (four times a second per awake ground).
func _think_deer(a: Area) -> void:
	var ppl := people()
	if ppl.is_empty():
		return
	var wind := HuntDefs.wind_to(Game.day, Game.hour())
	var run_groups := {}
	for b: Beast in a.beasts:
		if not b.alive or HuntDefs.is_predator(b.sp) or b.st == FLEE or b.st == LUNGE:
			continue
		var worst := INF
		var who := Vector3.ZERO
		var alert := false
		for row: Array in ppl:
			var pp: Vector3 = row[1]
			var d := Vector2(pp.x - b.pos.x, pp.z - b.pos.z).length()
			if d > HuntDefs.NOTICE_M * 2.2:
				continue
			var cover := d > 8.0 and _covered(b.pos, pp)
			# a hare sits tight: it notices and bolts at half a deer's distances
			var shy := 0.5 if b.sp == "hare" else 1.0
			var run_m := HuntDefs.notice_m(HuntDefs.RUN_M, float(row[2]), pp, b.pos, wind, cover, bool(row[3])) * shy
			var see_m := HuntDefs.notice_m(HuntDefs.NOTICE_M, float(row[2]), pp, b.pos, wind, cover, bool(row[3])) * shy
			if d < run_m and d - run_m < worst:
				worst = d - run_m
				who = pp
			elif d < see_m:
				alert = true
				if worst == INF:
					who = pp
		if worst < INF:
			run_groups[b.group] = who
		elif alert:
			if b.st != ALERT:
				b.st = ALERT
			b.t = 2.5
			var to := who - b.pos
			b.goal = b.pos
			b.yaw = lerp_angle(b.yaw, atan2(to.x, to.z), 0.5)
	for g: int in run_groups:
		flee_group(a, g, run_groups[g])


## Host: a whole group runs from `threat` to a new grazing place, as far as the ground allows.
func flee_group(a: Area, group: int, threat: Vector3) -> void:
	if group < 0 or group >= a.anchors.size():
		return
	var old: Vector3 = a.anchors[group]
	var away := Vector3(old.x - threat.x, 0.0, old.z - threat.z)
	away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, -1)
	var best := old
	var best_d := -1.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var p := HuntZones.clamp_in(a.id, old + away.rotated(Vector3.UP, turn) * HuntDefs.SETTLE_M, 6.0)
		if HuntZones._on_road(p.x, p.z):
			continue
		var d := Vector2(p.x - threat.x, p.z - threat.z).length() - absf(turn) * 6.0
		if d > best_d:
			best_d = d
			best = p
	a.anchors[group] = _ground(best)
	for b: Beast in a.beasts:
		if b.alive and b.group == group and b.st != LUNGE:
			b.st = FLEE
			var ang := _rng.randf() * TAU
			b.goal = _ground(best + Vector3(sin(ang), 0, cos(ang)) * _rng.randf_range(1.5, 6.0))
			b.t = 0.0


func _move_deer(a: Area, b: Beast, delta: float) -> void:
	var lk := HuntDefs.look(b.sp)
	match b.st:
		GRAZE:
			if b.t > 0.0:
				b.t -= delta
				b.speed = move_toward(b.speed, 0.0, delta * 4.0)
				if b.t <= 0.0 and b.group >= 0 and b.group < a.anchors.size():
					var home: Vector3 = a.anchors[b.group]
					var ang := _rng.randf() * TAU
					b.goal = home + Vector3(sin(ang), 0, cos(ang)) * _rng.randf_range(2.0, 9.0)
			else:
				if _walk_to(b, float(lk.walk), delta, 0.5):
					b.t = _rng.randf_range(3.0, 9.0)
		ALERT:
			b.speed = move_toward(b.speed, 0.0, delta * 6.0)
			b.t -= delta
			if b.t <= 0.0:
				b.st = GRAZE
				b.t = _rng.randf_range(1.0, 3.0)
		FLEE:
			if _walk_to(b, float(lk.run), delta, 2.5):
				b.st = GRAZE
				b.t = _rng.randf_range(2.0, 5.0)
		LUNGE:
			# the boar's charge: straight at the shooter; one tumble, then it runs off with its group
			b.t -= delta
			var tgt := Game._player_node(b.charge_peer) as Player
			if tgt == null or b.t <= 0.0 or tgt.state != "walk" or tgt.seat_vehicle != null:
				b.st = FLEE
				flee_group(a, b.group, b.pos)
				return
			b.goal = tgt.global_position
			if _walk_to(b, float(lk.run), delta, 1.4):
				_boar_knock(b, tgt)
				b.st = FLEE
				flee_group(a, b.group, tgt.global_position)


## Host: the boar's charge lands: the player tumbles (the combat seat's knock-over), nothing is lost.
func _boar_knock(b: Beast, tgt: Player) -> void:
	var cn := CombatExt.net(get_tree())
	if cn == null:
		return
	var d := Vector3(tgt.global_position.x - b.pos.x, 0.0, tgt.global_position.z - b.pos.z)
	var dir := d.normalized() if d.length() > 0.05 else HuntDefs.forward(b.yaw)
	if cn.host_swat(tgt, dir * CombatExt.PUSH + Vector3(0.0, CombatExt.PUSH_UP, 0.0), b.pos, "The boar ran at you and knocked you over. No harm done."):
		_tumble_t[tgt.peer_id] = _now()
		stat_tumbles += 1
		print("[hunt] the boar knocked %d over" % tgt.peer_id)


## Step towards b.goal: turn first, ease the speed, steer round a trunk. True when it has arrived.
func _walk_to(b: Beast, top: float, delta: float, arrive: float) -> bool:
	var to := b.goal - b.pos
	to.y = 0.0
	var dist := to.length()
	if dist < arrive:
		return true
	var want := atan2(to.x, to.z)
	b.avoid_t -= delta
	if top > 3.0 and b.avoid_t <= 0.0:
		b.avoid_t = 0.15
		b.avoid = _steer(b, want)
	want += b.avoid
	var rate := 6.0 if top > 3.0 else 2.6
	b.yaw += clampf(angle_difference(b.yaw, want), -rate * delta, rate * delta)
	var off := absf(angle_difference(b.yaw, want))
	var aim := top * clampf(1.2 - off, 0.25, 1.0) * clampf(dist / 2.0, 0.35, 1.0)
	b.speed = move_toward(b.speed, aim, delta * (14.0 if top > 3.0 else 2.5))
	var p := b.pos + HuntDefs.forward(b.yaw) * b.speed * delta
	if b.hy == Vector3.INF or Vector2(p.x - b.hy.x, p.z - b.hy.z).length_squared() > 0.09:
		p.y = MapBuilder.height(p.x, p.z)
		b.hy = p
	else:
		p.y = b.hy.y
	b.pos = p
	return false


## A turn (radians) that leads past a tree trunk or a wall right ahead; 0 when the way is free.
func _steer(b: Beast, want: float) -> float:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return 0.0
	for off: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var dir := HuntDefs.forward(want + off)
		var from := b.pos + Vector3(0, 0.7, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 4.5, 1)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit.collider is StaticBody3D):
			return off
	return 0.0


# ------------------------------------------------------------------ host -> friends near the area
func _send(a: Area) -> void:
	var targets := Net.targets()
	if targets.is_empty():
		return
	var data := PackedFloat32Array()
	data.resize(a.beasts.size() * 4)
	for i in a.beasts.size():
		var b: Beast = a.beasts[i]
		data[i * 4] = float(b.st) if b.alive else -1.0
		data[i * 4 + 1] = b.pos.x
		data[i * 4 + 2] = b.pos.z
		data[i * 4 + 3] = b.yaw
	var zi := areas.find(a)
	var lim := a.r + SEE_M + 20.0
	for id in targets:
		var o := Game._player_node(id)
		if o and Vector2(o.global_position.x - a.c.x, o.global_position.z - a.c.z).length_squared() < lim * lim:
			beasts_at.rpc_id(id, zi, data)


## Host -> a friend near the area: every animal's mood and place (st, x, z, yaw each; st -1 = not there).
@rpc("authority", "call_remote", "unreliable")
func beasts_at(zi: int, data: PackedFloat32Array) -> void:
	if zi < 0 or zi >= areas.size():
		return
	var a: Area = areas[zi]
	if data.size() != a.beasts.size() * 4:
		return
	a.packet_t = _now()
	for i in a.beasts.size():
		var b: Beast = a.beasts[i]
		var st := int(data[i * 4])
		var x := data[i * 4 + 1]
		var z := data[i * 4 + 2]
		var yaw := data[i * 4 + 3]
		if st < 0 or not is_finite(x) or not is_finite(z) or not is_finite(yaw) or st > BACK:
			continue
		b.st = st
		if b.hy == Vector3.INF or Vector2(x - b.hy.x, z - b.hy.z).length_squared() > 0.09:
			b.hy = Vector3(x, MapBuilder.height(x, z), z)
		b.to_pos = Vector3(x, b.hy.y, z)
		b.to_yaw = yaw
		b.pos = b.to_pos
		b.yaw = yaw


# ------------------------------------------------------------------ shots
## The shooter's PC: the nearest animal the ray meets within max_dist, as [distance, ai], or [].
func ray_hit(from: Vector3, dir: Vector3, max_dist: float) -> Array:
	var best := max_dist
	var who := -1
	for a: Area in areas:
		if not a.seen and not a.awake:
			continue
		if Vector2(from.x - a.c.x, from.z - a.c.z).length() > a.r + 220.0:
			continue
		for b: Beast in a.beasts:
			if not b.alive:
				continue
			var p: Vector3 = b.node.position if b.node else b.pos
			var yaw: float = b.node.rotation.y if b.node else b.yaw
			var d := HuntDefs.ray_body(from, dir, p, yaw, b.sp)
			if d >= 0.0 and d < best:
				best = d
				who = b.ai
	return [best, who] if who >= 0 else []


## Host: a checked shot of a real gun claims animal `ai` at `point`. True when it counted.
func host_shot(peer: int, gun: String, ai: int, point: Vector3) -> bool:
	if ai < 0 or ai >= beasts.size():
		return false
	var b: Beast = beasts[ai]
	var a := area_of(b.zone)
	if not b.alive or a == null:
		return false
	var mid := b.pos + Vector3(0, float(HuntDefs.look(b.sp).tall) * 0.6, 0)
	if mid.distance_to(point) > 2.3 + clampf(b.speed * 0.3, 0.0, 3.0):
		print("[hunt] host: %d claimed a hit on animal %d but it was not there" % [peer, ai])
		return false
	var shooter := Game._player_node(peer)
	var sv: Node = (shooter as Player).seat_vehicle if shooter is Player else null
	if sv is RigidBody3D and (sv as RigidBody3D).linear_velocity.length() > 2.0:
		Game._toast_to(peer, "No hunting from a moving vehicle: stop first.")
		return false      # 9.1: the animal was missed
	var fine := HuntDefs.careful(b.pos, b.yaw, float(HuntDefs.look(b.sp).len), point)
	b.hp -= HuntDefs.shot_damage(fine)
	stat_hits += 1
	var from: Vector3 = shooter.global_position if shooter else point
	print("[hunt] %d hit the %s %d with %s (%s), hp left %d" % [peer, b.sp, ai, gun, "careful" if fine else "body", b.hp])
	if b.hp <= 0:
		_fell(a, b, peer)
		return true
	for id in Net.targets():
		beast_fx.rpc_id(id, ai, 1)
	beast_fx(ai, 1)
	if HuntDefs.is_predator(b.sp):
		HuntPred.scare_one(a, b, from, HuntDefs.HIT_SECS)
	elif b.sp == "boar" and not b.charged and shooter is Player:
		b.charged = true
		b.charge_peer = peer
		b.st = LUNGE
		b.t = 6.0
		print("[hunt] the boar %d runs at %d" % [ai, peer])
	else:
		flee_group(a, b.group, from)
	return true


func _fell(a: Area, b: Beast, peer: int) -> void:
	b.alive = false
	if a.lunger == b:
		a.lunger = null
	for id in Net.targets():
		beast_fx.rpc_id(id, b.ai, 2)
	beast_fx(b.ai, 2)
	if not HuntDefs.is_predator(b.sp):
		var shooter := Game._player_node(peer)
		flee_group(a, b.group, shooter.global_position if shooter else b.pos)
	HuntExt.host_fell(a.id, b.slot, b.sp, b.pos, b.yaw, HuntDefs.is_buck_model(b.model), peer)


## Host -> everyone: animal `ai` was hit (1) or fell (2).
@rpc("authority", "call_remote", "reliable")
func beast_fx(ai: int, kind: int) -> void:
	if ai < 0 or ai >= beasts.size():
		return
	var b: Beast = beasts[ai]
	var at: Vector3 = (b.node.position if b.node else b.pos) + Vector3(0, 0.7, 0)
	if kind == 1:
		Burst.spawn(get_parent(), at, Color("#f4efe4"), 8, 3.0, 0.07, 0.5, -6.0, 0.0)
		SoundDirector.at("thud", at, -2.0, 1.2)
		if HuntDefs.is_predator(b.sp):
			SoundDirector.at("dog", at, 1.0, 1.6)
		# the art seat's "Hit" clip (a jolt, ears flat), or the pack's hit reaction
		if b.body and b.body.is_animal:
			var hc := ""
			for c: String in ["Hit", "Idle_HitReact_Left", "Idle_HitReact_Right"]:
				if hc == "" and b.body._names.has(c):
					hc = c
			if hc != "":
				b.body._emote_seq.clear()
				b.body._cur = ""
				b.body._emote_anim = hc
				b.body._emote_t = 0.6
	elif kind == 2:
		Burst.spawn(get_parent(), at - Vector3(0, 0.5, 0), Color("#ffffff"), 14, 3.2, 0.12, 0.8, -5.0, 0.0)   # a puff of snow
		SoundDirector.at("thud", at, 0.0, 0.8)
		if b.node:
			b.node.visible = false
		b.alive = false


## Host: a shot was fired at `pos`. Deer within earshot run; predators close by back off for a while.
func heard_shot(pos: Vector3, secs: float, reach: float) -> void:
	for a: Area in areas:
		if not a.awake:
			continue
		var groups := {}
		var ran := 0
		for b: Beast in a.beasts:
			if not b.alive:
				continue
			var d := Vector2(b.pos.x - pos.x, b.pos.z - pos.z).length()
			if HuntDefs.is_predator(b.sp):
				if d < reach:
					HuntPred.scare_one(a, b, pos, secs)
					ran += 1
			elif d < HuntDefs.SHOT_HEARD_M and b.st != FLEE:
				groups[b.group] = true
		for g: int in groups:
			flee_group(a, g, pos)
		if ran > 0 or not groups.is_empty():
			print("[hunt] a shot in %s: %d predators back off, %d groups of deer run" % [a.id, ran, groups.size()])


## Host: a horn or a flare at `pos`: predators within reach run for `secs`. Returns how many ran.
func scare(pos: Vector3, reach: float, secs: float) -> int:
	var n := 0
	for a: Area in areas:
		if not a.awake or not a.wild:
			continue
		for b: Beast in a.beasts:
			if b.alive and HuntDefs.is_predator(b.sp) and Vector2(b.pos.x - pos.x, b.pos.z - pos.z).length() < reach:
				HuntPred.scare_one(a, b, pos, secs)
				n += 1
	return n


## Host -> the player a predator knocked over: the tumble costs a little energy (their own PC keeps it).
@rpc("authority", "call_remote", "reliable")
func lunged(cost: float) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p and is_finite(cost):
		p.energy = maxf(0.0, p.energy - clampf(cost, 0.0, 30.0))
		Events.needs_changed.emit(p.hunger, p.energy)
		Events.toast.emit("They back off from a horn, a flare or a lit lantern - and keep away from your truck.")
		if p.energy <= 0.0:
			_dizzy_out(p)


## 13.2: nobody dies. At 0 energy you sit down dizzy and wake by the sign at the area's way in, with
## everything you had (your own player is yours to move; nothing else changes).
func _dizzy_out(p: Player) -> void:
	var z := HuntZones.zone_at(p.global_position)
	if z == "":
		return
	if p.rig:
		p.rig.dizzy(3.0)
	var to := HuntZones.way_out(z, p.global_position)
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if not is_instance_valid(p):
			return
		p.global_position = Vector3(to.x, MapBuilder.height(to.x, to.z) + 0.3, to.z)
		p.velocity = Vector3.ZERO
		p.energy = maxf(p.energy, 30.0)
		Events.needs_changed.emit(p.hunger, p.energy)
		Events.toast.emit("You sat down dizzy and came to by the sign at the way in. You still have everything."))


## Alive animals of a kind in an area right now (tests, the journal).
func count(zid: String, sp: String) -> int:
	var a := area_of(zid)
	var n := 0
	if a:
		for b: Beast in a.beasts:
			if b.alive and b.sp == sp:
				n += 1
	return n
