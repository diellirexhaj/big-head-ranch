class_name LandExt
extends RefCounted
## Feature seat "land": the wild land round the ranch. Friends fell its trees with axes, take the logs (wood),
## grub the stumps and break the rocks (stone); when a parcel is clear it becomes ranch land: the fence moves
## out round it, the map shows the bigger ranch and RanchSpots.is_land() says yes there (build mode, the build
## seat and the ranch's own systems then use it).
## Files: scripts/ext/land/ - land_plan.gd (where every parcel, tree and rock is: fixed numbers),
## land_ctl.gd (the one node in the world: drawing, axe, effects, fence), land_fx.gd (falling tree, chips,
## logs, stumps), land_shots.gd (pictures and the played-through checks).
## THE HOST DECIDES. Messages:
##   land_hit  [uid]   one axe blow at a tree / stump / rock (the host checks reach, swing rate, order)
##   land_take [uid]   pick up the logs of a felled tree
## No land fee: the owner asked for land you EARN by clearing it; the wood and stone are the reward and a
## bank trip in the middle of a chopping session would only break the fun with friends.

## false = the game behaves exactly as if this feature did not exist.
const ON := true

const STATE_V := 1
const REACH := 3.6          # metres from the player to the thing he hits (plus some lag)
const SWING_MIN := 0.4      # seconds between two blows of one player (a swing takes 0.85 s; room for lag)
const STUMP_HP := 2
const STUMP_WOOD := 1
## item phase characters (one per item in the parcel string)
const STANDING := "0"
const FALLEN := "1"         # logs and stump lie there
const NO_LOGS := "2"        # logs taken, stump left
const NO_STUMP := "3"       # stump grubbed, logs still lying
const GONE := "4"           # nothing left

static var phases: Array = []        # parcel -> String (one character per item)
static var hits: Dictionary = {}     # uid -> blows so far on the current phase (trunk, stump or rock)
static var _last_swing: Dictionary = {}   # host: peer -> msec of the last blow
static var _quiet := false               # selftest: no toasts / no effects
static var _claimed_cache: Array = []
static var seq := 0                      # counts the host's changes; a PC animates only changes that follow on
static var falls: Dictionary = {}        # uid -> the way the tree fell (0..FALL_DIRS-1), while stump or logs are there
const FALL_DIRS := 16


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if phases.size() != LandPlan.count():
		reset()
	if root.get_node_or_null("LandCtl") == null:
		var c := LandCtl.new()
		c.name = "LandCtl"
		root.add_child(c)


# ------------------------------------------------------------------ rules (same on every PC)
static func reset() -> void:
	phases = []
	for i in LandPlan.count():
		phases.append(STANDING.repeat(LandPlan.items(i).size()))
	hits = {}
	falls = {}
	_claimed_cache = []


static func phase(uid: int) -> String:
	var pi := uid / 100
	var ii := uid % 100
	if uid < 0 or pi >= phases.size() or ii >= String(phases[pi]).length():
		return ""
	return String(phases[pi])[ii]


static func _set_phase(uid: int, ph: String) -> void:
	var pi := uid / 100
	var ii := uid % 100
	var s := String(phases[pi])
	phases[pi] = s.substr(0, ii) + ph + s.substr(ii + 1)
	_claimed_cache = []
	if ph == GONE or ph == STANDING:
		falls.erase(uid)


## The way a felled tree lies (unit vector in x, z).
static func fall_dir(uid: int) -> Vector2:
	if falls.has(uid):
		return Vector2.from_angle(float(falls[uid]) / float(FALL_DIRS) * TAU)
	var it := LandPlan.item(uid)
	return (it.lean as Vector2) if not it.is_empty() else Vector2(0, 1)


## Host: which way a tree falls. Of 16 ways, the one with the clearest gap between the standing trees and
## rocks, leaning the way the tree leans when that is clear too - and never across the fence into the ranch.
static func choose_fall(uid: int) -> int:
	var it := LandPlan.item(uid)
	var p: Vector2 = it.pos
	var h := LandFx.tree_height(it)
	var land := LandPlan.land_rects(claimed())
	var obs: Array = []
	for i in LandPlan.count():
		if not LandPlan.rect(i).grow(h + 2.0).has_point(p):
			continue
		for o: Dictionary in LandPlan.items(i):
			var ou := int(o.uid)
			if ou == uid or (o.pos as Vector2).distance_to(p) > h + 2.0:
				continue
			if phase(ou) == STANDING:
				obs.append([o.pos, 0.95 if o.kind == "tree" else 1.0])
	for t: Array in LandPlan.wall_trees():
		if (t[0] as Vector2).distance_to(p) < h + 2.0:
			obs.append([t[0], 1.0])
	for t: Array in RanchSpots.belt_trees():
		if (t[0] as Vector2).distance_to(p) < h + 2.0 and not LandPlan.in_any(t[0] as Vector2):
			obs.append([t[0], 1.2])
	var lean: Vector2 = it.lean
	var best := 0
	var best_s := -1e9
	for k in FALL_DIRS:
		var d := Vector2.from_angle(float(k) / float(FALL_DIRS) * TAU)
		var clear := 99.0
		var ranch := false
		var t := 0.8
		while t <= h * 0.95:
			var q := p + d * t
			if LandPlan.in_rects(land, q):
				ranch = true
			for o: Array in obs:
				clear = minf(clear, q.distance_to(o[0] as Vector2) - float(o[1]))
			t += 0.6
		var sc := minf(clear, 1.2) * 4.0 + d.dot(lean) * 1.0 - (1000.0 if ranch else 0.0)
		if sc > best_s:
			best_s = sc
			best = k
	return best


## Every item of the parcel is gone: it is ranch land.
static func cleared(i: int) -> bool:
	if i < 0 or i >= phases.size():
		return false
	var s := String(phases[i])
	for k in s.length():
		if s[k] != GONE:
			return false
	return true


## Array of bool, one per parcel.
static func claimed() -> Array:
	if _claimed_cache.size() != LandPlan.count():
		_claimed_cache = []
		for i in LandPlan.count():
			_claimed_cache.append(cleared(i))
	return _claimed_cache


static func claimed_rects() -> Array:
	var out: Array = []
	var c := claimed()
	for i in LandPlan.count():
		if c[i]:
			out.append(LandPlan.rect(i))
	return out


## THE answer for RanchSpots.is_land: the old ranch or a claimed parcel, `margin` inside the outline.
static func is_land(x: float, z: float, margin: float) -> bool:
	var land := LandPlan.land_rects(claimed())
	var p := Vector2(x, z)
	if not LandPlan.in_rects(land, p):
		return false
	if margin <= 0.0:
		return true
	# every point of a small ring round p must be land too (the outline can be L-shaped)
	for k in 8:
		var a := float(k) / 8.0 * TAU
		if not LandPlan.in_rects(land, p + Vector2(cos(a), sin(a)) * margin):
			return false
	return true


## A parcel that touches ranch land can be worked; the next row waits until the one in front is clear.
static func workable(i: int) -> bool:
	return i >= 0 and i < LandPlan.count() and not cleared(i) and LandPlan.touches(i, claimed())


## Counts of what is left in parcel i: {trees, stumps, logs, rocks}.
static func left(i: int) -> Dictionary:
	var out := {"trees": 0, "stumps": 0, "logs": 0, "rocks": 0}
	var its := LandPlan.items(i)
	var s := String(phases[i]) if i < phases.size() else ""
	for k in mini(its.size(), s.length()):
		var it: Dictionary = its[k]
		var ph := s[k]
		if it.kind == "rock":
			if ph != GONE:
				out.rocks += 1
		elif ph == STANDING:
			out.trees += 1
		else:
			if ph == FALLEN or ph == NO_LOGS:
				out.stumps += 1
			if ph == FALLEN or ph == NO_STUMP:
				out.logs += 1
	return out


## What a blow at this item does now: "trunk", "stump", "rock" or "" (nothing to hit).
static func blow_kind(uid: int) -> String:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return ""
	var ph := phase(uid)
	if it.kind == "rock":
		return "rock" if ph == STANDING else ""
	if ph == STANDING:
		return "trunk"
	if ph == FALLEN or ph == NO_LOGS:
		return "stump"
	return ""


static func blow_hp(uid: int) -> int:
	var it := LandPlan.item(uid)
	match blow_kind(uid):
		"trunk", "rock":
			return int(it.hp)
		"stump":
			return STUMP_HP
	return 0


## Where the log pile of a felled tree lies (its middle), for reach checks and the pick-up spot.
static func logs_spot(uid: int) -> Vector2:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return Vector2.INF
	return LandFx.pile_spot(it)


static func _say(peer: int, text: String) -> void:
	if not _quiet:
		Game._toast_to(peer, text)


static func _peer_xz(peer: int) -> Vector2:
	if Game.has_method("_player_node"):
		var n := Game._player_node(peer)
		if n != null:
			return Vector2(n.global_position.x, n.global_position.z)
	return Vector2.INF


static var _test_pos: Dictionary = {}   # selftest: peer -> Vector2 (instead of a player node)
static var _test_now := -1


static func _pos_of(peer: int) -> Vector2:
	if _test_pos.has(peer):
		return _test_pos[peer]
	return _peer_xz(peer)


static func _now_ms() -> int:
	return _test_now if _test_now >= 0 else Time.get_ticks_msec()


# ------------------------------------------------------------------ host
## Host only. A player asked for something: Game.request("land_<verb>", [args]) arrives here.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"land_hit":
			var uid := Game._int_arg(args, 0, 0, LandPlan.count() * 100 - 1)
			if uid < 0:
				return true
			var it := LandPlan.item(uid)
			if it.is_empty() or not workable(uid / 100):
				return true
			var kind := blow_kind(uid)
			if kind == "":
				return true
			var at := _pos_of(peer)
			if at == Vector2.INF or at.distance_to(it.pos as Vector2) > REACH + 0.9:
				return true
			var now := _now_ms()
			if _last_swing.has(peer) and now - int(_last_swing[peer]) < int(SWING_MIN * 1000.0):
				return true
			_last_swing[peer] = now
			var n := int(hits.get(uid, 0)) + 1
			var hp := blow_hp(uid)
			if n < hp:
				hits[uid] = n
				_fx("hit", uid, peer, n, hp)
				return true
			hits.erase(uid)
			match kind:
				"trunk":
					falls[uid] = choose_fall(uid)
					_set_phase(uid, FALLEN)
					Game._add_xp(1)
					_fx("fall", uid, peer, n, hp)
					# --- start seat --- on the run-down ranch a felled tree leaves 2 to 4 real logs to carry
					# (to the saw bench) instead of wood in the storage; the story counts the tree
					StoryExt.note("felled", "", 1, peer)
					if StartExt.ON and StartExt.on and ItemsExt.ON:
						_set_phase(uid, NO_LOGS)
						var lp := logs_spot(uid)
						var nlogs := clampi(int(it.wood), 2, 4)
						if not _quiet and lp != Vector2.INF:
							Game.get_tree().create_timer(1.4).timeout.connect(func() -> void:
								ItemsExt.spawn("log", nlogs, Vector3(lp.x, MapBuilder.height(lp.x, lp.y) + 0.3, lp.y), float(falls.get(uid, 0)) * TAU / float(FALL_DIRS)))
					# --- end start seat ---
				"stump":
					_set_phase(uid, GONE if phase(uid) == NO_LOGS else NO_STUMP)
					_give(peer, "wood", STUMP_WOOD, "")
					_fx("stump", uid, peer, n, hp)
				"rock":
					_set_phase(uid, GONE)
					_give(peer, "stone", int(it.stone), "")
					_fx("rock", uid, peer, n, hp)
			_after_change(uid / 100, peer)
		"land_take":
			var uid := Game._int_arg(args, 0, 0, LandPlan.count() * 100 - 1)
			if uid < 0:
				return true
			var it := LandPlan.item(uid)
			var ph := phase(uid)
			if it.is_empty() or it.kind != "tree" or not (ph == FALLEN or ph == NO_STUMP):
				return true
			var at := _pos_of(peer)
			if at == Vector2.INF or at.distance_to(logs_spot(uid)) > REACH + 1.0:
				return true
			_set_phase(uid, NO_LOGS if ph == FALLEN else GONE)
			_give(peer, "wood", int(it.wood), "logs")
			_after_change(uid / 100, peer)
		_:
			return true   # an unknown land_ word: ours, and ignored
	return true


static func _give(peer: int, item: String, n: int, how: String) -> void:
	Game.inventory[item] = int(Game.inventory.get(item, 0)) + n
	Game._mark("econ")
	if how == "logs":
		_say(peer, "+%d wood (in the ranch storage)" % n)
	elif item == "stone":
		_say(peer, "+%d stone (in the ranch storage)" % n)


## Host: a phase changed. Sync, and claim the parcel when it is clear.
static func _after_change(i: int, peer: int) -> void:
	seq += 1
	Game.ext_sync("land")
	if cleared(i):
		Game._add_xp(25)
		_fx("claim", i * 100, peer, 0, 0)   # the calm banner "The ranch grew" on every PC


## Tell every PC about a blow (shake, chips, sound) - the state itself travels with ext_sync.
static func _fx(what: String, uid: int, peer: int, n: int, hp: int) -> void:
	if _quiet:
		return
	var ctl := LandCtl.inst
	if ctl != null and is_instance_valid(ctl):
		ctl.host_fx(what, uid, peer, n, hp)


## Host, a player left: forget his swing clock.
static func forget(peer: int) -> void:
	_last_swing.erase(peer)


# ------------------------------------------------------------------ state
## Small: one character per item (about 40 per parcel) and the blows of trees in work.
static func state() -> Dictionary:
	var h := {}
	for uid: int in hits:
		h[str(uid)] = int(hits[uid])
	var f := {}
	for uid: int in falls:
		f[str(uid)] = int(falls[uid])
	return {"v": STATE_V, "p": phases.duplicate(), "h": h, "q": seq, "f": f}


## Take a state from a save file or from the host. {} means a brand-new game: all wild.
static func apply_state(d: Dictionary) -> void:
	reset()
	var p: Variant = d.get("p")
	if p is Array:
		for i in mini((p as Array).size(), LandPlan.count()):
			var s: Variant = (p as Array)[i]
			if not s is String:
				continue
			phases[i] = _clean_phase(String(s), i)
	falls = {}
	var fv: Variant = d.get("f")
	if fv is Dictionary:
		for k: Variant in (fv as Dictionary):
			var ks := str(k)
			var v: Variant = (fv as Dictionary)[k]
			if not ks.is_valid_int() or not (v is int or v is float) or falls.size() >= 600:
				continue
			var uid := ks.to_int()
			var ph := phase(uid)
			if (ph == FALLEN or ph == NO_LOGS or ph == NO_STUMP) and int(v) >= 0 and int(v) < FALL_DIRS:
				falls[uid] = int(v)
	var q: Variant = d.get("q")
	seq = int(q) if (q is int or q is float) and is_finite(float(q)) else 0
	var h: Variant = d.get("h")
	if h is Dictionary:
		for k: Variant in (h as Dictionary):
			var ks := str(k)
			var v: Variant = (h as Dictionary)[k]
			if not ks.is_valid_int() or not (v is int or v is float) or hits.size() >= 64:
				continue
			var uid := ks.to_int()
			var hp := blow_hp(uid)
			if hp > 0 and int(v) > 0 and int(v) < hp:
				hits[uid] = int(v)
	_claimed_cache = []


## A parcel string from a save: only known characters, the right length. A parcel that was clear stays clear
## even if a newer build put more things in it (old saves keep their land).
static func _clean_phase(s: String, i: int) -> String:
	var its := LandPlan.items(i)
	var n := its.size()
	var all_gone := s.length() > 0
	for k in s.length():
		if s[k] != GONE:
			all_gone = false
	if all_gone:
		return GONE.repeat(n)
	var out := ""
	for k in n:
		var c := s[k] if k < s.length() else STANDING
		if not c in [STANDING, FALLEN, NO_LOGS, NO_STUMP, GONE]:
			c = STANDING
		if (its[k] as Dictionary).kind == "rock" and c != GONE:
			c = STANDING   # a rock only knows whole / gone
		out += c
	return out


# ------------------------------------------------------------------ the task
## The task for the task picker (J): the nearest wild parcel that can be worked now. {} when all is ranch land.
static func task(me: Vector2) -> Dictionary:
	var best := -1
	var bd := 1e9
	for i in LandPlan.count():
		if not workable(i):
			continue
		var d := LandPlan.rect(i).get_center().distance_to(me)
		if d < bd:
			bd = d
			best = i
	if best < 0:
		return {}
	var lf := left(best)
	var first := not claimed().has(true)
	var rc := LandPlan.rect(best)
	# guide to the middle of the parcel's edge that faces the ranch (where its sign stands)
	var a := RanchSpots.AREA
	var pos := rc.get_center()
	if rc.end.y <= a.position.y + 0.1:
		pos = Vector2(pos.x, rc.end.y + 1.5)
	elif rc.position.y >= a.end.y - 0.1:
		pos = Vector2(pos.x, rc.position.y - 1.5)
	else:
		pos = Vector2(rc.end.x + 1.5, pos.y)
	return {"title": "Clear your first piece of wild land" if first else "Clear more wild land",
		"desc": "%s: fell %d trees (E, hold to keep chopping), take the logs, grub the stumps, break %d rocks" % [LandPlan.title(best), int(lf.trees), int(lf.rocks)],
		"reward": "the ranch grows", "pos": pos}


# ------------------------------------------------------------------ the map
## The paper map (MapScreen): the picture of the valley was taken when the world loaded, so land cleared since
## is painted over in trodden-snow colour; the ranch's fence line is inked round the whole ranch; wild parcels
## that can be worked are dashed. to_map turns (x, z) metres into map pixels, k = pixels per metre.
static func draw_map(c: CanvasItem, to_map: Callable, k: float) -> void:
	var cl := claimed()
	for i in LandPlan.count():
		var rc := LandPlan.rect(i)
		var a: Vector2 = to_map.call(rc.position)
		var b: Vector2 = to_map.call(rc.end)
		if cl[i]:
			c.draw_rect(Rect2(a, b - a), Color("#e4ddd0"))
			c.draw_rect(Rect2(a, b - a), Color(0.85, 0.72, 0.55, 0.30))
		elif workable(i):
			var col := Color(0.30, 0.42, 0.30, 0.75)
			var w := maxf(1.0, 0.35 * k)
			var pts := [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), a]
			for k2 in 4:
				c.draw_dashed_line(pts[k2], pts[k2 + 1], col, w, maxf(3.0, 2.0 * k))
	if cl.has(true):
		for sg: Array in LandPlan.outline(cl):
			c.draw_line(to_map.call(sg[0]), to_map.call(sg[1]), Color("#7b5234"), maxf(1.5, 0.6 * k), true)


# ------------------------------------------------------------------ pictures and checks
## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	return LandSelftest.run()


static func shot(mode: String, main: Node, player: Node3D) -> void:
	await LandShots.run(mode, main, player)
