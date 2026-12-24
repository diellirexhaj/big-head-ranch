class_name ArcadeGame
extends Control
## One cabinet game: 160 x 120 chunky pixels, drawn in code (no picture files). The cabinet shows it in a
## small SubViewport; the play screen feeds the inputs. The rules run in step() (1/60 s) so they can be
## tested without a window. Sub-classes fill in reset(), tick(), pilot() and paint().

signal finished(final_score: int)
signal sound(kind: String)

const W := 160
const H := 120
const ATTRACT := 0
const PLAY := 1
const OVER := 2
const DT := 1.0 / 60.0

const C_BG := Color("#0b1030")
const C_DIM := Color("#27336e")
const C_ICE := Color("#bfe6ff")
const C_SNOW := Color("#f4fbff")
const C_RED := Color("#ff4d5e")
const C_GREEN := Color("#3ddc84")
const C_GOLD := Color("#ffd24a")
const C_PINK := Color("#ff8ad8")
const C_CYAN := Color("#4ae0ff")
const C_ORANGE := Color("#ff9a3d")

## 3 x 5 pixel letters, rows top to bottom.
const GLYPHS := {
	"A": "010101111101101", "B": "110101110101110", "C": "011100100100011", "D": "110101101101110",
	"E": "111100110100111", "F": "111100110100100", "G": "011100101101011", "H": "101101111101101",
	"I": "111010010010111", "J": "001001001101010", "K": "101101110101101", "L": "100100100100111",
	"M": "101111111101101", "N": "110101101101101", "O": "010101101101010", "P": "110101110100100",
	"Q": "010101101110011", "R": "110101110101101", "S": "011100010001110", "T": "111010010010010",
	"U": "101101101101111", "V": "101101101101010", "W": "101101111111101", "X": "101101010101101",
	"Y": "101101010010010", "Z": "111001010100111",
	"0": "111101101101111", "1": "010110010010111", "2": "110001010100111", "3": "110001010001110",
	"4": "101101111001001", "5": "111100110001110", "6": "011100110101010", "7": "111001010010010",
	"8": "111101111101111", "9": "111101111001110",
	"-": "000000111000000", ".": "000000000000010", "!": "010010010000010", ":": "000010000010000",
	"+": "000010111010000", "/": "001001010100100", ">": "100010001010100", "$": "011110010011110",
}

var game_id := ""
var title := ""
var max_score := 99999
var mode := ATTRACT
var score := 0
var top_name := "---"
var top_score := 0
var coin_text := "25C"
var clock := 0.0
## Inputs: held direction, held action, and "taps" (fresh presses) that the play screen queues.
var in_x := 0
var in_y := 0
var in_a := false
var taps: Array[Vector2i] = []
var a_tap := false
var rng := RandomNumberGenerator.new()
var _acc := 0.0
var _frame := 0
## What the keys do, shown under the big screen while you play.
var controls := "Arrows or WASD: steer"


func _init() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rng.seed = 20261224
	reset(true)


func _process(delta: float) -> void:
	_acc = minf(_acc + delta, 0.1)
	while _acc >= DT:
		_acc -= DT
		step()
	# a machine nobody plays only repaints 20 times a second (nine cabinets stand in the hall)
	_frame += 1
	if mode == PLAY or _frame % 3 == 0:
		queue_redraw()


## A coin went in: a fresh game for the player.
func start() -> void:
	mode = PLAY
	score = 0
	clock = 0.0
	_clear_inputs()
	reset(false)
	sound.emit("coin")


## Back to the demo loop (the player walked away).
func to_attract() -> void:
	mode = ATTRACT
	clock = 0.0
	_clear_inputs()
	reset(true)


func _clear_inputs() -> void:
	in_x = 0
	in_y = 0
	in_a = false
	a_tap = false
	taps.clear()


func step() -> void:
	clock += DT
	if mode == ATTRACT:
		pilot()
		tick()
	elif mode == PLAY:
		tick()
	a_tap = false


## Sub-classes call this when the run ends.
func end_game() -> void:
	if mode == PLAY:
		mode = OVER
		clock = 0.0
		score = clampi(score, 0, max_score)
		finished.emit(score)
	elif mode == ATTRACT:
		score = 0
		reset(true)


# ---- for sub-classes
func reset(_demo: bool) -> void:
	pass


func tick() -> void:
	pass


func pilot() -> void:
	pass


func paint() -> void:
	pass


# ---- drawing helpers
func px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c)


func text_w(s: String, sc: int = 1) -> int:
	return s.length() * 4 * sc - sc


func text(x: float, y: float, s: String, c: Color, sc: int = 1) -> void:
	var cx := x
	for ch in s:
		var g: String = GLYPHS.get(ch, "")
		if g != "":
			for r in 5:
				for k in 3:
					if g[r * 3 + k] == "1":
						draw_rect(Rect2(cx + k * sc, y + r * sc, sc, sc), c)
		cx += 4 * sc


func text_mid(y: float, s: String, c: Color, sc: int = 1) -> void:
	text(floorf((W - text_w(s, sc)) * 0.5), y, s, c, sc)


func hud() -> void:
	px(0, 0, W, 11, Color("#070a20"))
	px(0, 11, W, 1, C_DIM)
	text(3, 3, "SCORE %05d" % score, C_SNOW)
	var t := "TOP %s %05d" % [top_name, top_score]
	text(W - text_w(t) - 3, 3, t, C_GOLD)


func _draw() -> void:
	paint()
	if mode == ATTRACT:
		var blink := fmod(clock, 1.0) < 0.6
		px(18, 34, W - 36, 50, Color(0.02, 0.03, 0.1, 0.86))
		px(18, 34, W - 36, 1, C_GOLD)
		px(18, 83, W - 36, 1, C_GOLD)
		text_mid(40, title, C_GOLD, 2)
		if blink:
			text_mid(57, "INSERT COIN " + coin_text, C_SNOW)
		text_mid(68, "TOP %s %05d" % [top_name, top_score], C_CYAN)
		text_mid(76, "WALK UP AND PRESS E", C_DIM.lightened(0.4))
	elif mode == OVER:
		px(26, 38, W - 52, 44, Color(0.02, 0.03, 0.1, 0.9))
		px(26, 38, W - 52, 1, C_RED)
		px(26, 81, W - 52, 1, C_RED)
		text_mid(44, "GAME OVER", C_RED, 2)
		text_mid(60, "SCORE %05d" % score, C_SNOW)
		if score > 0 and score >= top_score:
			if fmod(clock, 0.5) < 0.3:
				text_mid(70, "NEW HIGH SCORE!", C_GOLD)
		elif clock > 1.0 and fmod(clock, 1.0) < 0.6:
			text_mid(70, "SPACE: PLAY AGAIN", C_CYAN)
