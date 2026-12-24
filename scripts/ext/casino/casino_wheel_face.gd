class_name CasinoWheelFace
extends Control
## The painted face of the Wreath Wheel: 24 slices clockwise from the top (CasinoRules.WHEEL),
## drawn once into a SubViewport and put on the turning disc.

const S := 512
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const INK := Color("#2b1d16")
const CREAM := Color("#f6ecda")
const GREEN := Color("#2f6b4a")
const RED := Color("#a8323a")
const GOLD := Color("#e0a63a")


func _ready() -> void:
	size = Vector2(S, S)


func _draw() -> void:
	var c := Vector2(S, S) * 0.5
	var r := S * 0.5 - 6.0
	var n := CasinoRules.WHEEL.size()
	var step := TAU / n
	var font: Font = load(FONT) if ResourceLoader.exists(FONT) else null
	draw_circle(c, r + 4.0, INK)
	for i in n:
		var m: int = CasinoRules.WHEEL[i]
		# clockwise from the top: screen angle = -90 deg + i * step
		var a0 := -PI * 0.5 + i * step
		var a1 := a0 + step
		var col := CREAM if i % 2 == 0 else GREEN.lightened(0.12)
		if m >= 10:
			col = GOLD
		elif m >= 5:
			col = RED
		elif m >= 2:
			col = Color("#c75b3a")
		elif m == 1:
			col = Color("#d9c49a")
		var pts := PackedVector2Array([c])
		for k in 9:
			var a := lerpf(a0, a1, float(k) / 8.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, col)
		draw_line(c, c + Vector2(cos(a0), sin(a0)) * r, INK, 2.0)
		var mid := (a0 + a1) * 0.5
		var tp := c + Vector2(cos(mid), sin(mid)) * r * 0.78
		if m > 0 and font:
			var txt := "x%d" % m
			var fs := 30 if m >= 5 else 26
			draw_set_transform(tp, mid + PI * 0.5, Vector2.ONE)
			draw_string(font, Vector2(-40, fs * 0.35), txt, HORIZONTAL_ALIGNMENT_CENTER, 80, fs, INK if m != 5 else CREAM)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif m == 0:
			# a little snowflake on the empty slices
			var sc := CREAM.darkened(0.25) if i % 2 == 0 else CREAM
			for k in 3:
				var a := k * PI / 3.0
				var d := Vector2(cos(a), sin(a)) * 9.0
				draw_line(tp - d, tp + d, sc, 2.0)
	draw_arc(c, r, 0, TAU, 96, GOLD, 6.0)
	draw_arc(c, r * 0.3, 0, TAU, 48, INK, 3.0)
	draw_circle(c, r * 0.3, Color("#2b4a3a"))
	CasinoReels.draw_symbol(self, CasinoRules.DEER, c + Vector2(0, 6), 120.0)
