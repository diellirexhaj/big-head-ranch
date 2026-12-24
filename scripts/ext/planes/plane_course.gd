class_name PlaneCourse
extends Node3D
## Hoops in the sky: a practice course of golden rings to fly through in order, against the clock.
## The map builders set it down with PlaneCourse.make(parent, at, yaw) (first ring `at`, the course runs
## away along yaw and comes back round to the start); the rings are one draw. It only works while the local
## player flies an aircraft (PlaneCtl asks once per picture); nobody else pays anything for it.
## The best time is world state: the pilot's PC sends `planes_course [milliseconds]` when it finishes and the
## host keeps the best one with the pilot's name (PlanesExt.best), saved and sent to late joiners.

const RING_R := 9.0          # ring radius in metres (the widest aircraft is 11 m)
const MIN_MS := 20000        # no honest lap is quicker than this: the host ignores anything faster
## the rings relative to the first one: [metres to the right, metres up, metres ahead]
const RINGS := [[0.0, 0.0, 0.0], [0.0, 12.0, 150.0], [40.0, 26.0, 290.0], [130.0, 34.0, 390.0], [250.0, 30.0, 400.0], [340.0, 22.0, 310.0],
	[360.0, 30.0, 170.0], [300.0, 44.0, 40.0], [190.0, 40.0, -30.0], [80.0, 22.0, -60.0]]

static var inst: PlaneCourse

var points: Array[Vector3] = []
var facing: Array[Vector3] = []
var next := 0
var running := false
var t_ms := 0.0
var _mm: MultiMeshInstance3D
var _mark: MeshInstance3D
var _board: Label3D
var _last_side := 0.0
var lesson := false           # Juno's lesson: rings 1..5 once, then land on the runway (no lap)
var land_wait := 0.0          # seconds left to land after the lesson's last ring


static func make(parent: Node3D, at: Vector3, yaw: float) -> PlaneCourse:
	var c := PlaneCourse.new()
	c.name = "PlaneCourse"
	parent.add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	c._build()
	inst = c
	return c


## Juno's flying lesson: the rings at these world points, flown once in order, then a landing on the runway.
static func make_lesson(parent: Node3D, pts: Array) -> PlaneCourse:
	var c := PlaneCourse.new()
	c.name = "PlaneLesson"
	c.lesson = true
	for q: Vector3 in pts:
		c.points.append(q)
	parent.add_child(c)
	c._build()
	inst = c
	return c


func _build() -> void:
	var b := global_transform.basis
	if points.is_empty():
		for r: Array in RINGS:
			points.append(global_position + b.x * float(r[0]) + Vector3.UP * float(r[1]) - b.z * float(r[2]))
	for i in points.size():
		var a := points[(i - 1 + points.size()) % points.size()]
		var c := points[(i + 1) % points.size()]
		var d := c - a
		if i == 0:
			d = points[1] - points[0]
		elif lesson and i == points.size() - 1:
			d = points[i] - points[i - 1]
		facing.append(d.normalized())
	var torus := TorusMesh.new()
	torus.inner_radius = RING_R - 0.45
	torus.outer_radius = RING_R + 0.45
	torus.rings = 28
	torus.ring_segments = 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = torus
	mm.instance_count = points.size()
	for i in points.size():
		# the torus lies flat (axis = Y): stand it up so its axis points along the flight
		var f := facing[i]
		var x := Vector3.UP.cross(f).normalized()
		var z := x.cross(f).normalized()
		mm.set_instance_transform(i, global_transform.affine_inverse() * Transform3D(Basis(x, f, z), points[i]))
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.material_override = Toon.mat(Color("#d9962b"), 0.0, 0.6)
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm)
	# the ring to fly through next wears a bright inner band
	var band := TorusMesh.new()
	band.inner_radius = RING_R - 1.3
	band.outer_radius = RING_R - 0.7
	band.rings = 28
	band.ring_segments = 6
	_mark = MeshInstance3D.new()
	_mark.mesh = band
	_mark.material_override = Toon.mat(Color("#fff3c4"), 0.0, 1.6)
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	_board = Label3D.new()
	_board.font_size = 220
	_board.pixel_size = 0.012
	_board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_board.modulate = Color("#f6ecda")
	_board.outline_modulate = Color("#3b2a20")
	_board.outline_size = 40
	_board.no_depth_test = false
	if ResourceLoader.exists("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"):
		_board.font = load("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
	add_child(_board)
	_board.global_position = points[0] + Vector3.UP * (RING_R + 3.0)
	_show_next()
	refresh_board()


static func time_text(ms: int) -> String:
	return "%d:%04.1f" % [ms / 60000, float(ms % 60000) / 1000.0]


func refresh_board() -> void:
	if _board == null:
		return
	var best: Dictionary = PlanesExt.best
	var what := "Juno's flying lesson" if lesson else "Hoops course"
	if int(best.get("ms", 0)) > 0:
		_board.text = "%s\nBest: %s  %s" % [what, String(best.get("name", "?")), time_text(int(best.ms))]
	else:
		_board.text = what + ("\nFive rings, then land on the runway" if lesson else "\nFly through the rings!")


func _show_next() -> void:
	var f := facing[next]
	var x := Vector3.UP.cross(f).normalized()
	var z := x.cross(f).normalized()
	_mark.global_transform = Transform3D(Basis(x, f, z), points[next])


## Once per picture while the local player pilots `pl`. Returns a line for the read-out ("" = nothing to say).
func tick(pl: Aircraft, delta: float) -> String:
	if running:
		t_ms += delta * 1000.0
	if land_wait > 0.0:
		land_wait = maxf(land_wait - delta, 0.0)
	var to := pl.global_position + Vector3(0, 1.3, 0) - points[next]
	var side := to.dot(facing[next])
	var crossed := _last_side < 0.0 and side >= 0.0
	_last_side = side
	if crossed and (to - facing[next] * side).length() < RING_R - 0.6:
		if lesson and next == points.size() - 1:
			var lms := int(t_ms)
			Game.request("planes_course", [lms])
			Events.toast.emit("All five rings in %s! Now land on the runway." % time_text(lms))
			running = false
			land_wait = 240.0
			next = 0
			_last_side = 0.0
			_show_next()
			return "Lesson: now land on the runway"
		if next == 0:
			if running and t_ms > 1000.0:
				# back through the first ring: the lap is done (and the next one starts)
				var ms := int(t_ms)
				var old := int(PlanesExt.best.get("ms", 0))
				Events.toast.emit("Hoops course: %s%s" % [time_text(ms), "  -  new best!" if (old <= 0 or ms < old) else ""])
				Game.request("planes_course", [ms])
			running = true
			t_ms = 0.0
		next = (next + 1) % points.size()
		_last_side = 0.0
		_show_next()
	elif running and t_ms > 600000.0:
		running = false   # flown away: the clock stops
		next = 0
		_show_next()
	if running:
		return "%s  %d / %d   %s" % ["Lesson" if lesson else "Hoops", next if next != 0 else points.size(), points.size(), time_text(int(t_ms))]
	if land_wait > 0.0:
		return "Lesson: now land on the runway"
	if pl.global_position.distance_to(points[0]) < (500.0 if lesson else 260.0) and next == 0 and not (lesson and PlanesExt.lesson):
		return "Juno's lesson: fly through the first ring to start" if lesson else "Hoops course: fly through the first ring to start the clock"
	return ""


func _exit_tree() -> void:
	if inst == self:
		inst = null
