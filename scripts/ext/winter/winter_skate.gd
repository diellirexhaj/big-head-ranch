extends Node3D
## Winter seat: the "feel" node of the winter village. It runs just BEFORE the local player each physics
## step and shapes the player's own velocity on ice (gliding with skates, slippery steps without), so the
## shared player script stays untouched and friends see the glide through the normal position sync.
## Also: the obstacle course timer, the spinning snowflake gate, skate marks on the ice, sitting on free
## seats, the fire flicker, the best-times board.

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const TRAIL_N := 320

var skates := false                  # local player wears skates
var seats: Array = []                # [{pos: Vector3, yaw: float}] free seats players may use
var board_label: Label3D
var flames: Array = []               # MeshInstance3D flames of the fire pit
var fire_light: OmniLight3D
var fire_pos := Vector3.ZERO
var lake_fire_pos := Vector3(1.0e6, 0, 1.0e6)
## Roofed rooms: [inverse transform, half width, half depth, height]; the camera inside one hides the snowfall.
var roofs: Array = []
var _under_roof := false
var flake: Node3D                    # the spinning snowflake gate

var _p: Player
var _seat := -1
var _stride := 0.0
var _turn := 0.0
var _lean_x := 0.0
var _lean_z := 0.0
var _leaning := false
var _spray_t := 0.0
var _t := 0.0
var _hint_done := false
# obstacle course (own run only; the host keeps its own stopwatch)
var _gate := 0                       # 0 = no run; otherwise the next gate to cross
var _t0 := 0
var _prev_l := Vector2.ZERO
var _prev_ok := false
var _hud: CanvasLayer
var _hud_label: Label
var _hud_hold := 0.0
var _bump_cd := 0.0
# skate marks
var _trail: MultiMesh
var _trail_i := 0
var _marks: Dictionary = {}          # player instance id -> {prev: Vector3, acc: float, side: float, lean: bool}
var _rods_t := 0.0


func _ready() -> void:
	process_physics_priority = -10
	Game.ext_changed.connect(_on_ext_changed)
	refresh_board()
	_make_hud()
	_make_trail()


func _on_ext_changed(seat: String) -> void:
	if seat == "winter":
		refresh_board()


func refresh_board() -> void:
	if board_label == null:
		return
	var best: Array = WinterExt.best
	if best.is_empty():
		board_label.text = "No times yet.\nSkate through the START gate!"
		return
	var lines: PackedStringArray = []
	for i in mini(best.size(), 6):
		var row: Array = best[i]
		lines.append("%d.  %s   %s" % [i + 1, str(row[0]), time_text(int(row[1]))])
	board_label.text = "\n".join(lines)


static func time_text(ms: int) -> String:
	return Geo.time_text(ms)


func _local() -> Player:
	if _p == null or not is_instance_valid(_p):
		_p = get_tree().get_first_node_in_group("local_player") as Player
	return _p


# ------------------------------------------------------------------ skates and seats (called by the E prompts)
func skate_prompt(_pl: Node) -> String:
	return "E: Hand the skates back" if skates else "E: Put on skates (free)"


func toggle_skates(_pl: Node) -> void:
	skates = not skates
	Events.toast.emit("Skates on! Push with W, steer in long curves, pull back to stop. Shift = sprint." if skates else "Skates handed back. Careful, the ice is slippery in boots.")


func seat_prompt(idx: int) -> String:
	if _seat == idx:
		return ""
	return "E: Sit down" if _seat_free(idx) else ""


func _seat_free(idx: int) -> bool:
	var sp: Vector3 = seats[idx].pos
	for n in get_tree().get_nodes_in_group("players"):
		if n != _local() and (n as Node3D).global_position.distance_to(sp) < 0.6:
			return false
	return true


func sit(idx: int) -> void:
	var p := _local()
	if p == null or idx < 0 or idx >= seats.size() or not _seat_free(idx) or p.seat_vehicle != null:
		return
	_seat = idx
	p.state = "sit"
	p.velocity = Vector3.ZERO
	p.global_position = seats[idx].pos
	p._facing = seats[idx].yaw
	p.rotation.y = seats[idx].yaw
	if not _hint_done:
		_hint_done = true
		Events.toast.emit("Cosy! Move to stand up again.")


func _hold_seat(p: Player) -> void:
	var moving := false
	if not p.ui_blocked():
		moving = Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3 or Input.is_action_just_pressed("jump")
	if p.is_bot and p.bot:
		moving = (p.bot.move_input as Vector2).length() > 0.3
	if moving or p.state != "sit" or p.seat_vehicle != null:
		var s: Dictionary = seats[_seat]
		_seat = -1
		if p.state == "sit":
			p.state = "walk"
			# step off the bench towards the open side
			var out: Vector3 = s.get("out", Basis(Vector3.UP, float(s.yaw)) * Vector3(0, 0, 0.55))
			p.global_position = (s.pos as Vector3) + out + Vector3(0, 0.1, 0)
		return
	p.velocity = Vector3.ZERO
	p.global_position = seats[_seat].pos
	p._facing = seats[_seat].yaw


## Friends fishing at a lake hole: the shared rod view only knows the pond holes, so point their line
## and bobber at the lake hole they stand by (purely visual, local).
func _lake_rods(p: Player) -> void:
	if not Geo.LAKE_ON or p.global_position.distance_to(Vector3(Geo.LAKE_C.x, 0, Geo.LAKE_C.y)) > 180.0:
		return
	for n in get_tree().get_nodes_in_group("players"):
		if n == p or str(n.get("state")) != "fish":
			continue
		var rod: Node = (n as Node).get_node_or_null("FishingRod")
		if rod == null or bool(rod.get("has_spot")):
			continue
		var np := (n as Node3D).global_position
		for h: Vector2 in Geo.lake_holes():
			if Vector2(np.x - h.x, np.z - h.y).length() < 6.0:
				rod.set("spot", Vector3(h.x, Geo.LAKE_ICE_Y, h.y))
				rod.set("has_spot", true)
				rod.call("cast")
				break


# ------------------------------------------------------------------ skating
func _physics_process(delta: float) -> void:
	var p := _local()
	if p == null:
		return
	_rods_t -= delta
	if _rods_t <= 0.0:
		_rods_t = 0.5
		_lake_rods(p)
	_course_step(p)
	if _seat >= 0:
		_hold_seat(p)
		return
	var pos := p.global_position
	var lp := to_local(pos)   # --- rh2 seat --- the village's own (today's) numbers: its pad on the new map
	var on := (Geo.on_lake(pos.x, pos.z) and pos.y > -1.2 and pos.y < 4.5) or (Geo.on_rink(lp.x, lp.z) and lp.y > -1.2 and lp.y < 4.5)
	var ice := p.state == "walk" and p.seat_vehicle == null and on
	if not ice:
		_relax_lean(p, delta)
		return
	# the same input the player script is about to read
	var input := Vector2.ZERO
	var sprint := false
	var yaw: float = p._yaw
	if p.is_bot and p.bot:
		input = p.bot.move_input
		sprint = p.bot.want_sprint
		yaw = p.bot.want_yaw
	elif not p.ui_blocked():
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		sprint = Input.is_action_pressed("sprint")
		yaw -= Input.get_vector("look_left", "look_right", "look_up", "look_down").x * delta * 2.6
	var dir := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var speed: float = Player.RUN if sprint and p.energy > 5.0 else Player.WALK
	if p.energy < 15.0:
		speed *= 0.7
	if p.hunger <= 0.0:
		speed *= 0.8
	var target := dir * speed
	var floor_now := p.is_on_floor()
	var v := Vector3(p.velocity.x, 0, p.velocity.z)
	var want := v
	if floor_now:
		var wish := dir.normalized() if dir.length() > 0.15 else Vector3.ZERO
		want = _glide(p, v, wish, sprint and p.energy > 5.0, delta) if skates else _slip(v, wish, delta)
	want = _flake_bump(p, want, delta)
	# the player script will now do velocity = lerp(velocity, target, k): feed it the value that lands on `want`
	var k := 1.0 - exp(-(14.0 if floor_now else 3.5) * delta)
	p.velocity.x = (want.x - target.x * k) / (1.0 - k)
	p.velocity.z = (want.z - target.z * k) / (1.0 - k)
	# lean with the skating; duck under the limbo bars
	var sp := want.length()
	_leaning = true
	var tx := clampf(sp * 0.02, 0.0, 0.24) if skates else 0.0
	var tz := clampf(-_turn * 0.16, -0.3, 0.3) * clampf(sp / 5.0, 0.0, 1.0) if skates else 0.0
	if _under_limbo(lp):
		tx = 0.5
	_lean_x = lerpf(_lean_x, tx, 1.0 - exp(-6.0 * delta))
	_lean_z = lerpf(_lean_z, tz, 1.0 - exp(-5.0 * delta))
	if p.rig:
		p.rig.rotation.x = _lean_x
		p.rig.rotation.z = _lean_z


func _under_limbo(pos: Vector3) -> bool:
	var l := Geo.local(pos.x, pos.z)
	if l.y < -12.2 or l.y > -4.0:
		return false
	for lx in Geo.LIMBO_X:
		if absf(l.x - float(lx)) < 1.3:
			return true
	return false


func _relax_lean(p: Player, delta: float) -> void:
	if not _leaning:
		return
	_lean_x = lerpf(_lean_x, 0.0, 1.0 - exp(-8.0 * delta))
	_lean_z = lerpf(_lean_z, 0.0, 1.0 - exp(-8.0 * delta))
	if absf(_lean_x) + absf(_lean_z) < 0.004:
		_lean_x = 0.0
		_lean_z = 0.0
		_leaning = false
	if p.rig and p.state != "ragdoll":
		p.rig.rotation.x = _lean_x
		p.rig.rotation.z = _lean_z


## Boots on ice: tiny grip, small careful steps.
func _slip(v: Vector3, wish: Vector3, delta: float) -> Vector3:
	_turn = 0.0
	return v.lerp(wish * 2.4, 1.0 - exp(-1.5 * delta))


## Skates: momentum, long carved turns, a push with every stride, a snowy stop when you pull back.
func _glide(p: Player, v: Vector3, wish: Vector3, sprint: bool, delta: float) -> Vector3:
	var sp := v.length()
	if wish == Vector3.ZERO:
		_turn = lerpf(_turn, 0.0, 1.0 - exp(-4.0 * delta))
		return v * exp(-0.22 * delta)
	var vdir := v / sp if sp > 0.4 else wish
	var along := wish.dot(vdir)
	if along < -0.35 and sp > 0.8:
		# hockey stop
		_turn = 0.0
		_spray_t -= delta
		if _spray_t <= 0.0 and sp > 2.0:
			_spray_t = 0.07
			Burst.spawn(self, p.global_position + vdir * 0.35 + Vector3(0, 0.08, 0), Color(0.97, 0.98, 1.0), 8, 2.0 + sp * 0.35, 0.09, 0.45, -7.0, 0.0)
		return vdir * maxf(sp - 13.0 * delta, 0.0)
	var rate := lerpf(2.9, 1.15, clampf(sp / 12.0, 0.0, 1.0))
	var ang := vdir.signed_angle_to(wish, Vector3.UP)
	var step := clampf(ang, -rate * delta, rate * delta)
	vdir = vdir.rotated(Vector3.UP, step)
	_turn = lerpf(_turn, step / maxf(delta, 0.001), 1.0 - exp(-8.0 * delta))
	_stride += delta * (1.5 + sp * 0.1)
	var pulse := 0.5 + 0.9 * maxf(sin(_stride * TAU), 0.0)
	var top := 13.0 if sprint else 9.0
	if sp < top:
		sp = minf(sp + (7.5 if sprint else 5.0) * pulse * maxf(along, 0.0) * delta, top)
	else:
		sp = maxf(sp - 3.0 * delta, top)
	sp *= exp(-0.1 * delta)
	return vdir * sp


## The snowflake gate turns slowly; its arms shove a skater along instead of letting them through.
func _flake_bump(p: Player, want: Vector3, delta: float) -> Vector3:
	_bump_cd = maxf(_bump_cd - delta, 0.0)
	var pos := to_local(p.global_position)   # --- rh2 seat --- in the village's numbers; `want` turned into them and back
	var bl := global_transform.basis
	want = bl.inverse() * want
	var l := Geo.local(pos.x, pos.z) - Geo.FLAKE
	var r := l.length()
	if r < 0.45 or r > Geo.FLAKE_R + 0.3 or pos.y > Geo.ICE_Y + Geo.FLAKE_H + 0.1:
		return bl * want
	var ang := atan2(l.y, l.x)
	var seg := TAU / Geo.FLAKE_ARMS
	var off := wrapf(ang - Geo.flake_angle(), -seg * 0.5, seg * 0.5)
	if absf(off) * r > 0.4:
		return bl * want
	var side := 1.0 if off >= 0.0 else -1.0
	var tang := Vector3(-sin(ang), 0, cos(ang))
	var rel := want.dot(tang) - Geo.FLAKE_SPEED * r
	if rel * side < 0.0:
		want -= tang * rel * 1.5
	want += tang * side * 0.8
	if _bump_cd <= 0.0:
		_bump_cd = 0.8
		Burst.spawn(self, p.global_position + Vector3(0, 0.9, 0), Color(0.85, 0.95, 1.0), 10, 2.5, 0.08, 0.5, -5.0, 0.0)
	return bl * want


# ------------------------------------------------------------------ obstacle course: own timer
func _course_step(p: Player) -> void:
	var pos := to_local(p.global_position)   # --- rh2 seat --- the village's own numbers
	var l := Geo.local(pos.x, pos.z)
	var ok := p.state == "walk" and p.seat_vehicle == null and Geo.on_rink(pos.x, pos.z)
	if ok and _prev_ok:
		if Geo.crossed(0, _prev_l, l):
			_gate = 1
			_t0 = Time.get_ticks_msec()
			_hud_hold = 0.0
			Game.request("winter_go", [])
		elif _gate >= 1 and Geo.crossed(_gate, _prev_l, l):
			_gate += 1
			if _gate >= Geo.GATES.size():
				var ms := Time.get_ticks_msec() - _t0
				_gate = 0
				Game.request("winter_time", [ms])
				_say("Finished!   %s" % time_text(ms), 6.0)
	elif not ok and _gate >= 1:
		_gate = 0
		_say("Run stopped - you left the ice", 3.0)
	if _gate >= 1 and Time.get_ticks_msec() - _t0 > Geo.TIME_MAX_MS:
		_gate = 0
		_say("Run stopped", 2.0)
	_prev_l = l
	_prev_ok = ok


func _say(text: String, hold: float) -> void:
	if _hud_label:
		_hud_label.text = text
	_hud_hold = hold


func _make_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 5
	_hud.visible = false
	add_child(_hud)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fdf8ec")
	sb.border_color = Color("#d9a441")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.position.y = 84.0
	_hud.add_child(panel)
	_hud_label = Label.new()
	_hud_label.add_theme_color_override("font_color", Color("#2b3a8c"))
	_hud_label.add_theme_font_size_override("font_size", 26)
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		_hud_label.add_theme_font_override("font", load(MapBuilder.SIGN_FONT))
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_hud_label)


# ------------------------------------------------------------------ skate marks on the ice (everyone's)
func _make_trail() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.045, 0.006, 0.62)
	box.material = Toon.mat(Color(0.94, 0.97, 1.0), 0.0)
	_trail = MultiMesh.new()
	_trail.transform_format = MultiMesh.TRANSFORM_3D
	_trail.mesh = box
	_trail.instance_count = TRAIL_N
	var away := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(Geo.RINK_C.x, -30.0, Geo.RINK_C.y))
	for i in TRAIL_N:
		_trail.set_instance_transform(i, away)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SkateMarks"
	mmi.multimesh = _trail
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(Geo.RINK_C.x - Geo.HX - 2.0, Geo.ICE_Y - 1.0, Geo.RINK_C.y - Geo.HZ - 2.0), Vector3(Geo.HX * 2.0 + 4.0, 3.0, Geo.HZ * 2.0 + 4.0))
	mmi.visibility_range_end = 150.0
	add_child(mmi)   # --- rh2 seat --- marks in the village's own numbers (was top_level at world identity: the same today)


## No snow falling indoors: while the camera is under one of our roofs the snowfall and the haze are hidden
## (the same way the walk-in shops do it in world.gd).
func _roof_check(cp: Vector3, near: bool) -> void:
	var inside := false
	if near:
		for r: Array in roofs:
			var lp: Vector3 = (r[0] as Transform3D) * cp
			if absf(lp.x) < float(r[1]) and absf(lp.z) < float(r[2]) and lp.y > -0.5 and lp.y < float(r[3]):
				inside = true
				break
	if inside == _under_roof:
		return
	_under_roof = inside
	var w := get_tree().get_first_node_in_group("world")
	var sf: Variant = w.get("_snowfall") if w else null
	if sf is Node3D:
		(sf as Node3D).visible = not inside
	var env: Variant = w.get("env") if w else null
	if env is WorldEnvironment and (env as WorldEnvironment).environment:
		(env as WorldEnvironment).environment.fog_enabled = not inside


func add_roof(xf: Transform3D, hx: float, hz: float, h: float) -> void:
	roofs.append([xf.affine_inverse(), hx, hz, h])


func _mark_step(delta: float) -> void:
	var me := _local()
	for n in get_tree().get_nodes_in_group("players"):
		var pl := n as Node3D
		if pl == null:
			continue
		var id := pl.get_instance_id()
		var wpos := pl.global_position
		var pos := to_local(wpos)   # --- rh2 seat --- the village's own numbers (rink marks); the lake asks in the world
		if not _marks.has(id):
			_marks[id] = {"prev": pos, "acc": 0.0, "side": 1.0, "lean": false}
			continue
		var m: Dictionary = _marks[id]
		var prev: Vector3 = m.prev
		m.prev = pos
		var step := Vector3(pos.x - prev.x, 0, pos.z - prev.z)
		var d := step.length()
		var sp := d / maxf(delta, 0.001)
		var lake := not Geo.on_rink(pos.x, pos.z) and Geo.on_lake(wpos.x, wpos.z)   # the rink may stand on the lake (new map)
		var iy := Geo.LAKE_ICE_Y if lake else Geo.ICE_Y
		var yy := wpos.y if lake else pos.y
		var gliding := sp > 2.9 and sp < 30.0 and (lake or Geo.on_rink(pos.x, pos.z)) and yy < iy + 0.2 and yy > iy - 0.3
		# friends lean into their glide too (their own PC only leans their own character)
		if pl != me and "rig" in pl and pl.get("rig") != null:
			var rig: Node3D = pl.get("rig")
			if gliding:
				m.lean = true
				rig.rotation.x = lerpf(rig.rotation.x, clampf(sp * 0.02, 0.0, 0.24), 1.0 - exp(-6.0 * delta))
			elif m.lean:
				rig.rotation.x = lerpf(rig.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
				if absf(rig.rotation.x) < 0.004:
					rig.rotation.x = 0.0
					m.lean = false
		if not gliding or lake:
			m.acc = 0.0
			continue
		m.acc = float(m.acc) + d
		if float(m.acc) < 0.7:
			continue
		m.acc = 0.0
		m.side = -float(m.side)
		var fwd := step / d
		var right := Vector3(-fwd.z, 0, fwd.x)
		var b := Basis(right, Vector3.UP, -fwd).rotated(Vector3.UP, float(m.side) * 0.16)
		_trail.set_instance_transform(_trail_i, Transform3D(b, Vector3(pos.x, Geo.ICE_Y + 0.011, pos.z) + right * float(m.side) * 0.1))
		_trail_i = (_trail_i + 1) % TRAIL_N
	if _marks.size() > 40:
		_marks.clear()


# ------------------------------------------------------------------ every frame: timer text, snowflake, marks, fire
func _process(delta: float) -> void:
	if _hud:
		if _gate >= 1:
			_hud_label.text = "Course   %s    next: %s" % [time_text(Time.get_ticks_msec() - _t0), Geo.GATE_NAMES[_gate]]
			_hud.visible = true
		elif _hud_hold > 0.0:
			_hud_hold -= delta
			_hud.visible = true
		else:
			_hud.visible = false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var lc := to_local(cp)   # --- rh2 seat ---
	var near_rink := Vector2(lc.x - Geo.RINK_C.x, lc.z - Geo.RINK_C.y).length_squared() < 150.0 * 150.0
	var near_lake := Geo.LAKE_ON and Vector2(cp.x - Geo.LAKE_C.x, cp.z - Geo.LAKE_C.y).length_squared() < 180.0 * 180.0
	if near_rink and flake:
		flake.rotation.y = -Geo.flake_angle()
	if near_rink or near_lake:
		_mark_step(delta)
	_roof_check(cp, near_rink or near_lake)
	if flames.is_empty() or (cp.distance_squared_to(fire_pos) > 70.0 * 70.0 and cp.distance_squared_to(lake_fire_pos) > 70.0 * 70.0):
		return
	_t += delta
	for i in flames.size():
		var f: Node3D = flames[i]
		var s := 0.82 + 0.2 * sin(_t * (7.0 + i * 2.3) + i) + 0.1 * sin(_t * 17.0 + i * 4.0)
		f.scale = Vector3(1.0 + 0.1 * sin(_t * 9.0 + i * 2.0), s, 1.0 + 0.1 * cos(_t * 8.0 + i))
	if fire_light:
		fire_light.light_energy = 2.4 + 0.5 * sin(_t * 11.0) + 0.35 * sin(_t * 23.0 + 1.0)
