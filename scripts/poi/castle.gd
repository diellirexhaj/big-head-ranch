class_name PoiCastle
extends Node3D
## Snowcrown Castle: a castle on its own mountain in the north-east corner. A cobbled road branches
## off the campground track, winds once round the mountain (clockwise, constant slope) and ends on a
## forecourt in front of the west gate. Built from code; the mountain is part of MapBuilder.height()
## through Poi.shape(), so trees, players and vehicles all agree about the ground.

const NAME := "Snowcrown Castle"
const C := Vector2(350.0, -357.0)     # mountain centre (x, z)
const TOP := 40.0                     # height of the flat summit
const RP := 46.0                      # radius of the flat summit
const R_ZERO := 90.0                  # the cone meets the plain here
const R_FOOT := 94.0                  # outside this the mountain changes nothing
const AREA := Rect2(254.0, -453.0, 192.0, 192.0)
# the road is a spiral: r = R_S * exp(-(a - A_S) / SP_K), a from A_S to A_E (radians, clockwise on the map)
const A_S := 2.8798                   # 165 degrees: west-south-west foot
const A_E := 9.4248                   # 540 degrees: arrives on the west side of the summit
const R_S := 90.5
const SP_K := 8.934
const ROAD_W := 8.0
const BENCH := 6.5                    # the ground is level this far from the road centre
const BLEND := 11.5                   # ...and back on the mountain side here
const JUNCTION := Vector2(242.5, -248.0)   # on the campground track
const APPROACH: Array[Vector2] = [Vector2(242.5, -248.0), Vector2(256.0, -278.0), Vector2(265.0, -308.0)]
const STONE := Color("#6f6357")       # warm grey-brown: a dark shape against the white mountain and the sky
const STONE_DARK := Color("#4e443b")
const STONE_LIGHT := Color("#8c7f6f")
const STREAK := Color("#41382f")
const IVY := Color("#3e5a34")
const ROCK := Color("#625d57")
const ROOF := Color("#3b424d")
const WOOD := Color("#6b4a32")
const WOOD_DARK := Color("#4a3426")
const GOLD := Color("#f2b33d")
const CREAM := Color("#f3ead6")
const INK := Color("#2b3a8c")
const COBBLE := Color("#8d877c")
const IRON := Color("#3a3f4a")
const BANNER := Color("#b3312c")
const BANNER2 := Color("#e0a93a")     # the second heraldic colour (gold)
const SLIT := Color("#25272c")
const HAY := Color("#d8b25c")
const PINE := Color("#2f5a3c")
const BERRY := Color("#c4302b")
const SNOW := Color("#f4f8fc")
const GLOW := Color("#ffd98a")
const FIRE := Color("#ffa53a")
const Y := TOP
# castle walls (centre lines), gate in the west wall
const WX0 := 328.0
const WX1 := 384.0
const WZ0 := -385.0
const WZ1 := -329.0
const WALL_T := 3.0                   # thick enough for a wall walk on top
const WALL_H := 10.0                  # the wall walk is at this height
const WALL_FOOT := 4.0                # walls reach this far below the summit (the road shelf lowers the edge)
const GATE_Z := -357.0
const GATE_W := 5.0
const GATE_H := 6.5
const KEEP_C := Vector2(369.0, -357.0)
const KEEP_HALF := 8.0
const KEEP_H := 30.0
const KEEP_ROOF := 8.0
const TOWER_R := 5.0
const TREE_POS := Vector2(344.0, -357.0)
const BEACON_POS := Vector3(357.4, TOP + 1.0, -357.0)   # the brazier in front of the keep door
# dry ditch in front of the west wall, crossed by the drawbridge at the gate
const DITCH := Rect2(316.0, -381.0, 7.5, 48.0)
const DITCH_D := 1.5
# stairs up to the wall walk on the inside of the north and south walls (top end x, foot x)
const STAIR_TOP_X := 335.0
const STAIR_FOOT_X := 350.4
const K := "res://assets/models/kenney/"
const KH := "res://assets/models/cartoon/kaykit-medieval-hexagon/"

static var _road := PackedVector2Array()
static var _app := PackedVector2Array()
var _font: Font = null
var _flames: Array[Node3D] = []
var _burning := false
var _tick := 0.0


# ------------------------------------------------------------------ shape of the land
static func cone(r: float) -> float:
	return TOP * clampf((R_ZERO - r) / (R_ZERO - RP), 0.0, 1.0)


static func spiral_r(a: float) -> float:
	return R_S * exp(-(a - A_S) / SP_K)


static func spiral_point(a: float) -> Vector2:
	return C + Vector2(cos(a), sin(a)) * spiral_r(a)


## x = distance from p to the centre line of the mountain road, y = height of the road there.
static func road_near(p: Vector2) -> Vector2:
	var q := p - C
	var r := q.length()
	var a := atan2(q.y, q.x)
	var best := Vector2(1e9, 0.0)
	for n in 3:
		var au := a + TAU * float(n)
		if au < A_S or au > A_E:
			continue
		var rs := spiral_r(au)
		var d := absf(r - rs) * 0.99
		if d < best.x:
			best = Vector2(d, cone(rs))
	var e0 := spiral_point(A_S)
	var d0 := p.distance_to(e0)
	if d0 < best.x:
		best = Vector2(d0, 0.0)
	var d1 := p.distance_to(spiral_point(A_E))
	if d1 < best.x:
		best = Vector2(d1, TOP)
	return best


## Ground height with the mountain: `h` is what the map had here before.
static func shape(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	if not AREA.has_point(p):
		return h
	var r := p.distance_to(C)
	if r >= R_FOOT:
		return h
	var body := cone(r) + h * smoothstep(60.0, R_FOOT, r)
	var rn := road_near(p)
	if rn.x < BLEND:
		body = lerpf(rn.y, body, smoothstep(BENCH, BLEND, rn.x))
	return body - ditch(x, z)


## How deep the dry ditch in front of the gate wall is here (0 outside it); gentle sides, open ends.
static func ditch(x: float, z: float) -> float:
	if not DITCH.has_point(Vector2(x, z)):
		return 0.0
	var u := minf(x - DITCH.position.x, DITCH.end.x - x)
	var v := minf(z - DITCH.position.y, DITCH.end.y - z)
	return DITCH_D * smoothstep(0.0, 2.6, u) * smoothstep(0.0, 6.0, v)


## The coarse map ground is pushed down under the mountain; the fine mountain mesh replaces it.
static func ground_cut(x: float, z: float) -> float:
	if not AREA.has_point(Vector2(x, z)):
		return 0.0
	return 5.0 if Vector2(x, z).distance_to(C) < R_FOOT + 2.0 else 0.0


## The whole drive: approach from the campground track, then the spiral, about 3 m between points.
static func road() -> PackedVector2Array:
	if _road.is_empty():
		_road = approach().duplicate()
		var a := A_S
		while a < A_E:
			_road.append(spiral_point(a))
			a += 3.0 / spiral_r(a)
		_road.append(spiral_point(A_E))
	return _road


static func approach() -> PackedVector2Array:
	if _app.is_empty():
		var ctl: Array[Vector2] = []
		ctl.assign(APPROACH)
		ctl.append(spiral_point(A_S))
		ctl.append(spiral_point(A_S + 0.2))
		var n := ctl.size()
		for i in n - 2:
			var p0: Vector2 = ctl[maxi(i - 1, 0)]
			var p1: Vector2 = ctl[i]
			var p2: Vector2 = ctl[i + 1]
			var p3: Vector2 = ctl[mini(i + 2, n - 1)]
			var steps := maxi(2, int(p1.distance_to(p2) / 3.0))
			for k in steps:
				_app.append(p1.cubic_interpolate(p2, p0, p3, float(k) / float(steps)))
	return _app


## Distance to the levelled ground of the place (0 inside), for MapBuilder.flat_dist.
static func flat_dist(p: Vector2) -> float:
	var d := p.distance_to(C) - R_FOOT
	if d > 120.0:
		return d
	var ap := approach()
	for i in ap.size() - 1:
		d = minf(d, MapBuilder._seg_dist(p, ap[i], ap[i + 1]) - 5.0)
	return maxf(d, 0.0)


## Rectangles the house / tree / clutter generators must leave empty.
static func keep_clear() -> Array:
	var out: Array = [Rect2(C - Vector2(R_FOOT, R_FOOT), Vector2(R_FOOT, R_FOOT) * 2.0)]
	for q in approach():
		out.append(Rect2(q - Vector2(6.0, 6.0), Vector2(12.0, 12.0)))
	return out


## Lines for the paper map: [points, width in metres, colour, closed].
static func map_lines() -> Array:
	return [[road(), ROAD_W, Color("#8a7a66"), false]]


## Stops for the screenshot tour: [name, camera position, look-at].
static func tour_places() -> Array:
	return [
		["castle_far", Vector3(262.0, 9.0, -236.0), Vector3(350.0, 36.0, -357.0)],
		["castle_gate", Vector3(309.0, TOP + 3.2, -349.0), Vector3(330.0, TOP + 7.0, -357.5)],
		["castle_court", Vector3(334.0, TOP + 2.4, -346.0), Vector3(372.0, TOP + 8.0, -360.0)],
		["castle_view", Vector3(345.0, TOP + 11.9, -328.6), Vector3(120.0, 0.0, -60.0)],
		["castle_air", Vector3(262.0, 96.0, -282.0), Vector3(350.0, 34.0, -357.0)],
	]


## Where wall beacon `i` stands (0 north-west, 1 north-east, 2 south-east, 3 south-west).
static func beacon_pos(i: int) -> Vector3:
	var sx := -1.0 if (i == 0 or i == 3) else 1.0
	var sz := -1.0 if i < 2 else 1.0
	var cx := WX0 if sx < 0.0 else WX1
	var cz := WZ0 if sz < 0.0 else WZ1
	return Vector3(cx - sx * (TOWER_R + 1.5), TOP + WALL_H, cz - sz * (TOWER_R + 1.5))


# ------------------------------------------------------------------ build
static func build(root: Node3D) -> void:
	var n := PoiCastle.new()
	n.name = "SnowcrownCastle"
	n._construct()
	root.add_child(n)


func _construct() -> void:
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		_font = load(MapBuilder.SIGN_FONT)
	# --- rh2 seat --- on the new map (re-housed, scripts/ext/rh2/rh2_places.gd) only the castle on its summit shelf:
	# the plan has the mountain (castle rock) and Castle Road; the spiral road, the cone, its parapet and pines stay out
	var own_hill := not MapPlan.rehoused("castle")
	if own_hill:
		_build_mountain()
		_build_road()
	_build_castle()
	_build_yard()
	if own_hill:
		_build_parapet()
		_build_trees()
	_build_beacon()


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


## The mountain itself: a 2 m grid over the cone (the map ground is only a 6 m grid, too coarse for
## the road shelf), snow on the flats and grey rock where it is steep.
func _build_mountain() -> void:
	var step := 2.0
	var x0 := C.x - 112.0
	var z0 := maxf(C.y - 112.0, -MapBuilder.HALF + 1.0)
	var x1 := minf(C.x + 112.0, MapBuilder.HALF - 1.0)
	var z1 := C.y + 112.0
	var nx := int((x1 - x0) / step) + 1
	var nz := int((z1 - z0) / step) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	var use := PackedByteArray()
	use.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := x0 + ix * step
			var z := z0 + iz * step
			var e := Vector2(x, z).distance_to(C) - (R_FOOT + 2.0)
			if e > 13.0:
				continue
			use[iz * nx + ix] = 1
			# sits a touch above the true ground (more where the coarse map ground is curved: the rim),
			# then dives under the map ground at its outer edge
			var rimv := smoothstep(362.0, 448.0, maxf(absf(x), absf(z))) * 45.0
			var lift := 0.03 + 0.17 * smoothstep(0.0, 2.5, e) * smoothstep(0.2, 1.5, rimv)
			hs[iz * nx + ix] = MapBuilder.height(x, z) + lift - 0.78 * smoothstep(9.0, 12.5, e)
	var rock_n := FastNoiseLite.new()
	rock_n.seed = 24753
	rock_n.frequency = 0.09
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := PackedInt32Array()
	idx.resize(nx * nz)
	var count := 0
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			idx[i] = -1
			if use[i] == 0:
				continue
			var x := x0 + ix * step
			var z := z0 + iz * step
			var hl := hs[i - 1] if ix > 0 and use[i - 1] == 1 else hs[i]
			var hr := hs[i + 1] if ix < nx - 1 and use[i + 1] == 1 else hs[i]
			var hu := hs[i - nx] if iz > 0 and use[i - nx] == 1 else hs[i]
			var hd := hs[i + nx] if iz < nz - 1 and use[i + nx] == 1 else hs[i]
			var nrm := Vector3(hl - hr, step * 2.0, hu - hd).normalized()
			var rocky := 1.0 - smoothstep(0.70, 0.88, nrm.y + rock_n.get_noise_2d(x, z) * 0.13)
			rocky *= 1.0 - smoothstep(R_FOOT + 3.0, R_FOOT + 9.0, Vector2(x, z).distance_to(C))
			var col := MapBuilder.ground_color(x, z).lerp(ROCK.lerp(STONE_DARK, rock_n.get_noise_2d(z * 2.0, x * 2.0) * 0.5 + 0.5).srgb_to_linear(), rocky)
			st.set_color(col)
			st.set_uv(Vector2(x, z) * 0.05)
			st.set_normal(nrm)
			st.add_vertex(Vector3(x, hs[i], z))
			idx[i] = count
			count += 1
	for iz in nz - 1:
		for ix in nx - 1:
			var i := iz * nx + ix
			if idx[i] < 0 or idx[i + 1] < 0 or idx[i + nx] < 0 or idx[i + nx + 1] < 0:
				continue
			st.add_index(idx[i])
			st.add_index(idx[i + 1])
			st.add_index(idx[i + nx])
			st.add_index(idx[i + 1])
			st.add_index(idx[i + nx + 1])
			st.add_index(idx[i + nx])
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Mountain"
	mi.mesh = mesh
	var gm: Material = Toon.mat(Color("#dfe7f0"), 1.0)
	if Toon.shader():
		var sm := ShaderMaterial.new()
		sm.shader = Toon.shader()
		sm.set_shader_parameter("albedo", Color.WHITE)
		sm.set_shader_parameter("use_vertex_color", true)
		sm.set_shader_parameter("snow_receive", 0.35)
		sm.set_shader_parameter("rim_strength", 0.0)
		sm.set_shader_parameter("detail_mode", 1)
		gm = sm
	mi.material_override = gm
	add_child(mi)
	var sb := StaticBody3D.new()
	sb.name = "MountainBody"
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	add_child(sb)


func _build_road() -> void:
	var pts := road()
	MapBuilder._ribbon(pts, ROAD_W + 2.4, 0.08, Color("#f7f9fc"), false, self, "snow", false)
	MapBuilder._ribbon(pts, ROAD_W, 0.11, COBBLE, false, self, "dirt", true)


# ------------------------------------------------------------------ the castle on the summit
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, inside: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	var pts: Array[Vector3] = [a, b, c]
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		pts = [a, c, b]
		n = -n
	for p: Vector3 in pts:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


## Four-sided roof standing on `base` (centre of its square foot).
static func _pyramid(st: SurfaceTool, base: Vector3, half: float, h: float, col: Color) -> void:
	var apex := base + Vector3(0.0, h, 0.0)
	var k: Array[Vector3] = [Vector3(-half, 0.0, -half), Vector3(half, 0.0, -half), Vector3(half, 0.0, half), Vector3(-half, 0.0, half)]
	for i in 4:
		_tri(st, base + k[i], base + k[(i + 1) % 4], apex, col, base + Vector3(0.0, h * 0.3, 0.0))


## Like Props.vc_commit, but the vertex colours are turned from screen colours into light values first, so a
## colour here shows the same as the same colour in Toon.mat() (the toon shader uses vertex colours raw).
func _commit(st: SurfaceTool, parent: Node3D, snow: float = 1.0) -> MeshInstance3D:
	var arrays := st.commit_to_arrays()
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in cols.size():
		cols[i] = cols[i].srgb_to_linear()
	arrays[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = Props.vc_mat(snow)
	parent.add_child(mi)
	return mi


func _mm(mesh: Mesh, xforms: Array, mat: Material, shadows: bool = true) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


static func _cyl(r_top: float, r_bot: float, h: float, sides: int = 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _solid(size: Vector3, pos: Vector3) -> void:
	Props.collider_box(size, Transform3D(Basis(), pos), self)


func _solid_round(radius: float, h: float, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = h
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	add_child(sb)


## Stands a model on the ground at `pos`, scaled so it is `height` tall.
func _place(path: String, pos: Vector3, yaw: float, height: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var m := Props.load_model(path)
	if m == null:
		return null
	var bb := Props.bounds(m)
	var s := height / maxf(bb.size.y, 0.01)
	m.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos - Vector3(0.0, bb.position.y * s, 0.0))
	add_child(m)
	return m


## Ring of pine twigs with berries and a red bow, standing in the plane across `axis` (Vector3.RIGHT = faces x).
static func _wreath(st: SurfaceTool, c: Vector3, axis: Vector3, r: float) -> void:
	var u := Vector3.FORWARD if absf(axis.x) > 0.5 else Vector3.RIGHT
	var basis := Basis(axis.cross(Vector3.UP).normalized(), Vector3.UP, axis)
	for i in 14:
		var a := TAU * float(i) / 14.0
		var p := c + (u * cos(a) + Vector3.UP * sin(a)) * r
		var tw := Basis(axis, a) * basis
		Props.vc_box(st, Vector3(r * 0.62, r * 0.36, 0.22), Transform3D(tw, p), PINE)
		if i % 3 == 0:
			Props.vc_box(st, Vector3(0.14, 0.14, 0.14), _at(p.x + axis.x * 0.12, p.y, p.z + axis.z * 0.12), BERRY)
	var b := c - Vector3.UP * r + axis * 0.14
	Props.vc_box(st, Vector3(0.12, 0.3, 0.3) if absf(axis.x) > 0.5 else Vector3(0.3, 0.3, 0.12), _at(b.x, b.y, b.z), BERRY)
	Props.vc_box(st, (Vector3(0.1, 0.18, 0.62) if absf(axis.x) > 0.5 else Vector3(0.62, 0.18, 0.1)), _at(b.x, b.y + 0.05, b.z), BERRY)


## Sagging pine garland from a to b with red and gold baubles.
static func _garland(st: SurfaceTool, a: Vector3, b: Vector3, sag: float) -> void:
	var n := maxi(4, int(a.distance_to(b) / 0.32))
	for i in n + 1:
		var t := float(i) / float(n)
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		Props.vc_box(st, Vector3(0.34, 0.3, 0.34), Transform3D(Basis(Vector3.UP, float(i) * 0.7), p), PINE)
		if i % 4 == 2:
			Props.vc_box(st, Vector3(0.16, 0.16, 0.16), _at(p.x, p.y - 0.2, p.z), BERRY if i % 8 == 2 else BANNER2)


## Long hanging banner in the two castle colours (red and gold halves, a gold or red crown on it).
static func _banner(st: SurfaceTool, top: Vector3, out: Vector3, w: float, h: float) -> void:
	var side := Vector3(-out.z, 0.0, out.x)
	var thin := Vector3(0.08, h, w * 0.5) if absf(out.x) > 0.5 else Vector3(w * 0.5, h, 0.08)
	var c := top - Vector3.UP * h * 0.5 + out * 0.06
	Props.vc_box(st, thin, Transform3D(Basis(), c - side * w * 0.25), BANNER)
	Props.vc_box(st, thin, Transform3D(Basis(), c + side * w * 0.25), BANNER2)
	var cr := c + out * 0.03 + Vector3.UP * h * 0.1
	var cs := Vector3(0.06, w * 0.14, w * 0.14) if absf(out.x) > 0.5 else Vector3(w * 0.14, w * 0.14, 0.06)
	for k in 3:
		var q := cr + side * (float(k) - 1.0) * w * 0.17
		Props.vc_box(st, cs, Transform3D(Basis(), q), BANNER2 if k != 1 else BANNER)
	Props.vc_box(st, Vector3(0.06, w * 0.08, w * 0.6) if absf(out.x) > 0.5 else Vector3(w * 0.6, w * 0.08, 0.06), Transform3D(Basis(), cr - Vector3.UP * w * 0.1), GOLD)
	Props.vc_box(st, Vector3(0.16, 0.16, w + 0.4) if absf(out.x) > 0.5 else Vector3(w + 0.4, 0.16, 0.16), Transform3D(Basis(), top + out * 0.1), WOOD_DARK)


## Torch on a wall: iron bracket, wooden stick, a flame that glows (flame transform goes to `flames`).
static func _torch(st: SurfaceTool, p: Vector3, out: Vector3, flames: Array) -> void:
	Props.vc_box(st, Vector3(0.12, 0.12, 0.12) + out.abs() * 0.4, Transform3D(Basis(), p + out * 0.2), IRON)
	Props.vc_box(st, Vector3(0.12, 0.7, 0.12), Transform3D(Basis(), p + out * 0.42 + Vector3.UP * 0.2), WOOD)
	flames.append(Transform3D(Basis().scaled(Vector3(0.5, 0.6, 0.5)), p + out * 0.42 + Vector3.UP * 0.82))


## Stone frame standing proud round a window (so the glass sits back), with a sill.
static func _frame(st: SurfaceTool, c: Vector3, out: Vector3, w: float, h: float) -> void:
	var side := Vector3(absf(out.z), 0.0, absf(out.x))
	var o := out * 0.16
	for e: float in [-1.0, 1.0]:
		Props.vc_box(st, side * 0.24 + out.abs() * 0.32 + Vector3(0.0, h + 0.3, 0.0), Transform3D(Basis(), c + o + side * e * (w * 0.5 + 0.12)), STONE_LIGHT)
	Props.vc_box(st, side * (w + 0.5) + out.abs() * 0.32 + Vector3(0.0, 0.24, 0.0), Transform3D(Basis(), c + o + Vector3(0.0, h * 0.5 + 0.12, 0.0)), STONE_LIGHT)
	Props.vc_box(st, side * (w + 0.7) + out.abs() * 0.42 + Vector3(0.0, 0.18, 0.0), Transform3D(Basis(), c + out * 0.2 - Vector3(0.0, h * 0.5 + 0.09, 0.0)), STONE_LIGHT.lightened(0.05))


## Iron brazier on three legs with a glowing fire.
func _brazier(st: SurfaceTool, p: Vector3, flames: Array) -> void:
	for k in 3:
		var a := TAU * float(k) / 3.0
		Props.vc_beam(st, p + Vector3(cos(a) * 0.55, 0.0, sin(a) * 0.55), p + Vector3(cos(a) * 0.3, 1.0, sin(a) * 0.3), 0.1, IRON)
	Props.vc_box(st, Vector3(0.95, 0.3, 0.95), _at(p.x, p.y + 1.1, p.z), IRON)
	Props.vc_box(st, Vector3(0.75, 0.1, 0.75), _at(p.x, p.y + 1.27, p.z), Color("#5a3a26"))
	flames.append(Transform3D(Basis(), p + Vector3(0.0, 1.32, 0.0)))
	_solid(Vector3(0.9, 1.3, 0.9), Vector3(p.x, p.y + 0.65, p.z))


## Wooden cart with two wheels (wheel transforms go to `wheels`), loaded with hay or crates.
func _cart(st: SurfaceTool, p: Vector3, yaw: float, hay: bool, wheels: Array) -> void:
	var b := Basis(Vector3.UP, yaw)
	var xf := Transform3D(b, p)
	Props.vc_box(st, Vector3(1.6, 0.18, 2.8), xf * _at(0.0, 0.85, 0.0), WOOD)
	for sx: float in [-0.75, 0.75]:
		Props.vc_box(st, Vector3(0.1, 0.5, 2.8), xf * _at(sx, 1.15, 0.0), WOOD_DARK)
	Props.vc_box(st, Vector3(1.6, 0.5, 0.1), xf * _at(0.0, 1.15, 1.35), WOOD_DARK)
	Props.vc_box(st, Vector3(0.1, 0.1, 2.0), xf * _at(-0.35, 0.75, -2.2), WOOD_DARK)
	Props.vc_box(st, Vector3(0.1, 0.1, 2.0), xf * _at(0.35, 0.75, -2.2), WOOD_DARK)
	if hay:
		Props.vc_box(st, Vector3(1.45, 0.9, 2.6), xf * _at(0.0, 1.4, 0.0), HAY)
		Props.vc_box(st, Vector3(1.1, 0.5, 2.0), xf * _at(0.0, 2.05, 0.1), HAY.lightened(0.08))
	else:
		Props.vc_box(st, Vector3(0.7, 0.6, 0.7), xf * _at(-0.35, 1.25, 0.6), WOOD.lightened(0.15))
		Props.vc_box(st, Vector3(0.7, 0.6, 0.7), xf * _at(0.3, 1.25, -0.5), WOOD.lightened(0.1))
		Props.vc_box(st, Vector3(0.6, 0.5, 0.6), xf * _at(0.2, 1.8, 0.4), WOOD.lightened(0.2))
	for sx: float in [-0.95, 0.95]:
		wheels.append(Transform3D(b * Basis(Vector3.BACK, PI * 0.5), xf * Vector3(sx, 0.62, 0.2)))
	if absf(sin(yaw)) < 0.5:
		_solid(Vector3(2.0, 1.8, 3.0), p + Vector3(0.0, 0.9, 0.0))
	else:
		_solid(Vector3(3.0, 1.8, 2.0), p + Vector3(0.0, 0.9, 0.0))


func _build_castle() -> void:
	var st := Props.vc_begin()
	var sr := Props.vc_begin()     # roofs: these take snow from the shader
	var cx := (WX0 + WX1) * 0.5
	var cz := (WZ0 + WZ1) * 0.5
	var g0 := GATE_Z - GATE_W * 0.5
	var g1 := GATE_Z + GATE_W * 0.5
	var glow_x: Array = []     # windows on faces that look along x
	var glow_z: Array = []     # windows on faces that look along z
	var flames: Array = []     # torch and brazier fires
	var ft := WALL_FOOT if not MapPlan.rehoused("castle") else 0.3   # --- rh2 seat --- the plateau is flat to its edge
	# --- curtain walls: [centre x, centre z, size x, size z, outward sign]; the top is a wall walk
	var runs: Array = [
		[cx, WZ0, WX1 - WX0, WALL_T, -1.0], [cx, WZ1, WX1 - WX0, WALL_T, 1.0], [WX1, cz, WALL_T, WZ1 - WZ0, 1.0],
		[WX0, (WZ0 + g0) * 0.5, WALL_T, g0 - WZ0, -1.0], [WX0, (g1 + WZ1) * 0.5, WALL_T, WZ1 - g1, -1.0],
	]
	for r: Array in runs:
		var px: float = r[0]
		var pz: float = r[1]
		var sx: float = r[2]
		var sz: float = r[3]
		var osg: float = r[4]
		var along_x := sx > sz
		var run_len := sx if along_x else sz
		var outv := Vector3(0.0, 0.0, osg) if along_x else Vector3(osg, 0.0, 0.0)
		var tang := Vector3(1.0, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, 1.0)
		var mid := Vector3(px, 0.0, pz)
		var face := mid + outv * WALL_T * 0.5          # outer face
		var inner := mid - outv * WALL_T * 0.5
		# block courses, each a slightly different tint, every other one a little proud of the wall
		var yy := -ft
		var ck := 0
		while yy < WALL_H - 0.01:
			var hh := minf(1.3, WALL_H - yy)
			var tint := STONE.lightened(0.05 * float((ck * 7 + int(px + pz)) % 3)).darkened(0.04 * float((ck * 5 + int(px)) % 2))
			Props.vc_box(st, Vector3(sx, hh, sz) + outv.abs() * (0.06 if ck % 2 == 0 else 0.0), _at(px, Y + yy + hh * 0.5, pz), tint)
			yy += hh
			ck += 1
		# sloped (stepped) plinth of darker stone, a string course half way up
		for k in 3:
			var out_k := 1.2 - float(k) * 0.4
			var top_k := 0.7 + float(k) * 0.6
			var pc := mid + outv * (WALL_T * 0.5 + out_k * 0.5 - 0.05)
			Props.vc_box(st, Vector3(sx, ft + top_k, sz) - outv.abs() * (WALL_T - out_k - 0.1) + tang * 0.0, _at(pc.x, Y + (top_k - ft) * 0.5, pc.z), STONE_DARK.lightened(0.04 * float(k)))
		var sc := face + outv * 0.12
		Props.vc_box(st, Vector3(sx, 0.32, sz) - outv.abs() * (WALL_T - 0.3), _at(sc.x, Y + 4.4, sc.z), STONE_LIGHT)
		# walk collider (its top is the walk) + a breast-high parapet on the outer edge
		_solid(Vector3(sx, WALL_H + ft, sz), Vector3(px, Y + (WALL_H - ft) * 0.5, pz))
		var pe := mid + outv * (WALL_T * 0.5 + 0.15)    # the battlements overhang the wall face on corbels
		_solid(Vector3(sx, 1.4, sz) - outv.abs() * (WALL_T - 0.6), Vector3(pe.x, Y + WALL_H + 0.7, pe.z))
		# parapet: low base, merlons with snow caps, machicolation band and corbels on the outside
		Props.vc_box(st, Vector3(sx, 0.55, sz) - outv.abs() * (WALL_T - 0.6), _at(pe.x, Y + WALL_H + 0.27, pe.z), STONE)
		Props.vc_box(st, Vector3(sx, 0.5, sz) - outv.abs() * (WALL_T - 0.9), _at(face.x + outv.x * 0.3, Y + WALL_H - 0.25, face.z + outv.z * 0.3), STONE_LIGHT)
		var wk := mid - outv * 0.45
		Props.vc_box(st, Vector3(sx, 0.08, sz) - outv.abs() * 0.9, _at(wk.x, Y + WALL_H + 0.04, wk.z), SNOW)
		var ie := inner + outv * 0.15
		Props.vc_box(st, Vector3(sx, 0.3, sz) - outv.abs() * (WALL_T - 0.3), _at(ie.x, Y + WALL_H + 0.15, ie.z), STONE_LIGHT)
		var count := int(run_len / 2.0)
		var msz := tang * 1.1 + outv.abs() * 0.62 + Vector3(0.0, 1.3, 0.0)
		for i in count:
			var t := -run_len * 0.5 + (float(i) + 0.5) * run_len / float(count)
			var mp := pe + tang * t
			Props.vc_box(st, msz, _at(mp.x, Y + WALL_H + 0.65, mp.z), STONE)
			Props.vc_box(st, msz + Vector3(0.08, -1.17, 0.08), _at(mp.x, Y + WALL_H + 1.36, mp.z), SNOW)
			var cp := face + tang * t + outv * 0.3
			Props.vc_box(st, tang * 0.45 + outv.abs() * 0.6 + Vector3(0.0, 0.5, 0.0), _at(cp.x, Y + WALL_H - 0.75, cp.z), STONE_DARK)
			Props.vc_box(st, tang * 0.45 + outv.abs() * 0.3 + Vector3(0.0, 0.4, 0.0), _at(cp.x - outv.x * 0.15, Y + WALL_H - 1.2, cp.z - outv.z * 0.15), STONE_DARK)
			if (i * 7 + int(px)) % 3 != 0:
				var sl := 1.2 + float((i * 13 + int(pz)) % 5) * 0.55
				var sp2 := face + tang * (t + 0.5) + outv * 0.02
				Props.vc_box(st, tang * (0.22 + 0.1 * float(i % 2)) + outv.abs() * 0.04 + Vector3(0.0, sl, 0.0), _at(sp2.x, Y + WALL_H - 1.3 - sl * 0.5, sp2.z), STREAK)
		# arrow slits and buttresses on the outside, torches on the inside
		var ns := int(run_len / 6.0)
		for i in ns:
			var t := -run_len * 0.5 + (float(i) + 0.5) * run_len / float(ns)
			var sp := face + tang * t + outv * 0.03
			Props.vc_box(st, tang * 0.24 + outv.abs() * 0.08 + Vector3(0.0, 1.7, 0.0), _at(sp.x, Y + 6.6, sp.z), SLIT)
			Props.vc_box(st, tang * 0.7 + outv.abs() * 0.08 + Vector3(0.0, 0.22, 0.0), _at(sp.x, Y + 6.6, sp.z), SLIT)
			for e: float in [-0.3, 0.3]:   # deep stone frame round the slit
				var fp := face + tang * (t + e) + outv * 0.14
				Props.vc_box(st, tang * 0.22 + outv.abs() * 0.28 + Vector3(0.0, 2.2, 0.0), _at(fp.x, Y + 6.6, fp.z), STONE_LIGHT)
			for e: float in [-1.2, 1.2]:
				var fp := face + tang * t + outv * 0.14
				Props.vc_box(st, tang * 0.82 + outv.abs() * 0.28 + Vector3(0.0, 0.2, 0.0), _at(fp.x, Y + 6.6 + e, fp.z), STONE_LIGHT)
			if i < ns - 1:
				var bp := face + tang * (t + run_len * 0.5 / float(ns))
				var b1 := bp + outv * 0.6
				Props.vc_box(st, tang * 1.5 + outv.abs() * 1.2 + Vector3(0.0, 5.0 + ft, 0.0), _at(b1.x, Y + (5.0 - ft) * 0.5, b1.z), STONE_DARK)
				var b2 := bp + outv * 0.35
				Props.vc_box(st, tang * 1.3 + outv.abs() * 0.7 + Vector3(0.0, 2.5, 0.0), _at(b2.x, Y + 6.25, b2.z), STONE)
				_solid(tang * 1.5 + outv.abs() * 1.2 + Vector3(0.0, 5.0 + ft, 0.0), Vector3(b1.x, Y + (5.0 - ft) * 0.5, b1.z))
			if i % 2 == 1:
				_torch(st, inner + tang * t + Vector3(0.0, Y + 3.4, 0.0), -outv, flames)
			else:   # slit with a frame on the courtyard side too
				var ip := inner + tang * t - outv * 0.03
				Props.vc_box(st, tang * 0.24 + outv.abs() * 0.08 + Vector3(0.0, 1.7, 0.0), _at(ip.x, Y + 6.6, ip.z), SLIT)
				for e: float in [-0.3, 0.3]:
					var fp2 := inner + tang * (t + e) - outv * 0.12
					Props.vc_box(st, tang * 0.22 + outv.abs() * 0.24 + Vector3(0.0, 2.2, 0.0), _at(fp2.x, Y + 6.6, fp2.z), STONE_LIGHT)
			if (i + int(px * 0.1)) % 3 == 0:   # ivy climbing the outer face
				for k in 7:
					var iv := face + tang * (t + 1.5 + float(k % 3) * 0.55 - 0.5) + outv * 0.05
					var ih := 0.6 + float((k * 5 + i) % 4) * 0.35
					Props.vc_box(st, tang * (0.7 + 0.2 * float(k % 2)) + outv.abs() * 0.12 + Vector3(0.0, ih, 0.0), _at(iv.x, Y + 0.9 + float(k) * 0.55, iv.z), IVY if k % 2 == 0 else IVY.lightened(0.12))
	# --- stairs up to the wall walk on the inside of the north and south walls
	for side: float in [-1.0, 1.0]:
		var wz := WZ0 if side < 0.0 else WZ1
		var zc := wz - side * (WALL_T * 0.5 + 1.0)    # 2 m wide, against the inner face
		var steps := 20
		var run := STAIR_FOOT_X - STAIR_TOP_X
		for i in steps:
			var x1 := STAIR_FOOT_X - run * float(i) / float(steps)
			var x2 := STAIR_FOOT_X - run * float(i + 1) / float(steps)
			var hh := WALL_H * float(i + 1) / float(steps)
			Props.vc_box(st, Vector3(x1 - x2, hh, 2.0), _at((x1 + x2) * 0.5, Y + hh * 0.5, zc), STONE_DARK if i % 2 == 0 else STONE)
			Props.vc_box(st, Vector3(x1 - x2 + 0.02, 0.06, 2.02), _at((x1 + x2) * 0.5, Y + hh - 0.02, zc), STONE_LIGHT)
		var a := Vector3(STAIR_FOOT_X + 0.4, Y, zc)
		var b := Vector3(STAIR_TOP_X, Y + WALL_H + 0.25, zc)
		var d := (a - b).normalized()
		var up := Vector3(-d.y, d.x, 0.0)
		if up.y < 0.0:
			up = -up
		var bs := Basis(d, up, Vector3.BACK)
		Props.collider_box(Vector3(a.distance_to(b), 1.0, 2.0), Transform3D(bs, (a + b) * 0.5 - up * 0.5), self)
		_solid(Vector3(8.0, 5.0, 2.0), Vector3(STAIR_TOP_X + 4.0, Y + 2.5, zc))
		# landing at the top, between the stairs and the corner tower
		Props.vc_box(st, Vector3(2.8, WALL_H, 2.0), _at(STAIR_TOP_X - 1.3, Y + WALL_H * 0.5, zc), STONE_DARK)
		Props.vc_box(st, Vector3(2.82, 0.06, 2.02), _at(STAIR_TOP_X - 1.3, Y + WALL_H - 0.01, zc), SNOW)
		_solid(Vector3(2.8, WALL_H, 2.0), Vector3(STAIR_TOP_X - 1.3, Y + WALL_H * 0.5, zc))
	# --- gatehouse: two square towers, the block over the gate with machicolations, portcullis, drawbridge
	var gx := WX0 - 1.25
	var front := gx - 2.75
	for sgn: float in [-1.0, 1.0]:
		var tz := GATE_Z + sgn * (GATE_W * 0.5 + 2.75)
		Props.vc_box(st, Vector3(5.5, 17.0 + ft, 5.5), _at(gx, Y + (17.0 - ft) * 0.5, tz), STONE)
		Props.vc_box(st, Vector3(6.3, ft + 1.8, 6.3), _at(gx, Y + (1.8 - ft) * 0.5, tz), STONE_DARK)
		Props.vc_box(st, Vector3(6.2, 0.7, 6.2), _at(gx, Y + 16.6, tz), STONE_LIGHT)
		var cy := 3.0
		while cy < 16.0:
			Props.vc_box(st, Vector3(5.58, 0.1, 5.58), _at(gx, Y + cy, tz), STONE_DARK)
			cy += 1.3
		for k in 3:
			var o := (float(k) - 1.0) * 2.1
			for e: Vector2 in [Vector2(o, -2.75), Vector2(o, 2.75), Vector2(-2.75, o), Vector2(2.75, o)]:
				Props.vc_box(st, Vector3(1.1, 1.2, 1.1), _at(gx + e.x, Y + 17.6, tz + e.y), STONE)
				Props.vc_box(st, Vector3(1.18, 0.14, 1.18), _at(gx + e.x, Y + 18.27, tz + e.y), SNOW)
		_solid(Vector3(5.5, 17.0 + ft, 5.5), Vector3(gx, Y + (17.0 - ft) * 0.5, tz))
		_banner(st, Vector3(front - 0.02, Y + 14.6, tz), Vector3(-1.0, 0.0, 0.0), 2.2, 6.0)
		_torch(st, Vector3(front, Y + 3.6, GATE_Z + sgn * (GATE_W * 0.5 + 1.0)), Vector3(-1.0, 0.0, 0.0), flames)
		glow_x.append(_at(front - 0.02, Y + 4.8, tz + sgn * 1.2))
		Props.vc_box(st, Vector3(0.12, 3.2, 0.12), _at(gx, Y + 19.8, tz), WOOD_DARK)
		Props.vc_box(st, Vector3(0.06, 0.9, 1.6), _at(gx, Y + 20.8, tz + 0.85), BANNER if sgn < 0.0 else BANNER2)
	var gh := 15.0 - GATE_H
	Props.vc_box(st, Vector3(5.5, gh, GATE_W + 0.2), _at(gx, Y + GATE_H + gh * 0.5, GATE_Z), STONE)
	Props.vc_box(st, Vector3(4.0, 0.2, GATE_W), _at(gx + 0.75, Y + GATE_H - 0.05, GATE_Z), SLIT)
	var ar := GATE_W * 0.5
	var ay := GATE_H - ar           # springing line of the round arch
	for k in 10:                    # stone filling above the arch, 1.5 m deep
		var zc := g0 + (float(k) + 0.5) * GATE_W / 10.0
		var dz := absf(zc - GATE_Z)
		var hb := ay + sqrt(maxf(ar * ar - dz * dz, 0.0))
		if GATE_H - hb > 0.02:
			Props.vc_box(st, Vector3(1.5, GATE_H - hb, GATE_W / 10.0 + 0.01), _at(front + 0.75, Y + (hb + GATE_H) * 0.5, zc), STONE)
	for k in 13:                    # voussoirs of the arch ring, the keystone a little bigger
		var a := PI * float(k) / 12.0
		var rc := ar + 0.4
		var vp := Vector3(front - 0.12, Y + ay + sin(a) * rc, GATE_Z - cos(a) * rc)
		var big := 1.25 if k == 6 else 1.0
		Props.vc_box(st, Vector3(0.5, 0.8 * big, 0.58 * big), Transform3D(Basis(Vector3.RIGHT, -(a - PI * 0.5)), vp), STONE_LIGHT if k % 2 == 0 else STONE_LIGHT.darkened(0.08))
	for sgn: float in [-1.0, 1.0]:   # jambs
		Props.vc_box(st, Vector3(0.5, ay, 0.6), _at(front - 0.12, Y + ay * 0.5, GATE_Z + sgn * (ar + 0.3)), STONE_LIGHT.darkened(0.04))
	# shield with the castle arms (quartered red and gold, a gold rim) above the arch
	var shp := Vector3(front - 0.3, Y + GATE_H + 2.1, GATE_Z)
	Props.vc_box(st, Vector3(0.1, 1.5, 1.6), _at(shp.x + 0.04, shp.y, shp.z), GOLD)
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		Props.vc_box(st, Vector3(0.1, 0.65, 0.7), _at(shp.x, shp.y + q.y * 0.34, shp.z + q.x * 0.37), BANNER if q.x * q.y > 0.0 else BANNER2)
	Props.vc_box(st, Vector3(0.12, 1.0, 1.0), Transform3D(Basis(Vector3.RIGHT, PI * 0.25), Vector3(shp.x + 0.02, shp.y - 0.72, shp.z)), GOLD)
	Props.vc_box(st, Vector3(0.1, 0.84, 0.84), Transform3D(Basis(Vector3.RIGHT, PI * 0.25), Vector3(shp.x - 0.01, shp.y - 0.72, shp.z)), BANNER)
	Props.vc_box(st, Vector3(0.1, 0.65, 1.45), _at(shp.x - 0.02, shp.y - 0.4, shp.z), BANNER2)
	for k in 5:
		Props.vc_box(st, Vector3(0.6, 0.6, 0.6), _at(front - 0.3, Y + 13.4, GATE_Z + (float(k) - 2.0) * 1.1), STONE_DARK)
		Props.vc_box(st, Vector3(0.8, 1.2, 0.9), _at(front - 0.1, Y + 15.6, GATE_Z + (float(k) - 2.0) * 1.1), STONE)
		Props.vc_box(st, Vector3(0.88, 0.14, 0.98), _at(front - 0.1, Y + 16.27, GATE_Z + (float(k) - 2.0) * 1.1), SNOW)
	_solid(Vector3(5.5, gh, GATE_W), Vector3(gx, Y + GATE_H + gh * 0.5, GATE_Z))
	_wreath(st, Vector3(front - 0.25, Y + 12.4, GATE_Z), Vector3(-1.0, 0.0, 0.0), 0.9)
	_garland(st, Vector3(front - 0.3, Y + GATE_H + 0.9, g0 - 0.6), Vector3(front - 0.3, Y + GATE_H + 0.9, g1 + 0.6), 0.9)
	for sgn: float in [-1.0, 1.0]:
		glow_x.append(_at(front - 0.02, Y + 10.6, GATE_Z + sgn * 1.6))
		_frame(st, Vector3(front, Y + 10.6, GATE_Z + sgn * 1.6), Vector3(-1.0, 0.0, 0.0), 1.0, 1.9)
	# portcullis, half raised (bottom spikes 4 m up, so even a truck fits under it)
	var pcx := front + 1.7
	for i in 8:
		var z := g0 + 0.3 + float(i) * (GATE_W - 0.6) / 7.0
		Props.vc_box(st, Vector3(0.16, 1.6, 0.16), _at(pcx, Y + GATE_H - 0.8, z), IRON)
		Props.vc_box(st, Vector3(0.1, 0.45, 0.1), _at(pcx, Y + GATE_H - 1.8, z), IRON)
	for yb: float in [GATE_H - 1.45, GATE_H - 0.6]:
		Props.vc_box(st, Vector3(0.14, 0.14, GATE_W), _at(pcx, Y + yb, GATE_Z), IRON)
	# gate leaves standing open against the passage walls
	for sgn: float in [-1.0, 1.0]:
		var lz := GATE_Z + sgn * (GATE_W * 0.5 - 0.15)
		Props.vc_box(st, Vector3(2.6, GATE_H - 0.6, 0.2), _at(WX0 + 0.3, Y + (GATE_H - 0.6) * 0.5, lz), WOOD_DARK)
		for yb: float in [1.0, 3.0, 5.0]:
			Props.vc_box(st, Vector3(2.5, 0.16, 0.26), _at(WX0 + 0.3, Y + yb, lz), IRON)
	# drawbridge over the dry ditch, with its chains up to the gatehouse
	var bx0 := DITCH.position.x - 0.6
	var bx1 := front + 0.2
	Props.vc_box(st, Vector3(bx1 - bx0, 0.3, GATE_W - 0.4), _at((bx0 + bx1) * 0.5, Y - 0.08, GATE_Z), WOOD)
	var pl := bx0 + 0.25
	while pl < bx1:
		Props.vc_box(st, Vector3(0.08, 0.04, GATE_W - 0.4), _at(pl, Y + 0.08, GATE_Z), WOOD_DARK)
		pl += 0.7
	for sgn: float in [-1.0, 1.0]:
		var ez := GATE_Z + sgn * (GATE_W * 0.5 - 0.3)
		Props.vc_box(st, Vector3(bx1 - bx0, 1.0, 0.22), _at((bx0 + bx1) * 0.5, Y + 0.45, ez), WOOD_DARK)
		Props.vc_beam(st, Vector3(bx0 + 0.3, Y + 0.3, ez), Vector3(front - 0.1, Y + GATE_H + 1.4, ez), 0.12, IRON)
		_solid(Vector3(bx1 - bx0, 1.1, 0.3), Vector3((bx0 + bx1) * 0.5, Y + 0.55, ez + sgn * 0.1))
	Props.collider_box(Vector3(bx1 - bx0, 0.8, GATE_W - 0.4), _at((bx0 + bx1) * 0.5, Y - 0.38, GATE_Z), self, "wood")
	# --- the keep: big stone tower with corner turrets, warm windows, a banner and a wreath on the door
	var kx := KEEP_C.x
	var kz := KEEP_C.y
	var kh := KEEP_HALF
	var kyy := -1.0
	var kk := 0
	while kyy < KEEP_H - 0.01:
		var hh2 := minf(1.5, KEEP_H - kyy)
		var tint2 := STONE.lightened(0.05 * float((kk * 7) % 3)).darkened(0.04 * float(kk % 2))
		Props.vc_box(st, Vector3(kh * 2.0, hh2, kh * 2.0) + Vector3(0.06, 0.0, 0.06) * float(kk % 2), _at(kx, Y + kyy + hh2 * 0.5, kz), tint2)
		kyy += hh2
		kk += 1
	Props.vc_box(st, Vector3(kh * 2.0 + 1.4, 1.0, kh * 2.0 + 1.4), _at(kx, Y + 0.4, kz), STONE_DARK)
	Props.vc_box(st, Vector3(kh * 2.0 + 0.8, 1.0, kh * 2.0 + 0.8), _at(kx, Y + 1.2, kz), STONE_DARK.lightened(0.05))
	Props.vc_box(st, Vector3(kh * 2.0 + 0.4, 0.4, kh * 2.0 + 0.4), _at(kx, Y + 11.0, kz), STONE_LIGHT)
	Props.vc_box(st, Vector3(kh * 2.0 + 1.0, 0.7, kh * 2.0 + 1.0), _at(kx, Y + KEEP_H - 0.35, kz), STONE_LIGHT)

	for i in 8:
		var t := (float(i) - 3.5) * 2.0
		for sgn: float in [-1.0, 1.0]:
			Props.vc_box(st, Vector3(1.2, 1.2, 0.7), _at(kx + t, Y + KEEP_H + 0.6, kz + sgn * (kh + 0.15)), STONE)
			Props.vc_box(st, Vector3(0.7, 1.2, 1.2), _at(kx + sgn * (kh + 0.15), Y + KEEP_H + 0.6, kz + t), STONE)
			Props.vc_box(st, Vector3(1.28, 0.14, 0.78), _at(kx + t, Y + KEEP_H + 1.27, kz + sgn * (kh + 0.15)), SNOW)
			Props.vc_box(st, Vector3(0.78, 0.14, 1.28), _at(kx + sgn * (kh + 0.15), Y + KEEP_H + 1.27, kz + t), SNOW)
	_pyramid(sr, Vector3(kx, Y + KEEP_H, kz), kh - 1.2, KEEP_ROOF, ROOF)
	Props.vc_box(st, Vector3(1.7, 0.5, 1.7), _at(kx, Y + KEEP_H + KEEP_ROOF - 0.2, kz), IRON)
	_solid(Vector3(kh * 2.0, KEEP_H + 2.0, kh * 2.0), Vector3(kx, Y + KEEP_H * 0.5, kz))
	var wx := kx - kh
	Props.vc_box(st, Vector3(0.4, 4.6, 3.6), _at(wx - 0.15, Y + 2.3, kz), STONE_LIGHT)
	Props.vc_box(st, Vector3(0.3, 4.0, 2.8), _at(wx - 0.3, Y + 2.0, kz), WOOD_DARK)
	for yb: float in [0.9, 2.2, 3.4]:
		Props.vc_box(st, Vector3(0.36, 0.14, 2.8), _at(wx - 0.32, Y + yb, kz), IRON)
	_wreath(st, Vector3(wx - 0.5, Y + 2.9, kz), Vector3(-1.0, 0.0, 0.0), 0.62)
	_garland(st, Vector3(wx - 0.4, Y + 4.7, kz - 1.9), Vector3(wx - 0.4, Y + 4.7, kz + 1.9), 0.5)
	_banner(st, Vector3(wx - 0.05, Y + 21.5, kz), Vector3(-1.0, 0.0, 0.0), 3.2, 8.5)
	for sgn: float in [-1.0, 1.0]:
		_torch(st, Vector3(wx, Y + 3.2, kz + sgn * 2.3), Vector3(-1.0, 0.0, 0.0), flames)
		_banner(st, Vector3(kx + sgn * 3.6, Y + 21.5, kz + kh + 0.05), Vector3(0.0, 0.0, 1.0), 2.4, 7.0)
		_banner(st, Vector3(kx + sgn * 3.6, Y + 21.5, kz - kh - 0.05), Vector3(0.0, 0.0, -1.0), 2.4, 7.0)
	for lvl: float in [6.5, 13.5, 18.0, 22.5, 26.5]:
		for sgn: float in [-1.0, 1.0]:
			for off: float in [-5.2, -2.6, 2.6, 5.2]:
				if lvl > 15.0 and lvl < 25.0 and absf(off) < 3.0:
					continue   # the banners hang here
				glow_x.append(_at(kx + sgn * (kh + 0.02), Y + lvl, kz + off))
				glow_z.append(_at(kx + off, Y + lvl, kz + sgn * (kh + 0.02)))
				_frame(st, Vector3(kx + sgn * kh, Y + lvl, kz + off), Vector3(sgn, 0.0, 0.0), 1.0, 1.9)
				_frame(st, Vector3(kx + off, Y + lvl, kz + sgn * kh), Vector3(0.0, 0.0, sgn), 1.0, 1.9)
	# --- round towers: four corners, the tall keep turret and three small keep turrets
	var bodies: Array = []
	var crowns: Array = []
	var feet: Array = []
	var bands: Array = []
	var roofs: Array = []
	var caps: Array = []
	var corners: Array[Vector2] = [Vector2(WX0, WZ0), Vector2(WX1, WZ0), Vector2(WX1, WZ1), Vector2(WX0, WZ1)]
	for ci in corners.size():
		var c: Vector2 = corners[ci]
		bodies.append(_at(c.x, Y + 9.0, c.y))
		crowns.append(_at(c.x, Y + 24.6, c.y))
		feet.append(_at(c.x, Y - 2.5, c.y))
		bands.append(_at(c.x, Y + 12.5, c.y))
		roofs.append(_at(c.x, Y + 31.1, c.y))
		caps.append(_at(c.x, Y + 34.8, c.y))
		_solid_round(TOWER_R, 30.0, Vector3(c.x, Y + 9.0, c.y))
		Props.vc_box(st, Vector3(0.14, 3.6, 0.14), _at(c.x, Y + 38.2, c.y), WOOD_DARK)
		Props.vc_box(st, Vector3(2.0, 1.1, 0.06), _at(c.x + 1.05, Y + 39.3, c.y), BANNER if ci % 2 == 0 else BANNER2)
		Props.vc_box(st, Vector3(2.0, 0.26, 0.08), _at(c.x + 1.05, Y + 39.3, c.y), BANNER2 if ci % 2 == 0 else BANNER)
		var d := (c - Vector2(cx, cz)).normalized()
		for k in 6:
			var a := atan2(d.y, d.x) + (float(k) - 2.5) * 0.62
			var dir := Vector2(cos(a), sin(a))
			var p := c + dir * (TOWER_R - 0.02)
			var lvl := 7.0 + float(k % 3) * 5.5
			if k == 1 or k == 4:
				glow_x.append(Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(p.x, Y + 17.5, p.y)))
			Props.vc_box(st, Vector3(0.1, 1.8, 0.26), Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(p.x, Y + lvl, p.y)), SLIT)
	var stone := Toon.mat(STONE, 0.0)
	var roof := Toon.mat(ROOF, 0.6)
	var snowm := Toon.mat(SNOW, 1.0)
	_mm(_cyl(TOWER_R, TOWER_R, 30.0, 16), bodies, stone)
	_mm(_cyl(TOWER_R + 0.85, TOWER_R - 0.1, 2.0, 16), crowns, Toon.mat(STONE_LIGHT, 0.0))
	if MapPlan.rehoused("castle"):   # --- rh2 seat --- the corner towers overhang the plateau: their feet go down to the rock
		for fi in feet.size():
			feet[fi] = (feet[fi] as Transform3D).translated(Vector3(0.0, -6.0, 0.0))
		_mm(_cyl(TOWER_R + 0.3, TOWER_R + 1.4, 19.0, 16), feet, Toon.mat(STONE_DARK, 0.0))
	else:
		_mm(_cyl(TOWER_R + 0.3, TOWER_R + 1.4, 7.0, 16), feet, Toon.mat(STONE_DARK, 0.0))
	var rings: Array = []
	for b: Transform3D in bands:
		for k in 8:
			rings.append(Transform3D(Basis(), b.origin + Vector3(0.0, -10.4 + float(k) * 2.6, 0.0)))
	_mm(_cyl(TOWER_R + 0.06, TOWER_R + 0.06, 1.25, 16), rings, Toon.mat(STONE.lightened(0.06), 0.0))
	_mm(_cyl(TOWER_R + 0.12, TOWER_R + 0.12, 0.4, 16), bands, Toon.mat(STONE_LIGHT, 0.0))
	var corb: Array = []
	for c: Transform3D in crowns:
		corb.append(Transform3D(Basis(), c.origin - Vector3(0.0, 1.45, 0.0)))
	_mm(_cyl(TOWER_R + 0.55, TOWER_R + 0.02, 0.9, 16), corb, Toon.mat(STONE_DARK, 0.0))
	_mm(_cyl(0.0, TOWER_R + 1.3, 11.0, 16), roofs, roof)
	_mm(_cyl(0.0, 2.35, 3.6, 16), caps, snowm, false)
	var tp := Vector3(kx + kh, Y, kz - kh)
	_mm(_cyl(3.0, 3.0, 44.0, 14), [_at(tp.x, Y + 21.0, tp.z)], stone)
	_mm(_cyl(0.0, 4.0, 8.0, 14), [_at(tp.x, Y + 47.0, tp.z)], roof)
	_mm(_cyl(0.0, 1.5, 2.6, 14), [_at(tp.x, Y + 49.7, tp.z)], snowm, false)
	_solid_round(3.0, 44.0, Vector3(tp.x, Y + 21.0, tp.z))
	Props.vc_box(st, Vector3(0.14, 3.0, 0.14), _at(tp.x, Y + 52.4, tp.z), WOOD_DARK)
	Props.vc_box(st, Vector3(2.6, 1.4, 0.06), _at(tp.x + 1.35, Y + 53.2, tp.z), BANNER)
	Props.vc_box(st, Vector3(2.6, 0.32, 0.08), _at(tp.x + 1.35, Y + 53.2, tp.z), BANNER2)
	for lvl: float in [33.0, 38.5]:
		glow_x.append(_at(tp.x + 2.98, Y + lvl, tp.z))
		glow_z.append(_at(tp.x, Y + lvl, tp.z - 2.98))
	var small: Array = []
	var small_roofs: Array = []
	for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var sp := Vector3(kx + q.x * kh, 0.0, kz + q.y * kh)
		small.append(_at(sp.x, Y + KEEP_H + 0.5, sp.z))
		small_roofs.append(_at(sp.x, Y + KEEP_H + 6.7, sp.z))
	_mm(_cyl(1.8, 1.5, 9.0, 12), small, stone)
	_mm(_cyl(0.0, 2.3, 4.4, 12), small_roofs, roof)
	# --- chapel in the south-east corner of the courtyard: gable to the west with a round window
	var chx0 := 364.0
	var chx1 := 380.0
	var chz := -339.0
	var chw := 9.0
	var chh := 8.0
	Props.vc_box(st, Vector3(chx1 - chx0, chh, chw), _at((chx0 + chx1) * 0.5, Y + chh * 0.5, chz), STONE_LIGHT)
	Props.vc_box(st, Vector3(chx1 - chx0 + 0.5, 1.0, chw + 0.5), _at((chx0 + chx1) * 0.5, Y + 0.5, chz), STONE_DARK)
	var pitch := 4.6
	for sgn: float in [-1.0, 1.0]:
		var slope := Vector2(chw * 0.5 + 0.7, pitch)
		var ang := atan2(pitch, chw * 0.5) * sgn
		var rc := Vector3((chx0 + chx1) * 0.5, Y + chh + pitch * 0.5 - 0.1, chz + sgn * (chw * 0.25 + 0.15))
		Props.vc_box(sr, Vector3(chx1 - chx0 + 1.2, 0.35, slope.length()), Transform3D(Basis(Vector3.RIGHT, ang), rc), ROOF)
	for gx2: float in [chx0, chx1]:
		var o := -0.01 if gx2 == chx0 else 0.01
		_tri(st, Vector3(gx2 + o, Y + chh, chz - chw * 0.5), Vector3(gx2 + o, Y + chh, chz + chw * 0.5), Vector3(gx2 + o, Y + chh + pitch, chz), STONE_LIGHT, Vector3((chx0 + chx1) * 0.5, Y + chh, chz))
	Props.vc_box(st, Vector3(0.4, 1.4, 0.4), _at(chx0 - 0.1, Y + chh + pitch + 0.6, chz), STONE_LIGHT)
	Props.vc_box(st, Vector3(0.4, 0.35, 1.3), _at(chx0 - 0.1, Y + chh + pitch + 0.75, chz), STONE_LIGHT)
	Props.vc_box(st, Vector3(0.3, 3.6, 2.2), _at(chx0 - 0.1, Y + 1.8, chz), WOOD_DARK)
	Props.vc_box(st, Vector3(0.4, 0.5, 2.8), _at(chx0 - 0.15, Y + 3.8, chz), STONE)
	_wreath(st, Vector3(chx0 - 0.35, Y + 2.6, chz), Vector3(-1.0, 0.0, 0.0), 0.5)
	for k in 4:
		var wxp := chx0 + 3.0 + float(k) * 3.4
		glow_z.append(Transform3D(Basis().scaled(Vector3(1.0, 1.5, 1.0)), Vector3(wxp, Y + 4.6, chz - chw * 0.5 - 0.02)))
		glow_z.append(Transform3D(Basis().scaled(Vector3(1.0, 1.5, 1.0)), Vector3(wxp, Y + 4.6, chz + chw * 0.5 + 0.02)))
		Props.vc_box(st, Vector3(1.0, chh - 1.0, 0.8), _at(wxp + 1.7, Y + (chh - 1.0) * 0.5, chz - chw * 0.5 - 0.3), STONE)
	_solid(Vector3(chx1 - chx0, chh + 2.0, chw), Vector3((chx0 + chx1) * 0.5, Y + chh * 0.5 + 1.0, chz))
	_commit(st, self, 0.0)
	_commit(sr, self, 1.0)
	# the round rose window and all the warm windows glow
	var lit := Toon.mat(GLOW, 0.0, 2.4)
	var rose := MeshInstance3D.new()
	rose.mesh = _cyl(1.25, 1.25, 0.12, 16)
	rose.rotation = Vector3(0.0, 0.0, PI * 0.5)
	rose.position = Vector3(chx0 - 0.05, Y + chh + 1.2, chz)
	rose.material_override = lit
	rose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rose)
	var rim_m := MeshInstance3D.new()
	rim_m.mesh = _cyl(1.6, 1.6, 0.1, 16)
	rim_m.rotation = Vector3(0.0, 0.0, PI * 0.5)
	rim_m.position = Vector3(chx0 + 0.0, Y + chh + 1.2, chz)
	rim_m.material_override = Toon.mat(STONE_DARK, 0.0)
	add_child(rim_m)
	_mm(_box(Vector3(0.14, 1.9, 1.0)), glow_x, lit, false)
	_mm(_box(Vector3(1.0, 1.9, 0.14)), glow_z, lit, false)
	_mm(_cyl(0.0, 0.32, 0.8, 6), flames, Toon.mat(FIRE, 0.0, 3.2), false)


## Courtyard life (well, stables, market stalls, carts, barrels, woodpile), forecourt, parking, signs, lights.
## --- rh2 seat --- on the new map: is the plan's ground level under the forecourt (a summit plateau big enough)?
static func _forecourt_fits() -> bool:
	var floor_y := MapPlan.from_today("castle", Vector3(WX0, Y, GATE_Z)).y
	for q: Vector2 in [Vector2(308.5, -371.0), Vector2(308.5, -343.0), Vector2(316.0, -381.0), Vector2(316.0, -333.0), Vector2(312.0, -357.0)]:
		var w := MapPlan.from_today("castle", Vector3(q.x, Y, q.y))
		if absf(MapPlan.surface_height(w.x, w.z) - floor_y) > 0.3:
			return false
	return true


func _build_yard() -> void:
	var st := Props.vc_begin()
	var flames: Array = []
	var wheels: Array = []
	# forecourt, parking bays, courtyard cobbles
	# --- rh2 seat --- on the new map the castle fills its summit plateau: the forecourt, its parking marks and the
	# ditch fence would hang over the plateau's edge; Castle Road's top and the drawbridge lead to the gate
	var court := not MapPlan.rehoused("castle") or _forecourt_fits()
	if court:
		Props.vc_box(st, Vector3(7.0, 0.3, 28.0), _at(312.0, Y - 0.08, -357.0), COBBLE)
	Props.vc_box(st, Vector3(WX1 - WX0 - WALL_T, 0.3, WZ1 - WZ0 - WALL_T), _at((WX0 + WX1) * 0.5, Y - 0.085, (WZ0 + WZ1) * 0.5), COBBLE)
	Props.vc_box(st, Vector3(WX0 - DITCH.end.x + 0.4, 0.3, GATE_W), _at((WX0 + DITCH.end.x) * 0.5, Y - 0.082, GATE_Z), COBBLE)
	for i in (4 if court else 0):
		Props.vc_box(st, Vector3(5.0, 0.04, 0.16), _at(312.9, Y + 0.07, -365.4 - float(i) * 3.4), SNOW)
	# fence along the forecourt side of the ditch (one collider each side of the bridge)
	var fx := DITCH.position.x - 0.4
	for seg: Vector2 in ([Vector2(DITCH.position.y + 1.0, GATE_Z - GATE_W * 0.5 - 0.6), Vector2(GATE_Z + GATE_W * 0.5 + 0.6, DITCH.end.y - 1.0)] if court else []):
		var wl := seg.y - seg.x
		Props.vc_box(st, Vector3(0.6, 0.85, wl), _at(fx, Y + 0.42, (seg.x + seg.y) * 0.5), STONE)
		Props.vc_box(st, Vector3(0.75, 0.16, wl + 0.1), _at(fx, Y + 0.9, (seg.x + seg.y) * 0.5), STONE_LIGHT)
		Props.vc_box(st, Vector3(0.79, 0.08, wl + 0.12), _at(fx, Y + 1.02, (seg.x + seg.y) * 0.5), SNOW)
		var zz := seg.x
		while zz <= seg.y + 0.01:
			Props.vc_box(st, Vector3(0.66, 0.9, 0.08), _at(fx, Y + 0.42, zz), STONE_DARK)
			zz += 1.6
		for bz: float in [seg.x, seg.y]:   # bollards at the ends
			Props.vc_box(st, Vector3(0.8, 1.3, 0.8), _at(fx, Y + 0.65, bz), STONE_DARK)
			Props.vc_box(st, Vector3(0.9, 0.2, 0.9), _at(fx, Y + 1.38, bz), STONE_LIGHT)
		_solid(Vector3(0.7, 1.1, wl), Vector3(fx, Y + 0.55, (seg.x + seg.y) * 0.5))
	# braziers at the bridge and in front of the keep
	_brazier(st, Vector3(DITCH.position.x - 1.3, Y, GATE_Z - 3.6), flames)
	_brazier(st, Vector3(DITCH.position.x - 1.3, Y, GATE_Z + 3.6), flames)
	_brazier(st, Vector3(KEEP_C.x - KEEP_HALF - 2.5, Y, KEEP_C.y - 5.5), flames)
	_brazier(st, Vector3(KEEP_C.x - KEEP_HALF - 2.5, Y, KEEP_C.y + 5.5), flames)
	# stables against the north wall: lean-to roof on posts, stall boards, hay
	var sx0 := 353.0
	var sx1 := 376.0
	var sb := WZ0 + WALL_T * 0.5
	var sf := sb + 6.0
	var post := sx0
	while post <= sx1 + 0.01:
		Props.vc_box(st, Vector3(0.35, 3.4, 0.35), _at(post, Y + 1.7, sf), WOOD_DARK)
		if post < sx1 - 0.01:
			Props.vc_box(st, Vector3(0.12, 1.6, 5.2), _at(post, Y + 0.8, (sb + sf) * 0.5 - 0.3), WOOD)
		post += 4.6
	Props.vc_box(st, Vector3(sx1 - sx0 + 0.4, 0.3, 0.3), _at((sx0 + sx1) * 0.5, Y + 3.45, sf), WOOD_DARK)
	var rang := atan2(1.4, 6.6)
	Props.vc_box(st, Vector3(sx1 - sx0 + 1.2, 0.25, 7.0), Transform3D(Basis(Vector3.RIGHT, rang), Vector3((sx0 + sx1) * 0.5, Y + 4.25, (sb + sf) * 0.5 + 0.3)), ROOF)
	Props.vc_box(st, Vector3(sx1 - sx0, 0.5, 0.8), _at((sx0 + sx1) * 0.5, Y + 0.25, sb + 0.6), WOOD)
	for k in 5:
		var hx := sx0 + 2.3 + float(k) * 4.6
		Props.vc_box(st, Vector3(1.6, 0.8, 1.0), _at(hx, Y + 0.4, sb + 2.0), HAY)
		if k % 2 == 0:
			Props.vc_box(st, Vector3(1.5, 0.75, 0.95), _at(hx + 0.2, Y + 1.15, sb + 2.0), HAY.darkened(0.06))
	_garland(st, Vector3(sx0, Y + 3.3, sf + 0.2), Vector3(sx1, Y + 3.3, sf + 0.2), 0.6)
	Props.collider_box(Vector3(sx1 - sx0, 4.0, 1.4), _at((sx0 + sx1) * 0.5, Y + 2.0, sb + 1.8), self)
	# market stalls along the south wall: counters, striped awnings in the castle colours, goods
	for k in 2:
		var mx := 353.5 + float(k) * 5.2
		var mz := WZ1 - WALL_T * 0.5 - 2.6
		Props.vc_box(st, Vector3(4.2, 1.0, 1.2), _at(mx, Y + 0.5, mz - 0.8), WOOD)
		Props.vc_box(st, Vector3(4.4, 0.12, 1.4), _at(mx, Y + 1.06, mz - 0.8), WOOD_DARK)
		for e: Vector2 in [Vector2(-2.0, -1.4), Vector2(2.0, -1.4), Vector2(-2.0, 1.2), Vector2(2.0, 1.2)]:
			Props.vc_box(st, Vector3(0.16, 2.8 if e.y < 0.0 else 3.2, 0.16), _at(mx + e.x, Y + (1.4 if e.y < 0.0 else 1.6), mz + e.y), WOOD_DARK)
		for s in 6:
			var awx := mx - 2.1 + 0.35 + float(s) * 0.7
			Props.vc_box(st, Vector3(0.7, 0.1, 3.2), Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(awx, Y + 3.05, mz - 0.1)), BANNER if s % 2 == 0 else (CREAM if k == 0 else BANNER2))
		for g in 4:
			var gc: Color = [Color("#c94a32"), Color("#e6c24a"), Color("#7a9a3a"), Color("#a8673a")][(g + k) % 4]
			Props.vc_box(st, Vector3(0.6, 0.3, 0.5), _at(mx - 1.5 + float(g), Y + 1.27, mz - 0.8), gc)
		_solid(Vector3(4.2, 1.2, 1.2), Vector3(mx, Y + 0.6, mz - 0.8))
	# trodden flagstone paths: gate to keep door, and round to the chapel door
	var flag_cols: Array[Color] = [Color("#7d7266"), Color("#6f655a"), Color("#887c6e"), Color("#74695d")]
	var fk := 0
	for rc: Rect2 in [Rect2(WX0 + 1.5, GATE_Z - 2.2, KEEP_C.x - KEEP_HALF - WX0 - 1.5, 4.4), Rect2(350.0, -354.8, 4.4, 13.6), Rect2(350.0, -341.2, 14.0, 4.4)]:
		var fz := rc.position.y + 0.55
		while fz < rc.end.y:
			var fxx := rc.position.x + 0.55 + (0.5 if int((fz - rc.position.y) / 1.1) % 2 == 1 else 0.0)
			while fxx < rc.end.x - 0.3:
				Props.vc_box(st, Vector3(1.02, 0.08, 1.02), _at(fxx, Y + 0.07, fz), flag_cols[(fk * 7 + int(fxx * 3.0)) % 4])
				fxx += 1.1
				fk += 1
			fz += 1.1
	# training dummy and a weapon rack by the west wall
	for dz: float in [-344.0, -339.0]:
		Props.vc_box(st, Vector3(0.2, 2.1, 0.2), _at(337.5, Y + 1.05, dz), WOOD_DARK)
		Props.vc_box(st, Vector3(0.18, 0.16, 1.5), _at(337.5, Y + 1.5, dz), WOOD_DARK)
		Props.vc_box(st, Vector3(0.6, 0.9, 0.7), _at(337.5, Y + 1.2, dz), HAY)
		Props.vc_box(st, Vector3(0.45, 0.45, 0.45), _at(337.5, Y + 1.9, dz), CREAM.darkened(0.15))
		Props.vc_box(st, Vector3(0.5, 0.06, 0.5), _at(337.5, Y + 2.15, dz), BANNER)
		_solid(Vector3(0.6, 2.0, 0.6), Vector3(337.5, Y + 1.0, dz))
	# carts, woodpile
	_cart(st, Vector3(343.0, Y, -376.5), 1.45, true, wheels)
	_cart(st, Vector3(343.0, Y, -337.5), -1.5, false, wheels)
	for lx in 3:
		for ly in 3 - lx:
			Props.vc_box(st, Vector3(0.45, 0.45, 3.0), _at(380.6 - float(lx) * 0.5 - float(ly) * 0.25, Y + 0.25 + float(ly) * 0.42, -373.0), WOOD.lightened(0.05 * float(ly)))
	_solid(Vector3(1.6, 1.4, 3.0), Vector3(380.1, Y + 0.7, -373.0))
	_commit(st, self, 0.15)
	_mm(_cyl(0.6, 0.6, 0.16, 10), wheels, Toon.mat(WOOD_DARK, 0.2))
	_mm(_cyl(0.0, 0.32, 0.8, 6), flames, Toon.mat(FIRE, 0.0, 3.2), false)
	# barrels, crates and sacks round the market and the stables (one batch per kind)
	var barrels: Array = []
	for p: Vector2 in [Vector2(363.0, -333.6), Vector2(363.0, -335.0), Vector2(351.0, -333.4), Vector2(352.1, -376.2), Vector2(350.9, -376.0), Vector2(336.5, -366.5)]:
		barrels.append(Transform3D(Basis(Vector3.UP, p.x), Vector3(p.x, Y, p.y)))
	_scatter_h(KH + "barrel.glb", barrels, 1.2)
	var crates: Array = []
	for p: Vector2 in [Vector2(349.6, -334.0), Vector2(364.2, -337.5), Vector2(338.0, -372.6), Vector2(338.7, -373.9)]:
		crates.append(Transform3D(Basis(Vector3.UP, p.y), Vector3(p.x, Y, p.y)))
	_scatter_h(KH + "crate_A_big.glb", crates, 1.1)
	var sacks: Array = []
	for p: Vector2 in [Vector2(355.0, -333.9), Vector2(355.8, -333.7), Vector2(360.2, -333.9)]:
		sacks.append(Transform3D(Basis(Vector3.UP, p.x * 3.0), Vector3(p.x, Y, p.y)))
	_scatter_h(KH + "sack.glb", sacks, 0.8)
	_solid(Vector3(1.4, 1.3, 3.0), Vector3(363.0, Y + 0.65, -334.5))
	# the big tree, the well, string lights
	var top := Vector3(TREE_POS.x, Y + 8.6, TREE_POS.y)
	if _place(K + "holiday-kit/tree-decorated-snow.glb", Vector3(TREE_POS.x, Y, TREE_POS.y), 0.4, 8.8):
		_solid_round(1.3, 6.0, Vector3(TREE_POS.x, Y + 3.0, TREE_POS.y))
		MapBuilder.string_lights(self, [
			[top, Vector3(WX0 + 2.0, Y + WALL_H + 0.3, WZ0 + 2.0)], [top, Vector3(WX0 + 2.0, Y + WALL_H + 0.3, WZ1 - 2.0)],
			[top, Vector3(KEEP_C.x - KEEP_HALF, Y + 10.6, KEEP_C.y - 5.0)], [top, Vector3(KEEP_C.x - KEEP_HALF, Y + 10.6, KEEP_C.y + 5.0)],
		], 1.6)
	if _place(KH + "building_well_red.glb", Vector3(342.0, Y, -369.0), 0.6, 3.2):
		_solid(Vector3(2.2, 3.0, 2.2), Vector3(342.0, Y + 1.5, -369.0))
	# a few people in the courtyard
	Townsfolk.spawn_crowd(self, Rect2(349.0, -372.0, 8.0, 7.0), 3, 24757)
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(self, Vector3(311.0, 0.0, -339.5), "SNOWCROWN CASTLE", -0.3, 1.3)
	MapBuilder._sign(self, Vector3(309.6, 0.0, -363.4), "PARKING", 0.0)
	if not MapPlan.rehoused("castle"):   # --- rh2 seat --- the old approach road's junction
		MapBuilder._sign(self, Vector3(257.0, 0.0, -261.0), "SNOWCROWN CASTLE", -0.52)
	MapBuilder._night_light(self, Vector3(DITCH.position.x - 1.0, Y + 4.0, GATE_Z), FIRE, 2.4, 16.0)
	MapBuilder._night_light(self, Vector3(TREE_POS.x + 2.0, Y + 6.0, TREE_POS.y), GLOW, 2.4, 22.0)
	MapBuilder._night_light(self, Vector3(312.0, Y + 5.0, -370.0), GLOW, 1.8, 18.0)
	MapBuilder._night_light(self, Vector3(KEEP_C.x - KEEP_HALF - 4.0, Y + 12.0, KEEP_C.y), FIRE, 2.4, 30.0)
	MapBuilder._night_light(self, Vector3(358.0, Y + 4.0, -336.0), GLOW, 1.6, 14.0)


## One MultiMesh batch of a model, each one scaled so it is `height` tall and stands on its transform origin.
func _scatter_h(path: String, xfs: Array, height: float) -> void:
	if not ResourceLoader.exists(path) or xfs.is_empty():
		return
	var m := Props.load_model(path)
	if m == null:
		return
	var bb := Props.bounds(m)
	m.free()
	var s := height / maxf(bb.size.y, 0.01)
	var out: Array = []
	for xf: Transform3D in xfs:
		out.append(Transform3D(xf.basis.scaled(Vector3.ONE * s), xf.origin - Vector3(0.0, bb.position.y * s, 0.0)))
	MapDressing.scatter(self, path, out, 0.4)


## Stone wall on the outer edge of the road up, with a lantern post every 24 m.
func _build_parapet() -> void:
	var st := Props.vc_begin()
	var body := StaticBody3D.new()
	body.name = "CastleRoadWall"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var glows: Array = []
	var a := A_S + 0.35
	var k := 0
	while a < A_E - 0.02 and k < 400:
		var step := 3.0 / spiral_r(a)
		var p0 := spiral_point(a)
		var p1 := spiral_point(a + step)
		var mid := (p0 + p1) * 0.5
		var q := mid + (mid - C).normalized() * (ROAD_W * 0.5 + 0.7)
		var t := (p1 - p0).normalized()
		var h := road_near(mid).y
		if h > 1.0:
			var xf := Transform3D(Basis(Vector3.UP, atan2(-t.y, t.x)), Vector3(q.x, h + 0.2, q.y))
			Props.vc_box(st, Vector3(3.15, 1.5, 0.55), xf, STONE)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(3.15, 2.1, 0.55)
			cs.shape = bs
			cs.transform = xf
			body.add_child(cs)
			if k % 8 == 0:
				Props.vc_box(st, Vector3(0.7, 2.6, 0.7), Transform3D(xf.basis, xf.origin + Vector3(0.0, 0.6, 0.0)), STONE_DARK)
				glows.append(Transform3D(Basis(), xf.origin + Vector3(0.0, 2.15, 0.0)))
				if k % 24 == 0:
					MapBuilder._night_light(self, xf.origin + Vector3(0.0, 2.7, 0.0), GLOW, 1.6, 16.0)
		a += step
		k += 1
	# the wall carries on round the west, north and east edge of the summit, so nobody drives off the top
	var e := spiral_point(A_E)
	var rim: Array[Vector2] = [e + (e - C).normalized() * (ROAD_W * 0.5 + 0.7)]
	for deg in range(195, 401, 5):
		var ra := deg_to_rad(float(deg))
		rim.append(C + Vector2(cos(ra), sin(ra)) * (RP - 0.4))
	for j in rim.size() - 1:
		var m2 := (rim[j] + rim[j + 1]) * 0.5
		var t2 := rim[j + 1] - rim[j]
		var xf2 := Transform3D(Basis(Vector3.UP, atan2(-t2.y, t2.x)), Vector3(m2.x, MapBuilder.height(m2.x, m2.y) + 0.2, m2.y))
		Props.vc_box(st, Vector3(t2.length() + 0.15, 1.5, 0.55), xf2, STONE)
		var cs2 := CollisionShape3D.new()
		var bs2 := BoxShape3D.new()
		bs2.size = Vector3(t2.length() + 0.15, 2.1, 0.55)
		cs2.shape = bs2
		cs2.transform = xf2
		body.add_child(cs2)
	_commit(st, self, 1.0)
	if not glows.is_empty():
		_mm(_box(Vector3(0.5, 0.5, 0.5)), glows, Toon.mat(GLOW, 0.0, 2.5), false)


## Pines on the slopes, kept off the road.
func _build_trees() -> void:
	var m := Props.load_model(MapDressing.PP)
	if m == null:
		return
	var hgt := maxf(Props.bounds(m).size.y, 0.01)
	m.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 24753
	var body := StaticBody3D.new()
	body.name = "CastleTrees"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var app := approach()
	var xfs: Array = []
	for i in 900:
		var ang := rng.randf() * TAU
		var r := lerpf(RP + 5.0, R_FOOT + 6.0, sqrt(rng.randf()))   # denser on the lower slopes
		var tall := rng.randf_range(6.0, 11.0)
		var yaw := rng.randf() * TAU
		var p := C + Vector2(cos(ang), sin(ang)) * r
		if xfs.size() >= 240 or road_near(p).x < 10.5 or maxf(absf(p.x), absf(p.y)) > MapBuilder.HALF - 9.0:
			continue
		var near := false
		for j in app.size() - 1:
			if MapBuilder._seg_dist(p, app[j], app[j + 1]) < 9.0:
				near = true
		if near:
			continue
		var y := MapBuilder.height(p.x, p.y)
		xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (tall / hgt)), Vector3(p.x, y - 0.3, p.y)))
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.45
		sh.height = 5.0
		cs.shape = sh
		cs.position = Vector3(p.x, y + 2.2, p.y)
		body.add_child(cs)
	MapDressing.scatter(self, MapDressing.PP, xfs)
	# grey rock outcrops on the steep faces between the road loops
	var rocks: Array = [[], []]
	var rr := RandomNumberGenerator.new()
	rr.seed = 24758
	for i in 700:
		if rocks[0].size() + rocks[1].size() >= 110:
			break
		var ang := rr.randf() * TAU
		var r := rr.randf_range(RP + 1.0, R_FOOT - 4.0)
		var sz := rr.randf_range(1.6, 4.6)
		var yaw := rr.randf() * TAU
		var tall := rr.randf_range(0.6, 1.1)
		var p := C + Vector2(cos(ang), sin(ang)) * r
		if road_near(p).x < BLEND + 0.5 or maxf(absf(p.x), absf(p.y)) > MapBuilder.HALF - 6.0:
			continue
		var gx := MapBuilder.height(p.x + 1.0, p.y) - MapBuilder.height(p.x - 1.0, p.y)
		var gz := MapBuilder.height(p.x, p.y + 1.0) - MapBuilder.height(p.x, p.y - 1.0)
		if Vector2(gx, gz).length() * 0.5 < 0.5:
			continue
		var y := MapBuilder.height(p.x, p.y)
		rocks[i % 2].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sz, sz * tall, sz)), Vector3(p.x, y - sz * 0.3, p.y)))
	_scatter_h(KH + "rock_single_A.glb", rocks[0], 1.0)
	_scatter_h(KH + "rock_single_C.glb", rocks[1], 1.0)


# ------------------------------------------------------------------ mission: light the beacon
func _flame(pos: Vector3, radius: float, h: float) -> void:
	var f := Node3D.new()
	f.position = pos
	var outer := MeshInstance3D.new()
	outer.mesh = _cyl(0.0, radius, h, 6)
	outer.position.y = h * 0.5
	outer.material_override = Toon.mat(FIRE, 0.0, 3.0)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(outer)
	var core := MeshInstance3D.new()
	core.mesh = _cyl(0.0, radius * 0.55, h * 0.6, 6)
	core.position.y = h * 0.32
	core.rotation.y = 0.5
	core.material_override = Toon.mat(GLOW, 0.0, 3.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(core)
	var ol := OmniLight3D.new()
	ol.position.y = h * 0.6
	ol.light_color = FIRE
	ol.light_energy = 1.2 + radius * 2.0
	ol.omni_range = 8.0 + radius * 26.0
	ol.shadow_enabled = false
	f.add_child(ol)
	f.visible = false
	add_child(f)
	_flames.append(f)


func _build_beacon() -> void:
	var b := BEACON_POS
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(1.5, 0.5, 1.5), _at(b.x, Y + 0.25, b.z), STONE_DARK)
	Props.vc_box(st, Vector3(0.3, 1.35, 0.3), _at(b.x, Y + 0.675, b.z), IRON)   # --- rh2 seat --- the post stands in its stone base down to the ground
	Props.vc_box(st, Vector3(1.1, 0.3, 1.1), _at(b.x, Y + 1.45, b.z), IRON)
	_commit(st, self, 0.0)
	_solid(Vector3(1.5, 1.7, 1.5), Vector3(b.x, Y + 0.85, b.z))
	_flame(Vector3(b.x, Y + 1.6, b.z), 0.45, 1.2)
	_flame(Vector3(KEEP_C.x, Y + KEEP_H + KEEP_ROOF + 0.05, KEEP_C.y), 1.3, 3.6)


func _ready() -> void:
	Interactable.make(self, BEACON_POS + Vector3(-0.9, 0.3, 0.0), 3.2, _beacon_prompt, _beacon_use, "CastleBeacon")


func _state() -> Dictionary:
	var m: Variant = Game.missions.get("poi")
	if m is Dictionary:
		return (m as Dictionary).duplicate(true)
	return {}


static func _now() -> float:
	return float(Game.day) * 1440.0 + float(Game.minutes)


func _process(dt: float) -> void:
	if _burning:
		var k := 1.0 + 0.07 * sin(float(Time.get_ticks_msec()) * 0.011)
		for f in _flames:
			f.scale = Vector3(1.0, k, 1.0)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.5
	var on := PoiRules.beacon_burning(_state(), _now())
	if on != _burning:
		_burning = on
		print("[poi] castle beacon burning=%s" % str(on))
		for f in _flames:
			f.visible = on


func _beacon_prompt(_p: Node) -> String:
	var s := _state()
	if PoiRules.beacon_burning(s, _now()):
		return "The castle beacon is burning"
	if int(PoiRules.castle(s).day) == int(Game.day):
		return "E: Light the castle beacon"
	return "E: Light the castle beacon (+%s for the crew)" % Defs.money(PoiRules.BEACON_REWARD)


func _beacon_use(_p: Node) -> void:
	if PoiRules.beacon_burning(_state(), _now()):
		Events.big_message.emit("Snowcrown Castle", "The beacon is burning - the whole valley can see it.")
		return
	Game.request("poi", ["beacon"])
