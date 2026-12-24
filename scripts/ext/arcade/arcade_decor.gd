class_name ArcadeDecor
extends RefCounted
## The cosy inside of the Pixel Sleigh Arcade: patterned carpet, a lower ceiling, a prize counter with toy
## shelves, two claw machines, stools, warm pendant lamps, a Christmas garland and blade signs out front.
## Almost all solid bits go into a few vertex-coloured MultiMeshes (cheap to draw). Fixed seeds only.

const WARM := Color("#ffc27a")

var h: ArcadeHall
var _boxes: Array = []     # [Transform3D, Color]
var _balls: Array = []
var _cyls: Array = []
var _vc: Material
var claws: Array = []      # [claw Node3D, home Vector3, phase float]


static func build(hall: ArcadeHall) -> ArcadeDecor:
	var d := ArcadeDecor.new()
	d.h = hall
	var vm := (Toon.mat(Color.WHITE, 0.0) as Material).duplicate()
	if vm is ShaderMaterial:
		(vm as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
	d._vc = vm
	d._carpet()
	d._prizes()
	d._claw_machines()
	d._lamps()
	d._garland()
	d._blades()
	d._posters()
	d._corners()
	for c in hall.cabinets:
		var f := c.basis.z
		d._stool(c.position + Vector3(f.x, 0, f.z) * 0.95)
	d.flush()
	return d


# ---- collectors -------------------------------------------------------------------------------------
func box(size: Vector3, pos: Vector3, col: Color, yaw: float = 0.0) -> void:
	_boxes.append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos), col])


func ball(r: float, pos: Vector3, col: Color, squash: float = 1.0) -> void:
	_balls.append([Transform3D(Basis().scaled(Vector3(r, r * squash, r) * 2.0), pos), col])


func cyl(r: float, ht: float, pos: Vector3, col: Color) -> void:
	_cyls.append([Transform3D(Basis().scaled(Vector3(r * 2.0, ht, r * 2.0)), pos), col])


## A red bar stool in front of a machine.
func _stool(p: Vector3) -> void:
	cyl(0.2, 0.09, p + Vector3(0, 0.66, 0), Color("#c92f3c"))
	cyl(0.035, 0.6, p + Vector3(0, 0.36, 0), Color("#c9ccd6"))
	cyl(0.19, 0.03, p + Vector3(0, 0.08, 0), Color("#3a3f52"))


func flush() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 12
	cm.rings = 1
	for pair: Array in [[_boxes, bm, "DecorBoxes"], [_balls, sm, "DecorBalls"], [_cyls, cm, "DecorCyls"]]:
		var rows: Array = pair[0]
		if rows.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = pair[1]
		mm.instance_count = rows.size()
		for i in rows.size():
			mm.set_instance_transform(i, rows[i][0])
			mm.set_instance_color(i, (rows[i][1] as Color).srgb_to_linear())
		var mmi := MultiMeshInstance3D.new()
		mmi.name = String(pair[2])
		mmi.multimesh = mm
		mmi.material_override = _vc
		mmi.visibility_range_end = 70.0
		h.add_child(mmi)
		rows.clear()


func _light(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.omni_range = rng
	l.omni_attenuation = 1.1
	l.light_energy = energy
	l.light_color = col
	l.shadow_enabled = false
	l.position = pos
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 15.0
	h.add_child(l)


# ---- carpet: dark navy with scattered neon shapes (drawn into a small picture in code) ---------------
func _carpet() -> void:
	var w := 448
	var ht := 352
	var img := Image.create(w, ht, false, Image.FORMAT_RGB8)
	img.fill(Color("#1e1a44"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731
	var cols: Array[Color] = [Color("#e8579f"), Color("#38b9d9"), Color("#e2b23c"), Color("#4cc27e"), Color("#9671e0")]
	# faint diagonal stripes for a woven feel
	for i in range(-ht, w, 22):
		for k in ht:
			var x := i + k
			if x >= 0 and x < w:
				img.set_pixel(x, k, Color("#262052"))
	for n in 150:
		var c: Color = cols[rng.randi_range(0, cols.size() - 1)]
		var x := rng.randi_range(4, w - 24)
		var y := rng.randi_range(4, ht - 24)
		match n % 5:
			0:  # ring
				var r := rng.randi_range(4, 8)
				for yy in range(-r - 1, r + 2):
					for xx in range(-r - 1, r + 2):
						var dd := sqrt(float(xx * xx + yy * yy))
						if absf(dd - r) < 1.1:
							img.set_pixel(clampi(x + 10 + xx, 0, w - 1), clampi(y + 10 + yy, 0, ht - 1), c)
			1:  # zig-zag bolt
				for s in 4:
					img.fill_rect(Rect2i(x + s * 4, y + (s % 2) * 4, 5, 2), c)
					img.fill_rect(Rect2i(x + s * 4 + 3, y + mini(s % 2, 1) * 2, 2, 4), c)
			2:  # triangle
				for row in 8:
					img.fill_rect(Rect2i(x + 8 - row, y + row, row * 2 + 1, 1), c)
			3:  # little square outline
				img.fill_rect(Rect2i(x, y, 9, 2), c)
				img.fill_rect(Rect2i(x, y + 7, 9, 2), c)
				img.fill_rect(Rect2i(x, y, 2, 9), c)
				img.fill_rect(Rect2i(x + 7, y, 2, 9), c)
			_:  # plus / sparkle
				img.fill_rect(Rect2i(x + 3, y, 2, 8), c.lightened(0.2))
				img.fill_rect(Rect2i(x, y + 3, 8, 2), c.lightened(0.2))
	var tex := ImageTexture.create_from_image(img)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(ArcadeHall.X1 - ArcadeHall.X0 - 0.32, ArcadeHall.Z1 - ArcadeHall.Z0 - 0.32)
	mi.mesh = pm
	mi.material_override = Toon.tex_mat(tex, Color(0.92, 0.92, 0.96), 0.0)
	mi.position = Vector3((ArcadeHall.X0 + ArcadeHall.X1) * 0.5, 0.066, (ArcadeHall.Z0 + ArcadeHall.Z1) * 0.5)
	mi.visibility_range_end = 70.0
	h.add_child(mi)


# ---- prize counter (south-west corner, by the door) with shelves full of toys ------------------------
func _prizes() -> void:
	var x0 := ArcadeHall.X0 + 1.2
	var x1 := x0 + 4.6
	var mx := (x0 + x1) * 0.5
	var zw := ArcadeHall.Z0 + 0.17   # inner face of the south wall
	var wood := Color("#7b4a34")
	var cream := Color("#f3e9d2")
	# shelves on the wall
	var sz := zw + 0.25
	for x: float in [x0, x0 + 2.3, x1]:
		box(Vector3(0.08, 2.5, 0.48), Vector3(x, 1.25, sz), wood)
	for y: float in [0.35, 0.95, 1.55, 2.15]:
		box(Vector3(x1 - x0 + 0.08, 0.06, 0.48), Vector3(mx, y, sz), wood.lightened(0.12))
	box(Vector3(x1 - x0, 2.5, 0.04), Vector3(mx, 1.25, zw + 0.02), Color("#3c2a5c"))
	# toys on the shelves (fixed seed = same on every PC)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4411
	var toy_cols: Array[Color] = [Color("#e8323f"), Color("#3ddc84"), Color("#4ae0ff"), Color("#ffd24a"), Color("#ff8ad8"), Color("#b98cff"), Color("#ff9a3d")]
	for y: float in [0.38, 0.98, 1.58, 2.18]:
		var x := x0 + 0.28
		while x < x1 - 0.25:
			var c: Color = toy_cols[rng.randi_range(0, toy_cols.size() - 1)]
			var kind := rng.randi_range(0, 3)
			var z := sz + rng.randf_range(-0.06, 0.06)
			if kind == 0:   # teddy bear
				var fur := Color("#a8754a") if rng.randf() < 0.6 else Color("#efe6d6")
				ball(0.13, Vector3(x, y + 0.14, z), fur, 1.1)
				ball(0.1, Vector3(x, y + 0.36, z + 0.02), fur)
				ball(0.04, Vector3(x - 0.08, y + 0.44, z), fur)
				ball(0.04, Vector3(x + 0.08, y + 0.44, z), fur)
				ball(0.035, Vector3(x, y + 0.34, z + 0.11), fur.darkened(0.4))
				box(Vector3(0.16, 0.04, 0.04), Vector3(x, y + 0.27, z + 0.08), c)
				x += 0.34
			elif kind == 1:  # bouncy ball
				var r := rng.randf_range(0.08, 0.12)
				ball(r, Vector3(x, y + r + 0.01, z), c)
				x += r * 2.0 + 0.1
			elif kind == 2:  # boxed toy with a window
				var bw := rng.randf_range(0.18, 0.26)
				var bh := rng.randf_range(0.22, 0.4)
				box(Vector3(bw, bh, 0.16), Vector3(x, y + bh * 0.5 + 0.01, z), c)
				box(Vector3(bw * 0.7, bh * 0.5, 0.01), Vector3(x, y + bh * 0.55, z + 0.085), Color("#1d2450"))
				x += bw + 0.08
			else:   # rubber duck
				ball(0.09, Vector3(x, y + 0.08, z), Color("#ffd24a"), 0.8)
				ball(0.06, Vector3(x + 0.05, y + 0.19, z), Color("#ffd24a"))
				box(Vector3(0.06, 0.025, 0.04), Vector3(x + 0.12, y + 0.18, z), Color("#ff9a3d"))
				x += 0.28
	# a rug in front of the counter and a bench against the front wall
	var rz := zw + 3.2
	box(Vector3(3.8, 0.02, 1.7), Vector3(mx, 0.075, rz), Color("#c9a24a"))
	box(Vector3(3.6, 0.025, 1.5), Vector3(mx, 0.078, rz), Color("#8a2f3a"))
	box(Vector3(3.0, 0.03, 0.08), Vector3(mx, 0.08, rz - 0.5), Color("#e2b65a"))
	box(Vector3(3.0, 0.03, 0.08), Vector3(mx, 0.08, rz + 0.5), Color("#e2b65a"))
	var bx := ArcadeHall.X0 + 0.45
	var bz := ArcadeHall.Z0 + 3.2
	h._box(Vector3(0.45, 0.08, 1.5), Vector3(bx, 0.48, bz), Toon.mat(Color("#8c5b34"), 0.0), true)
	box(Vector3(0.08, 0.5, 1.5), Vector3(bx - 0.2, 0.78, bz), Color("#7b4a34"))
	for lz: float in [-0.62, 0.62]:
		box(Vector3(0.38, 0.42, 0.07), Vector3(bx, 0.24, bz + lz), Color("#3a2418"))
	ball(0.11, Vector3(bx + 0.02, 0.6, bz + 0.4), Color("#a8754a"), 1.1)
	ball(0.08, Vector3(bx + 0.02, 0.77, bz + 0.4), Color("#a8754a"))
	# the counter itself (solid)
	var cz := zw + 1.75
	h._box(Vector3(x1 - x0 + 0.2, 1.0, 0.6), Vector3(mx, 0.5, cz), Toon.mat(Color("#b3273a"), 0.0), true)
	box(Vector3(x1 - x0 + 0.36, 0.07, 0.76), Vector3(mx, 1.035, cz), cream)
	box(Vector3(x1 - x0 + 0.22, 0.06, 0.02), Vector3(mx, 0.85, cz + 0.31), Color("#ffd24a"))
	box(Vector3(x1 - x0 + 0.22, 0.06, 0.02), Vector3(mx, 0.15, cz + 0.31), Color("#ffd24a"))
	# glass case on the counter with small prizes, a till and a bell
	box(Vector3(1.2, 0.05, 0.5), Vector3(x0 + 1.0, 1.1, cz), Color("#cfe8f5"))
	for i in 6:
		ball(0.05, Vector3(x0 + 0.6 + i * 0.16, 1.18, cz - 0.05 + (i % 2) * 0.1), toy_cols[i % toy_cols.size()])
	box(Vector3(0.36, 0.22, 0.3), Vector3(x1 - 0.7, 1.18, cz), Color("#3a3f52"))
	box(Vector3(0.3, 0.1, 0.02), Vector3(x1 - 0.7, 1.24, cz + 0.16), Color("#7fe0a6"))
	ball(0.06, Vector3(x1 - 0.2, 1.11, cz + 0.1), Color("#ffd24a"), 0.7)
	# lit sign over the shelves
	h._box(Vector3(2.6, 0.42, 0.06), Vector3(mx, 2.77, zw + 0.06), Toon.mat(Color("#141a33"), 0.0))
	h._box(Vector3(2.7, 0.05, 0.08), Vector3(mx, 3.0, zw + 0.07), Toon.mat(Color("#ffd24a"), 0.0, 1.6), false, 60.0)
	h._box(Vector3(2.7, 0.05, 0.08), Vector3(mx, 2.54, zw + 0.07), Toon.mat(Color("#ffd24a"), 0.0, 1.6), false, 60.0)
	h._label("PRIZE COUNTER", Vector3(mx, 2.77, zw + 0.11), 0.0, 64, 0.0042, Color("#ffd86b"))


# ---- two claw machines on the south wall (props: the claws drift around on their own) ---------------
func _claw_machines() -> void:
	var zw := ArcadeHall.Z0 + 0.17
	var specs := [[ArcadeHall.X1 - 5.6, Color("#2a7bd6"), "MITTEN GRAB"], [ArcadeHall.X1 - 4.2, Color("#d6457a"), "PLUSH PICKER"]]
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.9, 1.0, 0.16)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var plush: Array[Color] = [Color("#ff8ad8"), Color("#4ae0ff"), Color("#ffd24a"), Color("#3ddc84"), Color("#ff9a3d"), Color("#f4fbff"), Color("#b98cff")]
	for s: Array in specs:
		var x: float = s[0]
		var col: Color = s[1]
		var z := zw + 0.75
		box(Vector3(1.1, 0.9, 1.1), Vector3(x, 0.45, z), col)
		box(Vector3(1.14, 0.08, 1.14), Vector3(x, 0.92, z), Color("#f3e9d2"))
		box(Vector3(0.5, 0.06, 0.24), Vector3(x + 0.2, 0.86, z + 0.62), Color("#14161f"))
		ball(0.05, Vector3(x + 0.08, 0.96, z + 0.62), Color("#e8323f"))
		cyl(0.012, 0.08, Vector3(x + 0.08, 0.91, z + 0.62), Color("#c9ccd6"))
		box(Vector3(0.28, 0.22, 0.02), Vector3(x - 0.3, 0.5, z + 0.56), Color("#14161f"))
		# corner posts + roof box
		for cx2: float in [-0.53, 0.53]:
			for cz2: float in [-0.53, 0.53]:
				box(Vector3(0.05, 1.15, 0.05), Vector3(x + cx2, 1.5, z + cz2), Color("#f3e9d2"))
		box(Vector3(1.14, 0.36, 1.14), Vector3(x, 2.25, z), col.darkened(0.2))
		h._box(Vector3(1.0, 0.24, 0.03), Vector3(x, 2.25, z + 0.58), Toon.mat(col.lightened(0.35), 0.0, 1.4), false, 60.0)
		h._label(String(s[2]), Vector3(x, 2.25, z + 0.6), 0.0, 40, 0.0035, Color("#10142e"))
		# plush heap inside
		for i in 26:
			var px := x + rng.randf_range(-0.42, 0.42)
			var pz := z + rng.randf_range(-0.42, 0.42)
			ball(rng.randf_range(0.07, 0.11), Vector3(px, 1.02 + rng.randf_range(0.0, 0.12), pz), plush[rng.randi_range(0, plush.size() - 1)])
		# glass
		var g := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(1.06, 1.12, 1.06)
		g.mesh = gm
		g.material_override = glass
		g.position = Vector3(x, 1.5, z)
		g.visibility_range_end = 50.0
		h.add_child(g)
		# the claw on its cable (moves in ArcadeHall._process)
		var claw := Node3D.new()
		claw.position = Vector3(x, 1.95, z)
		h.add_child(claw)
		var steel := Toon.mat(Color("#c9ccd6"), 0.0)
		var cable := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(0.015, 0.3, 0.015)
		cable.mesh = cbm
		cable.material_override = steel
		cable.position = Vector3(0, -0.15, 0)
		claw.add_child(cable)
		var hub := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.05
		hm.bottom_radius = 0.07
		hm.height = 0.08
		hm.radial_segments = 8
		hub.mesh = hm
		hub.material_override = steel
		hub.position = Vector3(0, -0.32, 0)
		claw.add_child(hub)
		for k in 3:
			var prong := MeshInstance3D.new()
			var pbm := BoxMesh.new()
			pbm.size = Vector3(0.02, 0.14, 0.02)
			prong.mesh = pbm
			prong.material_override = steel
			var a := k * TAU / 3.0
			prong.position = Vector3(cos(a) * 0.06, -0.41, sin(a) * 0.06)
			prong.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
			claw.add_child(prong)
		claws.append([claw, claw.position, rng.randf_range(0.0, TAU)])
	# a little neon line over the pair
	h._label("WIN A PLUSH!", Vector3(ArcadeHall.X1 - 4.9, 2.8, zw + 0.06), 0.0, 64, 0.0042, Color("#ff9be2"))


func animate(t: float) -> void:
	for c: Array in claws:
		var n := c[0] as Node3D
		var home: Vector3 = c[1]
		var ph: float = c[2]
		n.position = home + Vector3(sin(t * 0.4 + ph) * 0.32, -absf(sin(t * 0.23 + ph)) * 0.25, cos(t * 0.31 + ph * 1.7) * 0.3)


# ---- warm pendant lamps over the play areas -----------------------------------------------------------
func _lamps() -> void:
	var cy := ArcadeHall.CEIL
	var spots := [Vector3(315.1, 0, 177.0), Vector3(ArcadeHall.X0 + 3.5, 0, ArcadeHall.Z0 + 2.4), Vector3(315.2, 0, ArcadeHall.Z1 - 2.0), Vector3(ArcadeHall.X1 - 1.9, 0, 172.4), Vector3(ArcadeHall.X1 - 4.9, 0, ArcadeHall.Z0 + 2.2)]
	var shade := Color("#1f5a45")
	for p: Vector3 in spots:
		box(Vector3(0.02, 0.55, 0.02), Vector3(p.x, cy - 0.28, p.z), Color("#14161f"))
		var sh := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.1
		cm.bottom_radius = 0.3
		cm.height = 0.24
		cm.radial_segments = 14
		cm.rings = 1
		sh.mesh = cm
		sh.material_override = Toon.mat(shade, 0.0)
		sh.position = Vector3(p.x, cy - 0.66, p.z)
		sh.visibility_range_end = 70.0
		h.add_child(sh)
		var bulb := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.09
		bm.height = 0.18
		bm.radial_segments = 8
		bm.rings = 4
		bulb.mesh = bm
		bulb.material_override = Toon.mat(WARM, 0.0, 2.2)
		bulb.position = Vector3(p.x, cy - 0.8, p.z)
		bulb.visibility_range_end = 70.0
		h.add_child(bulb)
		_light(Vector3(p.x, cy - 1.0, p.z), WARM, 1.35, 5.5)
		_pool(Vector3(p.x, 0.075, p.z), 2.6)


## A soft warm pool of light on the carpet under a lamp (so the hall is not evenly lit).
func _pool(p: Vector3, size: float) -> void:
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.72, 0.4, 0.42))
	gr.set_color(1, Color(1.0, 0.72, 0.4, 0.0))
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	mi.material_override = m
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 50.0
	h.add_child(mi)


# ---- Christmas garland swagged along the top of three walls, with coloured bulbs ----------------------
func _garland() -> void:
	var y := ArcadeHall.CEIL - 0.12
	var cz := (ArcadeHall.Z0 + ArcadeHall.Z1) * 0.5
	var runs := [
		[Vector3(ArcadeHall.X0 + 0.4, y, ArcadeHall.Z1 - 0.26), Vector3(ArcadeHall.X1 - 0.4, y, ArcadeHall.Z1 - 0.26)],
		[Vector3(ArcadeHall.X0 + 0.4, y, ArcadeHall.Z0 + 0.26), Vector3(ArcadeHall.X1 - 0.4, y, ArcadeHall.Z0 + 0.26)],
		[Vector3(ArcadeHall.X1 - 0.26, y, ArcadeHall.Z0 + 0.4), Vector3(ArcadeHall.X1 - 0.26, y, cz - 1.95)],
		[Vector3(ArcadeHall.X1 - 0.26, y, cz + 1.95), Vector3(ArcadeHall.X1 - 0.26, y, ArcadeHall.Z1 - 0.4)],
	]
	var greens: Array[Color] = [Color("#2f8f5b"), Color("#246f47"), Color("#3aa36a")]
	var bulbs: Array = [[], [], []]
	var n := 0
	for r: Array in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var swags := maxi(1, int(round(a.distance_to(b) / 2.2)))
		for s in swags:
			var p0 := a.lerp(b, float(s) / swags)
			var p1 := a.lerp(b, float(s + 1) / swags)
			var steps := int(p0.distance_to(p1) / 0.1)
			for i in steps + 1:
				var t := float(i) / steps
				var p := p0.lerp(p1, t) + Vector3(0, -sin(t * PI) * 0.25, 0)
				ball(0.09, p, greens[(i + s) % greens.size()])
				if i % 5 == 2:
					bulbs[n % 3].append(p + Vector3(0, -0.08, 0))
					n += 1
			# a red bow where two swags meet
			box(Vector3(0.18, 0.12, 0.06), p0 + Vector3(0, 0.02, 0), Color("#c92f3c"))
			ball(0.05, p0 + Vector3(0, 0.02, 0), Color("#e8323f"))
	var cols := [Color("#ff4d5e"), Color("#ffd24a"), Color("#4ae0ff")]
	for k in 3:
		h._bulbs(bulbs[k], cols[k])


# ---- framed posters of made-up games on the walls --------------------------------------------------
func _posters() -> void:
	var zs := ArcadeHall.Z0 + 0.2
	var zn := ArcadeHall.Z1 - 0.2
	var xw := ArcadeHall.X0 + 0.2
	var xe := ArcadeHall.X1 - 0.2
	# [centre, yaw (front of the poster), title, colour]
	var list := [
		[Vector3(314.2, 1.95, zs), 0.0, "SNOWBALL\nSKIES", Color("#3f6fb0")],
		[Vector3(316.3, 1.95, zs), 0.0, "COCOA\nCOMET", Color("#8a4a3a")],
		[Vector3(310.4, 1.95, zn), PI, "REINDEER\nROCKET", Color("#3f8a5c")],
		[Vector3(xw, 1.95, 171.0), PI * 0.5, "FROSTY\nFORT", Color("#6a3fa0")],
		[Vector3(xe, 1.95, 169.9), -PI * 0.5, "PENGUIN\nPOST", Color("#2a7b8a")],
		[Vector3(xe, 1.95, 180.1), -PI * 0.5, "GIFT\nGOBLIN", Color("#a8443a")],
	]
	for p: Array in list:
		var c: Vector3 = p[0]
		var yaw: float = p[1]
		var col: Color = p[3]
		var f := Vector3(sin(yaw), 0, cos(yaw))
		box(Vector3(0.95, 1.25, 0.05), c, Color("#c9a24a"), yaw)
		box(Vector3(0.82, 1.12, 0.03), c + f * 0.02, col.darkened(0.15), yaw)
		var side := Vector3(cos(yaw), 0, -sin(yaw))
		# a few "pixel art" blocks and a star on each poster
		for k in 5:
			box(Vector3(0.1, 0.1, 0.02), c + f * 0.04 + side * (-0.24 + k * 0.12) + Vector3(0, -0.3 + (k % 2) * 0.1, 0), col.lightened(0.45), yaw)
		box(Vector3(0.12, 0.12, 0.02), c + f * 0.04 + side * 0.22 + Vector3(0, 0.12, 0), Color("#ffd24a"), yaw)
		var l := h._label(String(p[2]), c + f * 0.05 + Vector3(0, 0.3, 0), yaw, 44, 0.0034, Color("#f3e9d2"))
		l.visibility_range_end = 40.0


# ---- the corners: a change machine and a cocoa vending machine -------------------------------------
func _corners() -> void:
	# change machine in the north-east corner (coins for the cabinets)
	var cx := ArcadeHall.X1 - 0.6
	var cz := ArcadeHall.Z1 - 0.6
	h._box(Vector3(0.75, 1.8, 0.6), Vector3(cx, 0.96, cz), Toon.mat(Color("#3a3f52"), 0.0), true)
	box(Vector3(0.6, 0.35, 0.02), Vector3(cx, 1.5, cz - 0.31), Color("#14161f"))
	h._box(Vector3(0.5, 0.22, 0.02), Vector3(cx, 1.5, cz - 0.325), Toon.mat(Color("#76c2c9"), 0.0, 1.3), false, 50.0)
	h._label("CHANGE", Vector3(cx, 1.5, cz - 0.34), PI, 40, 0.0034, Color("#10142e"))
	box(Vector3(0.12, 0.2, 0.02), Vector3(cx - 0.15, 1.05, cz - 0.31), Color("#c9ccd6"))
	box(Vector3(0.3, 0.12, 0.08), Vector3(cx + 0.1, 0.55, cz - 0.32), Color("#14161f"))
	# cocoa machine in the south-east corner
	var vx := ArcadeHall.X1 - 0.6
	var vz := ArcadeHall.Z0 + 0.7
	h._box(Vector3(0.6, 1.9, 0.9), Vector3(vx, 1.01, vz), Toon.mat(Color("#8a3b2e"), 0.0), true)
	h._box(Vector3(0.02, 1.1, 0.55), Vector3(vx - 0.31, 1.25, vz - 0.1), Toon.mat(Color("#ffc27a"), 0.0, 0.9), false, 50.0)
	for r in 4:
		for k in 3:
			ball(0.045, Vector3(vx - 0.33, 0.85 + r * 0.25, vz - 0.27 + k * 0.17), [Color("#f3e9d2"), Color("#e8323f"), Color("#3ddc84")][k])
	h._label("HOT\nCOCOA", Vector3(vx - 0.33, 1.95, vz), -PI * 0.5, 40, 0.0036, Color("#f3e9d2"))
	box(Vector3(0.04, 0.12, 0.3), Vector3(vx - 0.31, 0.35, vz), Color("#14161f"))


# ---- blade signs at both front corners: "ARCADE" read from up and down the avenue ---------------------
func _blades() -> void:
	var x := ArcadeHall.X0 - 1.05
	for side: float in [-1.0, 1.0]:
		var z := (ArcadeHall.Z0 + ArcadeHall.Z1) * 0.5 + side * ((ArcadeHall.Z1 - ArcadeHall.Z0) * 0.5 - 0.6)
		var y := 4.05
		box(Vector3(1.0, 0.08, 0.08), Vector3(ArcadeHall.X0 - 0.55, y + 1.45, z), Color("#f3e9d2"))
		box(Vector3(1.0, 0.08, 0.08), Vector3(ArcadeHall.X0 - 0.55, y - 1.45, z), Color("#f3e9d2"))
		h._box(Vector3(1.2, 2.9, 0.16), Vector3(x, y, z), Toon.mat(Color("#141a33"), 0.0), false, 220.0)
		var neon := Toon.mat(Color("#4ae0ff"), 0.0, 2.6)
		h._box(Vector3(1.3, 0.07, 0.2), Vector3(x, y + 1.48, z), neon, false, 220.0)
		h._box(Vector3(1.3, 0.07, 0.2), Vector3(x, y - 1.48, z), neon, false, 220.0)
		h._box(Vector3(0.07, 3.0, 0.2), Vector3(x - 0.63, y, z), neon, false, 220.0)
		h._box(Vector3(0.07, 3.0, 0.2), Vector3(x + 0.63, y, z), neon, false, 220.0)
		for face: float in [0.0, PI]:
			var l := h._label("A\nR\nC\nA\nD\nE", Vector3(x, y, z + (0.09 if face == 0.0 else -0.09)), face, 96, 0.0042, Color("#ffe08a"))
			l.line_spacing = -14.0
			l.outline_size = 10
			l.outline_modulate = Color("#ff5fae")
			l.visibility_range_end = 220.0
