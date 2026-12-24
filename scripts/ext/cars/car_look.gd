class_name CarLook
extends RefCounted
## cars seat: close-up pictures of every vehicle a player can meet (glass, lamps, tyres), and the
## rule checks for the shared car glass. Pictures: `--shot ext_cars` (day + night close-ups),
## `--shot ext_cars_<type>[+<type>...]` (only those, e.g. ext_cars_bramble+traffic).

## Every vehicle type the player can drive or sit in, plus the two scenery / traffic car models.
const TRAFFIC_MODEL := "res://assets/models/cartoon/kaykit-city-builder-bits/car_sedan.glb"
const PARKED_MODEL := "sedan"   # Kenney car kit, used for the parked city cars


static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	if mode == "cars_test":
		var bad := selftest()
		print("[cars] selftest %s %s" % ["PASS" if bad.is_empty() else "FAIL", str(bad)])
		tree.quit()
		return
	main.ui.visible = false
	player.visible = false
	var only: PackedStringArray = []   # ext_cars_bramble+rallycar = only those
	if mode.length() > 5:
		only = mode.substr(5).split("+")
	var cam := Camera3D.new()
	cam.fov = 46
	cam.near = 0.05
	main.world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	var spot := player.global_position + Vector3(0, 0, -14)
	var types: Array = []
	for t in Defs.VEHICLES:
		types.append(String(t))
	types.append("traffic")
	types.append("parked")
	var who := 0
	for type: String in types:
		if not only.is_empty() and not only.has(type):
			continue
		var gy := MapBuilder.height(spot.x, spot.z)
		var xf := Transform3D(Basis(Vector3.UP, 0.4), Vector3(spot.x, gy + 0.6, spot.z))
		var car: Vehicle = null
		var prop: Node3D = null
		var holders: Array = []
		var rigs: Array = []
		var length := 4.0
		if type == "traffic" or type == "parked":
			if type == "traffic":
				prop = Props.load_model(TRAFFIC_MODEL, 4.0, 0.0)
			else:
				prop = Props.kenney("car-kit", PARKED_MODEL, Vehicle.MODEL_SCALE, 0.35)
			if prop == null:
				continue
			var holder := Node3D.new()
			main.world.add_child(holder)
			holder.global_transform = Transform3D(xf.basis, Vector3(spot.x, gy, spot.z))
			prop.rotation.y = PI
			holder.add_child(prop)
			prop = holder
		else:
			car = Vehicle.new()
			main.world.vehicles_root.add_child(car)
			car.setup("CarLook_" + type, type, Color.WHITE, xf, 1.0)
			length = maxf(car._length, 3.0)
			var seats: int = mini(int(Defs.VEHICLES[type].get("seats", 2)), 2)
			for i in seats:
				var a := Settings.random_appearance()
				a.char = HumanBody.PEOPLE[who % HumanBody.PEOPLE.size()]
				who += 1
				var h := Node3D.new()
				main.world.add_child(h)
				var r := CharacterRig.new()
				r.rotation.y = PI
				h.add_child(r)
				r.build(a)
				r.seat_type = type
				holders.append(h)
				rigs.append(r)
		# settle (vehicles drop onto their wheels), then freeze so every picture is still
		Game.minutes = 11.5 * 60.0
		var t := 0.0
		while t < 1.6:
			await tree.physics_frame
			var d := main.get_physics_process_delta_time()
			t += d
			if car:
				if t > 1.2:
					car.freeze = true
				for i in rigs.size():
					(holders[i] as Node3D).global_transform = car.seat_transform(i)
					(rigs[i] as CharacterRig).animate(d, Vector3.ZERO, true, "drive" if i == 0 else "sit")
		var cx: Transform3D = car.global_transform if car else prop.global_transform
		var look := cx * Vector3(0, 1.0, 0)
		var far := maxf(length * 0.85, 3.4)
		var views := [["q", cx * Vector3(-far * 0.82, 1.55, -far * 0.62)], ["side", cx * Vector3(-far, 1.3, 0.2)], ["rear", cx * Vector3(far * 0.55, 1.7, far * 0.9)]]
		for v in views:
			cam.global_position = v[1]
			cam.look_at(look, Vector3.UP)
			await _frames(2)
			main._save_shot("%s_day_%s" % [type, v[0]])
		# tuning-garage repaint: glass, tyres and lamps must keep their own colours
		if car:
			print("[cars] paint %s: %s" % [type, ", ".join(paint_report(car))])
			car.set_paint(Color(TuningExt.PALETTE[9]))
			for v in [views[0], views[2]]:
				cam.global_position = v[1]
				cam.look_at(look, Vector3.UP)
				await _frames(2)
				main._save_shot("%s_paint_%s" % [type, v[0]])
		# first person from the driver seat: the glass must be clear from inside
		if car and not rigs.is_empty():
			(rigs[0] as CharacterRig).set_first_person(true)
			cam.global_position = (rigs[0] as CharacterRig).eye_position()
			cam.global_basis = car.seat_transform(0).basis * Basis(Vector3.RIGHT, -0.12)
			await _frames(2)
			main._save_shot("%s_day_fp" % type)
			(rigs[0] as CharacterRig).set_first_person(false)
		# night: lights on and braking
		Game.minutes = 22.5 * 60.0
		if car:
			car.lights_on = true
			car.lamp_bits = 3
		await _frames(12)
		for v in [views[0], views[2]]:
			cam.global_position = v[1]
			cam.look_at(look, Vector3.UP)
			await _frames(3)
			main._save_shot("%s_night_%s" % [type, v[0]])
		for h in holders:
			(h as Node).queue_free()
		if car:
			car.queue_free()
		if prop:
			prop.queue_free()
		await tree.process_frame
	Game.minutes = 11.5 * 60.0
	main.get_tree().quit()


## Rule checks (array of failure texts, empty = pass). The lead wires this into tests/test_runner.gd.
static func selftest() -> Array:
	var bad: Array = []
	var g := Toon.glass_mat()
	if not (g is ShaderMaterial) or (g as ShaderMaterial).shader == null:
		bad.append("car glass is not the toon glass shader")
	elif not (g as ShaderMaterial).shader.resource_path.ends_with("car_glass.gdshader"):
		bad.append("car glass uses the wrong shader")
	if Toon.glass_mat() != g:
		bad.append("car glass is not one shared material")
	if Vehicle.glass_material() != g or VehicleExtras.glass_material() != g:
		bad.append("not every vehicle uses Toon.glass_mat()")
	if g is ShaderMaterial:
		var sh := (g as ShaderMaterial).shader
		var names: Array = []
		for u in sh.get_shader_uniform_list():
			names.append(String(u.name))
		for want in ["tint", "alpha_face", "alpha_edge"]:
			if not names.has(want):
				bad.append("glass shader lost uniform %s" % want)
		var a := float((g as ShaderMaterial).get_shader_parameter("alpha_face")) if (g as ShaderMaterial).get_shader_parameter("alpha_face") != null else 0.7
		if a < 0.5 or a > 0.9:
			bad.append("glass straight-on opacity %.2f: below 0.5 reads as a hole, above 0.9 hides the driver" % a)
	if not VehicleExtras.GLASS_NAMES.has("glass"):
		bad.append("project-made models lost their glass slot")
	# the repaint test itself: tail red is hit by a red factory paint, never by a blue one
	if not paint_hits(Color("#d03a2c"), Color("#e74e3e")) or paint_hits(Color("#2f6fb0"), Color("#e74e3e")):
		bad.append("paint_hits does not follow the toon shader")
	return bad


## What a repaint would also recolour on this car (palette-textured car-kit bodies swap every texel whose
## hue is close to the factory paint, like shaders/toon/toon.gdshader does): glass, head- and tail-lamp
## swatches. Project-made models only repaint the surface called "paint", so they are always fine.
static func paint_report(car: Vehicle) -> Array:
	var out: Array = []
	if car._paint_from.a <= 0.0:
		return ["own paint surface only"]
	var body := car._paint_meshes[0] as MeshInstance3D if not car._paint_meshes.is_empty() else null
	var mat := body.get_surface_override_material(0) as ShaderMaterial if body else null
	var tex := mat.get_shader_parameter("albedo_tex") as Texture2D if mat else null
	if tex == null:
		return ["no texture"]
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	for e in [["glass", Vehicle.GLASS_UV], ["headlamp", Vehicle.LAMP_HEAD_UV], ["taillamp", Vehicle.LAMP_TAIL_UV]]:
		var r: Rect2 = e[1]
		var c := r.get_center()
		var col := img.get_pixel(clampi(int(c.x * img.get_width()), 0, img.get_width() - 1), clampi(int(c.y * img.get_height()), 0, img.get_height() - 1))
		out.append("%s %s" % [e[0], "REPAINTED" if paint_hits(car._paint_from, col) else "kept"])
	return out


## Same test as the toon shader paint swap at the tuning tolerance (0.13).
static func paint_hits(from: Color, col: Color) -> bool:
	var dh := absf(col.h - from.h)
	dh = minf(dh, 1.0 - dh)
	return dh < 0.13 * 0.35 and col.s > 0.22


static func _frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
