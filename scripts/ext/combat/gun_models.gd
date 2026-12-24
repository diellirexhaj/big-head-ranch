class_name GunModels
extends RefCounted
## The guns of the rack, built in code from simple shapes in the game's toon look (no image files, no AI
## art). Chunky cartoon proportions, warm woods, blued steel, brass, one painted accent each.
## Frame of every model: the origin is where the right fist closes round the grip, +Y is up and the
## barrel points along -Z (Godot's forward). Marker nodes the pose and the effects use:
##   Muzzle  the barrel tip (flash, tracer)       Fore   where the left hand holds (fore-end / support)
##   Butt    the stock's butt pad (shoulder)      Eject  where a spent shell flies out
##   Load    where rounds go in (reload motion)   Scope  the scope's eyepiece (scoped rifle)
## Moving parts (posed by GunPose): Lever, Pump, Hinge, Cylinder, Slide, Bolt.

const WALNUT := Color("#7a4a2a")
const WALNUT_DARK := Color("#5a3420")
const OAK := Color("#a8743f")
const BLUED := Color("#363d46")
const STEEL := Color("#8f989e")
const NICKEL := Color("#b9c0c4")
const BRASS := Color("#c9a24a")
const DARK := Color("#24221f")
const CREAM := Color("#efe6d2")


static func _m(col: Color, glow: float = 0.0) -> Material:
	return Toon.mat(col, 0.0, glow)


static func _box(p: Node3D, sz: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	m.mesh = b
	m.material_override = _m(col)
	m.position = pos
	m.rotation = rot
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	return m


## A cylinder lying along Z (a barrel, a tube), centred at pos.
static func _tube(p: Node3D, r0: float, r1: float, length: float, pos: Vector3, col: Color, seg: int = 12) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1       # top = towards -Z (the muzzle end)
	c.bottom_radius = r0
	c.height = length
	c.radial_segments = seg
	c.rings = 1
	m.mesh = c
	m.material_override = _m(col)
	m.position = pos
	m.rotation = Vector3(-PI * 0.5, 0, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	return m


static func _ball(p: Node3D, r: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	m.mesh = s
	m.material_override = _m(col)
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	return m


static func _ring(p: Node3D, r: float, thick: float, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = r - thick
	t.outer_radius = r
	t.rings = 14
	t.ring_segments = 6
	m.mesh = t
	m.material_override = _m(col)
	m.position = pos
	m.rotation = rot
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	return m


static func _mark(p: Node3D, n: String, pos: Vector3) -> Node3D:
	var m := Node3D.new()
	m.name = n
	m.position = pos
	p.add_child(m)
	return m


static func _pivot(p: Node3D, n: String, pos: Vector3) -> Node3D:
	return _mark(p, n, pos)


## The stock of a long gun behind the grip: wrist, comb, butt with a dark pad. back = butt pad z.
static func _stock(n: Node3D, back: float, col: Color, drop: float = 0.05) -> void:
	_box(n, Vector3(0.034, 0.05, 0.13), Vector3(0, 0.0, 0.035), col, Vector3(0.28, 0, 0))            # wrist / pistol grip
	var len := back - 0.08
	var s := _box(n, Vector3(0.04, 0.085, len), Vector3(0, 0.02 - drop * 0.5, 0.08 + len * 0.5), col, Vector3(-drop * 0.9, 0, 0))
	s.scale = Vector3(1, 1, 1)
	_box(n, Vector3(0.042, 0.125, 0.07), Vector3(0, -0.01 - drop, back - 0.05), col, Vector3(-0.05, 0, 0))   # butt
	_box(n, Vector3(0.044, 0.13, 0.018), Vector3(0, -0.012 - drop, back - 0.006), DARK, Vector3(-0.05, 0, 0))  # pad
	_mark(n, "Butt", Vector3(0, -0.012 - drop, back))


## The trigger and its guard under a receiver whose bottom is at y.
static func _trigger(n: Node3D, y: float, z: float) -> void:
	_ring(n, 0.024, 0.006, Vector3(0, y - 0.018, z), DARK, Vector3(0, 0, PI * 0.5))
	_box(n, Vector3(0.006, 0.022, 0.008), Vector3(0, y - 0.014, z + 0.004), DARK, Vector3(0.3, 0, 0))


static func model(id: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Gun_" + id
	match id:
		"g_pistol":
			# Snowcap Auto: dark slide over a steel frame, cream grips with a red snowcap dot
			_box(n, Vector3(0.03, 0.11, 0.046), Vector3(0, -0.012, 0.012), CREAM, Vector3(0.26, 0, 0))   # grip
			_box(n, Vector3(0.034, 0.03, 0.03), Vector3(0, -0.07, 0.03), DARK, Vector3(0.26, 0, 0))      # mag base
			_ball(n, 0.009, Vector3(0.017, 0.0, 0.01), Color("#c0392b"))
			_box(n, Vector3(0.03, 0.024, 0.15), Vector3(0, 0.045, -0.045), STEEL)                          # frame
			var slide := _pivot(n, "Slide", Vector3.ZERO)
			_box(slide, Vector3(0.033, 0.036, 0.19), Vector3(0, 0.072, -0.052), BLUED)
			for k in 4:
				_box(slide, Vector3(0.034, 0.03, 0.004), Vector3(0, 0.072, 0.012 + k * 0.009), DARK)       # grip serrations
			_box(slide, Vector3(0.008, 0.012, 0.01), Vector3(0, 0.094, -0.135), DARK)                        # front sight
			_box(slide, Vector3(0.026, 0.01, 0.01), Vector3(0, 0.094, 0.03), DARK)                           # rear sight
			_tube(n, 0.009, 0.009, 0.02, Vector3(0, 0.072, -0.152), DARK, 10)
			_trigger(n, 0.035, -0.03)
			_mark(n, "Muzzle", Vector3(0, 0.072, -0.165))
			_mark(n, "Fore", Vector3(-0.034, -0.036, -0.018))
			_mark(n, "Eject", Vector3(0.02, 0.08, -0.03))
			_mark(n, "Load", Vector3(0, -0.085, 0.035))
		"g_revolver":
			# Peacemaker Six: nickel frame, long barrel, six-shot cylinder, walnut bird's-head grip
			_box(n, Vector3(0.032, 0.1, 0.042), Vector3(0, -0.01, 0.018), WALNUT, Vector3(0.42, 0, 0))
			_ball(n, 0.022, Vector3(0, -0.058, 0.04), WALNUT)
			_box(n, Vector3(0.03, 0.05, 0.085), Vector3(0, 0.06, -0.022), NICKEL)                          # frame
			_box(n, Vector3(0.012, 0.022, 0.02), Vector3(0, 0.092, 0.02), NICKEL, Vector3(-0.5, 0, 0))     # hammer
			var cyl := _pivot(n, "Cylinder", Vector3(0, 0.066, -0.04))
			_tube(cyl, 0.027, 0.027, 0.055, Vector3.ZERO, STEEL, 12)
			for k in 6:
				var a := TAU * k / 6.0
				_tube(cyl, 0.0065, 0.0065, 0.057, Vector3(cos(a) * 0.017, sin(a) * 0.017, 0), DARK, 6)
			_tube(n, 0.012, 0.011, 0.17, Vector3(0, 0.078, -0.155), NICKEL, 12)                          # barrel
			_tube(n, 0.006, 0.006, 0.13, Vector3(0, 0.056, -0.13), STEEL, 6)                               # ejector rod
			_box(n, Vector3(0.006, 0.014, 0.012), Vector3(0, 0.094, -0.23), NICKEL)                        # front sight
			_trigger(n, 0.037, -0.005)
			_mark(n, "Muzzle", Vector3(0, 0.078, -0.245))
			_mark(n, "Fore", Vector3(-0.034, -0.036, -0.014))
			_mark(n, "Eject", Vector3(0.01, 0.07, -0.04))
			_mark(n, "Load", Vector3(0.0, 0.066, -0.01))
		"g_lever":
			# Frontier Lever Rifle: brass receiver, octagon-ish barrel over a tube magazine, oak wood
			_stock(n, 0.36, OAK, 0.05)
			_box(n, Vector3(0.036, 0.07, 0.17), Vector3(0, 0.04, -0.085), BRASS)                             # receiver
			_box(n, Vector3(0.006, 0.03, 0.05), Vector3(0.019, 0.05, -0.08), DARK)                           # loading gate
			_tube(n, 0.0135, 0.0125, 0.56, Vector3(0, 0.062, -0.45), BLUED, 8)                             # barrel
			_tube(n, 0.0095, 0.0095, 0.44, Vector3(0, 0.036, -0.39), BLUED, 8)                             # tube magazine
			_box(n, Vector3(0.036, 0.034, 0.21), Vector3(0, 0.044, -0.27), OAK)                             # fore-end
			_tube(n, 0.019, 0.019, 0.016, Vector3(0, 0.05, -0.385), BRASS, 10)                             # barrel band
			_tube(n, 0.016, 0.016, 0.014, Vector3(0, 0.05, -0.6), BLUED, 10)
			_box(n, Vector3(0.006, 0.016, 0.014), Vector3(0, 0.08, -0.71), BRASS)                          # bead sight
			_box(n, Vector3(0.018, 0.012, 0.02), Vector3(0, 0.078, -0.2), DARK)                            # rear sight
			_box(n, Vector3(0.012, 0.022, 0.02), Vector3(0, 0.084, 0.002), BLUED, Vector3(-0.5, 0, 0))     # hammer
			var lever := _pivot(n, "Lever", Vector3(0, 0.0, -0.11))
			_box(lever, Vector3(0.012, 0.012, 0.1), Vector3(0, -0.012, 0.05), BLUED)
			_ring(lever, 0.034, 0.008, Vector3(0, -0.03, 0.105), BLUED, Vector3(0, 0, PI * 0.5))           # the loop
			_mark(n, "Muzzle", Vector3(0, 0.062, -0.735))
			_mark(n, "Fore", Vector3(0, 0.04, -0.28))
			_mark(n, "Eject", Vector3(0.0, 0.085, -0.07))
			_mark(n, "Load", Vector3(0.02, 0.05, -0.08))
		"g_double":
			# Twin Holly Coach Gun: two barrels side by side, case-hardened steel, walnut, holly-red bead
			_stock(n, 0.34, WALNUT, 0.06)
			_box(n, Vector3(0.05, 0.06, 0.1), Vector3(0, 0.035, -0.06), STEEL)                              # action
			for s: float in [-1.0, 1.0]:
				_box(n, Vector3(0.008, 0.02, 0.02), Vector3(s * 0.013, 0.074, -0.004), BLUED, Vector3(-0.5, 0, 0))   # hammers
			var hinge := _pivot(n, "Hinge", Vector3(0, 0.02, -0.105))
			for s: float in [-1.0, 1.0]:
				_tube(hinge, 0.0155, 0.0145, 0.48, Vector3(s * 0.0152, 0.038, -0.24), BLUED, 10)
			_box(hinge, Vector3(0.012, 0.01, 0.46), Vector3(0, 0.056, -0.24), BLUED)                         # rib
			_box(hinge, Vector3(0.042, 0.03, 0.17), Vector3(0, 0.006, -0.1), WALNUT)                         # fore-end
			_ball(hinge, 0.006, Vector3(0, 0.064, -0.47), Color("#c0392b"))                                  # holly bead
			_trigger(n, 0.006, -0.02)
			_mark(hinge, "Muzzle", Vector3(0, 0.038, -0.48))
			_mark(n, "Fore", Vector3(0, 0.022, -0.21))
			_mark(n, "Eject", Vector3(0, 0.06, -0.11))
			_mark(n, "Load", Vector3(0, 0.06, -0.12))
		"g_pump":
			# Thunder Pump 12: dark receiver, ribbed slide fore-end, oak stock
			_stock(n, 0.36, OAK, 0.05)
			_box(n, Vector3(0.042, 0.075, 0.2), Vector3(0, 0.04, -0.1), DARK)                                # receiver
			_box(n, Vector3(0.006, 0.026, 0.07), Vector3(0.022, 0.05, -0.1), STEEL)                          # port
			_tube(n, 0.0155, 0.0145, 0.52, Vector3(0, 0.064, -0.46), BLUED, 10)                            # barrel
			_tube(n, 0.012, 0.012, 0.42, Vector3(0, 0.032, -0.41), BLUED, 10)                              # magazine tube
			var pump := _pivot(n, "Pump", Vector3.ZERO)
			_tube(pump, 0.024, 0.024, 0.17, Vector3(0, 0.034, -0.31), OAK, 12)
			for k in 4:
				_tube(pump, 0.0255, 0.0255, 0.008, Vector3(0, 0.034, -0.25 - k * 0.04), WALNUT_DARK, 12)
			_box(n, Vector3(0.006, 0.012, 0.01), Vector3(0, 0.082, -0.715), BRASS)
			_trigger(n, 0.002, -0.03)
			_mark(n, "Muzzle", Vector3(0, 0.064, -0.725))
			_mark(pump, "Fore", Vector3(0, 0.03, -0.31))
			_mark(n, "Eject", Vector3(0.025, 0.06, -0.1))
			_mark(n, "Load", Vector3(0, 0.0, -0.13))
		"g_scoped":
			# Longhorn Scout: long walnut stock, blued bolt action, black scope with brass rings
			_stock(n, 0.4, WALNUT, 0.04)
			_box(n, Vector3(0.04, 0.03, 0.22), Vector3(0, 0.0, -0.13), WALNUT)                               # stock belly
			_tube(n, 0.02, 0.02, 0.2, Vector3(0, 0.045, -0.06), BLUED, 12)                                 # receiver
			var bolt := _pivot(n, "Bolt", Vector3(0, 0.045, 0.02))
			_box(bolt, Vector3(0.05, 0.008, 0.008), Vector3(0.028, 0.0, 0.0), BLUED)
			_ball(bolt, 0.011, Vector3(0.055, -0.004, 0.0), BLUED)
			_tube(n, 0.0135, 0.011, 0.6, Vector3(0, 0.045, -0.46), BLUED, 10)                              # barrel
			_box(n, Vector3(0.04, 0.034, 0.32), Vector3(0, 0.018, -0.33), WALNUT)                            # fore-end
			_tube(n, 0.019, 0.019, 0.27, Vector3(0, 0.112, -0.07), DARK, 14)                               # scope tube
			_tube(n, 0.019, 0.027, 0.05, Vector3(0, 0.112, -0.225), DARK, 14)                              # front bell
			_tube(n, 0.025, 0.021, 0.05, Vector3(0, 0.112, 0.085), DARK, 14)                               # eyepiece
			_tube(n, 0.0236, 0.0236, 0.004, Vector3(0, 0.112, -0.252), Color("#9fd0e8", 1.0), 14)         # lens glint
			for z: float in [-0.13, 0.0]:
				_tube(n, 0.023, 0.023, 0.018, Vector3(0, 0.112, z), BRASS, 12)
				_box(n, Vector3(0.016, 0.06, 0.018), Vector3(0, 0.08, z), BRASS)
			_box(n, Vector3(0.012, 0.016, 0.016), Vector3(0, 0.14, -0.06), DARK)                           # turret
			_trigger(n, -0.015, -0.03)
			_mark(n, "Muzzle", Vector3(0, 0.045, -0.765))
			_mark(n, "Fore", Vector3(0, 0.016, -0.3))
			_mark(n, "Eject", Vector3(0.02, 0.06, -0.06))
			_mark(n, "Load", Vector3(0, 0.07, -0.06))
			_mark(n, "Scope", Vector3(0, 0.112, 0.11))
		"g_flare":
			# Northstar Flare Pistol: chunky signal-orange body, wide bore, a gold star on the side
			var orange := Color("#e2702c")
			_box(n, Vector3(0.036, 0.11, 0.05), Vector3(0, -0.012, 0.014), orange, Vector3(0.3, 0, 0))
			_box(n, Vector3(0.04, 0.05, 0.09), Vector3(0, 0.05, -0.01), orange)
			var hinge2 := _pivot(n, "Hinge", Vector3(0, 0.03, -0.05))
			_tube(hinge2, 0.024, 0.026, 0.17, Vector3(0, 0.035, -0.08), orange, 14)
			_tube(hinge2, 0.016, 0.016, 0.172, Vector3(0, 0.035, -0.08), DARK, 10)
			_ball(n, 0.012, Vector3(0.022, 0.05, -0.01), BRASS)
			_box(n, Vector3(0.012, 0.022, 0.02), Vector3(0, 0.084, 0.03), DARK, Vector3(-0.5, 0, 0))
			_trigger(n, 0.026, -0.015)
			_mark(hinge2, "Muzzle", Vector3(0, 0.035, -0.17))
			_mark(n, "Fore", Vector3(-0.034, -0.036, -0.014))
			_mark(n, "Eject", Vector3(0.0, 0.07, -0.05))
			_mark(n, "Load", Vector3(0, 0.07, -0.05))
		"g_spud":
			# Spud Thumper: a cream pipe cannon - fat chamber at the shoulder, long barrel, red igniter
			_box(n, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.035, 0.0), DARK, Vector3(0.25, 0, 0))         # grip
			_tube(n, 0.055, 0.055, 0.3, Vector3(0, 0.045, 0.13), CREAM, 16)                                # chamber
			_tube(n, 0.06, 0.06, 0.03, Vector3(0, 0.045, 0.285), Color("#d8cdb6"), 16)                     # end cap
			_tube(n, 0.056, 0.034, 0.06, Vector3(0, 0.045, -0.05), Color("#d8cdb6"), 16)                   # reducer
			_tube(n, 0.031, 0.031, 0.62, Vector3(0, 0.045, -0.39), CREAM, 14)                              # barrel
			_tube(n, 0.0325, 0.0325, 0.05, Vector3(0, 0.045, -0.22), Color("#9aa0a4"), 14)                # tape
			_tube(n, 0.0575, 0.0575, 0.05, Vector3(0, 0.045, 0.06), Color("#9aa0a4"), 16)
			_box(n, Vector3(0.026, 0.026, 0.026), Vector3(0, 0.105, 0.17), Color("#c0392b"))               # igniter
			_mark(n, "Muzzle", Vector3(0, 0.045, -0.705))
			_mark(n, "Fore", Vector3(0, 0.045, -0.3))
			_mark(n, "Butt", Vector3(0, 0.045, 0.3))
			_mark(n, "Eject", Vector3(0, 0.1, 0.13))
			_mark(n, "Load", Vector3(0, 0.045, -0.7))
		"g_rocket":
			# Jolly Starburst Launcher: a red tube with candy-cane stripes, a gold star sight
			var red := Color("#b8322a")
			_box(n, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.04, 0.0), DARK, Vector3(0.25, 0, 0))
			_tube(n, 0.05, 0.05, 0.78, Vector3(0, 0.06, -0.12), red, 16)
			for k in 6:
				_tube(n, 0.0515, 0.0515, 0.035, Vector3(0, 0.06, -0.42 + k * 0.11), CREAM, 16)
			_tube(n, 0.058, 0.052, 0.05, Vector3(0, 0.06, -0.5), Color("#e0b341"), 16)                     # muzzle ring
			_tube(n, 0.054, 0.058, 0.05, Vector3(0, 0.06, 0.26), Color("#e0b341"), 16)
			_tube(n, 0.042, 0.042, 0.052, Vector3(0, 0.06, -0.502), DARK, 12)
			_box(n, Vector3(0.008, 0.04, 0.008), Vector3(0, 0.12, -0.3), Color("#e0b341"))
			var star := _ball(n, 0.016, Vector3(0, 0.14, -0.3), Color("#ffd46a"))
			star.material_override = _m(Color("#ffd46a"), 0.6)
			_box(n, Vector3(0.03, 0.03, 0.13), Vector3(0, -0.002, -0.3), DARK)                              # fore grip
			_mark(n, "Muzzle", Vector3(0, 0.06, -0.53))
			_mark(n, "Fore", Vector3(0, -0.002, -0.3))
			_mark(n, "Butt", Vector3(0, 0.06, 0.28))
			_mark(n, "Eject", Vector3(0, 0.06, 0.28))
			_mark(n, "Load", Vector3(0, 0.06, -0.53))
		_:
			n.free()
			return null
	return n


## The muzzle marker of a model (or the model itself).
static func muzzle(gun: Node3D) -> Node3D:
	if gun == null:
		return null
	var m := gun.find_child("Muzzle", true, false) as Node3D
	return m if m else gun


static func marker(gun: Node3D, n: String) -> Node3D:
	return gun.find_child(n, true, false) as Node3D if gun else null
