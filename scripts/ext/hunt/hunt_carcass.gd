class_name HuntCarcass
extends Node3D
## Hunt seat: everything you do with the knife. One per world, fixed name "HuntCarcass", on every PC.
## It shows every carcass of HuntExt state (as it fell, cloth-wrapped after skinning, as bundles after
## quartering) and the quarter on each butcher table, draws their gold cut lines and runs the knife:
## look at a line, HOLD E, the knife runs along it by itself (1.5 s); keep your aim on the knife and it
## runs faster and the line counts as a "clean cut". Letting go costs nothing: the line simply stays open.
## Two players can work on different lines of the same carcass at once. The HOST decides every finished
## line (HuntExt.handle: reach, the line is open and yours, not faster than a knife can go); this node only
## shows it. Nothing runs per picture unless a knife is moving on this PC.
## No blood anywhere: cloth, string, paper.

static var inst: HuntCarcass = null

const GOLD := Color("#e0b341")
const SEAM := Color("#6b4a2b")
const PAPER := Color("#fdf8ec")
const WRAP_SIZE := {"wrap_small": Vector3(0.44, 0.34, 1.05), "wrap_medium": Vector3(0.59, 0.45, 1.5), "wrap_large": Vector3(0.84, 0.61, 2.2)}
const QUARTER_SPOTS := [Vector3(-0.24, 0.0, 0.36), Vector3(0.24, 0.0, 0.36), Vector3(-0.24, 0.0, -0.36), Vector3(0.24, 0.0, -0.36)]


## One piece of knife work this PC shows: a carcass ("c:<id>") or the board of a butcher table ("t:<n>").
class Piece:
	var key := ""
	var node: Node3D
	var vis: Node3D
	var line_root: Node3D
	var lines: Array = []       # [from, to] in the node's own space
	var bars: Array = []        # the gold bar of each open line (null when it is done)
	var mask := 0
	var look_sig := ""
	var line_sig := ""
	var aim := -1
	var title := ""
	var names: Array = []
	var it: Interactable


var _pieces: Dictionary = {}
var _cut: Dictionary = {}          # my own line in work: {key, line, t, steady, total}
var _hold: Dictionary = {}         # the two-second hold at the butcher post: {id, t}
var _others: Dictionary = {}       # peer -> {key, line, t}: friends' knives shown here
var _knives: Dictionary = {}       # peer (0 = me) -> the knife model
var _trail: Dictionary = {}        # peer -> the dark seam growing behind the knife
var hud: HuntHud
## (tests and pictures) test_hold: E counts as held; test_steady: -1 = my real aim, 0 / 1 = off / on the knife;
## test_line: the line to take instead of the one I look at
var test_hold := false
var test_steady := -1
var test_line := -1
var stat_clean := 0                # (tests) my clean cuts
var stat_lines := 0                # (tests) lines I finished


func _ready() -> void:
	inst = self
	set_process(false)
	Game.ext_changed.connect(func(seat: String) -> void:
		if seat == "hunt":
			refresh())
	Game.state_loaded.connect(refresh)
	hud = HuntHud.new()
	add_child(hud)
	refresh.call_deferred()


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


# ------------------------------------------------------------------ what lies there (from HuntExt state)
func refresh() -> void:
	var seen := {}
	for row: Dictionary in HuntExt.carcasses:
		var key := "c:%d" % int(row.id)
		seen[key] = true
		_sync_carcass(key, row)
	for ti in HuntTable.tables.size():
		var key := "t:%d" % ti
		seen[key] = true
		_sync_table(key, ti)
	for key: String in _pieces.keys():
		if not seen.has(key):
			var pc: Piece = _pieces[key]
			_pieces.erase(key)
			if _cut.get("key", "") == key:
				_end_cut(0)
			if is_instance_valid(pc.node):
				pc.node.queue_free()


func _piece(key: String, pos: Vector3, yaw: float, radius: float) -> Piece:
	if _pieces.has(key):
		return _pieces[key]
	var pc := Piece.new()
	pc.key = key
	pc.node = Node3D.new()
	pc.node.name = "Piece_" + key.replace(":", "_")
	add_child(pc.node)
	pc.node.position = pos
	pc.node.rotation.y = yaw
	pc.vis = Node3D.new()
	pc.node.add_child(pc.vis)
	pc.line_root = Node3D.new()
	pc.node.add_child(pc.line_root)
	pc.it = Interactable.make(pc.node, pos + Vector3(0, 0.4, 0), radius, _prompt.bind(key), _press.bind(key), "Use")
	_pieces[key] = pc
	return pc


func _clear(n: Node3D) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _sync_carcass(key: String, row: Dictionary) -> void:
	var sp := String(row.sp)
	var lk := HuntDefs.look(sp)
	var st := int(row.st)
	var pc := _piece(key, Vector3(float(row.x), float(row.y), float(row.z)), float(row.yaw), 2.7)
	var look_sig := "%d|%d|%d|%d" % [st, int(row.q), int(row.h), int(row.a)]
	if look_sig != pc.look_sig:
		var first := pc.look_sig == ""
		pc.look_sig = look_sig
		_clear(pc.vis)
		if st == HuntDefs.WHOLE:
			_lying(pc.vis, sp, bool(row.buck), int(row.get("aid", 0)))
		elif st == HuntDefs.SKINNED:
			var w := Props.load_model(HuntDefs.DIR + String(lk.wrap) + ".glb", 1.0, 0.0)
			if w:
				pc.vis.add_child(w)
		else:
			_parts(pc.vis, row)
		if not first:
			Burst.spawn(get_parent(), pc.node.position + Vector3(0, 0.4, 0), PAPER, 10, 1.6, 0.07, 0.5, -3.0, 0.0)
			SoundDirector.at("putdown", pc.node.position, 0.0, 0.9)
	# the lines of this stage
	var n := HuntDefs.lines_of(sp, st)
	var size: Vector3 = WRAP_SIZE.get(String(lk.wrap), Vector3(0.6, 0.45, 1.5))
	if st == HuntDefs.WHOLE:
		pc.lines = HuntDefs.lines(st, float(lk.len) * 0.8, 0.5, maxf(0.3, float(lk.tall) * 0.36))
		pc.title = "Skin the %s" % HuntDefs.label(sp).to_lower()
	elif n > 0:
		pc.lines = HuntDefs.lines(st, size.z, size.x, size.y)
		pc.title = "Quarter the %s" % HuntDefs.label(sp).to_lower()
	else:
		pc.lines = []
	pc.names = HuntDefs.LINE_NAMES[mini(st, 1)] if n > 0 else []
	_sync_lines(pc, n, int(row.m), "%d|%d" % [st, int(row.m)])


## The animal as it fell: its own model lying still (the art seat's "Carcass" clip, else the end of "Death").
func _lying(vis: Node3D, sp: String, buck: bool, aid: int = 0) -> void:
	if Defs.FULL_ANIMALS.has(sp) and _lying_art(vis, sp, aid):
		return      # a farm animal: the art seat's remade model
	var lk := HuntDefs.look(sp)
	var models: Array = HuntDefs.models_of(sp)
	var model := HuntDefs.buck_model() if (buck and sp == "deer") else (String(models[0]) if not models.is_empty() else "")
	if model == "" or not HumanBody.available() or not HumanBody.MODELS.has(model):
		if not _lying_farm(vis, sp):
			var w := Props.load_model(HuntDefs.DIR + String(lk.wrap) + ".glb", 1.0, 0.0, Color("#b89a78"))
			if w:
				vis.add_child(w)
		return
	var body := HumanBody.new()
	vis.add_child(body)
	body.build({"char": model})
	Props.set_vis_range(body, 140.0)
	var clip := "Carcass" if body._names.has("Carcass") else "Death"
	if body.anim and body._names.has(clip):
		var full := String(body._names[clip])
		body.anim.play(full, 0.0)
		body.anim.seek(maxf(0.0, body.anim.get_animation(full).length - 0.02), true)
		body.anim.pause()
	body.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().create_timer(0.2).timeout.connect(_center_body.bind(body, vis))


## The fallen pose lies off to one side of where the animal stood: slide the body so the middle of its bones
## sits on the carcass's middle, where the knife lines are.
func _center_body(body: Node3D, vis: Node3D) -> void:
	if not is_instance_valid(body) or not is_instance_valid(vis) or not body.is_inside_tree():
		return
	var skels := body.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk := skels[0] as Skeleton3D
	if sk.get_bone_count() == 0:
		return
	var sum := Vector3.ZERO
	for i in sk.get_bone_count():
		sum += sk.global_transform * sk.get_bone_global_pose(i).origin
	var mid := vis.to_local(sum / float(sk.get_bone_count()))
	body.position -= Vector3(mid.x, 0.0, mid.z)


## The art seat's remade farm animal (scripts/ext/art/art_animals.gd, ArtAnimals.body) in its "Carcass" pose,
## its own coat (by the animal's id). Loaded by path so this file works before that seat lands on master; false
## when there is no remade model for the species (then the parts below stand in).
const ART_ANIMALS := "res://scripts/ext/art/art_animals.gd"


func _lying_art(vis: Node3D, sp: String, aid: int) -> bool:
	if not ResourceLoader.exists(ART_ANIMALS):
		return false
	var sc := load(ART_ANIMALS) as Script
	if sc == null:
		return false
	var hb: Variant = sc.call("body", vis, sp, false, aid, "Carcass", true)
	if not (hb is HumanBody):
		return false
	var body := hb as HumanBody
	if not body._names.has("Carcass"):
		# no lying clip yet: the end of "Death", else laid on its side by hand
		if body.anim and body._names.has("Death"):
			var full := String(body._names["Death"])
			body.anim.play(full, 0.0)
			body.anim.seek(maxf(0.0, body.anim.get_animation(full).length - 0.02), true)
			body.anim.pause()
		else:
			body.rotation.z = PI * 0.5
			body.position.y = float(HuntDefs.look(sp).tall) * 0.3
		body.process_mode = Node.PROCESS_MODE_DISABLED
	Props.set_vis_range(body, 140.0)
	get_tree().create_timer(0.2).timeout.connect(_center_body.bind(body, vis))
	return true


## A farm animal built from its own parts (scripts/animal.gd: body, head, legs at their sockets), laid on
## its side on the straw. A stand-in until the art seat's animals bring their "Carcass" clip.
func _lying_farm(vis: Node3D, sp: String) -> bool:
	var stem := "cow" if sp == "steer" else sp
	var body := Props.load_model(Animal.DIR + stem + "_body.glb", 1.0, 0.0)
	if body == null:
		return false
	var s := Animal.sockets(stem)
	var tilt := Node3D.new()
	vis.add_child(tilt)
	tilt.add_child(body)
	var hv: Variant = s.get("head", [0, 0.5, 0.3])
	var head := Props.load_model(Animal.DIR + stem + "_head.glb", 1.0, 0.0)
	if head and hv is Array and (hv as Array).size() >= 3:
		head.position = Vector3(float(hv[0]), float(hv[1]), float(hv[2]))
		head.rotation.x = 0.35       # the head rests
		tilt.add_child(head)
	for lp: Variant in s.get("legs", []):
		var leg := Props.load_model(Animal.DIR + stem + "_leg.glb", 1.0, 0.0)
		if leg and lp is Array and (lp as Array).size() >= 3:
			leg.position = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
			tilt.add_child(leg)
	var size: Variant = s.get("size", [0.5, 0.6, 0.6])
	var half := float(size[0]) * 0.5 if size is Array and (size as Array).size() >= 3 else 0.3
	tilt.rotation.z = PI * 0.5
	tilt.position = Vector3(0.0, half * 0.9, 0.0)
	var want := float(HuntDefs.look(sp).len)
	var have := float(size[2]) if size is Array and (size as Array).size() >= 3 else want
	if have > 0.1:
		tilt.scale = Vector3.ONE * clampf(want / have, 0.6, 1.6)
	return true


## Quartered: the bundles, the rolled hide and the antlers lie there until somebody takes them.
func _parts(vis: Node3D, row: Dictionary) -> void:
	var sp := String(row.sp)
	for i in mini(int(row.q), QUARTER_SPOTS.size()):
		var q := Props.load_model(HuntDefs.DIR + "quarter.glb", 1.0, 0.0)
		if q:
			q.position = QUARTER_SPOTS[i]
			q.rotation.y = 0.25 * (1.0 if i % 2 == 0 else -1.0)
			vis.add_child(q)
	if int(row.h) > 0:
		var pelt := HuntDefs.is_predator(sp)
		var h := Props.load_model(HuntDefs.DIR + ("pelt_roll.glb" if pelt else "hide_roll.glb"), 1.0, 0.0)
		if h:
			h.position = Vector3(0.0, 0.0, -0.95) if int(row.q) > 0 or not pelt else Vector3.ZERO
			vis.add_child(h)
	if int(row.a) > 0:
		var a := Props.load_model(HuntDefs.DIR + "antlers.glb", 1.0, 0.0)
		if a:
			a.position = Vector3(0.0, 0.0, 0.95)
			vis.add_child(a)


func _sync_table(key: String, ti: int) -> void:
	var t: Dictionary = HuntTable.tables[ti]
	var spot := HuntTable.spot(ti)
	if spot.is_empty():
		return
	var pc := _piece(key, spot[0], float(spot[1]), 2.4)
	pc.it.position = Vector3(0.0, 1.0, 0.75)
	var sp := String(t.sp)
	var out := int(t.out)
	var look_sig := "%s|%d|%s" % [sp, out, String(t.meat)]
	if look_sig != pc.look_sig:
		pc.look_sig = look_sig
		_clear(pc.vis)
		if sp != "":
			var q := Props.load_model(HuntDefs.DIR + "quarter.glb", 1.0, 0.0)
			if q:
				q.position = HuntTable.BOARD
				vis_turn(q)
				pc.vis.add_child(q)
		# the wrapped parcels pile up on the right end of the table, three to a row, two rows, then a second layer
		for i in mini(out, HuntDefs.TABLE_MAX_PARCELS):
			var p := Props.load_model(HuntDefs.DIR + "parcel.glb", 1.0, 0.0)
			if p:
				var layer := i / 6
				var col := (i % 6) / 3      # the first column lies on the cutting board (3 cm higher), the second on the table top
				p.position = HuntTable.PARCELS + Vector3(float(col) * 0.2 - 0.1, layer * 0.115 + (0.03 if col == 0 else 0.0), float(i % 3) * 0.27 - 0.27)
				p.rotation.y = PI * 0.5
				pc.vis.add_child(p)
	var n := HuntDefs.cuts_per_quarter(sp) if sp != "" else 0
	pc.lines = []
	for ln: Array in HuntDefs.table_lines(n):
		pc.lines.append([(ln[0] as Vector3) + HuntTable.BOARD, (ln[1] as Vector3) + HuntTable.BOARD])
	pc.title = "Cut the %s" % HuntDefs.label(sp).to_lower() if sp != "" else ""
	pc.names = []
	_sync_lines(pc, n, int(t.m), "%s|%d" % [sp, int(t.m)])


func vis_turn(q: Node3D) -> void:
	q.rotation.y = 0.0


## The gold bars of the open lines; a done line is a thin dark seam.
func _sync_lines(pc: Piece, n: int, mask: int, sig: String) -> void:
	if sig == pc.line_sig:
		return
	pc.line_sig = sig
	pc.mask = mask
	pc.aim = -1
	_clear(pc.line_root)
	pc.bars = []
	for i in mini(n, pc.lines.size()):
		var a: Vector3 = pc.lines[i][0]
		var b: Vector3 = pc.lines[i][1]
		var done := (mask >> i) & 1 == 1
		var bar := _bar(a, b, 0.012 if done else 0.03, SEAM if done else GOLD, 0.0 if done else 1.6)
		pc.line_root.add_child(bar)
		if done:
			pc.bars.append(null)
		else:
			pc.bars.append(bar)
			var dot := MeshInstance3D.new()      # where the knife starts
			var sm := SphereMesh.new()
			sm.radius = 0.035
			sm.height = 0.07
			sm.radial_segments = 10
			sm.rings = 5
			dot.mesh = sm
			dot.material_override = Toon.mat(GOLD, 0.0, 1.6)
			dot.position = a
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pc.line_root.add_child(dot)


func _bar(a: Vector3, b: Vector3, width: float, col: Color, glow: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.012, 1.0)
	mi.mesh = bm
	mi.material_override = Toon.mat(col, 0.0, glow)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lay(mi, a, b, 1.0)
	return mi


## Lay a unit bar from a towards b, covering the share k of the way.
func _lay(mi: Node3D, a: Vector3, b: Vector3, k: float) -> void:
	var d := b - a
	var ln := maxf(d.length() * k, 0.001)
	var dir := d.normalized() if d.length() > 0.001 else Vector3(0, 0, 1)
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(-dir, up), a + dir * ln * 0.5)
	mi.scale = Vector3(1.0, 1.0, ln)


func open_lines(pc: Piece) -> Array:
	var out: Array = []
	for i in pc.bars.size():
		if pc.bars[i] != null:
			out.append(i)
	return out


## The open line my camera looks at (nearest to the middle of the screen).
func _aimed(pc: Piece) -> int:
	var open := open_lines(pc)
	if open.is_empty():
		return -1
	if test_line >= 0:
		return test_line if open.has(test_line) else -1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return open[0]
	var o := cam.global_position
	var d := -cam.global_basis.z
	var best := -1
	var best_d := INF
	for i: int in open:
		var mid: Vector3 = pc.node.to_global(((pc.lines[i][0] as Vector3) + (pc.lines[i][1] as Vector3)) * 0.5)
		var along := (mid - o).dot(d)
		var off := (mid - (o + d * along)).length() if along > 0.0 else INF
		if off < best_d:
			best_d = off
			best = i
	return best if best >= 0 else open[0]


func _highlight(pc: Piece, li: int) -> void:
	if pc.aim == li:
		return
	pc.aim = li
	for i in pc.bars.size():
		var bar: MeshInstance3D = pc.bars[i]
		if bar != null and is_instance_valid(bar):
			var bm := bar.mesh as BoxMesh
			bm.size = Vector3(0.055 if i == li else 0.03, bm.size.y, bm.size.z)


# ------------------------------------------------------------------ E
func _prompt(p: Node, key: String) -> String:
	var pc: Piece = _pieces.get(key)
	var pl := p as Player
	if pc == null or pl == null:
		return ""
	if key.begins_with("t:"):
		return _table_prompt(pc, pl, int(key.substr(2)))
	var row := HuntExt.carcass(int(key.substr(2)))
	if row.is_empty():
		return ""
	var open := open_lines(pc)
	if not open.is_empty():
		if pl.carrying != "":
			return "Put down what you carry to use the knife (X)"
		if _cut.get("key", "") == key:
			return "%s: keep your aim on the knife for a clean cut" % pc.title
		var li := _aimed(pc)
		if li < 0:
			return ""
		_highlight(pc, li)
		var nm := String(pc.names[li]) if li < pc.names.size() else ""
		return "Hold E: %s - %s (%d of %d)    X: drag it" % [pc.title, nm, pc.bars.size() - open.size() + 1, pc.bars.size()]
	if int(row.st) != HuntDefs.PARTS:
		return ""
	var what := HuntExt.next_part(row)
	if what.is_empty():
		return ""
	if pl.carrying != "":
		return "%s - your hands are full" % String(what[1])
	return "E: Take %s" % String(what[1])


func _table_prompt(pc: Piece, pl: Player, ti: int) -> String:
	var t: Dictionary = HuntTable.tables[ti]
	var held := HuntExt.held_kind(pl.peer_id)
	var open := open_lines(pc)
	if String(t.sp) == "":
		if HuntDefs.quarter_species(held) != "":
			return "E: Lay the quarter on the board"
		if int(t.out) > 0:
			if pl.carrying != "":
				return "%d wrapped cuts on the table - your hands are full" % int(t.out)
			return "E: Pack %d wrapped cuts into a crate" % mini(int(t.out), HuntTable.CRATE)
		return "Butcher table: bring a quarter here"
	if open.is_empty():
		return ""
	if pl.carrying != "":
		return "Put down what you carry to use the knife (X)"
	if _cut.get("key", "") == pc.key:
		return "%s: keep your aim on the knife for a clean cut" % pc.title
	var li := _aimed(pc)
	if li < 0:
		return ""
	_highlight(pc, li)
	return "Hold E: %s - cut %d of %d" % [pc.title, pc.bars.size() - open.size() + 1, pc.bars.size()]


## X with empty hands by a whole or skinned carcass: drag it (9.2). Only runs on a key press.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("drop_item") or not _cut.is_empty():
		return
	var pl := _local()
	if pl == null or pl.carrying != "" or pl.state != "walk" or pl.seat_vehicle != null:
		return
	var best := ""
	var best_d := HuntDefs.CUT_REACH
	for key: String in _pieces:
		if not key.begins_with("c:"):
			continue
		var row := HuntExt.carcass(int(key.substr(2)))
		if row.is_empty() or int(row.st) == HuntDefs.PARTS:
			continue
		var d := (_pieces[key] as Piece).node.position.distance_to(pl.global_position)
		if d < best_d:
			best_d = d
			best = key
	if best != "":
		Game.request("hunt_lift", [int(best.substr(2))])
		get_viewport().set_input_as_handled()


func _press(p: Node, key: String) -> void:
	var pc: Piece = _pieces.get(key)
	var pl := p as Player
	if pc == null or pl == null or not pl.is_local:
		return
	var open := open_lines(pc)
	if key.begins_with("t:"):
		var ti := int(key.substr(2))
		var t: Dictionary = HuntTable.tables[ti]
		if String(t.sp) == "":
			if HuntDefs.quarter_species(HuntExt.held_kind(pl.peer_id)) != "":
				Game.request("hunt_table_put", [ti])
			elif int(t.out) > 0 and pl.carrying == "":
				Game.request("hunt_table_pack", [ti])
			return
	elif open.is_empty():
		Game.request("hunt_take", [int(key.substr(2))])
		return
	if open.is_empty() or pl.carrying != "" or not _cut.is_empty():
		return
	var li := _aimed(pc)
	if li < 0:
		return
	_cut = {"key": key, "line": li, "t": 0.0, "steady": 0.0, "total": 0.0, "bend": 0.0}
	Game.request("hunt_cut_start", [key, li])
	_knife(0, true)
	if pl.rig:
		pl.rig.play_emote("pick" if key.begins_with("c:") else "use")
	SoundDirector.at("pickup", pc.node.position, -4.0, 1.3)
	set_process(true)


# ------------------------------------------------------------------ the knife in motion
func _knife(peer: int, on: bool) -> Node3D:
	if not on:
		for d: Dictionary in [_knives, _trail]:
			if d.has(peer):
				if is_instance_valid(d[peer]):
					(d[peer] as Node).queue_free()
				d.erase(peer)
		return null
	if not _knives.has(peer):
		var k := Props.load_model(HuntDefs.DIR + "knife.glb", 1.5, 0.0)
		if k == null:
			k = Node3D.new()
		add_child(k)
		_knives[peer] = k
		var tr := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.016, 0.014, 1.0)
		tr.mesh = bm
		tr.material_override = Toon.mat(SEAM, 0.0)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tr)
		_trail[peer] = tr
	return _knives[peer]


## Put a knife and its seam at share t of a line.
func _place_knife(peer: int, pc: Piece, li: int, t: float) -> Vector3:
	var a: Vector3 = pc.node.to_global(pc.lines[li][0])
	var b: Vector3 = pc.node.to_global(pc.lines[li][1])
	var at := a.lerp(b, clampf(t, 0.0, 1.0))
	var k: Node3D = _knives.get(peer)
	if k and is_instance_valid(k):
		var dir := (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3(0, 0, 1)
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		# the blade leads along the line, the tip down in the cut
		k.global_transform = Transform3D(Basis.looking_at(-dir, up).rotated(dir.cross(up).normalized(), -0.6) * Basis.from_scale(Vector3.ONE * 1.5), at + Vector3(0, 0.17, 0) - dir * 0.25)
	var tr: MeshInstance3D = _trail.get(peer)
	if tr and is_instance_valid(tr):
		_lay(tr, a + Vector3(0, 0.004, 0), b + Vector3(0, 0.004, 0), clampf(t, 0.001, 1.0))
	return at


## How far my aim (the middle of the screen) passes from a point.
func _aim_off(at: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var o := cam.global_position
	var d := -cam.global_basis.z
	var along := (at - o).dot(d)
	return (at - (o + d * along)).length() if along > 0.0 else INF


## The butcher post: E is held for two seconds on "Butcher (cannot be undone)".
func begin_hold(animal_id: int) -> void:
	if not _cut.is_empty() or not _hold.is_empty() or animal_id <= 0:
		return
	_hold = {"id": animal_id, "t": 0.0}
	set_process(true)


func _process(delta: float) -> void:
	if _cut.is_empty() and _others.is_empty() and _hold.is_empty():
		set_process(false)
		return
	if not _hold.is_empty():
		var hp := _local()
		var post := HuntTable.post()
		var down := test_hold or Input.is_action_pressed("interact")
		if hp == null or post.is_empty() or not down or hp.state != "walk" or hp.global_position.distance_to(post[0]) > HuntTable.POST_REACH + 1.5:
			_hold = {}
			hud.end_cut(0)
		else:
			_hold.t = float(_hold.t) + delta
			hud.show_cut(float(_hold.t) / HuntTable.BUTCHER_HOLD, true)
			if float(_hold.t) >= HuntTable.BUTCHER_HOLD:
				Game.request("hunt_butcher", [int(_hold.id)])
				_hold = {}
				hud.end_cut(1)
				hud.dip()
				SoundDirector.at("thud", post[0], -3.0, 0.7)
	# friends' knives: they run at the plain speed until the host says the line is done or they let go
	for peer: int in _others.keys():
		var o: Dictionary = _others[peer]
		var opc: Piece = _pieces.get(String(o.key))
		o.t = float(o.t) + delta / HuntDefs.CUT_SECS
		if opc == null or float(o.t) > 1.6 or int(o.line) >= opc.lines.size() or (opc.mask >> int(o.line)) & 1 == 1:
			_others.erase(peer)
			_knife(peer, false)
			continue
		_place_knife(peer, opc, int(o.line), float(o.t))
	if _cut.is_empty():
		return
	var p := _local()
	var pc: Piece = _pieces.get(String(_cut.key))
	var li := int(_cut.line)
	var held := test_hold or Input.is_action_pressed("interact")
	if p == null or pc == null or not held or p.state != "walk" or p.carrying != "" or li >= pc.lines.size() or (pc.mask >> li) & 1 == 1 \
			or p.global_position.distance_to(pc.it.global_position) > HuntDefs.CUT_REACH:
		_end_cut(0)
		return
	var at := _place_knife(0, pc, li, float(_cut.t))
	var steady := (test_steady == 1) if test_steady >= 0 else _aim_off(at) < HuntDefs.STEADY_M
	_cut.total = float(_cut.total) + delta
	if steady:
		_cut.steady = float(_cut.steady) + delta
	_cut.t = float(_cut.t) + delta / (HuntDefs.CUT_CLEAN_SECS if steady else HuntDefs.CUT_SECS)
	_cut.bend = float(_cut.bend) + delta
	if float(_cut.bend) > 0.75 and p.rig:
		_cut.bend = 0.0
		p.rig.play_emote("pick" if String(_cut.key).begins_with("c:") else "use")
	hud.show_cut(float(_cut.t), steady)
	if float(_cut.t) >= 1.0:
		var clean := float(_cut.steady) >= float(_cut.total) * HuntDefs.CLEAN_SHARE
		Game.request("hunt_cut", [String(_cut.key), li, clean])
		stat_lines += 1
		if clean:
			stat_clean += 1
		_end_cut(2 if clean else 1)
		SoundDirector.at("chop", at, -6.0, 1.5)


## 0 = let go (the line stays open), 1 = done, 2 = done with a steady hand.
func _end_cut(how: int) -> void:
	if _cut.is_empty():
		return
	if how == 0:
		Game.request("hunt_cut_stop", [])
	_cut = {}
	_knife(0, false)
	hud.end_cut(how)


## Host -> everyone else: `peer` put the knife to a line (on) or let go (off).
@rpc("authority", "call_remote", "reliable")
func cut_fx(peer: int, key: String, line: int, on: bool) -> void:
	if not on:
		_others.erase(peer)
		_knife(peer, false)
		return
	var pc: Piece = _pieces.get(key)
	if pc == null or line < 0 or line >= pc.lines.size() or peer == Net.my_id():
		return
	_others[peer] = {"key": key, "line": line, "t": 0.0}
	_knife(peer, true)
	_place_knife(peer, pc, line, 0.0)
	var o := Game._player_node(peer) as Player
	if o and o.rig:
		o.rig.play_emote("pick" if key.begins_with("c:") else "use")
	set_process(true)


## The slim knife HUD and the area chip (one CanvasLayer of the hunt seat, redrawn only on a change).
class HuntHud extends CanvasLayer:
	var _view: _Draw
	var _font: Font
	var cut_t := -1.0
	var steady := false
	var word := ""
	var word_t := 0.0
	var zone := ""
	var wind := ""
	var _timer: Timer

	func _ready() -> void:
		layer = 6
		name = "HuntHud"
		_font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
		_view = _Draw.new()
		_view.hud = self
		_view.set_anchors_preset(Control.PRESET_FULL_RECT)
		_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_view)
		_timer = Timer.new()
		_timer.wait_time = 1.0
		_timer.timeout.connect(_look)
		add_child(_timer)
		_timer.start()

	## Once a second: am I in an area? (the chip with its name and the wind)
	func _look() -> void:
		var p := get_tree().get_first_node_in_group("local_player") as Node3D
		var z := HuntZones.zone_at(p.global_position) if p else ""
		var w := ""
		if z != "":
			w = HuntDefs.wind_name(HuntDefs.wind_to(Game.day, Game.hour()))
		if word_t > 0.0:
			word_t -= 1.0
			if word_t <= 0.0:
				word = ""
				_view.queue_redraw()
		if z != zone or w != wind:
			if z != "" and z != zone:
				Game.request("hunt_entered", [z])
			zone = z
			wind = w
			_view.queue_redraw()

	func show_cut(t: float, is_steady: bool) -> void:
		cut_t = t
		steady = is_steady
		_view.queue_redraw()

	func end_cut(how: int) -> void:
		cut_t = -1.0
		word = "Clean cut" if how == 2 else ""
		word_t = 2.0 if how == 2 else 0.0
		_view.queue_redraw()

	## The screen dips to black for half a second (the butcher post: nothing is shown).
	func dip() -> void:
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 0)
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		var tw := r.create_tween()
		tw.tween_property(r, "color:a", 1.0, 0.12)
		tw.tween_interval(0.3)
		tw.tween_property(r, "color:a", 0.0, 0.25)
		tw.tween_callback(r.queue_free)

	class _Draw extends Control:
		var hud: HuntHud

		func _draw() -> void:
			var h := hud
			var u := clampf(size.y / 1080.0, 0.6, 2.0)
			var c := size * 0.5
			var ink := Color("#2b3a8c")
			var paper := Color("#fdf8ec")
			var gold := Color("#e0b341")
			if h.cut_t >= 0.0:
				# a small ring in the middle of the screen: keep it on the knife; it fills as the line is cut
				var r := 15.0 * u
				draw_arc(c, r, 0.0, TAU, 40, Color(paper.r, paper.g, paper.b, 0.85), 2.5 * u, true)
				draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(h.cut_t, 0.0, 1.0), 40, gold if h.steady else ink, 4.0 * u, true)
				draw_circle(c, 2.2 * u, gold if h.steady else paper)
			if h.word != "":
				var fs := int(26 * u)
				var w := h._font.get_string_size(h.word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string_outline(h._font, c + Vector2(-w * 0.5, 54.0 * u), h.word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(6 * u), paper)
				draw_string(h._font, c + Vector2(-w * 0.5, 54.0 * u), h.word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold.darkened(0.25))
			if h.zone != "":
				# the area chip, top middle: a paw (wild area) or antlers (hunting ground), its name, the wind
				var wild := HuntZones.is_wild(h.zone)
				var text := HuntZones.label(h.zone)
				var sub := ("Wild area - wind from the %s" if wild else "Hunting ground - wind from the %s") % h.wind
				var fs2 := int(20 * u)
				var fs3 := int(14 * u)
				var tw := maxf(h._font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x, h._font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x)
				var bw := tw + 64.0 * u
				var box := Rect2(c.x - bw * 0.5, 14.0 * u, bw, 52.0 * u)
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(paper.r, paper.g, paper.b, 0.94)
				sb.set_corner_radius_all(int(10 * u))
				sb.border_color = gold if wild else ink
				sb.set_border_width_all(int(maxf(2.0, 2.0 * u)))
				draw_style_box(sb, box)
				var ic := box.position + Vector2(26.0 * u, 26.0 * u)
				if wild:
					draw_circle(ic + Vector2(0, 4.0 * u), 7.0 * u, ink)
					for k in 4:
						var a := -PI * 0.5 + (float(k) - 1.5) * 0.55
						draw_circle(ic + Vector2(cos(a), sin(a)) * 11.5 * u + Vector2(0, 4.0 * u), 3.4 * u, ink)
				else:
					for s: float in [-1.0, 1.0]:
						draw_line(ic + Vector2(s * 2.0, 10.0) * u, ic + Vector2(s * 9.0, -8.0) * u, ink, 2.6 * u, true)
						draw_line(ic + Vector2(s * 5.0, 2.0) * u, ic + Vector2(s * 12.0, 1.0) * u, ink, 2.2 * u, true)
						draw_line(ic + Vector2(s * 7.5, -4.0) * u, ic + Vector2(s * 3.0, -10.0) * u, ink, 2.2 * u, true)
				draw_string(h._font, box.position + Vector2(50.0 * u, 23.0 * u), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, ink)
				draw_string(h._font, box.position + Vector2(50.0 * u, 42.0 * u), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, ink.lightened(0.25))
