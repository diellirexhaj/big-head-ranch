extends RefCounted
## The fronts and signs kit in the real game: `--shot ext_art_fronts` (host, --new --nosave, best with --yard).
## On the snow east of the ranch it stands a short street: a house and a shop as plain boxes (what a lot holds
## before the kit) and the same boxes dressed by Fronts.add / Signs (after), then photographs them from the
## street at noon and the shop again at dusk. Pictures: shots/full/art_fronts_game_<name>.png. Prints "[fronts] ...".

const OUT := "res://shots/full/art_fronts_game_%s.png"
const Z_FRONT := -30.0      # the front walls stand on this line; the street runs along it on the +Z side
const X0 := -150.0          # first plot (east of the ranch fence at x -168)


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[fronts] saved ", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


## A plain building box with a simple roof: what a lot holds before the kit dresses it (same as the lab).
static func _plain(parent: Node3D, size: Vector3, col: Color, kind: String) -> void:
	var gabled := kind in ["house", "rural", "ruin"]
	var wall_h := size.y * 0.62 if gabled else size.y
	Props.box(Vector3(size.x, wall_h, size.z), col, Vector3(0, wall_h * 0.5, 0), parent)
	if gabled:
		var roof := Props.prism(Vector3(size.z + 0.7, size.y - wall_h, size.x + 0.6), Color("#4a4e57"), Vector3(0, wall_h + (size.y - wall_h) * 0.5, 0), parent)
		roof.rotation.y = PI * 0.5
	else:
		Props.box(Vector3(size.x + 0.1, 0.12, size.z + 0.1), Color("#5a5d63"), Vector3(0, size.y - 0.04, 0), parent)


static func _ground(x: float, z: float, w: float, d: float) -> float:
	var y := -INF
	for fx in [-0.5, 0.0, 0.5]:
		for fz in [-0.5, 0.0, 0.5]:
			y = maxf(y, MapBuilder.height(x + w * fx, z + d * fz))
	return y


static func run(_mode: String, main: Node, _p: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	if main.get("ui") != null:
		main.ui.visible = false
	var street := Node3D.new()
	street.name = "ArtFrontsStreet"
	world.add_child(street)
	# name, kind, box, n, opts, wall colour
	var plots := [
		["house", "house", Vector3(8.0, 6.4, 7.0), 3, {"number": "14"}, Color("#d9c7a6")],
		["shop", "shop", Vector3(9.0, 7.0, 8.0), 5, {"sign": "Holly's General & Seed", "number": "3", "window_text": "SEEDS  FEED  GIFTS"}, Color("#c9a487")],
	]
	var x := X0
	var views := []
	var t0 := Time.get_ticks_usec()
	for pl: Array in plots:
		var size: Vector3 = pl[2]
		var pair := []
		for side in 2:
			var cx := x + size.x * 0.5
			var cz := Z_FRONT - size.z * 0.5
			var y := _ground(cx, cz, size.x, size.z) - 0.25
			var holder := Node3D.new()
			street.add_child(holder)
			holder.position = Vector3(cx, y, cz)
			_plain(holder, size, pl[5], String(pl[1]))
			if side == 1:
				var tf := Time.get_ticks_usec()
				var st := Props.vc_begin()
				Fronts.glow_st = Props.vc_begin()     # lit windows glow at night (one more small mesh)
				Fronts.add(st, Transform3D.IDENTITY, size, String(pl[1]), int(pl[3]), pl[4])
				var t_add := Time.get_ticks_usec() - tf
				var mi := Props.vc_commit(st, holder, 1.0, 0.0, true)
				Fronts.commit_glow(holder)
				print("[fronts] %s: add %.1f ms, commit %.1f ms" % [pl[0], t_add / 1000.0, (Time.get_ticks_usec() - tf - t_add) / 1000.0])
				var tris := 0
				if mi and mi.mesh and mi.mesh.get_surface_count() > 0:
					tris = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
				print("[fronts] %s after: %d triangles in its front" % [pl[0], tris])
			pair.append(Vector3(cx, y, Z_FRONT))
			x += size.x + 3.0
		views.append([String(pl[0]), pair, size])
		x += 5.0
	print("[fronts] street built in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var tw := Time.get_ticks_usec()
	for i in 20:      # warm: what each further building costs once the letters are made
		var stw := Props.vc_begin()
		Fronts.add(stw, Transform3D.IDENTITY, plots[i % 2][2], String(plots[i % 2][1]), 100 + i, {"sign": "Shop %d & Sons" % i, "number": str(i)})
		stw.commit()
	print("[fronts] 20 more fronts (warm, new names): %.1f ms each" % ((Time.get_ticks_usec() - tw) / 20000.0))
	# pavement and street in front, so it reads as a street
	var mid := (X0 + x) * 0.5
	var gy := _ground(mid, Z_FRONT + 6.0, x - X0, 10.0)
	Props.box(Vector3(x - X0 + 10.0, 0.14, 2.6), Color("#b9b4aa"), Vector3(mid, gy - 0.02, Z_FRONT + 3.6), street, 0.3)
	Props.box(Vector3(x - X0 + 10.0, 0.1, 8.0), Color("#4c4f55"), Vector3(mid, gy - 0.06, Z_FRONT + 8.8), street, 0.0)
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main._attach_fx(cam)
	cam.current = true
	await tree.create_timer(1.5).timeout
	for v: Array in views:
		var a: Vector3 = v[1][0]
		var b: Vector3 = v[1][1]
		var size: Vector3 = v[2]
		var c := (a + b) * 0.5
		# both, from across the street
		cam.global_position = c + Vector3(0, 2.2, 17.5)
		cam.look_at(c + Vector3(0, size.y * 0.42, 0))
		await tree.create_timer(0.6).timeout
		_save(main, v[0] + "_pair")
		# before and after alone, from the pavement opposite, a little to the side
		for k in 2:
			var p: Vector3 = v[1][k]
			cam.global_position = p + Vector3(3.5, 1.7, 11.0)
			cam.look_at(p + Vector3(0, size.y * 0.4, 0))
			await tree.create_timer(0.5).timeout
			_save(main, v[0] + ("_before" if k == 0 else "_after"))
		# a close look at the dressed front (door, sign, windows)
		cam.global_position = b + Vector3(1.6, 1.75, 6.0)
		cam.look_at(b + Vector3(0, 2.3, 0))
		await tree.create_timer(0.5).timeout
		_save(main, v[0] + "_close")
	# the whole street, and the shop at dusk (lit windows, lamps)
	cam.global_position = Vector3(mid + 6.0, gy + 3.0, Z_FRONT + 21.0)
	cam.look_at(Vector3(mid, gy + 3.0, Z_FRONT))
	await tree.create_timer(0.5).timeout
	_save(main, "street")
	Game.minutes = 19.0 * 60.0
	await tree.create_timer(3.0).timeout
	var shop_after: Vector3 = views[1][1][1]
	cam.global_position = shop_after + Vector3(2.5, 1.8, 10.0)
	cam.look_at(shop_after + Vector3(0, 2.8, 0))
	await tree.create_timer(0.6).timeout
	_save(main, "shop_dusk")
	print("[fronts] DONE")
	tree.quit()
