class_name ItemsWorld
extends Node3D
## Items seat: everything that LIES in the world, drawn and made usable cheaply.
##   - DRAWING: one MultiMesh per kind (a bucket of water and an empty bucket are two). Every row owns a block
##     of copies in it (a pile of planks: 40; a bucket: 1); a change rewrites only that row's block. Thousands
##     of placed things are a handful of draw calls and no nodes.
##   - SHADOWS: the kinds themselves cast none (every kind would be drawn again for every shadow split). ONE
##     more MultiMesh of plain boxes, one box per row in the size of its pile, casts the shadows of them all.
##   - USING: a small pool of interaction points (E) and of solid boxes that follows the player of THIS PC,
##     looked after five times a second and only while things lie around. Nothing runs per picture.
## The rows themselves live in ItemsExt (host-decided); this node only shows them.

const SPOTS := 6               # things you can use at once (the nearest)
const SOLIDS := 12             # things that are solid at once (the nearest big ones)
const SPOT_REACH := 4.5
const SOLID_REACH := 9.0
const SOLID_MIN_H := 0.3       # lower things are stepped over
const TICK := 0.2
const GRID_CELL := 8.0
const BedSlots := preload("res://scripts/ext/items/items_hud.gd")

var _keys: Dictionary = {}     # draw key ("wood", "bucket#1") -> state (see _state)
var _shade: MultiMesh = null   # the shadow boxes of all rows
var _shade_at: Dictionary = {} # row id -> its box number
var _shade_free: Array = []
var _shade_cap := 0
var _of_kind: Dictionary = {}  # kind -> {draw key: true}
var _dirty: Dictionary = {}
var _queued := false
var _spots: Array = []
var _person: PersonSpot = null
var _solids: Array = []
var _solid_rids: Array[RID] = []
var _timer: Timer
var _last_me := Vector3.INF
var _last_seq := -1
var _sound_at := Vector3.INF
var _mute := false
var _grid: Dictionary = {}      # Vector2i(8 m cell) -> [row id, ...] of things lying there
var _grid_seq := -1
var _slots_hud: Control = null   # the bed and trailer slots on the play screen (BedSlots)


func _ready() -> void:
	ItemsExt.hub = self
	for i in SPOTS:
		var s := Spot.new()
		s.name = "ItemSpot%d" % i
		add_child(s)
		s.add_to_group("interactable")
		s.position = Vector3(0, -500, 0)
		_spots.append(s)
	for i in SOLIDS:
		var sb := StaticBody3D.new()
		sb.name = "ItemSolid%d" % i
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.disabled = true
		sb.add_child(cs)
		add_child(sb)
		sb.position = Vector3(0, -500, 0)
		_solids.append(sb)
		_solid_rids.append(sb.get_rid())
	_shade = MultiMesh.new()
	_shade.transform_format = MultiMesh.TRANSFORM_3D
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	_shade.mesh = unit_box
	var shade_node := MultiMeshInstance3D.new()
	shade_node.name = "ItemShadows"
	shade_node.multimesh = _shade
	shade_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shade_node)
	_timer = Timer.new()
	_timer.wait_time = TICK
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_person = PersonSpot.new()
	_person.name = "ItemPersonSpot"
	add_child(_person)
	_person.add_to_group("interactable")
	_person.position = Vector3(0, -500, 0)
	var ghost := ItemsPlace.new()
	ghost.name = "ItemsPlace"
	add_child(ghost)
	Game.vehicles_changed.connect(_on_vehicles_changed)
	Game.state_loaded.connect(_on_vehicles_changed)
	Game.carry_changed_for.connect(_on_carry)
	rebuild_all()
	_on_vehicles_changed()


func _exit_tree() -> void:
	if ItemsExt.hub == self:
		ItemsExt.hub = null
	if _slots_hud != null and is_instance_valid(_slots_hud):
		_slots_hud.queue_free()


## The slots panel of the vehicle the player of this PC stands at or drives (made on first need).
func _tick_slots(me: Player) -> void:
	var names := BedSlots.wanted(me)
	if _slots_hud == null or not is_instance_valid(_slots_hud):
		if names.is_empty():
			return
		var ui := get_tree().get_first_node_in_group("game_ui")
		if ui == null or ui.get("hud") == null:
			return
		_slots_hud = BedSlots.new()
		(_slots_hud as BedSlots).setup(ui)
		(ui.hud as Control).add_child(_slots_hud)
	(_slots_hud as BedSlots).show_for(names)


func solid_rids() -> Array[RID]:
	return _solid_rids


## Somebody's hands changed: the host lets a helper go when the load is gone; this PC looks around again.
func _on_carry(peer: int, item: String) -> void:
	ItemsExt.on_carry_changed(peer, item)
	on_people()


## An offer came or went, or hands changed: the look-around runs while there is anything to look for.
func on_people() -> void:
	_last_seq = -1
	_wake()
	_tick()


func _wake() -> void:
	var needed := not ItemsExt.rows.is_empty() or not Game.carry.is_empty() or not ItemsExt.offers.is_empty()
	if needed and _timer.is_stopped():
		_timer.start()
	elif not needed and not _timer.is_stopped():
		_timer.stop()
		if _slots_hud != null and is_instance_valid(_slots_hud):
			(_slots_hud as BedSlots).show_for([])


## Vehicles appeared (a new world, a late join, a bought car): their loads are drawn once the cars stand.
func _on_vehicles_changed() -> void:
	if ItemsExt.by_veh.is_empty() or not is_inside_tree():
		return
	await get_tree().create_timer(0.5).timeout
	if not is_inside_tree():
		return
	for vn: String in ItemsExt.by_veh:
		_dirty["v:" + vn] = true
	if not _queued:
		_queued = true
		_redraw.call_deferred()


# ------------------------------------------------------------------ drawing
## ItemsExt: these kinds (or "v:<vehicle>" beds) changed.
func on_changed(touched: Dictionary) -> void:
	for k: Variant in touched:
		_dirty[String(k)] = true
	if not _queued:
		_queued = true
		_redraw.call_deferred()


func rebuild_all() -> void:
	for k: String in _of_kind.keys():
		_dirty[k] = true
	for k: String in ItemsExt.by_kind:
		_dirty[k] = true
	for vn: String in ItemsExt.by_veh:
		_dirty["v:" + vn] = true
	_mute = true
	_redraw()


## A kind got a new row (another model, another pile): its old pictures are thrown away.
func forget_kind(kind: String) -> void:
	for key: String in (_of_kind.get(kind, {}) as Dictionary).keys():
		var st: Dictionary = _keys[key]
		(st.mmi as Node).queue_free()
		_keys.erase(key)
	_of_kind.erase(kind)


func _redraw() -> void:
	_queued = false
	var beds: Array = []
	for k: String in _dirty:
		if k.begins_with("v:"):
			beds.append(k.substr(2))
		else:
			_draw_kind(k)
	_dirty = {}
	for vn: String in beds:
		ItemsBed.redraw(self, vn)
	_last_seq = -1
	_wake()
	_tick()
	if _sound_at != Vector3.INF:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if not _mute and cam != null and cam.global_position.distance_to(_sound_at) < 30.0:
			SoundDirector.at("pop", _sound_at)
		_sound_at = Vector3.INF
	_mute = false


static func _key_of(kind: String, row: Dictionary, data: int) -> String:
	return "%s#%d" % [kind, data] if (row.get("data_models", {}) as Dictionary).has(data) or kind.begins_with("food:") else kind


func _state(key: String, kind: String, row: Dictionary, data: int) -> Dictionary:
	if _keys.has(key):
		return _keys[key]
	var block := ItemsDefs.shown(kind, 9999)
	var lay: Array = []
	for i in block:
		lay.append(ItemsDefs.pile_xform(row, i) if block > 1 else Transform3D())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ItemsDefs.mesh(kind, data)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Items_" + key.replace(":", "_").replace("#", "_")
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the shadow boxes do it (see the top)
	add_child(mmi)
	var st := {"mmi": mmi, "mm": mm, "block": block, "lay": lay, "cap": 0, "free": [], "at": {}, "sig": {}, "kind": kind}
	_keys[key] = st
	if not _of_kind.has(kind):
		_of_kind[kind] = {}
	_of_kind[kind][key] = true
	return st


func _draw_kind(kind: String) -> void:
	var row := ItemsDefs.row(kind)
	var seen: Dictionary = {}
	if not row.is_empty():
		for id: int in (ItemsExt.by_kind.get(kind, {}) as Dictionary):
			var r: Array = ItemsExt.rows[id]
			if String(r[ItemsExt.I_WHERE]) != "":
				continue
			var data := int(r[ItemsExt.I_DATA])
			var key := _key_of(kind, row, data)
			var st := _state(key, kind, row, data)
			seen[id] = key
			var sig: Array = [int(r[ItemsExt.I_QTY]), float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]), float(r[ItemsExt.I_YAW])]
			if (st.at as Dictionary).has(id):
				if st.sig[id] != sig:
					st.sig[id] = sig
					_write(st, int(st.at[id]), r)
				continue
			if (st.free as Array).is_empty():
				_grow(st)
			var bi := int((st.free as Array).pop_back())
			st.at[id] = bi
			st.sig[id] = sig
			_write(st, bi, r)
	for key: String in (_of_kind.get(kind, {}) as Dictionary):
		var st2: Dictionary = _keys[key]
		for id: int in (st2.at as Dictionary).keys():
			if seen.get(id, "") != key:
				var bi2 := int(st2.at[id])
				var s: Array = st2.sig[id]
				var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(float(s[1]), float(s[2]), float(s[3])))
				for i in int(st2.block):
					(st2.mm as MultiMesh).set_instance_transform(bi2 * int(st2.block) + i, gone)
				(st2.at as Dictionary).erase(id)
				(st2.sig as Dictionary).erase(id)
				(st2.free as Array).append(bi2)
				_sound_at = gone.origin
				if not seen.has(id):
					_shade_drop(id, gone.origin)


## More room in a kind's MultiMesh (twice as many blocks): everything in it is written again.
func _grow(st: Dictionary) -> void:
	var old := int(st.cap)
	var cap := maxi(4, old * 2)
	var mm: MultiMesh = st.mm
	mm.instance_count = cap * int(st.block)
	for bi in range(cap - 1, old - 1, -1):
		(st.free as Array).append(bi)
	st.cap = cap
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var first := Vector3.ZERO
	for id: int in (st.at as Dictionary):
		if ItemsExt.rows.has(id):
			first = ItemsExt._row_pos(ItemsExt.rows[id])
			break
	none.origin = first
	for i in mm.instance_count:
		mm.set_instance_transform(i, none)
	for id: int in (st.at as Dictionary):
		if ItemsExt.rows.has(id):
			_write(st, int(st.at[id]), ItemsExt.rows[id])


func _write(st: Dictionary, bi: int, r: Array) -> void:
	var pos := ItemsExt._row_pos(r)
	var base := Transform3D(Basis(Vector3.UP, float(r[ItemsExt.I_YAW])), pos)
	var block := int(st.block)
	var mm: MultiMesh = st.mm
	var n := ItemsDefs.shown(String(st.kind), int(r[ItemsExt.I_QTY]))
	var lay: Array = st.lay
	var off := bi * block
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), pos)
	for i in block:
		mm.set_instance_transform(off + i, base * (lay[i] as Transform3D) if i < n else gone)
	_sound_at = pos
	_shade_write(r, base)


## The shadow box of a row: as big as its pile, a little slimmer so the shadow hugs it.
func _shade_write(r: Array, base: Transform3D) -> void:
	var id := int(r[ItemsExt.I_ID])
	if not _shade_at.has(id):
		if _shade_free.is_empty():
			var old := _shade_cap
			_shade_cap = maxi(32, old * 2)
			var keep: Array = []
			for i in old:
				keep.append(_shade.get_instance_transform(i))
			_shade.instance_count = _shade_cap
			var none := Transform3D(Basis.from_scale(Vector3.ZERO), base.origin)
			for i in _shade_cap:
				_shade.set_instance_transform(i, keep[i] if i < old else none)
			for i in range(_shade_cap - 1, old - 1, -1):
				_shade_free.append(i)
		_shade_at[id] = int(_shade_free.pop_back())
	var box := ItemsDefs.pile_box(String(r[ItemsExt.I_KIND]), int(r[ItemsExt.I_QTY]))
	var size := Vector3(maxf(0.05, box.size.x * 0.9), maxf(0.03, box.size.y * 0.96), maxf(0.05, box.size.z * 0.9))
	_shade.set_instance_transform(int(_shade_at[id]), base * Transform3D(Basis.from_scale(size), box.get_center()))


func _shade_drop(id: int, at: Vector3) -> void:
	if _shade_at.has(id):
		var i := int(_shade_at[id])
		_shade.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		_shade_at.erase(id)
		_shade_free.append(i)


## How many copies are drawn right now (tests).
func drawn(kind: String) -> int:
	var n := 0
	for key: String in (_of_kind.get(kind, {}) as Dictionary):
		var st: Dictionary = _keys[key]
		for id: int in (st.at as Dictionary):
			n += ItemsDefs.shown(kind, int((st.sig[id] as Array)[0]))
	return n


func draw_kinds() -> int:
	var n := 0
	for key: String in _keys:
		if not (_keys[key].at as Dictionary).is_empty():
			n += 1
	return n


# ------------------------------------------------------------------ the points you use and the solid boxes
func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player if is_inside_tree() else null


## The ids of things lying within reach of pos, from a coarse grid of 8 m cells (made again only when the rows
## changed, so walking about with hundreds of things around costs a few cells, not every row).
func _ids_near(pos: Vector3) -> Array:
	if _grid_seq != ItemsExt.seq:
		_grid_seq = ItemsExt.seq
		_grid.clear()
		for id: int in ItemsExt.rows:
			var r: Array = ItemsExt.rows[id]
			if String(r[ItemsExt.I_WHERE]) != "":
				continue
			var key := Vector2i(floori(float(r[ItemsExt.I_X]) / GRID_CELL), floori(float(r[ItemsExt.I_Z]) / GRID_CELL))
			if not _grid.has(key):
				_grid[key] = []
			(_grid[key] as Array).append(id)
	var out: Array = []
	var x0 := floori((pos.x - SOLID_REACH) / GRID_CELL)
	var x1 := floori((pos.x + SOLID_REACH) / GRID_CELL)
	var z0 := floori((pos.z - SOLID_REACH) / GRID_CELL)
	var z1 := floori((pos.z + SOLID_REACH) / GRID_CELL)
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var c: Variant = _grid.get(Vector2i(cx, cz))
			if c != null:
				out.append_array(c as Array)
	return out


func _tick() -> void:
	var me := _local()
	if me == null:
		return
	var here := me.global_position
	_tick_slots(me)
	var people := not Game.carry.is_empty() or not ItemsExt.offers.is_empty()
	if people or _person.mode != "":
		_tick_people(me)
	if ItemsExt.seq == _last_seq and here.distance_squared_to(_last_me) < 0.09:
		return
	_last_seq = ItemsExt.seq
	_last_me = here
	var near: Array = []      # [d2, id]
	var big: Array = []
	var r2 := SPOT_REACH * SPOT_REACH
	var s2 := SOLID_REACH * SOLID_REACH
	for id: int in _ids_near(here):
		var r: Array = ItemsExt.rows.get(id, [])
		if r.is_empty() or String(r[ItemsExt.I_WHERE]) != "":
			continue
		var dx := float(r[ItemsExt.I_X]) - here.x
		var dz := float(r[ItemsExt.I_Z]) - here.z
		var d := dx * dx + dz * dz
		if d > s2 or absf(float(r[ItemsExt.I_Y]) - here.y) > 3.0:
			continue
		if d <= r2:
			near.append([d, id])
		big.append([d, id])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in SPOTS:
		var s: Spot = _spots[i]
		if i < near.size():
			var r: Array = ItemsExt.rows[int(near[i][1])]
			var box := ItemsDefs.pile_box(String(r[ItemsExt.I_KIND]), int(r[ItemsExt.I_QTY]))
			s.item_id = int(r[ItemsExt.I_ID])
			s.interact_radius = 1.9 + maxf(box.size.x, box.size.z) * 0.5
			s.global_position = ItemsExt._row_pos(r) + Vector3(0, minf(box.size.y * 0.5, 0.9), 0)
		elif s.item_id != 0:
			s.item_id = 0
			s.position = Vector3(0, -500, 0)
	# solid boxes: the nearest things that are tall enough to walk into (never while you sit in a vehicle)
	var k := 0
	if me.seat_vehicle == null:
		big.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for e: Array in big:
			if k >= SOLIDS:
				break
			var r: Array = ItemsExt.rows[int(e[1])]
			var box := ItemsDefs.pile_box(String(r[ItemsExt.I_KIND]), int(r[ItemsExt.I_QTY]))
			if box.size.y < SOLID_MIN_H:
				continue
			var sb: StaticBody3D = _solids[k]
			var cs := sb.get_child(0) as CollisionShape3D
			(cs.shape as BoxShape3D).size = Vector3(maxf(0.1, box.size.x - 0.1), box.size.y, maxf(0.1, box.size.z - 0.1))
			cs.disabled = false
			sb.global_transform = Transform3D(Basis(Vector3.UP, float(r[ItemsExt.I_YAW])), ItemsExt._row_pos(r)) * Transform3D(Basis(), box.get_center())
			k += 1
	for i in range(k, SOLIDS):
		var sb2: StaticBody3D = _solids[i]
		var cs2 := sb2.get_child(0) as CollisionShape3D
		if not cs2.disabled:
			cs2.disabled = true
			sb2.position = Vector3(0, -500, 0)


## The one point for things between PLAYERS: take what a friend offers, help carry his heavy thing, or
## (holding something yourself) the friend you could hand it to.
func _tick_people(me: Player) -> void:
	var my_id := me.peer_id
	var mode := ""
	var other: Player = null
	var o: Array = ItemsExt.offers.get(my_id, [])
	if o.size() == 3 and Time.get_ticks_msec() <= int(o[2]):
		mode = "accept"
		_person.peer = int(o[0])
		_person.word = String(o[1])
		_person.global_position = me.global_position - me.global_transform.basis.z * 0.45 + Vector3(0, 0.6, 0)
	elif me.seat_vehicle == null:
		if me.carrying == "":
			# a friend close by who pushes a heavy thing alone
			for n: Node in get_tree().get_nodes_in_group("players"):
				var pl := n as Player
				if pl != null and pl != me and ItemsCarry.is_heavy(pl.carrying) and pl.global_position.distance_to(me.global_position) < 3.2 and ItemsExt.helper_of(pl.peer_id) == 0:
					other = pl
					mode = "help"
					break
		elif not me.carrying.begins_with("help:"):
			other = ItemsCarry.friend_near(me, ItemsExt.REACH_GIVE)
			if other != null:
				mode = "give"
		if other != null:
			_person.peer = other.peer_id
			_person.word = other.carrying if mode == "help" else me.carrying
			_person.global_position = other.global_position + Vector3(0, 1.0, 0)
			if mode == "help":
				# just in front of you towards the friend: looking at him, E helps (and does not pick up the
				# sack lying at his feet); looking at something else close by, E is about that thing
				var to := other.global_position - me.global_position
				to.y = 0.0
				_person.global_position = me.global_position + to.normalized() * minf(0.6, to.length()) + Vector3(0, 0.5, 0)
	if mode == "" and _person.mode != "":
		_person.position = Vector3(0, -500, 0)
	_person.mode = mode
	if ItemsExt.offers.has(my_id) and mode != "accept":
		ItemsExt.offers.erase(my_id)      # it ran out


## What E would do with item `id` for player p: ["take" / "add" / "", the line to show].
static func use_of(p: Player, id: int) -> Array:
	if p == null or p.seat_vehicle != null:
		return ["", ""]
	return use_line(p, p.carrying, p.display_name, id)


## The same for a player described by what he holds and his name (rule checks have no player: p may be null).
## Answers: "use" (the kind's own action), "store", "take", "add" or "".
static func use_line(p: Player, carrying: String, my_name: String, id: int) -> Array:
	var r: Array = ItemsExt.rows.get(id, [])
	if r.is_empty() or String(r[ItemsExt.I_WHERE]) != "":
		return ["", ""]
	var kind := String(r[ItemsExt.I_KIND])
	var row := ItemsDefs.row(kind)
	if row.is_empty():
		return ["", ""]
	var qty := int(r[ItemsExt.I_QTY])
	var data := int(r[ItemsExt.I_DATA])
	var counted := bool(row.counted)
	var hm := ItemsDefs.hand_max(kind)
	var pm := ItemsDefs.pile_max(kind)
	var who := ""
	var f: Array = ItemsExt.from.get(id, [])
	if f.size() == 2 and Time.get_ticks_msec() < int(f[1]) and String(f[0]) != "" and String(f[0]) != my_name:
		who = " (from %s)" % String(f[0])
	var h := ItemsDefs.from_carry(carrying)
	var fixed := bool(row.get("fixed", false))
	# a kind with an E of its own (another seat's chair, chest, carcass, butcher table ...)
	var pf: Variant = row.get("prompt")
	if pf is Callable and (pf as Callable).is_valid():
		var own := String((pf as Callable).call(p, r))
		if own != "":
			return ["use", own if (fixed or not h.is_empty()) else own + "   (hold E: pick it up)"]
	if bool(row.get("storage", false)) and carrying.begins_with("item:") and not h.is_empty() and ItemsExt.storable(String(h[0])) != "":
		return ["store", "E: Put %s into the ranch storage" % ItemsDefs.text(String(h[0]), int(h[1]), int(h[2]))]
	if fixed:
		return ["", ""]
	if h.is_empty():
		if counted and qty > hm:
			return ["take", "E: Take %s (pile of %d)%s" % [ItemsDefs.text(kind, hm, data), qty, who]]
		var verb := "Push" if String(row["size"]) == "heavy" else "Pick up"
		return ["take", "E: %s %s%s" % [verb, ItemsDefs.text(kind, qty, data, "the"), who]]
	if String(h[0]) != kind or int(h[2]) != data or not counted or not carrying.begins_with("item:"):
		return ["", ""]
	if pm > 1 and qty < pm:
		return ["add", "E: Add your %s to the pile (%d of %d)" % [ItemsDefs.text(kind, int(h[1]), data), qty, pm]]
	if int(h[1]) < hm:
		return ["take", "E: Take %s more" % ItemsDefs.text(kind, mini(qty, hm - int(h[1])), data)]
	return ["", ""]


## Runs the kind's own "use" for item `id` (on the PC of the player who pressed E). false = it has none.
static func do_use(p: Player, id: int) -> bool:
	var r: Array = ItemsExt.rows.get(id, [])
	if r.is_empty():
		return false
	var uf: Variant = ItemsDefs.row(String(r[ItemsExt.I_KIND])).get("use")
	if uf is Callable and (uf as Callable).is_valid():
		(uf as Callable).call(p, r)
		return true
	return false


class PersonSpot extends Node3D:
	var mode := ""          # "" / "accept" / "help" / "give"
	var peer := 0
	var word := ""
	var interact_radius := 3.2

	func get_prompt(_p: Node) -> String:
		var h := ItemsCarry.parsed(word)
		var what := ItemsDefs.text(String(h[0]), int(h[1]), int(h[2]), "the") if not h.is_empty() else "it"
		match mode:
			"accept":
				return "E: Take %s from %s" % [what, Net.player_name(peer)]
			"help":
				return "E: Help %s carry %s" % [Net.player_name(peer), what]
			"give":
				return "G: Give %s %s" % [Net.player_name(peer), what]
		return ""

	func interact(_p: Node) -> void:
		match mode:
			"accept":
				Game.request("items_accept")
			"help":
				Game.request("items_help", [peer])
			"give":
				Game.request("items_give", [peer])


class Spot extends Node3D:
	var item_id := 0
	var interact_radius := 2.4

	func get_prompt(p: Node) -> String:
		if item_id == 0:
			return ""
		if not ItemsExt.offers.is_empty() and ItemsExt.offers.has(Net.my_id()):
			return ""      # a friend holds something out to you: E takes that first
		return String(ItemsWorld.use_of(p as Player, item_id)[1])

	func interact(p: Node) -> void:
		var pl := p as Player
		var what := String(ItemsWorld.use_of(pl, item_id)[0])
		var id := item_id
		if what == "take":
			Game.request("items_take", [id])
		elif what == "add":
			Game.request("items_add", [id])
		elif what == "store":
			Game.request("items_store")
		elif what == "use":
			var r: Array = ItemsExt.rows.get(id, [])
			if r.is_empty():
				return
			if bool(ItemsDefs.row(String(r[ItemsExt.I_KIND])).get("fixed", false)) or pl.carrying != "":
				ItemsWorld.do_use(pl, id)
				return
			# let go of E quickly: use it. Keep E down for half a second: pick it up instead.
			var t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 450:
				await get_tree().process_frame
				if not is_instance_valid(pl):
					return
				if not Input.is_action_pressed("interact"):
					ItemsWorld.do_use(pl, id)
					return
			Game.request("items_take", [id])
