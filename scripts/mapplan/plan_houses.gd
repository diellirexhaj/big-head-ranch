extends RefCounted
## Map package D: the building on every ordinary lot of the new map (docs/full/MAP_PLAN.md 2.6).
##   house  - the five house bodies of HouseKit (homes seat) in many colours and the storybook cottage
##   shop   - an Old Town shop house, two or three floors, four roof shapes
##   block  - a downtown block of four to seven floors
##   big    - a workshop hall with a forecourt (Motor Mile and the Works)
##   farm   - a farmhouse with a barn, a silo and a paddock
##   ruin   - a roofless house of Hollowbrook
## Every building stands inside its lot's building box on the level pad MapPlan made for it, its floor at the
## pad's height, its foundation reaching below the ground; nothing is placed by a typed world coordinate.
## All walls of a cell of lots go into ONE mesh (Cell), all window panes into one more.
##
## THE FRONT PARTS (everything that gives a front its character: shop window, door with frame, awning, sign
## boards, hanging signs, lamps, window frames and shutters of the street front, cornice, chimney, roof clutter,
## fire escape, the Christmas dress, the pieces on the pavement) are attached in ONE place: dress_front(cell, s, b).
## The shell functions (house, shop, block, big) only build walls, floors, roof shape and the plain side and
## back windows, then hand `b` (what the building is: sizes, floors, colours, door, its SurfaceTool) to it.
## Swapping to the art seat's front kit (scripts/fronts/, docs/full/ART_UI_PLAN.md section 8) means changing
## dress_front only.
## Helper of plan_lots.gd (loaded by path, no class name): its loop calls house / shop / block / big / farm_yard / ruin.

const Cell := preload("res://scripts/mapplan/plan_lot_cell.gd")
const Site := preload("res://scripts/mapplan/plan_lot_site.gd")
const Fences := preload("res://scripts/mapplan/plan_fences.gd")

const STONE := Color("#9da3ab")
const DARK := Color("#2b2f36")
const CREAM := Color("#f3ead6")
const SHOP_WALLS := ["#b5664f", "#e6d9bf", "#9fb5a0", "#c9a66b", "#7f95a8", "#d8b7a8", "#a9584a", "#e9e2d0", "#8aa39a", "#c58f6a", "#6f7f93", "#d4c59a"]
const SHOP_TRIMS := ["#fbf8f0", "#f1e6cf", "#3a3f4a"]
const ACCENTS := ["#b3362d", "#2f6b4a", "#2c4a7a", "#e0a43a", "#2f8a8a", "#6e3f6b", "#d9702e", "#3a3f4a"]
const BLOCK_WALLS := ["#a9584a", "#c9b08a", "#8d99a6", "#d9cdb8", "#7c6a5d", "#b9a59a", "#6f8791", "#c58f6a", "#93706a", "#aeb3a4"]
const SHED_WALLS := ["#8fa3ad", "#b9a98f", "#9aa38f", "#a58f8a", "#c8c2b4", "#7f8a96"]
const RUIN_WALLS := ["#b9b2a3", "#a39c8f", "#9a8f86", "#b3a596", "#8f9692", "#a8998a"]
const FAMILY := ["small house", "big house", "big house", "small house", "flat"]
const COTTAGE := "res://assets/models/cartoon/tinytreats-homely-house/house.glb"

## The art seat's front and sign kit (scripts/fronts/: Fronts, Signs; docs/full/ART_UI_PLAN.md 8). It is looked
## up by path, so this file also loads in a checkout that does not have the kit yet (then our own parts are used).
##   KIT_SIGNS   shop names on the fascia boards, lettered hanging signs and number plates come from Signs.add
##   KIT_PIECES  houses get one of the kit's cosy pieces by the front wall (woodpile, bench, barrel, firs, bins)
##   kit_facade  (lot kinds) the kit's whole recipe (door, shop windows, awning, upper windows, cornice, roof clutter) is
##               put on our plain shells of shop houses, blocks and workshops INSTEAD of our own front parts
const KIT_DIR := "res://scripts/fronts/"
const KIT_SIGNS := true
const KIT_PIECES := true
static var kit_facade: Array = []      # e.g. ["shop", "block", "big"]; the tour compares both looks
## Chosen from the before / after pictures (11:00): Old Town shops keep our own fronts (named fascia, lights,
## shutters, dormers read richer); downtown mixes - every second block gets the kit's front (lit windows, a door
## and awning per bay, the building's name) and the others our own (a lettered sign per shop and blade signs).
static var kit_mix_blocks := true

## Fictional shops for the ordinary shop lots: [kind for the interiors, name pattern (%s = a family name)].
const TOWN_TRADES := [["bakery", "%s's Bakery"], ["bookshop", "%s Books"], ["tailor", "%s & Son Tailors"], ["florist", "%s Flowers"],
	["barber", "%s's Barber Shop"], ["tea room", "The %s Tea Room"], ["sweet shop", "%s's Sweets"], ["cobbler", "%s Boot Repairs"],
	["candle shop", "%s Wick & Wax"], ["wool shop", "%s Wool & Yarn"], ["clockmaker", "%s Clocks"], ["pottery", "%s Pottery"],
	["gift shop", "%s's Gifts"], ["apothecary", "%s Apothecary"], ["stationer", "%s Paper & Ink"], ["antiques", "%s Antiques"],
	["cheese shop", "%s's Cheese Cellar"], ["music shop", "%s Music"], ["photo studio", "%s Portraits"], ["hat shop", "%s's Hats"],
	["jeweller", "%s Jewellers"], ["pet shop", "%s's Pets"], ["ski repair", "%s Ski & Sled"], ["laundry", "%s Wash House"]]
const TOWN_NAMES := ["Marlow", "Fennick", "Brindle", "Hollis", "Tansy", "Larch", "Pettigrew", "Ashby", "Wren", "Thackeray", "Juniper",
	"Bellweather", "Quill", "Sorrel", "Dunmore", "Hartley", "Frost", "Emberly", "Winterbourne", "Pike", "Morrow", "Alder", "Finch",
	"Garnet", "Oakes", "Thistle", "Calloway", "Birchall", "Nettle", "Rook", "Sable"]
const CITY_TRADES := [["cafe", "%s Cafe"], ["deli", "%s Deli"], ["record shop", "%s Records"], ["pharmacy", "%s Pharmacy"],
	["camera shop", "%s Camera"], ["noodle bar", "%s Noodles"], ["launderette", "%s Laundry"], ["bookshop", "%s Books"],
	["florist", "%s Blooms"], ["tailor", "%s Tailoring"], ["shoe shop", "%s Shoes"], ["bike shop", "%s Cycles"], ["game shop", "%s Games"],
	["optician", "%s Optics"], ["tea shop", "%s Tea"], ["bagel shop", "%s Bagels"], ["print shop", "%s Print"], ["travel agent", "%s Travel"],
	["barber", "%s Cuts"], ["grocer", "%s Grocer"]]
const CITY_NAMES := ["Northlight", "Kestrel", "Evergreen", "Silverrun", "Lantern", "Tinsel", "Polaris", "Snowcap", "Maple", "Comet",
	"Harbour", "Cinder", "Aurora", "Pinecone", "Glimmer", "Juniper", "Starling", "Icicle", "Copper", "Mistral", "Beacon", "Willow",
	"Garland", "Summit", "Ember", "Fable", "Drift", "Hazel", "Onyx", "Clover", "Borealis", "Tundra", "Velvet", "Sparrow", "Quartz",
	"Nimbus", "Cedar"]

## Fictional firms in the workshop halls of Motor Mile and the Works.
const WORK_TRADES := [["garage", "%s Motors"], ["tyre shop", "%s Tyres & Exhausts"], ["body shop", "%s Body Works"], ["timber yard", "%s Timber"],
	["feed store", "%s Feed & Grain"], ["plumber", "%s Plumbing Supply"], ["sign maker", "%s Signs"], ["joinery", "%s Joinery"],
	["machine shop", "%s Machine Shop"], ["snowplough depot", "%s Plough & Grit"], ["haulage", "%s Haulage"], ["boat store", "%s Boats & Sleds"],
	["welding", "%s Welding"], ["brewery", "%s Brewing Co."], ["printing", "%s Print Works"]]
const WORK_NAMES := ["Ridgeback", "Halvorsen", "Ironbark", "Tamarack", "Brightwater", "Cobalt", "Grizzly", "Lindqvist", "Northgate", "Redcliff",
	"Stonebridge", "Whitepine", "Ashgrove", "Kettle Creek", "Bramble"]

static var _kit_cache: Dictionary = {}
static var _shop_index: Dictionary = {}     # lot id -> its place in the list of ordinary shop / block lots
const FARM := "res://assets/models/cartoon/quaternius-farm-buildings/"


## The same call as plan_lots.gd build(root): one loop fills every lot.
static func build(root: Node3D) -> void:
	(load("res://scripts/mapplan/plan_lots.gd") as GDScript).call("build", root)


# ============================================================================================ the one seam for front parts
## Attaches the front parts of one building. b: {kind ("house", "cottage", "shop", "block", "big"), n (the
## lot's number), st (the building's own SurfaceTool, building space: +Z is the street), rng, and per kind:
## house: info (HouseKit's answer), hx (the house node's place in the world);
## shop / block / big: W, D, H, zf (front wall), zb, cz, y0 (floor), g (ground floor height), u (upper floor
## height), floors, wall, trim, acc, roofc, top (y of the roof edge), style}.
## Returns what the front tells the rest: {sign (Transform3D of the board a sign goes on), sign_size, door}.
static func dress_front(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var kind := String(b.get("kind", ""))
	if kit_facade.has(kind) or (kit_mix_blocks and kind == "block" and s.n % 2 == 0):
		var fronts := _kit("fronts.gd")
		if fronts != null:
			return _front_kit(cell, s, b, fronts)
	match kind:
		"house":
			return _front_house(cell, s, b)
		"cottage":
			return _front_cottage(cell, s, b)
		"shop":
			return _front_shop(cell, s, b)
		"block":
			return _front_block(cell, s, b)
		"big":
			return _front_big(cell, s, b)
	return {}


## One file of the art seat's kit ("fronts.gd", "signs.gd") or null when it is not in this checkout or does
## not compile. Its functions are called by name, so nothing here depends on it at load time.
static func _kit(file: String) -> GDScript:
	if not _kit_cache.has(file):
		var scr: GDScript = null
		if ResourceLoader.exists(KIT_DIR + file):
			scr = load(KIT_DIR + file) as GDScript
			if scr != null and not scr.can_instantiate():
				scr = null
		_kit_cache[file] = scr
	return _kit_cache[file]


## The fictional shop on an ordinary shop lot, or in bay `bay` of a downtown block: {name, kind}. Every lot gets
## another pairing of family name and trade (the two lists have no common divisor), the same on every PC.
static func shop_name(s: Site, bay: int = -1) -> Dictionary:
	if _shop_index.is_empty():
		var i := 0
		var j := 0
		for lot: Dictionary in MapPlan.lots():
			if String(lot.get("use", "")).begins_with("place:"):
				continue
			if String(lot["kind"]) == "shop":
				_shop_index[String(lot["id"])] = i
				i += 1
			elif String(lot["kind"]) == "block":
				_shop_index[String(lot["id"])] = j
				j += 1
	var idx := int(_shop_index.get(s.id, 0))
	if bay < 0:
		var tr: Array = TOWN_TRADES[idx % TOWN_TRADES.size()]
		return {"name": String(tr[1]) % String(TOWN_NAMES[(idx * 7 + 3) % TOWN_NAMES.size()]), "kind": String(tr[0])}
	var k := idx * 4 + bay
	var ct: Array = CITY_TRADES[(k * 3 + 1) % CITY_TRADES.size()]
	return {"name": String(ct[1]) % String(CITY_NAMES[k % CITY_NAMES.size()]), "kind": String(ct[0])}


## The firm in a workshop hall: {name, kind}, from the lot's number (the same on every PC).
static func work_name(s: Site) -> Dictionary:
	var k := absi(s.n) + int(s.id.hash() % 97)
	var tr: Array = WORK_TRADES[k % WORK_TRADES.size()]
	return {"name": String(tr[1]) % String(WORK_NAMES[(k * 7 + 2) % WORK_NAMES.size()]), "kind": String(tr[0])}


## A house number where a front wants one: the kit's enamel plate, or a small dark plate with a label.
static func _number_plate(cell: Cell, s: Site, at: Vector3, big_plate: bool = false) -> void:
	var text := str(int(s.d.get("number", 0)))
	var signs: GDScript = _kit("signs.gd") if KIT_SIGNS else null
	if signs != null:
		signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, at), "number", text, {"n": s.n, "h": 0.34 if big_plate else 0.24})
		return
	cell.box(Cell.DRY, Vector3(0.62 if big_plate else 0.4, 0.4 if big_plate else 0.28, 0.04), Transform3D(s.basis(), s.at(at + Vector3(0, 0, 0.02))), DARK)
	cell.label(Transform3D(s.basis(), s.at(at + Vector3(0, 0, 0.05))), text, 56 if big_plate else 36, Color("#f6f3ea"))


## The kit's whole recipe on one of our plain shells (shop house, block, workshop): door, shop windows, awning,
## signs with the shop's name, upper windows, cornice, roof clutter, pieces on the pavement.
static func _front_kit(cell: Cell, s: Site, b: Dictionary, fronts: GDScript) -> Dictionary:
	var W := float(b["W"])
	var D := float(b["D"])
	var H := float(b["H"])
	var zf := float(b["zf"])
	var y0 := float(b["y0"])
	var kind := String(b["kind"])
	var shop: Dictionary = {}
	match kind:
		"shop":
			shop = shop_name(s)
		"big":
			shop = work_name(s)
		"block":
			var word: String = ["Hotel", "Building", "Apartments", "House", "Lofts", "Chambers", "Court"][(s.n / 3) % 7]
			shop = {"name": "%s %s" % [String(CITY_NAMES[(s.n * 5 + 2) % CITY_NAMES.size()]), word], "kind": "flats"}
	var xf := s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0, float(b["cz"])))
	var opts := {"facade": true, "wall_h": H, "sign": String(shop.get("name", "")), "number": str(int(s.d.get("number", 0))),
		"yard": maxf(0.0, s.front_z - zf - 0.2), "chimney": true}
	fronts.call("add", cell.surf(Cell.BODY), xf, Vector3(W, H, D), kind, int(b["n"]), opts)
	return {"door": Vector3(0, y0, zf), "sign": s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + 3.3, zf + 0.1)), "sign_size": Vector2(W - 0.7, 0.62),
		"shop": shop, "shops": [shop] if kind == "block" else [], "name": String(shop.get("name", "")) if kind == "block" else "", "by_kit": true}


# ============================================================================================ small helpers
static func _b(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	Props.vc_box(st, size, Transform3D(Basis.IDENTITY, c), col)


static func _glow(rng: RandomNumberGenerator, lit: float = 0.7) -> Color:
	var c := Color(String(HouseKit.GLOWS[rng.randi() % HouseKit.GLOWS.size()]))
	c.a = 1.0 if rng.randf() < lit else 0.0
	return c


## A plain window on a wall: a frame, a sill and a pane (face: 0 front, 1 back, 2 right, 3 left).
static func _plain_win(st: SurfaceTool, glass: SurfaceTool, hx: Transform3D, p: Vector3, face: int, w: float, h: float, trim: Color, glow: Color) -> void:
	var ang: float = [0.0, PI, PI * 0.5, -PI * 0.5][face]
	var f := Transform3D(Basis(Vector3.UP, ang), p)
	Props.vc_box(st, Vector3(w + 0.2, h + 0.2, 0.08), f * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02)), trim)
	Props.vc_box(st, Vector3(w + 0.36, 0.09, 0.2), f * Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.5 - 0.13, 0.08)), trim)
	HouseKit._pane(glass, hx, f * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.068)), w, h, glow)


## A sloped, striped awning: its top edge on the wall at `top`, `width` wide, reaching `out` metres.
static func _awning(st: SurfaceTool, top: Vector3, width: float, out: float, drop: float, a: Color, b: Color) -> void:
	var stripes := maxi(3, int(roundf(width / 0.62)) | 1)
	var sw := width / float(stripes)
	var ln := sqrt(out * out + drop * drop)
	var ang := atan2(drop, out)
	for i in stripes:
		var x := top.x - width * 0.5 + sw * (float(i) + 0.5)
		var col := a if i % 2 == 0 else b
		Props.vc_box(st, Vector3(sw, 0.05, ln), Transform3D(Basis(Vector3.RIGHT, ang), Vector3(x, top.y - drop * 0.5, top.z + out * 0.5)), col)
		_b(st, Vector3(x, top.y - drop - 0.09, top.z + out), Vector3(sw, 0.2, 0.04), col)
	for sx: float in [-1.0, 1.0]:
		Props.vc_beam(st, Vector3(top.x + sx * width * 0.5, top.y - drop, top.z + out), Vector3(top.x + sx * width * 0.5, top.y - drop - 0.25, top.z), 0.04, Color("#3a3f4a"))


static func _wreath(cell: Cell, hx: Transform3D, door: Vector3, kind: int, cols: Array) -> void:
	var wc := Vector3(door.x, door.y + 1.62, door.z + 0.16)
	if kind == 3:
		cell.box(Cell.DRY, Vector3(0.16, 2.08, 0.03), hx * Transform3D(Basis.IDENTITY, Vector3(door.x, door.y + 1.05, door.z + 0.125)), Color("#c8362d"))
		cell.box(Cell.DRY, Vector3(1.0, 0.16, 0.03), hx * Transform3D(Basis.IDENTITY, Vector3(door.x, door.y + 1.3, door.z + 0.125)), Color("#c8362d"))
		_bow(cell, hx, Vector3(door.x, door.y + 1.3, door.z + 0.16), Color("#e0b84a"))
		return
	var ring := Color("#2f6b3a") if kind != 2 else Color("#dfeaf0")
	for i in 10:
		var a := TAU * float(i) / 10.0
		cell.box(Cell.DRY, Vector3(0.2, 0.15, 0.12), hx * Transform3D(Basis(Vector3(0, 0, 1), a), wc + Vector3(cos(a), sin(a), 0) * 0.33), ring.darkened(0.12 * float(i % 2)))
		if kind == 1 and i % 2 == 0:
			cell.bulb(hx * (wc + Vector3(cos(a) * 0.33, sin(a) * 0.33, 0.09)), String(cols[(i / 2) % cols.size()]), 0.7)
	var bow_col: Color = [Color("#c8362d"), Color("#e0b84a"), Color("#3b6fb5")][kind]
	_bow(cell, hx, wc + Vector3(0, -0.33, 0.07), bow_col)


static func _bow(cell: Cell, hx: Transform3D, c: Vector3, col: Color) -> void:
	cell.box(Cell.DRY, Vector3(0.12, 0.12, 0.08), hx * Transform3D(Basis.IDENTITY, c), col)
	for sx: float in [-1.0, 1.0]:
		cell.box(Cell.DRY, Vector3(0.22, 0.13, 0.05), hx * Transform3D(Basis(Vector3(0, 0, 1), sx * 0.35), c + Vector3(sx * 0.15, 0.03, 0)), col)
		cell.box(Cell.DRY, Vector3(0.07, 0.24, 0.04), hx * Transform3D(Basis(Vector3(0, 0, 1), sx * 0.3), c + Vector3(sx * 0.08, -0.16, 0)), col.darkened(0.15))


## One string of bulbs from a to b (building space). Returns the running colour counter.
static func _string(cell: Cell, hx: Transform3D, a: Vector3, b: Vector3, p: Dictionary, cols: Array, k: int, spacing: float) -> int:
	var length := a.distance_to(b)
	var cnt := maxi(2, int(length / spacing))
	var swags := maxf(1.0, roundf(length / 2.2))
	for i in cnt + 1:
		var t := float(i) / float(cnt)
		var pos := a.lerp(b, t)
		match int(p.rhythm):
			1:
				if i % 3 == 2:
					continue
			2:
				pos.y -= 0.26 * absf(sin(t * PI * swags))
		var col := String(cols[k % cols.size()])
		k += 1
		cell.bulb(hx * pos, col, 1.0)
		if int(p.light) == 2:
			var drops: int = [1, 2, 1, 3, 1, 2][i % 6]
			for d in drops:
				cell.bulb(hx * (pos - Vector3(0, 0.16 * float(d + 1), 0)), col, 0.7)
	return k


## A green garland hanging between two hooks, with a bow at each end and a few lights.
static func _swag(cell: Cell, hx: Transform3D, a: Vector3, b: Vector3, sag: float, cols: Array, k: int) -> void:
	var prev := a
	for i in range(1, 5):
		var t := float(i) / 4.0
		var pt := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		cell.beam(Cell.DRY, hx * prev, hx * pt, 0.13, Color("#2f6b3a").darkened(0.1 * float(i % 2)))
		if i < 4:
			cell.bulb(hx * (pt + Vector3(0, 0, 0.08)), String(cols[(k + i) % cols.size()]), 0.8)
		prev = pt
	_bow(cell, hx, a + Vector3(0, 0, 0.08), Color("#c8362d"))
	_bow(cell, hx, b + Vector3(0, 0, 0.08), Color("#c8362d"))


# ============================================================================================ houses
## The side (+1 / -1 along the lot's x) on which house number n of HouseKit expects its driveway.
static func _kit_side(n: int) -> float:
	var hp := HouseKit.plan(n)
	var mir := -1.0 if bool(hp.mirror) else 1.0
	return -mir if int(hp.type) == 0 else mir


static func house(cell: Cell, s: Site) -> void:
	var n := s.n
	if n % 6 == 4 and s.kind == "house":
		_cottage(cell, s)
		return
	# the plan says on which side of the lot the driveway runs: take the mirror image of the house that has its
	# garage (or its free side) there. 22 further on in HouseKit's table is the same body type, mirrored.
	var want := 1.0 if (n / 2) % 2 == 0 else -1.0
	if s.has_drive:
		want = 1.0 if s.drive_b.x >= s.cx else -1.0
	if _kit_side(n) != want:
		n += 22
	var hp := HouseKit.plan(n)
	var type := int(hp.type)
	# the body stands at the front of the building box (a front yard of about six metres, the porch near the
	# sidewalk); its steps reach just past the box's front, still on the level pad
	var oz: float = [1.5, 1.35, 1.75, 1.0, 1.35][type]
	# 2 cm up: HouseKit's foundation top (0.3 m) then stands clearly above the audit's 0.3 m "buried" line
	var hx := s.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, oz))
	var info := HouseKit.build(cell.node, hx.origin, s.yaw, n, cell.glass_tool())
	var node: Node3D = info.node
	node.name = "House_" + s.id
	var body := node.get_node_or_null("Body") as MeshInstance3D
	if body != null:
		cell.add_mesh(Cell.BODY, body.mesh, node.transform)
		node.remove_child(body)
		body.free()
	var door: Vector3 = info.door
	var size: Vector3 = info.size
	s.h = {
		"door": Vector3(door.x, 0.0, door.z + oz),
		"path_z": float(info.get("path_z", door.z + 1.65)) + oz,
		"wall_z": door.z + oz,
		"side": want,
		"garage": info.has("garage_z"),
		"drive_x": float(info.drive_x),
		"garage_z": float(info.get("garage_z", 0.0)) + oz,
		"w": size.x,
		"type": type,
		"back_z": oz - size.z * 0.5,
	}
	dress_front(cell, s, {"kind": "house", "n": n, "info": info, "hx": hx})
	_skirt(cell, s, 0.0, oz, size.x, size.z)     # under the house's walls
	_house_more(cell, s, hp, info, oz)
	var family := String(FAMILY[type])
	if type == 2 and not bool(hp.tall):
		family = "small house"
	# the door is recorded at the foot of its steps, on the ground: from there the walk to the sidewalk is free
	s.note(family, Vector3(door.x, 0.05, float(s.h["path_z"]) + 0.15), Vector3(size.x, HouseKit.FOUND_Y + size.y, size.z),
		{"units": int(info.get("units", 1)), "type": String(HouseKit.TYPE_NAMES[type])})


## Every sixth house is the rounded storybook cottage (Tiny Treats, CC0): one shared model, its door in the
## middle of its front, steps up to it.
static func _cottage(cell: Cell, s: Site) -> void:
	var n := s.n
	var sc := 1.22 + 0.04 * float(n % 3)
	var oz := 0.55
	var hx := s.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, oz))
	cell.big_model(COTTAGE, Transform3D(s.basis().scaled(Vector3.ONE * sc), hx.origin))
	Props.collider_box(Vector3(5.8 * sc, 6.0 * sc, 5.3 * sc), hx * Transform3D(Basis.IDENTITY, Vector3(0, 3.0 * sc - 0.3, 0.3 * sc)), cell.node)
	var door_z := 2.95 * sc
	var side := 1.0 if (n / 2) % 2 == 0 else -1.0
	if s.has_drive:
		side = 1.0 if s.drive_b.x >= s.cx else -1.0
	s.h = {"door": Vector3(0, 0, door_z + oz), "path_z": 4.32 * sc + oz + 0.05, "wall_z": 2.6 * sc + oz, "side": side, "garage": false,
		"drive_x": side * 6.0, "garage_z": 0.0, "w": 5.9 * sc, "type": 5}
	dress_front(cell, s, {"kind": "cottage", "n": n, "hx": hx, "scale": sc})
	_skirt(cell, s, 0.0, oz + 0.3 * sc, 5.6 * sc, 5.0 * sc)
	_garage(cell, s, HouseKit.plan(n))
	s.note("small house", Vector3(0, 0.05, 4.32 * sc + oz + 0.2), Vector3(5.9 * sc, 5.6 * sc, 6.5 * sc), {"type": "storybook cottage"})


## A building's foundation: a block from `depth` below the floor up to 0.5 m above it, set 5 cm inside the walls
## (so above the floor it is hidden in them), and a thin visible stone plinth round the foot of the walls.
## The block's top stands well above the ground, so the audit sees a foundation, not a buried thing.
static func _found(st: SurfaceTool, cx: float, cz: float, w: float, d: float, floor_y: float, depth: float, plinth := true) -> void:
	var top := floor_y + 0.5
	var bottom := floor_y - depth
	_b(st, Vector3(cx, (top + bottom) * 0.5, cz), Vector3(w - 0.1, top - bottom, d - 0.1), STONE)
	if plinth:
		_b(st, Vector3(cx, floor_y - 0.08, cz), Vector3(w + 0.12, 0.2, d + 0.12), STONE)


## A stone plinth under a footprint (lot frame: middle cx / cz, size w x d) from the floor down to below the lowest
## ground under it, so no wall, porch or step can hang in the air where a pad is not level or a porch reaches past
## it. Nothing is added where the ground under the footprint is level with the floor.
static func _skirt(cell: Cell, s: Site, cx: float, cz: float, w: float, d: float) -> void:
	var lo := INF
	for sx: float in [-0.5, 0.0, 0.5]:
		for sz: float in [-0.5, 0.0, 0.5]:
			lo = minf(lo, s.g(cx + sx * w, cz + sz * d).y)
	var low := lo - s.xf.origin.y
	if low > -0.3:
		return
	var top := 0.5          # up inside the walls: hidden there, and plainly a foundation (not a buried thing)
	var bottom := low - 0.35
	cell.box(Cell.BODY, Vector3(w - 0.1, top - bottom, d - 0.1), s.xf * Transform3D(Basis.IDENTITY, Vector3(cx, (top + bottom) * 0.5, cz)), STONE.darkened(0.05))


## What makes a house lot full from above: a one-storey back wing (an L from above) on the side away from the
## driveway, and a garage at the end of the driveway where the house has none of its own.
static func _house_more(cell: Cell, s: Site, hp: Dictionary, info: Dictionary, oz: float) -> void:
	var type := int(hp.type)
	var size: Vector3 = info.size
	var side := float(s.h.get("side", 1.0))
	var wall := Color(String(HouseKit.WALLS[int(hp.wall)]))
	var roofc := Color(String(HouseKit.ROOFS[int(hp.roof)]))
	var trim := Color(String(HouseKit.TRIMS[int(hp.trim)]))
	var y0 := HouseKit.FOUND_Y
	if type == 0 or type == 1 or type == 3:
		var st := Props.vc_begin()
		var glass := cell.glass_tool()
		var ew := clampf(size.x * 0.55, 4.2, 6.4)
		var ed := 3.4
		var ex := -side * (size.x * 0.5 - ew * 0.5)
		var back := oz - size.z * 0.5
		var ez := back - ed * 0.5 + 0.05
		var eh := 2.8
		_found(st, ex, ez, ew, ed, y0, 1.1)
		_b(st, Vector3(ex, y0 + eh * 0.5, ez), Vector3(ew, eh, ed), wall)
		_b(st, Vector3(ex, y0 + eh - 0.06, ez), Vector3(ew + 0.1, 0.12, ed + 0.1), trim)
		HouseKit._roof(st, Transform3D(Basis.IDENTITY, Vector3(ex, y0 + eh, ez)), ew, ed, 1.1, false, roofc, wall, trim, 0.3)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5113 * (s.n + 9)
		_plain_win(st, glass, s.xf, Vector3(ex - ew * 0.2, y0 + 1.55, ez - ed * 0.5), 1, 1.2, 1.1, trim, _glow(rng, 0.6))
		_b(st, Vector3(ex + ew * 0.25, y0 + 1.05, ez - ed * 0.5 - 0.04), Vector3(0.95, 2.1, 0.1), Color(String(HouseKit.DOORS[int(hp.door)])).darkened(0.2))
		_b(st, Vector3(ex + ew * 0.25, y0 * 0.5 - 0.2, ez - ed * 0.5 - 0.6), Vector3(1.6, y0 + 0.4, 1.1), Color("#8a6a4c"))
		_plain_win(st, glass, s.xf, Vector3(ex - side * ew * 0.5, y0 + 1.55, ez), 3 if side > 0.0 else 2, 1.1, 1.1, trim, _glow(rng, 0.5))
		cell.add_mesh(Cell.BODY, st.commit(), s.xf)
		_skirt(cell, s, ex, ez, ew, ed)
		Props.collider_box(Vector3(ew, eh + 1.0, ed), s.xf * Transform3D(Basis.IDENTITY, Vector3(ex, y0 + eh * 0.5, ez)), cell.node)
	if not info.has("garage_z"):
		_garage(cell, s, hp)


## A garage at the end of the plan's driveway, its door to the street, on a stone base that takes up the slope.
## Tells the yard (s.h) where it stands so the driveway car parks in front of it.
static func _garage(cell: Cell, s: Site, hp: Dictionary) -> void:
	if not s.has_drive or s.kind != "house":
		return
	var gw := 3.9
	var gd := 6.2
	var gh := 2.7
	var gx := s.drive_b.x
	gx = clampf(gx, s.cx - s.hw + gw * 0.5 + 0.35, s.cx + s.hw - gw * 0.5 - 0.35)
	var gz := s.drive_b.y - gd * 0.5
	if gz - gd * 0.5 < s.back_z + 1.0:
		return
	# never into the house: where the driveway ends too close beside it, the lot gets no garage
	var house_half := float(s.h.get("w", 10.0)) * 0.5 + 0.4
	var house_back := float(s.h.get("back_z", -5.0)) - 0.6
	if absf(gx) - gw * 0.5 < house_half and gz + gd * 0.5 > house_back:
		return
	var lo := INF
	var hi := -INF
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			var gy := s.g(gx + sx * gw * 0.5, gz + sz * gd * 0.5).y
			lo = minf(lo, gy)
			hi = maxf(hi, gy)
	if hi - lo > 0.9:
		return      # a yard this steep gets no garage: its floor would hang over the slope
	var floor_y := hi + 0.08 - s.xf.origin.y          # in the lot's frame (its origin is the pad's floor)
	var wall := Color(String(HouseKit.WALLS[int(hp.wall)])).darkened(0.04)
	var roofc := Color(String(HouseKit.ROOFS[int(hp.roof)]))
	var trim := Color(String(HouseKit.TRIMS[int(hp.trim)]))
	var st := Props.vc_begin()
	var base_h := hi - lo + 0.5
	_found(st, gx, gz, gw, gd, floor_y, base_h)
	_b(st, Vector3(gx, floor_y + gh * 0.5, gz), Vector3(gw, gh, gd), wall)
	var gable := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gx, floor_y + gh, gz))
	HouseKit._roof(st, gable, gd, gw, 1.3, false, roofc, wall, trim, 0.25)
	# the up-and-over door with its panels, a frame, a lamp over it, a small side window
	var zf := gz + gd * 0.5
	_b(st, Vector3(gx, floor_y + 1.1, zf + 0.02), Vector3(gw - 0.5, 2.2, 0.08), Color("#efe9dc").darkened(0.05 * float(s.n % 3)))
	for i in 4:
		_b(st, Vector3(gx, floor_y + 0.35 + 0.52 * float(i), zf + 0.07), Vector3(gw - 0.6, 0.05, 0.03), Color("#c9c2b4"))
	_b(st, Vector3(gx, floor_y + 2.28, zf + 0.05), Vector3(gw - 0.3, 0.14, 0.12), trim)
	for sx: float in [-1.0, 1.0]:
		_b(st, Vector3(gx + sx * (gw * 0.5 - 0.2), floor_y + 1.15, zf + 0.05), Vector3(0.14, 2.3, 0.12), trim)
	_b(st, Vector3(gx, floor_y + 2.45, zf + 0.12), Vector3(0.16, 0.16, 0.14), DARK)
	cell.bulb(s.at(Vector3(gx, floor_y + 2.36, zf + 0.22)), "#ffd9a0", 1.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207 * (s.n + 5)
	var out_side := 1.0 if gx > s.cx else -1.0
	_plain_win(st, cell.glass_tool(), s.xf, Vector3(gx + out_side * gw * 0.5, floor_y + 1.5, gz), 2 if out_side > 0.0 else 3, 1.0, 0.8, trim, _glow(rng, 0.3))
	cell.add_mesh(Cell.BODY, st.commit(), s.xf)
	Props.collider_box(Vector3(gw, gh + 1.2, gd), s.xf * Transform3D(Basis.IDENTITY, Vector3(gx, floor_y + gh * 0.5 + 0.3, gz)), cell.node)
	s.h["det_garage"] = true
	s.h["det_garage_x"] = gx
	s.h["det_garage_z"] = zf


## Christmas on the house itself, chosen by the lot's number (the choices are HouseDecor.plan's, so neighbours
## never match): light strings on the eaves, lights round the door, a porch lamp, wreath or ribbon, candles in
## the windows, a garland on the porch rail. (Porch, steps, chimney, frames and shutters are HouseKit's.)
static func _front_house(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var info: Dictionary = b["info"]
	var hx: Transform3D = b["hx"]
	var p := HouseDecor.plan(s.n)
	var node: Node3D = info.node
	var m: Dictionary = node.get_meta("home", {})
	var floor_y := float(m.get("floor_y", HouseKit.FOUND_Y))
	var door: Vector3 = info.door
	var cols: Array = HouseDecor.LIGHT_COLS[int(p.light)]
	var k := 0
	for e: Array in info.get("eaves", []):
		k = _string(cell, hx, e[0], e[1], p, cols, k, 0.5)
	if bool(p.door_lights):
		var dl := Vector3(door.x - 0.78, floor_y, door.z + 0.14)
		var dr := Vector3(door.x + 0.78, floor_y, door.z + 0.14)
		var even := {"light": 0 if int(p.light) == 2 else int(p.light), "rhythm": 0}
		k = _string(cell, hx, dl, dl + Vector3(0, 2.38, 0), even, cols, k, 0.4)
		k = _string(cell, hx, dl + Vector3(0, 2.38, 0), dr + Vector3(0, 2.38, 0), even, cols, k, 0.4)
		k = _string(cell, hx, dr + Vector3(0, 2.38, 0), dr, even, cols, k, 0.4)
	var lamp_side := -1.0 if float(info.drive_x) < door.x else 1.0
	cell.box(Cell.DRY, Vector3(0.14, 0.2, 0.14), hx * Transform3D(Basis.IDENTITY, Vector3(door.x + lamp_side * 0.95, floor_y + 2.05, door.z + 0.12)), DARK)
	cell.bulb(hx * Vector3(door.x + lamp_side * 0.95, floor_y + 1.92, door.z + 0.14), "#ffd9a0", 1.4)
	_wreath(cell, hx, Vector3(door.x, floor_y, door.z), int(p.wreath), cols)
	# the house number on the wall beside the door, on the side away from the lamp, where no window is
	var plate := Vector3(door.x - lamp_side * 1.0, floor_y + 1.55, door.z + 0.03)
	var clear := true
	for wv: Vector3 in info.get("windows", []):
		if absf(wv.x - plate.x) < 1.0 and absf(wv.z - door.z) < 0.4 and absf(wv.y - plate.y) < 1.2:
			clear = false
	if clear:
		_number_plate(cell, s, (s.xf.affine_inverse() * hx) * plate)
	if int(p.candles) > 0:
		for wv: Vector3 in info.get("windows", []):
			var offs: Array = [0.0] if int(p.candles) == 1 else [-0.22, 0.0, 0.22]
			for ox: float in offs:
				var ch := 0.2 if ox != 0.0 or int(p.candles) == 1 else 0.3
				cell.box(Cell.DRY, Vector3(0.05, ch, 0.05), hx * Transform3D(Basis.IDENTITY, wv + Vector3(ox, -0.09 + ch * 0.5, -0.06)), Color("#f4ecd8"))
				cell.bulb(hx * (wv + Vector3(ox, -0.09 + ch + 0.06, -0.06)), "#ffb347", 0.55)
	var porch: Array = info.get("porch", [])
	if porch.size() >= 3:
		var pw := float(porch[0])
		var x := -pw * 0.5 + 0.15
		while x < pw * 0.5 - 0.6:
			var x2 := minf(x + 1.45, pw * 0.5 - 0.15)
			if not (x < 1.1 and x2 > -1.1):
				_swag(cell, hx, Vector3(x, float(porch[2]), float(porch[1]) + 0.1), Vector3(x2, float(porch[2]), float(porch[1]) + 0.1), 0.26, cols, k)
				k += 1
			x = x2
	elif s.n % 4 == 1:
		_swag(cell, hx, Vector3(door.x - 0.95, floor_y + 2.5, door.z + 0.16), Vector3(door.x + 0.95, floor_y + 2.5, door.z + 0.16), 0.22, cols, k)
	# one cosy thing by the front wall on the side away from the door (the art seat's pieces), where the front is flat
	var fronts: GDScript = _kit("fronts.gd") if KIT_PIECES else null
	var type := int(info.get("type", 0))
	if fronts != null and (type == 0 or type == 1):      # (townhouses have a door at every unit: no free side)
		var size: Vector3 = info.size
		var free_side := -1.0 if door.x > 0.0 else 1.0
		var piece := String(["woodpile", "bench", "barrel", "potted_fir", "bins", "woodpile", "potted_fir"][s.n % 7])
		var wf := hx * Transform3D(Basis.IDENTITY, Vector3(free_side * (size.x * 0.5 - 1.1), 0.0, door.z + (0.26 if piece == "woodpile" else 0.5)))
		fronts.call(piece, cell.surf(Cell.FRONT), wf, s.n)
	return {"door": door}


static func _front_cottage(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var hx: Transform3D = b["hx"]
	var sc := float(b["scale"])
	var p := HouseDecor.plan(s.n)
	var cols: Array = HouseDecor.LIGHT_COLS[int(p.light)]
	var even := {"light": 0 if int(p.light) == 2 else int(p.light), "rhythm": 0}
	var door_z := 2.95 * sc
	var floor_y := 0.4 * sc
	var dl := Vector3(-0.98 * sc, floor_y, door_z + 0.1)
	var dr := Vector3(0.98 * sc, floor_y, door_z + 0.1)
	var up := Vector3(0, 2.62 * sc, 0)
	var k := _string(cell, hx, dl, dl + up, even, cols, 0, 0.4)
	k = _string(cell, hx, dl + up, dr + up, even, cols, k, 0.4)
	k = _string(cell, hx, dr + up, dr, even, cols, k, 0.4)
	cell.bulb(hx * Vector3(1.25 * sc, floor_y + 2.0 * sc, door_z + 0.1), "#ffd9a0", 1.4)
	return {"door": Vector3(0, floor_y, door_z)}


# ============================================================================================ town-house rows
## A row of four town houses on a "block" lot in a neighbourhood (Main Street in Maple Hill and Riverside):
## each its own colour, two or three floors, its own door with a stoop, lights on the eaves and a wreath; a low
## front fence with a gate at every door; four number plates (12A..12D). The body parts are HouseKit's.
static func row(cell: Cell, s: Site) -> void:
	var n := s.n
	var hp := HouseKit.plan(n)
	var units := 4
	var W := minf(s.bw, 22.0) - 0.4
	var uw := W / float(units)
	var d := 8.0 + 0.5 * float(n % 3)
	var oz := s.bd * 0.5 - d * 0.5 - 1.6          # the stoops and a strip of front garden stay in the box
	var hx := s.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, oz))
	var st := Props.vc_begin()
	var glass := cell.glass_tool()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7411 * (n + 13)
	var trim := Color(String(HouseKit.TRIMS[int(hp.trim)]))
	var roof := Color(String(HouseKit.ROOFS[int(hp.roof)]))
	var y0 := HouseKit.FOUND_Y
	var zf := d * 0.5
	var doors: Array = []
	var top := 0.0
	var dp := HouseDecor.plan(n)
	var cols: Array = HouseDecor.LIGHT_COLS[int(dp.light)]
	for u in units:
		var ux := -W * 0.5 + uw * (float(u) + 0.5)
		var floors := 3 if (n + u * 2) % 3 == 0 else 2
		var h := 2.9 * float(floors)
		top = maxf(top, h)
		var uwall := Color(String(HouseKit.WALLS[(int(hp.wall) + u * 3) % HouseKit.WALLS.size()]))
		var udoor := Color(String(HouseKit.DOORS[(int(hp.door) + u * 3) % HouseKit.DOORS.size()]))
		var mir := 1.0 if u % 2 == 0 else -1.0
		HouseKit._body(st, ux, 0.0, uw, d, h, uwall, trim, u == 0, u == units - 1)
		var ddx := ux - uw * 0.24 * mir
		HouseKit._door(st, ddx, zf, udoor, trim)
		doors.append(ddx)
		var shut := udoor.lerp(roof, 0.35)
		HouseKit._win(st, glass, hx, Vector3(ux + uw * 0.22 * mir, y0 + 1.5, zf), 0, 1.2, 1.5, trim, shut, (n + u) % 2 == 0, _glow(rng), [])
		for f in range(1, floors):
			for wx: float in [-0.22, 0.22]:
				HouseKit._win(st, glass, hx, Vector3(ux + uw * wx, y0 + 1.5 + 2.9 * float(f), zf), 0, 1.0, 1.4, trim, shut, false, _glow(rng), [])
				HouseKit._win(st, glass, hx, Vector3(ux + uw * wx, y0 + 1.5 + 2.9 * float(f), -zf), 1, 1.0, 1.4, trim, shut, false, _glow(rng), [])
		HouseKit._win(st, glass, hx, Vector3(ux, y0 + 1.5, -zf), 1, 1.3, 1.3, trim, shut, false, _glow(rng), [])
		# a gable to the street on two-floor houses, a flat roof behind a cornice on three-floor ones
		if floors == 2:
			HouseKit._roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(ux, y0 + h, 0)), d, uw, 1.6, false, roof.lerp(uwall, 0.12 * float(u)), uwall, trim, 0.2)
		else:
			_b(st, Vector3(ux, y0 + h + 0.06, 0), Vector3(uw, 0.12, d), Color("#4a4d55"))
			_b(st, Vector3(ux, y0 + h + 0.35, zf - 0.1), Vector3(uw + 0.04, 0.7, 0.2), uwall)
			_b(st, Vector3(ux, y0 + h + 0.72, zf + 0.02), Vector3(uw + 0.2, 0.14, 0.4), trim)
		if u % 2 == 1:
			HouseKit._chimney(st, Vector3(ux - uw * 0.5, y0 + h + 0.3, -1.4), 1.8)
		# Christmas: lights along the eaves, a wreath on the door
		var ey := y0 + h - 0.15 if floors == 2 else y0 + h + 0.8
		_string(cell, hx, Vector3(ux - uw * 0.5 + 0.1, ey, zf + 0.2), Vector3(ux + uw * 0.5 - 0.1, ey, zf + 0.2), dp, cols, u * 7, 0.5)
		_wreath(cell, hx, Vector3(ddx, y0, zf), (int(dp.wreath) + u) % 4, cols)
		var lt := String(["A", "B", "C", "D"][u])
		var signs: GDScript = _kit("signs.gd") if KIT_SIGNS else null
		if signs != null:
			signs.call("add", cell.surf(Cell.FRONT), hx * Transform3D(Basis.IDENTITY, Vector3(ddx + 0.85 * (1.0 if mir < 0.0 else -1.0), y0 + 1.6, zf + 0.06)), "number",
				"%d%s" % [int(s.d.get("number", 0)), lt], {"n": n + u, "h": 0.24})
	cell.add_mesh(Cell.BODY, st.commit(), hx)
	_skirt(cell, s, 0.0, oz, W, d)
	Props.collider_box(Vector3(W, top + 2.0, d), hx * Transform3D(Basis.IDENTITY, Vector3(0, (top + 2.0) * 0.5, 0)), cell.node)
	# a low front fence along the lot's front with a gate at every door (the plan's sidewalk is beyond it)
	var gaps: Array = []
	for dx: float in doors:
		gaps.append([dx - 0.95, dx + 0.95])
	if s.has_drive:
		gaps.append_array(Fences._drive_gap(s))
	Fences._front(cell, s, s.cx - s.hw + 0.2, s.cx + s.hw - 0.2, s.front_z - 0.14, gaps, Fences.PICKET if n % 2 == 0 else Fences.LOW_WALL)
	var path_z := oz + zf + 1.65
	s.h = {"door": Vector3(float(doors[0]), 0.0, oz + zf), "path_z": path_z, "wall_z": oz + zf, "side": 1.0, "garage": false, "drive_x": 0.0,
		"garage_z": 0.0, "w": W, "type": 4, "back_z": oz - zf}
	# a shovelled path from every stoop to the sidewalk
	for dx: float in doors:
		cell.ribbon(PackedVector2Array([s.w2(dx, path_z - 0.1), s.w2(dx, s.reach(dx))]), 1.2, Color("#b7b2a9"), 0.085)
	s.note("flat", Vector3(float(doors[0]), 0.05, path_z + 0.15), Vector3(W, y0 + top, d), {"units": units, "type": "town houses", "doors": doors.size()})


# ============================================================================================ Old Town shop houses
static func shop(cell: Cell, s: Site) -> void:
	var n := s.n
	var st := Props.vc_begin()
	var glass := cell.glass_tool()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6151 * (n + 5)
	var W := minf(float([11.0, 10.2, 9.6][n % 3]), s.bw)
	var floors := 3 if (n * 3 + n / 4) % 3 == 0 else 2
	var g := 3.55                       # ground floor height
	var u := 3.0
	var H := g + u * float(floors - 1)
	var zf := s.bd * 0.5 - 0.85         # the shop front stands back from the box's front: awning and step stay on the lot
	var zb := -s.bd * 0.5 + float([0.2, 1.3, 2.4][(n / 3) % 3])
	var D := zf - zb
	var cz := (zf + zb) * 0.5
	var y0 := 0.14
	var half := W * 0.5
	var wall := Color(String(SHOP_WALLS[(n * 5) % SHOP_WALLS.size()]))
	var trim := Color(String(SHOP_TRIMS[(n + n / 3) % SHOP_TRIMS.size()]))
	var acc := Color(String(ACCENTS[(n * 3 + 1) % ACCENTS.size()]))
	var roofc := Color(String(HouseKit.ROOFS[(n * 3) % HouseKit.ROOFS.size()]))
	var style := (n * 2 + n / 5) % 4     # 0 flat with a parapet, 1 gable to the street, 2 ridge along the street, 3 false front
	var top := y0 + H
	# ---- the shell: foundation, walls, floor bands, plain windows on the sides and the back, the back door
	_found(st, 0.0, cz, W, D, y0, 1.6)
	_b(st, Vector3(0, y0 + H * 0.5, cz), Vector3(W, H, D), wall)
	for f in range(1, floors):
		_b(st, Vector3(0, y0 + g + u * float(f - 1), cz), Vector3(W + 0.14, 0.16, D + 0.14), trim)
		var wy := y0 + g + u * float(f - 1) + 1.55
		for sx: float in [-1.0, 1.0]:
			_plain_win(st, glass, s.xf, Vector3(sx * half, wy, cz + D * 0.2 * sx), 2 if sx > 0.0 else 3, 1.1, 1.4, trim, _glow(rng))
		for bx: float in [-half * 0.5, half * 0.5]:
			_plain_win(st, glass, s.xf, Vector3(bx, wy, zb), 1, 1.1, 1.4, trim, _glow(rng))
	_b(st, Vector3(half * 0.45, y0 + 1.05, zb - 0.04), Vector3(1.0, 2.1, 0.1), acc.darkened(0.3))
	_plain_win(st, glass, s.xf, Vector3(-half * 0.4, y0 + 1.7, zb), 1, 1.2, 1.2, trim, _glow(rng))
	# ---- the roof's shape
	match style:
		0:
			_b(st, Vector3(0, top + 0.06, cz), Vector3(W + 0.06, 0.12, D + 0.06), roofc)
			_b(st, Vector3(0, top + 0.5, zf - 0.13), Vector3(W + 0.1, 1.0, 0.26), wall)
			for sx: float in [-1.0, 1.0]:
				_b(st, Vector3(sx * (half - 0.11), top + 0.3, cz), Vector3(0.22, 0.6, D), wall)
			_b(st, Vector3(0, top + 0.3, zb + 0.11), Vector3(W, 0.6, 0.22), wall)
		1:
			HouseKit._roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, top, cz)), D, W, W * 0.34, false, roofc, wall, trim, 0.35)
		2:
			HouseKit._roof(st, Transform3D(Basis.IDENTITY, Vector3(0, top, cz)), W, D, 2.6, false, roofc, wall, trim, 0.35)
		_:
			_b(st, Vector3(0, top + 0.06, cz), Vector3(W + 0.06, 0.12, D + 0.06), roofc)
			_b(st, Vector3(0, top + 0.8, zf - 0.12), Vector3(W + 0.1, 1.6, 0.28), wall)
			_b(st, Vector3(0, top + 1.85, zf - 0.12), Vector3(W * 0.5, 0.5, 0.28), wall)
	# ---- the gap to the lot line on each side: a garden wall flush with the front (a gate in one of them), so
	# the shop row reads as one street front
	for sx: float in [-1.0, 1.0]:
		var gap := (s.cx + s.hw - 0.04 - half) if sx > 0.0 else (-half - (s.cx - s.hw + 0.04))
		if gap < 0.5:
			continue
		var gx := sx * (half + gap * 0.5)
		var wcol := STONE.lerp(wall, 0.35)
		_b(st, Vector3(gx, y0 - 0.25, zf - 0.17), Vector3(gap - 0.06, 1.7, 0.24), STONE)
		_b(st, Vector3(gx, y0 + 1.25, zf - 0.17), Vector3(gap, 2.5, 0.3), wcol)
		_b(st, Vector3(gx, y0 + 2.55, zf - 0.17), Vector3(gap + 0.04, 0.12, 0.42), trim)
		if (n + (1 if sx > 0.0 else 0)) % 2 == 0 and gap > 1.3:
			var gw := minf(gap - 0.5, 1.2)
			_b(st, Vector3(gx, y0 + 1.0, zf - 0.02), Vector3(gw + 0.16, 2.1, 0.06), DARK)
			_b(st, Vector3(gx, y0 + 0.98, zf + 0.01), Vector3(gw, 1.96, 0.05), Color("#7a5236"))
			for by: float in [0.5, 1.45]:
				_b(st, Vector3(gx, y0 + by, zf + 0.05), Vector3(gw - 0.1, 0.06, 0.03), DARK)
		Props.collider_box(Vector3(gap, 2.5, 0.3), s.xf * Transform3D(Basis.IDENTITY, Vector3(gx, y0 + 1.25, zf - 0.17)), cell.node)
	var b := {"kind": "shop", "n": n, "st": st, "glass": glass, "rng": rng, "W": W, "D": D, "H": H, "zf": zf, "zb": zb, "cz": cz, "y0": y0,
		"g": g, "u": u, "floors": floors, "wall": wall, "trim": trim, "acc": acc, "roofc": roofc, "top": top, "style": style}
	var front := dress_front(cell, s, b)
	cell.add_mesh(Cell.BODY, st.commit(), s.xf)
	_skirt(cell, s, 0.0, cz, W, D)
	Props.collider_box(Vector3(W, H + 1.4, D), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + H * 0.5 - 0.2, cz)), cell.node)
	s.h = {"door": Vector3(0, 0, zf), "wall_z": zf, "w": W}
	var shop: Dictionary = front.get("shop", {})
	s.note("shop", Vector3(0, y0, zf + 0.55), Vector3(W, H, D), {"floors": floors, "sign": front.get("sign", Transform3D.IDENTITY), "sign_size": front.get("sign_size", Vector2.ZERO),
		"shop_name": String(shop.get("name", "")), "shop_kind": String(shop.get("kind", "shop"))})


## The front parts of a shop house (art plan 8.1: fascia sign + awning + shop window with three goods + hanging
## sign + lamp + bench or crates), the frames and shutters upstairs, cornice, dormer, chimney, Christmas lights.
static func _front_shop(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var n := int(b["n"])
	var st: SurfaceTool = b["st"]
	var glass: SurfaceTool = b["glass"]
	var rng: RandomNumberGenerator = b["rng"]
	var W := float(b["W"])
	var D := float(b["D"])
	var H := float(b["H"])
	var zf := float(b["zf"])
	var cz := float(b["cz"])
	var y0 := float(b["y0"])
	var g := float(b["g"])
	var u := float(b["u"])
	var floors := int(b["floors"])
	var wall: Color = b["wall"]
	var trim: Color = b["trim"]
	var acc: Color = b["acc"]
	var roofc: Color = b["roofc"]
	var top := float(b["top"])
	var style := int(b["style"])
	var half := W * 0.5
	var pil := wall.darkened(0.16) if trim.v > 0.5 else trim
	# ---- corner pilasters on stone feet
	for sx: float in [-1.0, 1.0]:
		_b(st, Vector3(sx * (half - 0.22), y0 + H * 0.5, zf + 0.04), Vector3(0.44, H, 0.16), pil)
		_b(st, Vector3(sx * (half - 0.22), y0 + 0.25, zf + 0.07), Vector3(0.54, 0.5, 0.2), STONE)
	# ---- stall risers, two display windows with goods on the sill, the door between them with a step
	var ww := half - 1.75
	var xw := 1.0 + ww * 0.5
	for sx: float in [-1.0, 1.0]:
		_b(st, Vector3(sx * xw, y0 + 0.31, zf + 0.06), Vector3(ww + 0.26, 0.62, 0.16), acc.darkened(0.3))
		_b(st, Vector3(sx * xw, y0 + 1.66, zf + 0.03), Vector3(ww + 0.26, 2.3, 0.1), trim)
		HouseKit._pane(glass, s.xf, Transform3D(Basis.IDENTITY, Vector3(sx * xw, y0 + 1.66, zf + 0.085)), ww, 2.08, _glow(rng, 0.9))
		_b(st, Vector3(sx * xw, y0 + 2.2, zf + 0.1), Vector3(ww, 0.06, 0.04), trim)
		var mull := 2 if ww > 3.3 else 1
		for i in mull:
			_b(st, Vector3(sx * xw + ww * (float(i + 1) / float(mull + 1) - 0.5), y0 + 1.66, zf + 0.1), Vector3(0.06, 2.08, 0.04), trim)
		for i in 3:
			var gc := Color(String(ACCENTS[(n + i * 3 + int(sx) + 8) % ACCENTS.size()])).lightened(0.15)
			var gh := 0.28 + 0.12 * float((n + i) % 3)
			_b(st, Vector3(sx * xw + (float(i) - 1.0) * ww * 0.28, y0 + 0.62 + gh * 0.5, zf + 0.13), Vector3(0.34, gh, 0.1), gc)
	_b(st, Vector3(0, y0 + 1.32, zf + 0.03), Vector3(1.5, 2.64, 0.1), trim)
	_b(st, Vector3(0, y0 + 1.15, zf + 0.06), Vector3(1.1, 2.3, 0.1), acc)
	HouseKit._pane(glass, s.xf, Transform3D(Basis.IDENTITY, Vector3(0, y0 + 1.52, zf + 0.115)), 0.7, 1.2, _glow(rng, 0.9))
	_b(st, Vector3(0.4, y0 + 1.1, zf + 0.14), Vector3(0.07, 0.3, 0.07), Color("#e0b84a"))
	_b(st, Vector3(0, y0 * 0.5 - 0.3, zf + 0.5), Vector3(1.9, y0 + 0.6, 1.0), STONE)
	# ---- fascia board with its frame; the shop's name on it (the art seat's sign maker letters it)
	var shop := shop_name(s)
	var signs: GDScript = _kit("signs.gd") if KIT_SIGNS else null
	var fascia := acc.darkened(0.45) if (n / 2) % 2 == 0 else Color("#efe6d2")
	_b(st, Vector3(0, y0 + 3.08, zf + 0.09), Vector3(W - 0.9, 0.7, 0.14), fascia)
	if signs != null:
		signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + 3.08, zf + 0.16)), "fascia", String(shop["name"]),
			{"n": n, "w": W - 1.2, "h": 0.66, "lamps": false, "board": fascia, "ink": CREAM if fascia.v < 0.6 else Color("#3b2a20")})
	_b(st, Vector3(0, y0 + 3.47, zf + 0.1), Vector3(W - 0.7, 0.09, 0.24), trim)
	_b(st, Vector3(0, y0 + 2.7, zf + 0.1), Vector3(W - 0.7, 0.07, 0.2), trim)
	# ---- awning over the whole front, one over each window, a flat canopy on rods, or only the lamps
	var kind := n % 4
	if kind == 0:
		_awning(st, Vector3(0, y0 + 2.66, zf + 0.12), W - 1.3, 1.25, 0.36, acc, CREAM)
	elif kind == 1:
		for sx: float in [-1.0, 1.0]:
			_awning(st, Vector3(sx * xw, y0 + 2.66, zf + 0.12), ww + 0.3, 1.2, 0.36, acc, CREAM)
	elif kind == 2:
		_b(st, Vector3(0, y0 + 2.62, zf + 0.7), Vector3(W - 1.2, 0.1, 1.2), pil.darkened(0.2))
		_b(st, Vector3(0, y0 + 2.52, zf + 1.28), Vector3(W - 1.2, 0.14, 0.05), acc)
		for sx: float in [-1.0, 1.0]:
			Props.vc_beam(st, Vector3(sx * (half - 0.9), y0 + 2.66, zf + 1.2), Vector3(sx * (half - 0.9), y0 + 3.4, zf + 0.1), 0.04, DARK)
	for sx: float in [-1.0, 1.0]:
		var lx := sx * W * 0.26
		_b(st, Vector3(lx, y0 + 3.66, zf + 0.3), Vector3(0.05, 0.05, 0.46), DARK)
		_b(st, Vector3(lx, y0 + 3.6, zf + 0.55), Vector3(0.22, 0.1, 0.22), DARK)
		cell.bulb(s.at(Vector3(lx, y0 + 3.5, zf + 0.55)), "#ffd9a0", 1.3)
	# ---- hanging sign on an iron bracket (lettered by the kit when it is there)
	if n % 3 != 1 and signs != null:
		var ksx := -1.0 if (n / 3) % 2 == 0 else 1.0
		signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(ksx * (half - 0.75), y0 + g + 1.25, zf + 0.02)), "hanging", String(shop["name"]), {"n": n + 3})
	elif n % 3 != 1:
		var hsx := -1.0 if (n / 3) % 2 == 0 else 1.0
		var hxp := hsx * (half - 0.75)
		Props.vc_beam(st, Vector3(hxp, y0 + g + 1.0, zf), Vector3(hxp, y0 + g + 1.0, zf + 1.0), 0.06, DARK)
		Props.vc_beam(st, Vector3(hxp, y0 + g + 0.55, zf), Vector3(hxp, y0 + g + 1.0, zf + 0.7), 0.04, DARK)
		_b(st, Vector3(hxp, y0 + g + 0.56, zf + 0.58), Vector3(0.07, 0.66, 0.74), acc.darkened(0.2))
		_b(st, Vector3(hxp, y0 + g + 0.56, zf + 0.58), Vector3(0.1, 0.5, 0.58), CREAM)
	# ---- upstairs windows of the street front, with shutters on the narrower houses
	var nwin := 3 if W >= 10.0 else 2
	var shut := acc.lerp(roofc, 0.4)
	for f in range(1, floors):
		var wy := y0 + g + u * float(f - 1) + 1.55
		for i in nwin:
			var wx := (float(i) - float(nwin - 1) * 0.5) * (3.4 if nwin == 3 else 4.2)
			HouseKit._win(st, glass, s.xf, Vector3(wx, wy, zf), 0, 1.25, 1.6, trim, shut, nwin == 2 or n % 2 == 0, _glow(rng), [])
	# ---- what crowns the roof: cornice on brackets, attic window, dormer, caps of the false front
	match style:
		0:
			_b(st, Vector3(0, top + 1.06, zf + 0.02), Vector3(W + 0.5, 0.18, 0.62), trim)
			for i in 7:
				_b(st, Vector3((float(i) - 3.0) * (W - 0.6) / 6.0, top + 0.84, zf + 0.12), Vector3(0.18, 0.26, 0.24), trim)
		1:
			_plain_win(st, glass, s.xf, Vector3(0, top + W * 0.34 * 0.36, zf), 0, 0.9, 0.9, trim, _glow(rng))
		2:
			var dzz := zf - 1.6
			_b(st, Vector3(0, top + 0.95, dzz), Vector3(1.7, 1.3, 1.6), wall)
			_plain_win(st, glass, s.xf, Vector3(0, top + 1.0, dzz + 0.8), 0, 0.95, 0.8, trim, _glow(rng))
			HouseKit._roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, top + 1.6, dzz - 0.2)), 2.2, 1.7, 0.7, false, roofc, wall, trim, 0.18)
		_:
			_b(st, Vector3(0, top + 2.14, zf - 0.12), Vector3(W * 0.5 + 0.3, 0.1, 0.4), trim)
			for sx: float in [-1.0, 1.0]:
				_b(st, Vector3(sx * (W * 0.375 + 0.05), top + 1.64, zf - 0.12), Vector3(W * 0.25 + 0.2, 0.1, 0.4), trim)
	var chim_y := top + (0.3 if style == 0 or style == 3 else 1.0)
	HouseKit._chimney(st, Vector3((half - 1.3) * (1.0 if n % 2 == 0 else -1.0), chim_y, cz - D * 0.22), 1.7)
	# ---- Christmas: a string of lights along the fascia, a wreath on some doors
	var dp := HouseDecor.plan(n)
	var cols: Array = HouseDecor.LIGHT_COLS[int(dp.light)]
	_string(cell, s.xf, Vector3(-half + 0.5, y0 + 3.56, zf + 0.26), Vector3(half - 0.5, y0 + 3.56, zf + 0.26), dp, cols, 0, 0.5)
	if int(dp.wreath) != 3:
		_wreath(cell, s.xf, Vector3(0, y0 + 0.25, zf + 0.02), int(dp.wreath), cols)
	# ---- on the pavement: a little lit tree, a bench under the window, or crates by the door
	if n % 4 == 0:
		cell.model(Cell.HOL + "tree-decorated-snow.glb", s.gx(half - 1.1, zf + 0.75, 0.0, 1.5))
	elif n % 4 == 2:
		var bx := -xw
		cell.box(Cell.SNOWY, Vector3(1.6, 0.08, 0.45), Transform3D(s.basis(), s.g(bx, zf + 0.5, 0.46)), Color("#8a5a35"))
		cell.box(Cell.SNOWY, Vector3(1.6, 0.45, 0.07), Transform3D(s.basis(), s.g(bx, zf + 0.3, 0.75)), Color("#8a5a35"))
		for lx: float in [-0.65, 0.65]:
			cell.box(Cell.DRY, Vector3(0.09, 0.5, 0.42), Transform3D(s.basis(), s.g(bx + lx, zf + 0.5, 0.21)), DARK)
	elif n % 4 == 3:
		var cx0 := -half + 1.0
		cell.box(Cell.SNOWY, Vector3(0.6, 0.6, 0.6), Transform3D(s.basis(0.1), s.g(cx0, zf + 0.5, 0.3)), Color("#b98552"))
		cell.box(Cell.SNOWY, Vector3(0.52, 0.52, 0.52), Transform3D(s.basis(-0.2), s.g(cx0 + 0.68, zf + 0.48, 0.26)), Color("#a87647"))
		cell.box(Cell.SNOWY, Vector3(0.46, 0.46, 0.46), Transform3D(s.basis(0.35), s.g(cx0 + 0.2, zf + 0.5, 0.83)), Color("#c2935f"))
	_number_plate(cell, s, Vector3(half - 0.22, y0 + 1.95, zf + 0.12))
	return {"door": Vector3(0, y0, zf), "sign": s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + 3.08, zf + 0.17)), "sign_size": Vector2(W - 1.1, 0.56), "shop": shop}


# ============================================================================================ downtown blocks
static func block(cell: Cell, s: Site) -> void:
	var n := s.n
	var st := Props.vc_begin()
	var glass := cell.glass_tool()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9173 * (n + 11)
	var W := s.bw - float([0.0, 1.0, 2.0][n % 3])
	var floors := 4 + (n * 7 + n / 3) % 4
	var g := 4.2
	var u := 3.2
	var H := g + u * float(floors - 1)
	var zf := s.bd * 0.5 - 0.75
	var zb := -s.bd * 0.5 + float([0.0, 1.5, 3.0][(n / 2) % 3])
	var D := zf - zb
	var cz := (zf + zb) * 0.5
	var y0 := 0.14
	var half := W * 0.5
	var wall := Color(String(BLOCK_WALLS[(n * 3) % BLOCK_WALLS.size()]))
	var trim := Color("#efe8da") if (n / 2) % 3 != 0 else Color("#3a3f4a")
	var bays := 5
	var bwid := W / float(bays)
	var top := y0 + H
	# ---- the shell: foundation, body, plain window rows on the sides and the back, the back door, roof deck and parapet
	_found(st, 0.0, cz, W, D, y0, 1.6)
	_b(st, Vector3(0, y0 + H * 0.5, cz), Vector3(W, H, D), wall)
	for f in range(1, floors):
		var wy := y0 + g + u * float(f - 1) + 1.65
		var side_n := int(D / 4.4)
		for sx: float in [-1.0, 1.0]:
			for i in side_n:
				var wz := zb + D * (float(i) + 0.5) / float(side_n)
				_plain_win(st, glass, s.xf, Vector3(sx * half, wy, wz), 2 if sx > 0.0 else 3, 1.2, 1.6, trim, _glow(rng, 0.5))
		for i in bays:
			_plain_win(st, glass, s.xf, Vector3(-half + bwid * (float(i) + 0.5), wy, zb), 1, 1.3, 1.6, trim, _glow(rng, 0.5))
	_b(st, Vector3(half * 0.5, y0 + 1.1, zb - 0.04), Vector3(1.1, 2.2, 0.1), DARK)
	_b(st, Vector3(0, top + 0.05, cz), Vector3(W + 0.06, 0.1, D + 0.06), Color("#4a4d55"))
	_b(st, Vector3(0, top + 0.45, zf - 0.14), Vector3(W + 0.1, 0.9, 0.28), wall)
	for sx: float in [-1.0, 1.0]:
		_b(st, Vector3(sx * (half - 0.12), top + 0.35, cz), Vector3(0.24, 0.7, D), wall)
	_b(st, Vector3(0, top + 0.35, zb + 0.12), Vector3(W, 0.7, 0.24), wall)
	var b := {"kind": "block", "n": n, "st": st, "glass": glass, "rng": rng, "W": W, "D": D, "H": H, "zf": zf, "zb": zb, "cz": cz, "y0": y0,
		"g": g, "u": u, "floors": floors, "wall": wall, "trim": trim, "top": top, "bays": bays, "side_room": s.hw - half}
	var front := dress_front(cell, s, b)
	cell.add_mesh(Cell.BODY, st.commit(), s.xf)
	_skirt(cell, s, 0.0, cz, W, D)
	Props.collider_box(Vector3(W, H + 1.6, D), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + H * 0.5 - 0.2, cz)), cell.node)
	# ---- the paved strip in front
	var end_z := s.reach(0.0)
	var x := -half + 0.3
	while x < half - 0.3:
		var wd := minf(1.4, half - x)
		cell.ribbon(PackedVector2Array([s.w2(x + wd * 0.5, zf - 0.05), s.w2(x + wd * 0.5, end_z)]), wd + 0.02, Color("#b9b6b0").darkened(0.04 * float(absi(int(x)) % 2)), 0.05, 0.15)
		x += 1.4
	s.h = {"door": Vector3(0, 0, zf), "wall_z": zf, "w": W}
	s.note("flat" if n % 3 != 0 else "office", Vector3(0, y0, zf + 0.6), Vector3(W, H, D), {"floors": floors, "units": (floors - 1) * 4,
		"sign": front.get("sign", Transform3D.IDENTITY), "sign_size": front.get("sign_size", Vector2.ZERO), "shops": front.get("shops", []), "building_name": String(front.get("name", ""))})


## The front parts of a downtown block (art plan 8.1: a shopfront band on the ground floor, one awning and one
## blade sign per bay), the entrance, the window grid of the street front, cornice, roof clutter, fire escape.
static func _front_block(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var n := int(b["n"])
	var st: SurfaceTool = b["st"]
	var glass: SurfaceTool = b["glass"]
	var rng: RandomNumberGenerator = b["rng"]
	var W := float(b["W"])
	var D := float(b["D"])
	var H := float(b["H"])
	var zf := float(b["zf"])
	var cz := float(b["cz"])
	var y0 := float(b["y0"])
	var g := float(b["g"])
	var u := float(b["u"])
	var floors := int(b["floors"])
	var wall: Color = b["wall"]
	var trim: Color = b["trim"]
	var top := float(b["top"])
	var bays := int(b["bays"])
	var half := W * 0.5
	var bwid := W / float(bays)
	var pier := wall.lightened(0.1)
	var two := (n / 2) % 2 == 0          # two narrow windows per bay, or one wide
	var signs: GDScript = _kit("signs.gd") if KIT_SIGNS else null
	var shops: Array = []
	# ---- piers on stone feet
	for i in bays + 1:
		_b(st, Vector3(-half + bwid * float(i), y0 + H * 0.5, zf + 0.05), Vector3(0.5, H, 0.18), pier)
		_b(st, Vector3(-half + bwid * float(i), y0 + 0.3, zf + 0.09), Vector3(0.6, 0.6, 0.24), STONE)
	# ---- ground floor: an entrance in the middle bay, shopfronts in the others
	for i in bays:
		var bx := -half + bwid * (float(i) + 0.5)
		var acc := Color(String(ACCENTS[(n + i * 3) % ACCENTS.size()]))
		if i == bays / 2:
			_b(st, Vector3(bx, y0 + 1.5, zf + 0.02), Vector3(bwid - 0.9, 3.0, 0.1), Color("#3a3f4a"))
			for sx: float in [-1.0, 1.0]:
				_b(st, Vector3(bx + sx * 0.62, y0 + 1.2, zf + 0.07), Vector3(1.14, 2.4, 0.08), wall.darkened(0.45))
				HouseKit._pane(glass, s.xf, Transform3D(Basis.IDENTITY, Vector3(bx + sx * 0.62, y0 + 1.45, zf + 0.115)), 0.8, 1.5, _glow(rng, 1.0))
				_b(st, Vector3(bx + sx * 0.12, y0 + 1.15, zf + 0.14), Vector3(0.05, 0.5, 0.06), Color("#e0b84a"))
			HouseKit._pane(glass, s.xf, Transform3D(Basis.IDENTITY, Vector3(bx, y0 + 2.72, zf + 0.085)), 2.3, 0.5, _glow(rng, 1.0))
			# canopy over the entrance with the house number on it, a broad step
			_b(st, Vector3(bx, y0 + 3.2, zf + 0.75), Vector3(bwid - 0.6, 0.14, 1.4), trim)
			_b(st, Vector3(bx, y0 + 3.05, zf + 1.42), Vector3(bwid - 0.6, 0.3, 0.06), acc.darkened(0.2))
			_b(st, Vector3(bx, y0 * 0.5 - 0.3, zf + 0.55), Vector3(3.0, y0 + 0.6, 1.1), STONE)
			for sx: float in [-1.0, 1.0]:
				cell.bulb(s.at(Vector3(bx + sx * 1.2, y0 + 3.08, zf + 0.9)), "#ffd9a0", 1.3)
			_number_plate(cell, s, Vector3(bx, y0 + 3.05, zf + 1.46), true)
		else:
			var ww := bwid - 1.1
			_b(st, Vector3(bx, y0 + 0.36, zf + 0.06), Vector3(ww + 0.24, 0.72, 0.16), acc.darkened(0.35))
			_b(st, Vector3(bx, y0 + 1.86, zf + 0.03), Vector3(ww + 0.24, 2.5, 0.1), trim)
			HouseKit._pane(glass, s.xf, Transform3D(Basis.IDENTITY, Vector3(bx, y0 + 1.86, zf + 0.085)), ww, 2.28, _glow(rng, 0.95))
			_b(st, Vector3(bx, y0 + 1.86, zf + 0.1), Vector3(0.06, 2.28, 0.04), trim)
			var board := acc.darkened(0.5) if i % 2 == 0 else Color("#efe6d2")
			_b(st, Vector3(bx, y0 + 3.5, zf + 0.09), Vector3(ww + 0.1, 0.62, 0.12), board)
			var bay_shop := shop_name(s, i)
			shops.append(bay_shop)
			if signs != null:
				signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(bx, y0 + 3.5, zf + 0.15)), "fascia", String(bay_shop["name"]),
					{"n": n + i * 5, "w": ww - 0.1, "h": 0.56, "lamps": false, "board": board, "ink": CREAM if board.v < 0.6 else Color("#3b2a20")})
			if (n + i) % 3 != 0:
				_awning(st, Vector3(bx, y0 + 3.14, zf + 0.12), ww + 0.2, 1.2, 0.38, acc, CREAM)
			# a blade sign on the pier between two shops
			if i % 2 == 0:
				var px := -half + bwid * float(i) + (0.0 if i < bays / 2 else bwid)
				if signs != null:
					# the kit's lettered board on an iron bracket, the bay's shop name on both sides
					signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(px, y0 + g + 1.3, zf + 0.14)), "hanging", String(bay_shop["name"]), {"n": n + i * 7 + 1, "w": 1.25, "h": 0.8})
				else:
					Props.vc_beam(st, Vector3(px, y0 + g + 1.2, zf), Vector3(px, y0 + g + 1.2, zf + 0.9), 0.06, DARK)
					_b(st, Vector3(px, y0 + g + 0.5, zf + 0.52), Vector3(0.09, 1.3, 0.62), acc)
					_b(st, Vector3(px, y0 + g + 0.5, zf + 0.52), Vector3(0.12, 1.1, 0.46), CREAM)
	# the band over the shops
	_b(st, Vector3(0, y0 + g - 0.1, zf + 0.08), Vector3(W + 0.3, 0.34, 0.36), trim)
	# ---- the window grid of the street front
	for f in range(1, floors):
		var wy := y0 + g + u * float(f - 1) + 1.65
		for i in bays:
			var bx := -half + bwid * (float(i) + 0.5)
			_b(st, Vector3(bx, wy - 1.32, zf + 0.03), Vector3(bwid - 0.7, 0.5, 0.08), wall.darkened(0.1))
			if two:
				for sx: float in [-1.0, 1.0]:
					_plain_win(st, glass, s.xf, Vector3(bx + sx * 0.82, wy, zf), 0, 1.0, 1.8, trim, _glow(rng, 0.55))
			else:
				_plain_win(st, glass, s.xf, Vector3(bx, wy, zf), 0, bwid - 1.5, 1.7, trim, _glow(rng, 0.55))
				_b(st, Vector3(bx, wy, zf + 0.085), Vector3(0.06, 1.7, 0.03), trim)
	# ---- cornice on brackets
	_b(st, Vector3(0, top + 0.98, zf + 0.06), Vector3(W + 0.7, 0.22, 0.8), trim)
	for i in bays * 3:
		_b(st, Vector3(-half + (W / float(bays * 3)) * (float(i) + 0.5), top + 0.72, zf + 0.16), Vector3(0.2, 0.32, 0.3), trim)
	# ---- roof clutter: the stair house, a water tank on legs on some, cooling boxes, vent pipes
	var rsx := 1.0 if n % 2 == 0 else -1.0
	_b(st, Vector3(rsx * (half - 3.0), top + 1.3, cz - D * 0.2), Vector3(3.2, 2.6, 3.6), wall.darkened(0.12))
	_b(st, Vector3(rsx * (half - 3.0), top + 2.66, cz - D * 0.2), Vector3(3.5, 0.14, 3.9), Color("#4a4d55"))
	_b(st, Vector3(rsx * (half - 3.0), top + 1.05, cz - D * 0.2 + 1.82), Vector3(0.95, 2.0, 0.08), DARK)
	if n % 3 != 1:
		var tx := -rsx * (half - 3.4)
		var tz := cz + D * 0.12
		for lx: float in [-0.8, 0.8]:
			for lz: float in [-0.8, 0.8]:
				_b(st, Vector3(tx + lx, top + 1.0, tz + lz), Vector3(0.14, 2.0, 0.14), DARK)
		_b(st, Vector3(tx, top + 2.05, tz), Vector3(2.0, 0.12, 2.0), DARK)
		_b(st, Vector3(tx, top + 3.1, tz), Vector3(1.9, 2.0, 1.9), Color("#8a6a4c"))
		for by: float in [2.5, 3.1, 3.7]:
			_b(st, Vector3(tx, top + by, tz), Vector3(1.96, 0.07, 1.96), DARK)
		HouseKit._roof(st, Transform3D(Basis.IDENTITY, Vector3(tx, top + 4.1, tz)), 1.9, 1.9, 0.9, true, Color("#5a4a44"), wall, DARK, 0.1)
	for i in 2 + n % 2:
		_b(st, Vector3(-rsx * 1.5 + 2.4 * float(i), top + 0.5, cz - D * 0.32), Vector3(1.5, 0.8, 1.1), Color("#aeb4bd"))
		_b(st, Vector3(-rsx * 1.5 + 2.4 * float(i), top + 0.94, cz - D * 0.32), Vector3(1.1, 0.08, 0.8), Color("#6d737d"))
	for i in 3:
		_b(st, Vector3(-half + 2.0 + 1.1 * float(i), top + 0.55, cz + D * 0.3), Vector3(0.22, 1.0 + 0.2 * float(i % 2), 0.22), Color("#6d737d"))
	# ---- fire escape in the side alley: a landing at every floor, a rail, stairs between, a drop ladder
	if float(b.get("side_room", 0.0)) >= 1.3:
		var fx := rsx * (half + 0.6)
		var fzc := cz + D * 0.12
		for f in range(1, floors):
			var fy := y0 + g + u * float(f - 1) + 0.25
			_b(st, Vector3(fx, fy, fzc), Vector3(1.1, 0.08, 4.2), DARK)
			_b(st, Vector3(fx + rsx * 0.52, fy + 1.0, fzc), Vector3(0.05, 0.05, 4.2), DARK)
			_b(st, Vector3(fx + rsx * 0.52, fy + 0.5, fzc), Vector3(0.04, 0.04, 4.2), DARK)
			for pz: float in [-2.05, -0.7, 0.7, 2.05]:
				_b(st, Vector3(fx + rsx * 0.52, fy + 0.5, fzc + pz), Vector3(0.05, 1.0, 0.05), DARK)
			for ez: float in [-2.1, 2.1]:
				_b(st, Vector3(fx, fy + 0.5, fzc + ez), Vector3(1.1, 0.05, 0.05), DARK)
				Props.vc_beam(st, Vector3(fx - rsx * 0.5, fy - 0.3, fzc + ez), Vector3(fx + rsx * 0.4, fy, fzc + ez), 0.06, DARK)
			if f < floors - 1:
				var dir := 1.0 if f % 2 == 0 else -1.0
				Props.vc_beam(st, Vector3(fx + rsx * 0.2, fy + 0.04, fzc - dir * 1.5), Vector3(fx + rsx * 0.2, fy + u + 0.04, fzc + dir * 1.5), 0.1, DARK)
				Props.vc_beam(st, Vector3(fx - rsx * 0.25, fy + 0.04, fzc - dir * 1.5), Vector3(fx - rsx * 0.25, fy + u + 0.04, fzc + dir * 1.5), 0.1, DARK)
		Props.vc_beam(st, Vector3(fx, y0 + g + 0.25, fzc - 1.6), Vector3(fx, y0 + 2.3, fzc - 1.6), 0.07, DARK)
		Props.vc_beam(st, Vector3(fx + rsx * 0.3, y0 + g + 0.25, fzc - 1.6), Vector3(fx + rsx * 0.3, y0 + 2.3, fzc - 1.6), 0.07, DARK)
	# ---- the building's own name on a frame over the cornice (every third block): reads from down the street
	var bname := ""
	if signs != null and n % 3 == 1:
		var word: String = ["Hotel", "Building", "Apartments", "House", "Lofts", "Chambers", "Court"][(n / 3) % 7]
		bname = "%s %s" % [String(CITY_NAMES[(n * 5 + 2) % CITY_NAMES.size()]), word]
		var sw := minf(W - 3.0, 9.0)
		var sy := top + 2.0
		var sz := zf - 0.5
		for sx: float in [-0.35, 0.35]:
			Props.vc_beam(st, Vector3(sx * sw, top + 0.1, sz - 0.6), Vector3(sx * sw, sy - 0.5, sz - 0.05), 0.09, DARK)
			_b(st, Vector3(sx * sw, (top + sy) * 0.5, sz - 0.1), Vector3(0.1, sy - top, 0.1), DARK)
		signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, sy, sz)), "neon", bname, {"n": n, "w": sw, "h": 1.1})
	# ---- Christmas: a string of lights along the band on every second block
	if n % 2 == 0:
		var dp := HouseDecor.plan(n)
		var cols: Array = HouseDecor.LIGHT_COLS[int(dp.light)]
		_string(cell, s.xf, Vector3(-half + 0.4, y0 + g + 0.12, zf + 0.3), Vector3(half - 0.4, y0 + g + 0.12, zf + 0.3), dp, cols, 0, 0.6)
	return {"door": Vector3(0, y0, zf), "sign": s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + g - 0.1, zf + 0.28)), "sign_size": Vector2(bwid - 1.0, 0.3), "shops": shops, "name": bname}


# ============================================================================================ workshops (Motor Mile and the Works)
static func big(cell: Cell, s: Site) -> void:
	var n := s.n
	var st := Props.vc_begin()
	var glass := cell.glass_tool()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4409 * (n + 3)
	var W := s.bw - float([0.0, 3.0, 6.0][n % 3])
	var D := s.bd - float([0.0, 2.0][n % 2])
	var H := 6.0 + 0.8 * float(n % 3)
	var zf := s.bd * 0.5 - 0.3
	var cz := zf - D * 0.5
	var zb := zf - D
	var y0 := 0.14
	var half := W * 0.5
	var wall := Color(String(SHED_WALLS[(n * 5) % SHED_WALLS.size()]))
	var acc := Color(String(ACCENTS[(n * 3 + 2) % ACCENTS.size()]))
	var roofc := Color(String(HouseKit.ROOFS[(n * 3 + 1) % HouseKit.ROOFS.size()]))
	var trim := Color("#f1ece0")
	var top := y0 + H
	var style := n % 3                   # 0, 1 a low gable to the street, 2 a flat roof behind a parapet
	# ---- the shell: base, sheet walls with a darker foot, windows high on the sides, the back door, the roof
	_found(st, 0.0, cz, W, D, y0, 1.6)
	_b(st, Vector3(0, y0 + H * 0.5, cz), Vector3(W, H, D), wall)
	_b(st, Vector3(0, y0 + 0.55, cz), Vector3(W + 0.08, 1.1, D + 0.08), wall.darkened(0.25))
	var side_n := int(D / 5.0)
	for sx: float in [-1.0, 1.0]:
		for i in side_n:
			_plain_win(st, glass, s.xf, Vector3(sx * half, y0 + H - 0.9, zb + D * (float(i) + 0.5) / float(side_n)), 2 if sx > 0.0 else 3, 2.0, 0.9, trim, _glow(rng, 0.4))
	if style != 2:
		HouseKit._roof(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, top, cz)), D, W, 2.2, false, roofc, wall, trim, 0.3)
	else:
		_b(st, Vector3(0, top + 0.06, cz), Vector3(W + 0.1, 0.12, D + 0.1), Color("#4a4d55"))
		_b(st, Vector3(0, top + 0.6, zf - 0.14), Vector3(W + 0.1, 1.2, 0.28), wall.darkened(0.08))
	var b := {"kind": "big", "n": n, "st": st, "glass": glass, "rng": rng, "W": W, "D": D, "H": H, "zf": zf, "zb": zb, "cz": cz, "y0": y0,
		"wall": wall, "trim": trim, "acc": acc, "roofc": roofc, "top": top, "style": style}
	var front := dress_front(cell, s, b)
	cell.add_mesh(Cell.BODY, st.commit(), s.xf)
	_skirt(cell, s, 0.0, cz, W, D)
	Props.collider_box(Vector3(W, H + 1.6, D), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + H * 0.5 - 0.2, cz)), cell.node)
	# ---- the forecourt: concrete from the doors to the street, the plan's parking bays marked on it
	var x := s.cx - s.hw + 1.2
	var k := 0
	while x < s.cx + s.hw - 1.3:
		var wd := minf(2.0, s.cx + s.hw - 1.2 - x)
		var z0 := zf - 0.05 if absf(x + wd * 0.5) < half else zb + 2.0
		cell.ribbon(PackedVector2Array([s.w2(x + wd * 0.5, z0), s.w2(x + wd * 0.5, s.front_z - 0.4)]), wd + 0.02, Color("#8f9196").darkened(0.03 * float(k % 2)), 0.05, 0.14, 2.5)
		x += 2.0
		k += 1
	if s.has_drive:
		var da := s.drive_start()
		cell.ribbon(PackedVector2Array([s.w2(da.x, da.y), s.w2(s.drive_x_at(s.front_z - 1.0), s.front_z - 1.0)]), s.drive_w, Color("#8f9196"), 0.055, 0.14)
	var inv := s.xf.affine_inverse()
	for bay: Dictionary in MapPlan.parking_bays(String(s.d.get("district", ""))):
		if String(bay.get("lot", "")) != s.id:
			continue
		var bp := inv * Vector3(float(bay["x"]), s.xf.origin.y, float(bay["z"]))
		for sx: float in [-1.0, 1.0]:
			cell.ribbon(PackedVector2Array([s.w2(bp.x + sx * 1.4, bp.z - 2.5), s.w2(bp.x + sx * 1.4, bp.z + 2.5)]), 0.13, Color("#ece9df"), 0.075, 0.02)
	var door: Vector3 = front.get("door", Vector3(0, y0, zf))
	s.h = {"door": Vector3(door.x, 0, zf), "wall_z": zf, "w": W}
	var firm: Dictionary = front.get("shop", {})
	s.note("workshop", Vector3(door.x, y0, zf + 0.6), Vector3(W, H, D), {"sign": front.get("sign", Transform3D.IDENTITY), "sign_size": front.get("sign_size", Vector2.ZERO),
		"shop_name": String(firm.get("name", "")), "shop_kind": String(firm.get("kind", "workshop"))})


## The front parts of a workshop: ribs of the sheet wall, roller doors, the office door with a window and a
## canopy, the strip of high windows, the sign board, roof vents and a stack, pallets in the yard.
static func _front_big(cell: Cell, s: Site, b: Dictionary) -> Dictionary:
	var n := int(b["n"])
	var st: SurfaceTool = b["st"]
	var glass: SurfaceTool = b["glass"]
	var rng: RandomNumberGenerator = b["rng"]
	var W := float(b["W"])
	var D := float(b["D"])
	var H := float(b["H"])
	var zf := float(b["zf"])
	var zb := float(b["zb"])
	var cz := float(b["cz"])
	var y0 := float(b["y0"])
	var wall: Color = b["wall"]
	var trim: Color = b["trim"]
	var acc: Color = b["acc"]
	var top := float(b["top"])
	var style := int(b["style"])
	var half := W * 0.5
	var ribs := int(W / 1.7)
	for i in ribs + 1:
		_b(st, Vector3(-half + W * float(i) / float(ribs), y0 + H * 0.5 + 0.55, zf + 0.03), Vector3(0.1, H - 1.1, 0.08), wall.darkened(0.08))
	var doors := 3 if W >= 31.0 else 2
	var office := 1.0 if n % 2 == 0 else -1.0
	# the office door goes to the side away from a side street (on a corner its door would face that street)
	var wr := s.w2(half + 8.0, zf)
	var wl := s.w2(-half - 8.0, zf)
	var dr := MapPlan.road_dist(wr.x, wr.y)
	var dl := MapPlan.road_dist(wl.x, wl.y)
	if absf(dr - dl) > 2.0:
		office = 1.0 if dr > dl else -1.0
	var span := W - 9.0
	for i in doors:
		var dx := -office * (half - 1.5) + office * span * (float(i) + 0.5) / float(doors)
		_b(st, Vector3(dx, y0 + 2.15, zf + 0.03), Vector3(4.3, 4.3, 0.1), DARK)
		_b(st, Vector3(dx, y0 + 2.05, zf + 0.07), Vector3(3.9, 4.1, 0.08), Color("#d9dcdf").darkened(0.06 * float(i % 2)))
		for ly in 6:
			_b(st, Vector3(dx, y0 + 0.5 + 0.62 * float(ly), zf + 0.115), Vector3(3.9, 0.04, 0.02), Color("#9aa0a8"))
		_b(st, Vector3(dx, y0 + 4.45, zf + 0.1), Vector3(4.5, 0.3, 0.22), acc.darkened(0.2))
	var ox := office * (half - 3.6)
	var door_x := ox + 1.4 * office
	_b(st, Vector3(door_x, y0 + 1.12, zf + 0.05), Vector3(1.2, 2.24, 0.1), acc)
	_b(st, Vector3(door_x, y0 + 2.5, zf + 0.6), Vector3(2.4, 0.12, 1.2), DARK)
	_b(st, Vector3(door_x, y0 * 0.5 - 0.3, zf + 0.5), Vector3(1.8, y0 + 0.6, 1.0), STONE)
	HouseKit._win(st, glass, s.xf, Vector3(ox - 1.1 * office, y0 + 1.6, zf), 0, 2.0, 1.4, trim, acc, false, _glow(rng, 0.9), [])
	cell.bulb(s.at(Vector3(door_x, y0 + 2.38, zf + 0.7)), "#ffd9a0", 1.3)
	var wn := int(W / 3.4)
	for i in wn:
		_plain_win(st, glass, s.xf, Vector3(-half + W * (float(i) + 0.5) / float(wn), y0 + H - 0.75, zf), 0, 2.2, 0.8, trim, _glow(rng, 0.5))
	_b(st, Vector3(half * 0.3 * -office, y0 + 1.1, zb - 0.04), Vector3(1.1, 2.2, 0.1), DARK)
	var sign_y := top + 0.75
	if style == 2:
		_b(st, Vector3(0, top + 1.24, zf - 0.14), Vector3(W + 0.3, 0.1, 0.4), trim)
		sign_y = top + 0.6
	var sign_w := minf(W * 0.42, 12.0)
	_b(st, Vector3(0, sign_y, zf + 0.1), Vector3(sign_w + 0.24, 1.3, 0.1), trim)
	_b(st, Vector3(0, sign_y, zf + 0.13), Vector3(sign_w, 1.1, 0.1), acc.darkened(0.4))
	var works := work_name(s)
	var signs: GDScript = _kit("signs.gd") if KIT_SIGNS else null
	if signs != null:
		signs.call("add", cell.surf(Cell.FRONT), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, sign_y, zf + 0.18)), "fascia", String(works["name"]),
			{"n": n, "w": sign_w - 0.1, "h": 1.0, "lamps": true, "board": acc.darkened(0.45), "ink": CREAM})
	for i in 3:
		_b(st, Vector3(-half + W * (0.2 + 0.3 * float(i)), top + 1.5, cz - D * 0.15), Vector3(0.9, 1.0 + 0.3 * float(i % 2), 0.9), Color("#aeb4bd"))
	if n % 2 == 1:
		_b(st, Vector3(-office * (half - 2.0), top + 2.2, zb + 2.0), Vector3(0.9, 6.5, 0.9), Color("#9a5648"))
	# pallets with crates beside the hall
	if s.hw - half > 3.0:
		for i in 2 + n % 3:
			var px := office * (half + 1.6)
			var pz := zf - 2.0 - 2.6 * float(i)
			cell.box(Cell.SNOWY, Vector3(1.2, 0.16, 1.2), Transform3D(s.basis(0.1 * float(i)), s.g(px, pz, 0.08)), Color("#b08a62"))
			cell.box(Cell.SNOWY, Vector3(1.0, 0.8, 1.0), Transform3D(s.basis(0.1 * float(i)), s.g(px, pz, 0.56)), Color("#b98552").darkened(0.08 * float(i % 2)))
	return {"door": Vector3(door_x, y0, zf), "sign": s.xf * Transform3D(Basis.IDENTITY, Vector3(0, sign_y, zf + 0.19)), "sign_size": Vector2(sign_w - 0.2, 0.9), "shop": works}


# ============================================================================================ farmsteads of the west valley
## A model that stands on ground the plan did not level: a stone base under it takes up the slope.
static func _on_base(cell: Cell, s: Site, path: String, lx: float, lz: float, turn: float, scale: float, half_w: float, half_d: float) -> void:
	var lo := INF
	var hi := -INF
	var rb := Basis(Vector3.UP, turn)
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			var q := rb * Vector3(sx * half_w, 0, sz * half_d)
			var gy := s.g(lx + q.x, lz + q.z).y
			lo = minf(lo, gy)
			hi = maxf(hi, gy)
	var c := s.g(lx, lz)
	c.y = hi + 0.06
	if hi - lo > 1.0:
		c.y = (hi + lo) * 0.5 + 0.1      # a bank barn: set into the slope, so no side hangs high over it
	var hgt := c.y - 0.06 - lo + 0.7
	# the base reaches 0.5 m up inside the model (a foundation, not a buried block) and shows under its walls
	cell.box(Cell.BODY, Vector3(half_w * 2.0 - 0.1, hgt + 0.5, half_d * 2.0 - 0.1), Transform3D(s.basis(turn), Vector3(c.x, c.y - hgt * 0.5 + 0.25, c.z)), STONE)
	cell.big_model(path, Transform3D(s.basis(turn).scaled(Vector3.ONE * scale), c))
	Props.collider_box(Vector3(half_w * 2.0, 7.0, half_d * 2.0), Transform3D(s.basis(turn), c + Vector3(0, 3.0, 0)), cell.node)


## What a farm has beside its house (the house and its yard are built first, like any house): barn, silo,
## the track to the barn, hay, a trough, a well, trees and a fenced paddock.
static func farm_yard(cell: Cell, s: Site) -> void:
	var n := s.n
	var side := float(s.h.get("side", 1.0))
	# the barn stands behind the house on the side the driveway runs to, the silo beside it
	var barn: String = ["barn.glb", "big_barn.glb", "small_barn.glb", "open_barn.glb"][n % 4]
	var bs: float = [1.5, 1.45, 1.6, 1.7][n % 4]
	# the barn takes the flattest of nine sites behind the house on the driveway's side
	var bx := side * (s.hw - 12.0)
	var bz := s.back_z + 16.0
	var best := INF
	for cxo: float in [12.0, 9.0, 16.0]:
		for czo: float in [16.0, 12.0, 20.0]:
			var tx := side * (s.hw - cxo)
			var tz := s.back_z + czo
			var lo2 := INF
			var hi2 := -INF
			for sx: float in [-1.0, 0.0, 1.0]:
				for sz: float in [-1.0, 0.0, 1.0]:
					var gy2 := s.g(tx + sx * 3.9 * bs, tz + sz * 4.15 * bs).y
					lo2 = minf(lo2, gy2)
					hi2 = maxf(hi2, gy2)
			if hi2 - lo2 < best - 0.05:
				best = hi2 - lo2
				bx = tx
				bz = tz
	_on_base(cell, s, FARM + barn, bx, bz, 0.0, bs, 3.9 * bs, 4.15 * bs)
	if n % 3 != 1:
		_on_base(cell, s, FARM + "silo.glb", bx + side * 8.6, bz - 1.0, 0.0, 1.35, 2.5, 2.5)
	# the track from the end of the driveway to the barn door
	if s.has_drive:
		cell.ribbon(PackedVector2Array([s.w2(s.drive_b.x, s.drive_b.y + 0.5), s.w2(s.drive_b.x, bz + 4.15 * bs + 4.0), s.w2(bx, bz + 4.15 * bs + 0.6)]), 2.8, Color("#9c958a"), 0.06)
	# hay, a trough by the barn; a well in the yard on some; two trees
	for i in 3 + n % 3:
		cell.model(Cell.PROPS + "hay_bale.glb", s.gx(bx - side * (6.5 + 1.3 * float(i % 2)), bz + 2.0 - 1.4 * float(i), 0.4 * float(i), 1.3))
	cell.model(Cell.PROPS + "water_trough.glb", s.gx(bx - side * 7.0, bz - 5.5, PI * 0.5, 1.2))
	# (no well: its model's roof reads as a separate piece floating over the yard)
	cell.model(MapDressing.PP, s.gx(-side * (s.hw - 5.0), s.back_z + 6.0, float(n), 1.9))
	cell.model(MapDressing.TT + "tree_large.glb", s.gx(-side * (s.hw - 9.0), 9.0, float(n) * 2.0, 2.4))
	# the paddock: a fenced field on the other side of the lot, a gap in the fence towards the yard
	var px0 := -side * (s.hw - 2.5)
	var px1 := -side * 4.0
	var pz0 := s.back_z + 2.5
	var pz1 := -8.5
	var gap := 1.6 * signf(px1 - px0)
	var segs: Array = [[Vector2(px0, pz0), Vector2(px1, pz0)], [Vector2(px1, pz0), Vector2(px1, pz1)], [Vector2(px0, pz1), Vector2(px0, pz0)],
		[Vector2(px0, pz1), Vector2((px0 + px1) * 0.5 - gap, pz1)], [Vector2((px0 + px1) * 0.5 + gap, pz1), Vector2(px1, pz1)]]
	for seg: Array in segs:
		Fences.run(cell, s, seg[0], seg[1], Fences.RAIL)
	var row: Dictionary = Site.all_info().get(s.id, {})
	row["barn"] = s.at(Vector3(bx, 0, bz + 4.15 * bs))
	row["paddock"] = [s.w2(px0, pz0), s.w2(px1, pz1)]


# ============================================================================================ the roofless houses of Hollowbrook
static func ruin(cell: Cell, s: Site) -> void:
	var n := s.n
	var st := Props.vc_begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3571 * (n + 7)
	var W := s.bw - float([1.0, 2.5, 0.0][n % 3])
	var D := s.bd - float([1.5, 0.5, 2.5][(n / 2) % 3])
	var zf := s.bd * 0.5 - 0.6
	var cz := zf - D * 0.5
	var zb := zf - D
	var half := W * 0.5
	var wall := Color(String(RUIN_WALLS[(n * 5) % RUIN_WALLS.size()]))
	var full := 3.4 + (2.9 if n % 3 == 0 else 0.0)       # how high the walls once stood
	var th := 0.36
	# the floor: old boards under snow, and the stone base all round
	_b(st, Vector3(0, -0.3, cz), Vector3(W + 0.2, 0.9, D + 0.2), STONE.darkened(0.15))
	_b(st, Vector3(0, 0.17, cz), Vector3(W - 0.3, 0.06, D - 0.3), Color("#6b5a4c"))
	# four walls in pieces of 1.5 m: each piece keeps a different share of its height; the years took more from
	# one corner
	var broken_corner := Vector2(half if n % 2 == 0 else -half, zb if (n / 2) % 2 == 0 else zf)
	var walls: Array = [[Vector2(-half, zf), Vector2(half, zf), 0], [Vector2(half, zf), Vector2(half, zb), 2], [Vector2(half, zb), Vector2(-half, zb), 1], [Vector2(-half, zb), Vector2(-half, zf), 3]]
	for wl: Array in walls:
		var a: Vector2 = wl[0]
		var b2: Vector2 = wl[1]
		var face := int(wl[2])
		var ln := a.distance_to(b2)
		var cnt := int(roundf(ln / 1.5))
		var pw := ln / float(cnt)
		var ang: float = [0.0, PI, PI * 0.5, -PI * 0.5][face]
		for i in cnt:
			var c := a.lerp(b2, (float(i) + 0.5) / float(cnt))
			var dist := c.distance_to(broken_corner) / (W + D)
			var keep := clampf(0.25 + dist * 1.5 + rng.randf_range(-0.18, 0.18), 0.18, 1.0)
			var h := maxf(0.6, full * keep)
			var is_door := face == 0 and absf(c.x) < pw * 0.5
			var is_win := not is_door and i % 2 == 1
			var f := Transform3D(Basis(Vector3.UP, ang), Vector3(c.x, 0.15, c.y))
			var col := wall.darkened(0.05 * float((i + face) % 3))
			if is_door:
				# the doorway: two jambs, a lintel if the wall still reaches it, boards nailed across on some
				var jh := minf(h, 2.6)
				for sx: float in [-1.0, 1.0]:
					Props.vc_box(st, Vector3((pw - 1.1) * 0.5 + 0.02, jh, th), f * Transform3D(Basis.IDENTITY, Vector3(sx * (0.55 + (pw - 1.1) * 0.25), jh * 0.5, 0)), col)
				if h > 2.5:
					Props.vc_box(st, Vector3(pw, h - 2.2, th), f * Transform3D(Basis.IDENTITY, Vector3(0, 2.2 + (h - 2.2) * 0.5, 0)), col)
				if n % 2 == 0:
					Props.vc_box(st, Vector3(1.5, 0.18, 0.05), f * Transform3D(Basis(Vector3(0, 0, 1), 0.2), Vector3(0, 1.1, th * 0.5 + 0.03)), Color("#7a6858"))
					Props.vc_box(st, Vector3(1.5, 0.18, 0.05), f * Transform3D(Basis(Vector3(0, 0, 1), -0.15), Vector3(0, 1.7, th * 0.5 + 0.03)), Color("#6b5a4c"))
			elif is_win and h > 1.3:
				# a window hole: wall below the sill, the sides, the lintel if it is still there; boards on some
				Props.vc_box(st, Vector3(pw, 0.95, th), f * Transform3D(Basis.IDENTITY, Vector3(0, 0.475, 0)), col)
				var side_h := minf(h, 2.35) - 0.95
				for sx: float in [-1.0, 1.0]:
					Props.vc_box(st, Vector3(0.24, side_h, th), f * Transform3D(Basis.IDENTITY, Vector3(sx * (pw * 0.5 - 0.12), 0.95 + side_h * 0.5, 0)), col)
				if h > 2.5:
					Props.vc_box(st, Vector3(pw, h - 2.35, th), f * Transform3D(Basis.IDENTITY, Vector3(0, 2.35 + (h - 2.35) * 0.5, 0)), col)
				Props.vc_box(st, Vector3(pw - 0.3, 0.07, th + 0.16), f * Transform3D(Basis.IDENTITY, Vector3(0, 0.98, 0.04)), Color("#8a8580"))
				if (n + i + face) % 3 == 0:
					for by: float in [1.3, 1.75]:
						Props.vc_box(st, Vector3(pw - 0.2, 0.2, 0.05), f * Transform3D(Basis(Vector3(0, 0, 1), 0.08 * (1.0 if by < 1.5 else -1.0)), Vector3(0, by, th * 0.5 + 0.03)), Color("#7a6858"))
			else:
				Props.vc_box(st, Vector3(pw + 0.02, h, th), f * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), col)
				# ivy on some pieces
				if (n * 3 + i + face) % 4 == 0:
					var ih := minf(h, 2.2)
					Props.vc_box(st, Vector3(pw * 0.7, ih, 0.06), f * Transform3D(Basis.IDENTITY, Vector3(0.1, ih * 0.5, th * 0.5 + 0.03)), Color("#4f6b4a"))
	# the chimney still stands; charred rafters lean where the roof was on some
	var chx := (half - 1.2) * (-1.0 if n % 2 == 0 else 1.0)
	HouseKit._chimney(st, Vector3(chx, 0.9, cz - D * 0.15), full + 1.6)
	if n % 3 != 1:
		for i in 3:
			var rz := zb + 1.0 + (D - 2.0) * float(i) / 2.0
			Props.vc_beam(st, Vector3(-broken_corner.x * 0.95, full * 0.8, rz), Vector3(broken_corner.x * 0.2, 0.5 + 0.4 * float(i), rz + 0.4), 0.16, Color("#3a322c"))
	# rubble inside and at the worst corner
	for i in 7:
		var rx := lerpf(0.0, broken_corner.x * 0.85, rng.randf())
		var rz2 := lerpf(cz, broken_corner.y * 0.9 + cz * 0.1, rng.randf())
		var rs := rng.randf_range(0.35, 0.9)
		Props.vc_box(st, Vector3(rs, rs * 0.6, rs * 0.8), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), Vector3(rx, 0.2 + rs * 0.25, rz2)), wall.darkened(rng.randf_range(0.05, 0.3)))
	cell.add_mesh(Cell.BODY, st.commit(), s.xf)
	# (ruin lots are level; the shallow foundation below reaches 0.75 m under the floor)
	# walls you cannot walk through; the doorway stays open
	for wl: Array in walls:
		var a: Vector2 = wl[0]
		var b2: Vector2 = wl[1]
		if int(wl[2]) == 0:
			for sx: float in [-1.0, 1.0]:
				var l := half - 0.75
				Props.collider_box(Vector3(l, 2.4, th), s.xf * Transform3D(Basis.IDENTITY, Vector3(sx * (0.75 + l * 0.5), 1.2, zf)), cell.node)
		else:
			var mid := (a + b2) * 0.5
			Props.collider_box(Vector3(absf(b2.x - a.x) + th, 2.4, absf(b2.y - a.y) + th), s.xf * Transform3D(Basis.IDENTITY, Vector3(mid.x, 1.2, mid.y)), cell.node)
	# ---- taken back by nature: a bare tree, bushes, snow heaps, what is left of the path
	var cf := "res://assets/models/cartoon/kaykit-forest-nature/"
	cell.model(cf + "Tree_Bare_2_B_Color1.glb", s.gx(-broken_corner.x * 0.4, cz + D * 0.1, float(n), 1.5 + 0.2 * float(n % 3)))
	cell.model(MapDressing.PP, s.gx(s.cx + (s.hw - 3.0) * (1.0 if n % 2 == 0 else -1.0), s.back_z + 4.0, float(n) * 1.3, 1.5 + 0.15 * float(n % 4)))
	for i in 3:
		cell.model("res://assets/models/kenney/nature-kit/plant_bushLarge.glb", s.gx(-half - 1.0 + (W + 2.0) * float(i) / 2.0, zf + 1.2 + 0.5 * float(i % 2), float(i + n), 2.6 + 0.4 * float(i % 2)))
	cell.model(Cell.HOL + "snow-pile.glb", s.gx(half * 0.5, zf + 2.0, float(n), 2.0))
	var end_z := s.reach(0.0)
	var pz := zf + 0.8
	var k := 0
	while pz < end_z - 0.6:
		if (n + k) % 3 != 0:
			cell.ribbon(PackedVector2Array([s.w2(0.15 * float(k % 2), pz), s.w2(0.15 * float(k % 2), pz + 0.8)]), 1.1, Color("#8f8a80").darkened(0.06 * float(k % 2)), 0.06, 0.1)
		pz += 1.0
		k += 1
	s.h = {"door": Vector3(0, 0, zf), "wall_z": zf, "w": W}
	s.note("ruin", Vector3(0, 0.2, zf + 0.6), Vector3(W, full, D), {"roofless": true})
