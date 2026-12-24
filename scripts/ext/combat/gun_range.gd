class_name GunRange
extends Node3D
## Bramble's Range (combat seat): four lanes just south of Bonk & Bramble Outfitters. A covered firing
## line, pop-up bullseye boards, a snowman cut-out sliding on a rail, bottles and tin cans on a fence,
## a snow berm behind. Ring the bell (E) for a 40-second round on your own lane; friends who ring while
## the countdown runs join the same round and race you. Best rounds go on the ranch board, every round
## pays a small prize. Without a round the targets stand for practice. The host keeps the rounds and the
## scores; every PC shows the same targets (the pop-up order comes from the round's seed).
## Here a new player can also borrow any gun from the rack to try it with free range rounds.

const PLACE_NAME := "Bramble's Range"
const ORIGIN := Vector3(-275.0, 0.0, 90.0)   # the middle of the firing line; lanes run south (+Z)
const LANES := 4
const LANE_W := 4.4
const ROUND := 40.0
const COUNTDOWN := 3.0
const PRIZE_PER_POINT := 4                    # cents
const RECORD_BONUS := 2500
const POPS := [10.0, 16.0, 24.0]              # pop-up boards: metres down the lane
const MOVER_Z := 20.0
const BOTTLES_Z := 12.5
const BOTTLES := 5
const POINTS := {"pop": 10, "bull": 25, "mover": 30, "bottle": 15}
const TRY_ROUNDS := 99                        # a loaner's free range rounds

var _rounds: Dictionary = {}     # lane -> {peer, seed, t0 (local seconds), score, broken: {}}
var _pops: Array = []            # [lane][i] -> Node3D (pivot at the bottom, tips back when down)
var _movers: Array = []          # [lane] -> Node3D
var _bottles: Array = []         # [lane][i] -> Node3D
var _lane_lbl: Array = []        # [lane] -> Label3D (score over the lane)
var _board: Label3D
var _base_y := 0.0
var _host_loans: Dictionary = {} # host: peer -> true while they hold a loaner
var _loan_t := 0.0


## --- rh2 seat --- a world point in the range's own (today's) numbers: its pad on the new map, unchanged today.
static func tt(pos: Vector3) -> Vector3:
	return MapPlan.to_today("range", pos)


## --- rh2 seat --- a point of the range written in today's numbers, `up` metres over its ground: today the ground
## under it, on the new map the range's pad (for tests and tours: scripts/ext/combat/gun_test*.gd).
static func w(x: float, up: float, z: float) -> Vector3:
	if MapPlan.rehoused("range"):
		return MapPlan.from_today("range", Vector3(x, up, z))
	return Vector3(x, MapBuilder.height(x, z) + up, z)


static func flat_rect() -> Rect2:
	return Rect2(ORIGIN.x - LANES * LANE_W * 0.5 - 3.0, ORIGIN.z - 4.0, LANES * LANE_W + 6.0, 36.0)


static func label_spot() -> Vector2:
	var lw := MapPlan.from_today("range", Vector3(ORIGIN.x, 0.0, ORIGIN.z + 14.0))   # --- rh2 seat ---
	return Vector2(lw.x, lw.z)


static func near_counter(pos: Vector3) -> bool:
	var q := tt(pos)   # --- rh2 seat ---
	return Vector2(q.x - ORIGIN.x, q.z - ORIGIN.z).length() < 12.0


## Inside the range ground (loaners stay here).
static func on_range(pos: Vector3) -> bool:
	var q := tt(pos)   # --- rh2 seat ---
	return flat_rect().grow(2.0).has_point(Vector2(q.x, q.z))


static func lane_x(lane: int) -> float:
	return ORIGIN.x + (float(lane) - (LANES - 1) * 0.5) * LANE_W


## The board kept in the save: [[name, score], ...] best first, at most 5, junk thrown away.
static func clean_board(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for e: Variant in v:
			if e is Array and (e as Array).size() == 2 and e[0] is String and (e[1] is int or e[1] is float):
				out.append([String(e[0]).substr(0, 24), clampi(int(e[1]), 0, 100000)])
	out.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	return out.slice(0, 5)


## Is pop-up board i of a round with this seed standing up `t` seconds into the round?
static func pop_up(seed: int, i: int, t: float) -> bool:
	if t < 0.0 or t > ROUND:
		return false
	var slot := int(floor(t / 1.4))
	for back in 2:
		var s := slot - back
		if s < 0:
			continue
		var h := absi(hash(seed * 977 + s * 131))
		if h % 3 == i and t - float(s) * 1.4 < 2.3:
			return true
	return false


## Where the sliding snowman is (metres from the lane middle) `t` seconds into a round.
static func mover_x(seed: int, t: float) -> float:
	var sp := 1.3 + float(absi(seed) % 5) * 0.12
	return sin(maxf(t, 0.0) * sp) * 1.5


func _ready() -> void:
	if MapPlan.rehoused("range"):   # --- rh2 seat --- on its Bear Woods Road pad, today's numbers inside
		transform = MapPlan.rehouse_xf("range") * Transform3D(Basis.IDENTITY, Vector3(ORIGIN.x, 0.0, ORIGIN.z))
		_base_y = global_position.y
	else:
		_base_y = MapBuilder.height(ORIGIN.x, ORIGIN.z)
		position = Vector3(ORIGIN.x, _base_y, ORIGIN.z)
	_build()
	set_process(false)
	Game.ext_changed.connect(_on_ext)
	_refresh_board()


func _on_ext(seat: String) -> void:
	if seat == "combat":
		_refresh_board()


# ======================================================================== building it
func _bx(sz: Vector3, pos: Vector3, col: Color, solid: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	m.mesh = b
	m.material_override = Toon.mat(col, 0.0)
	m.position = pos
	(parent if parent else self).add_child(m)
	if solid:
		Props.collider_box(sz, Transform3D(Basis(), pos), self)
	return m


func _cyl(r0: float, r1: float, h: float, pos: Vector3, col: Color, parent: Node3D, rot := Vector3.ZERO, seg: int = 16) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	m.mesh = c
	m.material_override = Toon.mat(col, 0.0)
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


func _txt(text: String, pos: Vector3, px: float, col: Color, size: int, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.position = pos
	(parent if parent else self).add_child(l)
	return l


func _build() -> void:
	var wood := Color("#8a5a33")
	var dark := Color("#5d4037")
	var green := Color("#3f6b4a")
	var cream := Color("#f3e3bf")
	var snow := Color("#f4f7fa")
	var half := LANES * LANE_W * 0.5
	# the firing line: a long counter, lane posts, a green roof with snow on it
	_bx(Vector3(LANES * LANE_W + 1.0, 0.12, 3.4), Vector3(0, 0.06, -0.6), Color("#7a5234"))                       # deck
	_bx(Vector3(LANES * LANE_W + 0.6, 1.0, 0.5), Vector3(0, 0.5, 0.75), wood, true)                               # counter
	_bx(Vector3(LANES * LANE_W + 0.8, 0.08, 0.66), Vector3(0, 1.04, 0.75), cream)
	for i in LANES + 1:
		var x := -half + float(i) * LANE_W
		_bx(Vector3(0.16, 2.9, 0.16), Vector3(x, 1.45, 0.9), dark, true)
		_bx(Vector3(0.16, 2.9, 0.16), Vector3(x, 1.45, -2.0), dark, true)
		if i < LANES:
			_txt(str(i + 1), Vector3(x + LANE_W * 0.5, 0.8, 0.49), 0.006, cream, 72).rotation.y = PI   # read from the firing line
	var roof := _bx(Vector3(LANES * LANE_W + 1.2, 0.12, 3.6), Vector3(0, 3.0, -0.55), green)
	roof.rotation.x = -0.1
	var rs := _bx(Vector3(LANES * LANE_W + 1.0, 0.08, 3.3), Vector3(0, 3.1, -0.55), snow)
	rs.rotation.x = -0.1
	# the sign over the middle (both faces) and the ranch board on the left
	_bx(Vector3(6.2, 0.9, 0.12), Vector3(0, 3.6, 0.95), Color("#4a3121"))
	_txt("BRAMBLE'S RANGE", Vector3(0, 3.6, 1.02), 0.0062, cream, 72)            # read from the lanes
	var sg := _txt("BRAMBLE'S RANGE", Vector3(0, 3.6, 0.88), 0.0062, cream, 72)  # read from the path
	sg.rotation.y = PI
	_bx(Vector3(2.4, 2.0, 0.1), Vector3(-half - 1.6, 1.6, -0.2), Color("#4a3121"), true)
	_bx(Vector3(2.2, 1.8, 0.04), Vector3(-half - 1.6, 1.6, -0.27), Color("#e9dcc0"))
	_board = _txt("", Vector3(-half - 1.6, 1.62, -0.3), 0.0034, Color("#2e2118"), 44)
	_board.rotation.y = PI
	_board.line_spacing = -4.0
	# the bell to start a round (and the loaner rack beside it)
	_bx(Vector3(0.12, 1.5, 0.12), Vector3(half + 0.7, 0.75, 0.2), dark, true)
	var bell := _cyl(0.06, 0.16, 0.2, Vector3(half + 0.7, 1.6, 0.2), Color("#e0b341"), self)
	bell.material_override = Toon.mat(Color("#e0b341"), 0.0, 0.3)
	Interactable.make(get_parent(), position + Vector3(half + 0.7, 0.9, -0.6), 2.2, _bell_prompt, _bell, "RangeBell")
	_bx(Vector3(1.6, 1.4, 0.3), Vector3(half + 1.0, 0.75, -2.2), wood, true)
	_txt("LOANERS\nfree to try", Vector3(half + 1.0, 1.15, -2.04), 0.003, cream, 48).rotation.y = PI
	for k in 3:
		var g := GunModels.model(["g_lever", "g_pump", "g_revolver"][k])
		if g:
			add_child(g)
			g.position = Vector3(half + 0.55 + k * 0.45, 0.85, -2.0)
			g.rotation = Vector3(-PI * 0.5 + 0.15, 0, 0)
	Interactable.make(get_parent(), position + Vector3(half + 1.0, 0.9, -3.0), 1.8, _loan_prompt, _loan, "RangeLoaners")
	# the lanes
	for lane in LANES:
		var lx := lane_x(lane) - ORIGIN.x
		var lp: Array = []
		for i in POPS.size():
			var z: float = POPS[i]
			_bx(Vector3(0.9, 0.35, 0.3), Vector3(lx + (i - 1) * 1.1, 0.17, z + 0.25), Color("#7b8a6a"))   # sandbag
			var piv := Node3D.new()
			piv.position = Vector3(lx + (i - 1) * 1.1, 0.3, z)
			add_child(piv)
			_cyl(0.035, 0.035, 0.9, Vector3(0, 0.45, 0), dark, piv)
			# the rings sit straight under the pivot with the post, so the drawing joins a board into one mesh
			for ring in [[0.36, cream], [0.29, Color("#2e2118")], [0.22, cream], [0.15, Color("#b8322a")], [0.07, cream]]:
				_cyl(ring[0], ring[0], 0.04 + (0.36 - float(ring[0])) * 0.02, Vector3(0, 1.05, 0), ring[1], piv, Vector3(PI * 0.5, 0, 0), 24)
			lp.append(piv)
		_pops.append(lp)
		# the snowman cut-out on its rail
		_bx(Vector3(4.0, 0.08, 0.1), Vector3(lx, 0.5, MOVER_Z + 0.2), dark)
		for rx: float in [-1.9, 1.9]:   # --- rh2 seat --- the rail stands on two posts (it hung in the air)
			_bx(Vector3(0.1, 0.5, 0.1), Vector3(lx + rx, 0.25, MOVER_Z + 0.2), dark)
		var mv := Node3D.new()
		mv.position = Vector3(lx, 0.55, MOVER_Z)
		add_child(mv)
		_cyl(0.32, 0.32, 0.05, Vector3(0, 0.32, 0), snow, mv, Vector3(PI * 0.5, 0, 0), 20)
		_cyl(0.24, 0.24, 0.05, Vector3(0, 0.82, 0), snow, mv, Vector3(PI * 0.5, 0, 0), 20)
		_cyl(0.02, 0.0, 0.16, Vector3(0, 0.82, -0.1), Color("#e2702c"), mv, Vector3(-PI * 0.5, 0, 0), 8)
		for ex: float in [-0.08, 0.08]:
			_cyl(0.025, 0.025, 0.02, Vector3(ex, 0.9, -0.03), Color("#2e2118"), mv, Vector3(PI * 0.5, 0, 0), 8)
		_bx(Vector3(0.5, 0.06, 0.06), Vector3(0, 0.6, -0.03), Color("#b8322a"), false, mv)        # scarf
		_movers.append(mv)
		# the fence with bottles and cans
		_bx(Vector3(3.2, 0.1, 0.14), Vector3(lx, 0.95, BOTTLES_Z), wood)
		for fx: float in [-1.5, 1.5]:
			_bx(Vector3(0.12, 1.0, 0.12), Vector3(lx + fx, 0.5, BOTTLES_Z), dark)
		var lb: Array = []
		for i in BOTTLES:
			var b := Node3D.new()
			b.position = Vector3(lx - 1.2 + i * 0.6, 1.0, BOTTLES_Z)
			add_child(b)
			if i % 2 == 0:
				var gcol := [Color("#4f8a5b"), Color("#8a5a2b"), Color("#5b8aa8")][i % 3] as Color
				_cyl(0.05, 0.05, 0.2, Vector3(0, 0.1, 0), gcol, b, Vector3.ZERO, 10)
				_cyl(0.05, 0.018, 0.07, Vector3(0, 0.235, 0), gcol, b, Vector3.ZERO, 10)
				_cyl(0.02, 0.02, 0.05, Vector3(0, 0.29, 0), gcol, b, Vector3.ZERO, 8)
			else:
				_cyl(0.045, 0.045, 0.13, Vector3(0, 0.065, 0), Color("#9aa3a8"), b, Vector3.ZERO, 12)
				_cyl(0.046, 0.046, 0.06, Vector3(0, 0.065, 0), Color("#b8322a"), b, Vector3.ZERO, 12)
			b.set_meta("glass", i % 2 == 0)
			lb.append(b)
		_bottles.append(lb)
		var ll := _txt("", Vector3(lx, 1.9, 6.0), 0.0032, cream, 64)
		ll.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ll.outline_size = 12
		ll.outline_modulate = Color("#2e2118")
		_lane_lbl.append(ll)
	# the berm: snow over earth, hay bales in front
	var berm := _bx(Vector3(LANES * LANE_W + 4.0, 2.6, 2.6), Vector3(0, 1.0, 29.0), Color("#8f7f6c"), true)
	berm.rotation.x = 0.0
	_bx(Vector3(LANES * LANE_W + 4.2, 0.4, 2.8), Vector3(0, 2.4, 29.0), snow)
	for i in 8:
		_bx(Vector3(1.2, 0.7, 0.8), Vector3(-half + 1.0 + i * (LANES * LANE_W - 2.0) / 7.0, 0.35, 27.2), Color("#d6b25a"))
	# side fences along the lanes
	for sx: float in [-half - 0.5, half + 0.5]:
		for k in 6:
			_bx(Vector3(0.12, 1.1, 0.12), Vector3(sx, 0.55, 3.0 + k * 5.0), dark)
		_bx(Vector3(0.08, 0.1, 25.0), Vector3(sx, 0.95, 15.5), wood)
	# a warm lamp under the roof for the evening
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.6, -0.4)
	lamp.light_color = Color("#ffd9a0")
	lamp.light_energy = 1.2
	lamp.omni_range = 9.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 60.0
	lamp.distance_fade_length = 15.0
	add_child(lamp)
	_draw_limits()


## Cheap from afar (the ranch yard looks across at the range): the targets, bottles, cans, snowmen and loaner
## guns are only drawn within NEAR metres (seen from the lanes, the shop and the path they always are), the
## small boards and texts likewise; the still boxes are joined into a few meshes by StaticMerge (GunRange is
## one of its TOPS) and get their size-based draw distance from DrawLod. Nothing changes from the lanes.
const NEAR := 45.0


func _draw_limits() -> void:
	var near: Array = []
	for lp: Array in _pops:
		near.append_array(lp)
	near.append_array(_movers)
	for lb: Array in _bottles:
		near.append_array(lb)
	for c in get_children():
		if c.name.begins_with("Gun_"):
			near.append(c)
	for n: Node in near:
		_limit(n, NEAR)
	for c in get_children():
		if c is Label3D:
			var l := c as Label3D
			l.visibility_range_end = 220.0 if l.text.begins_with("BRAMBLE") else NEAR
		elif c is MeshInstance3D and (c as MeshInstance3D).material_override != null and c.get_child_count() == 0 and (c as MeshInstance3D).mesh is CylinderMesh and ((c as MeshInstance3D).mesh as CylinderMesh).height < 0.3:
			(c as MeshInstance3D).visibility_range_end = NEAR   # the brass bell (it glows a little)


static func _limit(n: Node, d: float) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visibility_range_end = d
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if d <= 20.0 else (n as GeometryInstance3D).cast_shadow
	for c in n.get_children():
		_limit(c, d)


# ======================================================================== interaction
func _me() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _bell_prompt(_p: Node) -> String:
	for lane: int in _rounds:
		var r: Dictionary = _rounds[lane]
		if int(r.peer) == Net.my_id():
			return ""
		if _t(r) < 0.0:
			return "E: Join the round (%s is about to start)" % Net.player_name(int(r.peer))
	return "E: Ring the bell - a %d-second round" % int(ROUND)


func _bell(_p: Node) -> void:
	Game.request("combat_range", [0])


func _loan_prompt(_p: Node) -> String:
	return "E: Borrow a gun to try (free range rounds)"


func _loan(_p: Node) -> void:
	CombatPanel.open(get_tree(), "", "guns")


# ======================================================================== rounds
func _t(r: Dictionary) -> float:
	return Time.get_ticks_msec() / 1000.0 - float(r.t0)


## Host: a player rang the bell. Joins a round that is still counting down, or starts a new one.
func host_start(peer: int, _mode: int) -> void:
	var p := Game._player_node(peer)
	if p == null or not near_counter(p.global_position):
		return
	for lane: int in _rounds:
		if int(_rounds[lane].peer) == peer:
			return
	var free := -1
	for lane in LANES:
		if not _rounds.has(lane):
			free = lane
			break
	if free < 0:
		Game._toast_to(peer, "All four lanes are busy - wait for a round to end.")
		return
	var now := Time.get_ticks_msec() / 1000.0
	var t0 := now + COUNTDOWN
	var seed := int(Time.get_ticks_usec() % 100000)
	for lane: int in _rounds:
		var r: Dictionary = _rounds[lane]
		if float(r.t0) > now + 0.5:
			t0 = float(r.t0)       # race them: the same start, the same targets
			seed = int(r.seed)
	for id in Net.targets():
		range_round.rpc_id(id, free, peer, seed, t0 - now)
	range_round(free, peer, seed, t0 - now)


## Host -> everyone: a round on this lane starts in `wait` seconds.
@rpc("authority", "call_remote", "reliable")
func range_round(lane: int, peer: int, seed: int, wait: float) -> void:
	if lane < 0 or lane >= LANES or not is_finite(wait):
		return
	_rounds[lane] = {"peer": peer, "seed": seed, "t0": Time.get_ticks_msec() / 1000.0 + clampf(wait, 0.0, 5.0), "score": 0, "broken": {}, "best": false}
	_reset_lane(lane)
	set_process(true)
	if peer == Net.my_id():
		Events.toast.emit("Lane %d is yours - %d seconds, shoot everything that pops up!" % [lane + 1, int(ROUND)])
	var gn := GunNet.inst
	if gn:
		get_tree().create_timer(clampf(wait, 0.0, 5.0)).timeout.connect(func() -> void:
			if is_instance_valid(gn):
				gn.audio.play("range_start", to_global(Vector3(lane_x(lane) - ORIGIN.x, 2.0, 0))))


func _reset_lane(lane: int) -> void:
	for b: Node3D in _bottles[lane]:
		b.visible = true
		b.rotation = Vector3.ZERO
		b.position.y = 1.0


## The local hit test for shots: [distance, target id, surface] or [] (target id = lane * 100 + index:
## 0..2 pop-ups, 3 the snowman, 10.. the bottles and cans).
func ray_hit(from: Vector3, dir: Vector3, max_d: float) -> Array:
	var best: Array = []
	var bd := max_d
	var tf := tt(from)   # --- rh2 seat --- the lane test in the range's own numbers
	var td := MapPlan.rehouse_xf("range").basis.inverse() * dir
	for lane in LANES:
		var lx := lane_x(lane)
		if absf((tf + td * ((ORIGIN.z + 15.0 - tf.z) / td.z if absf(td.z) > 0.01 else 0.0)).x - lx) > 9.0 and absf(tf.x - lx) > 9.0:
			continue
		for i in POPS.size():
			var piv: Node3D = _pops[lane][i]
			if piv.rotation.x > 0.5:
				continue   # lying down
			var c := piv.global_position + Vector3(0, 1.05, 0)
			var d := _disc_hit(from, dir, c, 0.38)
			if d >= 0.0 and d < bd:
				bd = d
				best = [d, lane * 100 + i, GunFx.SURF_WOOD]
		var mv: Node3D = _movers[lane]
		var d2 := _disc_hit(from, dir, mv.global_position + Vector3(0, 0.55, 0), 0.5)
		if d2 >= 0.0 and d2 < bd:
			bd = d2
			best = [d2, lane * 100 + 3, GunFx.SURF_SOFT]
		for i in BOTTLES:
			var b: Node3D = _bottles[lane][i]
			if not b.visible:
				continue
			var d3 := GunNet._capsule_hit(from, dir, b.global_position + Vector3(0, 0.05, 0), b.global_position + Vector3(0, 0.22, 0), 0.075)
			if d3 >= 0.0 and d3 < bd:
				bd = d3
				best = [d3, lane * 100 + 10 + i, GunFx.SURF_GLASS if bool(b.get_meta("glass", false)) else GunFx.SURF_METAL]
	return best


## A target board facing the firing line (north, -Z): where the ray crosses its plane, if inside.
static func _disc_hit(from: Vector3, dir: Vector3, c: Vector3, r: float) -> float:
	if absf(dir.z) < 0.001:
		return -1.0
	var t := (c.z - from.z) / dir.z
	if t < 0.0:
		return -1.0
	var p := from + dir * t
	return t if Vector2(p.x - c.x, p.y - c.y).length() <= r else -1.0


## Host: a checked shot hit range target `tid`. Scores it when it is the shooter's lane and the round is on.
func host_hit(peer: int, tid: int, tpoint: Vector3) -> void:
	var lane := tid / 100
	var idx := tid % 100
	if lane < 0 or lane >= LANES:
		return
	var pts := 0
	var r: Dictionary = _rounds.get(lane, {})
	var live := not r.is_empty() and int(r.peer) == peer and _t(r) >= 0.0 and _t(r) <= ROUND
	if idx < 3:
		var piv: Node3D = _pops[lane][idx]
		var c := piv.global_position + Vector3(0, 1.05, 0)
		if tpoint.distance_to(c) > 0.9:
			return
		if live:
			var t := _t(r)
			if not (pop_up(int(r.seed), idx, t) or pop_up(int(r.seed), idx, t - 0.35)):
				return
			pts = int(POINTS.bull) if Vector2(tpoint.x - c.x, tpoint.y - c.y).length() < 0.12 else int(POINTS.pop)
			var key := "p%d_%d" % [idx, int(floor(t / 1.4))]
			if (r.broken as Dictionary).has(key):
				return
			(r.broken as Dictionary)[key] = true
	elif idx == 3:
		var mv: Node3D = _movers[lane]
		if tpoint.distance_to(mv.global_position + Vector3(0, 0.55, 0)) > 1.6:
			return
		if live:
			pts = int(POINTS.mover)
	elif idx >= 10 and idx < 10 + BOTTLES:
		if live:
			if (r.broken as Dictionary).has("b%d" % idx):
				return
			(r.broken as Dictionary)["b%d" % idx] = true
			pts = int(POINTS.bottle)
	else:
		return
	if live:
		r.score = int(r.score) + pts
		if pts > 0:   # --- story seat --- a scored hit counts for "Hit 3 targets at Hattie's range" (chapter 4)
			StoryExt.note("range_hits", "", 1, peer)
	var score := int(r.score) if live else 0
	for id in Net.targets():
		range_hit.rpc_id(id, lane, idx, pts, score)
	range_hit(lane, idx, pts, score)


## Host -> everyone: a range target was hit (points 0 = practice).
@rpc("authority", "call_remote", "reliable")
func range_hit(lane: int, idx: int, pts: int, score: int) -> void:
	if lane < 0 or lane >= LANES:
		return
	var gn := GunNet.inst
	var at := Vector3.ZERO
	if idx < 3:
		var piv: Node3D = _pops[lane][idx]
		at = piv.global_position + Vector3(0, 1.05, 0)
		if gn:
			gn.audio.play("ding" if pts != int(POINTS.pop) else "thock", at)
		var tw := piv.create_tween()
		tw.tween_property(piv, "rotation:x", 1.45, 0.16).set_ease(Tween.EASE_IN)
		if not _rounds.has(lane):
			tw.tween_interval(1.6)
			tw.tween_property(piv, "rotation:x", 0.0, 0.3)
	elif idx == 3:
		var mv: Node3D = _movers[lane]
		at = mv.global_position + Vector3(0, 0.7, 0)
		if gn:
			gn.audio.play("thock", at)
		var tw2 := mv.create_tween()
		tw2.tween_property(mv, "rotation:z", 0.3, 0.06)
		tw2.tween_property(mv, "rotation:z", 0.0, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	elif idx >= 10 and idx < 10 + BOTTLES:
		var b: Node3D = _bottles[lane][idx - 10]
		at = b.global_position + Vector3(0, 0.12, 0)
		var glass := bool(b.get_meta("glass", false))
		if gn:
			gn.audio.play("bottle" if glass else "ping", at)
		if glass:
			b.visible = false
			Burst.spawn(get_parent(), at, Color("#bfe3d4"), 14, 3.2, 0.05, 0.7, -9.0, 0.6)
		else:
			# a can jumps off the fence
			var tw3 := b.create_tween()
			tw3.tween_property(b, "position", b.position + Vector3(randf_range(-0.4, 0.4), 0.6, 0.9), 0.25).set_ease(Tween.EASE_OUT)
			tw3.parallel().tween_property(b, "rotation", Vector3(2.5, 0, 1.4), 0.25)
			tw3.tween_property(b, "position:y", 0.05, 0.25).set_ease(Tween.EASE_IN)
			tw3.tween_callback(func() -> void: b.visible = false)
		if not _rounds.has(lane):
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				if is_instance_valid(b) and not _rounds.has(lane):
					b.visible = true
					b.rotation = Vector3.ZERO
					b.position = Vector3(lane_x(lane) - ORIGIN.x - 1.2 + (idx - 10) * 0.6, 1.0, BOTTLES_Z))
	if pts > 0:
		if _rounds.has(lane):
			_rounds[lane].score = score
		_float(at + Vector3(0, 0.5, 0), "+%d" % pts)


func _float(at: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	l.font_size = 80
	l.pixel_size = 0.004
	l.outline_size = 18
	l.modulate = Color("#e0b341")
	l.outline_modulate = Color("#2e2118")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	get_parent().add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y + 0.8, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.tween_callback(l.queue_free)


## Only while a round runs: targets pop up and down, the snowman slides, the lane shows the score.
func _process(_delta: float) -> void:
	if _rounds.is_empty():
		set_process(false)
		return
	for lane: int in _rounds.keys():
		var r: Dictionary = _rounds[lane]
		var t := _t(r)
		for i in POPS.size():
			var piv: Node3D = _pops[lane][i]
			var key := "p%d_%d" % [i, int(floor(t / 1.4))]
			var up := pop_up(int(r.seed), i, t) and not (r.broken as Dictionary).has(key)
			piv.rotation.x = move_toward(piv.rotation.x, 0.0 if up else 1.45, _delta * 9.0)
		var mv: Node3D = _movers[lane]
		mv.position.x = lane_x(lane) - ORIGIN.x + mover_x(int(r.seed), t)
		var ll: Label3D = _lane_lbl[lane]
		if t < 0.0:
			ll.text = "%s\n%d" % [Net.player_name(int(r.peer)), int(ceil(-t))]
		else:
			ll.text = "%s\n%d   (%ds)" % [Net.player_name(int(r.peer)), int(r.score), int(maxf(0.0, ROUND - t))]
		if t > ROUND:
			_end_round(lane)


func _end_round(lane: int) -> void:
	var r: Dictionary = _rounds[lane]
	_rounds.erase(lane)
	(_lane_lbl[lane] as Label3D).text = ""
	for piv: Node3D in _pops[lane]:
		var tw := piv.create_tween()
		tw.tween_property(piv, "rotation:x", 0.0, 0.4)
	var gn := GunNet.inst
	if gn:
		gn.audio.play("range_end", to_global(Vector3(lane_x(lane) - ORIGIN.x, 2.0, 0)))
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if not _rounds.has(lane):
			_reset_lane(lane))
	if multiplayer.is_server():
		_host_pay(int(r.peer), int(r.score))


## Host: the prize, and the board if it is a ranch best.
func _host_pay(peer: int, score: int) -> void:
	var name := Net.player_name(peer)
	var best := 0
	for e: Array in CombatExt.range_best:
		best = maxi(best, int(e[1]))
	var prize := score * PRIZE_PER_POINT
	var record := score > best and score > 0
	if record:
		prize += RECORD_BONUS
	CombatExt.range_best.append([name, score])
	CombatExt.range_best = clean_board(CombatExt.range_best)
	if prize > 0:
		Game.wallet += prize
		Game._mark("econ")
	Game.ext_sync("combat")
	var msg := "%s shot %d points at %s and won %s for the ranch" % [name, score, PLACE_NAME, CombatGear.money(prize)]
	Game._announce(msg + (" - a new ranch record!" if record else "."))
	print("[guns] range round over: %d scored %d, prize %d" % [peer, score, prize])


func _refresh_board() -> void:
	if _board == null:
		return
	var lines := ["RANCH BEST", ""]
	var i := 1
	for e: Array in CombatExt.range_best:
		lines.append("%d. %s  %d" % [i, String(e[0]), int(e[1])])
		i += 1
	if CombatExt.range_best.is_empty():
		lines.append("(no rounds yet)")
	_board.text = "\n".join(lines)


func round_of(peer: int) -> Dictionary:
	for lane: int in _rounds:
		if int(_rounds[lane].peer) == peer:
			var r: Dictionary = (_rounds[lane] as Dictionary).duplicate()
			r["lane"] = lane
			r["t"] = _t(_rounds[lane])
			return r
	return {}


# ======================================================================== loaners
## Host: a player wants to try a gun at the range (free rounds). It goes back when they leave the range.
static func host_try(peer: int, gun: String) -> void:
	var p := Game._player_node(peer)
	if p == null or not GunDefs.is_gun(gun) or not near_counter(p.global_position):
		return
	CombatExt.held[str(peer)] = gun
	CombatExt.loans[str(peer)] = gun
	Game.ext_sync("combat")
	if GunNet.inst:
		GunNet.inst.wake()
	Game._toast_to(peer, "Bramble lends you the %s - free range rounds. It stays at the range." % GunDefs.label(gun))


## Rule checks for the unit tests.
static func selftest() -> Array:
	var bad: Array = []
	# the same pop-ups from the same seed; never two boards of one lane at once from one slot
	var ups := 0
	for k in 280:
		var t := float(k) * 0.143
		var n := 0
		for i in 3:
			if pop_up(1234, i, t):
				n += 1
			if pop_up(1234, i, t) != pop_up(1234, i, t):
				bad.append("range: pop-ups must be the same every time")
		ups += n
		if n > 2:
			bad.append("range: too many boards up at once")
	if ups < 100:
		bad.append("range: boards must pop up often enough (%d)" % ups)
	if pop_up(1234, 0, -1.0) or pop_up(1234, 0, ROUND + 1.0):
		bad.append("range: nothing pops up outside the round")
	if absf(mover_x(5, 3.0) - mover_x(5, 3.0)) > 0.0001 or absf(mover_x(5, 3.0)) > 1.6:
		bad.append("range: the snowman slides the same everywhere, inside its rail")
	var b := clean_board([["A", 10], ["B", 50], [3, 4], ["C", 30], ["D", 20], ["E", 40], ["F", 60]])
	if b.size() != 5 or String(b[0][0]) != "F" or int(b[4][1]) != 20:
		bad.append("range: the board keeps the best five")
	if not flat_rect().has_point(Vector2(ORIGIN.x, ORIGIN.z + 20.0)):
		bad.append("range: the lanes must be on flat ground")
	return bad
