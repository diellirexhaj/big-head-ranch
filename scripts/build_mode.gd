class_name BuildMode
extends Node3D
## Building on the ranch, on the builder's own PC: T opens the build menu (Structures / Pieces / Fences /
## Decor); after picking something a ghost shows where it would go - green when the host will accept it,
## red with a one-line reason when not (the very same rule functions the host uses, BuildRules).
## Left click builds, right click takes down, R turns, mouse wheel changes the storey, F the look,
## G the paint, T the menu again, Esc stops. The host decides everything (Game.request "build_*").

const REACH := BuildExt.REACH_PUT          # the host checks the same reach (plus a little for lag)
const DECOR_REACH := 12.0

var active := false
var tool := ""                  # "piece" / "fence" / "struct" / "decor" ("" = nothing picked yet)
var piece_type := BuildDefs.FLOOR
var look := BuildDefs.LOOK_PLANK
var paint := 0
var turn := 0                   # quarter turns
var level := 0                  # storey
var struct_id := "shed"
var sel := 0                    # decor: index into Defs.BUILD_ORDER
var rot := 0.0                  # decor: free turn in 45 degree steps
var valid := false
var reason := ""
var target := Vector3.ZERO
var player: Player
var menu_tab := 0

var _ghost: Node3D
var _ghost_id := ""
var _ghost_ok: StandardMaterial3D
var _ghost_bad: StandardMaterial3D
var _slot := [0, 0, 0]          # piece: slot class, ix, iz under the crosshair
var _site_g := Vector2i.ZERO    # struct: grid spot (1.5 m steps)
var _fence_on := false
var _fence_a := Vector2i.ZERO
var _fence_b := Vector2i.ZERO
var _menu_open := false
var _on_ranch := false


func _ready() -> void:
	top_level = true
	_ghost_ok = _ghost_mat(Color(0.42, 0.95, 0.52, 0.5))
	_ghost_bad = _ghost_mat(Color(1.0, 0.36, 0.3, 0.5))
	set_process(false)      # nothing runs per picture until somebody builds


func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func selected_type() -> String:
	return Defs.BUILD_ORDER[sel % Defs.BUILD_ORDER.size()]


## Decor: a kit from Nailed It Hardware in the barn, or enough money.
static func can_afford(type: String) -> bool:
	return int(Game.inventory.get("kit_" + type, 0)) > 0 or Game.wallet >= int(Defs.BUILDS[type].cost)


# ------------------------------------------------------------------ on / off, the menu
func toggle() -> void:
	if not active:
		active = true
		set_process(true)
		open_menu()
	elif _menu_open:
		stop()
	else:
		open_menu()


func stop() -> void:
	active = false
	set_process(false)
	_fence_on = false
	_menu_open = false
	_clear_ghost()
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("open_panel") == BuildMenu.PANEL:
		gui._close_panel()


func open_menu() -> void:
	set_process(true)
	_fence_on = false
	_menu_open = true
	_clear_ghost()
	BuildMenu.open(get_tree(), self)


## The menu picked something: start placing it.
func pick(new_tool: String, what: Variant = null) -> void:
	tool = new_tool
	match new_tool:
		"piece":
			piece_type = int(what)
			if not BuildDefs.is_roof(piece_type) and BuildRules.max_level(piece_type) < level:
				level = BuildRules.max_level(piece_type)
		"fence":
			piece_type = int(what)
			level = 0
		"struct":
			struct_id = String(what)
		"decor":
			sel = clampi(int(what), 0, Defs.BUILD_ORDER.size() - 1)
	_fence_on = false
	_menu_open = false
	active = true
	set_process(true)
	_clear_ghost()
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("open_panel") == BuildMenu.PANEL:
		gui._close_panel()


func _clear_ghost() -> void:
	if _ghost and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_ghost_id = ""


func _placing() -> bool:
	return active and not _menu_open and tool != "" and player != null and player.seat_vehicle == null and player.state == "walk" \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ what the bar at the bottom says
func bar_text() -> String:
	var gold := "[color=#f2b44a]"
	var head := ""
	match tool:
		"piece", "fence":
			var c := BuildDefs.cost(piece_type, look)
			head = "%s[b]%s[/b][/color]" % [gold, String(BuildDefs.PIECES[piece_type].name)]
			if BuildDefs.has_looks(piece_type):
				head += "  ·  %s" % BuildDefs.LOOKS[look]
			if paint > 0:
				head += "  ·  %s" % String(BuildDefs.PAINTS[paint][0])
			head += "  ·  %s" % BuildDefs.cost_text(c)
			if tool == "piece":
				head += "  ·  %s" % ["ground", "storey 1", "storey 2", "storey 3"][clampi(level, 0, 3)]
		"struct":
			var d: Dictionary = BuildDefs.STRUCTS[struct_id]
			head = "%s[b]%s[/b][/color]  ·  %s to mark out, then %d wood and %d stone" % [gold, String(d.name), Defs.money(int(d.plan)), int(d.wood), int(d.stone)]
		"decor":
			var t := selected_type()
			var kits := int(Game.inventory.get("kit_" + t, 0))
			head = "%s[b]%s[/b][/color]  ·  %s" % [gold, String(Defs.BUILDS[t].name), ("kit x%d, free" % kits) if kits > 0 else Defs.money(int(Defs.BUILDS[t].cost))]
		_:
			return "Pick something from the build menu (T)."
	var keys := ""
	match tool:
		"piece":
			keys = "Left click build  ·  Right click take down  ·  R turn  ·  Wheel storey  ·  F look  ·  G paint  ·  T menu  ·  Esc done"
		"fence":
			keys = ("Click where the fence ends  ·  Right click cancel" if _fence_on else "Click where the fence starts") + "  ·  Right click take down  ·  T menu  ·  Esc done" if piece_type == BuildDefs.FENCE else "Left click build  ·  Right click take down  ·  R turn  ·  T menu  ·  Esc done"
		"struct":
			keys = "Left click mark out  ·  Right click take a building down  ·  R turn  ·  T menu  ·  Esc done"
		"decor":
			keys = "Left click place  ·  Right click remove  ·  R turn  ·  Wheel next  ·  T menu  ·  Esc done"
	var out := head + "\n" + keys
	if not valid and reason != "":
		out += "\n[color=#ff8f7a]%s[/color]" % reason
	return out


# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("pause") and not _menu_open:
		stop()
		get_viewport().set_input_as_handled()
		return
	if not _placing():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_wheel(1)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				_wheel(-1)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_LEFT:
				_place()
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_take_down()
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_MIDDLE:
				var k := _aimed_piece()
				if k >= 0 and BuildRules.slot_pos(k).distance_to(player.global_position) > REACH:
					Events.toast.emit("Too far away - walk closer.")
				elif k >= 0:
					Game.request("build_paint", [k, paint])
					SoundDirector.at("pop", BuildRules.slot_pos(k))
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key == KEY_R:
			if tool == "decor":
				rot = fmod(rot + PI * 0.25, TAU)
			else:
				turn = (turn + 1) % 4
			get_viewport().set_input_as_handled()
		elif key == KEY_F and tool == "piece":
			look = (look + 1) % BuildDefs.LOOKS.size()
			_clear_ghost()
			get_viewport().set_input_as_handled()
		elif key == KEY_G and (tool == "piece" or tool == "fence"):
			paint = (paint + 1) % BuildDefs.PAINTS.size()
			get_viewport().set_input_as_handled()
		elif (key >= KEY_1 and key <= KEY_9) or key == KEY_0:
			var i := 9 if key == KEY_0 else key - KEY_1
			if tool == "decor":
				sel = clampi(i, 0, Defs.BUILD_ORDER.size() - 1)
				_clear_ghost()
			elif tool == "piece" and i < BuildDefs.PIECE_ORDER.size():
				piece_type = BuildDefs.PIECE_ORDER[i]
				_clear_ghost()
			get_viewport().set_input_as_handled()


func _wheel(d: int) -> void:
	if tool == "piece":
		level = clampi(level + d, 0, BuildRules.max_level(piece_type))
	elif tool == "decor":
		sel = (sel + d + Defs.BUILD_ORDER.size()) % Defs.BUILD_ORDER.size()
		_clear_ghost()
	elif tool == "struct":
		var i := BuildDefs.STRUCT_ORDER.find(struct_id)
		struct_id = BuildDefs.STRUCT_ORDER[(i + d + BuildDefs.STRUCT_ORDER.size()) % BuildDefs.STRUCT_ORDER.size()]
		_clear_ghost()


func _place() -> void:
	if not valid:
		if reason != "":
			Events.toast.emit(reason)
		return
	match tool:
		"piece":
			Game.request("build_put", [piece_type, int(_slot[0]), level, int(_slot[1]), int(_slot[2]), turn, look, paint])
			SoundDirector.at("putdown", target)
		"fence":
			if piece_type == BuildDefs.GATE:
				Game.request("build_put", [piece_type, int(_slot[0]), 0, int(_slot[1]), int(_slot[2]), turn, 0, paint])
				SoundDirector.at("putdown", target)
			elif not _fence_on:
				_fence_on = true
				_fence_a = _fence_b
			else:
				_fence_on = false
				if _fence_a != _fence_b:
					Game.request("build_fence", [_fence_a.x, _fence_a.y, _fence_b.x, _fence_b.y])
					SoundDirector.at("putdown", target)
				_clear_ghost()
		"struct":
			Game.request("build_site", [BuildDefs.struct_index(struct_id), _site_g.x, _site_g.y, turn])
			SoundDirector.at("putdown", target)
			stop()      # the site is marked out: the rest is bringing material and hammering (E), not the ghost
		"decor":
			Game.request("build", [selected_type(), target.x, target.z, rot])
			SoundDirector.at("pop", target)


func _take_down() -> void:
	if _fence_on:
		_fence_on = false
		_clear_ghost()
		return
	if tool == "decor":
		var best_id := 0
		var best_d := 2.2
		for b in Game.buildings:
			var d := Vector2(float(b.x), float(b.z)).distance_to(Vector2(target.x, target.z))
			if d < best_d:
				best_d = d
				best_id = int(b.id)
		if best_id > 0:
			Game.request("unbuild", [best_id])
		return
	var k := _aimed_piece()
	if k >= 0:
		var why := BuildRules.can_remove(BuildExt.pieces, k)
		if why == "" and BuildRules.slot_pos(k).distance_to(player.global_position) > REACH:
			why = "Too far away - walk closer."
		if why != "":
			Events.toast.emit(why)
			return
		Game.request("build_take", [k])
		SoundDirector.at("remove", target)
		return
	if tool == "struct":
		var gp := _ground_point()
		for s: Dictionary in BuildExt.sites:
			if BuildRules.site_rect(s).grow(0.3).has_point(Vector2(gp.x, gp.z)):
				Game.request("build_unsite", [int(s.id)])
				SoundDirector.at("remove", gp)
				return


# ------------------------------------------------------------------ aiming
func _ray() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 18.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return {"from": from, "dir": dir, "hit": hit}


## The built piece under the crosshair (its slot key), or -1.
func _aimed_piece() -> int:
	var r := _ray()
	if r.is_empty() or (r.hit as Dictionary).is_empty():
		return -1
	var col: Object = r.hit.get("collider")
	if not (col is StaticBody3D):
		return -1
	var body := col as StaticBody3D
	if body.has_meta("door_k"):
		return int(body.get_meta("door_k"))
	if not body.has_meta("build_block"):
		return -1
	var owner_id := body.shape_find_owner(int(r.hit.get("shape", 0)))
	var node := body.shape_owner_get_owner(owner_id)
	if node and node.has_meta("k"):
		return int(node.get_meta("k"))
	return -1


func _ground_point() -> Vector3:
	var r := _ray()
	if r.is_empty():
		return player.global_position
	if not (r.hit as Dictionary).is_empty():
		return r.hit.position
	return player.global_position - player.global_transform.basis.z * 3.0


## The point the builder means, for a piece on storey `l`: what the crosshair rests on, or where the
## look crosses that storey's floor line when nothing solid comes first.
func _aim_point(l: int) -> Vector3:
	var r := _ray()
	if r.is_empty():
		return player.global_position
	var from: Vector3 = r.from
	var dir: Vector3 = r.dir
	var plane_y := BuildRules.level_y(l) + BuildDefs.FLOOR_TOP
	var t_plane := -1.0
	if absf(dir.y) > 0.01:
		t_plane = (plane_y - from.y) / dir.y
	var hit: Dictionary = r.hit
	if not hit.is_empty():
		var p: Vector3 = hit.position
		var t_hit := from.distance_to(p)
		if t_plane < 0.0 or t_hit <= t_plane + 0.05:
			var n: Vector3 = hit.normal
			# a storey above what I look at: mean the cell behind this wall face, not the air in front of it
			return p - n * 0.3 if p.y < plane_y - 0.4 else p + n * 0.05
	if t_plane > 0.0 and t_plane < REACH:
		return from + dir * t_plane
	return from + dir * 6.0


func _room_below(l: int, cell: Vector2i) -> bool:
	if l <= 0:
		return false
	var k := BuildRules.key(BuildDefs.DECK, l - 1, cell.x, cell.y)
	return BuildExt.pieces.has(k) and BuildDefs.is_walkable_deck(BuildRules.v_type(int(BuildExt.pieces[k])))


## The cell a floor, roof or staircase on storey `l` is meant for. Looking at a wall below that storey is
## a question of sides (a wall has a cell on each): the side with a room under it wins - the cell I stand
## in when I look at my own wall, the cell behind the wall when I look at a house from outside.
func _aim_cell(l: int) -> Vector2i:
	var r := _ray()
	if not r.is_empty() and not (r.hit as Dictionary).is_empty() and l > 0:
		var from: Vector3 = r.from
		var dir: Vector3 = r.dir
		var p: Vector3 = r.hit.position
		var n: Vector3 = r.hit.normal
		var plane_y := BuildRules.level_y(l) + BuildDefs.FLOOR_TOP
		var t_plane := (plane_y - from.y) / dir.y if absf(dir.y) > 0.01 else -1.0
		if (t_plane < 0.0 or from.distance_to(p) <= t_plane + 0.05) and p.y < plane_y - 0.4 and absf(n.y) < 0.5:
			var near := BuildRules.cell_of(p.x + n.x * 0.3, p.z + n.z * 0.3)
			var far := BuildRules.cell_of(p.x - n.x * 0.3, p.z - n.z * 0.3)
			if _room_below(l, near) or not _room_below(l, far):
				return near if _room_below(l, near) else far
			return far
	var q := _aim_point(l)
	return BuildRules.cell_of(q.x, q.z)


# ------------------------------------------------------------------ the ghost
func _process(_delta: float) -> void:
	if not active:
		set_process(false)
		return
	if _menu_open:
		var gui := get_tree().get_first_node_in_group("game_ui")
		if gui == null or gui.get("open_panel") != BuildMenu.PANEL:
			_menu_open = false          # closed with Esc: carry on with what was picked, or leave
			if tool == "":
				active = false
		return
	if not _placing():
		if _ghost:
			_ghost.visible = false
		return
	match tool:
		"piece":
			_update_piece()
		"fence":
			if piece_type == BuildDefs.GATE:
				_update_piece()
			else:
				_update_fence()
		"struct":
			_update_struct()
		"decor":
			_update_decor()


func _tint_ghost() -> void:
	if _ghost == null:
		return
	_ghost.visible = true
	var m := _ghost_ok if valid else _ghost_bad
	for mi in Toon._all_meshes(_ghost):
		(mi as GeometryInstance3D).material_override = m
	if _ghost is GeometryInstance3D:
		(_ghost as GeometryInstance3D).material_override = m


func _update_piece() -> void:
	var kind := BuildDefs.kind(piece_type)
	var p := _aim_point(level)
	match kind:
		"deck":
			var c := _aim_cell(level)
			_slot = [BuildDefs.DECK, c.x, c.y]
		"room":
			var c := _aim_cell(level)
			_slot = [BuildDefs.ROOM, c.x, c.y]
		"edge":
			_slot = BuildRules.edge_near(p.x, p.z)
		"corner":
			var c := BuildRules.corner_of(p.x, p.z)
			_slot = [BuildDefs.CORNER, c.x, c.y]
	var k := BuildRules.key(int(_slot[0]), level, int(_slot[1]), int(_slot[2]))
	target = BuildRules.slot_pos(k)
	reason = BuildRules.can_place(BuildExt.pieces, BuildExt.sites, piece_type, int(_slot[0]), level, int(_slot[1]), int(_slot[2]))
	if reason == "" and target.distance_to(player.global_position) > REACH:
		reason = "Too far away - walk closer."
	if reason == "":
		reason = BuildWorld.piece_reason(piece_type, k, turn, player)
	if reason == "":
		reason = BuildExt.afford(piece_type, look)
	valid = reason == ""
	var id := "p%d_%d_%d" % [piece_type, look, 1 if (piece_type == BuildDefs.FLOOR and level == 0) else 0]
	if _ghost_id != id:
		_clear_ghost()
		var mi := MeshInstance3D.new()
		mi.mesh = BuildMeshes.piece_mesh(piece_type, look if BuildDefs.has_looks(piece_type) else 0, 1 if (piece_type == BuildDefs.FLOOR and level == 0) else 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_ghost = mi
		_ghost_id = id
	_ghost.global_transform = BuildRules.slot_xform(k, turn)
	_tint_ghost()


func _update_fence() -> void:
	var p := _aim_point(0)
	_fence_b = BuildRules.corner_of(p.x, p.z)
	var a := _fence_a if _fence_on else _fence_b
	var path := BuildRules.fence_path(a.x, a.y, _fence_b.x, _fence_b.y)
	target = Vector3(float(_fence_b.x) * BuildDefs.CELL, BuildRules.base_y(), float(_fence_b.y) * BuildDefs.CELL)
	reason = ""
	var fresh := 0
	for e: Array in path:
		if BuildExt.pieces.has(BuildRules.key(int(e[0]), 0, int(e[1]), int(e[2]))):
			continue
		fresh += 1
		var r := BuildRules.can_place(BuildExt.pieces, BuildExt.sites, BuildDefs.FENCE, int(e[0]), 0, int(e[1]), int(e[2]))
		if r == "":
			r = BuildWorld.piece_reason(BuildDefs.FENCE, BuildRules.key(int(e[0]), 0, int(e[1]), int(e[2])), 0, player)
		if r != "" and reason == "":
			reason = r
	if path.size() > BuildDefs.MAX_FENCE_RUN:
		reason = "That line is too long - draw it in pieces of up to %d." % BuildDefs.MAX_FENCE_RUN
	if reason == "" and not _fence_on:
		reason = BuildRules.land_reason(BuildDefs.CORNER, 0, _fence_b.x, _fence_b.y)
	if reason == "" and target.distance_to(player.global_position) > BuildExt.REACH_FENCE:
		reason = "Too far away - walk closer."
	if reason == "" and fresh > 0:
		var c := BuildDefs.cost(BuildDefs.FENCE, 0)
		if Game.wallet < int(c.money) * fresh:
			reason = "Not enough money for %d fence pieces (%s)." % [fresh, Defs.money(int(c.money) * fresh)]
		elif int(Game.inventory.get("wood", 0)) < int(c.wood) * fresh:
			reason = "Not enough wood: %d fence pieces take %d, the ranch storage has %d." % [fresh, int(c.wood) * fresh, int(Game.inventory.get("wood", 0))]
	valid = reason == ""
	var id := "f%d_%d_%d_%d_%s" % [a.x, a.y, _fence_b.x, _fence_b.y, _fence_on]
	if _ghost_id != id:
		_clear_ghost()
		var root := Node3D.new()
		add_child(root)
		# the start post, and every piece of the line
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.2, 1.3, 0.2)
		post.mesh = bm
		root.add_child(post)
		post.global_position = Vector3(float(a.x) * BuildDefs.CELL, BuildRules.base_y() + 0.65, float(a.y) * BuildDefs.CELL)
		for e: Array in path:
			var mi := MeshInstance3D.new()
			mi.mesh = BuildMeshes.piece_mesh(BuildDefs.FENCE, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			mi.global_transform = BuildRules.slot_xform(BuildRules.key(int(e[0]), 0, int(e[1]), int(e[2])), 0)
		_ghost = root
		_ghost_id = id
	_tint_ghost()


func _update_struct() -> void:
	var gp := _ground_point()
	_site_g = Vector2i(roundi(gp.x / 1.5), roundi(gp.z / 1.5))
	var x := float(_site_g.x) * 1.5
	var z := float(_site_g.y) * 1.5
	target = Vector3(x, MapBuilder.height(x, z), z)
	reason = BuildRules.can_place_site(BuildExt.pieces, BuildExt.sites, struct_id, _site_g.x, _site_g.y, turn)
	if reason == "" and target.distance_to(player.global_position) > BuildExt.REACH_SITE:
		reason = "Too far away - walk closer."
	if reason == "":
		reason = BuildWorld.site_reason(struct_id, _site_g.x, _site_g.y, turn, player)
	if reason == "" and Game.wallet < int(BuildDefs.STRUCTS[struct_id].plan):
		reason = "Not enough money to mark it out (%s)." % Defs.money(int(BuildDefs.STRUCTS[struct_id].plan))
	valid = reason == ""
	var id := "s" + struct_id
	if _ghost_id != id:
		_clear_ghost()
		var root := Node3D.new()
		add_child(root)
		var body := MeshInstance3D.new()
		body.mesh = BuildStructs.mesh(struct_id, 100000)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(body)
		var mk := MeshInstance3D.new()
		mk.mesh = BuildStructs.marker_mesh(struct_id)
		root.add_child(mk)
		_ghost = root
		_ghost_id = id
	_ghost.global_position = target
	_ghost.rotation.y = float(turn) * PI * 0.5
	_tint_ghost()


func _update_decor() -> void:
	var gp := _ground_point()
	if gp.distance_to(player.global_position) > DECOR_REACH:
		gp = player.global_position - player.global_transform.basis.z * 3.0
	gp.x = snappedf(gp.x, 0.5)
	gp.z = snappedf(gp.z, 0.5)
	gp.y = MapBuilder.height(gp.x, gp.z)
	target = gp
	var t := selected_type()
	_on_ranch = RanchSpots.is_land(gp.x, gp.z, 1.0) and not RanchSpots.blocked(gp.x, gp.z, 0.3)
	reason = ""
	if not _on_ranch:
		reason = "You can only decorate free ranch land."
	elif BuildExt.decor_reason(gp.x, gp.z) != "":
		reason = BuildExt.decor_reason(gp.x, gp.z)
	elif not can_afford(t):
		reason = "Not enough money for a %s (%s). Kits from Nailed It Hardware are cheaper." % [String(Defs.BUILDS[t].name).to_lower(), Defs.money(int(Defs.BUILDS[t].cost))]
	valid = reason == ""
	var id := "d" + t
	if _ghost_id != id:
		_clear_ghost()
		var w := get_tree().get_first_node_in_group("world")
		if w == null:
			return
		_ghost = w.make_build_visual(t, true)
		add_child(_ghost)
		_ghost_id = id
	_ghost.global_position = gp
	_ghost.rotation.y = rot
	_tint_ghost()
