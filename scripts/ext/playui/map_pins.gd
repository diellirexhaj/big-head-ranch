extends RefCounted
## Map pins (ui1 seat, docs/full/ART_UI_PLAN.md 6.5 and 6.10): five pins per player, decided by the host and
## shared (friends see your pins in your colour), saved with the game under the player's name, sent to late
## joiners in the nav seat's state. What you track (route + arrow) stays on your own PC (NavExt.track).
## Request: Game.request("nav_pin", [slot int 0-4, x float, z float]) sets a pin; [slot] alone removes it.

const MAX := 5
const MapData := preload("res://scripts/ext/playui/map_data.gd")

static var pins: Dictionary = {}     # player name -> Array of MAX rows: [] (empty) or [x, z, seq]
static var seq := 0                  # grows with every pin dropped (the oldest pin is replaced first)
static var line_on := true           # false = "Track": the arrow only, no line on the map or the minimap
static var changed_n := 0            # bumps on every change (screens redraw when it moves)


static func _rows(nm: String) -> Array:
	var r: Array = pins.get(nm, [])
	while r.size() < MAX:
		r.append([])
	return r


## The pins of one player: [{slot, pos, seq}] in slot order.
static func of_name(nm: String) -> Array:
	var out: Array = []
	var r := _rows(nm)
	for i in MAX:
		var q: Array = r[i]
		if q.size() >= 3:
			out.append({"slot": i, "pos": Vector2(float(q[0]), float(q[1])), "seq": int(q[2])})
	return out


static func mine() -> Array:
	return of_name(Net.player_name(Net.my_id()))


## Drop one of your pins at a spot: the first free slot, else your oldest pin moves. Returns the slot.
static func drop(pos: Vector2) -> int:
	var r := _rows(Net.player_name(Net.my_id()))
	var slot := -1
	var oldest := 1 << 62
	for i in MAX:
		var q: Array = r[i]
		if q.size() < 3:
			slot = i
			break
		if int(q[2]) < oldest:
			oldest = int(q[2])
			slot = i
	Game.request("nav_pin", [slot, pos.x, pos.y])
	return slot


static func remove(slot: int) -> void:
	Game.request("nav_pin", [slot])


static func track_id(slot: int) -> String:
	return "pin_%d" % slot


static func title(slot: int) -> String:
	return "Pin %d" % (slot + 1)


# ------------------------------------------------------------------------------------------------ host side
## Host only: a player asked to set or remove one of their pins. Checks the slot range and that the spot lies
## inside the valley; the player is the sender (a player can only move their own pins).
static func handle(peer: int, args: Array) -> bool:
	var slot := Game._int_arg(args, 0, 0, MAX - 1)
	if slot < 0:
		return true
	var nm := Net.player_name(peer)
	var r := _rows(nm)
	if args.size() == 1:
		r[slot] = []
	else:
		var b := _valley()
		var x := Game._float_arg(args, 1, b.position.x, b.end.x)
		var z := Game._float_arg(args, 2, b.position.y, b.end.y)
		if x < b.position.x or z < b.position.y:
			return true
		seq += 1
		r[slot] = [snappedf(x, 0.1), snappedf(z, 0.1), seq]
	pins[nm] = r
	changed_n += 1
	Game.ext_sync("nav")
	return true


static func _valley() -> Rect2:
	return MapData.bounds().grow(40.0)


static func state() -> Dictionary:
	var out := {}
	for nm: String in pins:
		var rows: Array = []
		var r: Array = pins[nm]
		for i in r.size():
			var q: Array = r[i]
			if q.size() >= 3:
				rows.append([i, q[0], q[1], q[2]])
		if not rows.is_empty():
			out[nm] = rows
	return {"pins": out, "seq": seq}


## From a save or from the host: never trusted (types and ranges checked).
static func apply_state(d: Dictionary) -> void:
	pins.clear()
	seq = maxi(0, int(d.get("seq", 0))) if (d.get("seq", 0) is int or d.get("seq", 0) is float) else 0
	var src: Variant = d.get("pins", {})
	if src is Dictionary:
		for nm: Variant in src:
			if not nm is String or String(nm).length() > 40 or not (src[nm] is Array):
				continue
			var r: Array = []
			for i in MAX:
				r.append([])
			for row: Variant in src[nm]:
				if not row is Array or (row as Array).size() < 4:
					continue
				var a: Array = row
				var ok := true
				for v: Variant in a:
					if not (v is int or v is float) or not is_finite(float(v)):
						ok = false
				if not ok:
					continue
				var slot := int(a[0])
				if slot >= 0 and slot < MAX:
					r[slot] = [float(a[1]), float(a[2]), int(a[3])]
			pins[String(nm)] = r
	changed_n += 1
