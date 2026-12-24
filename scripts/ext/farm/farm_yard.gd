class_name FarmYard
extends Node3D
## Farm seat: the one node in the world for the animals' places.
##   - the market yard at Bramble Livestock Market (holding pen, sign, crates) and its two prompts
##   - at every animal house: the E prompts of feed trough, water trough and nest box, what is in the
##     troughs, the eggs in the nest, the gate that swings open when somebody walks up, the sign text
##   - "let the birds out here" while you carry a poultry crate
##   - the host's slow tick (twice a second: deliveries, lost crates)
## Nothing here runs per picture: everything is redrawn when the animals or the farm state change.

const INK := Color("#3b2a20")
const A_KEEP := "farm_keep"

var _houses: Dictionary = {}      # house id -> Node3D
var _market: Node3D = null
var _queued := false
var _card: FarmCard = null


func _ready() -> void:
	FarmExt.yard = self
	if not InputMap.has_action(A_KEEP):
		InputMap.add_action(A_KEEP)
		var k := InputEventKey.new()
		k.physical_keycode = KEY_K
		InputMap.action_add_event(A_KEEP, k)
	Game.animals_changed.connect(_on_animals)
	Game.ext_changed.connect(_on_ext)
	Game.state_loaded.connect(queue_refresh)
	Game.day_started.connect(func(_d: int) -> void: _update_all())
	_build_market()
	_build_well_and_feed()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	add_child(t)
	t.timeout.connect(_tick)
	_card = FarmCard.new()
	_card.name = "FarmCard"
	add_child(_card)
	queue_refresh()


func _exit_tree() -> void:
	if FarmExt.yard == self:
		FarmExt.yard = null


func _tick() -> void:
	if multiplayer.is_server() and Game.active:
		FarmExt.host_tick()
	_tailgates()


func _on_animals() -> void:
	_update_all()


func _on_ext(seat: String) -> void:
	if seat == "farm":
		_update_all()
		_update_racks()
	elif seat == "build":
		queue_refresh()


func queue_refresh() -> void:
	if not _queued and is_inside_tree():
		_queued = true
		call_deferred("_refresh")


func _refresh() -> void:
	_queued = false
	var live := FarmHouses.ids()
	for id: String in _houses.keys():
		if not live.has(id):
			(_houses[id] as Node).queue_free()
			_houses.erase(id)
	for id: String in live:
		if not _houses.has(id):
			_make_house(id)
	_update_all()
	_update_racks()
	_update_stages()


func _me() -> int:
	return Net.my_id()


# ------------------------------------------------------------------ small drawing helpers
static func _mesh_of(parts: Array) -> ArrayMesh:
	var st := Props.vc_begin()
	for b: Array in parts:
		Props.vc_box(st, b[0], b[1], b[2])
	st.index()
	return st.commit()


static func _vc_node(parts: Array, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_of(parts)
	mi.material_override = BuildMeshes.material()
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, pos: Vector3, size: int = 34) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 0
	l.modulate = INK
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = 28.0
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("font_hand") is Font:
		l.font = gui.get("font_hand")
	parent.add_child(l)
	l.position = pos
	return l


## The art seat's remade animals (scripts/ext/art/art_animals.gd, ArtAnimals.body): loaded by path so this file
## also runs before that seat is merged. null = no remade model (then the old shapes below are used).
const ART_ANIMALS := "res://scripts/ext/art/art_animals.gd"
static var _art: Script = null


static func art_body(parent: Node, type: String, young: bool, aid: int, clip: String) -> Node3D:
	if _art == null:
		if not ResourceLoader.exists(ART_ANIMALS):
			return null
		_art = load(ART_ANIMALS) as Script
	if _art == null or not _art.has_method("body"):
		return null
	return _art.call("body", parent, type, young, aid, clip, true) as Node3D


## What the birds in a crate look like from outside: a slatted crate with heads and backs showing.
## (Stand-in for assets/models/full/farm/poultry_crate.glb - when that file exists it is the crate.)
static func crate_model(rows: Array) -> Node3D:
	var root := Node3D.new()
	var path := "res://assets/models/full/farm/poultry_crate.glb"
	var glb: Node3D = Props.load_model(path, 1.0, 0.0) if ResourceLoader.exists(path) else null
	if glb != null:
		root.add_child(glb)
	else:
		var p: Array = []
		var wood := Color("#b98a5b", 0.0)
		var dark := Color("#7b5536", 0.0)
		var w := 0.66
		var d := 0.46
		var h := 0.4
		BuildStructs._bb(p, -w * 0.5, -h * 0.5, -d * 0.5, w * 0.5, -h * 0.5 + 0.03, d * 0.5, wood)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				BuildStructs._bb(p, sx * w * 0.5 - 0.02, -h * 0.5, sz * d * 0.5 - 0.02, sx * w * 0.5 + 0.02, h * 0.5, sz * d * 0.5 + 0.02, dark)
		for y: float in [-0.08, 0.06, 0.18]:
			BuildStructs._bb(p, -w * 0.5, y - 0.02, -d * 0.5 - 0.01, w * 0.5, y + 0.02, -d * 0.5 + 0.01, wood)
			BuildStructs._bb(p, -w * 0.5, y - 0.02, d * 0.5 - 0.01, w * 0.5, y + 0.02, d * 0.5 + 0.01, wood)
			BuildStructs._bb(p, -w * 0.5 - 0.01, y - 0.02, -d * 0.5, -w * 0.5 + 0.01, y + 0.02, d * 0.5, wood)
			BuildStructs._bb(p, w * 0.5 - 0.01, y - 0.02, -d * 0.5, w * 0.5 + 0.01, y + 0.02, d * 0.5, wood)
		for x: float in [-0.22, 0.0, 0.22]:
			BuildStructs._bb(p, x - 0.035, h * 0.5 - 0.02, -d * 0.5, x + 0.035, h * 0.5, d * 0.5, wood)
		BuildStructs._bb(p, -w * 0.5, h * 0.5 - 0.03, -0.03, w * 0.5, h * 0.5 + 0.02, 0.03, dark)
		_vc_node(p, root)
	# the birds: the remade birds resting in the crate (art seat), else a round back and a little head with a comb
	var spots: Array = [Vector3(-0.17, -0.06, -0.1), Vector3(0.16, -0.06, 0.09), Vector3(0.15, -0.06, -0.11), Vector3(-0.16, -0.06, 0.1)]
	for i in mini(rows.size(), spots.size()):
		var t := String((rows[i] as Dictionary).get("type", "chicken"))
		var hold := Node3D.new()
		root.add_child(hold)
		var ab := art_body(hold, t, Game.is_baby(rows[i]), int((rows[i] as Dictionary).get("id", 0)), "Rest")
		if ab != null:
			hold.position = Vector3((spots[i] as Vector3).x, -0.18, (spots[i] as Vector3).z)
			hold.rotation.y = [0.6, -2.4, 2.2, -0.9][i]
			hold.scale = Vector3.ONE * 0.8
			continue
		hold.queue_free()
		var col := Color("#f4efe4")
		if t == "duck":
			col = Color("#e9e2c8")
		elif t == "turkey":
			col = Color("#6b4a35")
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.1
		sm.height = 0.17
		sm.radial_segments = 10
		sm.rings = 5
		b.mesh = sm
		b.material_override = Toon.mat(col, 0.0)
		b.position = spots[i]
		root.add_child(b)
		var hd := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.05
		hm.height = 0.1
		hm.radial_segments = 8
		hm.rings = 4
		hd.mesh = hm
		hd.material_override = Toon.mat(col, 0.0)
		hd.position = (spots[i] as Vector3) + Vector3(0.07 if i % 2 == 0 else -0.07, 0.12, 0.0)
		root.add_child(hd)
		Props.box(Vector3(0.02, 0.04, 0.05), Color("#c8402f"), hd.position + Vector3(0, 0.055, 0), root, 0.0)
		Props.box(Vector3(0.04, 0.02, 0.02), Color("#e0a030"), hd.position + Vector3(0.055 if i % 2 == 0 else -0.055, 0.0, 0.0), root, 0.0)
	return root


## A bird carried in the arms: the species' own body and head (the same files the walking animal uses).
static func bird_model(rows: Array) -> Node3D:
	var root := Node3D.new()
	var type := String((rows[0] as Dictionary).get("type", "chicken")) if not rows.is_empty() else "chicken"
	var art_hold := Node3D.new()
	root.add_child(art_hold)
	var ab := art_body(art_hold, type, not rows.is_empty() and Game.is_baby(rows[0]), int((rows[0] as Dictionary).get("id", 0)) if not rows.is_empty() else 0, "Idle")
	if ab != null:
		# the remade bird (art seat), held still in the arms: the middle of her body where the hands meet
		art_hold.position = -Props.bounds(art_hold).get_center()
		return root
	art_hold.queue_free()
	var sc := clampf(float(Defs.animal(type).get("scale", Defs.animal(type).get("size", 1.0))), 0.3, 3.0)
	var s := Animal.sockets(type)
	var body: Node3D = Props.load_model(Animal.DIR + type + "_body.glb", sc, 0.0) if ResourceLoader.exists(Animal.DIR + type + "_body.glb") else null
	if body == null:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.3
		b.mesh = sm
		b.material_override = Toon.mat(Color("#f4efe4"), 0.0)
		root.add_child(b)
		return root
	var hold := Node3D.new()
	root.add_child(hold)
	hold.add_child(body)
	var hp: Variant = s.get("head", [0, 0.5, 0.3])
	var hm: Node3D = Props.load_model(Animal.DIR + type + "_head.glb", sc, 0.0) if ResourceLoader.exists(Animal.DIR + type + "_head.glb") else null
	if hm != null and hp is Array and (hp as Array).size() >= 3:
		hm.position = Vector3(float(hp[0]), float(hp[1]), float(hp[2])) * sc
		hold.add_child(hm)
	# she sits in the arms: the middle of her body where the hands meet
	var box := Props.bounds(hold)
	hold.position = -box.get_center()
	return root


# ------------------------------------------------------------------ the market yard
func _build_market() -> void:
	var c := FarmMarket.yard_center()
	_market = Node3D.new()
	_market.name = "MarketYard"
	add_child(_market)
	_market.position = c
	var hw := FarmMarket.YARD.x * 0.5
	var hd := FarmMarket.YARD.y * 0.5
	var p: Array = []
	var post := FarmHouseParts.POST
	var rail := FarmHouseParts.RAIL
	# a tidy holding pen: posts, three rails, the front (north, -z) with a gateway
	var nx := 6
	for i in nx + 1:
		var x := -hw + hw * 2.0 * float(i) / float(nx)
		for z: float in [-hd, hd]:
			if z < 0.0 and absf(x) < 0.5:
				continue
			BuildStructs._bb(p, x - 0.07, 0.0, z - 0.07, x + 0.07, 1.25, z + 0.07, post)
	for i in range(1, 4):
		var z := -hd + hd * 2.0 * float(i) / 4.0
		for x: float in [-hw, hw]:
			BuildStructs._bb(p, x - 0.07, 0.0, z - 0.07, x + 0.07, 1.25, z + 0.07, post)
	for y: float in [0.35, 0.7, 1.05]:
		BuildStructs._bb(p, -hw, y - 0.045, -hd - 0.03, -0.85, y + 0.045, -hd + 0.03, rail)
		BuildStructs._bb(p, 0.85, y - 0.045, -hd - 0.03, hw, y + 0.045, -hd + 0.03, rail)
		BuildStructs._bb(p, -hw, y - 0.045, hd - 0.03, hw, y + 0.045, hd + 0.03, rail)
		BuildStructs._bb(p, -hw - 0.03, y - 0.045, -hd, -hw + 0.03, y + 0.045, hd, rail)
		BuildStructs._bb(p, hw - 0.03, y - 0.045, -hd, hw + 0.03, y + 0.045, hd, rail)
	for gx: float in [-0.85, 0.85]:
		BuildStructs._bb(p, gx - 0.09, 0.0, -hd - 0.09, gx + 0.09, 1.6, -hd + 0.09, post)
	# straw on the ground, a feed trough for the waiting animals
	BuildStructs._bb(p, -hw + 0.3, 0.0, -hd + 0.3, hw - 0.3, 0.03, hd - 0.3, Color("#d9c27a", 0.4))
	FarmHouseParts._trough(p, -hw + 1.2, -hd + 1.0, FarmHouseParts.BOARD, post)
	# the sign board over the gateway
	BuildStructs._bb(p, -0.94, 1.6, -hd - 0.06, 0.94, 1.72, -hd + 0.06, post)
	BuildStructs._bb(p, -1.5, 1.72, -hd - 0.05, 1.5, 2.42, -hd + 0.01, FarmHouseParts.SIGN)
	BuildStructs._bb(p, -1.54, 1.69, -hd - 0.07, 1.54, 1.74, -hd + 0.03, post)
	BuildStructs._bb(p, -1.54, 2.4, -hd - 0.07, 1.54, 2.45, -hd + 0.03, post)
	# the delivery desk: a little counter with a roof at the right of the gateway
	var dx := hw + 1.3
	BuildStructs._bb(p, dx - 0.7, 0.0, -hd - 0.35, dx + 0.7, 0.95, -hd + 0.35, FarmHouseParts.BOARD)
	BuildStructs._bb(p, dx - 0.78, 0.95, -hd - 0.42, dx + 0.78, 1.02, -hd + 0.42, post)
	for sx: float in [-0.7, 0.7]:
		BuildStructs._bb(p, dx + sx - 0.05, 1.02, -hd + 0.25, dx + sx + 0.05, 2.1, -hd + 0.35, post)
	BuildStructs._beam(p, Vector3(dx, 2.25, -hd + 0.5), Vector3(dx, 2.0, -hd - 0.7), 0.06, Color("#7d4638", 1.0), 1.8)
	BuildStructs._bb(p, dx - 0.45, 1.25, -hd + 0.27, dx + 0.45, 1.85, -hd + 0.31, FarmHouseParts.SIGN)
	_vc_node(p, _market)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_market.add_child(body)
	for b: Array in [[Vector3(hw - 0.85, 1.4, 0.14), Vector3(-(hw + 0.85) * 0.5, 0.7, -hd)], [Vector3(hw - 0.85, 1.4, 0.14), Vector3((hw + 0.85) * 0.5, 0.7, -hd)],
			[Vector3(hw * 2.0, 1.4, 0.14), Vector3(0, 0.7, hd)], [Vector3(0.14, 1.4, hd * 2.0), Vector3(-hw, 0.7, 0)], [Vector3(0.14, 1.4, hd * 2.0), Vector3(hw, 0.7, 0)],
			[Vector3(1.4, 1.0, 0.7), Vector3(dx, 0.5, -hd)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[0]
		cs.shape = bs
		cs.position = b[1]
		body.add_child(cs)
	var title := _label(_market, Vector3(0, 2.17, -hd - 0.06), 40)
	title.text = "BRAMBLE LIVESTOCK MARKET"
	title.rotation.y = PI
	var sub := _label(_market, Vector3(0, 1.9, -hd - 0.06), 26)
	sub.text = "your animals wait here"
	sub.rotation.y = PI
	var desk := _label(_market, Vector3(dx, 1.55, -hd + 0.26), 24)
	desk.text = "WE DELIVER\nbirds $%d  ·  big animals $%d each" % [Defs.FULL_DELIVERY_BIRDS / 100, Defs.FULL_DELIVERY_BIG / 100]
	desk.rotation.y = PI
	# a stack of empty crates beside the gateway
	for i in 3:
		var cr := crate_model([])
		_market.add_child(cr)
		cr.position = Vector3(-hw - 0.7 + (0.08 if i == 2 else 0.0), 0.2 + (0.41 if i == 2 else 0.0), -hd + 0.4 + (0.55 if i == 1 else 0.25 if i == 2 else 0.0))
		cr.rotation.y = 0.2 * float(i)
	Interactable.make(_market, c + Vector3(0, 0.9, -hd), 4.2, _market_prompt, _market_use, "MarketGate")
	Interactable.make(_market, c + Vector3(dx, 0.9, -hd - 0.6), 2.2, _desk_prompt, _desk_use, "MarketDesk")


func _market_prompt(_p: Node) -> String:
	if FarmHands.holds_bird(_me()):
		return ""
	# inside the pen E is for the animals (lead one on the rope); the pen's own uses are at its gate
	var me_at := FarmHouses.peer_pos(_me())
	if me_at != Vector3.INF and FarmMarket.yard().grow(-0.4).has_point(Vector2(me_at.x, me_at.z)) and FarmHands.held_crate(_me()) <= 0:
		return ""
	var led := FarmLead.led_by(_me())
	if not led.is_empty():
		return _sell_prompt(led)
	var sc := FarmHands.held_crate(_me())
	if sc > 0 and FarmMarket.for_sale.has(sc) and not FarmMarket.in_crate(sc).is_empty():
		return "Hold E: sell %s alive for %s" % [FarmMarket.herd_text(FarmMarket.in_crate(sc)), Defs.money(FarmMarket.crate_value(sc))]
	var n := FarmHands.held_crate(_me())
	var birds := FarmMarket.waiting(true)
	if n > 0:
		var rows := FarmMarket.in_crate(n)
		if not rows.is_empty() and (birds.is_empty() or rows.size() >= FarmHands.CRATE_BIRDS):
			return "E: Put %s back in the market pen" % FarmMarket.herd_text(rows)
		if birds.is_empty():
			return "Your crate is empty: buy birds in the shop first"
		return "E: Put %s in your crate" % FarmMarket.herd_text(birds.slice(0, FarmHands.CRATE_BIRDS - rows.size()))
	if not birds.is_empty():
		var take := mini(birds.size(), FarmHands.CRATE_BIRDS)
		var rest := birds.size() - take
		return "E: Take %s home in a poultry crate%s" % [FarmMarket.herd_text(birds.slice(0, take)), "" if rest <= 0 else " (%d more wait here)" % rest]
	var all := FarmMarket.waiting()
	if not all.is_empty():
		return "Your %s here: lead %s home on the rope (E on the animal), or have %s delivered at the desk." % ["animal waits" if all.size() == 1 else "animals wait", "it" if all.size() == 1 else "them", "it" if all.size() == 1 else "them"]
	return "Market yard: animals you buy in the shop wait here"


## Selling alive (8.4): hold E at the market yard with the animals on your rope.
func _sell_prompt(led: Array) -> String:
	var sell: Array = []
	var total := 0
	for a: Dictionary in led:
		if not is_same(a.get("keeps"), true):
			sell.append(a)
			total += FarmLead.price(a)
	if sell.is_empty():
		return "%s is marked Keeps: not for sale here" % Game.cap_first(Game.animal_label(led[0]))
	return "Hold E: sell %s alive for %s" % [FarmMarket.herd_text(sell), Defs.money(total)]


func _market_use(p: Node) -> void:
	var sc := FarmHands.held_crate(_me())
	if FarmLead.led_by(_me()).is_empty() and sc > 0 and FarmMarket.for_sale.has(sc):
		get_tree().create_timer(0.8).timeout.connect(func() -> void:
			if Input.is_action_pressed("interact") and FarmHands.held_crate(_me()) == sc:
				Game.request("farm_sellcrate")
				SoundDirector.at("cash", (p as Node3D).global_position))
		return
	if not FarmLead.led_by(_me()).is_empty():
		if _sell_prompt(FarmLead.led_by(_me())).begins_with("Hold E"):
			get_tree().create_timer(0.8).timeout.connect(func() -> void:
				if Input.is_action_pressed("interact") and not FarmLead.led_by(_me()).is_empty():
					Game.request("farm_sell")
					SoundDirector.at("cash", (p as Node3D).global_position))
		return
	var n := FarmHands.held_crate(_me())
	var birds := FarmMarket.waiting(true)
	var rows := FarmMarket.in_crate(n)
	if n > 0 and not rows.is_empty() and (birds.is_empty() or rows.size() >= FarmHands.CRATE_BIRDS):
		Game.request("farm_back")
	elif not birds.is_empty():
		Game.request("farm_crate")
	else:
		return
	SoundDirector.at("putdown", (p as Node3D).global_position)


func _desk_prompt(_p: Node) -> String:
	var all := FarmMarket.waiting()
	if all.is_empty():
		return ""
	var pairs := FarmMarket.deliverable()
	if pairs.is_empty():
		return "Delivery needs a house with room: build %s first (T)" % FarmHouses.needs_text(String(all[0].type))
	var rows: Array = []
	for pr: Array in pairs:
		rows.append(pr[0])
	return "E: Deliver %s for me - %s, at the ranch 6:00 tomorrow" % [FarmMarket.herd_text(rows), Defs.money(FarmMarket.delivery_fee(rows))]


func _desk_use(p: Node) -> void:
	if not FarmMarket.deliverable().is_empty():
		Game.request("farm_deliver")
		SoundDirector.at("pop", (p as Node3D).global_position)


# ------------------------------------------------------------------ houses
## The well gives buckets of water; the barn storage hands out sacks of animal feed (both things in the hands).
func _build_well_and_feed() -> void:
	if Spots.has("well"):
		Interactable.make(self, _ground(Spots.at("well")) + Vector3(0, 1.0, 0), 3.2,
			func(_p: Node) -> String: return _well_prompt(),
			func(p: Node) -> void: _well_use(p), "Well")
	if Spots.has("parking"):
		Interactable.make(self, _ground(Spots.at("parking")) + Vector3(0, 1.0, 0), 4.0,
			func(_p: Node) -> String: return _sack_prompt(),
			func(p: Node) -> void: _sack_use(p), "FeedStore")


func _well_prompt() -> String:
	match FarmCare.well_job(_me()):
		"take":
			return "E: Take a bucket of water from the well"
		"fill":
			return "E: Fill the bucket at the well"
	return ""


func _well_use(p: Node) -> void:
	if FarmCare.well_job(_me()) != "":
		Game.request("farm_well")
		SoundDirector.at("splash", (p as Node3D).global_position)


func _sack_prompt() -> String:
	if not FarmHands.items_live() or not FarmHands.hands_free(_me()) or FarmHouses.ids().is_empty():
		return ""
	var n := int(Game.inventory.get("feed", 0))
	return "E: Take a sack of animal feed (%d in the storage)" % n if n > 0 else ""


func _sack_use(p: Node) -> void:
	if _sack_prompt() != "":
		Game.request("farm_sack")
		SoundDirector.at("pickup", (p as Node3D).global_position)


func _make_house(id: String) -> void:
	var n := Node3D.new()
	n.name = "House_" + id
	add_child(n)
	_houses[id] = n
	var fixed := FarmHouses.is_fixed(id)
	var feed := _ground(FarmHouses.feed_pos(id))
	var wat := _ground(FarmHouses.water_pos(id))
	var site := FarmHouses.site_of(id)
	var yaw := float(int(site.get("r", 0))) * PI * 0.5 if not site.is_empty() else 0.0
	if not fixed:
		Interactable.make(n, feed + Vector3(0, 0.6, 0), 2.3,
			func(_p: Node) -> String: return _fill_prompt(id, true),
			func(p: Node) -> void: _fill_use(id, true, p), "Feed")
	else:
		# a fixed pen of the map has its feed trough already: it gets a water trough beside it
		var parts: Array = []
		FarmHouseParts._trough(parts, 0.0, 0.0, FarmHouseParts.TIN, Color("#6f7e88", 0.0))
		var tr := _vc_node(parts, n)
		tr.position = wat
		tr.rotation.y = PI * 0.5
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.6, 0.55, 0.6)
		cs.shape = bs
		sb.add_child(cs)
		n.add_child(sb)
		sb.position = wat + Vector3(0, 0.275, 0)
	Interactable.make(n, wat + Vector3(0, 0.6, 0) + (Vector3(0, 0, -1.6) if fixed else Vector3.ZERO), 2.3,
		func(_p: Node) -> String: return _fill_prompt(id, false),
		func(p: Node) -> void: _fill_use(id, false, p), "Water")
	# what is in the troughs
	if not fixed:
		var ff := Props.box(Vector3(0.4, 0.14, 1.36), Color("#d8b25a"), feed + Vector3(0, 0.36, 0), n, 0.0)
		ff.name = "FeedFill"
		ff.rotation.y = yaw
		ff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wf := Props.box(Vector3(0.4, 0.05, 1.36), Color("#7fb6d6"), wat + Vector3(0, 0.4, 0), n, 0.0)
	wf.name = "WaterFill"
	wf.rotation.y = yaw if not fixed else PI * 0.5
	wf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# birds: the nest box
	# (the art seat's nest box has a closed lid: then the eggs are told by the prompt and the card, not drawn)
	var art_nest := not fixed and FarmHouseParts.art_ok(String(site.get("t", "")))
	if FarmHouses.takes_list(id).has("coop"):
		var nest := _ground(FarmHouses.nest_pos(id))
		var eggs := Node3D.new()
		eggs.name = "Eggs"
		n.add_child(eggs)
		eggs.position = nest + Vector3(0, 0.72 if not fixed else 0.5, 0)
		eggs.visible = not art_nest
		eggs.rotation.y = yaw
		var em := SphereMesh.new()
		em.radius = 0.055
		em.height = 0.14
		em.radial_segments = 8
		em.rings = 4
		for i in 6:
			var e := MeshInstance3D.new()
			e.mesh = em
			e.material_override = Toon.mat(Color("#fbf1dc") if i % 3 != 1 else Color("#d9b48a"), 0.0)
			e.position = Vector3(0.05 + 0.13 * float(i % 2) - 0.1, 0.0, -0.4 + 0.16 * float(i))
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			eggs.add_child(e)
		Interactable.make(n, nest + Vector3(0, 0.8, 0), 2.2,
			func(_p: Node) -> String: return _nest_prompt(id),
			func(p: Node) -> void: _nest_use(id, p), "Nest")
	# the crate: let the birds out anywhere at the house
	var y := FarmHouses.yard(id)
	Interactable.make(n, _ground(FarmHouses.center(id)) + Vector3(0, 0.8, 0), maxf(y.size.x, y.size.y) * 0.5 + 3.0,
		func(_p: Node) -> String: return _crate_prompt(id),
		func(p: Node) -> void: _crate_use(id, p), "Crate")
	Interactable.make(n, _ground(FarmHouses.gate_pos(id)) + Vector3(0, 0.9, 0), 3.4,
		func(_p: Node) -> String: return _crate_prompt(id, true),
		func(p: Node) -> void: _crate_use(id, p, true), "GateUse")
	if fixed:
		return
	# the sign and the gate of a built house
	var xf := FarmHouses._xf(site)
	var sp := FarmHouseParts.spots(String(site.t))
	var sg: Vector2 = sp.sign
	var sign_l := _label(n, xf * Vector3(sg.x, 1.33, sg.y - 0.1), 26)
	sign_l.name = "Sign"
	sign_l.rotation.y = yaw + PI
	sign_l.line_spacing = -6.0
	var g: Vector2 = sp.gate
	var hinge := Node3D.new()
	hinge.name = "Gate"
	n.add_child(hinge)
	hinge.position = xf * Vector3(g.x - FarmHouseParts.GATE_W * 0.5 + 0.02, 0.0, g.y)
	hinge.rotation.y = yaw
	var leaf: Node3D = Props.load_model(FarmHouseParts.ART_DIR + "house_gate_leaf.glb", 1.0, 0.0) if ResourceLoader.exists(FarmHouseParts.ART_DIR + "house_gate_leaf.glb") else null
	if leaf != null:
		hinge.add_child(leaf)        # the art seat's plank gate (hinge at its origin, the leaf along +X)
	else:
		_vc_node(FarmHouseParts.gate_leaf(), hinge)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2 | 128
	area.monitorable = false
	var acs := CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(2.6, 2.2, 3.4)
	acs.shape = gate_box
	area.add_child(acs)
	n.add_child(area)
	area.position = xf * Vector3(g.x, 1.1, g.y)
	area.rotation.y = yaw
	area.body_entered.connect(func(_b: Node) -> void: _gate(hinge, area, yaw))
	area.body_exited.connect(func(_b: Node) -> void: _gate(hinge, area, yaw))


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)


## The gate swings into the yard while somebody stands in the gateway, and shuts behind them.
func _gate(hinge: Node3D, area: Area3D, yaw: float) -> void:
	if not is_instance_valid(hinge) or not is_instance_valid(area):
		return
	var open := area.get_overlapping_bodies().size() > 0
	var want := yaw + (-1.75 if open else 0.0)
	if is_equal_approx(float(hinge.get_meta("want", yaw)), want):
		return
	hinge.set_meta("want", want)
	var tw := hinge.create_tween()
	tw.tween_property(hinge, "rotation:y", want, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	SoundDirector.at("putdown", hinge.global_position, 0.0, 0.8 if open else 0.65)


func _update_all() -> void:
	var now := Game.abs_hours()
	for id: String in _houses:
		var n: Node3D = _houses[id]
		if not is_instance_valid(n) or not FarmHouses.exists(id):
			continue
		var ff := n.get_node_or_null("FeedFill") as MeshInstance3D
		if ff:
			var lv := FarmHouses.level(id, true, now)
			ff.visible = lv > 0
			ff.scale.y = 1.0 if lv == 2 else 0.45
		var wf := n.get_node_or_null("WaterFill") as MeshInstance3D
		if wf:
			var lw := FarmHouses.level(id, false, now)
			wf.visible = lw > 0
			wf.position.y = _ground(FarmHouses.water_pos(id)).y + (0.44 if lw == 2 else 0.31)
		var eggs := n.get_node_or_null("Eggs")
		if eggs:
			var c := FarmCare.nest_count(id)
			for i in eggs.get_child_count():
				(eggs.get_child(i) as Node3D).visible = i < c
		var sign_l := n.get_node_or_null("Sign") as Label3D
		if sign_l:
			var need: Array = []
			if FarmHouses.count_in(id) > 0:
				if not FarmHouses.fed(id, now):
					need.append("feed")
				if not FarmHouses.watered(id, now):
					need.append("water")
			sign_l.text = "%s\n%d of %d%s" % [Game.cap_first(FarmHouses.label(id)), FarmHouses.count_in(id), FarmHouses.cap(id), "" if need.is_empty() else "  ·  needs " + " + ".join(PackedStringArray(need))]
			sign_l.modulate = Color(1, 1, 1) if need.is_empty() else Color(1.0, 0.82, 0.78)


# ------------------------------------------------------------------ prompts
func _fill_prompt(id: String, is_feed: bool) -> String:
	if not FarmHouses.exists(id):
		return ""
	var now := Game.abs_hours()
	var what := "feed" if is_feed else "water"
	var until := FarmHouses.feed_until(id) if is_feed else FarmHouses.water_until(id)
	var txt := FarmHouses.level_text(id, is_feed, now)
	if until > now + FarmHouses.DAY_H - 0.5:
		return "%s trough: %s" % [what.capitalize(), txt]
	var here := FarmHouses.feed_pos(id) if is_feed else FarmHouses.water_pos(id)
	if is_feed and not FarmHands.has_feed(_me(), here):
		return "Feed trough: %s - bring a sack of animal feed" % txt
	if not is_feed and not FarmHands.has_water(_me()):
		return "Water trough: %s - bring a bucket of water from the well" % txt
	return "E: Fill the %s trough (%s)" % [what, txt]


func _fill_use(id: String, is_feed: bool, p: Node) -> void:
	Game.request("farm_feed" if is_feed else "farm_water", [id])
	if p and p.has_method("use_tool"):
		p.use_tool("feed_bucket" if is_feed else "watering_can")
	if is_feed:
		Settings.tutorial_event("feed")


func _nest_prompt(id: String) -> String:
	if FarmHands.held_crate(_me()) > 0:
		return ""
	var d := FarmCare.nest_ready(id)
	if d.is_empty():
		return "Nest box: no eggs yet" if FarmHouses.count_in(id) > 0 else ""
	var parts: Array = []
	for k: String in d:
		parts.append(Defs.count_text(k, int(d[k])))
	return "E: Collect %s" % Defs.list_text(parts)


func _nest_use(id: String, p: Node) -> void:
	if FarmCare.nest_ready(id).is_empty():
		return
	Game.request("farm_nest", [id])
	SoundDirector.at("pop", (p as Node3D).global_position)


## gate: asked at the gateway (only there an empty crate is offered to fill, so the hens' cards stay in reach)
func _crate_prompt(id: String, gate: bool = false) -> String:
	var led := FarmLead.led_by(_me())
	if not led.is_empty():
		var fit := FarmLead.fits(_me(), id)
		if fit.is_empty():
			if not FarmHouses.takes(id, String(led[0].type)):
				return "The %s is not for %s" % [FarmHouses.label(id), Defs.animal_plural(String(led[0].type))]
			return "The %s is full (%d of %d)" % [FarmHouses.label(id), FarmHouses.count_in(id), FarmHouses.cap(id)]
		return "E: Let %s into the %s (room for %d)" % [FarmMarket.herd_text(fit), FarmHouses.label(id), FarmHouses.room(id)]
	var n := FarmHands.held_crate(_me())
	var rows := FarmMarket.in_crate(n)
	var truck := false
	if FarmHands.holds_bird(_me()) and not rows.is_empty():
		if not FarmHouses.takes(id, String(rows[0].type)):
			return "The %s is not for birds" % FarmHouses.label(id)
		return "E: Let %s go in the %s" % [Game.animal_label(rows[0]), FarmHouses.label(id)] if FarmHouses.room(id) > 0 else "The %s is full" % FarmHouses.label(id)
	if rows.is_empty():
		if n > 0:
			# an empty crate in the hands: birds of this house can go in it, to be sold alive at the market
			var sell := FarmMarket.sellable_at(id)
			if not gate or FarmHands.holds_bird(_me()) or sell.is_empty():
				return ""
			return "E: Put %s in the crate (to sell them alive at the market)" % FarmMarket.herd_text(sell.slice(0, FarmHands.CRATE_BIRDS))
		for cn: int in FarmMarket.crates_parked_at(id):
			rows.append_array(FarmMarket.in_crate(cn))
		truck = true
	if rows.is_empty():
		return _unload_prompt(id)
	if not FarmHouses.takes(id, String(rows[0].type)):
		return "The %s is not for birds" % FarmHouses.label(id)
	var room := FarmHouses.room(id)
	if room <= 0:
		return "The %s is full (%d of %d)" % [FarmHouses.label(id), FarmHouses.count_in(id), FarmHouses.cap(id)]
	return "E: Let %s out %s (room for %d)" % [FarmMarket.herd_text(rows), "of the truck into the %s" % FarmHouses.label(id) if truck else "at the %s" % FarmHouses.label(id), room]


func _crate_use(id: String, p: Node, gate: bool = false) -> void:
	if not FarmLead.led_by(_me()).is_empty():
		if _crate_prompt(id).begins_with("E:"):
			Game.request("farm_unlead", [id])
			SoundDirector.at("putdown", (p as Node3D).global_position)
		return
	var line := _crate_prompt(id, gate)
	if line.begins_with("E: Put"):
		Game.request("farm_encrate", [id])
		SoundDirector.at("putdown", (p as Node3D).global_position)
	elif line.begins_with("E:"):
		Game.request("farm_unload" if line == _unload_prompt(id) else "farm_uncrate", [id])
		SoundDirector.at("putdown", (p as Node3D).global_position)


## Big animals in a vehicle parked at the house (FarmLead).
func _unload_prompt(id: String) -> String:
	var rows: Array = []
	for a: Dictionary in FarmLead.parked_at(id):
		if FarmHouses.takes(id, String(a.type)):
			rows.append(a)
	if rows.is_empty():
		return ""
	var room := FarmHouses.room(id)
	if room <= 0:
		return "The %s is full (%d of %d)" % [FarmHouses.label(id), FarmHouses.count_in(id), FarmHouses.cap(id)]
	return "E: Let %s out of the truck into the %s (room for %d)" % [FarmMarket.herd_text(rows.slice(0, room)), FarmHouses.label(id), room]


# ------------------------------------------------------------------ the tailgate: animals on a rope walk up into a vehicle
var _gates: Dictionary = {}     # vehicle name -> Interactable at its tailgate (only while I lead animals)


func _tailgates() -> void:
	var leading := not FarmLead.led_by(_me()).is_empty()
	var w := get_tree().get_first_node_in_group("world")
	var want := {}
	if leading and w != null:
		for v: Dictionary in Game.vehicles:
			var vname := String(v.get("name", ""))
			if not FarmLead.carries_animals(String(v.get("type", ""))):
				continue
			var car := w.call("get_vehicle", vname) as Node3D
			if car != null:
				want[vname] = car
	for vname: String in _gates.keys():
		if not want.has(vname) or not is_instance_valid(_gates[vname]):
			if is_instance_valid(_gates[vname]):
				(_gates[vname] as Node).queue_free()
			_gates.erase(vname)
	for vname: String in want:
		if _gates.has(vname):
			continue
		var car: Node3D = want[vname]
		var vn := vname
		_gates[vname] = Interactable.make(car, car.global_transform * Vector3(0, 1.0, 2.6), 2.8,
			func(_p: Node) -> String: return _tailgate_prompt(vn),
			func(p: Node) -> void: _tailgate_use(vn, p), "FarmTailgate")


func _tailgate_prompt(vname: String) -> String:
	var led := FarmLead.led_by(_me())
	if led.is_empty():
		return ""
	if FarmLead.needs_rack(vname):
		return "E: Fit a stock rack to the pickup - %s (then 2 pigs, sheep or goats ride along)" % Defs.money(FarmLead.RACK_PRICE)
	var fit := FarmLead.load_fits(_me(), vname)
	if fit.is_empty():
		return "No room in here for %s (a pickup takes 2 pigs, sheep or goats; cows need a stock trailer)" % FarmMarket.herd_text(led)
	return "E: Load %s into the %s" % [FarmMarket.herd_text(fit), FarmLead.vehicle_name(vname)]


func _tailgate_use(vname: String, p: Node) -> void:
	if _tailgate_prompt(vname).begins_with("E: Fit"):
		Game.request("farm_rack", [vname])
		SoundDirector.at("putdown", (p as Node3D).global_position)
		return
	if _tailgate_prompt(vname).begins_with("E:"):
		Game.request("farm_load", [vname])
		SoundDirector.at("putdown", (p as Node3D).global_position)


# ------------------------------------------------------------------ the stock rack on a pickup (FarmLead.racks)
## Slatted wooden sides around the pickup bed, drawn on every PC for every pickup that has one.
func _update_racks() -> void:
	var w := get_tree().get_first_node_in_group("world")
	if w == null:
		return
	for v: Dictionary in Game.vehicles:
		var vname := String(v.get("name", ""))
		if not FarmLead.is_pickup(String(v.get("type", ""))):
			continue
		var car := w.call("get_vehicle", vname) as Vehicle
		if car == null or car.cargo_root == null or car.cargo_root.get_parent() == null:
			continue
		var holder := car.cargo_root.get_parent() as Node3D
		var old := holder.get_node_or_null("FarmRack")
		var want := FarmLead.racks.has(vname)
		if old != null and not want:
			old.queue_free()
		elif old == null and want:
			holder.add_child(rack_model(car.cargo_bed(), car.cargo_root.transform))


static func rack_model(bed: Dictionary, xf: Transform3D) -> Node3D:
	var root := Node3D.new()
	root.name = "FarmRack"
	root.transform = xf
	var pos: Vector3 = bed.get("pos", Vector3.ZERO)
	var size: Vector2 = bed.get("size", Vector2(1.2, 1.6))
	var hw := size.x * 0.5
	var hl := size.y * 0.5
	var wood := Color("#9a7048")
	var dark := Color("#6e4c30")
	for sx: float in [-1.0, 1.0]:
		for z: float in [-hl + 0.04, 0.0, hl - 0.04]:
			Props.box(Vector3(0.06, 0.62, 0.06), dark, pos + Vector3(sx * (hw - 0.03), 0.31, z), root, 0.0)
		for y: float in [0.24, 0.44, 0.62]:
			Props.box(Vector3(0.04, 0.07, size.y), wood, pos + Vector3(sx * (hw - 0.03), y, 0.0), root, 0.0)
	for y: float in [0.24, 0.44, 0.62]:
		Props.box(Vector3(size.x, 0.07, 0.04), wood, pos + Vector3(0.0, y, -hl + 0.03), root, 0.0)
	return root


# ------------------------------------------------------------------ the art seat's staged house models
var _stages: Dictionary = {}      # site id -> Node3D of the stage model shown (meta "stage")


func _update_stages() -> void:
	var seen := {}
	for s: Dictionary in BuildExt.sites:
		var tid := String(s.get("t", ""))
		if not FarmHouseParts.is_house(tid) or not FarmHouseParts.art_ok(tid):
			continue
		var sid := int(s.id)
		var st := FarmHouseParts.art_stage(s)
		if st <= 0:
			continue
		seen[sid] = true
		var have: Node3D = _stages.get(sid)
		if have != null and is_instance_valid(have) and int(have.get_meta("stage", 0)) == st:
			continue
		if have != null and is_instance_valid(have):
			have.queue_free()
		var path := FarmHouseParts.art_path(tid, st)
		var m: Node3D = Props.load_model(path, 1.0, 0.0) if ResourceLoader.exists(path) else null
		if m == null:
			_stages.erase(sid)
			continue
		var holder := Node3D.new()
		holder.name = "Stage_s%d" % sid
		holder.set_meta("stage", st)
		add_child(holder)
		holder.transform = FarmHouses._xf(s)
		holder.add_child(m)
		_stages[sid] = holder
	for sid: int in _stages.keys():
		if not seen.has(sid):
			if is_instance_valid(_stages[sid]):
				(_stages[sid] as Node).queue_free()
			_stages.erase(sid)
