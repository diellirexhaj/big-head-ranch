class_name UiGlyph
extends RefCounted
## UI glyphs (art seat; docs/full/ART_UI_PLAN.md 4.1 and 6.12): simple ink shapes drawn by code on a 24-unit
## grid with 2-unit round strokes - map kinds, wheel slices, tabs, needs, marks. Not pictures: items have icons.
##   UiGlyph.draw(ci, "shop", Rect2(x, y, 24, 24), UiKit.INK)     inside any _draw()
##   UiGlyph.icon("shop", 20, UiKit.INK) -> Control                a small self-drawing control for containers
## An unknown name draws a small dot, so a builder is never blocked. tools/glyph_sheet.py previews them all.
## Commands per glyph: ["l", [x,y, x,y ...]] line, ["p", [...]] closed outline, ["a", cx,cy,r, from,to] arc in
## degrees (0 = right, 90 = down), ["c", cx,cy,r] ring, ["d", cx,cy,r] solid dot, ["f", [...]] solid shape.

# GLYPHS-BEGIN (kept JSON-shaped so tools/glyph_sheet.py can read it)
const G := {
	"all": [["p", [4,4, 10,4, 10,10, 4,10]], ["p", [14,4, 20,4, 20,10, 14,10]], ["p", [4,14, 10,14, 10,20, 4,20]], ["p", [14,14, 20,14, 20,20, 14,20]]],
	"ranch": [["p", [4,21, 4,11, 7,6, 12,3, 17,6, 20,11, 20,21]], ["p", [9,21, 9,14, 15,14, 15,21]], ["l", [9,14, 15,21]], ["l", [15,14, 9,21]], ["l", [10,9, 14,9]]],
	"shop": [["l", [5,4, 19,4, 21,9, 3,9, 5,4]], ["a", 6,9,3, 0,180], ["a", 12,9,3, 0,180], ["a", 18,9,3, 0,180], ["l", [5,12, 5,21, 19,21, 19,12]], ["l", [10,21, 10,15, 14,15, 14,21]]],
	"food": [["p", [5,9, 16,9, 15,19, 6,19]], ["a", 16.5,13,3, -80,80], ["l", [8,6, 9,4, 8,2]], ["l", [12,6, 13,4, 12,2]], ["l", [4,21, 17,21]]],
	"work": [["p", [6,5, 18,5, 18,21, 6,21]], ["p", [9,3, 15,3, 15,7, 9,7]], ["l", [9,11, 15,11]], ["l", [9,15, 15,15]], ["l", [9,18, 13,18]]],
	"fun": [["c", 12,10,7], ["l", [12,3, 12,17]], ["l", [5,10, 19,10]], ["l", [7,5, 17,15]], ["l", [17,5, 7,15]], ["l", [8,21, 12,10, 16,21]], ["l", [6,21, 18,21]]],
	"wild": [["l", [11,21, 10,14, 6,9, 4,3]], ["l", [10,14, 4,12]], ["l", [6,9, 8,4]], ["l", [13,21, 14,14, 18,9, 20,3]], ["l", [14,14, 20,12]], ["l", [18,9, 16,4]]],
	"story": [["p", [12,2.5, 14.6,8.8, 21.5,9.3, 16.2,13.7, 17.9,20.5, 12,16.8, 6.1,20.5, 7.8,13.7, 2.5,9.3, 9.4,8.8]]],
	"friend": [["c", 12,8,4], ["a", 12,21,7.5, 180,360]],
	"pin": [["a", 12,9.5,6.5, 150,390], ["l", [6.4,12.8, 12,21.5, 17.6,12.8]], ["d", 12,9.5,2]],
	"fuel": [["p", [5,21, 5,5, 15,5, 15,21]], ["p", [7.5,8, 12.5,8, 12.5,12, 7.5,12]], ["l", [15,9, 18,9, 19,10, 19,17, 20.5,17, 20.5,7, 18.5,5]], ["l", [3,21, 17,21]]],
	"garage": [["l", [5,19, 13,11]], ["a", 15.5,8.5,4.5, 135,405], ["l", [16,4, 16,8, 20,8]], ["c", 5,19,1.5]],
	"bank": [["p", [3,9, 12,3, 21,9]], ["l", [3,21, 21,21]], ["l", [4,18, 20,18]], ["l", [6,11, 6,18]], ["l", [10,11, 10,18]], ["l", [14,11, 14,18]], ["l", [18,11, 18,18]]],
	"clinic": [["p", [9,3, 15,3, 15,9, 21,9, 21,15, 15,15, 15,21, 9,21, 9,15, 3,15, 3,9, 9,9]]],
	"clothes": [["p", [8,4, 3,8, 6,12, 8,10.5, 8,21, 16,21, 16,10.5, 18,12, 21,8, 16,4]], ["a", 12,4,3, 0,180]],
	"home": [["l", [3,12, 12,4, 21,12]], ["l", [6,10, 6,21, 18,21, 18,10]], ["l", [10,21, 10,15, 14,15, 14,21]]],
	"airfield": [["p", [12,2, 13.5,4, 13.5,9, 21,13, 21,15, 13.5,13.5, 13,18, 16,20, 16,21.5, 12,20.5, 8,21.5, 8,20, 11,18, 10.5,13.5, 3,15, 3,13, 10.5,9, 10.5,4]]],
	"ruins": [["l", [3,21, 21,21]], ["l", [6,21, 6,10]], ["a", 12,10,6, 180,250], ["l", [9.9,4.4, 11,7, 13,5.5]], ["l", [18,21, 18,13, 16.5,11.5, 17,10]], ["l", [10,21, 10,18, 13,18, 13,21]]],
	"mansion": [["l", [2,12, 7,6, 12,12, 17,6, 22,12]], ["l", [4,10, 4,21, 20,21, 20,10]], ["l", [10.5,21, 10.5,16, 13.5,16, 13.5,21]], ["p", [6,13, 9,13, 9,16, 6,16]], ["p", [15,13, 18,13, 18,16, 15,16]]],
	"search": [["c", 10,10,6], ["l", [14.5,14.5, 20,20]]],
	"route": [["c", 6,18,2.2], ["d", 18,6,2.5], ["l", [6,15.5, 6,12, 18,12, 18,9]]],
	"track": [["c", 12,12,7], ["d", 12,12,2], ["l", [12,2, 12,5]], ["l", [12,19, 12,22]], ["l", [2,12, 5,12]], ["l", [19,12, 22,12]]],
	"close": [["l", [6,6, 18,18]], ["l", [18,6, 6,18]]],
	"tools": [["l", [5,20, 14,11]], ["p", [11,8, 15,4, 21,10, 17,14]], ["l", [15,4, 13,2]]],
	"weapons": [["a", 8,12,10, -55,55], ["l", [13.7,3.8, 13.7,20.2]], ["l", [4,12, 21,12]], ["l", [18,9, 21,12, 18,15]], ["l", [3,10, 5,12, 3,14]]],
	"toys": [["c", 7.5,17,3.8], ["c", 16.5,17,3.8], ["c", 12,9.5,3.8]],
	"seeds": [["l", [12,21, 12,11]], ["p", [12,13, 8,12, 5,8, 9,7.5, 12,10]], ["p", [12,11, 14.5,6.5, 19,4.5, 18.5,9, 12,13]], ["l", [7,21, 17,21]]],
	"carry": [["p", [4,8, 12,4, 20,8, 20,17, 12,21, 4,17]], ["l", [4,8, 12,12, 20,8]], ["l", [12,12, 12,21]]],
	"actions": [["c", 12,5,2.5], ["l", [12,8, 12,15]], ["l", [12,10, 7,13]], ["l", [12,10, 17,5]], ["l", [12,15, 8,21]], ["l", [12,15, 16,21]]],
	"hands": [["l", [7,13, 7,7]], ["l", [10,12, 10,4]], ["l", [13,12, 13,4]], ["l", [16,12, 16,6]], ["l", [7,13, 7,16, 10,21, 16,21, 19,15, 19,11]], ["l", [16,13, 19,11]]],
	"last": [["a", 12,12,7, -60,240], ["l", [5.0,5.6, 8.5,5.9, 7.0,9.1]]],
	"energy": [["p", [13,2, 5,13, 11,13, 10,22, 19,10, 13,10]]],
	"hunger": [["p", [12,8, 9,6.5, 6,7, 4,10, 4,14, 6,18.5, 9,20.5, 12,19.5, 15,20.5, 18,18.5, 20,14, 20,10, 18,7, 15,6.5]], ["l", [12,8, 12.5,4]], ["p", [12.8,5.2, 15,3, 17.5,3.2, 15.5,5.2]]],
	"warmth": [["l", [12,21, 7,18, 6,13, 9,8, 10,11, 12,3, 16,9, 18,14, 17,18, 12,21]], ["l", [12,21, 10,18, 11,15, 13,13, 14,17, 12,21]]],
	"money": [["c", 12,12,8], ["c", 12,12,4.5]],
	"time": [["c", 12,12,8.5], ["l", [12,7, 12,12, 15.5,14]]],
	"locked": [["p", [6,11, 18,11, 18,21, 6,21]], ["a", 12,11,4, 180,360], ["l", [8,11, 8,9]], ["l", [16,11, 16,9]], ["d", 12,16,1.5]],
	"ready": [["l", [5,12.5, 10,17.5, 19,7]]],
	"new": [["f", [12,3, 14,10, 21,12, 14,14, 12,21, 10,14, 3,12, 10,10]]],
	"keep": [["l", [12,20, 4.5,12.5, 4,8.5, 6,5.5, 9,5, 12,8, 15,5, 18,5.5, 20,8.5, 19.5,12.5, 12,20]]]
}
# GLYPHS-END


static func has(name: String) -> bool:
	return G.has(name)


static func names() -> Array:
	return G.keys()


## Draws one glyph into rect (square; a wide rect centres it). Stroke = 2 grid units, at least 1.5 px.
static func draw(ci: CanvasItem, name: String, rect: Rect2, col: Color, stroke_units: float = 2.0) -> void:
	var s := minf(rect.size.x, rect.size.y) / 24.0
	var o := rect.position + (rect.size - Vector2(24.0 * s, 24.0 * s)) * 0.5
	var w := maxf(stroke_units * s, 1.5)
	if not G.has(name):
		ci.draw_circle(o + Vector2(12, 12) * s, 3.0 * s, col)
		return
	for cmd: Array in G[name]:
		var kind := String(cmd[0])
		match kind:
			"l", "p", "f":
				var pts := PackedVector2Array()
				var a: Array = cmd[1]
				for i in range(0, a.size() - 1, 2):
					pts.append(o + Vector2(float(a[i]), float(a[i + 1])) * s)
				if kind == "f":
					ci.draw_colored_polygon(pts, col)
					continue
				if kind == "p":
					pts.append(pts[0])
				ci.draw_polyline(pts, col, w, true)
				for p in [pts[0], pts[pts.size() - 1]]:      # round caps
					ci.draw_circle(p, w * 0.5, col)
			"a":
				var c := o + Vector2(float(cmd[1]), float(cmd[2])) * s
				var r := float(cmd[3]) * s
				var a0 := deg_to_rad(float(cmd[4]))
				var a1 := deg_to_rad(float(cmd[5]))
				var segs := maxi(8, int(absf(a1 - a0) * r / 3.0))
				ci.draw_arc(c, r, a0, a1, segs, col, w, true)
				ci.draw_circle(c + Vector2(cos(a0), sin(a0)) * r, w * 0.5, col)
				ci.draw_circle(c + Vector2(cos(a1), sin(a1)) * r, w * 0.5, col)
			"c":
				var c2 := o + Vector2(float(cmd[1]), float(cmd[2])) * s
				var r2 := float(cmd[3]) * s
				ci.draw_arc(c2, r2, 0.0, TAU, maxi(16, int(r2 * 2.0)), col, w, true)
			"d":
				ci.draw_circle(o + Vector2(float(cmd[1]), float(cmd[2])) * s, float(cmd[3]) * s, col)


## A small control that draws one glyph (for HBoxes, buttons, chips). Change .glyph / .color and call queue_redraw().
static func icon(name: String, size_px: float, col: Color) -> Control:
	var c := _GlyphIcon.new()
	c.glyph = name
	c.color = col
	c.custom_minimum_size = Vector2(size_px, size_px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


class _GlyphIcon extends Control:
	var glyph := ""
	var color := Color.BLACK

	func _draw() -> void:
		UiGlyph.draw(self, glyph, Rect2(Vector2.ZERO, size), color)
