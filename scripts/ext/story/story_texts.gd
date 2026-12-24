class_name StoryTexts
extends RefCounted
## Every word of the story that is not an objective line: the letters, the clues, what people say, the
## how-to pages, the hints. One voice: warm, short, a little funny, never a wall of words.
## A letter has 90 words at most, a talk card 4 lines at most, a how-to page 4 numbered lines.

## Clues and letters for the Notes tab: id -> {title, from, body}. Shown in found order.
const NOTES := {
	"letter_0": {
		"title": "Grandpa's letter", "from": "On the kitchen table, under a horseshoe",
		"body": "To whichever of mine opens this,\n\nIf you are reading it I have been gone longer than I meant. Do not fret. The ranch is yours; the bank has the papers and I have signed them. She is a wreck. Start with the roof, then the hens: Pepper and Biscuit will still be about, they are too stubborn to leave. Bring your friends. The place eats work. When the barn stands again, look under stall three.\n\nGrandpa B.\n\nP.S. The money is where the coffee is not.",
	},
	"late_letter_1": {
		"title": "A late letter", "from": "Postmark: Northwind Airfield - air mail",
		"body": "To whoever is feeding my hens,\n\nI am well. Eating too much, sleeping too little, and busy with a promise older than you are. I cannot say where. It is not my secret alone.\n\nIf the old barn has come down, put her up again and look where I said. I meant it.\n\nTell Juniper her pie crust is still too thick. Do not tell her I said so.\n\nGrandpa B.\n\nP.S. Why does nobody ever write back?",
	},
	"tin_box": {
		"title": "The tin box", "from": "Under stall three, wrapped in oilcloth",
		"body": "A photo: two boys in the snow under a great star on a clock tower. On the back, in pencil: \"W. and me, Hollowbrook, the last winter it was lit.\"\n\nA brass key on a paper tag: \"H.S.\"\n\nThe ranch ledger. The last pages are torn out.\n\nA card in Grandpa's hand: \"Hattie knows the old road. Tell her she still owes me a pie.\"",
	},
	"juniper_order": {
		"title": "Juniper's standing order", "from": "Chef Juniper, Jingle Diner",
		"body": "Twelve eggs, $130, at the diner's back door. Any day. \"No hurry. Hens don't take orders.\"",
	},
	"hattie_tale": {
		"title": "Hattie's tale", "from": "Hattie Bramble, Bonk & Bramble Outfitters",
		"body": "Hollowbrook was a mill town up the valley. Forty winters ago the Goldpine dam stopped the mill wheel. Within two winters everyone had moved to Old Town. Nobody was hurt. It just went quiet.\n\nEvery winter before that they lit a great lantern on the clock tower: the Winter Star. Grandpa and a boy called W. were the last two who cared.\n\nA year ago Grandpa bought flares and lamp oil, \"to settle something with W.\"\n\nHattie gave you the gate chain's key, and an air horn for the wild dogs.",
	},
	"star_plan": {
		"title": "The Winter Star Club", "from": "A cupboard in Hollowbrook School",
		"body": "A boy's drawing of a star on a tower. Three parts are ringed: lens, clockwork, bell.\n\nPinned to it, a note only a year old: \"W. has the lens. The clockwork is still up the tower. The bell is where we put it. Taking the Goose up to W.'s.\"",
	},
	"flight_chart": {
		"title": "The flight chart", "from": "The Thistle workshop, Hollowbrook",
		"body": "A flying chart of the valley. A pencil line runs north-east from the airfield and straight off the edge of the paper.\n\nUnder it, Grandpa's list: \"Spares for the Swallow, if Juno ever asks.\" Five things. None of them crossed off.",
	},
	"flight_log": {
		"title": "Hangar 3, the log book", "from": "Juno Tailwind, Northwind Airfield",
		"body": "Last line, a year old: \"Snow Goose. B. Thistle. Heading 041. Back by supper.\"\n\nNo line after it. Juno: \"There is a strip up there that is on no chart. And that crate has waited a year for a Mr. Goldpine.\"",
	},
	"porch_letter": {
		"title": "A letter on the porch chair", "from": "Grandpa B., back home for good",
		"body": "To all of mine, and their friends,

Forty winters W. and I kept a promise we could not lift. You lifted it in one. The Star is lit, Hollowbrook has its lights back, and I have my porch.

The ranch is yours now, truly. Keep the hens happy, fill the orders, put the old houses up again if you like. I will sit here and say I could have done it faster.

Grandpa B.

P.S. I have a small wish most mornings. Come and ask.",
	},
	"grandpa_found": {
		"title": "What Grandpa said", "from": "The workshop at Starfall House",
		"body": "Wendell Goldpine is Northlight. He is buying the ruins of Hollowbrook to put the town back, because his family's dam emptied it.\n\nGrandpa flew up to shout at him and stayed to help. He wrote home every week. The letters sat in Pip's sack because the mailbox had fallen over.\n\nThree parts make the Star: Wendell has the lens, the clockwork is up the tower, and the bell is at the bottom of our own well.",
	},
}

## What people say: key -> lines (2 to 4). The first card of a person is "<id>_hello"; a step may name another.
const TALKS := {
	"juniper_roof": [
		"Well! A Thistle on the ranch again. I'm Juniper. I cook, I gossip and I buy eggs.",
		"Your grandpa's hens laid the best eggs in the valley. Then he went off, and my omelettes went downhill.",
		"Bring me twelve eggs and I pay $130. Back door, any day. No hurry: hens don't take orders.",
	],
	"gus_tracks": [
		"Barn's up? Then you are ready for something with opinions. Piglet, goat or sheep?",
		"Rent my stock trailer for $25 a day, lead the animal up the ramp, and drive like there is soup on the dash.",
		"Or I bring it round tomorrow morning for a small fee. No shame in it.",
	],
	"hattie_meet": [
		"So you are Barnaby's lot. I'm Hattie. He still owes me... no, wait. I owe him a pie. Blast.",
		"You want the old road? First show me you can hit something that is standing still.",
		"The range is out back. The rifle is a loan. Three targets, then we talk about deer.",
	],
	"hattie_venison": [
		"Four cuts, wrapped neat. You'll do.",
		"Sit down. This takes a minute, and I only tell it once a decade.",
	],
	"hattie_venison_no": [
		"Come back with four cuts of venison, wrapped. Then you get the story.",
	],
	"hattie_tale": [
		"Up the valley is Hollowbrook. A mill town. Forty winters ago the Goldpines dammed the river, the wheel stopped, and everybody drifted down here.",
		"Nobody hurt. Just empty. Every winter before that they lit a great lantern on the clock tower. The Winter Star.",
		"Your grandpa and a boy called W. were the last two who cared. A year back Barnaby bought flares and lamp oil off me. \"To settle something with W.\", he said.",
		"Here. The key to the gate chain, and an air horn. There are wild dogs up there. They hate the horn more than I hate baking.",
	],
	"juno_wings": [
		"Juno Tailwind. Mechanic, flying teacher, and the only one who still dusts hangar 3.",
		"Your grandpa's Snow Goose left a year ago on heading 041 and never came back to this field. There is a strip up there that is on no chart.",
		"That old Barn Swallow would fly again with five parts, twelve planks and $2,500. I am only saying.",
	],
	"finch_starfall": [
		"Mr. Goldpine does not receive visitors.",
		"He does receive dinner. Is that... cheese? Come in. Wipe your boots.",
	],
	"wendell_starfall": [
		"So. Barnaby's lot. You took your time, and you brought eggs. I approve of both.",
		"I am Northlight. Yes, the faceless company. I do have a face. I just never liked showing it.",
		"My family's dam emptied Hollowbrook. I mean to fill it again. But a town needs its star, and a star needs young backs.",
		"Your grandfather is through there. Mind the gears.",
	],
	"grandpa_starfall": [
		"There you are! Hold this. No, the other end. ... You got my letters, then?",
		"None? Pip never... the MAILBOX? Of all the... I wrote every week!",
		"Listen. Lens, clockwork, bell. W. has the lens, the clockwork is still up the tower, and the bell is down our own well. We put it there as boys.",
		"Help two stubborn old men keep a promise, and I will come home and never leave that porch again. Deal?",
	],
}

## What people say when the story wants nothing from them: person -> a few short cards. One is picked per day.
const IDLE := {
	"juniper": [
		["Where is Barnaby? Some say wolves, some say debts. I say he owes me a pie dish."],
		["Back door for eggs. Front door for pie. Do not mix them up, the health man was here."],
		["Northlight bought the old cannery last week. Nobody has ever seen a Northlight. I checked."],
	],
	"pip": [
		["Pip, postmaster. If it has a stamp, it goes through me. Mostly."],
		["A letter needs a mailbox. I do not make the rules. I only love them."],
	],
	"mabel": [
		["Mayor Mabel. Welcome! Have you heard of Northlight Holdings? They are buying the whole north end.", "Nobody has ever met them. I have written three stern letters."],
		["A ranch with smoke in its chimney again. That is good for a town. Carry on."],
	],
	"comet": [
		["Coach Comet! The ring is open. Gloves are on the hook, pride stays at the door."],
	],
	"gus": [
		["Gus Bramble. If it clucks, oinks or bleats, I sold it to somebody's grandpa first.", "Hens go home in a crate. Anything bigger wants a trailer, or I bring it round tomorrow."],
		["Free advice: do not name the ones you mean to eat."],
	],
	"hattie": [
		["Wolves keep to Wolf Ridge. They read the signs better than tourists do."],
		["Walk. Come from downwind. And for pity's sake, stop whistling."],
	],
	"roz": [
		["Roz. The Honest Cut. I pay full price for wrapped cuts and I never ask what its name was."],
	],
	"olaf": [
		["Big Olaf. You bring logs, I make planks. A dollar a log.", "I do not talk much. That was it."],
	],
	"penniford": [
		["Mr. Penniford, Old Town Savings. The ranch owes $10,000. No interest, no deadline. Your grandfather negotiated. Loudly.", "A company called Northlight has asked about that debt. I told them it was none of their business. Politely."],
	],
	"juno": [
		["Wind is from the north today. It usually is. Hence the name."],
	],
	"finch": [
		["Boots."],
	],
	"wendell": [
		["Forty winters. One gets used to waiting. One does not get to like it."],
	],
	"grandpa": [
		["Did you feed Pepper? She sulks."],
		["That third porch step. I keep meaning to fix it. It is part of the family now."],
	],
}

## Half a page per mechanic: id -> {title, lines (four)}.
const HOWTO := {
	"carry": {"title": "Carrying", "lines": [
		"E picks a thing up. E on the ground, a pile or a truck bed puts it down.",
		"Small things go in your backpack with Z. Big things stay in your hands.",
		"Heavy things drag slowly alone. Ask a friend to take the other end.",
		"X sets down what you hold, right where you stand. Nothing is ever lost."]},
	"build": {"title": "Building", "lines": [
		"Every repair and every building starts as an outline.",
		"Bring what the outline asks for and press E to add it.",
		"When it has everything, hold E to hammer. Friends hammering together are faster.",
		"T opens the build menu for new things on your own land."]},
	"saw": {"title": "Sawing", "lines": [
		"Fell a tree with the axe. It drops logs you can carry.",
		"Put a log on Grandpa's saw bench and press E.",
		"One log makes four planks. They pile up beside the bench.",
		"No time? Big Olaf at the lumber mill saws a log for a dollar."]},
	"hens": {"title": "Hens", "lines": [
		"Hens want a safe coop, feed in the trough and water in the bowl.",
		"Happy hens lay every morning. Collect with E at the nest boxes.",
		"New hens ride home in a crate on the pickup. Open it at the coop.",
		"Hens never die of neglect. They just stop laying and look at you."]},
	"water": {"title": "Water", "lines": [
		"Take a bucket to the well and press E to fill it.",
		"Carry it to a water trough and press E to pour.",
		"One bucket lasts a small flock about a day.",
		"A hand pump by the animal house saves the walk. Build one when you can."]},
	"trailer": {"title": "Trailers", "lines": [
		"Back the pickup up to a trailer. It hitches by itself when you are close.",
		"Drop the ramp with E and lead the animal up on the rope.",
		"A trailer cannot tip over. Reverse along the guide line.",
		"Rather not? Gus delivers next morning for a small fee."]},
	"hunt": {"title": "Hunting", "lines": [
		"Hunting is only allowed in the signed hunting grounds.",
		"Deer hear you run and smell you upwind. Walk, and come from downwind.",
		"Right mouse aims, left mouse fires. One good shot is kinder than three bad ones.",
		"The animal stays where it fell. Bring a knife and a friend."]},
	"butcher": {"title": "Butchering", "lines": [
		"With the knife out, E skins the animal. It becomes a cloth-wrapped bundle.",
		"E again cuts it into four quarters. Carry them home.",
		"At the butcher table each quarter becomes wrapped cuts.",
		"The Honest Cut pays full price for cuts. Hides sell at the Outfitters."]},
	"sell": {"title": "Selling", "lines": [
		"Every product has one shop that pays full price. The Prices tab says which.",
		"Load the goods, drive to that shop and park at its buying door.",
		"One key sells the whole load. No counting eggs.",
		"The Ranch Stand by the road buys anything, for a little less."]},
	"orders": {"title": "Orders", "lines": [
		"Townsfolk post orders on the board at the post office.",
		"An order says who wants what, what it pays and by when.",
		"Orders pay a quarter to a half more than the shop would.",
		"A missed order just goes away. Nobody is cross."]},
	"fly": {"title": "Flying", "lines": [
		"W and S are the throttle. Pull back gently once you are fast.",
		"Keep the nose a little above the horizon. Turn with the wings.",
		"To land: line up early, throttle down, let her settle.",
		"A plane that bumps does not break. Juno has seen worse. From your grandpa."]},
}
const HOWTO_ORDER: Array[String] = ["carry", "build", "saw", "hens", "water", "trailer", "hunt", "butcher", "sell", "orders", "fly"]

## One-time hints, one line each: shown the first time their moment comes, never again (per player).
const HINTS := {
	"walk": "W A S D walks, the mouse looks. The gold arrow knows the way.",
	"journal": "J opens the journal. H asks: what now?",
	"wheel": "Hold Q to choose a tool.",
	"dog": "Wave (G) and Button the dog comes. Wave again: he shows the way.",
	"carry": "E picks things up. X sets them down.",
	"car": "W and S drive, A and D steer, E gets out.",
	"list": "Friends can each take a line of the list.",
	"talk": "E talks. E again turns the page.",
	"sleep": "Sleeping saves the game and skips the night.",
	"notes": "The letter is in your journal now: J, then Notes.",
}

## KRNC, the valley radio: one line each morning (from day 2) that follows the story; index = chapter, the last
## one is for after the ending.
const NEWS: Array[String] = [
	"KRNC morning news: lights in the old Thistle cabin last night. Welcome back, whoever you are.",
	"KRNC: Chef Juniper says the omelettes are about to get better. She would not say why.",
	"KRNC: Pip the postmaster delivered one letter to the Thistle ranch. His first in a year. He is very proud.",
	"KRNC: Somebody is hammering at the Thistle barn. The neighbours call it the nicest noise all winter.",
	"KRNC: Hattie Bramble was seen smiling at the Outfitters. Doctors are puzzled.",
	"KRNC: Lights seen in Hollowbrook again last night. The gate chain is off. The wild dogs are not impressed.",
	"KRNC: An old plane buzzed Northwind Airfield this morning. Juno Tailwind calls it a landing.",
	"KRNC: Nobody knows who Northlight is. KRNC has asked, very politely, twice.",
	"KRNC: Hollowbrook square wants lanterns, volunteers and pie. Hattie volunteered. The pie is cancelled.",
	"KRNC: The Winter Star shone all night. Hollowbrook asks: who wants a house with a view?",
]

## The words on the last page.
const AFTER := {
	"text": "Run the ranch your way", "why": "Orders are on the board. Grandpa has a wish most mornings.",
	"hand": "The Star is lit, the kettle is on, and the porch has two chairs. The rest is up to you. Go on. The place eats work.",
}


static func note(id: String) -> Dictionary:
	return NOTES.get(id, {})


static func words(text: String) -> int:
	var n := 0
	for w: String in text.replace("\n", " ").split(" ", false):
		if w.strip_edges() != "":
			n += 1
	return n


static func selftest() -> Array:
	var bad: Array = []
	for id: String in NOTES:
		var row: Dictionary = NOTES[id]
		if String(row.get("title", "")) == "" or String(row.get("body", "")) == "":
			bad.append("story texts: note '%s' has no title or body" % id)
		if words(String(row.get("body", ""))) > 95:
			bad.append("story texts: note '%s' has %d words (90 at most)" % [id, words(String(row.body))])
	if NEWS.size() != StoryDefs.count() + 1:
		bad.append("story texts: the radio needs one line per chapter and one for after the ending")
	for key: String in TALKS:
		var lines: Array = TALKS[key]
		if lines.is_empty() or lines.size() > 4:
			bad.append("story texts: talk '%s' must have 1 to 4 lines" % key)
		for l: String in lines:
			if l.length() > 190:
				bad.append("story texts: a line of '%s' is too long for the card (%d letters)" % [key, l.length()])
	for who: String in IDLE:
		if not StoryPeople.PEOPLE.has(who):
			bad.append("story texts: idle lines for nobody ('%s')" % who)
		for card: Array in IDLE[who]:
			if card.is_empty() or card.size() > 4:
				bad.append("story texts: an idle card of '%s' must have 1 to 4 lines" % who)
			for l: String in card:
				if l.length() > 190:
					bad.append("story texts: an idle line of '%s' is too long" % who)
	for who: String in StoryPeople.PEOPLE:
		if not IDLE.has(who):
			bad.append("story texts: '%s' has nothing to say" % who)
	for id: String in HOWTO_ORDER:
		if not HOWTO.has(id) or (HOWTO[id].lines as Array).size() != 4:
			bad.append("story texts: how-to page '%s' must have four lines" % id)
	if HOWTO_ORDER.size() != HOWTO.size():
		bad.append("story texts: every how-to page must be in HOWTO_ORDER")
	for id: String in HINTS:
		if String(HINTS[id]).length() > 70:
			bad.append("story texts: hint '%s' is longer than one line" % id)
	for id: String in StoryDefs.PICKUPS:
		if not NOTES.has(id):
			bad.append("story texts: the thing to find '%s' has no note" % id)
	return bad
