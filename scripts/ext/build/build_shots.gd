class_name BuildShots
extends RefCounted
## Build seat: test modes with pictures (saved to shots/feat/build_*.png).
##   --shot ext_build          host alone, the SHOWCASE: clears three parcels of wild land through the land seat's
##                             own requests, then builds there - by real key, wheel and mouse events first (menu,
##                             pieces, fence, marking out and hammering the workshop shed), then the two-storey
##                             cabin from pieces and the eight ranch buildings in a row; pictures of it all
##   --shot ext_build_test     rule checks only (BuildExt.selftest), prints [build] SELFTEST PASS / FAIL
##   --shot ext_build_host     two-PC check, host side: clears the land, builds the showcase, waits, hammers along
##   --shot ext_build_friend   two-PC check, the friend who joins LATE: sees it all, builds, is refused from far
##                             away, opens the door, draws water, hammers with the host, sleeps in the guest cabin
##   --shot ext_build_save     save, forget, load (in a private test folder, never the real saves)
##   --shot ext_build_fill     400 pieces placed by the test: draw calls and frame time before / after

static var _fails := 0
static var _last_toast := ""


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "build_test":
		var fails := BuildExt.selftest()
		if fails.is_empty():
			print("[build] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[build] SELFTEST FAIL: ", f)
		tree.quit()
		return
	var p := player as Player
	var hub := (main.world as Node3D).get_node_or_null("BuildHub") as BuildHub
	if p == null or hub == null:
		print("[build] SHOT FAIL: no player or no BuildHub")
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/feat")
	_fails = 0
	Events.toast.connect(func(t: String) -> void: _last_toast = t)
	match mode:
		"build_host":
			await _host(main, p, hub)
		"build_friend":
			await _friend(main, p, hub)
		"build_save":
			await _save_check(main, p, hub)
		"build_fill":
			await _fill(main, p, hub)
		_:
			await _tour(main, p, hub)
	BuildExt.free_reach = false
	tree.quit()


# ------------------------------------------------------------------ small helpers
static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[build] PASS ", what)
	else:
		_fails += 1
		print("[build] FAIL ", what)


static func _wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func _snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _frames(main, 2)
	main.get_viewport().get_texture().get_image().save_png("res://shots/feat/build_%s.png" % n)
	print("[build] saved build_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


## The test's own camera (pictures from outside). `_own_view` gives the picture back to the player's camera.
static func _cam(main: Node, pos: Vector3, look: Vector3, fov: float = 55.0) -> Camera3D:
	var cam := main.get_node_or_null("BuildShotCam") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "BuildShotCam"
		main.add_child(cam)
		main._attach_fx(cam)
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(look)
	cam.make_current()
	return cam


static func _own_view(p: Player) -> void:
	if p.camera:
		p.camera.make_current()


## Does a tree stand between the camera and what it looks at? (Branches have no collision, so a ray does
## not see them: the trunk closer than a branch length to the line of sight counts.)
static func _tree_in_view(pos: Vector3, look: Vector3) -> bool:
	var a := Vector2(pos.x, pos.z)
	var b := Vector2(look.x, look.z)
	var n := int(a.distance_to(b) / 1.5)
	for i in range(1, n):
		var q := a.lerp(b, float(i) / float(maxi(1, n)))
		if BuildRules.obstacle_reason(Rect2(q - Vector2(2.6, 2.6), Vector2(5.2, 5.2)), 2) != "":
			return true
	return false


## A camera spot with a free view of `look`: the first of the directions (front right, front left, ...) from
## which no tree or building stands in the way. The front of the showcase buildings faces south (+z).
static func _open_view(main: Node, look: Vector3, dist: float, height: float) -> Vector3:
	var space := (main.world as Node3D).get_world_3d().direct_space_state
	for hk: float in [1.0, 1.5]:
		for off: Vector3 in [Vector3(0.55, 1.0, 1.0), Vector3(-0.55, 1.0, 1.0), Vector3(0.0, 1.0, 1.15), Vector3(0.9, 1.0, 0.6), Vector3(-0.9, 1.0, 0.6),
				Vector3(0.25, 1.0, 1.1), Vector3(-0.25, 1.0, 1.1)]:
			var pos := look + Vector3(off.x * dist, off.y * height * hk, off.z * dist)
			if _tree_in_view(pos, look):
				continue
			var inside := PhysicsPointQueryParameters3D.new()
			inside.position = pos
			inside.collision_mask = 1
			if not space.intersect_point(inside, 1).is_empty():
				continue
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, look, 1))
			if hit.is_empty() or pos.distance_to(hit.position) > pos.distance_to(look) * 0.7:
				return pos
	return look + Vector3(0.0, height * 2.0, dist)


static func _rich() -> void:
	Game.wallet = maxi(Game.wallet, 50000000)
	Game.inventory["wood"] = 5000
	Game.inventory["stone"] = 5000
	Game._mark("econ")


## A scripted piece (the test lays whole buildings from one spot, so the reach rule is off for these).
static func _put(type: int, cls: int, l: int, ix: int, iz: int, rot: int = 0, look: int = 0, paint: int = 0) -> void:
	var was := BuildExt.free_reach
	BuildExt.free_reach = true
	Game.request("build_put", [type, cls, l, ix, iz, rot, look, paint])
	BuildExt.free_reach = was


static func _site_of(id: String) -> Dictionary:
	for s: Dictionary in BuildExt.sites:
		if String(s.t) == id:
			return s
	return {}


## Host: bring everything and hammer until `frac` of the work is done (no waiting between blows).
static func work_site(s: Dictionary, frac: float) -> void:
	var def := BuildExt.site_def(s)
	var was_free := BuildExt.free_reach
	var was := BuildExt._quiet
	BuildExt.free_reach = true
	Game.request("build_bring", [int(s.id)])
	var want := int(ceil(float(def.work) * frac))
	BuildExt._quiet = true
	var guard := 0
	while int(s.w) < want and guard < 400:
		guard += 1
		BuildExt.handle(Net.my_id(), "build_hit", [int(s.id)])
	BuildExt._quiet = was
	BuildExt.free_reach = was_free


# ------------------------------------------------------------------ the new land
## The parcels the showcase stands on: Owl Thicket, Birch Row and Fox Corner along the north of the ranch.
const PARCELS: Array[int] = [0, 1, 2]


## Clear a parcel the way players do, through the land seat's own requests: every tree is chopped down
## (land_hit), its logs are taken (land_take), its stump grubbed, every rock broken. The player is moved
## next to each thing (the land seat checks reach); the only shortcut is the land seat's own test clock, so
## the half second between two blows is not waited out for 500 blows.
static func clear_parcel(p: Player, i: int) -> bool:
	var t := 3000000 + i * 1000000
	for it: Dictionary in LandPlan.items(i):
		var u := int(it.uid)
		var q: Vector2 = it.pos
		p.global_position = Vector3(q.x + 1.0, MapBuilder.height(q.x, q.y) + 0.2, q.y)
		var guard := 0
		while LandExt.blow_kind(u) != "" and guard < 40:
			guard += 1
			t += 700
			LandExt._test_now = t
			Game.request("land_hit", [u])
			var ph := LandExt.phase(u)
			if String(it.kind) == "tree" and (ph == LandExt.FALLEN or ph == LandExt.NO_STUMP):
				var lsp := LandExt.logs_spot(u)
				p.global_position = Vector3(lsp.x, MapBuilder.height(lsp.x, lsp.y) + 0.2, lsp.y)
				Game.request("land_take", [u])
				p.global_position = Vector3(q.x + 1.0, MapBuilder.height(q.x, q.y) + 0.2, q.y)
	LandExt._test_now = -1
	return LandExt.cleared(i)


## A falling tree can knock the chopper over: wait until the player is back on his feet.
static func _settle(main: Node, p: Player) -> void:
	# step well away from the falling trees, give them time to come down, then wait for "on his feet"
	p.global_position = Vector3(RanchSpots.SPAWN.x, MapBuilder.height(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z) + 0.3, RanchSpots.SPAWN.z)
	await main.get_tree().create_timer(3.0).timeout
	var t := 0.0
	while p.state != "walk" and t < 14.0:
		await main.get_tree().create_timer(0.25).timeout
		t += 0.25
	p.velocity = Vector3.ZERO


static func clear_land(main: Node, p: Player) -> void:
	var before := [int(Game.inventory.get("wood", 0)), int(Game.inventory.get("stone", 0))]
	var mid := LandPlan.rect(1).get_center()
	_check(not RanchSpots.is_land(mid.x, mid.y, 1.0) and BuildRules.can_place(BuildExt.pieces, BuildExt.sites, BuildDefs.FLOOR, BuildDefs.DECK, 0, int(floor(mid.x / 3.0)), int(floor(mid.y / 3.0))) != "",
		"before clearing, the wild land is not ranch land and takes no foundation")
	var all := true
	for i: int in PARCELS:
		all = clear_parcel(p, i) and all
		await _frames(main, 3)
	await _settle(main, p)
	_check(all and RanchSpots.is_land(mid.x, mid.y, 1.0), "three parcels cleared through the land seat's requests: now ranch land (+%d wood, +%d stone)" % [int(Game.inventory.get("wood", 0)) - int(before[0]), int(Game.inventory.get("stone", 0)) - int(before[1])])


# ------------------------------------------------------------------ the showcase plan (the same on every PC)
const CABIN_AT := Vector2i(-84, -23)          # north-west cell of the two-storey cabin from pieces
## [structure, gx, gz, turn]: a row from west to east, every front facing south, 2 to 3 m between them.
const ROW := [
	["cabin", -160, -43, 2], ["stable", -153, -43, 2], ["garage", -146, -43, 2], ["greenhouse", -140, -42, 2],
	["coop", -134, -42, 2], ["stall", -129, -42, 2], ["shed", -124, -42, 2], ["well", -120, -42, 2],
]
const TRY_CELL := Vector2i(-90, -21)          # free cleared land in the west: the hands-on pieces go here


static func row_of(id: String) -> Array:
	for r: Array in ROW:
		if String(r[0]) == id:
			return r
	return []


static func row_pos(id: String) -> Vector3:
	var r := row_of(id)
	var x := float(int(r[1])) * 1.5
	var z := float(int(r[2])) * 1.5
	return Vector3(x, MapBuilder.height(x, z), z)


## The test cabin: 2 x 2 cells, two storeys, stairs inside, a porch with a balcony on top, a gable roof.
## o = its north-west cell. Front (door, porch) faces south (+z). Returns how many pieces it laid.
static func build_cabin(o: Vector2i) -> int:
	var D := BuildDefs.DECK
	var EX := BuildDefs.EDGE_X
	var EZ := BuildDefs.EDGE_Z
	var x := o.x
	var z := o.y
	var n0 := BuildExt.pieces.size()
	var LOG := BuildDefs.LOOK_LOG
	var PLK := BuildDefs.LOOK_PLANK
	var STN := BuildDefs.LOOK_STONE
	for i in 2:
		for j in 2:
			_put(BuildDefs.FLOOR, D, 0, x + i, z + j, 0, STN)
	# ground storey: log walls
	_put(BuildDefs.WALL, EX, 0, x, z, 0, LOG)
	_put(BuildDefs.WALL_WINDOW, EX, 0, x + 1, z, 0, LOG)
	_put(BuildDefs.WALL_DOOR, EX, 0, x, z + 2, 1, LOG)
	_put(BuildDefs.WALL_WINDOW, EX, 0, x + 1, z + 2, 1, LOG)
	_put(BuildDefs.WALL, EZ, 0, x, z, 0, LOG)
	_put(BuildDefs.WALL_WINDOW, EZ, 0, x, z + 1, 0, LOG)
	_put(BuildDefs.WALL, EZ, 0, x + 2, z, 1, LOG)
	_put(BuildDefs.WALL_WINDOW, EZ, 0, x + 2, z + 1, 1, LOG)
	# stairs in the north-east cell: in from the south, out above the same spot
	_put(BuildDefs.STAIRS, BuildDefs.ROOM, 0, x + 1, z, 0, PLK)
	_put(BuildDefs.FLOOR, D, 1, x, z, 0, PLK)
	_put(BuildDefs.FLOOR, D, 1, x, z + 1, 0, PLK)
	_put(BuildDefs.FLOOR, D, 1, x + 1, z + 1, 0, PLK)
	_put(BuildDefs.HALF_WALL, EZ, 1, x + 1, z, 0, PLK)
	# upper storey: plank walls painted sage (the trim keeps its wood tone)
	var sage := 2
	_put(BuildDefs.WALL_WINDOW, EX, 1, x, z, 0, PLK, sage)
	_put(BuildDefs.WALL, EX, 1, x + 1, z, 0, PLK, sage)
	_put(BuildDefs.WALL_DOOR, EX, 1, x, z + 2, 1, PLK, sage)
	_put(BuildDefs.WALL_WINDOW, EX, 1, x + 1, z + 2, 1, PLK, sage)
	_put(BuildDefs.WALL, EZ, 1, x, z, 0, PLK, sage)
	_put(BuildDefs.WALL_WINDOW, EZ, 1, x, z + 1, 0, PLK, sage)
	_put(BuildDefs.WALL, EZ, 1, x + 2, z, 1, PLK, sage)
	_put(BuildDefs.WALL, EZ, 1, x + 2, z + 1, 1, PLK, sage)
	# gable roof: ridge runs east-west over the middle
	for i in 2:
		_put(BuildDefs.ROOF, D, 2, x + i, z, 2)
		_put(BuildDefs.ROOF, D, 2, x + i, z + 1, 0)
	# porch in front with pillars, a flat roof that is the balcony, railings
	for i in 2:
		_put(BuildDefs.FLOOR, D, 0, x + i, z + 2, 0, PLK)
		_put(BuildDefs.ROOF_FLAT, D, 1, x + i, z + 2)
		_put(BuildDefs.HALF_WALL, EX, 1, x + i, z + 3, 0, PLK)
	for i in 3:
		_put(BuildDefs.PILLAR, BuildDefs.CORNER, 0, x + i, z + 3, 0, LOG)
	_put(BuildDefs.HALF_WALL, EZ, 0, x, z + 2, 0, PLK)
	_put(BuildDefs.HALF_WALL, EZ, 0, x + 2, z + 2, 0, PLK)
	_put(BuildDefs.HALF_WALL, EZ, 1, x, z + 2, 0, PLK)
	_put(BuildDefs.HALF_WALL, EZ, 1, x + 2, z + 2, 0, PLK)
	return BuildExt.pieces.size() - n0


static func cabin_centre(o: Vector2i) -> Vector3:
	return Vector3(float(o.x + 1) * BuildDefs.CELL, BuildRules.base_y(), float(o.y + 1) * BuildDefs.CELL)


## Mark out every building of the row that does not stand yet (scripted, as the host).
static func mark_row(skip: Array = []) -> void:
	var was := BuildExt.free_reach
	BuildExt.free_reach = true
	for r: Array in ROW:
		if skip.has(String(r[0])) or not _site_of(String(r[0])).is_empty():
			continue
		Game.request("build_site", [BuildDefs.struct_index(String(r[0])), int(r[1]), int(r[2]), int(r[3])])
	BuildExt.free_reach = was


# ------------------------------------------------------------------ real input events
## A key press and release, the way the keyboard sends them.
static func _key(main: Node, keycode: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(main, 2)


## A mouse button press and release in the middle of the picture (the crosshair, mouse captured).
static func _mouse(main: Node, button: MouseButton) -> void:
	var c: Vector2 = main.get_viewport().get_visible_rect().size * 0.5
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.position = c
		ev.global_position = c
		Input.parse_input_event(ev)
		await _frames(main, 2)


## A left click on a button of the open card (mouse pointer visible): move there, press, release.
static func _click(main: Node, c: Control) -> void:
	if c == null:
		return
	await _frames(main, 2)
	var at := c.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	main.get_viewport().push_input(mv, true)
	await _frames(main, 1)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		main.get_viewport().push_input(ev, true)
		await _frames(main, 2)


## The button of the open card with exactly this text (its own, its tooltip, or a title written on it).
static func _button(root: Node, text: String) -> Button:
	if root == null:
		return null
	if root is Button and (root as Button).is_visible_in_tree():
		var b := root as Button
		if b.text == text or b.tooltip_text == text:
			return b
		for l: Node in b.find_children("*", "Label", true, false):
			if (l as Label).text == text:
				return b
	for ch: Node in root.get_children():
		var r := _button(ch, text)
		if r != null:
			return r
	return null


## Turn the player's own camera with mouse movements until the crosshair rests on `target`.
static func _aim(main: Node, p: Player, target: Vector3) -> void:
	var cam := p.camera
	for i in 40:
		var want := (target - cam.global_position).normalized()
		var fwd := -cam.global_transform.basis.z
		var dyaw := wrapf(atan2(-want.x, -want.z) - atan2(-fwd.x, -fwd.z), -PI, PI)
		var dpitch := asin(clampf(want.y, -1.0, 1.0)) - asin(clampf(fwd.y, -1.0, 1.0))
		if absf(dyaw) < 0.003 and absf(dpitch) < 0.003:
			break
		var ev := InputEventMouseMotion.new()
		var sens: float = maxf(Settings.mouse_sensitivity, 0.0001)
		ev.relative = Vector2(-dyaw / sens, -dpitch / sens * (-1.0 if Settings.invert_y else 1.0))
		ev.position = main.get_viewport().get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		await _frames(main, 2)
	await main.get_tree().physics_frame
	await _frames(main, 2)


static func _wheel(main: Node, up: bool) -> void:
	await _mouse(main, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)


static func _stand(main: Node, p: Player, at: Vector3, yaw: float) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.rotation.y = yaw
	p.set("_facing", yaw)
	p._yaw = yaw
	p._pitch = -0.3
	await _wait(main, 0.4)


# ------------------------------------------------------------------ the tour
static func _tour(main: Node, p: Player, hub: BuildHub) -> void:
	Game.minutes = 11.0 * 60.0
	_rich()
	var gui: Node = main.ui
	var bm: BuildMode = p.build
	var c := BuildDefs.CELL
	await _wait(main, 1.0)
	# ---- the first building job in the task list (J), before anything is built
	gui.visible = true
	_own_view(p)
	await _stand(main, p, Vector3(RanchSpots.SPAWN.x, 0.3, RanchSpots.SPAWN.z), PI * 0.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(main, 0.4)
	await _key(main, KEY_J)
	await _wait(main, 0.5)
	var nav := main.get_tree().root.find_child("NavHud", true, false)
	var by_key: bool = nav != null and nav.get("_picker") != null
	if nav != null and not by_key:
		nav.open_picker()          # (the key did not open it in this test run: open it the way the key does)
	print("[build] task list opened by the J key: ", by_key)
	await _wait(main, 0.8)
	var row_txt := ""
	for t: Dictionary in NavTasks.list(main.world):
		if String(t.id) == "build_shed":
			row_txt = "%s - %s" % [String(t.title), String(t.desc)]
	_check(row_txt.begins_with("Build a workshop shed"), "the task list has the first building job: " + row_txt)
	await _snap(main, "tasks_workshop_shed")
	await _key(main, KEY_ESCAPE)
	await _wait(main, 0.4)
	# ---- wood and stone at Nailed It Hardware: the shelf in the store, and the Materials tab of its card
	StoreInteriors.enter(p, "hardware")
	await _wait(main, 1.5)
	var rc := StoreInteriors.room_center("hardware")
	_cam(main, rc + Vector3(-3.4, 1.7, 0.6), rc + Vector3(-StoreInteriors.W * 0.5, 1.0, -1.4), 60.0)
	await _snap(main, "hardware_shelf")
	_own_view(p)
	gui.open_shop("hardware")
	await _wait(main, 0.6)
	await _click(main, _button(gui.panel_root, "Materials"))
	await _wait(main, 0.6)
	_check(_button(gui.panel_root, "Materials") != null and (Defs.SHOPS["hardware"].sells as Array).has("wood") and (Defs.SHOPS["hardware"].sells as Array).has("stone"), "Nailed It Hardware sells wood and stone on its Materials tab")
	await _snap(main, "hardware_materials_tab")
	gui._close_panel()
	await _wait(main, 0.3)
	# ---- new land: clear three parcels the way players do
	await clear_land(main, p)
	await _wait(main, 3.0)
	_rich()
	await _hands_on(main, p, hub)
	# ---- the two-storey cabin from pieces, on the new land
	gui.visible = false
	var o := CABIN_AT
	var cc := cabin_centre(o)
	p.global_position = cc + Vector3(4.0, 0.3, 9.0)
	var want := build_cabin(o)
	await _wait(main, 0.5)
	var memo := {}
	var floating := 0
	for k: int in BuildExt.pieces:
		if not BuildRules.supported(BuildExt.pieces, k, memo):
			floating += 1
	_check(want == 42 and floating == 0, "the two-storey cabin stands on the new land: %d pieces, %d floating" % [want, floating])
	await _stairs_walk(main, p, o)
	p.global_position = cc + Vector3(6.5, 0.3, 9.0)
	_views["cabin_pieces"] = _open_view(main, cc + Vector3(0, 2.6, 1.5), 13.0, 5.5)
	_cam(main, _views["cabin_pieces"], cc + Vector3(0.0, 2.6, 1.5))
	await _snap(main, "cabin_day")
	_cam(main, cc + Vector3(-0.5, 2.2, 12.5), cc + Vector3(0.0, 2.8, 0.0), 62.0)
	await _snap(main, "cabin_front")
	p.global_position = cc + Vector3(-1.5, 0.3, 1.2)
	_cam(main, cc + Vector3(-2.2, 1.7, 2.3), cc + Vector3(2.0, 1.2, -2.2), 75.0)
	await _snap(main, "cabin_inside")
	p.global_position = cc + Vector3(-1.5, BuildDefs.STOREY + 0.3, 1.5)
	_cam(main, cc + Vector3(-2.3, BuildDefs.STOREY + 1.7, 2.3), cc + Vector3(2.0, BuildDefs.STOREY + 0.9, -2.0), 75.0)
	await _snap(main, "cabin_upstairs")
	# the door: by E, standing at it
	var dk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y + 2)
	gui.visible = true
	_own_view(p)
	await _stand(main, p, BuildRules.slot_pos(dk) + Vector3(0.2, 0.3, 1.6), 0.0)
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(BuildExt.open.has(dk), "E at the cabin door opens it")
	gui.visible = false
	_cam(main, cc + Vector3(-3.4, 1.9, 8.6), cc + Vector3(-1.2, 1.3, 3.0), 60.0)
	await _snap(main, "cabin_door_open")
	# ---- the eight buildings in a row (the workshop shed stands already: it was hammered up by hand)
	mark_row()
	await _wait(main, 0.5)
	_check(BuildExt.sites.size() == ROW.size(), "all eight buildings are marked out in a row on the new land (%d sites)" % BuildExt.sites.size())
	# friends hammering one frame together: the stable, 40% built, three ranchers with hammers
	var stable := _site_of("stable")
	if not stable.is_empty():
		var sp := hub.site_pos(stable)
		work_site(stable, 0.4)
		await _wait(main, 0.4)
		var world: Node = main.world
		var looks := [{"char": "worker", "shirt": "#2e7d5b", "hat": "beanie", "hat_color": "#c0392b"}, {"char": "farmer", "shirt": "#3d6fb6", "pants": "#6b4a2b", "hat": "cap", "hat_color": "#f2b44a", "scarf": true}]
		var friends: Array = []
		for i in looks.size():
			world._spawn_player(900001 + i, ["Maya", "Tom"][i], Settings.sanitize_appearance(looks[i]), sp + Vector3(-2.6 + 4.6 * float(i), 0.2, 3.9))
			var f := world.players_root.get_node_or_null(str(900001 + i)) as Player
			if f:
				f.rotation.y = 0.0
				friends.append(f)
		await _stand(main, p, sp + Vector3(-0.4, 0.2, 4.0), 0.0)
		if p.rig:
			p.rig.visible = true
		await _wait(main, 0.6)
		for shot_i in 2:
			hub._swing_t = 0.0
			hub.swing_hammer(p, int(stable.id))
			for fi in friends.size():
				(friends[fi] as Player)._show_tool("hammer")
				await _wait(main, 0.07)
			await _wait(main, 0.05 if shot_i == 0 else 0.16)
			_cam(main, sp + Vector3(4.6, 2.3, 8.2), sp + Vector3(-0.2, 1.3, 3.6), 46.0)
			await _snap(main, "friends_hammer_%d" % (shot_i + 1))
			await _wait(main, 0.8)
		_check(friends.size() == 2 and int(stable.w) > int(ceil(float(BuildDefs.STRUCTS["stable"].work) * 0.4)), "three ranchers hammer the stable frame together (the blow of the player counted)")
		for f: Player in friends:
			f.queue_free()
		await _wait(main, 0.3)
	# a frame blocks like the finished building: walk at the stable's back wall
	if not stable.is_empty():
		var sp2 := hub.site_pos(stable)
		var w := Walker.new()
		main.add_child(w)
		p.global_position = sp2 + Vector3(0.0, 0.3, -5.5)
		p.velocity = Vector3.ZERO
		await _wait(main, 0.4)
		var was_bot: bool = p.is_bot
		var was: Node = p.bot
		p.bot = w
		p.is_bot = true
		await _walk_until(main, p, w, Vector2(0, 1), func() -> bool: return p.global_position.z > sp2.z + 1.0, 2.5)
		p.is_bot = was_bot
		p.bot = was
		w.queue_free()
		_check(p.global_position.z < sp2.z - 2.4, "the stable's frame is solid: walking at its back wall stops at it (%.1f m in front of the middle)" % (sp2.z - p.global_position.z))
	# every building: frame, then finished - a clean picture of each
	for r: Array in ROW:
		var id := String(r[0])
		var s := _site_of(id)
		if s.is_empty():
			continue
		var sp := hub.site_pos(s)
		var size: Vector2 = BuildDefs.STRUCTS[id].size
		var far := maxf(size.x, size.y)
		p.global_position = sp + Vector3(far * 0.5 + 1.4, 0.3, far * 0.5 + 2.4)
		p.rotation.y = PI * 0.75
		var view := _open_view(main, sp + Vector3(0, 1.2, 0), far + 4.0, far * 0.35 + 1.6)
		_views[id] = view
		_cam(main, view, sp + Vector3(0, 1.2, 0))
		if not BuildExt.site_done(s):
			if id != "stable":
				work_site(s, 0.4)
				await _wait(main, 0.3)
			await _snap(main, "%s_frame" % id)
			work_site(s, 1.0)
			await _wait(main, 1.6)
		await _snap(main, "%s_finished" % id)
	_check(BuildExt.count_done("greenhouse") == 1 and BuildExt.crop_speed() > 1.0 and BuildExt.pen_bonus("cow") > 0 and BuildExt.pen_bonus("chicken") > 0
		and BuildExt.shop_price("stand", 0.6) > 0.6, "finished buildings give their bonuses")
	# ---- what the finished buildings do, used the way a player uses them (E)
	gui.visible = true
	_own_view(p)
	var well := _site_of("well")
	if not well.is_empty():
		Game.plots[0] = {"t": true, "c": "carrot", "s": 0, "g": 0.0, "w": false}
		Game._mark("plot", 0)
		await _stand(main, p, hub.site_pos(well) + Vector3(0.0, 0.3, 2.3), 0.0)
		var prompt := hub._site_prompt(int(well.id), p)
		await _key(main, KEY_E)
		await _wait(main, 0.7)
		_check(prompt.begins_with("E: Draw water") and bool(Game.plots[0].w), "E at the stone well waters the planted plot (%s)" % prompt)
	var garage := _site_of("garage")
	var car_name := ""
	if not garage.is_empty():
		for cn: Node in main.get_tree().get_nodes_in_group("vehicles"):
			if cn is RigidBody3D and car_name == "":
				for v: Dictionary in Game.vehicles:
					if String(v.name) == String(cn.name) and String(v.type) != "sled":
						car_name = String(cn.name)
						var body := cn as RigidBody3D
						body.linear_velocity = Vector3.ZERO
						body.angular_velocity = Vector3.ZERO
						PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(Vector3.UP, PI), hub.site_pos(garage) + Vector3(0.0, 0.9, 0.0)))
						v["fuel"] = 0.35
						Game._set_fuel_all(car_name, 0.35)
		await _wait(main, 1.5)
		gui.visible = false
		var gs := hub.site_pos(garage)
		_cam(main, _views.get("garage", gs + Vector3(6, 4, 10)), gs + Vector3(0, 1.2, 0))
		await _snap(main, "garage_car")
		# a car is in the way: no piece and no building goes where it stands
		var gcell := BuildRules.cell_of(gs.x, gs.z)
		var car_node := (main.world as Node).get_vehicle(car_name) as Node3D
		if car_node:
			var why := BuildWorld.shapes_reason([[BuildMeshes._box_shape(Vector3(2.0, 1.2, 2.0)), Transform3D(Basis(), car_node.global_position)]], p)
			_check(why == "A car is in the way.", "a car is in the way of a piece: %s (cell %s)" % [why, gcell])
	var cabin := _site_of("cabin")
	if not cabin.is_empty():
		var sp := hub.site_pos(cabin)
		gui.visible = false
		p.global_position = sp + Vector3(-1.6, 0.3, 1.2)
		_cam(main, sp + Vector3(-1.9, 1.8, 1.9), sp + Vector3(0.7, 0.6, -1.5), 78.0)
		await _snap(main, "cabin_struct_inside")
		# E in the guest cabin: the game's own getting-into-bed (walk over, sit, swing the legs up, quilt)
		gui.visible = true
		_own_view(p)
		await _stand(main, p, sp + Vector3(-0.6, 0.3, 0.8), 0.0)
		await _wait(main, 0.5)
		var day0: int = Game.day
		var prompt2 := hub._site_prompt(int(cabin.id), p)
		await _key(main, KEY_E)
		gui.visible = false
		_cam(main, sp + Vector3(-1.9, 1.8, 1.9), sp + Vector3(0.7, 0.6, -1.5), 78.0)
		await _wait(main, 1.7)
		await _snap(main, "cabin_bed_1_sitting")
		await _wait(main, 1.5)
		var lying: bool = p.state == "sleep"
		await _snap(main, "cabin_bed_2_lying")
		await _wait(main, 0.75)
		await _snap(main, "cabin_bed_3_quilt")
		await _wait(main, 2.5)
		_check(prompt2 == "E: Sleep in the guest cabin" and lying and Game.day == day0 + 1, "E in the guest cabin: walked to the bed, lay down, the night passed (day %d -> %d)" % [day0, Game.day])
		if car_name != "":
			var fuel := -1.0
			for v: Dictionary in Game.vehicles:
				if String(v.name) == car_name:
					fuel = float(v.get("fuel", -1.0))
			_check(fuel > 0.99, "the car under the carport has a full tank in the morning (%.2f)" % fuel)
		p.state = "walk"
		await _wait(main, 2.5)
	# ---- the whole showcase by day, and at night
	Game.minutes = 11.0 * 60.0
	await _wait(main, 1.5)
	gui.visible = false
	p.global_position = Vector3(-214.0, 0.3, -57.0)
	_cam(main, Vector3(-214.0, 26.0, -31.0), Vector3(-214.0, 0.0, -62.0), 64.0)
	await _snap(main, "row_day")
	_cam(main, Vector3(-236.0, 13.0, -38.0), Vector3(-228.0, 1.5, -63.0), 62.0)
	await _snap(main, "row_west_day")
	Game.minutes = 21.5 * 60.0
	await _wait(main, 2.5)
	_cam(main, Vector3(-236.0, 13.0, -38.0), Vector3(-228.0, 1.5, -63.0), 62.0)
	await _snap(main, "row_night")
	_cam(main, Vector3(-214.0, 26.0, -31.0), Vector3(-214.0, 0.0, -62.0), 64.0)
	await _snap(main, "row_night_wide")
	_cam(main, _views.get("cabin_pieces", cc + Vector3(8, 6, 12)), cc + Vector3(0.0, 2.6, 1.5))
	await _snap(main, "cabin_night")
	Game.minutes = 11.0 * 60.0
	await _wait(main, 1.0)
	print("[build] TOUR DONE fails=", _fails, " pieces=", BuildExt.pieces.size(), " sites=", BuildExt.sites.size())


static var _views: Dictionary = {}      # building -> the camera spot its day picture was taken from


## The whole flow by real key, wheel and mouse events, on the new land: T, tabs, look, paint, pick, aim,
## left click, number keys, R, F, G, wheel, middle click, right click, fence line, gate, marking out the
## workshop shed, Esc - then E to bring material and E to hammer it up, blow by blow.
static func _hands_on(main: Node, p: Player, hub: BuildHub) -> void:
	var gui: Node = main.ui
	var bm: BuildMode = p.build
	var c := BuildDefs.CELL
	var cell := TRY_CELL
	var mid := Vector3((float(cell.x) + 0.5) * c, BuildRules.base_y(), (float(cell.y) + 0.5) * c)
	gui.visible = true
	_own_view(p)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var here := mid + Vector3(0.6, 0.3, -4.6)        # north of the cell, on the cleared land, looking south
	await _stand(main, p, here, PI)
	# T: the build menu
	await _key(main, KEY_T)
	await _wait(main, 0.7)
	_check(gui.open_panel == BuildMenu.PANEL and bm.active, "T opens the build menu")
	await _snap(main, "menu_1_structures")
	for i in range(1, 4):
		await _click(main, _button(gui.panel_root, BuildMenu.TABS[i]))
		await _wait(main, 0.5)
		await _snap(main, "menu_%d_%s" % [i + 1, String(BuildMenu.TABS[i]).to_lower()])
	_check(bm.menu_tab == 3, "clicking the tabs turns the pages (now on %s)" % BuildMenu.TABS[bm.menu_tab])
	await _click(main, _button(gui.panel_root, "Pieces"))
	await _wait(main, 0.4)
	await _click(main, _button(gui.panel_root, "Plank"))
	await _wait(main, 0.3)
	await _click(main, _button(gui.panel_root, "Barn red"))
	await _wait(main, 0.3)
	_check(bm.look == BuildDefs.LOOK_PLANK and bm.paint == 1, "clicks pick the look (plank) and the paint (barn red)")
	await _click(main, _button(gui.panel_root, "Floor"))
	await _wait(main, 0.5)
	_check(gui.open_panel == "" and bm.tool == "piece" and bm.piece_type == BuildDefs.FLOOR and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "clicking the Floor tile closes the menu and starts placing")
	# aim at the ground: green ghost, left click builds
	await _aim(main, p, mid + Vector3(0.3, 0.0, 0.3))
	await _frames(main, 3)
	_check(bm._slot == [BuildDefs.DECK, cell.x, cell.y] and bm.valid, "looking at the ground snaps a foundation to that cell, ghost green (%s %s)" % [str(bm._slot), bm.reason])
	await _snap(main, "ghost_green")
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	_check(BuildExt.pieces.has(BuildRules.key(BuildDefs.DECK, 0, cell.x, cell.y)), "left click built the foundation")
	await _frames(main, 3)
	_check(not bm.valid and bm.reason.begins_with("Something"), "the ghost turns red on the taken slot: %s" % bm.reason)
	# key 2 = wall; aim near the far edge; F changes the look, G the paint, R turns
	await _key(main, KEY_2)
	_check(bm.piece_type == BuildDefs.WALL, "key 2 picks the wall")
	await _key(main, KEY_F)
	await _key(main, KEY_G)
	await _key(main, KEY_R)
	_check(bm.look == BuildDefs.LOOK_STONE and bm.paint == 2 and bm.turn == 1, "F changes the look (stone), G the paint (sage), R turns (look %d paint %d turn %d)" % [bm.look, bm.paint, bm.turn])
	await _key(main, KEY_F)
	await _key(main, KEY_F)
	await _aim(main, p, mid + Vector3(0.2, 0.14, 1.25))
	await _frames(main, 3)
	_check(bm.look == BuildDefs.LOOK_PLANK and bm._slot == [BuildDefs.EDGE_X, cell.x, cell.y + 1] and bm.valid, "looking near the far edge snaps a wall to that edge (%s %s)" % [str(bm._slot), bm.reason])
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	var wk := BuildRules.key(BuildDefs.EDGE_X, 0, cell.x, cell.y + 1)
	_check(BuildExt.pieces.has(wk) and BuildRules.v_paint(int(BuildExt.pieces.get(wk, 0))) == 2, "left click built the wall, painted sage")
	# wheel up = storey 1; key 1 = floor; looking at the wall puts the floor on top of it
	await _wheel(main, true)
	await _key(main, KEY_1)
	await _aim(main, p, mid + Vector3(0.0, 1.9, 1.38))
	await _frames(main, 3)
	_check(bm.level == 1 and bm.piece_type == BuildDefs.FLOOR and bm._slot == [BuildDefs.DECK, cell.x, cell.y] and bm.valid, "wheel up = storey 1: the floor goes on top of the wall (%s %s)" % [str(bm._slot), bm.reason])
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	var uk := BuildRules.key(BuildDefs.DECK, 1, cell.x, cell.y)
	_check(BuildExt.pieces.has(uk), "left click built the upper floor")
	# a floor with nothing under it: red, with the reason on the bar
	for air: Vector3 in [Vector3(-6.5, 2.94, -1.0), Vector3(-9.0, 3.3, -2.0), Vector3(-8.0, 2.94, 1.5)]:
		await _aim(main, p, mid + air)
		await _frames(main, 3)
		if not bm.valid and bm.reason.begins_with("Needs a wall"):
			break
	_check(not bm.valid and bm.reason.begins_with("Needs a wall"), "a floor in the air is red: %s (slot %s)" % [bm.reason, str(bm._slot)])
	await _snap(main, "ghost_red")
	# middle click repaints (G to honey first), right click takes down - not what holds something up
	await _key(main, KEY_G)
	await _key(main, KEY_G)
	await _key(main, KEY_G)
	await _aim(main, p, mid + Vector3(0.0, 1.2, 1.38))
	await _mouse(main, MOUSE_BUTTON_MIDDLE)
	await _wait(main, 0.4)
	_check(BuildRules.v_paint(int(BuildExt.pieces.get(wk, 0))) == bm.paint and bm.paint == 5, "middle click repainted the wall (%s)" % String(BuildDefs.PAINTS[bm.paint][0]))
	_last_toast = ""
	await _mouse(main, MOUSE_BUTTON_RIGHT)
	await _wait(main, 0.4)
	_check(BuildExt.pieces.has(wk) and _last_toast.contains("rests on this"), "right click on the wall that holds the floor: refused (%s)" % _last_toast)
	await _wheel(main, false)
	await _aim(main, p, mid + Vector3(0.0, 2.8, -1.45))
	await _mouse(main, MOUSE_BUTTON_RIGHT)
	await _wait(main, 0.4)
	await _aim(main, p, mid + Vector3(0.0, 1.2, 1.38))
	await _mouse(main, MOUSE_BUTTON_RIGHT)
	await _wait(main, 0.4)
	_check(bm.level == 0 and not BuildExt.pieces.has(uk) and not BuildExt.pieces.has(wk), "wheel down, then right click took the upper floor and the wall down")
	# nothing is built into things: the builder himself, a fir, a decoration
	await _key(main, KEY_1)
	await _stand(main, p, mid + Vector3(-9.0, 0.3, -3.0), PI)      # the middle of a free cell
	var feet := p.global_position
	await _aim(main, p, Vector3(feet.x, BuildRules.base_y(), feet.z + 0.3))
	await _frames(main, 3)
	_check(not bm.valid and bm.reason.begins_with("You are standing"), "a foundation under the builder's own feet is red: %s" % bm.reason)
	await _snap(main, "ghost_red_self")
	var n_self := BuildExt.pieces.size()
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.3)
	_check(BuildExt.pieces.size() == n_self, "a left click there builds nothing: the host says no too")
	await _stand(main, p, here, PI)
	Game.buildings.append({"id": Game.next_build_id, "type": "snowman", "x": mid.x - 3.0, "z": mid.z, "r": 0.0})
	Game.next_build_id += 1
	Game.buildings_changed.emit()
	await _wait(main, 0.4)
	await _aim(main, p, mid + Vector3(-3.3, 0.0, -0.4))
	await _frames(main, 3)
	_check(not bm.valid and bm.reason == "A decoration is in the way.", "a foundation over a snowman is red: %s" % bm.reason)
	await _snap(main, "ghost_red_decoration")
	Game.request("unbuild", [int(Game.buildings[-1].id)])
	# a fir of the ranch: no foundation at its foot
	var fir := Vector2.INF
	var fir_from := Vector2.ZERO
	for cellv: Vector2i in BuildRules._fixed_trees():
		for t: Array in BuildRules._fixed_trees()[cellv]:
			var tp: Vector2 = t[0]
			var tc := BuildRules.cell_of(tp.x, tp.y)
			if BuildRules.land_reason(BuildDefs.DECK, 0, tc.x, tc.y) != "":
				continue
			for d: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
				var st := tp + d * 6.5
				if RanchSpots.is_land(st.x, st.y, 1.0) and not RanchSpots.blocked(st.x, st.y, 1.0) and BuildRules.obstacle_reason(Rect2(st - Vector2(1.5, 1.5), Vector2(3, 3)), 2) == "" \
						and (fir == Vector2.INF or tp.distance_to(Vector2(mid.x, mid.z)) < fir.distance_to(Vector2(mid.x, mid.z))):
					fir = tp
					fir_from = d
	if fir != Vector2.INF:
		var st := fir + fir_from * 6.5
		await _stand(main, p, Vector3(st.x, 0.3, st.y), atan2(fir_from.x, fir_from.y))
		await _aim(main, p, Vector3(fir.x + fir_from.x * 0.4, BuildRules.base_y(), fir.y + fir_from.y * 0.4))
		await _frames(main, 3)
		_check(not bm.valid and bm.reason == "A tree is in the way.", "a foundation at the foot of a fir is red: %s" % bm.reason)
		await _snap(main, "ghost_red_tree")
		var n_before := BuildExt.pieces.size()
		_last_toast = ""
		await _mouse(main, MOUSE_BUTTON_LEFT)
		await _wait(main, 0.3)
		_check(BuildExt.pieces.size() == n_before, "a left click there builds nothing (%s)" % _last_toast)
		await _stand(main, p, here, PI)
	# take the test foundation down again (right click), then the fence: T, Fences tab, Fence, two clicks
	await _aim(main, p, mid + Vector3(0.3, 0.14, -0.3))
	await _mouse(main, MOUSE_BUTTON_RIGHT)
	await _wait(main, 0.4)
	_check(not BuildExt.pieces.has(BuildRules.key(BuildDefs.DECK, 0, cell.x, cell.y)), "right click took the foundation down, the land is free again")
	await _key(main, KEY_T)
	await _wait(main, 0.6)
	await _click(main, _button(gui.panel_root, "Fences"))
	await _wait(main, 0.4)
	await _click(main, _button(gui.panel_root, "Fence"))
	await _wait(main, 0.5)
	_check(bm.tool == "fence" and bm.piece_type == BuildDefs.FENCE, "T, the Fences tab and the Fence tile start a fence")
	var fa := Vector2i(cell.x - 1, cell.y + 1)
	var fb := Vector2i(cell.x + 1, cell.y + 1)
	await _aim(main, p, Vector3(float(fa.x) * c, BuildRules.base_y(), float(fa.y) * c))
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _aim(main, p, Vector3(float(fb.x) * c, BuildRules.base_y(), float(fb.y) * c))
	await _frames(main, 3)
	await _snap(main, "fence_line_ghost")
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	# a second line down the east side, then the gate on the south side (T, Fences, Fence gate)
	await _aim(main, p, Vector3(float(fb.x) * c, BuildRules.base_y(), float(fb.y) * c))
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _aim(main, p, Vector3(float(fb.x) * c, BuildRules.base_y(), float(fb.y - 1) * c))
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	var fences := 0
	for k: int in BuildExt.pieces:
		if BuildRules.v_type(int(BuildExt.pieces[k])) == BuildDefs.FENCE:
			fences += 1
	_check(fences == 3, "two drawn lines built a fence of %d pieces that joins at the corner" % fences)
	await _key(main, KEY_T)
	await _wait(main, 0.6)
	await _click(main, _button(gui.panel_root, "Fences"))
	await _wait(main, 0.4)
	await _click(main, _button(gui.panel_root, "Fence gate"))
	await _wait(main, 0.5)
	var gk := BuildRules.key(BuildDefs.EDGE_X, 0, cell.x + 1, cell.y + 1)
	await _aim(main, p, BuildRules.slot_pos(gk) + Vector3(0.0, 0.0, -0.1))
	await _frames(main, 3)
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.4)
	_check(BuildExt.pieces.has(gk) and BuildRules.v_type(int(BuildExt.pieces.get(gk, 0))) == BuildDefs.GATE, "the gate stands (%s)" % bm.reason)
	# Esc stops building; E at the gate opens it
	await _key(main, KEY_ESCAPE)
	await _wait(main, 0.3)
	_check(not bm.active and gui.open_panel == "", "Esc stops building (no pause menu on top)")
	await _stand(main, p, BuildRules.slot_pos(gk) + Vector3(0.3, 0.3, -1.5), PI)
	await _wait(main, 0.5)
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(BuildExt.open.has(gk), "E at the gate opens it")
	gui.visible = false
	_cam(main, mid + Vector3(6.5, 3.4, -7.5), mid + Vector3(1.0, 0.6, 1.0))
	await _snap(main, "fence_gate_open")
	gui.visible = true
	_own_view(p)
	# ---- the workshop shed, marked out and hammered up by hand: T, Structures, the tile, a click, E, E, E...
	var sr := row_of("shed")
	var sp := row_pos("shed")
	await _stand(main, p, sp + Vector3(0.8, 0.3, 4.6), 0.0)
	await _key(main, KEY_T)
	await _wait(main, 0.6)
	await _click(main, _button(gui.panel_root, "Structures"))
	await _wait(main, 0.4)
	await _click(main, _button(gui.panel_root, "Workshop shed"))
	await _wait(main, 0.5)
	for i in 4:
		if bm.turn == 2:
			break
		await _key(main, KEY_R)
	await _aim(main, p, sp + Vector3(0.1, 0.0, 0.1))
	await _frames(main, 3)
	_check(bm.tool == "struct" and bm.struct_id == "shed" and bm.turn == 2 and bm._site_g == Vector2i(int(sr[1]), int(sr[2])) and bm.valid, "the shed's ghost stands where the crosshair points, turned to face south (%s %s)" % [str(bm._site_g), bm.reason])
	await _snap(main, "shed_0_ghost")
	await _mouse(main, MOUSE_BUTTON_LEFT)
	await _wait(main, 0.6)
	var shed := _site_of("shed")
	_check(not shed.is_empty() and not bm.active, "left click marked the workshop shed out; build mode is over")
	if shed.is_empty():
		return
	var id := int(shed.id)
	await _stand(main, p, sp + Vector3(0.6, 0.2, 2.9), 0.0)
	await _snap(main, "shed_1_marked")
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	_check(int(shed.wood) == int(BuildDefs.STRUCTS["shed"].wood) and int(shed.stone) == int(BuildDefs.STRUCTS["shed"].stone), "E brought the wood and stone from the ranch storage to the site")
	if p.rig:
		p.rig.visible = true
	var blows := 0
	var shot := {8: "shed_2_frame", 17: "shed_3_walls"}
	while not BuildExt.site_done(shed) and blows < 60:
		blows += 1
		await _key(main, KEY_E)
		if blows == 4:
			gui.visible = false
			await _wait(main, 0.06)
			_cam(main, sp + Vector3(3.0, 1.9, 5.4), sp + Vector3(0.4, 1.25, 2.7), 42.0)
			await _snap(main, "hammer_1")
			await _wait(main, 0.13)
			await _snap(main, "hammer_2")
			gui.visible = true
			_own_view(p)
		await _wait(main, 0.5)
		if shot.has(blows):
			await _snap(main, String(shot[blows]))
	await _wait(main, 1.6)
	_check(BuildExt.site_done(shed) and blows == int(BuildDefs.STRUCTS["shed"].work), "%d blows with E hammered the workshop shed up; it doubles the hammer now (x%d)" % [blows, BuildExt.hammer_power()])
	gui.visible = false
	var view := _open_view(main, sp + Vector3(0, 1.2, 0), 8.5, 3.4)
	_views["shed"] = view
	_cam(main, view, sp + Vector3(0, 1.2, 0))
	await _snap(main, "shed_4_finished")


## A stand-in for the keyboard: walks the player where the test says (the same code path bots use).
class Walker extends Node:
	var move_input := Vector2.ZERO
	var want_jump := false
	var want_sprint := false
	var want_yaw := 0.0
	var want_throw := false


static func _walk_until(main: Node, _p: Player, w: Walker, dir: Vector2, done: Callable, max_sec: float) -> void:
	w.move_input = dir
	var t := 0.0
	while t < max_sec and not done.call():
		await main.get_tree().physics_frame
		t += 1.0 / 60.0
	w.move_input = Vector2.ZERO


## Walk up the cabin stairs on foot: in at the front, round the landing, out on the upper floor.
static func _stairs_walk(main: Node, p: Player, o: Vector2i) -> void:
	var c := BuildDefs.CELL
	var sc := Vector3((float(o.x) + 1.5) * c, BuildRules.base_y(), (float(o.y) + 0.5) * c)    # middle of the stair cell
	var w := Walker.new()
	main.add_child(w)
	var was_bot: bool = p.is_bot
	var was: Node = p.bot
	p.global_position = sc + Vector3(0.75, 0.4, 2.6)
	p.velocity = Vector3.ZERO
	await _wait(main, 0.5)
	p.bot = w
	p.is_bot = true
	_cam(main, sc + Vector3(-3.7, 2.0, 3.9), sc + Vector3(0.4, 1.3, -0.6), 75.0)
	await _walk_until(main, p, w, Vector2(0, -1), func() -> bool: return p.global_position.z < sc.z - 0.95, 5.0)
	var y_landing := p.global_position.y - BuildRules.base_y()
	await _snap(main, "stairs_landing")
	await _walk_until(main, p, w, Vector2(-1, 0), func() -> bool: return p.global_position.x < sc.x - 0.72, 4.0)
	await _walk_until(main, p, w, Vector2(0, 1), func() -> bool: return p.global_position.z > sc.z + 2.6, 6.0)
	await _wait(main, 0.3)
	var y_top := p.global_position.y - BuildRules.base_y()
	p.is_bot = was_bot
	p.bot = was
	w.queue_free()
	_check(absf(y_landing - (BuildDefs.FLOOR_TOP + BuildDefs.STOREY * 0.5)) < 0.3, "walked up the first flight to the landing (%.2f m up)" % y_landing)
	_check(absf(y_top - (BuildDefs.FLOOR_TOP + BuildDefs.STOREY)) < 0.25 and p.global_position.z > sc.z + 2.0, "walked up the stairs onto the upper floor (%.2f m up)" % y_top)
	_cam(main, sc + Vector3(-3.8, BuildDefs.STOREY + 2.0, 4.0), sc + Vector3(0.3, BuildDefs.STOREY + 0.8, 1.2), 75.0)
	await _snap(main, "stairs_top")


# ------------------------------------------------------------------ two PCs
static func _car_under_carport(main: Node, hub: BuildHub) -> String:
	var garage := _site_of("garage")
	if garage.is_empty():
		return ""
	for cn: Node in main.get_tree().get_nodes_in_group("vehicles"):
		if cn is RigidBody3D:
			for v: Dictionary in Game.vehicles:
				if String(v.name) == String(cn.name) and String(v.type) != "sled":
					var body := cn as RigidBody3D
					body.linear_velocity = Vector3.ZERO
					body.angular_velocity = Vector3.ZERO
					PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(Vector3.UP, PI), hub.site_pos(garage) + Vector3(0.0, 0.9, 0.0)))
					v["fuel"] = 0.35
					Game._set_fuel_all(String(cn.name), 0.35)
					return String(cn.name)
	return ""


static func _host(main: Node, p: Player, hub: BuildHub) -> void:
	_rich()
	Game.minutes = 11.0 * 60.0
	await clear_land(main, p)
	await _wait(main, 2.0)
	_rich()
	var o := CABIN_AT
	var cc := cabin_centre(o)
	build_cabin(o)
	BuildExt.free_reach = true
	Game.request("build_fence", [TRY_CELL.x - 1, TRY_CELL.y, TRY_CELL.x + 1, TRY_CELL.y])
	Game.request("build_door", [BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y + 2)])
	BuildExt.free_reach = false
	mark_row()
	for id: String in ["well", "garage", "cabin"]:
		work_site(_site_of(id), 1.0)
	Game.plots[0] = {"t": true, "c": "carrot", "s": 0, "g": 0.0, "w": false}
	Game._mark("plot", 0)
	await _wait(main, 0.5)
	var car := _car_under_carport(main, hub)
	var shed := _site_of("shed")
	var sp := hub.site_pos(shed)
	p.global_position = sp + Vector3(-1.2, 0.2, 2.9)
	p.rotation.y = 0.0
	print("[build] HOST READY pieces=", BuildExt.pieces.size(), " sites=", BuildExt.sites.size(), " open=", BuildExt.open.size(), " car=", car)
	# keep the world running while the friend joins late and works; hammer along; go to bed when he does
	var t := 0.0
	var last := ""
	var slept := false
	var day0: int = Game.day
	while t < 170.0:
		await _wait(main, 0.6)
		t += 0.6
		shed = _site_of("shed")
		if not shed.is_empty() and int(shed.w) > 0 and not BuildExt.site_done(shed):
			hub.swing_hammer(p, int(shed.id))        # the friend started: hammer with him
		if not slept and Game.sleeping.size() > 0 and not Game.sleeping.has(Net.my_id()):
			slept = true
			var cabin := _site_of("cabin")
			p.global_position = hub.site_pos(cabin) + Vector3(0.8, 0.3, 0.6)
			await _wait(main, 0.3)
			hub._site_use(int(cabin.id), p)           # E in the guest cabin, the second bed
		var fuel := -1.0
		for v: Dictionary in Game.vehicles:
			if String(v.name) == car:
				fuel = float(v.get("fuel", -1.0))
		var line := "pieces=%d sites=%d open=%d shed=%d plot0_wet=%s well_left=%d day=%d fuel=%.2f state=%s at_shed=%.1fm" % [BuildExt.pieces.size(), BuildExt.sites.size(), BuildExt.open.size(),
			int(shed.w) if not shed.is_empty() else -1, str(bool(Game.plots[0].w)), BuildExt.well_left(), Game.day, fuel, p.state, snappedf(p.global_position.distance_to(sp), 0.5)]
		if line != last:
			last = line
			print("[build] HOST NOW ", line)
		if Game.day > day0 and Net.players.size() <= 1 and t > 60.0:
			break
	print("[build] HOST END ", last)


static func _friend(main: Node, p: Player, hub: BuildHub) -> void:
	var tree := main.get_tree()
	await _wait(main, 4.0)
	var o := CABIN_AT
	var cc := cabin_centre(o)
	var gui: Node = main.ui
	# joined late: everything the host built must be here already - on land that was cleared before I came
	_check(RanchSpots.is_land(cc.x, cc.z, 1.0) and LandExt.cleared(0) and LandExt.cleared(1) and LandExt.cleared(2), "late joiner: the cleared parcels are ranch land here too")
	_check(BuildExt.pieces.size() == 44, "late joiner has every piece (%d of 44)" % BuildExt.pieces.size())
	_check(BuildExt.sites.size() == ROW.size() and BuildExt.count_done("well") == 1 and BuildExt.count_done("garage") == 1 and BuildExt.count_done("cabin") == 1, "late joiner has the eight building sites, three of them finished")
	var dk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y + 2)
	_check(BuildExt.open.has(dk), "late joiner sees the door open")
	_check(hub._shown.size() == BuildExt.pieces.size() and hub._site_nodes.size() == ROW.size() and hub._doors.size() == 2 and hub._mm.has(BuildHub.DOOR_LEAF_KIND), "late joiner's picture shows it: %d pieces, %d sites, %d doors" % [hub._shown.size(), hub._site_nodes.size(), hub._doors.size()])
	p.global_position = cc + Vector3(5.0, 0.3, 9.0)
	_cam(main, _open_view(main, cc + Vector3(0, 2.6, 1.5), 13.0, 5.5), cc + Vector3(0.0, 2.6, 1.5))
	await _snap(main, "friend_sees_cabin")
	# the friend builds: from far away the host says no, from close by yes
	var c := BuildDefs.CELL
	var cell := TRY_CELL
	var mid := Vector3((float(cell.x) + 0.5) * c, BuildRules.base_y(), (float(cell.y) + 0.5) * c)
	var n0 := BuildExt.pieces.size()
	var wood0 := int(Game.inventory.get("wood", 0))
	p.global_position = mid + Vector3(60.0, 0.3, 30.0)
	await _wait(main, 1.2)
	_last_toast = ""
	Game.request("build_put", [BuildDefs.FLOOR, BuildDefs.DECK, 0, cell.x, cell.y, 0, BuildDefs.LOOK_PLANK, 0])
	await _wait(main, 1.0)
	_check(BuildExt.pieces.size() == n0 and _last_toast.begins_with("Too far away"), "from 67 m away the host refuses the friend's floor: %s" % _last_toast)
	p.global_position = mid + Vector3(0.5, 0.3, 5.0)
	await _wait(main, 1.2)
	Game.request("build_put", [BuildDefs.FLOOR, BuildDefs.DECK, 0, cell.x, cell.y, 0, BuildDefs.LOOK_PLANK, 0])
	await _wait(main, 1.0)
	_check(BuildExt.pieces.size() == n0 + 1 and int(Game.inventory.get("wood", 0)) == wood0 - 2, "from close by the friend built a floor and the ranch paid 2 wood")
	Game.request("build_put", [BuildDefs.FLOOR, BuildDefs.DECK, 1, cell.x + 1, cell.y, 0, 1, 0])
	await _wait(main, 0.8)
	_check(BuildExt.pieces.size() == n0 + 1, "the host refused the friend's floating floor")
	# standing on the spot: the host will not build a wall through the friend
	p.global_position = BuildRules.slot_pos(BuildRules.key(BuildDefs.EDGE_X, 0, cell.x, cell.y + 1)) + Vector3(0.0, 0.2, 0.0)
	await _wait(main, 1.2)
	_last_toast = ""
	Game.request("build_put", [BuildDefs.WALL, BuildDefs.EDGE_X, 0, cell.x, cell.y + 1, 0, 1, 0])
	await _wait(main, 1.0)
	_check(BuildExt.pieces.size() == n0 + 1 and _last_toast.contains("standing"), "the host does not build a wall through the friend who stands there: %s" % _last_toast)
	p.global_position = mid + Vector3(0.5, 0.3, 5.0)
	await _wait(main, 1.0)
	Game.request("build_take", [BuildRules.key(BuildDefs.DECK, 0, cell.x, cell.y)])
	await _wait(main, 1.0)
	_check(BuildExt.pieces.size() == n0, "the friend took the floor down again")
	# the door: E, standing at it
	gui.visible = true
	_own_view(p)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _stand(main, p, BuildRules.slot_pos(dk) + Vector3(0.2, 0.3, 1.6), 0.0)
	await _wait(main, 0.8)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(not BuildExt.open.has(dk), "E at the cabin door: the friend shut it for everybody")
	# the stone well from the friend's PC: the plot is wet at once, here and on the host
	var well := _site_of("well")
	_check(not bool(Game.plots[0].w), "the carrot plot is dry before the friend draws water")
	await _stand(main, p, hub.site_pos(well) + Vector3(0.0, 0.3, 2.3), 0.0)
	await _wait(main, 0.8)
	var t0 := Time.get_ticks_msec()
	await _key(main, KEY_E)
	var guard := 0
	while not bool(Game.plots[0].w) and guard < 120:
		guard += 1
		await tree.process_frame
	var ms := Time.get_ticks_msec() - t0
	await _wait(main, 0.4)
	_check(bool(Game.plots[0].w) and ms < 700 and BuildExt.well_left() == BuildDefs.WELL_USES_PER_DAY - 1, "E at the stone well from the friend's PC: the plot is wet after %d ms, %d buckets left shown here" % [ms, BuildExt.well_left()])
	# hammering together: the friend brings the material and starts, the host joins in
	var shed := _site_of("shed")
	var id := int(shed.id)
	var sp := hub.site_pos(shed)
	await _stand(main, p, sp + Vector3(1.2, 0.2, 2.9), 0.0)
	await _wait(main, 0.6)
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	shed = BuildExt.site_by_id(id)
	_check(int(shed.wood) == int(BuildExt.site_def(shed).wood), "E: the friend brought the wood to the site")
	if p.rig:
		p.rig.visible = true
	var mine := 0
	guard = 0
	while not BuildExt.site_done(BuildExt.site_by_id(id)) and guard < 80:
		guard += 1
		mine += 1
		await _key(main, KEY_E)
		if mine == 5 or mine == 6:
			gui.visible = false
			await _wait(main, 0.1)
			_cam(main, sp + Vector3(-3.6, 2.1, 5.6), sp + Vector3(0.0, 1.25, 2.7), 50.0)
			await _snap(main, "two_pcs_hammering_%d" % (mine - 4))
			gui.visible = true
			_own_view(p)
		await _wait(main, 0.5)
	await _wait(main, 0.8)
	var host_node := Game._player_node(1)
	_check(BuildExt.site_done(BuildExt.site_by_id(id)) and mine < int(BuildDefs.STRUCTS["shed"].work), "the shed stands after %d blows of the friend - the host hammered the other %d (two together are faster)" % [mine, int(BuildDefs.STRUCTS["shed"].work) - mine])
	_check(host_node != null and host_node.global_position.distance_to(sp) < 6.0, "the host stood at the frame with the friend")
	gui.visible = false
	_cam(main, _open_view(main, sp + Vector3(0, 1.2, 0), 8.5, 3.4), sp + Vector3(0, 1.2, 0))
	await _snap(main, "friend_built_shed")
	# the carport: the car under it is at 35 %; the friend sleeps in the guest cabin, the host follows, morning comes
	var car: Vehicle = null
	var garage := _site_of("garage")
	for cn: Node in tree.get_nodes_in_group("vehicles"):
		if cn is Vehicle and BuildRules.site_rect(garage).has_point(Vector2((cn as Node3D).global_position.x, (cn as Node3D).global_position.z)):
			car = cn as Vehicle
	_check(car != null and car.fuel < 0.5, "the friend sees a car under the carport with a third of a tank (%.2f)" % (car.fuel if car else -1.0))
	var cabin := _site_of("cabin")
	var cp := hub.site_pos(cabin)
	gui.visible = true
	_own_view(p)
	await _stand(main, p, cp + Vector3(0.6, 0.3, 0.4), PI)
	await _wait(main, 0.6)
	var day0: int = Game.day
	await _key(main, KEY_E)
	gui.visible = false
	_cam(main, cp + Vector3(2.0, 1.8, 2.0), cp + Vector3(-0.9, 0.7, -1.5), 72.0)
	await _wait(main, 3.4)
	var lying: bool = p.state == "sleep"
	await _wait(main, 3.0)
	await _snap(main, "two_pcs_in_bed")
	guard = 0
	while Game.day == day0 and guard < 40:
		guard += 1
		await _wait(main, 0.5)
	await _wait(main, 1.0)
	_check(lying and Game.day == day0 + 1, "the friend lay down in the guest cabin (life seat's bed moves), the host followed, the night passed")
	_check(car != null and car.fuel > 0.99, "morning: the car under the carport shows a full tank on the friend's PC too (%.2f)" % (car.fuel if car else -1.0))
	print("[build] FRIEND DONE fails=", _fails)


# ------------------------------------------------------------------ save, forget, load
static func _save_check(main: Node, p: Player, hub: BuildHub) -> void:
	_rich()
	await clear_land(main, p)
	await _wait(main, 2.0)
	_rich()
	var o := CABIN_AT
	p.global_position = cabin_centre(o) + Vector3(3.0, 0.3, 9.0)
	build_cabin(o)
	BuildExt.free_reach = true
	Game.request("build_fence", [TRY_CELL.x - 1, TRY_CELL.y, TRY_CELL.x + 1, TRY_CELL.y])
	var dk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y + 2)
	Game.request("build_door", [dk])
	BuildExt.free_reach = false
	mark_row()
	work_site(_site_of("shed"), 1.0)
	work_site(_site_of("stable"), 0.4)
	work_site(_site_of("well"), 1.0)
	await _wait(main, 0.5)
	var before_p := BuildExt.pieces.duplicate()
	var before_s := JSON.stringify(BuildExt._sites_packed())
	# a private folder for this test: the real saves are never touched
	var keep_dir: String = Game.save_dir
	var keep_nosave: bool = Settings.cl_nosave
	Game.save_dir = "user://saves_buildtest_%d" % (Time.get_ticks_usec() % 100000)
	Settings.cl_nosave = false
	var saved: bool = Game.save_game()
	_check(saved, "the game saved into the private test folder")
	BuildExt.apply_state({})
	await _wait(main, 0.3)
	_check(hub._shown.is_empty() and hub._site_nodes.is_empty(), "after forgetting, nothing is drawn")
	var loaded: bool = Game.load_game(false)
	await _wait(main, 0.5)
	_check(loaded and BuildExt.pieces == before_p and before_p.size() == 44, "after loading, every piece is back (%d)" % BuildExt.pieces.size())
	_check(JSON.stringify(BuildExt._sites_packed()) == before_s and BuildExt.sites.size() == ROW.size(), "after loading, the eight building sites are back with their progress")
	_check(BuildExt.open.has(dk), "after loading, the door is still open")
	_check(hub._shown.size() == before_p.size() and hub._site_nodes.size() == BuildExt.sites.size(), "after loading, it is all drawn again")
	_check(LandExt.cleared(0) and LandExt.cleared(1) and LandExt.cleared(2) and BuildRules.drop_floating(BuildExt.pieces.duplicate()).is_empty(), "after loading, the cleared land is still ranch land and nothing floats")
	# an old save from before building existed still loads (same folder, the build part cut out)
	var path := "%s/ranch.json" % Game.save_dir
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and (d as Dictionary).get("ext") is Dictionary:
		((d as Dictionary)["ext"] as Dictionary).erase("build")
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
		var ok: bool = Game.load_game(false)
		await _wait(main, 0.3)
		_check(ok and BuildExt.pieces.is_empty() and BuildExt.sites.is_empty() and hub._shown.is_empty(), "an old save without a build loads as an empty ranch")
	for fn: String in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp"]:
		if FileAccess.file_exists("%s/%s" % [Game.save_dir, fn]):
			DirAccess.remove_absolute("%s/%s" % [Game.save_dir, fn])
	DirAccess.remove_absolute(Game.save_dir)
	Game.save_dir = keep_dir
	Settings.cl_nosave = keep_nosave
	print("[build] SAVE CHECK DONE fails=", _fails)


# ------------------------------------------------------------------ 400 pieces: what does it cost to draw
## Lays `n` pieces as rows of two-storey rooms (floors, log / plank / stone walls, doors, windows, roofs) on
## the cleared parcels (which the test clears first if they are still wild). Host only.
static func fill(n: int) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var p := tree.get_first_node_in_group("local_player") as Player if tree else null
	if p == null:
		return 0
	for i: int in PARCELS:
		if not LandExt.cleared(i):
			clear_parcel(p, i)
	var n0 := BuildExt.pieces.size()
	var was := BuildExt._quiet
	BuildExt._quiet = true
	_rich()
	var D := BuildDefs.DECK
	var ox := -93
	var oz := -23
	for l in 3:
		for i in 26:
			for j in 3:
				if BuildExt.pieces.size() - n0 >= n:
					break
				var x := ox + i
				var z := oz + j
				if l < 2:
					_put(BuildDefs.FLOOR, D, l, x, z, 0, (i + j) % 3)
					var wt: int = [BuildDefs.WALL, BuildDefs.WALL_WINDOW, BuildDefs.WALL, BuildDefs.WALL_DOOR][(i * 3 + j) % 4]
					_put(wt, BuildDefs.EDGE_X, l, x, z, 0, (i + l) % 3, (i + j) % 8)
					_put(BuildDefs.WALL if (i + j) % 3 > 0 else BuildDefs.HALF_WALL, BuildDefs.EDGE_Z, l, x, z, 0, (j + l) % 3, (i * 2 + j) % 8)
				else:
					_put([BuildDefs.ROOF, BuildDefs.ROOF_FLAT, BuildDefs.ROOF_RIDGE, BuildDefs.ROOF_CORNER][(i + j) % 4], D, l, x, z, (i + j) % 4, 0, (i + j) % 8)
	BuildExt._quiet = was
	return BuildExt.pieces.size() - n0


static func _measure(main: Node, sec: float) -> Array:
	var tree := main.get_tree()
	var frames := 0
	var draws := 0
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < sec:
		await tree.process_frame
		frames += 1
		draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(1, frames))
	return [draws / maxi(1, frames), ms, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]


static func _fill(main: Node, p: Player, hub: BuildHub) -> void:
	Game.minutes = 11.0 * 60.0
	for i: int in PARCELS:
		clear_parcel(p, i)
	await _wait(main, 4.0)
	await _settle(main, p)
	var c := Vector3(-240.0, BuildRules.base_y(), -64.0)
	p.global_position = c + Vector3(0.0, 0.3, 14.0)
	_cam(main, c + Vector3(6.0, 24.0, 36.0), c + Vector3(0, 2.0, 0), 62.0)
	await _wait(main, 3.0)
	var a: Array = await _measure(main, 4.0)
	var t0 := Time.get_ticks_usec()
	var made := fill(400)
	var t_put := float(Time.get_ticks_usec() - t0) / 1000.0
	await main.get_tree().process_frame
	var t1 := Time.get_ticks_usec()
	hub.rebuild_all()
	var t_redraw := float(Time.get_ticks_usec() - t1) / 1000.0
	await _wait(main, 2.0)
	var b: Array = await _measure(main, 4.0)
	await _snap(main, "fill_400")
	var bytes := var_to_bytes(BuildExt.state()).size()
	print("[build] FILL pieces=%d kinds=%d blocks=%d doors=%d" % [made, hub._mm.size(), hub._bodies.size(), hub._doors.size()])
	print("[build] FILL draw calls %d -> %d (+%d)   frame %.2f ms -> %.2f ms   nodes %d -> %d   primitives %d -> %d" % [int(a[0]), int(b[0]), int(b[0]) - int(a[0]), float(a[1]), float(b[1]), int(a[2]), int(b[2]), int(a[3]), int(b[3])])
	print("[build] FILL host work: placing %d pieces %.1f ms in all (%.2f ms each: rules, things in the way, cost, change list), full redraw %.1f ms, late-join state %d bytes" % [made, t_put, t_put / maxf(1.0, float(made)), t_redraw, bytes])
