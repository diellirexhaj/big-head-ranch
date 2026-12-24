class_name GunFx
extends Node3D
## Everything a shot shows (combat seat): muzzle flash with a quick light, smoke puff, tracer streak,
## spent shells that bounce, impact puffs by surface, and the slow things (flare, potato, firework) that
## fly in an arc. All pooled and made while the world loads (prewarm), so the first shot does not hitch;
## nothing runs per picture while nothing is flying.

const SURF_NONE := 0
const SURF_SNOW := 1
const SURF_WOOD := 2
const SURF_METAL := 3
const SURF_SOFT := 4      # a friend, the bear, a straw target: no chips, a soft puff
const SURF_GLASS := 5

var _flashes: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _tracers: Array[MeshInstance3D] = []
var _shells: Array[MeshInstance3D] = []
var _live_tracers: Array = []   # [mesh, from, to, t, dur]
var _live_flash: Array = []     # [node, light, t]
var _live_shells: Array = []    # [mesh, vel, spin, t]
var _live_arcs: Array = []      # [node, from, vel, t, dur, kind, light, cb]
var _fi := 0
var _li := 0
var _ti := 0
var _si := 0


func _ready() -> void:
	name = "GunFx"
	top_level = true
	var flash_m := Toon.mat(Color("#ffc65a"), 0.0, 2.6)
	var core_m := Toon.mat(Color("#fff6dc"), 0.0, 4.0)
	for i in 6:
		var f := Node3D.new()
		f.visible = false
		add_child(f)
		# a small cartoon star: a bright core and five short spikes, all facing out of the barrel (-Z)
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.05
		sm.height = 0.1
		sm.radial_segments = 8
		sm.rings = 4
		ball.mesh = sm
		ball.material_override = core_m
		ball.scale = Vector3(1, 1, 1.5)
		ball.position = Vector3(0, 0, -0.045)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(ball)
		for k in 5:
			var sp := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.026
			cm.height = 0.15 if k == 0 else 0.085
			cm.radial_segments = 6
			cm.rings = 1
			sp.mesh = cm
			sp.material_override = flash_m
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if k == 0:
				sp.rotation = Vector3(-PI * 0.5, 0, 0)
				sp.position = Vector3(0, 0, -0.12)
			else:
				var a := TAU * float(k) / 4.0 + 0.4
				var d := Vector3(cos(a), sin(a), -0.9).normalized()
				sp.basis = Basis(Quaternion(Vector3.UP, d))
				sp.position = d * 0.06 + Vector3(0, 0, -0.03)
			f.add_child(sp)
		_flashes.append(f)
	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffe2b8")
		l.light_energy = 0.0
		l.omni_range = 3.6
		l.omni_attenuation = 1.6
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)
	var tr_m := Toon.mat(Color("#fff0b8"), 0.0, 4.0)
	for i in 16:
		var t := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.022, 0.022, 1.0)
		t.mesh = bm
		t.material_override = tr_m
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.visible = false
		add_child(t)
		_tracers.append(t)
	var brass := Toon.mat(Color("#d4a94a"), 0.0, 0.2)
	var red := Toon.mat(Color("#b8322a"), 0.0)
	for i in 12:
		var s := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.008
		c.bottom_radius = 0.008
		c.height = 0.03
		c.radial_segments = 6
		c.rings = 1
		s.mesh = c
		s.material_override = brass
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		add_child(s)
		_shells.append(s)
	# shotgun hulls are red and fatter (the last four of the pool)
	for i in range(8, 12):
		var c2 := CylinderMesh.new()
		c2.top_radius = 0.012
		c2.bottom_radius = 0.012
		c2.height = 0.055
		c2.radial_segments = 6
		c2.rings = 1
		_shells[i].mesh = c2
		_shells[i].material_override = red
	set_process(false)
	_prewarm()


## Everything once, out of sight, while the world is built: the shaders compile now, not on the first shot.
func _prewarm() -> void:
	var far := Vector3(0, -500, 0)
	for f in _flashes:
		f.global_position = far
		f.visible = true
	for t in _tracers:
		t.global_position = far
		t.visible = true
	for s in _shells:
		s.global_position = far
		s.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	for f in _flashes:
		f.visible = false
	for t in _tracers:
		t.visible = false
	for s in _shells:
		s.visible = false
	for c: Color in [Color("#f4f7fa"), Color("#8a6a48"), Color("#ffd23f"), Color("#d6dde0")]:
		var b := Burst.spawn(self, far, c, 2, 0.0, 0.02, 0.05, 0.0, 0.0)
		b.visibility_range_end = 0.001
	# the flare, the potato and the firework: built once now, so their first shot does not stall
	var tmp: Array[Node3D] = []
	for kind: String in ["g_flare", "g_spud", "g_rocket"]:
		var n := _arc_node(kind)
		add_child(n)
		n.global_position = far
		for l in n.find_children("*", "OmniLight3D", false, false):
			(l as OmniLight3D).light_energy = 0.0
		tmp.append(n)
	for c2: Color in [Color("#ff7a5a"), Color("#ffd27a"), Color("#b08850"), Color("#ebe7df")]:
		var b2 := Burst.spawn(self, far, c2, 2, 0.0, 0.02, 0.05, 0.0, 3.0 if c2 != Color("#b08850") and c2 != Color("#ebe7df") else 0.0)
		b2.visibility_range_end = 0.001
	await get_tree().process_frame
	await get_tree().process_frame
	for n2 in tmp:
		if is_instance_valid(n2):
			n2.queue_free()


# ======================================================================== shots
## Flash + light + a wisp of smoke at the muzzle, facing along dir. strong: shotguns and the big rifle.
## The light is a warm white glow of a few metres round the muzzle for one or two pictures.
func flash(at: Vector3, dir: Vector3, strong: bool = false, tint := Color("#ffe2b8")) -> void:
	var f := _flashes[_fi % _flashes.size()]
	_fi += 1
	f.visible = true
	f.global_position = at
	if dir.length() > 0.01:
		var up := Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.RIGHT
		f.global_basis = Basis.looking_at(dir, up)
	var sc := (1.5 if strong else 1.0) * randf_range(0.85, 1.15)
	f.scale = Vector3.ONE * sc
	f.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var l := _lights[_li % _lights.size()]
	_li += 1
	l.visible = true
	l.light_color = tint
	l.global_position = at + dir.normalized() * 0.25
	var e0 := 1.3 if strong else 0.9
	l.light_energy = e0
	l.omni_range = 4.2 if strong else 3.4
	_live_flash.append([f, l, 0.0, e0])
	# a wisp of smoke drifting up a moment after
	var w := get_parent()
	var at2 := at + dir.normalized() * 0.08
	get_tree().create_timer(0.05).timeout.connect(func() -> void:
		if is_instance_valid(w):
			Burst.spawn(w, at2, Color("#ebe7df"), 4 if not strong else 6, 0.22, 0.04 if not strong else 0.055, 1.0, 0.9, 0.0))
	set_process(true)


## A bright streak flying from `from` to `to` (bullet speed: the eye just catches it).
func tracer(from: Vector3, to: Vector3) -> void:
	var d := from.distance_to(to)
	if d < 1.0:
		return
	var t := _tracers[_ti % _tracers.size()]
	_ti += 1
	t.visible = true
	var dur := clampf(d / 260.0, 0.035, 0.32)
	_live_tracers.append([t, from, to, 0.0, dur])
	_place_tracer(t, from, to, 0.0)
	set_process(true)


func _place_tracer(t: MeshInstance3D, from: Vector3, to: Vector3, k: float) -> void:
	var dir := to - from
	var d := dir.length()
	var seg := minf(d * 0.45, 5.5)
	var head := from + dir * clampf(k, 0.0, 1.0)
	var tail := head - dir.normalized() * minf(seg, d * k + 0.3)
	var mid := (head + tail) * 0.5
	var len := maxf(head.distance_to(tail), 0.05)
	var up := Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.RIGHT
	t.global_transform = Transform3D(Basis.looking_at(dir, up).scaled_local(Vector3(1, 1, len)), mid)


## A spent case flies out to the right and up, spins, bounces once and lies still.
func shell(at: Vector3, right: Vector3, red: bool = false) -> void:
	var i := (8 + _si % 4) if red else (_si % 8)
	_si += 1
	var s := _shells[i]
	s.visible = true
	s.global_position = at
	var v := right.normalized() * randf_range(1.6, 2.4) + Vector3(0, randf_range(1.8, 2.6), 0) - right.cross(Vector3.UP).normalized() * randf_range(-0.3, 0.3)
	for e in _live_shells:
		if e[0] == s:
			_live_shells.erase(e)
			break
	# the floor under it, asked once (a porch, a road, the snow)
	var floor_y := at.y - 1.6
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.1, 0), at + Vector3(0, -3.0, 0), 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			floor_y = (hit.position as Vector3).y
	_live_shells.append([s, v, Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14)), 0.0, false, floor_y + 0.012])
	set_process(true)


## The puff where a shot lands, by surface.
func impact(at: Vector3, normal: Vector3, surf: int) -> void:
	var w := get_parent()
	var n := normal if normal.length() > 0.1 else Vector3.UP
	var p := at + n * 0.05
	match surf:
		SURF_SNOW:
			Burst.spawn(w, p, Color("#f4f7fa"), 12, 2.6, 0.12, 0.7, -5.0, 0.0)
			Burst.spawn(w, p, Color("#dfe7ee"), 6, 1.2, 0.2, 0.9, -1.0, 0.0)
		SURF_WOOD:
			Burst.spawn(w, p, Color("#8a6a48"), 9, 3.2, 0.06, 0.6, -8.0, 0.0)
			Burst.spawn(w, p, Color("#d9cbb2"), 5, 1.2, 0.13, 0.6, -0.5, 0.0)
		SURF_METAL:
			Burst.spawn(w, p, Color("#ffd23f"), 10, 5.5, 0.035, 0.28, -9.0, 3.0)
			Burst.spawn(w, p, Color("#d6dde0"), 4, 1.0, 0.1, 0.5, 0.0, 0.0)
		SURF_GLASS:
			Burst.spawn(w, p, Color("#bfe3d4"), 14, 3.8, 0.05, 0.75, -9.0, 0.6)
		SURF_SOFT:
			Burst.spawn(w, p, Color("#f3e3bf"), 8, 2.2, 0.1, 0.5, -3.0, 0.0)
		_:
			Burst.spawn(w, p, Color("#cfc6b6"), 6, 1.6, 0.1, 0.55, -2.0, 0.0)


# ======================================================================== slow things in an arc
## Flare, potato, firework: the same arc on every PC (from + vel, gravity), `cb` runs where it lands.
func arc(kind: String, from: Vector3, vel: Vector3, dur: float, cb: Callable) -> void:
	var n := _arc_node(kind)
	add_child(n)
	n.global_position = from
	var light: OmniLight3D = null
	var ls := n.find_children("*", "OmniLight3D", false, false)
	if not ls.is_empty():
		light = ls[0] as OmniLight3D
	_live_arcs.append([n, from, vel, 0.0, maxf(dur, 0.05), kind, light, cb, 0.0])
	set_process(true)


## The flare (glowing red ball + light), the potato, the firework rocket.
func _arc_node(kind: String) -> Node3D:
	var n := Node3D.new()
	var light: OmniLight3D = null
	match kind:
		"g_flare":
			var m := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.07
			s.height = 0.14
			m.mesh = s
			m.material_override = Toon.mat(Color("#ff4a3a"), 0.0, 6.0)
			n.add_child(m)
			light = OmniLight3D.new()
			light.light_color = Color("#ff5a40")
			light.light_energy = 2.5
			light.omni_range = 9.0
			n.add_child(light)
		"g_spud":
			var m2 := MeshInstance3D.new()
			var s2 := SphereMesh.new()
			s2.radius = 0.055
			s2.height = 0.11
			m2.mesh = s2
			m2.scale = Vector3(1.0, 0.85, 1.35)
			m2.material_override = Toon.mat(Color("#b08850"), 0.0)
			n.add_child(m2)
		_:
			var m3 := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.03
			c.bottom_radius = 0.035
			c.height = 0.32
			m3.mesh = c
			m3.rotation.x = -PI * 0.5
			m3.material_override = Toon.mat(Color("#b8322a"), 0.0, 0.4)
			n.add_child(m3)
			var tip := MeshInstance3D.new()
			var cc := CylinderMesh.new()
			cc.top_radius = 0.0
			cc.bottom_radius = 0.036
			cc.height = 0.09
			tip.mesh = cc
			tip.rotation.x = -PI * 0.5
			tip.position = Vector3(0, 0, -0.2)
			tip.material_override = Toon.mat(Color("#e0b341"), 0.0, 0.6)
			n.add_child(tip)
			light = OmniLight3D.new()
			light.light_color = Color("#ffc86a")
			light.light_energy = 1.4
			light.omni_range = 5.0
			n.add_child(light)
	return n


## Where an arc is after t seconds (the same sum on every PC).
static func arc_at(from: Vector3, vel: Vector3, t: float) -> Vector3:
	return from + vel * t + Vector3(0, -0.5 * 9.8 * t * t, 0)


func _process(delta: float) -> void:
	var busy := false
	# flashes: two frames of star, the light fades a touch slower
	for i in range(_live_flash.size() - 1, -1, -1):
		var e: Array = _live_flash[i]
		e[2] = float(e[2]) + delta
		var t: float = e[2]
		(e[0] as Node3D).visible = t < 0.04
		var l := e[1] as OmniLight3D
		l.light_energy = float(e[3]) * maxf(0.0, 1.0 - t / 0.07)
		if t > 0.075:
			(e[0] as Node3D).visible = false
			l.visible = false
			_live_flash.remove_at(i)
	for i in range(_live_tracers.size() - 1, -1, -1):
		var e2: Array = _live_tracers[i]
		e2[3] = float(e2[3]) + delta
		var k: float = float(e2[3]) / float(e2[4])
		if k >= 1.0:
			(e2[0] as MeshInstance3D).visible = false
			_live_tracers.remove_at(i)
		else:
			_place_tracer(e2[0], e2[1], e2[2], k)
	for i in range(_live_shells.size() - 1, -1, -1):
		var e3: Array = _live_shells[i]
		var s := e3[0] as MeshInstance3D
		e3[3] = float(e3[3]) + delta
		var v: Vector3 = e3[1]
		if not bool(e3[4]):
			v.y -= 9.8 * delta
			s.global_position += v * delta
			s.rotation += (e3[2] as Vector3) * delta
			var gy: float = float(e3[5]) if float(e3[3]) > 0.12 else -INF
			if s.global_position.y < gy:
				s.global_position.y = gy
				if v.y < -1.5:
					v = Vector3(v.x * 0.35, -v.y * 0.3, v.z * 0.35)
				else:
					e3[4] = true
					s.rotation = Vector3(PI * 0.5, randf() * TAU, 0)
			e3[1] = v
		if float(e3[3]) > 2.2:
			s.visible = false
			_live_shells.remove_at(i)
	for i in range(_live_arcs.size() - 1, -1, -1):
		var e4: Array = _live_arcs[i]
		var n := e4[0] as Node3D
		e4[3] = float(e4[3]) + delta
		var t2: float = e4[3]
		var p := arc_at(e4[1], e4[2], minf(t2, e4[4]))
		var vel: Vector3 = (e4[2] as Vector3) + Vector3(0, -9.8 * t2, 0)
		if is_instance_valid(n):
			n.global_position = p
			if vel.length() > 0.1:
				var up := Vector3.UP if absf(vel.normalized().y) < 0.95 else Vector3.RIGHT
				n.global_basis = Basis.looking_at(vel, up)
			# a little trail
			e4[8] = float(e4[8]) + delta
			if float(e4[8]) > 0.05:
				e4[8] = 0.0
				var kind := String(e4[5])
				if kind == "g_flare":
					Burst.spawn(get_parent(), p, Color("#ff7a5a"), 2, 0.4, 0.08, 0.5, 0.6, 2.0)
				elif kind == "g_rocket":
					Burst.spawn(get_parent(), p, Color("#ffd27a"), 3, 1.0, 0.05, 0.35, -2.0, 3.0)
		if t2 >= float(e4[4]):
			var cb: Callable = e4[7]
			if cb.is_valid():
				cb.call(p)
			if is_instance_valid(n):
				if String(e4[5]) == "g_flare":
					_flare_burn(n)
				else:
					n.queue_free()
			_live_arcs.remove_at(i)
	busy = not (_live_flash.is_empty() and _live_tracers.is_empty() and _live_shells.is_empty() and _live_arcs.is_empty())
	if not busy:
		set_process(false)


## A flare that landed keeps burning red for a while, lighting the snow round it.
func _flare_burn(n: Node3D) -> void:
	var light := n.find_children("*", "OmniLight3D", false, false)
	var tw := n.create_tween()
	if not light.is_empty():
		var l := light[0] as OmniLight3D
		l.light_energy = 3.0
		l.omni_range = 11.0
		tw.tween_property(l, "light_energy", 0.0, 6.0).set_ease(Tween.EASE_IN)
	else:
		tw.tween_interval(6.0)
	tw.tween_callback(n.queue_free)
