class_name GunHud
extends CanvasLayer
## The slim gun HUD (combat seat): a small crosshair only while aiming, the rounds in the gun and in the
## ranch storage small beside it while a gun is out, a thin ring while reloading, a quick tick when a shot
## lands, and the scope picture for the Longhorn Scout. Hidden (and not drawn at all) with no gun out.

const INK := Color("#2b3a8c")
const PAPER := Color("#fdf8ec")
const GOLD := Color("#e0b341")

var gun := ""
var aim := 0.0           # 0..1
var spread := 0.0        # radians: the ticks open with it
var bloom := 0.0         # 0..1 after a shot
var loaded := 0
var stock := 0
var mag := 0
var reload_k := -1.0     # 0..1 while reloading
var hit_t := 0.0         # > 0: show the hit tick
var scope := 0.0         # 0..1
var note := ""           # a short word under the ammo ("Reload: R", "Buy ammo")
var _view: _Draw
var _font: Font


func _ready() -> void:
	layer = 6
	name = "GunHud"
	_font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	_view = _Draw.new()
	_view.hud = self
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	visible = false


func show_gun(on: bool) -> void:
	if visible != on:
		visible = on


func redraw() -> void:
	if visible:
		_view.queue_redraw()


class _Draw extends Control:
	var hud: GunHud

	func _draw() -> void:
		var h := hud
		var c := size * 0.5
		var u := clampf(size.y / 1080.0, 0.6, 2.0)
		# the scope: a round window with fine cross-hairs, the rest dark
		if h.scope > 0.02:
			var r := size.y * 0.42
			var a := clampf(h.scope, 0.0, 1.0)
			var dark := Color(0.06, 0.05, 0.07, 0.94 * a)
			draw_rect(Rect2(0, 0, c.x - r, size.y), dark)
			draw_rect(Rect2(c.x + r, 0, size.x - c.x - r, size.y), dark)
			var pts := PackedVector2Array()
			for i in 49:
				var t := PI + PI * float(i) / 48.0
				pts.append(c + Vector2(cos(t), sin(t)) * r)
			pts.append(Vector2(c.x + r, 0))
			pts.append(Vector2(c.x - r, 0))
			draw_colored_polygon(pts, dark)
			var pts2 := PackedVector2Array()
			for i in 49:
				var t2 := PI * float(i) / 48.0
				pts2.append(c + Vector2(cos(t2), sin(t2)) * r)
			pts2.append(Vector2(c.x - r, size.y))
			pts2.append(Vector2(c.x + r, size.y))
			draw_colored_polygon(pts2, dark)
			draw_arc(c, r, 0, TAU, 96, Color(0.02, 0.02, 0.03, a), 6.0 * u, true)
			var line := Color(0.08, 0.08, 0.1, 0.85 * a)
			draw_line(c + Vector2(-r, 0), c + Vector2(-10 * u, 0), line, 2.0 * u)
			draw_line(c + Vector2(10 * u, 0), c + Vector2(r, 0), line, 2.0 * u)
			draw_line(c + Vector2(0, -r), c + Vector2(0, -10 * u), line, 2.0 * u)
			draw_line(c + Vector2(0, 10 * u), c + Vector2(0, r), line, 2.0 * u)
			draw_circle(c, 2.2 * u, Color("#c0392b", a))
		# the crosshair: four short ticks with a gap that opens with the spread, a dot in the middle
		if h.aim > 0.05 and h.scope < 0.5:
			var a2 := clampf(h.aim * 1.4, 0.0, 1.0)
			var gap := (6.0 + h.spread * 520.0 + h.bloom * 10.0) * u
			var len := 7.0 * u
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var p0 := c + d * gap
				var p1 := c + d * (gap + len)
				draw_line(p0, p1, Color(INK, 0.55 * a2), 4.0 * u)
				draw_line(p0, p1, Color(PAPER, 0.95 * a2), 2.0 * u)
			draw_circle(c, 2.4 * u, Color(INK, 0.6 * a2))
			draw_circle(c, 1.4 * u, Color(PAPER, a2))
		# a shot landed: a small gold X
		if h.hit_t > 0.0:
			var k := clampf(h.hit_t / 0.25, 0.0, 1.0)
			var r2 := (9.0 + 4.0 * (1.0 - k)) * u
			for s: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
				draw_line(c + s.normalized() * r2, c + s.normalized() * (r2 + 6.0 * u), Color(GOLD, k), 2.5 * u)
		# reloading: a thin ring filling up round the middle
		if h.reload_k >= 0.0:
			var rr := 15.0 * u
			draw_arc(c, rr, 0, TAU, 40, Color(INK, 0.35), 3.0 * u, true)
			draw_arc(c, rr, -PI * 0.5, -PI * 0.5 + TAU * clampf(h.reload_k, 0.0, 1.0), 40, Color(PAPER, 0.95), 2.0 * u, true)
		# ammo: small, just below and right of the middle
		var at := c + Vector2(26.0, 22.0) * u
		var txt := "%d" % h.loaded
		var sub := "/ %d" % maxi(0, h.stock - h.loaded)
		var fs := int(22 * u)
		var fs2 := int(15 * u)
		var col := PAPER if h.loaded > 0 else Color("#f0b0a0")
		_text(at, txt, fs, col)
		var w := h._font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(at + Vector2(w + 5.0 * u, -1.0 * u), sub, fs2, Color(PAPER, 0.85))
		# one pip per round for small magazines
		if h.mag <= 10:
			for i in h.mag:
				var pc := at + Vector2(1.0 + i * 7.0 * u, 9.0 * u)
				draw_rect(Rect2(pc - Vector2(1.5, 3.5) * u, Vector2(3.0, 7.0) * u), Color(INK, 0.5))
				draw_rect(Rect2(pc - Vector2(1.0, 3.0) * u, Vector2(2.0, 6.0) * u), Color(GOLD, 0.95) if i < h.loaded else Color(PAPER, 0.25))
		if h.note != "":
			_text(at + Vector2(0, 26.0 * u), h.note, int(14 * u), Color(PAPER, 0.9))

	func _text(p: Vector2, s: String, fs: int, col: Color) -> void:
		var f := hud._font
		draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 5), Color(INK, 0.75))
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
