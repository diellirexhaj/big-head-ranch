class_name RadialWheel
extends Control
## The radial wheel (docs/full/ART_UI_PLAN.md section 7): one Control that draws itself, built when Q has been
## held 180 ms and freed on release (WheelKeys drives it). Eight fixed slices, a centre disc with the picked
## thing, a sub-ring of cells when a slice holds more than one thing. Sizes are design pixels at 1600x900
## times UiKit.k(). It redraws only when the pick, the hover or a short animation changes.

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const WGlyph := preload("res://scripts/ui/wheel_glyphs.gd")

const R_IN := 100.0
const R_OUT := 228.0
const R_ICON := 164.0
const R_NAME := 240.0
const R_CENTRE := 90.0
const R_GOLD := 232.5      # the 5 px gold arc just outside a picked slice (230 - 235)
const SUB_IN := 244.0
const SUB_OUT := 316.0
const SUB_ICON := 280.0
const SUB_STEP := 36.0
const SUB_MAX := 8
const HALF := 21.5         # half a slice in degrees (45 minus the 2 degree gap, halved)
const DEAD := 24.0         # pointer closer than this to the centre: nothing picked
const CLAMP := 140.0       # the virtual stick (design px)
const CLAMP_SUB := 200.0   # ... while a sub-ring is open (its cells are picked past SUB_PICK)
const SUB_PICK := 150.0
const SUB_DELAY := 0.12

var me := 0
var lists: Array = []      # per slice: the entries (WheelItems)
var cur_idx: Array = []    # per slice: the index of its current thing (-1 = empty slice)
var slice := -1            # picked slice; -1 = nothing (release = no change)
var sub := -1              # picked cell of the picked slice; -1 = the slice's current thing
var sub_open := false
var sub_win := 0           # first cell shown when a slice has more than 8 things
var stick := Vector2.ZERO  # the virtual stick, design px

var anim := 1.0:
	set(v):
		anim = v
		queue_redraw()
var grow := 1.0:
	set(v):
		grow = v
		queue_redraw()
var sub_fade := 1.0:
	set(v):
		sub_fade = v
		queue_redraw()

var _f_head: Font
var _f_body: Font
var _f_bold: Font
var _pill: StyleBoxFlat
var _chip: StyleBoxFlat
var _pick_serial := 0


func setup(peer: int, instant: bool = false) -> void:
	me = peer
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # fills the parent (set_anchors_preset alone kept the zero size)
	_f_head = UiKit.font("head")
	_f_body = UiKit.font("body")
	_f_bold = UiKit.font("bold")
	_pill = UiKit.box(UiKit.CREAM, UiKit.LINE, 1, 9)
	_chip = UiKit.box(UiKit.CREAM, UiKit.INK, 2, 6)
	refresh()
	if not instant:
		anim = 0.0
		create_tween().tween_property(self, "anim", 1.0, 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Reads the slices again (the backpack or the held thing changed while the wheel is open).
func refresh() -> void:
	lists.clear()
	cur_idx.clear()
	for i in WheelItems.SLICES.size():
		var l := WheelItems.entries(i, me)
		lists.append(l)
		cur_idx.append(WheelItems.current_index(i, l, me))
	if slice >= 0 and (lists[slice] as Array).is_empty():
		slice = -1
		sub = -1
	if slice >= 0 and sub >= (lists[slice] as Array).size():
		sub = -1
	queue_redraw()


# ------------------------------------------------------------------ picking (fed by WheelKeys)
func feed_mouse(rel: Vector2) -> void:
	var k := UiKit.k()
	stick += rel / maxf(k, 0.01)
	var lim := CLAMP_SUB if sub_open else CLAMP
	if stick.length() > lim:
		stick = stick.normalized() * lim
	_update_pick()


## Right stick (-1..1). Past 0.35 it picks by angle; back under 0.25 the last pick stays.
func feed_pad(v: Vector2) -> void:
	var l := v.length()
	if l < 0.35:
		return
	stick = v.normalized() * ((SUB_PICK + 20.0) if (l > 0.85 and sub_open) else 100.0)
	_update_pick()


func jump_slice(n: int) -> void:
	if n < 0 or n >= lists.size() or (lists[n] as Array).is_empty():
		return
	stick = _dir(n * 45.0) * 100.0
	_set_pick(n, -1)


## Mouse wheel / shoulder buttons: step through the picked slice's things.
func step_sub(d: int) -> void:
	if slice < 0:
		return
	var l: Array = lists[slice]
	if l.size() < 2:
		return
	var from := sub if sub >= 0 else int(cur_idx[slice])
	_set_pick(slice, wrapi(from + d, 0, l.size()))
	if not sub_open:
		_open_sub(slice)


func picked_entry() -> Dictionary:
	if slice < 0:
		return {}
	var l: Array = lists[slice]
	if l.is_empty():
		return {}
	var i := sub if sub >= 0 else int(cur_idx[slice])
	return l[clampi(i, 0, l.size() - 1)]


func _update_pick() -> void:
	var ln := stick.length()
	if ln < DEAD:
		_set_pick(-1, -1)
		return
	var ang := _angle_of(stick)
	if sub_open and slice >= 0 and ln > SUB_PICK:
		var c := _cell_at(ang)
		if c >= 0:
			_set_pick(slice, c)
			return
	var s := int(round(fposmod(ang, 360.0) / 45.0)) % 8
	if (lists[s] as Array).is_empty():
		return   # an empty slice cannot be picked: the last pick stays
	if s != slice:
		_set_pick(s, -1)


func _set_pick(s: int, c: int) -> void:
	if s == slice and c == sub:
		return
	var new_slice := s != slice
	slice = s
	sub = c
	if new_slice:
		sub_open = false
		_pick_serial += 1
		if s >= 0 and (lists[s] as Array).size() > 1:
			var serial := _pick_serial
			get_tree().create_timer(SUB_DELAY).timeout.connect(func() -> void:
				if is_instance_valid(self) and serial == _pick_serial:
					_open_sub(s))
		grow = 0.0
		create_tween().tween_property(self, "grow", 1.0, 0.08)
	if s >= 0:
		_keep_window()
	SoundDirector.ui("chip", -12.0)
	queue_redraw()


func _open_sub(s: int) -> void:
	if s != slice or sub_open or (lists[s] as Array).size() < 2:
		return
	sub_open = true
	_keep_window()
	sub_fade = 0.0
	create_tween().tween_property(self, "sub_fade", 1.0, 0.1)


func _keep_window() -> void:
	var n := (lists[slice] as Array).size()
	if n <= SUB_MAX:
		sub_win = 0
		return
	var i := sub if sub >= 0 else int(cur_idx[slice])
	if i < sub_win:
		sub_win = i
	elif i >= sub_win + SUB_MAX:
		sub_win = i - SUB_MAX + 1
	sub_win = clampi(sub_win, 0, n - SUB_MAX)


func _visible_cells() -> int:
	return mini((lists[slice] as Array).size(), SUB_MAX) if slice >= 0 else 0


func _cell_angle(j: int) -> float:
	var vis := _visible_cells()
	return slice * 45.0 + (j - sub_win - (vis - 1) / 2.0) * SUB_STEP


func _cell_at(ang: float) -> int:
	for j in range(sub_win, sub_win + _visible_cells()):
		if absf(_ang_diff(ang, _cell_angle(j))) <= SUB_STEP * 0.5:
			return j
	return -1


# ------------------------------------------------------------------ geometry helpers (0 degrees = up, clockwise)
static func _dir(deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(sin(a), -cos(a))


static func _angle_of(v: Vector2) -> float:
	return rad_to_deg(atan2(v.x, -v.y))


static func _ang_diff(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0


func _arc_pts(c: Vector2, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		pts.append(c + _dir(lerpf(a0, a1, float(i) / n)) * r)
	return pts


func _sector(c: Vector2, r0: float, r1: float, a0: float, a1: float) -> PackedVector2Array:
	var n := maxi(6, int(absf(a1 - a0) / 3.0))
	var pts := _arc_pts(c, r1, a0, a1, n)
	var inner := _arc_pts(c, r0, a1, a0, n)
	pts.append_array(inner)
	return pts


# ------------------------------------------------------------------ drawing
func _draw() -> void:
	var k := UiKit.k()
	var s := k * lerpf(0.92, 1.0, anim)
	var a := clampf(anim, 0.0, 1.0)
	var c := size * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.INK, 0.2 * a))
	# the eight slices
	for i in lists.size():
		var mid := i * 45.0
		var on := i == slice
		var l: Array = lists[i]
		var fill := UiKit.PAPER.lerp(UiKit.GOLD, 0.22) if on else UiKit.PAPER
		draw_colored_polygon(_sector(c, R_IN * s, R_OUT * s, mid - HALF, mid + HALF), Color(fill, 0.96 * a))
		var lw := maxf(1.5, 2.0 * k)
		draw_polyline(_arc_pts(c, R_OUT * s, mid - HALF, mid + HALF, 16), Color(UiKit.INK, a), lw, true)
		draw_polyline(_arc_pts(c, R_IN * s, mid - HALF, mid + HALF, 10), Color(UiKit.INK, a), lw, true)
		if on:
			draw_polyline(_arc_pts(c, R_GOLD * s, mid - HALF, mid + HALF, 16), Color(UiKit.GOLD, a), 5.0 * s, true)
		var at := c + _dir(mid) * R_ICON * s
		if l.is_empty():
			var g := 32.0 * s
			UiGlyph.draw(self, String(WheelItems.SLICES[i][2]), Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), Color(UiKit.INK2, 0.45 * a))
			continue
		var e: Dictionary = l[clampi(int(cur_idx[i]), 0, l.size() - 1)]
		if on and sub >= 0 and not sub_open:
			e = l[sub]
		var px := (64.0 + (8.0 * grow if on else 0.0)) * s
		_icon(e, at, px, a)
		_count(String(e.count), at + Vector2(px * 0.36, px * 0.36), s, a)
	# the sub-ring of the picked slice
	if slice >= 0 and sub_open:
		_draw_sub(c, s, a * sub_fade, k)
	# the picked slice's name, just outside the ring (outside the sub-ring when it is open)
	if slice >= 0:
		var r := (SUB_OUT + 14.0) if sub_open else R_NAME
		_label_at(String(WheelItems.SLICES[slice][1]), c + _dir(slice * 45.0) * (r + 2.0) * s, slice * 45.0, _f_bold, 14.0 * s, Color(UiKit.INK, a))
	_draw_centre(c, s, a)


func _draw_sub(c: Vector2, s: float, a: float, k: float) -> void:
	var l: Array = lists[slice]
	var vis := _visible_cells()
	var lw := maxf(1.5, 2.0 * k)
	var picked := sub if sub >= 0 else int(cur_idx[slice])
	for j in range(sub_win, sub_win + vis):
		var m := _cell_angle(j)
		var on := j == picked
		var fill := UiKit.PAPER.lerp(UiKit.GOLD, 0.22) if on else UiKit.PAPER
		draw_colored_polygon(_sector(c, SUB_IN * s, SUB_OUT * s, m - 17.0, m + 17.0), Color(fill, 0.96 * a))
		draw_polyline(_arc_pts(c, SUB_OUT * s, m - 17.0, m + 17.0, 12), Color(UiKit.INK, a), lw, true)
		draw_polyline(_arc_pts(c, SUB_IN * s, m - 17.0, m + 17.0, 12), Color(UiKit.INK, a), lw, true)
		if on:
			draw_polyline(_arc_pts(c, (SUB_OUT + 4.5) * s, m - 17.0, m + 17.0, 12), Color(UiKit.GOLD, a), 5.0 * s, true)
		var at := c + _dir(m) * SUB_ICON * s
		var e: Dictionary = l[j]
		var px := 48.0 * s
		_icon(e, at, px, a)
		_count(String(e.count), at + Vector2(px * 0.42, px * 0.36), s, a)
	# small arrows at the ends when more things are hidden
	if l.size() > vis:
		var r := (SUB_IN + SUB_OUT) * 0.5 * s
		if sub_win > 0:
			_arrow(c, _cell_angle(sub_win) - 22.0, r, -1.0, s, a)
		if sub_win + vis < l.size():
			_arrow(c, _cell_angle(sub_win + vis - 1) + 22.0, r, 1.0, s, a)


func _arrow(c: Vector2, ang: float, r: float, way: float, s: float, a: float) -> void:
	var p := c + _dir(ang) * r
	var t := _dir(ang + 90.0) * way
	var n := _dir(ang)
	var pts := PackedVector2Array([p + t * 7.0 * s, p - t * 3.0 * s + n * 6.0 * s, p - t * 3.0 * s - n * 6.0 * s])
	draw_colored_polygon(pts, Color(UiKit.INK, 0.8 * a))


func _icon(e: Dictionary, at: Vector2, px: float, a: float) -> void:
	var pic := String(e.get("pic", ""))
	var tex: Texture2D = ItemIcon.picture(pic, 64.0) if pic != "" else null
	if tex:
		draw_texture_rect(tex, Rect2(at - Vector2(px, px) * 0.5, Vector2(px, px)), false, Color(1, 1, 1, a))
	else:
		var g := px * 0.62
		WGlyph.draw(self, String(e.get("glyph", "")), Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), Color(UiKit.INK, a), 2.0)


func _count(text: String, at: Vector2, s: float, a: float) -> void:
	if text == "" or _f_bold == null:
		return
	var fs := int(round(14.0 * s))
	var w := _f_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs * 1.35
	var r := Rect2(at - Vector2(w * 0.5 + 6.0 * s, h * 0.5), Vector2(w + 12.0 * s, h))
	draw_set_transform(Vector2.ZERO)
	_pill.bg_color = Color(UiKit.CREAM, a)
	_pill.border_color = Color(UiKit.LINE, a)
	_pill.set_corner_radius_all(int(h * 0.5))
	draw_style_box(_pill, r)
	draw_string(_f_bold, Vector2(r.position.x + 6.0 * s, r.position.y + h * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.INK, a))


## Text placed at a point on a circle: left of the point on the left half, right of it on the right half.
func _label_at(text: String, p: Vector2, ang: float, f: Font, fsz: float, col: Color) -> void:
	if f == null:
		return
	var fs := int(round(fsz))
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var d := _dir(ang)
	var x := p.x - w * 0.5 + d.x * w * 0.5
	var y := p.y + fs * 0.36 + d.y * fs * 0.6
	# a soft paper halo so the name reads on the snow
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
		draw_string(f, Vector2(x, y) + o * 2.0, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.PAPER, col.a * 0.85))
	draw_string(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_centre(c: Vector2, s: float, a: float) -> void:
	draw_circle(c, R_CENTRE * s, Color(UiKit.CREAM, a))
	draw_arc(c, R_CENTRE * s, 0.0, TAU, 64, Color(UiKit.INK, a), maxf(1.5, 2.0 * s), true)
	var e := picked_entry()
	var title := "Hands"
	var state := "put away"
	var hk := ""
	var verb := ""
	if not e.is_empty():
		title = String(e.name)
		state = String(e.state) if String(e.count) == "" else ("%s - %s" % [String(e.count), String(e.state)] if String(e.state) != "" else String(e.count))
		hk = String(e.hk)
		verb = String(e.verb)
	elif slice < 0:
		title = "No change"
		state = "move to pick"
		hk = "Q"
		verb = "let go"
	var maxw := 160.0 * s
	# title: Patrick Hand 24, one line, shrinks to fit
	if _f_head:
		var fs := int(round(24.0 * s))
		while fs > 12 and _f_head.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > maxw:
			fs -= 1
		var w := _f_head.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_f_head, c + Vector2(-w * 0.5, -14.0 * s), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.INK, a))
	if _f_body and state != "":
		var fs2 := int(round(14.0 * s))
		var st := state
		while st.length() > 4 and _f_body.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x > maxw:
			st = st.substr(0, st.length() - 2).strip_edges()
		if st != state:
			st += "…"
		var w2 := _f_body.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		draw_string(_f_body, c + Vector2(-w2 * 0.5, 12.0 * s), st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(UiKit.INK2, a))
	if hk != "" and _f_bold and _f_body:
		var fs3 := int(round(14.0 * s))
		var kw := _f_bold.get_string_size(hk, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x + 14.0 * s
		var vw := _f_body.get_string_size(verb, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
		var total := kw + 6.0 * s + vw
		var x0 := c.x - total * 0.5
		var y0 := c.y + 26.0 * s
		var h := fs3 * 1.45
		_chip.bg_color = Color(UiKit.CREAM, a)
		_chip.border_color = Color(UiKit.INK, a)
		_chip.set_border_width_all(maxi(1, int(round(1.5 * s))))
		draw_style_box(_chip, Rect2(x0, y0, kw, h))
		draw_string(_f_bold, Vector2(x0 + 7.0 * s, y0 + h * 0.5 + fs3 * 0.36), hk, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, Color(UiKit.INK, a))
		draw_string(_f_body, Vector2(x0 + kw + 6.0 * s, y0 + h * 0.5 + fs3 * 0.36), verb, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, Color(UiKit.INK, a))
