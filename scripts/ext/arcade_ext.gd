class_name ArcadeExt
extends RefCounted
## Feature seat "arcade": arcade hall with playable retro games, casino (pretend money), movie theater.
## This file belongs to the arcade seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

## One coin, in cents.
const COIN := 25
const COIN_TEXT := "$0.25"
## Middle of the arcade hall (zone: x 302..358, z 156..212, east side of East Avenue).
const HALL_POS := Vector3(315, 0, 175)
## Every machine: id -> title and the highest score the rules can give (the host refuses more).
const GAMES := {
	"parade": {"title": "Present Parade", "max": 30000},
	"chimney": {"title": "Chimney Chuck", "max": 50000},
}
const NAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"
const TABLE_ROWS := 5

## Shared high scores: game id -> rows [name, score], best first.
static var scores: Dictionary = {}
## Host only: coins a player paid and has not played off yet (a score needs a paid coin).
static var _credits: Dictionary = {}


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	if MapPlan.rehoused("arcade"):   # --- rh1 seat --- the plan's pad is level
		return []
	return [Rect2(301, 155, 58, 58)]


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var c := MapPlan.from_today("arcade", HALL_POS)   # --- rh1 seat --- on its pad on the new map
	return [["Pixel Sleigh Arcade", Vector2(c.x, c.z), "fun"]]


## Metres added to the ground height at (x, z). Nothing: the block stands on flat ground.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	ArcadeHall.make(root)


## "bob" -> "BOB", "x" -> "X--": the three letters shown in the high-score table.
static func initials(player_name: String) -> String:
	var out := ""
	for ch in player_name.to_upper():
		if ch != "-" and NAME_CHARS.contains(ch):
			out += ch
			if out.length() == 3:
				break
	if out == "":
		return "ELF"
	return out.rpad(3, "-")


## "" unless s is exactly three allowed characters.
static func clean_name(s: String) -> String:
	if s.length() != 3:
		return ""
	for ch in s:
		if not NAME_CHARS.contains(ch):
			return ""
	return s


## Put a score in the table. Returns the place (0 = new best) or -1 when it did not make the table.
static func add_score(id: String, nm: String, sc: int) -> int:
	if not GAMES.has(id):
		return -1
	var rows: Array = scores.get(id, [])
	var at := rows.size()
	for i in rows.size():
		if sc > int(rows[i][1]):
			at = i
			break
	if at >= TABLE_ROWS:
		return -1
	rows.insert(at, [nm, sc])
	if rows.size() > TABLE_ROWS:
		rows.resize(TABLE_ROWS)
	scores[id] = rows
	return at


static func _at_hall(peer: int) -> bool:
	var p := Game._player_node(peer)
	return p != null and MapPlan.to_today("arcade", p.global_position).distance_to(HALL_POS) < 30.0   # --- rh1 seat ---


## Host only. A player asked for something: Game.request("arcade_<verb>", [args]) arrives here.
static func handle(peer: int, action: String, args: Array) -> bool:
	if action == "arcade_coin":
		# [game id]: pay one coin from the wallet
		var id := Game._str_arg(args, 0)
		if not GAMES.has(id) or not _at_hall(peer):
			return true
		if Game.wallet < COIN:
			Game._toast_to(peer, "A coin costs %s - there is not enough money in the wallet." % COIN_TEXT)
			return true
		Game.wallet -= COIN
		Game._mark("econ")
		_credits[peer] = mini(int(_credits.get(peer, 0)) + 1, 3)
		return true
	if action == "arcade_score":
		# [game id, score, three letters]: only after a paid coin, only inside the range of the rules
		var gid := Game._str_arg(args, 0)
		if not GAMES.has(gid):
			return true
		var sc := Game._int_arg(args, 1, 1, int(GAMES[gid].max))
		var nm := clean_name(Game._str_arg(args, 2))
		if sc < 1 or nm == "" or int(_credits.get(peer, 0)) < 1 or not _at_hall(peer):
			return true
		_credits[peer] = int(_credits[peer]) - 1
		var place := add_score(gid, nm, sc)
		if place >= 0:
			if place == 0:
				Game._announce("%s set a new high score on %s: %d!" % [nm, GAMES[gid].title, sc])
			Game.ext_sync("arcade")
		return true
	return false


## Score rules of Chimney Chuck (the second game).
static func _chimney_rules() -> Array:
	var fails: Array = []
	if ArcadeChimney.points(0, false) != 10 or ArcadeChimney.points(3, false) != 25 or ArcadeChimney.points(99, false) != 60:
		fails.append("chimney: streak points are wrong (10, +5 per present in the streak, at most +50)")
	if ArcadeChimney.points(0, true) != 50 or ArcadeChimney.points(-4, false) != 10:
		fails.append("chimney: golden house bonus or a bad streak is wrong")
	if ArcadeChimney.speed_for(0) != 22.0 or ArcadeChimney.speed_for(5000) != 58.0:
		fails.append("chimney: the town speeds up wrong")
	var g := ArcadeChimney.new()
	var ended := [-1]
	g.finished.connect(func(s: int) -> void: ended[0] = s)
	g.start()
	g.deliver(g.houses[0])
	g.deliver(g.houses[1])
	if g.score != 25 or g.streak != 2:
		fails.append("chimney: two presents in a row should give 10 + 15 = 25 (got %d)" % g.score)
	g.deliver(g.houses[1])
	g.splat(Vector2(10, 100))
	if g.streak != 0:
		fails.append("chimney: a present in the snow must end the streak")
	# a house leaves the screen without its present: one heart gone
	var hx: Dictionary = g.houses[2]
	hx.x = -200.0
	g.houses.push_front(g.houses.pop_at(2))
	g.step()
	if g.hearts != ArcadeChimney.HEARTS - 1 or g.mode != ArcadeGame.PLAY:
		fails.append("chimney: a missed house should cost exactly one heart")
	# a present dropped right above a waiting chimney goes down it
	var h2: Dictionary = g.houses[0]
	h2.done = false
	h2.gold = false
	var before := g.score
	var top := ArcadeChimney.GROUND - float(h2.h) - ArcadeChimney.CHIM_H
	g.drops.clear()
	g.drops.append(Vector2(float(h2.x) + float(h2.cx) + 3.0 - g.speed * ArcadeGame.DT, top - 5.5))
	g.step()
	if not bool(h2.done) or g.score <= before:
		fails.append("chimney: a present that lands on the chimney top was not delivered")
	g.lose_heart()
	g.lose_heart()
	if g.mode != ArcadeGame.OVER or ended[0] != g.score:
		fails.append("chimney: losing the last heart must end the run and report the score")
	g.free()
	return fails


## Host state as plain JSON-safe values. Saved with the game and sent to friends who join late.
static func state() -> Dictionary:
	return {"scores": scores.duplicate(true)}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Nothing is trusted: every row is checked again (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	scores = {}
	_credits = {}
	var src: Variant = d.get("scores")
	if not (src is Dictionary):
		return
	for id: String in GAMES:
		var rows: Variant = (src as Dictionary).get(id)
		if not (rows is Array):
			continue
		for row: Variant in (rows as Array):
			if not (row is Array) or (row as Array).size() != 2:
				continue
			var nm: Variant = row[0]
			var sc: Variant = row[1]
			if not (nm is String) or not (sc is float or sc is int):
				continue
			var n := int(sc)
			if clean_name(nm) == "" or n < 1 or n > int(GAMES[id].max):
				continue
			add_score(id, nm, n)


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = []
	var keep := scores.duplicate(true)
	# names
	if initials("bob the builder") != "BOB" or initials("x") != "X--" or initials("") != "ELF" or initials("!a1") != "A1-":
		fails.append("initials() gives wrong letters")
	if clean_name("AB") != "" or clean_name("abc") != "" or clean_name("A1-") != "A1-" or clean_name("AB<") != "":
		fails.append("clean_name() lets bad names through")
	# table: sorted, capped, junk refused
	scores = {}
	for v: int in [50, 300, 120, 10, 900, 70, 20]:
		add_score("parade", "AAA", v)
	var rows: Array = scores.get("parade", [])
	if rows.size() != TABLE_ROWS or int(rows[0][1]) != 900 or int(rows[4][1]) != 50:
		fails.append("high-score table is not sorted or not capped at %d" % TABLE_ROWS)
	if add_score("parade", "AAA", 5) != -1 or add_score("nope", "AAA", 5) != -1:
		fails.append("a score that should not be listed was listed")
	var round_trip := state()
	apply_state(round_trip)
	if state().hash() != round_trip.hash():
		fails.append("high scores change when saved and loaded")
	apply_state({"scores": {"parade": [["AAA", 9.0], ["bad", 5], ["AAA", 99999999], "x", ["AAA"], [7, 7]], "nope": [["AAA", 5]]}})
	if (scores.get("parade", []) as Array).size() != 1 or scores.has("nope"):
		fails.append("apply_state() accepts junk rows")
	apply_state({})
	if not scores.is_empty():
		fails.append("a new game does not start with an empty table")
	# both games keep their own table, and both survive a save / a late joiner
	scores = {}
	add_score("parade", "AAA", 100)
	add_score("chimney", "BBB", 200)
	apply_state(state())
	if (scores.get("chimney", []) as Array).size() != 1 or (scores.get("parade", []) as Array).size() != 1:
		fails.append("the two games do not keep separate high-score tables")
	scores = {}
	fails.append_array(_chimney_rules())
	# every machine: the built-in demo player must be able to score, the run must end, the score stays in range
	var made: Array = [ArcadeParade.new(), ArcadeChimney.new()]
	for g: ArcadeGame in made:
		if not GAMES.has(g.game_id) or int(GAMES[g.game_id].max) != g.max_score:
			fails.append("%s: missing from GAMES or max score differs" % g.game_id)
		var ended := [false]
		g.finished.connect(func(_s: int) -> void: ended[0] = true)
		g.start()
		for i in 60 * 600:
			g.pilot()
			g.step()
			if g.mode != ArcadeGame.PLAY:
				break
		if g.score < 30:
			fails.append("%s: the demo player scored only %d" % [g.game_id, g.score])
		if g.score > g.max_score:
			fails.append("%s: score %d is above the maximum" % [g.game_id, g.score])
		if g.mode == ArcadeGame.OVER and not ended[0]:
			fails.append("%s: game over without the finished signal" % g.game_id)
		print("[arcade] selftest %s: demo player scored %d" % [g.game_id, g.score])
		g.free()
	scores = keep
	return fails


static func _snow_on(main: Node) -> bool:
	for n in main.world.get_children():
		if n is Snowfall:
			return (n as Node3D).visible
	return false


## Screenshot helper: `--shot ext_arcade` (front by day), ext_arcade_night, ext_arcade_in (inside),
## ext_arcade_play (a game on the big screen), ext_arcade_top (zone from above), ext_arcade_test (rule checks).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	if mode == "arcade_test":
		var fails := selftest()
		if fails.is_empty():
			print("[arcade] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[arcade] SELFTEST FAIL: ", f)
		tree.quit()
		return
	Game.minutes = (21.5 if mode == "arcade_night" else 12.0) * 60.0
	var cam := Camera3D.new()
	cam.fov = 60
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	player.global_position = _w(Vector3(ArcadeHall.X0 - 6.0, 0.3, HALL_POS.z + 1.5))
	if mode == "arcade_play2":
		# Chimney Chuck: the corner of the hall, then a coin and a demo run on the big screen
		var hall2 := main.world.get_node_or_null("ArcadeHall") as ArcadeHall
		var cab: ArcadeCabinet = null
		if hall2:
			for c in hall2.cabinets:
				if c.game.game_id == "chimney":
					cab = c
					break
		if cab == null:
			print("[arcade] no Chimney Chuck machine found")
			tree.quit()
			return
		var f := cab.basis.z
		player.global_position = cab.global_position + Vector3(f.x, 0, f.z) * 1.0 + Vector3(0, 0.3, 0)
		cam.global_position = _w(Vector3(312.0, 1.9, 177.6))
		cam.look_at(_w(Vector3(317.5, 1.5, ArcadeHall.Z1 - 0.5)))
		await tree.create_timer(3.0).timeout
		main._save_shot("corner")
		var o2 := ArcadePlay.open(cab)
		var g2 := cab.game
		await tree.create_timer(0.8).timeout
		o2.coin()
		for i in 3000:
			await tree.process_frame
			if g2.mode != ArcadeGame.PLAY:
				break
			g2.pilot()
			if i == 420:
				main._save_shot("game2")
		await tree.create_timer(1.4).timeout
		main._save_shot("game2_end")
		o2._shut(true)
		await tree.create_timer(1.5).timeout
		print("[arcade] game2 shot: score %d, wallet %d, scores %s" % [g2.score, Game.wallet, str(scores)])
		tree.quit()
		return
	if mode == "arcade_top":
		cam.global_position = _w(Vector3(330, 95, 184))
		cam.look_at(_w(Vector3(330, 0, 183.9)), MapPlan.dir_from_today("arcade", Vector3(-1, 0, 0)))
		await tree.create_timer(2.5).timeout
		main._save_shot("top")
	elif mode == "arcade_in" or mode == "arcade_play":
		player.global_position = _w(Vector3(ArcadeHall.X1 - 2.2, 0.3, HALL_POS.z - 2.6))
		cam.global_position = _w(Vector3(ArcadeHall.X0 + 1.0, 2.1, ArcadeHall.Z1 - 3.6))
		cam.look_at(_w(Vector3(ArcadeHall.X1 - 1.0, 1.1, ArcadeHall.Z0 + 3.2)))
		await tree.create_timer(3.0).timeout
		print("[arcade] snow visible inside: ", _snow_on(main))
		main._save_shot("inside")
		cam.global_position = _w(Vector3(ArcadeHall.X1 - 1.4, 2.2, ArcadeHall.Z1 - 1.2))
		cam.look_at(_w(Vector3(ArcadeHall.X0 + 2.5, 1.0, ArcadeHall.Z0 + 1.8)))
		await tree.create_timer(1.0).timeout
		main._save_shot("inside2")
		cam.global_position = _w(Vector3(ArcadeHall.X0 + 0.4, 1.9, HALL_POS.z))
		cam.look_at(_w(Vector3(ArcadeHall.X1, 2.2, HALL_POS.z)))
		await tree.create_timer(1.0).timeout
		main._save_shot("fromdoor")
		cam.global_position = _w(Vector3(ArcadeHall.X1 - 2.6, 1.55, HALL_POS.z - 1.9))
		cam.look_at(_w(Vector3(ArcadeHall.X1 - 0.6, 1.35, HALL_POS.z - 2.6)))
		await tree.create_timer(1.0).timeout
		main._save_shot("cabinet")
		var hall := main.world.get_node_or_null("ArcadeHall") as ArcadeHall
		if mode == "arcade_play" and hall and not hall.cabinets.is_empty():
			var o := ArcadePlay.open(hall.cabinets[0])
			var g := hall.cabinets[0].game
			await tree.create_timer(0.8).timeout
			main._save_shot("coin")
			o.coin()
			# the demo player steers for the picture
			for i in 1500:
				await tree.process_frame
				if g.mode != ArcadeGame.PLAY:
					break
				g.pilot()
				if i == 45:
					main._save_shot("play")
			await tree.create_timer(1.6).timeout
			main._save_shot("play_end")
			o._shut(true)
			await tree.create_timer(0.6).timeout
			print("[arcade] play shot: wallet %d, scores %s" % [Game.wallet, str(scores)])
	else:
		cam.global_position = _w(Vector3(ArcadeHall.X0 - 17.0, 2.6, HALL_POS.z + 9.0))
		cam.look_at(_w(Vector3(ArcadeHall.X0, 3.4, HALL_POS.z)))
		await tree.create_timer(3.0).timeout
		main._save_shot("front")
		cam.global_position = _w(Vector3(ArcadeHall.X0 - 9.0, 1.7, HALL_POS.z - 1.0))
		cam.look_at(_w(Vector3(ArcadeHall.X1, 1.8, HALL_POS.z + 0.5)))
		await tree.create_timer(1.0).timeout
		main._save_shot("door")
	tree.quit()


## --- rh1 seat --- a point of the picture tour written in today's numbers, in the world (on its pad on the new map).
static func _w(v: Vector3) -> Vector3:
	return MapPlan.from_today("arcade", v)
