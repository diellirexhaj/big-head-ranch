class_name LodHub
extends Node
## One shared, cheap distance check for the many small cosmetic people and animals (townsfolk, winter
## sitters, wildlife): five times a second it measures how far each of them is from the camera and tells
## the ones that crossed their range: `_lod_far(true)` = out of sight (switch yourself off completely),
## `_lod_far(false)` = coming into view (wake up). Before, every one of them ran its own _process every
## picture just to count down its own timer, also miles away. A sleeping one now costs nothing.
## Wake-ups are spread over pictures (a few per picture), so driving into a busy square does not stall
## one picture. Ranges grow and shrink with the view distance setting (Settings.view_scale()).

const EVERY := 0.2          # seconds between two looks at everybody
const WAKE_PER_FRAME := 3   # more than this coming into view at once wait for the next picture

static var _inst: LodHub

var _items: Array = []      # [node, range (m), far?]
var _t := 0.0
var _wake: Array = []       # entries waiting to wake up


## Watch `n` (must have `func _lod_far(far: bool)`): it is told when the camera is further than
## `range_m` (times the view distance setting) and when it comes back. It starts out awake
## (asleep with start_far: it is woken on the first look if the camera is near).
static func add(n: Node3D, range_m: float, start_far: bool = false) -> void:
	if _inst == null or not is_instance_valid(_inst):
		_inst = LodHub.new()
		_inst.name = "LodHub"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_inst)
	_inst._items.append([n, range_m, start_far])


## Look now (next picture) instead of within EVERY seconds: after a teleport.
static func soon() -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst._t = 0.0


## Tell everybody again on the next look (a LOD switch for measurements changed what "far" means).
static func recheck() -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst._t = 0.0
		for e: Array in _inst._items:
			e[2] = null


func _process(delta: float) -> void:
	# wake-ups left over from the last look go first, a few per picture
	var woke := 0
	while not _wake.is_empty() and woke < WAKE_PER_FRAME:
		var e: Array = _wake.pop_front()
		if is_instance_valid(e[0]) and e[2] != null and not bool(e[2]):
			(e[0] as Node).call("_lod_far", false)
			woke += 1
	_t -= delta
	if _t > 0.0:
		return
	_t = EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var k := Settings.view_scale()
	var i := 0
	while i < _items.size():
		var e: Array = _items[i]
		var n: Node3D = e[0] as Node3D if is_instance_valid(e[0]) else null
		if n == null or not n.is_inside_tree():
			if n == null:
				_items.remove_at(i)
				continue
			i += 1
			continue
		i += 1
		var r := float(e[1]) * k
		var far := at.distance_squared_to(n.global_position) > r * r
		if e[2] != null and far == bool(e[2]):
			continue
		e[2] = far
		if far:
			n.call("_lod_far", true)
		elif woke < WAKE_PER_FRAME:
			n.call("_lod_far", false)
			woke += 1
		else:
			_wake.append(e)
