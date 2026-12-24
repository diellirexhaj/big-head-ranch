extends RefCounted
## Picture tour of the remade farm animals in the real game: `--shot ext_art_farm` (host, --new --nosave,
## works with --yard). Buys a few of each kind through the normal requests, makes some of them young (the
## save's "age"), stands them in a row beside the pack cow and the player, photographs the row, each kind
## close up, a hen pecking and walking. Pictures: shots/full/art_farm_game_*.png. Prints "[farm] ..." lines.

const OUT := "res://shots/full/art_farm_game_%s.png"
## kind -> [how many grown, how many young]
const KINDS := [["chicken", 4, 2], ["goat", 1, 1], ["pig", 2, 1], ["sheep", 2, 1], ["duck", 2, 1], ["turkey", 1, 1], ["cow", 2, 1]]
## rows front to back, and the room one animal of the kind takes in its row (m)
const ROWS := ["chicken", "duck", "turkey", "goat", "sheep", "pig", "cow"]
const WIDTH := {"chicken": 0.5, "duck": 0.55, "turkey": 0.9, "goat": 1.0, "sheep": 1.2, "pig": 1.4, "cow": 2.3}


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[farm] saved ", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


static func _hold(n: Animal, pos: Vector3, yaw: float) -> void:
	n.position = pos
	n.target = pos
	n.idle_t = 999.0
	n.rotation.y = yaw
	n.net_yaw = yaw


static func run(_mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	Game.wallet = 100000000
	var want := {}
	for k in KINDS:
		want[k[0]] = int(k[1]) + int(k[2])
		for i in int(k[1]) + int(k[2]):
			Game.request("buy_animal", [k[0]])
	await tree.create_timer(1.5).timeout
	var got := {}
	for a in Game.animals:
		var n: Animal = world.animal_nodes.get(int(a.id))
		if n == null:
			continue
		var t := String(a.type)
		if not want.has(t):
			continue
		if not got.has(t):
			got[t] = []
		var young_n := 0
		for k in KINDS:
			if k[0] == t:
				young_n = int(k[2])
		if (got[t] as Array).size() < young_n:
			a["age"] = 0.25                       # a young one (the save keeps age 0..1)
			n.update_state(a)
		(got[t] as Array).append(n)
	for t in got:
		for n: Animal in got[t]:
			print("[farm] %s id %d young %s model %s clips %d" % [t, n.animal_id, str(n._baby), n.toon.model_id if n.toon else "PARTS",
				n.toon.anim.get_animation_list().size() if n.toon and n.toon.anim else 0])
			if n.toon:
				print("[farm]   stride walk %.2f m/s run %.2f m/s, stroll %.2f" % [n.toon.stride_speed("Walk"), n.toon.stride_speed("Gallop"), n._stroll])
	var pen: Rect2 = MapBuilder.PENS[Game.pen_of("goat")]
	var c := Vector3(pen.get_center().x, 0.0, pen.get_center().y)
	# one row per kind, small ones in front; the player stands at the end of the front row
	var rowz := {}
	var z := 2.0
	for t in ROWS:
		if not got.has(t):
			continue
		var list: Array = got[t]
		var w: float = WIDTH[t]
		var x0 := -(list.size() - 1) * w * 0.5
		for i in list.size():
			var n: Animal = list[i]
			_hold(n, c + Vector3(x0 + i * w, 0, z), -PI * 0.5 + 0.35)
		rowz[t] = z
		z -= w * 0.75 + 0.35
	p.global_position = c + Vector3(2.2, 0.3, 2.0)
	p.rotation.y = PI * 0.5
	p.set("_facing", p.rotation.y)
	if main.get("ui") != null:
		main.ui.visible = false
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = c + Vector3(0.0, 3.2, 8.5)
	cam.look_at(c + Vector3(0, 0.3, (z + 2.0) * 0.5))
	await tree.create_timer(1.5).timeout
	_save(main, "0_all")
	cam.fov = 26
	for t in got:
		# close up on the last one of the kind (a grown one) and the first (the young one), where they stand now
		for pick in [["1_%s" % t, (got[t] as Array).size() - 1], ["2_%s_young" % t, 0]]:
			var a: Animal = (got[t] as Array)[int(pick[1])]
			if String(pick[0]).begins_with("2_") and not a._baby:
				continue
			var h := maxf(0.15, float(HumanBody.MODELS.get(a.toon.model_id, ["", "", "", 0.5])[3]) if a.toon else 0.5)
			var ap := a.global_position
			cam.global_position = ap + Vector3(0.9, 0.55, 2.0) * (h * 1.7 + 0.25)
			cam.look_at(ap + Vector3(0, h * 0.45, 0))
			await tree.create_timer(0.4).timeout
			_save(main, String(pick[0]))
	# a hen pecking (the Eating clip) and walking (the camera still: a planted foot stays put)
	if got.has("chicken"):
		var hen: Animal = got["chicken"][got["chicken"].size() - 1]
		var hp := hen.global_position
		cam.fov = 22
		cam.global_position = hp + Vector3(0.0, 0.45, 1.9)
		cam.look_at(hp + Vector3(0, 0.22, 0))
		if hen.toon:
			hen.toon.set("_cur", "")
			for k in 4:
				for i in 6:
					hen.toon.play_emote("eat")
					await tree.create_timer(0.1).timeout
				_save(main, "3_hen_eat_%d" % k)
		var cpen: Rect2 = MapBuilder.PENS[Game.pen_of("chicken")]
		var cc := Vector3(cpen.get_center().x, 0.0, cpen.get_center().y)
		_hold(hen, cc + Vector3(-1.5, 0, 0.5), -PI * 0.5)
		hen.target = cc + Vector3(1.8, 0, 0.5)
		hen.idle_t = 0.0
		await tree.create_timer(1.2).timeout
		var x0 := hen.position.x
		var t0 := Time.get_ticks_msec()
		cam.global_position = hen.global_position + Vector3(0.45, 0.35, 1.9)
		cam.look_at(hen.global_position + Vector3(0.45, 0.2, 0))
		for k in 6:
			await tree.process_frame
			_save(main, "4_hen_walk_%d" % k)
			await tree.create_timer(0.09).timeout
		print("[farm] hen walk: %.2f m in %.2f s" % [hen.position.x - x0, (Time.get_ticks_msec() - t0) / 1000.0])
	# the helper other seats use outside the pen: a hen resting (in the arms / a crate), carcasses on the straw
	var ArtA: GDScript = load("res://scripts/ext/art/art_animals.gd")
	var spot := c + Vector3(0, 0, 5.5)
	var shown := 0
	for q in [["chicken", "Rest", 0.0], ["pig", "Carcass", 1.2], ["sheep", "Carcass", 2.6], ["turkey", "Carcass", -1.0], ["cow", "Carcass", -3.2]]:
		var holder := Node3D.new()
		world.add_child(holder)
		holder.global_position = spot + Vector3(float(q[2]), 0, 0)
		var hb: HumanBody = ArtA.call("body", holder, q[0], false, 7, q[1], true)
		print("[farm] body(%s, %s): %s" % [q[0], q[1], hb.model_id if hb else "NONE"])
		shown += 1 if hb else 0
	cam.fov = 34
	cam.global_position = spot + Vector3(0.0, 2.2, 4.2)
	cam.look_at(spot + Vector3(0, 0.2, 0))
	await tree.create_timer(0.6).timeout
	_save(main, "5_rest_and_carcass")
	print("[farm] bodies shown %d" % shown)
	print("[farm] DONE")
	tree.quit()
