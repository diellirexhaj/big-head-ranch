class_name GunPose
extends RefCounted
## How a person holds a gun (combat seat). HumanBody asks this object, while a gun is in the hand, where
## the hands go and how they turn (the small "guns seat" hooks in scripts/human_body.gd).
## The idea: first decide where the GUN is (in the body's skeleton space) - lowered across the body,
## raised to the shoulder or the eyes, kicked up by a shot, tipped for a reload - then put the right fist
## round its grip and the left fist round its fore-end, measured on this body's own arms, so every body
## shape holds it the same way. Long guns: two hands, butt in the shoulder. Pistols: one hand at the side,
## two hands when aiming or reloading.

var gun_id := ""
var gun: Node3D                       # the model, a child of the right hand's grip holder
var long := false
var active := true                    # false while the gun is hidden (driving, carrying, a tool in hand)
var aiming := false                   # wanted: right mouse held (own player) or as told by the network
var pitch := 0.0                      # radians the aim points above level (+ = up)
var aim := 0.0                        # 0..1 eased: lowered .. raised
var recoil := 0.0                     # 0..1 kick, settles by itself
var reload_t := -1.0                  # seconds into a reload (-1 = none)
var reload_len := 1.0
var reload_rounds := 1                # how many times the hand goes to the pouch (tube guns: per round)
var cycle_t := -1.0                   # seconds into working the action after a shot (lever, pump, bolt)

var _seat := Transform3D()            # the gun inside the right hand's grip holder
var _gf_r := Transform3D()            # grip holders inside the hand bones (from HumanBody.grip_frame)
var _gf_l := Transform3D()
var _palm := 0.1
var _fore := Vector3.ZERO             # model-space points (metres)
var _butt := Vector3.ZERO
var _load := Vector3.ZERO
var _G := Transform3D()               # the gun in skeleton space this picture
var _hr := Transform3D()              # wanted hand bone poses (skeleton space)
var _hl := Transform3D()
var _pole_r := Vector3.ZERO
var _pole_l := Vector3.ZERO
var _two := false
var _ready := false
var _moving := {}                     # moving part -> its rest transform


const TILT := 0.22                    # how far the grip leans back in the fist (radians)


static func make(body: HumanBody, model: Node3D, id: String) -> GunPose:
	var p := GunPose.new()
	p.gun_id = id
	p.gun = model
	p.long = GunDefs.long_gun(id)
	p._palm = body.palm_len()
	p._gf_r = body.grip_frame("r")
	p._gf_l = body.grip_frame("l")
	# the grip crosses the palm under the knuckles (like the farm tools), the barrel points out past them
	var t := TILT
	p._seat = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, -sin(t), cos(t)), Vector3(0, cos(t), sin(t))), Vector3(0.024, -0.86 * p._palm, 0.0))
	p._fore = p._marker("Fore", Vector3(0, 0, -0.25))
	p._butt = p._marker("Butt", Vector3(0, -0.05, 0.33))
	p._load = p._marker("Load", Vector3(0, 0.05, -0.08))
	for part in ["Lever", "Pump", "Hinge", "Cylinder", "Slide", "Bolt"]:
		var n := model.find_child(part, true, false) as Node3D
		if n:
			p._moving[part] = [n, n.transform]
	return p


func _marker(n: String, fallback: Vector3) -> Vector3:
	var m := GunModels.marker(gun, n)
	if m == null:
		return fallback
	return _local_of(m)


func _local_of(m: Node3D) -> Vector3:
	var t := m.transform
	var p := m.get_parent() as Node3D
	while p and p != gun:
		t = p.transform * t
		p = p.get_parent() as Node3D
	return t.origin


## Where the gun sits inside the right hand's grip holder (HumanBody.set_grip uses it for the fingers).
func seat_transform() -> Transform3D:
	return _seat


func kick() -> void:
	recoil = 1.0
	cycle_t = 0.0


func start_reload(secs: float, rounds: int) -> void:
	reload_t = 0.0
	reload_len = maxf(0.3, secs)
	reload_rounds = maxi(1, rounds)


func stop_reload() -> void:
	reload_t = -1.0


func reloading() -> bool:
	return reload_t >= 0.0


# ======================================================================== the hooks HumanBody calls
func wants(_b: HumanBody) -> bool:
	return active and gun != null and is_instance_valid(gun)


func two_hands(_b: HumanBody) -> bool:
	return long or aim > 0.25 or reload_t >= 0.0


## Before the arms are posed: move the time on, decide where the gun is, lean the chest and head into
## the aim, and work out both hands.
func pose_body(b: HumanBody, sk: Skeleton3D, delta: float) -> void:
	_tick(delta)
	if not (b.bones.has("upperarm_r") and b.bones.has("upperarm_l") and b.bones.has("hand_r")):
		return
	var s: float = b._m_to_s
	var up: Vector3 = b._up_s.normalized()
	var f: Vector3 = b._fwd_s.normalized()
	var left: Vector3 = b._left_s.normalized()
	var k := smoothstep(0.0, 1.0, aim)
	var rl := _reload_k()
	# chest and head follow the aim up and down (and the cheek goes to the stock)
	if b.bones.has("spine_03"):
		var cb: int = b.bones["spine_03"]
		var gc := sk.get_bone_global_pose(cb)
		var lean := -pitch * 0.32 * k + 0.04 * k + 0.06 * rl - recoil * 0.05
		gc.basis = Basis(left, lean) * gc.basis
		sk.set_bone_global_pose(cb, gc)
	if b.bones.has("Head"):
		var hb: int = b.bones["Head"]
		var gh := sk.get_bone_global_pose(hb)
		var nod := -pitch * 0.35 * k + (0.12 * k if long else 0.03 * k) + 0.18 * rl
		var tilt := (0.16 * k if long else 0.0)
		gh.basis = Basis(f, -tilt) * Basis(left, nod) * gh.basis
		sk.set_bone_global_pose(hb, gh)
	var shr := sk.get_bone_global_pose(b.bones["upperarm_r"]).origin
	var shl := sk.get_bone_global_pose(b.bones["upperarm_l"]).origin
	var arm_r := b._chain_len(sk, b.bones["upperarm_r"], b.bones["lowerarm_r"], b.bones["hand_r"])
	var arm_l := b._chain_len(sk, b.bones["upperarm_l"], b.bones["lowerarm_l"], b.bones["hand_l"])
	var shm := (shr + shl) * 0.5
	var right := -left
	var aim_dir := (f * cos(pitch) + up * sin(pitch)).normalized()
	var gb: Basis
	var gp: Vector3
	if long:
		# lowered: across the body, muzzle forward, left and down, the grip by the right hip
		var low_dir := (f * 0.86 - up * 0.42 + left * 0.3).normalized()
		var low_b := _basis_along(low_dir, up)
		var low_p := shr - up * (arm_r * 0.62) + f * (arm_r * 0.3) + left * (0.06 * s)
		# raised: butt in the pocket inside the right shoulder, the sight line by the cheek
		var hi_b := _basis_along(aim_dir, up)
		var pocket := shr + left * (0.045 * s) + f * (0.04 * s) - up * (0.035 * s)
		var hi_p := pocket - hi_b * (_butt * s)
		gb = _slerp(low_b, hi_b, k)
		gp = low_p.lerp(hi_p, k)
		if rl > 0.0:
			# reload: lowered to the chest, tipped up and rolled so the loading port faces up
			var rd := (f * 0.8 + up * 0.32 + left * 0.25).normalized()
			var rb := Basis(rd, -0.55) * _basis_along(rd, up)
			var rp := shm - up * (arm_r * 0.5) + f * (arm_r * 0.32) + right * (0.07 * s)
			gb = _slerp(gb, rb, rl)
			gp = gp.lerp(rp, rl)
	else:
		# lowered: hanging at the right side, muzzle down and a little forward
		var low_dir := (f * 0.42 - up * 0.9).normalized()
		var low_b := _basis_along(low_dir, f)
		var low_p := shr - up * (arm_r * 0.86) + f * (arm_r * 0.16) + right * (0.04 * s)
		# raised: both arms out in front, the sights at eye height
		var hi_b := _basis_along(aim_dir, up)
		var hi_p := shm + aim_dir * (arm_r * 0.8) - up * (0.02 * s) + right * (0.015 * s)
		gb = _slerp(low_b, hi_b, k)
		gp = low_p.lerp(hi_p, k)
		if rl > 0.0:
			var rd := (f * 0.7 + up * 0.55 + left * 0.25).normalized()
			var rb := Basis(rd, -0.4) * _basis_along(rd, up)
			var rp := shm - up * (arm_r * 0.38) + f * (arm_r * 0.45) + right * (0.03 * s)
			gb = _slerp(gb, rb, rl)
			gp = gp.lerp(rp, rl)
	# recoil: the muzzle kicks up round the butt (long) or the wrist (pistol) and the gun comes back a little
	if recoil > 0.001:
		var kick_a := float(GunDefs.stats(gun_id).get("recoil", 0.2)) * recoil
		var pivot := gp + gb * ((_butt if long else Vector3.ZERO) * s)
		var rot := Basis(gb.x.normalized(), kick_a)
		gb = rot * gb
		gp = pivot + rot * (gp - pivot) - gb.z.normalized() * (-0.035 * s * recoil * (0.6 if long else 1.0))
	# never further than the arms reach: pull the gun back along its barrel until both hands get there
	var fore_off := _fore
	for i in 3:
		var g_r := gp
		var g_l := gp + gb * (fore_off * s)
		var over := maxf(g_r.distance_to(shr) - arm_r * 0.96, g_l.distance_to(shl) - arm_l * 0.95)
		if not _two:
			over = g_r.distance_to(shr) - arm_r * 0.97
		if over <= 0.0:
			break
		gp -= (g_l - shl).normalized() * over if _two and g_l.distance_to(shl) - arm_l * 0.95 >= g_r.distance_to(shr) - arm_r * 0.96 else (g_r - shr).normalized() * over
	_G = Transform3D(gb.orthonormalized() * Basis.from_scale(Vector3.ONE * s), gp)
	# the right hand: whatever turns the holder so the gun lands at _G
	var holder_r := _G * _seat.affine_inverse()
	_hr = holder_r * _gf_r.affine_inverse()
	# the left hand: its fist round the fore-end, thumb along the barrel, the forearm coming from below-left
	var lp := _G * fore_off
	var bar := -gb.z.normalized()
	var gup := gb.y.normalized()
	var gright := gb.x.normalized()
	var reach_pt := lp
	if rl > 0.0:
		reach_pt = _reload_hand(b, sk, s, up, f, left, lp, rl)
	var hb_l: Basis
	if long:
		# under the fore-end: thumb along the barrel, the forearm coming from below and to the left
		var e := (-gup * 0.7 - gright * 0.75)
		e = (e - bar * e.dot(bar)).normalized()
		hb_l = Basis(e.cross(bar).normalized(), e, bar)
	else:
		# a pistol: the support fist turned like the firing fist, wrapped round its fingers under the
		# trigger guard, thumb up along the frame, the wrist in line with the barrel
		hb_l = holder_r.basis.orthonormalized()
	var fist := Vector3(-0.024, -0.86 * _palm, 0.0)
	var holder_l := Transform3D(hb_l * Basis.from_scale(Vector3.ONE * s), reach_pt - hb_l * (fist * s))
	_hl = holder_l * _gf_l.affine_inverse()
	_pole_r = shr + right * (arm_r * 0.9) - up * (arm_r * (0.7 if k < 0.5 else 0.45)) + f * (arm_r * 0.1)
	_pole_l = shl + left * (arm_l * 0.7) - up * (arm_l * 0.9) + f * (arm_l * 0.2)
	_ready = true
	_pose_parts()


## The left hand during a reload: to the belt pouch, then to the loading port, once (box magazine) or
## once per round (tube), then back to the fore-end.
func _reload_hand(_b: HumanBody, _sk: Skeleton3D, s: float, up: Vector3, f: Vector3, left: Vector3, fore_pt: Vector3, rl: float) -> Vector3:
	var u := clampf(reload_t / maxf(reload_len, 0.01), 0.0, 1.0)
	var pouch := _G.origin + left * (0.24 * s) - up * (0.3 * s) - f * (0.12 * s)
	var port := _G * _load
	var cyc := u * float(reload_rounds)
	var ph := cyc - floorf(cyc)
	if u >= 1.0:
		ph = 1.0
	var to_pouch := smoothstep(0.0, 0.3, ph)
	var to_port := smoothstep(0.38, 0.75, ph)
	var p := fore_pt.lerp(pouch, to_pouch).lerp(port, to_port)
	if u > 0.85:
		p = p.lerp(fore_pt, smoothstep(0.85, 1.0, u))
	return p.lerp(fore_pt, 1.0 - rl)


## The arm targets HumanBody puts the wrists at: [wrist point, elbow pole] in skeleton space.
func arm_target(_b: HumanBody, _sk: Skeleton3D, side: int, _sh: Vector3, _arm: float) -> Array:
	if not _ready:
		return []
	if side == 1:
		return [_hr.origin, _pole_r]
	if not _two:
		return []
	return [_hl.origin, _pole_l]


## After the arms are posed: turn both hands so the fists sit round the grip and the fore-end.
func orient_hands(b: HumanBody, sk: Skeleton3D) -> void:
	if not _ready:
		return
	for side in 2:
		if side == 0 and not _two:
			continue
		var key := "hand_r" if side == 1 else "hand_l"
		if not b.bones.has(key):
			continue
		var w: float = b._arm_w[side]
		if w < 0.001:
			continue
		var hb: int = b.bones[key]
		var cur := sk.get_bone_global_pose(hb)
		var want := (_hr if side == 1 else _hl).basis
		var q := cur.basis.get_rotation_quaternion().slerp(want.orthonormalized().get_rotation_quaternion(), smoothstep(0.0, 1.0, w))
		cur.basis = Basis(q) * Basis.from_scale(cur.basis.get_scale())
		sk.set_bone_global_pose(hb, cur)


# ======================================================================== motion over time
func _tick(delta: float) -> void:
	var want := 1.0 if (aiming and reload_t < 0.0) else 0.0
	aim = move_toward(aim, want, delta * (5.5 if want > aim else 4.0))
	recoil *= exp(-delta * 10.0)
	if recoil < 0.002:
		recoil = 0.0
	if reload_t >= 0.0:
		reload_t += delta
		if reload_t > reload_len + 0.15:
			reload_t = -1.0
	if cycle_t >= 0.0:
		cycle_t += delta
		if cycle_t > 0.9:
			cycle_t = -1.0
	_two = two_hands(null)


## 0..1: how far into the reload pose the gun is (eases in and out).
func _reload_k() -> float:
	if reload_t < 0.0:
		return 0.0
	return smoothstep(0.0, 0.18, reload_t) * (1.0 - smoothstep(reload_len - 0.1, reload_len + 0.12, reload_t))


func _pose_parts() -> void:
	var c := cycle_t
	if gun == null or not is_instance_valid(gun):
		return   # put away: the arms ease down, the parts are gone with the model
	for part: String in _moving:
		var nv: Variant = _moving[part][0]
		if not is_instance_valid(nv):
			continue
		var n := nv as Node3D
		var rest: Transform3D = _moving[part][1]
		var t := rest
		match part:
			"Lever":   # down and back up after each shot
				var a := 0.0
				if c >= 0.0:
					a = sin(clampf((c - 0.08) / 0.42, 0.0, 1.0) * PI) * 0.95
				t = rest * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO)
			"Pump":    # slides back and forward
				var d := 0.0
				if c >= 0.0:
					d = sin(clampf((c - 0.12) / 0.4, 0.0, 1.0) * PI) * 0.1
				t = rest.translated_local(Vector3(0, 0, d))
			"Bolt":    # up, back, forward, down
				var up := 0.0
				var back := 0.0
				if c >= 0.0:
					var u := clampf((c - 0.15) / 0.6, 0.0, 1.0)
					up = smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.8, 1.0, u))
					back = sin(clampf((u - 0.2) / 0.6, 0.0, 1.0) * PI) * 0.07
				t = rest * Transform3D(Basis(Vector3.BACK, -up * 1.2), Vector3(0, 0, back))
			"Slide":   # snaps back with the shot
				var d2 := 0.0
				if c >= 0.0:
					d2 = (1.0 - clampf(c / 0.09, 0.0, 1.0)) * 0.03
				t = rest.translated_local(Vector3(0, 0, d2))
			"Hinge":   # the barrels tip down to load
				var open := 0.0
				if reload_t >= 0.0:
					var u2 := reload_t / maxf(reload_len, 0.01)
					open = smoothstep(0.05, 0.22, u2) * (1.0 - smoothstep(0.78, 0.95, u2))
				t = rest * Transform3D(Basis(Vector3.RIGHT, -open * 0.6), Vector3.ZERO)
			"Cylinder":   # turns a sixth after each shot, swings out to load
				var spin := 0.0
				if c >= 0.0:
					spin = smoothstep(0.0, 0.12, c) * TAU / 6.0
				var out := 0.0
				if reload_t >= 0.0:
					var u3 := reload_t / maxf(reload_len, 0.01)
					out = smoothstep(0.05, 0.2, u3) * (1.0 - smoothstep(0.82, 0.96, u3))
				t = rest.translated_local(Vector3(0.03 * out, -0.012 * out, 0)) * Transform3D(Basis(Vector3.BACK, spin), Vector3.ZERO)
		n.transform = t
	if cycle_t < 0.0 and _moving.has("Cylinder"):
		pass


## A basis whose -Z is `dir` and whose +Y leans to `up`.
static func _basis_along(dir: Vector3, up: Vector3) -> Basis:
	var z := -dir.normalized()
	var y := (up - z * up.dot(z))
	if y.length() < 0.01:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


static func _slerp(a: Basis, b: Basis, t: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), clampf(t, 0.0, 1.0)))
