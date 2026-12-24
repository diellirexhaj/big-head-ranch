class_name BuildExt
extends RefCounted
## Feature seat "build": real building on the ranch.
##   - snap-together PIECES on one 3 m grid (floors, walls, doors, windows, railings, pillars, stairs, roofs),
##     up to three storeys, with support rules so nothing floats (scripts/ext/build/build_rules.gd)
##   - FENCES that join up along a drawn line, with gates
##   - ready-made STRUCTURES (workshop shed, stone well, stall ...) that friends build together: mark out the site,
##     bring wood and stone, hammer until it stands; each finished one does something (see BuildDefs.STRUCTS)
## Files: build/build_defs.gd (tables), build/build_rules.gd (rules), build/build_meshes.gd (models made in code),
## build/build_hub.gd (draws everything in a handful of draw calls + simple collision), build/build_menu.gd
## (the T menu), scripts/build_mode.gd (ghost and clicks), build/build_shots.gd (test mode with pictures).
##
## THE HOST DECIDES. A player asks with Game.request("build_<verb>", [whole numbers]):
##   build_put [type, slot class, storey, ix, iz, turn, look, paint]    build_take [slot key]
##   build_fence [ax, az, bx, bz]      build_door [slot key]            build_paint [slot key, paint]
##   build_site [structure number, gx, gz, turn]   build_bring [site id]   build_hit [site id]
##   build_unsite [site id]            build_well [site id]
## The host checks land, support, cost and the piece limit, then sends everyone a short CHANGE LIST
## (Game._sync_build_ops): pairs of [code, number]. The whole build (one number per piece) only travels in
## Game.full_state() - to a friend who joins late and into the save file.

const ON := true
const STATE_V := 1

# change list codes
const OP_SET := 1          # value = packed piece
const OP_DEL := 2          # value = slot key
const OP_OPEN := 3         # value = slot key
const OP_SHUT := 4         # value = slot key
const OP_WORK := 5         # value = site id << 20 | hammer blows done
const OP_MATS := 6         # value = site id << 40 | wood << 20 | stone
const OP_WELL := 7         # value = day << 8 | buckets drawn that day

## How far the builder may stand from what he works on (the same numbers the builder's own PC shows; the
## host adds LAG metres because a walking friend is a little further on than the host has seen).
const REACH_PUT := 13.0    # place, take down, paint a piece
const REACH_SITE := 17.0   # mark out / take down a building
const REACH_FENCE := 19.0  # the far end of a fence line
const REACH_DOOR := 2.6    # open / shut
const REACH_WORK := 1.8    # past the edge of a building: bring material, hammer, use it
const LAG := 2.0

const HIT_MIN_MSEC := 330  # the host takes one hammer blow per player this often (the swing takes longer)

static var pieces: Dictionary = {}     # slot key -> packed value (type, turn, look, paint)
static var open: Dictionary = {}       # slot key of an open door or gate -> true
static var sites: Array = []           # [{id, t, gx, gz, r, w, wood, stone}]
static var next_site := 1
static var well_day := -1              # host: the day the well uses below belong to
static var well_used := 0
static var hub: Node = null            # the BuildHub of the world that is on screen (or null)
static var _hit_t: Dictionary = {}     # host: peer -> msec of the last hammer blow that counted
static var _quiet := false             # selftest: no notes
static var _test_pos: Dictionary = {}  # selftest: peer -> Vector3 (instead of a player in the world)
static var free_reach := false         # test builds only: the picture tour lays a whole cabin from one spot


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if root.get_node_or_null("BuildHub") == null:
		var h := BuildHub.new()
		h.name = "BuildHub"
		root.add_child(h)


# ------------------------------------------------------------------ small helpers
static func _say(peer: int, text: String) -> void:
	if not _quiet:
		Game._toast_to(peer, text)


## The player of a peer in the world (or null), and where he stands.
static func peer_node(peer: int) -> Node3D:
	return Game._player_node(peer) if Game.is_inside_tree() else null


static func _peer_pos(peer: int) -> Vector3:
	if _test_pos.has(peer):
		return _test_pos[peer]
	var n := peer_node(peer)
	return n.global_position if n != null else Vector3.INF


## Host: is this player close enough to `pos`? (Like every other request: you work where you stand.)
static func in_reach(peer: int, pos: Vector3, reach: float) -> bool:
	if free_reach:
		return true
	var at := _peer_pos(peer)
	return at != Vector3.INF and at.distance_to(pos) <= reach + LAG


static func _site_pos(s: Dictionary) -> Vector3:
	var x := BuildRules.site_x(s)
	var z := BuildRules.site_z(s)
	return Vector3(x, MapBuilder.height(x, z), z)


## Reach for the things done AT a building (bring, hammer, draw water): from its middle.
static func site_reach(s: Dictionary) -> float:
	var size: Vector2 = site_def(s).get("size", Vector2(3, 3))
	return maxf(size.x, size.y) * 0.5 + REACH_WORK


static func near_site(peer: int, s: Dictionary) -> bool:
	if free_reach:
		return true
	var at := _peer_pos(peer)
	var c := _site_pos(s)
	return at != Vector3.INF and Vector2(at.x - c.x, at.z - c.z).length() <= site_reach(s) + LAG and absf(at.y - c.y) < 6.0


## "" when an old-style decoration may stand at (x, z) (asked by Game "build").
static func decor_reason(x: float, z: float) -> String:
	return BuildRules.decor_reason(pieces, sites, x, z) if ON else ""


static func site_by_id(id: int) -> Dictionary:
	for s: Dictionary in sites:
		if int(s.id) == id:
			return s
	return {}


static func site_def(s: Dictionary) -> Dictionary:
	return BuildDefs.STRUCTS.get(String(s.get("t", "")), {})


static func site_done(s: Dictionary) -> bool:
	var d := site_def(s)
	return not d.is_empty() and int(s.get("w", 0)) >= int(d.work)


## 0 = marked-out site, 1 = frame going up, 2 = finished.
static func site_stage(s: Dictionary) -> int:
	if site_done(s):
		return 2
	return 1 if int(s.get("w", 0)) > 0 else 0


## How far the hammering may go with the materials that are on the site.
static func work_allowed(s: Dictionary) -> int:
	var d := site_def(s)
	if d.is_empty():
		return 0
	var need := int(d.wood) + int(d.stone)
	if need <= 0:
		return int(d.work)
	var have := mini(int(s.get("wood", 0)), int(d.wood)) + mini(int(s.get("stone", 0)), int(d.stone))
	return int(d.work) * have / need


static func count_done(type_id: String) -> int:
	var n := 0
	for s: Dictionary in sites:
		if String(s.t) == type_id and site_done(s):
			n += 1
	return n


# ------------------------------------------------------------------ what finished structures do
## Greenhouse: crops grow faster (used by Game._host_tick).
static func crop_speed() -> float:
	return BuildDefs.CROP_SPEED_WITH_GREENHOUSE if ON and count_done("greenhouse") > 0 else 1.0


## Stable / big chicken house: more room in a pen (used by Game "buy_animal").
static func pen_bonus(pen: String) -> int:
	if not ON:
		return 0
	if pen == "cow":
		return BuildDefs.PEN_BONUS * mini(count_done("stable"), 2)
	if pen == "chicken":
		return BuildDefs.PEN_BONUS * mini(count_done("coop"), 2)
	return 0


## Market stall: the Ranch Stand pays better (used by Game "sell").
static func shop_price(shop: String, base: float) -> float:
	if ON and shop == "stand" and count_done("stall") > 0:
		return maxf(base, BuildDefs.STAND_PRICE_WITH_STALL)
	return base


## Workshop shed: hammer blows count double.
static func hammer_power() -> int:
	return 2 if count_done("shed") > 0 else 1


## Carport: the cars (name -> position) that stand under a finished carport roof.
static func cars_under_roof(cars: Dictionary) -> Array:
	var out: Array = []
	for s: Dictionary in sites:
		if String(s.t) != "garage" or not site_done(s):
			continue
		var r := BuildRules.site_rect(s).grow(0.3)
		for vname: String in cars:
			var p: Vector3 = cars[vname]
			if r.has_point(Vector2(p.x, p.z)) and not out.has(vname):
				out.append(vname)
	return out


## Host, when a new day starts: cars under a carport get a full tank.
static func on_day_started() -> void:
	if not Game.multiplayer.is_server() or count_done("garage") <= 0:
		return
	var world := Game.get_tree().get_first_node_in_group("world")
	if world == null:
		return
	var cars := {}
	for c: Node in Game.get_tree().get_nodes_in_group("vehicles"):
		if c is Node3D:
			cars[String(c.name)] = (c as Node3D).global_position
	for vname: String in cars_under_roof(cars):
		for v: Dictionary in Game.vehicles:
			if String(v.name) == vname and float(v.get("fuel", 1.0)) < 0.999:
				v["fuel"] = 1.0
				Game._set_fuel_all(vname, 1.0)
				Game._announce("The carport kept the %s warm: full tank this morning." % String(Defs.VEHICLES.get(String(v.type), {}).get("name", "car")))


# ------------------------------------------------------------------ the first building job (task list, J)
static var _hint := Vector2.ZERO
static var _hint_stamp := -1


## A free spot for a workshop shed near the yard (looked for once, and again only when something was built).
static func shed_hint() -> Vector2:
	var stamp := pieces.size() + sites.size() * 1000
	if stamp == _hint_stamp:
		return _hint
	_hint_stamp = stamp
	var c := RanchSpots.YARD_C + Vector2(0.0, -16.0)
	_hint = c
	for ring in range(0, 14):
		for i in range(-ring, ring + 1):
			for j in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring:
					continue
				var gx := int(round(c.x / 1.5)) + i * 2
				var gz := int(round(c.y / 1.5)) + j * 2
				if BuildRules.can_place_site(pieces, sites, "shed", gx, gz, 0) == "" and not RanchSpots.on_path(float(gx) * 1.5, float(gz) * 1.5, 3.0):
					_hint = Vector2(float(gx) * 1.5, float(gz) * 1.5)
					return _hint
	return _hint


## Rows for the task list (scripts/ext/nav/nav_tasks.gd): "Build a workshop shed", with what to do next.
static func task_rows(group: String) -> Array:
	var done := count_done("shed") > 0
	var site := {}
	for s: Dictionary in sites:
		if String(s.t) == "shed" and not site_done(s):
			site = s
	var desc := "Press T, pick the workshop shed under Structures and mark it out on free ranch land"
	var pos := Vector2.ZERO
	if done:
		desc = "It stands: hammer blows count double now. More buildings and pieces under T"
		for s: Dictionary in sites:
			if String(s.t) == "shed" and site_done(s):
				pos = Vector2(BuildRules.site_x(s), BuildRules.site_z(s))
	elif not site.is_empty():
		var def := site_def(site)
		var lw := int(def.wood) - int(site.wood)
		var ls := int(def.stone) - int(site.stone)
		pos = Vector2(BuildRules.site_x(site), BuildRules.site_z(site))
		if lw + ls > 0:
			desc = "Bring %s to the site (E). Nailed It Hardware sells both" % _need_text(lw, ls)
		else:
			desc = "Hammer it up (E) - %d%% built. Friends make it faster" % int(100.0 * float(site.w) / float(def.work))
	else:
		pos = shed_hint()
	return [{"id": "build_shed", "group": group, "title": "Build a workshop shed", "desc": desc, "reward": "done once" if done else "", "pos": pos}]


# ------------------------------------------------------------------ money and materials
## "" when the ranch can pay for a piece, else the reason.
static func afford(type: int, look: int) -> String:
	var c := BuildDefs.cost(type, look)
	if Game.wallet < int(c.money):
		return "Not enough money (%s)." % Defs.money(int(c.money))
	var wood := int(Game.inventory.get("wood", 0))
	if wood < int(c.wood):
		return "Not enough wood: this takes %d, the ranch storage has %d. Nailed It Hardware sells it." % [int(c.wood), wood]
	var stone := int(Game.inventory.get("stone", 0))
	if stone < int(c.stone):
		return "Not enough stone: this takes %d, the ranch storage has %d. Nailed It Hardware sells it." % [int(c.stone), stone]
	return ""


static func _pay(c: Dictionary, back: bool) -> void:
	var sgn := 1 if back else -1
	Game.wallet += sgn * int(c.get("money", 0))
	for item: String in ["wood", "stone"]:
		var n := int(c.get(item, 0))
		if n > 0:
			Game.inventory[item] = maxi(0, int(Game.inventory.get(item, 0)) + sgn * n)
	Game._mark("econ")


# ------------------------------------------------------------------ change lists
## Host: tell this PC's picture and every friend what changed.
static func _send(ops: Array, with_sites: bool = false) -> void:
	if ops.is_empty() and not with_sites:
		return
	var sl: Variant = _sites_packed() if with_sites else null
	if Net.is_online():
		Game._sync_build_ops.rpc(ops, sl)
	_show(ops, with_sites)


static func _show(ops: Array, sites_changed: bool) -> void:
	if hub != null and is_instance_valid(hub):
		hub.on_changed(ops, sites_changed)
	if FarmExt.ON and (sites_changed or ops.has(OP_WORK)):   # --- farm seat --- a finished house becomes a home for animals
		FarmExt.on_build_changed()


## A friend's PC: the host's change list arrives (through Game._sync_build_ops).
static func net_ops(ops: Variant, site_list: Variant) -> void:
	if Game.multiplayer.is_server():
		return
	var clean: Array = []
	if ops is Array and (ops as Array).size() <= 4096 and (ops as Array).size() % 2 == 0:
		var a: Array = ops
		for i in range(0, a.size(), 2):
			if typeof(a[i]) != TYPE_INT or typeof(a[i + 1]) != TYPE_INT:
				continue
			if _apply_op(int(a[i]), int(a[i + 1])):
				clean.append(int(a[i]))
				clean.append(int(a[i + 1]))
	var sc := false
	if site_list is Array:
		sites = _read_sites(site_list)
		sc = true
	_show(clean, sc)


static func _apply_op(code: int, v: int) -> bool:
	match code:
		OP_SET:
			var k := BuildRules.packed_key(v)
			var pv := BuildRules.packed_val(v)
			if not _piece_ok(k, pv) or (not pieces.has(k) and pieces.size() >= BuildDefs.MAX_PIECES):
				return false
			pieces[k] = pv
		OP_DEL:
			pieces.erase(v)
			open.erase(v)
		OP_OPEN:
			if not pieces.has(v):
				return false
			open[v] = true
		OP_SHUT:
			open.erase(v)
		OP_WORK:
			var s := site_by_id(v >> 20)
			if s.is_empty():
				return false
			s["w"] = clampi(v & 0xFFFFF, 0, 100000)
		OP_MATS:
			var s2 := site_by_id(v >> 40)
			if s2.is_empty():
				return false
			s2["wood"] = clampi((v >> 20) & 0xFFFFF, 0, 100000)
			s2["stone"] = clampi(v & 0xFFFFF, 0, 100000)
		OP_WELL:
			well_day = clampi(v >> 8, -1, 1 << 30)
			well_used = clampi(v & 255, 0, 99)
		_:
			return false
	return true


## A piece number from the network or a save: a known type in a slot class it may sit in.
static func _piece_ok(k: int, v: int) -> bool:
	var t := BuildRules.v_type(v)
	if k < 0 or k > BuildRules.KEY_MASK or not BuildDefs.is_piece(t):
		return false
	return BuildRules.cls_ok(t, BuildRules.k_cls(k)) and BuildRules.k_l(k) <= BuildRules.max_level(t) and BuildRules.v_paint(v) < BuildDefs.PAINTS.size() and BuildRules.v_look(v) < BuildDefs.LOOKS.size()


static func _sites_packed() -> Array:
	var out: Array = []
	for s: Dictionary in sites:
		out.append([int(s.id), BuildDefs.struct_index(String(s.t)), int(s.gx), int(s.gz), int(s.r), int(s.w), int(s.wood), int(s.stone)])
	return out


static func _read_sites(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for e: Variant in (v as Array):
		if out.size() >= BuildDefs.MAX_SITES:
			break
		if not (e is Array) or (e as Array).size() < 8:
			continue
		var ok := true
		for x: Variant in (e as Array):
			if typeof(x) != TYPE_INT and typeof(x) != TYPE_FLOAT:
				ok = false
		var tid := BuildDefs.struct_id(int(e[1])) if ok else ""
		if tid == "" or int(e[0]) < 1 or int(e[0]) > 4000:
			continue
		out.append({"id": int(e[0]), "t": tid, "gx": clampi(int(e[2]), -4000, 4000), "gz": clampi(int(e[3]), -4000, 4000), "r": int(e[4]) & 3,
			"w": clampi(int(e[5]), 0, int(BuildDefs.STRUCTS[tid].work)), "wood": clampi(int(e[6]), 0, int(BuildDefs.STRUCTS[tid].wood)),
			"stone": clampi(int(e[7]), 0, int(BuildDefs.STRUCTS[tid].stone))})
	return out


# ------------------------------------------------------------------ requests (host only)
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"build_put":
			_put(peer, args)
		"build_take":
			_take(peer, Game._int_arg(args, 0, 0, BuildRules.KEY_MASK))
		"build_fence":
			_fence(peer, args)
		"build_door":
			var k := Game._int_arg(args, 0, 0, BuildRules.KEY_MASK)
			if k >= 0 and pieces.has(k) and BuildDefs.opens(BuildRules.v_type(int(pieces[k]))):
				if not in_reach(peer, BuildRules.slot_pos(k) + Vector3(0, 1.0, 0), REACH_DOOR):
					return true
				if open.has(k):
					open.erase(k)
					_send([OP_SHUT, k])
				else:
					open[k] = true
					_send([OP_OPEN, k])
		"build_paint":
			var k := Game._int_arg(args, 0, 0, BuildRules.KEY_MASK)
			var paint := Game._int_arg(args, 1, 0, BuildDefs.PAINTS.size() - 1)
			if k >= 0 and paint >= 0 and pieces.has(k):
				if not in_reach(peer, BuildRules.slot_pos(k), REACH_PUT):
					_say(peer, "Too far away - walk closer.")
					return true
				var v := int(pieces[k])
				var nv := BuildRules.val(BuildRules.v_type(v), BuildRules.v_rot(v), BuildRules.v_look(v), paint)
				if nv != v:
					pieces[k] = nv
					_send([OP_SET, BuildRules.pack(k, nv)])
		"build_site":
			_site(peer, args)
		"build_bring":
			_bring(peer, Game._int_arg(args, 0, 1, 4000))
		"build_hit":
			_hit(peer, Game._int_arg(args, 0, 1, 4000))
		"build_unsite":
			_unsite(peer, Game._int_arg(args, 0, 1, 4000))
		"build_well":
			_well(peer, Game._int_arg(args, 0, 1, 4000))
	return true   # every build_ word is ours; unknown ones are ignored


static func _put(peer: int, args: Array) -> void:
	var type := Game._int_arg(args, 0, 1, 31)
	var cls := Game._int_arg(args, 1, 0, 4)
	var l := Game._int_arg(args, 2, 0, 3)
	var ix := Game._int_arg(args, 3, -BuildDefs.IX_OFF + 2, BuildDefs.IX_OFF - 2)
	var iz := Game._int_arg(args, 4, -BuildDefs.IX_OFF + 2, BuildDefs.IX_OFF - 2)
	var rot := Game._int_arg(args, 5, 0, 3)
	var look := Game._int_arg(args, 6, 0, BuildDefs.LOOKS.size() - 1)
	var paint := Game._int_arg(args, 7, 0, BuildDefs.PAINTS.size() - 1)
	if type < 1 or cls < 0 or l < 0 or ix < -BuildDefs.IX_OFF + 2 or iz < -BuildDefs.IX_OFF + 2 or rot < 0 or look < 0 or paint < 0:
		return
	if not BuildDefs.is_piece(type):
		return
	if not BuildDefs.has_looks(type):
		look = 0
	var k := BuildRules.key(cls, l, ix, iz)
	var why := BuildRules.can_place(pieces, sites, type, cls, l, ix, iz)
	if why == "" and not in_reach(peer, BuildRules.slot_pos(k), REACH_PUT):
		why = "Too far away - walk closer."
	if why == "":
		why = BuildWorld.piece_reason(type, k, rot, peer_node(peer))
	if why == "":
		why = afford(type, look)
	if why != "":
		_say(peer, why)
		return
	_pay(BuildDefs.cost(type, look), false)
	var v := BuildRules.val(type, rot, look, paint)
	pieces[k] = v
	_send([OP_SET, BuildRules.pack(k, v)])


static func _take(peer: int, k: int) -> void:
	if k < 0 or not pieces.has(k):
		return
	var why := BuildRules.can_remove(pieces, k)
	if why == "" and not in_reach(peer, BuildRules.slot_pos(k), REACH_PUT):
		why = "Too far away - walk closer."
	if why != "":
		_say(peer, why)
		return
	var v := int(pieces[k])
	var back := BuildDefs.refund(BuildRules.v_type(v), BuildRules.v_look(v))
	pieces.erase(k)
	open.erase(k)
	_pay(back, true)
	_say(peer, "Taken down. Back in the ranch storage: %s." % BuildDefs.cost_text(back))
	_send([OP_DEL, k])


static func _fence(peer: int, args: Array) -> void:
	var lim := BuildDefs.IX_OFF - 2
	var ax := Game._int_arg(args, 0, -lim, lim)
	var az := Game._int_arg(args, 1, -lim, lim)
	var bx := Game._int_arg(args, 2, -lim, lim)
	var bz := Game._int_arg(args, 3, -lim, lim)
	if ax < -lim or az < -lim or bx < -lim or bz < -lim:
		return
	var path := BuildRules.fence_path(ax, az, bx, bz)
	if path.is_empty():
		return
	if path.size() > BuildDefs.MAX_FENCE_RUN:
		_say(peer, "That line is too long - draw it in pieces of up to %d." % BuildDefs.MAX_FENCE_RUN)
		return
	if not in_reach(peer, Vector3(float(bx) * BuildDefs.CELL, BuildRules.base_y(), float(bz) * BuildDefs.CELL), REACH_FENCE):
		_say(peer, "Too far away - walk closer.")
		return
	var ops: Array = []
	var why := ""
	for e: Array in path:
		var k := BuildRules.key(int(e[0]), 0, int(e[1]), int(e[2]))
		if pieces.has(k):
			continue      # the line simply runs on past what already stands there
		var r := BuildRules.can_place(pieces, sites, BuildDefs.FENCE, int(e[0]), 0, int(e[1]), int(e[2]))
		if r == "":
			r = BuildWorld.piece_reason(BuildDefs.FENCE, k, 0, peer_node(peer))
		if r == "":
			r = afford(BuildDefs.FENCE, 0)
		if r != "":
			why = r
			if r.begins_with("Not enough") or r.begins_with("The ranch is full"):
				break
			continue
		_pay(BuildDefs.cost(BuildDefs.FENCE, 0), false)
		var v := BuildRules.val(BuildDefs.FENCE, 0, 0, 0)
		pieces[k] = v
		ops.append(OP_SET)
		ops.append(BuildRules.pack(k, v))
	if why != "":
		_say(peer, ("%d fence pieces built. " % (ops.size() / 2) if not ops.is_empty() else "") + why)
	_send(ops)


static func _site(peer: int, args: Array) -> void:
	var ti := Game._int_arg(args, 0, 0, BuildDefs.STRUCT_ORDER.size() - 1)
	var gx := Game._int_arg(args, 1, -4000, 4000)
	var gz := Game._int_arg(args, 2, -4000, 4000)
	var rot := Game._int_arg(args, 3, 0, 3)
	if ti < 0 or gx < -4000 or gz < -4000 or rot < 0:
		return
	var tid := BuildDefs.struct_id(ti)
	var def: Dictionary = BuildDefs.STRUCTS[tid]
	var why := BuildRules.can_place_site(pieces, sites, tid, gx, gz, rot)
	var sx := float(gx) * 1.5
	var sz := float(gz) * 1.5
	if why == "" and not in_reach(peer, Vector3(sx, MapBuilder.height(sx, sz), sz), REACH_SITE):
		why = "Too far away - walk closer."
	if why == "":
		why = BuildWorld.site_reason(tid, gx, gz, rot, peer_node(peer))
	if why == "" and Game.wallet < int(def.plan):
		why = "Not enough money to mark out the %s (%s)." % [String(def.name).to_lower(), Defs.money(int(def.plan))]
	if why != "":
		_say(peer, why)
		return
	Game.wallet -= int(def.plan)
	Game._mark("econ")
	sites.append({"id": next_site, "t": tid, "gx": gx, "gz": gz, "r": rot, "w": 0, "wood": 0, "stone": 0})
	next_site += 1
	_say(peer, "%s marked out. Bring %d wood and %d stone (E at the site), then hammer." % [String(def.name), int(def.wood), int(def.stone)])
	_send([], true)


static func _bring(peer: int, id: int) -> void:
	var s := site_by_id(id)
	if s.is_empty() or site_done(s) or not near_site(peer, s):
		return
	var def := site_def(s)
	var moved := 0
	for item: String in ["wood", "stone"]:
		var want := int(def[item]) - int(s[item])
		if ItemsExt.ON and want > 0:   # --- items seat --- piles lying within 30 m of the site feed it first (then the storage, as before)
			var from_piles := ItemsExt.consume_near(_site_pos(s), item, want, 30.0)
			s[item] = int(s[item]) + from_piles
			moved += from_piles
			want -= from_piles
		var n := mini(want, int(Game.inventory.get(item, 0)))
		if n > 0:
			Game.inventory[item] = int(Game.inventory[item]) - n
			s[item] = int(s[item]) + n
			moved += n
	if moved <= 0:
		var lw := int(def.wood) - int(s.wood)
		var ls := int(def.stone) - int(s.stone)
		if lw + ls > 0:
			_say(peer, "The ranch storage has no %s left. Still needed here: %s. Nailed It Hardware sells both." % ["wood or stone" if lw > 0 and ls > 0 else ("wood" if lw > 0 else "stone"), _need_text(lw, ls)])
		return
	Game._mark("econ")
	_send([OP_MATS, (id << 40) | (int(s.wood) << 20) | int(s.stone)])


static func _need_text(wood: int, stone: int) -> String:
	var parts: Array[String] = []
	if wood > 0:
		parts.append("%d wood" % wood)
	if stone > 0:
		parts.append("%d stone" % stone)
	return " and ".join(parts)


static func _hit(peer: int, id: int) -> void:
	var s := site_by_id(id)
	if s.is_empty() or site_done(s) or not near_site(peer, s):
		return
	var now := Time.get_ticks_msec()
	if not _quiet and now - int(_hit_t.get(peer, -100000)) < HIT_MIN_MSEC:
		return
	var def := site_def(s)
	var cap := work_allowed(s)
	if int(s.w) >= cap:
		_say(peer, "Out of material here. Still needed: %s (E brings it from the ranch storage)." % _need_text(int(def.wood) - int(s.wood), int(def.stone) - int(s.stone)))
		return
	_hit_t[peer] = now
	s["w"] = mini(cap, int(s.w) + hammer_power())
	_send([OP_WORK, (id << 20) | int(s.w)])
	if site_done(s):
		Game._add_xp(15)
		Game._mark("econ")
		if not _quiet:
			Game._announce("The %s is finished! %s" % [String(def.name).to_lower(), String(def.does)])


static func _unsite(peer: int, id: int) -> void:
	var s := site_by_id(id)
	if s.is_empty():
		return
	if not in_reach(peer, _site_pos(s), REACH_SITE + site_reach(s)):
		_say(peer, "Too far away - walk closer.")
		return
	if FarmExt.ON and FarmExt.unsite_reason(id) != "":   # --- farm seat --- animals live here
		_say(peer, FarmExt.unsite_reason(id))
		return
	var def := site_def(s)
	var back := {"money": int(def.plan) / 2, "wood": int(s.wood), "stone": int(s.stone)}
	sites.erase(s)
	_pay(back, true)
	_say(peer, "%s taken down. Back in the ranch storage: %s." % [String(def.name), BuildDefs.cost_text(back)])
	_send([], true)


static func well_left() -> int:
	return BuildDefs.WELL_USES_PER_DAY - (well_used if well_day == Game.day else 0)


static func _well(peer: int, id: int) -> void:
	var s := site_by_id(id)
	if s.is_empty() or String(s.t) != "well" or not site_done(s) or not near_site(peer, s):
		return
	if well_day != Game.day:
		well_day = Game.day
		well_used = 0
	if well_used >= BuildDefs.WELL_USES_PER_DAY:
		_say(peer, "The stone well needs to fill up again - it is good for %d buckets a day." % BuildDefs.WELL_USES_PER_DAY)
		return
	var n := 0
	for i in Game.plots.size():
		var p: Dictionary = Game.plots[i]
		if String(p.get("c", "")) != "" and String(p.c) != "xmas_tree" and int(p.get("s", 0)) < 3 and not bool(p.get("w", false)):
			p["w"] = true
			Game._mark("plot", i)
			n += 1
	if n <= 0:
		_say(peer, "Nothing is thirsty right now.")
		return
	well_used += 1
	_send([OP_WELL, (well_day << 8) | well_used])     # every PC shows how many buckets are left
	Game._flush()                                    # and the wet plots go out now, not with the next batch
	_say(peer, "Water from the stone well: %d %s watered (%d of %d buckets left today)." % [n, "plot" if n == 1 else "plots", well_left(), BuildDefs.WELL_USES_PER_DAY])


# ------------------------------------------------------------------ whole state (late joiners, save file)
static func state() -> Dictionary:
	var p: Array = []
	for k: int in pieces:
		p.append(BuildRules.pack(k, int(pieces[k])))
	return {"v": STATE_V, "p": p, "o": open.keys(), "s": _sites_packed(), "n": next_site, "wd": well_day, "wu": well_used}


## Take a state from a save file or from the host. {} = a brand-new game (or a save from before building).
static func apply_state(d: Dictionary) -> void:
	pieces = {}
	open = {}
	sites = []
	next_site = 1
	well_day = -1
	well_used = 0
	_hit_t = {}
	d = migrate(d)
	var pv: Variant = d.get("p")
	if pv is Array:
		for x: Variant in (pv as Array):
			if pieces.size() >= BuildDefs.MAX_PIECES:
				break
			if typeof(x) != TYPE_INT and typeof(x) != TYPE_FLOAT:
				continue
			var n := int(x)
			var k := BuildRules.packed_key(n)
			var v := BuildRules.packed_val(n)
			if n >= 0 and _piece_ok(k, v):
				pieces[k] = v
	sites = _read_sites(d.get("s"))
	for s: Dictionary in sites:
		next_site = maxi(next_site, int(s.id) + 1)
	next_site = maxi(next_site, clampi(int(d.get("n", 1)) if (d.get("n") is int or d.get("n") is float) else 1, 1, 4000))
	if Game.multiplayer.is_server():
		# a save file on the host: nothing may float, even after a hand edit or a change of the rules
		var gone := BuildRules.drop_floating(pieces)
		if not gone.is_empty():
			print("[build] %d pieces from the save had nothing under them and were left out" % gone.size())
	var ov: Variant = d.get("o")
	if ov is Array:
		for x: Variant in (ov as Array):
			if (typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) and pieces.has(int(x)) and BuildDefs.opens(BuildRules.v_type(int(pieces[int(x)]))):
				open[int(x)] = true
	if d.get("wd") is int or d.get("wd") is float:
		well_day = int(d.get("wd"))
		well_used = clampi(int(d.get("wu", 0)) if (d.get("wu") is int or d.get("wu") is float) else 0, 0, 99)
	if hub != null and is_instance_valid(hub):
		hub.rebuild_all()
	if FarmExt.ON:   # --- farm seat --- the houses of a loaded ranch
		FarmExt.on_build_changed()


## Saves from older versions of the building system are brought up to STATE_V here.
## Version 0 = a save from before building existed (no state at all): an empty ranch, nothing to convert.
static func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("v", 0)) if (d.get("v") is int or d.get("v") is float) else 0
	if v >= STATE_V:
		return d
	var out := d.duplicate()
	out["v"] = STATE_V
	return out


# ------------------------------------------------------------------ rule checks
static func selftest() -> Array:
	return BuildTests.run()


## `--shot ext_build...` lands here (see build/build_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await BuildShots.run(mode, main, player)
