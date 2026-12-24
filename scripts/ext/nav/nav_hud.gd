class_name NavHud
extends CanvasLayer
## Minimap (top-right paper disc, 184 px, docs/full/ART_UI_PLAN.md 6.11) with a gold route line, the tracked
## thing's pill under it and the task picker (key J). Local only: every player guides themselves, nothing is synced.
## --- ui1 seat --- moved to the top right; roads, places and the route come from MapData (today's map and the new
## map); places of the map screen's chosen chips; friends in their colours; the target pinned to the rim.
## Two layers: the roads and places are drawn again only when you have moved a quarter of the view or
## zoomed out/in a tenth (a few times a minute on foot); the route and your friends 15 times a second.
## Turning and moving in between only moves (and zooms) the picture.

const R := 92.0                 ## disc radius in HUD units (laid out for 1600 x 900, scaled with UiKit.k())
const W := 300.0                ## holder width (the tracked-task pill is wider than the disc)
const MapData := preload("res://scripts/ext/playui/map_data.gd")   # --- ui1 seat ---
const MapPins := preload("res://scripts/ext/playui/map_pins.gd")
const MapViewS := preload("res://scripts/ext/playui/map_view.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")
const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const PAPER2 := Color("#e9dabf")
const GOLD := Color("#d9962b")
const PINE := Color("#3e7a55")
const DIM := Color("#8a7360")
const ROAD := Color("#8c7d6b")
const DIRT := Color("#c4b193")
const KEY := "nav_tasks"
const RANGE_WALK := 95.0
const RANGE_FAST := 170.0
const ARRIVE := 7.0


class Painter extends Control:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


## The local player came within a few steps of the goal (the guidance has just stopped).
signal arrived(id: String, title: String, pos: Vector2)

# what the map costs (read by the hitch tour, tools/hitch_tour.gd): microseconds and counts
static var cost_draw_us := 0
static var cost_draw_n := 0
static var cost_route_us := 0
static var cost_route_n := 0

var dest := Vector2.INF
var dest_id := ""
var dest_title := ""
var route := PackedVector2Array()
var north_up := false
var story_auto := true           ## --- ui1 seat --- follow the story's step when nothing else is tracked (H: again)
var pos := Vector2.ZERO          ## where the local player is on the map (the shop door while inside a shop)
var indoors := false

var _holder: Control
var _disc: Painter
var _map: Painter
var _dyn: Painter                ## route + friends, on top of the roads, moved and scaled with them
var _map_xf: Node2D              ## carries both layers
var _arrow: Painter
var _pin: Painter
var _north: Painter
var _line: Label
var _pill: PanelContainer
var _picker_layer: CanvasLayer
var _picker: Control
var _font: Font
var _font_hand: Font
var _c0 := Vector2.ZERO
var _pos := Vector2.ZERO
var _last_pos := Vector2.INF
var _speed := 0.0
var _range := RANGE_WALK
var _draw_range := RANGE_WALK
var _fwd := Vector2(0, -1)
var _lift := 0.0
var _t_draw := 0.0
var _t_route := 0.0
var _t_line := 0.0
var _places: Array = []
var _marks: Painter               ## --- ui1 seat --- place discs and friends, upright, in screen pixels
var _dist_l: Label
var _k := 1.0
var _live_at := Vector2.INF
var _live_theta := 0.0
var _live_n := -1


func _ready() -> void:
	layer = 9
	name = "NavHud"
	_font = _load_font("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf")
	_font_hand = _load_font("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
	if not InputMap.has_action(KEY):
		InputMap.add_action(KEY)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_J
		InputMap.action_add_event(KEY, ev)
	_places = MapScreen.POIS + MapDense.pois + Ext.places()
	MapViewS.chips = Settings.map_chips.duplicate()   # --- ui1 seat --- the minimap shows the map screen's chips
	_build()
	# the road graph is built the first time a route is asked for (about 30 ms): do it at the end of the
	# frame the world is built in, behind the loading page, instead of in the middle of play
	NavGraph.ensure.call_deferred()
	MapData.reset()   # --- ui1 seat --- the map screen's places and roads: built behind the loading page too
	(func() -> void: MapData.ensure()).call_deferred()


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return ThemeDB.fallback_font


func _c() -> Vector2:
	return Vector2(W - R - 4.0, R + 4.0)


func _build() -> void:
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_holder.visible = false
	add_child(_holder)
	_place_holder()
	var shadow := Painter.new()
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.fn = func(c: Control) -> void:
		c.draw_circle(_c() + Vector2(0, 3), R + 4.0, Color(0.1, 0.07, 0.05, 0.22))
	_holder.add_child(shadow)
	_disc = Painter.new()
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_disc.fn = func(c: Control) -> void:
		c.draw_circle(_c(), R, PAPER)
	_holder.add_child(_disc)
	_map = Painter.new()
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.fn = func(c: Control) -> void:
		var t_d := Time.get_ticks_usec()
		_draw_map(c)
		cost_draw_us += Time.get_ticks_usec() - t_d
		cost_draw_n += 1
	# the two map layers sit on a plain 2D node that is moved, turned and zoomed every picture: turning or
	# zooming a Control itself makes it draw everything again (the roads were redrawn every picture)
	_map_xf = Node2D.new()
	_disc.add_child(_map_xf)
	_map_xf.add_child(_map)
	_dyn = Painter.new()
	_dyn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dyn.fn = _draw_live
	_map_xf.add_child(_dyn)
	_marks = Painter.new()   # --- ui1 seat --- places and friends upright, in screen pixels
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.fn = _draw_marks
	_disc.add_child(_marks)
	var ring := Painter.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.fn = func(c: Control) -> void:
		c.draw_arc(_c(), R + 2.0, 0.0, TAU, 72, PAPER, 2.5, true)
		c.draw_arc(_c(), R, 0.0, TAU, 72, INK, 2.0, true)
	_holder.add_child(ring)
	_pin = Painter.new()
	_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin.visible = false
	_pin.fn = func(c: Control) -> void:
		c.draw_circle(Vector2(0, 1.5), 10.0, Color(INK, 0.25))
		c.draw_circle(Vector2.ZERO, 11.0, INK)
		c.draw_circle(Vector2.ZERO, 9.0, GOLD)
	_holder.add_child(_pin)
	_arrow = Painter.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.position = _c()
	_arrow.fn = func(c: Control) -> void:
		var tri := PackedVector2Array([Vector2(0, -12), Vector2(8, 9), Vector2(0, 4.5), Vector2(-8, 9)])
		c.draw_colored_polygon(tri, PAPER)
		tri.append(tri[0])
		c.draw_polyline(tri, INK, 2.5, true)
	_holder.add_child(_arrow)
	_north = Painter.new()
	_north.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_north.fn = func(c: Control) -> void:
		c.draw_circle(Vector2.ZERO, 9.0, PAPER)
		c.draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 24, INK, 1.5, true)
		var sz := _font_hand.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		c.draw_string(_font_hand, Vector2(-sz.x * 0.5, 5.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	_holder.add_child(_north)
	# the ONE line under the minimap
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.96)
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(1)
	sb.border_color = Color("#cdbb98")
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", sb)
	pill.position = Vector2(0, R * 2.0 + 16.0)
	_holder.add_child(pill)
	_pill = pill
	var ph := HBoxContainer.new()   # --- ui1 seat --- "1.4 km" bold ink, then the name in ink 2
	ph.add_theme_constant_override("separation", 8)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(ph)
	_dist_l = Label.new()
	_dist_l.add_theme_font_override("font", _font)
	_dist_l.add_theme_font_size_override("font_size", 16)
	_dist_l.add_theme_color_override("font_color", INK)
	_dist_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(_dist_l)
	_line = Label.new()
	_line.add_theme_font_override("font", _load_font("res://assets/fonts/nunito/Nunito-Medium-Static.ttf"))
	_line.add_theme_font_size_override("font_size", 14)
	_line.add_theme_color_override("font_color", DIM)
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(_line)
	_picker_layer = CanvasLayer.new()
	_picker_layer.layer = 11
	add_child(_picker_layer)


func _place_holder() -> void:
	# --- ui1 seat --- top right, 24 px from both edges (spec 6.11), scaled with the window like the kit
	_k = UiKit.k()
	var h := R * 2.0 + 16.0 + 32.0
	_holder.scale = Vector2(_k, _k)
	_holder.offset_left = -W * _k - 22.0 * _k
	_holder.offset_right = _holder.offset_left + W
	_holder.offset_top = 22.0 * _k
	_holder.offset_bottom = _holder.offset_top + h


# ---------------------------------------------------------------------------------- guidance
func track(id: String, title: String, pos: Vector2) -> void:
	dest = pos
	_live_n = -1
	dest_id = id
	dest_title = title
	_t_route = 0.0
	_t_line = 0.0
	_t_draw = 0.0


func stop() -> void:
	dest = Vector2.INF
	_live_n = -1
	dest_id = ""
	dest_title = ""
	route = PackedVector2Array()
	_t_line = 0.0
	_t_draw = 0.0


func tracking() -> bool:
	return dest != Vector2.INF


static func dist_text(m: float) -> String:
	if m < 995.0:
		return "%d m" % (int(round(m / 10.0)) * 10)
	return "%.1f km" % (m / 1000.0)


func _world() -> Node:
	return get_tree().get_first_node_in_group("world")


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	var ui := get_tree().get_first_node_in_group("game_ui")
	var show := p != null and Game.active
	if show and ui:
		show = bool(ui.hud.visible) and String(ui.open_panel) == ""
	if Settings.cl_shot != "" and not Settings.cl_shot.begins_with("ext_nav") and not Settings.cl_shot.begins_with("ext_story") and not Settings.cl_shot.begins_with("ext_art_review"):   # --- art seat --- the review shows it too   # --- story seat --- its tour shows the route
		show = false
	if show != _holder.visible:
		_live_n = -1   # --- ui1 seat --- shown again (the map screen closed): draw the live layers fresh
	_holder.visible = show
	if p == null:
		return
	var body: Node3D = p.seat_vehicle if p.seat_vehicle is Node3D else p
	var gp := body.global_position
	var room := StoreInteriors.room_of(gp)
	indoors = room != ""
	if indoors:
		gp = StoreInteriors.outside(room)  # the shop rooms are far outside the map
	elif CozyExt.ON and CozyWorld.inside(gp):   # --- cozy seat --- every building's room is far outside the map too
		indoors = true
		gp = CozyWorld.outside_of(gp)
	_pos = Vector2(gp.x, gp.z)
	pos = _pos
	if _last_pos == Vector2.INF:
		_last_pos = _pos
	if _pos.distance_to(_last_pos) > 8.0:
		_last_pos = _pos  # a jump (respawn, bed, getting out of a car) is not speed
	if delta > 0.0:
		_speed = lerpf(_speed, _pos.distance_to(_last_pos) / delta, minf(1.0, delta * 3.0))
	_last_pos = _pos
	# the route: about once a second (and at once after picking a task)
	_t_route -= delta
	if not tracking() and story_auto and _t_route <= 0.0 and StoryExt.ON:   # --- ui1 seat --- follow the story
		_t_route = 1.0
		for sp: Dictionary in StoryExt.pins():
			if String(sp.get("kind", "story")) == "story" and sp.get("pos") is Vector2:
				track("story_" + String(sp.get("id", "")), String(sp.get("title", "Story")), sp.pos)
				break
	if tracking() and _t_route <= 0.0:
		_t_route = 1.0
		var t := NavTasks.find(_world(), dest_id) if dest_id != "" and not (dest_id.begins_with("pin") or dest_id.begins_with("map_") or dest_id.begins_with("story") or dest_id.begins_with("chore_") or dest_id.begins_with("friend_")) else {}
		if not t.is_empty():
			dest = t.pos
		_follow_moving()   # --- ui1 seat --- a friend or a story step that moves
		var t_r := Time.get_ticks_usec()
		route = MapData.route(_pos, dest)   # --- ui1 seat --- today's roads or the new map's (MapPlan)
		cost_route_us += Time.get_ticks_usec() - t_r
		cost_route_n += 1
		if _pos.distance_to(dest) < ARRIVE:
			var was := [dest_id, dest_title, dest]
			stop()
			if not String(was[0]).begins_with("tut") and not String(was[0]).begins_with("story"):   # --- story seat ---
				Events.toast.emit("You are here: %s" % was[1])
			arrived.emit(was[0], was[1], was[2])
	if not show:
		return
	# picture: turning and moving only moves the drawn map; the roads are redrawn 15 times a second
	var cam := get_viewport().get_camera_3d()
	var nup := north_up or Settings.minimap_north_up   # --- ui1 seat --- the setting "Minimap north up"
	if cam and not nup:
		var f3 := -cam.global_transform.basis.z
		var f := Vector2(f3.x, f3.z)
		if f.length() > 0.2:
			_fwd = f.normalized()
	elif nup:
		_fwd = Vector2(0, -1)
	var theta := -PI * 0.5 - _fwd.angle()
	_range = lerpf(_range, lerpf(RANGE_WALK, RANGE_FAST, clampf((_speed - 8.0) / 18.0, 0.0, 1.0)), minf(1.0, delta * 1.2))
	_t_draw -= delta
	if _t_draw <= 0.0:
		_t_draw = 1.0 / 15.0
		# the roads are drawn out to 1.6 x the view around _c0: plenty while we are within a quarter view
		# of it and zoomed within a tenth
		if _c0.distance_to(_pos) > _draw_range * 0.25 or absf(_range / _draw_range - 1.0) > 0.1 or _c0 == Vector2.ZERO:
			_c0 = _pos
			_draw_range = _range
			_map.queue_redraw()
		# --- ui1 seat --- the live layers only when something changed (you moved or turned, friends, the route)
		var friends := get_tree().get_nodes_in_group("players").size() > 1
		if friends or _pos.distance_to(_live_at) > 0.2 or absf(theta - _live_theta) > 0.004 or route.size() != _live_n:
			_live_at = _pos
			_live_theta = theta
			_live_n = route.size()
			_dyn.queue_redraw()
			_marks.queue_redraw()
	var k := R / _range
	_map_xf.scale = Vector2(k, k)
	_map_xf.rotation = theta
	_map_xf.position = _c() + ((_c0 - _pos) * k).rotated(theta)
	var b3 := -body.global_transform.basis.z
	_arrow.rotation = Vector2(b3.x, b3.z).angle() + theta + PI * 0.5
	_north.position = _c() + Vector2(0, -(R - 1.0)).rotated(theta)
	_pin.visible = tracking()
	if tracking():
		var d := ((dest - _pos) * k).rotated(theta)
		if d.length() > R - 9.0:
			d = d.normalized() * (R - 9.0)
		_pin.position = _c() + d
	# slide up out of the way of the speedometer card while driving
	var lift_to := 0.0   # --- ui1 seat --- the minimap sits top right now: nothing to step aside for
	if absf(_lift - lift_to) > 0.5:
		_lift = lerpf(_lift, lift_to, minf(1.0, delta * 6.0))
		_place_holder()
	_t_line -= delta
	if _t_line <= 0.0:
		_t_line = 0.25
		if tracking():
			_dist_l.text = dist_text(NavGraph.length(NavGraph.ahead(route, _pos)))
			_dist_l.visible = true
			_line.text = dest_title
		else:
			_dist_l.visible = false
			_line.text = ("J  journal" if StoryExt.ON else "J  choose a task") + "   ·   M  map"   # --- story seat ---
		# the pill is as wide as its words: centred under the disc, growing to the left when it is long
		var w := _pill.get_combined_minimum_size().x
		_pill.size = Vector2(w, 30)
		_pill.position.x = minf(_c().x - w * 0.5, W - w)


## Drawn in map metres around _c0 (the node is scaled and turned every frame).
## --- ui1 seat --- the same areas, water and ranked roads as the map screen (MapData: today's map or the new one).
func _draw_map(c: Control) -> void:
	var px := _draw_range / R
	var o := _c0
	var far := _draw_range * 1.6
	var view := Rect2(o - Vector2(far, far), Vector2(far, far) * 2.0)
	c.draw_rect(Rect2(-far, -far, far * 2.0, far * 2.0), Color("#e7ead9"))
	for a: Dictionary in MapData.areas():
		var poly: PackedVector2Array = a.poly
		if poly.size() < 3 or String(a.kind) != "ranch":
			continue
		var sh := poly.duplicate()
		for i in sh.size():
			sh[i] -= o
		c.draw_colored_polygon(sh, Color(0.72, 0.58, 0.38, 0.20))
	if LandExt.ON and not MapData.new_map():   # --- land seat --- land cleared round the ranch is ranch land too
		for lr: Rect2 in LandExt.claimed_rects():
			c.draw_rect(Rect2(lr.position - o, lr.size), Color(0.72, 0.58, 0.38, 0.20))
	if not MapData.new_map():
		c.draw_circle(MapBuilder.POND_C - o, MapBuilder.POND_R, Color("#b5cfdc"))
	for wa: Dictionary in MapData.water():
		if wa.has("poly"):
			var wp: PackedVector2Array = (wa.poly as PackedVector2Array).duplicate()
			for i in wp.size():
				wp[i] -= o
			c.draw_colored_polygon(wp, Color("#b5cfdc"))
		else:
			var wl: PackedVector2Array = (wa.line as PackedVector2Array).duplicate()
			for i in wl.size():
				wl[i] -= o
			c.draw_polyline(wl, Color("#b5cfdc"), maxf(float(wa.w), 2.0 * px), true)
	var widths := [4.0, 3.0, 2.2, 1.6]
	var cols := [ROAD, ROAD, ROAD, DIRT]
	for rk in [3, 2, 1, 0]:
		for r: Dictionary in MapData.roads():
			if int(r.rank) != rk:
				continue
			var pts: PackedVector2Array = r.pts
			var near := false
			for i in range(0, pts.size(), maxi(1, pts.size() / 8)):
				if view.has_point(pts[i]):
					near = true
					break
			if not near and not view.has_point(pts[pts.size() - 1]):
				continue
			var sp := pts.duplicate()
			for i in sp.size():
				sp[i] -= o
			c.draw_polyline(sp, cols[rk], maxf(float(widths[rk]) * px, 1.0 * px), true)


## The live layer: the route still ahead of you (same map metres around _c0 as the roads).
func _draw_live(c: Control) -> void:
	var px := _range / R
	var o := _c0
	if route.size() >= 2 and MapPins.line_on:
		var ah := NavGraph.ahead(route, _pos)
		if ah.size() >= 2 and ah[0].distance_to(_pos) > 0.5:
			ah.insert(0, _pos)
		if ah.size() >= 2:
			for i in ah.size():
				ah[i] -= o
			c.draw_polyline(ah, INK, 5.0 * px, true)
			c.draw_polyline(ah, GOLD, 3.0 * px, true)


## --- ui1 seat --- upright marks in screen pixels: places of the chips that are on (r 7, glyph 10), your pins,
## friends (dots r 4 in their colours). Redrawn with the live layer (15 times a second at most).
func _draw_marks(c: Control) -> void:
	var k := R / _range
	var theta := -PI * 0.5 - _fwd.angle()
	var rr := R - 8.0
	var chips: Array = MapViewS.chips
	var all := chips.has("all")
	for pl: Dictionary in MapData.places():
		if int(pl.tier) > 1 or not (all or chips.has(String(pl.chip))):
			continue
		var d: Vector2 = ((pl.pos as Vector2) - _pos) * k
		if d.length() > rr:
			continue
		var at := (_c() + d.rotated(theta)).round()
		c.draw_circle(at, 7.0, UiKit.CREAM)
		c.draw_arc(at, 7.0, 0.0, TAU, 20, INK, 1.5, true)
		UiGlyph.draw(c, String(pl.glyph), Rect2(at - Vector2(5, 5), Vector2(10, 10)), INK, 2.4)
	if all or chips.has("pins"):
		var mc := MapData.player_col(Net.my_id())
		for pn: Dictionary in MapPins.mine():
			var d2: Vector2 = ((pn.pos as Vector2) - _pos) * k
			if d2.length() > rr:
				continue
			var at2 := (_c() + d2.rotated(theta)).round()
			c.draw_circle(at2, 5.5, INK)
			c.draw_circle(at2, 4.0, mc)
	if all or chips.has("friends"):
		for n in get_tree().get_nodes_in_group("players"):
			var pl2 := n as Player
			if pl2 == null or pl2.is_local:
				continue
			var fp := Vector2(pl2.global_position.x, pl2.global_position.z)
			var d3 := (fp - _pos) * k
			if d3.length() > rr:
				continue
			var at3 := (_c() + d3.rotated(theta)).round()
			c.draw_circle(at3, 5.5, PAPER)
			c.draw_circle(at3, 4.0, MapData.player_col(pl2.peer_id))


## --- ui1 seat --- a tracked friend or story step moves: follow it (called once a second with the route).
func _follow_moving() -> void:
	if dest_id.begins_with("friend_"):
		var peer := int(dest_id.trim_prefix("friend_"))
		for n in get_tree().get_nodes_in_group("players"):
			var pl := n as Player
			if pl and pl.peer_id == peer:
				dest = Vector2(pl.global_position.x, pl.global_position.z)
				return
		stop()
	elif dest_id.begins_with("story_") and StoryExt.ON:
		for sp: Dictionary in StoryExt.pins():
			if "story_" + String(sp.get("id", "")) == dest_id and sp.get("pos") is Vector2:
				dest = sp.pos
				dest_title = String(sp.get("title", dest_title))
				return


# ---------------------------------------------------------------------------------- task picker
func _unhandled_input(event: InputEvent) -> void:
	if _picker == null and event.is_action_pressed(KEY) and _holder.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if StoryExt.ON:   # --- story seat --- the task picker is retired: J is the journal
			StoryExt.open_journal()
		else:
			open_picker()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _picker == null:
		return
	if event.is_action_pressed(KEY) or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close_picker()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		var f := get_viewport().gui_get_focus_owner()
		if f is Button and _picker.is_ancestor_of(f):
			(f as Button).pressed.emit()
			get_viewport().set_input_as_handled()


func _box(bg: Color, radius: int, border: int, border_col: Color, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.set_content_margin_all(margin)
	return sb


func _label(text: String, size: int, col: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func open_picker() -> void:
	if _picker:
		return
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker_layer.add_child(_picker)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.05, 0.38)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(cc)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(PAPER, 18, 3, INK, 26))
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	v.add_child(_label("What shall we do?", 40, INK, _font_hand))
	v.add_child(_label("Pick one - a gold line on the minimap shows the way.", 17, DIM))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(760, 520)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	var tasks := NavTasks.list(_world())
	var first: Button = null
	for g: String in NavTasks.GROUPS:
		var head := false
		for t: Dictionary in tasks:
			if t.group != g:
				continue
			if not head:
				head = true
				var hl := _label(g.to_upper(), 14, DIM)
				hl.custom_minimum_size.y = 30
				hl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
				list.add_child(hl)
			var b := _task_row(t)
			list.add_child(b)
			if first == null or t.id == dest_id:
				first = b
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	v.add_child(foot)
	if tracking():
		var sbn := Button.new()
		sbn.text = "Stop guiding"
		_style_button(sbn, true)
		sbn.pressed.connect(func() -> void:
			stop()
			close_picker())
		foot.add_child(sbn)
	if Settings.tutorial_text() != "":
		var skb := Button.new()
		skb.text = "Skip the tutorial"
		_style_button(skb, true)
		skb.pressed.connect(func() -> void:
			Settings.skip_tutorial()
			if dest_id.begins_with("tut_"):
				stop()
			close_picker())
		foot.add_child(skb)
	var hint := _label("E or click: guide me there      J or Esc: close", 15, DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_child(hint)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if first:
		first.grab_focus.call_deferred()


func _style_button(b: Button, framed: bool) -> void:
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 17)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_stylebox_override("normal", _box(PAPER2 if framed else Color(PAPER2, 0.0), 10, 2 if framed else 0, INK, 8))
	b.add_theme_stylebox_override("hover", _box(PAPER2, 10, 2 if framed else 0, INK, 8))
	b.add_theme_stylebox_override("pressed", _box(PAPER2, 10, 2, GOLD, 8))
	b.add_theme_stylebox_override("focus", _box(Color(PAPER2, 0.0), 10, 2, GOLD, 8))


func _task_row(t: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 40
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(b, false)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var on := String(t.id) == dest_id
	var dot := _label("●" if on else "○", 15, GOLD if on else Color(INK, 0.35))
	h.add_child(dot)
	var tl := _label(String(t.title), 18, INK)
	tl.custom_minimum_size.x = 230
	h.add_child(tl)
	var dl := _label(String(t.desc), 16, DIM, _load_font("res://assets/fonts/nunito/Nunito-Medium-Static.ttf"))
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dl.clip_text = true
	dl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(dl)
	var right := dist_text(NavGraph.length(NavGraph.route(_pos, t.pos)))
	if String(t.reward) != "":
		right = "%s  ·  %s" % [t.reward, right]
	var rl := _label(right, 16, INK)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(rl)
	b.pressed.connect(func() -> void:
		track(String(t.id), String(t.title), t.pos)
		close_picker())
	return b


func close_picker() -> void:
	if _picker == null:
		return
	_picker.queue_free()
	_picker = null
	var ui := get_tree().get_first_node_in_group("game_ui")
	if ui == null or String(ui.open_panel) == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
