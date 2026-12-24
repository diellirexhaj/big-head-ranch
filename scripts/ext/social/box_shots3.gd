class_name SocialBoxShots3
extends RefCounted
## Social seat: the three-PC check of the boxing ring (late joiner mid-fight, heavy bag, bets of a third
## player) and The Honest Cut's street picture.
##   --shot ext_social_box3_host  host: fight A (red) against friend 1, then watches fight B and bets on it
##   --shot ext_social_box3_f1    friend 1: blue in fight A, red in fight B
##   --shot ext_social_box3_f2    friend 2: joins while fight A is on (late joiner), plays the heavy bag,
##                                then blue in fight B
##   --shot ext_social_cut        The Honest Cut from the street (new map, full world)
## Rounds are 20 s and the bag 15 s in this check. Each prints "[box3] DONE fails=N".

const OUT := "res://shots/full/social_%s.png"
const ROUND := 40.0
const BAG := 15.0


static func _st() -> String:
	return String(SocialBox.m.get("st", "idle"))


static func _wait(main: Node, secs: float) -> void:
	await main.get_tree().create_timer(secs).timeout


## Wait until cond() is true (checked 4 times a second) or the time is up. true = it happened.
static func _until(main: Node, cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > int(secs * 1000.0):
			return false
		await _wait(main, 0.25)
	return true


static func _corner(b: SocialBox, side: int) -> Vector3:
	var d := SocialBoxBuild.DECK_HALF + 1.0
	var h := Vector3(-d, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z + d) if side == 0 else Vector3(d, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z - d)
	return b.hall_pt(h)


static func run(mode: String, main: Node, player: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var p := player as Player
	if mode.begins_with("social_cut"):
		await _cut(main, p)
		return
	while SocialBox.inst == null:
		await main.get_tree().process_frame
	SocialBox.round_sec = ROUND
	SocialBag.secs = BAG
	if mode.begins_with("social_box3_host"):
		await _host(main, p)
	elif mode.begins_with("social_box3_f1"):
		await _f1(main, p)
	elif mode.begins_with("social_box3_f2"):
		await _f2(main, p)


# ------------------------------------------------------------------ host

static func _host(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var fails := 0
	# on the new map's full world: first The Honest Cut from the street (while the friends load)
	if MapPlan.on() and not Settings.cl_yard:
		fails += await _cut_pics(main, p)
	SocialBox.auto = true
	p.global_position = _corner(b, 0)
	# fight A: the host in the red corner as soon as friend 1 is in the game
	await _until(main, func() -> bool: return Net.players.size() >= 2, 600.0)
	# fight A starts only when friend 2 has its slot and is about to load (tools/social_three.sh leaves a mark),
	# so that he arrives in the middle of it
	await _until(main, func() -> bool: return FileAccess.file_exists("res://logs/box3_f2_go"), 1500.0)
	await _wait(main, 2.0)
	Game.request("social_box", ["join", 0])
	if not await _until(main, func() -> bool: return _st() == "bets", 120.0):
		print("[box3] FAIL fight A never started (%s)" % _st())
		print("[box3] DONE fails=1")
		return
	print("[box3] fight A: host vs %s" % String(SocialBox.m.nb))
	await _until(main, func() -> bool: return _st() == "fight", 30.0)
	await _wait(main, 4.0)
	await SocialBoxShots.side_snap(main, "box3_01_fightA")
	# the late joiner arrives during fight A
	if await _until(main, func() -> bool: return Net.players.size() >= 3, 150.0):
		print("[box3] friend 2 joined during '%s' round %d" % [_st(), int(SocialBox.m.get("rnd", 1))])
		if not (_st() in ["fight", "down", "break", "bell"]):
			print("[box3] FAIL friend 2 did not arrive during the fight")
			fails += 1
	else:
		print("[box3] FAIL friend 2 never joined")
		fails += 1
	await _until(main, func() -> bool: return _st() == "over", 200.0)
	await _wait(main, 2.2)
	await SocialBoxShots.winner_snap(main, "box3_02_winnerA")
	await _until(main, func() -> bool: return _st() == "idle", 30.0)
	# the heavy bag's board: friend 2 played a minute (15 s here) during fight A
	if await _until(main, func() -> bool: return not SocialBag.board.is_empty(), 90.0):
		print("[box3] bag board: ", SocialBag.board)
		var bag := SocialBag.inst
		SocialBoxShots._cam(main, bag.global_transform * Vector3(-0.6, 2.0, 4.4), bag.global_transform * Vector3(-0.9, 1.6, 0.0), 55.0)
		await SocialBoxShots._snap(main, "box3_03_bag_board")
	else:
		print("[box3] FAIL no heavy-bag score reached the host")
		fails += 1
	# fight B: friend 1 (red) against friend 2 (blue); the host bets $30 on red at the slates
	p.global_position = b.hall_pt(Vector3(-1.4, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z + SocialBoxBuild.DECK_HALF + 2.3))
	if not await _until(main, func() -> bool: return _st() == "bets", 120.0):
		print("[box3] FAIL fight B never started (%s)" % _st())
		fails += 1
		print("[box3] DONE fails=%d" % fails)
		return
	var w0 := Game.wallet
	for i in 3:
		Game.request("social_box", ["bet", 0])
		await _wait(main, 0.3)
	var mine: Array = (SocialBox.m.get("bets", {}) as Dictionary).get(str(Net.my_id()), [])
	if mine.size() != 2 or int(mine[1]) != 3 * SocialBoxRules.BET_STEP or w0 - Game.wallet != 3 * SocialBoxRules.BET_STEP:
		print("[box3] FAIL the bets did not go in: %s, wallet -%d" % [str(mine), w0 - Game.wallet])
		fails += 1
	else:
		print("[box3] host bet $30 on %s (red); pot %s" % [String(SocialBox.m.na), Defs.money(int(SocialBox.m.pot))])
	SocialBoxShots._cam(main, b.hall_pt(Vector3(-4.8, SocialBoxBuild.FLOOR + 2.2, SocialBoxBuild.RING_Z + SocialBoxBuild.DECK_HALF + 5.0)), b.hall_pt(Vector3(0.0, SocialBoxBuild.FLOOR + 1.1, SocialBoxBuild.RING_Z + SocialBoxBuild.DECK_HALF + 1.0)), 55.0)
	await SocialBoxShots._snap(main, "box3_04_bets_hud")
	await _until(main, func() -> bool: return _st() == "fight", 30.0)
	await _wait(main, 5.0)
	await SocialBoxShots.side_snap(main, "box3_05_fightB_watching")
	await _until(main, func() -> bool: return _st() == "over", 200.0)
	var win := int(SocialBox.m.get("win", 0))
	var red := int(SocialBox.m.get("a", 0))
	var want := w0 - 3 * SocialBoxRules.BET_STEP + SocialBoxRules.payout(3 * SocialBoxRules.BET_STEP, 0, 0 if win == red else (1 if win > 0 else -1))
	await _wait(main, 0.5)
	if Game.wallet != want:
		print("[box3] FAIL the bet paid wrong: wallet %d, want %d (winner %d, red %d)" % [Game.wallet, want, win, red])
		fails += 1
	else:
		print("[box3] fight B won by %s; the host's bet came out at %s" % [Net.player_name(win) if win > 0 else "nobody (draw)", Defs.money(Game.wallet - w0)])
	await _wait(main, 1.8)
	await SocialBoxShots.winner_snap(main, "box3_06_winnerB_belt")
	await _until(main, func() -> bool: return _st() == "idle", 30.0)
	await _wait(main, 6.0)   # the friends finish their checks
	print("[box3] DONE fails=%d" % fails)


# ------------------------------------------------------------------ friend 1

static func _f1(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var fails := 0
	SocialBox.auto = true
	await _until(main, func() -> bool: return _st() == "wait", 300.0)
	p.global_position = _corner(b, 1)
	await _wait(main, 1.0)
	Game.request("social_box", ["join", 1])
	await _until(main, func() -> bool: return _st() == "over", 300.0)
	await _until(main, func() -> bool: return _st() == "idle", 30.0)
	await _wait(main, 1.0)
	# fight B: red corner
	p.global_position = _corner(b, 0)
	await _wait(main, 1.0)
	Game.request("social_box", ["join", 0])
	if not await _until(main, func() -> bool: return SocialBox.is_boxer(Net.my_id()), 10.0):
		print("[box3] FAIL friend 1 could not glove up for fight B (%s)" % _st())
		fails += 1
	await _until(main, func() -> bool: return _st() == "over", 300.0)
	if SocialBag.board.is_empty():
		print("[box3] FAIL friend 1 never saw the bag board")
		fails += 1
	await _until(main, func() -> bool: return _st() == "idle", 30.0)
	print("[box3] friend 1: champion '%s', bag board %s" % [SocialBox.champ, str(SocialBag.board)])
	print("[box3] DONE fails=%d" % fails)


# ------------------------------------------------------------------ friend 2: the late joiner

static func _f2(main: Node, p: Player) -> void:
	var b := SocialBox.inst
	var fails := 0
	SocialBox.auto = true
	await _wait(main, 2.0)
	var st := _st()
	print("[box3] late joiner sees '%s' round %d, %s vs %s, stars %d-%d" % [st, int(SocialBox.m.get("rnd", 1)), String(SocialBox.m.get("na", "")), String(SocialBox.m.get("nb", "")), int(SocialBox.m.get("ka", 0)), int(SocialBox.m.get("kb", 0))])
	if not (st in ["fight", "down", "break", "bell", "bets"]):
		print("[box3] FAIL the late joiner did not get the fight")
		fails += 1
	# walk into the gym: both boxers wear gloves and the guard on this PC too
	p.global_position = b.hall_pt(Vector3(-8.0, SocialBoxBuild.FLOOR + 0.2, SocialBoxBuild.RING_Z + 1.0))
	await _wait(main, 1.5)
	var dressed := 0
	for peer: Variant in b._poses:
		var o := Game._player_node(int(peer)) as Player
		if o and o.rig and o.rig.human and o.rig.human.hold_pose == b._poses[peer] and (b._gloves.get(peer, []) as Array).size() == 2:
			dressed += 1
	if dressed != 2:
		print("[box3] FAIL the late joiner sees %d boxers in gloves (want 2)" % dressed)
		fails += 1
	else:
		print("[box3] late joiner sees both boxers gloved up, clock %.0f s" % b.clock())
	if not b._hud.visible:
		print("[box3] FAIL the late joiner has no fight card on screen")
		fails += 1
	# the heavy bag while the fight goes on
	var bag := SocialBag.inst
	bag.start(p)
	var hits := 0
	while SocialBag.running:
		bag._cd = 0.0
		bag._hit(p, "hook" if hits % 3 == 2 else "jab")
		hits += 1
		await _wait(main, 0.42)
	var mine := false
	var on_board := func() -> bool:
		for r: Variant in SocialBag.board:
			if String((r as Array)[0]) == Net.player_name(Net.my_id()):
				return true
		return false
	await _until(main, on_board, 10.0)
	for r: Variant in SocialBag.board:
		if String((r as Array)[0]) == Net.player_name(Net.my_id()):
			mine = true
	if not mine:
		print("[box3] FAIL the bag score is not on the board: %s" % str(SocialBag.board))
		fails += 1
	else:
		print("[box3] bag: %d punches, board %s" % [hits, str(SocialBag.board)])
	# fight B: blue corner, once friend 1 waits in red
	await _until(main, func() -> bool: return _st() == "wait" and int(SocialBox.m.get("a", 0)) != 0, 300.0)
	p.global_position = _corner(b, 1)
	await _wait(main, 1.0)
	Game.request("social_box", ["join", 1])
	if not await _until(main, func() -> bool: return SocialBox.is_boxer(Net.my_id()), 10.0):
		print("[box3] FAIL friend 2 could not glove up for fight B (%s)" % _st())
		fails += 1
	await _until(main, func() -> bool: return _st() == "over", 300.0)
	await _until(main, func() -> bool: return _st() == "idle", 30.0)
	print("[box3] friend 2: champion '%s'" % SocialBox.champ)
	print("[box3] DONE fails=%d" % fails)


# ------------------------------------------------------------------ The Honest Cut from the street

static func _cut(main: Node, p: Player) -> void:
	var fails := await _cut_pics(main, p)
	print("[box3] DONE fails=%d" % fails)


static func _cut_pics(main: Node, p: Player) -> int:
	if not MapPlan.on() or MapPlan.place("butcher").is_empty():
		print("[box3] FAIL no butcher pad (run with --newmap, full world)")
		return 1
	var a := MapPlan.anchor("butcher")
	p.global_position = a * Vector3(8.5, 0.4, 9.0)
	await _wait(main, 3.0)
	SocialBoxShots._cam(main, a * Vector3(0.0, 2.2, 21.0), a * Vector3(0.0, 2.6, 5.0), 62.0)
	await SocialBoxShots._snap(main, "cut_01_street")
	SocialBoxShots._cam(main, a * Vector3(-9.0, 2.0, 17.0), a * Vector3(2.5, 2.2, 6.0), 58.0)
	await SocialBoxShots._snap(main, "cut_02_street_angle")
	SocialBoxShots._cam(main, a * Vector3(3.0, 1.7, 13.5), a * Vector3(5.5, 1.3, 6.5), 60.0)
	await SocialBoxShots._snap(main, "cut_03_door_side")
	return 0
