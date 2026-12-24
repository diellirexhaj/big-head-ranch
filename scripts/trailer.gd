class_name Trailer
extends Node
## Steam trailer director: a scripted camera tour of the real game, recorded with Godot's Movie
## Maker (see tools/make_trailer.sh). Scenes: ranch at dawn with the logo, farming, a road trip,
## the freight-truck heist, the Sheriff's chase, the walk-in shops, ice fishing, the town,
## then a night tour (Snowcrown Castle, New Evergreen, the Snow Globe cinema, the Lucky Reindeer casino,
## the Pixel Sleigh Arcade, the Hollow Note jazz cave, the village rink), a night party with fireworks,
## end card. Scenes are joined by a short freeze + dissolve (`_cut`) so a new place never pops in.
## Actors are plain CharacterRigs (whatever characters the game uses).

const CAPTION_FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"

var main: Node
var world: Node3D
var cam: Camera3D
var layer: CanvasLayer
var caption: Label
var logo: TextureRect
var fade: ColorRect
var still: TextureRect        # the last picture of the previous scene, held while the next one settles
var _reveal := 0              # frames to hold `still` before the next camera move dissolves it away
var actors: Array = []
var _t := 0.0
var _fw_t := 0.0


func run(m: Node, w: Node3D, p: Node3D, ui: CanvasLayer) -> void:
	main = m
	world = w
	ui.visible = false
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 1200
	world.add_child(cam)
	m._attach_fx(cam)
	cam.current = true
	_build_overlay()
	# `--shot trailer` plays everything; `--shot trailer:party,town` plays only those scenes
	# (quick check of one shot without recording the whole film).
	var only := PackedStringArray()
	if Settings.cl_shot.contains(":"):
		only = Settings.cl_shot.get_slice(":", 1).split(",", false)
	var scenes := [
		["dawn", _scene_dawn], ["farm", _scene_farm], ["horse", _scene_horse], ["drive", _scene_drive],
		["heist", _scene_heist], ["shops", _scene_shops], ["fishing", _scene_fishing], ["town", _scene_town],
		["castle", _scene_castle], ["city", _scene_city], ["cinema", _scene_cinema],
		["casino", _scene_casino], ["arcade", _scene_arcade], ["cave", _scene_cave], ["rink", _scene_rink],
		["party", _scene_party], ["end", _scene_end]]
	if not only.is_empty() and not only.has("dawn"):
		fade.color.a = 0.0   # the opening shot normally fades in from black
	if only.has("wild"):
		scenes.append(["wild", _scene_wild])
	var first := true
	for s in scenes:
		if only.is_empty() or only.has(String(s[0])):
			if not first:
				await _cut(8)
			first = false
			await (s[1] as Callable).call()
	main.get_tree().quit()


# ======================================================================== overlay
func _build_overlay() -> void:
	layer = CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var font: Font = load(CAPTION_FONT) if ResourceLoader.exists(CAPTION_FONT) else null
	still = TextureRect.new()
	still.set_anchors_preset(Control.PRESET_FULL_RECT)
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_SCALE
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	still.modulate.a = 0.0
	layer.add_child(still)
	caption = Label.new()
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	caption.offset_top = -190
	caption.offset_bottom = -90
	caption.offset_left = -900
	caption.offset_right = 900
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		caption.add_theme_font_override("font", font)
	caption.add_theme_font_size_override("font_size", 64)
	caption.add_theme_color_override("font_color", Color("#fff7e8"))
	caption.add_theme_color_override("font_outline_color", Color("#3b2a20"))
	caption.add_theme_constant_override("outline_size", 18)
	caption.modulate.a = 0.0
	layer.add_child(caption)
	logo = TextureRect.new()
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	logo.offset_left = -560
	logo.offset_right = 560
	logo.offset_top = -260
	logo.offset_bottom = 100
	logo.pivot_offset = Vector2(560, 180)
	logo.modulate.a = 0.0
	layer.add_child(logo)
	fade = ColorRect.new()
	fade.color = Color(0.06, 0.05, 0.05, 1.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)


func _say(text: String, hold: float) -> void:
	caption.text = text
	var tw := create_tween()
	if _reveal > 0:   # wait until the new place shows before the caption comes in
		tw.tween_interval(_reveal / 30.0 + 0.15)
	tw.tween_property(caption, "modulate:a", 1.0, 0.35)
	tw.tween_interval(hold)
	tw.tween_property(caption, "modulate:a", 0.0, 0.35)


## Scene change without pop-in: freeze the last picture on screen, and let the next `_dolly` hold it for
## `hold` frames (the new place loads, lights switch, shaders warm up) before it dissolves away.
func _cut(hold: int) -> void:
	await RenderingServer.frame_post_draw
	var img := main.get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		still.texture = ImageTexture.create_from_image(img)
		still.modulate.a = 1.0
		_reveal = hold


func _fade(to: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", to, dur)
	await tw.finished


## Move the camera from a to b (positions) looking at la -> lb over `dur` seconds, eased.
func _dolly(a: Vector3, b: Vector3, la: Vector3, lb: Vector3, dur: float, each: Callable = Callable()) -> void:
	var t := 0.0
	var free_cam := a == Vector3.ZERO and b == Vector3.ZERO   # the callback moves the camera itself
	if _reveal > 0:
		if not free_cam:
			cam.global_position = a
			cam.look_at(la, Vector3.UP)
		if each.is_valid():
			each.call(0.0, 0.0)
		for i in _reveal:
			await main.get_tree().process_frame
		_reveal = 0
		_hide_marks(world)
		var tw := create_tween()
		tw.tween_property(still, "modulate:a", 0.0, 0.4)
	var n := 0
	while t < dur:
		n += 1
		if n == 3:   # crops / animals rebuilt their hint marks by now
			_hide_marks(world)
		var k := smoothstep(0.0, 1.0, t / dur)
		if not free_cam:
			cam.global_position = a.lerp(b, k)
			cam.look_at(la.lerp(lb, k), Vector3.UP)
		if each.is_valid():
			each.call(t, get_process_delta_time())
		await main.get_tree().process_frame
		t += get_process_delta_time()


## Game hints floating over crops, animals and people ("!" ready, "★" happy, name tags) are for players,
## not for the film. Signs are fixed in place; these always turn to face the camera (billboard).
func _hide_marks(n: Node) -> void:
	for ch in n.get_children():
		if ch is Label3D and (ch as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			(ch as Label3D).visible = false
		elif ch.get_child_count() > 0:
			_hide_marks(ch)


func _actor(app_over: Dictionary, pos: Vector3, yaw: float) -> CharacterRig:
	var a := Settings.random_appearance()
	for k in app_over:
		a[k] = app_over[k]
	var r := CharacterRig.new()
	world.add_child(r)
	r.build(a)
	r.global_position = pos
	r.rotation.y = yaw
	actors.append(r)
	return r


func _clear_actors() -> void:
	for a in actors:
		if is_instance_valid(a):
			(a as Node).queue_free()
	actors.clear()


## Townsfolk traffic and the other freight trucks off (hidden + paused) while a scene stages its own road
## shot, so no car drives through our car or the camera. `keep` stays (the heist scene's own truck).
## The traffic pool wakes cars up on its own, so road scenes call this again every frame.
func _traffic(on: bool, keep: Node = null) -> void:
	var heist: Heist = main.get_tree().get_first_node_in_group("heist")
	var cars: Array = main.get_tree().get_nodes_in_group("traffic")
	if heist != null:
		cars.append_array(heist.trucks)
	for n in cars:
		if n is Node3D and n != keep:
			var shown := on
			if on and "active" in n:   # a parked traffic car in the pool stays hidden
				shown = bool(n.get("active"))
			(n as Node3D).visible = shown
			(n as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, MapBuilder.height(x, z), z)


## Turn an actor so its face points at a spot (rigs face +z at yaw 0).
func _face(r: Node3D, target: Vector3) -> void:
	var d := target - r.global_position
	r.rotation.y = atan2(d.x, d.z)


# ======================================================================== scenes
func _scene_dawn() -> void:
	Game.minutes = 8.2 * 60.0
	var c := _ground(-215, 5)
	cam.global_position = c + Vector3(60, 30, 60)
	cam.look_at(c, Vector3.UP)
	await main.get_tree().create_timer(0.3).timeout
	_fade(0.0, 1.2)
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(logo, "modulate:a", 1.0, 0.9)
	tw.parallel().tween_property(logo, "scale", Vector2.ONE, 0.9).from(Vector2(0.8, 0.8)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(logo, "modulate:a", 0.0, 0.6)
	await _dolly(c + Vector3(70, 34, 70), c + Vector3(30, 12, 40), c, c + Vector3(-10, 0, -10), 5.0)


func _scene_farm() -> void:
	Game.minutes = 10.0 * 60.0
	# grow the field so there's something to look at
	for i in 24:
		Game.plots[i] = {"t": true, "c": ["carrot", "cabbage", "potato", "wheat"][i % 4], "s": 1 + (i % 3), "g": 0.0, "w": true}
		Game._mark("plot", i)
	var p0: Vector3 = world.plot_position(8)
	var a1 := _actor({"char": "farmer"}, p0 + Vector3(-1.2, 0, 1.4), 0.4)
	var a2 := _actor({"char": "shiba", "hat": "santa"}, p0 + Vector3(1.8, 0, 0.6), -0.8)
	var a3 := _actor({"char": "casual", "hat": "beanie"}, p0 + Vector3(0.4, 0, -2.2), 2.6)
	a1.play_emote("swing")
	_say("Farm together", 2.4)
	await _dolly(p0 + Vector3(-5, 2.2, 6), p0 + Vector3(3, 2.6, 6.5), p0 + Vector3(-0.5, 0.8, 0), p0 + Vector3(0.5, 0.8, 0), 3.6,
		func(t: float, d: float) -> void:
			a1.animate(d, Vector3.ZERO, true, "walk")
			a2.animate(d, Vector3(0, 0, 1.2), true, "walk")
			a2.global_position += a2.global_transform.basis.z * 1.2 * d
			a3.animate(d, Vector3.ZERO, true, "walk")
			if int(t * 10.0) == 12:
				a3.play_emote("cheer"))
	_clear_actors()


## "Be a farmer... or a horse": a player-horse gallops past the ranch fence.
func _scene_horse() -> void:
	Game.minutes = 11.5 * 60.0
	var start := _ground(-150, 40)   # Sled Hill road, past the ranch gate (a loose horse grazes near z 33)
	var dir := Vector3(0, 0, 1)
	var horse := _actor({"char": "horse", "hat": "santa"}, start, 0.0)
	var pup := _actor({"char": "husky"}, start + Vector3(1.6, 0, -2.0), 0.0)
	_say("Be a farmer... or a horse", 2.4)
	await _dolly(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 3.0,
		func(t: float, d: float) -> void:
			var hp := start + dir * t * 7.0
			hp.y = MapBuilder.height(hp.x, hp.z)
			horse.global_position = hp
			horse.rotation.y = 0.0
			horse.animate(d, Vector3(0, 0, 7.0), true, "walk")
			var pp := hp + Vector3(1.6, 0, -2.0)
			pp.y = MapBuilder.height(pp.x, pp.z)
			pup.global_position = pp
			pup.animate(d, Vector3(0, 0, 7.0), true, "walk")
			cam.global_position = hp + Vector3(6.0, 1.8, 3.5 - t * 0.5)
			cam.look_at(hp + Vector3(0, 1.0, 1.0), Vector3.UP))
	_clear_actors()


## The locals, part one: main street at dusk, string lights on, townsfolk out for a walk.
func _scene_town() -> void:
	Game.minutes = 17.9 * 60.0
	var c := _ground(140, -8)
	var cam_a := Vector3(129.0, c.y + 1.6, -5.2)
	var cam_b := Vector3(133.0, c.y + 1.75, -6.0)
	var greeter := _actor({"char": "casual", "hat": "beanie"}, c + Vector3(-1.2, 0, 0.9), 0.0)
	var pal := _actor({"char": "king", "hat": "santa"}, c + Vector3(0.4, 0, -0.6), 0.0)
	var walker := _actor({"char": "adventurer", "hat": "elf"}, c + Vector3(9.0, 0, 1.6), -PI * 0.5)
	var dog := _actor({"char": "shiba"}, c + Vector3(9.6, 0, 2.6), -PI * 0.5)
	_face(greeter, cam_b)
	_face(pal, cam_b)
	greeter.play_emote("wave")
	_say("Meet the locals", 2.2)
	await _dolly(cam_a, cam_b, c + Vector3(1.0, 1.3, 0), c + Vector3(2.0, 1.5, -0.5), 3.2,
		func(t: float, d: float) -> void:
			greeter.animate(d, Vector3.ZERO, true, "walk")
			pal.animate(d, Vector3.ZERO, true, "walk")
			if int(t * 10.0) == 9:
				pal.play_emote("cheer")
			if int(t * 10.0) == 17:
				greeter.play_emote("wave")
			for w: CharacterRig in [walker, dog]:
				w.global_position.x -= 1.5 * d
				w.global_position.y = MapBuilder.height(w.global_position.x, w.global_position.z)
				w.animate(d, Vector3(0, 0, 1.5), true, "walk"))
	_clear_actors()


## The locals, part two: deer and a fox in the woods at dusk. Not in the cut since the map redesign (the
## trail is too crowded with trunks for a clean picture); play it alone with `--shot trailer:wild`.
func _scene_wild() -> void:
	Game.minutes = 17.4 * 60.0
	var c := _ground(-304, 0.5)   # on the trail out of the ranch's back gate, deep in the woods
	var deer1 := _actor({"char": "stag"}, c, 0.6)
	var deer2 := _actor({"char": "deer"}, c + Vector3(2.2, 0, 1.4), -0.4)
	var fox := _actor({"char": "fox"}, c + Vector3(-2.5, 0, 2.5), 1.2)
	deer2.play_emote("eat")
	cam.fov = 36.0   # long lens: the deer fill the picture, the trunks beside the trail drop out
	_say("...even the shy ones", 2.0)
	await _dolly(c + Vector3(7.5, 1.7, -1.8), c + Vector3(5.0, 1.4, -1.2), c + Vector3(0, 1.0, 0.5), c + Vector3(0, 0.9, 0.8), 3.0,
		func(t: float, d: float) -> void:
			deer1.animate(d, Vector3.ZERO, true, "walk")
			deer2.animate(d, Vector3.ZERO, true, "walk")
			var fp := c + Vector3(-2.5 + t * 1.6, 0, 2.5)
			fp.y = MapBuilder.height(fp.x, fp.z)
			fox.global_position = fp
			fox.rotation.y = PI * 0.5
			fox.animate(d, Vector3(0, 0, 1.6), true, "walk"))
	cam.fov = 55.0
	_clear_actors()


func _scene_drive() -> void:
	Game.minutes = 15.5 * 60.0
	var car: Vehicle = null
	for v in Game.vehicles:
		if v.type == "bramble":
			car = world.get_vehicle(String(v.name))
	if car == null:
		return
	car.freeze = true
	_traffic(false)
	var driver := _actor({"char": "worker"}, Vector3.ZERO, 0.0)
	var z := -2.4
	var x0 := 50.0
	_say("Hit the road", 2.2)
	await _dolly(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 4.0,
		func(t: float, d: float) -> void:
			_traffic(false)
			var x := x0 + t * 16.0
			var pos := _ground(x, z) + Vector3(0, 0.55, 0)
			car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), pos)
			driver.global_transform = car.seat_transform(0)
			driver.animate(d, Vector3.ZERO, true, "drive")
			cam.global_position = pos + Vector3(-9.0 + t * 1.2, 2.6, 6.5)
			cam.look_at(pos + Vector3(2, 0.8, 0), Vector3.UP))
	_traffic(true)
	_clear_actors()


func _scene_heist() -> void:
	Game.minutes = 22.5 * 60.0
	var heist: Heist = main.get_tree().get_first_node_in_group("heist")
	if heist == null or heist.trucks.is_empty():
		return
	var tr: CargoTruck = heist.trucks[0]
	_traffic(false, tr)
	_straight_spot(tr)
	tr._stop_t = 40.0      # parked on a delivery stop, back door rolled up
	await main.get_tree().create_timer(0.6).timeout
	var rear := tr.rear_pos()
	var fwd := -tr.global_transform.basis.z
	var side := tr.global_transform.basis.x
	var thief := _actor({"char": "hoodie", "hat": "beanie", "hat_color": "#2d3436"}, rear + fwd * 0.4, 0.0)
	thief.look_at(tr.global_position, Vector3.UP)
	thief.rotate_y(PI)
	_say("Rob the freight trucks...", 2.4)
	await _dolly(rear - fwd * 5.0 + side * 3.0 + Vector3(0, 2.0, 0), rear - fwd * 3.0 + side * 1.5 + Vector3(0, 1.6, 0), rear + Vector3(0, 1.2, 0), rear + Vector3(0, 1.0, 0), 2.6,
		func(t: float, d: float) -> void:
			_traffic(false, tr)
			thief.animate(d, Vector3.ZERO, true, "walk")
			if int(t * 10.0) == 4:
				thief.play_emote("swing"))
	# the getaway: the thief runs, a police car comes round the corner with lights blazing
	var cop := PoliceCar.new()
	cop.id = 999
	heist.add_child(cop)
	cop.build(false)
	var run_dir := -fwd
	var start := rear
	_say("...and outrun the Sheriff!", 2.6)
	await _dolly(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 3.6,
		func(t: float, d: float) -> void:
			_traffic(false, tr)
			var tp := start + run_dir * (t * 5.5)
			tp.y = MapBuilder.height(tp.x, tp.z)
			thief.global_position = tp
			thief.rotation = Vector3(0, atan2(run_dir.x, run_dir.z), 0)   # face the way they run
			thief.carry_mode = "front"
			thief.animate(d, Vector3(0, 0, 5.5), true, "carry")
			var cp := tp - run_dir * (16.0 - t * 2.4)
			cp.y = MapBuilder.height(cp.x, cp.z) + 0.05
			cop.global_transform = Transform3D(Basis.looking_at(run_dir, Vector3.UP), cp)
			cam.global_position = tp + run_dir * 6.0 + Vector3(0, 2.2, 0) + side * 2.5
			cam.look_at(tp + Vector3(0, 1.0, 0) - run_dir * 4.0, Vector3.UP))
	cop.queue_free()
	tr._stop_t = 0.0
	_traffic(true)
	_clear_actors()


## Park the heist truck on a long straight stretch of its route (in town if it can), so the getaway run
## and the Sheriff behind it stay on the road wherever the truck happened to be when the scene starts.
func _straight_spot(tr: CargoTruck) -> void:
	if tr.route < 0 or tr.route >= TrafficCar.routes.size():
		return
	var total: float = float((TrafficCar.routes[tr.route] as Dictionary).total)
	var plaza := Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)
	var pick := -1.0
	var any := -1.0
	for k in int(total / 4.0):
		var sv := fposmod(tr.s + k * 4.0, total)
		var a := TrafficCar.pos_on(tr.route, sv - 34.0)
		var b := TrafficCar.pos_on(tr.route, sv)
		var c := TrafficCar.pos_on(tr.route, sv + 22.0)
		var d1 := Vector2(b.x - a.x, b.z - a.z)
		var d2 := Vector2(c.x - b.x, c.z - b.z)
		if d1.length() < 33.6 or d2.length() < 21.7 or absf(d1.angle_to(d2)) > 0.03:
			continue
		if any < 0.0:
			any = sv
		if Vector2(b.x, b.z).distance_to(plaza) < 130.0:
			pick = sv
			break
	if pick < 0.0:
		pick = any
	if pick >= 0.0:
		tr.s = pick
		tr._place(0.0)


func _scene_shops() -> void:
	Game.minutes = 13.0 * 60.0
	var c := StoreInteriors.room_center("general")
	var shopper := _actor({"char": "suit", "hat": "santa"}, c + Vector3(-4.6, 0, 0.5), PI * 0.5)
	var friend := _actor({"char": "king"}, c + Vector3(-2.0, 0, -2.4), PI)
	_say("Shop, steal, stash it in your backpack", 2.6)
	await _dolly(c + Vector3(2.5, 2.4, 5.0), c + Vector3(0.5, 2.0, 3.8), c + Vector3(-3.5, 1.0, -1.0), c + Vector3(-3.0, 1.0, -2.0), 3.4,
		func(t: float, d: float) -> void:
			shopper.carry_mode = "front"
			shopper.animate(d, Vector3.ZERO, true, "carry" if t > 1.2 else "walk")
			friend.animate(d, Vector3.ZERO, true, "walk")
			if int(t * 10.0) == 8:
				friend.play_emote("wave"))
	_clear_actors()


func _scene_fishing() -> void:
	Game.minutes = 16.6 * 60.0
	var spots: Array = MapDense.fish_spots()
	if spots.is_empty():
		return
	var sp: Vector3 = spots[mini(2, spots.size() - 1)]
	var away := (Vector3(MapBuilder.POND_C.x, sp.y, MapBuilder.POND_C.y) - sp).normalized()
	var angler := _actor({"char": "adventurer"}, sp - away * 1.0, 0.0)
	angler.look_at(sp, Vector3.UP)
	angler.rotate_y(PI)
	angler.carry_mode = "rod"
	var rod: Node3D = FishingSession.make_rod()
	if rod and angler.wrists.size() > 1:
		angler.wrists[1].add_child(rod)
	_say("Ice fishing on the frozen lake", 2.4)
	var side := away.cross(Vector3.UP)
	await _dolly(sp + away * 4.5 + side * 2.0 + Vector3(0, 1.5, 0), sp + away * 3.4 + side * 1.0 + Vector3(0, 1.3, 0), sp - away * 0.6 + Vector3(0, 0.9, 0), sp - away * 0.6 + Vector3(0, 0.8, 0), 3.2,
		func(t: float, d: float) -> void:
			angler.animate(d, Vector3.ZERO, true, "carry"))
	_clear_actors()


## Snowcrown Castle on its mountain, seen from the valley road under the northern lights.
func _scene_castle() -> void:
	Game.minutes = 21.5 * 60.0
	_reveal = maxi(_reveal, 20)   # first night shot: give the lamps a moment to come on
	_say("Climb to Snowcrown Castle", 2.4)
	await _dolly(Vector3(258.0, 11.5, -232.0), Vector3(266.0, 13.5, -240.0), Vector3(350.0, 36.0, -357.0), Vector3(350.0, 38.0, -357.0), 3.8)


## New Evergreen at night: the big tree on the city plaza, cafes and lit windows all round.
func _scene_city() -> void:
	Game.minutes = 21.0 * 60.0
	_say("Big city nights", 2.2)
	await _dolly(Vector3(292.0, 2.6, 322.0), Vector3(298.0, 3.3, 322.0), Vector3(295.0, 7.2, 341.0), Vector3(295.0, 7.6, 341.0), 3.6)


## The Snow Globe Picture House: marquee lights, friends walking in for the late show.
func _scene_cinema() -> void:
	Game.minutes = 21.5 * 60.0
	var hall: Node3D = world.get_node_or_null("CinemaHall")
	if hall == null:
		return
	var cx: float = hall.get("center").x
	var g := hall.position.y
	var fz := 253.0   # CinemaHall.ZF, the front wall with the doors
	var a1 := _actor({"char": "casual", "hat": "beanie"}, Vector3(cx - 1.0, g, fz + 7.0), PI)
	var a2 := _actor({"char": "suit", "hat": "santa"}, Vector3(cx + 0.3, g, fz + 7.6), PI)
	_say("Movie night", 2.2)
	await _dolly(Vector3(cx - 11.0, g + 3.0, fz + 23.0), Vector3(cx - 6.5, g + 3.3, fz + 19.5), Vector3(cx, g + 5.0, fz), Vector3(cx + 0.5, g + 4.8, fz), 3.6,
		func(_t: float, d: float) -> void:
			for r: CharacterRig in [a1, a2]:
				r.global_position.z -= 1.3 * d
				r.animate(d, Vector3(0, 0, 1.3), true, "walk"))
	_clear_actors()


## The Lucky Reindeer casino on Riverside Row, all gold lights.
func _scene_casino() -> void:
	Game.minutes = 21.0 * 60.0
	var gy := MapBuilder.height(326.0, 281.0)
	var hall: Node = world.get_node_or_null("CasinoHall")
	if hall != null:
		gy = float(hall.get("gy"))
	_traffic(false)
	_say("Feeling lucky?", 2.0)
	await _dolly(Vector3(317.0, gy + 1.8, 300.5), Vector3(321.0, gy + 2.2, 297.5), Vector3(326.0, gy + 3.3, 286.0), Vector3(326.5, gy + 3.2, 286.0), 3.4,
		func(_t: float, _d: float) -> void:
			_traffic(false))
	_traffic(true)


## Pixel Sleigh Arcade: neon at night on the edge of town.
func _scene_arcade() -> void:
	Game.minutes = 21.5 * 60.0
	_say("Beat the high score", 2.0)
	await _dolly(Vector3(287.0, 2.4, 186.5), Vector3(291.5, 2.8, 182.5), Vector3(306.0, 3.4, 175.0), Vector3(306.0, 3.2, 175.0), 3.4)


## The Hollow Note: the jazz bar deep in the cave, the Lantern Trio on the stage.
func _scene_cave() -> void:
	Game.minutes = 21.0 * 60.0
	var c := Vector3(-2600.0, 0.0, 2600.0)   # CaveBuild.C, the cave room far outside the map
	_say("Jazz night at the Hollow Note", 2.4)
	await _dolly(c + Vector3(7.0, 4.4, 12.8), c + Vector3(4.2, 3.6, 10.2), c + Vector3(-1.5, 1.2, -6.0), c + Vector3(-1.0, 1.4, -6.5), 3.8)


## The winter village rink at night: skaters going round the tree under the string lights.
func _scene_rink() -> void:
	Game.minutes = 21.0 * 60.0
	var c := Vector3(-252.0, 0.55, 166.0)   # WinterGeo: RINK_C and the rink's ice top ICE_Y (rink 80 x 44 m)
	var skaters: Array = []
	var who := ["casual", "punk", "farmer", "adventurer"]
	var hats := ["beanie", "santa", "elf", "beanie"]
	for i in 4:
		skaters.append(_actor({"char": who[i], "hat": hats[i]}, c, 0.0))
	_say("Skate under the stars", 2.2)
	await _dolly(c + Vector3(17.0, 2.2, 10.0), c + Vector3(12.0, 1.9, 14.5), c + Vector3(0.0, 2.2, 0.0), c + Vector3(0.0, 2.4, 0.0), 3.8,
		func(t: float, d: float) -> void:
			for i in skaters.size():
				var r: CharacterRig = skaters[i]
				var ang := t * 0.45 + i * TAU / 4.0
				var rad := 6.0 + (i % 2) * 2.2
				r.global_position = c + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
				r.rotation.y = atan2(-sin(ang), cos(ang))   # face along the circle
				r.animate(d, Vector3(0, 0, 3.0), true, "walk"))
	_clear_actors()


## The big finish: ten friends dancing in front of the town tree while fireworks go off behind it.
## The crew stands on the street side of the square (the tree itself is at PLAZA + (0, 0, 8)),
## the camera pulls back and rises so the whole tree and the sky come into the picture.
func _scene_party() -> void:
	Game.minutes = 21.5 * 60.0
	var pl := MapBuilder.PLAZA
	var c := Vector3(pl.x, MapBuilder.height(pl.x, pl.z - 2.5), pl.z)
	if world.has_method("start_fireworks"):
		world.start_fireworks(12.0)
	var key := OmniLight3D.new()   # soft warm light on the faces, like a lantern off-screen
	key.light_color = Color("#ffd9a6")
	key.light_energy = 1.4
	key.omni_range = 14.0
	world.add_child(key)
	key.global_position = c + Vector3(0, 3.6, -7.5)
	var crew: Array = []
	var who := ["shiba", "punk", "king", "husky", "farmer", "suit", "horse", "adventurer", "casual", "worker"]
	var hats := ["santa", "elf", "antlers", "santa", "cowboy", "beanie", "santa", "cap", "elf", "antlers"]
	var moves := ["cheer", "dance", "dance", "cheer", "wave", "dance", "cheer", "dance", "wave", "dance"]
	for i in 10:
		var front := i < 5
		var x := (i - 2) * 1.7 if front else (i - 7) * 1.7 + 0.85
		var r := _actor({"hat": hats[i], "char": who[i]}, c + Vector3(x, 0, -3.4 if front else -1.5), PI)
		crew.append(r)
		r.play_emote(moves[i])
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var cols := [Color("#ff5a4f"), Color("#ffd166"), Color("#5ad18a"), Color("#6fb6ff"), Color("#ff8de1"), Color("#ffffff")]
	_fw_t = 0.2
	_say("Up to 10 friends. One very chaotic Christmas.", 3.8)
	await _dolly(c + Vector3(-2.5, 1.5, -8.5), c + Vector3(3.0, 2.6, -17.0), c + Vector3(0, 1.5, -1.0), c + Vector3(0, 5.5, 8.0), 5.2,
		func(t: float, d: float) -> void:
			for i in crew.size():
				var r: CharacterRig = crew[i]
				r.animate(d, Vector3.ZERO, true, "walk")
				if fmod(t + i * 0.3, 1.6) < d:
					r.play_emote(moves[(i + int(t)) % 10])
			# our own fireworks, low and behind the tree so they are in the picture
			_fw_t -= d
			if _fw_t <= 0.0:
				_fw_t = rng.randf_range(0.22, 0.42)
				var fp := pl + Vector3(rng.randf_range(-17, 17), rng.randf_range(13, 23), rng.randf_range(12, 30))
				Burst.spawn(world, fp, cols[rng.randi() % cols.size()], 70, rng.randf_range(9.0, 13.0), 0.45, 1.8, -4.0, 4.0))
	key.queue_free()
	_clear_actors()


func _scene_end() -> void:
	var c := _ground(-215, 5)
	Game.minutes = 18.6 * 60.0
	cam.global_position = c + Vector3(40, 18, 46)
	cam.look_at(c, Vector3.UP)
	await _fade(0.55, 0.6)
	var sub := Label.new()
	sub.text = "Co-op ranch chaos for up to 10 friends\nPlaytest: Christmas 2026"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sub.offset_top = 130
	sub.offset_bottom = 260
	sub.offset_left = -800
	sub.offset_right = 800
	if ResourceLoader.exists(CAPTION_FONT):
		sub.add_theme_font_override("font", load(CAPTION_FONT))
	sub.add_theme_font_size_override("font_size", 46)
	sub.add_theme_color_override("font_color", Color("#fff7e8"))
	sub.add_theme_color_override("font_outline_color", Color("#3b2a20"))
	sub.add_theme_constant_override("outline_size", 12)
	sub.modulate.a = 0.0
	layer.add_child(sub)
	var credit := Label.new()
	credit.text = "Music: \"Jingle Bells\" by Kevin MacLeod (incompetech.com), CC BY 4.0"
	credit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	credit.offset_top = -60
	credit.offset_bottom = -20
	credit.offset_left = -800
	credit.offset_right = 800
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.add_theme_font_size_override("font_size", 22)
	credit.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	credit.modulate.a = 0.0
	layer.add_child(credit)
	var tw := create_tween()
	tw.tween_property(logo, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(logo, "scale", Vector2.ONE, 0.8).from(Vector2(0.85, 0.85)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sub, "modulate:a", 1.0, 0.6)
	tw.parallel().tween_property(credit, "modulate:a", 1.0, 0.6)
	await _dolly(c + Vector3(40, 18, 46), c + Vector3(34, 15, 40), c, c, 4.5)
	await _fade(1.0, 0.8)
