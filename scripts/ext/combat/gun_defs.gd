class_name GunDefs
extends RefCounted
## The gun rack at Bonk & Bramble Outfitters (combat seat): cartoon guns from made-up makers, bloodless.
## Nobody gets hurt: a hit knocks a friend over like a punch, makes the bear back off, pops a range target.
## Every number the host checks a shot against lives here, so the unit tests check exactly these rules.
## The ranch owns what it buys (Game.inventory, like the toy gear); ammo is counted in rounds in the
## ranch storage ("am_*" items) and loaded into the gun a player holds (the host keeps that count).

## Shop order on the rack. Keys are also the ranch storage item ids (data/defs.gd has their names).
const LIST := ["g_pistol", "g_revolver", "g_lever", "g_double", "g_pump", "g_scoped", "g_flare", "g_spud", "g_rocket"]

## kind: "hitscan" = bullet / shot (instant, a tracer), "arc" = a slow thing that flies in an arc
## (flare, potato, firework). hold: "pistol" = one hand (two when aiming), "long" = two hands, butt at
## the shoulder. bear = damage to the bear (it has CombatExt.BEAR_HP); push = how far a friend tumbles.
## cd = seconds between shots; mag = rounds the gun holds; reload = seconds for the whole reload, or per
## round when per_round is true (tube magazines: they can be topped up and fired in between).
## spread = radians at the hip, aim_spread = radians while aiming; pellets > 1 = a shotgun.
## recoil = how far the muzzle kicks up (radians); kick = camera kick; speed = m/s for "arc" shots.
const GUNS := {
	"g_pistol": {"name": "Snowcap Auto", "maker": "Juniper Arms", "price": 12000, "kind": "hitscan", "hold": "pistol",
		"ammo": "am_pistol", "mag": 10, "reload": 1.35, "per_round": false, "cd": 0.2, "range": 45.0,
		"spread": 0.035, "aim_spread": 0.008, "pellets": 1, "bear": 3, "push": 2.6, "recoil": 0.16, "kick": 0.012,
		"desc": "Light and quick. Ten shots, fast reload."},
	"g_revolver": {"name": "Peacemaker Six", "maker": "Juniper Arms", "price": 16000, "kind": "hitscan", "hold": "pistol",
		"ammo": "am_pistol", "mag": 6, "reload": 2.1, "per_round": false, "cd": 0.42, "range": 50.0,
		"spread": 0.03, "aim_spread": 0.005, "pellets": 1, "bear": 5, "push": 3.3, "recoil": 0.32, "kick": 0.022,
		"desc": "Six big booms. Hits harder than the auto."},
	"g_lever": {"name": "Frontier Lever Rifle", "maker": "Hollis & Pine", "price": 26000, "kind": "hitscan", "hold": "long",
		"ammo": "am_rifle", "mag": 8, "reload": 0.42, "per_round": true, "cd": 0.75, "range": 90.0,
		"spread": 0.03, "aim_spread": 0.003, "pellets": 1, "bear": 7, "push": 3.7, "recoil": 0.14, "kick": 0.02,
		"desc": "Work the lever between shots. Loads round by round."},
	"g_double": {"name": "Twin Holly Coach Gun", "maker": "Bramblewood", "price": 22000, "kind": "hitscan", "hold": "long",
		"ammo": "am_shell", "mag": 2, "reload": 1.7, "per_round": false, "cd": 0.28, "range": 24.0,
		"spread": 0.075, "aim_spread": 0.06, "pellets": 8, "bear": 10, "push": 5.0, "recoil": 0.3, "kick": 0.04,
		"desc": "Two barrels, two huge blasts. Close range only."},
	"g_pump": {"name": "Thunder Pump 12", "maker": "Bramblewood", "price": 30000, "kind": "hitscan", "hold": "long",
		"ammo": "am_shell", "mag": 6, "reload": 0.5, "per_round": true, "cd": 0.85, "range": 28.0,
		"spread": 0.065, "aim_spread": 0.05, "pellets": 7, "bear": 9, "push": 4.6, "recoil": 0.24, "kick": 0.034,
		"desc": "Rack it, blast it. Six shells, loads one at a time."},
	"g_scoped": {"name": "Longhorn Scout", "maker": "Hollis & Pine", "price": 42000, "kind": "hitscan", "hold": "long",
		"ammo": "am_rifle", "mag": 5, "reload": 2.5, "per_round": false, "cd": 1.3, "range": 170.0,
		"spread": 0.05, "aim_spread": 0.0008, "pellets": 1, "bear": 14, "push": 4.3, "recoil": 0.2, "kick": 0.03, "scope": true,
		"desc": "Hold right mouse for the scope. One careful shot."},
	"g_flare": {"name": "Northstar Flare Pistol", "maker": "Tinsel Town Signal Co.", "price": 9000, "kind": "arc", "hold": "pistol",
		"ammo": "am_flare", "mag": 1, "reload": 1.3, "per_round": false, "cd": 0.9, "range": 70.0, "speed": 38.0,
		"spread": 0.02, "aim_spread": 0.01, "pellets": 1, "bear": 3, "push": 2.4, "recoil": 0.3, "kick": 0.018, "scare": 3.0,
		"desc": "A red star that lights up the night. Bears hate it."},
	"g_spud": {"name": "Spud Thumper", "maker": "Bramble's Own", "price": 11000, "kind": "arc", "hold": "long",
		"ammo": "am_spud", "mag": 1, "reload": 1.5, "per_round": false, "cd": 1.0, "range": 45.0, "speed": 30.0,
		"spread": 0.03, "aim_spread": 0.015, "pellets": 1, "bear": 6, "push": 6.0, "recoil": 0.22, "kick": 0.03,
		"desc": "Fires potatoes. The biggest tumble in the shop."},
	"g_rocket": {"name": "Jolly Starburst Launcher", "maker": "Tinsel Town Fireworks", "price": 24000, "kind": "arc", "hold": "long",
		"ammo": "am_rocket", "mag": 1, "reload": 1.9, "per_round": false, "cd": 1.4, "range": 60.0, "speed": 34.0,
		"spread": 0.02, "aim_spread": 0.01, "pellets": 1, "bear": 9, "push": 5.4, "recoil": 0.18, "kick": 0.03, "scare": 2.0, "blast": 2.6,
		"desc": "A firework that pops in a burst of colour."},
}

## Ammo boxes: id -> name, rounds per box, price (cents) per box.
const AMMO_LIST := ["am_pistol", "am_rifle", "am_shell", "am_flare", "am_spud", "am_rocket"]
const AMMO := {
	"am_pistol": {"name": "Pistol rounds", "box": 24, "price": 1200, "desc": "Snowcap Auto and Peacemaker Six"},
	"am_rifle": {"name": "Rifle rounds", "box": 20, "price": 2000, "desc": "Frontier Lever and Longhorn Scout"},
	"am_shell": {"name": "Shotgun shells", "box": 16, "price": 1600, "desc": "Coach gun and pump"},
	"am_flare": {"name": "Signal flares", "box": 6, "price": 1200, "desc": "Northstar Flare Pistol"},
	"am_spud": {"name": "Seed potatoes", "box": 12, "price": 600, "desc": "Spud Thumper"},
	"am_rocket": {"name": "Starburst rockets", "box": 4, "price": 2000, "desc": "Jolly Starburst Launcher"},
}

## ---- host checks (CombatExt.selftest runs the unit tests on these)
const RATE_SLACK := 0.72        # a shot may arrive this fraction of the gun's cd after the last (network jitter)
const MUZZLE_SLACK := 2.8       # the muzzle must be this close to where the host sees the shooter's chest
const ON_RAY := 0.35            # a claimed hit point must lie this close to the aimed line (+ the spread cone)
const PLAYER_NEAR := 1.7        # a friend who was hit must stand this close to the hit point on the host
const BEAR_NEAR := 2.4
const FALLOFF_FROM := 30.0      # metres: hits on the bear lose strength after this ...
const FALLOFF_TO := 75.0        # ... and do nothing past this (shoot it from afar and it only gets angry)


static func is_gun(id: String) -> bool:
	return GUNS.has(id)


static func stats(id: String) -> Dictionary:
	return GUNS.get(id, {})


static func label(id: String) -> String:
	if GUNS.has(id):
		return String(GUNS[id].name)
	if AMMO.has(id):
		return String(AMMO[id].name)
	return id


static func index_of(id: String) -> int:
	return LIST.find(id)


static func id_at(i: int) -> String:
	return String(LIST[i]) if i >= 0 and i < LIST.size() else ""


static func ammo_index(id: String) -> int:
	return AMMO_LIST.find(id)


static func ammo_at(i: int) -> String:
	return String(AMMO_LIST[i]) if i >= 0 and i < AMMO_LIST.size() else ""


static func long_gun(id: String) -> bool:
	return String(stats(id).get("hold", "")) == "long"


static func owned(id: String) -> bool:
	return GUNS.has(id) and int(Game.inventory.get(id, 0)) > 0


## Rounds of this ammo in the ranch storage (loaded ones included: they are only taken away when fired).
static func stock(ammo: String) -> int:
	return maxi(0, int(Game.inventory.get(ammo, 0)))


## Seconds a full reload takes from `loaded` with `free_rounds` in storage; [seconds, rounds it adds].
static func reload_plan(id: String, loaded: int, free_rounds: int) -> Array:
	var s := stats(id)
	if s.is_empty():
		return [0.0, 0]
	var want := mini(int(s.mag) - loaded, maxi(0, free_rounds))
	if want <= 0:
		return [0.0, 0]
	if bool(s.per_round):
		return [float(s.reload) * want + 0.25, want]
	return [float(s.reload), want]


## Rounds a per-round reload has put in after `elapsed` seconds (a tube gun can stop reloading to shoot).
static func rounds_after(id: String, elapsed: float, planned: int) -> int:
	var s := stats(id)
	if s.is_empty():
		return 0
	if not bool(s.per_round):
		return planned if elapsed >= float(s.reload) - 0.05 else 0
	return clampi(int(floor((elapsed - 0.15) / float(s.reload))), 0, planned)


## May this shot come now? (seconds since the last accepted shot of this player)
static func rate_ok(id: String, since_last: float) -> bool:
	var s := stats(id)
	return not s.is_empty() and since_last >= float(s.cd) * RATE_SLACK


## Does the muzzle sit where the host sees the shooter? (chest = shooter position + 1.3 m up)
static func muzzle_ok(muzzle: Vector3, shooter_pos: Vector3, shooter_speed: float) -> bool:
	if not muzzle.is_finite():
		return false
	return muzzle.distance_to(shooter_pos + Vector3(0, 1.3, 0)) <= MUZZLE_SLACK + clampf(shooter_speed * 0.25, 0.0, 3.0)


## Is the claimed hit point on the aimed line and within the gun's range? (dir must be a unit vector)
static func on_line(id: String, muzzle: Vector3, dir: Vector3, point: Vector3) -> bool:
	var s := stats(id)
	if s.is_empty() or not point.is_finite() or not dir.is_finite() or absf(dir.length() - 1.0) > 0.02:
		return false
	var to := point - muzzle
	var along := to.dot(dir)
	if along < -0.2 or along > float(s.range) * 1.04 + 0.5:
		return false
	var off := (to - dir * along).length()
	var cone := float(s.spread) * maxf(1.0, float(s.pellets) * 0.25) + 0.01
	if String(s.kind) == "arc":
		# an arc drops under the aimed line: allow the fall of a thrown thing
		var t := maxf(along, 0.0) / maxf(float(s.speed), 1.0)
		return off <= ON_RAY + cone * along + 4.9 * t * t + 1.0
	return off <= ON_RAY + cone * along


## Is the target (where the host sees it) close enough to the claimed hit point?
static func target_near(kind: String, target_pos: Vector3, point: Vector3, target_speed: float = 0.0) -> bool:
	if not target_pos.is_finite() or not point.is_finite():
		return false
	var lim := BEAR_NEAR if kind == "bear" else PLAYER_NEAR
	lim += clampf(target_speed * 0.2, 0.0, 2.0)
	var d := target_pos - point
	return d.length() <= lim + (1.0 if kind == "player" else 0.0)   # players: chest point vs. feet position


## Damage to the bear from a hit at `dist` metres (pellets: the share of the shot that landed).
static func bear_damage(id: String, dist: float, pellets_hit: int = 1) -> int:
	var s := stats(id)
	if s.is_empty():
		return 0
	var base := float(s.bear)
	if int(s.pellets) > 1:
		base *= clampf(float(pellets_hit) / float(s.pellets), 0.0, 1.0)
	var k := 1.0 - clampf((dist - FALLOFF_FROM) / (FALLOFF_TO - FALLOFF_FROM), 0.0, 1.0)
	return int(round(base * k)) if base * k >= 0.5 else 0


## How far a friend tumbles from a hit (stronger gun = bigger tumble), along the shot.
static func push_for(id: String, dir: Vector3, pellets_hit: int = 1) -> Vector3:
	var s := stats(id)
	var p := float(s.get("push", 2.6))
	if int(s.get("pellets", 1)) > 1:
		p *= lerpf(0.55, 1.0, clampf(float(pellets_hit) / float(s.pellets), 0.0, 1.0))
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3(0, 0, -1)
	return flat * p + Vector3(0.0, 2.2 + p * 0.25, 0.0)


## The same spread on every PC: pellet / shot k of shot number seq turns the aimed direction by this.
static func spread_dir(dir: Vector3, spread: float, seq: int, k: int) -> Vector3:
	if spread <= 0.0:
		return dir
	var h := absi(hash(seq * 131 + k * 7919 + 17))
	var a := float(h % 6283) / 1000.0
	var r := sqrt(float((h / 6283) % 1000) / 1000.0) * spread
	if k == 0 and spread > 0.04:
		r *= 0.3   # a shotgun's first pellet flies near the middle
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	return (dir + side * cos(a) * r + up * sin(a) * r).normalized()


## Rule checks for the unit tests. Empty list = all good.
static func selftest() -> Array:
	var bad: Array = []
	if LIST.size() < 8:
		bad.append("guns: the rack must hold at least 8 guns")
	var seen := {}
	for id: String in LIST:
		var s: Dictionary = GUNS[id]
		if int(s.price) <= 0 or int(s.price) > 100000:
			bad.append("guns: %s price out of range" % id)
		if not AMMO.has(String(s.ammo)):
			bad.append("guns: %s uses unknown ammo" % id)
		if int(s.mag) < 1 or float(s.cd) < 0.15 or float(s.range) < 10.0 or float(s.push) > 7.0:
			bad.append("guns: %s numbers out of range" % id)
		var key := "%s/%s/%s/%s" % [s.cd, s.range, s.mag, s.bear]
		if seen.has(key):
			bad.append("guns: %s feels the same as %s" % [id, seen[key]])
		seen[key] = id
		if id_at(index_of(id)) != id:
			bad.append("guns: index round trip %s" % id)
		if String(s.name).to_lower().contains("colt") or String(s.maker).to_lower().contains("remington"):
			bad.append("guns: %s must have a made-up name" % id)
	if id_at(-1) != "" or id_at(99) != "":
		bad.append("guns: bad index must mean no gun")
	# fire rate: the revolver may not fire twice in 0.1 s, but a shot a little early (jitter) is fine
	if rate_ok("g_revolver", 0.1) or not rate_ok("g_revolver", 0.36) or rate_ok("nope", 5.0):
		bad.append("guns: fire-rate rule")
	# the muzzle must be at the shooter
	var me := Vector3(10, 0, 10)
	if not muzzle_ok(me + Vector3(0.4, 1.4, -0.6), me, 0.0) or muzzle_ok(me + Vector3(8, 1.3, 0), me, 0.0) or muzzle_ok(Vector3.INF, me, 0.0):
		bad.append("guns: muzzle rule")
	# a hit point must lie on the aimed line and within range
	var m := Vector3(0, 1.5, 0)
	var fwd := Vector3(0, 0, -1)
	if not on_line("g_lever", m, fwd, m + fwd * 40.0) or on_line("g_lever", m, fwd, m + fwd * 40.0 + Vector3(6, 0, 0)):
		bad.append("guns: on-line rule (rifle)")
	if on_line("g_double", m, fwd, m + fwd * 60.0) or not on_line("g_double", m, fwd, m + fwd * 15.0 + Vector3(0.8, 0, 0)):
		bad.append("guns: shotgun range / spread rule")
	if on_line("g_lever", m, Vector3(0, 0, -3), m + fwd * 5.0) or on_line("g_lever", m, fwd, m - fwd * 5.0):
		bad.append("guns: a non-unit direction or a point behind must be refused")
	if not on_line("g_spud", m, fwd, m + fwd * 30.0 - Vector3(0, 3.0, 0)):
		bad.append("guns: an arc may drop under the line")
	# targets near the hit point
	if not target_near("player", Vector3(0, 0, -20), Vector3(0, 1.2, -20)) or target_near("player", Vector3(5, 0, -20), Vector3(0, 1.2, -20)):
		bad.append("guns: target-near rule")
	# reload: a box magazine reloads at once, a tube round by round; never more than the storage has
	var p1: Array = reload_plan("g_revolver", 2, 100)
	var p2: Array = reload_plan("g_pump", 0, 3)
	var p3: Array = reload_plan("g_pistol", 10, 50)
	if int(p1[1]) != 4 or int(p2[1]) != 3 or float(p2[0]) < 1.4 or int(p3[1]) != 0:
		bad.append("guns: reload plan")
	if rounds_after("g_pump", 1.2, 6) != 2 or rounds_after("g_revolver", 1.0, 6) != 0 or rounds_after("g_revolver", 2.2, 6) != 6:
		bad.append("guns: rounds loaded so far")
	# the bear: close hits count fully, far ones fade out, a shotgun counts the pellets that landed
	if bear_damage("g_lever", 10.0) != 7 or bear_damage("g_lever", 200.0) != 0 or bear_damage("g_double", 5.0, 4) != 5:
		bad.append("guns: bear damage")
	# friends: the potato cannon throws further than the pistol; always forward and up, capped
	var pp := push_for("g_spud", fwd)
	if pp.length() <= push_for("g_pistol", fwd).length() or pp.z >= 0.0 or pp.y <= 0.0 or pp.length() > 9.0:
		bad.append("guns: push rule")
	# the same pellets on every PC, inside the cone
	var d1 := spread_dir(fwd, 0.07, 42, 3)
	if not d1.is_equal_approx(spread_dir(fwd, 0.07, 42, 3)) or d1.angle_to(fwd) > 0.075 or d1.is_equal_approx(spread_dir(fwd, 0.07, 43, 3)):
		bad.append("guns: pellet spread")
	return bad
