class_name MapDense
extends RefCounted
## "Even more dense" pass (playtester request): fills the free, flat spots along every road with
## houses and named businesses, adds new landmarks, yard trees and a few strolling townsfolk.
## It first reads every collider already built (houses, shops, POIs, tree trunks) plus reserved
## areas into a grid of taken footprints, so new things never overlap old ones.
## Fully deterministic, so every player builds exactly the same town.

const TT := "res://assets/models/cartoon/tinytreats-homely-house/"
const HEX := "res://assets/models/cartoon/kaykit-medieval-hexagon/"
const HOL := "res://assets/models/cartoon/kaykit-holiday-bits/"
const PROPS := "res://assets/models/props/"
const CELL := 24.0
const BUSINESSES := [
	"Frosty Bean Cafe", "Mitten Mart", "Tinsel Toys", "Pinecone Pizza", "Sleigh Bell Bakery", "Snowglobe Cinema",
	"Yeti Yarn Co.", "Candlewick Books", "Peppermint Pharmacy", "Cocoa Corner", "Elf & Shelf Antiques",
	"Blizzard Burgers", "Glacier Gym", "Jolly Laundromat", "Hollyhock Florist", "Polar Pets", "Twinkle Tailors",
	"Gumdrop Candy", "Snowdrift Sports", "Reindeer Rentals", "Northwind Diner", "Ornament Outlet",
	"Fireside Furniture", "Snowshoe Shoes", "Iceberg Ice Cream", "Wreath & Ribbon", "Marshmallow Motel",
	"Lumberjack Lounge", "Starlight Salon", "Gingersnap Grocers", "Cozy Quilt Shop", "Sugarplum Sweets",
	"Nutcracker Noodles", "Frostbite Bikes", "Evergreen Insurance", "Chestnut Coffee", "Snowplow Supply",
	"Pudding Pie Shop", "Carol's Karaoke", "Icicle Arcade", "Holly Jolly Hats", "Bauble Bank",
]
const COMMERCIAL := ["building-a", "building-b", "building-c", "building-d", "building-e", "building-f", "building-g",
	"building-h", "building-i", "building-j", "building-k", "building-l", "building-m", "building-n"]
const HEX_SHOPS := ["building_tavern_red", "building_tavern_green", "building_market_red", "building_market_green", "building_blacksmith_red", "building_home_A_red", "building_home_B_green"]
const SUBURB := ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u"]

static var pois: Array = []      # [name, Vector2, kind] -> drawn on the map screen
static var _grid: Dictionary = {}
static var _biz_i := 0
static var _yard: Array = []
static var _rng := RandomNumberGenerator.new()
static var stats := {"houses": 0, "businesses": 0, "landmarks": 0}
static var why := {"road": 0, "taken": 0, "steep": 0, "edge": 0}
## The car lot behind Sleighway Motors: vehicles you buy are delivered here, so nothing may stand on it.
const CAR_LOT := Rect2(207, 46, 38, 47)
static var _lot_trash: Array = []


static func build(root: Node3D, scan_root: Node3D) -> void:
	var d := Node3D.new()
	d.name = "Dense"
	root.add_child(d)
	_grid.clear()
	_yard.clear()
	pois.clear()
	_biz_i = 0
	stats = {"houses": 0, "businesses": 0, "landmarks": 0}
	_rng.seed = 777
	_reserve()
	_scan(scan_root, Transform3D.IDENTITY)
	_landmarks(d)
	_road_infill(d)
	_sweep(d)
	# Filler homes, shops and trees that landed on the car lot are taken away again at the very end,
	# so every other building in the valley stays exactly where it was.
	for n in _lot_trash:
		d.remove_child(n)
		n.free()
	var cleared := _lot_trash.size()
	_lot_trash.clear()
	_yard = _yard.filter(func(xf: Transform3D) -> bool: return not on_car_lot(xf.origin.x, xf.origin.z, 2.0))
	print("[map] car lot kept clear: %d things removed" % cleared)
	MapDressing.scatter(d, TT + "tree.glb", _yard, 1.0, true, 400.0)
	print("[map] dense pass: %d houses, %d businesses, %d landmarks  rejected %s" % [stats.houses, stats.businesses, stats.landmarks, str(why)])


## Is this spot on (or within `r` metres of) the car lot behind Sleighway Motors?
static func on_car_lot(x: float, z: float, r: float = 0.0) -> bool:
	return CAR_LOT.grow(r).has_point(Vector2(x, z))


## Everything added to `d` since child number `from` is thrown away after the pass when it sits on the car lot.
static func _lot_check(d: Node3D, from: int, c: Vector2) -> void:
	if not CAR_LOT.intersects(_around(c, 7.5)):
		return
	for i in range(from, d.get_child_count()):
		_lot_trash.append(d.get_child(i))


# ======================================================================== taken-space grid
## For the nature pass: is anything built here?
static func blocked(x: float, z: float, r: float) -> bool:
	return not _grid.is_empty() and not _free(_around(Vector2(x, z), r))



static func _take(r: Rect2) -> void:
	for gx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
		for gz in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
			var k := Vector2i(gx, gz)
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(r)


static func _free(r: Rect2) -> bool:
	for gx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
		for gz in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
			for o in _grid.get(Vector2i(gx, gz), []):
				if (o as Rect2).intersects(r):
					return false
	return true


static func _around(c: Vector2, rad: float) -> Rect2:
	return Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0)


## Areas that must stay clear even where nothing has a collider.
static func _reserve() -> void:
	for r: Rect2 in Poi.keep_clear():
		_take(r)
	# ground the feature seats build on (city, homes, rivers, winter, arcade, tuning ...): static data,
	# the same on every PC, so no filler house or shop lands where a seat has to clear it away again
	for r: Rect2 in Ext.flat_rects():
		_take(r)
	# the roads of the feature seats (bridge road into the city, the homes streets): no filler house on them
	for sr: Array in Ext.roads():
		_take(Rect2(sr[0][0] as Vector2, Vector2.ZERO).expand(sr[0][1] as Vector2).grow(float(sr[1]) * 0.5 + 1.5))
	_take(MapBuilder.RANCH.grow(10.0))
	_take(_around(Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z), 30.0))
	_take(_around(MapBuilder.POND_C, MapBuilder.POND_R + 8.0))
	_take(_around(MapBuilder.SLED_HILL, 75.0))
	for h in MapBuilder.GIFT_HOUSES:
		_take(_around(Vector2(h.x, h.z), 14.0))
	for id in MapBuilder.SHOP_SPOTS:
		var sp: Array = MapBuilder.SHOP_SPOTS[id]
		_take(_around(Vector2(sp[0], sp[1]), 13.0))
	for f in MapDressing.FARMSTEADS:
		_take(_around(Vector2(f.x, f.z), MapBuilder.FARM_FLAT_R))
	# POI flat areas (not the neighborhoods, those we fill in)
	for i in MapBuilder.EXTRA_FLAT.size():
		if i in [0, 1, 7, 10, 11, 12, 17]:
			continue
		_take(MapBuilder.EXTRA_FLAT[i])


## Every box/cylinder collider already in the world becomes a taken footprint.
static func _scan(n: Node, xf: Transform3D) -> void:
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var cxf := xf * (c as Node3D).transform
		if c is CollisionShape3D:
			var cs := c as CollisionShape3D
			if cs.shape is BoxShape3D:
				var h := (cs.shape as BoxShape3D).size * 0.5
				if h.x > 90.0 or h.z > 90.0:
					continue  # ground slabs
				var mn := Vector2(INF, INF)
				var mx := Vector2(-INF, -INF)
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						var w := cxf * Vector3(h.x * sx, 0.0, h.z * sz)
						mn = Vector2(minf(mn.x, w.x), minf(mn.y, w.z))
						mx = Vector2(maxf(mx.x, w.x), maxf(mx.y, w.z))
				_take(Rect2(mn, mx - mn))
			elif cs.shape is CylinderShape3D:
				_take(_around(Vector2(cxf.origin.x, cxf.origin.z), (cs.shape as CylinderShape3D).radius + 1.6))
			continue
		_scan(c, cxf)


# ======================================================================== ground checks
static func _road_dist(p: Vector2) -> float:
	var d := minf(MapBuilder._dist_loop(p), MapBuilder._dist_main(p))
	for sr in MapBuilder.SIDE_ROADS:
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			d = minf(d, MapBuilder._seg_dist(p, pts[i], pts[i + 1]))
	return d


## Lowest ground height under the footprint, or -9999 when it's too steep.
static func _base(c: Vector2, half: float, tol: float) -> float:
	var lo := INF
	var hi := -INF
	for o in [Vector2.ZERO, Vector2(half, half), Vector2(-half, half), Vector2(half, -half), Vector2(-half, -half)]:
		var y := MapBuilder.height(c.x + o.x, c.y + o.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return lo if hi - lo <= tol else -9999.0


## Spiral search for a free flat spot near `pref`. Returns Vector3.INF when nothing fits.
static func _find_spot(pref: Vector2, half: float, tol: float, min_road: float) -> Vector3:
	for r in range(0, 150, 7):
		var steps := maxi(1, int(r / 4))
		for k in steps:
			var a := float(k) / float(steps) * TAU
			var c := pref + Vector2(cos(a), sin(a)) * float(r)
			if absf(c.x) > 380.0 or absf(c.y) > 380.0:
				continue
			if _road_dist(c) < min_road or not _free(_around(c, half)):
				continue
			var y := _base(c, half, tol)
			if y > -9000.0:
				return Vector3(c.x, y, c.y)
	return Vector3.INF


static func _sign_at(parent: Node3D, p: Vector2, text: String, yaw: float, height_m: float = 4.2, scale: float = 1.0) -> void:
	MapBuilder._sign(parent, Vector3(p.x, MapBuilder.height(p.x, p.y), p.y), text, yaw, scale, height_m)


# ======================================================================== houses + businesses along roads
static func _road_infill(d: Node3D) -> void:
	# [polyline points, closed, kind]
	var lines: Array = []
	var loop: Array = []
	for i in 160:
		loop.append(MapBuilder.loop_point(float(i) / 160.0 * TAU))
	lines.append([loop, true, "loop"])
	lines.append([[Vector2(MapBuilder.MAIN_FROM + 10.0, 0), Vector2(MapBuilder.MAIN_TO - 6.0, 0)], false, "biz"])
	for sr in MapBuilder.SIDE_ROADS:
		var pts: Array = sr[0]
		var surf: String = sr[2]
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[pts.size() - 1]
		if surf == "asphalt":
			var biz := (absf(a.x - 295.0) < 1.0 and absf(b.x - 295.0) < 1.0) or (absf(a.y + 46.0) < 1.0 and absf(b.y + 46.0) < 1.0)
			lines.append([pts, false, "biz" if biz else "house"])
		elif a.distance_to(b) > 150.0:
			lines.append([pts, false, "rural"])
	for l in lines:
		var kind: String = l[2]
		var step := 19.0 if kind == "house" else (18.0 if kind in ["biz", "loop"] else 48.0)
		for smp in _samples(l[0], l[1], step):
			var p: Vector2 = smp[0]
			var dir: Vector2 = smp[1]
			var nrm := Vector2(-dir.y, dir.x)
			for side: float in [-1.0, 1.0]:
				var k := kind
				if kind == "loop":
					k = "biz" if p.x > 70.0 else "house"
				var off := 17.0 if k == "house" else (15.5 if k == "biz" else 22.0)
				var c: Vector2 = p + nrm * side * off
				var face: Vector2 = -nrm * side
				if k == "biz":
					_try_business(d, c, face, off)
				else:
					_try_house(d, c, face, off, k == "rural", off - 2.5)
				# a second row behind the first (homes behind shops too) where there's room
				if k != "rural" and kind != "rural":
					var c2: Vector2 = p + nrm * side * (off + 23.0)
					_try_house(d, c2, face, off + 23.0, false, 15.0)


## Points every `step` metres along a polyline: [position, direction].
static func _samples(pts: Array, closed: bool, step: float) -> Array:
	var out: Array = []
	var n := pts.size()
	var segs := n if closed else n - 1
	var carry := step * 0.5
	for i in segs:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var L := a.distance_to(b)
		if L < 0.01:
			continue
		var dir := (b - a) / L
		var s := carry
		while s < L:
			out.append([a + dir * s, dir])
			s += step
		carry = s - L
	return out


static func _try_house(d: Node3D, c: Vector2, face: Vector2, off: float, rural: bool, min_road: float) -> void:
	var from := d.get_child_count()
	_place_house(d, c, face, off, rural, min_road)
	_lot_check(d, from, c)


static func _place_house(d: Node3D, c: Vector2, face: Vector2, off: float, rural: bool, min_road: float) -> void:
	if absf(c.x) > 385.0 or absf(c.y) > 385.0:
		why.edge += 1
		return
	if _road_dist(c) < min_road:
		why.road += 1
		return
	var foot := _around(c, 6.8)
	if not _free(foot.grow(1.0)):
		why.taken += 1
		return
	var base := _base(c, 6.0, 1.4)
	if base < -9000.0:
		why.steep += 1
		return
	var yaw := atan2(face.x, face.y)
	var h: Node3D = null
	var roll := _rng.randf()
	if rural:
		h = Props.load_static(HEX + ["building_home_A_red", "building_home_B_green", "building_home_A_green"][_rng.randi() % 3] + ".glb", 4.6, 1.0) if roll < 0.4 else Props.load_static(TT + "house.glb", _rng.randf_range(1.05, 1.2), 1.0)
	elif roll < 0.38:
		h = Props.load_static(TT + "house.glb", _rng.randf_range(1.05, 1.2), 1.0)
	else:
		h = Props.kenney("city-kit-suburban", "building-type-" + SUBURB[_rng.randi() % SUBURB.size()], MapBuilder.TOWN_SCALE, 1.0, MapDressing.HOUSE_TINTS[_rng.randi() % MapDressing.HOUSE_TINTS.size()])
	if h == null:
		return
	d.add_child(h)
	h.position = Vector3(c.x, base - 0.05, c.y)
	h.rotation.y = yaw
	MapBuilder._box_collider_for(h, d)
	Props.set_vis_range(h, 300.0)
	var ab := MapBuilder._world_aabb(h)
	_take(Rect2(Vector2(ab.position.x, ab.position.z), Vector2(ab.size.x, ab.size.z)).grow(0.5))
	stats.houses += 1
	var right := Vector2(face.y, -face.x)
	# yard tree beside the house
	if _rng.randf() < 0.55:
		var tp := c + right * (8.5 if _rng.randf() < 0.5 else -8.5) - face * 2.0
		if _free(_around(tp, 1.5)):
			_yard.append(MapDressing._xf(tp.x, tp.y, _rng.randf() * TAU, _rng.randf_range(1.6, 2.4), -0.05))
			_take(_around(tp, 1.6))
	# a mailbox at the curb, sometimes a snowman or presents in the front yard
	if _rng.randf() < 0.5 and off < 30.0:
		var mp := c + face * (off - 5.5) + right * 3.2
		var mb := Props.load_model(PROPS + "mailbox_cartoon.glb", 1.0, 0.4)
		if mb:
			d.add_child(mb)
			mb.position = Vector3(mp.x, MapBuilder.height(mp.x, mp.y), mp.y)
			mb.rotation.y = yaw
			Props.set_vis_range(mb, 110.0)
	if _rng.randf() < 0.3:
		var yp := c + face * 8.5 - right * 3.0
		var deco := Props.load_model(PROPS + ("snowman_cartoon.glb" if _rng.randf() < 0.6 else "gift_pile.glb"), 1.2, 0.3)
		if deco:
			d.add_child(deco)
			deco.position = Vector3(yp.x, MapBuilder.height(yp.x, yp.y), yp.y)
			deco.rotation.y = yaw + _rng.randf_range(-0.5, 0.5)
			Props.set_vis_range(deco, 150.0)
	if _rng.randf() < 0.35:
		var half := (absf(right.x) * ab.size.x + absf(right.y) * ab.size.z) * 0.45
		var depth := (absf(face.x) * ab.size.x + absf(face.y) * ab.size.z) * 0.5
		var front := ab.get_center() + Vector3(face.x, 0, face.y) * (depth + 0.15)
		var yy := ab.position.y + ab.size.y * 0.5
		var r3 := Vector3(right.x, 0, right.y)
		MapBuilder.string_lights(d, [[Vector3(front.x, yy, front.z) - r3 * half, Vector3(front.x, yy, front.z) + r3 * half]], 0.3, 0.6)


static func _try_business(d: Node3D, c: Vector2, face: Vector2, off: float) -> void:
	var from := d.get_child_count()
	_place_business(d, c, face, off)
	_lot_check(d, from, c)


static func _place_business(d: Node3D, c: Vector2, face: Vector2, off: float) -> void:
	if absf(c.x) > 385.0 or absf(c.y) > 385.0:
		return
	if _road_dist(c) < off - 2.5:
		return
	if not _free(_around(c, 7.2).grow(1.0)):
		return
	var base := _base(c, 6.5, 1.6)
	if base < -9000.0:
		return
	var yaw := atan2(face.x, face.y)
	var b: Node3D = null
	if _rng.randf() < 0.3:
		b = Props.load_model(HEX + HEX_SHOPS[_rng.randi() % HEX_SHOPS.size()] + ".glb", 4.8, 1.0)
	else:
		b = Props.kenney("city-kit-commercial", COMMERCIAL[_rng.randi() % COMMERCIAL.size()], MapBuilder.TOWN_SCALE, 1.0, MapBuilder.TOWN_TINTS[_rng.randi() % MapBuilder.TOWN_TINTS.size()])
	if b == null:
		return
	d.add_child(b)
	b.position = Vector3(c.x, base - 0.05, c.y)
	b.rotation.y = yaw
	MapBuilder._box_collider_for(b, d)
	Props.set_vis_range(b, 340.0)
	var ab := MapBuilder._world_aabb(b)
	_take(Rect2(Vector2(ab.position.x, ab.position.z), Vector2(ab.size.x, ab.size.z)).grow(0.5))
	var title: String = BUSINESSES[_biz_i % BUSINESSES.size()]
	_biz_i += 1
	var depth := (absf(face.x) * ab.size.x + absf(face.y) * ab.size.z) * 0.5
	var sp := Vector2(ab.get_center().x, ab.get_center().z) + face * (depth + 1.2)
	_sign_at(d, sp, title, yaw, minf(ab.size.y * 0.55, 5.5))
	stats.businesses += 1
	var right := Vector2(face.y, -face.x)
	if _rng.randf() < 0.45:
		var lp := c + face * (off - 6.0) + right * 6.5
		MapBuilder._lamp(d, Vector3(lp.x, 0, lp.y), Color("#ffcf7a"))
	if stats.businesses % 5 == 0:
		var walk := c + face * (off - 7.5)
		Townsfolk.spawn_crowd(d, Rect2(walk.x - 6.0, walk.y - 2.0, 12.0, 4.0), 2, 9000 + stats.businesses)


# ======================================================================== open-field sweep
## Closest point on any road (loop, main street, side roads).
static func _road_closest(p: Vector2) -> Vector2:
	var best := Vector2(MapBuilder.MAIN_FROM, 0)
	var bd := INF
	var segs: Array = [[Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0)]]
	for sr in MapBuilder.SIDE_ROADS:
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			segs.append([pts[i], pts[i + 1]])
	for sg in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		var dd := q.distance_to(p)
		if dd < bd:
			bd = dd
			best = q
	# the loop road (sampled)
	for i in 96:
		var q2 := MapBuilder.loop_point(float(i) / 96.0 * TAU)
		var d2 := q2.distance_to(p)
		if d2 < bd:
			bd = d2
			best = q2
	return best


## Walk the whole valley on a grid: free flat ground near a road gets a home (shops near town),
## free ground further out gets a little grove of trees.
static func _sweep(d: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	var added := 0
	var z := -360.0
	while z <= 360.0:
		var x := -360.0
		while x <= 360.0:
			var c := Vector2(x + rng.randf_range(-4.0, 4.0), z + rng.randf_range(-4.0, 4.0))
			x += 23.0
			var rd := _road_dist(c)
			if rd < 15.0:
				continue
			if rd > 85.0:
				continue
			if not _free(_around(c, 7.8)):
				continue
			if rd < 60.0 and added < 260:
				var q := _road_closest(c)
				var face := (q - c).normalized()
				var town := (c.x > 60.0 and c.x < 340.0 and absf(c.y) < 90.0) or absf(c.x - 295.0) < 40.0
				if town and rng.randf() < 0.6:
					var before: int = stats.businesses
					_try_business(d, c, face, rd)
					if stats.businesses > before:
						added += 1
						continue
				var before_h: int = stats.houses
				_try_house(d, c, face, rd, false, 15.0)
				if stats.houses > before_h:
					added += 1
					continue
			# a small grove of round snowy trees
			if _base(c, 4.0, 3.0) > -9000.0:
				for k in rng.randi_range(2, 5):
					var tp := c + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
					if _free(_around(tp, 1.4)):
						_yard.append(MapDressing._xf(tp.x, tp.y, rng.randf() * TAU, rng.randf_range(1.6, 2.6), -0.05))
						_take(_around(tp, 1.5))
		z += 23.0
	print("[map] sweep added %d buildings" % added)


# ======================================================================== landmarks
static func _landmarks(d: Node3D) -> void:
	_radio_station(d, Vector2(-105, 95))
	_fun_fair(d, Vector2(245, 140))
	_snowman_park(d, Vector2(-45, 175))
	_toy_workshop(d, Vector2(-70, -320))
	_tree_farm(d, Vector2(-335, -60))
	_ice_huts(d)
	_cocoa_stands(d)


static func _claim(p: Vector3, half: float) -> void:
	_take(_around(Vector2(p.x, p.z), half))
	stats.landmarks += 1


static func _radio_station(d: Node3D, pref: Vector2, at := Vector3.INF) -> void:
	var p := at if at != Vector3.INF else _find_spot(pref, 14.0, 2.0, 21.0)   # --- rh1 seat --- at: built right there (its frame on the new map)
	if p == Vector3.INF:
		return
	_claim(p, 14.0)
	var n := Node3D.new()
	n.name = "RadioStation"
	d.add_child(n)
	var b := Props.kenney("city-kit-commercial", "building-k", MapBuilder.TOWN_SCALE * 0.9, 1.0, Color("#f4e2d0"))
	if b:
		n.add_child(b)
		b.position = p + Vector3(-5, -0.05, 0)
		MapBuilder._box_collider_for(b, n)
	# red and white mast with a blinking-red top light
	var mx := p + Vector3(7, 0, -2)
	for i in 10:
		var w := lerpf(1.1, 0.5, float(i) / 9.0)
		Props.box(Vector3(w, 4.0, w), Color("#e74c3c") if i % 2 == 0 else Color("#f5f6fa"), mx + Vector3(0, 2.0 + i * 4.0, 0), n, 0.3)
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 1.2
	top.mesh = sm
	top.material_override = Toon.mat(Color("#ff3b30"), 0.0, 3.0)
	top.position = mx + Vector3(0, 40.6, 0)
	n.add_child(top)
	Props.collider_box(Vector3(1.2, 40, 1.2), Transform3D(Basis(), mx + Vector3(0, 20, 0)), n)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		_sign_at(n, Vector2(p.x - 5, p.z + 9), "KRNC 98.6  Ranch Radio", 0.0, 3.0, 1.2)
	Props.set_vis_range(n, 900.0)
	pois.append(["KRNC Ranch Radio", Vector2(p.x, p.z), "poi"])


static func _fun_fair(d: Node3D, pref: Vector2, at := Vector3.INF) -> void:
	var p := at if at != Vector3.INF else _find_spot(pref, 20.0, 2.5, 27.0)   # --- rh1 seat --- at: built right there (its frame on the new map)
	if p == Vector3.INF:
		return
	_claim(p, 20.0)
	var n := Node3D.new()
	n.name = "FunFair"
	d.add_child(n)
	# Ferris wheel: A-frame legs + a slowly turning wheel with colorful gondolas
	var hub := p + Vector3(0, 14.0, 0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var foot := p + Vector3(sx * 6.0, 0, sz * 2.2)
			var leg := Props.box(Vector3(0.6, foot.distance_to(hub), 0.6), Color("#dfe6e9"), (foot + hub) * 0.5, n, 0.3)
			leg.basis = Basis(Quaternion(Vector3.UP, (hub - foot).normalized()))
	var wheel := Node3D.new()
	wheel.set_script(load("res://scripts/spinner.gd"))
	wheel.set("speed", 0.18)
	wheel.position = hub
	n.add_child(wheel)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 10.6
	tm.outer_radius = 11.3
	tm.rings = 48
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.material_override = Toon.mat(Color("#ff7aa2"), 0.0, 0.6)
	wheel.add_child(ring)
	var cols := [Color("#ff5d6c"), Color("#ffc928"), Color("#47c96a"), Color("#4fa3ff"), Color("#a07cff"), Color("#ff9a3d")]
	for i in 12:
		var a := float(i) / 12.0 * TAU
		var spoke := Props.box(Vector3(0.25, 10.8, 0.25), Color("#f5f6fa"), Vector3(cos(a), sin(a), 0) * 5.4, wheel, 0.0)
		spoke.rotation.z = a - PI * 0.5
		var g := Props.box(Vector3(1.6, 1.4, 1.6), cols[i % cols.size()], Vector3(cos(a), sin(a), 0) * 11.0, wheel, 0.4)
		g.rotation.z = -a
	Props.collider_box(Vector3(14, 3, 6), Transform3D(Basis(), p + Vector3(0, 1.5, 0)), n)
	for i in 3:
		var tent := Props.load_model(HEX + ["building_market_red", "building_market_green", "building_market_red"][i] + ".glb", 3.6, 1.0)
		if tent:
			n.add_child(tent)
			tent.position = p + Vector3(-14.0 + i * 14.0, 0, 13.0)
			tent.rotation.y = PI
	var segs: Array = []
	for i in 4:
		segs.append([p + Vector3(-18 + i * 9, 5.0, 9), p + Vector3(-9 + i * 9, 5.0, 9)])
	MapBuilder.string_lights(n, segs, 0.6, 0.6)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		_sign_at(n, Vector2(p.x, p.z + 19), "Frosty Fun Fair", 0.0, 3.0, 1.3)
	Townsfolk.spawn_crowd(n, Rect2(p.x - 14, p.z + 4, 28, 10), 4, 7071)
	Props.set_vis_range(n, 900.0)
	pois.append(["Frosty Fun Fair", Vector2(p.x, p.z), "poi"])


static func _snowman_park(d: Node3D, pref: Vector2, at := Vector3.INF) -> void:
	var p := at if at != Vector3.INF else _find_spot(pref, 18.0, 2.5, 25.0)   # --- rh1 seat --- at: built right there (its frame on the new map)
	if p == Vector3.INF:
		return
	_claim(p, 18.0)
	var n := Node3D.new()
	n.name = "SnowmanPark"
	d.add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3131
	for ix in 4:
		for iz in 4:
			var q := p + Vector3(-12.0 + ix * 8.0 + rng.randf_range(-1.5, 1.5), 0, -12.0 + iz * 8.0 + rng.randf_range(-1.5, 1.5))
			var path: String = PROPS + "snowman_cartoon.glb" if rng.randf() < 0.6 else HOL + ["snowman_A", "snowman_B"][rng.randi() % 2] + ".glb"
			var sm := Props.load_model(path, rng.randf_range(1.0, 1.6) if path.contains("props") else rng.randf_range(1.4, 2.0), 0.3)
			if sm:
				n.add_child(sm)
				sm.position = Vector3(q.x, MapBuilder.height(q.x, q.z), q.z)
				sm.rotation.y = rng.randf() * TAU
	for i in 4:
		var bp := p + Vector3(-16.0 + i * 10.6, 0, 16.0)
		var bench := Props.load_model(PROPS + "bench_cartoon.glb", 1.25, 0.4)
		if bench:
			n.add_child(bench)
			bench.position = Vector3(bp.x, MapBuilder.height(bp.x, bp.z), bp.z)
			bench.rotation.y = PI
	MapBuilder._lamp(n, Vector3(p.x - 18, 0, p.z + 18), Color("#ffcf7a"))
	MapBuilder._lamp(n, Vector3(p.x + 18, 0, p.z + 18), Color("#ffcf7a"))
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		_sign_at(n, Vector2(p.x, p.z + 20), "Snowman Park", 0.0, 2.6, 1.2)
	Townsfolk.spawn_crowd(n, Rect2(p.x - 14, p.z - 14, 28, 28), 3, 7171)
	Props.set_vis_range(n, 500.0)
	pois.append(["Snowman Park", Vector2(p.x, p.z), "poi"])


static func _toy_workshop(d: Node3D, pref: Vector2, at := Vector3.INF) -> void:
	var p := at if at != Vector3.INF else _find_spot(pref, 20.0, 3.0, 27.0)   # --- rh1 seat --- at: built right there (its frame on the new map)
	if p == Vector3.INF:
		return
	_claim(p, 20.0)
	var n := Node3D.new()
	n.name = "ToyWorkshop"
	d.add_child(n)
	for i in 6:
		var a := float(i) / 6.0 * TAU + 0.3
		var q := p + Vector3(cos(a) * 13.0, 0, sin(a) * 13.0)
		var gh := Props.load_model(HOL + ("gingerbread_house_decorated.glb" if i % 2 == 0 else "gingerbread_house.glb"), 4.2, 0.8)
		if gh:
			n.add_child(gh)
			gh.position = Vector3(q.x, MapBuilder.height(q.x, q.z), q.z)
			gh.rotation.y = atan2(p.x - q.x, p.z - q.z)
			MapBuilder._box_collider_for(gh, n)
	var tree := Props.load_model(HOL + "christmas_tree_decorated.glb", 1.8, 0.5)
	if tree:
		n.add_child(tree)
		tree.position = p
	for i in 5:
		var gp := Props.load_model(PROPS + "gift_pile.glb", 1.3, 0.2)
		if gp:
			n.add_child(gp)
			var a2 := float(i) / 5.0 * TAU
			gp.position = p + Vector3(cos(a2) * 5.5, 0, sin(a2) * 5.5)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		_sign_at(n, Vector2(p.x, p.z + 22), "Elf Toy Workshop", 0.0, 2.8, 1.3)
	Townsfolk.spawn_crowd(n, Rect2(p.x - 8, p.z - 8, 16, 16), 3, 7272)
	Props.set_vis_range(n, 600.0)
	pois.append(["Elf Toy Workshop", Vector2(p.x, p.z), "poi"])


static func _tree_farm(d: Node3D, pref: Vector2) -> void:
	var p := _find_spot(pref, 24.0, 3.0, 31.0)
	if p == Vector3.INF:
		return
	_claim(p, 24.0)
	var n := Node3D.new()
	n.name = "TreeFarm"
	d.add_child(n)
	var xfs: Array = []
	for ix in 8:
		for iz in 6:
			var x := p.x - 19.0 + ix * 5.4
			var z := p.z - 16.0 + iz * 5.4
			xfs.append(MapDressing._xf(x, z, float(ix * 7 + iz) * 0.9, 0.55 + float((ix * 3 + iz) % 4) * 0.12, -0.05))
	MapDressing.scatter(n, HOL + "christmas_tree_withoutLights.glb", xfs, 0.6, true, 450.0)
	var barn := Props.load_model(HEX + "building_grain.glb", 3.6, 1.0)
	if barn:
		n.add_child(barn)
		barn.position = Vector3(p.x + 15, MapBuilder.height(p.x + 15, p.z + 14), p.z + 14)
		MapBuilder._box_collider_for(barn, n)
	_sign_at(n, Vector2(p.x, p.z + 23), "Evergreen Acres\nU-Cut Christmas Trees", 0.0, 2.6, 1.2)
	pois.append(["Evergreen Acres Tree Farm", Vector2(p.x, p.z), "poi"])


## Ice-fishing holes on Frosty Pond (one by each hut + three in the open ice).
static func fish_spots() -> Array[Vector3]:
	if MapPlan.on():   # --- rh2 seat --- the new map: huts on Glimmerfrost Lake and holes on the Silverrun (scripts/ext/rh2/rh2_fishing.gd)
		return (load("res://scripts/ext/rh2/rh2_fishing.gd") as GDScript).call("spots")
	var out: Array[Vector3] = []
	for i in 5:
		var a := float(i) / 5.0 * TAU + 0.6
		var q := MapBuilder.POND_C + Vector2(cos(a), sin(a)) * 9.6
		out.append(Vector3(q.x, MapBuilder.height(q.x, q.y), q.y))
	for i in 3:
		var a2 := float(i) / 3.0 * TAU + 0.25
		var q2 := MapBuilder.POND_C + Vector2(cos(a2), sin(a2)) * 4.2
		out.append(Vector3(q2.x, MapBuilder.height(q2.x, q2.y), q2.y))
	return out


## Little colored huts out on the frozen pond.
static func _ice_huts(d: Node3D) -> void:
	var n := Node3D.new()
	n.name = "IceHuts"
	d.add_child(n)
	var cols := [Color("#c8473d"), Color("#3d6fb6"), Color("#d9a92c"), Color("#2e8b57"), Color("#d6742a")]
	var trim := Props.vc_begin()
	var cream := Color("#f1ede2")
	for i in 5:
		var a := float(i) / 5.0 * TAU + 0.6
		var q := MapBuilder.POND_C + Vector2(cos(a), sin(a)) * 13.0
		var y := MapBuilder.height(q.x, q.y)
		# the gable end with the door looks at the hut's fishing hole (towards the middle of the pond)
		var yaw := atan2(-cos(a), -sin(a))
		var hb := Basis(Vector3.UP, yaw)
		var hc := Vector3(q.x, y, q.y)
		var hut := Props.box(Vector3(2.2, 2.2, 2.2), cols[i], hc + Vector3(0, 1.1, 0), n, 0.4)
		hut.rotation.y = yaw
		var roof := Props.prism(Vector3(2.6, 1.0, 2.6), Color("#f4f4f4"), hc + Vector3(0, 2.7, 0), n, 1.0)
		roof.rotation.y = yaw
		Props.collider_box(Vector3(2.2, 2.4, 2.2), Transform3D(hb, hc + Vector3(0, 1.2, 0)), n)
		# plank door with a cream frame and handle, a small warm window, corner boards, a stovepipe
		Props.vc_box(trim, Vector3(1.0, 1.72, 0.06), Transform3D(hb, hc + hb * Vector3(0, 0.86, 1.11)), cream)
		Props.vc_box(trim, Vector3(0.8, 1.6, 0.08), Transform3D(hb, hc + hb * Vector3(0, 0.8, 1.12)), Color("#5b4636"))
		Props.vc_box(trim, Vector3(0.07, 0.07, 0.07), Transform3D(hb, hc + hb * Vector3(0.27, 0.85, 1.18)), Color("#c9a24a"))
		Props.vc_box(trim, Vector3(0.06, 0.74, 0.84), Transform3D(hb, hc + hb * Vector3(1.11, 1.3, 0.0)), cream)
		Props.vc_box(trim, Vector3(0.08, 0.58, 0.68), Transform3D(hb, hc + hb * Vector3(1.12, 1.3, 0.0)), Color("#ffdf9a"))
		Props.vc_box(trim, Vector3(0.1, 0.58, 0.05), Transform3D(hb, hc + hb * Vector3(1.13, 1.3, 0.0)), cream)
		for cxs in [-1.0, 1.0]:
			for czs in [-1.0, 1.0]:
				Props.vc_box(trim, Vector3(0.16, 2.2, 0.16), Transform3D(hb, hc + hb * Vector3(cxs * 1.06, 1.1, czs * 1.06)), cream)
		Props.vc_box(trim, Vector3(0.2, 1.1, 0.2), Transform3D(hb, hc + hb * Vector3(-0.6, 3.0, -0.5)), Color("#3a3d42"))
		Props.vc_box(trim, Vector3(0.32, 0.08, 0.32), Transform3D(hb, hc + hb * Vector3(-0.6, 3.58, -0.5)), Color("#2b2d31"))
		# a small warm glow by the door corner after dark (lights the door and the window side)
		MapBuilder._night_light(n, hc + hb * Vector3(1.5, 1.7, 1.6), Color("#ffc98a"), 1.0, 6.5)
	Props.vc_commit(trim, n, 0.25, 160.0)
	# one "ice fish" prompt per hole (the holes themselves are drawn on top of the ice by the fishing code)
	for sp in fish_spots():
		var spot := sp
		Interactable.make(n, sp + Vector3(0, 0.6, 0), 2.4,
			func(p: Node) -> String:
				var pl := p as Player
				if pl == null or pl.state != "walk" or pl.seat_vehicle or pl.carrying != "":
					return ""
				return "E: Ice fish (catch fish to sell)",
			func(p: Node) -> void:
				var pl := p as Player
				if pl:
					pl.start_fishing(spot))
	pois.append(["Ice fishing", MapBuilder.POND_C + Vector2(0, -6), "fun"])
	stats.landmarks += 1


## Hot cocoa carts by the roads.
static func _cocoa_stands(d: Node3D) -> void:
	var spots := [Vector2(-120, 12), Vector2(-20, -12), Vector2(70, 12), Vector2(-60, -135), Vector2(20, 120), Vector2(140, 75), Vector2(-150, 60), Vector2(255, 105)]
	for s in spots:
		var p := _find_spot(s, 2.5, 1.0, 7.0)
		if p == Vector3.INF:
			continue
		_take(_around(Vector2(p.x, p.z), 3.0))
		var cart := Props.box(Vector3(2.4, 1.1, 1.2), Color("#8e5a3c"), p + Vector3(0, 0.55, 0), d, 0.2)
		cart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cup := Props.load_model(HOL + "hot_chocolate_decorated.glb", 2.2, 0.0)
		if cup:
			d.add_child(cup)
			cup.position = p + Vector3(0, 1.1, 0)
		var umb := Props.kenney("city-kit-commercial", "detail-parasol-a", MapBuilder.TOWN_SCALE * 0.5, 0.6)
		if umb:
			d.add_child(umb)
			umb.position = p + Vector3(0.9, 0, 0.6)
		Props.collider_box(Vector3(2.4, 1.2, 1.2), Transform3D(Basis(), p + Vector3(0, 0.6, 0)), d)
