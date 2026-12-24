class_name ItemsDefs
extends RefCounted
## Items seat: what every kind of physical item IS - its name, how it is carried, how many go in one pile and
## how the pile is stacked, its model - and the one mesh each kind is drawn with (docs/full/GAME_DESIGN.md 6).
## Other seats add kinds with ItemsExt.register_kind(id, row); a row may leave out anything, see row().
##
## A row: name ("Plank"), plural ("planks"), size "small" / "hand" / "heavy", hand (most carried at once),
## pile (most in one pile; 1 = never piles), slot (how many fit in ONE vehicle slot), slots (vehicle slots one
## takes: 2 for heavy things), stack (small things: most in one backpack slot), model (a file name in
## assets/models/full/items/ without ".glb", or a full res:// path), unit (size of one in metres: across X,
## up, deep), lay (how a pile is stacked, see pile_xform), carry "front" / "shoulder" / "hang" (from one hand: a bucket, a lantern).
##
## THINGS THAT DO SOMETHING where they lie (a chair, a chest, a carcass, a butcher table) - a seat adds to its row:
##   prompt  = Callable(p: Player, row: Array) -> String   the line for E, asked while the player stands at it
##             ("" = nothing of yours to do right now; row = [id, kind, qty, x, y, z, yaw, where, data];
##             look at p.carrying / ItemsExt.held(p.peer_id) to answer by what the player holds)
##   use     = Callable(p: Player, row: Array)             what E does, on the PC of the player who pressed it:
##             send your own request there (Game.request("hunt_skin", [row[0]])); the host checks it as always,
##             with ItemsExt.row_of(id) and ItemsExt.near(peer, id)
##   fixed   = true    E never picks it up (your seat moves or removes it: ItemsExt.remove(id))
##   storage = true    E with a storable load here puts the load into the ranch storage (chest, pantry, cold box)
## While your prompt shows, a short press of E uses the thing; HOLDING E picks it up instead (unless fixed).

const MODELS := "res://assets/models/full/items/"

const KINDS := {
	# building materials ("wood" is the storage word for planks)
	"wood": {"name": "Plank", "plural": "planks", "size": "hand", "hand": 3, "pile": 40, "slot": 8, "model": "plank",
		"unit": Vector3(1.6, 0.047, 0.19), "lay": {"nz": 4}, "carry": "shoulder"},
	"log": {"name": "Log", "plural": "logs", "size": "hand", "hand": 1, "pile": 12, "slot": 2, "model": "log",
		"unit": Vector3(1.6, 0.3, 0.31), "lay": {"pyramid": 5}, "carry": "shoulder"},
	"stone": {"name": "Stone", "plural": "stones", "size": "hand", "hand": 2, "pile": 30, "slot": 6, "model": "stone",
		"unit": Vector3(0.3, 0.17, 0.27), "lay": {"nx": 4, "nz": 3, "wild": 0.5}},
	"metal": {"name": "Metal sheet", "plural": "metal sheets", "size": "hand", "hand": 2, "pile": 30, "slot": 6, "model": "metal",
		"unit": Vector3(1.2, 0.024, 0.8), "lay": {"wild": 0.04}},
	"feed": {"name": "Feed sack", "plural": "feed sacks", "size": "hand", "hand": 1, "pile": 10, "slot": 2, "model": "feed_sack",
		"unit": Vector3(0.72, 0.17, 0.43), "lay": {"nz": 2, "cross": true, "wild": 0.06}},
	"firewood": {"name": "Firewood bundle", "plural": "firewood bundles", "size": "hand", "hand": 1, "pile": 12, "slot": 4, "model": "firewood",
		"unit": Vector3(0.45, 0.27, 0.38), "lay": {"nx": 2, "nz": 2, "wild": 0.08}},
	"hay_bale": {"name": "Hay bale", "plural": "hay bales", "size": "hand", "hand": 1, "pile": 8, "slot": 1, "model": "hay_bale",
		"unit": Vector3(0.92, 0.43, 0.52), "lay": {"nz": 2, "cross": true}},
	# tools and containers you carry
	"bucket": {"name": "Bucket", "plural": "buckets", "size": "hand", "model": "bucket", "unit": Vector3(0.33, 0.45, 0.32), "carry": "hang",
		"data_models": {1: "bucket_water", 2: "bucket_milk"}, "data_names": {1: "Bucket of water", 2: "Bucket of milk"}},
	"jerry_can": {"name": "Jerry can", "plural": "jerry cans", "size": "hand", "model": "jerry_can", "unit": Vector3(0.34, 0.48, 0.16), "carry": "hang"},
	"lantern": {"name": "Lantern", "plural": "lanterns", "size": "hand", "model": "lantern", "unit": Vector3(0.17, 0.35, 0.17), "carry": "hang"},
	"egg_crate": {"name": "Egg crate", "plural": "egg crates", "size": "hand", "model": "egg_crate", "unit": Vector3(0.5, 0.26, 0.36)},
	"poultry_crate": {"name": "Poultry crate", "plural": "poultry crates", "size": "hand", "model": "poultry_crate", "unit": Vector3(0.7, 0.42, 0.5)},
	# from hunting and butchering
	"quarter": {"name": "Meat quarter", "plural": "meat quarters", "size": "hand", "pile": 4, "model": "quarter",
		"unit": Vector3(0.58, 0.25, 0.32), "lay": {"nz": 2}},
	"hide": {"name": "Rolled hide", "plural": "rolled hides", "size": "hand", "pile": 6, "slot": 2, "model": "hide",
		"unit": Vector3(0.53, 0.2, 0.23), "lay": {"pyramid": 3}},
	# heavy things: dragged alone, carried by two
	"barrel": {"name": "Barrel", "plural": "barrels", "size": "heavy", "model": "barrel", "unit": Vector3(0.62, 0.88, 0.62)},
	"heavy_crate": {"name": "Heavy crate", "plural": "heavy crates", "size": "heavy", "model": "heavy_crate", "unit": Vector3(1.12, 0.72, 0.82)},
}

## Small things from Defs.ITEMS: how many go in one backpack slot, by their kind there (seeds 20, eggs 12 ...).
const SMALL_STACK := {"seed": 20, "produce": 12, "meat": 12, "loot": 10, "product": 6, "meal": 6, "food": 6, "fish": 6, "hide": 4, "supply": 5, "kit": 5}
const SMALL_STACK_ID := {"scrap": 10, "antique": 3, "old_coin": 20, "honey": 6, "cheese": 2, "goat_cheese": 2}

static var _row_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _box_cache: Dictionary = {}
static var _mats: Dictionary = {}


## Forget everything worked out from the kind table (a seat registered or changed a kind).
static func forget(kind: String = "") -> void:
	if kind == "":
		_row_cache.clear()
		_mesh_cache.clear()
		_box_cache.clear()
		_foot_cache.clear()
	else:
		_row_cache.erase(kind)
		_foot_cache.erase(kind)
		for k: String in _mesh_cache.keys():
			if k == kind or k.begins_with(kind + "#"):
				_mesh_cache.erase(k)
				_box_cache.erase(k)


static func known(kind: String) -> bool:
	return not row(kind).is_empty()


## The full row of a kind, every key filled in. {} for something that is not a thing at all.
static func row(kind: String) -> Dictionary:
	if _row_cache.has(kind):
		return _row_cache[kind]
	var base: Dictionary = {}
	if ItemsExt.kinds.has(kind) and ItemsExt.kinds[kind] is Dictionary:
		base = (ItemsExt.kinds[kind] as Dictionary).duplicate()
		if KINDS.has(kind):
			base.merge(KINDS[kind], false)
	elif KINDS.has(kind):
		base = (KINDS[kind] as Dictionary).duplicate()
	elif kind.begins_with("c:") and Defs.ITEMS.has(kind.substr(2)):
		# a crate of goods from a shop or of produce: one object, its number is what is inside
		base = {"name": "Crate of %s" % Defs.plural_name(kind.substr(2)), "size": "hand", "unit": Vector3(0.6, 0.42, 0.6), "counted": false}
	elif kind.begins_with("food:") and Defs.ITEMS.has(kind.substr(5)):
		base = {"name": Defs.item_name(kind.substr(5)), "size": "small", "stack": 1, "unit": Vector3(0.2, 0.15, 0.2), "counted": false}
	elif kind == "xmas_tree":
		base = {"name": "Christmas tree", "plural": "Christmas trees", "size": "hand", "unit": Vector3(0.7, 0.7, 1.4), "carry": "shoulder"}
	elif kind == "gift_sack":
		base = {"name": "Gift sack", "plural": "gift sacks", "size": "hand", "unit": Vector3(0.5, 0.5, 0.5), "carry": "shoulder"}
	elif Defs.ITEMS.has(kind):
		var it: Dictionary = Defs.ITEMS[kind]
		var st := int(SMALL_STACK_ID.get(kind, SMALL_STACK.get(String(it.get("kind", "")), 6)))
		base = {"name": String(it.name), "plural": Defs.plural_name(kind), "size": "small", "stack": st, "model": "parcel", "unit": Vector3(0.26, 0.1, 0.18)}
	else:
		return {}
	var size := String(base.get("size", "hand"))
	if not (size in ["small", "hand", "heavy"]):
		size = "hand"
	base["size"] = size
	if not base.has("name"):
		base["name"] = kind.trim_prefix("f_").capitalize()
	if not base.has("plural"):
		base["plural"] = String(base.name).to_lower() + ("" if String(base.name).ends_with("s") else "s")
	var pile := maxi(1, int(base.get("pile", int(Defs.FULL_PILE_MAX.get(kind, 1)))))
	base["pile"] = pile
	base["hand"] = clampi(int(base.get("hand", 1)), 1, 99)
	base["slot"] = maxi(1, int(base.get("slot", int(Defs.FULL_SLOT_HOLDS.get(kind, 1)))))
	base["slots"] = maxi(1, int(base.get("slots", 2 if size == "heavy" else 1)))
	base["stack"] = maxi(1, int(base.get("stack", 1)))
	if not (base.get("unit") is Vector3):
		base["unit"] = Vector3(0.9, 0.9, 0.9) if size == "heavy" else Vector3(0.45, 0.4, 0.45)
	if not (base.get("lay") is Dictionary):
		base["lay"] = {}
	base["carry"] = String(base.get("carry", "front")) if String(base.get("carry", "front")) in ["shoulder", "hang"] else "front"
	# counted = the number of a row is how many objects lie there (planks); not counted = one object (a crate of 5 eggs)
	if not base.has("counted"):
		base["counted"] = true
	_row_cache[kind] = base
	return base


static func is_small(kind: String) -> bool:
	return String(row(kind).get("size", "")) == "small"


static func is_heavy(kind: String) -> bool:
	return String(row(kind).get("size", "")) == "heavy"


## Most of a kind one player holds at once.
static func hand_max(kind: String) -> int:
	var r := row(kind)
	if r.is_empty():
		return 0
	if not bool(r.counted):
		return 999
	return int(r.stack) if String(r["size"]) == "small" else int(r.hand)


## Most of a kind one world row (pile) holds.
static func pile_max(kind: String) -> int:
	var r := row(kind)
	if r.is_empty():
		return 0
	return 999 if not bool(r.counted) else int(r.pile)


## How many objects a row of `qty` shows.
static func shown(kind: String, qty: int) -> int:
	var r := row(kind)
	if r.is_empty():
		return 0
	return clampi(qty, 1, int(r.pile)) if bool(r.counted) else 1


# ------------------------------------------------------------------ words
## "3 planks", "1 log", "a crate of 5 eggs", "the bucket of water".
static func text(kind: String, qty: int, data: int = 0, article: String = "") -> String:
	var r := row(kind)
	if r.is_empty():
		return "something"
	var nm := String(r.name)
	var dn: Dictionary = r.get("data_names", {})
	if dn.has(data):
		nm = String(dn[data])
	if kind.begins_with("c:"):
		nm = "Crate of %s" % Defs.count_text(kind.substr(2), qty)
		return (article + " " + nm.to_lower()) if article != "" else nm
	if not bool(r.counted) or (qty == 1 and int(r.pile) == 1 and int(r.hand) == 1 and String(r["size"]) != "small"):
		return (article + " " + nm.to_lower()) if article != "" else nm
	if qty == 1:
		return "1 " + nm.to_lower()
	return "%d %s" % [qty, String(r.plural)]


## For the line that says what you carry.
static func carry_text(c: String) -> String:
	var h := from_carry(c)
	return text(String(h[0]), int(h[1]), int(h[2])) if not h.is_empty() else "something"


# ------------------------------------------------------------------ carry strings (Game.carry) <-> [kind, qty, data]
## "item:wood:3" / "item:bucket:1:1" / "goods:egg:5" / "food:pie:3" / "xmas_tree" -> [kind, qty, data]; [] for "".
static func from_carry(c: String) -> Array:
	if c == "":
		return []
	if c.begins_with("item:"):
		var p := c.split(":")
		# the kind itself may hold a colon ("c:egg"): the last one or two parts are numbers
		if p.size() < 3:
			return []
		var n := p.size()
		var has_data := n >= 4 and p[n - 1].is_valid_int() and p[n - 2].is_valid_int()
		var qty_i := n - 2 if has_data else n - 1
		if not p[qty_i].is_valid_int():
			return []
		var kind := ":".join(p.slice(1, qty_i))
		if not known(kind):
			return []
		return [kind, clampi(int(p[qty_i]), 1, 999), int(p[n - 1]) if has_data else 0]
	if c.begins_with("goods:"):
		var g := Defs.parse_goods(c)
		return ["c:" + String(g[0]), int(g[1]), 0] if g[0] != "" else []
	if c.begins_with("food:"):
		var fp := c.split(":")
		if fp.size() == 3 and Defs.ITEMS.has(fp[1]):
			return ["food:" + fp[1], 1, clampi(int(fp[2]), 1, 3)]
		return []
	if c == "xmas_tree" or c == "gift_sack":
		return [c, 1, 0]
	return []


## The other way round. Old kinds go back to the words the old game knows.
static func to_carry(kind: String, qty: int, data: int = 0) -> String:
	if kind.begins_with("c:"):
		return "goods:%s:%d" % [kind.substr(2), clampi(qty, 1, 999)]
	if kind.begins_with("food:"):
		return "food:%s:%d" % [kind.substr(5), clampi(data, 1, 3)]
	if kind == "xmas_tree" or kind == "gift_sack":
		return kind
	if data != 0:
		return "item:%s:%d:%d" % [kind, qty, data]
	return "item:%s:%d" % [kind, qty]


# ------------------------------------------------------------------ how a pile is stacked
## Where object number `i` (from 0) of a pile lies, in the pile's own space (origin = middle of its footprint
## on the ground, the pile's front is +Z). lay: nx / nz = objects side by side along X / Z in one layer;
## cross = every second layer turned a quarter; pyramid = n in the bottom row, one fewer in each row above
## (logs); wild = how untidy (0..1, from fixed numbers, the same on every PC).
static func pile_xform(r: Dictionary, i: int) -> Transform3D:
	var u: Vector3 = r.unit
	var lay: Dictionary = r.lay
	var wild := float(lay.get("wild", 0.02))
	var h := float((i * 7919 + 13) % 1000) / 1000.0 - 0.5
	var h2 := float((i * 104729 + 71) % 1000) / 1000.0 - 0.5
	if lay.has("pyramid"):
		var base := maxi(1, int(lay.pyramid))
		var layer := 0
		var left := i
		var n := base
		while left >= n and n > 1:
			left -= n
			layer += 1
			n -= 1
		var z := (float(left) - float(n - 1) * 0.5) * u.z
		return Transform3D(Basis(Vector3.UP, h * 0.05), Vector3(h2 * 0.06, float(layer) * u.y * 0.86, z))
	var nx := maxi(1, int(lay.get("nx", 1)))
	var nz := maxi(1, int(lay.get("nz", 1)))
	var per := nx * nz
	var layer2 := i / per
	var j := i % per
	var ix := j % nx
	var iz := j / nx
	var p := Vector3((float(ix) - float(nx - 1) * 0.5) * u.x, float(layer2) * u.y, (float(iz) - float(nz - 1) * 0.5) * u.z)
	var b := Basis(Vector3.UP, h * wild)
	if bool(lay.get("cross", false)) and layer2 % 2 == 1:
		# the layer is laid the other way: the footprint is turned, so are the objects
		p = Vector3(p.z, p.y, p.x)
		b = Basis(Vector3.UP, PI * 0.5 + h * wild)
	p += Vector3(h2, 0.0, h) * wild * 0.25
	return Transform3D(b, p)


## The box a pile of `qty` fills, in its own space (for the hand grip, the collider and the label height).
static func pile_box(kind: String, qty: int) -> AABB:
	var r := row(kind)
	if r.is_empty():
		return AABB(Vector3(-0.2, 0, -0.2), Vector3(0.4, 0.4, 0.4))
	var u: Vector3 = r.unit
	var n := shown(kind, qty)
	var box := AABB(Vector3(-u.x * 0.5, 0.0, -u.z * 0.5), u)
	for i in range(1, n):
		var xf := pile_xform(r, i)
		var quarter := absf(xf.basis.x.z) > 0.7
		var half := Vector3(u.z, 0.0, u.x) * 0.5 if quarter else Vector3(u.x, 0.0, u.z) * 0.5
		box = box.merge(AABB(xf.origin - half, half * 2.0 + Vector3(0, u.y, 0)))
	return box


static var _foot_cache: Dictionary = {}


## Footprint of a kind as a circle (metres): half the mean of a FULL pile's width and depth (piles grow).
static func foot(kind: String) -> float:
	if _foot_cache.has(kind):
		return _foot_cache[kind]
	var b := pile_box(kind, 9999)
	var f := clampf((b.size.x + b.size.z) * 0.25, 0.12, 1.5)
	_foot_cache[kind] = f
	return f


# ------------------------------------------------------------------ models
static func _model_path(r: Dictionary, data: int) -> String:
	var m := String(r.get("model", ""))
	var dm: Dictionary = r.get("data_models", {})
	if dm.has(data):
		m = String(dm[data])
	if m == "":
		return ""
	return m if m.begins_with("res://") else MODELS + m + ".glb"


## A fresh node that looks like ONE of this kind (for the hands, the ghost, a vehicle bed). Never null.
static func node(kind: String, data: int = 0) -> Node3D:
	var r := row(kind)
	if kind.begins_with("c:"):
		return Props.goods_crate(kind.substr(2))
	if kind.begins_with("food:"):
		return Props.food_item(kind.substr(5), clampi(data, 1, 3))
	if kind == "xmas_tree" or kind == "gift_sack":
		return Props.carry_item(kind)
	var path := _model_path(r, data) if not r.is_empty() else ""
	var n: Node3D = Toon.model(path) if path != "" else null
	if n == null and path != "":
		n = _raw_glb(path)
	if n != null:
		Toon.apply(n, 0.0)
		return n
	# no model yet: a plain box of the right size, so the thing can be carried and placed today
	var u: Vector3 = r.get("unit", Vector3(0.4, 0.4, 0.4)) if not r.is_empty() else Vector3(0.4, 0.4, 0.4)
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = u
	mi.mesh = bm
	mi.position.y = u.y * 0.5
	mi.material_override = Toon.mat(Color("#b98c5a") if String(r.get("size", "")) != "heavy" else Color("#8a623d"), 0.0)
	root.add_child(mi)
	return root


## A model file the editor has not imported yet (a fresh checkout, a file an art helper just dropped in): read
## the .glb itself. In the packaged game every model is imported, so this is never the way there.
static func _raw_glb(path: String) -> Node3D:
	if not path.ends_with(".glb") or not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		return null
	return doc.generate_scene(st) as Node3D


## What a player holds: `qty` of a kind as one thing (three planks side by side, two stones).
static func carry_node(kind: String, qty: int, data: int = 0) -> Node3D:
	var r := row(kind)
	if r.is_empty() or not bool(r.counted) or qty <= 1:
		return node(kind, data)
	var root := Node3D.new()
	var m := mesh(kind, data)
	var stacked := String(r.get("carry", "front")) == "shoulder"   # planks on the shoulder lie one on another
	var u: Vector3 = r.get("unit", Vector3(0.4, 0.4, 0.4))
	for i in mini(qty, int(r.hand)):
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = pile_xform(r, 0 if stacked else i)
		if stacked:
			mi.position.y += float(i) * u.y * 1.03
		root.add_child(mi)
	return root


## ONE mesh for a kind (all parts of its model joined; plain colours ride in the vertex colour, so a whole
## pile - and every pile of the kind - is a single draw). Cached.
static func mesh(kind: String, data: int = 0) -> Mesh:
	var key := kind if data == 0 else "%s#%d" % [kind, data]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var r := row(kind)
	if data != 0 and not (r.get("data_models", {}) as Dictionary).has(data) and not kind.begins_with("food:"):
		var same := mesh(kind, 0)
		_mesh_cache[key] = same
		return same
	var n := node(kind, data)
	var m := join(n)
	n.free()
	_mesh_cache[key] = m
	_box_cache[key] = m.get_aabb()
	return m


## Joins every mesh under `root` into one mesh in root's space: one surface per texture (most models: one).
static func join(root: Node3D) -> ArrayMesh:
	var groups: Dictionary = {}   # texture path or "-" -> {tex, pos, nrm, uv, col, ind}
	var inv := root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D()
	for n: Variant in Toon._all_meshes(root):
		var mi: MeshInstance3D = n
		if mi.mesh == null or not mi.visible:
			continue
		var xf := _rel_xform(mi, root) if not root.is_inside_tree() else inv * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.material_override
			if src == null:
				src = mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var col := Color(0.8, 0.8, 0.8)
			var tex: Texture2D = null
			if src is ShaderMaterial:
				var c: Variant = (src as ShaderMaterial).get_shader_parameter("albedo")
				var t: Variant = (src as ShaderMaterial).get_shader_parameter("albedo_tex")
				if c is Color:
					col = c
				tex = t as Texture2D
			elif src is BaseMaterial3D:
				col = (src as BaseMaterial3D).albedo_color
				tex = (src as BaseMaterial3D).albedo_texture
			var gk := tex.resource_path if tex != null and tex.resource_path != "" else ("-" if tex == null else str(tex.get_instance_id()))
			if not groups.has(gk):
				groups[gk] = {"tex": tex, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "ind": PackedInt32Array()}
			var g: Dictionary = groups[gk]
			var arr: Array = (mi.mesh as PrimitiveMesh).get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(s)
			if arr.size() < Mesh.ARRAY_MAX or not (arr[Mesh.ARRAY_VERTEX] is PackedVector3Array):
				continue      # no mesh data here (a run without a screen keeps none for some meshes)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			var gpos: PackedVector3Array = g.pos
			var gnrm: PackedVector3Array = g.nrm
			var guv: PackedVector2Array = g.uv
			var gcol: PackedColorArray = g.col
			var base: int = gpos.size()
			gpos.append_array(xf * v)
			var nb := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
			if arr[Mesh.ARRAY_NORMAL] != null and (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == v.size():
				var nn: PackedVector3Array = nb * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)
				for k in nn.size():
					nn[k] = nn[k].normalized()
				gnrm.append_array(nn)
			else:
				var zn := PackedVector3Array()
				zn.resize(v.size())
				zn.fill(Vector3.UP)
				gnrm.append_array(zn)
			if arr[Mesh.ARRAY_TEX_UV] != null and (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == v.size():
				guv.append_array(arr[Mesh.ARRAY_TEX_UV])
			else:
				var zu := PackedVector2Array()
				zu.resize(v.size())
				guv.append_array(zu)
			var cc := PackedColorArray()
			cc.resize(v.size())
			cc.fill(Color(col.r, col.g, col.b, 0.0))   # alpha = how much snow it takes: none (the same in the hands and on the ground)
			gcol.append_array(cc)
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if ix.is_empty():
				ix.resize(v.size())
				for k in v.size():
					ix[k] = k
			var flip := xf.basis.determinant() < 0.0
			var ind: PackedInt32Array = g.ind
			var k0 := ind.size()
			ind.resize(k0 + ix.size())
			for k in range(0, ix.size() - 2, 3):
				ind[k0 + k] = base + ix[k]
				ind[k0 + k + 1] = base + ix[k + (2 if flip else 1)]
				ind[k0 + k + 2] = base + ix[k + (1 if flip else 2)]
			g.ind = ind
			g.pos = gpos
			g.nrm = gnrm
			g.uv = guv
			g.col = gcol
	var out := ArrayMesh.new()
	for gk: String in groups:
		var g2: Dictionary = groups[gk]
		if (g2.pos as PackedVector3Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g2.pos
		arrays[Mesh.ARRAY_NORMAL] = g2.nrm
		arrays[Mesh.ARRAY_TEX_UV] = g2.uv
		arrays[Mesh.ARRAY_COLOR] = g2.col
		arrays[Mesh.ARRAY_INDEX] = g2.ind
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, _join_mat(g2.tex))
	if out.get_surface_count() == 0:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.3, 0.3)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
		out.surface_set_material(0, Toon.mat(Color("#b98c5a"), 0.0))
	return out


static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _join_mat(tex: Texture2D) -> Material:
	var key := tex.resource_path if tex != null and tex.resource_path != "" else ("-" if tex == null else str(tex.get_instance_id()))
	if _mats.has(key):
		return _mats[key]
	var m: Material
	var sh := Toon.shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("albedo", Color.WHITE)
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("use_vertex_color", true)
		sm.set_shader_parameter("vertex_color_srgb", true)
		m = sm
	else:
		var std := StandardMaterial3D.new()
		std.vertex_color_use_as_albedo = true
		std.albedo_texture = tex
		m = std
	_mats[key] = m
	return m


# ------------------------------------------------------------------ rule checks
static func selftest() -> Array:
	var bad: Array = []
	for kind: String in KINDS:
		var r := row(kind)
		for key: String in ["name", "plural", "size", "hand", "pile", "slot", "slots", "unit", "lay", "carry", "counted"]:
			if not r.has(key):
				bad.append("items: kind '%s' has no %s" % [kind, key])
		if String(r.get("model", "")) == "":
			bad.append("items: kind '%s' has no model" % kind)
		if int(r.pile) > 1:
			# no two objects of a full pile in the same place, and none below the ground
			var seen := {}
			for i in int(r.pile):
				var o := pile_xform(r, i).origin
				var k := "%d|%d|%d" % [roundi(o.x * 50.0), roundi(o.y * 500.0), roundi(o.z * 50.0)]
				if seen.has(k):
					bad.append("items: pile of '%s': objects %d and %d lie in the same place" % [kind, int(seen[k]), i])
					break
				seen[k] = i
				if o.y < -0.001:
					bad.append("items: pile of '%s': object %d is below the ground" % [kind, i])
					break
	for kind: String in Defs.FULL_PILE_MAX:
		if kind != "crate" and pile_max(kind) != int(Defs.FULL_PILE_MAX[kind]):
			bad.append("items: pile size of '%s' is %d, the design says %d" % [kind, pile_max(kind), int(Defs.FULL_PILE_MAX[kind])])
	for kind: String in Defs.FULL_SLOT_HOLDS:
		if int(row(kind).get("slot", 0)) != int(Defs.FULL_SLOT_HOLDS[kind]):
			bad.append("items: '%s' per vehicle slot is %d, the design says %d" % [kind, int(row(kind).get("slot", 0)), int(Defs.FULL_SLOT_HOLDS[kind])])
	for c: String in ["item:wood:3", "item:bucket:1:1", "goods:egg:5", "food:pie:2", "xmas_tree", "gift_sack", "item:c:egg:5"]:
		var h := from_carry(c)
		if h.is_empty():
			bad.append("items: carry word '%s' is not understood" % c)
		elif c != "item:c:egg:5" and to_carry(String(h[0]), int(h[1]), int(h[2])) != c:
			bad.append("items: carry word '%s' comes back as '%s'" % [c, to_carry(String(h[0]), int(h[1]), int(h[2]))])
	for c: String in ["item:nothing_like_this:1", "item:wood", "item:wood:x", "goods:nope:1", "junk"]:
		if not from_carry(c).is_empty():
			bad.append("items: carry word '%s' must not be understood" % c)
	if text("wood", 3) != "3 planks" or text("wood", 1) != "1 plank" or text("bucket", 1, 1) != "Bucket of water" or text("log", 1) != "1 log":
		bad.append("items: words are wrong: '%s', '%s', '%s', '%s'" % [text("wood", 3), text("wood", 1), text("bucket", 1, 1), text("log", 1)])
	return bad
