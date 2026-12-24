class_name ArcadeParade
extends ArcadeGame
## "Present Parade": steer the sled, pick up presents, and every present joins the parade behind you.
## Do not drive into the snow banks, the snowmen or your own parade. Our own little game.

const CELL := 8
const COLS := 20
const ROWS := 13
const TOP := 16
const WRAP: Array[Color] = [Color("#ff4d5e"), Color("#3ddc84"), Color("#4ae0ff"), Color("#ff8ad8"), Color("#ff9a3d"), Color("#b98cff")]
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var body: Array[Vector2i] = []
var dir := Vector2i(1, 0)
var queue: Array[Vector2i] = []
var gift := Vector2i(10, 6)
var star := Vector2i(-1, -1)
var star_t := 0.0
var snowmen: Array[Vector2i] = []
var picked := 0
var move_t := 0.0
var step_time := 0.16
var flash := 0.0


func _init() -> void:
	game_id = "parade"
	title = "PRESENT PARADE"
	controls = "Arrows / WASD: Steer the sled"
	max_score = 30000
	super()


func reset(_demo: bool) -> void:
	body = [Vector2i(5, 6), Vector2i(4, 6), Vector2i(3, 6)]
	dir = Vector2i(1, 0)
	queue.clear()
	snowmen.clear()
	star = Vector2i(-1, -1)
	picked = 0
	move_t = 0.0
	step_time = 0.16
	flash = 0.0
	gift = _free_cell()


func _blocked(c: Vector2i) -> bool:
	return c.x <= 0 or c.y <= 0 or c.x >= COLS - 1 or c.y >= ROWS - 1 or snowmen.has(c)


func _free_cell(far_from_head: int = 0) -> Vector2i:
	for i in 200:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		if _blocked(c) or body.has(c) or c == gift or c == star:
			continue
		if far_from_head > 0 and absi(c.x - body[0].x) + absi(c.y - body[0].y) < far_from_head:
			continue
		return c
	return Vector2i(-1, -1)


func tick() -> void:
	for t in taps:
		var last: Vector2i = queue[-1] if not queue.is_empty() else dir
		if t != last and t != -last and queue.size() < 2:
			queue.append(t)
	taps.clear()
	flash = maxf(0.0, flash - DT)
	if star.x >= 0:
		star_t -= DT
		if star_t <= 0.0:
			star = Vector2i(-1, -1)
	move_t += DT
	if move_t >= step_time:
		move_t -= step_time
		_advance()


func _advance() -> void:
	if not queue.is_empty():
		var d: Vector2i = queue.pop_front()
		if d != -dir:
			dir = d
	var head := body[0] + dir
	var grows := head == gift
	var hit_self := body.has(head) and not (head == body[-1] and not grows)
	if _blocked(head) or hit_self:
		sound.emit("crash")
		end_game()
		return
	body.insert(0, head)
	if grows:
		picked += 1
		score += 10 + picked
		flash = 0.25
		sound.emit("pick")
		step_time = maxf(0.07, 0.16 - 0.005 * picked)
		gift = _free_cell()
		if gift.x < 0:
			# the whole field is one parade: a perfect run
			end_game()
			return
		if picked % 4 == 0 and snowmen.size() < 14:
			var s := _free_cell(5)
			if s.x >= 0:
				snowmen.append(s)
		if picked % 6 == 0:
			star = _free_cell(3)
			star_t = 7.0
	else:
		body.pop_back()
	if head == star:
		score += 50
		star = Vector2i(-1, -1)
		flash = 0.4
		sound.emit("bonus")


## Demo player: heads for the present, never turns into something solid if it can help it.
func pilot() -> void:
	if move_t + DT < step_time or not queue.is_empty():
		return
	var target := star if star.x >= 0 else gift
	var best := dir
	var best_cost := 99999
	for d in DIRS:
		if d == -dir:
			continue
		var c := body[0] + d
		if _blocked(c) or (body.has(c) and c != body[-1]):
			continue
		var cost := absi(c.x - target.x) + absi(c.y - target.y)
		# keep a way out: count free neighbours of the next cell
		var exits := 0
		for d2 in DIRS:
			var c2 := c + d2
			if not _blocked(c2) and not body.has(c2):
				exits += 1
		if exits == 0:
			cost += 500
		elif exits == 1:
			cost += 3
		if cost < best_cost:
			best_cost = cost
			best = d
	if best != dir:
		taps.append(best)


func _cell(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL, TOP + c.y * CELL)


func _present(p: Vector2, col: Color) -> void:
	px(p.x + 1, p.y + 1, 6, 6, col)
	px(p.x + 1, p.y + 6, 6, 1, col.darkened(0.35))
	px(p.x + 3, p.y + 1, 2, 6, C_GOLD)
	px(p.x + 1, p.y + 3, 6, 1, C_GOLD)


func paint() -> void:
	px(0, 0, W, H, C_BG if flash <= 0.0 else C_BG.lightened(0.08))
	# night field: faint tracks
	for y in range(1, ROWS - 1):
		for x in range(1, COLS - 1):
			px(x * CELL + 3, TOP + y * CELL + 3, 1, 1, Color("#1b2452"))
	# snow banks
	var top_y := float(TOP)
	px(0, top_y, W, CELL, C_SNOW)
	px(0, top_y + (ROWS - 1) * CELL, W, CELL, C_SNOW)
	px(0, top_y, CELL, ROWS * CELL, C_SNOW)
	px(W - CELL, top_y, CELL, ROWS * CELL, C_SNOW)
	px(CELL - 2, top_y + CELL - 2, W - 2 * CELL + 4, 2, C_ICE)
	px(CELL - 2, top_y + (ROWS - 1) * CELL, W - 2 * CELL + 4, 2, C_ICE)
	px(CELL - 2, top_y + CELL - 2, 2, (ROWS - 2) * CELL + 4, C_ICE)
	px(W - CELL, top_y + CELL - 2, 2, (ROWS - 2) * CELL + 4, C_ICE)
	for i in 10:
		px(6 + i * 16, top_y + 2 + (i % 2) * 2, 3, 1, C_ICE)
		px(10 + i * 16, top_y + (ROWS - 1) * CELL + 4 - (i % 2) * 2, 3, 1, C_ICE)
	# snowmen
	for s in snowmen:
		var p := _cell(s)
		px(p.x + 1, p.y + 3, 6, 5, C_SNOW)
		px(p.x + 2, p.y, 4, 4, C_SNOW)
		px(p.x + 3, p.y + 1, 1, 1, C_BG)
		px(p.x + 5, p.y + 1, 1, 1, C_BG)
		px(p.x + 4, p.y + 2, 2, 1, C_ORANGE)
		px(p.x + 2, p.y + 4, 4, 1, C_RED)
	# the present to fetch (bounces a little)
	if gift.x >= 0:
		var gp := _cell(gift)
		var bob := 1.0 if fmod(clock, 0.5) < 0.25 else 0.0
		_present(gp - Vector2(0, bob), WRAP[picked % WRAP.size()])
		if fmod(clock, 0.8) < 0.2:
			px(gp.x, gp.y - 1, 1, 1, C_SNOW)
			px(gp.x + 7, gp.y + 1, 1, 1, C_SNOW)
	if star.x >= 0 and (star_t > 2.0 or fmod(clock, 0.2) < 0.1):
		var sp := _cell(star)
		px(sp.x + 3, sp.y, 2, 8, C_GOLD)
		px(sp.x, sp.y + 3, 8, 2, C_GOLD)
		px(sp.x + 2, sp.y + 2, 4, 4, C_SNOW)
	# the parade, last present first so the sled is on top
	for i in range(body.size() - 1, 0, -1):
		_present(_cell(body[i]), WRAP[(i - 1) % WRAP.size()])
	var h := _cell(body[0])
	if dir.x != 0:
		px(h.x, h.y + 2, 8, 4, C_RED)
		px(h.x, h.y + 6, 8, 1, C_GOLD)
		px(h.x + (6 if dir.x > 0 else 0), h.y + 5, 2, 2, C_GOLD)
		px(h.x + (2 if dir.x > 0 else 4), h.y, 2, 3, C_GREEN)
		px(h.x + (2 if dir.x > 0 else 4), h.y + 1, 2, 1, Color("#ffd9b3"))
	else:
		px(h.x + 2, h.y, 4, 8, C_RED)
		px(h.x + 1, h.y, 1, 8, C_GOLD)
		px(h.x + 6, h.y, 1, 8, C_GOLD)
		px(h.x + 3, h.y + (4 if dir.y > 0 else 2), 2, 2, C_GREEN)
	hud()
