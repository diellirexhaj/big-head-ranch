class_name Packaging
extends RefCounted
## Branded store packaging for products (all brands fictional, see docs/ASSETS.md):
##   seeds  -> Hollow Creek Seed Co. burlap sacks (one label per crop)
##   feed   -> Sundown Mill feed bags
##   kits   -> Hammer & Holly build-it crates (label shows what you build)
##   FreshMart food -> Hearthside Kitchen sandwich tray / soup can, Granny Fern's gingerbread box,
##                     North Star cocoa tin
## Shapes are Blender-scripted (art_src/scripts/products/make_packaging.py); every shape has a
## surface whose material is called "label", which gets the product's printed label
## (tools/make_labels.tscn). Meshes are built once per product with the toon materials baked in,
## so shelves can draw many of them through one MultiMesh.

const DIR := "res://assets/models/products/"
const LABELS := "res://assets/models/products/labels/"
const SHAPES := ["seed_sack", "feed_bag", "kit_crate", "food_box", "food_tray", "food_can", "cocoa_tin", "paint_can", "seed_packet"]

static var _meshes: Dictionary = {}


## Packaging for a shop item: {"shape", "label", "tint": {material: Color}}; {} if it has none.
static func spec(item: String) -> Dictionary:
	var it: Dictionary = Defs.ITEMS.get(item, {})
	match String(it.get("kind", "")):
		"seed":
			return {"shape": "seed_sack", "label": "seed_" + String(it.get("crop", ""))}
		"kit":
			return {"shape": "kit_crate", "label": "kit_" + String(it.get("build", ""))}
	match item:
		"feed":
			return {"shape": "feed_bag", "label": "feed", "tint": {"body": Color("#efe4c8")}}
		"sandwich":
			return {"shape": "food_tray", "label": "sandwich", "tint": {"lid": Color("#e9f2f4")}}
		"soup":
			return {"shape": "food_can", "label": "soup"}
		"cocoa":
			return {"shape": "cocoa_tin", "label": "cocoa", "tint": {"lid": Color("#22355a")}}
		"gingerbread":
			return {"shape": "food_box", "label": "gingerbread"}
	return {}


static func has(item: String) -> bool:
	var s := spec(item)
	return not s.is_empty() and ResourceLoader.exists(DIR + String(s.shape) + ".glb")


## The product's packaging mesh (toon materials + its label), cached and shared.
static func mesh(item: String) -> Mesh:
	var s := spec(item)
	if s.is_empty():
		return null
	return shape_mesh(String(s.shape), String(s.label), s.get("tint", {}))


## A packaging shape with a given label texture name and colour slots, cached.
static func shape_mesh(shape: String, label: String, tint: Dictionary = {}) -> Mesh:
	var key := "%s|%s|%s" % [shape, label, str(tint)]
	if _meshes.has(key):
		return _meshes[key]
	var src := Toon.first_mesh(DIR + shape + ".glb")
	if src == null:
		_meshes[key] = null
		return null
	var m := src.duplicate() as ArrayMesh
	var tex: Texture2D = null
	if ResourceLoader.exists(LABELS + label + ".png"):
		tex = load(LABELS + label + ".png")
	for i in m.get_surface_count():
		var sm := m.surface_get_material(i)
		var mname := sm.resource_name.to_lower() if sm else ""
		var col := Color(0.8, 0.8, 0.8)
		if sm is BaseMaterial3D:
			col = (sm as BaseMaterial3D).albedo_color
		if mname == "label" and tex:
			m.surface_set_material(i, Toon.tex_mat(tex, Color.WHITE, 0.0))
		else:
			m.surface_set_material(i, Toon.mat(tint.get(mname, col), 0.0))
	_meshes[key] = m
	return m


## Any single-mesh model with its materials turned into toon ones (for MultiMesh displays).
static func toon_mesh(path: String) -> Mesh:
	var key := "toon|" + path
	if _meshes.has(key):
		return _meshes[key]
	var src := Toon.first_mesh(path)
	if src == null:
		_meshes[key] = null
		return null
	var m := src.duplicate() as ArrayMesh
	for i in m.get_surface_count():
		var sm := m.surface_get_material(i)
		if sm is BaseMaterial3D and (sm as BaseMaterial3D).albedo_texture:
			m.surface_set_material(i, Toon.tex_mat((sm as BaseMaterial3D).albedo_texture, (sm as BaseMaterial3D).albedo_color, 0.0))
		else:
			m.surface_set_material(i, Toon.mat((sm as BaseMaterial3D).albedo_color if sm is BaseMaterial3D else Color(0.8, 0.8, 0.8), 0.0))
	_meshes[key] = m
	return m


## A ready node for one product (carried crates, pallets, truck beds). Null if no packaging.
static func node(item: String) -> Node3D:
	var m := mesh(item)
	if m == null:
		return null
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = m
	root.add_child(mi)
	return root


## Many copies of one product in one draw (shelves, pallets). `xforms` are local to `parent`.
static func multi(item: String, xforms: Array, parent: Node3D) -> MultiMeshInstance3D:
	return multi_mesh(mesh(item), xforms, parent)


static func multi_mesh(m: Mesh, xforms: Array, parent: Node3D) -> MultiMeshInstance3D:
	if m == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	parent.add_child(mmi)
	return mmi
