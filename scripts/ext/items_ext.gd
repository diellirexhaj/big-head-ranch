class_name ItemsExt
extends RefCounted
## Feature seat "items": physical items - things you carry, set down anywhere, pile up, place as an object and
## load on a pickup or trailer (docs/full/GAME_DESIGN.md, section 6 and the contract in 18.4).
##
## The HOST decides everything. A thing in the world is one ROW: [id, kind, qty, x, y, z, yaw, where, data].
##   where = ""                    it lies in the world at x, y, z (a pile is ONE row with a count)
##   where = "v:<vehicle>:<slot>"  it rides in a slot of a vehicle bed or trailer
##   What a player HOLDS is not a row: it is the word in Game.carry ("item:<kind>:<qty>[:<data>]", beside the
##   old words "goods:..", "food:..", "xmas_tree", "gift_sack"), so the old game and the new one share hands.
## Changes travel as a short list of the rows that changed (Game._sync_items_ops), never as the whole list;
## the whole list goes only to a late joiner and into the save (packed whole numbers, about 32 bytes a row).
## Drawing, prompts and the ghost live in scripts/ext/items/ (ItemsWorld is the node in the world).
## Request names of this seat start with "items_"; picture tours with "ext_items".

## false = the game behaves exactly as if this feature did not exist.
const ON := true
const STATE_V := 1
const MAX_ROWS := 600          # world rows the host allows (the design's budget)
const REACH := 3.4             # pick up / add to a pile: metres from the thing
const REACH_PUT := 4.0         # the ghost: how far away a thing can be placed
const REACH_CAR := 5.5         # load / unload: metres from the vehicle's middle (plus its half length)
const LAG := 2.0               # extra metres the host grants a friend (his position arrives a little late)
const SNAP := 1.5              # a thing set down this close to a pile of its kind joins the pile
const FROM_MSEC := 60000       # "(from Tom)" stays on the label this long
const REACH_GIVE := 2.5        # hand-over: metres between the two players
const OFFER_MSEC := 5000       # "E - take it from Tom" stays this long
const HELP_FAR := 4.0          # a helper further than this from the carrier lets go

const I_ID := 0
const I_KIND := 1
const I_QTY := 2
const I_X := 3
const I_Y := 4
const I_Z := 5
const I_YAW := 6
const I_WHERE := 7
const I_DATA := 8

## id -> row, filled by register_kind(). Kinds of this seat's own table are in ItemsDefs.KINDS.
static var kinds: Dictionary = {}
## id -> row (see above). Read it freely; only the host changes it, through the functions below.
static var rows: Dictionary = {}
static var next_id := 1
static var seq := 0                     # goes up with every change (cheap "did anything change?" for other seats)
static var hub: Node = null             # the ItemsWorld of the world on screen (or null)
static var by_kind: Dictionary = {}     # kind -> {id: true}
static var by_veh: Dictionary = {}      # vehicle name -> {id: true}
static var from: Dictionary = {}        # id -> [player name, msec until] : "(from Tom)"
static var _touched: Dictionary = {}    # kinds / vehicles whose picture must be redrawn after this change
static var _quiet := false              # selftest: no notes
static var _test_pos: Dictionary = {}   # selftest: peer -> Vector3 (instead of a player in the world)
static var _last_at: Dictionary = {}    # host: peer -> [Vector3, yaw] where he last asked for something
static var offers: Dictionary = {}      # target peer -> [giver peer, carry word, msec until] (every PC)


# ------------------------------------------------------------------ the contract (18.4)

## Adds an item kind (row: size "small" / "hand" / "heavy", pile = most in one pile, slot = how many fit in one
## vehicle slot, name, plural, model, unit = Vector3 size of one, ... see ItemsDefs). Safe to call any time, on
## every PC, before the world exists; calling it again with the same id replaces the row.
static func register_kind(id: String, row: Dictionary) -> void:
	if id == "" or not _kind_word_ok(id):
		return
	kinds[id] = row
	ItemsDefs.forget(id)
	if hub != null and is_instance_valid(hub):
		hub.forget_kind(id)
	if by_kind.has(id):
		_touched[id] = true
		_show()


## Host only. Puts a new item (or a pile of qty) into the world at pos (it stands on the ground under pos).
## Like everything that is set down, it joins a pile of its own kind lying right there (within 1.5 m), and it
## never lands inside another thing (it is moved aside a little). More than one pile holds becomes several
## piles side by side. Returns the item id (above 0; of the pile it joined when it joined one), or 0 when
## nothing was made (unknown kind, not the host, 600 things lie around already) - on 0 keep the thing.
static func spawn(kind: String, qty: int, pos: Vector3, yaw: float = 0.0, data: int = 0) -> int:
	if not _is_host() or qty <= 0 or not ItemsDefs.known(kind) or not pos.is_finite():
		return 0
	var ids := _lay_down(kind, qty, pos, yaw, data, true, true)
	_send(ids)
	return int(ids[0]) if not ids.is_empty() else 0


## Host only. Hands an item to a player: hand and heavy things into the hands (what does not fit in two hands
## is set down at his feet), small things into the backpack (then the hands). true = the player has it now;
## false = hands and backpack were full or the kind is unknown - on false do not take money or the source.
static func give(peer: int, kind: String, qty: int, data: int = 0) -> bool:
	if not _is_host() or qty <= 0 or not ItemsDefs.known(kind):
		return false
	if ItemsDefs.is_small(kind):
		return _give_small(peer, kind, qty, data)
	var h := held(peer)
	var hm := ItemsDefs.hand_max(kind)
	var have := 0
	if not h.is_empty():
		if String(h[0]) != kind or int(h[2]) != data or int(h[1]) >= hm:
			return false
		have = int(h[1])
	var n := mini(qty, hm - have)
	Game._set_carry(peer, ItemsDefs.to_carry(kind, have + n, data))
	if qty > n:
		var at := _peer_at(peer)
		var p: Vector3 = at[0] if not at.is_empty() else Spots.at("parking")
		var yaw: float = at[1] if not at.is_empty() else 0.0
		_send(_lay_down(kind, qty - n, p - Basis(Vector3.UP, yaw).z * 0.9, yaw, data, true, true))
	return true


## Any PC. What a player holds in the hands: [kind, qty, data], or [] for empty hands. Old carry words come
## back as kinds too: a goods crate is ["c:<item>", units, 0], food ["food:<item>", 1, bites left].
static func held(peer: int) -> Array:
	return ItemsDefs.from_carry(String(Game.carry.get(peer, "")))


## Host only. Takes the held item out of a player's hands and returns it ([kind, qty, data]; [] = empty hands).
static func take_held(peer: int) -> Array:
	if not _is_host():
		return []
	var h := held(peer)
	if not h.is_empty():
		Game._set_carry(peer, "")
	return h


## Any PC. Counts a kind in every pile within radius of pos, plus the ranch storage when the barn is inside
## the radius.
static func count_near(pos: Vector3, kind: String, radius: float = 30.0) -> int:
	var n := 0
	var r2 := radius * radius
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		var r: Array = rows[id]
		if String(r[I_WHERE]) == "" and _d2(r, pos) <= r2:
			n += int(r[I_QTY])
	if _barn_near(pos, radius):
		n += maxi(0, int(Game.inventory.get(kind, 0)))
	return n


## Host only. Takes up to n of a kind from the piles (nearest first, then the storage) within radius of pos -
## how a building site or a repair is supplied. Returns the number really taken, 0..n.
static func consume_near(pos: Vector3, kind: String, n: int, radius: float = 30.0) -> int:
	if not _is_host() or n <= 0:
		return 0
	var near: Array = []
	var r2 := radius * radius
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		var r: Array = rows[id]
		if String(r[I_WHERE]) == "":
			var d := _d2(r, pos)
			if d <= r2:
				near.append([d, id])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var got := 0
	var changed: Array = []
	for e: Array in near:
		if got >= n:
			break
		var id2 := int(e[1])
		var take_n := mini(n - got, int(rows[id2][I_QTY]))
		_take_from(id2, take_n)
		got += take_n
		changed.append(id2)
	_send(changed)
	if got < n and _barn_near(pos, radius):
		var st := mini(n - got, maxi(0, int(Game.inventory.get(kind, 0))))
		if st > 0:
			Game.inventory[kind] = int(Game.inventory[kind]) - st
			Game._mark("econ")
			got += st
	return got


## Any PC. What rides in a vehicle's bed and on its hitched trailer: [[kind, qty, data], ...].
static func load_of(vehicle: String) -> Array:
	var out: Array = []
	for vn: String in _with_trailer(vehicle):
		for id: int in (by_veh.get(vn, {}) as Dictionary):
			var r: Array = rows[id]
			out.append([String(r[I_KIND]), int(r[I_QTY]), int(r[I_DATA])])
	return out


## Host only. Removes every item of the given kinds from the player's hands and backpack and from the
## vehicle's bed and trailer - the "sell the whole load" of a buying door. A kind is the product ("egg"): loose
## ones, and crates of them, both count as units. Returns {kind: units} of what was removed.
static func sell_from(peer: int, vehicle: String, sell_kinds: Array) -> Dictionary:
	var out: Dictionary = {}
	if not _is_host():
		return out
	var want := {}
	for k: Variant in sell_kinds:
		if k is String:
			want[String(k)] = true
			want["c:" + String(k)] = true
	var h := held(peer)
	if not h.is_empty() and want.has(String(h[0])):
		_count_into(out, String(h[0]), int(h[1]))
		Game._set_carry(peer, "")
	if Game.backpacks.has(peer):
		var items: Array = Game.backpacks[peer].items
		var keep: Array = []
		for c: Variant in items:
			var b := ItemsDefs.from_carry(String(c))
			if not b.is_empty() and want.has(String(b[0])):
				_count_into(out, String(b[0]), int(b[1]))
			else:
				keep.append(c)
		if keep.size() != items.size():
			Game.backpacks[peer].items = keep
			Game._send_backpack(peer)
	var gone: Array = []
	if vehicle != "":
		for vn: String in _with_trailer(vehicle):
			for id: int in (by_veh.get(vn, {}) as Dictionary).keys():
				var r: Array = rows[id]
				if want.has(String(r[I_KIND])):
					_count_into(out, String(r[I_KIND]), int(r[I_QTY]))
					_del(id)
					gone.append(id)
	_send(gone)
	return out


static func _count_into(out: Dictionary, kind: String, qty: int) -> void:
	var k := kind.substr(2) if kind.begins_with("c:") else kind
	out[k] = int(out.get(k, 0)) + qty


# ------------------------------------------------------------------ more for the other seats
## Any PC. The row of an item id, or [] (rows are [id, kind, qty, x, y, z, yaw, where, data]).
static func row_of(id: int) -> Array:
	return rows.get(id, [])


## Host only. Removes one item row for good (a carcass that was cut up, a crate that was opened).
static func remove(id: int) -> bool:
	if not _is_host() or not rows.has(id):
		return false
	_del(id)
	_send([id])
	return true


## Host only. Changes the small number of a row (bucket fill, carcass stage ...). false = no such item.
static func set_data(id: int, data: int) -> bool:
	if not _is_host() or not rows.has(id):
		return false
	_touch(rows[id])
	rows[id][I_DATA] = data
	_send([id])
	return true


## Host only. Changes the small number of what a player holds (he filled his bucket). false = empty hands.
static func set_held_data(peer: int, data: int) -> bool:
	var h := held(peer)
	if not _is_host() or h.is_empty() or not String(Game.carry.get(peer, "")).begins_with("item:"):
		return false
	Game._set_carry(peer, ItemsDefs.to_carry(String(h[0]), int(h[1]), data))
	return true


## Host. Is this player close enough to that item to do something with it? (For the checks of other seats'
## own requests: the same reach and the same allowance for a friend's late position as picking up.)
static func near(peer: int, id: int, reach: float = REACH) -> bool:
	return rows.has(id) and String(rows[id][I_WHERE]) == "" and _in_reach(peer, _row_pos(rows[id]), reach)


## Any PC. The nearest world item of a kind within radius of pos: its id, or 0.
static func nearest(pos: Vector3, kind: String, radius: float = 3.0) -> int:
	var best := 0
	var best_d := radius * radius
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		var r: Array = rows[id]
		if String(r[I_WHERE]) == "":
			var d := _d2(r, pos)
			if d <= best_d:
				best_d = d
				best = id
	return best


# ------------------------------------------------------------------ small helpers
static func _is_host() -> bool:
	return Game.multiplayer != null and Game.multiplayer.is_server()


static func _say(peer: int, text: String) -> void:
	if not _quiet:
		Game._toast_to(peer, text)


static func _kind_word_ok(k: String) -> bool:
	if k.length() < 1 or k.length() > 40:
		return false
	for i in k.length():
		var c := k.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95 or c == 58):
			return false
	return true


static func _where_ok(w: String) -> bool:
	if w == "":
		return true
	var p := w.split(":")
	return w.length() <= 28 and p.size() == 3 and p[0] == "v" and p[1] != "" and p[2].is_valid_int() and int(p[2]) >= 0 and int(p[2]) < 64


static func _world() -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group("world") as Node3D if tree else null


## [where he stands, which way he faces] or [] when the player is not in the world.
static func _peer_at(peer: int) -> Array:
	if _test_pos.has(peer):
		return [_test_pos[peer], 0.0]
	var n: Node3D = Game._player_node(peer) if Game.is_inside_tree() else null
	if n == null or not is_instance_valid(n):
		return []
	return [n.global_position, n.global_rotation.y]


static func _note_at(peer: int) -> void:
	var at := _peer_at(peer)
	if not at.is_empty():
		_last_at[peer] = at


static func _in_reach(peer: int, pos: Vector3, reach: float) -> bool:
	var at := _peer_at(peer)
	return not at.is_empty() and (at[0] as Vector3).distance_to(pos) <= reach + LAG


static func _row_pos(r: Array) -> Vector3:
	return Vector3(float(r[I_X]), float(r[I_Y]), float(r[I_Z]))


static func _d2(r: Array, pos: Vector3) -> float:
	var dx := float(r[I_X]) - pos.x
	var dz := float(r[I_Z]) - pos.z
	return dx * dx + dz * dz


static func _barn_near(pos: Vector3, radius: float) -> bool:
	if not Spots.has("barn_site"):
		return false
	var b := Spots.at("barn_site")
	return Vector2(b.x - pos.x, b.z - pos.z).length() <= radius


## The height a thing stands on at (x, z): the ground, a floor, a table - whatever is below `from_y`.
static func ground_y(x: float, z: float, from_y: float) -> float:
	var w := _world()
	if w != null and w.is_inside_tree() and w.get_world_3d() != null:
		var space := w.get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y + 1.3, z), Vector3(x, from_y - 8.0, z), 1)
			if hub != null and is_instance_valid(hub) and hub.has_method("solid_rids"):
				q.exclude = hub.solid_rids()
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				return float((hit.position as Vector3).y)
	return MapBuilder.height(x, z)


static func _with_trailer(vehicle: String) -> Array:
	var out: Array = [vehicle]
	if HaulExt.ON:
		var t := HaulExt.trailer_of(vehicle)
		if t != "" and t != vehicle:
			out.append(t)
	return out


# ------------------------------------------------------------------ rows (the host and, from its change lists, every PC)
static func _touch(r: Array) -> void:
	var w := String(r[I_WHERE])
	if w == "":
		_touched[String(r[I_KIND])] = true
	else:
		_touched["v:" + w.get_slice(":", 1)] = true


static func _index(r: Array, on: bool) -> void:
	var id := int(r[I_ID])
	var kind := String(r[I_KIND])
	var w := String(r[I_WHERE])
	if on:
		if not by_kind.has(kind):
			by_kind[kind] = {}
		by_kind[kind][id] = true
		if w != "":
			var vn := w.get_slice(":", 1)
			if not by_veh.has(vn):
				by_veh[vn] = {}
			by_veh[vn][id] = true
	else:
		if by_kind.has(kind):
			(by_kind[kind] as Dictionary).erase(id)
			if (by_kind[kind] as Dictionary).is_empty():
				by_kind.erase(kind)
		if w != "":
			var vn2 := w.get_slice(":", 1)
			if by_veh.has(vn2):
				(by_veh[vn2] as Dictionary).erase(id)
				if (by_veh[vn2] as Dictionary).is_empty():
					by_veh.erase(vn2)


static func _put_row(r: Array) -> void:
	var id := int(r[I_ID])
	if rows.has(id):
		_touch(rows[id])
		_index(rows[id], false)
	rows[id] = r
	_index(r, true)
	_touch(r)


static func _del(id: int) -> void:
	if not rows.has(id):
		return
	_touch(rows[id])
	_index(rows[id], false)
	rows.erase(id)
	from.erase(id)


static func _new(kind: String, qty: int, pos: Vector3, yaw: float, where: String, data: int) -> int:
	var id := next_id
	next_id += 1
	_put_row([id, kind, qty, pos.x, pos.y, pos.z, wrapf(yaw, -PI, PI), where, data])
	return id


static func _take_from(id: int, n: int) -> void:
	var r: Array = rows[id]
	if n >= int(r[I_QTY]):
		_del(id)
	else:
		_touch(r)
		r[I_QTY] = int(r[I_QTY]) - n


static func world_count() -> int:
	return rows.size()


## The nearest pile of this kind (and data) with room, within `radius` of pos: its id or 0.
static func _pile_near(pos: Vector3, kind: String, data: int, radius: float) -> int:
	var best := 0
	var best_d := radius * radius
	var pm := ItemsDefs.pile_max(kind)
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		var r: Array = rows[id]
		if String(r[I_WHERE]) != "" or int(r[I_DATA]) != data or int(r[I_QTY]) >= pm or absf(float(r[I_Y]) - pos.y) > 2.0:
			continue
		var d := _d2(r, pos)
		if d <= best_d:
			best_d = d
			best = id
	return best


## Host: lays `qty` of a kind down at pos. join = top up a pile of the same kind that is close; what is left
## becomes new piles side by side. Returns the ids that changed (the first NEW one first when there is one).
static func _lay_down(kind: String, qty: int, pos: Vector3, yaw: float, data: int, join: bool, drop_to_ground: bool) -> Array:
	if CozyExt.ON and CozyWorld.inside(pos):   # --- cozy seat --- never into a town room (a friend leaving, a full hand): the doorstep
		var ds := CozyWorld.doorstep(pos)
		if ds.size() == 2:
			pos = ds[0]
			yaw = float(ds[1])
			drop_to_ground = true
	var ids: Array = []
	var row := ItemsDefs.row(kind)
	var counted := bool(row.get("counted", true))
	var pm := ItemsDefs.pile_max(kind)
	var left := qty
	if join and counted and pm > 1:
		var pid := _pile_near(pos, kind, data, SNAP)
		if pid > 0:
			var r: Array = rows[pid]
			var n := mini(left, pm - int(r[I_QTY]))
			_touch(r)
			r[I_QTY] = int(r[I_QTY]) + n
			left -= n
			ids.append(pid)
	var foot := ItemsDefs.foot(kind)
	var side := Basis(Vector3.UP, yaw).x
	var k := 0
	var fresh: Array = []
	while left > 0 and rows.size() < MAX_ROWS:
		var n2 := mini(left, pm) if counted else left
		var p := pos + side * ((foot * 2.0 + 0.2) * float(k))
		if drop_to_ground:
			p = _free_spot(p, foot)
		var y := ground_y(p.x, p.z, pos.y) if drop_to_ground else pos.y
		fresh.append(_new(kind, n2, Vector3(p.x, y, p.z), yaw, "", data))
		left -= n2
		k += 1
	return fresh + ids


## Is there room for a thing with this footprint (a circle of `rad`) at pos?
static func _spot_free(pos: Vector3, rad: float) -> bool:
	for id: int in rows:
		var r: Array = rows[id]
		if String(r[I_WHERE]) != "":
			continue
		var dx := float(r[I_X]) - pos.x
		var dz := float(r[I_Z]) - pos.z
		if absf(dx) > 4.0 or absf(dz) > 4.0 or absf(float(r[I_Y]) - pos.y) > 1.5:
			continue
		var rr := rad + ItemsDefs.foot(String(r[I_KIND]))
		if dx * dx + dz * dz < rr * rr * 0.7:
			return false
	return true


## pos, or the nearest spot around it (rings of 45 cm, up to 2.7 m) where the thing does not lie in another.
static func _free_spot(pos: Vector3, rad: float) -> Vector3:
	if _spot_free(pos, rad):
		return pos
	for ring in range(1, 7):
		var d := 0.45 * float(ring)
		for k in 8:
			var a := float(k) * TAU / 8.0 + float(ring) * 0.39
			var q := pos + Vector3(cos(a) * d, 0.0, sin(a) * d)
			if _spot_free(q, rad):
				return q
	return pos


# ------------------------------------------------------------------ change lists
## Host: tell this PC's picture and every friend which rows changed (a row that is gone travels as [id]).
static func _send(ids: Array, giver: String = "") -> void:
	if ids.is_empty():
		_show()
		return
	var ops: Array = []
	var seen := {}
	for v: Variant in ids:
		var id := int(v)
		if seen.has(id):
			continue
		seen[id] = true
		if rows.has(id):
			var r: Array = (rows[id] as Array).duplicate()
			if giver != "":
				r.append(giver)
			ops.append(r)
		else:
			ops.append([id])
	if Net.is_online() and Game.is_inside_tree():
		Game._sync_items_ops.rpc(ops)
	_show()


## Game.goods[vehicle] (the old list of shop crates riding in a vehicle) is kept as a MIRROR of the crate rows,
## made on every PC from the rows, so everything written for the old list still reads the truth.
static func _mirror_goods(vname: String) -> void:
	var list: Array = []
	for idv: Variant in bed_ids(vname):
		var r: Array = rows[int(idv)]
		if String(r[I_KIND]).begins_with("c:"):
			list.append(ItemsDefs.to_carry(String(r[I_KIND]), int(r[I_QTY]), 0))
	if list.is_empty():
		Game.goods.erase(vname)
	else:
		Game.goods[vname] = list
	Game.cargo_changed.emit(vname)


## Host: old code changed Game.goods[vehicle] (loaded a crate, sold some, unloaded all): the crate rows follow.
static func goods_edited(vname: String) -> void:
	if not _is_host():
		return
	var want: Array = (Game.goods.get(vname, []) as Array).duplicate()
	var changed: Array = []
	for idv: Variant in bed_ids(vname):
		var r: Array = rows[int(idv)]
		if not String(r[I_KIND]).begins_with("c:"):
			continue
		var i := want.find(ItemsDefs.to_carry(String(r[I_KIND]), int(r[I_QTY]), 0))
		if i >= 0:
			want.remove_at(i)       # this crate is still wanted
		else:
			_del(int(idv))
			changed.append(int(idv))
	var total := slots_of(vname)
	var m := slot_map(vname)
	for w: Variant in want:
		var h := ItemsDefs.from_carry(String(w))
		if h.is_empty():
			continue
		var s := 0
		while m.has(s):
			s += 1
		if s >= maxi(total, 1) + 64 or s > 63:
			break
		var nid := _new(String(h[0]), int(h[1]), Vector3.ZERO, 0.0, "v:%s:%d" % [vname, s], 0)
		m[s] = nid
		changed.append(nid)
	_touched["v:" + vname] = true
	_send(changed)


static func _show() -> void:
	seq += 1
	for k: String in _touched:
		if k.begins_with("v:") and Game.is_inside_tree():
			_mirror_goods(k.substr(2))
	if hub != null and is_instance_valid(hub):
		hub.on_changed(_touched)
	_touched = {}


## A friend's PC: the host's change list arrives (through Game._sync_items_ops).
static func net_ops(ops: Variant) -> void:
	if _is_host() or not (ops is Array) or (ops as Array).size() > 1400:
		return
	for e: Variant in (ops as Array):
		if not (e is Array):
			continue
		var a: Array = e
		if a.size() >= 1 and a[0] is String:
			_apply_note(a)
			continue
		if a.size() == 1 and a[0] is int:
			_del(int(a[0]))
			continue
		var r := _clean_row(a)
		if r.is_empty():
			continue
		if not rows.has(int(r[I_ID])) and rows.size() >= MAX_ROWS + 200:
			continue
		_put_row(r)
		if a.size() >= 10 and a[9] is String and String(a[9]) != "":
			from[int(r[I_ID])] = [String(a[9]).substr(0, 24), Time.get_ticks_msec() + FROM_MSEC]
	_show()


## Host: a short note for every PC that is not a row (today: an offer to hand something over).
static func _send_note(note: Array) -> void:
	if Net.is_online() and Game.is_inside_tree():
		Game._sync_items_ops.rpc([note])
	_apply_note(note)


static func _apply_note(a: Array) -> void:
	if String(a[0]) == "offer" and a.size() == 4 and a[1] is int and a[2] is int and a[3] is String:
		if int(a[1]) <= 0 or String(a[3]) == "":
			offers.erase(int(a[2]))
		else:
			offers[int(a[2])] = [int(a[1]), String(a[3]).substr(0, 64), Time.get_ticks_msec() + OFFER_MSEC]
		if hub != null and is_instance_valid(hub):
			hub.on_people()


## A row from the network: the right types and sane numbers, or [].
static func _clean_row(a: Array) -> Array:
	if a.size() < 9 or not (a[I_ID] is int) or not (a[I_KIND] is String) or not (a[I_QTY] is int) or not (a[I_WHERE] is String) or not (a[I_DATA] is int):
		return []
	for i in [I_X, I_Y, I_Z, I_YAW]:
		if not (a[i] is float or a[i] is int) or not is_finite(float(a[i])):
			return []
	var id := int(a[I_ID])
	var qty := int(a[I_QTY])
	if id < 1 or id > 0x7FFFFFFF or qty < 1 or qty > 999 or not _kind_word_ok(String(a[I_KIND])) or not _where_ok(String(a[I_WHERE])):
		return []
	return [id, String(a[I_KIND]), qty, clampf(float(a[I_X]), -1e5, 1e5), clampf(float(a[I_Y]), -1e4, 1e4), clampf(float(a[I_Z]), -1e5, 1e5),
		clampf(float(a[I_YAW]), -7.0, 7.0), String(a[I_WHERE]), clampi(int(a[I_DATA]), -0x7FFFFFFF, 0x7FFFFFFF)]


# ------------------------------------------------------------------ what a player does (host)
## X: set down what you hold, a step in front of your feet. A pile of the same kind right there takes it.
static func drop(peer: int) -> bool:
	if not _is_host():
		return false
	var h := held(peer)
	if h.is_empty():
		return false
	if not Game.seat_of(peer).is_empty():
		_say(peer, "Get out of the vehicle to set that down.")
		return false
	var at := _peer_at(peer)
	if at.is_empty():
		return false
	var yaw: float = at[1]
	var feet: Vector3 = at[0]
	if CozyExt.ON and CozyWorld.inside(feet):   # --- cozy seat --- dropped in a town room: it goes to the doorstep
		var ds := CozyWorld.doorstep(feet)
		if ds.size() < 2:
			_say(peer, CozyWorld.NO_LEAVE)
			return false
		_say(peer, "Nothing can be left in here - you set it down on the doorstep outside.")
		return _put_down(peer, ds[0], float(ds[1]), true, (ds[0] as Vector3).y)
	return _put_down(peer, feet - Basis(Vector3.UP, yaw).z * 0.95, yaw, true, feet.y)


## The ghost: put what you hold exactly there, turned like that.
static func _put(peer: int, args: Array) -> void:
	if args.size() < 2 or not (args[0] is Vector3) or not (args[1] is float or args[1] is int):
		return
	var pos: Vector3 = args[0]
	if CozyExt.ON and CozyWorld.inside(pos):   # --- cozy seat --- a town room exists only on the visitor's PC
		_say(peer, CozyWorld.NO_LEAVE)
		return
	if held(peer).is_empty() or not Game.seat_of(peer).is_empty():
		return
	if not _in_reach(peer, pos, REACH_PUT + 1.0):
		_say(peer, "Too far away - walk closer.")
		return
	if not _spot_free(pos, ItemsDefs.foot(String(held(peer)[0]))):
		_say(peer, "Something is already lying there - pick a spot beside it.")
		return
	_put_down(peer, pos, clampf(float(args[1]), -7.0, 7.0), false, pos.y + 0.3)


static func _put_down(peer: int, spot: Vector3, yaw: float, join: bool, from_y: float) -> bool:
	var h := held(peer)
	var kind := String(h[0])
	var qty := int(h[1])
	var data := int(h[2])
	var row := ItemsDefs.row(kind)
	var joins := join and bool(row.get("counted", true)) and ItemsDefs.pile_max(kind) > 1 and _pile_near(Vector3(spot.x, from_y, spot.z), kind, data, SNAP) > 0
	if not joins and rows.size() >= MAX_ROWS:
		_say(peer, "There are too many loose things lying around (%d). Pile some up, store them or sell them first." % MAX_ROWS)
		return false
	var before := 0
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		before += int(rows[id][I_QTY]) if String(rows[id][I_WHERE]) == "" else 0
	var ids := _lay_down(kind, qty, Vector3(spot.x, from_y, spot.z), yaw, data, join, true)
	var after := 0
	for id: int in (by_kind.get(kind, {}) as Dictionary):
		after += int(rows[id][I_QTY]) if String(rows[id][I_WHERE]) == "" else 0
	var left := qty - (after - before)
	Game._set_carry(peer, "" if left <= 0 else ItemsDefs.to_carry(kind, left, data))
	var nm := Net.player_name(peer) if Game.is_inside_tree() else ""
	for id: Variant in ids:
		if not joins and rows.has(int(id)):
			from[int(id)] = [nm, Time.get_ticks_msec() + FROM_MSEC]
	_send(ids, "" if joins else nm)
	if joins and not ids.is_empty() and rows.has(int(ids[ids.size() - 1])):
		var pr: Array = rows[int(ids[ids.size() - 1])]
		_say(peer, "Added to the pile: %s (room for %d)." % [ItemsDefs.text(kind, int(pr[I_QTY]), data), ItemsDefs.pile_max(kind)])
	return true


## E on a thing with free hands (or with some of the same kind and room for more): take one hand-load.
static func take(peer: int, id: int) -> bool:
	if not _is_host() or id <= 0:
		return false
	if not rows.has(id):
		_say(peer, "Somebody else got it first.")
		return false
	var r: Array = rows[id]
	if String(r[I_WHERE]) != "":
		return false
	if not Game.seat_of(peer).is_empty():
		return false
	if not _in_reach(peer, _row_pos(r), REACH):
		_say(peer, "Too far away - walk closer.")
		return false
	var kind := String(r[I_KIND])
	var data := int(r[I_DATA])
	if not ItemsDefs.known(kind) or bool(ItemsDefs.row(kind).get("fixed", false)):
		return false
	var hm := ItemsDefs.hand_max(kind)
	var h := held(peer)
	var have := 0
	if not h.is_empty():
		if String(h[0]) != kind or int(h[2]) != data or int(h[1]) >= hm:
			_say(peer, "Your hands are full. X sets down what you hold.")
			return false
		have = int(h[1])
	var n := mini(int(r[I_QTY]), hm - have)
	_take_from(id, n)
	Game._set_carry(peer, ItemsDefs.to_carry(kind, have + n, data))
	_send([id])
	return true


## E on a pile while you hold the same kind: your load goes onto the pile.
static func add(peer: int, id: int) -> bool:
	if not _is_host() or id <= 0 or not rows.has(id):
		return false
	var r: Array = rows[id]
	var h := held(peer)
	var kind := String(r[I_KIND])
	if h.is_empty() or String(r[I_WHERE]) != "" or String(h[0]) != kind or int(h[2]) != int(r[I_DATA]):
		return false
	if not bool(ItemsDefs.row(kind).get("counted", true)):
		return false
	if not _in_reach(peer, _row_pos(r), REACH):
		_say(peer, "Too far away - walk closer.")
		return false
	var pm := ItemsDefs.pile_max(kind)
	var n := mini(int(h[1]), pm - int(r[I_QTY]))
	if n <= 0:
		_say(peer, "This pile is full (%d). Start a new one next to it (X)." % pm)
		return false
	_touch(r)
	r[I_QTY] = int(r[I_QTY]) + n
	var left := int(h[1]) - n
	Game._set_carry(peer, "" if left <= 0 else ItemsDefs.to_carry(kind, left, int(h[2])))
	_send([id])
	return true


static func _bp_write(peer: int, items: Array) -> void:
	if not Game.backpacks.has(peer):
		Game.backpacks[peer] = {"cap": Game.backpack_cap(peer), "items": []}
	Game.backpacks[peer].items = items
	Game._send_backpack(peer)


## Z with a small thing in the hands: it goes into the backpack, topping up a stack of the same kind first.
## What does not fit stays in the hands. false = nothing fitted at all.
static func stash_small(peer: int) -> bool:
	var h := held(peer)
	if h.is_empty() or not ItemsDefs.is_small(String(h[0])) or not String(Game.carry.get(peer, "")).begins_with("item:"):
		return false
	var kind := String(h[0])
	var data := int(h[2])
	var stack := ItemsDefs.hand_max(kind)
	var items: Array = (Game.backpack_items(peer) as Array).duplicate()
	var cap := Game.backpack_cap(peer)
	var left := int(h[1])
	for i in items.size():
		var b := ItemsDefs.from_carry(String(items[i]))
		if left > 0 and not b.is_empty() and String(items[i]).begins_with("item:") and String(b[0]) == kind and int(b[2]) == data and int(b[1]) < stack:
			var n := mini(left, stack - int(b[1]))
			items[i] = ItemsDefs.to_carry(kind, int(b[1]) + n, data)
			left -= n
	while left > 0 and items.size() < cap:
		var n2 := mini(left, stack)
		items.append(ItemsDefs.to_carry(kind, n2, data))
		left -= n2
	if left == int(h[1]):
		return false
	_bp_write(peer, items)
	Game._set_carry(peer, "" if left <= 0 else ItemsDefs.to_carry(kind, left, data))
	return true


## Small things: into the backpack (topping up a stack first), then the hands. All of it or nothing.
## dry = only say whether it would fit.
static func _give_small(peer: int, kind: String, qty: int, data: int, dry: bool = false) -> bool:
	var stack := ItemsDefs.hand_max(kind)
	var items: Array = (Game.backpack_items(peer) as Array).duplicate()
	var cap := Game.backpack_cap(peer)
	var left := qty
	for i in items.size():
		if left <= 0:
			break
		var b := ItemsDefs.from_carry(String(items[i]))
		if not b.is_empty() and String(items[i]).begins_with("item:") and String(b[0]) == kind and int(b[2]) == data and int(b[1]) < stack:
			var n := mini(left, stack - int(b[1]))
			items[i] = ItemsDefs.to_carry(kind, int(b[1]) + n, data)
			left -= n
	while left > 0 and items.size() < cap:
		var n2 := mini(left, stack)
		items.append(ItemsDefs.to_carry(kind, n2, data))
		left -= n2
	var h := held(peer)
	var hand_new := ""
	if left > 0:
		var have := 0
		if not h.is_empty():
			if String(h[0]) != kind or int(h[2]) != data or not String(Game.carry.get(peer, "")).begins_with("item:"):
				return false
			have = int(h[1])
		if have + left > stack:
			return false
		hand_new = ItemsDefs.to_carry(kind, have + left, data)
	if dry:
		return true
	if cap > 0 and items != Game.backpack_items(peer):
		_bp_write(peer, items)
	if hand_new != "":
		Game._set_carry(peer, hand_new)
	return true


# ------------------------------------------------------------------ vehicle beds and trailers (host)
## How many item slots a vehicle has (the hauling seat knows; a trailer is asked by its own name).
static func slots_of(vname: String) -> int:
	return maxi(0, HaulExt.slots(vname)) if HaulExt.ON else maxi(0, Game._cargo_cap(vname))


## Which slots of a vehicle are taken: slot number -> item id (a heavy thing takes its slot and the next one).
static func slot_map(vname: String) -> Dictionary:
	var m := {}
	for id: int in (by_veh.get(vname, {}) as Dictionary):
		var r: Array = rows[id]
		var s := int(String(r[I_WHERE]).get_slice(":", 2))
		for extra in maxi(1, int(ItemsDefs.row(String(r[I_KIND])).get("slots", 1))):
			m[s + extra] = id
	return m


static func slots_used(vname: String) -> int:
	return slot_map(vname).size()


## The ids riding in a vehicle, lowest slot first.
static func bed_ids(vname: String) -> Array:
	var ids: Array = (by_veh.get(vname, {}) as Dictionary).keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return int(String(rows[a][I_WHERE]).get_slice(":", 2)) < int(String(rows[b][I_WHERE]).get_slice(":", 2)))
	return ids


static func _near_vehicle(peer: int, vname: String) -> bool:
	if _test_pos.has(peer):
		return true
	var v: Node3D = Game._vehicle_node(vname) if Game.is_inside_tree() else null
	return v != null and _in_reach(peer, v.global_position, REACH_CAR)


## E at a pickup bed or trailer with something in the hands: it goes into a slot (topping up a slot of the
## same kind first). What does not fit stays in the hands.
static func load_bed(peer: int, vname: String) -> bool:
	if not _is_host() or not Game._vehicle_exists(vname):
		return false
	var h := held(peer)
	if h.is_empty():
		return false
	if not _near_vehicle(peer, vname):
		_say(peer, "Too far away - walk closer.")
		return false
	var total := slots_of(vname)
	if total <= 0:
		_say(peer, "This vehicle has no room for things.")
		return false
	var kind := String(h[0])
	var data := int(h[2])
	var row := ItemsDefs.row(kind)
	var counted := bool(row.get("counted", true))
	var per := int(row.get("slot", 1)) if counted else 999
	var need := maxi(1, int(row.get("slots", 1)))
	var left := int(h[1])
	var changed: Array = []
	if counted and per > 1:
		for id: int in bed_ids(vname):
			var r: Array = rows[id]
			if left > 0 and String(r[I_KIND]) == kind and int(r[I_DATA]) == data and int(r[I_QTY]) < per:
				var n := mini(left, per - int(r[I_QTY]))
				_touch(r)
				r[I_QTY] = int(r[I_QTY]) + n
				left -= n
				changed.append(id)
	var m := slot_map(vname)
	while left > 0:
		var s := -1
		for cand in range(0, total - need + 1):
			var free := true
			for extra in need:
				if m.has(cand + extra):
					free = false
			if free:
				s = cand
				break
		if s < 0:
			break
		var n2 := mini(left, per) if counted else left
		var nid := _new(kind, n2, Vector3.ZERO, 0.0, "v:%s:%d" % [vname, s], data)
		for extra in need:
			m[s + extra] = nid
		left -= n2
		changed.append(nid)
	if left == int(h[1]):
		_say(peer, "It is full (%d of %d slots). Unload something first, or take a bigger vehicle or a trailer." % [m.size(), total])
		return false
	Game._set_carry(peer, "" if left <= 0 else ItemsDefs.to_carry(kind, left, data))
	_send(changed)
	if left > 0:
		_say(peer, "Full now (%d of %d slots) - you keep %s." % [m.size(), total, ItemsDefs.text(kind, left, data)])
	return true


## E at the back of a loaded vehicle with free hands: one hand-load comes out (the last thing loaded first).
static func unload(peer: int, vname: String) -> bool:
	if not _is_host():
		return false
	var ids := bed_ids(vname)
	if ids.is_empty():
		return false
	if not _near_vehicle(peer, vname):
		_say(peer, "Too far away - walk closer.")
		return false
	if not Game.seat_of(peer).is_empty():
		return false
	if not held(peer).is_empty():
		_say(peer, "Your hands are full. X sets down what you hold.")
		return false
	var id := int(ids[ids.size() - 1])
	var r: Array = rows[id]
	var kind := String(r[I_KIND])
	var data := int(r[I_DATA])
	var n := mini(int(r[I_QTY]), maxi(1, ItemsDefs.hand_max(kind)))
	_take_from(id, n)
	Game._set_carry(peer, ItemsDefs.to_carry(kind, n, data))
	_send([id])
	return true


## Hold E at the tailgate: the whole load is set down as piles behind the vehicle. Returns how many slots emptied.
static func unload_all(peer: int, vname: String) -> int:
	if not _is_host():
		return 0
	var ids := bed_ids(vname)
	if ids.is_empty() or not _near_vehicle(peer, vname):
		return 0
	var spot := Vector3.ZERO
	var yaw := 0.0
	var v: Node3D = Game._vehicle_node(vname) if Game.is_inside_tree() and not _test_pos.has(peer) else null
	if v != null:
		var back := 3.4
		if v.has_method("cargo_bed"):
			var bed: Dictionary = v.cargo_bed()
			back = float((bed.get("pos", Vector3(0, 1, 1)) as Vector3).z) + float((bed.get("size", Vector2(1.5, 1.5)) as Vector2).y) * 0.5 + 1.5
		spot = v.global_position + v.global_transform.basis.z.normalized() * back
		yaw = v.global_rotation.y
	else:
		var at := _peer_at(peer)
		if at.is_empty():
			return 0
		spot = at[0]
	var changed: Array = []
	var done := 0
	for idv: Variant in ids:
		var id := int(idv)
		var r: Array = rows[id]
		var world_rows := rows.size() - 1
		if world_rows >= MAX_ROWS:
			break
		var kind := String(r[I_KIND])
		var qty := int(r[I_QTY])
		var data := int(r[I_DATA])
		_del(id)
		changed.append(id)
		changed.append_array(_lay_down(kind, qty, spot, yaw, data, true, true))
		done += 1
	_send(changed)
	if done > 0:
		_say(peer, "Unloaded - it all lies behind the vehicle now." if done == ids.size() else "Unloaded what there was room for on the ground.")
	return done


## How many things in a vehicle's load the ranch storage would take (planks, stone, feed ... - not crates,
## which the old unloading handles, and not buckets or furniture).
static func storable_load(vname: String) -> int:
	var n := 0
	for id: int in (by_veh.get(vname, {}) as Dictionary):
		var kind := String(rows[id][I_KIND])
		if not kind.begins_with("c:") and storable(kind) != "":
			n += int(rows[id][I_QTY])
	return n


## Host: the loose storable things of a vehicle's load go into the ranch storage. Returns how many.
static func bed_to_storage(vname: String) -> int:
	if not _is_host():
		return 0
	var n := 0
	var gone: Array = []
	for id: int in (by_veh.get(vname, {}) as Dictionary).keys():
		var kind := String(rows[id][I_KIND])
		if kind.begins_with("c:") or storable(kind) == "":
			continue
		var q := int(rows[id][I_QTY])
		Game.inventory[kind] = int(Game.inventory.get(kind, 0)) + q
		n += q
		_del(id)
		gone.append(id)
	if n > 0:
		Game._mark("econ")
	_send(gone)
	return n


## Host only, for the hauling seat: a vehicle is sold or removed - what it carried is set down at pos.
static func vehicle_gone(vname: String, pos: Vector3) -> void:
	if not _is_host():
		return
	var changed: Array = []
	for idv: Variant in bed_ids(vname):
		var r: Array = rows[int(idv)]
		var kind := String(r[I_KIND])
		var qty := int(r[I_QTY])
		var data := int(r[I_DATA])
		_del(int(idv))
		changed.append(int(idv))
		changed.append_array(_lay_down(kind, qty, pos, 0.0, data, true, true))
	_send(changed)


# ------------------------------------------------------------------ hand-over, carrying together, storage (host)
static func _apart(a: int, b: int) -> float:
	var pa := _peer_at(a)
	var pb := _peer_at(b)
	return (pa[0] as Vector3).distance_to(pb[0]) if not pa.is_empty() and not pb.is_empty() else 1e9


static func _name(peer: int) -> String:
	return Net.player_name(peer) if Game.is_inside_tree() else "Player %d" % peer


## Could this player take that right now? (hand things: free hands; small things: backpack or hands)
static func can_take(peer: int, kind: String, qty: int, data: int) -> bool:
	if ItemsDefs.is_small(kind):
		return _give_small(peer, kind, qty, data, true)
	return String(Game.carry.get(peer, "")) == ""


## G on a friend: offer what you hold. It changes hands when the friend presses E within five seconds.
static func offer(peer: int, target: int) -> bool:
	if not _is_host() or target == peer or target <= 0:
		return false
	var h := held(peer)
	if h.is_empty():
		return false
	if _apart(peer, target) > REACH_GIVE + LAG:
		_say(peer, "Stand next to your friend to hand it over.")
		return false
	if not can_take(target, String(h[0]), int(h[1]), int(h[2])):
		_say(peer, "%s has no free hands for it." % _name(target))
		return false
	_send_note(["offer", peer, target, String(Game.carry.get(peer, ""))])
	_say(peer, "Offered to %s - it is theirs when they press E." % _name(target))
	_say(target, "%s offers you %s - press E to take it." % [_name(peer), ItemsDefs.text(String(h[0]), int(h[1]), int(h[2]), "the")])
	return true


## E after an offer: the thing changes hands (small things go into the backpack when there is room).
static func accept(peer: int) -> bool:
	if not _is_host():
		return false
	var o: Array = offers.get(peer, [])
	if o.size() != 3:
		return false
	var giver := int(o[0])
	var word := String(o[1])
	_send_note(["offer", 0, peer, ""])
	if Time.get_ticks_msec() > int(o[2]) + 1500 or String(Game.carry.get(giver, "")) != word or _apart(peer, giver) > REACH_GIVE + LAG + 1.0:
		_say(peer, "Too late - ask your friend to offer it again (G).")
		return false
	var h := ItemsDefs.from_carry(word)
	if h.is_empty():
		return false
	if ItemsDefs.is_small(String(h[0])):
		if not _give_small(peer, String(h[0]), int(h[1]), int(h[2])):
			_say(peer, "Your hands and backpack are full.")
			return false
	else:
		if String(Game.carry.get(peer, "")) != "":
			_say(peer, "Your hands are full. X sets down what you hold.")
			return false
		Game._set_carry(peer, word)
	Game._set_carry(giver, "")
	_say(giver, "%s took %s." % [_name(peer), ItemsDefs.text(String(h[0]), int(h[1]), int(h[2]), "the")])
	return true


## Any PC: who helps this player carry his heavy thing (0 = nobody).
static func helper_of(carrier: int) -> int:
	var w := "help:%d" % carrier
	for k: Variant in Game.carry:
		if String(Game.carry[k]) == w:
			return int(k)
	return 0


## E on a friend who pushes a heavy thing alone: you take the other end and it is carried at walking speed.
static func help(peer: int, carrier: int) -> bool:
	if not _is_host() or peer == carrier:
		return false
	var h := held(carrier)
	if h.is_empty() or not ItemsDefs.is_heavy(String(h[0])):
		return false
	if String(Game.carry.get(peer, "")) != "":
		_say(peer, "Your hands are full. X sets down what you hold.")
		return false
	if helper_of(carrier) != 0:
		_say(peer, "Somebody is helping already.")
		return false
	if _apart(peer, carrier) > 3.0 + LAG:
		_say(peer, "Too far away - walk closer.")
		return false
	Game._set_carry(peer, "help:%d" % carrier)
	return true


## Host: the hands of a player changed - a helper whose friend no longer holds the heavy thing lets go.
static func on_carry_changed(peer: int, item: String) -> void:
	if not _is_host():
		return
	var hp := helper_of(peer)
	if hp == 0:
		return
	var h := ItemsDefs.from_carry(item)
	if h.is_empty() or not ItemsDefs.is_heavy(String(h[0])):
		Game._set_carry(hp, "")


## The word the ranch storage counts a kind under ("" = it does not go into the storage: a bucket, a lantern).
static func storable(kind: String) -> String:
	if kind.begins_with("c:"):
		return kind.substr(2)
	if kind.begins_with("f_") or kind.begins_with("food:"):
		return ""
	return kind if Defs.ITEMS.has(kind) else ""


## Is pos at a storage door: the barn, or a chest / pantry / cold box (a placed thing whose kind says storage)?
static func near_storage(pos: Vector3) -> bool:
	for sid: String in ["parking", "barn_site"]:
		if Spots.has(sid):
			var b := Spots.at(sid)
			if Vector2(b.x - pos.x, b.z - pos.z).length() <= 12.0:
				return true
	for id: int in rows:
		var r: Array = rows[id]
		if String(r[I_WHERE]) == "" and _d2(r, pos) <= 3.5 * 3.5 and bool(ItemsDefs.row(String(r[I_KIND])).get("storage", false)):
			return true
	return false


## E at a storage door with a load: it goes into the ranch storage (one shared pool).
static func store(peer: int) -> bool:
	if not _is_host():
		return false
	var h := held(peer)
	if h.is_empty():
		return false
	var key := storable(String(h[0]))
	if key == "":
		_say(peer, "That does not go into the storage - set it down where you like (X).")
		return false
	var at := _peer_at(peer)
	if at.is_empty() or not near_storage(at[0]):
		_say(peer, "Bring it to a storage door: the barn, a chest or a pantry.")
		return false
	Game.inventory[key] = int(Game.inventory.get(key, 0)) + int(h[1])
	Game._mark("econ")
	Game._set_carry(peer, "")
	_say(peer, "Put %s into the ranch storage (%d there now)." % [ItemsDefs.text(String(h[0]), int(h[1]), int(h[2])), int(Game.inventory[key])])
	return true


## Host: take n of something out of the ranch storage as a real thing in the hands or the backpack of a player.
## false = the storage has fewer, or the player cannot hold it (nothing changes then).
static func take_stored(peer: int, kind: String, n: int) -> bool:
	if not _is_host() or n <= 0 or int(Game.inventory.get(kind, 0)) < n or not ItemsDefs.known(kind):
		return false
	if not give(peer, kind, n):
		return false
	Game.inventory[kind] = int(Game.inventory[kind]) - n
	Game._mark("econ")
	return true


## A player left the game with something in the hands: it is set down where he stood, so nothing is lost.
static func on_peer_left(peer: int) -> void:
	if not _is_host():
		return
	var h := held(peer)
	if h.is_empty():
		return
	var at := _peer_at(peer)
	if at.is_empty():
		at = _last_at.get(peer, [])
	var p: Vector3 = at[0] if not at.is_empty() else Spots.at("parking")
	_send(_lay_down(String(h[0]), int(h[1]), p, float(at[1]) if not at.is_empty() else 0.0, int(h[2]), true, true))
	_last_at.erase(peer)


## Saving: what the players hold right now is written as things lying at their feet (hands are never saved).
static func save_held(d: Dictionary) -> void:
	var ext: Variant = d.get("ext")
	if not (ext is Dictionary) or Game.carry.is_empty():
		return
	var st: Dictionary = ((ext as Dictionary).get("items", {}) as Dictionary).duplicate(true)
	var k: Dictionary = st.get("k", {})
	var nid := int(st.get("next", next_id))
	for peer: Variant in Game.carry:
		var h := held(int(peer))
		var at := _peer_at(int(peer))
		if h.is_empty() or at.is_empty():
			continue
		var kind := String(h[0])
		var a: PackedInt32Array = k.get(kind, PackedInt32Array())
		var p: Vector3 = at[0]
		a.append_array(PackedInt32Array([nid, int(h[1]), roundi(p.x * 100.0), roundi(MapBuilder.height(p.x, p.z) * 100.0) if absf(p.y - MapBuilder.height(p.x, p.z)) < 0.6 else roundi(p.y * 100.0), roundi(p.z * 100.0), roundi(float(at[1]) * 1000.0), 0, int(h[2])]))
		k[kind] = a
		nid += 1
	st["k"] = k
	st["next"] = nid
	(ext as Dictionary)["items"] = st


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)

static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if root.get_node_or_null("ItemsWorld") == null:
		var h := ItemsWorld.new()
		h.name = "ItemsWorld"
		root.add_child(h)


## Host only. Request names start with "items_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	_note_at(peer)
	match action:
		"items_drop":
			drop(peer)
		"items_put":
			_put(peer, args)
		"items_take":
			take(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"items_add":
			add(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"items_load":
			load_bed(peer, Game._str_arg(args, 0))
		"items_unload":
			unload(peer, Game._str_arg(args, 0))
		"items_unload_all":
			unload_all(peer, Game._str_arg(args, 0))
		"items_give":
			offer(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"items_accept":
			accept(peer)
		"items_help":
			help(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"items_store":
			store(peer)
		"items_fetch":
			var at := _peer_at(peer)
			if not at.is_empty() and near_storage(at[0]):
				take_stored(peer, Game._str_arg(args, 0), Game._int_arg(args, 1, 1, 99))
	return true   # every items_ word is ours; unknown ones are ignored


## Saved and sent to late joiners: every row as eight whole numbers under its kind
## (id, qty, x cm, y cm, z cm, yaw in thousandths, where, data; where = 0 in the world, else
## (vehicle number in "veh" + 1) * 256 + slot).
static func state() -> Dictionary:
	var veh: Array = []
	var k: Dictionary = {}
	for id: int in rows:
		var r: Array = rows[id]
		var w := 0
		var where := String(r[I_WHERE])
		if where != "":
			var vn := where.get_slice(":", 1)
			var vi := veh.find(vn)
			if vi < 0:
				veh.append(vn)
				vi = veh.size() - 1
			w = ((vi + 1) << 8) | clampi(int(where.get_slice(":", 2)), 0, 255)
		var kind := String(r[I_KIND])
		var a: PackedInt32Array = k.get(kind, PackedInt32Array())
		a.append_array(PackedInt32Array([id, int(r[I_QTY]), roundi(float(r[I_X]) * 100.0), roundi(float(r[I_Y]) * 100.0), roundi(float(r[I_Z]) * 100.0),
			roundi(float(r[I_YAW]) * 1000.0), w, int(r[I_DATA])]))
		k[kind] = a
	return {"v": STATE_V, "next": next_id, "veh": veh, "k": k}


## Take a state from a save file or from the host. {} means a brand-new game: nothing lies around.
static func apply_state(d: Dictionary) -> void:
	for id: int in rows:
		_touch(rows[id])
	rows = {}
	by_kind = {}
	by_veh = {}
	from = {}
	offers = {}
	next_id = 1
	var veh: Array = []
	if d.get("veh") is Array:
		for v: Variant in (d.veh as Array):
			veh.append(String(v).substr(0, 16) if v is String else "")
	var kv: Variant = d.get("k")
	var top := 0
	if kv is Dictionary:
		for kind: Variant in (kv as Dictionary):
			if not (kind is String) or not _kind_word_ok(String(kind)):
				continue   # not a thing this game can know: dropped
			var av: Variant = (kv as Dictionary)[kind]
			var nums: Array = []
			if av is PackedInt32Array:
				nums = Array(av as PackedInt32Array)
			elif av is PackedInt64Array:
				nums = Array(av as PackedInt64Array)
			elif av is PackedFloat64Array:
				nums = Array(av as PackedFloat64Array)
			elif av is Array:
				nums = av
			else:
				continue
			for i in range(0, nums.size() - 7, 8):
				var ok := true
				for j in 8:
					if not (nums[i + j] is int or nums[i + j] is float) or not is_finite(float(nums[i + j])):
						ok = false
				if not ok or rows.size() >= MAX_ROWS + 200:
					continue
				var id := int(nums[i])
				var qty := int(nums[i + 1])
				var w := int(nums[i + 6])
				var where := ""
				if w != 0:
					var vi := (w >> 8) - 1
					if vi < 0 or vi >= veh.size() or String(veh[vi]) == "":
						continue
					where = "v:%s:%d" % [String(veh[vi]), w & 255]
					if not _where_ok(where):
						continue
				if id < 1 or id > 0x7FFFFFFF or rows.has(id) or qty < 1 or qty > 999:
					continue
				_put_row([id, String(kind), qty, clampf(float(nums[i + 2]) * 0.01, -1e5, 1e5), clampf(float(nums[i + 3]) * 0.01, -1e4, 1e4),
					clampf(float(nums[i + 4]) * 0.01, -1e5, 1e5), clampf(float(nums[i + 5]) * 0.001, -7.0, 7.0), where, int(nums[i + 7])])
				top = maxi(top, id)
	var nv: Variant = d.get("next", 1)
	next_id = maxi(top + 1, int(nv) if (nv is int or nv is float) else 1)
	if hub != null and is_instance_valid(hub):
		hub._mute = true
	_show()


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	return ItemsTests.run()


## `--shot ext_items...`
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await ItemsShots.run(mode, main, player)
