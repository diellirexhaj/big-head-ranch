class_name FarmShots
extends RefCounted
## Farm seat: pictures and played-through checks.
##   --shot ext_farm          host alone: the milking strip (milking_1..4) and one look from outside
##   --shot ext_farm_test     rule checks (FarmExt.selftest), prints [farm] SELFTEST PASS / FAIL
##   --shot ext_farm_host     host of the two-player check: makes a cow ready, waits, watches the friend
##   --shot ext_farm_friend   the joined friend milks (and plants) by hand; both sides print what they hold


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode.begins_with("farm_hens") or mode.begins_with("farm_big"):      # the animals of the full version: scripts/ext/farm/farm_tour.gd
		await FarmTour.run(mode, main, player)
		tree.quit()
		return
	if mode == "farm_test":
		var fails := FarmExt.selftest()
		if fails.is_empty():
			print("[farm] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[farm] SELFTEST FAIL: ", f)
		tree.quit()
		return
	var world: Node3D = main.world
	var ctl := world.get_node_or_null("FarmCtl") as FarmCtl
	var p := player as Player
	if ctl == null or p == null:
		print("[farm] SHOT FAIL: no FarmCtl or no player")
		tree.quit()
		return
	if mode == "farm_host":
		await _host(main, ctl, p)
	elif mode == "farm_friend":
		await _friend(main, ctl, p)
	else:
		await _strip(main, ctl, p)
	tree.quit()


## Host only: a grown cow that is ready, in a fed pen. Returns her id (or -1).
static func ready_cow() -> int:
	var a: Dictionary = {}
	for x: Dictionary in Game.animals:
		if String(x.get("type", "")) == "cow" and not Game.is_baby(x):
			a = x
			break
	if a.is_empty():
		a = Game._add_animal("cow")
	a["ready"] = true
	Game.troughs[Game.pen_of("cow")] = Game.abs_hours() + 48.0
	Game._mark("animals")
	return int(a.get("id", -1))


static func _stand_by(p: Player, cow: Animal) -> void:
	p.global_position = cow.global_position + cow.global_transform.basis.x * 1.5 + Vector3(0, 0.4, 0)


static func _outside_cam(main: Node, world: Node3D, cow: Animal, side: float) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	main._attach_fx(cam)
	var f := FarmMilk.frame_of(cow, side)
	cam.global_position = f * Vector3(2.1, 1.45, 1.7)
	cam.look_at(f * Vector3(0.45, 0.55, 0.1))
	return cam


static func _strip(main: Node, ctl: FarmCtl, p: Player) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	Game.minutes = 11.0 * 60.0
	var id := ready_cow()
	await tree.create_timer(1.5).timeout
	var cow := ctl.cow_node(id)
	if cow == null:
		print("[farm] SHOT FAIL: no cow node")
		return
	_stand_by(p, cow)
	await tree.create_timer(0.8).timeout
	var milk0 := int(Game.inventory.get("milk", 0))
	ctl.start("milk", id)
	await tree.create_timer(0.3).timeout
	var m := ctl.session as FarmMilk
	if m == null:
		print("[farm] SHOT FAIL: the milking did not start")
		return
	m.auto = false
	await tree.create_timer(1.2).timeout
	main._save_shot("milking_1")
	# a calm rhythm: catch a stream in the air
	for i in 6:
		m.squeeze(i % 2)
		await tree.create_timer(0.5).timeout
	m.squeeze(0)
	await tree.create_timer(0.17).timeout
	main._save_shot("milking_2")
	await tree.create_timer(0.4).timeout
	# seen from outside while she is still being milked
	var oc := _outside_cam(main, world, cow, m.sx)
	var was_rig: bool = p.rig.visible
	p.rig.visible = true
	oc.make_current()
	await tree.create_timer(0.3).timeout
	main._save_shot("milking_outside")
	p.rig.visible = was_rig
	m.cam.make_current()
	oc.queue_free()
	await tree.create_timer(0.2).timeout
	# rushing: she gets restless and kicks the bucket
	for i in 14:
		if m.kicks > 0:
			break
		m.squeeze(i % 2)
		await tree.create_timer(0.12).timeout
	await tree.create_timer(0.22).timeout
	main._save_shot("milking_3")
	await tree.create_timer(1.6).timeout
	# calm again until the bucket is full
	var guard := 0
	while is_instance_valid(m) and not m.finished and guard < 60:
		guard += 1
		m.squeeze(1 - m._last_hand if m._last_hand >= 0 else 0)
		await tree.create_timer(0.5).timeout
	await tree.create_timer(0.5).timeout
	main._save_shot("milking_4")
	await tree.create_timer(2.2).timeout
	print("[farm] strip: milk %d -> %d, session over: %s, player state %s, claims %s" % [milk0, int(Game.inventory.get("milk", 0)), str(ctl.session == null), p.state, str(FarmExt.milk)])
	await tree.create_timer(0.4).timeout
	main._save_shot("milking_after")


static func _host(main: Node, ctl: FarmCtl, p: Player) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	Game.minutes = 11.0 * 60.0
	var id := ready_cow()
	var shot_done := false
	var t := 0.0
	var idle := 0.0
	while t < 110.0:
		await tree.create_timer(0.5).timeout
		t += 0.5
		if shot_done and FarmExt.milk.is_empty() and FarmExt.plant.is_empty():
			idle += 0.5
			if idle >= 6.0:
				break
		else:
			idle = 0.0
		if not shot_done and not FarmExt.milk.is_empty():
			var cid: int = FarmExt.milk.keys()[0]
			var cow := ctl.cow_node(cid)
			var who := ctl.player_of(int(FarmExt.milk[cid]))
			if cow != null and who != null and who.state == "sit":
				await tree.create_timer(1.6).timeout
				var oc := _outside_cam(main, world, cow, FarmMilk.side_of(cow, who.global_position))
				oc.make_current()
				await tree.create_timer(0.5).timeout
				main._save_shot("friend_sees_milking")
				shot_done = true
				if is_instance_valid(p.camera):
					p.camera.make_current()
				oc.queue_free()
		if int(t * 2.0) % 6 == 0:
			print("[farm] host: cow %d ready %s, milk %d, claims m%s p%s, plots %s" % [id, str(FarmExt._animal(id).get("ready", false)), int(Game.inventory.get("milk", 0)), str(FarmExt.milk), str(FarmExt.plant), _plots_text()])


static func _friend(main: Node, ctl: FarmCtl, p: Player) -> void:
	var tree := main.get_tree()
	await tree.create_timer(4.0).timeout
	# find a cow that is ready (the host made one)
	var id := -1
	for x: Dictionary in Game.animals:
		if FarmExt.cow_ok(x):
			id = int(x.get("id", -1))
			break
	var cow := ctl.cow_node(id)
	if cow == null:
		print("[farm] FRIEND FAIL: no ready cow here")
		return
	var milk0 := int(Game.inventory.get("milk", 0))
	_stand_by(p, cow)
	await tree.create_timer(1.0).timeout
	ctl.start("milk", id)
	var t := 0.0
	while t < 30.0:
		await tree.create_timer(0.5).timeout
		t += 0.5
		if is_equal_approx(t, 5.0) and ctl.session != null:
			main._save_shot("close_view")
		if t > 2.0 and ctl.session == null:
			break
	await tree.create_timer(1.0).timeout
	var milk1 := int(Game.inventory.get("milk", 0))
	print("[farm] friend: milked cow %d, milk %d -> %d, session over %s, state %s, claims m%s" % [id, milk0, milk1, str(ctl.session == null), p.state, str(FarmExt.milk)])
	_final("friend")
	print("[farm] FRIEND MILK %s" % ("PASS" if milk1 >= milk0 + 1 and ctl.session == null and p.state == "walk" and FarmExt.milk.is_empty() else "FAIL"))
	print("[farm] friend: plots %s" % _plots_text())
	await tree.create_timer(2.0).timeout


static func _final(tag: String) -> void:
	print("[farm] FINAL %s: milk %d, plots %s" % [tag, int(Game.inventory.get("milk", 0)), _plots_text()])


static func _plots_text() -> String:
	var out := ""
	for i in mini(Game.plots.size(), Game.TREE_LOT_FIRST):
		var pl: Dictionary = Game.plots[i]
		if String(pl.get("c", "")) != "":
			out += "%d:%s " % [i, String(pl.get("c", ""))]
	return out if out != "" else "(nothing planted)"
