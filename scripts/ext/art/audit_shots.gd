extends RefCounted
## Art seat: the audit picture tour (`--shot ext_art_audit`, host with --new --nosave).
## Photographs what a player looks at so it can be judged on contact sheets:
##   shots/full/art_models/<group>__<name>.png   every model alone on plain ground, in the game's light
##   shots/full/art_lineup_*.png                  our farm animals next to the pack animals, same scale
##   shots/full/art_fronts/*.png                  named places and street fronts from the road
##   shots/full/art_cars/*.png                    every car type: from the driver's seat and from outside
##   shots/full/art_icons_raw.png                 every item icon at real size
## Parts: `ext_art_audit_models`, `_lineup`, `_fronts`, `_cars`, `_icons` run one part only.
## tools/art_sheets.py turns the single pictures into labelled contact sheets.

const OUT := "res://shots/full/"
const STUDIO := Vector3(0.0, 600.0, 0.0)
const THUMB := 300


static func run(mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	for d: String in ["art_models", "art_fronts", "art_cars"]:
		DirAccess.make_dir_recursive_absolute(OUT + d)
	Game.minutes = 11.5 * 60.0
	main.ui.visible = false
	p.set_physics_process(false)
	var all := not (mode.contains("_models") or mode.contains("_lineup") or mode.contains("_fronts") or mode.contains("_cars") or mode.contains("_icons"))
	if all or mode.contains("_icons"):
		await _icons(main)
	if all or mode.contains("_models"):
		await _models(main)
	if all or mode.contains("_lineup"):
		await _lineup(main)
	if all or mode.contains("_cars"):
		await _cars(main, p)
	if all or mode.contains("_fronts"):
		await _fronts(main, p)
	print("[art] audit done")
	tree.quit()


# ------------------------------------------------------------------ helpers
static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func _glbs(dir: String, deep: bool = false) -> Array:
	var out: Array = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for f in da.get_files():
		if f.ends_with(".glb"):
			out.append(dir.path_join(f))
	if deep:
		for d in da.get_directories():
			out.append_array(_glbs(dir.path_join(d), true))
	out.sort()
	return out


static func _spread(list: Array, n: int) -> Array:
	if list.size() <= n:
		return list
	var out: Array = []
	for i in n:
		out.append(list[int(float(i) * float(list.size()) / float(n))])
	return out


static func _world_box(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var all: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		all.append(node)
	for n in all:
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var a := mi.global_transform * mi.mesh.get_aabb()
		out = a if first else out.merge(a)
		first = false
	for n in node.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := n as MultiMeshInstance3D
		if mm.multimesh == null or mm.multimesh.mesh == null:
			continue
		var a2 := mm.global_transform * mm.multimesh.mesh.get_aabb()
		out = a2 if first else out.merge(a2)
		first = false
	if first:
		return AABB(node.global_position - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 0.6, 0.6))
	return out


static func _studio(main: Node) -> Array:
	var root := Node3D.new()
	root.name = "ArtStudio"
	main.world.add_child(root)
	root.global_position = STUDIO
	var g := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(600.0, 0.2, 600.0)
	g.mesh = bm
	g.material_override = Toon.mat(Color("#cfc8b8"), 0.0)
	g.position = Vector3(0.0, -0.1, 0.0)
	root.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.far = 900.0
	root.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	return [root, cam]


static func _frame(cam: Camera3D, box: AABB, yaw_deg: float = 35.0, pitch_deg: float = 20.0, margin: float = 1.32) -> void:
	var c := box.get_center()
	var r := maxf(0.06, box.size.length() * 0.5)
	var d := r / sin(deg_to_rad(cam.fov * 0.5)) * margin
	var yaw := deg_to_rad(yaw_deg)
	var pit := deg_to_rad(pitch_deg)
	var dir := Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit))
	cam.global_position = c + dir * d
	cam.look_at(c, Vector3.UP)
	cam.near = clampf(d * 0.05, 0.02, 0.5)


static func _grab(main: Node, path: String, square: bool, out_w: int) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = main.get_viewport().get_texture().get_image()
	if square:
		var h := int(img.get_height() * 0.86)
		var x0 := (img.get_width() - h) / 2
		var y0 := (img.get_height() - h) / 2
		img = img.get_region(Rect2i(x0, y0, h, h))
		img.resize(out_w, out_w, Image.INTERPOLATE_LANCZOS)
	elif out_w > 0 and out_w < img.get_width():
		img.resize(out_w, int(round(float(out_w) * float(img.get_height()) / float(img.get_width()))), Image.INTERPOLATE_LANCZOS)
	img.save_png(path)


## Sets a model on the studio floor (its lowest point on the ground) and photographs it alone.
static func _one(main: Node, st: Array, node: Node3D, group: String, nm: String, box_fix: AABB = AABB(), wait_frames: int = 3) -> void:
	if node == null:
		print("[art] missing model: ", group, " ", nm)
		return
	var tree := main.get_tree()
	var root: Node3D = st[0]
	var cam: Camera3D = st[1]
	if node.get_parent() == null:
		root.add_child(node)
	var box := _world_box(node)
	if box_fix.size != Vector3.ZERO:
		box = AABB(root.global_position + box_fix.position, box_fix.size)
	else:
		node.global_position.y += root.global_position.y - box.position.y
		node.global_position.x += root.global_position.x - box.get_center().x
		node.global_position.z += root.global_position.z - box.get_center().z
		box = _world_box(node)
	_frame(cam, box)
	for i in wait_frames:
		await tree.process_frame
	await _grab(main, "%sart_models/%s__%s.png" % [OUT, group, nm], true, THUMB)
	var s := box.size
	print("[art] model %s %s size %.2f x %.2f x %.2f m" % [group, nm, s.x, s.y, s.z])
	root.remove_child(node)
	node.queue_free()


## One of our part-built animals put together the way Animal does it (body, head, legs, coat).
static func _animal(stem: String, scale: float) -> Node3D:
	var dir: String = Animal.DIR
	if not ResourceLoader.exists(dir + stem + "_body.glb"):
		return null
	var holder := Node3D.new()
	var s: Dictionary = Animal.sockets(stem)
	var body := Props.load_model(dir + stem + "_body.glb", scale, 0.0)
	if body:
		holder.add_child(body)
	var head := Props.load_model(dir + stem + "_head.glb", scale, 0.0)
	if head:
		head.position = _v3(s.get("head", [0, 0.5, 0.3])) * scale
		holder.add_child(head)
	for lp: Variant in s.get("legs", []):
		var lm := Props.load_model(dir + stem + "_leg.glb", scale, 0.0)
		if lm:
			lm.position = _v3(lp) * scale
			holder.add_child(lm)
	if s.has("coat") and ResourceLoader.exists(dir + stem + "_coat.glb"):
		var cm := Props.load_model(dir + stem + "_coat.glb", scale, 0.0)
		if cm:
			cm.position = _v3(s.get("coat")) * scale
			holder.add_child(cm)
	return holder


static func _animal_scale(t: String) -> float:
	var def: Dictionary = Defs.animal(t)
	return clampf(float(def.get("scale", def.get("size", 1.0))), 0.3, 3.0)


static func _pack_animal(parent: Node3D, id: String) -> HumanBody:
	var hb := HumanBody.new()
	parent.add_child(hb)
	hb.build({"char": id})
	return hb


static func _pack_box(id: String) -> AABB:
	var h := float(HumanBody.MODELS[id][3])
	var person := String(HumanBody.MODELS[id][1]) == "person"
	var ln := h * (0.5 if person else 1.25)
	return AABB(Vector3(-h * 0.3, 0.0, -ln * 0.5), Vector3(h * 0.6, h, ln))


# ------------------------------------------------------------------ every model alone
static func _models(main: Node) -> void:
	var tree := main.get_tree()
	var st := _studio(main)
	var root: Node3D = st[0]
	await tree.create_timer(0.5).timeout
	# our own animals (Blender scripts, parts moved by code)
	for t: String in ["chicken", "duck", "turkey", "pig", "goat", "sheep", "cow", "bear"]:
		await _one(main, st, _animal(t, _animal_scale(t) if t != "bear" else 1.0), "a_our_animals", t)
	for t2: String in ["chicken", "duck", "turkey", "pig", "goat", "sheep", "cow"]:
		await _one(main, st, _animal(t2 + "_baby", _animal_scale(t2)), "a_our_animals", t2 + "_baby")
	# the pack animals they must match
	for id: String in HumanBody.ANIMALS:
		var hb := _pack_animal(root, id)
		await tree.create_timer(0.25).timeout
		await _one(main, st, hb, "b_pack_animals", id, _pack_box(id), 4)
	# items, products, props, crops, vehicles, vehicle kits (all from our Blender scripts)
	for path: String in _glbs("res://assets/models/items"):
		if path.contains("_bite"):
			continue
		await _one(main, st, Props.load_model(path, 1.0, 0.0), "c_our_items", path.get_file().get_basename())
	for path2: String in _glbs("res://assets/models/products"):
		await _one(main, st, Props.load_model(path2, 1.0, 0.0), "c_our_products", path2.get_file().get_basename())
	for path3: String in _glbs("res://assets/models/props"):
		await _one(main, st, Props.load_model(path3, 1.0, 0.0), "d_our_props", path3.get_file().get_basename())
	for path4: String in _glbs("res://assets/models/crops"):
		await _one(main, st, Props.load_model(path4, 1.0, 0.0), "e_our_crops", path4.get_file().get_basename())
	for path5: String in _glbs("res://assets/models/trucks") + _glbs("res://assets/models/vehicles"):
		await _one(main, st, Props.load_model(path5, 1.0, 0.0), "f_our_vehicles", path5.get_file().get_basename())
	for path6: String in _glbs("res://assets/models/vehicle_kits"):
		var kn := path6.get_file().get_basename()
		if kn.begins_with("roof_snow_cap_") or (kn.begins_with("string_lights_roof_")):
			continue
		await _one(main, st, Props.load_model(path6, 1.0, 0.0), "f_our_carkits", kn)
	# the eight buildings of the build menu (boxes made in code)
	for sid: String in BuildDefs.STRUCT_ORDER:
		var holder := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = BuildStructs.mesh(sid, BuildStructs.frame_count(sid))
		mi.material_override = Props.vc_mat(0.0)
		holder.add_child(mi)
		var gm := BuildStructs.glass_mesh(sid)
		if gm != null:
			var gi := MeshInstance3D.new()
			gi.mesh = gm
			gi.material_override = Toon.glass_mat()
			holder.add_child(gi)
		await _one(main, st, holder, "g_our_structures", sid)
	# guns (code-made)
	for gid: String in GunDefs.LIST:
		await _one(main, st, GunModels.model(gid), "h_our_guns", gid)
	# pack samples for comparison
	for path7: String in _glbs("res://assets/models/cartoon/quaternius-farm-buildings", true):
		await _one(main, st, Props.load_model(path7, 1.0, 0.0), "p_pack_quaternius_farm", path7.get_file().get_basename())
	for pack: String in ["quaternius-extras", "kaykit-city-builder-bits", "kaykit-forest-nature", "kaykit-holiday-bits", "kaykit-resource-bits", "tinytreats-homely-house", "tinytreats-pretty-park", "polypizza-ccby"]:
		for path8: String in _spread(_glbs("res://assets/models/cartoon/" + pack, true), 8):
			await _one(main, st, Props.load_model(path8, 1.0, 0.0), "p_pack_" + pack.replace("-", "_"), path8.get_file().get_basename())
	for kp: String in ["car-kit", "city-kit-commercial", "city-kit-suburban", "holiday-kit", "nature-kit", "food-kit"]:
		var files: Array = []
		for f: String in _glbs("res://assets/models/kenney/" + kp, true):
			if not f.get_file().begins_with("debris"):
				files.append(f)
		for path9: String in _spread(files, 10):
			await _one(main, st, Props.load_model(path9, 1.0, 0.0), "q_pack_kenney_" + kp.replace("-", "_"), path9.get_file().get_basename())
	root.queue_free()
	print("[art] models done")


# ------------------------------------------------------------------ ours next to the pack, same scale
static func _lineup(main: Node) -> void:
	var tree := main.get_tree()
	var st := _studio(main)
	var root: Node3D = st[0]
	var cam: Camera3D = st[1]
	var rows := {
		"a": [["pack", "farmer"], ["pack", "cow"], ["ours", "cow"], ["ours", "goat"], ["pack", "deer"], ["pack", "donkey"]],
		"b": [["pack", "alpaca"], ["ours", "sheep"], ["ours", "pig"], ["pack", "shiba"], ["ours", "turkey"], ["ours", "chicken"], ["ours", "duck"]],
		"c": [["pack", "cow"], ["ours", "goat"], ["ours", "goat_baby"], ["pack", "deer"], ["ours", "sheep"], ["ours", "sheep_baby"]],
	}
	for key: String in rows:
		var made: Array = []
		var x := 0.0
		var top := 0.5
		for it: Array in rows[key]:
			var n: Node3D = null
			var w := 1.0
			if String(it[0]) == "pack":
				n = _pack_animal(root, String(it[1]))
				var pb := _pack_box(String(it[1]))
				w = maxf(pb.size.x, 0.6)
				top = maxf(top, pb.size.y)
			else:
				var stem := String(it[1])
				n = _animal(stem, _animal_scale(stem.trim_suffix("_baby")))
				if n == null:
					continue
				root.add_child(n)
				var sz := _v3(Animal.sockets(stem).get("size", [0.5, 0.6, 0.6]))
				w = maxf(sz.x, 0.5)
				top = maxf(top, sz.y)
			x += w * 0.5 + 0.35
			n.position = Vector3(x, 0.0, 0.0)
			x += w * 0.5 + 0.35
			made.append(n)
		await tree.create_timer(0.6).timeout
		var box := AABB(root.global_position + Vector3(0.0, 0.0, -1.0), Vector3(x, top, 2.0))
		for view: Array in [["34", 28.0, 9.0], ["side", 90.0, 4.0], ["front", 0.0, 6.0]]:
			# models face +Z: yaw 0 looks at their faces, yaw 90 at their side
			var c := box.get_center()
			var half_w := (x if float(view[1]) < 60.0 else 2.4) * 0.5 + 0.4
			var d := half_w / tan(deg_to_rad(cam.fov * 0.5) * 16.0 / 9.0 * 0.8)
			d = maxf(d, top * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) * 1.4)
			var yaw := deg_to_rad(float(view[1]))
			var pit := deg_to_rad(float(view[2]))
			cam.global_position = c + Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)) * d
			cam.look_at(c, Vector3.UP)
			for i in 3:
				await tree.process_frame
			await _grab(main, "%sart_lineup_%s_%s.png" % [OUT, key, String(view[0])], false, 0)
		for n2: Node3D in made:
			n2.queue_free()
		await tree.process_frame
	root.queue_free()
	print("[art] lineup done")


# ------------------------------------------------------------------ car interiors and outsides
static func _cars(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var cam := Camera3D.new()
	cam.near = 0.03
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var spot := Vector3(MapBuilder.MAIN_FROM + 60.0, 0.0, 0.0)
	spot.y = MapBuilder.height(spot.x, spot.z) + 0.5
	p.global_position = spot + Vector3(0.0, 0.0, 14.0)
	await tree.create_timer(1.0).timeout
	var i := 0
	for t: String in Defs.VEHICLES:
		var before: Array = tree.get_nodes_in_group("vehicles")
		var v: Variant = Game._add_vehicle(t, "#c0392b", spot, -PI * 0.5)
		if Net.is_online():
			Game._spawn_vehicle.rpc(v)
		Game.vehicles_changed.emit()
		await tree.create_timer(1.4).timeout
		var veh: Vehicle = null
		for n in tree.get_nodes_in_group("vehicles"):
			if not before.has(n) and n is Vehicle:
				veh = n as Vehicle
		if veh == null:
			print("[art] car did not appear: ", t)
			continue
		var seat := veh.seat_transform(0)
		var eye := seat.origin + seat.basis.y * 0.66 - seat.basis.z * 0.04
		cam.fov = 78.0
		cam.global_transform = Transform3D(seat.basis, eye)
		cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(-7.0))
		for k in 3:
			await tree.process_frame
		await _grab(main, "%sart_cars/%s_seat.png" % [OUT, t], false, 800)
		# from the passenger side, looking across at the wheel and the dashboard
		var seat2 := veh.seat_transform(1)
		cam.global_position = seat2.origin + seat2.basis.y * 0.7 + seat2.basis.z * 0.25
		cam.look_at(seat.origin + seat.basis.y * 0.45 - seat.basis.z * 0.55, Vector3.UP)
		for k2 in 3:
			await tree.process_frame
		await _grab(main, "%sart_cars/%s_dash.png" % [OUT, t], false, 800)
		var vb := veh.global_transform
		cam.fov = 45.0
		cam.global_position = vb.origin - vb.basis.z * 5.2 - vb.basis.x * 3.6 + Vector3(0.0, 2.0, 0.0)
		cam.look_at(vb.origin + Vector3(0.0, 0.7, 0.0), Vector3.UP)
		for k3 in 3:
			await tree.process_frame
		await _grab(main, "%sart_cars/%s_out.png" % [OUT, t], false, 800)
		print("[art] car ", t)
		veh.freeze = true
		veh.global_position = Vector3(float(i) * 12.0, 900.0, 600.0)
		i += 1
	cam.queue_free()
	print("[art] cars done")


# ------------------------------------------------------------------ signs and building fronts from the road
static func _road_dist(q: Vector2) -> float:
	var d := minf(MapBuilder._dist_loop(q), MapBuilder._dist_main(q))
	for sr: Variant in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			d = minf(d, MapBuilder._seg_dist(q, pts[i], pts[i + 1]))
	return d


static func _fronts(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var cam := Camera3D.new()
	cam.fov = 62.0
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var list: Array = []
	# the Old Town main street, both sides, every 26 m: what a player sees walking down it
	var sx := 112.0
	var si := 0
	while sx <= 246.0:
		list.append(["street_%02d_north" % si, Vector2(sx, -24.0), Vector2(sx, 3.0)])
		list.append(["street_%02d_south" % si, Vector2(sx, 24.0), Vector2(sx, -3.0)])
		sx += 26.0
		si += 1
	for row: Array in AdminDo.places():
		list.append([String(row[0]), row[1] as Vector2, null])
	var hi := 0
	for h: Vector3 in MapBuilder.GIFT_HOUSES:
		list.append(["house_%d" % hi, Vector2(h.x, h.z), null])
		hi += 1
	var fi := 0
	for f: Vector3 in MapDressing.FARMSTEADS:
		if fi < 4:
			list.append(["farmstead_%d" % fi, Vector2(f.x, f.z), null])
		fi += 1
	var n := 0
	for it: Array in list:
		var at: Vector2 = it[1]
		var from := Vector2.ZERO
		if it[2] is Vector2:
			from = it[2]
		else:
			var best := 1e9
			for r: float in [16.0, 22.0, 28.0]:
				for a in 16:
					var q := at + Vector2.from_angle(float(a) / 16.0 * TAU) * r
					var score := _road_dist(q) + r * 0.05
					if score < best:
						best = score
						from = q
		var cp := Vector3(from.x, MapBuilder.height(from.x, from.y) + 2.3, from.y)
		var tp := Vector3(at.x, MapBuilder.height(at.x, at.y) + 4.0, at.y)
		var back := (cp - tp).normalized()
		p.global_position = cp + Vector3(back.x, 0.0, back.z) * 4.0 - Vector3(0.0, 2.0, 0.0)
		cam.global_position = cp
		cam.look_at(tp, Vector3.UP)
		await tree.create_timer(0.45).timeout
		var nm := String(it[0]).to_lower().replace(" ", "_").replace("'", "").replace("&", "and").replace(".", "").replace("/", "_").replace(":", "").replace("(", "").replace(")", "")
		await _grab(main, "%sart_fronts/%02d_%s.png" % [OUT, n, nm], false, 800)
		print("[art] front %d %s at %s" % [n, nm, str(at)])
		n += 1
	cam.queue_free()
	print("[art] fronts done")


# ------------------------------------------------------------------ every item icon at real size
static func _icons(main: Node) -> void:
	var tree := main.get_tree()
	var layer := CanvasLayer.new()
	layer.layer = 120
	main.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("#fdf8ec")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var col := VBoxContainer.new()
	col.position = Vector2(24.0, 16.0)
	col.add_theme_constant_override("separation", 10)
	layer.add_child(col)
	var ink := Color("#3b2a20")
	var t1 := Label.new()
	t1.text = "All item icon doodles in the game (scripts/ui_icons.gd): 96 px for looking, then the real sizes 22 / 28 / 30 / 34 px"
	t1.add_theme_color_override("font_color", ink)
	t1.add_theme_font_size_override("font_size", 20)
	col.add_child(t1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 26)
	col.add_child(top)
	for kind: String in ["tool", "toy", "food", "drink", "seed", "ranch", "fish", "hands", "empty", "other"]:
		var v := VBoxContainer.new()
		v.add_child(ItemIcon.make(kind, 96.0))
		var h := HBoxContainer.new()
		for px: float in [22.0, 28.0, 30.0, 34.0]:
			h.add_child(ItemIcon.make(kind, px))
		v.add_child(h)
		var l := Label.new()
		l.text = kind
		l.add_theme_color_override("font_color", ink)
		l.add_theme_font_size_override("font_size", 18)
		v.add_child(l)
		top.add_child(v)
	var t2 := Label.new()
	t2.text = "Every item with the icon it gets in the backpack and the shops (30 px, as drawn in the game)"
	t2.add_theme_color_override("font_color", ink)
	t2.add_theme_font_size_override("font_size", 20)
	col.add_child(t2)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	col.add_child(grid)
	var count := 0
	var kinds := {}
	for item: String in Defs.ITEMS:
		var cell := HBoxContainer.new()
		cell.custom_minimum_size = Vector2(245.0, 32.0)
		var k := ItemIcon.icon_of(item)
		kinds[k] = int(kinds.get(k, 0)) + 1
		cell.add_child(ItemIcon.make(k, 30.0))
		var l2 := Label.new()
		l2.text = String((Defs.ITEMS[item] as Dictionary).get("name", item))
		l2.clip_text = true
		l2.custom_minimum_size = Vector2(205.0, 0.0)
		l2.add_theme_color_override("font_color", ink)
		l2.add_theme_font_size_override("font_size", 16)
		cell.add_child(l2)
		grid.add_child(cell)
		count += 1
	for i in 4:
		await tree.process_frame
	await _grab(main, OUT + "art_icons_raw.png", false, 0)
	print("[art] icons: %d items share %d doodles: %s" % [count, kinds.size(), str(kinds)])
	layer.queue_free()
	await tree.process_frame
