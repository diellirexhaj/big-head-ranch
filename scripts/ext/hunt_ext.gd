class_name HuntExt
extends RefCounted
## Feature seat "hunt": game animals in the hunting grounds, the carcass that stays, butchering step by step
## (wild and farm animals), wolves and wild dogs in their signed zones, the butcher's buying door
## (docs/full/GAME_DESIGN.md, sections 8.5, 9 and 13).
## Files: scripts/ext/hunt/ - hunt_defs.gd (every rule and number), hunt_zones.gd (areas, signs, edge posts),
## hunt_game.gd (the animals: deer brain, the network, shots), hunt_pred.gd (the predators' brain),
## hunt_carcass.gd (the knife: cut lines, holding E), hunt_table.gd (butcher table, post, buying door),
## hunt_test.gd (the two-player check and the picture tour).
## Request names of this seat start with "hunt_"; picture tours with "ext_hunt".
## Items: quarters, hides, pelts, antlers and wrapped cuts are the items seat's physical items
## (ItemsExt.give / spawn / held / take_held / sell_from). While that seat is a stub they travel as today's
## crates ("goods:<item>:<qty>" in Game.carry, with their own models) and wait at the carcass or on the
## table until somebody's hands are free, so the whole chain can be played today.

## false = the game behaves exactly as if this feature did not exist.
const ON := true

## What walks the areas: deer, wolves, wild dogs always; boar and hare (SHOULDs) as soon as the art seat's
## models are in the build (HuntDefs.has_body) - the same on every PC.
const LIVE_SPECIES: Array[String] = ["deer", "wolf", "dog", "boar", "hare"]


static func lives(sp: String) -> bool:
	return LIVE_SPECIES.has(sp) and (not (sp in ["boar", "hare"]) or HuntDefs.has_body(sp))

const GameScript := preload("res://scripts/ext/hunt/hunt_game.gd")
const CarcassScript := preload("res://scripts/ext/hunt/hunt_carcass.gd")

## The hunting day the "gone" lists belong to (a new one begins at 05:00).
static var day := 0
## area id -> [slot, ...]: animals taken today.
static var gone: Dictionary = {}
## Carcass rows: {id, sp, x, y, z, yaw, st (HuntDefs.WHOLE / SKINNED / PARTS), m (lines done, a bit each),
## day, buck, q (quarters lying there), h (hide lying there), a (antlers lying there), by (hunter's name)}.
static var carcasses: Array = []
static var next_id := 1
## "Peaceful wildlife" (the host's switch): predators watch and follow but never lunge.
static var peace := false
## Host only, not saved: "key|line" -> [peer, time the knife was put to it].
static var _locks: Dictionary = {}
static var _entered: Dictionary = {}


# ------------------------------------------------------------------ what other seats call

## The wild area or hunting ground a spot lies in ("whitetail_meadows", "wolf_ridge" ...), "" outside
## every one. Any PC. Cheap.
static func zone_at(pos: Vector3) -> String:
	return HuntZones.zone_at(pos)


## The play screen's chip: {} outside every area, else {id, name, wild (true = predators), wind (where it
## comes from, "north-west")}.
static func zone_info(pos: Vector3) -> Dictionary:
	var z := HuntZones.zone_at(pos)
	if z == "":
		return {}
	return {"id": z, "name": HuntZones.label(z), "wild": HuntZones.is_wild(z), "wind": HuntDefs.wind_name(HuntDefs.wind_to(Game.day, Game.hour()))}


## Areas for the map screen: rows {id, name, wild, center (Vector2 x, z), radius}.
static func zones() -> Array:
	var out: Array = []
	for id: String in HuntZones.ORDER:
		if HuntZones.has_zone(id):
			var c := HuntZones.center(id)
			out.append({"id": id, "name": HuntZones.label(id), "wild": HuntZones.is_wild(id), "center": Vector2(c.x, c.z), "radius": HuntZones.radius(id)})
	return out


## Game animals left today in an area: {species: count}. Any PC.
static func herd_left(zone: String) -> Dictionary:
	var out := {}
	var herd: Dictionary = Defs.FULL_HERDS.get(HuntZones.herd_key(zone), {})
	var g := HuntGame.inst
	for sp: String in herd:
		if lives(sp):
			out[sp] = g.count(zone, sp) if g else HuntDefs.herd_count(sp, int(herd[sp]))
	return out


## The scenery animals (scripts/wildlife.gd): false when a group of this model would stand in an area where the
## hunt seat keeps that species itself (huntable deer in Whitetail Meadows and Bear Woods, the wolf pack on Wolf
## Ridge) - so nothing doubles up; foxes, horses and the ranch dogs are never touched. Any PC, same answer.
static func scenery_ok(model: String, at: Vector2) -> bool:
	var sp := ""
	if model in ["deer", "stag", "doe", "buck"]:
		sp = "deer"
	elif model == "wolf":
		sp = "wolf"
	elif model == "wild_dog":
		sp = "dog"
	if sp == "" or not lives(sp):
		return true
	var z := zone_at(Vector3(at.x, 0.0, at.y))
	return z == "" or not (Defs.FULL_HERDS.get(HuntZones.herd_key(z), {}) as Dictionary).has(sp)


## Farm seat: turn a farm animal into a carcass at the butcher post (8.5). Host only. The farm seat has
## already checked "Keeps" and removed the animal. Returns the carcass id, 0 when it could not be laid.
static func host_farm_carcass(species: String, pos: Vector3, yaw: float, peer: int = 0) -> int:
	if not HuntDefs.known(species) or HuntDefs.is_predator(species) or HuntDefs.cuts_per_quarter(species) <= 0:
		return 0
	return _add_carcass(species, pos, yaw, false, peer)


# ------------------------------------------------------------------ guns (scripts/ext/combat/gun_net.gd)
## The shooter's PC: the nearest game animal or predator on the ray, as [distance, animal number], or [].
static func ray_hit(from: Vector3, dir: Vector3, max_dist: float) -> Array:
	var g := HuntGame.inst
	return g.ray_hit(from, dir, max_dist) if g else []


## Host: a checked shot of a real gun landed on animal `ai` at `point`.
static func host_hit(peer: int, gun: String, ai: int, point: Vector3) -> void:
	var g := HuntGame.inst
	if g and GunDefs.is_gun(gun):
		g.host_shot(peer, gun, ai, point)


## Host: a real gun was fired (every accepted shot). Deer in earshot run; predators within 30 m back off
## for half a minute; a flare scares them 40 m around where it bursts for two minutes.
static func host_fired(_peer: int, gun: String, muzzle: Vector3, end: Vector3) -> void:
	var g := HuntGame.inst
	if g == null:
		return
	g.heard_shot(muzzle, HuntDefs.SHOT_SECS, HuntDefs.SHOT_M)
	if gun == "g_flare":
		g.scare(end, HuntDefs.FLARE_M, HuntDefs.FLARE_SECS)
		g.scare(muzzle, HuntDefs.FLARE_M, HuntDefs.FLARE_SECS)


## Host: somebody blew the air horn at `pos` (scripts/ext/combat/combat_net.gd).
static func host_horn(pos: Vector3) -> void:
	var g := HuntGame.inst
	if g:
		var n := g.scare(pos, HuntDefs.HORN_M, HuntDefs.HORN_SECS)
		if n > 0:
			print("[hunt] the horn sent %d predators running" % n)


# ------------------------------------------------------------------ carcasses
static func carcass(id: int) -> Dictionary:
	for row: Dictionary in carcasses:
		if int(row.id) == id:
			return row
	return {}


## What lies at a quartered carcass to be taken next: [item kind, "a quarter (3 left)"], or [].
static func next_part(row: Dictionary) -> Array:
	var sp := String(row.sp)
	if int(row.q) > 0:
		return [HuntDefs.quarter_kind(sp), "a quarter (%d left)" % int(row.q)]
	if int(row.h) > 0:
		return [HuntDefs.hide_of(sp), "the rolled %s" % ("pelt" if HuntDefs.is_predator(sp) else "hide")]
	if int(row.a) > 0:
		return ["antlers", "the antlers"]
	return []


static func _add_carcass(sp: String, pos: Vector3, yaw: float, buck: bool, peer: int) -> int:
	while carcasses.size() >= HuntDefs.MAX_CARCASSES:
		carcasses.pop_front()
	var id := next_id
	next_id += 1
	carcasses.append({"id": id, "sp": sp, "x": snappedf(pos.x, 0.01), "y": snappedf(pos.y, 0.01), "z": snappedf(pos.z, 0.01),
		"yaw": snappedf(yaw, 0.001), "st": HuntDefs.WHOLE, "m": 0, "day": Game.day, "buck": buck, "q": 0, "h": 0, "a": 0,
		"by": Net.player_name(peer) if peer > 0 and Net.players.has(peer) else ""})
	Game.ext_sync("hunt")
	return id


## Host (HuntGame): an animal fell to a shot. It is gone for today and its carcass lies where it fell.
static func host_fell(zone: String, slot: int, sp: String, pos: Vector3, yaw: float, buck: bool, peer: int) -> void:
	if not gone.has(zone):
		gone[zone] = []
	if not (gone[zone] as Array).has(slot):
		(gone[zone] as Array).append(slot)
	_add_carcass(sp, pos, yaw, buck, peer)
	StoryExt.note("hunted", sp, 1, peer)
	Game._toast_to(peer, "The %s lies where it fell. Walk up with the knife: hold E on the gold lines." % HuntDefs.label(sp).to_lower())
	print("[hunt] %d took a %s in %s (carcass %d)" % [peer, sp, zone, next_id - 1])


## The hunting day: it begins at 05:00, when the herds and packs are whole again.
static func hunting_day() -> int:
	return Game.day if Game.hour() >= HuntDefs.GAME_RETURN_HOUR else Game.day - 1


## Host, twice a second from HuntGame: a new hunting day brings the animals back; old carcasses go.
static func host_day_check() -> void:
	var d := hunting_day()
	if d == day:
		return
	day = d
	var changed := not gone.is_empty()
	gone = {}
	var keep: Array = []
	for row: Dictionary in carcasses:
		if Game.day - int(row.day) < HuntDefs.KEEP_DAYS + 1:
			keep.append(row)
		else:
			changed = true
	carcasses = keep
	if changed:
		Game.ext_sync("hunt")
	print("[hunt] a new hunting day (%d): herds and packs are whole again" % d)


# ------------------------------------------------------------------ hands (items seat, or today's crates)
## What a player holds: [kind, qty], or [].
static func held(peer: int) -> Array:
	var h := ItemsExt.held(peer)
	if h.size() >= 2 and not String(h[0]).contains(":"):
		return [String(h[0]), int(h[1])]
	var c := String(Game.carry.get(peer, ""))
	if c.begins_with("goods:"):
		var g := Defs.parse_goods(c)
		if String(g[0]) != "":
			return [String(g[0]), int(g[1])]
	return []


static func held_kind(peer: int) -> String:
	var h := held(peer)
	return String(h[0]) if not h.is_empty() else ""


static func _hands_free(peer: int) -> bool:
	return ItemsExt.held(peer).is_empty() and not Game.carry.has(peer)


## Host: hand an item to a player. True when they have it now.
static func _give(peer: int, kind: String, qty: int) -> bool:
	if ItemsExt.give(peer, kind, qty):
		return true
	if not _hands_free(peer) or not Defs.ITEMS.has(kind):
		return false
	Game._set_carry(peer, "goods:%s:%d" % [kind, qty])
	return true


## Host: take what a player holds out of their hands. [kind, qty], or [].
static func _take_held(peer: int) -> Array:
	var h := ItemsExt.take_held(peer)
	if h.size() >= 2:
		return [String(h[0]), int(h[1])]
	var mine := held(peer)
	if not mine.is_empty():
		Game._set_carry(peer, "")
	return mine


## Host: a lunge knocked this player over: what they hold is set down where they stand (the items seat's
## job; while it is a stub the thing stays in their hands, so nothing is ever lost).
static func host_drop_held(peer: int, pos: Vector3) -> void:
	var h := ItemsExt.held(peer)
	if h.size() >= 2:
		var t := ItemsExt.take_held(peer)
		if t.size() >= 2 and ItemsExt.spawn(String(t[0]), int(t[1]), pos, 0.0, int(t[2]) if t.size() > 2 else 0) == 0:
			ItemsExt.give(peer, String(t[0]), int(t[1]), int(t[2]) if t.size() > 2 else 0)


## Lit lanterns and lamp posts within r of c (placed lantern items, the build menu's lantern posts): the
## places predators keep 10 m away from.
static func lights_in(c: Vector3, r: float) -> Array:
	var out: Array = []
	for b: Variant in Game.buildings:
		if b is Dictionary and String((b as Dictionary).get("type", "")) in ["lantern", "light_pole"]:
			var p := Vector3(float(b.get("x", 0.0)), 0.0, float(b.get("z", 0.0)))
			if Vector2(p.x - c.x, p.z - c.z).length() < r:
				out.append(p)
	for p: Variant in lantern_spots:
		if p is Vector3 and Vector2((p as Vector3).x - c.x, (p as Vector3).z - c.z).length() < r:
			out.append(p)
	return out


## Lit lanterns the items seat (or a test) reports: world positions. See lights_in().
static var lantern_spots: Array = []


## The model a hunt item is carried and shown as (scripts/props.gd asks before it makes a crate).
static func goods_visual(item: String) -> Node3D:
	var file := ""
	if HuntDefs.quarter_species(item) != "":
		file = "quarter"
	elif item.begins_with("hide_"):
		file = "hide_roll"
	elif item.begins_with("pelt_"):
		file = "pelt_roll"
	elif item == "antlers":
		file = "antlers"
	elif item.begins_with("meat_") or item.begins_with("smoked_"):
		file = "parcel_crate"
	elif item.begins_with("bird_") or item == "dressed_hare":
		file = "parcel"
	if file == "":
		return null
	var m := Props.load_model(HuntDefs.DIR + file + ".glb", 1.0, 0.0)
	if m == null:
		return null
	var root := Node3D.new()
	root.add_child(m)
	if file == "quarter":
		m.rotation.y = PI * 0.5       # carried across the arms
	return root


## What The Honest Cut would buy from this player right now: hands, backpack and the crates of every ranch
## vehicle parked at the buying door. {kind: qty}. Any PC (the prompt shows the sum, the host sells).
static func sellables(peer: int) -> Dictionary:
	var out := {}
	var h := held(peer)
	if not h.is_empty() and HuntDefs.butcher_price(String(h[0])) > 0:
		out[String(h[0])] = int(h[1])
	for b: Variant in Game.backpack_items(peer):
		# the items seat's backpack words ("item:meat_venison:8") and today's crates ("goods:...")
		var bs := String(b)
		var kind := ""
		var n := 0
		if bs.begins_with("item:"):
			var it := ItemsDefs.from_carry(bs)
			if not it.is_empty():
				kind = String(it[0])
				n = int(it[1])
		else:
			var g := Defs.parse_goods(bs)
			kind = String(g[0])
			n = int(g[1])
		if kind != "" and HuntDefs.butcher_price(kind) > 0:
			out[kind] = int(out.get(kind, 0)) + n
	var d := HuntTable.door()
	if d == Vector3.INF:
		return out
	for vv: Variant in Game.vehicles:
		var vname := String((vv as Dictionary).get("name", ""))
		var vn := Game._vehicle_node(vname)
		if vn == null or vn.global_position.distance_to(d) > HuntTable.DOOR_VEHICLE_M:
			continue
		for b: Variant in Game.goods.get(vname, []):
			var g := Defs.parse_goods(String(b))
			if String(g[0]) != "" and HuntDefs.butcher_price(String(g[0])) > 0:
				out[String(g[0])] = int(out.get(String(g[0]), 0)) + int(g[1])
		for row: Variant in ItemsExt.load_of(vname):
			if row is Array and (row as Array).size() >= 2 and HuntDefs.butcher_price(String(row[0])) > 0:
				out[String(row[0])] = int(out.get(String(row[0]), 0)) + int(row[1])
	return out


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)

static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	var out: Array = []
	for id: String in HuntZones.ORDER:
		if HuntZones.has_zone(id):
			var c := HuntZones.center(id)
			out.append([HuntZones.label(id), Vector2(c.x, c.z), "poi"])
	return out


## For any map screen (the play UI's map view): where carcasses lie, rows {pos: Vector2 (x, z), name, stage}
## ("Deer carcass", "skinned", ...). Any PC; cheap (at most HuntDefs.MAX_CARCASSES rows).
static func map_marks() -> Array:
	var out: Array = []
	for row: Dictionary in carcasses:
		var st := int(row.st)
		out.append({"pos": Vector2(float(row.x), float(row.z)), "name": "%s carcass" % HuntDefs.label(String(row.sp)),
			"stage": "whole" if st == HuntDefs.WHOLE else ("skinned" if st == HuntDefs.SKINNED else "quartered")})
	return out


## The map screen (scripts/map_screen.gd): every area shaded with a dashed edge and its sign (a paw for a wild
## area, antlers for a hunting ground), and a small marker where a carcass lies. Drawn only while the map is open.
static func draw_map(c: CanvasItem, to_map: Callable, k: float) -> void:
	var ink := Color("#3b2a20")
	var paper := Color("#f6ecda")
	for z: Dictionary in zones():
		var wild := bool(z.wild)
		var fill := Color(0.62, 0.36, 0.22, 0.13) if wild else Color(0.36, 0.48, 0.30, 0.13)
		var edge := Color(0.55, 0.30, 0.18, 0.8) if wild else Color(0.28, 0.40, 0.24, 0.8)
		var pts := PackedVector2Array()
		var poly: Variant = HuntZones._plan.get(String(z.id), {}).get("poly") if HuntZones._plan_on() else null
		if poly is PackedVector2Array:
			for q: Vector2 in poly:
				pts.append(to_map.call(q))
		else:
			var cc: Vector2 = z.center
			for i in 40:
				var a := TAU * float(i) / 40.0
				pts.append(to_map.call(cc + Vector2(sin(a), cos(a)) * float(z.radius)))
		if pts.size() < 3:
			continue
		c.draw_colored_polygon(pts, fill)
		var w := maxf(1.2, 0.3 * k)
		for i in pts.size():
			c.draw_dashed_line(pts[i], pts[(i + 1) % pts.size()], edge, w, maxf(4.0, 2.5 * k))
		var m: Vector2 = to_map.call(z.center)
		c.draw_circle(m, 11.0, paper)
		c.draw_arc(m, 11.0, 0.0, TAU, 24, edge, 1.5, true)
		if wild:
			c.draw_circle(m + Vector2(0, 2.5), 3.6, ink)
			for i in 4:
				var a := -PI * 0.5 + (float(i) - 1.5) * 0.55
				c.draw_circle(m + Vector2(cos(a), sin(a)) * 6.0 + Vector2(0, 2.5), 1.8, ink)
		else:
			for sgn: float in [-1.0, 1.0]:
				c.draw_line(m + Vector2(sgn * 1.0, 5.0), m + Vector2(sgn * 4.5, -4.0), ink, 1.6, true)
				c.draw_line(m + Vector2(sgn * 2.5, 1.0), m + Vector2(sgn * 6.5, 0.5), ink, 1.4, true)
	for row: Dictionary in carcasses:
		var cm: Vector2 = to_map.call(Vector2(float(row.x), float(row.z)))
		c.draw_circle(cm, 5.5, paper)
		c.draw_circle(cm, 4.0, Color("#9a7a52"))
		c.draw_arc(cm, 5.5, 0.0, TAU, 16, ink, 1.4, true)


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	HuntZones.ensure_spots()
	_register_kinds()
	HuntZones.build(root)
	HuntTable.build(root)
	var g: Node3D = GameScript.new()
	g.name = "HuntGame"
	root.add_child(g)
	var c: Node3D = CarcassScript.new()
	c.name = "HuntCarcass"
	root.add_child(c)


## Tell the items seat what our things are (18.4: size, pile, slot, name, model).
static func _register_kinds() -> void:
	var icon := "res://assets/icons/full/"
	for sp: String in HuntDefs.SPECIES:
		if HuntDefs.cuts_per_quarter(sp) > 0:
			# the items seat's quarter model (lies along X like every item of that seat)
			ItemsExt.register_kind(HuntDefs.quarter_kind(sp), {"size": "hand", "pile": 4, "slot": 1, "name": "%s quarter" % HuntDefs.label(sp),
				"plural": "%s quarters" % HuntDefs.label(sp).to_lower(), "model": "quarter", "unit": Vector3(0.6, 0.25, 0.36), "lay": {"nx": 2, "nz": 2, "wild": 0.3},
				"icon": icon + "quarter.png"})
	for id: String in Defs.ITEMS:
		var kind := String(Defs.ITEMS[id].kind)
		if kind == "hide" and id != "antlers":
			var pelt := id.begins_with("pelt_")
			var roll := "pelt_roll.glb" if pelt else "hide_roll.glb"
			if id in ["pelt_dog", "pelt_hare"] and ResourceLoader.exists(HuntDefs.DIR + id + "_roll.glb"):
				roll = id + "_roll.glb"      # the art seat's own rolls for the dog and the hare
			ItemsExt.register_kind(id, {"size": "hand", "pile": 6, "slot": 3, "name": String(Defs.ITEMS[id].name),
				"model": HuntDefs.DIR + roll, "unit": Vector3(0.6, 0.26, 0.25), "lay": {"nz": 2},
				"icon": icon + ("pelt.png" if pelt else "hide.png")})
		elif kind == "meat" and (id.begins_with("meat_") or id.begins_with("smoked_") or id.begins_with("bird_") or id == "dressed_hare"):
			ItemsExt.register_kind(id, {"size": "small", "pile": 12, "slot": 12, "stack": 12, "hand": 12, "name": String(Defs.ITEMS[id].name),
				"model": HuntDefs.DIR + ("hare_dressed.glb" if id == "dressed_hare" and ResourceLoader.exists(HuntDefs.DIR + "hare_dressed.glb") else "parcel.glb"), "unit": Vector3(0.25, 0.11, 0.17), "icon": icon + "meat_parcel.png"})
	ItemsExt.register_kind("antlers", {"size": "small", "pile": 4, "slot": 4, "stack": 4, "hand": 4, "name": "Antlers", "model": HuntDefs.DIR + "antlers.glb", "icon": icon + "antlers.png"})
	# 9.2: a carcass you drag, carry as two or load on a pickup (2 slots); set down, it is a carcass again
	for sp: String in HuntDefs.SPECIES:
		var wrap := String(HuntDefs.look(sp).wrap)
		ItemsExt.register_kind(HuntDefs.carcass_kind(sp), {"size": "heavy", "pile": 1, "slots": 2, "counted": false,
			"name": "%s carcass" % HuntDefs.label(sp), "plural": "%s carcasses" % HuntDefs.label(sp).to_lower(),
			"model": HuntDefs.DIR + wrap + ".glb", "unit": HuntCarcass.WRAP_SIZE.get(wrap, Vector3(0.6, 0.45, 1.5)), "icon": icon + "hide.png"})


static func _piece_pos(key: String) -> Vector3:
	if key.begins_with("c:"):
		var row := carcass(int(key.substr(2)))
		return Vector3(float(row.x), float(row.y), float(row.z)) if not row.is_empty() else Vector3.INF
	if key.begins_with("t:"):
		var sp := HuntTable.spot(int(key.substr(2)))
		return sp[0] if not sp.is_empty() else Vector3.INF
	return Vector3.INF


## Lines of a piece and the bit mask of those done: [count, mask], [0, 0] when it has no knife work.
static func _piece_lines(key: String) -> Array:
	if key.begins_with("c:"):
		var row := carcass(int(key.substr(2)))
		if row.is_empty():
			return [0, 0]
		return [HuntDefs.lines_of(String(row.sp), int(row.st)), int(row.m)]
	if key.begins_with("t:") and key.substr(2).is_valid_int():
		var ti := int(key.substr(2))
		if ti >= 0 and ti < HuntTable.tables.size():
			var t: Dictionary = HuntTable.tables[ti]
			return [HuntDefs.cuts_per_quarter(String(t.sp)) if String(t.sp) != "" else 0, int(t.m)]
	return [0, 0]


static func _near(peer: int, pos: Vector3, reach: float) -> bool:
	var pn := Game._player_node(peer) as Player
	return pn != null and pos != Vector3.INF and pn.state == "walk" and pn.seat_vehicle == null and pn.global_position.distance_to(pos) <= reach


static func _fx_cut(peer: int, key: String, line: int, on: bool) -> void:
	var c := HuntCarcass.inst
	if c == null:
		return
	for id in Net.targets():
		if id != peer:
			c.cut_fx.rpc_id(id, peer, key, line, on)
	if peer != Net.my_id():
		c.cut_fx(peer, key, line, on)


static func _unlock(peer: int) -> void:
	for k: String in _locks.keys():
		if int(_locks[k][0]) == peer:
			_locks.erase(k)


## Host: a finished line. The stage moves on when it was the last one.
static func _line_done(peer: int, key: String, line: int, clean: bool) -> void:
	if clean:
		Game._add_xp(HuntDefs.CLEAN_XP)
		Game._mark("econ")
	if key.begins_with("t:"):
		var t: Dictionary = HuntTable.tables[int(key.substr(2))]
		var tsp := String(t.sp)
		t.m = int(t.m) | (1 << line)
		t.meat = HuntDefs.meat_of(tsp)
		t.out = mini(int(t.out) + 1, HuntDefs.TABLE_MAX_PARCELS)
		StoryExt.note("cut", tsp, 1, peer)
		if int(t.m) == HuntDefs.full_mask(HuntDefs.cuts_per_quarter(tsp)):
			t.sp = ""
			t.m = 0
			Game._toast_to(peer, "That quarter is wrapped: %d cuts on the table. Lay the next quarter, or press E to pack them." % int(t.out))
		Game.ext_sync("hunt")
		return
	var row := carcass(int(key.substr(2)))
	var sp := String(row.sp)
	var st := int(row.st)
	row.m = int(row.m) | (1 << line)
	if int(row.m) == HuntDefs.full_mask(HuntDefs.lines_of(sp, st)):
		var at := Vector3(float(row.x), float(row.y), float(row.z))
		row.m = 0
		if st == HuntDefs.WHOLE:
			# skinned: the hide (or the pelt) is rolled up beside it
			var hide := HuntDefs.hide_of(sp)
			var quarters := HuntDefs.cuts_per_quarter(sp) > 0
			row.st = HuntDefs.SKINNED if quarters else HuntDefs.PARTS
			row.h = 0 if (hide == "" or ItemsExt.spawn(hide, 1, at + HuntDefs.forward(float(row.yaw)) * -1.0) > 0) else 1
			var dressed := String(HuntDefs.row(sp).get("bird", ""))
			if dressed != "" and not quarters:
				ItemsExt.spawn(dressed, 1, at + HuntDefs.forward(float(row.yaw)) * 0.8)      # the hare: one dressed hare
			StoryExt.note("skinned", sp, 1, peer)
			Game._toast_to(peer, "Skinned. Now quarter it: four more lines." if quarters else "Skinned: the pelt is rolled up. Press E to take it.")
		else:
			row.st = HuntDefs.PARTS
			var left := 0
			for i in 4:
				if ItemsExt.spawn(HuntDefs.quarter_kind(sp), 1, at + Vector3(0.4 * (i % 2) - 0.2, 0, 0.5 * (i / 2) - 0.25)) == 0:
					left += 1
			row.q = left
			row.a = 1 if bool(row.buck) and String(HuntDefs.row(sp).get("extra", "")) == "antlers" and ItemsExt.spawn("antlers", 1, at) == 0 else 0
			StoryExt.note("quartered", sp, 1, peer)
			Game._toast_to(peer, "Four quarters, tied and ready. Press E to pick one up and carry it to a butcher table.")
		_drop_if_empty(row)
	Game.ext_sync("hunt")


## The farm seat's script (full/farm offers meat_reason(id) and take_for_meat(id)); null-safe before it lands.
static func _farm() -> Script:
	return load("res://scripts/ext/farm_ext.gd") as Script


static func _farm_has(fn: String) -> bool:
	var sc := _farm()
	if sc == null:
		return false
	for m: Dictionary in sc.get_script_method_list():
		if String(m.get("name", "")) == fn:
			return true
	return false


## Host: the animal leaves the ranch for the butcher post (through the farm seat when it offers it).
static func _farm_take(arow: Dictionary) -> bool:
	if _farm_has("take_for_meat"):
		return not (_farm().call("take_for_meat", int(arow.get("id", 0))) as Dictionary).is_empty()
	Game.animals.erase(arow)
	Game._mark("animals")
	return true


static func _drop_if_empty(row: Dictionary) -> void:
	if int(row.st) == HuntDefs.PARTS and int(row.q) <= 0 and int(row.h) <= 0 and int(row.a) <= 0:
		carcasses.erase(row)


## Host, twice a second: a carcass item that was set down (or unloaded) lies there as a carcass again.
## Cheap: nothing happens unless the items changed.
static var _items_seq := -1


static func host_items_check() -> void:
	if ItemsExt.seq == _items_seq:
		return
	_items_seq = ItemsExt.seq
	for sp: String in HuntDefs.SPECIES:
		for id: int in (ItemsExt.by_kind.get(HuntDefs.carcass_kind(sp), {}) as Dictionary).keys():
			var r := ItemsExt.row_of(id)
			if r.is_empty() or String(r[ItemsExt.I_WHERE]) != "":
				continue
			var data := int(r[ItemsExt.I_DATA])
			var pos := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
			var yaw := float(r[ItemsExt.I_YAW]) + PI * 0.5      # the item lies along X, a carcass's head is +Z
			if not ItemsExt.remove(id):
				continue
			var cid := _add_carcass(sp, pos, yaw, data & 64 != 0, 0)
			var row := carcass(cid)
			if not row.is_empty():
				var st := clampi(data & 3, HuntDefs.WHOLE, HuntDefs.SKINNED)
				row.st = st
				row.m = ((data >> 2) & 15) & HuntDefs.full_mask(HuntDefs.lines_of(sp, st))
			Game.ext_sync("hunt")
	_items_seq = ItemsExt.seq


## Host only. Request names start with "hunt_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	match action:
		"hunt_cut_start":
			var key := Game._str_arg(args, 0)
			var line := Game._int_arg(args, 1, 0, 7)
			var pl := _piece_lines(key)
			_unlock(peer)
			if line < 0 or line >= int(pl[0]) or (int(pl[1]) >> line) & 1 == 1 or not _near(peer, _piece_pos(key), HuntDefs.CUT_REACH + 1.0):
				return true
			if not _hands_free(peer):
				return true
			var lk := "%s|%d" % [key, line]
			if _locks.has(lk) and int(_locks[lk][0]) != peer and now - float(_locks[lk][1]) < 3.0:
				Game._toast_to(peer, "%s is on that line. Take another one." % Net.player_name(int(_locks[lk][0])))
				return true
			_locks[lk] = [peer, now]
			_fx_cut(peer, key, line, true)
			return true
		"hunt_cut_stop":
			for k: String in _locks.keys():
				if int(_locks[k][0]) == peer:
					_fx_cut(peer, k.get_slice("|", 0), int(k.get_slice("|", 1)), false)
			_unlock(peer)
			return true
		"hunt_cut":
			var key := Game._str_arg(args, 0)
			var line := Game._int_arg(args, 1, 0, 7)
			var clean := args.size() > 2 and args[2] is bool and bool(args[2])
			var lk := "%s|%d" % [key, line]
			var pl := _piece_lines(key)
			var mine: bool = _locks.has(lk) and int(_locks[lk][0]) == peer
			var secs: float = now - float(_locks[lk][1]) if mine else 0.0
			_unlock(peer)
			if not mine or line < 0 or line >= int(pl[0]) or (int(pl[1]) >> line) & 1 == 1:
				return true
			if secs < HuntDefs.CUT_MIN_SECS or not _near(peer, _piece_pos(key), HuntDefs.CUT_REACH + 1.0) or not _hands_free(peer):
				print("[hunt] host refused a cut from %d (%.2f s)" % [peer, secs])
				_fx_cut(peer, key, line, false)
				return true
			_line_done(peer, key, line, clean and secs < HuntDefs.CUT_SECS + 0.4)
			return true
		"hunt_lift":
			# 9.2: X with empty hands: the carcass becomes a heavy item in the hands (drag it, two carry it, a pickup)
			var row := carcass(Game._int_arg(args, 0, 1, 1 << 30))
			if row.is_empty() or int(row.st) == HuntDefs.PARTS or not _hands_free(peer) \
					or not _near(peer, Vector3(float(row.x), float(row.y), float(row.z)), HuntDefs.CUT_REACH + 1.0):
				return true
			for k: String in _locks:
				if k.begins_with("c:%d|" % int(row.id)):
					Game._toast_to(peer, "%s is cutting it. Wait until the line is done." % Net.player_name(int(_locks[k][0])))
					return true
			var sp := String(row.sp)
			if ItemsExt.give(peer, HuntDefs.carcass_kind(sp), 1, HuntDefs.carcass_data(int(row.st), int(row.m), bool(row.buck))):
				carcasses.erase(row)
				Game.ext_sync("hunt")
				_items_seq = -1
				Game._toast_to(peer, "You drag the %s. X sets it down; E at a pickup loads it (2 slots); a friend can help carry it." % HuntDefs.label(sp).to_lower())
			return true
		"hunt_take":
			var row := carcass(Game._int_arg(args, 0, 1, 1 << 30))
			if row.is_empty() or int(row.st) != HuntDefs.PARTS or not _near(peer, Vector3(float(row.x), float(row.y), float(row.z)), HuntDefs.CUT_REACH + 1.0):
				return true
			var part := next_part(row)
			if part.is_empty():
				return true
			if not _give(peer, String(part[0]), 1):
				Game._toast_to(peer, "Your hands are full. Put it down first (X).")
				return true
			if int(row.q) > 0:
				row.q = int(row.q) - 1
			elif int(row.h) > 0:
				row.h = 0
			else:
				row.a = 0
			_drop_if_empty(row)
			Game.ext_sync("hunt")
			return true
		"hunt_table_put":
			var ti := Game._int_arg(args, 0, 0, HuntTable.tables.size() - 1)
			if ti < 0:
				return true
			var t: Dictionary = HuntTable.tables[ti]
			var sp := HuntDefs.quarter_species(held_kind(peer))
			var spot := HuntTable.spot(ti)
			if sp == "" or String(t.sp) != "" or spot.is_empty() or not _near(peer, spot[0], HuntDefs.CUT_REACH + 1.0):
				return true
			if int(t.out) > 0 and String(t.meat) != HuntDefs.meat_of(sp):
				Game._toast_to(peer, "Pack the wrapped cuts on the table first (E with empty hands).")
				return true
			if int(t.out) + HuntDefs.cuts_per_quarter(sp) > HuntDefs.TABLE_MAX_PARCELS:
				Game._toast_to(peer, "The table is full of wrapped cuts. Pack them into a crate first.")
				return true
			var took := _take_held(peer)
			if took.is_empty():
				return true
			if int(took[1]) > 1:
				_give(peer, String(took[0]), int(took[1]) - 1)
			t.sp = sp
			t.m = 0
			Game.ext_sync("hunt")
			return true
		"hunt_table_pack":
			var ti := Game._int_arg(args, 0, 0, HuntTable.tables.size() - 1)
			if ti < 0:
				return true
			var t: Dictionary = HuntTable.tables[ti]
			var spot := HuntTable.spot(ti)
			if int(t.out) <= 0 or spot.is_empty() or not _near(peer, spot[0], HuntDefs.CUT_REACH + 1.0):
				return true
			var n := mini(int(t.out), HuntTable.CRATE)
			if not _give(peer, String(t.meat), n):
				Game._toast_to(peer, "Your hands are full. Put it down first (X).")
				return true
			t.out = int(t.out) - n
			if int(t.out) <= 0:
				t.meat = ""
			Game.ext_sync("hunt")
			return true
		"hunt_sell":
			_sell(peer)
			return true
		"hunt_butcher":
			# the butcher post: a farm animal led there on the rope (the farm seat's at = "lead:<peer>")
			var aid := Game._int_arg(args, 0, 1, 1 << 30)
			var post := HuntTable.post()
			var arow: Dictionary = {}
			for x: Variant in Game.animals:
				if x is Dictionary and int((x as Dictionary).get("id", 0)) == aid:
					arow = x
			if arow.is_empty() or post.is_empty() or String(arow.get("at", "")) != "lead:%d" % peer or not _near(peer, post[0], HuntTable.POST_REACH + 2.0):
				return true
			var why := HuntTable.refusal(arow)
			if why == "" and _farm_has("meat_reason"):
				why = String(_farm().call("meat_reason", aid))
			if why != "":
				Game._toast_to(peer, why)
				return true
			var type := String(arow.type)
			var frow: Dictionary = Defs.FULL_ANIMALS[type]
			var nm := Game.cap_first(Game.animal_label(arow)) if Defs.ANIMALS.has(type) else "The animal"
			if frow.has("bird"):
				if not ItemsDefs.known(String(frow.bird)) and not Defs.ITEMS.has(String(frow.bird)):
					return true
				if not _give(peer, String(frow.bird), 1):
					Game._toast_to(peer, "Your hands are full. Put it down first (X).")
					return true
				_farm_take(arow)
				Game._toast_to(peer, "%s is plucked and dressed: one %s." % [nm, Defs.item_name(String(frow.bird)).to_lower()])
				return true
			if HuntTable.bed_taken():
				Game._toast_to(peer, "The straw bed is taken: finish the carcass lying there first.")
				return true
			if not _farm_take(arow):
				return true
			var fid := _add_carcass(type, (post[0] as Vector3) + Vector3(0, 0.1, 0), float(post[1]) + PI * 0.5, false, peer)
			if not carcass(fid).is_empty():
				carcass(fid)["aid"] = aid      # the remade animal keeps its own coat as a carcass
				Game.ext_sync("hunt")
			Game._toast_to(peer, "%s lies still on the straw. The knife now: hold E on the gold lines." % nm)
			print("[hunt] %d butchered the %s %d at the post" % [peer, type, aid])
			return true
		"hunt_entered":
			var z := Game._str_arg(args, 0)
			var pn := Game._player_node(peer)
			var ek := "%d|%s" % [peer, z]
			if pn and HuntZones.ZONES.has(z) and HuntZones.zone_at(pn.global_position) == z and now - float(_entered.get(ek, -1000.0)) > 60.0:
				_entered[ek] = now
				StoryExt.note("entered", z, 1, peer)
			return true
		"hunt_peace":
			# only the host may change the house rule
			var v := Game._int_arg(args, 0, 0, 1)
			if peer != 1 or v < 0:
				return true
			if peace != (v == 1):
				peace = v == 1
				Game.ext_sync("hunt")
				Game._announce("Peaceful wildlife is %s." % ("ON: wolves and wild dogs only watch" if peace else "OFF"))
			return true
	return false


## Host: The Honest Cut's buying door: everything they buy from the hands, the backpack and the ranch
## vehicles parked at the door goes at once, for the full price.
static func _sell(peer: int) -> void:
	var d := HuntTable.door()
	if not _near(peer, d, HuntTable.DOOR_REACH + 2.0):
		return
	var kinds := HuntDefs.butcher_kinds()
	var got := {}
	var h := held(peer)
	if not h.is_empty() and kinds.has(String(h[0])) and ItemsExt.held(peer).is_empty():
		Game._set_carry(peer, "")
		got[String(h[0])] = int(h[1])
	var bp := Game.backpack_items(peer)
	var changed_bp := false
	for i in range(bp.size() - 1, -1, -1):
		var g := Defs.parse_goods(String(bp[i]))
		if String(g[0]) != "" and kinds.has(String(g[0])):
			got[String(g[0])] = int(got.get(String(g[0]), 0)) + int(g[1])
			bp.remove_at(i)
			changed_bp = true
	if changed_bp:
		Game._send_backpack(peer)
	var first_vehicle := ""
	for vv: Variant in Game.vehicles:
		var vname := String((vv as Dictionary).get("name", ""))
		var vn := Game._vehicle_node(vname)
		if vn == null or vn.global_position.distance_to(d) > HuntTable.DOOR_VEHICLE_M:
			continue
		if first_vehicle == "":
			first_vehicle = vname
		var arr: Array = Game.goods.get(vname, [])
		var keep: Array = []
		for b: Variant in arr:
			var g := Defs.parse_goods(String(b))
			if String(g[0]) != "" and kinds.has(String(g[0])):
				got[String(g[0])] = int(got.get(String(g[0]), 0)) + int(g[1])
			else:
				keep.append(b)
		if keep.size() != arr.size():
			Game.goods[vname] = keep
			Game._broadcast_goods(vname)
	var from_items := ItemsExt.sell_from(peer, first_vehicle, kinds)
	for k: Variant in from_items:
		got[String(k)] = int(got.get(String(k), 0)) + int(from_items[k])
	if got.is_empty():
		Game._toast_to(peer, "The Honest Cut buys wrapped cuts, quarters, hides and pelts.")
		return
	var pay := HuntTable.sale_sum(got, Game.day)   # --- social seat --- the butcher's daily special counts
	Game.wallet += pay
	Game._add_xp(maxi(1, got.size() * 2))
	Game._mark("econ")
	for k: String in got:
		StoryExt.note("sold", k, int(got[k]), peer)
	Game._announce("%s sold %s to The Honest Cut for %s" % [Net.player_name(peer), HuntTable.sale_text(got), Defs.money(pay)])
	# --- social seat --- the paper receipt (orders package)
	if OrdersExt.ON:
		var units := {}
		for k2: String in got:
			units[k2] = HuntTable.unit_price(k2, Game.day)
		OrdersExt.receipt(peer, "The Honest Cut", got, pay, units, String(OrdersData.specials(Game.day).get("butcher", "")))
	print("[hunt] %d sold %s for %d" % [peer, str(got), pay])


## Saved and sent to late joiners.
static func state() -> Dictionary:
	var herds := {}
	for id: String in HuntZones.ORDER:
		var herd: Dictionary = Defs.FULL_HERDS.get(HuntZones.herd_key(id), {})
		var taken: Array = gone.get(id, [])
		var left := {}
		var slot := 0
		for sp: String in herd:
			if not lives(sp):
				continue
			var n := 0
			for i in HuntDefs.herd_count(sp, int(herd[sp])):
				if not taken.has(slot):
					n += 1
				slot += 1
			left[sp] = n
		herds[id] = left
	return {"v": 1, "day": day, "herds": herds, "gone": gone.duplicate(true), "carc": carcasses.duplicate(true), "next": next_id,
		"tables": HuntTable.tables.duplicate(true), "peace": peace}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	day = int(Game._num(d.get("day", 0), 0.0))
	peace = d.get("peace", false) is bool and bool(d.get("peace", false))
	next_id = clampi(int(Game._num(d.get("next", 1), 1.0)), 1, 1 << 30)
	gone = {}
	var gv: Variant = d.get("gone", {})
	if gv is Dictionary:
		for z: Variant in gv:
			if z is String and HuntZones.ZONES.has(z) and gv[z] is Array:
				var list: Array = []
				for s: Variant in gv[z]:
					if (s is int or s is float) and int(s) >= 0 and int(s) < 64 and not list.has(int(s)):
						list.append(int(s))
				gone[z] = list
	carcasses = []
	var cv: Variant = d.get("carc", [])
	if cv is Array:
		for r: Variant in cv:
			var row := _clean_carcass(r)
			if not row.is_empty() and carcasses.size() < HuntDefs.MAX_CARCASSES:
				carcasses.append(row)
				next_id = maxi(next_id, int(row.id) + 1)
	HuntTable.tables = HuntTable.clean(d.get("tables", []))
	_locks.clear()


## A carcass row from a save or the host, checked; {} = not understood (dropped).
static func _clean_carcass(r: Variant) -> Dictionary:
	if not (r is Dictionary):
		return {}
	var d: Dictionary = r
	var sp: Variant = d.get("sp", "")
	if not (sp is String) or not HuntDefs.known(sp):
		return {}
	for k: String in ["id", "x", "y", "z", "yaw", "st", "m", "day"]:
		if not (d.get(k) is int or d.get(k) is float) or not is_finite(float(d.get(k))):
			return {}
	var st := int(d.st)
	if st < HuntDefs.WHOLE or st > HuntDefs.PARTS or int(d.id) < 1 or absf(float(d.x)) > 5000.0 or absf(float(d.z)) > 5000.0:
		return {}
	if carcass(int(d.id)).size() > 0:
		return {}
	var n := HuntDefs.lines_of(sp, st)
	var quarters := HuntDefs.cuts_per_quarter(sp) > 0
	if st == HuntDefs.SKINNED and not quarters:
		return {}
	var row := {"id": int(d.id), "sp": sp, "x": float(d.x), "y": float(d.y), "z": float(d.z), "yaw": float(d.yaw), "st": st,
		"m": clampi(int(d.m), 0, maxi(0, HuntDefs.full_mask(n) - 1)) if n > 0 else 0, "day": int(d.day),
		"buck": d.get("buck", false) is bool and bool(d.get("buck", false)),
		"q": clampi(int(Game._num(d.get("q", 0), 0.0)), 0, 4) if (st == HuntDefs.PARTS and quarters) else 0,
		"h": clampi(int(Game._num(d.get("h", 0), 0.0)), 0, 1) if st != HuntDefs.WHOLE else 0,
		"a": clampi(int(Game._num(d.get("a", 0), 0.0)), 0, 1) if (st == HuntDefs.PARTS and String(HuntDefs.row(sp).get("extra", "")) == "antlers") else 0,
		"by": String(d.get("by", "")).substr(0, 24) if d.get("by", "") is String else "",
		"aid": clampi(int(Game._num(d.get("aid", 0), 0.0)), 0, 1 << 30)}
	if st == HuntDefs.PARTS and int(row.q) + int(row.h) + int(row.a) == 0:
		return {}
	return row


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var bad: Array = []
	bad.append_array(HuntDefs.selftest())
	bad.append_array(HuntZones.selftest())
	if zone_at(Vector3(99999, 0, 99999)) != "" or not zone_info(Vector3(99999, 0, 99999)).is_empty():
		bad.append("hunt: far away is no wild area")
	if zones().size() != HuntZones.ORDER.filter(func(z: String) -> bool: return HuntZones.has_zone(z)).size() or zones().size() < 2:
		bad.append("hunt: every area must be offered to the map")
	# the state survives a save and a load; junk is dropped, never trusted
	var keep := state()
	var keep_locks := _locks.duplicate()
	apply_state({})
	if not carcasses.is_empty() or not gone.is_empty() or peace or HuntTable.tables.size() != HuntTable.SPOTS.size():
		bad.append("hunt: a new game starts with no carcass, whole herds and normal wildlife")
	var deer := {"id": 3, "sp": "deer", "x": 10.5, "y": 1.0, "z": -20.25, "yaw": 1.5, "st": HuntDefs.WHOLE, "m": 5, "day": 4, "buck": true, "q": 0, "h": 0, "a": 0, "by": "Tom"}
	var parts := {"id": 4, "sp": "deer", "x": 1.0, "y": 0.0, "z": 2.0, "yaw": 0.0, "st": HuntDefs.PARTS, "m": 0, "day": 4, "buck": true, "q": 3, "h": 1, "a": 1, "by": ""}
	var wolf := {"id": 5, "sp": "wolf", "x": 1.0, "y": 0.0, "z": 2.0, "yaw": 0.0, "st": HuntDefs.PARTS, "m": 0, "day": 4, "buck": false, "q": 2, "h": 1, "a": 1, "by": ""}
	apply_state({"day": 4, "peace": true, "next": 2, "gone": {"whitetail_meadows": [0, 2.0, 2, "x", 99], "nowhere": [1]},
		"carc": [deer, parts, wolf, {"id": 6, "sp": "dragon"}, {"id": 7, "sp": "wolf", "x": 0, "y": 0, "z": 0, "yaw": 0, "st": HuntDefs.SKINNED, "m": 0, "day": 1}, "junk", {"id": 3, "sp": "deer", "x": 0, "y": 0, "z": 0, "yaw": 0, "st": 0, "m": 0, "day": 1}],
		"tables": [{"sp": "deer", "m": 1, "out": 3, "meat": "meat_venison"}]})
	var back: Dictionary = JSON.parse_string(JSON.stringify(state()))
	apply_state(back)
	if carcasses.size() != 3 or int(carcass(3).m) != 5 or not bool(carcass(3).buck) or int(carcass(4).q) != 3 or next_id != 6:
		bad.append("hunt: carcasses must survive a save (and junk rows be dropped): %d rows" % carcasses.size())
	if not carcass(5).is_empty() and (int(carcass(5).q) != 0 or int(carcass(5).a) != 0 or int(carcass(5).h) != 1):
		bad.append("hunt: a predator's carcass holds a pelt, never quarters or antlers")
	if (gone.get("whitetail_meadows", []) as Array) != [0, 2] or gone.has("nowhere") or not peace or day != 4:
		bad.append("hunt: the animals taken today, the day and the peaceful switch must survive a save")
	if String(HuntTable.tables[0].sp) != "deer" or int(HuntTable.tables[0].m) != 1 or int(HuntTable.tables[0].out) != 3:
		bad.append("hunt: the quarter on the butcher table must survive a save")
	if int((state().herds as Dictionary).get("whitetail_meadows", {}).get("deer", -1)) != int(Defs.FULL_HERDS["whitetail_meadows"].deer) - 2:
		bad.append("hunt: the herd count is what the day began with minus the animals taken")
	# the knife: a whole carcass has three open lines, the next thing to take from a quartered one is a quarter
	if int(_piece_lines("c:3")[0]) != 3 or int(_piece_lines("c:3")[1]) != 5 or int(_piece_lines("t:0")[0]) != 2 or int(_piece_lines("c:99")[0]) != 0 or int(_piece_lines("t:x")[0]) != 0:
		bad.append("hunt: lines of a carcass and of a quarter on the table")
	if String(next_part(carcass(4))[0]) != "quarter_deer" or String(next_part(carcass(5))[0]) != "pelt_wolf":
		bad.append("hunt: quarters first, then the hide; a wolf gives its pelt")
	# the buying door: a deer's eight cuts pay $176, with the hide $216
	if HuntTable.sale_sum({"meat_venison": 8}) != 17600 or HuntTable.sale_sum({"meat_venison": 8, "hide_deer": 1}) != 21600 or HuntTable.sale_sum({"pelt_wolf": 1}) != 7000:
		bad.append("hunt: the butcher's sums (deer $176, with hide $216, wolf pelt $70)")
	if not HuntDefs.butcher_kinds().has("quarter_pig") or HuntDefs.butcher_kinds().has("antlers") or HuntDefs.butcher_kinds().has("egg"):
		bad.append("hunt: what the buying door takes")
	# the butcher post: keepers, babies, horses and bees stay; a grown pig may go
	if HuntTable.refusal({"type": "pig", "id": 1, "grown": true}) != "" or HuntTable.refusal({"type": "pig", "id": 1, "grown": true, "keeps": true}) == "":
		bad.append("hunt: a grown pig may be butchered, a keeper never")
	if HuntTable.refusal({"type": "pig", "id": 1, "grown": false}) == "" or HuntTable.refusal({"type": "cow", "id": 1, "age": 0.3}) == "" or HuntTable.refusal({"type": "cow", "id": 1}) != "":
		bad.append("hunt: a piglet and a calf are refused, a grown dairy cow may go")
	if HuntTable.refusal({"type": "horse", "id": 2}) == "" or HuntTable.refusal({"type": "bees", "id": 3}) == "" or HuntTable.refusal({"type": "dragon", "id": 4}) == "":
		bad.append("hunt: horses, bees and unknown animals are not for the table")
	apply_state(keep)
	_locks = keep_locks
	return bad


## `--shot ext_hunt_host`, `ext_hunt_friend` (the two-player check), `ext_hunt_tour` (pictures alone).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await main.get_tree().process_frame
	await HuntTest.run(mode, main, player)
