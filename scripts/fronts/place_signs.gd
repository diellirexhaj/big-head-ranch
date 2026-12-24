extends RefCounted
## The signs of the named places of the new map (art seat; the owner: "make building signs better", "signs like
## the ranch or the other ones that show the name of the POI needs to be very cool and fun").
## One table, DESIGNS: place id (MapPlan.places(), names from docs/full/MAP_PLACES.md) -> one sign design. Kinds:
##   pylon     a tall roadside sign on poles, lettered on both faces (downtown, Motor Mile, motel, gas)
##   neon      the same with glowing letters, a tube border and chaser bulbs (fun places downtown)
##   monument  a low stone base with a painted panel (civic places, the bank, the school, parks)
##   carved    a country board on posts under a little shingle roof, two lanterns (farms, woods, the mill)
##   arch      two posts and a lettered beam over the way in, with string lights (market, fair, lodge, camp)
##   fascia    a painted board over the shop door on the building's front, plus a hanging blade sign (Old Town)
##   station   a long railway name board
##   none      no sign (ruins, the hidden house, gift houses)
## "turnoff": a roadside board where you leave the main road for a far place (castle, cave bar, raceway, the
## airfield, Hollowbrook, the woods, the meadows) with the distance. The ranch gate gets RANCH (below).
## Placement comes from MapPlan: the lot's front edge (front, face), its building box (fascia) and the route from
## Old Town (turn-offs). Everything of a district is ONE mesh, plus one small glowing mesh for neon letters,
## bulbs and lanterns (night). Built once, with --newmap only: scripts/mapplan/plan_world.gd calls build(root).
## The tour `--shot ext_art_placesigns` photographs twelve places from the street and from a car, day and night.

const VIS := 300.0            # metres the signs are drawn to (a pylon reads from the road from far)
const CHUNK := 150.0          # signs are merged per district and per square of this size
const TOWN := Vector3(700.0, 2.4, -256.0)   # Old Town, Main Street: where turn-off distances are counted from

## id -> design. text / sub (second line) / font ("bold" Fredoka, "hand" Patrick Hand, "festive", "body")
## / board, ink, trim (colours) / neon: [letters, tube] / side: -1 or 1 (which end of the front) / turnoff: true
const DESIGNS := {
	# ---- Old Town and New Evergreen: fun places in neon, businesses on pylons, civic on stone
	"casino": {"kind": "neon", "text": "The Lucky Reindeer", "sub": "CASINO  -  OPEN LATE", "font": "hand", "neon": ["#ffe9b0", "#ff5a4f"], "h": 7.5, "side": 1},
	"cinema": {"kind": "neon", "text": "Snow Globe", "sub": "PICTURE HOUSE  -  NOW SHOWING", "font": "bold", "neon": ["#fff2c8", "#4fd6c8"], "h": 7.0, "side": -1},
	"arcade": {"kind": "neon", "text": "Pixel Sleigh", "sub": "ARCADE  -  PRIZES", "font": "bold", "neon": ["#4fd6c8", "#ff6aa8"], "h": 6.0, "side": 1},
	"gym": {"kind": "neon", "text": "Snowglove Gym", "sub": "BOXING", "font": "bold", "neon": ["#ff6a5c", "#ffe9b0"], "h": 4.6, "side": -1},
	"hotel": {"kind": "neon", "text": "Marshmallow", "sub": "MOTEL  -  VACANCY", "font": "hand", "neon": ["#ffd6e4", "#7fe0ff"], "h": 8.0, "side": 1},
	"radio": {"kind": "neon", "text": "KRNC 98.6", "sub": "RANCH RADIO  -  ON AIR", "font": "bold", "neon": ["#ff5a4f", "#ffe9b0"], "h": 4.4, "side": 1},
	"market": {"kind": "pylon", "text": "FreshMart", "sub": "Fresh every morning at 4:00", "font": "bold", "board": "#2f6b46", "ink": "#f6efdc", "trim": "#f3ead6", "h": 6.0, "side": 1},
	"bank_hq": {"kind": "monument", "text": "Snowcap Savings", "sub": "Est. 1921", "font": "body", "board": "#24364f", "ink": "#f3e3b8", "side": -1},
	"cityhall": {"kind": "monument", "text": "City Hall", "sub": "& Sheriff's Office", "font": "body", "board": "#3a3532", "ink": "#f3e3b8", "side": 1},
	"clinic": {"kind": "monument", "text": "Doc Hazel's Clinic", "sub": "Check-ups  -  walk in", "font": "body", "board": "#f3f1ea", "ink": "#ad4b46", "side": -1},
	"library": {"kind": "monument", "text": "Old Town Library", "sub": "Books  -  maps  -  warm chairs", "font": "body", "board": "#5f4660", "ink": "#f3e3b8", "side": 1},
	"chapel": {"kind": "carved", "text": "Old Town Chapel", "sub": "Carols at dusk", "font": "hand", "side": -1},
	"butcher": {"kind": "pylon", "text": "The Honest Cut", "sub": "Butcher  -  we buy meat & hides", "font": "bold", "board": "#6b2b2b", "ink": "#f6efdc", "trim": "#e8dcc4", "h": 4.4, "side": 1},
	"furniture": {"kind": "pylon", "text": "Hearth & Home", "sub": "Furniture  -  beds  -  lamps", "font": "hand", "board": "#70511f", "ink": "#f6efdc", "trim": "#e8dcc4", "h": 4.4, "side": -1},
	"outfitters": {"kind": "carved", "text": "Bonk & Bramble", "sub": "Outfitters  -  gun rack inside", "font": "bold", "side": 1},
	"toyworks": {"kind": "carved", "text": "Elf Toy Workshop", "sub": "Elves at work", "font": "hand", "side": -1},
	"xmasmarket": {"kind": "arch", "text": "Christmas Market", "sub": "", "font": "hand", "board": "#6b2b2b", "ink": "#f6e7c4", "side": 0},
	"carpark": {"kind": "pylon", "text": "P  Juniper Car Park", "sub": "", "font": "bold", "board": "#24364f", "ink": "#f3f1ea", "trim": "#f3f1ea", "h": 3.4, "side": 1},
	# ---- Main Street shops (Old Town): painted fascia over the door and a hanging blade sign
	"general": {"kind": "fascia", "text": "Holly's General & Seed", "sub": "Seeds  -  feed  -  gifts", "font": "bold"},
	"diner": {"kind": "fascia", "text": "Jingle Diner", "sub": "Hot food  -  open late", "font": "hand"},
	"post": {"kind": "fascia", "text": "Old Town Post Office", "sub": "Order board inside", "font": "body"},
	"bank": {"kind": "fascia", "text": "Old Town Savings", "sub": "Loans  -  savings", "font": "body"},
	"hardware": {"kind": "fascia", "text": "Nailed It Hardware", "sub": "Kits  -  tools  -  know-how", "font": "bold"},
	"clothes": {"kind": "fascia", "text": "Cozy Threads", "sub": "Boutique & tailoring", "font": "hand"},
	"coffee": {"kind": "none"},   # The Mitten Cup keeps its own green board and lanterns (PlanPlace_coffee), lead 16:00
	"toys": {"kind": "fascia", "text": "Tumbletop Toys", "sub": "Toys  -  games", "font": "hand"},
	"realty": {"kind": "fascia", "text": "Realty", "sub": "Homes  -  land  -  businesses", "font": "body"},
	# ---- Motor Mile & the Works
	"dealer": {"kind": "pylon", "text": "Sleighway Motors", "sub": "Cars  -  trucks  -  tractors", "font": "bold", "board": "#2f3e55", "ink": "#f3efe4", "trim": "#c9952f", "h": 8.5, "side": 1},
	"trailers": {"kind": "pylon", "text": "Sleighway Trailers", "sub": "Stock and flat  -  rent or buy", "font": "bold", "board": "#2f3e55", "ink": "#f3efe4", "trim": "#c9952f", "h": 5.0, "side": -1},
	"tuning": {"kind": "neon", "text": "Tinsel & Torque", "sub": "TUNING  -  PAINT", "font": "bold", "neon": ["#4fd6c8", "#ff5a4f"], "h": 6.0, "side": 1},
	"garage": {"kind": "pylon", "text": "Wrench & Wreath", "sub": "Tow  -  repair  -  paint", "font": "bold", "board": "#3f6585", "ink": "#f3efe4", "trim": "#e8dcc4", "h": 5.5, "side": -1},
	"gas": {"kind": "pylon", "text": "Snowcap Gas", "sub": "FUEL  -  SNACKS  -  ICE SCRAPERS", "font": "bold", "board": "#24333c", "ink": "#9fe0c8", "trim": "#f3f1ea", "h": 7.0, "side": 1, "glow": true},
	"gas2": {"kind": "pylon", "text": "Snowcap Gas", "sub": "FUEL  -  SNACKS  -  ICE SCRAPERS", "font": "bold", "board": "#24333c", "ink": "#9fe0c8", "trim": "#f3f1ea", "h": 7.0, "side": 1, "glow": true},
	"lumber": {"kind": "carved", "text": "Timberline Lumber Mill", "sub": "Logs in  -  planks out", "font": "bold", "side": 1},
	# ---- parks, the lake, the fair
	"funfair": {"kind": "arch", "text": "Frosty Fun Fair", "sub": "rides  -  games  -  candy floss", "font": "hand", "board": "#b8473d", "ink": "#fff2c8", "side": 0, "bulbs": true},
	"windmillgreen": {"kind": "carved", "text": "Windmill Green", "sub": "Park", "font": "hand", "side": 1},
	"snowmanpark": {"kind": "carved", "text": "Snowman Park", "sub": "Build one!", "font": "hand", "side": -1},
	"school": {"kind": "monument", "text": "Maple Hill School", "sub": "Est. 1958", "font": "body", "board": "#2f4a3a", "ink": "#f3e3b8", "side": 1},
	"rink": {"kind": "arch", "text": "The Big Freeze", "sub": "Rink & Cocoa Cabins", "font": "hand", "board": "#2f5560", "ink": "#f3f1ea", "side": 0, "bulbs": true},
	"pondpark": {"kind": "carved", "text": "Glimmerfrost Lake Park", "sub": "Warming hut", "font": "hand", "side": -1},
	# ---- the country
	"livestock": {"kind": "carved", "text": "Bramble Livestock Market", "sub": "Buy  -  sell  -  trailers", "font": "bold", "side": 1},
	"auction": {"kind": "carved", "text": "Willow Creek Horse Auction", "sub": "& grandstand", "font": "bold", "side": -1},
	"snowberry": {"kind": "carved", "text": "Snowberry Farm", "sub": "Fresh eggs", "font": "hand", "side": 1},
	"treefarm": {"kind": "carved", "text": "Evergreen Acres", "sub": "U-cut Christmas trees", "font": "hand", "side": -1},
	"sledhill": {"kind": "carved", "text": "Sled Hill", "sub": "Hold on tight!", "font": "hand", "side": 1},
	"campground": {"kind": "arch", "text": "Frostfire Campground", "sub": "", "font": "hand", "board": "#5f4027", "ink": "#f3e3b8", "side": 0, "turnoff": true},
	"northpole": {"kind": "arch", "text": "North Pole Lodge", "sub": "", "font": "hand", "board": "#6b2b2b", "ink": "#f6e7c4", "side": 0, "bulbs": true, "turnoff": true},
	"range": {"kind": "carved", "text": "Bramble's Range", "sub": "Try any gun free", "font": "bold", "side": 1, "turnoff": true},
	"meadows_trailhead": {"kind": "carved", "text": "Whitetail Meadows", "sub": "Hunting ground", "font": "hand", "side": 1, "antlers": true, "turnoff": true},
	"raceway": {"kind": "pylon", "text": "Frostbite Raceway", "sub": "Paddock  -  pit lane", "font": "bold", "board": "#1f2228", "ink": "#f3f1ea", "trim": "#b8473d", "h": 6.5, "side": 1, "checker": true, "turnoff": true},
	"dragstrip": {"kind": "pylon", "text": "Snowblast Dragway", "sub": "402 m  -  staging", "font": "bold", "board": "#1f2228", "ink": "#ffd25a", "trim": "#f3f1ea", "h": 6.0, "side": -1, "checker": true},
	"station": {"kind": "station", "text": "Evergreen Station", "sub": "", "font": "body", "board": "#24364f", "ink": "#f3f1ea", "side": 1},
	"castle": {"kind": "monument", "text": "Snowcrown Castle", "sub": "Gate open by day", "font": "hand", "board": "#4a4e57", "ink": "#f3e3b8", "side": 1, "turnoff": true},
	"cavebar": {"kind": "neon", "text": "The Hollow Note", "sub": "CAVE BAR  -  LIVE MUSIC", "font": "hand", "neon": ["#ffe9b0", "#7fe0ff"], "h": 3.6, "side": 1, "turnoff": true},
	"terminal": {"kind": "monument", "text": "Northwind Airfield", "sub": "Office  -  freight board  -  hangars", "font": "body", "board": "#2f5560", "ink": "#f3f1ea", "side": 1, "turnoff": true},
	"hb_school": {"kind": "none", "turnoff": true, "turnoff_text": "Hollowbrook", "turnoff_sub": "road closed  -  keep out", "ruin": true},
	# ---- no sign of their own (ruins, the hidden house, landmarks, homes)
	"hb_workshop": {"kind": "none"}, "hb_tower": {"kind": "none"}, "ruin_mill": {"kind": "none"}, "mansion": {"kind": "none"},
	"watertower": {"kind": "none"}, "windmills": {"kind": "none"}, "hangars": {"kind": "none"},
	"gift1": {"kind": "none"}, "gift2": {"kind": "none"}, "gift3": {"kind": "none"}, "gift4": {"kind": "none"}, "gift5": {"kind": "none"},
}

## The ranch gate: a proud carved board beside the drive where it meets the road.
const RANCH := {"kind": "carved", "text": "Big Head Ranch", "sub": "family ranch  -  est. 1952", "font": "hand", "big": true}

## Which of today's signs each new sign replaces (the place builders remove theirs when these are in). Signs that
## are lettering on a building's own front (casino, cinema, arcade, bank, cave bar ...) stay: they are part of
## the building. PARKING boards and street names stay too.
const REPLACES := {
	"ranch": "scripts/map_builder.gd _build_ranch: _sign(.., \"BIG HEAD RANCH\", .., \"hanging\") at the gate (line ~707)",
	"gas": "scripts/map_builder.gd: _sign(t, .., \"Snowcap Gas\", ..) at the west gate station (~1300)",
	"gas2": "scripts/map_expansion.gd: MapBuilder._sign(a, .., \"Snowcap Gas\", ..) (~191)",
	"dealer": "scripts/map_builder.gd: the two _sign(t, .., \"Sleighway Motors\", ..) at the car lot (~1359, ~1360)",
	"general": "scripts/map_builder.gd shop loop: _sign(t, Vector3(spot..), label, ..) for SHOP_SPOTS (~1157) - one per Main Street shop",
	"diner": "same shop loop (~1157)", "post": "same shop loop (~1157)", "bank": "same shop loop (~1157)",
	"hardware": "same shop loop (~1157)", "clothes": "same shop loop (~1157); Cozy Threads' own front sign CozySign (scripts/ext/outfits/cozy_front.gd ~137)",
	"coffee": "scripts/map_dense.gd business row: _sign_at(d, sp, title, ..) (~380)", "toys": "scripts/map_dense.gd business row (~380)",
	"realty": "same shop loop (~1157)", "hotel": "scripts/map_dense.gd business row: Marshmallow Motel (~380)",
	"castle": "scripts/poi/castle.gd: both \"SNOWCROWN CASTLE\" signs (~1053, ~1055); keep PARKING (~1054)",
	"raceway": "scripts/poi/raceway.gd: \"FROSTBITE RACEWAY\" (~478) and \"<- Frostbite Raceway\" (~480); keep PARKING and the lap board",
	"northpole": "scripts/map_expansion.gd: MapBuilder._sign(n, .., \"North Pole Lodge\", ..) (~361)",
	"sledhill": "scripts/map_expansion.gd: \"Sled Hill\nride a sled from the top!\" (~409)",
	"lumber": "scripts/map_expansion.gd: \"Timberline Lumber Mill\" (~444)",
	"campground": "scripts/map_expansion.gd: \"Frostfire Campground\" (~471)",
	"cityhall": "scripts/map_expansion.gd: \"Town Hall\" (~261)", "library": "scripts/map_expansion.gd: \"Old Town Library\" (~262)",
	"station": "scripts/map_expansion.gd: \"Old Town Station\" (~292)",
	"snowberry": "scripts/map_dressing.gd: \"Snowberry Farm\" (~679)", "auction": "scripts/map_dressing.gd: \"Willow Creek Horse Auction\" (~708)",
	"chapel": "scripts/map_dressing.gd: \"Old Town Chapel\nCarols at dusk\" (~886)", "xmasmarket": "scripts/map_dressing.gd: \"Christmas Market\" (~998)",
	"pondpark": "scripts/map_dressing.gd: \"Frosty Pond\nSkating & Drifting\" (~866) and scripts/map_builder.gd \"Frosty Pond\" (~579)",
	"radio": "scripts/map_dense.gd: \"KRNC 98.6  Ranch Radio\" (~505)", "funfair": "scripts/map_dense.gd: \"Frosty Fun Fair\" (~557)",
	"snowmanpark": "scripts/map_dense.gd: \"Snowman Park\" (~591)", "toyworks": "scripts/map_dense.gd: \"Elf Toy Workshop\" (~624)",
	"treefarm": "scripts/map_dense.gd: \"Evergreen Acres\nU-Cut Christmas Trees\" (~650)",
	"tuning": "scripts/ext/tuning/tuning_garage.gd: MapBuilder._sign(g, .., \"Tinsel & Torque\nCar Tuning\", ..) (~278)",
}

static var spots: Dictionary = {}      # id -> Transform3D of its main sign (the tour photographs from these)
static var stats: Dictionary = {}


## Will: build every place sign of the plan under `root` (one node "PlaceSigns", a child per district).
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	spots.clear()
	var part := MapPlan.part_root(root, "PlaceSigns")
	var tools: Dictionary = {}     # district -> [SurfaceTool, glow SurfaceTool]
	var count := 0
	var used: Array[Vector3] = []     # where turn-off boards already stand
	var pending: Array = []           # fascia signs: placed once the shops' walls stand
	for p: Dictionary in MapPlan.places():
		var id := String(p.get("id", ""))
		var d: Dictionary = DESIGNS.get(id, {})
		if d.is_empty():
			continue
		var lot := MapPlan.lot(String(p.get("lot", "")))
		if lot.is_empty():
			continue
		var dist := String(lot.get("district", p.get("district", "")))
		var n := id.hash() & 0xffff
		var kind := String(d.get("kind", "none"))
		if kind == "fascia":
			# needs the shop's wall: placed after the place builders have stood their buildings (see _fascia_pass)
			pending.append({"id": id, "xf": _place_xf(lot, d), "d": d, "n": n, "lot": lot, "dist": dist})
		elif kind != "none":
			var xf := _clear(_place_xf(lot, d), _half_w(d))
			var pair: Array = _tools(tools, _chunk(dist, xf.origin))
			_sign(pair[0], pair[1], xf, d, n, lot)
			spots[id] = xf
			count += 1
		if bool(d.get("turnoff", false)):
			var tx := _turnoff_xf(p, lot)
			if tx != Transform3D.IDENTITY:
				# two far places down the same road (the castle and the cave bar): their boards stand side by side,
				# judged after each has been moved clear of the roads
				var base := _clear(tx, 2.8)
				tx = base
				for off: float in [0.0, 6.0, -6.0, 12.0, -12.0, 18.0, -18.0, 24.0, -24.0]:
					var c := base
					c.origin += c.basis.x * off
					c = _clear(c, 2.8)
					var clash := false
					for u: Vector3 in used:
						if Vector2(u.x, u.z).distance_to(Vector2(c.origin.x, c.origin.z)) < 6.0:
							clash = true
					if not clash:
						tx = c
						if off != 0.0:
							print("[placesigns] %s turnoff board %.0f m along the road, clear of the other boards" % [id, off])
						break
				used.append(tx.origin)
				var dd := _turnoff_design(p, d, tx)
				var tpair: Array = _tools(tools, _chunk(String(MapPlan.lot_at(tx.origin.x, tx.origin.z).get("district", dist)), tx.origin))
				_sign(tpair[0], tpair[1], tx, dd, n + 7, {})
				spots[id + "_turnoff"] = tx
				count += 1
	# the ranch gate
	# (the ranch board is placed in the late pass: it looks for a spot with a clear view of the drive)
	for key: String in tools:
		var holder := MapPlan.district_root(part, key.get_slice("|", 0))
		var pair: Array = tools[key]
		var mi := Props.vc_commit(pair[0], holder, 0.8, VIS, true)
		mi.name = "Signs_" + key.get_slice("|", 1)
		var g := _commit_glow(pair[1], holder)
		if g:
			g.name = "Glow_" + key.get_slice("|", 1)
	stats = {"signs": count, "meshes": tools.size(), "ms": (Time.get_ticks_usec() - t0) / 1000.0}
	part.set_meta("spots", spots.duplicate())     # where each sign stands (tours read it from the node)
	part.set_meta("stats", stats.duplicate())
	part.set_meta("kit", load("res://scripts/fronts/place_signs.gd"))   # keeps this script loaded for the later pass
	_later(part, pending)
	print("[placesigns] %d signs in %d meshes in %.1f ms" % [count, tools.size(), stats["ms"]])


## One mesh per district and 150 m square: the draw distance is measured from a mesh's middle, so a whole
## district in one mesh vanished when its middle was far away.
static func _chunk(dist: String, at: Vector3) -> String:
	return "%s|%d_%d" % [dist if dist != "" else "country", floori(at.x / CHUNK), floori(at.z / CHUNK)]


static func _tools(tools: Dictionary, dist: String) -> Array:
	if not tools.has(dist):
		tools[dist] = [Props.vc_begin(), Props.vc_begin()]
	return tools[dist]


static func _commit_glow(st: SurfaceTool, parent: Node3D) -> MeshInstance3D:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := Toon.mat(Color.WHITE, 0.0, 2.2)
	if m is ShaderMaterial:
		m = (m as ShaderMaterial).duplicate()
		(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
		(m as ShaderMaterial).set_shader_parameter("emission_from_color", true)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = VIS * Settings.view_scale()
	parent.add_child(mi)
	return mi


## Runs the fascia pass a few physics frames later, when the place builders' walls stand and collide.
static func _later(part: Node3D, pending: Array) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for i in 4:
		await tree.physics_frame
	if is_instance_valid(part):
		_fascia_pass(part, pending)


# ============================================================================================ placement
## About half the width of a sign of this design (metres), for keeping it off the roads.
static func _half_w(d: Dictionary) -> float:
	var text := String(d.get("text", ""))
	var font := String(d.get("font", "bold"))
	match String(d.get("kind", "")):
		"pylon", "neon":
			var cap := clampf(float(d.get("h", 6.0)) * 0.1, 0.38, 0.75)
			return _width(text, String(d.get("sub", "")), font, cap, 2.4, 7.5) * 0.5 + 0.3
		"monument":
			return _width(text, String(d.get("sub", "")), font, 0.36, 2.6, 6.5) * 0.5 + 0.8
		"arch":
			return clampf(FrontGeo.text_width(text, font, 0.5) + 2.0, 6.0, 12.0) * 0.5 + 0.4
		"station":
			return clampf(FrontGeo.text_width(text, "body", 0.42) + 1.0, 4.0, 9.0) * 0.5
		"carved":
			return 4.6 if bool(d.get("big", false)) else 2.6
	return 2.5


## Moves a free-standing sign away from any road until it and both its ends are 1.5 m clear of the carriageway.
static func _clear(xf: Transform3D, half_w: float) -> Transform3D:
	var right := xf.basis * Vector3(1, 0, 0)
	for k in 40:
		var bad := Vector3.ZERO
		for t: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var q := xf.origin + right * (half_w * t)
			if MapPlan.on_road(q.x, q.z, 1.5):
				var nr := MapPlan.nearest_road(q.x, q.z)
				if nr.is_empty():
					continue
				var away := q - (nr["point"] as Vector3)
				away.y = 0.0
				bad += away.normalized() if away.length() > 0.01 else -(xf.basis * Vector3(0, 0, 1))
		if bad == Vector3.ZERO:
			break
		xf.origin += bad.normalized() * 0.5
	xf.origin.y = MapPlan.surface_height(xf.origin.x, xf.origin.z) - 0.05
	return xf


## Main Street fascia, once the place builders' buildings stand: a wall within 0.3 m behind the planned board =
## the fascia (and its hanging blade sign) goes on it; no wall = the name on its own two posts at the lot front.
static func _fascia_pass(part: Node3D, pending: Array) -> void:
	var space := part.get_world_3d().direct_space_state
	var tools: Dictionary = {}
	var spots_now: Dictionary = part.get_meta("spots", {})
	var walls := 0
	var posts := 0
	var rg := _ranch_spot(part, space)
	if rg != Transform3D.IDENTITY:
		var rpair: Array = _tools(tools, _chunk("ranch", rg.origin))
		_sign(rpair[0], rpair[1], rg, RANCH, 1952, {})
		spots_now["ranch"] = rg
	for row: Dictionary in pending:
		var xf: Transform3D = row["xf"]
		var d: Dictionary = row["d"]
		var lot: Dictionary = row["lot"]
		var face := xf.basis * Vector3(0, 0, 1)
		var pair: Array
		var shop := _shop_face(part, String(row["id"]), lot, xf)
		if not shop.is_empty():
			var sx: Transform3D = shop["xf"]
			pair = _tools(tools, _chunk(String(row["dist"]), sx.origin))
			_fascia(pair[0], pair[1], sx, d, int(row["n"]), lot, true, float(shop["w"]), float(shop["y"]))
			spots_now[String(row["id"])] = sx
			walls += 1
			continue
		var wall := _wall_at(space, xf, face, String(row["id"]), lot, part)
		if wall.size() == 2:
			var at := Transform3D(xf.basis, wall[0] as Vector3)
			pair = _tools(tools, _chunk(String(row["dist"]), at.origin))
			_fascia(pair[0], pair[1], at, d, int(row["n"]), lot, true)
			spots_now[String(row["id"])] = at
			walls += 1
		else:
			var dd := d.duplicate()
			dd["kind"] = "carved"
			dd["roofless"] = true
			var fx := _clear(_place_xf(lot, {"kind": "carved", "side": 1}), 2.6)
			pair = _tools(tools, _chunk(String(row["dist"]), fx.origin))
			_carved(pair[0], pair[1], fx, dd, int(row["n"]))
			spots_now[String(row["id"])] = fx
			posts += 1
	for key: String in tools:
		var holder := MapPlan.district_root(part, key.get_slice("|", 0))
		var pair: Array = tools[key]
		var mi := Props.vc_commit(pair[0], holder, 0.8, VIS, true)
		mi.name = "Fascia_" + key.get_slice("|", 1)
		var g := _commit_glow(pair[1], holder)
		if g:
			g.name = "FasciaGlow_" + key.get_slice("|", 1)
	part.set_meta("spots", spots_now)
	part.set_meta("fascia", {"on_walls": walls, "on_posts": posts})
	print("[placesigns] Main Street fascia: %d on their shop's wall, %d on their own posts (no wall found)" % [walls, posts])


## The shop's front wall for its fascia: [point at the board's foot on the wall, its face], or [] when the shop has
## no front within reach. The re-housed shops' colliders are their box scaled to 0.95, so the visible wall stands a
## little in front of the collider: a ray finds the collider (layer 1, from 0.6 m in front of the plan's line to
## 2.5 m behind it, at the middle and both ends, 2.7 m and 3.9 m up), then the shop's own meshes (its PlanShop_ /
## PlanPlace_ node) give the visible front within 0.9 m in front of the collider; the board's back goes onto it.
static func _wall_at(space: PhysicsDirectSpaceState3D, xf: Transform3D, face: Vector3, id: String, lot: Dictionary, part: Node3D) -> Array:
	var right := xf.basis * Vector3(1, 0, 0)
	var hit_d := -INF          # how far in front of the plan's line the collider face stands (negative = behind)
	for h: float in [2.7, 3.9]:
		for t: float in [-1.4, 0.0, 1.4]:
			var p := xf.origin + Vector3(0, h, 0) + right * t
			var q := PhysicsRayQueryParameters3D.create(p + face * 0.6, p - face * 2.5, 1)
			q.collide_with_areas = false
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				return []
			var d := 0.6 - (p + face * 0.6).distance_to(hit["position"] as Vector3)
			hit_d = maxf(hit_d, d)
	var front := hit_d
	var vis := _visible_front(part, id, lot, hit_d)
	if vis > -INF:
		front = vis
	return [xf.origin + face * (front + 0.01), face]


## The visible front of a shop (metres in front of the plan's fascia line) from its own meshes that span the board's
## height and its middle, within 0.9 m in front of the collider face; -INF if none.
static func _visible_front(part: Node3D, id: String, lot: Dictionary, hit_d: float) -> float:
	var top := part.get_tree().root
	var f := top.find_child("PlanShop_" + id, true, false) as Node3D
	if f == null:
		f = top.find_child("PlanPlace_" + id, true, false) as Node3D
	if f == null:
		return -INF
	var bd := float((lot.get("bld", {"d": 10.0}) as Dictionary).get("d", 10.0))
	var line := MapPlan.lot_xform(lot) * Transform3D(Basis.IDENTITY, Vector3(0, 0, bd * 0.5 + 0.02))
	var inv := line.affine_inverse()
	var best := -INF
	for mi in Toon._all_meshes(f):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null or not m.is_visible_in_tree():
			continue
		var a := m.mesh.get_aabb()
		var gx := inv * m.global_transform
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for i in 8:
			var c := gx * a.get_endpoint(i)
			lo = lo.min(c)
			hi = hi.max(c)
		if lo.y > 2.7 or hi.y < 3.9 or hi.x < -0.5 or lo.x > 0.5:
			continue
		if hi.z < hit_d - 0.05 or hi.z > hit_d + 0.9:
			continue
		best = maxf(best, hi.z)
	return best


## The re-housed shop's own front for its fascia: the frontmost tall collider box of its PlanShop_ / PlanPlace_
## node on the lot's frontage (its building), the board centred on that building and as wide as its wall allows,
## its back on the building's visible front (its meshes - the colliders are the model's box at 0.95), above the
## awning when the building is tall enough. {} when the shop has no such building.
static func _shop_face(part: Node3D, id: String, lot: Dictionary, xf: Transform3D) -> Dictionary:
	var top := part.get_tree().root
	var f := top.find_child("PlanShop_" + id, true, false) as Node3D
	if f == null:
		f = top.find_child("PlanPlace_" + id, true, false) as Node3D
	if f == null:
		return {}
	var inv := xf.affine_inverse()
	var bw := float((lot.get("bld", {"w": 10.0}) as Dictionary).get("w", 10.0))
	var box := AABB()
	var found := false
	for nd: Node in f.find_children("*", "StaticBody3D", true, false):
		var body := nd as StaticBody3D
		for o: int in body.get_shape_owners():
			var ot := inv * body.global_transform * body.shape_owner_get_transform(o)
			for k in body.shape_owner_get_shape_count(o):
				var bs := body.shape_owner_get_shape(o, k) as BoxShape3D
				if bs == null:
					continue
				var a := ot * AABB(-bs.size * 0.5, bs.size)
				if a.size.x < 4.0 or a.size.z < 3.0 or a.position.y > 1.5 or a.end.y < 4.0:
					continue
				if a.end.x < -bw * 0.5 or a.position.x > bw * 0.5 or a.end.z < -14.0 or a.end.z > 4.0:
					continue
				if not found or a.end.z > box.end.z:
					box = a
					found = true
	if not found:
		return {}
	var cx := box.get_center().x
	var y := 4.4 if box.end.y >= 5.3 else 3.35
	var front := box.end.z
	var vis := -INF
	for mi in Toon._all_meshes(f):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null or not m.is_visible_in_tree():
			continue
		var a := (inv * m.global_transform) * m.mesh.get_aabb()
		if a.position.y > y - 0.4 or a.end.y < y + 0.4 or a.end.x < cx - 0.5 or a.position.x > cx + 0.5:
			continue
		if a.end.z < front - 0.05 or a.end.z > front + 0.9:
			continue
		vis = maxf(vis, a.end.z)
	if vis > -INF:
		front = vis
	elif f.name.begins_with("PlanShop_"):
		front = box.get_center().z + box.size.z * 0.5 / 0.95   # MapBuilder._box_collider_for: the model's box at 0.95
	return {"xf": Transform3D(xf.basis, xf * Vector3(cx, 0.0, front + 0.01)), "w": box.size.x, "y": y}


## The ranch board: beside Ranch Drive just outside the gate, turned to the cars coming up the drive, at the first
## spot with nothing between it and the drive - no pine of the wood within 3 m of the lines from the board's middle
## and both ends to points along the drive (a 6 m wide cone; the wood's own list of its trees, as their trunks are
## only solid near a player) and no ray to the drive blocked (the arch's posts, fences). Else the least blocked.
static func _ranch_spot(part: Node3D, space: PhysicsDirectSpaceState3D) -> Transform3D:
	var r: Dictionary = MapPlan.data().get("ranch", {})
	var g: Array = r.get("gate", [])
	var plot: Array = r.get("plot", [])
	if g.size() < 2 or plot.size() < 4:
		return Transform3D.IDENTITY
	var gate := Vector3(float(g[0]), 0.0, float(g[1]))
	var centre := Vector3(float(plot[0]) + float(plot[2]) * 0.5, 0.0, float(plot[1]) + float(plot[3]) * 0.5)
	var into := centre - gate
	into.y = 0.0
	into = into.normalized() if into.length() > 0.1 else Vector3(-1, 0, 0)
	var perp := Vector3(into.z, 0, -into.x)
	var pines := _pines_near(part, gate, 60.0)
	var views: Array = []
	for k: float in [10.0, 16.0, 22.0, 28.0]:
		views.append(gate - into * k)
	var best := Transform3D.IDENTITY
	var best_n := 1 << 30
	for c: Array in [[-1.0, 4.0, 5.5], [1.0, 4.0, 5.5], [-1.0, 7.0, 5.5], [1.0, 7.0, 5.5], [-1.0, 10.0, 5.5],
			[1.0, 10.0, 5.5], [-1.0, 4.0, 8.0], [1.0, 4.0, 8.0], [-1.0, 14.0, 5.5], [1.0, 14.0, 5.5]]:
		var xf := Transform3D(Basis.IDENTITY, gate - into * float(c[1]) + perp * (float(c[0]) * float(c[2])))
		for _i in 2:   # turned to the drive 18 m out, cleared of the roads, turned again
			var aim := gate - into * 18.0 - xf.origin
			xf = _clear(Transform3D(Basis(Vector3.UP, _yaw_of(aim.x, aim.z)), xf.origin), 4.8)
		var n := _ranch_blockers(xf, views, pines, space)
		if n == 0:
			print("[placesigns] ranch board at %s: nothing between it and the drive (%d pines near)" % [str(xf.origin.snappedf(0.1)), pines.size()])
			return xf
		if n < best_n:
			best = xf
			best_n = n
	print("[placesigns] ranch board at %s: %d things still between it and the drive (%d pines near)" % [str(best.origin.snappedf(0.1)), best_n, pines.size()])
	return best


## How many things stand between the ranch board and the drive (see _ranch_spot).
static func _ranch_blockers(xf: Transform3D, views: Array, pines: PackedVector2Array, space: PhysicsDirectSpaceState3D) -> int:
	var right := xf.basis * Vector3(1, 0, 0)
	var n := 0
	var l0 := Vector2(xf.origin.x - right.x * 4.8, xf.origin.z - right.z * 4.8)
	var l1 := Vector2(xf.origin.x + right.x * 4.8, xf.origin.z + right.z * 4.8)
	for p: Vector2 in pines:   # a trunk through the board itself
		if Geometry2D.get_closest_point_to_segment(p, l0, l1).distance_to(p) < 1.2:
			n += 1
	for e: Vector3 in [xf.origin, xf.origin + right * 3.5, xf.origin - right * 3.5]:
		var a := Vector2(e.x, e.z)
		for v: Vector3 in views:
			var b := Vector2(v.x, v.z)
			var ab := b - a
			for p: Vector2 in pines:
				if (p - a).dot(ab) <= 0.0:
					continue   # behind the board
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 3.0:
					n += 1
			var tgt := Vector3(v.x, MapPlan.surface_height(v.x, v.z) + 1.6, v.z)
			var q := PhysicsRayQueryParameters3D.create(e + Vector3(0, 2.4, 0), tgt)
			q.collide_with_areas = false
			if not space.intersect_ray(q).is_empty():
				n += 1
	return n


## Where the wood's pines stand within r of a point (PlanForest's Wood keeps them per 50 m chunk, 12 numbers a
## tree: its transform), as ground points.
static func _pines_near(part: Node3D, at: Vector3, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var fr := part.get_tree().root.find_child("PlanForest", true, false)
	var wood: Node = fr.get_node_or_null("Wood") if fr else null
	if wood == null:
		return out
	var places: Variant = wood.get("places")
	if not (places is Dictionary):
		return out
	var c := Vector2(at.x, at.z)
	for key: Variant in places:
		if not (key is Vector2i):
			continue
		var kk := key as Vector2i
		if Vector2((float(kk.x) + 0.5) * 50.0, (float(kk.y) + 0.5) * 50.0).distance_to(c) > r + 40.0:
			continue
		for buf: Variant in (places[key] as Array):
			if not (buf is PackedFloat32Array):
				continue
			var b := buf as PackedFloat32Array
			for i in range(0, b.size() - 11, 12):
				var p := Vector2(b[i + 3], b[i + 11])
				if p.distance_to(c) < r:
					out.append(p)
	return out


static func _c(v: Variant, fallback: Color) -> Color:
	return Color.html(String(v)) if v != null and Color.html_is_valid(String(v)) else fallback


static func _yaw_of(fx: float, fz: float) -> float:
	return atan2(fx, fz)


## Where a place's main sign stands: on the lot's front edge, to one side of the door, set a little back, facing
## the street. Fascia: on the building box's front wall over the door.
static func _place_xf(lot: Dictionary, d: Dictionary) -> Transform3D:
	var face: Array = lot.get("face", [0.0, 1.0])
	var fx := float(face[0])
	var fz := float(face[1])
	var yaw := _yaw_of(fx, fz)
	var basis := Basis(Vector3.UP, yaw)
	var kind := String(d.get("kind", ""))
	if kind == "fascia":
		var lx := MapPlan.lot_xform(lot)
		var bd := float((lot["bld"] as Dictionary)["d"])
		return lx * Transform3D(Basis.IDENTITY, Vector3(0, 0, bd * 0.5 + 0.02))
	var front: Array = lot.get("front", [lot["x"], lot["z"]])
	var w := float(lot.get("w", 12.0))
	var right := basis * Vector3(1, 0, 0)          # along the front edge
	var side := float(d.get("side", 1))
	var along := 0.0 if side == 0.0 else side * clampf(w * 0.5 - (3.0 if kind in ["pylon", "neon"] else 2.2), 0.0, 14.0)
	var back := 1.6 if kind in ["pylon", "neon"] else 1.2
	if kind == "arch":
		back = 0.4
	var p := Vector3(float(front[0]), 0.0, float(front[1])) + right * along - Vector3(fx, 0, fz) * back
	p.y = _ground(p.x, p.z, lot)
	return Transform3D(basis, p)


static func _ground(x: float, z: float, lot: Dictionary) -> float:
	var y := MapPlan.surface_height(x, z)
	if not lot.is_empty():
		y = maxf(y, float(lot.get("y", y)) - 0.4)
	return y - 0.05


## The board at the turn-off: where the route from Old Town leaves the last bigger road for the place's own street.
static func _turnoff_xf(p: Dictionary, lot: Dictionary) -> Transform3D:
	var door: Array = lot.get("door", [p["x"], p["z"]])
	var to := Vector3(float(door[0]), 0.0, float(door[1]))
	var info := MapPlan.route_info(TOWN, to)
	var pts: PackedVector3Array = info["points"]
	if pts.size() < 3:
		return Transform3D.IDENTITY
	var street := String(lot.get("road", ""))
	# walk back from the place to the last point on the place's own street, then on to the first point on another
	# road (turning circles and the door itself do not count): that point is the turn-off
	var on_street := -1
	for i in range(pts.size() - 1, 0, -1):
		if String(MapPlan.nearest_road(pts[i].x, pts[i].z).get("name", "")) == street:
			on_street = i
			break
	var turn := -1
	if on_street > 0:
		for i in range(on_street - 1, -1, -1):
			var nm := String(MapPlan.nearest_road(pts[i].x, pts[i].z).get("name", ""))
			if nm != street and nm != "turning circle":
				turn = i
				break
	if turn < 0 or turn >= pts.size() - 1:
		return Transform3D.IDENTITY
	var j := pts[turn]
	var k := mini(turn + 1, pts.size() - 1)
	var dir := Vector3(pts[k].x - j.x, 0, pts[k].z - j.z)
	if dir.length() < 0.5 and k + 1 < pts.size():
		dir = Vector3(pts[k + 1].x - j.x, 0, pts[k + 1].z - j.z)
	if dir.length() < 0.1:
		return Transform3D.IDENTITY
	dir = dir.normalized()
	var perp := Vector3(dir.z, 0, -dir.x)
	var pos := j + dir * 9.0 + perp * 7.5
	if not MapPlan.free_ground(pos.x, pos.z, 1.0):
		pos = j + dir * 9.0 - perp * 7.5
	pos.y = MapPlan.surface_height(pos.x, pos.z) - 0.05
	# it faces back along the main road, the way drivers come from
	var facing := -dir
	return Transform3D(Basis(Vector3.UP, _yaw_of(facing.x, facing.z)), pos)


static func _turnoff_design(p: Dictionary, d: Dictionary, tx: Transform3D) -> Dictionary:
	var door := MapPlan.door(String(p.get("id", "")))
	var km := tx.origin.distance_to(door) / 1000.0
	var txt := String(d.get("turnoff_text", d.get("text", p.get("name", ""))))
	var sub := String(d.get("turnoff_sub", ("%.1f km" % km) if km >= 0.25 else "%d m" % int(km * 1000.0)))
	var out := {"kind": "carved", "text": txt, "sub": sub, "font": String(d.get("font", "hand")), "arrow": 1, "roofless": true}
	if bool(d.get("ruin", false)):
		out["weathered"] = true
		out["font"] = "hand"
	if bool(d.get("antlers", false)):
		out["antlers"] = true
	return out


static func _ranch_xf() -> Transform3D:
	var r: Dictionary = MapPlan.data().get("ranch", {})
	var g: Array = r.get("gate", [])
	var plot: Array = r.get("plot", [])
	if g.size() < 2 or plot.size() < 4:
		return Transform3D.IDENTITY
	var gate := Vector3(float(g[0]), 0.0, float(g[1]))
	# the drive runs from the gate into the ranch; the board stands just outside the gate, beside the drive,
	# facing the road
	var centre := Vector3(float(plot[0]) + float(plot[2]) * 0.5, 0.0, float(plot[1]) + float(plot[3]) * 0.5)
	var into := centre - gate
	into.y = 0.0
	into = into.normalized() if into.length() > 0.1 else Vector3(-1, 0, 0)
	var perp := Vector3(into.z, 0, -into.x)
	var pos := gate - into * 3.0 + perp * 6.5
	pos.y = MapPlan.surface_height(pos.x, pos.z) - 0.05
	var facing := -into
	return Transform3D(Basis(Vector3.UP, _yaw_of(facing.x, facing.z)), pos)


# ============================================================================================ the sign kinds
static func _sign(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int, lot: Dictionary) -> void:
	match String(d.get("kind", "")):
		"pylon":
			_pylon(st, gl, xf, d, n, false)
		"neon":
			_pylon(st, gl, xf, d, n, true)
		"monument":
			_monument(st, gl, xf, d, n)
		"carved":
			_carved(st, gl, xf, d, n)
		"arch":
			_arch(st, gl, xf, d, n, lot)
		"fascia":
			_fascia(st, gl, xf, d, n, lot)
		"station":
			_station(st, gl, xf, d, n)


## Lettering on both faces of a panel whose middle is at `at` (thickness th): front +Z, back turned round.
static func _both(st: SurfaceTool, xf: Transform3D, at: Vector3, th: float, text: String, font: String, cap: float, col: Color, max_w: float, depth := 0.0) -> void:
	FrontGeo.text(st, xf, Transform3D(Basis.IDENTITY, at + Vector3(0, 0, th * 0.5 + 0.004)), text, font, cap, col, max_w, depth)
	FrontGeo.text(st, xf, Transform3D(Basis(Vector3.UP, PI), at - Vector3(0, 0, th * 0.5 + 0.004)), text, font, cap, col, max_w, depth)


static func _width(text: String, sub: String, font: String, cap: float, lo: float, hi: float) -> float:
	var tw := FrontGeo.text_width(text, font, cap)
	if sub != "":
		tw = maxf(tw, FrontGeo.text_width(sub, "body", cap * 0.42))
	return clampf(tw + cap * 1.6, lo, hi)


## Roadside pylon: poles, a cabinet lettered on both faces, a sub-line panel; neon = glowing letters, a tube
## border and chaser bulbs in the glow mesh.
static func _pylon(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int, neon: bool) -> void:
	var text := String(d.get("text", ""))
	var sub := String(d.get("sub", ""))
	var font := String(d.get("font", "bold"))
	var h := float(d.get("h", 6.0))
	var cap := clampf(h * 0.1, 0.38, 0.75)
	var w := _width(text, sub, font, cap, 2.4, 7.5)
	var ch := cap * 2.0
	var sh := cap * 0.95 if sub != "" else 0.0
	var board := _c(d.get("board"), Color("#1f2228"))
	var ink := _c(d.get("ink"), Color("#f3f1ea"))
	var trim := _c(d.get("trim"), Color("#f3ead6"))
	var pole := Color("#3b3f45")
	var pair: Array = d.get("neon", [])
	if neon and pair.size() == 2:
		ink = Color.html(String(pair[0]))
		trim = Color.html(String(pair[1]))
		board = Color("#1c1f26")
	var top := h
	var cy := top - ch * 0.5
	var sy := top - ch - 0.12 - sh * 0.5
	var pole_top := top - 0.2
	# footing and poles (two when wide)
	var px := [0.0] if w < 3.2 else [-w * 0.3, w * 0.3]
	for x: float in px:
		FrontGeo.box(st, xf, Vector3(0.62, 0.32, 0.62), Vector3(x, 0.12, 0), Color("#9a958a"))
		FrontGeo.box(st, xf, Vector3(0.22, pole_top, 0.22), Vector3(x, pole_top * 0.5, 0), pole)
	# cabinet
	FrontGeo.box(st, xf, Vector3(w, ch, 0.34), Vector3(0, cy, 0), board)
	for sy2: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(w + 0.12, 0.1, 0.4), Vector3(0, cy + sy2 * (ch * 0.5 + 0.03), 0), trim if not neon else Color("#2b2e35"))
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(0.1, ch + 0.16, 0.4), Vector3(sx * (w * 0.5 + 0.03), cy, 0), trim if not neon else Color("#2b2e35"))
	if bool(d.get("checker", false)):      # a chequered band along the top (racing)
		var cells := int(w / 0.3)
		for i in cells:
			var col := Color("#f3f1ea") if i % 2 == 0 else Color("#1f2228")
			FrontGeo.box(st, xf, Vector3(w / float(cells), 0.16, 0.42), Vector3(-w * 0.5 + w * (float(i) + 0.5) / float(cells), cy + ch * 0.5 + 0.14, 0), col)
	var letters := gl if neon else st
	_both(letters, xf, Vector3(0, cy, 0), 0.34, text, font, cap, ink, w - cap * 0.9, 0.02 if neon else 0.0)
	if neon:
		# tube border round the face, both sides
		for zs: float in [1.0, -1.0]:
			var z := zs * 0.185
			var m := 0.14
			var c := [Vector3(-w * 0.5 + m, cy - ch * 0.5 + m, z), Vector3(w * 0.5 - m, cy - ch * 0.5 + m, z), Vector3(w * 0.5 - m, cy + ch * 0.5 - m, z), Vector3(-w * 0.5 + m, cy + ch * 0.5 - m, z)]
			for i in 4:
				FrontGeo.beam(gl, xf, c[i], c[(i + 1) % 4], 0.04, trim)
		# chaser bulbs along the top edge
		var nb := int(w / 0.34)
		for i in nb:
			var bx := -w * 0.5 + w * (float(i) + 0.5) / float(nb)
			FrontGeo.box(gl, xf, Vector3(0.09, 0.09, 0.44), Vector3(bx, cy + ch * 0.5 + 0.13, 0), Color("#ffe9b0") if i % 2 == 0 else trim)
	if sub != "":
		var sw := clampf(FrontGeo.text_width(sub, "body", cap * 0.42) + cap, 1.4, w - 0.2)
		FrontGeo.box(st, xf, Vector3(sw, sh, 0.26), Vector3(0, sy, 0), Color("#f3f1ea") if not neon else Color("#1c1f26"))
		FrontGeo.box(st, xf, Vector3(sw + 0.08, 0.06, 0.3), Vector3(0, sy - sh * 0.5, 0), pole)
		_both(gl if neon else st, xf, Vector3(0, sy, 0), 0.26, sub, "body", cap * 0.42, trim if neon else board, sw - 0.2, 0.0)
	if not neon:                          # lit at night: two floodlights on arms over the cabinet, both faces
		for zs: float in [1.0, -1.0]:
			for sx: float in [-0.3, 0.3]:
				var a := Vector3(w * sx, cy + ch * 0.5 + 0.05, zs * 0.17)
				FrontGeo.beam(st, xf, a, a + Vector3(0, 0.22, zs * 0.45), 0.04, pole)
				FrontGeo.box(st, xf, Vector3(0.26, 0.1, 0.18), a + Vector3(0, 0.26, zs * 0.5), pole)
				FrontGeo.box(gl, xf, Vector3(0.22, 0.04, 0.14), a + Vector3(0, 0.2, zs * 0.5), Color("#fff2c8"))


## Low stone base with a painted panel and a cap stone; a lamp at each end (glow).
static func _monument(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int) -> void:
	var text := String(d.get("text", ""))
	var sub := String(d.get("sub", ""))
	var font := String(d.get("font", "body"))
	var cap := 0.36
	var w := _width(text, sub, font, cap, 2.6, 6.5)
	var board := _c(d.get("board"), Color("#24364f"))
	var ink := _c(d.get("ink"), Color("#f3e3b8"))
	var stone := Color("#a39d90").darkened(FrontGeo.rnd(n, 3) * 0.12)
	var base_h := 0.55
	var ph := cap * (2.4 if sub != "" else 1.8)
	FrontGeo.box(st, xf, Vector3(w + 0.7, base_h, 0.9), Vector3(0, base_h * 0.5 - 0.05, 0), stone)
	FrontGeo.box(st, xf, Vector3(w + 0.9, 0.08, 1.0), Vector3(0, base_h - 0.04, 0), stone.lightened(0.1))
	var py := base_h + ph * 0.5 + 0.06
	FrontGeo.box(st, xf, Vector3(w, ph, 0.28), Vector3(0, py, 0), board)
	FrontGeo.box(st, xf, Vector3(w + 0.3, 0.16, 0.42), Vector3(0, py + ph * 0.5 + 0.08, 0), stone.lightened(0.06))
	for sx: float in [-1.0, 1.0]:      # stone piers and lamps
		FrontGeo.box(st, xf, Vector3(0.42, ph + base_h + 0.25, 0.5), Vector3(sx * (w * 0.5 + 0.3), (ph + base_h + 0.25) * 0.5, 0), stone)
		FrontGeo.box(gl, xf, Vector3(0.22, 0.28, 0.22), Vector3(sx * (w * 0.5 + 0.3), ph + base_h + 0.42, 0), Color("#ffe2a8"))
		FrontGeo.box(st, xf, Vector3(0.3, 0.06, 0.3), Vector3(sx * (w * 0.5 + 0.3), ph + base_h + 0.59, 0), FrontGeo.IRON)
	var ty := py + (cap * 0.42 if sub != "" else 0.0)
	_both(st, xf, Vector3(0, ty, 0), 0.28, text, font, cap, ink, w - 0.4, 0.015)
	if sub != "":
		_both(st, xf, Vector3(0, py - ph * 0.28, 0), 0.28, sub, "body", cap * 0.42, ink.darkened(0.08), w - 0.4)


## Country board: two posts, planks with carved letters, a small shingle roof and two lanterns; antlers on top
## for the hunting ground; weathered for the ruins (tilted, faded, a plank missing).
static func _carved(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int) -> void:
	var big := bool(d.get("big", false))
	var cap := 0.7 if big else 0.34
	var opts := {"n": n, "font": String(d.get("font", "hand")), "sub": String(d.get("sub", "")), "h": cap,
		"w": 9.0 if big else 5.0, "post_h": 3.4 if big else 2.3, "arrow": int(d.get("arrow", 0))}
	if bool(d.get("weathered", false)):
		opts["board"] = FrontGeo.WOOD_PALE.darkened(0.35)
		opts["ink"] = Color("#3a3028")
	var size: Vector2 = Signs.add(st, xf, "board", String(d.get("text", "")), opts)
	var w := size.x
	var post_h := float(opts["post_h"])
	if bool(d.get("weathered", false)):
		FrontGeo.box(st, xf, Vector3(w * 0.5, 0.05, 0.04), Vector3(w * 0.15, post_h * 0.4, 0.12), Color("#7a2e2a"), Vector3(0, 0, 0.5))   # a red warning strip nailed across
		return
	if not bool(d.get("roofless", false)):
		# a little shingle roof over the board
		var rw := w + 0.5
		for sz: float in [-1.0, 1.0]:
			FrontGeo.box(st, xf, Vector3(rw, 0.05, 0.42), Vector3(0, post_h + 0.24, sz * 0.15), Color("#5a3d2a"), Vector3(sz * 0.5, 0, 0))
		FrontGeo.box(st, xf, Vector3(rw + 0.04, 0.06, 0.06), Vector3(0, post_h + 0.33, 0), Color("#3b2a20"))
		FrontGeo.box(st, xf, Vector3(rw - 0.1, 0.04, 0.5), Vector3(0, post_h + 0.31, 0), FrontGeo.SNOW)    # snow on the ridge
		# lanterns hanging under the eaves
		for sx: float in [-1.0, 1.0]:
			var lx := sx * (w * 0.5 + 0.05)
			FrontGeo.box(st, xf, Vector3(0.03, 0.18, 0.03), Vector3(lx, post_h + 0.1, 0.22), FrontGeo.IRON)
			FrontGeo.box(gl, xf, Vector3(0.14, 0.18, 0.14), Vector3(lx, post_h - 0.08, 0.22), Color("#ffd98a"))
			FrontGeo.box(st, xf, Vector3(0.18, 0.04, 0.18), Vector3(lx, post_h + 0.03, 0.22), FrontGeo.IRON)
	if bool(d.get("antlers", false)):
		for sx: float in [-1.0, 1.0]:
			var b := Vector3(sx * 0.12, post_h + (0.42 if not bool(d.get("roofless", false)) else 0.1), 0.0)
			FrontGeo.beam(st, xf, b, b + Vector3(sx * 0.35, 0.45, 0), 0.05, Color("#e8dcc4"))
			FrontGeo.beam(st, xf, b + Vector3(sx * 0.18, 0.22, 0), b + Vector3(sx * 0.05, 0.5, 0), 0.04, Color("#e8dcc4"))
			FrontGeo.beam(st, xf, b + Vector3(sx * 0.3, 0.38, 0), b + Vector3(sx * 0.55, 0.55, 0), 0.035, Color("#e8dcc4"))


## Arch over the way in: two posts, a lettered beam on both faces, string lights (bulbs) along it.
static func _arch(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int, lot: Dictionary) -> void:
	var text := String(d.get("text", ""))
	var sub := String(d.get("sub", ""))
	var font := String(d.get("font", "hand"))
	var cap := 0.5
	var span := clampf(FrontGeo.text_width(text, font, cap) + 2.0, 6.0, 12.0)
	var board := _c(d.get("board"), Color("#5f4027"))
	var ink := _c(d.get("ink"), Color("#f3e3b8"))
	var post := FrontGeo.WOOD_DARK
	var h := 4.6
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(0.36, h + 0.6, 0.36), Vector3(sx * span * 0.5, (h + 0.6) * 0.5, 0), post)
		FrontGeo.box(st, xf, Vector3(0.5, 0.12, 0.5), Vector3(sx * span * 0.5, h + 0.66, 0), FrontGeo.SNOW)
		FrontGeo.box(st, xf, Vector3(0.6, 0.4, 0.6), Vector3(sx * span * 0.5, 0.15, 0), Color("#9a958a"))
	var bh := cap * (2.2 if sub != "" else 1.7)
	var by := h - bh * 0.5 + 0.2
	FrontGeo.box(st, xf, Vector3(span + 0.5, 0.2, 0.3), Vector3(0, h + 0.3, 0), post.darkened(0.1))
	FrontGeo.box(st, xf, Vector3(span - 0.5, bh, 0.16), Vector3(0, by, 0), board)
	FrontGeo.box(st, xf, Vector3(span - 0.4, 0.07, 0.2), Vector3(0, by - bh * 0.5, 0), ink.darkened(0.2))
	FrontGeo.box(st, xf, Vector3(span - 0.4, 0.07, 0.2), Vector3(0, by + bh * 0.5, 0), ink.darkened(0.2))
	_both(st, xf, Vector3(0, by + (cap * 0.35 if sub != "" else 0.0), 0), 0.16, text, font, cap, ink, span - 1.2, 0.01)
	if sub != "":
		_both(st, xf, Vector3(0, by - bh * 0.28, 0), 0.16, sub, "body", cap * 0.4, ink, span - 1.2)
	# string lights in a gentle sag between the posts, both faces
	var nb := int(span / 0.45)
	var cols := [Color("#ffd98a"), Color("#ff6a5c"), Color("#7fe0ff"), Color("#9fe08a")] if bool(d.get("bulbs", false)) else [Color("#ffd98a")]
	for zs: float in [1.0, -1.0]:
		var prev := Vector3(-span * 0.5, by - bh * 0.5 - 0.2, zs * 0.14)
		for i in nb + 1:
			var t := float(i) / float(nb)
			var x := -span * 0.5 + span * t
			var y := by - bh * 0.5 - 0.25 - sin(t * PI) * 0.35
			var at := Vector3(x, y, zs * 0.14)
			FrontGeo.beam(st, xf, prev, at, 0.02, Color("#2b2b30"))     # the wire the bulbs hang on
			FrontGeo.box(gl, xf, Vector3(0.1, 0.12, 0.1), at - Vector3(0, 0.05, 0), cols[i % cols.size()])
			prev = at


## Old Town shop: painted fascia over the door on the building's front (lamps), a hanging blade sign at the corner.
static func _fascia(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int, lot: Dictionary, on_wall: bool = true, wall_w: float = -1.0, y: float = 3.35) -> void:
	var bw := wall_w if wall_w > 0.0 else float((lot.get("bld", {"w": 10.0}) as Dictionary).get("w", 10.0))
	var text := String(d.get("text", ""))
	var font := String(d.get("font", "bold"))
	Signs.add(st, xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), "fascia", text, {"n": n, "w": minf(bw - 1.2, 7.0), "font": font, "lamps": true, "h": 0.8})
	if on_wall:
		Signs.add(st, xf * Transform3D(Basis.IDENTITY, Vector3(minf(bw * 0.5 - 0.35, 4.2), y + 0.6, 0)), "hanging", text, {"n": n + 3, "font": font})


## Railway name board: long, dark blue with white letters on two posts.
static func _station(st: SurfaceTool, gl: SurfaceTool, xf: Transform3D, d: Dictionary, n: int) -> void:
	var text := String(d.get("text", ""))
	var cap := 0.42
	var w := clampf(FrontGeo.text_width(text, "body", cap) + 1.0, 4.0, 9.0)
	var board := _c(d.get("board"), Color("#24364f"))
	var ink := _c(d.get("ink"), Color("#f3f1ea"))
	var y := 2.4
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(st, xf, Vector3(0.14, y + 0.4, 0.14), Vector3(sx * (w * 0.5 - 0.4), (y + 0.4) * 0.5, 0), Color("#2c3338"))
	FrontGeo.box(st, xf, Vector3(w, cap * 2.0, 0.12), Vector3(0, y, 0), board)
	FrontGeo.box(st, xf, Vector3(w + 0.08, cap * 2.0 + 0.08, 0.08), Vector3(0, y, 0), ink)
	_both(st, xf, Vector3(0, y, 0), 0.12, text, "body", cap, ink, w - 0.6)
	for sx: float in [-1.0, 1.0]:
		FrontGeo.box(gl, xf, Vector3(0.18, 0.12, 0.18), Vector3(sx * (w * 0.5 - 0.4), y + 0.62, 0.0), Color("#ffe2a8"))
