extends Node
## Host-authoritative shared world state: wallet, inventory, clock, crops, animals, vehicles, seats, carry, missions.
## Clients only ever call `request(action, args)`; the host validates and broadcasts.

signal state_loaded()
signal plot_changed(idx: int)
signal animals_changed()
signal vehicles_changed()
signal seats_changed(vname: String)
signal carry_changed_for(peer: int, item: String)
signal cargo_changed(vname: String)
signal day_started(day: int)
signal buildings_changed()
signal festival_started()
signal fish_caught(fish: String)
signal stock_changed()
signal wanted_changed()
signal unpaid_changed()
signal backpack_changed(peer: int)
signal ext_changed(seat: String)

const SAVE_DIR := "user://saves"
const SAVE_VERSION := 2   # --- full version, step 0 --- 2: the full version (new valley, new beginning). A version 1 ranch (first playtest) is never loaded and never deleted: see set_aside_old_saves.
## What the menu says when the ranch on this PC was saved by the first playtest build. %s = the file it is kept as.
const OLD_SAVE_TEXT := "This ranch is from the first playtest. The full version has a new valley and a new beginning, so it starts a new ranch. Your old ranch is kept as %s."
const PLOT_COUNT := 36  # 0..23 field, 24..35 tree lot
const TREE_LOT_FIRST := 24
const NIGHT_START := 21.5
const NIGHT_END := 6.0
const PEN_NAMES := {"chicken": "coop", "cow": "pasture", "pig": "pig pen"}
const PET_BONUS_H := 1.0   # a petted animal's next egg / milk comes this many hours sooner
const PET_GROW_H := 1.0    # ...or it grows this many hours faster (once a day per animal)
const PEN_CAP := 12
const BABY_DAYS := 2.0        # game days a newborn needs to grow up (species row "baby_days" overrides)
const BREED_HOURS := 10.0     # hours from "a baby is on the way" to the birth (row "breed_h")
const BREED_REST_DAYS := 2    # days a mother rests before her next baby
const BREED_CHANCE_H := 0.3   # chance per game hour while everything is right
const BABY_NAMES := ["Snowball", "Pepper", "Mittens", "Cocoa", "Clover", "Nutmeg", "Biscuit", "Maple", "Pudding", "Tinsel",
	"Hazel", "Button", "Frosty", "Ginger", "Acorn", "Peanut", "Truffle", "Willow", "Waffle", "Pickle"]
const TOW_FEE := 3000
const TOW_YARD := Vector3(-186, 0, 20)   # the ranch parking row
const TOW_HOME_R := 32.0                 # vehicles this close to it are "already home"


## Every animal house on the ranch (each has a yard, a feed trough and a water trough): the pens of the map
## (the keys of MapBuilder.PENS) and the houses the players built ("s<site id>").   # --- farm seat ---
static func pen_ids() -> Array:
	return FarmHouses.ids()


## The pen a species lives in. A row without a pen, or naming a pen that does not exist,
## goes to the cow pasture so a new species is always fed, counted and shown.
static func pen_of(type: String) -> String:
	var pen := str(Defs.animal(type).get("pen", "cow"))
	return pen if MapBuilder.PENS.has(pen) else "cow"


## A baby was born on the ranch and has not grown up yet: no eggs / milk / wool, no babies of its own.
static func is_baby(a: Dictionary) -> bool:
	return _num(a.get("age"), 1.0) < 1.0


## True while this animal is expecting a baby (or sitting on an egg).
static func is_expecting(a: Dictionary) -> bool:
	return _num(a.get("due"), 0.0) > 0.0


## Species that can have babies on the ranch: every row unless it says "breeds": false.
static func can_breed(type: String) -> bool:
	return not is_same(Defs.animal(type).get("breeds", true), false)


static var _hatch_cache: Dictionary = {}


## Birds hatch from an egg (row "hatches", otherwise: a two-legged model); the others are born.
static func hatches(type: String) -> bool:
	var d := Defs.animal(type)
	if d.has("hatches"):
		return is_same(d.hatches, true)
	if not _hatch_cache.has(type):
		var legs: Variant = Animal.sockets(type).get("legs", [])
		_hatch_cache[type] = legs is Array and (legs as Array).size() == 2
	return bool(_hatch_cache[type])


## "baby goat" (a row may say "baby": "lamb").
static func baby_name(type: String) -> String:
	var d := Defs.animal(type)
	return str(d.baby) if d.get("baby") is String and str(d.baby) != "" else "baby " + Defs.animal_name(type)


## "Pepper the baby goat", "Pepper the goat", or just "the goat" for an animal without a name.
static func animal_label(a: Dictionary) -> String:
	var kind := baby_name(str(a.type)) if is_baby(a) else Defs.animal_name(str(a.type))
	var nm := str(a.get("name", ""))
	return "the " + kind if nm == "" else "%s the %s" % [nm, kind]


## "the goat" -> "The goat" (only the first letter, names keep their own capitals).
static func cap_first(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


## A name typed by a player (or read from a save): letters, digits, spaces, - and ' only, 14 at most.
static func clean_animal_name(v: Variant) -> String:
	if not v is String:
		return ""
	var out := ""
	for ch in (v as String).strip_edges():
		if out.length() >= 14:
			break
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == " " or ch == "-" or ch == "'":
			out += ch
	return out.strip_edges()


## What the livestock dealer pays for one animal (integer cents): babies fetch less,
## animals born and raised on this ranch a quarter more.
static func animal_value(a: Dictionary) -> int:
	var d := Defs.animal(str(a.get("type", "")))
	var base := int(_num(d.get("sell"), _num(d.get("buy"), 10000.0) * 0.6))
	if d.has("grow_days") and is_same(a.get("grown"), true):
		base = int(_num(d.get("sell_grown"), float(base)))
	if is_baby(a):
		return base * 40 / 100
	if int(_num(a.get("born"), -1.0)) >= 0:
		return base * 125 / 100
	return base


## What the player calls a pen: "coop", "pasture", "pig pen".
static func pen_name(pen: String) -> String:
	return str(PEN_NAMES.get(pen, pen.replace("_", " ") + " pen"))

var sandbox: bool = false
var wallet: int = Defs.START_WALLET
var xp: int = 0
var loan: int = Defs.START_LOAN
var day: int = 1
var minutes: float = 8.0 * 60.0
var inventory: Dictionary = {}
var plots: Array = []
var animals: Array = []
var troughs: Dictionary = {}  # pen -> fed_until (abs hours)
var vehicles: Array = []  # {name, type, color, x, y, z, yaw, fuel}
var seats: Dictionary = {}  # vname -> Array[int] (index 0 = driver)
var carry: Dictionary = {}  # peer -> item
var cargo: Dictionary = {}  # vname -> int trees
var sleeping: Dictionary = {}
var missions: Dictionary = {}
var buildings: Array = []  # {id, type, x, z, r}
var next_build_id: int = 1
var next_animal_id: int = 1
var next_vehicle_id: int = 100

var _dirty := {}
var _flush_timer := 0.0
var _clock_sync_timer := 0.0
var _autosave_timer := 0.0
var _tick_timer := 0.0
var _rate: Dictionary = {}  # peer -> [window_start_ms, count]
var _drift_cd: Dictionary = {}
var _fish_cd: Dictionary = {}
var goods: Dictionary = {}   # vehicle name -> Array of "goods:item:qty" crates riding in it
var stock: Dictionary = {}   # shop id -> {item: units left today}
var stock_day := -1
var _steal_heat: Dictionary = {}   # peer -> recent attempts (cools down over time)
var wanted: Dictionary = {}        # peer -> Sheriff wanted stars 1..3 (host decides; not saved)
var wanted_lost: Dictionary = {}   # peer -> true while the police have lost sight of them
var unpaid: Dictionary = {}        # peer -> [{shop, item, qty, cost}] taken off a shelf, not paid yet
var backpacks: Dictionary = {}     # peer -> {"cap": slots, "items": [carry strings]}
var _bp_by_name: Dictionary = {}   # player name -> backpack (kept in the save, restored on join)
var _hit_cd: Dictionary = {}
var _peer_names: Dictionary = {}   # peer -> name they joined with (still known after they leave)
var _pen_fed: Dictionary = {}      # pen -> was the trough full at the last host tick
var active: bool = false


## Quitting: drop the callables other seats parked in ItemsExt's static kind table. A lambda freed after its
## own script is gone crashes Godot on exit (seen 15:00 with the cozy kinds), so empty the table while every
## script still exists.
func _exit_tree() -> void:
	ItemsExt.kinds.clear()
	ItemsExt.offers.clear()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Net.peer_registered.connect(_on_peer_registered)
	Net.peer_left.connect(_on_peer_left)
	_parse_save_dir()


## Where saves go. Tests and scripted runs use a throwaway folder (`-- --save-dir NAME` ->
## user://saves_NAME) so they never touch the playtester's real ranch.
var save_dir: String = SAVE_DIR


func _parse_save_dir() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--save-dir")
	if i >= 0 and i + 1 < args.size():
		var nm := String(args[i + 1])
		var ok := nm.length() > 0 and nm.length() <= 24
		for ch in nm:
			ok = ok and (ch == "_" or ch == "-" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"))
		if ok:
			save_dir = "user://saves_" + nm


# ======================================================================== lifecycle
func new_world(is_sandbox: bool) -> void:
	sandbox = is_sandbox
	Ext.apply_state({})
	wanted.clear()
	wanted_lost.clear()
	unpaid.clear()
	backpacks.clear()
	_bp_by_name.clear()
	wallet = 10000000 if sandbox else Defs.START_WALLET
	loan = 0 if sandbox else Defs.START_LOAN
	xp = 0
	day = 1
	minutes = 8.0 * 60.0
	inventory = {"seed_carrot": 6, "seed_potato": 4, "feed": 3}
	plots.clear()
	for i in PLOT_COUNT:
		plots.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	# the tree lot starts with grown and growing Christmas trees so Tree Rush works right away
	for i in range(24, PLOT_COUNT):
		plots[i] = {"t": true, "c": "xmas_tree", "s": 3 if i < 30 else 2, "g": 0.0, "w": true}
	# a couple of field rows already tilled
	for i in 6:
		plots[i].t = true
	animals.clear()
	next_animal_id = 1
	for i in 4:
		_add_animal("chicken")
	_add_animal("cow")
	_add_animal("goat")
	_add_animal("pig")
	_add_animal("turkey")
	troughs = {}
	for pen in pen_ids():
		troughs[pen] = 12.0
	vehicles.clear()
	next_vehicle_id = 100
	# the ranch parking pad (slots in scripts/ranch_spots.gd)
	_add_vehicle("bramble", "#c0392b", RanchSpots.parking(0)[0], RanchSpots.parking(0)[1])
	_add_vehicle("puddle", "#f1c40f", RanchSpots.parking(1)[0], RanchSpots.parking(1)[1])
	_add_vehicle("comet", "#3d6fb6", RanchSpots.parking(2)[0], RanchSpots.parking(2)[1])
	_add_vehicle("gizmo", "#e84393", RanchSpots.parking(3)[0], RanchSpots.parking(3)[1])
	_add_vehicle("tumbleweed", "#2e8b57", RanchSpots.parking(4)[0], RanchSpots.parking(4)[1])
	_add_vehicle("frosty", "#c0392b", RanchSpots.parking(5)[0], RanchSpots.parking(5)[1])
	_add_vehicle("jamboree", "#ffffff", RanchSpots.parking(6)[0], RanchSpots.parking(6)[1])  # the old ranch party bus: 10 seats, the whole lobby rides together
	for i in 4:
		var sp := sled_spot(i)
		_add_vehicle("sled", "#ffffff", sp, PI * 0.25 + i * 0.4)
	_add_vehicle("zephyr", "#e84393", Vector3(218, 1.0, 56), 0.0)
	_add_vehicle("woolly", "#2e8b57", Vector3(226, 1.0, 56), 0.0)
	seats.clear()
	carry.clear()
	cargo.clear()
	sleeping.clear()
	missions = default_missions()
	buildings.clear()
	next_build_id = 1
	StartExt.new_ranch(is_sandbox)   # --- start seat --- Grandpa's run-down ranch (when the switch says so)
	active = true
	restock()
	state_loaded.emit()


static func default_missions() -> Dictionary:
	return {
		"tree_rush": {"state": "available", "delivered": 0, "target": 3, "deadline": 0.0},
		"gift_run": {"state": "available", "left": [], "deadline": 0.0},
		"lights": {"target": 6},
		"sprint": {"best": {}, "record": 0.0, "record_by": ""},
		"poi": {},
		"festival": false,
		"festival_gifts": [],
		"done": [],
	}


func end_session() -> void:
	active = false
	seats.clear()
	carry.clear()
	cargo.clear()


func abs_hours() -> float:
	return (day - 1) * 24.0 + minutes / 60.0


func hour() -> float:
	return minutes / 60.0


func is_night() -> bool:
	var h := hour()
	return h >= NIGHT_START or h < NIGHT_END


func rank() -> int:
	return 1 + xp / Defs.XP_PER_RANK


func clock_text() -> String:
	var h := int(minutes / 60.0) % 24
	var m := int(minutes) % 60
	return "Winter %d  %02d:%02d" % [day, h, m]


# ======================================================================== per-frame
func _process(delta: float) -> void:
	if not active:
		return
	# clock runs everywhere (clients get resynced every few seconds)
	var speed := 1.0  # in-game minutes per real second
	if is_night():
		speed = 2.0
	minutes += delta * speed
	if minutes >= 1440.0:
		minutes -= 1440.0
		day += 1
		day_started.emit(day)
	Events.clock_changed.emit(day, minutes)
	if not multiplayer.is_server():
		return
	_tick_timer += delta
	if _tick_timer >= 1.0:
		_host_tick(_tick_timer * speed / 60.0)
		_tick_timer = 0.0
	_clock_sync_timer += delta
	if _clock_sync_timer >= 5.0:
		_clock_sync_timer = 0.0
		if Net.is_online():
			_sync_clock.rpc(day, minutes)
	_autosave_timer += delta
	if _autosave_timer >= 600.0:
		_autosave_timer = 0.0
		save_game()
	_flush_timer += delta
	if _flush_timer >= 0.15 and not _dirty.is_empty():
		_flush_timer = 0.0
		_flush()


func _host_tick(dh: float) -> void:
	if stock_day != day and fmod(minutes / 60.0, 24.0) >= Defs.RESTOCK_HOUR:
		var first := stock.is_empty()
		restock()
		if not first:
			_announce("Fresh deliveries! Every store got new stock at 4:00.")
	for pk in _steal_heat.keys():
		_steal_heat[pk] = maxf(0.0, float(_steal_heat[pk]) - dh * 0.5)
	var now := abs_hours()
	# crops
	for i in plots.size():
		var p: Dictionary = plots[i]
		if p.c == "" or p.s >= 3:
			continue
		var needs_water: bool = p.c != "xmas_tree"
		if needs_water and not p.w:
			continue
		p.g += dh * BuildExt.crop_speed()   # --- build seat --- a finished greenhouse speeds crops up
		var need: float = Defs.CROPS[p.c].hours
		if p.g >= need:
			p.g = 0.0
			p.s += 1
			p.w = false if needs_water else true
			_mark("plot", i)
	# animals
	var changed := _breed_tick(dh, now)
	for a in animals:
		var def: Dictionary = Defs.animal(String(a.type))
		var fed: bool = FarmHouses.content(a, now)   # --- farm seat --- at home, fed AND watered
		# --- start seat --- a slept night or a jump of the clock does not swallow an egg: it was laid when it was
		# due if the house was fed and watered at that hour
		if not fed and not a.ready and String(def.product) != "" and now >= _num(a.get("next"), 0.0):
			fed = FarmHouses.content_house(FarmHouses.house_of(a), _num(a.get("next"), 0.0))
		if not fed or is_baby(a):
			continue
		if String(def.product) != "":
			if not a.ready and now >= a.next:
				a.ready = true
				changed = true
		elif def.has("grow_days") and not a.grown:
			a.growth += dh / 24.0
			if a.growth >= float(def.grow_days):
				a.grown = true
				changed = true
	# a trough running dry changes how the animals look (hungry "?"), so tell everyone
	for pen in pen_ids():
		var fed_now: bool = FarmHouses.content_house(String(pen), now)   # --- farm seat --- feed or water
		if _pen_fed.get(pen, fed_now) != fed_now:
			changed = true
		_pen_fed[pen] = fed_now
	if changed:
		_mark("animals")
	# missions deadlines
	var tr: Dictionary = missions.tree_rush
	if tr.state == "active" and now > tr.deadline:
		tr.state = "available"
		_announce("Tree Rush failed: the town closed before the trees arrived. Try again!")
		_mark("missions")
	var gr: Dictionary = missions.gift_run
	if gr.state == "active" and now > gr.deadline:
		gr.state = "available"
		gr.left = []
		_take_gift_sacks()
		_announce("Gift Run failed: some gifts didn't arrive in time. Try again!")
		_mark("missions")


# ======================================================================== helpers (host)
## Babies on the ranch (host). Two grown, fed animals of one kind that were both petted today or
## yesterday may start a baby (one at a time per kind, only while the pen has room). The mother
## carries it for BREED_HOURS (birds sit on an egg), waiting while the trough is empty; then a
## small, named baby joins the pen. Babies grow up in BABY_DAYS while they are fed, give nothing
## until then, and are saved and sent to everyone like any other animal.
## `roll` is the dice (0..1) - tests pass their own. Returns true when something visible changed.
func _breed_tick(dh: float, now: float, roll: float = -1.0) -> bool:
	var changed := false
	# --- farm seat --- animals live in houses: a pair must share a house, the house must be fed AND watered and
	# have room; animals at the market, in a crate or on the way wait (nothing grows, nothing is born)
	var in_pen: Dictionary = {}
	var by_type: Dictionary = {}
	for a in animals:
		var pen := FarmHouses.house_of(a)
		if pen == "":
			continue
		in_pen[pen] = int(in_pen.get(pen, 0)) + 1
		var key := pen + "|" + str(a.type)
		if not by_type.has(key):
			by_type[key] = []
		(by_type[key] as Array).append(a)
	var born: Array = []
	for a in animals:
		var t := str(a.type)
		var def: Dictionary = Defs.animal(t)
		var pen := FarmHouses.house_of(a)
		var fed: bool = FarmHouses.content_house(pen, now)
		if is_baby(a):
			if fed:
				var before := _num(a.get("age"), 1.0)
				var age := minf(1.0, before + dh / (24.0 * clampf(_num(def.get("baby_days"), BABY_DAYS), 0.25, 30.0)))
				a["age"] = age
				if age >= 1.0:
					a["next"] = now + _num(def.get("every_h"), 8.0)
					_announce("%s is all grown up!" % cap_first(animal_label(a)))
				if age >= 1.0 or int(age * 20.0) != int(before * 20.0):
					changed = true   # friends see it grow in small steps, not every frame
		elif is_expecting(a):
			if not fed:
				a["due"] = _num(a.get("due"), 0.0) + dh   # nothing happens on an empty stomach
			elif now >= _num(a.get("due"), 0.0) and int(in_pen.get(pen, 0)) < FarmHouses.cap(pen) and animals.size() + born.size() < 60:
				a["due"] = 0.0
				born.append([t, str(a.get("house", ""))])
				in_pen[pen] = int(in_pen.get(pen, 0)) + 1
				changed = true
	for b in born:
		var t := str(b[0])
		var baby := _add_animal(t)
		baby["house"] = str(b[1])
		baby["age"] = 0.0
		baby["born"] = day
		baby["next"] = now + 9999.0
		baby["name"] = BABY_NAMES[int(baby.id) % BABY_NAMES.size()]
		baby["keeps"] = not Defs.animal(t).has("grow_days")   # a named animal is a keeper (8.4); those raised for sale are not
		_add_xp(10)
		_announce("%s on the ranch! Say hello to %s." % [("A %s hatched" if hatches(t) else "A %s was born") % baby_name(t), baby.name])
	# a new baby on the way?
	for key in by_type:
		var herd: Array = by_type[key]
		var type := str(herd[0].type)
		var pen := str(key).get_slice("|", 0)
		if not can_breed(type) or not FarmHouses.content_house(pen, now):
			continue
		var happy: Array = []
		var waiting := 0
		for a in herd:
			if is_expecting(a):
				waiting += 1
			elif not is_baby(a) and int(_num(a.get("pet"), -1.0)) >= maxi(0, day - 1):
				happy.append(a)
			if int(_num(a.get("bred"), -99.0)) > day - BREED_REST_DAYS:
				waiting += 1   # the herd rests a couple of days between babies
		if waiting > 0 or happy.size() < 2 or int(in_pen.get(pen, 0)) >= FarmHouses.cap(pen) or animals.size() >= 58:
			continue
		var mother: Dictionary = happy[0]
		var dice := roll if roll >= 0.0 else randf()
		if dice >= BREED_CHANCE_H * dh:
			continue
		mother["due"] = now + clampf(_num(Defs.animal(type).get("breed_h"), BREED_HOURS), 0.5, 240.0)
		mother["bred"] = day
		var mate: Dictionary = happy[1] if is_same(happy[0], mother) else happy[0]
		mother["pets"] = (int(mother.get("pets", 0)) + 1) % 100000   # both show a little heart
		mate["pets"] = (int(mate.get("pets", 0)) + 1) % 100000
		if hatches(type):
			_announce("A happy %s is sitting on an egg in the %s: a %s will hatch soon!" % [Defs.animal_name(type), FarmHouses.label(pen), baby_name(type)])
		else:
			_announce("Two happy %s in the %s: a %s is on the way!" % [Defs.animal_plural(type), FarmHouses.label(pen), baby_name(type)])
		changed = true
	return changed


var _pet_cd: Dictionary = {}


## E on an animal with nothing to collect. Every pet shows a little heart to everyone (the
## "pets" counter); the first pet of the day per animal also makes it happy: its next egg / milk
## comes PET_BONUS_H sooner, or a growing animal grows PET_GROW_H faster. Hungry animals want
## food first.
func _pet_animal(peer: int, a: Dictionary, def: Dictionary) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - int(_pet_cd.get(peer, -99999)) < 900:
		return
	_pet_cd[peer] = now_ms
	var nm := Defs.animal_name(String(a.type))
	# --- farm seat --- an animal is petted at home, when its house has feed and water
	var home := FarmHouses.house_of(a)
	if home == "":
		_toast_to(peer, "This %s is waiting to be brought home." % nm)
		return
	if not FarmHouses.fed(home, abs_hours()):
		_toast_to(peer, "This %s is hungry. Fill the %s trough with feed first." % [nm, FarmHouses.label(home)])
		return
	if not FarmHouses.watered(home, abs_hours()):
		_toast_to(peer, "This %s is thirsty. Fill the water trough of the %s first." % [nm, FarmHouses.label(home)])
		return
	a["pets"] = (int(a.get("pets", 0)) + 1) % 100000
	var grown: bool = bool(a.get("grown", false))
	if is_baby(a):
		if int(a.get("pet", -1)) == day:
			_toast_to(peer, "%s is happy today. (One happy pat a day counts.)" % cap_first(animal_label(a)))
		else:
			a["pet"] = day
			_add_xp(1)
			a["age"] = minf(0.999, _num(a.get("age"), 0.0) + PET_GROW_H / (24.0 * clampf(_num(def.get("baby_days"), BABY_DAYS), 0.25, 30.0)))
			_toast_to(peer, "%s loved that! Petted babies grow up a little faster." % cap_first(animal_label(a)))
			_mark("econ")
		_mark("animals")
		return
	if int(a.get("pet", -1)) == day:
		if grown:
			_toast_to(peer, "This %s is fully grown. Sell it at Bramble Livestock & Feed." % nm)
		else:
			_toast_to(peer, "The %s is happy today. (One happy pat a day counts.)" % nm)
	else:
		a["pet"] = day
		_add_xp(1)
		if String(def.product) != "":
			a["next"] = float(a.get("next", 0.0)) - PET_BONUS_H
			_toast_to(peer, "The %s loved that! Petted animals are ready a little sooner." % nm)
		elif def.has("grow_days") and not grown:
			a["growth"] = float(a.get("growth", 0.0)) + PET_GROW_H / 24.0
			_toast_to(peer, "The %s loved that! Petted animals grow a little faster." % nm)
		elif grown:
			_toast_to(peer, "The %s loved that! It is fully grown: sell it at Bramble Livestock & Feed." % nm)
		else:
			_toast_to(peer, "The %s loved that!" % nm)
		_mark("econ")
	_mark("animals")


## True when this animal has had its happy pat today.
func petted_today(a: Dictionary) -> bool:
	return int(a.get("pet", -1)) == day


func _vehicle_pos(v: Dictionary) -> Vector3:
	var node := _vehicle_node(String(v.get("name", "")))
	if node:
		return node.global_position
	return Vector3(float(v.get("x", 0.0)), float(v.get("y", 0.0)), float(v.get("z", 0.0)))


## Names of the vehicles a tow would really bring home: nobody inside, not a sled, and not
## already parked at the ranch.
func tow_candidates() -> Array:
	var out: Array = []
	for v in vehicles:
		var vname := String(v.name)
		if String(v.type) == "sled" or driver_of(vname) != 0:
			continue
		var occupied := false
		if seats.has(vname):
			for sp in seats[vname]:
				if int(sp) != 0:
					occupied = true
		if occupied:
			continue
		var pos := _vehicle_pos(v)
		if Vector2(pos.x - TOW_YARD.x, pos.z - TOW_YARD.z).length() > TOW_HOME_R:
			out.append(vname)
	return out


## Free parking spots in the ranch yard for n towed vehicles (never on top of a vehicle that stays).
func tow_spots(n: int, moving: Array) -> Array:
	var stay: Array = []
	for v in vehicles:
		if not moving.has(String(v.name)):
			stay.append(_vehicle_pos(v))
	var out: Array = []
	var i := 0
	while out.size() < n and i < 64:
		var spot := Vector3(-192 + (i % 4) * 6.5, 1.2, 6 + (i / 4) * 7.0)
		i += 1
		var free := Vector2(spot.x - TOW_YARD.x, spot.z - TOW_YARD.z).length() < TOW_HOME_R - 1.0
		for pid in MapBuilder.PENS:
			if (MapBuilder.PENS[pid] as Rect2).grow(3.5).has_point(Vector2(spot.x, spot.z)):
				free = false
		for sp in stay:
			if Vector2((sp as Vector3).x - spot.x, (sp as Vector3).z - spot.z).length() < 5.0:
				free = false
				break
		if free:
			out.append(spot)
	while out.size() < n:
		out.append(Vector3(-192 + (out.size() % 4) * 6.5, 1.2, 62 + (out.size() / 4) * 7.0))
	return out


func _add_animal(type: String) -> Dictionary:
	var a := {"id": next_animal_id, "type": type, "ready": false, "next": abs_hours() + 2.0, "grown": false, "growth": 0.0, "pet": -1, "pets": 0,
		"age": 1.0, "born": -1, "name": "", "due": 0.0, "bred": -99,
		"house": "", "keeps": false, "at": "house"}   # --- farm seat --- house "" = the pen of its kind (as old rows mean it)
	next_animal_id += 1
	animals.append(a)
	return a


func _add_vehicle(type: String, color: String, pos: Vector3, yaw: float) -> Dictionary:
	var v := {"name": "V%d" % next_vehicle_id, "type": type, "color": color, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw, "fuel": 1.0}
	next_vehicle_id += 1
	vehicles.append(v)
	return v


func _mark(what: String, idx: int = -1) -> void:
	if what == "plot":
		if not _dirty.has("plots"):
			_dirty.plots = {}
		_dirty.plots[idx] = true
		plot_changed.emit(idx)
	else:
		_dirty[what] = true
		if what == "econ":
			Events.wallet_changed.emit(wallet)
			Events.inventory_changed.emit()
			Events.xp_changed.emit(xp, rank())
		elif what == "animals":
			animals_changed.emit()
		elif what == "missions":
			Events.missions_changed.emit()
		elif what == "stock":
			stock_changed.emit()


func _flush() -> void:
	if not Net.is_online():
		_dirty.clear()
		return
	if _dirty.has("stock"):
		_sync_stock.rpc(stock)
	if _dirty.has("econ"):
		_sync_econ.rpc(wallet, xp, loan, inventory)
	if _dirty.has("plots"):
		for i in _dirty.plots:
			_sync_plot.rpc(int(i), plots[i])
	if _dirty.has("animals"):
		_sync_animals.rpc(animals, troughs)
	if _dirty.has("missions"):
		_sync_missions.rpc(missions)
	if _dirty.has("ext"):
		for s in _dirty.ext:
			var ext_st: Dictionary = Ext.seat_state(String(s))
			_ext_size_check(String(s), ext_st)
			_sync_ext.rpc(String(s), ext_st)
	_dirty.clear()


## Host: a feature seat (scripts/ext) changed its state. It goes to everyone on the next flush,
## is saved with the game, and reaches late joiners through full_state().
func ext_sync(seat: String) -> void:
	if not _dirty.has("ext"):
		_dirty.ext = {}
	_dirty.ext[seat] = true
	ext_changed.emit(seat)


## (netperf) A seat's state is sent WHOLE to every friend each time it changes, so it must stay
## small. Nothing is refused here; a seat that grows past the limit gets one loud line in the log.
const EXT_STATE_WARN_BYTES := 16384
var _ext_size_warned := {}


func _ext_size_check(seat: String, st: Dictionary) -> void:
	if _ext_size_warned.has(seat):
		return
	var n := var_to_bytes(st).size()
	if n > EXT_STATE_WARN_BYTES:
		_ext_size_warned[seat] = true
		push_warning("[net] feature seat '%s' sends %d bytes of state on every change (keep it under 2000; limit %d). Send only what changed rarely, never per-frame data." % [seat, n, EXT_STATE_WARN_BYTES])


@rpc("authority", "call_remote", "reliable")
func _sync_ext(seat: Variant, d: Variant) -> void:
	if seat is String and d is Dictionary and Ext.SEATS.has(seat):
		Ext.apply_seat(seat, d)
		ext_changed.emit(seat)


func _announce(text: String) -> void:
	if Net.is_online():
		_toast.rpc(text)
	Events.toast.emit(text)


func _toast_to(peer: int, text: String) -> void:
	if peer == Net.my_id() or not Net.is_online():
		Events.toast.emit(text)
	else:
		_toast.rpc_id(peer, text)


func _add_xp(n: int) -> void:
	var r := rank()
	xp += n
	if rank() > r:
		_announce("Ranch rank up! Rank %d" % rank())


func full_state() -> Dictionary:
	return {
		"v": SAVE_VERSION, "sandbox": sandbox, "wallet": wallet, "xp": xp, "loan": loan, "day": day, "minutes": minutes,
		"inventory": inventory, "plots": plots, "animals": animals, "troughs": troughs, "vehicles": vehicles,
		"seats": seats, "carry": carry, "cargo": cargo, "goods": goods, "stock": stock, "stock_day": stock_day, "missions": missions,
		"buildings": buildings, "next_build_id": next_build_id,
		"next_animal_id": next_animal_id, "next_vehicle_id": next_vehicle_id,
		"backpacks": _backpacks_by_name(),
		"ext": Ext.state(),
	}


## Backpacks by player name, so a returning friend gets theirs back.
func _backpacks_by_name() -> Dictionary:
	var out := _bp_by_name.duplicate(true)
	for peer in backpacks:
		out[Net.player_name(int(peer))] = backpacks[peer]
	return out


func _apply_full_state(d: Dictionary) -> void:
	var ext_d: Variant = d.get("ext", {})
	Ext.apply_state(ext_d if ext_d is Dictionary else {})
	for ext_seat: String in Ext.SEATS:
		ext_changed.emit(ext_seat)
	sandbox = bool(d.get("sandbox", false))
	wallet = int(d.get("wallet", 0))
	xp = int(d.get("xp", 0))
	loan = int(d.get("loan", 0))
	day = int(d.get("day", 1))
	minutes = float(d.get("minutes", 480.0))
	inventory = _sanitize_inventory(d.get("inventory", {}))
	plots = _clean_plots(d.get("plots", []))
	animals = _clean_animals(d.get("animals", []))
	troughs = _clean_troughs(d.get("troughs", {}))
	vehicles = _clean_vehicles(d.get("vehicles", []))
	var s: Variant = d.get("seats", {})
	seats = {}
	if s is Dictionary:
		for k in s:
			seats[str(k)] = s[k]
	var c: Variant = d.get("carry", {})
	carry = {}
	if c is Dictionary:
		for k in c:
			carry[int(k)] = str(c[k])
	cargo = {}
	var cg: Variant = d.get("cargo", {})
	if cg is Dictionary:
		for k in cg:
			if (cg[k] is int or cg[k] is float) and int(cg[k]) > 0:
				cargo[str(k)] = clampi(int(cg[k]), 0, 99)
	_apply_stock(d.get("stock", {}))
	stock_day = int(d.get("stock_day", -1))
	for shop in Defs.SHOPS:   # a shop (or an item of a shop) added after this save was made opens fully stocked
		for item in Defs.SHOPS[shop].get("sells", []):
			if not stock.has(shop):
				stock[shop] = {}
			if not (stock[shop] as Dictionary).has(item):
				stock[shop][item] = Defs.stock_size(item)
	_bp_by_name = {}
	var bpn: Variant = d.get("backpacks", {})
	if bpn is Dictionary:
		for nm in bpn:
			var e: Variant = bpn[nm]
			if nm is String and e is Dictionary and int(e.get("cap", 0)) in [3, 6] and e.get("items") is Array:
				var items: Array = (e.items as Array).filter(func(x: Variant) -> bool: return x is String and Defs.stashable(x))
				_bp_by_name[String(nm).substr(0, 32)] = {"cap": int(e.cap), "items": items.slice(0, int(e.cap))}
	goods = {}
	var gd: Variant = d.get("goods", {})
	if gd is Dictionary:
		for k in gd:
			if gd[k] is Array:
				var arr: Array = []
				for b in gd[k]:
					if b is String and Defs.parse_goods(b)[0] != "":
						arr.append(b)
				goods[str(k)] = arr
	missions = d.get("missions", {}) if d.get("missions") is Dictionary else {}
	var dm := default_missions()
	for k in dm:
		if not missions.has(k) or typeof(missions[k]) != typeof(dm[k]):
			missions[k] = dm[k]
		elif dm[k] is Dictionary:
			# older saves may miss newer fields inside a job
			for sub in dm[k]:
				if not (missions[k] as Dictionary).has(sub):
					missions[k][sub] = dm[k][sub]
	buildings = []
	if d.get("buildings") is Array:
		for b in d.buildings:
			if b is Dictionary and Defs.BUILDS.has(str(b.get("type", ""))):
				if RanchSpots.blocked(float(b.get("x", 0.0)), float(b.get("z", 0.0)), 0.3):
					# old save: the newer ranch layout has a path / pen / plot bed here - hand it back as a kit
					var kit := "kit_" + str(b.type)
					if Defs.ITEMS.has(kit):
						inventory[kit] = int(inventory.get(kit, 0)) + 1
					print("[ranch] old %s at (%.0f, %.0f) stood on a pen, plot bed or building - given back as a kit" % [str(b.type), float(b.get("x", 0.0)), float(b.get("z", 0.0))])
					continue
				buildings.append({"id": int(b.get("id", 0)), "type": str(b.type), "x": float(b.get("x", 0.0)), "z": float(b.get("z", 0.0)), "r": float(b.get("r", 0.0))})
	var gr: Variant = missions.get("gift_run", {})
	if gr is Dictionary and (gr as Dictionary).get("left") is Array:
		var ints: Array = []
		for v in gr.left:
			ints.append(int(v))
		gr.left = ints
	next_build_id = int(d.get("next_build_id", 1))
	next_animal_id = int(d.get("next_animal_id", 1))
	next_vehicle_id = int(d.get("next_vehicle_id", 100))
	active = true


## Old or hand-edited saves: unknown crops/animals/vehicles are dropped, missing fields get defaults,
## so a save from an older build always loads.
func _clean_plots(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for q in v:
			if out.size() >= PLOT_COUNT:
				break
			var c := ""
			if q is Dictionary and Defs.CROPS.has(str(q.get("c", ""))):
				c = str(q.c)
			if q is Dictionary:
				out.append({"t": bool(q.get("t", false)) or c != "", "c": c, "s": clampi(int(q.get("s", 0)), 0, 3) if c != "" else 0, "g": float(q.get("g", 0.0)), "w": bool(q.get("w", false))})
			else:
				out.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	while out.size() < PLOT_COUNT:
		out.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	return out


## A number from a save / the network, or the default when it is anything else (never throws).
static func _num(v: Variant, default: float) -> float:
	if v is int or v is float:
		return float(v) if is_finite(float(v)) else default
	return default


func _clean_animals(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for a in v:
			if a is Dictionary and Defs.ANIMALS.has(str(a.get("type", ""))) and out.size() < 60:
				out.append({"id": int(_num(a.get("id"), 0)), "type": str(a.type), "ready": is_same(a.get("ready"), true), "next": _num(a.get("next"), 0.0),
					"grown": is_same(a.get("grown"), true), "growth": clampf(_num(a.get("growth"), 0.0), 0.0, 1000.0),
					"pet": int(_num(a.get("pet"), -1)), "pets": absi(int(_num(a.get("pets"), 0))) % 100000,
					# babies (older saves have none of these: everyone is a bought adult)
					"age": clampf(_num(a.get("age"), 1.0), 0.0, 1.0), "born": int(clampf(_num(a.get("born"), -1.0), -1.0, 1000000.0)),
					"name": clean_animal_name(a.get("name")), "due": clampf(_num(a.get("due"), 0.0), 0.0, 100000000.0),
					"bred": int(clampf(_num(a.get("bred"), -99.0), -99.0, 1000000.0))})
				FarmExt.clean_row(out[-1], a)   # --- farm seat --- house, keeps, at (old rows: at home in the pen of their kind)
	return out


## Trough timers from a save or the host: known pens only; a pen the save has never heard of
## (added in a later version) starts half a day full so its animals are not starving on load.
func _clean_troughs(v: Variant) -> Dictionary:
	var out := {}
	for pen in pen_ids():
		var t: Variant = (v as Dictionary).get(pen) if v is Dictionary else null
		out[pen] = float(t) if (t is float or t is int) else abs_hours() + 12.0
	return out


func _clean_vehicles(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for c in v:
			if c is Dictionary and (Defs.VEHICLES.has(str(c.get("type", ""))) or HaulDefs.is_towed(str(c.get("type", "")))) and c.get("name") is String and out.size() < 40:   # --- haul seat --- trailers are vehicle rows too
				var e: Dictionary = (c as Dictionary).duplicate(true)
				for k in ["x", "y", "z", "yaw"]:
					e[k] = float(e.get(k, 1.0 if k == "y" else 0.0))
				e["fuel"] = clampf(float(e.get("fuel", 1.0)), 0.0, 1.0)
				if not (e.get("color") is String and Color.html_is_valid(e.color)):
					e["color"] = "#c0392b"
				if RanchSpots.vehicle_stuck(e.x, e.z):
					# old save: this car was parked where the newer ranch layout has a pen / plot bed / building
					var slot: Array = RanchSpots.parking(out.size())
					e["x"] = (slot[0] as Vector3).x
					e["y"] = (slot[0] as Vector3).y
					e["z"] = (slot[0] as Vector3).z
					e["yaw"] = float(slot[1])
				out.append(e)
	return out


func _sanitize_inventory(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if Defs.ITEMS.has(str(k)):
				out[str(k)] = clampi(int(v[k]), 0, 99999)
	return out


# ======================================================================== save / load (host)
func save_game() -> bool:
	if not Net.hosting or not active or Settings.cl_nosave:
		return false
	DirAccess.make_dir_recursive_absolute(save_dir)
	var slot := "sandbox" if sandbox else "ranch"
	var path := "%s/%s.json" % [save_dir, slot]
	var world := get_tree().get_first_node_in_group("world")
	if world and world.has_method("capture_vehicle_positions"):
		world.capture_vehicle_positions()
	var d := full_state()
	d.erase("seats")
	d.erase("carry")
	if ItemsExt.ON:   # --- items seat --- what players hold is saved as things lying at their feet
		ItemsExt.save_held(d)
	d["saved_at"] = Time.get_datetime_string_from_system()
	var txt := JSON.stringify(d)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("save failed: %s" % FileAccess.get_open_error())
		return false
	f.store_string(txt)
	f.close()
	# rotate 3 backups
	for i in [2, 1]:
		var a := "%s.bak%d" % [path, i]
		var b := "%s.bak%d" % [path, i + 1]
		if FileAccess.file_exists(a):
			DirAccess.rename_absolute(a, b)
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak1")
	DirAccess.rename_absolute(tmp, path)
	return true


func has_save(is_sandbox: bool) -> bool:
	return FileAccess.file_exists("%s/%s.json" % [save_dir, "sandbox" if is_sandbox else "ranch"])


# --- full version, step 0 --- saves of an older version: never loaded, never deleted
## The version number written in a save: 1 when it is missing or not a number.
static func save_version_of(d: Dictionary) -> int:
	var v: Variant = d.get("v", 1)
	return maxi(1, int(v)) if (v is int or v is float) else 1


## Reads a save file without an error line for a broken one (load_game reports those itself): the
## Dictionary inside, or null.
static func _read_save_quiet(path: String) -> Variant:
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return j.data


## A ranch saved by an older version of the game is kept on disk under another name, so that nothing the
## new game saves can ever push it out: "ranch.json" -> "ranch.v1.json", and its backups the same way.
## Returns the new name of the first file it renamed ("" when nothing was old). Does nothing with --nosave.
func set_aside_old_saves(is_sandbox: bool) -> String:
	if Settings.cl_nosave:
		return ""
	var slot := "sandbox" if is_sandbox else "ranch"
	var kept := ""
	for suffix: String in ["", ".bak1", ".bak2", ".bak3"]:
		var from := "%s/%s.json%s" % [save_dir, slot, suffix]
		if not FileAccess.file_exists(from):
			continue
		var d: Variant = _read_save_quiet(from)
		if typeof(d) != TYPE_DICTIONARY or save_version_of(d) >= SAVE_VERSION:
			continue
		var base := "%s.v%d" % [slot, save_version_of(d)]
		var to_name := "%s.json%s" % [base, suffix]
		var n := 2
		while FileAccess.file_exists("%s/%s" % [save_dir, to_name]) and n < 50:
			to_name = "%s-%d.json%s" % [base, n, suffix]
			n += 1
		if FileAccess.file_exists("%s/%s" % [save_dir, to_name]):
			continue   # no free name: leave the file where it is (load_game still never loads it)
		if DirAccess.rename_absolute(from, "%s/%s" % [save_dir, to_name]) == OK and kept == "":
			kept = to_name
	return kept


## For the menu: "" when this slot has a ranch of today's version (or none at all); otherwise the sentence
## that says why the old ranch is not loaded and where it is kept. Stays until a new ranch has been saved.
func old_save_text(is_sandbox: bool) -> String:
	var slot := "sandbox" if is_sandbox else "ranch"
	var path := "%s/%s.json" % [save_dir, slot]
	if FileAccess.file_exists(path):
		var d: Variant = _read_save_quiet(path)
		if typeof(d) == TYPE_DICTIONARY and save_version_of(d) < SAVE_VERSION:
			return OLD_SAVE_TEXT % ("%s.v%d.json" % [slot, save_version_of(d)])
		return ""
	var dir := DirAccess.open(save_dir)
	if dir:
		for fname: String in dir.get_files():
			if fname.begins_with(slot + ".v") and fname.ends_with(".json"):
				return OLD_SAVE_TEXT % fname
	return ""


func load_game(is_sandbox: bool) -> bool:
	set_aside_old_saves(is_sandbox)   # --- full version, step 0 ---
	var path := "%s/%s.json" % [save_dir, "sandbox" if is_sandbox else "ranch"]
	for candidate in [path, path + ".bak1", path + ".bak2", path + ".bak3"]:
		if not FileAccess.file_exists(candidate):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if typeof(d) != TYPE_DICTIONARY:
			continue
		if save_version_of(d) < SAVE_VERSION:   # --- full version, step 0 --- an old ranch is never loaded
			continue
		d = _migrate(d)
		_apply_full_state(d)
		_ensure_defaults()
		seats.clear()
		carry.clear()
		sleeping.clear()
		# per-session things never carry over from an earlier session in this run
		backpacks.clear()
		wanted.clear()
		wanted_lost.clear()
		unpaid.clear()
		state_loaded.emit()
		return true
	return false


func _migrate(d: Dictionary) -> Dictionary:
	# version 2 is current. Version 1 (first playtest) is not converted: load_game sets it aside and a new
	# ranch starts. Future versions convert older saves here.
	if save_version_of(d) < SAVE_VERSION:
		d["v"] = SAVE_VERSION
	return d


# ======================================================================== networking: join / leave
func _on_peer_registered(id: int) -> void:
	_peer_names[id] = Net.player_name(id)
	if not multiplayer.is_server() or id == 1:
		return
	if not multiplayer.get_peers().has(id):
		return   # validation: that peer is already gone again (or there is no network at all)
	_full_sync.rpc_id(id, full_state())
	if not wanted.is_empty():
		_sync_wanted.rpc_id(id, wanted, wanted_lost)


func _on_peer_left(id: int) -> void:
	if not multiplayer.is_server():
		return
	if wanted.has(id):
		wanted.erase(id)
		wanted_lost.erase(id)
		_send_wanted()
	unpaid.erase(id)
	if backpacks.has(id):
		# Net has already forgotten the leaver, so use the name they joined with
		_bp_by_name[String(_peer_names.get(id, Net.player_name(id)))] = backpacks[id]
		backpacks.erase(id)
		if Net.is_online():
			_sync_backpack.rpc(id, 0, [])
	var changed_v: Array = []
	for vname in seats:
		var arr: Array = seats[vname]
		for i in arr.size():
			if int(arr[i]) == id:
				arr[i] = 0
				changed_v.append(vname)
	for vname in changed_v:
		_broadcast_seats(vname)
	if carry.has(id):
		if ItemsExt.ON:   # --- items seat --- a leaver's load is set down where he stood
			ItemsExt.on_peer_left(id)
		carry.erase(id)
		if Net.is_online():
			_sync_carry.rpc(id, "")
		carry_changed_for.emit(id, "")
	sleeping.erase(id)
	if not sleeping.is_empty():
		_check_sleep()


## After a whole-world update every view that shows shared state redraws: store shelves and
## pallets, the crates in each vehicle, wanted stars. (A late joiner used to see empty pallets
## and an empty pickup bed until the next change.)
func _emit_full_refresh() -> void:
	stock_changed.emit()
	var names := {}
	for vname in goods:
		names[vname] = true
	for vname in cargo:
		names[vname] = true
	for vname in names:
		cargo_changed.emit(vname)
	wanted_changed.emit()
	unpaid_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _full_sync(d: Variant) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	_apply_full_state(d)
	state_loaded.emit()
	Events.wallet_changed.emit(wallet)
	Events.inventory_changed.emit()
	Events.missions_changed.emit()
	_emit_full_refresh()


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_clock(d: int, m: float) -> void:
	day = d
	minutes = m


@rpc("authority", "call_remote", "reliable")
func _sync_econ(w: int, x: int, l: int, inv: Variant) -> void:
	wallet = w
	xp = x
	loan = l
	inventory = _sanitize_inventory(inv)
	Events.wallet_changed.emit(wallet)
	Events.inventory_changed.emit()
	Events.xp_changed.emit(xp, rank())


@rpc("authority", "call_remote", "reliable")
func _sync_plot(i: int, p: Variant) -> void:
	if i < 0 or i >= plots.size() or typeof(p) != TYPE_DICTIONARY:
		return
	plots[i] = p
	plot_changed.emit(i)


@rpc("authority", "call_remote", "reliable")
func _sync_animals(a: Variant, t: Variant) -> void:
	if a is Array:
		animals = a
	if t is Dictionary:
		troughs = t
	animals_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_missions(m: Variant) -> void:
	if m is Dictionary:
		missions = m
	Events.missions_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _toast(text: String) -> void:
	Events.toast.emit(text)


@rpc("authority", "call_remote", "reliable")
func _sync_build(add: Variant, remove_id: int) -> void:
	if add is Dictionary:
		buildings.append(add)
	if remove_id > 0:
		for i in buildings.size():
			if int(buildings[i].id) == remove_id:
				buildings.remove_at(i)
				break
	buildings_changed.emit()


# --- build seat --- the host's short change list for built pieces and building sites (scripts/ext/build_ext.gd)
@rpc("authority", "call_remote", "reliable")
func _sync_build_ops(ops: Variant, site_list: Variant) -> void:
	BuildExt.net_ops(ops, site_list)


# --- items seat --- the host's short change list for the things lying in the world (scripts/ext/items_ext.gd)
@rpc("authority", "call_remote", "reliable")
func _sync_items_ops(ops: Variant) -> void:
	ItemsExt.net_ops(ops)


@rpc("authority", "call_remote", "reliable")
func _festival_now() -> void:
	festival_started.emit()


@rpc("authority", "call_remote", "reliable")
func _spawn_vehicle(v: Variant) -> void:
	if v is Dictionary:
		vehicles.append(v)
		vehicles_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_paint(vname: String, col: String) -> void:
	if not Color.html_is_valid(col):
		return
	for v in vehicles:
		if v.name == vname:
			v.color = col
	var world := get_tree().get_first_node_in_group("world")
	if world:
		var car: Node = world.get_vehicle(vname)
		if car:
			car.set_paint(Color(col))


@rpc("authority", "call_remote", "reliable")
func _sync_seats(vname: String, arr: Variant) -> void:
	if arr is Array:
		seats[vname] = arr
		seats_changed.emit(vname)


@rpc("authority", "call_remote", "reliable")
func _sync_carry(peer: int, item: String) -> void:
	if item == "":
		carry.erase(peer)
	else:
		carry[peer] = item
	carry_changed_for.emit(peer, item)


@rpc("authority", "call_remote", "reliable")
func _sync_cargo(vname: String, n: int) -> void:
	cargo[vname] = n
	cargo_changed.emit(vname)


@rpc("authority", "call_remote", "reliable")
func _sync_goods(vname: String, arr: Array) -> void:
	var clean: Array = []
	for b in arr:
		if b is String and Defs.parse_goods(b)[0] != "":
			clean.append(b)
	goods[vname] = clean
	cargo_changed.emit(vname)


## Every store gets a full delivery at 04:00 each morning.
func restock() -> void:
	stock = {}
	for shop in Defs.SHOPS:
		var sells: Array = Defs.SHOPS[shop].get("sells", [])
		if sells.is_empty():
			continue
		var s := {}
		for item in sells:
			s[item] = Defs.stock_size(item)
		stock[shop] = s
	stock_day = day
	_mark("stock")


func stock_left(shop: String, item: String) -> int:
	return int((stock.get(shop, {}) as Dictionary).get(item, 0)) if stock.get(shop) is Dictionary else 0


func _apply_stock(v: Variant) -> void:
	stock = {}
	if not (v is Dictionary):
		return
	for shop in v:
		if not Defs.SHOPS.has(shop) or not (v[shop] is Dictionary):
			continue
		var s := {}
		for item in v[shop]:
			if Defs.ITEMS.has(item):
				s[item] = clampi(int(v[shop][item]), 0, 999)
		stock[shop] = s


@rpc("authority", "call_remote", "reliable")
func _sync_stock(v: Variant) -> void:
	_apply_stock(v)
	stock_changed.emit()


## Chance a theft goes unnoticed: shopkeepers sleep at night, and they get suspicious.
func steal_odds(peer: int) -> float:
	var h := fmod(minutes / 60.0, 24.0)
	var base := 0.75 if (h >= 21.0 or h < 6.5) else 0.35
	return clampf(base - float(_steal_heat.get(peer, 0.0)) * 0.12, 0.08, 0.9)


## Robbing a cargo truck: grab a crate of the stores' stock it carries (roll = 0..1, passed in
## so tests can force both outcomes). Returns "empty", "clean" (nobody saw) or "seen" (you keep
## the crate, but the driver calls the Sheriff and you're wanted).
func _resolve_rob(peer: int, shops: Array, roll: float) -> String:
	var choices: Array = []
	for shop in shops:
		var st: Dictionary = stock.get(shop, {})
		for item in st:
			if int(st[item]) > 0:
				choices.append([shop, item])
	if choices.is_empty():
		_toast_to(peer, "This truck is empty. The trucks load up again at 4:00.")
		return "empty"
	var pick: Array = choices[int(roll * 997.0) % choices.size()]
	var s2: Dictionary = stock[pick[0]]
	var item: String = pick[1]
	var qty := Defs.steal_bundle(item, int(s2[item]))
	var odds := steal_odds(peer)
	_steal_heat[peer] = float(_steal_heat.get(peer, 0.0)) + 1.0
	s2[item] = int(s2[item]) - qty
	var food: bool = Defs.ITEMS[item].kind == "food"
	_set_carry(peer, ("food:%s:3" % item) if food else ("goods:%s:%d" % [item, qty]))
	_mark("stock")
	var what := "%s %s" % ["a" if food or qty == 1 else str(qty), Defs.item_name(item).to_lower()]
	if roll < odds:
		_toast_to(peer, "You grabbed %s off the truck. Nobody saw a thing... load it up and drive!" % what)
		return "clean"
	_toast_to(peer, "You grabbed %s, but the driver saw you! The Sheriff is on the way - get out of here!" % what)
	add_wanted(peer, 1 if is_night() else 2, "robbing a Pinecrest Freight truck")
	return "seen"


## ------------------------------------------------------------------ walk-in shops (host)
func unpaid_total(peer: int, shop: String = "") -> int:
	var t := 0
	for e in unpaid.get(peer, []):
		if shop == "" or e.shop == shop:
			t += int(e.cost)
	return t


func _send_unpaid(peer: int) -> void:
	if peer == Net.my_id() or not Net.is_online():
		unpaid_changed.emit()
	else:
		_sync_unpaid.rpc_id(peer, unpaid.get(peer, []))


@rpc("authority", "call_remote", "reliable")
func _sync_unpaid(list: Variant) -> void:
	var me := Net.my_id()
	var clean: Array = []
	if list is Array:
		for e in list:
			if e is Dictionary and Defs.SHOPS.has(e.get("shop", "")) and Defs.ITEMS.has(e.get("item", "")):
				clean.append({"shop": e.shop, "item": e.item, "qty": int(e.get("qty", 1)), "cost": int(e.get("cost", 0))})
	unpaid[me] = clean
	unpaid_changed.emit()


func _in_store(peer: int, shop: String) -> bool:
	var pn := _player_node(peer)
	return pn != null and StoreInteriors.room_of(pn.global_position) == shop


## Took something off a shelf: it's in your hands, on the shop's tab until you pay.
func _shelf_take(peer: int, shop: String, item: String) -> void:
	if not Defs.SHOPS.has(shop) or not Defs.SHOPS[shop].get("sells", []).has(item):
		return
	if carry.has(peer):
		_toast_to(peer, "Your hands are full!")
		return
	var left := stock_left(shop, item)
	if left <= 0:
		_toast_to(peer, "Sold out! Fresh stock arrives at 4:00.")
		return
	var food: bool = Defs.ITEMS[item].kind == "food"
	var qty := 1 if food else Defs.steal_bundle(item, left)
	(stock[shop] as Dictionary)[item] = left - qty
	_mark("stock")
	var cost := int(Defs.ITEMS[item].buy) * (1 if food else qty)
	if not unpaid.has(peer):
		unpaid[peer] = []
	(unpaid[peer] as Array).append({"shop": shop, "item": item, "qty": qty, "cost": cost})
	_set_carry(peer, ("food:%s:3" % item) if food else ("goods:%s:%d" % [item, qty]))
	_send_unpaid(peer)


func _shelf_return(peer: int, shop: String, item: String) -> void:
	var held := String(carry.get(peer, ""))
	if not (held.begins_with("goods:%s:" % item) or held.begins_with("food:%s:" % item)):
		return
	var list: Array = unpaid.get(peer, [])
	for i in list.size():
		if list[i].shop == shop and list[i].item == item:
			(stock[shop] as Dictionary)[item] = stock_left(shop, item) + int(list[i].qty)
			list.remove_at(i)
			_set_carry(peer, "")
			_mark("stock")
			_send_unpaid(peer)
			return


func _pay(peer: int, shop: String) -> void:
	var owed := unpaid_total(peer, shop)
	if owed <= 0:
		return
	if wallet < owed:
		_toast_to(peer, "The ranch can't afford that (%s). Put something back, or..." % Defs.money(owed))
		return
	wallet -= owed
	unpaid[peer] = (unpaid.get(peer, []) as Array).filter(func(e: Dictionary) -> bool: return e.shop != shop)
	_toast_to(peer, "Paid %s. Thank you, come again!" % Defs.money(owed))
	_mark("econ")
	_send_unpaid(peer)


## Out the door: anything unpaid is shoplifting (the clerk may or may not notice).
func _leave_store(peer: int, shop: String, roll: float) -> String:
	var owed := unpaid_total(peer, shop)
	if owed <= 0:
		return "paid"
	unpaid[peer] = (unpaid.get(peer, []) as Array).filter(func(e: Dictionary) -> bool: return e.shop != shop)
	_send_unpaid(peer)
	var odds := steal_odds(peer)
	_steal_heat[peer] = float(_steal_heat.get(peer, 0.0)) + 1.0
	if roll < odds:
		_toast_to(peer, "You walked out without paying (%s)... nobody noticed. Yet." % Defs.money(owed))
		return "clean"
	_toast_to(peer, "%s: \"HEY! You didn't pay for that!\"" % String((StoreInteriors.STYLE.get(shop, {}) as Dictionary).get("clerk", "The shopkeeper")))
	add_wanted(peer, 1, "shoplifting at %s" % Defs.SHOPS[shop].name)
	return "seen"


## ------------------------------------------------------------------ backpacks (host)
func backpack_cap(peer: int) -> int:
	var cap := int((backpacks.get(peer, {}) as Dictionary).get("cap", 0))
	return maxi(cap, Defs.FULL_BACKPACK_START) if ItemsExt.ON else cap   # --- items seat --- everyone has six pockets from the start


func backpack_items(peer: int) -> Array:
	return (backpacks.get(peer, {}) as Dictionary).get("items", [])


func _send_backpack(peer: int) -> void:
	var bp: Dictionary = backpacks.get(peer, {"cap": 0, "items": []})
	if Net.is_online():
		_sync_backpack.rpc(peer, int(bp.cap), bp.items)
	backpack_changed.emit(peer)


@rpc("authority", "call_remote", "reliable")
func _sync_backpack(peer: int, cap: int, items: Variant) -> void:
	var clean: Array = []
	if items is Array:
		for it in items:
			if it is String and Defs.stashable(it) and clean.size() < 12:   # --- items seat --- up to 12 slots now
				clean.append(it)
	if cap <= 0:
		backpacks.erase(peer)
	else:
		backpacks[peer] = {"cap": clampi(cap, 0, 12), "items": clean}
	backpack_changed.emit(peer)


func _buy_backpack(peer: int, cap: int) -> void:
	if ItemsExt.ON:   # --- items seat --- the shop sells 9 and 12 slots (six come with every player)
		if not (cap in Defs.FULL_BACKPACK_SIZES):
			return
	elif cap != 3 and cap != 6:
		return
	if backpack_cap(peer) >= cap:
		return
	var price := Defs.backpack_price(cap)
	if wallet < price:
		_toast_to(peer, "Not enough money (%s needed)." % Defs.money(price))
		return
	wallet -= price
	var items := backpack_items(peer)
	backpacks[peer] = {"cap": cap, "items": items}
	_toast_to(peer, "New backpack! Z puts what you hold inside. 1 to 6 take a thing out again, I shows everything you have.")
	_mark("econ")
	_send_backpack(peer)


func _stash(peer: int) -> void:
	var held := String(carry.get(peer, ""))
	var cap := backpack_cap(peer)
	if cap <= 0:
		_toast_to(peer, "You need a backpack for that (Cozy Threads sells them).")
		return
	if not seat_of(peer).is_empty():
		_toast_to(peer, "Get out of the vehicle to use your backpack.")
		return
	if held == "":
		var items := backpack_items(peer)
		if items.is_empty():
			_toast_to(peer, "Your backpack is empty.")
			return
		_set_carry(peer, String(items.pop_back()))
		_send_backpack(peer)
		return
	if not Defs.stashable(held):
		_toast_to(peer, "That won't fit in a backpack!")
		return
	if ItemsExt.ON and held.begins_with("item:") and ItemsExt.stash_small(peer):   # --- items seat --- small things stack (12 eggs in one slot)
		return
	if backpack_items(peer).size() >= cap:
		_toast_to(peer, "Your backpack is full (%d/%d)." % [cap, cap])
		return
	if not backpacks.has(peer):   # --- items seat --- the six pockets everyone has
		backpacks[peer] = {"cap": cap, "items": []}
	(backpacks[peer].items as Array).append(held)
	_set_carry(peer, "")
	_send_backpack(peer)


## Takes ONE chosen thing out of the backpack (number keys / the inventory card). What the
## player was holding takes its place in the backpack.
func _stash_take(peer: int, slot: int) -> void:
	var items := backpack_items(peer)
	if slot < 0 or slot >= items.size():
		return
	if not seat_of(peer).is_empty():
		_toast_to(peer, "Get out of the vehicle to use your backpack.")
		return
	var held := String(carry.get(peer, ""))
	if held != "" and not Defs.stashable(held):
		_toast_to(peer, "Put down what you are holding first (X).")
		return
	var out := String(items[slot])
	if held == "":
		items.remove_at(slot)
	else:
		items[slot] = held
	_set_carry(peer, out)
	_send_backpack(peer)


## A player (re)joined: give them back the backpack they had (by name).
func restore_backpack(peer: int) -> void:
	var nm := Net.player_name(peer)
	if _bp_by_name.has(nm) and not backpacks.has(peer):
		backpacks[peer] = _bp_by_name[nm]
		_bp_by_name.erase(nm)
	for p in backpacks:
		if Net.is_online() and peer != Net.my_id():
			var bp: Dictionary = backpacks[p]
			_sync_backpack.rpc_id(peer, p, int(bp.cap), bp.items)
	if backpacks.has(peer):
		_send_backpack(peer)


## ------------------------------------------------------------------ the Sheriff (host)
func wanted_stars(peer: int) -> int:
	return int(wanted.get(peer, 0))


## A crime was seen: wanted stars go up (a second crime while wanted adds a star).
func add_wanted(peer: int, stars: int, why: String) -> void:
	var cur := wanted_stars(peer)
	var nw := clampi(maxi(stars, cur + 1) if cur > 0 else stars, 1, Defs.MAX_WANTED)
	wanted[peer] = nw
	wanted_lost.erase(peer)
	_announce("SHERIFF: %s is wanted for %s! (%d star%s)" % [Net.player_name(peer), why, nw, "" if nw == 1 else "s"])
	_big_to(peer, "WANTED!", "Police cars are coming. Get far away and stay out of sight to lose them.")
	_send_wanted()


## The chase is over: busted (fine + the loot is confiscated) or the police lost you.
func end_wanted(peer: int, busted: bool, took_loaded: bool = false) -> void:
	if not wanted.has(peer):
		return
	var stars := wanted_stars(peer)
	wanted.erase(peer)
	wanted_lost.erase(peer)
	if busted:
		var fine := Defs.bust_fine(stars)
		if wallet >= fine:
			wallet -= fine
		else:
			loan += fine - wallet
			wallet = 0
		var held := String(carry.get(peer, ""))
		var took := held.begins_with("goods:") or held.begins_with("food:")
		if took:
			_set_carry(peer, "")
		took = took or took_loaded
		_announce("BUSTED! The Sheriff caught %s. The ranch pays a %s fine." % [Net.player_name(peer), Defs.money(fine)])
		_big_to(peer, "BUSTED!", "%s fine%s" % [Defs.money(fine), ", and the Sheriff took the loot" if took else ""])
		if peer == Net.my_id():
			_local_caught()
		elif Net.is_online():
			_caught.rpc_id(peer)
		_mark("econ")
	else:
		_announce("%s got away from the Sheriff!" % Net.player_name(peer))
		_big_to(peer, "LOST THEM!", "The Sheriff gave up the chase. The loot is yours.")
	_send_wanted()


## Police far away: the stars blink (the escape clock runs in the Heist node).
func set_wanted_lost(peer: int, lost: bool) -> void:
	if not wanted.has(peer) or bool(wanted_lost.get(peer, false)) == lost:
		return
	if lost:
		wanted_lost[peer] = true
	else:
		wanted_lost.erase(peer)
	_send_wanted()


func _send_wanted() -> void:
	if Net.is_online():
		_sync_wanted.rpc(wanted, wanted_lost)
	wanted_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_wanted(w: Variant, lost: Variant) -> void:
	wanted = {}
	wanted_lost = {}
	if w is Dictionary:
		for k in w:
			if typeof(k) == TYPE_INT:
				wanted[k] = clampi(int(w[k]), 1, Defs.MAX_WANTED)
	if lost is Dictionary:
		for k in lost:
			if typeof(k) == TYPE_INT and wanted.has(k):
				wanted_lost[k] = true
	wanted_changed.emit()


func _big_to(peer: int, title: String, sub: String) -> void:
	if peer == Net.my_id() or not Net.is_online():
		Events.big_message.emit(title, sub)
	else:
		_big.rpc_id(peer, title, sub)


@rpc("authority", "call_remote", "reliable")
func _big(title: String, sub: String) -> void:
	Events.big_message.emit(title.substr(0, 40), sub.substr(0, 160))


@rpc("authority", "call_remote", "reliable")
func _caught() -> void:
	_local_caught()


## The sheriff tackles you: pulled out of your car, a little ragdoll flop and dizzy stars.
func _local_caught() -> void:
	var p := get_tree().get_first_node_in_group("local_player")
	if p == null or not p.has_method("start_ragdoll_local"):
		return
	if p.seat_vehicle and is_instance_valid(p.seat_vehicle):
		request("exit_vehicle", [String(p.seat_vehicle.name)])
		await get_tree().create_timer(0.5).timeout
		if not is_instance_valid(p):
			return
	if p.state == "walk" and not p.seat_vehicle:
		var back: Vector3 = (p as Node3D).global_transform.basis.z
		p.start_ragdoll_local(back * 4.0 + Vector3(0, 3.0, 0), back * 60.0)


@rpc("authority", "call_remote", "reliable")
func _fish_caught(fish: String) -> void:
	if Defs.ITEMS.has(fish):
		fish_caught.emit(fish)


@rpc("authority", "call_remote", "reliable")
func _eat(food: int, energy: int) -> void:
	_local_eat(food, energy)


func _local_eat(food: int, energy: int) -> void:
	var p := get_tree().get_first_node_in_group("local_player")
	if p and p.has_method("eat"):
		p.eat(food, energy)


@rpc("authority", "call_remote", "reliable")
func _wake_up(d: int, m: float) -> void:
	day = d
	minutes = m
	sleeping.clear()
	var p := get_tree().get_first_node_in_group("local_player")
	if p and p.has_method("wake_up"):
		p.wake_up()
	Events.big_message.emit("Good morning!", "Winter day %d" % day)


# ======================================================================== requests
## Call from any peer. Runs locally on the host, otherwise is sent to the host.
func request(action: String, args: Array = []) -> void:
	if multiplayer.is_server():
		_handle(Net.my_id(), action, args)
	else:
		_req.rpc_id(1, action, args)


@rpc("any_peer", "call_remote", "reliable")
func _req(action: Variant, args: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not Net.players.has(sender):
		return
	if typeof(action) != TYPE_STRING or typeof(args) != TYPE_ARRAY or (args as Array).size() > 8:
		return
	if (action as String).length() > 48 or not _args_plain(args):
		return
	if not _rate_ok(sender):
		return
	_handle(sender, action, args)


## (netperf) A request from another PC may only carry plain values: yes/no, whole numbers, finite
## numbers, short texts and finite positions. Lists, dictionaries, objects and endless texts never
## reach a handler - so no handler (old ones or a feature seat's) can be fed one by a broken client.
func _args_plain(args: Array) -> bool:
	for a: Variant in args:
		match typeof(a):
			TYPE_BOOL, TYPE_INT:
				pass
			TYPE_FLOAT:
				if not is_finite(a):
					return false
			TYPE_STRING, TYPE_STRING_NAME:
				if String(a).length() > 256:
					return false
			TYPE_VECTOR2:
				if not (a as Vector2).is_finite():
					return false
			TYPE_VECTOR3:
				if not (a as Vector3).is_finite():
					return false
			_:
				return false
	return true


func _rate_ok(peer: int) -> bool:
	var now := Time.get_ticks_msec()
	var r: Array = _rate.get(peer, [now, 0])
	if now - int(r[0]) > 1000:
		r = [now, 0]
	r[1] = int(r[1]) + 1
	_rate[peer] = r
	return int(r[1]) <= 30


func _int_arg(args: Array, i: int, lo: int, hi: int) -> int:
	if i >= args.size() or typeof(args[i]) != TYPE_INT:
		return lo - 1
	var v: int = args[i]
	return v if v >= lo and v <= hi else lo - 1


## (netperf) Like _int_arg for numbers with a fraction: a finite number between lo and hi, or
## lo - 1.0 when it is missing, not a number or out of range. Whole numbers are accepted too.
func _float_arg(args: Array, i: int, lo: float, hi: float) -> float:
	if i >= args.size() or (typeof(args[i]) != TYPE_FLOAT and typeof(args[i]) != TYPE_INT):
		return lo - 1.0
	var v := float(args[i])
	return v if is_finite(v) and v >= lo and v <= hi else lo - 1.0


func _str_arg(args: Array, i: int) -> String:
	if i >= args.size() or typeof(args[i]) != TYPE_STRING:
		return ""
	return (args[i] as String).substr(0, 32)


func _handle(peer: int, action: String, args: Array) -> void:
	if Ext.handle(peer, action, args):
		return
	match action:
		"till":
			var i := _int_arg(args, 0, 0, PLOT_COUNT - 1)
			if i >= 0 and not plots[i].t and not StartExt.overgrown(i):   # --- start seat --- (bramble first)
				plots[i].t = true
				_add_xp(1)
				_mark("plot", i)
				_mark("econ")
		"plant":
			var i := _int_arg(args, 0, 0, PLOT_COUNT - 1)
			var seed := _str_arg(args, 1)
			if i < 0 or not Defs.ITEMS.has(seed) or Defs.ITEMS[seed].kind != "seed":
				return
			if not plots[i].t or plots[i].c != "":
				return
			if i >= TREE_LOT_FIRST and Defs.ITEMS[seed].crop != "xmas_tree":
				_toast_to(peer, "The tree lot is only for pine saplings.")
				return
			if int(inventory.get(seed, 0)) <= 0:
				_toast_to(peer, "No %s left in the ranch storage. Buy more at Holly's General & Seed." % Defs.plural_name(seed))
				return
			inventory[seed] = int(inventory[seed]) - 1
			StoryExt.note("planted", seed, 1, peer)   # --- story seat ---
			plots[i] = {"t": true, "c": Defs.ITEMS[seed].crop, "s": 0, "g": 0.0, "w": Defs.ITEMS[seed].crop == "xmas_tree"}
			_add_xp(1)
			_mark("plot", i)
			_mark("econ")
		"water":
			var i := _int_arg(args, 0, 0, PLOT_COUNT - 1)
			if i >= 0 and plots[i].c != "" and plots[i].s < 3 and not plots[i].w:
				plots[i].w = true
				_mark("plot", i)
		"harvest":
			var i := _int_arg(args, 0, 0, PLOT_COUNT - 1)
			if i < 0 or plots[i].c == "" or plots[i].s < 3:
				return
			var crop: Dictionary = Defs.CROPS[plots[i].c]
			if crop.get("carry", false):
				if carry.has(peer):
					_toast_to(peer, "Your hands are full! Load what you're carrying into a vehicle (E) or drop it (X) first.")
					return
				_set_carry(peer, crop.item)
			else:
				inventory[crop.item] = int(inventory.get(crop.item, 0)) + int(crop.yield)
				_toast_to(peer, "+%s (in the ranch storage)" % Defs.count_text(crop.item, int(crop.yield)))
			plots[i] = {"t": true, "c": "", "s": 0, "g": 0.0, "w": false}
			_add_xp(int(crop.xp))
			_mark("plot", i)
			_mark("econ")
		"feed":
			var pen := _str_arg(args, 0)
			if not pen_ids().has(pen):
				return
			if int(inventory.get("feed", 0)) <= 0:
				_toast_to(peer, "No animal feed in the ranch storage. Buy a crate at Bramble Livestock & Feed and bring it home.")
				return
			if troughs.get(pen, 0.0) > abs_hours() + 6.0:
				_toast_to(peer, "The %s trough is still full." % pen_name(pen))
				return
			inventory.feed = int(inventory.feed) - 1
			troughs[pen] = abs_hours() + 24.0
			_add_xp(2)
			_toast_to(peer, "Filled the %s trough (lasts a day)." % pen_name(pen))
			_mark("animals")
			_mark("econ")
		"collect":
			var id := _int_arg(args, 0, 1, 1 << 30)
			for a in animals:
				if int(a.id) == id:
					# (check) a cow that a player is milking by hand is theirs until they finish: a second
					# player pressing E on her must not take the milk away from under the milker's hands
					var milker := int(FarmExt.milk.get(id, 0))
					if milker != 0 and milker != peer:
						_toast_to(peer, "%s is milking her by hand right now." % Net.player_name(milker))
						return
					var def: Dictionary = Defs.animal(String(a.type))
					var prod := String(def.product)
					if prod == "" or not a.ready or FarmHouses.house_of(a) == "":   # --- farm seat --- only at home
						# nothing to collect: E pets the animal instead
						_pet_animal(peer, a, def)
						return
					var got := clampi(int(def.get("yield", 1)), 1, 20)
					a.ready = false
					a.next = abs_hours() + float(def.every_h)
					_add_xp(3)
					FarmExt.hand_out(peer, prod, got)   # --- farm seat --- into the hands (items), else the storage
					_mark("animals")
					_mark("econ")
					return
		"buy":
			var shop := _str_arg(args, 0)
			var item := _str_arg(args, 1)
			var qty := _int_arg(args, 2, 1, 50)
			if not Defs.SHOPS.has(shop) or qty < 1 or not Defs.SHOPS[shop].get("sells", []).has(item):
				return
			var cost: int = int(Defs.ITEMS[item].buy) * qty
			if wallet < cost:
				_toast_to(peer, "Not enough money (%s needed)." % Defs.money(cost))
				return
			if carry.has(peer):
				_toast_to(peer, "Your hands are full! Load what you're carrying into a vehicle (E) or drop it (X) first.")
				return
			var left := stock_left(shop, item)
			var need := 1 if Defs.ITEMS[item].kind == "food" else qty
			if left < need:
				_toast_to(peer, "Sold out! Fresh stock arrives at 4:00." if left == 0 else "Only %d left today." % left)
				return
			(stock[shop] as Dictionary)[item] = left - need
			_mark("stock")
			if Defs.ITEMS[item].kind == "food":
				cost = int(Defs.ITEMS[item].buy)
				wallet -= cost
				_set_carry(peer, "food:%s:3" % item)
				_toast_to(peer, "Here's your %s! Left mouse = take a bite (3 bites)." % Defs.item_name(item).to_lower())
			else:
				wallet -= cost
				_set_carry(peer, "goods:%s:%d" % [item, qty])
				StoryExt.note("bought", item, qty, peer)   # --- story seat ---
				_toast_to(peer, "Bought %s. Carry it to a vehicle (E) and unload it at the ranch storage." % Defs.crate_text("goods:%s:%d" % [item, qty]))
			_mark("econ")
		"sell_all":
			var shop := _str_arg(args, 0)
			if not Defs.SHOPS.has(shop):
				return
			if shop != "stand":
				_toast_to(peer, "Bring your produce in crates: load it at the ranch storage, drive here, then sell it.")
				return
			var price_k: float = BuildExt.shop_price(shop, float(Defs.SHOPS[shop].get("price", 1.0)))
			var total := 0
			var n := 0
			for item in Defs.SHOPS[shop].get("buys", []):
				if item == "xmas_tree":
					continue
				var c := int(inventory.get(item, 0))
				if c > 0:
					total += int(round(c * int(Defs.ITEMS[item].sell) * price_k))
					n += c
					inventory[item] = 0
					StoryExt.note("sold", item, c, peer)   # --- story seat --- "the first eggs sold", ranch earnings
			if n == 0:
				_toast_to(peer, "Nothing to sell here right now.")
				return
			wallet += total
			_add_xp(maxi(1, n))
			_announce("%s sold %d items for %s" % [Net.player_name(peer), n, Defs.money(total)])
			_mark("econ")
		"sell_carried":
			var shop := _str_arg(args, 0)
			var item: String = carry.get(peer, "")
			if item.begins_with("goods:"):
				var gs := Defs.parse_goods(item)
				if gs[0] == "" or not Defs.SHOPS.has(shop):
					return
				if not Defs.SHOPS[shop].get("buys", []).has(gs[0]):
					_toast_to(peer, "%s doesn't buy %s. Put it into the ranch storage instead." % [Defs.SHOPS[shop].name, Defs.plural_name(gs[0])])
					return
				var gv := int(round(int(gs[1]) * int(Defs.ITEMS[gs[0]].sell) * BuildExt.shop_price(shop, float(Defs.SHOPS[shop].get("price", 1.0)))))
				_set_carry(peer, "")
				wallet += gv
				StoryExt.note("sold", String(gs[0]), int(gs[1]), peer)   # --- story seat ---
				_add_xp(maxi(1, int(gs[1]) / 2))
				_announce("%s sold %s for %s" % [Net.player_name(peer), Defs.crate_text(item), Defs.money(gv)])
				_mark("econ")
				return
			if item == "" or not Defs.SHOPS.has(shop) or not Defs.SHOPS[shop].get("buys", []).has(item):
				return
			_set_carry(peer, "")
			var iv := int(round(int(Defs.ITEMS[item].sell) * BuildExt.shop_price(shop, float(Defs.SHOPS[shop].get("price", 1.0)))))
			wallet += iv
			StoryExt.note("sold", item, 1, peer)   # --- story seat ---
			_add_xp(5)
			_announce("%s sold %s for %s" % [Net.player_name(peer), Defs.crate_text(item), Defs.money(iv)])
			_mark("econ")
		"buy_animal":
			var type := _str_arg(args, 0)
			if not Defs.ANIMALS.has(type):
				return
			# --- farm seat --- a bought animal waits in the market yard until somebody brings it home (8.2)
			var why := FarmExt.buy_reason(type)
			if why != "":
				_toast_to(peer, why)
				return
			var cost: int = int(Defs.animal(type).buy)
			if wallet < cost:
				_toast_to(peer, "Not enough money (%s needed)." % Defs.money(cost))
				return
			wallet -= cost
			var bought := _add_animal(type)
			bought["at"] = "market"
			FarmExt.bought(peer, type)
			_mark("animals")
			_mark("econ")
		"name_animal":
			var nid := _int_arg(args, 0, 1, 1 << 30)
			var new_name := clean_animal_name(_str_arg(args, 1))
			if new_name == "":
				return
			for a in animals:
				if int(a.id) == nid:
					var old := animal_label(a)
					a["name"] = new_name
					_announce("%s named %s %s." % [Net.player_name(peer), old, new_name])
					_mark("animals")
					return
		"sell_pigs", "sell_grown":
			var total := 0
			var keep: Array = []
			for a in animals:
				var sd: Dictionary = Defs.animal(String(a.type))
				if sd.has("grow_days") and a.grown and not is_same(a.get("keeps"), true):   # --- farm seat --- "Keeps" stay
					total += animal_value(a)
				else:
					keep.append(a)
			if total == 0:
				_toast_to(peer, "No fully grown %s to sell yet." % Defs.grown_names_text())
				return
			animals = keep
			wallet += total
			_add_xp(15)
			_announce("Sold grown animals for %s" % Defs.money(total))
			_mark("animals")
			_mark("econ")
		"buy_vehicle":
			var type := _str_arg(args, 0)
			var color := _str_arg(args, 1)
			if not Defs.VEHICLES.has(type) or not Color.html_is_valid(color):
				return
			var cost: int = int(Defs.VEHICLES[type].price)
			var need_rank: int = int(Defs.RANK_REQ.get(type, 1))
			if rank() < need_rank and not sandbox:
				_toast_to(peer, "The %s unlocks at ranch rank %d (you're rank %d). Earn XP by farming, selling and doing holiday jobs!" % [Defs.VEHICLES[type].name, need_rank, rank()])
				return
			if wallet < cost:
				_toast_to(peer, "Not enough money (%s needed)." % Defs.money(cost))
				return
			if vehicles.size() >= 24:
				_toast_to(peer, "The ranch can't park more vehicles.")
				return
			wallet -= cost
			var spot := _free_lot_spot()
			var v := _add_vehicle(type, color, spot, 0.0)
			if Net.is_online():
				_spawn_vehicle.rpc(v)
			vehicles_changed.emit()
			_add_xp(10)
			_announce("%s bought a %s!" % [Net.player_name(peer), Defs.VEHICLES[type].name])
			_mark("econ")
		"refuel":
			var vname := _str_arg(args, 0)
			for v in vehicles:
				if v.name == vname:
					var missing: float = 1.0 - float(v.get("fuel", 1.0))
					var cost := int(missing * 6000.0)
					if cost <= 0:
						_toast_to(peer, "Tank is already full.")
						return
					if wallet < cost:
						_toast_to(peer, "Not enough money for fuel.")
						return
					wallet -= cost
					v.fuel = 1.0
					_set_fuel_all(vname, 1.0)
					_toast_to(peer, "Filled up for %s" % Defs.money(cost))
					_mark("econ")
					return
		"fuel_report":
			# the driver reports fuel level (owner-authoritative vehicle)
			var vname := _str_arg(args, 0)
			if args.size() < 2 or typeof(args[1]) != TYPE_FLOAT or not is_finite(args[1]):
				return
			for v in vehicles:
				if v.name == vname and seats.has(vname) and int(seats[vname][0]) == peer:
					v.fuel = clampf(args[1], 0.0, 1.0)
					_set_fuel_all(vname, float(v.fuel))
		"pay_loan":
			var amount := _int_arg(args, 0, 1, 100000000)
			if amount < 1 or loan <= 0:
				return
			amount = mini(amount, loan)
			if wallet < amount:
				_toast_to(peer, "Not enough money.")
				return
			wallet -= amount
			loan -= amount
			_add_xp(amount / 10000)
			_announce("%s paid %s off the ranch loan. Left: %s" % [Net.player_name(peer), Defs.money(amount), Defs.money(loan)])
			_mark("econ")
		"enter_vehicle":
			# validation: you must be standing near the vehicle (stale or forged requests)
			var ev_p := _player_node(peer)
			var ev_v := _vehicle_node(_str_arg(args, 0))
			if ev_p and ev_v and ev_p.global_position.distance_to(ev_v.global_position) > 15.0:
				_toast_to(peer, "Get closer to the vehicle first.")
				return
			_handle_enter(peer, _str_arg(args, 0))
		"exit_vehicle":
			var vname := _str_arg(args, 0)
			sleeping.erase(peer)   # --- start seat --- a nap in a car ends when you get out
			if seats.has(vname):
				var arr: Array = seats[vname]
				for i in arr.size():
					if int(arr[i]) == peer:
						arr[i] = 0
				_broadcast_seats(vname)
		"drop_carry":
			# --- items seat --- X sets the thing down in the world (it used to vanish)
			if carry.has(peer):
				if not (ItemsExt.ON and (ItemsExt.drop(peer) or not ItemsExt.held(peer).is_empty())):
					_set_carry(peer, "")
		"load_cargo":
			var vname := _str_arg(args, 0)
			var held: String = carry.get(peer, "")
			if not _vehicle_exists(vname) or not (held == "xmas_tree" or held.begins_with("goods:")):
				return
			var lc_p := _player_node(peer)
			var lc_v := _vehicle_node(vname)
			if lc_p and lc_v and lc_p.global_position.distance_to(lc_v.global_position) > 15.0:
				return   # validation: too far from the vehicle
			if cargo_used(vname) >= _cargo_cap(vname):
				_toast_to(peer, "It's full! (%d/%d) A bigger vehicle carries more." % [cargo_used(vname), _cargo_cap(vname)])
				return
			_set_carry(peer, "")
			if held == "xmas_tree":
				cargo[vname] = int(cargo.get(vname, 0)) + 1
				_broadcast_cargo(vname)
			else:
				if not goods.has(vname):
					goods[vname] = []
				(goods[vname] as Array).append(held)
				_broadcast_goods(vname)
		"unload_cargo":
			var vname := _str_arg(args, 0)
			var uc_p := _player_node(peer)
			var uc_v := _vehicle_node(vname)
			if uc_p and uc_v and uc_p.global_position.distance_to(uc_v.global_position) > 15.0:
				return   # validation: too far from the vehicle
			if _vehicle_exists(vname) and int(cargo.get(vname, 0)) <= 0 and not carry.has(peer) and (goods.get(vname, []) as Array).size() > 0:
				_set_carry(peer, (goods[vname] as Array).pop_back())
				_broadcast_goods(vname)
				return
			if not _vehicle_exists(vname) or int(cargo.get(vname, 0)) <= 0 or carry.has(peer):
				return
			cargo[vname] = int(cargo[vname]) - 1
			_set_carry(peer, "xmas_tree")
			_broadcast_cargo(vname)
		"shelf_take":
			var s1 := _str_arg(args, 0)
			if _in_store(peer, s1):
				_shelf_take(peer, s1, _str_arg(args, 1))
		"shelf_return":
			var s2 := _str_arg(args, 0)
			if _in_store(peer, s2):
				_shelf_return(peer, s2, _str_arg(args, 1))
		"pay":
			var s3 := _str_arg(args, 0)
			if _in_store(peer, s3):
				_pay(peer, s3)
		"leave_store":
			var s4 := _str_arg(args, 0)
			if Defs.SHOPS.has(s4):
				_leave_store(peer, s4, randf())
		"buy_backpack":
			_buy_backpack(peer, _int_arg(args, 0, 3, 12))   # --- items seat --- 9 and 12 slots
		"stash":
			_stash(peer)
		"stash_take":
			_stash_take(peer, _int_arg(args, 0, 0, 11))   # --- items seat --- up to 12 slots
		"rob_truck":
			var ti := _int_arg(args, 0, 0, Defs.CARGO_TRUCKS.size() - 1)
			var pn3 := _player_node(peer)
			var heist := get_tree().get_first_node_in_group("heist")
			if ti < 0 or pn3 == null or heist == null:
				return
			if carry.has(peer):
				_toast_to(peer, "Your hands are full! Drop what you're carrying (X) first.")
				return
			if not heist.can_rob(ti, pn3.global_position):
				_toast_to(peer, "Get to the back doors of a stopped truck (block the road with your car, or catch it on a delivery stop).")
				return
			var res := _resolve_rob(peer, Defs.CARGO_TRUCKS[ti], randf())
			heist.robbed(ti, res, peer)
		"store_carry":
			# a crate carried by hand into the ranch barn
			var held2: String = carry.get(peer, "")
			var pn2 := _player_node(peer)
			if not held2.begins_with("goods:") or pn2 == null or pn2.global_position.distance_to(MapBuilder.STORAGE_POS) > 10.0:
				return
			var n2 := _store_bundle(held2)
			_set_carry(peer, "")
			_toast_to(peer, "Put %s into the ranch storage." % Defs.crate_text(held2))
			if n2 > 0:
				_mark("econ")
		"unload_storage":
			var vname := _str_arg(args, 0)
			var vn := _vehicle_node(vname)
			var arr2: Array = goods.get(vname, [])
			if ItemsExt.ON and vn != null and vn.global_position.distance_to(MapBuilder.STORAGE_POS) <= 16.0:   # --- items seat --- loose planks, stone, feed ... on the bed go in too
				var loose := ItemsExt.bed_to_storage(vname)
				if loose > 0:
					_toast_to(peer, "Unloaded %d thing%s from the bed into the ranch storage." % [loose, "" if loose == 1 else "s"])
			if vn == null or arr2.is_empty() or vn.global_position.distance_to(MapBuilder.STORAGE_POS) > 16.0:
				return
			var crates := arr2.size()
			for b in arr2:
				_store_bundle(b)
			goods[vname] = []
			_broadcast_goods(vname)
			_toast_to(peer, "Unloaded %d crate%s into the ranch storage." % [crates, "" if crates == 1 else "s"])
			_mark("econ")
		"load_produce":
			# pack produce from storage into crates for the trip to market
			var vname := _str_arg(args, 0)
			var vn2 := _vehicle_node(vname)
			if vn2 == null or vn2.global_position.distance_to(MapBuilder.STORAGE_POS) > 16.0:
				return
			var room := _cargo_cap(vname) - cargo_used(vname)
			var packed := 0
			if not goods.has(vname):
				goods[vname] = []
			for item in Defs.ITEMS:
				var kind: String = Defs.ITEMS[item].kind
				if not (kind in ["produce", "fish"]) or item == "xmas_tree":
					continue
				while room > 0 and int(inventory.get(item, 0)) > 0:
					var q := mini(Defs.CRATE_UNITS, int(inventory[item]))
					inventory[item] = int(inventory[item]) - q
					(goods[vname] as Array).append("goods:%s:%d" % [item, q])
					room -= 1
					packed += 1
			if packed == 0:
				_toast_to(peer, "Nothing to pack (or no room). Grow, collect or catch something first!")
				return
			_broadcast_goods(vname)
			_toast_to(peer, "Packed %d crate%s. Drive them to a store that buys them!" % [packed, "" if packed == 1 else "s"])
			_mark("econ")
		"sell_cargo":
			# sell the crates of every ranch vehicle parked at this store
			var shop2 := _str_arg(args, 0)
			if not Defs.SHOPS.has(shop2) or not MapBuilder.SHOP_SPOTS.has(shop2):
				return
			var sp: Array = MapBuilder.SHOP_SPOTS[shop2]
			var spot := Vector3(sp[0], 0, sp[1])
			var buys: Array = Defs.SHOPS[shop2].get("buys", [])
			var earned := 0
			var sold := 0
			for vv in vehicles:
				var vname2: String = vv.name
				var arr3: Array = goods.get(vname2, [])
				if arr3.is_empty():
					continue
				var vn3 := _vehicle_node(vname2)
				if vn3 == null or Vector2(vn3.global_position.x, vn3.global_position.z).distance_to(Vector2(spot.x, spot.z)) > 35.0:
					continue
				var keep: Array = []
				for b in arr3:
					var g3 := Defs.parse_goods(b)
					if g3[0] != "" and buys.has(g3[0]):
						earned += int(g3[1]) * int(Defs.ITEMS[g3[0]].sell)
						sold += 1
					else:
						keep.append(b)
				goods[vname2] = keep
				_broadcast_goods(vname2)
			if sold == 0:
				_toast_to(peer, "No crates this store buys in vehicles parked outside. It buys: %s" % ", ".join(buys.map(func(i: String) -> String: return Defs.item_name(i).to_lower())))
				return
			wallet += earned
			_add_xp(sold * 2)
			_announce("%s sold %d crate%s at %s for %s" % [Net.player_name(peer), sold, "" if sold == 1 else "s", Defs.SHOPS[shop2].name, Defs.money(earned)])
			_mark("econ")
		"eat_bite":
			var held3: String = carry.get(peer, "")
			var fp := held3.split(":")
			if fp.size() != 3 or fp[0] != "food" or not Defs.ITEMS.has(fp[1]):
				return
			var left := clampi(int(fp[2]), 1, 3) - 1
			var fdef: Dictionary = Defs.ITEMS[fp[1]]
			var fv := int(ceil(float(fdef.get("food", 0)) / 3.0))
			var ev := int(ceil(float(fdef.get("energy", 0)) / 3.0))
			if peer == Net.my_id():
				_local_eat(fv, ev)
			else:
				_eat.rpc_id(peer, fv, ev)
			_set_carry(peer, "" if left <= 0 else "food:%s:%d" % [fp[1], left])
			if left <= 0:
				_toast_to(peer, "Mmm, all gone!")
		"sleep":
			var on: bool = args.size() > 0 and args[0] is bool and args[0]
			if on:
				sleeping[peer] = true
				_check_sleep()
			elif sleeping.has(peer):
				sleeping.erase(peer)
		"poi":
			PoiRules.handle(self, peer, args)
		"mission":
			_handle_mission(peer, _str_arg(args, 0), _str_arg(args, 1), args)
		"clinic":
			if wallet < 4000:
				_toast_to(peer, "A check-up costs $40.")
				return
			wallet -= 4000
			if peer == Net.my_id():
				_local_eat(40, 100)
			else:
				_eat.rpc_id(peer, 40, 100)
			_toast_to(peer, "Doc Hazel: \"Fit as a fiddle!\" (energy restored)")
			_mark("econ")
		"upgrade":
			var vname := _str_arg(args, 0)
			var part := _str_arg(args, 1)
			if not Defs.UPGRADES.has(part) or not _vehicle_exists(vname):
				return
			var vn := _vehicle_node(vname)
			var gs: Array = MapBuilder.SHOP_SPOTS.garage
			if vn == null or Vector2(vn.global_position.x, vn.global_position.z).distance_to(Vector2(gs[0], gs[1])) > 32.0:
				_toast_to(peer, "Drive the vehicle to Wrench & Wreath Auto Parts first.")
				return
			var up := vehicle_upgrades(vname).duplicate()
			var lvl := int(up.get(part, 0))
			var levels: Array = Defs.UPGRADES[part].levels
			if lvl >= levels.size():
				_toast_to(peer, "That's already fully upgraded!")
				return
			var price := int(levels[lvl].price)
			if wallet < price:
				_toast_to(peer, "Not enough money (%s)." % Defs.money(price))
				return
			wallet -= price
			up[part] = lvl + 1
			if Net.is_online():
				_sync_upgrades.rpc(vname, up)
			_sync_upgrades(vname, up)
			_add_xp(5)
			_announce("%s upgraded a vehicle: %s" % [Net.player_name(peer), String(levels[lvl].label).split(" (")[0]])
			_mark("econ")
		"paint":
			var vname := _str_arg(args, 0)
			var col := _str_arg(args, 1)
			if not Color.html_is_valid(col) or not _vehicle_exists(vname):
				return
			if wallet < 5000:
				_toast_to(peer, "A paint job costs $50.")
				return
			wallet -= 5000
			for v in vehicles:
				if v.name == vname:
					v.color = col
			if Net.is_online():
				_sync_paint.rpc(vname, col)
			_sync_paint(vname, col)
			_toast_to(peer, "Fresh paint! Looking sharp.")
			_mark("econ")
		"sleds_up":
			var world2 := get_tree().get_first_node_in_group("world")
			if world2 == null:
				return
			var k := 0
			var slot := 0
			for v in vehicles:
				if v.type != "sled" or driver_of(String(v.name)) != 0:
					continue
				# find a free spot near the top (nothing within 2.5 m)
				while slot < 12:
					var sp := sled_spot(slot)
					var free := true
					for n in get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("players"):
						if (n as Node3D).global_position.distance_to(sp) < 2.5 and n.name != v.name:
							free = false
							break
					if free:
						break
					slot += 1
				if slot >= 12:
					break
				world2.tow_vehicle(String(v.name), sled_spot(slot), PI * 0.25 + slot * 0.4)
				slot += 1
				k += 1
			_toast_to(peer, "Whoosh! %d sleds pulled back up to the top of Sled Hill." % k)
		"drift_score":
			var pts := _int_arg(args, 0, 1, 50000)
			if pts < 1:
				return
			var st := seat_of(peer)
			if st.is_empty():
				return
			for v in vehicles:
				if v.name == st[0] and v.type == "sled":
					return
			pts = mini(pts, 6000)
			var dr: Dictionary = missions.get("drift", {"best": 0, "by": ""})
			if pts > int(dr.get("best", 0)):
				dr.best = pts
				dr.by = Net.player_name(peer)
				missions["drift"] = dr
				if pts >= 600:
					_announce("NEW DRIFT RECORD! %s: %d points" % [dr.by, pts])
				_mark("missions")
			var now_ms := Time.get_ticks_msec()
			if pts >= 1000 and now_ms - int(_drift_cd.get(peer, -999999)) > 20000:
				_drift_cd[peer] = now_ms
				var bonus := mini(pts * 5, 10000)
				wallet += bonus
				_toast_to(peer, "Huge drift bonus: +%s" % Defs.money(bonus))
				_mark("econ")
		"snowball_hit":
			var thrower := _int_arg(args, 0, 1, 1 << 31)
			if thrower < 1 or thrower == peer or not Net.players.has(thrower):
				return
			var tnow := Time.get_ticks_msec()
			if tnow - int(_hit_cd.get(peer, -999999)) < 600:
				return
			_hit_cd[peer] = tnow
			var sb: Dictionary = missions.get("snowball", {})
			var tn := Net.player_name(thrower)
			var pts := 2 if (args.size() > 1 and args[1] is bool and args[1]) else 1
			sb[tn] = int(sb.get(tn, 0)) + pts
			missions["snowball"] = sb
			if int(sb[tn]) % 10 < pts:
				_announce("Snowball champ alert: %s has %d snowball points!" % [tn, int(sb[tn])])
			_mark("missions")
		"tow_home":
			var tow := tow_candidates()
			if tow.is_empty():
				_toast_to(peer, "Nothing to tow: every vehicle is already at the ranch or has someone in it. No charge.")
				return
			if wallet < TOW_FEE:
				_toast_to(peer, "Towing costs %s." % Defs.money(TOW_FEE))
				return
			wallet -= TOW_FEE
			var spots := tow_spots(tow.size(), tow)
			var world := get_tree().get_first_node_in_group("world")
			for i in tow.size():
				var spot: Vector3 = spots[i]
				if world and world.has_method("tow_vehicle"):
					world.tow_vehicle(String(tow[i]), spot, -PI * 0.5)
				for v in vehicles:
					if String(v.name) == String(tow[i]):
						v.x = spot.x
						v.y = spot.y
						v.z = spot.z
						v.yaw = -PI * 0.5
			_announce("%s had %s towed back to the ranch for %s." % [Net.player_name(peer), "1 vehicle" if tow.size() == 1 else "%d vehicles" % tow.size(), Defs.money(TOW_FEE)])
			_mark("econ")
		"fish_catch":
			# the player landed a fish in the minigame; the host checks they're really at a hole
			# and decides what it was
			var fw := get_tree().get_first_node_in_group("world")
			var pn: Node3D = fw.players_root.get_node_or_null(str(peer)) as Node3D if fw else null
			if pn == null:
				return
			var at_hole := false
			for sp in MapDense.fish_spots():
				if pn.global_position.distance_to(sp) < 4.5:
					at_hole = true
			var fnow := Time.get_ticks_msec()
			if not at_hole or fnow - int(_fish_cd.get(peer, -999999)) < 3500:
				return
			_fish_cd[peer] = fnow
			var fish := Defs.roll_fish(is_night(), randf())
			inventory[fish] = int(inventory.get(fish, 0)) + 1
			if peer == Net.my_id():
				fish_caught.emit(fish)
			else:
				_fish_caught.rpc_id(peer, fish)
			_add_xp(1 if fish.begins_with("junk") else 3)
			var fsell := int(Defs.ITEMS[fish].sell)
			if fish in ["fish_golden", "fish_rainbow", "fish_pike"]:
				_announce("%s caught %s! (worth %s)" % [Net.player_name(peer), Defs.a_name(fish), Defs.money(fsell)])
			elif fish.begins_with("junk"):
				_toast_to(peer, "You reeled in... %s. Ha!" % Defs.a_name(fish))
			else:
				_toast_to(peer, "You caught %s! (sells for %s, it's in the ranch storage)" % [Defs.a_name(fish), Defs.money(fsell)])
			_mark("econ")
		"santa_gift":
			var who := Net.player_name(peer)
			var s: Dictionary = missions.get("santa", {})
			if int(s.get(who, 0)) == day:
				_toast_to(peer, "Santa: \"Ho ho ho! Come back tomorrow, %s!\"" % who)
				return
			s[who] = day
			missions["santa"] = s
			var gift := 2500 + (randi() % 6) * 500
			wallet += gift
			_add_xp(5)
			_announce("Santa gave %s a present: %s for the ranch!" % [who, Defs.money(gift)])
			_mark("missions")
			_mark("econ")
		"eat_snack":
			for item in snack_order():
				if int(inventory.get(item, 0)) > 0:
					inventory[item] = int(inventory[item]) - 1
					var food: int = int(Defs.ITEMS[item].get("food", 10))
					if peer == Net.my_id():
						_local_eat(food, 5)
					else:
						_eat.rpc_id(peer, food, 5)
					_toast_to(peer, ("Gulp! You drank some %s from the ranch storage." if item.ends_with("milk") else "Munch! You ate %s from the ranch storage.") % (Defs.item_name(item).to_lower() if item.ends_with("milk") else Defs.a_name(item)))
					_mark("econ")
					return
			_toast_to(peer, "The fridge is empty. Grow food, or eat at Jingle Diner in town.")
		"build":
			_handle_build(peer, args)
		"unbuild":
			var bid := _int_arg(args, 0, 1, 1 << 30)
			for b in buildings:
				if int(b.id) == bid:
					var refund: int = int(Defs.BUILDS[b.type].cost) / 2
					wallet += refund
					if Net.is_online():
						_sync_build.rpc(null, bid)
					_sync_build(null, bid)
					_toast_to(peer, "Removed (+%s refund)" % Defs.money(refund))
					_mark("econ")
					return


## Fridge snacks: things the Christmas Feast doesn't need come first.
func snack_order() -> Array:
	var spare: Array = []
	var needed: Array = []
	var feast_done: bool = (missions.get("done", []) as Array).has("feast")
	for item in ["cabbage", "goat_milk", "carrot", "potato", "egg", "milk"]:
		if feast_done or int(inventory.get(item, 0)) > int(Defs.FEAST_NEEDS.get(item, 0)):
			spare.append(item)
		else:
			needed.append(item)
	return spare + needed


func _free_lot_spot() -> Vector3:
	var world := get_tree().get_first_node_in_group("world")
	for row in 3:
		for col in 6:
			var p := Vector3(212 + col * 5.5, 1.0, 58 + row * 7.0)
			var free := true
			if world:
				for c in world.get_tree().get_nodes_in_group("vehicles"):
					if (c as Node3D).global_position.distance_to(p) < 4.5:
						free = false
						break
				if free and _lot_spot_blocked(world, p):
					free = false  # a house, tree or bank stands there: the vehicle would be pushed under the map
			if free:
				return p
	return Vector3(230, 4.0, 90)


## True when a building, tree or rising ground is in the way of a parked vehicle at this lot spot.
func _lot_spot_blocked(world: Node, p: Vector3) -> bool:
	var w3 := world as Node3D
	if w3 == null or not w3.is_inside_tree() or w3.get_world_3d() == null:
		return false
	var space := w3.get_world_3d().direct_space_state
	if space == null:
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 1.6, 6.2)  # room for the longest vehicle (the party bus)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.55, 0))
	q.collision_mask = 1
	return not space.intersect_shape(q, 1).is_empty()


## Things added after a save was made (older saves get them on load).
func _ensure_defaults() -> void:
	var sleds := 0
	for v in vehicles:
		if v.type == "sled":
			sleds += 1
	for i in range(sleds, 4):
		_add_vehicle("sled", "#ffffff", sled_spot(i), PI * 0.25 + i * 0.4)


static func sled_spot(i: int) -> Vector3:
	var top := MapBuilder.sled_top() + Vector2(cos(i * 0.9) * (5.0 + i * 0.6), sin(i * 0.9) * (5.0 + i * 0.6))
	return Vector3(top.x, MapBuilder.height(top.x, top.y) + 1.0, top.y)


func _cargo_cap(vname: String) -> int:
	for v in vehicles:
		if v.name == vname:
			var base := int(Defs.CARGO_CAP.get(v.type, Defs.VEHICLES.get(v.type, {}).get("cargo", 3)))
			var lvl := int((v.get("up", {}) as Dictionary).get("cargo", 0)) if v.get("up") is Dictionary else 0
			return base + int(Defs.UPGRADE_CARGO[clampi(lvl, 0, 2)]) if base > 0 else base
	return 0


func vehicle_upgrades(vname: String) -> Dictionary:
	for v in vehicles:
		if v.name == vname and v.get("up") is Dictionary:
			return v.up
	return {}


@rpc("authority", "call_remote", "reliable")
func _sync_upgrades(vname: String, up: Dictionary) -> void:
	var clean := {}
	for part in Defs.UPGRADE_ORDER:
		if up.has(part):
			clean[part] = clampi(int(up[part]), 0, 2)
	for v in vehicles:
		if v.name == vname:
			v["up"] = clean
	var world := get_tree().get_first_node_in_group("world")
	if world:
		var car: Node = world.get_vehicle(vname)
		if car and car.has_method("apply_upgrades"):
			car.apply_upgrades(clean)


func _handle_build(peer: int, args: Array) -> void:
	var type := _str_arg(args, 0)
	if not Defs.BUILDS.has(type) or args.size() < 4:
		return
	if typeof(args[1]) != TYPE_FLOAT or typeof(args[2]) != TYPE_FLOAT or typeof(args[3]) != TYPE_FLOAT:
		return
	var x: float = args[1]
	var z: float = args[2]
	var r: float = args[3]
	if not (is_finite(x) and is_finite(z) and is_finite(r)):
		return
	r = fmod(r, TAU)
	if not RanchSpots.is_land(x, z, 1.0):
		_toast_to(peer, "You can only build on your ranch land.")
		return
	if RanchSpots.blocked(x, z, 0.3):
		_toast_to(peer, "Keep the pens, plot beds, buildings and the parking pad clear - pick a free spot.")
		return
	var in_the_way := BuildExt.decor_reason(x, z)   # --- build seat --- not inside a built piece or a building site
	if in_the_way != "":
		_toast_to(peer, in_the_way)
		return
	if buildings.size() >= 200:
		_toast_to(peer, "That's a lot of decorations! (limit 200)")
		return
	var kit := "kit_" + type
	if int(inventory.get(kit, 0)) > 0:
		# a kit bought at Nailed It Hardware and brought home
		inventory[kit] = int(inventory[kit]) - 1
		_mark("econ")
	else:
		var cost: int = int(Defs.BUILDS[type].cost)
		if wallet < cost:
			_toast_to(peer, "Not enough money (%s). Tip: kits from Nailed It Hardware are cheaper." % Defs.money(cost))
			return
		wallet -= cost
	var entry := {"id": next_build_id, "type": type, "x": snappedf(x, 0.01), "z": snappedf(z, 0.01), "r": snappedf(r, 0.01)}
	next_build_id += 1
	buildings.append(entry)
	if Net.is_online():
		_sync_build.rpc(entry, 0)
	buildings_changed.emit()
	_add_xp(1)
	_mark("econ")
	_check_lights()


func light_count() -> int:
	var n := 0
	for b in buildings:
		if Defs.BUILDS.get(b.type, {}).get("light", false):
			n += 1
	return n


func _check_lights() -> void:
	if missions.done.has("lights"):
		return
	var target := int(missions.get("lights", {}).get("target", 6))
	if light_count() >= target:
		missions.done.append("lights")
		wallet += 30000
		_add_xp(40)
		_announce("LIGHT IT UP COMPLETE! The ranch is glowing. Reward: %s" % Defs.money(30000))
		_mark("missions")
		_mark("econ")
	else:
		_mark("missions")


func _vehicle_exists(vname: String) -> bool:
	for v in vehicles:
		if v.name == vname:
			return true
	return false


func _set_fuel_all(vname: String, f: float) -> void:
	var world := get_tree().get_first_node_in_group("world")
	if world:
		world.set_vehicle_fuel(vname, f)


func _set_carry(peer: int, item: String) -> void:
	if item == "":
		carry.erase(peer)
	else:
		carry[peer] = item
	if Net.is_online():
		_sync_carry.rpc(peer, item)
	carry_changed_for.emit(peer, item)


func _broadcast_goods(vname: String) -> void:
	if ItemsExt.ON:   # --- items seat --- crates in a vehicle are item rows now; the rows travel, every PC rebuilds this list from them
		ItemsExt.goods_edited(vname)
		return
	if Net.is_online():
		_sync_goods.rpc(vname, goods.get(vname, []))
	cargo_changed.emit(vname)


func cargo_used(vname: String) -> int:
	if ItemsExt.ON:   # --- items seat --- trees plus every slot taken by an item (crates are items)
		return int(cargo.get(vname, 0)) + ItemsExt.slots_used(vname)
	return int(cargo.get(vname, 0)) + (goods.get(vname, []) as Array).size()


func _player_node(peer: int) -> Node3D:
	var w := get_tree().get_first_node_in_group("world")
	return w.players_root.get_node_or_null(str(peer)) as Node3D if w else null


func _vehicle_node(vname: String) -> Node3D:
	var w := get_tree().get_first_node_in_group("world")
	return w.get_vehicle(vname) as Node3D if w and w.has_method("get_vehicle") else null


## A crate of bought goods goes into the shared ranch storage.
func _store_bundle(bundle: String) -> int:
	var g := Defs.parse_goods(bundle)
	if g[0] == "":
		return 0
	inventory[g[0]] = int(inventory.get(g[0], 0)) + int(g[1])
	return int(g[1])


func _broadcast_cargo(vname: String) -> void:
	if Net.is_online():
		_sync_cargo.rpc(vname, int(cargo.get(vname, 0)))
	cargo_changed.emit(vname)


func _handle_enter(peer: int, vname: String) -> void:
	var vdef: Dictionary = {}
	for v in vehicles:
		if v.name == vname:
			vdef = Defs.VEHICLES.get(v.type, {})
	if vdef.is_empty():
		return
	if PlanesExt.ON:   # --- planes seat --- the airfield's own aircraft: hired ones and the Barn Swallow once mended
		var why := PlanesExt.lock_reason(peer, vname)
		if why != "":
			_toast_to(peer, why)
			return
	# leave any other seat first
	for other in seats:
		var arr2: Array = seats[other]
		for i in arr2.size():
			if int(arr2[i]) == peer:
				return  # already seated somewhere
	var n_seats: int = int(vdef.get("seats", 2))
	if not seats.has(vname):
		var arr0: Array = []
		arr0.resize(n_seats)
		arr0.fill(0)
		seats[vname] = arr0
	var arr: Array = seats[vname]
	for i in arr.size():
		if int(arr[i]) == 0:
			arr[i] = peer
			_broadcast_seats(vname)
			return
	_toast_to(peer, "No free seats.")


func _broadcast_seats(vname: String) -> void:
	if Net.is_online():
		_sync_seats.rpc(vname, seats[vname])
	seats_changed.emit(vname)


func seat_of(peer: int) -> Array:
	## returns [vname, seat_index] or []
	for vname in seats:
		var arr: Array = seats[vname]
		for i in arr.size():
			if int(arr[i]) == peer:
				return [vname, i]
	return []


func driver_of(vname: String) -> int:
	if seats.has(vname) and seats[vname].size() > 0:
		return int(seats[vname][0])
	return 0


func _check_sleep() -> void:
	var total := Net.players.size() if Net.players.size() > 0 else 1
	if sleeping.size() < total:
		_announce("%d/%d ranchers are in bed. Everyone needs to sleep to skip the night." % [sleeping.size(), total])
		return
	# everyone sleeps: skip to 06:30 next morning
	var before := abs_hours()
	if hour() >= 6.5:
		day += 1
	minutes = 6.5 * 60.0
	sleeping.clear()
	# the night passes for the ranch too: watered crops grow a stage, hens lay, piglets grow
	if abs_hours() > before:
		_host_tick(abs_hours() - before)
	StoryExt.note("slept")   # --- story seat --- the night was slept through
	save_game()
	if Net.is_online():
		_wake_up.rpc(day, minutes)
	_wake_up(day, minutes)
	day_started.emit(day)


func _take_gift_sacks() -> void:
	for p in carry.keys():
		if carry[p] == "gift_sack":
			_set_carry(p, "")


func feast_missing_text() -> String:
	var parts: Array[String] = []
	for item in Defs.FEAST_NEEDS:
		var have := int(inventory.get(item, 0))
		var need := int(Defs.FEAST_NEEDS[item])
		if have < need:
			parts.append(Defs.count_text(item, need - have))
	return ", ".join(parts) if parts.size() > 0 else "nothing - it's all here!"


# ======================================================================== missions (host)
const TREE_RUSH_REWARD := 60000
const GIFT_RUN_REWARD := 45000
const GIFT_HOUSES := 5


func _handle_mission(peer: int, mid: String, step: String, args: Array) -> void:
	match mid:
		"tree_rush":
			var m: Dictionary = missions.tree_rush
			if step == "start":
				if m.state == "active":
					return
				m.state = "active"
				m.delivered = 0
				m.deadline = abs_hours() + 10.0
				_announce("TREE RUSH! Mayor Mabel needs %d Christmas trees at the town square within 10 hours. Cut them at the ranch tree lot!" % int(m.target))
				_mark("missions")
			elif step == "deliver":
				if m.state != "active":
					return
				var delivered := 0
				if carry.get(peer, "") == "xmas_tree":
					_set_carry(peer, "")
					delivered += 1
				var s := seat_of(peer)
				if s.size() == 2 and int(cargo.get(s[0], 0)) > 0:
					delivered += int(cargo[s[0]])
					cargo[s[0]] = 0
					_broadcast_cargo(s[0])
				if delivered == 0:
					_toast_to(peer, "Bring Christmas trees here (carry one, or load them into a vehicle).")
					return
				m.delivered = int(m.delivered) + delivered
				_add_xp(5 * delivered)
				if int(m.delivered) >= int(m.target):
					m.state = "available"
					wallet += TREE_RUSH_REWARD
					_add_xp(60)
					if not missions.done.has("tree_rush"):
						missions.done.append("tree_rush")
					_announce("TREE RUSH COMPLETE! The town square is full of trees. Reward: %s" % Defs.money(TREE_RUSH_REWARD))
					_mark("econ")
				else:
					_announce("%d/%d trees delivered!" % [int(m.delivered), int(m.target)])
				_mark("missions")
		"feast":
			if missions.done.has("feast"):
				return
			for item in Defs.FEAST_NEEDS:
				if int(inventory.get(item, 0)) < int(Defs.FEAST_NEEDS[item]):
					_toast_to(peer, "Chef Juniper still needs: %s" % feast_missing_text())
					return
			for item in Defs.FEAST_NEEDS:
				inventory[item] = int(inventory[item]) - int(Defs.FEAST_NEEDS[item])
			missions.done.append("feast")
			missions.festival = true
			wallet += 50000
			_add_xp(80)
			_announce("THE CHRISTMAS FEAST IS READY! (+%s) The Christmas Eve festival begins at the town square: fireworks and a present for every rancher!" % Defs.money(50000))
			_mark("missions")
			_mark("econ")
			if Net.is_online():
				_festival_now.rpc()
			festival_started.emit()
		"festival_gift":
			if not missions.get("festival", false):
				return
			var key := Net.player_name(peer)
			var got: Array = missions.festival_gifts
			if got.has(key):
				_toast_to(peer, "You already opened your present. Merry Christmas!")
				return
			got.append(key)
			wallet += 10000
			_announce("%s opened a present: +%s for the ranch!" % [key, Defs.money(10000)])
			_mark("missions")
			_mark("econ")
		"sprint":
			if step != "finish" or args.size() < 3 or typeof(args[2]) != TYPE_FLOAT:
				return
			var t: float = args[2]
			if not is_finite(t) or t < 25.0 or t > 900.0:
				return
			var sp: Dictionary = missions.sprint
			var who := Net.player_name(peer)
			var best: Dictionary = sp.best
			var first: bool = not missions.done.has("sprint")
			if not best.has(who) or t < float(best[who]):
				best[who] = snappedf(t, 0.01)
			if float(sp.record) <= 0.0 or t < float(sp.record):
				sp.record = snappedf(t, 0.01)
				sp.record_by = who
				_announce("NEW TRACK RECORD! %s lapped the Snowy Sprint in %.2f s" % [who, t])
			else:
				_announce("%s finished the Snowy Sprint in %.2f s" % [who, t])
			if first and t <= 140.0:
				missions.done.append("sprint")
				wallet += 35000
				_add_xp(40)
				_announce("SNOWY SPRINT COMPLETE (under 2:20)! Reward: %s" % Defs.money(35000))
				_mark("econ")
			_mark("missions")
		"gift_run":
			var m: Dictionary = missions.gift_run
			if step == "start":
				if m.state == "active":
					if not carry.has(peer):
						_set_carry(peer, "gift_sack")
					return
				m.state = "active"
				var left: Array = []
				for i in GIFT_HOUSES:
					left.append(i)
				m.left = left
				m.deadline = abs_hours() + 7.0
				if not carry.has(peer):
					_set_carry(peer, "gift_sack")
				_announce("GIFT RUN! Deliver presents to the %d glowing mailboxes around town within 7 hours. Grab a gift sack from Postmaster Pip!" % GIFT_HOUSES)
				_mark("missions")
			elif step == "deliver":
				var house := _int_arg(args, 2, 0, GIFT_HOUSES - 1)
				if m.state != "active" or house < 0 or not m.left.has(house):
					return
				if carry.get(peer, "") != "gift_sack":
					_toast_to(peer, "You need a gift sack from Postmaster Pip at the post office.")
					return
				m.left.erase(house)
				_add_xp(8)
				if m.left.is_empty():
					m.state = "available"
					wallet += GIFT_RUN_REWARD
					_add_xp(50)
					if not missions.done.has("gift_run"):
						missions.done.append("gift_run")
					_take_gift_sacks()
					_announce("GIFT RUN COMPLETE! Every house got its present. Reward: %s" % Defs.money(GIFT_RUN_REWARD))
					_mark("econ")
				else:
					_announce("Gift delivered! %d to go." % m.left.size())
				_mark("missions")
