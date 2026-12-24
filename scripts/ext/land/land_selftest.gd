class_name LandSelftest
extends RefCounted
## Land seat: rule checks for the unit tests (a list of failure texts, empty = all good). Puts everything back.


static func run() -> Array:
	var fails: Array = []
	var keep_phases: Array = LandExt.phases.duplicate()
	var keep_hits: Dictionary = LandExt.hits.duplicate()
	var keep_seq: int = LandExt.seq
	var keep_falls: Dictionary = LandExt.falls.duplicate()
	var keep_inv: Dictionary = Game.inventory.duplicate(true)
	var keep_xp: int = Game.xp
	var keep_dirty: Dictionary = Game._dirty.duplicate(true)
	LandExt._quiet = true
	LandExt.reset()
	# --- the plan: the same on every PC, sensible sizes, nothing on the ranch, the road or the neighbours
	var n_trees := 0
	for i in LandPlan.count():
		var rc := LandPlan.rect(i)
		if rc.intersects(RanchSpots.AREA):
			fails.append("parcel %s overlaps the ranch" % LandPlan.pid(i))
		for j in range(i + 1, LandPlan.count()):
			if rc.intersects(LandPlan.rect(j)):
				fails.append("parcels %s and %s overlap" % [LandPlan.pid(i), LandPlan.pid(j)])
		if rc.end.x > RanchSpots.AREA.end.x + 0.01 or absf(rc.position.y) > 76.0 or absf(rc.end.y) > 76.0:
			fails.append("parcel %s reaches the road or the neighbours' fields" % LandPlan.pid(i))
		var its := LandPlan.items(i)
		var trees := 0
		var rocks := 0
		for it: Dictionary in its:
			if not rc.has_point(it.pos as Vector2):
				fails.append("item %d stands outside its parcel" % int(it.uid))
			if it.kind == "tree":
				trees += 1
				if int(it.hp) < 3 or int(it.hp) > 7 or int(it.wood) < 2:
					fails.append("tree %d has odd blows/wood" % int(it.uid))
			else:
				rocks += 1
			if LandPlan._trail_dist(it.pos as Vector2) < LandPlan.TRAIL_CLEAR - 0.01:
				fails.append("item %d blocks the woodland trail" % int(it.uid))
		n_trees += trees
		if trees < 8 or rocks < 2 or its.size() > LandPlan.MAX_ITEMS:
			fails.append("parcel %s: %d trees, %d rocks" % [LandPlan.pid(i), trees, rocks])
	if n_trees < 150:
		fails.append("too little wild forest: %d trees" % n_trees)
	if LandPlan.wall_trees().size() < 40:
		fails.append("the forest wall beyond the parcels is thin: %d trees" % LandPlan.wall_trees().size())
	# --- land: nothing claimed = the old ranch exactly
	for q: Vector2 in [Vector2(-200, 0), Vector2(-267.5, 57.5), Vector2(-168.5, -57.5)]:
		if not RanchSpots.is_land(q.x, q.y):
			fails.append("old ranch land %s is not land" % str(q))
	for q: Vector2 in [Vector2(-200, -65), Vector2(-280, 0), Vector2(-160, 0)]:
		if RanchSpots.is_land(q.x, q.y):
			fails.append("wild land %s counts as ranch land" % str(q))
	if RanchSpots.is_land(-268.5 + 1.0, 0.0, 2.0) or not RanchSpots.is_land(-266.0, 0.0, 1.5):
		fails.append("the margin of is_land is wrong")
	# --- every parcel touches the ranch and can be worked; nothing stands on another seat's place
	for i in LandPlan.count():
		if not LandExt.workable(i):
			fails.append("parcel %s cannot be worked" % LandPlan.pid(i))
		for it: Dictionary in LandPlan.items(i):
			if LandPlan.kept_out(it.pos as Vector2, 0.5):
				fails.append("item %d stands on the outfitters / range / bear place" % int(it.uid))
				break
	for t: Array in LandPlan.wall_trees():
		if LandPlan.kept_out(t[0] as Vector2, 0.5) or Rect2(-291, 83, 32, 42).has_point(t[0] as Vector2):
			fails.append("a wall tree stands on the outfitters / range at %s" % str(t[0]))
			break
	# --- a felled tree never falls across the fence into the ranch
	for it: Dictionary in LandPlan.items(1) + LandPlan.items(6):
		if it.kind != "tree":
			continue
		var d := Vector2.from_angle(float(LandExt.choose_fall(int(it.uid))) / float(LandExt.FALL_DIRS) * TAU)
		var tip := (it.pos as Vector2) + d * LandFx.tree_height(it) * 0.9
		if RanchSpots.AREA.has_point(tip):
			fails.append("tree %d would fall into the ranch" % int(it.uid))
			break
	# --- blows: reach, swing rate, order, bad requests
	var pi := 1
	var its := LandPlan.items(pi)
	var tree_it: Dictionary = {}
	for it: Dictionary in its:
		if it.kind == "tree":
			tree_it = it
			break
	var uid := int(tree_it.uid)
	var peer := 77
	var tp: Vector2 = tree_it.pos
	LandExt._test_pos = {peer: tp + Vector2(1.2, 0)}
	var t := 100000
	LandExt._test_now = t
	for bad: Array in [[], ["x"], [1.5], [-3], [null], [99999], [true]]:
		LandExt.handle(peer, "land_hit", bad)
		LandExt.handle(peer, "land_take", bad)
	if not LandExt.hits.is_empty() or LandExt.phase(uid) != LandExt.STANDING:
		fails.append("a bad request changed something")
	if not LandExt.handle(peer, "land_nonsense", [1]):
		fails.append("an unknown land_ word is not swallowed")
	LandExt.handle(peer, "land_hit", [uid])
	LandExt.handle(peer, "land_hit", [uid])   # too soon after the first
	if int(LandExt.hits.get(uid, 0)) != 1:
		fails.append("the swing rate is not checked (hits %d)" % int(LandExt.hits.get(uid, 0)))
	LandExt._test_pos = {peer: tp + Vector2(9.0, 0)}
	t += 700
	LandExt._test_now = t
	LandExt.handle(peer, "land_hit", [uid])
	if int(LandExt.hits.get(uid, 0)) != 1:
		fails.append("a blow from 9 m away counted")
	# a friend's blows add up with ours
	var friend := 78
	LandExt._test_pos = {peer: tp + Vector2(1.2, 0), friend: tp + Vector2(-1.2, 0)}
	var wood0 := int(Game.inventory.get("wood", 0))
	var guard := 0
	while LandExt.phase(uid) == LandExt.STANDING and guard < 20:
		guard += 1
		t += 300
		LandExt._test_now = t
		LandExt.handle(peer if guard % 2 == 0 else friend, "land_hit", [uid])
	if guard > int(tree_it.hp) + 1 or LandExt.phase(uid) != LandExt.FALLEN:
		fails.append("two friends did not fell the tree together in %d blows (took %d)" % [int(tree_it.hp), guard])
	if LandExt.hits.has(uid):
		fails.append("the blows of a felled tree are kept")
	# logs: from where they lie, once
	LandExt._test_pos = {peer: LandExt.logs_spot(uid)}
	LandExt.handle(peer, "land_take", [uid])
	LandExt.handle(peer, "land_take", [uid])
	if int(Game.inventory.get("wood", 0)) != wood0 + int(tree_it.wood):
		fails.append("logs gave %d wood, want %d once" % [int(Game.inventory.get("wood", 0)) - wood0, int(tree_it.wood)])
	# stump: STUMP_HP blows
	LandExt._test_pos = {peer: tp + Vector2(1.2, 0)}
	for k in LandExt.STUMP_HP:
		t += 700
		LandExt._test_now = t
		LandExt.handle(peer, "land_hit", [uid])
	if LandExt.phase(uid) != LandExt.GONE:
		fails.append("the stump is not gone after %d blows (%s)" % [LandExt.STUMP_HP, LandExt.phase(uid)])
	# --- clear the whole parcel: it is claimed, is_land grows, the outline grows
	var out0 := LandPlan.outline(LandExt.claimed()).size()
	for it: Dictionary in its:
		var u := int(it.uid)
		guard = 0
		while LandExt.blow_kind(u) != "" and guard < 20:
			guard += 1
			LandExt._test_pos = {peer: it.pos}
			t += 700
			LandExt._test_now = t
			LandExt.handle(peer, "land_hit", [u])
		var ph := LandExt.phase(u)
		if it.kind == "tree" and (ph == LandExt.FALLEN or ph == LandExt.NO_STUMP):
			LandExt._test_pos = {peer: LandExt.logs_spot(u)}
			LandExt.handle(peer, "land_take", [u])
	if not LandExt.cleared(pi) or not bool(LandExt.claimed()[pi]):
		fails.append("a cleared parcel is not claimed")
	var c := LandPlan.rect(pi).get_center()
	if not RanchSpots.is_land(c.x, c.y, 2.0):
		fails.append("claimed land is not ranch land")
	if RanchSpots.is_land(c.x, LandPlan.rect(pi).position.y - 1.0):
		fails.append("land beyond the claimed parcel counts")
	var outl := LandPlan.outline(LandExt.claimed())
	for sg: Array in outl:
		var m: Vector2 = ((sg[0] as Vector2) + (sg[1] as Vector2)) * 0.5
		if absf(m.y - RanchSpots.AREA.position.y) < 0.01 and m.x > LandPlan.rect(pi).position.x + 0.5 and m.x < LandPlan.rect(pi).end.x - 0.5:
			fails.append("the old fence still runs between the ranch and the claimed land")
			break
	if outl.size() < out0:
		fails.append("the outline lost runs")
	# --- state: small, survives JSON (save) and the trip to a late joiner; rubbish is cleaned
	LandExt.hits[uid + 1] = 2
	var st := LandExt.state()
	var bytes := var_to_bytes(st).size()
	if bytes > 2400:
		fails.append("the land state is too big: %d bytes" % bytes)
	var back: Variant = JSON.parse_string(JSON.stringify(st))
	var keep := LandExt.phases.duplicate()
	var keep_f := LandExt.falls.duplicate()
	LandExt.apply_state(back as Dictionary)
	if LandExt.falls != keep_f:
		fails.append("the way the trees fell is lost in a save")
	if LandExt.phases != keep or not bool(LandExt.claimed()[pi]):
		fails.append("the land does not survive a save / a late join")
	LandExt.apply_state({})
	if LandExt.claimed().has(true) or LandExt.phases.size() != LandPlan.count():
		fails.append("an old save without land is not all wild")
	LandExt.apply_state({"v": 1, "p": ["zz9", 5, ["x"]], "h": {"abc": 1, "105": -4, "100": 999}})
	for i in LandPlan.count():
		if String(LandExt.phases[i]).length() != LandPlan.items(i).size():
			fails.append("a broken parcel string is not repaired")
			break
	if not LandExt.hits.is_empty():
		fails.append("rubbish blows are taken from a state")
	# a cleared parcel from an older plan stays cleared
	LandExt.apply_state({"p": ["", "4444"]})
	if not LandExt.cleared(1):
		fails.append("an old cleared parcel is lost")
	# --- put everything back
	LandExt._test_pos = {}
	LandExt._test_now = -1
	LandExt._quiet = false
	LandExt.phases = keep_phases
	LandExt.hits = keep_hits
	LandExt.seq = keep_seq
	LandExt.falls = keep_falls
	LandExt._claimed_cache = []
	LandExt._last_swing = {}
	Game.inventory = keep_inv
	Game.xp = keep_xp
	Game._dirty = keep_dirty
	return fails
