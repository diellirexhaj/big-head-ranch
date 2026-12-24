class_name BuildWorld
extends RefCounted
## Build seat: questions to the physics world - is a car, a player or some solid thing of the ranch standing
## where a piece would go? (Trees, stumps, rocks and decorations are known from plain data: BuildRules.)
## The host asks before it builds; the builder's own PC asks the same for the ghost.
## Layers of this game: 1 = the world, 2 = the player on this PC, 4 = vehicles, 128 = friends.

## One switch: false = cars, players and props are not asked for (trees, stumps, rocks, decorations and the
## ranch's own keep-out spots still are - those come from plain data in BuildRules).
const ON := true
const MASK := 1 | 2 | 4 | 128
const SHRINK := 0.9           # things that only touch the piece are not "in the way"


static func _world() -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group("world") as Node3D if tree else null


## The ground itself (and other big drawn-mesh colliders) never counts.
static func _is_ground(col: CollisionObject3D, shape_idx: int) -> bool:
	if shape_idx < 0:
		return false
	var owner_id := col.shape_find_owner(shape_idx)
	for i in col.shape_owner_get_shape_count(owner_id):
		var sh := col.shape_owner_get_shape(owner_id, i)
		if sh is ConcavePolygonShape3D or sh is HeightMapShape3D or sh is WorldBoundaryShape3D:
			return true
	return false


## "" when nothing solid stands in these shapes (Array of [Shape3D, world Transform3D]), else the reason.
## `builder` = the player node of the one who builds (he gets a kinder sentence about himself).
static func shapes_reason(shapes: Array, builder: Node) -> String:
	var world := _world()
	if not ON or world == null or not world.is_inside_tree() or world.get_world_3d() == null:
		return ""
	var space := world.get_world_3d().direct_space_state
	if space == null:
		return ""
	var hub := world.get_node_or_null("BuildHub")
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = MASK
	q.collide_with_areas = false
	for sh: Array in shapes:
		q.shape = sh[0]
		var xf: Transform3D = sh[1]
		q.transform = Transform3D(xf.basis.scaled(Vector3.ONE * SHRINK), xf.origin)
		for hit: Dictionary in space.intersect_shape(q, 16):
			var col: Object = hit.get("collider")
			if col == null or not (col is CollisionObject3D):
				continue
			var co := col as CollisionObject3D
			if hub != null and (hub == co or hub.is_ancestor_of(co)):
				continue                      # our own pieces: the slot rules look after those
			if co is Player or co.is_in_group("players"):
				return "You are standing in the way - step back." if co == builder else "Somebody is standing there."
			if co is Vehicle or co.is_in_group("vehicles") or (co.collision_layer & 4) != 0:
				return "A car is in the way."
			if _is_ground(co, int(hit.get("shape", -1))):
				continue
			if co.get_parent() != null and co.get_parent().get_parent() != null and String(co.get_parent().get_parent().name) == "Builds":
				return "A decoration is in the way."
			var n: Node = co
			var land := false
			while n != null and n != world:
				if String(n.name) == "LandCtl":
					land = true
				n = n.get_parent()
			return "Wild land is in the way - clear it first." if land else "Something of the ranch is in the way."
	return ""


## A piece of `type` in slot `k`, turned `rot`.
static func piece_reason(type: int, k: int, rot: int, builder: Node) -> String:
	var xf := BuildRules.slot_xform(k, rot)
	var shapes: Array = []
	for sh: Array in BuildMeshes.piece_shapes(type, type == BuildDefs.FLOOR and BuildRules.k_l(k) == 0):
		shapes.append([sh[0], xf * (sh[1] as Transform3D)])
	if BuildDefs.opens(type):
		var leaf := BuildMeshes.leaf_shape(type)
		var hinge := Vector3(-BuildDefs.CELL * 0.5 + 0.15, 0.0, 0.0) if type == BuildDefs.GATE else Vector3(-0.6, BuildDefs.FLOOR_TOP, 0.0)
		shapes.append([leaf[0], xf * Transform3D(Basis(), hinge) * (leaf[1] as Transform3D)])
	return shapes_reason(shapes, builder)


static var _site_boxes: Dictionary = {}


## The footprint of a building site (a box a little above the ground, so the snow does not count).
static func site_reason(type_id: String, gx: int, gz: int, rot: int, builder: Node) -> String:
	if not BuildDefs.STRUCTS.has(type_id):
		return ""
	var size: Vector2 = BuildDefs.STRUCTS[type_id].size
	if not _site_boxes.has(type_id):
		var bs := BoxShape3D.new()
		bs.size = Vector3(size.x, 2.2, size.y)
		_site_boxes[type_id] = bs
	var x := float(gx) * 1.5
	var z := float(gz) * 1.5
	var xf := Transform3D(Basis(Vector3.UP, float(rot) * PI * 0.5), Vector3(x, MapBuilder.height(x, z) + 1.5, z))
	return shapes_reason([[_site_boxes[type_id], xf]], builder)
