class_name CarintShots
extends RefCounted
## carint seat: picture tours. Pictures go to shots/full/carint_<type>_<view>.png.
##   --shot ext_carint                 every car type that has a cabin: door, eye (day, turning, night), passenger, outside
##   --shot ext_carint_bramble+zephyr  only those types
##   --shot ext_carint_play[_<type>]   the REAL path: this player gets into a car, presses V, drives a bend -
##                                     pictures from the game's own camera and one [carint] line with the numbers
##   --shot ext_carint_host            two-PC check, the host: gets into the ranch pickup and drives slow circles
##   --shot ext_carint_friend          two-PC check, the friend who joins LATE: sees the host's hands on the turned
##                                     wheel from the street, rides along as a passenger with the seat view on
##   --shot ext_carint_cost            what the cabins cost at the ranch car park: draws, triangles and time per picture
##                                     for four headings (run it once more with BHR_CARINT_OFF=1 for the "before")
##   --shot ext_carint_test            the rule checks only

const OUT := "res://shots/full/"


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if mode == "carint_test":
		var bad := CarintExt.selftest()
		print("[carint] selftest %s %s" % ["PASS" if bad.is_empty() else "FAIL", str(bad)])
		tree.quit()
		return
	if mode.begins_with("carint_play"):
		await _play(mode.trim_prefix("carint_play").trim_prefix("_"), main, player as Player)
		tree.quit()
		return
	if mode == "carint_cost":
		await _cost(main, player as Player)
		tree.quit()
		return
	if mode == "carint_host":
		await _host(main, player as Player)
		tree.quit()
		return
	if mode == "carint_friend":
		await _friend(main, player as Player)
		tree.quit()
		return
	# `ext_carint_bramble+zephyr+play`: the studio tour of those types, then the real path in the first of them
	# tokens besides car types:  doors = only the open-door picture (of the listed types, or of all);
	# alldoors = after the tour, the open-door picture of every type;  cost = first measure the ranch car park;
	# play = at the end the real path in the first listed type
	var only: PackedStringArray = []
	var then_play := false
	var doors_only := false
	var all_doors := false
	var with_cost := false
	if mode.length() > 7:
		for tok in mode.substr(7).split("+"):
			if tok == "play":
				then_play = true
			elif tok == "doors":
				doors_only = true
			elif tok == "alldoors":
				all_doors = true
			elif tok == "cost":
				with_cost = true
			elif tok != "":
				only.append(tok)
	if with_cost:
		await _cost(main, player as Player)
	await _tour(only, main, player, doors_only)
	if all_doors:
		await _tour(PackedStringArray(), main, player, true)
	if then_play:
		player.visible = true
		await _play(only[0] if not only.is_empty() else "bramble", main, player as Player)
	tree.quit()


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT + "carint_%s.png" % n)
	print("[carint] saved %s draw_calls=%d" % [n, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


static func _frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


# ============================================================================== studio tour
static func _tour(only: PackedStringArray, main: Node, player: Node3D, doors_only: bool = false) -> void:
	var tree := main.get_tree()
	main.ui.visible = false
	player.visible = false
	var cam := Camera3D.new()
	cam.fov = 60
	cam.near = 0.05
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var spot := player.global_position + Vector3(0, 0, -14)
	var who := 0
	var types: Array = Defs.VEHICLES.keys()
	for k: String in CarInterior.meta():   # cabin variants (Grandpa's worn pickup) get their own row
		if (CarInterior.meta()[k] as Dictionary).has("of"):
			types.insert(types.find(String(CarInterior.meta()[k].of)) + 1, k)
	for type: String in types:
		var vt: String = str((CarInterior.meta().get(type, {}) as Dictionary).get("of", type))
		if not CarInterior.has(vt) or (not only.is_empty() and not only.has(type)):
			continue
		Game.minutes = 11.5 * 60.0
		var gy := MapBuilder.height(spot.x, spot.z)
		var xf := Transform3D(Basis(Vector3.UP, 0.5), Vector3(spot.x, gy + 0.6, spot.z))
		var car := Vehicle.new()
		main.world.vehicles_root.add_child(car)
		car.setup("Carint_" + type, vt, Color.WHITE, xf, 0.72)
		if vt != type:
			# a variant: the haul seat's mark on the body (Grandpa's rust) - the cabin swaps by itself
			var mark: Node3D = Toon.model("res://assets/models/full/art/pickup_rust_overlay.glb")
			if mark == null:
				mark = Node3D.new()
			mark.name = CarInterior.WORN_MARK
			car.model.add_child(mark)
			Toon.apply(mark, 0.0)
			await tree.process_frame
			car.set_paint(Color("#7f8c74"))
		var ci: CarInterior = car.interior
		var seats: int = mini(int(Defs.VEHICLES[vt].get("seats", 2)), 2)
		var holders: Array = []
		var rigs: Array = []
		for i in seats:
			var a := Settings.random_appearance()
			a.char = HumanBody.PEOPLE[who % HumanBody.PEOPLE.size()]
			who += 1
			var h := Node3D.new()
			main.world.add_child(h)
			var r := CharacterRig.new()
			r.rotation.y = PI
			h.add_child(r)
			r.build(a)
			if r.human:
				_watch_hands(r.human)   # (so the first, straight-ahead hand sample is there too)
			r.seat_type = vt
			r.car_wheel = ci if i == 0 else null
			r.seat_legroom = ci.legroom(i) if ci else -1.0
			h.visible = false
			holders.append(h)
			rigs.append(r)
		# settle on the wheels, then hold still
		var t := 0.0
		while t < 1.7:
			await tree.physics_frame
			t += main.get_physics_process_delta_time()
			if t > 1.2:
				car.freeze = true
		car.set_physics_process(false)   # (a standing studio car: the tour sets its steering and speed by hand)
		var cx: Transform3D = car.global_transform
		var s0: Transform3D = car.seat_transform(0)
		var local0 := cx.affine_inverse() * s0.origin
		# 0. as it stands parked: the whole cabin is ONE joined mesh here - a look in through the driver's window
		cam.fov = 50
		cam.near = 0.05
		cam.global_position = cx * (local0 + Vector3(-1.75, 0.95, -0.75))
		cam.look_at(cx * (local0 + Vector3(0.15, 0.3, -0.25)), Vector3.UP)
		await _frames(3)
		_save(main, "%s_parked" % type)
		# 1. through the open driver's door (the door trim taken off, the skin cut by the camera)
		var dl := ci.live().find_child("door_l", true, false) as Node3D
		if dl:
			dl.visible = false
		cam.fov = 44
		# (looking straight across the car, so the cut stands upright along the whole door)
		var door_from := local0 + Vector3(-2.7, 0.3, -0.28)
		var door_at := local0 + Vector3(0.45, 0.3, -0.28)
		# the near plane stands where the door trim was: everything of the body on this side of it is cut away
		var inner_x := -(car._half_w * 0.69) if car.has_cabin else -car._half_w * 0.74
		cam.near = maxf((inner_x - door_from.x) * (door_at - door_from).normalized().x, 0.3)
		cam.global_position = cx * door_from
		cam.look_at(cx * door_at, Vector3.UP)
		await _frames(3)
		_save(main, "%s_door" % type)
		if dl:
			dl.visible = true
		cam.near = 0.05
		if doors_only:
			car.queue_free()
			for h in holders:
				(h as Node).queue_free()
			await tree.process_frame
			continue
		# people in
		for h in holders:
			(h as Node3D).visible = true
		ci.show_in_use = true
		ci.seats_changed()
		car._net_v = -cx.basis.z * 19.0
		var gaps: Array = []
		for pass_i in 2:
			car.steer = 0.0 if pass_i == 0 else float(car.def.get("steer", 0.55)) * 0.55
			car._animate_wheels(0.016, true)
			car._plant_wheels()
			for k in 40:
				await tree.process_frame
				for i in rigs.size():
					(holders[i] as Node3D).global_transform = car.seat_transform(i)
					(rigs[i] as CharacterRig).steer = car.steer / maxf(float(car.def.get("steer", 0.55)), 0.1)
					(rigs[i] as CharacterRig).animate(1.0 / 60.0, Vector3.ZERO, true, "drive" if i == 0 else "sit")
			(rigs[0] as CharacterRig).set_first_person(true)
			cam.fov = CockpitCam.SEAT_FOV
			cam.global_position = CockpitCam.eye_point(car, 0, (rigs[0] as CharacterRig).eye_position())
			var rp := CockpitCam.rest_pitch(car, cam.global_position, car.seat_transform(0).basis.orthonormalized(), cam.fov)   # as the game's V view rests
			cam.global_basis = car.seat_transform(0).basis * Basis(Vector3.UP, 0.0 if pass_i == 0 else 0.12) * Basis(Vector3.RIGHT, rp)
			await _frames(3)
			_save(main, "%s_eye_%s" % [type, "day" if pass_i == 0 else "turn"])
			gaps.append(_hand_gap_hb((rigs[0] as CharacterRig).human, ci))
			(rigs[0] as CharacterRig).set_first_person(false)
		# full lock: the hands keep hold and the rim slides through them (the look-down picture shows it)
		car.steer = float(car.def.get("steer", 0.55))
		for k in 40:
			await tree.process_frame
			for i in rigs.size():
				(holders[i] as Node3D).global_transform = car.seat_transform(i)
				(rigs[i] as CharacterRig).steer = 1.0
				(rigs[i] as CharacterRig).animate(1.0 / 60.0, Vector3.ZERO, true, "drive" if i == 0 else "sit")
		await _frames(2)
		gaps.append(_hand_gap_hb((rigs[0] as CharacterRig).human, ci))
		# a look down at the hands and the dials
		(rigs[0] as CharacterRig).set_first_person(true)
		cam.fov = 60
		cam.global_position = CockpitCam.eye_point(car, 0, (rigs[0] as CharacterRig).eye_position())
		cam.global_basis = car.seat_transform(0).basis * Basis(Vector3.RIGHT, -0.62)
		await _frames(3)
		_save(main, "%s_hands" % type)
		(rigs[0] as CharacterRig).set_first_person(false)
		# passenger's view of the driver
		if rigs.size() > 1:
			(rigs[1] as CharacterRig).set_first_person(true)
			cam.fov = CockpitCam.SEAT_FOV
			cam.global_position = CockpitCam.eye_point(car, 1, (rigs[1] as CharacterRig).eye_position())
			cam.global_basis = car.seat_transform(1).basis * Basis(Vector3.UP, 0.55) * Basis(Vector3.RIGHT, -0.22)
			await _frames(3)
			_save(main, "%s_pass" % type)
			(rigs[1] as CharacterRig).set_first_person(false)
		# the driver sitting in it, seen from the street
		cam.fov = 46
		car.steer = 0.0
		var length := maxf(car._length, 3.0)
		var far := maxf(length * 0.8, 3.2)
		cam.global_position = cx * Vector3(-far * 0.78, 1.55, -far * 0.5)
		cam.look_at(cx * Vector3(0, 1.05, local0.z * 0.5), Vector3.UP)
		await _frames(4)
		_save(main, "%s_out" % type)
		cam.global_position = cx * Vector3(-far * 0.9, 1.35, local0.z + 0.1)
		cam.look_at(cx * Vector3(0, 1.1, local0.z), Vector3.UP)
		await _frames(3)
		_save(main, "%s_side" % type)
		# night: lights on, the dials glow, the roof lamp just came on
		Game.minutes = 22.5 * 60.0
		car.lights_on = true
		car.lamp_bits = 2
		ci.seats_changed()
		for k in 20:
			await tree.process_frame
			for i in rigs.size():
				(holders[i] as Node3D).global_transform = car.seat_transform(i)
				(rigs[i] as CharacterRig).animate(1.0 / 60.0, Vector3.ZERO, true, "drive" if i == 0 else "sit")
		(rigs[0] as CharacterRig).set_first_person(true)
		cam.fov = CockpitCam.SEAT_FOV
		cam.global_position = CockpitCam.eye_point(car, 0, (rigs[0] as CharacterRig).eye_position())
		cam.global_basis = car.seat_transform(0).basis * Basis(Vector3.RIGHT, CockpitCam.rest_pitch(car, cam.global_position, car.seat_transform(0).basis.orthonormalized(), cam.fov))
		await _frames(4)
		_save(main, "%s_eye_night" % type)
		(rigs[0] as CharacterRig).set_first_person(false)
		cam.fov = 46
		cam.global_position = cx * Vector3(-far * 0.78, 1.55, -far * 0.5)
		cam.look_at(cx * Vector3(0, 1.05, local0.z * 0.5), Vector3.UP)
		await _frames(3)
		_save(main, "%s_out_night" % type)
		print("[carint] %s: hands off the rim (m) straight / half turn / full lock: %s" % [type, str(gaps.map(func(g: float) -> String: return "%.3f" % g))])
		for i in rigs.size():   # where each rider's hip joints really are, against the seat point (vehicle space)
			var hb: HumanBody = (rigs[i] as CharacterRig).human
			if hb and hb.bones.has("thigh_l") and hb.bones.has("thigh_r"):
				var hips := hb.skel.global_transform * ((hb.skel.get_bone_global_pose(int(hb.bones.thigh_l)).origin + hb.skel.get_bone_global_pose(int(hb.bones.thigh_r)).origin) * 0.5)
				print("[carint] %s: rider %d hips at %s, seat point %s (vehicle space)" % [type, i, str((car.global_transform.affine_inverse() * hips).snapped(Vector3.ONE * 0.01)),
					str((car.global_transform.affine_inverse() * car.seat_transform(i).origin).snapped(Vector3.ONE * 0.01))])
		print("[carint] %s: wheel r=%.3f turn=%.2f rad, legroom %.2f m, seat-view rest pitch %.2f rad, parts %s" % [type, ci.wheel_r, ci.wheel_turn(), ci.legroom(0),
			CockpitCam.rest_pitch(car, CockpitCam.eye_point(car, 0, (rigs[0] as CharacterRig).eye_position()), car.seat_transform(0).basis.orthonormalized(), CockpitCam.SEAT_FOV), str(ci.info.get("parts", []))])
		for h in holders:
			(h as Node).queue_free()
		car.queue_free()
		await tree.process_frame
	Game.minutes = 11.5 * 60.0
	cam.queue_free()
	print("[carint] tour done")


# ============================================================================== the real path
static func _play(type: String, main: Node, p: Player) -> void:
	var tree := main.get_tree()
	if type == "":
		type = "bramble"
	main.ui.visible = false
	Game.minutes = 12.0 * 60.0
	p.camera.current = true   # the game's own camera: these pictures are what the player sees
	# a fresh car of that type on the open ground in front of the player, through the host's own book
	var spot := p.global_position + Vector3(6, 0, -10)
	var gy := MapBuilder.height(spot.x, spot.z)
	var vname := "CarintPlay"
	var car := Vehicle.new()
	main.world.vehicles_root.add_child(car)
	car.setup(vname, type, Color.WHITE, Transform3D(Basis(Vector3.UP, 0.0), Vector3(spot.x, gy + 0.6, spot.z)), 0.6)
	Game.vehicles.append({"name": vname, "type": type, "color": "#ffffff", "fuel": 0.6, "x": spot.x, "y": gy + 0.6, "z": spot.z, "yaw": 0.0})
	await tree.create_timer(1.5).timeout
	p.global_position = car.global_position + Vector3(-2.2, 0.3, 0)
	await tree.create_timer(0.3).timeout
	Game.request("enter_vehicle", [vname])
	await tree.create_timer(0.8).timeout
	var seated := p.seat_vehicle == car
	p.first_person = true
	p.rig.set_first_person(true)
	await tree.create_timer(0.6).timeout
	await _frames(2)
	_save(main, "play_%s_seat" % type)
	car.test_input = {"t": 1.0}
	await tree.create_timer(2.6).timeout
	await _frames(1)
	_save(main, "play_%s_go" % type)
	car.test_input = {"t": 0.6, "s": 1.0}
	await tree.create_timer(1.1).timeout
	await _frames(1)
	_save(main, "play_%s_left" % type)
	var ci: CarInterior = car.interior
	var turn_l := ci.wheel_turn() if ci else 0.0
	var cam_rel := (p.camera.global_transform.basis.z).dot(car.global_transform.basis.z)
	# glance over the right shoulder with the mouse, the car keeps turning under the view
	CockpitCam.look(p, Vector2(480.0, 40.0))
	await tree.create_timer(0.5).timeout
	await _frames(1)
	_save(main, "play_%s_glance" % type)
	var yaw_glance := CockpitCam.yaw
	car.test_input = {"b": 1.0}
	await tree.create_timer(1.6).timeout
	car.test_input = {"t": 0.0}
	# chase view and back: V
	p.first_person = false
	p.rig.set_first_person(false)
	await tree.create_timer(1.2).timeout
	await _frames(1)
	_save(main, "play_%s_chase" % type)
	print("[carint] play %s: seated=%s cockpit_was_active=%s wheel_turn_left=%.2f rad camera_rides_with_car=%.2f glance_yaw=%.2f process_on=%s" % [
		type, str(seated), str(turn_l != 0.0), turn_l, cam_rel, yaw_glance, str(ci.is_processing() if ci else false)])
	car.test_input = {}
	Game.request("exit_vehicle", [vname])
	await tree.create_timer(2.6).timeout
	print("[carint] play %s: after getting out: interior process_on=%s (must be false), resting=%s" % [type, str(ci.is_processing() if ci else false), str(car.resting)])


# ============================================================================== two PCs
const NET_CAR := "CarintNet"
const NET_SPOT := Vector3(-150.0, 0.0, -20.0)   # open snow east of the ranch yard


static var _hands: Dictionary = {}   # HumanBody instance id -> [left, right] wrists as finally posed (world)


## The wrists as the skeleton finally shows them: read when the skeleton has run its modifiers (the arm and hand
## adjustment). Read at any other time the skeleton reports the clip's pose without them - that was the 0.6 m.
static func _watch_hands(hb: HumanBody) -> void:
	var id := hb.get_instance_id()
	if _hands.has(id) or hb.skel == null:
		return
	_hands[id] = []
	var sk: Skeleton3D = hb.skel
	sk.skeleton_updated.connect(func() -> void:
		if not is_instance_valid(hb) or not is_instance_valid(sk):
			return
		var out: Array = []
		for bn: String in ["hand_l", "hand_r"]:
			if hb.bones.has(bn):
				out.append(sk.global_transform * sk.get_bone_global_pose(int(hb.bones[bn])).origin)
		_hands[id] = out)


static func _hand_gap(pl: Player, ci: CarInterior) -> float:
	# how far the driver's hands are from the rim spots they should hold (metres, the worse hand)
	if pl == null or pl.rig == null:
		return -1.0
	return _hand_gap_hb(pl.rig.human, ci)


static func _hand_gap_hb(hb: HumanBody, ci: CarInterior) -> float:
	if hb == null or ci == null or ci.wheel == null:
		return -1.0
	_watch_hands(hb)
	var got: Array = _hands.get(hb.get_instance_id(), [])
	if got.size() < 2:
		return -1.0
	var worst := 0.0
	for side in 2:
		worst = maxf(worst, (got[side] as Vector3).distance_to(ci.grip_point(side)))
	return worst


static func _host(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	Game.minutes = 12.0 * 60.0
	var spot := NET_SPOT
	spot.y = MapBuilder.height(spot.x, spot.z) + 0.6
	# a pickup of the ranch's own book, so a late joiner gets it like any other car
	Game.vehicles.append({"name": NET_CAR, "type": "bramble", "color": "#ffffff", "fuel": 0.8, "x": spot.x, "y": spot.y, "z": spot.z, "yaw": 0.0})
	var car := Vehicle.new()
	main.world.vehicles_root.add_child(car)
	car.setup(NET_CAR, "bramble", Color.WHITE, Transform3D(Basis.IDENTITY, spot), 0.8)
	await tree.create_timer(1.5).timeout
	p.global_position = car.global_position + Vector3(-2.2, 0.3, 0)
	await tree.create_timer(0.3).timeout
	Game.request("enter_vehicle", [NET_CAR])
	await tree.create_timer(0.8).timeout
	p.first_person = true
	p.rig.set_first_person(true)
	print("[carint] HOST seated=%s in %s, driving circles" % [str(p.seat_vehicle == car), NET_CAR])
	car.test_input = {"t": 0.22, "s": 1.0}
	var t := 0.0
	var shot := false
	var friend_came := false
	while t < 1300.0:   # (the friend may wait long in the queue for its turn on a busy PC)
		await tree.create_timer(0.5).timeout
		t += 0.5
		if Net.players.size() > 1:
			friend_came = true
		elif friend_came:
			break   # the friend has come and gone: done
		if not shot and t > 6.0:
			shot = true
			await _frames(1)
			_save(main, "net_host_eye")
		if int(t * 2.0) % 20 == 0:
			print("[carint] HOST t=%.0f players=%d speed=%.1f turn=%.2f hand_gap=%.3f riders=%s" % [t, Net.players.size(), car.linear_velocity.length(), car.interior.wheel_turn(),
				_hand_gap(p, car.interior), str(Game.seats.get(NET_CAR, []))])
	print("[carint] HOST END")


static func _friend(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	main.ui.visible = false
	await tree.create_timer(4.0).timeout
	var car: Vehicle = main.world.get_vehicle(NET_CAR)
	var ok := car != null and car.interior != null
	print("[carint] FRIEND joined late: car there=%s driver=%d" % [str(car != null), Game.driver_of(NET_CAR)])
	if not ok:
		print("[carint] FRIEND FAIL no car")
		return
	var ci: CarInterior = car.interior
	var host: Player = null
	for q in tree.get_nodes_in_group("players"):
		if (q as Player).peer_id == Game.driver_of(NET_CAR):
			host = q as Player
	# from the street: a camera that rides beside the driver's window
	var cam := Camera3D.new()
	cam.fov = 50
	cam.near = 0.05
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	p.global_position = car.global_position + Vector3(0, 0.5, 9.0)
	var worst_gap := 0.0
	var gap_n := 0
	var turn_seen := 0.0
	var parts_seen := false
	for k in 150:
		await tree.process_frame
		var cx := car.global_transform
		cam.global_position = cx * Vector3(-2.3, 1.7, -1.5)
		cam.look_at(cx * Vector3(-0.3, 1.15, -0.45), Vector3.UP)
		if k > 60:
			var g := _hand_gap(host, ci)
			if g >= 0.0:
				worst_gap = maxf(worst_gap, g)
				gap_n += 1
			turn_seen = maxf(turn_seen, absf(ci.wheel_turn()))
			parts_seen = parts_seen or ci.wheel != null
		if k == 120:
			await _frames(1)
			_save(main, "net_friend_street")
	print("[carint] FRIEND sees: cabin in parts=%s wheel turned %.2f rad, host hands off the rim by at most %.3f m, host rig holds the car's wheel=%s" % [
		str(parts_seen), turn_seen, worst_gap, str(host != null and host.rig.car_wheel == ci)])
	# ride along: get in as a passenger, seat view
	p.global_position = car.global_position + Vector3(1.5, 0.4, 0.5)
	await tree.create_timer(0.4).timeout
	Game.request("enter_vehicle", [NET_CAR])
	var waited := 0.0
	while p.seat_vehicle != car and waited < 4.0:
		await tree.create_timer(0.2).timeout
		waited += 0.2
		if p.seat_vehicle != car:
			p.global_position = car.global_position + Vector3(1.5, 0.4, 0.5)
			Game.request("enter_vehicle", [NET_CAR])
	print("[carint] FRIEND rides: seated=%s seat=%d" % [str(p.seat_vehicle == car), p.seat_index])
	p.camera.current = true
	p.first_person = true
	p.rig.set_first_person(true)
	await tree.create_timer(1.0).timeout
	CockpitCam.look(p, Vector2(-330.0, 60.0))   # look across at the driver
	await tree.create_timer(0.8).timeout
	await _frames(1)
	_save(main, "net_friend_pass")
	var rides := (p.camera.global_transform.basis.z).dot(car.global_transform.basis.z)
	print("[carint] FRIEND passenger view: cockpit=%s yaw=%.2f camera in the car=%.2f m from own seat" % [str(CockpitCam.active), CockpitCam.yaw,
		p.camera.global_position.distance_to(car.seat_transform(p.seat_index).origin)])
	Game.request("exit_vehicle", [NET_CAR])
	await tree.create_timer(1.5).timeout
	print("[carint] FRIEND DONE fails=%d" % [0 if (parts_seen and turn_seen > 0.5 and gap_n > 10 and worst_gap < 0.12 and rides == rides) else 1])


# ============================================================================== cost at the ranch
static func _cost(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	main.ui.visible = false
	Game.minutes = 12.0 * 60.0
	await tree.create_timer(3.0).timeout
	# the parked cars of a new game
	var mid := Vector3.ZERO
	var n := 0
	var with_cabin := 0
	var nodes := 0
	# the cars parked at the ranch (round the player's start); cars parked elsewhere on the map are left out
	var park: Array = []
	for v: Dictionary in Game.vehicles:
		var car: Vehicle = main.world.get_vehicle(String(v.name))
		if car != null and car.global_position.distance_to(p.global_position) < 90.0:
			park.append(car)
	for car: Vehicle in park:
		mid += car.global_position
		n += 1
		if car.interior != null:
			with_cabin += 1
		var room := car.model.get_node_or_null("Cabin")
		if room:
			nodes += _count(room)
	if n == 0:
		print("[carint] COST no cars")
		return
	mid /= float(n)
	var far := 0.0
	var resting := 0
	for car: Vehicle in park:
		far = maxf(far, car.global_position.distance_to(mid))
		if car.resting:
			resting += 1
	print("[carint] COST %s: %d cars round (%.0f, %.0f), farthest %.0f m from the middle, %d with a modelled cabin, %d resting, %d cabin nodes in all, %d cabins in parts" % [
		"cabins OFF (as before)" if OS.get_environment("BHR_CARINT_OFF") == "1" else "cabins ON", n, mid.x, mid.z, far, with_cabin, resting, nodes, CarInterior.live_count])
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 750
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var home := p.global_position
	p.global_position = Vector3(mid.x, MapBuilder.height(mid.x, mid.z) + 0.3, mid.z) + Vector3(far + 14.0, 0, 0)
	var sum_ms := 0.0
	var sum_draws := 0
	var sum_tris := 0
	for h in 4:
		var ang := TAU * float(h) / 4.0 + 0.4
		var from := mid + Vector3(cos(ang), 0.0, sin(ang)) * (far * 0.55 + 6.0)
		from.y = MapBuilder.height(from.x, from.z) + 1.7
		cam.global_position = from
		cam.look_at(mid + Vector3(0, 0.9, 0), Vector3.UP)
		for i in 40:
			await tree.process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 150
		var draws := 0
		var tris := 0
		for i in frames:
			await tree.process_frame
			draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			tris += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
		sum_ms += ms
		sum_draws += draws / frames
		sum_tris += tris / frames
		print("[carint] COST heading %d: %.2f ms a picture (%.0f a second), %d draws, %d k triangles" % [h, ms, 1000.0 / ms, draws / frames, tris / frames / 1000])
		if h == 0:
			await _frames(1)
			_save(main, "cost_%s" % ("off" if OS.get_environment("BHR_CARINT_OFF") == "1" else "on"))
	print("[carint] COST average of 4 headings: %.2f ms a picture, %d draws, %d k triangles" % [sum_ms / 4.0, sum_draws / 4, sum_tris / 4 / 1000])
	p.global_position = home
	cam.queue_free()
	await tree.process_frame


static func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c
