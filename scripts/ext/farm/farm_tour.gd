class_name FarmTour
extends RefCounted
## Farm seat: the hens, end to end - played checks with pictures (shots/full/farm_*.png).
##   --shot ext_farm_hens          one player, with real E / K key presses: mark out and hammer up a chicken house,
##                                 buy four hens, crate, pickup bed, home, feed, water, eggs, status card, "Keeps"
##   --shot ext_farm_hens_host     host of the two-player check: sets a half-played ranch, then watches
##   --shot ext_farm_hens_friend   the friend joins LATE, checks that he sees it all, then plays the rest himself
##   --shot ext_farm_hens_save     save, forget, load: houses, troughs, hens at home / in a crate / at the market /
##                                 on Bramble's truck all come back
## Every check prints "[farm] PASS ..." or "[farm] FAIL ..."; the last line is "[farm] HENS DONE fails=N".

const HOUSE := "hen_house"

static var _fails := 0
static var _prompt := ""


static func run(mode: String, main: Node, player: Node3D) -> void:
	var p := player as Player
	var yard := (main.world as Node3D).get_node_or_null("FarmYard") as FarmYard
	if p == null or yard == null:
		print("[farm] FAIL no player or no FarmYard")
		print("[farm] HENS DONE fails=1")
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_fails = 0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Events.interact_prompt.connect(func(t: String) -> void: _prompt = t)
	match mode:
		"farm_hens_host":
			await _host(main, p)
		"farm_hens_friend":
			await _friend(main, p, yard)
		"farm_hens_save":
			await _save(main, p, yard)
		"farm_big":
			await _big(main, p, yard)
		"farm_big_all":      # one start for both played tours: the hens, then the big animals
			await _hens(main, p, yard)
			Game.request("items_drop")
			await _wait(main, 1.0)
			await _big(main, p, yard)
		"farm_big_host":
			await _big_host(main, p)
		"farm_big_friend":
			await _big_friend(main, p)
		_:
			await _hens(main, p, yard)
	print("[farm] HENS DONE fails=%d" % _fails)
	if OS.get_cmdline_user_args().has("--farm-quit"):    # checks in a queue slot: end the copy as soon as it is done
		await _wait(main, 3.0)
		main.get_tree().quit()


# ------------------------------------------------------------------ helpers
static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[farm] PASS ", what)
	else:
		_fails += 1
		print("[farm] FAIL ", what)


static func _wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func _snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await BuildShots._frames(main, 3)
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/farm_%s.png" % n)
	print("[farm] saved farm_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


static func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, MapBuilder.height(x, z), z)


## Stand at `at`, look towards `look` and wait until the E prompt has settled.
static func _stand(main: Node, p: Player, at: Vector3, look: Vector3) -> void:
	var to := look - at
	await BuildShots._stand(main, p, _ground(at.x, at.z) + Vector3(0, 0.3, 0), atan2(-to.x, -to.z))
	await _wait(main, 0.5)


## Press E for real, after checking that the prompt on screen says what a player would read.
static func _press_e(main: Node, want: String, what: String) -> bool:
	var ok := _prompt.contains(want)
	_check(ok, "%s - prompt reads \"%s\"" % [what, _prompt])
	await BuildShots._key(main, KEY_E)
	await _wait(main, 0.6)
	return ok


## A free spot for a structure on the ranch, the nearest to `near`: [gx, gz] on the 1.5 m grid (or []).
static func free_spot(tid: String, near: Vector2, rot: int = 0) -> Array:
	var best: Array = []
	var best_d := INF
	var a := RanchSpots.AREA
	var gx0 := int(ceil(a.position.x / 1.5))
	var gx1 := int(floor(a.end.x / 1.5))
	var gz0 := int(ceil(a.position.y / 1.5))
	var gz1 := int(floor(a.end.y / 1.5))
	for gx in range(gx0, gx1 + 1, 2):
		for gz in range(gz0, gz1 + 1, 2):
			var d := Vector2(float(gx) * 1.5, float(gz) * 1.5).distance_to(near)
			if d >= best_d:
				continue
			if BuildRules.can_place_site(BuildExt.pieces, BuildExt.sites, tid, gx, gz, rot) != "":
				continue
			if RanchSpots.on_path(float(gx) * 1.5, float(gz) * 1.5, 6.0) or BuildWorld.site_reason(tid, gx, gz, rot, null) != "":
				continue
			best = [gx, gz]
			best_d = d
	return best


## Walk to a ranch spot (the barn storage, the well) and press E there.
static func _fetch(main: Node, p: Player, spot: String, want: String, what: String) -> void:
	var at := Spots.at(spot)
	var from := at + Vector3(0, 0, -2.8) if spot == "well" else at + Vector3(1.2, 0, 1.2)
	await _stand(main, p, from, at)
	await _press_e(main, want, what)


## How many of a small kind a player has (hands and backpack).
static func _have(peer: int, kind: String) -> int:
	var n := 0
	var h := ItemsExt.held(peer)
	if h.size() >= 2 and (String(h[0]) == kind or String(h[0]) == "c:" + kind):
		n += int(h[1])
	for b: Variant in Game.backpack_items(peer):
		var bb := ItemsDefs.from_carry(String(b))
		if bb.size() >= 2 and String(bb[0]) == kind:
			n += int(bb[1])
	return n


static func _site_of(tid: String) -> Dictionary:
	for s: Dictionary in BuildExt.sites:
		if String(s.t) == tid:
			return s
	return {}


static func _hens_in(id: String) -> int:
	return FarmHouses.count_in(id)


static func _car(main: Node, vname: String, at: Vector3, yaw: float) -> Vehicle:
	var car := (main.world as Node).call("get_vehicle", vname) as Vehicle
	if car != null:
		car.global_transform = Transform3D(Basis(Vector3.UP, yaw), _ground(at.x, at.z) + Vector3(0, 0.9, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
	return car


static func _pickup() -> String:
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "bramble" or String(v.type) == "bramble_old":
			return String(v.name)
	return ""


## One line that says everything the farm keeps: the same text on the host and on a friend = they agree.
static func digest() -> String:
	var out := ""
	for id: String in FarmHouses.ids():
		out += "%s[%d/%d f%.1f w%.1f] " % [id, FarmHouses.count_in(id), FarmHouses.cap(id), minf(FarmHouses.feed_until(id), 99999.0), minf(FarmHouses.water_until(id), 99999.0)]
	var rows: Array = Game.animals.duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	for a: Dictionary in rows:
		out += "%d%s:%s:%s%s%s " % [int(a.id), String(a.type).left(2), String(a.get("at", "house")), String(a.get("house", "")), "K" if is_same(a.get("keeps"), true) else "", "!" if is_same(a.get("ready"), true) else ""]
	for vname: Variant in Game.goods:
		if not (Game.goods[vname] as Array).is_empty():
			out += "%s%s " % [String(vname), str(Game.goods[vname])]
	return out.strip_edges()


# ------------------------------------------------------------------ one player, real keys, pictures
static func _hens(main: Node, p: Player, yard: FarmYard) -> void:
	var world: Node3D = main.world
	Game.minutes = 9.5 * 60.0
	Game.wallet = maxi(Game.wallet, 100000)
	Game.inventory["wood"] = 14
	Game.inventory["stone"] = 2
	Game.inventory["feed"] = 3
	Game._mark("econ")
	# --- mark out the chicken house on free ranch land
	var spot := free_spot(HOUSE, Vector2(-192.0, 30.0))
	_check(not spot.is_empty(), "there is free ranch land for a 9 x 9 m chicken house %s" % str(spot))
	if spot.is_empty():
		return
	var c := _ground(float(spot[0]) * 1.5, float(spot[1]) * 1.5)
	await _stand(main, p, c + Vector3(0, 0, -7.5), c)
	var w0: int = Game.wallet
	Game.request("build_site", [BuildDefs.struct_index(HOUSE), int(spot[0]), int(spot[1]), 0])
	await _wait(main, 0.8)
	var s := _site_of(HOUSE)
	_check(not s.is_empty() and Game.wallet == w0 - int(BuildDefs.STRUCTS[HOUSE].plan), "the chicken house is marked out for $60")
	if s.is_empty():
		return
	var id := "s%d" % int(s.id)
	BuildShots._cam(main, c + Vector3(7.5, 6.0, -12.0), c + Vector3(0, 0.6, 0))
	await _snap(main, "01_house_marked")
	BuildShots._own_view(p)
	await _stand(main, p, c + Vector3(0.6, 0, -5.4), c)
	await _press_e(main, "E: Bring 14 wood and 2 stone", "bring the material with E")
	_check(int(s.wood) == 14 and int(s.stone) == 2, "14 planks and 2 stone are on the site")
	var guard := 0
	var half := false
	while not BuildExt.site_done(s) and guard < 60:
		guard += 1
		await BuildShots._key(main, KEY_E)
		await _wait(main, 0.55)
		if not half and int(s.w) >= 10:
			half = true
			BuildShots._cam(main, c + Vector3(7.5, 6.0, -12.0), c + Vector3(0, 0.6, 0))
			await _snap(main, "02_house_half_built")
			BuildShots._own_view(p)
	_check(BuildExt.site_done(s) and FarmHouses.exists(id), "hammered up with E: the chicken house stands and is a home for birds (%d blows)" % guard)
	await _wait(main, 0.8)
	_check(FarmHouses.cap(id) == 12 and FarmHouses.room(id) == 12 and not FarmHouses.fed(id, Game.abs_hours()) and not FarmHouses.watered(id, Game.abs_hours()), "the new house: room for 12, troughs empty")
	BuildShots._cam(main, c + Vector3(7.5, 6.0, -12.0), c + Vector3(0, 0.6, 0))
	await _snap(main, "03_house_built")
	BuildShots._cam(main, c + Vector3(-3.5, 2.2, -8.5), c + Vector3(0.5, 0.9, 1.0))
	await _snap(main, "03b_house_gate")
	BuildShots._own_view(p)
	# --- the market: four hens wait in the yard
	var n0 := Game.animals.size()
	w0 = Game.wallet
	for i in 4:
		Game.request("buy_animal", ["chicken"])
	await _wait(main, 0.5)
	_check(Game.animals.size() == n0 + 4 and FarmMarket.waiting(true).size() == 4 and Game.wallet == w0 - 4 * int(Defs.animal("chicken").buy), "four hens bought for $240: they wait at the market")
	var mc := FarmMarket.yard_center()
	var gate := mc + Vector3(0, 0, -FarmMarket.YARD.y * 0.5)
	await _stand(main, p, gate + Vector3(0.4, 0, -2.2), mc)
	await _wait(main, 1.5)
	BuildShots._cam(main, mc + Vector3(-7.0, 5.0, -11.0), mc + Vector3(0.5, 0.8, 0))
	await _snap(main, "04_market_hens_wait")
	BuildShots._own_view(p)
	await _press_e(main, "E: Take 4 chickens home in a poultry crate", "crate the hens with E")
	var crate := FarmHands.held_crate(Net.my_id())
	_check(crate > 0 and FarmMarket.in_crate(crate).size() == 4 and FarmMarket.waiting().is_empty(), "the four hens are in the crate in my hands (crate %d)" % crate)
	BuildShots._cam(main, p.global_position + Vector3(-1.6, 1.7, -2.6), p.global_position + Vector3(0, 1.0, 0))
	await _snap(main, "05_crate_in_hands")
	BuildShots._own_view(p)
	# --- onto the pickup
	var truck := _pickup()
	var car := _car(main, truck, gate + Vector3(-1.0, 0, -8.0), PI * 0.5)
	await _wait(main, 1.5)
	if car != null:
		await _stand(main, p, car.global_transform * Vector3(0.0, 0, 3.2), car.global_position)
		await _press_e(main, "E: Load", "load the crate on the pickup with E")
		_check(FarmHands.crates_in(truck).has(crate) and FarmHands.held_crate(Net.my_id()) == 0, "the crate rides in the pickup bed")
		BuildShots._cam(main, car.global_position + Vector3(3.2, 2.6, 3.4), car.global_position + Vector3(0, 0.9, 0))
		await _snap(main, "06_crate_on_pickup")
		BuildShots._own_view(p)
		# --- home (the drive itself is not played here: the pickup is set down by the house)
		car = _car(main, truck, c + Vector3(-1.0, 0, -13.0), PI * 0.5)
		await _stand(main, p, c + Vector3(1.6, 0, -6.2), c)
		await _wait(main, 1.0)
		await _press_e(main, "E: Let 4 chickens out of the truck into the chicken house", "unload at the house with E")
	else:
		_check(false, "the ranch has a pickup")
	await _wait(main, 1.0)
	_check(_hens_in(id) == 4 and FarmMarket.in_crate(crate).is_empty(), "four hens live in the new chicken house")
	_check(FarmHands.crates_in(truck).has(crate), "the empty crate stays on the pickup for next time")
	await _wait(main, 2.5)
	BuildShots._cam(main, c + Vector3(6.5, 5.0, -10.5), c + Vector3(0, 0.5, -0.5))
	await _snap(main, "07_hens_home")
	BuildShots._own_view(p)
	# --- feed and water: a sack from the barn storage, a bucket from the well, carried to the troughs
	var now := Game.abs_hours()
	var fp := FarmHouses.feed_pos(id)
	if FarmHands.items_live():
		await _fetch(main, p, "parking", "E: Take a sack of animal feed", "take a feed sack out of the barn storage with E")
		_check(ItemsExt.held(Net.my_id()).size() >= 1 and String(ItemsExt.held(Net.my_id())[0]) == "feed", "a sack of feed in my hands (%s)" % str(ItemsExt.held(Net.my_id())))
	await _stand(main, p, fp + Vector3(1.3, 0, 0), fp)
	await _press_e(main, "E: Fill the feed trough (empty)", "fill the feed trough with E")
	_check(FarmHouses.fed(id, now) and int(Game.inventory.get("feed", 0)) == 2 and ItemsExt.held(Net.my_id()).is_empty(), "one sack of feed: the hens are fed for a day")
	var wp := FarmHouses.water_pos(id)
	if FarmHands.items_live():
		await _fetch(main, p, "well", "E: Take a bucket of water from the well", "draw a bucket of water at the well with E")
		_check(ItemsExt.held(Net.my_id()) == ["bucket", 1, 1], "a bucket of water in my hands (%s)" % str(ItemsExt.held(Net.my_id())))
		BuildShots._cam(main, p.global_position + Vector3(-1.8, 1.7, -2.4), p.global_position + Vector3(0, 1.0, 0))
		await _snap(main, "07b_bucket_at_well")
		BuildShots._own_view(p)
	await _stand(main, p, wp + Vector3(-1.3, 0, 0), wp)
	_check(not FarmHouses.content_house(id, now), "fed but not watered: no eggs yet")
	await _press_e(main, "E: Fill the water trough (empty)", "fill the water trough with E")
	_check(FarmHouses.watered(id, now) and FarmHouses.content_house(id, now), "water: the house is fed and watered")
	if FarmHands.items_live():
		_check(ItemsExt.held(Net.my_id()) == ["bucket", 1, 0], "the empty bucket stays in my hands")
		await BuildShots._key(main, KEY_X)      # set it down by the trough for next time
		await _wait(main, 0.6)
	BuildShots._cam(main, c + Vector3(0.0, 3.4, -7.5), c + Vector3(0, 0.3, -1.5))
	await _snap(main, "08_fed_and_watered")
	BuildShots._own_view(p)
	# --- eggs: the day goes on (the test turns the clock forward instead of waiting six game hours)
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id:
			a["next"] = Game.abs_hours() - 0.1
	await _wait(main, 3.0)
	_check(FarmCare.nest_count(id) == 4, "four eggs wait in the nest boxes (%d)" % FarmCare.nest_count(id))
	var np := FarmHouses.nest_pos(id)
	await _stand(main, p, np + Vector3(-1.2, 0, -0.2), np)
	BuildShots._cam(main, np + Vector3(-1.9, 2.3, -1.6), np + Vector3(0.1, 0.7, 0))
	await _snap(main, "09_eggs_in_the_nest")
	BuildShots._own_view(p)
	await _press_e(main, "E: Collect 4 eggs", "collect the eggs with E")
	_check(_have(Net.my_id(), "egg") == 4, "four eggs are mine now, as things (hands %s, backpack %s)" % [String(Game.carry.get(Net.my_id(), "")), str(Game.backpack_items(Net.my_id()))])
	_check(FarmCare.nest_count(id) == 0, "the nest boxes are empty again")
	BuildShots._cam(main, p.global_position + Vector3(-1.8, 1.7, -2.4), p.global_position + Vector3(0, 1.0, 0))
	await _snap(main, "10_eggs_in_hands")
	BuildShots._own_view(p)
	# --- the status card and the heart
	var hen: Animal = null
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id:
			hen = (world.get("animal_nodes") as Dictionary).get(int(a.id)) as Animal
			break
	if hen != null:
		var y := FarmHouses.yard(id)
		hen.position = Vector3(y.get_center().x, 0.0, y.get_center().y - 0.5)
		hen.target = hen.position
		hen.idle_t = 60.0
		await _stand(main, p, hen.global_position + Vector3(0.0, 0, -1.5), hen.global_position)
		await _wait(main, 0.6)
		var card := yard.get_node("FarmCard") as FarmCard
		_check(card._panel.visible and card._id != 0 and FarmHouses.house_of(FarmExt.animal(card._id)) == id, "looking at a hen shows her status card")
		if card._id != 0 and (world.get("animal_nodes") as Dictionary).has(card._id):
			hen = (world.get("animal_nodes") as Dictionary)[card._id] as Animal      # the one I really look at
		var f := FarmCard.facts(FarmExt.animal(hen.animal_id))
		print("[farm] card: ", JSON.stringify(f))
		await _snap(main, "11_status_card")
		await BuildShots._key(main, KEY_K)
		await _wait(main, 0.6)
		_check(is_same(FarmExt.animal(hen.animal_id).get("keeps"), true), "K marks her as Keeps")
		await _snap(main, "12_card_keeps")
		# an empty water trough: she only stops laying, and the card says why
		FarmHouses.water[id] = Game.abs_hours() - 1.0
		Game.ext_sync("farm")
		Game._mark("animals")
		await _wait(main, 1.2)
		f = FarmCard.facts(FarmExt.animal(hen.animal_id))
		_check(JSON.stringify(f).contains("Thirsty"), "an empty water trough shows on the card")
		await _snap(main, "13_card_thirsty")
		FarmHouses.water[id] = Game.abs_hours() + 20.0
		Game.ext_sync("farm")
		Game._mark("animals")
	else:
		_check(false, "a hen of the new house is in the world")
	# --- delivery instead of the crate
	for i in 2:
		Game.request("buy_animal", ["chicken"])
	await _stand(main, p, gate + Vector3(FarmMarket.YARD.x * 0.5 + 1.3, 0, -2.4), gate + Vector3(FarmMarket.YARD.x * 0.5 + 1.3, 0, 0))
	await _wait(main, 0.6)
	w0 = Game.wallet
	BuildShots._cam(main, mc + Vector3(9.0, 3.2, -9.5), mc + Vector3(3.0, 1.0, -2.0))
	await _snap(main, "14_market_delivery_desk")
	BuildShots._own_view(p)
	await _press_e(main, "E: Deliver 2 chickens for me - $20", "order the delivery with E")
	_check(Game.wallet == w0 - Defs.FULL_DELIVERY_BIRDS and FarmMarket.waiting().is_empty() and _hens_in(id) == 6, "delivery paid ($20): two hens are on their way, their room is kept")
	Game.day += 1
	Game.minutes = 6.2 * 60.0
	await _wait(main, 1.5)
	var home := 0
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id and String(a.get("at", "")) == "house":
			home += 1
	_check(home == 6, "at 6:00 next morning the delivered hens stand in the chicken house (%d at home)" % home)
	Game.minutes = 10.0 * 60.0
	await _wait(main, 2.0)
	BuildShots._cam(main, c + Vector3(-9.0, 7.0, -13.0), c + Vector3(0, 0.3, 0))
	await _snap(main, "15_six_hens_morning")
	BuildShots._own_view(p)
	# --- one of Grandpa's hens runs loose by the old coop: catch her (E), carry her over, let her go (E)
	if FarmHouses.is_fixed("chicken"):
		Game.request("drop_carry")
		await _wait(main, 0.4)
		var coop := FarmHouses.yard("chicken")
		var lpos := _ground(coop.end.x + 7.0, coop.get_center().y)
		var lid := FarmExt.add_loose("chicken", "Biscuit", lpos)
		await _wait(main, 1.5)
		var bird := (world.get("animal_nodes") as Dictionary).get(lid) as Animal
		_check(bird != null and bird.place_key.begins_with("loose"), "a loose hen pecks about by the old coop")
		if bird != null:
			bird.idle_t = 60.0
			bird.target = bird.position
			var n_coop := FarmHouses.count_in("chicken")
			await _stand(main, p, bird.global_position + Vector3(0.0, 0, -1.4), bird.global_position)
			await _press_e(main, "E: Catch Biscuit the chicken", "catch the loose hen with E")
			print("[farm] after the catch: hands '%s', Biscuit at '%s', known %s" % [String(Game.carry.get(Net.my_id(), "")), String(FarmExt.animal(lid).get("at", "")), str(ItemsDefs.known(FarmHands.BIRD))])
			_check(FarmHands.holds_bird(Net.my_id()), "Biscuit is in my arms")
			BuildShots._cam(main, p.global_position + Vector3(-1.5, 1.6, -2.4), p.global_position + Vector3(0, 1.0, 0))
			await _snap(main, "16_caught_hen")
			BuildShots._own_view(p)
			await _stand(main, p, _ground(coop.end.x + 1.6, coop.get_center().y), _ground(coop.get_center().x, coop.get_center().y))
			await _press_e(main, "E: Let Biscuit the chicken go in the coop", "let her go at the old coop with E")
			await _wait(main, 1.0)
			_check(FarmHouses.house_of(FarmExt.animal(lid)) == "chicken" and FarmHouses.count_in("chicken") == n_coop + 1 and not FarmHands.holds_bird(Net.my_id()), "Biscuit lives in the old coop now")
			BuildShots._cam(main, _ground(coop.end.x + 5.0, coop.position.y - 4.0) + Vector3(0, 5.0, 0), _ground(coop.get_center().x, coop.get_center().y))
			await _snap(main, "17_hen_in_old_coop")
			BuildShots._own_view(p)


# ------------------------------------------------------------------ two players
## Host, before the friend is there: a house that stands, four hens in it (one named, one a keeper), feed but
## no water, two hens in a crate on the pickup by the house, four more waiting at the market.
static func _stage(main: Node, p: Player) -> String:
	Game.minutes = 10.0 * 60.0
	Game.wallet = maxi(Game.wallet, 200000)
	Game.inventory["feed"] = 4
	var spot := free_spot(HOUSE, Vector2(-192.0, 30.0))
	if spot.is_empty():
		_check(false, "free land for the chicken house")
		return ""
	var c := _ground(float(spot[0]) * 1.5, float(spot[1]) * 1.5)
	p.global_position = c + Vector3(0, 0.4, -7.0)
	Game.request("build_site", [BuildDefs.struct_index(HOUSE), int(spot[0]), int(spot[1]), 0])
	var s := _site_of(HOUSE)
	if s.is_empty():
		_check(false, "the house could be marked out")
		return ""
	var def: Dictionary = BuildDefs.STRUCTS[HOUSE]
	s["wood"] = int(def.wood)
	s["stone"] = int(def.stone)
	s["w"] = int(def.work)
	BuildExt._send([BuildExt.OP_MATS, (int(s.id) << 40) | (int(s.wood) << 20) | int(s.stone), BuildExt.OP_WORK, (int(s.id) << 20) | int(s.w)], true)
	var id := "s%d" % int(s.id)
	var mc := FarmMarket.yard_center()
	var truck := _pickup()
	# four hens: market -> crate -> house
	for i in 4:
		Game.request("buy_animal", ["chicken"])
	p.global_position = mc + Vector3(0, 0.4, -5.0)
	Game.request("farm_crate")
	p.global_position = c + Vector3(0, 0.4, -6.0)
	Game.request("farm_uncrate", [id])
	p.global_position = mc + Vector3(9.0, 0.4, -9.0)       # the emptied crate is put away (off the paths of the test)
	Game.request("items_drop" if FarmHands.items_live() else "drop_carry")
	p.global_position = c + Vector3(0, 0.4, -6.0)
	if FarmHands.items_live():
		ItemsExt.give(Net.my_id(), "feed", 1)
	Game.request("farm_feed", [id])
	# two hens: market -> crate -> pickup bed, parked by the house
	for i in 2:
		Game.request("buy_animal", ["chicken"])
	p.global_position = mc + Vector3(0, 0.4, -5.0)
	Game.request("farm_crate")
	_car(main, truck, c + Vector3(-1.0, 0, -13.0), PI * 0.5)
	p.global_position = c + Vector3(0, 0.4, -10.0)
	Game.request("items_load" if FarmHands.items_live() else "load_cargo", [truck])
	# four more wait at the market
	for i in 4:
		Game.request("buy_animal", ["chicken"])
	var k := 0
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id:
			k += 1
			if k == 1:
				a["name"] = "Pepper"
				a["keeps"] = true
	Game._mark("animals")
	Game._mark("econ")
	return id


static func _host(main: Node, p: Player) -> void:
	var id := _stage(main, p)
	await _wait(main, 1.0)
	_check(id != "" and _hens_in(id) == 4 and FarmMarket.waiting().size() == 4 and FarmMarket.crates_parked_at(id).size() == 1, "host: the stage is set (4 at home, 2 on the pickup, 4 at the market)")
	print("[farm] DIGEST A ", digest())
	await _wait_friend(main)
	var t := 0.0
	var eggs_made := false
	var all_home := 0.0
	while t < 720.0 and all_home < 25.0:      # until the friend has brought everybody home (and a little longer)
		await _wait(main, 1.0)
		t += 1.0
		if id != "" and _hens_in(id) >= 10:
			all_home += 1.0
		if id != "" and not eggs_made and FarmHouses.watered(id, Game.abs_hours()) and _hens_in(id) >= 6:
			# the friend watered them: the hens lay (the clock is turned forward for the test)
			eggs_made = true
			for a: Dictionary in Game.animals:
				if FarmHouses.house_of(a) == id:
					a["next"] = Game.abs_hours() - 0.1
		if int(t) % 2 == 0:
			print("[farm] DIGEST T ", digest())


## Host of a two-player check: the queue may start the friend minutes later - wait for him (at most 20 min).
static func _wait_friend(main: Node) -> void:
	var w := 0.0
	while main.multiplayer.get_peers().is_empty() and w < 1200.0:
		await _wait(main, 2.0)
		w += 2.0
		if int(w) % 20 == 0:
			print("[farm] DIGEST T ", digest())
	print("[farm] friend here after %d s" % int(w))


static func _friend(main: Node, p: Player, yard: FarmYard) -> void:
	var world: Node3D = main.world
	await _wait(main, 5.0)
	print("[farm] DIGEST A ", digest())
	var id := ""
	for h: String in FarmHouses.ids():
		if not FarmHouses.is_fixed(h):
			id = h
	_check(id != "", "late joiner: the chicken house the host built is a house here too")
	if id == "":
		return
	var c := FarmHouses.center(id)
	var s := FarmHouses.site_of(id)
	var mid := _ground(BuildRules.site_x(s), BuildRules.site_z(s))
	var now := Game.abs_hours()
	_check(yard._houses.has(id) and (yard._houses[id] as Node).get_node_or_null("Sign") != null, "late joiner: its troughs, nest box, gate and sign are there")
	var shown := 0
	for a: Dictionary in Game.animals:
		if not FarmExt.place_of(a).is_empty():
			shown += 1
	_check((world.get("animal_nodes") as Dictionary).size() == shown and _hens_in(id) == 4 and FarmMarket.waiting().size() == 4, "late joiner: every animal that is somewhere is drawn (%d), 4 at home, 4 at the market" % shown)
	_check(FarmHouses.fed(id, now) and not FarmHouses.watered(id, now), "late joiner: knows the house has feed and no water")
	_check(FarmMarket.crates_parked_at(id).size() == 1 and FarmMarket.in_crate(int(FarmMarket.crates_parked_at(id)[0])).size() == 2, "late joiner: sees the crate with two hens on the pickup by the house")
	var pepper := {}
	for a: Dictionary in Game.animals:
		if String(a.get("name", "")) == "Pepper":
			pepper = a
	_check(not pepper.is_empty() and is_same(pepper.get("keeps"), true) and JSON.stringify(FarmCard.facts(pepper)).contains("Thirsty"), "late joiner: Pepper is a keeper and her card says she is thirsty")
	var sign_l := (yard._houses[id] as Node).get_node_or_null("Sign") as Label3D
	_check(sign_l != null and sign_l.text.contains("4 of 12"), "late joiner: the sign reads 4 of 12")
	# --- the friend unloads the pickup
	await _stand(main, p, mid + Vector3(1.6, 0, -6.2), mid)
	await _wait(main, 1.0)
	BuildShots._cam(main, mid + Vector3(8.0, 5.5, -15.0), mid + Vector3(-1.0, 0.6, -5.0))
	await _snap(main, "friend_01_joined_late")
	BuildShots._own_view(p)
	await _press_e(main, "E: Let 2 chickens out of the truck into the chicken house", "friend: unload the pickup with E")
	await _wait(main, 1.2)
	_check(_hens_in(id) == 6, "friend: six hens at home now")
	# --- water
	var wp := FarmHouses.water_pos(id)
	if FarmHands.items_live():
		await _fetch(main, p, "well", "E: Take a bucket of water from the well", "friend: a bucket of water at the well with E")
		await _wait(main, 0.6)
		_check(ItemsExt.held(Net.my_id()) == ["bucket", 1, 1], "friend: the host handed me a bucket of water (%s)" % p.carrying)
	await _stand(main, p, wp + Vector3(-1.3, 0, 0), wp)
	await _press_e(main, "E: Fill the water trough (empty)", "friend: fill the water trough with E")
	if FarmHands.items_live():
		await BuildShots._key(main, KEY_X)      # the empty bucket is set down by the trough
		await _wait(main, 0.6)
	await _wait(main, 1.2)
	_check(FarmHouses.watered(id, Game.abs_hours()), "friend: the host filled the trough for me, and I know it")
	# --- eggs (the host turns the clock forward when it sees the water)
	var t := 0.0
	while t < 12.0 and FarmCare.nest_count(id) < 6:
		await _wait(main, 0.5)
		t += 0.5
	_check(FarmCare.nest_count(id) == 6, "friend: six eggs in the nest boxes (%d)" % FarmCare.nest_count(id))
	var np := FarmHouses.nest_pos(id)
	await _stand(main, p, np + Vector3(-1.2, 0, -0.2), np)
	await _press_e(main, "E: Collect 6 eggs", "friend: collect the eggs with E")
	await _wait(main, 1.0)
	_check(_have(Net.my_id(), "egg") == 6, "friend: six eggs are mine now (hands %s)" % p.carrying)
	BuildShots._cam(main, mid + Vector3(6.5, 5.0, -10.5), mid + Vector3(0, 0.5, -0.5))
	await _snap(main, "friend_02_eggs_collected")
	BuildShots._own_view(p)
	await BuildShots._key(main, KEY_X)       # the eggs are set down (today: dropped) to free the hands
	await _wait(main, 0.8)
	# --- the market run for the last four
	var mc := FarmMarket.yard_center()
	var gate := mc + Vector3(0, 0, -FarmMarket.YARD.y * 0.5)
	await _stand(main, p, gate + Vector3(0.4, 0, -2.2), mc)
	await _wait(main, 1.5)
	await _press_e(main, "E: Take 4 chickens home in a poultry crate", "friend: crate the hens with E")
	await _wait(main, 1.0)
	var crate := FarmHands.held_crate(Net.my_id())
	_check(crate > 0 and FarmMarket.in_crate(crate).size() == 4, "friend: four hens in the crate in my hands (%s)" % p.carrying)
	BuildShots._cam(main, p.global_position + Vector3(-1.6, 1.7, -2.6), p.global_position + Vector3(0, 1.0, 0))
	await _snap(main, "friend_03_crate")
	BuildShots._own_view(p)
	await BuildShots._key(main, KEY_X)
	await _wait(main, 0.8)
	if FarmHands.items_live():
		# X sets the crate down like any thing; the hens stay in it and it is picked up again with E
		_check(FarmHands.held_crate(Net.my_id()) == 0 and FarmHands.item_crates_alive().has(crate) and FarmMarket.in_crate(crate).size() == 4, "friend: X sets the crate down, the four hens stay in it")
		await _wait(main, 0.6)
		await _press_e(main, "E:", "friend: pick the crate up again with E")
		await _wait(main, 0.8)
	_check(FarmHands.held_crate(Net.my_id()) == crate, "friend: the crate with the hens is in my hands")
	await _stand(main, p, mid + Vector3(1.6, 0, -6.2), mid)
	await _wait(main, 1.0)
	await _press_e(main, "E: Let 4 chickens out at the chicken house", "friend: let them out with E")
	await _wait(main, 1.5)
	_check(_hens_in(id) == 10 and FarmMarket.waiting().is_empty(), "friend: ten hens at home, nobody left at the market")
	# --- the card and the heart
	var hen: Animal = null
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id and not is_same(a.get("keeps"), true):
			hen = (world.get("animal_nodes") as Dictionary).get(int(a.id)) as Animal
			break
	if hen != null:
		var guard := 0
		var card := yard.get_node("FarmCard") as FarmCard
		while guard < 8 and not (card._panel.visible and card._id == hen.animal_id):
			guard += 1
			await _stand(main, p, hen.global_position + Vector3(0.0, 0, -1.3), hen.global_position)
		_check(card._panel.visible and card._id == hen.animal_id, "friend: the status card of the hen I look at")
		await _snap(main, "friend_04_card")
		await BuildShots._key(main, KEY_K)
		await _wait(main, 1.2)
		_check(is_same(FarmExt.animal(hen.animal_id).get("keeps"), true), "friend: K marks her as Keeps (the host agreed)")
	else:
		_check(false, "friend: a hen to look at")
	await _wait(main, 2.5)
	BuildShots._cam(main, mid + Vector3(-9.0, 7.0, -13.0), mid + Vector3(0, 0.3, 0))
	await _snap(main, "friend_05_ten_hens")
	print("[farm] DIGEST END ", digest())


# ------------------------------------------------------------------ save, forget, load
static func _save(main: Node, p: Player, yard: FarmYard) -> void:
	var world: Node3D = main.world
	var id := _stage(main, p)
	if id == "":
		return
	# two turkeys ordered for delivery, a crate in the hands
	for i in 2:
		Game.request("buy_animal", ["turkey"])
	var mc := FarmMarket.yard_center()
	p.global_position = mc + Vector3(0, 0.4, -5.0)
	var birds_before := FarmMarket.waiting(true).size()
	Game.request("farm_crate")
	var held := FarmHands.held_crate(Net.my_id())
	Game.request("farm_deliver")
	FarmHouses.water[id] = Game.abs_hours() + 7.5
	Game.ext_sync("farm")
	await _wait(main, 1.0)
	var before := digest()
	var nodes0 := (world.get("animal_nodes") as Dictionary).size()
	_check(held > 0 and birds_before == 6 and before.contains("deliver"), "before saving: hens at home, on the pickup, in my hands, at the market and on Bramble's truck")
	print("[farm] DIGEST SAVE ", before)
	var keep_dir: String = Game.save_dir
	var keep_nosave: bool = Settings.cl_nosave
	Game.save_dir = "user://saves_farmtest_%d" % (Time.get_ticks_usec() % 100000)
	Settings.cl_nosave = false
	_check(Game.save_game(), "the game saved into a private test folder")
	# forget everything
	Game.animals.clear()
	Game.goods.clear()
	Game.carry.clear()
	Game.troughs.clear()
	BuildExt.apply_state({})
	FarmExt.apply_state({})
	if FarmHands.items_live():
		ItemsExt.apply_state({})
	Game._mark("animals")
	await _wait(main, 0.6)
	_check(not FarmHouses.exists(id) and not yard._houses.has(id) and (world.get("animal_nodes") as Dictionary).is_empty(), "after forgetting: no house, no animals")
	var loaded: bool = Game.load_game(false)
	await _wait(main, 1.0)
	var after := digest()
	print("[farm] DIGEST LOAD ", after)
	_check(loaded and after == before, "after loading, the farm is exactly as it was saved")
	_check(FarmHouses.exists(id) and yard._houses.has(id) and (world.get("animal_nodes") as Dictionary).size() == nodes0, "after loading, the house has its fittings again and %d animals are drawn" % nodes0)
	var crate_ok := FarmHands.held_crate(Net.my_id()) == held if not FarmHands.items_live() else FarmHands.item_crates_alive().has(held)
	_check(crate_ok and FarmMarket.in_crate(held).size() == 4, "after loading, the crate I held (now at my feet) still holds its four birds")
	_check(absf(FarmHouses.water_until(id) - (Game.abs_hours() + 7.5)) < 0.5 and FarmHouses.fed(id, Game.abs_hours()), "after loading, feed and water are as full as before")
	# the delivery still arrives
	Game.day += 1
	Game.minutes = 6.2 * 60.0
	await _wait(main, 1.5)
	var turkeys := 0
	for a: Dictionary in Game.animals:
		if String(a.type) == "turkey" and String(a.get("at", "")) == "house" and FarmHouses.house_of(a) != "":
			turkeys += 1
	_check(turkeys == 2 + 1, "after loading, Bramble's truck still brings the two turkeys at 6:00 (%d turkeys at home)" % turkeys)
	# a save from before houses existed (the farm part cut out) still loads: animals at home in their old pens
	var path := "%s/ranch.json" % Game.save_dir
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and (d as Dictionary).get("ext") is Dictionary:
		((d as Dictionary)["ext"] as Dictionary).erase("farm")
		((d as Dictionary)["ext"] as Dictionary).erase("build")
		for a: Variant in ((d as Dictionary).get("animals", []) as Array):
			if a is Dictionary:
				(a as Dictionary).erase("house")
				(a as Dictionary).erase("at")
				(a as Dictionary).erase("keeps")
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
		var ok: bool = Game.load_game(false)
		await _wait(main, 0.6)
		var homeless := 0
		for a: Dictionary in Game.animals:
			if FarmHouses.house_of(a) == "":
				homeless += 1
		_check(ok and homeless == 0 and not FarmHouses.exists(id), "a save without the farm's fields loads: every animal is at home in the pen of its kind")
	for fn: String in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp"]:
		if FileAccess.file_exists("%s/%s" % [Game.save_dir, fn]):
			DirAccess.remove_absolute("%s/%s" % [Game.save_dir, fn])
	DirAccess.remove_absolute(Game.save_dir)
	Game.save_dir = keep_dir
	Settings.cl_nosave = keep_nosave


# ------------------------------------------------------------------ big animals: the rope, the pickup, selling alive
static func _hold_e(main: Node, sec: float) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(main, sec)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_E
	up.keycode = KEY_E
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(main, 0.5)


static func _node(main: Node, id: int) -> Animal:
	return ((main.world as Node).get("animal_nodes") as Dictionary).get(id) as Animal


## A finished house of this structure, made the quick way (the hammering is played in the hens tour).
static func _quick_house(tid: String, near: Vector2, p: Player) -> String:
	var spot := free_spot(tid, near)
	if spot.is_empty():
		print("[farm] no free land for a ", tid)
		return ""
	p.global_position = _ground(float(spot[0]) * 1.5, float(spot[1]) * 1.5) + Vector3(0, 0.4, -7.5)    # the host checks that you stand there
	Game.request("build_site", [BuildDefs.struct_index(tid), int(spot[0]), int(spot[1]), 0])
	var s := {}
	for st: Dictionary in BuildExt.sites:
		if String(st.t) == tid and not BuildExt.site_done(st):
			s = st
	if s.is_empty():
		return ""
	var def: Dictionary = BuildDefs.STRUCTS[tid]
	s["wood"] = int(def.wood)
	s["stone"] = int(def.stone)
	s["w"] = int(def.work)
	BuildExt._send([BuildExt.OP_MATS, (int(s.id) << 40) | (int(s.wood) << 20) | int(s.stone), BuildExt.OP_WORK, (int(s.id) << 20) | int(s.w)], true)
	return "s%d" % int(s.id)


## Walk the player from a to b in small steps (the animals on the rope follow).
static func _walk(main: Node, p: Player, a: Vector3, b: Vector3, secs: float) -> void:
	var steps := int(secs / 0.25)
	var to := b - a
	for i in steps + 1:
		var t := float(i) / float(maxi(1, steps))
		var at := a + to * t
		p.global_position = _ground(at.x, at.z) + Vector3(0, 0.3, 0)
		p.velocity = Vector3.ZERO
		p.rotation.y = atan2(-to.x, -to.z)
		p.set("_facing", p.rotation.y)
		p._yaw = p.rotation.y
		await _wait(main, 0.25)


static func _face(main: Node, p: Player, id: int) -> void:
	var n := _node(main, id)
	if n == null:
		return
	if main.multiplayer.is_server() and String(FarmExt.animal(id).get("at", "")) == "market":
		var c := FarmMarket.yard_center()        # the host: it stands in the middle of the pen, away from the gate
		n.position = Vector3(c.x + 1.5 * float(id % 3 - 1), c.y, c.z + 0.8)
	n.idle_t = 60.0
	n.target = n.position
	await _stand(main, p, n.global_position + Vector3(0.0, 0, -1.5), n.global_position)
	await _wait(main, 1.0)      # the player looks around for things to use a few times a second


static func _big(main: Node, p: Player, yard: FarmYard) -> void:
	var me := Net.my_id()
	Game.minutes = 10.0 * 60.0
	Game.wallet = maxi(Game.wallet, 400000)
	var id := _quick_house("pig_house", Vector2(-200.0, 30.0), p)
	await _wait(main, 1.0)
	_check(id != "" and FarmHouses.exists(id) and FarmHouses.cap(id) == 6, "a pig house stands on the ranch (%s)" % id)
	if id == "":
		return
	var site := FarmHouses.site_of(id)
	var c := _ground(BuildRules.site_x(site), BuildRules.site_z(site))
	# --- buy a piglet: it waits in the market yard; E on it takes it on the rope
	Game.request("buy_animal", ["pig"])
	await _wait(main, 1.0)
	var pigs := FarmMarket.waiting()
	_check(pigs.size() == 1 and String(pigs[0].type) == "pig", "a pig is bought and waits at the market")
	if pigs.is_empty():
		return
	var pid := int(pigs[0].id)
	var mc := FarmMarket.yard_center()
	await _wait(main, 1.0)
	await _face(main, p, pid)
	var pn0 := _node(main, pid)
	print("[farm] the pig stands at ", pn0.global_position if pn0 != null else Vector3.INF, " - the market yard is ", FarmMarket.yard(), " ground ", mc.y)
	_check(pn0 != null and FarmMarket.yard().grow(0.6).has_point(Vector2(pn0.global_position.x, pn0.global_position.z)) and absf(pn0.global_position.y - mc.y) < 0.6, "the pig stands in the market yard, on the ground")
	BuildShots._cam(main, mc + Vector3(-7.0, 5.0, -11.0), mc + Vector3(0.5, 0.8, 0))
	await _snap(main, "big_01_pig_at_market")
	BuildShots._own_view(p)
	await _press_e(main, "E: Lead the pig on the rope", "take the pig on the rope with E")
	_check(String(FarmExt.animal(pid).get("at", "")) == "lead:%d" % me, "the pig is on my rope")
	# --- walk it home: it follows two metres behind
	var home := c + Vector3(1.6, 0, -6.2)
	var mid := (mc + home) * 0.5
	await _walk(main, p, mc + Vector3(0, 0, -5.0), mid, 6.0)
	await _wait(main, 0.6)
	var pn := _node(main, pid)
	var gap := pn.global_position.distance_to(p.global_position) if pn != null else 99.0
	_check(gap < 4.5, "half way home the pig walks right behind me (%.1f m)" % gap)
	BuildShots._cam(main, p.global_position + Vector3(4.5, 3.0, 4.5), p.global_position + Vector3(0, 0.6, 0))
	await _snap(main, "big_02_pig_on_rope")
	BuildShots._own_view(p)
	await _walk(main, p, mid, home, 6.0)
	await _wait(main, 1.5)
	await _press_e(main, "E: Let 1 pig into the pig house", "let the pig into its house with E")
	await _wait(main, 1.0)
	_check(FarmHouses.house_of(FarmExt.animal(pid)) == id and FarmLead.led_by(me).is_empty(), "the pig lives in the pig house")
	await _wait(main, 2.0)
	BuildShots._cam(main, c + Vector3(6.5, 5.0, -10.5), c + Vector3(0, 0.5, -0.5))
	await _snap(main, "big_03_pig_home")
	BuildShots._own_view(p)
	# --- the card tells how to take it on the rope again
	await _face(main, p, pid)
	var card := yard.get_node("FarmCard") as FarmCard
	_check(card._panel.visible and String(FarmCard.facts(FarmExt.animal(pid)).hint).contains("Hold E: lead"), "the pig's card says: hold E to lead it")
	await _snap(main, "big_04_pig_card")
	# --- two more by pickup
	Game.request("buy_animal", ["pig"])
	Game.request("buy_animal", ["pig"])
	await _wait(main, 1.5)
	var two := FarmMarket.waiting()
	for a: Dictionary in two:
		await _face(main, p, int(a.id))
		await _press_e(main, "E: Lead", "take pig %d on the rope with E" % int(a.id))
	_check(FarmLead.led_by(me).size() == 2, "two pigs on my rope (%d)" % FarmLead.led_by(me).size())
	var truck := _pickup()
	var car := _car(main, truck, mc + Vector3(-1.0, 0, -9.0), PI * 0.5)
	await _wait(main, 1.5)
	if car != null:
		await _stand(main, p, car.global_transform * Vector3(0, 0, 3.2), car.global_position)
		await _wait(main, 0.8)
		var wr: int = Game.wallet
		if FarmLead.needs_rack(truck):
			await _press_e(main, "E: Fit a stock rack to the pickup", "fit a stock rack with E")
			await _wait(main, 0.6)
			_check(FarmLead.racks.has(truck) and Game.wallet == wr - FarmLead.RACK_PRICE, "the pickup has a stock rack ($120)")
		await _press_e(main, "E: Load 2 pigs into", "load the two pigs into the pickup with E")
		await _wait(main, 0.8)
		_check(FarmLead.riding(truck).size() == 2 and FarmLead.led_by(me).is_empty(), "two pigs ride in the pickup bed")
		BuildShots._cam(main, car.global_transform * Vector3(3.0, 2.6, 4.0), car.global_position + Vector3(0, 1.0, 0))
		await _snap(main, "big_05_pigs_in_pickup")
		BuildShots._own_view(p)
		car = _car(main, truck, c + Vector3(-1.0, 0, -14.0), PI * 0.5)
		await _wait(main, 1.0)
		BuildShots._cam(main, car.global_transform * Vector3(3.0, 2.6, 4.0), car.global_position + Vector3(0, 1.0, 0))
		await _snap(main, "big_06_pickup_at_house")
		BuildShots._own_view(p)
		await _stand(main, p, c + Vector3(1.6, 0, -6.4), c)
		await _wait(main, 0.8)
		await _press_e(main, "E: Let 2 pigs out of the truck into the pig house", "let them out at the house with E")
		await _wait(main, 1.0)
		_check(FarmHouses.count_in(id) == 3 and FarmLead.riding(truck).is_empty(), "three pigs live in the pig house")
	else:
		_check(false, "the ranch has a pickup")
	# --- a grown pig goes back to the market and is sold alive (hold E)
	var g := FarmExt.animal(pid)
	g["grown"] = true
	Game._mark("animals")
	await _wait(main, 0.8)
	await _face(main, p, pid)
	await _hold_e(main, 0.9)
	_check(String(FarmExt.animal(pid).get("at", "")) == "lead:%d" % me, "hold E at home: the grown pig is on the rope")
	await BuildShots._key(main, KEY_X)
	await _wait(main, 0.8)
	_check(String(FarmExt.animal(pid).get("at", "")) == "loose", "X lets go: it stands where it is")
	await _face(main, p, pid)
	await _press_e(main, "E: Lead", "take it on the rope again with E")
	await _walk(main, p, p.global_position, mc + Vector3(0, 0, -FarmMarket.YARD.y * 0.5 - 2.0), 12.0)
	await _wait(main, 1.0)
	var w0: int = Game.wallet
	var val := FarmLead.price(FarmExt.animal(pid))
	_check(_prompt.begins_with("Hold E: sell 1 pig alive for"), "at the market: '%s'" % _prompt)
	await _snap(main, "big_07_sell_alive")
	await _hold_e(main, 1.2)
	_check(FarmExt.animal(pid).is_empty() and Game.wallet == w0 + val, "sold alive for %s" % Defs.money(val))
	# --- a goat and a steer, delivered next morning into the houses the players put up for them
	Game.wallet = maxi(Game.wallet, 400000)
	var shed := _quick_house("stock_shed", Vector2(-230.0, -30.0), p)
	var cows := _quick_house("cow_shed", Vector2(-200.0, -35.0), p)
	await _wait(main, 1.0)
	_check(shed != "" and cows != "" and FarmHouses.takes(shed, "goat") and FarmHouses.takes(cows, "steer"), "a small-stock shed and a cow shed stand (%s, %s)" % [shed, cows])
	Game.request("buy_animal", ["goat"])
	Game.request("buy_animal", ["steer"])
	await _wait(main, 1.5)
	_check(FarmMarket.waiting().size() == 2, "a goat and a steer wait at the market")
	BuildShots._cam(main, mc + Vector3(-6.0, 4.0, -9.0), mc + Vector3(0.5, 0.8, 0))
	await _snap(main, "big_08_goat_and_steer_at_market")
	await _stand(main, p, mc + Vector3(FarmMarket.YARD.x * 0.5 + 1.3, 0, -FarmMarket.YARD.y * 0.5 - 2.4), mc)
	await _wait(main, 0.6)
	await _press_e(main, "E: Deliver", "order the delivery of the goat and the steer with E")
	Game.day += 1
	Game.minutes = 6.2 * 60.0
	await _wait(main, 1.5)
	Game.minutes = 10.0 * 60.0
	_check(shed != "" and cows != "" and FarmHouses.count_in(shed) == 1 and FarmHouses.count_in(cows) == 1, "next morning the goat is in the small-stock shed and the steer in the cow shed")
	await _wait(main, 2.5)
	if cows != "":
		var cs := FarmHouses.site_of(cows)
		var cc := _ground(BuildRules.site_x(cs), BuildRules.site_z(cs))
		BuildShots._cam(main, cc + Vector3(8.0, 6.5, -13.0), cc + Vector3(0, 0.5, 0))
		await _snap(main, "big_09_steer_in_cow_shed")
	if shed != "":
		var ss := FarmHouses.site_of(shed)
		var sc2 := _ground(BuildRules.site_x(ss), BuildRules.site_z(ss))
		BuildShots._cam(main, sc2 + Vector3(7.0, 5.5, -11.0), sc2 + Vector3(0, 0.5, 0))
		await _snap(main, "big_10_goat_in_shed")
	print("[farm] DIGEST BIG ", digest())


## Two players, big animals: the host puts up a pig house and buys a pig; the friend (a late joiner) leads it
## home on the rope and lets it in. Both PCs print the same digest at the end.
static func _big_host(main: Node, p: Player) -> void:
	Game.minutes = 10.0 * 60.0
	Game.wallet = maxi(Game.wallet, 200000)
	var id := _quick_house("pig_house", Vector2(-200.0, 30.0), p)
	p.global_position = FarmMarket.yard_center() + Vector3(6.0, 0.4, -8.0)
	Game.request("buy_animal", ["pig"])
	await _wait(main, 1.5)
	_check(id != "" and FarmHouses.exists(id) and FarmMarket.waiting().size() == 1, "host: a pig house stands and a pig waits at the market")
	print("[farm] DIGEST A ", digest())
	await _wait_friend(main)
	var t := 0.0
	var done := 0.0
	while t < 420.0 and done < 12.0:
		await _wait(main, 1.0)
		t += 1.0
		if id != "" and FarmHouses.count_in(id) >= 1:
			done += 1.0
		if int(t) % 2 == 0:
			print("[farm] DIGEST T ", digest())


static func _big_friend(main: Node, p: Player) -> void:
	var me := Net.my_id()
	await _wait(main, 5.0)
	print("[farm] DIGEST A ", digest())
	var id := ""
	for h: String in FarmHouses.ids():
		if not FarmHouses.is_fixed(h) and FarmHouses.takes(h, "pig"):
			id = h
	var pigs := FarmMarket.waiting()
	_check(id != "" and pigs.size() == 1, "friend (late joiner): sees the pig house and the pig at the market")
	if id == "" or pigs.is_empty():
		return
	var pid := int(pigs[0].id)
	await _wait(main, 1.0)
	await _face(main, p, pid)
	await _press_e(main, "E: Lead the pig on the rope", "friend: take the pig on the rope with E")
	await _wait(main, 1.0)
	_check(String(FarmExt.animal(pid).get("at", "")) == "lead:%d" % me, "friend: the host put the pig on my rope")
	var site := FarmHouses.site_of(id)
	var c := _ground(BuildRules.site_x(site), BuildRules.site_z(site))
	var home := c + Vector3(1.6, 0, -6.2)
	var mc := FarmMarket.yard_center()
	var mid := (mc + home) * 0.5
	await _walk(main, p, p.global_position, mid, 7.0)
	await _wait(main, 0.8)
	var pn := _node(main, pid)
	var gap := pn.global_position.distance_to(p.global_position) if pn != null else 99.0
	_check(gap < 5.0, "friend: on my screen the pig follows right behind me (%.1f m)" % gap)
	BuildShots._cam(main, p.global_position + Vector3(4.5, 3.0, 4.5), p.global_position + Vector3(0, 0.6, 0))
	await _snap(main, "friend_big_01_pig_on_rope")
	BuildShots._own_view(p)
	await _walk(main, p, mid, home, 7.0)
	await _wait(main, 1.5)
	await _press_e(main, "E: Let 1 pig into the pig house", "friend: let the pig into its house with E")
	await _wait(main, 1.5)
	_check(FarmHouses.house_of(FarmExt.animal(pid)) == id, "friend: the pig lives in the pig house")
	await _wait(main, 2.0)
	BuildShots._cam(main, c + Vector3(6.5, 5.0, -10.5), c + Vector3(0, 0.5, -0.5))
	await _snap(main, "friend_big_02_pig_home")
	print("[farm] DIGEST END ", digest())
