extends RefCounted
## Test drivers and pictures for the racing seat (never runs in a normal game):
##   `--shot ext_racing_auto`        one script-driven solo run on the drag strip
##   `--shot ext_racing_auto_duo`    host waits for a joiner (who also runs ext_racing_auto_duo), both race
##   `--shot ext_racing_auto_jump`   the driver leaves before the green light (red light, no prize)
##   `--shot ext_racing[_night]`     pictures of the venue with two cars at the start lights
## Lines start with "[racing] auto"; the last one is "[racing] auto RESULT ...".

const MAX_TIME := 110.0


static func _pick_car(tree: SceneTree, want: String) -> Vehicle:
	var car: Vehicle = null
	for n in tree.get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or Game.driver_of(String(v.name)) != 0:
			continue
		if String(v.vtype) == want:
			return v
		if car == null and String(v.vtype) in ["comet", "bramble", "puddle", "gizmo", "zephyr"]:
			car = v
	return car


static func _get_in(tree: SceneTree, p: Node3D, car: Vehicle) -> bool:
	for attempt in 3:
		p.global_position = car.global_position + Vector3(3.0, 0.5, 0.0)
		await tree.create_timer(1.0).timeout   # a joiner's position needs a moment to reach the host
		Game.request("enter_vehicle", [String(car.name)])
		var until := Time.get_ticks_msec() + 3000
		while p.get("seat_vehicle") == null and Time.get_ticks_msec() < until:
			await tree.physics_frame
		if p.get("seat_vehicle") != null:
			return true
	return false


static func _park(car: Vehicle, lane: int) -> void:
	var c := DragStrip.box_centre(lane)
	# --- rh2 seat --- on either map: the box in the strip's frame, the car looking down the run
	car.global_transform = Transform3D(MapPlan.rehouse_xf("dragstrip").basis, DragStrip.w(c.x, 0.9, c.z))   # our cars face -Z = north (today)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false


static func auto(mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var me := Net.my_id()
	var lane := 0 if me == 1 else 1
	var duo := mode.contains("duo")
	var jump := mode.contains("jump")
	Game.minutes = 12.0 * 60.0
	if duo and me == 1:
		var w := 0.0
		while Net.targets().size() < 1 and w < 70.0:
			await tree.create_timer(0.5).timeout
			w += 0.5
		print("[racing] auto: host waited %.0f s for a friend, players now %d" % [w, Net.players.size()])
		await tree.create_timer(3.0).timeout
	var car := _pick_car(tree, "comet" if me == 1 else "zephyr")
	var seated := false
	if car:
		seated = await _get_in(tree, p, car)
	if not seated:
		print("[racing] auto RESULT fail: could not get into a car")
		tree.quit()
		return
	if duo and me == 1:
		await tree.create_timer(4.0).timeout   # let the friend get to his car first
	_park(car, lane)
	car.test_input = {"t": 0.0, "b": 0.0, "s": 0.0, "hb": true}   # handbrake only: the brake pedal at a standstill is reverse
	var wallet0 := Game.wallet
	print("[racing] auto: peer %d parked a %s in the %s, wallet %d" % [me, String(car.vtype), String(DragStrip.LANE_NAMES[lane]), wallet0])
	var race: RaceNet = RaceNet.inst
	var t := 0.0
	var seen: Array = []
	var y_lo := INF
	var y_hi := -INF
	var x_off := 0.0
	var top := 0.0
	var result_t := -1.0
	var stop_z := 0.0
	var lane_x := float(DragStrip.LANE_X[lane])
	var t0 := Time.get_ticks_msec()
	while t < MAX_TIME:
		await tree.physics_frame
		t = float(Time.get_ticks_msec() - t0) / 1000.0
		if race == null or not is_instance_valid(car):
			break
		if not seen.has(race.phase):
			seen.append(race.phase)
			print("[racing] auto: t=%.1f phase %d lanes %s" % [t, race.phase, str(race.lanes)])
		var pos := DragStrip.tt(car.global_position)   # --- rh2 seat --- the strip's own numbers
		var go := race.phase == RaceNet.RUN or (jump and race.phase == RaceNet.TREE)
		if (race.phase == RaceNet.RUN or race.phase == RaceNet.RESULT) and pos.z < DragStrip.START_Z:
			if pos.z > DragStrip.FINISH_Z:
				y_lo = minf(y_lo, pos.y)
				y_hi = maxf(y_hi, pos.y)
				x_off = maxf(x_off, absf(pos.x - lane_x))
			top = maxf(top, car.linear_velocity.length())
		if go and pos.z > DragStrip.FINISH_Z - 4.0:
			var loc := car.global_transform.affine_inverse() * MapPlan.from_today("dragstrip", Vector3(lane_x, pos.y, pos.z - 30.0))
			car.test_input = {"t": 1.0, "b": 0.0, "s": clampf(atan2(-loc.x, -loc.z) * 2.2, -1.0, 1.0), "hb": false}
		elif pos.z <= DragStrip.FINISH_Z - 4.0 or race.phase == RaceNet.RESULT:
			var loc2 := car.global_transform.affine_inverse() * MapPlan.from_today("dragstrip", Vector3(lane_x, pos.y, pos.z - 30.0))
			var moving := car.linear_velocity.length() > 1.0
			car.test_input = {"t": 0.0, "b": 1.0 if moving else 0.0, "s": clampf(atan2(-loc2.x, -loc2.z) * 2.2, -1.0, 1.0) if moving else 0.0, "hb": not moving}
			stop_z = pos.z
		else:
			car.test_input = {"t": 0.0, "b": 0.0, "s": 0.0, "hb": true}   # handbrake only: the brake pedal at a standstill is reverse
		if race.phase == RaceNet.RESULT and result_t < 0.0:
			result_t = t
		# the host leaves last so the joiner never sees the host vanish mid-test
		if result_t >= 0.0 and t - result_t > (7.0 if me == 1 else 4.0) and car.linear_velocity.length() < 1.0:
			break
	var board := ""
	for row: Array in RacingExt.drag_board:
		board += "%s %s %d km/h; " % [String(row[0]), RaceRules.time_text(int(row[1])), int(row[2])]
	print("[racing] auto: car height on the strip %.2f..%.2f m, furthest from the lane middle %.2f m, top speed %.0f km/h, stopped at z=%.0f (sand starts at %.0f, strip ends at %.0f)" % [y_lo, y_hi, x_off, top * 3.6, stop_z, DragStrip.SAND_Z, DragStrip.Z_NORTH])
	print("[racing] auto: records board: ", board if board != "" else "(empty)")
	print("[racing] auto RESULT %s: peer %d, phases %s, wallet %d -> %d, %s" % ["ok" if result_t >= 0.0 else "fail", me, str(seen), wallet0, Game.wallet, race._result_text().replace("\n", " | ") if race else "no race node"])
	tree.quit()


## Pictures: two cars at the start lights, the board, the finish, the whole strip from above.
static func pictures(mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var night := mode.contains("night")
	Game.minutes = (22.5 if night else 12.5) * 60.0
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 900
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var race: RaceNet = RaceNet.inst
	if race:
		race.set_physics_process(false)   # no real race during the pictures: the lights are set by hand
	var car := _pick_car(tree, "comet")
	var other: Vehicle = null
	var seated := false
	if car:
		seated = await _get_in(tree, p, car)
	if seated:
		_park(car, 0)
		car.test_input = {"t": 0.0, "b": 0.0, "s": 0.0, "hb": true}   # handbrake only: the brake pedal at a standstill is reverse
		other = _pick_car(tree, "zephyr")
		if other:
			_park(other, 1)
	else:
		var bc := DragStrip.box_centre(0)
		p.global_position = DragStrip.w(bc.x, 0.5, bc.z)   # --- rh2 seat ---
	await tree.create_timer(3.0).timeout
	var y := MapBuilder.height(DragStrip.STRIP_X, DragStrip.START_Z) if not MapPlan.rehoused("dragstrip") else 0.0   # --- rh2 seat ---
	var sx := DragStrip.STRIP_X
	var sz := DragStrip.START_Z
	DragStrip.set_lights(2, false, [false, false])
	var views := [
		["start", Vector3(sx - 1.0, y + 3.4, sz + 21.0), Vector3(sx, y + 2.2, sz - 8.0)],
		["lights", Vector3(sx + 5.5, y + 1.7, sz + 12.5), Vector3(sx - 0.5, y + 2.1, sz - 7.0)],
		["board", Vector3(DragStrip.BOARD.x + 5.2, y + 1.9, DragStrip.BOARD.z + 0.6), Vector3(DragStrip.BOARD.x, y + 1.8, DragStrip.BOARD.z)],
		["side", Vector3(sx - 17.0, y + 4.5, sz + 16.0), Vector3(sx, y + 1.5, sz - 4.0)],
		["finish", Vector3(sx - 2.0, y + 2.6, DragStrip.FINISH_Z + 26.0), Vector3(sx, y + 3.4, DragStrip.FINISH_Z)],
		["braking", Vector3(sx - 3.0, y + 7.0, DragStrip.SAND_Z + 42.0), Vector3(sx, y + 0.5, DragStrip.Z_NORTH)],
		["above", Vector3(sx - 60.0, y + 70.0, sz + 60.0), Vector3(sx, y, sz - 110.0)],
		["road", Vector3(338.0, MapBuilder.height(338.0, 3.0) + 2.2, 3.0), Vector3(DragStrip.SERVICE_X, y + 1.0, 0.0)],
	]
	for v: Array in views:
		if String(v[0]) == "lights":
			DragStrip.set_lights(3, true, [false, false])
			if race:   # show the small race panel as the drivers see it at the green light
				race._apply(RaceNet.EV_STAGE, [Net.my_id(), 0])
				race.phase = RaceNet.RUN
				race._green_ms = Time.get_ticks_msec() - 420
				race._show_dots(3)
				race._hud_step(0.0)
		elif race:
			race._panel.visible = false
		cam.global_position = MapPlan.from_today("dragstrip", v[1])   # --- rh2 seat --- the strip's frame (identity today)
		cam.look_at(MapPlan.from_today("dragstrip", v[2]), Vector3.UP)
		for k in 8:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		main._save_shot(String(v[0]))
	tree.quit()
