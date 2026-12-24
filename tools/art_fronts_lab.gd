extends Node3D
## Fronts and signs lab (art seat): a short street in the game's light and painted look, without loading
## the world, so the kit can be looked at in seconds.
##   bash /e/rg-wt/gslot.sh art "$G" --path . res://tools/art_fronts_lab.tscn < /dev/null
## Each plot stands twice: left as it is ("before"), right with Fronts.add / Signs.add ("after").
## Pictures: shots/full/art_fronts_<name>.png. Prints "[fronts] ..." lines (triangles per front).

const OUT := "res://shots/full/art_fronts_%s.png"
var _cam: Camera3D
var _tris := 0


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	_stage()
	var plots: Array = []
	# name, kind, size, n, opts, pack model ([pack, file, scale]) or null for a plain box, wall colour
	plots.append(["house_box", "house", Vector3(8.0, 6.4, 7.0), 3, {"number": "14"}, null, Color("#d9c7a6")])
	plots.append(["house_box2", "house", Vector3(9.5, 6.8, 7.0), 8, {"number": "27", "porch": false}, null, Color("#b9c2bd")])
	plots.append(["shop_box", "shop", Vector3(9.0, 7.0, 8.0), 5, {"sign": "Holly's General & Seed", "number": "3", "window_text": "SEEDS  FEED  GIFTS"}, null, Color("#c9a487")])
	plots.append(["shop_box2", "shop", Vector3(7.0, 4.2, 7.0), 12, {"sign": "The Mitten Cup", "number": "5", "window_text": "HOT COCOA"}, null, Color("#a9b7b0")])
	plots.append(["block_box", "block", Vector3(15.0, 11.0, 10.0), 7, {"sign": "Jingle Diner", "sub": "OPEN LATE", "number": "40"}, null, Color("#9a8f86")])
	plots.append(["rural_box", "rural", Vector3(8.5, 5.6, 6.5), 21, {"number": "2"}, null, Color("#8a5a44")])
	plots.append(["ruin_box", "ruin", Vector3(8.0, 6.0, 6.5), 33, {}, null, Color("#8f8a7c")])
	plots.append(["big_box", "big", Vector3(16.0, 7.0, 12.0), 4, {"sign": "Nailed It Hardware"}, null, Color("#a7a39a")])
	plots.append(["house_pack", "house", Vector3.ZERO, 6, {"facade": false, "number": "9"}, ["city-kit-suburban", "building-type-b", 6.5], Color.WHITE])
	plots.append(["shop_pack", "shop", Vector3.ZERO, 9, {"facade": false, "sign": "Bramble Livestock & Feed"}, ["city-kit-commercial", "building-a", 6.5], Color.WHITE])
	var x := 0.0
	var views: Array = []
	for p: Array in plots:
		var size: Vector3 = p[2]
		var pair_w := 0.0
		for side in 2:
			var holder := Node3D.new()
			add_child(holder)
			var sz := size
			if p[5] == null:
				_plain(holder, size, p[6], String(p[1]))
			else:
				var m := Props.kenney(String(p[5][0]), String(p[5][1]), float(p[5][2]), 1.0)
				if m:
					holder.add_child(m)
					var bb := Transform3D(m.basis, Vector3.ZERO) * Props.bounds(m)   # bounds() leaves out the root's own scale
					m.position = Vector3(-bb.get_center().x, -bb.position.y, -bb.get_center().z)
					sz = bb.size
					if side == 0:
						print("[fronts] pack %s box %s" % [str(p[5][1]), str(sz)])
			holder.position = Vector3(x + sz.x * 0.5, 0, -sz.z * 0.5)
			if side == 1:
				var st := Props.vc_begin()
				Fronts.add(st, Transform3D.IDENTITY, sz, String(p[1]), int(p[3]), p[4])
				var mi := Props.vc_commit(st, holder, 1.0, 0.0, true)
				var t := 0
				if mi.mesh and mi.mesh.get_surface_count() > 0:
					t = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
				_tris += t
				print("[fronts] %s: %d triangles in its front" % [str(p[0]), t])
			x += sz.x + 2.5
			pair_w += sz.x + 2.5
		views.append([String(p[0]), x - pair_w * 0.5 - 1.25, maxf(size.y, 6.0), pair_w])
		x += 4.0
	# the sign families on a plain wall
	var wall_x := x + 2.0
	Props.box(Vector3(22.0, 5.0, 0.4), Color("#cdbfa6"), Vector3(wall_x + 11.0, 2.5, -0.2), self)
	var st2 := Props.vc_begin()
	var sx := wall_x + 2.4
	Signs.add(st2, _on_wall(sx, 3.6), "fascia", "Hearth & Home", {"n": 1})
	Signs.add(st2, _on_wall(sx, 2.6), "fascia", "The Honest Cut", {"n": 2})
	Signs.add(st2, _on_wall(sx, 1.6), "fascia", "Old Town Savings Bank", {"n": 4, "w": 4.2})
	var shapes := ["plank", "round", "shield", "oval"]
	var names := ["Cozy Threads", "Doc Hazel", "Bank", "Snowcap Gas"]
	for i in 4:
		Signs.add(st2, _on_wall(wall_x + 6.3 + float(i) * 1.5, 3.9), "hanging", names[i], {"n": 10 + i, "shape": shapes[i]})
	for i in 5:
		Signs.add(st2, _on_wall(wall_x + 6.0 + float(i) * 0.7, 1.7), "number", str([7, 14, 128, 3, 61][i]), {"n": i})
	Signs.add(st2, _on_wall(wall_x + 10.3, 1.75), "window", "FRESH BREAD", {"sub": "every morning", "ink": Color("#3b2a20")})
	Signs.add(st2, Transform3D(Basis.IDENTITY, Vector3(wall_x + 14.5, 0, 1.2)), "board", "Whitetail Meadows", {"n": 3, "sub": "hunting ground  -  2 km", "arrow": 1})
	Signs.add(st2, Transform3D(Basis.IDENTITY, Vector3(wall_x + 18.6, 0, 1.2)), "board", "Big Head Ranch", {"n": 5})
	Props.vc_commit(st2, self, 1.0, 0.0, true)
	var neon := Signs.make("neon", "ARCADE", {"n": 0, "sub": "prizes  -  snacks"})
	neon.transform = _on_wall(wall_x + 15.6, 3.5)
	add_child(neon)
	var neon2 := Signs.make("neon", "Cinema", {"n": 1, "h": 0.8})
	neon2.transform = _on_wall(wall_x + 19.6, 3.6)
	add_child(neon2)
	views.append(["signs", wall_x + 11.0, 5.0, 22.0])
	print("[fronts] all fronts: %d triangles" % _tris)
	await _shots(views)
	get_tree().quit()


func _on_wall(x: float, y: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, 0.0))


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#bfd3e6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cfd9e6")
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_color = Color("#fff1d6")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	Props.box(Vector3(400, 0.2, 60), Color("#eef2f5"), Vector3(100, -0.1, -20), self)          # snow
	Props.box(Vector3(400, 0.12, 2.4), Color("#b9b4aa"), Vector3(100, -0.02, 3.6), self, 0.3)   # pavement
	Props.box(Vector3(400, 0.1, 8.0), Color("#4c4f55"), Vector3(100, -0.04, 8.8), self, 0.0)    # street
	_cam = Camera3D.new()
	_cam.fov = 50
	add_child(_cam)
	_cam.current = true
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = load("res://scenes/fx/post_fx.tscn").instantiate()
		_cam.add_child(pfx)
		if pfx.has_method("apply_preset"):
			pfx.apply_preset(Settings.graphics_preset)


## A plain building box with a simple roof: what a lot holds before the kit dresses it.
func _plain(parent: Node3D, size: Vector3, col: Color, kind: String) -> void:
	var gabled := kind in ["house", "rural", "ruin"]
	var wall_h := size.y * 0.62 if gabled else size.y
	Props.box(Vector3(size.x, wall_h, size.z), col, Vector3(0, wall_h * 0.5, 0), parent)
	if gabled:
		var roof := Props.prism(Vector3(size.z + 0.7, size.y - wall_h, size.x + 0.6), Color("#4a4e57"), Vector3(0, wall_h + (size.y - wall_h) * 0.5, 0), parent)
		roof.rotation.y = PI * 0.5
	else:
		Props.box(Vector3(size.x + 0.1, 0.12, size.z + 0.1), Color("#5a5d63"), Vector3(0, size.y - 0.04, 0), parent)


func _shots(views: Array) -> void:
	for i in 12:
		await get_tree().process_frame
	for v: Array in views:
		var cx := float(v[1])
		var w := float(v[3])
		var dist := maxf(9.5, w * 0.62)
		_cam.global_position = Vector3(cx, 1.7 + dist * 0.06, dist + 2.0)
		_cam.look_at(Vector3(cx, float(v[2]) * 0.42, -1.0))
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT % String(v[0]))
		print("[fronts] saved ", v[0])
		if String(v[0]) in ["house_box", "shop_box", "signs"]:      # and a close look
			_cam.global_position = Vector3(cx + w * 0.22, 1.9, 6.2)
			_cam.look_at(Vector3(cx + w * 0.22, 2.2, 0.0))
			for i in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(OUT % (String(v[0]) + "_close"))
