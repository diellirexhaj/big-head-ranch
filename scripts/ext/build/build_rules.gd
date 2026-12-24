class_name BuildRules
extends RefCounted
## Build seat: the rules, the same on every PC. The host decides with them, the builder's own PC uses the
## very same functions to colour the ghost green or red - so the ghost never lies.
## Everything here is plain arithmetic on a dictionary of pieces (slot key -> packed value) and a list of
## building sites; nothing touches the scene.
##
## SUPPORT, in plain words (nothing may float):
##   - a floor on the ground (storey 0) is a foundation: always held
##   - a floor or roof higher up needs a wall under one of its sides or a pillar under one of its corners
##     (one storey below), or it may hang one cell out from a neighbour that is held that way
##   - a wall or railing stands on a floor of its own storey, or on a full wall right below it
##   - a pillar stands on the ground, on a floor, or on a pillar below
##   - stairs stand on a floor; the cell above them stays open
##   - fences and gates stand on the ground
## Each rule only looks DOWN (or sideways at pieces that only look down), so there are no circles.

const KEY_BITS := 27
const KEY_MASK := (1 << KEY_BITS) - 1

static var _base_y := INF


# ------------------------------------------------------------------ keys and values
static func key(cls: int, l: int, ix: int, iz: int) -> int:
	return cls | (l << 3) | ((ix + BuildDefs.IX_OFF) << 5) | ((iz + BuildDefs.IX_OFF) << 16)


static func k_cls(k: int) -> int:
	return k & 7


static func k_l(k: int) -> int:
	return (k >> 3) & 3


static func k_ix(k: int) -> int:
	return ((k >> 5) & 2047) - BuildDefs.IX_OFF


static func k_iz(k: int) -> int:
	return ((k >> 16) & 2047) - BuildDefs.IX_OFF


static func val(type: int, rot: int, look: int, paint: int) -> int:
	return (type & 31) | ((rot & 3) << 5) | ((look & 3) << 7) | ((paint & 15) << 9)


static func v_type(v: int) -> int:
	return v & 31


static func v_rot(v: int) -> int:
	return (v >> 5) & 3


static func v_look(v: int) -> int:
	return (v >> 7) & 3


static func v_paint(v: int) -> int:
	return (v >> 9) & 15


## One whole piece as one number (what is saved and sent).
static func pack(k: int, v: int) -> int:
	return (k & KEY_MASK) | (v << KEY_BITS)


static func packed_key(p: int) -> int:
	return p & KEY_MASK


static func packed_val(p: int) -> int:
	return (p >> KEY_BITS) & 8191


## The slot class a piece type may sit in (edges may be X or Z).
static func cls_ok(type: int, cls: int) -> bool:
	match BuildDefs.kind(type):
		"deck":
			return cls == BuildDefs.DECK
		"room":
			return cls == BuildDefs.ROOM
		"edge":
			return cls == BuildDefs.EDGE_X or cls == BuildDefs.EDGE_Z
		"corner":
			return cls == BuildDefs.CORNER
	return false


static func max_level(type: int) -> int:
	if type == BuildDefs.FENCE or type == BuildDefs.GATE:
		return 0
	match BuildDefs.kind(type):
		"deck":
			return 3
	return 2


# ------------------------------------------------------------------ where things are
## Height of storey 0: the ranch yard. Every piece sits on this one level grid.
static func base_y() -> float:
	if _base_y == INF:
		_base_y = MapBuilder.height(RanchSpots.YARD_C.x, RanchSpots.YARD_C.y)
	return _base_y


static func level_y(l: int) -> float:
	return base_y() + float(l) * BuildDefs.STOREY


static func slot_pos(k: int) -> Vector3:
	var c := BuildDefs.CELL
	var ix := float(k_ix(k))
	var iz := float(k_iz(k))
	var y := level_y(k_l(k))
	match k_cls(k):
		BuildDefs.DECK, BuildDefs.ROOM:
			return Vector3((ix + 0.5) * c, y, (iz + 0.5) * c)
		BuildDefs.EDGE_X:
			return Vector3((ix + 0.5) * c, y, iz * c)
		BuildDefs.EDGE_Z:
			return Vector3(ix * c, y, (iz + 0.5) * c)
	return Vector3(ix * c, y, iz * c)


static func slot_yaw(k: int, rot: int) -> float:
	match k_cls(k):
		BuildDefs.DECK, BuildDefs.ROOM:
			return float(rot & 3) * PI * 0.5
		BuildDefs.EDGE_X:
			return PI if (rot & 1) == 1 else 0.0
		BuildDefs.EDGE_Z:
			return PI * 0.5 + (PI if (rot & 1) == 1 else 0.0)
	return 0.0


static func slot_xform(k: int, rot: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, slot_yaw(k, rot)), slot_pos(k))


## Which way stairs climb / a roof rises for a turn 0..3, in cell steps (x, z).
static func rot_dir(rot: int) -> Vector2i:
	match rot & 3:
		0:
			return Vector2i(0, -1)
		1:
			return Vector2i(-1, 0)
		2:
			return Vector2i(0, 1)
	return Vector2i(1, 0)


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BuildDefs.CELL), floori(z / BuildDefs.CELL))


static func corner_of(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x / BuildDefs.CELL), roundi(z / BuildDefs.CELL))


## The edge of the cell under (x, z) that is nearest to the point: [cls, ix, iz].
static func edge_near(x: float, z: float) -> Array:
	var c := BuildDefs.CELL
	var cell := cell_of(x, z)
	var fx := x / c - float(cell.x)
	var fz := z / c - float(cell.y)
	var d := [fz, 1.0 - fz, fx, 1.0 - fx]      # north, south, west, east
	var best := 0
	for i in 4:
		if float(d[i]) < float(d[best]):
			best = i
	match best:
		0:
			return [BuildDefs.EDGE_X, cell.x, cell.y]
		1:
			return [BuildDefs.EDGE_X, cell.x, cell.y + 1]
		2:
			return [BuildDefs.EDGE_Z, cell.x, cell.y]
	return [BuildDefs.EDGE_Z, cell.x + 1, cell.y]


# ------------------------------------------------------------------ support
static func _type_at(pieces: Dictionary, k: int) -> int:
	return v_type(int(pieces[k])) if pieces.has(k) else 0


## True when the piece in slot k is held up. `memo` keeps answers within one question.
static func supported(pieces: Dictionary, k: int, memo: Dictionary) -> bool:
	if not pieces.has(k):
		return false
	if memo.has(k):
		return bool(memo[k])
	memo[k] = false
	var ok := _held(pieces, k, memo)
	memo[k] = ok
	return ok


static func _held(pieces: Dictionary, k: int, memo: Dictionary) -> bool:
	var cls := k_cls(k)
	var l := k_l(k)
	var ix := k_ix(k)
	var iz := k_iz(k)
	var t := v_type(int(pieces[k]))
	match cls:
		BuildDefs.DECK:
			if l == 0:
				return true
			return deck_held_at(pieces, l, ix, iz, memo)
		BuildDefs.ROOM:
			var fk := key(BuildDefs.DECK, l, ix, iz)
			return BuildDefs.is_walkable_deck(_type_at(pieces, fk)) and supported(pieces, fk, memo)
		BuildDefs.EDGE_X, BuildDefs.EDGE_Z:
			if t == BuildDefs.FENCE or t == BuildDefs.GATE:
				return l == 0
			return edge_held_at(pieces, cls, l, ix, iz, memo)
		BuildDefs.CORNER:
			return corner_held_at(pieces, l, ix, iz, memo)
	return false


## Would a floor or roof in this cell be held? (storey 1 and up)
static func deck_held_at(pieces: Dictionary, l: int, ix: int, iz: int, memo: Dictionary) -> bool:
	if l == 0:
		return true
	if _deck_direct(pieces, l, ix, iz, memo):
		return true
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if pieces.has(key(BuildDefs.DECK, l, ix + d.x, iz + d.y)) and _deck_direct(pieces, l, ix + d.x, iz + d.y, memo):
			return true
	return false


## A wall under one side or a pillar under one corner, one storey down.
static func _deck_direct(pieces: Dictionary, l: int, ix: int, iz: int, memo: Dictionary) -> bool:
	var b := l - 1
	for ek: int in [key(BuildDefs.EDGE_X, b, ix, iz), key(BuildDefs.EDGE_X, b, ix, iz + 1), key(BuildDefs.EDGE_Z, b, ix, iz), key(BuildDefs.EDGE_Z, b, ix + 1, iz)]:
		if BuildDefs.is_full_wall(_type_at(pieces, ek)) and supported(pieces, ek, memo):
			return true
	for ck: int in [key(BuildDefs.CORNER, b, ix, iz), key(BuildDefs.CORNER, b, ix + 1, iz), key(BuildDefs.CORNER, b, ix, iz + 1), key(BuildDefs.CORNER, b, ix + 1, iz + 1)]:
		if pieces.has(ck) and supported(pieces, ck, memo):
			return true
	return false


## The two cells that share an edge.
static func edge_cells(cls: int, ix: int, iz: int) -> Array:
	if cls == BuildDefs.EDGE_X:
		return [Vector2i(ix, iz), Vector2i(ix, iz - 1)]
	return [Vector2i(ix, iz), Vector2i(ix - 1, iz)]


static func edge_held_at(pieces: Dictionary, cls: int, l: int, ix: int, iz: int, memo: Dictionary) -> bool:
	for c: Vector2i in edge_cells(cls, ix, iz):
		var fk := key(BuildDefs.DECK, l, c.x, c.y)
		if BuildDefs.is_walkable_deck(_type_at(pieces, fk)) and supported(pieces, fk, memo):
			return true
	if l > 0:
		var bk := key(cls, l - 1, ix, iz)
		if BuildDefs.is_full_wall(_type_at(pieces, bk)) and supported(pieces, bk, memo):
			return true
	return false


static func corner_held_at(pieces: Dictionary, l: int, ix: int, iz: int, memo: Dictionary) -> bool:
	if l == 0:
		return true
	for c: Vector2i in [Vector2i(ix - 1, iz - 1), Vector2i(ix, iz - 1), Vector2i(ix - 1, iz), Vector2i(ix, iz)]:
		var fk := key(BuildDefs.DECK, l, c.x, c.y)
		if BuildDefs.is_walkable_deck(_type_at(pieces, fk)) and supported(pieces, fk, memo):
			return true
	var bk := key(BuildDefs.CORNER, l - 1, ix, iz)
	return pieces.has(bk) and supported(pieces, bk, memo)


# ------------------------------------------------------------------ land
## "" when the ranch may build in this slot, else the reason.
static func land_reason(cls: int, l: int, ix: int, iz: int) -> String:
	var p := slot_pos(key(cls, l, ix, iz))
	var wide := cls == BuildDefs.DECK or cls == BuildDefs.ROOM
	var m := BuildDefs.CELL * 0.5 - 0.1 if wide else 0.1
	if not RanchSpots.is_land(p.x, p.z, m):
		return "Only on your ranch land."
	if RanchSpots.blocked(p.x, p.z, m):
		return "Keep the pens, plot beds, buildings and the parking pad clear."
	if l == 0 and absf(MapBuilder.height(p.x, p.z) - base_y()) > 0.6:
		return "The ground is too uneven here."
	return ""


# ------------------------------------------------------------------ things in the way (trees, stumps, rocks, decorations)
## Nothing is built into things. These are the ones every PC knows from plain data (so the ghost and the
## host agree): the ranch's own firs, the forest wall and the wild land of the land seat (standing trees,
## stumps, rocks, log piles) and the old decorations. Cars, players and props with colliders are asked from
## the physics world (build_world.gd).
const TREE_CLEAR := 1.5        # a piece keeps this far from a tree (trunk and the low branches)
const GRID := 8.0

static var _tree_grid: Dictionary = {}      # 8 m square -> Array of [Vector2 position, float clearance]
static var _tree_grid_done := false


static func _fixed_trees() -> Dictionary:
	if _tree_grid_done:
		return _tree_grid
	_tree_grid_done = true
	_tree_grid = {}
	var all: Array = []
	for t: Array in RanchSpots.belt_trees():
		var p: Vector2 = t[0]
		if LandExt.ON and LandPlan.in_any(p):
			continue          # wild land: the land seat owns (and fells) these
		all.append([p, TREE_CLEAR * clampf(float(t[1]), 0.8, 1.3)])
	if LandExt.ON:
		for t: Array in LandPlan.wall_trees():
			all.append([t[0], TREE_CLEAR])
	for e: Array in all:
		var c := Vector2i(floori((e[0] as Vector2).x / GRID), floori((e[0] as Vector2).y / GRID))
		if not _tree_grid.has(c):
			_tree_grid[c] = []
		(_tree_grid[c] as Array).append(e)
	return _tree_grid


## How far a point is from a rectangle (0 inside it).
static func rect_dist(r: Rect2, p: Vector2) -> float:
	return p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))


## "" when this piece of ground is free, else what stands there. `level` = the storey of the piece: a
## tree is in the way on every storey, the low things (stump, rock, logs, decorations) only on the ground.
static func obstacle_reason(r: Rect2, level: int) -> String:
	var g := _fixed_trees()
	var c0 := Vector2i(floori((r.position.x - 2.5) / GRID), floori((r.position.y - 2.5) / GRID))
	var c1 := Vector2i(floori((r.end.x + 2.5) / GRID), floori((r.end.y + 2.5) / GRID))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for t: Array in g.get(Vector2i(cx, cz), []):
				if rect_dist(r, t[0]) < float(t[1]):
					return "A tree is in the way."
	if LandExt.ON:
		for i in LandPlan.count():
			if not LandPlan.rect(i).grow(3.0).intersects(r):
				continue
			var s := String(LandExt.phases[i]) if i < LandExt.phases.size() else ""
			var its := LandPlan.items(i)
			for k in its.size():
				var ph := s[k] if k < s.length() else LandExt.STANDING
				if ph == LandExt.GONE:
					continue
				var it: Dictionary = its[k]
				var d := rect_dist(r, it.pos)
				if String(it.kind) == "rock":
					if level == 0 and d < 0.9:
						return "A rock is in the way."
				elif ph == LandExt.STANDING:
					if d < TREE_CLEAR:
						return "A tree is in the way."
				elif level == 0:
					if (ph == LandExt.FALLEN or ph == LandExt.NO_LOGS) and d < 0.7:
						return "A tree stump is in the way."
					if (ph == LandExt.FALLEN or ph == LandExt.NO_STUMP) and rect_dist(r, LandExt.logs_spot(int(it.uid))) < 1.2:
						return "A pile of logs is in the way."
	if level == 0:
		for b: Variant in Game.buildings:
			if not (b is Dictionary):
				continue
			var def: Dictionary = Defs.BUILDS.get(String(b.get("type", "")), {})
			var rad := 0.45
			if def.has("collide"):
				rad = maxf(0.45, maxf((def.collide as Vector3).x, (def.collide as Vector3).z) * 0.5)
			if rect_dist(r, Vector2(float(b.get("x", 0.0)), float(b.get("z", 0.0)))) < rad:
				return "A decoration is in the way."
	return ""


## "" when an old-style decoration may stand at (x, z): not inside a built piece or a building site.
static func decor_reason(pieces: Dictionary, sites: Array, x: float, z: float) -> String:
	var p := Vector2(x, z)
	for s: Dictionary in sites:
		if site_rect(s).grow(0.3).has_point(p):
			return "The %s is in the way." % String(BuildDefs.STRUCTS[String(s.t)].name).to_lower()
	var c := cell_of(x, z)
	if pieces.has(key(BuildDefs.DECK, 0, c.x, c.y)) or pieces.has(key(BuildDefs.ROOM, 0, c.x, c.y)):
		return "A built floor is in the way."
	var e := edge_near(x, z)
	var ek := key(int(e[0]), 0, int(e[1]), int(e[2]))
	if pieces.has(ek) and piece_rect(ek).grow(0.45).has_point(p):
		return "A wall or fence is in the way."
	var v := corner_of(x, z)
	var vk := key(BuildDefs.CORNER, 0, v.x, v.y)
	if pieces.has(vk) and piece_rect(vk).grow(0.45).has_point(p):
		return "A pillar is in the way."
	return ""


# ------------------------------------------------------------------ building sites
static func site_x(s: Dictionary) -> float:
	return float(int(s.get("gx", 0))) * 1.5


static func site_z(s: Dictionary) -> float:
	return float(int(s.get("gz", 0))) * 1.5


static func site_rect_at(type_id: String, x: float, z: float, rot: int) -> Rect2:
	var size: Vector2 = BuildDefs.STRUCTS[type_id].size
	if (rot & 1) == 1:
		size = Vector2(size.y, size.x)
	return Rect2(x - size.x * 0.5, z - size.y * 0.5, size.x, size.y)


static func site_rect(s: Dictionary) -> Rect2:
	return site_rect_at(String(s.t), site_x(s), site_z(s), int(s.get("r", 0)))


## The ground a piece covers, for "is a building site in the way".
static func piece_rect(k: int) -> Rect2:
	var p := slot_pos(k)
	var c := BuildDefs.CELL
	match k_cls(k):
		BuildDefs.DECK, BuildDefs.ROOM:
			return Rect2(p.x - c * 0.5, p.z - c * 0.5, c, c).grow(-0.05)
		BuildDefs.EDGE_X:
			return Rect2(p.x - c * 0.5, p.z - 0.12, c, 0.24).grow(-0.05)
		BuildDefs.EDGE_Z:
			return Rect2(p.x - 0.12, p.z - c * 0.5, 0.24, c).grow(-0.05)
	return Rect2(p.x - 0.15, p.z - 0.15, 0.3, 0.3)


static func can_place_site(pieces: Dictionary, sites: Array, type_id: String, gx: int, gz: int, rot: int) -> String:
	if not BuildDefs.STRUCTS.has(type_id):
		return "Unknown building."
	if sites.size() >= BuildDefs.MAX_SITES:
		return "The ranch has room for %d buildings." % BuildDefs.MAX_SITES
	var x := float(gx) * 1.5
	var z := float(gz) * 1.5
	var r := site_rect_at(type_id, x, z, rot)
	var h0 := MapBuilder.height(x, z)
	var nx := maxi(2, int(ceil(r.size.x / 1.5)) + 1)
	var nz := maxi(2, int(ceil(r.size.y / 1.5)) + 1)
	for i in nx:
		for j in nz:
			var px := r.position.x + r.size.x * float(i) / float(nx - 1)
			var pz := r.position.y + r.size.y * float(j) / float(nz - 1)
			if not RanchSpots.is_land(px, pz, 0.3):
				return "Only on your ranch land."
			if RanchSpots.blocked(px, pz, 0.3):
				return "Keep the pens, plot beds, buildings and the parking pad clear."
			if absf(MapBuilder.height(px, pz) - h0) > 0.5:
				return "The ground is too uneven here."
	for s: Dictionary in sites:
		if site_rect(s).grow(0.4).intersects(r):
			return "Too close to the %s." % String(BuildDefs.STRUCTS[String(s.t)].name).to_lower()
	for k: int in pieces:
		if piece_rect(k).intersects(r):
			return "Built pieces are in the way."
	return obstacle_reason(r, 0)


# ------------------------------------------------------------------ may I put / take this piece
## "" when a piece of this type may go into the slot, else one line that says why not.
## (Money and materials are a separate question: BuildExt.afford.)
static func can_place(pieces: Dictionary, sites: Array, type: int, cls: int, l: int, ix: int, iz: int) -> String:
	if not BuildDefs.is_piece(type) or not cls_ok(type, cls):
		return "That does not go there."
	if l < 0 or l > max_level(type) or absi(ix) >= BuildDefs.IX_OFF - 1 or absi(iz) >= BuildDefs.IX_OFF - 1:
		return "Too high: three storeys is the limit." if l > max_level(type) else "That does not go there."
	var k := key(cls, l, ix, iz)
	if pieces.has(k):
		return "Something is already built here."
	if pieces.size() >= BuildDefs.MAX_PIECES:
		return "The ranch is full of pieces (limit %d)." % BuildDefs.MAX_PIECES
	var land := land_reason(cls, l, ix, iz)
	if land != "":
		return land
	var thing := obstacle_reason(piece_rect(k), l)
	if thing != "":
		return thing
	var memo := {}
	match cls:
		BuildDefs.DECK:
			if l == 0:
				if type != BuildDefs.FLOOR:
					return "A roof sits on top of walls, not on the ground."
			else:
				if _type_at(pieces, key(BuildDefs.ROOM, l - 1, ix, iz)) == BuildDefs.STAIRS:
					return "Stairs come up here - leave it open."
				if not deck_held_at(pieces, l, ix, iz, memo):
					return "Needs a wall or a pillar underneath."
		BuildDefs.ROOM:
			var fk := key(BuildDefs.DECK, l, ix, iz)
			if not BuildDefs.is_walkable_deck(_type_at(pieces, fk)):
				return "Stairs stand on a floor."
			if pieces.has(key(BuildDefs.DECK, l + 1, ix, iz)):
				return "The floor right above is in the way - take it out first."
		BuildDefs.EDGE_X, BuildDefs.EDGE_Z:
			if type != BuildDefs.FENCE and type != BuildDefs.GATE and not edge_held_at(pieces, cls, l, ix, iz, memo):
				return "A wall stands on the edge of a floor, or on a wall below."
		BuildDefs.CORNER:
			if not corner_held_at(pieces, l, ix, iz, memo):
				return "A pillar stands on the ground, on a floor or on a pillar below."
	var pr := piece_rect(k)
	for s: Dictionary in sites:
		if site_rect(s).intersects(pr):
			return "The %s is in the way." % String(BuildDefs.STRUCTS[String(s.t)].name).to_lower()
	return ""


## "" when the piece in slot k may come down without anything losing its support.
static func can_remove(pieces: Dictionary, k: int) -> String:
	if not pieces.has(k):
		return "Nothing to take down here."
	var rest := pieces.duplicate()
	rest.erase(k)
	var memo := {}
	for o: int in rest:
		if not supported(rest, o, memo):
			var t := v_type(int(rest[o]))
			var what := String(BuildDefs.PIECES[t].name).to_lower() if BuildDefs.PIECES.has(t) else "piece"
			var where := "above" if k_l(o) > k_l(k) else "next to it"
			return "A %s %s rests on this - take that down first." % [what, where]
	return ""


## Old or hand-edited saves: take out everything that is not held up (and whatever rested on it).
## Returns the slots that were removed.
static func drop_floating(pieces: Dictionary) -> Array:
	var out: Array = []
	var again := true
	while again:
		again = false
		var memo := {}
		for k: int in pieces.keys():
			if not supported(pieces, k, memo):
				pieces.erase(k)
				out.append(k)
				again = true
	return out


## The edges of a fence line drawn from corner a to corner b (along x first, then z): Array of [cls, ix, iz].
static func fence_path(ax: int, az: int, bx: int, bz: int) -> Array:
	var out: Array = []
	var x := ax
	while x != bx:
		var nx := x + (1 if bx > x else -1)
		out.append([BuildDefs.EDGE_X, mini(x, nx), az])
		x = nx
	var z := az
	while z != bz:
		var nz := z + (1 if bz > z else -1)
		out.append([BuildDefs.EDGE_Z, bx, mini(z, nz)])
		z = nz
	return out
