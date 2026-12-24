class_name OrdersShots
extends RefCounted
## Picture tour and check of selling (orders package):  --shot ext_orders_sell
## A pickup loaded with crates parks at a buying door, E sells the whole load, the receipt shows; then the
## order board, today's prices, and an order delivered at the board. Prints "[orders] DONE fails=N".

const OUT := "res://shots/full/orders_%s.png"


static func run(mode: String, main: Node, player: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var tree := main.get_tree()
	while OrdersNet.inst == null:
		await tree.process_frame
	if mode.begins_with("orders_sell"):
		await _sell(main, player as Player)
	else:
		print("[shot] orders: unknown tour ", mode)
	tree.quit()


static func _snap(main: Node, n: String) -> void:
	await main.get_tree().process_frame
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[shot] orders_%s" % n)


static func _wait(main: Node, secs: float) -> void:
	await main.get_tree().create_timer(secs).timeout


static func _load_vehicle(vname: String, goods: Array) -> int:
	var ids: Array = []
	var slot := 0
	for g: Variant in goods:
		ids.append(ItemsExt._new("c:" + String(g[0]), int(g[1]), Vector3.ZERO, 0.0, "v:%s:%d" % [vname, slot], 0))
		slot += 1
	ItemsExt._send(ids)
	return ids.size()


static func _sell(main: Node, p: Player) -> void:
	var net := OrdersNet.inst
	var fails := 0
	if net.doors.is_empty():
		print("[orders] FAIL no buying door in this world")
		print("[orders] DONE fails=1")
		return
	var shop := String(net.doors[0][0])
	var door: Vector3 = net.doors[0][1]
	var yaw: float = net.doors[0][2]
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var veh := OrdersNet.vehicle_at(door)
	if veh == "":
		# bring the first ranch vehicle to the bay in front of the door
		for vv: Variant in Game.vehicles:
			var vn := Game._vehicle_node(String((vv as Dictionary).get("name", "")))
			if vn and not String((vv as Dictionary).get("type", "")).begins_with("trailer"):
				var at := door + fwd * 4.0 + Vector3(0, 1.0, 0)
				(vn as Node3D).global_transform = Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), at)
				veh = String((vv as Dictionary).get("name", ""))
				break
		await _wait(main, 1.5)
	if veh == "":
		print("[orders] FAIL no ranch vehicle to sell from")
		fails += 1
	else:
		_load_vehicle(veh, [["egg", 12], ["milk", 6], ["carrot", 10]])
	ItemsExt.give(Net.my_id(), "c:cabbage", 5)
	p.global_position = door + fwd * 1.2 + Vector3(0, 0.3, 0)
	p._facing = yaw + PI
	await _wait(main, 1.0)
	var cam := Camera3D.new()
	main.add_child(cam)
	var right := Vector3(fwd.z, 0, -fwd.x)
	cam.global_position = door + fwd * 7.5 + right * 2.5 + Vector3(0, 2.6, 0)
	cam.look_at(door + right * 1.0 + fwd * 0.5 + Vector3(0, 1.2, 0), Vector3.UP)
	cam.current = true
	var offer := net.offer(Net.my_id(), 0)
	print("[orders] the door offers: ", offer, "   prompt: ", net._door_prompt(p, 0))
	await _snap(main, "01_door_with_load")
	var w0 := Game.wallet
	var expect := 0
	for k: Variant in offer:
		expect += OrdersData.price(String(k), shop, Game.day) * int(offer[k])
	Game.request("orders_sell", [0])
	await _wait(main, 0.8)
	await _snap(main, "02_receipt")
	if Game.wallet - w0 != expect or expect <= 0:
		print("[orders] FAIL the wallet went up %d, the door promised %d" % [Game.wallet - w0, expect])
		fails += 1
	if veh != "" and not ItemsExt.load_of(veh).is_empty():
		print("[orders] FAIL the pickup still holds ", ItemsExt.load_of(veh))
		fails += 1
	if not ItemsExt.held(Net.my_id()).is_empty():
		print("[orders] FAIL the cabbages are still in the hands")
		fails += 1
	print("[orders] sold for %s (made: %s)" % [Defs.money(Game.wallet - w0), str(OrdersExt.made)])
	# the board: a new morning pins orders for what the ranch has made
	OrdersExt.day = -1
	OrdersExt.host_morning()
	if OrdersExt.rows.is_empty():
		print("[orders] FAIL no orders after the ranch sold eggs and milk")
		fails += 1
	if net.board_pos.is_finite():
		var bp := net.board_pos
		p.global_position = bp + Vector3(0, 0.3, 1.6)
		cam.global_position = bp + Vector3(2.5, 2.0, 5.0)
		cam.look_at(bp + Vector3(0, 1.2, 0), Vector3.UP)
		await _wait(main, 0.6)
		await _snap(main, "03_board_outside")
		net._ui.open_board()
		await _wait(main, 0.4)
		await _snap(main, "04_board_page")
		net._ui._tab = 1
		net._ui._fill()
		await _wait(main, 0.3)
		await _snap(main, "05_prices_page")
		net._ui._tab = 0
		net._ui.close_board()
		# deliver the first small order from the hands (plus two extra, bought at the shop price)
		var first: Dictionary = {}
		for r: Variant in OrdersExt.rows:
			if not bool((r as Dictionary).get("big", false)):
				first = r
				break
		if not first.is_empty():
			var k: String = (first.wants as Dictionary).keys()[0]
			var n := int(first.wants[k])
			ItemsExt.give(Net.my_id(), "c:" + k, n + 2)
			var w1 := Game.wallet
			Game.request("orders_deliver", [int(first.id)])
			await _wait(main, 0.8)
			await _snap(main, "06_order_receipt")
			var want := int(first.pay) + 2 * OrdersData.best_price(k, Game.day)
			if String(OrdersExt.row_of(int(first.id)).get("state", "")) != "done" or Game.wallet - w1 != want:
				print("[orders] FAIL the order was not filled right: state %s, paid %d (want %d)" % [String(OrdersExt.row_of(int(first.id)).get("state", "")), Game.wallet - w1, want])
				fails += 1
			else:
				print("[orders] order %d filled for %s" % [int(first.id), Defs.money(Game.wallet - w1)])
	else:
		print("[orders] FAIL no order board in this world")
		fails += 1
	print("[orders] DONE fails=%d" % fails)
