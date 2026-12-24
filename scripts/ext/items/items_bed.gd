class_name ItemsBed
extends RefCounted
## Items seat: what rides in a vehicle bed or on a trailer (rows with where = "v:<vehicle>:<slot>").
## The load is drawn on the vehicle itself (one MultiMesh per kind under the body model), so it rides, leans
## and bounces with it and costs nothing while it just sits there. Everyone draws it from the same rows.
##   - Long things (planks, logs, metal sheets) lie lengthwise on the floor, layer on layer.
##   - Everything else stands on top of them in cells, two across, each slot a small pile of its own.

const NODE := "ItemsLoad"


## The hub: the load of this vehicle changed - draw it again.
static func redraw(_hub: Node, vname: String) -> void:
	var w := ItemsExt._world()
	if w == null or not w.has_method("get_vehicle"):
		return
	var v := w.get_vehicle(vname) as Vehicle
	if v == null or v.cargo_root == null or v.cargo_root.get_parent() == null:
		return
	var holder := v.cargo_root.get_parent() as Node3D
	var old := holder.get_node_or_null(NODE)
	if old != null:
		old.name = NODE + "Old"
		old.queue_free()
	var ids := ItemsExt.bed_ids(vname)
	var bed: Dictionary = v.cargo_bed()
	if ids.is_empty() or bool(bed.get("inside", false)):
		return
	var root := Node3D.new()
	root.name = NODE
	holder.add_child(root)
	root.transform = v.cargo_root.transform
	if (bool(bed.get("rack", false)) or bool(bed.get("deck", false))) and int(Game.cargo.get(vname, 0)) == 0:
		var deck := bool(bed.get("deck", false))
		var th := 0.08 if deck else 0.05
		var fp: Vector3 = bed.get("pos", Vector3(0, 1.0, 0.5))
		var sz: Vector2 = bed.get("size", Vector2(1.0, 1.0))
		Props.box(Vector3(sz.x + 0.08, th, sz.y + 0.08), Color("#8a5c35") if deck else Color(0.16, 0.16, 0.19), fp - Vector3(0, th * 0.5, 0), root, 0.0)
	var groups := layout(ids, bed)
	for key: String in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g.xf
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ItemsDefs.mesh(String(g.kind), int(g.data))
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		root.add_child(mmi)


## Where every object of a load lies, in vehicle space: draw key -> {kind, data, xf: [Transform3D]}.
static func layout(ids: Array, bed: Dictionary) -> Dictionary:
	var out := {}
	var floor_p: Vector3 = bed.get("pos", Vector3(0, 1.0, 0.5))
	var size: Vector2 = bed.get("size", Vector2(1.0, 1.0))
	var y := floor_p.y
	var long_total := {}      # kind#data -> how many
	var cells: Array = []     # rows that stand in cells
	for idv: Variant in ids:
		var r: Array = ItemsExt.rows[int(idv)]
		var kind := String(r[ItemsExt.I_KIND])
		var row := ItemsDefs.row(kind)
		if row.is_empty():
			continue
		var u: Vector3 = row.unit
		if bool(row.counted) and u.x >= 1.0 and u.x > u.z * 1.4:
			var k := "%s#%d" % [kind, int(r[ItemsExt.I_DATA])]
			long_total[k] = int(long_total.get(k, 0)) + int(r[ItemsExt.I_QTY])
		else:
			cells.append(r)
	var quarter := Basis(Vector3.UP, PI * 0.5)
	for k: String in long_total:
		var kind := k.get_slice("#", 0)
		var data := int(k.get_slice("#", 1))
		var u: Vector3 = ItemsDefs.row(kind).unit
		var total := int(long_total[k])
		var per := maxi(1, int((size.x + 0.06) / u.z))
		var g := _group(out, kind, data)
		for i in total:
			var layer := i / per
			var j := i % per
			var in_layer := mini(per, total - layer * per)
			var x := (float(j) - float(in_layer - 1) * 0.5) * u.z
			(g.xf as Array).append(Transform3D(quarter, Vector3(floor_p.x + x, y + float(layer) * u.y, floor_p.z)))
		y += ceilf(float(total) / float(per)) * u.y
	var cols := 2 if size.x >= 1.2 else 1
	var deep := maxi(1, int(size.y / 0.6))
	var cell_w := size.x / float(cols)
	var cell_d := size.y / float(deep)
	var per_layer := cols * deep
	var c := 0
	var layer_h := 0.0
	for r: Array in cells:
		var kind := String(r[ItemsExt.I_KIND])
		var row := ItemsDefs.row(kind)
		var need := clampi(int(row.get("slots", 1)), 1, cols)
		if c % cols + need > cols:
			c += cols - c % cols          # a wide thing starts a new line
		if c >= per_layer:
			c = 0
			y += layer_h
			layer_h = 0.0
		var cx := (float(c % cols) + float(need - 1) * 0.5 - float(cols - 1) * 0.5) * cell_w
		var cz := (float(c / cols) - float(deep - 1) * 0.5) * cell_d
		var n := ItemsDefs.shown(kind, int(r[ItemsExt.I_QTY]))
		var box := ItemsDefs.pile_box(kind, int(r[ItemsExt.I_QTY]))
		var s := clampf(minf((cell_w * float(need) - 0.05) / maxf(box.size.x, 0.01), (cell_d - 0.05) / maxf(box.size.z, 0.01)), 0.6, 1.0)
		var base := Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(floor_p.x + cx, y, floor_p.z + cz)) * Transform3D(Basis(), Vector3(-box.get_center().x, 0.0, -box.get_center().z))
		var g := _group(out, kind, int(r[ItemsExt.I_DATA]))
		for i in n:
			(g.xf as Array).append(base * (ItemsDefs.pile_xform(row, i) if n > 1 else Transform3D()))
		layer_h = maxf(layer_h, box.size.y * s)
		c += need
	return out


static func _group(out: Dictionary, kind: String, data: int) -> Dictionary:
	var row := ItemsDefs.row(kind)
	var key := "%s#%d" % [kind, data] if (row.get("data_models", {}) as Dictionary).has(data) or kind.begins_with("food:") else kind
	if not out.has(key):
		out[key] = {"kind": kind, "data": data if key != kind else 0, "xf": []}
	return out[key]


## Is the player standing at the back half of the vehicle (where the bed opens)?
static func at_back(v: Vehicle, p: Player) -> bool:
	var loc := v.global_transform.affine_inverse() * p.global_position
	return loc.z > 0.4


## The line for E at a vehicle, when it is about its load ("" = not our business: driving, old cargo).
static func prompt(v: Vehicle, p: Player) -> String:
	if p == null or not ItemsExt.ON:
		return ""
	var vname := String(v.name)
	var h := ItemsDefs.from_carry(p.carrying)
	if not h.is_empty():
		if not p.carrying.begins_with("item:"):
			return ""      # Christmas trees and shop crates still go the old way
		var total := ItemsExt.slots_of(vname)
		if total <= 0:
			return "The %s has no room for things" % String(v.def.name)
		return "E: Load %s onto the %s (%d of %d slots full)" % [ItemsDefs.text(String(h[0]), int(h[1]), int(h[2])), String(v.def.name), ItemsExt.slots_used(vname), total]
	var ids := ItemsExt.bed_ids(vname)
	if ids.is_empty() or not at_back(v, p):
		return ""
	var r: Array = ItemsExt.rows[int(ids[ids.size() - 1])]
	var kind := String(r[ItemsExt.I_KIND])
	var n := mini(int(r[ItemsExt.I_QTY]), maxi(1, ItemsDefs.hand_max(kind)))
	return "E: Take %s off the %s   (hold E: unload everything)" % [ItemsDefs.text(kind, n, int(r[ItemsExt.I_DATA])), String(v.def.name)]


## E at a vehicle. true = it was about the load (the vehicle does nothing else with this press).
static func interact(v: Vehicle, p: Player) -> bool:
	var line := prompt(v, p)
	if line == "":
		return false
	var vname := String(v.name)
	if line.begins_with("E: Load"):
		Game.request("items_load", [vname])
	elif line.begins_with("E: Take"):
		Game.request("items_unload", [vname])
		# still holding E a moment later: everything comes off
		var t := v.get_tree().create_timer(0.55)
		t.timeout.connect(func() -> void:
			if Input.is_action_pressed("interact") and is_instance_valid(v) and is_instance_valid(p):
				Game.request("items_unload_all", [vname]))
	return true
