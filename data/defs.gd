class_name Defs
extends RefCounted
## Game data tables (Christmas build). Prices are integer cents.
## Sprint note: kept as typed tables for speed; to be migrated to .tres Resources in M2.

const ITEMS := {
	# seeds
	"seed_carrot": {"name": "Carrot seeds", "buy": 500, "kind": "seed", "crop": "carrot"},
	"seed_potato": {"name": "Potato seeds", "buy": 400, "kind": "seed", "crop": "potato"},
	"seed_cabbage": {"name": "Cabbage seeds", "buy": 600, "kind": "seed", "crop": "cabbage"},
	"seed_wheat": {"name": "Winter wheat seeds", "buy": 300, "kind": "seed", "crop": "wheat"},
	"seed_xmas_tree": {"name": "Pine sapling", "buy": 2500, "kind": "seed", "crop": "xmas_tree"},
	# produce
	"carrot": {"name": "Carrot", "sell": 1500, "kind": "produce", "food": 15},
	"potato": {"name": "Potato", "sell": 1200, "kind": "produce", "food": 10},
	"cabbage": {"name": "Cabbage", "sell": 2400, "kind": "produce", "food": 15},
	"wheat": {"name": "Wheat bundle", "sell": 900, "kind": "produce"},
	"egg": {"name": "Egg", "sell": 800, "kind": "produce", "food": 10},
	# Building materials (shared base for the build and land seats): wood comes from felled trees, stone from the
	# hardware store or from clearing land. Both are spent by the build menu.
	"wood": {"name": "Wood", "buy": 600, "sell": 300, "kind": "material"},
	"stone": {"name": "Stone", "buy": 900, "sell": 400, "kind": "material"},
	"milk": {"name": "Milk", "sell": 1800, "kind": "produce", "food": 15},
	"goat_milk": {"name": "Goat milk", "sell": 2200, "kind": "produce", "food": 15},
	"wool": {"name": "Wool bundle", "sell": 3000, "kind": "produce"},
	"duck_egg": {"name": "Duck egg", "sell": 1400, "kind": "produce", "food": 12},
	"xmas_tree": {"name": "Christmas tree", "sell": 12000, "kind": "produce"},
	# building kits (Nailed It Hardware): placing a decoration uses a kit from storage first
	"kit_fence": {"name": "Wooden fence (2 m) kit", "buy": 1700, "kind": "kit", "build": "fence"},
	"kit_light_pole": {"name": "String-light post kit", "buy": 2975, "kind": "kit", "build": "light_pole"},
	"kit_lantern": {"name": "Lantern post kit", "buy": 2550, "kind": "kit", "build": "lantern"},
	"kit_xmas_tree_deco": {"name": "Decorated tree kit", "buy": 6800, "kind": "kit", "build": "xmas_tree_deco"},
	"kit_snowman": {"name": "Snowman kit", "buy": 2125, "kind": "kit", "build": "snowman"},
	"kit_presents": {"name": "Present pile kit", "buy": 2550, "kind": "kit", "build": "presents"},
	"kit_candy_cane": {"name": "Giant candy cane kit", "buy": 1275, "kind": "kit", "build": "candy_cane"},
	"kit_reindeer": {"name": "Reindeer statue kit", "buy": 5100, "kind": "kit", "build": "reindeer"},
	"kit_hay_bale": {"name": "Hay bale kit", "buy": 850, "kind": "kit", "build": "hay_bale"},
	"kit_coop": {"name": "Chicken coop kit", "buy": 10200, "kind": "kit", "build": "coop"},
	"kit_trough": {"name": "Water trough kit", "buy": 3400, "kind": "kit", "build": "trough"},
	# fish (ice fishing on Frosty Pond)
	"fish_minnow": {"name": "Snow minnow", "sell": 400, "kind": "fish"},
	"fish_perch": {"name": "Frost perch", "sell": 900, "kind": "fish"},
	"fish_trout": {"name": "Icy trout", "sell": 1800, "kind": "fish"},
	"fish_pike": {"name": "Northern pike", "sell": 3200, "kind": "fish"},
	"fish_rainbow": {"name": "Glacier rainbow trout", "sell": 5500, "kind": "fish"},
	"fish_golden": {"name": "Golden Jingle Carp", "sell": 15000, "kind": "fish"},
	"junk_mitten": {"name": "Soggy mitten", "sell": 50, "kind": "fish"},
	"junk_boot": {"name": "Old snow boot", "sell": 50, "kind": "fish"},
	# supplies
	"feed": {"name": "Animal feed", "buy": 1000, "kind": "supply"},
	# food (eaten on purchase)
	"cocoa": {"name": "Hot cocoa", "buy": 400, "kind": "food", "food": 15, "energy": 25},
	"cider": {"name": "Warm apple cider", "buy": 400, "kind": "food", "food": 10, "energy": 25},   # The Hollow Note (cave)
	"root_beer": {"name": "Root beer", "buy": 200, "kind": "food", "food": 10, "energy": 15},     # The Hollow Note (cave)
	"burger": {"name": "Ranch burger", "buy": 900, "kind": "food", "food": 55, "energy": 5},
	"pie": {"name": "Pumpkin pie", "buy": 700, "kind": "food", "food": 40, "energy": 10},
	"sandwich": {"name": "Turkey sandwich", "buy": 600, "kind": "food", "food": 35, "energy": 10},
	"soup": {"name": "Hot veggie soup", "buy": 500, "kind": "food", "food": 25, "energy": 20},
	"gingerbread": {"name": "Gingerbread cookie", "buy": 200, "kind": "food", "food": 10, "energy": 15},
	# toy gear from Bonk & Bramble Outfitters (combat seat; prices, reach and so on live in CombatGear)
	"w_noodle": {"name": "Foam Noodle", "kind": "weapon"},
	"w_gloves": {"name": "Boxing Gloves", "kind": "weapon"},
	"w_pan": {"name": "Frying Pan", "kind": "weapon"},
	"w_lid": {"name": "Pot-Lid Shield", "kind": "weapon"},
	"w_bat": {"name": "Wooden Bat", "kind": "weapon"},
	"w_sling": {"name": "Slingshot", "kind": "weapon"},
	"w_blaster": {"name": "Snowball Blaster", "kind": "weapon"},
	"w_horn": {"name": "Air Horn", "kind": "weapon"},
	# --- guns seat --- the gun rack and ammo boxes at Bonk & Bramble (numbers live in GunDefs)
	"g_pistol": {"name": "Snowcap Auto", "kind": "weapon"},
	"g_revolver": {"name": "Peacemaker Six", "kind": "weapon"},
	"g_lever": {"name": "Frontier Lever Rifle", "kind": "weapon"},
	"g_double": {"name": "Twin Holly Coach Gun", "kind": "weapon"},
	"g_pump": {"name": "Thunder Pump 12", "kind": "weapon"},
	"g_scoped": {"name": "Longhorn Scout", "kind": "weapon"},
	"g_flare": {"name": "Northstar Flare Pistol", "kind": "weapon"},
	"g_spud": {"name": "Spud Thumper", "kind": "weapon"},
	"g_rocket": {"name": "Jolly Starburst Launcher", "kind": "weapon"},
	"am_pistol": {"name": "Pistol rounds", "kind": "weapon"},
	"am_rifle": {"name": "Rifle rounds", "kind": "weapon"},
	"am_shell": {"name": "Shotgun shells", "kind": "weapon"},
	"am_flare": {"name": "Signal flares", "kind": "weapon"},
	"am_spud": {"name": "Seed potatoes (ammo)", "kind": "weapon"},
	"am_rocket": {"name": "Starburst rockets", "kind": "weapon"},
	# --- full version, step 0 --- new things of docs/full/GAME_DESIGN.md (section 17). No shop sells or buys
	# them and nothing gives them yet: each builder switches its own on. "sell" = the best shop's price
	# (Defs.FULL_BEST_SHOP says which shop). Kinds: material, loot, product, meal, meat, hide.
	"log": {"name": "Log", "sell": 500, "kind": "material"},
	"firewood": {"name": "Firewood", "buy": 500, "sell": 400, "kind": "material"},
	"metal": {"name": "Metal sheet", "buy": 1000, "sell": 500, "kind": "material"},
	"scrap": {"name": "Scrap", "sell": 400, "kind": "loot"},
	"antique": {"name": "Antique", "sell": 4000, "sell_max": 12000, "kind": "loot"},
	"old_coin": {"name": "Old coin", "sell": 2500, "kind": "loot"},
	"honey": {"name": "Honey jar", "sell": 4500, "kind": "product"},
	"cheese": {"name": "Cheese wheel", "sell": 9500, "kind": "product"},
	"goat_cheese": {"name": "Goat cheese wheel", "sell": 12000, "kind": "product"},
	"stew": {"name": "Ranch stew", "sell": 4000, "kind": "meal"},
	"meat_venison": {"name": "Venison cut", "sell": 2200, "kind": "meat"},
	"meat_boar": {"name": "Boar cut", "sell": 2400, "kind": "meat"},
	"meat_pork": {"name": "Pork cut", "sell": 2400, "kind": "meat"},
	"meat_mutton": {"name": "Mutton cut", "sell": 2400, "kind": "meat"},
	"meat_goat": {"name": "Goat cut", "sell": 2400, "kind": "meat"},
	"meat_beef": {"name": "Beef cut", "sell": 4800, "kind": "meat"},
	"smoked_venison": {"name": "Smoked venison", "sell": 3500, "kind": "meat"},
	"smoked_boar": {"name": "Smoked boar", "sell": 3800, "kind": "meat"},
	"smoked_pork": {"name": "Smoked pork", "sell": 3800, "kind": "meat"},
	"smoked_mutton": {"name": "Smoked mutton", "sell": 3800, "kind": "meat"},
	"smoked_goat": {"name": "Smoked goat", "sell": 3800, "kind": "meat"},
	"smoked_beef": {"name": "Smoked beef", "sell": 7700, "kind": "meat"},
	"bird_hen": {"name": "Dressed hen", "sell": 4500, "kind": "meat"},
	"bird_duck": {"name": "Dressed duck", "sell": 7000, "kind": "meat"},
	"bird_turkey": {"name": "Dressed turkey", "sell": 29000, "kind": "meat"},
	"dressed_hare": {"name": "Dressed hare", "sell": 1400, "kind": "meat"},
	"hide_deer": {"name": "Deer hide", "sell": 4000, "kind": "hide"},
	"hide_cow": {"name": "Cow hide", "sell": 6000, "kind": "hide"},
	"hide_pig": {"name": "Pig hide", "sell": 3000, "kind": "hide"},
	"hide_boar": {"name": "Boar hide", "sell": 3000, "kind": "hide"},
	"hide_small": {"name": "Sheep or goat hide", "sell": 2500, "kind": "hide"},
	"pelt_hare": {"name": "Hare pelt", "sell": 1000, "kind": "hide"},
	"pelt_wolf": {"name": "Wolf pelt", "sell": 7000, "kind": "hide"},
	"pelt_dog": {"name": "Wild dog pelt", "sell": 3000, "kind": "hide"},
	"antlers": {"name": "Antlers", "sell": 3500, "kind": "hide"},
	# --- hunt seat --- a quarter not yet cut up: The Honest Cut pays 80 % of the cuts in it (FULL_QUARTER_SHARE)
	"quarter_deer": {"name": "Deer quarter", "sell": 3520, "kind": "meat"},
	"quarter_boar": {"name": "Boar quarter", "sell": 3840, "kind": "meat"},
	"quarter_pig": {"name": "Pork quarter", "sell": 7680, "kind": "meat"},
	"quarter_sheep": {"name": "Mutton quarter", "sell": 1920, "kind": "meat"},
	"quarter_goat": {"name": "Goat quarter", "sell": 1920, "kind": "meat"},
	"quarter_cow": {"name": "Beef quarter", "sell": 7680, "kind": "meat"},
	"quarter_steer": {"name": "Steer quarter", "sell": 23040, "kind": "meat"},
	# --- farm seat --- the poultry crate (a hand item; scripts/ext/farm/farm_hands.gd)
	"poultry_crate": {"name": "Poultry crate", "buy": 1500, "kind": "gear"},
	"live_bird": {"name": "Hen", "kind": "gear"},
}

## Ice fishing: [item, weight]. The Golden Jingle Carp bites three times as often at night.
const FISH_TABLE := [["fish_minnow", 40.0], ["fish_perch", 28.0], ["fish_trout", 16.0], ["fish_pike", 8.0], ["fish_rainbow", 4.0], ["fish_golden", 1.2], ["junk_mitten", 5.0], ["junk_boot", 3.0]]


static func roll_fish(night: bool, r: float) -> String:
	var total := 0.0
	for f in FISH_TABLE:
		total += float(f[1]) * (3.0 if night and f[0] == "fish_golden" else 1.0)
	var x := clampf(r, 0.0, 0.9999) * total
	for f in FISH_TABLE:
		x -= float(f[1]) * (3.0 if night and f[0] == "fish_golden" else 1.0)
		if x < 0.0:
			return f[0]
	return "fish_minnow"


const SEED_ORDER: Array[String] = ["seed_carrot", "seed_potato", "seed_cabbage", "seed_wheat", "seed_xmas_tree"]

const CROPS := {
	# hours = in-game hours per growth stage (1 in-game hour = 1 real minute)
	"carrot": {"name": "Carrot", "hours": 3.0, "yield": 3, "item": "carrot", "xp": 5},
	"potato": {"name": "Potato", "hours": 4.0, "yield": 4, "item": "potato", "xp": 5},
	"cabbage": {"name": "Cabbage", "hours": 5.0, "yield": 2, "item": "cabbage", "xp": 6},
	"wheat": {"name": "Winter wheat", "hours": 3.0, "yield": 3, "item": "wheat", "xp": 4},
	"xmas_tree": {"name": "Christmas tree", "hours": 8.0, "yield": 1, "item": "xmas_tree", "xp": 20, "carry": true},
}

const ANIMALS := {
	"chicken": {"name": "Chicken", "buy": 6000, "sell": 3500, "product": "egg", "every_h": 6.0, "speed": 1.4, "pen": "chicken"},
	"cow": {"name": "Cow", "buy": 60000, "sell": 42000, "product": "milk", "every_h": 10.0, "speed": 0.9, "pen": "cow"},
	"goat": {"name": "Goat", "buy": 25000, "sell": 18000, "product": "goat_milk", "every_h": 8.0, "speed": 1.2, "pen": "cow", "char": "goat", "stroll": 0.55},   # --- art seat --- "char": the animated body (HumanBody.MODELS), like the cow; "stroll": she walks in the pen and trots only when hurried
	"duck": {"name": "Duck", "buy": 9000, "sell": 5500, "product": "duck_egg", "every_h": 8.0, "speed": 0.8, "pen": "chicken", "size": 1.1, "scale": 1.1, "gait": 26.0, "swing": 0.75, "peck": true, "collect": "Collect the duck egg", "waiting": "Duck (no egg yet...)"},
	"sheep": {"name": "Sheep", "buy": 18000, "sell": 12500, "product": "wool", "every_h": 12.0, "speed": 0.9, "pen": "cow", "size": 1.25, "scale": 1.25, "gait": 14.5, "swing": 0.62, "collect": "Shear the sheep", "waiting": "Sheep (wool growing back...)"},
	"pig": {"name": "Pig", "buy": 12000, "sell": 12000, "sell_grown": 40000, "product": "", "grow_days": 2, "speed": 1.1, "pen": "pig"},
	"turkey": {"name": "Turkey", "buy": 8000, "sell": 8000, "sell_grown": 22000, "product": "", "grow_days": 1, "speed": 1.2, "pen": "chicken"},
	"steer": {"name": "Steer", "buy": 40000, "sell": 40000, "sell_grown": 95000, "product": "", "grow_days": 4, "speed": 0.9, "pen": "cow", "char": "cow", "breeds": false},   # --- farm seat --- a beef calf raised for meat (8.3); the cow's body until the art seat makes its own
}

const SHOPS := {
	"general": {"name": "Holly's General & Seed", "sells": ["seed_carrot", "seed_potato", "seed_cabbage", "seed_wheat", "seed_xmas_tree", "kit_fence", "kit_hay_bale", "kit_xmas_tree_deco", "kit_snowman", "kit_presents", "kit_candy_cane", "kit_reindeer", "kit_light_pole", "kit_lantern"], "buys": ["wheat", "wool", "junk_mitten", "junk_boot"], "tip": "The everything-store: a bite to eat, seeds and feed, Christmas decorations. We also buy wheat, wool and odd things you fish up."},
	"stand": {"name": "Your Ranch Stand", "sells": [], "buys": ["carrot", "potato", "cabbage", "wheat", "egg", "duck_egg", "milk", "goat_milk", "wool", "xmas_tree", "fish_minnow", "fish_perch", "fish_trout", "fish_pike", "fish_rainbow", "fish_golden", "junk_mitten", "junk_boot"], "price": 0.6},
	"diner": {"name": "Jingle Diner", "sells": ["cocoa", "burger", "pie"], "buys": ["egg", "duck_egg", "milk", "potato", "fish_perch", "fish_trout", "fish_pike"], "tip": "The kitchen buys eggs, milk, potatoes and fresh fish - bring crates in your vehicle."},
	"livestock": {"name": "Bramble Livestock & Feed", "sells": ["feed"], "buys": ["wheat"], "animals": ["chicken", "duck", "turkey", "pig", "sheep", "goat", "cow", "steer"]},
	"dealer": {"name": "Sleighway Motors", "vehicles": true},
	"hardware": {"name": "Nailed It Hardware", "sells": ["wood", "stone", "kit_fence", "kit_light_pole", "kit_lantern", "kit_xmas_tree_deco", "kit_snowman", "kit_presents", "kit_candy_cane", "kit_reindeer", "kit_hay_bale", "kit_coop", "kit_trough"], "buys": [], "tip": "Wood and stone for building, kits for decorating. Press T on your ranch to open the build menu."},
	"market": {"name": "FreshMart Supermarket", "sells": ["sandwich", "soup", "gingerbread", "cocoa"], "buys": ["carrot", "potato", "cabbage", "egg", "duck_egg", "milk", "goat_milk", "wool", "fish_minnow", "fish_perch", "fish_trout", "fish_pike", "fish_rainbow", "fish_golden"]},
	"clinic": {"name": "Doc Hazel's Clinic", "clinic": true},
	"garage": {"name": "Wrench & Wreath Auto Parts", "garage": true},
	"realty": {"name": "Snowdrift Realty"},
	"casino": {"name": "Tumbletop Toys"},
	"clothes": {"name": "Cozy Threads", "creator": true},
	"bank": {"name": "Old Town Savings Bank", "bank": true},
	"gas": {"name": "Snowcap Gas", "gas": true},
	"coffee": {"name": "The Mitten Cup", "sells": ["cocoa", "gingerbread", "pie"], "buys": [], "tip": "Sit by the fire with a hot cocoa - every sofa and chair is a real seat."},
}

## Vehicles (all brands fictional). com_y = centre of mass height (higher = tippier).
const VEHICLES := {
	"puddle": {"name": "Puddlejumper Mini", "model": "res://assets/models/kenney/car-kit/hatchback-sports.glb", "price": 450000,
		"mass": 900.0, "engine": 14000.0, "top_speed": 38.5, "grip": 1.15, "rear_grip": 1.0, "drift": 0.55, "com_y": 0.55, "anti_roll": 0.25,
		"wheel_radius": 0.32, "wheelbase": 2.0, "track": 1.35, "susp_rest": 0.45, "stiffness": 32.0, "damping": 3.2, "drive": "fwd", "seats": 2, "tippy": true, "steer": 0.62, "cargo": 2},
	"bramble": {"name": "Bramble Ranchhand Pickup", "model": "res://assets/models/kenney/car-kit/truck.glb", "price": 900000,
		"mass": 1700.0, "engine": 26000.0, "top_speed": 42.0, "grip": 1.05, "rear_grip": 0.9, "drift": 0.45, "com_y": 0.35, "anti_roll": 0.5,
		"wheel_radius": 0.42, "wheelbase": 2.9, "track": 1.7, "susp_rest": 0.55, "stiffness": 30.0, "damping": 3.0, "drive": "rwd", "seats": 4, "steer": 0.55, "cargo": 6},
	"comet": {"name": "Comet Family Sedan", "model": "res://assets/models/kenney/car-kit/sedan.glb", "price": 700000,
		"mass": 1300.0, "engine": 21000.0, "top_speed": 48.5, "grip": 1.1, "rear_grip": 0.95, "drift": 0.5, "com_y": 0.25, "anti_roll": 0.55,
		"wheel_radius": 0.36, "wheelbase": 2.6, "track": 1.55, "susp_rest": 0.45, "stiffness": 34.0, "damping": 3.4, "drive": "rwd", "seats": 4, "steer": 0.58},
	"zephyr": {"name": "Zephyr GT Coupe", "model": "res://assets/models/kenney/car-kit/sedan-sports.glb", "price": 1800000,
		"mass": 1250.0, "engine": 26000.0, "top_speed": 61.0, "grip": 1.2, "rear_grip": 0.9, "drift": 0.6, "com_y": 0.2, "anti_roll": 0.6,
		"wheel_radius": 0.36, "wheelbase": 2.6, "track": 1.6, "susp_rest": 0.4, "stiffness": 40.0, "damping": 3.8, "drive": "rwd", "seats": 2, "steer": 0.6},
	"hauler": {"name": "Hauler Box Van", "model": "res://assets/models/kenney/car-kit/delivery.glb", "price": 1100000,
		"mass": 2200.0, "engine": 27500.0, "top_speed": 37.0, "grip": 1.0, "rear_grip": 0.95, "drift": 0.35, "com_y": 0.6, "anti_roll": 0.45,
		"wheel_radius": 0.42, "wheelbase": 3.0, "track": 1.7, "susp_rest": 0.55, "stiffness": 30.0, "damping": 3.0, "drive": "rwd", "seats": 2, "steer": 0.5},
	"snowdrift": {"name": "Snowdrift Family Van", "model": "res://assets/models/kenney/car-kit/van.glb", "price": 1000000,
		"mass": 1900.0, "engine": 25000.0, "top_speed": 41.5, "grip": 1.05, "rear_grip": 0.95, "drift": 0.4, "com_y": 0.55, "anti_roll": 0.5,
		"drive": "rwd", "seats": 6, "steer": 0.52, "cargo": 4},
	"flatbed": {"name": "Bramble Flatbed Hauler", "model": "res://assets/models/kenney/car-kit/delivery-flat.glb", "price": 1400000,
		"mass": 2400.0, "engine": 30000.0, "top_speed": 37.0, "grip": 1.0, "rear_grip": 0.95, "drift": 0.35, "com_y": 0.4, "anti_roll": 0.5,
		"drive": "rwd", "seats": 2, "steer": 0.5, "cargo": 10},
	"tumbleweed": {"name": "Tumbleweed Tractor", "model": "res://assets/models/kenney/car-kit/tractor.glb", "price": 800000,
		"mass": 2200.0, "engine": 19000.0, "top_speed": 17.0, "grip": 1.3, "rear_grip": 1.3, "drift": 0.15, "com_y": 0.6, "anti_roll": 0.6,
		"drive": "awd", "seats": 1, "steer": 0.6, "cargo": 2},
	"gizmo": {"name": "Gizmo Go-Kart", "model": "res://assets/models/kenney/car-kit/kart-oobi.glb", "price": 250000,
		"mass": 350.0, "engine": 5600.0, "top_speed": 29.5, "grip": 1.25, "rear_grip": 1.0, "drift": 0.6, "com_y": 0.0, "anti_roll": 0.35,
		"drive": "rwd", "seats": 1, "tippy": true, "steer": 0.7, "cargo": 1, "hide": ["character"]},
	"frosty": {"name": "Frostbite Snowmobile", "model": "res://assets/models/vehicles/snowmobile.glb", "price": 600000,
		"mass": 450.0, "engine": 8000.0, "top_speed": 36.0, "grip": 1.1, "rear_grip": 0.9, "drift": 0.65, "com_y": 0.05, "anti_roll": 0.4,
		"drive": "rwd", "seats": 2, "steer": 0.6, "cargo": 1, "surf": {"snow": 1.45, "ice": 1.6, "asphalt": 0.75, "dirt": 0.9}},
	"sled": {"name": "Wooden Sled", "model": "res://assets/models/vehicles/sled.glb", "price": 15000, "scale": 2.6,
		"mass": 90.0, "engine": 320.0, "top_speed": 31.0, "grip": 0.75, "rear_grip": 0.6, "drift": 0.7, "com_y": -0.3, "anti_roll": 0.6,
		"drive": "awd", "seats": 1, "steer": 0.5, "cargo": 0, "hidden_wheels": true, "wheel_layout": [0.17, 0.36, 0.05], "roll": 0.015, "seat_y": -0.15,
		"surf": {"snow": 1.0, "ice": 1.0, "asphalt": 0.5, "dirt": 0.6}},
	"woolly": {"name": "Woolly Trail SUV", "model": "res://assets/models/kenney/car-kit/suv.glb", "price": 1300000,
		"mass": 1800.0, "engine": 27500.0, "top_speed": 46.0, "grip": 1.15, "rear_grip": 1.05, "drift": 0.4, "com_y": 0.45, "anti_roll": 0.5,
		"wheel_radius": 0.42, "wheelbase": 2.7, "track": 1.65, "susp_rest": 0.55, "stiffness": 30.0, "damping": 3.0, "drive": "awd", "seats": 4, "steer": 0.55},
	# --- project-made models (art_src/scripts/vehicles/), modelled in metres: scale 1.0 ---
	"jamboree": {"name": "Jamboree Party Bus", "model": "res://assets/models/vehicles/partybus.glb", "price": 1500000, "scale": 1.0,
		"mass": 3000.0, "engine": 31000.0, "top_speed": 33.0, "grip": 1.0, "rear_grip": 0.95, "drift": 0.3, "com_y": 0.45, "anti_roll": 0.55,
		"wheel_radius": 0.46, "wheelbase": 3.6, "track": 1.9, "drive": "rwd", "seats": 10, "steer": 0.5, "cargo": 6, "engine_pitch": 0.72,
		"seat_fit": [[-0.5, 1.02, -0.72], [0.5, 1.02, -0.72], [-0.5, 1.02, 0.06], [0.5, 1.02, 0.06], [-0.5, 1.02, 0.84], [0.5, 1.02, 0.84],
			[-0.5, 1.02, 1.62], [0.5, 1.02, 1.62], [-0.5, 1.02, 2.4], [0.5, 1.02, 2.4]],
		"cargo_bed": {"pos": Vector3(0, 2.45, 1.6), "size": Vector2(1.3, 1.9), "cols": 3, "rows": 4}},
	"rallycar": {"name": "Snowkicker Rally", "model": "res://assets/models/vehicles/rallycar.glb", "price": 2000000, "scale": 1.0,
		"mass": 1250.0, "engine": 28000.0, "top_speed": 66.0, "grip": 1.3, "rear_grip": 1.1, "drift": 0.45, "com_y": 0.32, "anti_roll": 0.6,
		"wheel_radius": 0.42, "wheelbase": 2.55, "track": 1.72, "susp_rest": 0.5, "stiffness": 34.0, "damping": 3.4, "drive": "awd", "seats": 2, "steer": 0.6, "cargo": 1,
		"engine_pitch": 1.1, "seat_fit": [[-0.42, 0.58, 0.08], [0.42, 0.58, 0.08]]},
	"driftcar": {"name": "Sideslip Drift Coupe", "model": "res://assets/models/vehicles/driftcar.glb", "price": 2200000, "scale": 1.0,
		"mass": 1200.0, "engine": 29000.0, "top_speed": 70.0, "grip": 1.2, "rear_grip": 0.88, "drift": 0.85, "com_y": 0.2, "anti_roll": 0.65,
		"wheel_radius": 0.39, "wheelbase": 2.62, "track": 1.82, "susp_rest": 0.4, "stiffness": 42.0, "damping": 4.0, "drive": "rwd", "seats": 2, "steer": 0.68, "cargo": 0,
		"engine_pitch": 1.18, "seat_fit": [[-0.42, 0.42, 0.12], [0.42, 0.42, 0.12]]},
	"dragcar": {"name": "Thunderclap Dragster", "model": "res://assets/models/vehicles/dragcar.glb", "price": 2600000, "scale": 1.0,
		"mass": 1100.0, "engine": 40000.0, "top_speed": 84.0, "grip": 1.05, "rear_grip": 1.3, "drift": 0.15, "com_y": 0.2, "anti_roll": 0.7,
		"wheel_radius": 0.56, "wheelbase": 3.02, "track": 1.86, "susp_rest": 0.4, "stiffness": 44.0, "damping": 4.2, "drive": "rwd", "seats": 1, "steer": 0.36, "cargo": 0,
		"engine_pitch": 0.9, "seat_fit": [[0.0, 0.44, 0.26]]},
	# --- planes seat --- aircraft are vehicles too (seats, fuel, saves, late join come from the car code); the row
	# carries the car keys other screens read, the flying numbers live in "plane" (see scripts/ext/planes/plane_rules.gd):
	# vs = stall speed m/s, thrust = standing pull N, v0 = speed where the propeller pulls nothing, bank/pitch in degrees,
	# boxes = solid parts [centre, size] in vehicle space (x right, y up, -z nose), tail = sits on a tailwheel.
	"skylark": {"name": "Skylark Bush Plane", "model": "res://assets/models/planes/bush.glb", "price": 2400000, "scale": 1.0,
		"mass": 600.0, "engine": 2500.0, "top_speed": 35.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.75, "anti_roll": 0.6,
		"drive": "rwd", "seats": 2, "steer": 0.5, "cargo": 2, "no_cabin": true,
		"cargo_bed": {"pos": Vector3(0, 1.0, 1.35), "size": Vector2(0.7, 0.8), "cols": 2, "rows": 2, "inside": true},   # crates ride in the baggage bay, out of sight
		"plane": {"vs": 14.0, "clmax": 1.45, "cl0": 0.40, "cla": 5.0, "cd0": 0.040, "ki": 0.060, "thrust": 2500.0, "v0": 62.0,
			"bank": 50.0, "roll_rate": 75.0, "pitch_rate": 26.0, "pitch_up": 26.0, "pitch_down": 22.0, "tail": true, "span": 10.7,
			"inertia": Vector3(1400, 2400, 1300), "brake": 4.5, "roll_res": 0.05, "soft": 1.0, "prop_r": 0.95, "climb_keep": 1.25,
			"cam_arm": 11.5, "cam_up": 2.3,
			"boxes": [[Vector3(0, 1.18, -1.61), Vector3(0.86, 0.76, 0.92)], [Vector3(0, 1.42, 0.35), Vector3(0.96, 1.44, 3.0)],
				[Vector3(0, 1.45, 3.0), Vector3(0.44, 0.7, 2.3)], [Vector3(0, 2.18, 0.35), Vector3(10.7, 0.24, 1.6)],
				[Vector3(0, 1.57, 3.8), Vector3(2.98, 0.08, 1.2)], [Vector3(0, 2.0, 3.9), Vector3(0.08, 1.3, 1.4)]]}},
	"swallow": {"name": "Barn Swallow", "model": "res://assets/models/planes/bush.glb", "price": 0, "scale": 1.0, "same_as": "skylark",
		"mass": 600.0, "engine": 2500.0, "top_speed": 35.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.75, "anti_roll": 0.6,
		"drive": "rwd", "seats": 2, "steer": 0.5, "cargo": 2, "no_cabin": true,
		"cargo_bed": {"pos": Vector3(0, 1.0, 1.35), "size": Vector2(0.7, 0.8), "cols": 2, "rows": 2, "inside": true},   # crates ride in the baggage bay, out of sight
		"plane": {"vs": 14.0, "clmax": 1.45, "cl0": 0.40, "cla": 5.0, "cd0": 0.040, "ki": 0.060, "thrust": 2500.0, "v0": 62.0,
			"bank": 50.0, "roll_rate": 75.0, "pitch_rate": 26.0, "pitch_up": 26.0, "pitch_down": 22.0, "tail": true, "span": 10.7,
			"inertia": Vector3(1400, 2400, 1300), "brake": 4.5, "roll_res": 0.05, "soft": 1.0, "prop_r": 0.95, "climb_keep": 1.25,
			"cam_arm": 11.5, "cam_up": 2.3,
			"boxes": [[Vector3(0, 1.18, -1.61), Vector3(0.86, 0.76, 0.92)], [Vector3(0, 1.42, 0.35), Vector3(0.96, 1.44, 3.0)],
				[Vector3(0, 1.45, 3.0), Vector3(0.44, 0.7, 2.3)], [Vector3(0, 2.18, 0.35), Vector3(10.7, 0.24, 1.6)],
				[Vector3(0, 1.57, 3.8), Vector3(2.98, 0.08, 1.2)], [Vector3(0, 2.0, 3.9), Vector3(0.08, 1.3, 1.4)]]}},
	"meadowlark": {"name": "Meadowlark Tourer", "model": "res://assets/models/planes/tourer.glb", "price": 4800000, "scale": 1.0,
		"mass": 1000.0, "engine": 3400.0, "top_speed": 48.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.75, "anti_roll": 0.6,
		"drive": "rwd", "seats": 4, "steer": 0.5, "cargo": 4, "no_cabin": true,
		"cargo_bed": {"pos": Vector3(0, 0.9, 1.5), "size": Vector2(1.0, 0.7), "cols": 2, "rows": 2, "inside": true},
		"plane": {"vs": 19.0, "clmax": 1.5, "cl0": 0.35, "cla": 5.0, "cd0": 0.032, "ki": 0.055, "thrust": 3400.0, "v0": 85.0,
			"bank": 45.0, "roll_rate": 60.0, "pitch_rate": 22.0, "pitch_up": 22.0, "pitch_down": 20.0, "tail": false, "span": 11.0,
			"inertia": Vector3(2200, 3600, 2000), "brake": 4.5, "roll_res": 0.04, "soft": 0.85, "prop_r": 0.9, "climb_keep": 1.3,
			"cam_arm": 13.0, "cam_up": 2.4, "wheel_yoke": true, "tip_pitch": -0.24, "tip_bank": 0.12,
			"boxes": [[Vector3(0, 1.03, -1.72), Vector3(0.96, 0.75, 0.95)], [Vector3(0, 1.33, 0.35), Vector3(1.44, 1.45, 3.2)],
				[Vector3(0, 1.25, 3.5), Vector3(0.6, 0.7, 3.1)], [Vector3(0, 2.15, 0.36), Vector3(11.0, 0.24, 1.62)],
				[Vector3(0, 1.42, 4.86), Vector3(3.44, 0.08, 1.2)], [Vector3(0, 2.0, 4.8), Vector3(0.08, 1.4, 1.7)]]}},
	# the story's plane (Barnaby's, the ranch's at the ending): a Meadowlark with six crate slots; the story seat places it
	"snowgoose": {"name": "Snow Goose", "model": "res://assets/models/planes/tourer.glb", "price": 0, "same_as": "meadowlark", "scale": 1.0,
		"mass": 1000.0, "engine": 3400.0, "top_speed": 48.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.75, "anti_roll": 0.6,
		"drive": "rwd", "seats": 4, "steer": 0.5, "cargo": 6, "no_cabin": true,
		"cargo_bed": {"pos": Vector3(0, 0.9, 1.5), "size": Vector2(1.0, 1.0), "cols": 2, "rows": 3, "inside": true},
		"plane": {"vs": 19.0, "clmax": 1.5, "cl0": 0.35, "cla": 5.0, "cd0": 0.032, "ki": 0.055, "thrust": 3400.0, "v0": 85.0,
			"bank": 45.0, "roll_rate": 60.0, "pitch_rate": 22.0, "pitch_up": 22.0, "pitch_down": 20.0, "tail": false, "span": 11.0,
			"inertia": Vector3(2200, 3600, 2000), "brake": 4.5, "roll_res": 0.04, "soft": 0.85, "prop_r": 0.9, "climb_keep": 1.3,
			"cam_arm": 13.0, "cam_up": 2.4, "wheel_yoke": true, "tip_pitch": -0.24, "tip_bank": 0.12,
			"boxes": [[Vector3(0, 1.03, -1.72), Vector3(0.96, 0.75, 0.95)], [Vector3(0, 1.33, 0.35), Vector3(1.44, 1.45, 3.2)],
				[Vector3(0, 1.25, 3.5), Vector3(0.6, 0.7, 3.1)], [Vector3(0, 2.15, 0.36), Vector3(11.0, 0.24, 1.62)],
				[Vector3(0, 1.42, 4.86), Vector3(3.44, 0.08, 1.2)], [Vector3(0, 2.0, 4.8), Vector3(0.08, 1.4, 1.7)]]}},
	"firefly": {"name": "Firefly Sport", "model": "res://assets/models/planes/sport.glb", "price": 6500000, "scale": 1.0,
		"mass": 700.0, "engine": 2560.0, "top_speed": 70.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.55, "anti_roll": 0.6,
		"drive": "rwd", "seats": 2, "steer": 0.5, "cargo": 1, "no_cabin": true,
		"cargo_bed": {"pos": Vector3(0, 0.8, 1.5), "size": Vector2(0.6, 0.5), "cols": 1, "rows": 1, "inside": true},
		"plane": {"vs": 24.0, "clmax": 1.4, "cl0": 0.30, "cla": 5.0, "cd0": 0.024, "ki": 0.06, "thrust": 2560.0, "v0": 120.0,
			"bank": 60.0, "roll_rate": 120.0, "pitch_rate": 32.0, "pitch_up": 30.0, "pitch_down": 28.0, "tail": false, "span": 7.6,
			"inertia": Vector3(900, 1500, 700), "brake": 5.0, "roll_res": 0.04, "soft": 0.75, "prop_r": 0.78, "climb_keep": 1.3,
			"cam_arm": 10.0, "cam_up": 1.9, "tip_pitch": -0.18, "tip_bank": 0.22, "airbrake": 0.05,
			"boxes": [[Vector3(0, 0.94, -1.51), Vector3(0.7, 0.85, 0.93)], [Vector3(0, 1.22, 0.35), Vector3(0.9, 1.43, 2.8)],
				[Vector3(0, 1.05, 2.75), Vector3(0.4, 0.6, 2.0)], [Vector3(0, 0.62, 0.27), Vector3(2.7, 0.22, 1.4)],
				[Vector3(2.55, 0.74, 0.22), Vector3(2.5, 0.2, 1.1), Vector3(0, 0, 0.087)], [Vector3(-2.55, 0.74, 0.22), Vector3(2.5, 0.2, 1.1), Vector3(0, 0, -0.087)],
				[Vector3(0, 1.2, 3.45), Vector3(2.54, 0.08, 1.0)], [Vector3(0, 1.6, 3.5), Vector3(0.08, 1.1, 1.2)]]}},
}

## Build mode decorations / ranch structures. light = counts for the "Light It Up" mission.
const BUILDS := {
	"fence": {"name": "Wooden fence (2 m)", "cost": 2000, "model": "res://assets/models/props/fence_wood.glb", "scale": 1.0, "collide": Vector3(2.1, 1.2, 0.3)},
	"light_pole": {"name": "String-light post", "cost": 3500, "light": true},
	"lantern": {"name": "Lantern post", "cost": 3000, "model": "res://assets/models/props/lamp_post_cartoon.glb", "scale": 1.0, "light": true},
	"xmas_tree_deco": {"name": "Decorated tree", "cost": 8000, "model": "res://assets/models/cartoon/kaykit-holiday-bits/christmas_tree_decorated.glb", "scale": 1.0, "light": true, "collide": Vector3(1.2, 4.0, 1.2)},
	"snowman": {"name": "Snowman", "cost": 2500, "model": "res://assets/models/props/snowman_cartoon.glb", "scale": 1.25, "collide": Vector3(1.2, 2.0, 1.2)},
	"presents": {"name": "Present pile", "cost": 3000, "model": "res://assets/models/props/gift_pile.glb", "scale": 1.3},
	"candy_cane": {"name": "Giant candy cane", "cost": 1500, "model": "res://assets/models/kenney/holiday-kit/candy-cane-red.glb", "scale": 2.5},
	"reindeer": {"name": "Reindeer statue", "cost": 6000, "model": "res://assets/models/kenney/holiday-kit/reindeer.glb", "scale": 2.0, "collide": Vector3(0.8, 1.6, 1.6)},
	"hay_bale": {"name": "Hay bale", "cost": 1000, "model": "res://assets/models/props/hay_bale.glb", "scale": 1.2, "collide": Vector3(1.4, 1.0, 1.0)},
	"coop": {"name": "Chicken coop", "cost": 12000, "model": "res://assets/models/props/chicken_coop.glb", "scale": 1.2, "collide": Vector3(2.2, 2.0, 2.2)},
	"trough": {"name": "Water trough", "cost": 4000, "model": "res://assets/models/props/water_trough.glb", "scale": 1.1, "collide": Vector3(1.8, 0.7, 0.8)},
}
const BUILD_ORDER: Array[String] = ["light_pole", "lantern", "xmas_tree_deco", "snowman", "presents", "candy_cane", "reindeer", "fence", "hay_bale", "coop", "trough"]
## How many crates each vehicle can haul (a Christmas tree takes one spot too).
const CARGO_CAP := {"puddle": 2, "bramble": 8, "comet": 4, "zephyr": 1, "hauler": 16, "snowdrift": 10, "flatbed": 14,
	"tumbleweed": 6, "gizmo": 1, "frosty": 2, "sled": 1, "woolly": 6}
## Garage upgrades (Wrench & Wreath Auto Parts, car must be parked there). Two levels each.
const UPGRADE_ORDER: Array[String] = ["engine", "tires", "suspension", "cargo", "festive"]
const UPGRADES := {
	"engine": {"name": "Engine", "levels": [
		{"label": "Tuned engine (+18% power, hood scoop)", "price": 150000},
		{"label": "Big-block V8 (+38% power, twin chrome exhaust)", "price": 400000}]},
	"tires": {"name": "Tires", "levels": [
		{"label": "Winter tires (better grip on snow)", "price": 80000},
		{"label": "Snow chains (great on snow and ice)", "price": 200000}]},
	"suspension": {"name": "Suspension", "levels": [
		{"label": "Sport suspension (tips over less)", "price": 100000},
		{"label": "Rally suspension (very planted)", "price": 220000}]},
	"cargo": {"name": "Cargo", "levels": [
		{"label": "Roof rack (+2 crates)", "price": 120000},
		{"label": "Heavy-duty hauling kit (+5 crates)", "price": 300000}]},
	"festive": {"name": "Festive kit", "levels": [
		{"label": "Reindeer antlers + glowing red nose", "price": 50000},
		{"label": "Roof string lights + grille wreath", "price": 120000}]},
}
const UPGRADE_CARGO := [0, 2, 5]

## Daily store stock (units) delivered at 04:00, and how much one stolen crate holds.
const RESTOCK_HOUR := 4.0
static func stock_size(item: String) -> int:
	var kind: String = ITEMS[item].kind if ITEMS.has(item) else ""
	match kind:
		"seed":
			return 6 if item == "seed_xmas_tree" else 30
		"supply":
			return 20
		"kit":
			return 4
		"food":
			return 8
		"material":   # --- build seat --- wood and stone for building: a good pile every morning
			return 80
	return 10


static func steal_bundle(item: String, left: int) -> int:
	var kind: String = ITEMS[item].kind if ITEMS.has(item) else ""
	var want := 5 if kind == "seed" else (3 if kind == "supply" else 1)
	if kind == "material":   # --- build seat --- wood and stone come off the shelf ten at a time
		want = 10
	return mini(want, left)


## Backpacks (Cozy Threads): slots -> price. Stash crates, food and fish with Z.
## --- items seat --- everyone has six pockets from the start; Cozy Threads sells the 9 and the 12 slot backpack.
const FULL_BACKPACK_START := 6
const FULL_BACKPACK_SIZES: Array[int] = [9, 12]


static func backpack_price(cap: int) -> int:
	if cap >= 12:   # --- items seat ---
		return int(FULL_PRICES["backpack_12"])
	if cap >= 9:
		return int(FULL_PRICES["backpack_9"])
	return 4000 if cap <= 3 else 9000


static func stashable(item: String) -> bool:
	if item.begins_with("item:"):   # --- items seat --- small things (seeds, eggs, cuts, scrap ...) fit in a backpack
		return ItemsCarry.stashable(item)
	return item.begins_with("goods:") or item.begins_with("food:")


## Cargo trucks drive the town roads all day with the stores' stock (loaded at 04:00).
## Each entry = the stores whose goods that truck carries; robbing it steals from their stock.
const CARGO_TRUCKS := [["general", "livestock"], ["hardware", "diner"], ["market", "general"]]
## The Sheriff: wanted stars (1-3) -> police cars on your tail. Busted = this fine + loot confiscated.
const MAX_WANTED := 3
static func bust_fine(stars: int) -> int:
	return 10000 * clampi(stars, 1, MAX_WANTED)


## Where each store's morning delivery pallet sits (next to the shop door).
static func pallet_pos(shop: String) -> Vector3:
	if MapPlan.rehoused(shop) and MapBuilder.SHOP_SPOTS_TODAY.has(shop):
		# --- rh2 seat --- a re-housed shop: today's pallet place carried onto its pad
		var ts: Array = MapBuilder.SHOP_SPOTS_TODAY[shop]
		var tf := float(ts[2])
		var tp := Vector3(float(ts[0]) - 6.5, 0, float(ts[1]) + 8.0) if tf == 0.0 else Vector3(float(ts[0]) - 8.0, 0, float(ts[1]) + tf * 1.5)
		var carried := MapPlan.from_today(shop, tp) * Vector3(1, 0, 1)
		# --- rh1 seat --- kept only when it lands on the pad behind the door line (FreshMart's carried place lay
		# 1.4 m into Main Street); otherwise the spot beside the door below
		var cl: Array = MapPlan.lot(String(MapPlan.place(shop).get("lot", shop))).get("face", [0.0, 1.0])
		var cd := MapPlan.door(shop)
		if (carried - Vector3(cd.x, 0.0, cd.z)).dot(Vector3(float(cl[0]), 0.0, float(cl[1]))) <= -1.2:
			return carried
	var sp: Array = MapBuilder.SHOP_SPOTS.get(shop, [0, 0, 1])
	if MapPlan.rehoused(shop):   # --- rh1 seat --- on the new map: on the shop's own pad, beside its door, off the street
		var pl := MapPlan.lot(String(MapPlan.place(shop).get("lot", shop)))
		var lf: Array = pl.get("face", [0.0, 1.0])
		var out := Vector3(float(lf[0]), 0.0, float(lf[1]))
		var side := Vector3(out.z, 0.0, -out.x)   # to the door's left, seen from the street
		var wide := float((pl.get("bld", {}) as Dictionary).get("w", 11.0))
		return MapPlan.door(shop) - out * 0.4 + side * (3.0 if wide < 16.0 else 6.5)
	var face := float(sp[2])
	if face == 0.0:
		return Vector3(float(sp[0]) - 6.5, 0, float(sp[1]) + 8.0)
	return Vector3(float(sp[0]) - 8.0, 0, float(sp[1]) + face * 1.5)


## Units of produce packed into one crate for the trip to market.
const CRATE_UNITS := 5


## "goods:seed_carrot:5" -> ["seed_carrot", 5]; anything else -> ["", 0]
static func parse_goods(bundle: String) -> Array:
	var p := bundle.split(":")
	if p.size() == 3 and p[0] == "goods" and ITEMS.has(p[1]):
		return [p[1], clampi(int(p[2]), 1, 999)]
	return ["", 0]


## Pretty name for whatever someone is carrying.
static func carry_name(c: String) -> String:
	if c.begins_with("goods:poultry_crate:") or c.begins_with("goods:live_bird:"):   # --- farm seat --- "a poultry crate (4 chickens)", "Pepper the chicken"
		return Game.cap_first(FarmMarket.crate_text(parse_goods(c)[1], c.begins_with("goods:live_bird:")).trim_prefix("a ").trim_prefix("an "))
	if c.begins_with("item:poultry_crate:") or c.begins_with("item:live_bird:"):   # --- farm seat --- the items seat's crate: say who is in it
		var fh := ItemsDefs.from_carry(c)
		if fh.size() >= 3 and int(fh[2]) > 0:
			return Game.cap_first(FarmMarket.crate_text(int(fh[2]), c.begins_with("item:live_bird:")).trim_prefix("a ").trim_prefix("an "))
	if c.begins_with("item:"):   # --- items seat ---
		return ItemsDefs.carry_text(c)
	if c.begins_with("goods:"):
		var g := parse_goods(c)
		return "%s x%d" % [item_name(g[0]), g[1]] if g[0] != "" else "a crate"
	if c.begins_with("food:"):
		var p := c.split(":")
		return item_name(p[1]) if p.size() > 1 and ITEMS.has(p[1]) else "food"
	return item_name(c).replace("Gift_sack", "Gift sack")


## Ranch rank needed to buy some vehicles (progression).
const RANK_REQ := {"zephyr": 3, "flatbed": 2, "hauler": 2, "woolly": 2, "frosty": 2}
const FEAST_NEEDS := {"egg": 6, "milk": 3, "potato": 4, "carrot": 4}

const START_WALLET := 250000  # $2,500
const START_LOAN := 2500000   # $25,000
const XP_PER_RANK := 100


static func item_name(id: String) -> String:
	if ITEMS.has(id):
		return ITEMS[id].name
	return id.capitalize()


## "6 eggs", "1 carrot", "4 potatoes", "3 bottles of milk" - for lists the player reads.
static func count_text(id: String, n: int) -> String:
	var nm := item_name(id)
	if not (nm.begins_with("Christmas") or nm.begins_with("Golden")):
		nm = nm.to_lower()
	if nm.ends_with("milk"):
		return "%d bottle%s of %s" % [n, "" if n == 1 else "s", nm]
	if nm.ends_with("seeds"):
		return "%d pack%s of %s" % [n, "" if n == 1 else "s", nm]
	if nm.ends_with("feed") or nm.ends_with("wool"):
		return "%d bag%s of %s" % [n, "" if n == 1 else "s", nm]
	if n == 1:
		return "1 " + nm
	for same in ["trout", "pike", "perch", "carp", "Carp", "sheep", "fish"]:
		if nm.ends_with(same):
			return "%d %s" % [n, nm]
	if nm.ends_with("o") or nm.ends_with("s") or nm.ends_with("sh") or nm.ends_with("ch"):
		return "%d %ses" % [n, nm]
	return "%d %ss" % [n, nm]


## What is in a carried crate, as a phrase: "a crate of 5 carrots", "the crate of 2 packs of carrot seeds".
static func crate_text(c: String, article: String = "a") -> String:
	if c.begins_with("goods:poultry_crate:") or c.begins_with("goods:live_bird:"):   # --- farm seat ---
		var pc := FarmMarket.crate_text(parse_goods(c)[1], c.begins_with("goods:live_bird:"))
		return pc if article == "a" else article + " " + pc.trim_prefix("a ").trim_prefix("an ")
	if c.begins_with("goods:"):
		var g := parse_goods(c)
		if g[0] != "":
			return "%s crate of %s" % [article, count_text(g[0], g[1])]
		return article + " crate"
	if c.begins_with("food:"):
		return article + " " + carry_name(c).to_lower()
	if ITEMS.has(c):
		var nm := item_name(c)
		if not (nm.begins_with("Christmas") or nm.begins_with("Golden")):
			nm = nm.to_lower()
		return article + " " + nm
	return article + " " + carry_name(c).to_lower()


## "a goat", "an alpaca" (for any word).
static func an(word: String) -> String:
	return ("an " if word.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + word


## ["eggs", "milk", "wool"] -> "eggs, milk and wool".
static func list_text(parts: Array, last: String = "and") -> String:
	if parts.is_empty():
		return ""
	if parts.size() == 1:
		return String(parts[0])
	var head: Array = parts.slice(0, parts.size() - 1)
	return "%s %s %s" % [", ".join(PackedStringArray(head)), last, String(parts[parts.size() - 1])]


# ---------------------------------------------------------------- animals (safe access)
## A species is ONE row in ANIMALS; everything else in the game reads it through these helpers,
## so a new row just works. Only "pen" must name a real pen (see Game.pen_of for the fallback).
## Optional fields: name, buy, sell, product, every_h, speed, pen, grow_days + sell_grown (raised
## for sale instead of a product), yield (products per collect), collect ("Shear the sheep"),
## wait ("wool not ready"), plural, flee (speed-up when a car comes), peck (true = pecks like a
## bird), sound (sfx id), scale (model size), char (animated body id), color + size (stand-in blob).
const ANIMAL_DEFAULTS := {"buy": 10000, "product": "", "every_h": 8.0, "speed": 1.1, "pen": "cow"}


## The row for a species with every missing field filled in (never crashes on an unknown type).
static func animal(type: String) -> Dictionary:
	var d: Dictionary = ANIMAL_DEFAULTS.duplicate()
	var row: Variant = ANIMALS.get(type)
	if row is Dictionary:
		d.merge(row, true)
	if not d.has("name"):
		d["name"] = type.capitalize()
	if not d.has("sell"):
		d["sell"] = int(int(d.buy) * 0.6)
	if d.has("grow_days") and not d.has("sell_grown"):
		d["sell_grown"] = int(int(d.buy) * 2.5)
	return d


## "goat", "alpaca" - the species name for the middle of a sentence.
static func animal_name(type: String) -> String:
	return String(animal(type).name).to_lower()


## "goats", "turkeys", "sheep", "ponies".
static func animal_plural(type: String) -> String:
	var d := animal(type)
	if d.has("plural"):
		return String(d.plural)
	var nm := String(d.name).to_lower()
	for same in ["sheep", "deer", "fish", "moose", "bison"]:
		if nm.ends_with(same):
			return nm
	if nm.ends_with("y") and nm.length() > 1 and not (nm.substr(nm.length() - 2, 1) in ["a", "e", "i", "o", "u"]):
		return nm.left(nm.length() - 1) + "ies"
	if nm.ends_with("s") or nm.ends_with("x") or nm.ends_with("ch") or nm.ends_with("sh"):
		return nm + "es"
	return nm + "s"


## The E prompt for an animal whose product is ready: "Milk the goat", "Collect egg", "Shear the sheep".
static func animal_collect_text(type: String) -> String:
	var d := animal(type)
	if String(d.get("collect", "")) != "":
		return String(d.collect)
	var prod := String(d.product)
	if prod == "":
		return ""
	var nm := animal_name(type)
	if prod.ends_with("milk"):
		return "Milk the " + nm
	if prod.contains("wool") or prod.contains("fleece"):
		return "Shear the " + nm
	return "Collect " + item_name(prod).to_lower()


## What an animal is busy with while there is nothing to collect: "laying...", "milk not ready".
static func animal_wait_text(type: String) -> String:
	var d := animal(type)
	if String(d.get("wait", "")) != "":
		return String(d.wait)
	# a full line such as "Sheep (wool growing back...)": the part in brackets is the wait text
	var full := String(d.get("waiting", ""))
	if full != "":
		var a := full.find("(")
		var b := full.rfind(")")
		return full.substr(a + 1, b - a - 1).strip_edges() if a >= 0 and b > a + 1 else full
	var prod := String(d.product)
	if prod == "":
		return "growing..." if d.has("grow_days") else ""
	if prod.contains("egg"):
		return "laying..."
	if prod.ends_with("milk"):
		return "milk not ready"
	return item_name(prod).to_lower() + " not ready"


## Species that are raised and sold when grown, in table order: ["pig", "turkey"].
static func grown_types() -> Array:
	var out: Array = []
	for t in ANIMALS:
		if (ANIMALS[t] as Dictionary).has("grow_days"):
			out.append(t)
	return out


## "pigs ($400 each) and turkeys ($220 each)" for the livestock yard's sell button.
static func grown_sale_text() -> String:
	var parts: Array = []
	for t in grown_types():
		parts.append("%s (%s each)" % [animal_plural(t), money(int(animal(t).sell_grown))])
	return list_text(parts)


## "pigs or turkeys".
static func grown_names_text(last: String = "or") -> String:
	var parts: Array = []
	for t in grown_types():
		parts.append(animal_plural(t))
	return list_text(parts, last)


## "carrot seeds", "pine saplings" (an item's name for "no ... left").
static func plural_name(id: String) -> String:
	var nm := item_name(id).to_lower()
	return nm if nm.ends_with("s") else nm + "s"


## "an egg", "a cabbage", "an old snow boot", "a Golden Jingle Carp".
static func a_name(id: String) -> String:
	var nm := item_name(id)
	if not (nm.begins_with("Golden") or nm.begins_with("Christmas")):
		nm = nm.to_lower()
	return ("an " if nm.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + nm


static func money(cents: int) -> String:
	var neg := cents < 0
	var d := absi(cents) / 100
	var s := str(d)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-$" if neg else "$") + out


# ======================================================================== the full version (step 0)
## Numbers of docs/full/GAME_DESIGN.md: section 17 (money, prices), 8.3 (animals), 9 and 13 (game, predators),
## 12 (vehicles). NOTHING in today's game reads the FULL_* tables: today's start (START_WALLET, START_LOAN),
## ANIMALS, SHOPS and VEHICLES are untouched, and each builder switches its own part over
## (start: money; farm: animals; hunt: game and meat; haul: slots and trailers; cozy: furniture;
## orders: best shops and stock). Prices are integer cents.
const FULL_START_WALLET := 25000       # $250 in the wallet on arrival
const FULL_COFFEE_TIN := 35000         # $350 in Grandpa's coffee tin (chapter 0)
const FULL_START_DEBT := 1000000       # the ranch debt: $10,000, no interest, no deadline (takes the place of START_LOAN)
const FULL_START_HOUR := 7.0           # a new ranch begins at 07:00
const FULL_ANIMAL_CAP := 60            # animals on the ranch in all (as today)
const FULL_ORDER_BONUS_MIN := 1.25     # an order pays 1.25 to 1.5 times the shop price
const FULL_ORDER_BONUS_MAX := 1.5
const FULL_EGG_ORDER := 13000          # Chef Juniper's first order: 12 eggs for $130
const FULL_SPECIAL := 1.5              # the diner's and the butcher's product of the day
const FULL_QUARTER_SHARE := 0.8        # a quarter sold uncut pays this share of the cuts in it
const FULL_CARCASS_SHARE := 0.6        # a whole carcass delivered on a pickup
const FULL_SMOKED := 1.6               # smoked cut = cut x this, to the dollar (the smoked_* rows in ITEMS hold the result)
const FULL_PLANKS_PER_LOG := 4
const FULL_SAW_FEE := 100              # Timberline Lumber Mill saws a log for $1
const FULL_DELIVERY_BIRDS := 2000      # "deliver it for me": per order of birds
const FULL_DELIVERY_BIG := 4000        # ... per big animal
const FULL_TRAILER_RENT := 2500        # the stock trailer, per game day
const FULL_PLANE_REPAIR := 250000      # chapter 6: plus 5 plane parts and 12 planks
const FULL_TRACTOR_PRICE := 350000     # Tumbleweed Tractor (today 800000)
const FULL_PICKUP_RESTORE := 40000     # Grandpa's pickup back to full power at Wrench & Wreath
const FULL_DINNER_REWARD := 200000     # chapter 7
const FULL_TABLE_EXTRA := 15000        # ... per fine extra on the winter table
const FULL_FESTIVAL_PURSE := 500000    # chapter 8
const FULL_WOLF_BOARD := 12000         # the ranger's board: drive 4 wolves off the pass

## Farm animals (8.3). buy / sell = alive; sell_grown = a raised animal alive; grow_days = raised for sale;
## baby_days = a newborn's days to grow up; yield = products per collect; cuts = wrapped cuts when butchered
## (4 quarters, cuts / 4 lines each) of the item "meat"; bird = one dressed bird instead of cuts;
## hide = what skinning gives; house = the kind of animal house it lives in (8.1).
const FULL_ANIMALS := {
	"chicken": {"name": "Hen", "buy": 6000, "sell": 3500, "product": "egg", "every_h": 6.0, "baby_days": 2, "bird": "bird_hen", "house": "coop"},
	"duck": {"name": "Duck", "buy": 9000, "sell": 5500, "product": "duck_egg", "every_h": 8.0, "baby_days": 2, "bird": "bird_duck", "house": "coop"},
	"turkey": {"name": "Turkey", "buy": 8000, "sell": 8000, "sell_grown": 22000, "grow_days": 1, "bird": "bird_turkey", "house": "coop"},
	"pig": {"name": "Pig", "buy": 12000, "sell": 12000, "sell_grown": 30000, "grow_days": 2, "cuts": 16, "meat": "meat_pork", "hide": "hide_pig", "house": "pig"},
	"sheep": {"name": "Sheep", "buy": 18000, "sell": 12500, "product": "wool", "every_h": 12.0, "baby_days": 2, "cuts": 4, "meat": "meat_mutton", "hide": "hide_small", "house": "small"},
	"goat": {"name": "Goat", "buy": 25000, "sell": 18000, "product": "goat_milk", "every_h": 8.0, "baby_days": 2, "cuts": 4, "meat": "meat_goat", "hide": "hide_small", "house": "small"},
	"cow": {"name": "Dairy cow", "buy": 65000, "sell": 45000, "product": "milk", "yield": 3, "every_h": 10.0, "baby_days": 3, "cuts": 8, "meat": "meat_beef", "hide": "hide_cow", "house": "cow"},
	"steer": {"name": "Steer", "buy": 40000, "sell": 40000, "sell_grown": 95000, "grow_days": 4, "breeds": false, "cuts": 24, "meat": "meat_beef", "hide": "hide_cow", "house": "cow"},
	"horse": {"name": "Horse", "buy": 240000, "sell": 170000, "sell_born": 240000, "baby_days": 4, "house": "stable", "ride": true, "keeps": true},
	"bees": {"name": "Bee colony", "buy": 15000, "product": "honey", "yield": 2, "every_h": 24.0, "breeds": false, "house": "hive", "keeps": true},
}

## Game and predators (9, 13). shots = body hits with a real gun (a careful shot counts double); cuts / meat /
## hide / bird as above; extra = one more item from some animals; predator = lives in a signed wild area,
## can be scared off or shot, gives a pelt and no meat.
const FULL_GAME := {
	"deer": {"name": "Deer", "shots": 2, "cuts": 8, "meat": "meat_venison", "hide": "hide_deer", "extra": "antlers"},
	"boar": {"name": "Wild boar", "shots": 3, "cuts": 8, "meat": "meat_boar", "hide": "hide_boar"},
	"hare": {"name": "Hare", "shots": 1, "bird": "dressed_hare", "hide": "pelt_hare"},
	"wolf": {"name": "Wolf", "shots": 3, "hide": "pelt_wolf", "predator": true},
	"dog": {"name": "Wild dog", "shots": 2, "hide": "pelt_dog", "predator": true},
}
## Animals per game day in each area (they return at 05:00).
const FULL_HERDS := {
	"whitetail_meadows": {"deer": 5, "hare": 4},
	"bear_woods": {"deer": 3, "boar": 2},
	"wolf_ridge": {"deer": 4, "boar": 2, "wolf": 4},
	"hollowbrook_streets": {"dog": 8},
}

## Where each product sells for its full price (shop ids: today's Defs.SHOPS ids plus FULL_SHOPS).
const FULL_BEST_SHOP := {
	"egg": ["diner", "market"], "duck_egg": ["market"], "milk": ["market", "diner"], "goat_milk": ["market"],
	"wool": ["general", "clothes"], "honey": ["general"], "cheese": ["market"], "goat_cheese": ["market"],
	"carrot": ["market"], "potato": ["market"], "cabbage": ["market"], "wheat": ["general"],
	"meat_venison": ["butcher"], "meat_boar": ["butcher"], "meat_pork": ["butcher"], "meat_mutton": ["butcher"],
	"meat_goat": ["butcher"], "meat_beef": ["butcher"],
	"smoked_venison": ["butcher"], "smoked_boar": ["butcher"], "smoked_pork": ["butcher"], "smoked_mutton": ["butcher"],
	"smoked_goat": ["butcher"], "smoked_beef": ["butcher"],
	"bird_hen": ["butcher"], "bird_duck": ["butcher"], "bird_turkey": ["butcher"], "dressed_hare": ["butcher"],
	"hide_deer": ["outfitters", "butcher"], "hide_cow": ["outfitters", "butcher"], "hide_pig": ["outfitters", "butcher"],
	"hide_boar": ["outfitters", "butcher"], "hide_small": ["outfitters", "butcher"], "pelt_hare": ["outfitters", "butcher"],
	"pelt_wolf": ["outfitters", "butcher"], "pelt_dog": ["outfitters", "butcher"], "antlers": ["outfitters"],
	"stew": ["diner"], "log": ["mill"], "wood": ["mill"], "firewood": ["mill"], "stone": ["hardware"],
	"scrap": ["hardware"], "metal": ["hardware"], "antique": ["toys", "general"], "old_coin": ["bank"],
}
## Shops and places that are new (or grow) in the full version. Not in SHOPS yet: their builders add them.
const FULL_SHOPS := {
	"butcher": {"name": "The Honest Cut"},
	"furniture": {"name": "Hearth & Home"},
	"mill": {"name": "Timberline Lumber Mill"},
	"outfitters": {"name": "Bonk & Bramble Outfitters"},
	"toys": {"name": "Tumbletop Toys"},
	"market_yard": {"name": "Bramble Livestock Market"},
	"airfield": {"name": "Northwind Airfield"},
	"gym": {"name": "Snowglove Gym"},
}

## Things bought that are not storage items: tools, gear, trailers and furniture ("f_..." = an item kind).
const FULL_PRICES := {
	"bucket": 800, "jerry_can": 2500, "lantern": 1200, "egg_crate": 1000, "poultry_crate": 1500, "lead_rope": 1500,
	"stock_rack": 12000, "cooler": 9000, "wheelbarrow": 4000, "axe": 3500, "steel_axe": 9000, "steel_hammer": 6000,
	"chainsaw": 45000, "backpack_9": 9000, "backpack_12": 22000,
	"trailer_stock": 180000, "trailer_flat": 120000, "trailer_big": 420000,
	"f_bedroll": 0, "f_bed": 12000, "f_bed_double": 22000, "f_bunk": 26000, "f_wood_stove": 15000, "f_cook_stove": 18000,
	"f_sofa": 16000, "f_armchair": 9000, "f_rocking_chair": 7000, "f_rug": 4000, "f_floor_lamp": 3500, "f_bedside_lamp": 2500,
	"f_table": 8000, "f_chair": 2500, "f_pantry": 9000, "f_chest": 6000, "f_cold_box": 14000, "f_wardrobe": 13000,
	"f_mirror": 6000, "f_radio": 7500, "f_bookshelf": 8500, "f_bath": 20000, "f_wash_stand": 7000, "f_porch_swing": 11000,
	"f_bench": 4500, "f_desk": 12000, "f_map_board": 5000, "f_trophy_shelf": 6000, "f_curtains": 2000, "f_wall_clock": 4000,
	"f_potted_fir": 1500, "f_frame": 1000, "f_welcome_mat": 800, "f_dog_bed": 3000, "f_workbench": 9000, "f_crate_shelf": 5000,
}
## The twelve furniture pieces that are a MUST (11.4).
const FULL_FURNITURE_MUST: Array[String] = ["f_wood_stove", "f_sofa", "f_armchair", "f_rug", "f_floor_lamp", "f_radio",
	"f_cook_stove", "f_table", "f_chair", "f_pantry", "f_bed", "f_chest"]

## Trailers (12.3): big / small = animals; slots = goods when no animals ride; logs = logs lying long.
const FULL_TRAILERS := {
	"trailer_stock": {"name": "Bramble Stockman Trailer", "price": 180000, "rent": 2500, "big": 2, "small": 4, "slots": 8},
	"trailer_flat": {"name": "Timberline Flatdeck Trailer", "price": 120000, "slots": 12, "logs": 8},
	"trailer_big": {"name": "Bramble Longhorn Trailer", "price": 420000, "big": 6, "small": 10},
}
## Item slots per vehicle type (12.2; "bramble_old" = Grandpa's Ranchhand) and which types can tow.
const FULL_SLOTS := {"bramble_old": 6, "bramble": 8, "flatbed": 14, "hauler": 16, "snowdrift": 10, "woolly": 6, "tumbleweed": 2, "comet": 4, "puddle": 2}
const FULL_TOWS: Array[String] = ["bramble_old", "bramble", "flatbed", "hauler", "snowdrift", "woolly", "tumbleweed"]
## How many of a pile kind fit in one slot (anything else: 1 per slot; a heavy item takes 2 slots) and in one pile.
const FULL_SLOT_HOLDS := {"wood": 8, "log": 2, "stone": 6, "metal": 6, "feed": 2}
const FULL_PILE_MAX := {"wood": 40, "log": 12, "stone": 30, "metal": 30, "feed": 10, "crate": 9}
## Daily shop stock at 04:00 (17.3): goods, and animals at the livestock market.
const FULL_STOCK := {"feed": 20, "wood": 80, "stone": 80, "metal": 40, "bucket": 6, "lantern": 12, "poultry_crate": 6}
const FULL_ANIMAL_STOCK := {"chicken": 12, "duck": 6, "turkey": 6, "pig": 6, "sheep": 4, "goat": 4, "cow": 3, "steer": 4, "horse": 1}


## What a butchered animal or game animal brings at the best shops: cuts (or the dressed bird) plus the hide.
static func full_butcher_value(row: Dictionary) -> int:
	var total := 0
	if row.has("bird") and ITEMS.has(row.bird):
		total += int(ITEMS[row.bird].sell)
	if row.has("meat") and ITEMS.has(row.meat):
		total += int(row.get("cuts", 0)) * int(ITEMS[row.meat].sell)
	if row.has("hide") and ITEMS.has(row.hide):
		total += int(ITEMS[row.hide].sell)
	return total


## Rule checks on the full version's numbers (empty = pass).
static func full_selftest() -> Array:
	var bad: Array = []
	for id: String in FULL_BEST_SHOP:
		if not ITEMS.has(id) or int(ITEMS[id].get("sell", 0)) <= 0:
			bad.append("full numbers: '%s' has a best shop but no sell price" % id)
	for table: Dictionary in [FULL_ANIMALS, FULL_GAME]:
		for type: String in table:
			var row: Dictionary = table[type]
			for key: String in ["meat", "hide", "bird", "extra", "product"]:
				if row.has(key) and not ITEMS.has(String(row[key])):
					bad.append("full numbers: %s gives '%s', which is not an item" % [type, String(row[key])])
	# the money rule of 8.3: a bought grown animal butchered at once always loses money; a raised one pays
	# more butchered than alive, and more alive than it cost
	for type: String in FULL_ANIMALS:
		var row: Dictionary = FULL_ANIMALS[type]
		var meat := full_butcher_value(row)
		if meat == 0:
			continue
		if row.has("grow_days"):
			if not (int(row.buy) < int(row.sell_grown) and int(row.sell_grown) < meat):
				bad.append("full numbers: a raised %s must pay buy < alive < butchered (%d, %d, %d)" % [type, int(row.buy), int(row.sell_grown), meat])
		elif meat >= int(row.buy):
			bad.append("full numbers: a bought %s butchered at once must lose money (%d against %d)" % [type, meat, int(row.buy)])
	for id: String in ITEMS:
		if id.begins_with("smoked_"):
			var cut := "meat_" + id.trim_prefix("smoked_")
			if not ITEMS.has(cut) or absi(int(ITEMS[id].sell) - int(round(float(ITEMS[cut].sell) * FULL_SMOKED))) > 50:
				bad.append("full numbers: %s is not %.1f times its cut" % [id, FULL_SMOKED])
	for id: String in FULL_FURNITURE_MUST:
		if not FULL_PRICES.has(id):
			bad.append("full numbers: furniture '%s' has no price" % id)
	for t: String in FULL_TOWS:
		if not FULL_SLOTS.has(t):
			bad.append("full numbers: '%s' tows but has no slot count" % t)
	if FULL_START_WALLET + FULL_COFFEE_TIN < int(ITEMS["feed"].buy) + 4 * int(FULL_ANIMALS["chicken"].buy):
		bad.append("full numbers: the first town run (feed and four hens) must be affordable")
	return bad
