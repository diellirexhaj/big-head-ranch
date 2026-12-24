class_name CityShots
extends RefCounted
## New Evergreen (city seat): the picture tour for `--shot ext_city`, `ext_city_night`, `ext_city_walk`.

## [name, camera position, look-at point, hour of the day]
const VIEWS: Array = [
	["day_wide", Vector3(178, 24, 326.5), Vector3(300, 5, 328), 12.5],
	["day_sidewalk", Vector3(256.5, 1.75, 318.9), Vector3(300, 4.5, 330), 12.5],
	["day_plaza", Vector3(295, 3.0, 322), Vector3(295, 7.5, 341), 12.5],
	["night_wide", Vector3(178, 24, 326.5), Vector3(300, 5, 328), 21.0],
	["night_sidewalk", Vector3(256.5, 1.75, 318.9), Vector3(300, 4.5, 330), 21.0],
	["night_plaza", Vector3(295, 3.0, 322), Vector3(295, 7.5, 341), 21.0],
	["night_terrace", Vector3(286.5, 1.7, 337.2), Vector3(279, 1.6, 340.6), 21.0],
	["day_cross", Vector3(250, 1.8, 312), Vector3(250, 3.0, 340), 12.5],
	["day_riverside", Vector3(215, 2.2, 297), Vector3(260, 5.0, 303), 12.5],
	["night_avenue_car", Vector3(180, 1.4, 327.5), Vector3(260, 6.0, 326), 21.0],
]


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	if player != null:
		player.global_position = Vector3(262, 0.4, 318.6)
		var seat := CitySeat.nearest(tree, Vector3(281.5, 0.6, 339.75))
		if seat != null:
			seat.interact(player)
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 62.0
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var hour := -1.0
	for v: Array in VIEWS:
		var nm: String = v[0]
		if mode == "city_night" and not nm.begins_with("night"):
			continue
		if mode == "city_day" and not nm.begins_with("day"):
			continue
		if mode == "city" and nm in ["day_cross", "day_riverside", "night_avenue_car"]:
			continue
		var want: float = v[3]
		if not is_equal_approx(want, hour):
			hour = want
			Game.minutes = hour * 60.0
			await tree.create_timer(1.6).timeout
		cam.global_position = v[1]
		cam.look_at(v[2])
		await tree.create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		main._save_shot(nm)
		print("[city] fps ", Engine.get_frames_per_second(), " draw calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " at ", nm)
