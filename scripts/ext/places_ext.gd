class_name PlacesExt
extends RefCounted
## Feature seat "places": Hollowbrook, the ruined mill town, and Starfall House, the hidden mansion
## (docs/full/GAME_DESIGN.md 13.5, 14 chapters 5 to 8, 16), built at their pads on the new map.
## Files: scripts/ext/places/ - places_kit.gd (the building kit: merged meshes, walls with holes, colliders),
## places_hollow.gd (Hollowbrook), places_star.gd (Starfall House), places_shots.gd (picture tour, checks).
## The story is the story seat's: this seat only tells it what happened (StoryExt.note) with its step ids.
## Request names of this seat start with "places_"; picture tours with "ext_places".
## Today's map has no valley for these places: nothing is built there (the story's yard rows stand in).

## false = the game behaves exactly as if this feature did not exist.
const ON := true
const STATE_V := 1
const REACH := 4.5             ## metres from a thing to use it (the host adds LAG for a friend)
const LAG := 6.0
const REFILL_DAYS := 3         ## a searched spot fills again after this many game days
const BLOWS := 30              ## hammer blows to raise the Star
const SEARCH_SEC := 2.0
const STAR_KINDS := {"bell": "star_bell", "clockwork": "star_clockwork", "lens": "star_lens"}
const DELIVER_R := 16.0        ## a Star part this near the foot of the clock tower (or the square) is home

# ------------------------------------------------------------------ state (host decides, everyone has a copy)
static var gate_open := false
static var school_open := false
static var cupboard_open := false
static var chart_taken := false
static var parts := 0           ## bit per plane part found
static var loot: Dictionary = {} ## search spot index -> game day it was searched
static var cw := 0              ## clockwork: 0..3 bolts out, 4 = loose, 5 = lowered to the foot of the tower
static var home: Dictionary = {} ## "bell" / "clockwork" / "lens" -> true when it stands at the tower
static var blows := 0
static var star_raised := false
static var crate_given := false ## the Goldpine crate reached Mrs. Finch
static var crate_out := false   ## the Goldpine crate was unloaded at the hidden strip (an item now)
static var lens_out := false    ## the lens crate left the workshop (an item now)
static var pulls := 0           ## the bell in the ranch well: pulls on the rope so far
static var bell_up := false     ## the bell is out of the well (an item now)
const PULLS := 12

# ------------------------------------------------------------------ built on every PC
static var searches: Array = []  ## [world position, words]
static var _built := false
static var _poll: Timer = null
static var _searching := false
static var _glints: MultiMeshInstance3D = null   ## one draw: a small gold sparkle over every spot that has something
static var _glint_day := -1


static func built() -> bool:
	return _built


static func has_part(i: int) -> bool:
	return (parts & (1 << i)) != 0


static func part_count() -> int:
	var c := 0
	for i in 5:
		if has_part(i):
			c += 1
	return c


## The Star parts at the foot of the tower (any PC).
static func parts_home() -> Array:
	var out: Array = []
	for k: String in ["bell", "clockwork", "lens"]:
		if bool(home.get(k, false)):
			out.append(k)
	return out


## Does the story wait for this right now? (the story seat's state, read by path: no hard link; true while
## the story seat is not in the build, so every place can still be used)
static func story_wants(kind: String, tag: String) -> bool:
	const SS := "res://scripts/ext/story/story_state.gd"
	if not ResourceLoader.exists(SS):
		return true
	var s := load(SS) as GDScript
	return s != null and bool(s.call("waiting_for", kind, tag))


static func add_search(pos: Vector3, words: String) -> void:
	var i := searches.size()
	searches.append([pos, words])
	Interactable.make(PlacesHollow.root, pos, 1.9, _search_prompt.bind(i), _search_use.bind(i), "Search%d" % i)


static func _search_prompt(_p: Node, i: int) -> String:
	if _searching:
		return "Searching..."
	if loot.has(i) and Game.day - int(loot[i]) < REFILL_DAYS:
		return "Searched already. Come back in a few days."
	return "E: Search %s" % String(searches[i][1])


static func _search_use(p: Node, i: int) -> void:
	if _searching or (loot.has(i) and Game.day - int(loot[i]) < REFILL_DAYS):
		return
	_searching = true
	_sfx("trunk", searches[i][0], 0.9)
	Events.toast.emit("You rummage through %s..." % String(searches[i][1]))
	var t: SceneTree = (p as Node).get_tree() if p is Node else null
	if t:
		await t.create_timer(SEARCH_SEC).timeout
	_searching = false
	if p is Node3D and is_instance_valid(p) and (p as Node3D).global_position.distance_to(searches[i][0]) < REACH + 1.0:
		Game.request("places_search", [i])


## A model of the art seat at a place's local transform.
static func model_at(parent: Node3D, path: String, xf: Transform3D, snow: float = 0.0, still: bool = true) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n := Props.load_static(path, 1.0, snow) if still else Props.load_model(path, 1.0, snow)
	if n == null:
		return null
	parent.add_child(n)
	n.transform = xf
	return n


## Many copies of one still model as ONE draw (MultiMesh).
static func multi(parent: Node3D, path: String, xfs: Array, snow: float = 0.0) -> MultiMeshInstance3D:
	if not ResourceLoader.exists(path) or xfs.is_empty():
		return null
	var src := Props.load_static(path, 1.0, snow)
	if src == null or not src.has_node("Model"):
		return null
	var mesh: Mesh = (src.get_node("Model") as MeshInstance3D).mesh
	src.free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.name = path.get_file().get_basename() + "_x%d" % xfs.size()
	parent.add_child(mi)
	return mi


## Show a story note card (any PC), through the story seat's journal when it is in the build.
static func read_note(id: String) -> void:
	var t := Engine.get_main_loop() as SceneTree
	var ui := t.get_first_node_in_group("game_ui") if t else null
	const SJ := "res://scripts/ext/story/story_journal.gd"
	if ui and ResourceLoader.exists(SJ):
		var sjs := load(SJ) as GDScript
		if sjs:
			sjs.call("note_card", ui, "story_note", id, "Keep it in the journal   (E)")
			return
	Events.toast.emit("It is in your journal.")


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)

static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


## Map labels: [name, Vector2 (x, z), kind]: the town, and the mansion once the story has found it.
static func places() -> Array:
	if not PlacesHollow.on_map():
		return []
	var t := MapPlan.anchor("hb_tower").origin
	var sq := MapPlan.anchor("hb_school").origin
	var out: Array = [["Hollowbrook", Vector2((sq.x + t.x) * 0.5, (sq.z + t.z) * 0.5), "ruin"]]
	if StoryExt.open("starfall"):
		var m := MapPlan.anchor("mansion").origin
		out.append(["Starfall House", Vector2(m.x, m.z), "fun"])
	return out


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	searches.clear()
	_built = false
	_register_kinds()
	_well_bell(root)
	if not Game.ext_changed.is_connected(_on_ext):
		Game.ext_changed.connect(_on_ext)
	if Settings.cl_yard or not PlacesHollow.on_map():
		return   # today's map and the test world have no valley: the story's yard rows stand in
	PlacesHollow.build(root)
	PlacesStar.build(root)
	_built = true
	_show(false)
	_poll = Timer.new()
	_poll.name = "PlacesPoll"
	_poll.wait_time = 3.0
	_poll.autostart = true
	_poll.timeout.connect(_tick)
	root.add_child(_poll)
	_make_glints()
	if not Events.clock_changed.is_connected(_on_clock):
		Events.clock_changed.connect(_on_clock)
	print("[places] built Hollowbrook and Starfall House: %d search spots, 5 plane parts" % searches.size())


## The Star's bell lies at the bottom of the ranch's own well (the boys sank it): once the winch is mended,
## pulls on the rope bring it up (any player, any number of them), then it is a heavy thing to take to Hollowbrook.
static func _well_bell(root: Node3D) -> void:
	if not Spots.has("well"):
		return
	var w := Spots.at("well")
	Interactable.make(root, w + Vector3(0, 1.0, 1.3), 2.4, _bell_prompt, _bell_use, "WellBell")


static func _bell_prompt(_p: Node) -> String:
	if bell_up or not story_wants("delivered", "bell"):
		return ""
	return "E: Haul on the rope - something heavy is down there (%d/%d)" % [pulls, PULLS]


static func _bell_use(_p: Node) -> void:
	if not bell_up:
		Game.request("places_haul", [])


static func _on_ext(seat: String) -> void:
	if seat == "story" and _built:
		_show(false)


static func _register_kinds() -> void:
	if not ItemsExt.ON:
		return
	var A := "res://assets/models/full/art/"
	ItemsExt.register_kind("star_bell", {"name": "The Star's bell", "plural": "bells", "size": "heavy", "model": A + "story_bell.glb", "unit": Vector3(1.12, 0.96, 0.78)})
	ItemsExt.register_kind("star_clockwork", {"name": "The Star's clockwork", "plural": "clockworks", "size": "heavy", "model": A + "story_clockwork.glb", "unit": Vector3(1.0, 0.9, 0.64)})
	ItemsExt.register_kind("star_lens", {"name": "The Star's lens (padded crate)", "plural": "lens crates", "size": "heavy", "model": A + "story_lens_crate.glb", "unit": Vector3(1.1, 1.01, 0.52)})
	ItemsExt.register_kind("goldpine_crate", {"name": "Goldpine crate (a winter table)", "plural": "Goldpine crates", "size": "heavy", "model": "heavy_crate", "unit": Vector3(1.12, 0.72, 0.82)})


## Host, every 3 s while the world stands: Star parts carried home to the tower, the Goldpine crate at the
## kitchen door, the lens crate waiting in the workshop, a plane come to rest on the hidden strip.
static func _tick() -> void:
	if not _built or not multiplayer_host():
		return
	var changed := false
	var foot := PlacesHollow.tower_foot()
	for k: String in STAR_KINDS:
		if bool(home.get(k, false)) or not ItemsExt.ON:
			continue
		var kind := String(STAR_KINDS[k])
		for at: Vector3 in [foot, PlacesHollow.square_mid]:
			if ItemsExt.count_near(at, kind, DELIVER_R) > 0 and ItemsExt.consume_near(at, kind, 1, DELIVER_R) > 0:
				home[k] = true
				changed = true
				StoryExt.note("delivered", k)
				Game._announce("The Star's %s is home at the clock tower." % k)
				break
	changed = PlacesStar.tick() or changed
	if changed:
		Game.ext_sync("places")
		_show(true)


static func multiplayer_host() -> bool:
	var t := Engine.get_main_loop() as SceneTree
	return t != null and t.root.multiplayer.is_server()


# ------------------------------------------------------------------ requests (host)
static func _near(peer: int, at: Vector3, r: float) -> bool:
	var node := Game._player_node(peer)
	if node == null:
		return false
	var lag := LAG if peer != Net.my_id() else 0.5
	return node.global_position.distance_to(at) <= r + lag


## Host only. Request names start with "places_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	if not _built and action != "places_haul":
		return true
	match action:
		"places_gate":
			if gate_open or not StoryExt.open("hb_gate") or not _near(peer, PlacesHollow.gate_pos, 9.0):
				return true
			gate_open = true
			StoryExt.note("opened", "hb_gate", 1, peer)
			Game._announce("%s unlocked the chain on the Hollowbrook gate." % Net.player_name(peer))
		"places_school":
			if school_open or not _near(peer, PlacesHollow.school_xf * Vector3(0, 1, 6.0), 6.0):
				return true
			school_open = true
			StoryExt.note("opened", "hb_school", 1, peer)
			Game._toast_to(peer, "The brass key turns. \"H.S.\": Hollowbrook School.")
		"places_cupboard":
			if cupboard_open or not school_open or not _near(peer, PlacesHollow.school_xf * Vector3(3.2, 1, -4.4), 5.0):
				return true
			cupboard_open = true
			StoryExt.note("found", "star_plan", 1, peer)
			if Net.players.size() > 1:
				Game._announce("%s found the Winter Star Club's drawing in the schoolhouse." % Net.player_name(peer))
		"places_chart":
			if chart_taken or not _near(peer, PlacesHollow.shop_xf * Vector3(5.5, 1, 3.6), 5.0):
				return true
			chart_taken = true
			StoryExt.note("found", "flight_chart", 1, peer)
			if Net.players.size() > 1:
				Game._announce("%s found Grandpa's flight chart in the Thistle workshop." % Net.player_name(peer))
		"places_part":
			var i := Game._int_arg(args, 0, 0, 4)
			if i < 0 or has_part(i) or i >= PlacesHollow.part_nodes.size():
				return true
			if not _near(peer, (PlacesHollow.part_nodes[i] as Node3D).global_position, REACH):
				return true
			parts |= 1 << i
			Game.inventory["plane_part"] = int(Game.inventory.get("plane_part", 0)) + 1
			Game._mark("econ")
			StoryExt.note("found", "plane_part", 1, peer)
			Game._announce("%s found a plane part (%d of 5). It is in the ranch storage." % [Net.player_name(peer), part_count()])
		"places_search":
			var i := Game._int_arg(args, 0, 0, 999)
			if i < 0 or i >= searches.size():
				return true
			if loot.has(i) and Game.day - int(loot[i]) < REFILL_DAYS:
				return true
			if not _near(peer, searches[i][0], REACH):
				return true
			loot[i] = Game.day
			_give_loot(peer, i)
		"places_clockwork":
			if cw >= 5 or not StoryExt.open("hide_road_gate"):
				return true
			if not _near(peer, PlacesHollow.tower_xf * Vector3(0.6, PlacesHollow.T_BELL + 1.0, 2.0 + PlacesHollow.TW - 0.4 + 1.0), 4.0):
				return true
			cw += 1
			if cw == 4:
				Game._toast_to(peer, "The last bolt is out. The hand crane can lower it now.")
			if cw == 5:
				home["clockwork"] = true
				StoryExt.note("delivered", "clockwork", 1, peer)
				Game._announce("%s lowered the Star's clockwork to the foot of the tower." % Net.player_name(peer))
		"places_raise":
			if star_raised or parts_home().size() < 3 or not _near(peer, PlacesHollow.tower_foot(), 5.0):
				return true
			blows += 1
			if blows >= BLOWS:
				star_raised = true
				StoryExt.note("star_raised", "", 1, peer)
				Game._announce("The Winter Star stands on the clock tower again. At eight o'clock it will be lit.")
		"places_haul":
			if bell_up or not story_wants("delivered", "bell") or not Spots.has("well"):
				return true
			var w := Spots.at("well")
			if not _near(peer, w, 4.0):
				return true
			pulls += 1
			if pulls >= PULLS:
				bell_up = true
				if ItemsExt.ON and ItemsDefs.known("star_bell"):
					ItemsExt.spawn("star_bell", 1, w + Vector3(2.2, 0.0, 1.0))
				Game._announce("%s hauled the old bell out of the well! It goes to the clock tower in Hollowbrook." % Net.player_name(peer))
		"places_lens":
			return PlacesStar.handle_lens(peer)
		"places_finch":
			return PlacesStar.handle_finch(peer)
		_:
			return false
	Game.ext_sync("places")
	_show(true)
	return true


## One roll of the loot table (design 13.5): scrap 60, metal 10, an old coin 10, an antique 15, a Hollowbrook
## furniture piece 5 (an antique while the furniture kinds are not in the game).
static func _give_loot(peer: int, i: int) -> void:
	var r := randf() * 100.0
	var kind := "scrap"
	var words := "some scrap"
	if r >= 60.0 and r < 70.0:
		kind = "metal"
		words = "a good metal sheet"
	elif r >= 70.0 and r < 80.0:
		kind = "old_coin"
		words = "an old coin"
	elif r >= 80.0 and r < 95.0:
		kind = "antique"
		words = "an antique"
	elif r >= 95.0:
		var pieces := ["f_grandfather_clock", "f_gramophone", "f_rocking_horse", "f_brass_lantern", "f_old_shop_sign", "f_school_desk"]
		var pk := String(pieces[randi() % pieces.size()])
		if ItemsExt.ON and ItemsDefs.known(pk):
			ItemsExt.spawn(pk, 1, searches[i][0] - Vector3(0, 0.8, 0))
			Game._toast_to(peer, "You found an old %s! It stands where you found it." % ItemsDefs.row(pk).get("name", "piece of furniture"))
			return
		kind = "antique"
		words = "a fine antique"
	var given := ItemsExt.ON and ItemsDefs.known(kind) and ItemsExt.give(peer, kind, 1)
	if not given:
		if ItemsExt.ON and ItemsDefs.known(kind) and ItemsExt.spawn(kind, 1, searches[i][0] - Vector3(0, 0.6, 0)) > 0:
			Game._toast_to(peer, "You found %s. Your hands are full: it is on the floor." % words)
			return
		Game.inventory[kind] = int(Game.inventory.get(kind, 0)) + 1
		Game._mark("econ")
	Game._toast_to(peer, "You found %s." % words)


# ------------------------------------------------------------------ state
static func state() -> Dictionary:
	var lt := {}
	for k: Variant in loot:
		lt[str(k)] = int(loot[k])
	return {"v": STATE_V, "g": gate_open, "s": school_open, "c": cupboard_open, "ch": chart_taken, "p": parts,
		"l": lt, "cw": cw, "h": home.duplicate(), "b": blows, "r": star_raised, "f": crate_given, "lo": lens_out, "bp": pulls, "bu": bell_up, "co": crate_out}


static func apply_state(d: Dictionary) -> void:
	gate_open = bool(d.get("g", false))
	school_open = bool(d.get("s", false))
	cupboard_open = bool(d.get("c", false))
	chart_taken = bool(d.get("ch", false))
	parts = clampi(int(d.get("p", 0)), 0, 31)
	loot.clear()
	var lt: Variant = d.get("l", {})
	if lt is Dictionary:
		for k: Variant in lt:
			if str(k).is_valid_int():
				loot[int(str(k))] = int(lt[k])
	cw = clampi(int(d.get("cw", 0)), 0, 5)
	home.clear()
	var hm: Variant = d.get("h", {})
	if hm is Dictionary:
		for k: String in ["bell", "clockwork", "lens"]:
			if bool((hm as Dictionary).get(k, false)):
				home[k] = true
	blows = clampi(int(d.get("b", 0)), 0, BLOWS)
	star_raised = bool(d.get("r", false))
	crate_given = bool(d.get("f", false))
	lens_out = bool(d.get("lo", false))
	pulls = clampi(int(d.get("bp", 0)), 0, PULLS)
	bell_up = bool(d.get("bu", false))
	crate_out = bool(d.get("co", false))
	if _built:
		_show(true)


## Every PC: make the world look like the state.
## A gold sparkle over each search spot that has something in it, readable from about 5 m (and gone from about
## 30 m): all of them one MultiMesh, an instance shrunk to nothing while its spot is empty.
static func _make_glints() -> void:
	if searches.is_empty() or PlacesHollow.root == null:
		return
	var st := Props.vc_begin()
	var gold := Color("#ffd86a")
	for r in 4:
		Props.vc_box(st, Vector3(0.42 if r % 2 == 0 else 0.26, 0.045, 0.045), Transform3D(Basis(Vector3(0, 0, 1), float(r) * PI / 4.0), Vector3.ZERO), gold)
		Props.vc_box(st, Vector3(0.045, 0.045, 0.42 if r % 2 == 0 else 0.26), Transform3D(Basis(Vector3.UP, float(r) * PI / 4.0), Vector3.ZERO), gold)
	Props.vc_box(st, Vector3(0.1, 0.1, 0.1), Transform3D(Basis(Vector3(1, 1, 0).normalized(), 0.6), Vector3.ZERO), Color("#fff4cc"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = searches.size()
	_glints = MultiMeshInstance3D.new()
	_glints.name = "SearchGlints"
	_glints.add_to_group("fx_float")   # light hanging in the air on purpose: the new-map audit leaves it out
	_glints.multimesh = mm
	_glints.material_override = PlacesKit.glow_mat()
	_glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PlacesHollow.root.add_child(_glints)
	_glint_day = -1
	_update_glints()


static func _update_glints() -> void:
	if _glints == null or not is_instance_valid(_glints):
		return
	_glint_day = Game.day
	var mm := _glints.multimesh
	for i in searches.size():
		var empty := loot.has(i) and Game.day - int(loot[i]) < REFILL_DAYS
		var p: Vector3 = searches[i][0]
		var sc := 0.0 if empty else 1.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 0.7).scaled(Vector3.ONE * maxf(sc, 0.0001)), p + Vector3(0, 0.3, 0)))


static func _on_clock(day: int, _minutes: float) -> void:
	if _built and day != _glint_day:
		_update_glints()


## Every PC (the host too, after each request it handled): make the world look like the state. With animate,
## what changed since the last look moves (gate leaves, doors, the clockwork) and makes its sound.
static var _seen: Dictionary = {}
static func _show(animate: bool) -> void:
	_update_glints()
	var lit := star_raised and StoryExt.open("star_lit")
	var now := {"g": gate_open, "s": school_open, "c": cupboard_open, "p": parts, "cw": cw, "r": star_raised, "lit": lit}
	var was := _seen if animate and not _seen.is_empty() else now
	_seen = now
	PlacesHollow.show_gate(gate_open, animate and was.g != gate_open)
	PlacesHollow.show_school(school_open, cupboard_open, animate and (was.s != school_open or was.c != cupboard_open))
	PlacesHollow.show_parts(parts)
	PlacesHollow.show_tower(cw, star_raised, lit, animate and was.cw != cw)
	PlacesHollow.show_awake(lit)
	PlacesStar.show(animate)
	if not animate or not _built:
		return
	var tz := 2.0 + PlacesHollow.TW - 0.4
	if was.g != gate_open and gate_open:
		_sfx("door_open", PlacesHollow.gate_pos + Vector3(0, 1.5, 0), 0.55)
		_sfx("thud", PlacesHollow.gate_pos + Vector3(0, 1.0, 0), 0.7)
	if was.s != school_open and school_open:
		_sfx("door_open", PlacesHollow.school_xf * Vector3(0, 1.2, 4.6), 0.7)
	if was.c != cupboard_open and cupboard_open:
		_sfx("door_open", PlacesHollow.school_xf * Vector3(3.2, 1.2, -4.6), 1.4)
	if int(was.p) != parts:
		for i in PlacesHollow.part_nodes.size():
			if (parts & (1 << i)) != 0 and (int(was.p) & (1 << i)) == 0:
				_sfx("pickup", (PlacesHollow.part_nodes[i] as Node3D).global_position, 0.9)
	if int(was.cw) != cw:
		if cw <= 4:
			_sfx("chop", PlacesHollow.tower_xf * Vector3(0.6, PlacesHollow.T_BELL + 1.0, tz + 0.6), 1.2)
		else:
			_sfx("cargo", PlacesHollow.tower_foot(), 0.8)
	if was.r != star_raised and star_raised:
		_sfx("festival", PlacesHollow.tower_foot(), 1.0)
	if was.lit != lit and lit:
		_sfx("church_bell", PlacesHollow.tower_xf * Vector3(0, PlacesHollow.T_TOP, tz), 1.0)


static func _sfx(id: String, pos: Vector3, pitch: float = 1.0) -> void:
	SoundDirector.at(id, pos, 0.0, pitch)


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var bad: Array = []
	var keep := state()
	gate_open = true
	parts = 0b10101
	loot = {3: 7, 12: 9}
	cw = 4
	home = {"lens": true}
	var s := state()
	apply_state({})
	if gate_open or parts != 0 or not loot.is_empty() or cw != 0:
		bad.append("places: an empty state must reset everything")
	apply_state(s)
	if not gate_open or parts != 0b10101 or int(loot.get(12, 0)) != 9 or cw != 4 or not bool(home.get("lens", false)):
		bad.append("places: state must survive a save and a send")
	if part_count() != 3:
		bad.append("places: three parts found must count 3")
	apply_state({"p": 999, "cw": -4, "b": 9999, "l": {"x": 1, "2": 5}})
	if parts > 31 or cw != 0 or blows != BLOWS or loot.size() != 1:
		bad.append("places: a bad state from the network must be clamped")
	apply_state(keep)
	if var_to_bytes(state()).size() > 2000:
		bad.append("places: the state must stay small")
	return bad


## `--shot ext_places...`: the picture tour (scripts/ext/places/places_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await (load("res://scripts/ext/places/places_shots.gd") as GDScript).call("run", mode, main, player)
