class_name MapScreen
extends Control
## Ranch-journal world map (M): a top-down picture of the valley with places, players and
## mission targets. Drawn inside a paper card (GameUI.open_map); labels never leave the map
## and never print on top of each other.

const EXTENT := 400.0
const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const KIND_COL := {
	"home": Color("#c4513a"), "xmas": Color("#3e7a55"), "shop": Color("#7a5236"),
	"fun": Color("#4f7aa0"), "town": Color("#3b2a20"), "street": Color("#6b5847"), "poi": Color("#5e4a3a"),
}
const ME_COL := Color("#d9962b")
const FRIEND_COL := Color("#3e7a55")

const POIS := [
	["Big Head Ranch", Vector2(-215, 0), "home"],
	["Old Town", Vector2(170, -30), "town"],
	["Newer City", Vector2(300, -10), "town"],
	["Gingerbread Lane", Vector2(175, -52), "street"],
	["Maple Lane", Vector2(15, -72), "street"],
	["Candy Cane Court", Vector2(75, 60), "street"],
	["Pinewood Heights", Vector2(20, -210), "town"],
	["Riverside", Vector2(40, 222), "town"],
	["Town Square & Tree", Vector2(176, 46), "xmas"],
	["Christmas Market", Vector2(176, 62), "xmas"],
	["North Pole Lodge (Santa)", Vector2(-150, -296), "xmas"],
	["Sled Hill", Vector2(-268, 268), "fun"],
	["Frosty Pond", Vector2(30, 62), "fun"],
	["Snowy Sprint start", Vector2(40, 128), "fun"],
	["Old Town Station", Vector2(250, -112), "poi"],
	["Horse Auction", Vector2(150, -134), "poi"],
	["Snowberry Farm", Vector2(-55, 50), "poi"],
	["Timberline Lumber Mill", Vector2(300, 234), "poi"],
	["Frostfire Campground", Vector2(205, -298), "poi"],
	["Old Town Chapel", Vector2(-95, -30), "poi"],
	["Sleighway Motors", Vector2(232, 40), "shop"],
	["Snowcap Gas", Vector2(40, -22), "shop"],
	["Snowcap Gas (East)", Vector2(283, 72), "shop"],
	["FreshMart", Vector2(305, -70), "shop"],
	["Doc Hazel's Clinic", Vector2(285, -100), "shop"],
	["Wrench & Wreath Auto Parts", Vector2(305, 70), "shop"],
]

var font: Font
var zoom := 1.0              # opens on the whole valley; the wheel zooms in around you
var tag_box: StyleBoxFlat    # small paper tag behind a place name
var tag_box_big: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if ResourceLoader.exists("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"):
		font = load("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf")
	else:
		font = ThemeDB.fallback_font
	tag_box = _tag(1, 0.45)
	tag_box_big = _tag(2, 1.0)


func _tag(border: int, ink: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.95)
	sb.border_color = Color(INK, ink)
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(6)
	return sb


func _process(_delta: float) -> void:
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = minf(zoom * 1.25, 5.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = maxf(zoom / 1.25, 1.0)
	elif event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).keycode
		if k in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			zoom = minf(zoom * 1.25, 5.0)
		elif k in [KEY_MINUS, KEY_KP_SUBTRACT]:
			zoom = maxf(zoom / 1.25, 1.0)


func _half() -> float:
	return EXTENT / zoom


func _center() -> Vector2:
	var p := get_tree().get_first_node_in_group("local_player") as Node3D
	var c := Vector2.ZERO
	if p:
		c = _valley_pos(p.global_position)
	var lim := EXTENT - _half()
	return Vector2(clampf(c.x, -lim, lim), clampf(c.y, -lim, lim))


## Where someone is on the valley map. The store rooms are built far outside the valley, so a
## player inside a store is shown at that store's front door.
func _valley_pos(p: Vector3) -> Vector2:
	var shop := StoreInteriors.room_of(p)
	if shop != "":
		p = StoreInteriors.outside(shop)
	elif CozyExt.ON and CozyWorld.inside(p):   # --- cozy seat --- inside a building: at its door
		p = CozyWorld.outside_of(p)
	return Vector2(p.x, p.z)


func _to_map(p: Vector2) -> Vector2:
	var s := minf(size.x, size.y)
	var off := (size - Vector2(s, s)) * 0.5
	var h := _half()
	return off + (p - _center() + Vector2(h, h)) / (h * 2.0) * s


func _scale() -> float:
	return minf(size.x, size.y) / (_half() * 2.0)


func _inside(mp: Vector2) -> bool:
	var s := minf(size.x, size.y)
	var off := (size - Vector2(s, s)) * 0.5
	return Rect2(off, Vector2(s, s)).grow(-6.0).has_point(mp)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var off := (size - Vector2(s, s)) * 0.5
	draw_rect(Rect2(off, Vector2(s, s)), PAPER)
	var k := _scale()
	var w0 := get_tree().get_first_node_in_group("world")
	var tex: Texture2D = w0.map_texture if w0 else null
	if tex:
		# a real top-down picture of the valley, rendered when the world loaded
		var ppm := float(tex.get_width()) / (EXTENT * 2.0)
		var h := _half()
		var src := Rect2((_center() - Vector2(h, h) + Vector2(EXTENT, EXTENT)) * ppm, Vector2(h, h) * 2.0 * ppm)
		draw_texture_rect_region(tex, Rect2(off, Vector2(s, s)), src)
		draw_rect(Rect2(off, Vector2(s, s)), Color(1, 1, 1, 0.08))
	else:
		_draw_schematic(off, s, k)
	if LandExt.ON:   # --- land seat --- cleared land joins the ranch on the map; wild land shows dashed
		LandExt.draw_map(self, _to_map, k)
	if HuntExt.ON:   # --- hunt seat --- hunting grounds and wild areas shaded with their sign; carcasses marked
		HuntExt.draw_map(self, _to_map, k)
	_draw_overlay(off, s, k)


func _draw_schematic(off: Vector2, s: float, k: float) -> void:
	var y := 0.0
	while y < s:
		draw_line(off + Vector2(0, y), off + Vector2(s, y), Color("#dbe4f3"), 1.0)
		y += 26.0
	_area(MapBuilder.RANCH, Color(0.85, 0.72, 0.55, 0.45))
	_area(MapBuilder.TOWN, Color(0.95, 0.75, 0.75, 0.35))
	for r in MapBuilder.EXTRA_FLAT:
		_area(r, Color(0.75, 0.82, 0.95, 0.30))
	draw_circle(_to_map(MapBuilder.POND_C), MapBuilder.POND_R * k, Color("#a9d6f0"))
	draw_circle(_to_map(MapBuilder.SLED_HILL), 40.0 * k, Color(0.9, 0.93, 1.0, 0.8))
	# roads
	var loop := PackedVector2Array()
	for i in 97:
		loop.append(_to_map(MapBuilder.loop_point(float(i) / 96.0 * TAU)))
	draw_polyline(loop, Color("#5d6470"), maxf(2.0, 10.0 * k), true)
	draw_line(_to_map(Vector2(MapBuilder.MAIN_FROM, 0)), _to_map(Vector2(MapBuilder.MAIN_TO, 0)), Color("#5d6470"), maxf(2.0, 10.0 * k), true)
	for sr in MapBuilder.side_roads():
		var pts: Array = sr[0]
		var col := Color("#8a7a66") if sr[2] == "dirt" else Color("#5d6470")
		draw_line(_to_map(pts[0]), _to_map(pts[1]), col, maxf(1.5, float(sr[1]) * k), true)
	for ln: Array in Poi.map_lines():
		var mp := PackedVector2Array()
		for q: Vector2 in ln[0]:
			mp.append(_to_map(q))
		if ln[3]:
			mp.append(mp[0])
		draw_polyline(mp, ln[2], maxf(1.5, float(ln[1]) * k), true)


func _draw_overlay(off: Vector2, s: float, _k: float) -> void:
	var frame := Rect2(off, Vector2(s, s)).grow(-6.0)
	# 1) every marker on the picture: place dots, job targets, players. Names never cover a marker.
	var placed: Array[Rect2] = []
	var names: Array = []  # [point, text, font size, colour, must show, gap] in order of importance
	for n in get_tree().get_nodes_in_group("players"):
		var pl := n as Player
		if pl == null:
			continue
		var mp2 := _to_map(_valley_pos(pl.global_position))
		if not _inside(mp2):
			continue
		var me := pl.is_local
		var fwd := -pl.global_transform.basis.z
		var ang := atan2(fwd.z, fwd.x)
		var tri := PackedVector2Array([mp2 + Vector2(cos(ang), sin(ang)) * 14.0, mp2 + Vector2(cos(ang + 2.4), sin(ang + 2.4)) * 9.0, mp2 + Vector2(cos(ang - 2.4), sin(ang - 2.4)) * 9.0])
		draw_colored_polygon(tri, ME_COL if me else FRIEND_COL)
		tri.append(tri[0])
		draw_polyline(tri, INK, 2.0, true)
		placed.append(Rect2(mp2 - Vector2(11, 11), Vector2(22, 22)))
		names.append([mp2, "You" if me else pl.display_name, 17, INK, true, 17.0])
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("mission_targets"):
		for t in w.mission_targets():
			var tp: Vector3 = t[1]
			var mp := _to_map(Vector2(tp.x, tp.z))
			if not _inside(mp):
				continue
			draw_circle(mp, 9.0, Color("#f2b33d"))
			draw_arc(mp, 12.0, 0.0, TAU, 24, INK, 2.0)
			placed.append(Rect2(mp - Vector2(12, 12), Vector2(24, 24)))
	var order := ["home", "town", "xmas", "fun", "shop", "street", "poi"]
	var pois: Array = []
	for kind_now: String in order:
		for poi in POIS + MapDense.pois + Poi.MAP_LABELS + Ext.places():
			if String(poi[2]) == kind_now:
				pois.append(poi)
	var dots: Array[Vector3] = []  # x, y, radius of every place dot drawn so far
	for poi in pois:
		var p := _to_map(poi[1])
		if not _inside(p):
			continue
		var kind := String(poi[2])
		var c: Color = KIND_COL.get(kind, INK)
		var big := kind in ["home", "town"]
		var r := 7.0 if kind in ["home", "town", "xmas"] else 5.0
		var crowded := false
		for d in dots:
			if Vector2(d.x, d.y).distance_to(p) < d.z + r:
				crowded = true
				break
		if crowded:
			continue
		dots.append(Vector3(p.x, p.y, r))
		draw_circle(p, r + 1.5, PAPER)
		draw_circle(p, r, c)
		draw_circle(p, r * 0.42, PAPER)
		placed.append(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0))
		names.append([p, String(poi[0]), 19 if big else 15, c if kind == "home" else INK, big, r + 6.0])
	# 2) the names, each on a small paper tag so it reads on snow, trees, roads and ice alike
	for it in names:
		_label_at(it[0], it[1], it[2], it[3], frame, placed, it[4], it[5])
	draw_rect(Rect2(off, Vector2(s, s)), INK, false, 3.0)


## Writes a name on a paper tag next to its marker: to the right, else left, above or below,
## whichever fits inside the map without covering another name or marker. Minor names are
## left out when nothing fits (zoom in to read them).
func _label_at(p: Vector2, text: String, fs: int, col: Color, frame: Rect2, placed: Array[Rect2], must: bool, gap: float) -> void:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := Vector2(7, 1)
	var box := sz + pad * 2.0
	var up := -gap - box.y
	var tries := [
		Vector2(gap, -box.y * 0.5), Vector2(-gap - box.x, -box.y * 0.5), Vector2(-box.x * 0.5, up), Vector2(-box.x * 0.5, gap),
		Vector2(gap * 0.6, up), Vector2(gap * 0.6, gap), Vector2(-gap * 0.6 - box.x, up), Vector2(-gap * 0.6 - box.x, gap),
	]
	if must:
		tries.append_array([Vector2(-box.x * 0.5, up - box.y - 4.0), Vector2(-box.x * 0.5, gap + box.y + 4.0)])
	var pick := Vector2.INF
	for t in tries:
		var rect := Rect2(p + t, box)
		if not frame.encloses(rect):
			continue
		var clash := false
		for q in placed:
			if q.intersects(rect.grow(2.0)):
				clash = true
				break
		if not clash:
			pick = rect.position
			break
	if pick == Vector2.INF:
		if not must:
			return
		pick = p + Vector2(gap, -box.y * 0.5)
		pick.x = clampf(pick.x, frame.position.x, frame.end.x - box.x)
		pick.y = clampf(pick.y, frame.position.y, frame.end.y - box.y)
	var tag := Rect2(pick, box)
	placed.append(tag)
	draw_style_box(tag_box_big if must else tag_box, tag)
	draw_string(font, pick + pad + Vector2(0, font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _area(r: Rect2, c: Color) -> void:
	var a := _to_map(r.position)
	var b := _to_map(r.end)
	draw_rect(Rect2(a, b - a), c)
