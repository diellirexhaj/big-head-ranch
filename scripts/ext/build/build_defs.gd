class_name BuildDefs
extends RefCounted
## Build seat: the tables. What a piece is, what it costs, the ready-made structures, the paint pots.
##
## THE GRID (one grid for everything): cells are CELL x CELL metres, storeys are STOREY metres high.
##   cell (ix, iz)   covers x = ix*CELL .. (ix+1)*CELL and z = iz*CELL .. (iz+1)*CELL
##   corner (ix, iz) is the cell's corner with the smallest x and z
##   edge X (ix, iz) runs from corner (ix, iz) to corner (ix+1, iz)   (the cell's north side)
##   edge Z (ix, iz) runs from corner (ix, iz) to corner (ix, iz+1)   (the cell's west side)
## A piece sits in a SLOT: a class (deck / room / edge X / edge Z / corner), a storey and a cell.
## One slot holds one piece, so two pieces can never overlap.

const CELL := 3.0
const STOREY := 2.8
const FLOOR_TOP := 0.14            # a floor's walking surface is this far above its storey line
const ROOF_RISE := 1.5             # a roof slope climbs this much across one cell

const MAX_PIECES := 600
const MAX_SITES := 16
const MAX_FENCE_RUN := 24          # fence pieces laid by one drawn line
const IX_OFF := 1024               # cell numbers -1024..1023 fit the key

# slot classes
const DECK := 0                    # floor, foundation or roof of a cell
const ROOM := 1                    # the space of a cell (stairs)
const EDGE_X := 2
const EDGE_Z := 3
const CORNER := 4

# piece types (numbers are saved: never renumber)
const FLOOR := 1
const WALL := 2
const WALL_DOOR := 3
const WALL_WINDOW := 4
const HALF_WALL := 5
const PILLAR := 6
const STAIRS := 7
const ROOF := 8
const ROOF_CORNER := 9
const ROOF_RIDGE := 10
const ROOF_FLAT := 11
const FENCE := 12
const GATE := 13

## kind: where it goes. units: how much material. looks: comes in log / plank / stone.
const PIECES := {
	FLOOR: {"id": "floor", "name": "Floor", "kind": "deck", "units": 2, "looks": true,
		"tip": "On the ground it is a foundation. Higher up it needs a wall or pillar underneath."},
	WALL: {"id": "wall", "name": "Wall", "kind": "edge", "units": 3, "looks": true,
		"tip": "Stands on the edge of a floor, or on the wall below."},
	WALL_DOOR: {"id": "wall_door", "name": "Wall with door", "kind": "edge", "units": 3, "looks": true,
		"tip": "The door opens and closes for everybody (E)."},
	WALL_WINDOW: {"id": "wall_window", "name": "Wall with window", "kind": "edge", "units": 3, "looks": true,
		"tip": "Lets you look out. Glows warm at night."},
	HALF_WALL: {"id": "half_wall", "name": "Railing", "kind": "edge", "units": 1, "looks": true,
		"tip": "A low wall for porches, balconies and stair landings."},
	PILLAR: {"id": "pillar", "name": "Pillar", "kind": "corner", "units": 1, "looks": true,
		"tip": "Holds up a floor or roof where there is no wall. Stands on the ground or on a floor."},
	STAIRS: {"id": "stairs", "name": "Stairs", "kind": "room", "units": 3, "looks": true,
		"tip": "Up one storey inside a single cell: walk in at the front, come out above the same spot. R turns the front."},
	ROOF: {"id": "roof", "name": "Roof slope", "kind": "deck", "units": 2, "looks": false,
		"tip": "Sits on top of walls. R turns the high side."},
	ROOF_CORNER: {"id": "roof_corner", "name": "Roof corner", "kind": "deck", "units": 2, "looks": false,
		"tip": "Where two roof slopes meet at a corner."},
	ROOF_RIDGE: {"id": "roof_ridge", "name": "Roof ridge", "kind": "deck", "units": 2, "looks": false,
		"tip": "A whole little gable for a building one cell wide."},
	ROOF_FLAT: {"id": "roof_flat", "name": "Flat roof", "kind": "deck", "units": 2, "looks": false,
		"tip": "A flat deck with a low rim. You can walk on it."},
	FENCE: {"id": "fence", "name": "Fence", "kind": "edge", "units": 1, "looks": false,
		"tip": "Click where it starts, click where it ends: posts and rails join up by themselves."},
	GATE: {"id": "gate", "name": "Fence gate", "kind": "edge", "units": 2, "looks": false,
		"tip": "Swings open and shut for everybody (E)."},
}
const PIECE_ORDER: Array[int] = [FLOOR, WALL, WALL_DOOR, WALL_WINDOW, HALF_WALL, PILLAR, STAIRS, ROOF, ROOF_CORNER, ROOF_RIDGE, ROOF_FLAT]
const FENCE_ORDER: Array[int] = [FENCE, GATE]

const LOOK_LOG := 0
const LOOK_PLANK := 1
const LOOK_STONE := 2
const LOOKS: Array[String] = ["Log", "Plank", "Stone"]

## Paint pots: a small calm palette. 0 = the bare material.
const PAINTS := [
	["Bare", Color(1, 1, 1)],
	["Barn red", Color("#b0483a")],
	["Sage", Color("#8fa582")],
	["Cream", Color("#f1e4c4")],
	["Slate blue", Color("#6f8499")],
	["Honey", Color("#dcab55")],
	["Spruce", Color("#44695a")],
	["Charcoal", Color("#5a5652")],
]

const MONEY_PER_UNIT := 200        # nails and fittings, cents per unit of material

## Ready-made ranch structures. size = footprint in metres (x, z) before turning; they stand on a 1.5 m grid.
## plan = money for marking out the site; wood / stone are brought to the site; work = hammer blows.
## does = what the finished building is good for (every line here is delivered by BuildExt and tested).
## (The ranch has a scenery tool shed and a well of its own: ours are the "workshop shed" and the "stone well".)
const STRUCTS := {
	"shed": {"name": "Workshop shed", "size": Vector2(4.5, 3.0), "plan": 8000, "wood": 12, "stone": 4, "work": 24,
		"does": "A proper workbench: every hammer blow on the ranch counts double."},
	"well": {"name": "Stone well", "size": Vector2(3.0, 3.0), "plan": 9000, "wood": 4, "stone": 14, "work": 26,
		"does": "Draw water (E): waters every planted plot at once, a few times a day."},
	"stall": {"name": "Market stall", "size": Vector2(4.5, 3.0), "plan": 12000, "wood": 14, "stone": 0, "work": 28,
		"does": "Your Ranch Stand pays 75% instead of 60% for everything you sell there."},
	"coop": {"name": "Big chicken house", "size": Vector2(6.0, 4.5), "plan": 20000, "wood": 24, "stone": 6, "work": 44,
		"does": "Room for 8 more birds in the chicken yard."},
	"greenhouse": {"name": "Greenhouse", "size": Vector2(6.0, 4.5), "plan": 26000, "wood": 18, "stone": 10, "work": 48,
		"does": "Seedlings start under glass: every crop on the ranch grows a quarter faster."},
	"stable": {"name": "Stable", "size": Vector2(9.0, 6.0), "plan": 34000, "wood": 40, "stone": 12, "work": 70,
		"does": "Room for 8 more animals in the cow pasture."},
	"garage": {"name": "Carport", "size": Vector2(6.0, 7.5), "plan": 30000, "wood": 30, "stone": 14, "work": 60,
		"does": "Parking under a roof: a car left inside overnight starts the day with a full tank."},
	"cabin": {"name": "Guest cabin", "size": Vector2(6.0, 6.0), "plan": 40000, "wood": 40, "stone": 18, "work": 80,
		"does": "Two warm beds for friends (E to sleep)."},
	# --- farm seat --- animal houses (docs/full/GAME_DESIGN.md 8.1): the outline is the whole fenced yard; what lives
	# there and how many is in scripts/ext/farm/farm_houses.gd, the look in farm_house_parts.gd
	"hen_house": {"name": "Chicken house with run", "size": Vector2(9.0, 9.0), "plan": 6000, "wood": 14, "stone": 2, "work": 20,
		"does": "Home for 12 hens, ducks or turkeys: a fenced run, feed and water troughs, nest boxes."},
	"pig_house": {"name": "Pig house with yard", "size": Vector2(9.0, 9.0), "plan": 10000, "wood": 16, "stone": 6, "work": 26,
		"does": "Home for 6 pigs: a sty, a yard with a mud wallow, feed and water troughs."},
	"stock_shed": {"name": "Small-stock shed with paddock", "size": Vector2(12.0, 12.0), "plan": 14000, "wood": 20, "stone": 6, "work": 30,
		"does": "Home for 8 goats and sheep: an open shed, a paddock, feed and water troughs."},
	"cow_shed": {"name": "Cow shed with paddock", "size": Vector2(15.0, 15.0), "plan": 24000, "wood": 30, "stone": 10, "work": 44,
		"does": "Home for 6 cows: an open shed with three bays, a paddock, feed and water troughs."},
}
const STRUCT_ORDER: Array[String] = ["shed", "well", "stall", "coop", "greenhouse", "stable", "garage", "cabin", "hen_house", "pig_house", "stock_shed", "cow_shed"]   # --- farm seat --- the four houses (numbers are saved: only ever add at the end)

const STAND_PRICE_WITH_STALL := 0.75
const CROP_SPEED_WITH_GREENHOUSE := 1.25
const PEN_BONUS := 8
const WELL_USES_PER_DAY := 3


static func piece(type: int) -> Dictionary:
	return PIECES.get(type, {})


static func is_piece(type: int) -> bool:
	return PIECES.has(type)


static func kind(type: int) -> String:
	return String(PIECES.get(type, {}).get("kind", ""))


static func has_looks(type: int) -> bool:
	return bool(PIECES.get(type, {}).get("looks", false))


## Walls that hold things up (a railing does not).
static func is_full_wall(type: int) -> bool:
	return type == WALL or type == WALL_DOOR or type == WALL_WINDOW


static func is_roof(type: int) -> bool:
	return type == ROOF or type == ROOF_CORNER or type == ROOF_RIDGE or type == ROOF_FLAT


## Decks you can stand a wall, a railing, a pillar or stairs on.
static func is_walkable_deck(type: int) -> bool:
	return type == FLOOR or type == ROOF_FLAT


static func opens(type: int) -> bool:
	return type == WALL_DOOR or type == GATE


## What one piece costs: {"money": cents, "wood": n, "stone": n}.
static func cost(type: int, look: int) -> Dictionary:
	var u := int(PIECES.get(type, {}).get("units", 1))
	var wood := u
	var stone := 0
	if has_looks(type):
		if look == LOOK_LOG:
			wood = u + 1
		elif look == LOOK_STONE:
			stone = u
			wood = 1 if (type == WALL_DOOR or type == WALL_WINDOW or type == STAIRS) else 0
	return {"money": u * MONEY_PER_UNIT, "wood": wood, "stone": stone}


## Taking a piece down again: all the material, half the money.
static func refund(type: int, look: int) -> Dictionary:
	var c := cost(type, look)
	c["money"] = int(c["money"]) / 2
	return c


static func cost_text(c: Dictionary) -> String:
	var parts: Array[String] = []
	if int(c.get("money", 0)) > 0:
		parts.append(Defs.money(int(c["money"])))
	if int(c.get("wood", 0)) > 0:
		parts.append("%d wood" % int(c["wood"]))
	if int(c.get("stone", 0)) > 0:
		parts.append("%d stone" % int(c["stone"]))
	return " + ".join(parts)


static func paint_color(i: int) -> Color:
	return PAINTS[clampi(i, 0, PAINTS.size() - 1)][1]


static func struct_index(id: String) -> int:
	return STRUCT_ORDER.find(id)


static func struct_id(i: int) -> String:
	return STRUCT_ORDER[i] if i >= 0 and i < STRUCT_ORDER.size() else ""
