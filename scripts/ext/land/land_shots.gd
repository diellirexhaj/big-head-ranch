class_name LandShots
extends RefCounted
## Land seat: pictures and played-through checks (pictures go to shots/feat/land_*.png).
##   --shot ext_land          the whole story: wild edge, chop a tree step by step, it falls, logs + stump,
##                            clear a whole parcel, it is claimed (fence moves out), by day and by night
##   --shot ext_land_test     rule checks (LandExt.selftest), prints [land] SELFTEST PASS / FAIL
##   --shot ext_land_survey   top views of the ranch and the land around it (for planning)

const PARCEL := 1   # n2 "Birch Row": north of the field, seen from the yard


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "land_test":
		var fails := LandSelftest.run()
		print("[land] SELFTEST %s" % ("PASS" if fails.is_empty() else "FAIL"))
		for f: String in fails:
			print("[land] SELFTEST FAIL: ", f)
		tree.quit()
		return
	if mode == "land_probe":
		for path: String in [LandPlan.PINE, LandPlan.TT + "tree_large.glb", LandPlan.CF + "Rock_1_E_Color1.glb"]:
			for pt: Array in MapDressing.parts(path, 1.0):
				var m := pt[0] as Mesh
				for si in m.get_surface_count():
					var arr := m.surface_get_arrays(si)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var ab := AABB(vs[0], Vector3.ZERO)
					var rmax := 0.0
					for v in vs:
						ab = ab.expand(v)
						rmax = maxf(rmax, Vector2(v.x, v.z).length())
					var mat := m.surface_get_material(si)
					var col: Variant = (mat as ShaderMaterial).get_shader_parameter("albedo") if mat is ShaderMaterial else null
					var idx: Variant = arr[Mesh.ARRAY_INDEX]
					var uv: Variant = arr[Mesh.ARRAY_TEX_UV]
					print("[land] probe %s surf %d: col=%s verts=%d idx=%d aabb=%s rmax=%.2f uv=%s" % [path.get_file(), si, col, vs.size(), (idx as PackedInt32Array).size() if idx != null else -1, ab, rmax, uv != null])
		var axe := Props.load_model("res://assets/models/items/axe.glb", 1.0, 0.0)
		if axe:
			print("[land] probe axe aabb=%s" % Props.bounds(axe))
			axe.free()
		tree.quit()
		return
	if mode == "land_cost":
		await _cost(main, player as Player)
		tree.quit()
		return
	if mode == "land_survey":
		await _survey(main, player as Player)
	elif mode == "land_save" or mode == "land_load":
		await _save_load(main, player as Player, mode == "land_save")
	elif mode == "land_lonehost":
		# late-join check: the host clears land alone, then waits for a friend to join late
		await _save_load(main, player as Player, true)
		await tree.create_timer(150.0).timeout
	elif mode == "land_host" or mode == "land_friend" or mode == "land_late":
		await _duo(main, player as Player, mode)
	else:
		await _story(main, player as Player)
	tree.quit()


static func _cam(main: Node) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 58.0
	(main.world as Node3D).add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	return cam


static func _save(main: Node, name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/feat")
	main.get_viewport().get_texture().get_image().save_png("res://shots/feat/%s.png" % name)
	print("[land] picture shots/feat/%s.png draw_calls=%d objects=%d" % [name, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])


static func _survey(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	Game.minutes = 12.0 * 60.0
	if p:
		p.global_position = Vector3(-200, 0.3, -6)
	var cam := _cam(main)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 220.0
	cam.global_position = Vector3(-215, 300, 0.01)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	await tree.create_timer(2.0).timeout
	await _save(main, "land_survey_top")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 60
	cam.global_position = Vector3(-140, 90, 110)
	cam.look_at(Vector3(-225, 0, 0))
	await tree.create_timer(1.5).timeout
	await _save(main, "land_survey_angle")


## Every tree that stands round here as [pos, radius of its branches] (to keep the camera's view clear).
static func _trees_near(c: Vector2, rad: float) -> Array:
	var out: Array = []
	for t: Array in RanchSpots.belt_trees():
		var p: Vector2 = t[0]
		if p.distance_to(c) < rad and not LandPlan.in_any(p):
			out.append([p, 2.4 * float(t[1]) * 1.4])
	for t: Array in LandPlan.wall_trees():
		var p: Vector2 = t[0]
		if p.distance_to(c) < rad:
			out.append([p, 2.4 * float(t[1]) * 1.4])
	for i in LandPlan.count():
		for it: Dictionary in LandPlan.items(i):
			var p: Vector2 = it.pos
			if it.kind == "tree" and LandExt.phase(int(it.uid)) == LandExt.STANDING and p.distance_to(c) < rad:
				out.append([p, 1.45 * float(it.sc)])
	return out


## A camera spot about `dist` from `target` (x, z) with the clearest view of it, leaning towards `prefer`.
static func _clear_spot(target: Vector2, dist: float, prefer: Vector2, skip: Vector2 = Vector2.INF) -> Vector2:
	var trees := _trees_near(target, dist + 12.0)
	var best := target + prefer * dist
	var best_s := -1e9
	for k in 32:
		var dir := Vector2.from_angle(float(k) / 32.0 * TAU)
		for f: float in [0.8, 1.0, 1.25]:
			var c := target + dir * dist * f
			var clear := 99.0
			for t: Array in trees:
				var tp: Vector2 = t[0]
				if skip != Vector2.INF and tp.distance_to(skip) < 0.2:
					continue
				var d := LandCtl._seg_dist(tp, c, target.lerp(c, 0.12)) - float(t[1])
				clear = minf(clear, d)
			var sc := minf(clear, 1.5) * 4.0 + dir.dot(prefer) * 1.2 - absf(f - 1.0)
			if sc > best_s:
				best_s = sc
				best = c
	return best


static func _stand(p: Player, at: Vector2, look: Vector2) -> void:
	p.global_position = Vector3(at.x, MapBuilder.height(at.x, at.y) + 0.2, at.y)
	p.velocity = Vector3.ZERO
	var to := look - at
	p.rotation.y = atan2(-to.x, -to.y)
	p.set("_facing", p.rotation.y)
	p.set("_yaw", p.rotation.y)


## The tree of the parcel nearest to the ranch fence and the middle (a good one to film).
static func _pick_tree(i: int) -> Dictionary:
	var best: Dictionary = {}
	var bd := 1e9
	var rc := LandPlan.rect(i)
	var aim := Vector2(rc.get_center().x, rc.end.y - 3.5)
	for it: Dictionary in LandPlan.items(i):
		if it.kind != "tree" or LandExt.phase(int(it.uid)) != LandExt.STANDING or int(it.tk) == 4 or float(it.sc) < 1.15:
			continue
		var d := (it.pos as Vector2).distance_to(aim)
		if d < bd:
			bd = d
			best = it
	return best


const ROW := 2   # n3 "Fox Corner": the parcel of the fixed-camera picture row
const ROW_CAM := [Vector3(-160.0, 10.5, -79.0), Vector3(-187.0, 0.5, -62.0)]   # from the north-east corner, along the strip


## Host: set a parcel's things straight to a phase (picture set-up), drawn at once without animations.
static func _set_all(i: int, keep: Array, ph: String) -> void:
	for it: Dictionary in LandPlan.items(i):
		if not keep.has(int(it.uid)):
			LandExt._set_phase(int(it.uid), ph)
	LandExt.seq += 10   # a jump: the picture is redrawn, nothing plays
	Game.ext_sync("land")


## One of our player's own swings at a thing, waiting for the whole swing.
static func _swing(main: Node, ctl: LandCtl, p: Player, uid: int, what: String) -> void:
	ctl.use(p, uid, what)
	await main.get_tree().create_timer(LandCtl.SWING_T + 0.08).timeout


static func _work_pos(it: Dictionary, fall: Vector2) -> Vector2:
	var side := Vector2(-fall.y, fall.x)
	return (it.pos as Vector2) + (side * 0.9 - fall * 0.45).normalized() * (LandFx.trunk_r(it) + 0.85)


static func _story(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
	if ctl == null or p == null:
		print("[land] SHOT FAIL: no LandCtl or no player")
		return
	Game.minutes = 11.5 * 60.0
	var cam := _cam(main)
	cam.fov = 55.0
	var row_cam := func() -> void:
		cam.current = true
		cam.global_position = ROW_CAM[0]
		cam.look_at(ROW_CAM[1])
	# ---------------- close-ups in n2: the axe at a trunk, the pickaxe on a rock, the spade at a stump
	var it := _pick_tree(PARCEL)
	var uid := int(it.uid)
	var tp: Vector2 = it.pos
	var stand := _work_pos(it, it.lean as Vector2)
	_stand(p, stand, tp)
	await tree.create_timer(0.8).timeout
	p.camera.current = true
	var face := atan2(-(tp - stand).x, -(tp - stand).y)
	p.set("_yaw", face + 1.3)
	p.set("_pitch", -0.3)
	await tree.create_timer(0.4).timeout
	ctl.use(p, uid, "trunk")
	await tree.create_timer(0.3).timeout
	await _save(main, "land_close_axe_windup")
	await tree.create_timer(LandCtl.IMPACT_T - 0.3 + 0.03).timeout
	await _save(main, "land_close_axe_hit")
	await tree.create_timer(LandCtl.SWING_T).timeout
	for k in int(it.hp) - 1:
		await _swing(main, ctl, p, uid, "trunk")
		if k == int(it.hp) - 3:
			await _save(main, "land_close_notch")
	await tree.create_timer(0.5).timeout
	print("[land] the close-up tree %d fell: %s, way %s" % [uid, LandExt.phase(uid), str(LandExt.fall_dir(uid))])
	await tree.create_timer(3.0).timeout
	await _save(main, "land_close_logs_stump")
	# the stump: dig round it with the spade, then pull
	var sp2 := _work_pos(it, LandExt.fall_dir(uid))
	_stand(p, sp2, tp)
	p.set("_yaw", atan2(-(tp - sp2).x, -(tp - sp2).y) + 1.4)
	await tree.create_timer(0.4).timeout
	ctl.use(p, uid, "stump")
	await tree.create_timer(LandCtl.IMPACT_T + 0.02).timeout
	await _save(main, "land_close_spade")
	await tree.create_timer(LandCtl.SWING_T).timeout
	await _swing(main, ctl, p, uid, "stump")
	print("[land] stump dug out: %s" % LandExt.phase(uid))
	# the rock nearest the middle of n2
	var rock: Dictionary = {}
	for r: Dictionary in LandPlan.items(PARCEL):
		if r.kind == "rock" and LandExt.phase(int(r.uid)) == LandExt.STANDING:
			rock = r
			break
	if not rock.is_empty():
		var ru := int(rock.uid)
		var rp: Vector2 = rock.pos
		var rs := rp + Vector2(0.0, 1.0).rotated(float(rock.yaw)) * (LandFx.trunk_r(rock) + 0.75)
		_stand(p, rs, rp)
		await tree.create_timer(0.4).timeout
		var rface := atan2(-(rp - rs).x, -(rp - rs).y)
		p.set("_yaw", rface + 1.25)
		p.set("_pitch", -0.28)
		await tree.create_timer(0.3).timeout
		ctl.use(p, ru, "rock")
		await tree.create_timer(0.3).timeout
		await _save(main, "land_close_pickaxe_up")
		await tree.create_timer(LandCtl.IMPACT_T - 0.3 + 0.02).timeout
		await _save(main, "land_close_pickaxe_hit")
		await tree.create_timer(LandCtl.SWING_T).timeout
		await _swing(main, ctl, p, ru, "rock")
		await tree.create_timer(0.2).timeout
		await _save(main, "land_close_rock_split")
		while LandExt.blow_kind(ru) != "":
			await _swing(main, ctl, p, ru, "rock")
		print("[land] rock broken: %s stone=%d" % [LandExt.phase(ru), int(Game.inventory.get("stone", 0))])
	# ---------------- the picture row: one fixed camera on n3
	var rc := LandPlan.rect(ROW)
	p.global_position = Vector3(-186, 0.3, -40)
	row_cam.call()
	await tree.create_timer(1.5).timeout
	await _save(main, "land_row_1_wild")
	await _map_pictures(main, p, cam, "before")
	row_cam.call()
	# half cleared: the half nearer the ranch is gone, two trees lie as logs + stumps, one rock is split
	var its := LandPlan.items(ROW).duplicate()
	its.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.pos as Vector2).y > (b.pos as Vector2).y)
	var front: Array = []
	for k in its.size() / 2:
		front.append(int((its[k] as Dictionary).uid))
	for u: int in front:
		LandExt._set_phase(u, LandExt.GONE)
	var lying := 0
	for k in range(its.size() / 2, its.size()):
		var t2: Dictionary = its[k]
		if t2.kind == "tree" and lying < 2:
			LandExt.falls[int(t2.uid)] = LandExt.choose_fall(int(t2.uid))
			LandExt._set_phase(int(t2.uid), LandExt.FALLEN)
			lying += 1
		elif t2.kind == "rock" and not LandExt.hits.has(int(t2.uid)):
			LandExt.hits[int(t2.uid)] = 2
	LandExt.seq += 10
	Game.ext_sync("land")
	await tree.create_timer(1.5).timeout
	await _save(main, "land_row_2_half")
	# the last tree: everything else is gone; our player fells it (one tree, one "Timber!")
	var last := _pick_tree(ROW)
	var lu := int(last.uid)
	_set_all(ROW, [lu], LandExt.GONE)
	await tree.create_timer(0.5).timeout
	var lp: Vector2 = last.pos
	_stand(p, _work_pos(last, last.lean as Vector2), lp)
	await tree.create_timer(0.3).timeout
	while LandExt.phase(lu) == LandExt.STANDING:
		await _swing(main, ctl, p, lu, "trunk")
	await tree.create_timer(0.5).timeout
	await _save(main, "land_row_3_last_tree_falls")
	await tree.create_timer(2.6).timeout
	_stand(p, LandExt.logs_spot(lu) + Vector2(0.9, 0.6), LandExt.logs_spot(lu))
	await tree.create_timer(0.3).timeout
	ctl.use(p, lu, "logs")
	await tree.create_timer(0.6).timeout
	_stand(p, _work_pos(last, LandExt.fall_dir(lu)), lp)
	await tree.create_timer(0.3).timeout
	while LandExt.blow_kind(lu) != "":
		await _swing(main, ctl, p, lu, "stump")
	print("[land] row parcel %s cleared=%s claimed=%s is_land=%s" % [LandPlan.pid(ROW), LandExt.cleared(ROW), LandExt.claimed()[ROW], RanchSpots.is_land(rc.get_center().x, rc.get_center().y, 1.0)])
	p.global_position = Vector3(-186, 0.3, -40)
	await tree.create_timer(1.6).timeout
	await _save(main, "land_row_4_fence_rising")
	await tree.create_timer(6.0).timeout
	await _save(main, "land_row_5_claimed_day")
	Game.minutes = 22.5 * 60.0
	await tree.create_timer(1.5).timeout
	await _save(main, "land_row_6_claimed_night")
	Game.minutes = 11.5 * 60.0
	await _map_pictures(main, p, cam, "after")
	print("[land] STORY DONE")


## A short fingerprint of the land state (the same on every PC that agrees).
static func fingerprint() -> String:
	return "%s claimed=%s hits=%d" % [str(LandExt.state().p).sha1_text().substr(0, 10), str(LandExt.claimed()), LandExt.hits.size()]


## Host clears n2, fells three trees in n1 (logs left on one, a stump on another), half-chops one, saves;
## the second run loads that save and prints the same fingerprint.
static func _save_load(main: Node, p: Player, save: bool) -> void:
	var tree := main.get_tree()
	await tree.create_timer(1.0).timeout
	if save:
		var peer := Net.my_id()
		var t := 2000000
		for pi: int in [1, 0]:
			var n := 0
			for it: Dictionary in LandPlan.items(pi):
				var u := int(it.uid)
				if pi == 0 and (it.kind != "tree" or n >= 4):
					continue
				n += 1
				var q: Vector2 = it.pos
				p.global_position = Vector3(q.x + 1.0, MapBuilder.height(q.x, q.y) + 0.2, q.y)
				var stop_at := 2 if (pi == 0 and n == 4) else 99   # the fourth tree in n1 only gets two blows
				var guard := 0
				while LandExt.blow_kind(u) != "" and guard < stop_at:
					if pi == 0 and n == 2 and LandExt.phase(u) != LandExt.STANDING:
						break   # leave the second one as logs + stump
					guard += 1
					t += 700
					LandExt._test_now = t
					LandExt.handle(peer, "land_hit", [u])
				var ph := LandExt.phase(u)
				if it.kind == "tree" and (ph == LandExt.FALLEN or ph == LandExt.NO_STUMP) and not (pi == 0 and n == 2):
					var lsp := LandExt.logs_spot(u)
					p.global_position = Vector3(lsp.x, MapBuilder.height(lsp.x, lsp.y) + 0.2, lsp.y)
					LandExt.handle(peer, "land_take", [u])
		LandExt._test_now = -1
		if Game.save_dir != Game.SAVE_DIR:
			Settings.cl_nosave = false   # --new turns saving off; this run saves into its own throwaway folder only
		print("[land] SAVE fingerprint %s wood=%d stone=%d saved=%s" % [fingerprint(), int(Game.inventory.get("wood", 0)), int(Game.inventory.get("stone", 0)), Game.save_game()])
	else:
		print("[land] LOAD fingerprint %s wood=%d stone=%d is_land(n2)=%s" % [fingerprint(), int(Game.inventory.get("wood", 0)), int(Game.inventory.get("stone", 0)),
			RanchSpots.is_land(LandPlan.rect(1).get_center().x, LandPlan.rect(1).get_center().y, 1.0)])
		var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
		if ctl:
			print("[land] LOAD picture: %d stumps, %d logs drawn" % [ctl._stumps.multimesh.instance_count, ctl._logs.multimesh.instance_count])


## Two friends chop one tree together (host + friend), a third friend joins late.
static func _duo(main: Node, p: Player, mode: String) -> void:
	var tree := main.get_tree()
	var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
	if mode == "land_late":
		await tree.create_timer(6.0).timeout
		ctl = (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
		var c := LandPlan.rect(1).get_center()
		print("[land] LATE fingerprint %s stumps=%d logs=%d is_land(n2)=%s fence runs=%d" % [fingerprint(), ctl._stumps.multimesh.instance_count, ctl._logs.multimesh.instance_count,
			RanchSpots.is_land(c.x, c.y, 1.0), (ctl._fence.get_meta("segs", []) as Array).size()])
		return
	var it := _pick_tree(PARCEL)
	var uid := int(it.uid)
	var tp: Vector2 = it.pos
	var lean: Vector2 = it.lean
	var side := Vector2(-lean.y, lean.x)
	# wait for the other one
	var t0 := Time.get_ticks_msec()
	while tree.get_nodes_in_group("players").size() < 2 and Time.get_ticks_msec() - t0 < 90000:
		await tree.create_timer(0.5).timeout
	await tree.create_timer(2.0).timeout
	var host := mode == "land_host"
	var stand := tp + (side * (1.0 if host else -1.0) + lean * 0.4).normalized() * (LandFx.trunk_r(it) + 0.95)
	_stand(p, stand, tp)
	print("[land] %s ready at the tree %d (%d blows needed), players=%d" % [mode, uid, int(it.hp), tree.get_nodes_in_group("players").size()])
	var mine := 0
	var guard := 0
	while LandExt.phase(uid) == LandExt.STANDING and guard < 30:
		guard += 1
		_stand(p, stand, tp)
		ctl.use(p, uid, "trunk")
		mine += 1
		await tree.create_timer(LandCtl.SWING_T + (0.15 if host else 0.3)).timeout
	print("[land] %s swung %d times, phase=%s" % [mode, mine, LandExt.phase(uid)])
	await tree.create_timer(4.0).timeout
	print("[land] %s fingerprint %s" % [mode.to_upper(), fingerprint()])
	if host:
		await tree.create_timer(70.0).timeout   # the late friend joins meanwhile
	else:
		await tree.create_timer(4.0).timeout


## The paper map (M) and the minimap round the parcel, with the play screen showing.
static func _map_pictures(main: Node, p: Player, cam: Camera3D, tag: String) -> void:
	var tree := main.get_tree()
	var rc := LandPlan.rect(ROW)
	var keep := p.global_position
	_stand(p, Vector2(rc.get_center().x, rc.end.y + 6.0), rc.get_center())
	p.camera.current = true
	p.set("_yaw", 0.0)
	p.set("_pitch", -0.35)
	main.ui.visible = true
	var shot := Settings.cl_shot
	Settings.cl_shot = "ext_nav_land"   # the minimap hides itself in picture runs, except for the nav seat's own
	await tree.create_timer(1.2).timeout
	await _save(main, "land_minimap_%s" % tag)
	Settings.cl_shot = shot
	main.ui.open_map()
	await tree.process_frame
	var stack: Array[Node] = [main.ui]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MapScreen:
			(n as MapScreen).zoom = 4.0     # zoomed in round the player (the ranch)
			(n as MapScreen).queue_redraw()
		for c: Node in n.get_children():
			stack.append(c)
	await tree.create_timer(1.2).timeout
	await _save(main, "land_map_%s" % tag)
	main.ui._close_panel()
	main.ui.visible = false
	cam.current = true
	p.global_position = keep
	await tree.create_timer(0.3).timeout


## What the wild land costs to draw at the ranch yard, all parcels wild: the land node shown / hidden in turns
## (same place, same camera), averaged over a few seconds each, three times.
static func _cost(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Game.minutes = 12.0 * 60.0
	p.global_position = Vector3(RanchSpots.SPAWN.x, 0.3, RanchSpots.SPAWN.z)
	p.camera.current = true
	await tree.create_timer(3.0).timeout
	var rows: Array = []
	for round in 3:
		for on: bool in [true, false]:
			ctl.visible = on
			ctl.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			await tree.create_timer(1.0).timeout
			var frames := 0
			var t0 := Time.get_ticks_usec()
			var dc := 0
			var ob := 0
			var tri := 0
			while Time.get_ticks_usec() - t0 < 3000000:
				await RenderingServer.frame_post_draw
				frames += 1
				dc += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				ob += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
				tri += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
			rows.append([on, ms, dc / frames, ob / frames, tri / frames])
			print("[land] cost round %d land %s: %.2f ms a picture, %d draw calls, %d objects, %d triangles" % [round + 1, "ON " if on else "off", ms, dc / frames, ob / frames, tri / frames])
	ctl.visible = true
	ctl.process_mode = Node.PROCESS_MODE_INHERIT
	var on_ms := 0.0
	var off_ms := 0.0
	var on_dc := 0
	var off_dc := 0
	for r: Array in rows:
		if r[0]:
			on_ms += float(r[1]) / 3.0
			on_dc += int(r[2])
		else:
			off_ms += float(r[1]) / 3.0
			off_dc += int(r[2])
	print("[land] COST at the ranch yard: +%.2f ms a picture, +%d draw calls (land shown %.2f ms / hidden %.2f ms)" % [on_ms - off_ms, (on_dc - off_dc) / 3, on_ms, off_ms])
