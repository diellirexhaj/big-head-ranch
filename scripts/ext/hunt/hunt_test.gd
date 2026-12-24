class_name HuntTest
extends RefCounted
## Hunt seat: the two-player check and its pictures.
##   --shot ext_hunt_host    on the host:  the herd grazes, notices, runs; a body hit takes two shots, a careful
##                           one takes one; the carcass stays; skin, quarter (two knives at once with the
##                           friend), carry, butcher table, parcels, crate, The Honest Cut's buying door;
##                           then the wolves: watch, circle, lunge, horn, peaceful switch, three hits, pelt.
##   --shot ext_hunt_friend  on a friend who joins LATE (the first carcass is already half skinned).
## Keys are pressed like a player presses them (E through the input system; headless runs, which have no
## input system, call the same handler). Pictures go to shots/full/hunt_*.png. Every check prints OK or
## FAIL; the last line is "[hunt] HOST DONE fails=N" / "[hunt] FRIEND DONE fails=N".

static var fails := 0
static var _cam: Camera3D = null
static var _main: Node = null
static var _who := "h"


static func _ok(cond: bool, what: String) -> void:
	print("[hunt] %s %s" % [what, "OK" if cond else "FAIL"])
	if not cond:
		fails += 1


static func _wait(tree: SceneTree, s: float) -> void:
	await tree.create_timer(s).timeout


static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func _pic(tree: SceneTree, n: String) -> void:
	if _cam == null:
		return
	await tree.process_frame
	await tree.process_frame
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var img: Image = _main.get_viewport().get_texture().get_image()
	img.save_png("res://shots/full/hunt_%s_%s.png" % [_who, n])
	print("[shot] saved hunt_%s_%s" % [_who, n])


## Put the picture camera somewhere and look at a point.
static func _view(from: Vector3, at: Vector3) -> void:
	if _cam == null:
		return
	from.y = maxf(from.y, MapBuilder.height(from.x, from.z) + 0.5)
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true


static func _ground(p: Vector3, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, MapBuilder.height(p.x, p.z) + lift, p.z)


static func _tp(p: Player, pos: Vector3) -> void:
	p.global_position = _ground(pos, 0.25)
	p.velocity = Vector3.ZERO


static func _face(p: Player, at: Vector3) -> void:
	var d := at - p.global_position
	p._yaw = atan2(-d.x, -d.z)
	p._facing = p._yaw
	p.rotation.y = p._yaw
	var h := Vector2(d.x, d.z).length()
	p._pitch = clampf(atan2(at.y - (p.global_position.y + 1.55), h) - 0.12, -1.0, 1.0)


static func _key(action: String, down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if _headless():        # no input system there: the key's state is set by hand
		if down:
			Input.action_press(action)
		else:
			Input.action_release(action)


## Press E like a player (a headless run has no input system: it calls what the key calls).
static func _press_e(tree: SceneTree, p: Player) -> void:
	p._update_interact_target()
	_key("interact", true)
	await tree.process_frame
	if _headless():
		p._do_interact()
	await tree.process_frame


## Press E on one particular thing (the butcher table, the buying door), like a player who steps until the
## prompt shows that thing (a hen or a pile next to it may be nearer). true = it was the target when pressed.
## Step (a little at a time) until E would use `target`; true when it would. Says what was nearer.
static func _step_to(tree: SceneTree, p: Player, target: Node) -> bool:
	if target == null:
		return false
	var at := p.global_position
	for k in 6:
		p._update_interact_target()
		if p.interact_target == target:
			return true
		var who := String(p.interact_target.name) if p.interact_target else "nothing"
		print("[hunt] (test) E would use %s, not %s (I stand at %s, it at %s): one step aside" % [who, target.name, str(p.global_position.snapped(Vector3.ONE * 0.1)), str((target as Node3D).global_position.snapped(Vector3.ONE * 0.1))])
		var side := Vector3(cos(float(k) * 2.1), 0.0, sin(float(k) * 2.1)) * 0.45
		_tp(p, at + side)
		_face(p, (target as Node3D).global_position)
		await _wait(tree, 0.3)
	return false


static func _press_on(tree: SceneTree, p: Player, target: Node) -> bool:
	if target == null:
		await _press_e(tree, p)
		return false
	var at := p.global_position
	for k in 6:
		p._update_interact_target()
		if p.interact_target == target:
			await _press_e(tree, p)
			_release_e()
			return true
		var who := String(p.interact_target.name) if p.interact_target else "nothing"
		print("[hunt] (test) E would use %s, not %s (I stand at %s, it at %s): one step aside" % [who, target.name, str(p.global_position.snapped(Vector3.ONE * 0.1)), str((target as Node3D).global_position.snapped(Vector3.ONE * 0.1))])
		var side := Vector3(cos(float(k) * 2.1), 0.0, sin(float(k) * 2.1)) * 0.45
		_tp(p, at + side)
		_face(p, (target as Node3D).global_position)
		await _wait(tree, 0.3)
	await _press_e(tree, p)
	_release_e()
	return false


static func _table_it() -> Node:
	var pc: HuntCarcass.Piece = HuntCarcass.inst._pieces.get("t:0") if HuntCarcass.inst else null
	return pc.it if pc else null


static func _door_it(tree: SceneTree) -> Node:
	return tree.root.find_child("HonestCutDoorUse", true, false)


static func _release_e() -> void:
	_key("interact", false)


static func _other(tree: SceneTree, p: Player) -> Player:
	for n in tree.get_nodes_in_group("players"):
		var o := n as Player
		if o and o != p and Net.players.has(o.peer_id):
			return o
	return null


static func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return space.intersect_ray(q).is_empty()


## A place to stand `dist` metres from `at`, preferring the side `want` (a direction), with a free line of
## fire and nothing solid where we stand.
static func _stand(p: Player, at: Vector3, want: Vector3, dist: float) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	want.y = 0.0
	want = want.normalized() if want.length() > 0.1 else Vector3(1, 0, 0)
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, 3.0]:
		var c := _ground(at + want.rotated(Vector3.UP, turn) * dist, 0.0)
		if _clear(space, c + Vector3(0, 1.4, 0), at + Vector3(0, 0.7, 0)) and _clear(space, c + Vector3(0, 2.5, 0), c + Vector3(0, 0.3, 0)):
			return c
	return _ground(at + want * dist, 0.0)


## Do one line of a piece with the knife: stand by it, look at the line, hold E until it is done.
static func _cut(tree: SceneTree, p: Player, key: String, line: int, steady: bool, side: float = 1.0) -> bool:
	var hc := HuntCarcass.inst
	var pc: HuntCarcass.Piece = hc._pieces.get(key)
	if pc == null:
		return false
	if key.begins_with("c:"):
		var right := Vector3(cos(pc.node.rotation.y), 0, -sin(pc.node.rotation.y))
		_tp(p, pc.node.position + right * 1.25 * side)
	else:
		_tp(p, pc.it.global_position)
	_face(p, pc.node.position + Vector3(0, 0.4, 0))
	hc.test_line = line
	hc.test_steady = 1 if steady else 0
	var stage0 := _stage(key)
	await _wait(tree, 0.3)
	await _step_to(tree, p, pc.it)
	await _press_e(tree, p)
	var done := false
	for i in 60:
		await _wait(tree, 0.1)
		var lines := HuntExt._piece_lines(key)
		if (int(lines[1]) >> line) & 1 == 1 or _stage(key) != stage0:
			done = true      # (the last line of a stage moves the piece on to the next stage)
			break
		if hc._cut.is_empty() and i > 30:
			break
	_release_e()
	hc.test_line = -1
	hc.test_steady = -1
	await _wait(tree, 0.25)
	return done


## What a piece is right now, as a text: it changes when a stage is finished (or a parcel is wrapped).
static func _stage(key: String) -> String:
	if key.begins_with("c:"):
		var row := HuntExt.carcass(int(key.substr(2)))
		return "gone" if row.is_empty() else str(int(row.st))
	var t: Dictionary = HuntTable.tables[int(key.substr(2))]
	return "%s|%d" % [String(t.sp), int(t.out)]


## Fire the gun in my hands at an animal (a real shot through GunNet: the host checks it). The aim point
## is asked again just before the shot, so a walking animal is led like a player would.
static func _fire_at(tree: SceneTree, p: Player, b: HuntGame.Beast, front: bool) -> bool:
	var gn := GunNet.inst
	gn.test_aim = 1
	for i in 80:
		gn.test_point = _body_point(b, front)
		_face(p, gn.test_point)
		if gn.gun_shown(p) != "" and gn._aim_k > 0.95 and i > 2:
			break
		await _wait(tree, 0.05)
	if gn.shown_loaded(gn.gun_shown(p)) <= 0:
		gn.try_reload()
		await _wait(tree, 3.4)
	var fired := false
	for i in 30:
		gn.test_point = _body_point(b, front)
		_face(p, gn.test_point)
		await tree.process_frame
		gn.test_point = _body_point(b, front)
		fired = gn.try_fire()
		if fired:
			break
		await _wait(tree, 0.1)
	await _wait(tree, 0.5)
	return fired


## A place to stand broadside to an animal (so the front third and the rest of it are plain to see).
static func _broadside(p: Player, b: HuntGame.Beast, dist: float) -> Vector3:
	var side := HuntDefs.forward(b.yaw).cross(Vector3.UP)
	var wind := HuntDefs.wind_to(Game.day, Game.hour())
	if side.dot(wind) < 0.0:
		side = -side          # the downwind side of it
	return _stand(p, b.pos, side, dist)


static func _body_point(b: HuntGame.Beast, front: bool) -> Vector3:
	var lk := HuntDefs.look(b.sp)
	var along := float(lk.len) * (0.42 if front else -0.24)
	var up := 0.8 if b.sp == "hare" else 0.62      # (a hare sits low: aim at its back, over the snow)
	return b.pos + Vector3(0, float(lk.tall) * up, 0) + HuntDefs.forward(b.yaw) * along


## The picture camera on the far side of the butcher table: the board, the quarter, the knife and the cook's face.
static func _table_view(tspot: Array) -> void:
	var tp: Vector3 = tspot[0]
	var fw := HuntDefs.forward(float(tspot[1]))
	var right := fw.cross(Vector3.UP)
	_view(tp - fw * 1.7 + right * 0.9 + Vector3(0, 1.75, 0), tp + fw * 0.25 + Vector3(0, 0.95, 0))


## Where a player stands to use the buying door: 1.6 m in front of it, `side` metres to one side.
static func _door_stand(door: Vector3, side: float) -> Vector3:
	var to := Spots.at("gate") - door
	to.y = 0.0
	to = to.normalized() if to.length() > 1.0 else Vector3(0, 0, 1)
	return door + to * 1.6 + to.cross(Vector3.UP) * side


## The picture camera beside the straw bed of the butcher post, low, looking at what lies on it.
static func _post_view(post: Array) -> void:
	var pp: Vector3 = post[0]
	var fw := HuntDefs.forward(float(post[1]))
	var side := fw.cross(Vector3.UP)
	_view(pp + fw * 2.6 + side * 1.6 + Vector3(0, 1.6, 0), pp + Vector3(0, 0.3, 0))


## The picture camera in front of the buying door (from the side the players come).
static func _door_view(door: Vector3) -> void:
	var to := Spots.at("gate") - door
	to.y = 0.0
	to = to.normalized() if to.length() > 1.0 else Vector3(0, 0, 1)
	_view(door + to * 5.0 + to.cross(Vector3.UP) * 1.6 + Vector3(0, 1.7, 0), door + Vector3(0, 1.4, 0))


## The picture camera on a wolf (or dog, or boar) going for a player: about 6.5 m from the animal, beside and a
## little beyond it, looking past it towards the player, so the animal fills the picture and the player is there.
static func _frame_pair(a: Vector3, b: Vector3) -> void:
	var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var dir := ab.normalized() if ab.length() > 0.3 else Vector3(0, 0, 1)
	var side := dir.cross(Vector3.UP)
	var near := ab.length() < 6.0
	var cam := b + dir * (1.5 if near else 3.0) + side * (5.5 if near else 5.6) + Vector3(0, 1.5, 0)
	_view(cam, b.lerp(a, 0.5 if near else 0.3) + Vector3(0, 0.6, 0))


## The predator nearest to a point (alive), or null.
static func _nearest_pred(a: HuntGame.Area, at: Vector3) -> HuntGame.Beast:
	var best: HuntGame.Beast = null
	for b: HuntGame.Beast in a.beasts:
		if b.alive and HuntDefs.is_predator(b.sp) and (best == null or b.pos.distance_to(at) < best.pos.distance_to(at)):
			best = b
	return best


## How many of a kind lie by a carcass: item piles within 4 m plus what the carcass row still keeps itself
## (while the items seat could not take them).
static func _left(cpos: Vector3, kind: String, row: Dictionary = {}) -> int:
	var n := ItemsExt.count_near(cpos, kind, 4.0)
	if not row.is_empty():
		if kind.begins_with("quarter_"):
			n += int(row.get("q", 0))
		elif kind.begins_with("hide_") or kind.begins_with("pelt_"):
			n += int(row.get("h", 0))
	return n


## Walk to the nearest pile of `kind` by `cpos` and press E (the items seat's "Take"). true = in my hands.
static func _take(tree: SceneTree, p: Player, cpos: Vector3, kind: String) -> bool:
	var id := ItemsExt.nearest(cpos, kind, 4.5)
	var at := cpos
	if id > 0:
		var r := ItemsExt.row_of(id)
		at = Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
	var away := Vector3(p.global_position.x - at.x, 0, p.global_position.z - at.z)
	# stand on the far side from the nearest other thing lying there (the hide beside the quarters)
	var other := Vector3.INF
	for oid: int in ItemsExt.rows:
		var o: Array = ItemsExt.rows[oid]
		if oid == id or String(o[ItemsExt.I_WHERE]) != "":
			continue
		var op := Vector3(float(o[ItemsExt.I_X]), at.y, float(o[ItemsExt.I_Z]))
		if op.distance_to(at) < 3.0 and (other == Vector3.INF or op.distance_to(at) < other.distance_to(at)):
			other = op
	if other != Vector3.INF:
		away = Vector3(at.x - other.x, 0, at.z - other.z)
	away = away.normalized() if away.length() > 0.2 else Vector3(1, 0, 0)
	_tp(p, at + away * 1.0)
	_face(p, at + Vector3(0, 0.2, 0))
	for k in 3:
		await _wait(tree, 0.45)
		await _press_e(tree, p)
		_release_e()
		await _wait(tree, 0.6)
		var hk := HuntExt.held_kind(Net.my_id())
		if hk == kind:
			return true
		if hk != "":
			print("[hunt] (test) E picked up %s instead of %s: set it down again" % [hk, kind])
			Game.request("drop_carry")
			await _wait(tree, 0.6)
	return false


## Units of a kind in my hands and backpack.
static func _have(peer: int, kind: String) -> int:
	var n := 0
	var h := HuntExt.held(peer)
	if not h.is_empty() and String(h[0]) == kind:
		n += int(h[1])
	for b: Variant in Game.backpack_items(peer):
		var bb := ItemsDefs.from_carry(String(b))
		if not bb.is_empty() and String(bb[0]) == kind:
			n += int(bb[1])
	return n


static func _hold(peer: int, id: String) -> void:
	CombatExt.held[str(peer)] = id
	Game.ext_sync("combat")
	if GunNet.inst:
		GunNet.inst.wake()


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	_main = main
	fails = 0
	var p := player as Player
	await _wait(tree, 1.0)
	if HuntGame.inst == null or HuntCarcass.inst == null:
		print("[hunt] FAIL: the hunt seat's nodes are not in this world")
		tree.quit()
		return
	if not _headless():
		_cam = Camera3D.new()
		_cam.fov = 52
		tree.get_first_node_in_group("world").add_child(_cam)
		main._attach_fx(_cam)
		_cam.current = true
	if GunNet.inst:
		GunNet.inst.hide_hud = true
	if mode.begins_with("hunt_friend"):
		_who = "f"
		await _friend(tree, p)
		print("[hunt] FRIEND DONE fails=%d" % fails)
	elif mode.begins_with("hunt_look"):
		_who = "look"
		await _look(tree, p)
	elif mode.begins_with("hunt_farm"):
		_who = "farm"
		await _farm(tree, p)
		print("[hunt] FARM DONE fails=%d" % fails)
	elif mode.begins_with("hunt_map"):
		_who = "map"
		await _mapcheck(tree, p)
		print("[hunt] MAP DONE fails=%d" % fails)
	elif mode.begins_with("hunt_wild"):
		_who = "wild"
		await _wild(tree, p)
		print("[hunt] WILD DONE fails=%d" % fails)
	else:
		_who = "h"
		await _host(tree, p, not mode.begins_with("hunt_solo"))
		print("[hunt] HOST DONE fails=%d" % fails)
	await _wait(tree, 1.0)
	tree.quit()


# ======================================================================== the host
static func _host(tree: SceneTree, p: Player, with_friend: bool) -> void:
	var g := HuntGame.inst
	var hc := HuntCarcass.inst
	Game.minutes = 10.0 * 60.0
	Game.inventory["g_scoped"] = 1
	Game.inventory["am_rifle"] = 80
	Game.inventory["w_horn"] = 1
	Game._mark("econ")
	_hold(1, "g_scoped")
	var a := g.area_of("whitetail_meadows")
	_ok(a != null and g.count("whitetail_meadows", "deer") == int(Defs.FULL_HERDS["whitetail_meadows"].deer), "the herd of Whitetail Meadows is whole (%d deer)" % g.count("whitetail_meadows", "deer"))
	_ok(not a.awake and (not g.is_physics_processing() or a.seen), "nobody near: the herd sleeps (no brain ticks; legs only move while a camera sees them)")
	_ok(HuntExt.zone_at(p.global_position) == "" and HuntExt.zone_at(a.c) == "whitetail_meadows", "the ranch is in no area; the meadow's middle is")
	var wind := HuntDefs.wind_to(Game.day, Game.hour())
	# ---- 1. the herd grazes; downwind and still it lets you come close
	var anchor: Vector3 = a.anchors[0]
	_tp(p, anchor + wind * 60.0)
	_view(anchor + wind * 13.0 + Vector3(3, 2.2, 0), anchor + Vector3(0, 0.7, 0))
	await _wait(tree, 3.0)
	_ok(a.awake and g.is_physics_processing(), "a player near: the herd is awake")
	var grp: Array = []
	for b: HuntGame.Beast in a.beasts:
		if b.group == 0:
			grp.append(b)
	# the deer of the group furthest down the wind (I come from that side first) and the one furthest up it
	var near: HuntGame.Beast = grp[0]
	var up_deer: HuntGame.Beast = grp[0]
	for b: HuntGame.Beast in grp:
		if b.pos.dot(wind) > near.pos.dot(wind):
			near = b
		if b.pos.dot(wind) < up_deer.pos.dot(wind):
			up_deer = b
	_view(near.pos + wind * 9.0 + Vector3(2.5, 1.9, 0), near.pos + Vector3(0, 0.7, 0))
	await _wait(tree, 1.5)
	await _pic(tree, "01_herd_grazing")
	if not with_friend:
		_tp(p, near.pos + wind * 30.0)
		await _wait(tree, 1.2)
		var calm := true
		for b: HuntGame.Beast in grp:
			if b.st == HuntGame.FLEE:
				calm = false
		_ok(calm, "downwind and standing still at 30 m: the deer keep grazing")
		# ---- 2. upwind they smell you: heads up, then they run and settle far away
		near = up_deer
		_tp(p, near.pos - wind * 29.0)
		_face(p, near.pos)
		var alert := false
		for i in 20:
			await _wait(tree, 0.1)
			for b: HuntGame.Beast in grp:
				if b.st == HuntGame.ALERT:
					alert = true
		_ok(alert, "upwind at 29 m: heads go up")
		_view(near.pos - wind * 8.0 + Vector3(2.0, 1.7, 0), near.pos + Vector3(0, 0.8, 0))
		await _pic(tree, "02_heads_up")
		var old_anchor: Vector3 = a.anchors[0]
		_tp(p, near.pos - wind * 14.0)
		var ran := false
		for i in 20:
			await _wait(tree, 0.1)
			if near.st == HuntGame.FLEE:
				ran = true
				break
		_view(near.pos + Vector3(7, 2.4, 5), near.pos + Vector3(0, 0.8, 0))
		await _wait(tree, 0.5)
		_view(near.pos + Vector3(7, 2.4, 5), near.pos + Vector3(0, 0.8, 0))
		await _pic(tree, "03_they_run")
		var moved := Vector2((a.anchors[0] as Vector3).x - old_anchor.x, (a.anchors[0] as Vector3).z - old_anchor.z).length()
		_ok(ran and moved > 20.0, "at 14 m they run and pick a new place %d m away (the test ground is only %d m across)" % [int(moved), int(a.r * 2.0)])
	# ---- 3. the rifle: a body hit takes two shots
	var t1: HuntGame.Beast = null
	var fired := false
	GunNet.inst.test_aim = 1
	if not with_friend:
		for b: HuntGame.Beast in a.beasts:
			if b.group == 1 and not HuntDefs.is_buck_model(b.model):
				t1 = b
		if t1 == null:
			t1 = a.beasts[a.beasts.size() - 1]
		await _settle(tree, t1)
		_tp(p, _broadside(p, t1, 46.0))
		await _wait(tree, 0.6)
		var hp0 := t1.hp
		fired = await _fire_at(tree, p, t1, false)
		_ok(fired and t1.alive and t1.hp == hp0 - 1 and t1.st == HuntGame.FLEE, "a body hit: the deer is hit and runs, it takes two (hp %d -> %d)" % [hp0, t1.hp])
		await _settle(tree, t1)
		_tp(p, _broadside(p, t1, 44.0))
		await _wait(tree, 0.6)
		var at1 := t1.pos
		fired = await _fire_at(tree, p, t1, false)
		_ok(fired and not t1.alive and HuntExt.carcasses.size() == 1, "the second body hit: it falls and stays where it fell")
		var c1: Dictionary = HuntExt.carcasses[0] if not HuntExt.carcasses.is_empty() else {}
		_ok(not c1.is_empty() and Vector3(float(c1.x), 0, float(c1.z)).distance_to(Vector3(at1.x, 0, at1.z)) < 1.0 and int(c1.st) == HuntDefs.WHOLE, "the carcass lies exactly there, whole")
		_ok(g.count("whitetail_meadows", "deer") == int(Defs.FULL_HERDS["whitetail_meadows"].deer) - 1 and (HuntExt.gone.get("whitetail_meadows", []) as Array).size() == 1, "the herd is one deer smaller for today")
		# 9.2: the carcass is a heavy thing: X drags it, X sets it down again somewhere else
		if not c1.is_empty():
			var cid1 := int(c1.id)
			var cp1 := Vector3(float(c1.x), float(c1.y), float(c1.z))
			_hold(1, "")
			_tp(p, cp1 + Vector3(1.2, 0, 0.3))
			_face(p, cp1)
			await _wait(tree, 0.6)
			if _headless():
				Game.request("hunt_lift", [cid1])
			else:
				_key("drop_item", true)
				await tree.process_frame
				_key("drop_item", false)
			await _wait(tree, 0.8)
			var lifted := HuntExt.held_kind(1) == "carcass_deer" and HuntExt.carcass(cid1).is_empty()
			_ok(lifted, "X with empty hands: I drag the carcass (%s)" % p.carrying)
			if lifted:
				_tp(p, cp1 + Vector3(5.0, 0, 2.0))
				await _wait(tree, 0.8)
				_view(p.global_position + Vector3(2.6, 1.9, 2.8), p.global_position + Vector3(0, 0.6, 0))
				await _pic(tree, "03b_drag_carcass")
				Game.request("drop_carry")
				await _wait(tree, 1.5)
				var back := false
				for r: Dictionary in HuntExt.carcasses:
					if String(r.sp) == "deer" and int(r.st) == HuntDefs.WHOLE and Vector2(float(r.x) - p.global_position.x, float(r.z) - p.global_position.z).length() < 3.5:
						back = true
				_ok(back and HuntExt.held_kind(1) == "", "X sets it down: it lies there as a carcass again, still whole (%d carcasses)" % HuntExt.carcasses.size())
			_hold(1, "g_scoped")
			await _wait(tree, 0.6)
	# ---- a careful shot (front third) takes one
	var t2: HuntGame.Beast = null
	for b: HuntGame.Beast in a.beasts:
		if b.alive and not HuntDefs.is_buck_model(b.model) and b != t1:
			t2 = b
			break
	await _settle(tree, t2)
	_tp(p, _broadside(p, t2, 42.0))
	await _wait(tree, 0.6)
	_face(p, t2.pos)
	if _cam:
		GunTest._shoulder_cam(_cam, p, t2.pos, 2.4, 1.9)
		GunNet.inst.test_aim = 1
		GunNet.inst.test_point = _body_point(t2, true)
		await _wait(tree, 0.8)
		GunTest._shoulder_cam(_cam, p, t2.pos, 2.4, 1.9)
		await _pic(tree, "04_careful_aim")
	_tp(p, _broadside(p, t2, 42.0))
	fired = await _fire_at(tree, p, t2, true)
	var want_n := 1 if with_friend else 2
	_ok(fired and not t2.alive and HuntExt.carcasses.size() == want_n, "a careful shot to the front third: one shot")
	GunNet.inst.test_aim = 0
	var c2: Dictionary = HuntExt.carcasses[HuntExt.carcasses.size() - 1] if HuntExt.carcasses.size() == want_n else {}
	if c2.is_empty():
		print("[hunt] FAIL: the carcass is not there, the butchering part cannot run")
		fails += 1
		return
	var key := "c:%d" % int(c2.id)
	var cpos := Vector3(float(c2.x), float(c2.y), float(c2.z))
	_hold(1, "")
	await _wait(tree, 0.6)
	# ---- 4. the carcass: gold lines, the knife
	_tp(p, cpos + Vector3(1.3, 0, 0.4))
	_face(p, cpos)
	_view(cpos + Vector3(2.6, 1.9, 2.4), cpos + Vector3(0, 0.3, 0))
	await _wait(tree, 0.8)
	await _pic(tree, "05_carcass_lines")
	var ok := await _cut(tree, p, key, 0, true)
	_ok(ok and int(HuntExt.carcass(int(c2.id)).m) == 1 and hc.stat_clean == 1, "the knife: hold E on a gold line, a steady hand makes a clean cut (1 of 3)")
	# let go half way: nothing is lost, the line stays open
	hc.test_line = 1
	hc.test_steady = 0
	await _press_e(tree, p)
	await _wait(tree, 0.5)
	_release_e()
	await _wait(tree, 0.4)
	hc.test_line = -1
	hc.test_steady = -1
	_ok(hc._cut.is_empty() and int(HuntExt.carcass(int(c2.id)).m) == 1, "letting go of E half way: the line simply stays open")
	# a save and a load keep the half-skinned carcass
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.full_state()))
	var ext: Dictionary = saved.get("ext", {})
	HuntExt.apply_state(ext.get("hunt", {}))
	hc.refresh()
	_ok(HuntExt.carcasses.size() == want_n and int(HuntExt.carcass(int(c2.id)).m) == 1 and hc._pieces.has(key), "save and load keep the carcass and the line already cut")
	_view(cpos + Vector3(2.2, 1.7, -2.0), cpos + Vector3(0, 0.3, 0))
	await _pic(tree, "06_one_line_done")
	var friend: Player = null
	if with_friend:
		for i in 2400:
			friend = _other(tree, p)
			if friend and friend.global_position.distance_to(cpos) < 6.0:
				break
			friend = null
			await _wait(tree, 0.1)
		_ok(friend != null, "the friend joined late and walked up to the carcass")
	# ---- two knives at once
	if friend:
		await _wait(tree, 1.0)
		_view(cpos + Vector3(0.3, 2.3, 3.3), cpos + Vector3(0, 0.4, 0))
		hc.test_line = 1
		hc.test_steady = 0
		_tp(p, cpos + Vector3(cos(float(c2.yaw)), 0, -sin(float(c2.yaw))) * 1.25)
		_face(p, cpos)
		await _wait(tree, 0.3)
		await _press_e(tree, p)
		var both := false
		for i in 30:
			await _wait(tree, 0.1)
			if not hc._others.is_empty() and not hc._cut.is_empty():
				if not both:
					await _pic(tree, "07_two_knives")
				both = true
			if hc._cut.is_empty():
				break
		_release_e()
		hc.test_line = -1
		hc.test_steady = -1
		_ok(both, "two players work on different lines of one carcass at once")
		for i in 60:
			if int(HuntExt.carcass(int(c2.id)).st) == HuntDefs.SKINNED:
				break
			await _wait(tree, 0.1)
	else:
		await _cut(tree, p, key, 1, false)
		await _cut(tree, p, key, 2, true)
	var row := HuntExt.carcass(int(c2.id))
	_ok(int(row.st) == HuntDefs.SKINNED and _left(cpos, "hide_deer", row) == 1, "skinned: a cloth-wrapped shape, the hide rolled up beside it")
	_view(cpos + Vector3(2.4, 1.8, 2.2), cpos + Vector3(0, 0.3, 0))
	await _wait(tree, 0.5)
	await _pic(tree, "08_skinned_wrapped")
	# ---- quarter: four lines (the friend takes two of them)
	await _cut(tree, p, key, 0, true)
	await _cut(tree, p, key, 1, true)
	if not friend:
		await _cut(tree, p, key, 2, true)
		await _cut(tree, p, key, 3, false)
	for i in 100:
		if HuntExt.carcass(int(c2.id)).is_empty() or int(HuntExt.carcass(int(c2.id)).get("st", 0)) == HuntDefs.PARTS:
			break
		await _wait(tree, 0.1)
	await _wait(tree, 0.3)
	row = HuntExt.carcass(int(c2.id))
	_ok(_left(cpos, "quarter_deer", row) == 4 and _left(cpos, "hide_deer", row) == 1, "quartered: four tied bundles and the hide lie there (%d, %d)" % [_left(cpos, "quarter_deer", row), _left(cpos, "hide_deer", row)])
	_tp(p, cpos + Vector3(1.5, 0, 0.6))
	_face(p, cpos)
	_view(cpos + Vector3(2.3, 1.8, 2.3), cpos + Vector3(0, 0.2, 0))
	await _wait(tree, 0.5)
	await _pic(tree, "09_quartered")
	# ---- carry a quarter to the butcher table, cut it into wrapped parcels
	var wallet0: int = Game.wallet
	var table: Dictionary = HuntTable.tables[0]
	var tspot := HuntTable.spot(0)
	var tpos: Vector3 = tspot[0]
	var tfront := tpos + HuntDefs.forward(float(tspot[1])) * 0.95
	var mine := 0
	for turn_i in 4:
		row = HuntExt.carcass(int(c2.id))
		if _left(cpos, "quarter_deer", row) <= 0:
			break
		if not await _take(tree, p, cpos, "quarter_deer"):
			continue
		if turn_i == 0:
			_ok(HuntExt.held_kind(1) == "quarter_deer", "E takes a quarter into the hands (%s)" % p.carrying)
			_view(p.global_position + Vector3(1.6, 1.5, 2.2), p.global_position + Vector3(0, 1.0, 0))
			await _wait(tree, 0.6)
			await _pic(tree, "10_carry_quarter")
		_tp(p, tfront)
		_face(p, tpos + Vector3(0, 0.9, 0))
		for i in 450:      # (the friend may be cutting on the one board: wait like a player would)
			if String(table.sp) == "":
				await _wait(tree, 0.3)
				await _press_on(tree, p, _table_it())
				await _wait(tree, 0.5)
				if HuntExt.held_kind(1) == "":
					break
			await _wait(tree, 0.2)
		if turn_i == 0:
			_ok(String(table.sp) == "deer" and p.carrying == "", "E lays the quarter on the cutting board")
			_table_view(tspot)
			await _wait(tree, 0.4)
			await _pic(tree, "11_quarter_on_table")
		var before := int(table.out)
		await _cut(tree, p, "t:0", 0, true)
		if turn_i == 0:
			_table_view(tspot)
			await _pic(tree, "12_first_parcel")
		await _cut(tree, p, "t:0", 1, false)
		mine += int(table.out) - before
	_ok(mine >= 2, "one line per cut: my quarters became %d wrapped parcels" % mine)
	for i in 300:
		row = HuntExt.carcass(int(c2.id))
		if int(table.out) >= 8 and String(table.sp) == "" and _left(cpos, "quarter_deer", row) == 0:
			break
		await _wait(tree, 0.1)
	_ok(int(table.out) == 8, "the table holds the deer's 8 wrapped cuts (%d)" % int(table.out))
	_tp(p, tfront)
	_face(p, tpos + Vector3(0, 0.9, 0))
	_table_view(tspot)
	await _wait(tree, 0.5)
	await _pic(tree, "13_eight_parcels")
	await _press_e(tree, p)
	_release_e()
	await _wait(tree, 0.7)
	_ok(_have(1, "meat_venison") == 8 and int(table.out) == 0, "E packs the 8 wrapped cuts for the trip (%s, backpack %s)" % [p.carrying, str(Game.backpack_items(1))])
	# ---- The Honest Cut's buying door
	var door := HuntTable.door()
	_tp(p, _door_stand(door, 0.4))
	_face(p, door + Vector3(0, 1.4, 0))
	_door_view(door)
	await _wait(tree, 0.6)
	p._update_interact_target()
	await _pic(tree, "14_buying_door")
	var w1: int = Game.wallet
	await _press_on(tree, p, _door_it(tree))
	await _wait(tree, 0.8)
	_ok(Game.wallet - w1 == 17600 and _have(1, "meat_venison") == 0, "the butcher pays $176 for the 8 venison cuts (+%s)" % Defs.money(Game.wallet - w1))
	if friend:
		for i in 250:
			if Game.wallet - wallet0 >= 17600 + 4000:
				break
			await _wait(tree, 0.1)
		_ok(Game.wallet - wallet0 == 21600, "with the friend's hide the deer brought $216 in all (+%s)" % Defs.money(Game.wallet - wallet0))
	# ---- 5. the wolves of the wild area
	await _wolves(tree, p, with_friend)


## Wait until an animal grazes again (after running), at most 25 s.
static func _settle(tree: SceneTree, b: HuntGame.Beast) -> void:
	for i in 250:
		if b == null or not b.alive or (b.st == HuntGame.GRAZE and b.speed < 0.3):
			break
		await _wait(tree, 0.1)
	await _wait(tree, 0.4)


## quick = the two-player run: what the headless solo run already proves alone is kept short.
static func _wolves(tree: SceneTree, p: Player, quick: bool = false) -> void:
	var g := HuntGame.inst
	var hc := HuntCarcass.inst
	var a := g.area_of("wolf_ridge")
	if a == null:
		_ok(false, "the wild area exists")
		return
	var wolves: Array = []
	for b: HuntGame.Beast in a.beasts:
		if b.sp == "wolf":
			wolves.append(b)
	_ok(wolves.size() == int(Defs.FULL_HERDS["wolf_ridge"].wolf) and HuntZones.is_wild("wolf_ridge"), "a pack of %d wolves lives in Wolf Ridge" % wolves.size())
	var c := a.c
	var out_dir := Vector3(Spots.at("gate").x - c.x, 0, Spots.at("gate").z - c.z).normalized()
	var reach := a.r + HuntZones.over(a.id)
	var far_max := 0.0
	# the sign and the edge posts
	var sg := HuntZones.sign_spot("wolf_ridge")
	_tp(p, (sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 4.0)
	_face(p, (sg[0] as Vector3) + Vector3(0, 1.5, 0))
	_view((sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 6.5 + Vector3(2.5, 2.0, 0), (sg[0] as Vector3) + Vector3(0, 1.4, 0))
	await _wait(tree, 2.5)
	await _pic(tree, "20_wild_area_sign")
	_ok(HuntExt.zone_at(p.global_position) == "", "at the sign you are still outside")
	# watch: within 60 m they stand and look
	_tp(p, c + out_dir * (a.r + 21.0))
	var watch := false
	for i in 40:
		await _wait(tree, 0.1)
		for b: HuntGame.Beast in wolves:
			if b.st == HuntGame.ALERT:
				watch = true
	_ok(watch, "within 60 m the wolves stand and watch")
	var w0: HuntGame.Beast = wolves[0]
	_view(w0.pos + (p.global_position - w0.pos).normalized() * 7.0 + Vector3(0, 1.6, 0), w0.pos + Vector3(0, 0.6, 0))
	await _wait(tree, 0.6)
	await _pic(tree, "21_wolves_watch")
	# follow: inside, they circle at 12 to 15 m for at least 8 s, then one lunges
	var inside := HuntZones.clamp_in("wolf_ridge", c + out_dir * a.r, 9.0)
	_tp(p, inside)
	var e0 := p.energy
	var t0 := Time.get_ticks_msec() / 1000.0
	var circled := false
	var lunge_at := -1.0
	var tumbled := false
	var pics := {}
	var ring_min := INF
	for i in 300:
		await _wait(tree, 0.1)
		var now := Time.get_ticks_msec() / 1000.0 - t0
		for b: HuntGame.Beast in wolves:
			far_max = maxf(far_max, HuntZones.edge_dist("wolf_ridge", b.pos))
			if b.st == HuntGame.CIRCLE:
				circled = true
				if now > 4.0:
					ring_min = minf(ring_min, b.pos.distance_to(p.global_position))
		if circled and now > 5.0 and not pics.has("circle"):
			pics["circle"] = true
			var nw := _nearest_pred(a, p.global_position)
			if nw:
				_frame_pair(p.global_position, nw.pos)
			await _pic(tree, "22_wolves_circle")
		if a.lunger != null and lunge_at < 0.0:
			lunge_at = now
		if a.lunger != null and not pics.has("lunge") and (a.lunger as HuntGame.Beast).pos.distance_to(p.global_position) < 4.5:
			pics["lunge"] = true
			var lp: Vector3 = (a.lunger as HuntGame.Beast).pos
			var sidev := (p.global_position - lp).normalized().cross(Vector3.UP)
			_view((lp + p.global_position) * 0.5 + sidev * 5.0 + Vector3(0, 1.5, 0), (lp + p.global_position) * 0.5 + Vector3(0, 0.7, 0))
			await _pic(tree, "23_wolf_lunges")
		if p.state == "ragdoll":
			tumbled = true
			break
	_ok(circled and ring_min > 8.0, "inside the area they follow and circle (never closer than %.0f m before the lunge)" % ring_min)
	_ok(tumbled and lunge_at >= HuntDefs.CIRCLE_SECS - 0.6, "after %.1f s of circling one wolf lunges and knocks you over" % lunge_at)
	if _cam and tumbled:
		_view(p.global_position + out_dir * 4.5 + Vector3(1.5, 1.8, 0), p.global_position + Vector3(0, 0.4, 0))
		await _wait(tree, 0.3)
		await _pic(tree, "24_knocked_over")
	await _wait(tree, 0.6)
	_ok(absf((e0 - p.energy) - HuntDefs.LUNGE_ENERGY) < 4.0, "the tumble costs about 15 energy (%.0f)" % (e0 - p.energy))
	# never two tumbles within six seconds
	var first := g.stat_tumbles
	var t1 := Time.get_ticks_msec() / 1000.0
	var gap := -1.0
	for i in (0 if quick else 260):
		await _wait(tree, 0.1)
		for b: HuntGame.Beast in wolves:
			far_max = maxf(far_max, HuntZones.edge_dist("wolf_ridge", b.pos))
		if g.stat_tumbles > first:
			gap = Time.get_ticks_msec() / 1000.0 - t1
			break
	if not quick:
		_ok(gap >= HuntDefs.TUMBLE_GAP - 0.7, "the next tumble came %.1f s later (never within 6 s)" % gap)
	for i in 50:
		if p.state == "walk":
			break
		await _wait(tree, 0.1)
	# the air horn: every wolf within 25 m runs
	_hold(1, "w_horn")
	await _wait(tree, 0.5)
	var cn := CombatExt.net(tree)
	var near_n := 0
	for b: HuntGame.Beast in wolves:
		if b.pos.distance_to(p.global_position) < HuntDefs.HORN_M:
			near_n += 1
	cn.try_punch()
	await _wait(tree, 0.5)
	var scared_n := 0
	for b: HuntGame.Beast in wolves:
		if b.st == HuntGame.SCARED:
			scared_n += 1
	_ok(near_n > 0 and scared_n >= near_n, "the air horn: the %d wolves within 25 m run (%d running)" % [near_n, scared_n])
	await _wait(tree, 1.6)
	var rw := _nearest_pred(a, p.global_position)
	if rw:
		_frame_pair(p.global_position, rw.pos)
	await _pic(tree, "25_horn_they_run")
	await _wait(tree, 3.0)
	var nearest := INF
	for b: HuntGame.Beast in wolves:
		far_max = maxf(far_max, HuntZones.edge_dist("wolf_ridge", b.pos))
		nearest = minf(nearest, b.pos.distance_to(p.global_position))
	_ok(nearest > 14.0, "five seconds later the nearest wolf is %.0f m away" % nearest)
	# peaceful wildlife: they watch and follow but never lunge
	Game.request("hunt_peace", [1])
	for b: HuntGame.Beast in wolves:
		b.scared_t = 0.0
	# (they ran from the horn and only watch from afar: walk up to the pack again)
	var pack_mid := Vector3.ZERO
	for b: HuntGame.Beast in wolves:
		pack_mid += b.pos / float(wolves.size())
	_tp(p, HuntZones.clamp_in("wolf_ridge", pack_mid + (c - pack_mid).normalized() * 16.0, 6.0))
	var before := g.stat_tumbles
	var followed := false
	for i in (90 if quick else 150):
		await _wait(tree, 0.1)
		for b: HuntGame.Beast in wolves:
			far_max = maxf(far_max, HuntZones.edge_dist("wolf_ridge", b.pos))
			if b.st == HuntGame.CIRCLE:
				followed = true
	_ok(HuntExt.peace and followed and g.stat_tumbles == before and a.lunger == null, "Peaceful wildlife: %d s inside, they follow but never lunge" % (9 if quick else 15))
	# a lantern: they do not come within 10 m of its light
	HuntExt.lantern_spots = [p.global_position]
	await _wait(tree, 0.6)
	Game.request("hunt_peace", [0])
	var close := INF
	var before2 := g.stat_tumbles
	for i in (80 if quick else 130):
		await _wait(tree, 0.1)
		if i > 20:
			for b: HuntGame.Beast in wolves:
				close = minf(close, b.pos.distance_to(p.global_position))
	_ok(close >= HuntDefs.LIGHT_M - 0.5 and g.stat_tumbles == before2, "by a lit lantern: %d s, no wolf closer than %.1f m, no lunge" % [6 if quick else 11, close])
	HuntExt.lantern_spots = []
	# a quarter left on the ground: after 20 s a wolf trots to it and runs off with it
	if not quick:
		Game.request("hunt_peace", [1])
		var qat := HuntZones.clamp_in("wolf_ridge", p.global_position + out_dir * -6.0, 6.0)
		var qid := ItemsExt.spawn("quarter_deer", 1, _ground(qat))
		var b0 := g.stat_baits
		var took := false
		for i in 300:
			await _wait(tree, 0.1)
			if g.stat_baits > b0:
				took = true
				break
		_ok(qid > 0 and took and ItemsExt.row_of(qid).is_empty(), "a quarter left on the ground: a wolf comes for it after 20 s and runs off with it")
		Game.request("hunt_peace", [0])
	# shooting: a hit makes it yelp and back off; three body hits and it falls
	# (peaceful for these seconds, so no lunge knocks the rifle out of the check's hands)
	Game.request("hunt_peace", [1])
	_hold(1, "g_scoped")
	await _wait(tree, 0.8)
	var tw: HuntGame.Beast = wolves[0]
	for b: HuntGame.Beast in wolves:
		if b.pos.distance_to(p.global_position) < tw.pos.distance_to(p.global_position):
			tw = b
	var hp0 := tw.hp
	_tp(p, _broadside(p, tw, 13.0))
	await _wait(tree, 0.15)
	var fired := false
	for k in 3:      # (a wolf on the move: a shot can miss, like a player's)
		fired = await _fire_at(tree, p, tw, false)
		if tw.hp < hp0:
			break
		_tp(p, _broadside(p, tw, 13.0))
		await _wait(tree, 0.2)
	_ok(fired and tw.hp < hp0 and tw.st == HuntGame.SCARED and tw.scared_t > HuntDefs.HIT_SECS - 3.0, "a hit: the wolf yelps and backs off for 20 s (hp %d -> %d)" % [hp0, tw.hp])
	var others_ran := 0
	for b: HuntGame.Beast in wolves:
		if b != tw and b.st == HuntGame.SCARED:
			others_ran += 1
	var dists: Array = []
	for b: HuntGame.Beast in wolves:
		dists.append("%d m, mood %d" % [int(b.pos.distance_to(p.global_position)), b.st])
	print("[hunt] the shot itself sent %d other wolves within 30 m running (wolves now: %s)" % [others_ran, ", ".join(dists)])
	for k in 4:
		await _wait(tree, 1.6)
		if tw.alive:
			# walk up for a clear line, like a hunter would (it has run off behind the rise)
			_tp(p, _broadside(p, tw, 15.0))
			await _wait(tree, 0.15)
			var hp1 := tw.hp
			var f2 := await _fire_at(tree, p, tw, false)
			print("[hunt] follow-up shot %d: fired %s from %.0f m, hp %d -> %d" % [k + 2, f2, p.global_position.distance_to(tw.pos), hp1, tw.hp])
	_ok(not tw.alive and g.count("wolf_ridge", "wolf") == wolves.size() - 1, "three body hits: the wolf falls, the pack is one smaller today")
	var wrow: Dictionary = {}
	for r: Dictionary in HuntExt.carcasses:
		if String(r.sp) == "wolf":
			wrow = r
	_ok(not wrow.is_empty(), "its body stays where it fell")
	_ok(far_max <= HuntZones.over("wolf_ridge") + 1.5, "no wolf ever went further than %.0f m past the edge (most: %.1f m)" % [HuntZones.over("wolf_ridge"), far_max])
	GunNet.inst.test_aim = 0
	if wrow.is_empty():
		return
	# skin it for the pelt (the horn first, so the pack keeps away)
	_hold(1, "w_horn")
	var wpos := Vector3(float(wrow.x), float(wrow.y), float(wrow.z))
	_tp(p, wpos + Vector3(1.3, 0, 0.3))
	await _wait(tree, 0.6)
	cn.try_punch()
	Game.request("hunt_peace", [1])
	_hold(1, "")
	await _wait(tree, 0.6)
	var wkey := "c:%d" % int(wrow.id)
	_view(wpos + Vector3(2.3, 1.7, 2.1), wpos + Vector3(0, 0.3, 0))
	await _wait(tree, 0.4)
	await _pic(tree, "26_wolf_carcass")
	for li in 3:
		await _cut(tree, p, wkey, li, true)
	var wid := int(wrow.id)
	await _wait(tree, 0.3)
	wrow = HuntExt.carcass(wid)
	_ok(_left(wpos, "pelt_wolf", wrow) == 1 and _left(wpos, "quarter_wolf", wrow) == 0 and (wrow.is_empty() or int(wrow.st) == HuntDefs.PARTS), "skinned with three lines: a rolled pelt, no meat, nothing to quarter")
	_view(wpos + Vector3(1.8, 1.4, 1.7), wpos + Vector3(0, 0.2, 0))
	await _wait(tree, 0.4)
	await _pic(tree, "27_wolf_pelt")
	var took_pelt := await _take(tree, p, wpos, "pelt_wolf")
	_ok(took_pelt and HuntExt.carcass(wid).is_empty() and _left(wpos, "pelt_wolf") == 0, "E takes the pelt; nothing is left at the place (%s)" % p.carrying)
	var door := HuntTable.door()
	_tp(p, _door_stand(door, 0.4))
	_face(p, door + Vector3(0, 1.4, 0))
	await _wait(tree, 0.6)
	var w1: int = Game.wallet
	await _press_on(tree, p, _door_it(tree))
	await _wait(tree, 0.8)
	_ok(Game.wallet - w1 == 7000, "the wolf pelt sells for $70 (+%s)" % Defs.money(Game.wallet - w1))
	Game.request("hunt_peace", [0])
	# a new hunting day at 05:00: herds and packs are whole again
	Game.day += 1
	Game.minutes = 5.5 * 60.0
	await _wait(tree, 1.5)
	_ok(g.count("wolf_ridge", "wolf") == wolves.size() and g.count("whitetail_meadows", "deer") == int(Defs.FULL_HERDS["whitetail_meadows"].deer) and HuntExt.gone.is_empty(), "the next morning at 05:00 the pack and the herd are whole again")


# ======================================================================== the friend (joins late)
static func _friend(tree: SceneTree, p: Player) -> void:
	var g := HuntGame.inst
	var hc := HuntCarcass.inst
	var me := Net.my_id()
	var host: Player = null
	for i in 600:
		host = _other(tree, p)
		if host:
			break
		await _wait(tree, 0.1)
	if host == null:
		_ok(false, "the host is there")
		return
	# the late joiner's world: the carcasses of the host's hunt, one of them with a line already cut
	var row: Dictionary = {}
	for i in 3000:
		for r: Dictionary in HuntExt.carcasses:
			if int(r.st) == HuntDefs.WHOLE and int(r.m) != 0:
				row = r
		if not row.is_empty():
			break
		await _wait(tree, 0.1)
	_ok(not row.is_empty(), "late joiner: sees the half-skinned carcass (lines done: %d)" % int(row.get("m", 0)))
	if row.is_empty():
		return
	var cn0 := HuntExt.carcasses.size()
	_ok(cn0 >= 1 and (HuntExt.gone.get("whitetail_meadows", []) as Array).size() == cn0 and g.count("whitetail_meadows", "deer") == int(Defs.FULL_HERDS["whitetail_meadows"].deer) - cn0, "late joiner: %d carcass(es) lie there, and the herd is that much smaller" % cn0)
	var id := int(row.id)
	var key := "c:%d" % id
	var cpos := Vector3(float(row.x), float(row.y), float(row.z))
	var wallet0: int = Game.wallet
	var left := -Vector3(cos(float(row.yaw)), 0, -sin(float(row.yaw)))
	_tp(p, cpos + left * 1.25)
	_face(p, cpos)
	_view(cpos - left * 2.3 + HuntDefs.forward(float(row.yaw)) * 1.2 + Vector3(0, 1.7, 0), cpos + Vector3(0, 0.3, 0))
	await _wait(tree, 1.2)
	_ok(hc._pieces.has(key) and hc.open_lines(hc._pieces[key]).size() == 2, "late joiner: the carcass shows two gold lines and one seam")
	await _pic(tree, "01_late_join_carcass")
	# my line while the host works on another one
	for i in 80:
		if not hc._others.is_empty():
			break
		await _wait(tree, 0.1)
	_ok(not hc._others.is_empty(), "I see the host's knife on its line")
	var ok := await _cut(tree, p, key, 2, false, -1.0)
	for i in 50:
		if int(HuntExt.carcass(id).get("st", 0)) == HuntDefs.SKINNED:
			break
		await _wait(tree, 0.1)
	_ok(ok and int(HuntExt.carcass(id).get("st", 0)) == HuntDefs.SKINNED, "my line counted: the carcass is skinned for both of us")
	await _pic(tree, "02_skinned")
	await _cut(tree, p, key, 2, true, -1.0)
	await _cut(tree, p, key, 3, true, -1.0)
	for i in 100:
		if HuntExt.carcass(id).is_empty() or int(HuntExt.carcass(id).get("st", 0)) == HuntDefs.PARTS:
			break
		await _wait(tree, 0.1)
	await _wait(tree, 0.4)
	_ok(_left(cpos, "quarter_deer", HuntExt.carcass(id)) >= 3, "quartered together (my two lines of four): %d quarters lie there" % _left(cpos, "quarter_deer", HuntExt.carcass(id)))
	# quarters to the table, one at a time on the board
	var table: Dictionary = HuntTable.tables[0]
	var tspot := HuntTable.spot(0)
	var tpos: Vector3 = tspot[0]
	var tfront := tpos + HuntDefs.forward(float(tspot[1])) * 0.95 + Vector3(0.5, 0, 0)
	var mine := 0
	for turn_i in 4:
		await _wait(tree, 0.8 if turn_i == 0 else 0.1)
		row = HuntExt.carcass(id)
		if _left(cpos, "quarter_deer", row) <= 0:
			break
		if not await _take(tree, p, cpos, "quarter_deer"):
			continue
		_tp(p, tfront)
		_face(p, tpos + Vector3(0, 0.9, 0))
		for i in 200:
			table = HuntTable.tables[0]
			if String(table.sp) == "":
				await _wait(tree, 0.3)
				await _press_on(tree, p, _table_it())
				await _wait(tree, 0.6)
				if HuntExt.held_kind(me) == "":
					break
			await _wait(tree, 0.2)
		table = HuntTable.tables[0]
		var before := int(table.out)
		await _cut(tree, p, "t:0", 0, true)
		await _cut(tree, p, "t:0", 1, true)
		table = HuntTable.tables[0]
		mine += int(table.out) - before
		if turn_i == 0:
			_table_view(tspot)
			await _pic(tree, "03_my_parcels")
	_ok(mine >= 2, "my quarters became wrapped parcels on the shared table (%d by my knife)" % mine)
	# the hide: mine to carry to the buying door
	var got := false
	for i in 120:
		row = HuntExt.carcass(id)
		if _left(cpos, "hide_deer", row) == 0:
			break
		if _left(cpos, "quarter_deer", row) == 0 and _left(cpos, "hide_deer", row) == 1:
			if await _take(tree, p, cpos, "hide_deer"):
				got = true
				break
		await _wait(tree, 0.2)
	_ok(got and HuntExt.held_kind(me) == "hide_deer", "I carry the rolled hide (%s)" % p.carrying)
	_view(p.global_position + Vector3(1.5, 1.5, 2.0), p.global_position + Vector3(0, 1.0, 0))
	await _wait(tree, 0.5)
	await _pic(tree, "04_carry_hide")
	var door := HuntTable.door()
	_tp(p, _door_stand(door, -0.6))
	_face(p, door + Vector3(0, 1.4, 0))
	await _wait(tree, 0.6)
	var w1: int = Game.wallet
	await _press_on(tree, p, _door_it(tree))
	var paid := false
	for i in 40:
		await _wait(tree, 0.1)
		if Game.wallet - w1 >= 4000:
			paid = true
			break
	_ok(paid and HuntExt.held_kind(me) == "", "the buying door pays $40 for the hide into the shared wallet")
	# the wolves, seen from a friend's PC (standing outside the area, by its sign)
	var a := g.area_of("wolf_ridge")
	var sg := HuntZones.sign_spot("wolf_ridge")
	_tp(p, (sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 9.0)
	_view((sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 11.0 + Vector3(0, 3.0, 0), a.c)
	var saw_circle := false
	var saw_lunge := false
	var saw_scared := false
	var saw_down := false
	var me_down := false
	var wolf_row := false
	var wolf_at := Vector3.INF
	var pelt := false
	var moved := 0.0
	var last: Dictionary = {}
	var pics := {}
	for i in 2400:
		await _wait(tree, 0.1)
		for b: HuntGame.Beast in a.beasts:
			if b.sp != "wolf" or not b.alive:
				continue
			if last.has(b.ai):
				moved += (last[b.ai] as Vector3).distance_to(b.to_pos)
			last[b.ai] = b.to_pos
			if b.st == HuntGame.CIRCLE:
				saw_circle = true
			if b.st == HuntGame.LUNGE:
				saw_lunge = true
			if b.st == HuntGame.SCARED:
				saw_scared = true
		if is_instance_valid(host) and host.state == "ragdoll":
			saw_down = true
		if not is_instance_valid(p):
			break      # (the host has quit: this PC went back to the menu)
		if p.state == "ragdoll":
			me_down = true
		if saw_circle and not pics.has("c") and is_instance_valid(host):
			pics["c"] = true
			var nw := _nearest_pred(a, host.global_position)
			if nw:
				_frame_pair(host.global_position, nw.pos)
			await _wait(tree, 1.0)
			await _pic(tree, "05_wolves_circle_host")
		if saw_lunge and not pics.has("l") and is_instance_valid(host):
			pics["l"] = true
			var lw := _nearest_pred(a, host.global_position)
			if lw:
				_frame_pair(host.global_position, lw.pos)
			await _pic(tree, "05b_wolf_lunges_host")
		for r: Dictionary in HuntExt.carcasses:
			if String(r.sp) == "wolf":
				wolf_row = true
				wolf_at = Vector3(float(r.x), float(r.y), float(r.z))
				if int(r.st) == HuntDefs.PARTS:
					pelt = true
		if wolf_row and wolf_at != Vector3.INF and ItemsExt.count_near(wolf_at, "pelt_wolf", 4.0) > 0:
			pelt = true
		if wolf_row and not pics.has("w"):
			pics["w"] = true
			for r: Dictionary in HuntExt.carcasses:
				if String(r.sp) == "wolf":
					var wp := Vector3(float(r.x), float(r.y), float(r.z))
					_view(wp + Vector3(2.5, 1.8, 2.3), wp + Vector3(0, 0.3, 0))
			await _wait(tree, 0.4)
			await _pic(tree, "06_wolf_fell")
		if pelt and wolf_row:
			var still := false
			for r: Dictionary in HuntExt.carcasses:
				if String(r.sp) == "wolf":
					still = true
			if not still:
				break
	_ok(moved > 30.0 and saw_circle, "a friend's PC: the wolves move smoothly and circle the host (%.0f m of travel seen)" % moved)
	_ok(saw_lunge and saw_down, "a friend's PC: saw the lunge and the host knocked over")
	_ok(saw_scared, "a friend's PC: saw them run from the horn")
	_ok(wolf_row and pelt, "a friend's PC: the shot wolf's body stayed and was skinned for its pelt")
	_ok(not me_down and HuntExt.zone_at(p.global_position) == "", "standing outside the area, at its sign, I was never touched")


# ======================================================================== the new map
## `--newmap --shot ext_hunt_map`: every area of the plan has its animals; after standing among them for a
## while, none stands in a house lot or off the ground, game stays inside its area, wolves live only on Wolf
## Ridge and wild dogs only in Hollowbrook. A picture of each area.
static func _mapcheck(tree: SceneTree, p: Player) -> void:
	var g := HuntGame.inst
	Game.minutes = 11.0 * 60.0
	_ok(MapPlan.on(), "the new map is on")
	Game.request("hunt_peace", [1])      # (looking, not being knocked over)
	for id: String in ["whitetail_meadows", "bear_woods", "wolf_ridge", "hollowbrook"]:
		var a := g.area_of(id)
		_ok(a != null, "%s has its animals" % id)
		if a == null:
			continue
		var stand := HuntZones.free_near(id, a.c + Vector3(14.0, 0.0, 10.0), 60.0, false)
		_tp(p, stand)
		_follow(p)
		await _wait(tree, 9.0)       # (awake: they graze, notice, run, circle)
		var n := 0
		var in_lot := 0
		var off_ground := 0
		var out := 0
		var kinds := {}
		for b: HuntGame.Beast in a.beasts:
			if not b.alive:
				continue
			n += 1
			kinds[b.sp] = int(kinds.get(b.sp, 0)) + 1
			if not MapPlan.lot_at(b.pos.x, b.pos.z).is_empty():
				in_lot += 1
			if absf(b.pos.y - MapPlan.height(b.pos.x, b.pos.z)) > 0.35:
				off_ground += 1
			if not HuntDefs.is_predator(b.sp) and MapPlan.wild_at(b.pos.x, b.pos.z) != id:
				out += 1
		_ok(n > 0 and in_lot == 0 and off_ground == 0 and out == 0, "%s: %d animals %s - in a house lot %d, off the ground %d, game outside the area %d" % [id, n, str(kinds), in_lot, off_ground, out])
		var nb := _nearest_any(a, p.global_position)
		if nb:
			_frame_pair(p.global_position, nb.pos)
			await _wait(tree, 1.2)
			_area_note(g, id)
			await _pic(tree, "%s" % id)
	var on_road := 0
	for row: Array in HuntZones.signs_built:
		var sp: Vector2 = row[1]
		if MapPlan.road_dist(sp.x, sp.y) < 1.5:
			on_road += 1
			print("[hunt] (test) the sign of %s at %s is %.1f m from the road" % [row[0], str(sp), MapPlan.road_dist(sp.x, sp.y)])
	_ok(not HuntZones.signs_built.is_empty() and on_road == 0, "%d area signs, none on or within 1.5 m of a road" % HuntZones.signs_built.size())
	var wrong := 0
	for a: HuntGame.Area in g.areas:
		for b: HuntGame.Beast in a.beasts:
			if (b.sp == "wolf" and a.id != "wolf_ridge") or (b.sp == "dog" and a.id != "hollowbrook"):
				wrong += 1
	_ok(wrong == 0, "wolves only on Wolf Ridge, wild dogs only in Hollowbrook")
	Game.request("hunt_peace", [0])


static func _nearest_any(a: HuntGame.Area, at: Vector3) -> HuntGame.Beast:
	var best: HuntGame.Beast = null
	for b: HuntGame.Beast in a.beasts:
		if b.alive and (best == null or b.pos.distance_to(at) < best.pos.distance_to(at)):
			best = b
	return best


# ======================================================================== hare, boar, wild dogs
## `--shot ext_hunt_wild` (yard): a hare (one shot, skinned for a pelt and a dressed hare), a boar (it runs at
## the shooter once: a tumble, no harm) and the wild dogs of the test Hollowbrook (circle, lunge, the horn).
## Boar and hare only when the art seat's models are in the build.
## The picture camera just behind the player, as the game's own camera would be.
static func _follow(p: Player) -> void:
	_view(p.global_position + Vector3(3.5, 2.6, 3.5), p.global_position + Vector3(0, 1.0, 0))


## (tests) what this PC shows of an area: seen, awake, bodies built, the camera's distance to its middle.
static func _area_note(g: HuntGame, id: String) -> void:
	var a := g.area_of(id)
	if a == null:
		return
	var built := 0
	var shown := 0
	for b: HuntGame.Beast in a.beasts:
		if b.node:
			built += 1
			if b.node.visible:
				shown += 1
	var cp := _cam.global_position if _cam else Vector3.INF
	print("[hunt] (test) %s: seen %s, awake %s, %d of %d bodies built, %d shown, camera %.0f m from its middle (r %.0f)" % [id, a.seen, a.awake, built, a.beasts.size(), shown, Vector2(cp.x - a.c.x, cp.z - a.c.z).length() if cp.is_finite() else -1.0, a.r])


static func _wild(tree: SceneTree, p: Player) -> void:
	var g := HuntGame.inst
	Game.minutes = 10.0 * 60.0
	Game.inventory["g_scoped"] = 1
	Game.inventory["am_rifle"] = 80
	Game.inventory["w_horn"] = 1
	Game._mark("econ")
	GunNet.inst.test_aim = 1
	# ---- the hare
	if HuntDefs.has_body("hare"):
		var a := g.area_of("whitetail_meadows")
		var hare: HuntGame.Beast = null
		for b: HuntGame.Beast in a.beasts:
			if b.sp == "hare" and b.alive:
				hare = b
				break
		_ok(hare != null, "hares live in Whitetail Meadows")
		if hare:
			_hold(1, "g_scoped")
			_tp(p, hare.pos + HuntDefs.wind_to(Game.day, Game.hour()) * 50.0)
			_follow(p)      # (this PC builds the animals near its camera: keep it with the player)
			await _wait(tree, 2.0)
			await _settle(tree, hare)
			var n0 := HuntExt.carcasses.size()
			for k in 3:      # (a hare that has seen you runs: wait until it sits again, like a hunter)
				await _settle(tree, hare)
				_tp(p, _broadside(p, hare, 20.0))
				_follow(p)
				await _wait(tree, 0.4)
				print("[hunt] (test) the hare: %.1f m away, mood %d, built %s" % [hare.pos.distance_to(p.global_position), hare.st, hare.node != null])
				await _fire_at(tree, p, hare, false)
				if not hare.alive:
					break
			_ok(not hare.alive and HuntExt.carcasses.size() == n0 + 1, "one hit takes a hare")
			if HuntExt.carcasses.size() == n0 + 1:
				var row: Dictionary = HuntExt.carcasses[HuntExt.carcasses.size() - 1]
				var hpos := Vector3(float(row.x), float(row.y), float(row.z))
				_hold(1, "")
				await _wait(tree, 0.5)
				_view(hpos + Vector3(1.4, 1.1, 1.3), hpos + Vector3(0, 0.15, 0))
				await _wait(tree, 0.5)
				_area_note(g, "whitetail_meadows")
				await _pic(tree, "01_hare_carcass")
				for li in 3:
					await _cut(tree, p, "c:%d" % int(row.id), li, true)
				await _wait(tree, 0.4)
				_ok(_left(hpos, "pelt_hare") == 1 and _left(hpos, "dressed_hare") == 1, "skinned: a hare pelt and a dressed hare")
				_view(hpos + Vector3(1.3, 1.0, 1.2), hpos + Vector3(0, 0.1, 0))
				await _pic(tree, "02_hare_pelt_and_dressed")
	else:
		print("[hunt] (no hare model in this build: the hare part is skipped)")
	# ---- the boar
	if HuntDefs.has_body("boar"):
		var a2 := g.area_of("bear_woods")
		var boar: HuntGame.Beast = null
		if a2:
			for b: HuntGame.Beast in a2.beasts:
				if b.sp == "boar" and b.alive:
					boar = b
					break
		_ok(boar != null, "boar live in Bear Woods")
		if boar:
			_hold(1, "g_scoped")
			_tp(p, boar.pos + HuntDefs.wind_to(Game.day, Game.hour()) * 50.0)
			_follow(p)      # (this PC builds the animals near its camera: keep it with the player)
			await _wait(tree, 2.0)
			await _settle(tree, boar)
			_tp(p, _broadside(p, boar, 20.0))
			_follow(p)      # (this PC builds the animals near its camera: keep it with the player)
			await _wait(tree, 0.6)
			_frame_pair(p.global_position, boar.pos)
			await _wait(tree, 1.2)
			_area_note(g, "bear_woods")
			await _pic(tree, "03a_boar")
			var t0 := g.stat_tumbles
			await _fire_at(tree, p, boar, false)
			var charged := false
			var pics := false
			for i in 80:
				await _wait(tree, 0.1)
				for bb: HuntGame.Beast in a2.beasts:
					if bb.sp == "boar" and bb.st == HuntGame.LUNGE:
						charged = true      # (the shot may hit the boar beside the one aimed at)
						if not pics and bb.pos.distance_to(p.global_position) < 7.0:
							pics = true
							_frame_pair(p.global_position, bb.pos)
							_area_note(g, "bear_woods")
							await _pic(tree, "03_boar_charges")
				if g.stat_tumbles > t0:
					break
			_ok(charged and g.stat_tumbles > t0, "a hit boar runs at the shooter once: a tumble, no harm")
			for i in 30:
				if p.state == "walk":
					break
				await _wait(tree, 0.1)
	else:
		print("[hunt] (no boar model in this build: the boar part is skipped)")
	# ---- the wild dogs
	var a3 := g.area_of("hollowbrook")
	_ok(a3 != null, "the test Hollowbrook has its wild dogs")
	if a3 == null:
		return
	var dogs: Array = []
	for b: HuntGame.Beast in a3.beasts:
		if b.sp == "dog":
			dogs.append(b)
	_ok(dogs.size() == 3, "one pack of three wild dogs (%d)" % dogs.size())
	_hold(1, "")
	var c := a3.c
	var out_dir := Vector3(Spots.at("gate").x - c.x, 0, Spots.at("gate").z - c.z).normalized()
	_tp(p, HuntZones.clamp_in("hollowbrook", c + out_dir * a3.r, 8.0))
	_follow(p)      # (this PC builds the animals near its camera: keep it with the player)
	var e0 := p.energy
	var circled := false
	var tumbled := false
	var shot_c := false
	for i in 300:
		await _wait(tree, 0.1)
		for b: HuntGame.Beast in dogs:
			if b.st == HuntGame.CIRCLE:
				circled = true
		if circled and not shot_c and i > 40:
			shot_c = true
			var nd := _nearest_pred(a3, p.global_position)
			if nd:
				_frame_pair(p.global_position, nd.pos)
				_area_note(g, "hollowbrook")
				await _pic(tree, "04_wild_dogs_circle")
		if p.state == "ragdoll":
			tumbled = true
			break
	_ok(circled and tumbled and e0 > p.energy, "the wild dogs circle, then one lunges and knocks you over")
	for i in 50:
		if p.state == "walk":
			break
		await _wait(tree, 0.1)
	_hold(1, "w_horn")
	await _wait(tree, 0.5)
	CombatExt.net(tree).try_punch()
	await _wait(tree, 0.6)
	var ran := 0
	for b: HuntGame.Beast in dogs:
		if b.st == HuntGame.SCARED:
			ran += 1
	_ok(ran >= 1, "the air horn sends the dogs running (%d)" % ran)
	GunNet.inst.test_aim = 0


# ======================================================================== the butcher post (farm animals)
## `--shot ext_hunt_farm` on a host: a grown pig is led to the butcher post (the farm seat's rope is stood in
## for by marking the animal's row the way that seat will), E is held for two seconds, the pig lies on the
## straw, is skinned, quartered and cut: 16 pork cuts, twice a deer. A keeper is refused.
static func _farm(tree: SceneTree, p: Player) -> void:
	var hc := HuntCarcass.inst
	Game.minutes = 10.0 * 60.0
	var post := HuntTable.post()
	if post.is_empty():
		_ok(false, "the butcher post has a place")
		return
	var ppos: Vector3 = post[0]
	var stand := ppos + HuntDefs.forward(float(post[1])) * 1.9
	var keeper: Dictionary = Game._add_animal("pig")
	keeper["keeps"] = true
	keeper["grown"] = true
	keeper["name"] = "Truffle"
	keeper["at"] = "lead:1"
	Game._mark("animals")
	_tp(p, stand)
	_face(p, ppos + Vector3(0, 0.5, 0))
	_view(stand + HuntDefs.forward(float(post[1])) * 3.2 + Vector3(2.6, 2.2, 0.5), ppos + Vector3(0, 0.5, 0))
	await _wait(tree, 1.5)
	await _pic(tree, "01_butcher_post")
	var n0: int = Game.animals.size()
	await _step_to(tree, p, tree.root.find_child("ButcherPostUse", true, false))      # (the farm seat's own pig may stand nearer)
	await _press_e(tree, p)
	await _wait(tree, 2.6)
	_release_e()
	_ok(Game.animals.size() == n0 and HuntExt.carcasses.is_empty(), "a keeper (the heart on its card) is refused at the butcher post")
	keeper.erase("at")
	var piglet: Dictionary = Game._add_animal("pig")
	piglet["at"] = "lead:1"
	Game._mark("animals")
	await _wait(tree, 0.4)
	p._update_interact_target()
	n0 = Game.animals.size()
	await _step_to(tree, p, tree.root.find_child("ButcherPostUse", true, false))      # (the farm seat's own pig may stand nearer)
	await _press_e(tree, p)
	await _wait(tree, 2.6)
	_release_e()
	_ok(Game.animals.size() == n0 and HuntExt.carcasses.is_empty(), "a pig that is not grown yet is refused (no buying piglets for the table)")
	piglet.erase("at")
	var pig: Dictionary = Game._add_animal("pig")
	pig["grown"] = true
	pig["at"] = "lead:1"
	Game._mark("animals")
	n0 = Game.animals.size()
	await _wait(tree, 0.4)
	p._update_interact_target()
	await _step_to(tree, p, tree.root.find_child("ButcherPostUse", true, false))      # (the farm seat's own pig may stand nearer)
	await _press_e(tree, p)
	await _wait(tree, 1.0)
	_ok(Game.animals.size() == n0 and HuntExt.carcasses.is_empty(), "one second of E is not enough: nothing happens by mistake")
	await _wait(tree, 1.6)
	_release_e()
	await _wait(tree, 0.8)
	_ok(Game.animals.size() == n0 - 1 and HuntExt.carcasses.size() == 1 and String(HuntExt.carcasses[0].sp) == "pig", "two seconds of E: the pig lies still on the straw as a carcass")
	if HuntExt.carcasses.is_empty():
		return
	var id := int(HuntExt.carcasses[0].id)
	var key := "c:%d" % id
	var fpos := Vector3(float(HuntExt.carcasses[0].x), float(HuntExt.carcasses[0].y), float(HuntExt.carcasses[0].z))
	await _wait(tree, 0.6)
	_post_view(post)
	await _wait(tree, 0.4)
	await _pic(tree, "02_pig_on_the_straw")
	for li in 3:
		await _cut(tree, p, key, li, true, -1.0)
	_ok(int(HuntExt.carcass(id).get("st", 0)) == HuntDefs.SKINNED, "skinned with three lines, like game")
	_post_view(post)
	await _wait(tree, 0.3)
	await _pic(tree, "03_pig_wrapped")
	for li in 4:
		await _cut(tree, p, key, li, true, -1.0)
	await _wait(tree, 0.4)
	_ok(_left(fpos, "quarter_pig", HuntExt.carcass(id)) == 4, "quartered with four lines (%d quarters)" % _left(fpos, "quarter_pig", HuntExt.carcass(id)))
	var tspot := HuntTable.spot(0)
	var tpos: Vector3 = tspot[0]
	var tfront := tpos + HuntDefs.forward(float(tspot[1])) * 0.95
	var cpos := fpos
	for turn_i in 4:
		if not await _take(tree, p, cpos, "quarter_pig"):
			continue
		_tp(p, tfront)
		_face(p, tpos + Vector3(0, 0.9, 0))
		await _wait(tree, 0.35)
		await _press_on(tree, p, _table_it())
		await _wait(tree, 0.5)
		for li in 4:
			await _cut(tree, p, "t:0", li, li % 2 == 0)
		if turn_i == 1:
			_table_view(tspot)
			await _pic(tree, "04_pork_on_the_table")
	var table: Dictionary = HuntTable.tables[0]
	_ok(int(table.out) == 16 and String(table.meat) == "meat_pork", "the pig gives 16 pork cuts, twice a deer's 8 (%d)" % int(table.out))
	_table_view(tspot)
	await _pic(tree, "05_sixteen_parcels")
	var w0: int = Game.wallet
	var door := HuntTable.door()
	for trip in 2:
		_tp(p, tfront)
		_face(p, tpos + Vector3(0, 0.9, 0))
		await _wait(tree, 0.5)
		var out0 := int(HuntTable.tables[0].out)
		var ok_t := await _press_on(tree, p, _table_it())
		await _wait(tree, 0.7)
		print("[hunt] (test) pack trip %d: target ok %s, state %s, carrying '%s', table %d -> %d, backpack %s" % [trip, ok_t, p.state, p.carrying, out0, int(HuntTable.tables[0].out), str(Game.backpack_items(1))])
		_tp(p, _door_stand(door, 0.4))
		_face(p, door + Vector3(0, 1.4, 0))
		await _wait(tree, 0.5)
		await _press_on(tree, p, _door_it(tree))
		await _wait(tree, 0.8)
	_ok(Game.wallet - w0 == 16 * 2400, "two crates (12 and 4 cuts) sell for $384 (+%s)" % Defs.money(Game.wallet - w0))
	_ok(hc.stat_lines == 3 + 4 + 16, "23 knife lines in all for one pig (%d)" % hc.stat_lines)


# ======================================================================== pictures alone (looks, no checks)
static func _look(tree: SceneTree, p: Player) -> void:
	Game.minutes = 10.0 * 60.0
	var g := HuntGame.inst
	var a := g.area_of("whitetail_meadows")
	var sg := HuntZones.sign_spot("whitetail_meadows")
	_tp(p, (sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 5.0)
	_face(p, (sg[0] as Vector3) + Vector3(0, 1.5, 0))
	_view((sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 7.0 + Vector3(2.0, 2.0, 0), (sg[0] as Vector3) + Vector3(0, 1.4, 0))
	await _wait(tree, 2.5)
	await _pic(tree, "ground_sign")
	_view((sg[0] as Vector3) + HuntDefs.forward(float(sg[1])) * 14.0 + Vector3(0, 9.0, 0), a.c)
	await _wait(tree, 0.5)
	await _pic(tree, "ground_edge_posts")
	var tspot := HuntTable.spot(0)
	var tpos: Vector3 = tspot[0]
	_tp(p, tpos + HuntDefs.forward(float(tspot[1])) * 3.0)
	_view(tpos + HuntDefs.forward(float(tspot[1])) * 5.5 + Vector3(2.5, 2.4, 1.0), tpos + Vector3(0, 0.8, 0))
	await _wait(tree, 1.0)
	await _pic(tree, "butcher_table_and_post")
	var door := HuntTable.door()
	_tp(p, _door_stand(door, 0.5) + (Spots.at("gate") - door).normalized() * 1.4)
	_door_view(door)
	await _wait(tree, 1.0)
	await _pic(tree, "buying_door")
	# the chip on the play screen
	_tp(p, a.c)
	_main.ui.visible = true
	if _cam:
		_cam.current = false
	await _wait(tree, 2.5)
	await tree.process_frame
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_main.get_viewport().get_texture().get_image().save_png("res://shots/full/hunt_look_chip.png")
	print("[shot] saved hunt_look_chip")
