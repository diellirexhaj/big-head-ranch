extends RefCounted
## --- rh2 seat --- `-- --newmap --shot rh2` : the country places re-housed on the new map (docs/full/MAP_PLAN.md
## section 5), each checked like tools/map_rehouse_tour.gd (on its pad, door to its street, something to stand on
## at the door, a free way to the street) plus its own game: the rink's ice, course gate and cocoa, the lake's
## fishing holes; the outfitters' reach and indoor safety; the range's counter, a round and a shot; the raceway's
## start line on the plan's circuit and one timed lap driven by a bot; the livestock shop's room, exit and yard.
## `--shot rh2_rink,range` runs only those. Pictures: shots/full/rh2_<place>_<view>.png. Lines: `[rh2] ...`.

const Yard := preload("res://scripts/mapplan/plan_yard.gd")
const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const ALL := ["rink", "outfitters", "range", "livestock", "castle", "dragstrip", "sledhill", "northpole", "lumber", "campground", "treefarm", "windmills", "auction", "snowberry", "pondpark", "raceway"]
const NODES := {"rink": "WinterVillage", "outfitters": "CombatShop", "range": "GunRange", "raceway": "FrostbiteRaceway", "livestock": "PlanShop_livestock"}

static var _fails := 0


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	await tree.create_timer(4.0).timeout
	Game.minutes = 12.5 * 60.0
	Game.wallet = maxi(Game.wallet, 500000)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var places: Array = ALL.duplicate()
	if Settings.cl_shot.contains("_"):
		places = Array(Settings.cl_shot.get_slice("_", 1).split(","))
	print("[rh2] tour of %s (new map: %s)" % [str(places), str(MapPlan.on())])
	if not Settings.cl_shot.contains("_"):
		_probe()
	if world.get_node_or_null("PlanGround") == null and world.get_node_or_null("PlanYard") == null:
		var part := MapPlan.part_root(world, "PlanYard")
		for id: String in places:
			var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
			var r := Rect2(float(l["x"]) - 90.0, float(l["z"]) - 90.0, 180.0, 180.0)
			if id == "raceway":
				r = r.merge(PoiRaceway.TRACK_BOX.grow(30.0))
			Yard._ground(part, r)
			Yard._roads(part, r)
		print("[rh2] laid plain plan ground and roads round the places (no PlanGround in this checkout)")
		await tree.create_timer(1.0).timeout
	if world.get_node_or_null("PlanWater") == null and places.has("rink"):
		_tour_ice(MapPlan.part_root(world, "PlanYard"))
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1500.0
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	for id: String in places:
		await _place(main, world, cam, p, id)
	_bear()
	print("[rh2] DONE fails=%d" % _fails)
	cam.queue_free()
	await tree.create_timer(0.3).timeout
	tree.quit()


## The plan's ground round the pads still to do: heights above each pad's floor on a 10 m grid in the pad's frame
## (+Z = to the street; r = road, w = water), to size their frames and shelves.
static func _probe() -> void:
	for id: String in ["castle", "sledhill", "campground", "treefarm", "pondpark", "rink"]:
		var a := MapPlan.anchor(id)
		var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
		print("[probe] %s pad y %.2f lot %.0f x %.0f" % [id, a.origin.y, float(l["w"]), float(l["d"])])
		var hw := float(l["w"]) * 0.5 + 20.0
		var hd := float(l["d"]) * 0.5 + 20.0
		for zi in range(-int(hd / 10.0), int(hd / 10.0) + 1):
			var row := "[probe]  z %4d:" % (zi * 10)
			for xi in range(-int(hw / 10.0), int(hw / 10.0) + 1):
				var w := a * Vector3(xi * 10.0, 0.0, zi * 10.0)
				var tag := "r" if MapPlan.on_road(w.x, w.z) else ("w" if MapPlan.water_at(w.x, w.z) != "" else " ")
				row += " %5.1f%s" % [MapPlan.surface_height(w.x, w.z) - a.origin.y, tag]
			print(row)


## The plan's lake as a plain flat ice sheet, only when plan_water.gd is not in this checkout (tour only).
static func _tour_ice(part: Node3D) -> void:
	var lk: Dictionary = (MapPlan.data()["water"] as Dictionary)["lake"]
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.2
	cm.radial_segments = 64
	mi.mesh = cm
	mi.material_override = Toon.mat(Color("#bcd8ea"), 0.0)
	mi.scale = Vector3(float(lk["rx"]) + 2.0, 1.0, float(lk["rz"]) + 2.0)
	mi.position = Vector3(float(lk["c"][0]), float(lk["y"]) - 0.1, float(lk["c"][1]))
	part.add_child(mi)
	var sb := StaticBody3D.new()
	sb.set_meta("surface", "ice")
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(float(lk["rx"]) * 1.4, 0.2, float(lk["rz"]) * 1.4)
	cs.shape = bx
	sb.add_child(cs)
	part.add_child(sb)
	sb.position = mi.position


static func _bad(id: String, bad: Array, what: String) -> void:
	bad.append(what)
	print("[rh2]   %s: FAIL %s" % [id, what])


static func _place(main: Node, world: Node3D, cam: Camera3D, p: Node3D, id: String) -> void:
	var tree := main.get_tree()
	var space := world.get_world_3d().direct_space_state
	var bad: Array = []
	if not MapPlan.rehoused(id):
		_bad(id, bad, "not re-housed (no TODAY_FRAMES row or no place in the plan)")
	var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
	var door := MapPlan.door(String(l["id"]))
	var fc: Array = l["face"]
	var out := Vector3(float(fc[0]), 0.0, float(fc[1])).normalized()
	var fr: Array = l["front"]
	var street := door + out * (Vector2(float(fr[0]) - door.x, float(fr[1]) - door.z).length() + 2.0)
	street.y = MapPlan.surface_height(street.x, street.z)
	var side := Vector3(-out.z, 0.0, out.x)
	# go there first: far districts of the new map sleep (no ground colliders) until somebody comes near
	p.global_position = street + out * 3.0 + Vector3(0, 1.0, 0)
	p.set("velocity", Vector3.ZERO)
	await tree.create_timer(2.0).timeout
	var nn := String(NODES.get(id, "PlanPlace_" + id))
	var n := world.find_child(nn, true, false) as Node3D
	if n == null:
		_bad(id, bad, "no node %s" % nn)
	# the place's own frame stands where the plan wants it
	if n != null:
		var want := MapPlan.rehouse_xf(id)
		match id:
			"outfitters":
				want = want * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(CombatExt.SHOP_POS.x, 0.0, CombatExt.SHOP_POS.z))
			"range":
				want = want * Transform3D(Basis(), Vector3(GunRange.ORIGIN.x, 0.0, GunRange.ORIGIN.z))
			"raceway", "sledhill":
				want = Transform3D.IDENTITY
			"rink":
				want = Geo.vxf()
		if n.global_transform.origin.distance_to(want.origin) > 0.05:
			_bad(id, bad, "the node stands at %s, the plan wants %s" % [str(n.global_position.snappedf(0.1)), str(want.origin.snappedf(0.1))])
	# something to stand on at the door, a free way to the street (as the recipe's tour)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(door + out * 0.6 + Vector3(0, 3, 0), door + out * 0.6 + Vector3(0, -3, 0)))
	if hit.is_empty() or absf((hit["position"] as Vector3).y - door.y) > 0.45:
		_bad(id, bad, "nothing to stand on at the door (%s)" % ("no floor" if hit.is_empty() else "floor %.2f, door %.2f" % [(hit["position"] as Vector3).y, door.y]))
	for hgt: float in [0.6, 1.5]:
		var from := door + Vector3(0, hgt, 0) + out * 0.7
		var h2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(street.x, maxf(street.y, door.y) + hgt, street.z)))
		if not h2.is_empty():
			_bad(id, bad, "the way to the street is blocked %.1f m out by %s" % [(h2["position"] as Vector3).distance_to(from), String((h2["collider"] as Node).get_path()).trim_prefix("/root/Main/")])
			break
	var info := ""
	match id:
		"rink":
			info = await _rink(main, cam, p, bad)
		"outfitters":
			info = _outfitters(p, bad)
		"range":
			info = await _range(main, world, cam, p, bad)
		"raceway":
			info = await _raceway(main, world, cam, p, bad)
		"livestock":
			info = await _livestock(main, cam, p, bad)
		"castle":
			info = await _castle(main, cam, p, bad)
		"dragstrip":
			info = await _dragstrip(main, world, cam, p, bad)
		"sledhill":
			info = await _sledhill(main, cam, p, bad)
		"northpole":
			var santa := world.find_child("Talk_Santa", true, false) as Node3D
			var sd := santa.global_position.distance_to(door) if santa else 999.0
			if sd > 40.0:
				_bad(id, bad, "Santa is %.0f m from the lodge's door" % sd)
			info = "Santa %.0f m from the door" % sd
		"lumber":
			var md := Spots.at("mill_door") if Spots.has("mill_door") else Vector3.ZERO
			var ml := MapPlan.anchor("lumber").affine_inverse() * md
			if absf(ml.x) > 40.0 or absf(ml.z) > 30.0:
				_bad(id, bad, "the mill_door spot %s is not at the mill" % str(md))
			info = "mill_door spot local %s" % str(ml.snappedf(0.1))
	var eye := street + out * 10.0 + side * 9.0 + Vector3(0, 3.2, 0)
	eye.y = maxf(eye.y, MapPlan.surface_height(eye.x, eye.z) + 3.2)
	p.global_position = street + out * 3.0 + Vector3(0, 1.0, 0)
	await _snap(main, cam, "rh2_%s_street" % id, eye, door + Vector3(0, 3.0, 0) - out * 4.0)
	var air_back := 6.0 if id != "raceway" else 60.0
	await _snap(main, cam, "rh2_%s_air" % id, door + out * 45.0 + side * 30.0 + Vector3(0, 55.0, 0), door - out * air_back)
	if not bad.is_empty():
		_fails += 1
	print("[rh2] %s (%s, %s): pad %s door %s | %s | %s" % [id, String(MapPlan.place(id)["name"]), String(l.get("address", "")), str(MapPlan.anchor(id).origin.snappedf(0.1)), str(door.snappedf(0.1)),
		info, "PASS" if bad.is_empty() else "FAIL: " + "; ".join(bad)])


# ---------------------------------------------------------------- the rink and the lake
static func _rink(main: Node, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var ctrl := main.get("world").find_child("WinterCtrl", true, false) as Node3D
	# stand on the rink ice: the ice must hold the player at the ice height
	var on := Geo.rw(Vector3(Geo.RINK_C.x + 30.0, Geo.ICE_Y + 0.4, Geo.RINK_C.y + 6.0))
	p.global_position = on
	p.set("velocity", Vector3.ZERO)
	await tree.create_timer(1.0).timeout
	var iy := Geo.rw(Vector3(Geo.RINK_C.x + 30.0, Geo.ICE_Y, Geo.RINK_C.y + 6.0)).y
	var ice_ok := Geo.on_ice_w(p.global_position) and absf(p.global_position.y - iy) < 0.35
	if not ice_ok:
		_bad("rink", bad, "the player is not held on the rink ice (y %.2f, ice %.2f, on_ice %s)" % [p.global_position.y, iy, str(Geo.on_ice_w(p.global_position))])
	await _snap(main, cam, "rh2_rink_ice", Geo.rw(Vector3(Geo.RINK_C.x + 36.0, Geo.ICE_Y + 2.2, Geo.RINK_C.y + 14.0)), Geo.rw(Vector3(Geo.RINK_C.x - 10.0, Geo.ICE_Y + 1.0, Geo.RINK_C.y - 6.0)))
	# the course's START gate: skate across it heading west on the outer lane
	var gate := -1
	if ctrl:
		ctrl.set("_gate", 0)
		for x: float in [30.0, 29.0, 27.5, 26.5]:
			p.global_position = Geo.rw(Vector3(Geo.RINK_C.x + x, Geo.ICE_Y + 0.05, Geo.RINK_C.y - 17.0))
			p.set("velocity", Vector3.ZERO)
			await tree.physics_frame
			await tree.physics_frame
		gate = int(ctrl.get("_gate"))
		ctrl.set("_gate", 0)
	if gate < 1:
		_bad("rink", bad, "crossing the START gate did not start a run (gate %d)" % gate)
	# hot chocolate at the cocoa stand (a host request with a reach check)
	p.global_position = Geo.vxf() * (Geo.cocoa_local() + Vector3(-3.5, 0.3, 0.0))
	await tree.create_timer(0.4).timeout
	var w0 := Game.wallet
	Game.request("winter_cocoa", [])
	await tree.create_timer(0.4).timeout
	var cocoa := w0 - Game.wallet == Geo.COCOA_PRICE
	if not cocoa:
		_bad("rink", bad, "no hot chocolate at the stand (wallet %d -> %d)" % [w0, Game.wallet])
	Game._set_carry(1, "")
	# the lake: holes out on the plan's ice, reach check, the shore things
	# the plan's lake (no winter lake of its own on the new map): skating on it still counts as ice
	var lk := Geo.lake_point(1.57, -20.0)
	var lake_ok := (main.get("world") as Node3D).find_child("GlimmerfrostLake", true, false) == null and Geo.on_ice_w(Vector3(lk.x, Geo.LAKE_ICE_Y, lk.y))
	if not lake_ok:
		_bad("rink", bad, "the winter seat's own lake is built, or the plan's lake does not skate")
	return "ice %s, start gate %d, cocoa %s, plan's lake skates and no own lake %s, lake ice y %.2f" % [str(ice_ok), gate, str(cocoa), str(lake_ok), Geo.LAKE_ICE_Y]


# ---------------------------------------------------------------- Bonk & Bramble
static func _outfitters(p: Node3D, bad: Array) -> String:
	var door := MapPlan.door("outfitters")
	var reach := CombatExt.shop_dist(door)
	if reach > CombatExt.SHOP_REACH:
		_bad("outfitters", bad, "the door is %.1f m from the shop's middle (reach %.0f)" % [reach, CombatExt.SHOP_REACH])
	var inside := MapPlan.from_today("outfitters", CombatExt.SHOP_POS + Vector3(0, 1.0, 0))
	var safe := GunNet.safe_spot(inside)
	if not safe:
		_bad("outfitters", bad, "inside the shop is not a no-shooting spot")
	var keeper := MapPlan.from_today("outfitters", CombatExt.SHOP_POS)
	p.global_position = door + Vector3(0, 0.5, 0)
	return "door %.1f m from the counter, indoor no-shooting %s, shop middle %s, label %s" % [reach, str(safe), str(keeper.snappedf(0.1)), str(CombatExt.places())]


# ---------------------------------------------------------------- Bramble's Range
static func _range(main: Node, world: Node3D, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var rg := world.find_child("GunRange", true, false) as GunRange
	var stand := MapPlan.from_today("range", Vector3(GunRange.lane_x(1), 0.3, GunRange.ORIGIN.z - 1.0))
	p.global_position = stand + Vector3(0, 0.3, 0)
	await tree.create_timer(0.6).timeout
	var near := GunRange.near_counter(p.global_position) and GunRange.on_range(p.global_position)
	if not near:
		_bad("range", bad, "the firing line is not at the counter / on the range")
	var started := false
	var shot := []
	if rg:
		rg.host_start(1, 0)
		await tree.create_timer(GunRange.COUNTDOWN + 1.0).timeout
		started = not rg.round_of(1).is_empty()
		var mv: Node3D = rg._movers[1] if rg._movers.size() > 1 else null
		if mv:
			var eye := p.global_position + Vector3(0, 1.5, 0)
			var tgt := mv.global_position + Vector3(0, 0.55, 0)
			shot = rg.ray_hit(eye, (tgt - eye).normalized(), 60.0)
	if not started:
		_bad("range", bad, "a round did not start at the counter")
	if shot.is_empty():
		_bad("range", bad, "a shot down lane 2 at the sliding snowman hit nothing")
	await _snap(main, cam, "rh2_range_lanes", stand + Vector3(0, 2.4, 0) - MapPlan.dir_from_today("range", Vector3(0, 0, 1)) * 3.0, MapPlan.from_today("range", Vector3(GunRange.ORIGIN.x, 1.0, GunRange.ORIGIN.z + 18.0)))
	return "counter %s, round %s, shot %s" % [str(near), str(started), str(shot.slice(0, 2))]


# ---------------------------------------------------------------- Frostbite Raceway: the plan's circuit, one timed lap
static func _raceway(main: Node, world: Node3D, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var rw := world.find_child("FrostbiteRaceway", true, false) as PoiRaceway
	var l := PoiRaceway.line()
	var c0 := Vector2.ZERO
	for f: Dictionary in MapPlan.features():
		if String(f.get("id", "")) == "circuit":
			c0 = Vector2(float(f["pts"][0][0]), float(f["pts"][0][1]))
	if l[0].distance_to(c0) > 1.0:
		_bad("raceway", bad, "the start line %s is not the plan's circuit start %s" % [str(l[0]), str(c0)])
	var board := world.find_child("RacewayBoard", true, false) as Node3D
	if board == null or not MapPlan.lot_at(board.global_position.x, board.global_position.z).get("id", "") == "pad_raceway":
		_bad("raceway", bad, "the lap board is not on the paddock's pad (%s)" % (str(board.global_position.snappedf(0.1)) if board else "missing"))
	var g0 := PoiRaceway._frame(0)
	await _snap(main, cam, "rh2_raceway_gate", g0 * Vector3(-14.0, 4.5, 24.0), g0 * Vector3(0.0, 4.0, 0.0))
	if board:
		await _snap(main, cam, "rh2_raceway_board", board.global_position + MapPlan.dir_from_today("raceway", Vector3(9.0, 1.5, 2.0)), board.global_position + Vector3(0, 1.6, 0))
	# one lap driven by the test input (the lap logic of the raceway is unchanged: start line, 6 gates, finish)
	var v: Vehicle = null
	for vn in tree.get_nodes_in_group("vehicles"):
		if v == null or str(vn.get("vtype")) == "pickup":
			v = vn as Vehicle
	if v == null or rw == null:
		_bad("raceway", bad, "no vehicle or no raceway for the lap")
		return ""
	var n := l.size()
	var s0 := l[n - 6]
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	var t0 := PoiRaceway.tangent(n - 6)
	v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-t0.x, -t0.y)), Vector3(s0.x, MapBuilder.height(s0.x, s0.y) + 1.0, s0.y))
	await tree.create_timer(0.5).timeout
	p.global_position = v.global_position + Vector3(3.0, 0.5, 0.0)
	await tree.create_timer(0.3).timeout
	Game.request("enter_vehicle", [String(v.name)])
	await tree.create_timer(1.0).timeout
	var laps0 := rw.laps_done
	var t := 0.0
	var max_off := 0.0
	var cap := 12.0
	var shot_done := false
	var log_t := 0.0
	while t < 210.0 and rw.laps_done <= laps0:
		await tree.physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		var pos := Vector2(v.global_position.x, v.global_position.z)
		var i := PoiRaceway.nearest(pos)
		max_off = maxf(max_off, pos.distance_to(l[i]))
		var speed := v.linear_velocity.length()
		var target := l[(i + 3 + int(speed * 0.35)) % n]
		var fwd := -v.global_transform.basis.z
		var ang := Vector2(fwd.x, fwd.z).angle_to((target - pos).normalized())
		var bend := absf(PoiRaceway.tangent(i).angle_to(PoiRaceway.tangent((i + 10) % n)))
		var limit := cap * clampf(1.15 - bend * 0.55, 0.45, 1.0)
		v.test_input = {"t": 1.0 if speed < limit else 0.0, "b": 0.6 if speed > limit + 3.0 else 0.0, "s": clampf(-ang * 2.2, -1.0, 1.0), "hb": false}
		log_t += dt
		if log_t > 8.0:
			log_t = 0.0
			print("[rh2]   lap t=%.0f i=%d/%d speed=%.1f off=%.1f y=%.1f (ground %.1f) gate=%d racing=%s" % [t, i, n, speed, pos.distance_to(l[i]), v.global_position.y, MapBuilder.height(pos.x, pos.y), rw._gate, str(rw._racing)])
		if not shot_done and rw._racing and rw._time > 20.0:
			shot_done = true
			await _snap(main, cam, "rh2_raceway_drive", v.global_position + v.global_transform.basis * Vector3(0, 4.0, 11.0), v.global_position + Vector3(0, 1.0, 0))
	v.test_input = {}
	var lap_ok := rw.laps_done > laps0 and PoiRules.lap_valid(rw.last_lap)
	if not lap_ok:
		_bad("raceway", bad, "no timed lap in %.0f s (gate %d, racing %s, worst %.1f m off the line)" % [t, rw._gate, str(rw._racing), max_off])
	Game.request("exit_vehicle", [String(v.name)])
	await tree.create_timer(0.8).timeout
	return "circuit %.0f m from the plan, lap %s in %.1f s (worst %.1f m off the line)" % [PoiRaceway.lap_length(), str(lap_ok), rw.last_lap, max_off]


# ---------------------------------------------------------------- Bramble Livestock Market
static func _livestock(main: Node, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var door := MapPlan.door("livestock")
	var sp: Array = MapBuilder.SHOP_SPOTS["livestock"]
	var trig := Vector2(float(sp[0]), float(sp[1]))
	var a := MapPlan.anchor("livestock")
	var tl := a.affine_inverse() * Vector3(trig.x, 0.0, trig.y)
	if absf(tl.x) > 12.0 or tl.z < 0.0 or tl.z > 22.0 or MapPlan.on_road(trig.x, trig.y):
		_bad("livestock", bad, "the shop's door spot %s is not at the shop front on its pad (local %s)" % [str(trig), str(tl.snappedf(0.1))])
	StoreInteriors.enter(p, "livestock")
	await tree.create_timer(0.5).timeout
	var inside := StoreInteriors.room_of(p.global_position) == "livestock"
	if not inside:
		_bad("livestock", bad, "going in does not reach the livestock room")
	var o := StoreInteriors.outside("livestock")
	var ol := a.affine_inverse() * o
	if absf(ol.x) > 12.0 or ol.z < 4.0 or MapPlan.on_road(o.x, o.z):
		_bad("livestock", bad, "coming out puts you at %s (local %s), not in front of the shop" % [str(o.snappedf(0.1)), str(ol.snappedf(0.1))])
	p.global_position = o
	var ramp := Spots.at("market_ramp") if Spots.has("market_ramp") else Vector3.ZERO
	var rl := a.affine_inverse() * ramp
	if absf(rl.x) > 31.0 or absf(rl.z) > 19.0:
		_bad("livestock", bad, "the market_ramp spot %s is not in the yard" % str(ramp))
	var pal := Defs.pallet_pos("livestock")
	await _snap(main, cam, "rh2_livestock_yard", a * Vector3(24.0, 6.0, 10.0), a * Vector3(-10.0, 0.5, -6.0))
	return "door spot local %s, inside %s, out at local %s, ramp local %s, pallet %s" % [str(tl.snappedf(0.1)), str(inside), str(ol.snappedf(0.1)), str(rl.snappedf(0.1)), str(pal.snappedf(0.1))]


# ---------------------------------------------------------------- Snowcrown Castle: light the beacon at the brazier
static func _castle(main: Node, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	p.global_position = MapPlan.from_today("castle", PoiCastle.BEACON_POS + Vector3(-1.6, 0.3, 0.0))
	await tree.create_timer(0.6).timeout
	Game.request("poi", ["beacon"])
	await tree.create_timer(0.5).timeout
	var now := float(Game.day) * 1440.0 + float(Game.minutes)
	var lit := PoiRules.beacon_burning((Game.missions.get("poi", {}) as Dictionary), now)
	if not lit:
		_bad("castle", bad, "the beacon did not light from the brazier")
	var gate := MapPlan.from_today("castle", Vector3(PoiCastle.WX0, 40.0, PoiCastle.GATE_Z))
	var gd := Vector2(gate.x - MapPlan.door("castle").x, gate.z - MapPlan.door("castle").z).length()
	await _snap(main, cam, "rh2_castle_gate", MapPlan.from_today("castle", Vector3(PoiCastle.WX0 - 26.0, 46.0, PoiCastle.GATE_Z + 10.0)), gate + Vector3(0, 4.0, 0))
	await _snap(main, cam, "rh2_castle_yard", MapPlan.from_today("castle", Vector3(PoiCastle.WX0 + 4.0, 52.0, PoiCastle.WZ0 + 4.0)), MapPlan.from_today("castle", Vector3(PoiCastle.KEEP_C.x, 42.0, PoiCastle.KEEP_C.y)))
	return "beacon lit %s, gate %.1f m behind the plan's door" % [str(lit), gd]


# ---------------------------------------------------------------- Snowblast Dragway: a start box and the start board
static func _dragstrip(main: Node, world: Node3D, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var box := MapPlan.from_today("dragstrip", DragStrip.box_centre(0) * Vector3(1, 0, 1))
	var lane := DragStrip.box_at(DragStrip.tt(box))
	if lane != 0:
		_bad("dragstrip", bad, "the left start box is not found at its place (%d)" % lane)
	var start := MapPlan.from_today("dragstrip", Vector3(DragStrip.STRIP_X, 0.0, DragStrip.START_Z))
	var on_plan := absf(start.z - 563.0) < 3.0 and start.x > 440.0 and start.x < 460.0
	var strip_hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start + Vector3(-60, 5, 0), start + Vector3(-60, -5, 0)))
	if strip_hit.is_empty():
		_bad("dragstrip", bad, "no strip surface 60 m down the run")
	var board := world.find_child("DragStartBoard", true, false) as Node3D
	if board:
		p.global_position = board.global_position + Vector3(0, 0.2, 0)
		await tree.create_timer(0.5).timeout
	Game.request("racing_start", [0])
	await tree.create_timer(0.6).timeout
	var opened := RaceNet.inst != null and RaceNet.inst.phase != RaceNet.IDLE
	if not opened:
		_bad("dragstrip", bad, "the start board did not open a race")
	await _snap(main, cam, "rh2_dragstrip_start", start + Vector3(14.0, 6.0, 12.0), start + Vector3(-40.0, 1.0, 0.0))
	return "start line %s (plan strip start (450, 563): %s), box 0 %s, race opened %s" % [str(start.snappedf(0.1)), str(on_plan), str(lane == 0), str(opened)]


# ---------------------------------------------------------------- Sled Hill: sleds up top
static func _sledhill(main: Node, cam: Camera3D, p: Node3D, bad: Array) -> String:
	var tree := main.get_tree()
	var top := MapBuilder.sled_top()
	var sp := Game.sled_spot(0)
	var up := MapPlan.height(top.x, top.y) - MapPlan.anchor("sledhill").origin.y
	if Vector2(sp.x, sp.z).distance_to(top) > 15.0 or up < 3.0:
		_bad("sledhill", bad, "the sled spots are not on a hilltop (top %.1f m over the pad)" % up)
	var hut := (main.get("world") as Node3D).find_child("SledsUp", true, false) as Node3D
	if hut:
		p.global_position = hut.global_position
		await tree.create_timer(0.4).timeout
	Game.request("sleds_up", [])
	await tree.create_timer(0.8).timeout
	var near := 0
	for v in tree.get_nodes_in_group("vehicles"):
		if str(v.get("vtype")) == "sled" and Vector2((v as Node3D).global_position.x, (v as Node3D).global_position.z).distance_to(top) < 25.0:
			near += 1
	if near < 1:
		_bad("sledhill", bad, "no sled up on the hilltop after 'pull the sleds up'")
	await _snap(main, cam, "rh2_sledhill_top", Vector3(top.x, MapPlan.height(top.x, top.y), top.y) + Vector3(12.0, 5.0, 12.0), Vector3(top.x, MapPlan.height(top.x, top.y) + 1.0, top.y))
	return "top %s %.1f m over the pad, %d sleds up there" % [str(top.snappedf(0.1)), up, near]


# ---------------------------------------------------------------- the bear's den in the plan's Bear Woods
static func _bear() -> void:
	var h := CombatExt.BEAR_HOME
	var ok := MapPlan.is_wild(h.x, h.z) and MapPlan.road_dist(h.x, h.z) > 25.0
	var sg := CombatExt.BEAR_SIGN
	ok = ok and not MapPlan.on_road(sg.x, sg.z, 1.0)
	if not ok:
		_fails += 1
	print("[rh2] bear: den %s (wild %s, %.0f m from a road), sign %s on road %s | %s" % [str(h), str(MapPlan.is_wild(h.x, h.z)), MapPlan.road_dist(h.x, h.z), str(sg.snappedf(0.1)), str(MapPlan.on_road(sg.x, sg.z, 1.0)), "PASS" if ok else "FAIL"])


static func _snap(main: Node, cam: Camera3D, nm: String, pos: Vector3, at: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(at, Vector3.UP)
	cam.current = true
	await main.get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/%s.png" % nm)
	print("[rh2] picture shots/full/%s.png" % nm)
