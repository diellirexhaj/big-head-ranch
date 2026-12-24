class_name HuntDefs
extends RefCounted
## Hunt seat: every rule and number of hunting, butchering and predators in one place, as plain functions
## the host checks against and the unit tests test (docs/full/GAME_DESIGN.md, sections 8.5, 9, 13).
## Prices and cut counts come from data/defs.gd (FULL_GAME, FULL_ANIMALS, ITEMS): nothing is doubled here.

const DIR := "res://assets/models/full/hunt/"

## How each animal looks and moves. models = HumanBody ids (the scenery set; the art seat's new animals
## drop in under the same ids); len / tall = body in metres (for the shot check and the cut lines);
## wrap = the cloth-wrapped stand-in after skinning.
const SPECIES := {
	"deer": {"models": ["deer", "deer", "stag"], "len": 1.5, "tall": 1.1, "wrap": "wrap_medium", "walk": 1.1, "run": 9.5},
	"boar": {"models": ["deer"], "len": 1.3, "tall": 0.8, "wrap": "wrap_medium", "walk": 1.2, "run": 8.0},
	"wolf": {"models": ["wolf"], "len": 1.35, "tall": 0.8, "wrap": "wrap_small", "walk": 1.7, "run": 7.6},
	"dog": {"models": ["husky", "shiba"], "len": 1.0, "tall": 0.62, "wrap": "wrap_small", "walk": 1.6, "run": 7.0},
	"hare": {"models": ["hare"], "len": 0.54, "tall": 0.39, "wrap": "wrap_small", "walk": 1.4, "run": 9.0},
	"pig": {"models": [], "len": 1.3, "tall": 0.7, "wrap": "wrap_medium", "walk": 1.0, "run": 4.0},
	"sheep": {"models": [], "len": 1.1, "tall": 0.7, "wrap": "wrap_small", "walk": 1.0, "run": 4.0},
	"goat": {"models": [], "len": 1.0, "tall": 0.7, "wrap": "wrap_small", "walk": 1.0, "run": 4.0},
	"cow": {"models": ["cow"], "len": 2.1, "tall": 1.4, "wrap": "wrap_large", "walk": 1.0, "run": 4.0},
	"steer": {"models": ["bull"], "len": 2.2, "tall": 1.5, "wrap": "wrap_large", "walk": 1.0, "run": 4.0},
}

# ---- carcass stages (a carcass row's "st")
const WHOLE := 0        # as it fell: 3 skin lines
const SKINNED := 1      # the cloth-wrapped shape: 4 quarter lines
const PARTS := 2        # quartered: the bundles, the hide and the antlers lie there until somebody takes them
const SKIN_LINES := 3
const QUARTER_LINES := 4
const LINE_NAMES := [["the back", "the belly", "the legs"], ["front left", "front right", "back left", "back right"]]

# ---- the knife
const CUT_SECS := 1.5          # one line, held E
const CUT_CLEAN_SECS := 1.0    # ... with a steady hand (the aim stays on the knife)
const CUT_MIN_SECS := 0.85     # the host accepts no line faster than this
const CUT_REACH := 3.4         # metres from the carcass or the table
const STEADY_M := 0.2          # the aim counts as "on the knife" this close to it
const CLEAN_SHARE := 0.6       # share of a line cut steadily for "Clean cut"
const CLEAN_XP := 2            # ranch XP for every clean line (the reward of a steady hand, never a must)
const KEEP_DAYS := 2           # a carcass lies for two game days
const MAX_CARCASSES := 24
const TABLE_MAX_PARCELS := 24

# ---- game: how deer notice you (9.1)
const NOTICE_M := 45.0         # heads go up
const RUN_M := 30.0            # they run
const SETTLE_M := 120.0        # ... and settle this far away (as far as the ground allows)
const SHOT_HEARD_M := 150.0    # a shot sends every deer this close running
const COVER_K := 0.56          # behind trees: 45 m becomes 25 m
const STALK_K := 0.6           # standing still or creeping
const SPRINT_K := 1.3          # running flat out
const VEHICLE_K := 1.6         # an engine
const WIND_K := 0.25           # wind from you to them: +25 %; from them to you: -25 %
const GAME_RETURN_HOUR := 5.0  # herds and packs are whole again at 05:00

# ---- predators (13.2, 13.3)
const WATCH_M := 60.0
const FOLLOW_M := 35.0
const CIRCLE_MIN := 12.0
const CIRCLE_MAX := 15.0
const CIRCLE_SECS := 8.0       # they circle at least this long before one lunges
const TUMBLE_GAP := 6.0        # never more than one tumble in six seconds per player
const LUNGE_ENERGY := 15.0
const BAIT_SECS := 20.0         # a meat quarter left on the ground in a wild area this long is taken (13.2)
const HORN_M := 25.0
const HORN_SECS := 60.0
const FLARE_M := 40.0
const FLARE_SECS := 120.0
const SHOT_M := 30.0
const SHOT_SECS := 30.0
const HIT_SECS := 20.0
const LIGHT_M := 10.0          # they do not come this close to a lit lantern or campfire
const EDGE_OVER := 40.0        # they turn back this far past the edge of their area (less in a small area)
const PACK_SAFE := 3           # three or more players together: wild dogs never lunge


static func row(sp: String) -> Dictionary:
	if Defs.FULL_GAME.has(sp):
		return Defs.FULL_GAME[sp]
	return Defs.FULL_ANIMALS.get(sp, {})


static func look(sp: String) -> Dictionary:
	return SPECIES.get(sp, SPECIES["deer"])


## The art seat's final models (HumanBody.MODELS ids); used as soon as every one of a species' list is there,
## else the stand-ins of SPECIES. The same answer on every PC (it only depends on the build).
const FINAL_MODELS := {"deer": ["doe", "doe", "buck"], "dog": ["wild_dog"], "boar": ["boar"], "hare": ["hare"]}


static func models_of(sp: String) -> Array:
	var want: Array = FINAL_MODELS.get(sp, [])
	if not want.is_empty():
		var ok := true
		for m: String in want:
			if not HumanBody.MODELS.has(m):
				ok = false
		if ok:
			return want
	var base: Array = look(sp).get("models", [])
	var out: Array = []
	for m: String in base:
		if HumanBody.MODELS.has(m):
			out.append(m)
	return out


## Does this species have a body to show? (boar and hare walk only when the art seat's models are in.)
static func has_body(sp: String) -> bool:
	return not models_of(sp).is_empty() and not (sp in ["boar", "hare"] and not HumanBody.MODELS.has(sp))


## One pack per area for now: the wild dogs of Hollowbrook walk as one pack of three (design: 3 packs of 2-3).
const PACK_MAX := {"dog": 3}


static func herd_count(sp: String, n: int) -> int:
	return mini(n, int(PACK_MAX.get(sp, n)))


static func is_buck_model(m: String) -> bool:
	return m == "stag" or m == "buck"


static func buck_model() -> String:
	return "buck" if HumanBody.MODELS.has("buck") else "stag"


static func known(sp: String) -> bool:
	return SPECIES.has(sp) and not row(sp).is_empty()


static func is_predator(sp: String) -> bool:
	return bool(row(sp).get("predator", false))


static func label(sp: String) -> String:
	return String(row(sp).get("name", sp))


## Wrapped cuts in one quarter (deer 2, pig 4, steer 6, sheep and goat 1; 0 = nothing to quarter).
static func cuts_per_quarter(sp: String) -> int:
	return int(row(sp).get("cuts", 0)) / 4


static func meat_of(sp: String) -> String:
	return String(row(sp).get("meat", ""))


static func hide_of(sp: String) -> String:
	return String(row(sp).get("hide", ""))


static func quarter_kind(sp: String) -> String:
	return "quarter_" + sp


## The species a quarter item came from ("" = not a quarter).
static func quarter_species(kind: String) -> String:
	if not kind.begins_with("quarter_"):
		return ""
	var sp := kind.trim_prefix("quarter_")
	return sp if known(sp) and cuts_per_quarter(sp) > 0 else ""


## Lines of a stage: 3 to skin, 4 to quarter, 0 when the stage has no knife work.
static func lines_of(sp: String, stage: int) -> int:
	if stage == WHOLE:
		return SKIN_LINES
	if stage == SKINNED and cuts_per_quarter(sp) > 0:
		return QUARTER_LINES
	return 0


static func full_mask(n: int) -> int:
	return (1 << n) - 1


## What The Honest Cut's buying door pays for one unit (cents); 0 = they do not buy it.
## 9.2: a whole carcass (or a skinned one) is a heavy item while it is dragged, carried or rides in a truck.
static func carcass_kind(sp: String) -> String:
	return "carcass_" + sp


## The species of a carcass item ("" = not one).
static func carcass_species(kind: String) -> String:
	if not kind.begins_with("carcass_"):
		return ""
	var sp := kind.trim_prefix("carcass_")
	return sp if known(sp) else ""


## A carcass item's data: stage, lines done, buck.
static func carcass_data(stage: int, mask: int, buck: bool) -> int:
	return (stage & 3) | ((mask & 15) << 2) | (64 if buck else 0)


static func butcher_price(kind: String) -> int:
	var sp := quarter_species(kind)
	if sp != "":
		return int(round(cuts_per_quarter(sp) * int(Defs.ITEMS[meat_of(sp)].sell) * Defs.FULL_QUARTER_SHARE))
	var csp := carcass_species(kind)
	if csp != "":
		if cuts_per_quarter(csp) <= 0 or not Defs.ITEMS.has(meat_of(csp)):
			return 0
		return int(round(4 * cuts_per_quarter(csp) * int(Defs.ITEMS[meat_of(csp)].sell) * Defs.FULL_CARCASS_SHARE))
	if not Defs.ITEMS.has(kind):
		return 0
	var shops: Array = Defs.FULL_BEST_SHOP.get(kind, [])
	return int(Defs.ITEMS[kind].sell) if shops.has("butcher") else 0


## Everything the buying door takes.
static func butcher_kinds() -> Array:
	var out: Array = []
	for id: String in Defs.FULL_BEST_SHOP:
		if (Defs.FULL_BEST_SHOP[id] as Array).has("butcher") and Defs.ITEMS.has(id):
			out.append(id)
	for sp: String in SPECIES:
		if cuts_per_quarter(sp) > 0:
			out.append(quarter_kind(sp))
			out.append(carcass_kind(sp))
	return out


# ------------------------------------------------------------------ shots
## The way an animal looks (its nose), from its yaw: the models look along +Z.
static func forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## A careful shot: the hit point lies in the front third of the body (shoulder, neck, head).
static func careful(pos: Vector3, yaw: float, length: float, point: Vector3) -> bool:
	return (point - pos).dot(forward(yaw)) > length / 6.0


## Hit points a species has, and what one landed shot takes (a careful one counts double).
static func hit_points(sp: String) -> int:
	return maxi(1, int(row(sp).get("shots", 2)))


static func shot_damage(is_careful: bool) -> int:
	return 2 if is_careful else 1


## Distance along a ray to an animal's body (a lying capsule from tail to nose at chest height), or -1.
static func ray_body(from: Vector3, dir: Vector3, pos: Vector3, yaw: float, sp: String) -> float:
	var lk := look(sp)
	var f := forward(yaw)
	var half := float(lk.len) * 0.5
	var mid := pos + Vector3(0.0, float(lk.tall) * 0.62, 0.0)
	return GunNet._capsule_hit(from, dir, mid - f * half, mid + f * half, maxf(0.2, float(lk.tall) * 0.36))      # (a hare is small: never thinner than 0.2 m)


# ------------------------------------------------------------------ wind and noise
## Where the wind blows TO, the same on every PC: it turns slowly over the day and is new every day.
static func wind_to(day: int, hour: float) -> Vector3:
	var a := float(absi(hash(day * 7919 + 13)) % 6283) / 1000.0 + sin(hour * 0.262) * 0.7
	return Vector3(sin(a), 0.0, cos(a))


## "north-west": where the wind comes FROM (north = -Z, east = +X).
static func wind_name(to: Vector3) -> String:
	var from := -to
	var names := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var a := atan2(from.x, -from.z)          # 0 = north, a quarter turn = east
	return String(names[posmod(int(round(a / (PI / 4.0))), 8)])


## How close a player may come before a deer notices: base (45 m heads up, 30 m run) times how loud and
## how easy to smell and see they are. speed = the player's ground speed; cover = trees between them.
static func notice_m(base: float, speed: float, player_pos: Vector3, deer_pos: Vector3, wind: Vector3, cover: bool, vehicle: bool) -> float:
	var k := 1.0
	if vehicle:
		k *= VEHICLE_K
	elif speed < 1.0:
		k *= STALK_K
	elif speed > 5.5:
		k *= SPRINT_K
	if cover:
		k *= COVER_K
	var to_deer := deer_pos - player_pos
	to_deer.y = 0.0
	if to_deer.length() > 0.5:
		k *= 1.0 + WIND_K * wind.dot(to_deer.normalized())   # the wind carries your scent to them (+) or away (-)
	return base * k


# ------------------------------------------------------------------ the cut lines
## The lines of a stage in the carcass's own space (x across, z along the body, nose at +z), as
## [from, to] pairs a little above the body. length / width = the lying body.
static func lines(stage: int, length: float, width: float, top: float) -> Array:
	var y := top + 0.03
	var l := length * 0.5
	var w := width * 0.5
	if stage == WHOLE:
		return [
			[Vector3(-w * 0.55, y, -l * 0.8), Vector3(-w * 0.55, y, l * 0.7)],     # the back
			[Vector3(w * 0.45, y, l * 0.6), Vector3(w * 0.45, y, -l * 0.7)],       # the belly
			[Vector3(w * 1.25, y * 0.55, -l * 0.55), Vector3(w * 1.25, y * 0.55, l * 0.5)],   # the legs
		]
	return [
		[Vector3(0.0, y, l * 0.42), Vector3(-w * 1.05, y * 0.7, l * 0.42)],
		[Vector3(0.0, y, l * 0.42), Vector3(w * 1.05, y * 0.7, l * 0.42)],
		[Vector3(0.0, y, -l * 0.38), Vector3(-w * 1.05, y * 0.7, -l * 0.38)],
		[Vector3(0.0, y, -l * 0.38), Vector3(w * 1.05, y * 0.7, -l * 0.38)],
	]


## The lines on the cutting board for a quarter with n cuts: n short strokes across the bundle, side by side.
static func table_lines(n: int) -> Array:
	var out: Array = []
	for i in n:
		var z := (float(i) + 0.5) / float(n) * 0.5 - 0.25
		out.append([Vector3(-0.17, 0.27, z), Vector3(0.17, 0.27, z)])
	return out


# ------------------------------------------------------------------ rule checks
static func selftest() -> Array:
	var bad: Array = []
	# the numbers of the design: a deer is 8 cuts of $22 from 4 quarters, a pig 16, a steer 24; predators give no meat
	if cuts_per_quarter("deer") != 2 or cuts_per_quarter("pig") != 4 or cuts_per_quarter("steer") != 6 or cuts_per_quarter("sheep") != 1:
		bad.append("hunt: cuts per quarter (deer 2, pig 4, steer 6, sheep 1)")
	if cuts_per_quarter("wolf") != 0 or lines_of("wolf", SKINNED) != 0 or lines_of("wolf", WHOLE) != 3 or lines_of("deer", SKINNED) != 4:
		bad.append("hunt: a predator is skinned (3 lines) and never quartered; a deer has 4 quarter lines")
	if butcher_price("meat_venison") * 8 != 17600:
		bad.append("hunt: the butcher pays $176 for a deer's 8 cuts")
	if butcher_price("pelt_wolf") != 7000 or butcher_price("pelt_dog") != 3000 or butcher_price("hide_deer") != 4000:
		bad.append("hunt: pelts and hides at the butcher (wolf $70, dog $30, deer hide $40)")
	if butcher_price("antlers") != 0 or butcher_price("egg") != 0 or butcher_price("nope") != 0:
		bad.append("hunt: the butcher buys only meat, hides and pelts")
	# a quarter sold uncut pays 80 % of the cuts in it; all four are worth less than the eight cuts
	if butcher_price("quarter_deer") != 3520 or butcher_price("quarter_deer") * 4 >= butcher_price("meat_venison") * 8:
		bad.append("hunt: a quarter pays 80 % of its cuts")
	for sp: String in SPECIES:
		if cuts_per_quarter(sp) > 0:
			var q := quarter_kind(sp)
			if not Defs.ITEMS.has(q) or int(Defs.ITEMS[q].sell) != butcher_price(q) or quarter_species(q) != sp:
				bad.append("hunt: the item row of %s must exist and carry the 80 %% price" % q)
		if not known(sp):
			bad.append("hunt: %s has no row in Defs.FULL_GAME / FULL_ANIMALS" % sp)
	if quarter_species("quarter_wolf") != "" or quarter_species("meat_venison") != "":
		bad.append("hunt: only animals with cuts have quarters")
	# shots: a deer takes two body hits or one careful hit; a wolf three (a careful one counts double)
	if hit_points("deer") != 2 or hit_points("wolf") != 3 or hit_points("dog") != 2 or shot_damage(true) != 2 or shot_damage(false) != 1:
		bad.append("hunt: hits a deer, a wolf and a wild dog take")
	var p := Vector3(10, 0, 10)
	if not careful(p, 0.0, 1.5, p + Vector3(0, 0.7, 0.5)) or careful(p, 0.0, 1.5, p + Vector3(0, 0.7, -0.3)) or careful(p, 0.0, 1.5, p + Vector3(0, 0.7, 0.1)):
		bad.append("hunt: the front third is the careful shot")
	if not careful(p, PI * 0.5, 1.5, p + Vector3(0.5, 0.7, 0.0)):
		bad.append("hunt: the careful shot turns with the animal")
	# the body can be hit from the side, not when the shot passes a metre over its back
	var side := ray_body(p + Vector3(-20, 0.7, 0), Vector3(1, 0, 0), p, 0.0, "deer")
	if side < 19.0 or side > 20.0 or ray_body(p + Vector3(-20, 2.2, 0), Vector3(1, 0, 0), p, 0.0, "deer") >= 0.0:
		bad.append("hunt: the shot check on a deer's body")
	# noticing: 45 m in the open, about 25 m behind trees; creeping and a wind in your face help, running and an engine hurt
	var w := Vector3(0, 0, 1)
	var me := Vector3(0, 0, 0)
	var deer_down := Vector3(0, 0, 40)     # the wind blows from me to it
	var deer_up := Vector3(0, 0, -40)      # the wind blows from it to me
	var n0 := notice_m(NOTICE_M, 3.0, me, Vector3(40, 0, 0), w, false, false)
	if absf(n0 - 45.0) > 0.01 or absf(notice_m(NOTICE_M, 3.0, me, Vector3(40, 0, 0), w, true, false) - 25.2) > 0.1:
		bad.append("hunt: 45 m in the open, 25 m behind trees")
	if notice_m(NOTICE_M, 3.0, me, deer_down, w, false, false) <= n0 or notice_m(NOTICE_M, 3.0, me, deer_up, w, false, false) >= n0:
		bad.append("hunt: the wind must carry your scent")
	if notice_m(NOTICE_M, 0.0, me, Vector3(40, 0, 0), w, false, false) >= n0 or notice_m(NOTICE_M, 7.0, me, Vector3(40, 0, 0), w, false, false) <= n0 or notice_m(NOTICE_M, 3.0, me, Vector3(40, 0, 0), w, false, true) <= n0:
		bad.append("hunt: creeping is quieter, sprinting and engines louder")
	# the wind: the same for the same day and hour, a unit vector, a name for every direction
	var w1 := wind_to(3, 9.0)
	if not w1.is_equal_approx(wind_to(3, 9.0)) or absf(w1.length() - 1.0) > 0.001 or w1.is_equal_approx(wind_to(4, 9.0)):
		bad.append("hunt: the wind is the same on every PC and new every day")
	if wind_name(Vector3(0, 0, 1)) != "north" or wind_name(Vector3(-1, 0, 0)) != "east" or wind_name(Vector3(1, 0, -1).normalized()) != "south-west":
		bad.append("hunt: the wind's name says where it comes from")
	# lines: three to skin, four to quarter, as many on the board as the quarter has cuts; all of some length
	for st: int in [WHOLE, SKINNED]:
		var ls := lines(st, 1.5, 0.6, 0.45)
		if ls.size() != (SKIN_LINES if st == WHOLE else QUARTER_LINES):
			bad.append("hunt: line count of stage %d" % st)
		for ln: Array in ls:
			if (ln[0] as Vector3).distance_to(ln[1]) < 0.25:
				bad.append("hunt: a cut line shorter than a hand")
	if table_lines(6).size() != 6 or table_lines(1).size() != 1:
		bad.append("hunt: one board line per cut")
	if CUT_CLEAN_SECS >= CUT_SECS or CUT_MIN_SECS > CUT_CLEAN_SECS:
		bad.append("hunt: a steady hand must be faster, and the host's limit below it")
	return bad
