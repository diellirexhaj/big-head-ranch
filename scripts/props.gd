class_name Props
extends RefCounted
## Model helpers: load + restyle models through the shared toon shader, with primitive fallbacks.

const K := "res://assets/models/kenney/"
static var _scene_cache: Dictionary = {}


static func load_model(path: String, scale: float = 1.0, snow: float = 1.0, tint: Color = Color.WHITE) -> Node3D:
	var ps: PackedScene = null
	if _scene_cache.has(path):
		ps = _scene_cache[path]
	elif ResourceLoader.exists(path):
		var r: Variant = load(path)
		if r is PackedScene:
			ps = r
		_scene_cache[path] = ps
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.scale = Vector3.ONE * scale
	Toon.apply(n, snow, {}, tint)
	return n


static func kenney(pack: String, file: String, scale: float = 1.0, snow: float = 1.0, tint: Color = Color.WHITE) -> Node3D:
	return load_model(K + pack + "/" + file + ".glb", scale, snow, tint)


static var _static_cache: Dictionary = {}


## Like load_model, for scenery that never moves or changes (houses, mailboxes, yard decorations): all parts of
## the model are joined into ONE mesh with one surface per material, shared by every copy of the same model.
## The renderer then has one thing to cull and draw per copy instead of one per part, and draws equal copies
## together. Looks exactly the same. Falls back to load_model for animated or skinned models.
## The result is a Node3D (scaled) with one child MeshInstance3D "Model".
static func load_static(path: String, scale: float = 1.0, snow: float = 1.0, tint: Color = Color.WHITE) -> Node3D:
	var key := "%s|%.2f|%s" % [path, snow, tint.to_html()]
	var mesh: Mesh = _static_cache.get(key, null)
	if mesh == null:
		if _static_cache.has(key):   # this model cannot be joined: plain copy
			return load_model(path, scale, snow, tint)
		var src := load_model(path, 1.0, snow, tint)
		if src == null:
			return null
		mesh = _join_parts(src)
		src.free()
		_static_cache[key] = mesh
		if mesh == null:
			return load_model(path, scale, snow, tint)
	var root := Node3D.new()
	root.name = path.get_file().get_basename()
	var mi := MeshInstance3D.new()
	mi.name = "Model"
	mi.mesh = mesh
	root.add_child(mi)
	root.scale = Vector3.ONE * scale
	return root


## One ArrayMesh with one surface per material from every MeshInstance3D under `src` (in src's own space),
## or null when the model has anything that moves (skeletons, animations, blend shapes).
static func _join_parts(src: Node3D) -> ArrayMesh:
	var parts: Array = []   # [mesh, transform in src space, [material per surface]]
	var stack: Array[Node] = [src]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if n is Skeleton3D or n is AnimationMixer:
			return null
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		if (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0) or mi.skin != null:
			return null
		var xf := Transform3D()
		var cur: Node = mi
		while cur != null and cur != src:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var mats: Array = []
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			mats.append(mat)
		parts.append([mi.mesh, xf, mats])
	return join_meshes(parts)


## Join mesh parts into ONE ArrayMesh with one surface per material. parts: [[Mesh, Transform3D, [Material per
## surface]], ...]. The far-away detail levels (LODs) the importer made for the parts are made again for the
## joined mesh, so far copies stay as cheap as before. Null when a part is not plain triangles.
static func join_meshes(parts: Array) -> ArrayMesh:
	var by_mat: Dictionary = {}   # material -> SurfaceTool
	var order: Array = []
	var tris := 0
	for pt: Array in parts:
		var m: Mesh = pt[0]
		var xf: Transform3D = pt[1]
		var mats: Array = pt[2]
		for s in m.get_surface_count():
			if m is ArrayMesh and (m as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				return null
			var mat: Material = mats[s] if s < mats.size() else null
			if not by_mat.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st
				order.append(mat)
			(by_mat[mat] as SurfaceTool).append_from(m, s, xf)
	if order.is_empty():
		return null
	var im := ImporterMesh.new()
	for mat: Variant in order:
		var st: SurfaceTool = by_mat[mat]
		st.index()
		var arr := st.commit_to_arrays()
		tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if arr[Mesh.ARRAY_INDEX] != null else 0
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat as Material)
	if tris > 300:
		im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


const ITEM_DIR := "res://assets/models/items/"
const FOOD_MODELS := {"cocoa": "cocoa_mug", "cider": "cocoa_mug", "root_beer": "cocoa_mug", "burger": "burger", "pie": "pie_slice", "sandwich": "sandwich", "soup": "soup_bowl", "gingerbread": "gingerbread_man"}


## Food held in the hand (bitten models once you start eating, if the art exists).
static func food_item(item: String, bites_left: int) -> Node3D:
	var base: String = FOOD_MODELS.get(item, "")
	var suffix := "" if bites_left >= 3 else ("_bite1" if bites_left == 2 else "_bite2")
	for path in [ITEM_DIR + base + suffix + ".glb", ITEM_DIR + base + ".glb"]:
		if base != "" and ResourceLoader.exists(path):
			return load_model(path, 1.0, 0.0)
	var root := Node3D.new()
	var col: Color = {"cocoa": Color("#8b5a3c"), "burger": Color("#d9933d"), "pie": Color("#e0a050"), "sandwich": Color("#f0d9a0"), "soup": Color("#e46b3c"), "gingerbread": Color("#b5713a")}.get(item, Color("#d9a54a"))
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07 * (0.6 + 0.4 * float(bites_left) / 3.0)
	sm.height = sm.radius * 1.5
	m.mesh = sm
	m.material_override = Toon.mat(col, 0.0)
	root.add_child(m)
	return root


## A crate / sack for bought goods and packed produce.
static func goods_crate(item: String) -> Node3D:
	var kind: String = Defs.ITEMS[item].kind if Defs.ITEMS.has(item) else ""
	if HuntExt.ON and kind in ["meat", "hide"]:   # --- hunt seat --- a quarter is a tied bundle, a hide a roll, cuts a crate of parcels
		var hv := HuntExt.goods_visual(item)
		if hv:
			return hv
	# branded packaging (seed sacks, feed bags, kit crates); small food packs come as a crate of 4
	if Packaging.has(item):
		if kind != "food":
			return Packaging.node(item)
		var crate := goods_crate("")
		var pm := Packaging.mesh(item)
		var ps := pm.get_aabb().size
		var k := minf(1.0, 0.19 / maxf(ps.x, ps.z))
		var xs: Array = []
		for i in 4:
			xs.append(Transform3D(Basis(Vector3.UP, i * 0.3).scaled(Vector3.ONE * k), Vector3((i % 2 - 0.5) * 0.21, 0.16 + ps.y * k * 0.5, (i / 2 - 0.5) * 0.18)))
		Packaging.multi_mesh(pm, xs, crate)
		return crate
	var root := Node3D.new()
	if item == "feed":
		var bag := load_model("res://assets/models/crops/item_feed_bag.glb", 1.1, 0.0)
		if bag:
			root.add_child(bag)
			return root
	if kind == "seed" and ResourceLoader.exists(ITEM_DIR + "seed_pouch.glb"):
		var pouch := load_model(ITEM_DIR + "seed_pouch.glb", 2.8, 0.0)
		if pouch:
			root.add_child(pouch)
			pouch.position.y = -0.18
			return root
	if kind == "seed":
		var sack := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.42
		sack.mesh = sm
		sack.material_override = Toon.mat(Color("#d8c08f"), 0.0)
		sack.scale = Vector3(1.0, 1.0, 0.8)
		root.add_child(sack)
		var tie := box(Vector3(0.12, 0.06, 0.12), Color("#7a5236"), Vector3(0, 0.2, 0), root, 0.0)
		tie.rotation.y = 0.4
		return root
	# wooden crate (produce shows on top)
	box(Vector3(0.46, 0.32, 0.4), Color("#b98552"), Vector3(0, 0, 0), root, 0.0)
	box(Vector3(0.48, 0.05, 0.42), Color("#8a5c35"), Vector3(0, 0.1, 0), root, 0.0)
	var top_col := {"carrot": Color("#ff8a2b"), "potato": Color("#c99a5b"), "cabbage": Color("#7fc96b"), "wheat": Color("#e8c25a"), "egg": Color("#fff6e6"), "milk": Color("#ffffff"), "goat_milk": Color("#f6f1e4"), "wool": Color("#fbf3dc"), "duck_egg": Color("#dfeee6"), "fleece": Color("#ecd9b8")}
	if kind == "kit":
		box(Vector3(0.5, 0.06, 0.08), Color("#d4a873"), Vector3(0, 0.2, 0), root, 0.0)
	elif kind == "fish":
		box(Vector3(0.38, 0.06, 0.3), Color("#cfe8f5"), Vector3(0, 0.18, 0), root, 0.0)  # ice
	else:
		box(Vector3(0.4, 0.08, 0.34), top_col.get(item, Color("#d9a54a")), Vector3(0, 0.18, 0), root, 0.0)
	return root


static func carry_item(item: String) -> Node3D:
	if item.begins_with("goods:poultry_crate:"):   # --- farm seat --- a slatted crate with the birds showing
		return FarmYard.crate_model(FarmMarket.in_crate(Defs.parse_goods(item)[1]))
	if item.begins_with("goods:live_bird:"):   # --- farm seat --- a caught bird in the arms
		return FarmYard.bird_model(FarmMarket.in_crate(Defs.parse_goods(item)[1]))
	if item.begins_with("goods:"):
		return goods_crate(Defs.parse_goods(item)[0])
	if item.begins_with("food:"):
		var fp := item.split(":")
		return food_item(fp[1] if fp.size() > 1 else "", int(fp[2]) if fp.size() > 2 else 3)
	var root := Node3D.new()
	match item:
		"xmas_tree":
			var m := load_model("res://assets/models/crops/xmas_tree_cut.glb", 0.6, 0.0)
			if m:
				root.add_child(m)
				m.rotation.y = PI * 0.5
			else:
				var cone := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.0
				cm.bottom_radius = 0.35
				cm.height = 1.3
				cone.mesh = cm
				cone.material_override = Toon.mat(Color("#2f7d4a"), 0.0)
				cone.rotation.x = PI * 0.5
				root.add_child(cone)
		"gift_sack":
			var sack := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.28
			sm.height = 0.5
			sack.mesh = sm
			sack.material_override = Toon.mat(Color("#b23a3a"), 0.0)
			root.add_child(sack)
			var g := load_model(K + "holiday-kit/present-a-cube.glb", 0.45, 0.0)
			if g:
				g.position = Vector3(0, 0.2, 0)
				root.add_child(g)
		_:
			var box := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.3, 0.3, 0.3)
			box.mesh = bm
			box.material_override = Toon.mat(Color("#d9a54a"), 0.0)
			root.add_child(box)
	return root


## Bounds of every mesh under `node`, in node's own space.
static func bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in Toon._all_meshes(node):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Transform3D()
		var cur: Node = m
		while cur != null and cur != node:
			if cur is Node3D:
				t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var a := t * m.mesh.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out if not first else AABB(Vector3(-0.15, 0, -0.15), Vector3(0.3, 0.3, 0.3))


## Set a draw-distance limit on every visible mesh/label under `node` (cheap LOD for clutter).
static func set_vis_range(node: Node, dist: float, scaled: bool = true) -> void:
	if scaled:
		dist *= Settings.view_scale()
		scaled = false
	if node is GeometryInstance3D:
		var g := node as GeometryInstance3D
		if g.visibility_range_end <= 0.0 or g.visibility_range_end > dist:
			g.visibility_range_end = dist
			g.visibility_range_end_margin = dist * 0.08
	for c in node.get_children():
		set_vis_range(c, dist, false)


## Primitive helper for greybox buildings.
static func box(size: Vector3, color: Color, pos: Vector3, parent: Node3D, snow: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.mat(color, snow)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func prism(size: Vector3, color: Color, pos: Vector3, parent: Node3D, snow: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = Toon.mat(color, snow)
	mi.position = pos
	parent.add_child(mi)
	return mi


## Static box collider.
static func collider_box(size: Vector3, xform: Transform3D, parent: Node3D, surface: String = "") -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	sb.transform = xform
	if surface != "":
		sb.set_meta("surface", surface)
	return sb


# ---------------------------------------------------------------- merged vertex-colour geometry
## Many small coloured boxes merged into ONE mesh (one draw call) via vertex colours.
## Usage: var st := Props.vc_begin(); Props.vc_box(st, size, xform, color) ...; Props.vc_commit(st, parent, snow)
static func vc_begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Axis-aligned box (in `xf` space) with flat normals and one colour.
static func vc_box(st: SurfaceTool, size: Vector3, xf: Transform3D, color: Color) -> void:
	# --- mapd seat --- the same box, the same vertices, normals and colours as before, about three times faster
	# (world builds call this hundreds of thousands of times): the 8 corners are moved once, the face tables are
	# made once, and colour and normal are set once per box / face (SurfaceTool keeps them for the next vertices).
	if _vcb_idx.is_empty():
		_vcb_init()
	var h := size * 0.5
	var c := PackedVector3Array()
	c.resize(8)
	for j in 8:
		c[j] = xf * Vector3(h.x if (j & 1) != 0 else -h.x, h.y if (j & 2) != 0 else -h.y, h.z if (j & 4) != 0 else -h.z)
	var nb := xf.basis.orthonormalized()
	st.set_color(color)
	var i := 0
	for fi in 6:
		st.set_normal((nb * _vcb_n[fi]).normalized())
		for k in 6:
			st.add_vertex(c[_vcb_idx[i]])
			i += 1


static var _vcb_idx := PackedInt32Array()     # 36 corner numbers (bit 0 = +x, bit 1 = +y, bit 2 = +z)
static var _vcb_n := PackedVector3Array()     # 6 face normals


## The face table of vc_box, made from the same faces and corner order the box always had.
static func _vcb_init() -> void:
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	var idx := PackedInt32Array()
	var nn := PackedVector3Array()
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var p := [n - u - v, n + u - v, n + u + v, n - u + v]
		nn.append(n)
		for k: int in [0, 2, 1, 0, 3, 2]:
			var s: Vector3 = p[k]
			idx.append((1 if s.x > 0.0 else 0) | (2 if s.y > 0.0 else 0) | (4 if s.z > 0.0 else 0))
	_vcb_n = nn
	_vcb_idx = idx
	# --- end mapd seat ---


## A thin box from a to b (beams, rails, cables) with a square cross-section `thick`.
static func vc_beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var z := d / l
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	vc_box(st, Vector3(thick, thick, l), Transform3D(Basis(x, y, z), (a + b) * 0.5), color)


static var _vc_mats: Dictionary = {}


## Toon material that reads vertex colours (cached per snow amount).
static func vc_mat(snow: float = 1.0) -> Material:
	var key := snappedf(snow, 0.05)
	if _vc_mats.has(key):
		return _vc_mats[key]
	var m := Toon.mat(Color.WHITE, snow)
	if m is ShaderMaterial:
		m = (m as ShaderMaterial).duplicate()
		(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
	else:
		(m as StandardMaterial3D).vertex_color_use_as_albedo = true
	_vc_mats[key] = m
	return m


static func vc_commit(st: SurfaceTool, parent: Node3D, snow: float = 1.0, vis_end: float = 0.0, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = vc_mat(snow)
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end * Settings.view_scale()
		mi.visibility_range_end_margin = vis_end * 0.08
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
