class_name CombatShop
extends Node3D
## Bonk & Bramble Outfitters: a small timber shop at the south-east edge of Bear Woods (combat seat).
## Built from boxes in code (Toon look). A counter with Bramble the keeper, and a wall of gear:
## walk up to a piece and press E to buy it for the ranch, to take it in your hand, or to put it back.
## Buying and holding are asked from the host (Game.request "combat_buy" / "combat_hold").

const W := 10.0     # width (along local X)
const D := 8.0      # depth (along local Z); the open front with the door faces local +Z = east
const H := 3.3

var _plank := Color("#9b6a43")
var _plank_dark := Color("#7a5234")
var _roof := Color("#5d4037")
var _trim := Color("#e9dcc0")
var _stone := Color("#5b5550")
var _sign_wood := Color("#4a3121")
var _accent := Color("#3f6b4a")     # deep pine green: awning, door, trim
var _snow := Color("#f4f7fa")
var _log_end := Color("#c79a66")
var _ceiling := Color("#d2b48c")
var _inside_cam := false
var _keeper: CharacterRig = null
var _tags: Array[Label3D] = []


func _ready() -> void:
	var c: Vector3 = CombatExt.SHOP_POS
	if MapPlan.rehoused("outfitters"):   # --- rh2 seat --- the new map: on its Main Street pad, today's numbers inside
		transform = MapPlan.rehouse_xf("outfitters") * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x, 0.0, c.z))
	else:
		position = Vector3(c.x, MapBuilder.height(c.x, c.z), c.z)
		rotation.y = PI * 0.5   # local +Z (the front) looks east, towards the ranch
	_build()
	Game.ext_changed.connect(_on_ext)
	Events.inventory_changed.connect(_refresh_tags)
	_refresh_tags()


## No snowfall inside the shop (the world only knows the town shops).
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var lp := to_local(cam.global_position)
	var inside := absf(lp.x) < W * 0.5 and absf(lp.z) < D * 0.5 and lp.y < H + 0.5 and lp.y > -0.5
	if inside != _inside_cam:
		_inside_cam = inside
		var w := get_parent()
		if w and "_snowfall" in w and is_instance_valid(w._snowfall):
			(w._snowfall as Node3D).visible = not inside


func _on_ext(seat: String) -> void:
	if seat == "combat":
		_refresh_tags()


func _bx(size: Vector3, pos: Vector3, col: Color, solid: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = Toon.mat(col, 0.0)
	m.position = pos
	add_child(m)
	if solid:
		Props.collider_box(size, Transform3D(Basis(), pos), self)
	return m


func _txt(text: String, pos: Vector3, px: float, col: Color, size: int = 64) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.position = pos
	add_child(l)
	return l


func _build() -> void:
	var t := 0.2
	# floor boards
	_bx(Vector3(W, 0.12, D), Vector3(0, 0.06, 0), _plank_dark, false)
	# back wall, side walls, front wall with a wide doorway (3 m)
	_bx(Vector3(W, H, t), Vector3(0, H * 0.5, -D * 0.5), _plank)
	for s: float in [-1.0, 1.0]:
		_bx(Vector3(t, H, D), Vector3(s * W * 0.5, H * 0.5, 0), _plank)
		_bx(Vector3((W - 3.0) * 0.5, H, t), Vector3(s * (W + 3.0) * 0.25, H * 0.5, D * 0.5), _plank)
		# corners: crossed log ends sticking out, alternating directions like a real log cabin
		for zc: float in [D * 0.5, -D * 0.5]:
			var k := 0
			var y := 0.78
			while y < H - 0.1:
				var lg := MeshInstance3D.new()
				var lc := CylinderMesh.new()
				lc.top_radius = 0.17
				lc.bottom_radius = 0.17
				lc.height = 0.75
				lc.radial_segments = 10
				lg.mesh = lc
				lg.material_override = Toon.mat(_log_end if k % 2 == 0 else _plank_dark, 0.0)
				lg.position = Vector3(s * W * 0.5, y, zc)
				lg.rotation = Vector3(0, 0, PI * 0.5) if k % 2 == 0 else Vector3(PI * 0.5, 0, 0)
				add_child(lg)
				y += 0.34
				k += 1
	_bx(Vector3(3.0, 0.7, t), Vector3(0, H - 0.35, D * 0.5), _plank)   # over the door
	# a simple gable roof: two sloped slabs and a ridge
	var slope := 0.42
	for s: float in [-1.0, 1.0]:
		var r := _bx(Vector3(W * 0.5 / cos(slope) + 0.5, 0.18, D + 0.9), Vector3(s * W * 0.25, H + W * 0.25 * tan(slope), 0), _roof, false)
		r.rotation.z = -s * slope
	_bx(Vector3(0.3, 0.3, D + 1.0), Vector3(0, H + W * 0.5 * tan(slope) - 0.02, 0), _plank_dark, false)
	# gable ends (front and back), stepped boards
	for z: float in [-D * 0.5, D * 0.5]:
		for i in 4:
			var w := W * (1.0 - (i + 0.5) / 4.0)
			_bx(Vector3(w, W * 0.5 * tan(slope) / 4.0 + 0.02, t), Vector3(0, H + (i + 0.5) * W * 0.5 * tan(slope) / 4.0, z), _plank_dark, false)
	# shop sign over the door, both faces readable from the front
	_bx(Vector3(7.2, 1.35, 0.14), Vector3(0, H + 0.78, D * 0.5 + 0.2), _sign_wood, false)
	_bx(Vector3(7.5, 0.1, 0.22), Vector3(0, H + 1.5, D * 0.5 + 0.2), _accent, false)
	_bx(Vector3(7.5, 0.1, 0.22), Vector3(0, H + 0.06, D * 0.5 + 0.2), _accent, false)
	var sg := _txt("BONK & BRAMBLE\nOUTFITTERS", Vector3(0, H + 0.78, D * 0.5 + 0.29), 0.0072, Color("#f3e3bf"), 72)
	sg.line_spacing = -8.0
	# counter at the back with the keeper behind it
	_bx(Vector3(4.6, 1.05, 0.8), Vector3(0.8, 0.52, -D * 0.5 + 1.9), _plank_dark)
	_bx(Vector3(4.8, 0.08, 0.95), Vector3(0.8, 1.08, -D * 0.5 + 1.9), _trim, false)
	_keeper = CharacterRig.new()
	add_child(_keeper)
	_keeper.build({"body": 2, "frame": "m", "skin": "#c98e62", "hair": "short", "hair_color": "#6d4c41", "eye_color": "#3b2a1a",
		"top": "tee_overalls", "shirt": "#4f6b4a", "pants": "#5d4037", "shoes": "#3e2723",
		"facial": "beard_full", "glasses": false, "scarf": true})
	_keeper.position = Vector3(0.8, 0.12, -D * 0.5 + 0.95)
	_keeper.rotation.y = 0.0   # rigs face +Z: towards the door
	var kl: Label3D = preload("res://scripts/ui/ui_kit.gd").label3d("Bramble", 0.17, 18.0)   # --- art seat --- the kit's world label
	kl.position = Vector3(0.8, 2.25, -D * 0.5 + 0.95)
	add_child(kl)
	var kpos := to_global(Vector3(0.8, 0.9, -D * 0.5 + 2.6)) if is_inside_tree() else _world(Vector3(0.8, 0.9, -D * 0.5 + 2.6))
	Interactable.make(get_parent(), kpos, 2.4, _keeper_prompt, _keeper_talk, "Talk_Bramble")
	# barrels and a crate by the south wall (decoration; with guns the gun rack has this wall)
	for i in (0 if CombatExt.GUNS else 2):
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.36
		cm.bottom_radius = 0.36
		cm.height = 0.95
		b.mesh = cm
		b.material_override = Toon.mat(_plank_dark, 0.0)
		b.position = Vector3(W * 0.5 - 0.6, 0.48, -1.0 + i * 0.85)
		add_child(b)
	if not CombatExt.GUNS:
		Props.collider_box(Vector3(0.8, 0.95, 1.6), Transform3D(Basis(), Vector3(W * 0.5 - 0.6, 0.48, -0.6)), self)
	# the wall of gear: a pegboard on the north (left, local -X) inner wall, one hook per piece
	var wall_x := -W * 0.5 + 0.16
	_bx(Vector3(0.06, 1.7, D - 1.4), Vector3(wall_x + 0.02, 1.55, 0.1), Color("#d9c39a"), false)
	_txt("THE WALL OF GEAR", Vector3(wall_x + 0.08, 2.6, 0.1), 0.0034, Color("#f3e3bf"), 64).rotation.y = PI * 0.5
	var n := CombatGear.LIST.size()
	for i in n:
		var id: String = CombatGear.LIST[i]
		var z := -D * 0.5 + 1.0 + (D - 2.0) * (float(i) + 0.5) / float(n)
		var m := CombatGear.model(id)
		add_child(m)
		m.scale = Vector3.ONE * 1.5
		m.position = Vector3(wall_x + 0.2, 1.3, z)
		m.rotation = Vector3(0, PI * 0.5, 0)
		if id in ["w_gloves", "w_lid"]:
			m.position.y = 1.75
		elif id == "w_noodle":
			m.position.y = 0.95
			m.scale = Vector3.ONE * 1.15
		# the hook it hangs on
		var hook := _bx(Vector3(0.18, 0.04, 0.04), Vector3(wall_x + 0.14, 2.0 if not id in ["w_gloves", "w_lid"] else 1.98, z), Color("#2a2420"), false)
		hook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# kraft paper tag on a string
		_bx(Vector3(0.03, 0.4, 0.7), Vector3(wall_x + 0.1, 0.86, z), Color("#cfae7f"), false)
		var tag := _txt("", Vector3(wall_x + 0.125, 0.86, z), 0.0015, Color("#3a2414"), 48)
		tag.rotation.y = PI * 0.5
		tag.set_meta("gear", id)
		_tags.append(tag)
		var at := to_global(Vector3(wall_x + 0.9, 0.9, z)) if is_inside_tree() else _world(Vector3(wall_x + 0.9, 0.9, z))
		Interactable.make(get_parent(), at, 0.9, _gear_prompt.bind(id), _gear_act.bind(id), "Gear_" + id)
	_dress()
	if CombatExt.GUNS:
		_gun_rack()
	# a warm lamp inside
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, H - 0.4, 0)
	lamp.light_color = Color("#ffd9a0")
	lamp.light_energy = 0.35
	lamp.omni_range = 9.0
	add_child(lamp)


## Depth and life: stone plinth, framed windows and door, a porch with steps and an awning, snow on the
## roof, lanterns, a wreath and string lights, a path, a bench and barrels outside, a rug inside.
func _dress() -> void:
	var f := D * 0.5
	# stone base course all round, a little proud of the walls
	_bx(Vector3(W + 0.3, 0.6, 0.18), Vector3(0, 0.3, -f - 0.1), _stone, false)
	for sx: float in [-1.0, 1.0]:
		_bx(Vector3(0.18, 0.6, D + 0.3), Vector3(sx * (W * 0.5 + 0.1), 0.3, 0), _stone, false)
		_bx(Vector3((W - 3.0) * 0.5 + 0.1, 0.6, 0.18), Vector3(sx * (W + 3.0) * 0.25, 0.3, f + 0.1), _stone, false)
	# log courses: a darker groove line every 0.34 m on every outside wall
	var gy := 0.95
	while gy < H - 0.1:
		_bx(Vector3(W, 0.05, 0.05), Vector3(0, gy, -f - 0.11), _plank_dark, false)
		for sx: float in [-1.0, 1.0]:
			_bx(Vector3(0.05, 0.05, D), Vector3(sx * (W * 0.5 + 0.11), gy, 0), _plank_dark, false)
			if gy < 2.5:
				_bx(Vector3((W - 3.0) * 0.5 - 0.2, 0.05, 0.05), Vector3(sx * ((W + 3.0) * 0.25 + 0.1), gy, f + 0.11), _plank_dark, false)
		gy += 0.34
	# porch deck + two steps, on which the shop stands; a gravel path out to the open ground
	_bx(Vector3(W + 0.6, 0.3, 2.6), Vector3(0, 0.15, f + 1.3), _plank_dark)
	_bx(Vector3(3.4, 0.15, 0.5), Vector3(0, 0.075, f + 2.85), _plank_dark, false)
	var path := _bx(Vector3(2.6, 0.04, 9.0), Vector3(0, 0.02, f + 7.6), Color("#8f7f6c"), false)
	path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# door frame set into the wall (green door leaves folded open), windows with frames and sills
	for sx: float in [-1.0, 1.0]:
		_bx(Vector3(0.22, 2.5, 0.34), Vector3(sx * 1.6, 1.25, f + 0.05), _accent, false)
		var leaf := _bx(Vector3(1.0, 2.2, 0.08), Vector3(sx * 2.1, 1.15, f + 0.55), _accent, false)
		leaf.rotation.y = sx * 1.3
		for wx: float in [3.1]:
			var cx := sx * wx
			var glass := _bx(Vector3(1.6, 1.2, 0.06), Vector3(cx, 1.75, f + 0.11), Color("#5a4a34"), false)   # warm-lit glass
			glass.material_override = Toon.mat(Color("#7a5e3a"), 0.0, 0.9)
			_bx(Vector3(1.6, 0.06, 0.08), Vector3(cx, 1.75, f + 0.14), _trim, false)                     # muntin
			_bx(Vector3(0.06, 1.2, 0.08), Vector3(cx, 1.75, f + 0.14), _trim, false)
			for fy: float in [1.15, 2.35]:
				_bx(Vector3(1.8, 0.12, 0.2), Vector3(cx, fy, f + 0.16), _trim, false)                     # frame top / sill
			for fx: float in [-0.86, 0.86]:
				_bx(Vector3(0.12, 1.32, 0.2), Vector3(cx + fx, 1.75, f + 0.16), _trim, false)
			var glow := OmniLight3D.new()
			glow.position = Vector3(cx, 1.7, f - 0.6)
			glow.light_color = Color("#ffcf8a")
			glow.light_energy = 0.6
			glow.omni_range = 3.5
			add_child(glow)
	# awning over the porch on four posts
	for px: float in [-W * 0.5 + 0.2, -1.7, 1.7, W * 0.5 - 0.2]:
		_bx(Vector3(0.18, 2.75, 0.18), Vector3(px, 1.58, f + 2.4), _plank, true)
	var aw := _bx(Vector3(W + 0.8, 0.1, 2.9), Vector3(0, 3.05, f + 1.35), _accent, false)
	aw.rotation.x = 0.16
	for i in 9:
		var st := _bx(Vector3(0.5, 0.11, 2.92), Vector3(-W * 0.5 + 0.6 + i * 1.2, 3.055, f + 1.35), _trim, false)
		st.rotation.x = 0.16
	var aws := _bx(Vector3(W + 0.8, 0.08, 2.6), Vector3(0, 3.13, f + 1.25), _snow, false)
	aws.rotation.x = 0.16
	# snow on both roof slopes
	var slope := 0.42
	for sx: float in [-1.0, 1.0]:
		var r := _bx(Vector3(W * 0.5 / cos(slope) + 0.3, 0.1, D + 0.7), Vector3(sx * W * 0.25, H + W * 0.25 * tan(slope) + 0.13, 0), _snow, false)
		r.rotation.z = -sx * slope
	# lanterns by the door + a pool of warm light on the porch
	for sx: float in [-1.0, 1.0]:
		_bx(Vector3(0.3, 0.42, 0.3), Vector3(sx * 1.6, 2.65, f + 0.35), Color("#2a2420"), false)
		var gl := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.22, 0.3, 0.22)
		gl.mesh = gm
		gl.material_override = Toon.mat(Color("#ffd27a"), 0.0, 1.6)
		gl.position = Vector3(sx * 1.6, 2.65, f + 0.36)
		add_child(gl)
	var porch := OmniLight3D.new()
	porch.position = Vector3(0, 2.6, f + 1.4)
	porch.light_color = Color("#ffc97a")
	porch.light_energy = 1.4
	porch.omni_range = 6.5
	add_child(porch)
	# Christmas: a wreath over the door and a line of warm bulbs under the eaves
	var wr := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.28
	tm.outer_radius = 0.46
	tm.rings = 20
	tm.ring_segments = 8
	wr.mesh = tm
	wr.material_override = Toon.mat(Color("#2f5a3a"), 0.0)
	wr.position = Vector3(0, 2.75, f + 0.25)
	wr.rotation.x = PI * 0.5
	add_child(wr)
	_bx(Vector3(0.22, 0.16, 0.08), Vector3(0, 2.38, f + 0.3), Color("#a8322a"), false)
	# (one drawing per bulb colour: 21 glowing bulbs were 21 draws, seen from across the ranch too)
	var bm := SphereMesh.new()
	bm.radius = 0.07
	bm.height = 0.14
	bm.radial_segments = 8
	bm.rings = 4
	for ci in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bm
		mm.instance_count = 7
		for j in 7:
			var i := j * 3 + ci
			var x := -W * 0.5 - 0.3 + (W + 0.6) * float(i) / 20.0
			mm.set_instance_transform(j, Transform3D(Basis(), Vector3(x, 2.88 - 0.1 * absf(sin(float(i) * PI / 2.5)), f + 2.75)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Toon.mat([Color("#ffd27a"), Color("#f3e3bf"), Color("#e8a85a")][ci], 0.0, 1.4)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	# the sign emblem: a crossed bat and frying pan on both ends of the board
	for sx: float in [-1.0, 1.0]:
		var bat := _bx(Vector3(0.12, 1.1, 0.06), Vector3(sx * 3.05, H + 0.78, f + 0.31), Color("#c79a66"), false)
		bat.rotation.z = 0.7
		var pan := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.24
		pc.bottom_radius = 0.24
		pc.height = 0.05
		pan.mesh = pc
		pan.material_override = Toon.mat(Color("#2f2b2a"), 0.0)
		pan.position = Vector3(sx * 3.05 + 0.18, H + 0.95, f + 0.36)
		pan.rotation.x = PI * 0.5
		add_child(pan)
		var hd := _bx(Vector3(0.07, 0.55, 0.05), Vector3(sx * 3.05 - 0.08, H + 0.62, f + 0.35), Color("#2f2b2a"), false)
		hd.rotation.z = -0.7
	# porch: a crate of snowballs
	_bx(Vector3(0.9, 0.5, 0.6), Vector3(-1.9 - 0.0, 0.55, f + 2.0), _plank, false)
	for i in 6:
		var sb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13
		sm.height = 0.26
		sm.radial_segments = 10
		sm.rings = 6
		sb.mesh = sm
		sb.material_override = Toon.mat(_snow, 0.0)
		sb.position = Vector3(-2.2 + (i % 3) * 0.3, 0.86 + (i / 3) * 0.08, f + 1.88 + (i / 3) * 0.22)
		add_child(sb)
	# a straw practice dummy on the snow beside the porch
	var dm := Node3D.new()
	dm.position = Vector3(W * 0.5 + 1.6, 0.0, f + 2.2)
	add_child(dm)
	var straw := Toon.mat(Color("#d6b25a"), 0.0)
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.06
	pm.bottom_radius = 0.07
	pm.height = 1.9
	post.mesh = pm
	post.material_override = Toon.mat(_plank_dark, 0.0)
	post.position = Vector3(0, 0.95, 0)
	dm.add_child(post)
	var bod := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.26
	bc.bottom_radius = 0.3
	bc.height = 0.8
	bod.mesh = bc
	bod.material_override = straw
	bod.position = Vector3(0, 1.25, 0)
	dm.add_child(bod)
	var hb := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.22
	hs.height = 0.44
	hb.mesh = hs
	hb.material_override = straw
	hb.position = Vector3(0, 1.85, 0)
	dm.add_child(hb)
	var arm := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.05
	am.bottom_radius = 0.05
	am.height = 1.2
	arm.mesh = am
	arm.material_override = straw
	arm.position = Vector3(0, 1.45, 0)
	arm.rotation.z = PI * 0.5
	dm.add_child(arm)
	for ry: float in [1.0, 1.5]:
		var band := MeshInstance3D.new()
		var bm2 := CylinderMesh.new()
		bm2.top_radius = 0.285
		bm2.bottom_radius = 0.29
		bm2.height = 0.06
		band.mesh = bm2
		band.material_override = Toon.mat(Color("#8c3b2a"), 0.0)
		band.position = Vector3(0, ry, 0)
		dm.add_child(band)
	Props.collider_box(Vector3(0.6, 1.9, 0.6), Transform3D(Basis(), dm.position + Vector3(0, 0.95, 0)), self)
	# inside: a light ceiling with dark beams, a wood stove with a warm glow, a till and a bell
	_bx(Vector3(W - 0.3, 0.08, D - 0.3), Vector3(0, H - 0.04, 0), _ceiling, false)
	for i in 4:
		_bx(Vector3(W - 0.3, 0.22, 0.2), Vector3(0, H - 0.18, -f + 1.0 + i * 2.0), Color("#5d4037"), false)
	_bx(Vector3(0.8, 0.85, 0.7), Vector3(W * 0.5 - 0.8, 0.55, -f + 0.9), Color("#2a2420"))
	var fire := _bx(Vector3(0.42, 0.3, 0.04), Vector3(W * 0.5 - 0.8, 0.55, -f + 1.26), Color("#ff9a3c"), false)
	fire.material_override = Toon.mat(Color("#ff9a3c"), 0.0, 2.0)
	var pipe := MeshInstance3D.new()
	var pp := CylinderMesh.new()
	pp.top_radius = 0.09
	pp.bottom_radius = 0.09
	pp.height = H - 1.0
	pipe.mesh = pp
	pipe.material_override = Toon.mat(Color("#2a2420"), 0.0)
	pipe.position = Vector3(W * 0.5 - 0.8, 1.0 + (H - 1.0) * 0.5, -f + 0.8)
	add_child(pipe)
	var stove := OmniLight3D.new()
	stove.position = Vector3(W * 0.5 - 0.8, 0.8, -f + 1.6)
	stove.light_color = Color("#ff9a4a")
	stove.light_energy = 1.3
	stove.omni_range = 4.0
	add_child(stove)
	_bx(Vector3(0.5, 0.32, 0.4), Vector3(1.9, 1.28, -f + 1.9), Color("#3f6b4a"), false)     # till
	_bx(Vector3(0.36, 0.12, 0.05), Vector3(1.9, 1.5, -f + 1.72), Color("#e9dcc0"), false)
	var bell := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.08
	bs.height = 0.08
	bs.is_hemisphere = true
	bell.mesh = bs
	bell.material_override = Toon.mat(Color("#e0b341"), 0.0)
	bell.position = Vector3(-0.6, 1.12, -f + 2.1)
	add_child(bell)
	# two hanging lamps with shades: over the counter and over the wall of gear
	for lp: Vector3 in [Vector3(0.8, H - 0.9, -f + 2.2), Vector3(-W * 0.5 + 1.3, H - 0.7, 0.1)]:
		var cord := _bx(Vector3(0.02, 0.6, 0.02), lp + Vector3(0, 0.45, 0), Color("#2a2420"), false)
		cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.12
		sc.bottom_radius = 0.32
		sc.height = 0.26
		shade.mesh = sc
		shade.material_override = Toon.mat(Color("#3f6b4a"), 0.0)
		shade.position = lp
		add_child(shade)
		var bulb := _bx(Vector3(0.14, 0.1, 0.14), lp + Vector3(0, -0.14, 0), Color("#ffd27a"), false)
		bulb.material_override = Toon.mat(Color("#ffd27a"), 0.0, 1.8)
		var ll: Light3D = SpotLight3D.new() if lp.x < 0.0 else OmniLight3D.new()
		ll.position = lp + Vector3(0, -0.2, 0)
		ll.light_color = Color("#ffcf8a")
		ll.light_energy = 1.5
		if ll is SpotLight3D:
			(ll as SpotLight3D).spot_range = 4.0
			(ll as SpotLight3D).spot_angle = 55.0
			ll.rotation.x = -PI * 0.5
		else:
			(ll as OmniLight3D).omni_range = 5.5
		add_child(ll)
	# outside: a bench, two barrels and a little dressed tree by the steps
	_bx(Vector3(1.8, 0.1, 0.5), Vector3(-3.4, 0.75, f + 1.0), _plank, false)
	for bx2: float in [-4.1, -2.7]:
		_bx(Vector3(0.12, 0.45, 0.42), Vector3(bx2, 0.52, f + 1.0), _plank_dark, false)
	for i in 2:
		var bar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34
		cm.bottom_radius = 0.38
		cm.height = 0.9
		bar.mesh = cm
		bar.material_override = Toon.mat(_plank, 0.0)
		bar.position = Vector3(3.6 + i * 0.75, 0.75, f + 1.1)
		add_child(bar)
	var tree := MeshInstance3D.new()
	var tc := CylinderMesh.new()
	tc.top_radius = 0.0
	tc.bottom_radius = 0.55
	tc.height = 1.5
	tree.mesh = tc
	tree.material_override = Toon.mat(Color("#2f5a3a"), 0.4)
	tree.position = Vector3(2.4, 1.05, f + 3.4)
	add_child(tree)
	var star := _bx(Vector3(0.14, 0.14, 0.14), Vector3(2.4, 1.86, f + 3.4), Color("#e0b341"), false)
	star.material_override = Toon.mat(Color("#e0b341"), 0.0, 1.2)
	# inside walls in dark timber (outside stays the warm log colour), with darker log grooves
	var lin := Color("#5a3b26")
	_bx(Vector3(W - 0.4, H - 0.1, 0.03), Vector3(0, H * 0.5, -f + 0.12), lin, false)
	for sx: float in [-1.0, 1.0]:
		_bx(Vector3(0.03, H - 0.1, D - 0.4), Vector3(sx * (W * 0.5 - 0.12), H * 0.5, 0), lin, false)
		_bx(Vector3((W - 3.0) * 0.5 - 0.2, H - 0.1, 0.03), Vector3(sx * ((W + 3.0) * 0.25 - 0.05), H * 0.5, f - 0.12), lin, false)
	var iy := 0.5
	while iy < H - 0.2:
		_bx(Vector3(W - 0.42, 0.035, 0.035), Vector3(0, iy, -f + 0.14), Color("#3f2a1a"), false)
		_bx(Vector3(0.035, 0.035, D - 0.42), Vector3(W * 0.5 - 0.14, iy, 0), Color("#3f2a1a"), false)
		iy += 0.34
	# a crate stack and two more barrels in the front corner
	for i in 3:
		var cr := _bx(Vector3(0.7, 0.55, 0.6), Vector3(W * 0.5 - 0.65, 0.4 + i * 0.56, 2.1 - (0.1 if i == 1 else 0.0)), [_plank, Color("#b9925f"), _plank_dark][i], false)
		cr.rotation.y = 0.12 * float(i - 1)
	Props.collider_box(Vector3(0.8, 1.7, 0.7), Transform3D(Basis(), Vector3(W * 0.5 - 0.65, 0.95, 2.1)), self)
	for i in 2:
		var br := MeshInstance3D.new()
		var bc2 := CylinderMesh.new()
		bc2.top_radius = 0.3
		bc2.bottom_radius = 0.34
		bc2.height = 0.85
		br.mesh = bc2
		br.material_override = Toon.mat(Color("#8a5a33"), 0.0)
		br.position = Vector3(-W * 0.5 + 0.7 + i * 0.75, 0.55, f - 0.7)
		add_child(br)
	Props.collider_box(Vector3(1.5, 0.85, 0.7), Transform3D(Basis(), Vector3(-W * 0.5 + 1.05, 0.55, f - 0.7)), self)
	# trophy board: a carved wooden bear paw print on a plaque (no real animal)
	var px0 := -2.9
	_bx(Vector3(1.1, 0.9, 0.06), Vector3(px0, 2.2, -f + 0.17), Color("#3f2a1a"), false)
	_bx(Vector3(0.96, 0.76, 0.05), Vector3(px0, 2.2, -f + 0.2), Color("#b07a45"), false)
	var paw := Color("#4a321f")
	for pd: Vector3 in [Vector3(0, -0.08, 0.2), Vector3(-0.21, 0.13, 0.08), Vector3(-0.07, 0.22, 0.075), Vector3(0.07, 0.22, 0.075), Vector3(0.21, 0.13, 0.08)]:
		var pm2 := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = pd.z
		cy.bottom_radius = pd.z
		cy.height = 0.03
		cy.radial_segments = 16
		pm2.mesh = cy
		pm2.material_override = Toon.mat(paw, 0.0)
		pm2.position = Vector3(px0 + pd.x, 2.2 + pd.y, -f + 0.235)
		pm2.rotation.x = PI * 0.5
		pm2.scale = Vector3(1.0, 1.0, 0.85 if pd.z > 0.1 else 1.2)
		add_child(pm2)
	# inside: a woven rug and a shelf of boxes by the counter
	var rug := _bx(Vector3(4.2, 0.03, 2.8), Vector3(0.6, 0.135, 0.6), Color("#7d3b2c"), false)
	rug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bx(Vector3(3.6, 0.035, 2.2), Vector3(0.6, 0.15, 0.6), Color("#a8673f"), false)
	for k in 3:
		_bx(Vector3(2.4, 0.06, 0.45), Vector3(0.8, 1.4 + k * 0.5, -f + 0.35), _plank_dark, false)
		for j in 3:
			_bx(Vector3(0.4, 0.3, 0.32), Vector3(-0.1 + j * 0.85, 1.58 + k * 0.5, -f + 0.35), [Color("#b9925f"), Color("#7b8a6a"), Color("#9c5b3c")][(j + k) % 3], false)


## The gun rack, the hero of the shop: the whole south inner wall (right of the door, local +X) is a dark
## walnut board under a warm lamp. The long guns hang in two rows at eye height, the pistols and the fun
## ones below, every gun on two brass pegs with a kraft tag (name and price, or OWNED) under it, and the
## ammo boxes stacked on a shelf at the bottom. E in front opens the shop on the gun rack tab.
func _gun_rack() -> void:
	var wx := W * 0.5 - 0.17          # the board, against the inside of the wall
	var zc := -0.45                   # middle of the free wall between the stove and the crates
	var zw := 4.15
	var walnut := Color("#3f2a1a")
	var board := Color("#5e3f27")
	var brass := Color("#c9a24a")
	var kraft := Color("#d8b98a")
	_bx(Vector3(0.05, 2.45, zw + 0.12), Vector3(wx, 1.42, zc), walnut, false)
	_bx(Vector3(0.03, 2.3, zw - 0.05), Vector3(wx - 0.03, 1.42, zc), board, false)
	for y: float in [0.27, 2.6]:
		_bx(Vector3(0.1, 0.08, zw + 0.2), Vector3(wx - 0.04, y, zc), _accent, false)
	var sign := _bx(Vector3(0.05, 0.3, 1.7), Vector3(wx - 0.06, 2.85, zc), _accent, false)
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var st := _txt("THE GUN RACK", Vector3(wx - 0.09, 2.85, zc), 0.0034, Color("#f3e3bf"), 64)
	st.rotation.y = -PI * 0.5
	# [gun, y of its middle, z of its middle]
	var slots := [
		["g_lever", 2.22, -1.38], ["g_scoped", 2.22, 0.62],
		["g_double", 1.72, -1.38], ["g_pump", 1.72, 0.62],
		["g_revolver", 1.24, -2.08], ["g_pistol", 1.24, -1.42], ["g_flare", 1.24, -0.76], ["g_spud", 1.22, 0.74],
		["g_rocket", 0.74, -1.38],
	]
	for sl: Array in slots:
		var id: String = sl[0]
		var y: float = sl[1]
		var z: float = sl[2]
		var m := GunModels.model(id)
		if m == null:
			continue
		add_child(m)
		var long := GunDefs.long_gun(id)
		var k := 1.3 if long else 1.75
		# lying against the board, its right side to the room, muzzle to the customer's right
		var b := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 0.03)
		m.basis = b.scaled(Vector3.ONE * k)
		var box := Props.bounds(m)
		var mid := m.basis * box.get_center()
		m.position = Vector3(wx - 0.07 - (box.size.x * 0.5 * k), y, z) - Vector3(0.0, mid.y, mid.z)
		var half := box.size.z * k * 0.5
		for pz: float in ([-half * 0.55, half * 0.45] if long else [-0.05, 0.06]):
			var peg := _bx(Vector3(0.12, 0.028, 0.028), Vector3(wx - 0.08, y - box.size.y * k * 0.5 - 0.005, z + pz), brass, false)
			peg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tw := 0.66 if long else 0.6
		var ty := y - box.size.y * k * 0.5 - 0.13
		_bx(Vector3(0.012, 0.15, tw), Vector3(wx - 0.05, ty, z), kraft, false)
		_bx(Vector3(0.006, 0.05, 0.006), Vector3(wx - 0.05, ty + 0.1, z), Color("#e8dcc4"), false)   # string
		var tag := _txt("", Vector3(wx - 0.058, ty, z), 0.00105 if not long else 0.0012, Color("#3a2414"), 44)
		tag.rotation.y = -PI * 0.5
		tag.set_meta("gear", id)
		_tags.append(tag)
	# the ammo shelf: one stack of boxes per kind, with a small price card
	_bx(Vector3(0.36, 0.05, 2.0), Vector3(wx - 0.2, 0.5, 0.62), walnut, false)
	for i in GunDefs.AMMO_LIST.size():
		var am: String = GunDefs.AMMO_LIST[i]
		var z2 := -0.2 + i * 0.33
		var red := am in ["am_shell", "am_rocket"]
		for h in 3:
			var bx := _bx(Vector3(0.2, 0.09, 0.24), Vector3(wx - 0.19 + (0.02 if h == 1 else 0.0), 0.57 + h * 0.092, z2 + (0.015 if h == 1 else 0.0)), Color("#b8322a") if red else Color("#5b7d91"), false)
			bx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_bx(Vector3(0.202, 0.03, 0.242), bx.position, Color("#f3e3bf"), false).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lab := _txt("%s\n%s" % [String(GunDefs.AMMO[am].name), CombatGear.money(int(GunDefs.AMMO[am].price))], Vector3(wx - 0.39, 0.43, z2), 0.0009, Color("#f3e3bf"), 40)
		lab.rotation.y = -PI * 0.5
	# a warm lamp washing the wall
	var lp := Vector3(W * 0.5 - 1.25, H - 0.55, zc)
	var cord := _bx(Vector3(0.02, 0.45, 0.02), lp + Vector3(0, 0.33, 0), Color("#2a2420"), false)
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.1
	sc.bottom_radius = 0.26
	sc.height = 0.22
	shade.mesh = sc
	shade.material_override = Toon.mat(_accent, 0.0)
	shade.position = lp
	shade.rotation.z = -0.35
	add_child(shade)
	var bulb := _bx(Vector3(0.12, 0.08, 0.12), lp + Vector3(0.03, -0.12, 0), Color("#ffd27a"), false)
	bulb.material_override = Toon.mat(Color("#ffd27a"), 0.0, 1.8)
	var spot := SpotLight3D.new()
	spot.light_color = Color("#ffd9a0")
	spot.light_energy = 2.6
	spot.spot_range = 5.5
	spot.spot_angle = 58.0
	spot.position = lp + Vector3(0.05, -0.15, 0)
	add_child(spot)
	spot.basis = Basis.looking_at(Vector3(wx, 1.35, zc) - spot.position, Vector3.UP)
	# inside the shop only: the guns, tags and the lamp are not drawn from afar (the ranch yard sees the shop)
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 35.0
	spot.distance_fade_length = 10.0
	for c in get_children():
		if c.name.begins_with("Gun_"):
			GunRange._limit(c, 40.0)
		elif c is Label3D and ((c as Label3D).has_meta("gear") or (c as Label3D).pixel_size < 0.0015):
			(c as Label3D).visibility_range_end = 30.0
	st.visibility_range_end = 60.0
	var at := to_global(Vector3(W * 0.5 - 1.4, 0.9, zc)) if is_inside_tree() else _world(Vector3(W * 0.5 - 1.4, 0.9, zc))
	Interactable.make(get_parent(), at, 2.0, func(_p: Node) -> String: return "E: The gun rack", func(_p: Node) -> void: CombatPanel.open(get_tree(), "", "guns"), "GunRack")


func _world(local: Vector3) -> Vector3:
	return position + Basis(Vector3.UP, rotation.y) * local


func _refresh_tags() -> void:
	for t in _tags:
		if not is_instance_valid(t):
			continue
		var id := String(t.get_meta("gear"))
		t.text = "%s\n%s" % [CombatGear.label(id), "OWNED" if CombatGear.owned(id) else CombatGear.money(CombatGear.price(id))]


func _me() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _gear_prompt(_p: Node, id: String) -> String:
	var s := CombatGear.stats(id)
	if not CombatGear.owned(id):
		return "E: Look at the %s (%s)" % [s.name, CombatGear.money(int(s.price))]
	return "E: The %s (the ranch owns it)" % s.name


func _gear_act(_p: Node, id: String) -> void:
	CombatPanel.open(get_tree(), id)


func _keeper_prompt(_p: Node) -> String:
	return "E: Shop with Bramble"


func _keeper_talk(_p: Node) -> void:
	if _keeper:
		_keeper.play_emote("wave")
	CombatPanel.open(get_tree())
