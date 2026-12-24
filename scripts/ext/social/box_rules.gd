class_name SocialBoxRules
extends RefCounted
## Boxing at Snowglove Gym: the numbers and the pure rules (docs/full/GAME_DESIGN.md, section 16, "Boxing").
## Pretend only: nobody is hurt, nothing is lost. The host decides every punch with these functions; the
## unit tests call them directly.

const ROUNDS := 3
const ROUND_SEC := 60.0
const BREAK_SEC := 6.0
const BETS_SEC := 8.0            # both boxers in their corners: time for friends to bet before the bell
const STARS := 3
const STAM_MAX := 100.0

const RING_HALF := 2.75          # inner half size of the ring (metres, square)
const REACH_JAB := 1.95          # metres between the two bodies a jab reaches (a little lag allowed on top)
const REACH_HOOK := 1.7
const LAG := 0.35
const CD_JAB := 0.36             # seconds between two punches of one boxer (host clock)
const CD_HOOK := 0.85
const HOOK_HOLD := 0.28          # right mouse held this long = a hook (shorter = a right jab)

const COST_JAB := 7.0            # stamina a punch costs the puncher
const COST_HOOK := 16.0
const DMG_JAB := 7.0             # stamina a clean hit takes from the other boxer
const DMG_HOOK := 15.0
const BLOCKED_JAB := 3.0         # ... and through a block
const BLOCKED_HOOK := 7.0
const BLOCK_DRAIN := 5.0         # per second while the guard is up
const REGEN := 15.0              # per second while not punching or blocking
const REGEN_WAIT := 0.6          # seconds after a punch before stamina comes back
const TIRED := 32.0              # a clean hook on a boxer below this knocks him down
const DODGE_SEC := 0.38          # a dodge makes a boxer slip punches this long
const DODGE_CD := 0.9
const COUNT_SEC := 0.9           # one number of the referee's count
const COUNT_UP := 4              # a knock-down that is not the last: the round goes on from this number
const COUNT_OUT := 10            # the last star: counted out

const BET_STEP := 1000           # $10 a press
const BET_MAX := 5000            # $50 per friend per fight


## The result of one punch. kind "jab" / "hook"; dist = metres between the two; blocking / dodging = the
## other boxer's guard and slip; tired_other = his stamina. Returns {hit, word, dmg, pts, down}.
static func resolve(kind: String, dist: float, blocking: bool, dodging: bool, other_stam: float) -> Dictionary:
	var hook := kind == "hook"
	var reach := (REACH_HOOK if hook else REACH_JAB) + LAG
	if dist > reach:
		return {"hit": false, "word": "", "dmg": 0.0, "pts": 0, "down": false}
	if dodging:
		return {"hit": false, "word": "SLIP!", "dmg": 0.0, "pts": 0, "down": false}
	if blocking and other_stam > 0.0:
		return {"hit": false, "word": "BLOCK!", "dmg": BLOCKED_HOOK if hook else BLOCKED_JAB, "pts": 0, "down": false}
	var dmg := DMG_HOOK if hook else DMG_JAB
	var down := hook and other_stam < TIRED
	return {"hit": true, "word": "HOOK!" if hook else "JAB!", "dmg": dmg, "pts": 2 if hook else 1, "down": down}


## Can a boxer with this stamina throw this punch? (A worn-out boxer can still jab, slowly.)
static func can_throw(kind: String, stam: float) -> bool:
	return stam >= (COST_HOOK if kind == "hook" else 2.0)


static func cost(kind: String) -> float:
	return COST_HOOK if kind == "hook" else COST_JAB


static func cooldown(kind: String) -> float:
	return CD_HOOK if kind == "hook" else CD_JAB


## Stamina after dt seconds. blocking drains it, rest brings it back.
static func regen(stam: float, dt: float, blocking: bool, since_punch: float) -> float:
	if blocking:
		return maxf(0.0, stam - BLOCK_DRAIN * dt)
	if since_punch < REGEN_WAIT:
		return stam
	return minf(STAM_MAX, stam + REGEN * dt)


## Who wins when the bell ends the last round: [stars a, stars b, points a, points b] -> 0 = a, 1 = b, -1 = a draw.
static func judge(sa: int, sb: int, pa: int, pb: int) -> int:
	if sa != sb:
		return 0 if sa > sb else 1
	if pa != pb:
		return 0 if pa > pb else 1
	return -1


## Keep a point inside the ring (ring space: x, z around the middle).
static func clamp_in(p: Vector2, margin: float = 0.35) -> Vector2:
	var h := RING_HALF - margin
	return Vector2(clampf(p.x, -h, h), clampf(p.y, -h, h))


## What a winning bet brings back (the stake twice; a draw gives the stake back).
static func payout(stake: int, side: int, winner: int) -> int:
	if winner < 0:
		return stake
	return stake * 2 if side == winner else 0


## Rule checks for the unit tests.
static func selftest() -> Array:
	var bad: Array = []
	if resolve("jab", 3.5, false, false, 100.0).hit:
		bad.append("box: a jab from 3.5 m must miss")
	if not resolve("jab", 1.5, false, false, 100.0).hit:
		bad.append("box: a jab from 1.5 m must land")
	if resolve("hook", 1.5, false, true, 100.0).hit or resolve("hook", 1.5, false, true, 100.0).word != "SLIP!":
		bad.append("box: a dodge slips the punch")
	var b := resolve("hook", 1.5, true, false, 50.0)
	if b.hit or b.down or float(b.dmg) <= 0.0:
		bad.append("box: a block stops the hook but costs stamina")
	if not resolve("hook", 1.5, false, false, 20.0).down or resolve("hook", 1.5, false, false, 80.0).down or resolve("jab", 1.5, false, false, 5.0).down:
		bad.append("box: only a clean hook on a tired boxer knocks down")
	if regen(50.0, 1.0, true, 5.0) >= 50.0 or regen(50.0, 1.0, false, 5.0) <= 50.0 or regen(50.0, 1.0, false, 0.1) != 50.0:
		bad.append("box: stamina drains while blocking, waits after a punch, then comes back")
	if judge(3, 2, 0, 9) != 0 or judge(2, 2, 4, 9) != 1 or judge(1, 1, 5, 5) != -1:
		bad.append("box: judging by stars, then points")
	if payout(1000, 0, 0) != 2000 or payout(1000, 1, 0) != 0 or payout(1000, 1, -1) != 1000:
		bad.append("box: bet payouts")
	if clamp_in(Vector2(9, -9)).length() > RING_HALF * 1.5:
		bad.append("box: clamp in the ring")
	if can_throw("hook", 10.0) or not can_throw("jab", 10.0):
		bad.append("box: a tired boxer cannot hook")
	return bad
