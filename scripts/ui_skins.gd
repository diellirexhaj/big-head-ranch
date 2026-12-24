extends RefCounted
## Business panel skins: every business card gets its own look (lettering, a small emblem drawn in
## code, its own "material" and ONE muted accent), still calm and readable like the rest of the game.
##
## Use (from any UI code):
##   const BizSkin := preload("res://scripts/ui_skins.gd")
##   var v := ui._open("shop:" + id, Vector2(620, 0))      # the usual card
##   BizSkin.header(ui, id, v, "Display name")             # skinned header instead of ui._title()
##   ... add rows to v as usual ...
##   BizSkin.finish(ui, id, ui.card_pc, v)                 # paper, pattern, buttons, colours
## A new business = one entry in SKINS (fields below). No skin entry = the plain journal card.

const UiKit := preload("res://scripts/ui/ui_kit.gd")   # --- art seat ---

const SKINS := {
	# id: paper, edge, accent (the one muted colour), ink (text), dim (quiet text), radius,
	#     font ("xmas", "hand", "bold", "spaced"), pattern, emblem, sub (small line under the name),
	#     band (optional colour strip behind the header), band_ink, dark (light text on dark material)
	"general": {"paper": Color("#fbf7ee"), "edge": Color("#bcae94"), "accent": Color("#a5493c"), "ink": Color("#3a2c22"),
		"dim": Color("#8c7a66"), "radius": 3, "font": "spaced", "pattern": "receipt", "emblem": "seed",
		"sub": "Food  ·  Supplies  ·  Decorations  ·  Clothes  ·  Est. 1952"},
	"stand": {"paper": Color("#e7c896"), "edge": Color("#6a4526"), "accent": Color("#9a3a2c"), "ink": Color("#3a2414"),
		"dim": Color("#6f5236"), "radius": 6, "font": "hand", "pattern": "wood", "emblem": "crate",
		"sub": "Fresh from the ranch"},
	"diner": {"paper": Color("#fffaf1"), "edge": Color("#7d3b33"), "accent": Color("#b44a40"), "ink": Color("#3b2620"),
		"dim": Color("#8f7466"), "radius": 12, "font": "bold", "pattern": "checker", "emblem": "burger",
		"sub": "Hot food  ·  Open late"},
	"livestock": {"paper": Color("#e9dab8"), "edge": Color("#7a6640"), "accent": Color("#5e6e38"), "ink": Color("#352a1a"),
		"dim": Color("#7a6a4c"), "radius": 4, "font": "spaced", "pattern": "burlap", "emblem": "hen",
		"sub": "Animals  ·  Feed  ·  Grain"},
	"dealer": {"paper": Color("#f3f1ec"), "edge": Color("#2f3e55"), "accent": Color("#34496a"), "ink": Color("#232a35"),
		"dim": Color("#6c7482"), "radius": 10, "font": "bold", "pattern": "pinstripe", "emblem": "car",
		"sub": "New and used sleds, trucks and cars", "band": Color("#2f3e55"), "band_ink": Color("#f3efe4")},
	"hardware": {"paper": Color("#d8c19c"), "edge": Color("#5d4630"), "accent": Color("#b5682c"), "ink": Color("#33241a"),
		"dim": Color("#6c5640"), "radius": 5, "font": "spaced", "pattern": "pegboard", "emblem": "hammer",
		"sub": "Kits  ·  Tools  ·  Know-how"},
	"market": {"paper": Color("#f6f8f1"), "edge": Color("#5d8077"), "accent": Color("#3e7a72"), "ink": Color("#24302c"),
		"dim": Color("#6f807a"), "radius": 8, "font": "bold", "pattern": "shelf", "emblem": "basket",
		"sub": "Fresh every morning at 4:00"},
	"clinic": {"paper": Color("#f7f8f5"), "edge": Color("#8a9690"), "accent": Color("#ad4b46"), "ink": Color("#2b3230"),
		"dim": Color("#76807c"), "radius": 6, "font": "hand", "pattern": "chart", "emblem": "cross",
		"sub": "Check-ups for tired ranchers"},
	"garage": {"paper": Color("#e5ecf1"), "edge": Color("#4b6479"), "accent": Color("#3f6585"), "ink": Color("#1f2c38"),
		"dim": Color("#5f7385"), "radius": 4, "font": "spaced", "pattern": "grid", "emblem": "wrench",
		"sub": "Work order  ·  Tow, tune and paint"},
	"realty": {"paper": Color("#f6efe4"), "edge": Color("#5f4660"), "accent": Color("#6e4c6c"), "ink": Color("#2f2430"),
		"dim": Color("#7d6c7c"), "radius": 2, "font": "xmas", "pattern": "frame", "emblem": "house",
		"sub": "Homes  ·  Land  ·  Businesses"},
	"gas": {"paper": Color("#eef0ec"), "edge": Color("#3d5566"), "accent": Color("#2f6f8f"), "ink": Color("#1e2a30"),
		"dim": Color("#66757d"), "radius": 14, "font": "bold", "pattern": "pump", "emblem": "pump",
		"sub": "Fuel  ·  Snacks  ·  Ice scrapers", "band": Color("#24333c"), "band_ink": Color("#9fe0c8")},
	"tuner": {"paper": Color("#eef1f3"), "edge": Color("#2c3e50"), "accent": Color("#ad3f3b"), "ink": Color("#1f2933"),
		"dim": Color("#5d6b78"), "radius": 6, "font": "spaced", "pattern": "dyno", "emblem": "wrench",
		"sub": "Spec sheet  ·  Parts  ·  Paint"},
	"coffee": {"paper": Color("#2f3532"), "edge": Color("#6b5a46"), "accent": Color("#d39a68"), "ink": Color("#efe9dc"),
		"dim": Color("#b7b0a2"), "radius": 8, "font": "hand", "pattern": "chalk", "emblem": "cup",
		"sub": "Cocoa  ·  Coffee  ·  Cosy chairs", "dark": true},
}


## pattern -> [button corner radius, how much darker than the paper, optional own button colour]
const BUTTON_LOOKS := {
	"receipt": [0, 0.04], "pegboard": [3, 0.0, "#f1dfb8"], "wood": [4, 0.0, "#d3a76c"], "checker": [18, 0.05],
	"pinstripe": [8, 0.06], "grid": [2, 0.06], "dyno": [2, 0.06], "chart": [4, 0.05], "frame": [0, 0.05],
	"burlap": [3, 0.0, "#dcc89c"], "shelf": [6, 0.05], "pump": [12, 0.07], "chalk": [10, 0.0],
}


static func has(id: String) -> bool:
	return SKINS.has(id)


static func _font(ui: GameUI, kind: String) -> Font:
	match kind:
		"xmas":
			return ui.font_xmas
		"hand":
			return ui.font_hand
		"spaced":
			return ui.font_spaced
	return ui.font_bold


## The skinned header: emblem + the business name in its own lettering + a small line under it.
static func header(ui: GameUI, id: String, v: VBoxContainer, title: String) -> void:
	var sk: Dictionary = SKINS[id]
	if ui.menu_new:   # --- art seat --- the kit: one paper for every shop; the emblem, name and line carry it
		_kit_header(v, sk, title)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var em := Emblem.new()
	em.kind = String(sk.emblem)
	em.accent = sk.accent
	em.ink = sk.band_ink if sk.has("band") else sk.ink
	em.paper = sk.paper
	em.custom_minimum_size = Vector2(56, 56)
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(em)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tv)
	var nl := Label.new()
	var fk := String(sk.font)
	nl.text = title.to_upper() if fk == "spaced" else title
	nl.add_theme_font_override("font", _font(ui, fk))
	nl.add_theme_font_size_override("font_size", {"xmas": 40, "hand": 38, "spaced": 25, "bold": 30}.get(fk, 30))
	nl.add_theme_color_override("font_color", sk.band_ink if sk.has("band") else sk.accent.darkened(0.15))
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(nl)
	var sl := Label.new()
	sl.text = String(sk.sub)
	sl.add_theme_font_size_override("font_size", 14)
	sl.add_theme_color_override("font_color", Color(sk.band_ink, 0.75) if sk.has("band") else sk.dim)
	tv.add_child(sl)
	if sk.has("band"):
		var bp := PanelContainer.new()
		var bs := StyleBoxFlat.new()
		bs.bg_color = sk.band
		bs.set_corner_radius_all(maxi(int(sk.radius) - 4, 2))
		bs.content_margin_left = 14
		bs.content_margin_right = 14
		bs.content_margin_top = 8
		bs.content_margin_bottom = 10
		bp.add_theme_stylebox_override("panel", bs)
		bp.add_child(row)
		v.add_child(bp)
	else:
		v.add_child(row)
	var rule := Rule.new()
	rule.col = sk.accent
	rule.style = String(sk.pattern)
	rule.custom_minimum_size = Vector2(0, 10)
	v.add_child(rule)


## --- art seat --- the kit's shop header: the emblem in ink and gold on a cream disc, the name, the gold rule,
## the shop's line. ART_UI_PLAN.md 5.3 item 2.
static func _kit_header(v: VBoxContainer, sk: Dictionary, title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(16))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var em := Emblem.new()
	em.kind = String(sk.emblem)
	em.accent = UiKit.GOLD_DARK
	em.ink = UiKit.INK
	em.paper = UiKit.CREAM
	em.custom_minimum_size = Vector2(UiKit.px(60), UiKit.px(60))
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(em)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", UiKit.px(2))
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tv)
	tv.add_child(UiKit.title(title))
	tv.add_child(UiKit.label(String(sk.sub), UiKit.T_SMALL, UiKit.INK2))
	v.add_child(row)
	v.add_child(UiKit.rule())


## Paper, pattern, buttons and text colours for the whole card. Call after all rows are added.
static func finish(ui: GameUI, id: String, pc: PanelContainer, v: VBoxContainer) -> void:
	if pc == null or not SKINS.has(id) or ui.menu_new:   # --- art seat --- the kit's panel stays
		return
	var sk: Dictionary = SKINS[id]
	var dark := bool(sk.get("dark", false))
	var sb := StyleBoxFlat.new()
	sb.bg_color = sk.paper
	sb.border_color = sk.edge
	sb.set_border_width_all(3 if dark or String(sk.pattern) == "wood" else 2)
	sb.border_width_bottom = sb.border_width_top + 2
	sb.set_corner_radius_all(int(sk.radius))
	sb.corner_detail = 8
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18 if String(sk.pattern) != "checker" else 30
	sb.content_margin_bottom = 20 if String(sk.pattern) != "receipt" else 26
	sb.shadow_color = Color(0.12, 0.08, 0.05, 0.36)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	pc.add_theme_stylebox_override("panel", sb)
	# the material, drawn behind the rows
	var back := Backdrop.new()
	back.sk = sk
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.margin = Vector4(sb.content_margin_left, sb.content_margin_top, sb.content_margin_right, sb.content_margin_bottom)
	pc.add_child(back)
	pc.move_child(back, 0)
	# buttons in the business's own colours
	var t := Theme.new()
	# buttons follow the material: a till ticket, a kraft price tag, a painted plank, a diner pill...
	var look: Array = BUTTON_LOOKS.get(String(sk.pattern), [int(sk.radius), 0.07])
	var brad: int = int(look[0])
	var btn_bg: Color = Color(sk.ink, 0.0) if dark else (Color(look[2]) if look.size() > 2 else sk.paper.darkened(float(look[1])))
	var n := _box(btn_bg, sk.edge if not dark else Color(sk.ink, 0.7), brad)
	if String(sk.pattern) == "receipt":
		n.set_border_width_all(1)
		n.border_width_bottom = 2
	var h := _box(sk.accent, sk.accent.darkened(0.3), brad)
	var p := _box(sk.accent.darkened(0.15), sk.accent.darkened(0.35), brad)
	p.border_width_bottom = 2
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = sk.accent.lightened(0.25)
	f.set_border_width_all(2)
	f.set_corner_radius_all(brad + 2)
	f.set_expand_margin_all(3)
	var d := _box(Color(btn_bg, btn_bg.a * 0.5), Color(sk.edge, 0.35), brad)
	var looks := {"normal": n, "hover": h, "pressed": p, "hover_pressed": p, "focus": f, "disabled": d}
	for k in looks:
		t.set_stylebox(k, "Button", looks[k])
	var light: Color = sk.paper if not dark else Color("#2a2420")
	t.set_color("font_color", "Button", sk.ink)
	t.set_color("font_focus_color", "Button", sk.ink)
	for k in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", light)
	t.set_color("font_disabled_color", "Button", Color(sk.ink, 0.4))
	t.set_color("font_color", "Label", sk.ink)
	t.set_color("default_color", "RichTextLabel", sk.ink)
	for k in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "CheckBox", sk.ink)
	pc.theme = t
	# words that asked for the journal's quiet brown or pine get the business's own versions
	_recolor(ui, v, sk)
	var outer := v.get_parent()
	while outer != null and outer != pc:
		if outer.get_parent() == pc:
			_recolor(ui, outer, sk)  # the pinned Close row lives outside v
		outer = outer.get_parent()


static func _recolor(ui: GameUI, root: Node, sk: Dictionary) -> void:
	for c in root.get_children():
		if c is Label and (c as Label).has_theme_color_override("font_color"):
			var col: Color = (c as Label).get_theme_color("font_color")
			if col.is_equal_approx(GameUI.DIM):
				(c as Label).add_theme_color_override("font_color", sk.dim)
			elif col.is_equal_approx(GameUI.PINE):
				(c as Label).add_theme_color_override("font_color", sk.accent if not sk.get("dark", false) else sk.accent.lightened(0.1))
			elif col.is_equal_approx(GameUI.INK) or col.is_equal_approx(GameUI.TEXT):
				(c as Label).add_theme_color_override("font_color", sk.ink)
		elif c is Button and (c as Button).has_theme_stylebox_override("normal") 				and (c as Button).get_theme_stylebox("normal") == ui._btn_styles("primary").normal:
			# a pine "go" button becomes the business accent (colour swatches keep their paint)
			var b := c as Button
			var st := _box(sk.accent, sk.accent.darkened(0.3), int(sk.radius))
			b.add_theme_stylebox_override("normal", st)
			b.add_theme_stylebox_override("hover", _box(sk.accent.lightened(0.1), sk.accent.darkened(0.3), int(sk.radius)))
		_recolor(ui, c, sk)


static func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 7
	sb.content_margin_bottom = 6
	return sb


## The business's material, drawn under the rows and out to the card edge.
class Backdrop extends Control:
	var sk: Dictionary = {}
	var margin := Vector4.ZERO   # left, top, right, bottom content margins of the card

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(-margin.x, -margin.y, size.x + margin.x + margin.z, size.y + margin.y + margin.w)
		var acc: Color = sk.accent
		var ink: Color = sk.ink
		match String(sk.pattern):
			"receipt":
				# faint dotted till rows, a torn zig-zag along the bottom edge
				var y := 90.0
				while y < size.y:
					var x := 0.0
					while x < size.x:
						draw_circle(Vector2(x, y), 0.9, Color(ink, 0.12))
						x += 7.0
					y += 34.0
				var zx := r.position.x + 6.0
				while zx < r.end.x - 6.0:
					draw_colored_polygon(PackedVector2Array([Vector2(zx, r.end.y - 2), Vector2(zx + 7, r.end.y + 7), Vector2(zx + 14, r.end.y - 2)]), sk.paper)
					zx += 14.0
			"wood":
				# planks with grain and nail heads
				var py := r.position.y + 4.0
				var i := 0
				while py < r.end.y:
					draw_line(Vector2(r.position.x + 3, py), Vector2(r.end.x - 3, py), Color(sk.edge, 0.22), 2.0)
					for g in 3:
						var gy := py + 12.0 + float(g) * 14.0
						if gy < r.end.y - 4.0:
							var pts := PackedVector2Array()
							for s in 9:
								var gx := lerpf(r.position.x + 10, r.end.x - 10, float(s) / 8.0)
								pts.append(Vector2(gx, gy + sin(float(s) * 1.3 + float(i + g)) * 2.0))
							draw_polyline(pts, Color(sk.edge, 0.07), 1.2, true)
					for nx in [r.position.x + 12.0, r.end.x - 12.0]:
						draw_circle(Vector2(nx, py + 22.0), 2.4, Color(sk.edge, 0.55))
					py += 46.0
					i += 1
			"checker":
				# a red-and-cream checker strip across the top of the menu
				var cx := r.position.x + 2.0
				var k := 0
				while cx < r.end.x - 2.0:
					for row in 2:
						if (k + row) % 2 == 0:
							draw_rect(Rect2(cx, r.position.y + 3.0 + float(row) * 9.0, minf(9.0, r.end.x - 2.0 - cx), 9.0), Color(acc, 0.85))
					cx += 9.0
					k += 1
			"burlap":
				var bx := r.position.x
				while bx < r.end.x:
					draw_line(Vector2(bx, r.position.y), Vector2(bx, r.end.y), Color(sk.edge, 0.08), 1.0)
					bx += 5.0
				var by := r.position.y
				while by < r.end.y:
					draw_line(Vector2(r.position.x, by), Vector2(r.end.x, by), Color(sk.edge, 0.08), 1.0)
					by += 5.0
				# a stencilled stamp in the corner
				draw_arc(Vector2(size.x - 40, size.y - 40), 28.0, 0.0, TAU, 32, Color(acc, 0.25), 3.0, true)
			"pinstripe":
				var sx := r.position.x + 10.0
				while sx < r.end.x:
					draw_line(Vector2(sx, r.position.y + 6), Vector2(sx, r.end.y - 6), Color(acc, 0.05), 1.0)
					sx += 12.0
			"pegboard":
				var hy := r.position.y + 14.0
				while hy < r.end.y - 6.0:
					var hx := r.position.x + 14.0
					while hx < r.end.x - 6.0:
						draw_circle(Vector2(hx, hy), 2.6, Color(sk.edge, 0.22))
						hx += 24.0
					hy += 24.0
			"shelf":
				# price-tag shelf edges every few rows, a green stripe down the left
				draw_rect(Rect2(r.position.x + 2, r.position.y + 2, 7, r.size.y - 4), Color(acc, 0.8))
				# a shelf-edge price strip along the top, with little tag notches
				draw_rect(Rect2(r.position.x + 9, r.position.y + 2, r.size.x - 11, 6), Color(acc, 0.22))
				var tx := r.position.x + 30.0
				while tx < r.end.x - 20.0:
					draw_rect(Rect2(tx, r.position.y + 8, 14, 5), Color(acc, 0.3))
					tx += 70.0
			"chart":
				# a ruled chart with a red margin line and a clip at the top
				var ry := 96.0
				while ry < size.y:
					draw_line(Vector2(0, ry), Vector2(size.x, ry), Color("#7fa7c0", 0.14), 1.0)
					ry += 28.0
				draw_line(Vector2(-8, r.position.y + 4), Vector2(-8, r.end.y - 4), Color(acc, 0.35), 1.5)
				var clip := Rect2(size.x * 0.5 - 46, r.position.y - 12, 92, 22)
				draw_rect(clip, Color("#9aa3a6"))
				draw_rect(clip, Color("#5a6366"), false, 2.0)
				draw_circle(clip.get_center() + Vector2(0, -4), 5.0, Color("#5a6366"))
			"grid":
				var gx2 := r.position.x
				var gi := 0
				while gx2 < r.end.x:
					draw_line(Vector2(gx2, r.position.y), Vector2(gx2, r.end.y), Color(acc, 0.16 if gi % 5 == 0 else 0.07), 1.0)
					gx2 += 16.0
					gi += 1
				var gy2 := r.position.y
				gi = 0
				while gy2 < r.end.y:
					draw_line(Vector2(r.position.x, gy2), Vector2(r.end.x, gy2), Color(acc, 0.16 if gi % 5 == 0 else 0.07), 1.0)
					gy2 += 16.0
					gi += 1
			"dyno":
				# a spec sheet: fine graph paper, a power curve and a gauge dial in the corner
				var dx := r.position.x
				var di := 0
				while dx < r.end.x:
					draw_line(Vector2(dx, r.position.y), Vector2(dx, r.end.y), Color(sk.edge, 0.10 if di % 4 == 0 else 0.04), 1.0)
					dx += 12.0
					di += 1
				var dy := r.position.y
				di = 0
				while dy < r.end.y:
					draw_line(Vector2(r.position.x, dy), Vector2(r.end.x, dy), Color(sk.edge, 0.10 if di % 4 == 0 else 0.04), 1.0)
					dy += 12.0
					di += 1
				var curve := PackedVector2Array()
				for i in 30:
					var u := float(i) / 29.0
					curve.append(Vector2(lerpf(r.position.x + 20, r.end.x - 20, u), r.end.y - 30.0 - sin(u * 2.6) * 70.0 * u))
				draw_polyline(curve, Color(acc, 0.22), 3.0, true)
				var gc := Vector2(r.end.x - 52, r.position.y + 52)
				draw_arc(gc, 30.0, PI * 0.8, PI * 2.2, 30, Color(sk.edge, 0.35), 3.0, true)
				for t2 in 7:
					var a2 := lerpf(PI * 0.8, PI * 2.2, float(t2) / 6.0)
					draw_line(gc + Vector2(cos(a2), sin(a2)) * 24.0, gc + Vector2(cos(a2), sin(a2)) * 30.0, Color(sk.edge, 0.4), 2.0)
				draw_line(gc, gc + Vector2(cos(PI * 1.9), sin(PI * 1.9)) * 24.0, Color(acc, 0.6), 3.0)
				draw_circle(gc, 4.0, Color(sk.edge, 0.5))
			"frame":
				# a double inset frame like a sale sign, with corner diamonds
				var fr := r.grow(-8.0)
				draw_rect(fr, Color(acc, 0.45), false, 2.0)
				draw_rect(fr.grow(-5.0), Color(acc, 0.2), false, 1.0)
				for c in [fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)]:
					draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]), acc)
			"pump":
				# a pump body: two dark side rails and a display window line
				# brushed steel: fine horizontal lines, and a row of rivets along the bottom
				var my := r.position.y + 4.0
				while my < r.end.y - 4.0:
					draw_line(Vector2(r.position.x + 4, my), Vector2(r.end.x - 4, my), Color(sk.edge, 0.045), 1.0)
					my += 3.0
				var rx := r.position.x + 14.0
				while rx < r.end.x - 10.0:
					draw_circle(Vector2(rx, r.end.y - 9.0), 2.2, Color(sk.edge, 0.35))
					rx += 40.0
			"chalk":
				# chalk dust smudges, a wooden frame line and a cup ring stain
				var rng := RandomNumberGenerator.new()
				rng.seed = 11
				for i2 in 26:
					var cpos := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
					draw_circle(cpos, rng.randf_range(10, 34), Color(1, 1, 1, 0.018))
				draw_arc(Vector2(size.x - 54, size.y - 70), 26.0, 0.3, TAU - 0.6, 40, Color(acc, 0.22), 3.0, true)
				draw_arc(Vector2(size.x - 52, size.y - 68), 23.0, 1.2, 4.6, 30, Color(acc, 0.14), 2.0, true)


## A divider under the header in the business's style.
class Rule extends Control:
	var col := Color.BLACK
	var style := ""

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var y := size.y * 0.5
		match style:
			"receipt":
				var x := 0.0
				while x < size.x:
					draw_line(Vector2(x, y), Vector2(minf(x + 4.0, size.x), y), Color(col, 0.6), 2.0)
					x += 8.0
			"chalk", "wood", "burlap":
				var pts := PackedVector2Array()
				for i in 25:
					pts.append(Vector2(size.x * float(i) / 24.0, y + sin(float(i) * 1.7) * 1.4))
				draw_polyline(pts, Color(col, 0.7), 2.0, true)
			_:
				draw_line(Vector2(0, y - 2), Vector2(size.x, y - 2), Color(col, 0.75), 2.0)
				draw_line(Vector2(0, y + 2), Vector2(size.x, y + 2), Color(col, 0.3), 1.0)


## The small emblem in front of the name, drawn in code.
class Emblem extends Control:
	var kind := ""
	var accent := Color.WHITE
	var ink := Color.BLACK
	var paper := Color.WHITE

	func _draw() -> void:
		var c := size * 0.5
		var w := 2.2
		draw_circle(c, 26.0, Color(accent, 0.16))
		draw_arc(c, 26.0, 0.0, TAU, 40, Color(accent, 0.7), 2.0, true)
		match kind:
			"seed":
				var pk := Rect2(c + Vector2(-11, -15), Vector2(22, 30))
				draw_rect(pk, paper)
				draw_rect(pk, ink, false, w)
				draw_rect(Rect2(pk.position + Vector2(0, 0), Vector2(22, 7)), accent)
				_leaf(c + Vector2(0, 6), 7.0)
			"crate":
				var cr := Rect2(c + Vector2(-15, -6), Vector2(30, 18))
				draw_rect(cr, Color("#c9925a"))
				draw_rect(cr, ink, false, w)
				draw_line(cr.position + Vector2(0, 9), cr.position + Vector2(30, 9), ink, 1.5)
				for i in 3:
					draw_circle(c + Vector2(-8 + i * 8, -10), 5.0, accent if i != 1 else Color("#d9962b"))
					draw_arc(c + Vector2(-8 + i * 8, -10), 5.0, 0, TAU, 14, ink, 1.4, true)
			"burger":
				draw_arc(c + Vector2(0, -2), 15.0, PI, TAU, 18, ink, w, true)
				draw_colored_polygon(_half(c + Vector2(0, -2), 15.0), Color("#d9a35a"))
				draw_rect(Rect2(c + Vector2(-16, 0), Vector2(32, 5)), Color("#6b3b26"))
				draw_rect(Rect2(c + Vector2(-15, 5), Vector2(30, 3)), Color("#5f8a3c"))
				draw_rect(Rect2(c + Vector2(-15, 8), Vector2(30, 6)), Color("#d9a35a"))
				draw_rect(Rect2(c + Vector2(-16, -2), Vector2(32, 16)), ink, false, 1.6)
			"hen":
				draw_circle(c + Vector2(-2, 4), 11.0, paper)
				draw_arc(c + Vector2(-2, 4), 11.0, 0, TAU, 24, ink, w, true)
				draw_circle(c + Vector2(8, -8), 6.0, paper)
				draw_arc(c + Vector2(8, -8), 6.0, 0, TAU, 16, ink, w, true)
				draw_colored_polygon(PackedVector2Array([c + Vector2(13, -9), c + Vector2(19, -7), c + Vector2(13, -5)]), Color("#d9962b"))
				draw_circle(c + Vector2(8, -15), 3.0, accent)
				draw_line(c + Vector2(-4, 15), c + Vector2(-4, 20), ink, 2.0)
				draw_line(c + Vector2(2, 15), c + Vector2(2, 20), ink, 2.0)
			"car":
				var body := PackedVector2Array([c + Vector2(-18, 6), c + Vector2(-18, -2), c + Vector2(-9, -3), c + Vector2(-4, -11), c + Vector2(8, -11), c + Vector2(13, -3), c + Vector2(18, -1), c + Vector2(18, 6)])
				draw_colored_polygon(body, accent.lightened(0.5))
				body.append(body[0])
				draw_polyline(body, ink, w, true)
				for x in [-10.0, 10.0]:
					draw_circle(c + Vector2(x, 7), 4.5, ink)
					draw_circle(c + Vector2(x, 7), 2.0, paper)
			"hammer":
				draw_line(c + Vector2(-10, 14), c + Vector2(6, -4), Color("#a8743f"), 5.0)
				draw_line(c + Vector2(-10, 14), c + Vector2(6, -4), ink, 1.0)
				var head := PackedVector2Array([c + Vector2(-2, -10), c + Vector2(10, -16), c + Vector2(16, -4), c + Vector2(4, 2)])
				draw_colored_polygon(head, Color("#8c9399"))
				head.append(head[0])
				draw_polyline(head, ink, w, true)
			"basket":
				var bk := PackedVector2Array([c + Vector2(-16, -2), c + Vector2(16, -2), c + Vector2(12, 14), c + Vector2(-12, 14)])
				draw_colored_polygon(bk, accent.lightened(0.45))
				bk.append(bk[0])
				draw_polyline(bk, ink, w, true)
				draw_arc(c + Vector2(0, -2), 12.0, PI, TAU, 16, ink, w, true)
				for x in [-6.0, 0.0, 6.0]:
					draw_line(c + Vector2(x, 1), c + Vector2(x * 0.8, 12), Color(ink, 0.6), 1.2)
				draw_circle(c + Vector2(-5, -6), 4.0, Color("#c4513a"))
			"cross":
				draw_rect(Rect2(c + Vector2(-5, -15), Vector2(10, 30)), accent)
				draw_rect(Rect2(c + Vector2(-15, -5), Vector2(30, 10)), accent)
				draw_rect(Rect2(c + Vector2(-5, -15), Vector2(10, 30)), Color(ink, 0.6), false, 1.4)
			"wrench":
				draw_line(c + Vector2(-12, 12), c + Vector2(6, -6), Color("#8c9399"), 6.0)
				draw_line(c + Vector2(-12, 12), c + Vector2(6, -6), ink, 1.0)
				draw_arc(c + Vector2(9, -9), 7.0, -2.4, 2.2, 16, ink, 4.0, true)
				draw_circle(c + Vector2(-13, 13), 3.0, accent)
			"house":
				var hs := PackedVector2Array([c + Vector2(-14, 14), c + Vector2(-14, -2), c + Vector2(0, -15), c + Vector2(14, -2), c + Vector2(14, 14)])
				draw_colored_polygon(hs, paper)
				hs.append(hs[0])
				draw_polyline(hs, ink, w, true)
				draw_rect(Rect2(c + Vector2(-4, 3), Vector2(8, 11)), accent)
				draw_line(c + Vector2(-18, 0), c + Vector2(0, -17), accent, 3.0)
				draw_line(c + Vector2(0, -17), c + Vector2(18, 0), accent, 3.0)
			"pump":
				var pb := Rect2(c + Vector2(-11, -15), Vector2(18, 30))
				draw_rect(pb, accent.lightened(0.3))
				draw_rect(pb, ink, false, w)
				draw_rect(Rect2(pb.position + Vector2(3, 4), Vector2(12, 8)), Color("#24333c"))
				draw_line(c + Vector2(7, -6), c + Vector2(14, -2), ink, 2.0)
				draw_line(c + Vector2(14, -2), c + Vector2(14, 10), ink, 2.0)
			"cup":
				var cu := PackedVector2Array([c + Vector2(-12, -6), c + Vector2(10, -6), c + Vector2(8, 13), c + Vector2(-10, 13)])
				draw_colored_polygon(cu, Color(ink, 0.15))
				cu.append(cu[0])
				draw_polyline(cu, ink, w, true)
				draw_arc(c + Vector2(12, 3), 5.0, -PI * 0.5, PI * 0.5, 10, ink, w, true)
				for x in [-5.0, 2.0]:
					var st := PackedVector2Array()
					for i in 6:
						st.append(c + Vector2(x + sin(float(i) * 1.4) * 2.0, -10.0 - float(i) * 2.2))
					draw_polyline(st, Color(accent, 0.9), 1.6, true)

	func _leaf(at: Vector2, r: float) -> void:
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.6, 0), at + Vector2(0, r), at + Vector2(-r * 0.6, 0)]), Color("#5f8a3c"))

	func _half(at: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 13:
			var a := PI + PI * float(i) / 12.0
			pts.append(at + Vector2(cos(a), sin(a)) * r)
		return pts
