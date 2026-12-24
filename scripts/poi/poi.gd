class_name Poi
extends RefCounted
## Entry point for the new places to visit (scripts/poi/). The rest of the game only talks to this
## file: MapBuilder.build / flat_dist, MapDense._reserve, the paper map, the HUD race label and the
## screenshot tour each have one small hunk that calls in here.

## Text for the HUD race label while a place runs a timed activity ("" = nothing to show).
static var hud := ""

## Names on the paper map: [name, position (x, z), kind].
const MAP_LABELS := [
	["Frostbite Raceway", Vector2(-292, -276), "fun"],
	["Snowcrown Castle", Vector2(350, -357), "fun"],
]


static func build(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Poi"
	root.add_child(n)
	PoiRaceway.build(n)
	PoiCastle.build(n)


## Distance to the nearest levelled ground of any new place (keeps hills and trees out of them).
static func flat_dist(p: Vector2) -> float:
	return minf(PoiRaceway.flat_dist(p), PoiCastle.flat_dist(p))


## Ground height after the new places have shaped the land (`h` = the height the map had here).
static func shape(x: float, z: float, h: float) -> float:
	return PoiCastle.shape(x, z, h)


## How far the coarse map ground is lowered where a place lays its own finer ground on top.
static func ground_cut(x: float, z: float) -> float:
	return PoiCastle.ground_cut(x, z)


## Rectangles the house / forest / clutter generators must leave empty.
static func keep_clear() -> Array:
	return PoiRaceway.keep_clear() + PoiCastle.keep_clear()


## Extra lines for the paper map: [points, width in metres, colour, closed].
static func map_lines() -> Array:
	return PoiRaceway.map_lines() + PoiCastle.map_lines()


## Extra stops for the `--shot tour` screenshot list: [name, camera position, look-at].
static func tour_places() -> Array:
	return [
		["raceway_gate", Vector3(-246.5, 3.4, -262.0), Vector3(-244.0, 5.4, -296.0)],
		["raceway_paddock", Vector3(-208.0, 4.2, -263.5), Vector3(-236.0, 5.2, -290.0)],
		["raceway_air", Vector3(-208.0, 62.0, -196.0), Vector3(-290.0, 0.0, -282.0)],
	] + PoiCastle.tour_places()


# ------------------------------------------------------------------ developer shots / self-tests
## `--shot place_top` (map view of the new places) and `--shot place_lap[-car[-speed]]` (a bot drives timed laps).
static func shot(main: Node, p: Node3D) -> void:
	var mode: String = Settings.cl_shot
	var tree := main.get_tree()
	if mode.begins_with("place_top"):
		Game.minutes = 11.5 * 60.0
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 190.0
		cam.far = 900.0
		main.world.add_child(cam)
		cam.global_position = Vector3(-262.0, 300.0, -272.0)
		if mode.contains("castle"):
			cam.size = 230.0
			cam.global_position = Vector3(335.0, 300.0, -345.0)
		cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		cam.current = true
		await tree.create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		main._save_shot("top")
		tree.quit()
		return
	if mode.begins_with("place_climb"):
		await _climb_test(main, p)
		tree.quit()
		return
	if mode.begins_with("place_beacon"):
		await _beacon_test(main, p)
		tree.quit()
		return
	await _lap_test(main, p)
	tree.quit()


## Puts the host in a vehicle on the grid and steers it round the centreline, printing every lap.
static func _lap_test(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var want := "puddle"
	if Settings.cl_shot.contains("-"):
		want = Settings.cl_shot.get_slice("-", 1)
	var cap := 15.0
	if Settings.cl_shot.get_slice_count("-") > 2:
		cap = float(Settings.cl_shot.get_slice("-", 2))
	var v: Vehicle = null
	for n in tree.get_nodes_in_group("vehicles"):
		if v == null or str(n.get("vtype")) == want:
			v = n as Vehicle
	var rw := tree.root.find_child("FrostbiteRaceway", true, false) as PoiRaceway
	if v == null or rw == null:
		print("[poi] lap test: no vehicle or no raceway")
		return
	var l := PoiRaceway.line()
	var n := l.size()
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.global_transform = Transform3D(Basis(), Vector3(l[n - 4].x, 1.0, l[n - 4].y))
	await tree.create_timer(0.5).timeout
	p.global_position = v.global_position + Vector3(3.0, 0.5, 0.0)
	await tree.create_timer(0.3).timeout
	Game.request("enter_vehicle", [String(v.name)])
	await tree.create_timer(1.0).timeout
	print("[poi] lap test in %s (cap %.0f m/s), lap length %.0f m, seat %s" % [v.vtype, cap, PoiRaceway.lap_length(), str(p.get("seat_vehicle") == v)])
	var t := 0.0
	var log_t := 0.0
	var shot_done := false
	var max_off := 0.0
	while t < 170.0 and rw.laps_done < 2:
		await tree.physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		var pos := Vector2(v.global_position.x, v.global_position.z)
		var i := PoiRaceway.nearest(pos)
		max_off = maxf(max_off, pos.distance_to(l[i]))
		var speed := v.linear_velocity.length()
		var target := l[(i + 3 + int(speed * 0.35)) % n]
		var fwd := -v.global_transform.basis.z
		var to := (target - pos).normalized()
		var ang := Vector2(fwd.x, fwd.z).angle_to(to)
		# slow down for what is coming: look at the bend over the next 30 m
		var bend := absf(PoiRaceway.tangent(i).angle_to(PoiRaceway.tangent((i + 10) % n)))
		var limit := cap * clampf(1.15 - bend * 0.55, 0.45, 1.0)
		v.test_input = {"t": 1.0 if speed < limit else 0.0, "b": 0.6 if speed > limit + 3.0 else 0.0, "s": clampf(-ang * 2.2, -1.0, 1.0), "hb": false}
		log_t += dt
		if log_t > 4.0:
			log_t = 0.0
			print("[poi] t=%.0f i=%d/%d speed=%.1f off=%.1f gate=%d racing=%s hud=%s" % [t, i, n, speed, pos.distance_to(l[i]), rw._gate, str(rw._racing), Poi.hud])
		if not shot_done and rw._racing and rw._time > 3.0:
			shot_done = true
			main.ui.visible = true
			await RenderingServer.frame_post_draw
			main._save_shot("hud")
	v.test_input = {}
	await tree.create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	main._save_shot("finish")
	main.ui.visible = false
	var cam := Camera3D.new()
	cam.fov = 55.0
	main.world.add_child(cam)
	cam.look_at_from_position(PoiRaceway.BOARD_POS + Vector3(8.5, 2.6, 1.5), PoiRaceway.BOARD_POS + Vector3(0.0, 2.9, 0.0))
	cam.current = true
	await tree.create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	main._save_shot("board")
	print("[poi] lap test done: laps=%d last=%.2f max_off_centre=%.1f m  state=%s" % [rw.laps_done, rw.last_lap, max_off, str(Game.missions.get("poi"))])


## `--shot place_beacon`: the host tries the castle beacon from far away (refused), then at the brazier
## (paid once), then again (refused), and takes night pictures of the burning beacon.
static func _beacon_test(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	Game.minutes = 21.0 * 60.0
	await tree.create_timer(1.0).timeout
	var w0: int = Game.wallet
	Game.request("poi", ["beacon"])
	await tree.create_timer(0.5).timeout
	print("[poi] beacon from far away: earned=%d" % (Game.wallet - w0))
	p.global_position = PoiCastle.BEACON_POS + Vector3(-1.6, 0.3, 0.0)
	await tree.create_timer(1.0).timeout
	Game.request("poi", ["beacon"])
	await tree.create_timer(1.5).timeout
	print("[poi] beacon at the brazier: earned=%d state=%s" % [Game.wallet - w0, str((Game.missions.get("poi", {}) as Dictionary).get("castle"))])
	Game.request("poi", ["beacon"])
	await tree.create_timer(0.5).timeout
	print("[poi] beacon second try: earned=%d" % (Game.wallet - w0))
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	main.world.add_child(cam)
	cam.current = true
	var stops := [
		["beacon_court", Vector3(340.6, 42.4, -349.5), Vector3(362.0, 50.0, -359.0)],
		["beacon_gate", Vector3(305.0, 43.4, -345.0), Vector3(330.0, 48.0, -357.5)],
		["beacon_far", Vector3(262.0, 9.0, -236.0), Vector3(350.0, 38.0, -357.0)],
		["castle_night_far", Vector3(205.0, 14.0, -200.0), Vector3(352.0, 52.0, -357.0)],
	]
	for s: Array in stops:
		cam.look_at_from_position(s[1], s[2])
		await tree.create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		print("[poi] view %s draw_calls=%d" % [String(s[0]), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		main._save_shot(String(s[0]))
	cam.current = false
	await _stairs_test(main, p)
	print("[poi] beacon test done")


## Walks the host up the stairs on the inside of the south wall and along the wall walk.
static func _stairs_test(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var b: Node = load("res://scripts/bot_brain.gd").new()
	b.process_mode = Node.PROCESS_MODE_DISABLED
	p.add_child(b)
	p.set("bot", b)
	p.set("is_bot", true)
	var zc := PoiCastle.WZ1 - PoiCastle.WALL_T * 0.5 - 1.0
	p.global_position = Vector3(PoiCastle.STAIR_FOOT_X + 2.5, PoiCastle.TOP + 0.6, zc)
	await tree.create_timer(0.8).timeout
	b.set("want_yaw", PI * 0.5)
	b.set("move_input", Vector2(0.0, -1.0))
	var tw := 0.0
	while tw < 9.0 and p.global_position.x > PoiCastle.STAIR_TOP_X - 0.8:
		await tree.physics_frame
		tw += 1.0 / float(Engine.physics_ticks_per_second)
	print("[poi] stairs test: after the stairs pos=(%.1f, %.1f, %.1f)" % [p.global_position.x, p.global_position.y, p.global_position.z])
	b.set("want_yaw", PI)
	await tree.create_timer(1.2).timeout
	b.set("want_yaw", -PI * 0.5)
	await tree.create_timer(5.0).timeout
	b.set("move_input", Vector2.ZERO)
	await tree.create_timer(0.5).timeout
	var on_walk := absf(p.global_position.y - (PoiCastle.TOP + PoiCastle.WALL_H)) < 0.6 and p.global_position.z > PoiCastle.WZ1 - PoiCastle.WALL_T * 0.5
	print("[poi] stairs test done: on the wall walk=%s pos=(%.1f, %.1f, %.1f)" % [str(on_walk), p.global_position.x, p.global_position.y, p.global_position.z])
	await RenderingServer.frame_post_draw
	main._save_shot("stairs_walk")
	p.set("is_bot", false)
	p.set("bot", null)
	b.queue_free()


## `--shot place_climb[-car[-speed]]`: the host lights the beacon, then a bot drives the whole castle road
## from the junction to the forecourt and prints how it went; day pictures at the top.
static func _climb_test(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	Game.minutes = 11.5 * 60.0
	var want := "puddle"
	if Settings.cl_shot.contains("-"):
		want = Settings.cl_shot.get_slice("-", 1)
	var cap := 9.0
	if Settings.cl_shot.get_slice_count("-") > 2:
		cap = float(Settings.cl_shot.get_slice("-", 2))
	p.global_position = PoiCastle.BEACON_POS + Vector3(-1.6, 0.3, 0.0)
	await tree.create_timer(1.0).timeout
	Game.request("poi", ["beacon"])
	await tree.create_timer(1.0).timeout
	print("[poi] climb test: beacon state=%s" % str((Game.missions.get("poi", {}) as Dictionary).get("castle")))
	var v: Vehicle = null
	for node in tree.get_nodes_in_group("vehicles"):
		if v == null or str(node.get("vtype")) == want:
			v = node as Vehicle
	if v == null:
		print("[poi] climb test: no vehicle")
		return
	var l := PoiCastle.road()
	var n := l.size()
	var dir := (l[4] - l[2]).normalized()
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Vector3(l[2].x, MapBuilder.height(l[2].x, l[2].y) + 1.0, l[2].y))
	await tree.create_timer(0.5).timeout
	p.global_position = v.global_position + Vector3(3.0, 0.5, 0.0)
	await tree.create_timer(0.3).timeout
	Game.request("enter_vehicle", [String(v.name)])
	await tree.create_timer(1.0).timeout
	print("[poi] climb test in %s (cap %.0f m/s), %d road points, seat %s" % [v.vtype, cap, n, str(p.get("seat_vehicle") == v)])
	var i := 2
	var t := 0.0
	var log_t := 0.0
	var max_off := 0.0
	var stalled := 0.0
	while t < 170.0 and i < n - 3:
		await tree.physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		var pos := Vector2(v.global_position.x, v.global_position.z)
		var best := i
		for j in range(i, mini(i + 14, n)):
			if pos.distance_squared_to(l[j]) < pos.distance_squared_to(l[best]):
				best = j
		i = best
		max_off = maxf(max_off, pos.distance_to(l[i]))
		var speed := v.linear_velocity.length()
		if t > 4.0 and speed < 1.0:
			stalled += dt
		var target := l[mini(i + 3 + int(speed * 0.35), n - 1)]
		var fwd := -v.global_transform.basis.z
		var ang := Vector2(fwd.x, fwd.z).angle_to((target - pos).normalized())
		v.test_input = {"t": 1.0 if speed < cap else 0.0, "b": 0.6 if speed > cap + 3.0 else 0.0, "s": clampf(-ang * 2.2, -1.0, 1.0), "hb": false}
		log_t += dt
		if log_t > 5.0:
			log_t = 0.0
			print("[poi] t=%.0f i=%d/%d speed=%.1f off=%.1f y=%.1f" % [t, i, n, speed, pos.distance_to(l[i]), v.global_position.y])
	v.test_input = {"t": 0.0, "b": 1.0, "s": 0.0, "hb": true}
	await tree.create_timer(2.0).timeout
	v.test_input = {}
	print("[poi] climb test done: arrived=%s t=%.0f s max_off_centre=%.1f m stalled=%.1f s height=%.1f pos=(%.0f, %.0f)" % [str(i >= n - 3), t, max_off, stalled, v.global_position.y, v.global_position.x, v.global_position.z])
	await RenderingServer.frame_post_draw
	main._save_shot("climb_top")
	Game.request("exit_vehicle", [String(v.name)])
	await tree.create_timer(1.0).timeout
	p.global_position = Vector3(318.6, PoiCastle.TOP + 0.4, -355.6)
	Game.minutes = 15.5 * 60.0
	await tree.create_timer(1.5).timeout
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	main.world.add_child(cam)
	cam.current = true
	var stops := [
		["climb_air", Vector3(262.0, 96.0, -282.0), Vector3(350.0, 34.0, -357.0)],
		["climb_gate", Vector3(305.0, 43.4, -345.0), Vector3(330.0, 48.0, -357.5)],
		["castle_court", Vector3(334.0, 42.4, -346.0), Vector3(372.0, 48.0, -360.0)],
		["castle_wall", Vector3(341.0, 51.9, -330.0), Vector3(372.0, 47.0, -352.0)],
	]
	for s: Array in stops:
		cam.look_at_from_position(s[1], s[2])
		await tree.create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		print("[poi] view %s draw_calls=%d" % [String(s[0]), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		main._save_shot(String(s[0]))
	await tree.create_timer(45.0).timeout
