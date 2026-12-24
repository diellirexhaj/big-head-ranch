class_name ArcadeChimney
extends ArcadeGame
## "Chimney Chuck": fly the sleigh over the sleeping town and drop presents down the chimneys.
## The town scrolls by under you and a present falls straight down, so let go a little early.
## A house that leaves the screen without its present costs a heart (three hearts). Presents in a row
## build a streak that is worth more; a present on a roof or in the snow breaks the streak.
## Every 7th house is a golden one (bonus). Our own little game.

const GROUND := 108.0
const SLED_Y := 15.0
const FALL := 60.0          # pixels per second a present falls
const COOL := 0.3           # seconds between two drops
const HEARTS := 3
const MAX_STREAK := 10
const GOLD_BONUS := 40
const HEART_EVERY := 12     # a heart back every 12 deliveries (never more than 3)
const CHIM_W := 6.0
const CHIM_H := 7.0
const WALLS: Array[Color] = [Color("#a8443a"), Color("#3f6fb0"), Color("#3f8a5c"), Color("#c9a26a"), Color("#8a5aa8")]

var houses: Array = []      # {x, w, h, cx, gold, done, wall, lazy}
var drops: Array[Vector2] = []
var puffs: Array = []       # [Vector2, seconds left, Color]
var sled_x := 40.0
var speed := 26.0
var hearts := HEARTS
var streak := 0
var delivered := 0
var cool := 0.0
var _n := 0


func _init() -> void:
	game_id = "chimney"
	title = "CHIMNEY CHUCK"
	max_score = 50000
	controls = "Space: Drop a present      Left / Right: Slide the sleigh"
	super()


## Points for one present down a chimney: 10, plus 5 for every present before it in the streak (up to 10),
## plus a bonus on a golden house.
static func points(streak_before: int, gold: bool) -> int:
	return 10 + 5 * clampi(streak_before, 0, MAX_STREAK) + (GOLD_BONUS if gold else 0)


## How fast the town scrolls after n deliveries (pixels per second).
static func speed_for(n: int) -> float:
	return minf(22.0 + 1.0 * n, 58.0)


func reset(_demo: bool) -> void:
	houses.clear()
	drops.clear()
	puffs.clear()
	sled_x = 40.0
	hearts = HEARTS
	streak = 0
	delivered = 0
	cool = 0.0
	_n = 0
	speed = speed_for(0)
	var x := 70.0
	while x < W + 40:
		x = _spawn(x)


func _spawn(x: float) -> float:
	var w := float(rng.randi_range(22, 34))
	var ht := float(rng.randi_range(20, 46))
	var hs := {
		"x": x, "w": w, "h": ht,
		"cx": float(rng.randi_range(3, int(w) - 10)),
		"gold": _n % 7 == 6,
		"done": false,
		"wall": WALLS[rng.randi_range(0, WALLS.size() - 1)],
		"lazy": rng.randf() < 0.12,   # the demo player lets this one go by (so demo runs end)
	}
	_n += 1
	houses.append(hs)
	return x + w + float(rng.randi_range(12, 30))


func _chim_top(hs: Dictionary) -> float:
	return GROUND - float(hs.h) - CHIM_H


func tick() -> void:
	# the sleigh slides a little left / right
	sled_x = clampf(sled_x + float(in_x) * 55.0 * DT, 10.0, 96.0)
	cool = maxf(0.0, cool - DT)
	if a_tap and cool <= 0.0 and drops.size() < 2:
		drops.append(Vector2(sled_x + 4.0, SLED_Y + 7.0))
		cool = COOL
		sound.emit("jump")
	# the town scrolls by
	var mv := speed * DT
	for hs: Dictionary in houses:
		hs.x = float(hs.x) - mv
	while not houses.is_empty() and float(houses[0].x) + float(houses[0].w) < 0.0:
		var gone: Dictionary = houses.pop_front()
		if not gone.done:
			lose_heart()
			if mode != PLAY and mode != ATTRACT:
				return
	var last: Dictionary = houses[-1] if not houses.is_empty() else {}
	var end_x := float(last.x) + float(last.w) if not last.is_empty() else 0.0
	if end_x < W + 30:
		_spawn(maxf(end_x + float(rng.randi_range(12, 30)), W + 4.0))
	# presents fall
	var keep: Array[Vector2] = []
	for d in drops:
		var y0 := d.y + 5.0
		d.y += FALL * DT
		var bottom := d.y + 5.0
		var landed := false
		for hs: Dictionary in houses:
			var cl := float(hs.x) + float(hs.cx)
			var top := _chim_top(hs)
			if not hs.done and d.x >= cl - 1.5 and d.x <= cl + CHIM_W + 1.5 and y0 < top + 2.0 and bottom >= top:
				deliver(hs)
				puffs.append([Vector2(cl + 3.0, top - 3.0), 0.5, C_GOLD])
				landed = true
				break
			var roof := GROUND - float(hs.h)
			var on_chim := d.x >= cl - 1.5 and d.x <= cl + CHIM_W + 1.5 and bottom >= top
			if (d.x >= float(hs.x) - 2.0 and d.x <= float(hs.x) + float(hs.w) + 2.0 and bottom >= roof) or on_chim:
				splat(Vector2(d.x, minf(bottom, roof if not on_chim else top)))
				landed = true
				break
		if not landed and bottom >= GROUND:
			splat(Vector2(d.x, GROUND))
			landed = true
		if not landed:
			keep.append(d)
	drops = keep
	for p: Array in puffs:
		p[1] = float(p[1]) - DT
	puffs = puffs.filter(func(p: Array) -> bool: return float(p[1]) > 0.0)


## A present went down the chimney of house hs.
func deliver(hs: Dictionary) -> void:
	hs.done = true
	score = mini(score + points(streak, bool(hs.gold)), max_score)
	streak += 1
	delivered += 1
	speed = speed_for(delivered)
	if delivered % HEART_EVERY == 0:
		hearts = mini(hearts + 1, HEARTS)
	sound.emit("bonus" if bool(hs.gold) else "pick")


## A present landed on a roof or in the snow: the streak is gone.
func splat(at: Vector2) -> void:
	streak = 0
	puffs.append([at, 0.35, C_SNOW])


## A house went by without its present.
func lose_heart() -> void:
	hearts -= 1
	streak = 0
	sound.emit("crash")
	if hearts <= 0:
		end_game()


## Demo player: lets go when the chimney will be right under the present as it lands.
func pilot() -> void:
	in_x = 0
	if cool > 0.0 or not drops.is_empty():
		return
	var px := sled_x + 4.0
	for hs: Dictionary in houses:
		if hs.done:
			continue
		var top := _chim_top(hs)
		var t := (top - (SLED_Y + 12.0)) / FALL
		var land := float(hs.x) + float(hs.cx) + CHIM_W * 0.5 - speed * t
		if land < px - 3.0:
			continue
		if land <= px + 1.5 and not bool(hs.lazy):
			a_tap = true
		return


# ---- drawing --------------------------------------------------------------------------------------
func paint() -> void:
	# night sky, lighter near the hills
	px(0, 0, W, H, C_BG)
	px(0, 60, W, 30, Color("#101848"))
	px(0, 80, W, 30, Color("#16205a"))
	for i in 22:
		var sx := float((i * 37 + 11) % W)
		var sy := float(14 + (i * 23) % 50)
		if fmod(clock + i * 0.37, 2.0) < 1.7:
			px(sx, sy, 1, 1, C_ICE if i % 3 else C_GOLD)
	# moon
	px(132, 18, 10, 10, Color("#fff4cf"))
	px(130, 20, 14, 6, Color("#fff4cf"))
	px(136, 19, 3, 3, Color("#f0e2b0"))
	# far hills (slow)
	var off := fmod(clock * speed * 0.25, 40.0)
	for i in 6:
		var hx := i * 40.0 - off
		px(hx, 88, 40, 20, Color("#1f2a66"))
		px(hx + 8, 82, 24, 6, Color("#1f2a66"))
		px(hx + 14, 78, 12, 4, Color("#1f2a66"))
		px(hx + 14, 78, 12, 1, Color("#3a4a8a"))
	# houses
	for hs: Dictionary in houses:
		_house(hs)
	# ground snow
	px(0, GROUND, W, H - GROUND, C_SNOW)
	px(0, GROUND, W, 1, C_ICE)
	# presents in the air
	for d in drops:
		px(d.x - 2, d.y, 5, 5, C_RED)
		px(d.x, d.y, 1, 5, C_GOLD)
		px(d.x - 2, d.y + 2, 5, 1, C_GOLD)
	for p: Array in puffs:
		var at: Vector2 = p[0]
		var c: Color = p[2]
		var r := 2.0 + (0.5 - float(p[1])) * 8.0
		px(at.x - r, at.y - 1, 1, 1, c)
		px(at.x + r, at.y - 1, 1, 1, c)
		px(at.x, at.y - r, 1, 1, c)
		px(at.x - r * 0.7, at.y - r * 0.7, 1, 1, c)
		px(at.x + r * 0.7, at.y - r * 0.7, 1, 1, c)
	_sleigh()
	hud()
	# hearts and streak on the snow
	for i in HEARTS:
		var c := C_RED if i < hearts else C_DIM
		var hx := 4.0 + i * 9.0
		px(hx, 112, 2, 2, c)
		px(hx + 3, 112, 2, 2, c)
		px(hx, 113, 5, 2, c)
		px(hx + 1, 115, 3, 1, c)
		px(hx + 2, 116, 1, 1, c)
	if streak >= 2:
		var s := "STREAK %d" % streak
		text(W - text_w(s) - 4, 112, s, C_ORANGE)


func _house(hs: Dictionary) -> void:
	var x := floorf(float(hs.x))
	var w := float(hs.w)
	var ht := float(hs.h)
	var roof := GROUND - ht
	var wall: Color = hs.wall
	var done := bool(hs.done)
	# walls and a snowy roof
	px(x, roof + 6, w, ht - 6, wall)
	px(x - 2, roof + 3, w + 4, 4, Color("#5a2f2a") if wall != WALLS[0] else Color("#3c2a5c"))
	px(x - 2, roof, w + 4, 3, C_SNOW)
	# windows: dark until the present arrives, then warm and lit
	var lit := Color("#ffd27a") if done else Color("#1b2452")
	var wy := roof + 10
	while wy < GROUND - 8:
		var wx := x + 4
		while wx < x + w - 6:
			px(wx, wy, 4, 4, lit)
			wx += 9
		wy += 9
	px(x + floorf(w * 0.5) - 2, GROUND - 7, 5, 7, Color("#3a2418"))
	# the chimney (gold on a bonus house), a soft smoke puff when it still waits for a present
	var cl := x + float(hs.cx)
	var top := GROUND - ht - CHIM_H
	var cc := C_GOLD if bool(hs.gold) else Color("#8a3b2e")
	px(cl, top, CHIM_W, CHIM_H + 1, cc)
	px(cl - 1, top, CHIM_W + 2, 2, C_SNOW)
	if not done:
		var bob := fmod(clock * 1.5 + float(hs.cx), 3.0)
		px(cl + 2, top - 4 - bob, 2, 2, Color("#8a93b8"))
		if bool(hs.gold) and fmod(clock, 0.6) < 0.3:
			px(cl + 2, top - 9, 2, 2, C_GOLD)
	else:
		px(cl + 1, top - 3, 4, 2, Color("#ffd27a"))


func _sleigh() -> void:
	var x := floorf(sled_x)
	var y := SLED_Y
	var bob := 1.0 if fmod(clock, 0.6) < 0.3 else 0.0
	# reindeer in front
	px(x + 13, y + 2 + bob, 6, 3, Color("#a8754a"))
	px(x + 18, y + bob, 2, 3, Color("#a8754a"))
	px(x + 19, y - 1 + bob, 1, 1, Color("#e8d9b0"))
	px(x + 20, y + 1 + bob, 1, 1, C_RED)
	px(x + 14, y + 5 + bob, 1, 2, Color("#6b4a30"))
	px(x + 17, y + 5 + bob, 1, 2, Color("#6b4a30"))
	px(x + 10, y + 4, 4, 1, C_GOLD)
	# sleigh, sack and driver
	px(x, y + 3, 11, 4, C_RED)
	px(x - 1, y + 2, 2, 3, C_RED)
	px(x, y + 7, 12, 1, C_GOLD)
	px(x + 1, y - 1, 4, 4, Color("#8a5a3a"))
	px(x + 6, y, 3, 3, C_GREEN)
	px(x + 6, y + 1, 3, 1, Color("#ffd9b3"))
	px(x + 7, y - 2, 1, 2, C_GREEN)
	if cool <= 0.0:
		px(x + 3, y + 8, 3, 1, C_SNOW)
