extends RefCounted
## --- rh2 seat --- `--shot rh2fish` (host) / `--shot rh2fishwatch` (friend): fishing on the new map with a friend
## watching. The host catches a fish in the real minigame at an ice-fishing hut on Glimmerfrost Lake and at a hole on
## the Silverrun (scripts/ext/rh2/rh2_fishing.gd); the friend's PC must see the host fishing at both holes.
## Lines: `[rh2fish] ...`; pictures: shots/full/rh2_fish_<where>.png.

const Fish := preload("res://scripts/ext/rh2/rh2_fishing.gd")


static func run(main: Node, p: Node3D) -> void:
	if Settings.cl_shot.begins_with("rh2fishwatch"):
		await _watch(main)
		return
	var tree := main.get_tree()
	var pl := p as Player
	await tree.create_timer(4.0).timeout
	Game.minutes = 12.0 * 60.0
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var w := 0.0
	while tree.get_nodes_in_group("players").size() < 2 and w < 420.0:
		await tree.create_timer(0.5).timeout
		w += 0.5
	print("[rh2fish] host: %d players after %.0f s" % [tree.get_nodes_in_group("players").size(), w])
	var cam := Camera3D.new()
	cam.fov = 60.0
	(main.get("world") as Node3D).add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	var lake: Array[Vector3] = []
	for sp: Vector3 in Fish.spots():
		if not Fish.river_spots().has(sp):
			lake.append(sp)
	var fails := 0
	var targets := []
	if not lake.is_empty():
		targets.append(["hut", lake[0]])
	if not Fish.river_spots().is_empty():
		targets.append(["river", Fish.river_spots()[0]])
	if targets.size() < 2:
		fails += 1
		print("[rh2fish] FAIL: %d lake holes, %d river holes" % [lake.size(), Fish.river_spots().size()])
	for t: Array in targets:
		var where := String(t[0])
		var sp: Vector3 = t[1]
		var stand := sp + Vector3(1.3, 0.4, 0.0)
		pl.global_position = stand
		pl.velocity = Vector3.ZERO
		await tree.create_timer(2.5).timeout   # the district wakes up, the ice under the hole is there
		var prompt := 0
		for it: Node in tree.get_nodes_in_group("interactable"):
			if it is Node3D and (it as Node3D).global_position.distance_to(sp + Vector3(0, 0.6, 0)) < 0.5:
				prompt += 1
		var got := [""]
		var on_fish := func(f: String) -> void: got[0] = f
		Game.fish_caught.connect(on_fish)
		var n0 := _fish_count()
		pl.start_fishing(sp)
		var t0 := Time.get_ticks_msec()
		var shot := false
		while got[0] == "" and Time.get_ticks_msec() - t0 < 45000 and pl.fishing:
			var fs: FishingSession = pl.fishing
			if fs.phase == "bite" or (fs.phase == "reel" and fs.tension < 0.5):
				fs.press()
			if not shot and Time.get_ticks_msec() - t0 > 1500:
				shot = true
				cam.global_position = sp + Vector3(-5.5, 3.0, 5.5)
				cam.look_at(sp + Vector3(0.6, 0.6, 0.0))
				cam.current = true
				await RenderingServer.frame_post_draw
				main.get_viewport().get_texture().get_image().save_png("res://shots/full/rh2_fish_%s.png" % where)
			await tree.create_timer(0.1).timeout
		Game.fish_caught.disconnect(on_fish)
		await tree.create_timer(2.0).timeout   # the friend sees the rod in the hole
		pl.stop_fishing()
		await tree.create_timer(0.8).timeout
		var ok: bool = got[0] != "" and _fish_count() == n0 + 1 and prompt >= 1 and absf(pl.global_position.y - sp.y) < 1.2
		if not ok:
			fails += 1
		print("[rh2fish] %s hole %s: prompt %d, caught '%s' (storage %d -> %d), player y %.2f on ice %.2f | %s" % [where, str(sp.snappedf(0.1)), prompt, got[0], n0, _fish_count(), pl.global_position.y, sp.y, "PASS" if ok else "FAIL"])
	await tree.create_timer(4.0).timeout
	print("[rh2fish] host DONE fails=%d" % fails)
	cam.queue_free()
	tree.quit()


static func _fish_count() -> int:
	var n := 0
	for k: String in Game.inventory:
		if k.begins_with("fish_") or k.begins_with("junk"):
			n += int(Game.inventory[k])
	return n


## The friend: watch the host's player; every hole where the host stands fishing (state "fish", the rod's line in
## that hole) is counted once. Pass = both the lake hut's hole and a river hole seen.
static func _watch(main: Node) -> void:
	var tree := main.get_tree()
	var seen := {}
	var t := 0.0
	while t < 260.0 and seen.size() < 2:
		await tree.create_timer(0.25).timeout
		t += 0.25
		for n in tree.get_nodes_in_group("players"):
			if str(n.get("state")) != "fish" or n == tree.get_first_node_in_group("local_player"):
				continue
			var hp := (n as Node3D).global_position
			var i := 0
			for sp: Vector3 in Fish.spots():
				if Vector2(sp.x - hp.x, sp.z - hp.z).length() < 4.5 and not seen.has(i):
					seen[i] = true
					var rod: Node = (n as Node).get_node_or_null("FishingRod")
					print("[rh2fish] friend sees %s fishing at %s hole %d %s (rod in a hole: %s)" % [String(n.name), "a river" if Fish.river_spots().has(sp) else "the lake", i, str(sp.snappedf(0.1)), str(rod != null and bool(rod.get("has_spot")))])
				i += 1
	var both := false
	var lake_seen := false
	var river_seen := false
	var i2 := 0
	for sp: Vector3 in Fish.spots():
		if seen.has(i2):
			if Fish.river_spots().has(sp):
				river_seen = true
			else:
				lake_seen = true
		i2 += 1
	both = lake_seen and river_seen
	print("[rh2fish] friend DONE %s (lake %s, river %s)" % ["PASS" if both else "FAIL", str(lake_seen), str(river_seen)])
	await tree.create_timer(1.0).timeout
	tree.quit()
