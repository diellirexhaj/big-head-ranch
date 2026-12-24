extends Node3D
## Button, Grandpa's old dog (design 19, SHOULD). Every PC moves its own Button from the shared story
## state, so nothing is sent while he walks: the host keeps only who he follows (story flag "dog", a peer)
## and a counter for "show me" ("dog_go"). Wave (G) and he comes to you; wave again while he is with you
## and he trots a few steps toward the story's goal, waits, and comes back (a living arrow). When his
## friend sleeps or leaves he goes home: the porch by day, the stove at night. E: pet him.
## Built by story_hud.gd (loaded at run time, so the story never depends on him).

const MODEL := "husky"     ## the wildlife set's dog (HumanBody char)
const WALK := 1.4
const TROT := 3.2
const RUN := 6.5
const NEAR := 2.2          ## how close he keeps to his friend
const CATCH_UP := 45.0     ## further than this (his friend drove off): he is simply there next time

var body: HumanBody
var _go_seen := 0
var _show_t := 0.0
var _show_at := Vector3.ZERO
var _spd := 0.0
var _acc := 0.0
var _home_at := Vector3.INF
var _home_t := 0.0


func _ready() -> void:
	name = "StoryButton"
	if not HumanBody.available():
		queue_free()
		return
	body = HumanBody.new()
	add_child(body)
	body.build({"char": MODEL})
	Props.set_vis_range(body, 110.0)
	var h := _home()
	if h == Vector3.INF:
		queue_free()
		return
	global_position = h
	rotation.y = PI * 0.5
	_go_seen = int(StoryState.flags.get("dog_go", 0))
	Interactable.make(self, global_position + Vector3(0, 0.6, 0), 2.0, _prompt, _pet, "StoryPetButton")


## The porch by day, by the stove at night (a little to the side of the spot, so he is not in a doorway).
func _home() -> Vector3:
	var night := Game.hour() >= 21.0 or Game.hour() < 6.5
	var at := StoryDefs.spot("cabin_stove" if night else "porch_chair")
	if at == Vector2.INF:
		at = StoryDefs.spot("cabin_door")
	if at == Vector2.INF:
		return Vector3.INF
	at += Vector2(3.0, 2.5)
	return Vector3(at.x, MapBuilder.height(at.x, at.y), at.y)


func _prompt(_p: Node) -> String:
	return "E: Pet Button"


func _pet(_p: Node) -> void:
	_petted()


func _petted() -> void:
	const SAYS := ["Button wags. He thinks you are doing fine.", "Button leans on your leg. That is a yes.",
		"Button sighs happily. Grandpa used to scratch right there.", "Button rolls over. The snow is his now."]
	Events.toast.emit(SAYS[randi() % SAYS.size()])
	if body:
		body.play_emote("eat")


func _process(delta: float) -> void:
	if body == null:
		return
	var follow := int(StoryState.flags.get("dog", 0))
	var lead: Node3D = Game._player_node(follow) if follow > 0 else null
	var go := int(StoryState.flags.get("dog_go", 0))
	if go != _go_seen:
		_go_seen = go
		var tg: Variant = StoryExt.hud().get("target", Vector3.ZERO)
		if lead != null and tg is Vector3 and tg != Vector3.ZERO:
			var dir: Vector3 = (tg as Vector3) - lead.global_position
			dir.y = 0.0
			if dir.length() > 3.0:
				_show_at = lead.global_position + dir.normalized() * minf(10.0, dir.length() - 1.0)
				_show_t = 6.0
	_home_t -= delta
	if _home_t <= 0.0:      # home moves only at dusk and dawn: look it up once a second
		_home_t = 1.0
		_home_at = _home()
	var target := _home_at
	var speed := WALK
	var stop := 0.4
	if _show_t > 0.0:
		_show_t -= delta
		target = _show_at
		speed = TROT
	elif lead != null and is_instance_valid(lead) and lead.get("seat_vehicle") != null:
		target = global_position      # his friend drives: he sits and waits, and catches up when they get out
	elif lead != null and is_instance_valid(lead):
		var lp := lead.global_position
		var dist := Vector2(lp.x - global_position.x, lp.z - global_position.z).length()
		if dist > CATCH_UP:
			var back := Vector3(sin(lead.rotation.y), 0.0, cos(lead.rotation.y)) * -3.0
			global_position = lp + back
			dist = 3.0
		target = lp
		stop = NEAR
		speed = RUN if dist > 8.0 else TROT if dist > 4.0 else WALK
	if target == Vector3.INF:
		return
	var to := target - global_position
	to.y = 0.0
	var d := to.length()
	var want_spd := 0.0
	if d > stop:
		var want := atan2(to.x, to.z)
		rotation.y = rotate_toward(rotation.y, want, 5.0 * delta)
		if absf(angle_difference(rotation.y, want)) < 1.0:
			want_spd = minf(speed, (d - stop) * 2.5 + 0.6)
	_spd = move_toward(_spd, want_spd, 8.0 * delta)
	if _spd > 0.01:
		global_position += Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * _spd * delta
		global_position.y = MapBuilder.height(global_position.x, global_position.z)
	# standing still: the idle pose a few times a second is plenty
	_acc += delta
	if _spd < 0.01 and _acc < 0.1:
		return
	body.animate(_acc, Vector3(0, 0, _spd), true, "walk", "")
	_acc = 0.0
