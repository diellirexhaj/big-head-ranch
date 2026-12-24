class_name SolidGround
extends RefCounted
## Ground that is DRAWN a few centimetres above the snow (the car-lot slab at Sleighway Motors, the
## soil border of the field, the gravel of the ranch yard) must also be SOLID at that height.
## Without this, tyres and boots stand on the snow underneath and sink 5-12 cm into the picture.
## Built once with the map, the same on every PC (no network, no saved state).


## Every flat slab lying on the ground (a box at most 15 cm thick and at least 4 m wide, drawn up
## to 30 cm above the terrain) gets a solid top at exactly the height you see.
static func build(root: Node3D) -> int:
	var made := 0
	for mi: MeshInstance3D in Toon._all_meshes(root):
		var bm := mi.mesh as BoxMesh
		if bm == null or not mi.is_visible_in_tree():
			continue
		if bm.size.y > 0.15 or minf(bm.size.x, bm.size.z) < 4.0:
			continue
		var xf := mi.global_transform
		var sc := xf.basis.get_scale()
		if xf.basis.y.normalized().dot(Vector3.UP) < 0.999:
			continue
		var top := xf.origin.y + bm.size.y * 0.5 * sc.y
		var lift := top - MapBuilder.height(xf.origin.x, xf.origin.z)
		if lift < 0.02 or lift > 0.3:
			continue
		var surface := "dirt" if MapBuilder.RANCH.has_point(Vector2(xf.origin.x, xf.origin.z)) else "asphalt"
		var sb := Props.collider_box(Vector3(bm.size.x * sc.x, 1.0, bm.size.z * sc.z), Transform3D(xf.basis.orthonormalized(), Vector3(xf.origin.x, top - 0.5, xf.origin.z)), root, surface)
		sb.name = "SolidSlab%d" % made
		print("[solid] slab %s  size %s  top %.3f (%.3f above the ground)" % [mi.get_path() if mi.is_inside_tree() else NodePath(mi.name), bm.size * sc, top, lift])
		made += 1
	return made


## A round patch of ground drawn `y_off` above the terrain (see MapBuilder._disc) made solid.
static func disc(parent: Node3D, c: Vector2, radius: float, y_off: float, surface: String, segs: int = 40) -> void:
	var faces := PackedVector3Array()
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		for v: Vector2 in [c, c + Vector2(cos(a1), sin(a1)) * radius, c + Vector2(cos(a0), sin(a0)) * radius]:
			faces.append(Vector3(v.x, MapBuilder.height(v.x, v.y) + y_off, v.y))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface", surface)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
