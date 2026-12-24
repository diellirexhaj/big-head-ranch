extends RefCounted
## (qa) A FRIEND clears wild land over the real network, with real E presses, and claims the parcel.
##   host:    -- --host --port P --new --nosave --name Host --shot qaland_host
##   friend:  -- --join 127.0.0.1:P --nosave --name Pal --shot qaland_friend      (joins first, stays)
##   late:    -- --join 127.0.0.1:P --nosave --name Late --shot ext_land_late     (joins after the claim)
## The host leaves one tree and one rock standing in parcel n2 and waits. The friend fells the tree (E),
## takes the logs (E), digs the stump out (E), breaks the rock (E): the parcel is clear, it becomes ranch
## land on both PCs. Lines start with "[qaland]"; a failed check prints FAIL, the last line is DONE fails=N.

const PARCEL := 1   # n2 "Birch Row", north of the field: touches the ranch, so it can be worked at once

static var fails := 0


static func _ok(cond: bool, what: String) -> void:
	print("[qaland] %s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		fails += 1


static func _left_text() -> String:
	return str(LandExt.left(PARCEL))


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var ctl := (main.world as Node3D).get_node_or_null("LandCtl") as LandCtl
	var host := Settings.cl_shot.begins_with("qaland_host")
	var keep_tree: Dictionary = LandShots._pick_tree(PARCEL)
	var keep_rock: Dictionary = {}
	for it: Dictionary in LandPlan.items(PARCEL):
		if it.kind == "rock" and keep_rock.is_empty():
			keep_rock = it
	if ctl == null or keep_tree.is_empty() or keep_rock.is_empty():
		print("[qaland] FAIL set-up: no land node, tree or rock in parcel %d" % PARCEL)
		tree.quit()
		return
	var tuid := int(keep_tree.uid)
	var ruid := int(keep_rock.uid)
	# wait for the other player
	var t0 := Time.get_ticks_msec()
	while tree.get_nodes_in_group("players").size() < 2 and Time.get_ticks_msec() - t0 < 120000:
		await tree.create_timer(0.5).timeout
	await tree.create_timer(2.0).timeout
	if host:
		LandShots._set_all(PARCEL, [tuid, ruid], LandExt.GONE)
		print("[qaland] host left tree %d and rock %d in %s: %s" % [tuid, ruid, LandPlan.title(PARCEL), _left_text()])
		var wood0 := int(Game.inventory.get("wood", 0))
		var stone0 := int(Game.inventory.get("stone", 0))
		var t1 := Time.get_ticks_msec()
		while not LandExt.claimed()[PARCEL] and Time.get_ticks_msec() - t1 < 150000:
			await tree.create_timer(0.5).timeout
		await tree.create_timer(3.0).timeout
		var c := LandPlan.rect(PARCEL).get_center()
		_ok(LandExt.claimed()[PARCEL], "host: the friend's work claimed the parcel")
		_ok(RanchSpots.is_land(c.x, c.y, 1.0), "host: the middle of the parcel is ranch land now")
		_ok(int(Game.inventory.get("wood", 0)) > wood0 and int(Game.inventory.get("stone", 0)) > stone0, "host: wood %d -> %d and stone %d -> %d in the ranch storage" % [wood0, int(Game.inventory.get("wood", 0)), stone0, int(Game.inventory.get("stone", 0))])
		print("[qaland] HOST fingerprint %s fence runs=%d" % [LandShots.fingerprint(), (ctl._fence.get_meta("segs", []) as Array).size()])
		print("[qaland] DONE host fails=%d" % fails)
		await tree.create_timer(45.0).timeout   # the late friend joins meanwhile
		tree.quit()
		return
	# ---------------------------------------------------------------- the friend
	var t2 := Time.get_ticks_msec()
	while (int(LandExt.left(PARCEL).trees) != 1 or int(LandExt.left(PARCEL).rocks) != 1) and Time.get_ticks_msec() - t2 < 60000:
		await tree.create_timer(0.25).timeout
	_ok(int(LandExt.left(PARCEL).trees) == 1 and int(LandExt.left(PARCEL).rocks) == 1, "friend sees what the host left: %s" % _left_text())
	var fence0 := (ctl._fence.get_meta("segs", []) as Array).size()
	var wood0f := int(Game.inventory.get("wood", 0))
	var stone0f := int(Game.inventory.get("stone", 0))
	# 1) the tree: real E presses until it falls
	var tp: Vector2 = keep_tree.pos
	var lean: Vector2 = keep_tree.lean
	var stand := tp + (Vector2(-lean.y, lean.x) * -1.0 + lean * 0.4).normalized() * (LandFx.trunk_r(keep_tree) + 0.95)
	LandShots._stand(p, stand, tp)
	await tree.create_timer(0.6).timeout
	p._update_interact_target()
	var prompt := String(p.interact_target.call("get_prompt", p)) if p.interact_target != null and p.interact_target.has_method("get_prompt") else ""
	_ok(prompt.begins_with("E: Chop the"), "friend at the tree reads [%s]" % prompt)
	var presses := 0
	while LandExt.phase(tuid) == LandExt.STANDING and presses < 30:
		LandShots._stand(p, stand, tp)
		await tree.create_timer(0.05).timeout
		p.do_interact_bot()
		presses += 1
		await tree.create_timer(LandCtl.SWING_T + 0.3).timeout
	_ok(LandExt.phase(tuid) == LandExt.FALLEN, "friend felled the tree with %d E presses (it needs %d blows)" % [presses, int(keep_tree.hp)])
	await tree.create_timer(LandCtl.FALL_T + 1.5).timeout
	# 2) the logs
	var ls := LandExt.logs_spot(tuid)
	LandShots._stand(p, ls + (stand - tp).normalized() * 1.2, ls)
	await tree.create_timer(0.6).timeout
	p._update_interact_target()
	prompt = String(p.interact_target.call("get_prompt", p)) if p.interact_target != null and p.interact_target.has_method("get_prompt") else ""
	for i in 4:
		if LandExt.phase(tuid) != LandExt.FALLEN:
			break
		p.do_interact_bot()
		await tree.create_timer(0.8).timeout
	_ok(LandExt.phase(tuid) == LandExt.NO_LOGS and int(Game.inventory.get("wood", 0)) == wood0f + int(keep_tree.wood), "friend took the logs: wood %d -> %d [%s]" % [wood0f, int(Game.inventory.get("wood", 0)), prompt])
	# 3) the stump
	LandShots._stand(p, stand, tp)
	await tree.create_timer(0.6).timeout
	p._update_interact_target()
	prompt = String(p.interact_target.call("get_prompt", p)) if p.interact_target != null and p.interact_target.has_method("get_prompt") else ""
	presses = 0
	while LandExt.phase(tuid) != LandExt.GONE and presses < 10:
		LandShots._stand(p, stand, tp)
		await tree.create_timer(0.05).timeout
		p.do_interact_bot()
		presses += 1
		await tree.create_timer(LandCtl.SWING_T + 0.3).timeout
	_ok(LandExt.phase(tuid) == LandExt.GONE, "friend dug the stump out with %d E presses [%s]" % [presses, prompt])
	_ok(not LandExt.claimed()[PARCEL], "not ranch land yet: the rock is still there (%s)" % _left_text())
	# 4) the rock: the last thing in the parcel
	var rp: Vector2 = keep_rock.pos
	var rstand := rp + (Vector2(p.global_position.x, p.global_position.z) - rp).normalized() * 1.9
	LandShots._stand(p, rstand, rp)
	await tree.create_timer(0.6).timeout
	p._update_interact_target()
	prompt = String(p.interact_target.call("get_prompt", p)) if p.interact_target != null and p.interact_target.has_method("get_prompt") else ""
	presses = 0
	while LandExt.phase(ruid) != LandExt.GONE and presses < 30:
		LandShots._stand(p, rstand, rp)
		await tree.create_timer(0.05).timeout
		p.do_interact_bot()
		presses += 1
		await tree.create_timer(LandCtl.SWING_T + 0.3).timeout
	_ok(LandExt.phase(ruid) == LandExt.GONE and int(Game.inventory.get("stone", 0)) > stone0f, "friend broke the rock with %d E presses (it needs %d): stone %d -> %d [%s]" % [presses, int(keep_rock.hp), stone0f, int(Game.inventory.get("stone", 0)), prompt])
	await tree.create_timer(4.0).timeout
	var c2 := LandPlan.rect(PARCEL).get_center()
	_ok(LandExt.claimed()[PARCEL], "friend: the parcel is claimed")
	_ok(RanchSpots.is_land(c2.x, c2.y, 1.0), "friend: the middle of the parcel is ranch land now")
	var fence1 := (ctl._fence.get_meta("segs", []) as Array).size()
	_ok(fence1 != fence0, "friend: the fence was rebuilt round the bigger ranch (runs %d -> %d)" % [fence0, fence1])
	_ok(p.state == "walk", "friend still stands and can walk (state %s)" % p.state)
	print("[qaland] FRIEND fingerprint %s fence runs=%d" % [LandShots.fingerprint(), fence1])
	print("[qaland] DONE friend fails=%d" % fails)
	await tree.create_timer(40.0).timeout
	tree.quit()
