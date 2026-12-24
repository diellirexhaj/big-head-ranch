class_name SocialTrade
extends RefCounted
## Trading between two players (docs/full/GAME_DESIGN.md 6.7), host-decided. Hold G on a friend: when he holds
## G on you too (within ten seconds) one trade paper opens for both. Each puts up to six backpack stacks on his
## side; both press "Shake on it"; any change clears both ticks; when both have shaken the HOST swaps the stacks
## in one step (both backpacks checked first: still the same things, room on both sides) or nothing happens.
## Items only (money is shared). Also the backpack screen's two small requests: move a pocket, drop a pocket.

const REACH := 3.5          # metres between the two to open a trade
const KEEP := 7.0           # walking further apart than this closes it
const LAG := 2.0
const ASK_MSEC := 10000
const MAX_PUT := 6

## Every PC (sent by the host through SocialExt.state): trade id -> {a, b, pa: [[slot, word]...], pb, ka, kb}
static var trades: Dictionary = {}
static var next_id := 1
static var asks: Dictionary = {}     # host: peer -> [target, msec until]
static var test_apart := -1.0        # unit tests: the distance between any two players (-1 = real positions)


static func _is_host() -> bool:
	var t := Engine.get_main_loop() as SceneTree
	return t != null and t.root.multiplayer.is_server()


static func _apart(a: int, b: int) -> float:
	if test_apart >= 0.0:
		return test_apart
	var pa := Game._player_node(a)
	var pb := Game._player_node(b)
	if pa == null or pb == null:
		return INF
	return (pa as Node3D).global_position.distance_to((pb as Node3D).global_position)


## The trade a player is in (or {}), with its id under "id".
static func of(peer: int) -> Dictionary:
	for id: Variant in trades:
		var t: Dictionary = trades[id]
		if int(t.a) == peer or int(t.b) == peer:
			var d := t.duplicate()
			d["id"] = int(id)
			return d
	return {}


static func _id_of(peer: int) -> int:
	var t := of(peer)
	return int(t.get("id", 0))


static func _sync() -> void:
	Game.ext_sync("social")


# ------------------------------------------------------------------ host requests
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"social_trade_ask":
			ask(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"social_trade_put":
			put(peer, Game._int_arg(args, 0, 0, 11))
		"social_trade_ok":
			shake(peer, Game._int_arg(args, 0, 0, 1) == 1)
		"social_trade_close":
			close(peer, "%s closed the trade." % Net.player_name(peer))
		"social_bp_move":
			bp_move(peer, Game._int_arg(args, 0, 0, 11), Game._int_arg(args, 1, 0, 11))
		"social_bp_drop":
			bp_drop(peer, Game._int_arg(args, 0, 0, 11))
		_:
			return false
	return true


static func ask(peer: int, target: int) -> void:
	if not _is_host() or target <= 0 or target == peer or not Net.players.has(target):
		return
	if not of(peer).is_empty() or not of(target).is_empty():
		Game._toast_to(peer, "%s is busy trading." % Net.player_name(target) if not of(target).is_empty() else "You are trading already.")
		return
	if _apart(peer, target) > REACH + LAG:
		Game._toast_to(peer, "Stand next to %s to trade." % Net.player_name(target))
		return
	if not Game.seat_of(peer).is_empty() or not Game.seat_of(target).is_empty():
		Game._toast_to(peer, "Get out of the vehicle to trade.")
		return
	var now := Time.get_ticks_msec()
	var theirs: Array = asks.get(target, [])
	if theirs.size() == 2 and int(theirs[0]) == peer and now < int(theirs[1]):
		asks.erase(target)
		asks.erase(peer)
		var id := next_id
		next_id += 1
		trades[id] = {"a": target, "b": peer, "pa": [], "pb": [], "ka": false, "kb": false}
		print("[social] trade %d opened: %d and %d" % [id, target, peer])
		_sync()
		return
	asks[peer] = [target, now + ASK_MSEC]
	Game._toast_to(peer, "Asked %s to trade - they hold G on you too." % Net.player_name(target))
	Game._toast_to(target, "%s wants to trade: hold G on them to open the trade." % Net.player_name(peer))


static func _side(t: Dictionary, peer: int) -> String:
	return "a" if int(t.a) == peer else "b"


## Puts one backpack stack up (or takes it back when it is up already). Any change clears both ticks.
static func put(peer: int, slot: int) -> void:
	var id := _id_of(peer)
	if id == 0 or slot < 0:
		return
	var t: Dictionary = trades[id]
	var items := Game.backpack_items(peer)
	if slot >= items.size():
		return
	var key := "p" + _side(t, peer)
	var list: Array = t[key]
	var found := -1
	for i in list.size():
		if int(list[i][0]) == slot:
			found = i
	if found >= 0:
		list.remove_at(found)
	elif list.size() < MAX_PUT:
		list.append([slot, String(items[slot])])
	else:
		Game._toast_to(peer, "Six things at most on your side.")
		return
	t.ka = false
	t.kb = false
	_sync()


static func shake(peer: int, on: bool) -> void:
	var id := _id_of(peer)
	if id == 0:
		return
	var t: Dictionary = trades[id]
	t["k" + _side(t, peer)] = on
	if bool(t.ka) and bool(t.kb):
		_swap(id)
	_sync()


static func close(peer: int, why: String) -> void:
	var id := _id_of(peer)
	if id == 0:
		return
	var t: Dictionary = trades[id]
	var other := int(t.b) if int(t.a) == peer else int(t.a)
	trades.erase(id)
	if why != "":
		Game._toast_to(other, why)
	_sync()


## Both have shaken: check everything again, then swap in one step (or change nothing).
static func _swap(id: int) -> void:
	var t: Dictionary = trades[id]
	var a := int(t.a)
	var b := int(t.b)
	var ia: Array = Game.backpack_items(a).duplicate()
	var ib: Array = Game.backpack_items(b).duplicate()
	var give_a: Array = []   # words a gives
	var give_b: Array = []
	var drop_a: Array = []   # slots a loses
	var drop_b: Array = []
	for e: Array in t.pa:
		if int(e[0]) >= ia.size() or String(ia[int(e[0])]) != String(e[1]):
			_unshake(t, "Something in a backpack changed - check the trade and shake again.")
			return
		give_a.append(String(e[1]))
		drop_a.append(int(e[0]))
	for e: Array in t.pb:
		if int(e[0]) >= ib.size() or String(ib[int(e[0])]) != String(e[1]):
			_unshake(t, "Something in a backpack changed - check the trade and shake again.")
			return
		give_b.append(String(e[1]))
		drop_b.append(int(e[0]))
	if give_a.is_empty() and give_b.is_empty():
		_unshake(t, "Put something on the table first.")
		return
	if _apart(a, b) > KEEP + LAG:
		trades.erase(id)
		Game._toast_to(a, "Too far apart - the trade is off.")
		Game._toast_to(b, "Too far apart - the trade is off.")
		return
	var na := _without(ia, drop_a) + give_b
	var nb := _without(ib, drop_b) + give_a
	var ca := Game.backpack_cap(a)
	var cb := Game.backpack_cap(b)
	if na.size() > ca:
		_unshake(t, "%s's backpack has no room for that (%d of %d)." % [Net.player_name(a), na.size(), ca])
		return
	if nb.size() > cb:
		_unshake(t, "%s's backpack has no room for that (%d of %d)." % [Net.player_name(b), nb.size(), cb])
		return
	# the swap itself: both backpacks in one step on the host, then both are sent
	_set_items(a, na, ca)
	_set_items(b, nb, cb)
	trades.erase(id)
	Game._send_backpack(a)
	Game._send_backpack(b)
	var sa := ", ".join(give_a.map(func(w: String) -> String: return Defs.carry_name(w))) if not give_a.is_empty() else "nothing"
	var sb := ", ".join(give_b.map(func(w: String) -> String: return Defs.carry_name(w))) if not give_b.is_empty() else "nothing"
	Game._toast_to(a, "Traded with %s: you gave %s and got %s." % [Net.player_name(b), sa, sb])
	Game._toast_to(b, "Traded with %s: you gave %s and got %s." % [Net.player_name(a), sb, sa])
	print("[social] trade %d done: %d gave %s, %d gave %s" % [id, a, str(give_a), b, str(give_b)])


static func _unshake(t: Dictionary, why: String) -> void:
	t.ka = false
	t.kb = false
	Game._toast_to(int(t.a), why)
	Game._toast_to(int(t.b), why)


static func _without(items: Array, slots: Array) -> Array:
	var out: Array = []
	for i in items.size():
		if not slots.has(i):
			out.append(items[i])
	return out


static func _set_items(peer: int, items: Array, cap: int) -> void:
	if not Game.backpacks.has(peer):
		Game.backpacks[peer] = {"cap": cap, "items": []}
	(Game.backpacks[peer] as Dictionary)["items"] = items


## Host, once a second while a trade is open: apart or gone = closed; old asks forgotten.
static func tick() -> void:
	var now := Time.get_ticks_msec()
	for p: Variant in asks.keys():
		if now > int(asks[p][1]):
			asks.erase(p)
	for id: Variant in trades.keys():
		var t: Dictionary = trades[id]
		var a := int(t.a)
		var b := int(t.b)
		if not Net.players.has(a) or not Net.players.has(b):
			trades.erase(id)
			for q: int in [a, b]:
				if Net.players.has(q):
					Game._toast_to(q, "Your friend left - the trade is off.")
			_sync()
		elif _apart(a, b) > KEEP + LAG:
			trades.erase(id)
			Game._toast_to(a, "Too far apart - the trade is off.")
			Game._toast_to(b, "Too far apart - the trade is off.")
			_sync()


# ------------------------------------------------------------------ backpack screen (host)
## Drag a pocket onto another: the two swap places (onto an empty pocket: it moves to the end).
static func bp_move(peer: int, from: int, to: int) -> void:
	var items := Game.backpack_items(peer)
	if from < 0 or to < 0 or from >= items.size() or from == to or to >= Game.backpack_cap(peer):
		return
	if not of(peer).is_empty():
		Game._toast_to(peer, "Finish the trade first.")
		return
	if to >= items.size():
		var w: Variant = items[from]
		items.remove_at(from)
		items.append(w)
	else:
		var tmp: Variant = items[to]
		items[to] = items[from]
		items[from] = tmp
	Game._send_backpack(peer)


## "Drop" on a pocket: the thing is set down at your feet (what you hold stays in your hands).
static func bp_drop(peer: int, slot: int) -> void:
	var items := Game.backpack_items(peer)
	if slot < 0 or slot >= items.size():
		return
	if not of(peer).is_empty():
		Game._toast_to(peer, "Finish the trade first.")
		return
	var held := String(Game.carry.get(peer, ""))
	if held != "" and not Defs.stashable(held):
		Game._toast_to(peer, "Set down what you hold first (X).")
		return
	Game._stash_take(peer, slot)          # the pocket's thing into the hands (what you held goes into that pocket)
	Game._handle(peer, "drop_carry", [])  # set it down, the way X does
	if held != "" and String(Game.carry.get(peer, "")) == "":
		var back := Game.backpack_items(peer).find(held)
		if back >= 0:
			Game._stash_take(peer, back)  # and what you held is back in your hands


# ------------------------------------------------------------------ state
static func state() -> Dictionary:
	var out: Array = []
	for id: Variant in trades:
		var t: Dictionary = trades[id]
		out.append([int(id), int(t.a), int(t.b), t.pa, t.pb, bool(t.ka), bool(t.kb)])
	return {"trades": out} if not out.is_empty() else {}


static func apply_state(d: Dictionary) -> void:
	trades = {}
	asks = {}
	if _is_host():
		return   # the host decides; a trade never comes back from a save file
	var arr: Variant = d.get("trades", [])
	if not (arr is Array):
		return
	for e: Variant in arr:
		if not (e is Array) or (e as Array).size() != 7:
			continue
		var x: Array = e
		trades[int(x[0])] = {"a": int(x[1]), "b": int(x[2]), "pa": _clean(x[3]), "pb": _clean(x[4]), "ka": bool(x[5]), "kb": bool(x[6])}


static func _clean(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for e: Variant in v:
			if e is Array and (e as Array).size() == 2 and (e[1] is String) and out.size() < MAX_PUT:
				out.append([int(e[0]), String(e[1]).substr(0, 64)])
	return out
