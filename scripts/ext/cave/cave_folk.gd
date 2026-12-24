class_name CaveFolk
extends Node3D
## The Hollow Note: one person in the jazz cave. Roles: "piano", "bass", "sax" (the Lantern Trio on the
## stage, playing in slow smooth loops), "bartender" (polishes a mug behind the bar) and "guest"
## (sits at a table, nods along to the music, sips now and then). Cosmetic and local: the same seed gives
## the same person on every PC. Node origin = seat surface (sitting) or the floor (standing); -Z looks ahead.

const BEAT := 1.45   # beats per second of the slow swing every musician and guest follows

var role := "guest"
var rig: CharacterRig
var npc_name := ""
var interact_radius := 1.6
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _sip := 5.0
var _inst: Node3D


static func add(parent: Node3D, pos: Vector3, yaw: float, p_role: String, seed_value: int) -> CaveFolk:
	var f := CaveFolk.new()
	f.position = pos
	f.rotation.y = yaw
	parent.add_child(f)
	f.setup(seed_value, p_role)
	return f


func setup(seed_value: int, p_role: String) -> void:
	_rng.seed = seed_value
	role = p_role
	npc_name = {"piano": "Ivory Pike", "bass": "Doug Lowe", "sax": "Mel Brassy", "bartender": "Coal"}.get(role, Townsfolk.NAMES[_rng.randi() % Townsfolk.NAMES.size()])
	name = "CaveFolk_%s_%d" % [role, seed_value]
	var people := ["casual", "farmer", "hoodie", "adventurer", "suit", "beach"]
	var ch: String = {"piano": "suit", "bass": "casual", "sax": "suit", "bartender": "worker"}.get(role, people[_rng.randi() % people.size()])
	var dark: Array[String] = ["#34495e", "#6d4c41", "#2c2c34", "#7f8c8d", "#8e44ad", "#c0392b", "#2e8b57"]
	var app := {
		"body": _rng.randi() % 2,
		"skin": Settings.SKIN_TONES[_rng.randi() % Settings.SKIN_TONES.size()],
		"hair": Settings.HAIR_STYLES[_rng.randi() % 6],
		"hair_color": Settings.HAIR_COLORS[_rng.randi() % Settings.HAIR_COLORS.size()],
		"eye_color": "#2b3a8c",
		"top": "sweater",
		"shirt": dark[_rng.randi() % dark.size()],
		"pants": dark[_rng.randi() % dark.size()],
		"shoes": "#2c2c34",
		"hat": "none" if role != "sax" else "cap",
		"hat_color": "#2c2c34",
		"facial": Settings.FACIAL[_rng.randi() % Settings.FACIAL.size()] if _rng.randf() < 0.35 else "none",
		"glasses": role == "piano" or _rng.randf() < 0.2,
		"scarf": false,
		"char": ch,
	}
	rig = CharacterRig.new()
	rig.rotation.y = PI
	add_child(rig)
	rig.build(app)
	_t = _rng.randf() * 8.0
	_sip = _rng.randf_range(3.0, 9.0)
	match role:
		"sax":
			_inst = _sax()
		"bass":
			_inst = _bass()
		"guest", "bartender":
			if rig.wrists.size() > 1 and rig.wrists[1] != null:
				var mug := Props.food_item("cocoa", 3)
				if mug:
					(rig.wrists[1] as Node3D).add_child(mug)
					mug.position = Vector3(0, -0.075, 0.015)
					mug.rotation = Vector3(0, PI, 0)
	add_to_group("interactable")


func get_prompt(p: Node) -> String:
	if p.get("state") != "walk" or role == "bartender":
		return ""
	return "E: Say hi to %s" % npc_name


func interact(_p: Node) -> void:
	var lines: Array = {
		"piano": ["This one is called 'Snow on the Keys'.", "Requests? We only know slow ones.", "Ivory Pike, at your service."],
		"bass": ["Low notes keep the cave warm.", "Doug Lowe. I hold the rhythm, the rhythm holds me.", "Grab a seat, the next set is a long one."],
		"sax": ["Mel Brassy. The cave does the reverb for free.", "Listen to that echo!", "Sit down, get a cocoa, stay a while."],
		"bartender": ["Cider, cocoa or root beer - all warm, all cheap.", "Welcome to The Hollow Note. Mind the stalactites.", "Order at the counter, then find a candle-lit table."],
	}.get(role, ["Best little band under the snow.", "I come here every night after the chores.", "Have you tried the warm cider?", "Shh... this is my favourite part."])
	rig.play_emote("wave")
	Events.toast.emit("%s: \"%s\"" % [npc_name, lines[_rng.randi() % lines.size()]])


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	var b := _t * BEAT * TAU          # one turn per beat
	var sitting := role == "piano" or role == "guest"
	rig.animate(delta, Vector3.ZERO, true, "sit" if sitting else "walk")
	var sh_x := [0.0, 0.0]
	var sh_z := [0.0, 0.0]
	var el_x := [0.0, 0.0]
	var arms := true
	match role:
		"guest":
			# nod on every beat, sway on every bar; a sip now and then
			_nod(sin(b) * 0.09 + 0.04, sin(b * 0.25) * 0.05)
			_sip -= delta
			if _sip <= 0.0:
				_sip = _rng.randf_range(7.0, 14.0)
				rig.play_emote("eat")
			arms = false
		"bartender":
			_nod(sin(b * 0.5) * 0.05, 0.0)
			# slow circles: polishing a mug
			sh_x = [-0.35, -0.75 + sin(_t * 2.2) * 0.12]
			el_x = [-0.5, -1.5 + cos(_t * 2.2) * 0.15]
			sh_z = [0.08, -0.12]
		"piano":
			_nod(sin(b) * 0.06 + 0.08, sin(b * 0.5) * 0.06)
			# both hands on the keys, rising and falling out of step
			sh_x = [-0.95 + sin(b) * 0.06, -0.95 + sin(b + 1.9) * 0.06]
			el_x = [-1.05 + sin(b * 2.0) * 0.08, -1.05 + sin(b * 2.0 + 2.3) * 0.08]
			sh_z = [0.12 + sin(b * 0.5) * 0.05, -0.12 + sin(b * 0.5) * 0.05]
		"bass":
			_nod(sin(b) * 0.05, sin(b * 0.5) * 0.08)
			# left hand high on the neck, right hand plucking on every beat
			sh_x = [-1.5 + sin(b * 0.25) * 0.05, -0.55 + maxf(0.0, sin(b)) * 0.12]
			el_x = [-1.1, -0.9 - maxf(0.0, sin(b)) * 0.15]
			sh_z = [0.35, -0.2]
			rig.rotation.z = sin(b * 0.5) * 0.03
		"sax":
			# lean back on the long notes, forward on the short ones
			_nod(-0.05 + sin(b * 0.5) * 0.06, sin(b * 0.25) * 0.05)
			sh_x = [-0.85, -0.6]
			el_x = [-1.55, -1.35]
			sh_z = [0.2, -0.25]
			rig.rotation.x = sin(b * 0.5) * 0.06 - 0.02
			rig.rotation.z = sin(b * 0.25) * 0.04
	if arms and rig.shoulders.size() == 2 and rig.elbows.size() == 2:
		for i in 2:
			rig.shoulders[i].rotation.x = sh_x[i]
			rig.shoulders[i].rotation.z = sh_z[i]
			rig.elbows[i].rotation.x = el_x[i]


func _nod(pitch: float, roll: float) -> void:
	if rig.neck:
		rig.neck.rotation.x = pitch
		rig.neck.rotation.z = roll


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, col: Color, glow: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Toon.mat(col, 0.0, glow)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(r0: float, r1: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	return c


## Brass tenor sax built from tubes: body, curved bow, bell, neck and mouthpiece. Hangs in front of the chest.
func _sax() -> Node3D:
	var n := Node3D.new()
	n.name = "Sax"
	add_child(n)
	n.position = Vector3(0.05, 0.78, -0.26)
	n.rotation = Vector3(0.25, 0.0, 0.18)
	var brass := Color("#d9a63a")
	_part(n, _cyl(0.05, 0.035, 0.5), Vector3(0, 0.12, 0), Vector3.ZERO, brass, 0.25)
	_part(n, _cyl(0.05, 0.05, 0.14), Vector3(0.04, -0.15, 0), Vector3(0, 0, 0.9), brass, 0.25)
	_part(n, _cyl(0.11, 0.05, 0.2), Vector3(0.11, -0.04, 0), Vector3(0, 0, -0.35), brass, 0.25)
	_part(n, _cyl(0.025, 0.035, 0.22), Vector3(-0.04, 0.42, 0.02), Vector3(0.5, 0, 0.5), brass, 0.25)
	_part(n, _cyl(0.012, 0.02, 0.07), Vector3(-0.1, 0.51, 0.08), Vector3(0.9, 0, 0.3), Color("#1e1e22"))
	for k in 5:
		_part(n, _cyl(0.018, 0.018, 0.02), Vector3(0.0, 0.0 + float(k) * 0.08, -0.05), Vector3(PI * 0.5, 0, 0), Color("#f3ecd8"))
	return n


## Upright double bass: two bouts, a long neck with a scroll, an end pin on the stage floor.
func _bass() -> Node3D:
	var n := Node3D.new()
	n.name = "Bass"
	add_child(n)
	n.position = Vector3(0.12, 0.0, -0.42)
	n.rotation = Vector3(-0.12, 0.0, -0.18)
	var wood := Color("#9a5426")
	var low := SphereMesh.new()
	low.radius = 0.5
	low.height = 1.0
	_part(n, low, Vector3(0, 0.6, 0), Vector3.ZERO, wood).scale = Vector3(0.82, 0.92, 0.36)
	var up := SphereMesh.new()
	up.radius = 0.5
	up.height = 1.0
	_part(n, up, Vector3(0, 1.02, 0), Vector3.ZERO, wood).scale = Vector3(0.62, 0.62, 0.32)
	var neck := BoxMesh.new()
	neck.size = Vector3(0.07, 0.72, 0.05)
	_part(n, neck, Vector3(0, 1.62, -0.06), Vector3.ZERO, Color("#1e1e22"))
	var scroll := SphereMesh.new()
	scroll.radius = 0.06
	scroll.height = 0.12
	_part(n, scroll, Vector3(0, 2.0, -0.06), Vector3.ZERO, Color("#6b3a1c"))
	var pin := _cyl(0.012, 0.012, 0.2)
	_part(n, pin, Vector3(0, 0.08, 0), Vector3.ZERO, Color("#c9c9c9"))
	var bridge := BoxMesh.new()
	bridge.size = Vector3(0.16, 0.1, 0.03)
	_part(n, bridge, Vector3(0, 0.74, -0.19), Vector3.ZERO, Color("#e8dcc4"))
	for k in 4:
		var s := BoxMesh.new()
		s.size = Vector3(0.006, 1.3, 0.006)
		_part(n, s, Vector3(-0.024 + float(k) * 0.016, 1.3, -0.1), Vector3.ZERO, Color("#d8d8d8"))
	return n
