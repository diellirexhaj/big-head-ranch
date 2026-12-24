class_name StoryDefs
extends RefCounted
## The story as data: nine chapters, their steps, and what completes each one (docs/full/GAME_DESIGN.md 14.4).
## Nothing here is a number on the map: every place is a spot id that Spots.at() answers.
##
## Shape:  chapter = {id, title, hand, recap, opens, howto, reward, steps}
##         step    = a list of parts; all parts that are not "opt" must be done; friends take one each
##         part    = {id, short, did, chain, opt, beside}; a chain is one or more links done one after another
##         link    = {text, why, at, needs, from [item, spot, name: fetch this first], near (group: nearest
##                    node of it), car (the goal is the nearest car), drive (far away: hop in first), r (reach),
##                    talk (person), say (talk key), clue (note added when done), then (what follows)}
##         need    = {k: kind, t: tag ("" = any, "a|b" = either), n: how many, at: its own spot, meter: only a counter}
## Text rules (checked by selftest): the line starts with a verb, has at most 60 letters with its counts filled
## in, the why has at most 60 letters. "{0}" in a text is where the count of need 0 goes: "(2/6)".

## What happens once and stays true counts from the first minute of the ranch, even if the story was not yet
## asking for it (a mailbox mended early stays mended). Everything else only counts while its step is open.
const FROM_START: Array[String] = [
	"took", "repair", "brought", "built", "opened", "found", "bought", "caught", "felled", "sawn", "housed", "home",
	"plane_fixed", "lesson_done", "delivered", "star_raised", "stove_lit", "fuel_added", "hunted", "skinned",
	"quartered", "cut", "range_hits", "hitched", "trailer_loaded", "order_done", "packed", "gave", "planted", "lit",
]

## Words a line may start with.
const VERBS: Array[String] = [
	"Read", "Walk", "Take", "Open", "Patch", "Mend", "Catch", "Fill", "Pour", "Drive", "Buy", "Say", "Bring", "Go",
	"Collect", "Fix", "Fell", "Saw", "Rebuild", "Raise", "Put", "Close", "Clear", "Look", "Meet", "Hit", "Skin", "Cut",
	"Sell", "Hear", "Unlock", "Find", "Repair", "Fly", "Carry", "Wait", "Pack", "Haul", "Lower", "Load", "Light",
	"Build", "Hunt", "Deliver", "Run", "Ask",
]

## Short names of places for the line under the minimap ("Cabin  ·  60 m").
const SPOT_NAMES := {
	"gate": "Ranch gate", "mailbox": "Mailbox", "cabin_door": "Cabin", "cabin_bed": "Cabin bed", "cabin_stove": "Stove",
	"cabin_shelf": "Cabin shelf", "toolbox": "Toolbox", "roof_hole_1": "Cabin roof", "roof_hole_2": "Cabin roof",
	"well": "Well", "shed": "Shed", "saw_bench": "Saw bench", "woodpile": "Woodpile", "barn_site": "Barn",
	"barn_stall_3": "Stall three", "coop_site": "Coop", "coop_gap_1": "Coop fence", "coop_gap_2": "Coop fence",
	"coop_gap_3": "Coop fence", "field_block_1": "Field", "woodlot": "Woodlot", "parking": "Pickup",
	"hb_gate": "Hollowbrook gate", "hb_school": "Schoolhouse", "hb_workshop": "Thistle workshop",
	"hb_tower": "Clock tower", "hb_square": "Hollowbrook square", "air_office": "Northwind Airfield",
	"air_hangar3": "Hangar 3", "air_strip": "Airstrip", "sf_strip": "Hidden strip", "sf_kitchen": "Kitchen door",
	"sf_hall": "Starfall hall", "sf_workshop": "Starfall workshop", "meadows_sign": "Whitetail Meadows",
	"outfitters": "Outfitters", "market_ramp": "Livestock market", "butcher_door": "The Honest Cut",
	"diner_door": "Jingle Diner", "mill_door": "Lumber mill", "post_board": "Post office",
	"general_door": "General store", "hardware_door": "Hardware store", "bank_door": "Bank",
}

## What the story locks until a chapter is finished: id -> index of the chapter whose end opens it.
## StoryExt.open() says yes to every id that is not in this list.
const LOCKS := {
	"town_pins": 1, "order_board": 2, "sawmill": 2, "big_animals": 3, "trailers": 3, "hunting": 3, "butcher": 3,
	"hb_gate": 4, "airfield": 5, "plane": 6, "flying": 6, "air_freight": 6, "hide_road_gate": 7, "starfall": 7,
	"star_lit": 8,
}

## How-to pages that appear the first time something happens ("kind:tag" or "kind:").
const HOWTO_ON := {
	"took:toolbox": "carry", "brought:": "build", "repair:": "build", "caught:": "hens", "bought:chicken": "hens",
	"watered:": "water", "sawn:": "saw", "felled:": "saw", "sold:": "sell", "order_done:": "orders",
	"hitched:": "trailer", "range_hits:": "hunt", "hunted:": "butcher", "lesson_done:": "fly",
}

## Things the story itself puts in the world to be found: clue id -> [spot, prompt, model].
const PICKUPS := {
	"tin_box": ["barn_stall_3", "E: Look under stall three", "tin_box"],
	"late_letter_1": ["mailbox", "E: Take the letter from the mailbox", "letter"],
}
## Stand-in models of the things to find (the art package replaces the files): <MODELS><name>.glb
const MODELS := "res://assets/models/full/story/"

## Chapter-end gifts in money (cents).
const PURSE := {7: Defs.FULL_DINNER_REWARD, 8: Defs.FULL_FESTIVAL_PURSE}

## After the ending: Grandpa's wish of the day, one each morning, picked by the host from the day:
## [line ({0} = the count), why, spot, event kind, tag, how many]. Each wish done pays WISH_PAY.
const WISHES := [
	["Collect 12 eggs for Grandpa's breakfast {0}", "He says the diner's are never as good.", "coop_site", "collected", "egg", 12],
	["Saw 8 planks for Grandpa's new porch chair {0}", "The old one creaks. So does he.", "saw_bench", "sawn", "", 8],
	["Fell 2 trees for the woodpile {0}", "A cold porch is a grumpy porch.", "woodlot", "felled", "", 2],
	["Sell 12 eggs at the diner {0}", "Juniper owes him a pie. He wants it paid in eggs.", "diner_door", "sold", "egg", 12],
	["Plant a field bed for Grandpa", "He wants to see something green before spring.", "field_block_1", "planted", "", 1],
	["Fill the water at the coop", "Pepper sulks when it freezes.", "well", "watered", "", 1],
	["Cut 4 pieces of meat at the butcher table {0}", "Sunday roast. He is very clear about Sunday.", "barn_site", "cut", "", 4],
]
const WISH_PAY := 5000

static var _ch: Array = []


static func _n(kind: String, tag: String = "", n: int = 1, spot: String = "", meter: bool = false) -> Dictionary:
	return {"k": kind, "t": tag, "n": n, "at": spot, "meter": meter}


static func _l(text: String, why: String, at: String, needs: Array, extra: Dictionary = {}) -> Dictionary:
	var d := {"text": text, "why": why, "at": at, "needs": needs}
	d.merge(extra)
	return d


static func _p(id: String, short: String, did: String, chain: Array, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "short": short, "did": did, "chain": chain, "opt": false, "beside": false}
	d.merge(extra, true)
	return d


## One part with one link: the common case.
static func _one(id: String, short: String, did: String, text: String, why: String, at: String, needs: Array, extra: Dictionary = {}) -> Dictionary:
	var part_extra := {}
	var link_extra := extra.duplicate()
	for k: String in ["opt", "beside"]:
		if link_extra.has(k):
			part_extra[k] = link_extra[k]
			link_extra.erase(k)
	return _p(id, short, did, [_l(text, why, at, needs, link_extra)], part_extra)


static func chapters() -> Array:
	if _ch.is_empty():
		_ch = [_c0(), _c1(), _c2(), _c3(), _c4(), _c5(), _c6(), _c7(), _c8()]
	return _ch


static func count() -> int:
	return chapters().size()


static func _c0() -> Dictionary:
	return {
		"id": "letter", "title": "The Letter",
		"hand": "If you are reading my notebook, you found the ranch. Good. Mind the third porch step, it bites.",
		"recap": "Grandpa Barnaby has been gone a whole winter. His letter left you the ranch, a coffee tin and his toolbox.",
		"opens": [], "howto": [], "reward": "",
		"steps": [
			[_one("read", "Letter", "read the letter", "Read Grandpa's letter", "It came with the keys to the ranch.", "", [_n("read", "letter_0")], {"clue": "letter_0"})],
			[_one("cabin", "Cabin", "reached the cabin", "Walk up to the cabin", "See what is left of the place.", "cabin_door", [_n("reached", "cabin_door")])],
			[_one("tin", "Coffee tin", "found the coffee tin", "Take the coffee tin from the cabin shelf", "Grandpa always kept a little money there.", "cabin_shelf", [_n("took", "coffee_tin")])],
			[_one("tools", "Toolbox", "opened the toolbox", "Open Grandpa's toolbox by the stove", "You will need tools.", "toolbox", [_n("took", "toolbox")])],
		],
	}


static func _c1() -> Dictionary:
	return {
		"id": "roof", "title": "A Roof Before Dark",
		"hand": "A roof first. Always a roof first. Then the hens, then yourself. Everything else can wait for morning.",
		"recap": "You patched the cabin roof, caught Pepper and Biscuit, brought four more hens home and slept under your own roof.",
		"opens": ["town_pins"], "howto": ["carry", "build", "hens", "water"],
		"reward": "How-to pages in the journal. The shops of Old Town are on your map.",
		"steps": [
			[
				_one("roof", "Roof", "patched the roof", "Patch the cabin roof: bring 6 planks {0}", "So you can sleep tonight.", "roof_hole_1",
					[_n("brought", "cabin_roof", 6, "", true), _n("repair", "cabin_roof")], {"from": ["wood", "barn_site", "Old planks"]}),
				_one("door", "Door and stove", "made the cabin warm", "Mend the cabin door and light the stove", "Warm and shut.", "cabin_door",
					[_n("repair", "cabin_door", 1, "cabin_door"), _n("stove_lit", "", 1, "cabin_stove")]),
				_one("hens", "Hens and fence", "made the coop safe", "Catch Pepper and Biscuit {0}, close the coop fence {1}", "Two of Grandpa's hens are still here.", "coop_site",
					[_n("caught", "chicken", 2, "coop_site"), _n("repair", "coop_gap", 3, "coop_gap_1")], {"near": "loose_hen"}),
				_one("feed", "Feed and water", "fed and watered the hens", "Fill the hens' feed and water at the coop", "Hens lay when they are safe, fed and watered.", "coop_site",
					[_n("fed", "", 1, "shed"), _n("watered", "", 1, "well")]),
				_one("fuel", "Fuel", "fuelled the pickup", "Pour the fuel can into Grandpa's pickup", "Enough to reach town.", "gate",
					[_n("fuel_added")], {"from": ["jerry_can", "shed", "Fuel can"], "car": true}),
			],
			[_one("town", "Market", "reached the market", "Drive to Bramble's livestock market", "Feed and more hens.", "market_ramp", [_n("reached", "market_ramp")], {"drive": true, "r": 22.0})],
			[
				_one("buy_feed", "Feed", "bought the feed", "Buy a sack of feed from Gus at Bramble's", "Six hens eat more than two.", "market_ramp", [_n("bought", "feed")], {"talk": "gus", "shop": "livestock"}),
				_one("buy_hens", "Hens", "bought the hens", "Buy 4 hens from Gus at the market {0}", "Six hens make a living.", "market_ramp", [_n("bought", "chicken", 4)], {"talk": "gus", "shop": "livestock"}),
				_one("juniper", "Diner", "said hello at the diner", "Say hello to Chef Juniper at the diner", "She buys eggs.", "diner_door", [_n("talked", "juniper")], {"talk": "juniper", "clue": "juniper_order"}),
			],
			[_one("hens_home", "Hens home", "let the hens out", "Bring the hens home and let them out at the coop", "It is getting dark.", "coop_site", [_n("housed", "chicken")], {"drive": true})],
			[_one("bed", "Bed", "went to bed", "Go to bed in the cabin", "Sleep saves the game and skips the night.", "cabin_bed", [_n("slept")])],
		],
	}


static func _c2() -> Dictionary:
	return {
		"id": "feathers", "title": "First Feathers",
		"hand": "An egg is a small thing. Twelve eggs is breakfast for the whole diner, and Juniper pays on the nail.",
		"recap": "The hens laid, Chef Juniper bought your first dozen eggs, and a late letter came: Grandpa is well, and busy with an old promise.",
		"opens": ["order_board", "sawmill"], "howto": ["saw", "sell", "orders"],
		"reward": "An egg crate that holds 24. The order board at the post office is open.",
		"steps": [
			[_one("eggs", "Eggs", "collected the eggs", "Collect the eggs at the coop", "Eggs every morning.", "coop_site", [_n("collected", "egg")])],
			[_one("mailbox", "Mailbox", "fixed the mailbox", "Fix the mailbox at the gate", "So the post can find you.", "mailbox", [_n("repair", "mailbox")], {"then": "mail"})],
			[
				_one("fell", "Trees", "felled the trees", "Fell 3 trees in the woodlot {0}", "The barn needs planks.", "woodlot", [_n("felled", "", 3)], {"near": "story_tree"}),
				_one("saw", "Planks", "sawed the planks", "Saw 12 planks on the saw bench {0}", "One log makes four planks.", "saw_bench", [_n("sawn", "", 12)]),
			],
			[_one("order", "Egg order", "delivered the first order", "Take 12 eggs to the diner's back door {0}", "Your first order: $130 from Chef Juniper.", "diner_door", [_n("sold", "egg", 12)], {"drive": true})],
		],
	}


static func _c3() -> Dictionary:
	return {
		"id": "barn", "title": "The Barn Stands Again",
		"hand": "My father built this barn in one summer with two friends and a borrowed saw. The friends are the part that matters.",
		"recap": "The barn stands again. Under stall three lay a tin box: a photo of two boys under a great star, a brass key, and a card about Hattie.",
		"opens": ["big_animals", "trailers", "hunting", "butcher"], "howto": ["trailer"],
		"reward": "Ranch storage, four stalls and a butcher table in the barn. The market now sells big animals and rents trailers.",
		"steps": [
			[
				_one("frame", "Barn frame", "raised the barn frame", "Rebuild the barn: raise the frame", "Animals, storage and whatever Grandpa left there.", "barn_site", [_n("repair", "barn_frame")]),
				_one("field", "Field bed", "planted the first bed", "Clear a field bed and plant something", "Something to do while the planks pile up.", "field_block_1", [_n("planted")], {"opt": true}),
			],
			[_one("walls", "Barn walls", "put up the barn walls", "Put up the barn walls", "More trees, more sawing. Friends make it quick.", "barn_site", [_n("repair", "barn_walls")])],
			[_one("broof", "Barn roof", "closed the barn roof", "Close the barn roof", "Planks, and $150 of fittings from the hardware store.", "barn_site", [_n("repair", "barn_roof")])],
			[_one("stall", "Stall three", "found the tin box", "Look under stall three in the barn", "The letter said so.", "barn_stall_3", [_n("took", "tin_box")], {"clue": "tin_box"})],
		],
	}


static func _c4() -> Dictionary:
	var beasts := "pig|goat|sheep"
	return {
		"id": "tracks", "title": "Tracks in the Snow",
		"hand": "Hattie Bramble shoots straighter than anyone in this valley and bakes worse. Do not tell her I said either.",
		"recap": "Bigger animals moved in, you learned to hunt, and Hattie told of Hollowbrook, the empty town up the valley. She gave you the gate key.",
		"opens": ["hb_gate"], "howto": ["hunt", "butcher"],
		"reward": "Hattie's old lever rifle, to keep. The Hollowbrook gate key and an air horn.",
		"steps": [
			[
				_p("ranch", "Big animal", "gave the ranch its first big animal", [
					_l("Buy a piglet, goat or sheep from Gus", "The barn is ready for bigger animals.", "market_ramp", [_n("bought", beasts)], {"talk": "gus", "shop": "livestock"}),
					_l("Bring your new animal home to the ranch", "Trailer, pickup rack, or Gus delivers tomorrow.", "gate", [_n("home", beasts)], {"drive": true}),
					_l("Build it a house on the ranch", "Every kind of animal wants its own roof.", "barn_site", [_n("housed", beasts)]),
				]),
				_p("wild", "Hattie's hunt", "brought Hattie her venison", [
					_l("Meet Hattie at the Outfitters", "The card in the tin box says she knows the old road.", "outfitters", [_n("talked", "hattie")], {"talk": "hattie", "say": "hattie_meet", "drive": true}),
					_l("Hit 3 targets at Hattie's range {0}", "She lends you a rifle once you can aim it.", "outfitters", [_n("range_hits", "", 3)]),
					_l("Hunt a deer in Whitetail Meadows", "Hattie wants venison before she talks.", "meadows_sign", [_n("hunted", "deer")], {"drive": true}),
					_l("Skin and quarter the deer", "Knife out. It is all cloth and string, no mess.", "meadows_sign", [_n("skinned", "deer"), _n("quartered", "deer")]),
					_l("Cut the quarters at the barn's butcher table {0}", "Four quarters make eight wrapped cuts.", "barn_site", [_n("cut", "", 4)], {"drive": true}),
					_l("Bring Hattie 4 venison cuts", "She will sell you the story for a roast.", "outfitters", [_n("gave", "venison")], {"talk": "hattie", "say": "hattie_venison", "drive": true}),
				]),
			],
			[_one("tale", "Hattie's tale", "heard Hattie out", "Hear Hattie out at the Outfitters", "She has waited a year to tell someone.", "outfitters", [_n("talked", "hattie")], {"talk": "hattie", "say": "hattie_tale", "clue": "hattie_tale"})],
		],
	}


static func _c5() -> Dictionary:
	return {
		"id": "hollowbrook", "title": "Hollowbrook",
		"hand": "We were boys there. It was a whole town once, with a bakery and a band, and a star you could see from this porch.",
		"recap": "In Hollowbrook you found the Winter Star Club's plans, a flight chart running off the map, and five plane parts.",
		"opens": ["airfield"], "howto": [],
		"reward": "The antiques you found are yours to sell. Northwind Airfield is on your map.",
		"steps": [
			[_one("gate", "Gate", "unlocked the Hollowbrook gate", "Drive to the Hollowbrook gate and unlock it", "Hattie's key fits the chain.", "hb_gate", [_n("opened", "hb_gate")], {"drive": true})],
			[_one("school", "Schoolhouse", "opened the schoolhouse", "Find the schoolhouse and open the club cupboard", "H.S. on the key tag: Hollowbrook School.", "hb_school", [_n("opened", "hb_school"), _n("found", "star_plan")], {"clue": "star_plan"})],
			[_one("workshop", "Workshop", "found the flight chart", "Find the Thistle workshop", "Grandpa's family mended half the town there.", "hb_workshop", [_n("found", "flight_chart")], {"clue": "flight_chart"})],
			[_one("parts", "Plane parts", "found the plane parts", "Find the 5 plane parts in Hollowbrook {0}", "Spares for the Swallow, if Juno ever asks.", "hb_square", [_n("found", "plane_part", 5)], {"near": "plane_part"})],
			[
				_one("tower", "Clock tower", "saw the Star's frame", "Look up at the clock tower", "The Star's iron frame is still up there.", "hb_tower", [_n("reached", "hb_tower")]),
				_one("earn", "Ranch earnings", "made the ranch earn its keep", "Sell ranch goods worth $1,500 in all {0}", "A ranch that pays can afford an adventure.", "", [_n("sold_total", "", 150000)], {"beside": true}),
			],
		],
	}


static func _c6() -> Dictionary:
	return {
		"id": "wings", "title": "Wings",
		"hand": "Juno says the Swallow would fly again with five parts and a little love. I never did find the love. Or the parts.",
		"recap": "With Juno you rebuilt the Barn Swallow and learned to fly. A crate for Mr. Goldpine is packed with a winter table.",
		"opens": ["plane", "flying", "air_freight"], "howto": ["fly"],
		"reward": "The Barn Swallow is yours to fly. Air freight jobs are on Juno's board.",
		"steps": [
			[_one("juno", "Juno", "met Juno", "Meet Juno at Northwind Airfield", "Every late letter carries the airfield's postmark.", "air_office", [_n("talked", "juno")], {"talk": "juno", "drive": true, "clue": "flight_log"})],
			[_one("fix", "Barn Swallow", "repaired the Barn Swallow", "Repair the Barn Swallow in hangar 3", "5 plane parts, 12 planks and $2,500.", "air_hangar3", [_n("plane_fixed")])],
			[_one("lesson", "Flying lesson", "passed the flying lesson", "Fly the lesson with Juno: 5 rings, then land", "Take off, five rings, land. Gently.", "air_strip", [_n("lesson_done")])],
			[_one("crate", "Winter table", "packed the Goldpine crate", "Pack the Goldpine crate with a winter table", "Mr. Goldpine does not receive visitors. Dinner, yes.", "air_hangar3", [_n("packed", "winter_table")], {"table": "winter_table"})],
		],
	}


static func _c7() -> Dictionary:
	return {
		"id": "starfall", "title": "Starfall House",
		"hand": "W. always said he would build a house nobody could find. Typical. He was no good at hide and seek either.",
		"recap": "At hidden Starfall House you found Wendell Goldpine, and Grandpa, up to his elbows in clockwork. They are rebuilding the Star.",
		"opens": ["hide_road_gate", "starfall"], "howto": [],
		"reward": "$2,000 for the dinner. The gate of the hidden road is open for cars.",
		"steps": [
			[_one("fly041", "Hidden strip", "found the hidden strip", "Fly heading 041 and land on the hidden strip", "The Snow Goose flew that way a year ago.", "sf_strip", [_n("landed", "sf_strip")])],
			[_one("kitchen", "Kitchen door", "delivered the winter table", "Carry the crate to the kitchen door", "Mrs. Finch is waiting. She looks hungry.", "sf_kitchen", [_n("delivered", "winter_table")], {"talk": "finch"})],
			[_one("hall", "The hall", "waited in the hall", "Wait in the hall of Starfall House", "Do look around. Nobody said not to.", "sf_hall", [_n("reached", "sf_hall")])],
			[_one("wendell", "Mr. Goldpine", "met Wendell Goldpine", "Meet Wendell Goldpine in the hall", "He has heard you coming for a year.", "sf_hall", [_n("talked", "wendell")], {"talk": "wendell"})],
			[_one("grandpa", "Grandpa", "found Grandpa", "Find Grandpa in the workshop", "Somebody in there is humming.", "sf_workshop", [_n("talked", "grandpa")], {"talk": "grandpa", "clue": "grandpa_found"})],
		],
	}


static func _c8() -> Dictionary:
	return {
		"id": "star", "title": "The Winter Star",
		"hand": "Lens, clockwork, bell. We promised. Forty winters is long enough to keep a town waiting.",
		"recap": "Bell, clockwork and lens came home to the tower. The Winter Star is lit, Hollowbrook is waking up, and Grandpa is back on his porch.",
		"opens": ["star_lit"], "howto": [],
		"reward": "The $5,000 festival purse, the Snow Goose, Grandpa's hat for everyone, and half the ranch debt forgiven.",
		"steps": [
			[
				_p("bell", "The bell", "brought the bell", [
					_l("Repair the winch of the ranch well", "The bell is down there. The boys sank it.", "well", [_n("repair", "well_winch")]),
					_l("Haul the bell up and take it to Hollowbrook", "Two pull faster than one. So does a pickup.", "hb_square", [_n("delivered", "bell")], {"drive": true}),
				]),
				_one("clockwork", "The clockwork", "brought the clockwork", "Lower the clockwork from the clock tower", "Climb, unbolt, and mind the hand crane.", "hb_tower", [_n("delivered", "clockwork")]),
				_one("lens", "The lens", "brought the lens", "Bring the lens down from Starfall House", "Fly it or drive the hidden road. It is padded.", "sf_workshop", [_n("delivered", "lens")]),
				_one("feast", "The feast", "delivered the feast", "Deliver Chef Juniper's feast to the square", "Eggs, milk, roots, meat and one Christmas tree.", "hb_square", [_n("delivered", "feast")], {"table": "feast"}),
			],
			[_one("raise", "Raise the Star", "raised the Winter Star", "Raise the Winter Star on the clock tower", "Three parts, thirty hammer blows, forty winters.", "hb_tower", [_n("star_raised")])],
			[_one("lit", "Eight o'clock", "saw the Star lit", "Wait for eight o'clock in Hollowbrook square", "The whole valley is coming.", "hb_square", [_n("lit", "star")], {"clue": "porch_letter"})],
		],
	}


# ---------------------------------------------------------------- look-ups
static func chapter(i: int) -> Dictionary:
	var c := chapters()
	return c[i] if i >= 0 and i < c.size() else {}


static func steps(i: int) -> Array:
	var c := chapter(i)
	return c.get("steps", []) if not c.is_empty() else []


static func parts(ch: int, step: int) -> Array:
	var s := steps(ch)
	return s[step] if step >= 0 and step < s.size() else []


## "CHAPTER 1 · A ROOF BEFORE DARK"
static func tag(ch: int) -> String:
	var c := chapter(ch)
	if c.is_empty():
		return "AFTER THE STAR"
	return "CHAPTER %d  ·  %s" % [ch, String(c.title).to_upper()]


## Where a spot is on the map (x, z); Vector2.INF when nobody has placed it yet.
## A shop door the spots table does not know yet ("general_door") is read from the shop's own row.
static func spot(id: String) -> Vector2:
	if id == "":
		return Vector2.INF
	if Spots.has(id):
		var p := Spots.at(id)
		# today's finished barn is a closed building: on a ranch that did not begin run-down the story's stall
		# three is in front of the barn doors, where a player can reach it (the run-down start's barn has an inside)
		if id == "barn_stall_3" and not (StartExt.ON and StartExt.on) and Spots.has("barn_site"):
			p = Spots.at("barn_site")
			if Vector2(p.x - RanchSpots.BARN.x, p.z - RanchSpots.BARN.z).length() < 1.0:
				p += Vector3(8.5, 0.0, 0.0)
			# along the barn front, well clear of the ranch storage door (E there hands out feed sacks)
			p += Vector3(0.0, 0.0, -6.5)
		return Vector2(p.x, p.z)
	if Settings.cl_yard:   # --- yard --- no valley in the test world: its places stand in a row outside the gate
		return yard_spot(id)
	if id.ends_with("_door"):
		var shop := id.trim_suffix("_door")
		if MapPlan.on():   # --- new map --- a shop's front door from the plan; a place the plan lacks: the stand-in row
			var d := MapPlan.door(shop)
			return Vector2(d.x, d.z) if d != Vector3.ZERO else yard_spot(id)
		if MapBuilder.SHOP_SPOTS.has(shop):
			var sp: Array = MapBuilder.SHOP_SPOTS[shop]
			if sp.size() >= 3:
				return Vector2(float(sp[0]), float(sp[1]) + float(sp[2]) * 5.0)
	return Vector2.INF


## --yard only: a stand-in place for a valley spot, in rows on the open snow 40 m beyond the ranch gate (each id
## its own place, the same on every PC), so every step and every talk can be played in the test world.
static func yard_spot(id: String) -> Vector2:
	if not (Spots.has("gate") and Spots.has("cabin_door")):
		return Vector2.INF
	var g := Spots.at("gate")
	var c := Spots.at("cabin_door")
	var out := Vector2(g.x - c.x, g.z - c.z).normalized()
	var side := Vector2(-out.y, out.x)
	var i := Spots.IDS.find(id) - Spots.IDS.find("hb_gate")
	if i < 0:
		i = absi(hash(id)) % 24
	var at := Vector2(g.x, g.z) + out * (40.0 + floorf(float(i) / 12.0) * 10.0) + side * ((float(i % 12) - 5.5) * 5.0)
	if not id.ends_with("_door") or Spots.IDS.has(id):
		return at
	return at + out * 20.0   # a shop door the spots table does not know: a third row


## Where a thing the story left lies.
static func pickup_spot(id: String) -> Vector2:
	return spot(String(PICKUPS.get(id, ["", "", ""])[0]))


static func spot_name(id: String) -> String:
	return String(SPOT_NAMES.get(id, id.replace("_", " ").capitalize()))


## Every "kind:tag" the story will ever ask for among the things that count from the start.
static var _wanted: Dictionary = {}


static func wanted() -> Dictionary:
	if _wanted.is_empty():
		for c: Dictionary in chapters():
			for st: Array in c.steps:
				for part: Dictionary in st:
					for link: Dictionary in part.chain:
						for need: Dictionary in link.needs:
							if FROM_START.has(String(need.k)):
								for t: String in String(need.t).split("|"):
									_wanted["%s:%s" % [need.k, t]] = true
	return _wanted


# ---------------------------------------------------------------- rule checks
static func selftest() -> Array:
	var bad: Array = []
	var ids := {}
	if count() != 9:
		bad.append("story: there must be nine chapters, found %d" % count())
	for ci in count():
		var c := chapter(ci)
		for key: String in ["id", "title", "hand", "recap"]:
			if String(c.get(key, "")) == "":
				bad.append("story: chapter %d has no %s" % [ci, key])
		if (c.steps as Array).is_empty():
			bad.append("story: chapter %d has no steps" % ci)
		for si in (c.steps as Array).size():
			var need_one := false
			for part: Dictionary in c.steps[si]:
				var pid := "%d/%s" % [ci, part.id]
				if ids.has(pid):
					bad.append("story: part id used twice in a chapter: %s" % pid)
				ids[pid] = true
				if not bool(part.opt):
					need_one = true
				if String(part.short) == "" or String(part.did) == "":
					bad.append("story: part %s needs a short name and a 'did' line" % pid)
				for link: Dictionary in part.chain:
					var shown := line_text(link, [])
					var first := shown.split(" ")[0].trim_suffix(":")
					if not VERBS.has(first):
						bad.append("story: '%s' does not start with a verb" % shown)
					if shown.length() > 60:
						bad.append("story: '%s' is %d letters (60 at most)" % [shown, shown.length()])
					if String(link.why) == "" or String(link.why).length() > 60:
						bad.append("story: the why of '%s' is missing or over 60 letters" % shown)
					if (link.needs as Array).is_empty():
						bad.append("story: '%s' can never be completed (no needs)" % shown)
					var real := 0
					for need: Dictionary in link.needs:
						if int(need.n) < 1 or String(need.k) == "":
							bad.append("story: bad need in '%s'" % shown)
						if not bool(need.meter):
							real += 1
						if String(need.at) != "" and not Spots.IDS.has(String(need.at)):
							bad.append("story: '%s' points at an unknown spot '%s'" % [shown, need.at])
					if real == 0:
						bad.append("story: '%s' has only counters, nothing completes it" % shown)
					var at := String(link.at)
					if at != "" and not Spots.IDS.has(at) and not at.ends_with("_door"):
						bad.append("story: '%s' points at an unknown spot '%s'" % [shown, at])
					if at == "" and not (String(link.needs[0].k) in ["read", "sold_total"]):
						bad.append("story: '%s' has no target" % shown)
					if link.has("talk") and not StoryPeople.PEOPLE.has(String(link.talk)):
						bad.append("story: '%s' wants a talk with nobody ('%s')" % [shown, link.talk])
			if not need_one:
				bad.append("story: chapter %d step %d has only optional parts" % [ci, si])
	for id: String in LOCKS:
		var at_ch := int(LOCKS[id])
		if at_ch < 0 or at_ch >= count() or not (chapter(at_ch).opens as Array).has(id):
			bad.append("story: lock '%s' is not opened by chapter %d" % [id, at_ch])
	for key: String in HOWTO_ON:
		if not StoryTexts.HOWTO.has(String(HOWTO_ON[key])):
			bad.append("story: no how-to page '%s'" % HOWTO_ON[key])
	for ci in count():
		for h: String in chapter(ci).howto:
			if not StoryTexts.HOWTO.has(h):
				bad.append("story: chapter %d gives an unknown how-to page '%s'" % [ci, h])
	return bad


## The line as shown: counts filled in where the text says {0}, {1}; a single count without a mark goes at
## the end. have[i] = how many of need i are done (missing = 0).
static func line_text(link: Dictionary, have: Array) -> String:
	var t := String(link.text)
	var needs: Array = link.needs
	for i in needs.size():
		var mark := "{%d}" % i
		if t.contains(mark):
			var n := int(needs[i].n)
			var h := int(have[i]) if i < have.size() else 0
			t = t.replace(mark, count_text(String(needs[i].k), h, n))
	return t


static func count_text(kind: String, have: int, n: int) -> String:
	if kind == "sold_total":
		return "(%s)" % Defs.money(mini(have, n))
	return "(%d/%d)" % [mini(have, n), n]
