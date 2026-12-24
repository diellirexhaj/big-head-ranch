class_name TuningShots
extends RefCounted
## Screenshots and in-game checks for the tuning garage (`--shot ext_tuning...`). Not used in normal play.


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	if mode == "tuning_test":
		await _test(main, player)
	elif mode == "tuning_screen":
		await _screen(main, player)
	elif mode == "tuning_mp":
		await _mp(main, player)
	elif mode == "tuning_diag":
		_diag(main.world, 0)
	else:
		await _garage(main, player, mode == "tuning_night")
	tree.quit()


static func _floor() -> float:
	if MapPlan.rehoused("tuning"):   # --- rh1 seat --- the hall floor in the garage's own numbers (_w() carries them)
		return TuningGarage.FLOOR_UP
	return MapBuilder.height(TuningExt.PAD.x, TuningExt.PAD.y) + TuningGarage.FLOOR_UP


## --- rh1 seat --- a point of the tour written in today's numbers, in the world (on its pad on the new map).
static func _w(v: Vector3) -> Vector3:
	return MapPlan.from_today("tuning", v)


static func _cam(main: Node, pos: Vector3, look: Vector3, fov: float = 55.0) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = _w(pos)   # --- rh1 seat ---
	cam.look_at(_w(look))
	return cam


## Put a car on the ring, resting on the floor exactly as it rested where it was parked.
static func _car_to_pad(car: Node3D) -> void:
	var rest := car.global_position.y - MapBuilder.height(car.global_position.x, car.global_position.z)
	rest = clampf(rest, 0.2, 1.6)
	car.global_transform = MapPlan.rehouse_xf("tuning") * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(TuningExt.PAD.x, _floor() + rest + 0.05, TuningExt.PAD.y))   # --- rh1 seat ---
	if car is RigidBody3D:
		(car as RigidBody3D).linear_velocity = Vector3.ZERO
		(car as RigidBody3D).angular_velocity = Vector3.ZERO


static func _garage(main: Node, player: Node3D, night: bool) -> void:
	var tree := main.get_tree()
	var f := _floor()
	Game.minutes = (22.5 if night else 12.0) * 60.0
	player.global_position = _w(Vector3(276.0, f + 0.4, 204.0))
	var cam := _cam(main, Vector3(284.0, f + 4.6, 174.0), Vector3(256.0, f + 3.0, 193.0))
	await tree.create_timer(2.5).timeout
	main._save_shot("outside")
	cam.global_position = _w(Vector3(291.0, f + 2.0, 190.0))
	cam.look_at(_w(Vector3(258.0, f + 4.2, 193.0)))
	await tree.create_timer(0.4).timeout
	main._save_shot("front")
	cam.global_position = _w(Vector3(260.8, f + 2.6, 186.0))
	cam.look_at(_w(Vector3(249.0, f + 1.2, 196.5)))
	await tree.create_timer(0.4).timeout
	main._save_shot("inside")


static func _screen(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	Game.minutes = 12.0 * 60.0
	var bay := main.world.get_node_or_null("TuningBay") as TuningBay
	if bay == null or Game.vehicles.is_empty():
		print("[tuning] no bay or no vehicles")
		return
	var vname := String(Game.vehicles[0].name)
	var car := Game._vehicle_node(vname)
	player.global_position = _w(Vector3(TuningExt.PAD.x + 6.0, _floor() + 0.4, TuningExt.PAD.y + 9.0))
	await tree.create_timer(1.0).timeout
	_car_to_pad(car)
	await tree.create_timer(1.5).timeout
	Game.seats[vname] = [Net.my_id()]
	Game.wallet = 600000
	bay.open(car, true)
	await tree.create_timer(0.8).timeout
	main._save_shot("paint_before")
	bay.screen.preview_paint(9)
	await tree.create_timer(0.5).timeout
	main._save_shot("paint_try")
	Game.request("tuning_buy", [vname, "paint", 9])
	bay.screen.show_cat("engine")
	await tree.create_timer(0.6).timeout
	main._save_shot("engine_before")
	Game.request("tuning_buy", [vname, "engine", 1])
	await tree.create_timer(0.8).timeout
	main._save_shot("engine_after")
	bay.screen.show_cat("brakes")
	await tree.create_timer(0.5).timeout
	main._save_shot("brakes_before")
	Game.request("tuning_buy", [vname, "brakes", 1])
	await tree.create_timer(0.8).timeout
	main._save_shot("brakes_after")
	bay.close()


## Lists everything of the base world that stands inside the garage's zone (it must be empty).
static func _diag(n: Node, depth: int) -> void:
	for c in n.get_children():
		if c.name == "TuningGarage" or c.name == "TuningBay" or c.is_in_group("vehicles"):
			continue
		if c is Node3D and depth >= 1 and TuningExt.ZONE.has_point(Vector2(MapPlan.to_today("tuning", (c as Node3D).global_position).x, MapPlan.to_today("tuning", (c as Node3D).global_position).z)):
			print("[tuning] in zone: ", c.get_path(), " ", c.get_class(), " at ", (c as Node3D).global_position.snappedf(0.1))
			continue
		if depth < 2:
			_diag(c, depth + 1)


## Two-player check, host side: wait for a friend, sell paint + engine + turbo + weight, stay up for a late joiner.
static func _mp(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	if Game.vehicles.is_empty():
		return
	var me := Net.my_id()
	var vname := String(Game.vehicles[0].name)
	var car := Game._vehicle_node(vname)
	await tree.create_timer(22.0).timeout
	_car_to_pad(car)
	player.global_position = _w(Vector3(TuningExt.PAD.x + 2.5, _floor() + 0.4, TuningExt.PAD.y + 2.5))
	await tree.create_timer(1.0).timeout
	Game.seats[vname] = [me]
	Game.wallet = 2000000
	for req: Array in [[vname, "paint", 9], [vname, "engine", 1], [vname, "turbo", 1], [vname, "weight", 1], [vname, "brakes", 1]]:
		TuningExt.handle(me, "tuning_buy", req)
	print("[tuning] host sold paint, engine 1, turbo 1, weight 1 for ", vname, "  wallet ", Game.wallet)
	await tree.create_timer(34.0).timeout


## The checks: rules without a world, then real purchases on the host. Prints PASS or the failures.
static func _test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var bad: Array = TuningExt.selftest()
	var me := Net.my_id()
	var bay := main.world.get_node_or_null("TuningBay") as TuningBay
	if bay == null:
		bad.append("the garage was not built")
	if Game.vehicles.is_empty():
		bad.append("a new game has no vehicles")
	if bad.is_empty():
		var vname := String(Game.vehicles[0].name)
		var car := Game._vehicle_node(vname)
		var vtype := String(car.vtype)
		var stock: Dictionary = Defs.VEHICLES[vtype]
		Game.wallet = 1000000
		var keep_cars := TuningExt.cars.duplicate(true)
		# 1. car far away: nothing is sold
		var w := Game.wallet
		TuningExt.handle(me, "tuning_buy", [vname, "paint", 9])
		if Game.wallet != w:
			bad.append("sold paint to a car that is not at the garage")
		_car_to_pad(car)
		player.global_position = _w(Vector3(TuningExt.PAD.x + 2.5, _floor() + 0.4, TuningExt.PAD.y + 2.5))
		await tree.create_timer(1.0).timeout
		# 2. nobody sits in it: nothing is sold
		var keep_seats: Variant = Game.seats.get(vname, [])
		Game.seats[vname] = []
		TuningExt.handle(me, "tuning_buy", [vname, "paint", 9])
		if Game.wallet != w:
			bad.append("sold paint to somebody who is not in the car")
		Game.seats[vname] = [me]
		if TuningExt.refuse(424242, vname) == "" or TuningExt.refuse(me, "No such car") == "" or TuningExt.refuse(me, vname) != "":
			bad.append("the who-may-tune check is wrong")
		# 3. rubbish requests change nothing and do not crash
		for junk: Array in [[], [5, 5, 5], [vname], [vname, "nope", 1], [vname, "paint", 999], [vname, "paint", "1"],
				[vname, "paint", -1], [vname, "engine", 1.5], [vname, "engine", 3], [vname, "engine", 0],
				["x".repeat(500), "engine", 1], [vname, "turbo", 2], [vname, ["engine"], 1]]:
			TuningExt.handle(me, "tuning_buy", junk)
		if Game.wallet != w or TuningExt.level(vname, "engine") != 0 or TuningExt.cars.has(vname):
			bad.append("a rubbish request changed something")
		if not TuningExt.handle(me, "tuning_whatever", []) or TuningExt.handle(me, "buy_vehicle", []):
			bad.append("handle() claims the wrong actions")
		# 4. paint
		TuningExt.handle(me, "tuning_buy", [vname, "paint", 9])
		if Game.wallet != w - TuningExt.PAINT_PRICE or String(TuningExt.row_of(vname).color) != TuningExt.PALETTE[9]:
			bad.append("paint was not sold properly")
		if not (car.color as Color).is_equal_approx(Color(TuningExt.PALETTE[9])):
			bad.append("the car did not change colour")
		TuningExt.handle(me, "tuning_buy", [vname, "paint", 9])
		if Game.wallet != w - TuningExt.PAINT_PRICE:
			bad.append("the same paint was charged twice")
		# 5. engine step 1: saved in the vehicle row, and the car really gets stronger
		w = Game.wallet
		var e0 := float(car.def.engine)
		TuningExt.handle(me, "tuning_buy", [vname, "engine", 1])
		var p1 := int(Defs.UPGRADES.engine.levels[0].price)
		if Game.wallet != w - p1 or int(Game.vehicle_upgrades(vname).get("engine", 0)) != 1:
			bad.append("engine step 1 was not sold properly")
		if float(car.def.engine) < e0 * 1.1:
			bad.append("engine step 1 did not make the car stronger (%s -> %s)" % [e0, car.def.engine])
		print("[tuning] engine force %.0f -> %.0f, top speed %.1f -> %.1f m/s" % [e0, float(car.def.engine), float(stock.top_speed), float(car.def.top_speed)])
		# 6. not enough money
		Game.wallet = 10
		TuningExt.handle(me, "tuning_buy", [vname, "tires", 1])
		if Game.wallet != 10 or TuningExt.level(vname, "tires") != 0:
			bad.append("sold tyres without enough money")
		# 7. grip (tyres) + the board parts: turbo, gearbox, weight
		Game.wallet = 2000000
		w = Game.wallet
		var g0 := float(car.def.grip)
		TuningExt.handle(me, "tuning_buy", [vname, "tires", 1])
		if float(car.def.grip) <= g0:
			bad.append("tyres did not add grip")
		TuningExt.handle(me, "tuning_buy", [vname, "turbo", 1])
		TuningExt.handle(me, "tuning_buy", [vname, "weight", 1])
		TuningExt.handle(me, "tuning_buy", [vname, "brakes", 1])
		var spent := int(Defs.UPGRADES.tires.levels[0].price) + int(TuningExt.PARTS.turbo.levels[0].price) + int(TuningExt.PARTS.weight.levels[0].price) + int(TuningExt.PARTS.brakes.levels[0].price)
		if Game.wallet != w - spent or TuningExt.level(vname, "turbo") != 1 or TuningExt.level(vname, "weight") != 1 or TuningExt.level(vname, "brakes") != 1:
			bad.append("turbo / weight / brakes were not sold properly")
		bay.apply_all()
		# brakes: braking at 15 m/s with all wheels down must give 15% extra stopping force, none without the pedal
		var rb := car as RigidBody3D
		var keep_v := rb.linear_velocity
		var keep_b: float = car.brake
		var keep_w: Array = []
		for wd: Dictionary in car.wheels:
			keep_w.append(wd.get("grounded", false))
			wd["grounded"] = true
		rb.linear_velocity = -rb.global_basis.z * 15.0
		car.brake = 1.0
		var extra := TuningBay.brake_assist(rb).length()
		car.brake = 0.0
		var none := TuningBay.brake_assist(rb).length()
		rb.linear_velocity = keep_v
		car.brake = keep_b
		for i in car.wheels.size():
			car.wheels[i]["grounded"] = keep_w[i]
		if not is_equal_approx(extra, rb.mass * 9.0 * 0.15) or none != 0.0:
			bad.append("brakes step 1 does not add 15%% stopping force (%s of %s)" % [extra, rb.mass * 9.0])
		print("[tuning] brakes step 1: stock stopping force %.0f N, extra %.0f N" % [rb.mass * 9.0, extra])
		var want := TuningExt.tuned_def(vtype, Game.vehicle_upgrades(vname), TuningExt.cars.get(vname, {}))
		for k in ["engine", "top_speed", "grip", "rear_grip", "mass"]:
			if not is_equal_approx(float(want[k]), float(car.def[k])):
				bad.append("the car's %s is %s but the screen says %s" % [k, car.def[k], want[k]])
		if not is_equal_approx(float(car.mass), float(stock.mass) * 0.96):
			bad.append("weight step 1 did not make the car lighter (%s)" % car.mass)
		if (Defs.VEHICLES[vtype] as Dictionary).has("_tun") or not is_equal_approx(float(Defs.VEHICLES[vtype].engine), float(stock.engine)):
			bad.append("the shared stock list was changed")
		print("[tuning] with turbo: engine force %.0f, mass %.0f kg, grip %.2f -> %.2f" % [float(car.def.engine), float(car.mass), g0, float(car.def.grip)])
		# 8. what is saved comes back the same, and a car that is gone loses its entry
		var saved: Variant = JSON.parse_string(JSON.stringify(Ext.seat_state("tuning")))
		var before := TuningExt.cars.duplicate(true)
		TuningExt.apply_state({})
		bay.apply_all()
		if not is_equal_approx(float(car.mass), float(stock.mass)) or String(car.def.get("_tun", "")) != "":
			bad.append("a new game did not take the parts off the car")
		TuningExt.apply_state(saved)
		if TuningExt.cars != before:
			bad.append("the save did not bring the parts back: %s" % str(TuningExt.cars))
		TuningExt.cars["Ghost car"] = {"turbo": 2}
		if not TuningExt.prune() or TuningExt.cars.has("Ghost car") or not TuningExt.cars.has(vname):
			bad.append("a car that is gone kept its entry")
		Game.seats[vname] = keep_seats
		TuningExt.cars = keep_cars
	if bad.is_empty():
		print("[tuning] SELFTEST PASS")
	else:
		for b in bad:
			print("[tuning] SELFTEST FAIL: ", b)
