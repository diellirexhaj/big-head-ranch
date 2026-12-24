class_name StoryPeople
extends RefCounted
## The valley's people (docs/full/GAME_DESIGN.md 14.1): who they are, where they stand, what they say now.
## Four of them are already in the game (the mayor, the postmaster, the chef, the coach): those keep their
## bodies and the story adds its talk card. The others get a stand-in body at their spot as soon as that
## spot exists on the map; the art package gives them their own clothes later (the "look" rows below).

## id -> {name, role, spot, npc (node of a person who is already in the world), old (its old talk point),
##        look (clothes of the stand-in), off (metres from the spot, so nobody stands in a doorway)}
const PEOPLE := {
	"juniper": {"name": "Chef Juniper", "role": "Jingle Diner", "spot": "diner_door", "npc": "NPC_Chef_Juniper", "old": "Talk_Chef"},
	"pip": {"name": "Postmaster Pip", "role": "Old Town post office", "spot": "post_board", "npc": "NPC_Postmaster_Pip", "old": "Talk_Post"},
	"mabel": {"name": "Mayor Mabel", "role": "Town square", "spot": "", "npc": "NPC_Mayor_Mabel", "old": "Talk_Mayor"},
	"comet": {"name": "Coach Comet", "role": "Snowglove Gym", "spot": "gym_ring", "npc": "NPC_Coach_Comet", "old": "Talk_Coach"},
	"gus": {"name": "Gus Bramble", "role": "Bramble Livestock Market", "spot": "market_ramp", "off": Vector3(4.5, 0.0, 2.0),
		"look": {"body": 1, "skin": "#e3a979", "hair": "short", "hair_color": "#9b9b9b", "shirt": "#6d4c41", "pants": "#34495e", "shoes": "#2d3436", "hat": "cowboy", "hat_color": "#6d4c41", "facial": "mustache_classic", "top": "tee_overalls"}},
	"hattie": {"name": "Hattie Bramble", "role": "Bonk & Bramble Outfitters", "spot": "outfitters", "off": Vector3(2.5, 0.0, 1.5),
		"look": {"body": 0, "frame": "f", "skin": "#f6c9a2", "hair": "ponytail", "hair_color": "#a0632f", "shirt": "#2e8b57", "pants": "#6d4c41", "shoes": "#2d3436", "hat": "beanie", "hat_color": "#c0392b", "scarf": true, "top": "sweater"}},
	"roz": {"name": "Roz", "role": "The Honest Cut", "spot": "butcher_door", "off": Vector3(2.5, 0.0, 1.5),
		"look": {"body": 1, "frame": "f", "skin": "#c68456", "hair": "bun", "hair_color": "#2b2016", "shirt": "#ecf0f1", "pants": "#34495e", "shoes": "#2d3436", "hat": "none", "top": "tee_overalls"}},
	"olaf": {"name": "Big Olaf", "role": "Timberline Lumber Mill", "spot": "mill_door", "off": Vector3(2.5, 0.0, 1.5),
		"look": {"body": 3, "skin": "#ffe0c4", "hair": "short", "hair_color": "#d9a54a", "shirt": "#c0392b", "pants": "#3d6fb6", "shoes": "#6d4c41", "hat": "beanie", "hat_color": "#34495e", "facial": "beard_full", "top": "sweater"}},
	"penniford": {"name": "Mr. Penniford", "role": "Old Town Savings", "spot": "bank_door", "off": Vector3(2.5, 0.0, 1.5),
		"look": {"body": 0, "skin": "#f6c9a2", "hair": "short", "hair_color": "#9b9b9b", "shirt": "#34495e", "pants": "#2d3436", "shoes": "#2d3436", "hat": "none", "glasses": true, "top": "sweater"}},
	"juno": {"name": "Juno Tailwind", "role": "Northwind Airfield", "spot": "air_office", "off": Vector3(2.5, 0.0, 1.5),
		"look": {"body": 0, "frame": "f", "skin": "#9a6239", "hair": "short", "hair_color": "#2b2016", "shirt": "#e67e22", "pants": "#34495e", "shoes": "#2d3436", "hat": "cap", "hat_color": "#34495e", "top": "tee_overalls"}},
	"finch": {"name": "Mrs. Finch", "role": "Starfall House", "spot": "sf_kitchen", "off": Vector3(1.5, 0.0, 1.0),
		"look": {"body": 0, "frame": "f", "skin": "#ffe0c4", "hair": "bun", "hair_color": "#f4f4f4", "shirt": "#34495e", "pants": "#2d3436", "shoes": "#2d3436", "hat": "none", "glasses": true, "top": "sweater"}},
	"wendell": {"name": "Wendell Goldpine", "role": "Starfall House", "spot": "sf_hall", "off": Vector3(2.0, 0.0, 0.0),
		"look": {"body": 0, "skin": "#f6c9a2", "hair": "short", "hair_color": "#f4f4f4", "shirt": "#8e44ad", "pants": "#2d3436", "shoes": "#2d3436", "hat": "none", "facial": "mustache_handlebar", "scarf": true, "top": "sweater"}},
	"grandpa": {"name": "Grandpa Barnaby", "role": "Big Head Ranch", "spot": "sf_workshop", "off": Vector3(1.5, 0.0, 0.0),
		"look": {"body": 1, "skin": "#f6c9a2", "hair": "short", "hair_color": "#f4f4f4", "shirt": "#c0392b", "pants": "#6d4c41", "shoes": "#6d4c41", "hat": "cowboy", "hat_color": "#6d4c41", "facial": "beard_full", "top": "tee_overalls"}},
}

## --yard only: the clothes of a stand-in for a town person (the test world has no town folk).
const YARD_LOOK := {"body": 0, "skin": "#f1c27d", "hair": "short", "hair_color": "#5d4037", "shirt": "#7f8c8d", "pants": "#2d3436", "shoes": "#2d3436", "hat": "none", "top": "sweater"}

const REACH := 2.6          ## how close you stand to talk
const HOST_REACH := 14.0    ## what the host accepts (a friend's position arrives a moment late)

## Bodies and talk points this PC has made: person id -> Node3D (the body) and -> Interactable.
static var _body: Dictionary = {}
static var _point: Dictionary = {}


static func name_of(id: String) -> String:
	return String(PEOPLE.get(id, {}).get("name", id.capitalize()))


## Where a person stands (x, y, z); Vector3.INF when they are not on the map yet.
static func pos(id: String) -> Vector3:
	var b: Variant = _body.get(id)
	if b is Node3D and is_instance_valid(b):
		return (b as Node3D).global_position
	var row: Dictionary = PEOPLE.get(id, {})
	var at := StoryDefs.spot(home(id))
	if at == Vector2.INF:
		return Vector3.INF
	var off: Vector3 = row.get("off", Vector3.ZERO)
	return Vector3(at.x + off.x, MapBuilder.height(at.x + off.x, at.y + off.z), at.y + off.z)


## The spot a person stands at: Grandpa is back on his porch once the Star is lit.
static func home(id: String) -> String:
	if id == "grandpa" and StoryState.finished():
		return "porch_chair"
	return String(PEOPLE.get(id, {}).get("spot", ""))


## Grandpa walks home after the ending (and back, if the owner jumps to an earlier chapter): his old body
## and talk point go, place_all() builds him at his new spot.
static func move_if_needed(world: Node) -> void:
	var b: Variant = _body.get("grandpa")
	if world == null or not is_instance_valid(world) or not (b is Node3D and is_instance_valid(b)):
		return
	var want := StoryDefs.spot(home("grandpa"))
	var have := (b as Node3D).global_position
	if want == Vector2.INF or Vector2(have.x, have.z).distance_to(want) < 6.0:
		return
	(b as Node3D).queue_free()
	var pt: Variant = _point.get("grandpa")
	if pt is Node and is_instance_valid(pt):
		(pt as Node).queue_free()
	_body.erase("grandpa")
	_point.erase("grandpa")
	place_all(world)


## Put the people on the map. Called once the whole world is built (every place has named its spots by
## then) and again whenever it may have changed; a person who already stands is left alone.
static func place_all(world: Node) -> void:
	if world == null or not is_instance_valid(world):
		return
	for id: String in PEOPLE:
		var have: Variant = _body.get(id)
		if have is Node3D and is_instance_valid(have):
			continue
		var row: Dictionary = PEOPLE[id]
		var body: Node3D = null
		if row.has("npc"):
			body = world.get_node_or_null(String(row.npc)) as Node3D
			if body != null and MapPlan.on():   # --- new map --- today's NPC far from the person's new place: a stand-in there
				var want := StoryDefs.spot(String(row.get("spot", "")))
				if want != Vector2.INF and Vector2(body.global_position.x, body.global_position.z).distance_to(want) > 40.0:
					body = null
		# --- yard / new map --- a town person whose own body is not built (no town in the yard, a place not yet
		# re-housed on the new map): a plain stand-in at the person's spot
		var look: Dictionary = row.get("look", YARD_LOOK if Settings.cl_yard or MapPlan.on() else {})
		if body == null and not look.is_empty() and world.has_method("_make_npc"):
			var at := pos(id)
			if at != Vector3.INF:
				body = world._make_npc(String(row.name), look.duplicate(), at, 0.0)
				var mark := body.get_node_or_null("Mark") as Node3D
				if mark:
					mark.visible = false
		if body == null:
			continue
		_body[id] = body
		var who := id
		_point[id] = Interactable.make(world, body.global_position + Vector3(0, 0.8, 0), REACH,
			func(_p: Node) -> String:
				return StoryPeople.prompt(who),
			func(_p: Node) -> void: StoryExt.talk(who), "StoryTalk_" + id)
	refresh_marks(world)


## The gold "!" over a person the story wants you to see, and which talk point answers the E key: the
## story's own while it has something to say, the person's old one otherwise.
static func refresh_marks(world: Node) -> void:
	if world == null or not is_instance_valid(world):
		return
	for id: String in _body:
		var body: Variant = _body[id]
		if not (body is Node3D and is_instance_valid(body)):
			continue
		var row: Dictionary = PEOPLE[id]
		var want := wanted(id)
		if row.has("old"):
			var old := world.get_node_or_null(String(row.old)) as Node3D
			if old:
				old.visible = not want
		else:
			var mark := (body as Node3D).get_node_or_null("Mark") as Node3D
			if mark:
				mark.visible = want


## True while the open step sends the players to this person.
static func wanted(id: String) -> bool:
	for row: Dictionary in StoryState.open_links():
		if String((row.link as Dictionary).get("talk", "")) == id:
			return true
	return false


static func prompt(id: String) -> String:
	var hud: Variant = StoryExt.hud_node
	if hud != null and is_instance_valid(hud) and hud.talk != null and hud.talk.is_open():
		return ""              # the talk card already says "E  go on"
	var row: Dictionary = PEOPLE.get(id, {})
	if row.has("old") and not wanted(id):
		return ""            # the person's old talk point answers
	return "E: Talk to %s" % name_of(id)


## What this person says right now: {key, lines, counts}. counts = this talk moves the story on.
static func card(id: String) -> Dictionary:
	for row: Dictionary in StoryState.open_links():
		var link: Dictionary = row.link
		if String(link.get("talk", "")) != id:
			continue
		var key := String(link.get("say", ""))
		if key == "":
			key = "%s_%s" % [id, String(StoryDefs.chapter(StoryState.ch).id)]
		var counts := false
		for need: Dictionary in link.needs:
			if String(need.k) in ["talked", "gave"]:
				counts = true
		if StoryTexts.TALKS.has(key):
			return {"key": key, "lines": StoryTexts.TALKS[key], "counts": counts}
		if counts:
			return {"key": key, "lines": idle_lines(id), "counts": true}
	return {"key": "", "lines": idle_lines(id), "counts": false}


static func idle_lines(id: String) -> Array:
	var cards: Array = StoryTexts.IDLE.get(id, [])
	if cards.is_empty():
		return ["..."]
	return cards[(Game.day + StoryState.ch) % cards.size()]


static func forget() -> void:
	_body.clear()
	_point.clear()
