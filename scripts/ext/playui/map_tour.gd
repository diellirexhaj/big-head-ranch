extends RefCounted
## The map screen's picture tour (ui1 seat): `--shot ext_nav_map` on today's map, add `--newmap` for Evergreen
## Valley. Both window sizes in one run (1600x900, then 1280x720). Pictures: shots/full/ui1_map_<w>_<old|new>_*.png.
## Prints "[map] CHECK ..." lines (places, roads, route, pins) for the log.

const MapData := preload("res://scripts/ext/playui/map_data.gd")
const MapPins := preload("res://scripts/ext/playui/map_pins.gd")


static func _shot(tree: SceneTree, path: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_viewport().get_texture().get_image().save_png(path)
	print("[map] picture ", path.get_file())


static func _view(ui: Node) -> Control:
	for c in (ui.get("panel_root") as Control).get_children():
		if c.name == "MapView":
			return c as Control
	return null


static func run(mode: String, main: Node, player: Node3D) -> void:
	if mode.begins_with("nav_map_host"):
		await _host(main, player)
		return
	if mode.begins_with("nav_map_friend"):
		await _friend(main, player)
		return
	var tree: SceneTree = main.get_tree()
	var ui: Node = main.ui
	ui.visible = true
	Game.minutes = 11.0 * 60.0
	Settings.tutorial_step = Settings.TUTORIAL.size()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	var tag := "new" if MapData.new_map() else "old"
	await tree.create_timer(4.0).timeout   # the top-down map picture is rendered 2 s after the world
	var t0 := Time.get_ticks_usec()
	MapData.reset()
	MapData.ensure()
	print("[map] CHECK data %s: %d places, %d roads, %d areas, %d streets, %d buildings, built in %d ms" % [tag,
		MapData.places().size(), MapData.roads().size(), MapData.areas().size(), MapData.streets().size(),
		MapData.buildings().size(), (Time.get_ticks_usec() - t0) / 1000])
	for chip: String in MapData.CHIPS:
		print("[map] CHECK chip %s = %d" % [chip, MapData.count(chip)])
	var me := Vector2(player.global_position.x, player.global_position.z)
	var sizes := [Vector2i(1600, 900), Vector2i(1280, 720)]
	if "only900" in mode:
		sizes = [Vector2i(1600, 900)]
	for sz: Vector2i in sizes:
		DisplayServer.window_set_size(sz)
		await tree.create_timer(0.8).timeout
		var pre := "res://shots/full/ui1_map_%d_%s_" % [sz.x, tag]
		NavExt.stop_guiding()
		ui.call("open_map")
		await tree.create_timer(0.6).timeout
		var v := _view(ui)
		if v == null:
			print("[map] CHECK FAIL: the map screen did not open")
			break
		await _shot(tree, pre + "1_open.png")
		# the whole valley
		v.set("center", MapData.bounds().get_center())
		v.set("mpp", v.call("_max_mpp"))
		v.call("_base_xf")
		v.call("_layout")
		await tree.create_timer(0.4).timeout
		await _shot(tree, pre + "2_far.png")
		# filters: shops and food only, middle zoom over the busiest town
		var town := _busiest(MapData.places())
		v.set("center", town)
		v.set("mpp", 2.0)
		v.call("_toggle_chip", "shops")
		v.call("_toggle_chip", "food")
		await tree.create_timer(0.4).timeout
		await _shot(tree, pre + "3_filter_shops_food.png")
		v.call("_toggle_chip", "all")
		# search
		var s: LineEdit = v.get("_search")
		s.grab_focus()
		s.text = "ge"
		v.call("_on_search", "ge")
		await tree.create_timer(0.3).timeout
		await _shot(tree, pre + "4_search.png")
		var res: Array = v.get("_res")
		print("[map] CHECK search 'ge' -> %d rows: %s" % [res.size(), ", ".join(PackedStringArray(res.map(func(p: Dictionary) -> String: return String(p.name))))])
		var pick := 0
		for i in res.size():
			if "General" in String(res[i].name) or "general" in String(res[i].name).to_lower():
				pick = i
				break
		v.set("_res_pick", pick)
		v.call("_pick_result", pick)
		await tree.create_timer(0.5).timeout
		await _shot(tree, pre + "5_card.png")
		# set the route and look at the whole of it
		var sel: Dictionary = v.get("_sel")
		if not sel.is_empty():
			v.call("route_to", sel)
		await tree.create_timer(1.2).timeout
		var route: PackedVector2Array = NavExt.hud.route if NavExt.hud else PackedVector2Array()
		print("[map] CHECK route to %s: %d points, %d m" % [String(sel.get("place", {}).get("name", "?")), route.size(), int(MapData.length(route))])
		_frame(v, route, me)
		await tree.create_timer(0.5).timeout
		await _shot(tree, pre + "6_route.png")
		# drop a pin with the right mouse button 40 % of the way to the right edge and down a bit
		var at: Vector2 = v.size * Vector2(0.7, 0.62)
		v.call("_right_click", at)
		await tree.create_timer(1.2).timeout
		print("[map] CHECK pins: %d mine, tracked = %s" % [MapPins.mine().size(), NavExt.hud.dest_id if NavExt.hud else "-"])
		_frame(v, NavExt.hud.route if NavExt.hud else PackedVector2Array(), me)
		await tree.create_timer(0.5).timeout
		await _shot(tree, pre + "7_pin.png")
		# near: streets, doors, buildings, a name tag
		v.call("close_card")
		v.set("center", town)
		v.set("mpp", 0.8)
		v.call("_base_xf")
		await tree.create_timer(0.3).timeout
		var hits: Array = v.get("_hits")
		for h: Array in hits:
			if String(h[2].get("type", "")) == "place":
				v.set("_hover", h[2])
				break
		(v.get("_over") as Control).queue_redraw()
		await tree.create_timer(0.3).timeout
		await _shot(tree, pre + "8_near.png")
		# back to the game: the minimap and the arrow follow the pin
		ui.call("_close_panel")
		await tree.create_timer(2.0).timeout
		await _shot(tree, pre + "9_play_pin.png")
		for pn: Dictionary in MapPins.mine():
			MapPins.remove(int(pn.slot))
		await tree.create_timer(0.3).timeout
	print("[map] TOUR DONE")
	tree.quit()


## Two-PC check, the host's half: waits for the friend, drops two pins near them, stays a while.
static func _host(main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	var t := 0.0
	while tree.get_nodes_in_group("players").size() < 2 and t < 400.0:
		await tree.create_timer(1.0).timeout
		t += 1.0
	await tree.create_timer(3.0).timeout
	var me := Vector2(player.global_position.x, player.global_position.z)
	MapPins.drop(me + Vector2(60, -40))
	await tree.create_timer(0.5).timeout
	MapPins.drop(me + Vector2(-50, 70))
	print("[map] HOST pins dropped: %d" % MapPins.mine().size())
	await tree.create_timer(70.0).timeout
	tree.quit()


## Two-PC check, the friend's half: sees the host's pins and dot, drops a pin (the host must take it and send it
## back), opens the host's card, routes to the host; pictures shots/full/ui1_map_friend_*.png.
static func _friend(main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	var ui: Node = main.ui
	ui.visible = true
	Settings.tutorial_step = Settings.TUTORIAL.size()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	var host_name := Net.player_name(1)
	var t := 0.0
	while MapPins.of_name(host_name).size() < 2 and t < 60.0:
		await tree.create_timer(1.0).timeout
		t += 1.0
	print("[map] FRIEND sees %d pins of %s" % [MapPins.of_name(host_name).size(), host_name])
	var me := Vector2(player.global_position.x, player.global_position.z)
	MapPins.drop(me + Vector2(30, 30))
	await tree.create_timer(2.0).timeout
	var mine := MapPins.mine().size()
	print("[map] FRIEND CHECK %s: own pin came back from the host (%d)" % ["OK" if mine == 1 else "FAIL", mine])
	ui.call("open_map")
	await tree.create_timer(0.8).timeout
	var v := _view(ui)
	if v == null:
		print("[map] FRIEND CHECK FAIL: no map screen")
		tree.quit()
		return
	v.set("mpp", 0.6)
	v.call("_base_xf")
	await tree.create_timer(0.5).timeout
	await _shot(tree, "res://shots/full/ui1_map_friend_1_pins.png")
	var fr: Array = v.call("_friends")
	if fr.is_empty():
		print("[map] FRIEND CHECK FAIL: the host's dot is not on the map")
	else:
		v.call("_open_card", fr[0])
		await tree.create_timer(0.4).timeout
		v.call("route_to", v.get("_sel"))
		await tree.create_timer(1.5).timeout
		await _shot(tree, "res://shots/full/ui1_map_friend_2_host_card.png")
		print("[map] FRIEND CHECK OK: routing to %s (%s)" % [String(fr[0].name), NavExt.hud.dest_id if NavExt.hud else "-"])
	# then the host's farther pin: the guide chevron and the minimap lead there
	var hp := MapPins.of_name(host_name)
	if not hp.is_empty():
		var far: Dictionary = hp[0]
		for q: Dictionary in hp:
			if (q.pos as Vector2).distance_to(me) > (far.pos as Vector2).distance_to(me):
				far = q
		v.call("route_to", {"type": "pin", "slot": int(far.slot), "pos": far.pos, "owner": host_name, "mine": false,
			"track_id": "pin_%s_%d" % [host_name, int(far.slot)]})
		await tree.create_timer(1.2).timeout
	ui.call("_close_panel")
	await tree.create_timer(1.5).timeout
	await _shot(tree, "res://shots/full/ui1_map_friend_3_play.png")
	print("[map] FRIEND DONE")
	tree.quit()


## The middle of the most crowded square kilometre (a town), for the filter and near pictures.
static func _busiest(places: Array) -> Vector2:
	var best := Vector2.ZERO
	var bn := -1
	for p: Dictionary in places:
		var n := 0
		for q: Dictionary in places:
			if (p.pos as Vector2).distance_to(q.pos) < 200.0:
				n += 1
		if n > bn:
			bn = n
			best = p.pos
	return best


## Centre and zoom the map on a route (and you).
static func _frame(v: Control, route: PackedVector2Array, me: Vector2) -> void:
	var r := Rect2(me, Vector2.ZERO)
	for q in route:
		r = r.expand(q)
	r = r.grow(60.0)
	var s: Vector2 = v.size - Vector2(500, 200) * float(v.get("_k"))
	v.set("center", r.get_center() + Vector2(180, 0) * float(v.get("_k")) * maxf(r.size.x / s.x, r.size.y / s.y))
	v.set("mpp", clampf(maxf(r.size.x / s.x, r.size.y / s.y), 0.35, float(v.call("_max_mpp"))))
	v.call("_base_xf")
	(v.get("_over") as Control).queue_redraw()
