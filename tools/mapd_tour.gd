extends RefCounted
## Picture tour and checks of map package D, lots and ordinary buildings (`-- --newmap --shot mapd...`).
##   --shot mapd            all three proof areas: pictures, audit, numbers, draw cost
##   --shot mapd_corner     only the proof corner of MAP_PLAN section 4 (Maple Hill)
##   --shot mapd_shops      only the Old Town shop row on Main Street
##   --shot mapd_block      only the downtown block face on Main Street
##   --shot mapd_numbers    no pictures: build, audit and numbers only (works without a window)
## Until the ground and road builders stand, the tour lays its own plain ground from MapPlan.height (grey where
## the plan has a carriageway, light where it has a sidewalk), so the pictures show where the streets are.
## Pictures go to shots/full/mapd_*.png. Test tool only: nothing here runs in the game.

const Lots := preload("res://scripts/mapplan/plan_lots.gd")
## The three proof areas, written in the plan's TOWN frame (plan v6 moved the game's coordinates by MapPlan.origin()):
## run() turns them into game coordinates; every camera position of the fixed tours below is in the town frame too.
const SHOPS0 := Rect2(5, -40, 195, 80)           # Main Street 30 to 57, both sides
const BLOCK0 := Rect2(425, -50, 180, 100)        # Main Street 67 to 71 and 42 to 46, the pocket lots between
static var CORNER := Rect2()                     # MapPlan.proof_corner() (MAP_PLAN section 4)
static var SHOPS := Rect2()
static var BLOCK := Rect2()
static var _shift := Vector2.ZERO                # added to the x / z of every camera position

static var _main: Node
static var _cam: Camera3D
static var _lots: Node3D
static var _area_names: Dictionary = {}


static func run(main: Node, _p: Node3D) -> void:
	_main = main
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	var mode := String(Settings.cl_shot)
	var headless := DisplayServer.get_name() == "headless"
	await tree.create_timer(3.0 if headless else 5.0).timeout
	main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	_shift = MapPlan.origin()
	CORNER = MapPlan.proof_corner()
	SHOPS = Rect2(SHOPS0.position + _shift, SHOPS0.size)
	BLOCK = Rect2(BLOCK0.position + _shift, BLOCK0.size)
	var steps := mode.contains("steps")        # --shot mapd_steps: the lots with the biggest front steps
	var region := mode.contains("region") or steps
	var whole := mode.contains("all")          # --shot mapd_all: every lot of the region audited, a line per district
	var want_corner := not (mode.contains("shops") or mode.contains("block")) and not region and not whole
	var want_shops := not (mode.contains("corner") or mode.contains("block")) and not region and not whole
	var want_block := not (mode.contains("corner") or mode.contains("shops")) and not region and not whole
	var areas: Array = []
	var views: Array = (_step_lots() if steps else _district_lots()) if region else []
	for v: Dictionary in views:
		var ar := Rect2(float(v.lot["x"]) - 70.0, float(v.lot["z"]) - 70.0, 140.0, 140.0)
		areas.append(ar)
		_area_names[ar] = String(v.name)
	if region:
		areas.append(CORNER)
	if want_corner:
		areas.append(CORNER)
	if want_shops:
		areas.append(SHOPS)
	if want_block:
		areas.append(BLOCK)
	# ---- the world to look at: the planner's own (when its hook has built the lots) or a plain preview
	# everything that is not a part of the new map (today's places, still at their old spots) is hidden
	var hidden: Array = []
	for c: Node in world.get_children():
		if c is Node3D and not (c is Light3D) and not (c is Camera3D) and String(c.name) != "Players" and not String(c.name).begins_with("Plan"):
			(c as Node3D).visible = false
			hidden.append(String(c.name))
	print("[mapd] hidden for the pictures (not parts of the new map): %d nodes" % hidden.size())
	_lots = world.get_node_or_null("PlanLots") as Node3D
	if _lots != null and _lots.has_meta("built"):
		print("[mapd] the world builder has built the lots (the --newmap hook): looking at those")
	else:
		_lots = Lots.build_areas(world, areas)
	if world.get_node_or_null("PlanGround") == null and not headless:
		var preview := Node3D.new()
		preview.name = "MapdPreviewGround"
		world.add_child(preview)
		var t0 := Time.get_ticks_msec()
		for r: Rect2 in ([CORNER, SHOPS, BLOCK] if areas.is_empty() else areas):
			_ground(preview, r.grow(35.0 if region else 45.0))
		print("[mapd] plain preview ground (no ground part in this seat yet): %d ms" % (Time.get_ticks_msec() - t0))
	print("[mapd] build: ", Lots.last)
	# ---- numbers and the audit
	_numbers(areas)
	if whole:
		await _audit_all(world, tree)
	else:
		await _audit(world, areas, tree)
	if mode.contains("numbers") or headless:
		print("[mapd] DONE")
		await tree.create_timer(0.3).timeout
		tree.quit()
		return
	# ---- pictures
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.far = 1200.0
	world.add_child(_cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", _cam)
	_cam.current = true
	if want_corner:
		await _top("corner_top", Vector2(-85, -145), 186.0)
		await _view("corner_climb", Vector3(-130, 1.7, -93), Vector3(-130, 3.5, -185))
		await _view("corner_walk", Vector3(-124.8, 1.7, -110), Vector3(-137, 2.0, -160))
		await _view("corner_car", Vector3(-62, 1.25, -102), Vector3(-140, 2.0, -102.5))
		await _view("corner_circle", Vector3(-130, 1.7, -170), Vector3(-130, 3.0, -205))
		await _view("corner_side", Vector3(-126.3, 0.75, -105), Vector3(-143, 2.0, -160))
		await _view("corner_fence", Vector3(-104, 9.0, -100), Vector3(-150, 1.0, -150))
		await _view("corner_yard", Vector3(-83, 1.6, -104), Vector3(-91, 2.2, -117))
		await _view("corner_yard2", Vector3(-106, 1.6, -96.5), Vector3(-112, 2.2, -84))
		await _view("corner_holly", Vector3(-7.5, 1.7, -70), Vector3(-14, 2.5, -180))
		await _view("corner_holly_car", Vector3(3.0, 1.25, -62), Vector3(1.0, 2.5, -200))
		await _view("corner_roofs", Vector3(-60, 26.0, -60), Vector3(-130, 4.0, -150))
		await _view("corner_night", Vector3(-130, 1.7, -93), Vector3(-130, 3.5, -185), 21.5)
		await _view("corner_yard_night", Vector3(-83, 1.6, -104), Vector3(-91, 2.2, -117), 21.5)
	if want_shops:
		await _top("shops_top", Vector2(100, -4), 100.0)
		await _view("shops_walk", Vector3(22, 1.7, -8.0), Vector3(110, 3.0, -11.5))
		await _view("shops_car", Vector3(40, 1.25, 3.0), Vector3(140, 3.0, -5))
		await _view("shops_front", Vector3(118, 1.7, 6.5), Vector3(121, 3.6, -12))
		await _view("shops_front2", Vector3(72, 1.7, -3.0), Vector3(72, 3.2, -12))
		await _view("shops_over", Vector3(70, 15.0, 32), Vector3(130, 2.0, -15))
		await _view("shops_back", Vector3(150, 6.0, -52), Vector3(135, 2.0, -25))
		await _view("shops_night", Vector3(22, 1.7, -8.0), Vector3(110, 3.0, -11.5), 21.5)
	_shift = Vector2.ZERO      # the region views come from the plan's own lots (game coordinates)
	for v: Dictionary in views:
		var xf := MapPlan.lot_xform(v.lot)
		var o := Vector3(xf.origin.x, 0, xf.origin.z)
		var bx := Vector3(xf.basis.x.x, 0, xf.basis.x.z)
		var bz := Vector3(xf.basis.z.x, 0, xf.basis.z.z)
		var fr: Array = v.lot["front"]
		var f := Vector3(float(fr[0]), 0, float(fr[1]))
		var up := Vector3.UP
		var nm := String(v.name)
		await _top(nm + "_top", Vector2(o.x, o.z), 125.0 if String(v.lot["kind"]) == "house" else 100.0)
		await _view(nm + "_walk", f + bz * 1.0 - bx * 14.0 + up * 1.7, f - bz * 3.0 + bx * 26.0 + up * 3.0)
		await _view(nm + "_car", f + bz * 7.5 - bx * 22.0 + up * 1.25, f + bz * 2.0 + bx * 30.0 + up * 2.2)
		await _view(nm + "_front", f + bz * 9.0 + up * 1.7, o + up * 3.0)
		await _view(nm + "_over", f + bz * 26.0 - bx * 18.0 + up * 22.0, o + up * 1.0)
		# the same street once more with the art seat's whole front recipe on shops / blocks (to choose the richer)
		if nm == "oldtown_shop" or nm == "downtown_block":
			# the 3 x 3 cells round the lot are rebuilt with the kit; our own cells there are hidden meanwhile
			var cs := float(Lots.CELL)
			var ix0 := floori(o.x / cs)
			var iz0 := floori(o.z / cs)
			var squares: Array = []
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					squares.append(Rect2(float(ix0 + dx) * cs, float(iz0 + dz) * cs, cs, cs))
			var alt := Node3D.new()
			alt.name = "MapdKitCopy"
			world.add_child(alt)
			Lots.set_kit_facade(["shop", "block", "big"])
			var t_kit := Time.get_ticks_msec()
			var kt := Lots.build_areas(alt, squares)
			print("[mapd] kit fronts for %s built in %d ms" % [nm, Time.get_ticks_msec() - t_kit])
			Lots.set_kit_facade([])
			var keep := _lots
			var mine: Array = []
			for dn: Node in keep.get_children():
				for cn: Node in dn.get_children():
					var parts := String(cn.name).split("_")
					if parts.size() >= 3 and absi(int(parts[parts.size() - 2]) - ix0) <= 1 and absi(int(parts[parts.size() - 1]) - iz0) <= 1:
						(cn as Node3D).visible = false
						mine.append(cn)
			_lots = kt
			await _view(nm + "_kit_walk", f + bz * 1.0 - bx * 14.0 + up * 1.7, f - bz * 3.0 + bx * 26.0 + up * 3.0)
			await _view(nm + "_kit_front", f + bz * 9.0 + up * 1.7, o + up * 3.0)
			_lots = keep
			for cn3: Node3D in mine:
				cn3.visible = true
			world.remove_child(alt)
			alt.queue_free()
	if want_block:
		await _top("block_top", Vector2(510, 0), 120.0)
		await _view("block_walk", Vector3(428, 1.7, -8.0), Vector3(500, 7.0, -14))
		await _view("block_car", Vector3(425, 1.25, 3.0), Vector3(520, 8.0, -8))
		await _view("block_front", Vector3(464, 1.7, 8.5), Vector3(464, 9.0, -14))
		await _view("block_alley", Vector3(451.5, 1.7, -7.5), Vector3(452.5, 7.0, -30))
		await _view("block_over", Vector3(430, 34.0, 45), Vector3(500, 6.0, -20))
		await _view("block_pocket", Vector3(520, 1.7, -7.0), Vector3(515, 1.2, -22))
		await _view("block_night", Vector3(428, 1.7, -8.0), Vector3(500, 7.0, -14), 21.5)
	print("[mapd] DONE")
	await tree.create_timer(0.3).timeout
	tree.quit()


## The lots whose pad stands furthest above or below its street (plan `front_step`), named places included.
static func _step_lots() -> Array:
	var all: Array = MapPlan.lots().duplicate()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a.get("front_step", 0.0))) > absf(float(b.get("front_step", 0.0))))
	var out: Array = []
	for l: Dictionary in all.slice(0, 5):
		out.append({"name": "step_%s" % String(l["id"]).to_lower(), "lot": l})
		print("[mapd] step view %s: front_step %.2f" % [String(l["id"]), float(l.get("front_step", 0.0))])
	return out


## One ordinary lot in the middle of each district (`--shot mapd_region`): [{name, lot}].
static func _district_lots() -> Array:
	var out: Array = []
	for dk: Array in [["riverside", "house"], ["pinewood", "house"], ["maple", "house"], ["oldtown", "shop"], ["downtown", "block"], ["works", "big"], ["valley", "rural"], ["ruins", "ruin"], ["downtown", "pocket"], ["riverside", "block"]]:
		var pick: Array = []
		for l: Dictionary in MapPlan.lots(String(dk[0]), String(dk[1])):
			if not String(l.get("use", "")).begins_with("place:"):
				pick.append(l)
		if pick.is_empty():
			continue
		out.append({"name": "%s_%s" % [dk[0], dk[1]], "lot": pick[pick.size() / 2]})
		print("[mapd] region view %s_%s at %s (%s)" % [dk[0], dk[1], String(pick[pick.size() / 2]["id"]), String(pick[pick.size() / 2].get("address", ""))])
	return out


# ---------------------------------------------------------------------------------------------- pictures
static func _settle(seconds: float) -> void:
	await _main.get_tree().create_timer(seconds).timeout
	await RenderingServer.frame_post_draw


static func _save(name: String) -> void:
	_main.get_viewport().get_texture().get_image().save_png("res://shots/full/mapd_%s.png" % name)


## One picture from `from` to `to` (x, metres above the ground, z), with what the lots cost in that view.
static func _view(name: String, from: Vector3, to: Vector3, hour: float = 12.5) -> void:
	_main.get_node("/root/Game").set("minutes", hour * 60.0)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	from += Vector3(_shift.x, 0, _shift.y)
	to += Vector3(_shift.x, 0, _shift.y)
	var a := Vector3(from.x, MapPlan.height(from.x, from.z) + from.y, from.z)
	var b := Vector3(to.x, MapPlan.height(to.x, to.z) + to.y, to.z)
	_cam.global_position = a
	_cam.look_at(b, Vector3.UP)
	await _settle(1.6 if hour < 20.0 else 2.6)
	_save(name)
	var c_on := _counts()
	_lots.visible = false
	await _settle(0.35)
	var c_off := _counts()
	_lots.visible = true
	await _settle(0.2)
	print("[mapd] picture %s: the lots cost %d draws, %d triangles in this view (whole picture %d draws, %d triangles)" % [
		name, int(c_on[0]) - int(c_off[0]), int(c_on[1]) - int(c_off[1]), int(c_on[0]), int(c_on[1])])


static func _top(name: String, c: Vector2, size: float) -> void:
	_main.get_node("/root/Game").set("minutes", 12.5 * 60.0)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = size
	c += _shift
	_cam.global_position = Vector3(c.x, 260.0, c.y)
	_cam.rotation = Vector3(-PI * 0.5, 0, 0)
	await _settle(1.6)
	_save(name)
	print("[mapd] picture %s (straight down, north up)" % name)


static func _counts() -> Array:
	return [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]


# ---------------------------------------------------------------------------------------------- preview ground
## A plain ground from the plan's own heights, one square metre per cell: snow, sidewalk, carriageway.
static func _ground(parent: Node3D, r: Rect2) -> void:
	var snow := Props.vc_begin()
	var hard := Props.vc_begin()
	var x0 := floori(r.position.x)
	var z0 := floori(r.position.y)
	var nx := int(r.size.x)
	var nz := int(r.size.y)
	var hs := PackedFloat32Array()
	hs.resize((nx + 1) * (nz + 1))
	for iz in nz + 1:
		for ix in nx + 1:
			hs[iz * (nx + 1) + ix] = MapPlan.height(float(x0 + ix), float(z0 + iz))
	var cols := {"asphalt": Color("#4b4e57"), "dirt": Color("#8a7257"), "gravel": Color("#9c958a"), "walk": Color("#c3c5c8"), "ice": Color("#bcd9ea"), "snow": Color("#f2f5f9")}
	for iz in nz:
		for ix in nx:
			var x := float(x0 + ix)
			var z := float(z0 + iz)
			var kind := MapPlan.surface_at(x + 0.5, z + 0.5)
			var st := snow if kind == "snow" else hard
			var col: Color = cols.get(kind, Color("#f2f5f9"))
			var up := 0.0
			if kind == "walk":
				up = 0.1
			var a := Vector3(x, hs[iz * (nx + 1) + ix] + up, z)
			var b := Vector3(x + 1.0, hs[iz * (nx + 1) + ix + 1] + up, z)
			var c := Vector3(x + 1.0, hs[(iz + 1) * (nx + 1) + ix + 1] + up, z + 1.0)
			var d := Vector3(x, hs[(iz + 1) * (nx + 1) + ix] + up, z + 1.0)
			var n1 := (c - a).cross(b - a).normalized()
			if n1.y < 0.0:
				n1 = -n1
			for v: Vector3 in [a, b, c, a, c, d]:
				st.set_color(col)
				st.set_normal(n1)
				st.add_vertex(v)
	var m1 := Props.vc_commit(snow, parent, 1.0, 0.0, false)
	m1.name = "PreviewSnow"
	var m2 := Props.vc_commit(hard, parent, 0.0, 0.0, false)
	m2.name = "PreviewRoads"


# ---------------------------------------------------------------------------------------------- numbers
static func _numbers(_areas: Array) -> void:
	var worst_floor := 0.0
	var worst_lot := ""
	var deepest_gap := -INF        # foundation bottom above the lowest ground at the wall (must stay below 0)
	var highest_bank := -INF       # ground above the floor at a wall (a buried door or window on the uphill side)
	var n := 0
	var fam: Dictionary = {}
	for lot: Dictionary in MapPlan.lots():
		var id := String(lot["id"])
		var inf := Lots.info(id)
		if inf.is_empty() or not inf.has("size"):
			continue
		var size: Vector3 = inf["size"]
		fam[String(inf["family"])] = int(fam.get(String(inf["family"]), 0)) + 1
		if size.y <= 0.0:
			continue
		n += 1
		var xf := MapPlan.lot_xform(lot)
		var floor_y := xf.origin.y
		var b: Dictionary = lot["bld"]
		var hw := minf(size.x, float(b["w"])) * 0.5
		var hd := minf(size.z, float(b["d"])) * 0.5
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var w := xf * Vector3(sx * hw, 0, sz * hd)
				var dy := absf(MapPlan.height(w.x, w.z) - floor_y)
				if String(lot["kind"]) == "house" and dy > worst_floor:
					worst_floor = dy
					worst_lot = id
		var k := 0
		while k < 40:
			var t := float(k) / 40.0 * 4.0
			var side := int(t)
			var u := (t - float(side)) * 2.0 - 1.0
			var lp := [Vector3(u * hw, 0, hd), Vector3(hw, 0, -u * hd), Vector3(-u * hw, 0, -hd), Vector3(-hw, 0, u * hd)][side] as Vector3
			var w := xf * lp
			var gh := MapPlan.height(w.x, w.z)
			deepest_gap = maxf(deepest_gap, (floor_y - 1.0) - gh)
			highest_bank = maxf(highest_bank, gh - floor_y)
			k += 1
	print("[mapd] numbers: %d buildings | houses: largest difference between floor and ground at the four corners %.3f m (%s) | every wall's foundation reaches at least %.2f m below the ground | highest ground against a wall %.2f m above the floor" % [
		n, worst_floor, worst_lot, -deepest_gap, highest_bank])
	print("[mapd] interior families: ", fam)
	# doors: every door looks at its street (the road in front of the door is nearer than behind it)
	var blind := 0
	var doors := 0
	for id: String in Lots.all_info():
		var inf: Dictionary = Lots.all_info()[id]
		if not inf.has("door") or float((inf["size"] as Vector3).y) <= 0.0:
			continue
		doors += 1
		var dpos: Vector3 = inf["door"]
		var fwd := Vector3(sin(float(inf["yaw"])), 0, cos(float(inf["yaw"])))
		var ahead := MapPlan.road_dist(dpos.x + fwd.x * 4.0, dpos.z + fwd.z * 4.0)
		var behind := MapPlan.road_dist(dpos.x - fwd.x * 4.0, dpos.z - fwd.z * 4.0)
		if ahead >= behind:
			blind += 1
	print("[mapd] doors: %d recorded, %d do not look at their street" % [doors, blind])


# ---------------------------------------------------------------------------------------------- audit
static func _plan_roads() -> Array:
	var roads: Array = []
	for e: Dictionary in MapPlan.edges():
		var pts := PackedVector2Array()
		for q: Array in e["pts"]:
			pts.append(Vector2(float(q[0]), float(q[1])))
		var c := MapPlan.road_class(String(e["cls"]))
		roads.append({"name": String(e["name"]), "pts": pts, "width": float(c.get("w", 8.0)), "closed": false, "kind": String(c.get("surface", "asphalt"))})
	for ci: Dictionary in MapPlan.circles():
		var c2 := Vector2(float(ci["x"]), float(ci["z"]))
		roads.append({"name": String(ci["road"]) + " (turning circle)", "pts": PackedVector2Array([c2, c2 + Vector2(0.05, 0)]), "width": float(ci["r"]) * 2.0, "closed": false, "kind": "asphalt"})
	return roads


## The audit on EVERY lot of the region (a copy with one mesh per lot), one line per district: what was judged
## inside the rectangle round the district's lots, and its findings.
static func _audit_all(world: Node3D, tree: SceneTree) -> void:
	var a: GDScript = load("res://tools/map_audit.gd")
	var copy := Node3D.new()
	copy.name = "MapdAuditCopy"
	world.add_child(copy)
	Lots.split_lots = true
	var keep_last := Lots.last
	var keep_info := Lots.all_info().duplicate()
	var t0 := Time.get_ticks_msec()
	var top := Lots.build_areas(copy, [])
	Lots.split_lots = false
	print("[mapd] audit copy of the whole region built in %d ms" % (Time.get_ticks_msec() - t0))
	Lots.last = keep_last
	await tree.process_frame
	await tree.process_frame
	var roads := _plan_roads()
	var hf := func(x: float, z: float) -> float: return MapPlan.height(x, z)
	var rects: Dictionary = {}
	for l: Dictionary in MapPlan.lots():
		if String(l["kind"]) == "pad" or String(l.get("use", "")).begins_with("place:"):
			continue
		var dk := String(l.get("district", ""))
		var p := Vector2(float(l["x"]), float(l["z"]))
		if rects.has(dk):
			rects[dk] = (rects[dk] as Rect2).expand(p)
		else:
			rects[dk] = Rect2(p, Vector2.ZERO)
	var tot := [0, 0, 0, 0]
	for dk: String in rects:
		var r := (rects[dk] as Rect2).grow(30.0)
		var t1 := Time.get_ticks_msec()
		var sf: Dictionary = a.call("scene_findings", top, roads, hf, {"rays": false, "limit": 5000.0, "skip_top": [], "bounds": r})
		var sv: Variant = a.get("last_stats")
		var stats: Dictionary = sv if sv is Dictionary else {}
		var c := [int(stats.get("judged", 0)), (sf.on_road as Array).size(), (sf.floating as Array).size(), (sf.sunk as Array).size()]
		for i in 4:
			tot[i] += int(c[i])
		print("[mapd] audit district %s: %d things judged | on road %d | floating %d | sunk %d | %d ms" % [dk, c[0], c[1], c[2], c[3], Time.get_ticks_msec() - t1])
		for key: String in ["on_road", "floating", "sunk"]:
			var shown := 0
			for f: Dictionary in sf[key]:
				if shown < 12:
					print("[mapd]   %s @ (%d, %d, %d) [%s] %s" % [key, int((f.pos as Vector3).x), int((f.pos as Vector3).y), int((f.pos as Vector3).z), f.owner, f.what])
				shown += 1
	print("[mapd] audit whole region (districts' rectangles overlap a little): %d judged | on road %d | floating %d | sunk %d" % tot)
	var in_corridor := 0
	var tested := 0
	for mi: Node in top.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m.mesh.get_surface_count() == 0:
			continue
		var verts: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var gx := m.global_transform
		var bad_here := 0
		var i := 0
		while i < verts.size():
			var w: Vector3 = gx * verts[i]
			tested += 1
			if MapPlan.road_dist(w.x, w.z) < -0.06:
				bad_here += 1
			i += 9
		if bad_here > 0:
			in_corridor += bad_here
			print("[mapd]   in a corridor: %s has %d points inside one" % [String(m.get_path()).get_slice("PlanLots/", 1), bad_here])
	print("[mapd] corridor check (whole region): %d of %d mesh points of the lots lie inside a road corridor" % [in_corridor, tested])
	world.remove_child(copy)
	copy.queue_free()
	for id: String in keep_info:
		Lots.all_info()[id] = keep_info[id]


## The map audit on the lots alone. It is run on a second copy built with ONE mesh per lot, because the audit
## does not judge a merged mesh that is wider than 25 m for floating or sinking.
static func _audit(world: Node3D, areas: Array, tree: SceneTree) -> void:
	var a: GDScript = load("res://tools/map_audit.gd")
	var copy := Node3D.new()
	copy.name = "MapdAuditCopy"
	world.add_child(copy)
	Lots.split_lots = true
	var keep_last := Lots.last
	var keep_info := Lots.all_info().duplicate()
	var top := Lots.build_areas(copy, areas if not areas.is_empty() else [CORNER, SHOPS, BLOCK])
	Lots.split_lots = false
	Lots.last = keep_last
	await tree.process_frame
	await tree.process_frame
	var roads := _plan_roads()
	var hf := func(x: float, z: float) -> float: return MapPlan.height(x, z)
	var list: Array = areas if not areas.is_empty() else [CORNER, SHOPS, BLOCK]
	var names := {CORNER: "proof corner", SHOPS: "Old Town shop row", BLOCK: "downtown block face"}
	for k: Variant in _area_names:
		names[k] = _area_names[k]
	for r: Rect2 in list:
		var t0 := Time.get_ticks_msec()
		var sf: Dictionary = a.call("scene_findings", top, roads, hf, {"rays": false, "limit": 5000.0, "skip_top": [], "bounds": r})
		var sv: Variant = a.get("last_stats")
		var stats: Dictionary = sv if sv is Dictionary else {}
		print("[mapd] audit %s: %d things judged (%d MultiMesh instances not read) | on road %d | floating %d | sunk %d | %d ms" % [
			String(names.get(r, "region")), int(stats.get("judged", 0)), int(stats.get("multimesh_not_read", 0)), (sf.on_road as Array).size(), (sf.floating as Array).size(), (sf.sunk as Array).size(), Time.get_ticks_msec() - t0])
		for key: String in ["on_road", "floating", "sunk"]:
			var shown := 0
			for f: Dictionary in sf[key]:
				if shown < 40:
					print("[mapd]   %s @ (%d, %d, %d) [%s] %s" % [key, int((f.pos as Vector3).x), int((f.pos as Vector3).y), int((f.pos as Vector3).z), f.owner, f.what])
				shown += 1
	# nothing of a lot may reach into a road's corridor (carriageway + sidewalk): every third corner point of every
	# mesh the lots made is tested against the plan (a stricter test than the audit's, which knows only carriageways)
	var in_corridor := 0
	var tested := 0
	var deepest := 0.0
	var step := 3
	for mi: Node in top.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m.mesh.get_surface_count() == 0:
			continue
		var arr: Array = m.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var gx := m.global_transform
		var bad_here := 0
		var i := 0
		while i < verts.size():
			var w: Vector3 = gx * verts[i]
			tested += 1
			var rd := MapPlan.road_dist(w.x, w.z)
			if rd < -0.06:
				bad_here += 1
				deepest = maxf(deepest, -rd)
			i += step
		if bad_here > 0:
			in_corridor += bad_here
			print("[mapd]   in a corridor: %s has %d points inside one" % [String(m.get_path()).get_slice("PlanLots/", 1), bad_here])
	print("[mapd] corridor check: %d of %d mesh points of the lots lie inside a road corridor (deepest %.2f m)" % [in_corridor, tested, deepest])
	world.remove_child(copy)
	copy.queue_free()
	for id: String in keep_info:
		Lots.all_info()[id] = keep_info[id]
