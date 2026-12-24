class_name StartDefs
extends RefCounted
## Start seat: the tables of the run-down ranch (docs/full/GAME_DESIGN.md 4 and 7). Numbers only, no logic.
## Every place on the ranch is a spot name or a point INSIDE a model (from docs/full/ART_MANIFEST.md), never a
## world coordinate: the start lays each model at its ranch spot and works the points out from there.

const ART := "res://assets/models/full/art/"

## Repairs (design 7.2). The same loop as every building of the build seat: bring the material (E), then
## hammer (E). Each one sends StoryExt.note("repair", tag). "after" = only once that repair is done.
## Order matters: the index is what a request carries and what the save keeps.
const REPAIRS := {
	"cabin_roof": {"name": "cabin roof", "tag": "cabin_roof", "wood": 6, "stone": 0, "work": 12},
	"cabin_door": {"name": "cabin door", "tag": "cabin_door", "wood": 2, "stone": 0, "work": 4},
	"coop_gap_1": {"name": "coop fence", "tag": "coop_gap", "wood": 1, "stone": 0, "work": 2},
	"coop_gap_2": {"name": "coop fence", "tag": "coop_gap", "wood": 1, "stone": 0, "work": 2},
	"coop_gap_3": {"name": "coop fence", "tag": "coop_gap", "wood": 1, "stone": 0, "work": 2},
	"mailbox": {"name": "mailbox", "tag": "mailbox", "wood": 1, "stone": 0, "work": 2},
	"gate": {"name": "gate arch", "tag": "gate_arch", "wood": 4, "stone": 0, "work": 8},
	"barn_frame": {"name": "barn frame", "tag": "barn_frame", "wood": 12, "stone": 6, "work": 20},
	"barn_walls": {"name": "barn walls", "tag": "barn_walls", "wood": 12, "stone": 0, "work": 20, "after": "barn_frame"},
	"barn_roof": {"name": "barn roof", "tag": "barn_roof", "wood": 10, "stone": 0, "work": 20, "fee": 15000, "after": "barn_walls"},
	# the story's chapter 8: the snapped winch (2 planks and 1 metal sheet in the design; metal is not a repair
	# material, so 2 stone, the design's own rule). "quiet": its E shows only with material in hand or work to do,
	# so it never hides the farm's "draw water" at the same well.
	"well_winch": {"name": "well winch", "tag": "well_winch", "wood": 2, "stone": 2, "work": 6, "quiet": true},
}
## (append only: the index is what a request carries and what the save keeps)
const ORDER: Array[String] = ["cabin_roof", "cabin_door", "coop_gap_1", "coop_gap_2", "coop_gap_3", "mailbox", "gate", "barn_frame", "barn_walls", "barn_roof", "well_winch"]

## What lies on the ranch at the start (design 4, "rules that keep the first hour smooth").
const RUBBLE_PLANKS := 20
const RUBBLE_STONE := 8
const RUBBLE_SCRAP := 15
const WOODPILE_LOGS := 6
const SHED_FEED := 1
const TOOLBOX_BUCKETS := 2
const TOOLBOX_BEDROLLS := 4
const PICKUP_FUEL := 0.25           # a quarter tank
const CAN_FUEL := 0.5               # one jerry can is half a tank
const PICKUP_COLOR := "#7f8c74"     # Grandpa's faded sage (art manifest: pickup_rust_overlay)
const FUEL_LOCAL := Vector3(1.05, 1.0, 0.2)     # the filler cap on the pickup's side (truck metres)

## The saw bench (design 7.4): one log gives four planks after SAW_STROKES strokes (one stroke per half second
## of holding E; a second sawyer on the other handle adds his strokes, so two finish in half the time).
const PLANKS_PER_LOG := 4
const SAW_STROKES := 8
const SAW_STROKE_MSEC := 400

## Overgrown beds (design 7.8): the first field block's plots start under bramble; three spade presses clear one.
const BRAMBLE_PLOTS := 24
const CLEAR_PRESSES := 3

## Reach (metres, plus the build seat's lag) for the things of the start.
const REACH := 2.6
const REACH_BIG := 6.5              # around the cabin roof, the barn

## The models (art package, branch full/art3) and the points inside them, in the model's own metres
## (front = +Z). A model that is not there yet is drawn as a plain stand-in box of the same size.
const MODELS := {
	"cabin_broken": [Vector3(8.5, 5.75, 8.6), "#8a6a4f"],
	"cabin_mended": [Vector3(8.5, 5.75, 8.6), "#9a7756"],
	"cabin_patch_roof_1": [Vector3(0, 0, 0), ""],
	"cabin_patch_roof_2": [Vector3(0, 0, 0), ""],
	"cabin_door": [Vector3(0, 0, 0), ""],
	"barn_stage0_rubble": [Vector3(10.1, 2.4, 14.7), "#8d4a3c"],
	"barn_stage1_frame": [Vector3(9.5, 7.6, 12.5), "#b08a62"],
	"barn_stage2_walls": [Vector3(9.6, 7.6, 12.5), "#b5403a"],
	"barn_stage3_roof": [Vector3(10.3, 9.0, 13.9), "#b5403a"],
	"coop_broken": [Vector3(5.4, 2.35, 5.8), "#a5574a"],
	"coop_mended": [Vector3(5.35, 2.35, 5.76), "#b5604f"],
	"coop_fence_patch": [Vector3(1.21, 1.03, 0.07), "#c9a77a"],
	"mailbox_fallen": [Vector3(1.0, 0.51, 1.34), "#4c7a52"],
	"mailbox_standing": [Vector3(0.48, 1.35, 0.53), "#4c7a52"],
	"gate_arch_leaning": [Vector3(7.7, 4.9, 1.0), "#7b5234"],
	"gate_arch_straight": [Vector3(7.4, 4.9, 0.65), "#7b5234"],
	"bramble_clump": [Vector3(2.1, 1.15, 2.1), "#5b5040"],
	"bramble_clump_b": [Vector3(2.1, 1.15, 2.1), "#5b5040"],
	"saw_bench": [Vector3(1.9, 1.48, 1.41), "#8b6440"],
	"well": [Vector3(2.5, 2.65, 1.6), "#8f939a"],
	"well_broken": [Vector3(2.4, 2.65, 1.6), "#8f939a"],
	"toolbox_chest": [Vector3(1.0, 0.5, 0.56), "#6b4a32"],
	"coffee_tin": [Vector3(0.13, 0.15, 0.13), "#b23a2e"],
}

## Points inside the models (model metres, front +Z). From docs/full/ART_MANIFEST.md (full/art3).
const CABIN := {
	"cabin_door": Vector3(-1.05, 0.46, 3.40), "cabin_stove": Vector3(2.71, 0.46, 0.0), "cabin_bed": Vector3(-2.81, 0.46, -0.90),
	"cabin_shelf": Vector3(-1.20, 0.46, -2.35), "toolbox": Vector3(2.87, 0.46, 1.55), "porch_chair": Vector3(2.30, 0.46, 3.70),
	"roof_hole_1": Vector3(-2.15, 3.79, 1.40), "roof_hole_2": Vector3(1.65, 4.25, 0.70), "cabin_table": Vector3(0.90, 0.46, -1.00),
}
const CABIN_FLOOR := 0.455
## The gate arch of the art package spans a 6 m drive; Ranch Drive with its verge (9 m) is wider. The arch is
## drawn this much bigger (as big as today's ranch arch): posts beside the verge, the mended sign's bottom 4.6 m up.
const GATE_SCALE := 1.78
## The broken (leaning) sign hangs by one chain: drawn squeezed up towards the chain's point on the cross log
## (model metres), so its lowest corner clears the drive by GATE_CLEAR metres (stock trailers, the bus).
const GATE_SIGN_TOP := 4.2
const GATE_SIGN_LOW := 0.87
const GATE_CLEAR := 3.25
const GATE_WIDEN := 2.0           # (the other way: posts moved out, see StartWorld._widen - not used now)
const GATE_SIGN_HALF := 2.45      # |x| up to here (the board, chains, letters) is not touched
const GATE_POST_IN := 2.95        # |x| from here out (posts, stones, log ends) moves out whole
const ROOF_LADDER := Vector3(-4.6, 0.0, 1.2)   # the roof is patched from a ladder against the left wall
const CHIMNEY_TOP := Vector3(3.78, 5.85, 0.2)   # where the stove's smoke leaves the cabin (chimney at +X)
## Where the toolbox's two buckets stand: by the stove's back corner, well away from the bedrolls and the beds
## (an E there must read "Sleep on the bedroll", never "Pick up the bucket").
const BUCKET_SPOTS: Array[Vector3] = [Vector3(2.3, 0.5, -1.45), Vector3(2.3, 0.5, -2.05)]
## Where the four bedrolls from the toolbox lie, rolled up by the front wall between the door and the toolbox.
const BEDROLL_SPOTS: Array[Vector3] = [Vector3(1.25, 0.5, 2.2), Vector3(1.85, 0.5, 2.2), Vector3(1.25, 0.5, 1.75), Vector3(1.85, 0.5, 1.75)]

## Grandpa's cabin is furnished from the first minute (the owner: "an interior with 3 beds"): Grandpa's own bed
## (part of the cabin) and these pieces - the cozy seat's furniture items, owned by the ranch, so players move
## them like bought ones. [kind, cabin metres on the floor, turn about Y from the cabin's front, data (1 = lit)]
const FURNISH := [
	["f_bed", Vector3(-2.81, 0.0, 1.30), 0.0, 0],              # along the left wall, in front of Grandpa's bed
	["f_bed", Vector3(0.15, 0.0, -1.95), PI * 0.5, 0],         # along the back wall, head to the left
	["f_table", Vector3(0.35, 0.0, 0.35), PI * 0.5, 0],        # long side towards the door
	["f_chair", Vector3(-0.45, 0.0, 0.35), PI * 0.5, 0],       # facing the table
	["f_chair", Vector3(1.15, 0.0, 0.35), -PI * 0.5, 0],
	["f_rug", Vector3(0.35, 0.0, 0.35), PI * 0.5, 0],          # under the table
	["f_floor_lamp", Vector3(-1.98, 0.0, -2.1), 0.0, 1],       # in the back corner, lit
]
const SHELF_TOP := 1.25              # the coffee tin stands on the shelf this high above the floor
const BARN := {"rubble_planks": Vector3(-2.6, 0, 7.0), "barn_site": Vector3(0, 0, 8.0), "barn_stall_3": Vector3(3.1, 0.1, -1.5)}
const COOP := {
	"coop_gap_1": Vector3(1.9, 0, 2.6), "coop_gap_2": Vector3(-2.5, 0, 0.8), "coop_gap_3": Vector3(2.5, 0, -0.4),
	"coop_gate": Vector3(0, 0, 3.2), "coop_site": Vector3(0, 0, 1.0),
	"feed_trough": Vector3(-1.5, 0, 1.2), "water_trough": Vector3(1.4, 0, 1.0), "coop_eggs": Vector3(-1.85, 0, -1.8),
}
## Where the hens of Grandpa's coop walk (model metres: the run in front of the hen house).
const COOP_RUN := Rect2(-2.3, -0.8, 4.6, 3.2)
const SAW := {"saw_use": Vector3(0, 0, 0.9), "plank_out": Vector3(1.6, 0, 0)}


static func index_of(id: String) -> int:
	return ORDER.find(id)


static func id_at(i: int) -> String:
	return ORDER[i] if i >= 0 and i < ORDER.size() else ""


static func repair(id: String) -> Dictionary:
	return REPAIRS.get(id, {})


static func model_path(name: String) -> String:
	return ART + name + ".glb"
