class_name SocialBoxPose
extends RefCounted
## How a boxer holds his arms in the ring (social seat). HumanBody asks this object where the fists go,
## through the same small hooks the guns seat added (hold_pose: wants / two_hands / pose_body / arm_target /
## orient_hands). Guard up by the chin, a straight jab, a looping hook with the elbow high, both gloves up to
## block, a lean for a dodge. Every PC runs it for every boxer it sees; the host only says what was thrown.

var active := true
var block := false               # wanted: the guard is up (Space held / as told by the host)
var _block_k := 0.0              # 0..1 eased
var _punch := ""                 # "jab" / "hook" / ""
var _side := 0                   # 0 = left fist, 1 = right fist
var _t := 0.0                    # seconds into the punch
var _next_jab_side := 0
var _dodge := 0.0                # -1..1: lean to the left / right, settles by itself
var _cheer := 0.0                # seconds left of a winner's raised glove
var _t_pos := [Vector3.ZERO, Vector3.ZERO]
var _t_pole := [Vector3.ZERO, Vector3.ZERO]
var _ready := false

const JAB_LEN := 0.32
const HOOK_LEN := 0.58


func throw(kind: String) -> void:
	_punch = kind
	_t = 0.0
	if kind == "hook":
		_side = 1
	else:
		_side = _next_jab_side
		_next_jab_side = 1 - _next_jab_side


func dodge(dir: float) -> void:
	_dodge = clampf(dir, -1.0, 1.0)


func cheer(secs: float) -> void:
	_cheer = secs


func wants(_b: HumanBody) -> bool:
	return active


func two_hands(_b: HumanBody) -> bool:
	return true


## 0..1 how far the punch is out.
func _ext() -> float:
	if _punch == "jab":
		if _t < 0.09:
			return smoothstep(0.0, 0.09, _t)
		if _t < 0.15:
			return 1.0
		return 1.0 - smoothstep(0.15, JAB_LEN, _t)
	if _punch == "hook":
		if _t < 0.16:
			return -smoothstep(0.0, 0.16, _t) * 0.35     # a little wind-up
		if _t < 0.3:
			return lerpf(-0.35, 1.0, smoothstep(0.16, 0.3, _t))
		if _t < 0.36:
			return 1.0
		return 1.0 - smoothstep(0.36, HOOK_LEN, _t)
	return 0.0


func pose_body(b: HumanBody, sk: Skeleton3D, delta: float) -> void:
	_t += delta
	if _punch == "jab" and _t > JAB_LEN or _punch == "hook" and _t > HOOK_LEN:
		_punch = ""
	_block_k = move_toward(_block_k, 1.0 if block else 0.0, delta * 9.0)
	_dodge = move_toward(_dodge, 0.0, delta * 2.6)
	_cheer = maxf(0.0, _cheer - delta)
	if not (b.bones.has("upperarm_r") and b.bones.has("upperarm_l") and b.bones.has("hand_r") and b.bones.has("Head")):
		_ready = false
		return
	var up: Vector3 = b._up_s.normalized()
	var f: Vector3 = b._fwd_s.normalized()
	var left: Vector3 = b._left_s.normalized()
	var e := _ext()
	# the chest leans into a punch and sideways in a dodge; a little crouch in the guard
	if b.bones.has("spine_03"):
		var cb: int = b.bones["spine_03"]
		var gc := sk.get_bone_global_pose(cb)
		var fwd_lean := 0.1 + 0.16 * maxf(e, 0.0) - 0.05 * _block_k
		var twist := 0.0
		if _punch == "hook":
			twist = -0.45 * e if e > 0.0 else 0.35 * -e
		elif _punch == "jab":
			twist = (0.18 if _side == 0 else -0.18) * e
		gc.basis = Basis(up, twist) * Basis(f, -_dodge * 0.32) * Basis(left, fwd_lean) * gc.basis
		sk.set_bone_global_pose(cb, gc)
	var head := sk.get_bone_global_pose(b.bones["Head"]).origin
	for side in 2:
		var ua: int = b.bones["upperarm_l" if side == 0 else "upperarm_r"]
		var sh := sk.get_bone_global_pose(ua).origin
		var arm := b._chain_len(sk, ua, b.bones["lowerarm_l" if side == 0 else "lowerarm_r"], b.bones["hand_l" if side == 0 else "hand_r"])
		var out := left if side == 0 else -left
		# guard: gloves in front of the chin, the lead (left) glove a little further out
		var guard := head - up * arm * 0.3 + f * arm * (0.5 if side == 0 else 0.38) + out * arm * 0.16
		var pole := sh + out * arm * 0.55 - up * arm * 1.0
		# block: both gloves up in front of the face, forearms close
		var blk := head - up * arm * 0.05 + f * arm * 0.34 + out * arm * 0.07
		var p := guard.lerp(blk, _block_k)
		if _cheer > 0.0 and side == 1:
			p = sh + up * arm * 0.95 + out * arm * 0.15
			pole = sh + out * arm * 0.8
		elif _punch != "" and side == _side:
			if _punch == "jab":
				var hit := head - up * arm * 0.18 + f * arm * 1.0 + out * arm * 0.03
				p = p.lerp(hit, e)
			else:
				# the hook: out to the side and round, the elbow up level with the fist
				var wind := sh + out * arm * 0.55 - up * arm * 0.25 + f * arm * 0.15
				var land := head - up * arm * 0.15 + f * arm * 0.72 - out * arm * 0.22
				if _t < 0.16:
					p = p.lerp(wind, smoothstep(0.0, 0.16, _t))
				elif _t < 0.3:
					p = wind.lerp(land, smoothstep(0.16, 0.3, _t))
				elif _t < 0.36:
					p = land
				else:
					p = land.lerp(p, smoothstep(0.36, HOOK_LEN, _t))
				pole = sh + out * arm * 0.9 + up * arm * 0.15 - f * arm * 0.2
		_t_pos[side] = p
		_t_pole[side] = pole
	_ready = true


func arm_target(_b: HumanBody, _sk: Skeleton3D, side: int, _sh: Vector3, _arm: float) -> Array:
	if not _ready:
		return []
	return [_t_pos[side], _t_pole[side]]


func orient_hands(_b: HumanBody, _sk: Skeleton3D) -> void:
	pass
