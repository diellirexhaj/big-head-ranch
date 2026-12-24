extends RefCounted
## Package C roads: pictures of the whole region's roads (`-- --newmap --shot mapc_region`, started by
## tools/mapc_tour.gd): the busiest junctions first (Main Street's lights, the downtown grid), the bridges, the
## turning circles, the country lanes. A plain test ground from the plan's heights is laid round each place while
## the ground builder's ground is not merged. Test tool only. Pictures: shots/full/mapc_region_*.png.

const Tour := preload("res://tools/mapc_tour.gd")

# [tag, ground rect (x, z, w, h), camera from (x, metres above ground, z), looks at, fov, ortho size]
const VIEWS: Array = [
	["main_holly_top", Rect2(-70, -70, 140, 140), Vector3(0, 70, 0), Vector3(0, 0, 0.01), 60.0, 70.0],
	["main_holly_driver", Rect2(-70, -70, 140, 140), Vector3(-58, 1.25, 3.0), Vector3(0, 0.9, 3.0), 70.0, 0.0],
	["main_holly_walk", Rect2(-70, -70, 140, 140), Vector3(9.5, 1.65, 14.0), Vector3(-6, 0.3, -6), 62.0, 0.0],
	["downtown_grid_air", Rect2(440, -170, 320, 300), Vector3(470, 60, 150), Vector3(600, 0, -20), 62.0, 0.0],
	["downtown_stop_walk", Rect2(470, -150, 100, 100), Vector3(530.5, 1.65, -88.0), Vector3(515, 0.3, -104), 62.0, 0.0],
	["downtown_alley_top", Rect2(560, -100, 120, 100), Vector3(620, 50, -50), Vector3(620, 0, -49.99), 60.0, 48.0],
	["bridge_main_side", Rect2(270, -70, 140, 140), Vector3(330, 2.0, 38), Vector3(341, 3.0, 0), 62.0, 0.0],
	["bridge_main_driver", Rect2(270, -70, 140, 140), Vector3(290, 1.25, 3.0), Vector3(360, 0.9, 3.0), 70.0, 0.0],
	["bridge_ring_air", Rect2(-30, -590, 150, 150), Vector3(80, 30, -470), Vector3(42, 0, -517), 62.0, 0.0],
	["bridge_lake_air", Rect2(-470, -750, 120, 120), Vector3(-380, 22, -650), Vector3(-410, 0, -690), 62.0, 0.0],
	["circle_candycane_top", Rect2(-345, 120, 80, 80), Vector3(-305, 50, 160), Vector3(-305, 0, 160.01), 60.0, 50.0],
	["circle_castle_air", Rect2(-1090, -830, 100, 100), Vector3(-1015, 18, -750), Vector3(-1040, 0, -780), 62.0, 0.0],
	["apron_ranch_top", Rect2(-850, 200, 100, 100), Vector3(-800, 50, 250), Vector3(-800, 0, 250.01), 60.0, 50.0],
]


static func run() -> void:
	Tour._main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	# (the numbers above are in the town frame the plan is written in: Tour.T / Tour.TR move them to the game's)
	for v: Array in VIEWS:
		var rect: Rect2 = Tour.TR(v[1])
		if Tour._world.get_node_or_null("PlanGround") == null:
			Tour._ground(rect, 2.5)
			for i in 2:
				await Tour._tree.physics_frame
		await Tour._shot("region_" + String(v[0]), Tour.T(v[2]), Tour.T(v[3]), float(v[4]), float(v[5]))
