extends RefCounted
## Map package D (helper of plan_lots.gd): one cell of lots and everything collected for it.
## The lots of a district are grouped into cells of about 96 m. A cell becomes a handful of drawn things:
## walls and roofs (one mesh, drawn far, casts shadows), small snowy parts and small dry parts (fences, steps,
## wreaths: one mesh each, drawn near), ground strips (driveways, paths), window glass, ONE MultiMesh of bulbs
## (each bulb's colour rides in its instance colour) and one MultiMesh per yard model.
## No class_name (parts of the new map are loaded by path): const Cell := preload("res://scripts/mapplan/plan_lot_cell.gd")

const FAR := 430.0          # walls and roofs are drawn this far (plus the cell's own reach)
const NEAR := 135.0         # fences, paths, decoration, bulbs
const BODY := 0             # layers
const SNOWY := 1
const DRY := 2
const GROUND := 3
const FRONT := 4            # parts and sign lettering from the art seat's kit (scripts/fronts/): drawn near
const HOL := "res://assets/models/kenney/holiday-kit/"
const PROPS := "res://assets/models/props/"
const Site := preload("res://scripts/mapplan/plan_lot_site.gd")

static var _bulb_mesh: ArrayMesh = null
static var models_usec := 0      # build profile: time spent placing the yard models (MultiMeshes)
static var _bulb_mat: Material = null

var key := ""
var district := ""
var lots: Array = []
var node: Node3D
var st: Array = [null, null, null, null, null]
var tris: Array = [0, 0, 0, 0, 0]
var glass: SurfaceTool = null
var bulbs: Array = []
var bulb_cols := PackedColorArray()
var models: Dictionary = {}
var bigs: Dictionary = {}
var labels: Array = []
var split := false             # audit copies: every ground strip is its own mesh (judged on its own)
var ground_parts: Array = []
var lo := Vector2(INF, INF)
var hi := Vector2(-INF, -INF)


func surf(layer: int) -> SurfaceTool:
	if st[layer] == null:
		st[layer] = Props.vc_begin()
	return st[layer] as SurfaceTool


func glass_tool() -> SurfaceTool:
	if glass == null:
		glass = Props.vc_begin()
	return glass


func box(layer: int, size: Vector3, xf: Transform3D, col: Color) -> void:
	Props.vc_box(surf(layer), size, xf, col)
	tris[layer] += 12


func beam(layer: int, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	Props.vc_beam(surf(layer), a, b, thick, col)
	tris[layer] += 12


## A flat panel from a to b (the middles of its two ends), `height` tall, that leans with the slope.
func slab(layer: int, a: Vector3, b: Vector3, height: float, thick: float, col: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var z := d / l
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	Props.vc_box(surf(layer), Vector3(thick, height, l), Transform3D(Basis(x, y, z), (a + b) * 0.5), col)
	tris[layer] += 12


func tri(layer: int, a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3) -> void:
	var s := surf(layer)
	var nn := (c - a).cross(b - a).normalized()
	if nn.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		nn = -nn
	s.set_color(col)       # SurfaceTool keeps colour and normal for the next vertices
	s.set_normal(nn)
	s.add_vertex(a)
	s.add_vertex(b)
	s.add_vertex(c)
	tris[layer] += 1


func quad(layer: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, hint: Vector3) -> void:
	tri(layer, a, b, c, col, hint)
	tri(layer, a, c, d, col, hint)


## A mesh built in a building's own space joins the cell's walls.
func add_mesh(layer: int, mesh: Mesh, xf: Transform3D) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		return
	surf(layer).append_from(mesh, 0, xf)
	tris[layer] += (mesh as ArrayMesh).surface_get_array_len(0) / 3


## A strip lying on the ground along a line of world x / z points: every corner takes its own ground height,
## so it can neither float nor sink; a small skirt closes its sides.
func ribbon(pts: PackedVector2Array, width: float, col: Color, lift: float, skirt: float = 0.22, step: float = 1.1) -> void:
	if pts.size() < 2:
		return
	var keep: SurfaceTool = null
	if split:
		keep = st[GROUND]
		st[GROUND] = Props.vc_begin()
	var line := PackedVector2Array()
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var steps := maxi(1, int(ceilf(a.distance_to(b) / step)))
		for k in steps:
			line.append(a.lerp(b, float(k) / float(steps)))
	line.append(pts[pts.size() - 1])
	var pl := Vector3.ZERO
	var pr := Vector3.ZERO
	var down := Vector3(0, skirt, 0)
	for i in line.size():
		var dir := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var l2 := line[i] + nrm * width * 0.5
		var r2 := line[i] - nrm * width * 0.5
		var l3 := Vector3(l2.x, Site.ground(l2.x, l2.y) + lift, l2.y)
		var r3 := Vector3(r2.x, Site.ground(r2.x, r2.y) + lift, r2.y)
		if i > 0:
			var c := col.darkened(0.035 * float(i % 2))
			quad(GROUND, pl, pr, r3, l3, c, Vector3.UP)
			quad(GROUND, pl, l3, l3 - down, pl - down, c.darkened(0.12), Vector3(nrm.x, 0, nrm.y))
			quad(GROUND, pr, r3, r3 - down, pr - down, c.darkened(0.12), Vector3(-nrm.x, 0, -nrm.y))
		if i == 0 or i == line.size() - 1:
			var out := -dir if i == 0 else dir
			quad(GROUND, l3, r3, r3 - down, l3 - down, col.darkened(0.12), Vector3(out.x, 0, out.y))
		pl = l3
		pr = r3
	if split:
		ground_parts.append(st[GROUND])
		st[GROUND] = keep


func bulb(world_pos: Vector3, col: String, s: float = 1.0) -> void:
	bulbs.append(Transform3D(Basis().scaled(Vector3.ONE * s), world_pos))
	bulb_cols.append(Color(col).srgb_to_linear())


## A small yard model (snowman, sled, tree): one MultiMesh per model and cell, drawn near, no shadow.
func model(path: String, xf: Transform3D) -> void:
	if not models.has(path):
		models[path] = []
	(models[path] as Array).append(xf)


## A whole building from a model file: drawn as far as the walls, casts a shadow.
func big_model(path: String, xf: Transform3D) -> void:
	if not bigs.has(path):
		bigs[path] = []
	(bigs[path] as Array).append(xf)


func label(xf: Transform3D, text: String, size: int = 44, col: Color = Color("#2b2f36")) -> void:
	labels.append([xf, text, size, col])


func grow(x: float, z: float) -> void:
	lo = Vector2(minf(lo.x, x), minf(lo.y, z))
	hi = Vector2(maxf(hi.x, x), maxf(hi.y, z))


## Turns everything collected into a few drawn things under `node`. Returns {draws, tris, labels, bulbs}.
func commit() -> Dictionary:
	var reach := maxf((hi - lo).length() * 0.5, 8.0) if lo.x < INF else 30.0
	var draws := 0
	var total := 0
	var names := ["Walls", "SnowyParts", "DryParts", "Ground", "Fronts"]
	var snow := [1.0, 1.0, 0.08, 0.1, 1.0]
	var far := [FAR, NEAR, NEAR, NEAR + 70.0, NEAR]
	for layer in 5:
		if st[layer] == null:
			continue
		var mi := Props.vc_commit(st[layer] as SurfaceTool, node, float(snow[layer]), float(far[layer]) + reach, layer == BODY)
		mi.name = String(names[layer])
		draws += 1
		total += int(tris[layer]) if layer != FRONT else (mi.mesh as ArrayMesh).surface_get_array_len(0) / 3
		st[layer] = null
	for gp: SurfaceTool in ground_parts:
		var gmi := Props.vc_commit(gp, node, 0.1, NEAR + 70.0 + reach, false)
		gmi.name = "Ground"
		draws += 1
	ground_parts.clear()
	if glass != null:
		var gm := HouseKit.commit_glass(glass, node)
		gm.name = "Glass"
		gm.visibility_range_end = (FAR + reach) * Settings.view_scale()
		gm.visibility_range_end_margin = 30.0
		draws += 1
		glass = null
	if not bulbs.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = bulb_mesh()
		mm.instance_count = bulbs.size()
		for i in bulbs.size():
			mm.set_instance_transform(i, bulbs[i])
			mm.set_instance_color(i, bulb_cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Bulbs"
		mmi.multimesh = mm
		mmi.material_override = bulb_mat()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = (NEAR + 25.0 + reach) * Settings.view_scale()
		mmi.visibility_range_end_margin = 12.0
		node.add_child(mmi)
		draws += 1
		total += bulbs.size() * 8
	var t_models := Time.get_ticks_usec()
	var before := node.get_child_count()
	for path: String in models:
		MapDressing.scatter(node, path, models[path], 0.35, false, NEAR + reach)
	for path: String in bigs:
		MapDressing.scatter(node, path, bigs[path], 1.0, true, FAR + reach)
	draws += node.get_child_count() - before
	models_usec += Time.get_ticks_usec() - t_models
	for row: Array in labels:
		var lbl := Label3D.new()
		lbl.text = String(row[1])
		lbl.font_size = int(row[2])
		lbl.pixel_size = 0.0042
		lbl.outline_size = 0
		lbl.modulate = row[3]
		lbl.transform = row[0]
		lbl.visibility_range_end = 34.0
		node.add_child(lbl)
	return {"draws": draws, "tris": total, "labels": labels.size(), "bulbs": bulbs.size()}


## The bulb: eight triangles.
static func bulb_mesh() -> ArrayMesh:
	if _bulb_mesh == null:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r := 0.085
		var p := [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, r * 1.25, 0), Vector3(0, -r * 1.25, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]
		for f: Array in [[2, 4, 0], [2, 0, 5], [2, 5, 1], [2, 1, 4], [3, 0, 4], [3, 5, 0], [3, 1, 5], [3, 4, 1]]:
			var a: Vector3 = p[f[0]]
			var b: Vector3 = p[f[1]]
			var c: Vector3 = p[f[2]]
			var nn := (a + b + c).normalized()
			if (c - a).cross(b - a).dot(nn) < 0.0:   # clockwise seen from outside
				var t := b
				b = c
				c = t
			for v: Vector3 in [a, b, c]:
				s.set_color(Color.WHITE)
				s.set_normal(nn)
				s.add_vertex(v)
		_bulb_mesh = s.commit()
	return _bulb_mesh


## One material for every bulb: the colour of each bulb rides in its MultiMesh instance colour.
static func bulb_mat() -> Material:
	if _bulb_mat == null:
		var m := Toon.mat(Color.WHITE, 0.0)
		if m is ShaderMaterial:
			var sm := (m as ShaderMaterial).duplicate() as ShaderMaterial
			sm.set_shader_parameter("use_vertex_color", true)
			sm.set_shader_parameter("emission_from_color", true)
			sm.set_shader_parameter("emission_strength", 6.0)
			_bulb_mat = sm
		else:
			_bulb_mat = m
	return _bulb_mat
