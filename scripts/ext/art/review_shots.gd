extends RefCounted
## The final art/UI review tour (art seat): `--shot ext_art_review` (host, --new --nosave, the new map), at the
## window's size (run it at 1920x1080). Every screen a player sees, one picture each: play screen on foot, the
## radial wheel, backpack, journal, map (open, whole valley, chips, card, route), the shops, the order board, a
## receipt, pause, settings, help, the Ranch Office, Hearth & Home inside, the play screen in a car and in a
## plane, then the title screen, its Host and Join cards, the character screen and the loading card.
## Saves shots/full/art_rev_<nn>_<name>.png, prints "[artrev] ..." lines. Every step is skipped (with a line)
## when its screen's code is not there.

const MapData := preload("res://scripts/ext/playui/map_data.gd")
static var _n := 0


static func _save(main: Node, name: String) -> void:
	await RenderingServer.frame_post_draw
	_n += 1
	var path := ProjectSettings.globalize_path("res://shots/full/art_rev_%02d_%s.png" % [_n, name])
	main.get_viewport().get_texture().get_image().save_png(path)
	print("[artrev] saved %02d %s" % [_n, name])


static func _wait(main: Node, s: float) -> void:
	await main.get_tree().create_timer(s).timeout


static func run(_mode: String, main: Node, pl: Node3D) -> void:
	var tree := main.get_tree()
	var ui: Node = main.ui
	var p := pl as Player
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	for f: String in DirAccess.get_files_at("res://shots/full"):
		if f.begins_with("art_rev_"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("res://shots/full/" + f))
	Game.minutes = 11.0 * 60.0
	Game.wallet = 125000
	await _wait(main, 2.0)
	ui.visible = true
	await _wait(main, 1.5)
	await _save(main, "hud_foot")
	# Q: the radial wheel
	var wk := ui.get_node_or_null("WheelKeys")
	if wk:
		wk.call("open_wheel", true)
		await _wait(main, 0.6)
		await _save(main, "wheel")
		wk.call("close_wheel", false)
		await _wait(main, 0.3)
	else:
		print("[artrev] skip wheel: no WheelKeys")
	# I: the backpack screen
	BackpackScreen.open(ui)
	await _wait(main, 0.7)
	await _save(main, "backpack")
	ui.call("_close_panel")
	await _wait(main, 0.4)
	# J: the journal
	StoryExt.open_journal()
	await _wait(main, 0.8)
	await _save(main, "journal")
	ui.call("_close_panel")
	await _wait(main, 0.4)
	# M: the map screen
	NavExt.stop_guiding()
	ui.call("open_map")
	await _wait(main, 0.8)
	await _save(main, "map_open")
	var v: Control = null
	for c in (ui.get("panel_root") as Control).get_children():
		if c.name == "MapView":
			v = c as Control
	if v:
		v.set("center", MapData.bounds().get_center())
		v.set("mpp", v.call("_max_mpp"))
		v.call("_base_xf")
		v.call("_layout")
		await _wait(main, 0.5)
		await _save(main, "map_valley")
		v.call("_toggle_chip", "shops")
		v.call("_toggle_chip", "food")
		await _wait(main, 0.4)
		await _save(main, "map_chips")
		v.call("_toggle_chip", "all")
		v.call("_on_search", "general")
		await _wait(main, 0.3)
		var res: Array = v.get("_res")
		if not res.is_empty():
			v.set("_res_pick", 0)
			v.call("_pick_result", 0)
			await _wait(main, 0.5)
			await _save(main, "map_card")
			var sel: Dictionary = v.get("_sel")
			if not sel.is_empty():
				v.call("route_to", sel)
				await _wait(main, 1.2)
				await _save(main, "map_route")
	else:
		print("[artrev] skip map views: no MapView")
	ui.call("_close_panel")
	await _wait(main, 0.6)
	await _save(main, "hud_route")
	NavExt.stop_guiding()
	# the shops
	for sid: String in ["general", "livestock", "dealer", "hardware", "clothes", "bank"]:
		ui.call("open_shop", sid)
		await _wait(main, 0.9)
		await _save(main, "shop_" + sid)
		ui.call("_close_panel")
		await _wait(main, 0.4)
	# the order board and a receipt
	if OrdersNet.inst and OrdersNet.inst._ui:
		OrdersExt.day = -1
		OrdersExt.host_morning()
		var back := p.global_position if p else Vector3.ZERO
		if p and OrdersNet.inst.board_pos.is_finite():   # the page closes when you walk 8 m away from the board
			p.global_position = OrdersNet.inst.board_pos + Vector3(0, 0.3, 1.6)
			await _wait(main, 0.6)
		OrdersNet.inst._ui.open_board()
		await _wait(main, 0.6)
		await _save(main, "order_board")
		OrdersNet.inst._ui.close_board()
		if p:
			p.global_position = back
		await _wait(main, 0.6)
		OrdersNet.inst._ui.show_receipt("Holly's General & Seed", [["Eggs, dozen x 4", 450, 1800, false], ["Milk, bottle x 6", 300, 1800, false],
				["Pumpkin pie x 2", 1200, 2400, true]], 6000, "Paid into your wallet. Thank you!", 3, 14.5)
		await _wait(main, 0.6)
		await _save(main, "receipt")
	else:
		print("[artrev] skip order board: no OrdersNet")
	# Esc: pause, settings, help
	ui.call("open_pause")
	await _wait(main, 0.8)
	await _save(main, "pause")
	ui.call("_close_panel")
	ui.call("open_settings")
	await _wait(main, 0.8)
	await _save(main, "settings")
	ui.call("_close_panel")
	ui.call("open_help")
	await _wait(main, 0.8)
	await _save(main, "help")
	ui.call("_close_panel")
	await _wait(main, 0.4)
	# F10: the Ranch Office
	var ap := (main.world as Node).get_node_or_null("AdminPanel") if main.world else null
	if ap and ap.has_method("open"):
		ap.call("open")
		await _wait(main, 0.8)
		await _save(main, "ranch_office")
		ap.call("close")
		await _wait(main, 0.4)
	else:
		print("[artrev] skip Ranch Office: no AdminPanel")
	# in a car, then in a plane: the play screen as the driver / pilot sees it
	if p:
		var fwd := -p.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3(0, 0, -1)
		for kind: String in ["car", "plane"]:
			var vt := "comet"
			if kind == "plane":
				vt = ""
				for t: String in PlanesExt.types():
					vt = t
					break
			if vt == "":
				print("[artrev] skip plane: no types")
				continue
			var at := p.global_position + fwd * (9.0 if kind == "car" else 30.0)
			at.y = MapPlan.surface_height(at.x, at.z) + 0.6 if MapPlan.on() else at.y + 0.6
			var d := Game._add_vehicle(vt, "#b83a3a", at, atan2(fwd.x, fwd.z))
			if Net.is_online():
				Game._spawn_vehicle.rpc(d)
			Game.vehicles_changed.emit()
			await _wait(main, 0.5)
			var veh := main.world.get_vehicle(String(d.name)) as Node3D if main.world.has_method("get_vehicle") else null
			if veh:   # stand at its door: getting in needs you close
				p.global_position = veh.global_position + veh.global_transform.basis.x.normalized() * 2.2 + Vector3(0, 0.3, 0)
				await _wait(main, 0.5)
			Game.request("enter_vehicle", [String(d.name)])
			await _wait(main, 2.5)
			print("[artrev] %s %s seated: %s" % [kind, vt, str(p.seat_vehicle != null)])
			await _save(main, "hud_" + kind)
			if p.seat_vehicle:
				Game.request("exit_vehicle", [String(p.seat_vehicle.name)])
			await _wait(main, 1.5)
	# Hearth & Home: inside the showroom
	if p and CozyWorld.inst:
		var w := CozyWorld.inst
		var i := int(w._by_key.get(CozyWorld.STORE_KEY, -1))
		if i >= 0:
			await w.enter(p, i)
			await _wait(main, 1.5)
			await _save(main, "hearth_home_inside")
			w.leave(p)
			await _wait(main, 1.0)
	else:
		print("[artrev] skip Hearth & Home: no CozyWorld")
	# the title screen and its cards, the character screen, the loading card
	ui.call("show_menu")
	await _wait(main, 2.0)
	await _save(main, "title")
	ui.call("_menu_show", "host")
	await _wait(main, 0.8)
	await _save(main, "title_host")
	ui.call("_menu_show", "join")
	await _wait(main, 0.8)
	await _save(main, "title_join")
	ui.call("_menu_show", "")
	ui.call("open_creator", false)
	await _wait(main, 1.5)
	await _save(main, "character")
	ui.call("_close_panel")
	await _wait(main, 0.3)
	ui.call("show_loading", "Building the ranch...")
	await _wait(main, 1.2)
	await _save(main, "loading")
	print("[artrev] DONE")
	tree.quit()
