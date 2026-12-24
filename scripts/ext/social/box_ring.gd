class_name SocialBox
extends Node3D
## Boxing at Snowglove Gym (social seat; docs/full/GAME_DESIGN.md section 16 "Boxing"). One node per world,
## fixed name "SocialBox", built on every PC by SocialExt.build. The HOST decides everything: who stands in
## which corner, the bell, every punch (SocialBoxRules), stamina, knock-downs and the count, the winner, the
## bets. Each boxer moves his own body (owner-authoritative, like walking) inside the ropes; his PC sends
## "jab", "hook", "block", "dodge" to the host. Knock-downs reuse the game's own tumble (Player.start_ragdoll
## _local, the same as a friendly bop). Pretend only: nobody is hurt, the knock-over setting does not matter.
##
## Match state (every PC, sent through SocialExt.state()["box"]): see _blank().

static var inst: SocialBox = null
static var m: Dictionary = {}            # the match (host decides; everyone shows it)
static var champ := ""                   # the belt holder's name (saved)
static var auto := false                 # picture tours: both boxers box by themselves
static var round_sec := SocialBoxRules.ROUND_SEC   # (host) a round; picture tours may make it shorter

const RED_CORNER := Vector2(-2.25, 2.25)     # ring numbers (x, z from the ring's middle)
const BLUE_CORNER := Vector2(2.25, -2.25)
const NEAR_RING := 9.0                       # metres from the ring's middle: may join / bet / see the board
const HUD_NEAR := 22.0
const SPEED := 2.9
const DODGE_SPEED := 6.0

var xf := Transform3D()                  # hall numbers -> world
var with_hall := false
var _champ_label: Label3D
var _score_label: Label3D
var _hud: SocialBoxHud
var _poses: Dictionary = {}              # peer -> SocialBoxPose (every PC, for each boxer it sees)
var _gloves: Dictionary = {}             # peer -> [left, right] glove nodes
var _recv_ms := 0                        # when the last state arrived (clocks of the phases count down from it)
var _sync_t := 0.0
# host only
var _next_ok: Dictionary = {}            # peer -> host seconds when he may punch again
var _last_punch: Dictionary = {}         # peer -> host seconds of his last punch
var _dodge_until: Dictionary = {}        # peer -> host seconds
var _dodge_next: Dictionary = {}
var _tick_t := 0.0
var _send_t := 0.0
var _count_t := 0.0
# own boxer
var _hook_down := -1.0                   # seconds the right mouse has been held (-1 = not held)
var _hook_sent := false
var _tap: Dictionary = {}                # "l" / "r" -> msec of the last press (a double tap dodges)
var _dodge_v := Vector3.ZERO
var _dodge_t := 0.0
var _blocking := false
var _ai_t := 0.0                         # tours: the next thing the boxer does by himself
var _belt_t := 0
var _jab_n := 0
var _belt_on: Node3D = null              # the champion's belt, on whoever holds it (by name)


static func _blank() -> Dictionary:
	return {"st": "idle", "a": 0, "b": 0, "na": "", "nb": "", "rnd": 1, "t": 0.0, "sa": 100.0, "sb": 100.0,
		"ka": SocialBoxRules.STARS, "kb": SocialBoxRules.STARS, "pa": 0, "pb": 0, "blk": 0, "cnt": 0, "dn": 0,
		"win": 0, "bets": {}, "pot": 0}


static func _is_host() -> bool:
	var t := Engine.get_main_loop() as SceneTree
	return t != null and t.root.multiplayer.is_server()


static func reset_state() -> void:
	m = _blank()
	champ = ""


# ======================================================================== where it stands

## [frame, with_hall]: the gym's pad on the new map; elsewhere a stand-in by the ranch with the same hall.
static func frame() -> Array:
	if MapPlan.on() and not Settings.cl_yard and not MapPlan.place("gym").is_empty():
		return [MapPlan.anchor("gym"), true]
	var pl := MapPlan.ranch_plot()
	var x := pl.position.x + 98.0      # the empty west half of the ranch plot, far from every ranch spot
	var z := pl.get_center().y + 40.0
	var y := -INF
	for dx: float in [-15.0, 0.0, 15.0]:
		for dz: float in [-9.0, 0.0, 9.0]:
			y = maxf(y, MapPlan.height(x + dx, z + dz))   # the floor stands above the ground everywhere
	return [Transform3D(Basis(), Vector3(x, y + 0.05, z)), true]


func ring_mid() -> Vector3:
	return xf * Vector3(0, SocialBoxBuild.FLOOR + SocialBoxBuild.DECK, SocialBoxBuild.RING_Z)


## World point of a spot in ring numbers.
func ring_pt(r: Vector2) -> Vector3:
	return xf * Vector3(r.x, SocialBoxBuild.FLOOR + SocialBoxBuild.DECK, SocialBoxBuild.RING_Z + r.y)


## Ring numbers of a world point.
func to_ring(w: Vector3) -> Vector2:
	var l := xf.affine_inverse() * w
	return Vector2(l.x, l.z - SocialBoxBuild.RING_Z)


func hall_pt(h: Vector3) -> Vector3:
	return xf * h


# ======================================================================== build (every PC)

func setup(root: Node3D) -> void:
	name = "SocialBox"
	inst = self
	root.add_child(self)
	var f := frame()
	xf = f[0]
	with_hall = f[1]
	var g := Node3D.new()
	g.name = "SnowgloveGym"
	add_child(g)
	g.transform = xf
	var labels := SocialBoxBuild.build(g, with_hall)
	_champ_label = labels.champ
	_score_label = labels.score
	var hz := SocialBoxBuild.ROPE_HALF
	var rz := SocialBoxBuild.RING_Z
	var fy := SocialBoxBuild.FLOOR + SocialBoxBuild.DECK + 0.5
	# the red and blue corner posts: reached from the floor outside and from the corner inside
	Interactable.make(self, hall_pt(Vector3(-hz, fy, rz + hz)), 2.3, _corner_prompt.bind(0), _corner_press.bind(0), "BoxRedCorner")
	Interactable.make(self, hall_pt(Vector3(hz, fy, rz - hz)), 2.3, _corner_prompt.bind(1), _corner_press.bind(1), "BoxBlueCorner")
	# the betting slate at the front of the ring: one side for each corner
	for side in 2:
		var at := Vector3((-1.4 if side == 0 else 1.4), SocialBoxBuild.FLOOR, rz + SocialBoxBuild.DECK_HALF + 1.5)
		_slate(g, at, side)
		Interactable.make(self, hall_pt(at + Vector3(0, 1.0, 0)), 1.6, _bet_prompt.bind(side), _bet_press.bind(side), "BoxBet%d" % side)
	if with_hall:
		SocialBag.new().setup(self, hall_pt(SocialBoxBuild.BAG), xf.basis.get_euler().y)
	_hud = SocialBoxHud.new()
	_hud.box = self
	add_child(_hud)
	_show_state()


func _slate(g: Node3D, at: Vector3, side: int) -> void:
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(1.0, 0.75, 0.06), Transform3D(Basis(Vector3.RIGHT, -0.12), at + Vector3(0, 1.25, 0)), Color("#2f3a36"))
	Props.vc_box(st, Vector3(1.1, 0.85, 0.04), Transform3D(Basis(Vector3.RIGHT, -0.12), at + Vector3(0, 1.25, -0.03)), Color("#9c6f45"))
	for s: float in [-0.4, 0.4]:
		Props.vc_beam(st, at + Vector3(s, 0, 0.12), at + Vector3(s, 1.2, -0.02), 0.05, Color("#9c6f45"))
	Props.vc_box(st, Vector3(0.9, 0.12, 0.05), Transform3D(Basis(), at + Vector3(0, 1.7, -0.02)), SocialBoxBuild.RED if side == 0 else SocialBoxBuild.BLUE)
	Props.vc_commit(st, g, 0.0, 80.0, false)
	var l := SocialBoxBuild._label(g, "BETS\n%s corner\n$10 a chalk mark" % ("RED" if side == 0 else "BLUE"), at + Vector3(0, 1.27, 0.06), 0.0, 30, Color("#f3efe6"))
	l.outline_size = 0
	l.rotation.x = -0.12


# ======================================================================== interactables

func _corner_prompt(p: Node, side: int) -> String:
	var pl := p as Player
	if pl == null:
		return ""
	var me := pl.peer_id
	var st := String(m.get("st", "idle"))
	var who := int(m.get("a" if side == 0 else "b", 0))
	var col := "red" if side == 0 else "blue"
	if who == me:
		return "E - leave the %s corner" % col if st in ["idle", "wait", "bets"] else ""
	if is_boxer(me):
		return ""
	if who != 0:
		return "%s waits in the %s corner" % [Net.player_name(who), col]
	if not (st in ["idle", "wait"]):
		return ""
	return "E - gloves on: box in the %s corner" % col


func _corner_press(p: Node, side: int) -> void:
	var pl := p as Player
	if pl == null or not pl.is_local:
		return
	var who := int(m.get("a" if side == 0 else "b", 0))
	if who == pl.peer_id:
		Game.request("social_box", ["leave"])
	else:
		Game.request("social_box", ["join", side])


func _bet_prompt(p: Node, side: int) -> String:
	var pl := p as Player
	if pl == null or is_boxer(pl.peer_id) or not betting_open():
		return ""
	var nm := String(m.get("na" if side == 0 else "nb", ""))
	var mine: Array = (m.get("bets", {}) as Dictionary).get(str(pl.peer_id), [])
	if not mine.is_empty() and int(mine[0]) != side:
		return ""
	var have := int(mine[1]) if not mine.is_empty() else 0
	if have >= SocialBoxRules.BET_MAX:
		return "Your %s on %s is in" % [Defs.money(have), nm]
	return "E - bet $10 on %s (%s corner)%s" % [nm, "red" if side == 0 else "blue", ("  [%s in]" % Defs.money(have)) if have > 0 else ""]


func _bet_press(p: Node, side: int) -> void:
	var pl := p as Player
	if pl and pl.is_local:
		Game.request("social_box", ["bet", side])


static func betting_open() -> bool:
	var st := String(m.get("st", "idle"))
	return st == "bets" or (st == "fight" and int(m.get("rnd", 1)) == 1 and float(m.get("t", 0.0)) > round_sec - 15.0)


# ======================================================================== queries (any PC)

static func is_boxer(peer: int) -> bool:
	return peer != 0 and (int(m.get("a", 0)) == peer or int(m.get("b", 0)) == peer)


## The local player is in the ring (the player script asks: no shove, no snowball, no jump).
static func boxing(p: Node) -> bool:
	if inst == null or not is_instance_valid(inst) or not (p is Player):
		return false
	var pl := p as Player
	if pl.is_local and SocialBag.running:
		return true
	return pl.is_local and is_boxer(pl.peer_id) and String(m.get("st", "idle")) != "idle"


## Seconds left on the clock of this phase, as seen here (the host's number counted down since it arrived).
func clock() -> float:
	return maxf(0.0, float(m.get("t", 0.0)) - float(Time.get_ticks_msec() - _recv_ms) / 1000.0)


func opponent_of(peer: int) -> int:
	if int(m.get("a", 0)) == peer:
		return int(m.get("b", 0))
	if int(m.get("b", 0)) == peer:
		return int(m.get("a", 0))
	return 0


# ======================================================================== the host

## Host. Requests "social_box": ["join", side] ["leave"] ["jab"] ["hook"] ["block", 0/1] ["dodge", -1/1] ["bet", side].
func handle(peer: int, args: Array) -> void:
	if args.is_empty() or not (args[0] is String):
		return
	var act := String(args[0])
	var st := String(m.get("st", "idle"))
	match act:
		"join":
			if args.size() < 2 or not (args[1] is int or args[1] is float):
				return
			var side := int(args[1])
			if side < 0 or side > 1 or not (st in ["idle", "wait"]) or is_boxer(peer):
				return
			if int(m.get("a" if side == 0 else "b", 0)) != 0:
				return
			if not _near(peer, ring_mid(), NEAR_RING + 3.0):
				return
			if not ItemsExt.held(peer).is_empty() or String(Game.carry.get(peer, "")) != "":
				Game._toast_to(peer, "Hands free first: put down what you carry, then put the gloves on.")
				return
			if st == "idle":
				m = _blank()
			m["a" if side == 0 else "b"] = peer
			m["na" if side == 0 else "nb"] = Net.player_name(peer)
			if peer == Net.my_id():
				_enter(side)
			else:
				_enter.rpc_id(peer, side)
			if int(m.a) != 0 and int(m.b) != 0:
				m.st = "bets"
				m.t = SocialBoxRules.BETS_SEC
				_bell(1)
				Game._announce("Snowglove Gym: %s and %s glove up! Bets are open at the ring." % [String(m.na), String(m.nb)])
			else:
				m.st = "wait"
				m.t = 0.0
				Game._toast_to(peer, "Gloves on. Waiting for a friend in the other corner.")
			_push()
		"leave":
			if not is_boxer(peer):
				return
			if st in ["wait", "bets"]:
				_out_one(peer)
				if int(m.a) == peer:
					m.a = 0
					m.na = ""
				else:
					m.b = 0
					m.nb = ""
				_refund()
				m.st = "wait" if int(m.a) != 0 or int(m.b) != 0 else "idle"
				_push()
			elif st in ["bell", "fight", "down", "break"]:
				_finish(opponent_of(peer), "as %s stepped out of the ring" % Net.player_name(peer))
		"jab", "hook":
			_punch(peer, act)
		"block":
			if args.size() < 2 or not is_boxer(peer):
				return
			var on := int(args[1]) != 0
			var bit := 1 if int(m.a) == peer else 2
			var blk := int(m.get("blk", 0))
			blk = (blk | bit) if on else (blk & ~bit)
			if blk != int(m.get("blk", 0)):
				m.blk = blk
				_push()
		"dodge":
			if args.size() < 2 or not is_boxer(peer) or st != "fight":
				return
			var now := _now()
			if now < float(_dodge_next.get(peer, 0.0)):
				return
			_dodge_until[peer] = now + SocialBoxRules.DODGE_SEC
			_dodge_next[peer] = now + SocialBoxRules.DODGE_CD
		"bet":
			if args.size() < 2 or not (args[1] is int or args[1] is float) or is_boxer(peer) or not betting_open():
				return
			var side := int(args[1])
			if side < 0 or side > 1 or not _near(peer, ring_mid(), NEAR_RING + 4.0):
				return
			var bets: Dictionary = m.get("bets", {})
			var mine: Array = bets.get(str(peer), [side, 0])
			if int(mine[0]) != side or int(mine[1]) >= SocialBoxRules.BET_MAX:
				return
			if Game.wallet < SocialBoxRules.BET_STEP:
				Game._toast_to(peer, "The ranch wallet is empty.")
				return
			Game.wallet -= SocialBoxRules.BET_STEP
			Game._mark("econ")
			mine = [side, int(mine[1]) + SocialBoxRules.BET_STEP]
			bets[str(peer)] = mine
			m.bets = bets
			m.pot = int(m.get("pot", 0)) + SocialBoxRules.BET_STEP
			_push()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _near(peer: int, pos: Vector3, r: float) -> bool:
	var p := Game._player_node(peer)
	return p != null and p.global_position.distance_to(pos) <= r


func _upright(peer: int) -> bool:
	var p := Game._player_node(peer) as Player
	return p != null and p.state != "ragdoll"


func _punch(peer: int, kind: String) -> void:
	if not is_boxer(peer) or String(m.get("st", "")) != "fight":
		return
	var now := _now()
	if now < float(_next_ok.get(peer, 0.0)):
		return
	var red := int(m.a) == peer
	var stam := float(m.sa if red else m.sb)
	if not SocialBoxRules.can_throw(kind, stam):
		kind = "jab"
	_next_ok[peer] = now + SocialBoxRules.cooldown(kind)
	_last_punch[peer] = now
	stam = maxf(0.0, stam - SocialBoxRules.cost(kind))
	m["sa" if red else "sb"] = stam
	var other := opponent_of(peer)
	var a := Game._player_node(peer)
	var o := Game._player_node(other)
	var res := {"hit": false, "word": "", "dmg": 0.0, "pts": 0, "down": false}
	if a and o and _upright(other) and _upright(peer):
		var dist := Vector2(a.global_position.x - o.global_position.x, a.global_position.z - o.global_position.z).length()
		var oblk := (int(m.blk) & (2 if red else 1)) != 0
		var ostam := float(m.sb if red else m.sa)
		res = SocialBoxRules.resolve(kind, dist, oblk, now < float(_dodge_until.get(other, 0.0)), ostam)
		if float(res.dmg) > 0.0:
			m["sb" if red else "sa"] = maxf(0.0, ostam - float(res.dmg))
		m["pa" if red else "pb"] = int(m["pa" if red else "pb"]) + int(res.pts)
	for id in Net.targets():
		fx_punch.rpc_id(id, peer, kind, String(res.word), bool(res.hit))
	fx_punch(peer, kind, String(res.word), bool(res.hit))
	if bool(res.down):
		_knock_down(other, a.global_position if a else ring_mid())
	_push()


func _knock_down(victim: int, from: Vector3) -> void:
	var red := int(m.a) == victim
	m["ka" if red else "kb"] = maxi(0, int(m["ka" if red else "kb"]) - 1)
	m.st = "down"
	m.dn = victim
	m.cnt = 0
	_count_t = SocialBoxRules.COUNT_SEC
	var v := Game._player_node(victim)
	var push := Vector3.ZERO
	if v:
		push = (v.global_position - from)
		push.y = 0.0
		push = push.normalized() * 0.9 + Vector3(0, 1.1, 0)   # down where he stands (not out under the ropes)
	if victim == Net.my_id():
		_go_down(push)
	else:
		_go_down.rpc_id(victim, push)
	Game._announce("%s is down!" % Net.player_name(victim))


## Host: once a frame while a fight is on (nothing at all while the ring is empty).
func _host_tick(delta: float) -> void:
	var st := String(m.get("st", "idle"))
	if st == "idle":
		return
	# a boxer who left the game or the gym: the other one wins (before the bell: the fight is off)
	for k: String in ["a", "b"]:
		var peer := int(m.get(k, 0))
		if peer == 0:
			continue
		if not Net.players.has(peer) or not _near(peer, ring_mid(), 30.0):
			if st in ["wait", "bets"]:
				m[k] = 0
				m["n" + k] = ""
				_refund()
				m.st = "wait" if int(m.a) != 0 or int(m.b) != 0 else "idle"
				_push()
			elif st != "over":
				_finish(opponent_of(peer), "as %s left the ring" % String(m.get("n" + k, "")))
			return
	var now := _now()
	if st == "fight":
		for k: String in ["a", "b"]:
			var peer := int(m[k])
			var blk := (int(m.blk) & (1 if k == "a" else 2)) != 0
			m["s" + k] = SocialBoxRules.regen(float(m["s" + k]), delta, blk, now - float(_last_punch.get(peer, -10.0)))
	m.t = maxf(0.0, float(m.get("t", 0.0)) - (0.0 if st == "down" else delta))
	match st:
		"bets":
			if float(m.t) <= 0.0:
				m.st = "bell"
				m.t = 2.0
				_push()
		"bell":
			if float(m.t) <= 0.0:
				m.st = "fight"
				m.t = round_sec
				_bell(1)
				_push()
		"fight":
			if float(m.t) <= 0.0:
				_bell(2)
				if int(m.rnd) >= SocialBoxRules.ROUNDS:
					var w := SocialBoxRules.judge(int(m.ka), int(m.kb), int(m.pa), int(m.pb))
					_finish(int(m.a) if w == 0 else (int(m.b) if w == 1 else -1), "on points after %d rounds" % SocialBoxRules.ROUNDS)
				else:
					m.st = "break"
					m.t = SocialBoxRules.BREAK_SEC
					m.sa = SocialBoxRules.STAM_MAX
					m.sb = SocialBoxRules.STAM_MAX
					m.blk = 0
					_corners()
					_push()
		"break":
			if float(m.t) <= 0.0:
				m.rnd = int(m.rnd) + 1
				m.st = "fight"
				m.t = round_sec
				_bell(1)
				_push()
		"down":
			_count_t -= delta
			if _count_t <= 0.0:
				_count_t = SocialBoxRules.COUNT_SEC
				m.cnt = int(m.cnt) + 1
				var dn := int(m.dn)
				var stars := int(m.ka if dn == int(m.a) else m.kb)
				if stars <= 0 or int(m.cnt) >= SocialBoxRules.COUNT_OUT:
					if int(m.cnt) >= SocialBoxRules.COUNT_OUT:
						_finish(opponent_of(dn), "by knock-out")
						return
				elif int(m.cnt) >= SocialBoxRules.COUNT_UP and _upright(dn):
					m.st = "fight"
					m.dn = 0
					m.cnt = 0
					m["sa" if dn == int(m.a) else "sb"] = 60.0
					_corners()
					_bell(1)
				_push()
		"over":
			if float(m.t) <= 0.0:
				for k: String in ["a", "b"]:
					if int(m.get(k, 0)) != 0:
						_out_one(int(m[k]))
				m = _blank()
				_push()
	_send_t -= delta
	if _send_t <= 0.0 and st in ["fight", "down", "bets", "bell", "break"]:
		_send_t = 0.5
		_push()


## Host: the end of a fight. winner = peer, or -1 for a draw.
func _finish(winner: int, how: String) -> void:
	m.st = "over"
	m.t = 7.0
	m.win = winner
	m.blk = 0
	var paid := 0
	var bets: Dictionary = m.get("bets", {})
	var widx := -1
	if winner > 0:
		widx = 0 if winner == int(m.a) else 1
	for k: Variant in bets:
		var b: Array = bets[k]
		paid += SocialBoxRules.payout(int(b[1]), int(b[0]), widx)
	if paid > 0:
		Game.wallet += paid
		Game._mark("econ")
	if winner > 0:
		champ = Net.player_name(winner)
		_belt_t = 0
		Game._announce("%s wins at Snowglove Gym %s! The champion's belt goes to %s.%s" % [champ, how, champ, (" Bets paid out %s." % Defs.money(paid)) if paid > 0 else ""])
		print("[box] winner %d %s" % [winner, how])
	else:
		Game._announce("A draw at Snowglove Gym! Bets go back.")
		print("[box] draw")
	_bell(3)
	for id in Net.targets():
		fx_win.rpc_id(id, winner)
	fx_win(winner)
	_push()


func _refund() -> void:
	var back := int(m.get("pot", 0))
	if back > 0:
		Game.wallet += back
		Game._mark("econ")
	m.bets = {}
	m.pot = 0


## Host: both boxers back to their corners (a new round, a boxer got up).
func _corners() -> void:
	for side in 2:
		var peer := int(m.a if side == 0 else m.b)
		if peer == Net.my_id():
			_enter(side)
		elif peer != 0:
			_enter.rpc_id(peer, side)


func _out_one(peer: int) -> void:
	var side := 0 if int(m.get("a", 0)) == peer else 1
	if peer == Net.my_id():
		_leave_ring(side)
	else:
		_leave_ring.rpc_id(peer, side)


func _bell(n: int) -> void:
	for id in Net.targets():
		fx_bell.rpc_id(id, n)
	fx_bell(n)


## Host: the match changed: it goes to everyone on the next flush (and to late joiners).
func _push() -> void:
	Game.ext_sync("social")
	_show_state()


# ======================================================================== messages

## Host -> a boxer: step into your corner of the ring.
@rpc("authority", "call_remote", "reliable")
func _enter(side: int) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or p.seat_vehicle:
		return
	var c := RED_CORNER if side == 0 else BLUE_CORNER
	p.global_position = ring_pt(c) + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	var to := ring_mid() - p.global_position
	p._facing = atan2(-to.x, -to.z)
	p._yaw = p._facing
	p.rotation.y = p._facing
	_blocking = false
	if CombatExt.ON and CombatExt.held_by(Net.my_id()) != "":
		Game.request("combat_hold", [0])   # gear and guns away: gloves on


## Host -> a boxer: out of the ring, onto the floor by your corner.
@rpc("authority", "call_remote", "reliable")
func _leave_ring(side: int) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null:
		return
	if p.state == "ragdoll":
		p._get_up()
	var d := SocialBoxBuild.DECK_HALF + 1.3
	var h := Vector3(-d, SocialBoxBuild.FLOOR + 0.1, SocialBoxBuild.RING_Z + d) if side == 0 else Vector3(d, SocialBoxBuild.FLOOR + 0.1, SocialBoxBuild.RING_Z - d)
	p.global_position = hall_pt(h)
	p.velocity = Vector3.ZERO


## Host -> the boxer who is knocked down: the game's own tumble.
@rpc("authority", "call_remote", "reliable")
func _go_down(push: Vector3) -> void:
	if not push.is_finite():
		return
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or p.state != "walk":
		return
	push = push.limit_length(5.0)
	p.start_ragdoll_local(push, push * 6.0)


## Host -> everyone: a punch was thrown (and what came of it).
@rpc("authority", "call_remote", "reliable")
func fx_punch(att: int, kind: String, word: String, hit: bool) -> void:
	var a := Game._player_node(att) as Player
	if a == null:
		return
	var pose: SocialBoxPose = _poses.get(att)
	if pose and not a.is_local:
		pose.throw(kind)   # the boxer's own PC showed his swing when he threw it
	var other := Game._player_node(opponent_of(att)) as Player
	var at := a.global_position + Vector3(0, 1.45, 0)
	if other:
		at = at.lerp(other.global_position + Vector3(0, 1.45, 0), 0.62)
	SoundDirector.at("throw", at, -4.0, 1.5 if kind == "jab" else 1.1)
	if hit:
		SoundDirector.at("punch_big" if kind == "hook" else "punch", at, 0.0, 1.0 if kind == "hook" else 1.15)
		Burst.spawn(self, at, Color("#ffd23f"), 10 if kind == "jab" else 18, 4.0, 0.12, 0.45, -6.0, 1.4)
		if other and other.rig:
			other.rig.set_expression("open", 0.8)
			if kind == "hook":
				other.rig.dizzy(1.2)
		if a.rig:
			a.rig.set_expression("grin", 0.8)
		var me := get_tree().get_first_node_in_group("local_player") as Player
		if me and other == me:
			me.shake(0.06 if kind == "jab" else 0.14)
	elif word == "BLOCK!":
		SoundDirector.at("thud", at, 0.0, 1.2)
	# words for hooks, blocks and slips; a jab only now and then (a flurry of JAB! is unreadable)
	_jab_n += 1
	if word != "" and (word != "JAB!" or _jab_n % 4 == 0):
		_word(at + Vector3(0, 0.25, 0), word, Color("#ffe08a") if hit else Color("#f6ecda"))


func _word(at: Vector3, word: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = word
	l.font = load("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf") as Font
	l.font_size = 72
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color("#2b2522")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", at + Vector3(0, 0.7, 0), 0.7).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.tween_callback(l.queue_free)


## Host -> everyone: the bell (n dings).
@rpc("authority", "call_remote", "reliable")
func fx_bell(n: int) -> void:
	var at := ring_mid() + Vector3(0, 2.0, 0)
	for i in clampi(n, 1, 3):
		get_tree().create_timer(0.32 * float(i)).timeout.connect(func() -> void: SoundDirector.at("church_bell", at, -2.0, 1.6))


## Host -> everyone: the ceremony. winner = peer, -1 = a draw.
@rpc("authority", "call_remote", "reliable")
func fx_win(winner: int) -> void:
	var at := ring_mid() + Vector3(0, 2.4, 0)
	SoundDirector.at("crowd_cheer", at, 0.0, 1.0)
	SoundDirector.at("mission_done", at, -4.0, 1.0)
	for i in 4:
		get_tree().create_timer(0.35 * float(i)).timeout.connect(func() -> void:
			Burst.spawn(self, at + Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 1.0), randf_range(-1.5, 1.5)), [Color("#d9962b"), Color("#f6ecda"), Color("#b8352b"), Color("#2f5d9a")][i % 4], 26, 5.0, 0.1, 1.4, -4.0, 1.2))
	var w := Game._player_node(winner) as Player
	if w:
		var pose: SocialBoxPose = _poses.get(winner)
		if pose:
			pose.cheer(5.5)
		if w.rig:
			w.rig.set_expression("grin", 5.0)


# ======================================================================== every PC: show the state

## A new match state arrived (or the host changed it).
func _show_state() -> void:
	_recv_ms = Time.get_ticks_msec()
	_sync_boxers()
	if _champ_label:
		_champ_label.text = ("CHAMPION\n%s" % champ) if champ != "" else "CHAMPION\n(the belt waits for a winner)"
	if _hud:
		_hud.refresh()


## Gloves and the guard pose on the two boxers, off everyone else.
func _sync_boxers() -> void:
	var want := {}
	var st := String(m.get("st", "idle"))
	if st != "idle":
		for k: String in ["a", "b"]:
			if int(m.get(k, 0)) != 0:
				want[int(m[k])] = k
	for peer: Variant in _poses.keys():
		if not want.has(peer):
			_undress(int(peer))
	for peer: int in want:
		var p := Game._player_node(peer) as Player
		if p == null or p.rig == null or p.rig.human == null:
			continue
		if not _poses.has(peer) or p.rig.human.hold_pose != _poses[peer]:
			var pose := SocialBoxPose.new()
			_poses[peer] = pose
			p.rig.human.hold_pose = pose
			var gl: Array = []
			var col := SocialBoxBuild.RED if want[peer] == "a" else SocialBoxBuild.BLUE
			for side in 2:
				var g := CombatGear.model("w_gloves")
				for c in g.get_children():
					var mi := c as MeshInstance3D
					if mi and mi.position.y > 0.0:
						mi.material_override = Toon.mat(col, 0.0)
				g.scale = Vector3.ONE * 1.5
				if p.rig.wrists.size() > side:
					p.rig.wrists[side].add_child(g)
					g.position = Vector3(0, -0.6 * p.rig.human.palm_len(), 0)
				p.rig.human.set_grip(side, 1.0)
				gl.append(g)
			_gloves[peer] = gl
		var pz: SocialBoxPose = _poses[peer]
		var bit := 1 if want[peer] == "a" else 2
		if not (p.is_local and not auto):
			pz.block = (int(m.get("blk", 0)) & bit) != 0


## The champion's belt round the waist of the player whose name holds it (every PC, every two seconds).
func _sync_belt() -> void:
	var who: Player = null
	if champ != "":
		for n in get_tree().get_nodes_in_group("players"):
			var o := n as Player
			if o and o.rig and Net.player_name(o.peer_id) == champ:
				who = o
				break
	if _belt_on and is_instance_valid(_belt_on):
		if who and _belt_on.get_parent() == who.rig:
			return
		_belt_on.queue_free()
		_belt_on = null
	if who == null:
		return
	var st := Props.vc_begin()
	var r := 0.205
	for i in 16:
		var a := TAU * float(i) / 16.0
		Props.vc_box(st, Vector3(0.09, 0.11, 0.035), Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * r, 0, cos(a) * r)), Color("#5b3a28"))
	Props.vc_box(st, Vector3(0.2, 0.15, 0.04), Transform3D(Basis(), Vector3(0, 0, -r - 0.02)), SocialBoxBuild.GOLD)
	Props.vc_box(st, Vector3(0.12, 0.09, 0.03), Transform3D(Basis(), Vector3(0, 0, -r - 0.04)), Color("#f2d27a"))
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.07, 0.11, 0.035), Transform3D(Basis(Vector3.UP, -s * 0.5), Vector3(s * 0.13, 0, -r)), SocialBoxBuild.GOLD)
	var holder := Node3D.new()
	holder.name = "ChampBelt"
	Props.vc_commit(st, holder, 0.0, 60.0, false)
	who.rig.add_child(holder)
	var hip := 0.98
	if who.rig.human:
		hip = float(who.rig.human._hip_h) * 1.08
	holder.position = Vector3(0, hip, 0)
	_belt_on = holder


func _undress(peer: int) -> void:
	var p := Game._player_node(peer) as Player
	if p and p.rig and p.rig.human and p.rig.human.hold_pose == _poses.get(peer):
		p.rig.human.hold_pose = null
		for side in 2:
			p.rig.human.set_grip(side, 0.0)
	for g: Variant in _gloves.get(peer, []):
		if is_instance_valid(g):
			(g as Node).queue_free()
	_poses.erase(peer)
	_gloves.erase(peer)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_host_tick(delta)
	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = 0.5
		if String(m.get("st", "idle")) != "idle" or not _poses.is_empty():
			_sync_boxers()
		_belt_t -= 1
		if _belt_t <= 0:
			_belt_t = 4
			_sync_belt()
	if _score_label and String(m.get("st", "idle")) != "idle":
		_score_label.text = _board_text()
	elif _score_label and _score_label.text != "":
		_score_label.text = ""
	var me := get_tree().get_first_node_in_group("local_player") as Player
	if me and boxing(me):
		_local_input(me, delta)


func _board_text() -> String:
	var st := String(m.get("st", "idle"))
	var c := clock()
	var head := ""
	match st:
		"wait":
			head = "waiting for a boxer"
		"bets":
			head = "bets close in %d" % ceili(c)
		"bell":
			head = "seconds out..."
		"fight":
			head = "ROUND %d   %d:%02d" % [int(m.rnd), int(c) / 60, int(c) % 60]
		"down":
			head = "%d !" % int(m.cnt)
		"break":
			head = "break - round %d next" % (int(m.rnd) + 1)
		"over":
			var w := int(m.get("win", 0))
			head = ("%s WINS" % (String(m.na) if w == int(m.a) else String(m.nb))) if w > 0 else "A DRAW"
	return "%s  %s  vs  %s  %s\n%s" % [String(m.get("na", "-")), "★".repeat(int(m.get("ka", 0))), "★".repeat(int(m.get("kb", 0))), String(m.get("nb", "-")), head]


# ======================================================================== own boxer: moving and punching

## Called by the player script each physics frame (before its own walking). true = the ring moved him.
static func hold(p: Player, delta: float) -> bool:
	if inst == null or not is_instance_valid(inst) or not boxing(p):
		return false
	if SocialBag.running and not is_boxer(p.peer_id):
		p.velocity = Vector3(0, minf(p.velocity.y, 0.0) - 24.0 * delta, 0)
		p.rotation.y = p._facing
		p.move_and_slide()
		return true
	return inst._hold(p, delta)


func _hold(p: Player, delta: float) -> bool:
	var st := String(m.get("st", "idle"))
	var other := Game._player_node(opponent_of(p.peer_id))
	var input := Vector2.ZERO
	if auto:
		input = _ai_move(p, other)
	elif not p.ui_blocked() and st in ["fight", "bets", "bell", "break", "wait"]:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_y := Basis(Vector3.UP, p._yaw)
	var dir := basis_y * Vector3(input.x, 0, input.y)
	var speed := SPEED * (0.75 if _blocking else 1.0)
	var target := dir * speed
	if _dodge_t > 0.0:
		_dodge_t -= delta
		target += _dodge_v
	var accel := 16.0
	p.velocity.x = lerpf(p.velocity.x, target.x, 1.0 - exp(-accel * delta))
	p.velocity.z = lerpf(p.velocity.z, target.z, 1.0 - exp(-accel * delta))
	if not p.is_on_floor():
		p.velocity.y -= 24.0 * delta
	else:
		p.velocity.y = minf(p.velocity.y, 0.0)
	# always face the other boxer
	if other:
		var to := other.global_position - p.global_position
		if Vector2(to.x, to.z).length() > 0.2:
			p._facing = lerp_angle(p._facing, atan2(-to.x, -to.z), 1.0 - exp(-12.0 * delta))
	p.rotation.y = p._facing
	p.move_and_slide()
	# never outside the ropes (a tumble can roll a boxer under them); after the fight the referee lets him out
	var r := to_ring(p.global_position)
	var rc := SocialBoxRules.clamp_in(r)
	if st != "over" and rc.distance_to(r) > 0.6:
		var w := ring_pt(rc)
		p.global_position = Vector3(w.x, maxf(p.global_position.y, w.y + 0.05), w.z)
		p.velocity = Vector3.ZERO
	return true


func _local_input(p: Player, delta: float) -> void:
	if p.state != "walk":
		return
	var st := String(m.get("st", "idle"))
	var pose: SocialBoxPose = _poses.get(p.peer_id)
	if auto:
		_ai_act(p, pose, delta)
		return
	if p.ui_blocked():
		return
	# block: Space held
	var want_block := Input.is_action_pressed("jump") and st == "fight"
	if want_block != _blocking:
		_blocking = want_block
		if pose:
			pose.block = want_block
		Game.request("social_box", ["block", 1 if want_block else 0])
	# hook: right mouse held long enough throws it at once; let go early = a right jab
	if _hook_down >= 0.0:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_hook_down += delta
			if _hook_down >= SocialBoxRules.HOOK_HOLD and not _hook_sent:
				_hook_sent = true
				_throw(p, "hook")
		else:
			if not _hook_sent:
				_throw(p, "jab")
			_hook_down = -1.0


func _unhandled_input(event: InputEvent) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or not boxing(p) or auto or p.ui_blocked():
		return
	var st := String(m.get("st", "idle"))
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_throw(p, "jab")
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_hook_down = 0.0
			_hook_sent = false
			get_viewport().set_input_as_handled()
	elif st == "fight" and (event.is_action_pressed("move_left") or event.is_action_pressed("move_right")):
		var k := "l" if event.is_action_pressed("move_left") else "r"
		var now := Time.get_ticks_msec()
		if now - int(_tap.get(k, -10000)) < 300:
			_dodge(p, -1.0 if k == "l" else 1.0)
			_tap[k] = -10000
		else:
			_tap[k] = now


func _throw(p: Player, kind: String) -> void:
	if String(m.get("st", "")) != "fight" or p.state != "walk":
		return
	var pose: SocialBoxPose = _poses.get(p.peer_id)
	if pose:
		pose.throw(kind)
	p.velocity += -p.global_transform.basis.z * (1.2 if kind == "jab" else 2.0)
	Game.request("social_box", [kind])


func _dodge(p: Player, dir: float) -> void:
	var other := Game._player_node(opponent_of(p.peer_id))
	var fwd := -p.global_transform.basis.z
	if other:
		fwd = (other.global_position - p.global_position)
		fwd.y = 0.0
		fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	_dodge_v = right * dir * DODGE_SPEED
	_dodge_t = 0.22
	var pose: SocialBoxPose = _poses.get(p.peer_id)
	if pose:
		pose.dodge(-dir)
	Game.request("social_box", ["dodge", int(dir)])


# ======================================================================== picture tours: boxing by itself

func _ai_move(p: Player, other: Node3D) -> Vector2:
	if other == null or String(m.get("st", "")) != "fight":
		return Vector2.ZERO
	var to := other.global_position - p.global_position
	to.y = 0.0
	var d := to.length()
	var w := Vector3.ZERO
	if d > 1.45:
		w = to.normalized()
	elif d < 1.0:
		w = -to.normalized()
	else:
		w = to.normalized().cross(Vector3.UP) * (0.5 if (Time.get_ticks_msec() / 1500) % 2 == 0 else -0.5)
	var inv := Basis(Vector3.UP, p._yaw).inverse()
	var l := inv * w
	return Vector2(l.x, l.z).limit_length(1.0)


func _ai_act(p: Player, pose: SocialBoxPose, delta: float) -> void:
	_ai_t -= delta
	if String(m.get("st", "")) != "fight" or _ai_t > 0.0:
		if String(m.get("st", "")) != "fight" and _blocking:
			_blocking = false
			if pose:
				pose.block = false
		return
	_ai_t = randf_range(0.35, 0.8)
	var other := Game._player_node(opponent_of(p.peer_id))
	if other == null or other.global_position.distance_to(p.global_position) > 2.2:
		return
	var red := int(m.a) == p.peer_id
	var my_stam := float(m.sa if red else m.sb)
	var r := randf()
	if _blocking:
		_blocking = false
		if pose:
			pose.block = false
		Game.request("social_box", ["block", 0])
		return
	if r < 0.14 and my_stam > 30.0:
		_blocking = true
		if pose:
			pose.block = true
		Game.request("social_box", ["block", 1])
	elif r < 0.22:
		_dodge(p, -1.0 if randf() < 0.5 else 1.0)
	elif r < 0.45 and my_stam > 25.0:
		_throw(p, "hook")
	else:
		_throw(p, "jab")
