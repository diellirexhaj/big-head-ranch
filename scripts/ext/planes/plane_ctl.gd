class_name PlaneCtl
extends Node
## The one node of the planes seat in the world. It does nothing at all until the local player sits in an
## aircraft: then it shows the slim flying read-out and runs it once per picture; it stops again on leaving.

var hud: PlaneHud
var plane: Aircraft
var _seen_landings := 0


func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	set_process_input(false)
	Events.local_player_vehicle_changed.connect(_on_vehicle)
	if PlanesExt.ON:
		Game.state_loaded.connect(PlanesExt.ensure_fleet)
		Game.day_started.connect(func(_d: int) -> void: PlanesExt.ensure_fleet())   # new freight orders each morning
		PlanesExt.ensure_fleet.call_deferred()


func _on_vehicle(v: Node) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if v is Aircraft:
		plane = v as Aircraft
		if hud == null:
			hud = PlaneHud.new()
			hud.name = "PlaneHud"
			add_child(hud)
		hud.enter(plane, p != null and p.seat_index == 0)
		_seen_landings = plane.landings
		PlaneCam.enter(p, plane)
		set_process(true)
		set_process_unhandled_input(true)
		set_process_input(true)
	else:
		if plane != null:
			PlaneCam.release(p, plane)
		plane = null
		if hud:
			hud.leave()
		set_process(false)
		set_process_unhandled_input(false)
		set_process_input(false)


## F1 while sitting in an aircraft: the plane's own key card (the game's help card is for the ground).
func _input(event: InputEvent) -> void:
	if plane == null or hud == null or not event.is_action_pressed("toggle_help"):
		return
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui != null and String(gui.get("open_panel")) != "":
		return   # a card of the game is open: F1 belongs to it
	hud.toggle_full()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if plane == null or not is_instance_valid(plane):
		_on_vehicle(null)
		return
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or p.seat_vehicle != plane:
		return
	var line := ""
	var course := PlaneCourse.inst if (PlaneCourse.inst != null and is_instance_valid(PlaneCourse.inst)) else null
	if p.seat_index == 0 and course != null:
		line = course.tick(plane, delta)
	if p.seat_index == 0 and plane.landings != _seen_landings:
		# a touchdown on a strip: the host tells the story ("landed"), and the lesson ends with one on the runway
		_seen_landings = plane.landings
		var strip := Northwind.strip_at(plane.global_position)
		if strip != "":
			Game.request("planes_landed", [strip])
			if course != null and course.lesson and course.land_wait > 0.0 and strip == "air_strip":
				course.land_wait = 0.0
				Game.request("planes_lesson", [])
				Events.toast.emit("Lesson done - well flown!")
	hud.tick(plane, p.seat_index == 0, delta, line)


## P in an aircraft: move to the next free seat (the host decides; the pilot's seat only while it stands).
func _unhandled_input(event: InputEvent) -> void:
	if plane == null or not is_instance_valid(plane) or not event.is_action_pressed("change_seat"):
		return
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null or p.seat_vehicle != plane or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var arr: Array = Game.seats.get(String(plane.name), [])
	for k in range(1, arr.size()):
		var i := (p.seat_index + k) % arr.size()
		if int(arr[i]) == 0:
			Game.request("planes_seat", [String(plane.name), i])
			return
	Events.toast.emit("No free seat to move to.")
