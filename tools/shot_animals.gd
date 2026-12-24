class_name ShotAnimals
extends RefCounted
## Screenshot tour for the newer ranch animals: `--shot pen_<kind>` (pen_sheep, pen_duck, ...).
## Uses the real game requests (feed the trough, buy three at the shop, collect once), photographs the
## animals in their pen next to the player and saves an 8-frame side-view walk filmstrip.
## `--shot pen_<kind>_baby` shows the young version instead: one parent with two babies, and the walk
## filmstrip is a baby walking with the normal animal motion.
## Prints "[pen] ..." lines so a log grep can check the numbers.


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	var words := Settings.cl_shot.trim_prefix("pen_").split("_")
	var kind := String(words[0])
	if not Defs.ANIMALS.has(kind):
		kind = "sheep"
	var def: Dictionary = Defs.ANIMALS[kind]
	var pen_id := Game.pen_of(kind)
	var pen: Rect2 = MapBuilder.PENS[pen_id]
	var c := Vector3(pen.get_center().x, 0.0, pen.get_center().y)
	if not main.multiplayer.is_server():
		await _friend(main, p, kind, c)
		return
	if words.size() > 1 and words[1] == "host":
		# host half of the two-player check: buy two, make one ready, then just keep the game open
		Game.minutes = 11.0 * 60.0
		Game.wallet = 10000000
		Game.inventory["feed"] = 2
		Game.request("feed", [pen_id])
		for i in 2:
			Game.request("buy_animal", [kind])
		await tree.create_timer(1.0).timeout
		var n := 0
		for a in Game.animals:
			if String(a.type) == kind:
				n += 1
				if n == 1:
					a.next = Game.abs_hours() - 0.01
		print("[pen] host: %d %s waiting for a friend" % [n, kind])
		return
	Game.minutes = 11.0 * 60.0
	Game.wallet = 10000000
	Game.inventory["feed"] = 2
	Game.request("feed", [pen_id])
	for i in 3:
		Game.request("buy_animal", [kind])
	await tree.create_timer(1.0).timeout
	var mine: Array = []
	for a in Game.animals:
		if String(a.type) == kind:
			mine.append(a)
	print("[pen] bought %d %s, wallet %d, trough fed %s" % [mine.size(), kind, Game.wallet, str(float(Game.troughs.get(pen_id, 0.0)) > Game.abs_hours())])
	if mine.size() < 3:
		print("[pen] FAIL could not buy three ", kind)
		tree.quit()
		return
	# park the other animals of this pen in the far corner so the new ones are easy to see
	for id in world.animal_nodes:
		var o: Animal = world.animal_nodes[id]
		if o.type != kind and Game.pen_of(o.type) == pen_id:
			o.position = Vector3(pen.end.x - 1.5, 0, pen.end.y - 1.5)
			o.target = o.position
			o.idle_t = 999.0
	# small animals get a closer camera: zk = 1 for a sheep-sized animal, about 0.6 for a duck
	var tall := float(Animal.sockets(kind).get("size", [1.0, 1.0, 1.0])[1]) * float(def.get("scale", def.get("size", 1.0)))
	var zk := clampf(tall / 1.05, 0.5, 1.0)
	var babies := words.size() > 1 and words[1] == "baby"
	var spots := [Vector3(-1.5, 0, 0.2) * zk, Vector3(0.9, 0, -0.5) * zk, Vector3(-0.1, 0, 1.5) * zk]
	if babies:
		spots = [Vector3(-1.2, 0, 0.0) * zk, Vector3(0.5, 0, 0.5) * zk, Vector3(-0.1, 0, 1.4) * zk]
	var yaws := [0.5, -0.7, 0.1]
	var nodes: Array = []
	for i in 3:
		var n: Animal = world.animal_nodes[int(mine[i].id)]
		n.position = c + spots[i]
		n.target = n.position
		n.idle_t = 999.0
		n.rotation.y = PI + yaws[i]   # facing the camera side (+z)
		nodes.append(n)
		if babies and i > 0:
			_babify(n, kind)
	p.global_position = c + Vector3(0.5 + 1.4 * zk, 0.3, 0.9 * zk)
	p.rotation.y = PI + 0.3
	p._facing = p.rotation.y
	var cam := Camera3D.new()
	cam.fov = 42
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var ov := Vector3(1.2, 1.7, 6.0) * (0.45 + 0.55 * zk)
	cam.global_position = c + ov
	cam.look_at(c + Vector3(0.3, 0.75, 0.3))
	await tree.create_timer(1.2).timeout
	p.rig.play_emote("wave")
	await tree.create_timer(0.5).timeout
	main._save_shot("1_pen")
	# close-up of one animal's face
	cam.fov = 30
	cam.global_position = nodes[0].global_position + Vector3(0.9, 0.75, 2.6) * zk
	cam.look_at(nodes[0].global_position + Vector3(0, 0.5, 0) * zk)
	await tree.create_timer(0.3).timeout
	main._save_shot("2_face")
	if babies:
		# family close-up: the babies in front of their parent
		cam.fov = 30
		cam.global_position = nodes[1].global_position + Vector3(-0.3, 0.6, 3.4) * zk
		cam.look_at(nodes[1].global_position + Vector3(-0.5, 0.3, 0) * zk)
		await tree.create_timer(0.3).timeout
		main._save_shot("3_family")
		zk *= 0.62
	elif String(def.get("product", "")) != "":
		# product ready -> collect it the way a player does
		var before := int(Game.inventory.get(def.product, 0))
		mine[0].next = Game.abs_hours() - 0.01
		var t := 0.0
		while not bool(mine[0].ready) and t < 8.0:
			await tree.create_timer(0.25).timeout
			t += 0.25
		print("[pen] ready after %.2f s: %s, prompt: %s" % [t, str(mine[0].ready), nodes[0].get_prompt(p)])
		cam.fov = 42
		cam.global_position = c + ov
		cam.look_at(c + Vector3(0.3, 0.75, 0.3))
		p.global_position = nodes[0].global_position + Vector3(-0.3 - 0.8 * zk, 0.3, -0.5)
		p.rotation.y = PI + 1.1
		p._facing = p.rotation.y
		main.ui.visible = true
		await tree.create_timer(0.4).timeout
		main._save_shot("3_ready")
		nodes[0].interact(p)
		await tree.create_timer(0.25).timeout
		main._save_shot("4_collect")
		await tree.create_timer(1.8).timeout
		main._save_shot("5_after")
		print("[pen] %s in storage: %d -> %d, ready now %s, prompt: %s" % [def.product, before, int(Game.inventory.get(def.product, 0)), str(mine[0].ready), nodes[0].get_prompt(p)])
		main.ui.visible = false
		Events.interact_prompt.emit("")
	# walk filmstrip: side view, 8 frames, one animal crossing the pen
	var w: Animal = nodes[1]
	for i in [0, 2]:   # everyone else out of the picture
		nodes[i].position = Vector3(pen.end.x - 2.5 - i, 0, pen.end.y - 3.0)
		nodes[i].target = nodes[i].position
	p.global_position = Vector3(pen.end.x - 1.5, 0.3, pen.end.y - 4.5)
	w.position = Vector3(pen.position.x + 2.0, 0, c.z)
	w.rotation.y = -PI * 0.5
	w.target = Vector3(pen.end.x - 1.5, 0, c.z)
	w.idle_t = 0.0
	cam.fov = 30
	await tree.create_timer(0.8).timeout
	# feet check in numbers: while a foot is on the ground it should stay where it is
	var leg: Node3D = w.legs[0] if w.legs.size() > 0 else null
	if leg:
		var foot_l := Vector3(0, -leg.position.y, 0)
		var prev_f := (leg.global_transform * foot_l).x
		var prev_b := w.global_position.x
		var slid := 0.0
		var went := 0.0
		var total := 0.0
		var ft0 := Time.get_ticks_msec()
		for k in 150:
			await tree.process_frame
			var f := (leg.global_transform * foot_l).x
			var b := w.global_position.x
			if (f - b) < (prev_f - prev_b):   # foot swinging backwards under the body = standing on it
				slid += f - prev_f
				went += b - prev_b
			total += b - prev_b
			prev_f = f
			prev_b = b
		var fdt := (Time.get_ticks_msec() - ft0) / 1000.0
		print("[pen] feet: walked %.2f m in %.2f s (%.2f m/s); a planted foot slid %.0f%% of the way (0 = perfect, + = dragging, - = moon-walk)" % [total, fdt, total / fdt, 100.0 * slid / maxf(went, 0.001)])
	var x0 := w.position.x
	var t0 := Time.get_ticks_msec()
	# the camera stands still, so a planted foot must stay on the same spot of the picture
	cam.global_position = w.global_position + Vector3(0.6, 0.5, 4.6) * zk
	cam.look_at(w.global_position + Vector3(0.6, 0.45, 0) * zk)
	for k in 8:
		await tree.process_frame
		main._save_shot("walk_%d" % k)
		await tree.create_timer(0.11).timeout
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	print("[pen] walk strip: %.2f m in %.2f s (saving pictures slows the clock; the speed is in the feet line)" % [w.position.x - x0, dt])
	tree.quit()


## Swap an animal's parts for the young model (<kind>_baby_*.glb, same layout), keeping its motion code.
static func _babify(n: Animal, kind: String) -> void:
	var stem := kind + "_baby"
	var s := Animal.sockets(stem)
	if s.is_empty() or n.toon != null:
		print("[pen] no baby model for ", kind)
		return
	for ch in n.visual.get_children():
		n.visual.remove_child(ch)
		ch.queue_free()
	n.legs.clear()
	n.set("coat", null)
	var k := n._scale
	n.visual.add_child(Props.load_model(Animal.DIR + stem + "_body.glb", k, 0.0))
	n.head = Node3D.new()
	n.head.position = n._vec(s.head)
	n.visual.add_child(n.head)
	n.head.add_child(Props.load_model(Animal.DIR + stem + "_head.glb", k, 0.0))
	for lp in s.legs:
		var leg := Node3D.new()
		leg.position = n._vec(lp)
		n.visual.add_child(leg)
		leg.add_child(Props.load_model(Animal.DIR + stem + "_leg.glb", k, 0.0))
		n.legs.append(leg)
	if s.has("coat"):
		var coat := Node3D.new()
		coat.position = n._vec(s.coat)
		n.visual.add_child(coat)
		coat.add_child(Props.load_model(Animal.DIR + stem + "_coat.glb", k, 0.0))
	# shorter legs take shorter steps
	var ratio := float(Animal.sockets(kind).get("leg_length", 0.1)) / maxf(0.01, float(s.get("leg_length", 0.1)))
	if "gait" in n:
		n.set("gait", float(n.get("gait")) * ratio)
	if "_stride" in n:
		n.set("_stride", float(n.get("_stride")) / ratio)
	print("[pen] baby %s: %d parts, legs %.3f m (parent %.3f m), stands %.2f m tall next to %.2f m" % [kind, n.visual.get_child_count(), float(s.leg_length) * k, float(Animal.sockets(kind).leg_length) * k, float(s.size[1]) * k, float(Animal.sockets(kind).size[1]) * k])


## Friend half of the two-player check (`--join ... --shot pen_<kind>` while a host runs `--shot pen_<kind>_host`):
## a late joiner must see the animals, collect from one and buy one through the host.
static func _friend(main: Node, p: Player, kind: String, c: Vector3) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	var def: Dictionary = Defs.ANIMALS[kind]
	var t := 0.0
	var nodes: Array = []
	while t < 15.0:
		nodes.clear()
		for id in world.animal_nodes:
			if (world.animal_nodes[id] as Animal).type == kind:
				nodes.append(world.animal_nodes[id])
		if nodes.size() >= 2:
			break
		await tree.create_timer(0.5).timeout
		t += 0.5
	print("[pen] friend: sees %d %s after joining late (%.1f s)" % [nodes.size(), kind, t])
	if nodes.is_empty():
		print("[pen] FAIL friend sees no ", kind)
		tree.quit()
		return
	var item := String(def.get("product", ""))
	var ready: Animal = null
	for n: Animal in nodes:
		n.idle_t = 999.0
		if n.ready_icon.visible:
			ready = n
	p.global_position = (ready if ready else nodes[0]).global_position + Vector3(-1.1, 0.3, 0.6)
	await tree.create_timer(1.0).timeout
	if item != "":
		var before := int(Game.inventory.get(item, 0))
		print("[pen] friend: one is ready: %s, prompt: %s" % [str(ready != null), (ready if ready else nodes[0]).get_prompt(p)])
		if ready:
			ready.interact(p)
		await tree.create_timer(2.0).timeout
		print("[pen] friend: %s in storage %d -> %d, ready mark now %s" % [item, before, int(Game.inventory.get(item, 0)), str(ready != null and ready.ready_icon.visible)])
	var had := nodes.size()
	var wallet := Game.wallet
	Game.request("buy_animal", [kind])
	await tree.create_timer(2.5).timeout
	var now := 0
	for id in world.animal_nodes:
		if (world.animal_nodes[id] as Animal).type == kind:
			now += 1
	print("[pen] friend: bought one through the host: %d -> %d %s, ranch wallet %d -> %d" % [had, now, kind, wallet, Game.wallet])
	var cam := Camera3D.new()
	cam.fov = 42
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = p.global_position + Vector3(1.6, 1.4, 5.0)
	cam.look_at(p.global_position + Vector3(0.8, 0.5, 0))
	await tree.create_timer(0.6).timeout
	main._save_shot("friend")
	tree.quit()
