class_name PlaneTour
extends RefCounted
## Picture tour of the planes seat: `-- --host --new --nosave --shot ext_planes` (all aircraft) or
## `--shot ext_planes_<type>`. Pictures: shots/full/planes_<type>_<nn>_<what>.png. The aircraft is flown by the
## same flying code a player uses (the keys are pressed by test_input), from take-off to a tipped landing.

const OUT := "res://shots/full/"
const LAKE := Vector2(-300.0, 356.0)
const TOWN := Vector2(176.0, 42.0)


static func _cam(main: Node) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 2000.0
	cam.fov = 50.0
	(main.world as Node3D).add_child(cam)
	main._attach_fx(cam)
	return cam


static func _save(main: Node, name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	main.get_viewport().get_texture().get_image().save_png("%s%s.png" % [OUT, name])
	print("[planes] picture shots/full/%s.png" % name)


static func _ground(world: Node3D, x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -50.0, z), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else MapBuilder.height(x, z)


static func _wait(tree: SceneTree, secs: float) -> void:
	await tree.create_timer(secs).timeout


static func spawn(main: Node, type: String, pos: Vector3, yaw: float) -> Aircraft:
	var v := Game._add_vehicle(type, "#ffffff", pos, yaw)
	if Net.is_online():
		Game._spawn_vehicle.rpc(v)
	Game.vehicles_changed.emit()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	return main.world.get_vehicle(String(v.name)) as Aircraft


## The outside camera: `side` metres to the plane's right, `back` behind, `up` above, looking at the plane.
static func _eye(cam: Camera3D, pl: Aircraft, side: float, back: float, up: float, fov: float = 50.0, aim_up: float = 1.3) -> void:
	var b := pl.global_transform.basis.orthonormalized()
	var flat_f := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var flat_r := Vector3(flat_f.z * -1.0, 0.0, flat_f.x)
	var at := pl.global_position + Vector3(0, aim_up, 0)
	cam.global_position = at + flat_r * side - flat_f * back + Vector3(0, up, 0)
	cam.look_at(at, Vector3.UP)
	cam.fov = fov
	cam.current = true


static func _hud(main: Node, on: bool) -> void:
	var ctl := (main.world as Node3D).get_node_or_null("PlaneCtl") as PlaneCtl
	if ctl and ctl.hud:
		ctl.hud.visible = on


static func run(mode: String, main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var only := mode.trim_prefix("planes").trim_prefix("_")
	Game.minutes = 11.5 * 60.0
	PlaneHud.force_card = true
	var cam := _cam(main)
	if Northwind.on():
		# the new map: every aircraft stands on Northwind's apron and flies from runway 09
		stand = Northwind.stand(5).origin
		stand_yaw = PI
	else:
		await _kit(main, cam)
	for type: String in PlanesExt.types():
		if only != "" and type != only:
			continue
		await _one(tree, main, p, cam, type)
	PlaneHud.force_card = false


## The airfield kit set down round the frozen lake: an ice strip, a hangar on the shore, a stand, a pump,
## a windsock. (The real airport comes with the new map; this is the kit's show-piece and the tour's field.)
static var stand := Vector3.ZERO
static var stand_yaw := 0.0


static func _kit(main: Node, cam: Camera3D) -> void:
	var world := main.world as Node3D
	var ice := _ground(world, LAKE.x, LAKE.y)
	# everything stands on the lake ice (the only truly flat ground here): the hangar at the west end with its
	# door to the east, the strip from its apron to the east end, the stand on the apron
	AirfieldKit.runway(world, Vector3(LAKE.x - 51.4, ice, LAKE.y), -PI * 0.5, 115.0, 16.0, "snow")
	AirfieldKit.hangar(world, Vector3(LAKE.x - 52.0, ice, LAKE.y), -PI * 0.5, 17.0, 15.0, Color("#e7d9bd"), Color("#a8443a"), "LAKESIDE HANGAR")
	stand = Vector3(LAKE.x - 24.0, ice + 0.12, LAKE.y)   # clear of the lake's own warming hut
	stand_yaw = -PI * 0.5
	AirfieldKit.parking(world, stand, stand_yaw, 1)
	AirfieldKit.fuel(world, Vector3(LAKE.x - 49.0, ice, LAKE.y - 13.2), -PI * 0.5)
	AirfieldKit.windsock(world, Vector3(LAKE.x - 36.0, ice, LAKE.y + 12.5), -PI * 0.5)
	await _wait(main.get_tree(), 0.5)
	print("[planes] kit on the lake ice at height %.2f" % ice)
	cam.global_position = Vector3(LAKE.x - 6.0, ice + 15.0, LAKE.y + 34.0)
	cam.look_at(Vector3(LAKE.x - 40.0, ice + 2.0, LAKE.y - 2.0), Vector3.UP)
	cam.fov = 52.0
	cam.current = true
	await _save(main, "planes_kit_01_overview")
	cam.global_position = Vector3(LAKE.x - 22.0, ice + 3.0, LAKE.y + 9.0)
	cam.look_at(Vector3(LAKE.x - 52.0, ice + 3.2, LAKE.y), Vector3.UP)
	cam.fov = 50.0
	await _save(main, "planes_kit_02_hangar")
	cam.global_position = Vector3(LAKE.x - 28.0, ice + 2.4, LAKE.y + 3.0)
	cam.look_at(Vector3(LAKE.x - 36.0, ice + 3.6, LAKE.y + 12.5), Vector3.UP)
	await _save(main, "planes_kit_03_windsock")
	cam.global_position = Vector3(LAKE.x - 43.0, ice + 1.8, LAKE.y - 7.5)
	cam.look_at(Vector3(LAKE.x - 49.0, ice + 1.0, LAKE.y - 13.2), Vector3.UP)
	await _save(main, "planes_kit_04_pump")
	cam.global_position = Vector3(LAKE.x + 68.0, ice + 2.6, LAKE.y + 3.0)
	cam.look_at(Vector3(LAKE.x - 40.0, ice + 1.5, LAKE.y), Vector3.UP)
	cam.fov = 38.0
	await _save(main, "planes_kit_05_ice_strip")


## The player's own chase picture: the view as it is with a resting mouse (straight behind, a little above).
static func _chase(p: Player, pl: Aircraft) -> void:
	p.first_person = false
	p.rig.set_first_person(false)
	p._yaw = PlaneCam._heading(pl.global_transform.basis)
	p._pitch = PlaneCam.CHASE_PITCH + asin(clampf(-pl.global_transform.basis.z.y, -1.0, 1.0)) * 0.55
	p.camera.current = true


static func _one(tree: SceneTree, main: Node, p: Player, cam: Camera3D, type: String) -> void:
	var world := main.world as Node3D
	var tag := "planes_%s" % type
	var nw := Northwind.on()
	var ice := Northwind.field_y() if nw else _ground(world, LAKE.x, LAKE.y)
	# the bush plane flies from the lake strip; the bigger two need more room and use the long flat dragway shelf
	var big := float(((Defs.VEHICLES[type] as Dictionary).plane as Dictionary).vs) > 16.0
	var run_yaw := 0.0 if big else -PI * 0.5
	var run_from := Vector3(LAKE.x - 41.0, ice + 0.6, LAKE.y)
	if big:
		run_from = Vector3(DragStrip.STRIP_X, _ground(world, DragStrip.STRIP_X, 150.0) + 0.6, 196.0)
	var town := TOWN
	if nw:
		run_yaw = -PI * 0.5
		run_from = (Northwind.runway()[0] as Vector3) + Vector3(40.0, 0.6, 0.0)
		town = Vector2(1382.0, -250.0)
	var run_fwd := Basis(Vector3.UP, run_yaw) * Vector3.FORWARD
	# ---- parked on the frozen lake, four sides and a hero picture
	var park := stand + Vector3(0, 0.5, 0)
	if nw:
		park = Northwind.stand(9).origin + Vector3(0, 0.5, 0)
	var pl := await spawn(main, type, park, stand_yaw)
	if pl == null:
		print("[planes] FAIL: no aircraft node for ", type)
		return
	p.global_position = park + Vector3(14.0, 0.3, 20.0)
	await _wait(tree, 3.0)
	print("[planes] %s parked: pitch %.1f deg, resting=%s, y above ice %.2f" % [type, rad_to_deg(asin(-pl.global_transform.basis.z.y)), str(pl.resting), pl.global_position.y - ice])
	_eye(cam, pl, 0.0, -12.0, 1.2)
	await _save(main, tag + "_01_front")
	_eye(cam, pl, -13.0, 0.0, 1.0)
	await _save(main, tag + "_02_left")
	_eye(cam, pl, 0.0, 12.5, 1.6)
	await _save(main, tag + "_03_back")
	_eye(cam, pl, 13.0, 0.0, 1.0)
	await _save(main, tag + "_04_right")
	_eye(cam, pl, 6.5, -9.0, 1.4, 42.0)
	await _save(main, tag + "_05_hero")
	_eye(cam, pl, -5.0, 7.0, 4.5, 46.0)
	await _save(main, tag + "_06_above")
	# ---- the pilot gets in: door, key card, cockpit
	p.global_position = pl.global_position + pl.global_transform.basis.x * -2.2
	await _wait(tree, 0.3)
	Game.request("enter_vehicle", [String(pl.name)])
	await _wait(tree, 0.45)
	_eye(cam, pl, -5.5, -4.5, 0.9, 40.0)
	await _save(main, tag + "_07_door_open")
	await _wait(tree, 1.6)
	print("[planes] %s pilot seated: %s (seat %d), driver=%d" % [type, str(p.seat_vehicle == pl), p.seat_index, Game.driver_of(String(pl.name))])
	main.ui.visible = true
	_chase(p, pl)
	await _wait(tree, 1.0)
	await _save(main, tag + "_08_chase_keys")
	p.first_person = true
	p.rig.set_first_person(true)
	await _wait(tree, 0.6)
	await _save(main, tag + "_09_cockpit_ground")
	p.first_person = false
	p.rig.set_first_person(false)
	PlaneHud.force_card = false
	var ctl := world.get_node_or_null("PlaneCtl") as PlaneCtl
	if ctl and ctl.hud:
		ctl.hud._fold()
	# ---- take-off along the lake, to the east
	await PlaneCheck.put(tree, pl, run_from, run_yaw, pl.ground_pitch(), 0.0)
	pl.test_input = {"thr": 0.0}
	await _wait(tree, 1.5)
	pl.test_input = {"thr": 1.0}
	var x0 := pl.global_position
	var t := 0.0
	var shot_roll := false
	var shot_hint := false
	var pulled := false
	while t < 30.0 and pl.agl < 3.0:
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if not shot_roll and pl.air_speed > pl.fp.vs * 0.75:
			shot_roll = true
			_hud(main, false)
			_eye(cam, pl, 14.0, -4.0, 0.4, 44.0)
			await _save(main, tag + "_10_takeoff_run")
			_hud(main, true)
		if not shot_hint and pl.hint.begins_with("Hold SPACE"):
			shot_hint = true
			_chase(p, pl)
			await tree.process_frame
			await tree.process_frame
			await _save(main, tag + "_11_liftoff_hint")
		if not pulled and (pl.hint.begins_with("Hold SPACE") or pl.air_speed > pl.fp.vs * 1.15):
			pulled = true
			pl.test_input = {"thr": 1.0, "pitch": 1.0}
	print("[planes] %s tour take-off: off the ground after %.0f m, %.1f s (in the air: %s)" % [type, Vector2(pl.global_position.x - x0.x, pl.global_position.z - x0.z).length(), t, str(pl.airborne)])
	_hud(main, false)
	_eye(cam, pl, 13.0, -9.0, -0.6, 44.0)
	await _save(main, tag + "_12_liftoff")
	_hud(main, true)
	await _wait(tree, 4.0)
	_chase(p, pl)
	await tree.process_frame
	await tree.process_frame
	await _save(main, tag + "_13_climb_chase")
	# ---- a banked turn over the town
	var town_y := _ground(world, town.x, town.y)
	await PlaneCheck.put(tree, pl, Vector3(town.x - 120.0, town_y + 70.0, town.y + 60.0), -PI * 0.5, 0.0, PlaneRules.top_speed(pl.mass, pl.fp) * 0.85)
	pl.test_input = {"thr": 0.8, "roll": -1.0}
	await _wait(tree, 4.0)
	_chase(p, pl)
	await _wait(tree, 0.4)
	await _save(main, tag + "_14_bank_chase")
	_hud(main, false)
	_eye(cam, pl, -9.0, 10.0, 5.0, 52.0, 0.5)
	await _save(main, tag + "_15_bank_over_town")
	_eye(cam, pl, 10.0, -12.0, 3.0, 40.0, 1.0)
	await _save(main, tag + "_16_bank_front")
	_hud(main, true)
	p.first_person = true
	p.rig.set_first_person(true)
	p.camera.current = true
	await _wait(tree, 0.5)
	await _save(main, tag + "_17_bank_cockpit")
	p.first_person = false
	p.rig.set_first_person(false)
	print("[planes] %s in the turn: bank %.0f deg, %.0f km/h, %.0f m up, climb %.1f m/s" % [type, rad_to_deg(pl.bank), pl.air_speed * 3.6, pl.agl, pl.climb])
	# ---- landing on the frozen lake, engine off, hands off
	var before := pl.landings
	await PlaneCheck.put(tree, pl, run_from + run_fwd * 7.0 + Vector3(0, 4.9, 0), run_yaw, 0.05, float(pl.fp.vs) * 1.25)
	pl.test_input = {"thr": 0.0}
	await _wait(tree, 0.5)
	_chase(p, pl)
	await tree.process_frame
	await tree.process_frame
	await _save(main, tag + "_18_approach_chase")
	t = 0.0
	while pl.landings == before and t < 30.0:
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	_hud(main, false)
	await _wait(tree, 0.1)
	_eye(cam, pl, 12.0, -7.0, 0.5, 44.0, 0.8)
	await _save(main, tag + "_19_touchdown_puff")
	print("[planes] %s tour landing: %s" % [type, str(pl.last_landing)])
	pl.test_input = {"thr": 0.0, "b": 1.0}
	await _wait(tree, 5.0)
	_eye(cam, pl, 9.0, -8.0, 1.0, 44.0)
	await _save(main, tag + "_20_landed")
	# ---- a bad arrival: tipped on its nose, nobody hurt, R puts it back
	_hud(main, true)
	await PlaneCheck.put(tree, pl, run_from + run_fwd * 5.0 + Vector3(0, 25.4, 0), run_yaw, -0.3, float(pl.fp.vs) * 1.9)
	pl.test_input = {"thr": 0.6, "pitch": -1.0}
	t = 0.0
	while not pl.stuck and pl._crash_t <= 0.0 and t < 20.0:
		await tree.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	_hud(main, false)
	await _wait(tree, 0.12)
	_eye(cam, pl, 11.0, -8.0, 0.8, 46.0, 0.8)
	await _save(main, tag + "_21_tipping_puff")
	await _wait(tree, 4.0)
	_eye(cam, pl, 9.0, -7.0, 1.0, 44.0)
	await _save(main, tag + "_22_tipped")
	_hud(main, true)
	_chase(p, pl)
	await _wait(tree, 0.6)
	await _save(main, tag + "_23_tipped_hint")
	print("[planes] %s tipped: stuck=%s pitch %.0f deg prompt='%s'" % [type, str(pl.stuck), rad_to_deg(pl.pitch), pl.driver_prompt()])
	await tree.physics_frame
	pl._flip_back()
	pl.test_input = {"thr": 0.0}
	await _wait(tree, 2.5)
	_hud(main, false)
	_eye(cam, pl, 9.0, -7.0, 1.0, 44.0)
	await _save(main, tag + "_24_put_back")
	# ---- out again (on the new map it goes back to an apron stand, off the runway, for the next one)
	if Northwind.on():
		var st := Northwind.stand(5 + maxi(PlanesExt.types().find(type), 0))
		await PlaneCheck.put(tree, pl, st.origin + Vector3(0, 0.5, 0), PI, pl.ground_pitch(), 0.0)
		await _wait(tree, 1.0)
	pl.test_input = {}
	main.ui.visible = false
	Game.request("exit_vehicle", [String(pl.name)])
	await _wait(tree, 1.0)
	print("[planes] %s tour done; player out: %s" % [type, str(p.seat_vehicle == null)])
