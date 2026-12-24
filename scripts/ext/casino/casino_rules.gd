class_name CasinoRules
extends RefCounted
## The Lucky Reindeer: pretend chips only. Pure rules (no nodes): symbols, reel strips, pay tables,
## the exact return of every game over its whole outcome space, and the limits that keep the ranch safe.

## One chip, in cents ($1). Chips are bought from the shared ranch wallet and cashed back into it.
const CHIP := 100
## Chips one player may BUY per game day (cashing out never counts). Keeps the ranch from being ruined.
const DAILY_CAP := 50
## Most chips one player may hold.
const MAX_HOLD := 500
const BET_MIN := 1
const BET_MAX := 5
## What the panel offers at the counter.
const BUY_STEPS: Array[int] = [5, 10, 25]

## Symbols on the reels (our own drawings, see CasinoReels.draw_symbol).
const HOLLY := 0
const COCOA := 1
const BELL := 2
const STAR := 3
const DEER := 4
const SYMBOL_NAMES: Array[String] = ["Holly", "Cocoa", "Bell", "Star", "Reindeer"]

## Three reels, ten stops each. Same mix on every reel (4 holly, 3 cocoa, 1 bell, 1 star, 1 reindeer),
## different order so the reels do not look alike.
const STRIPS: Array = [
	[HOLLY, COCOA, HOLLY, BELL, HOLLY, COCOA, STAR, HOLLY, COCOA, DEER],
	[COCOA, HOLLY, DEER, HOLLY, COCOA, BELL, HOLLY, COCOA, HOLLY, STAR],
	[HOLLY, BELL, COCOA, HOLLY, STAR, COCOA, HOLLY, DEER, HOLLY, COCOA],
]
## Three of a kind: symbol -> times the bet (the bet itself included).
const THREE := {DEER: 50, STAR: 25, BELL: 25, COCOA: 8, HOLLY: 4}
const TWO_DEER := 4      # exactly two reindeer anywhere
const WARM_MIX := 1      # all three are holly or cocoa, mixed: the bet comes back

## Prize wheel, 24 slices clockwise from the top; number = times the bet (0 = the wheel keeps it).
const WHEEL: Array[int] = [10, 0, 1, 0, 0, 2, 0, 0, 1, 0, 0, 0, 5, 0, 1, 0, 0, 2, 0, 0, 1, 0, 0, 0]

## Machines in the hall: 0..4 are slot machines (a row on the east wall), 5 is the prize wheel.
const MACHINES := 6
const WHEEL_ID := 5
const KIND: Array[String] = ["slot", "slot", "slot", "slot", "slot", "wheel"]
const TITLE: Array[String] = ["Holly Jolly Reels", "Holly Jolly Reels", "Holly Jolly Reels", "Holly Jolly Reels", "Holly Jolly Reels", "Wreath Wheel"]
## How long the host keeps a machine busy after a spin (the animation on every PC runs inside this).
const BUSY_MS: Array[int] = [2700, 2700, 2700, 2700, 2700, 5200]


## Times the bet a slot result pays (0 = nothing). a, b, c are SYMBOLS.
static func slot_pay(a: int, b: int, c: int) -> int:
	if a == b and b == c:
		return int(THREE.get(a, 0))
	var deer := int(a == DEER) + int(b == DEER) + int(c == DEER)
	if deer == 2:
		return TWO_DEER
	var warm := func(s: int) -> bool: return s == HOLLY or s == COCOA
	if warm.call(a) and warm.call(b) and warm.call(c):
		return WARM_MIX
	return 0


## Symbols on the payline for three stop positions.
static func slot_symbols(stops: Array) -> Array[int]:
	var out: Array[int] = []
	for i in 3:
		var strip: Array = STRIPS[i]
		out.append(int(strip[posmod(int(stops[i]), strip.size())]))
	return out


static func slot_pay_stops(stops: Array) -> int:
	var s := slot_symbols(stops)
	return slot_pay(s[0], s[1], s[2])


## Exact return of the slot machine in tenths of a percent (1000 = everything comes back),
## worked out over every one of the 10 x 10 x 10 stop combinations - no sampling.
static func slot_rtp_permille() -> int:
	var total := 0
	var n := 0
	for a in (STRIPS[0] as Array).size():
		for b in (STRIPS[1] as Array).size():
			for c in (STRIPS[2] as Array).size():
				total += slot_pay_stops([a, b, c])
				n += 1
	return int(round(total * 1000.0 / n))


## Chance (in tenths of a percent) that a slot spin pays anything at all.
static func slot_hit_permille() -> int:
	var hits := 0
	var n := 0
	for a in 10:
		for b in 10:
			for c in 10:
				hits += int(slot_pay_stops([a, b, c]) > 0)
				n += 1
	return int(round(hits * 1000.0 / n))


## Exact return of the prize wheel in tenths of a percent (every slice equally likely).
static func wheel_rtp_permille() -> int:
	var total := 0
	for m: int in WHEEL:
		total += m
	return int(round(total * 1000.0 / WHEEL.size()))


## The odds card: plain lines for the panel and the little cards in the hall.
static func odds_lines(kind: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if kind == "wheel":
		out.append("WREATH WHEEL  -  24 slices, each as likely")
		var count := {}
		for m: int in WHEEL:
			count[m] = int(count.get(m, 0)) + 1
		for m: int in [10, 5, 2, 1, 0]:
			if count.has(m):
				out.append("%2d of 24   %s" % [int(count[m]), ("pays %d x bet" % m) if m > 0 else "the wheel keeps the bet"])
		out.append("Gives back %s of all bets on average." % pct(wheel_rtp_permille()))
	else:
		out.append("HOLLY JOLLY REELS  -  each reel: 4 holly, 3 cocoa,")
		out.append("1 bell, 1 star, 1 reindeer (10 stops, all equally likely)")
		for s: int in [DEER, STAR, BELL, COCOA, HOLLY]:
			out.append("3 x %s   pays %d x bet" % [SYMBOL_NAMES[s], int(THREE[s])])
		out.append("2 x Reindeer   pays %d x bet" % TWO_DEER)
		out.append("Holly + cocoa mixed   bet back")
		out.append("Something pays on %s of spins." % pct(slot_hit_permille()))
		out.append("Gives back %s of all bets on average." % pct(slot_rtp_permille()))
	return out


static func pct(permille: int) -> String:
	return "%d.%d%%" % [permille / 10, permille % 10]
