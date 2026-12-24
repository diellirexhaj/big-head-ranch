extends RefCounted
## Unit checks for the planes seat: the flying sums (plane_rules.gd), the landing marks, the aircraft rows in
## Defs.VEHICLES and the host's seat-change rule. Called from tests/test_runner.gd.


static func run(check: Callable) -> void:
	_test_rows(check)
	_test_lift(check)
	_test_performance(check)
	_test_landing_marks(check)
	_test_edges(check)
	_test_seat_change(check)
	_test_course(check)
	_test_airfield(check)
	_test_freight(check)


static func _test_rows(check: Callable) -> void:
	var types := PlanesExt.types()
	check.call(types.size() >= 1, "planes: at least one aircraft row")
	for t: String in types:
		var d: Dictionary = Defs.VEHICLES[t]
		var fp: Dictionary = d.plane
		check.call(PlanesExt.is_plane(t), "planes: %s is a plane" % t)
		for k: String in ["name", "model", "price", "mass", "engine", "top_speed", "grip", "rear_grip", "drift", "com_y", "anti_roll", "seats"]:
			check.call(d.has(k), "planes: %s row has the car key %s" % [t, k])
		for k2: String in ["vs", "clmax", "cl0", "cla", "cd0", "ki", "thrust", "v0", "bank", "roll_rate", "pitch_rate", "pitch_up", "pitch_down", "span", "inertia", "boxes"]:
			check.call(fp.has(k2), "planes: %s has the flying number %s" % [t, k2])
		check.call(ResourceLoader.exists(String(d.model)), "planes: %s model file exists" % t)
		check.call(int(d.price) > 0 and int(d.seats) >= 1, "planes: %s price and seats" % t)
		check.call((fp.boxes as Array).size() >= 3, "planes: %s has solid parts" % t)
	check.call(not PlanesExt.is_plane("comet") and not PlanesExt.is_plane("nope"), "planes: a car is not a plane")
	var car := PlanesExt.make_vehicle("comet")
	check.call(car is Vehicle and not (car is Aircraft), "planes: a car row still makes a Vehicle")
	car.free()


static func _test_lift(check: Callable) -> void:
	for t: String in PlanesExt.types():
		var fp: Dictionary = Defs.VEHICLES[t].plane
		var mass := float(Defs.VEHICLES[t].mass)
		var a_st := PlaneRules.stall_angle(fp)
		check.call(a_st > deg_to_rad(8.0) and a_st < deg_to_rad(18.0), "planes: %s stall angle is a wing's (8-18 deg)" % t)
		check.call(is_equal_approx(PlaneRules.cl(a_st, fp), float(fp.clmax)), "planes: %s lift peaks at the stall angle" % t)
		check.call(PlaneRules.cl(a_st + 0.3, fp) > float(fp.clmax) * 0.6, "planes: %s lift only sags past the stall (mush, no drop)" % t)
		check.call(PlaneRules.cl(1.57, fp) < 0.05, "planes: %s no lift flying flat-on" % t)
		check.call(PlaneRules.cl(-0.5, fp) < 0.0, "planes: %s pushes down at a big negative angle" % t)
		# the wing carries the weight exactly at the stall speed
		var lift := PlaneRules.q_area(mass, fp) * float(fp.vs) * float(fp.vs) * float(fp.clmax)
		check.call(absf(lift - mass * PlaneRules.G) < 1.0, "planes: %s carries its weight at the stall speed" % t)
		check.call(PlaneRules.thrust(1.0, 0.0, fp) == float(fp.thrust) and PlaneRules.thrust(1.0, float(fp.v0) + 5.0, fp) == 0.0 and PlaneRules.thrust(0.0, 10.0, fp) == 0.0, "planes: %s propeller pull ends" % t)
		check.call(PlaneRules.authority(0.0, fp) == 0.0 and is_equal_approx(PlaneRules.authority(float(fp.vs), fp), 1.0) and PlaneRules.authority(999.0, fp) <= 1.5, "planes: %s controls bite with air speed" % t)


static func _test_performance(check: Callable) -> void:
	for t: String in PlanesExt.types():
		var d: Dictionary = Defs.VEHICLES[t]
		var fp: Dictionary = d.plane
		var mass := float(d.mass)
		var top := PlaneRules.top_speed(mass, fp)
		var climb: Array = PlaneRules.best_climb(mass, fp)
		var glide: Array = PlaneRules.best_glide(mass, fp)
		check.call(top > float(fp.vs) * 1.8 and top < 95.0, "planes: %s top speed %.1f is sane" % [t, top])
		check.call(absf(top - float(d.top_speed)) < 3.0, "planes: %s row top_speed matches the sums (%.1f)" % [t, top])
		check.call(float(climb[0]) > 2.0 and float(climb[0]) < 12.0, "planes: %s climbs %.1f m/s" % [t, float(climb[0])])
		check.call(float(glide[0]) > 7.0 and float(glide[0]) < 16.0, "planes: %s glides %.1f:1" % [t, float(glide[0])])
		# cozy: taking off needs less than 9 seconds of standing pull to reach flying speed
		check.call(float(fp.thrust) / mass > float(fp.vs) * 1.2 / 9.0, "planes: %s has the pull for a short take-off" % t)
		# a full-bank turn at twice the stall speed stays inside 250 m
		check.call(PlaneRules.turn_radius(deg_to_rad(float(fp.bank)), float(fp.vs) * 2.0) < 250.0, "planes: %s turns tightly enough for the valley" % t)
	check.call(is_equal_approx(PlaneRules.turn_rate(0.0, 30.0), 0.0) and PlaneRules.turn_rate(0.5, 30.0) > 0.0 and PlaneRules.turn_rate(-0.5, 30.0) < 0.0, "planes: turn rate follows the bank")


static func _test_landing_marks(check: Callable) -> void:
	for t: String in PlanesExt.types():
		var fp: Dictionary = Defs.VEHICLES[t].plane
		var vs := float(fp.vs)
		check.call(PlaneRules.grade_landing(1.0, 2.0, 6.0, 0.5, vs * 1.1, fp) == PlaneRules.GOOD, "planes: %s level and slow is a good landing" % t)
		check.call(PlaneRules.grade_landing(2.0, -8.0, 0.0, 2.0, vs * 1.6, fp) == PlaneRules.GOOD, "planes: %s roughly level still counts as good" % t)
		check.call(PlaneRules.grade_landing(4.0, 0.0, 3.0, 0.0, vs * 1.2, fp) == PlaneRules.ROUGH, "planes: %s dropping in is a bumpy landing" % t)
		check.call(PlaneRules.grade_landing(1.0, 20.0, 3.0, 0.0, vs * 1.2, fp) == PlaneRules.ROUGH, "planes: %s one wing low is bumpy" % t)
		check.call(PlaneRules.grade_landing(1.0, 0.0, 3.0, 6.0, vs * 1.2, fp) == PlaneRules.ROUGH, "planes: %s sideways is bumpy" % t)
		check.call(PlaneRules.grade_landing(9.0, 0.0, 3.0, 0.0, vs * 1.2, fp) == PlaneRules.BAD, "planes: %s falling out of the sky tips it" % t)
		check.call(PlaneRules.grade_landing(1.0, 40.0, 3.0, 0.0, vs * 1.2, fp) == PlaneRules.BAD, "planes: %s wing first tips it" % t)
		check.call(PlaneRules.grade_landing(2.0, 0.0, -20.0, 0.0, vs * 1.5, fp) == PlaneRules.BAD, "planes: %s nose first tips it" % t)
	check.call(PlaneRules.grade_name(PlaneRules.GOOD) == "good" and PlaneRules.grade_name(PlaneRules.BAD) == "bad", "planes: landing mark names")


static func _test_edges(check: Callable) -> void:
	check.call(PlaneRules.edge_push(Vector2(0, 0), 400.0, 100.0) == 0.0, "planes: no rim wind in the valley")
	check.call(PlaneRules.edge_push(Vector2(399, -399), 400.0, 100.0) == 0.0, "planes: no rim wind just inside")
	check.call(is_equal_approx(PlaneRules.edge_push(Vector2(-450, 10), 400.0, 100.0), 0.5), "planes: rim wind grows past the line")
	check.call(PlaneRules.edge_push(Vector2(0, 900), 400.0, 100.0) == 1.0, "planes: rim wind is full far out")
	check.call(PlaneRules.ceiling_room(100.0, 420.0, 40.0) == 1.0 and PlaneRules.ceiling_room(420.0, 420.0, 40.0) == 0.0 and PlaneRules.ceiling_room(400.0, 420.0, 40.0) == 0.5, "planes: the ceiling closes in gently")
	check.call(PlanesExt.edge_half() < MapBuilder.HALF, "planes: the turn-back starts inside the map")


## The host's seat-change rule: only into a free seat of the vehicle you sit in, nothing else changes.
static func _test_seat_change(check: Callable) -> void:
	var keep: Dictionary = Game.seats.duplicate(true)
	Game.seats = {"VT": [7, 0, 9, 0]}
	check.call(Ext.handle(7, "planes_seat", ["VT", 1]) and Game.seats["VT"] == [0, 7, 9, 0], "planes: a rider moves to a free seat")
	Ext.handle(7, "planes_seat", ["VT", 2])
	check.call(Game.seats["VT"] == [0, 7, 9, 0], "planes: a taken seat stays taken")
	Ext.handle(5, "planes_seat", ["VT", 0])
	check.call(Game.seats["VT"] == [0, 7, 9, 0], "planes: somebody outside cannot take a seat this way")
	Ext.handle(7, "planes_seat", ["VT", 9])
	Ext.handle(7, "planes_seat", ["VT", -1])
	Ext.handle(7, "planes_seat", ["VT", "0"])
	Ext.handle(7, "planes_seat", [3, 0])
	Ext.handle(7, "planes_seat", [])
	Ext.handle(7, "planes_seat", ["nope", 0])
	check.call(Game.seats["VT"] == [0, 7, 9, 0], "planes: bad seat requests change nothing")
	Ext.handle(9, "planes_seat", ["VT", 0])
	check.call(Game.seats["VT"] == [9, 7, 0, 0], "planes: a rider may take the free front seat (vehicle stands / is no plane node)")
	Game.seats = keep


## Hoops course record: only a pilot's plausible time counts, the best one stays, saved state is cleaned.
static func _test_course(check: Callable) -> void:
	var keep_seats: Dictionary = Game.seats.duplicate(true)
	var keep_veh: Array = Game.vehicles.duplicate(true)
	var keep_best: Dictionary = PlanesExt.best.duplicate()
	var plane_type: String = PlanesExt.types()[0]
	Game.vehicles = [{"name": "VP", "type": plane_type}, {"name": "VC", "type": "comet"}]
	Game.seats = {"VP": [7, 9], "VC": [5, 0]}
	PlanesExt.best = {}
	Ext.handle(7, "planes_course", [61000])
	check.call(int(PlanesExt.best.get("ms", 0)) == 61000, "planes: a pilot's hoops time is kept")
	Ext.handle(7, "planes_course", [70000])
	check.call(int(PlanesExt.best.get("ms", 0)) == 61000, "planes: a slower hoops time does not replace the best")
	Ext.handle(7, "planes_course", [55000])
	check.call(int(PlanesExt.best.get("ms", 0)) == 55000, "planes: a faster hoops time is the new best")
	Ext.handle(9, "planes_course", [30000])
	check.call(int(PlanesExt.best.get("ms", 0)) == 55000, "planes: a rider cannot claim a hoops time")
	Ext.handle(5, "planes_course", [30000])
	check.call(int(PlanesExt.best.get("ms", 0)) == 55000, "planes: a car driver cannot claim a hoops time")
	Ext.handle(3, "planes_course", [30000])
	Ext.handle(7, "planes_course", [500])
	Ext.handle(7, "planes_course", [-5])
	Ext.handle(7, "planes_course", ["30000"])
	Ext.handle(7, "planes_course", [30000.0])
	Ext.handle(7, "planes_course", [])
	check.call(int(PlanesExt.best.get("ms", 0)) == 55000, "planes: impossible or malformed hoops times change nothing")
	var st: Dictionary = PlanesExt.state()
	PlanesExt.apply_state({})
	check.call(PlanesExt.best.is_empty(), "planes: a new world has no hoops record")
	PlanesExt.apply_state(JSON.parse_string(JSON.stringify(st)))
	check.call(int(PlanesExt.best.get("ms", 0)) == 55000 and PlanesExt.best.get("name") is String, "planes: the hoops record survives save and load")
	PlanesExt.apply_state({"best": {"name": 5, "ms": "x"}})
	check.call(PlanesExt.best.is_empty(), "planes: a broken saved record is dropped")
	PlanesExt.apply_state({"best": {"name": "A", "ms": 3}})
	check.call(PlanesExt.best.is_empty(), "planes: an impossible saved record is dropped")
	check.call(PlaneCourse.time_text(83400) == "1:23.4" and PlaneCourse.time_text(5000) == "0:05.0", "planes: hoops time text")
	Game.seats = keep_seats
	Game.vehicles = keep_veh
	PlanesExt.best = keep_best


## Northwind on the new map: strips, stands, the lesson, the airfield's own aircraft and what a save may carry.
static func _test_airfield(check: Callable) -> void:
	var was := MapPlan.on()
	MapPlan.force(true)
	check.call(Northwind.on(), "planes: the new map has a runway for Northwind")
	var rw := Northwind.runway()
	var a: Vector3 = rw[0]
	var b: Vector3 = rw[1]
	check.call(absf(a.distance_to(b) - 760.0) < 1.0 and float(rw[2]) >= 20.0, "planes: runway 760 m from the plan")
	check.call(absf(MapPlan.height((a.x + b.x) * 0.5, a.z) - Northwind.field_y()) < 0.3, "planes: the runway lies on level ground")
	check.call(Northwind.strip_at((a + b) * 0.5) == "air_strip", "planes: the middle of the runway is the air strip")
	check.call(PlaneRules.edge_push_rect(Vector2((a.x + b.x) * 0.5, a.z), PlanesExt.edge_rect(), PlanesExt.EDGE_BAND) == 0.0, "planes: no rim wind over Northwind's runway")
	check.call(PlaneRules.edge_push_rect(Vector2(MapPlan.bounds().end.x + 200.0, 0.0), PlanesExt.edge_rect(), PlanesExt.EDGE_BAND) == 1.0, "planes: full rim wind past the new map's edge")
	check.call(Northwind.strip_at(a + Vector3(0, 0, 200)) == "", "planes: 200 m off the runway is no strip")
	check.call(Northwind.strip_at(MapPlan.spot("sf_strip")) == "sf_strip", "planes: the Starfall spot lies on the Starfall strip")
	check.call(Northwind.strip_at(Vector3(282, 0, -762)) == "lake", "planes: the frozen lake counts as a strip")
	var rs := MapPlan.feature("ranch_strip")
	if not rs.is_empty():
		check.call(Northwind.strip_at(Vector3(-440, 0, 153)) == "ranch_strip", "planes: Far Meadow counts as a strip")
	var apron: Array = MapPlan.feature("apron").rect
	var r := Rect2(float(apron[0]), float(apron[1]), float(apron[2]), float(apron[3]))
	for i in Northwind.STANDS:
		check.call(r.has_point(Vector2(Northwind.stand(i).origin.x, Northwind.stand(i).origin.z)), "planes: stand %d lies on the apron" % i)
	var rings := Northwind.lesson_rings()
	check.call(rings.size() == 5, "planes: the lesson has five rings")
	for q: Vector3 in rings:
		check.call(q.y > MapPlan.height(q.x, q.z) + 20.0 and MapPlan.bounds().grow(-100.0).has_point(Vector2(q.x, q.z)), "planes: lesson ring clear of the ground and the rim")
	var h3 := Northwind.hangar_xf(3)
	check.call(h3.origin.distance_to(MapPlan.spot("air_hangar3")) < 30.0, "planes: hangar 3 stands by its story spot")
	# locks and what a save may carry
	PlanesExt.apply_state({"fleet": {"V900": "hire:skylark", "V901": "swallow", "V902": "cheat", 5: "swallow"}, "hired": {"V900": Game.day, "V903": "x"}, "fixed": "yes"})
	check.call(PlanesExt.fleet.size() == 2 and not PlanesExt.fleet.has("V902"), "planes: only known roles come in from a save")
	check.call(not PlanesExt.fixed and PlanesExt.hired.size() == 1, "planes: odd values from a save are dropped")
	check.call(PlanesExt.lock_reason(1, "V900") == "", "planes: a hired plane may be boarded today")
	check.call(PlanesExt.lock_reason(1, "V901") != "", "planes: the Barn Swallow is locked until mended")
	check.call(PlanesExt.lock_reason(1, "V123") == "", "planes: any other vehicle is never locked")
	PlanesExt.hired["V900"] = Game.day - 1
	check.call(PlanesExt.lock_reason(1, "V900") != "", "planes: yesterday's hire has run out")
	PlanesExt.fixed = true
	check.call(PlanesExt.lock_reason(1, "V901") == "", "planes: the mended Barn Swallow is lent free")
	check.call(PlanesExt.hire_price("skylark") > 0 and PlanesExt.hire_price("swallow") == 0, "planes: hire prices")
	check.call(PlanesExt.is_plane("swallow") and not PlanesExt.types().has("swallow"), "planes: the Barn Swallow flies like a Skylark and is not checked twice")
	PlanesExt.apply_state({})
	MapPlan.force(was)


## Air freight orders: two a day, between known strips, sane pay; a save cannot bring in odd orders.
static func _test_freight(check: Callable) -> void:
	var was := MapPlan.on()
	MapPlan.force(true)
	PlaneFreight.jobs = []
	PlaneFreight.refresh()
	check.call(PlaneFreight.jobs.size() == 2, "planes: two freight orders a day")
	for j: Dictionary in PlaneFreight.jobs:
		check.call(PlaneFreight.STRIPS.has(j.from) and PlaneFreight.STRIPS.has(j.to) and j.from != j.to, "planes: a freight order runs between two strips")
		check.call(int(j.n) >= 2 and int(j.n) <= 6 and int(j.pay) >= 15000 and int(j.pay) <= 40000, "planes: 2-6 crates for $150-$400")
		check.call(PlaneFreight.pickup(String(j.from)) != Vector3.ZERO, "planes: the crates have a place to wait at %s" % j.from)
	var first: Array = PlaneFreight.jobs.duplicate(true)
	PlaneFreight.jobs = []
	PlaneFreight.refresh()
	check.call(PlaneFreight.jobs == first, "planes: the same day gives the same orders")
	PlaneFreight.apply([{"from": "air_strip", "to": "moon", "n": 3}, {"from": "lake", "to": "air_strip", "n": 99, "pay": -5}, "x"], 2)
	check.call(PlaneFreight.jobs.size() == 1 and int(PlaneFreight.jobs[0].n) == 8 and int(PlaneFreight.jobs[0].pay) == 0 and PlaneFreight.done == 2, "planes: odd freight from a save is cleaned")
	PlaneFreight.apply(null, null)
	MapPlan.force(was)
