class_name Sprint
extends Node3D
## "Snowy Sprint" time trial around the loop road. Runs locally for the local driver;
## the finish time is reported to the host, which keeps best times and the record.

const CHECKPOINTS := 10
const START_T := PI * 0.5
const RADIUS := 11.0

var racing := false
var next_cp := 0
var time := 0.0
var last_time := 0.0
var start_marker: Node3D
var cp_marker: Node3D
var _cooldown := 0.0


func _ready() -> void:
	start_marker = _arch(Color("#e74c3c"), "SNOWY SPRINT  ·  START / FINISH")
	start_marker.global_position = _cp_pos(0)
	start_marker.rotation.y = _cp_yaw(0)
	cp_marker = _arch(Color("#2ecc71"), "")
	cp_marker.visible = false


func _cp_t(i: int) -> float:
	return START_T + float(i) / float(CHECKPOINTS) * TAU


## --- map seat --- the course: today's loop road, on the new map the ring highway (MapPlan.ring_point)
func _course(t: float) -> Vector2:
	return MapPlan.ring_point(t) if MapPlan.on() else MapBuilder.loop_point(t)


func _cp_pos(i: int) -> Vector3:
	var p := _course(_cp_t(i))
	return Vector3(p.x, MapPlan.surface_height(p.x, p.y) if MapPlan.on() else MapBuilder.height(p.x, p.y), p.y)


func _cp_yaw(i: int) -> float:
	var a := _course(_cp_t(i) - 0.01)
	var b := _course(_cp_t(i) + 0.01)
	var d := b - a
	return atan2(d.x, d.y)


func _arch(col: Color, label: String) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	for side in [-1, 1]:
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25
		cm.bottom_radius = 0.3
		cm.height = 6.0
		post.mesh = cm
		post.material_override = Toon.mat(col, 0.5, 0.6)
		post.position = Vector3(side * 6.5, 3.0, 0)
		root.add_child(post)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(13.5, 0.8, 0.5)
	bar.mesh = bm
	bar.material_override = Toon.mat(col, 0.8, 0.6)
	bar.position = Vector3(0, 6.0, 0)
	root.add_child(bar)
	if label != "":
		var l := Label3D.new()
		l.text = label
		l.font_size = 72
		l.pixel_size = 0.012
		l.outline_size = 14
		l.position = Vector3(0, 6.0, 0.3)
		l.double_sided = true
		l.modulate = Color("#fff6d6")
		l.outline_modulate = Color("#7a1f1a")
		root.add_child(l)
	return root


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null:
		return
	var driving := p.seat_vehicle != null and p.seat_index == 0
	if not driving:
		if racing:
			_cancel("You left the vehicle - Snowy Sprint cancelled.")
		return
	var pos := (p.seat_vehicle as Node3D).global_position
	if not racing:
		if _cooldown <= 0.0 and pos.distance_to(_cp_pos(0)) < RADIUS:
			racing = true
			next_cp = 1
			time = 0.0
			Events.big_message.emit("SNOWY SPRINT!", "Drive through every green arch around the loop and back to the start!")
			_show_cp()
		return
	time += delta
	if time > 300.0:
		_cancel("Snowy Sprint timed out.")
		return
	if pos.distance_to(_cp_pos(next_cp % CHECKPOINTS)) < RADIUS:
		if next_cp >= CHECKPOINTS:
			racing = false
			last_time = time
			_cooldown = 5.0
			cp_marker.visible = false
			Events.big_message.emit("FINISH!", "Lap time: %.2f s" % time)
			Game.request("mission", ["sprint", "finish", time])
			return
		next_cp += 1
		_show_cp()
		var w := get_tree().get_first_node_in_group("world")
		if w:
			w.play_sfx("pop", pos)


func _show_cp() -> void:
	var idx := next_cp % CHECKPOINTS
	if idx == 0:
		cp_marker.visible = false
		return
	cp_marker.visible = true
	cp_marker.global_position = _cp_pos(idx)
	cp_marker.rotation.y = _cp_yaw(idx)


func _cancel(msg: String) -> void:
	racing = false
	cp_marker.visible = false
	_cooldown = 3.0
	Events.toast.emit(msg)


func target_pos() -> Vector3:
	if not racing:
		return Vector3.INF
	return _cp_pos(next_cp % CHECKPOINTS)
