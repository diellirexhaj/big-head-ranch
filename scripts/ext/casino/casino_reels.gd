class_name CasinoReels
extends Control
## The face of a Holly Jolly Reels machine: three reels with our own hand-drawn symbols (holly, cocoa mug,
## bell, star, reindeer). The host decides where the reels stop; this only plays the turn toward that result.
## Drawn in a SubViewport on the machine (and shown again, big, in the player's panel).

signal reel_stopped(i: int)
signal done(win: int)

const W := 384
const H := 288
const INK := Color("#2b1d16")
const PAPER := Color("#f6ecda")
const GOLD := Color("#e0a63a")
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"

var pos: Array[float] = [0.0, 0.0, 0.0]     # current reel positions, in stops
var _from: Array[float] = [0.0, 0.0, 0.0]
var _to: Array[float] = [0.0, 0.0, 0.0]
var _t := -1.0
var _stopped: Array[bool] = [true, true, true]
var _win := 0
var _bet := 0
var _who := ""
var _show_win := false
var _glow := 0.0
var _font: Font = null
const DUR: Array[float] = [1.1, 1.6, 2.1]


func _ready() -> void:
	size = Vector2(W, H)
	if ResourceLoader.exists(FONT):
		_font = load(FONT)


## Show a result at once (a friend who joins late, or the first look at the machine).
func snap(stops: Array, win: int, bet: int, who: String) -> void:
	for i in 3:
		pos[i] = float(int(stops[i]))
	_t = -1.0
	_stopped = [true, true, true]
	_win = win
	_bet = bet
	_who = who
	_show_win = win > 0
	queue_redraw()


## Turn the reels and stop on the host's result. Reels stop one after another.
func spin_to(stops: Array, win: int, bet: int, who: String) -> void:
	for i in 3:
		var n := float((CasinoRules.STRIPS[i] as Array).size())
		_from[i] = fposmod(pos[i], n)
		var target := float(int(stops[i]))
		var turns := 2.0 + i
		var d := fposmod(target - _from[i], n)
		_to[i] = _from[i] + d + n * turns
	_t = 0.0
	_stopped = [false, false, false]
	_win = win
	_bet = bet
	_who = who
	_show_win = false
	_glow = 0.0


func spinning() -> bool:
	return _t >= 0.0


func _process(delta: float) -> void:
	if _t >= 0.0:
		_t += delta
		for i in 3:
			var k := clampf(_t / DUR[i], 0.0, 1.0)
			# ease out with a tiny overshoot-free settle: fast start, soft stop
			var e := 1.0 - pow(1.0 - k, 3.0)
			pos[i] = lerpf(_from[i], _to[i], e)
			if k >= 1.0 and not _stopped[i]:
				_stopped[i] = true
				pos[i] = fposmod(_to[i], float((CasinoRules.STRIPS[i] as Array).size()))
				reel_stopped.emit(i)
		if _t >= DUR[2]:
			_t = -1.0
			_show_win = _win > 0
			done.emit(_win)
		queue_redraw()
	elif _show_win:
		_glow += delta
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("#3a1f1c"))
	var rw := 104.0
	var gap := 14.0
	var x0 := (W - (rw * 3 + gap * 2)) * 0.5
	var top := 34.0
	var rh := 196.0
	var cell := rh / 2.0          # one symbol in the middle, halves above and below
	for i in 3:
		var rx := x0 + i * (rw + gap)
		draw_rect(Rect2(rx, top, rw, rh), PAPER)
		var strip: Array = CasinoRules.STRIPS[i]
		var n := strip.size()
		var p := pos[i]
		var base := floori(p)
		var frac := p - base
		for k in range(-2, 3):
			var idx := posmod(base + k, n)
			var cy := top + rh * 0.5 + (k - frac) * cell
			if cy < top - cell * 0.5 or cy > top + rh + cell * 0.5:
				continue
			draw_symbol(self, int(strip[idx]), Vector2(rx + rw * 0.5, cy), cell * 0.78)
		# cover what spills out of the window
		draw_rect(Rect2(rx - 2, top - cell, rw + 4, cell), Color("#3a1f1c"))
		draw_rect(Rect2(rx - 2, top + rh, rw + 4, cell), Color("#3a1f1c"))
		# soft shade at the top and bottom of the window
		draw_rect(Rect2(rx, top, rw, 16), Color(0, 0, 0, 0.12))
		draw_rect(Rect2(rx, top + rh - 16, rw, 16), Color(0, 0, 0, 0.12))
		draw_rect(Rect2(rx, top, rw, rh), GOLD, false, 3.0)
	# payline
	var ly := top + rh * 0.5
	draw_line(Vector2(x0 - 10, ly), Vector2(x0 - 2, ly), GOLD, 4.0)
	draw_line(Vector2(W - x0 + 2, ly), Vector2(W - x0 + 10, ly), GOLD, 4.0)
	# title and result strip
	if _font:
		draw_string(_font, Vector2(0, 26), "HOLLY JOLLY REELS", HORIZONTAL_ALIGNMENT_CENTER, W, 22, GOLD)
		var msg := ""
		var col := PAPER
		if _t >= 0.0:
			msg = "good luck%s!" % ((", " + _who) if _who != "" else "")
		elif _show_win:
			msg = "WIN  %d  %s!" % [_win, "chip" if _win == 1 else "chips"]
			col = GOLD.lerp(Color("#fff3c4"), 0.5 + 0.5 * sin(_glow * 6.0))
		elif _bet > 0:
			msg = "no win this time"
		else:
			msg = "bet 1 - 5 chips"
		draw_string(_font, Vector2(0, H - 22), msg, HORIZONTAL_ALIGNMENT_CENTER, W, 26, col)


## Our own symbols, drawn from simple shapes (no images). c = centre, s = size of the cell.
static func draw_symbol(ci: CanvasItem, kind: int, c: Vector2, s: float) -> void:
	var u := s / 100.0
	match kind:
		CasinoRules.HOLLY:
			for side: float in [-1.0, 1.0]:
				var pts := PackedVector2Array()
				for k in 13:
					var t := float(k) / 12.0
					var along := lerpf(0.0, 44.0, t)
					var w := sin(t * PI) * 15.0 + sin(t * PI * 4.0) * 3.5
					pts.append(c + Vector2(side * along, -along * 0.35 + w) * u)
				for k in range(12, -1, -1):
					var t := float(k) / 12.0
					var along := lerpf(0.0, 44.0, t)
					var w := sin(t * PI) * 15.0 + sin(t * PI * 4.0) * 3.5
					pts.append(c + Vector2(side * along, -along * 0.35 - w) * u)
				ci.draw_colored_polygon(pts, Color("#2f7d4a"))
				ci.draw_polyline(pts, INK, 2.0 * u + 0.6, true)
				ci.draw_line(c, c + Vector2(side * 40.0, -14.0) * u, Color("#1e5a34"), 2.0 * u + 0.5)
			for b: Vector2 in [Vector2(-9, 8), Vector2(9, 8), Vector2(0, -4)]:
				ci.draw_circle(c + b * u, 10.0 * u, Color("#c8323a"))
				ci.draw_circle(c + (b + Vector2(-3, -3)) * u, 3.0 * u, Color("#ff9a9a"))
		CasinoRules.COCOA:
			var body := Rect2(c + Vector2(-26, -18) * u, Vector2(46, 48) * u)
			ci.draw_arc(c + Vector2(22, 6) * u, 13.0 * u, -PI * 0.5, PI * 0.5, 12, INK, 8.0 * u)
			ci.draw_arc(c + Vector2(22, 6) * u, 13.0 * u, -PI * 0.5, PI * 0.5, 12, Color("#b8443a"), 4.5 * u)
			ci.draw_rect(body, Color("#b8443a"))
			ci.draw_rect(Rect2(body.position + Vector2(0, 16) * u, Vector2(46, 9) * u), Color("#f6ecda"))
			ci.draw_rect(body, INK, false, 2.0 * u + 0.6)
			ci.draw_rect(Rect2(c + Vector2(-24, -18) * u, Vector2(42, 6) * u), Color("#6b3a22"))
			for k in 3:
				var sx := -14.0 + k * 13.0
				var st := PackedVector2Array()
				for j in 6:
					st.append(c + Vector2(sx + sin(j * 1.3 + k) * 3.5, -24.0 - j * 5.0) * u)
				ci.draw_polyline(st, Color("#e9dfd0"), 2.6 * u, true)
		CasinoRules.BELL:
			var pts := PackedVector2Array()
			for k in 17:
				var t := float(k) / 16.0
				var y := lerpf(-34.0, 24.0, t)
				var w := 10.0 + 22.0 * pow(t, 1.6) + (6.0 if t > 0.92 else 0.0)
				pts.append(c + Vector2(w, y) * u)
			for k in range(16, -1, -1):
				var t := float(k) / 16.0
				var y := lerpf(-34.0, 24.0, t)
				var w := 10.0 + 22.0 * pow(t, 1.6) + (6.0 if t > 0.92 else 0.0)
				pts.append(c + Vector2(-w, y) * u)
			ci.draw_circle(c + Vector2(0, 30) * u, 8.0 * u, Color("#8a5a1c"))
			ci.draw_colored_polygon(pts, Color("#e3b23c"))
			ci.draw_polyline(pts, INK, 2.0 * u + 0.6, true)
			ci.draw_line(c + Vector2(-6, -26) * u, c + Vector2(-14, 14) * u, Color("#fff0b8"), 4.0 * u)
			ci.draw_circle(c + Vector2(-9, -38) * u, 7.0 * u, Color("#c8323a"))
			ci.draw_circle(c + Vector2(9, -38) * u, 7.0 * u, Color("#c8323a"))
			ci.draw_circle(c + Vector2(0, -36) * u, 4.5 * u, Color("#9e2229"))
		CasinoRules.STAR:
			var pts := PackedVector2Array()
			for k in 10:
				var a := -PI * 0.5 + k * PI / 5.0
				var r := (40.0 if k % 2 == 0 else 17.0) * u
				pts.append(c + Vector2(cos(a), sin(a)) * r + Vector2(0, 3) * u)
			ci.draw_colored_polygon(pts, Color("#f2c443"))
			var inner := PackedVector2Array()
			for p in pts:
				inner.append(c + (p - c) * 0.55 + Vector2(-2, -2) * u)
			ci.draw_colored_polygon(inner, Color("#ffe58a"))
			pts.append(pts[0])
			ci.draw_polyline(pts, INK, 2.0 * u + 0.6, true)
		CasinoRules.DEER:
			var brown := Color("#8a5a3a")
			var ant := Color("#d9b98a")
			for side: float in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(side * 12, -18) * u, c + Vector2(side * 30, -44) * u, ant, 5.0 * u)
				ci.draw_line(c + Vector2(side * 22, -32) * u, c + Vector2(side * 38, -30) * u, ant, 4.5 * u)
				ci.draw_line(c + Vector2(side * 27, -40) * u, c + Vector2(side * 22, -50) * u, ant, 4.0 * u)
				var ear := PackedVector2Array([c + Vector2(side * 18, -10) * u, c + Vector2(side * 38, -16) * u, c + Vector2(side * 22, -2) * u])
				ci.draw_colored_polygon(ear, brown.darkened(0.15))
			ci.draw_circle(c + Vector2(0, 2) * u, 24.0 * u, brown)
			ci.draw_circle(c + Vector2(0, 16) * u, 15.0 * u, Color("#c9a27a"))
			ci.draw_arc(c + Vector2(0, 2) * u, 24.0 * u, 0, TAU, 28, INK, 2.0 * u + 0.6)
			for side: float in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(side * 9, -4) * u, 3.2 * u, INK)
			ci.draw_circle(c + Vector2(0, 14) * u, 7.5 * u, Color("#d8323a"))
			ci.draw_circle(c + Vector2(-2.5, 11.5) * u, 2.4 * u, Color("#ffb0b0"))
