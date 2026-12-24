class_name ItemsShots
extends RefCounted
## Items seat: test modes with pictures (saved to shots/full/items_*.png).
##   --shot ext_items_test     rule checks only (ItemsExt.selftest), prints [items] SELFTEST PASS / FAIL
##   --shot ext_items          host alone: a yard of piles, carrying, X and E by real key presses, save / forget /
##                             load in a private folder inside the seat, then 600 things: draw calls and frame time
##   --shot ext_items_host     two-PC check, host side: lays the yard out, sets 3 planks down with X, waits
##   --shot ext_items_friend   two-PC check, the friend who joins LATE: sees it all, picks the 3 planks up (E),
##                             adds them to the pile of 37 (E) -> 40, both grab one bucket, far away is refused
## Places come from named spots (Spots / RanchSpots helpers), never from numbers.

static var _fails := 0
static var _last_toast := ""


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "items_test":
		var fails := ItemsExt.selftest()
		if fails.is_empty():
			print("[items] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[items] SELFTEST FAIL: ", f)
		tree.quit()
		return
	var p := player as Player
	var hub := (main.world as Node3D).get_node_or_null("ItemsWorld") as ItemsWorld
	if p == null or hub == null:
		print("[items] SHOT FAIL: no player or no ItemsWorld")
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_fails = 0
	Events.toast.connect(func(t: String) -> void: _last_toast = t)
	match mode:
		"items_host":
			await _host(main, p, hub)
		"items_friend":
			await _friend(main, p, hub)
		_:
			await _tour(main, p, hub)
	print("[items] DONE fails=", _fails)
	tree.quit()


# ------------------------------------------------------------------ small helpers
static func _check(ok: bool, what: String) -> void:
	if ok:
		print("[items] PASS ", what)
	else:
		_fails += 1
		print("[items] FAIL ", what)


static func _wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func _snap(main: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _frames(main, 3)
	main.get_viewport().get_texture().get_image().save_png("res://shots/full/items_%s.png" % n)
	print("[items] saved items_", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


static func _cam(main: Node, pos: Vector3, look: Vector3, fov: float = 50.0) -> Camera3D:
	var cam := main.get_node_or_null("ItemsShotCam") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "ItemsShotCam"
		main.add_child(cam)
		main._attach_fx(cam)
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(look)
	cam.make_current()
	return cam


static func _key(main: Node, keycode: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(main, 2)


## An open, flat piece of the ranch yard for the test (same answer on every PC): the free spot nearest to the
## middle between the well and the gate, with nothing standing on a patch of 18 x 22 m round it (trees, sheds:
## the pictures look at it from the south, +z). Worked out once per run.
static var _yard := Vector3.INF


static func yard() -> Vector3:
	if _yard != Vector3.INF:
		return _yard
	var mid := (Spots.at("well") + Spots.at("gate")) * 0.5
	var tall := _tall_things(Vector2(mid.x, mid.z))
	var cands: Array = []
	for ix in range(-22, 23):
		for iz in range(-22, 23):
			cands.append(Vector2(mid.x + float(ix) * 2.0, mid.z + float(iz) * 2.0))
	var m2 := Vector2(mid.x, mid.z)
	cands.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(m2) < b.distance_squared_to(m2) or (a.distance_squared_to(m2) == b.distance_squared_to(m2) and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	var best := mid
	for c: Vector2 in cands:
		if RanchSpots.blocked(c.x, c.y, 9.0) or RanchSpots.on_path(c.x, c.y, 7.0) or not RanchSpots.is_land(c.x, c.y, 9.0):
			continue
		var h := MapBuilder.height(c.x, c.y)
		var area := Rect2(c.x - 9.0, c.y - 8.0, 18.0, 22.0)
		var free := true
		for t: Array in tall:
			if (t[0] as Rect2).intersects(area) and float(t[1]) > h + 0.7:
				free = false
				break
		if free:
			best = Vector3(c.x, 0.0, c.y)
			break
	best.y = MapBuilder.height(best.x, best.z)
	_yard = best
	print("[items] test yard at ", best.snapped(Vector3(0.1, 0.1, 0.1)), " (", tall.size(), " standing things looked at)")
	return best


## Everything drawn that stands still in the world (not players, animals, cars, snow or the items themselves;
## not the ground or a map-wide MultiMesh): [[its floor rectangle, its top], ...].
static func _tall_things(mid: Vector2) -> Array:
	var out: Array = []
	var tree := Engine.get_main_loop() as SceneTree
	var world := tree.get_first_node_in_group("world") as Node
	if world == null:
		return out
	var skip: Array = [world.get_node_or_null("ItemsWorld"), world.get("players_root")]
	for n: Node in world.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if gi == null or gi is GPUParticles3D or gi is CPUParticles3D or gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var anc := gi.get_parent()
		var drop := false
		while anc != null and anc != world:
			if anc in skip or anc is CharacterBody3D or anc is RigidBody3D:   # players, animals, cars move
				drop = true
				break
			anc = anc.get_parent()
		if drop:
			continue
		var bb := gi.global_transform * gi.get_aabb()
		if bb.size.x > 40.0 or bb.size.z > 40.0:
			# a MultiMesh spread wide (the tree belt, scattered trees): each copy on its own, near the ranch only
			var mmi := gi as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var mm := mmi.multimesh
			var ma := mm.mesh.get_aabb()
			var cnt := mm.instance_count if mm.visible_instance_count < 0 else mini(mm.visible_instance_count, mm.instance_count)
			for i in cnt:
				var xf := mmi.global_transform * mm.get_instance_transform(i)
				if Vector2(xf.origin.x, xf.origin.z).distance_to(mid) > 80.0:
					continue
				var b2 := xf * ma
				out.append([Rect2(b2.position.x, b2.position.z, b2.size.x, b2.size.z), b2.end.y])
			continue
		out.append([Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z), bb.end.y])
	return out


## Stand `dist` in front (south, +z) of a spot and look at it.
static func _stand(p: Player, at: Vector3, dist: float = 1.5, side: float = 0.0) -> void:
	p.global_position = at + Vector3(side, 0.25, dist)
	p.velocity = Vector3.ZERO
	var yaw := atan2(-(at.x - p.global_position.x), -(at.z - p.global_position.z))
	p._facing = yaw
	p._yaw = yaw
	p.rotation.y = yaw


static func _qty(id: int) -> int:
	var r := ItemsExt.row_of(id)
	return int(r[ItemsExt.I_QTY]) if not r.is_empty() else 0


static func _held_text(peer: int) -> String:
	return String(Game.carry.get(peer, ""))


## One line that is the same on every PC when they agree: how many rows, how many things, a sum over all.
static func digest() -> String:
	var n := 0
	var sum := 0
	for id: int in ItemsExt.rows:
		var r: Array = ItemsExt.rows[id]
		n += int(r[ItemsExt.I_QTY])
		sum = (sum + id * 31 + int(r[ItemsExt.I_QTY]) * 977 + String(r[ItemsExt.I_KIND]).hash() % 9973 + roundi(float(r[ItemsExt.I_X]) * 100.0) * 7 + roundi(float(r[ItemsExt.I_Z]) * 100.0) * 13 + int(r[ItemsExt.I_DATA]) * 101 + String(r[ItemsExt.I_WHERE]).hash() % 9973) % 1000000007
	return "rows=%d things=%d sum=%d" % [ItemsExt.rows.size(), n, sum]


## The fixed test yard of the two-PC check (host).
static func _lay_yard(y: Vector3) -> Dictionary:
	var out := {}
	out["pile"] = ItemsExt.spawn("wood", 37, y)
	out["logs"] = ItemsExt.spawn("log", 7, y + Vector3(3.5, 0, 0))
	out["bucket"] = ItemsExt.spawn("bucket", 1, y + Vector3(-3.0, 0, 0), 0.4, 1)
	out["crate"] = ItemsExt.spawn("c:egg", 5, y + Vector3(-3.0, 0, 2.5))
	out["feed"] = ItemsExt.spawn("feed", 6, y + Vector3(0, 0, -3.5))
	return out


# ------------------------------------------------------------------ two PCs
## The other player's peer id (0 = alone).
static func _other() -> int:
	for k: Variant in Net.players:
		if int(k) != Net.my_id():
			return int(k)
	return 0


static func _pickup_name() -> String:
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "bramble":
			return String(v.name)
	return ""


## How many objects the load on a vehicle is drawn with on THIS PC.
static func _bed_objects(v: Vehicle) -> int:
	if v == null or v.cargo_root == null or v.cargo_root.get_parent() == null:
		return -1
	var n := 0
	var node := v.cargo_root.get_parent().get_node_or_null(ItemsBed.NODE)
	if node != null:
		for c: Node in node.get_children():
			if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).multimesh != null:
				n += (c as MultiMeshInstance3D).multimesh.instance_count
	return n


## Waits (at most `sec`) until `ok` says yes; the answer.
static func _until(main: Node, ok: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if ok.call():
			return true
		await _wait(main, 0.2)
		t += 0.2
	return bool(ok.call())


static func _host(main: Node, p: Player, hub: ItemsWorld) -> void:
	Game.minutes = 11.0 * 60.0
	var me := Net.my_id()
	var y := yard()
	var ids := _lay_yard(y)
	# the host carries 3 planks seven metres away and sets them down with X (a real key press)
	_stand(p, y + Vector3(7.0, 0, 0), 1.2)
	await _wait(main, 1.0)
	ItemsExt.give(me, "wood", 3)
	await _wait(main, 0.6)
	_check(p.carrying == "item:wood:3" and p.carry_visual != null, "host holds 3 planks (and sees them in the hands)")
	await _key(main, KEY_X)
	await _wait(main, 0.6)
	var small := ItemsExt.nearest(y + Vector3(7.0, 0, 0), "wood", 2.0)
	_check(p.carrying == "" and small > 0 and _qty(small) == 3, "X set the 3 planks down in front of the host")
	# a bucket, a can and a lantern hang from one hand (pictures; the thing goes away again afterwards)
	for k: String in ["bucket", "jerry_can", "lantern"]:
		Game._set_carry(me, "")
		await _frames(main, 2)
		ItemsExt.give(me, k, 1, 1 if k == "bucket" else 0)
		await _wait(main, 0.9)
		if k == "bucket":
			_check(p.rig != null and p.rig.carry_mode == "hang", "a bucket hangs from the hand (carry mode %s)" % (p.rig.carry_mode if p.rig else "?"))
		_cam(main, p.global_position + Vector3(1.3, 1.3, -2.7), p.global_position + Vector3(0, 0.8, 0), 42.0)
		await _snap(main, "hang_" + k)
	Game._set_carry(me, "")
	p.camera.make_current()
	_stand(p, y + Vector3(-3.0, 0, 0), 1.3)   # wait at the bucket for the race
	var pick := _pickup_name()
	var pk: Vehicle = (main.world as Node).get_vehicle(pick) as Vehicle if pick != "" else null
	var pk_home := pk.global_position if pk != null else Vector3.ZERO
	print("[items] HOST READY ", digest(), " drawn_wood=", hub.drawn("wood"))
	var t := 0.0
	var last := ""
	var phase := 0
	var full_t := -1.0
	var seen_friend := false
	while t < 420.0:
		await _wait(main, 0.25)
		t += 0.25
		var fid := _other()
		if fid != 0:
			seen_friend = true
		var fh := String(Game.carry.get(fid, "")) if fid != 0 else ""
		match phase:
			0:   # the pile is full: both go for the one bucket
				if _qty(int(ids.pile)) == 40:
					if full_t < 0.0:
						full_t = t
					elif t - full_t >= 1.5:
						await _key(main, KEY_E)
						phase = 1
			1:   # the friend comes with a feed sack to hand it over: free the hands
				if fh.begins_with("item:feed:"):
					if p.carrying != "":
						await _key(main, KEY_X)
						await _wait(main, 0.5)
					_check(p.carrying == "", "host: hands free for the hand-over (X set the bucket down)")
					phase = 2
			2:   # the friend pressed G: take it with E
				if ItemsExt.offers.has(me):
					await _wait(main, 0.8)
					_check(p.interact_target is ItemsWorld.PersonSpot and hub._person.get_prompt(p).begins_with("E: Take"), "host reads: %s" % hub._person.get_prompt(p))
					await _snap(main, "host_take_offer")
					await _key(main, KEY_E)
					await _wait(main, 0.8)
					_check(p.carrying == "item:feed:1" and not Game.carry.has(fid), "host: E took the feed sack the friend offered with G")
					phase = 3
			3:   # set the sack down, take a barrel (the test hands it out) and wait for help
				await _key(main, KEY_X)
				await _wait(main, 0.6)
				ItemsExt.give(me, "barrel", 1)
				await _wait(main, 0.6)
				_check(p.carrying == "item:barrel:1" and is_equal_approx(ItemsCarry.pace(p), 0.4), "host: a barrel alone is pushed at 40 percent of walking speed")
				phase = 4
			4:   # the friend took the other end
				if fid != 0 and ItemsExt.helper_of(me) == fid:
					_check(is_equal_approx(ItemsCarry.pace(p), 1.0), "host: with the friend's hands the barrel is carried at walking speed")
					await _snap(main, "host_two_carry")
					await _wait(main, 3.0)
					await _key(main, KEY_X)
					await _wait(main, 0.8)
					_check(p.carrying == "" and not Game.carry.has(fid) and ItemsExt.count_near(p.global_position, "barrel", 5.0) == 1, "host: X set the barrel down and the friend's hands are free again")
					phase = 5
			5:   # the pickup: five slots filled by the test, the friend adds the sixth with E
				if pk != null:
					p.global_position = pk.global_position + pk.global_transform.basis.x.normalized() * 2.6 + Vector3(0, 0.3, 0)
					await _wait(main, 0.6)
					for one: Array in [["log", 1], ["feed", 1], ["bucket", 1], ["hay_bale", 1], ["stone", 2]]:
						Game._set_carry(me, ItemsDefs.to_carry(String(one[0]), int(one[1])))
						ItemsExt.load_bed(me, pick)
					_check(ItemsExt.slots_used(pick) == 5 and p.carrying == "", "host: five slots of the pickup are loaded")
					print("[items] HOST BED READY slots=", ItemsExt.slots_used(pick), " objects=", _bed_objects(pk))
				phase = 6
			6:   # six slots: "drive" the pickup 25 m (the host moves the parked car) - the load rides along
				if pk != null and ItemsExt.slots_used(pick) == 6:
					await _wait(main, 1.0)
					var objs := _bed_objects(pk)
					Game.request("enter_vehicle", [pick])        # the host takes the wheel, as a player would
					await _wait(main, 1.0)
					var target := y + Vector3(5.5, 0.8, 5.5)
					if target.distance_to(pk_home) < 17.0:
						target = pk_home + pk.global_transform.basis.z.normalized() * -25.0 + Vector3(0, 0.6, 0)
					pk.global_transform = Transform3D(pk.global_transform.basis, target)
					pk.linear_velocity = Vector3.ZERO
					await _wait(main, 2.5)
					_check(p.seat_vehicle == pk and _bed_objects(pk) == objs and objs >= 9 and ItemsExt.slots_used(pick) == 6, "host: after the drive (%.0f m) the pickup still shows its six loaded slots (%d objects)" % [pk.global_position.distance_to(pk_home), _bed_objects(pk)])
					await _snap(main, "host_bed_after_drive")
					print("[items] HOST DROVE ", snappedf(pk.global_position.distance_to(pk_home), 0.1), " m, objects=", _bed_objects(pk))
					await _wait(main, 3.0)
					Game.request("exit_vehicle", [pick])
					phase = 7
		var line := "%s pile=%d phase=%d host_holds=%s friend_holds=%s bed=%d" % [digest(), _qty(int(ids.pile)), phase, _held_text(me), fh, ItemsExt.slots_used(pick)]
		if line != last:
			last = line
			print("[items] HOST NOW ", line)
		if seen_friend and fid == 0 and t > 20.0:
			break
	print("[items] HOST END ", digest(), " drawn_wood=", hub.drawn("wood"), " phase=", phase)


static func _friend(main: Node, p: Player, hub: ItemsWorld) -> void:
	await _wait(main, 4.0)
	var me := Net.my_id()
	var y := yard()
	# joined late: everything the host laid out must be here already
	var pile := ItemsExt.nearest(y, "wood", 1.0)
	var small := ItemsExt.nearest(y + Vector3(7.0, 0, 0), "wood", 2.0)
	var bucket := ItemsExt.nearest(y + Vector3(-3.0, 0, 0), "bucket", 1.5)
	var logs := ItemsExt.nearest(y + Vector3(3.5, 0, 0), "log", 1.5)
	var feed := ItemsExt.nearest(y + Vector3(0, 0, -3.5), "feed", 1.5)
	_check(ItemsExt.rows.size() == 6 and _qty(pile) == 37 and _qty(small) == 3 and _qty(logs) == 7 and bucket > 0, "late joiner has all six things: pile of 37, the host's 3 planks, 7 logs, bucket, crate, feed (%s)" % digest())
	_check(bucket > 0 and int(ItemsExt.row_of(bucket)[ItemsExt.I_DATA]) == 1, "late joiner sees the bucket full of water")
	_check(hub.drawn("wood") == 40 and hub.drawn("log") == 7 and hub.drawn("feed") == 6 and hub.draw_kinds() == 5, "late joiner's picture shows it: %d planks, %d logs, %d kinds of thing" % [hub.drawn("wood"), hub.drawn("log"), hub.draw_kinds()])
	print("[items] FRIEND JOINED ", digest())
	p.global_position = y + Vector3(2.0, 0.3, 9.0)
	_cam(main, y + Vector3(2.0, 4.5, 11.0), y + Vector3(1.0, 0.3, 0.0), 52.0)
	await _wait(main, 0.6)
	await _snap(main, "friend_sees_yard")
	p.camera.make_current()
	# from far away the host says no
	p.global_position = y + Vector3(40.0, 0.3, 30.0)
	await _wait(main, 1.2)
	_last_toast = ""
	Game.request("items_take", [logs])
	await _wait(main, 1.0)
	_check(p.carrying == "" and _qty(logs) == 7 and _last_toast.begins_with("Too far away"), "from 50 m away the host refuses the friend's pick-up: %s" % _last_toast)
	# E on the host's 3 planks (a real key press), then E on the big pile
	var sp := ItemsExt._row_pos(ItemsExt.row_of(small)) if small > 0 else y
	_stand(p, sp, 1.3)
	await _wait(main, 1.4)
	_check(p.interact_target is ItemsWorld.Spot and String(ItemsWorld.use_of(p, small)[1]).begins_with("E: Pick up 3 planks"), "standing at the planks the friend reads: %s" % String(ItemsWorld.use_of(p, small)[1]))
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.carrying == "item:wood:3" and not ItemsExt.rows.has(small) and p.carry_visual != null, "E: the friend holds the 3 planks, the small pile is gone")
	_stand(p, y, 1.4)
	await _wait(main, 1.4)
	_check(String(ItemsWorld.use_of(p, pile)[1]) == "E: Add your 3 planks to the pile (37 of 40)", "at the big pile the friend reads: %s" % String(ItemsWorld.use_of(p, pile)[1]))
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(_qty(pile) == 40 and p.carrying == "" and hub.drawn("wood") == 40, "E: the pile reads 40, the friend's hands are empty")
	# both players go for the one bucket (the host presses E 1.5 s after the pile is full, the friend at about
	# the same moment). Only while E would really take the bucket: once it is gone the crate next to it is
	# the nearest thing, and a player would read that and not press.
	var bp := ItemsExt._row_pos(ItemsExt.row_of(bucket)) if bucket > 0 else y
	_stand(p, bp, 1.2, 0.8)
	await _wait(main, 0.35)
	var at_bucket := p.interact_target is ItemsWorld.Spot and (p.interact_target as ItemsWorld.Spot).item_id == bucket
	if at_bucket:
		await _key(main, KEY_E)
	print("[items] FRIEND bucket race: pressed E = ", at_bucket)
	await _wait(main, 2.0)
	var mine := p.carrying.begins_with("item:bucket:")
	var theirs := String(Game.carry.get(1, "")).begins_with("item:bucket:")
	var bucket_word := p.carrying if mine else String(Game.carry.get(1, ""))
	_check(not ItemsExt.rows.has(bucket) and (mine != theirs), "two players pressed E on one bucket: exactly one holds it (friend %s, host %s)" % [str(mine), str(theirs)])
	_check(bucket_word == "item:bucket:1:1", "the bucket kept its water (%s)" % bucket_word)
	if mine:
		_stand(p, y + Vector3(0.0, 0, 6.0), 1.0)
		await _wait(main, 1.2)
		await _key(main, KEY_X)
		await _wait(main, 1.0)
		_check(p.carrying == "", "X: the friend set the bucket down")
	# --- hand-over: the friend takes a feed sack and gives it to the host with G; the host takes it with E
	var hp: Node3D = Game._player_node(1)
	_stand(p, ItemsExt._row_pos(ItemsExt.row_of(feed)) if feed > 0 else y, 1.3)
	await _wait(main, 1.3)
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(p.carrying == "item:feed:1" and _qty(feed) == 5, "E: the friend took one feed sack from the pile of 6")
	await _until(main, func() -> bool: return String(Game.carry.get(1, "")) == "", 8.0)
	if hp != null:
		_look(p, hp.global_position + Vector3(1.3, 0, 0.4), hp.global_position)
	await _wait(main, 1.3)
	_check(hub._person.mode == "give" and hub._person.get_prompt(p).begins_with("G: Give"), "next to the host the friend reads: %s" % hub._person.get_prompt(p))
	await _snap(main, "friend_give_prompt")
	await _key(main, KEY_G)
	var given: bool = await _until(main, func() -> bool: return String(Game.carry.get(1, "")) == "item:feed:1", 8.0)
	_check(given and p.carrying == "", "G, then the host's E: the feed sack changed hands (host holds %s, friend %s)" % [String(Game.carry.get(1, "")), p.carrying])
	# --- a heavy thing: the host pushes a barrel alone, the friend takes the other end with E
	var pushing: bool = await _until(main, func() -> bool: return String(Game.carry.get(1, "")) == "item:barrel:1", 12.0)
	if hp != null:
		_look(p, hp.global_position + Vector3(1.4, 0, 0.9), hp.global_position)
	await _wait(main, 1.3)
	_check(pushing and p.interact_target == hub._person and hub._person.mode == "help" and hub._person.get_prompt(p).begins_with("E: Help"), "next to the pushing host the friend reads: %s" % hub._person.get_prompt(p))
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	_check(p.carrying == "help:1" and ItemsExt.helper_of(1) == me, "E: the friend carries the other end of the barrel")
	if hp != null:
		_cam(main, hp.global_position + Vector3(0.6, 1.7, 3.6), (hp.global_position + p.global_position) * 0.5 + Vector3(0, 0.8, 0), 45.0)
	await _snap(main, "friend_two_carry")
	p.camera.make_current()
	var freed: bool = await _until(main, func() -> bool: return p.carrying == "", 10.0)
	_check(freed and ItemsExt.helper_of(1) == 0, "the host set the barrel down: the friend's hands are free again")
	# --- the pickup: the host's five slots are seen here; the friend loads planks as the sixth; it rides along
	var pick := _pickup_name()
	var pk: Vehicle = (main.world as Node).get_vehicle(pick) as Vehicle if pick != "" else null
	var five: bool = await _until(main, func() -> bool: return ItemsExt.slots_used(pick) == 5, 15.0)
	await _wait(main, 0.8)
	_check(five and pk != null and _bed_objects(pk) == 6, "the friend sees the host's five loaded slots on the pickup (%d objects drawn)" % _bed_objects(pk))
	_stand(p, y, 1.4)
	await _wait(main, 1.3)
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(p.carrying == "item:wood:3" and _qty(pile) == 37, "E: the friend took 3 planks from the pile")
	if pk != null:
		var bed: Dictionary = pk.cargo_bed()
		var bz := pk.global_transform.basis.z.normalized()
		var tail := pk.global_position + bz * (float((bed.get("pos") as Vector3).z) + float((bed.get("size") as Vector2).y) * 0.5 + 0.9)
		var home := pk.global_position
		_look(p, tail, pk.global_position)
		await _wait(main, 1.3)
		_check(p.interact_target == pk and pk.get_prompt(p).begins_with("E: Load 3 planks"), "at the tailgate the friend reads: %s" % pk.get_prompt(p))
		await _key(main, KEY_E)
		await _wait(main, 1.0)
		_check(p.carrying == "" and ItemsExt.slots_used(pick) == 6 and _bed_objects(pk) == 9, "E: the planks ride in the sixth slot (%d of %d slots, %d objects drawn)" % [ItemsExt.slots_used(pick), ItemsExt.slots_of(pick), _bed_objects(pk)])
		_cam(main, tail + bz * 2.6 + pk.global_transform.basis.x.normalized() * 2.4 + Vector3(0, 2.3, 0), pk.global_position + bz * 1.2 + Vector3(0, 1.2, 0), 48.0)
		await _snap(main, "friend_bed_six_slots")
		p.camera.make_current()
		var drove: bool = await _until(main, func() -> bool: return pk.global_position.distance_to(home) > 15.0, 15.0)
		await _wait(main, 1.0)
		_check(drove and _bed_objects(pk) == 9 and ItemsExt.slots_used(pick) == 6, "after the host drove it %.0f m the friend still sees the six loaded slots on the pickup" % pk.global_position.distance_to(home))
	await _wait(main, 1.0)
	print("[items] FRIEND END ", digest(), " drawn_wood=", hub.drawn("wood"))


# ------------------------------------------------------------------ host alone: pictures, save, 600 things
static func _measure(main: Node, sec: float) -> Array:
	var tree := main.get_tree()
	var frames := 0
	var draws := 0
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < sec:
		await tree.process_frame
		frames += 1
		draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(1, frames))
	return [draws / maxi(1, frames), ms, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]


static func _tour(main: Node, p: Player, hub: ItemsWorld) -> void:
	Game.minutes = 11.0 * 60.0
	var me := Net.my_id()
	var y := yard()
	# 1. a yard with one full pile of everything that piles, and one of everything that does not
	var x := -6.0
	var z := -5.0
	var kinds: Array = ItemsDefs.KINDS.keys()
	for kind: String in kinds:
		ItemsExt.spawn(kind, ItemsDefs.pile_max(kind), y + Vector3(x, 0, z), 0.0)
		x += 3.0
		if x > 6.5:
			x = -6.0
			z += 3.2
	ItemsExt.spawn("c:egg", 5, y + Vector3(x, 0, z))
	ItemsExt.spawn("bucket", 1, y + Vector3(x + 1.2, 0, z), 0.5, 1)
	ItemsExt.spawn("bucket", 1, y + Vector3(x + 2.0, 0, z + 0.4), 1.1, 2)
	await _wait(main, 0.5)
	p.global_position = y + Vector3(0, 0.3, 9.0)
	_cam(main, y + Vector3(1.0, 5.5, 13.0), y + Vector3(0, 0.3, 0.5), 52.0)
	await _wait(main, 1.0)
	await _snap(main, "yard")
	_cam(main, y + Vector3(-6.5, 2.2, 0.5), y + Vector3(-2.0, 0.4, -4.5), 50.0)
	await _snap(main, "piles_close_1")
	_cam(main, y + Vector3(7.0, 2.4, 3.5), y + Vector3(2.0, 0.3, -1.5), 50.0)
	await _snap(main, "piles_close_2")
	_check(hub.draw_kinds() >= kinds.size() and hub.get_child_count() < 60, "every kind is one MultiMesh: %d kinds drawn, %d nodes under the hub" % [hub.draw_kinds(), hub.get_child_count()])
	ItemsExt.apply_state({})
	await _wait(main, 0.3)
	# 2. carrying: every kind in the hands, seen from the front
	var stage := y + Vector3(0, 0, 4.0)
	_stand(p, stage + Vector3(0, 0, -2.0), -2.0)   # face south, towards the camera
	await _wait(main, 0.6)
	for kind: String in ["wood", "log", "stone", "metal", "feed", "hay_bale", "bucket", "jerry_can", "poultry_crate", "quarter", "lantern", "firewood"]:
		Game._set_carry(me, "")
		await _frames(main, 2)
		ItemsExt.give(me, kind, ItemsDefs.hand_max(kind))
		await _wait(main, 0.9)
		_cam(main, p.global_position + Vector3(1.6, 1.5, 2.9), p.global_position + Vector3(0, 1.0, 0), 42.0)
		await _snap(main, "carry_" + kind)
	# 2b. the same loads in the hands of four different bodies
	var own_app: Dictionary = Settings.sanitize_appearance((Net.players.get(me, {}) as Dictionary).get("appearance", {}))
	for i in 4:
		var app := own_app.duplicate()
		app["body"] = i
		app["frame"] = "f" if i % 2 == 1 else "m"
		app["char"] = HumanBody.PEOPLE[(i * 3 + 1) % HumanBody.PEOPLE.size()]
		p.set_appearance(Settings.sanitize_appearance(app))
		await _wait(main, 0.4)
		for kind: String in ["wood", "hay_bale", "bucket"]:
			Game._set_carry(me, "")
			await _frames(main, 2)
			ItemsExt.give(me, kind, ItemsDefs.hand_max(kind))
			await _wait(main, 0.9)
			_cam(main, p.global_position + Vector3(1.5, 1.4, 2.7), p.global_position + Vector3(0, 0.95, 0), 42.0)
			await _snap(main, "body%d_%s" % [i, kind])
	Game._set_carry(me, "")
	p.set_appearance(own_app)
	await _wait(main, 0.3)
	# 3. X sets it down, E picks it up, E adds to a pile - real key presses
	Game._set_carry(me, "")
	var pile := ItemsExt.spawn("wood", 37, y)
	ItemsExt.give(me, "wood", 3)
	_stand(p, y + Vector3(5.0, 0, 0), 1.2)
	await _wait(main, 1.0)
	await _key(main, KEY_X)
	await _wait(main, 0.8)
	var small := ItemsExt.nearest(y + Vector3(5.0, 0, 0), "wood", 2.0)
	_check(p.carrying == "" and small > 0 and _qty(small) == 3, "X (real key): 3 planks lie in front of the player")
	_cam(main, p.global_position + Vector3(2.2, 1.6, 2.6), y + Vector3(5.0, 0.3, 0), 45.0)
	await _snap(main, "set_down")
	_stand(p, ItemsExt._row_pos(ItemsExt.row_of(small)) if small > 0 else y, 1.3)
	await _wait(main, 1.2)
	main.ui.visible = true
	await _frames(main, 4)
	p.camera.make_current()
	await _snap(main, "prompt_pick_up")
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(p.carrying == "item:wood:3" and not ItemsExt.rows.has(small), "E (real key): the planks are in the hands again")
	_stand(p, y, 1.5)
	await _wait(main, 1.2)
	await _snap(main, "prompt_add_to_pile")
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(_qty(pile) == 40 and p.carrying == "", "E (real key) at the pile of 37: it reads 40")
	await _snap(main, "prompt_pile_40")
	# 3b. the six pockets everyone has (no backpack bought): small things go in and stack; Z with food
	Game.backpacks.erase(me)
	Game._send_backpack(me)
	ItemsExt.give(me, "scrap", 14)
	ItemsExt.give(me, "old_coin", 2)
	for f: String in ["food:pie:3", "food:cocoa:1"]:
		Game._set_carry(me, f)
		await _frames(main, 2)
		await _key(main, KEY_Z)
		await _wait(main, 0.4)
	await _wait(main, 0.5)
	var bp := Game.backpack_items(me)
	_check(Game.backpack_cap(me) == 6 and bp.size() == 5 and String(bp[0]) == "item:scrap:10" and String(bp[1]) == "item:scrap:4", "six pockets without buying: 14 scrap in two stacks, 2 coins, pie and cocoa with Z (%s)" % str(bp))
	await _snap(main, "backpack_six")
	Game.wallet = maxi(Game.wallet, 100000)
	Game._buy_backpack(me, 12)
	await _wait(main, 0.6)
	_check(Game.backpack_cap(me) == 12 and Game.backpack_items(me).size() == 5, "the 12-slot backpack from Cozy Threads keeps what was inside")
	await _snap(main, "backpack_twelve")
	await _key(main, KEY_1)
	await _wait(main, 0.6)
	_check(p.carrying == "item:scrap:10" and Game.backpack_items(me).size() == 4, "key 1 takes the first pocket out into the hands (%s)" % p.carrying)
	Game._set_carry(me, "")
	Game.backpacks.erase(me)
	Game._send_backpack(me)
	main.ui.visible = false
	_cam(main, y + Vector3(2.4, 1.5, 2.6), y + Vector3(0, 0.3, 0), 45.0)
	await _snap(main, "pile_40")
	# 4. save, forget, load (a private folder inside this seat; the real saves are never touched)
	ItemsExt.spawn("bucket", 1, y + Vector3(-3.0, 0, 0), 0.4, 1)
	ItemsExt.spawn("c:egg", 5, y + Vector3(-3.0, 0, 2.5))
	ItemsExt.give(me, "log", 1)
	_stand(p, y + Vector3(0, 0, 5.0), 1.0)
	await _wait(main, 0.6)
	var before := digest()
	var keep_dir: String = Game.save_dir
	var keep_nosave: bool = Settings.cl_nosave
	Game.save_dir = ProjectSettings.globalize_path("res://").path_join("logs/items_save_test_%d" % (Time.get_ticks_usec() % 100000))
	Settings.cl_nosave = false
	var saved: bool = Game.save_game()
	_check(saved, "the game saved into the private test folder")
	ItemsExt.apply_state({})
	await _wait(main, 0.3)
	_check(hub.drawn("wood") == 0 and hub.draw_kinds() == 0, "after forgetting, nothing is drawn")
	var loaded: bool = Game.load_game(false)
	await _wait(main, 0.6)
	var log_back := ItemsExt.nearest(p.global_position, "log", 2.5)
	_check(loaded and _qty(pile) == 40 and ItemsExt.rows.size() == 4 and log_back > 0, "after loading: the pile of 40, the bucket, the crate - and the log the player HELD lies at his feet (%s; before %s)" % [digest(), before])
	_check(hub.drawn("wood") == 40 and hub.draw_kinds() == 4, "after loading it is all drawn again")
	_cam(main, y + Vector3(3.0, 3.2, 8.5), y + Vector3(-0.5, 0.3, 1.5), 50.0)
	await _snap(main, "after_load")
	for fn: String in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp"]:
		if FileAccess.file_exists("%s/%s" % [Game.save_dir, fn]):
			DirAccess.remove_absolute("%s/%s" % [Game.save_dir, fn])
	DirAccess.remove_absolute(Game.save_dir)
	Game.save_dir = keep_dir
	Settings.cl_nosave = keep_nosave
	Game._set_carry(me, "")
	# 5. 600 things: draw calls and frame time before and after
	ItemsExt.apply_state({})
	p.global_position = y + Vector3(0, 0.3, 16.0)
	_cam(main, y + Vector3(4.0, 14.0, 30.0), y + Vector3(0, 0.5, -4.0), 58.0)
	await _wait(main, 2.0)
	var a: Array = await _measure(main, 3.0)
	var t0 := Time.get_ticks_usec()
	var mix: Array = ["wood", "log", "stone", "metal", "feed", "firewood", "hay_bale", "bucket", "c:egg", "quarter", "hide", "lantern"]
	for i in ItemsExt.MAX_ROWS:
		var kind: String = mix[i % mix.size()]
		ItemsExt._new(kind, 1 + (i * 7) % ItemsDefs.pile_max(kind) if bool(ItemsDefs.row(kind).counted) else 5, Vector3(y.x - 29.0 + float(i % 30) * 2.0, y.y, y.z - 34.0 + float(i / 30) * 2.2), float(i % 7) * 0.3, "", 0)
	for id: int in ItemsExt.rows:
		var r: Array = ItemsExt.rows[id]
		r[ItemsExt.I_Y] = MapBuilder.height(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Z]))
		ItemsExt._touched[String(r[ItemsExt.I_KIND])] = true
	var t_put := float(Time.get_ticks_usec() - t0) / 1000.0
	var t1 := Time.get_ticks_usec()
	ItemsExt._show()
	hub._redraw()
	var t_draw := float(Time.get_ticks_usec() - t1) / 1000.0
	await _wait(main, 2.0)
	var b: Array = await _measure(main, 3.0)
	await _snap(main, "fill_600")
	var things := 0
	for id: int in ItemsExt.rows:
		things += ItemsDefs.shown(String(ItemsExt.rows[id][ItemsExt.I_KIND]), int(ItemsExt.rows[id][ItemsExt.I_QTY]))
	# one change in the middle of it all: how long does the picture take?
	var some := ItemsExt.nearest(Vector3(y.x - 29.0, y.y, y.z - 34.0), "wood", 3.0)
	var t2 := Time.get_ticks_usec()
	ItemsExt._take_from(some, 1)
	ItemsExt._show()
	hub._redraw()
	var t_one := float(Time.get_ticks_usec() - t2) / 1000.0
	var tk := Time.get_ticks_usec()
	for i in 100:
		hub._last_seq = -1
		hub._tick()
	var t_tick := float(Time.get_ticks_usec() - tk) / 100000.0
	print("[items] FILL rows=%d objects=%d kinds=%d" % [ItemsExt.rows.size(), things, hub.draw_kinds()])
	print("[items] FILL draw calls %d -> %d (+%d)   frame %.2f ms -> %.2f ms (%+.2f)   nodes %d -> %d   primitives %d -> %d" % [int(a[0]), int(b[0]), int(b[0]) - int(a[0]), float(a[1]), float(b[1]), float(b[1]) - float(a[1]), int(a[2]), int(b[2]), int(a[3]), int(b[3])])
	print("[items] FILL work: making 600 rows %.1f ms, drawing them all %.1f ms, one change redrawn in %.2f ms, the 5-times-a-second look-around %.3f ms, late-join state %d bytes" % [t_put, t_draw, t_one, t_tick, var_to_bytes(ItemsExt.state()).size()])
	_check(int(b[0]) - int(a[0]) < 25, "600 rows add under 25 draw calls (%d)" % (int(b[0]) - int(a[0])))
	ItemsExt.apply_state({})
	await _wait(main, 0.3)
	await _tour_bed(main, p, hub)
	await _tour_heavy(main, p, hub, y)
	await _tour_ghost(main, p, hub, y)


## Stand at `pos` and look at `target`.
static func _look(p: Player, pos: Vector3, target: Vector3) -> void:
	p.global_position = pos + Vector3(0, 0.25, 0)
	p.velocity = Vector3.ZERO
	var yaw := atan2(-(target.x - pos.x), -(target.z - pos.z))
	p._facing = yaw
	p._yaw = yaw
	p.rotation.y = yaw


## 6. the pickup bed: load with E (real key presses), take one thing off, hold E to unload everything
static func _tour_bed(main: Node, p: Player, hub: ItemsWorld) -> void:
	var me := Net.my_id()
	var pick := ""
	for v: Dictionary in Game.vehicles:
		if String(v.type) == "bramble" and pick == "":
			pick = String(v.name)
	var pk: Vehicle = (main.world as Node).get_vehicle(pick) as Vehicle if pick != "" else null
	if pk == null:
		_check(false, "there is a pickup to load")
		return
	var bed: Dictionary = pk.cargo_bed()
	var bz := pk.global_transform.basis.z.normalized()
	var bx := pk.global_transform.basis.x.normalized()
	var tail := pk.global_position + bz * (float((bed.get("pos") as Vector3).z) + float((bed.get("size") as Vector2).y) * 0.5 + 0.9)
	var bed_mid := pk.global_position + bz * float((bed.get("pos") as Vector3).z) + Vector3(0, 1.2, 0)
	for one: Array in [["wood", 3], ["wood", 3], ["wood", 3], ["log", 1], ["feed", 1], ["feed", 1], ["bucket", 1], ["hay_bale", 1]]:
		Game._set_carry(me, "")
		await _frames(main, 2)
		ItemsExt.give(me, String(one[0]), int(one[1]))
		_look(p, tail, pk.global_position)
		await _wait(main, 0.8)
		await _key(main, KEY_E)
		await _wait(main, 0.5)
	_check(p.carrying == "" and ItemsExt.slots_used(pick) == 6, "E (real key) loaded the pickup: %d of %d slots, load %s" % [ItemsExt.slots_used(pick), ItemsExt.slots_of(pick), str(ItemsExt.load_of(pick))])
	_cam(main, tail + bz * 2.6 + bx * 2.4 + Vector3(0, 2.3, 0), bed_mid, 48.0)
	await _wait(main, 0.6)
	await _snap(main, "bed_loaded")
	_cam(main, bed_mid + bx * 3.6 + Vector3(0, 1.6, 0) + bz * 0.6, bed_mid, 48.0)
	await _snap(main, "bed_loaded_side")
	main.ui.visible = true
	p.camera.make_current()
	_look(p, tail, pk.global_position)
	await _wait(main, 0.8)
	await _snap(main, "prompt_bed")
	main.ui.visible = false
	await _key(main, KEY_E)
	await _wait(main, 0.3)
	await _wait(main, 0.8)
	_check(p.carrying == "item:hay_bale:1" and ItemsExt.slots_used(pick) == 5, "E at the tailgate took the hay bale off (the last thing loaded)")
	# hold E: everything else comes off as piles behind the pickup
	Game._set_carry(me, "")
	await _frames(main, 2)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(main, 1.2)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_E
	up.keycode = KEY_E
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(main, 0.6)
	_check(ItemsExt.load_of(pick).is_empty() and ItemsExt.count_near(tail, "wood", 8.0) == 9, "holding E unloaded everything: the bed is empty, 9 planks lie behind the pickup (%s)" % digest())
	_cam(main, tail + bz * 4.2 + bx * 2.6 + Vector3(0, 2.6, 0), tail + bz * 0.8 + Vector3(0, 0.3, 0), 50.0)
	await _snap(main, "bed_unloaded")
	Game._set_carry(me, "")
	ItemsExt.apply_state({})


## 7. a heavy thing is pushed alone at 40 % of walking speed
static func _tour_heavy(main: Node, p: Player, _hub: ItemsWorld, y: Vector3) -> void:
	var me := Net.my_id()
	_look(p, y, y + Vector3(0, 0, 3.0))
	await _wait(main, 0.5)
	ItemsExt.give(me, "barrel", 1)
	await _wait(main, 1.0)
	_check(p.carrying == "item:barrel:1" and is_equal_approx(ItemsCarry.pace(p), 0.4) and not ItemsCarry.may_run(p.carrying), "a barrel alone: pushed at 40 percent of walking speed, no running")
	_cam(main, p.global_position + Vector3(2.4, 1.4, 1.6), p.global_position + Vector3(0, 0.7, 0.6), 45.0)
	await _snap(main, "heavy_push")
	await _key(main, KEY_X)
	await _wait(main, 0.8)
	_check(p.carrying == "" and ItemsExt.count_near(y, "barrel", 6.0) == 1, "X set the barrel down")
	ItemsExt.apply_state({})


## 8. the ghost: hold right mouse, R turns, left mouse places (real mouse and key events)
static func _tour_ghost(main: Node, p: Player, _hub: ItemsWorld, y: Vector3) -> void:
	var me := Net.my_id()
	_look(p, y, y + Vector3(0, 0, -3.0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	p.camera.make_current()
	p._pitch = -0.45
	await _wait(main, 0.6)
	ItemsExt.give(me, "hay_bale", 1)
	await _wait(main, 0.9)
	var c: Vector2 = main.get_viewport().get_visible_rect().size * 0.5
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = c
	down.global_position = c
	Input.parse_input_event(down)
	await _wait(main, 0.5)
	_check(ItemsPlace.active, "holding the right mouse button shows the ghost")
	await _key(main, KEY_R)
	await _wait(main, 0.3)
	await _snap(main, "ghost")
	var n0 := ItemsExt.rows.size()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = c
	click.global_position = c
	Input.parse_input_event(click)
	await _frames(main, 3)
	var click_up := InputEventMouseButton.new()
	click_up.button_index = MOUSE_BUTTON_LEFT
	click_up.pressed = false
	click_up.position = c
	click_up.global_position = c
	Input.parse_input_event(click_up)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_RIGHT
	rel.pressed = false
	rel.position = c
	rel.global_position = c
	Input.parse_input_event(rel)
	await _wait(main, 0.8)
	var placed := ItemsExt.nearest(p.global_position, "hay_bale", 6.0)
	_check(p.carrying == "" and ItemsExt.rows.size() == n0 + 1 and placed > 0 and not ItemsPlace.active, "left mouse put the hay bale where the ghost was (%.1f m away, turned %.0f degrees)" % [
		ItemsExt._row_pos(ItemsExt.row_of(placed)).distance_to(p.global_position) if placed > 0 else -1.0, rad_to_deg(float(ItemsExt.row_of(placed)[ItemsExt.I_YAW]) - p.rotation.y) if placed > 0 else 0.0])
	_cam(main, p.global_position + Vector3(2.6, 2.0, 1.5), p.global_position + Vector3(0, 0.4, -2.0), 48.0)
	await _snap(main, "ghost_placed")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ItemsExt.apply_state({})
