class_name StartExt
extends RefCounted
## Feature seat "start": the run-down ranch a new game begins on (docs/full/GAME_DESIGN.md, sections 4 and 7).
## You arrive in Grandpa's rusty pickup with $250 and a $10,000 debt: the cabin has two holes in its roof and no
## door, the barn is a heap of beams, the coop fence has three gaps, the mailbox lies in the snow. Grandpa's
## coffee tin ($350) waits on the cabin shelf, his toolbox by the stove. The barn rubble holds old planks and
## stone, the woodpile six logs, the shed half a sack of feed and a fuel can. You repair with the build seat's
## loop (bring the material with E, then hammer with E), saw logs into planks on Grandpa's saw bench, light the
## stove, and sleep in the cabin once the roof is patched (until then: a bedroll from the toolbox).
## Files: start/start_defs.gd (tables), start/start_world.gd (the node in the world: models, prompts, effects),
## start/start_shots.gd (picture tour, two-player check), start/start_tests.gd (rule checks).
##
## THE SWITCH: a new ranch begins run-down when `rundown_new` is true (default DEFAULT_RUNDOWN; command line
## `-- --rundown` or `-- --oldstart`). A ranch remembers how it began (`on`, saved), so a save of either kind loads
## as it was made.
##
## THE HOST DECIDES. Requests (Game.request): start_take [0 tin | 1 toolbox], start_bring [repair], start_hit
## [repair], start_stove [], start_saw [], start_fuel [vehicle name]. The whole state is small and travels with
## Game.ext_sync("start") to every PC; StartWorld redraws from it. Story events: StoryExt.note() for every step.

## false = the game behaves exactly as if this feature did not exist.
const ON := true
const STATE_V := 1
## What "start a new ranch" gives when nothing on the command line says otherwise.
const DEFAULT_RUNDOWN := true   # flipped with the two-player flow test of the run-down start (scripts/flow_test.gd)

static var rundown_new := DEFAULT_RUNDOWN   # host: what the next NEW ranch begins as
static var on := false          # this ranch began run-down (saved, sent to friends)
static var done: Dictionary = {}     # repair id -> true
static var mats: Dictionary = {}     # repair id -> [wood, stone] brought so far
static var work: Dictionary = {}     # repair id -> hammer blows so far
static var paid: Dictionary = {}     # repair id -> true (the barn roof's fittings)
static var took: Dictionary = {}     # "coffee_tin" / "toolbox" -> true
static var stove := false            # the cabin stove burns
static var saw_log := false          # a log lies on the saw bench
static var saw_n := 0                # strokes on that log so far
static var truck := ""               # Grandpa's pickup (vehicle name)
static var cleared := 0              # bit i: field plot i is clear of bramble
static var clear_n: Dictionary = {}  # field plot -> spade presses so far
static var world: Node = null        # the StartWorld on screen (or null)
static var _hit_t: Dictionary = {}   # host: peer -> msec of the last blow that counted
static var _saw_t: Dictionary = {}   # host: peer -> msec of the last saw stroke that counted
static var _quiet := false           # rule checks: no toasts
static var _flags_read := false


static func _read_flags() -> void:
	if _flags_read:
		return
	_flags_read = true
	var args := OS.get_cmdline_user_args()
	if args.has("--rundown"):
		rundown_new = true
	elif args.has("--oldstart"):
		rundown_new = false


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)
static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	_read_flags()
	var w := StartWorld.new()
	w.name = "StartWorld"
	root.add_child(w)


## The bedroll (four in Grandpa's toolbox): a hand item that is a bed wherever it lies (E: sleep on it).
static var _kinds_done := false


static func ensure_kinds() -> void:
	if _kinds_done or not ItemsExt.ON:
		return
	_kinds_done = true
	var row := {"name": "Bedroll", "plural": "bedrolls", "size": "hand", "hand": 2, "pile": 1, "slot": 4,
		"model": StartDefs.ART + "bedroll.glb", "unit": Vector3(0.68, 0.31, 0.31)}
	# static methods, not lambdas: the items seat's kind table outlives the scripts at exit (a lambda there crashed
	# the game on quit)
	row["prompt"] = StartExt._bedroll_prompt
	row["use"] = StartExt._bedroll_use
	ItemsExt.register_kind("bedroll", row)


static func _bedroll_prompt(p: Player, _r: Array) -> String:
	return "E: Sleep on the bedroll" if p != null and p.carrying == "" else ""


static func _bedroll_use(p: Player, r: Array) -> void:
	sleep_at(p, Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z])), float(r[ItemsExt.I_YAW]))


## This player lies down at `spot` (the life seat's walk over and lie down when it is there).
static func sleep_at(p: Player, spot: Vector3, yaw: float) -> void:
	if p == null:
		return
	var life := p.get_node_or_null("Life") as LifeMoves
	if life != null and life.go_to_bed_at(spot, yaw):
		return
	p.state = "sleep"
	p.velocity = Vector3.ZERO
	p.global_position = spot + Vector3(0, 0.2, 0)
	Game.request("sleep", [true])
	Events.toast.emit("Zzz... (move to get up). Everyone must be in bed to skip the night.")


static func _say(peer: int, text: String) -> void:
	if not _quiet:
		Game._toast_to(peer, text)


static func _note(kind: String, tag: String = "", n: int = 1, peer: int = 0) -> void:
	if not _quiet:
		StoryExt.note(kind, tag, n, peer)


# ------------------------------------------------------------------ where things are (every PC gets the same answer)
## The cabin, barn, coop, mailbox and saw bench stand where today's ranch has its house, barn, chicken pen,
## mailbox and shed (RanchSpots / Spots): the models' fronts face the yard.
static func xform(what: String) -> Transform3D:
	var p := Vector3.ZERO
	var yaw := 0.0
	match what:
		"cabin":
			p = MapBuilder.HOUSE_POS
			yaw = PI * 0.5           # porch and door to the east, towards the yard
		"barn":
			p = MapBuilder.BARN_POS
			yaw = PI * 0.5
		"coop":
			var cr: Rect2 = RanchSpots.PENS["chicken"]
			p = Vector3(cr.get_center().x, 0.0, cr.get_center().y)
			yaw = PI                 # the run's gate to the north, towards the yard
		"mailbox":
			p = Vector3(RanchSpots.ARCH_X - 2.0, 0.0, RanchSpots.GATE.z + RanchSpots.ENTRANCE_HALF + 0.6)   # beside the drive inside the gate
			yaw = PI * 0.5           # opens towards the road
		"saw":
			p = RanchSpots.SHED + Vector3(-4.2, 0.0, 2.6)   # in front of the tool shed's door
			yaw = PI * 0.5
		"woodpile":
			p = RanchSpots.WOODPILE
		"gate":
			p = Vector3(RanchSpots.ARCH_X, 0.0, RanchSpots.GATE.z)
			yaw = PI * 0.5           # the sign faces the road
		"shed":
			p = RanchSpots.SHED + Vector3(-2.6, 0.0, -1.2)
		"well":
			p = RanchSpots.WELL
	p.y = ground(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, yaw), p)


## The height of what you stand on: the new map's surface (gravel, pads, roads), else today's ground.
static func ground(x: float, z: float) -> float:
	return MapPlan.surface_height(x, z) if MapPlan.on() else MapBuilder.height(x, z)


## A point inside a model (StartDefs.CABIN / BARN / COOP / SAW) in the world.
static func point(what: String, local: Vector3) -> Vector3:
	return xform(what) * local


## Where a repair is worked on (bring and hammer from here).
static func repair_pos(id: String) -> Vector3:
	match id:
		"cabin_roof":
			return point("cabin", StartDefs.ROOF_LADDER)
		"cabin_door":
			return point("cabin", StartDefs.CABIN.cabin_door)
		"coop_gap_1", "coop_gap_2", "coop_gap_3":
			return point("coop", StartDefs.COOP[id])
		"mailbox":
			return xform("mailbox").origin
		"gate":
			return xform("gate") * Vector3(2.4, 0.0, -1.2)    # at the foot of the leaning post, yard side
		"barn_frame", "barn_walls", "barn_roof":
			return point("barn", StartDefs.BARN.barn_site)
		"well_winch":
			return point("well", Vector3(1.6, 0.0, 0.0))     # beside the winch, off the side where water is drawn
	return Vector3.ZERO


static func repair_reach(id: String) -> float:
	if id == "cabin_roof":
		return StartDefs.REACH + 0.8
	return StartDefs.REACH_BIG if id == "gate" else StartDefs.REACH


## The barn is the story's chapter 3 ("The Barn Stands Again"): before that its repairs answer only to
## somebody who carries planks or stone right at the frame, and never take the rubble's planks on their own
## (a new player sent for roof planks must not feed the barn).
static func barn_open() -> bool:
	return not StoryExt.ON or StoryState.ch >= 3


# ------------------------------------------------------------------ what other code asks
static func is_done(id: String) -> bool:
	return done.has(id)


## The repair can be worked on now (its stage before is done, it is not finished).
static func open_repair(id: String) -> bool:
	var d := StartDefs.repair(id)
	if d.is_empty() or done.has(id) or not on:
		return false
	return String(d.get("after", "")) == "" or done.has(String(d.after))


## Wood and stone still missing at a repair: [wood, stone].
static func missing(id: String) -> Array:
	var d := StartDefs.repair(id)
	var m: Array = mats.get(id, [0, 0])
	return [maxi(0, int(d.get("wood", 0)) - int(m[0])), maxi(0, int(d.get("stone", 0)) - int(m[1]))]


## How far the hammering may go with the material that is there (the build seat's rule).
static func work_allowed(id: String) -> int:
	var d := StartDefs.repair(id)
	var need := int(d.wood) + int(d.stone)
	if need <= 0:
		return int(d.work)
	var m: Array = mats.get(id, [0, 0])
	var have := mini(int(m[0]), int(d.wood)) + mini(int(m[1]), int(d.stone))
	return int(d.work) * have / need


## Grandpa's hammer, axe and knife belong to the ranch (for the radial wheel): true once the toolbox is open,
## and always on a ranch of today's start.
static func has_tools() -> bool:
	return not on or took.has("toolbox")


## Grandpa's bed can be slept in (from the first minute: the owner wants three beds from the start; the leaking
## roof is only a line on the prompt and the story's reason to patch it).
static func cabin_bed_ok() -> bool:
	return true


## A plot of the first field block still under bramble (it cannot be tilled yet).
static func overgrown(i: int) -> bool:
	return on and i >= 0 and i < StartDefs.BRAMBLE_PLOTS and (cleared & (1 << i)) == 0


static func clear_prompt(i: int) -> String:
	return "E: Clear the bramble with the spade (%d/%d)" % [int(clear_n.get(i, 0)), StartDefs.CLEAR_PRESSES]


# ------------------------------------------------------------------ a new ranch (host, end of Game.new_world)
static func new_ranch(sandbox: bool) -> void:
	_read_flags()
	if not ON or sandbox or not rundown_new:
		return
	ensure_kinds()
	on = true
	cleared = 0
	clear_n = {}
	Game.wallet = Defs.FULL_START_WALLET
	Game.loan = Defs.FULL_START_DEBT
	Game.minutes = Defs.FULL_START_HOUR * 60.0
	Game.inventory = {}
	for i in Game.plots.size():
		if i < StartDefs.BRAMBLE_PLOTS:
			Game.plots[i] = {"t": false, "c": "", "s": 0, "g": 0.0, "w": false}
	Game.animals.clear()
	Game.next_animal_id = 1
	# Grandpa's coop stands empty all winter: feed and water troughs are dry (the shed's sack and the well fill them)
	Game.troughs["chicken"] = 0.0
	FarmHouses.water["chicken"] = 0.0
	# the ranch's cars of today's start make way for Grandpa's old pickup: exactly ONE "bramble" stays (the first:
	# the hauling seat makes it his rusty pickup); sleds and the far snowmobiles stay
	var keep: Array = []
	var car: Dictionary = {}
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "bramble" and car.is_empty():
			car = v
			keep.append(v)
		elif not (String(v.type) in ["bramble", "puddle", "comet", "gizmo", "tumbleweed", "frosty", "jamboree"]):
			keep.append(v)
	if car.is_empty():
		var ps: Array = RanchSpots.parking(0)
		car = Game._add_vehicle("bramble", StartDefs.PICKUP_COLOR, ps[0], ps[1])
		keep.append(car)
	Game.vehicles = keep
	car["color"] = StartDefs.PICKUP_COLOR
	car["fuel"] = StartDefs.PICKUP_FUEL
	truck = String(car.name)
	# what lies about: the old planks and stone in the barn rubble, logs at the woodpile, feed and fuel in the shed
	var rb := point("barn", StartDefs.BARN.rubble_planks)
	ItemsExt.spawn("wood", StartDefs.RUBBLE_PLANKS, rb, PI * 0.5)
	ItemsExt.spawn("stone", StartDefs.RUBBLE_STONE, rb + xform("barn").basis * Vector3(-1.8, 0.0, 0.4))
	ItemsExt.spawn("log", StartDefs.WOODPILE_LOGS, woodpile_pos(), PI * 0.5)
	furnish()
	var sh := xform("shed").origin
	ItemsExt.spawn("feed", StartDefs.SHED_FEED, sh)
	ItemsExt.spawn("jerry_can", 1, sh + Vector3(0.0, 0.0, 1.2))
	# Grandpa's two hens peck about near the old coop (the farm seat catches and keeps them)
	_loose_hen("Pepper", point("coop", Vector3(-4.5, 0.0, 6.0)))
	_loose_hen("Biscuit", point("coop", Vector3(4.5, 0.0, 7.0)))
	print("[start] a run-down ranch begins: $%d, debt $%d, pickup %s with %d%% fuel" % [Game.wallet / 100, Game.loan / 100, truck, int(StartDefs.PICKUP_FUEL * 100.0)])


## Grandpa's coop is the farm's house "chicken" on a run-down ranch: its troughs, nest box and gate are the
## model's (FarmHouses asks here), so the prompts stand where the troughs are drawn. Vector3.INF = not ours.
static func coop_spot(key: String) -> Vector3:
	match key:
		"feed":
			return point("coop", StartDefs.COOP.feed_trough)
		"water":
			return point("coop", StartDefs.COOP.water_trough)
		"nest":
			return point("coop", StartDefs.COOP.coop_eggs)
		"gate":
			return point("coop", StartDefs.COOP.coop_gate)
		"sign":
			return point("coop", Vector3(-1.2, 0.0, 3.5))
	return Vector3.INF


## The run of Grandpa's coop in the world (axis-aligned: the coop turns in quarter turns).
static func coop_yard() -> Rect2:
	var r := StartDefs.COOP_RUN
	var a := point("coop", Vector3(r.position.x, 0.0, r.position.y))
	var b := point("coop", Vector3(r.end.x, 0.0, r.end.y))
	return Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(a.x - b.x), absf(a.z - b.z))


## Host: Grandpa's cabin furnished (StartDefs.FURNISH): each piece laid exactly where it belongs on the cabin
## floor (not nudged aside like a dropped thing: the table stands on the rug, the chairs at the table).
static func furnish() -> void:
	if not ItemsExt.ON or not ItemsExt._is_host():
		return
	CozyFurn.register()
	var cx := xform("cabin")
	var yaw0 := cx.basis.get_euler().y
	var ids: Array = []
	for f: Array in StartDefs.FURNISH:
		var kind := String(f[0])
		if not ItemsDefs.known(kind):
			continue
		var at: Vector3 = cx * ((f[1] as Vector3) + Vector3(0, StartDefs.CABIN_FLOOR, 0))
		ids.append_array(ItemsExt._lay_down(kind, 1, at, wrapf(yaw0 + float(f[2]), -PI, PI), int(f[3]), false, false))
	ItemsExt._send(ids)


## Beds in Grandpa's cabin a player can sleep in (Grandpa's own and the furniture beds standing inside): count.
static func cabin_beds() -> int:
	var cx := xform("cabin")
	var n := 1
	for id: int in (ItemsExt.by_kind.get("f_bed", {}) as Dictionary):
		var r: Array = ItemsExt.rows[id]
		var loc := cx.affine_inverse() * Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		if String(r[ItemsExt.I_WHERE]) == "" and absf(loc.x) < 3.6 and absf(loc.z) < 2.8:
			n += 1
	return n


## The farm seat's FarmExt.add_loose (package 4): called only when that function is there.
static func _loose_hen(nm: String, pos: Vector3) -> void:
	var s := load("res://scripts/ext/farm_ext.gd") as GDScript
	if s == null:
		return
	for m: Dictionary in s.get_script_method_list():
		if String(m.name) == "add_loose":
			s.call("add_loose", "chicken", nm, pos)
			return


# ------------------------------------------------------------------ requests (host only)
static func handle(peer: int, action: String, args: Array) -> bool:
	if not on:
		return true
	match action:
		"start_take":
			_take(peer, Game._int_arg(args, 0, 0, 1))
		"start_bring":
			_bring(peer, StartDefs.id_at(Game._int_arg(args, 0, 0, StartDefs.ORDER.size() - 1)))
		"start_hit":
			_hit(peer, StartDefs.id_at(Game._int_arg(args, 0, 0, StartDefs.ORDER.size() - 1)))
		"start_stove":
			_stove(peer)
		"start_saw":
			_saw(peer)
		"start_fuel":
			_fuel(peer, Game._str_arg(args, 0))
		"start_clear":
			_clear(peer, Game._int_arg(args, 0, 0, StartDefs.BRAMBLE_PLOTS - 1))
	return true


## One spade press on an overgrown plot; CLEAR_PRESSES clear it (friends' presses add up).
static func _clear(peer: int, i: int) -> void:
	if not overgrown(i) or not BuildExt.in_reach(peer, RanchSpots.plot(i), 3.0):
		return
	var now := Time.get_ticks_msec()
	if not _quiet and now - int(_hit_t.get(peer, -100000)) < BuildExt.HIT_MIN_MSEC:
		return
	_hit_t[peer] = now
	var n := int(clear_n.get(i, 0)) + 1
	if n >= StartDefs.CLEAR_PRESSES:
		cleared |= 1 << i
		clear_n.erase(i)
		Game._add_xp(1)
		_say(peer, "Cleared. Till it now (E) and plant.")
	else:
		clear_n[i] = n
	Game.ext_sync("start")


static func _held(peer: int) -> Array:
	return ItemsExt.held(peer)


static func _take(peer: int, what: int) -> void:
	if what == 0:
		if took.has("coffee_tin") or not BuildExt.in_reach(peer, tin_pos(), StartDefs.REACH):
			return
		took["coffee_tin"] = true
		Game.wallet += Defs.FULL_COFFEE_TIN
		Game._mark("econ")
		_say(peer, "Grandpa's coffee tin: %s for the ranch wallet." % Defs.money(Defs.FULL_COFFEE_TIN))
		_note("took", "coffee_tin", 1, peer)
	elif what == 1:
		var at := point("cabin", StartDefs.CABIN.toolbox)
		if took.has("toolbox") or not BuildExt.in_reach(peer, at, StartDefs.REACH):
			return
		took["toolbox"] = true
		ensure_kinds()
		# the hammer, axe and knife belong to the ranch from now on; buckets and bedrolls are things to carry
		var cx := xform("cabin")
		for bk: Vector3 in StartDefs.BUCKET_SPOTS:
			ItemsExt.spawn("bucket", 1, cx * bk, cx.basis.get_euler().y)
		for bs: Vector3 in StartDefs.BEDROLL_SPOTS:
			ItemsExt.spawn("bedroll", 1, cx * bs, cx.basis.get_euler().y)
		_say(peer, "Grandpa's toolbox: a rusty hammer, an axe and a knife for the ranch. Two buckets stand by the stove, four bedrolls lie by the front wall.")
		_note("took", "toolbox", 1, peer)
	Game.ext_sync("start")


## Where the six logs of the woodpile lie (in front of the stacked firewood by the cabin).
static func woodpile_pos() -> Vector3:
	return xform("woodpile").origin + Vector3(0.0, 0.0, 2.2)


static func tin_pos() -> Vector3:
	return point("cabin", StartDefs.CABIN.cabin_shelf)


## E at a repair: the planks or stone in your hands first, then piles lying within 30 m (as the build seat
## does), then the fittings money for the barn roof.
static func _bring(peer: int, id: String) -> void:
	if not open_repair(id) or not BuildExt.in_reach(peer, repair_pos(id), repair_reach(id)):
		return
	var d := StartDefs.repair(id)
	var m: Array = (mats.get(id, [0, 0]) as Array).duplicate()
	var moved := 0
	var h := _held(peer)
	for k: int in 2:
		var kind := "wood" if k == 0 else "stone"
		var want := int(d.wood if k == 0 else d.stone) - int(m[k])
		if want <= 0:
			continue
		if not h.is_empty() and String(h[0]) == kind:
			var got := ItemsExt.take_held(peer)
			var n := mini(want, int(got[1]))
			if int(got[1]) > n:
				ItemsExt.give(peer, kind, int(got[1]) - n)
			m[k] = int(m[k]) + n
			moved += n
			want -= n
			h = _held(peer)
		if want > 0 and ItemsExt.ON and (not id.begins_with("barn") or barn_open()):
			var from_piles := ItemsExt.consume_near(repair_pos(id), kind, want, 30.0)
			m[k] = int(m[k]) + from_piles
			moved += from_piles
	var fee := int(d.get("fee", 0))
	if fee > 0 and not paid.has(id) and moved == 0 and missing(id) == [0, 0]:
		if Game.wallet < fee:
			_say(peer, "The %s needs %s of fittings (nails, hinges, tin) from the ranch wallet." % [String(d.name), Defs.money(fee)])
			return
		Game.wallet -= fee
		paid[id] = true
		Game._mark("econ")
		_say(peer, "%s of fittings for the %s." % [Defs.money(fee), String(d.name)])
		Game.ext_sync("start")
		return
	if moved <= 0:
		var miss := missing(id)
		_say(peer, "Bring %s to the %s: carry planks from the barn rubble or the saw bench (E picks them up)." % [_need_text(int(miss[0]), int(miss[1])), String(d.name)])
		return
	mats[id] = m
	_note("brought", String(d.tag), moved, peer)
	Game._mark("econ")
	Game.ext_sync("start")


static func _need_text(wood: int, stone: int) -> String:
	var parts: Array[String] = []
	if wood > 0:
		parts.append("%d %s" % [wood, "plank" if wood == 1 else "planks"])
	if stone > 0:
		parts.append("%d stone" % stone)
	return " and ".join(parts)


static func _hit(peer: int, id: String) -> void:
	if not open_repair(id) or not BuildExt.in_reach(peer, repair_pos(id), repair_reach(id)):
		return
	var now := Time.get_ticks_msec()
	if not _quiet and now - int(_hit_t.get(peer, -100000)) < BuildExt.HIT_MIN_MSEC:
		return
	var d := StartDefs.repair(id)
	var cap := work_allowed(id)
	if int(d.get("fee", 0)) > 0 and not paid.has(id):
		cap = mini(cap, int(d.work) - 1)
	var w := int(work.get(id, 0))
	if w >= cap:
		var miss := missing(id)
		if miss != [0, 0]:
			_say(peer, "Out of material here. Still needed: %s." % _need_text(int(miss[0]), int(miss[1])))
		else:
			_say(peer, "The %s needs %s of fittings first (E pays them from the ranch wallet)." % [String(d.name), Defs.money(int(d.get("fee", 0)))])
		return
	_hit_t[peer] = now
	w = mini(cap, w + BuildExt.hammer_power())
	work[id] = w
	if w >= int(d.work):
		done[id] = true
		work.erase(id)
		mats.erase(id)
		Game._add_xp(15)
		Game._mark("econ")
		if not _quiet:
			Game._announce(_done_text(id))
		_note("repair", String(d.tag), 1, peer)
	Game.ext_sync("start")


static func _done_text(id: String) -> String:
	match id:
		"cabin_roof":
			return "The cabin roof is patched: the bed inside is dry. Sleep there tonight."
		"cabin_door":
			return "The cabin door hangs again."
		"mailbox":
			return "The mailbox stands again: the post can find the ranch."
		"gate":
			return "The gate arch stands straight again."
		"barn_frame":
			return "The barn frame stands! Next: the walls (12 planks)."
		"barn_walls":
			return "The barn has walls again. Next: the roof (10 planks and %s of fittings)." % Defs.money(int(StartDefs.repair("barn_roof").get("fee", 0)))
		"barn_roof":
			return "The barn stands again: storage, four stalls and a butcher table."
	if id.begins_with("coop_gap"):
		var n := 0
		for g: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3"]:
			n += 1 if done.has(g) else 0
		return "Coop fence mended (%d of 3 gaps)." % n if n < 3 else "The coop fence is whole: hens stay in."
	return "Repaired."


## E at the cold stove with a log or firewood in the hands.
static func _stove(peer: int) -> void:
	if stove or not BuildExt.in_reach(peer, point("cabin", StartDefs.CABIN.cabin_stove), StartDefs.REACH):
		return
	var h := _held(peer)
	if h.is_empty() or not (String(h[0]) in ["log", "firewood"]):
		_say(peer, "Bring a log from the woodpile behind the cabin (E picks one up).")
		return
	var got := ItemsExt.take_held(peer)
	if int(got[1]) > 1:
		ItemsExt.give(peer, String(got[0]), int(got[1]) - 1)
	stove = true
	_say(peer, "The stove crackles. The cabin will be warm tonight.")
	_note("stove_lit", "", 1, peer)
	Game.ext_sync("start")


## One saw stroke at Grandpa's saw bench: a log in the hands goes on the bench first; SAW_STROKES strokes
## make PLANKS_PER_LOG planks that slide onto the pile beside it. Two sawyers add up.
static func _saw(peer: int) -> void:
	var t := xform("saw")
	if not BuildExt.in_reach(peer, t.origin, StartDefs.REACH):
		return
	if not saw_log:
		var h := _held(peer)
		if h.is_empty() or String(h[0]) != "log":
			_say(peer, "Bring a log: fell a tree in the woodlot, or take one from the woodpile.")
			return
		var got := ItemsExt.take_held(peer)
		if int(got[1]) > 1:
			ItemsExt.give(peer, "log", int(got[1]) - 1)
		saw_log = true
		saw_n = 0
		Game.ext_sync("start")
		return
	var now := Time.get_ticks_msec()
	if not _quiet and now - int(_saw_t.get(peer, -100000)) < StartDefs.SAW_STROKE_MSEC:
		return
	_saw_t[peer] = now
	saw_n += 1
	if saw_n >= StartDefs.SAW_STROKES:
		saw_log = false
		saw_n = 0
		ItemsExt.spawn("wood", StartDefs.PLANKS_PER_LOG, t * StartDefs.SAW.plank_out, t.basis.get_euler().y + PI * 0.5)
		_say(peer, "Four planks slide onto the pile.")
		_note("sawn", "", StartDefs.PLANKS_PER_LOG, peer)
	Game.ext_sync("start")


## E at the pickup with the fuel can in the hands: half a tank.
static func _fuel(peer: int, vname: String) -> void:
	var h := _held(peer)
	if h.is_empty() or String(h[0]) != "jerry_can":
		return
	for v: Dictionary in Game.vehicles:
		if String(v.name) != vname:
			continue
		if not BuildExt.in_reach(peer, Vector3(float(v.x), float(v.y), float(v.z)), 4.5):
			return
		ItemsExt.take_held(peer)
		v["fuel"] = clampf(float(v.get("fuel", 1.0)) + StartDefs.CAN_FUEL, 0.0, 1.0)
		if not _quiet:
			Game._set_fuel_all(vname, float(v.fuel))
		Game._mark("econ")
		_say(peer, "Glug, glug: the tank is %d%% full. Enough to reach town." % int(float(v.fuel) * 100.0))
		_note("fuel_added", "", 1, peer)
		return


# ------------------------------------------------------------------ whole state (late joiners, save file)
static func state() -> Dictionary:
	if not on:
		return {}
	var w: Array = []
	var m: Array = []
	for id: String in StartDefs.ORDER:
		var mm: Array = mats.get(id, [0, 0])
		w.append(int(work.get(id, 0)))
		m.append([int(mm[0]), int(mm[1])])
	return {"v": STATE_V, "on": true, "done": done.keys(), "w": w, "m": m, "paid": paid.keys(), "took": took.keys(),
		"stove": stove, "saw": [1 if saw_log else 0, saw_n], "truck": truck, "cl": cleared, "cn": _clear_list()}


static func _clear_list() -> Array:
	var out: Array = []
	for i: int in clear_n:
		out.append([i, int(clear_n[i])])
	return out


## Take a state from a save file or from the host. {} means a brand-new game (or a ranch of today's start).
static func apply_state(d: Dictionary) -> void:
	on = false
	done = {}
	mats = {}
	work = {}
	paid = {}
	took = {}
	stove = false
	saw_log = false
	saw_n = 0
	truck = ""
	cleared = 0
	clear_n = {}
	_hit_t = {}
	_saw_t = {}
	if d.is_empty() or not is_same(d.get("on"), true):
		return
	on = true
	if _is_num(d.get("cl")):
		cleared = int(d.get("cl")) & ((1 << StartDefs.BRAMBLE_PLOTS) - 1)
	var cv: Variant = d.get("cn")
	if cv is Array:
		for e: Variant in (cv as Array):
			if e is Array and (e as Array).size() == 2 and _is_num(e[0]) and _is_num(e[1]) and clear_n.size() < StartDefs.BRAMBLE_PLOTS:
				var pi := int(e[0])
				if pi >= 0 and pi < StartDefs.BRAMBLE_PLOTS and (cleared & (1 << pi)) == 0:
					clear_n[pi] = clampi(int(e[1]), 0, StartDefs.CLEAR_PRESSES - 1)
	for key: String in ["done", "paid", "took"]:
		var v: Variant = d.get(key)
		if not (v is Array):
			continue
		var into: Dictionary = done if key == "done" else (paid if key == "paid" else took)
		for x: Variant in (v as Array):
			if not (x is String):
				continue
			var s := String(x)
			if key == "took" and not (s in ["coffee_tin", "toolbox"]):
				continue
			if key != "took" and not StartDefs.REPAIRS.has(s):
				continue
			into[s] = true
	var wv: Variant = d.get("w")
	var mv: Variant = d.get("m")
	for i in StartDefs.ORDER.size():
		var id := StartDefs.ORDER[i]
		var def := StartDefs.repair(id)
		if wv is Array and i < (wv as Array).size() and _is_num((wv as Array)[i]):
			var n := clampi(int((wv as Array)[i]), 0, int(def.work))
			if n > 0 and not done.has(id):
				work[id] = n
		if mv is Array and i < (mv as Array).size() and (mv as Array)[i] is Array and ((mv as Array)[i] as Array).size() == 2:
			var pair: Array = (mv as Array)[i]
			if _is_num(pair[0]) and _is_num(pair[1]) and not done.has(id):
				var a := clampi(int(pair[0]), 0, int(def.wood))
				var b := clampi(int(pair[1]), 0, int(def.stone))
				if a + b > 0:
					mats[id] = [a, b]
	stove = is_same(d.get("stove"), true)
	var sv: Variant = d.get("saw")
	if sv is Array and (sv as Array).size() == 2 and _is_num(sv[0]) and _is_num(sv[1]):
		saw_log = int(sv[0]) == 1
		saw_n = clampi(int(sv[1]), 0, StartDefs.SAW_STROKES - 1) if saw_log else 0
	var tv: Variant = d.get("truck")
	if tv is String and String(tv).length() <= 16:
		truck = String(tv)


static func _is_num(v: Variant) -> bool:
	return v is int or v is float


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	return StartTests.run()


## `--shot ext_start...` (see start/start_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await StartShots.run(mode, main, player)
