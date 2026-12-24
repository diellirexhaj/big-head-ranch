extends RefCounted
## `-- --newmap --shot maprehouse`: the re-housing recipe proven on three places (docs/full/MAP_PLAN.md section 5):
## Nailed It Hardware (a town shop with a walk-in room), the Snow Globe Picture House (a fun place with its own
## seat), The Hollow Note (the cave bar cut into the mountain). For each: is it on its pad, does its door face its
## street, can you stand at the door and walk out to the street, do its interactables stand at the door, does
## going in and coming out work. Pictures: shots/full/rehouse_<place>_<view>.png. Lines: `[rehouse] ...`.
## Where the map builders' ground is not in this checkout, plain ground and roads from the plan are laid round
## each place first (scripts/mapplan/plan_yard.gd), so the places can be judged on their own.

const Yard := preload("res://scripts/mapplan/plan_yard.gd")
const Cave := preload("res://scripts/ext/cave/cave_build.gd")
const PLACES := ["hardware", "cinema", "cavebar"]
const NODES := {"hardware": "PlanShop_hardware", "cinema": "CinemaHall", "cavebar": "HollowNoteMouth"}


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	await tree.create_timer(4.0).timeout
	main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	if world.get_node_or_null("PlanGround") == null:
		var part := MapPlan.part_root(world, "PlanYard")
		for id: String in PLACES:
			var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
			var r := Rect2(float(l["x"]) - 80.0, float(l["z"]) - 80.0, 160.0, 160.0)
			Yard._ground(part, r)
			Yard._roads(part, r)
		print("[rehouse] laid plain plan ground and roads round the three places (no PlanGround in this checkout)")
		await tree.create_timer(1.0).timeout
	var space := world.get_world_3d().direct_space_state
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1200.0
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	var fails := 0
	for id: String in PLACES:
		var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
		var door := MapPlan.door(String(l["id"]))
		var fc: Array = l["face"]
		var out := Vector3(float(fc[0]), 0.0, float(fc[1])).normalized()   # the way the door looks: at its street
		var fr: Array = l["front"]
		var street := door + out * (Vector2(float(fr[0]) - door.x, float(fr[1]) - door.z).length() + 2.0)   # on the sidewalk
		street.y = MapPlan.surface_height(street.x, street.z)
		var side := Vector3(-out.z, 0.0, out.x)
		var bad: Array = []
		var n := world.get_node_or_null(String(NODES[id])) as Node3D
		if n == null:
			bad.append("no node '%s'" % String(NODES[id]))
		else:
			var a := MapPlan.anchor(id)
			var want := MapPlan.rehouse_xf(id)
			if id == "cavebar":
				want = Cave.site_xf()
			if n.global_transform.origin.distance_to(want.origin) > 0.05 and id != "hardware":
				bad.append("the node stands at %s, the plan wants %s" % [str(n.global_position.snappedf(0.1)), str(want.origin.snappedf(0.1))])
			if id == "hardware" and n.global_transform.origin.distance_to(want.origin) > 0.05:
				bad.append("the shop's frame stands at %s, the plan wants %s" % [str(n.global_position.snappedf(0.1)), str(want.origin.snappedf(0.1))])
			if (a.basis.z).dot(out) < 0.95:
				bad.append("the pad does not look at its street")
		# something to stand on at the door, and a free way from the door to the street
		var q := PhysicsRayQueryParameters3D.create(door + Vector3(out.x * 0.6, 3.0, out.z * 0.6), door + Vector3(out.x * 0.6, -3.0, out.z * 0.6))
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf((hit["position"] as Vector3).y - door.y) > 0.45:
			bad.append("nothing to stand on at the door (%s)" % ("no floor" if hit.is_empty() else "floor at %.2f, door at %.2f" % [(hit["position"] as Vector3).y, door.y]))
		for hgt: float in [0.6, 1.5]:
			var from := door + Vector3(0, hgt, 0) + out * 0.7
			var to := Vector3(street.x, maxf(street.y, door.y) + hgt, street.z)
			var rq := PhysicsRayQueryParameters3D.create(from, to)
			var h2 := space.intersect_ray(rq)
			if not h2.is_empty():
				var hp: Vector3 = h2["position"]
				bad.append("the way to the street is blocked at %.1f m (%.2f m above the door) by %s" % [hp.distance_to(from), hp.y - door.y, String((h2["collider"] as Node).get_path()).trim_prefix("/root/Main/")])
				break
		# interactables by the door
		var near := 0
		for it: Node in tree.get_nodes_in_group("interactable"):
			if it is Node3D and (it as Node3D).global_position.distance_to(door) < 12.0:
				near += 1
		# in and out
		var inout := ""
		if id == "hardware":
			var sp: Array = MapBuilder.SHOP_SPOTS["hardware"]
			var trig := Vector3(float(sp[0]), 0.0, float(sp[1]))
			if Vector2(trig.x - door.x, trig.z - door.z).length() > 6.0:
				bad.append("the shop door's interactable is %.1f m from the door" % Vector2(trig.x - door.x, trig.z - door.z).length())
			StoreInteriors.enter(p, "hardware")
			await tree.create_timer(0.5).timeout
			inout = "inside the room: %s" % str(StoreInteriors.room_of(p.global_position) == "hardware")
			if StoreInteriors.room_of(p.global_position) != "hardware":
				bad.append("going in does not reach the hardware room")
			await _snap(main, cam, "rehouse_hardware_inside", StoreInteriors.entrance("hardware") + Vector3(0, 1.5, 0.5), StoreInteriors.room_center("hardware") + Vector3(0, 1.2, -3.0))
			var o := StoreInteriors.outside("hardware")
			if Vector2(o.x - door.x, o.z - door.z).length() > 8.0:
				bad.append("coming out puts you %.1f m from the door" % Vector2(o.x - door.x, o.z - door.z).length())
			p.global_position = o
		elif id == "cinema":
			var hall := n as CinemaHall
			var lobby := MapPlan.from_today("cinema", Vector3(252.0, 0.6, 248.0))
			p.global_position = lobby
			await tree.create_timer(0.4).timeout
			inout = "lobby inside the hall: %s" % str(hall != null and hall.contains(p.global_position))
			if hall == null or not hall.contains(p.global_position) or hall.contains(door + out * 3.0):
				bad.append("CinemaHall.contains() does not know its lobby on the pad")
			await _snap(main, cam, "rehouse_cinema_inside", MapPlan.from_today("cinema", Vector3(258.0, 3.0, 240.0)), MapPlan.from_today("cinema", Vector3(250.0, 3.6, 219.0)))
			p.global_position = door + out * 2.0 + Vector3(0, 0.5, 0)
		else:
			Cave.go_in(p)
			await tree.create_timer(0.4).timeout
			var ok_in := Cave.cavern_has(p.global_position)
			Cave.go_out(p)
			await tree.create_timer(0.4).timeout
			var back := p.global_position.distance_to(Cave.world(Cave.MOUTH))
			inout = "cavern %s, out again %.1f m inside the mouth" % [str(ok_in), back]
			if not ok_in or back > 8.0:
				bad.append("the cave's way in or out is wrong (%s)" % inout)
			await _snap(main, cam, "rehouse_cavebar_tunnel", Cave.world(Vector3(0.6, Cave.L + 1.7, 1.2)), Cave.world(Vector3(0.0, Cave.L + 1.3, Cave.TUN_END)))
		# pictures from the street and from the air
		var eye := street + out * 10.0 + side * 9.0 + Vector3(0, 3.2, 0)
		eye.y = maxf(eye.y, MapPlan.surface_height(eye.x, eye.z) + 3.2)
		p.global_position = street + out * 3.0 + Vector3(0, 1.0, 0)
		await _snap(main, cam, "rehouse_%s_street" % id, eye, door + Vector3(0, 3.0, 0) - out * 4.0)
		await _snap(main, cam, "rehouse_%s_air" % id, door + out * 45.0 + side * 30.0 + Vector3(0, 55.0, 0), door - out * 6.0)
		var verdict := "PASS" if bad.is_empty() else "FAIL"
		if not bad.is_empty():
			fails += 1
		print("[rehouse] %s (%s, %s): pad %s, door %s facing %s | %d interactables by the door | %s | %s%s" % [id, String(MapPlan.place(id)["name"]), String(l.get("address", "")),
			str(MapPlan.anchor(id).origin.snappedf(0.1)), str(door.snappedf(0.1)), String(l.get("road", "")), near, inout, verdict, (": " + "; ".join(bad)) if not bad.is_empty() else ""])
	print("[rehouse] DONE fails=%d" % fails)
	cam.queue_free()
	await tree.create_timer(0.3).timeout
	tree.quit()


static func _snap(main: Node, cam: Camera3D, nm: String, pos: Vector3, at: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(at, Vector3.UP)
	cam.current = true
	await main.get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/%s.png" % nm)
	print("[rehouse] picture shots/full/%s.png" % nm)
