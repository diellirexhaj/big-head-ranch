extends RefCounted
## Picture tour of the menus (art seat): `--shot ext_art_menus` (host, --new --nosave, --yard is enough), at the
## window size the game was started with (run at 1600x900 and 1280x720).
## Title screen, its Host and Join cards, settings, help card, character screen, loading page, play screen,
## pause; then the shop frames and the bank. Saves shots/full/art_menu_<width>_<name>.png, prints "[artmenu] ...".

const OUT := "res://shots/full/art_menu_%d_%s.png"


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % [DisplayServer.window_get_size().x, n])
	print("[artmenu] saved ", n)


static func run(_mode: String, main: Node, _p: Node3D) -> void:
	var tree := main.get_tree()
	var ui: Node = main.ui
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	Game.wallet = 125000
	await tree.create_timer(1.5).timeout
	ui.visible = true          # picture tours start with the whole UI layer hidden
	# the play screen first, as a player sees it
	await tree.create_timer(1.0).timeout
	_save(main, "hud")
	ui.open_pause()
	await tree.create_timer(0.8).timeout
	_save(main, "pause")
	ui._close_panel()
	# the title screen and its cards
	ui.show_menu()
	await tree.create_timer(2.0).timeout
	_save(main, "title")
	ui._menu_show("host")
	await tree.create_timer(0.8).timeout
	_save(main, "title_host")
	ui._menu_show("join")
	await tree.create_timer(0.8).timeout
	_save(main, "title_join")
	ui._menu_show("")
	ui.open_settings()
	await tree.create_timer(0.8).timeout
	_save(main, "settings")
	ui._close_panel()
	ui.open_help()
	await tree.create_timer(0.8).timeout
	_save(main, "help")
	ui._close_panel()
	ui.open_creator(false)
	await tree.create_timer(1.5).timeout
	_save(main, "creator")
	ui._close_panel()
	await tree.create_timer(0.3).timeout
	ui.show_loading("Building the valley", "Big Head Ranch")
	await tree.create_timer(0.8).timeout
	_save(main, "loading")
	ui.loading.visible = false
	# back in the game: shop frames and the bank
	ui.enter_game()
	await tree.create_timer(0.8).timeout
	for sid in ["general", "bank"]:
		ui.open_shop(sid)
		await tree.create_timer(0.9).timeout
		_save(main, "shop_" + sid)
		ui._close_panel()
		await tree.create_timer(0.3).timeout
	# the outfitter's board with the picture icons on its tags (gear, guns, ammo)
	for tab in ["gear", "guns", "ammo"]:
		var cp: Node = CombatPanel.open(tree, "", tab)
		await tree.create_timer(0.9).timeout
		_save(main, "combat_" + tab)
		if tab == "ammo" and is_instance_valid(cp):
			cp.call("close")
	print("[artmenu] DONE")
	tree.quit()
