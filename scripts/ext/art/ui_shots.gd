extends RefCounted
## Picture tour of the art seat's proof screens: `--shot ext_art_ui` (host, --new --nosave), at whatever
## window size the game was started with (run it at 1600x900 and at 1280x720).
## Saves shots/full/art_ui_<width>_pause_new.png, _pause_old.png and the shop cards with picture icons
## (_shop_diner.png, _shop_general_<tab>.png, _shop_livestock.png). Prints "[artui] ..." lines.

const OUT := "res://shots/full/art_ui_%d_%s.png"


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % [DisplayServer.window_get_size().x, n])
	print("[artui] saved ", n)


static func run(_mode: String, main: Node, _p: Node3D) -> void:
	var tree := main.get_tree()
	var ui: Node = main.ui
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	Game.wallet = 125000
	await tree.create_timer(2.0).timeout
	ui.visible = true          # picture tours start with the whole UI layer hidden
	ui.set("pause_new", true)
	ui.open_pause()
	await tree.create_timer(1.0).timeout
	_save(main, "pause_new")
	ui._close_panel()
	await tree.create_timer(0.5).timeout
	ui.set("pause_new", false)
	ui.open_pause()
	await tree.create_timer(1.0).timeout
	_save(main, "pause_old")
	ui._close_panel()
	ui.set("pause_new", true)
	await tree.create_timer(0.5).timeout
	for sid in ["diner", "general", "livestock"]:
		var tabs: Array = ui.GEN_TABS if sid == "general" else [""]
		for tb in tabs:
			if tb != "":
				ui._shop_tab["general"] = tb
			ui.open_shop(sid)
			await tree.create_timer(0.9).timeout
			_save(main, "shop_" + (sid if tb == "" else "%s_%s" % [sid, String(tb).to_lower()]))
	ui._close_panel()
	print("[artui] DONE")
	tree.quit()
