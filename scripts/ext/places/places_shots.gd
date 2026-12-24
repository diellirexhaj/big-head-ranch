extends RefCounted
## Places seat: the picture tour and the logic check (loaded by path from PlacesExt.shot).
##   --shot ext_places        pictures of Hollowbrook and Starfall House by day and at night -> shots/full/places_*.png
##   --shot ext_places_test   walks the requests on the host: gate, schoolhouse, cupboard, chart, a plane part,
##                            a search, the clockwork, the Star (prints "[places] SELFTEST PASS/FAIL ...")
## Both need -- --newmap (the places stand on the new map only).

const OUT := "res://shots/full/"


static func _cam(main: Node) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 60.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	return cam


static func _snap(main: Node, cam: Camera3D, nm: String, pos: Vector3, at: Vector3, player: Node3D = null, wait: float = 0.8) -> void:
	if player != null:
		player.global_position = at   # the far-away sleep follows the player: keep him where we look
	cam.global_position = pos
	cam.look_at(at, Vector3.UP if absf((at - pos).normalized().y) < 0.97 else Vector3(0, 0, -1))
	await main.get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	main.get_viewport().get_texture().get_image().save_png(OUT + "places_%s.png" % nm)
	print("[shot] places_%s draw_calls=%d" % [nm, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	for i in 20:
		await tree.process_frame
	if not PlacesExt.built():
		print("[places] SELFTEST FAIL: nothing built (start with -- --newmap)")
		tree.quit()
		return
	if mode == "places_test":
		await _test(main, player)
		tree.quit()
		return
	if mode == "places_story":
		await _story_test(main, player)
		tree.quit()
		return
	Game.minutes = 11.5 * 60.0
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := _cam(main)
	var g := PlacesHollow.gate_pos
	var go := PlacesHollow.gate_out
	var gd := (go - g).normalized()
	await _snap(main, cam, "01_gate_road", go + gd * 14.0 + Vector3(0, 2.2, 0) + gd.cross(Vector3.UP) * 3.0, g + Vector3(0, 2.5, 0), player, 2.5)
	var sq := PlacesHollow.square_mid
	await _snap(main, cam, "02_town_air", g + Vector3(-60, 120, 60), (sq + PlacesHollow.tower_xf.origin) * 0.5, player)
	await _snap(main, cam, "03_square", sq + Vector3(-22, 6, 18), sq + Vector3(0, 1.5, 0), player)
	var s := PlacesHollow.school_xf
	await _snap(main, cam, "04_school_front", s * Vector3(-6, 3.0, 20), s * Vector3(0, 3, 0), player)
	PlacesExt.school_open = true
	PlacesExt.cupboard_open = true
	PlacesExt._show(false)
	await _snap(main, cam, "05_school_inside", s * Vector3(7.5, 2.4, 3.6), s * Vector3(-4, 1.2, -4), player)
	await _snap(main, cam, "06_school_cupboard", s * Vector3(3.2, 1.8, -1.6), s * Vector3(3.2, 1.6, -5.6), player)
	var w := PlacesHollow.shop_xf
	await _snap(main, cam, "07_workshop_front", w * Vector3(4, 3.5, 20), w * Vector3(0, 3, 0), player)
	await _snap(main, cam, "08_workshop_inside", w * Vector3(7.5, 2.6, 4.5), w * Vector3(-5, 1.2, -5), player)
	var t := PlacesHollow.tower_xf
	await _snap(main, cam, "09_tower_street", t * Vector3(-12, 3.0, 19.0), t * Vector3(0, 11, 4), player)   # from the street in front, not from a ruin across it
	await _snap(main, cam, "10_tower_top", t * Vector3(6, 25.5, 14), t * Vector3(0, 22.5, 4.8), player)
	await _snap(main, cam, "11_belfry", t * Vector3(-2.2, PlacesHollow.T_BELL + 1.8, 2.0), t * Vector3(1.0, PlacesHollow.T_BELL + 0.6, 6.0), player)
	var m := MapPlan.anchor("ruin_mill")
	await _snap(main, cam, "12_mill", m * Vector3(26, 6, 22), m * Vector3(0, 4, 0), player)
	if PlacesHollow.part_nodes.size() > 0:
		var pp: Vector3 = (PlacesHollow.part_nodes[3] as Node3D).global_position
		await _snap(main, cam, "13_plane_part", pp + Vector3(2.5, 1.8, 2.5), pp + Vector3(0, 0.4, 0), player)
	if PlacesExt.searches.size() > 4:
		var sp: Vector3 = PlacesExt.searches[PlacesExt.searches.size() - 1][0]   # a car boot, in the open
		await _snap(main, cam, "15_search_glint_5m", sp + Vector3(3.5, 1.6, 3.5), sp, player)
	StoryState.go_to(8)   # the Winter Star chapter: the scaffold stands, the parts come home
	PlacesExt.home = {"bell": true, "clockwork": true, "lens": true}
	PlacesHollow.show_tower(5, false, false, false)
	await _snap(main, cam, "14_tower_foot", t * Vector3(9, 3.5, 22), t * Vector3(0, 3, 9), player)
	PlacesExt.home = {}
	PlacesHollow.show_tower(0, false, false, false)
	# Starfall House
	var x := PlacesStar.xf
	await _snap(main, cam, "20_lane_gate", (PlacesStar.lane_body.get_parent() as Node3D).global_transform * Vector3(2.5, 2.2, -14), (PlacesStar.lane_body.get_parent() as Node3D).global_transform * Vector3(0, 1.4, 0), player)
	await _snap(main, cam, "21_house_arrive", x * Vector3(-9, 4.5, 46), x * Vector3(0, 6, 0), player)
	await _snap(main, cam, "22_house_air", x * Vector3(60, 70, 70), x * Vector3(0, 0, 0), player)
	await _snap(main, cam, "23_hall", x * Vector3(4.0, 3.2, 9.5), x * Vector3(-1, 2.2, -6), player)
	await _snap(main, cam, "24_model_town", x * Vector3(2.4, 2.6, 4.0), x * Vector3(0, 1.0, 1.5), player)
	await _snap(main, cam, "25_library", x * Vector3(-11.0, 2.8, 6.5), x * Vector3(-22, 1.4, 0), player)
	await _snap(main, cam, "26_workshop", x * Vector3(-11.0, 2.8, -3.5), x * Vector3(-22, 1.4, -10), player)
	await _snap(main, cam, "27_dining_kitchen", x * Vector3(25.5, 2.8, 6.5), x * Vector3(13, 1.2, -6), player)
	await _snap(main, cam, "28_kitchen_door", x * Vector3(38, 3.0, -2), x * Vector3(27, 2.0, -7), player)
	await _snap(main, cam, "28b_observatory", x * Vector3(-48, 9, -30), x * Vector3(-29, 9, -14), player)
	await _snap(main, cam, "29_strip", PlacesStar.strip_park + Vector3(-25, 14, -30), PlacesStar.strip_park + Vector3(0, 0, 50), player)
	# night
	Game.minutes = 21.5 * 60.0
	await _snap(main, cam, "30_town_night", g + Vector3(-30, 45, 30), PlacesHollow.tower_xf * Vector3(0, 12, 0), player, 2.0)
	await _snap(main, cam, "31_tower_night", t * Vector3(-14, 5.0, 40), t * Vector3(0, 14, 4), player)
	await _snap(main, cam, "32_house_night", x * Vector3(-12, 5, 48), x * Vector3(0, 5, 0), player)
	# the lit Star (chapter 8's end)
	StoryState.go_to(StoryDefs.count())
	PlacesExt.star_raised = true
	PlacesHollow.show_tower(5, true, true, false)
	PlacesHollow.show_awake(true)
	await _snap(main, cam, "33_star_lit", sq + Vector3(-10, 8, 30), t * Vector3(0, 20, 4), player, 1.5)
	await _snap(main, cam, "34_star_lit_near", t * Vector3(-8, 14, 40), t * Vector3(0, 23, 4.8), player, 1.0)
	print("[places] tour done")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	PlacesExt.apply_state({})
	await _test(main, player)
	tree.quit()


## The host walks every request of the seat (sandbox: every story lock is open).
static func _test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var fails: Array = PlacesExt.selftest()
	StoryState.go_to(StoryDefs.count())   # the story finished: every lock open (this test is about the places)
	var put := func(p: Vector3) -> void:
		player.global_position = p
	put.call(PlacesHollow.gate_out + Vector3(0, 1.0, 0))
	await tree.physics_frame
	Game.request("places_gate", [])
	if StoryExt.open("hb_gate") and not PlacesExt.gate_open:
		fails.append("the gate did not open for a player at it")
	put.call(PlacesHollow.school_xf * Vector3(0, 1.0, 7.0))
	await tree.physics_frame
	Game.request("places_school", [])
	if not PlacesExt.school_open:
		fails.append("the schoolhouse door did not open")
	put.call(PlacesHollow.school_xf * Vector3(3.2, 1.0, -4.0))
	await tree.physics_frame
	Game.request("places_cupboard", [])
	if not PlacesExt.cupboard_open:
		fails.append("the club cupboard did not open")
	put.call(PlacesHollow.shop_xf * Vector3(5.5, 1.0, 2.6))
	await tree.physics_frame
	Game.request("places_chart", [])
	if not PlacesExt.chart_taken:
		fails.append("the flight chart was not found")
	var before := int(Game.inventory.get("plane_part", 0))
	put.call((PlacesHollow.part_nodes[0] as Node3D).global_position + Vector3(1, 1, 0))
	await tree.physics_frame
	Game.request("places_part", [0])
	if not PlacesExt.has_part(0) or int(Game.inventory.get("plane_part", 0)) != before + 1:
		fails.append("a plane part was not taken into the ranch storage")
	Game.request("places_part", [0])
	if int(Game.inventory.get("plane_part", 0)) != before + 1:
		fails.append("a plane part was taken twice")
	# a search far away must be refused, near must work, a second one must wait three days
	Game.request("places_search", [0])
	if PlacesExt.loot.has(0):
		fails.append("a search from far away was allowed")
	put.call(PlacesExt.searches[0][0] + Vector3(0.5, 0, 0))
	await tree.physics_frame
	Game.request("places_search", [0])
	if not PlacesExt.loot.has(0):
		fails.append("a search at the spot did not work")
	# the clockwork: four bolts, then the crane
	put.call(PlacesHollow.tower_xf * Vector3(0.6, PlacesHollow.T_BELL + 1.0, 2.0 + PlacesHollow.TW - 0.4 + 1.0))
	await tree.physics_frame
	for i in 5:
		Game.request("places_clockwork", [])
	if StoryExt.open("hide_road_gate") and (PlacesExt.cw != 5 or not PlacesExt.home.has("clockwork")):
		fails.append("the clockwork did not come down (cw %d)" % PlacesExt.cw)
	# the Star: parts home, thirty blows
	PlacesExt.home["bell"] = true
	PlacesExt.home["lens"] = true
	put.call(PlacesHollow.tower_foot() + Vector3(0, 1, 0))
	await tree.physics_frame
	for i in PlacesExt.BLOWS:
		Game.request("places_raise", [])
	if not PlacesExt.star_raised:
		fails.append("thirty blows did not raise the Star (%d)" % PlacesExt.blows)
	print("[places] %d search spots, %d plane parts, gate at %s" % [PlacesExt.searches.size(), PlacesHollow.part_nodes.size(), str(PlacesHollow.gate_pos)])
	print("[places] SELFTEST %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])


## With the story seat: chapters 5, 7 and 8 played through this seat's places (host). Prints
## "[places] STORY PASS/FAIL ..." with where the story stood after each chapter.
static func _story_test(main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	var fails: Array = []
	var H := "ch %d step %d"
	var put := func(p: Vector3) -> void:
		player.global_position = p + Vector3(0, 0.3, 0)
	# --- chapter 5: Hollowbrook
	print("[places] story: ", StoryState.go_to(5))
	put.call(PlacesHollow.gate_out)
	await tree.physics_frame
	Game.request("places_gate", [])
	put.call(PlacesHollow.school_xf * Vector3(0, 0.2, 7.0))
	Game.request("places_school", [])
	put.call(PlacesHollow.school_xf * Vector3(3.2, 0.2, -4.0))
	Game.request("places_cupboard", [])
	put.call(PlacesHollow.shop_xf * Vector3(5.5, 0.2, 2.6))
	Game.request("places_chart", [])
	for i in PlacesHollow.part_nodes.size():
		put.call((PlacesHollow.part_nodes[i] as Node3D).global_position + Vector3(1, 0, 0))
		Game.request("places_part", [i])
	print("[places] story after gate, school, chart, 5 parts: ", H % [StoryState.ch, StoryState.step])
	if StoryState.ch != 5 or StoryState.step < 4:
		fails.append("chapter 5 did not reach the tower step (%s)" % (H % [StoryState.ch, StoryState.step]))
	put.call(Spots.at("hb_tower"))
	await tree.physics_frame
	Game.request("story_reach", ["hb_tower"])
	StoryExt.note("sold_total", "", 150000)
	print("[places] story after the tower: ", H % [StoryState.ch, StoryState.step])
	# --- chapter 7: Starfall House
	print("[places] story: ", StoryState.go_to(7))
	StoryExt.note("landed", "sf_strip")
	if ItemsExt.ON and ItemsDefs.known("goldpine_crate"):
		ItemsExt.spawn("goldpine_crate", 1, PlacesStar.kitchen_door + Vector3(1.5, 0, 0))
	put.call(PlacesStar.kitchen_door)
	await tree.physics_frame
	Game.request("places_finch", [])
	print("[places] story after the crate: ", H % [StoryState.ch, StoryState.step])
	if StoryState.ch != 7 or StoryState.step < 2:
		fails.append("the Goldpine crate did not reach Mrs. Finch (%s)" % (H % [StoryState.ch, StoryState.step]))
	put.call(Spots.at("sf_hall"))
	await tree.physics_frame
	Game.request("story_reach", ["sf_hall"])
	for who: String in ["wendell", "grandpa"]:
		var wp := StoryPeople.pos(who)
		if wp == Vector3.INF:
			fails.append("%s has no place" % who)
			continue
		put.call(wp + Vector3(1.2, 0, 0))
		await tree.physics_frame
		Game.request("story_talk", [who])
	print("[places] story after the hall and the talks: ", H % [StoryState.ch, StoryState.step])
	if StoryState.ch != 8:
		fails.append("chapter 7 did not end at Starfall House (%s)" % (H % [StoryState.ch, StoryState.step]))
		StoryState.go_to(8)
	# --- chapter 8: the Winter Star
	var tz := 2.0 + PlacesHollow.TW - 0.4
	put.call(PlacesHollow.tower_xf * Vector3(0.6, PlacesHollow.T_BELL + 0.3, tz + 1.0))
	for i in 5:
		Game.request("places_clockwork", [])
	put.call(PlacesStar.lens_spot)
	Game.request("places_lens", [])
	StoryExt.note("repair", "well_winch")
	if Spots.has("well"):
		put.call(Spots.at("well") + Vector3(0, 0, 1.3))
		for i in PlacesExt.PULLS:
			Game.request("places_haul", [])
	if not PlacesExt.bell_up:
		fails.append("the bell did not come up the well (%d pulls)" % PlacesExt.pulls)
	# carry the bell and the lens to the tower (the test sets them down there)
	for kind: String in ["star_bell", "star_lens"]:
		if ItemsExt.ON and ItemsDefs.known(kind):
			ItemsExt.consume_near(Spots.at("well") if kind == "star_bell" else PlacesStar.lens_spot, kind, 1, 12.0)
			ItemsExt.spawn(kind, 1, PlacesHollow.tower_foot() + Vector3(-3.0 if kind == "star_bell" else 3.0, 0, 1.0))
	PlacesExt._tick()
	StoryExt.note("delivered", "feast")
	print("[places] story with the parts home (%s): %s" % [str(PlacesExt.parts_home()), H % [StoryState.ch, StoryState.step]])
	if PlacesExt.parts_home().size() < 3:
		fails.append("not all three parts are home: %s" % str(PlacesExt.parts_home()))
	put.call(PlacesHollow.tower_foot())
	await tree.physics_frame
	for i in PlacesExt.BLOWS:
		Game.request("places_raise", [])
	print("[places] story after thirty blows: ", H % [StoryState.ch, StoryState.step])
	if not PlacesExt.star_raised or StoryState.ch != 8 or StoryState.step < 2:
		fails.append("the Star was not raised into the last step (%s)" % (H % [StoryState.ch, StoryState.step]))
	print("[places] STORY %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
