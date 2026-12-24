class_name PlaneShots
extends RefCounted
## Picture tour and played-through checks of the planes seat.
##   --shot ext_planes_check            flight check numbers for every aircraft (plane_check.gd)
##   --shot ext_planes_check_<type>     ... for one aircraft
##   --shot ext_planes                  picture tour -> shots/full/planes_*.png
##   --shot ext_planes_host1 / _friend1 / _host2 / _friend2 / _late   two-PC runs (plane_duo.gd)
##   --newmap ... --shot ext_planes_nwhost / _nwfriend / _nwsolo        the valley flight from Northwind (plane_valley.gd)


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode.begins_with("planes_check"):
		var only := mode.trim_prefix("planes_check").trim_prefix("_")
		await PlaneCheck.run(main, player as Player, only)
		tree.quit()
		return
	if mode.begins_with("planes_nw"):
		await PlaneValley.run(mode, main, player as Player)
		tree.quit()
		return
	if mode.begins_with("planes_host") or mode.begins_with("planes_friend") or mode == "planes_late":
		await PlaneDuo.run(mode, main, player as Player)
		tree.quit()
		return
	await PlaneTour.run(mode, main, player as Player)
	tree.quit()
