class_name OrdersNet
extends Node3D
## Orders and selling in the world (orders package of the social seat). One node per world, fixed name
## "OrdersNet", built on every PC by OrdersExt.build: the shops' buying doors (a marked bay with a sign: walk
## up or park there, E sells the whole load - hands, backpack, the vehicle's bed and its trailer - for the
## shop's full price), the paper receipt, and the order board (at the post office; a stand-in by the ranch
## mailbox in the test yard). The HOST decides every sale and every order (OrdersExt.handle).

static var inst: OrdersNet = null

const DOOR_REACH := 3.2          # walk-up reach of a buying door (E)
const DOOR_VEHICLE_M := 16.0     # a ranch vehicle parked this close to the door is sold from too
const BOARD_REACH := 2.6
const LAG := 2.0

var doors: Array = []            # [[shop, Vector3 door, float sign yaw], ...] (same order on every PC)
var board_pos := Vector3.INF
var _ui: OrdersUi
var _day_t := 0.0


func setup(root: Node3D) -> void:
	name = "OrdersNet"
	inst = self
	root.add_child(self)
	doors = door_list()
	for i in doors.size():
		var d: Array = doors[i]
		_door_sign(d[0], d[1], d[2])
		Interactable.make(self, (d[1] as Vector3) + Vector3(0, 1.0, 0), DOOR_REACH, _door_prompt.bind(i), _door_press.bind(i), "BuyingDoor_%s" % d[0])
	# The Honest Cut's door: the hunt seat sells there (HuntTable); here only the same bay and board as every
	# buying door, without the shop's name (it is on the board over the shop door and on the pylon)
	if MapPlan.on() and not Settings.cl_yard and not MapPlan.place("butcher").is_empty():
		var bd := MapPlan.buying_door("butcher")
		if bd != Vector3.ZERO:
			var bay := MapPlan.buying_bay("butcher")
			var to := bay.origin - bd
			_door_sign("butcher", bd, atan2(to.x, to.z) if Vector2(to.x, to.z).length() > 0.5 else 0.0, false)
	board_pos = board_spot()
	if board_pos.is_finite():
		_board(board_pos)
		Interactable.make(self, board_pos + Vector3(0, 1.0, 0), BOARD_REACH, _board_prompt, _board_press, "OrderBoardUse")
	_ui = OrdersUi.new()
	add_child(_ui)


## Where the buying doors stand: the new map's planned doors; in the test yard (and on today's map) one
## stand-in FreshMart door by the ranch parking, so a pickup load can be sold there.
static func door_list() -> Array:
	var out: Array = []
	if MapPlan.on() and not Settings.cl_yard:
		for place: String in OrdersData.PLACE_SHOP:
			var d := MapPlan.buying_door(place)
			if d == Vector3.ZERO:
				continue
			var bay := MapPlan.buying_bay(place)
			var to := bay.origin - d
			var yaw := atan2(to.x, to.z) if bay != Transform3D.IDENTITY and Vector2(to.x, to.z).length() > 0.5 else 0.0
			out.append([OrdersData.PLACE_SHOP[place], d, yaw])
		return out
	if Spots.has("parking"):
		var p := Spots.at("parking") + Vector3(7.0, 0.0, -3.0)
		out.append(["market", Vector3(p.x, ItemsExt.ground_y(p.x, p.z, p.y + 4.0), p.z), PI * 0.5])
	return out


static func board_spot() -> Vector3:
	if MapPlan.on() and not Settings.cl_yard and Spots.has("post_board"):
		return Spots.at("post_board")
	if Spots.has("mailbox"):
		var p := Spots.at("mailbox") + Vector3(-2.6, 0.0, 2.2)
		return Vector3(p.x, ItemsExt.ground_y(p.x, p.z, p.y + 4.0), p.z)
	return Vector3.INF


# ======================================================================== the look

func _door_sign(shop: String, at: Vector3, yaw: float, named: bool = true) -> void:
	var g := Node3D.new()
	g.name = "DoorSign_" + shop
	add_child(g)
	g.global_position = at
	g.rotation.y = yaw
	var st := Props.vc_begin()
	# the painted bay on the ground: a cream frame and a gold stripe at the front
	for s: float in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.18, 0.03, 3.4), Transform3D(Basis(), Vector3(s * 1.7, 0.02, 0.4)), Color("#efe2c4"))
	Props.vc_box(st, Vector3(3.58, 0.03, 0.18), Transform3D(Basis(), Vector3(0, 0.02, -1.3)), Color("#efe2c4"))
	Props.vc_box(st, Vector3(3.58, 0.03, 0.3), Transform3D(Basis(), Vector3(0, 0.02, 2.1)), Color("#d9962b"))
	# the post and the board
	Props.vc_box(st, Vector3(0.14, 2.3, 0.14), Transform3D(Basis(), Vector3(-1.95, 1.15, -1.3)), Color("#5b3a28"))
	Props.vc_box(st, Vector3(1.5, 1.05, 0.08), Transform3D(Basis(), Vector3(-1.95, 1.75, -1.3)), Color("#2b2522"))
	Props.vc_box(st, Vector3(1.6, 1.15, 0.05), Transform3D(Basis(), Vector3(-1.95, 1.75, -1.34)), Color("#d9962b"))
	Props.vc_box(st, Vector3(0.9, 0.22, 0.1), Transform3D(Basis(), Vector3(-1.95, 2.42, -1.3)), Color("#efe2c4"))
	# a crate stack by the door: this is where goods go in
	Props.vc_box(st, Vector3(0.6, 0.42, 0.6), Transform3D(Basis(Vector3.UP, 0.2), Vector3(1.95, 0.21, -1.4)), Color("#b98a5a"))
	Props.vc_box(st, Vector3(0.6, 0.42, 0.6), Transform3D(Basis(Vector3.UP, -0.1), Vector3(1.95, 0.63, -1.38)), Color("#a87a4c"))
	Props.vc_commit(st, g, 0.6, 120.0)
	Props.collider_box(Vector3(0.2, 2.3, 0.2), Transform3D(Basis(), Vector3(-1.95, 1.15, -1.3)), g)
	var short := OrdersData.shop_name(shop).replace(" Supermarket", "")
	var l := SocialBoxBuild._label(g, ("%s\nbuys %s" % [short, OrdersData.blurb(shop)]) if named else ("we buy\n%s" % OrdersData.blurb(shop)), Vector3(-1.95, 1.72, -1.24), 0.0, 28, Color("#f6ecda"))
	l.outline_size = 0
	l.width = 230.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.visibility_range_end = 40.0
	var top := SocialBoxBuild._label(g, "BUYING DOOR", Vector3(-1.95, 2.42, -1.23), 0.0, 22, Color("#3b2a20"))
	top.outline_size = 0


func _board(at: Vector3) -> void:
	var g := Node3D.new()
	g.name = "OrderBoard"
	add_child(g)
	g.global_position = at
	var st := Props.vc_begin()
	for s: float in [-0.75, 0.75]:
		Props.vc_box(st, Vector3(0.12, 2.0, 0.12), Transform3D(Basis(), Vector3(s, 1.0, 0)), Color("#5b3a28"))
	Props.vc_box(st, Vector3(1.7, 1.1, 0.08), Transform3D(Basis(), Vector3(0, 1.4, 0)), Color("#9c6f45"))
	Props.vc_box(st, Vector3(1.9, 0.14, 0.3), Transform3D(Basis(), Vector3(0, 2.05, 0)), Color("#4c4f5a"))
	# three paper notes pinned to it
	for i in 3:
		Props.vc_box(st, Vector3(0.42, 0.52, 0.02), Transform3D(Basis(Vector3.BACK, 0.06 * float(i - 1)), Vector3(-0.5 + 0.5 * float(i), 1.42, 0.05)), Color("#f6ecda"))
		Props.vc_box(st, Vector3(0.05, 0.05, 0.03), Transform3D(Basis(), Vector3(-0.5 + 0.5 * float(i), 1.64, 0.07)), Color("#c4513a"))
	Props.vc_commit(st, g, 0.6, 120.0)
	Props.collider_box(Vector3(1.8, 2.0, 0.3), Transform3D(Basis(), Vector3(0, 1.0, 0)), g)
	var l := SocialBoxBuild._label(g, "ORDER BOARD", Vector3(0, 2.05, 0.17), 0.0, 26, Color("#f6ecda"))
	l.outline_size = 0


# ======================================================================== prompts

## What this player would sell at door i right now: {kind: qty} (hands, backpack, the vehicle at the door).
func offer(peer: int, i: int) -> Dictionary:
	var out := {}
	if i < 0 or i >= doors.size():
		return out
	var kinds := OrdersData.buys(String(doors[i][0]))
	_add_goods(out, peer, vehicle_at(doors[i][1]), kinds)
	return out


static func _add_goods(out: Dictionary, peer: int, vname: String, kinds: Array) -> void:
	var h := ItemsExt.held(peer)
	if not h.is_empty():
		_count(out, String(h[0]), int(h[1]), kinds)
	for b: Variant in Game.backpack_items(peer):
		var c := ItemsDefs.from_carry(String(b))
		if not c.is_empty():
			_count(out, String(c[0]), int(c[1]), kinds)
	if vname != "":
		for row: Variant in ItemsExt.load_of(vname):
			_count(out, String(row[0]), int(row[1]), kinds)


static func _count(out: Dictionary, kind: String, n: int, kinds: Array) -> void:
	var k := kind.substr(2) if kind.begins_with("c:") else kind
	if kinds.has(k):
		out[k] = int(out.get(k, 0)) + n


## The ranch vehicle parked nearest a spot (within DOOR_VEHICLE_M), or "".
static func vehicle_at(pos: Vector3) -> String:
	var best := ""
	var bd := DOOR_VEHICLE_M
	for vv: Variant in Game.vehicles:
		var vname := String((vv as Dictionary).get("name", ""))
		if String((vv as Dictionary).get("type", "")).begins_with("trailer"):
			continue
		var vn := Game._vehicle_node(vname)
		if vn == null:
			continue
		var d := vn.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = vname
	return best


func _door_prompt(p: Node, i: int) -> String:
	var pl := p as Player
	if pl == null:
		return ""
	var shop := String(doors[i][0])
	var got := offer(pl.peer_id, i)
	if got.is_empty():
		return "%s buys %s - nothing of that on you or in your vehicle" % [OrdersData.shop_name(shop), _takes(shop)]
	var sum := 0
	for k: Variant in got:
		sum += OrdersData.price(String(k), shop, Game.day) * int(got[k])
	return "E - sell %s to %s for %s" % [OrdersData.goods_text(got), OrdersData.shop_name(shop), Defs.money(sum)]


static func _takes(shop: String) -> String:
	return OrdersData.blurb(shop)


func _door_press(p: Node, i: int) -> void:
	var pl := p as Player
	if pl and pl.is_local:
		Game.request("orders_sell", [i])


func _board_prompt(p: Node) -> String:
	var open := 0
	for r: Variant in OrdersExt.rows:
		if String((r as Dictionary).get("state", "")) == "open":
			open += 1
	return "E - order board (%d open order%s)" % [open, "" if open == 1 else "s"] if p is Player else ""


func _board_press(p: Node) -> void:
	var pl := p as Player
	if pl and pl.is_local:
		_ui.open_board()


# ======================================================================== the host

func near_or_parked(peer: int, pos: Vector3, reach: float) -> bool:
	var pn := Game._player_node(peer)
	if pn == null:
		return false
	if pn.global_position.distance_to(pos) <= reach + LAG:
		return true
	var v := vehicle_at(pos)
	if v == "":
		return false
	var vn := Game._vehicle_node(v)
	return vn != null and pn.global_position.distance_to(vn.global_position) <= 8.0


## Host: sell everything door i's shop buys from this player's hands, backpack and the vehicle at the door.
func host_sell(peer: int, i: int) -> void:
	if i < 0 or i >= doors.size():
		return
	var shop := String(doors[i][0])
	var at: Vector3 = doors[i][1]
	if not near_or_parked(peer, at, DOOR_REACH + 1.0):
		Game._toast_to(peer, "Walk up to the buying door (or park at it) first.")
		return
	var got := ItemsExt.sell_from(peer, vehicle_at(at), OrdersData.buys(shop))
	if got.is_empty():
		Game._toast_to(peer, "%s buys %s." % [OrdersData.shop_name(shop), _takes(shop)])
		return
	var lines: Array = []
	var total := 0
	var sp := OrdersData.specials(Game.day)
	for k: Variant in got:
		var unit := OrdersData.price(String(k), shop, Game.day)
		var n := int(got[k])
		total += unit * n
		lines.append([OrdersData.goods_text({k: n}), unit, unit * n, String(sp.get(shop, "")) == String(k)])
		OrdersExt.made_kind(String(k))
		StoryExt.note("sold", String(k), n, peer)
	Game.wallet += total
	Game._add_xp(maxi(1, got.size() * 2))
	Game._mark("econ")
	OrdersExt.sold_total += total
	Game.ext_sync("orders")
	send_receipt(peer, OrdersData.shop_name(shop), lines, total, "Paid into the ranch wallet. Thank you!")
	Game._announce("%s sold %s to %s for %s" % [Net.player_name(peer), OrdersData.goods_text(got), OrdersData.shop_name(shop), Defs.money(total)])
	SoundDirector.at("cash", at + Vector3(0, 1.0, 0), 0.0, 1.0)
	print("[orders] %d sold %s at %s for %d" % [peer, str(got), shop, total])


## Host: bring goods for an order to the board.
func host_deliver(peer: int, id: int) -> void:
	var row := OrdersExt.row_of(id)
	if row.is_empty() or String(row.get("state", "")) != "open":
		Game._toast_to(peer, "That order is no longer on the board.")
		return
	if not board_pos.is_finite() or not near_or_parked(peer, board_pos, BOARD_REACH + 1.0):
		Game._toast_to(peer, "Bring the goods to the order board.")
		return
	var need := OrdersData.missing(row)
	var got := ItemsExt.sell_from(peer, vehicle_at(board_pos), need.keys())
	if got.is_empty():
		Game._toast_to(peer, "%s wants %s - none of that on you or in your vehicle." % [String(row.who), OrdersData.goods_text(need)])
		return
	var lines: Array = []
	var extra_pay := 0
	var into: Dictionary = row.get("got", {})
	for k: Variant in got:
		var n := int(got[k])
		var take := mini(n, int(need.get(k, 0)))
		into[String(k)] = int(into.get(String(k), 0)) + take
		if n > take:
			var unit := OrdersData.best_price(String(k), Game.day)
			extra_pay += unit * (n - take)
			lines.append([OrdersData.goods_text({k: n - take}) + " (extra, at shop price)", unit, unit * (n - take), false])
		OrdersExt.made_kind(String(k))
		StoryExt.note("sold", String(k), n, peer)
	row["got"] = into
	var total := extra_pay
	var foot := ""
	if OrdersData.missing(row).is_empty():
		row["state"] = "done"
		total += int(row.pay)
		OrdersExt.filled += 1
		lines.push_front(["Order for %s: %s" % [String(row.who), OrdersData.goods_text(row.wants)], 0, int(row.pay), false])
		foot = "Order filled - paid into the ranch wallet."
		StoryExt.note("order_done", str(id), 1, peer)
		Game._announce("%s filled %s's order for %s!" % [Net.player_name(peer), String(row.who), Defs.money(int(row.pay))])
	else:
		lines.push_front(["For %s: %s delivered" % [String(row.who), OrdersData.goods_text(row.got)], 0, 0, false])
		foot = "Still wanted: %s by day %d. Paid when the order is complete." % [OrdersData.goods_text(OrdersData.missing(row)), int(row.by_day)]
	if total > 0:
		Game.wallet += total
		Game._add_xp(3)
		Game._mark("econ")
		OrdersExt.sold_total += total
	Game.ext_sync("orders")
	send_receipt(peer, "Old Town Post Office", lines, total, foot)
	print("[orders] %d delivered %s for order %d (%s)" % [peer, str(got), id, String(row.state)])


func send_receipt(peer: int, shop: String, lines: Array, total: int, foot: String) -> void:
	if peer == Net.my_id():
		receipt(shop, lines, total, foot, Game.day, Game.hour())
	else:
		receipt.rpc_id(peer, shop, lines, total, foot, Game.day, Game.hour())


## Host -> the seller: the paper receipt. lines: [[text, unit cents, line cents, special], ...]
@rpc("authority", "call_remote", "reliable")
func receipt(shop: String, lines: Array, total: int, foot: String, day: int, hour: float) -> void:
	if _ui:
		_ui.show_receipt(shop.left(60), lines.slice(0, 14), total, foot.left(160), day, hour)
	SoundDirector.at("cash", get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else Vector3.ZERO, -4.0, 1.0)


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_day_t -= delta
	if _day_t <= 0.0:
		_day_t = 2.0
		OrdersExt.host_morning()
