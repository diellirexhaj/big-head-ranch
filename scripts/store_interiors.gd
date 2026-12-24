class_name StoreInteriors
extends Node3D
## Walk-in shops. Each store's inside is a cosy room built far outside the map (you step through
## the front door and come out inside): shelves with the real branded products (E to take one, then
## pay at the till or put it back), a shopkeeper behind the counter, an order screen for bulk buying,
## and Christmas decorations. Walking out without paying is shoplifting (Game "leave_store").
## Cozy Threads sells backpacks and has a mirror for changing your look.
##
## Every room has its own layout and palette (General & Seed, Livestock & Feed, Nailed It Hardware,
## Jingle Diner, FreshMart, Cozy Threads). Cheap to draw: almost all of a room's solid geometry is
## ONE coloured MultiMesh, products are one MultiMesh per shelf column, two lights per room, and a
## room is only shown while you (or the camera) are inside it.

const WALK_IN: Array[String] = ["general", "diner", "livestock", "hardware", "market", "clothes", "coffee"]
## Town doors of the walk-in places that are NOT in MapBuilder.SHOP_SPOTS: they use the empty shop
## fronts on main street. id -> [x, z, facing], same meaning as MapBuilder.SHOP_SPOTS.
const SPOTS := {"coffee": [206, 16, -1]}
## Lots of the shop buildings StoreInteriors puts up itself: id -> [x, z, yaw of the front, width, depth].
const LOTS := {"a": [162, 22.5, PI, 10, 8], "b": [191, 22.5, PI, 10, 8], "c": [157, 46, PI * 0.5, 14, 8], "d": [97, 24, PI, 16, 10]}
const ORIGIN := Vector3(3000, 0, 3000)
const SPACING := 60.0
const W := 14.0
const D := 12.0
const H := 4.0
## Palette + shopkeeper per store. wall = upper wallpaper, wains = lower panelling, floor = floor
## tone, trim = mouldings/counter, rug = rug colour, clerk/char = shopkeeper name + character model.
const STYLE := {
	"general": {"wall": "#efe0bf", "wains": "#7a5236", "floor": "#a8794c", "trim": "#8c5b34", "rug": "#a8443a", "clerk": "Holly", "char": "farmer"},
	"diner": {"wall": "#f3e2c8", "wains": "#a63a32", "floor": "tiles", "trim": "#b0453a", "rug": "#2f5f6b", "clerk": "Cookie", "char": "casual"},
	"livestock": {"wall": "#e3dcc2", "wains": "#5e6b3a", "floor": "#8f6a45", "trim": "#5d4a2e", "rug": "#6b7d3e", "clerk": "Barley", "char": "adventurer"},
	"hardware": {"wall": "#dfe3e2", "wains": "#45566b", "floor": "#9b8466", "trim": "#38485c", "rug": "#a8443a", "clerk": "Rusty", "char": "worker"},
	"market": {"wall": "#eef1e4", "wains": "#3f7a55", "floor": "market", "trim": "#2f6b4a", "rug": "#3f7a55", "clerk": "Marge", "char": "suit"},
	"clothes": {"wall": "#f1e1e3", "wains": "#7d4a5c", "floor": "#b48a64", "trim": "#7d4a5c", "rug": "#c9a24a", "clerk": "Taylor", "char": "hoodie"},
	"coffee": {"wall": "#ecdcc3", "wains": "#5f3f2c", "floor": "#8a5a3a", "trim": "#7b4a34", "rug": "#9a4638", "clerk": "Juniper", "char": "casual"},
}
const BACKPACKS := [["backpack_small", 9], ["backpack_big", 12]]   # --- items seat --- was 3 and 6; six slots come with every player now
const FONT_BOLD := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const FONT_HAND := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"
const FONT_SCREEN := "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"
const HB := "res://assets/models/cartoon/kaykit-holiday-bits/"
const MH := "res://assets/models/cartoon/kaykit-medieval-hexagon/"
const RB := "res://assets/models/cartoon/kaykit-resource-bits/"
const TT := "res://assets/models/cartoon/tinytreats-baked-goods/"
const PAPER := Color("#f8f0dc")
const INK := Color("#3b2a20")

var world: Node3D
var _screens: Dictionary = {}   # shop -> [Label3D, Label3D] (left/right columns, refreshed every few seconds)
var _screen_t := 0.0
var _rooms: Dictionary = {}     # shop -> Node3D
var _clerks: Dictionary = {}    # shop -> NPC root
var _slots: Array = []          # {shop, item, vis (MultiMeshInstance3D or Array of nodes), n, tag, tag_text}
var _vis_t := 0.0
var _room_here := ""            # the room the camera or the local player is in (checked 4 times a second)
var _snow_fx: Node3D = null   # the outdoor snowfall (hidden while you are in a shop)
var _b: Array = []              # solid boxes of the room being built: [Transform3D, Color]
var _vc_mat: Material
var _unit_box: BoxMesh
var _sky_mat: StandardMaterial3D    # what you see through the windows (day / dusk / night)
var _snow_mat: StandardMaterial3D
var _pine_mat: StandardMaterial3D
var _star_mat: StandardMaterial3D
var _sky_t := 0.0
var _clerk_shop := ""           # the room the local player is in ("" = outside)
var _clerk_t := 0.0             # seconds since they walked in
var _clerk_hello := false
var _clerk_waved := false
var _says: Dictionary = {}      # shop -> Node3D (the shopkeeper's speech bubble)
var _say_tw: Dictionary = {}    # shop -> Tween (fades the line out)
var _cat_body: Node3D           # the shop cat's moving parts (general store)
var _cat_head: Node3D
var _cat_ear: Node3D
var _cat_t := 0.0
var _cat_pet := 0.0             # seconds of purring left
var _cat_lift := 0.0
var _seats: Array = []          # {shop, pos, yaw, stand}: sofas, chairs and booths you can really sit on
var _sitter: Node3D = null      # the local player while seated
var _my_seat: Dictionary = {}
var _fires: Array = []          # [OmniLight3D, base energy, [flame meshes]] - crackling fires
var _fire_t := 0.0


static func room_center(shop: String) -> Vector3:
	return ORIGIN + Vector3(float(WALK_IN.find(shop)) * SPACING, 0, 0)


## Where you stand just inside the front door (facing into the room).
static func entrance(shop: String) -> Vector3:
	return room_center(shop) + Vector3(0, 0.2, D * 0.5 - 1.6)


## Which store's room is this point in? ("" outside)
static func room_of(pos: Vector3) -> String:
	# the rooms stand in one row along x, SPACING apart (far wider than a room): only the nearest can
	# hold pos (this is asked several times every picture, almost always from out in town)
	var i := roundi((pos.x - ORIGIN.x) / SPACING)
	if i < 0 or i >= WALK_IN.size():
		return ""
	var c := ORIGIN + Vector3(float(i) * SPACING, 0, 0)
	if absf(pos.x - c.x) < W * 0.5 + 0.5 and absf(pos.z - c.z) < D * 0.5 + 0.5 and pos.y > c.y - 3.0 and pos.y < c.y + 6.0:
		return WALK_IN[i]
	return ""


## Just outside the shop's front door, in town.
static func spot(shop: String) -> Array:
	return SPOTS[shop] if SPOTS.has(shop) else MapBuilder.SHOP_SPOTS.get(shop, [0, 0, 1])


static func outside(shop: String) -> Vector3:
	if MapPlan.rehoused(shop) and not SPOTS.has(shop) and MapBuilder.SHOP_SPOTS_TODAY.has(shop):
		# --- rh2 seat --- a re-housed shop: today's step-out point carried onto its pad (any facing of the pad)
		var ts: Array = MapBuilder.SHOP_SPOTS_TODAY[shop]
		var tf := float(ts[2])
		var tp := Vector3(float(ts[0]), 0, float(ts[1])) + (Vector3(-2.5, 0, 0) if tf == 0.0 else Vector3(0, 0, tf * 2.2))
		var w := MapPlan.from_today(shop, tp)
		return Vector3(w.x, MapBuilder.height(w.x, w.z) + 0.3, w.z)
	var sp: Array = spot(shop)
	if MapPlan.rehoused(shop):   # --- rh1 seat --- today's point outside the door, carried onto the shop's pad
		sp = SPOTS[shop] if SPOTS.has(shop) else MapBuilder.SHOP_SPOTS_TODAY.get(shop, [0, 0, 1])
	var face := float(sp[2])
	var p := Vector3(float(sp[0]), 0, float(sp[1]))
	p += Vector3(-2.5, 0, 0) if face == 0.0 else Vector3(0, 0, face * 2.2)
	p = MapPlan.from_today(shop, p)   # --- rh1 seat --- unchanged on today's map
	p.y = MapBuilder.height(p.x, p.z) + 0.3
	return p


func _ready() -> void:
	name = "StoreInteriors"
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE
	var vm := (Toon.mat(Color.WHITE, 0.0) as Material).duplicate()
	if vm is ShaderMaterial:
		(vm as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
	_vc_mat = vm
	_sky_mat = _flat_mat(Color("#dcecf7"))
	_snow_mat = _flat_mat(Color("#f4f8fb"))
	_pine_mat = _flat_mat(Color("#2e5a48"))
	_star_mat = _flat_mat(Color("#fff6d8"))
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for shop in WALK_IN:
		_build_room(shop)
	_build_fronts()
	Game.stock_changed.connect(_refresh_slots)
	_refresh_slots()
	_update_sky()
	_update_visibility()


func _process(delta: float) -> void:
	_vis_t -= delta
	if _vis_t <= 0.0:
		_vis_t = 0.25
		_update_visibility()
	# outside every shop (nearly all the time) the clerk, the cat and the fires have nothing to do:
	# the room check four times a second above is all that runs then
	if _room_here != "" or _clerk_shop != "" or _sitter != null:
		_tick_clerk(delta)
		_tick_cat(delta)
		_tick_seats(delta)
	_sky_t -= delta
	if _sky_t <= 0.0:
		_sky_t = 2.0
		_update_sky()
	_screen_t -= delta
	if _screen_t > 0.0:
		return
	_screen_t = 2.0
	for shop in _screens:
		_fill_screen(shop)


## Only draw the room you are in (rooms are far from town; this keeps them free everywhere else).
func _update_visibility() -> void:
	var here := ""
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		here = room_of(cam.global_position)
	if here == "":
		var lp := get_tree().get_first_node_in_group("local_player") as Node3D if is_inside_tree() else null
		if lp:
			here = room_of(lp.global_position)
	_room_here = here
	if here != "":   # never let it snow inside a shop (changing a setting can switch the snow back on)
		if not is_instance_valid(_snow_fx):
			_snow_fx = null
			for n in get_parent().get_children():
				if n is Snowfall:
					_snow_fx = n
		if _snow_fx and _snow_fx.visible:
			_snow_fx.visible = false
	for shop in _rooms:
		var r: Node3D = _rooms[shop]
		var v: bool = shop == here
		if r.visible != v:
			r.visible = v


## Daylight / dusk / night through the shop windows, from the game clock.
func _update_sky() -> void:
	var h := fmod(Game.minutes / 60.0, 24.0)
	var day := smoothstep(6.0, 8.0, h) * (1.0 - smoothstep(16.5, 18.5, h))
	var dusk := clampf(1.0 - absf(h - 17.6) / 1.2, 0.0, 1.0) + clampf(1.0 - absf(h - 7.0) / 1.0, 0.0, 1.0) * 0.6
	var night_col := Color("#101a3a")
	_sky_mat.albedo_color = night_col.lerp(Color("#d9eaf6"), day).lerp(Color("#f1b98a"), clampf(dusk, 0.0, 1.0) * 0.55)
	_snow_mat.albedo_color = Color("#33426b").lerp(Color("#f4f8fb"), day)
	_pine_mat.albedo_color = Color("#12233a").lerp(Color("#2e5a48"), day)
	_star_mat.albedo_color = Color(1.0, 0.96, 0.85, clampf(1.0 - day * 3.0, 0.0, 1.0))


func _flat_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m


func _own_mat(col: Color, emission: float) -> ShaderMaterial:
	var m := (Toon.mat(col, 0.0, emission) as Material).duplicate()
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("emission_color", col)
		(m as ShaderMaterial).set_shader_parameter("emission_strength", emission)
		return m
	var sm := ShaderMaterial.new()
	sm.shader = Toon.shader()
	return sm


# ======================================================================== building blocks
## Queue a solid box (drawn later in the room's single MultiMesh). `xf` = frame it lives in.
func _bx(size: Vector3, pos: Vector3, col: Color, xf: Transform3D = Transform3D(), yaw: float = 0.0, tilt: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(Vector3(tilt.x, yaw, tilt.z)) * Basis.from_scale(size)
	_b.append([xf * Transform3D(b, pos), col])


## Box + static collider.
func _solid(size: Vector3, pos: Vector3, col: Color, room: Node3D, xf: Transform3D = Transform3D(), yaw: float = 0.0) -> void:
	_bx(size, pos, col, xf, yaw)
	Props.collider_box(size, xf * Transform3D(Basis(Vector3.UP, yaw), pos), room)


func _flush_boxes(room: Node3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _unit_box
	mm.instance_count = _b.size()
	for i in _b.size():
		mm.set_instance_transform(i, _b[i][0])
		mm.set_instance_color(i, (_b[i][1] as Color).srgb_to_linear())
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Solids"
	mmi.multimesh = mm
	mmi.material_override = _vc_mat
	room.add_child(mmi)
	_b.clear()


## A glowing (emissive) mesh, kept separate from the solid MultiMesh.
func _glow(mesh: Mesh, pos: Vector3, col: Color, strength: float, room: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Toon.mat(col, 0.0, strength)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(mi)
	return mi


func _model(path: String, scale: float, pos: Vector3, room: Node3D, yaw: float = 0.0) -> Node3D:
	var m := Props.load_model(path, scale, 0.0)
	if m:
		room.add_child(m)
		m.position = pos
		m.rotation.y = yaw
	return m


func _label(parent: Node3D, text: String, pos: Vector3, yaw: float, size: int, col: Color, font: String = FONT_BOLD, px: float = 0.005) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(font):
		l.font = load(font)
	parent.add_child(l)
	return l


## A framed print on a wall: one of the brand labels, used as a shop poster.
func _poster(room: Node3D, label: String, pos: Vector3, yaw: float, w: float, frame: Color) -> void:
	var path := Packaging.LABELS + label + ".png"
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var h := w * float(tex.get_height()) / float(tex.get_width())
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	_bx(Vector3(w + 0.12, h + 0.12, 0.04), Vector3(0, 0, 0.0), frame, xf)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	q.mesh = qm
	q.material_override = Toon.tex_mat(tex, Color.WHITE, 0.0)
	q.transform = xf * Transform3D(Basis(), Vector3(0, 0, 0.022))
	room.add_child(q)


# ======================================================================== room
func _build_room(shop: String) -> void:
	var st: Dictionary = STYLE.get(shop, STYLE["general"])
	var room := Node3D.new()
	room.name = "Room_" + shop
	add_child(room)
	room.position = room_center(shop)
	_rooms[shop] = room
	_b.clear()
	_shell(room, shop, st)
	_counter(room, shop, st)
	_screen(room, shop, st)
	match shop:
		"general":
			_general(room, st)
		"livestock":
			_livestock(room, st)
		"hardware":
			_hardware(room, st)
		"diner":
			_diner(room, st)
		"market":
			_market(room, st)
		"clothes":
			_clothes(room, st)
		"coffee":
			_coffee(room, st)
	_decor(room, shop, st)
	_flush_boxes(room)


## Floor, panelled walls, beamed ceiling, front door + windows with the snowy outdoors, pendant lamps.
func _shell(room: Node3D, shop: String, st: Dictionary) -> void:
	var wall := Color(st.wall)
	var wains := Color(st.wains)
	var trim := Color(st.trim)
	# ---- floor
	Props.collider_box(Vector3(W, 0.2, D), Transform3D(Basis(), Vector3(0, -0.1, 0)), room)
	var fl := String(st.floor)
	if fl == "tiles" or fl == "market":
		var a := Color("#f3ead8") if fl == "tiles" else Color("#eef0e6")
		var c := Color("#a83b33") if fl == "tiles" else Color("#9fbfa4")
		var t := 0.5 if fl == "tiles" else 0.7
		_bx(Vector3(W, 0.2, D), Vector3(0, -0.1, 0), a.darkened(0.25))
		var nx := int(W / t)
		var nz := int(D / t)
		for i in nx:
			for k in nz:
				_bx(Vector3(t - 0.012, 0.02, t - 0.012), Vector3(-W * 0.5 + t * (i + 0.5), 0.0, -D * 0.5 + t * (k + 0.5)), c if (i + k) % 2 == 0 else a)
	else:
		var base := Color(fl)
		_bx(Vector3(W, 0.2, D), Vector3(0, -0.1, 0), base.darkened(0.45))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(shop + "floor")
		var pw := 0.28
		for i in int(W / pw):
			var x := -W * 0.5 + pw * (i + 0.5)
			var z := -D * 0.5
			var off := rng.randf_range(0.5, 2.5)
			while z < D * 0.5 - 0.01:
				var L := minf(off, D * 0.5 - z)
				off = rng.randf_range(1.6, 3.2)
				var tone := base.lightened(rng.randf_range(-0.06, 0.08)) if rng.randf() < 0.8 else base.darkened(rng.randf_range(0.04, 0.12))
				_bx(Vector3(pw - 0.014, 0.02, L - 0.014), Vector3(x, 0.0, z + L * 0.5), tone)
				z += L
	# ---- walls: lower panelling (wainscot) with beadboard, chair rail, wallpaper with a soft stripe
	var walls := [[Vector3(0, 0, -D * 0.5), 0.0, W], [Vector3(0, 0, D * 0.5), PI, W], [Vector3(-W * 0.5, 0, 0), PI * 0.5, D], [Vector3(W * 0.5, 0, 0), -PI * 0.5, D]]
	for wd in walls:
		var xf := Transform3D(Basis(Vector3.UP, float(wd[1])), wd[0])   # +Z of this frame points into the room
		var L: float = wd[2]
		_solid(Vector3(L, H, 0.2), Vector3(0, H * 0.5, -0.1), wall, room, xf)
		_bx(Vector3(L - 0.02, 1.05, 0.04), Vector3(0, 0.525, 0.02), wains, xf)
		var n := int(L / 0.18)
		for i in n:   # beadboard grooves
			_bx(Vector3(0.02, 0.92, 0.012), Vector3(-L * 0.5 + 0.18 * (i + 0.5), 0.58, 0.045), wains.darkened(0.18), xf)
		_bx(Vector3(L - 0.02, 0.07, 0.08), Vector3(0, 1.07, 0.04), trim.lightened(0.15), xf)    # chair rail
		_bx(Vector3(L - 0.02, 0.16, 0.06), Vector3(0, 0.08, 0.05), trim.darkened(0.2), xf)     # skirting
		_bx(Vector3(L - 0.02, 0.14, 0.1), Vector3(0, H - 0.07, 0.05), trim, xf)                # crown
		for i in int(L / 0.6):   # wallpaper stripes
			_bx(Vector3(0.16, H - 1.25, 0.008), Vector3(-L * 0.5 + 0.6 * (i + 0.5), 1.1 + (H - 1.25) * 0.5, 0.004), wall.darkened(0.05), xf)
	# ---- ceiling + beams
	_bx(Vector3(W, 0.2, D), Vector3(0, H + 0.1, 0), wall.lightened(0.35))
	for i in 5:
		_bx(Vector3(W, 0.22, 0.24), Vector3(0, H - 0.11, -D * 0.5 + 1.2 + i * 2.4), Color("#6e4a2e"))
	# ---- front wall: door + two windows with the snowy outdoors behind the glass
	var front := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, D * 0.5))
	_bx(Vector3(1.9, 2.75, 0.06), Vector3(0, 1.375, 0.03), trim.darkened(0.35), front)              # door frame
	_bx(Vector3(1.6, 2.55, 0.06), Vector3(0, 1.275, 0.06), trim.darkened(0.15), front)             # door
	for dz in [0.6, 1.9]:
		_bx(Vector3(1.3, 0.85, 0.02), Vector3(0, dz, 0.095), trim.darkened(0.05), front)            # door panels
	_bx(Vector3(0.08, 0.3, 0.06), Vector3(-0.6, 1.2, 0.12), Color("#d9b04a"), front)                # handle
	_model(HB + "wreath.glb", 0.85, front * Vector3(0, 2.15, 0.16), room, PI)
	_label(room, "WAY OUT", Vector3(0, 2.92, D * 0.5 - 0.12), PI, 40, Color("#fff3d6"), FONT_BOLD, 0.004)
	_bx(Vector3(0.9, 0.24, 0.03), Vector3(0, 2.92, 0.1), Color("#2f6b4a"), front)
	_bx(Vector3(1.6, 0.02, 0.9), Vector3(0, 0.012, D * 0.5 - 0.6), Color("#6b4a32"))                # door mat
	for wx in [-4.4, 4.4]:
		_window(room, front, Vector3(wx, 0, 0), trim)
	# ---- pendant lamps: cord, shade, warm bulb (glowing), plus two real lights
	for lx in [-3.2, 0.0, 3.2]:
		for lz in [-1.2, 2.4]:
			if lx == 0.0 and lz == 2.4:
				continue
			_bx(Vector3(0.025, 0.9, 0.025), Vector3(lx, H - 0.45, lz), Color("#2b2620"))
			var shade := CylinderMesh.new()
			shade.top_radius = 0.1
			shade.bottom_radius = 0.34
			shade.height = 0.26
			shade.cap_bottom = false
			var sm := MeshInstance3D.new()
			sm.mesh = shade
			sm.material_override = Toon.mat(trim.darkened(0.1), 0.0)
			sm.position = Vector3(lx, H - 1.0, lz)
			room.add_child(sm)
			var bulb := SphereMesh.new()
			bulb.radius = 0.09
			bulb.height = 0.16
			_glow(bulb, Vector3(lx, H - 1.1, lz), Color("#ffe3a8"), 3.0, room)
	for lp in [Vector3(-3.0, H - 1.2, 0.6), Vector3(3.0, H - 1.2, 0.6)]:
		var l := OmniLight3D.new()
		l.omni_range = 9.5
		l.omni_attenuation = 0.8
		l.light_energy = 1.6
		l.light_color = Color("#ffdcae")
		l.shadow_enabled = false
		l.position = lp
		room.add_child(l)
	# counter spot light (warm, small)
	var cl := OmniLight3D.new()
	cl.omni_range = 4.5
	cl.light_energy = 0.9
	cl.light_color = Color("#ffd49a")
	cl.position = Vector3(-1.5, 2.6, -D * 0.5 + 2.3)
	room.add_child(cl)
	# ---- exit
	var sid := shop
	Interactable.make(room, room.position + Vector3(0, 1.0, D * 0.5 - 0.9), 1.8,
		func(_p: Node) -> String:
			var owed := Game.unpaid_total(Net.my_id(), sid)
			if owed > 0:
				return "E: Walk out without paying (%s)... that's shoplifting!" % Defs.money(owed)
			return "E: Leave %s" % Defs.SHOPS[sid].name,
		func(p: Node) -> void: leave(p, sid), "Exit_" + shop)


## A window in the front wall: frame, mullions, sill with snow, and the snowy outdoors behind it.
func _window(room: Node3D, front: Transform3D, at: Vector3, trim: Color) -> void:
	var c := at + Vector3(0, 2.0, 0)
	var fw := 2.1
	var fh := 1.5
	var frame := Color("#f4ecdc")
	# frame (4 bars) + cross mullions
	_bx(Vector3(fw + 0.16, 0.1, 0.12), c + Vector3(0, fh * 0.5 + 0.05, 0.04), frame, front)
	_bx(Vector3(fw + 0.16, 0.1, 0.12), c + Vector3(0, -fh * 0.5 - 0.05, 0.04), frame, front)
	_bx(Vector3(0.1, fh, 0.12), c + Vector3(-fw * 0.5 - 0.03, 0, 0.04), frame, front)
	_bx(Vector3(0.1, fh, 0.12), c + Vector3(fw * 0.5 + 0.03, 0, 0.04), frame, front)
	_bx(Vector3(0.06, fh, 0.06), c + Vector3(0, 0, 0.02), frame, front)
	_bx(Vector3(fw, 0.06, 0.06), c + Vector3(0, 0.12, 0.02), frame, front)
	# sill with a little snow drift on the outside ledge + a candle inside
	_bx(Vector3(fw + 0.4, 0.06, 0.26), c + Vector3(0, -fh * 0.5 - 0.12, 0.12), trim.lightened(0.1), front)
	var candle := CylinderMesh.new()
	candle.top_radius = 0.035
	candle.bottom_radius = 0.035
	candle.height = 0.18
	var cp: Vector3 = front * (c + Vector3(fw * 0.32, -fh * 0.5 + 0.0, 0.14))
	var cm := MeshInstance3D.new()
	cm.mesh = candle
	cm.material_override = Toon.mat(Color("#f2e6cc"), 0.0)
	cm.position = cp
	room.add_child(cm)
	var flame := SphereMesh.new()
	flame.radius = 0.025
	flame.height = 0.06
	_glow(flame, cp + Vector3(0, 0.12, 0), Color("#ffc65a"), 4.0, room)
	# the outdoors, painted on the wall inside the frame: sky, snowy ground, two pines, then glass
	_quad(room, Vector2(fw, fh), front * Transform3D(Basis(), c + Vector3(0, 0, 0.012)), _sky_mat)
	_quad(room, Vector2(fw, fh * 0.3), front * Transform3D(Basis(), c + Vector3(0, -fh * 0.35, 0.016)), _snow_mat)
	for k in 2:
		var pine := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.42 - k * 0.1, 0.7 - k * 0.15, 0.01)
		pine.mesh = pm
		pine.material_override = _pine_mat
		pine.transform = front * Transform3D(Basis(), c + Vector3(-0.55 + k * 1.05, -fh * 0.5 + 0.55 - k * 0.07, 0.022))
		pine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(pine)
	var stars: Array = [Vector2(-0.38, 0.36), Vector2(-0.16, 0.2), Vector2(0.07, 0.4), Vector2(0.29, 0.26), Vector2(0.41, 0.42), Vector2(-0.24, 0.44), Vector2(0.2, 0.16), Vector2(-0.3, 0.18)]
	for si_k in stars.size():
		var sp: Vector2 = stars[si_k]
		var sd: float = 0.022 if si_k % 3 == 0 else 0.014
		_quad(room, Vector2(sd, sd), front * Transform3D(Basis(Vector3(0, 0, 1), PI * 0.25), c + Vector3(sp.x * fw, sp.y * fh, 0.015)), _star_mat)


func _quad(room: Node3D, size: Vector2, xf: Transform3D, mat: Material) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	q.mesh = qm
	q.material_override = mat
	q.transform = xf
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(q)
	return q


# ======================================================================== counter + clerk
func _counter(room: Node3D, shop: String, st: Dictionary) -> void:
	var trim := Color(st.trim)
	var wood := Color(st.wains)
	var cz := -D * 0.5 + 2.2
	var top := Color("#e9dabf") if shop != "diner" else Color("#f0ece4")
	# body with raised panels, overhanging top, kick plate
	_solid(Vector3(4.6, 1.0, 0.9), Vector3(-1.5, 0.5, cz), wood.darkened(0.1), room)
	for i in 4:
		_bx(Vector3(0.95, 0.6, 0.03), Vector3(-3.25 + i * 1.17, 0.55, cz + 0.46), wood.lightened(0.08))
	_bx(Vector3(4.6, 0.1, 0.05), Vector3(-1.5, 0.05, cz + 0.46), wood.darkened(0.35))
	_bx(Vector3(4.8, 0.07, 1.06), Vector3(-1.5, 1.035, cz + 0.02), top)
	_bx(Vector3(4.82, 0.03, 1.08), Vector3(-1.5, 0.99, cz + 0.02), trim.darkened(0.2))
	# cash register: body, angled key bed, drawer, display
	var rx := -0.4
	_bx(Vector3(0.56, 0.2, 0.46), Vector3(rx, 1.17, cz - 0.02), Color("#3c4048"))
	_bx(Vector3(0.5, 0.08, 0.28), Vector3(rx, 1.29, cz + 0.06), Color("#4a4f58"), Transform3D(), 0.0, Vector3(-0.35, 0, 0))
	for k in 12:
		_bx(Vector3(0.07, 0.03, 0.05), Vector3(rx - 0.17 + (k % 4) * 0.115, 1.335 - (k / 4) * 0.025, cz + 0.12 - (k / 4) * 0.07), Color("#efe6d2") if k % 4 != 3 else Color("#d9a54a"), Transform3D(), 0.0, Vector3(-0.35, 0, 0))
	_bx(Vector3(0.52, 0.06, 0.04), Vector3(rx, 1.12, cz + 0.22), Color("#2e3238"))
	_bx(Vector3(0.36, 0.2, 0.06), Vector3(rx, 1.42, cz - 0.17), Color("#3c4048"))
	var disp := BoxMesh.new()
	disp.size = Vector3(0.3, 0.12, 0.012)
	_glow(disp, Vector3(rx, 1.43, cz - 0.137), Color("#f2c46a"), 1.2, room)
	# brass service bell on a little wooden base
	var bell := SphereMesh.new()
	bell.radius = 0.06
	bell.height = 0.06
	bell.is_hemisphere = true
	var bm := MeshInstance3D.new()
	bm.mesh = bell
	bm.material_override = Toon.mat(Color("#d9b04a"), 0.0)
	bm.position = Vector3(-1.4, 1.08, cz + 0.25)
	room.add_child(bm)
	_bx(Vector3(0.14, 0.012, 0.14), Vector3(-1.4, 1.075, cz + 0.25), Color("#3b2a20"))
	# sign board above the counter with the shop's name
	_bx(Vector3(4.2, 0.72, 0.08), Vector3(-1.5, 3.12, -D * 0.5 + 0.06), trim.darkened(0.25))
	_bx(Vector3(4.0, 0.56, 0.04), Vector3(-1.5, 3.12, -D * 0.5 + 0.1), trim.lightened(0.05))
	var sname := String(Defs.SHOPS[shop].name)
	var sl := _label(room, sname, Vector3(-1.5, 3.12, -D * 0.5 + 0.125), 0.0, 96 if sname.length() < 18 else 80, Color("#fbf1d9"), FONT_BOLD, 0.0042)
	sl.outline_size = 10
	sl.outline_modulate = trim.darkened(0.45)
	# back cabinet behind the counter
	_solid(Vector3(4.4, 0.95, 0.5), Vector3(-1.5, 0.475, -D * 0.5 + 0.27), wood.darkened(0.2), room)
	_bx(Vector3(4.5, 0.05, 0.56), Vector3(-1.5, 0.975, -D * 0.5 + 0.28), top.darkened(0.1))
	for i in 4:
		_bx(Vector3(1.0, 0.7, 0.02), Vector3(-3.15 + i * 1.1, 0.48, -D * 0.5 + 0.53), wood.lightened(0.05))
		_bx(Vector3(0.12, 0.03, 0.03), Vector3(-3.15 + i * 1.1, 0.72, -D * 0.5 + 0.555), Color("#d9b04a"))
	# shelf above the cabinet
	_bx(Vector3(4.2, 0.05, 0.3), Vector3(-1.5, 2.15, -D * 0.5 + 0.16), trim)
	for sx in [-3.4, 0.4]:
		_bx(Vector3(0.05, 0.2, 0.26), Vector3(sx, 2.05, -D * 0.5 + 0.14), trim.darkened(0.2))
	# raised duckboard behind the counter, so the shopkeeper stands tall at the till
	_solid(Vector3(4.5, 0.14, 1.2), Vector3(-1.5, 0.07, cz - 1.065), wood.darkened(0.32), room)
	for i in 5:
		_bx(Vector3(4.5, 0.004, 0.012), Vector3(-1.5, 0.141, cz - 1.55 + i * 0.24), wood.darkened(0.5))
	# shopkeeper (stands at the till, faces the shoppers)
	if world and world.has_method("_make_npc"):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(shop)
		var app := {"char": String(st.get("char", "farmer")), "body": rng.randi() % 4, "frame": "f" if rng.randf() < 0.5 else "m",
			"skin": Settings.SKIN_TONES[rng.randi() % Settings.SKIN_TONES.size()],
			"hair": Settings.HAIR_STYLES[rng.randi() % 6], "hair_color": Settings.HAIR_COLORS[rng.randi() % 6],
			"shirt": String(st.trim), "pants": "#34495e", "shoes": "#2d3436", "hat": "santa" if shop in ["general", "diner"] else "none",
			"hat_color": "#c0392b", "top": "sweater"}
		var npc: Node3D = world._make_npc(String(st.clerk), app, room.position + Vector3(-0.9, 0.14, cz - 0.74), PI)
		npc.reparent(room)
		var mark := npc.get_node_or_null("Mark")
		if mark:
			mark.queue_free()
		for c in npc.get_children():   # name tag a bit lower so it doesn't touch the sign board
			if c is Label3D:
				(c as Label3D).position.y = 1.86
		_clerks[shop] = npc
	var sid := shop
	Interactable.make(room, room.position + Vector3(-1.5, 1.0, cz + 1.0), 1.9,
		func(_p: Node) -> String:
			var owed := Game.unpaid_total(Net.my_id(), sid)
			if owed > 0:
				return "E: Pay %s at the till" % Defs.money(owed)
			return "%s: \"%s\"" % [String(STYLE.get(sid, {}).get("clerk", "Clerk")), _greeting(sid)],
		func(_p: Node) -> void:
			if Game.unpaid_total(Net.my_id(), sid) > 0:
				Game.request("pay", [sid])
				if world:
					world.play_sfx("cash", room.position + Vector3(-0.4, 1.2, cz))
				_clerk_pay_fx(sid), "Till_" + shop)


func _clerk_wave(shop: String) -> void:
	var npc: Node3D = _clerks.get(shop)
	if npc and npc.has_meta("rig"):
		var rig: Variant = npc.get_meta("rig")
		if rig is CharacterRig:
			(rig as CharacterRig).play_emote("wave")


## The shopkeeper of the room you are in: their animation plays (so a wave really shows), they
## turn to face you and say hello when you walk in. Local and cosmetic only - nothing is networked,
## so every player sees the shopkeeper looking at them.
func _tick_clerk(delta: float) -> void:
	var lp := get_tree().get_first_node_in_group("local_player") as Node3D if is_inside_tree() else null
	var shop := room_of(lp.global_position) if lp else ""
	if shop != _clerk_shop:
		_clerk_shop = shop
		_clerk_t = 0.0
		_clerk_hello = false
		_clerk_waved = false
	var npc: Node3D = _clerks.get(shop)
	if npc == null or lp == null:
		return
	var rig: Variant = npc.get_meta("rig") if npc.has_meta("rig") else null
	if rig is CharacterRig:
		(rig as CharacterRig).animate(delta, Vector3.ZERO, true, "idle")
	var to := lp.global_position - npc.global_position
	var want := PI
	if Vector2(to.x, to.z).length() > 0.6:
		want = PI + clampf(wrapf(atan2(-to.x, -to.z) - PI, -PI, PI), -1.15, 1.15)
	npc.rotation.y = lerp_angle(npc.rotation.y, want, 1.0 - exp(-4.0 * delta))
	_clerk_t += delta
	if not _clerk_waved and _clerk_t > 0.7:
		_clerk_waved = true
		_clerk_wave(shop)
	if not _clerk_hello and _clerk_t > 0.9 and to.length() < 5.5:
		_clerk_hello = true
		_clerk_say(shop, _hello(shop))


func _hello(shop: String) -> String:
	match shop:
		"general":
			return "Howdy! Merry Christmas!"
		"diner":
			return "Hi hon! Cocoa's hot."
		"livestock":
			return "Howdy! Feed's fresh in."
		"hardware":
			return "Hey there! Need a kit?"
		"market":
			return "Welcome to FreshMart!"
		"clothes":
			return "Hello! Love the look!"
		"coffee":
			return "Hi there! Come get warm."
	return "Hello!"


## A small paper speech bubble over the shopkeeper's head that fades away by itself.
func _clerk_say(shop: String, text: String) -> void:
	var npc: Node3D = _clerks.get(shop)
	if npc == null or text == "":
		return
	var b: Node3D = _says.get(shop)
	if b == null:
		b = Node3D.new()
		b.name = "Say"
		b.position = Vector3(0, 2.32, 0)
		npc.add_child(b)
		for i in 2:   # ink edge, then cream paper
			var q := MeshInstance3D.new()
			q.mesh = QuadMesh.new()
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.billboard_keep_scale = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = INK if i == 0 else Color("#fdf8ec")
			m.render_priority = i
			q.material_override = m
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.add_child(q)
		var nl := Label3D.new()
		nl.font_size = 48
		nl.pixel_size = 0.0036
		nl.outline_size = 0
		nl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nl.render_priority = 2
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.width = 460.0
		nl.line_spacing = -6.0
		if ResourceLoader.exists(FONT_HAND):
			nl.font = load(FONT_HAND)
		b.add_child(nl)
		_says[shop] = b
	var l := b.get_child(2) as Label3D
	l.text = text
	var sz := Vector2(1.2, 0.2)
	if l.font:
		sz = l.font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, l.width, l.font_size) * l.pixel_size
		sz.y += l.line_spacing * l.pixel_size * maxf(0.0, roundf(sz.y / (l.font.get_height(l.font_size) * l.pixel_size)) - 1.0)
	((b.get_child(1) as MeshInstance3D).mesh as QuadMesh).size = sz + Vector2(0.2, 0.12)
	((b.get_child(0) as MeshInstance3D).mesh as QuadMesh).size = sz + Vector2(0.25, 0.17)
	b.visible = true
	var fade := func(a: float) -> void:
		l.modulate = Color(INK, a)
		for i in 2:
			var m := (b.get_child(i) as MeshInstance3D).material_override as StandardMaterial3D
			m.albedo_color.a = a
	fade.call(0.0)
	var old: Tween = _say_tw.get(shop)
	if old and old.is_valid():
		old.kill()
	var tw := create_tween()
	tw.tween_method(fade, 0.0, 1.0, 0.12)
	tw.tween_interval(2.8)
	tw.tween_method(fade, 1.0, 0.0, 0.45)
	tw.tween_callback(func() -> void: b.visible = false)
	_say_tw[shop] = tw
## Paying: the shopkeeper rings it up, a few coins jump out of the till, then a wave goodbye.
func _clerk_pay_fx(shop: String) -> void:
	var npc: Node3D = _clerks.get(shop)
	var room: Node3D = _rooms.get(shop)
	if room:
		Burst.spawn(room, room.global_position + Vector3(-0.4, 1.5, -D * 0.5 + 2.2), Color("#e8b84a"), 9, 1.9, 0.06, 0.8, -7.0, 1.0)
	if npc and npc.has_meta("rig") and npc.get_meta("rig") is CharacterRig:
		(npc.get_meta("rig") as CharacterRig).play_emote("use")
	_clerk_say(shop, "Thanks, hon! Come again." if shop == "diner" else "Thank you! Come again.")
	await get_tree().create_timer(0.9).timeout
	_clerk_wave(shop)


# ======================================================================== shop cat
## Biscuit, the general store's cat, asleep on a cushion on the counter: breathes, twitches an
## ear, and lifts its head to purr when you pet it. Built from simple toon shapes; local only.
func _shop_cat(room: Node3D, at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.name = "ShopCat"
	root.position = at
	root.rotation.y = yaw
	room.add_child(root)
	var fur := Color("#d98a3d")
	var cream := Color("#f6e7cc")
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 20
	ball.rings = 10
	_part(root, ball, Vector3(0, 0.03, 0), Vector3(0.64, 0.085, 0.48), Color("#3f6b4a"))   # cushion
	_cat_body = Node3D.new()
	_cat_body.position = Vector3(0, 0.05, 0)
	root.add_child(_cat_body)
	_part(_cat_body, ball, Vector3(-0.02, 0.095, 0), Vector3(0.4, 0.19, 0.29), fur)
	_part(_cat_body, ball, Vector3(-0.12, 0.1, -0.02), Vector3(0.22, 0.2, 0.25), fur)
	# tail curled round the front, tip by the nose
	var pts := PackedVector3Array()
	for i in 8:
		var a := deg_to_rad(188.0 - i * 15.0)
		pts.append(Vector3(cos(a) * 0.205, 0.085 - i * 0.002, sin(a) * 0.168))
	var tail := MeshInstance3D.new()
	tail.mesh = _tube(pts, 0.034, 0.024)
	tail.material_override = Toon.mat(fur, 0.0)
	root.add_child(tail)
	_part(root, ball, pts[7], Vector3.ONE * 0.05, cream)   # tail tip
	_part(root, ball, Vector3(0.185, 0.088, 0.13), Vector3(0.105, 0.05, 0.062), fur)   # a paw under the chin
	_part(root, ball, Vector3(0.226, 0.086, 0.142), Vector3(0.046, 0.042, 0.05), cream)
	var stripe := Color("#b9692a")
	for dx: float in [0.0, 0.07]:   # tabby stripes over the back
		var k: float = sqrt(1.0 - pow(dx / 0.2, 2.0))
		_part(_cat_body, ball, Vector3(-0.02 + dx, 0.095, 0), Vector3(0.026, 2.0 * (0.095 * k + 0.003), 2.0 * (0.145 * k + 0.003)), stripe)
	_part(_cat_body, ball, Vector3(-0.15, 0.1, -0.02), Vector3(0.026, 2.0 * (0.1 * 0.962 + 0.003), 2.0 * (0.125 * 0.962 + 0.003)), stripe)
	# head, resting on the paw
	_cat_head = Node3D.new()
	_cat_head.position = Vector3(0.155, 0.125, 0.075)
	_cat_head.rotation = Vector3(0.18, 0.85, 0.0)
	root.add_child(_cat_head)
	_part(_cat_head, ball, Vector3.ZERO, Vector3(0.155, 0.13, 0.14), fur)
	_part(_cat_head, ball, Vector3(0, -0.022, 0.05), Vector3(0.08, 0.052, 0.06), cream)
	_part(_cat_head, ball, Vector3(0, -0.008, 0.079), Vector3.ONE * 0.017, Color("#d9778a"))
	var lid := BoxMesh.new()
	lid.size = Vector3(0.03, 0.006, 0.008)
	for sx in [-1.0, 1.0]:
		var e := _part(_cat_head, lid, Vector3(0.034 * sx, 0.012, 0.0605), Vector3.ONE, INK)
		e.rotation = Vector3(0, 0.45 * sx, -0.3 * sx)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.002
		cone.bottom_radius = 0.03
		cone.height = 0.058
		cone.radial_segments = 8
		cone.rings = 1
		var ear := _part(_cat_head, cone, Vector3(0.046 * sx, 0.066, -0.008), Vector3(1.0, 1.0, 0.6), fur)
		ear.rotation.z = -0.32 * sx
		if sx > 0.0:
			_cat_ear = ear
	var here := room.position + at
	Interactable.make(room, here + Vector3(0.0, 0.1, 0.45), 1.3,
		func(_p: Node) -> String:
			if Game.unpaid_total(Net.my_id(), "general") > 0:
				return ""   # paying comes first
			return "Biscuit is purring." if _cat_pet > 0.0 else "E: Pet Biscuit",
		func(_p: Node) -> void:
			_pet_cat(), "ShopCat_Pet")


func _pet_cat() -> void:
	if _cat_head == null or _cat_pet > 0.0:
		return
	_cat_pet = 2.8
	Burst.spawn(self, _cat_head.global_position + Vector3(0, 0.22, 0), Color("#e88aa0"), 5, 0.5, 0.05, 1.1, 1.2, 0.0)
	_clerk_say("general", "That's Biscuit. He runs the place.")


func _tick_cat(delta: float) -> void:
	if _cat_body == null or _clerk_shop != "general":
		return
	_cat_t += delta
	var br := sin(_cat_t * (2.9 if _cat_pet > 0.0 else 1.9))
	_cat_body.scale = Vector3(1.0 + 0.012 * br, 1.0 + 0.05 * br, 1.0 + 0.02 * br)
	var tw := fmod(_cat_t, 5.3)   # an ear twitches now and then
	_cat_ear.rotation.z = -0.32 + (0.4 * sin(tw * 39.0) if tw < 0.16 else 0.0)
	_cat_pet = maxf(0.0, _cat_pet - delta)
	_cat_lift = lerpf(_cat_lift, 1.0 if _cat_pet > 0.0 else 0.0, 1.0 - exp(-5.0 * delta))
	_cat_head.rotation.x = 0.18 - 0.42 * _cat_lift
	_cat_head.position.y = 0.125 + 0.04 * _cat_lift


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, scl: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	mi.material_override = Toon.mat(col, 0.0)
	parent.add_child(mi)
	return mi


## A round tube along a path, thinner towards the end (the cat's tail).
func _tube(pts: PackedVector3Array, r0: float, r1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 8
	var n := pts.size()
	for i in n:
		var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var up := side.cross(dir).normalized()
		var r := lerpf(r0, r1, float(i) / float(n - 1))
		for k in seg:
			var a := TAU * k / seg
			var nrm := side * cos(a) + up * sin(a)
			st.set_normal(nrm)
			st.add_vertex(pts[i] + nrm * r)
	for i in n - 1:
		for k in seg:
			var a0 := i * seg + k
			var a1 := i * seg + (k + 1) % seg
			st.add_index(a0)
			st.add_index(a1)
			st.add_index(a0 + seg)
			st.add_index(a1)
			st.add_index(a1 + seg)
			st.add_index(a0 + seg)
	return st.commit()


func _greeting(shop: String) -> String:
	match shop:
		"general":
			return "Merry Christmas! Seeds are on the shelves - grab a sack and pay here."
		"livestock":
			return "Feed is on the shelves and the pallet. Animals are on the order board."
		"hardware":
			return "Every kit has a picture on the box. Press T at your ranch to build!"
		"diner":
			return "Pick something warm from the case and pay here, hon."
		"market":
			return "Grab what you like, pay here. We buy your produce at the order board!"
		"clothes":
			return "Backpacks are on the table, the mirror is on the right. Looking festive!"
		"coffee":
			return "Treats are in the glass case - pay here, then pick any seat by the fire."
	return "Merry Christmas!"


# ======================================================================== order screen
func _screen(room: Node3D, shop: String, st: Dictionary) -> void:
	var pos := Vector3(3.7, 2.15, -D * 0.5 + 0.08)
	var trim := Color(st.trim)
	_bx(Vector3(2.7, 1.62, 0.08), pos, trim.darkened(0.3))
	_bx(Vector3(2.5, 1.42, 0.04), pos + Vector3(0, 0, 0.04), Color("#20262b"))
	var glow := BoxMesh.new()
	glow.size = Vector3(2.42, 1.34, 0.01)
	var g := _glow(glow, pos + Vector3(0, 0, 0.065), Color("#1f3a4a"), 0.7, room)
	g.name = "ScreenGlow"
	_bx(Vector3(1.6, 0.34, 0.06), pos + Vector3(0, 0.96, -0.01), trim.darkened(0.3))   # title plate on top of the frame
	var head := _label(room, "ORDER BOARD", pos + Vector3(0, 0.97, 0.03), 0.0, 44, Color("#fbf1d9"), FONT_BOLD, 0.004)
	head.outline_size = 8
	head.outline_modulate = trim.darkened(0.45)
	var cols: Array = []
	for k in 2:
		# left-aligned Label3D text starts AT the label, so each column sits at its own left edge
		var l := _label(room, "", pos + Vector3(-1.13 + k * 1.15, 0.0, 0.075), 0.0, 30, Color("#e8f6ff"), FONT_SCREEN, 0.0034)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.width = 322.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cols.append(l)
	_screens[shop] = cols
	_fill_screen(shop)
	var sid := shop
	Interactable.make(room, room.position + Vector3(3.7, 1.2, -D * 0.5 + 1.2), 1.9,
		func(_p: Node) -> String: return "E: Use the order board (%s)" % String({"livestock": "animals, feed, selling", "diner": "menu, selling", "clothes": "change your look", "coffee": "menu"}.get(sid, "bulk orders, selling")),
		func(_p: Node) -> void: Events.open_shop.emit(sid), "Screen_" + shop)


func _fill_screen(shop: String) -> void:
	var cols: Array = _screens.get(shop, [])
	if cols.size() < 2:
		return
	var lines := _screen_text(shop).split("\n")
	var side := _screen_side(shop)
	var a := cols[0] as Label3D
	var b := cols[1] as Label3D
	if side != "":   # stock on the left, "we buy" / animals on the right
		a.font_size = 30
		a.width = 322.0
		a.text = "\n".join(lines)
		b.text = side
		return
	var one := lines.size() <= 7
	var half := lines.size() if one else int(ceil(lines.size() / 2.0))
	a.font_size = 36 if one and lines.size() <= 5 else 30
	a.width = 322.0 if not one else 660.0
	a.text = "\n".join(lines.slice(0, half))
	b.text = "" if one else "\n".join(lines.slice(half))


## Right-hand column of the order board: the animals this shop sells, or what it buys from you.
func _screen_side(shop: String) -> String:
	var def: Dictionary = Defs.SHOPS.get(shop, {})
	var out: Array = []
	if shop == "livestock":
		out.append("ANIMALS")
		var animals: Array = def.get("animals", [])
		for i in mini(animals.size(), 8):
			var id := String(animals[i])
			var row: Dictionary = Defs.ANIMALS.get(id, {})
			out.append("%s  %s" % [String(row.get("name", id.capitalize())), Defs.money(int(row.get("buy", 0)))])
		if animals.size() > 8:
			out.append("...and more")
		return "\n".join(out)
	if shop != "general" and shop != "market":
		return ""
	var buys: Array = def.get("buys", [])
	if buys.is_empty():
		return ""
	out.append("WE BUY")
	var fish := false
	for item in buys:
		var id := String(item)
		if id.begins_with("fish_"):
			fish = true
		elif out.size() < 8:
			out.append(Defs.item_name(id))
	if fish:
		out.append("Fresh fish")
	out.append("Sell: press E")
	return "\n".join(out)
## What the in-store screen shows: today's stock, or the Sheriff's wanted list at the diner.
func _screen_text(shop: String) -> String:
	if shop == "diner":
		var lines := ["PINE HOLLOW NEWS  %s" % Game.clock_text()]
		if Game.wanted.is_empty():
			lines.append("Sheriff: \"All quiet in town.\"")
		else:
			lines.append("WANTED by the Sheriff:")
			for peer in Game.wanted:
				var stars := int(Game.wanted[peer])
				lines.append("  %s - %d star%s" % [Net.player_name(int(peer)), stars, "" if stars == 1 else "s"])
		lines.append("Pinecrest Freight trucks deliver from 4:00.")
		lines.append("The kitchen buys eggs, milk, potatoes and fish.")
		return "\n".join(lines)
	if shop == "clothes":
		return "COZY THREADS\nBackpacks carry extra crates, food and fish.\nZ = put away / take out.\nMirror: change your look."
	var out: Array = ["TODAY'S STOCK"]
	for item in Defs.SHOPS[shop].get("sells", []):
		var left := Game.stock_left(shop, String(item))
		out.append("%s  %s" % [_short_name(String(item)), "SOLD OUT" if left <= 0 else "x%d" % left])
	if shop == "coffee":
		out.append("")
		out.append("Every sofa and chair is a real seat.")
	if shop == "livestock":
		out.append("")
		out.append("WE BUY")
		var buys: Array = Defs.SHOPS[shop].get("buys", [])
		for i in mini(buys.size(), 4):
			out.append(Defs.item_name(String(buys[i])))
		out.append("Buy / sell: press E")
	return "\n".join(out)


static func _short_name(item: String) -> String:
	return Defs.item_name(item).replace(" kit", "").replace(" (2 m)", "").replace("Winter wheat seeds", "Winter wheat").replace("Gingerbread cookie", "Gingerbread")


# ======================================================================== product displays
## One product on display: the packaging (or food) on every spot, one price tag, and E to take /
## put back. `spots` = [[pos (frame-local, on the surface), Vector2 area (x, depth), clear height]].
## Products disappear from the shelf as the stock sells (back rows first).
func _display(room: Node3D, xf: Transform3D, item: String, shop: String, spots: Array, tag_pos: Vector3, use_pos: Vector3, style: String = "pack", max_n: int = 24) -> void:
	var food: bool = Defs.ITEMS[item].kind == "food"
	var entries: Array = []   # [sort key, Transform3D]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(shop + item + str(tag_pos))
	var m: Mesh = Packaging.mesh(item) if style == "pack" else null
	var size := Vector3(0.3, 0.3, 0.3)
	var center := Vector3.ZERO
	var scale := 1.0
	if m:
		var ab := m.get_aabb()
		size = ab.size
		center = ab.get_center()
	elif style == "food":
		scale = 1.5
		var probe := Props.food_item(item, 3)
		var pb := Props.bounds(probe)
		probe.free()
		size = pb.size * scale
		center = pb.get_center() * scale
	for si in spots.size():
		var sp: Array = spots[si]
		var base: Vector3 = sp[0]
		var area: Vector2 = sp[1]
		var clear: float = sp[2]
		var gap := 0.03
		var nx := maxi(1, int((area.x + gap) / (size.x + gap)))
		var nz := maxi(1, int((area.y + gap) / (size.z + gap)))
		var ny := clampi(int(clear / (size.y + 0.004)), 1, 4 if size.y < 0.2 else 2)
		if style == "food":
			ny = 1
		var span_x := nx * size.x + (nx - 1) * gap
		for ly in ny:
			for rz in nz:
				for cx in nx:
					var p := base + Vector3(-span_x * 0.5 + size.x * 0.5 + cx * (size.x + gap), ly * (size.y + 0.003) + size.y * 0.5, area.y * 0.5 - size.z * 0.5 - rz * (size.z + gap))
					var b := Basis(Vector3.UP, rng.randf_range(-0.07, 0.07))
					if style == "food":
						b = Basis(Vector3.UP, rng.randf_range(-0.5, 0.5) + PI)
						p.y += 0.02
					entries.append([ly * 100 + rz * 10 + si, Transform3D(b.scaled(Vector3.ONE * scale), p - b * center), base.y])
	entries.sort_custom(func(a: Array, b2: Array) -> bool: return int(a[0]) < int(b2[0]))
	if entries.size() > max_n:
		entries.resize(max_n)
	var slot := {"shop": shop, "item": item, "n": entries.size()}
	if m:
		var xfs: Array = []
		for e in entries:
			xfs.append(xf * (e[1] as Transform3D))
		slot["vis"] = Packaging.multi_mesh(m, xfs, room)
	else:
		var nodes: Array = []
		for e in entries:
			var v := Props.food_item(item, 3) if food else Props.goods_crate(item)
			room.add_child(v)
			v.transform = xf * (e[1] as Transform3D)
			nodes.append(v)
			if style == "food":   # on a little plate
				var plate := CylinderMesh.new()
				plate.top_radius = 0.13
				plate.bottom_radius = 0.1
				plate.height = 0.02
				var pm := MeshInstance3D.new()
				pm.mesh = plate
				pm.material_override = Toon.mat(Color("#f7f3ea"), 0.0)
				room.add_child(pm)
				var o: Vector3 = (e[1] as Transform3D).origin
				pm.position = xf * Vector3(o.x, float(e[2]) + 0.01, o.z)
				nodes.append(pm)
		slot["vis"] = nodes
	# price tag: a cream card with a coloured edge
	var qty := Defs.steal_bundle(item, 999)
	var price := int(Defs.ITEMS[item].buy) * (1 if food else qty)
	var nm := _short_name(item)
	var txt := "%s\n%s%s" % [nm, "" if food or qty == 1 else "%d for " % qty, Defs.money(price)]
	var tw := 0.46
	_bx(Vector3(tw, 0.15, 0.012), tag_pos, PAPER, xf)
	_bx(Vector3(tw, 0.025, 0.014), tag_pos + Vector3(0, 0.063, 0.001), Color("#b0453a"), xf)
	var fs := clampi(int(tw * 0.92 / (0.0021 * 0.56 * maxf(8.0, float(nm.length())))), 18, 30)
	var tag := Label3D.new()
	tag.text = txt
	tag.font_size = fs
	tag.pixel_size = 0.0021
	tag.modulate = INK
	tag.outline_size = 0
	tag.double_sided = false
	tag.line_spacing = -6.0
	tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(FONT_BOLD):
		tag.font = load(FONT_BOLD)
	tag.transform = xf * Transform3D(Basis(), tag_pos + Vector3(0, -0.01, 0.009))
	room.add_child(tag)
	slot["tag"] = tag
	slot["tag_text"] = txt
	_slots.append(slot)
	var sid := shop
	var it := item
	Interactable.make(room, room.to_global(xf * use_pos), 1.25,
		func(p: Node) -> String:
			var held := String(p.carrying)
			if held != "":
				if (held.begins_with("goods:%s:" % it) or held.begins_with("food:%s:" % it)) and _owes_for(sid, it):
					return "E: Put the %s back" % Defs.item_name(it).to_lower()
				return ""
			if Game.stock_left(sid, it) <= 0:
				return "%s - sold out (fresh stock at 4:00)" % Defs.item_name(it)
			return "E: Take %s%s (%s, pay at the till)" % [Defs.item_name(it).to_lower(), "" if food or qty == 1 else " x%d" % qty, Defs.money(price)],
		func(p: Node) -> void:
			if String(p.carrying) == "":
				Game.request("shelf_take", [sid, it])
			else:
				Game.request("shelf_return", [sid, it]), "Shelf_%s_%s_%d" % [shop, item, _slots.size()])


## Is there an unpaid one of these from this shop on my tab? (only those can go back on the shelf)
func _owes_for(shop: String, item: String) -> bool:
	for e in Game.unpaid.get(Net.my_id(), []):
		if e.shop == shop and e.item == item:
			return true
	return false


## Shelves empty out as the stock sells; the tag says SOLD OUT.
func _refresh_slots() -> void:
	for s in _slots:
		var left := Game.stock_left(String(s.shop), String(s.item))
		var full := maxi(1, Defs.stock_size(String(s.item)))
		var n := int(s.n)
		var k := 0 if left <= 0 else clampi(int(ceil(float(n) * float(left) / float(full))), 1, n)
		var vis: Variant = s.vis
		if vis is MultiMeshInstance3D:
			(vis as MultiMeshInstance3D).multimesh.visible_instance_count = k
		elif vis is Array:
			var per := (vis as Array).size() / maxi(1, n)
			for i in (vis as Array).size():
				((vis as Array)[i] as Node3D).visible = i / maxi(1, per) < k
		var tag := s.tag as Label3D
		if left <= 0:
			tag.text = "SOLD OUT\nback at 4:00"
			tag.modulate = Color("#a8322a")
		else:
			tag.text = String(s.tag_text)
			tag.modulate = INK


## A wall shelf unit (3 boards) in frame `xf` (origin on the floor at the back panel, +Z = toward
## the shopper), with one product per column. Returns nothing; products go through _display.
func _shelf_unit(room: Node3D, xf: Transform3D, width: float, wood: Color, items: Array, shop: String, metal: bool = false) -> void:
	var dep := 0.56
	var side := wood.darkened(0.18)
	var board := wood.lightened(0.12) if not metal else Color("#c9ced3")
	_bx(Vector3(width, 2.1, 0.03), Vector3(0, 1.05, 0.015), wood.darkened(0.3) if not metal else Color("#8a939c"), xf)
	for sx in [-0.5, 0.5]:
		_bx(Vector3(0.06, 2.12, dep), Vector3(sx * (width - 0.06), 1.06, dep * 0.5), side, xf)
	_bx(Vector3(width + 0.06, 0.06, dep + 0.04), Vector3(0, 2.12, dep * 0.5), side, xf)       # top cap
	_bx(Vector3(width, 0.12, 0.04), Vector3(0, 0.06, dep - 0.02), side.darkened(0.2), xf)       # plinth
	var ys := [0.12, 0.78, 1.44]
	for y in ys:
		_bx(Vector3(width - 0.12, 0.04, dep - 0.02), Vector3(0, y - 0.02, dep * 0.5), board, xf)
		_bx(Vector3(width - 0.12, 0.05, 0.02), Vector3(0, y - 0.015, dep - 0.005), board.darkened(0.12), xf)   # lip
	Props.collider_box(Vector3(width, 2.1, dep), xf * Transform3D(Basis(), Vector3(0, 1.05, dep * 0.5)), room)
	var cols := items.size()
	var cw := (width - 0.12) / float(cols)
	for c in cols:
		var x := -(width - 0.12) * 0.5 + cw * (c + 0.5)
		var spots: Array = []
		for y in ys:
			spots.append([Vector3(x, y, dep * 0.5), Vector2(cw - 0.08, dep - 0.06), 0.6])
		if c > 0:   # divider
			_bx(Vector3(0.02, 1.95, dep - 0.04), Vector3(x - cw * 0.5, 1.0, dep * 0.5), side.lightened(0.05), xf)
		_display(room, xf, String(items[c]), shop, spots, Vector3(x, 0.78 - 0.1, dep + 0.008), Vector3(x, 1.0, dep + 0.55))


## Frames for the two shelf units on each side wall (+Z of the frame points into the room).
func _wall_frames() -> Array:
	var out: Array = []
	for zc in [-1.4, 2.0]:
		out.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5 + 0.09, 0, zc)))
	for zc in [-1.4, 2.0]:
		out.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(W * 0.5 - 0.09, 0, zc)))
	return out


func _cyl(r: float, h: float, col: Color, pos: Vector3, room: Node3D, r2: float = -1.0, seg: int = 16) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r if r2 < 0.0 else r2
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = Toon.mat(col, 0.0)
	mi.position = pos
	room.add_child(mi)
	return mi


# ======================================================================== Holly's General & Seed
func _general(room: Node3D, st: Dictionary) -> void:
	var wood := Color("#9a6a40")
	var fr := _wall_frames()
	var cols := [["seed_carrot", "seed_potato"], ["seed_cabbage", "seed_wheat"], ["seed_xmas_tree", "seed_carrot"], ["seed_potato", "seed_cabbage"]]
	for u in 4:
		_shelf_unit(room, fr[u], 3.0, wood, cols[u], "general")
	# posters above the shelves
	_poster(room, "seed_carrot", Vector3(-W * 0.5 + 0.03, 3.0, -1.4), PI * 0.5, 0.95, Color("#5a3b22"))
	_poster(room, "seed_cabbage", Vector3(-W * 0.5 + 0.03, 3.0, 2.0), PI * 0.5, 0.95, Color("#5a3b22"))
	_poster(room, "seed_xmas_tree", Vector3(W * 0.5 - 0.03, 3.0, -1.4), -PI * 0.5, 0.95, Color("#5a3b22"))
	_poster(room, "seed_wheat", Vector3(W * 0.5 - 0.03, 3.0, 2.0), -PI * 0.5, 0.95, Color("#5a3b22"))
	# seed-packet spinner rack by the counter
	_packet_rack(room, Vector3(1.9, 0, -2.2))
	# pot-belly stove in the back-left corner (warm glow), with its pipe to the ceiling
	_stove(room, Vector3(-5.9, 0, -4.9))
	# tools for sale on the back wall
	for i in 3:
		var t := _model("res://assets/models/items/%s.glb" % ["hoe", "snow_shovel", "axe"][i], 1.0, Vector3(-5.0 + i * 0.45, 1.25, -D * 0.5 + 0.12), room)
		if t:
			t.rotation = Vector3(0, 0, 0.12 - i * 0.1)
	_bx(Vector3(1.6, 0.08, 0.05), Vector3(-4.55, 2.35, -D * 0.5 + 0.06), wood.darkened(0.2))
	# barrels + flour sacks by the front-left window
	for i in 3:
		_model(MH + "barrel.glb", 4.4, Vector3(-6.2 + (i % 2) * 0.95, 0, 4.4 + (i / 2) * 0.95), room, i * 0.7)
	for i in 3:
		_model(MH + "sack.glb", 4.0, Vector3(-4.9 + i * 0.32, 0, 5.1), room, i * 0.6 - 0.3)
	Props.collider_box(Vector3(2.0, 1.0, 1.9), Transform3D(Basis(), Vector3(-5.7, 0.5, 4.85)), room)
	# brass scale on the counter + a jar of candy canes
	var cz := -D * 0.5 + 2.2
	_shop_cat(room, Vector3(0.36, 1.07, cz + 0.02), 0.25)
	_bx(Vector3(0.36, 0.06, 0.22), Vector3(-2.7, 1.1, cz), Color("#b88a3a"))
	_bx(Vector3(0.04, 0.3, 0.04), Vector3(-2.7, 1.28, cz), Color("#b88a3a"))
	_bx(Vector3(0.5, 0.025, 0.025), Vector3(-2.7, 1.43, cz), Color("#b88a3a"))
	for sx in [-0.22, 0.22]:
		_cyl(0.1, 0.03, Color("#d9b04a"), Vector3(-2.7 + sx, 1.3, cz), room, 0.07)
		_bx(Vector3(0.006, 0.12, 0.006), Vector3(-2.7 + sx, 1.37, cz), Color("#8a6a2a"))
	_cyl(0.07, 0.2, Color("#dfeef2"), Vector3(-3.5, 1.17, cz + 0.15), room)
	for k in 4:
		var cc := _model(HB + "candycane_small.glb", 0.32, Vector3(-3.5 + (k - 1.5) * 0.03, 1.3, cz + 0.15), room, k * 1.4)
		if cc:
			cc.rotation.z = (k - 1.5) * 0.12
	# jars on the shelf above the cabinet
	var jar_cols := [Color("#c4513a"), Color("#e8c25a"), Color("#7fae5b"), Color("#a7774a"), Color("#e07b2e"), Color("#7fae5b")]
	for i in jar_cols.size():
		var jx := -3.2 + i * 0.62
		_cyl(0.1, 0.18, (jar_cols[i] as Color), Vector3(jx, 2.27, -D * 0.5 + 0.17), room)
		_cyl(0.105, 0.04, Color("#b88a3a"), Vector3(jx, 2.38, -D * 0.5 + 0.17), room)
	# potted pine saplings on a little stand in the middle ("NEW!")
	_solid(Vector3(1.6, 0.5, 0.7), Vector3(1.8, 0.25, 1.4), wood.darkened(0.1), room)
	_bx(Vector3(1.7, 0.05, 0.8), Vector3(1.8, 0.52, 1.4), wood.lightened(0.1))
	for i in 3:
		_cyl(0.16, 0.22, Color("#b5683a"), Vector3(1.3 + i * 0.5, 0.65, 1.4), room, 0.12)
		_model("res://assets/models/crops/xmas_tree_1.glb", 0.55, Vector3(1.3 + i * 0.5, 0.74, 1.4), room, i * 1.1)
	_label(room, "Grow your own Christmas tree!", Vector3(1.8, 0.3, 1.76), 0.0, 40, INK, FONT_HAND, 0.0024)
	_bx(Vector3(1.5, 0.16, 0.01), Vector3(1.8, 0.3, 1.752), PAPER)


func _packet_rack(room: Node3D, at: Vector3) -> void:
	_bx(Vector3(0.05, 1.7, 0.05), at + Vector3(0, 0.85, 0), Color("#5a5f66"))
	_bx(Vector3(0.6, 0.04, 0.6), at + Vector3(0, 0.02, 0), Color("#5a5f66"))
	_bx(Vector3(0.36, 0.14, 0.36), at + Vector3(0, 1.82, 0), Color("#3d6647"))
	var crops := ["carrot", "potato", "cabbage", "wheat", "xmas_tree"]
	var per: Dictionary = {}
	for f in 4:
		var yaw := f * PI * 0.5 + 0.4
		var fb := Basis(Vector3.UP, yaw)
		_bx(Vector3(0.5, 1.1, 0.02), at + fb * Vector3(0, 1.05, 0.06), Color("#8a939c"), Transform3D(), yaw)
		for row in 4:
			for col in 3:
				var crop: String = crops[(f * 7 + row * 3 + col) % crops.size()]
				var p := at + fb * Vector3(-0.15 + col * 0.15, 0.62 + row * 0.27, 0.085)
				if not per.has(crop):
					per[crop] = []
				(per[crop] as Array).append(Transform3D(fb * Basis(Vector3.RIGHT, -0.08), p))
	for crop in per:
		Packaging.multi_mesh(Packaging.shape_mesh("seed_packet", "packet_" + crop), per[crop], room)
	Props.collider_box(Vector3(0.6, 1.8, 0.6), Transform3D(Basis(), at + Vector3(0, 0.9, 0)), room)
	_label(room, "HOLLOW CREEK\nSEEDS", at + Vector3(0, 1.82, 0.185), 0.0, 36, Color("#fbf1d9"), FONT_BOLD, 0.0012).line_spacing = -8.0


func _stove(room: Node3D, at: Vector3) -> void:
	var iron := Color("#2f2d2c")
	_cyl(0.42, 0.85, iron, at + Vector3(0, 0.55, 0), room, 0.36, 18)
	_cyl(0.46, 0.08, iron.lightened(0.1), at + Vector3(0, 1.0, 0), room, -1.0, 18)
	_cyl(0.3, 0.12, iron, at + Vector3(0, 1.1, 0), room, 0.4, 18)
	_cyl(0.09, H - 1.15, iron.lightened(0.05), at + Vector3(0, 1.15 + (H - 1.15) * 0.5, 0), room, -1.0, 10)
	for a in 3:
		var ang := a * TAU / 3.0
		_bx(Vector3(0.06, 0.18, 0.06), at + Vector3(cos(ang) * 0.3, 0.09, sin(ang) * 0.3), iron)
	var fire := BoxMesh.new()
	fire.size = Vector3(0.26, 0.16, 0.02)
	var fm := _glow(fire, at + Vector3(0.18, 0.55, 0.35), Color("#ff9a3c"), 3.5, room)
	fm.rotation.y = 0.48
	_bx(Vector3(1.2, 0.04, 1.2), at + Vector3(0, 0.02, 0), Color("#7a4a35"))   # hearth plate
	Props.collider_box(Vector3(1.0, 1.2, 1.0), Transform3D(Basis(), at + Vector3(0, 0.6, 0)), room)
	var l := OmniLight3D.new()
	l.omni_range = 3.2
	l.light_energy = 0.9
	l.light_color = Color("#ff9a4a")
	l.position = at + Vector3(0.5, 0.7, 0.6)
	room.add_child(l)
	# a little stack of firewood
	for i in 4:
		var wood_log := _cyl(0.07, 0.55, Color("#7a5236"), at + Vector3(0.9, 0.08 + (i / 2) * 0.13, 0.25 + (i % 2) * 0.15 + (i / 2) * 0.07), room, -1.0, 8)
		wood_log.rotation.x = PI * 0.5


# ======================================================================== Bramble Livestock & Feed
func _livestock(room: Node3D, st: Dictionary) -> void:
	var wood := Color("#8a6a45")
	var fr := _wall_frames()
	for u in 2:
		_shelf_unit(room, fr[u], 3.0, wood, ["feed", "feed"], "livestock")
	_poster(room, "feed", Vector3(-W * 0.5 + 0.03, 3.0, -1.4), PI * 0.5, 1.0, Color("#5a3b22"))
	_poster(room, "feed", Vector3(-W * 0.5 + 0.03, 3.0, 2.0), PI * 0.5, 1.0, Color("#5a3b22"))
	# pallet of feed bags in the middle (also a place to take feed from)
	var pal := Transform3D(Basis(Vector3.UP, 0.15), Vector3(1.6, 0, 0.9))
	_model(RB + "Pallet_Wood.glb", 0.72, pal.origin, room, 0.15)
	_display(room, pal, "feed", "livestock", [[Vector3(0, 0.22, 0), Vector2(1.0, 1.0), 0.75]], Vector3(0, 0.15, 0.56), Vector3(0, 0.8, 1.2), "pack", 30)
	Props.collider_box(Vector3(1.15, 0.9, 1.15), pal * Transform3D(Basis(), Vector3(0, 0.45, 0)), room)
	# tack wall on the right: rail with pegs, saddles on stands, rope coils, horseshoes, halters
	var rx := W * 0.5 - 0.09
	_bx(Vector3(0.06, 0.16, 6.0), Vector3(rx, 1.9, 0.5), wood.darkened(0.2))
	for i in 7:
		var z := -2.4 + i * 0.95
		_bx(Vector3(0.22, 0.05, 0.05), Vector3(rx - 0.11, 1.86, z), Color("#3b2a20"))
		if i % 3 == 0:
			var tor := TorusMesh.new()
			tor.inner_radius = 0.16
			tor.outer_radius = 0.2
			tor.rings = 16
			tor.ring_segments = 6
			var coil := MeshInstance3D.new()
			coil.mesh = tor
			coil.material_override = Toon.mat(Color("#c9a66b"), 0.0)
			coil.position = Vector3(rx - 0.12, 1.62, z)
			coil.rotation.z = PI * 0.5
			room.add_child(coil)
		elif i % 3 == 1:
			for h in 3:   # horseshoes
				var hs := TorusMesh.new()
				hs.inner_radius = 0.045
				hs.outer_radius = 0.065
				hs.rings = 12
				hs.ring_segments = 4
				var hm := MeshInstance3D.new()
				hm.mesh = hs
				hm.material_override = Toon.mat(Color("#8a939c"), 0.0)
				hm.position = Vector3(rx - 0.08, 1.7 - h * 0.14, z)
				hm.rotation.z = PI * 0.5
				room.add_child(hm)
		else:   # halter: two leather straps
			_bx(Vector3(0.03, 0.45, 0.05), Vector3(rx - 0.1, 1.6, z - 0.07), Color("#7a3f2a"), Transform3D(), 0.0, Vector3(0.2, 0, 0))
			_bx(Vector3(0.03, 0.45, 0.05), Vector3(rx - 0.1, 1.6, z + 0.07), Color("#7a3f2a"), Transform3D(), 0.0, Vector3(-0.2, 0, 0))
	for k in 2:
		_saddle(room, Vector3(W * 0.5 - 1.0, 0, -1.6 + k * 2.2))
	_bx(Vector3(0.05, 0.5, 2.4), Vector3(rx - 0.005, 2.35, 0.5), Color("#5d4a2e"))
	_bx(Vector3(0.05, 0.4, 2.3), Vector3(rx - 0.012, 2.35, 0.5), Color("#3f5a34"))
	var tl := _label(room, "TACK & HARNESS", Vector3(rx - 0.045, 2.35, 0.5), -PI * 0.5, 54, Color("#fbf1d9"), FONT_BOLD, 0.004)
	tl.outline_size = 8
	tl.outline_modulate = Color("#2c3d24")
	# behind the counter: salt-lick blocks, tins and feed scoops on the shelf
	for i in 5:
		_bx(Vector3(0.22, 0.2, 0.2), Vector3(-3.3 + i * 0.3, 2.275, -D * 0.5 + 0.17), [Color("#e8e2d2"), Color("#b0453a"), Color("#8fa8c2")][i % 3])
		_bx(Vector3(0.16, 0.08, 0.004), Vector3(-3.3 + i * 0.3, 2.28, -D * 0.5 + 0.272), PAPER)
	for i in 4:
		_model("res://assets/models/items/feed_bucket.glb", 0.72, Vector3(-1.4 + i * 0.5, 2.175, -D * 0.5 + 0.17), room, i * 0.9)
	# hay bales front-left, water trough + feed buckets back-left, wheelbarrow
	for i in 3:
		_model("res://assets/models/props/hay_bale.glb", 1.0, Vector3(-5.9 + (i % 2) * 1.05, (i / 2) * 0.54, 4.9 - (i / 2) * 0.0), room, 0.0)
	Props.collider_box(Vector3(2.1, 1.08, 0.6), Transform3D(Basis(), Vector3(-5.4, 0.54, 4.9)), room)
	_model("res://assets/models/props/water_trough.glb", 1.0, Vector3(-5.6, 0, -4.9), room, 0.0)
	Props.collider_box(Vector3(1.6, 0.5, 0.8), Transform3D(Basis(), Vector3(-5.6, 0.25, -4.9)), room)
	for i in 2:
		_model("res://assets/models/items/feed_bucket.glb", 1.3, Vector3(-4.4 + i * 0.4, 0, -4.7), room, i)
	_model(MH + "wheelbarrow.glb", 2.8, Vector3(3.6, 0, 3.6), room, 2.2)
	Props.collider_box(Vector3(1.4, 0.7, 0.9), Transform3D(Basis(Vector3.UP, 2.2), Vector3(3.6, 0.35, 3.6)), room)
	# oat barrels in the back-right corner, spare grain sacks by the hay
	_model(MH + "barrel.glb", 4.4, Vector3(6.3, 0, -5.35), room, 0.3)
	_model(MH + "barrel.glb", 4.4, Vector3(6.35, 0, -4.38), room, 1.4)
	Props.collider_box(Vector3(1.0, 0.95, 2.0), Transform3D(Basis(), Vector3(6.3, 0.475, -4.87)), room)
	_model(MH + "sack.glb", 4.0, Vector3(-6.25, 0, 3.95), room, 0.2)
	_model(MH + "sack.glb", 4.0, Vector3(-5.72, 0, 4.0), room, -0.15)
	_model(MH + "sack.glb", 4.0, Vector3(-5.98, 0.25, 3.97), room, 1.5)
	# chalk A-frame by the rug: the animals are sold at the order board
	var af := Transform3D(Basis(Vector3.UP, 0.8), Vector3(-3.05, 0, 3.0))
	for sg in [-1.0, 1.0]:
		_bx(Vector3(0.72, 1.05, 0.03), Vector3(0, 0.5, -0.16 * sg), Color("#8a6a45"), af, 0.0, Vector3(0.3 * sg, 0, 0))
	var fn := Vector3(0, sin(0.3), cos(0.3))      # the front board's normal
	var fu := Vector3(0, cos(0.3), -sin(0.3))     # "up" along the front board
	_bx(Vector3(0.6, 0.88, 0.012), Vector3(0, 0.51, 0.16) + fn * 0.018, Color("#2c3530"), af, 0.0, Vector3(-0.3, 0, 0))
	var a1 := _label(room, "ANIMALS\nFOR SALE", Vector3.ZERO, 0.0, 60, Color("#f6d98a"), FONT_HAND, 0.002)
	a1.line_spacing = -10.0
	a1.transform = af * Transform3D(Basis.from_euler(Vector3(-0.3, 0, 0)), Vector3(0, 0.51, 0.16) + fn * 0.03 + fu * 0.17)
	var a2 := _label(room, "from chicks to cows\nsee the order board", Vector3.ZERO, 0.0, 32, Color("#f3efe4"), FONT_HAND, 0.002)
	a2.transform = af * Transform3D(Basis.from_euler(Vector3(-0.3, 0, 0)), Vector3(0, 0.51, 0.16) + fn * 0.03 - fu * 0.2)
	Props.collider_box(Vector3(0.75, 1.0, 0.7), af * Transform3D(Basis(), Vector3(0, 0.5, 0)), room)


func _saddle(room: Node3D, at: Vector3) -> void:
	var w := Color("#6b4a2e")
	# sawhorse stand
	for sx in [-0.35, 0.35]:
		_bx(Vector3(0.06, 0.95, 0.06), at + Vector3(0, 0.45, sx), w, Transform3D(), 0.0, Vector3(0.18 * signf(sx), 0, 0))
		_bx(Vector3(0.5, 0.06, 0.06), at + Vector3(0, 0.12, sx), w)
	_bx(Vector3(0.12, 0.08, 0.9), at + Vector3(0, 0.92, 0), w)
	# saddle: seat, skirts, horn, stirrups
	var leather := Color("#9a5a32")
	var seat := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.2
	cap.height = 0.62
	seat.mesh = cap
	seat.material_override = Toon.mat(leather, 0.0)
	seat.rotation.x = PI * 0.5
	seat.scale = Vector3(1.15, 1.0, 0.45)
	seat.position = at + Vector3(0, 1.02, 0)
	room.add_child(seat)
	for sx in [-1.0, 1.0]:
		_bx(Vector3(0.03, 0.42, 0.5), at + Vector3(sx * 0.2, 0.84, 0), leather.darkened(0.12), Transform3D(), 0.0, Vector3(0, 0, sx * 0.25))
		_bx(Vector3(0.02, 0.32, 0.04), at + Vector3(sx * 0.27, 0.62, 0.04), Color("#3b2a20"))
		_bx(Vector3(0.1, 0.03, 0.08), at + Vector3(sx * 0.27, 0.45, 0.04), Color("#8a939c"))
	_cyl(0.035, 0.14, leather.darkened(0.2), at + Vector3(0, 1.17, -0.24), room)
	_cyl(0.06, 0.03, leather.darkened(0.2), at + Vector3(0, 1.25, -0.24), room)
	Props.collider_box(Vector3(0.6, 1.1, 0.9), Transform3D(Basis(), at + Vector3(0, 0.55, 0)), room)


# ======================================================================== Nailed It Hardware
func _hardware(room: Node3D, st: Dictionary) -> void:
	var fr := _wall_frames()
	var kits: Array = Defs.SHOPS.hardware.sells.duplicate()
	while kits.size() < 12:
		kits.append(kits[0])
	for u in 4:
		_shelf_unit(room, fr[u], 3.0, Color("#56677c"), kits.slice(u * 3, u * 3 + 3), "hardware", true)
	_poster(room, "kit_snowman", Vector3(-W * 0.5 + 0.03, 3.0, -1.4), PI * 0.5, 1.0, Color("#2c3c5e"))
	_poster(room, "kit_lantern", Vector3(-W * 0.5 + 0.03, 3.0, 2.0), PI * 0.5, 1.0, Color("#2c3c5e"))
	_poster(room, "kit_reindeer", Vector3(W * 0.5 - 0.03, 3.0, -1.4), -PI * 0.5, 1.0, Color("#2c3c5e"))
	_poster(room, "kit_coop", Vector3(W * 0.5 - 0.03, 3.0, 2.0), -PI * 0.5, 1.0, Color("#2c3c5e"))
	# pegboard on the back wall (left of the counter sign) with tools
	var pb := Vector3(-5.35, 1.75, -D * 0.5 + 0.03)
	_bx(Vector3(2.6, 1.5, 0.03), pb, Color("#c9a66b"))
	for i in 12:
		for k in 7:
			_bx(Vector3(0.025, 0.025, 0.006), pb + Vector3(-1.2 + i * 0.218, -0.66 + k * 0.22, 0.016), Color("#6b5638"))
	var tool_cols := [Color("#c4513a"), Color("#3f6b8a"), Color("#d9a54a"), Color("#3f7a4f")]
	for i in 6:   # hammers + wrenches + saws, all simple shapes
		var x := pb.x - 1.05 + i * 0.42
		var c: Color = tool_cols[i % tool_cols.size()]
		if i % 3 == 0:   # hammer
			_bx(Vector3(0.04, 0.34, 0.03), Vector3(x, pb.y + 0.15, pb.z + 0.04), Color("#a8794a"))
			_bx(Vector3(0.16, 0.06, 0.05), Vector3(x, pb.y + 0.34, pb.z + 0.045), Color("#5a5f66"))
			_bx(Vector3(0.05, 0.1, 0.035), Vector3(x, pb.y + 0.02, pb.z + 0.045), c)
		elif i % 3 == 1:   # saw
			_bx(Vector3(0.14, 0.4, 0.008), Vector3(x, pb.y + 0.05, pb.z + 0.03), Color("#c9ced3"))
			_bx(Vector3(0.1, 0.14, 0.04), Vector3(x, pb.y + 0.3, pb.z + 0.04), c)
		else:   # wrench
			_bx(Vector3(0.04, 0.32, 0.015), Vector3(x, pb.y + 0.1, pb.z + 0.035), Color("#8a939c"))
			_bx(Vector3(0.1, 0.06, 0.02), Vector3(x, pb.y + 0.28, pb.z + 0.035), Color("#8a939c"))
		_bx(Vector3(0.02, 0.02, 0.06), Vector3(x, pb.y + 0.42, pb.z + 0.04), Color("#3b3f46"))
	# paint can pyramid on a low pallet in the middle
	var cans := ["red", "green", "cream", "blue"]
	var per: Dictionary = {}
	var pal := Vector3(1.6, 0, 1.2)
	_model(RB + "Pallet_Wood.glb", 0.72, pal, room, 0.0)
	var pm := Packaging.shape_mesh("paint_can", "paint_red")
	var ps := pm.get_aabb().size if pm else Vector3(0.19, 0.19, 0.18)
	for layer in 3:
		var n := 4 - layer
		for i in n:
			for k in n:
				var c: String = cans[(i + k + layer) % 4]
				if not per.has(c):
					per[c] = []
				var p := pal + Vector3((i - (n - 1) * 0.5) * (ps.x + 0.01), 0.22 + ps.y * 0.5 + layer * (ps.y + 0.004), (k - (n - 1) * 0.5) * (ps.z + 0.01))
				(per[c] as Array).append(Transform3D(Basis(Vector3.UP, (i * 3 + k) * 0.7), p))
	for c in per:
		Packaging.multi_mesh(Packaging.shape_mesh("paint_can", "paint_" + c, {"paint": Color(String({"red": "#b23a2e", "green": "#3f7a4f", "cream": "#efe3c4", "blue": "#3f6290"}[c]))}), per[c], room)
	Props.collider_box(Vector3(1.15, 0.9, 1.15), Transform3D(Basis(), pal + Vector3(0, 0.45, 0)), room)
	_bx(Vector3(1.2, 0.32, 0.02), pal + Vector3(0, 0.3, 0.6), PAPER)
	_bx(Vector3(1.2, 0.04, 0.022), pal + Vector3(0, 0.44, 0.6), Color("#b23a2e"))
	_label(room, "BARNSTAR PAINTS\nany colour, as long as it's festive", pal + Vector3(0, 0.275, 0.612), 0.0, 36, INK, FONT_HAND, 0.0019).line_spacing = -6.0
	# behind the counter: paint tins and boxes of nails on the shelf
	var tins: Array = []
	for i in 6:
		tins.append(Transform3D(Basis(Vector3.UP, i * 0.9), Vector3(-3.3 + i * 0.27, 2.176 + ps.y * 0.5, -D * 0.5 + 0.17)))
	Packaging.multi_mesh(Packaging.shape_mesh("paint_can", "paint_green", {"paint": Color("#3f7a4f")}), tins, room)
	for i in 6:
		var bh := 0.13 + (i % 2) * 0.05
		_bx(Vector3(0.2, bh, 0.16), Vector3(-1.45 + i * 0.3, 2.176 + bh * 0.5, -D * 0.5 + 0.17), [Color("#d9a54a"), Color("#c4513a"), Color("#3f6b8a")][i % 3])
		_bx(Vector3(0.12, 0.05, 0.004), Vector3(-1.45 + i * 0.3, 2.176 + bh * 0.5, -D * 0.5 + 0.252), PAPER)
	# lumber stack + a ladder by the front-left window
	_model(RB + "Wood_Planks_Stack_Large.glb", 0.75, Vector3(-5.6, 0, 4.6), room, 0.0)
	Props.collider_box(Vector3(1.3, 0.95, 1.25), Transform3D(Basis(), Vector3(-5.6, 0.47, 4.6)), room)
	for sx in [-0.22, 0.22]:
		_bx(Vector3(0.05, 2.4, 0.06), Vector3(-4.3 + sx, 1.15, 5.65), Color("#c9a66b"), Transform3D(), 0.0, Vector3(-0.18, 0, 0))
	for r in 6:
		_bx(Vector3(0.44, 0.04, 0.04), Vector3(-4.3, 0.3 + r * 0.36, 5.75 - r * 0.065), Color("#c9a66b"))
	# showroom samples: a fence section and a snowman, with a sign
	_model("res://assets/models/props/fence_wood.glb", 0.9, Vector3(-1.6, 0, 1.6), room, 0.0)
	_model("res://assets/models/props/snowman_cartoon.glb", 0.9, Vector3(-0.2, 0, 1.4), room, 0.3)
	_bx(Vector3(0.06, 1.4, 0.03), Vector3(-1.6, 0.7, 1.632), Color("#6b4a2e"))   # sign post
	_bx(Vector3(0.34, 0.04, 0.22), Vector3(-1.6, 0.02, 1.66), Color("#6b4a2e"))
	_bx(Vector3(0.96, 0.36, 0.016), Vector3(-1.6, 1.25, 1.648), Color("#b23a2e"))
	_bx(Vector3(0.9, 0.3, 0.02), Vector3(-1.6, 1.25, 1.65), PAPER)
	_label(room, "Build it yourself!\nKits on the shelves", Vector3(-1.6, 1.25, 1.665), 0.0, 26, INK, FONT_HAND, 0.0032)
	Props.collider_box(Vector3(2.0, 1.1, 0.3), Transform3D(Basis(), Vector3(-1.6, 0.55, 1.6)), room)


# ======================================================================== Jingle Diner
func _diner(room: Node3D, st: Dictionary) -> void:
	var red := Color("#b0453a")
	var chrome := Color("#c9ced3")
	# glass food case along the left wall: cocoa, burgers, pie
	var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5 + 0.09, 0, 0.3))
	_bx(Vector3(4.2, 0.95, 0.75), Vector3(0, 0.475, 0.375), red, xf)
	_bx(Vector3(4.3, 0.05, 0.85), Vector3(0, 0.975, 0.4), Color("#f0ece4"), xf)
	for i in 5:
		_bx(Vector3(0.04, 0.45, 0.04), Vector3(-2.1 + i * 1.05, 1.22, 0.74), chrome, xf)
	_bx(Vector3(4.3, 0.04, 0.8), Vector3(0, 1.45, 0.4), chrome, xf)
	Props.collider_box(Vector3(4.3, 1.5, 0.85), xf * Transform3D(Basis(), Vector3(0, 0.75, 0.4)), room)
	var foods := ["cocoa", "burger", "pie"]
	for i in 3:
		var x := -1.4 + i * 1.4
		_display(room, xf, foods[i], "diner", [[Vector3(x, 1.0, 0.4), Vector2(1.2, 0.6), 0.4]], Vector3(x, 0.8, 0.765), Vector3(x, 1.0, 1.3), "food", 6)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.85, 0.93, 1.0, 0.03)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_quad(room, Vector2(4.2, 0.45), xf * Transform3D(Basis(), Vector3(0, 1.22, 0.76)), glass)
	_bx(Vector3(0.05, 0.5, 2.5), Vector3(-W * 0.5 + 0.035, 2.15, 0.3), red.darkened(0.25))
	_bx(Vector3(0.05, 0.4, 2.4), Vector3(-W * 0.5 + 0.045, 2.15, 0.3), red)
	_label(room, "FRESH TODAY", Vector3(-W * 0.5 + 0.075, 2.15, 0.3), PI * 0.5, 64, Color("#fbf1d9"), FONT_BOLD, 0.004)
	# counter stools in front of the till counter
	var cz := -D * 0.5 + 2.2
	for i in 4:
		var sx := -3.2 + i * 1.0
		_cyl(0.05, 0.6, chrome, Vector3(sx, 0.3, cz + 0.95), room)
		_cyl(0.2, 0.1, red, Vector3(sx, 0.65, cz + 0.95), room)
		_cyl(0.18, 0.03, chrome, Vector3(sx, 0.015, cz + 0.95), room)
	# booths along the right wall
	for k in 2:
		var bz := -1.6 + k * 2.6
		for side in [-1.0, 1.0]:
			_solid(Vector3(1.7, 0.45, 0.55), Vector3(W * 0.5 - 1.0, 0.225, bz + side * 0.8), red.darkened(0.1), room)
			_bx(Vector3(1.7, 0.9, 0.16), Vector3(W * 0.5 - 1.0, 0.75, bz + side * 1.05), red, Transform3D())
			_bx(Vector3(1.65, 0.08, 0.5), Vector3(W * 0.5 - 1.0, 0.49, bz + side * 0.78), red.lightened(0.15))
		_solid(Vector3(1.5, 0.05, 0.8), Vector3(W * 0.5 - 1.0, 0.76, bz), Color("#f0ece4"), room)
		_bx(Vector3(1.52, 0.03, 0.82), Vector3(W * 0.5 - 1.0, 0.735, bz), chrome)
		_bx(Vector3(0.1, 0.72, 0.1), Vector3(W * 0.5 - 1.0, 0.37, bz), chrome)
		_model(HB + "hot_chocolate.glb", 0.28, Vector3(W * 0.5 - 1.3, 0.785, bz - 0.1), room, 0.4)
		_model(TT + "pie_cherry.glb", 0.22, Vector3(W * 0.5 - 0.7, 0.785, bz + 0.15), room, 0.0)
		_cyl(0.035, 0.12, Color("#c4513a"), Vector3(W * 0.5 - 0.5, 0.84, bz - 0.2), room)   # ketchup
		_cyl(0.035, 0.12, Color("#e8c25a"), Vector3(W * 0.5 - 0.42, 0.84, bz - 0.2), room)  # mustard
	# pie + cake stands on the counter
	for i in 2:
		var px := -3.3 + i * 0.75
		_cyl(0.03, 0.18, chrome, Vector3(px, 1.16, cz - 0.15), room)
		_cyl(0.2, 0.02, chrome, Vector3(px, 1.26, cz - 0.15), room)
		_model(TT + ("cake_strawberry.glb" if i == 0 else "pie_apple.glb"), 0.28, Vector3(px, 1.27, cz - 0.15), room)
	# menu chalkboard on the back wall, left of the counter (names left, prices right)
	var mb := Vector3(-5.35, 2.25, -D * 0.5 + 0.05)
	_bx(Vector3(2.5, 1.66, 0.05), mb, Color("#7a5236"))
	_bx(Vector3(2.32, 1.48, 0.02), mb + Vector3(0, 0, 0.022), Color("#2c3530"))
	_bx(Vector3(2.5, 0.05, 0.12), mb + Vector3(0, -0.84, 0.05), Color("#7a5236"))   # chalk ledge
	_bx(Vector3(0.12, 0.025, 0.025), mb + Vector3(0.6, -0.8, 0.07), Color("#f3efe4"))
	_bx(Vector3(0.1, 0.025, 0.025), mb + Vector3(0.35, -0.8, 0.08), Color("#f2a8a0"))
	_label(room, "MENU", mb + Vector3(0, 0.5, 0.04), 0.0, 72, Color("#f6d98a"), FONT_HAND, 0.0042)
	_bx(Vector3(1.9, 0.012, 0.004), mb + Vector3(0, 0.3, 0.034), Color("#f3efe4"))
	var names := _label(room, "Hot cocoa\nRanch burger\nPumpkin pie", mb + Vector3(-1.02, -0.21, 0.04), 0.0, 54, Color("#f3efe4"), FONT_HAND, 0.0042)
	names.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var prices := _label(room, "%s\n%s\n%s" % [Defs.money(Defs.ITEMS.cocoa.buy), Defs.money(Defs.ITEMS.burger.buy), Defs.money(Defs.ITEMS.pie.buy)], mb + Vector3(1.02, -0.21, 0.04), 0.0, 54, Color("#f6d98a"), FONT_HAND, 0.0042)
	prices.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# behind the counter: mugs, a stack of plates and a coffee pot on the shelf
	for i in 8:
		_cyl(0.055, 0.11, Color("#f7f3ea") if i % 2 == 0 else red, Vector3(-3.35 + i * 0.2, 2.23, -D * 0.5 + 0.17), room, -1.0, 10)
	for i in 6:
		_bx(Vector3(0.26, 0.018, 0.26), Vector3(-1.2, 2.185 + i * 0.022, -D * 0.5 + 0.17), Color("#f7f3ea") if i % 2 == 0 else Color("#e3ddd0"))
	_cyl(0.09, 0.2, Color("#3c4048"), Vector3(-0.6, 2.275, -D * 0.5 + 0.17), room, 0.07, 12)
	_cyl(0.06, 0.03, chrome, Vector3(-0.6, 2.39, -D * 0.5 + 0.17), room, -1.0, 12)
	_bx(Vector3(0.03, 0.12, 0.02), Vector3(-0.49, 2.29, -D * 0.5 + 0.17), Color("#3c4048"))
	_model(TT + "pie_cherry.glb", 0.3, Vector3(0.05, 2.175, -D * 0.5 + 0.17), room, 0.5)
	# jukebox in the front-left corner (glowing arch)
	var jb := Vector3(-6.2, 0, 4.9)
	_bx(Vector3(0.9, 1.3, 0.6), jb + Vector3(0, 0.65, 0), Color("#7a3f2a"))
	var arch := CylinderMesh.new()
	arch.top_radius = 0.45
	arch.bottom_radius = 0.45
	arch.height = 0.6
	var am := _glow(arch, jb + Vector3(0, 1.3, 0), Color("#f2b45a"), 1.6, room)
	am.rotation.x = PI * 0.5
	am.scale = Vector3(1, 1, 1)
	_bx(Vector3(0.6, 0.4, 0.02), jb + Vector3(0, 0.75, 0.31), Color("#f4e7c8"))
	for i in 5:
		_bx(Vector3(0.06, 0.06, 0.02), jb + Vector3(-0.2 + i * 0.1, 0.4, 0.315), [Color("#c4513a"), Color("#e8c25a"), Color("#3f7a4f"), Color("#3f6290"), Color("#c4513a")][i])
	Props.collider_box(Vector3(0.95, 1.75, 0.65), Transform3D(Basis(), jb + Vector3(0, 0.88, 0)), room)
	_poster(room, "cocoa", Vector3(1.47, 2.2, -D * 0.5 + 0.03), 0.0, 1.05, Color("#22355a"))
	# little round tables in the middle
	for i in 2:
		var tp := Vector3(-0.8 + i * 3.0, 0, 1.6)
		_cyl(0.5, 0.05, Color("#f0ece4"), tp + Vector3(0, 0.78, 0), room, -1.0, 20)
		_cyl(0.06, 0.76, chrome, tp + Vector3(0, 0.38, 0), room)
		_cyl(0.28, 0.03, chrome, tp + Vector3(0, 0.015, 0), room)
		Props.collider_box(Vector3(0.9, 0.8, 0.9), Transform3D(Basis(), tp + Vector3(0, 0.4, 0)), room)
		for c in 2:
			var cp := tp + Vector3(-0.75 + c * 1.5, 0, 0)
			_cyl(0.04, 0.45, chrome, cp + Vector3(0, 0.22, 0), room)
			_cyl(0.2, 0.08, red, cp + Vector3(0, 0.49, 0), room)


# ======================================================================== FreshMart
func _market(room: Node3D, st: Dictionary) -> void:
	var fr := _wall_frames()
	# fridges on the left wall (sandwiches + soup), shelves on the right (cocoa + gingerbread)
	for u in 2:
		_fridge(room, fr[u], ["sandwich", "soup"] if u == 0 else ["soup", "sandwich"])
	for u in 2:
		_shelf_unit(room, fr[2 + u], 3.0, Color("#e6e8e2"), ["cocoa", "gingerbread"] if u == 0 else ["gingerbread", "cocoa"], "market", true)
	_poster(room, "soup", Vector3(-1.5, 2.45, -D * 0.5 + 0.03), 0.0, 1.1, Color("#2f6b4a"))
	_poster(room, "cocoa", Vector3(W * 0.5 - 0.03, 3.0, -1.4), -PI * 0.5, 1.6, Color("#2f6b4a"))
	_poster(room, "gingerbread", Vector3(W * 0.5 - 0.03, 2.95, 2.0), -PI * 0.5, 0.55, Color("#2f6b4a"))
	# produce stand in the middle: tilted crates of carrots, cabbages, potatoes ("we buy local!")
	var at := Vector3(1.4, 0, 1.2)
	_solid(Vector3(2.4, 0.7, 1.0), at + Vector3(0, 0.35, 0), Color("#a8794a"), room)
	_bx(Vector3(2.5, 0.05, 1.1), at + Vector3(0, 0.72, 0), Color("#8a5c35"))
	var crops := ["carrot", "cabbage", "potato"]
	for i in 3:
		var cx := at.x - 0.8 + i * 0.8
		_bx(Vector3(0.72, 0.18, 0.85), Vector3(cx, 0.86, at.z), Color("#7d5a3c"), Transform3D(), 0.0, Vector3(0.25, 0, 0))
		var m := Packaging.toon_mesh("res://assets/models/crops/item_%s.glb" % crops[i])
		if m:
			var xs: Array = []
			var rng := RandomNumberGenerator.new()
			rng.seed = i * 31
			for k in 9:
				var lp := Vector3(cx + (k % 3 - 1) * 0.2, 0.98 + (k / 3) * 0.06, at.z + 0.25 - (k / 3) * 0.24)
				xs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)).scaled(Vector3.ONE * 0.8), lp))
			Packaging.multi_mesh(m, xs, room)
		_bx(Vector3(0.6, 0.12, 0.01), Vector3(cx, 0.55, at.z + 0.506), PAPER)
		_label(room, "Local %s" % ["carrots", "cabbage", "potatoes"][i], Vector3(cx, 0.55, at.z + 0.512), 0.0, 24, INK, FONT_HAND, 0.0032)
	_bx(Vector3(2.2, 0.32, 0.03), at + Vector3(0, 1.75, -0.3), Color("#2f6b4a"))
	_bx(Vector3(0.04, 1.0, 0.04), at + Vector3(-1.0, 1.25, -0.3), Color("#c9ced3"))
	_bx(Vector3(0.04, 1.0, 0.04), at + Vector3(1.0, 1.25, -0.3), Color("#c9ced3"))
	_label(room, "FRESH FROM LOCAL RANCHES", at + Vector3(0, 1.75, -0.28), 0.0, 40, Color("#fbf1d9"), FONT_BOLD, 0.004)
	# a two-sided aisle shelf between the fridges and the produce stand
	var gx := -3.1
	_shelf_unit(room, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(gx, 0, 2.0)), 3.0, Color("#e6e8e2"), ["soup", "cocoa"], "market", true)
	_shelf_unit(room, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gx, 0, 2.0)), 3.0, Color("#e6e8e2"), ["gingerbread", "cocoa"], "market", true)
	for ez in [0.47, 3.53]:   # end panels
		_bx(Vector3(1.2, 2.14, 0.04), Vector3(gx, 1.07, ez), Color("#c9ced3"))
	_bx(Vector3(0.98, 0.7, 0.02), Vector3(gx, 1.46, 3.56), Color("#2f6b4a"))
	_bx(Vector3(0.98, 0.05, 0.022), Vector3(gx, 1.2, 3.56), Color("#c4513a"))
	_label(room, "STOCK UP\nFOR WINTER", Vector3(gx, 1.56, 3.575), 0.0, 44, Color("#fbf1d9"), FONT_BOLD, 0.003).line_spacing = -8.0
	_label(room, "soup  ·  cocoa  ·  gingerbread", Vector3(gx, 1.28, 3.575), 0.0, 28, Color("#fbf1d9"), FONT_BOLD, 0.0019)
	# the end that faces the till says thank you
	_bx(Vector3(0.98, 0.7, 0.02), Vector3(gx, 1.46, 0.44), Color("#2f6b4a"))
	_bx(Vector3(0.98, 0.05, 0.022), Vector3(gx, 1.2, 0.44), Color("#c4513a"))
	_label(room, "THANK YOU", Vector3(gx, 1.6, 0.425), PI, 48, Color("#fbf1d9"), FONT_BOLD, 0.0028)
	_label(room, "for shopping local", Vector3(gx, 1.36, 0.425), PI, 36, Color("#fbf1d9"), FONT_HAND, 0.0028)
	# behind the counter: tins of soup and cocoa on the shelf
	_stock_row(room, "soup", -3.35, 8)
	_stock_row(room, "cocoa", -0.78, 6)
	# shopping baskets by the door + a stack of crates
	for i in 3:
		_bx(Vector3(0.5, 0.06, 0.35), Vector3(-5.9, 0.03 + i * 0.12, 4.9), Color("#c4513a"))
		_bx(Vector3(0.5, 0.1, 0.02), Vector3(-5.9, 0.08 + i * 0.12, 4.73), Color("#c4513a"))
		_bx(Vector3(0.5, 0.1, 0.02), Vector3(-5.9, 0.08 + i * 0.12, 5.07), Color("#c4513a"))
	for i in 3:
		_model(MH + "crate_open.glb", 2.4, Vector3(-4.9 + (i % 2) * 0.85, (i / 2) * 0.5, 5.0), room, 0.0)
	# conveyor on the till counter
	var cz := -D * 0.5 + 2.2
	_bx(Vector3(1.4, 0.05, 0.5), Vector3(-2.6, 1.085, cz + 0.05), Color("#2e3238"))
	for i in 7:
		_bx(Vector3(0.012, 0.052, 0.5), Vector3(-3.2 + i * 0.2, 1.088, cz + 0.05), Color("#454a52"))
	# aisle sign hanging from the ceiling
	_bx(Vector3(0.02, 0.6, 0.02), Vector3(-4.3, H - 0.3, 2.0), Color("#5a5f66"))
	_bx(Vector3(0.02, 0.6, 0.02), Vector3(-1.9, H - 0.3, 2.0), Color("#5a5f66"))
	_bx(Vector3(2.4, 0.42, 0.04), Vector3(-3.1, H - 0.75, 2.0), Color("#2f6b4a"))
	_label(room, "Deli  ·  Soup  ·  Cocoa  ·  Bakery", Vector3(-3.1, H - 0.75, 2.025), 0.0, 36, Color("#fbf1d9"), FONT_BOLD, 0.004)
	_label(room, "Deli  ·  Soup  ·  Cocoa  ·  Bakery", Vector3(-3.1, H - 0.75, 1.975), PI, 36, Color("#fbf1d9"), FONT_BOLD, 0.004)


## A row of one product's packaging on the shelf behind the counter (decoration only).
func _stock_row(room: Node3D, item: String, x0: float, n: int, y: float = 2.176) -> void:
	var m := Packaging.mesh(item)
	if m == null:
		return
	var ab := m.get_aabb()
	var xs: Array = []
	for i in n:
		xs.append(Transform3D(Basis(Vector3.UP, sin(i * 2.4) * 0.3), Vector3(x0 + i * (ab.size.x + 0.04), y - ab.position.y, -D * 0.5 + 0.17)))
	Packaging.multi_mesh(m, xs, room)


## A glass-front fridge (shelf unit with a lit back, a cold-white frame and glass doors).
func _fridge(room: Node3D, xf: Transform3D, items: Array) -> void:
	_shelf_unit(room, xf, 3.0, Color("#dfe3e6"), items, "market", true)
	var panel := BoxMesh.new()
	panel.size = Vector3(2.85, 1.95, 0.01)
	var g := _glow(panel, Vector3.ZERO, Color("#b9d3e2"), 0.28, room)
	g.transform = xf * Transform3D(Basis(), Vector3(0, 1.05, 0.034))
	_bx(Vector3(3.1, 0.34, 0.66), Vector3(0, 2.32, 0.31), Color("#2f6b4a"), xf)
	var l := _label(room, "FRESH & COLD", Vector3.ZERO, 0.0, 48, Color("#fbf1d9"), FONT_BOLD, 0.004)
	l.transform = xf * Transform3D(Basis(), Vector3(0, 2.32, 0.645))
	for i in 3:   # door frames
		_bx(Vector3(0.05, 2.0, 0.05), Vector3(-1.5 + i * 1.5, 1.08, 0.62), Color("#c9ced3"), xf)
	_bx(Vector3(3.0, 0.05, 0.05), Vector3(0, 2.1, 0.62), Color("#c9ced3"), xf)
	_bx(Vector3(3.0, 0.05, 0.05), Vector3(0, 0.12, 0.62), Color("#c9ced3"), xf)
	for i in 2:   # door handles
		_bx(Vector3(0.03, 0.5, 0.03), Vector3(-0.1 + i * 0.2, 1.2, 0.66), Color("#8a939c"), xf)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.035)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_quad(room, Vector2(3.0, 1.98), xf * Transform3D(Basis(), Vector3(0, 1.1, 0.63)), glass)


# ======================================================================== Cozy Threads
func _clothes(room: Node3D, st: Dictionary) -> void:
	var wood := Color("#9a6a40")
	var chrome := Color("#c9ced3")
	# backpack display table (wooden, with legs) + price cards
	var tz := 0.4
	_solid(Vector3(3.0, 0.07, 1.1), Vector3(-4.6, 0.85, tz), wood.lightened(0.1), room)
	for lx in [-1.4, 1.4]:
		for lz in [-0.48, 0.48]:
			_bx(Vector3(0.08, 0.82, 0.08), Vector3(-4.6 + lx, 0.41, tz + lz), wood.darkened(0.2))
	_bx(Vector3(2.9, 0.08, 1.0), Vector3(-4.6, 0.3, tz), wood.darkened(0.1))
	for i in BACKPACKS.size():
		var bp: Array = BACKPACKS[i]
		var vis := backpack_model(3 if i == 0 else 6)   # --- items seat --- the small and the big look
		room.add_child(vis)
		vis.position = Vector3(-5.3 + i * 1.4, 0.885, tz)
		vis.rotation.y = 0.25 - i * 0.5
		var price := Defs.backpack_price(int(bp[1]))
		_bx(Vector3(0.62, 0.2, 0.012), Vector3(-5.3 + i * 1.4, 0.72, tz + 0.56), PAPER)
		_bx(Vector3(0.62, 0.03, 0.014), Vector3(-5.3 + i * 1.4, 0.805, tz + 0.561), Color("#7d4a5c"))
		_label(room, "%s backpack\n%d slots  %s" % ["Small" if i == 0 else "Big", bp[1], Defs.money(price)], Vector3(-5.3 + i * 1.4, 0.71, tz + 0.568), 0.0, 26, INK, FONT_BOLD, 0.0021)
		var cap: int = bp[1]
		Interactable.make(room, room.position + Vector3(-5.3 + i * 1.4, 1.0, tz + 1.0), 1.2,
			func(_p: Node) -> String:
				var have := Game.backpack_cap(Net.my_id())
				if have >= cap:
					return "You already have a backpack this big."
				return "E: Buy the %s backpack (%s, holds %d things)" % ["small" if cap == BACKPACKS[0][1] else "big", Defs.money(Defs.backpack_price(cap)), cap],
			func(_p: Node) -> void: Game.request("buy_backpack", [cap]), "Backpack_%d" % cap)
	# folded sweaters on the table's lower shelf
	var sweater_cols := ["#b23a2e", "#3f7a4f", "#efe3c4", "#3f6290", "#c9a24a", "#7d4a5c"]
	for i in 6:
		for k in 3:
			_bx(Vector3(0.36, 0.07, 0.3), Vector3(-5.7 + i * 0.44, 0.38 + k * 0.075, tz + (0.05 if k % 2 == 0 else 0.0)), Color(sweater_cols[(i + k) % 6]))
	# clothes rails with hanging jumpers and coats: one along the left wall, one island by the mannequins
	_clothes_rail(room, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.45, 0, 2.9)), 0, sweater_cols)
	_clothes_rail(room, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.2, 0, 1.3)), 1, sweater_cols)
	# a wall of cubbies with folded sweaters on the left wall, under the shop motto
	var cub := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5 + 0.09, 0, -2.9))
	_bx(Vector3(3.0, 2.0, 0.03), Vector3(0, 1.0, 0.015), wood.darkened(0.35), cub)
	for i in 6:   # uprights
		_bx(Vector3(0.05, 2.0, 0.44), Vector3(-1.475 + i * 0.59, 1.0, 0.22), wood, cub)
	for k in 5:   # boards
		_bx(Vector3(3.0, 0.05, 0.46), Vector3(0, 0.025 + k * 0.49, 0.23), wood.lightened(0.08), cub)
	for i in 5:
		for k in 4:
			var n := 2 + (i * 3 + k * 5) % 3
			for j in n:
				_bx(Vector3(0.42, 0.075, 0.32), Vector3(-1.18 + i * 0.59, 0.09 + k * 0.49 + j * 0.08, 0.24 + (0.02 if j % 2 == 0 else 0.0)), Color(String(sweater_cols[(i * 2 + k + j) % 6])), cub)
	Props.collider_box(Vector3(3.0, 2.0, 0.46), cub * Transform3D(Basis(), Vector3(0, 1.0, 0.23)), room)
	_bx(Vector3(0.05, 0.62, 2.9), Vector3(-W * 0.5 + 0.03, 2.62, -2.9), Color("#5e3646"))
	_bx(Vector3(0.05, 0.5, 2.78), Vector3(-W * 0.5 + 0.04, 2.62, -2.9), Color("#7d4a5c"))
	var motto := _label(room, "Warm & Wonderful", Vector3(-W * 0.5 + 0.075, 2.62, -2.9), PI * 0.5, 84, Color("#fbf1d9"), FONT_HAND, 0.0042)
	motto.outline_size = 0
	# fitting room in the back-right corner: wooden frame, plum curtain, little sign
	var fx := W * 0.5 - 0.75
	var fz := -D * 0.5 + 1.35
	for sx in [-0.7, 0.7]:
		_bx(Vector3(0.08, 2.15, 0.08), Vector3(fx + sx, 1.075, fz), wood.darkened(0.2))
	_bx(Vector3(1.5, 0.08, 0.08), Vector3(fx, 2.15, fz), wood.darkened(0.2))
	_bx(Vector3(0.06, 2.15, 1.3), Vector3(fx - 0.7, 1.075, fz - 0.65), wood.lightened(0.05))
	for i in 7:   # curtain folds
		_bx(Vector3(0.2, 1.95, 0.05 + (i % 2) * 0.04), Vector3(fx - 0.6 + i * 0.2, 1.1, fz), Color("#7d4a5c") if i % 2 == 0 else Color("#6a3d4d"))
	_bx(Vector3(1.36, 0.03, 0.03), Vector3(fx, 2.08, fz), chrome)
	_bx(Vector3(0.9, 0.24, 0.03), Vector3(fx, 2.34, fz + 0.03), PAPER)
	_label(room, "FITTING ROOM", Vector3(fx, 2.34, fz + 0.05), 0.0, 40, Color("#7d4a5c"), FONT_BOLD, 0.0028)
	Props.collider_box(Vector3(1.5, 2.2, 1.35), Transform3D(Basis(), Vector3(fx, 1.1, fz - 0.62)), room)
	# behind the counter: hat boxes, folded scarves and balls of wool on the shelf
	var by := 2.176
	var bz := -D * 0.5 + 0.17
	var box_cols := [Color("#7d4a5c"), Color("#efe3c4"), Color("#c98a8f")]
	for i in 3:
		_cyl(0.15, 0.16, (box_cols[i] as Color), Vector3(-3.3 + i * 0.36, by + 0.08, bz), room, -1.0, 14)
		_cyl(0.158, 0.035, (box_cols[i] as Color).darkened(0.25), Vector3(-3.3 + i * 0.36, by + 0.165, bz), room, -1.0, 14)
	_cyl(0.11, 0.12, (box_cols[1] as Color), Vector3(-2.94, by + 0.243, bz), room, -1.0, 14)
	_cyl(0.117, 0.03, Color("#c9a24a"), Vector3(-2.94, by + 0.31, bz), room, -1.0, 14)
	for i in 4:
		for j in 3:
			_bx(Vector3(0.26, 0.05, 0.2), Vector3(-1.95 + i * 0.32, by + 0.025 + j * 0.052, bz), Color(String(sweater_cols[(i * 2 + j) % 6])))
	var ball := SphereMesh.new()
	ball.radius = 0.075
	ball.height = 0.15
	ball.radial_segments = 12
	ball.rings = 6
	for i in 5:
		var yb := MeshInstance3D.new()
		yb.mesh = ball
		yb.material_override = Toon.mat(Color(String(sweater_cols[(i * 5 + 1) % 6])), 0.0)
		yb.position = Vector3(-0.45 + i * 0.17, by + 0.075, bz)
		room.add_child(yb)
	# hat stand with the hats you can pick in the mirror
	var hs := Vector3(-3.3, 0, 2.6)
	_bx(Vector3(0.06, 1.75, 0.06), hs + Vector3(0, 0.875, 0), Color("#6b4a2e"))
	_bx(Vector3(0.5, 0.05, 0.5), hs + Vector3(0, 0.025, 0), Color("#6b4a2e"))
	Props.collider_box(Vector3(0.5, 1.8, 0.5), Transform3D(Basis(), hs + Vector3(0, 0.9, 0)), room)
	var hats := [["hat_cowboy", "#8a5c35"], ["hat_beanie", "#b23a2e"], ["hat_cap", "#3f6290"], ["hat_elf", "#3f7a4f"]]
	for i in hats.size():
		var ang := i * TAU / 4.0
		var arm := hs + Vector3(cos(ang) * 0.22, 1.45 - (i % 2) * 0.22, sin(ang) * 0.22)
		_bx(Vector3(0.3, 0.03, 0.03), hs + Vector3(cos(ang) * 0.12, 1.45 - (i % 2) * 0.22, sin(ang) * 0.12), Color("#6b4a2e"), Transform3D(), -ang)
		var mesh := CharacterRig.part_mesh(String(hats[i][0]))
		if mesh:
			var hm := MeshInstance3D.new()
			hm.mesh = mesh
			hm.material_override = Toon.char_mat(Color(String(hats[i][1])))
			room.add_child(hm)
			var ab := mesh.get_aabb()
			var k := 0.3 / maxf(ab.size.x, 0.01)
			hm.scale = Vector3.ONE * k
			hm.position = arm + Vector3(0, -ab.position.y * k + 0.02, 0)
			hm.rotation.y = -ang + PI * 0.5
	# boots lined up on a low bench under the front-left window
	_solid(Vector3(2.2, 0.4, 0.5), Vector3(-4.4, 0.2, 5.2), wood.darkened(0.15), room)
	for i in 3:
		_model("res://assets/models/cartoon/tinytreats-homely-house/boots.glb", 0.36, Vector3(-5.1 + i * 0.7, 0.4, 5.2), room, 0.2 * i - 0.2)
	# mirror (change your look) on the right wall
	var mz := 2.6
	_bx(Vector3(0.08, 2.3, 1.5), Vector3(W * 0.5 - 0.06, 1.35, mz), Color("#c9a24a"))
	var glass := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(1.25, 2.05)
	glass.mesh = gq
	glass.material_override = _own_mat(Color("#cfe2ee"), 0.35)
	glass.position = Vector3(W * 0.5 - 0.11, 1.35, mz)
	glass.rotation.y = -PI * 0.5
	room.add_child(glass)
	for k in 3:   # a couple of soft reflections
		_bx(Vector3(0.006, 1.2 - k * 0.3, 0.06), Vector3(W * 0.5 - 0.115, 1.5, mz - 0.3 + k * 0.12), Color("#f4fbff"), Transform3D(), 0.0, Vector3(0.5, 0, 0))
	var ml := _label(room, "Change your look!", Vector3(W * 0.5 - 0.12, 2.68, mz), -PI * 0.5, 36, Color("#7d4a5c"), FONT_HAND, 0.004)
	ml.outline_size = 0
	Interactable.make(room, room.position + Vector3(W * 0.5 - 1.0, 1.0, mz), 1.6,
		func(_p: Node) -> String: return "E: Mirror - change your look",
		func(_p: Node) -> void: Events.open_creator.emit(true), "Mirror")
	# mannequins in winter outfits (people only, all in sweaters)
	var outfits := [["#b23a2e", "santa", "farmer"], ["#3f7a4f", "beanie", "casual"], ["#3f6290", "cowboy", "adventurer"]]
	for i in 3:
		var a := Settings.random_appearance()
		a["char"] = outfits[i][2]
		a["top"] = "sweater"
		a["shirt"] = outfits[i][0]
		a["hat"] = outfits[i][1]
		a["hat_color"] = "#c0392b" if i == 0 else outfits[i][0]
		a["body"] = i % 2
		a["frame"] = "f" if i == 1 else "m"
		a["skin"] = Settings.SKIN_TONES[i % Settings.SKIN_TONES.size()]
		a["hair"] = Settings.HAIR_STYLES[i]
		a["hair_color"] = Settings.HAIR_COLORS[i % Settings.HAIR_COLORS.size()]
		a["pants"] = "#34495e"
		a["shoes"] = "#6d4c41"
		a["facial"] = "none"
		a["glasses"] = false
		a["scarf"] = true
		var r := CharacterRig.new()
		room.add_child(r)
		r.build(a)
		r.position = Vector3(W * 0.5 - 1.2, 0.12, -2.4 + i * 1.3)
		r.rotation.y = -PI * 0.5   # models face +Z: turn them to look into the room, not at the wall
		r.set_meta("still", true)
		if r.human and r.human.anim:
			r.human._play("Idle")
			r.human.anim.advance(0.0)
			r.human.anim.pause()
		_cyl(0.32, 0.12, Color("#e9dabf"), Vector3(W * 0.5 - 1.2, 0.06, -2.4 + i * 1.3), room, -1.0, 20)
		Props.collider_box(Vector3(0.6, 1.8, 0.6), Transform3D(Basis(), Vector3(W * 0.5 - 1.2, 0.9, -2.4 + i * 1.3)), room)


## A chrome clothes rail (1.9 m, along the frame's X) with eight hanging jumpers and coats.
func _clothes_rail(room: Node3D, xf: Transform3D, r: int, cols: Array) -> void:
	var chrome := Color("#c9ced3")
	for sx in [-0.9, 0.9]:
		_bx(Vector3(0.04, 1.6, 0.04), Vector3(sx, 0.8, 0), chrome, xf)
		_bx(Vector3(0.04, 0.04, 0.5), Vector3(sx, 0.02, 0), chrome, xf)
	_bx(Vector3(1.85, 0.03, 0.03), Vector3(0, 1.6, 0), chrome, xf)
	Props.collider_box(Vector3(1.9, 1.6, 0.6), xf * Transform3D(Basis(), Vector3(0, 0.8, 0)), room)
	for h in 8:
		var hx := -0.75 + h * 0.215
		var c := Color(String(cols[(h * 5 + r * 2) % cols.size()]))
		_bx(Vector3(0.012, 0.1, 0.012), Vector3(hx, 1.55, 0), chrome, xf)                      # hook
		_bx(Vector3(0.05, 0.02, 0.36), Vector3(hx, 1.5, 0), Color("#8a5c35"), xf)               # hanger bar
		var long := (h + r) % 3 == 0
		_bx(Vector3(0.07, 0.62 if not long else 0.95, 0.4), Vector3(hx, 1.18 if not long else 1.02, 0), c, xf)   # body
		_bx(Vector3(0.06, 0.48, 0.1), Vector3(hx, 1.24, -0.25), c.darkened(0.08), xf, 0.0, Vector3(0.25, 0, 0))   # sleeves
		_bx(Vector3(0.06, 0.48, 0.1), Vector3(hx, 1.24, 0.25), c.darkened(0.08), xf, 0.0, Vector3(-0.25, 0, 0))
		if not long:
			_bx(Vector3(0.075, 0.06, 0.4), Vector3(hx, 0.89, 0), c.lightened(0.25), xf)             # rib band


## A chunky backpack: body, flap, front pocket and two straps (bigger = more slots).
static func backpack_model(cap: int) -> Node3D:
	var root := Node3D.new()
	var big := cap >= 6
	var col := Color("#3e7a55") if big else Color("#c4513a")
	var s := 1.0 if big else 0.82
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.17 * s
	cm.height = 0.5 * s
	body.mesh = cm
	body.material_override = Toon.char_mat(col)
	body.scale = Vector3(1.0, 1.0, 0.62)
	body.position = Vector3(0, 0.25 * s, 0)
	root.add_child(body)
	var flap := Props.box(Vector3(0.3 * s, 0.05, 0.2 * s), col.darkened(0.2), Vector3(0, 0.47 * s, 0.01), root, 0.0)
	flap.rotation.x = 0.25
	Props.box(Vector3(0.22 * s, 0.16 * s, 0.07), col.lightened(0.15), Vector3(0, 0.17 * s, 0.11 * s), root, 0.0)
	Props.box(Vector3(0.05, 0.05, 0.03), Color("#e8c15a"), Vector3(0, 0.22 * s, 0.15 * s), root, 0.0)
	for sx in [-0.09, 0.09]:
		Props.box(Vector3(0.04, 0.42 * s, 0.03), Color("#3b2a20"), Vector3(sx * s, 0.27 * s, -0.11 * s), root, 0.0)
	if big:
		var roll := MeshInstance3D.new()
		var rm := CapsuleMesh.new()
		rm.radius = 0.06
		rm.height = 0.36
		roll.mesh = rm
		roll.material_override = Toon.char_mat(Color("#d9962b"))
		roll.rotation.z = PI * 0.5
		roll.position = Vector3(0, 0.56, 0)
		root.add_child(roll)
	return root


# ======================================================================== decoration
## Christmas tree + presents, garland with warm bulbs along the walls, a rug, a wreath.
func _decor(room: Node3D, shop: String, st: Dictionary) -> void:
	# every shop has its own tree: [model, size, presents]
	var trees := {"general": ["christmas_tree_decorated", 0.6, 4], "diner": ["christmas_tree_decorated", 0.44, 2], "livestock": ["christmas_tree", 0.58, 2],
		"hardware": ["christmas_tree_withoutLights", 0.54, 3], "market": ["christmas_tree_decorated", 0.5, 3], "clothes": ["christmas_tree_decorated", 0.56, 4], "coffee": ["christmas_tree_decorated", 0.5, 3]}
	var tr: Array = trees.get(shop, ["christmas_tree_decorated", 0.6, 4])
	var tsc := float(tr[1])
	_model(HB + String(tr[0]) + ".glb", tsc, Vector3(W * 0.5 - 1.25, 0, D * 0.5 - 1.3), room, float(hash(shop) % 6))
	Props.collider_box(Vector3(2.3 * tsc, 2.4, 2.3 * tsc), Transform3D(Basis(), Vector3(W * 0.5 - 1.25, 1.2, D * 0.5 - 1.3)), room)
	var pres := [["A", "red"], ["C", "green"], ["E", "blue"], ["B", "green"]]
	for i in int(tr[2]):
		_model(HB + "present_%s_%s.glb" % pres[(i + hash(shop)) % 4], 0.55, Vector3(W * 0.5 - 2.05 + (i % 2) * 0.5, 0, D * 0.5 - 0.65 - (i / 2) * 1.2), room, i * 0.8)
	# rug in the middle (with a border)
	var rug := Color(st.rug)
	if shop != "diner" and shop != "market" and shop != "coffee":
		_bx(Vector3(4.2, 0.016, 3.0), Vector3(-0.6, 0.018, 2.0), rug)
		_bx(Vector3(3.8, 0.018, 2.6), Vector3(-0.6, 0.02, 2.0), rug.lightened(0.18))
		_bx(Vector3(3.4, 0.02, 2.2), Vector3(-0.6, 0.022, 2.0), rug)
	# garland swags along the back and front walls: greenery blobs, red berries, warm bulbs
	var green: Array = []
	var bulbs: Array = []
	var walls := [[Vector3(0, 0, -D * 0.5 + 0.12), Vector3.RIGHT, W - 0.6], [Vector3(0, 0, D * 0.5 - 0.12), Vector3.RIGHT, W - 0.6], [Vector3(-W * 0.5 + 0.12, 0, 0), Vector3.BACK, D - 0.6], [Vector3(W * 0.5 - 0.12, 0, 0), Vector3.BACK, D - 0.6]]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(shop + "garland")
	for wd in walls:
		var L: float = wd[2]
		var dir: Vector3 = wd[1]
		var swag := 1.75
		var n := int(L / 0.11)
		for i in n:
			var t := float(i) / float(n - 1)
			var along := -L * 0.5 + L * t
			var ph := fmod(along + L * 0.5, swag) / swag
			var y := H - 0.28 - sin(ph * PI) * 0.32
			var p: Vector3 = wd[0] + dir * along + Vector3(0, y, 0)
			var s := rng.randf_range(0.11, 0.15)
			green.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3(s, s * 0.8, s)), p))
			if i % 4 == 2:
				bulbs.append(Transform3D(Basis().scaled(Vector3.ONE * 0.05), p + Vector3(0, -0.07, 0)))
	var leaf := SphereMesh.new()
	leaf.radius = 0.5
	leaf.height = 1.0
	leaf.radial_segments = 8
	leaf.rings = 4
	var gm := Packaging.multi_mesh(leaf, green, room)
	if gm:
		gm.material_override = Toon.mat(Color("#2f6b4a"), 0.0)
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := SphereMesh.new()
	bulb.radius = 1.0
	bulb.height = 2.0
	bulb.radial_segments = 8
	bulb.rings = 4
	var bcols := [Color("#ffd27a"), Color("#ff8a6a"), Color("#9fe0a8"), Color("#8fc4ff")]
	for c in 4:
		var sub: Array = []
		for i in bulbs.size():
			if i % 4 == c:
				sub.append(bulbs[i])
		var bm := Packaging.multi_mesh(bulb, sub, room)
		if bm:
			bm.material_override = Toon.mat(bcols[c], 0.0, 2.5)
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a wreath on the back wall, right of the order board
	_model(HB + "wreath.glb", 0.5, Vector3(6.1, 2.7, -D * 0.5 + 0.12), room)


# ======================================================================== The Mitten Cup (coffee shop)
func _coffee(room: Node3D, st: Dictionary) -> void:
	var wood := Color("#6b4632")
	var cream := Color("#f3e9d6")
	var brass := Color("#c9a24a")
	var fz := 0.3
	_fireplace(room, fz)
	# a big rug by the fire with a sofa, two armchairs and a low table
	var rug := Color(st.rug)
	_bx(Vector3(3.7, 0.016, 4.7), Vector3(4.1, 0.018, fz), rug)
	_bx(Vector3(3.3, 0.018, 4.3), Vector3(4.1, 0.02, fz), Color("#e2c9a0"))
	_bx(Vector3(2.9, 0.02, 3.9), Vector3(4.1, 0.022, fz), rug.lightened(0.08))
	_sofa(room, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.0, 0, fz)), 3, Color("#7c8f6a"))
	_sofa(room, Transform3D(Basis(Vector3.UP, 0.3), Vector3(4.9, 0, fz - 2.05)), 1, Color("#b5673f"))
	_sofa(room, Transform3D(Basis(Vector3.UP, PI - 0.3), Vector3(4.9, 0, fz + 2.05)), 1, Color("#b5673f"))
	var tp := Vector3(4.6, 0, fz)
	_bx(Vector3(0.7, 0.06, 1.3), tp + Vector3(0, 0.4, 0), wood.lightened(0.12))
	_bx(Vector3(0.6, 0.03, 1.2), tp + Vector3(0, 0.14, 0), wood.darkened(0.1))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bx(Vector3(0.07, 0.38, 0.07), tp + Vector3(sx * 0.28, 0.19, sz * 0.58), wood.darkened(0.2))
	Props.collider_box(Vector3(0.7, 0.45, 1.3), Transform3D(Basis(), tp + Vector3(0, 0.225, 0)), room)
	_model(HB + "hot_chocolate_decorated.glb", 0.28, tp + Vector3(-0.1, 0.43, -0.38), room, 0.6)
	_model(HB + "hot_chocolate.glb", 0.28, tp + Vector3(0.12, 0.43, 0.42), room, 2.0)
	_cyl(0.16, 0.015, cream, tp + Vector3(0.0, 0.44, 0.02), room, -1.0, 16)
	_model(TT + "cookie.glb", 0.2, tp + Vector3(0.0, 0.45, 0.02), room)
	# glass case along the left wall: hot cocoa, gingerbread, pie
	var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5 + 0.09, 0, -0.6))
	_bx(Vector3(4.2, 0.95, 0.75), Vector3(0, 0.475, 0.375), wood, xf)
	for i in 4:
		_bx(Vector3(0.9, 0.6, 0.03), Vector3(-1.575 + i * 1.05, 0.5, 0.755), wood.lightened(0.1), xf)
	_bx(Vector3(4.3, 0.05, 0.85), Vector3(0, 0.975, 0.4), cream, xf)
	for i in 5:
		_bx(Vector3(0.04, 0.45, 0.04), Vector3(-2.1 + i * 1.05, 1.22, 0.74), brass, xf)
	_bx(Vector3(4.3, 0.04, 0.8), Vector3(0, 1.45, 0.4), wood.darkened(0.15), xf)
	Props.collider_box(Vector3(4.3, 1.5, 0.85), xf * Transform3D(Basis(), Vector3(0, 0.75, 0.4)), room)
	var foods := ["cocoa", "gingerbread", "pie"]
	for i in 3:
		var x := -1.4 + i * 1.4
		_display(room, xf, foods[i], "coffee", [[Vector3(x, 1.0, 0.4), Vector2(1.2, 0.6), 0.4]], Vector3(x, 0.8, 0.765), Vector3(x, 1.0, 1.3), "food", 6)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.85, 0.93, 1.0, 0.03)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_quad(room, Vector2(4.2, 0.45), xf * Transform3D(Basis(), Vector3(0, 1.22, 0.76)), glass)
	_model(TT + "cake_chocolate.glb", 0.3, xf * Vector3(-1.5, 1.47, 0.4), room)
	_model(TT + "croissant.glb", 0.26, xf * Vector3(0.1, 1.47, 0.45), room, 0.7)
	_model(TT + "cinnamon_roll.glb", 0.26, xf * Vector3(0.5, 1.47, 0.3), room, 2.0)
	_model(TT + "cupcake.glb", 0.26, xf * Vector3(1.5, 1.47, 0.4), room)
	# chalkboard menu above the case (names left, prices right)
	var mb := Vector3(-W * 0.5 + 0.04, 2.6, -0.6)
	_bx(Vector3(0.05, 1.3, 2.9), mb, wood)
	_bx(Vector3(0.02, 1.14, 2.74), mb + Vector3(0.022, 0, 0), Color("#2c3530"))
	_label(room, "WARM UP", mb + Vector3(0.04, 0.37, 0), PI * 0.5, 72, Color("#f6d98a"), FONT_HAND, 0.0042)
	_bx(Vector3(0.004, 0.012, 2.2), mb + Vector3(0.034, 0.19, 0), Color("#f3efe4"))
	var names := _label(room, "%s\n%s\n%s" % [Defs.item_name("cocoa"), Defs.item_name("gingerbread"), Defs.item_name("pie")], mb + Vector3(0.04, -0.17, 1.2), PI * 0.5, 50, Color("#f3efe4"), FONT_HAND, 0.0042)
	names.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var prices := _label(room, "%s\n%s\n%s" % [Defs.money(Defs.ITEMS.cocoa.buy), Defs.money(Defs.ITEMS.gingerbread.buy), Defs.money(Defs.ITEMS.pie.buy)], mb + Vector3(0.04, -0.17, -1.2), PI * 0.5, 50, Color("#f6d98a"), FONT_HAND, 0.0042)
	prices.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# small round tables with wooden chairs
	for tpos: Vector3 in [Vector3(-1.3, 0, 1.2), Vector3(-4.3, 0, 3.9)]:
		_cyl(0.48, 0.05, wood.lightened(0.15), tpos + Vector3(0, 0.76, 0), room, -1.0, 20)
		_cyl(0.05, 0.74, Color("#3a2c24"), tpos + Vector3(0, 0.37, 0), room)
		_cyl(0.26, 0.03, Color("#3a2c24"), tpos + Vector3(0, 0.015, 0), room)
		Props.collider_box(Vector3(0.8, 0.8, 0.8), Transform3D(Basis(), tpos + Vector3(0, 0.4, 0)), room)
		_model(HB + "hot_chocolate.glb", 0.26, tpos + Vector3(0.16, 0.785, 0.12), room, 1.0)
		_cyl(0.035, 0.11, cream, tpos + Vector3(-0.1, 0.84, -0.08), room, -1.0, 10)
		var cf := SphereMesh.new()
		cf.radius = 0.02
		cf.height = 0.07
		cf.radial_segments = 6
		cf.rings = 3
		_glow(cf, tpos + Vector3(-0.1, 0.93, -0.08), Color("#ffd27a"), 3.0, room)
		for sx in [-1.0, 1.0]:
			_chair(room, Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), tpos + Vector3(sx * 0.85, 0, 0)), wood)
	# bookshelf by the front-left corner
	var bs := Vector3(-W * 0.5 + 0.03, 0, 4.5)
	_bx(Vector3(0.04, 2.3, 1.8), bs + Vector3(0, 1.15, 0), wood.darkened(0.3))
	for sz in [-1.0, 1.0]:
		_bx(Vector3(0.36, 2.3, 0.05), bs + Vector3(0.18, 1.15, sz * 0.9), wood.darkened(0.12))
	_bx(Vector3(0.4, 0.06, 1.9), bs + Vector3(0.19, 2.33, 0), wood.darkened(0.12))
	Props.collider_box(Vector3(0.4, 2.3, 1.85), Transform3D(Basis(), bs + Vector3(0.2, 1.15, 0)), room)
	var brng := RandomNumberGenerator.new()
	brng.seed = hash("mitten books")
	var bcols := [Color("#a8443a"), Color("#3f6290"), Color("#3f7a4f"), Color("#c9a24a"), Color("#7d4a5c"), Color("#e8dcc2"), Color("#5d4a2e")]
	for s in 5:
		var sy := 0.06 + s * 0.46
		_bx(Vector3(0.34, 0.04, 1.75), bs + Vector3(0.19, sy, 0), wood)
		if s == 4:
			continue
		var z := -0.84
		while z < 0.78:
			var bw := brng.randf_range(0.05, 0.1)
			var bh := brng.randf_range(0.26, 0.38)
			if brng.randf() < 0.12:
				z += 0.16   # a gap, like a book is out on loan
				continue
			_bx(Vector3(0.22, bh, bw - 0.008), bs + Vector3(0.15, sy + 0.02 + bh * 0.5, z + bw * 0.5), bcols[brng.randi() % bcols.size()])
			z += bw
	_model(HB + "lantern_mini.glb", 0.5, bs + Vector3(0.2, 2.36, -0.4), room)
	_model(HB + "present_sphere_A_red.glb", 0.4, bs + Vector3(0.2, 2.36, 0.4), room)


## A stone fireplace on the right-hand wall with a crackling fire (the light flickers), a mantel
## with stockings and candles, and a stack of firewood.
func _fireplace(room: Node3D, fz: float) -> void:
	var fx := W * 0.5
	var stone := Color("#a39a8f")
	var dark := Color("#1f1a18")
	var wood := Color("#5a3a26")
	for sz in [-1.0, 1.0]:
		_solid(Vector3(0.7, 1.2, 0.7), Vector3(fx - 0.35, 0.6, fz + sz * 1.0), stone, room)
	_solid(Vector3(0.7, H - 1.2, 2.7), Vector3(fx - 0.35, 1.2 + (H - 1.2) * 0.5, fz), stone, room)
	_bx(Vector3(0.06, 1.2, 1.3), Vector3(fx - 0.04, 0.6, fz), dark)
	_bx(Vector3(0.62, 0.02, 1.3), Vector3(fx - 0.36, 0.09, fz), dark.lightened(0.06))
	for sz in [-1.0, 1.0]:
		_bx(Vector3(0.62, 1.2, 0.02), Vector3(fx - 0.36, 0.6, fz + sz * 0.645), dark.lightened(0.05))
	_bx(Vector3(1.35, 0.08, 3.1), Vector3(fx - 0.675, 0.04, fz), stone.darkened(0.28))
	Props.collider_box(Vector3(0.6, 1.2, 1.3), Transform3D(Basis(), Vector3(fx - 0.3, 0.6, fz)), room)   # nobody walks into the fire
	# stonework on the face
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("mitten fireplace")
	var row := 0
	var y := 0.08
	while y < H - 0.1:
		var rh := 0.26
		var z := fz - 1.35 - (0.22 if row % 2 == 1 else 0.0)
		while z < fz + 1.35:
			var bw := rng.randf_range(0.36, 0.54)
			var z0 := maxf(z, fz - 1.35)
			var z1 := minf(z + bw, fz + 1.35)
			if y < 1.15:   # keep the firebox opening clear
				if (z0 + z1) * 0.5 < fz:
					z1 = minf(z1, fz - 0.65)
				else:
					z0 = maxf(z0, fz + 0.65)
			if z1 - z0 > 0.08:
				_bx(Vector3(0.03, rh - 0.03, z1 - z0 - 0.03), Vector3(fx - 0.708, y + rh * 0.5, (z0 + z1) * 0.5), stone.lightened(rng.randf_range(-0.12, 0.12)))
			z += bw
		y += rh
		row += 1
	# mantel with corbels, stockings, candles and a gingerbread house
	_bx(Vector3(0.95, 0.09, 3.0), Vector3(fx - 0.475, 1.5, fz), wood)
	_bx(Vector3(0.85, 0.06, 2.8), Vector3(fx - 0.43, 1.43, fz), wood.darkened(0.2))
	for sz in [-1.0, 1.0]:
		_bx(Vector3(0.2, 0.2, 0.14), Vector3(fx - 0.8, 1.31, fz + sz * 1.2), wood.darkened(0.15))
	var socks := [Color("#b0453a"), Color("#3f7a4f"), Color("#b0453a")]
	for i in 3:
		var sz2 := fz - 0.8 + i * 0.8
		_bx(Vector3(0.05, 0.34, 0.16), Vector3(fx - 0.98, 1.23, sz2), socks[i])
		_bx(Vector3(0.05, 0.13, 0.27), Vector3(fx - 0.98, 1.06, sz2 - 0.055), socks[i])
		_bx(Vector3(0.06, 0.09, 0.19), Vector3(fx - 0.98, 1.4, sz2), Color("#f7f3ea"))
	var cfl := SphereMesh.new()
	cfl.radius = 0.022
	cfl.height = 0.08
	cfl.radial_segments = 6
	cfl.rings = 3
	for sz in [-1.0, 1.0]:
		for k in 2:
			var cp := Vector3(fx - 0.5, 1.545, fz + sz * (0.95 + k * 0.2))
			var ch := 0.2 - k * 0.07
			_cyl(0.035, ch, Color("#f3e9d6"), cp + Vector3(0, ch * 0.5, 0), room, -1.0, 10)
			_glow(cfl, cp + Vector3(0, ch + 0.045, 0), Color("#ffd27a"), 3.0, room)
	_model(HB + "gingerbread_house_decorated.glb", 0.42, Vector3(fx - 0.5, 1.545, fz), room, -PI * 0.5)
	_model(HB + "wreath.glb", 0.55, Vector3(fx - 0.76, 2.85, fz), room, -PI * 0.5)
	# the fire: iron grate, logs, flames, embers and a warm flickering light
	for i in 4:
		_bx(Vector3(0.5, 0.03, 0.03), Vector3(fx - 0.36, 0.2, fz - 0.42 + i * 0.28), Color("#2b2826"))
	for sz in [-1.0, 1.0]:
		_bx(Vector3(0.04, 0.2, 0.04), Vector3(fx - 0.58, 0.1, fz + sz * 0.45), Color("#2b2826"))
		_bx(Vector3(0.04, 0.2, 0.04), Vector3(fx - 0.16, 0.1, fz + sz * 0.45), Color("#2b2826"))
	var logs := [Vector3(-0.44, 0.28, 0.0), Vector3(-0.28, 0.28, 0.02), Vector3(-0.36, 0.4, -0.02)]
	for i in logs.size():
		var lg := _cyl(0.075, 0.95 - i * 0.08, Color("#4a2f1e"), Vector3(fx, 0, fz) + logs[i], room, -1.0, 8)
		lg.rotation.x = PI * 0.5
		lg.rotation.y = 0.12 - i * 0.12
	var emb := BoxMesh.new()
	emb.size = Vector3(0.42, 0.03, 0.9)
	_glow(emb, Vector3(fx - 0.36, 0.215, fz), Color("#ff5a1e"), 2.2, room)
	var fm := SphereMesh.new()
	fm.radius = 0.5
	fm.height = 1.0
	fm.radial_segments = 8
	fm.rings = 4
	var flames: Array = []
	var fdefs := [[Vector3(-0.36, 0.62, 0.0), Vector3(0.24, 0.62, 0.34), Color("#ff7a2a")], [Vector3(-0.36, 0.55, -0.26), Vector3(0.2, 0.44, 0.24), Color("#ff8f38")],
		[Vector3(-0.36, 0.55, 0.27), Vector3(0.2, 0.48, 0.24), Color("#ff8f38")], [Vector3(-0.4, 0.56, 0.02), Vector3(0.14, 0.4, 0.2), Color("#ffd27a")]]
	for fd in fdefs:
		var f := _glow(fm, Vector3(fx, 0, fz) + (fd[0] as Vector3), fd[2], 3.2, room)
		f.scale = fd[1]
		f.set_meta("s0", fd[1])
		flames.append(f)
	var l := OmniLight3D.new()
	l.omni_range = 7.5
	l.omni_attenuation = 0.9
	l.light_energy = 2.0
	l.light_color = Color("#ff9648")
	l.shadow_enabled = false
	l.position = Vector3(fx - 1.25, 0.85, fz)
	room.add_child(l)
	_fires.append([l, 2.0, flames])
	# firewood stacked beside the hearth
	for i in 6:
		var fw := _cyl(0.07, 0.5, Color("#7a5236") if i % 2 == 0 else Color("#6b4632"), Vector3(fx - 0.32, 0.15 + (i / 3) * 0.135, fz + 1.62 + (i % 3) * 0.15 + (i / 3) * 0.07), room, -1.0, 8)
		fw.rotation.z = PI * 0.5


## A soft sofa (n cushions wide; n = 1 is an armchair), facing local +z of `xf`. Every cushion is a seat.
func _sofa(room: Node3D, xf: Transform3D, n: int, col: Color) -> void:
	var w := 0.72 * n
	_bx(Vector3(w + 0.36, 0.3, 0.9), Vector3(0, 0.25, 0), col.darkened(0.14), xf)
	_bx(Vector3(w + 0.36, 0.8, 0.24), Vector3(0, 0.6, -0.36), col, xf)
	_bx(Vector3(w + 0.4, 0.06, 0.28), Vector3(0, 1.02, -0.36), col.lightened(0.05), xf)
	for sx in [-1.0, 1.0]:
		_bx(Vector3(0.2, 0.6, 0.92), Vector3(sx * (w * 0.5 + 0.1), 0.42, 0), col.darkened(0.06), xf)
		_bx(Vector3(0.24, 0.07, 0.94), Vector3(sx * (w * 0.5 + 0.1), 0.74, 0), col.lightened(0.05), xf)
		for sz in [-1.0, 1.0]:
			_bx(Vector3(0.08, 0.1, 0.08), Vector3(sx * (w * 0.5 + 0.08), 0.05, sz * 0.36), Color("#3a2c24"), xf)
	for i in n:
		var cx := -w * 0.5 + 0.36 + i * 0.72
		_bx(Vector3(0.68, 0.14, 0.64), Vector3(cx, 0.46, 0.1), col.lightened(0.1), xf)
		_bx(Vector3(0.66, 0.42, 0.14), Vector3(cx, 0.78, -0.2), col.lightened(0.07), xf, 0.0, Vector3(-0.16, 0, 0))
		_seat(room, xf, Vector3(cx, 0.53, 0.1), Vector3(cx, 0, 0.85))
	if n > 1:   # a throw pillow
		_bx(Vector3(0.34, 0.3, 0.12), Vector3(-w * 0.5 + 0.12, 0.7, 0.02), Color("#c9a24a"), xf, 0.5, Vector3(-0.2, 0, 0))
	Props.collider_box(Vector3(w + 0.4, 0.9, 0.95), xf * Transform3D(Basis(), Vector3(0, 0.45, 0)), room)


## A wooden cafe chair with a cushion, facing local +z of `xf` (a seat; you stand up to its side).
func _chair(room: Node3D, xf: Transform3D, wood: Color) -> void:
	_bx(Vector3(0.44, 0.05, 0.44), Vector3(0, 0.45, 0), wood, xf)
	_bx(Vector3(0.4, 0.04, 0.4), Vector3(0, 0.49, 0), Color("#a8443a"), xf)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bx(Vector3(0.05, 0.45, 0.05), Vector3(sx * 0.19, 0.225, sz * 0.19), wood.darkened(0.15), xf)
		_bx(Vector3(0.05, 0.52, 0.05), Vector3(sx * 0.19, 0.72, -0.2), wood.darkened(0.15), xf)
	_bx(Vector3(0.44, 0.16, 0.04), Vector3(0, 0.9, -0.2), wood, xf)
	_bx(Vector3(0.44, 0.06, 0.03), Vector3(0, 0.68, -0.2), wood, xf)
	Props.collider_box(Vector3(0.44, 0.5, 0.44), xf * Transform3D(Basis(), Vector3(0, 0.25, 0)), room)
	_seat(room, xf, Vector3(0, 0.51, 0.02), Vector3(0.7, 0, 0.0))


## A place to sit. `at` = where your hips go, `stand` = where you get up to (both in the furniture's
## own space, +z = the way you face). Sitting is the player's own "sit" state, so friends see it.
func _seat(room: Node3D, xf: Transform3D, at: Vector3, stand: Vector3) -> void:
	var fwd := xf.basis.z.normalized()
	var seat := {"shop": String(room.name).trim_prefix("Room_"), "pos": room.position + xf * at, "yaw": atan2(-fwd.x, -fwd.z),
		"stand": room.position + xf * stand + Vector3(0, 0.15, 0)}
	_seats.append(seat)
	Interactable.make(room, (seat.pos as Vector3) + Vector3(0, 0.25, 0), 1.15,
		func(p: Node) -> String:
			if String(p.get("state")) != "walk":
				return ""
			return "This seat is taken" if _seat_taken(seat, p) else "E: Sit down",
		func(p: Node) -> void:
			if not _seat_taken(seat, p):
				_sit(p as Node3D, seat), "Seat_%d" % _seats.size())


func _seat_taken(seat: Dictionary, me: Node) -> bool:
	for o in get_tree().get_nodes_in_group("players"):
		if o != me and o is Node3D and String(o.get("state")) == "sit" and (o as Node3D).global_position.distance_to(seat.pos) < 0.45:
			return true
	return false


func _sit(p: Node3D, seat: Dictionary) -> void:
	if p == null or String(p.get("state")) != "walk" or p.get("seat_vehicle") != null:
		return
	p.set("state", "sit")
	p.global_position = seat.pos
	p.set("velocity", Vector3.ZERO)
	p.rotation.y = float(seat.yaw)
	if p.get("_facing") != null:
		p.set("_facing", float(seat.yaw))
	_sitter = p
	_my_seat = seat
	Events.toast.emit("Ahh, cosy. Move to stand up.")


## Photo mode helper: sit the player on the first seat of this shop (if it has seats).
func sit_first(p: Node3D, shop: String) -> void:
	for seat in _seats:
		if String(seat.shop) == shop:
			_sit(p, seat)
			return


## Standing up from a seat (you step out beside it, not inside the furniture) + the crackling fires.
func _tick_seats(delta: float) -> void:
	if _sitter != null:
		if not is_instance_valid(_sitter):
			_sitter = null
		elif String(_sitter.get("state")) != "sit":
			if String(_sitter.get("state")) == "walk" and _sitter.global_position.distance_to(_my_seat.pos) < 0.6:
				_sitter.global_position = _my_seat.stand
			_sitter = null
	_fire_t += delta
	for f in _fires:
		var l := f[0] as OmniLight3D
		if l == null or not l.is_visible_in_tree():
			continue
		var k := 0.86 + 0.1 * sin(_fire_t * 9.0) + 0.07 * sin(_fire_t * 23.0 + 1.3) + 0.05 * sin(_fire_t * 4.1)
		l.light_energy = float(f[1]) * k
		var flames: Array = f[2]
		for i in flames.size():
			var m := flames[i] as MeshInstance3D
			var s0: Vector3 = m.get_meta("s0")
			m.scale = Vector3(s0.x * (1.0 + 0.1 * sin(_fire_t * 11.0 + i * 2.1)), s0.y * (1.0 + 0.22 * sin(_fire_t * 7.0 + i * 1.7) + 0.1 * sin(_fire_t * 19.0 + i)), s0.z)


# ======================================================================== town fronts of the new places
## The new places use the two empty shop fronts on main street: a door you can use, the name
## board on the facade, a chalkboard on the pavement, lanterns and a welcome mat.
func _build_fronts() -> void:
	var fronts := Node3D.new()
	fronts.name = "Fronts"
	add_child(fronts)
	for shop: String in SPOTS:
		# --- rh1 seat --- a re-housed place: its front is built in today's numbers inside the place's own frame
		# (rh1_town.gd, PlanPlace_<id>) held still for a moment, then moved onto the pad with it
		var holder := fronts
		var frame: Node3D = null
		if world and MapPlan.rehoused(shop):
			frame = world.find_child("PlanPlace_" + shop, true, false) as Node3D
		var keep := Transform3D.IDENTITY
		if frame:
			keep = frame.transform
			frame.transform = Transform3D.IDENTITY
			holder = frame
			MapBuilder.framed = shop
		_build_front(shop, holder, frame)
		if frame:
			frame.transform = keep
			MapBuilder.framed = ""


func _build_front(shop: String, fronts: Node3D, frame: Node3D) -> void:
	if true:
		var sp: Array = SPOTS[shop]
		var x := float(sp[0])
		var z := float(sp[1])
		var face := float(sp[2])
		var st: Dictionary = STYLE.get(shop, STYLE["general"])
		var sid := shop
		var door := Vector3(x, 0.8, z)
		Interactable.make(fronts, door, 3.5,
			func(_p: Node) -> String: return "E: Go inside %s" % Defs.SHOPS[sid].name,
			func(p: Node) -> void:
				enter(p as Node3D, sid)
				if world and world.has_method("play_sfx"):
					world.play_sfx("jingle", MapPlan.from_today(sid, door)), "Shop_" + shop)   # --- rh1 seat --- at the door on either map
		# the facade of the building that is already standing there
		var front := z - face * 0.9
		var town: Node = frame if frame else (world.get_node_or_null("Town") if world else null)
		if town:
			for c in town.get_children():
				var n := c as Node3D
				if n and not (n is CollisionObject3D) and absf(n.position.x - x) < 0.5 and absf(n.position.z - (z - face * 5.5)) < 0.5 and not Toon._all_meshes(n).is_empty():
					var a := MapBuilder._world_aabb(n)
					front = a.end.z if face > 0.0 else a.position.z
					break
		var gy := MapBuilder.height(x, z)
		var yaw := 0.0 if face > 0.0 else PI
		var bas := Basis(Vector3.UP, yaw)
		MapBuilder._sign(fronts, Vector3(x, 0, front + face * 0.12), String(Defs.SHOPS[shop].name), yaw, 1.0, 4.75)
		# welcome mat + two lanterns by the door
		Props.box(Vector3(1.8, 0.04, 1.0), Color(st.rug), Vector3(x, gy + 0.03, front + face * 0.7), fronts, 0.0)
		Props.box(Vector3(1.4, 0.045, 0.7), Color(st.rug).lightened(0.2), Vector3(x, gy + 0.03, front + face * 0.7), fronts, 0.0)
		for sx in [-1.0, 1.0]:
			var lan := Props.load_model(HB + "lantern_decorated.glb", 1.3, 0.0)
			if lan:
				fronts.add_child(lan)
				lan.position = Vector3(x + sx * 1.5, gy, front + face * 0.45)
		var ol := OmniLight3D.new()
		ol.position = Vector3(x, gy + 2.0, front + face * 1.3)
		ol.light_color = Color("#ffb46a")
		ol.light_energy = 1.3
		ol.omni_range = 7.0
		ol.add_to_group("night_light")
		fronts.add_child(ol)
		# chalkboard on the pavement
		var bp := Vector3(x + 3.0, gy, front + face * 1.5)
		for k in [-1.0, 1.0]:
			var leaf := Props.box(Vector3(0.95, 1.3, 0.06), Color("#6b4632"), bp + bas * Vector3(0, 0.63, k * 0.2), fronts, 0.0)
			leaf.rotation = Vector3(-k * 0.3, yaw, 0)
		var slate := Props.box(Vector3(0.8, 1.05, 0.02), Color("#2c3530"), bp + bas * Vector3(0, 0.68, 0.245), fronts, 0.0)
		slate.rotation = Vector3(-0.3, yaw, 0)
		var bl := _label(fronts, _front_board(shop), bp + bas * Vector3(0, 0.7, 0.27), yaw, 44, Color("#f3efe4"), FONT_HAND, 0.0042)
		bl.rotation.x = -0.3
		bl.visibility_range_end = 40.0


func _front_board(shop: String) -> String:
	match shop:
		"coffee":
			return "Hot cocoa\nSoft sofas\nA real fire\n- come in! -"
	return "Open\n- come in! -"


# ======================================================================== in / out
## Step through the front door into the store (the local player moves themself).
static func enter(p: Node3D, shop: String) -> void:
	p.global_position = entrance(shop)
	p.set("velocity", Vector3.ZERO)
	p.rotation.y = 0.0
	if p.get("_facing") != null:
		p.set("_facing", 0.0)


## Out the front door: settle the bill question with the host, then back to town.
func leave(p: Node3D, shop: String) -> void:
	Game.request("leave_store", [shop])
	p.global_position = outside(shop)
	p.set("velocity", Vector3.ZERO)
	var sp: Array = spot(shop)
	var face := float(sp[2])
	p.rotation.y = PI * 0.5 if face == 0.0 else (0.0 if face < 0.0 else PI)
	if MapPlan.rehoused(shop):   # --- rh1 seat --- look out along the pad's facing (at its street)
		var lf: Array = MapPlan.lot(String(MapPlan.place(shop).get("lot", shop))).get("face", [0.0, 1.0])
		p.rotation.y = atan2(-float(lf[0]), -float(lf[1]))
	if p.get("_facing") != null:
		p.set("_facing", p.rotation.y)
