class_name HumanBody
extends Node3D
## Animated cartoon characters for players, townsfolk and NPCs: Quaternius "Ultimate Modular Men"
## (11 people) and "Ultimate Animated Animals" (12 animals), CC0, in assets/models/toon/.
## The model plays its own animations (idle, walk, run, wave, punches, gallop, eating...); on top
## of that a small two-bone IK poses the arms (hugging a crate, a tree on the shoulder, eating,
## cheering, holding a rod, the steering wheel) and folds the legs when sitting. People ragdoll
## (one rigid body per limb); animals play their tumble animation instead.
## Animals hold things in their mouth and carry crates on their back.

const DIR := "res://assets/models/toon/"
## id: [file, kind, display name, standing height in metres]
const MODELS := {
	"farmer": ["people/farmer.glb", "person", "Farmer", 1.75],
	"worker": ["people/worker.glb", "person", "Builder", 1.75],
	"king": ["people/king.glb", "person", "The King", 1.8],
	"suit": ["people/suit.glb", "person", "Business Bob", 1.75],
	"punk": ["people/punk.glb", "person", "Punk", 1.8],
	"swat": ["people/swat.glb", "person", "SWAT", 1.8],
	"astronaut": ["people/astronaut.glb", "person", "Astronaut", 1.8],
	"adventurer": ["people/adventurer.glb", "person", "Adventurer", 1.75],
	"beach": ["people/beach.glb", "person", "Beach Bum", 1.75],
	"casual": ["people/casual.glb", "person", "Casual Carl", 1.75],
	"hoodie": ["people/hoodie.glb", "person", "Hoodie", 1.75],
	"shiba": ["animals/shiba.glb", "animal", "Shiba", 0.8],
	"husky": ["animals/husky.glb", "animal", "Husky", 0.95],
	"fox": ["ranch/fox_pack.glb", "animal", "Fox", 0.75],   # --- art2 seat --- the pack fox + Stalk, Carcass (pack_clips.py)
	"wolf": ["ranch/wolf_pack.glb", "animal", "Wolf", 1.0],   # --- art2 seat --- the pack wolf + Stalk, Carcass (pack_clips.py)
	"deer": ["animals/deer.glb", "animal", "Deer", 1.45],
	"stag": ["animals/stag.glb", "animal", "Stag", 1.9],
	"horse": ["animals/horse.glb", "animal", "Horse", 1.85],
	"whitehorse": ["animals/whitehorse.glb", "animal", "White Horse", 1.85],
	"donkey": ["animals/donkey.glb", "animal", "Donkey", 1.4],
	"alpaca": ["animals/alpaca.glb", "animal", "Alpaca", 1.8],
	"cow": ["animals/cow.glb", "animal", "Cow", 1.55],
	"bull": ["animals/bull.glb", "animal", "Bull", 1.65],
	# --- art seat --- project-made animals in the pack's rig family (art_src/scripts/animals/*.py); height = model top
	"goat": ["ranch/goat.glb", "animal", "Goat", 1.23],
	"goat_young": ["ranch/goat_young.glb", "animal", "Kid", 0.624],
	"goat_billy": ["ranch/goat_billy.glb", "animal", "Billy goat", 1.336],
	"hen": ["ranch/hen.glb", "animal", "Hen", 0.418],
	"hen_young": ["ranch/chick.glb", "animal", "Chick", 0.15],   # the model is 0.121: shown a little bigger so it reads in the pen
	"rooster": ["ranch/rooster.glb", "animal", "Rooster", 0.533],
	"pig": ["ranch/pig.glb", "animal", "Pig", 0.874],
	"pig_young": ["ranch/pig_young.glb", "animal", "Piglet", 0.364],
	"sheep": ["ranch/sheep.glb", "animal", "Sheep", 1.085],
	"sheep_young": ["ranch/sheep_young.glb", "animal", "Lamb", 0.642],
	"duck": ["ranch/duck.glb", "animal", "Duck", 0.407],
	"duck_young": ["ranch/duck_young.glb", "animal", "Duckling", 0.15],
	"turkey": ["ranch/turkey.glb", "animal", "Turkey", 0.906],
	"turkey_young": ["ranch/turkey_young.glb", "animal", "Poult", 0.19],
	"cow_young": ["ranch/cow_young.glb", "animal", "Calf", 0.962],
	"horse_young": ["ranch/horse_young.glb", "animal", "Foal", 1.30],   # the model is 1.52: shown a little smaller (a weanling)
	# --- art2 seat --- game and predators (art_src/scripts/animals/deer.py, canids.py, pack_clips.py)
	"doe": ["ranch/doe.glb", "animal", "Doe", 1.46],
	"buck": ["ranch/buck.glb", "animal", "Buck", 1.91],
	"wild_dog": ["ranch/wild_dog.glb", "animal", "Wild Dog", 0.86],
	"bear": ["ranch/bear.glb", "animal", "Bear", 1.14],
	"boar": ["ranch/boar.glb", "animal", "Boar", 0.92],
	"hare": ["ranch/hare.glb", "animal", "Hare", 0.39],
}
## Per-file size corrections (this export's skin is bound at a smaller scale than its skeleton).
const SIZE_FIX := {"adventurer": 1.45}
const OWN_HEADGEAR := ["farmer", "worker", "king", "swat", "astronaut"]
## Helmets with a visor: no glasses.
const NO_GLASSES := ["swat", "astronaut"]
const MAX_RUN_RATE := 2.4          # fastest the run / gallop clip may play to keep up with the ground
const AIR_JUMP_FROM := 0.45        # where in an animal's jump clip the leap itself begins (0..1)
const DANCE_BEAT := 0.46            # seconds per beat of the dance
const DANCE_BEATS := 16
const CHEER_HOPS := [0.12, 0.48, 0.62, 0.98]   # take-off, landing, take-off, landing (seconds)
const ANIMAL_HELLO := 1.2           # seconds an animal's hello (two happy nods) takes
const GLASSES_RING_DEPTH := 0.02   # glasses part: front-most point back to the plane of the rings
const PEOPLE: Array[String] = ["farmer", "worker", "king", "suit", "punk", "swat", "astronaut", "adventurer", "beach", "casual", "hoodie"]
const ANIMALS: Array[String] = ["shiba", "husky", "fox", "wolf", "deer", "stag", "horse", "whitehorse", "donkey", "alpaca", "cow", "bull"]
## Logical bone -> bone name in the Quaternius character rig.
const PERSON_BONES := {"pelvis": "Hips", "spine_03": "Chest", "neck_01": "Neck", "Head": "Head",
	"upperarm_l": "UpperArm.L", "lowerarm_l": "LowerArm.L", "hand_l": "Wrist.L", "middle_01_l": "Middle1.L",
	"upperarm_r": "UpperArm.R", "lowerarm_r": "LowerArm.R", "hand_r": "Wrist.R", "middle_01_r": "Middle1.R",
	"thigh_l": "UpperLeg.L", "calf_l": "LowerLeg.L", "foot_l": "Foot.L",
	"thigh_r": "UpperLeg.R", "calf_r": "LowerLeg.R", "foot_r": "Foot.R"}
const ANIMAL_BONES := {"pelvis": "Body", "spine_03": "Torso", "Head": "Head"}
const LOOPS := ["Idle", "Idle_Neutral", "Walk", "Run", "Gallop", "Idle_2", "Idle_Headlow", "Idle_2_HeadLow", "Eating", "Idle_Sword", "Idle_Gun",
	"Stalk", "Flee", "Rest", "Alert"]   # --- art2 seat --- the wild animals' own loops
const LAYER_RAGDOLL := 16
const LAYER_WORLD := 1
const LAYER_VEHICLE := 4
const TARGET_REF := 1.75   # ragdoll radii are for a 1.75 m person

static var _state := -1

var appearance: Dictionary = {}
var model_id := "farmer"
var is_animal := false
var skel: Skeleton3D
var anim: AnimationPlayer
var meshes: Dictionary = {}
var attach: Dictionary = {}               # logical bone -> BoneAttachment3D
var bones: Dictionary = {}                # logical bone -> index
var head_scale := 1.0
var height := 1.75                        # model top in skeleton space
var length := 0.5                         # nose to tail (metres)
var _names: Dictionary = {}               # short animation name -> full name in the player
var _cur := ""
var _emote_anim := ""
var _emote_t := 0.0
var _emote_seq: Array = []
var _overlay := ""
var _overlay_t := 0.0
var _overlay_age := 0.0
var _pose := ""
# --- land seat ---: 1 = the chop is a felling swing (from over the right shoulder into a trunk at waist
# height, the body turning with it); 0 = the overhead chop of the hoe / shovel. Set by play_emote("fell").
var _fell := 0.0
var _arm_w := [0.0, 0.0]
var _leg_w := 0.0
var carry_grip := 0.36
var _phase := 0.0
var _air_t := 0.0                         # seconds off the ground (jumping / falling)
var _sq := 0.0                            # squash (-) and stretch (+) of the whole body
var _sq_v := 0.0
var _dance_w := 0.0                       # 0..1: how much the dance is moving the body
var _move_step := -1                      # beat (dance) / hop stage (cheer) already acted on
var _hop := 0.0                           # metres off the ground (cheer hops, dancing animals)
var _upper := ""                          # action clip playing on the upper body only (full name)
var _upper_t := 0.0                       # seconds into it
var _upper_len := 0.0                     # seconds it runs
var _upper_w := 0.0                       # 0..1 blend
var _upper_bones: Array[int] = []         # spine, arms, head: everything above the hips
var _upper_tracks: Dictionary = {}        # clip -> its tracks per bone
var _v_prev := Vector3.ZERO               # last frame's ground velocity: shows where the speed is heading
var _acc := Vector3.ZERO
var _lead := 0.0                          # the speed the body is settling at
var _brake := 0.0                         # speeding up (+) or slowing down (-), m/s2
var _stop_n := 0                          # frames in a row the body was easing to a stop
var _gait := "Idle"                       # Idle / Walk / Run: the travel clip in use
var _gait_t := 0.0                        # seconds in it
var _move_t := 0.0                        # seconds on the move
var _slow_t := 0.0                        # seconds (nearly) standing
var footfall_cb: Callable
var _rest_head: Transform3D
var _forward := Vector3(0, 0, 1)
var poser: SkeletonModifier3D
var _rel := Transform3D()                 # skeleton space -> this node's space (model scale + axis fix)
var _up_s := Vector3.UP                   # body up / forward / left as skeleton-space directions
var _fwd_s := Vector3.BACK
var _left_s := Vector3.RIGHT
var _m_to_s := 1.0                        # metres (body space) -> skeleton units
var _lod := 0
var _lod_t := 0.0
var _lod_acc := 0.0
# seats: the model root drops so the hips rest on the seat (the owner puts this node's origin on
# the seat surface); big animals squeeze down to fit. seat_type = the vehicle type ("" on foot).
const HIP_ABOVE_SEAT := 0.09
var model_root: Node3D
var _root_xf := Transform3D()
var _hip_h := 0.9                         # hip joint height above the feet, metres (standing)
var _eye := Vector3(0, 1.6, 0.1)          # eye point at rest, this node's space
var seat_type := ""
var steer := 0.0                          # -1..1 steering wheel turn while driving
# --- carint seat --- a modelled cabin: its real steering wheel takes the hands (no wheel of our own then),
# and the room under the seat decides how far the legs reach forward (-1 = the usual chair fold)
var car_wheel: CarInterior = null
var seat_legroom := -1.0
var stance := ""                        # kept free for other features to ask for a standing pose
# --- guns seat --- a held gun (scripts/ext/combat/gun_pose.gd) poses the arms while walking or standing:
# it says where the hands go and how they turn; null = nothing held that needs it
var hold_pose: Object = null
## Life seat: >= 0 holds the seated leg fold at this weight (0 = straight legs .. 1 = folded on a seat),
## so getting into bed can fold and unfold the legs slowly. -1 = the normal seat logic.
var leg_hold := -1.0
var _pick_b := 0.0                        # 0..1: how far down a pick-up from the ground has bent the body
var _pick_still := 0.0                    # 0..1: standing still (full squat) or on the move (a small dip)
var _pick_len := 0.8                      # seconds a pick-up takes (a snowball scoop is quicker)
var _pick_carry := false                  # the hands come back up holding a crate
var _grip_want := [0.0, 0.0]              # how far each hand should close: 0 open .. 1 a fist round a handle
var _grip_w := [0.0, 0.0]
var _fingers: Array = [[], []]            # per hand: [bone, curl axis in the bone's own space, angle of a full fist]
var _fingers_ready := false
var _held_rot := Basis()                  # how the thing in the right hand sits in the hand bone (poses aim it)
var _held_off := Vector3.ZERO             # where its grip point is from the wrist, in the hand bone's own directions
var _wheel: MeshInstance3D
var _wheel_c := Vector3.ZERO              # steering wheel centre, skeleton space (from the rest pose)
var _wheel_r := 0.0
var _wheel_axis := Vector3.UP
var first_person := false
# ragdoll
var ragdolling := false
var _rd: Array = []
var _rd_joints: Array = []
var _blend_from: Dictionary = {}
var _blend_t := 1.0


static func available() -> bool:
	if _state == -1:
		_state = 1 if ResourceLoader.exists(DIR + "people/farmer.glb") else 0
		if OS.get_cmdline_user_args().has("--no-humans"):
			_state = 0
	return _state == 1


static func model_name(id: String) -> String:
	return String(MODELS.get(id, ["", "", id])[2])


# ======================================================================== build
func build(app: Dictionary) -> void:
	appearance = app
	for c in get_children():
		c.queue_free()
	meshes.clear()
	attach.clear()
	bones.clear()
	_names.clear()
	model_id = String(app.get("char", "farmer"))
	if not MODELS.has(model_id):
		model_id = "farmer"
	var def: Array = MODELS[model_id]
	is_animal = def[1] == "animal"
	var path: String = DIR + String(def[0])
	if not ResourceLoader.exists(path):
		return
	var root: Node3D = (load(path) as PackedScene).instantiate()
	root.name = "Model"
	add_child(root)
	skel = _find(root, "Skeleton3D") as Skeleton3D
	anim = _find(root, "AnimationPlayer") as AnimationPlayer
	if skel == null:
		return
	# the model files bring an empty bone attachment for every finger tip, toe tip and pole target (about
	# 17 per body, 600 in a busy square): each was moved with its bone every picture for nothing
	for c in skel.get_children():
		if c is BoneAttachment3D and c.find_children("*", "GeometryInstance3D", true, false).is_empty():
			skel.remove_child(c)
			c.free()
	var map: Dictionary = ANIMAL_BONES if is_animal else PERSON_BONES
	for logical in map:
		var i := skel.find_bone(String(map[logical]))
		if i >= 0:
			bones[logical] = i
	# size: scale the model so it stands at its real-ish height. People are measured by their
	# head bone (props like backpacks or helmets would fool a bounding box), animals by their box.
	var box := _model_box(root)
	var target: float = float(def[3])
	var k := target / maxf(box.size.y, 0.01)
	if not is_animal and bones.has("Head"):
		var t := Transform3D()
		var cur: Node = skel
		while cur != null and cur != root:
			if cur is Node3D:
				t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var head_y := (t * skel.get_bone_global_rest(bones["Head"]).origin).y - box.position.y
		if head_y > 0.0001:
			k = target * 0.8 / head_y
	k *= float(SIZE_FIX.get(model_id, 1.0))
	root.scale = Vector3.ONE * k
	for mi in _meshes(root):
		meshes[String(mi.name)] = mi
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if OutfitsExt.ON:
		OutfitsExt.swap_parts(self, skel, meshes)
	_apply_looks()
	if anim:
		for n in anim.get_animation_list():
			var short := String(n).get_slice("|", String(n).get_slice_count("|") - 1)
			# prefer the full "Armature|Clip" copy when a clip exists twice
			if not _names.has(short) or String(n).contains("|"):
				_names[short] = n
			var a := anim.get_animation(n)
			if short in LOOPS:
				a.loop_mode = Animation.LOOP_LINEAR
		anim.playback_default_blend_time = 0.2
		_play("Idle")
		# the animation player sets itself up (finds every track's bone) the first time it runs: do that
		# now, while the world is being built, not when a frozen shop clerk first comes into view
		if anim.is_inside_tree():
			anim.advance(0.0)
	poser = Poser.new()
	poser.host = self
	poser.name = "Poser"
	skel.add_child(poser)
	poser.active = false
	for b in ["Head", "hand_l", "hand_r", "upperarm_l", "upperarm_r", "spine_03", "pelvis"]:
		if bones.has(b):
			var ba := BoneAttachment3D.new()
			ba.name = "At_" + b
			ba.bone_name = skel.get_bone_name(bones[b])
			skel.add_child(ba)
			attach[b] = ba
	if bones.has("Head"):
		_rest_head = skel.get_bone_global_rest(bones["Head"])
	# how skeleton space sits inside this node (the files differ: Y-up, Z-up, centimetres...)
	_rel = Transform3D()
	var cur: Node = skel
	while cur != null and cur != self:
		if cur is Node3D:
			_rel = (cur as Node3D).transform * _rel
		cur = cur.get_parent()
	var ib := _rel.basis.inverse()
	_up_s = (ib * Vector3.UP).normalized()
	_fwd_s = (ib * Vector3(0, 0, 1)).normalized()
	_left_s = (ib * Vector3(1, 0, 0)).normalized()
	_m_to_s = (ib * Vector3(0, 1, 0)).length()
	_forward = _fwd_s
	# model top above the head bone, in metres (for hats)
	var nbox := _model_box(root, self)
	height = nbox.end.y
	length = nbox.size.z
	model_root = root
	_root_xf = root.transform
	_seat_setup(nbox)
	_add_accessories()
	if OutfitsExt.ON:
		OutfitsExt.add_extras(self, skel, meshes)


static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


## Bounds of all meshes relative to `rel` (default: the model's own unscaled space).
func _model_box(root: Node3D, rel: Node = null) -> AABB:
	var top: Node = rel if rel else root
	var out := AABB()
	var first := true
	for mi in _meshes(root):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Transform3D()
		var cur: Node = m
		while cur != null and cur != top:
			if cur is Node3D:
				t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var a := t * m.mesh.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out if not first else AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 1.75, 0.6))


## A transform in a bone's space whose axes are this node's axes (+Y up, +Z forward) in metres.
func _upright_in_bone(rest: Transform3D, offset_m: Vector3) -> Transform3D:
	var b := rest.basis.orthonormalized().inverse() * _rel.basis.orthonormalized().inverse()
	var k := _m_to_s / maxf(rest.basis.get_scale().x, 0.000001)
	return Transform3D(b * Basis.from_scale(Vector3.ONE * k), b * offset_m * k)


func _head_y_m() -> float:
	return (_rel * _rest_head.origin).y


func _col(key: String, fallback: String) -> Color:
	var v: String = String(appearance.get(key, fallback))
	return Color(v) if Color.html_is_valid(v) else Color(fallback)


## Everything through the shared toon shader (same look as the world); people's skin can be tinted.
func _apply_looks() -> void:
	var skin_override := appearance.has("skin") and not is_animal
	var coat: Dictionary = appearance.get("coat", {}) if is_animal else {}   # --- art seat --- colour set by material name
	for n in meshes:
		var mi: MeshInstance3D = meshes[n]
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var c := Color(0.8, 0.8, 0.8)
			var mname := ""
			if m:
				mname = String(m.resource_name)
			if m is BaseMaterial3D:
				c = (m as BaseMaterial3D).albedo_color
			if skin_override and mname.to_lower() == "skin":
				c = _col("skin", "#f6c9a2")
			if coat.has(mname) and Color.html_is_valid(String(coat[mname])):   # --- art seat ---
				c = Color.html(String(coat[mname]))
			var cloth: Material = OutfitsExt.cloth_material(self, mi, s, mname, c) if OutfitsExt.ON else null
			mi.set_surface_override_material(s, cloth if cloth else Toon.char_mat(c))


## Rest-pose fit boxes per model (this node's space at build, metres): skull and eyes.
static var _fit_cache: Dictionary = {}


## Bounds (this node's space) of the rest-pose vertices of `mi`: only surfaces whose material
## name contains one of `mats` (empty = all) and, if bone >= 0, vertices bound mostly to it.
func _rest_box(mi: MeshInstance3D, mats: Array, bone: int) -> AABB:
	var out := AABB()
	var first := true
	if mi == null or mi.mesh == null or skel == null:
		return out
	var skin := mi.skin
	for si in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(si)
		var mname := String(mat.resource_name).to_lower() if mat else ""
		if mname.contains("horn"):
			continue
		if not mats.is_empty():
			var ok := false
			for want in mats:
				if mname.contains(String(want)) and not mname.contains("brow"):
					ok = true
			if not ok:
				continue
		var arr := mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bns: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var per := 8 if verts.size() > 0 and bns.size() >= verts.size() * 8 else 4
		for vi in verts.size():
			var bi := -1
			var bw := -1.0
			if bns.size() >= (vi + 1) * per and wts.size() >= (vi + 1) * per:
				for j in per:
					if wts[vi * per + j] > bw:
						bw = wts[vi * per + j]
						bi = bns[vi * per + j]
			var sb := bi
			var bind := Transform3D()
			if skin and bi >= 0 and bi < skin.get_bind_count():
				bind = skin.get_bind_pose(bi)
				sb = skin.get_bind_bone(bi)
				if sb < 0:
					sb = skel.find_bone(skin.get_bind_name(bi))
			if bone >= 0 and sb != bone:
				continue
			var ps := verts[vi]
			if skin and sb >= 0:
				ps = skel.get_bone_global_rest(sb) * (bind * ps)
			var pn := _rel * ps
			if first:
				out = AABB(pn, Vector3.ZERO)
				first = false
			else:
				out = out.expand(pn)
	return out


## Skull ("skull") and eyes ("eyes") boxes, plus the whole head incl. hair ("head").
func _head_fit() -> Dictionary:
	if _fit_cache.has(model_id):
		return _fit_cache[model_id]
	var hb: int = bones.get("Head", -1)
	var head_mi: MeshInstance3D = null
	for n in meshes:
		if String(n).ends_with("_Head"):
			head_mi = meshes[n]
	if head_mi == null:
		for n in meshes:
			if (meshes[n] as MeshInstance3D).skin != null or head_mi == null:
				if not String(n).contains("Horns"):
					head_mi = meshes[n]
	var fit := {}
	if is_animal:
		fit.head = _rest_box(head_mi, [], hb)
		fit.skull = fit.head
		fit.eyes = _rest_box(head_mi, ["eye"], -1)
	else:
		fit.head = _rest_box(head_mi, [], hb)
		fit.skull = _rest_box(head_mi, ["skin"], hb)
		fit.eyes = _rest_box(head_mi, ["eye"], -1)
	if (fit.skull as AABB).size.x < 0.01:
		fit.skull = fit.head
	_fit_cache[model_id] = fit
	return fit


func _hat_colors(m: MeshInstance3D, hat: String) -> void:
	var hc := _col("hat_color", "#c0392b")
	for si in m.mesh.get_surface_count():
		var src := m.mesh.surface_get_material(si)
		var mname := String(src.resource_name).to_lower() if src else ""
		var c: Color = (src as BaseMaterial3D).albedo_color if src is BaseMaterial3D else hc
		if mname == "hat" or mname == "":
			c = hc if hat != "antlers" else Color("#8b5a2b")
		elif mname in ["white", "accent"]:
			c = Color("#f6f1e4")
		elif mname == "dark":
			c = Color("#2a2730")
		m.set_surface_override_material(si, Toon.char_mat(c))


## Hats and glasses fitted to the real head of each model (people and animals): the parts were
## made for the old round head (centre y 0.285, radii 0.305 x 0.282 x 0.272, eyes at y 0.267).
func _add_accessories() -> void:
	var head: BoneAttachment3D = attach.get("Head")
	if head == null:
		return
	var holder := Node3D.new()
	holder.name = "HeadGear"
	head.add_child(holder)
	holder.transform = _upright_in_bone(_rest_head, Vector3.ZERO)
	var hat := String(appearance.get("hat", "none"))
	if model_id in OWN_HEADGEAR:
		hat = "none"   # already wears a hat / helmet / crown
	# animals never wear glasses (the creator hides that row for them)
	var glasses := bool(appearance.get("glasses", false)) and not model_id in NO_GLASSES and not is_animal
	if (hat == "none" or hat == "") and not glasses:
		return
	var h := _rel * _rest_head.origin   # holder origin, this node's space
	var fit := _head_fit()
	var skull: AABB = fit.skull
	var whole: AABB = fit.head
	if OutfitsExt.ON and hat in OutfitsExt.HATS_X:
		if not is_animal:
			OutfitsExt.add_hat(self, holder, hat, skull, whole, h)
		hat = "none"
	if hat != "none" and hat != "":
		var mesh := CharacterRig.part_mesh("hat_" + hat)
		if mesh:
			var m := MeshInstance3D.new()
			m.mesh = mesh
			holder.add_child(m)
			_hat_colors(m, hat)
			var k: float
			var top: float
			var cz: float
			if is_animal:
				k = skull.size.x * 0.5 / 0.305 * 0.95
				top = skull.end.y
				cz = skull.position.z + minf(skull.size.x * 0.6, skull.size.z * 0.5)
			else:
				# sit on the scalp, wide enough to cover the hair
				k = maxf(skull.size.x, whole.size.x * 0.92) * 0.5 / 0.305 * 1.04
				top = lerpf(skull.end.y, whole.end.y, 0.3)
				cz = skull.get_center().z - skull.size.z * 0.04
			if hat == "antlers":
				k *= 0.9
			m.scale = Vector3.ONE * k
			m.position = Vector3(skull.get_center().x, top - 0.567 * k + 0.02 * k, cz) - h
	if glasses:
		var gm := CharacterRig.part_mesh("glasses")
		if gm:
			var eyes: AABB = fit.eyes
			if eyes.size.x < 0.005:
				# no eye material: guess from the skull
				eyes = AABB(Vector3(skull.get_center().x - skull.size.x * 0.4, skull.position.y + skull.size.y * 0.55, skull.end.z - 0.06), Vector3(skull.size.x * 0.8, 0.04, 0.05))
			var g := MeshInstance3D.new()
			g.mesh = gm
			g.material_override = Toon.char_mat(Color("#2b2b2b"))
			holder.add_child(g)
			var gb := gm.get_aabb()
			# The part is two rings (0.39 wide together) plus temple arms that run back to the ears.
			# Size it so the rings frame the eyes and the arms end at the sides of the head, then
			# put the RINGS (the front of the part) just ahead of the eyes: the arms go back along
			# the temples instead of the whole part hanging in front of the face.
			var gk := minf(eyes.size.x * 1.3 / 0.393, skull.size.x * 1.02 / maxf(gb.size.x, 0.01))
			g.scale = Vector3.ONE * gk
			var ec := eyes.get_center()
			var ring_z := gb.end.z - GLASSES_RING_DEPTH
			g.position = Vector3(ec.x, ec.y, eyes.end.z + 0.004 + 0.0105 * gk) - Vector3(gb.get_center().x, gb.get_center().y, ring_z) * gk - h


## Hand socket (held tools/food) in the hand bone's space: +Y up the forearm, +Z the thumb.
## Animals hold things in their mouth.
func grip_frame(side: String) -> Transform3D:
	if is_animal:
		return _upright_in_bone(_rest_head, Vector3(0, -0.02, 0.22) * height)
	var hb: int = bones.get("hand_" + side, -1)
	var mid: int = bones.get("middle_01_" + side, -1)
	if hb < 0 or skel == null:
		return Transform3D()
	var rest := skel.get_bone_global_rest(hb)
	var inv := rest.basis.orthonormalized().inverse()
	var along := Vector3(0, 1, 0)
	if mid >= 0:
		along = (inv * (skel.get_bone_global_rest(mid).origin - rest.origin)).normalized()
	var y := -along
	var thumb := inv * _fwd_s
	var z := (thumb - y * thumb.dot(y)).normalized()
	var x := y.cross(z).normalized()
	var hand_len := rest.origin.distance_to(skel.get_bone_global_rest(mid).origin) if mid >= 0 else 0.06
	# metric frame: held items keep their real size whatever the skeleton's units
	var k := _m_to_s / maxf(rest.basis.get_scale().x, 0.000001)
	return Transform3D(Basis(x, y, z) * Basis.from_scale(Vector3.ONE * k), along * hand_len * 0.8)


## Where crates ride on an animal (top of the back), in the torso bone's space.
func back_frame() -> Transform3D:
	var tb: int = bones.get("spine_03", -1)
	if tb < 0 or skel == null:
		return Transform3D()
	return _upright_in_bone(skel.get_bone_global_rest(tb), Vector3(0, height * 0.2, 0))


## Rest-pose measurements for sitting: hip height, eye point, steering wheel placement.
func _seat_setup(box: AABB) -> void:
	if skel == null:
		return
	var hb: int = bones.get("thigh_l", bones.get("pelvis", -1))
	if hb >= 0:
		_hip_h = (_rel * skel.get_bone_global_rest(hb).origin).y
	if bones.has("Head"):
		var h := _rel * _rest_head.origin
		if is_animal:
			# just in front of the snout, so the camera never looks at the inside of the head
			_eye = Vector3(0, h.y + height * 0.04, maxf(box.end.z, h.z) + 0.04)
		else:
			var top := height - h.y
			_eye = h + Vector3(0, top * 0.38, top * 0.42)
	if is_animal or not (bones.has("spine_03") and bones.has("upperarm_l")):
		return
	var chest := skel.get_bone_global_rest(bones["spine_03"]).origin
	chest -= _left_s * chest.dot(_left_s)
	var ua := skel.get_bone_global_rest(bones["upperarm_l"]).origin
	var arm := ua.distance_to(skel.get_bone_global_rest(bones["lowerarm_l"]).origin) \
		+ skel.get_bone_global_rest(bones["lowerarm_l"]).origin.distance_to(skel.get_bone_global_rest(bones["hand_l"]).origin)
	_wheel_c = chest + _fwd_s * arm * 0.7 - _up_s * arm * 0.3
	_wheel_r = arm * 0.3
	_wheel_axis = (-_fwd_s + _up_s * 0.55).normalized()


## Where the eyes are (this node's space), following the seat drop / squeeze.
func eye_local() -> Vector3:
	if model_root == null:
		return _eye
	return model_root.transform * (_root_xf.affine_inverse() * _eye)


## First person: the own head (and hat/glasses) only casts its shadow, so the camera sees out.
func set_first_person(on: bool) -> void:
	first_person = on
	for n in meshes:
		if String(n).ends_with("_Head"):
			(meshes[n] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var gear := attach.get("Head") as Node3D
	if gear:
		var holder := gear.get_node_or_null("HeadGear") as Node3D
		if holder:
			holder.visible = not on


func _seat_kind() -> String:
	match seat_type:
		"sled":
			return "rope"
		"frosty":
			return "bars"
		"gizmo":
			return "kart"
		"bed":
			return "edge"
	return "wheel"


## Seated: drop the hips onto the seat (people) or squeeze down to fit (animals).
func _tick_seat(delta: float, state: String) -> void:
	var seated := state in ["drive", "sit"]
	_leg_w = move_toward(_leg_w, 1.0 if seated else 0.0, delta * 4.0)
	if leg_hold >= 0.0:
		_leg_w = clampf(leg_hold, 0.0, 1.0)
	if model_root == null:
		return
	var w := smoothstep(0.0, 1.0, _leg_w)
	var xf := _root_xf
	if is_animal:
		var k := lerpf(1.0, minf(1.0, 1.05 / maxf(height, 0.01)), w)
		xf = Transform3D(xf.basis * Basis.from_scale(Vector3.ONE * k), xf.origin * k)
	else:
		xf.origin.y -= (_hip_h - HIP_ABOVE_SEAT) * w
		xf.origin.y -= pick_drop()                # squatting down to pick something up
	# dancing: the whole body twists and leans from side to side on the beat; hops lift it
	if _dance_w > 0.001:
		var sway := sin(_overlay_age / DANCE_BEAT * PI) * _dance_w
		if is_animal:
			xf = Transform3D(Basis(Vector3.UP, sway * 0.42), Vector3.ZERO) * xf
		else:
			xf = Transform3D(Basis(Vector3.UP, sway * 0.3) * Basis(Vector3.BACK, sway * 0.07), Vector3(sway * 0.05, 0.0, 0.0)) * xf
	xf.origin.y += _hop
	# squash and stretch: a stretch on take-off, a springy dip on landing
	# (small fixed steps, so the bounce is the same at any frame rate)
	var sub := clampi(ceili(delta / 0.008), 1, 12)
	var sdt := minf(delta, 0.1) / float(sub)
	for _i in sub:
		_sq_v += (-_sq * 210.0 - _sq_v * 16.0) * sdt
		_sq += _sq_v * sdt
	if absf(_sq) > 0.0005 or absf(_sq_v) > 0.005:
		var sy := 1.0 + clampf(_sq, -0.28, 0.22)
		var sx := 1.0 / sqrt(sy)
		xf = Transform3D(xf.basis * Basis.from_scale(Vector3(sx, sy, sx)), xf.origin)
	else:
		_sq = 0.0
		_sq_v = 0.0
	if model_root.transform != xf:   # setting it re-places every mesh of the body, even when nothing moved
		model_root.transform = xf
	# a steering wheel between the hands while driving a car / tractor / kart
	var want_wheel := state == "drive" and not is_animal and _wheel_r > 0.0 and _seat_kind() in ["wheel", "kart"] and _leg_w > 0.6
	if car_wheel != null and is_instance_valid(car_wheel) and car_wheel.wheel != null:
		want_wheel = false   # --- carint seat --- the car has its own
	if want_wheel and _wheel == null:
		_wheel = MeshInstance3D.new()
		_wheel.name = "SteeringWheel"
		var tm := TorusMesh.new()
		tm.inner_radius = 0.82
		tm.outer_radius = 1.0
		tm.rings = 20
		tm.ring_segments = 8
		_wheel.mesh = tm
		_wheel.material_override = Toon.char_mat(Color("#2b2b30"))
		skel.add_child(_wheel)
	if _wheel:
		_wheel.visible = want_wheel
		if want_wheel:
			var b := Basis(_arc(Vector3.UP, _wheel_axis)) * Basis(Vector3.UP, steer * 1.2)
			_wheel.transform = Transform3D(b * Basis.from_scale(Vector3(1.0, 0.35, 1.0) * _wheel_r), _wheel_c)


# ======================================================================== animate
## from = where in the clip to start (0..1) when it is not already the one playing.
func _play(short: String, speed: float = 1.0, from: float = -1.0) -> void:
	if anim == null:
		return
	var full: String = _names.get(short, "")
	if full == "":
		full = _names.get("Idle", "")
	if full == "":
		return
	if _cur != full:
		_cur = full
		var fresh := anim.current_animation != full
		# the cross-fade runs on the clip's own clock: scale it so it always takes about 0.2 s
		anim.play(full, 0.2 * clampf(absf(speed), 0.1, 2.0))
		if from >= 0.0 and fresh:
			anim.seek(from * anim.current_animation_length)
	anim.speed_scale = speed


## Off the ground: people hang in a slow-motion running leap, animals play their jump.
func _play_air() -> void:
	if is_animal:
		# only the part of the jump clip where all four feet are off the ground, spread over the
		# time a jump lasts, then held (the run-up and the landing in the clip are not used)
		var ln := 0.8
		if _names.has("Gallop_Jump"):
			ln = anim.get_animation(_names["Gallop_Jump"]).length
		var win := _air_window()
		var to := lerpf(win[0], win[1], 0.72)       # stop before the nose-down reach for the ground
		var done := anim.current_animation == String(_names.get("Gallop_Jump", "")) and anim.current_animation_position > ln * to
		_play("Gallop_Jump", 0.02 if done else ln * (to - float(win[0])) / 0.6, win[0])
		return
	# the moment of a running stride where both feet are off the ground, drifting towards the
	# next footfall so the landing meets the ground with a foot coming down
	stride_speed("Run")
	var plants: Array = _plant_cache.get(model_id + "/Run", [])
	var leap := fposmod((float(plants[0]) if not plants.is_empty() else 0.3) - 0.15, 1.0)
	_play("Run", 0.15 if _air_t < 0.75 else 0.02, leap)


## The stretch (0..1) of an animal's jump clip where no foot touches the ground: [from, to].
static var _air_cache: Dictionary = {}
func _air_window() -> Array:
	if _air_cache.has(model_id):
		return _air_cache[model_id]
	var out: Array = [AIR_JUMP_FROM, 0.9]
	var a: Animation = anim.get_animation(_names["Gallop_Jump"]) if anim and _names.has("Gallop_Jump") else null
	var feet := _foot_bones()
	if a and a.length > 0.05 and not feet.is_empty():
		var tracks := _clip_tracks(a)
		var n := 40
		var up: Array = []
		up.resize(n)
		up.fill(true)
		for foot in feet:
			var h: Array = []
			for i in n:
				h.append(_bone_at(a, tracks, foot, a.length * float(i) / float(n)).origin.dot(_up_s))
			var lo: float = h.min()
			var hi: float = h.max()
			for i in n:
				if hi - lo < 0.0001 or h[i] <= lo + (hi - lo) * 0.3:
					up[i] = false
		var best := 0
		var run := 0
		for i in n:
			run = run + 1 if up[i] else 0
			if run > best:
				best = run
				out = [float(i + 1 - run) / float(n), float(i + 1) / float(n)]
		if best < 3:
			out = [AIR_JUMP_FROM, 0.9]
	_air_cache[model_id] = out
	return out


func _update_lod(delta: float) -> void:
	_lod_t -= delta
	if _lod_t > 0.0 or anim == null:
		return
	_lod_t = 0.4 + randf() * 0.2
	var cam := get_viewport().get_camera_3d()
	var d := 0.0 if cam == null else cam.global_position.distance_to(global_position)
	var lod := 0 if d < 32.0 else (1 if d < 110.0 else 2)
	if lod != _lod:
		_lod = lod
		set_stepped(lod > 0)


## People and animals further away move on in steps (about 12 a second, see step()). Their skeleton is
## then brought up to date only at those steps too (its modifiers on manual): before, every skeleton
## re-posed itself and all its bone attachments every picture even when the animation had not moved.
static var step_skeletons := true


## stepped = the animation (and the skeleton) only move on when step() is called.
func set_stepped(on: bool) -> void:
	if anim:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if on else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if skel:
		var manual := on and step_skeletons and not ragdolling
		skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if manual else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE


## Move a stepped body on by dt seconds: the animation, then the skeleton with the arm / leg poser.
func step(dt: float) -> void:
	if anim:
		anim.advance(dt)
	if skel and skel.modifier_callback_mode_process == Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL:
		skel.advance(dt)


func animate(delta: float, vel_local: Vector3, on_floor: bool, state: String, carry_mode: String) -> void:
	if skel == null or ragdolling:
		return
	_tick_seat(delta, state)
	_update_lod(delta)
	if _lod > 0 and anim:
		_lod_acc += delta
		if _lod == 1 and _lod_acc >= 0.083:
			step(_lod_acc)
			_lod_acc = 0.0
		elif _lod == 2:
			_lod_acc = 0.0   # frozen: nothing to catch up on later
	var spd := Vector2(vel_local.x, vel_local.z).length()
	_track_speed(delta, vel_local)
	if on_floor or state in ["drive", "sit", "sleep"]:
		if _air_t > 0.2:
			_sq_v -= clampf(_air_t * 4.5, 1.6, 4.2)
			_cur = ""
		_air_t = 0.0
	else:
		if _air_t == 0.0 and vel_local.y > 2.0:
			_sq_v += 2.4
		_air_t += delta
	if _emote_anim != "" and is_animal and _emote_anim != "Gallop_Jump" and _v_prev.length() > 1.0:
		_emote_anim = ""                 # on the move the legs keep going
		_emote_seq.clear()
		_cur = ""
	if _emote_anim != "":
		_emote_t -= delta
		if _emote_t <= 0.0:
			if not _emote_seq.is_empty():
				var nx: Array = _emote_seq.pop_front()
				_emote_anim = nx[0]
				_emote_t = nx[1]
				_cur = ""
			else:
				_emote_anim = ""
		if _emote_anim != "":
			_play(_emote_anim)
			_tick_overlay(delta, state, carry_mode)
			return
	match state:
		"drive", "sit", "sleep":
			_play("Idle_Neutral" if not is_animal else "Idle", 0.6 if state == "sleep" else 1.0)
		_:
			if _air_t > 0.1 or (_air_t > 0.0 and vel_local.y > 2.0):
				_play_air()
			else:
				var g := _travel(delta, spd)
				_play(g[0], g[1])
				if g[0] != "Idle":
					_steps(g[0], g[0] != "Walk")
	_tick_overlay(delta, state, carry_mode)


## Where is the ground speed heading? A body eases into and out of its speed, so a start or a
## stop shows a moment before it is over - early enough to go straight to the right clip.
func _track_speed(delta: float, vel_local: Vector3) -> void:
	var dt := maxf(delta, 0.001)
	var b := global_transform.basis.orthonormalized() if is_inside_tree() else Basis.IDENTITY
	var v := b * Vector3(vel_local.x, 0.0, vel_local.z)
	var spd := v.length()
	var was := _v_prev.length()
	var heading := _v_prev + (v - _v_prev) / (1.0 - exp(-14.0 * dt))     # where an easing body ends up
	_stop_n = _stop_n + 1 if (spd < was - 0.02 and heading.length() < 0.3 + 0.35 * was) else 0
	_lead = lerpf(_lead, heading.length(), 1.0 - exp(-dt * 30.0))
	_acc = _acc.lerp((v - _v_prev) / dt, 1.0 - exp(-dt * 25.0))
	_brake = _acc.dot(v / spd) if spd > 0.05 else 0.0
	_v_prev = v


## The clip to travel in right now: [clip, playback speed]. Setting off goes straight from
## standing into the run and stopping goes straight back (no flicker through the walk on the
## way), and a clip is kept for a moment once it is chosen.
func _travel(delta: float, spd: float) -> Array:
	var run := "Gallop" if is_animal else "Run"
	var ws := stride_speed("Walk")
	var rs := stride_speed(run)
	if ws < 0.05:
		ws = 1.5 if not is_animal else 1.2
	if rs < 0.05:
		rs = 5.0
	var up := rs * 0.6
	var down := rs * 0.45
	_gait_t += delta
	_slow_t = _slow_t + delta if spd < 0.35 else 0.0
	_move_t = _move_t + delta if spd >= 0.35 else 0.0
	var steady := _brake > -4.0                       # not on the way to a stop
	var next := _gait
	if _gait == "Idle":
		if spd >= up and steady:
			next = "Run"
		elif _move_t >= 0.08 and _lead < up and steady:
			next = "Walk"
	elif _slow_t >= 0.03 or _stop_n >= 2:
		next = "Idle"
	elif _gait == "Walk":
		if spd >= up:
			next = "Run"
	elif spd < down and _lead < down and _gait_t >= 0.25:
		next = "Walk"
	if next != _gait:
		_gait = next
		_gait_t = 0.0
	match _gait:
		"Walk":
			return ["Walk", clampf(spd / ws, 0.5, 2.2)]
		"Run":
			return [run, clampf(spd / rs, 0.6, MAX_RUN_RATE)]
	return ["Idle", 1.0]


## Ground speed (metres per second at playback speed 1, in this node's space) that a walk / run
## clip is drawn for: how fast a planted foot travels backwards under the body. Measured from the
## clip itself and cached per model, so the legs can be played at the speed the body really moves.
static var _stride_cache: Dictionary = {}
static var _plant_cache: Dictionary = {}     # "model/clip" -> moments (0..1) a foot lands


func stride_speed(short: String) -> float:
	var key := model_id + "/" + short
	if not _stride_cache.has(key):
		_stride_cache[key] = _measure_stride(short)
	return _stride_cache[key]


func _clip_tracks(a: Animation) -> Dictionary:
	var out := {}
	for i in a.get_track_count():
		var ty := a.track_get_type(i)
		var slot := 0 if ty == Animation.TYPE_POSITION_3D else (1 if ty == Animation.TYPE_ROTATION_3D else (2 if ty == Animation.TYPE_SCALE_3D else -1))
		if slot < 0:
			continue
		var b := skel.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if b < 0:
			continue
		if not out.has(b):
			out[b] = [-1, -1, -1]
		out[b][slot] = i
	return out


## One bone's pose in skeleton space at time t of a clip (rest pose where the clip has no keys).
func _bone_at(a: Animation, tracks: Dictionary, bone: int, t: float) -> Transform3D:
	var chain: Array[int] = []
	var b := bone
	while b >= 0:
		chain.append(b)
		b = skel.get_bone_parent(b)
	var xf := Transform3D()
	for k in range(chain.size() - 1, -1, -1):
		var i := chain[k]
		var rest := skel.get_bone_rest(i)
		var pos := rest.origin
		var rot := rest.basis.get_rotation_quaternion()
		var scl := rest.basis.get_scale()
		if tracks.has(i):
			var tr: Array = tracks[i]
			if tr[0] >= 0:
				pos = a.position_track_interpolate(tr[0], t)
			if tr[1] >= 0:
				rot = a.rotation_track_interpolate(tr[1], t)
			if tr[2] >= 0:
				scl = a.scale_track_interpolate(tr[2], t)
		xf = xf * Transform3D(Basis(rot).scaled_local(scl), pos)
	return xf


func _foot_bones() -> Array:
	var out: Array = []
	var names: Array = ["Foot.L", "Foot.R"] if not is_animal else ["IKFrontLeg.L", "IKFrontLeg.R", "IKBackLeg.L", "IKBackLeg.R"]
	for n in names:
		var i := skel.find_bone(n)
		if i >= 0:
			out.append(i)
	return out


func _measure_stride(short: String) -> float:
	if anim == null or skel == null or not _names.has(short):
		return 0.0
	var a := anim.get_animation(_names[short])
	if a == null or a.length < 0.05:
		return 0.0
	var tracks := _clip_tracks(a)
	var n := 40
	var speeds: Array = []
	var plants: Array = []
	var feet := _foot_bones()
	for fi in feet.size():
		var foot: int = feet[fi]
		var f: Array = []
		var h: Array = []
		for i in n:
			var o := _bone_at(a, tracks, foot, a.length * float(i) / float(n)).origin
			f.append(o.dot(_fwd_s))
			h.append(o.dot(_up_s))
		var lo: float = h.min()
		var hi: float = h.max()
		var planted := lo + (hi - lo) * 0.25
		var sum := 0.0
		var cnt := 0
		for i in n:
			var j := (i + 1) % n
			var d: float = f[i] - f[j]
			if d > 0.0 and (hi - lo < 0.0001 or (h[i] <= planted and h[j] <= planted)):
				sum += d
				cnt += 1
		if cnt > 0:
			speeds.append(sum / (float(cnt) * a.length / float(n)))
		if fi < 2 and hi - lo > 0.0001:
			for i in n:
				if h[i] > planted and h[(i + 1) % n] <= planted:
					plants.append(float((i + 1) % n) / float(n))
					break
	_plant_cache[model_id + "/" + short] = plants
	if speeds.is_empty():
		return 0.0
	var tot := 0.0
	for v in speeds:
		tot += v
	return tot / float(speeds.size()) / maxf(_m_to_s, 0.0001)


## Which travel clip to play at a ground speed and how fast, so the feet keep pace with the ground
## instead of sliding: [clip, playback speed].
func gait(spd: float) -> Array:
	var run := "Gallop" if is_animal else "Run"
	var ws := stride_speed("Walk")
	var rs := stride_speed(run)
	if ws < 0.05:
		ws = 1.5 if not is_animal else 1.2
	if rs < 0.05:
		rs = 5.0
	# the run clip takes over as soon as it would not have to play in slow motion
	if spd < rs * 0.6:
		return ["Walk", clampf(spd / ws, 0.5, 2.2)]
	return [run, clampf(spd / rs, 0.6, MAX_RUN_RATE)]


## Footstep callback at the moments the clip really puts a foot down.
func _steps(short: String, running: bool) -> void:
	if anim == null or not footfall_cb.is_valid() or not anim.is_playing():
		return
	stride_speed(short)
	var plants: Array = _plant_cache.get(model_id + "/" + short, [])
	var ln := anim.current_animation_length
	if plants.is_empty() or ln < 0.05 or anim.current_animation != String(_names.get(short, "")):
		return
	var ph := fposmod(anim.current_animation_position / ln, 1.0)
	for pt in plants:
		var hit: bool = (_phase < pt and ph >= pt) if ph >= _phase else (pt > _phase or pt <= ph)
		if hit:
			footfall_cb.call(running)
			break
	_phase = ph


## Whole-body part of the dance and the cheer: the beat, the sway and the hops.
func _tick_moves(_delta: float, state: String) -> void:
	var dancing := _overlay == "dance"
	if dancing and (_v_prev.length() > 0.8 or _air_t > 0.0 or state != "walk"):
		dancing = false                  # walking off ends the dance
		_overlay_t = 0.0
		_overlay = ""
	_dance_w = move_toward(_dance_w, 1.0 if dancing else 0.0, _delta * 5.0)
	_hop = 0.0
	if dancing:
		var beat := int(_overlay_age / DANCE_BEAT)
		if beat != _move_step:
			_move_step = beat
			_sq_v -= 1.7 if is_animal else 1.3      # dip on every beat
		if is_animal:                               # a little hop from side to side
			var ph := fposmod(_overlay_age / DANCE_BEAT, 1.0)
			_hop = height * 0.1 * sin(PI * clampf((ph - 0.2) / 0.8, 0.0, 1.0))
	elif _overlay == "cheer" and not is_animal:
		var stage := 0
		for i in CHEER_HOPS.size():
			if _overlay_age >= float(CHEER_HOPS[i]):
				stage = i + 1
		if stage != _move_step:
			_move_step = stage
			if stage > 0:
				_sq_v += 1.6 if stage % 2 == 1 else -2.2     # stretch up, squash down
		if stage % 2 == 1:
			var from: float = CHEER_HOPS[stage - 1]
			_hop = 0.2 * sin(PI * clampf((_overlay_age - from) / (float(CHEER_HOPS[stage]) - from), 0.0, 1.0))


## Play an action clip on the upper body only (spine, arms, head): the legs keep standing,
## walking or running underneath. False when this body cannot do that.
func _play_upper(short: String, secs: float) -> bool:
	var full: String = _names.get(short, "")
	if is_animal or full == "" or anim == null or not anim.has_animation(full):
		return false
	if _upper_bones.is_empty():
		var hips: int = bones.get("pelvis", -1)
		var top: int = bones.get("spine_03", -1)
		if hips < 0 or top < 0:
			return false
		while skel.get_bone_parent(top) >= 0 and skel.get_bone_parent(top) != hips:
			top = skel.get_bone_parent(top)
		if skel.get_bone_parent(top) != hips:
			return false
		for b in skel.get_bone_count():
			var up := b
			while up >= 0 and up != top:
				up = skel.get_bone_parent(up)
			if up == top:
				_upper_bones.append(b)
	if not _upper_tracks.has(full):
		_upper_tracks[full] = _clip_tracks(anim.get_animation(full))
	_upper = full
	_upper_t = 0.0
	_upper_len = secs
	return true


func _tick_upper(delta: float) -> void:
	if _upper == "":
		return
	_upper_t += delta
	var on := _upper_t < _upper_len
	_upper_w = move_toward(_upper_w, 1.0 if on else 0.0, delta / (0.12 if on else 0.22))
	if not on and _upper_w <= 0.0:
		_upper = ""


func _tick_overlay(delta: float, state: String, carry_mode: String) -> void:
	_tick_moves(delta, state)
	_tick_upper(delta)
	if is_animal:
		_overlay_age += delta
		if _overlay != "":
			_overlay_t -= delta
			if _overlay_t <= 0.0:
				_overlay = ""
		if poser:
			poser.active = _blend_t < 1.0 or _overlay == "wave"
		return
	if _overlay_t > 0.0:
		_overlay_t -= delta
	elif state == "carry":
		_overlay = "rod" if carry_mode == "rod" else ("carry_shoulder" if carry_mode == "shoulder" else ("" if carry_mode == "hang" else "carry_front"))   # --- items seat --- "hang": arms as in walking, the thing hangs from the hand
	elif state == "drive":
		_overlay = "wheel"
	elif state == "sit":
		_overlay = "lap"
	else:
		_overlay = ""
	if _overlay != "":
		_pose = _overlay
	# --- guns seat ---
	var holding := hold_pose != null and _overlay == "" and state == "walk" and bool(hold_pose.call("wants", self))
	if holding:
		_pose = "hold"
	if _overlay == "pick":
		_pick_b = _pick_curve(_overlay_age)
		_pick_carry = state == "carry" and carry_mode == "front"
	else:
		_pick_b = move_toward(_pick_b, 0.0, delta * 3.0)
	_pick_still = move_toward(_pick_still, 1.0 if _v_prev.length() < 0.8 and _air_t <= 0.0 else 0.0, delta * 5.0)
	var both := _overlay in ["carry_front", "cheer", "dance", "rod", "wheel", "lap", "chop", "pick", "scrub", "hammer"]
	# a wave from the seat: the right hand lets go of the wheel / the lap for it
	var right := _overlay != "" and not (_upper != "" and _upper_t < _upper_len and _overlay in ["wheel", "lap"])
	if holding:   # --- guns seat ---
		both = bool(hold_pose.call("two_hands", self))
		right = true
	var quick := 14.0 if _overlay == "throw" else (10.0 if _overlay in ["chop", "pour", "hammer"] else (8.0 if _overlay == "pick" else (6.0 if _overlay in ["brush", "scrub"] else 5.0)))
	_arm_w[1] = move_toward(_arm_w[1], 1.0 if right else 0.0, delta * quick)
	_arm_w[0] = move_toward(_arm_w[0], 1.0 if both else 0.0, delta * (10.0 if _overlay == "chop" else 5.0))
	_overlay_age += delta
	# fingers close round a held handle (the left hand joins in for a two-handed chop)
	for i in 2:
		var gw: float = _grip_want[i]
		if i == 0 and (_overlay == "chop" or (holding and both)):   # --- guns seat ---: the left fist on the fore-end
			gw = 1.0
		if _overlay == "wheel" and car_wheel != null and is_instance_valid(car_wheel) and car_wheel.wheel != null:
			gw = 0.85   # --- carint seat --- both hands closed round the rim of the car's wheel
			if not _fingers_ready:
				_setup_fingers()
		_grip_w[i] = move_toward(_grip_w[i], gw, delta * 9.0)
	if poser:
		poser.active = _arm_w[0] > 0.001 or _arm_w[1] > 0.001 or _leg_w > 0.001 or _blend_t < 1.0 or _dance_w > 0.001 or _upper != "" or _grip_w[0] > 0.001 or _grip_w[1] > 0.001 or _pick_b > 0.001


## Close a hand round what it holds (side 0 = left, 1 = right; 0 = open hand, 1 = a fist round a handle).
## `item` is where the held thing sits inside the hand socket, so that poses can aim it.
func set_grip(side: int, amount: float, item := Transform3D()) -> void:
	if is_animal or side < 0 or side > 1 or skel == null:
		return
	_grip_want[side] = clampf(amount, 0.0, 1.0)
	if side == 1:
		var gf := grip_frame("r").basis.orthonormalized()
		_held_rot = gf * item.basis.orthonormalized()
		_held_off = gf * item.origin * _m_to_s
	if not _fingers_ready:
		_setup_fingers()


## How far the knuckles are from the wrist, in metres: a handle held in the fist lies just under them.
func palm_len() -> float:
	if is_animal or skel == null:
		return 0.1
	var w := skel.find_bone("Wrist.R")
	var k := skel.find_bone("Middle2.R")
	if w < 0 or k < 0:
		return 0.1
	return skel.get_bone_global_rest(w).origin.distance_to(skel.get_bone_global_rest(k).origin) / maxf(_m_to_s, 0.000001)


## Work out, once, which way every finger joint bends towards the palm. On these bodies the first
## bone of every finger starts at the wrist; the knuckle and the two finger joints are bones 2 to 4.
func _setup_fingers() -> void:
	_fingers_ready = true
	for side in 2:
		var sfx := ".L" if side == 0 else ".R"
		var w := skel.find_bone("Wrist" + sfx)
		var i2 := skel.find_bone("Index2" + sfx)
		var m2 := skel.find_bone("Middle2" + sfx)
		var p2 := skel.find_bone("Pinky2" + sfx)
		if w < 0 or i2 < 0 or m2 < 0 or p2 < 0:
			continue
		var wo := skel.get_bone_global_rest(w).origin
		var along := (skel.get_bone_global_rest(m2).origin - wo).normalized()
		var across := (skel.get_bone_global_rest(i2).origin - skel.get_bone_global_rest(p2).origin).normalized()
		var palm := along.cross(across).normalized()
		var inward := -_up_s.normalized() + _left_s.normalized() * (-1.0 if side == 0 else 1.0)
		if palm.dot(inward) < 0.0:
			palm = -palm
		if palm.length() < 0.5:
			continue
		for finger in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			var thumb: bool = finger == "Thumb"
			var joints: Array = [1, 2, 3] if thumb else [2, 3, 4]
			var angles: Array = [0.45, 0.6, 0.5] if thumb else [1.3, 1.35, 0.7]
			for j in 3:
				var b := skel.find_bone("%s%d%s" % [finger, int(joints[j]), sfx])
				if b < 0:
					continue
				var gb := skel.get_bone_global_rest(b)
				# the joint's own direction: towards the next joint, or (finger tip) away from the one before
				var c := skel.find_bone("%s%d%s" % [finger, int(joints[j]) + 1, sfx])
				var d := Vector3.ZERO
				if c >= 0:
					d = skel.get_bone_global_rest(c).origin - gb.origin
				else:
					var par := skel.get_bone_parent(b)
					if par >= 0:
						d = gb.origin - skel.get_bone_global_rest(par).origin
				var axis := d.normalized().cross(palm)
				if axis.length() < 0.01:
					continue
				var local := (gb.basis.orthonormalized().inverse() * axis.normalized()).normalized()
				(_fingers[side] as Array).append([b, local, float(angles[j])])


## Which way a held tool points during a chop or a pour, as an angle from straight up towards the front:
## a chop holds the tool ready in front, tips it back over the head and brings it down to the ground
## ahead; a watering can tips its spout down and comes back level.
func _aim_angle() -> float:
	if _pose == "pour":
		return 0.7 * smoothstep(0.12, 0.38, _overlay_age) * (1.0 - smoothstep(0.92, 1.12, _overlay_age))
	if _pose == "hammer":   # --- build seat --- cocked back by the ear, then the head snaps forward onto the nail
		return lerpf(-0.35, 1.5, smoothstep(0.16, 0.27, _overlay_age)) - 0.5 * smoothstep(0.3, 0.5, _overlay_age)
	var c1 := smoothstep(0.0, 0.3, _overlay_age)
	var c2 := smoothstep(0.36, 0.5, _overlay_age)
	return lerpf(lerpf(0.8, -0.6, c1), 2.3 - 0.72 * _fell, c2) - 0.14 * smoothstep(0.54, 0.74, _overlay_age)   # land seat: level at the trunk


## The hand bone's rotation (body space) that points the held thing along `_aim_angle()`.
func _aim_basis() -> Basis:
	var th := _aim_angle()
	var y := _up_s.normalized() * cos(th) + _fwd_s.normalized() * sin(th)
	var z := _up_s.normalized() * sin(th) - _fwd_s.normalized() * cos(th)
	return Basis(y.cross(z), y, z).orthonormalized() * _held_rot.inverse()


## Emotes: clips where the model has one (wave, punches, slash, eating), arm poses otherwise.
func play_emote(e: String) -> void:
	_emote_seq.clear()
	_cur = ""
	if e == "dance":
		# a real dance on the beat: bounce, sway, stepping feet and pumping arms (people),
		# a happy hop from side to side (animals). Walking off ends it.
		_emote_anim = ""
		_overlay = "dance"
		_overlay_t = DANCE_BEAT * float(DANCE_BEATS)
		_overlay_age = 0.0
		_move_step = -1
		return
	if is_animal:
		match e:
			"swing", "shove", "throw", "chop", "pour", "hammer":
				_emote_anim = "Attack_Headbutt" if _names.has("Attack_Headbutt") else "Attack"
				_emote_t = 0.9
			"eat":
				_emote_anim = "Eating"
				_emote_t = 1.2
			"cheer":
				_emote_anim = "Gallop_Jump"
				_emote_t = 0.9
			"pick", "scoop":
				_emote_anim = "Eating"           # the head goes down to the ground and back up
				_emote_t = 0.7
			"brush":
				_emote_anim = "Eating"           # a brush in the mouth, chewing away at the basin
				_emote_t = 4.6
			"scrub":
				_emote_anim = "Idle_2"
				_emote_t = 4.4
			"wave":
				# an animal's hello: two happy nods with a little bounce, also on the move
				_emote_anim = ""
				_overlay = "wave"
				_overlay_t = ANIMAL_HELLO
				_overlay_age = 0.0
				_sq_v += 1.1
			_:
				_emote_anim = "Idle_2"
				_emote_t = 1.4
		return
	match e:
		"wave":
			_emote_anim = "Wave"
			_emote_t = 1.6
		"swing":
			_emote_anim = "Sword_Slash"
			_emote_t = 0.85
		"shove":
			_emote_anim = "Punch_Right"
			_emote_t = 0.6
		"cheer", "eat":
			_overlay = e
			_overlay_t = 1.35 if e == "cheer" else 1.3
			_overlay_age = 0.0
			_move_step = 0
		"throw":
			_overlay = e
			_overlay_t = 0.45
			_overlay_age = 0.0
			_move_step = 0
		"brush", "scrub":
			# tooth-brushing at the washstand / washing the hair under the shower (life seat)
			_overlay = e
			_overlay_t = 5.0 if e == "brush" else 4.4
			_overlay_age = 0.0
			_move_step = 0
		"pick", "scoop":
			# bend down and grab something from the ground (a snowball scoop is a quick one)
			_pick_len = 0.55 if e == "scoop" else 0.8
			_overlay = "pick"
			_overlay_t = _pick_len
			_overlay_age = 0.0
			_move_step = 0
		"hammer":
			# --- build seat --- one knock with the hammer in the right hand (each new blow starts it again)
			_overlay = e
			_overlay_t = 0.62
			_overlay_age = 0.0
			_move_step = 0
		"chop", "pour", "fell":
			# hoe, axe, shovel: an overhead chop with both hands; watering can: reach out and tip it
			# (land seat: "fell" = the same chop swung sideways into a tree trunk)
			_fell = 1.0 if e == "fell" else 0.0
			e = "chop" if e == "fell" else e
			_overlay = e
			_overlay_t = 0.9 if e == "chop" else 1.15
			_overlay_age = 0.0
			_move_step = 0
		_:
			_emote_anim = "Interact"
			_emote_t = 1.0
	# clips play on the upper body only, so the legs keep walking or running under them
	if _emote_anim != "" and _play_upper(_emote_anim, _emote_t):
		_emote_anim = ""


# ======================================================================== skeleton modifier
class Poser extends SkeletonModifier3D:
	var host: HumanBody

	func _process_modification_with_delta(delta: float) -> void:
		if host and is_instance_valid(host):
			host._modify(get_skeleton(), delta)


func _modify(sk: Skeleton3D, delta: float) -> void:
	if ragdolling:
		_drive_from_ragdoll(sk)
		return
	if _blend_t < 1.0:
		_blend_t = minf(1.0, _blend_t + delta / 0.5)
		var w := smoothstep(0.0, 1.0, _blend_t)
		for b in _blend_from:
			var cur := sk.get_bone_global_pose(b)
			sk.set_bone_global_pose(b, (_blend_from[b] as Transform3D).interpolate_with(cur, w))
	if is_animal:
		if _overlay == "wave" and bones.has("Head"):
			var u := clampf(_overlay_age / ANIMAL_HELLO, 0.0, 1.0)
			var nod := -sin(u * TAU * 2.0) * sin(u * PI) * 0.36      # up first, twice, easing in and out
			var hb: int = bones["Head"]
			var gp := sk.get_bone_global_pose(hb)
			gp.basis = Basis(_left_s.normalized(), nod) * gp.basis
			sk.set_bone_global_pose(hb, gp)
		return
	# an action clip on the upper body only: turn the spine, arms and head the way the clip does
	if _upper != "" and _upper_w > 0.001 and anim and anim.has_animation(_upper):
		var ac := anim.get_animation(_upper)
		var tracks: Dictionary = _upper_tracks.get(_upper, {})
		var ut := minf(_upper_t, ac.length)
		var uw := smoothstep(0.0, 1.0, _upper_w)
		for b in _upper_bones:
			if not tracks.has(b):
				continue
			var rt: int = tracks[b][1]
			if rt >= 0:
				sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(ac.rotation_track_interpolate(rt, ut), uw))
	# legs folded for sitting / driving: thighs along the seat, shins down into the footwell
	# (stretched out on a kart or sled, straddling on a snowmobile)
	if _leg_w > 0.001:
		var kind := _seat_kind()
		for side in ["_l", "_r"]:
			if not bones.has("thigh" + side):
				continue
			var th: int = bones["thigh" + side]
			var hip := sk.get_bone_global_pose(th).origin
			var leg := _chain_len(sk, th, bones["calf" + side], bones["foot" + side])
			var out := _left_s * (1.0 if side == "_l" else -1.0)
			var foot := hip + _fwd_s * leg * 0.66 - _up_s * leg * 0.42 + out * leg * 0.04
			var pole := hip + _fwd_s * leg + _up_s * leg * 0.8
			match kind:
				"kart":
					foot = hip + _fwd_s * leg * 0.86 - _up_s * leg * 0.16 + out * leg * 0.06
				"rope":
					foot = hip + _fwd_s * leg * 0.9 - _up_s * leg * 0.06 + out * leg * 0.08
				"bars":
					# --- carint seat --- astride a broad snowmobile seat: knees out over its edges, boots on the
					# running boards beside it (they went down through the seat)
					foot = hip + _fwd_s * leg * 0.3 - _up_s * leg * 0.5 + out * leg * 0.46
					pole = hip + _fwd_s * leg * 0.8 + _up_s * leg * 0.3 + out * leg * 1.3
				"edge":   # sitting on the edge of a bed: feet down on the floor
					foot = hip + _fwd_s * leg * 0.36 - _up_s * leg * 0.8 + out * leg * 0.08
			if kind == "wheel" and seat_legroom >= 0.0 and seat_legroom < 0.42:
				# --- carint seat --- a low seat: the legs reach forward instead of going through the floor
				var low := clampf((0.42 - seat_legroom) / 0.2, 0.0, 1.0)
				foot = foot.lerp(hip + _fwd_s * leg * 0.86 - _up_s * leg * 0.14 + out * leg * 0.05, low)
			_two_bone(sk, th, bones["calf" + side], bones["foot" + side], foot, pole, _leg_w)
	# dancing: the feet step in turn, lifting off the ground on the beat
	if _dance_w > 0.001 and _leg_w <= 0.001:
		var ph := _overlay_age / DANCE_BEAT
		for i in 2:
			var sd := "_l" if i == 0 else "_r"
			if not bones.has("thigh" + sd):
				continue
			var lift := maxf(0.0, sin(ph * PI + (0.0 if i == 0 else PI)))
			lift = lift * lift * _dance_w
			if lift < 0.01:
				continue
			var th: int = bones["thigh" + sd]
			var cf: int = bones["calf" + sd]
			var ft: int = bones["foot" + sd]
			var hip := sk.get_bone_global_pose(th).origin
			var leg := _chain_len(sk, th, cf, ft)
			var now := sk.get_bone_global_pose(ft).origin
			if sk.get_bone_parent(ft) != cf:
				now = (sk.get_bone_global_pose(cf) * (sk.get_bone_global_rest(cf).affine_inverse() * sk.get_bone_global_rest(ft))).origin
			var out := _left_s * (1.0 if i == 0 else -1.0)
			_two_bone(sk, th, cf, ft, now + _up_s * leg * 0.2 + _fwd_s * leg * 0.06, hip + _fwd_s * leg + out * leg * 0.25, smoothstep(0.0, 1.0, lift))
	# eating: the head dips to meet the hand
	if _pose == "eat" and _arm_w[1] > 0.001 and bones.has("Head"):
		var hb: int = bones["Head"]
		var gp := sk.get_bone_global_pose(hb)
		var nod: float = (0.5 - 0.5 * cos(minf(_overlay_age, 1.2) / 0.6 * TAU)) * 0.22 * _arm_w[1]
		gp.basis = Basis(_left_s.normalized(), nod) * gp.basis
		sk.set_bone_global_pose(hb, gp)
	# tooth-brushing: the head tilts a little with the brush, bends over the basin to rinse;
	# under the shower the head bows into the water
	if (_pose == "brush" and _arm_w[1] > 0.001) or (_pose == "scrub" and _arm_w[0] > 0.001):
		var w: float = _arm_w[1] if _pose == "brush" else _arm_w[0]
		if bones.has("Head"):
			var hb: int = bones["Head"]
			var gp := sk.get_bone_global_pose(hb)
			var tilt := 0.0
			var nod := 0.0
			if _pose == "brush":
				tilt = 0.1 * sin(_overlay_age * TAU * 1.6) * smoothstep(1.0, 1.4, _overlay_age) * (1.0 - smoothstep(3.7, 3.9, _overlay_age))
				nod = -0.08 * smoothstep(0.6, 1.0, _overlay_age) + 0.3 * smoothstep(3.85, 4.2, _overlay_age) * (1.0 - smoothstep(4.4, 4.8, _overlay_age))
			else:
				nod = 0.22 + 0.05 * sin(_overlay_age * TAU * 1.2)
			gp.basis = Basis(_fwd_s.normalized(), tilt * w) * Basis(_left_s.normalized(), nod * w) * gp.basis
			sk.set_bone_global_pose(hb, gp)
		if _pose == "brush" and bones.has("spine_03"):
			var cb: int = bones["spine_03"]
			var gc := sk.get_bone_global_pose(cb)
			var lean := 0.28 * smoothstep(3.8, 4.2, _overlay_age) * (1.0 - smoothstep(4.45, 4.9, _overlay_age)) * w
			gc.basis = Basis(_left_s.normalized(), lean) * gc.basis
			sk.set_bone_global_pose(cb, gc)
	# chopping: the back arches a little on the way up and the body follows the tool down
	if _pose == "chop" and _arm_w[1] > 0.001 and bones.has("spine_03"):
		var c1 := smoothstep(0.0, 0.3, _overlay_age)
		var c2 := smoothstep(0.36, 0.5, _overlay_age)
		var lean: float = (-0.14 * c1 * (1.0 - c2) + 0.36 * c2) * _arm_w[1] * (1.0 - 0.55 * _fell)
		var cb: int = bones["spine_03"]
		var gc := sk.get_bone_global_pose(cb)
		gc.basis = Basis(_left_s.normalized(), lean) * gc.basis
		if _fell > 0.0:   # land seat: wind up turned to the right, swing through to the left
			var twist: float = (0.5 * c1 * (1.0 - c2) - 0.32 * c2) * _arm_w[1] * _fell
			gc.basis = Basis(_left_s.cross(_fwd_s).normalized(), twist) * gc.basis
		sk.set_bone_global_pose(cb, gc)
	if _pick_b > 0.001 and _leg_w <= 0.001:
		_pick_body(sk)
	# --- guns seat --- the chest and head follow the aim, and the pose works out both hands
	if _pose == "hold" and hold_pose != null and (_arm_w[0] > 0.001 or _arm_w[1] > 0.001):
		hold_pose.call("pose_body", self, sk, delta)
	for side in 2:
		if _arm_w[side] < 0.001:
			continue
		var sfx := "_l" if side == 0 else "_r"
		if not bones.has("upperarm" + sfx):
			continue
		var ua: int = bones["upperarm" + sfx]
		var tp := _arm_target(sk, side, ua)
		if tp.is_empty():
			continue
		_two_bone(sk, ua, bones["lowerarm" + sfx], bones["hand" + sfx], tp[0], tp[1], _arm_w[side])
	# the thing in the right hand is aimed by the pose: a chop comes down blade first, a can tips to pour
	if _arm_w[1] > 0.001 and (_pose == "chop" or _pose == "pour" or _pose == "hammer") and bones.has("hand_r"):
		var hb: int = bones["hand_r"]
		var gh := sk.get_bone_global_pose(hb)
		var q := gh.basis.get_rotation_quaternion().slerp(_aim_basis().get_rotation_quaternion(), smoothstep(0.0, 1.0, _arm_w[1]))
		gh.basis = Basis(q) * Basis.from_scale(gh.basis.get_scale())
		sk.set_bone_global_pose(hb, gh)
	# --- guns seat --- the hands turn to sit round the grip and the fore-end
	if _pose == "hold" and hold_pose != null:
		hold_pose.call("orient_hands", self, sk)
	# fingers closed round a handle
	for side in 2:
		var g: float = _grip_w[side]
		if g < 0.001:
			continue
		for fj in _fingers[side]:
			var fb: int = fj[0]
			var fist := sk.get_bone_rest(fb).basis.get_rotation_quaternion() * Quaternion(fj[1] as Vector3, float(fj[2]) * g)
			sk.set_bone_pose_rotation(fb, sk.get_bone_pose_rotation(fb).slerp(fist, minf(g * 2.0, 1.0)))


func _chain_len(sk: Skeleton3D, a: int, b: int, c: int) -> float:
	var pa := sk.get_bone_global_pose(a).origin
	var pb := sk.get_bone_global_pose(b).origin
	var pc := sk.get_bone_global_pose(c).origin
	return pa.distance_to(pb) + pb.distance_to(pc)


func _arm_target(sk: Skeleton3D, side: int, ua: int) -> Array:
	var sfx := "_l" if side == 0 else "_r"
	var sh := sk.get_bone_global_pose(ua).origin
	var f := _fwd_s
	var up := _up_s
	var out := _left_s * (1.0 if side == 0 else -1.0)
	var chest := sk.get_bone_global_pose(bones.get("spine_03", ua)).origin
	var head := sk.get_bone_global_pose(bones.get("Head", ua)).origin
	var arm := _chain_len(sk, ua, bones["lowerarm" + sfx], bones["hand" + sfx])
	var mid := chest - _left_s * chest.dot(_left_s)   # chest, on the body's centre line
	match _pose:
		"carry_front":
			var t := mid + f * arm * 0.42 + out * (carry_grip * 0.5 * _m_to_s / maxf(global_transform.basis.get_scale().x, 0.0001)) - up * arm * 0.38
			return [t, sh + out * arm - up * arm - f * arm * 0.3]
		"carry_shoulder":
			if side == 0:
				return []
			return [sh + up * arm * 0.3 + f * arm * 0.15 - out * arm * 0.05, sh + out * arm * 0.6 - up * arm + f * arm * 0.6]
		"cheer":
			# both arms thrown up with each hop, half-way down in between
			var lift := clampf(_hop / 0.2, 0.0, 1.0)
			return [sh + up * arm * (0.5 + 0.44 * lift) + out * arm * (0.34 - 0.14 * lift) + f * arm * 0.12, sh + out * arm - up * arm * 0.2]
		"dance":
			var ph := _overlay_age / DANCE_BEAT
			# four beats of pumping the fists in turn, four beats of both hands up swaying
			var pb := fposmod(ph, 8.0)
			var k := smoothstep(3.7, 4.3, pb) * (1.0 - smoothstep(7.5, 8.0, pb))
			var s := smoothstep(0.0, 1.0, 0.5 + 0.5 * sin(ph * PI + (0.0 if side == 0 else PI)))
			var bob := absf(sin(ph * PI * 2.0)) * arm * 0.05
			var low := sh + f * arm * 0.5 - up * arm * 0.28 + out * arm * 0.12
			var high := sh + up * arm * 0.78 + out * arm * 0.3 + f * arm * 0.18
			var pump := low.lerp(high, s) + up * bob
			var sky := sh + up * (arm * 0.86 + bob) + out * arm * 0.16 + _left_s * arm * 0.3 * sin(ph * PI) + f * arm * 0.06
			return [pump.lerp(sky, k), sh + out * arm - up * arm * 0.25]
		"eat":
			if side == 0:
				return []
			# two bites: the hand goes up to the mouth and back down to the chest
			var bite := 0.5 - 0.5 * cos(minf(_overlay_age, 1.2) / 0.6 * TAU)
			var rest := mid + f * arm * 0.5 - up * arm * 0.05 + out * arm * 0.22
			return [rest.lerp(head + f * arm * 0.34 - up * arm * 0.04, bite), sh + out * arm * 0.6 - up * arm + f * arm * 0.2]
		"throw":
			if side == 0:
				return []
			# wind up behind the ear, whip forward, follow through low across the body
			var wind := sh + up * arm * 0.42 - f * arm * 0.3 + out * arm * 0.25
			var let_go := sh + f * arm * 0.9 + up * arm * 0.18 - out * arm * 0.05
			var low := sh + f * arm * 0.7 - up * arm * 0.45 - out * arm * 0.25
			var a1 := smoothstep(0.06, 0.16, _overlay_age)
			var a2 := smoothstep(0.18, 0.4, _overlay_age)
			return [wind.lerp(let_go, a1).lerp(low, a2), sh + out * arm * 0.8 - up * arm * 0.3 - f * arm * 0.4]
		"chop":
			# both hands lift the tool over the head and bring it down hard in front. The path is the
			# spot on the handle the right fist holds; the wrists follow from how the tool points.
			var c1 := smoothstep(0.0, 0.3, _overlay_age)
			var c2 := smoothstep(0.36, 0.5, _overlay_age)
			var ready := mid + f * arm * 0.62 - up * arm * 0.12 - _left_s * arm * 0.06
			var top := mid + up * arm * 1.0 + f * arm * 0.12 - _left_s * arm * 0.06
			var hit := mid + f * arm * 0.45 - up * arm * 0.9 - _left_s * arm * 0.04
			if _fell > 0.0:   # land seat: over the right shoulder, into the trunk in front at waist height
				top = top.lerp(mid + up * arm * 0.78 - f * arm * 0.12 - _left_s * arm * 0.42, _fell)
				hit = hit.lerp(mid + f * arm * 0.8 - up * arm * 0.3 + _left_s * arm * 0.14, _fell)
			var g := ready.lerp(top, c1).lerp(hit, c2) + f * arm * (0.2 * sin(c1 * PI) + 0.4 * sin(c2 * PI))
			var ab := _aim_basis()
			var reach := ab * _held_off                    # wrist -> the fist's spot on the handle
			var th := _aim_angle()
			var along := up * cos(th) + f * sin(th)        # the way the tool points
			if side == 0:
				# the left hand holds the handle a hand's width below the right one, from the same side
				return [g - along * 0.16 * _m_to_s - reach + _left_s * 0.03 * _m_to_s, sh + out * arm * 0.9 - up * arm * 0.5 + f * arm * 0.2]
			return [g - reach, sh + out * arm * 0.9 - up * arm * 0.5 + f * arm * 0.2]
		"hammer":
			# --- build seat --- the hammer lifts beside the head and knocks down in front of the chest;
			# the left hand steadies the work a little lower
			var h1 := smoothstep(0.0, 0.16, _overlay_age)
			var h2 := smoothstep(0.16, 0.27, _overlay_age)
			var h3 := smoothstep(0.32, 0.6, _overlay_age)
			if side == 0:
				return [mid + f * arm * 0.62 - up * arm * 0.22 + _left_s * arm * 0.2, sh + out * arm * 0.9 - up * arm * 0.6]
			var h_ready := mid + f * arm * 0.5 - up * arm * 0.1 - _left_s * arm * 0.3
			var h_up := sh + up * arm * 0.42 + f * arm * 0.2 - _left_s * arm * 0.12
			var h_hit := mid + f * arm * 0.74 - up * arm * 0.12 - _left_s * arm * 0.16
			var hg := h_ready.lerp(h_up, h1).lerp(h_hit, h2).lerp(h_ready, h3)
			return [hg - _aim_basis() * _held_off, sh + out * arm * 0.9 - up * arm * 0.4 - f * arm * 0.2]
		"pour":
			if side == 0:
				return []
			# the can is held out in front of the hip, the elbow lifts and the spout dips
			var g := mid - _left_s * arm * 0.36 + f * arm * 0.6 - up * arm * 0.48
			return [g - _aim_basis() * _held_off, sh + f * arm * 0.6 + out * arm * 0.8 + up * arm * 0.2]
		"rod":
			var grip := mid + f * arm * 0.6 - up * arm * 0.2 + out * arm * 0.08 * (1.0 if side == 1 else -0.2)
			return [grip, sh + out * arm - up * arm]
		"wheel":
			match _seat_kind():
				"rope":   # sled: hands on the front rails, by the knees
					return [mid + f * arm * 0.75 - up * arm * 0.95 + out * arm * 0.32, sh + out * arm - up * arm * 0.3]
				"bars":   # snowmobile handlebars
					return [mid + f * arm * 0.72 - up * arm * 0.22 + out * arm * 0.42, sh + out * arm * 1.2 - up * arm * 0.6]
			if car_wheel != null and is_instance_valid(car_wheel) and car_wheel.wheel != null:
				# --- carint seat --- the hands hold the rim of the car's real wheel and go round with it
				return [sk.global_transform.affine_inverse() * car_wheel.grip_point(side), sh + out * arm - up * arm]
			if _wheel_r > 0.0:
				# both hands on the rim at ten-to-two, turning with the wheel
				var rim := Basis(_wheel_axis, steer * 1.2) * ((out * 0.94 + up * 0.34).normalized() * _wheel_r)
				return [_wheel_c + rim, sh + out * arm - up * arm]
			return [mid + f * arm * 0.62 - up * arm * 0.12 + out * arm * 0.22, sh + out * arm - up * arm]
		"lap":    # passenger: hands resting on the thighs
			return [mid + f * arm * 0.55 - up * arm * 0.8 + out * arm * 0.2, sh + out * arm - up * arm * 0.2]
		"brush":  # mug -> mouth, brushing side to side (the elbow swings), rinse in the basin, back in the mug
			if side == 0:
				return []
			var a := _overlay_age
			var rest := sh - up * arm * 0.92 + f * arm * 0.12 + out * arm * 0.08
			var mug := mid + f * arm * 0.8 - up * arm * 0.62 + out * arm * 0.22
			var mouth := head + f * arm * 0.3 - up * arm * 0.05 + out * arm * 0.03
			var wig := sin(a * TAU * 3.2) * smoothstep(1.0, 1.3, a) * (1.0 - smoothstep(3.75, 3.95, a))
			mouth += _left_s * arm * 0.08 * wig + up * arm * 0.015 * cos(a * TAU * 6.4)
			var basin := mid + f * arm * 0.72 - up * arm * 0.72
			var g := rest.lerp(mug, smoothstep(0.0, 0.42, a))
			g = g.lerp(mouth, smoothstep(0.5, 1.0, a))
			g = g.lerp(basin, smoothstep(3.9, 4.25, a))
			g = g.lerp(mug, smoothstep(4.35, 4.7, a))
			g = g.lerp(rest, smoothstep(4.75, 5.0, a))
			return [g, sh + out * arm * 0.9 - up * arm * 0.3 + f * arm * 0.1]
		"scrub":  # both hands in the hair, rubbing in turn
			var a := _overlay_age
			var k := sin(a * TAU * 2.4 + (0.0 if side == 0 else PI))
			var on := smoothstep(0.0, 0.35, a)
			var top := head + up * arm * 0.3 + out * arm * 0.22 + f * arm * (0.04 + 0.07 * k * on)
			return [top, sh + out * arm * 1.0 + up * arm * 0.1]
		"hold":   # --- guns seat --- a gun in the hands: gun_pose.gd says where
			return hold_pose.call("arm_target", self, sk, side, sh, arm) if hold_pose != null else []
		"pick":   # both hands reach down to the ground in front of the feet, then come back up
			var base := sh - up * arm * 0.92 + f * arm * 0.12 + out * arm * 0.08
			if _pick_carry:
				# arms hang on the way down, then come up hugging the crate
				var hug := mid + f * arm * 0.42 + out * (carry_grip * 0.5 * _m_to_s / maxf(global_transform.basis.get_scale().x, 0.0001)) - up * arm * 0.38
				base = base.lerp(hug, smoothstep(_pick_len * 0.45, _pick_len, _overlay_age))
			var fm := sh - up * arm * 2.0
			if bones.has("foot_l") and bones.has("foot_r"):
				fm = (sk.get_bone_global_pose(bones["foot_l"]).origin + sk.get_bone_global_pose(bones["foot_r"]).origin) * 0.5
			fm -= _left_s * fm.dot(_left_s)
			var ground := fm + f * 0.42 * _m_to_s + up * 0.04 * _m_to_s + out * 0.1 * _m_to_s
			return [base.lerp(ground, smoothstep(0.0, 1.0, _pick_b)), sh + out * arm * 0.5 + f * arm - up * arm * 0.3]
	return []


## Life seat: picking something up from the ground. How far the body squats (metres), on its curve.
func pick_drop() -> float:
	return _hip_h * 0.4 * _pick_b * _pick_still


## The pick-up curve over time: down (ease in/out), a short hold at the bottom, back up.
func _pick_curve(t: float) -> float:
	var down := _pick_len * 0.38
	var hold := _pick_len * 0.52
	return smoothstep(0.0, down, t) * (1.0 - smoothstep(hold, _pick_len, t))


## The body bends at the hips and the chest; the feet stay planted on the ground (the body dropped).
func _pick_body(sk: Skeleton3D) -> void:
	var b := smoothstep(0.0, 1.0, _pick_b)
	var still := _pick_still
	var feet: Array = []
	for sd in ["_l", "_r"]:
		feet.append(sk.get_bone_global_pose(bones["foot" + sd]).origin if bones.has("foot" + sd) else Vector3.ZERO)
	var ax := _left_s.normalized()
	if bones.has("pelvis"):
		var pb: int = bones["pelvis"]
		var gp := sk.get_bone_global_pose(pb)
		gp.basis = Basis(ax, 0.45 * b * still) * gp.basis
		sk.set_bone_global_pose(pb, gp)
	if bones.has("spine_03"):
		var cb: int = bones["spine_03"]
		var gc := sk.get_bone_global_pose(cb)
		gc.basis = Basis(ax, lerpf(0.3, 0.55, still) * b) * gc.basis
		sk.set_bone_global_pose(cb, gc)
	if still < 0.001:
		return
	var ds := pick_drop() * _m_to_s
	for i in 2:
		var sd := "_l" if i == 0 else "_r"
		if not (bones.has("thigh" + sd) and bones.has("calf" + sd) and bones.has("foot" + sd)):
			continue
		var th: int = bones["thigh" + sd]
		var hip := sk.get_bone_global_pose(th).origin
		var leg := _chain_len(sk, th, bones["calf" + sd], bones["foot" + sd])
		var out := _left_s * (1.0 if i == 0 else -1.0)
		_two_bone(sk, th, bones["calf" + sd], bones["foot" + sd], (feet[i] as Vector3) + _up_s * ds, hip + _fwd_s * leg + out * leg * 0.2, still)


## Skeleton units -> world metres.
func world_scale() -> float:
	return skel.global_transform.basis.get_scale().x if skel else 1.0


func _two_bone(sk: Skeleton3D, ua: int, la: int, ha: int, target: Vector3, pole: Vector3, w: float) -> void:
	var gu := sk.get_bone_global_pose(ua)
	var gl := sk.get_bone_global_pose(la)
	# the feet of these rigs are IK controls parented to the root, not to the shin: carry the
	# foot along with the shin (rest offset) so the leg can't stretch towards the old foot spot
	var loose := sk.get_bone_parent(ha) != la
	var end_rel := Transform3D()
	if loose:
		end_rel = sk.get_bone_global_rest(la).affine_inverse() * sk.get_bone_global_rest(ha)
		sk.set_bone_global_pose(ha, gl * end_rel)
	var gh := sk.get_bone_global_pose(ha)
	var a := gu.origin
	var b := gl.origin
	var c := gh.origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	if l1 < 0.000001 or l2 < 0.000001:
		return
	var t := c.lerp(target, w)
	var d := clampf(a.distance_to(t), l1 * 0.01, (l1 + l2) * 0.998)
	var dir := (t - a).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pd := pole - a
	pd = pd - dir * pd.dot(dir)
	if pd.length() < 0.0000001:
		pd = -_up_s - dir * (-_up_s).dot(dir)
	pd = pd.normalized()
	var elbow := a + (dir * cos_a + pd * sqrt(maxf(0.0, 1.0 - cos_a * cos_a))) * l1
	gu.basis = Basis(_arc(b - a, elbow - a)) * gu.basis
	sk.set_bone_global_pose(ua, gu)
	gl = sk.get_bone_global_pose(la)
	var hand_now := (gl * end_rel).origin if loose else sk.get_bone_global_pose(ha).origin
	gl.basis = Basis(_arc(hand_now - gl.origin, t - gl.origin)) * gl.basis
	sk.set_bone_global_pose(la, gl)
	if loose:
		sk.set_bone_global_pose(ha, gl * end_rel)


static func _arc(u: Vector3, v: Vector3) -> Quaternion:
	if u.length() < 1e-9 or v.length() < 1e-9:
		return Quaternion()
	var un := u.normalized()
	var vn := v.normalized()
	if un.dot(vn) > 0.99999:
		return Quaternion()
	if un.dot(vn) < -0.9999:
		var ax := un.cross(Vector3.UP)
		if ax.length() < 0.001:
			ax = un.cross(Vector3.RIGHT)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(un, vn)


# ======================================================================== ragdoll
const RAG := [
	["pelvis", "spine_03", 0.13, 12.0, ""],
	["spine_03", "Head", 0.15, 10.0, "pelvis"],
	["Head", "", 0.2, 5.0, "spine_03"],
	["upperarm_l", "lowerarm_l", 0.05, 2.0, "spine_03"],
	["lowerarm_l", "hand_l", 0.045, 1.5, "upperarm_l"],
	["upperarm_r", "lowerarm_r", 0.05, 2.0, "spine_03"],
	["lowerarm_r", "hand_r", 0.045, 1.5, "upperarm_r"],
	["thigh_l", "calf_l", 0.07, 4.0, "pelvis"],
	["calf_l", "foot_l", 0.06, 3.0, "thigh_l"],
	["thigh_r", "calf_r", 0.07, 4.0, "pelvis"],
	["calf_r", "foot_r", 0.06, 3.0, "thigh_r"],
]


func start_ragdoll(base_velocity: Vector3, impulse: Vector3) -> void:
	if ragdolling or skel == null:
		return
	ragdolling = true
	_blend_t = 1.0
	if skel:
		skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE   # the ragdoll drives it every picture
	if is_animal:
		# animals take a tumble with their own animation
		if anim and _names.has("Death"):
			anim.play(_names["Death"])
			_cur = _names["Death"]
		return
	if poser:
		poser.active = true
	var holder := get_tree().current_scene
	var sx := skel.global_transform
	var map := {}
	for r in RAG:
		var bn: String = r[0]
		if not bones.has(bn):
			continue
		var gp: Transform3D = (sx * skel.get_bone_global_pose(bones[bn])).orthonormalized()
		var rb := RigidBody3D.new()
		rb.mass = r[3]
		rb.collision_layer = LAYER_RAGDOLL
		rb.collision_mask = LAYER_WORLD | LAYER_VEHICLE
		rb.continuous_cd = true
		rb.angular_damp = 1.5
		rb.linear_damp = 0.1
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.12
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var rad: float = float(r[2])   # world metres (the bodies live in world space)
		var end_b: String = r[1]
		if end_b != "" and bones.has(end_b):
			var ep: Vector3 = (sx * skel.get_bone_global_pose(bones[end_b])).origin
			var len := gp.origin.distance_to(ep)
			var cap := CapsuleShape3D.new()
			cap.radius = minf(rad, len * 0.45)
			cap.height = maxf(len, cap.radius * 2.0 + 0.01)
			cs.shape = cap
			var mid_local := gp.affine_inverse() * ((gp.origin + ep) * 0.5)
			var dir_local := (gp.basis.inverse() * (ep - gp.origin)).normalized()
			cs.transform = Transform3D(Basis(_arc(Vector3.UP, dir_local)), mid_local)
		else:
			var sp := SphereShape3D.new()
			sp.radius = rad
			cs.shape = sp
			cs.position = gp.basis.inverse() * (Vector3.UP * rad * 0.8)
		rb.add_child(cs)
		holder.add_child(rb)
		rb.global_transform = gp
		rb.linear_velocity = base_velocity + impulse / 30.0 * randf_range(0.8, 1.2)
		rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		map[bn] = rb
		_rd.append({"bone": bones[bn], "body": rb})
	for r in RAG:
		var pb: String = r[4]
		if pb == "" or not map.has(r[0]) or not map.has(pb):
			continue
		var j := ConeTwistJoint3D.new()
		holder.add_child(j)
		j.global_transform = (map[r[0]] as Node3D).global_transform
		j.node_a = (map[pb] as Node).get_path()
		j.node_b = (map[r[0]] as Node).get_path()
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, 0.8 if r[0] == "Head" else 1.2)
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.5)
		_rd_joints.append(j)
	if map.has("pelvis"):
		(map["pelvis"] as RigidBody3D).apply_central_impulse(impulse * 0.6)
	if map.has("Head"):
		(map["Head"] as RigidBody3D).apply_central_impulse(impulse * 0.2)


func _drive_from_ragdoll(sk: Skeleton3D) -> void:
	var inv := sk.global_transform.affine_inverse()
	for e in _rd:
		if is_instance_valid(e.body):
			var t := inv * (e.body as RigidBody3D).global_transform
			sk.set_bone_global_pose(e.bone, Transform3D(t.basis.orthonormalized(), t.origin))


func ragdoll_center() -> Vector3:
	for e in _rd:
		if is_instance_valid(e.body) and e.bone == bones.get("pelvis", -1):
			return (e.body as RigidBody3D).global_position
	return global_position + Vector3(0, 0.5, 0)


func ragdoll_speed() -> float:
	for e in _rd:
		if is_instance_valid(e.body) and e.bone == bones.get("pelvis", -1):
			return (e.body as RigidBody3D).linear_velocity.length()
	return 0.0


func stop_ragdoll() -> void:
	if not ragdolling:
		return
	_blend_from.clear()
	if skel and not is_animal:
		var inv := skel.global_transform.affine_inverse()
		for e in _rd:
			if is_instance_valid(e.body):
				var t := inv * (e.body as RigidBody3D).global_transform
				_blend_from[e.bone] = Transform3D(t.basis.orthonormalized(), t.origin)
	_clear_ragdoll()
	ragdolling = false
	if anim and anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		set_stepped(true)
	_cur = ""
	_play("Idle")
	if not is_animal:
		_blend_t = 0.0
		if poser:
			poser.active = true


func _clear_ragdoll() -> void:
	for j in _rd_joints:
		if is_instance_valid(j):
			j.queue_free()
	for e in _rd:
		if is_instance_valid(e.body):
			(e.body as Node).queue_free()
	_rd_joints.clear()
	_rd.clear()


func _exit_tree() -> void:
	_clear_ragdoll()
