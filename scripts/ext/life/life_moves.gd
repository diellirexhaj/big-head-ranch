class_name LifeMoves
extends Node
## Life seat: everyday moves for one player (the own player and the copies of friends): walking over to a
## camp bed, sitting on its edge, swinging the legs up and lying down under the blanket, getting up again
## in the morning; scooping up a snowball before a throw. Child of the Player node; player.gd asks it every
## frame. Friends see it all through the normal player state (position, facing, "sleep"/"walk") and the
## existing emote message: there is no new network message. A friend who joins late sees a sleeper lying.

# lying-down timeline, seconds after the state turned "sleep" (the same on every screen)
const T_TURN := 0.55        # turned round, back to the bed
const T_SIT := 1.35         # sat down on the edge
const T_SWING := 1.5        # legs start to swing up
const T_LIE := 2.75         # lying flat
const T_COVER := 3.4        # blanket pulled up to the chest
const T_REST := 3.6         # tucked in: now the bed counts (when everyone is in bed, the night is skipped)
const UP_SPEED := 1.35      # getting up plays the same moves backwards, a little quicker
# bed geometry, relative to the bed centre at mattress-foot level (the deck top)
const STAND := Vector3(0.85, 0.0, 0.05)    # where the sleeper stands, beside the bed
const SEAT_H := 0.55                       # quilt top above the deck
const SIT_IN := 0.35                       # from the standing spot to the hips on the edge (inwards)
const LIE_IN := 0.85                       # from the standing spot to the hips on the middle of the bed
const LIE_H := 0.08                        # hip joint above the quilt when lying on the back
const SCOOP_THROW := 0.42                  # the snowball can leave the hand this long into a scoop

var player: Player
var u := 0.0                # where on the lying-down timeline the body is
var _known := false         # this screen has seen the player's real state (late joiners: lie at once)
var _walk := false          # own player: walking over to the bed
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _walk_t := 0.0
var _walk_len := 1.0
var _yaw_from := 0.0
var _yaw_out := -PI * 0.5
var _blanket: Node3D
var _active := false        # the rig is posed by this node (reset once when it ends)
var _asked := false         # own player: told the host we are in bed
var _walk_kind := "bed"     # walking over to: "bed" or "wash"
var _walk_spot := -1
var _walk_face := 0.0
var _wash := ""             # "brush" / "shower" while a wash plays on this body (every screen)
var _wash_t := 0.0
var _wash_spot := -1
var _wash_flags := 0
var _wash_wait := 0.0       # own player: asked the host, waiting for the answer
var _wash_start := 0.0      # when the wash began, on this screen's clock (body and cabin stay in step)
var _brush: MeshInstance3D
var _foam: Array = []
var _scoop_t := -1.0        # seconds into a snowball scoop (-1 = none)
var _pending := -1          # throw waiting for the scoop: 0 = normal, 1 = charged
var _releasing := false
var _ball: MeshInstance3D


static func attach(p: Player) -> LifeMoves:
	var m := LifeMoves.new()
	m.name = "Life"
	m.player = p
	p.add_child(m)
	return m


## Bed centres (deck-top level). Slot 0 is the camp bed of the ranch; the others stand beside it.
static func beds() -> Array:
	var out: Array = []
	var c := MapBuilder.BED_POS + Vector3(-0.7, 0.1, 0.0)
	for row in 2:
		for k in 5:
			out.append(c + Vector3(1.75 * k, 0.0, 3.0 * row))   # row 2 clears the porch-roof posts
	return out


# ======================================================================== bed
## Own player pressed E at the bed: walk over to the nearest free bed. False = not possible here.
func go_to_bed() -> bool:
	if (_walk and _walk_kind == "bed") or player.state == "sleep" or u > 0.0:
		return true                           # already on the way / lying down: never start again
	if _walk or _wash != "" or _wash_wait > 0.0:
		return false
	if player.rig == null or player.rig.human == null or player.state != "walk" or player.seat_vehicle:
		return false
	var best := Vector3.INF
	var best_d := 1e9
	for b in beds():
		var spot: Vector3 = (b as Vector3) + STAND
		if _taken(spot):
			continue
		var d := spot.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = spot
	if best == Vector3.INF:
		return false
	_yaw_out = -PI * 0.5      # --- build seat --- (go_to_bed_at turns the sleeper for beds that stand another way)
	_start_walk(best, "bed", -1, 0.0)
	return true


## --- build seat --- The same getting-into-bed at a bed somewhere else (the guest cabin). `spot` = where
## the sleeper stands beside the bed, `yaw` = the way he faces there (his back to the bed, the pillow end
## on his left). False = not possible now, or somebody sleeps there already.
func go_to_bed_at(spot: Vector3, yaw: float) -> bool:
	if (_walk and _walk_kind == "bed") or player.state == "sleep" or u > 0.0:
		return true
	if _walk or _wash != "" or _wash_wait > 0.0:
		return false
	if player.rig == null or player.rig.human == null or player.state != "walk" or player.seat_vehicle or _taken(spot):
		return false
	_yaw_out = yaw
	_start_walk(spot, "bed", -1, 0.0)
	return true


## Walk over to a spot (bed side or wash spot) - at most 1.4 s, so E to lying down stays under 5 s.
func _start_walk(to: Vector3, kind: String, spot: int, face: float) -> void:
	_walk = true
	_walk_kind = kind
	_walk_spot = spot
	_walk_face = face
	_from = player.global_position
	_to = to
	_walk_t = 0.0
	_walk_len = clampf(Vector2(_to.x - _from.x, _to.z - _from.z).length() / 2.2, 0.35, 1.4)
	_yaw_from = player.rotation.y


func _taken(spot: Vector3) -> bool:
	for n in player.get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or o == player or o.state != "sleep":
			continue
		if Vector2(o.global_position.x - spot.x, o.global_position.z - spot.z).length() < 0.5:
			return true
	return false


## Own player, every physics frame: true = this node moves the player (walking over, lying down,
## getting up), so the normal controls stay out of it.
func hold_physics(delta: float) -> bool:
	if _walk:
		var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3 and not player.ui_blocked()
		if mv or player.state != "walk" or player.seat_vehicle:
			_walk = false                     # changed their mind
			return false
		_walk_t += delta
		var k := clampf(_walk_t / _walk_len, 0.0, 1.0)
		var e := smoothstep(0.0, 1.0, k)
		var prev := player.global_position
		var p := _from.lerp(_to, e)
		p.y = lerpf(_from.y, _to.y, e)
		player.global_position = p
		player.velocity = (p - prev) / maxf(delta, 0.001)
		player.velocity.y = 0.0
		var flat := Vector2(_to.x - _from.x, _to.z - _from.z)
		if flat.length() > 0.2:
			var face := atan2(-flat.x, -flat.y)
			if _walk_kind == "wash":
				face = lerp_angle(face, _walk_face, smoothstep(0.55, 1.0, k))
			player.rotation.y = lerp_angle(_yaw_from, face, minf(1.0, _walk_t / 0.3))
		elif _walk_kind == "wash":
			player.rotation.y = lerp_angle(_yaw_from, _walk_face, smoothstep(0.0, 1.0, k))
		if k >= 1.0 and _walk_kind == "wash":
			_walk = false
			player.velocity = Vector3.ZERO
			player.global_position = _to
			player.rotation.y = _walk_face
			_wash_wait = 2.5
			Game.request("life_wash", [_walk_spot])
			return true
		if k >= 1.0:
			_walk = false
			player.velocity = Vector3.ZERO
			player.global_position = _to
			_yaw_from = player.rotation.y
			u = 0.0
			_asked = false
			player.state = "sleep"
			Events.toast.emit("Zzz... (move to get up). Everyone must be in bed to skip the night.")
		return true
	if _wash_wait > 0.0 or _wash != "":
		_wash_wait = maxf(_wash_wait - delta, 0.0)
		player.velocity = Vector3.ZERO
		if _wash == "shower":
			_shower_motion(delta)
		return true
	if player.state == "sleep" and _active:
		if u < T_REST:
			player.velocity = Vector3.ZERO
			if u < T_TURN:
				player.rotation.y = lerp_angle(_yaw_from, _yaw_out, smoothstep(0.0, T_TURN, u))
			return true                        # lying down: let it finish
		if not _asked:
			_asked = true
			Game.request("sleep", [true])      # tucked in: now count this bed
	if player.state == "walk" and u > 0.0:
		player.velocity = Vector3.ZERO
		return true                            # getting up
	return false


## Every frame, on every screen, before the rig animates: the animation state to use, and the body
## placed on the bed timeline.
func pre_animate(anim_state: String, delta: float) -> String:
	if not player.is_local and not _known:
		if player._snaps.is_empty():
			return anim_state
		_known = true
		if player.state == "sleep":
			u = T_REST                         # joined while this friend was already asleep
	var h: HumanBody = player.rig.human if player.rig else null
	if _wash != "":
		if h == null or player.seat_vehicle or player.state != "walk":
			_end_wash()
		else:
			_wash_t = Time.get_ticks_msec() / 1000.0 - _wash_start
			_tick_wash(h)
			if _wash_t >= LifeWash.length(_wash):
				_end_wash()
			return "walk"
	if h == null or player.seat_vehicle or player.state in ["ragdoll", "drive", "fish", "sit"]:
		_end()
		return anim_state
	if player.state == "sleep":
		u = minf(u + delta, T_REST)
	elif u > 0.0:
		u = maxf(minf(u, T_COVER) - delta * UP_SPEED, 0.0)
		if u < T_TURN:
			u = 0.0
	if u <= 0.0:
		_end()
		return anim_state
	_active = true
	_pose(h)
	if u < T_TURN:
		return "walk"
	player.rig.seat_type = "bed"
	# hands on the lap while sitting; once leaning back the arms rest along the body
	return "sit" if minf(u, T_COVER) < 0.5 * (T_SWING + 0.2 + T_LIE) else "sleep"


func _end() -> void:
	if not _active:
		return
	_active = false
	u = 0.0
	if player.rig:
		player.rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		player.rig.seat_type = ""
		if player.rig.human:
			player.rig.human.leg_hold = -1.0
	if _blanket:
		_blanket.visible = false
	if player.is_local:
		player.set("_facing", player.rotation.y)


## Place the body for the current point on the timeline (player space: the player stands beside the
## bed with the back to it, facing -Z; the bed is towards +Z, its pillow end towards -X).
func _pose(h: HumanBody) -> void:
	var s := smoothstep(T_TURN, T_SIT, u)                 # sitting down
	var yaw_u := smoothstep(T_SWING, T_LIE - 0.3, u)      # turning the legs onto the bed
	var tip := smoothstep(T_SWING + 0.2, T_LIE, u)        # leaning back
	var cover := smoothstep(T_LIE, T_COVER, u)
	var hip_h: float = h._hip_h
	var r := Basis()
	var hip := Vector3(0.0, hip_h, 0.0)
	if h.is_animal:
		# animals hop up onto the bed and curl up there, nose to the pillow
		var k := smoothstep(T_TURN, T_LIE, u)
		r = Basis(Vector3.UP, PI * 0.5 * k)
		hip = Vector3(0.0, SEAT_H * k + 0.35 * sin(PI * k), LIE_IN * k)
		h.leg_hold = -1.0
		# lie low: the body settles down flat on the mattress, the quilt goes over it
		var sy := lerpf(1.0, clampf(0.42 / maxf(h.height, 0.1), 0.25, 0.8), smoothstep(0.55, 1.0, k))
		player.rig.transform = Transform3D(r * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(1.0, sy, 1.0)), hip)
	else:
		var legs := s * (1.0 - tip)
		h.leg_hold = legs
		var hy := hip_h - (hip_h - HumanBody.HIP_ABOVE_SEAT) * smoothstep(0.0, 1.0, legs)
		var sit_hip := Vector3(0.0, SEAT_H + HumanBody.HIP_ABOVE_SEAT, SIT_IN)
		var lie_hip := Vector3(0.0, SEAT_H + LIE_H, LIE_IN)
		var swing := smoothstep(T_SWING, T_LIE, u)
		hip = Vector3(0.0, hip_h, 0.0).lerp(sit_hip, s).lerp(lie_hip, swing)
		r = Basis(Vector3.BACK, PI * 0.5 * tip) * Basis(Vector3.UP, -PI * 0.5 * yaw_u)
		player.rig.transform = Transform3D(r * Basis(Vector3.UP, PI), hip - r * Vector3(0.0, hy, 0.0))
	# the blanket: folded at the foot end while the legs come up, then pulled up to the chest
	var show := u > T_SWING + 0.4
	if show and _blanket == null:
		_blanket = _make_blanket(h.is_animal)
		player.add_child(_blanket)
	if _blanket:
		_blanket.visible = show
		_blanket.scale = Vector3(lerpf(0.1, 1.0, cover), lerpf(0.3, 1.0, cover), 1.0)   # folded flat at the foot


## A soft quilt draped over the body (player space): its foot end at the footboard, pulled towards -X.
func _make_blanket(animal: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Blanket"
	pivot.position = Vector3(1.14, SEAT_H, LIE_IN)
	var length := 1.1 if animal else 1.58
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var nz := 14
	var top := 0.06
	var pts: Array = []
	for i in nx + 1:
		var row: Array = []
		var a := float(i) / float(nx)
		for j in nz + 1:
			var b := float(j) / float(nz)
			var z := lerpf(-0.6, 0.6, b)
			var d := absf(z)
			var bump := 0.5 + 0.5 * cos(PI * clampf(d / 0.42, 0.0, 1.0))   # rounded over the body
			var y := top + (0.33 if not animal else 0.3) * bump
			if a < 0.24:
				y += 0.2 * bump * (1.0 - smoothstep(0.1, 0.24, a))  # the toes tent it up
			if d > 0.52:
				y = lerpf(y, -0.08, smoothstep(0.52, 0.6, d))         # hangs over the sides
			y += 0.015 * sin(a * 9.0 + b * 4.0) * bump             # soft folds
			if a > 0.93:
				y += 0.025 * bump                                  # the turned-down top edge
			if a * length < 0.06:
				y = lerpf(y, -0.06, smoothstep(0.06, 0.0, a * length))   # hangs over the footboard
			row.append(Vector3(-a * length, y, z))
		pts.append(row)
	for i in nx:
		for j in nz:
			var p00: Vector3 = pts[i][j]
			var p10: Vector3 = pts[i + 1][j]
			var p01: Vector3 = pts[i][j + 1]
			var p11: Vector3 = pts[i + 1][j + 1]
			for tri in [[p00, p01, p10], [p10, p01, p11]]:
				for v in tri:
					st.add_vertex(v)
			# underside (seen from the side of the bed)
			for tri in [[p00, p10, p01], [p10, p11, p01]]:
				for v in tri:
					st.add_vertex(v - Vector3(0, 0.03, 0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Toon.char_mat(Color("#a8323a"))
	pivot.add_child(mi)
	return pivot


# ======================================================================== snowball scoop
## Own player started holding the throw button: bend down and scoop up some snow first.
func start_scoop() -> void:
	if player.state != "walk" or player.seat_vehicle:
		return
	_scoop_t = 0.0
	_pending = -1
	player._emote("scoop")


## Own player let go of the throw button. True = wait: the ball is still being scooped up.
func delay_throw(charged: bool) -> bool:
	if _releasing:
		return false
	if _scoop_t >= 0.0 and _scoop_t < SCOOP_THROW:
		_pending = 1 if charged else 0
		return true
	_scoop_t = -1.0
	_drop_ball()
	return false


## A friend scooped (seen through the emote message): show the ball in their hand.
func remote_scoop() -> void:
	_scoop_t = 0.0


## The ball left the hand (own throw or a friend's throw arrived).
func ball_thrown() -> void:
	_scoop_t = -1.0
	_drop_ball()


func _process(delta: float) -> void:
	if _scoop_t < 0.0:
		return
	_scoop_t += delta
	if _scoop_t > 0.2 and _ball == null:
		_make_ball()
	if _pending >= 0 and _scoop_t >= SCOOP_THROW:
		var c := _pending == 1
		_pending = -1
		_releasing = true
		player._throw_snowball(c)
		_releasing = false
		ball_thrown()
	elif _scoop_t > 4.0:
		ball_thrown()                          # held too long without a throw (or a lost message)


func _make_ball() -> void:
	if player.rig == null or player.rig.wrists.size() < 2:
		return
	var wrist: Node3D = player.rig.wrists[1]
	if wrist == null or not is_instance_valid(wrist) or not wrist.is_inside_tree():
		return   # the hand is not in the world yet (a friend far away / still joining): no ball, no engine error
	_ball = MeshInstance3D.new()
	_ball.name = "SnowballInHand"
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 12
	sm.rings = 6
	_ball.mesh = sm
	_ball.material_override = Toon.char_mat(Color(0.95, 0.97, 1.0))
	player.rig.wrists[1].add_child(_ball)
	_ball.position = Vector3(0, -0.09, 0.03)
	var s := 1.0 / maxf(player.rig.wrists[1].global_transform.basis.get_scale().x, 0.01)
	_ball.scale = Vector3.ONE * s


func _drop_ball() -> void:
	if _ball and is_instance_valid(_ball):
		_ball.queue_free()
	_ball = null


# ======================================================================== pick-up
## Something was taken from the ground (a crate into the arms): bend down and grab it; the thing shows
## up in the hands at the grab moment. Runs on every screen (the carry change reaches everyone).
func pick_up(visual: Node3D) -> void:
	if player.rig == null or player.state != "walk" or player.seat_vehicle:
		return
	player.rig.play_emote("pick")
	if visual and is_instance_valid(visual):
		visual.visible = false
		get_tree().create_timer(0.36).timeout.connect(func() -> void:
			if is_instance_valid(visual):
				visual.visible = true)


# ======================================================================== washing (tooth-brushing, shower)
## Own player pressed E at the washstand or the shower: walk over and face it, then ask the host.
func go_wash(spot: int) -> bool:
	if _walk or _wash != "" or _wash_wait > 0.0 or player.state != "walk" or player.seat_vehicle or player.carrying != "":
		return false
	if spot < 0 or spot >= LifeWash.spots().size() or player.rig == null:
		return false
	_start_walk(LifeWash.stand_point(spot), "wash", spot, PI)
	return true


## The host said this body washes now (every screen; age = seconds already gone, for late joiners).
func play_wash(kind: String, spot: int, age: float) -> void:
	if _wash != "":
		return
	_wash = kind
	_wash_spot = spot
	_wash_t = maxf(age, 0.0)
	_wash_start = Time.get_ticks_msec() / 1000.0 - _wash_t
	_wash_flags = 0
	_wash_wait = 0.0


func _end_wash() -> void:
	if _wash == "":
		return
	_wash = ""
	_wash_t = 0.0
	if _brush and is_instance_valid(_brush):
		_brush.queue_free()
	_brush = null
	for f in _foam:
		if is_instance_valid(f):
			(f as Node).queue_free()
	_foam.clear()
	if player.is_local:
		player.velocity = Vector3.ZERO
		player.set("_facing", player.rotation.y)


## Moves on the body: the brush in the hand, foam at the mouth, the scrub under the shower.
func _tick_wash(h: HumanBody) -> void:
	var t := _wash_t
	if _wash == "brush":
		if _wash_flags & 1 == 0:
			_wash_flags |= 1
			player.rig.play_emote("brush")
		if h.get("_overlay") == "brush":
			# the arm follows the same clock as the brush, the foam and the friends' screens
			h.set("_overlay_age", t)
			h.set("_overlay_t", maxf(LifeWash.BRUSH_T - 0.2 - t, 0.0))
		var hold := t > 0.42 and t < 4.75
		if hold and _brush == null:
			_brush = _make_brush(h.is_animal)
		elif not hold and _brush:
			_brush.queue_free()
			_brush = null
		var foam := t > 1.25 and t < 4.0
		if foam and _foam.is_empty():
			for k in 5:
				var f := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.016 + 0.005 * float(k % 2)
				sm.height = sm.radius * 2.0
				sm.radial_segments = 6
				sm.rings = 3
				f.mesh = sm
				f.material_override = Toon.char_mat(Color(1, 1, 1))
				f.top_level = true
				player.add_child(f)
				_foam.append(f)
		elif not foam and not _foam.is_empty():
			for f in _foam:
				(f as Node).queue_free()
			_foam.clear()
		if not _foam.is_empty() and player.rig.wrists.size() > 1:
			var hand: Vector3 = player.rig.wrists[1].global_position
			var fwd := -player.global_transform.basis.z
			var side := player.global_transform.basis.x
			for k in _foam.size():
				var a := float(k) * 1.9 + t * 2.0
				(_foam[k] as Node3D).global_position = hand + fwd * 0.05 + Vector3(0, 0.06 + 0.02 * sin(a * 1.3), 0) + side * (0.03 * sin(a)) + fwd * (0.015 * cos(a))
	elif _wash == "shower":
		if t >= 1.8 and t < 6.3 and _wash_flags & 2 == 0:
			_wash_flags |= 2
			player.rig.play_emote("scrub")
		if h.get("_overlay") == "scrub":
			h.set("_overlay_age", t - 1.8)
			h.set("_overlay_t", maxf(6.2 - t, 0.0))


## Own player in the shower: step in, turn round, stand under the water, step out again.
func _shower_motion(delta: float) -> void:
	var row: Array = LifeWash.spots()[_wash_spot]
	var c: Vector3 = (row[1] as Vector3) + Vector3(0, 0.08, 0)
	var front := LifeWash.stand_point(_wash_spot)
	var t := _wash_t
	var prev := player.global_position
	var p := c
	var yaw := 0.0
	if t < 0.8:
		p = front.lerp(c, smoothstep(0.0, 0.8, t))
		yaw = PI
	elif t < 1.3:
		yaw = lerp_angle(PI, 0.0, smoothstep(0.8, 1.3, t))
	elif t > 6.8:
		p = c.lerp(front, smoothstep(6.8, 7.45, t))
	player.global_position = p
	player.rotation.y = yaw
	player.velocity = (p - prev) / maxf(delta, 0.001)
	player.velocity.y = 0.0


func _make_brush(animal: bool) -> MeshInstance3D:
	if player.rig == null or player.rig.wrists.size() < 2:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Toothbrush"
	var handle := BoxMesh.new()
	handle.size = Vector3(0.016, 0.17, 0.014)
	mi.mesh = handle
	mi.material_override = Toon.char_mat(Color("#3a7bd5"))
	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.02, 0.035, 0.022)
	head.mesh = hb
	head.material_override = Toon.char_mat(Color(1, 1, 1))
	head.position = Vector3(0, 0.07, 0.014)
	mi.add_child(head)
	player.rig.wrists[1].add_child(mi)
	mi.position = Vector3(0, -0.07, 0.02) if not animal else Vector3(0, 0, 0.05)
	mi.rotation = Vector3(PI * 0.5, 0, 0) if animal else Vector3(-0.5, 0, 0)
	var s := 1.0 / maxf(player.rig.wrists[1].global_transform.basis.get_scale().x, 0.01)
	mi.scale = Vector3.ONE * s
	return mi
