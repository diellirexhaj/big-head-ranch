class_name OrdersHonestCut
extends RefCounted
## The Honest Cut's shopfront (Old Town butcher, docs/full/GAME_DESIGN.md 10.3) on its pad of the new map.
## Built like the town's shops (the map seat's re-housing recipe): in its own numbers at the world origin
## (front to +Z), then moved onto MapPlan.anchor("butcher") in one step. The buying door, its sign and the
## sale itself belong to the hunt seat (HuntTable at the "butcher_door" spot, which is this pad's planned
## buying door); this file only builds the shop around it, plus a chalkboard with the day's special.

const ACCENT := Color("#8f2f2a")
const TINT := Color("#f2c9b8")

static var _special: Label3D = null
static var _special_day := -1


static func build(root: Node3D) -> void:
	if not MapPlan.on() or Settings.cl_yard or MapPlan.place("butcher").is_empty():
		return
	var f := Node3D.new()
	f.name = "PlanShop_butcher"
	root.add_child(f)
	var b := Props.kenney("city-kit-commercial", "building-e", MapBuilder.TOWN_SCALE, 1.0, TINT)   # a low, wide shop (11 m x 6 m tall)
	var front := 7.0
	if b:
		f.add_child(b)
		b.position = Vector3(0, 0, 3.5)   # the shopfront near the front of its pad; the buying door stands to its right
		MapBuilder._box_collider_for(b, f)
		var dress := Props.vc_begin()
		var wreaths: Array = []
		front = MapBuilder.shopfront_dress(dress, b, 1.0, ACCENT, wreaths)
		_dress(dress, front)
		Props.vc_commit(dress, f, 0.7, 300.0)
		MapDressing.scatter(f, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wreaths, 0.3, false, 220.0)
		var ba := MapBuilder._world_aabb(b)
		var sc := MapBuilder._fit_sign_scale("The Honest Cut", ba.size.x * 0.92, 1.75)
		MapBuilder._sign(f, Vector3(ba.get_center().x, 0.001, front + 0.12), "The Honest Cut", 0.0, sc, 4.45 + 0.42 * sc)
		MapBuilder._night_light(f, Vector3(ba.get_center().x, 3.1, front + 2.4), Color("#ffc98a"), 2.3, 10.0)
	else:
		Props.box(Vector3(12, 8, 12), Color("#d7c9a7"), Vector3(0, 4, 0), f)
		Props.collider_box(Vector3(12, 8, 12), Transform3D(Basis(), Vector3(0, 4, 0)), f)
	MapBuilder._lamp(f, Vector3(-6.0, 0.001, front + 1.6), Color("#ffcf7a"))
	# the day's special on a chalkboard by the door (the design's "chalkboard at the door")
	_special = SocialBoxBuild._label(f, "", Vector3(-3.4, 1.15, front + 0.95), 0.0, 30, Color("#f3efe6"))
	_special.outline_size = 0
	_special.rotation.x = -0.18
	_special.visibility_range_end = 45.0
	var timer := Timer.new()
	timer.wait_time = 5.0
	timer.autostart = true
	timer.timeout.connect(func() -> void: OrdersHonestCut._tick())
	f.add_child(timer)
	f.transform = MapPlan.anchor("butcher")
	_tick()


## Butcher's dressing in the shared merged mesh: a chalkboard easel, a hanging sign bracket, crates of ice.
static func _dress(st: SurfaceTool, front: float) -> void:
	var z := front + 1.0
	Props.vc_box(st, Vector3(0.95, 0.75, 0.05), Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(-3.4, 1.15, z)), Color("#2f3a36"))
	Props.vc_box(st, Vector3(1.05, 0.85, 0.04), Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(-3.4, 1.15, z - 0.03)), Color("#9c6f45"))
	for s: float in [-0.42, 0.42]:
		Props.vc_beam(st, Vector3(-3.4 + s, 0.0, z + 0.18), Vector3(-3.4 + s, 1.5, z - 0.05), 0.05, Color("#9c6f45"))
	# a little cleaver sign on a bracket over the door
	Props.vc_box(st, Vector3(0.08, 0.08, 1.0), Transform3D(Basis(), Vector3(2.6, 3.0, front + 0.5)), Color("#2b2522"))
	Props.vc_box(st, Vector3(0.06, 0.55, 0.85), Transform3D(Basis(), Vector3(2.6, 2.65, front + 0.62)), Color("#c8ced2"))
	Props.vc_box(st, Vector3(0.07, 0.5, 0.18), Transform3D(Basis(), Vector3(2.6, 2.65, front + 0.12)), Color("#6e4a2b"))
	# ice crates by the wall
	for i in 2:
		Props.vc_box(st, Vector3(0.7, 0.45, 0.5), Transform3D(Basis(Vector3.UP, 0.1 * float(i)), Vector3(4.6, 0.23 + 0.45 * float(i), front + 0.5)), Color("#b98a5a"))
		Props.vc_box(st, Vector3(0.6, 0.06, 0.42), Transform3D(Basis(), Vector3(4.6, 0.47 + 0.45 * float(i), front + 0.5)), Color("#e3f1f6"))


static func _tick() -> void:
	if _special == null or not is_instance_valid(_special) or Game.day == _special_day:
		return
	_special_day = Game.day
	var k := String(OrdersData.specials(Game.day).get("butcher", ""))
	_special.text = "TODAY'S SPECIAL\n%s\npaid 1.5 times" % (Defs.plural_name(k) if k != "" else "fresh cuts")
