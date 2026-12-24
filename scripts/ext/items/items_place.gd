class_name ItemsPlace
extends Node3D
## Items seat: the ghost. Hold the right mouse button with something in the hands: a see-through copy shows
## where it will go (up to 4 m away, on whatever the crosshair points at); R turns it; the left mouse button
## puts it there; letting go of the right button cancels. Furniture ("f_...") snaps to a half-metre grid and
## quarter turns. Only this PC sees the ghost; the host decides the placing like every other request.
## Nothing runs unless the local player holds something (input) and the right button is down (per picture).

static var active := false
static var _quiet_until := 0     # msec: the click that placed a thing must not also throw a snowball

var _p: Player = null
var _ghost: Node3D = null
var _word := ""
var _yaw := 0.0
var _turn := 0.0
var _pos := Vector3.ZERO
var _ok := false
var _pile := 0
var _mat_ok: StandardMaterial3D
var _mat_bad: StandardMaterial3D
var _told := false


func _ready() -> void:
	top_level = true
	_mat_ok = _ghost_mat(Color(0.42, 0.95, 0.52, 0.5))
	_mat_bad = _ghost_mat(Color(1.0, 0.36, 0.3, 0.5))
	set_process(false)
	set_process_unhandled_input(false)
	Events.carry_changed.connect(_on_carry)


func _exit_tree() -> void:
	active = false


func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The local player's hands changed: listen for the mouse only while he holds a thing.
func _on_carry(item: String) -> void:
	var holds := not ItemsCarry.parsed(item).is_empty()
	set_process_unhandled_input(holds)
	if active and (not holds or item != _word):
		_stop()


## Is the left mouse button busy with placing right now (so it does not throw)?
static func quiet() -> bool:
	return active or Time.get_ticks_msec() < _quiet_until


## Does the right mouse button belong to the ghost right now (so it does not shove)?
static func claims_mouse(p: Player) -> bool:
	return active or (p != null and not ItemsCarry.parsed(p.carrying).is_empty())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	if event.is_action_pressed("shove"):
		_start()
	elif event.is_action_released("shove"):
		_stop()
	elif active and event.is_action_pressed("item_turn"):
		_turn += PI * 0.25
		get_viewport().set_input_as_handled()
	elif active and event.is_action_pressed("throw"):
		get_viewport().set_input_as_handled()
		_place()


func _start() -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or p.state != "walk" or p.seat_vehicle != null or p.ui_blocked() or (p.build != null and p.build.active):
		return
	var h := ItemsCarry.parsed(p.carrying)
	if h.is_empty():
		return
	_p = p
	_word = p.carrying
	_turn = 0.0
	_ghost = ItemsDefs.carry_node(String(h[0]), int(h[1]), int(h[2]))
	for m: Variant in Toon._all_meshes(_ghost):
		(m as MeshInstance3D).material_override = _mat_bad
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	active = true
	set_process(true)
	if not _told:
		_told = true
		Events.toast.emit("Aim where it should go. R turns it, the left mouse button puts it down.")
	_process(0.0)


func _stop() -> void:
	active = false
	set_process(false)
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_p = null


func _process(_delta: float) -> void:
	if _p == null or not is_instance_valid(_p) or _ghost == null or _p.carrying != _word or _p.state != "walk":
		_stop()
		return
	var h := ItemsCarry.parsed(_word)
	var kind := String(h[0])
	var cam := get_viewport().get_camera_3d()
	var feet := _p.global_position
	var target := feet - _p.global_transform.basis.z * 2.0
	if cam != null:
		var from := cam.global_position
		var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * 16.0, 1)
		var hub := get_parent() as ItemsWorld
		if hub != null:
			q.exclude = hub.solid_rids()
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target = hit.position
	# never further than the reach, measured on the ground from the feet
	var flat := Vector3(target.x - feet.x, 0.0, target.z - feet.z)
	var pulled := flat.length() > ItemsExt.REACH_PUT
	if pulled:
		flat = flat.normalized() * ItemsExt.REACH_PUT
		target = Vector3(feet.x + flat.x, feet.y, feet.z + flat.z)
	var furniture := kind.begins_with("f_")
	if furniture:
		target.x = snappedf(target.x, 0.5)
		target.z = snappedf(target.z, 0.5)
	target.y = ItemsExt.ground_y(target.x, target.z, (feet.y if pulled else target.y) + 0.3)
	_yaw = _p.rotation.y + _turn
	if furniture:
		_yaw = snappedf(_yaw, PI * 0.5)
	if furniture and CozyExt.ON:   # --- cozy seat --- near a wall a piece snaps to it: back to the wall, use side into the room
		var ex: Array = []
		if get_parent() is ItemsWorld:
			ex.assign((get_parent() as ItemsWorld).solid_rids())
		var ws := CozyFurn.wall_snap(get_world_3d().direct_space_state, kind, target, _yaw, ex)
		if not ws.is_empty():
			target = ws[0]
			_yaw = float(ws[1])
	# a pile of the same kind right there takes it: the ghost jumps onto the pile
	_pile = 0
	var row := ItemsDefs.row(kind)
	if bool(row.get("counted", true)) and ItemsDefs.pile_max(kind) > 1 and _word.begins_with("item:"):
		_pile = ItemsExt._pile_near(target, kind, int(h[2]), 0.9)
	if _pile > 0:
		var pr: Array = ItemsExt.rows[_pile]
		var top := ItemsDefs.pile_box(kind, int(pr[ItemsExt.I_QTY])).size.y
		_pos = ItemsExt._row_pos(pr) + Vector3(0, top, 0)
		_yaw = float(pr[ItemsExt.I_YAW])
		_ok = true
	else:
		_pos = target
		_ok = ItemsExt._spot_free(target, ItemsDefs.foot(kind)) and absf(target.y - feet.y) < 3.0
	if CozyExt.ON and CozyWorld.inside(feet):   # --- cozy seat --- a town room is only a visit
		_ok = false
	_ghost.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _pos)
	var mat := _mat_ok if _ok else _mat_bad
	for m: Variant in Toon._all_meshes(_ghost):
		(m as MeshInstance3D).material_override = mat


func _place() -> void:
	if not active:
		return
	_quiet_until = Time.get_ticks_msec() + 450
	if not _ok:
		if CozyExt.ON and _p != null and CozyWorld.inside(_p.global_position):   # --- cozy seat ---
			Events.toast.emit(CozyWorld.NO_LEAVE)
			return
		Events.toast.emit("Something is already lying there - pick a spot beside it.")
		return
	if _pile > 0:
		Game.request("items_add", [_pile])
	else:
		Game.request("items_put", [_pos, _yaw])
	_stop()
