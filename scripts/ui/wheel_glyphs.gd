extends RefCounted
## (no class_name: used through preload as WGlyph)
## Ink glyphs for things that have no picture icon yet (the toy gear, the guns, the actions), in the same
## 24-unit grammar as UiGlyph (scripts/ui/ui_glyphs.gd); every other name falls back to UiGlyph.

const G := {
	"gear_w_noodle": [["p", [3.5,17.5, 16.5,4.5, 19.5,7.5, 6.5,20.5]], ["l", [7.5,13.5, 10.5,16.5]], ["l", [11.5,9.5, 14.5,12.5]]],
	"gear_w_gloves": [["p", [7,20, 7,9, 9,5, 14,4, 18,6, 19,11, 17,15, 17,20]], ["l", [7,20, 17,20]], ["l", [7,13, 11,13, 12,9]]],
	"gear_w_pan": [["c", 10,13,7], ["l", [15,8, 21,2]]],
	"gear_w_lid": [["a", 12,16,9, 180,360], ["l", [3,16, 21,16]], ["c", 12,5.5,1.8]],
	"gear_w_bat": [["p", [3.5,19.5, 5,21, 20.5,8, 21,4.5, 19,3, 15.5,4]]],
	"gear_w_sling": [["l", [12,21, 12,13]], ["l", [12,13, 7,5]], ["l", [12,13, 17,5]], ["l", [7,5, 12,9.5, 17,5]]],
	"gear_w_blaster": [["p", [3,9, 16,9, 16,13, 9,13, 8,19, 4,19, 5,13, 3,13]], ["c", 19.5,11,2.5]],
	"gear_w_horn": [["p", [3,9, 9,9, 9,15, 3,15]], ["p", [9,10.5, 20,5, 20,19, 9,13.5]]],
	"gun_pistol": [["p", [3,8, 20,8, 20,12, 10,12, 9,19, 4,19, 6,12, 3,12]], ["l", [10,12, 12,15, 9,15]]],
	"gun_long": [["p", [2,9, 22,9, 22,11, 12,11, 11,13, 4,17, 2,14, 8,11, 2,11]]],
	"gun_tube": [["p", [3,8, 21,8, 21,13, 3,13]], ["l", [9,13, 9,19]], ["l", [15,13, 15,17]]],
	"emote_dance": [["l", [8,18, 8,5, 17,3, 17,16]], ["d", 6,18,2.6], ["d", 15,16,2.6]],
	"emote_flop": [["c", 5,16,2.6], ["l", [8,16, 16,16, 21,19]], ["l", [12,16, 14,11]], ["l", [16,16, 20,13]]],
}


static func draw(ci: CanvasItem, name: String, rect: Rect2, col: Color, stroke_units: float = 2.0) -> void:
	if not G.has(name):
		UiGlyph.draw(ci, name, rect, col, stroke_units)
		return
	var s := minf(rect.size.x, rect.size.y) / 24.0
	var o := rect.position + (rect.size - Vector2(24.0 * s, 24.0 * s)) * 0.5
	var w := maxf(stroke_units * s, 1.5)
	for cmd: Array in G[name]:
		var kind := String(cmd[0])
		match kind:
			"l", "p":
				var pts := PackedVector2Array()
				var a: Array = cmd[1]
				for i in range(0, a.size() - 1, 2):
					pts.append(o + Vector2(float(a[i]), float(a[i + 1])) * s)
				if kind == "p":
					pts.append(pts[0])
				ci.draw_polyline(pts, col, w, true)
				for p: Vector2 in [pts[0], pts[pts.size() - 1]]:
					ci.draw_circle(p, w * 0.5, col)
			"a":
				var c := o + Vector2(float(cmd[1]), float(cmd[2])) * s
				var r := float(cmd[3]) * s
				var a0 := deg_to_rad(float(cmd[4]))
				var a1 := deg_to_rad(float(cmd[5]))
				ci.draw_arc(c, r, a0, a1, maxi(8, int(absf(a1 - a0) * r / 3.0)), col, w, true)
			"c":
				var c2 := o + Vector2(float(cmd[1]), float(cmd[2])) * s
				var r2 := float(cmd[3]) * s
				ci.draw_arc(c2, r2, 0.0, TAU, maxi(16, int(r2 * 2.0)), col, w, true)
			"d":
				ci.draw_circle(o + Vector2(float(cmd[1]), float(cmd[2])) * s, float(cmd[3]) * s, col)
