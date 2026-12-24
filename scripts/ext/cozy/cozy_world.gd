class_name CozyWorld
extends Node3D
## Cozy seat, the one node in the world (on every PC): "you can go into every building".
##  - DOORS: every ordinary building of the new map (plan_lots.gd info: house, flat, office, shop, workshop, and
##    each shop bay of a city block) plus Hearth & Home. Doors are looked up in a grid four times a second around
##    the local player and get one of three pooled E points - nothing per door in the scene tree.
##  - ROOMS: E at a door fades to black, builds that building's room (CozyRooms) at its own slot far outside the
##    map, puts you inside, fades back. Leaving fades, puts you on the step outside the door, frees the room.
##    Every PC builds only the room its own player is in; the slot comes from the door's place in the sorted
##    door list, so friends in the same building meet in the same room, friends in different ones never see each
##    other, and outside everyone sees a friend step through a door and back (their position is synced as always).
##  - Furniture lights (lit lamps and stoves from the item rows), the sit hold, Hearth & Home's shop front and
##    the buy points in its showroom.

const ORIGIN := Vector3(-4200.0, 0.0, -4200.0)
const SLOT := 40.0
const ROW := 32
const CELL := 12.0
const NEAR := 4.0
const FAMILIES := ["small house", "big house", "flat", "office", "shop", "workshop"]
const STORE_KEY := "furniture"

static var inst: CozyWorld = null

var doors: Array = []            # [{key, pos, yaw, family, info, label}]
var _by_key: Dictionary = {}     # key -> index in doors
var _grid: Dictionary = {}       # Vector2i -> [door index]
var _indexed := false
var _pool: Array = []            # Interactable
var _scan_t := 0.0
var _rooms: Dictionary = {}      # key -> Node3D (built here)
var current := ""                # key of the room the local player is in ("" = outside)
var _busy := false
var _fade: ColorRect = null
var _world: Node = null
var _snow_was := true
var _fog_was := true
# furniture lights
var _seq := -1
var _lights: Dictionary = {}     # item id -> Node3D
var _light_t := 0.0
# sitting
var _sitter: Player = null
var _sit_pos := Vector3.ZERO
var _sit_mask := 0
var _sit_grace := 0.0


func _ready() -> void:
	inst = self
	name = "CozyWorld"
	_world = get_tree().get_first_node_in_group("world")
	for i in 3:
		var it := Interactable.make(self, Vector3(0, -500, 0), 1.7, _door_prompt.bind(i), _door_use.bind(i), "CozyDoor%d" % i)
		it.set_meta("door", -1)
		_pool.append(it)
	var cl := CanvasLayer.new()
	cl.layer = 90
	add_child(cl)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.04, 0.03, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fade)
	CozyStore.build_front(self)
	set_physics_process(false)


func _exit_tree() -> void:
	if inst == self:
		inst = null


# ============================================================================== the door list
## Every PC makes the same list: the store first, then the lots sorted by id.
func _index() -> void:
	_indexed = true
	doors.clear()
	_by_key.clear()
	_grid.clear()
	var sp := CozyStore.door()
	if sp.size() == 2:
		_add_door({"key": STORE_KEY, "pos": sp[0], "yaw": float(sp[1]), "family": "furniture", "info": {"shop_name": "Hearth & Home"}, "label": "Hearth & Home"})
	var path := "res://scripts/mapplan/plan_lots.gd"
	if not MapPlan.on() or not ResourceLoader.exists(path):
		return
	var all: Dictionary = (load(path) as GDScript).call("all_info")
	var ids := all.keys()
	ids.sort()
	for id: String in ids:
		var row: Dictionary = all[id]
		var fam := String(row.get("family", ""))
		if not (fam in FAMILIES) or not (row.get("door") is Vector3):
			continue
		# a city block follows the name on its sign: Apartments / Lofts / Court / House / Hotel are homes (a
		# stairwell with doors), Building / Chambers are offices
		var bname := String(row.get("building_name", ""))
		if fam in ["flat", "office"] and bname != "":
			fam = "office" if (bname.ends_with("Building") or bname.ends_with("Chambers")) else "flat"
		var door: Vector3 = row["door"]
		var yaw := float(row.get("yaw", 0.0))
		var addr := String(row.get("address", ""))
		var label := ""
		match fam:
			"shop", "workshop":
				label = String(row.get("shop_name", ""))
			"flat":
				label = bname if bname != "" else "the flats" + (" at " + addr if addr != "" else "")
			"office":
				label = String(row.get("building_name", "")) if String(row.get("building_name", "")) != "" else "the offices"
			_:
				label = addr
		var shops: Array = row.get("shops", [])
		if fam in ["flat", "office"] and not shops.is_empty() and row.get("size") is Vector3:
			# a city block: the entrance in the middle bay, a shop in every other bay
			var bays := shops.size() + 1
			var bw := (row["size"] as Vector3).x / float(bays)
			var b := Basis(Vector3.UP, yaw)
			var k := 0
			for i in bays:
				var bx := -(row["size"] as Vector3).x * 0.5 + bw * (float(i) + 0.5)
				if i == bays / 2:
					door = row["door"] + b * Vector3(bx, 0, 0)
					continue
				var sh: Dictionary = shops[k] if shops[k] is Dictionary else {}
				k += 1
				var info := row.duplicate()
				info["shop_name"] = String(sh.get("name", "Shop"))
				info["shop_kind"] = String(sh.get("kind", "shop"))
				_add_door({"key": "%s:b%d" % [id, i], "pos": row["door"] + b * Vector3(bx, 0, 0), "yaw": yaw, "family": "shop", "info": info, "label": info["shop_name"]})
		_add_door({"key": id, "pos": door, "yaw": yaw, "family": fam, "info": row, "label": label})
	print("[cozy] %d doors indexed (%d lots with a building)" % [doors.size(), all.size()])


func _add_door(d: Dictionary) -> void:
	var i := doors.size()
	d["slot"] = i
	doors.append(d)
	_by_key[String(d.key)] = i
	var p: Vector3 = d.pos
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if not _grid.has(c):
		_grid[c] = []
	(_grid[c] as Array).append(i)


## Where the room of door i stands (its floor middle).
static func slot_pos(i: int) -> Vector3:
	return ORIGIN + Vector3(float(i % ROW) * SLOT, 0.0, float(i / ROW) * SLOT)


## Which door's room holds this point (-1 = none: out in the world).
static func slot_of(pos: Vector3) -> int:
	var q := pos - ORIGIN
	var ix := roundi(q.x / SLOT)
	var iz := roundi(q.z / SLOT)
	if ix < 0 or ix >= ROW or iz < 0 or absf(q.x - float(ix) * SLOT) > SLOT * 0.45 or absf(q.z - float(iz) * SLOT) > SLOT * 0.45 or absf(pos.y) > 30.0:
		return -1
	return iz * ROW + ix


const NO_LEAVE := "Nothing can be left here - this room is only a visit. Take it outside."


## Where things go that are set down in a town room: [point on the doorstep outside, yaw] ([] = unknown).
static func doorstep(pos: Vector3) -> Array:
	var s := slot_of(pos)
	if s < 0 or inst == null or s >= inst.doors.size():
		return []
	var d: Dictionary = inst.doors[s]
	var yaw := float(d.yaw)
	var p: Vector3 = (d.pos as Vector3) + Basis(Vector3.UP, yaw) * Vector3(0.8, 0, 1.4)
	p.y = maxf(p.y, MapPlan.surface_height(p.x, p.z) if MapPlan.on() else MapBuilder.height(p.x, p.z)) + 0.3
	return [p, yaw]


## The ground round a point made solid now (the new map keeps it solid only near players): behind the fade,
## before a player is put out on a doorstep after a while far away in a room.
static func settle_ground(at: Vector3) -> void:
	var path := "res://scripts/mapplan/plan_ground.gd"
	if MapPlan.on() and ResourceLoader.exists(path):
		(load(path) as GDScript).call("settle", at, 80.0, 30.0)


## The door outside of the room that holds pos (pos itself when it is out in the world).
static func outside_of(pos: Vector3) -> Vector3:
	var s := slot_of(pos)
	if s < 0 or inst == null or s >= inst.doors.size():
		return pos
	return inst.doors[s].pos


## Is this point inside one of the cozy rooms (any PC)?
static func inside(pos: Vector3) -> bool:
	return slot_of(pos) >= 0


# ============================================================================== every frame (cheap)
func _process(delta: float) -> void:
	if not _indexed:
		if not Game.active:
			return
		_index()
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_scan()
	if not _others.is_empty():
		_friends_fast()
	if _person != null:
		_tick_person(delta)
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = 0.5
		if ItemsExt.seq != _seq:
			_seq = ItemsExt.seq
			_refresh_lights()
		_cozy_warmth()


func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _scan() -> void:
	var p := _local()
	if p == null:
		return
	var pos := p.global_position
	_friends(p)
	# a player found inside a room he is not known to be in (a save, a teleport): out through its door
	if not _busy:
		var s := slot_of(pos)
		if s >= 0 and current == "" and s < doors.size():
			_put_outside(p, s)
			return
		if s < 0 and current != "":
			_left_room()
	var near: Array = []
	if current == "":
		var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for i: int in _grid.get(c + Vector2i(dx, dz), []):
					var dp: Vector3 = doors[i].pos
					var d := Vector2(dp.x - pos.x, dp.z - pos.z).length()
					if d < NEAR and absf(dp.y - pos.y) < 3.0:
						near.append([d, i])
		near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for k in _pool.size():
		var it: Interactable = _pool[k]
		if k < near.size():
			var i := int(near[k][1])
			it.set_meta("door", i)
			it.global_position = (doors[i].pos as Vector3) + Vector3(0, 1.0, 0)
		elif int(it.get_meta("door", -1)) != -1:
			it.set_meta("door", -1)
			it.global_position = Vector3(0, -500, 0)


## Friends: a door sound where one steps in or out, and a friend in ANOTHER room (or out in the world while
## we are inside) is not drawn - only who shares your room is seen in it.
var _friend_slot: Dictionary = {}    # peer -> slot (-1 outside)
var _friend_at: Dictionary = {}      # peer -> last position outside


var _others: Array = []             # remote players (refreshed four times a second)
var _mine := -1


## Every frame, only a few numbers per friend: a friend whose next position is in another room than ours
## (or who is on the way between the world and a room) is hidden at once, so nobody is seen flying there.
func _friends_fast() -> void:
	for o in _others:   # untyped: a friend who just left is a freed instance, which a typed loop variable cannot hold
		if not is_instance_valid(o):
			continue
		var f := o as Player
		if f == null:
			continue
		var snaps: Array = f.get("_snaps")
		var to := slot_of((snaps[-1][1] as Vector3)) if not snaps.is_empty() else slot_of(f.global_position)
		if to != _mine or slot_of(f.global_position) != _mine:
			if f.visible:
				f.visible = false
				f.set_meta("cozy_hid", true)
		elif not f.visible and f.has_meta("cozy_hid"):
			f.visible = true
			f.remove_meta("cozy_hid")


func _friends(me: Player) -> void:
	var mine := slot_of(me.global_position)
	_mine = mine
	_others.clear()
	for o in get_tree().get_nodes_in_group("players"):
		var f := o as Player
		if f == null or f == me:
			continue
		_others.append(f)
		var fp := f.global_position
		var s := slot_of(fp)
		var was := int(_friend_slot.get(f.peer_id, -1))
		if s != was:
			_friend_slot[f.peer_id] = s
			var at: Vector3 = fp if s < 0 else _friend_at.get(f.peer_id, fp)
			if mine < 0 and (s < 0 or was < 0) and _friend_at.has(f.peer_id):
				_sound("door_close", at)
		if s < 0:
			_friend_at[f.peer_id] = fp


func _door_prompt(_p: Node, k: int) -> String:
	var i := int((_pool[k] as Node).get_meta("door", -1))
	if i < 0 or i >= doors.size() or _busy:
		return ""
	var d: Dictionary = doors[i]
	var label := String(d.label)
	if String(d.family) in ["shop", "workshop", "furniture"] and label != "":
		return "E: Go inside %s" % label
	return "E: Go inside" + ((" (%s)" % label) if label != "" else "")


func _door_use(p: Node, k: int) -> void:
	var i := int((_pool[k] as Node).get_meta("door", -1))
	if i >= 0 and p is Player:
		enter(p as Player, i)


# ============================================================================== in and out
## Walk in through door i (the local player): fade, build the room, step inside, fade back.
func enter(p: Player, i: int) -> void:
	if _busy or i < 0 or i >= doors.size() or p.state != "walk":
		return
	_busy = true
	var d: Dictionary = doors[i]
	await _fade_to(1.0, 0.22)
	var room := room_for(i)
	var at := room.global_position + Vector3(0, 0.15, (room.get_meta("size") as Vector3).z * 0.5 - 1.3)
	current = String(d.key)
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	p.set("_facing", 0.0)
	p.set("_yaw", 0.0)
	_indoors(true)
	if p.has_method("_update_interact_target"):
		p.call("_update_interact_target")
	_sound("shop_bell" if String(d.family) in ["shop", "furniture"] else "door_close", d.pos)
	await get_tree().create_timer(0.08).timeout
	await _fade_to(0.0, 0.3)
	_busy = false
	if String(d.family) == "furniture":
		Events.toast.emit("Hearth & Home: walk up to a piece and press E to buy it. It goes into your hands.")


var _sub: Node3D = null          # the flat of a block you are in (its stairwell is the building's room)
var _sub_unit := -1


## From a block's stairwell into one of its flats (built a little way behind the stairwell, in the same slot).
func enter_unit(p: Player, i: int, u: int) -> void:
	if _busy or _sub != null or i < 0 or i >= doors.size():
		return
	_busy = true
	await _fade_to(1.0, 0.2)
	var d: Dictionary = doors[i]
	var num := int(String(d.key).hash() & 0x7FFFFFFF) + 7919 * (u + 1)
	var flat := CozyRooms.build("flat", num, d.info)
	flat.name = "Flat_%d_%d" % [i, u]
	add_child(flat)
	flat.global_position = slot_pos(i) + Vector3(0, 0, 11.0)
	var lobby: Node3D = _rooms.get(String(d.key))
	var back: Vector3 = (lobby.global_position + ((lobby.get_meta("units") as Array)[u][0] as Vector3)) if lobby != null else slot_pos(i)
	Interactable.make(flat, flat.global_position + Vector3(0, 1.0, (flat.get_meta("size") as Vector3).z * 0.5 - 0.5), 1.6,
		func(_p: Node) -> String: return "" if _busy else "E: Back to the stairs",
		func(pp: Node) -> void:
			if pp is Player:
				leave_unit(pp as Player, back), "CozyUnitExit")
	_add_person(flat, d)
	_sub = flat
	_sub_unit = u
	p.global_position = flat.global_position + Vector3(0, 0.15, (flat.get_meta("size") as Vector3).z * 0.5 - 1.3)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	p.set("_facing", 0.0)
	p.set("_yaw", 0.0)
	_sound("door_close", p.global_position)
	await get_tree().create_timer(0.08).timeout
	await _fade_to(0.0, 0.3)
	_busy = false


func leave_unit(p: Player, back: Vector3) -> void:
	if _busy or _sub == null:
		return
	_busy = true
	await _fade_to(1.0, 0.2)
	p.global_position = back + Vector3(0, 0.15, 0)
	p.velocity = Vector3.ZERO
	p.set("interact_target", null)
	_free_sub()
	await get_tree().create_timer(0.08).timeout
	await _fade_to(0.0, 0.3)
	_busy = false


func _free_sub() -> void:
	if _sub != null and is_instance_valid(_sub):
		_sub.queue_free()
	_sub = null
	_sub_unit = -1


## Out through the door of the room you are in.
func leave(p: Player) -> void:
	if _busy or current == "":
		return
	var i := int(_by_key.get(current, -1))
	if i < 0:
		return
	_busy = true
	await _fade_to(1.0, 0.22)
	_put_outside(p, i)
	await get_tree().create_timer(0.08).timeout
	await _fade_to(0.0, 0.3)
	_busy = false


func _put_outside(p: Player, i: int) -> void:
	var d: Dictionary = doors[i]
	var yaw := float(d.yaw)
	var out := (d.pos as Vector3) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.9)
	settle_ground(out)
	out.y = maxf(out.y, MapBuilder.height(out.x, out.z)) + 0.2
	p.global_position = out
	p.velocity = Vector3.ZERO
	# the player looks along -Z of his own basis: face away from the door
	p.rotation.y = yaw + PI
	p.set("_facing", yaw + PI)
	p.set("_yaw", yaw + PI)
	p.set("interact_target", null)   # it may be an E point of the room that is freed now
	_left_room()
	_sound("door_close", out)


func _left_room() -> void:
	var key := current
	current = ""
	_free_sub()
	_indoors(false)
	if _rooms.has(key):
		var r: Node3D = _rooms[key]
		_rooms.erase(key)
		if is_instance_valid(r):
			r.queue_free()


## The room of door i (built now if it is not standing yet).
func room_for(i: int) -> Node3D:
	var d: Dictionary = doors[i]
	var key := String(d.key)
	if _rooms.has(key) and is_instance_valid(_rooms[key]):
		return _rooms[key]
	var t0 := Time.get_ticks_usec()
	var info: Dictionary = d.info
	var num := int(String(key).hash() & 0x7FFFFFFF)
	var room := CozyRooms.build("lobby" if String(d.family) == "flat" else String(d.family), num, info)
	room.name = "Room_%d" % i
	add_child(room)
	room.global_position = slot_pos(i)
	# the way out: E at the door
	Interactable.make(room, room.global_position + Vector3(0, 1.0, (room.get_meta("size") as Vector3).z * 0.5 - 0.5), 1.6,
		func(_p: Node) -> String: return "" if _busy else "E: Go outside",
		func(pp: Node) -> void:
			if pp is Player:
				leave(pp as Player), "CozyExit")
	if String(d.family) == "furniture":
		CozyStore.stock(room)
	_add_person(room, d)
	for tg: Array in room.get_meta("tags", []):
		_tag(room, tg[0], String(tg[1]), float(tg[2]) if tg.size() > 2 else 0.0)
	# a block of flats: its stairwell has three flat doors, each opens into a flat of its own
	var ui := 0
	for un: Array in room.get_meta("units", []):
		var u := ui
		var nm := String(un[1])
		Interactable.make(room, room.global_position + (un[0] as Vector3) + Vector3(0, 1.0, 0), 1.4,
			func(_p: Node) -> String: return "" if _busy or _sub != null else "E: Go into %s" % nm,
			func(pp: Node) -> void:
				if pp is Player:
					enter_unit(pp as Player, i, u), "CozyUnit%d" % u)
		ui += 1
	_rooms[key] = room
	print("[cozy] room %s (%s) built in %d ms: %d pieces" % [key, String(d.family), (Time.get_ticks_usec() - t0) / 1000, int(room.get_meta("models", 0))])
	return room


const SNACK := 300    # cents: a hot cocoa and a bun in a bakery or cafe
const NAMES := ["Hazel", "Otto", "Marigold", "Bram", "Ivy", "Rowan", "Clementine", "Fitz", "Nell", "Ansel", "Poppy", "Thaddeus",
	"Winnie", "Jasper", "Maude", "Linus", "Greta", "Cyril", "Opal", "Silas", "Dot", "Barnaby", "Elsie", "Hugo"]
const HELLO := {
	"home": ["Oh! Hello, neighbour. Warm your hands by the stove.", "Come in, come in - mind the snow on your boots.",
		"Cocoa's on the stove if you want some.", "You're from the old Thistle ranch? Grandpa Thistle used to bring us eggs."],
	"shop": ["Welcome in! Have a look around.", "Cold out there, isn't it? Take your time.", "Everything's made right here in town."],
	"office": ["Good day! Do you have an appointment?", "Sign the visitors' book, please.", "The coffee machine is broken again, sorry."],
	"workshop": ["Mind the oil on the floor.", "Need something fixed? Bring it round the back.", "Busy week - the snow is hard on engines."],
	"hotel": ["Welcome! Your room is up the stairs.", "Breakfast is from seven - the jam is homemade.", "Mind the snow on the carpet, dear."],
	"furniture": ["Welcome to Hearth & Home! Every piece is for sale.", "A rug and a stove make any cabin a home.", "Heavy pieces? Bring a friend and a truck."],
}
var _person: Node3D = null
var _person_rig: CharacterRig = null


## Somebody who lives or works here (a shopkeeper, a resident): stands, turns to you, says hello on E.
func _add_person(room: Node3D, d: Dictionary) -> void:
	var spot: Array = room.get_meta("npc", [])
	if spot.size() < 3 or _world == null or not _world.has_method("_make_npc"):
		return
	var n := int(room.get_meta("n", 0))
	var role := String(spot[2])
	var nm := String(NAMES[n % NAMES.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var app := {"char": HumanBody.PEOPLE[n % HumanBody.PEOPLE.size()], "body": rng.randi() % 4, "frame": "f" if rng.randf() < 0.5 else "m",
		"skin": Settings.SKIN_TONES[rng.randi() % Settings.SKIN_TONES.size()],
		"hair": Settings.HAIR_STYLES[rng.randi() % 6], "hair_color": Settings.HAIR_COLORS[rng.randi() % 6],
		"shirt": ["#a8443a", "#2f5f6b", "#3f6b55", "#c99a3e", "#6e3f6b"][rng.randi() % 5], "pants": "#34495e", "shoes": "#2d3436",
		"hat": "none", "hat_color": "#c0392b", "top": "sweater"}
	if HumanBody.PEOPLE.has("farmer") and role == "workshop":
		app["char"] = "worker"
	var npc: Node3D = _world.call("_make_npc", nm, app, room.global_position + (spot[0] as Vector3), float(spot[1]))
	npc.reparent(room)
	var mark := npc.get_node_or_null("Mark")
	if mark:
		mark.queue_free()
	_person = npc
	_person_rig = npc.get_meta("rig") as CharacterRig if npc.has_meta("rig") else null
	var lines: Array = HELLO.get(role, HELLO["home"])
	var line := String(lines[(n / 7) % lines.size()])
	if role == "shop" and String((d.info as Dictionary).get("shop_name", "")) != "":
		line = "Welcome to %s! %s" % [String(d.info.shop_name), "Have a look around." if n % 2 == 0 else "Cold out there, isn't it?"]
	var snack := role == "shop" and CozyRooms.shop_theme(String((d.info as Dictionary).get("shop_kind", ""))) in ["bread", "cafe"]
	Interactable.make(room, npc.global_position + Vector3(0, 1.0, 0) + Basis(Vector3.UP, float(spot[1])) * Vector3(0, 0, -0.9), 1.7,
		func(_p: Node) -> String: return ("E: Buy a hot cocoa and a bun from %s (%s)" % [nm, Defs.money(SNACK)]) if snack else "E: Talk to %s" % nm,
		func(_p: Node) -> void:
			Events.toast.emit("%s: \"%s\"" % [nm, line])
			if snack:
				Game.request("cozy_snack", []), "CozyTalk")


func _tick_person(delta: float) -> void:
	if _person == null or not is_instance_valid(_person) or current == "":
		_person = null
		return
	if _person_rig != null and is_instance_valid(_person_rig):
		_person_rig.animate(delta, Vector3.ZERO, true, "idle")
	var lp := _local()
	if lp == null:
		return
	var to := lp.global_position - _person.global_position
	if Vector2(to.x, to.z).length() > 0.6 and Vector2(to.x, to.z).length() < 6.0:
		_person.rotation.y = lerp_angle(_person.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-3.0 * delta))


func _tag(room: Node3D, pos: Vector3, text: String, yaw: float = 0.0) -> void:
	var l := Label3D.new()
	l.rotation.y = yaw
	l.text = text
	l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	l.font_size = 64
	l.pixel_size = 0.004
	l.modulate = Color("#3b2a20")
	l.outline_size = 0
	l.position = pos + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.03)
	room.add_child(l)


func _fade_to(a: float, t: float) -> void:
	if _fade == null or DisplayServer.get_name() == "headless":
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", a, t)
	await tw.finished


## Inside: no snowfall, no outdoor haze (the world puts them back when you come out).
func _indoors(on: bool) -> void:
	if _world == null or not is_instance_valid(_world):
		_world = get_tree().get_first_node_in_group("world")
	if _world == null:
		return
	var sf: Variant = _world.get("_snowfall")
	var env: Variant = _world.get("env")
	if on:
		if sf is Node3D:
			_snow_was = (sf as Node3D).visible
			(sf as Node3D).visible = false
		if env is WorldEnvironment and (env as WorldEnvironment).environment != null:
			_fog_was = (env as WorldEnvironment).environment.fog_enabled
			(env as WorldEnvironment).environment.fog_enabled = false
	else:
		if sf is Node3D:
			(sf as Node3D).visible = _snow_was
		if env is WorldEnvironment and (env as WorldEnvironment).environment != null:
			(env as WorldEnvironment).environment.fog_enabled = _fog_was


func _sound(id: String, at: Vector3) -> void:
	if _world != null and is_instance_valid(_world) and _world.has_method("play_sfx"):
		_world.call("play_sfx", id, at)


## Host: "cozy_snack" - a peer in a bakery or cafe buys a hot cocoa and a bun (eaten at once).
static func snack(peer: int) -> void:
	if inst == null:
		return
	var at := ItemsExt._peer_at(peer)
	if at.is_empty():
		return
	var s := slot_of(at[0])
	if s < 0 or s >= inst.doors.size():
		return
	var d: Dictionary = inst.doors[s]
	if String(d.family) != "shop" or not (CozyRooms.shop_theme(String((d.info as Dictionary).get("shop_kind", ""))) in ["bread", "cafe"]):
		return
	if Game.wallet < SNACK:
		Game._toast_to(peer, "Not enough money for a snack.")
		return
	Game.wallet -= SNACK
	if peer == Net.my_id():
		Game._local_eat(25, 10)
	else:
		Game._eat.rpc_id(peer, 25, 10)
	Game._mark("econ")
	Game._toast_to(peer, "Warm cocoa and a fresh bun - lovely! (%s)" % Defs.money(SNACK))


## Host check for the store: is this peer inside Hearth & Home?
static func at_store(peer: int) -> bool:
	if inst == null:
		return false
	var i := int(inst._by_key.get(STORE_KEY, -1))
	if i < 0:
		return false
	var at := ItemsExt._peer_at(peer)
	if at.is_empty():
		return false
	return slot_of(at[0]) == i


# ============================================================================== lit lamps and stoves
func _refresh_lights() -> void:
	var keep: Dictionary = {}
	_stoves.clear()
	for id: int in ItemsExt.rows:
		var r: Array = ItemsExt.rows[id]
		var kind := String(r[ItemsExt.I_KIND])
		if not kind.begins_with("f_") or String(r[ItemsExt.I_WHERE]) != "":
			continue
		var use := CozyFurn.use_of(kind)
		if not (use in ["lamp", "stove"]) or int(r[ItemsExt.I_DATA]) & 1 == 0:
			continue
		keep[id] = true
		var pos := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		if kind == "f_wood_stove":
			_stoves.append(pos)
		var b := Basis(Vector3.UP, float(r[ItemsExt.I_YAW]))
		var lp := pos + Vector3(0, 1.45, 0)
		var col := Color("#ffd9a0")
		var en := 1.3
		var rg := 6.0
		match kind:
			"f_wood_stove":
				lp = pos + b * Vector3(0, 0.45, 0.32)
				col = Color("#ff9a4a")
				en = 1.6
				rg = 7.0
			"f_bedside_lamp":
				lp = pos + Vector3(0, 0.42, 0)
				en = 0.8
				rg = 3.5
			"f_nightstand":
				lp = pos + Vector3(0, 0.75, 0)
				en = 0.8
				rg = 3.5
		if _lights.has(id) and is_instance_valid(_lights[id]):
			(_lights[id] as Node3D).global_position = lp
			continue
		var n := Node3D.new()
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = en
		l.omni_range = rg
		l.shadow_enabled = false
		n.add_child(l)
		var g := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11 if kind != "f_wood_stove" else 0.16
		sm.height = sm.radius * 1.6
		g.mesh = sm
		g.material_override = Toon.mat(col, 0.0, 3.0)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(g)
		add_child(n)
		n.global_position = lp
		_lights[id] = n
	for id: int in _lights.keys():
		if not keep.has(id):
			if is_instance_valid(_lights[id]):
				(_lights[id] as Node).queue_free()
			_lights.erase(id)


## Cozy (11.5): by a lit wood stove hunger falls 20% slower (checked twice a second, only while stoves burn).
var _stoves: Array = []
var _warm_said := false


func _cozy_warmth() -> void:
	if _stoves.is_empty():
		return
	var p := _local()
	if p == null:
		return
	for at: Vector3 in _stoves:
		if at.distance_to(p.global_position) < 6.0:
			p.hunger = minf(100.0, p.hunger + 0.012 * 0.5)
			if not _warm_said:
				_warm_said = true
				Events.toast.emit("Cozy: warm by the stove (you get hungry slower here).")
			return
	_warm_said = false


# ============================================================================== sitting on placed furniture
static func sit(p: Player, pos: Vector3, yaw: float) -> void:
	if inst == null or p == null or p.state != "walk":
		return
	inst._sit(p, pos, yaw)


func _sit(p: Player, pos: Vector3, yaw: float) -> void:
	_stand(false)
	_sitter = p
	_sit_pos = pos
	_sit_mask = p.collision_mask
	p.collision_mask = 0
	p.velocity = Vector3.ZERO
	p.global_position = pos
	p.state = "sit"
	p.set("_facing", yaw + PI)
	p.set("_yaw", yaw + PI)
	_sit_grace = 0.4
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _sitter == null or not is_instance_valid(_sitter) or _sitter.state != "sit" or _sitter.seat_vehicle != null:
		_stand(false)
		return
	_sit_grace -= delta
	if _sit_grace <= 0.0 and not bool(_sitter.call("ui_blocked")):
		var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.2
		if move or Input.is_action_just_pressed("jump"):
			_stand(true)
			return
	_sitter.velocity = Vector3.ZERO
	_sitter.global_position = _sit_pos
	_sitter.energy = minf(100.0, _sitter.energy + delta * 0.35)   # sitting restores energy slowly (11.4)


func _stand(walk: bool) -> void:
	if _sitter != null and is_instance_valid(_sitter):
		_sitter.collision_mask = _sit_mask
		if walk and _sitter.state == "sit":
			_sitter.state = "walk"
	_sitter = null
	set_physics_process(false)


func sitting() -> bool:
	return _sitter != null
