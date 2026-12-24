class_name MapBuilder
extends RefCounted
## Builds the snowy greybox map: ground, roads, ranch, Old Town block, plaza, pond, forest.
## Everything is deterministic so every peer builds the identical world.

const HALF := 450.0
const GRID := 6.0
## Parked scenery cars (KayKit models at scale 4): the tyres reach 0.061 x scale below the model's zero point.
const SCENERY_CAR_LIFT := 0.244
const ROAD_W := 10.0
const LOOP_C := Vector2(40, 0)
const LOOP_R := Vector2(170, 128)
const MAIN_FROM := -172.0
const MAIN_TO := 330.0
const RANCH := RanchSpots.AREA   # every ranch spot lives in scripts/ranch_spots.gd
const TOWN := Rect2(92, -62, 166, 124)
const EXTRA_FLAT := [
	Rect2(-62, -104, 154, 78),   # Maple Lane neighborhood
	Rect2(258, -52, 96, 104),    # Newer City
	Rect2(-86, 20, 70, 68),      # Snowberry Farm
	Rect2(-268, -128, 104, 60),  # fields north of the ranch
	Rect2(-268, 66, 104, 62),    # fields + orchard south of the ranch
	Rect2(120, -158, 76, 48),    # horse auction
	Rect2(2, 134, 40, 22),       # grandstand
	Rect2(54, 14, 42, 92),       # Candy Cane Court
	Rect2(-104, -44, 22, 34),    # chapel
	Rect2(-20, 54, 26, 24),      # pond warming hut
	Rect2(-102, -272, 244, 104), # Pinewood Heights (north suburb)
	Rect2(-82, 172, 244, 100),   # Riverside (south suburb)
	Rect2(262, -152, 66, 304),   # east avenue (Newer City shops)
	Rect2(-186, -318, 70, 56),   # North Pole Lodge
	Rect2(200, -134, 140, 30),   # train station + tracks
	Rect2(270, 214, 60, 40),     # lumber mill
	Rect2(170, -322, 70, 50),    # campground
	Rect2(-322, 212, 110, 112),  # sled hill (keeps trees off the slope; the hill itself stays)
	Rect2(92, -64, 162, 30),     # Old Town back street
	Rect2(92, -88, 18, 18),      # water tower
]
const FARM_FLAT_R := 30.0
const SIDE_ROADS := [
	# [points, width, surface, color]
	[[Vector2(0, -4), Vector2(0, -104)], 8.0, "asphalt"],         # Holly Street
	[[Vector2(-62, -66), Vector2(92, -66)], 8.0, "asphalt"],      # Maple Lane
	[[Vector2(150, -94), Vector2(150, -124)], 6.0, "dirt"],       # auction drive
	[[Vector2(-60, 4), Vector2(-60, 30)], 6.0, "dirt"],           # Snowberry drive
	[[Vector2(75, 4), Vector2(75, 104)], 8.0, "asphalt"],         # Candy Cane Court
	[[Vector2(0, -104), Vector2(0, -244)], 8.0, "asphalt"],       # Holly Street north
	[[Vector2(-94, -180), Vector2(134, -180)], 8.0, "asphalt"],   # Pinewood Ave
	[[Vector2(-94, -240), Vector2(134, -240)], 8.0, "asphalt"],   # Spruce Ave
	[[Vector2(-90, -180), Vector2(-90, -240)], 8.0, "asphalt"],
	[[Vector2(130, -180), Vector2(130, -240)], 8.0, "asphalt"],
	[[Vector2(75, 104), Vector2(75, 254)], 8.0, "asphalt"],       # Riverside Rd
	[[Vector2(-74, 190), Vector2(154, 190)], 8.0, "asphalt"],     # Willow Way
	[[Vector2(-74, 250), Vector2(154, 250)], 8.0, "asphalt"],     # Birch Way
	[[Vector2(-70, 190), Vector2(-70, 250)], 8.0, "asphalt"],
	[[Vector2(150, 190), Vector2(150, 250)], 8.0, "asphalt"],
	[[Vector2(295, -150), Vector2(295, 230)], 9.0, "asphalt"],    # East Avenue
	[[Vector2(-150, 4), Vector2(-150, -282)], 7.0, "dirt"],       # North Pole road
	[[Vector2(-150, 4), Vector2(-150, 236)], 7.0, "dirt"],        # Sled Hill road
	[[Vector2(-150, 236), Vector2(-222, 262)], 7.0, "dirt"],
	[[Vector2(295, -150), Vector2(220, -290)], 6.0, "dirt"],      # campground track
	[[Vector2(96, -46), Vector2(252, -46)], 8.0, "asphalt"],      # Old Town back street (Gingerbread Lane)
	[[Vector2(100, -4), Vector2(100, -46)], 7.0, "asphalt"],
	[[Vector2(250, -4), Vector2(250, -46)], 7.0, "asphalt"],
]
const SLED_HILL := Vector2(-268, 268)
const POND_C := Vector2(30, 62)
const POND_R := 26.0
const TOWN_SCALE := 6.5

# gameplay anchor points (x, z)
const RANCH_GATE := RanchSpots.GATE
const HOUSE_POS := RanchSpots.HOUSE
const BED_POS := RanchSpots.BED
const BARN_POS := RanchSpots.BARN
## Park here (in front of the barn doors) to unload what you bought / load produce for market.
const STORAGE_POS := RanchSpots.STORAGE
const STAND_POS := RanchSpots.STAND
const FIELD_ORIGIN := RanchSpots.FIELD_ORIGIN  # (+8, +8) = middle of the 6 x 4 plots
const TREELOT_ORIGIN := RanchSpots.TREELOT_ORIGIN  # 6 x 2 lot north of the field
const PENS := RanchSpots.PENS
## --- map seat --- PLAZA, TREE_DROP and GIFT_HOUSES follow the new map (`_town_spots()`); *_TODAY keep today's.
## (--- rh1 seat --- the town square's tree, paving and benches are built round PLAZA on the plan's Old Town Plaza,
## the market stalls on the Christmas Market's pad: scripts/ext/rh1/rh1_town.gd)
const PLAZA_TODAY := Vector3(176, 0, 42)
const TREE_DROP_TODAY := Vector3(176, 0, 32)
static var PLAZA: Vector3 = _town_spot("plaza")
static var TREE_DROP: Vector3 = _town_spot("tree_drop")
const SHOP_SPOTS_TODAY := {
	# id: [x, z, facing (1 = door faces +z / south side of street is -1)]
	"general": [118, -16, 1], "diner": [140, -16, 1], "post": [162, -16, 1], "bank": [184, -16, 1],
	"livestock": [118, 16, -1], "clothes": [140, 16, -1], "gas": [40, -18, 1], "dealer": [232, 24, -1],
	"hardware": [228, -16, 1], "market": [303, -70, 0], "clinic": [287, -100, 0], "garage": [303, 70, 0],
	"realty": [287, -70, 0], "casino": [303, -100, 0], "gas2": [283, 72, 0],
}
## --- map seat --- SHOP_SPOTS is a static var: on the new map the re-housed shops answer from their pads
## (_rehouse_shop_spots(), docs/full/MAP_PLAN.md section 5); SHOP_SPOTS_TODAY keeps today's numbers.
static var SHOP_SPOTS: Dictionary = SHOP_SPOTS_TODAY.duplicate(true)
## --- rh1 seat --- the place id only while an old builder (MapExpansion, MapDressing, MapDense) builds a re-housed
## place in its today numbers inside the place's frame (scripts/ext/rh1/rh1_town.gd): height(today x, z) then answers
## the new map's ground at that spot of the pad, in the frame's heights (0 on a level pad). "" = off.
static var framed := ""
const GAS_SPOTS_TODAY := [Vector3(40, 0, -20), Vector3(283, 0, 72)]
## --- rh1 seat --- the pumps (refuel prompt): today's numbers, on the new map carried onto the gas stations' pads
static var GAS_SPOTS: Array = GAS_SPOTS_TODAY.duplicate()
const GIFT_HOUSES_TODAY := [Vector3(60, 0, -150), Vector3(212, 0, -78), Vector3(104, 0, 52), Vector3(44, 0, -146), Vector3(-66, 0, 142)]
static var GIFT_HOUSES: Array = _gift_houses()

static var _noise: FastNoiseLite = null


static func noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 1225
		_noise.frequency = 0.008
		_noise.fractal_octaves = 3
	return _noise


static func loop_point(t: float) -> Vector2:
	return LOOP_C + Vector2(cos(t) * LOOP_R.x, sin(t) * LOOP_R.y)


static func _dist_loop(p: Vector2) -> float:
	var d := p - LOOP_C
	var nx := d.x / LOOP_R.x
	var nz := d.y / LOOP_R.y
	var r := sqrt(nx * nx + nz * nz)
	var th := atan2(nz, nx)
	return absf(r - 1.0) * lerpf(LOOP_R.y, LOOP_R.x, absf(cos(th)))


static func _dist_main(p: Vector2) -> float:
	var x := clampf(p.x, MAIN_FROM, MAIN_TO)
	return Vector2(x, 0).distance_to(p)


static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return sqrt(dx * dx + dz * dz)


static func flat_dist(x: float, z: float) -> float:
	# --- map seat --- the new map (scripts/mapplan/map_plan.gd): 0 on a road corridor or a lot, else the way to the nearest corridor
	if MapPlan.on():
		return 0.0 if not MapPlan.lot_at(x, z).is_empty() else maxf(MapPlan.road_dist(x, z), 0.0)
	# --- end map seat ---
	var p := Vector2(x, z)
	var d := minf(_dist_loop(p), _dist_main(p))
	d = minf(d, _rect_dist(RANCH, p))
	d = minf(d, _rect_dist(TOWN, p))
	d = minf(d, maxf(0.0, p.distance_to(POND_C) - POND_R))
	for h in GIFT_HOUSES:
		d = minf(d, Vector2(h.x, h.z).distance_to(p) - 8.0)
	for r in EXTRA_FLAT:
		d = minf(d, _rect_dist(r, p))
	for r in Ext.flat_rects():
		d = minf(d, _rect_dist(r, p))
	for fs in MapDressing.FARMSTEADS:
		d = minf(d, maxf(0.0, Vector2(fs.x, fs.z).distance_to(p) - FARM_FLAT_R))
	for sr in side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			d = minf(d, _seg_dist(p, pts[i], pts[i + 1]))
	d = minf(d, Poi.flat_dist(p))
	return maxf(d, 0.0)


static var _all_roads: Array = []
static var _detail_mats: Dictionary = {}   # snow banks / ruts: one shared material per colour and surface


## SIDE_ROADS plus the roads of the feature seats (scripts/ext). Use this instead of SIDE_ROADS.
static func side_roads() -> Array:
	# --- map seat --- the new map: every road piece of the plan in the old shape [points, width, surface]
	if MapPlan.on():
		return MapPlan.side_roads_compat()
	# --- end map seat ---
	if _all_roads.is_empty():
		_all_roads = SIDE_ROADS + Ext.roads()
	return _all_roads


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func ground_color(x: float, z: float) -> Color:
	var n := noise().get_noise_2d(x * 2.3 + 100.0, z * 2.3)
	var c := Color("#dde5ef").lerp(Color("#c3cfdf"), clampf(n * 1.6 + 0.35, 0.0, 1.0))
	# a few patches of winter grass poking through
	var g := noise().get_noise_2d(x * 5.0 - 300.0, z * 5.0)
	if g > 0.32:
		c = c.lerp(Color("#9fb18d"), clampf((g - 0.32) * 3.0, 0.0, 0.55))
	# muddy, trodden snow in the ranch yard
	if RANCH.has_point(Vector2(x, z)):
		c = c.lerp(Color("#c9bfae"), 0.35)
	return c


## --- rh2 seat --- the top of Sled Hill: SLED_HILL today; on the new map the highest ground behind the sled hill's
## pad (searched once in the plan's ground, scripts/ext/rh2/rh2_places.gd).
static var _sled_top := Vector2.INF


static func sled_top() -> Vector2:
	if not MapPlan.rehoused("sledhill"):
		return SLED_HILL
	if _sled_top == Vector2.INF:
		_sled_top = (load("res://scripts/ext/rh2/rh2_places.gd") as GDScript).call("find_sled_top")
	return _sled_top


## --- rh2 seat --- while a re-housed place is built in today's numbers inside its frame (scripts/ext/rh2/rh2_places.gd),
## height() answers in that frame: the plan's ground under the point, as a height above the frame's floor.
static var frame_on := false
static var frame_xf := Transform3D.IDENTITY
static var frame_inv := Transform3D.IDENTITY


static func height(x: float, z: float) -> float:
	if framed != "":   # --- rh1 seat --- an old builder working in a place's today numbers inside its frame:
		var fw := MapPlan.from_today(framed, Vector3(x, 0.0, z))   # the ground there, in the frame's own heights
		return MapPlan.height(fw.x, fw.z) - MapPlan.rehouse_xf(framed).origin.y
	# --- map seat --- the new map answers for the whole game (336 callers keep calling this)
	if MapPlan.on():
		if frame_on:   # --- rh2 seat ---
			var w := frame_xf * Vector3(x, 0.0, z)
			return (frame_inv * Vector3(w.x, MapPlan.height(w.x, w.z), w.z)).y
		return MapPlan.height(x, z)
	# --- end map seat ---
	var m := smoothstep(10.0, 48.0, flat_dist(x, z))
	var h := noise().get_noise_2d(x, z) * 14.0 * m + noise().get_noise_2d(x * 3.1, z * 3.1) * 1.2 * m
	# Sled Hill: a big smooth bump in the south-west
	var sh := Vector2(x, z).distance_to(SLED_HILL)
	h += 26.0 * exp(-(sh * sh) / (2.0 * 42.0 * 42.0))
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(362.0, 448.0, edge) * 45.0
	# frozen pond basin
	var pd := Vector2(x, z).distance_to(POND_C)
	if pd < POND_R + 6.0:
		h -= (1.0 - smoothstep(POND_R - 4.0, POND_R + 6.0, pd)) * 0.6
	return Poi.shape(x, z, h + Ext.height_offset(x, z))


# ======================================================================== build
static func build(root: Node3D) -> void:
	# Ext.lap(...) only reads the clock: it tells the "[yard]" report where the build time went
	# --- map seat --- the new map (start with `-- --newmap` until the lead flips MapPlan.DEFAULT_ON): ground, roads,
	# lots and traffic come from scripts/mapplan/plan_world.gd; the feature seats still build their own places.
	# With `--yard` too, plan_world builds only the plan's ranch corner (scripts/mapplan/plan_yard.gd).
	_rehouse_shop_spots()   # SHOP_SPOTS for this map (today's numbers unless the new map re-houses a shop)
	if MapPlan.on():
		(load("res://scripts/mapplan/plan_world.gd") as GDScript).call("build", root)
		Ext.lap("new map: ground, roads" + (" (yard corner)" if Settings.cl_yard else ", lots, traffic"))
		_build_ranch(root)   # today's ranch, unchanged: the plan puts its gate at (-168, 0) and its clearing at height 0
		Ext.lap("ranch: lights, pond, yard")
		if not Settings.cl_yard:
			_build_rehoused_shops(root)   # the town shops that stand on their pads (re-housing, MAP_PLAN.md 5)
			(load("res://scripts/ext/rh1/rh1_town.gd") as GDScript).call("build", root)   # --- rh1 seat --- the town's other places
			(load("res://scripts/ext/rh2/rh2_places.gd") as GDScript).call("build", root)   # --- rh2 seat --- the country places on their pads
		Ext.build(root)
		DrawLod.apply_next_frame(root)
		return
	# --- end map seat ---
	if Settings.cl_yard:   # --- yard --- the small test world
		_build_yard(root)
		return
	_build_ground(root)
	Ext.lap("ground")
	_build_roads(root)
	Ext.lap("roads")
	_build_pond(root)
	Ext.lap("pond")
	_build_ranch(root)
	Ext.lap("ranch: lights, pond, yard")
	_build_town(root)
	Ext.lap("town")
	Poi.build(root)
	Ext.lap("places (Poi)")
	MapDressing.build(root)
	Ext.lap("map dressing")
	Ext.build(root)
	_build_bounds(root)
	Ext.lap("bounds")
	# small still things get a draw distance by their size (one frame later, when the whole world stands)
	DrawLod.apply_next_frame(root)


# --- yard --- the test world of `--yard`: a patch of today's ground with the ranch on it, the seats that
# hold game logic, invisible walls round the patch. No roads, pond, towns, places, dressing.
## The patch of ground that exists with --yard: the ranch land and 200 m around it (inside the map).
static func yard_rect() -> Rect2:
	if MapPlan.on():   # --- map seat --- the new map's yard: the ranch plot, its wild belt, the market corner
		return MapPlan.yard_rect()
	var a := RanchSpots.AREA.grow(200.0)
	var x0 := maxf(a.position.x, -HALF)
	var z0 := maxf(a.position.y, -HALF)
	return Rect2(x0, z0, minf(a.end.x, HALF) - x0, minf(a.end.y, HALF) - z0)


static func _build_yard(root: Node3D) -> void:
	# HOOK for the new map (`--newmap`, owned by the map planner): with both flags, build the plan's ranch
	# plot and its drive here instead of today's ranch, and give yard_rect() the plot's rectangle.
	var patch := yard_rect()
	_build_ground(root, patch)
	Ext.lap("ground (yard patch)")
	_build_ranch(root)
	Ext.lap("ranch: lights, pond, yard")
	Ext.build(root)
	# invisible walls so nobody walks or drives off the patch
	var c := patch.get_center()
	for side: Array in [[Vector3(c.x, 20, patch.position.y), Vector3(patch.size.x, 60, 2)], [Vector3(c.x, 20, patch.end.y), Vector3(patch.size.x, 60, 2)],
			[Vector3(patch.position.x, 20, c.y), Vector3(2, 60, patch.size.y)], [Vector3(patch.end.x, 20, c.y), Vector3(2, 60, patch.size.y)]]:
		Props.collider_box(side[1], Transform3D(Basis(), side[0]), root)
	Ext.lap("bounds")
	DrawLod.apply_next_frame(root)


## patch: build only this rectangle of the ground (--yard); empty = the whole map, exactly as before.
static func _build_ground(root: Node3D, patch: Rect2 = Rect2()) -> void:
	var n := int(HALF * 2.0 / GRID) + 1
	var nz := n
	var gx0 := -HALF
	var gz0 := -HALF
	if patch.has_area():   # --- yard --- the same grid points as the whole map, fewer of them
		gx0 = floorf(patch.position.x / GRID) * GRID
		gz0 = floorf(patch.position.y / GRID) * GRID
		n = int(ceilf((patch.end.x - gx0) / GRID)) + 1
		nz = int(ceilf((patch.end.y - gz0) / GRID)) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in nz:
		for ix in n:
			var x := gx0 + ix * GRID
			var z := gz0 + iz * GRID
			st.set_uv(Vector2(x, z) * 0.05)
			st.set_color(ground_color(x, z))
			st.add_vertex(Vector3(x, height(x, z) - Poi.ground_cut(x, z), z))
	for iz in nz - 1:
		for ix in n - 1:
			var i := iz * n + ix
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + n)
			st.add_index(i + 1)
			st.add_index(i + n + 1)
			st.add_index(i + n)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	var gm: Material = Toon.mat(Color("#dfe7f0"), 1.0)
	if Toon.shader():
		var sm := ShaderMaterial.new()
		sm.shader = Toon.shader()
		sm.set_shader_parameter("albedo", Color.WHITE)
		sm.set_shader_parameter("use_vertex_color", true)
		sm.set_shader_parameter("snow_receive", 0.55)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("detail_mode", 1)
		gm = sm
	mi.material_override = gm
	root.add_child(mi)
	var sb := StaticBody3D.new()
	sb.name = "GroundBody"
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	root.add_child(sb)


## row: RoadLook row (-2 = register this road now, for roads built outside _build_roads); walk: sidewalk paving.
static func _ribbon(points: PackedVector2Array, width: float, y_off: float, color: Color, closed: bool, root: Node3D, surface: String, collide: bool, row: int = -2, walk: bool = false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := points.size()
	var segs := count if closed else count - 1
	var lefts: Array = []
	var rights: Array = []
	var along: Array = []   # metres along the road, for the surface detail (UV.y)
	var acc := 0.0
	for i in count:
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		along.append(acc)
		var p := points[i]
		var prev := points[(i - 1 + count) % count] if (closed or i > 0) else p
		var nxt := points[(i + 1) % count] if (closed or i < count - 1) else p
		var dir := (nxt - prev).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var l := p + nrm * width * 0.5
		var r := p - nrm * width * 0.5
		lefts.append(Vector3(l.x, height(l.x, l.y) + y_off, l.y))
		rights.append(Vector3(r.x, height(r.x, r.y) + y_off, r.y))
	for i in segs:
		var j := (i + 1) % count
		var a: Vector3 = lefts[i]
		var b: Vector3 = rights[i]
		var c: Vector3 = lefts[j]
		var d: Vector3 = rights[j]
		var va: float = along[i]
		var vb: float = along[j] if j != 0 else acc + points[0].distance_to(points[count - 1])
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0, va))
		st.add_vertex(a)
		st.set_uv(Vector2(1, va))
		st.add_vertex(b)
		st.set_uv(Vector2(0, vb))
		st.add_vertex(c)
		st.set_uv(Vector2(1, va))
		st.add_vertex(b)
		st.set_uv(Vector2(1, vb))
		st.add_vertex(d)
		st.set_uv(Vector2(0, vb))
		st.add_vertex(c)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if collide and (surface == "asphalt" or surface == "dirt") and RoadLook.enabled():
		# the road look (scripts/road_look.gd): drawn on this same mesh, the surface does not move
		if row == -2 and not walk:
			row = RoadLook.add(points, width, closed, 0.5, 0)
			RoadLook.finish(row, row + 1)
		var kind := RoadLook.KIND_WALK if walk else (RoadLook.KIND_DIRT if surface == "dirt" else RoadLook.KIND_ASPHALT)
		RoadLook.apply(mi, kind, color, row if not walk else -1, width)
	else:
		var rm := Toon.mat(color, 0.0)
		if rm is ShaderMaterial:
			var key := "%s|%s" % [color.to_html(), surface]
			if not _detail_mats.has(key):
				var dm := (rm as ShaderMaterial).duplicate() as ShaderMaterial
				dm.set_shader_parameter("detail_mode", {"asphalt": 2, "dirt": 3, "snow": 1}.get(surface, 0))
				_detail_mats[key] = dm
			rm = _detail_mats[key]
		mi.material_override = rm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface", surface)
		var cs := CollisionShape3D.new()
		var shape := mesh.create_trimesh_shape()
		(shape as ConcavePolygonShape3D).backface_collision = true
		cs.shape = shape
		sb.add_child(cs)
		root.add_child(sb)


static func _dashes(points: PackedVector2Array, closed: bool, root: Node3D) -> void:
	# dashed center line, built as one mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := points.size()
	var segs := count if closed else count - 1
	for i in segs:
		if i % 2 == 1:
			continue
		var a := points[i]
		var b := points[(i + 1) % count]
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x) * 0.12
		var m := a.lerp(b, 0.15)
		var e := a.lerp(b, 0.85)
		var ya := height(m.x, m.y) + 0.09
		var yb := height(e.x, e.y) + 0.09
		var v := [Vector3(m.x + nrm.x, ya, m.y + nrm.y), Vector3(m.x - nrm.x, ya, m.y - nrm.y), Vector3(e.x + nrm.x, yb, e.y + nrm.y), Vector3(e.x - nrm.x, yb, e.y - nrm.y)]
		st.set_normal(Vector3.UP)
		st.add_vertex(v[0]); st.add_vertex(v[1]); st.add_vertex(v[2])
		st.add_vertex(v[1]); st.add_vertex(v[3]); st.add_vertex(v[2])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#f2c94c"), 0.0, 0.2)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _build_roads(root: Node3D) -> void:
	var asphalt := Color("#5d6470")
	var bank := Color("#f7f9fc")
	var look := RoadLook.enabled()
	var loop := PackedVector2Array()
	for i in 160:
		loop.append(loop_point(float(i) / 160.0 * TAU))
	var main := PackedVector2Array()
	var x := MAIN_FROM
	while x <= MAIN_TO:
		main.append(Vector2(x, 0))
		x += 4.0
	var drive := PackedVector2Array()
	for i in 12:
		drive.append(Vector2(-172.0 - i * 4.0, 0))
	var side := PackedVector2Array()
	for i in 12:
		side.append(Vector2(176, 4 + i * 3.0))
	var side_pts: Array = []
	for sr in side_roads():
		var pts := PackedVector2Array()
		var a: Vector2 = sr[0][0]
		var b: Vector2 = sr[0][1]
		var n := maxi(2, int(a.distance_to(b) / 4.0))
		for i in n + 1:
			pts.append(a.lerp(b, float(i) / float(n)))
		side_pts.append(pts)
	# road look: every road is known before any is drawn, so junctions come out clean (scripts/road_look.gd)
	var rows: Array = []
	var row_loop := -1
	var row_main := -1
	var row_drive := -1
	var row_side := -1
	if look:
		RoadLook.reset()
		var town := RoadLook.F_CENTRE | RoadLook.F_EDGES | RoadLook.F_MANHOLES
		row_main = RoadLook.add(main, ROAD_W, false, 5.0, town | RoadLook.F_ARROWS)
		row_loop = RoadLook.add(loop, ROAD_W, true, 4.0, RoadLook.F_CENTRE | RoadLook.F_EDGES)
		var n_own := SIDE_ROADS.size()
		for k in side_roads().size():
			var sr: Array = side_roads()[k]
			var w := float(sr[1])
			var dirt: bool = sr[2] == "dirt"
			var fl := 0
			if not dirt:
				fl = (RoadLook.F_CENTRE | RoadLook.F_EDGES if w >= 7.0 else RoadLook.F_EDGES) | RoadLook.F_MANHOLES
				if k >= n_own:
					# roads of the feature seats: map_dressing does not paint their junctions, the shader does
					var mid: Vector2 = ((sr[0][0] as Vector2) + (sr[0][1] as Vector2)) * 0.5
					var city := Rect2(165, 222, 205, 145).has_point(mid)
					fl |= RoadLook.F_ZEBRA_ROOM
					if not city:
						# (city crossings: the city paints zebras, the traffic lights get their own stop lines)
						fl |= RoadLook.F_ZEBRA | RoadLook.F_STOPS
					if w >= 10.0:
						fl |= RoadLook.F_ARROWS
			rows.append(RoadLook.add(side_pts[k], w, false, (0.5 if dirt else 1.0) + w * 0.01, fl))
		row_drive = RoadLook.add(drive, 7.0, false, 0.4, 0)
		row_side = RoadLook.add(side, 8.0, false, 1.08, RoadLook.F_CENTRE | RoadLook.F_EDGES | RoadLook.F_MANHOLES)
		RoadLook.finish()
	# loop
	_ribbon(loop, ROAD_W + 3.0, 0.04, bank, true, root, "snow", false)
	_ribbon(loop, ROAD_W, 0.07, asphalt, true, root, "asphalt", true, row_loop)
	if not look:
		_dashes(loop, true, root)
	# main street
	_ribbon(main, ROAD_W + 3.0, 0.045, bank, false, root, "snow", false)
	_ribbon(main, ROAD_W, 0.075, asphalt, false, root, "asphalt", true, row_main)
	if not look:
		_dashes(main, false, root)
	# side streets (neighborhood, farm and auction drives) + roads of the feature seats
	for k in side_roads().size():
		var sr: Array = side_roads()[k]
		var pts: PackedVector2Array = side_pts[k]
		var is_dirt: bool = sr[2] == "dirt"
		_ribbon(pts, float(sr[1]) + 2.5, 0.05, bank, false, root, "snow", false)
		_ribbon(pts, float(sr[1]), 0.085, Color("#8a7a66") if is_dirt else asphalt, false, root, String(sr[2]), true, rows[k] if look else -1)
		if not is_dirt and not look:
			_dashes(pts, false, root)
	# ranch driveway + town plaza side street
	_ribbon(drive, 9.0, 0.06, Color("#cfc6b8"), false, root, "snow", false)
	_ribbon(drive, 7.0, 0.08, Color("#c9bba6"), false, root, "dirt", true, row_drive)
	# two worn wheel tracks with packed snow between them (a country drive, not a flat slab)
	for off in [-1.35, 1.35]:
		var rut := PackedVector2Array()
		for dp in drive:
			rut.append(dp + Vector2(0, off))
		_ribbon(rut, 1.1, 0.095, RANCH_GRAVEL.darkened(0.08), false, root, "dirt", false)
	_ribbon(side, 8.0, 0.08, asphalt, false, root, "asphalt", true, row_side)
	# town sidewalks
	for s in [-1, 1]:
		var walk := PackedVector2Array()
		# the north walk carries on across the two side streets at its ends, so they get a raised crossing too
		var xx := 94.0 if s < 0 else 100.0
		var x_end := 256.0 if s < 0 else 250.0
		while xx <= x_end:
			walk.append(Vector2(xx, s * 8.5))
			xx += 6.0
		_ribbon(walk, 4.0, 0.12, Color("#c9cdd6"), false, root, "asphalt", true, -1, true)
	if look:
		RoadLook.build_posts(root)
		RoadLook.build_signal_marks(root)


static func _build_pond(root: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = POND_R
	cm.bottom_radius = POND_R
	cm.height = 0.2
	cm.radial_segments = 48
	mi.mesh = cm
	mi.material_override = Toon.ice_mat(Vector4(POND_C.x, POND_C.y, POND_R, 5.0))
	mi.position = Vector3(POND_C.x, -0.05, POND_C.y)
	root.add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.set_meta("surface", "ice")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = POND_R
	cyl.height = 0.2
	cs.shape = cyl
	sb.add_child(cs)
	sb.position = mi.position
	root.add_child(sb)
	_sign(root, Vector3(POND_C.x, 0, POND_C.y - POND_R - 4), "Frosty Pond\nIce fishing & drifting", 0.0)


# ---------------------------------------------------------------- ranch
static func _build_ranch(root: Node3D) -> void:
	var r := Node3D.new()
	r.name = "Ranch"
	root.add_child(r)
	# --- start seat --- the finished house and barn (with their colliders, sign and chimney) sit under one node:
	# the run-down start (scripts/ext/start/start_world.gd) takes it away and stands the broken ones there
	var fin := Node3D.new()
	fin.name = "FinishedRanch"
	r.add_child(fin)
	# --- end start seat ---
	# house
	var house := Props.kenney("city-kit-suburban", "building-type-b", TOWN_SCALE, 1.0, Color("#fbe9cc"))
	if house:
		fin.add_child(house)
		house.position = HOUSE_POS
		house.rotation.y = PI * 0.5
		_box_collider_for(house, fin)
	else:
		Props.box(Vector3(10, 6, 10), Color("#c08552"), HOUSE_POS + Vector3(0, 3, 0), fin)
		Props.collider_box(Vector3(10, 6, 10), Transform3D(Basis(), HOUSE_POS + Vector3(0, 3, 0)), fin)
	_sign(fin, HOUSE_POS + (Vector3(9, 0, 8) if not RanchSpots.V2 else Vector3(10, 0, -5.5)), "Ranch House\n(sleep here)", PI * 0.5)
	# barn: cartoon red gambrel barn (Quaternius, CC0), doors facing the yard (+x)
	var bp := BARN_POS
	var barn := Props.load_model("res://assets/models/cartoon/quaternius-farm-buildings/barn.glb", 1.6, 1.0)
	if barn:
		fin.add_child(barn)
		barn.position = bp
		barn.rotation.y = PI * 0.5
		_box_collider_for(barn, fin)
	else:
		Props.box(Vector3(12, 7, 14), Color("#b5403a"), bp + Vector3(0, 3.5, 0), fin)
		Props.prism(Vector3(13, 4.5, 14.6), Color("#7a2f2c"), bp + Vector3(0, 9.25, 0), fin)
		Props.collider_box(Vector3(12, 7, 14), Transform3D(Basis(), bp + Vector3(0, 3.5, 0)), fin)
	_ranch_hero(r, house, barn)
	if house:
		_chimney(fin, house, 0.3, 1.35)
	# fences around pens (--- start seat --- under "FinishedPens": a run-down ranch has no pens yet)
	var pens := Node3D.new()
	pens.name = "FinishedPens"
	r.add_child(pens)
	for pen in PENS:
		var rect: Rect2 = PENS[pen]
		_fence_rect(pens, rect, pen)
		_sign(pens, Vector3(rect.position.x + rect.size.x * 0.5, 0, rect.position.y - 1.5), _pen_title(pen), 0.0, 0.8)
	# soil field border (layout V2 draws four beds with paths instead: scripts/ranch_v2.gd)
	if not RanchSpots.V2:
		Props.box(Vector3(17.0, 0.05, 11.8), Color("#6f5644"), Vector3(-214.5, 0.03, -38.1), r, 0.25)
	else:
		Ext.lap("ranch: house, barn, gate arch, pen fences")
		RanchV2.build(r, _world_aabb(house) if house else AABB())


## Ranch hero area (the first thing a new player sees): log arch with the ranch name over the drive,
## railed drive with lanterns, a gravel turnaround around a big decorated tree, paths to the house,
## barn, field and pens, and lived-in props. Cheap: merged vertex-colour meshes + a few lights.
const RANCH_GRAVEL := Color("#a28d73")
const YARD_C := RanchSpots.YARD_C
const YARD_R := RanchSpots.YARD_R


static func _ranch_hero(r: Node3D, house: Node3D, barn: Node3D) -> void:
	var gravel := Toon.mat(RANCH_GRAVEL, 0.0)
	if gravel is ShaderMaterial:
		gravel = (gravel as ShaderMaterial).duplicate()
		(gravel as ShaderMaterial).set_shader_parameter("detail_mode", 3)
	# --- gravel turnaround + paths (decals just above the flat yard)
	_disc(r, YARD_C, YARD_R + 1.0, 0.055, Toon.mat(Color("#cfc6b8"), 0.0), 40)
	_disc(r, YARD_C, YARD_R, 0.075, gravel, 40)
	SolidGround.disc(r, YARD_C, YARD_R + 1.0, 0.055, "snow")   # tyres and boots stand on the gravel you see
	SolidGround.disc(r, YARD_C, YARD_R, 0.075, "dirt")
	var paths := [
		[Vector2(-229, -9), Vector2(-234, -18), Vector2(-238.5, -27)],    # house porch
		[Vector2(-229, 9), Vector2(-235, 20), Vector2(-240, 27)],         # barn doors
		[Vector2(-217, -7), Vector2(-214, -18), Vector2(-214, -31)],      # field
		[Vector2(-218, 7), Vector2(-212, 15), Vector2(-200, 17.5), Vector2(-192, 17.5)],  # pens
	]
	for pth in ([] if RanchSpots.V2 else paths):   # (V2: RanchSpots.PATHS, drawn by RanchV2)
		var pts := PackedVector2Array()
		for i in (pth as Array).size() - 1:
			var a: Vector2 = pth[i]
			var b: Vector2 = pth[i + 1]
			var n := maxi(1, int(a.distance_to(b) / 2.0))
			for k in n:
				pts.append(a.lerp(b, float(k) / float(n)))
		pts.append((pth as Array)[-1])
		_ribbon(pts, 4.0, 0.058, Color("#cfc6b8"), false, r, "snow", true)
		_ribbon(pts, 2.8, 0.072, RANCH_GRAVEL, false, r, "dirt", true)
	# --- island in the middle of the turnaround: snowy bed, stone ring, the ranch Christmas tree
	var st := Props.vc_begin()
	for i in 22:
		var a := float(i) / 22.0 * TAU
		var p := YARD_C + Vector2(cos(a), sin(a)) * 3.7
		Props.vc_box(st, Vector3(0.95, 0.32, 0.55), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(p.x, 0.14, p.y)), Color("#8f939a") if i % 3 else Color("#a3a6ab"))
	_disc(r, YARD_C, 3.5, 0.2, Toon.mat(Color("#eef2f7"), 1.0), 24)
	var tree := Props.load_model("res://assets/models/cartoon/kaykit-holiday-bits/christmas_tree_decorated.glb", 1.75, 0.6)
	if tree:
		r.add_child(tree)
		tree.position = Vector3(YARD_C.x, 0.18, YARD_C.y)
		Props.set_vis_range(tree, 700.0)
	Props.collider_box(Vector3(5.0, 3.0, 5.0), Transform3D(Basis(), Vector3(YARD_C.x, 1.5, YARD_C.y)), r)
	_night_light(r, Vector3(YARD_C.x + 2.5, 4.5, YARD_C.y), Color(1.0, 0.78, 0.5), 2.2, 16.0)
	Props.vc_commit(st, r, 1.0, 600.0)
	# --- start seat --- the finished arch and the house / barn dressing hang under "FinishedRanch" (the run-down
	# start takes them away with the house and barn and stands its own leaning arch there)
	var fin: Node3D = r.get_node_or_null("FinishedRanch") as Node3D
	if fin == null:
		fin = r
	st = Props.vc_begin()
	# --- end start seat ---
	# --- the ranch arch over the drive (readable from the road AND the yard)
	var ax := RanchSpots.ARCH_X
	var wood := Color("#7b5234")
	var log_dark := Color("#5e3d27")
	for sz in [-1.0, 1.0]:
		var pz: float = sz * 5.3
		Props.vc_box(st, Vector3(0.55, 6.4, 0.55), Transform3D(Basis(), Vector3(ax, 3.2, pz)), wood)
		Props.vc_box(st, Vector3(0.75, 0.5, 0.75), Transform3D(Basis(), Vector3(ax, 0.25, pz)), Color("#8f939a"))
		Props.vc_box(st, Vector3(0.62, 0.18, 0.62), Transform3D(Basis(), Vector3(ax, 6.45, pz)), Color("#eef2f7"))
		# knee braces
		Props.vc_beam(st, Vector3(ax, 4.6, pz), Vector3(ax, 5.95, pz - sz * 1.4), 0.22, log_dark)
		Props.collider_box(Vector3(0.6, 6.4, 0.6), Transform3D(Basis(), Vector3(ax, 3.2, pz)), fin)
	Props.vc_box(st, Vector3(0.45, 0.5, 12.6), Transform3D(Basis(), Vector3(ax, 6.0, 0)), log_dark)
	Props.vc_box(st, Vector3(0.5, 0.12, 12.7), Transform3D(Basis(), Vector3(ax, 6.3, 0)), Color("#eef2f7"))
	# hanging chains + name board
	for cz in [-2.6, 2.6]:
		Props.vc_box(st, Vector3(0.06, 0.75, 0.06), Transform3D(Basis(), Vector3(ax, 5.38, cz)), Color("#3b3b3b"))
	Props.vc_commit(st, fin, 1.0, 600.0)
	_sign(fin, Vector3(ax, 0, 0), "BIG HEAD RANCH", PI * 0.5, 2.3, 4.35, "hanging")
	var wreaths: Array = []
	for sz2 in [-1.0, 1.0]:
		wreaths.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 1.0), Vector3(ax + 0.32, 3.4, sz2 * 5.3)))
		wreaths.append(Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * 1.0), Vector3(ax - 0.32, 3.4, sz2 * 5.3)))
	string_lights(fin, [[Vector3(ax + 0.3, 5.7, -5.0), Vector3(ax + 0.3, 5.7, 5.0)], [Vector3(ax - 0.3, 5.7, -5.0), Vector3(ax - 0.3, 5.7, 5.0)]], 0.25, 0.45)
	_night_light(fin, Vector3(ax + 3.0, 4.0, 0), Color(1.0, 0.8, 0.55), 1.4, 12.0)
	# --- rail fences along the drive (gap for the spawn area on the north side)
	var fst := Props.vc_begin()
	if not RanchSpots.V2:   # (V2: the parking pad opens onto the south side of the drive)
		_rail_fence(fst, r, Vector2(-180, 5.6), Vector2(-212, 5.6))
	_rail_fence(fst, r, Vector2(-180, -5.6), Vector2(-188.5, -5.6))
	_rail_fence(fst, r, Vector2(-204, -5.6), Vector2(-212, -5.6))
	Props.vc_commit(fst, r, 1.0, 300.0)
	# --- lantern posts (wooden post, hanging lantern) along the drive and paths; warm light at night
	var lanterns := [
		[Vector2(-188, 6.6), PI], [Vector2(-206, 6.6), PI], [Vector2(-188, -6.6), 0.0],
		[Vector2(-230.5, -19.5), -PI * 0.5], [Vector2(-229.5, 15.5), -PI * 0.5], [Vector2(-211, -24), -PI * 0.5],
	] if not RanchSpots.V2 else [
		[Vector2(-194, 6.6), PI], [Vector2(-207, 6.6), PI], [Vector2(-189, -6.6), 0.0],
		[Vector2(-230.5, -19.5), -PI * 0.5], [Vector2(-235.5, 12.5), -PI * 0.5], [Vector2(-209.5, -24), -PI * 0.5],
		[Vector2(-207, -6.6), 0.0], [Vector2(-178, 6.6), PI], [Vector2(-178, -6.6), 0.0],
		[Vector2(-219, 12.0), PI], [Vector2(-194, 22.0), PI * 0.5], [Vector2(-250, 3.5), PI],
		[Vector2(-264.5, 3.8), PI], [Vector2(-193.2, -30.0), -PI * 0.5],
	]
	var lxf: Array = []
	for li_i in lanterns.size():
		var li: Array = lanterns[li_i]
		var lp: Vector2 = li[0]
		lxf.append(Transform3D(Basis(Vector3.UP, li[1]), Vector3(lp.x, 0, lp.y)))
		if li_i in [1, 2] or li_i >= 9:
			continue  # (fewer lights: neighbours already light these)
		var arm := Basis(Vector3.UP, li[1]) * Vector3(0, 0, 1.3)
		_night_light(r, Vector3(lp.x + arm.x, 2.6, lp.y + arm.z), Color(1.0, 0.76, 0.46), 1.1, 9.0)
	MapDressing.scatter(r, "res://assets/models/cartoon/kaykit-polypizza-extras/kay_post_lantern.glb", lxf, 0.6, true, 260.0)
	# --- lived-in props
	var CF := "res://assets/models/cartoon/"
	var props := [
		# [path, x, z, yaw, scale]
		[CF + "kaykit-resource-bits/Wood_Log_Stack.glb", -238.5, -40.5, 0.0, 1.2],
		[CF + "kaykit-resource-bits/Wood_Log_Stack.glb", -238.5, -42.3, 0.2, 1.1],
		[CF + "kaykit-medieval-hexagon/barrel.glb", -241.2 if not RanchSpots.V2 else -244.6, 21.2, 0.0, 5.0],
		[CF + "kaykit-medieval-hexagon/barrel.glb", -240.6 if not RanchSpots.V2 else -245.4, 22.3, 0.7, 5.0],
		[CF + "kaykit-medieval-hexagon/crate_A_big.glb", -241.6, 38.0, 0.3, 5.0],
		[CF + "kaykit-medieval-hexagon/crate_open.glb", -240.0, 38.6, -0.4, 5.0],
		[CF + "kaykit-resource-bits/Pallet_Wood_Covered_A.glb", -219.0, -27.5, 0.3, 1.0],
		[CF + "kaykit-medieval-hexagon/crate_open.glb", -217.2, -28.4, 0.4, 5.0],
		[CF + "quaternius-farm-buildings/well.glb", RanchSpots.WELL.x, RanchSpots.WELL.z, 0.6, 2.0],
		[CF + "kaykit-holiday-bits/snowman_A.glb", -210.5, 9.5, -0.8, 0.85],
		[CF + "quaternius-extras/market_cart.glb", -183.0, -14.5, 0.4, 2.3],
		[CF + "tinytreats-homely-house/mailbox.glb", -179.2 if not RanchSpots.V2 else -172.0, 7.4 if not RanchSpots.V2 else 7.6, PI * 0.5, 0.75],
		["res://assets/models/props/sled.glb", -206.5, 10.5, 1.2, 1.3],
	]
	for pr in props:
		var m := Props.load_model(String(pr[0]), float(pr[4]), 0.6)
		if m == null:
			continue
		# --- start seat --- the run-down start has its own mailbox and well, and no market cart (the cart's body
		# rides on its wheels: the map audit reads it as floating)
		(fin if String(pr[0]).ends_with("/mailbox.glb") or String(pr[0]).ends_with("/well.glb") or String(pr[0]).ends_with("/market_cart.glb") else r).add_child(m)
		m.position = Vector3(pr[1], MapPlan.surface_height(pr[1], pr[2]) if MapPlan.on() else height(pr[1], pr[2]), pr[2])   # --- start seat --- (on the surface: no floating cart)
		m.rotation.y = pr[3]
		Props.set_vis_range(m, 180.0)
	Props.collider_box(Vector3(2.2, 1.6, 2.2), Transform3D(Basis(), RanchSpots.WELL + Vector3(0, 0.8, 0)), r)
	# hay stacked by the barn
	var hay: Array = []
	for hp in [Vector3(-244.5, 0, 40.0), Vector3(-246.2, 0, 40.2), Vector3(-247.6, 0, 41.6), Vector3(-244.2, 0, 41.6)]:
		# --- start seat --- every bale on the ground it stands on (the new map's surface: gravel, pads), none in the air
		var hy := MapPlan.surface_height(hp.x, hp.z) if MapPlan.on() else height(hp.x, hp.z)
		hay.append(Transform3D(Basis(Vector3.UP, 0.1 * hp.x).scaled(Vector3.ONE * 1.2), Vector3(hp.x, hy, hp.z)))
	MapDressing.scatter(r, "res://assets/models/props/hay_bale.glb", hay, 1.0, true, 240.0)
	# --- the house: wreath on the door, warm porch light, lights along the eaves
	if house:
		var ha := _world_aabb(house)
		var front := ha.end.x
		var door_z := ha.get_center().z
		var wr := Props.load_model("res://assets/models/props/wreath_door.glb", 1.0, 0.3)
		if wr:
			fin.add_child(wr)
			wr.position = Vector3(front + 0.12, 1.6, door_z)
			wr.rotation.y = PI * 0.5
		var eave_y := ha.position.y + ha.size.y * 0.45
		string_lights(fin, [[Vector3(front + 0.25, eave_y, ha.position.z + 0.4), Vector3(front + 0.25, eave_y, ha.end.z - 0.4)]], 0.3, 0.6)
		_night_light(fin, Vector3(front + 2.2, 2.8, door_z), Color(1.0, 0.74, 0.44), 1.3, 10.0)
		wreaths.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 0.9), Vector3(front + 0.2, ha.position.y + ha.size.y * 0.62, ha.position.z + 1.6)))
	# --- the barn: wreath over the doors and a warm lamp
	if barn:
		var ba := _world_aabb(barn)
		wreaths.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 1.5), Vector3(ba.end.x + 0.15, ba.position.y + ba.size.y * 0.62, ba.get_center().z)))
		_night_light(fin, Vector3(ba.end.x + 3.5, 4.6, ba.get_center().z), Color(1.0, 0.76, 0.46), 0.9, 12.0)
	MapDressing.scatter(fin, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wreaths, 0.3, false, 260.0)


## A brick chimney through the highest part of the roof of `b`, with slow smoke drifting on the wind.
## `along` (0..1) picks the spot along the ridge / across the flat roof. Cosmetic only, built with the map.
## Brick chimney on the highest part of a roof with slow puffs of smoke (cosmetic, built the same on every peer).
static func _chimney(parent: Node3D, b: Node3D, along: float, size: float = 1.0) -> void:
	var pts := PackedVector3Array()
	for mi in Toon._all_meshes(b):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := b.transform * _rel_xform(m, b)
		for v in m.mesh.get_faces():
			pts.append(xf * v)
	if pts.is_empty():
		return
	var top := -INF
	for p in pts:
		top = maxf(top, p.y)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		if p.y > top - 0.06:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var c := Vector3(lerpf(lo.x, hi.x, along), top, lerpf(lo.y, hi.y, along))
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(0.85, 1.9, 0.85), Transform3D(Basis(), c + Vector3(0, 0.05, 0)), Color("#9a5a48"))
	Props.vc_box(st, Vector3(1.05, 0.16, 1.05), Transform3D(Basis(), c + Vector3(0, 1.05, 0)), Color("#6f4034"))
	Props.vc_commit(st, parent, 1.0, 320.0)
	var sm := CPUParticles3D.new()
	sm.name = "ChimneySmoke"
	sm.amount = 12
	sm.lifetime = 6.5
	sm.preprocess = 7.0
	sm.local_coords = false
	var puff := SphereMesh.new()
	puff.radius = 0.4 * size
	puff.height = 0.8 * size
	puff.radial_segments = 8
	puff.rings = 4
	sm.mesh = puff
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.94, 0.97)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	sm.material_override = mat
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sm.direction = Vector3(0.15, 1, 0.05)
	sm.spread = 9.0
	sm.initial_velocity_min = 0.6
	sm.initial_velocity_max = 0.9
	sm.gravity = Vector3(0.22, 0.05, 0.08)
	sm.scale_amount_min = 0.8
	sm.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.6))
	sm.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.1, Color(1, 1, 1, 0.72))
	fade.add_point(0.55, Color(1, 1, 1, 0.42))
	sm.color_ramp = fade
	sm.position = c + Vector3(0, 1.2, 0)
	sm.visibility_range_end = 170.0
	parent.add_child(sm)


## Flat disc decal (turnarounds, beds) following the ground.
static func _disc(parent: Node3D, c: Vector2, radius: float, y_off: float, mat: Material, segs: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var p0 := c + Vector2(cos(a0), sin(a0)) * radius
		var p1 := c + Vector2(cos(a1), sin(a1)) * radius
		for v in [c, p1, p0]:
			var vv: Vector2 = v
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.0))
			st.add_vertex(Vector3(vv.x, height(vv.x, vv.y) + y_off, vv.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## Two-rail wooden ranch fence from a to b into a merged mesh, plus one collider.
static func _rail_fence(st: SurfaceTool, parent: Node3D, a: Vector2, b: Vector2) -> void:
	var len := a.distance_to(b)
	var posts := int(len / 2.6) + 1
	var col := Color("#8b5e3c")
	for k in posts + 1:
		var p := a.lerp(b, float(k) / float(posts))
		var y := height(p.x, p.y)
		Props.vc_box(st, Vector3(0.2, 1.3, 0.2), Transform3D(Basis(), Vector3(p.x, y + 0.6, p.y)), col.darkened(0.12))
	for ry in [0.5, 1.0]:
		var ya: float = height(a.x, a.y) + ry
		var yb: float = height(b.x, b.y) + ry
		Props.vc_beam(st, Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), 0.13, col)
	var mid := (a + b) * 0.5
	var ang := atan2(b.x - a.x, b.y - a.y)
	Props.collider_box(Vector3(0.3, 1.3, len), Transform3D(Basis(Vector3.UP, ang), Vector3(mid.x, height(mid.x, mid.y) + 0.65, mid.y)), parent)


## Warm light that only switches on at night (world toggles the "night_light" group).
static func _night_light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var ol := OmniLight3D.new()
	ol.position = pos
	ol.light_color = col
	ol.light_energy = energy
	ol.omni_range = rng
	ol.omni_attenuation = 1.2
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 90.0
	ol.distance_fade_length = 30.0
	ol.add_to_group("night_light")
	ol.visible = false
	parent.add_child(ol)


static func _fence_rect(parent: Node3D, rect: Rect2, label: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.name = "Fence_" + label
	parent.add_child(body)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var len := a.distance_to(b)
		var dir := (b - a) / len
		var ang := atan2(dir.x, dir.y)
		# gate gap on the side facing -z (first edge), 3m wide in the middle
		var gate := i == 0
		var posts := int(len / 2.5) + 1
		for k in posts:
			var p := a.lerp(b, float(k) / float(posts - 1))
			var post := BoxMesh.new()
			post.size = Vector3(0.22, 1.25, 0.22)
			st.append_from(post, 0, Transform3D(Basis(), Vector3(p.x, 0.62, p.y)))
		for rail_y in [0.45, 0.95]:
			var mid := (a + b) * 0.5
			if gate:
				for half in [0, 1]:
					var s0 := a if half == 0 else a.lerp(b, 0.5 + 1.6 / len)
					var s1 := a.lerp(b, 0.5 - 1.6 / len) if half == 0 else b
					var hm := (s0 + s1) * 0.5
					var hl := s0.distance_to(s1)
					var rail := BoxMesh.new()
					rail.size = Vector3(0.1, 0.14, hl)
					st.append_from(rail, 0, Transform3D(Basis(Vector3.UP, ang), Vector3(hm.x, rail_y, hm.y)))
			else:
				var rail2 := BoxMesh.new()
				rail2.size = Vector3(0.1, 0.14, len)
				st.append_from(rail2, 0, Transform3D(Basis(Vector3.UP, ang), Vector3(mid.x, rail_y, mid.y)))
		# collider (skip gate gap)
		if gate:
			for half in [0, 1]:
				var s0b := a if half == 0 else a.lerp(b, 0.5 + 1.6 / len)
				var s1b := a.lerp(b, 0.5 - 1.6 / len) if half == 0 else b
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(0.3, 1.3, s0b.distance_to(s1b))
				cs.shape = bs
				var hm2 := (s0b + s1b) * 0.5
				cs.transform = Transform3D(Basis(Vector3.UP, ang), Vector3(hm2.x, 0.65, hm2.y))
				body.add_child(cs)
		else:
			var cs2 := CollisionShape3D.new()
			var bs2 := BoxShape3D.new()
			bs2.size = Vector3(0.3, 1.3, len)
			cs2.shape = bs2
			var mid2 := (a + b) * 0.5
			cs2.transform = Transform3D(Basis(Vector3.UP, ang), Vector3(mid2.x, 0.65, mid2.y))
			body.add_child(cs2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Toon.mat(Color("#9b6b43"), 1.0)
	parent.add_child(mi)


# ---------------------------------------------------------------- town
const TOWN_TINTS := [Color("#f2b8a8"), Color("#bfe3cf"), Color("#f7e3a6"), Color("#cdbde8"), Color("#f6c99b"), Color("#b9d6ef"), Color("#e9b0c0")]
const TOWN_BUILDINGS := {
	"general": ["city-kit-commercial", "building-c", "Holly's General Store"],
	"diner": ["city-kit-commercial", "building-e", "Jingle Diner"],
	"post": ["city-kit-commercial", "building-b", "Post Office"],
	"bank": ["city-kit-commercial", "building-a", "Old Town Savings Bank"],
	"livestock": ["city-kit-commercial", "building-d", "Bramble Livestock & Feed"],
	"clothes": ["city-kit-commercial", "building-k", "Cozy Threads"],
	"hardware": ["city-kit-commercial", "building-g", "Nailed It Hardware"],
}


static func _build_town(root: Node3D) -> void:
	var t := Node3D.new()
	t.name = "Town"
	root.add_child(t)
	var dress := Props.vc_begin()
	var shop_wreaths: Array = []
	var door_trees: Array = []
	var ti := 0
	for id in TOWN_BUILDINGS:
		if MapPlan.rehoused(id):   # --- map seat --- stands on its pad (_build_rehoused_shops)
			ti += 1
			continue
		_shop_shell(t, id, SHOP_SPOTS[id], ti, dress, shop_wreaths, door_trees, false)
		ti += 1
	# festive string lights zig-zagging across main street, hung on real poles with a visible wire
	_street_festoon(t)
	# warm glow along the street (a few lights only; bulbs are emissive)
	for gx in [120.0, 160.0, 200.0]:
		var ol := OmniLight3D.new()
		ol.position = Vector3(gx, 5.0, 0)
		ol.light_color = Color(1.0, 0.72, 0.42)
		ol.light_energy = 1.2
		ol.omni_range = 16.0
		ol.add_to_group("night_light")
		t.add_child(ol)
	# extra filler buildings for a denser street
	var fillers := [["building-f", 206, -1], ["building-b", 206, 1]]
	for fi in fillers.size():
		var f: Array = fillers[fi]
		var fz: float = -21.5 if f[2] == -1 else 21.5
		var fb := Props.kenney("city-kit-commercial", f[0], TOWN_SCALE, 1.0, TOWN_TINTS[(fi + 3) % TOWN_TINTS.size()])
		if fb:
			t.add_child(fb)
			fb.position = Vector3(f[1], 0, fz)
			fb.rotation.y = 0.0 if f[2] == -1 else PI
			_box_collider_for(fb, t)
			shopfront_dress(dress, fb, -float(f[2]), AWNING_COLS[(fi + 4) % AWNING_COLS.size()], shop_wreaths)
	Props.vc_commit(dress, t, 0.7, 300.0)
	MapSigns.flush_all()
	MapDressing.scatter(t, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", shop_wreaths, 0.3, false, 220.0)
	MapDressing.scatter(t, "res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", door_trees, 0.3, true, 180.0)   # light model: 34 of these stand around town
	for dt in door_trees:
		Props.collider_box(Vector3(0.6, 1.8, 0.6), Transform3D(Basis(), (dt as Transform3D).origin + Vector3(0, 0.9, 0)), t)
	# gas station
	_gas_station(t)
	_dealership(t)
	_town_square(t)   # --- rh1 seat --- one function, so the new map can build it on the Christmas market's pad
	# houses for the gift run
	var htypes := ["building-type-a", "building-type-d", "building-type-h", "building-type-i", "building-type-t"]
	for i in GIFT_HOUSES.size():
		var hp: Vector3 = GIFT_HOUSES[i]
		hp.y = height(hp.x, hp.z)
		var hb := Props.kenney("city-kit-suburban", htypes[i], TOWN_SCALE)
		if hb:
			t.add_child(hb)
			hb.position = hp + Vector3(0, 0, -4 if hp.z < 0 else 4)
			hb.rotation.y = 0.0 if hp.z < 0 else PI
			_box_collider_for(hb, t)


## The town square: paving, the big town tree with its lights, benches, lanterns, gifts, snowmen and the tree
## drop-off sign (--- rh1 seat --- moved out of _build_town unchanged; PLAZA / TREE_DROP in today's numbers).
static func _town_square(t: Node3D, drop_sign := true) -> void:
	# plaza with the big town tree
	# paved square with a low stone curb (was a white slab with a hard paper edge)
	var pst := Props.vc_begin()
	var pc := PLAZA + Vector3(0, 0, 6)
	Props.vc_box(pst, Vector3(30, 0.08, 22), Transform3D(Basis(), pc + Vector3(0, 0.04, 0)), Color("#cbbca8"))
	for e in [[Vector3(0, 0, -11), Vector3(30.6, 0.18, 0.6)], [Vector3(0, 0, 11), Vector3(30.6, 0.18, 0.6)], [Vector3(-15, 0, 0), Vector3(0.6, 0.18, 22.6)], [Vector3(15, 0, 0), Vector3(0.6, 0.18, 22.6)]]:
		var off: Vector3 = e[0]
		if absf(off.z + 11.0) < 0.1:
			# leave the side street open on the main-street side
			for sx in [-1.0, 1.0]:
				Props.vc_box(pst, Vector3(10.6, 0.18, 0.6), Transform3D(Basis(), pc + Vector3(sx * 10.0, 0.09, -11)), Color("#9a958d"))
			continue
		Props.vc_box(pst, e[1], Transform3D(Basis(), pc + off + Vector3(0, 0.09, 0)), Color("#9a958d"))
	# ring of stones around the town tree
	for i in 18:
		var ra := float(i) / 18.0 * TAU
		Props.vc_box(pst, Vector3(0.9, 0.3, 0.5), Transform3D(Basis(Vector3.UP, -ra + PI * 0.5), PLAZA + Vector3(cos(ra) * 3.6, 0.15, 8.0 + sin(ra) * 3.6)), Color("#8f939a") if i % 2 else Color("#a3a6ab"))
	Props.vc_commit(pst, t, 0.35, 400.0, false)
	# benches facing the tree and two holly lanterns on the open (street) side
	var pb: Array = []
	for ba in [-0.62, -0.38, 0.0, 1.0]:
		var bang: float = ba * PI
		var bp := PLAZA + Vector3(cos(bang) * 8.5, 0, 8.0 + sin(bang) * 8.5)
		pb.append(Transform3D(Basis(Vector3.UP, atan2(PLAZA.x - bp.x, PLAZA.z + 8.0 - bp.z)), bp + Vector3(0, 0.08, 0)))
	MapDressing.scatter(t, "res://assets/models/props/bench_cartoon.glb", pb, 0.4, true, 220.0)
	var pl: Array = []
	for lx in [-6.5, 6.5]:
		pl.append(Transform3D(Basis().scaled(Vector3.ONE * 0.95), PLAZA + Vector3(lx, 0.08, -3.0)))
	MapDressing.scatter(t, "res://assets/models/cartoon/kaykit-holiday-bits/lantern_decorated.glb", pl, 0.6, true, 260.0)
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 5.0)
	if tree:
		t.add_child(tree)
		tree.position = PLAZA + Vector3(0, 0, 8)
		_tree_lights(t, tree)
	var tl := OmniLight3D.new()
	tl.position = PLAZA + Vector3(0, 6, 8)
	tl.light_color = Color("#ffcf8a")
	tl.light_energy = 2.5
	tl.omni_range = 22.0
	t.add_child(tl)
	tl.add_to_group("night_light")
	Props.collider_box(Vector3(3, 10, 3), Transform3D(Basis(), PLAZA + Vector3(0, 5, 8)), t)
	if drop_sign:   # --- rh1 seat --- on the new map the drop-off is at the Christmas Market: its board goes there
		_sign(t, TREE_DROP + Vector3(-8, 0, -1), "Town Square\nTree drop-off", -PI * 0.5, 1.0)
	for i in 6:
		var a := float(i) / 6.0 * TAU
		var pres := Props.load_model("res://assets/models/props/gift_pile.glb", 1.5, 0.2)
		if pres:
			t.add_child(pres)
			pres.position = PLAZA + Vector3(8, 0, 8) + Vector3(cos(a) * 2.2, 0, sin(a) * 2.2) - Vector3(8, 0, 0) + Vector3(cos(a) * 2.5, 0, sin(a) * 2.5)
	for p in [Vector3(-10, 0, 12), Vector3(10, 0, 12)]:
		var sm := Props.load_model("res://assets/models/props/snowman_cartoon.glb", 1.35, 0.3)
		if sm:
			t.add_child(sm)
			sm.position = PLAZA + p


const AWNING_COLS := [Color("#b8443c"), Color("#3f6e55"), Color("#2f4f7a"), Color("#c9873a"), Color("#7a3f5e")]


## Shop dressing for a town building facing +z*face: a striped canvas awning over the ground floor
## and a wreath above it. Geometry goes into the shared merged mesh `st`. Returns the facade z.

## One shop of the town: its building, collider, awning, wreath, name board, lamp and door trees, at `spot`
## ([x, z, facing], SHOP_SPOTS). frame = true: built in today's numbers on level ground (y 0) inside a node that
## is moved onto the shop's pad afterwards (--- map seat --- re-housing, docs/full/MAP_PLAN.md section 5).
static func _shop_shell(t: Node3D, id: String, spot: Array, ti: int, dress: SurfaceTool, shop_wreaths: Array, door_trees: Array, frame: bool) -> void:
	var info: Array = TOWN_BUILDINGS[id]
	var face: float = spot[2]
	var pos := Vector3(spot[0], 0, spot[1] - face * 5.5)
	var b := Props.kenney(info[0], info[1], TOWN_SCALE, 1.0, TOWN_TINTS[TOWN_BUILDINGS.keys().find(id) % TOWN_TINTS.size()])
	var sign_z: float = spot[1] - face * 1.5
	var sign_y := 4.2
	var sign_scale := 1.0
	# the board always carries the same name as the shop panel
	var label: String = info[2]
	if Defs.SHOPS.has(id):
		label = String((Defs.SHOPS[id] as Dictionary).get("name", label))
	if b:
		t.add_child(b)
		b.position = pos
		b.rotation.y = 0.0 if face > 0 else PI
		_box_collider_for(b, t)
		if id in ["general", "diner", "livestock"]:
			_chimney(t, b, 0.72)
		# striped awning + wreath, and the name board flush on the facade above the awning
		var front := shopfront_dress(dress, b, face, AWNING_COLS[ti % AWNING_COLS.size()], shop_wreaths)
		var ba := _world_aabb(b)
		if id == "diner" and OS.get_environment("BHR_NOSIGNS") != "1":
			MapSigns.diner_dress(t, ba, front, face)   # burger place: checker base + giant burger
		elif id == "general" and OS.get_environment("BHR_NOSIGNS") != "1":
			MapSigns.general_dress(t, ba, front, face)   # general store: aisle boards + window display
		sign_z = front + face * 0.12
		sign_scale = _fit_sign_scale(label, ba.size.x * 0.92, 1.75)
		sign_y = 4.45 + 0.42 * sign_scale
		# warm light spilling out of the shop onto the board, awning and pavement at night
		_night_light(t, Vector3(ba.get_center().x, 3.1, front + face * 2.4), Color("#ffc98a"), 2.3, 10.0)
		# a little decorated tree either side of the door
		for sx in [-1.0, 1.0]:
			door_trees.append(Transform3D(Basis(Vector3.UP, float(ti) * 1.3 + sx).scaled(Vector3.ONE * 1.12), Vector3(ba.get_center().x + sx * (ba.size.x * 0.5 - 0.35), 0.02, front + face * 0.95)))
	else:
		Props.box(Vector3(12, 9, 12), Color("#d7c9a7"), pos + Vector3(0, 4.5, 0), t)
		Props.collider_box(Vector3(12, 9, 12), Transform3D(Basis(), pos + Vector3(0, 4.5, 0)), t)
	var gy := 0.001 if frame else 0.0   # 0.0 asks height() (today's ground); in a frame the floor is level at 0
	if not frame:   # --- rh1 seat --- re-housed on the new map: the fascia and blade sign of place_signs.gd name it
		_sign(t, Vector3(spot[0], gy, sign_z), label, 0.0 if face > 0 else PI, sign_scale, sign_y)
	_lamp(t, Vector3(spot[0] + 6, gy, spot[1] + face * 1.0), Color("#ffcf7a"))
	_night_light(t, Vector3(spot[0] + 6, 3.0, spot[1] + face * 1.6), Color("#ffcf8a"), 2.0, 9.0)


# --- map seat --- re-housing the town's shops on the new map (docs/full/MAP_PLAN.md section 5)
## SHOP_SPOTS for the map being built: today's numbers, and on the new map every re-housed shop carried onto its
## pad (the door must still face north or south: SHOP_SPOTS only knows +z / -z; other pads use MapPlan.door()).
static func _rehouse_shop_spots() -> void:
	PLAZA = _town_spot("plaza")
	TREE_DROP = _town_spot("tree_drop")
	GIFT_HOUSES = _gift_houses()
	SHOP_SPOTS = SHOP_SPOTS_TODAY.duplicate(true)
	GAS_SPOTS = [MapPlan.from_today("gas", GAS_SPOTS_TODAY[0]), MapPlan.from_today("gas2", GAS_SPOTS_TODAY[1])]   # --- rh1 seat ---
	if not MapPlan.on():
		return
	for id: String in SHOP_SPOTS_TODAY:
		if not MapPlan.rehoused(id):
			continue
		var sp: Array = SHOP_SPOTS_TODAY[id]
		var w := MapPlan.from_today(id, Vector3(float(sp[0]), 0.0, float(sp[1])))
		# --- rh1 seat --- the door looks the way its pad looks (at its street); a spot that is not this building's own
		# door today (the casino's old East Avenue front) lands far from the pad: it takes the plan's door instead
		var lf: Array = MapPlan.lot(String(MapPlan.place(id).get("lot", id))).get("face", [0.0, 1.0])
		var fd := Vector3(float(lf[0]), 0.0, float(lf[1]))
		var pd := MapPlan.door(id)
		if Vector2(w.x - pd.x, w.z - pd.z).length() > 15.0:
			w = pd
		# --- end rh1 seat ---
		SHOP_SPOTS[id] = [w.x, w.z, 1 if fd.z > 0.7 else (-1 if fd.z < -0.7 else 0)]


## The town square (PLAZA), where the Christmas trees are delivered (TREE_DROP): today's numbers, and on the new map
## the plan's Old Town square and the kerb in front of the Christmas Market.
static func _town_spot(what: String) -> Vector3:
	if not MapPlan.on():
		return PLAZA_TODAY if what == "plaza" else TREE_DROP_TODAY
	if what == "plaza":
		for f: Dictionary in MapPlan.features():
			if String(f.get("id", "")) == "plaza" and f.has("rect"):
				var r: Array = f["rect"]
				var c := Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5)
				return Vector3(c.x, MapPlan.surface_height(c.x, c.y), c.y)
	var l := MapPlan.lot(String(MapPlan.place("xmasmarket").get("lot", "")))
	if l.is_empty():
		return PLAZA_TODAY if what == "plaza" else TREE_DROP_TODAY
	var fr: Array = l["front"]
	var fc: Array = l["face"]
	var q := Vector2(float(fr[0]) + float(fc[0]) * 1.5, float(fr[1]) + float(fc[1]) * 1.5)   # on the sidewalk / kerb
	return Vector3(q.x, MapPlan.surface_height(q.x, q.y), q.y)


## The five houses of the gift run: today's numbers, and on the new map the doors of the plan's gift houses.
static func _gift_houses() -> Array:
	if not MapPlan.on():
		return GIFT_HOUSES_TODAY.duplicate()
	var out: Array = []
	for i in 5:
		var d := MapPlan.door("gift%d" % (i + 1))
		out.append(d if d != Vector3.ZERO else GIFT_HOUSES_TODAY[i])
	return out


## Where the glowing mailbox of gift house i stands: today 4 m beside the house point; on the new map just inside
## the house's lot by the sidewalk, 2 m to the side of its front path (never inside the house or its fence).
static func gift_mailbox(i: int) -> Vector3:
	var hp: Vector3 = GIFT_HOUSES[i]
	if MapPlan.on():
		var l := MapPlan.lot(String(MapPlan.place("gift%d" % (i + 1)).get("lot", "")))
		if not l.is_empty():
			var fr: Array = l["front"]
			var fc: Array = l["face"]
			var side := Vector2(float(fc[1]), -float(fc[0]))
			var q := Vector2(float(fr[0]), float(fr[1])) - Vector2(float(fc[0]), float(fc[1])) * 0.9 + side * 2.0
			return Vector3(q.x, MapBuilder.height(q.x, q.y), q.y)
	return Vector3(hp.x + 4, height(hp.x + 4, hp.z), hp.z + (3.0 if hp.z < 0 else -3.0))


## The shells of the re-housed town shops: each built in today's numbers inside its own node, then the node is
## moved onto the pad in one step (so the code that reads back what it built - _world_aabb - stays right).
static func _build_rehoused_shops(root: Node3D) -> void:
	var ti := 0
	for id: String in TOWN_BUILDINGS:
		ti += 1
		if not MapPlan.rehoused(id):
			continue
		var f := Node3D.new()
		f.name = "PlanShop_" + id
		root.add_child(f)
		var dress := Props.vc_begin()
		var wreaths: Array = []
		var trees: Array = []
		_shop_shell(f, id, SHOP_SPOTS_TODAY[id], ti - 1, dress, wreaths, trees, true)
		MapSigns.flush_all()   # --- rh1 seat --- the diner's burger and the general store's boards: in this shop's own batch
		Props.vc_commit(dress, f, 0.7, 300.0)
		MapDressing.scatter(f, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wreaths, 0.3, false, 220.0)
		MapDressing.scatter(f, "res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", trees, 0.3, true, 180.0)
		for dt: Transform3D in trees:
			Props.collider_box(Vector3(0.6, 1.8, 0.6), Transform3D(Basis(), dt.origin + Vector3(0, 0.9, 0)), f)
		f.transform = MapPlan.rehouse_xf(id)
		if id == "livestock":   # --- rh2 seat --- the market is a yard now: fence, pen, loading ramp round the shop
			(load("res://scripts/ext/rh2/rh2_places.gd") as GDScript).call("livestock_yard", root)
		print("[rehouse] %s built on its pad at %s (door %s)" % [id, str(f.position.snappedf(0.1)), str(MapPlan.door(MapPlan.place(id).get("lot", id)).snappedf(0.1))])

static func shopfront_dress(st: SurfaceTool, b: Node3D, face: float, accent: Color, wreaths: Array) -> float:
	var a := _world_aabb(b)
	var front := a.end.z if face > 0.0 else a.position.z
	var cx := a.get_center().x
	var w := clampf(a.size.x * 0.62, 3.0, 7.5)
	var y0 := a.position.y + 3.35
	var yaw := 0.0 if face > 0.0 else PI
	var bas := Basis(Vector3.UP, yaw)
	var tilt := bas * Basis(Vector3.RIGHT, 0.42)
	var depth := 1.6
	var n := int(w / 0.55)
	var sw := w / float(n)
	var cream := Color("#f1e7d2")
	for i in n:
		var lx := -w * 0.5 + sw * (i + 0.5)
		var col := accent if i % 2 == 0 else cream
		var mid := bas * Vector3(lx, -sin(0.42) * depth * 0.5, cos(0.42) * depth * 0.5 + 0.05)
		Props.vc_box(st, Vector3(sw + 0.005, 0.07, depth), Transform3D(tilt, Vector3(cx, y0, front) + mid), col)
		# scalloped valance at the outer edge
		var tip := bas * Vector3(lx, -sin(0.42) * depth - 0.16, cos(0.42) * depth + 0.07)
		Props.vc_box(st, Vector3(sw + 0.005, 0.32, 0.05), Transform3D(bas, Vector3(cx, y0, front) + tip), col)
	# thin dark rods holding the awning
	for sx in [-1.0, 1.0]:
		var p0 := Vector3(cx, y0 - 0.9, front) + bas * Vector3(sx * (w * 0.5 - 0.1), 0, 0.05)
		var p1 := Vector3(cx, y0, front) + bas * Vector3(sx * (w * 0.5 - 0.1), -sin(0.42) * depth, cos(0.42) * depth)
		Props.vc_beam(st, p0, p1, 0.05, Color("#33302c"))
	wreaths.append(Transform3D(bas.scaled(Vector3.ONE * 1.05), Vector3(cx + w * 0.5 + 0.9, y0 + 0.4, front + face * 0.14)))
	return front


## Snowcap Gas: canopy with a white fascia + red stripe, lit underside at night, proper pumps,
## and a little shop with windows, door and a red roof band. Same footprint/colliders as before.
static func _gas_station(t: Node3D) -> void:
	var gs: Array = SHOP_SPOTS.gas
	var gx: float = gs[0]
	var gz: float = gs[1]
	var st := Props.vc_begin()
	var red := Color("#c2453b")
	var white := Color("#f3efe6")
	var glass := Color("#5d7891")
	# canopy
	Props.vc_box(st, Vector3(14, 0.5, 8), Transform3D(Basis(), Vector3(gx, 5.25, gz - 2)), white)
	Props.vc_box(st, Vector3(14.1, 0.16, 8.1), Transform3D(Basis(), Vector3(gx, 5.12, gz - 2)), red)
	Props.vc_box(st, Vector3(13.4, 0.04, 7.4), Transform3D(Basis(), Vector3(gx, 4.98, gz - 2)), Color("#fff1cf"))
	for px in [-4.0, 4.0]:
		Props.vc_box(st, Vector3(0.45, 5.0, 0.45), Transform3D(Basis(), Vector3(gx + px, 2.5, gz - 2)), white)
		Props.vc_box(st, Vector3(0.5, 0.5, 0.5), Transform3D(Basis(), Vector3(gx + px, 0.25, gz - 2)), Color("#9a958d"))
		# pump: island, body, red cap, dark display, hose
		var pp := Vector3(gx + px, 0, gz - 3.2)
		Props.vc_box(st, Vector3(1.6, 0.18, 2.6), Transform3D(Basis(), pp + Vector3(0, 0.09, 0.6)), Color("#b9b4ab"))
		Props.vc_box(st, Vector3(0.9, 1.5, 0.6), Transform3D(Basis(), pp + Vector3(0, 0.93, 0)), white)
		Props.vc_box(st, Vector3(0.96, 0.28, 0.66), Transform3D(Basis(), pp + Vector3(0, 1.7, 0)), red)
		Props.vc_box(st, Vector3(0.5, 0.36, 0.04), Transform3D(Basis(), pp + Vector3(0, 1.2, 0.31)), Color("#2b3442"))
		Props.vc_beam(st, pp + Vector3(0.45, 1.1, 0.1), pp + Vector3(0.6, 0.5, 0.25), 0.06, Color("#262626"))
		Props.collider_box(Vector3(0.9, 1.6, 0.6), Transform3D(Basis(), pp + Vector3(0, 0.8, 0)), t)
	# shop
	var sc := Vector3(gx, 0, gz - 11)
	Props.vc_box(st, Vector3(8, 4, 6), Transform3D(Basis(), sc + Vector3(0, 2, 0)), Color("#f5e6c8"))
	Props.vc_box(st, Vector3(8.3, 0.6, 6.3), Transform3D(Basis(), sc + Vector3(0, 4.1, 0)), red)
	Props.vc_box(st, Vector3(1.3, 2.3, 0.08), Transform3D(Basis(), sc + Vector3(-1.6, 1.15, 3.02)), Color("#6b4a32"))
	for wx in [0.6, 2.6]:
		Props.vc_box(st, Vector3(1.7, 1.4, 0.1), Transform3D(Basis(), sc + Vector3(wx, 1.9, 3.02)), white)
		Props.vc_box(st, Vector3(1.5, 1.2, 0.12), Transform3D(Basis(), sc + Vector3(wx, 1.9, 3.03)), glass)
	Props.vc_commit(st, t, 0.8, 420.0)
	Props.collider_box(Vector3(8, 4, 6), Transform3D(Basis(), sc + Vector3(0, 2, 0)), t)
	if framed == "":   # --- rh1 seat --- re-housed: the new map's pylon names it
		_sign(t, Vector3(gx, 0, gz + 2.12), "Snowcap Gas", 0.0, 1.2, 5.2)
	var wr := Props.load_model("res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", 0.8, 0.3)
	if wr:
		t.add_child(wr)
		wr.position = sc + Vector3(-1.6, 2.9, 3.12)
	_night_light(t, Vector3(gx, 4.6, gz - 2), Color(1.0, 0.93, 0.8), 1.6, 12.0)


## Sleighway Motors: glass showroom with white mullions, roof slab, red brand band, display cars
## out front, bunting. Same footprint/colliders as before.
static func _dealership(t: Node3D) -> void:
	var dl: Array = SHOP_SPOTS.dealer
	var c := Vector3(dl[0], 0, dl[1] + 9)  # showroom centre, front faces -z (main street)
	var st := Props.vc_begin()
	var white := Color("#f3efe6")
	var glass := Color("#7fa3bf")
	Props.vc_box(st, Vector3(16.4, 0.4, 10.4), Transform3D(Basis(), c + Vector3(0, 0.2, 0)), Color("#c9c4bb"))
	Props.vc_box(st, Vector3(15.6, 5.2, 9.6), Transform3D(Basis(), c + Vector3(0, 3.0, 0)), glass)
	Props.vc_box(st, Vector3(17.0, 0.7, 11.0), Transform3D(Basis(), c + Vector3(0, 5.95, 0)), white)
	Props.vc_box(st, Vector3(17.05, 0.5, 0.2), Transform3D(Basis(), c + Vector3(0, 5.95, -5.55)), Color("#b8443c"))
	# mullions on the front and sides
	for i in 9:
		var mx := -7.8 + i * 1.95
		Props.vc_box(st, Vector3(0.18, 5.2, 0.12), Transform3D(Basis(), c + Vector3(mx, 3.0, -4.84)), white)
	for side in [-1.0, 1.0]:
		for k in 5:
			Props.vc_box(st, Vector3(0.12, 5.2, 0.18), Transform3D(Basis(), c + Vector3(side * 7.84, 3.0, -4.8 + k * 2.4)), white)
	Props.vc_box(st, Vector3(15.7, 0.16, 0.14), Transform3D(Basis(), c + Vector3(0, 2.6, -4.86)), white)
	# entrance
	Props.vc_box(st, Vector3(2.4, 2.6, 0.14), Transform3D(Basis(), c + Vector3(0, 1.7, -4.9)), Color("#56718a"))
	# lot side: the same glass front with mullions, a door and the brand band (it was one blank wall)
	for i in 9:
		Props.vc_box(st, Vector3(0.18, 5.2, 0.12), Transform3D(Basis(), c + Vector3(-7.8 + i * 1.95, 3.0, 4.84)), white)
	Props.vc_box(st, Vector3(15.7, 0.16, 0.14), Transform3D(Basis(), c + Vector3(0, 2.6, 4.86)), white)
	Props.vc_box(st, Vector3(2.4, 2.6, 0.14), Transform3D(Basis(), c + Vector3(0, 1.7, 4.9)), Color("#56718a"))
	Props.vc_box(st, Vector3(0.1, 2.6, 0.16), Transform3D(Basis(), c + Vector3(0, 1.7, 4.91)), white)
	Props.vc_box(st, Vector3(17.05, 0.5, 0.2), Transform3D(Basis(), c + Vector3(0, 5.95, 5.55)), Color("#b8443c"))
	Props.vc_box(st, Vector3(3.2, 0.12, 1.6), Transform3D(Basis(), c + Vector3(0, 0.12, 5.6)), Color("#8a2f2a"))
	# bunting between two flag poles
	for fx in [-9.5, 9.5]:
		Props.vc_box(st, Vector3(0.14, 6.5, 0.14), Transform3D(Basis(), c + Vector3(fx, 3.25, -7.5)), white)
	var cols := [Color("#b8443c"), Color("#f1e7d2"), Color("#3f6e55"), Color("#c9a24a")]
	var nb := 16
	for i in nb:
		var tt := (float(i) + 0.5) / float(nb)
		var bx := lerpf(-9.5, 9.5, tt)
		var by := 6.2 - 1.1 * 4.0 * tt * (1.0 - tt)
		Props.vc_box(st, Vector3(0.55, 0.6, 0.03), Transform3D(Basis(Vector3.BACK, PI * 0.25).scaled(Vector3(1, 1, 1)), c + Vector3(bx, by - 0.3, -7.5)), cols[i % cols.size()])
	var prev := c + Vector3(-9.5, 6.2, -7.5)
	for i in 21:
		var tt2 := float(i) / 20.0
		var cp := c + Vector3(lerpf(-9.5, 9.5, tt2), 6.2 - 1.1 * 4.0 * tt2 * (1.0 - tt2), -7.5)
		if i > 0:
			Props.vc_beam(st, prev, cp, 0.03, Color("#2e3328"))
		prev = cp
	Props.vc_commit(st, t, 0.8, 420.0)
	Props.collider_box(Vector3(16, 6, 10), Transform3D(Basis(), c + Vector3(0, 3, 0)), t)
	# paved lot: the display bays plus two rows where bought vehicles are delivered (level ground ends at z 75)
	Props.box(Vector3(34, 0.06, 26), Color("#7d8591"), Vector3(dl[0] - 6, 0.09, dl[1] + 38), t, 0.0)   # clean asphalt; snow only along the kerb
	_sign(t, Vector3(dl[0], 0, c.z - 5.75), "Sleighway Motors", PI, 1.3, 5.95)
	_sign(t, Vector3(dl[0], 0, c.z + 5.75), "Sleighway Motors", 0.0, 1.3, 5.95)
	# painted bays on the lot (the two cars for sale stand in the 2nd and 4th bay)
	var bays := Props.vc_begin()
	for k in 7:
		Props.vc_box(bays, Vector3(0.16, 0.02, 5.6), Transform3D(Basis(), Vector3(dl[0] - 16 + k * 4.0, 0.13, dl[1] + 32)), Color("#f1ede2"))
	Props.vc_box(bays, Vector3(24.16, 0.02, 0.16), Transform3D(Basis(), Vector3(dl[0] - 4, 0.13, dl[1] + 29.2)), Color("#f1ede2"))
	Props.vc_commit(bays, t, 0.0, 160.0, false)
	_night_light(t, c + Vector3(0, 4.5, 8.0), Color(1.0, 0.9, 0.75), 1.5, 14.0)
	# two shiny cars on display out front (scenery only)
	var cars := [["car_sedan", -5.0, 0.5], ["car_stationwagon", 5.0, -0.4]]
	for cd in cars:
		var car := Props.load_model("res://assets/models/cartoon/kaykit-city-builder-bits/%s.glb" % cd[0], 4.0, 0.0)
		if car:
			t.add_child(car)
			# these car models have their tyres below their own zero point, so they are lifted to stand on the ground
			car.position = c + Vector3(cd[1], SCENERY_CAR_LIFT, -9.6)
			car.rotation.y = cd[2]
			Props.set_vis_range(car, 260.0)
			Props.collider_box(Vector3(2.3, 1.8, 4.2), Transform3D(Basis(Vector3.UP, cd[2]), c + Vector3(cd[1], 0.9, -9.6)), t)
	_night_light(t, c + Vector3(0, 4.5, -7.0), Color(1.0, 0.9, 0.75), 1.5, 14.0)


## Main street festoon: dark-green poles at the back of both sidewalks (clear of the candy canes and
## benches), each with a wreath, and light strings zig-zagging across the street between them.
static func _street_festoon(t: Node3D, x0: float = 108.0, x1: float = 248.0, zc: float = 0.0, z: float = 11.4, main: bool = true) -> void:
	var top := 5.3
	var poles: Array = []
	var x := x0
	var side := 1.0
	while x < x1:
		var px := x
		# main street: keep clear of the candy canes (south: 104 + 18k, north: 113 + 18k) and benches
		for _k in 8:
			if not main:
				break
			var bad := false
			# never in a roadway: the loop road crosses here, and so does the plaza side street on the south side
			if (px > 203.4 and px < 216.2) or (side > 0.0 and px > 171.0 and px < 181.0):
				bad = true
			var c0 := 104.0 if side > 0.0 else 113.0
			var rel := fposmod(px - c0, 18.0)
			if rel < 1.6 or rel > 16.4:
				bad = true
			for bx in ([130.0, 168.5, 217.5] if side > 0.0 else [136.0, 178.0, 220.0]):
				if absf(px - bx) < 2.2:
					bad = true
			if not bad:
				break
			px += 1.5
		poles.append(Vector3(px, height(px, zc + z * side), zc + z * side))
		x += 14.0
		side = -side
	var st := Props.vc_begin()
	var green := Color("#2f4a3c")
	var gold := Color("#c9a24a")
	for p in poles:
		var b: Vector3 = p
		Props.vc_box(st, Vector3(0.5, 0.35, 0.5), Transform3D(Basis(), b + Vector3(0, 0.17, 0)), green)
		Props.vc_box(st, Vector3(0.2, top, 0.2), Transform3D(Basis(), b + Vector3(0, top * 0.5, 0)), green)
		Props.vc_box(st, Vector3(0.3, 0.12, 0.3), Transform3D(Basis(), b + Vector3(0, top + 0.02, 0)), gold)
		Props.vc_box(st, Vector3(0.14, 0.2, 0.14), Transform3D(Basis(), b + Vector3(0, top + 0.18, 0)), gold)
		# small crossarm the wire hooks onto, pointing at the street
		var to_road := -signf(b.z - zc)
		Props.vc_box(st, Vector3(0.1, 0.1, 0.8), Transform3D(Basis(), b + Vector3(0, top - 0.25, to_road * 0.4)), green)
	Props.vc_commit(st, t, 0.6, 260.0)
	var segs: Array = []
	for i in poles.size() - 1:
		var a: Vector3 = poles[i]
		var b2: Vector3 = poles[i + 1]
		segs.append([a + Vector3(0, top - 0.25, -signf(a.z - zc) * 0.75), b2 + Vector3(0, top - 0.25, -signf(b2.z - zc) * 0.75)])
	string_lights(t, segs, 0.7, 0.85, true)
	# a wreath on every pole, facing the street
	var wr: Array = []
	for p in poles:
		var b3: Vector3 = p
		var yaw := 0.0 if b3.z < zc else PI
		wr.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 1.1), b3 + Vector3(0, 3.1, -signf(b3.z - zc) * 0.13)))
	MapDressing.scatter(t, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wr, 0.3, false, 200.0)


## Fairy lights wound around the big town tree: the bulbs sit exactly on the branches (found by
## casting rays at the model), glow in five colours that breathe in turn, and warm lamps light the
## tree itself at night (the old lamp sat inside the trunk and only lit the ground).
static func _tree_lights(t: Node3D, tree: Node3D) -> void:
	var tris: Array = []
	for mi in Toon._all_meshes(tree):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := tree.transform * _rel_xform(m, tree)
		var f := m.mesh.get_faces()
		for i in range(0, f.size() - 2, 3):
			tris.append([xf * f[i], xf * f[i + 1], xf * f[i + 2]])
	var a := _world_aabb(tree)
	var axis := Vector3(tree.position.x, 0, tree.position.z)
	var y_lo := a.position.y + a.size.y * 0.16
	var y_hi := a.position.y + a.size.y * 0.82
	var r_out := maxf(a.size.x, a.size.z)
	var cols := [Color("#ff5a4f"), Color("#ffd166"), Color("#5ad18a"), Color("#6fb6ff"), Color("#fff1c9")]
	var xfs: Array = [[], [], [], [], []]
	var n := 170
	for i in n:
		var s := float(i) / float(n)
		var u := 1.0 - sqrt(1.0 - s * 0.96)
		var y := lerpf(y_lo, y_hi, u)
		var ang := u * TAU * 7.0
		var dir := Vector3(cos(ang), 0, sin(ang))
		var from := axis + Vector3(0, y, 0) + dir * r_out
		var best := -1.0
		for tri in tris:
			var p0: Vector3 = tri[0]
			var p1: Vector3 = tri[1]
			var p2: Vector3 = tri[2]
			if minf(p0.y, minf(p1.y, p2.y)) > y or maxf(p0.y, maxf(p1.y, p2.y)) < y:
				continue
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -dir, p0, p1, p2)
			if hit != null:
				var d := r_out - from.distance_to(hit as Vector3)
				best = maxf(best, d)
		if best < 0.15:
			continue
		xfs[i % 5].append(Transform3D(Basis(), axis + Vector3(0, y, 0) + dir * (best + 0.09)))
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.28
	sm.radial_segments = 6
	sm.rings = 3
	var tw_mats: Array[ShaderMaterial] = []
	for c in 5:
		var arr: Array = xfs[c]
		if arr.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sm
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var mat := (Toon.mat(cols[c], 0.0, 6.0) as Material).duplicate()
		mmi.material_override = mat
		if mat is ShaderMaterial:
			tw_mats.append(mat as ShaderMaterial)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 320.0
		t.add_child(mmi)
	var tw: Node = (load("res://scripts/twinkle.gd") as GDScript).new()
	tw.name = "TreeTwinkle"
	tw.set("mats", tw_mats)
	t.add_child(tw)
	# three warm lamps around the tree so the branches glow at night, and a gold one for the star
	for k in 3:
		var la := PI * 0.5 + float(k) * TAU / 3.0
		_night_light(t, axis + Vector3(cos(la) * 5.6, a.position.y + a.size.y * 0.42, sin(la) * 5.6), Color("#ffd9a0"), 2.4, 12.0)
	for sz in [-1.5, 1.5]:
		_night_light(t, axis + Vector3(0, a.end.y - 0.6, sz), Color("#ffd166"), 2.6, 4.5)


## Festive string lights: emissive bulbs hanging on a sagging line between a and b. All bulbs of one call are
## ONE MultiMesh with a colour per bulb (one thing to draw instead of one per colour).
static func string_lights(parent: Node3D, segments: Array, sag: float = 0.8, spacing: float = 0.9, cable: bool = false) -> void:
	var cols := [Color("#ff5a4f"), Color("#ffd166"), Color("#5ad18a"), Color("#6fb6ff")]
	var xfs: Array = []
	var cst: SurfaceTool = Props.vc_begin() if cable else null
	for seg in segments:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var n := maxi(2, int(a.distance_to(b) / spacing))
		var prev := a
		for i in n + 1:
			var t := float(i) / float(n)
			var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
			if cable:
				# the wire the bulbs hang from; bulbs dangle just below it
				if i > 0:
					Props.vc_beam(cst, prev, p, 0.035, Color("#2e3328"))
				prev = p
				p.y -= 0.1
			xfs.append(Transform3D(Basis(), p))
	if cable:
		Props.vc_commit(cst, parent, 0.0, 220.0, false)
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _bulb_mesh()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, (cols[i % 4] as Color).srgb_to_linear())
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _bulb_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 220.0
	parent.add_child(mmi)


static var _bulb_sphere: SphereMesh = null
static var _bulb_material: Material = null


static func _bulb_mesh() -> SphereMesh:
	if _bulb_sphere == null:
		_bulb_sphere = SphereMesh.new()
		_bulb_sphere.radius = 0.09
		_bulb_sphere.height = 0.2
		_bulb_sphere.radial_segments = 6
		_bulb_sphere.rings = 3
	return _bulb_sphere


## The glowing bulb look of Toon.mat(colour, 0, 6) with the colour taken from each bulb.
static func _bulb_mat() -> Material:
	if _bulb_material == null:
		var m := (Toon.mat(Color.WHITE, 0.0, 6.0) as Material).duplicate()
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
			(m as ShaderMaterial).set_shader_parameter("emission_from_color", true)
		else:
			(m as StandardMaterial3D).vertex_color_use_as_albedo = true
		_bulb_material = m
	return _bulb_material


static func _lamp(parent: Node3D, pos: Vector3, col: Color) -> void:
	var lp := Props.load_model("res://assets/models/props/lamp_post_cartoon.glb", 1.0, 0.4)
	if lp:
		parent.add_child(lp)
		lp.position = Vector3(pos.x, height(pos.x, pos.z) if pos.y == 0.0 else pos.y, pos.z)
		Props.set_vis_range(lp, 260.0)
		return
	var pole := Props.box(Vector3(0.16, 3.6, 0.16), Color("#2f3542"), pos + Vector3(0, 1.8, 0), parent, 0.5)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	bulb.mesh = sm
	bulb.material_override = Toon.mat(col, 0.0, 2.5)
	bulb.position = pos + Vector3(0, 3.7, 0)
	parent.add_child(bulb)
	bulb.add_to_group("lamp_bulb")


const SIGN_FONT := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"
static var _sign_font: Font = null


## Biggest sign scale (1..max_scale) whose board still fits a facade `max_w` metres wide.
## Pen sign text = the same word the prompts and toasts use (Game.pen_name): Pasture, Pig pen, Coop.
static func _pen_title(pen: String) -> String:
	var n := Game.pen_name(pen)
	return n.substr(0, 1).to_upper() + n.substr(1)


static func _fit_sign_scale(text: String, max_w: float, max_scale: float) -> float:
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT):
		_sign_font = load(SIGN_FONT)
	var tw := text.length() * 30.0
	if _sign_font:
		tw = _sign_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64).x
	return clampf(max_w / (tw * 0.006 + 0.61), 1.0, max_scale)


## A painted sign: ink text on a cream board with a wooden frame. Readable from BOTH sides (no mirrored
## text). Low signs (height_m <= 3) stand on two posts; taller ones are wall/facade panels.
static func _sign(parent: Node3D, pos: Vector3, text: String, yaw: float, scale: float = 1.0, height_m: float = 2.0, mode: String = "") -> void:
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT):
		_sign_font = load(SIGN_FONT)
	if pos.y == 0.0:
		pos.y = height(pos.x, pos.z)
	var px := 0.006 * scale
	var vis := 130.0 * maxf(scale, 1.0)
	var text_size := Vector2(text.length() * 30.0, 64.0)
	if _sign_font:
		text_size = _sign_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64)
	var bw := text_size.x * px + 0.45 * scale
	var bh := text_size.y * px + 0.25 * scale
	var basis := Basis(Vector3.UP, yaw)
	var nrm := basis * Vector3(0, 0, 1)
	var centre := pos + Vector3(0, height_m, 0)
	var free_standing := height_m <= 3.0 and mode != "hanging"
	var both_sides := free_standing or mode == "hanging"
	var depth := 0.08 * maxf(scale, 1.0)
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(bw + 0.16 * scale, bh + 0.16 * scale, depth), Transform3D(basis, centre), Color("#7a5236"))
	Props.vc_box(st, Vector3(bw, bh, depth + 0.03), Transform3D(basis, centre), Color("#f3ead6"))
	if free_standing:
		var post_h := height_m - bh * 0.5 + 0.1
		for sx in [-1.0, 1.0]:
			var pp := centre + basis * Vector3(sx * (bw * 0.5 - 0.05 * scale), 0, -depth * 0.5 - 0.06)
			Props.vc_box(st, Vector3(0.14, post_h, 0.14) * Vector3(maxf(scale, 1.0), 1, maxf(scale, 1.0)), Transform3D(basis, Vector3(pp.x, pos.y + post_h * 0.5 - 0.05, pp.z)), Color("#6b4a32"))
	var board := Props.vc_commit(st, parent, 1.0, vis, both_sides)
	board.name = "SignBoard"
	for side in [0, 1]:
		if side == 1 and not both_sides:
			continue  # facade panels are only read from the street
		var lbl := Label3D.new()
		lbl.text = text if side == 0 else text.replace("->", "<~").replace("<-", "->").replace("<~", "<-")
		lbl.font_size = 64
		lbl.pixel_size = px
		lbl.outline_size = 6
		lbl.modulate = Color("#2b3a8c")
		lbl.outline_modulate = Color("#f3ead6")
		lbl.double_sided = false
		lbl.shaded = true  # dims with the board at night instead of glowing
		lbl.rotation.y = yaw + PI * side
		lbl.position = centre + nrm * (depth * 0.5 + 0.03) * (1.0 if side == 0 else -1.0)
		if _sign_font:
			lbl.font = _sign_font
		lbl.visibility_range_end = vis
		parent.add_child(lbl)


static func _box_collider_for(n: Node3D, parent: Node3D) -> void:
	var aabb := _world_aabb(n)
	if aabb.size.length() < 0.1:
		return
	Props.collider_box(aabb.size * Vector3(0.95, 1.0, 0.95), Transform3D(Basis(), aabb.get_center()), parent)


static func _world_aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in Toon._all_meshes(n):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := _rel_xform(m, n)
		var a := xf * m.mesh.get_aabb()
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return Transform3D(Basis.from_euler(n.rotation).scaled(n.scale), n.position) * out


static func _rel_xform(node: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D()
	var cur: Node = node
	while cur != null and cur != top:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


# ---------------------------------------------------------------- forest
static func _build_forest(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var types := ["tree-snow-a", "tree-snow-b", "tree-snow-c"]
	var per_type: Array = [[], [], []]
	var colliders := StaticBody3D.new()
	colliders.collision_layer = 1
	colliders.name = "TreeColliders"
	root.add_child(colliders)
	var placed := 0
	var tries := 0
	while placed < 420 and tries < 6000:
		tries += 1
		var x := rng.randf_range(-420, 420)
		var z := rng.randf_range(-420, 420)
		var fd := flat_dist(x, z)
		if fd < 16.0:
			continue
		if fd < 40.0 and rng.randf() < 0.6:
			continue
		var s := rng.randf_range(2.6, 4.4)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, height(x, z) - 0.1, z))
		per_type[placed % 3].append(xf)
		if absf(x) < 330 and absf(z) < 330:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.35 * s * 0.6
			cyl.height = 4.0
			cs.shape = cyl
			cs.position = Vector3(x, height(x, z) + 2.0, z)
			colliders.add_child(cs)
		placed += 1
	for i in 3:
		var path: String = Props.K + "holiday-kit/" + types[i] + ".glb"
		var inst := Toon.model(path)
		if inst == null:
			continue
		var meshes := Toon._all_meshes(inst)
		if meshes.is_empty():
			inst.free()
			continue
		var src := meshes[0] as MeshInstance3D
		var mesh := src.mesh
		var mat: Material = null
		var sm := mesh.surface_get_material(0)
		if sm is BaseMaterial3D and (sm as BaseMaterial3D).albedo_texture:
			mat = Toon.tex_mat((sm as BaseMaterial3D).albedo_texture, Color.WHITE, 1.0)
		inst.free()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var arr: Array = per_type[i]
		mm.instance_count = arr.size()
		for k in arr.size():
			mm.set_instance_transform(k, arr[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if mat:
			mmi.material_override = mat
		mmi.name = "Forest%d" % i
		root.add_child(mmi)


static func _build_bounds(root: Node3D) -> void:
	for side in [[Vector3(0, 20, -HALF), Vector3(HALF * 2, 60, 2)], [Vector3(0, 20, HALF), Vector3(HALF * 2, 60, 2)], [Vector3(-HALF, 20, 0), Vector3(2, 60, HALF * 2)], [Vector3(HALF, 20, 0), Vector3(2, 60, HALF * 2)]]:
		Props.collider_box(side[1], Transform3D(Basis(), side[0]), root)
