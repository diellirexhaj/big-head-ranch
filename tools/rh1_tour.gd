extends RefCounted
## --- rh1 seat --- `-- --newmap --shot rh1town[:id,id,...]`: the town's re-housed places (docs/full/MAP_PLAN.md 5)
## checked one by one: its node stands on its pad, the pad looks at its street, something to stand on at the
## door, a free way from the door to the street, the place's interactables by the door, in and out for walk-in
## shops, the halls' inside checks. One picture per place from its street (shots/full/rh1_<id>_street.png), the
## big places also from the air and inside. Lines: `[rh1] ...`, last `[rh1] DONE fails=N`.
## Where the map builders' ground is not in this checkout, plain plan ground and roads are laid round each place.

const Yard := preload("res://scripts/mapplan/plan_yard.gd")
## id -> [node name in the world, inside point in today's numbers (or null), view from the air too]
const PLACES := {
	"general": ["PlanShop_general", null, false], "diner": ["PlanShop_diner", null, false],
	"post": ["PlanShop_post", null, false], "bank": ["PlanShop_bank", null, false],
	"clothes": ["PlanShop_clothes", null, false], "market": ["PlanPlace_market", null, true],
	"casino": ["CasinoHall", Vector3(326.0, 1.6, 278.0), true], "arcade": ["ArcadeHall", Vector3(315.0, 1.6, 175.0), true],
	"realty": ["PlanPlace_realty", null, false], "clinic": ["PlanPlace_clinic", null, false],
	"garage": ["PlanPlace_garage", null, true], "gas": ["PlanPlace_gas", null, true], "gas2": ["PlanPlace_gas2", null, true],
	"bank_hq": ["SnowcapSavings", null, true, Vector3(150.0, 0.0, 42.0)], "tuning": ["TuningGarage", null, true],
	"toys": ["PlanPlace_toys", null, false], "coffee": ["PlanPlace_coffee", null, false], "hotel": ["PlanPlace_hotel", null, true],
	"cityhall": ["PlanPlace_cityhall", null, true], "chapel": ["PlanPlace_chapel", null, true],
	"watertower": ["PlanPlace_watertower", null, false], "xmasmarket": ["PlanPlace_xmasmarket", null, true],
	"radio": ["PlanPlace_radio", null, true], "funfair": ["PlanPlace_funfair", null, true], "snowmanpark": ["PlanPlace_snowmanpark", null, true],
	"toyworks": ["PlanPlace_toyworks", null, true], "library": ["PlanPlace_library", null, false], "station": ["PlanPlace_station", null, true],
	"windmillgreen": ["PlanPlace_windmillgreen", null, true],
	"gift1": ["PlanPlace_gift1", null, false], "gift3": ["PlanPlace_gift3", null, false],
}
## Interactables that must stand by a place's door (name -> place, metres)
const NEAR_DOOR := {"SnowcapTeller": ["bank_hq", 14.0], "CasinoCounter": ["casino", 30.0],
	"TreeDrop": ["xmasmarket", 16.0], "Talk_Post": ["post", 10.0],
	"Talk_Chef": ["diner", 10.0], "CozyWindow": ["clothes", 10.0], "Shop_coffee": ["coffee", 6.0]}


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	await tree.create_timer(4.0).timeout
	main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var ids: Array = PLACES.keys()
	var every := not Settings.cl_shot.contains(":") or Settings.cl_shot.ends_with(":all")
	if not every:
		ids = Array(Settings.cl_shot.get_slice(":", 1).split(","))
	if world.get_node_or_null("PlanGround") == null and world.get_node_or_null("PlanYard") == null:
		var part := MapPlan.part_root(world, "PlanYard")
		for id: String in ids:
			if MapPlan.place(id).is_empty():
				continue
			var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
			var r := Rect2(float(l["x"]) - 70.0, float(l["z"]) - 70.0, 140.0, 140.0)
			Yard._ground(part, r)
			Yard._roads(part, r)
		print("[rh1] laid plain plan ground and roads round the places (no PlanGround in this checkout)")
		await tree.create_timer(1.0).timeout
	var space := world.get_world_3d().direct_space_state
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1200.0
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	var fails := 0
	for id: String in ids:
		if MapPlan.place(id).is_empty():
			continue   # "plaza", "gift": checked below, not places of the plan
		var row: Array = PLACES.get(id, ["PlanPlace_" + id, null, false])
		var l := MapPlan.lot(String(MapPlan.place(id)["lot"]))
		var door := MapPlan.door(String(l["id"]))
		var fc: Array = l["face"]
		var out := Vector3(float(fc[0]), 0.0, float(fc[1])).normalized()
		var fr: Array = l["front"]
		var street := door + out * (Vector2(float(fr[0]) - door.x, float(fr[1]) - door.z).length() + 2.0)
		street.y = MapPlan.surface_height(street.x, street.z)
		var side := Vector3(-out.z, 0.0, out.x)
		var bad: Array = []
		var notes: Array = []
		var n := world.find_child(String(row[0]), true, false) as Node3D
		if n == null:
			bad.append("no node '%s'" % String(row[0]))
		else:
			var want := MapPlan.from_today(id, row[3] as Vector3) if row.size() > 3 else MapPlan.rehouse_xf(id).origin
			if id.begins_with("gift"):   # built at its anchor (no today frame)
				want = MapPlan.anchor(id).origin
			if n.global_transform.origin.distance_to(want) > 0.05:
				bad.append("the node stands at %s, the plan wants %s" % [str(n.global_position.snappedf(0.1)), str(want.snappedf(0.1))])
		if MapPlan.anchor(id).basis.z.dot(out) < 0.95:
			bad.append("the pad does not look at its street")
		# the plan's ground is solid only round players: stand by the door first, let its tiles come in
		p.global_position = door + out * 2.0 + Vector3(0, 1.0, 0)
		await tree.create_timer(0.8).timeout
		# something to stand on at the door, a free way to the street
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(door + out * 0.6 + Vector3(0, 3.0, 0), door + out * 0.6 + Vector3(0, -3.0, 0)))
		if hit.is_empty() or absf((hit["position"] as Vector3).y - door.y) > 0.45:
			bad.append("nothing to stand on at the door (%s)" % ("no floor" if hit.is_empty() else "floor at %.2f, door at %.2f" % [(hit["position"] as Vector3).y, door.y]))
		for hgt: float in [0.6, 1.5]:
			var from := door + Vector3(0, hgt, 0) + out * 0.7
			var rq := PhysicsRayQueryParameters3D.create(from, Vector3(street.x, maxf(street.y, door.y) + hgt, street.z))
			if p is CollisionObject3D:
				rq.exclude = [(p as CollisionObject3D).get_rid()]   # the test player stands by the door (for the ground tiles)
			var h2 := space.intersect_ray(rq)
			if not h2.is_empty():
				bad.append("the way to the street is blocked at %.1f m by %s" % [(h2["position"] as Vector3).distance_to(from), String((h2["collider"] as Node).get_path()).trim_prefix("/root/Main/")])
				break
		var near := 0
		for it: Node in tree.get_nodes_in_group("interactable"):
			if it is Node3D and (it as Node3D).global_position.distance_to(door) < 12.0:
				near += 1
		for nm: String in NEAR_DOOR:
			if String(NEAR_DOOR[nm][0]) != id:
				continue
			var it := world.find_child(nm, true, false) as Node3D
			if it == null or it.global_position.distance_to(door) > float(NEAR_DOOR[nm][1]):
				bad.append("%s is %s from the door" % [nm, "missing" if it == null else "%.1f m" % it.global_position.distance_to(door)])
			else:
				notes.append("%s %.1f m from the door" % [nm, it.global_position.distance_to(door)])
		if id in ["gas", "gas2"]:
			var gsp: Vector3 = MapBuilder.GAS_SPOTS[0 if id == "gas" else 1]
			notes.append("pumps %.1f m from the door" % Vector2(gsp.x - door.x, gsp.z - door.z).length())
			if Vector2(gsp.x - door.x, gsp.z - door.z).length() > 14.0:
				bad.append("the refuel spot (GAS_SPOTS) is not at this station")
		# the shop's own door (world.gd _build_shops) and its pallet
		var shop_door := world.find_child("Shop_" + id, true, false) as Node3D
		if shop_door:
			var dd := Vector2(shop_door.global_position.x - door.x, shop_door.global_position.z - door.z).length()
			notes.append("door E %.1f m from the plan's door, %.2f m above it" % [dd, shop_door.global_position.y - door.y])
			if dd > 6.0 or absf(shop_door.global_position.y - door.y - 0.8) > 0.6:
				bad.append("the shop door's E is %.1f m from the door, %.2f m up" % [dd, shop_door.global_position.y - door.y])
		var pallet := world.get_node_or_null("Pallet_" + id) as Node3D
		if pallet:
			var pp := pallet.global_position
			notes.append("pallet %.1f m from the door" % pp.distance_to(door))
			if MapPlan.on_road(pp.x, pp.z, 0.5) or (pp - door).dot(out) > 0.5:
				bad.append("the pallet stands on the street side of the door line (%s)" % str(pp.snappedf(0.1)))
		for npc: String in ["NPC_Postmaster_Pip", "NPC_Chef_Juniper"]:
			var nn := world.get_node_or_null(npc) as Node3D
			if nn and ((id == "post" and npc.contains("Pip")) or (id == "diner" and npc.contains("Chef"))):
				notes.append("%s %.1f m from the door, %.2f m above it" % [npc.trim_prefix("NPC_"), Vector2(nn.position.x - door.x, nn.position.z - door.z).length(), nn.position.y - door.y])
				if nn.position.distance_to(door) > 10.0:
					bad.append("%s stands %.1f m from the door" % [npc, nn.position.distance_to(door)])
		# in and out
		if id in StoreInteriors.WALK_IN:
			StoreInteriors.enter(p, id)
			await tree.create_timer(0.5).timeout
			if StoreInteriors.room_of(p.global_position) != id:
				bad.append("going in does not reach the room")
			var o := StoreInteriors.outside(id)
			notes.append("out again %.1f m from the door" % Vector2(o.x - door.x, o.z - door.z).length())
			if Vector2(o.x - door.x, o.z - door.z).length() > 8.0 or MapPlan.on_road(o.x, o.z):
				bad.append("coming out puts you at %s, the door is %s" % [str(o.snappedf(0.1)), str(door.snappedf(0.1))])
			p.global_position = o
		if row[1] != null:
			var inside := MapPlan.from_today(id, row[1] as Vector3)
			p.global_position = inside - Vector3(0, 1.0, 0)
			await tree.create_timer(0.4).timeout
			if id == "arcade" and not ArcadeHall.is_inside(p.global_position):
				bad.append("ArcadeHall.is_inside() does not know its hall on the pad")
			if id == "arcade" and ArcadeHall.is_inside(street + Vector3(0, 1, 0)):
				bad.append("ArcadeHall.is_inside() says the street is inside")
			if id == "casino":
				var cnt := world.find_child("CasinoCounter", true, false) as Node3D
				var q := MapPlan.to_today("casino", cnt.global_position) if cnt else Vector3.ZERO
				if cnt == null or q.x < CasinoHall.X0 or q.x > CasinoHall.X1 or q.z < CasinoHall.Z0 or q.z > CasinoHall.Z1:
					bad.append("the chips counter's E is not inside the hall (%s today)" % str(q.snappedf(0.1)))
				var dn := MapPlan.to_today("casino", p.global_position) - CasinoExt.CENTER
				if not (absf(dn.x) < 12.0 and absf(dn.z) < 11.0 and absf(dn.y) < 6.0):
					bad.append("CasinoExt's reach check does not see a player inside the hall")
			var eye_in := MapPlan.from_today(id, Vector3(317.6, 2.7, 285.3)) if id == "casino" else inside + Vector3(0, 0.4, 0) + MapPlan.dir_from_today(id, Vector3(0, 0, 1)) * 5.0
			var at_in := MapPlan.from_today(id, Vector3(330.5, 1.3, 273.0)) if id == "casino" else inside - MapPlan.dir_from_today(id, Vector3(0, 0, 1)) * 4.0
			await _snap(main, cam, "rh1_%s_inside" % id, eye_in, at_in)
		# pictures
		# the first eye across the street with a clear view of the door (the lots builder fills the other side now)
		var look := door + Vector3(0, 3.0, 0) - out * 4.0
		var eye := street + out * 9.0 + side * 8.0 + Vector3(0, 3.0, 0)
		for cand: Vector3 in [out * 9.0 + side * 8.0, out * 9.0 - side * 8.0, out * 5.0 + side * 5.0, out * 4.0, out * 4.0 + Vector3(0, 6.0, 0)]:
			var e := street + cand + Vector3(0, 3.0, 0)
			e.y = maxf(e.y, MapPlan.surface_height(e.x, e.z) + 3.0)
			var vq := PhysicsRayQueryParameters3D.create(e, door + Vector3(0, 2.0, 0) + out * 1.5)
			if p is CollisionObject3D:
				vq.exclude = [(p as CollisionObject3D).get_rid()]
			if space.intersect_ray(vq).is_empty():
				eye = e
				break
		p.global_position = street + out * 3.0 + Vector3(0, 1.0, 0)
		await _snap(main, cam, "rh1_%s_street" % id, eye, look)
		if bool(row[2]):
			await _snap(main, cam, "rh1_%s_air" % id, door + out * 40.0 + side * 26.0 + Vector3(0, 48.0, 0), door - out * 8.0)
		var verdict := "PASS" if bad.is_empty() else "FAIL"
		if not bad.is_empty():
			fails += 1
		print("[rh1] %s (%s, %s): pad %s door %s | %d interactables by the door | %s | %s%s" % [id, String(MapPlan.place(id)["name"]), String(l.get("address", "")),
			str(MapPlan.anchor(id).origin.snappedf(0.1)), str(door.snappedf(0.1)), near, ", ".join(notes), verdict, (": " + "; ".join(bad)) if not bad.is_empty() else ""])
	# the town square on the plan's Old Town Plaza: the Mayor, the festival gift and the goods stall round PLAZA
	if every or Settings.cl_shot.contains("plaza"):
		var pz := MapBuilder.PLAZA
		var pbad: Array = []
		var pnotes: Array = []
		var sq := world.find_child("PlanPlace_plaza", true, false) as Node3D
		if sq == null:
			pbad.append("no town square node")
		for nm: String in ["Talk_Mayor", "OpenGift", "GoodsStallFront"]:
			var it := world.find_child(nm, true, false) as Node3D
			if it == null or Vector2(it.global_position.x - pz.x, it.global_position.z - pz.z).length() > 32.0 or absf(it.global_position.y - MapPlan.height(it.global_position.x, it.global_position.z) - 0.9) > 0.8:
				pbad.append("%s %s" % [nm, "missing" if it == null else "at %s" % str(it.global_position.snappedf(0.1))])
			else:
				pnotes.append("%s %.1f m from the square" % [nm, Vector2(it.global_position.x - pz.x, it.global_position.z - pz.z).length()])
		await _snap(main, cam, "rh1_plaza_street", pz + Vector3(14, 4.0, -40), pz + Vector3(0, 4.0, 6))
		await _snap(main, cam, "rh1_plaza_air", pz + Vector3(40, 50, -50), pz + Vector3(0, 0, 6))
		if not pbad.is_empty():
			fails += 1
		print("[rh1] plaza (Old Town Plaza): square at %s | %s | %s%s" % [str(pz.snappedf(0.1)), ", ".join(pnotes), "PASS" if pbad.is_empty() else "FAIL", (": " + "; ".join(pbad)) if not pbad.is_empty() else ""])
	# the gift run's mailboxes stand at the plan's five gift houses, off the street
	if every or Settings.cl_shot.contains("gift"):
		for i in 5:
			var gl := MapPlan.lot(String(MapPlan.place("gift%d" % (i + 1)).get("lot", "")))
			var mb := world.get_node_or_null("Mailbox%d" % i) as Node3D
			if gl.is_empty() or mb == null:
				print("[rh1] gift%d: FAIL no lot or no mailbox" % (i + 1))
				fails += 1
				continue
			var fr := Vector2(float(gl["front"][0]), float(gl["front"][1]))
			var d := Vector2(mb.position.x, mb.position.z).distance_to(fr)
			var ok := d < 6.0 and not MapPlan.on_road(mb.position.x, mb.position.z) and absf(mb.position.y - MapPlan.height(mb.position.x, mb.position.z)) < 0.3
			if not ok:
				fails += 1
			print("[rh1] gift%d (%s): mailbox %.1f m from the lot's front, %s | %s" % [i + 1, String(gl["address"]), d, str(mb.position.snappedf(0.1)), "PASS" if ok else "FAIL"])
	print("[rh1] DONE fails=%d" % fails)
	cam.queue_free()
	await tree.create_timer(0.3).timeout
	tree.quit()


static func _snap(main: Node, cam: Camera3D, nm: String, pos: Vector3, at: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(at, Vector3.UP)
	cam.current = true
	await main.get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/%s.png" % nm)
	print("[rh1] picture shots/full/%s.png" % nm)
