class_name ItemIcon
extends Control
## Small ink doodles for the inventory and the backpack strip, drawn in code (no picture files).
## One look for all of them: ink lines, paper fill, a single gold accent.

const INK := Color("3b2a20")
const GOLD := Color("d9962b")
const PAPER := Color("fff7e8")

## Inventory tabs, in the order they are shown.
const TABS := [["all", "All"], ["tool", "Tools"], ["toy", "Weapons and toys"], ["food", "Food"], ["drink", "Drinks"], ["ranch", "Seeds and ranch"], ["other", "Other"]]
const DRINK_WORDS := ["milk", "cocoa", "cider", "juice", "tea", "coffee", "soda", "water", "punch", "nog"]

var what := "other":
	set(v):
		what = v
		queue_redraw()
var faded := false:
	set(v):
		faded = v
		queue_redraw()


# --- art seat --- picture icons: each item's own model, inked. Made again by tools/make_icons.sh
# (table art_src/scripts/icons/icons.json) into assets/ui/icons/items/<id>.png (128) and <id>_48.png.
const PIC_DIR := "res://assets/ui/icons/items/"
static var _pics: Dictionary = {}
var pic: Texture2D = null:
	set(v):
		pic = v
		queue_redraw()


## The picture of an item at about `px` on screen, or null while it has none yet.
static func picture(item: String, px: float = 64.0) -> Texture2D:
	var key := item + ("_48" if px <= 56.0 else "")
	if not _pics.has(key):
		var p := PIC_DIR + key + ".png"
		if not ResourceLoader.exists(p):
			p = PIC_DIR + "tool_" + key + ".png"      # hand tools are filed as tool_<name>
		_pics[key] = load(p) if ResourceLoader.exists(p) else null
	return _pics[key]


## The icon of one item: its own picture when there is one, else the doodle of its kind.
static func for_item(item: String, px: float = 30.0) -> ItemIcon:
	var ic := make(icon_of(item), px)
	ic.pic = picture(item, px)
	return ic
# --- end art seat ---


static func make(kind: String, px: float = 30.0) -> ItemIcon:
	var ic := ItemIcon.new()
	ic.what = kind
	ic.custom_minimum_size = Vector2(px, px)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## The item inside whatever someone carries ("goods:feed:3" -> "feed", "food:pie:2" -> "pie").
static func base_item(carried: String) -> String:
	var p := carried.split(":")
	if p.size() >= 2 and (p[0] == "goods" or p[0] == "food" or p[0] == "item"):   # --- items seat --- "item:scrap:10" -> "scrap"
		return p[1]
	return carried


## Which inventory tab an item belongs to. A new item can say it itself with a "cat" field
## in its Defs.ITEMS row ("tool", "toy", "food", "drink", "ranch" or "other").
static func cat_of(item: String) -> String:
	var d: Dictionary = Defs.ITEMS.get(item, {})
	if d.has("cat"):
		return String(d["cat"])
	var kind := String(d.get("kind", ""))
	if kind == "tool":
		return "tool"
	if kind in ["weapon", "toy"]:
		return "toy"
	if kind == "drink":
		return "drink"
	if kind in ["food", "produce"]:
		var words := (item + " " + String(d.get("name", ""))).to_lower()
		for w: String in DRINK_WORDS:
			if words.contains(w):
				return "drink"
		return "food" if kind == "food" or d.has("food") else "ranch"
	if kind in ["seed", "kit", "supply"]:
		return "ranch"
	return "other"


## The doodle for an item: its own where there is one, else the doodle of its tab.
static func icon_of(item: String) -> String:
	var d: Dictionary = Defs.ITEMS.get(item, {})
	var kind := String(d.get("kind", ""))
	if kind == "seed":
		return "seed"
	if kind == "kit":
		return "tool"
	if kind == "fish":
		return "fish"
	return cat_of(item)


func _draw() -> void:
	if pic != null:   # --- art seat ---
		draw_texture_rect(pic, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.4) if faded else Color.WHITE)
		return
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var ink := Color(INK, 0.35) if faded else INK
	var gold := Color(GOLD, 0.35) if faded else GOLD
	var paper := Color(PAPER, 0.5) if faded else PAPER
	var w := maxf(2.0, s * 0.075)
	match what:
		"tool":  # hammer
			_line(c, s, Vector2(-0.34, 0.36), Vector2(0.1, -0.08), gold, w * 1.5)
			_line(c, s, Vector2(-0.1, -0.34), Vector2(0.34, 0.06), ink, w * 2.8)
		"toy":  # a snowball in flight
			draw_circle(c + Vector2(0.1, 0.02) * s, s * 0.27, paper)
			draw_arc(c + Vector2(0.1, 0.02) * s, s * 0.27, 0.0, TAU, 32, ink, w, true)
			for i in 3:
				var y := -0.18 + i * 0.2
				_line(c, s, Vector2(-0.46, y), Vector2(-0.3 + absf(float(i) - 1.0) * 0.06, y), gold if i == 1 else ink, w)
		"food":  # carrot
			var body := PackedVector2Array([c + Vector2(-0.3, -0.06) * s, c + Vector2(-0.04, -0.3) * s, c + Vector2(0.38, 0.4) * s])
			draw_colored_polygon(body, gold)
			draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[0]]), ink, w, true)
			for tip: Vector2 in [Vector2(-0.44, -0.2), Vector2(-0.36, -0.42), Vector2(-0.14, -0.46)]:
				_line(c, s, Vector2(-0.19, -0.2), tip, ink, w)
		"drink":  # mug with steam
			var r := Rect2(c + Vector2(-0.3, -0.08) * s, Vector2(0.44, 0.44) * s)
			draw_rect(r, paper)
			draw_rect(r, ink, false, w)
			draw_arc(c + Vector2(0.14, 0.14) * s, s * 0.15, -PI * 0.5, PI * 0.5, 14, ink, w, true)
			for x: float in [-0.18, 0.02]:
				draw_polyline(PackedVector2Array([c + Vector2(x, -0.2) * s, c + Vector2(x + 0.07, -0.29) * s, c + Vector2(x, -0.38) * s, c + Vector2(x + 0.07, -0.46) * s]), gold, w * 0.8, true)
		"seed":  # sprout
			_line(c, s, Vector2(-0.32, 0.38), Vector2(0.32, 0.38), ink, w)
			_line(c, s, Vector2(0.0, 0.38), Vector2(0.0, -0.06), ink, w)
			for side: float in [-1.0, 1.0]:
				var leaf := PackedVector2Array()
				for i in 13:
					var a := float(i) / 12.0 * TAU
					leaf.append(c + (Vector2(side * 0.2, -0.2) + Vector2(cos(a) * 0.19, sin(a) * 0.1).rotated(-side * 0.6)) * s)
				draw_colored_polygon(leaf, gold if side > 0.0 else paper)
				draw_polyline(leaf, ink, w * 0.8, true)
		"ranch":  # crate
			var r2 := Rect2(c + Vector2(-0.34, -0.3) * s, Vector2(0.68, 0.64) * s)
			draw_rect(r2, paper)
			draw_rect(r2, ink, false, w)
			_line(c, s, Vector2(-0.34, -0.1), Vector2(0.34, -0.1), ink, w * 0.8)
			_line(c, s, Vector2(-0.34, 0.14), Vector2(0.34, 0.14), ink, w * 0.8)
			_line(c, s, Vector2(-0.16, -0.3), Vector2(-0.16, 0.34), gold, w * 0.8)
			_line(c, s, Vector2(0.16, -0.3), Vector2(0.16, 0.34), gold, w * 0.8)
		"fish":
			var fish := PackedVector2Array()
			for i in 17:
				var a2 := float(i) / 16.0 * TAU
				fish.append(c + Vector2(-0.08 + cos(a2) * 0.3, sin(a2) * 0.17) * s)
			draw_colored_polygon(fish, paper)
			draw_polyline(fish, ink, w, true)
			var tail := PackedVector2Array([c + Vector2(0.2, 0.0) * s, c + Vector2(0.44, -0.2) * s, c + Vector2(0.44, 0.2) * s])
			draw_colored_polygon(tail, gold)
			draw_polyline(PackedVector2Array([tail[0], tail[1], tail[2], tail[0]]), ink, w, true)
			draw_circle(c + Vector2(-0.22, -0.04) * s, w * 0.7, ink)
		"hands":  # an open hand: palm and four fingers
			draw_arc(c + Vector2(0.0, 0.14) * s, s * 0.22, 0.0, PI, 14, ink, w, true)
			for i in 4:
				var x2 := -0.21 + i * 0.14
				_line(c, s, Vector2(x2, 0.14), Vector2(x2, -0.2 - (0.1 if i in [1, 2] else 0.0)), gold if i == 1 else ink, w)
		"empty":
			draw_arc(c, s * 0.2, 0.0, TAU, 20, Color(INK, 0.22), w * 0.8, true)
		_:  # a paper tag on a string
			var tag := PackedVector2Array([c + Vector2(-0.34, 0.0) * s, c + Vector2(-0.1, -0.26) * s, c + Vector2(0.36, -0.26) * s, c + Vector2(0.36, 0.26) * s, c + Vector2(-0.1, 0.26) * s])
			draw_colored_polygon(tag, paper)
			draw_polyline(PackedVector2Array([tag[0], tag[1], tag[2], tag[3], tag[4], tag[0]]), ink, w, true)
			draw_circle(c + Vector2(-0.12, 0.0) * s, w * 0.9, gold)


func _line(c: Vector2, s: float, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(c + a * s, c + b * s, col, w, true)
