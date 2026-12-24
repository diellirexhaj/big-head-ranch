class_name StartWorld
extends Node3D
## Start seat: the node in the world. Draws the run-down ranch from StartExt's state (broken and mended models
## of the art package, a plain stand-in box where a model is not there yet), holds the E prompts of the start
## (coffee tin, toolbox, repairs, stove, Grandpa's bed, saw bench, fuel can at the pickup) and plays the
## knocks, sawdust and jingles when the state moves on. Nothing runs per frame except while you saw.

var _shown: Dictionary = {}       # slot -> model name on screen
var _nodes: Dictionary = {}       # slot -> Node3D
var _work: Dictionary = {}        # repair id -> blows last drawn
var _done: Dictionary = {}        # repair id -> true, last drawn
var _saw_n := -1
var _swing_t := 0.0
var _sawing := false
var _saw_next := 0.0
var _fire: OmniLight3D = null
var _truck_it: Interactable = null
var _truck_tries := 0


func _ready() -> void:
	StartExt.world = self
	StartExt.ensure_kinds()
	_put_spots()
	_make_prompts()
	Game.ext_changed.connect(_on_ext)
	Game.state_loaded.connect(refresh)
	Game.vehicles_changed.connect(_attach_truck, CONNECT_DEFERRED)   # (after the world has made the car)
	set_process(false)
	refresh()
	get_tree().create_timer(1.0).timeout.connect(_attach_truck)
	get_tree().create_timer(0.5).timeout.connect(refresh)   # (the world builds its porch bed after the seats)


func _exit_tree() -> void:
	if StartExt.world == self:
		StartExt.world = null


func _on_ext(seat: String) -> void:
	if seat == "start":
		refresh()


## The story's arrows point at the things of the start: the spots inside the models, worked out from where
## each model stands (the same on every PC).
func _put_spots() -> void:
	for k: String in StartDefs.CABIN:
		if Spots.IDS.has(k):
			Spots.put(k, StartExt.point("cabin", StartDefs.CABIN[k]))
	Spots.put("barn_site", StartExt.point("barn", StartDefs.BARN.barn_site))
	Spots.put("barn_stall_3", StartExt.point("barn", StartDefs.BARN.barn_stall_3))
	for k: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3", "coop_site"]:
		Spots.put(k, StartExt.point("coop", StartDefs.COOP[k]))
	Spots.put("saw_bench", StartExt.xform("saw").origin)
	Spots.put("mailbox", StartExt.xform("mailbox").origin)
	if StartExt.on:   # the arrows to the feed sack and fuel can, and to the logs, point where they lie
		Spots.put("shed", StartExt.xform("shed").origin)
		Spots.put("woodpile", StartExt.woodpile_pos())


# ------------------------------------------------------------------ models
func refresh() -> void:
	if not StartExt.on:
		return
	_put_spots()
	_strip_finished()
	_coop_hook()
	var roof := StartExt.is_done("cabin_roof")
	var door := StartExt.is_done("cabin_door")
	var cx := StartExt.xform("cabin")
	if roof and door:
		_show("cabin", "cabin_mended", cx)
		_show("patch1", "", cx)
		_show("patch2", "", cx)
		_show("door", "", cx)
	else:
		_show("cabin", "cabin_broken", cx)
		var rw := int(StartExt.work.get("cabin_roof", 0))
		_show("patch1", "cabin_patch_roof_1" if roof or rw * 2 >= int(StartDefs.repair("cabin_roof").work) else "", cx)
		_show("patch2", "cabin_patch_roof_2" if roof else "", cx)
		_show("door", "cabin_door" if door else "", cx)
		var old := (_nodes.get("cabin") as Node3D).find_child("door_old", true, false) as Node3D if _nodes.has("cabin") else null
		if old:
			old.visible = not door
	_ladder(not roof)
	_shelf()
	_show("bed", "furn_single_bed", Transform3D(cx.basis, StartExt.point("cabin", StartDefs.CABIN.cabin_bed)))
	_show("tin", "" if StartExt.took.has("coffee_tin") else "coffee_tin", Transform3D(cx.basis, cx * (StartDefs.CABIN.cabin_shelf + Vector3(0.15, StartDefs.SHELF_TOP, -0.12))))
	_show("toolbox", "toolbox_chest", Transform3D(cx.basis * Basis(Vector3.UP, -PI * 0.5), StartExt.point("cabin", StartDefs.CABIN.toolbox)))
	var lid := (_nodes.get("toolbox") as Node3D).find_child("lid", true, false) as Node3D if _nodes.has("toolbox") else null
	if lid:
		lid.rotation.x = -1.9 if StartExt.took.has("toolbox") else 0.0
	# the barn: rubble, then frame, walls, roof
	var stage := 3 if StartExt.is_done("barn_roof") else (2 if StartExt.is_done("barn_walls") else (1 if StartExt.is_done("barn_frame") else 0))
	_show("barn", ["barn_stage0_rubble", "barn_stage1_frame", "barn_stage2_walls", "barn_stage3_roof"][stage], StartExt.xform("barn"))
	if stage == 3 and get_node_or_null("BarnLamp") == null:
		var lamp := Node3D.new()
		lamp.name = "BarnLamp"
		add_child(lamp)
		MapBuilder._night_light(lamp, StartExt.point("barn", Vector3(0, 4.4, 8.6)), Color(1.0, 0.76, 0.46), 0.9, 12.0)
	# the coop and its three fence gaps
	var ox := StartExt.xform("coop")
	var gaps := 0
	for g: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3"]:
		gaps += 1 if StartExt.is_done(g) else 0
	_show("coop", "coop_mended" if gaps == 3 else "coop_broken", ox)
	for g: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3"]:
		var turn := 0.0 if g == "coop_gap_1" else PI * 0.5
		_show(g, "coop_fence_patch" if StartExt.is_done(g) and gaps < 3 else "", Transform3D(ox.basis * Basis(Vector3.UP, turn), StartExt.point("coop", StartDefs.COOP[g])))
	_show("mailbox", "mailbox_standing" if StartExt.is_done("mailbox") else "mailbox_fallen", StartExt.xform("mailbox"))
	_show("gate", "gate_arch_straight" if StartExt.is_done("gate") else "gate_arch_leaning", StartExt.xform("gate"))
	_show("saw", "saw_bench", StartExt.xform("saw"))
	_show("well", "well" if StartExt.is_done("well_winch") else "well_broken", StartExt.xform("well"))
	var saw := _nodes.get("saw") as Node3D
	if saw:
		var lg := saw.find_child("log", true, false) as Node3D
		if lg:
			lg.visible = StartExt.saw_log
		var sw := saw.find_child("saw", true, false) as Node3D
		if sw:
			if not sw.has_meta("z0"):
				sw.set_meta("z0", sw.position.z)
			sw.position.z = float(sw.get_meta("z0")) + (0.18 if StartExt.saw_n % 2 == 1 else 0.0)
	_fire_light()
	_brambles()
	_effects()
	_attach_truck()


func _show(slot: String, model: String, xf: Transform3D) -> void:
	if String(_shown.get(slot, "-")) == model:
		if _nodes.has(slot):
			(_nodes[slot] as Node3D).global_transform = xf
			_rescale(_nodes[slot] as Node3D, model)
		return
	if _nodes.has(slot):
		(_nodes[slot] as Node).queue_free()
		_nodes.erase(slot)
	_shown[slot] = model
	if model == "":
		return
	var n := _load(model)
	add_child(n)
	n.global_transform = xf
	_rescale(n, model)
	_nodes[slot] = n


## The leaning arch's dangling sign (board, letters, chains: the middle of the model, above the snow) squeezed up
## towards its chain on the cross log so the lowest corner clears GATE_CLEAR metres over the drive.
func _lift_sign(n: Node3D) -> void:
	var low := StartDefs.GATE_CLEAR / StartDefs.GATE_SCALE
	var k := (StartDefs.GATE_SIGN_TOP - low) / (StartDefs.GATE_SIGN_TOP - StartDefs.GATE_SIGN_LOW)
	for mi: MeshInstance3D in Toon._all_meshes(n):
		var src := mi.mesh as ArrayMesh
		if src == null:
			continue
		var out := ArrayMesh.new()
		var mats: Array = []
		for s in src.get_surface_count():
			mats.append(mi.get_surface_override_material(s))
			var arr := src.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				var p := v[i]
				if absf(p.x) <= StartDefs.GATE_SIGN_HALF and p.y >= 0.5 and p.y < StartDefs.GATE_SIGN_TOP:
					p.y = StartDefs.GATE_SIGN_TOP - (StartDefs.GATE_SIGN_TOP - p.y) * k
					v[i] = p
			arr[Mesh.ARRAY_VERTEX] = v
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(s, src.surface_get_material(s))
		mi.mesh = out
		for s in mats.size():
			mi.set_surface_override_material(s, mats[s])


## Models drawn bigger than the art file (the gate arch over the wider drive): after every placing.
static func _rescale(n: Node3D, model: String) -> void:
	if model.begins_with("gate_arch"):
		n.scale = Vector3.ONE * StartDefs.GATE_SCALE


## A model of the art package with the painted look; inside surfaces (in_*) and furniture get no snow.
func _load(model: String) -> Node3D:
	var path := StartDefs.model_path(model)
	var indoor := model.begins_with("furn_") or model == "coffee_tin" or model == "toolbox_chest"
	var n := Props.load_model(path, 1.0, 0.0 if indoor else 1.0)
	if n == null:
		return _stand_in(model)
	n.name = model
	if model == "gate_arch_leaning":
		_lift_sign(n)
	# far things are not drawn: the small ones from 45 m, the buildings from 320 m (as the ranch's own scenery)
	Props.set_vis_range(n, 45.0 if indoor or model.begins_with("coop_fence") or model.begins_with("mailbox") else 320.0)
	for mi: MeshInstance3D in Toon._all_meshes(n):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src is BaseMaterial3D and src.resource_name.begins_with("in_"):
				mi.set_surface_override_material(s, Toon.mat((src as BaseMaterial3D).albedo_color, 0.0))
	return n


## The gate arch made wider: posts, their stones and the log ends move out by dx on each side (with their
## colliders), the cross log stretches between them, the hanging sign in the middle is not touched.
func _widen(n: Node3D, dx: float) -> void:
	for mi: MeshInstance3D in Toon._all_meshes(n):
		var src := mi.mesh as ArrayMesh
		if src == null:
			continue
		var out := ArrayMesh.new()
		var mats: Array = []
		for s in src.get_surface_count():
			mats.append(mi.get_surface_override_material(s))
			var arr := src.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				v[i].x = _widen_x(v[i].x, dx)
			arr[Mesh.ARRAY_VERTEX] = v
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(s, src.surface_get_material(s))
		mi.mesh = out
		for s in mats.size():
			mi.set_surface_override_material(s, mats[s])
	for cs: Node in n.find_children("*", "CollisionShape3D", true, false):
		var c := cs as CollisionShape3D
		var x := (c.get_parent() as Node3D).position.x + c.position.x if c.get_parent() is Node3D else c.position.x
		c.position.x += signf(x) * dx if absf(x) > 1.0 else 0.0


static func _widen_x(x: float, dx: float) -> float:
	var ax := absf(x)
	if ax <= StartDefs.GATE_SIGN_HALF:
		return x
	if ax >= StartDefs.GATE_POST_IN:
		return x + signf(x) * dx
	return x + signf(x) * dx * (ax - StartDefs.GATE_SIGN_HALF) / (StartDefs.GATE_POST_IN - StartDefs.GATE_SIGN_HALF)


func _stand_in(model: String) -> Node3D:
	var row: Array = StartDefs.MODELS.get(model, [Vector3(0.5, 0.5, 0.5), "#8b6a4a"])
	var size: Vector3 = row[0]
	var root := Node3D.new()
	root.name = model
	if size.length() < 0.01 or String(row[1]) == "":
		return root
	Props.box(size, Color(String(row[1])), Vector3(0, size.y * 0.5, 0), root)
	return root


## Today's finished ranch house, barn, porch bed and coop prop make way for the run-down ones. (Asked on every
## redraw: the world adds its porch bed after the seats are built; a few name lookups, nothing more.)
func _strip_finished() -> void:
	var w := get_parent()
	var gone: Array[String] = ["Ranch/FinishedRanch", "Ranch/PorchRoof", "Ranch/ArchUpgrade", "Ranch/FinishedPens", "Ranch/PenSheds",
		"PorchBed", "Bed", "Fridge", "OldCoopProp", "LifeBeds"]
	for pen: String in RanchSpots.PENS:   # today's pens: troughs and their E
		gone.append("PenTrough_" + pen)
		gone.append("Trough_" + pen)
	for i in range(1, 10):
		gone.append("LifeBed%d" % i)   # the life seat's nine camp beds on the porch deck
	for path: String in gone:
		var n := w.get_node_or_null(path)
		if n:
			n.queue_free()


## Grandpa's coop is the farm's house "chicken": once this PC knows the ranch is run-down, the farm draws it
## again at the model's troughs and nest box (a friend's PC builds the farm before the start's state arrives),
## and the feed trough gets its E here (the farm gives a fixed pen none: the old pen had the map's own).
var _coop_done := false


func _coop_hook() -> void:
	if _coop_done or not StartExt.on:
		return
	var fy: Node = FarmExt.yard
	if fy == null or not is_instance_valid(fy):
		return
	_coop_done = true
	var hs: Variant = fy.get("_houses")
	if hs is Dictionary:
		for id: Variant in (hs as Dictionary).keys():
			((hs as Dictionary)[id] as Node).queue_free()
		(hs as Dictionary).clear()
	fy.call("queue_refresh")
	Interactable.make(self, StartExt.coop_spot("feed") + Vector3(0, 0.6, 0), 2.3,
		func(_p: Node) -> String:
			var y: Node = FarmExt.yard
			return String(y.call("_fill_prompt", "chicken", true)) if y != null and is_instance_valid(y) else "",
		func(p: Node) -> void:
			var y: Node = FarmExt.yard
			if y != null and is_instance_valid(y):
				y.call("_fill_use", "chicken", true, p), "CoopFeed")


## The little shelf on the back wall that the coffee tin stands on.
var _shelf_mi: MeshInstance3D = null


func _shelf() -> void:
	if _shelf_mi != null:
		return
	var st := Props.vc_begin()
	var c := StartDefs.CABIN.cabin_shelf + Vector3(0, StartDefs.SHELF_TOP - 0.02, -0.1)
	Props.vc_box(st, Vector3(0.9, 0.04, 0.26), Transform3D(Basis(), c), Color("#8a6a4a"))
	for sx: float in [-0.36, 0.36]:
		Props.vc_box(st, Vector3(0.04, 0.2, 0.2), Transform3D(Basis(), c + Vector3(sx, -0.12, -0.02)), Color("#6b4a32"))
	_shelf_mi = Props.vc_commit(st, self, 0.0, 45.0)
	_shelf_mi.transform = StartExt.xform("cabin")


## Grandpa's old ladder leans on the left wall where the roof is patched (gone once the roof is whole).
var _lad: Node3D = null


func _ladder(on: bool) -> void:
	if not on:
		if _lad != null:
			_lad.queue_free()
			_lad = null
		return
	if _lad != null:
		return
	var st := Props.vc_begin()
	var foot := StartDefs.ROOF_LADDER
	var top := Vector3(-3.55, 3.35, foot.z)          # resting on the eave of the left wall
	var wood := Color("#8a6a4a")
	for side: float in [-0.24, 0.24]:
		Props.vc_beam(st, foot + Vector3(0, 0, side), top + Vector3(0, 0.25, side), 0.07, wood)
	for k in range(1, 10):
		var t := float(k) / 10.0
		var c := foot.lerp(top, t)
		Props.vc_box(st, Vector3(0.05, 0.05, 0.5), Transform3D(Basis(), c), Color("#9b7a55"))
	var mi := Props.vc_commit(st, self, 1.0, 120.0)
	mi.transform = StartExt.xform("cabin")
	_lad = mi


## The overgrown plots of the first field block: two bramble variants, each ONE MultiMesh (a few draws for all).
var _bram: Array = []
var _bram_mask := -1


func _brambles() -> void:
	if StartExt.cleared == _bram_mask and not _bram.is_empty():
		return
	_bram_mask = StartExt.cleared
	if _bram.is_empty():
		for v: String in ["bramble_clump", "bramble_clump_b"]:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Brambles_" + v
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _toon_mesh(StartDefs.model_path(v))
			mm.instance_count = StartDefs.BRAMBLE_PLOTS
			mm.visible_instance_count = 0
			mmi.multimesh = mm
			add_child(mmi)
			_bram.append(mmi)
	var n := [0, 0]
	for i in StartDefs.BRAMBLE_PLOTS:
		if not StartExt.overgrown(i):
			continue
		var v := i % 2
		var p := RanchSpots.plot(i)
		p.y = StartExt.ground(p.x, p.z)
		var mm := (_bram[v] as MultiMeshInstance3D).multimesh
		if mm.mesh == null:
			continue
		var s := 0.95 + 0.15 * float((i * 7) % 5) / 4.0
		mm.set_instance_transform(n[v], Transform3D(Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3(s, s, s)), p))
		n[v] += 1
	for v in 2:
		(_bram[v] as MultiMeshInstance3D).multimesh.visible_instance_count = n[v]


## The first mesh of a model with the painted look on every surface (for MultiMeshes).
func _toon_mesh(path: String) -> Mesh:
	var n := Toon.model(path)
	if n == null:
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0, 0.8, 2.0)
		bm.surface_set_material(0, Toon.mat(Color("#5b5040"), 1.0))
		return bm
	var mesh: Mesh = null
	for mi: MeshInstance3D in Toon._all_meshes(n):
		if mi.mesh != null:
			mesh = mi.mesh.duplicate()
			break
	n.free()
	if mesh == null:
		return null
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		var col := (src as BaseMaterial3D).albedo_color if src is BaseMaterial3D else Color(0.5, 0.45, 0.4)
		mesh.surface_set_material(s, Toon.mat(col, 1.0))
	return mesh


func _fire_light() -> void:
	if StartExt.stove and _fire == null:
		_fire = OmniLight3D.new()
		_fire.light_color = Color(1.0, 0.62, 0.32)
		_fire.light_energy = 1.6
		_fire.omni_range = 6.0
		_fire.shadow_enabled = false
		add_child(_fire)
		_fire.global_position = StartExt.point("cabin", StartDefs.CABIN.cabin_stove) + Vector3(0, 0.8, 0)
		_fire.add_child(_smoke())
	elif not StartExt.stove and _fire != null:
		_fire.queue_free()
		_fire = null


## A slow plume from the cabin's chimney while the stove burns (the same smoke as the ranch house had).
func _smoke() -> CPUParticles3D:
	var sm := CPUParticles3D.new()
	sm.name = "ChimneySmoke"
	sm.amount = 12
	sm.lifetime = 6.5
	sm.preprocess = 7.0
	sm.local_coords = false
	var puff := SphereMesh.new()
	puff.radius = 0.35
	puff.height = 0.7
	puff.radial_segments = 8
	puff.rings = 4
	sm.mesh = puff
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.94, 0.97)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	sm.material_override = mat
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sm.direction = Vector3(0.15, 1, 0.05)
	sm.spread = 9.0
	sm.initial_velocity_min = 0.6
	sm.initial_velocity_max = 0.9
	sm.gravity = Vector3(0.22, 0.05, 0.08)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.6))
	sm.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.1, Color(1, 1, 1, 0.72))
	fade.add_point(0.55, Color(1, 1, 1, 0.42))
	sm.color_ramp = fade
	sm.visibility_range_end = 170.0
	sm.top_level = true
	sm.position = StartExt.point("cabin", StartDefs.CHIMNEY_TOP)
	return sm


## Knocks and sawdust where work went on, a jingle and a gold puff when a repair is done.
func _effects() -> void:
	var w := get_parent()
	var first := _work.is_empty() and _done.is_empty() and _saw_n < 0
	for id: String in StartDefs.ORDER:
		var n := int(StartExt.work.get(id, 0))
		var d := StartExt.is_done(id)
		if not first and (n > int(_work.get(id, 0)) or (d and not _done.has(id))):
			var at := StartExt.repair_pos(id) + Vector3(randf_range(-0.6, 0.6), 1.2, randf_range(-0.6, 0.6))
			SoundDirector.at("cargo", at, 0.0, 1.3)
			if w and w.has_method("spawn_puff"):
				w.spawn_puff(at, Color("#e9d2a6"), 0.7)
				if d and not _done.has(id):
					SoundDirector.at("jingle", at)
					w.spawn_puff(at + Vector3(0, 1.0, 0), Color("#ffd166"), 1.6)
		_work[id] = n
		if d:
			_done[id] = true
	if not first and StartExt.saw_n != _saw_n and w and w.has_method("spawn_puff"):
		var sp := StartExt.xform("saw").origin + Vector3(0, 0.9, 0)
		w.spawn_puff(sp, Color("#e9d2a6"), 0.5)
		SoundDirector.at("cargo", sp, 0.0, 1.8)
	_saw_n = StartExt.saw_n


# ------------------------------------------------------------------ prompts (E)
func _make_prompts() -> void:
	Interactable.make(self, StartExt.tin_pos() + Vector3(0, 1.0, 0), 2.0,
		func(_p: Node) -> String: return "E: Take Grandpa's coffee tin" if StartExt.on and not StartExt.took.has("coffee_tin") else "",
		func(p: Node) -> void:
			Game.request("start_take", [0])
			SoundDirector.at("cash", (p as Node3D).global_position), "StartTin")
	Interactable.make(self, StartExt.point("cabin", StartDefs.CABIN.toolbox) + Vector3(0, 0.8, 0), 2.0,
		func(_p: Node) -> String: return "E: Open Grandpa's toolbox" if StartExt.on and not StartExt.took.has("toolbox") else "",
		func(p: Node) -> void:
			Game.request("start_take", [1])
			SoundDirector.at("pop", (p as Node3D).global_position), "StartToolbox")
	for i in StartDefs.ORDER.size():
		var id := StartDefs.ORDER[i]
		var at := StartExt.repair_pos(id) + Vector3(0, 1.0, 0)
		Interactable.make(self, at, StartExt.repair_reach(id) + (1.2 if StartExt.repair_reach(id) > 4.0 else 0.4),
			func(p: Node) -> String: return _repair_prompt(p as Player, id),
			func(p: Node) -> void: _repair_use(p as Player, i, id), "StartRepair_" + id)
	Interactable.make(self, StartExt.point("cabin", StartDefs.CABIN.cabin_stove) + Vector3(0, 0.8, 0), 2.0,
		func(p: Node) -> String: return _stove_prompt(p as Player),
		func(_p: Node) -> void: Game.request("start_stove"), "StartStove")
	var bx := StartExt.xform("cabin")
	Interactable.make(self, StartExt.point("cabin", StartDefs.CABIN.cabin_bed) + bx.basis * Vector3(0.8, 0.0, 0.0) + Vector3(0, 0.8, 0), 1.8,
		func(p: Node) -> String: return _bed_prompt(p as Player),
		func(p: Node) -> void:
			if StartExt.cabin_bed_ok():
				StartExt.sleep_at(p as Player, StartExt.point("cabin", StartDefs.CABIN.cabin_bed) + bx.basis * Vector3(0.75, 0.0, -0.4), bx.basis.get_euler().y - PI * 0.5), "StartBed")
	Interactable.make(self, StartExt.xform("saw").origin + Vector3(0, 0.8, 0), 2.2,
		func(p: Node) -> String: return _saw_prompt(p as Player),
		func(p: Node) -> void: _saw_use(p as Player), "StartSaw")


func _held(p: Player) -> Array:
	return ItemsExt.held(p.peer_id) if p else []


func _repair_prompt(p: Player, id: String) -> String:
	if p == null or not StartExt.open_repair(id):
		return ""
	var d := StartDefs.repair(id)
	var hq := _held(p)
	var carries := not hq.is_empty() and String(hq[0]) in ["wood", "stone"]
	if id.begins_with("barn") and not StartExt.barn_open() and not carries:
		return ""      # (the barn waits for its chapter: before that only planks in the hands at the frame)
	if bool(d.get("quiet", false)) and not (not hq.is_empty() and String(hq[0]) in ["wood", "stone"]) and int(StartExt.work.get(id, 0)) >= StartExt.work_allowed(id):
		return ""      # (the well: E draws water there; the winch only answers to planks, stone or a hammer)
	var nm := String(d.name)
	var miss := StartExt.missing(id)
	var h := _held(p)
	var m: Array = StartExt.mats.get(id, [0, 0])
	var count := " (%d/%d)" % [int(m[0]), int(d.wood)] if int(d.wood) > 0 else ""
	if not h.is_empty() and ((String(h[0]) == "wood" and int(miss[0]) > 0) or (String(h[0]) == "stone" and int(miss[1]) > 0)):
		var n := mini(int(h[1]), int(miss[0] if String(h[0]) == "wood" else miss[1]))
		return "E: Bring %s to the %s%s" % [StartExt._need_text(n if String(h[0]) == "wood" else 0, n if String(h[0]) == "stone" else 0), nm, count]
	if int(StartExt.work.get(id, 0)) < StartExt.work_allowed(id) and not (int(d.get("fee", 0)) > 0 and not StartExt.paid.has(id) and int(StartExt.work.get(id, 0)) >= int(d.work) - 1):
		return "E: Hammer the %s (%d%%)" % [nm, int(100.0 * float(StartExt.work.get(id, 0)) / float(d.work))]
	var pos := StartExt.repair_pos(id)
	if (int(miss[0]) > 0 and ItemsExt.count_near(pos, "wood", 30.0) > 0) or (int(miss[1]) > 0 and ItemsExt.count_near(pos, "stone", 30.0) > 0):
		return "E: Bring %s from the pile nearby%s" % ["planks" if int(miss[0]) > 0 else "stone", count]
	if miss == [0, 0] and int(d.get("fee", 0)) > 0 and not StartExt.paid.has(id):
		return "E: Pay %s of fittings for the %s" % [Defs.money(int(d.fee)), nm]
	if miss != [0, 0]:
		var where := "old ones lie in the barn rubble" if id != "barn_walls" and id != "barn_roof" else "saw logs into planks on the saw bench"
		return "The %s needs %s%s - %s" % [nm, StartExt._need_text(int(miss[0]), int(miss[1])), count, where]
	return ""


func _repair_use(p: Player, i: int, id: String) -> void:
	if p == null or not StartExt.open_repair(id):
		return
	var pr := _repair_prompt(p, id)
	if pr.begins_with("E: Hammer"):
		_swing(p, i)
	elif pr.begins_with("E:"):
		Game.request("start_bring", [i])
		SoundDirector.at("pop", p.global_position)


## One hammer blow on this PC: the hammer comes out, swings, and the host counts it (as the build seat does).
func _swing(p: Player, i: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _swing_t < 0.5:
		return
	_swing_t = now
	p.use_tool("hammer")
	get_tree().create_timer(0.24).timeout.connect(func() -> void: Game.request("start_hit", [i]))


func _stove_prompt(p: Player) -> String:
	if p == null or not StartExt.on or StartExt.stove:
		return ""
	var h := _held(p)
	if not h.is_empty() and String(h[0]) in ["log", "firewood"]:
		return "E: Light the stove"
	return "The stove is cold - bring a log from the woodpile"


func _bed_prompt(p: Player) -> String:
	if p == null or not StartExt.on or p.carrying != "":
		return ""
	if StartExt.cabin_bed_ok():
		if StartExt.on and not StartExt.is_done("cabin_roof"):
			return "E: Sleep in Grandpa's bed (a draught comes through the roof - patch it soon)"
		return "E: Sleep in Grandpa's bed (skip the night when everyone is in bed)"
	return ""


func _saw_prompt(p: Player) -> String:
	if p == null or not StartExt.on:
		return ""
	if StartExt.saw_log:
		return "Hold E: Saw the log into planks (%d/%d)" % [StartExt.saw_n, StartDefs.SAW_STROKES]
	var h := _held(p)
	if not h.is_empty() and String(h[0]) == "log":
		return "E: Put the log on the saw bench"
	return "Grandpa's saw bench - bring a log: 1 log makes 4 planks"


func _saw_use(p: Player) -> void:
	if p == null:
		return
	Game.request("start_saw")
	if StartExt.saw_log or (not _held(p).is_empty() and String(_held(p)[0]) == "log"):
		_sawing = true
		_saw_next = 0.45
		p.use_tool("hammer")
		set_process(true)


## While E is held at the saw bench: one stroke every SAW_STROKE_MSEC (the only per-frame work of this node).
func _process(delta: float) -> void:
	if not _sawing:
		set_process(false)
		return
	var me := _me()
	if me == null or not StartExt.saw_log or not Input.is_action_pressed("interact") or me.global_position.distance_to(StartExt.xform("saw").origin) > 3.2:
		_sawing = false
		set_process(false)
		return
	_saw_next -= delta
	if _saw_next <= 0.0:
		_saw_next = float(StartDefs.SAW_STROKE_MSEC) / 1000.0 + 0.05
		Game.request("start_saw")
		me.use_tool("hammer")


func _me() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


# ------------------------------------------------------------------ the fuel can at Grandpa's pickup
func _attach_truck() -> void:
	if StartExt.truck == "" or (_truck_it != null and is_instance_valid(_truck_it)):
		return
	var w := get_parent()
	# the world makes its cars after the seats are built: not ready yet = try again in a second
	if w == null or not w.has_method("get_vehicle") or not w.is_node_ready() or not is_instance_valid(w.get("vehicles_root")):
		if is_inside_tree() and _truck_tries < 30:
			_truck_tries += 1
			get_tree().create_timer(1.0).timeout.connect(_attach_truck)
		return
	var car: Node3D = w.call("get_vehicle", StartExt.truck)
	if car == null:
		return
	var vname := StartExt.truck
	_truck_it = Interactable.make(car, car.global_transform * StartDefs.FUEL_LOCAL, 2.4,
		func(p: Node) -> String:
			var h := _held(p as Player)
			if not h.is_empty() and String(h[0]) == "jerry_can":
				return "E: Pour the fuel can into Grandpa's pickup"
			if h.is_empty() and (p as Player).carrying == "" and _nap_time():
				return "E: Nap in the pickup's cab (skip the night when everyone sleeps)"
			return "",
		func(p: Node) -> void:
			var h := _held(p as Player)
			if not h.is_empty() and String(h[0]) == "jerry_can":
				Game.request("start_fuel", [vname])
				SoundDirector.at("pop", (p as Node3D).global_position)
			elif _nap_time():
				_nap(p as Player, vname), "StartFuel")


## A nap in the cab: get in, lean back, and count as asleep for the night (getting out wakes you up).
func _nap(p: Player, vname: String) -> void:
	if p == null:
		return
	Game.request("enter_vehicle", [vname])
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_instance_valid(p) and p.seat_vehicle != null:
			Game.request("sleep", [true])
			Events.toast.emit("Zzz... a nap in Grandpa's pickup. E: get out (and wake up)."))


## Evening and night: the pickup's bed is a place to nap (until the cabin has a dry bed, or for friends).
func _nap_time() -> bool:
	return StartExt.on and (Game.minutes >= 19.0 * 60.0 or Game.minutes < 6.0 * 60.0)
