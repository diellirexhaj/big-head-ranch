class_name LandCtl
extends Node3D
## Land seat: the one node in the world (World/LandCtl, the same path on every PC).
## - Draws the wild land cheaply: every standing tree of every parcel in a few MultiMeshes (one per model),
##   rocks, bushes, stumps and logs the same way; the forest wall beyond. A felled tree is hidden in its
##   MultiMesh by a zero-size transform - nothing is rebuilt and nothing runs while nobody chops.
## - Only the tree being chopped (or falling) is a node of its own; it shakes, gets a notch, falls the way
##   it leans, lands with a thump and a puff of snow and turns into logs and a stump.
## - The axe: E at a tree (hold E to keep chopping). The swing is local at once; at the moment the blade
##   bites, chips fly, the tree shakes, snow drops off the branches, the camera nudges, and the blow goes to
##   the host, who counts it and tells everyone (friends chopping one tree add up).
## - Trunk colliders only round the local player inside the wild land (a small pool).
## - The fence: built from the ranch outline; when a parcel is claimed the new posts appear one after another.

static var inst: LandCtl = null

const SWING_T := 0.85        # one swing of the axe
const IMPACT_T := 0.43       # the blade bites this long after the swing starts
const AXE_KEEP := 2.6        # the axe stays in the hand this long after the last swing
const SPOTS := 4             # interaction points round the local player
const COLLIDERS := 14
const FALL_T := 1.9          # seconds from the crack to the thump
const ACTIVE_FORGET := 25.0  # a half-chopped tree goes back into its MultiMesh after this long without blows
const GROUND := Color("#c9bfae")   # trodden ranch snow (MapBuilder.ground_color inside the ranch)

var _tree_mm: Dictionary = {}     # uid -> [MultiMesh, index, Transform3D]
var _trunk_mm: Dictionary = {}    # uid -> [MultiMesh, index, Transform3D] (the bare trunk under the crown)
var _rock_mm: Dictionary = {}     # uid -> [MultiMesh, index, Transform3D]
var _bush_mm: Array = []          # parcel -> Array of [MultiMesh, index, Transform3D]
var _stumps: MultiMeshInstance3D
var _logs: MultiMeshInstance3D
var _known: Array = []            # last phases this PC has drawn
var _known_claimed: Array = []
var _active: Dictionary = {}      # uid -> {"n": Node3D, "t": float (time of the last blow), "fall": bool, "by": Vector2}
var _falling: Dictionary = {}     # uid -> true while the fall animation runs (no logs / stump drawn yet)
var _spots: Array = []
var _cols: Array = []             # pool of StaticBody3D with a cylinder
var _fence: Node3D = null
var _ground: Node3D = null
var _signs: Dictionary = {}       # parcel -> Label3D
var _sign_nodes: Dictionary = {}  # parcel -> Node3D
var _sign_xf: Dictionary = {}     # parcel -> Transform3D of its sign
var _boards: MultiMeshInstance3D = null
var _t := 0.0
var _born := 0.0
var _audio: Array = []
var _streams: Dictionary = {}

# the local player's swing
var _swing_t := -1.0
var _swing_uid := -1
var _swing_hit := false
var _axe_until: Dictionary = {}   # peer -> time the axe goes away
var _blows: Dictionary = {}       # uid -> blows seen (for the notch), all PCs
var _cam_hidden: Dictionary = {}  # uid -> true: wild trees this PC does not draw because its camera is in them
var _cam_t := 0.0
var _split: Dictionary = {}       # uid -> Node3D: a rock in two halves (half its blows taken)
var _last_seq := -1               # LandExt.seq this PC drew last


func _ready() -> void:
	inst = self
	_born = Time.get_ticks_msec() / 1000.0
	_hide_generic_forest()
	_build_static()
	_build_fence(false)
	_build_ground()
	_build_signs()
	for k in SPOTS:
		var s := Spot.new()
		s.ctl = self
		s.name = "LandSpot%d" % k
		add_child(s)
		s.add_to_group("interactable")
		s.position = Vector3(0, -500, 0)
		_spots.append(s)
	for k in COLLIDERS:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.35
		cyl.height = 4.0
		cs.shape = cyl
		cs.disabled = true
		sb.add_child(cs)
		add_child(sb)
		sb.position = Vector3(0, -500, 0)
		_cols.append(sb)
	for k in 6:
		var ap := AudioStreamPlayer3D.new()
		ap.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		ap.max_distance = 70.0
		ap.unit_size = 6.0
		add_child(ap)
		_audio.append(ap)
	Game.ext_changed.connect(_on_ext)
	Game.state_loaded.connect(_refresh.bind(false))
	Net.peer_left.connect(func(id: int) -> void:
		if multiplayer.is_server():
			LandExt.forget(id))
	_refresh(false)


func _exit_tree() -> void:
	if inst == self:
		inst = null


# ------------------------------------------------------------------ static drawing
## Generic forest and ground clutter that the map scattered into the wild land: hidden (the parcels have
## their own trees). Done once, the same on every PC.
func _hide_generic_forest() -> void:
	var w := get_parent()
	var d := w.get_node_or_null("Dressing") if w else null
	if d == null:
		return
	var hidden := 0
	for c in d.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			var mm := mmi.multimesh
			var ab := mmi.global_transform * mm.get_aabb()
			var box := Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)
			var hit := false
			for i in LandPlan.count():
				if LandPlan.rect(i).grow(1.0).intersects(box):
					hit = true
			if not hit:
				continue
			for k in mm.instance_count:
				var xf := mm.get_instance_transform(k)
				var o := mmi.global_transform * xf.origin
				if LandPlan.in_any(Vector2(o.x, o.z), 1.0):
					mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
					hidden += 1
		elif c is StaticBody3D and String(c.name).begins_with("ForestColliders"):
			for cs in c.get_children():
				var s3 := cs as CollisionShape3D
				if s3 != null and LandPlan.in_any(Vector2(s3.global_position.x, s3.global_position.z), 1.0):
					s3.disabled = true
	print("[land] hid %d scattered forest things inside the wild land" % hidden)


func _mm_node(mesh: Mesh, count: int, vis: float, shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if vis > 0.0:
		mmi.visibility_range_end = vis * Settings.view_scale()
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _build_static() -> void:
	# The whole wild wood in a handful of MultiMeshes: pine crowns (one), pine trunks (one), birches (one),
	# rocks (one); the forest wall beyond the parcels shares the pine ones (it never falls).
	var pines: Array = []
	var others: Dictionary = {}   # model path -> items (birches, rocks)
	for i in LandPlan.count():
		for it: Dictionary in LandPlan.items(i):
			if LandFx.is_pine(it):
				pines.append(it)
			else:
				var path := LandFx.model_path(it)
				if not others.has(path):
					others[path] = []
				others[path].append(it)
	var wall: Array = []
	for k in LandPlan.wall_trees().size():
		var t: Array = LandPlan.wall_trees()[k]
		var cls := 0 if float(t[1]) < 0.9 else (1 if float(t[1]) < 1.15 else 2)
		var sz: Array = LandPlan.SIZES[cls]
		var p: Vector2 = t[0]
		wall.append({"uid": -1 - k, "kind": "tree", "tk": 0, "cls": cls, "pos": p, "sc": lerpf(float(sz[0]), float(sz[1]), fposmod(p.x * 0.37 + p.y * 0.61, 1.0)),
			"yaw": p.x * 1.7 + p.y, "lean": Vector2(0, 1)})
	var all_pines := pines + wall
	var cmi := _mm_node(LandFx.pine_crown(), all_pines.size(), 700.0)
	cmi.name = "LandCrowns"
	var tmi := _mm_node(LandFx.trunk_mesh(), all_pines.size(), 260.0, false)
	tmi.name = "LandTrunks"
	tmi.material_override = LandFx.trunk_mat()
	for k in all_pines.size():
		var it: Dictionary = all_pines[k]
		var cx := LandFx.tree_xf(it)
		var tx := LandFx.trunk_xf(it)
		cmi.multimesh.set_instance_transform(k, cx)
		tmi.multimesh.set_instance_transform(k, tx)
		if int(it.uid) >= 0:
			_tree_mm[int(it.uid)] = [cmi.multimesh, k, cx]
			_trunk_mm[int(it.uid)] = [tmi.multimesh, k, tx]
	for path: String in others:
		var its: Array = others[path]
		var parts := MapDressing.parts(path, 1.0)
		if parts.is_empty():
			continue
		var pt: Array = parts[0]
		var rocky := path.contains("Rock")
		var mmi := _mm_node(pt[0], its.size(), 300.0 if rocky else 700.0, not rocky)
		mmi.name = "LandRocks" if rocky else "LandBirches"
		for k in its.size():
			var it: Dictionary = its[k]
			var xf: Transform3D = (LandFx.rock_xf(it) if rocky else LandFx.tree_xf(it)) * (pt[1] as Transform3D)
			mmi.multimesh.set_instance_transform(k, xf)
			if rocky:
				_rock_mm[int(it.uid)] = [mmi.multimesh, k, xf]
			else:
				_tree_mm[int(it.uid)] = [mmi.multimesh, k, xf]
	# bushes
	var bush_by: Dictionary = {}
	for i in LandPlan.count():
		_bush_mm.append([])
		for b: Array in LandPlan.bushes(i):
			var path := String(LandPlan.BUSHES[int(b[1])][0])
			if not bush_by.has(path):
				bush_by[path] = []
			bush_by[path].append([i, b])
	for path: String in bush_by:
		var rows: Array = bush_by[path]
		var parts := MapDressing.parts(path, 1.0)
		if parts.is_empty():
			continue
		var pt: Array = parts[0]
		var mmi := _mm_node(pt[0], rows.size(), 220.0, false)
		mmi.name = "LandBushes"
		for k in rows.size():
			var i: int = rows[k][0]
			var b: Array = rows[k][1]
			var p: Vector2 = b[0]
			var s := float(LandPlan.BUSHES[int(b[1])][1]) * float(b[2])
			var xf := Transform3D(Basis(Vector3.UP, float(b[3])).scaled(Vector3.ONE * s), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.05, p.y)) * (pt[1] as Transform3D)
			mmi.multimesh.set_instance_transform(k, xf)
			(_bush_mm[i] as Array).append([mmi.multimesh, k, xf])
	# stumps and logs: rebuilt when something is felled or taken (rare)
	_stumps = _mm_node(LandFx.stump_mesh(), 0, 240.0)
	_stumps.name = "LandStumps"
	_stumps.material_override = Props.vc_mat(0.1)
	_logs = _mm_node(LandFx.log_mesh(), 0, 240.0)
	_logs.name = "LandLogs"
	_logs.material_override = Props.vc_mat(0.25)
	print("[land] wild land: %d parcels, %d trees, %d rocks, %d wall trees" % [LandPlan.count(), _tree_mm.size(), _rock_mm.size(), LandPlan.wall_trees().size()])


func _show_tree(uid: int, on: bool) -> void:
	for e: Array in [_tree_mm.get(uid, []), _trunk_mm.get(uid, [])]:
		if e.is_empty():
			continue
		var xf: Transform3D = e[2]
		(e[0] as MultiMesh).set_instance_transform(int(e[1]), xf if on else Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))


func _show_rock(uid: int, on: bool) -> void:
	var e: Array = _rock_mm.get(uid, [])
	if e.is_empty():
		return
	var xf: Transform3D = e[2]
	(e[0] as MultiMesh).set_instance_transform(int(e[1]), xf if on else Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))


func _show_bushes(i: int, on: bool) -> void:
	for e: Array in _bush_mm[i]:
		var xf: Transform3D = e[2]
		(e[0] as MultiMesh).set_instance_transform(int(e[1]), xf if on else Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))


## The logs of a felled tree: a tidy pile beside its stump (the tree falls, lands in a puff of snow and is
## cut up there). Array of Transform3D for the log MultiMesh (unit log: 1 m long along +X, radius 1).
static func log_xfs(it: Dictionary) -> Array:
	var out: Array = []
	var lean := LandExt.fall_dir(int(it.uid))
	var rl := LandFx.log_r(it)
	var ln := LandFx.log_len(it)
	var n := int(it.wood)
	var c := LandFx.pile_spot(it)
	var across := Vector2(-lean.y, lean.x)
	var yaw := atan2(-lean.y, lean.x)    # the logs lie along the fall line
	var rows: Array = [n] if n <= 2 else ([2, 1] if n == 3 else [3, n - 3])
	var k := 0
	for row in rows.size():
		var cnt: int = rows[row]
		for j in cnt:
			var off := (float(j) - float(cnt - 1) * 0.5) * rl * 2.05
			var p := c + across * off + lean * (0.06 if (k % 2) == 0 else -0.05)
			var y := MapBuilder.height(c.x, c.y) + rl * 0.92 + float(row) * rl * 1.75
			var b := Basis(Vector3.UP, yaw + (0.05 if k % 2 else -0.04)) * Basis.from_scale(Vector3(ln * (0.96 + 0.04 * float(k % 3)), rl, rl))
			out.append(Transform3D(b, Vector3(p.x, y, p.y)))
			k += 1
	return out


func _rebuild_stumps_logs() -> void:
	var sx: Array = []
	var lx: Array = []
	for i in LandPlan.count():
		var its := LandPlan.items(i)
		for it: Dictionary in its:
			if it.kind != "tree":
				continue
			var uid := int(it.uid)
			if _falling.has(uid):
				continue
			var ph := LandExt.phase(uid)
			if ph == LandExt.FALLEN or ph == LandExt.NO_LOGS:
				var p: Vector2 = it.pos
				var r := LandFx.trunk_r(it)
				sx.append(Transform3D(Basis(Vector3.UP, float(it.yaw)).scaled(Vector3(r, 0.42, r)), Vector3(p.x, MapBuilder.height(p.x, p.y) - 0.04, p.y)))
			if ph == LandExt.FALLEN or ph == LandExt.NO_STUMP:
				lx.append_array(log_xfs(it))
	_fill(_stumps.multimesh, sx)
	_fill(_logs.multimesh, lx)


func _fill(mm: MultiMesh, xfs: Array) -> void:
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])


# ------------------------------------------------------------------ state -> picture
func _on_ext(seat: String) -> void:
	if seat == "land":
		_refresh(true)


## Bring the picture in line with LandExt.phases. animate = play falls / pops for a few fresh changes.
func _refresh(animate: bool) -> void:
	var changes: Array = []
	if _known.size() != LandExt.phases.size():
		_known = []
		for i in LandExt.phases.size():
			_known.append(LandExt.STANDING.repeat(String(LandExt.phases[i]).length()))
		animate = false
	for i in LandExt.phases.size():
		var now := String(LandExt.phases[i])
		var was := String(_known[i])
		if now == was:
			continue
		for k in now.length():
			var w := was[k] if k < was.length() else LandExt.STANDING
			if now[k] != w:
				changes.append([i * 100 + k, w, now[k]])
		_known[i] = now
	# only changes that follow on from what this PC already showed are played (a fall, a pop); a late join,
	# a loaded save or a big jump is simply drawn as it is
	var step := LandExt.seq - _last_seq
	if changes.size() > 8 or step < 1 or step > 4 or _last_seq < 0 or Time.get_ticks_msec() / 1000.0 - _born < 1.5:
		animate = false
	_last_seq = LandExt.seq
	for c: Array in changes:
		var uid: int = c[0]
		var it := LandPlan.item(uid)
		var was: String = c[1]
		var now: String = c[2]
		if it.kind == "rock":
			if animate and now == LandExt.GONE and was != LandExt.GONE:
				_rock_break(it)
			elif now == LandExt.GONE and _split.has(uid):
				if is_instance_valid(_split[uid]):
					(_split[uid] as Node).queue_free()
				_split.erase(uid)
			if not _split.has(uid):
				_show_rock(uid, now != LandExt.GONE)
			continue
		var standing := now == LandExt.STANDING
		if standing:
			_show_tree(uid, true)
			_drop_active(uid)
			continue
		if was == LandExt.STANDING:
			if animate:
				_fall(it)
			else:
				_show_tree(uid, false)
				_drop_active(uid)
		elif animate:
			var stump_was := was == LandExt.FALLEN or was == LandExt.NO_LOGS
			var stump_now := now == LandExt.FALLEN or now == LandExt.NO_LOGS
			var logs_was := was == LandExt.FALLEN or was == LandExt.NO_STUMP
			var logs_now := now == LandExt.FALLEN or now == LandExt.NO_STUMP
			if stump_was and not stump_now:
				_stump_pop(it)
			if logs_was and not logs_now:
				_logs_pop(it)
	if not changes.is_empty():
		_rebuild_stumps_logs()
	# rocks half broken (a friend joining late, a loaded save) lie in two halves
	for huid: int in LandExt.hits:
		var rit := LandPlan.item(huid)
		if not rit.is_empty() and rit.kind == "rock" and LandExt.phase(huid) == LandExt.STANDING and int(LandExt.hits[huid]) >= (int(rit.hp) + 1) / 2:
			_split_rock(rit)
	# claimed parcels
	var cl := LandExt.claimed()
	if _known_claimed.size() != cl.size():
		_known_claimed = []
		for i in cl.size():
			_known_claimed.append(false)
	var grew := false
	var moved := _fence == null
	for i in cl.size():
		if bool(cl[i]) != bool(_known_claimed[i]):
			grew = grew or bool(cl[i])
			moved = true
			_known_claimed[i] = cl[i]
			_show_bushes(i, not bool(cl[i]))
	if moved:   # the fence and the ground only change when the ranch outline does
		_build_fence(animate and grew)
		_build_ground()
	_update_signs()


# ------------------------------------------------------------------ the tree in work
func _active_tree(it: Dictionary) -> Dictionary:
	var uid := int(it.uid)
	if _active.has(uid) and is_instance_valid((_active[uid] as Dictionary).n):
		return _active[uid]
	var n := LandFx.make_tree(it, self)
	_show_tree(uid, false)
	var e := {"n": n, "t": Time.get_ticks_msec() / 1000.0, "fall": false, "by": Vector2.ZERO}
	_active[uid] = e
	return e


func _drop_active(uid: int) -> void:
	if _active.has(uid):
		var n: Node3D = (_active[uid] as Dictionary).n
		if is_instance_valid(n):
			n.queue_free()
		_active.erase(uid)


## A blow lands (on every PC): shake, notch, chips, snow, sound.
func blow_fx(uid: int, by_pos: Vector3, n: int, hp: int) -> void:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return
	_blows[uid] = n
	var kind := LandExt.blow_kind(uid)
	var p: Vector2 = it.pos
	var base := Vector3(p.x, MapBuilder.height(p.x, p.y), p.y)
	var to_by := Vector3(by_pos.x - p.x, 0, by_pos.z - p.y)
	if to_by.length() < 0.05:
		to_by = Vector3(-(it.lean as Vector2).x, 0, -(it.lean as Vector2).y)
	to_by = to_by.normalized()
	var r := LandFx.trunk_r(it)
	match kind:
		"rock":
			var top := base + Vector3(0, LandFx.rock_top(it), 0) + to_by * r * 0.4
			LandFx.sparks(self, top, to_by)
			LandFx.chips(self, top, to_by, LandFx.ROCK_DUST, 10)
			_play("rock", base, 0.0, randf_range(0.92, 1.08))
			if n >= (hp + 1) / 2:
				if not _split.has(int(it.uid)):
					_play("crack", top, -4.0, 1.7)
				_split_rock(it)
			_wobble_rock(it)
		"stump":
			# the spade bites in beside the stump: earth and snow fly
			var at := base + to_by * (r * 1.4 + 0.15) + Vector3(0, 0.1, 0)
			LandFx.chips(self, at, to_by + Vector3(0, 0.6, 0), LandFx.DIRT, 14)
			LandFx.chips(self, at, to_by, LandFx.SNOW, 8)
			_play("dig", at, -1.0, randf_range(0.9, 1.05))
		_:
			var e := _active_tree(it)
			e.t = Time.get_ticks_msec() / 1000.0
			e.by = Vector2(to_by.x, to_by.z)
			var tree: Node3D = e.n
			LandFx.set_notch(tree, it, float(n) / float(maxi(hp, 1)), Vector2(to_by.x, to_by.z))
			LandFx.chips(self, base + Vector3(0, 0.95, 0) + to_by * r, to_by)
			var h := LandFx.tree_height(it)
			LandFx.snow_off(self, base + Vector3(0, h * 0.62, 0), 0.4 + 0.3 * float(n) / float(maxi(hp, 1)), 10 + n * 3)
			_play("chop", base + Vector3(0, 0.8, 0), 0.0, randf_range(0.94, 1.06) * (1.08 - 0.04 * float(n)))
			# the whole tree shivers: a quick sway away from the blow, springing back
			var body := tree.get_node("Body") as Node3D
			var axis := Vector3(to_by.z, 0, -to_by.x).normalized()
			var amt := 0.035 + 0.02 * float(n) / float(maxi(hp, 1))
			var tw := tree.create_tween()
			tw.tween_property(tree, "basis", Basis(axis, -amt), 0.06).set_trans(Tween.TRANS_SINE)
			tw.tween_property(tree, "basis", Basis(axis, amt * 0.6), 0.12).set_trans(Tween.TRANS_SINE)
			tw.tween_property(tree, "basis", Basis(axis, -amt * 0.25), 0.14).set_trans(Tween.TRANS_SINE)
			tw.tween_property(tree, "basis", Basis(), 0.18).set_trans(Tween.TRANS_SINE)
			if body:
				pass


func _wobble_rock(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	LandFx.puff(self, Vector3(p.x, MapBuilder.height(p.x, p.y) + 0.3, p.y), LandFx.ROCK_DUST, 0.5, 6)


## The tree goes: crack, a slow lean that speeds up, the thump, snow everywhere, logs and a stump.
func _fall(it: Dictionary) -> void:
	var uid := int(it.uid)
	var e := _active_tree(it)
	if bool(e.fall):
		return
	e.fall = true
	_falling[uid] = true
	var lean := LandExt.fall_dir(uid)
	print("[land] tree %d falls towards (%.2f, %.2f)" % [uid, lean.x, lean.y])
	var tree: Node3D = e.n
	LandFx.set_notch(tree, it, 1.0, e.by if (e.by as Vector2).length() > 0.1 else -lean)
	var axis := Vector3(lean.y, 0, -lean.x).normalized()
	var p: Vector2 = it.pos
	var base := Vector3(p.x, MapBuilder.height(p.x, p.y), p.y)
	var h := LandFx.tree_height(it)
	_play("crack", base + Vector3(0, 1.0, 0), 2.0, randf_range(0.95, 1.05))
	LandFx.call_out(self, base + Vector3(0, h * 0.7 + 0.6, 0), "Timber!")
	LandFx.snow_off(self, base + Vector3(0, h * 0.7, 0), 1.0, 26)
	var tw := tree.create_tween()
	tw.tween_property(tree, "basis", Basis(axis, 0.06), 0.35).set_trans(Tween.TRANS_SINE)       # creaks over
	tw.tween_property(tree, "basis", Basis(axis, PI * 0.5 - 0.03), FALL_T - 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_landed.bind(uid))
	tw.tween_property(tree, "basis", Basis(axis, PI * 0.5 - 0.11), 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)   # bounce
	tw.tween_property(tree, "basis", Basis(axis, PI * 0.5 - 0.02), 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# it breaks up at once: the branches drop away into puffs of needles and snow, the trunk is cut into the
	# log pile beside the stump - within a second nothing lies inside other trees
	tw.tween_callback(_break_up.bind(uid))
	var crown := tree.get_node_or_null("Body/Crown") as Node3D
	if crown != null:
		tw.tween_property(crown, "scale", crown.scale * 0.04, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(tree, "scale", Vector3(0.05, 0.05, 0.05), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(_fall_done.bind(uid))
	_play("creak", base + Vector3(0, h * 0.5, 0), -2.0, 1.0, 0.25)


func _landed(uid: int) -> void:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return
	var lean := LandExt.fall_dir(uid)
	var h := LandFx.tree_height(it)
	var p: Vector2 = it.pos
	for k in 4:
		var q := p + lean * h * (0.3 + 0.2 * k)
		LandFx.puff(self, Vector3(q.x, MapBuilder.height(q.x, q.y) + 0.2, q.y), LandFx.SNOW, 1.0 + 0.3 * k, 14)
	var mid := p + lean * h * 0.55
	var at := Vector3(mid.x, MapBuilder.height(mid.x, mid.y), mid.y)
	_play("thump", at, 3.0, randf_range(0.9, 1.0))
	# the ground shakes for whoever stands near; a friend under it goes flying (owner of his own body)
	var me := _local()
	if me != null:
		var d := Vector2(me.global_position.x, me.global_position.z)
		var off := _seg_dist(d, p + lean * 1.0, p + lean * h * 0.95)
		var near := Vector2(me.global_position.x, me.global_position.z).distance_to(mid)
		if near < 22.0:
			me.shake(clampf(0.16 * (1.0 - near / 22.0), 0.02, 0.14))
		if off < 0.9 and me.state == "walk" and me.has_method("start_ragdoll_local"):
			me.start_ragdoll_local(Vector3(lean.x, 0.3, lean.y) * 3.0, Vector3(-lean.y, 1.2, lean.x) * 40.0)
			Events.toast.emit("Watch out! A tree falls into the clearest gap - stand beside it, not in front.")


## Right after the thump: needles and snow burst from the crown, the log pile appears beside the stump.
func _break_up(uid: int) -> void:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return
	var lean := LandExt.fall_dir(uid)
	var h := LandFx.tree_height(it)
	var p: Vector2 = it.pos
	for k in 3:
		var q := p + lean * h * (0.45 + 0.17 * k)
		var y := MapBuilder.height(q.x, q.y) + 0.6
		Burst.spawn(self, Vector3(q.x, y, q.y), Color("#3f8f86"), 10, 3.0, 0.22, 0.7, -9.0, 0.0)
		LandFx.puff(self, Vector3(q.x, y, q.y), LandFx.SNOW, 0.9, 10)
	_falling.erase(uid)
	_rebuild_stumps_logs()
	_play("logs", Vector3(p.x, MapBuilder.height(p.x, p.y) + 0.4, p.y), 0.0, 0.9)


func _fall_done(uid: int) -> void:
	_falling.erase(uid)
	_drop_active(uid)
	_rebuild_stumps_logs()


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _stump_pop(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	var base := Vector3(p.x, MapBuilder.height(p.x, p.y), p.y)
	var r := LandFx.trunk_r(it)
	var mi := MeshInstance3D.new()
	mi.mesh = LandFx.stump_mesh()
	mi.material_override = Props.vc_mat(0.35)
	add_child(mi)
	mi.global_transform = Transform3D(Basis().scaled(Vector3(r, 0.42, r)), base)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", base + Vector3(0, 0.7, 0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mi, "rotation", Vector3(0.9, 0.4, 0.3), 0.35)
	tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	LandFx.puff(self, base + Vector3(0, 0.2, 0), LandFx.DIRT, 0.8, 18)
	LandFx.puff(self, base + Vector3(0, 0.3, 0), LandFx.SNOW, 0.7, 10)
	_play("pop", base, 0.0, 0.8)


func _logs_pop(it: Dictionary) -> void:
	var xfs := log_xfs(it)
	for xf: Transform3D in xfs:
		LandFx.puff(self, xf.origin, LandFx.SNOW, 0.5, 6)
	if not xfs.is_empty():
		_play("logs", (xfs[0] as Transform3D).origin, 0.0, 1.0)


func _rock_break(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	var base := Vector3(p.x, MapBuilder.height(p.x, p.y) + 0.4, p.y)
	_split_rock(it)
	var n: Node3D = _split.get(int(it.uid))
	_split.erase(int(it.uid))
	if n != null and is_instance_valid(n):
		# the two halves tumble apart and crumble into stones
		for k in n.get_child_count():
			var half := n.get_child(k) as Node3D
			var away := (half.position * Vector3(1, 0, 1)).normalized()
			var tw := half.create_tween()
			tw.tween_property(half, "position", half.position + away * 0.7 + Vector3(0, -0.15, 0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(half, "rotation", half.rotation + Vector3(away.z * 0.6, 0.3, -away.x * 0.6), 0.35)
			tw.tween_property(half, "scale", half.scale * 0.05, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		get_tree().create_timer(0.8).timeout.connect(n.queue_free)
	LandFx.sparks(self, base + Vector3(0, 0.3, 0), Vector3.UP)
	Burst.spawn(self, base, Color("#8f939a"), 22, 5.0, 0.22, 0.9, -16.0, 0.0)
	LandFx.puff(self, base, LandFx.ROCK_DUST, 1.1, 18)
	_play("rock_break", base, 2.0, 0.9)
	_play("crack", base, -2.0, 1.9)


## A rock that has taken half its blows lies in two halves with a gap between them (on every PC; a friend
## who joins late sees it from the blows in the state).
func _split_rock(it: Dictionary) -> void:
	var uid := int(it.uid)
	if _split.has(uid) and is_instance_valid(_split[uid]):
		return
	var parts := MapDressing.parts(LandFx.model_path(it), 1.0)
	if parts.is_empty():
		return
	_show_rock(uid, false)
	var xf := LandFx.rock_xf(it)
	var n := Node3D.new()
	n.name = "Split%d" % uid
	add_child(n)
	n.global_transform = Transform3D(Basis(), xf.origin)
	var side := Vector3(cos(float(it.yaw)), 0, sin(float(it.yaw)))
	for k in 2:
		var sgn := -1.0 if k == 0 else 1.0
		var half := Node3D.new()
		n.add_child(half)
		half.position = side * sgn * 0.16 * float(it.sc)
		half.rotation = Vector3(side.z * sgn * 0.12, 0.25 * sgn, -side.x * sgn * 0.12)
		half.scale = Vector3.ONE * 0.92
		var mi := MeshInstance3D.new()
		mi.mesh = parts[0][0]
		mi.transform = Transform3D(xf.basis, Vector3.ZERO) * (parts[0][1] as Transform3D) * Transform3D(Basis.from_scale(Vector3(0.62, 1.0, 1.0)), Vector3(sgn * 0.2, 0, 0))
		half.add_child(mi)
	_split[uid] = n
	var top := xf.origin + Vector3(0, LandFx.rock_top(it), 0)
	LandFx.puff(self, top, LandFx.ROCK_DUST, 0.8, 12)


# ------------------------------------------------------------------ the fence and the ground
func _build_fence(animate: bool) -> void:
	var old := _fence
	var segs := LandPlan.outline(LandExt.claimed())
	var n := Node3D.new()
	n.name = "RanchFence"
	add_child(n)
	var st := Props.vc_begin()
	var gate := Vector2.INF
	var eh := RanchSpots.ENTRANCE_HALF
	var bh := RanchSpots.BACK_GATE_HALF
	var new_posts: Array = []
	var old_segs: Array = old.get_meta("segs", []) if old != null and is_instance_valid(old) else []
	for sg: Array in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var pieces: Array = [[a, b]]
		if absf(a.x - b.x) < 0.01:
			# the entrance on the east side; the back gate where the woodland trail leaves the land
			if absf(a.x - RanchSpots.AREA.end.x) < 0.01:
				pieces = _cut(pieces, minf(a.y, b.y), maxf(a.y, b.y), -eh, eh)
			var tz := _trail_z(a.x)
			if tz != INF and tz > minf(a.y, b.y) and tz < maxf(a.y, b.y) and a.x < RanchSpots.AREA.end.x - 1.0:
				pieces = _cut(pieces, minf(a.y, b.y), maxf(a.y, b.y), tz - bh, tz + bh)
				gate = Vector2(a.x, tz)
		for pc: Array in pieces:
			var pa: Vector2 = pc[0]
			var pb: Vector2 = pc[1]
			if pa.distance_to(pb) < 0.3:
				continue
			if animate and not _seg_known(old_segs, pa, pb):
				new_posts.append([pa, pb])
				continue
			MapBuilder._rail_fence(st, n, pa, pb)
	if gate != Vector2.INF:
		_back_gate(st, n, gate)
	Props.vc_commit(st, n, 1.0, 700.0)
	n.set_meta("segs", segs)
	if gate != Vector2.INF:
		MapBuilder._sign(n, Vector3(gate.x + 4.5, 0, gate.y - bh - 2.0), "Woodland trail", PI * 0.5, 0.8, 1.8)
	if old != null and is_instance_valid(old):
		old.queue_free()
	_fence = n
	if not new_posts.is_empty():
		_animate_posts(n, new_posts)


## Was this run (or a run it lies on) already fenced before?
static func _seg_known(old: Array, a: Vector2, b: Vector2) -> bool:
	for sg: Array in old:
		var oa: Vector2 = sg[0]
		var ob: Vector2 = sg[1]
		if _seg_dist(a, oa, ob) < 0.2 and _seg_dist(b, oa, ob) < 0.2:
			return true
	return false


static func _cut(pieces: Array, lo: float, hi: float, c0: float, c1: float) -> Array:
	var out: Array = []
	for pc: Array in pieces:
		var a: Vector2 = pc[0]
		var b: Vector2 = pc[1]
		var z0 := minf(a.y, b.y)
		var z1 := maxf(a.y, b.y)
		if c1 <= z0 or c0 >= z1:
			out.append(pc)
			continue
		if c0 > z0:
			out.append([Vector2(a.x, z0), Vector2(a.x, c0)])
		if c1 < z1:
			out.append([Vector2(a.x, c1), Vector2(a.x, z1)])
	return out


## z where the woodland trail crosses the line x (INF if it does not).
static func _trail_z(x: float) -> float:
	var tr := RanchSpots.TRAIL
	for k in tr.size() - 1:
		var a: Vector2 = tr[k]
		var b: Vector2 = tr[k + 1]
		if (x <= a.x and x >= b.x) or (x >= a.x and x <= b.x):
			var t := (x - a.x) / (b.x - a.x) if absf(b.x - a.x) > 0.001 else 0.0
			return lerpf(a.y, b.y, t)
	return INF


## The back gate (two posts, a cross bar with a snowy roof, the leaf swung open), where the trail leaves.
func _back_gate(st: SurfaceTool, parent: Node3D, g: Vector2) -> void:
	var bh := RanchSpots.BACK_GATE_HALF
	var wood := RanchV2.WOOD
	for sz in [-1.0, 1.0]:
		Props.vc_box(st, Vector3(0.32, 2.9, 0.32), Transform3D(Basis(), Vector3(g.x, MapBuilder.height(g.x, g.y) + 1.45, g.y + sz * (bh + 0.1))), wood)
	var y := MapBuilder.height(g.x, g.y)
	Props.vc_box(st, Vector3(0.28, 0.28, bh * 2.0 + 1.0), Transform3D(Basis(), Vector3(g.x, y + 2.75, g.y)), RanchV2.WOOD_DARK)
	Props.vc_box(st, Vector3(1.1, 0.1, bh * 2.0 + 1.4), Transform3D(Basis(), Vector3(g.x, y + 3.0, g.y)), Color("#eef2f7"))
	Props.vc_box(st, Vector3(2.0, 1.0, 0.1), Transform3D(Basis(Vector3.UP, 0.5), Vector3(g.x + 0.95, y + 0.75, g.y + bh + 0.75)), wood)
	Props.collider_box(Vector3(0.4, 2.9, 0.4), Transform3D(Basis(), Vector3(g.x, y + 1.45, g.y - bh - 0.1)), parent)
	Props.collider_box(Vector3(0.4, 2.9, 0.4), Transform3D(Basis(), Vector3(g.x, y + 1.45, g.y + bh + 0.1)), parent)


## New fence runs: posts pop up one after another (with a knock each), then the rails slide in; when all
## stand, the run joins the merged fence mesh.
func _animate_posts(n: Node3D, runs: Array) -> void:
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.2, 1.3, 0.2)
	var mat := Toon.mat(Color("#8b5e3c").darkened(0.12), 1.0)
	var rail_mat := Toon.mat(Color("#8b5e3c"), 1.0)
	var holder := Node3D.new()
	holder.name = "NewFence"
	n.add_child(holder)
	var delay := 0.4
	var last := Vector3.ZERO
	for run: Array in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var posts := int(a.distance_to(b) / 2.6) + 1
		for k in posts + 1:
			var p := a.lerp(b, float(k) / float(posts))
			var y := MapBuilder.height(p.x, p.y)
			var mi := MeshInstance3D.new()
			mi.mesh = post_mesh
			mi.material_override = mat
			holder.add_child(mi)
			mi.position = Vector3(p.x, y + 0.6, p.y)
			mi.scale = Vector3(1, 0.01, 1)
			var tw := mi.create_tween()
			tw.tween_interval(delay)
			tw.tween_callback(func() -> void:
				LandFx.puff(self, Vector3(p.x, y + 0.1, p.y), LandFx.SNOW, 0.45, 6)
				_play("post", Vector3(p.x, y + 0.5, p.y), -6.0, randf_range(0.95, 1.1)))
			tw.tween_property(mi, "scale", Vector3(1, 1, 1), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			delay += 0.09
			last = Vector3(p.x, y, p.y)
		# rails: two thin beams growing along the run once its posts stand
		for ry in [0.5, 1.0]:
			var ya: float = MapBuilder.height(a.x, a.y) + ry
			var yb: float = MapBuilder.height(b.x, b.y) + ry
			var rm := BoxMesh.new()
			rm.size = Vector3(0.13, 0.13, 1.0)
			var mi := MeshInstance3D.new()
			mi.mesh = rm
			mi.material_override = rail_mat
			holder.add_child(mi)
			var from := Vector3(a.x, ya, a.y)
			var to := Vector3(b.x, yb, b.y)
			var dir := (to - from)
			var bas := Basis.looking_at(dir.normalized(), Vector3.UP)
			mi.transform = Transform3D(bas.scaled(Vector3(1, 1, 0.01)), from)
			var tw2 := mi.create_tween()
			tw2.tween_interval(delay)
			tw2.tween_method(func(f: float) -> void:
				mi.transform = Transform3D(bas.scaled(Vector3(1, 1, maxf(dir.length() * f, 0.01))), from + dir * f * 0.5), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)
		delay += 0.3
	# when everything stands: one merged mesh again (with colliders)
	var tw3 := holder.create_tween()
	tw3.tween_interval(delay + 0.8)
	tw3.tween_callback(func() -> void:
		if is_instance_valid(n) and n == _fence:
			_build_fence(false))


## Trodden ranch snow on claimed land (the old ranch already has it in the ground colours).
func _build_ground() -> void:
	if _ground != null and is_instance_valid(_ground):
		_ground.queue_free()
	_ground = Node3D.new()
	_ground.name = "LandGround"
	add_child(_ground)
	var rects := LandExt.claimed_rects()
	if rects.is_empty():
		return
	# trampled snow like the ranch yard: a warm grey-beige wash, patches of bare earth where feet and wheels
	# went, darker clods and a few muddy ruts; it fades into the snow at the outer edge
	var st := Props.vc_begin()
	var nz := MapBuilder.noise()
	var cell := 1.5
	for rc: Rect2 in rects:
		var nx := maxi(1, int(ceil(rc.size.x / cell)))
		var nzc := maxi(1, int(ceil(rc.size.y / cell)))
		for ix in nx:
			for iz in nzc:
				var x0 := rc.position.x + rc.size.x * float(ix) / nx
				var x1 := rc.position.x + rc.size.x * float(ix + 1) / nx
				var z0 := rc.position.y + rc.size.y * float(iz) / nzc
				var z1 := rc.position.y + rc.size.y * float(iz + 1) / nzc
				var q := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
				var v: Array = []
				var cols: Array = []
				for c: Vector2 in q:
					v.append(Vector3(c.x, mesh_y(c.x, c.y) + 0.05, c.y))
					cols.append(_yard_col(c, rc, nz))
				for idx in [0, 1, 2, 0, 2, 3]:   # clockwise seen from above (the side Godot draws)
					st.set_color(cols[idx])
					st.set_normal(Vector3.UP)
					st.add_vertex(v[idx])
		# clods of earth and churned snow lumps, a fixed scatter
		var rng := RandomNumberGenerator.new()
		rng.seed = int(rc.position.x * 31.0 + rc.position.y * 7.0)
		for k in int(rc.get_area() / 7.0):
			var c := Vector2(rng.randf_range(rc.position.x + 0.6, rc.end.x - 0.6), rng.randf_range(rc.position.y + 0.6, rc.end.y - 0.6))
			var sz := rng.randf_range(0.12, 0.3)
			var col := Color("#5e4635") if rng.randf() < 0.7 else Color("#e9e4da")
			Props.vc_box(st, Vector3(sz * 1.4, sz * 0.35, sz), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(c.x, mesh_y(c.x, c.y) + 0.07, c.y)), col)
	var mi := Props.vc_commit(st, _ground, 0.0, 0.0, false)
	mi.name = "ClaimedGround"


## Height of the drawn ground mesh at (x, z): the map's ground is one mesh on a 6 m grid (two triangles a
## cell), so between its corners it is flatter than MapBuilder.height(); things lying ON it use this.
static func mesh_y(x: float, z: float) -> float:
	var g := MapBuilder.GRID
	var gx := floorf((x + MapBuilder.HALF) / g)
	var gz := floorf((z + MapBuilder.HALF) / g)
	var x0 := -MapBuilder.HALF + gx * g
	var z0 := -MapBuilder.HALF + gz * g
	var u := (x - x0) / g
	var v := (z - z0) / g
	var h00 := MapBuilder.height(x0, z0) - Poi.ground_cut(x0, z0)
	var h10 := MapBuilder.height(x0 + g, z0) - Poi.ground_cut(x0 + g, z0)
	var h01 := MapBuilder.height(x0, z0 + g) - Poi.ground_cut(x0, z0 + g)
	if u + v <= 1.0:
		return h00 + u * (h10 - h00) + v * (h01 - h00)
	var h11 := MapBuilder.height(x0 + g, z0 + g) - Poi.ground_cut(x0 + g, z0 + g)
	return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


## Colour of claimed ground at c: trampled snow, bare earth patches, fading to snow at the outer edge.
static func _yard_col(c: Vector2, rc: Rect2, nz: FastNoiseLite) -> Color:
	var base := Color("#cdbfa9")
	var e := nz.get_noise_2d(c.x * 7.0 + 40.0, c.y * 7.0)
	if e > -0.04:
		base = base.lerp(Color("#8b6e53"), clampf((e + 0.04) * 3.0, 0.0, 0.85))
	var rut := absf(nz.get_noise_2d(c.x * 2.0, c.y * 2.0 + 90.0))
	if rut < 0.06:
		base = base.lerp(Color("#7d6450"), 0.45)
	# outer edges (not the side that touches the old ranch) blend into the wild snow over 1.5 m
	var edge := 99.0
	for side: Array in [[Vector2(c.x, rc.position.y - 0.5), c.y - rc.position.y], [Vector2(c.x, rc.end.y + 0.5), rc.end.y - c.y],
			[Vector2(rc.position.x - 0.5, c.y), c.x - rc.position.x], [Vector2(rc.end.x + 0.5, c.y), rc.end.x - c.x]]:
		if not LandExt.is_land((side[0] as Vector2).x, (side[0] as Vector2).y, 0.0):
			edge = minf(edge, float(side[1]))
	return MapBuilder.ground_color(c.x, c.y).lerp(base, clampf(edge / 1.5, 0.25, 1.0))


# ------------------------------------------------------------------ signs at the wild parcels
func _build_signs() -> void:
	for i in LandPlan.count():
		var rc := LandPlan.rect(i)
		# on the edge that faces the ranch, at its middle
		var c := rc.get_center()
		var a := RanchSpots.AREA
		var p := c
		var yaw := 0.0
		if rc.end.y <= a.position.y + 0.1:
			p = Vector2(c.x, rc.end.y - 1.2)
			yaw = 0.0
		elif rc.position.y >= a.end.y - 0.1:
			p = Vector2(c.x, rc.position.y + 1.2)
			yaw = PI
		else:
			p = Vector2(rc.end.x - 1.2, c.y + (6.0 if i == 7 else 0.0))
			yaw = PI * 0.5
		var n := Node3D.new()
		n.name = "LandSign%d" % i
		add_child(n)
		var y := MapBuilder.height(p.x, p.y)
		n.position = Vector3(p.x, y, p.y)
		n.rotation.y = yaw
		_sign_xf[i] = n.transform
		var l := Label3D.new()
		l.font_size = 40
		l.pixel_size = 0.0035
		l.modulate = Color("#2b3a8c")
		l.outline_size = 0
		l.width = 470.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector3(0, 1.36, 0.055)
		l.visibility_range_end = 32.0
		l.double_sided = false
		if MapBuilder._sign_font == null and ResourceLoader.exists(MapBuilder.SIGN_FONT):
			MapBuilder._sign_font = load(MapBuilder.SIGN_FONT)
		if MapBuilder._sign_font:
			l.font = MapBuilder._sign_font
		n.add_child(l)
		_signs[i] = [l]
		_sign_nodes[i] = n
	# every board in one MultiMesh (one draw call); a claimed parcel's board is hidden in it
	var st := Props.vc_begin()
	Props.vc_box(st, Vector3(1.9, 0.95, 0.07), Transform3D(Basis(), Vector3(0, 1.35, 0)), Color("#7a5236"))
	Props.vc_box(st, Vector3(1.78, 0.83, 0.09), Transform3D(Basis(), Vector3(0, 1.35, 0)), Color("#f3ead6"))
	Props.vc_box(st, Vector3(0.11, 1.0, 0.11), Transform3D(Basis(Vector3.FORWARD, 0.04), Vector3(0, 0.5, -0.06)), Color("#6b4a32"))
	_boards = _mm_node(st.commit(), LandPlan.count(), 160.0)
	_boards.name = "LandSignBoards"
	_boards.material_override = Props.vc_mat(0.6)
	for i in LandPlan.count():
		_boards.multimesh.set_instance_transform(i, _sign_xf[i])


func _update_signs() -> void:
	for i in LandPlan.count():
		if not _signs.has(i):
			continue
		var n: Node3D = _sign_nodes[i]
		var xf: Transform3D = _sign_xf[i]
		if LandExt.cleared(i):
			n.visible = false
			_boards.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
			continue
		n.visible = true
		_boards.multimesh.set_instance_transform(i, xf)
		var txt := sign_text(i)
		for l: Label3D in _signs[i]:
			if l.text != txt:
				l.text = txt


static func sign_text(i: int) -> String:
	var lf := LandExt.left(i)
	var parts: Array = []
	if int(lf.trees) > 0:
		parts.append("%d tree%s" % [lf.trees, "" if int(lf.trees) == 1 else "s"])
	if int(lf.stumps) > 0:
		parts.append("%d stump%s" % [lf.stumps, "" if int(lf.stumps) == 1 else "s"])
	if int(lf.logs) > 0:
		parts.append("%d log pile%s" % [lf.logs, "" if int(lf.logs) == 1 else "s"])
	if int(lf.rocks) > 0:
		parts.append("%d rock%s" % [lf.rocks, "" if int(lf.rocks) == 1 else "s"])
	var head := "Wild land - %s" % LandPlan.title(i)
	if not LandExt.workable(i):
		return head + "\nClear the land nearer the ranch first"
	return head + "\n" + ", ".join(PackedStringArray(parts)) + " left"


# ------------------------------------------------------------------ sounds
const SND := {
	"chop": ["res://assets/audio/kenney/impact-sounds/impactWood_heavy_%03d.ogg", 5, -2.0],
	"rock": ["res://assets/audio/kenney/impact-sounds/impactMining_%03d.ogg", 5, -2.0],
	"rock_break": ["res://assets/audio/kenney/impact-sounds/impactMining_%03d.ogg", 5, 2.0],
	"post": ["res://assets/audio/kenney/impact-sounds/impactWood_medium_%03d.ogg", 5, -4.0],
	"logs": ["res://assets/audio/kenney/impact-sounds/impactWood_light_%03d.ogg", 5, -2.0],
	"pop": ["res://assets/audio/kenney/impact-sounds/impactSoft_heavy_%03d.ogg", 5, 0.0],
	"crack": ["res://assets/audio/sfx/land_crack.wav", 0, 0.0],
	"creak": ["res://assets/audio/sfx/land_creak.wav", 0, 0.0],
	"thump": ["res://assets/audio/sfx/land_thump.wav", 0, 2.0],
	"dig": ["res://assets/audio/kenney/impact-sounds/footstep_snow_%03d.ogg", 5, 4.0],
}


func _stream(id: String) -> AudioStream:
	var row: Array = SND.get(id, [])
	if row.is_empty():
		return null
	var path := String(row[0])
	if int(row[1]) > 0:
		path = path % (randi() % int(row[1]))
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


func _play(id: String, pos: Vector3, vol: float = 0.0, pitch: float = 1.0, delay: float = 0.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(_play.bind(id, pos, vol, pitch, 0.0))
		return
	var s := _stream(id)
	if s == null:
		if id == "thump":
			_play("pop", pos, 4.0, 0.6)
		elif id == "crack":
			_play("chop", pos, 3.0, 0.7)
		return
	var best: AudioStreamPlayer3D = null
	for ap: AudioStreamPlayer3D in _audio:
		if not ap.playing:
			best = ap
			break
	if best == null:
		best = _audio[randi() % _audio.size()]
	best.stream = s
	best.global_position = pos
	best.volume_db = float((SND[id] as Array)[2]) + vol
	best.pitch_scale = pitch
	best.play()


# ------------------------------------------------------------------ players: what is near, the axe, the swing
func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func player_of(peer: int) -> Player:
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Player
		if p != null and p.peer_id == peer:
			return p
	return null


## What the player could work on: the nearest few items in reach. [{uid, what ("trunk"/"stump"/"rock"/"logs"), pos}]
func near_work(p: Player, reach: float) -> Array:
	var out: Array = []
	if p == null:
		return out
	var me := Vector2(p.global_position.x, p.global_position.z)
	var pi := -1
	for i in LandPlan.count():
		if LandPlan.rect(i).grow(reach + 2.0).has_point(me):
			pi = i
			if not LandExt.workable(i):
				continue
			for it: Dictionary in LandPlan.items(i):
				var uid := int(it.uid)
				var kind := LandExt.blow_kind(uid)
				var pos: Vector2 = it.pos
				if kind != "" and not _falling.has(uid):
					var d := pos.distance_to(me)
					if d <= reach:
						out.append({"uid": uid, "what": kind, "pos": pos, "d": d})
				var ph := LandExt.phase(uid)
				if it.kind == "tree" and (ph == LandExt.FALLEN or ph == LandExt.NO_STUMP) and not _falling.has(uid):
					var lp := LandExt.logs_spot(uid)
					var d2 := lp.distance_to(me)
					if d2 <= reach + 0.6:
						out.append({"uid": uid, "what": "logs", "pos": lp, "d": d2})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.d) < float(b.d))
	return out


func _process(delta: float) -> void:
	_t -= delta
	var now := Time.get_ticks_msec() / 1000.0
	var me := _local()
	if _t <= 0.0:
		_t = 0.2
		_place_spots(me)
		_place_colliders(me)
		# half-chopped trees nobody touches go back into the MultiMesh
		for uid: int in _active.keys():
			var e: Dictionary = _active[uid]
			if not bool(e.fall) and now - float(e.t) > ACTIVE_FORGET:
				_drop_active(uid)
				if LandExt.phase(uid) == LandExt.STANDING:
					_show_tree(uid, true)
		# the axe goes back on the belt when a player stops chopping
		for peer: int in _axe_until.keys():
			if now > float(_axe_until[peer]):
				_axe_until.erase(peer)
				var pl := player_of(peer)
				if pl != null and pl.get("_hand_item") != null and is_instance_valid(pl._hand_item) and (pl._hand_item as Node).has_meta("land_tool"):
					pl.hold_in_hand("")
	_cam_t -= delta
	if _cam_t <= 0.0:
		_cam_t = 0.07
		_clear_camera(me)
	if _swing_t >= 0.0:
		_swing_t += delta
		if me != null and _swing_uid >= 0:
			_face(me, _swing_uid)
		if not _swing_hit and _swing_t >= IMPACT_T:
			_swing_hit = true
			_impact(me)
		if _swing_t >= SWING_T:
			_swing_t = -1.0
			# hold E: the next swing at the same thing
			if me != null and Input.is_action_pressed("interact") and not me.ui_blocked() and _swing_uid >= 0 and _can_blow(me, _swing_uid):
				_start_swing(me, _swing_uid)


## In a dense wood the follow camera would sit inside the branches: the wild trees round the camera and
## between the camera and the player are not drawn on this PC (only here, only while it is so).
func _clear_camera(me: Player) -> void:
	var want := {}
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and me != null:
		var cp := cam.global_position
		var c2 := Vector2(cp.x, cp.z)
		var head := Vector2(me.global_position.x, me.global_position.z)
		for i in LandPlan.count():
			if not LandPlan.rect(i).grow(9.0).has_point(c2):
				continue
			for it: Dictionary in LandPlan.items(i):
				if it.kind != "tree":
					continue
				var uid := int(it.uid)
				if LandExt.phase(uid) != LandExt.STANDING or _active.has(uid):
					continue
				var tp: Vector2 = it.pos
				var crown := 1.25 * float(it.sc) + 0.35
				if tp.distance_to(c2) < crown or (_seg_dist(tp, c2, head) < crown * 0.8 and tp.distance_to(head) > LandFx.trunk_r(it) + 0.6):
					want[uid] = true
	for uid: int in _cam_hidden.keys():
		if not want.has(uid):
			_cam_hidden.erase(uid)
			if LandExt.phase(uid) == LandExt.STANDING and not _active.has(uid):
				_show_tree(uid, true)
	for uid: int in want:
		if not _cam_hidden.has(uid):
			_cam_hidden[uid] = true
			_show_tree(uid, false)


func _place_spots(me: Player) -> void:
	var work: Array = []
	if me != null and me.state == "walk" and me.seat_vehicle == null and me.carrying == "" and not me.is_bot:
		work = near_work(me, 3.0)
	for k in SPOTS:
		var s: Spot = _spots[k]
		if k < work.size():
			var w: Dictionary = work[k]
			s.uid = int(w.uid)
			s.what = String(w.what)
			var p: Vector2 = w.pos
			s.global_position = Vector3(p.x, MapBuilder.height(p.x, p.y) + 0.6, p.y)
		else:
			s.uid = -1
			s.what = ""
			s.global_position = Vector3(0, -500, 0)


## Trunk and rock colliders only round the local player (and only inside the wild land).
func _place_colliders(me: Player) -> void:
	var near: Array = []
	if me != null:
		var at := Vector2(me.global_position.x, me.global_position.z)
		for i in LandPlan.count():
			if not LandPlan.rect(i).grow(14.0).has_point(at):
				continue
			for it: Dictionary in LandPlan.items(i):
				var uid := int(it.uid)
				var ph := LandExt.phase(uid)
				if ph == LandExt.GONE or (it.kind == "tree" and ph == LandExt.NO_STUMP):
					continue
				var d := (it.pos as Vector2).distance_to(at)
				if d < 12.0:
					near.append([d, it, ph])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for k in COLLIDERS:
		var sb: StaticBody3D = _cols[k]
		var cs := sb.get_child(0) as CollisionShape3D
		if k >= near.size():
			cs.disabled = true
			sb.position = Vector3(0, -500, 0)
			continue
		var it: Dictionary = near[k][1]
		var ph: String = near[k][2]
		var p: Vector2 = it.pos
		var cyl := cs.shape as CylinderShape3D
		var stump: bool = it.kind == "tree" and ph != LandExt.STANDING
		var r := LandFx.trunk_r(it) * (0.85 if it.kind == "rock" else 1.0)
		var h := 0.5 if stump else (1.2 if it.kind == "rock" else 4.0)
		if absf(cyl.radius - r) > 0.01 or absf(cyl.height - h) > 0.01:
			cyl = CylinderShape3D.new()
			cyl.radius = r
			cyl.height = h
			cs.shape = cyl
		sb.position = Vector3(p.x, MapBuilder.height(p.x, p.y) + h * 0.5 - 0.05, p.y)
		cs.disabled = false


func _face(p: Player, uid: int) -> void:
	var it := LandPlan.item(uid)
	if it.is_empty():
		return
	var target: Vector2 = it.pos
	if LandExt.blow_kind(uid) == "" and it.kind == "tree":
		target = LandExt.logs_spot(uid)
	var to := Vector3(target.x - p.global_position.x, 0, target.y - p.global_position.z)
	if to.length() < 0.2:
		return
	var yaw := atan2(-to.x, -to.z)
	p.rotation.y = lerp_angle(p.rotation.y, yaw, 0.35)
	p.set("_facing", p.rotation.y)


func _can_blow(p: Player, uid: int) -> bool:
	var it := LandPlan.item(uid)
	if it.is_empty() or LandExt.blow_kind(uid) == "" or not LandExt.workable(uid / 100) or _falling.has(uid):
		return false
	return (it.pos as Vector2).distance_to(Vector2(p.global_position.x, p.global_position.z)) <= 3.2


## E at a work spot.
func use(p: Player, uid: int, what: String) -> void:
	if p == null or not p.is_local:
		return
	if what == "logs":
		Game.request("land_take", [uid])
		if p.rig:
			p.rig.play_emote("pick")
		_face(p, uid)
		return
	if _swing_t >= 0.0 or not _can_blow(p, uid):
		return
	_start_swing(p, uid)


func _start_swing(p: Player, uid: int) -> void:
	_swing_t = 0.0
	_swing_uid = uid
	_swing_hit = false
	_show_swing(p, LandExt.blow_kind(uid))
	for id in Net.targets():
		_rpc_swing.rpc_id(id, p.peer_id, LandExt.blow_kind(uid))


## Axe in the hand + the swing (on every PC that sees this player).
func _show_swing(p: Player, kind: String) -> void:
	if p == null or p.rig == null:
		return
	# the right tool for the job: the axe for a trunk, the pickaxe for a rock, the spade for a stump
	var tool := "axe" if kind == "trunk" else ("pickaxe" if kind == "rock" else "snow_shovel")
	var hand: Variant = p.get("_hand_item")
	if hand == null or not is_instance_valid(hand) or String((hand as Node).get_meta("land_tool", "")) != tool:
		if tool == "pickaxe":
			p.hold_in_hand("")
			var pick := LandFx.make_pickaxe()
			Player.seat_in_hand(p.rig, pick, "axe")    # held like the axe: across the fist, both hands on it
			p.set("_hand_item", pick)
		else:
			p.hold_in_hand(tool)
		var h2: Variant = p.get("_hand_item")
		if h2 != null and is_instance_valid(h2):
			(h2 as Node).set_meta("land_tool", tool)
	p.rig.play_emote("fell" if kind == "trunk" else "chop")
	_axe_until[p.peer_id] = Time.get_ticks_msec() / 1000.0 + AXE_KEEP
	SoundDirector.at("throw", p.global_position + Vector3(0, 1.3, 0), -8.0, 0.75)   # the swish of the swing


@rpc("any_peer", "call_remote", "reliable")
func _rpc_swing(peer: Variant, kind: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if typeof(peer) != TYPE_INT or int(peer) != sender or typeof(kind) != TYPE_STRING:
		return
	if not (String(kind) in ["trunk", "stump", "rock"]):
		return
	var pl := player_of(sender)
	if pl != null:
		_show_swing(pl, String(kind))


## The blade bites (local player): the effects at once, the blow to the host.
func _impact(me: Player) -> void:
	if me == null or _swing_uid < 0:
		return
	if not _can_blow(me, _swing_uid):
		return
	var uid := _swing_uid
	var n := int(_blows.get(uid, 0)) + 1
	var kind := LandExt.blow_kind(uid)
	blow_fx(uid, me.global_position, mini(n, LandExt.blow_hp(uid)), LandExt.blow_hp(uid))
	me.shake(0.035 if kind != "rock" else 0.05)
	Game.request("land_hit", [uid])
	if kind == "stump" and n >= LandExt.blow_hp(uid):
		get_tree().create_timer(0.38).timeout.connect(func() -> void:
			if is_instance_valid(me) and me.rig:
				me.rig.play_emote("pick"))   # the last one: grab it and pull it out


## Host: tell every PC about a blow / a fall / a claim (called by LandExt).
func host_fx(what: String, uid: int, peer: int, n: int, hp: int) -> void:
	var pl := player_of(peer)
	var at := pl.global_position if pl != null else Vector3.ZERO
	_fx_here(what, uid, peer, n, hp, at)
	for id in Net.targets():
		_rpc_fx.rpc_id(id, what, uid, peer, n, hp, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_fx(what: Variant, uid: Variant, peer: Variant, n: Variant, hp: Variant, at: Variant) -> void:
	if typeof(what) != TYPE_STRING or typeof(uid) != TYPE_INT or typeof(peer) != TYPE_INT or typeof(n) != TYPE_INT or typeof(hp) != TYPE_INT or typeof(at) != TYPE_VECTOR3:
		return
	_fx_here(String(what), int(uid), int(peer), int(n), int(hp), at)


func _fx_here(what: String, uid: int, peer: int, n: int, hp: int, at: Vector3) -> void:
	var mine := peer == Net.my_id()
	match what:
		"hit":
			_blows[uid] = n
			if not mine:
				blow_fx(uid, at, n, hp)
		"fall", "rock":
			_blows.erase(uid)
		"stump":
			_blows.erase(uid)
			var pl := player_of(peer)
			if not mine and pl != null and pl.rig:
				pl.rig.play_emote("pick")
		"claim":
			var i := uid / 100
			if i >= 0 and i < LandPlan.count():
				Events.big_message.emit("The ranch grew", "%s is ranch land now" % LandPlan.title(i))


# ------------------------------------------------------------------ the interaction points
class Spot extends Node3D:
	var ctl: LandCtl
	var uid := -1
	var what := ""
	var interact_radius := 3.2

	func get_prompt(p: Node) -> String:
		if uid < 0 or ctl == null:
			return ""
		var it := LandPlan.item(uid)
		var left := LandExt.blow_hp(uid) - int(ctl._blows.get(uid, LandExt.hits.get(uid, 0)))
		match what:
			"trunk":
				return "E: Chop the %s (%d blow%s) - hold E to keep chopping" % [_tree_name(it), maxi(left, 1), "" if left == 1 else "s"]
			"stump":
				return "E: Grub out the stump (%d blow%s)" % [maxi(left, 1), "" if left == 1 else "s"]
			"rock":
				return "E: Break the rock (%d blow%s)" % [maxi(left, 1), "" if left == 1 else "s"]
			"logs":
				return "E: Pick up the logs (+%d wood)" % int(it.wood)
		return ""

	func interact(p: Node) -> void:
		if ctl != null and uid >= 0:
			ctl.use(p as Player, uid, what)

	static func _tree_name(it: Dictionary) -> String:
		match int(it.get("tk", 0)):
			3:
				return "oak"
			4:
				return "birch"
		return "pine"
