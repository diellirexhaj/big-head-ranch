class_name PlaneFreight
extends RefCounted
## Air freight (design 12.7): Juno pins two freight orders a day on the board in the Northwind office - carry 2 to 6
## crates between the strips (Northwind, Starfall, Glimmerfrost Lake, Far Meadow) for $150 to $400. Taking an order
## lays its crates down at the strip it starts from (item kind "freight", the order's number in the item's data);
## landing at the order's strip with all its crates aboard pays it. The host decides everything; the orders are
## made from the day number, so every PC that sees the state shows the same board.

const KIND := "freight"
const STRIPS := {"air_strip": "Northwind", "sf_strip": "Starfall strip", "lake": "Glimmerfrost Lake", "ranch_strip": "Far Meadow"}

static var jobs: Array = []    # [{id, day, from, to, n, pay, taken}] - today's two orders
static var done := 0           # orders flown in all


static func register() -> void:
	if ItemsExt.ON and not ItemsExt.kinds.has(KIND):
		ItemsExt.register_kind(KIND, {"name": "Freight crate", "plural": "freight crates", "size": "hand", "hand": 2, "pile": 12, "slot": 2,
			"model": "crate", "unit": Vector3(0.6, 0.45, 0.6)})


## Host: today's orders exist (made from the day number: the same every time).
static func refresh() -> void:
	if not jobs.is_empty() and int((jobs[0] as Dictionary).get("day", -1)) == Game.day:
		return
	jobs.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * Game.day + 17
	var others := ["sf_strip", "lake", "ranch_strip"]
	for i in 2:
		var far := String(others[(Game.day + i) % others.size()])
		var out := i == 0
		var n := rng.randi_range(2, 6)
		var pay := (12000 + n * 4000 + (6000 if far == "sf_strip" else 0)) / 100 * 100
		jobs.append({"id": Game.day * 10 + i, "day": Game.day, "from": "air_strip" if out else far, "to": far if out else "air_strip", "n": n, "pay": mini(pay, 40000), "taken": false})


## Where an order's crates are set down at a strip.
static func pickup(strip: String) -> Vector3:
	match strip:
		"air_strip":
			return MapPlan.anchor("terminal") * Vector3(-22.0, 0.3, -10.0)
		"sf_strip":
			var sf := MapPlan.feature("sf_strip")
			var q: Array = sf.pts
			var p := Vector3(float(q[1][0]) + float(sf.w) * 0.5 + 5.0, 0.0, float(q[1][1]) - 12.0)
			p.y = MapPlan.height(p.x, p.z) + 0.3
			return p
		"lake":
			var lk: Dictionary = (MapPlan.data().get("water", {}) as Dictionary).get("lake", {})
			return Vector3(float(lk.c[0]) - float(lk.rx) * 0.6, float(lk.y) + 0.4, Northwind.LAKE_Z + 14.0)
		"ranch_strip":
			var rs := MapPlan.feature("ranch_strip")
			var q2: Array = rs.pts
			var p2 := Vector3(float(q2[1][0]) - 10.0, 0.0, float(q2[1][1]) - float(rs.w) * 0.5 - 4.0)
			p2.y = MapPlan.height(p2.x, p2.z) + 0.3
			return p2
	return Vector3.ZERO


static func line(j: Dictionary) -> String:
	return "%d crates  %s -> %s   pays %s%s" % [int(j.n), String(STRIPS.get(String(j.from), "?")), String(STRIPS.get(String(j.to), "?")), Defs.money(int(j.pay)),
		"   (taken)" if bool(j.taken) else ""]


## Host: a player takes order `id` at the board.
static func take(peer: int, id: int) -> void:
	refresh()
	for j: Dictionary in jobs:
		if int(j.id) != id:
			continue
		if bool(j.taken):
			Game._toast_to(peer, "That order is already on its way.")
			return
		if not PlanesExt.lesson and not Game.sandbox:
			Game._toast_to(peer, "Juno: \"Fly my lesson first - five rings and a landing - then the freight is yours.\"")
			return
		var at := pickup(String(j.from))
		if at == Vector3.ZERO or not ItemsExt.ON:
			return
		j.taken = true
		ItemsExt.spawn(KIND, int(j.n), at, 0.0, int(j.id))
		Game.ext_sync("planes")
		Game._toast_to(peer, "Order taken: %d crates wait at %s. Load them into a plane and land at %s." % [int(j.n), String(STRIPS[String(j.from)]), String(STRIPS[String(j.to)])])
		return


## Host: an aircraft (vehicle name) just landed on `strip`: pay every order whose crates it carries there.
static func landed(peer: int, vname: String, strip: String) -> void:
	if not ItemsExt.ON:
		return
	for j: Dictionary in jobs:
		if not bool(j.taken) or String(j.to) != strip:
			continue
		var ids: Array = []
		var have := 0
		for id: Variant in (ItemsExt.by_veh.get(vname, {}) as Dictionary):
			var r: Array = ItemsExt.rows.get(id, [])
			if r.size() > ItemsExt.I_DATA and String(r[ItemsExt.I_KIND]) == KIND and int(r[ItemsExt.I_DATA]) == int(j.id):
				ids.append(id)
				have += int(r[ItemsExt.I_QTY])
		if have < int(j.n):
			if have > 0:
				Game._toast_to(peer, "Freight: %d of %d crates aboard - fetch the rest." % [have, int(j.n)])
			continue
		for id2: Variant in ids:
			ItemsExt.remove(int(id2))
		Game.wallet += int(j.pay)
		Game._mark("econ")
		done += 1
		jobs.erase(j)
		Game.ext_sync("planes")
		Game._announce("%s delivered %d freight crates to %s: +%s" % [Net.player_name(peer), int(j.n), String(STRIPS[strip]), Defs.money(int(j.pay))])
		return


static func state() -> Array:
	return jobs


static func apply(a: Variant, d: Variant) -> void:
	jobs = []
	done = int(d) if (d is int or d is float) else 0
	if not (a is Array):
		return
	for j: Variant in (a as Array).slice(0, 4):
		if not (j is Dictionary):
			continue
		var r := j as Dictionary
		if not (r.get("from") is String and r.get("to") is String and STRIPS.has(r.from) and STRIPS.has(r.to)):
			continue
		jobs.append({"id": int(r.get("id", 0)), "day": int(r.get("day", 0)), "from": String(r.from), "to": String(r.to),
			"n": clampi(int(r.get("n", 2)), 1, 8), "pay": clampi(int(r.get("pay", 0)), 0, 100000), "taken": bool(r.get("taken", false))})
