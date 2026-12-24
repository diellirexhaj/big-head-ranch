extends Node
## Prints the product labels (packaging artwork) into assets/models/products/labels/*.png.
## Run (needs a GPU window, not --headless):
##   $G --path . res://tools/make_labels.tscn
## Every label is laid out from our own fonts (OFL) + a little render of our own 3D model of the
## product - no AI images, no outside artwork. Brands are fictional (see docs/ASSETS.md).

const OUT := "res://assets/models/products/labels/"
const F_BOLD := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const F_HAND := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"
const F_XMAS := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const F_NUNITO := "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"

const SEED_BRAND := {"brand": "Hollow Creek", "brand2": "SEED CO.", "bg": "#f4ead2", "band": "#3d6647", "ink": "#2e2a22"}
const SEEDS := {
	"carrot": ["Carrots", "Snowy Orange", "#e0782d", "res://assets/models/crops/item_carrot.glb"],
	"potato": ["Potatoes", "Russet Gold", "#a7774a", "res://assets/models/crops/item_potato.glb"],
	"cabbage": ["Cabbage", "Frost King", "#5f9a4c", "res://assets/models/crops/item_cabbage.glb"],
	"wheat": ["Winter Wheat", "Hardy Red", "#c9962f", "res://assets/models/crops/item_wheat.glb"],
	"xmas_tree": ["Pine Sapling", "Noble Fir", "#2f6b4a", "res://assets/models/crops/xmas_tree_1.glb"],
}
const KITS := {
	"fence": ["Fence", "2 m section", "res://assets/models/props/fence_wood.glb"],
	"light_pole": ["String Lights", "post + bulbs", "res://assets/models/kenney/holiday-kit/lights-colored.glb"],
	"lantern": ["Lantern Post", "warm glow", "res://assets/models/props/lamp_post_cartoon.glb"],
	"xmas_tree_deco": ["Decorated Tree", "lights included", "res://assets/models/cartoon/kaykit-holiday-bits/christmas_tree_decorated.glb"],
	"snowman": ["Snowman", "no snow needed", "res://assets/models/props/snowman_cartoon.glb"],
	"presents": ["Present Pile", "for show only!", "res://assets/models/props/gift_pile.glb"],
	"candy_cane": ["Giant Candy Cane", "not edible", "res://assets/models/kenney/holiday-kit/candy-cane-red.glb"],
	"reindeer": ["Reindeer Statue", "flight not incl.", "res://assets/models/kenney/holiday-kit/reindeer.glb"],
	"hay_bale": ["Hay Bale", "fresh & tidy", "res://assets/models/props/hay_bale.glb"],
	"coop": ["Chicken Coop", "cosy for 6 hens", "res://assets/models/props/chicken_coop.glb"],
	"trough": ["Water Trough", "holds 200 L", "res://assets/models/props/water_trough.glb"],
}
const PAINTS := {"red": "#b23a2e", "green": "#3f7a4f", "cream": "#efe3c4", "blue": "#3f6290"}

var _font_cache: Dictionary = {}


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	await get_tree().process_frame
	var n := 0
	for crop in SEEDS:
		var s: Array = SEEDS[crop]
		await _render("seed_" + crop, Vector2i(384, 320), _seed_label.bind(s, false))
		await _render("packet_" + crop, Vector2i(256, 352), _seed_label.bind(s, true))
		n += 2
	await _render("feed", Vector2i(448, 320), _feed_label)
	for k in KITS:
		await _render("kit_" + k, Vector2i(512, 300), _kit_label.bind(KITS[k]))
		n += 1
	await _render("sandwich", Vector2i(384, 272), _sandwich_label)
	await _render("soup", Vector2i(832, 224), _soup_label)
	await _render("cocoa", Vector2i(896, 224), _cocoa_label)
	await _render("gingerbread", Vector2i(288, 384), _ginger_label)
	for p in PAINTS:
		await _render("paint_" + p, Vector2i(960, 160), _paint_label.bind(p))
	print("[labels] wrote %d labels" % (n + 8 + PAINTS.size()))
	get_tree().quit()


# ======================================================================== plumbing
func _render(file: String, size: Vector2i, build: Callable) -> void:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_2d = Viewport.MSAA_4X
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var root := Control.new()
	root.size = Vector2(size)
	vp.add_child(root)
	build.call(root, Vector2(size))
	for i in 6:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + file + ".png")
	vp.queue_free()


func _font(path: String) -> Font:
	if not _font_cache.has(path):
		_font_cache[path] = load(path)
	return _font_cache[path]


func _rect(parent: Control, pos: Vector2, size: Vector2, col: Color, radius: int = 0, border: int = 0, border_col: Color = Color.BLACK) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = size
	parent.add_child(p)
	return p


func _text(parent: Control, txt: String, pos: Vector2, width: float, font: String, fsize: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, outline: int = 0, outline_col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = _font(font)
	ls.font_size = fsize
	ls.font_color = col
	ls.outline_size = outline
	ls.outline_color = outline_col
	l.label_settings = ls
	l.text = txt
	l.horizontal_alignment = align
	l.position = pos
	l.size = Vector2(width, fsize * 1.3)
	parent.add_child(l)
	return l


## A little render of one of our own models, framed to fit `size` (transparent background).
func _picture(parent: Control, path: String, pos: Vector2, size: Vector2, yaw: float = 0.45, pitch: float = -0.28, tint_bg: Color = Color(0, 0, 0, 0)) -> void:
	if not ResourceLoader.exists(path):
		return
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.position = pos
	svc.size = size
	parent.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i(size)
	svc.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = tint_bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.25
	vp.add_child(sun)
	var ps: PackedScene = load(path)
	var m := ps.instantiate() as Node3D
	var pivot := Node3D.new()
	vp.add_child(pivot)
	pivot.add_child(m)
	pivot.rotation = Vector3(0, yaw, 0)
	var bb := Props.bounds(m)
	m.position = -bb.get_center()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var aspect := size.x / size.y
	var ext := maxf(bb.size.y, maxf(bb.size.x, bb.size.z) / aspect)
	cam.size = ext * 1.12
	cam.near = 0.01
	cam.far = 100.0
	vp.add_child(cam)
	cam.position = Vector3(0, sin(-pitch), cos(pitch)) * (bb.size.length() * 2.0 + 1.0)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true


func _stripes(parent: Control, rect: Rect2, col: Color, w: float, gap: float) -> void:
	var x := rect.position.x
	while x < rect.end.x:
		_rect(parent, Vector2(x, rect.position.y), Vector2(minf(w, rect.end.x - x), rect.size.y), col)
		x += w + gap


# ======================================================================== label designs
## Hollow Creek Seed Co.: cream paper, green brand band, crop picture, coloured name ribbon.
func _seed_label(root: Control, sz: Vector2, s: Array, packet: bool) -> void:
	var b := SEED_BRAND
	var accent := Color(s[2])
	_rect(root, Vector2.ZERO, sz, Color(b.bg))
	_rect(root, Vector2(6, 6), sz - Vector2(12, 12), Color(0, 0, 0, 0), 10, 4, Color(b.band))
	var bh := sz.y * (0.2 if not packet else 0.16)
	_rect(root, Vector2(14, 14), Vector2(sz.x - 28, bh), Color(b.band), 6)
	_text(root, b.brand, Vector2(14, 14 + bh * 0.04), sz.x - 28, F_HAND, int(bh * 0.62), Color("#fbf3dc"))
	_text(root, b.brand2 + "  ·  PINE HOLLOW", Vector2(14, 14 + bh * 0.66), sz.x - 28, F_NUNITO, int(bh * 0.2), Color("#e3c983"))
	var pic_top := 14 + bh + 6
	var pic_h := sz.y * (0.44 if not packet else 0.46)
	_rect(root, Vector2(sz.x * 0.5 - pic_h * 0.62, pic_top), Vector2(pic_h * 1.24, pic_h), accent.lerp(Color(b.bg), 0.72), int(pic_h * 0.5))
	_picture(root, s[3], Vector2(sz.x * 0.5 - pic_h * 0.6, pic_top + 2), Vector2(pic_h * 1.2, pic_h - 4))
	var ny := pic_top + pic_h + 4
	var rh := sz.y * 0.15
	_rect(root, Vector2(22, ny), Vector2(sz.x - 44, rh), accent, 5)
	_text(root, String(s[0]).to_upper(), Vector2(22, ny + rh * 0.08), sz.x - 44, F_BOLD, int(rh * (0.62 if not packet else 0.5)), Color("#fffaf0"))
	_text(root, "\"%s\"   ·   %s" % [s[1], "5 seeds" if not packet else "heirloom"], Vector2(14, ny + rh + 2), sz.x - 28, F_HAND, int(sz.y * 0.075), Color(b.ink))


## Sundown Mill feed: big sun over furrows, cow picture, red band.
func _feed_label(root: Control, sz: Vector2) -> void:
	var bg := Color("#f3e7cb")
	var red := Color("#a3432e")
	_rect(root, Vector2.ZERO, sz, bg)
	_rect(root, Vector2(5, 5), sz - Vector2(10, 10), Color(0, 0, 0, 0), 8, 4, red)
	_rect(root, Vector2(sz.x * 0.5 - 70, 40), Vector2(140, 140), Color("#e9b43f"), 70)
	_stripes(root, Rect2(14, 132, sz.x - 28, 60), Color("#c9a76a"), 3000, 0)
	for k in 4:
		_rect(root, Vector2(14, 140 + k * 13), Vector2(sz.x - 28, 5), Color("#a98757"))
	_picture(root, "res://assets/models/toon/animals/cow.glb", Vector2(sz.x * 0.5 - 90, 52), Vector2(180, 140), 0.7, -0.2)
	_rect(root, Vector2(14, 12), Vector2(sz.x - 28, 40), red, 6)
	_text(root, "SUNDOWN MILL", Vector2(14, 12), sz.x - 28, F_BOLD, 30, Color("#fbefd5"))
	_text(root, "Feed & Grain", Vector2(14, 196), sz.x - 28, F_HAND, 40, Color("#3a2a1e"))
	_rect(root, Vector2(40, 246), Vector2(sz.x - 80, 38), red, 6)
	_text(root, "ALL-STOCK RANCH MIX", Vector2(40, 249), sz.x - 80, F_NUNITO, 24, Color("#fbefd5"))
	_text(root, "for hens, cows, goats, pigs & turkeys  ·  3 scoops", Vector2(14, 287), sz.x - 28, F_HAND, 19, Color("#5a4632"))


## Hammer & Holly build-it kits: kraft card, navy band, picture of what you build.
func _kit_label(root: Control, sz: Vector2, k: Array) -> void:
	var kraft := Color("#e6d1a6")
	var navy := Color("#2c3c5e")
	var red := Color("#b0392d")
	_rect(root, Vector2.ZERO, sz, kraft)
	_rect(root, Vector2(5, 5), sz - Vector2(10, 10), Color(0, 0, 0, 0), 6, 4, navy)
	_rect(root, Vector2(14, 14), Vector2(sz.x - 28, 54), navy, 4)
	_text(root, "HAMMER & HOLLY", Vector2(14, 16), sz.x - 28, F_BOLD, 36, Color("#f4e7c8"))
	# holly sprig accent
	_rect(root, Vector2(sz.x - 66, 26), Vector2(14, 14), red, 7)
	_rect(root, Vector2(sz.x - 54, 32), Vector2(14, 14), red, 7)
	_rect(root, Vector2(46, 26), Vector2(14, 14), red, 7)
	_rect(root, Vector2(58, 32), Vector2(14, 14), red, 7)
	_rect(root, Vector2(22, 80), Vector2(200, 200), Color("#f5ead0"), 10, 3, Color(navy, 0.5))
	_picture(root, k[2], Vector2(26, 84), Vector2(192, 192), 0.55, -0.3)
	_text(root, "BUILD-IT KIT", Vector2(232, 84), sz.x - 250, F_NUNITO, 22, red, HORIZONTAL_ALIGNMENT_LEFT)
	var name_size := 46 if String(k[0]).length() <= 11 else 34
	var nl := _text(root, String(k[0]), Vector2(232, 110), sz.x - 250, F_BOLD, name_size, navy, HORIZONTAL_ALIGNMENT_LEFT)
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.size.y = 110
	_text(root, String(k[1]), Vector2(232, 212), sz.x - 250, F_HAND, 30, Color("#4a3a28"), HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "Place it with T on your ranch", Vector2(232, 250), sz.x - 250, F_HAND, 22, Color("#6b5638"), HORIZONTAL_ALIGNMENT_LEFT)


## Hearthside Kitchen deli sandwich sleeve.
func _sandwich_label(root: Control, sz: Vector2) -> void:
	var red := Color("#9b2f2c")
	_rect(root, Vector2.ZERO, sz, Color("#f7efdc"))
	_rect(root, Vector2(0, 0), Vector2(sz.x, 54), red)
	_text(root, "Hearthside Kitchen", Vector2(0, 4), sz.x, F_HAND, 38, Color("#fbf0dc"))
	_picture(root, "res://assets/models/items/sandwich.glb", Vector2(sz.x * 0.5 - 90, 58), Vector2(180, 130), 0.5, -0.45)
	_text(root, "TURKEY SANDWICH", Vector2(0, 190), sz.x, F_BOLD, 34, red)
	_text(root, "made fresh in Pine Hollow", Vector2(0, 232), sz.x, F_HAND, 24, Color("#5a4632"))


## Hearthside Kitchen veggie soup can label (wraps round; the front is the middle).
func _soup_label(root: Control, sz: Vector2) -> void:
	var red := Color("#9b2f2c")
	var cream := Color("#f7efdc")
	_rect(root, Vector2.ZERO, sz, red)
	_rect(root, Vector2(0, sz.y * 0.5 - 4), Vector2(sz.x, sz.y * 0.5 + 4), cream)
	_rect(root, Vector2(0, sz.y - 20), Vector2(sz.x, 20), Color("#d9b04a"))
	var cx := sz.x * 0.5
	_text(root, "Hearthside", Vector2(cx - 200, 6), 400, F_HAND, 64, cream)
	_picture(root, "res://assets/models/items/soup_bowl.glb", Vector2(cx - 175, sz.y * 0.5 + 2), Vector2(110, 84), 0.4, -0.55)
	_text(root, "VEGGIE SOUP", Vector2(cx - 60, sz.y * 0.5 + 8), 240, F_BOLD, 36, red, HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "hot & hearty", Vector2(cx - 58, sz.y * 0.5 + 50), 240, F_HAND, 26, Color("#5a4632"), HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "Hearthside", Vector2(10, 6), 240, F_HAND, 40, Color(cream, 0.55), HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "Hearthside", Vector2(sz.x - 250, 6), 240, F_HAND, 40, Color(cream, 0.55), HORIZONTAL_ALIGNMENT_RIGHT)


## North Star Cocoa tin: navy with gold stars.
func _cocoa_label(root: Control, sz: Vector2) -> void:
	var navy := Color("#22355a")
	var gold := Color("#e2b44c")
	_rect(root, Vector2.ZERO, sz, navy)
	_rect(root, Vector2(0, 10), Vector2(sz.x, 6), gold)
	_rect(root, Vector2(0, sz.y - 16), Vector2(sz.x, 6), gold)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 40:
		var r := rng.randf_range(3, 7)
		_rect(root, Vector2(rng.randf() * sz.x, 22 + rng.randf() * (sz.y - 46)), Vector2(r, r), Color(gold, 0.5), int(r))
	var cx := sz.x * 0.5
	_rect(root, Vector2(cx - 180, 28), Vector2(360, sz.y - 56), Color("#f5ead2"), 18)
	_picture(root, "res://assets/models/items/cocoa_mug.glb", Vector2(cx - 176, 40), Vector2(104, sz.y - 80), 0.5, -0.35)
	_text(root, "North Star", Vector2(cx - 70, 34), 250, F_XMAS, 48, navy, HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "HOT COCOA", Vector2(cx - 66, 98), 250, F_BOLD, 34, Color("#7b4a2c"), HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "tiny marshmallows", Vector2(cx - 66, 140), 250, F_HAND, 24, Color("#4a3a2a"), HORIZONTAL_ALIGNMENT_LEFT)


## Granny Fern's gingerbread box.
func _ginger_label(root: Control, sz: Vector2) -> void:
	var brown := Color("#7a4a2a")
	var green := Color("#3f6b47")
	_rect(root, Vector2.ZERO, sz, Color("#f5e6c8"))
	_rect(root, Vector2(6, 6), sz - Vector2(12, 12), Color(0, 0, 0, 0), 12, 5, green)
	for i in 9:   # icing scallops along the top
		_rect(root, Vector2(10 + i * 31, 8), Vector2(28, 28), Color("#ffffff"), 14)
	_rect(root, Vector2(10, 8), Vector2(sz.x - 20, 16), Color("#ffffff"))
	_text(root, "Granny Fern's", Vector2(0, 34), sz.x, F_XMAS, 46, brown)
	_rect(root, Vector2(30, 98), Vector2(sz.x - 60, 170), Color("#e8cf9f"), 80)
	_picture(root, "res://assets/models/items/gingerbread_man.glb", Vector2(54, 100), Vector2(sz.x - 108, 166), 0.15, -0.1)
	_rect(root, Vector2(20, 276), Vector2(sz.x - 40, 50), green, 6)
	_text(root, "GINGERBREAD", Vector2(20, 280), sz.x - 40, F_BOLD, 34, Color("#fbf0dc"))
	_text(root, "baked with love · 1 cookie", Vector2(0, 334), sz.x, F_HAND, 24, brown)


## Barnstar Paints tin band.
func _paint_label(root: Control, sz: Vector2, p: String) -> void:
	var col := Color(PAINTS[p])
	_rect(root, Vector2.ZERO, sz, Color("#f6f0e2"))
	_rect(root, Vector2(0, 0), Vector2(sz.x, 22), col)
	_rect(root, Vector2(0, sz.y - 22), Vector2(sz.x, 22), col)
	var cx := sz.x * 0.5
	_rect(root, Vector2(cx - 170, 32), Vector2(96, 96), col, 48, 4, Color("#3a2a1e"))
	_text(root, "BARNSTAR", Vector2(cx - 60, 28), 260, F_BOLD, 44, Color("#3a2a1e"), HORIZONTAL_ALIGNMENT_LEFT)
	_text(root, "barn & fence paint  ·  %s" % p, Vector2(cx - 58, 82), 300, F_HAND, 28, Color("#5a4632"), HORIZONTAL_ALIGNMENT_LEFT)
