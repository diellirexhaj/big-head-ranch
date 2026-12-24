class_name FarmMilk
extends FarmSession
## Farm seat: milking a cow by hand. The player sits on a little stool beside her and sees bucket, udder
## and two hands up close. Left and right hand squeeze in turn; a calm rhythm fills the bucket in visible
## streams. Rushing or dawdling makes her restless: first a moo and a flick of the tail, then a step,
## and at worst she kicks the bucket and some milk is lost.
## Only "start", "stop" and the short result (quality, kicks) go to the host (see FarmExt.handle).

const STOOL_SIDE := 0.92      # how far beside the cow the stool stands
const STOOL_H := 0.3
const SQUEEZES := 16.0        # calm squeezes for a full bucket
const BEAT_LO := 0.36         # two squeezes closer together than this = rushing
const BEAT_SLOW := 1.6        # nothing for this long = dawdling
const BUCKET_H := 0.26
const BELLY_K := 0.5          # where her belly ends, as a part of her height
const TEAT_LEN := 0.115
const SQUEEZE_SEC := 0.34

var cow: Animal = null
var sx := 1.0                 # which side of the cow the milker sits on
var fill := 0.0               # 0..1
var restless := 0.0           # 0..1
var kicks := 0
var good := 0
var total := 0
var _last_hand := -1
var _since := 0.6
var _blocked := 0.0           # after a kick the bucket has to be set up again
var _cue := 0                 # 0 calm, 1 warned, 2 stepped
var _auto_t := 0.0
var _auto_rush := 0.0
var _u_y := 0.5               # height of the udder over the ground
var _u_z := 0.3               # how far behind the middle of the cow
var _hands: Array[Node3D] = []
var _hand_k: Array[float] = [0.0, 0.0]
var _hand_home: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _streams: Array[MeshInstance3D] = []
var _stream_t: Array[float] = [0.0, 0.0]
var _teats: Array[Node3D] = [null, null]
var _say_hold := 0.0
var _bucket: Node3D = null
var _milk: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _ring_t := 0.0
var _tail: Node3D = null
var _tail_t := 0.0
var _step_k := 0.0
var _m_fill: Meter = null
var _m_mood: Meter = null
var _beat: Beat = null


## Where things are around a cow, the same for the milker and for friends who watch.
## Returns the frame (x = towards the milker, y = up) and the udder spot in that frame.
static func frame_of(c: Animal, side: float) -> Transform3D:
	var yaw := c.global_rotation.y + (PI if side < 0.0 else 0.0)
	return Transform3D(Basis(Vector3.UP, yaw), c.global_position)


static func side_of(c: Animal, from: Vector3) -> float:
	return -1.0 if c.to_local(from).x < 0.0 else 1.0


static func udder_y(c: Animal) -> float:
	return clampf(c._size.y * c.visual.scale.y * BELLY_K - 0.1, 0.36, 0.9)


static func udder_z(c: Animal) -> float:
	return clampf(c._size.z * c.visual.scale.z * 0.17, 0.15, 0.5)


## The stool and (for friends) the bucket: plain props FarmCtl puts beside a claimed cow.
static func build_props(parent: Node3D, c: Animal, side: float, with_bucket: bool) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.global_transform = frame_of(c, side)
	var uz := udder_z(c) * side
	make_stool(n, Vector3(STOOL_SIDE, 0.0, uz))
	if with_bucket:
		make_udder(n, udder_y(c), uz)
		var b := make_bucket(n)
		b.position = Vector3(0.04, 0.0, uz)
		tube(b, 0.15, 0.15, 0.012, Color("#fbf6e6"), Vector3(0, BUCKET_H * 0.55, 0))
	return n


## Her udder with four teats, hanging from the belly. Returns the two teats nearest to the milker
## (first the one at +z, then the one at -z): the hands hold those.
static func make_udder(parent: Node3D, y: float, z: float) -> Array[Node3D]:
	var rose := Color("#e8b596")
	var near: Array[Node3D] = [null, null]
	ball(parent, 0.11, rose, Vector3(0, y + 0.03, z), Vector3(1.05, 0.85, 1.22))
	for ix in 2:
		for iz in 2:
			var teat := Node3D.new()
			teat.position = Vector3(0.05 if ix == 0 else -0.05, y - 0.07, z + (0.065 if iz == 0 else -0.065))
			parent.add_child(teat)
			rod(teat, Vector3(0, 0.035, 0), Vector3(0, -TEAT_LEN, 0), 0.019, rose.darkened(0.08))
			ball(teat, 0.0165, rose.darkened(0.2), Vector3(0, -TEAT_LEN - 0.012, 0))
			if ix == 0:
				near[iz] = teat
	return near


## A three-legged milking stool, STOOL_H high, standing at `at` (ground level).
static func make_stool(parent: Node3D, at: Vector3) -> Node3D:
	var st := Node3D.new()
	st.name = "Stool"
	st.position = at
	parent.add_child(st)
	var wood := Color("#a8743f")
	var dark := wood.darkened(0.22)
	tube(st, 0.165, 0.175, 0.045, wood, Vector3(0, STOOL_H - 0.0225, 0))
	tube(st, 0.178, 0.178, 0.014, dark, Vector3(0, STOOL_H - 0.04, 0))
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.5
		var a2 := TAU * float(i + 1) / 3.0 + 0.5
		var foot := Vector3(cos(a) * 0.17, 0.0, sin(a) * 0.17)
		var head := Vector3(cos(a) * 0.09, STOOL_H - 0.045, sin(a) * 0.09)
		var foot2 := Vector3(cos(a2) * 0.17, 0.0, sin(a2) * 0.17)
		var head2 := Vector3(cos(a2) * 0.09, STOOL_H - 0.045, sin(a2) * 0.09)
		rod(st, foot, head, 0.02, dark)
		rod(st, foot.lerp(head, 0.42), foot2.lerp(head2, 0.42), 0.011, wood)
	return st


## A wooden milking pail: staves, two iron hoops, a rolled rim, ears and a bail handle with a grip.
static func make_bucket(parent: Node3D) -> Node3D:
	var b := Node3D.new()
	b.name = "Bucket"
	parent.add_child(b)
	var wood := Color("#b98a52")
	var iron := Color("#4b5058")
	tube(b, 0.17, 0.13, BUCKET_H, wood, Vector3(0, BUCKET_H * 0.5, 0), false)
	var inner := tube(b, 0.162, 0.122, BUCKET_H - 0.012, wood.darkened(0.3), Vector3(0, BUCKET_H * 0.5 + 0.006, 0), false)
	(inner.mesh as CylinderMesh).flip_faces = true
	tube(b, 0.124, 0.124, 0.012, wood.darkened(0.36), Vector3(0, 0.012, 0))
	# the gaps between the staves
	for i in 12:
		var a := TAU * float(i) / 12.0
		rod(b, Vector3(cos(a) * 0.1315, 0.012, sin(a) * 0.1315), Vector3(cos(a) * 0.1705, BUCKET_H - 0.012, sin(a) * 0.1705), 0.0032, wood.darkened(0.4))
	var rings: Array = [[BUCKET_H, 0.171, 0.01, wood.lightened(0.16)], [BUCKET_H * 0.7, 0.16, 0.0065, iron], [BUCKET_H * 0.26, 0.142, 0.0065, iron]]
	for ring: Array in rings:
		var tm := TorusMesh.new()
		tm.inner_radius = float(ring[1]) - float(ring[2])
		tm.outer_radius = float(ring[1]) + float(ring[2])
		tm.rings = 28
		tm.ring_segments = 8
		var col: Color = ring[3]
		mesh(b, tm, Toon.mat(col, 0.0), Vector3(0, float(ring[0]), 0))
	# the bail handle rests on the far rim
	var hr := 0.186
	var tilt := PI * 0.5 + 0.3
	var prev := Vector3.ZERO
	for i in 11:
		var a := PI * float(i) / 10.0
		var pt := Vector3(-sin(tilt) * hr * sin(a), BUCKET_H - 0.022 + cos(tilt) * hr * sin(a), hr * cos(a))
		if i > 0:
			rod(b, prev, pt, 0.0055, iron)
		prev = pt
	for e: float in [-1.0, 1.0]:
		ball(b, 0.016, iron, Vector3(0, BUCKET_H - 0.022, e * 0.176), Vector3(1.0, 1.0, 0.6))
	var grip_at := Vector3(-sin(tilt) * hr, BUCKET_H - 0.022 + cos(tilt) * hr, 0.0)
	rod(b, grip_at + Vector3(0, 0, -0.04), grip_at + Vector3(0, 0, 0.04), 0.012, wood.lightened(0.1))
	return b


func begin() -> void:
	kind = "milk"
	sx = side_of(cow, player.global_position)
	_u_y = udder_y(cow)
	_u_z = udder_z(cow) * sx
	global_transform = frame_of(cow, sx)
	_build_scene()
	super.begin()
	say("Left, right, left, right - nice and calm.")
	keys("Left / right mouse button  ·  Q / E  ·  LT / RT        Esc or walk away: stand up")
	SoundDirector.at("seat", seat_pos(), -4.0)


func seat_pos() -> Vector3:
	return global_transform * Vector3(STOOL_SIDE, STOOL_H, _u_z)


func seat_yaw() -> float:
	var d := -global_transform.basis.x
	return atan2(-d.x, -d.z)


func cam_goal() -> Transform3D:
	# low, under her belly: the udder hangs into the top of the picture, the pail stands below it
	var from := global_transform * Vector3(0.86, _u_y - 0.02 + _step_k * 0.012, _u_z + 0.05)
	var to := global_transform * Vector3(0.0, _u_y - 0.27, _u_z)
	return Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)


func _fill_panel(v: VBoxContainer) -> void:
	_beat = Beat.new()
	v.add_child(_beat)
	_m_fill = Meter.new("Bucket", true)
	v.add_child(_m_fill)
	_m_mood = Meter.new("Restless", false)
	v.add_child(_m_mood)


func _build_scene() -> void:
	_teats = make_udder(self, _u_y, _u_z)
	_bucket = make_bucket(self)
	_bucket.position = Vector3(0.04, 0.0, _u_z)
	_milk = tube(_bucket, 0.13, 0.13, 0.012, Color("#fbf6e6"), Vector3(0, 0.03, 0))
	_milk.visible = false
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.028
	ring_mesh.outer_radius = 0.035
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 6
	_ring = mesh(_bucket, ring_mesh, Toon.mat(Color("#ffffff"), 0.0), Vector3(0, 0.05, 0))
	_ring.visible = false
	# two hands on the two teats nearest to the milker; on screen the left hand is at +z
	for side in 2:
		var teat := _teats[side]
		var at := teat.position + Vector3(0, -TEAT_LEN * 0.5, 0)
		var from := Vector3(0.9, _u_y - 0.38, at.z + (0.25 if side == 0 else -0.25))
		var h := make_hand(self, at, from, 1.0 if side == 0 else -1.0, 0.026)
		_hands.append(h)
		_hand_home[side] = at
		var st := tube(self, 0.008, 0.013, 1.0, Color("#fffdf4"), Vector3.ZERO)
		st.visible = false
		_streams.append(st)
	# her tail: hangs behind her and lashes over when she has had enough
	_tail = Node3D.new()
	_tail.position = Vector3(0.0, _u_y + 0.72, _u_z + sx * 0.58)
	add_child(_tail)
	rod(_tail, Vector3.ZERO, Vector3(0, -0.62, 0), 0.017, Color("#8a5a2b"))
	ball(_tail, 0.05, Color("#efe6d2"), Vector3(0, -0.7, 0), Vector3(0.75, 1.7, 0.75))


func hand(side: int, down: bool) -> void:
	if not down or finished or _blocked > 0.0 or _cam_t < 0.6:
		return
	squeeze(side)


## One squeeze with the left (0) or right (1) hand.
func squeeze(side: int) -> void:
	total += 1
	_hand_k[side] = 1.0
	var calm := side != _last_hand and _since >= BEAT_LO
	if calm:
		good += 1
		fill += 1.0 / SQUEEZES
		restless = maxf(0.0, restless - 0.07)
		_stream_t[side] = 0.3
		_ring_t = 1.0
		Burst.spawn(get_parent(), global_transform * Vector3(0.04, 0.05 + fill * (BUCKET_H - 0.06), _u_z), Color("#fffdf4"), 4, 0.5, 0.022, 0.3, -3.0, 0.0)
		SoundDirector.at("bucket", global_transform * Vector3(0.04, 0.2, _u_z), -7.0, lerpf(1.5, 0.95, fill))
	else:
		fill += 0.25 / SQUEEZES
		restless += 0.2 if side != _last_hand else 0.12
		_stream_t[side] = 0.1
		_tell("Too fast - she does not like that." if side != _last_hand else "The other hand now.", 1.3)
	_last_hand = side
	_since = 0.0
	if fill >= 1.0:
		_finish()


func _finish() -> void:
	fill = 1.0
	var quality := clampi(int(round(100.0 * float(good) / float(maxi(1, total)))) - 10 * kicks, 0, 100)
	sent_done = true
	Game.request("farm_milk_done", [id, quality, kicks])
	if FarmExt.milk_bonus(quality, kicks, alive_t) > 0:
		goodbye("A full bucket, and not a drop spilled.")
	elif kicks > 0:
		goodbye("A full bucket in the end. She was not amused.")
	else:
		goodbye("A full bucket.")
	SoundDirector.at("pop", global_transform * Vector3(0.04, 0.3, _u_z), -4.0)


func _process(delta: float) -> void:
	if not is_instance_valid(cow) or not is_instance_valid(player):
		if ctl != null:
			ctl.call("end_session", true)
		return
	global_transform = frame_of(cow, sx)
	super._process(delta)
	_since += delta
	_blocked = maxf(0.0, _blocked - delta)
	if not finished:
		if auto:
			_auto(delta)
		_say_hold = maxf(0.0, _say_hold - delta)
		if _since > BEAT_SLOW and _cam_t >= 1.0 and total > 0:
			restless += 0.16 * delta
			if _say_hold <= 0.0:
				say("She is waiting... keep the rhythm.")
		elif _say_hold <= 0.0 and restless < 0.3 and total > 2:
			say("Nice and calm.")
		_mood()
	_animate(delta)
	if _m_fill != null:
		_m_fill.set_value(fill)
		_m_mood.set_value(restless)
		_beat.show_beat(1 - _last_hand if _last_hand >= 0 else 0, _since >= BEAT_LO and _blocked <= 0.0 and not finished, _hand_k)


func _mood() -> void:
	restless = clampf(restless, 0.0, 1.0)
	if restless < 0.3:
		_cue = 0
	if restless >= 0.45 and _cue < 1:
		_cue = 1
		_tail_t = 1.0
		SoundDirector.at("cow", cow.global_position + Vector3(0, 1.0, 0), -3.0)
		_tell("She flicks her tail. Easy...", 1.6)
	if restless >= 0.75 and _cue < 2:
		_cue = 2
		_tail_t = 1.0
		_step_k = 1.0
		SoundDirector.at("thud", global_transform * Vector3(0, 0.1, _u_z + sx * 0.4), -4.0)
		Burst.spawn(get_parent(), global_transform * Vector3(0.1, 0.06, _u_z + sx * 0.42), Color("#f4f1ea"), 12, 1.2, 0.05, 0.6, -1.5, 0.0)
		_tell("She takes a step. Find the rhythm again.", 1.6)
	if restless >= 1.0:
		_kick()


func _kick() -> void:
	kicks += 1
	fill *= 0.6
	restless = 0.35
	_cue = 0
	_blocked = 1.3
	_tail_t = 1.0
	_step_k = 1.0
	SoundDirector.at("thud", _bucket.global_position, 0.0, 0.8)
	SoundDirector.at("splash", _bucket.global_position, -6.0, 1.3)
	SoundDirector.at("cow", cow.global_position + Vector3(0, 1.0, 0), 0.0)
	Burst.spawn(get_parent(), _bucket.global_position + Vector3(0, 0.25, 0), Color("#fffdf4"), 34, 2.4, 0.04, 0.8, -7.0, 0.0)
	_tell("She kicked the bucket! Some milk is lost.", 2.2)
	var tw := _bucket.create_tween()
	tw.tween_property(_bucket, "rotation:x", -sx * 1.15, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.5)
	tw.tween_property(_bucket, "rotation:x", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _tell(text: String, hold: float) -> void:
	say(text)
	_say_hold = hold


func _animate(delta: float) -> void:
	for side in 2:
		_hand_k[side] = maxf(0.0, _hand_k[side] - delta / SQUEEZE_SEC)
		var t := 1.0 - _hand_k[side] if _hand_k[side] > 0.0 else 1.0
		# one squeeze: a small lift first, the pull down, then a soft settle back
		var lift := sin(clampf(t / 0.22, 0.0, 1.0) * PI) * 0.007
		var k := sin(smoothstep(0.1, 1.0, t) * PI)
		var h := _hands[side]
		h.position = _hand_home[side] + Vector3(0, lift - 0.04 * k + sin(alive_t * 1.7 + float(side) * 2.0) * 0.0025, 0)
		var f := h.get_node("Fingers") as Node3D
		f.scale = Vector3(1.0 - 0.14 * k, 1.0, 1.0 - 0.14 * k)
		var teat := _teats[side]
		teat.scale = Vector3(1.0 - 0.1 * k, 1.0 + 0.3 * k, 1.0 - 0.1 * k)
		_stream_t[side] = maxf(0.0, _stream_t[side] - delta)
		var st := _streams[side]
		st.visible = _stream_t[side] > 0.0 and absf(_bucket.rotation.x) < 0.01
		if st.visible:
			var a := teat.position + Vector3(0, -(TEAT_LEN + 0.03) * teat.scale.y, 0)
			var b := Vector3(0.04 + (a.x - 0.04) * 0.4, 0.03 + fill * (BUCKET_H - 0.06), _u_z + (a.z - _u_z) * 0.4)
			st.position = (a + b) * 0.5
			st.basis = Basis(Quaternion(Vector3.UP, (a - b).normalized())) * Basis.from_scale(Vector3(1.0, a.distance_to(b), 1.0))
	if _milk != null:
		_milk.visible = fill > 0.01
		var y := 0.03 + fill * (BUCKET_H - 0.06)
		_milk.position.y = lerpf(_milk.position.y, y, minf(1.0, delta * 6.0))
		var r := lerpf(0.122, 0.16, y / BUCKET_H)
		_milk.scale = Vector3(r / 0.13, 1.0, r / 0.13)
	if _ring != null:
		_ring_t = maxf(0.0, _ring_t - delta / 0.5)
		_ring.visible = _ring_t > 0.0 and fill > 0.01 and absf(_bucket.rotation.x) < 0.01
		var g := 1.0 - _ring_t * _ring_t
		var wide := lerpf(0.5, 2.7, g)
		_ring.scale = Vector3(wide, lerpf(1.0, 0.25, g), wide)
		if _milk != null:
			_ring.position.y = _milk.position.y + 0.008
	# tail flick and side step ease out by themselves
	_tail_t = maxf(0.0, _tail_t - delta / 0.9)
	_tail.rotation.z = sin(_tail_t * PI * 3.0) * 0.85 * _tail_t
	_tail.rotation.x = sin(alive_t * 1.3) * 0.05 - sx * 0.3 * sin(_tail_t * PI) * _tail_t
	_step_k = maxf(0.0, _step_k - delta / 0.8)
	if is_instance_valid(cow) and is_instance_valid(cow.visual):
		cow.visual.position.x = -sx * sin(_step_k * PI) * 0.06


func _auto(delta: float) -> void:
	_auto_t -= delta
	if _cam_t < 1.0 or _blocked > 0.0 or _auto_t > 0.0:
		return
	if _auto_rush > 0.0:
		_auto_rush -= 1.0
		_auto_t = 0.13
	else:
		_auto_t = 0.5
	squeeze(1 - _last_hand if _last_hand >= 0 else 0)


## Pictures only: squeeze far too fast n times (she gets restless).
func rush(n: int) -> void:
	_auto_rush = float(n)
	_auto_t = 0.0


func close() -> void:
	if is_instance_valid(cow) and is_instance_valid(cow.visual):
		cow.visual.position.x = 0.0
	super.close()


## Two dots that show whose turn it is: the next hand lights up when the cow is ready for it.
class Beat:
	extends Control
	var _next := 0
	var _ready_now := false
	var _press: Array[float] = [0.0, 0.0]

	func _init() -> void:
		custom_minimum_size = Vector2(440, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_beat(next: int, ready_now: bool, press: Array[float]) -> void:
		_next = next
		_ready_now = ready_now
		_press = press
		queue_redraw()

	func _draw() -> void:
		var ink := get_theme_color("font_color", "Label")
		var font := get_theme_default_font()
		for s in 2:
			var c := Vector2(size.x * 0.5 + (-46.0 if s == 0 else 46.0), size.y * 0.5)
			var r := 9.0 + 3.0 * sin(_press[s] * PI)
			if s == _next and _ready_now:
				var beat := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.009)
				r += 1.2 + 1.8 * beat
				draw_circle(c, r + 2.0 + 2.5 * beat, Color(0.85, 0.59, 0.17, 0.22))
				draw_circle(c, r, Color("#d9962b"))
			draw_arc(c, r, 0.0, TAU, 28, ink, 1.5, true)
			var txt := "left" if s == 0 else "right"
			if s == 0:
				draw_string(font, Vector2(c.x - 130.0, c.y + 5.0), txt, HORIZONTAL_ALIGNMENT_RIGHT, 112.0, 14, ink)
			else:
				draw_string(font, Vector2(c.x + 18.0, c.y + 5.0), txt, HORIZONTAL_ALIGNMENT_LEFT, 112.0, 14, ink)
