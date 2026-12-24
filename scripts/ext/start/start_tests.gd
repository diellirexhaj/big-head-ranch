class_name StartTests
extends RefCounted
## Start seat: rule checks for the unit tests (tests/test_runner.gd -> StartExt.selftest()). Plays the start
## on the host's rules with test positions (BuildExt._test_pos) and puts everything back afterwards.

static var _f: Array = []
## Two made-up players (no node in the world: the PC's own player and its hands stay as they are).
const A := 9001
const B := 9002


static func _ok(ok: bool, what: String) -> void:
	if not ok:
		_f.append("start: " + what)


static func _at(peer: int, pos: Vector3) -> void:
	BuildExt._test_pos[peer] = pos


static func run() -> Array:
	_f = []
	var keep := {"wallet": Game.wallet, "loan": Game.loan, "minutes": Game.minutes, "inv": Game.inventory.duplicate(true),
		"plots": Game.plots.duplicate(true), "animals": Game.animals.duplicate(true), "na": Game.next_animal_id,
		"veh": Game.vehicles.duplicate(true), "nv": Game.next_vehicle_id, "carry": Game.carry.duplicate(true), "xp": Game.xp,
		"items": ItemsExt.state(), "start": StartExt.state(), "new": StartExt.rundown_new, "tp": BuildExt._test_pos.duplicate(),
		"troughs": Game.troughs.duplicate(), "water": FarmHouses.water.duplicate(), "day": Game.day}
	StartExt._quiet = true
	StartExt._flags_read = true
	_play()
	StartExt._quiet = false
	StartExt.apply_state(keep.start)
	StartExt.rundown_new = keep.new
	Game.wallet = keep.wallet
	Game.loan = keep.loan
	Game.minutes = keep.minutes
	Game.inventory = keep.inv
	Game.plots = keep.plots
	Game.troughs = keep.troughs
	Game.day = keep.day
	FarmHouses.water = keep.water
	Game._mark("plot", 0)   # (the checks tilled plot 0: draw it as it is again)
	Game._mark("econ")
	Game.animals = keep.animals
	Game.next_animal_id = keep.na
	Game.vehicles = keep.veh
	Game.next_vehicle_id = keep.nv
	Game.carry = keep.carry
	Game.xp = keep.xp
	ItemsExt.apply_state(keep.items)
	BuildExt._test_pos = keep.tp
	if StartExt.world != null and is_instance_valid(StartExt.world):
		(StartExt.world as StartWorld).refresh()   # (the checks' repairs were drawn: draw the ranch as it really is)
	return _f


static func _play() -> void:
	# the switch off: a new ranch is today's ranch
	StartExt.apply_state({})
	StartExt.rundown_new = false
	StartExt.new_ranch(false)
	_ok(not StartExt.on, "with the switch off a new ranch must not begin run-down")
	# the switch on: Grandpa's ranch
	ItemsExt.apply_state({})
	Game.carry = {}
	StartExt.rundown_new = true
	StartExt.new_ranch(true)
	_ok(not StartExt.on, "the sandbox never begins run-down")
	StartExt.new_ranch(false)
	_ok(StartExt.on, "the switch on: a new ranch begins run-down")
	_ok(Game.wallet == Defs.FULL_START_WALLET and Game.loan == Defs.FULL_START_DEBT, "a new ranch starts with $250 and a $10,000 debt (got %d / %d)" % [Game.wallet, Game.loan])
	_ok(absf(Game.minutes - Defs.FULL_START_HOUR * 60.0) < 0.1, "a new ranch starts at 07:00")
	_ok(Game.inventory.is_empty(), "nothing in the storage at the start")
	var cars := 0
	for v: Dictionary in Game.vehicles:
		if String(v.name) == StartExt.truck:
			_ok(absf(float(v.fuel) - StartDefs.PICKUP_FUEL) < 0.01, "Grandpa's pickup has a quarter tank")
		if String(v.type) in ["bramble", "bramble_old", "puddle", "comet", "gizmo", "tumbleweed", "frosty", "jamboree"]:
			cars += 1
	_ok(cars == 1 and StartExt.truck != "", "one car on the ranch: Grandpa's pickup (%d cars)" % cars)
	# Grandpa's cabin is furnished: his bed and two single beds (the cozy seat's f_bed), table, chairs, rug, lamp
	_ok(StartExt.cabin_beds() == 3, "three beds in Grandpa's cabin from the first minute (%d)" % StartExt.cabin_beds())
	var spots: Array = [StartExt.point("cabin", StartDefs.CABIN.cabin_bed)]
	for id: int in (ItemsExt.by_kind.get("f_bed", {}) as Dictionary):
		var r: Array = ItemsExt.rows[id]
		spots.append(Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z])))
	var apart := spots.size() == 3
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			if (spots[i] as Vector3).distance_to(spots[j]) < 1.2:
				apart = false
	_ok(apart, "the three beds stand apart: three players sleep at once")
	for k: String in ["f_table", "f_chair", "f_rug", "f_floor_lamp"]:
		_ok(ItemsExt.count_near(StartExt.xform("cabin").origin, k, 4.5) >= 1, "Grandpa's cabin has a %s" % k.trim_prefix("f_"))
	# Grandpa's coop: the farm's only house, dry at the start, its troughs and nest where the model has them
	_ok(FarmHouses.ids() == ["chicken"] and not FarmHouses.fed("chicken", Game.abs_hours()) and not FarmHouses.watered("chicken", Game.abs_hours()), "the coop is the only house and starts with dry troughs")
	_ok(FarmHouses.feed_pos("chicken").distance_to(StartExt.point("coop", StartDefs.COOP.feed_trough)) < 0.01 and FarmHouses.yard("chicken").has_point(Vector2(StartExt.xform("coop").origin.x, StartExt.xform("coop").origin.z + 0.0)) or FarmHouses.yard("chicken").has_area(), "the coop's feed trough and run are the model's")
	# a hen let out in the fed and watered coop lays her egg, even when the clock jumps far past it (a slept night)
	var hen: Dictionary = Game._add_animal("chicken")
	hen["at"] = "house"
	hen["house"] = "chicken"
	var t0 := Game.abs_hours()
	FarmHouses.add_fill("chicken", true, t0)
	FarmHouses.add_fill("chicken", false, t0)
	hen["next"] = t0 + 1.0
	Game.day += 2
	Game._host_tick(0.01)
	_ok(is_same(hen.get("ready"), true) and FarmCare.nest_count("chicken") >= 1, "an egg due while the coop was fed is in the nest box after a two-day jump of the clock")
	Game.day -= 2
	var rb := StartExt.point("barn", StartDefs.BARN.rubble_planks)
	_ok(ItemsExt.count_near(rb, "wood", 4.0) == StartDefs.RUBBLE_PLANKS, "the barn rubble holds 20 old planks (%d)" % ItemsExt.count_near(rb, "wood", 4.0))
	_ok(ItemsExt.count_near(rb, "stone", 5.0) == StartDefs.RUBBLE_STONE, "the barn rubble holds 8 stone")
	_ok(ItemsExt.count_near(StartExt.xform("woodpile").origin, "log", 6.0) == StartDefs.WOODPILE_LOGS, "the woodpile holds 6 logs")
	_ok(ItemsExt.count_near(StartExt.xform("shed").origin, "jerry_can", 4.0) == 1 and ItemsExt.count_near(StartExt.xform("shed").origin, "feed", 4.0) == 1, "the shed has a fuel can and a sack of feed")
	# the coffee tin: once, only from close by
	_at(A, StartExt.tin_pos() + Vector3(30, 0, 0))
	Game._handle(A, "start_take", [0])
	_ok(Game.wallet == Defs.FULL_START_WALLET, "the coffee tin cannot be taken from 30 m away")
	_at(A, StartExt.tin_pos())
	Game._handle(A, "start_take", [0])
	Game._handle(A, "start_take", [0])
	_ok(Game.wallet == Defs.FULL_START_WALLET + Defs.FULL_COFFEE_TIN, "the coffee tin gives $350 once (wallet %d)" % Game.wallet)
	# the toolbox: buckets and bedrolls beside it
	var tb := StartExt.point("cabin", StartDefs.CABIN.toolbox)
	_at(A, tb)
	Game._handle(A, "start_take", [1])
	var stove := StartExt.point("cabin", StartDefs.CABIN.cabin_stove)
	_ok(StartExt.took.has("toolbox") and ItemsExt.count_near(stove, "bucket", 2.6) == 2 and ItemsExt.count_near(tb, "bedroll", 5.0) == 4, "the toolbox leaves 2 buckets by the stove and 4 bedrolls")
	# no bucket within 1.5 m of a bedroll or a bed (E at a bedroll must read "Sleep on the bedroll")
	var near_bucket := false
	for bid: int in (ItemsExt.by_kind.get("bucket", {}) as Dictionary):
		var br: Array = ItemsExt.rows[bid]
		var bp := Vector3(float(br[ItemsExt.I_X]), float(br[ItemsExt.I_Y]), float(br[ItemsExt.I_Z]))
		for k: String in ["bedroll", "f_bed"]:
			for oid: int in (ItemsExt.by_kind.get(k, {}) as Dictionary):
				var orow: Array = ItemsExt.rows[oid]
				if Vector2(bp.x - float(orow[ItemsExt.I_X]), bp.z - float(orow[ItemsExt.I_Z])).length() < 1.5:
					near_bucket = true
		if Vector2(bp.x - StartExt.point("cabin", StartDefs.CABIN.cabin_bed).x, bp.z - StartExt.point("cabin", StartDefs.CABIN.cabin_bed).z).length() < 1.5:
			near_bucket = true
	_ok(not near_bucket, "the buckets stand at least 1.5 m from every bedroll and bed")
	# the roof: 6 planks carried in two loads of three by two players, 12 blows; the bed only after
	_ok(StartExt.cabin_bed_ok(), "Grandpa's bed works from the first minute (three beds from the start)")
	var roof := StartDefs.index_of("cabin_roof")
	var rp := StartExt.repair_pos("cabin_roof")
	_at(A, rp)
	_at(B, rp + Vector3(1, 0, 0))
	Game._handle(A, "start_hit", [roof])
	_ok(int(StartExt.work.get("cabin_roof", 0)) == 0, "no hammering before any plank is there")
	ItemsExt.give(A, "wood", 3)
	Game._handle(A, "start_bring", [roof])
	_ok(StartExt.missing("cabin_roof") == [3, 0] and ItemsExt.held(A).is_empty(), "three planks from the hands go to the roof")
	for i in 10:
		Game._handle(A if i % 2 == 0 else B, "start_hit", [roof])
	_ok(int(StartExt.work.get("cabin_roof", 0)) == 6, "half the planks allow half the blows (%d)" % int(StartExt.work.get("cabin_roof", 0)))
	ItemsExt.give(B, "wood", 3)
	Game._handle(B, "start_bring", [roof])
	for i in 6:
		Game._handle(A if i % 2 == 0 else B, "start_hit", [roof])
	_ok(StartExt.is_done("cabin_roof") and StartExt.cabin_bed_ok(), "two players finished the roof with 12 blows")
	# the door: from a pile lying within 30 m; far away does nothing
	var dp := StartExt.repair_pos("cabin_door")
	ItemsExt.spawn("wood", 3, dp + Vector3(4, 0, 4))
	var door := StartDefs.index_of("cabin_door")
	_at(A, dp + Vector3(40, 0, 0))
	Game._handle(A, "start_bring", [door])
	_ok(StartExt.missing("cabin_door") == [2, 0], "a repair cannot be supplied from 40 m away")
	_at(A, dp)
	Game._handle(A, "start_bring", [door])
	_ok(StartExt.missing("cabin_door") == [0, 0] and ItemsExt.count_near(dp + Vector3(4, 0, 4), "wood", 2.0) == 1, "the door takes 2 planks from the pile beside it")
	for i in 4:
		Game._handle(A, "start_hit", [door])
	_ok(StartExt.is_done("cabin_door"), "the door is hung after 4 blows")
	# the stove: a log from the woodpile
	_at(A, StartExt.point("cabin", StartDefs.CABIN.cabin_stove))
	Game._handle(A, "start_stove", [])
	_ok(not StartExt.stove, "the stove does not light with empty hands")
	ItemsExt.give(A, "log", 1)
	Game._handle(A, "start_stove", [])
	_ok(StartExt.stove and ItemsExt.held(A).is_empty(), "a log lights the stove")
	# the saw bench: 1 log -> 4 planks
	var sx := StartExt.xform("saw")
	var out := sx * StartDefs.SAW.plank_out
	var before := ItemsExt.count_near(out, "wood", 2.5)
	_at(A, sx.origin)
	_at(B, sx.origin + Vector3(0.5, 0, 0))
	ItemsExt.give(A, "log", 1)
	Game._handle(A, "start_saw", [])
	_ok(StartExt.saw_log, "the log goes on the saw bench")
	for i in StartDefs.SAW_STROKES:
		Game._handle(A if i % 2 == 0 else B, "start_saw", [])
	_ok(not StartExt.saw_log and ItemsExt.count_near(out, "wood", 2.5) == before + StartDefs.PLANKS_PER_LOG, "one log makes four planks beside the bench (%d)" % (ItemsExt.count_near(out, "wood", 2.5) - before))
	# fuel: the can into the pickup
	var car: Dictionary = {}
	for v: Dictionary in Game.vehicles:
		if String(v.name) == StartExt.truck:
			car = v
	if not car.is_empty():
		_at(A, Vector3(float(car.x), float(car.y), float(car.z)) + Vector3(2, 0, 0))
		ItemsExt.give(A, "jerry_can", 1)
		Game._handle(A, "start_fuel", [StartExt.truck])
		_ok(absf(float(car.fuel) - (StartDefs.PICKUP_FUEL + StartDefs.CAN_FUEL)) < 0.01 and ItemsExt.held(A).is_empty(), "the fuel can fills the pickup to three quarters")
	# before the barn chapter the frame never takes the rubble's planks by itself
	var ch_keep := StoryState.ch
	StoryState.ch = 0
	Game._handle(A, "start_bring", [StartDefs.index_of("barn_frame")])
	_ok(StartExt.missing("barn_frame") == [12, 6], "before the barn chapter the barn frame leaves the rubble's planks alone")
	# the barn in three stages; the roof needs its fittings money (its chapter is open: piles near it count)
	StoryState.ch = 3
	var walls := StartDefs.index_of("barn_walls")
	var bp := StartExt.repair_pos("barn_frame")
	_at(A, bp)
	ItemsExt.give(A, "wood", 3)
	Game._handle(A, "start_bring", [walls])
	_ok(StartExt.missing("barn_walls") == [12, 0], "the barn walls wait for the frame")
	Game.carry.erase(A)
	for id: String in ["barn_frame", "barn_walls", "barn_roof"]:
		var d := StartDefs.repair(id)
		ItemsExt.spawn("wood", int(d.wood), bp + Vector3(3, 0, 3))
		if int(d.stone) > 0:
			ItemsExt.spawn("stone", int(d.stone), bp + Vector3(-3, 0, 3))
		Game._handle(A, "start_bring", [StartDefs.index_of(id)])
		var w0 := Game.wallet
		if int(d.get("fee", 0)) > 0:
			Game._handle(A, "start_bring", [StartDefs.index_of(id)])
			_ok(Game.wallet == w0 - int(d.fee), "the barn roof takes %s of fittings" % Defs.money(int(d.fee)))
		for i in int(d.work):
			Game._handle(A, "start_hit", [StartDefs.index_of(id)])
		_ok(StartExt.is_done(id), "the %s is done" % String(d.name))
	StoryState.ch = ch_keep
	# the well winch (the story's chapter 8): 2 planks and 2 stone, 6 blows
	var wp := StartExt.repair_pos("well_winch")
	_at(A, wp)
	Game.carry.erase(A)
	ItemsExt.spawn("wood", 2, wp + Vector3(2, 0, 2))
	ItemsExt.spawn("stone", 2, wp + Vector3(-2, 0, 2))
	Game._handle(A, "start_bring", [StartDefs.index_of("well_winch")])
	for i in 6:
		Game._handle(A, "start_hit", [StartDefs.index_of("well_winch")])
	_ok(StartExt.is_done("well_winch"), "the well winch is mended with 2 planks, 2 stone and 6 blows")
	# the overgrown field: three spade presses, then it can be tilled
	var pp := RanchSpots.plot(0)
	_at(A, pp)
	_at(B, pp + Vector3(0.5, 0, 0))
	Game._handle(A, "till", [0])
	_ok(StartExt.overgrown(0) and not bool(Game.plots[0].t), "an overgrown plot cannot be tilled")
	Game._handle(A, "start_clear", [0])
	Game._handle(B, "start_clear", [0])
	_ok(StartExt.overgrown(0), "two presses do not clear a plot yet")
	Game._handle(A, "start_clear", [0])
	Game._handle(A, "till", [0])
	_ok(not StartExt.overgrown(0) and bool(Game.plots[0].t), "three presses by two players clear the plot; then it tills")
	_ok(StartExt.overgrown(1), "the next plot is still overgrown")
	# state round trip
	var st := StartExt.state()
	StartExt.apply_state(JSON.parse_string(JSON.stringify(st)))
	_ok(JSON.stringify(StartExt.state()) == JSON.stringify(st), "the start's state survives a save and load")
	StartExt.apply_state({"on": true, "done": ["bogus", 3], "w": ["x"], "m": [[1e9, -5]], "took": ["money"], "saw": [1, 999], "truck": 5})
	_ok(StartExt.on and StartExt.done.is_empty() and StartExt.took.is_empty() and StartExt.saw_n < StartDefs.SAW_STROKES and int((StartExt.mats.get("cabin_roof", [0, 0]) as Array)[0]) <= 6, "a bad state is cleaned")
