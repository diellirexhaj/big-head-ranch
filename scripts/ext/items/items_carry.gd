class_name ItemsCarry
extends RefCounted
## Items seat: how a held thing looks and sits in the hands, how fast you walk with it, pushing a heavy thing
## alone and carrying it with a friend, and the G key (the player script asks here).

static var _words: Dictionary = {}       # carry word -> [kind, qty, data] or [] (so nothing is taken apart per tick)
static var _let_go_t := 0


static func parsed(item: String) -> Array:
	if _words.has(item):
		return _words[item]
	if _words.size() > 400:
		_words.clear()
	var h := ItemsDefs.from_carry(item)
	_words[item] = h
	return h


## Words this seat draws itself: things ("item:...") and the helper's empty hands ("help:<peer>").
static func is_ours(item: String) -> bool:
	return item.begins_with("item:") or item.begins_with("help:")


## The thing in the hands: `qty` of the kind as one object (three planks side by side, two stones).
static func visual(item: String) -> Node3D:
	var h := parsed(item)
	if h.is_empty():
		return Node3D.new()      # a helper holds the other end of his friend's load: nothing of his own
	return ItemsDefs.carry_node(String(h[0]), int(h[1]), int(h[2]))


## Long things (planks, a log) ride on the shoulder; everything else is held in front.
static func on_shoulder(item: String) -> bool:
	var h := parsed(item)
	return not h.is_empty() and String(ItemsDefs.row(String(h[0])).get("carry", "front")) == "shoulder"


## A bucket, a jerry can, a lantern: hangs from one hand by its handle.
static func hangs(item: String) -> bool:
	var h := parsed(item)
	return not h.is_empty() and String(ItemsDefs.row(String(h[0])).get("carry", "front")) == "hang"


## Things keep their real size in the hands, so nothing grows when it is set down. Only wide loads held in
## front are drawn a little smaller, so the arms still reach round them.
static func hand_scale(item: String) -> float:
	var h := parsed(item)
	if h.is_empty():
		return 1.0
	var row := ItemsDefs.row(String(h[0]))
	if String(row.get("carry", "front")) == "shoulder" or String(row.get("size", "")) == "heavy":
		return 1.0
	var u: Vector3 = row.get("unit", Vector3(0.4, 0.4, 0.4))
	return clampf(0.62 / maxf(u.x, 0.01), 0.8, 1.0)


## The line under "Holding: ..." on the play screen.
static func hint(item: String) -> String:
	if is_heavy(item):
		return "Heavy: you push it slowly. A friend's E carries it with you · X: set it down"
	return "X: set it down · hold right mouse: choose the spot (R turns) · G: give it to a friend"


## Small things fit in a backpack.
static func stashable(item: String) -> bool:
	var h := parsed(item)
	return not h.is_empty() and ItemsDefs.is_small(String(h[0]))


static func is_heavy(item: String) -> bool:
	var h := parsed(item)
	return item.begins_with("item:") and not h.is_empty() and ItemsDefs.is_heavy(String(h[0]))


## May the player run with this in the hands? (Old loads as before; a new hand or heavy thing is walked.)
static func may_run(item: String) -> bool:
	if item.begins_with("help:"):
		return false
	if not item.begins_with("item:"):
		return true
	var h := parsed(item)
	return h.is_empty() or ItemsDefs.is_small(String(h[0]))


## Walking speed with a load (1 = normal walking): a heavy thing alone is pushed at 40 %, two carry it at 100 %.
## Called every physics tick of the local player WHILE he holds something he may not run with.
static func pace(p: Player) -> float:
	var c := p.carrying
	if c.begins_with("help:"):
		# a helper who falls behind lets go
		var cp: Node3D = Game._player_node(int(c.substr(5)))
		if (cp == null or cp.global_position.distance_to(p.global_position) > ItemsExt.HELP_FAR) and Time.get_ticks_msec() - _let_go_t > 600:
			_let_go_t = Time.get_ticks_msec()
			Game.request("drop_carry")
		return 1.0
	if is_heavy(c):
		return 1.0 if ItemsExt.helper_of(p.peer_id) != 0 else 0.4
	return 1.0


## Where a HEAVY thing is drawn: alone it stands on the ground in front of the player (he pushes it), with a
## helper it hangs between the two. true = placed (the player script does nothing more with it).
static func place_heavy(p: Player) -> bool:
	if not is_heavy(p.carrying) or p.rig == null:
		return false
	var box: AABB = p._carry_box
	var c := box.get_center()
	var feet := p.global_position
	# the player's own facing (-Z of the player node; the body model inside is turned round)
	var yaw := Basis(Vector3.UP, p.global_rotation.y)
	var at := feet - yaw.z * (0.45 + box.size.z * 0.5)
	var b := yaw
	var helper := ItemsExt.helper_of(p.peer_id)
	if helper != 0:
		var hp: Node3D = Game._player_node(helper)
		if hp != null:
			var d := hp.global_position - feet
			d.y = 0.0
			if d.length() > 0.3:
				# the long side lies along the line from one carrier to the other, knee-high
				b = Basis(Vector3.UP, atan2(-d.z, d.x))
				at = (feet + hp.global_position) * 0.5 + Vector3(0, 0.5, 0)
	p.carry_visual.global_transform = Transform3D(b, at - b * Vector3(c.x, box.position.y, c.z))
	return true


## G: hand what you hold to the friend in front of you. false = nobody there (the old wave plays).
static func try_give(p: Player) -> bool:
	if p.carrying == "" or p.carrying.begins_with("help:") or p.seat_vehicle != null:
		return false
	var friend := friend_near(p, ItemsExt.REACH_GIVE)
	if friend == null:
		return false
	Game.request("items_give", [friend.peer_id])
	return true


## The nearest other player within `reach`, preferring the one you face. null = nobody.
static func friend_near(p: Player, reach: float) -> Player:
	var best: Player = null
	var best_s := 1e9
	var fwd := -p.global_transform.basis.z
	for n: Node in p.get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or o == p:
			continue
		var to := o.global_position - p.global_position
		var d := to.length()
		if d > reach or d < 0.01:
			continue
		var s := d - fwd.dot(to / d) * 0.8
		if s < best_s:
			best_s = s
			best = o
	return best
