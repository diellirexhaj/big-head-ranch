extends RefCounted
## Picture tour of the place signs (art seat): `--shot ext_art_placesigns` with `--newmap` (host, --new --nosave).
## Twelve places from the pavement and from a car on the road, by day and by night.
## Saves shots/full/art_psign_<day|night>_<place>_<street|car>.png and prints "[psign] ..." lines.

const OUT := "res://shots/full/art_psign_%s.png"
const PLACES := ["ranch", "casino", "hotel", "arcade", "general", "dealer", "gas", "livestock", "xmasmarket", "funfair",
	"castle_turnoff", "meadows_trailhead"]


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[psign] saved ", n)


static func run(_mode: String, main: Node, _p: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	if main.get("ui") != null:
		main.ui.visible = false
	var part := world.find_child("PlaceSigns", true, false)
	var spots: Dictionary = part.get_meta("spots", {}) if part else {}
	print("[psign] %d sign spots, stats %s" % [spots.size(), str(part.get_meta("stats", {}) if part else {})])
	if spots.is_empty():
		print("[psign] no signs built (start with --newmap)")
		tree.quit()
		return
	# the ranch: both pictures from Ranch Drive itself (on foot by the verge, and a car coming up the drive)
	var rd: Dictionary = MapPlan.data().get("ranch", {})
	var rg: Array = rd.get("gate", [0.0, 0.0])
	var rp: Array = rd.get("plot", [0.0, 0.0, 0.0, 0.0])
	var gate := Vector3(float(rg[0]), 0.0, float(rg[1]))
	var into := Vector3(float(rp[0]) + float(rp[2]) * 0.5, 0.0, float(rp[1]) + float(rp[3]) * 0.5) - gate
	into = into.normalized() if into.length() > 0.1 else Vector3(-1, 0, 0)
	var cam := Camera3D.new()
	cam.fov = 55
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main._attach_fx(cam)
	cam.current = true
	for night in [false, true]:
		Game.minutes = (21.0 if night else 11.0) * 60.0
		await tree.create_timer(2.0).timeout
		for id: String in PLACES:
			if not spots.has(id):
				print("[psign] no sign for ", id)
				continue
			var xf: Transform3D = spots[id]
			var face := xf.basis * Vector3(0, 0, 1)
			var right := xf.basis * Vector3(1, 0, 0)
			var o := xf.origin
			var look := o + Vector3(0, 2.6, 0)
			# from the pavement opposite, a little to the side
			var sp := o + face * 11.0 + right * 3.5
			if id == "ranch":
				var side := signf((o - gate).dot(Vector3(into.z, 0, -into.x)))
				sp = gate - into * 11.0 + Vector3(into.z, 0, -into.x) * side * 2.5
			sp.y = MapPlan.surface_height(sp.x, sp.z) + 1.7
			cam.global_position = sp
			cam.look_at(look)
			await tree.create_timer(0.7).timeout
			_save(main, "%s_%s_street" % ["night" if night else "day", id])
			# from a car coming along the road
			var cp := o + face * 6.0 + right * 24.0
			if id == "ranch":      # a car coming up Ranch Drive to the gate
				cp = gate - into * 30.0
			cp.y = MapPlan.surface_height(cp.x, cp.z) + 1.35
			cam.global_position = cp
			cam.look_at(look)
			await tree.create_timer(0.6).timeout
			_save(main, "%s_%s_car" % ["night" if night else "day", id])
	# every Main Street fascia and the cave bar's turnoff board, by day from across the street
	Game.minutes = 11.0 * 60.0
	await tree.create_timer(2.0).timeout
	for id: String in ["diner", "post", "bank", "hardware", "clothes", "coffee", "toys", "realty", "cavebar_turnoff"]:
		if not spots.has(id):
			print("[psign] no sign for ", id)
			continue
		var xf: Transform3D = spots[id]
		var o := xf.origin
		var sp := o + xf.basis * Vector3(2.0, 0, 13.0)
		sp.y = MapPlan.surface_height(sp.x, sp.z) + 1.7
		cam.global_position = sp
		cam.look_at(o + Vector3(0, 3.6, 0))
		await tree.create_timer(0.7).timeout
		_save(main, "day_%s_street" % id)
	print("[psign] DONE")
	tree.quit()
