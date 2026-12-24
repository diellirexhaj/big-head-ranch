class_name BuildHub
extends Node3D
## Build seat: draws what BuildExt holds, cheaply. One per world, fixed name "BuildHub".
##   - PIECES: one MultiMesh per piece type and look (a wall of logs, a plank floor ...). 400 pieces are a
##     handful of draw calls. The copy's colour is its paint. Only the kinds that changed are refilled.
##   - COLLISION: plain boxes (wedges for roofs and stairs) on one still body per 12 m block of ground;
##     only the block that changed is redone.
##   - DOORS and GATES: the leaf that swings is a small node of its own (there are few of them).
##   - STRUCTURES: one merged mesh per building site, regrown when the work on it moves on.
## Nothing here runs per picture or per physics tick: everything happens when the host's change list arrives.

const CHUNK_SHIFT := 2          # 4 x 4 cells = 12 m blocks
const DOOR_SWING := 1.75        # radians
const PANE_KIND := 31           # all window glass of the ranch: one MultiMesh (warm at night)
const DOOR_LEAF_KIND := 30      # all door leaves: one MultiMesh (a leaf turns by moving its one copy)
const GATE_LEAF_KIND := 29      # all gate leaves

var _mm: Dictionary = {}        # kind id -> MultiMeshInstance3D
var _shown: Dictionary = {}     # slot key -> value on screen
var _touched: Dictionary = {}   # slot keys that changed since the last redraw
var _bodies: Dictionary = {}    # block id -> StaticBody3D
var _doors: Dictionary = {}     # slot key -> node with the leaf's collision and the E prompt
var _leaf_angle: Dictionary = {}   # slot key -> how far the leaf stands open right now (radians)
var _leaf_at: Dictionary = {}      # slot key -> [kind id, copy number] in the leaf MultiMesh
var _site_nodes: Dictionary = {}   # site id -> Node3D
var _queued := false
var _swing_t := 0.0             # my own hammer: time of the last swing (seconds)


func _ready() -> void:
	BuildExt.hub = self
	if not Game.day_started.is_connected(_on_day):
		Game.day_started.connect(_on_day)
	rebuild_all()
	# measuring only (never with real saves): BHR_BUILD_FILL=400 lays that many test pieces on a new ranch,
	# so the frame-rate tools (--shot checknp_prof, census ...) can be run with a built-up ranch
	var fill_n := int(OS.get_environment("BHR_BUILD_FILL"))
	if fill_n > 0 and Settings.cl_nosave and multiplayer.is_server():
		var tm := Timer.new()
		tm.wait_time = 2.0
		add_child(tm)
		tm.timeout.connect(func() -> void:
			if get_tree().get_first_node_in_group("local_player") == null:
				return                       # wait for the player: the test clears wild land for the pieces first
			tm.stop()
			tm.queue_free()
			print("[build] BHR_BUILD_FILL: ", BuildShots.fill(mini(fill_n, BuildDefs.MAX_PIECES)), " test pieces placed"))
		tm.start()


func _exit_tree() -> void:
	if BuildExt.hub == self:
		BuildExt.hub = null


func _on_day(_d: int) -> void:
	BuildExt.on_day_started()


# ------------------------------------------------------------------ change lists
## Everything from scratch (a save was loaded, a friend joined).
func rebuild_all() -> void:
	for k: int in _shown.keys():
		_touched[k] = true
	for k: int in BuildExt.pieces:
		_touched[k] = true
	_flush()
	_sync_sites(true)


## The host's change list was applied to BuildExt: bring the picture up to date.
func on_changed(ops: Array, sites_changed: bool) -> void:
	for i in range(0, ops.size(), 2):
		var code := int(ops[i])
		var v := int(ops[i + 1])
		match code:
			BuildExt.OP_SET:
				_touched[BuildRules.packed_key(v)] = true
			BuildExt.OP_DEL:
				_touched[v] = true
			BuildExt.OP_OPEN, BuildExt.OP_SHUT:
				_swing_door(v, true)
			BuildExt.OP_WORK:
				_site_redraw(v >> 20, true)
			BuildExt.OP_MATS:
				_site_redraw(v >> 40, false)
	if sites_changed:
		_sync_sites(false)
	if not _touched.is_empty() and not _queued:
		_queued = true
		_flush.call_deferred()


static func kind_of(k: int, v: int) -> int:
	var t := BuildRules.v_type(v)
	var look := BuildRules.v_look(v) if BuildDefs.has_looks(t) else 0
	var ground := 1 if (t == BuildDefs.FLOOR and BuildRules.k_l(k) == 0) else 0
	return t | (look << 5) | (ground << 7)


## The extra kinds a piece is drawn in besides its own: window glass, the leaf that swings, trim.
static func extras_of(v: int) -> Array:
	var t := BuildRules.v_type(v)
	if t == 0:
		return []
	var out: Array = BuildMeshes.trims_of(t, BuildRules.v_look(v))
	if t == BuildDefs.WALL_WINDOW:
		out.append(PANE_KIND)
	if BuildDefs.opens(t):
		out.append(leaf_kind(t))
	return out


static func is_trim(kd: int) -> bool:
	return kd >= BuildMeshes.TRIM_RAIL and kd <= BuildMeshes.TRIM_WALL


static func block_of(k: int) -> int:
	return (((BuildRules.k_ix(k) >> CHUNK_SHIFT) + 512) << 10) | ((BuildRules.k_iz(k) >> CHUNK_SHIFT) + 512)


func _flush() -> void:
	_queued = false
	if _touched.is_empty():
		return
	var kinds := {}
	var blocks := {}
	var door_keys: Array = []
	for k: int in _touched:
		var old := int(_shown.get(k, 0))
		var now := int(BuildExt.pieces.get(k, 0))
		if old != 0:
			kinds[kind_of(k, old)] = true
		if now != 0:
			kinds[kind_of(k, now)] = true
			_shown[k] = now
		else:
			_shown.erase(k)
		for xk: int in extras_of(old) + extras_of(now):
			kinds[xk] = true
		blocks[block_of(k)] = true
		if BuildDefs.opens(BuildRules.v_type(old)) or BuildDefs.opens(BuildRules.v_type(now)):
			door_keys.append(k)
	_touched.clear()
	for k: int in door_keys:
		_make_door(k)
	# one walk over the pieces fills the lists of every kind and block that changed
	var by_kind := {}
	var by_block := {}
	for kd: int in kinds:
		by_kind[kd] = []
	for b: int in blocks:
		by_block[b] = []
	for k: int in _shown:
		var v := int(_shown[k])
		var kd := kind_of(k, v)
		if by_kind.has(kd):
			(by_kind[kd] as Array).append(k)
		for xk: int in extras_of(v):
			if by_kind.has(xk):
				(by_kind[xk] as Array).append(k)
		var b := block_of(k)
		if by_block.has(b):
			(by_block[b] as Array).append(k)
	for kd: int in by_kind:
		_fill_kind(kd, by_kind[kd])
	for b: int in by_block:
		_fill_block(b, by_block[b])


static func leaf_kind(type: int) -> int:
	return GATE_LEAF_KIND if type == BuildDefs.GATE else DOOR_LEAF_KIND


func _fill_kind(kd: int, keys: Array) -> void:
	var leaf := kd == DOOR_LEAF_KIND or kd == GATE_LEAF_KIND
	if leaf:
		for k: int in _leaf_at.keys():
			if int(_leaf_at[k][0]) == kd:
				_leaf_at.erase(k)
	var mmi: MultiMeshInstance3D = _mm.get(kd)
	if keys.is_empty():
		if mmi:
			mmi.queue_free()
			_mm.erase(kd)
		return
	if mmi == null:
		mmi = MultiMeshInstance3D.new()
		mmi.name = "Kind%d" % kd
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		if kd == PANE_KIND:
			mm.mesh = BuildMeshes.pane_mesh()
		elif is_trim(kd):
			mm.mesh = BuildMeshes.trim_mesh(kd)
		elif leaf:
			mm.mesh = BuildMeshes.leaf_mesh(BuildDefs.GATE if kd == GATE_LEAF_KIND else BuildDefs.WALL_DOOR)
		else:
			mm.mesh = BuildMeshes.piece_mesh(kd & 31, (kd >> 5) & 3, (kd >> 7) & 1)
		mmi.multimesh = mm
		mmi.material_override = BuildMeshes.pane_material() if kd == PANE_KIND else BuildMeshes.material()
		# glass, foundations (flat on the ground) and stairs (indoors) throw no shadow worth a draw call
		var t := kd & 31
		if kd == PANE_KIND or is_trim(kd) or (kd >> 7) & 1 == 1 or (not leaf and t == BuildDefs.STAIRS):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 420.0 * Settings.view_scale()
		add_child(mmi)
		_mm[kd] = mmi
	var m := mmi.multimesh
	m.instance_count = keys.size()
	for i in keys.size():
		var k: int = keys[i]
		var v := int(_shown[k])
		var col := BuildMeshes.tint(BuildRules.v_type(v), BuildRules.v_look(v), BuildRules.v_paint(v))
		if leaf:
			_leaf_at[k] = [kd, i]
			m.set_instance_transform(i, _leaf_xform(k, float(_leaf_angle.get(k, 0.0))))
			m.set_instance_color(i, col.lightened(0.12) if kd == GATE_LEAF_KIND else col.darkened(0.14))
		else:
			m.set_instance_transform(i, BuildRules.slot_xform(k, BuildRules.v_rot(v)))
			if is_trim(kd):
				col = BuildMeshes.TRIM_TONE[clampi(BuildRules.v_look(v), 0, 2)]      # trim keeps its wood tone under any paint
			m.set_instance_color(i, Color.WHITE if kd == PANE_KIND else col)


func _fill_block(b: int, keys: Array) -> void:
	var old: StaticBody3D = _bodies.get(b)
	_bodies.erase(b)
	if not keys.is_empty():
		var body := StaticBody3D.new()
		body.name = "Block%d" % b
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("surface", "wood")
		body.set_meta("build_block", true)
		for k: int in keys:
			var v := int(_shown[k])
			var t := BuildRules.v_type(v)
			var xf := BuildRules.slot_xform(k, BuildRules.v_rot(v))
			for sh: Array in BuildMeshes.piece_shapes(t, t == BuildDefs.FLOOR and BuildRules.k_l(k) == 0):
				var cs := CollisionShape3D.new()
				cs.shape = sh[0]
				cs.transform = xf * (sh[1] as Transform3D)
				cs.set_meta("k", k)
				body.add_child(cs)
		add_child(body)
		_bodies[b] = body
	if old:
		old.queue_free()


# ------------------------------------------------------------------ doors and gates
static func _hinge_at(type: int) -> Vector3:
	return Vector3(-BuildDefs.CELL * 0.5 + 0.15, 0.0, 0.0) if type == BuildDefs.GATE else Vector3(-0.6, BuildDefs.FLOOR_TOP, 0.0)


## Where a leaf is drawn when it stands `angle` open.
func _leaf_xform(k: int, angle: float) -> Transform3D:
	var v := int(_shown.get(k, 0))
	return BuildRules.slot_xform(k, BuildRules.v_rot(v)) * Transform3D(Basis(Vector3.UP, angle), _hinge_at(BuildRules.v_type(v)))


## The part of a door or gate that is not drawn: the leaf's collision and the E prompt.
func _make_door(k: int) -> void:
	var old: Node3D = _doors.get(k)
	if old:
		old.queue_free()
		_doors.erase(k)
	_leaf_angle.erase(k)
	if not _shown.has(k):
		return
	var v := int(_shown[k])
	var t := BuildRules.v_type(v)
	if not BuildDefs.opens(t):
		return
	var gate := t == BuildDefs.GATE
	var holder := Node3D.new()
	holder.name = "Door%d" % k
	add_child(holder)
	holder.transform = BuildRules.slot_xform(k, BuildRules.v_rot(v))
	var body := StaticBody3D.new()
	body.name = "Leaf"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = _hinge_at(t)
	body.set_meta("door_k", k)
	var cs := CollisionShape3D.new()
	cs.name = "Solid"
	var sh := BuildMeshes.leaf_shape(t)
	cs.shape = sh[0]
	cs.transform = sh[1]
	body.add_child(cs)
	holder.add_child(body)
	var what := "gate" if gate else "door"
	var it := Interactable.make(holder, holder.global_position + Vector3(0, 1.0, 0), 2.3,
		func(_p: Node) -> String: return ("E: Close the %s" if BuildExt.open.has(k) else "E: Open the %s") % what,
		func(_p: Node) -> void: Game.request("build_door", [k]), "Use")
	it.position = Vector3(0, 1.0, 0)
	_doors[k] = holder
	_swing_door(k, false)


func _set_leaf(angle: float, k: int) -> void:
	_leaf_angle[k] = angle
	if _leaf_at.has(k):
		var at: Array = _leaf_at[k]
		var mmi: MultiMeshInstance3D = _mm.get(int(at[0]))
		if mmi and int(at[1]) < mmi.multimesh.instance_count:
			mmi.multimesh.set_instance_transform(int(at[1]), _leaf_xform(k, angle))


func _swing_door(k: int, animate: bool) -> void:
	var holder: Node3D = _doors.get(k)
	if holder == null or not is_instance_valid(holder):
		return
	var is_open := BuildExt.open.has(k)
	var want := DOOR_SWING if is_open else 0.0
	var cs := holder.get_node_or_null("Leaf/Solid") as CollisionShape3D
	if cs:
		cs.set_deferred("disabled", is_open)
	if animate and is_inside_tree():
		# only the one copy of this leaf moves, and only while it swings
		var tw := holder.create_tween()
		tw.tween_method(_set_leaf.bind(k), float(_leaf_angle.get(k, 0.0)), want, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		SoundDirector.at("putdown", holder.global_position, 0.0, 0.8 if is_open else 0.65)
	else:
		_set_leaf(want, k)


# ------------------------------------------------------------------ structures
func _sync_sites(fresh: bool) -> void:
	var seen := {}
	for s: Dictionary in BuildExt.sites:
		var id := int(s.id)
		seen[id] = true
		if fresh and _site_nodes.has(id):
			(_site_nodes[id] as Node).queue_free()
			_site_nodes.erase(id)
		if not _site_nodes.has(id):
			_make_site(s)
	for id: int in _site_nodes.keys():
		if not seen.has(id):
			(_site_nodes[id] as Node).queue_free()
			_site_nodes.erase(id)


func site_pos(s: Dictionary) -> Vector3:
	var x := BuildRules.site_x(s)
	var z := BuildRules.site_z(s)
	return Vector3(x, MapBuilder.height(x, z), z)


func _make_site(s: Dictionary) -> void:
	var id := int(s.id)
	var tid := String(s.t)
	var def: Dictionary = BuildDefs.STRUCTS[tid]
	var n := Node3D.new()
	n.name = "Site%d" % id
	add_child(n)
	n.position = site_pos(s)
	n.rotation.y = float(int(s.r)) * PI * 0.5
	var marker := MeshInstance3D.new()
	marker.name = "Marker"
	marker.mesh = BuildStructs.marker_mesh(tid)
	marker.material_override = BuildMeshes.material()
	n.add_child(marker)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.material_override = BuildMeshes.material()
	n.add_child(body)
	var lbl := Label3D.new()
	lbl.name = "Note"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 40
	lbl.pixel_size = 0.006
	lbl.outline_size = 10
	lbl.modulate = Color("#f6ecda")
	lbl.outline_modulate = Color(0.11, 0.08, 0.06, 0.9)
	lbl.no_depth_test = true
	lbl.position = Vector3(0, 3.4, 0)
	lbl.visibility_range_end = 26.0
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("font_bold") is Font:
		lbl.font = gui.get("font_bold")
	n.add_child(lbl)
	var size: Vector2 = def.size
	var it := Interactable.make(n, n.global_position + Vector3(0, 1.0, 0), maxf(size.x, size.y) * 0.5 + 1.6,
		func(p: Node) -> String: return _site_prompt(id, p),
		func(p: Node) -> void: _site_use(id, p), "Use")
	it.position = Vector3(0, 1.0, 0)
	_site_nodes[id] = n
	n.set_meta("parts", -1)
	_site_redraw(id, false)


func _site_redraw(id: int, knock: bool) -> void:
	var n: Node3D = _site_nodes.get(id)
	var s := BuildExt.site_by_id(id)
	if n == null or s.is_empty():
		return
	var tid := String(s.t)
	var def: Dictionary = BuildDefs.STRUCTS[tid]
	var done := BuildExt.site_done(s)
	var total := BuildStructs.parts(tid).size()
	var count := total if done else (0 if int(s.w) <= 0 else clampi(int(ceil(float(total) * float(s.w) / float(def.work))), 1, total - 1))
	if int(n.get_meta("parts")) != count:
		n.set_meta("parts", count)
		(n.get_node("Body") as MeshInstance3D).mesh = BuildStructs.mesh(tid, count)
	(n.get_node("Marker") as MeshInstance3D).visible = not done
	# the windows of the finished building: glass that is pale by day and glows warm at night
	var glass := n.get_node_or_null("Glass") as MeshInstance3D
	if done and glass == null:
		var gm := BuildStructs.glass_mesh(tid)
		if gm != null:
			glass = MeshInstance3D.new()
			glass.name = "Glass"
			glass.mesh = gm
			glass.material_override = BuildMeshes.pane_material()
			glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(glass)
	elif not done and glass != null:
		glass.queue_free()
	var lbl := n.get_node("Note") as Label3D
	lbl.visible = not done
	if not done:
		lbl.text = "%s\n%d%% built  ·  wood %d/%d  ·  stone %d/%d" % [String(def.name), int(100.0 * float(s.w) / float(def.work)), int(s.wood), int(def.wood), int(s.stone), int(def.stone)]
	var solid := n.get_node_or_null("Solid")
	var standing := done or int(s.w) > 0          # from the first blow the frame is in the way like the building
	if standing and solid == null:
		var sb := StaticBody3D.new()
		sb.name = "Solid"
		sb.collision_layer = 1
		sb.collision_mask = 0
		for b: Array in BuildStructs.solids(tid):
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = b[0]
			cs.shape = bs
			cs.transform = b[1]
			sb.add_child(cs)
		n.add_child(sb)
	elif not standing and solid:
		solid.queue_free()
	var now := Time.get_ticks_msec()
	if knock and is_inside_tree() and (done or now - int(n.get_meta("knock_t", -1000)) > 140):
		n.set_meta("knock_t", now)
		# everybody hears the knocking and sees a puff of sawdust where the work goes on
		var at := n.global_position + Vector3(randf_range(-0.8, 0.8), 1.1, randf_range(-0.8, 0.8))
		SoundDirector.at("cargo", at, 0.0, 1.3)
		var w := get_parent()
		if w and w.has_method("spawn_puff"):
			w.spawn_puff(at, Color("#e9d2a6"), 0.7)
		if done:
			SoundDirector.at("jingle", at)
			if w and w.has_method("spawn_puff"):
				w.spawn_puff(n.global_position + Vector3(0, 2.2, 0), Color("#ffd166"), 1.6)


func _site_prompt(id: int, _p: Node) -> String:
	var s := BuildExt.site_by_id(id)
	if s.is_empty():
		return ""
	var def := BuildExt.site_def(s)
	var nm := String(def.name).to_lower()
	if not BuildExt.site_done(s):
		var lw := int(def.wood) - int(s.wood)
		var ls := int(def.stone) - int(s.stone)
		var can_bring := (lw > 0 and int(Game.inventory.get("wood", 0)) > 0) or (ls > 0 and int(Game.inventory.get("stone", 0)) > 0)
		if can_bring:
			return "E: Bring %s to the %s" % [BuildExt._need_text(mini(lw, int(Game.inventory.get("wood", 0))), mini(ls, int(Game.inventory.get("stone", 0)))), nm]
		if int(s.w) < BuildExt.work_allowed(s):
			return "E: Hammer the %s" % nm
		return "The %s needs %s more (Nailed It Hardware sells it)" % [nm, BuildExt._need_text(lw, ls)]
	match String(s.t):
		"well":
			return "E: Draw water for the field (%d of %d buckets left today)" % [maxi(0, BuildExt.well_left()), BuildDefs.WELL_USES_PER_DAY]
		"cabin":
			return "E: Sleep in the guest cabin"
	return ""


func _site_use(id: int, p: Node) -> void:
	var s := BuildExt.site_by_id(id)
	var pl := p as Player
	if s.is_empty() or pl == null:
		return
	var def := BuildExt.site_def(s)
	if not BuildExt.site_done(s):
		var lw := int(def.wood) - int(s.wood)
		var ls := int(def.stone) - int(s.stone)
		if (lw > 0 and int(Game.inventory.get("wood", 0)) > 0) or (ls > 0 and int(Game.inventory.get("stone", 0)) > 0):
			Game.request("build_bring", [id])
			SoundDirector.at("pop", pl.global_position)
			return
		swing_hammer(pl, id)
		return
	match String(s.t):
		"well":
			Game.request("build_well", [id])
			pl.use_tool("watering_can")
		"cabin":
			var n: Node3D = _site_nodes.get(id)
			if n:
				sleep_in_cabin(pl, n)


## E in the guest cabin: walk over to the nearest free bed, sit on its edge, swing the legs up, pull up the
## quilt - the life seat's own getting-into-bed, the same as at the ranch beds (LifeMoves.go_to_bed_at).
func sleep_in_cabin(pl: Player, n: Node3D) -> void:
	var life := pl.get_node_or_null("Life") as LifeMoves
	var spots: Array = []
	for b: Vector3 in BuildStructs.cabin_beds():
		spots.append(n.global_transform * (b + BuildStructs.BED_STAND))
	spots.sort_custom(func(a: Vector3, c: Vector3) -> bool: return a.distance_to(pl.global_position) < c.distance_to(pl.global_position))
	var yaw := n.global_rotation.y + PI * 0.5      # back to the bed, pillow end to the left
	if life != null:
		for sp: Vector3 in spots:
			if life.go_to_bed_at(sp, yaw):
				return
		Events.toast.emit("Both beds are taken.")
		return
	# (no life seat: the plain old way)
	pl.state = "sleep"
	pl.velocity = Vector3.ZERO
	pl.global_position = spots[0]
	Game.request("sleep", [true])
	Events.toast.emit("Zzz... (move to get up). Everyone must be in bed to skip the night.")


## One hammer blow of the player on this PC: the hammer comes out, swings, and the host counts it.
func swing_hammer(pl: Player, id: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _swing_t < 0.5:
		return
	_swing_t = now
	pl.use_tool("hammer")
	get_tree().create_timer(0.24).timeout.connect(func() -> void: Game.request("build_hit", [id]))
