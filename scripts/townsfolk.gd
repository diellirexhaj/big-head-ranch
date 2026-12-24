class_name Townsfolk
extends Node3D
## Cosmetic townsfolk who stroll around an area, stop, wave and chat. Local-only (no networking);
## appearance and names come from a fixed seed so everybody sees the same people.

const NAMES := ["Ada", "Bram", "Cleo", "Dot", "Ezra", "Fern", "Gus", "Hazel", "Iggy", "June", "Kip", "Lulu", "Moss", "Nell", "Otto", "Pip", "Rue", "Sal", "Tilly", "Wren", "Yuri", "Zola"]
const LINES := ["Merry Christmas, rancher!", "Have you seen the big tree on the square?", "Mind the ice on Frosty Pond!", "Mayor Mabel needs Christmas trees!", "The diner's hot cocoa is the best.", "I heard Coach Comet's record is unbeatable.", "Snowball fight at noon? You're on!", "Your ranch stand had lovely carrots!", "Brrr... I should've worn a scarf.", "Happy holidays from Old Town!"]

var area: Rect2
var rig: CharacterRig
var target := Vector3.ZERO
var idle_t := 0.0
var speed := 1.3
var npc_name := ""
var interact_radius := 2.2
var _rng := RandomNumberGenerator.new()
var _vel := Vector3.ZERO
var _leg_from := Vector3.ZERO   # where this stroll started (ground height is looked up once per stroll:
var _leg_len := 1.0             # MapBuilder.height() is far too slow to call every frame for a crowd)
# animation LOD (a crowd of skinned people is the most expensive thing in town):
# near = animated every frame; 32-75 m = HumanBody steps the animation ~12 times a second and we only
# call animate() that often; out of sight (LodHub) = asleep: no _process, no animation, no shadow
const VIS_RANGE := 75.0
const SHADOW_RANGE := 40.0
const STEP := 0.083              # seconds between two animate() calls while HumanBody steps (mid distance)
static var lod_enabled := true:  # --shot perfprof switches this off to measure the difference
	set(v):
		lod_enabled = v
		LodHub.recheck()
const TURN_RATE := 3.4               # radians a second: half a turn takes about a second
static var smooth_turn := true   # --shot motion switches this off for its before/after strips
var _far := false
var _lod_t := 0.0
var _spd := 0.0                  # walking speed right now (eases in and out)
var _turning := false           # turning round on the spot before setting off
var _anim_acc := 0.0
var _shadows := true


static func spawn_crowd(parent: Node3D, area: Rect2, count: int, seed_base: int) -> void:
	if OS.get_cmdline_user_args().has("--no-folk"):
		return
	if MapBuilder.framed != "":   # --- rh1 seat --- a re-housed place's frame: walkers would read today's ground; the new
		return                    # map's own crowds walk its sidewalks (MapPlan.crowds())
	for i in count:
		var t := Townsfolk.new()
		t._rng.seed = seed_base + i * 7919
		t.area = area
		parent.add_child(t)
		t._setup()


func _setup() -> void:
	npc_name = NAMES[_rng.randi() % NAMES.size()]
	name = "Folk_%s_%d" % [npc_name, get_index()]
	var app := {
		"body": _rng.randi() % 2,
		"skin": Settings.SKIN_TONES[_rng.randi() % Settings.SKIN_TONES.size()],
		"hair": Settings.HAIR_STYLES[_rng.randi() % 5],
		"hair_color": Settings.HAIR_COLORS[_rng.randi() % Settings.HAIR_COLORS.size()],
		"eye_color": "#2b3a8c",
		"top": "sweater" if _rng.randf() < 0.4 else "tee_overalls",
		"shirt": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"pants": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"shoes": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"hat": ["beanie", "santa", "cap", "cowboy", "elf", "antlers", "none"][_rng.randi() % 7],
		"hat_color": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"facial": Settings.FACIAL[_rng.randi() % Settings.FACIAL.size()] if _rng.randf() < 0.3 else "none",
		"glasses": _rng.randf() < 0.25,
		"scarf": _rng.randf() < 0.5,
		"char": HumanBody.PEOPLE[_rng.randi() % HumanBody.PEOPLE.size()] if _rng.randf() < 0.85 else ["shiba", "husky"][_rng.randi() % 2],
	}
	rig = CharacterRig.new()
	rig.rotation.y = PI
	add_child(rig)
	rig.build(app)
	Props.set_vis_range(rig, VIS_RANGE)
	_lod_t = _rng.randf() * 0.3   # spread the distance checks over frames
	position = _random_point()
	_new_target()
	speed = _rng.randf_range(0.9, 1.6)
	add_to_group("interactable")
	# "far" starts a little after the draw distance (which has an 8 % fade-out margin), so nobody
	# who is still drawn is ever asleep
	LodHub.add(self, VIS_RANGE * 1.12)


func _new_target() -> void:
	_leg_from = position
	target = _random_point()
	_leg_len = maxf(0.1, Vector2(target.x - position.x, target.z - position.z).length())


func _random_point() -> Vector3:
	var x := _rng.randf_range(area.position.x, area.end.x)
	var z := _rng.randf_range(area.position.y, area.end.y)
	var par := get_parent() as Node3D
	if par != null and par.is_inside_tree() and par.global_transform != Transform3D.IDENTITY and not MapBuilder.frame_on:
		# --- rh2 seat --- a crowd of a re-housed place: its area is in the place's own numbers; ask the ground in the world
		var w := par.to_global(Vector3(x, 0.0, z))
		return Vector3(x, par.to_local(Vector3(w.x, MapBuilder.height(w.x, w.z), w.z)).y, z)
	if MapBuilder.frame_on:   # --- rh2 seat --- in a re-housed place's frame the ground may lie below 0
		return Vector3(x, MapBuilder.height(x, z), z)
	return Vector3(x, maxf(MapBuilder.height(x, z), 0.06), z)


func get_prompt(_p: Node) -> String:
	return "E: Say hi to %s" % npc_name


func interact(p: Node) -> void:
	rig.play_emote("wave")
	idle_t = 3.0
	var to: Vector3 = (p as Node3D).global_position - global_position
	rotation.y = atan2(-to.x, -to.z)
	Events.toast.emit("%s: \"%s\"" % [npc_name, LINES[_rng.randi() % LINES.size()]])


## LodHub: out of sight = asleep (no _process, AnimationPlayer + skeleton stopped, no shadow); the
## stroll goes on from where it stopped when the camera comes back.
func _lod_far(far: bool) -> void:
	if not lod_enabled:
		far = false
	_far = far
	_set_frozen(far)
	if far:
		_set_shadows(false)
	else:
		_lod_t = 0.0      # shadow decided on the first picture awake
		_anim_acc = STEP  # and the pose too
	set_process(not far)


func _update_lod() -> void:
	var cam := get_viewport().get_camera_3d()
	var d2 := 0.0 if cam == null else cam.global_position.distance_squared_to(global_position)
	_set_shadows(d2 < SHADOW_RANGE * SHADOW_RANGE or not lod_enabled)


## Far away (and invisible): stop the AnimationPlayer + skeleton completely.
func _set_frozen(on: bool) -> void:
	var hb: Node = rig.human if rig else null
	if hb == null:
		return
	var want := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if hb.process_mode != want:
		hb.process_mode = want


func _set_shadows(on: bool) -> void:
	if on == _shadows or rig == null:
		return
	_shadows = on
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in rig.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = mode


## How fast a stroller (person or animal) may walk right now: stand and turn while the target is
## well off to the side or behind, speed up over about a third of a second, slow down for the last
## steps. `off` = angle to the target in radians, `left` = metres still to go.
static func stroll_speed(cur: float, top: float, off: float, left: float, delta: float) -> float:
	var goal := top * clampf(1.0 - (off - 0.15) / 0.3, 0.0, 1.0) * clampf(left / 0.4, 0.25, 1.0)
	return move_toward(cur, goal, top / 0.3 * delta)


func _process(delta: float) -> void:
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = 0.3
		_update_lod()
	var far := _far
	_turning = false
	if idle_t > 0.0:
		idle_t -= delta
		# the last half step eases out instead of freezing mid-stride
		_spd = move_toward(_spd, 0.0, speed / 0.3 * delta) if (smooth_turn and not far) else 0.0
		_vel = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * _spd
		position += _vel * delta
	else:
		var to := target - position
		to.y = 0.0
		if to.length() < 0.5:
			idle_t = _rng.randf_range(1.5, 7.0)
			_new_target()
			if _rng.randf() < 0.15:
				rig.play_emote("wave")
			if smooth_turn and not far:
				position += _vel * delta   # no one-frame halt on arrival: the pause eases the step out
		else:
			var want := atan2(-to.x, -to.z)
			if far or not smooth_turn:
				_spd = speed
				_vel = to.normalized() * speed
				rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-5.0 * delta))
			else:
				# turn first, then walk where the body points: no sideways or backwards glide, and
				# no jump from standing to full speed
				var diff := angle_difference(rotation.y, want)
				rotation.y += clampf(diff, -TURN_RATE * delta, TURN_RATE * delta)
				var off := absf(angle_difference(rotation.y, want))
				_turning = off > 0.3
				_spd = stroll_speed(_spd, speed, off, to.length() - 0.5, delta)
				_vel = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * _spd
			position += _vel * delta
			var left := Vector2(target.x - position.x, target.z - position.z).length()
			position.y = lerpf(target.y, _leg_from.y, clampf(left / _leg_len, 0.0, 1.0))
	if not far:
		# mid distance: HumanBody only moves the animation on ~12 times a second anyway, so the body's
		# bookkeeping runs at that rate too (the walk itself above stays smooth every picture)
		var hb := rig.human
		if hb != null and hb._lod > 0 and lod_enabled:
			_anim_acc += delta
			if _anim_acc < STEP:
				return
			delta = _anim_acc
		_anim_acc = 0.0
		var shown := rig.global_transform.basis.inverse() * _vel
		if _turning and shown.length() < 0.4:
			shown = Vector3(0.0, 0.0, 0.4)   # small steps on the spot while turning round
		rig.animate(delta, shown, true, "walk")
