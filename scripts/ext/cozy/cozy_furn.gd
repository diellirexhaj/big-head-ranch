class_name CozyFurn
extends RefCounted
## Cozy seat: furniture as physical items (docs/full/GAME_DESIGN.md 11.4 / 11.5). Every piece is an item kind
## "f_<name>" of the items seat (ItemsExt.register_kind) drawn with the art seat's model, placed with the place
## ghost (half-metre grid, quarter turns), moved any time, and used with E through the kind's own prompt / use:
##   sit (sofa, chairs, bench, swing), sleep (beds: sets Well rested in a cozy home), stove (light the fire),
##   lamp (switch it), cook (a hot meal from the ranch storage), storage (chest, pantry, cold box: the ranch
##   storage door), radio (Ranch Radio), wash, map (the map), clock (the time), wardrobe (change your look).
## Lit lamps and stoves keep their state in the item's data (1 = on); every PC draws the light from the rows.

const ART := "res://assets/models/full/art/"
## id -> [model, name, size, use, cozy points, seats, seat height, unit (x, up, z)]
const KINDS := {
	"f_bed": ["single_bed", "Single bed", "heavy", "sleep", 4, 1, 0.55, Vector3(1.01, 1.12, 2.05)],
	"f_bed_double": ["double_bed", "Double bed", "heavy", "sleep", 5, 2, 0.57, Vector3(1.51, 1.23, 2.12)],
	"f_bunk": ["bunk_bed", "Bunk bed", "heavy", "sleep", 4, 2, 0.48, Vector3(1.1, 1.9, 2.1)],
	"f_wood_stove": ["wood_stove", "Wood stove", "heavy", "stove", 5, 0, 0.0, Vector3(0.68, 2.3, 0.6)],
	"f_cook_stove": ["cook_stove", "Cook stove", "heavy", "cook", 4, 0, 0.0, Vector3(1.14, 2.3, 0.78)],
	"f_sofa": ["sofa", "Sofa", "heavy", "sit", 4, 3, 0.44, Vector3(2.47, 0.89, 0.89)],
	"f_armchair": ["armchair", "Armchair", "hand", "sit", 3, 1, 0.44, Vector3(0.96, 1.11, 0.95)],
	"f_rocking_chair": ["rocking_chair", "Rocking chair", "hand", "sit", 3, 1, 0.44, Vector3(0.7, 1.1, 1.0)],
	"f_rug": ["rug_braided", "Rug", "hand", "rug", 2, 0, 0.0, Vector3(2.0, 0.02, 1.36)],
	"f_floor_lamp": ["floor_lamp", "Floor lamp", "hand", "lamp", 2, 0, 0.0, Vector3(0.51, 1.64, 0.49)],
	"f_bedside_lamp": ["bedside_lamp", "Bedside lamp", "hand", "lamp", 1, 0, 0.0, Vector3(0.3, 0.5, 0.3)],
	"f_table": ["table", "Table", "hand", "", 2, 0, 0.0, Vector3(1.62, 0.92, 0.92)],
	"f_chair": ["chair", "Chair", "hand", "sit", 1, 1, 0.45, Vector3(0.46, 1.05, 0.44)],
	"f_pantry": ["pantry_shelf", "Pantry shelf", "heavy", "storage", 2, 0, 0.0, Vector3(1.26, 1.94, 0.44)],
	"f_chest": ["chest", "Chest", "hand", "storage", 2, 0, 0.0, Vector3(1.06, 0.54, 0.54)],
	"f_cold_box": ["cold_box", "Cold box", "heavy", "storage", 2, 0, 0.0, Vector3(0.9, 1.4, 0.7)],
	"f_wardrobe": ["wardrobe", "Wardrobe", "heavy", "wardrobe", 2, 0, 0.0, Vector3(1.2, 2.0, 0.6)],
	"f_radio": ["radio", "Radio", "hand", "radio", 2, 0, 0.0, Vector3(0.38, 0.4, 0.25)],
	"f_bookshelf": ["bookshelf", "Bookshelf", "heavy", "", 3, 0, 0.0, Vector3(1.2, 2.0, 0.4)],
	"f_bath": ["bathtub", "Bath tub", "heavy", "wash", 2, 0, 0.0, Vector3(1.7, 0.8, 0.8)],
	"f_wash_stand": ["wash_stand", "Wash stand", "hand", "wash", 1, 0, 0.0, Vector3(0.8, 1.6, 0.5)],
	"f_porch_swing": ["porch_swing", "Porch swing", "heavy", "sit", 3, 2, 0.48, Vector3(2.2, 2.49, 1.28)],
	"f_bench": ["bench", "Bench", "hand", "sit", 1, 2, 0.45, Vector3(1.4, 0.9, 0.5)],
	"f_desk": ["desk", "Desk", "heavy", "desk", 2, 0, 0.0, Vector3(1.4, 1.0, 0.7)],
	"f_map_board": ["map_board", "Map board", "hand", "map", 1, 0, 0.0, Vector3(1.2, 1.0, 0.1)],
	"f_wall_clock": ["wall_clock", "Wall clock", "hand", "clock", 1, 0, 0.0, Vector3(0.4, 0.7, 0.15)],
	"f_potted_fir": ["potted_fir", "Potted fir", "hand", "", 1, 0, 0.0, Vector3(0.5, 1.2, 0.5)],
	"f_welcome_mat": ["welcome_mat", "Welcome mat", "hand", "", 1, 0, 0.0, Vector3(0.8, 0.02, 0.5)],
	"f_dog_bed": ["dog_bed", "Dog bed", "hand", "", 1, 0, 0.0, Vector3(0.9, 0.3, 0.7)],
	"f_workbench": ["workbench", "Workbench", "heavy", "", 1, 0, 0.0, Vector3(1.8, 1.0, 0.7)],
	"f_coffee_table": ["coffee_table", "Coffee table", "hand", "", 2, 0, 0.0, Vector3(1.1, 0.45, 0.6)],
	"f_nightstand": ["nightstand", "Nightstand", "hand", "lamp", 1, 0, 0.0, Vector3(0.5, 0.6, 0.4)],
	"f_counter": ["counter_sink", "Kitchen counter", "heavy", "wash", 2, 0, 0.0, Vector3(1.6, 1.0, 0.65)],
	"f_firewood_rack": ["firewood_rack", "Firewood rack", "hand", "", 2, 0, 0.0, Vector3(1.0, 1.0, 0.4)],
	"f_christmas_tree": ["christmas_tree", "Christmas tree", "hand", "", 5, 0, 0.0, Vector3(1.0, 2.0, 1.0)],
	"f_stockings": ["stockings", "Stockings", "hand", "", 2, 0, 0.0, Vector3(1.0, 0.6, 0.1)],
	"f_coat_hooks": ["coat_hooks", "Coat hooks", "hand", "", 1, 0, 0.0, Vector3(1.0, 0.4, 0.1)],
}
## Prices of the pieces Defs.FULL_PRICES does not list (cents).
const EXTRA_PRICES := {"f_coffee_table": 5000, "f_nightstand": 3500, "f_counter": 9000, "f_firewood_rack": 3000,
	"f_christmas_tree": 6000, "f_stockings": 1500, "f_coat_hooks": 1500}
const RUGS := ["rug_braided", "rug_stripe", "rug_patch"]
const RUG_NAMES := ["braided", "striped", "patchwork"]
const WELL_RESTED := 20        # cozy points within HOME_R of the bed for Well rested
const HOME_R := 9.0

static var _done := false


static func price(id: String) -> int:
	if Defs.FULL_PRICES.has(id):
		return int(Defs.FULL_PRICES[id])
	return int(EXTRA_PRICES.get(id, 0))


static func name_of(id: String) -> String:
	var k: Array = KINDS.get(id, [])
	return String(k[1]) if not k.is_empty() else id.trim_prefix("f_").capitalize()


static func use_of(id: String) -> String:
	var k: Array = KINDS.get(id, [])
	return String(k[3]) if not k.is_empty() else ""


static func cozy_of(id: String) -> int:
	var k: Array = KINDS.get(id, [])
	return int(k[4]) if not k.is_empty() else 0


static func model_path(id: String, data: int = 0) -> String:
	var k: Array = KINDS.get(id, [])
	if k.is_empty():
		return ""
	if id == "f_rug":
		return ART + "furn_" + String(RUGS[clampi(data, 0, 2)]) + ".glb"
	return ART + "furn_" + String(k[0]) + ".glb"


## Every PC, once, before the world is built: the item kinds.
static func register() -> void:
	if _done or not ItemsExt.ON:
		return
	_done = true
	for id: String in KINDS:
		var k: Array = KINDS[id]
		var nm := String(k[1])
		var row := {"name": nm, "plural": nm.to_lower() + ("" if nm.ends_with("s") else "s"), "size": String(k[2]),
			"pile": 1, "slot": 1, "model": model_path(id), "unit": k[7]}
		if id == "f_rug":
			row["data_models"] = {1: model_path(id, 1), 2: model_path(id, 2)}
			row["data_names"] = {1: "Striped rug", 2: "Patchwork rug"}
		var use := String(k[3])
		if use == "storage":
			row["storage"] = true
		if use != "":
			# bound static methods, never lambdas: this row lives in a static table of the items seat until the
			# game exits, and a lambda freed after its script is gone segfaults the exit
			row["prompt"] = CozyFurn._prompt_cb.bind(id)
			row["use"] = CozyFurn._use_cb.bind(id)
		ItemsExt.register_kind(id, row)


static func _prompt_cb(p: Player, r: Array, id: String) -> String:
	return prompt(p, id, r)


static func _use_cb(p: Player, r: Array, id: String) -> void:
	use_it(p, id, r)


static func _pos(r: Array) -> Vector3:
	return Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))


static func _basis(r: Array) -> Basis:
	return Basis(Vector3.UP, float(r[ItemsExt.I_YAW]))


## Placing indoors: a wall within reach of the piece's back or sides takes it - the back goes flat against the
## wall and the use side looks into the room ([] = no wall near; rugs and mats never snap). Any PC (the ghost).
static func wall_snap(space: PhysicsDirectSpaceState3D, id: String, at: Vector3, yaw: float, exclude: Array) -> Array:
	if space == null or id in ["f_rug", "f_welcome_mat"] or not KINDS.has(id):
		return []
	var a := CozyRooms._aabb_of(model_path(id))
	var back := -a.position.z
	var best: Dictionary = {}
	var best_d := 1e9
	var b := Basis(Vector3.UP, yaw)
	var from := at + Vector3(0, 0.8, 0)
	var ex: Array[RID] = []
	for r: Variant in exclude:
		if r is RID:
			ex.append(r)
	for dir: Vector3 in [b * Vector3(0, 0, -1)]:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (back + 0.4), 1)
		q.exclude = ex
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit.collider is StaticBody3D):
			continue
		var nrm: Vector3 = hit.normal
		if absf(nrm.y) > 0.3:
			continue
		var d := from.distance_to(hit.position)
		if d < best_d:
			best_d = d
			best = hit
	if best.is_empty():
		return []
	var n: Vector3 = best.normal
	n.y = 0.0
	n = n.normalized()
	var wy := atan2(n.x, n.z)
	# keep the piece where it was along the wall, move it out so its back touches the wall
	var hp: Vector3 = best.position
	var along := (at - hp) - n * (at - hp).dot(n)
	var p := Vector3(hp.x, at.y, hp.z) + along + n * (back + 0.02)
	p.y = at.y
	return [p, wy]


## The E line for a placed piece ("" = nothing to do right now: then E picks it up as any item).
static func prompt(p: Player, id: String, r: Array) -> String:
	if p == null:
		return ""
	var empty := p.carrying == ""
	var on := int(r[ItemsExt.I_DATA]) & 1 == 1
	match use_of(id):
		"sit":
			if not empty or free_seat(p, id, r) < 0:
				return ""
			return "E: Sit down"
		"sleep":
			return "E: Sleep in the bed" if empty else ""
		"stove":
			return "E: Put the fire out" if on else "E: Light the stove"
		"lamp":
			return "E: Switch the lamp off" if on else "E: Switch the lamp on"
		"cook":
			return "E: Cook a hot meal (from the ranch storage)" if empty else ""
		"radio":
			return "E: Turn on Ranch Radio" if empty else ""
		"wash":
			return "E: Wash up" if empty else ""
		"map":
			return "E: Look at the map board" if empty else ""
		"clock":
			return "E: Check the time" if empty else ""
		"wardrobe":
			return "E: Change your clothes" if empty else ""
		"desk":
			return "E: Open the ranch journal" if empty else ""
		"rug":
			return "E: Turn the rug over (another pattern)" if empty else ""
		"storage":
			return ""   # the items seat's storage line (a load in the hands) and the barn's own storage list
	return ""


## What E does (on the PC of the player who pressed it).
static func use_it(p: Player, id: String, r: Array) -> void:
	if p == null:
		return
	var iid := int(r[ItemsExt.I_ID])
	match use_of(id):
		"sit":
			var i := free_seat(p, id, r)
			if i >= 0:
				var s: Array = seat_spots(id, r)[i]
				CozyWorld.sit(p, s[0], float(s[1]))
		"sleep":
			_sleep(p, id, r)
		"stove", "lamp", "rug":
			Game.request("cozy_toggle", [iid])
		"cook":
			Game.request("cozy_cook", [iid])
		"radio":
			var ui := p.get_tree().get_first_node_in_group("game_ui")
			if ui != null and ui.has_method("open_radio"):
				ui.call("open_radio")
		"wash":
			p.energy = minf(100.0, p.energy + 5.0)
			Events.toast.emit("Warm water and soap. Fresh as fresh snow.")
		"map":
			var ui2 := p.get_tree().get_first_node_in_group("game_ui")
			if ui2 != null and ui2.has_method("open_map"):
				ui2.call("open_map")
		"clock":
			var h := int(fmod(Game.minutes / 60.0, 24.0))
			var m := int(fmod(Game.minutes, 60.0))
			Events.toast.emit("Tick, tock: it is %d:%02d." % [h, m])
		"wardrobe":
			var ui3 := p.get_tree().get_first_node_in_group("game_ui")
			if ui3 != null and ui3.has_method("open_creator"):
				ui3.call("open_creator", true)
		"desk":
			var ui4 := p.get_tree().get_first_node_in_group("game_ui")
			if ui4 != null and ui4.has_method("open_help"):
				ui4.call("open_help")


## Sit spots of a placed piece in the world: [[pos, yaw the player looks], ...].
static func seat_spots(id: String, r: Array) -> Array:
	var k: Array = KINDS.get(id, [])
	if k.is_empty():
		return []
	var count := int(k[5])
	var h := float(k[6])
	var u: Vector3 = k[7]
	var b := _basis(r)
	var o := _pos(r)
	var out: Array = []
	for i in count:
		var off := 0.0 if count == 1 else (float(i) - float(count - 1) * 0.5) * (u.x * 0.6 / float(count - 1) if count > 1 else 0.0)
		out.append([o + b * Vector3(off, h, 0.08), float(r[ItemsExt.I_YAW])])
	return out


## The first seat of this piece nobody sits on (-1 = all taken).
static func free_seat(p: Player, id: String, r: Array) -> int:
	var spots := seat_spots(id, r)
	var best := -1
	var best_d := 1e9
	for i in spots.size():
		var sp: Vector3 = spots[i][0]
		var taken := false
		for o in p.get_tree().get_nodes_in_group("players"):
			var o3 := o as Node3D
			if o3 != null and o3 != p and String(o3.get("state")) == "sit" and o3.global_position.distance_to(sp) < 0.4:
				taken = true
				break
		if taken:
			continue
		var d := sp.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = i
	return best


## The cozy points of all furniture within HOME_R of pos (any PC: rows are everywhere).
static func cozy_points(pos: Vector3) -> int:
	var pts := 0
	var lit := false
	for id: int in ItemsExt.rows:
		var r: Array = ItemsExt.rows[id]
		var kind := String(r[ItemsExt.I_KIND])
		if not kind.begins_with("f_") or String(r[ItemsExt.I_WHERE]) != "":
			continue
		if _pos(r).distance_to(pos) > HOME_R:
			continue
		pts += cozy_of(kind)
		if kind == "f_wood_stove" and int(r[ItemsExt.I_DATA]) & 1 == 1:
			lit = true
	return pts + (3 if lit else 0)


static func _sleep(p: Player, id: String, r: Array) -> void:
	var b := _basis(r)
	var o := _pos(r)
	var sides: Array = [Vector3(0.75, 0.0, -0.4)]
	if id == "f_bed_double":
		sides = [Vector3(1.2, 0.0, -0.4), Vector3(0.5, 0.0, -0.4)]
	elif id == "f_bunk":
		sides = [Vector3(0.8, 0.0, -0.4), Vector3(0.8, 0.93, -0.4)]
	var spot := o + b * (sides[0] as Vector3)
	for sv: Vector3 in sides:
		var cand := o + b * sv
		var taken := false
		for o2 in p.get_tree().get_nodes_in_group("players"):
			var q := o2 as Player
			if q != null and q != p and q.state == "sleep" and Vector2(q.global_position.x - cand.x, q.global_position.z - cand.z).length() < 0.6 and absf(q.global_position.y - cand.y) < 0.6:
				taken = true
		if not taken:
			spot = cand
			break
	var pts := cozy_points(o)
	if pts >= WELL_RESTED:
		p.energy = 100.0
		p.set_meta("cozy_rested", true)
		Events.toast.emit("A cozy home (%d comfort): you will wake up Well rested." % pts)
	elif pts > 0:
		Events.toast.emit("Comfort here: %d of %d for Well rested - more furniture makes it cozier." % [pts, WELL_RESTED])
	# standing beside the bed with the back to it; the model's head end is at -Z (on the sleeper's left)
	var yaw := float(r[ItemsExt.I_YAW]) - PI * 0.5
	var life := p.get_node_or_null("Life") as LifeMoves
	if life != null and life.go_to_bed_at(spot, yaw):
		return
	p.state = "sleep"
	p.velocity = Vector3.ZERO
	p.global_position = spot - b * Vector3(0.85, -0.55, 0) + Vector3(0, 0.2, 0)
	Game.request("sleep", [true])


# ------------------------------------------------------------------ host side
## Host: "cozy_toggle" [item id] - a lamp or stove on / off, a rug to its next pattern.
static func toggle(peer: int, iid: int) -> void:
	var r := ItemsExt.row_of(iid)
	if r.is_empty() or String(r[ItemsExt.I_WHERE]) != "":
		return
	var kind := String(r[ItemsExt.I_KIND])
	if not (use_of(kind) in ["stove", "lamp", "rug"]) or not ItemsExt.near(peer, iid, ItemsExt.REACH + 1.0):
		return
	var d := int(r[ItemsExt.I_DATA])
	if kind == "f_rug":
		ItemsExt.set_data(iid, (d + 1) % 3)
		Game._toast_to(peer, "A %s rug." % RUG_NAMES[(d + 1) % 3])
		return
	ItemsExt.set_data(iid, d ^ 1)


## Host: "cozy_cook" [item id] - two things from the ranch storage that can be eaten become a hot meal.
static func cook(peer: int, iid: int) -> void:
	var r := ItemsExt.row_of(iid)
	if r.is_empty() or String(r[ItemsExt.I_KIND]) != "f_cook_stove" or not ItemsExt.near(peer, iid, ItemsExt.REACH + 1.0):
		return
	var took: Array = []
	var food := 0
	var keys := Game.inventory.keys()
	keys.sort()
	for item: String in keys:
		if took.size() >= 2:
			break
		var def: Dictionary = Defs.ITEMS.get(item, {})
		if int(def.get("food", 0)) <= 0 or String(def.get("kind", "")) == "seed":
			continue
		while int(Game.inventory.get(item, 0)) > 0 and took.size() < 2:
			Game.inventory[item] = int(Game.inventory[item]) - 1
			took.append(item)
			food += int(def.get("food", 0))
	if took.is_empty():
		Game._toast_to(peer, "The pantry is bare: put vegetables, eggs, milk or meat into the ranch storage first.")
		return
	var f := mini(100, food * 2 + 10)
	if peer == Net.my_id():
		Game._local_eat(f, 15)
	else:
		Game._eat.rpc_id(peer, f, 15)
	Game._mark("econ")
	var names: Array = []
	for t: String in took:
		names.append(Defs.item_name(t).to_lower())
	Game._toast_to(peer, "A hot meal from %s. Warm all the way down!" % " and ".join(names))


## Host: "cozy_buy" [kind, pattern] at Hearth & Home: the piece goes into your hands.
static func buy(peer: int, kind: String, data: int) -> void:
	if not KINDS.has(kind):
		return
	var cost := price(kind)
	if cost <= 0:
		return
	if not CozyWorld.at_store(peer):
		return
	if Game.wallet < cost:
		Game._toast_to(peer, "Not enough money in the ranch wallet (%s needed)." % Defs.money(cost))
		return
	if not ItemsExt.held(peer).is_empty():
		Game._toast_to(peer, "Your hands are full - set down what you carry first (X).")
		return
	if not ItemsExt.give(peer, kind, 1, clampi(data, 0, 2) if kind == "f_rug" else 0):
		Game._toast_to(peer, "You cannot take that right now.")
		return
	Game.wallet -= cost
	Game._mark("econ")
	var heavy := String(KINDS[kind][2]) == "heavy"
	Game._toast_to(peer, "%s bought for %s. %s" % [name_of(kind), Defs.money(cost),
		"It is heavy: a friend can help you carry it (E on you). Load it on a truck (E at the bed)." if heavy else "Carry it home and place it (right mouse button)."])
