class_name CharacterRig
extends Node3D

signal footfall(running: bool)
## Big-head segmented character: builds from an appearance dict, animates procedurally
## (walk, idle, wobble, sit, carry, emotes, face), and does ragdoll with one rigid body per segment.
## Model space: faces +Z, Y up, feet at y=0. (The owner rotates this node so it faces -Z.)

const PART_DIR := "res://assets/models/character/"
## v3 caricature set (four body types with their own proportions); used when present.
const PART_DIR_V3 := "res://assets/models/character_v3/"
const BODY_KEYS: Array[String] = ["regular", "belly", "beanpole", "stocky"]
static var _v3_state := -1
static var _sock_cache: Dictionary = {}
var _sk: Dictionary = {}       # this character's sockets (depends on body type)
var _head_scale := 1.0
## Skinned caricature human (HumanBody) when those files exist; this rig then only forwards.
var human: HumanBody = null
const LAYER_WORLD := 1
const LAYER_VEHICLE := 4  # bit value of layer 3
const LAYER_RAGDOLL := 8  # bit value of layer 4

static var _mesh_cache: Dictionary = {}
static var _sockets: Dictionary = {}

var appearance: Dictionary = {}
var pelvis: Node3D
var body: Node3D  # squash/lean container below pelvis
var neck: Node3D
var head_pivot: Node3D
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var wrists: Array[Node3D] = []
var hips: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var eyes: Array[Node3D] = []
var brows: Array[Node3D] = []
var mouths: Dictionary = {}
var pompom: Node3D = null
var carry_socket: Node3D
## How the carried thing is held: "front" = hugged with both hands (crates, sacks, presents),
## "shoulder" = slung over the right shoulder (trees, the big gift sack).
var carry_mode := "front"
var carry_grip := 0.36      # wanted gap between the wrists (= the carried thing's width)
var _grip_adj := 0.0
var fluff: Node3D  # hair + hat live here and lag behind the head (secondary motion)

# animation state
var phase := 0.0
var head_spring := Vector3.ZERO
var head_spring_vel := Vector3.ZERO
var pompom_vel := Vector3.ZERO
var pompom_off := Vector3.ZERO
var _prev_vel := Vector3.ZERO
var blink_t := 2.0
# derp: googly pupils that slosh around, tongue, teeth, silly noses, cross-eyed moments
var googly: Array[MeshInstance3D] = []
var _pup_off: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pup_vel: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _eye_base: Array[float] = [1.0, 1.0]
var _eye_front := 0.05
var _pup_r := 0.03
var _derp_t := 6.0
var _derp_left := 0.0
var tongue: Node3D
var _last_acc := Vector3.ZERO
var expression := "smile"
var expression_timer := 0.0
var squash := 0.0
var squash_vel := 0.0
var emote := ""
var emote_t := 0.0
var _arm_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _fluff_r := Vector3.ZERO
var _fluff_v := Vector3.ZERO
var _prev_head_rot := Vector3.ZERO
var _look_t := 3.0
var _look_yaw := 0.0

# ragdoll
var ragdolling := false
var _rd_bodies: Array = []  # [{node, body}]
var _rd_joints: Array = []
var _blend_t := 1.0
var _blend_from: Array = []  # local transforms at end of ragdoll


static func sockets() -> Dictionary:
	if _sockets.is_empty():
		_sockets = {
			"pelvis": [0, 0.56, 0], "neck": [0, 0.92, 0], "shoulder_l": [0.2, 0.86, 0], "shoulder_r": [-0.2, 0.86, 0],
			"elbow_offset": [0, -0.2, 0], "wrist_offset": [0, -0.19, 0], "hip_l": [0.09, 0.56, 0], "hip_r": [-0.09, 0.56, 0],
			"knee_offset": [0, -0.23, 0], "ankle_offset": [0, -0.21, 0],
			"eye_l_in_head": [0.115, 0.31, 0.235], "eye_r_in_head": [-0.115, 0.31, 0.235],
			"brow_l_in_head": [0.115, 0.43, 0.235], "brow_r_in_head": [-0.115, 0.43, 0.235],
			"mouth_in_head": [0, 0.16, 0.265], "pompom_in_head": [0, 0.75, -0.12], "head_radius": 0.3,
		}
		var path := PART_DIR + "sockets.json"
		if FileAccess.file_exists(path):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				for k in d:
					_sockets[k] = d[k]
	return _sockets


static func has_v3() -> bool:
	if HumanBody.available():
		return true
	if _v3_state == -1:
		_v3_state = 1 if FileAccess.file_exists(PART_DIR_V3 + "sockets_regular.json") else 0
	return _v3_state == 1


## Sockets for a body type: v3 per-body json on top of the v2 defaults.
static func body_sockets(body: int) -> Dictionary:
	var key := BODY_KEYS[clampi(body, 0, 3)] if has_v3() else "v2"
	if _sock_cache.has(key):
		return _sock_cache[key]
	var d := sockets().duplicate()
	if key != "v2":
		var path := PART_DIR_V3 + "sockets_%s.json" % key
		if FileAccess.file_exists(path):
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if j is Dictionary:
				for k in j:
					d[k] = j[k]
	_sock_cache[key] = d
	return d


func body_key() -> String:
	return BODY_KEYS[clampi(int(appearance.get("body", 0)), 0, 3)]


func _v(key: String) -> Vector3:
	var a: Variant = (_sk if not _sk.is_empty() else sockets()).get(key, [0, 0, 0])
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func part_mesh(part: String) -> Mesh:
	if _mesh_cache.has(part):
		return _mesh_cache[part]
	var path := PART_DIR + part + ".glb"
	if has_v3() and ResourceLoader.exists(PART_DIR_V3 + part + ".glb"):
		path = PART_DIR_V3 + part + ".glb"
	elif has_v3() and not ResourceLoader.exists(path):
		path = PART_DIR_V3 + part + ".glb"
	var m: Mesh = null
	if ResourceLoader.exists(path):
		m = Toon.first_mesh(path)
	_mesh_cache[part] = m
	return m


# ======================================================================== build
func build(app: Dictionary) -> void:
	appearance = Settings.sanitize_appearance(app)
	if ragdolling:
		_clear_ragdoll()
	_blend_from.clear()
	_blend_t = 1.0
	_sk = body_sockets(int(appearance.get("body", 0)))
	_head_scale = float(_sk.get("head_scale", 1.0)) if has_v3() else 1.0
	for c in get_children():
		c.free()
	shoulders.clear(); elbows.clear(); wrists.clear(); hips.clear(); knees.clear(); ankles.clear()
	eyes.clear(); brows.clear(); mouths.clear(); pompom = null
	human = null
	if HumanBody.available():
		_build_human()
		return

	var col := _colors()
	pelvis = _joint(self, "Pelvis", _v("pelvis"))
	body = _joint(pelvis, "Body", Vector3.ZERO)
	var torso_part := "torso_sweater" if appearance.top == "sweater" else ("torso_b_tee_overalls" if appearance.body == 1 else "torso_tee_overalls")
	if has_v3():
		torso_part = "torso_%s_%s" % [String(appearance.top), body_key()]
		if part_mesh(torso_part) == null:
			torso_part = "torso_tee_overalls_%s" % body_key()
	if not _add_part(body, torso_part, col):
		_fallback_torso(body, col)
	if appearance.scarf:
		if not _add_part(body, "scarf", col):
			var t := _prim(body, TorusMesh.new(), col.accent, Vector3(0, 0.34, 0))
			(t.mesh as TorusMesh).inner_radius = 0.06
			(t.mesh as TorusMesh).outer_radius = 0.13
			t.scale = Vector3(1, 0.6, 1)
	carry_socket = _joint(body, "Carry", Vector3(0, 0.2, 0.32))

	neck = _joint(body, "Neck", _v("neck") - _v("pelvis"))
	if has_v3():
		_add_part(neck, "neck_" + body_key(), col)
	head_pivot = _joint(neck, "Head", _v("head_offset") if has_v3() else Vector3.ZERO)
	head_pivot.scale = Vector3.ONE * _head_scale
	if not _add_part(head_pivot, "head", col):
		var h := _prim(head_pivot, SphereMesh.new(), col.skin, Vector3(0, 0.29, 0))
		(h.mesh as SphereMesh).radius = 0.3
		(h.mesh as SphereMesh).height = 0.58
		h.scale = Vector3(1.03, 1.0, 0.95)
		var nose := _prim(head_pivot, SphereMesh.new(), col.skin.darkened(0.06), Vector3(0, 0.24, 0.285))
		(nose.mesh as SphereMesh).radius = 0.035
		(nose.mesh as SphereMesh).height = 0.07
	# face
	for side in [0, 1]:
		var e := _joint(head_pivot, "Eye%d" % side, _v("eye_l_in_head" if side == 0 else "eye_r_in_head"))
		if not _add_part(e, "eye", col):
			var w := _prim(e, SphereMesh.new(), col.white, Vector3.ZERO)
			(w.mesh as SphereMesh).radius = 0.085
			(w.mesh as SphereMesh).height = 0.17
			w.scale = Vector3(1, 1.1, 0.55)
			var p := _prim(e, SphereMesh.new(), col.pupil, Vector3(0, -0.005, 0.042))
			(p.mesh as SphereMesh).radius = 0.034
			(p.mesh as SphereMesh).height = 0.068
			p.scale = Vector3(1, 1, 0.5)
		if side == 1:
			e.scale.x = -1.0
		eyes.append(e)
		var b := _joint(head_pivot, "Brow%d" % side, _v("brow_l_in_head" if side == 0 else "brow_r_in_head"))
		if not _add_part(b, "brow", col):
			var bm := _prim(b, CapsuleMesh.new(), col.hair, Vector3.ZERO)
			(bm.mesh as CapsuleMesh).radius = 0.012
			(bm.mesh as CapsuleMesh).height = 0.07
			bm.rotation.z = PI * 0.5
		if side == 1:
			b.scale.x = -1.0
		brows.append(b)
	if part_mesh("blush") != null and sockets().has("blush_l_in_head"):
		for side in [0, 1]:
			var bl := _joint(head_pivot, "Blush%d" % side, _v("blush_l_in_head") * Vector3(1.0 if side == 0 else -1.0, 1.0, 1.0))
			_add_part(bl, "blush", col)
			if side == 1:
				bl.scale.x = -1.0
	for mname in ["smile", "open", "flat", "grin"]:
		var mj := _joint(head_pivot, "Mouth_" + mname, _v("mouth_in_head"))
		if mname == "grin" and part_mesh("mouth_grin") == null:
			mj.queue_free()
			continue
		if not _add_part(mj, "mouth_" + mname, col):
			var mm := _prim(mj, CapsuleMesh.new(), col.dark, Vector3.ZERO)
			(mm.mesh as CapsuleMesh).radius = 0.012 if mname != "open" else 0.03
			(mm.mesh as CapsuleMesh).height = 0.07 if mname != "open" else 0.06
			mm.rotation.z = PI * 0.5 if mname != "open" else 0.0
			if mname == "smile":
				mm.scale = Vector3(1, 1, 0.6)
		mj.visible = mname == "smile"
		mouths[mname] = mj
	_derp_build(col)
	# hair / hat / facial: hair and hats sit on a "fluff" pivot at the head centre that wobbles on a spring
	fluff = _joint(head_pivot, "Fluff", Vector3(0, 0.29, 0))
	if appearance.hair != "none":
		var hair_part: String = "hair_" + appearance.hair
		if appearance.hat != "none" and appearance.hair == "bun":
			hair_part = "hair_short"
		if appearance.hat not in ["none", "antlers"] and appearance.hair == "mohawk":
			hair_part = "hair_short"  # the crest would poke through hats
		if not _add_part(fluff, hair_part, col, Vector3(0, -0.29, 0)):
			_fallback_hair(col)
	if appearance.hat != "none":
		if not _add_part(fluff, "hat_" + appearance.hat, col, Vector3(0, -0.29, 0)):
			_fallback_hat(col)
		if appearance.hat == "santa" or appearance.hat == "beanie":
			if appearance.hat == "santa":
				pompom = _joint(fluff, "Pompom", _v("pompom_in_head") - Vector3(0, 0.29, 0))
				if not _add_part(pompom, "hat_santa_pompom", col):
					var pp := _prim(pompom, SphereMesh.new(), col.white, Vector3.ZERO)
					(pp.mesh as SphereMesh).radius = 0.06
					(pp.mesh as SphereMesh).height = 0.12
	if appearance.facial != "none":
		if not _add_part(head_pivot, appearance.facial, col):
			var fm := _prim(head_pivot, CapsuleMesh.new(), col.hair, _v("mouth_in_head") + Vector3(0, 0.05, 0.01))
			(fm.mesh as CapsuleMesh).radius = 0.025
			(fm.mesh as CapsuleMesh).height = 0.16
			fm.rotation.z = PI * 0.5
	if appearance.glasses:
		if not _add_part(head_pivot, "glasses", col):
			for side in [-1, 1]:
				var g := _prim(head_pivot, TorusMesh.new(), col.dark, _v("eye_l_in_head") * Vector3(side, 1, 1) + Vector3(0, 0, 0.03))
				(g.mesh as TorusMesh).inner_radius = 0.07
				(g.mesh as TorusMesh).outer_radius = 0.085
				g.rotation.x = PI * 0.5
	# arms
	for side in [0, 1]:
		var s := _joint(body, "Shoulder%d" % side, _v("shoulder_l" if side == 0 else "shoulder_r") - _v("pelvis"))
		if appearance.body == 1 and not has_v3():
			s.position.x *= 0.92
		if not _add_part(s, _limb("upper_arm"), col):
			_capsule(s, 0.045, 0.24, appearance.top == "sweater" and col.shirt or col.shirt, Vector3(0, -0.1, 0))
		var e := _joint(s, "Elbow%d" % side, _v("elbow_offset"))
		if not _add_part(e, _limb("lower_arm"), col):
			_capsule(e, 0.038, 0.22, col.shirt if appearance.top == "sweater" else col.skin, Vector3(0, -0.095, 0))
		var w := _joint(e, "Wrist%d" % side, _v("wrist_offset"))
		if not _add_part(w, "hand", col):
			var hm := _prim(w, SphereMesh.new(), col.skin, Vector3(0, -0.04, 0))
			(hm.mesh as SphereMesh).radius = 0.06
			(hm.mesh as SphereMesh).height = 0.12
		shoulders.append(s); elbows.append(e); wrists.append(w)
	# legs (attach to pelvis so the body can lean independently)
	for side in [0, 1]:
		var h := _joint(pelvis, "Hip%d" % side, _v("hip_l" if side == 0 else "hip_r") - _v("pelvis"))
		if not _add_part(h, _limb("upper_leg"), col):
			_capsule(h, 0.058, 0.27, col.pants, Vector3(0, -0.11, 0))
		var k := _joint(h, "Knee%d" % side, _v("knee_offset"))
		if not _add_part(k, _limb("lower_leg"), col):
			_capsule(k, 0.05, 0.25, col.pants, Vector3(0, -0.1, 0))
		var a := _joint(k, "Ankle%d" % side, _v("ankle_offset"))
		if not _add_part(a, "shoe", col):
			var sm := _prim(a, SphereMesh.new(), col.shoes, Vector3(0, -0.06, 0.04))
			(sm.mesh as SphereMesh).radius = 0.08
			(sm.mesh as SphereMesh).height = 0.16
			sm.scale = Vector3(0.8, 0.65, 1.45)
		hips.append(h); knees.append(k); ankles.append(a)


## Skinned human: the rig's joints become bone attachments so the rest of the game (held items,
## carried crates, dizzy stars, snow splats) keeps working unchanged.
func _build_human() -> void:
	human = HumanBody.new()
	human.name = "Human"
	add_child(human)
	human.build(appearance)
	human.footfall_cb = func(running: bool) -> void: footfall.emit(running)
	var at: Dictionary = human.attach
	pelvis = at.get("pelvis")
	body = at.get("spine_03")
	neck = at.get("Head")
	head_pivot = at.get("Head")
	shoulders.assign([at.get("upperarm_l"), at.get("upperarm_r")])
	elbows.assign(shoulders)
	# hand sockets: holders that undo the hand bone's rest rotation (+Z forward, +Y up at rest)
	for side in ["l", "r"]:
		var ha: BoneAttachment3D = at.get("hand_" + side)
		var holder := Node3D.new()
		holder.name = "Grip_" + side
		if ha:
			ha.add_child(holder)
			holder.transform = human.grip_frame(side)
		wrists.append(holder)
	carry_socket = Node3D.new()
	carry_socket.name = "Carry"
	if body:
		body.add_child(carry_socket)
		if human.is_animal:
			carry_socket.transform = human.back_frame()
	else:
		add_child(carry_socket)


func _limb(part: String) -> String:
	if has_v3() and part_mesh("%s_%s" % [part, body_key()]) != null:
		return "%s_%s" % [part, body_key()]
	return part


func _googly() -> bool:
	return String(appearance.get("eyes", "googly")) in ["googly", "wonky"]


## Derpy extras: loose googly pupils, uneven eyes, buck teeth, a tongue, silly noses.
func _derp_build(col: Dictionary) -> void:
	googly.clear()
	tongue = null
	var style := String(appearance.get("eyes", "googly"))
	_eye_base = [1.0, 1.0]
	if style == "googly":
		_eye_base = [1.15, 1.15]
	elif style == "wonky":
		_eye_base = [1.35, 0.85]
	var em := part_mesh("eye")
	if em:
		var ab := em.get_aabb()
		_eye_front = ab.end.z + 0.002
		_pup_r = minf(ab.size.x, ab.size.y) * 0.2
	for i in eyes.size():
		var e := eyes[i]
		e.scale = Vector3(_eye_base[i] * (1.0 if i == 0 else -1.0), _eye_base[i], _eye_base[i])
		if _googly():
			var p := _prim(e, SphereMesh.new(), Color(appearance.eye_color).darkened(0.6), Vector3(0, 0, _eye_front))
			(p.mesh as SphereMesh).radius = _pup_r
			(p.mesh as SphereMesh).height = _pup_r * 2.0
			p.scale = Vector3(1, 1, 0.35)
			var sh := _prim(p, SphereMesh.new(), Color.WHITE, Vector3(_pup_r * 0.35, _pup_r * 0.4, _pup_r * 0.8))
			(sh.mesh as SphereMesh).radius = _pup_r * 0.28
			(sh.mesh as SphereMesh).height = _pup_r * 0.56
			googly.append(p)
	var mouth := _v("mouth_in_head")
	var derp := String(appearance.get("derp", "none"))
	if derp in ["buck_teeth", "both"]:
		for sx in [-1.0, 1.0]:
			var tooth := _prim(head_pivot, BoxMesh.new(), col.white, mouth + Vector3(sx * 0.0125, -0.016, 0.022))
			(tooth.mesh as BoxMesh).size = Vector3(0.022, 0.03, 0.012)
			tooth.rotation.z = sx * -0.06
	tongue = _joint(head_pivot, "Tongue", mouth + Vector3(0.012, -0.02, 0.02))
	var tm := _prim(tongue, CapsuleMesh.new(), Color("#ff7f9a"), Vector3(0, -0.035, 0.01))
	(tm.mesh as CapsuleMesh).radius = 0.022
	(tm.mesh as CapsuleMesh).height = 0.075
	tm.scale = Vector3(1.0, 1.0, 0.5)
	tongue.visible = derp in ["tongue", "both"]
	match String(appearance.get("nose", "button")):
		"big":
			var bn := _prim(head_pivot, SphereMesh.new(), Color(appearance.skin).darkened(0.08).lerp(Color("#f08a7a"), 0.25), Vector3(0, 0.205, 0.285))
			(bn.mesh as SphereMesh).radius = 0.062
			(bn.mesh as SphereMesh).height = 0.11
		"long":
			var ln := _prim(head_pivot, CapsuleMesh.new(), Color(appearance.skin).darkened(0.06), Vector3(0, 0.21, 0.31))
			(ln.mesh as CapsuleMesh).radius = 0.03
			(ln.mesh as CapsuleMesh).height = 0.16
			ln.rotation.x = PI * 0.5 - 0.25


func _colors() -> Dictionary:
	var a := appearance
	var hat_c := Color(a.hat_color)
	return {
		"skin": Color(a.skin), "hair": Color(a.hair_color), "shirt": Color(a.shirt), "pants": Color(a.pants),
		"shoes": Color(a.shoes), "hat": hat_c, "accent": Color("#f3e6c8"), "accent2": Color("#c0392b"),
		"white": Color("#fbfbf8"), "dark": Color("#2a2730"), "pupil": Color("#1d1a26") if not _googly() else Color("#fbfbf8"), "glass": Color(0.75, 0.9, 1.0),
		"red": Color("#d23a35"), "iris": Color(a.eye_color) if not _googly() else Color("#fbfbf8"), "shine": Color(1, 1, 1),
		"blush": Color("#f59a9a"), "tongue": Color("#e86a6a"), "bulb": Color("#ffd28a"),
	}


func _joint(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = n
	j.position = pos
	parent.add_child(j)
	return j


func _add_part(parent: Node3D, part: String, col: Dictionary, offset: Vector3 = Vector3.ZERO) -> bool:
	var m := part_mesh(part)
	if m == null:
		return false
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = part
	mi.position = offset
	parent.add_child(mi)
	for s in m.get_surface_count():
		var src := m.surface_get_material(s)
		var mname := src.resource_name.to_lower() if src else ""
		var c: Color = col.get(mname, src.albedo_color if src is BaseMaterial3D else Color.WHITE)
		mi.set_surface_override_material(s, Toon.char_mat(c))
	return true


func _prim(parent: Node3D, mesh: PrimitiveMesh, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = Toon.char_mat(c)
	parent.add_child(mi)
	return mi


func _capsule(parent: Node3D, r: float, h: float, c: Color, pos: Vector3) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 4
	return _prim(parent, cm, c, pos)


func _fallback_torso(parent: Node3D, col: Dictionary) -> void:
	var top := _prim(parent, SphereMesh.new(), col.shirt, Vector3(0, 0.2, 0))
	(top.mesh as SphereMesh).radius = 0.18
	(top.mesh as SphereMesh).height = 0.38
	top.scale = Vector3(1.0, 1.0, 0.75)
	if appearance.top == "sweater":
		var band := _prim(parent, CylinderMesh.new(), col.accent2, Vector3(0, 0.2, 0))
		(band.mesh as CylinderMesh).top_radius = 0.183
		(band.mesh as CylinderMesh).bottom_radius = 0.183
		(band.mesh as CylinderMesh).height = 0.06
		band.scale = Vector3(1, 1, 0.76)
	var bottom := _prim(parent, SphereMesh.new(), col.pants, Vector3(0, 0.04, 0))
	(bottom.mesh as SphereMesh).radius = 0.175
	(bottom.mesh as SphereMesh).height = 0.3
	bottom.scale = Vector3(1.0, 1.0, 0.78)
	if appearance.top != "sweater":
		var bib := _prim(parent, BoxMesh.new(), col.pants, Vector3(0, 0.17, 0.115))
		(bib.mesh as BoxMesh).size = Vector3(0.2, 0.18, 0.04)
		for side in [-1, 1]:
			var strap := _prim(parent, BoxMesh.new(), col.pants, Vector3(0.075 * side, 0.29, 0.06))
			(strap.mesh as BoxMesh).size = Vector3(0.04, 0.12, 0.16)
			strap.rotation.x = -0.5
			var btn := _prim(parent, SphereMesh.new(), Color("#e8c547"), Vector3(0.075 * side, 0.24, 0.14))
			(btn.mesh as SphereMesh).radius = 0.015
			(btn.mesh as SphereMesh).height = 0.03
	var neckm := _prim(parent, CylinderMesh.new(), col.skin, Vector3(0, 0.37, 0))
	(neckm.mesh as CylinderMesh).top_radius = 0.05
	(neckm.mesh as CylinderMesh).bottom_radius = 0.06
	(neckm.mesh as CylinderMesh).height = 0.08


func _fallback_hair(col: Dictionary) -> void:
	var cap := _prim(head_pivot, SphereMesh.new(), col.hair, Vector3(0, 0.31, -0.02))
	(cap.mesh as SphereMesh).radius = 0.31
	(cap.mesh as SphereMesh).height = 0.62
	(cap.mesh as SphereMesh).is_hemisphere = false
	cap.scale = Vector3(1.04, 0.98, 0.98)
	cap.position.y = 0.33
	match appearance.hair:
		"spiky":
			for i in 9:
				var a := float(i) / 9.0 * TAU
				var sp := _prim(head_pivot, CylinderMesh.new(), col.hair, Vector3(sin(a) * 0.27, 0.42 + 0.06 * cos(a * 2.0), cos(a) * 0.25))
				(sp.mesh as CylinderMesh).top_radius = 0.0
				(sp.mesh as CylinderMesh).bottom_radius = 0.06
				(sp.mesh as CylinderMesh).height = 0.16
				sp.look_at_from_position(sp.position, sp.position * 2.0 - Vector3(0, 0.3, 0), Vector3.UP)
				sp.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		"long", "ponytail", "bun":
			var back := _prim(head_pivot, SphereMesh.new(), col.hair, Vector3(0, 0.2, -0.13))
			(back.mesh as SphereMesh).radius = 0.28
			(back.mesh as SphereMesh).height = 0.6 if appearance.hair == "long" else 0.4
			back.scale = Vector3(1.05, 1.0, 0.7)
			if appearance.hair == "bun":
				var bun := _prim(head_pivot, SphereMesh.new(), col.hair, Vector3(0, 0.62, -0.1))
				(bun.mesh as SphereMesh).radius = 0.1
				(bun.mesh as SphereMesh).height = 0.2
			elif appearance.hair == "ponytail":
				var pt := _capsule(head_pivot, 0.07, 0.3, col.hair, Vector3(0, 0.3, -0.33))
				pt.rotation.x = 0.5
	# keep the face clear: the hair sphere is pushed back
	cap.position.z = -0.045


func _fallback_hat(col: Dictionary) -> void:
	match appearance.hat:
		"cap":
			var dome := _prim(head_pivot, SphereMesh.new(), col.hat, Vector3(0, 0.36, -0.01))
			(dome.mesh as SphereMesh).radius = 0.305
			(dome.mesh as SphereMesh).height = 0.305
			(dome.mesh as SphereMesh).is_hemisphere = true
			var brim := _prim(head_pivot, CylinderMesh.new(), col.hat.darkened(0.15), Vector3(0, 0.37, 0.28))
			(brim.mesh as CylinderMesh).top_radius = 0.17
			(brim.mesh as CylinderMesh).bottom_radius = 0.17
			(brim.mesh as CylinderMesh).height = 0.02
			brim.scale = Vector3(1.0, 1.0, 0.65)
			var btn := _prim(head_pivot, SphereMesh.new(), col.hat.darkened(0.2), Vector3(0, 0.665, -0.01))
			(btn.mesh as SphereMesh).radius = 0.025
			(btn.mesh as SphereMesh).height = 0.05
		"beanie":
			var dome2 := _prim(head_pivot, SphereMesh.new(), col.hat, Vector3(0, 0.37, -0.01))
			(dome2.mesh as SphereMesh).radius = 0.31
			(dome2.mesh as SphereMesh).height = 0.36
			(dome2.mesh as SphereMesh).is_hemisphere = true
			var cuff := _prim(head_pivot, TorusMesh.new(), col.hat.darkened(0.1), Vector3(0, 0.39, -0.01))
			(cuff.mesh as TorusMesh).inner_radius = 0.27
			(cuff.mesh as TorusMesh).outer_radius = 0.33
			cuff.scale = Vector3(1, 0.7, 1)
			var pp := _prim(head_pivot, SphereMesh.new(), col.accent, Vector3(0, 0.75, -0.02))
			(pp.mesh as SphereMesh).radius = 0.07
			(pp.mesh as SphereMesh).height = 0.14
		"santa":
			var cone := _prim(head_pivot, CylinderMesh.new(), col.red, Vector3(0, 0.56, -0.05))
			(cone.mesh as CylinderMesh).top_radius = 0.02
			(cone.mesh as CylinderMesh).bottom_radius = 0.3
			(cone.mesh as CylinderMesh).height = 0.38
			cone.rotation.x = -0.35
			var fur := _prim(head_pivot, TorusMesh.new(), col.white, Vector3(0, 0.4, -0.01))
			(fur.mesh as TorusMesh).inner_radius = 0.25
			(fur.mesh as TorusMesh).outer_radius = 0.35
			fur.scale = Vector3(1, 0.8, 1)
		"cowboy":
			var crown := _prim(head_pivot, CylinderMesh.new(), col.hat, Vector3(0, 0.55, -0.01))
			(crown.mesh as CylinderMesh).top_radius = 0.2
			(crown.mesh as CylinderMesh).bottom_radius = 0.25
			(crown.mesh as CylinderMesh).height = 0.22
			var brim2 := _prim(head_pivot, CylinderMesh.new(), col.hat, Vector3(0, 0.46, -0.01))
			(brim2.mesh as CylinderMesh).top_radius = 0.48
			(brim2.mesh as CylinderMesh).bottom_radius = 0.48
			(brim2.mesh as CylinderMesh).height = 0.025
			var band := _prim(head_pivot, CylinderMesh.new(), col.dark, Vector3(0, 0.49, -0.01))
			(band.mesh as CylinderMesh).top_radius = 0.235
			(band.mesh as CylinderMesh).bottom_radius = 0.245
			(band.mesh as CylinderMesh).height = 0.04


## Vehicle type while seated ("" on foot) and the steering input (-1..1), set by the owner.
var seat_type := ""
var steer := 0.0
## --- carint seat --- the cabin whose steering wheel the hands hold (null = none), and the room under the seat
var car_wheel: CarInterior = null
var seat_legroom := -1.0


## First-person view: hide the own head so the camera can see out.
func set_first_person(on: bool) -> void:
	if human:
		human.set_first_person(on)
	elif head_pivot:
		head_pivot.visible = not on


## Camera height and distance that frame this character in a portrait preview (fov 40).
func preview_framing() -> Vector2:
	if human == null:
		return Vector2(0.95, 2.6)
	var h := human.height
	var d := maxf(1.3 * h / 0.728, (human.length * 1.1 if human.is_animal else 0.6) / 0.532)
	return Vector2(h * 0.52, maxf(d, 1.6))


## Which creator options make sense for this character ("skin", "hat", "glasses").
static func offers(char_id: String, option: String) -> bool:
	match option:
		"skin":
			return not HumanBody.ANIMALS.has(char_id)
		"hat", "hat_color":
			return not HumanBody.OWN_HEADGEAR.has(char_id)
		"glasses":
			return not HumanBody.NO_GLASSES.has(char_id) and not HumanBody.ANIMALS.has(char_id)
	return true


## World position of the eyes (first-person camera), following sitting.
func eye_position() -> Vector3:
	if human:
		return human.to_global(human.eye_local())
	return global_position + global_transform.basis.y * 1.25


# ======================================================================== animation
## Called every frame by the owner script. vel_local is in model space (+Z forward).
func animate(delta: float, vel_local: Vector3, on_floor: bool, state: String, energy: float = 100.0) -> void:
	if human:
		human.carry_grip = carry_grip
		human.seat_type = seat_type
		human.steer = steer
		human.car_wheel = car_wheel   # --- carint seat ---
		human.seat_legroom = seat_legroom
		human.animate(delta, vel_local, on_floor, state, carry_mode)
		return
	if ragdolling:
		_sync_ragdoll()
		return
	var speed := Vector2(vel_local.x, vel_local.z).length()
	var t := Time.get_ticks_msec() / 1000.0
	var tired := energy < 20.0
	# targets
	var hip_a := [0.0, 0.0]
	var knee_a := [0.0, 0.0]
	var sh_x := [0.0, 0.0]
	var sh_z := [0.12, -0.12]
	var el_x := [-0.15, -0.15]
	var bob := 0.0
	var lean := 0.0
	var head_x := 0.0
	var sway := 0.0
	var twist := 0.0
	if speed > 0.3 or state != "walk":
		_look_yaw = 0.0
	match state:
		"sit", "drive":
			hip_a = [-1.45, -1.45]
			knee_a = [1.35, 1.35]
			sh_x = [-0.9, -0.9] if state == "drive" else [-0.2, -0.2]
			el_x = [-0.6, -0.6] if state == "drive" else [-0.4, -0.4]
			sh_z = [0.05, -0.05]
		"sleep":
			hip_a = [0.0, 0.0]
			sh_z = [0.3, -0.3]
			head_x = 0.4
		_:
			if not on_floor:
				hip_a = [-0.5, 0.25]
				knee_a = [0.9, 0.4]
				sh_x = [-0.3, -0.3]
				sh_z = [1.1, -1.1]
				el_x = [-0.5, -0.5]
			elif speed > 0.3:
				var running := speed > 5.2
				var freq := 1.7 + speed * 0.5
				var prev_phase := phase
				phase = fmod(phase + delta * freq * TAU * 0.5, TAU)
				# a little bounce on every footfall
				if (sin(prev_phase) < 0.0) != (sin(phase) < 0.0):
					squash_vel -= clampf(speed * 0.05, 0.1, 0.4)
					footfall.emit(running)
				var amp := clampf(speed * 0.18, 0.28, 0.9)
				hip_a = [sin(phase) * amp, -sin(phase) * amp]
				knee_a = [maxf(0.0, -cos(phase)) * amp * (1.9 if running else 1.4) + 0.1, maxf(0.0, cos(phase)) * amp * (1.9 if running else 1.4) + 0.1]
				if running:
					# cartoon run: arms pump high and wide, big lean, big bounce
					sh_x = [-sin(phase) * 1.35, sin(phase) * 1.35]
					sh_z = [0.55 + absf(sin(phase)) * 0.25, -0.55 - absf(sin(phase)) * 0.25]
					el_x = [-1.25, -1.25]
					bob = absf(sin(phase)) * 0.09
					lean = 0.32
				else:
					sh_x = [-sin(phase) * amp * 1.1, sin(phase) * amp * 1.1]
					sh_z = [0.2 + speed * 0.02, -0.2 - speed * 0.02]
					el_x = [-0.3 - amp * 0.35, -0.3 - amp * 0.35]
					bob = absf(sin(phase)) * 0.05 * clampf(speed / 3.0, 0.5, 1.5)
					lean = clampf(speed * 0.03, 0.0, 0.18)
				sway = sin(phase) * (0.07 if not running else 0.05)
				twist = sin(phase) * (0.14 if not running else 0.2)
			else:
				# idle: breathing, weight shift, dangling arms, the odd look around
				bob = sin(t * 2.0) * 0.008
				sh_z = [0.13 + sin(t * 2.0) * 0.03, -0.13 - sin(t * 2.0 + 0.4) * 0.03]
				sh_x = [sin(t * 0.9) * 0.05, sin(t * 0.9 + 1.0) * 0.05]
				sway = sin(t * 0.8) * 0.03
				_look_t -= delta
				if _look_t <= 0.0:
					_look_t = randf_range(2.5, 6.0)
					_look_yaw = randf_range(-0.6, 0.6) if randf() < 0.6 else 0.0
	if tired and state == "walk":
		head_x += 0.25
		lean += 0.05
	# emotes override arms
	if emote != "":
		emote_t += delta
		match emote:
			"wave":
				sh_z[1] = -2.6
				sh_x[1] = 0.0
				el_x[1] = 0.0
				el_x[1] = -0.3 + sin(emote_t * 12.0) * 0.5
				if emote_t > 2.0:
					emote = ""
			"swing":
				# raise the tool and bring it down (hoe / axe / watering can)
				var k := clampf(emote_t / 0.55, 0.0, 1.0)
				sh_x[1] = lerpf(-2.6, -0.5, k * k)
				sh_x[0] = lerpf(-1.4, -0.4, k * k)
				el_x[1] = -0.4
				lean = 0.18 * k
				if emote_t > 0.7:
					emote = ""
			"eat":
				# right hand up to the mouth, a little chomp
				sh_x[1] = -2.0 - sin(minf(emote_t * 9.0, PI)) * 0.25
				sh_z[1] = 0.25
				el_x[1] = -1.9
				if emote_t > 0.55:
					emote = ""
			"cheer":
				sh_z = [2.7 + sin(emote_t * 14.0) * 0.15, -2.7 - sin(emote_t * 14.0) * 0.15]
				sh_x = [0.0, 0.0]
				el_x = [-0.2, -0.2]
				bob = absf(sin(emote_t * 7.0)) * 0.14
				if emote_t > 1.8:
					emote = ""
			"shove":
				sh_x = [-1.5, -1.5]
				sh_z = [0.05, -0.05]
				el_x = [0.1, 0.1]
				lean = 0.25
				if emote_t > 0.45:
					emote = ""
			"dance":
				bob = absf(sin(emote_t * 8.0)) * 0.08
				sh_z = [1.8 + sin(emote_t * 8.0) * 0.6, -1.8 + sin(emote_t * 8.0) * 0.6]
				hip_a = [sin(emote_t * 8.0) * 0.3, -sin(emote_t * 8.0) * 0.3]
				lean = sin(emote_t * 4.0) * 0.15
				if emote_t > 4.0:
					emote = ""
	if state == "carry":
		if carry_mode == "shoulder":
			# right hand up on the shoulder steadying the load, left arm swings as usual
			sh_x[1] = -2.55
			sh_z[1] = -0.2
			el_x[1] = -2.1
		else:
			# both arms forward, elbows bent, hands squeezing the sides of the load: the
			# shoulders open or close until the gap between the wrists matches its width
			sh_x = [-0.55, -0.55]
			el_x = [-1.3, -1.3]
			if wrists.size() == 2:
				var sep := wrists[0].global_position.distance_to(wrists[1].global_position)
				_grip_adj = clampf(_grip_adj + (carry_grip - sep) * 3.0 * delta, -0.5, 0.6)
			sh_z = [0.05 + _grip_adj, -0.05 - _grip_adj]
	else:
		_grip_adj = move_toward(_grip_adj, 0.0, delta)
	var k := 1.0 - exp(-delta * 9.0)
	var acc0 := (vel_local - _prev_vel) / maxf(delta, 0.001)
	var dt := minf(delta, 0.05)
	for i in 2:
		hips[i].rotation.x = lerp_angle(hips[i].rotation.x, hip_a[i], k)
		knees[i].rotation.x = lerp_angle(knees[i].rotation.x, knee_a[i], k)
		ankles[i].rotation.x = lerp_angle(ankles[i].rotation.x, -hip_a[i] * 0.3 - knee_a[i] * 0.5, k)
		# arms are springs: they lag behind acceleration and overshoot, so they flop around
		var tx: float = sh_x[i] + clampf(acc0.z * 0.035, -0.6, 0.6)
		var tz: float = sh_z[i] + clampf(-acc0.y * 0.02, -0.4, 0.4) * (1.0 if i == 0 else -1.0)
		_arm_v[i].x += ((tx - shoulders[i].rotation.x) * 70.0 - _arm_v[i].x * 11.5) * dt
		_arm_v[i].y += ((tz - shoulders[i].rotation.z) * 70.0 - _arm_v[i].y * 11.5) * dt
		_arm_v[i].z += ((el_x[i] - elbows[i].rotation.x) * 90.0 - _arm_v[i].z * 12.5) * dt
		shoulders[i].rotation.x += _arm_v[i].x * dt
		shoulders[i].rotation.z += _arm_v[i].y * dt
		elbows[i].rotation.x = clampf(elbows[i].rotation.x + _arm_v[i].z * dt, -2.4, 0.3)
	var sit_drop := -0.0 if (state != "sit" and state != "drive") else 0.0
	pelvis.position.y = lerpf(pelvis.position.y, _v("pelvis").y + bob + sit_drop, k)
	if state == "sleep":
		rotation.x = lerp_angle(rotation.x, -PI * 0.5, k * 0.3)
		pelvis.position.y = lerpf(pelvis.position.y, 0.2, k)
	else:
		rotation.x = lerp_angle(rotation.x, 0.0, k)
	body.rotation.x = lerp_angle(body.rotation.x, lean, k)
	body.rotation.z = lerp_angle(body.rotation.z, sway, k)
	pelvis.rotation.y = lerp_angle(pelvis.rotation.y, twist, k)
	# head wobble spring driven by acceleration
	var acc := (vel_local - _prev_vel) / maxf(delta, 0.001)
	_prev_vel = vel_local
	_last_acc = acc
	var target := Vector3(clampf(-acc.z * 0.024, -0.42, 0.42) + head_x - bob * 1.2, _look_yaw - twist * 0.6, clampf(acc.x * 0.024, -0.42, 0.42) - sway * 1.1)
	head_spring_vel += ((target - head_spring) * 42.0 - head_spring_vel * 9.5) * dt
	head_spring += head_spring_vel * dt
	head_pivot.rotation = Vector3(head_spring.x + sin(t * 1.3) * 0.02, head_spring.y + sin(t * 0.7) * 0.04, head_spring.z)
	# hair + hat lag behind the head's motion and jiggle back
	if fluff:
		var head_rot_v := (head_pivot.rotation - _prev_head_rot) / maxf(delta, 0.001)
		_prev_head_rot = head_pivot.rotation
		var ft := Vector3(clampf(-head_rot_v.x * 0.06, -0.25, 0.25), clampf(-head_rot_v.y * 0.05, -0.2, 0.2), clampf(-head_rot_v.z * 0.06, -0.25, 0.25)) + Vector3(-acc.z, 0.0, acc.x) * 0.004
		_fluff_v += ((ft - _fluff_r) * 120.0 - _fluff_v * 13.0) * dt
		_fluff_r += _fluff_v * dt
		_fluff_r = _fluff_r.clamp(Vector3(-0.3, -0.3, -0.3), Vector3(0.3, 0.3, 0.3))
		fluff.rotation = _fluff_r
		fluff.scale = Vector3(1.0 - squash * 0.25, 1.0 + squash * 0.8, 1.0 - squash * 0.25)
	# squash & stretch (scale the visual body, never a skeleton)
	squash_vel += (-squash * 100.0 - squash_vel * 12.5) * dt
	squash += squash_vel * dt
	squash = clampf(squash, -0.35, 0.35)
	body.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)
	head_pivot.scale = Vector3(1.0 - squash * 0.3, 1.0 + squash * 0.6, 1.0 - squash * 0.3) * _head_scale
	# pompom spring
	if pompom:
		var pacc := -acc * 0.002 + Vector3(0, -0.02, 0)
		pompom_vel += (pacc - pompom_off * 60.0) * delta * 10.0 - pompom_vel * 6.0 * delta
		pompom_off += pompom_vel * delta
		pompom_off = pompom_off.limit_length(0.08)
		pompom.position = _v("pompom_in_head") + pompom_off
	_animate_face(delta, tired or state == "sleep")


func _animate_face(delta: float, sleepy: bool) -> void:
	blink_t -= delta
	var eye_sy := 1.0
	if String(appearance.get("eyes", "")) == "sleepy":
		eye_sy = 0.55
	if sleepy:
		eye_sy = 0.25
	if blink_t < 0.0:
		eye_sy = 0.1
		if blink_t < -0.12:
			blink_t = randf_range(2.0, 5.0)
	for i in eyes.size():
		eyes[i].scale.y = lerpf(eyes[i].scale.y, eye_sy * _eye_base[mini(i, 1)], 0.6)
	# derp moment now and then: cross-eyed, tongue out, mouth open
	_derp_t = 999.0  # (derp moments removed)
	if _derp_left > 0.0:
		_derp_left -= delta
	if tongue:
		var always := String(appearance.get("derp", "none")) in ["tongue", "both"]
		tongue.visible = always or _derp_left > 0.0
		tongue.rotation.z = sin(Time.get_ticks_msec() * 0.009) * 0.3
		tongue.rotation.x = 0.25 + sin(Time.get_ticks_msec() * 0.013) * 0.15
	# googly pupils: they lag behind head moves, sag with gravity and slosh back
	var dt := minf(delta, 0.05)
	for i in googly.size():
		var t2 := Vector2(0.0, -0.45)
		t2 += Vector2(-head_spring_vel.y, head_spring_vel.x) * 0.18
		t2 += Vector2(_last_acc.x, _last_acc.z) * -0.01
		if _derp_left > 0.0:
			t2 = Vector2(-0.75, 0.15)  # both look at the nose
		elif i == 1:
			t2.x = -t2.x  # the right eye is mirrored
		_pup_vel[i] += ((t2 - _pup_off[i]) * 55.0 - _pup_vel[i] * 3.2) * dt
		_pup_off[i] += _pup_vel[i] * dt
		if _pup_off[i].length() > 1.0:
			_pup_off[i] = _pup_off[i].normalized()
			_pup_vel[i] *= -0.4
		googly[i].position = Vector3(_pup_off[i].x * _pup_r * 1.15, _pup_off[i].y * _pup_r * 1.15, _eye_front)
	if expression_timer > 0.0:
		expression_timer -= delta
		if expression_timer <= 0.0:
			set_expression("smile")


func set_expression(e: String, duration: float = 0.0) -> void:
	if human:
		expression = e
		return
	if not mouths.has(e):
		e = "smile" if e == "grin" else e
	expression = e
	expression_timer = duration
	for k in mouths:
		mouths[k].visible = k == e
	var brow_y := 0.0
	if e == "open":
		brow_y = 0.04
	for i in brows.size():
		brows[i].position.y = _v("brow_l_in_head").y + brow_y


func land(impact: float) -> void:
	squash_vel -= clampf(impact * 0.6, 0.5, 6.0)


func jump_stretch() -> void:
	squash_vel += 3.0


func play_emote(e: String) -> void:
	if human:
		human.play_emote(e)
		return
	emote = e
	emote_t = 0.0
	set_expression("grin", 2.0)


# ======================================================================== ragdoll
const SEGMENTS := [
	# [node getter, shape type, radius, height/len, center offset y, mass]
]


func _segment_list() -> Array:
	return [
		{"n": pelvis, "parent": null, "r": 0.17, "h": 0.42, "off": Vector3(0, 0.15, 0), "m": 14.0},
		{"n": neck, "parent": pelvis, "r": 0.3, "h": 0.0, "off": Vector3(0, 0.29, 0), "m": 5.0},
		{"n": shoulders[0], "parent": pelvis, "r": 0.05, "h": 0.22, "off": Vector3(0, -0.1, 0), "m": 2.0},
		{"n": elbows[0], "parent": shoulders[0], "r": 0.05, "h": 0.26, "off": Vector3(0, -0.12, 0), "m": 1.5},
		{"n": shoulders[1], "parent": pelvis, "r": 0.05, "h": 0.22, "off": Vector3(0, -0.1, 0), "m": 2.0},
		{"n": elbows[1], "parent": shoulders[1], "r": 0.05, "h": 0.26, "off": Vector3(0, -0.12, 0), "m": 1.5},
		{"n": hips[0], "parent": pelvis, "r": 0.06, "h": 0.25, "off": Vector3(0, -0.11, 0), "m": 4.0},
		{"n": knees[0], "parent": hips[0], "r": 0.06, "h": 0.3, "off": Vector3(0, -0.13, 0.02), "m": 3.0},
		{"n": hips[1], "parent": pelvis, "r": 0.06, "h": 0.25, "off": Vector3(0, -0.11, 0), "m": 4.0},
		{"n": knees[1], "parent": hips[1], "r": 0.06, "h": 0.3, "off": Vector3(0, -0.13, 0.02), "m": 3.0},
	]


func start_ragdoll(base_velocity: Vector3, impulse: Vector3) -> void:
	if human:
		if not ragdolling:
			ragdolling = true
			human.start_ragdoll(base_velocity, impulse)
		return
	if ragdolling or pelvis == null:
		return
	ragdolling = true
	_blend_t = 1.0
	set_expression("open")
	body.scale = Vector3.ONE
	head_pivot.scale = Vector3.ONE * _head_scale
	var holder := get_tree().current_scene
	var map := {}
	for seg in _segment_list():
		var node: Node3D = seg.n
		var rb := RigidBody3D.new()
		rb.mass = seg.m
		rb.collision_layer = LAYER_RAGDOLL
		rb.collision_mask = LAYER_WORLD | LAYER_VEHICLE
		rb.continuous_cd = true
		rb.angular_damp = 1.5
		rb.linear_damp = 0.1
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.15
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		if seg.h <= 0.0:
			var sp := SphereShape3D.new()
			sp.radius = seg.r
			cs.shape = sp
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = seg.r
			cap.height = maxf(seg.h, seg.r * 2.0 + 0.01)
			cs.shape = cap
		cs.position = seg.off
		rb.add_child(cs)
		holder.add_child(rb)
		rb.global_transform = node.global_transform
		var v := base_velocity + impulse / 30.0 * randf_range(0.8, 1.2)
		rb.linear_velocity = v
		rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		map[node] = rb
		_rd_bodies.append({"n": node, "b": rb})
	for seg in _segment_list():
		if seg.parent == null:
			continue
		var j := ConeTwistJoint3D.new()
		holder.add_child(j)
		j.global_transform = (seg.n as Node3D).global_transform
		j.node_a = (map[seg.parent] as Node).get_path()
		j.node_b = (map[seg.n] as Node).get_path()
		var swing := 0.9 if seg.n == neck else 1.2
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, swing)
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.5)
		_rd_joints.append(j)
	# an extra shove to the torso + head so hits feel punchy
	(map[pelvis] as RigidBody3D).apply_central_impulse(impulse * 0.6)
	(map[neck] as RigidBody3D).apply_central_impulse(impulse * 0.25)


func _sync_ragdoll() -> void:
	for e in _rd_bodies:
		if is_instance_valid(e.b):
			(e.n as Node3D).global_transform = (e.b as RigidBody3D).global_transform


func ragdoll_center() -> Vector3:
	if human:
		return human.ragdoll_center()
	for e in _rd_bodies:
		if e.n == pelvis and is_instance_valid(e.b):
			return (e.b as RigidBody3D).global_position
	return global_position


func ragdoll_speed() -> float:
	if human:
		return human.ragdoll_speed()
	for e in _rd_bodies:
		if e.n == pelvis and is_instance_valid(e.b):
			return (e.b as RigidBody3D).linear_velocity.length()
	return 0.0


## Ends the ragdoll; segments blend back to the animated pose over ~0.4s.
## Cartoon dizzy stars circling the head (after a wipe-out).
func dizzy(seconds: float = 2.6) -> void:
	if head_pivot == null:
		return
	var ring := Node3D.new()
	ring.name = "Dizzy"
	ring.position = Vector3(0, 0.72, 0)
	if human:
		# above the head, upright whatever the head bone's axes are
		var holder := head_pivot.get_node_or_null("HeadGear") as Node3D
		if holder:
			holder.add_child(ring)
		else:
			head_pivot.add_child(ring)
		ring.position = Vector3(0, 0.32 * human.head_scale, 0)
	else:
		head_pivot.add_child(ring)
	for i in 3:
		var st := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		sm.radial_segments = 4
		sm.rings = 2
		st.mesh = sm
		st.material_override = Toon.mat(Color("#ffd23f"), 0.0, 1.5)
		var a := float(i) / 3.0 * TAU
		st.position = Vector3(cos(a) * 0.3, 0, sin(a) * 0.3)
		ring.add_child(st)
	var tw := ring.create_tween()
	tw.tween_property(ring, "rotation:y", TAU * 3.0, seconds)
	tw.parallel().tween_property(ring, "scale", Vector3.ONE * 0.2, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tw.tween_callback(ring.queue_free)


## A blob of snow stuck on the face for a few seconds.
func snow_splat() -> void:
	if head_pivot == null:
		return
	var sp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.2
	sp.mesh = sm
	sp.material_override = Toon.mat(Color(0.97, 0.98, 1.0), 0.0)
	sp.position = _v("eye_l_in_head") * Vector3(randf_range(-1.0, 1.0), 1.0, 1.0) + Vector3(0, -0.02, 0.06)
	sp.scale = Vector3(1.0, 0.8, 0.45)
	var gear := head_pivot.get_node_or_null("HeadGear") as Node3D
	if human and gear:
		gear.add_child(sp)
		sp.position = Vector3(randf_range(-0.04, 0.04), 0.1, 0.12) * human.head_scale
		sp.scale = Vector3(0.6, 0.5, 0.3) * human.head_scale
	else:
		head_pivot.add_child(sp)
	set_expression("open", 0.8)
	var tw := sp.create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(sp, "position:y", sp.position.y - 0.25, 0.8).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(sp, "scale", Vector3(0.2, 0.2, 0.2), 0.8)
	tw.tween_callback(sp.queue_free)


func stop_ragdoll() -> void:
	if not ragdolling:
		return
	if human:
		human.stop_ragdoll()
		ragdolling = false
		dizzy()
		return
	_sync_ragdoll()
	_blend_from.clear()
	_clear_ragdoll()
	ragdolling = false
	# record the local transforms that the ragdoll left behind, then tween them back
	var nodes: Array = [pelvis, neck] + shoulders + elbows + hips + knees
	for n in nodes:
		_blend_from.append({"n": n, "t": (n as Node3D).transform})
	_blend_t = 0.0
	set_process(true)   # the blend back runs in _process
	set_expression("smile")
	dizzy()


func _clear_ragdoll() -> void:
	for j in _rd_joints:
		if is_instance_valid(j):
			j.queue_free()
	for e in _rd_bodies:
		if is_instance_valid(e.b):
			e.b.queue_free()
	_rd_joints.clear()
	_rd_bodies.clear()


func _process(delta: float) -> void:
	if human:
		set_process(false)   # the skinned body animates itself: nothing to do here every frame
		return
	if _blend_t < 1.0 and not ragdolling:
		_blend_t = minf(1.0, _blend_t + delta / 0.45)
		var w := smoothstep(0.0, 1.0, _blend_t)
		for e in _blend_from:
			if not is_instance_valid(e.n):
				continue  # the rig was rebuilt while blending
			var n: Node3D = e.n
			var rest := Transform3D(Basis.from_euler(n.rotation), n.position)
			if n == pelvis:
				rest = Transform3D(Basis.from_euler(Vector3.ZERO), _v("pelvis"))
			elif n == neck:
				rest = Transform3D(Basis(), _v("neck") - _v("pelvis"))
			elif n in shoulders:
				var side := shoulders.find(n)
				rest = Transform3D(Basis.from_euler(Vector3(0, 0, 0.12 if side == 0 else -0.12)), _v("shoulder_l" if side == 0 else "shoulder_r") - _v("pelvis"))
			elif n in elbows:
				rest = Transform3D(Basis(), _v("elbow_offset"))
			elif n in hips:
				var side2 := hips.find(n)
				rest = Transform3D(Basis(), _v("hip_l" if side2 == 0 else "hip_r") - _v("pelvis"))
			elif n in knees:
				rest = Transform3D(Basis(), _v("knee_offset"))
			n.transform = (e.t as Transform3D).interpolate_with(rest, w)


func _exit_tree() -> void:
	_clear_ragdoll()
