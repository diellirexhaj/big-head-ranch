class_name HaulDealer
extends Node3D
## Haul seat: Sleighway Motors (docs/full/GAME_DESIGN.md 12.5) - a real lot with the cars standing in rows, a
## price board on each, E at a car shows its card (test drive, buy), and a "We buy" pad where you drive your own
## vehicle to sell it back. The lot is drawn once and stands still: no process, nothing per picture; far away it
## is not drawn at all. Every PC builds the same lot from the same numbers; buying, selling and test drives are
## requests the host decides (HaulExt).
## Where: on the new map Sleighway's forecourt at 2 Motor Mile (MapPlan "dealer"); on today's map the old car
## lot; in the test yard only when a tour puts it down.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

const ROW_BACK: Array[String] = ["comet", "woolly", "puddle", "zephyr", "rallycar", "driftcar", "dragcar"]
const ROW_FRONT: Array[String] = ["bramble", "snowdrift", "hauler", "flatbed", "tumbleweed", "trailer_flat", "trailer_stock", "trailer_big"]
const STEP := 6.2            # metres between two cars in a row
const TRAILER_STEP := 8.6
const SHOW_R := 170.0        # drawn this close
const PANEL := "haul_dealer"

static var lot_xf := Transform3D.IDENTITY   # the lot's frame (+Z towards the street); IDENTITY = no lot in this world
static var lot_on := false
static var deep := false                     # today's old car lot (47 x 38 m): the trailers not shown, bays behind
static var showroom_at := Vector3.INF        # the showroom's floor middle in the lot's frame (new map only)
static var _spots: Dictionary = {}           # type -> local position on the lot

## The new map's forecourt (110 m along the street, 16 m deep): rows left of the middle, the pad and the
## hand-over bays to the right. Today's old lot (47 m along, 38 deep): rows in the middle, pad and bays in front
## and behind them.
const WIDE := {"rows_x": -14.0, "pad": Vector3(28.0, 0, 0.0), "sign": Vector3(-50.0, 0, 6.0),
	"bays": [Vector3(38, 0, -4.0), Vector3(38, 0, 3.5), Vector3(46, 0, -4.0), Vector3(46, 0, 3.5), Vector3(21, 0, -4.0), Vector3(52, 0, 0.0)]}
const DEEP := {"rows_x": 0.0, "pad": Vector3(-14.0, 0, -12.5), "sign": Vector3(-21.0, 0, 9.0),
	"bays": [Vector3(-3, 0, -12.5), Vector3(3.5, 0, -12.5), Vector3(10, 0, -12.5), Vector3(16.5, 0, -12.5), Vector3(-6, 0, 12.0), Vector3(1, 0, 12.0)]}


## Where the lot is in this world (Transform3D, and false when there is none).
static func where() -> Array:
	deep = false
	showroom_at = Vector3.INF
	_spots = {}
	if MapPlan.on() and not MapPlan.place("dealer").is_empty():
		var a := MapPlan.anchor("dealer")
		var l := MapPlan.lot(String(MapPlan.place("dealer").get("lot", "")))
		var bld: Dictionary = l.get("bld", {})
		var front: Array = l.get("front", [])
		var z_bld := float(bld.get("d", 30.0)) * 0.5
		var z_front := z_bld + 14.0
		if front.size() >= 2:
			z_front = Vector2(float(bld.get("x", a.origin.x)), float(bld.get("z", a.origin.z))).distance_to(Vector2(float(front[0]), float(front[1])))
		var zc := (z_bld + z_front) * 0.5 - 0.5
		# the showroom stands at the front of the building's plot, behind the rows of cars
		showroom_at = Vector3(float(WIDE.rows_x), 0.0, z_bld - HaulShowroom.D * 0.5 - zc)
		return [a * Transform3D(Basis(), Vector3(0, 0, zc)), true]
	if not Settings.cl_yard and Spots.has("dealer_lot"):
		var r := MapDense.CAR_LOT
		var c := r.get_center()
		var door := Spots.at("dealer_lot")
		var to := Vector2(door.x - c.x, door.z - c.y)
		# rows run along the long side of the old lot; the cars face the shop door's side
		var yaw := PI * 0.5 if to.x > 0.0 else -PI * 0.5
		deep = true
		return [Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, MapBuilder.height(c.x, c.y), c.y)), true]
	return [Transform3D.IDENTITY, false]


static func price_of(type: String) -> int:
	if HaulDefs.is_trailer(type):
		return int((Defs.FULL_TRAILERS[type] as Dictionary).price)
	if type == "tumbleweed":
		return int(Defs.FULL_TRACTOR_PRICE)
	return int(Defs.VEHICLES.get(type, {}).get("price", 0))


static func sells(type: String) -> bool:
	return spot_of(type) != Vector3.INF


static func _plan() -> Dictionary:
	return DEEP if deep else WIDE


static func _front_row() -> Array:
	if not deep:
		return ROW_FRONT
	var out: Array = []
	for t: String in ROW_FRONT:
		if t != "trailer_flat" and t != "trailer_big":
			out.append(t)
	return out


static func name_of(type: String) -> String:
	if HaulDefs.is_trailer(type):
		return String((Defs.FULL_TRAILERS[type] as Dictionary).name)
	return String(Defs.VEHICLES.get(type, {}).get("name", type))


## The lot's local spot of a car on display (Vector3.INF = not on this lot).
static func spot_of(type: String) -> Vector3:
	if _spots.is_empty():
		var cx := float(_plan().rows_x)
		for i in ROW_BACK.size():
			_spots[ROW_BACK[i]] = Vector3(cx + (float(i) - float(ROW_BACK.size() - 1) * 0.5) * STEP, 0, -3.4)
		var width := 0.0
		for t: String in _front_row():
			width += _width(t)
		var x := cx - width * 0.5
		for t: String in _front_row():
			var w := _width(t)
			_spots[t] = Vector3(x + w * 0.5, 0, 3.0)
			x += w
	return _spots.get(type, Vector3.INF)


static func _width(t: String) -> float:
	if t == "trailer_big":
		return TRAILER_STEP + 2.6
	return TRAILER_STEP if HaulDefs.is_trailer(t) else STEP


## Where a bought or test-driven car is handed over: a free bay in the lot's aisle, facing the street.
static func bay(taken: Array) -> Transform3D:
	var bays: Array = _plan().bays
	for b: Vector3 in bays:
		var p := lot_xf * b
		var free := true
		for q: Vector3 in taken:
			if Vector2(q.x - p.x, q.z - p.z).length() < 4.0:
				free = false
				break
		if free:
			p.y = MapBuilder.height(p.x, p.z) + 0.6
			return Transform3D(lot_xf.basis, p)
	var p2 := lot_xf * (bays[0] as Vector3)
	return Transform3D(lot_xf.basis, Vector3(p2.x, MapBuilder.height(p2.x, p2.z) + 0.6, p2.z))


## The "We buy" pad (world centre).
static func pad() -> Vector3:
	return lot_xf * (_plan().pad as Vector3)


static func on_pad(pos: Vector3) -> bool:
	if not lot_on:
		return false
	var loc := lot_xf.affine_inverse() * pos
	var c := lot_xf.affine_inverse() * pad()
	return absf(loc.x - c.x) < 3.2 and absf(loc.z - c.z) < 4.2


# ------------------------------------------------------------------ the lot itself (every PC, once)
static func make(xf: Transform3D) -> HaulDealer:
	lot_xf = xf
	lot_on = true
	var d := HaulDealer.new()
	d.name = "HaulDealer"
	d.transform = xf
	return d


func _ready() -> void:
	# a vehicle of the ranch already standing on a display spot (today's map parks two on the old lot) keeps it
	var taken: Array = []
	for v: Dictionary in Game.vehicles:
		taken.append(Vector3(float(v.get("x", 0.0)), 0.0, float(v.get("z", 0.0))))
	for t: String in ROW_BACK + _front_row():
		if not (Defs.VEHICLES.has(t) or HaulDefs.is_trailer(t)):
			continue
		var wp := global_transform * spot_of(t)
		var free := true
		for q: Vector3 in taken:
			if Vector2(q.x - wp.x, q.z - wp.z).length() < 4.0:
				free = false
		if free:
			_show_car(t)
	_build_pad()
	if showroom_at != Vector3.INF:
		var w := global_transform * showroom_at
		HaulShowroom.build(self, Vector3(showroom_at.x, MapBuilder.height(w.x, w.z) - global_position.y, showroom_at.z), 7)
	else:
		_build_sign()
	Props.set_vis_range(self, SHOW_R, false)


func _show_car(type: String) -> void:
	var at := spot_of(type)
	var holder := Node3D.new()
	holder.name = "Show_" + type
	add_child(holder)
	holder.position = at
	var model: Node3D
	if HaulDefs.is_trailer(type):
		model = Toon.model(HaulDefs.model_path(type))
		if model == null:
			model = Node3D.new()
			Props.box(Vector3(2.3, 1.6, 5.0), Color("#a7adb3"), Vector3(0, 1.1, 0), model, 0.0)
		model.rotation.y = PI * 0.5   # lengthwise along the row, the hook towards the middle
	else:
		var def: Dictionary = Defs.VEHICLES[type]
		model = Toon.model(String(def.model))
		if model == null:
			return
		model.scale = Vector3.ONE * float(def.get("scale", Vehicle.MODEL_SCALE))
	holder.add_child(model)
	Toon.apply(model, 0.0)
	var wat := global_transform * at
	holder.position.y = MapBuilder.height(wat.x, wat.z) - global_position.y
	# solid: nobody walks or drives through a car on display
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(float(HaulDefs.TRAILERS[type].len) - 0.6, 1.6, 2.4) if HaulDefs.is_trailer(type) else Vector3(2.0, 1.5, 4.4)
	cs.shape = bs
	cs.position = Vector3(0, 0.8, 0)
	body.add_child(cs)
	holder.add_child(body)
	# the price board on a post, at the front right corner
	var board := Node3D.new()
	board.position = Vector3(1.7 if not HaulDefs.is_trailer(type) else 3.6, 0, 2.6 if not HaulDefs.is_trailer(type) else 1.6)
	holder.add_child(board)
	Props.box(Vector3(0.07, 1.1, 0.07), Color("#5a3a22"), Vector3(0, 0.55, 0), board, 0.0)
	Props.box(Vector3(1.25, 0.62, 0.05), UiKit.PAPER, Vector3(0, 1.3, 0), board, 0.0)
	Props.box(Vector3(1.31, 0.05, 0.06), UiKit.GOLD, Vector3(0, 1.62, 0), board, 0.0)
	var l := Label3D.new()
	l.text = "%s\n%s" % [name_of(type), Defs.money(price_of(type))]
	l.font_size = 30
	l.pixel_size = 0.0036
	l.modulate = UiKit.INK
	l.outline_size = 0
	l.width = 330.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector3(0, 1.3, 0.03)
	var f := UiKit.font("bold")
	if f:
		l.font = f
	board.add_child(l)
	var t := type
	Interactable.make(holder, global_transform * (at + Vector3(0, 1.0, 0)), 3.8 if not HaulDefs.is_trailer(t) else 4.6,
		func(_p: Node) -> String: return "E: Look at the %s - %s" % [name_of(t), Defs.money(price_of(t))],
		func(_p: Node) -> void: HaulDealer.open_card(t), "Look_" + type)


func _build_pad() -> void:
	var c := lot_xf.affine_inverse() * pad()
	var root := Node3D.new()
	root.name = "WeBuyPad"
	add_child(root)
	# on the highest point of the ground under it, so no corner is buried on a slope
	var top := -INF
	for k: Vector3 in [Vector3(0, 0, 0), Vector3(3.2, 0, 4.2), Vector3(-3.2, 0, 4.2), Vector3(3.2, 0, -4.2), Vector3(-3.2, 0, -4.2)]:
		var w := lot_xf * (c + k)
		top = maxf(top, MapBuilder.height(w.x, w.z))
	root.position = Vector3(c.x, top - global_position.y + 0.06, c.z)
	for s: Array in [[Vector3(6.4, 0.08, 0.24), Vector3(0, 0, -4.2)], [Vector3(6.4, 0.08, 0.24), Vector3(0, 0, 4.2)], [Vector3(0.24, 0.08, 8.4), Vector3(-3.2, 0, 0)], [Vector3(0.24, 0.08, 8.4), Vector3(3.2, 0, 0)]]:
		Props.box(s[0], UiKit.GOLD, s[1], root, 0.0)
	var l := Label3D.new()
	l.text = "WE BUY\ndrive in, press E"
	l.font_size = 64
	l.pixel_size = 0.006
	l.modulate = UiKit.GOLD
	l.outline_size = 10
	l.outline_modulate = UiKit.INK
	l.rotation.x = -PI * 0.5
	l.position = Vector3(0, 0.05, 2.4)
	root.add_child(l)


func _build_sign() -> void:
	var post := Node3D.new()
	post.position = _plan().sign
	add_child(post)
	var wp := global_transform * post.position
	post.position.y = MapBuilder.height(wp.x, wp.z) - global_position.y
	for sx: float in [-1.6, 1.6]:
		Props.box(Vector3(0.14, 3.2, 0.14), Color("#5a3a22"), Vector3(sx, 1.6, 0), post, 0.0)
	Props.box(Vector3(3.8, 1.1, 0.12), UiKit.PAPER, Vector3(0, 2.75, 0), post, 0.0)
	Props.box(Vector3(3.9, 0.08, 0.14), UiKit.GOLD, Vector3(0, 3.33, 0), post, 0.0)
	var l := Label3D.new()
	l.text = "SLEIGHWAY MOTORS\ncars - trucks - trailers"
	l.font_size = 48
	l.pixel_size = 0.0055
	l.modulate = UiKit.INK
	l.outline_size = 0
	l.position = Vector3(0, 2.75, 0.07)
	var f := UiKit.font("head")
	if f:
		l.font = f
	post.add_child(l)


# ------------------------------------------------------------------ the cards (this PC)
static func _gui() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group("game_ui") if tree else null


static func open_card(type: String) -> void:
	var gui := _gui()
	print("[haul] card for ", type, " (play screen found: ", gui != null, ")")
	if gui == null or not gui.has_method("_open"):
		return
	var v: VBoxContainer = gui._open(PANEL, Vector2(560, 0))
	v.add_theme_constant_override("separation", UiKit.px(8))
	v.add_child(UiKit.title(name_of(type)))
	var price := price_of(type)
	v.add_child(UiKit.pair("Price", Defs.money(price), UiKit.GOLD_DARK))
	if HaulDefs.is_trailer(type):
		var r: Dictionary = Defs.FULL_TRAILERS[type]
		var holds: Array = []
		if int(r.get("big", 0)) > 0:
			holds.append("%d cows or horses, or %d pigs, sheep or goats" % [int(r.big), int(r.get("small", 0))])
		if int(r.get("slots", 0)) > 0:
			holds.append("%d slots of goods" % int(r.slots))
		if int(r.get("logs", 0)) > 0:
			holds.append("%d logs lying long" % int(r.logs))
		v.add_child(UiKit.pair("Holds", "; or ".join(holds)))
		v.add_child(UiKit.pair("Towing", "on any pickup, van, SUV or the tractor"))
	else:
		var d: Dictionary = Defs.VEHICLES[type]
		v.add_child(UiKit.pair("Top speed", "%d km/h" % int(round(float(d.top_speed) * 3.6))))
		v.add_child(UiKit.pair("Seats", str(int(d.get("seats", 2)))))
		v.add_child(UiKit.pair("Slots for things", str(int(Defs.FULL_SLOTS.get(type, Defs.CARGO_CAP.get(type, d.get("cargo", 0)))))))
		v.add_child(UiKit.pair("Tows a trailer", "yes" if HaulDefs.tows(type) else "no"))
		var need := int(Defs.RANK_REQ.get(type, 1))
		if Game.rank() < need and not Game.sandbox:
			v.add_child(UiKit.pair("Needs", "ranch rank %d (you are %d)" % [need, Game.rank()], UiKit.WARN))
	v.add_child(UiKit.pair("Ranch wallet", Defs.money(Game.wallet)))
	v.add_child(UiKit.rule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(row)
	var t := type
	if not HaulDefs.is_trailer(type):
		var test_fn := func() -> void:
			gui._close_panel()
			Game.request("haul_test", [t])
		row.add_child(UiKit.button("Test drive (3 min, free)", test_fn, "secondary"))
	var buy_fn := func() -> void:
		gui._close_panel()
		Game.request("haul_buy", [t])
	var buy := UiKit.button("Buy - %s" % Defs.money(price), buy_fn, "primary")
	buy.disabled = Game.wallet < price
	row.add_child(buy)
	row.add_child(UiKit.button("Close", Callable(gui, "_close_panel"), "secondary"))


static func open_sell(vname: String) -> void:
	var gui := _gui()
	if gui == null or not gui.has_method("_open"):
		return
	var v: VBoxContainer = gui._open(PANEL, Vector2(560, 0))
	v.add_theme_constant_override("separation", UiKit.px(8))
	v.add_child(UiKit.title("Sell your %s?" % HaulExt.name_of(vname)))
	var offer := HaulExt.sell_offer(vname)
	var why := HaulExt.sell_refusal(vname)
	if why != "":
		var l := UiKit.label(why, UiKit.T_BODY, UiKit.WARN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = UiKit.px(480)
		v.add_child(l)
		v.add_child(UiKit.button("Close", Callable(gui, "_close_panel"), "secondary"))
		return
	v.add_child(UiKit.pair("Sleighway pays", Defs.money(offer), UiKit.GOLD_DARK))
	var note := UiKit.label("60% of its price, plus half of what its upgrades cost. The money goes to the ranch wallet.", UiKit.T_SMALL, UiKit.INK2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = UiKit.px(480)
	v.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(row)
	var vn := vname
	var sell_fn := func() -> void:
		gui._close_panel()
		Game.request("haul_sell", [vn])
	row.add_child(UiKit.button("Sell it", sell_fn, "primary"))
	row.add_child(UiKit.button("Keep it", Callable(gui, "_close_panel"), "secondary"))
