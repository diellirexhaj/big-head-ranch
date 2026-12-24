class_name StoryGuide
extends RefCounted
## Where the open step sends THIS player, what the objective line says, the map pins, the chores list and
## the "What now?" lines. Read-only: everything here looks at the state, nothing changes it (except this
## player's own choice of a checklist line, which is never sent).

const DRIVE_FROM := 140.0     ## further than this on foot: "hop in the pickup" first
const NEAR_REACH := 500.0


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func me() -> Player:
	var t := _tree()
	return t.get_first_node_in_group("local_player") as Player if t else null


## Where this player is on the map (the car when seated, the shop door while inside a shop).
static func my_pos() -> Vector2:
	var p := me()
	if p == null:
		return Vector2.INF
	var body: Node3D = p.seat_vehicle if p.seat_vehicle is Node3D and is_instance_valid(p.seat_vehicle) else p
	var gp := body.global_position
	var room := StoreInteriors.room_of(gp)
	if room != "":
		gp = StoreInteriors.outside(room)
	return Vector2(gp.x, gp.z)


static func holding(kind: String) -> bool:
	var held := ItemsExt.held(Net.my_id())
	if held.size() > 0 and String(held[0]) == kind:
		return true
	var p := me()
	return p != null and String(p.carrying).begins_with("item:%s" % kind)


static func nearest_car(from: Vector2, within: float) -> Vector2:
	var t := _tree()
	var w: Node = t.get_first_node_in_group("world") if t else null
	if w == null or not ("vehicles_root" in w) or w.vehicles_root == null:
		return Vector2.INF
	var best := Vector2.INF
	var bd := within
	for v: Node in w.vehicles_root.get_children():
		if v is Vehicle and String((v as Vehicle).vtype) != "sled" and not HaulDefs.is_trailer(String((v as Vehicle).vtype)):   # trailers and barrows are not driven
			var vp := Vector2((v as Vehicle).global_position.x, (v as Vehicle).global_position.z)
			if vp.distance_to(from) < bd:
				bd = vp.distance_to(from)
				best = vp
	return best


static var _range_node: Node3D = null
static var _range_next := 0


## Where the firing line of the gun range is (its node in the world, so a re-housed range is found too).
static func _range_spot() -> Vector2:
	if (_range_node == null or not is_instance_valid(_range_node)) and Time.get_ticks_msec() > _range_next:
		_range_next = Time.get_ticks_msec() + 5000      # a world without a range is not searched every tick
		var tr := _tree()
		_range_node = tr.root.find_child("GunRange", true, false) as Node3D if tr != null else null
	if _range_node == null:
		return Vector2.INF
	return Vector2(_range_node.global_position.x, _range_node.global_position.z)


## The run-down start (start seat): for a repair, the material when it is missing and not in the hands, else the
## repair's E spot; for the stove, a log from the woodpile, else the stove. {} = no rule.
static func _start_target(kind: String, tag: String) -> Dictionary:
	if kind == "stove_lit":
		if StartExt.stove:
			return {}
		if holding("log") or holding("firewood"):
			var sp := StartExt.point("cabin", StartDefs.CABIN.cabin_stove)
			return {"pos": Vector2(sp.x, sp.z), "title": "Stove"}
		var wp := StartExt.woodpile_pos()
		return {"pos": Vector2(wp.x, wp.z), "title": "Logs at the woodpile", "fetch": true}
	if kind != "repair":
		return {}
	var rid := ""
	for id: String in StartDefs.ORDER:
		if String(StartDefs.REPAIRS[id].tag) == tag and not StartExt.is_done(id) and StartExt.open_repair(id):
			rid = id
			break
	if rid == "":
		return {}
	var miss := StartExt.missing(rid)
	var rb := StartExt.point("barn", StartDefs.BARN.rubble_planks)
	if int(miss[0]) > 0 and not holding("wood") and not (int(miss[1]) > 0 and holding("stone")):
		return {"pos": Vector2(rb.x, rb.z), "title": "Old planks", "fetch": true}
	if int(miss[0]) == 0 and int(miss[1]) > 0 and not holding("stone"):
		return {"pos": Vector2(rb.x, rb.z), "title": "Old stone", "fetch": true}
	var rp := StartExt.repair_pos(rid)
	return {"pos": Vector2(rp.x, rp.z), "title": String(StartDefs.REPAIRS[rid].name).capitalize()}


## Things the story points at that other seats keep as data, not as nodes in a group: Grandpa's loose hens
## (the farm seat's rows "at": "loose") and the nearest wild land to clear (the land seat's task).
static func _near_thing(what: String, from: Vector2) -> Vector2:
	if what == "loose_hen":
		var best := Vector2.INF
		var bd := INF
		for a: Dictionary in Game.animals:
			if String(a.get("at", "")) != "loose":
				continue
			var q := Vector2(Game._num(a.get("lx"), 0.0), Game._num(a.get("lz"), 0.0))
			var w := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("world")
			var node: Variant = w.get("animal_nodes").get(int(a.id)) if w != null and w.get("animal_nodes") is Dictionary else null
			if node is Node3D and is_instance_valid(node):
				q = Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z)
			if q.distance_to(from) < bd:
				bd = q.distance_to(from)
				best = q
		return best
	if what == "story_tree" and LandExt.ON:
		# the nearest standing tree on wild land that may be cleared (the land seat's plots)
		var best := Vector2.INF
		var bd := INF
		for i in LandPlan.count():
			if not LandExt.workable(i) or LandPlan.rect(i).get_center().distance_to(from) > bd + 60.0:
				continue
			for it: Dictionary in LandPlan.items(i):
				if String(it.kind) == "tree" and LandExt.blow_kind(int(it.uid)) == "trunk":
					var q: Vector2 = it.pos
					if q.distance_to(from) < bd:
						bd = q.distance_to(from)
						best = q
		return best
	return Vector2.INF


## The coop's feed and water (the farm seat's troughs): a sack in the hands goes to the feed trough, a full
## bucket to the water trough, an empty one to the well; empty hands go where a sack or a bucket waits.
static func _trough_target(kind: String) -> Dictionary:
	if not FarmHouses.is_fixed("chicken") and FarmHouses.ids().is_empty():
		return {}
	var held := ItemsExt.held(Net.my_id()) if ItemsExt.ON else []
	var hk := String(held[0]) if not held.is_empty() else ""
	if kind == "fed":
		if hk == "feed":
			var fp := FarmHouses.feed_pos("chicken")
			return {"pos": Vector2(fp.x, fp.z), "title": "Feed trough"}
		if int(Game.inventory.get("feed", 0)) > 0 and Spots.has("parking"):
			var st := Spots.at("parking")
			return {"pos": Vector2(st.x, st.z), "title": "Feed in the storage"}
		return {}      # the need's own spot: the shed, where the half sack lies
	if hk == "bucket" and held.size() > 2 and int(held[2]) == 1:
		var wp := FarmHouses.water_pos("chicken")
		return {"pos": Vector2(wp.x, wp.z), "title": "Water trough"}
	return {}          # the need's own spot: the well


static func nearest_in_group(group: String, from: Vector2, within: float) -> Vector2:
	var t := _tree()
	if t == null:
		return Vector2.INF
	var best := Vector2.INF
	var bd := within
	for n: Node in t.get_nodes_in_group(group):
		var n3 := n as Node3D
		if n3 == null or not n3.is_inside_tree() or not n3.is_visible_in_tree():
			continue
		var np := Vector2(n3.global_position.x, n3.global_position.z)
		if np.distance_to(from) < bd:
			bd = np.distance_to(from)
			best = np
	return best


## Where one open link sends this player: {pos (Vector2, INF = nowhere), title, spot}.
static func target(row: Dictionary) -> Dictionary:
	var part: Dictionary = row.part
	var li := int(row.li)
	var link: Dictionary = row.link
	var needs: Array = link.needs
	var spot_id := String(link.at)
	var ni := StoryState.first_open_need(part, li)
	if ni >= 0 and String(needs[ni].at) != "":
		spot_id = String(needs[ni].at)
	var at := StoryDefs.spot(spot_id)
	var title := StoryDefs.spot_name(spot_id) if spot_id != "" else ""
	var here := my_pos()
	var p := me()
	if link.has("talk") and (ni < 0 or String(needs[ni].at) == ""):
		var pp := StoryPeople.pos(String(link.talk))
		if pp != Vector3.INF:
			at = Vector2(pp.x, pp.z)
			title = StoryPeople.name_of(String(link.talk))
	var fetching := false
	if link.has("from"):
		var fr: Array = link.from
		var meter_full := false
		for i in needs.size():
			if bool(needs[i].meter) and StoryState.have(part, li, i) >= int(needs[i].n):
				meter_full = true
		if not meter_full and not holding(String(fr[0])):
			var src := StoryDefs.spot(String(fr[1]))
			if src != Vector2.INF:
				at = src
				title = String(fr[2]) if fr.size() > 2 else StoryDefs.spot_name(String(fr[1]))
				fetching = true
	if link.has("near") and here != Vector2.INF and not fetching:
		var near := nearest_in_group(String(link.near), here, NEAR_REACH)
		if near == Vector2.INF:
			near = _near_thing(String(link.near), here)
		if near != Vector2.INF:
			at = near
	# the run-down start's repairs and stove: the arrow ends where E works - the old planks or stone first when
	# the hands are empty, then the repair's own E spot (the roof's ladder, the door, a coop gap), a log for the stove
	if ni >= 0 and StartExt.ON and StartExt.on and not fetching:
		var st := _start_target(String(needs[ni].k), String(needs[ni].t))
		if not st.is_empty():
			at = st.pos
			title = String(st.title)
			fetching = bool(st.get("fetch", false))
	if ni >= 0 and not fetching:
		var nk := String(needs[ni].k)
		if nk == "sawn" and StartExt.ON and StartExt.on and not holding("log") and not StartExt.saw_log:
			var wpl := StartExt.woodpile_pos()
			if ItemsExt.count_near(wpl, "log", 4.0) > 0:
				at = Vector2(wpl.x, wpl.z)
				title = "Logs at the woodpile"
		elif nk == "collected" and String(needs[ni].t) == "egg" and FarmExt.ON and FarmHouses.is_fixed("chicken"):
			var np := FarmHouses.nest_pos("chicken")
			at = Vector2(np.x, np.z)
			title = "Nest box"
		elif nk == "planted" and StartExt.ON and StartExt.on:
			for i in StartDefs.BRAMBLE_PLOTS:
				if StartExt.overgrown(i):
					var pp3 := RanchSpots.plot(i)
					at = Vector2(pp3.x, pp3.z)
					title = "Bramble to clear"
					break
	# "Hit 3 targets at Hattie's range": the firing line of Bramble's Range (the combat seat's), not Hattie herself
	if ni >= 0 and String(needs[ni].k) == "range_hits":
		var rg := _range_spot()
		if rg != Vector2.INF:
			at = rg
			title = "Bramble's Range"
	# a hen (or a crate of hens) in your arms: the coop's gate, where E lets them in
	if String(link.at) == "coop_site" and FarmExt.ON and FarmHands.held_crate(Net.my_id()) > 0:
		var gp := FarmHouses.gate_pos("chicken")
		at = Vector2(gp.x, gp.z)
		title = "Coop gate"
		fetching = true
	# feed and water: where the sack or the bucket in your hands must go, else where to get one
	if ni >= 0 and String(needs[ni].k) in ["fed", "watered"] and String(link.at) == "coop_site" and not fetching:
		var ft := _trough_target(String(needs[ni].k))
		if not ft.is_empty():
			at = ft.pos
			title = String(ft.title)
	if bool(link.get("car", false)) and here != Vector2.INF and not fetching:
		var car := nearest_car(here, 400.0)
		if car != Vector2.INF:
			at = car
			title = "Pickup"
	if bool(link.get("drive", false)) and p != null and p.seat_vehicle == null and at != Vector2.INF and here.distance_to(at) > DRIVE_FROM:
		var ride := nearest_car(here, 300.0)
		if ride != Vector2.INF and ride.distance_to(here) < here.distance_to(at):
			at = ride
			title = "Hop in the pickup"
	return {"pos": at, "title": title, "spot": spot_id}


## The open link this player follows: their own pick, or the nearest part that must be done.
static func focus_row() -> Dictionary:
	var rows := StoryState.open_links()
	if rows.is_empty():
		return {}
	for row: Dictionary in rows:
		if String((row.part as Dictionary).id) == StoryState.focus:
			return row
	var best := {}
	var bd := INF
	var here := my_pos()
	for row: Dictionary in rows:
		if bool((row.part as Dictionary).opt):
			continue
		if best.is_empty():
			best = row
		if here != Vector2.INF:
			var t: Vector2 = target(row).pos
			if t != Vector2.INF and here.distance_to(t) < bd:
				bd = here.distance_to(t)
				best = row
	if best.is_empty():
		best = rows[0]
	StoryState.focus = String((best.part as Dictionary).id)
	return best


## A checklist line of a part: "Hens and fence 2/5", "Hattie's hunt (2/6)".
static func check_text(part: Dictionary) -> String:
	var chain: Array = part.chain
	var li := int(StoryState.pos.get(String(part.id), 0))
	if li >= chain.size():
		return String(part.short)
	if chain.size() > 1:
		return "%s  %d/%d" % [part.short, li, chain.size()]
	var needs: Array = chain[li].needs
	var sum := 0
	var of := 0
	for ni in needs.size():
		if int(needs[ni].n) > 1:
			if String(needs[ni].k) == "sold_total":
				return "%s  %s of %s" % [part.short, Defs.money(StoryState.have(part, li, ni)), Defs.money(int(needs[ni].n))]
			sum += StoryState.have(part, li, ni)
			of += int(needs[ni].n)
	return "%s  %d/%d" % [part.short, sum, of] if of > 0 else String(part.short)


## Parts shown beside the open step: the step's own, plus this chapter's "beside" milestone.
static func shown_parts() -> Array:
	var out: Array = StoryDefs.parts(StoryState.ch, StoryState.step).duplicate()
	var steps := StoryDefs.steps(StoryState.ch)
	if StoryState.step < steps.size() - 1:
		for part: Dictionary in steps[steps.size() - 1]:
			if bool(part.beside):
				out.append(part)
	return out


static func shown_done(part: Dictionary) -> bool:
	if StoryDefs.parts(StoryState.ch, StoryState.step).has(part):
		return StoryState.part_done(part)
	return StoryState.link_done(part, 0)


## The objective line for this player (StoryExt.hud()).
static func hud() -> Dictionary:
	if StoryState.finished():
		var w := StoryState.wish()
		if not w.is_empty():
			var wn := int(w[5])
			var line := String(w[0]).replace("{0}", StoryDefs.count_text(String(w[3]), int(StoryState.flags.get("wish_n", 0)), wn))
			var wat := StoryDefs.spot(String(w[2]))
			return {"chapter": "GRANDPA'S WISH", "text": line, "why": String(w[1]), "checklist": [],
				"target": Vector3(wat.x, MapBuilder.height(wat.x, wat.y), wat.y) if wat != Vector2.INF else Vector3.ZERO, "title": StoryDefs.spot_name(String(w[2])), "part": ""}
		return {"chapter": StoryDefs.tag(StoryState.ch), "text": String(StoryTexts.AFTER.text), "why": String(StoryTexts.AFTER.why),
			"checklist": [], "target": Vector3.ZERO, "title": "", "part": ""}
	var row := focus_row()
	if row.is_empty():
		return {}
	var part: Dictionary = row.part
	var checklist: Array = []
	var shown := shown_parts()
	if shown.size() > 1:
		for other: Dictionary in shown:
			if String(other.id) != String(part.id) and checklist.size() < 4:
				checklist.append([check_text(other) + ("  (if you like)" if bool(other.opt) else ""), shown_done(other)])
	var t := target(row)
	var at: Vector2 = t.pos
	return {
		"chapter": StoryDefs.tag(StoryState.ch),
		"text": StoryDefs.line_text(row.link, StoryState.haves(part, int(row.li))),
		"why": String((row.link as Dictionary).why),
		"checklist": checklist,
		"target": Vector3(at.x, MapBuilder.height(at.x, at.y), at.y) if at != Vector2.INF else Vector3.ZERO,
		"title": String(t.title), "part": String(part.id),
	}


## Map pins (StoryExt.pins()): a gold star for every open part of the step, white dots for chores.
static func pins() -> Array:
	var out: Array = []
	for row: Dictionary in StoryState.open_links():
		var t := target(row)
		if (t.pos as Vector2) != Vector2.INF:
			out.append({"id": "story_" + String((row.part as Dictionary).id), "pos": t.pos, "kind": "story",
				"title": StoryDefs.line_text(row.link, StoryState.haves(row.part, int(row.li)))})
	for c: Dictionary in chores():
		if out.size() < 12:
			out.append({"id": "chore_" + String(c.id), "pos": c.pos, "kind": "chore", "title": String(c.title)})
	return out


## Today's chores, the most urgent first: rows {id, title, desc, pos (Vector2)}. Read from the real state.
static func chores() -> Array:
	var out: Array = []
	var t := _tree()
	var world: Node = t.get_first_node_in_group("world") if t else null
	var ready := 0
	for a: Dictionary in Game.animals:
		if bool(a.get("ready", false)):
			ready += 1
	var now := Game.abs_hours()
	var hungry := 0
	for pen: Variant in Game.troughs:
		if float(Game.troughs[pen]) < now:
			hungry += 1
	for row: Dictionary in NavTasks.list(world):
		if String(row.group) != "Ranch chores":
			continue
		var r := row.duplicate()
		r["urgent"] = 0
		if String(row.id) == "barn":
			if hungry > 0:
				r["title"] = "Feed the animals"
				r["desc"] = "%d trough%s empty. Hungry animals give nothing." % [hungry, " is" if hungry == 1 else "s are"]
				r["urgent"] = 3
			elif ready > 0:
				r["title"] = "Collect from the animals"
				r["desc"] = "%d animal%s something for you." % [ready, " has" if ready == 1 else "s have"]
				r["urgent"] = 2
			elif Game.animals.is_empty():
				continue
		if String(row.id) == "bed":
			r["urgent"] = 2 if Game.is_night() else -1
		out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.urgent) > int(b.urgent))
	return out


## The best thing in ranch storage to sell right now: {} or {item, n, cents, shop}.
static func best_sale() -> Dictionary:
	var best := {}
	var top := 0
	for item: Variant in Game.inventory:
		var id := String(item)
		var n := int(Game.inventory[item])
		if n <= 0 or not Defs.FULL_BEST_SHOP.has(id):
			continue
		var cents := n * int(Defs.ITEMS.get(id, {}).get("sell", 0))
		if cents > top:
			top = cents
			best = {"item": id, "n": n, "cents": cents, "shop": String((Defs.FULL_BEST_SHOP[id] as Array)[0])}
	return best


static func shop_name(shop: String) -> String:
	if Defs.FULL_SHOPS.has(shop) and (Defs.FULL_SHOPS[shop] is Dictionary) and (Defs.FULL_SHOPS[shop] as Dictionary).has("name"):
		return String(Defs.FULL_SHOPS[shop].name)
	if Defs.SHOPS.has(shop):
		return String(Defs.SHOPS[shop].get("name", shop.capitalize()))
	return shop.capitalize()


## The three lines of "What now?": [[head, text], ...].
static func what_now() -> Array:
	var h := hud()
	var out: Array = [["The story", String(h.get("text", "Nothing just now."))]]
	var ch := chores()
	if not ch.is_empty() and int(ch[0].get("urgent", 0)) >= 0:
		out.append(["A chore", "%s. %s" % [ch[0].title, ch[0].desc] if String(ch[0].desc) != "" else String(ch[0].title)])
	else:
		out.append(["A chore", "Nothing is waiting. Lovely."])
	var s := best_sale()
	if s.is_empty():
		out.append(["To sell", "Nothing to sell yet. Eggs come first."])
	else:
		out.append(["To sell", "%d x %s at %s, about %s" % [int(s.n), Defs.item_name(String(s.item)), shop_name(String(s.shop)), Defs.money(int(s.cents))]])
	return out
