extends RefCounted
## Winter seat tool: prints a coarse map of what stands where (10 m cells), to find free ground.
## `--shot ext_winter_scan`. Legend: R road, B collider (building, fence, prop), t tree/multimesh, F flat zone
## of another place, ~ lake rect of this seat, . free.

const CELL := 5.0
const X0 := -420.0
const Z0 := 270.0
const NX := 60
const NZ := 36


static func scan(world: Node) -> void:
	var n := NX
	var grid: Array = []
	for i in NX * NZ:
		grid.append(".")
	for r: Variant in MapBuilder.EXTRA_FLAT + Ext.flat_rects() + [MapBuilder.RANCH, MapBuilder.TOWN]:
		_rect(grid, n, r as Rect2, "F")
	for fs: Vector3 in MapDressing.FARMSTEADS:
		_rect(grid, n, Rect2(fs.x - 30.0, fs.z - 30.0, 60.0, 60.0), "F")
	var stack: Array = [world]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is MultiMeshInstance3D:
			var mmi := nd as MultiMeshInstance3D
			if mmi.multimesh == null or not mmi.is_inside_tree():
				continue
			var g := mmi.global_transform
			for k in mmi.multimesh.instance_count:
				_put(grid, n, g * mmi.multimesh.get_instance_transform(k).origin, "t")
		elif nd is CollisionShape3D:
			var cs := nd as CollisionShape3D
			if cs.shape is HeightMapShape3D or cs.shape is ConcavePolygonShape3D or cs.shape is WorldBoundaryShape3D:
				continue
			if not cs.is_inside_tree():
				continue
			_put(grid, n, cs.global_position, "B")
	for sr: Array in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var steps := int(a.distance_to(b) / 3.0) + 1
			for s in steps + 1:
				var q := a.lerp(b, float(s) / float(steps))
				_put(grid, n, Vector3(q.x, 0, q.y), "R")
	print("[winter] SCAN x from %d, z from %d, %d m cells" % [X0, Z0, CELL])
	for iz in NZ:
		var line := "%5d " % int(Z0 + iz * CELL)
		var hl := "  h "
		for ix in NX:
			line += str(grid[iz * n + ix])
			var h := MapBuilder.height(X0 + ix * CELL + 2.5, Z0 + iz * CELL + 2.5)
			hl += str(clampi(int(h / 3.0), 0, 9))
		print("[winter] ", line, hl)


static func _put(grid: Array, n: int, p: Vector3, c: String) -> void:
	var ix := int(floor((p.x - X0) / CELL))
	var iz := int(floor((p.z - Z0) / CELL))
	if ix < 0 or iz < 0 or ix >= NX or iz >= NZ:
		return
	var cur: String = grid[iz * n + ix]
	var rank := {".": 0, "F": 1, "t": 2, "B": 3, "R": 4}
	if int(rank.get(c, 0)) >= int(rank.get(cur, 0)):
		grid[iz * n + ix] = c


static func _rect(grid: Array, n: int, r: Rect2, c: String) -> void:
	var x := r.position.x + CELL * 0.5
	while x < r.end.x:
		var z := r.position.y + CELL * 0.5
		while z < r.end.y:
			_put(grid, n, Vector3(x, 0, z), c)
			z += CELL
		x += CELL
