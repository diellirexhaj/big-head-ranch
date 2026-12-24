class_name CombatGear
extends RefCounted
## The toy gear sold at Bonk & Bramble Outfitters (combat seat). Cartoon, bloodless, every piece
## feels different: reach, knock-back, how fast you can swing again, how much it bothers the bear.
## The ranch owns what it buys (Game.inventory, shared like the ranch storage); every player picks
## what to hold. The hand models are built here from simple shapes (no image files, no AI art).

const SHOP_NAME := "Bonk & Bramble Outfitters"

## Bare hands: the old punch.
const FISTS := {"name": "Bare fists", "price": 0, "reach": 2.3, "push": 2.6, "cd": 0.6, "bear": 1, "cone": 0.35,
	"kind": "melee", "desc": "Free and friendly"}

## Shop order (the wall of gear, left to right). Keys are also the ranch storage item ids.
const LIST := ["w_noodle", "w_gloves", "w_pan", "w_lid", "w_bat", "w_sling", "w_blaster", "w_horn"]
const GEAR := {
	"w_noodle": {"name": "Foam Noodle", "price": 1500, "reach": 3.3, "push": 1.6, "cd": 0.45, "bear": 1, "cone": 0.3,
		"kind": "melee", "desc": "Longest reach, gentle bops"},
	"w_gloves": {"name": "Boxing Gloves", "price": 3000, "reach": 2.2, "push": 2.4, "cd": 0.3, "bear": 1, "cone": 0.35,
		"kind": "melee", "desc": "The fastest jabs"},
	"w_pan": {"name": "Frying Pan", "price": 2500, "reach": 2.4, "push": 3.4, "cd": 0.85, "bear": 2, "cone": 0.35,
		"kind": "melee", "desc": "A big CLANG"},
	"w_lid": {"name": "Pot-Lid Shield", "price": 3000, "reach": 1.9, "push": 1.8, "cd": 0.6, "bear": 1, "cone": 0.35,
		"kind": "melee", "guard": true, "desc": "Blocks swats and bops from the front"},
	"w_bat": {"name": "Wooden Bat", "price": 4500, "reach": 2.8, "push": 4.4, "cd": 1.1, "bear": 3, "cone": 0.35,
		"kind": "melee", "desc": "Slow, but sends friends tumbling far"},
	"w_sling": {"name": "Slingshot", "price": 3500, "reach": 11.0, "push": 1.8, "cd": 1.2, "bear": 1, "cone": 0.94,
		"kind": "shot", "desc": "Hits from far away - aim well"},
	"w_blaster": {"name": "Snowball Blaster", "price": 6000, "reach": 14.0, "push": 1.2, "cd": 0.45, "bear": 1, "cone": 0.92,
		"kind": "shot", "desc": "Quick snowballs from afar"},
	"w_horn": {"name": "Air Horn", "price": 4500, "reach": 8.0, "push": 1.0, "cd": 3.0, "bear": 0, "cone": 0.2,
		"kind": "horn", "desc": "Scares the bear back for a few seconds"},
}


static func stats(id: String) -> Dictionary:
	return GEAR.get(id, FISTS)


static func label(id: String) -> String:
	if GunDefs.is_gun(id):
		return GunDefs.label(id)
	return String(stats(id).name)


static func money(c: int) -> String:
	return "$%d" % int(c / 100.0) if c % 100 == 0 else "$%.2f" % (c / 100.0)


static func cooldown_ok(id: String, now: float, last: float) -> bool:
	return now - last >= float(stats(id).cd) - 0.08


## May a swing of this gear from att_pos, facing yaw, reach a target at vic_pos?
static func can_hit_with(id: String, att_pos: Vector3, yaw: float, vic_pos: Vector3, vic_down: bool) -> bool:
	if vic_down:
		return false
	var s := stats(id)
	var to := vic_pos - att_pos
	var high := CombatExt.REACH_Y if String(s.kind) == "melee" else CombatExt.REACH_Y + 1.5
	if absf(to.y) > high:
		return false
	to.y = 0.0
	var d := to.length()
	if d > float(s.reach):
		return false
	if d < 0.05:
		return true
	return CombatExt.forward(yaw).dot(to / d) >= float(s.cone)


static func push_with(id: String, yaw: float) -> Vector3:
	var p := float(stats(id).push)
	return CombatExt.forward(yaw) * p + Vector3(0.0, CombatExt.PUSH_UP * clampf(p / CombatExt.PUSH, 0.6, 1.3), 0.0)


## The pot lid: a hit coming from in front of the holder (from_pos) is blocked.
static func blocks(vic_gear: String, vic_yaw: float, vic_pos: Vector3, from_pos: Vector3) -> bool:
	if not bool(stats(vic_gear).get("guard", false)):
		return false
	var to := from_pos - vic_pos
	to.y = 0.0
	if to.length() < 0.05:
		return true
	return CombatExt.forward(vic_yaw).dot(to.normalized()) >= 0.25


static func motion(id: String) -> String:
	match id:
		"w_bat", "w_pan", "w_noodle":
			return "chop"
		"w_sling", "w_blaster":
			return "throw"
		"w_horn":
			return "cheer"
	return "shove"


## Index on the wire: 0 = fists, 1..8 = LIST, then the gun rack (GunDefs.LIST).
static func index_of(id: String) -> int:
	var i := LIST.find(id)
	if i >= 0:
		return i + 1
	var g := GunDefs.index_of(id)
	return LIST.size() + 1 + g if g >= 0 else 0


static func id_at(i: int) -> String:
	if i >= 1 and i <= LIST.size():
		return String(LIST[i - 1])
	return GunDefs.id_at(i - LIST.size() - 1) if i > LIST.size() else ""


## How many things can be held (toy gear + guns; 0 = bare fists is extra).
static func count() -> int:
	return LIST.size() + GunDefs.LIST.size()


## Toy gear or a gun the ranch can hold.
static func holdable(id: String) -> bool:
	return GEAR.has(id) or GunDefs.is_gun(id)


static func price(id: String) -> int:
	return int(GunDefs.stats(id).price) if GunDefs.is_gun(id) else int(stats(id).price)


static func owned(id: String) -> bool:
	return holdable(id) and int(Game.inventory.get(id, 0)) > 0


# ------------------------------------------------------------------------ hand models
static func _part(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = Toon.mat(col, 0.0)
	m.position = pos
	m.rotation = rot
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


static func _cyl(r0: float, r1: float, h: float, seg: int = 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 8
	return s


static func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


## The model in its own frame: the grip is at the origin, the working end points up (+Y).
## gloves / lid are worn on the hand instead (see seat()).
static func model(id: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Gear_" + id
	var wood := Color("#b07a45")
	var dark := Color("#3b3330")
	var steel := Color("#8d969b")
	match id:
		"w_bat":
			_part(n, _cyl(0.022, 0.028, 0.26), Color("#6e4a2b"), Vector3(0, 0.0, 0))          # taped grip
			_part(n, _cyl(0.028, 0.048, 0.5), wood, Vector3(0, 0.38, 0))
			_part(n, _ball(0.048), wood, Vector3(0, 0.63, 0))
			_part(n, _cyl(0.034, 0.034, 0.03), dark, Vector3(0, -0.14, 0))                   # knob
		"w_pan":
			_part(n, _cyl(0.018, 0.02, 0.3), dark, Vector3(0, 0.05, 0))
			var pan := _part(n, _cyl(0.15, 0.13, 0.05, 20), Color("#2f2b2a"), Vector3(0, 0.34, 0.0), Vector3(PI * 0.5, 0, 0))
			pan.scale = Vector3(1, 1, 1)
			_part(n, _cyl(0.12, 0.12, 0.012, 20), steel, Vector3(0, 0.34, 0.026), Vector3(PI * 0.5, 0, 0))
		"w_noodle":
			_part(n, _cyl(0.045, 0.045, 1.1, 10), Color("#e2b33c"), Vector3(0, 0.45, 0))
			_part(n, _cyl(0.02, 0.02, 1.12, 8), Color("#f4e6c4"), Vector3(0, 0.45, 0))
		"w_sling":
			_part(n, _cyl(0.02, 0.022, 0.16), wood, Vector3(0, 0.0, 0))
			for s: float in [-1.0, 1.0]:
				_part(n, _cyl(0.016, 0.018, 0.16), wood, Vector3(s * 0.045, 0.13, 0), Vector3(0, 0, -s * 0.5))
			_part(n, _box(Vector3(0.14, 0.012, 0.012)), Color("#c0392b"), Vector3(0, 0.2, -0.0))
		"w_blaster":
			_part(n, _box(Vector3(0.05, 0.12, 0.06)), Color("#5b7d91"), Vector3(0, 0.0, 0))  # handle
			_part(n, _box(Vector3(0.08, 0.1, 0.32)), Color("#e8dcc4"), Vector3(0, 0.1, -0.08))
			_part(n, _cyl(0.035, 0.035, 0.18), Color("#5b7d91"), Vector3(0, 0.1, -0.3), Vector3(PI * 0.5, 0, 0))
			_part(n, _ball(0.06), Color("#f7f7f7"), Vector3(0, 0.19, 0.0))                  # snowball hopper
		"w_horn":
			_part(n, _cyl(0.04, 0.04, 0.16), Color("#c0392b"), Vector3(0, 0.0, 0))
			_part(n, _cyl(0.012, 0.06, 0.16, 14), Color("#e8dcc4"), Vector3(0, 0.16, 0))
			_part(n, _cyl(0.02, 0.02, 0.03), dark, Vector3(0, -0.095, 0))
		"w_gloves":
			# --- art seat --- a boxing glove that reads as one: rounded fist, a thumb along its side, cuff with a lace band
			var fist := _part(n, _ball(0.075), Color("#b03a2e"), Vector3(0, 0.025, 0.005))
			fist.scale = Vector3(1.0, 1.12, 0.92)
			var thumb := _part(n, _ball(0.03), Color("#9e3328"), Vector3(0.062, 0.0, 0.03))
			thumb.scale = Vector3(0.8, 1.5, 0.9)
			_part(n, _cyl(0.054, 0.058, 0.075), Color("#f2ead8"), Vector3(0, -0.062, 0))
			_part(n, _cyl(0.059, 0.059, 0.014), Color("#b03a2e"), Vector3(0, -0.05, 0))
		"w_lid":
			_part(n, _cyl(0.2, 0.2, 0.025, 24), steel, Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
			_part(n, _cyl(0.17, 0.17, 0.03, 24), Color("#a7b0b4"), Vector3(0, 0, 0.004), Vector3(PI * 0.5, 0, 0))
			_part(n, _ball(0.035), dark, Vector3(0, 0, 0.03))
		_:
			return null
	return n


## Put a gear model into a player's right hand: long things across the closed fist (like the axe),
## gloves on the fist, the lid on the back of the hand like a shield. Works on every person frame
## because it rides on the rig's own wrist.
static func seat(r: CharacterRig, node: Node3D, id: String) -> bool:
	if r == null or r.wrists.size() < 2 or node == null:
		return false
	var person: bool = r.human != null and not r.human.is_animal
	r.wrists[1].add_child(node)
	var palm := r.human.palm_len() if person else 0.08
	if id == "w_gloves":
		node.position = Vector3(0, -0.6 * palm, 0)
		node.rotation = Vector3.ZERO
		if person:
			r.human.set_grip(1, 1.0, node.transform)
		return true
	if id == "w_lid":
		node.position = Vector3(-0.05, -0.5 * palm, 0)
		node.rotation = Vector3(0, PI * 0.5, 0)
		if person:
			r.human.set_grip(1, 1.0, node.transform)
		return true
	# the handle crosses the palm just under the knuckles, the working end out past the thumb
	var tilt := 0.6
	node.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, -sin(tilt), cos(tilt)), Vector3(0, cos(tilt), sin(tilt))), Vector3(0.026, -0.9 * palm, 0.0))
	# our models point the working end along +Y; the farm tools do too
	if person:
		r.human.set_grip(1, 1.0, node.transform)
	return true


## Rule checks for the unit tests.
static func selftest() -> Array:
	var bad: Array = []
	var o := Vector3(0, 0, 0)
	if LIST.size() < 6 or LIST.size() > 8:
		bad.append("gear: the shop must sell 6 to 8 pieces")
	var seen := {}
	for id: String in LIST:
		var s: Dictionary = GEAR[id]
		if int(s.price) <= 0 or int(s.price) > 20000:
			bad.append("gear: %s price out of range" % id)
		if float(s.cd) < 0.25 or float(s.reach) < 1.5 or float(s.push) > 5.0:
			bad.append("gear: %s numbers out of range" % id)
		var key := "%s/%s/%s" % [s.reach, s.push, s.cd]
		if seen.has(key):
			bad.append("gear: %s feels the same as %s" % [id, seen[key]])
		seen[key] = id
		var m := model(id)
		if m == null:
			bad.append("gear: %s has no hand model" % id)
		else:
			m.free()
		if id_at(index_of(id)) != id:
			bad.append("gear: index round trip %s" % id)
	if id_at(0) != "" or id_at(99) != "" or id_at(-5) != "":
		bad.append("gear: bad index must mean bare fists")
	for gid: String in GunDefs.LIST:
		if id_at(index_of(gid)) != gid or index_of(gid) <= LIST.size():
			bad.append("gear: gun index round trip %s" % gid)
	# reach: the bat reaches further than fists, the slingshot much further but only straight ahead
	if not can_hit_with("w_bat", o, 0.0, Vector3(0, 0, -2.6), false) or can_hit_with("", o, 0.0, Vector3(0, 0, -2.6), false):
		bad.append("gear: bat reach")
	if not can_hit_with("w_sling", o, 0.0, Vector3(0, 0, -9.0), false) or can_hit_with("w_sling", o, 0.0, Vector3(3.0, 0, -6.0), false):
		bad.append("gear: slingshot reach / aim")
	if push_with("w_bat", 0.0).length() <= push_with("w_noodle", 0.0).length():
		bad.append("gear: bat must push harder than the noodle")
	if cooldown_ok("w_bat", 10.0, 9.5) or not cooldown_ok("w_gloves", 10.0, 9.7):
		bad.append("gear: cooldowns")
	# the lid blocks from the front only
	if not blocks("w_lid", 0.0, o, Vector3(0, 0, -2)) or blocks("w_lid", 0.0, o, Vector3(0, 0, 2)) or blocks("w_bat", 0.0, o, Vector3(0, 0, -2)):
		bad.append("gear: lid block rule")
	return bad
