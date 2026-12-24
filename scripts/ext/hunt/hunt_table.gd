class_name HuntTable
extends RefCounted
## Hunt seat: the butcher table (lay a quarter on the board, one knife line per cut, the wrapped parcels
## pile up on the table, pack them into a crate), the butcher post beside it (farm animals) and The Honest
## Cut's buying door. Where they stand is asked from the spots table (scripts/spots.gd); until the map
## and the barn name those spots, HuntZones.TEST_SPOTS puts a table and a post by today's barn and a
## test buying door inside the ranch gate.
## The knife itself (lines, holding E) is scripts/ext/hunt/hunt_carcass.gd; the host's rules are in
## scripts/ext/hunt_ext.gd.

## One table per spot id. yaw = which way the side you stand at looks (the model's +Z).
const SPOTS: Array[String] = ["butcher_table"]
const YAW := {"butcher_table": PI * 0.5}
const BOARD := Vector3(0.1, 0.93, 0.0)       # the middle of the cutting board, in the table's own space
const PARCELS := Vector3(0.61, 0.9, 0.0)     # where the wrapped cuts pile up (the free end of the table, right of the quarter)
const CRATE := 12                            # cuts in one crate for the trip
const DOOR_REACH := 4.5
const POST_REACH := 3.6                      # how close to the straw bed you stand to butcher a led animal
const BUTCHER_HOLD := 2.0                    # seconds E is held on "Butcher (cannot be undone)"
const DOOR_VEHICLE_M := 16.0                 # a pickup parked this close to the buying door is sold from too

## Per table: sp = the species of the quarter on the board ("" = empty), m = cut lines done,
## out = wrapped cuts lying on the table, meat = their item id.
static var tables: Array = []


static func reset() -> void:
	tables = []
	for i in SPOTS.size():
		tables.append({"sp": "", "m": 0, "out": 0, "meat": ""})


## [position on the ground, yaw] of table ti, or [] while its spot has no place.
static func spot(ti: int) -> Array:
	HuntZones.ensure_spots()
	if ti < 0 or ti >= SPOTS.size() or not Spots.has(SPOTS[ti]):
		return []
	var p := Spots.at(SPOTS[ti])
	return [Vector3(p.x, MapBuilder.height(p.x, p.z), p.z), float(YAW.get(SPOTS[ti], 0.0))]


## The butcher post's straw bed: [middle of the bed on the ground, the bed's yaw], or [] while it has no place.
static func post() -> Array:
	HuntZones.ensure_spots()
	if not Spots.has("butcher_post"):
		return []
	var p := Spots.at("butcher_post")
	return [Vector3(p.x, MapBuilder.height(p.x, p.z), p.z), float(YAW.get("butcher_table", 0.0))]


## The farm animal a player leads on the rope: the farm seat marks its row with at = "lead:<peer>". {} = none.
static func led_animal(peer: int) -> Dictionary:
	var tag := "lead:%d" % peer
	for a: Variant in Game.animals:
		if a is Dictionary and String((a as Dictionary).get("at", "")) == tag:
			return a
	return {}


## Why this animal may not be butchered ("" = it may): keepers, babies, horses and bees stay.
static func refusal(a: Dictionary) -> String:
	var type := String(a.get("type", ""))
	var nm := Game.cap_first(Game.animal_label(a)) if Defs.ANIMALS.has(type) else "That animal"
	if not Defs.FULL_ANIMALS.has(type):
		return "%s is not for the table." % nm
	var row: Dictionary = Defs.FULL_ANIMALS[type]
	if a.get("keeps", false) is bool and bool(a.get("keeps", false)):
		return "%s is a keeper (the heart on its card): it stays." % nm
	if not (row.has("cuts") or row.has("bird")):
		return "%s is not for the table." % nm
	if Game.is_baby(a):
		return "%s is too young. Let it grow up first." % nm
	if row.has("grow_days") and not (a.get("grown", false) is bool and bool(a.get("grown", false))):
		return "%s is not grown yet. Raise it first." % nm
	return ""


## A carcass already lies on the straw bed.
static func bed_taken() -> bool:
	var ps := post()
	if ps.is_empty():
		return true
	for row: Dictionary in HuntExt.carcasses:
		if Vector2(float(row.x) - (ps[0] as Vector3).x, float(row.z) - (ps[0] as Vector3).z).length() < 2.0:
			return true
	return false


static func _post_prompt(p: Node) -> String:
	var pl := p as Player
	if pl == null:
		return ""
	var a := led_animal(pl.peer_id)
	if a.is_empty():
		# a carcass on the straw: the knife's lines answer E, not the post
		return "" if bed_taken() else "Butcher post: lead a grown animal here on its rope"
	var why := refusal(a)
	if why != "":
		return why
	if bed_taken() and not Defs.FULL_ANIMALS[String(a.type)].has("bird"):
		return "The straw bed is taken: finish the carcass lying there first"
	if Defs.FULL_ANIMALS[String(a.type)].has("bird"):
		return "Hold E: Pluck and dress %s (cannot be undone)" % Game.animal_label(a)
	return "Hold E: Butcher %s (cannot be undone)" % Game.animal_label(a)


static func _post_press(p: Node) -> void:
	var pl := p as Player
	if pl == null or not pl.is_local or HuntCarcass.inst == null:
		return
	var a := led_animal(pl.peer_id)
	if a.is_empty() or refusal(a) != "":
		return
	HuntCarcass.inst.begin_hold(int(a.get("id", 0)))


static func door() -> Vector3:
	HuntZones.ensure_spots()
	if not Spots.has("butcher_door"):
		return Vector3.INF
	var p := Spots.at("butcher_door")
	return Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)


## Tables, the post and the buying door. Built once per world on every PC.
static func build(root: Node3D) -> void:
	if tables.size() != SPOTS.size():
		reset()
	var holder := Node3D.new()
	holder.name = "HuntPlaces"
	root.add_child(holder)
	for ti in SPOTS.size():
		var sp := spot(ti)
		if sp.is_empty():
			continue
		var t := Props.load_model(HuntDefs.DIR + "butcher_table.glb", 1.0, 0.0)
		if t == null:
			t = Node3D.new()
		t.name = "ButcherTable%d" % ti
		holder.add_child(t)
		t.position = sp[0]
		t.rotation.y = float(sp[1])
		Props.set_vis_range(t, 110.0)
		_solid(t, Vector3(1.8, 0.92, 0.9), Vector3(0, 0.46, 0))
	if Spots.has("butcher_post"):
		var pp := Spots.at("butcher_post")
		var post := Props.load_model(HuntDefs.DIR + "butcher_post.glb", 1.0, 0.0)
		if post:
			post.name = "ButcherPost"
			holder.add_child(post)
			post.position = Vector3(pp.x, MapBuilder.height(pp.x, pp.z) + 0.02, pp.z)
			post.rotation.y = float(YAW.get("butcher_table", 0.0))
			Props.set_vis_range(post, 110.0)
		Interactable.make(holder, Vector3(pp.x, MapBuilder.height(pp.x, pp.z) + 0.5, pp.z), POST_REACH, _post_prompt, _post_press, "ButcherPostUse")
	var d := door()
	# --- social seat --- on the new map the shop carries its name twice already (the board over its door and the
	# art seat's pylon): no third name board here; the door is marked like every buying door (OrdersNet)
	if d != Vector3.INF and MapPlan.on() and not Settings.cl_yard and not MapPlan.place("butcher").is_empty():
		Interactable.make(holder, d + Vector3(0, 1.0, 0), DOOR_REACH, _door_prompt, _door_press, "HonestCutDoorUse")
		d = Vector3.INF
	if d != Vector3.INF:
		var s := Props.load_model(HuntDefs.DIR + "sign_antler.glb", 1.0, 0.3)
		if s == null:
			s = Node3D.new()
		s.name = "HonestCutDoor"
		holder.add_child(s)
		s.position = d
		var gate := Spots.at("gate")
		s.rotation.y = atan2(gate.x - d.x, gate.z - d.z) if Spots.has("gate") else 0.0
		HuntZones.board_text(s, "THE HONEST CUT", "buying door\nWrapped cuts, quarters,\nhides and pelts.\nFair prices, paid at once.")
		Props.set_vis_range(s, 110.0)
		_solid(s, Vector3(1.5, 2.2, 0.16), Vector3(0, 1.1, -0.04))
		Interactable.make(holder, d + Vector3(0, 1.0, 0), DOOR_REACH, _door_prompt, _door_press, "HonestCutDoorUse")


static func _solid(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	body.add_child(cs)
	parent.add_child(body)


static func _door_prompt(p: Node) -> String:
	var pl := p as Player
	if pl == null:
		return ""
	var goods := HuntExt.sellables(pl.peer_id)
	if goods.is_empty():
		return "The Honest Cut buys wrapped cuts, quarters, hides and pelts"
	return "E: Sell %s for %s" % [sale_text(goods), Defs.money(sale_sum(goods, Game.day))]


static func _door_press(p: Node) -> void:
	var pl := p as Player
	if pl and pl.is_local and not HuntExt.sellables(pl.peer_id).is_empty():
		Game.request("hunt_sell", [])


## day >= 0: the butcher's product of that day pays 1.5 times (--- social seat --- OrdersData.specials).
static func sale_sum(goods: Dictionary, day: int = -1) -> int:
	var sum := 0
	for kind: String in goods:
		sum += int(goods[kind]) * unit_price(kind, day)
	return sum


## One unit at The Honest Cut on that day (day -1 = without the special).
static func unit_price(kind: String, day: int = -1) -> int:
	var p := HuntDefs.butcher_price(kind)
	if day >= 0 and OrdersExt.ON and String(OrdersData.specials(day).get("butcher", "")) == kind:   # --- social seat ---
		p = int(round(p * OrdersData.SPECIAL))
	return p


## "8 venison cuts, 1 deer hide"
static func sale_text(goods: Dictionary) -> String:
	var parts: Array = []
	for kind: String in goods:
		if Defs.ITEMS.has(kind):
			parts.append(Defs.count_text(kind, int(goods[kind])))
		else:
			parts.append(ItemsDefs.text(kind, int(goods[kind]), 0))
	return ", ".join(parts)


## Check a table's row from a save or from the host.
static func clean(v: Variant) -> Array:
	var out: Array = []
	var rows: Array = v if v is Array else []
	for i in SPOTS.size():
		var t := {"sp": "", "m": 0, "out": 0, "meat": ""}
		if i < rows.size() and rows[i] is Dictionary:
			var r: Dictionary = rows[i]
			var sp: Variant = r.get("sp", "")
			if sp is String and HuntDefs.known(sp) and HuntDefs.cuts_per_quarter(sp) > 0:
				t.sp = sp
				t.m = clampi(int(Game._num(r.get("m", 0), 0.0)), 0, HuntDefs.full_mask(HuntDefs.cuts_per_quarter(sp)) - 1)
			var meat: Variant = r.get("meat", "")
			var n := clampi(int(Game._num(r.get("out", 0), 0.0)), 0, HuntDefs.TABLE_MAX_PARCELS)
			if meat is String and Defs.ITEMS.has(meat) and String(Defs.ITEMS[meat].kind) == "meat" and n > 0:
				t.meat = meat
				t.out = n
		out.append(t)
	return out
