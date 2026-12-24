# Art manifest - stand-in models and icons the code loads by path

Each builder appends its rows. The art helpers replace the file at the SAME path; the code must not care.
Sizes in metres (across X, up, deep Z). Unless a row says otherwise: the origin is at the bottom centre (the
thing stands on the ground at y = 0), the front faces +Z in Godot, long things lie along X.

## Items seat (package 1) - `assets/models/full/items/`
Made by `art_src/scripts/full_items/make_standins.py` (Blender 5.2, `blender -b -P ...`). The game joins every
part of a model into ONE mesh per kind and draws all piles of that kind as one MultiMesh, so: plain coloured
materials are free (they become vertex colours); every TEXTURE a model uses costs one more draw call for that
kind; keep one model under about 300 triangles, because a full pile shows up to 40 of them. A pile is built by
the game from single objects (see `scripts/ext/items/items_defs.gd`, `lay`): model ONE plank, ONE log, ONE sack.
If a final model has another size, tell the items builder (the `unit` size in `items_defs.gd` sets how piles stack).

| Name | Path | Size (x, up, z) | Origin / front | What it is for |
|---|---|---|---|---|
| plank | `assets/models/full/items/plank.glb` | 1.60, 0.045, 0.18 | bottom centre, lies along X | one plank (item `wood`): bundle of 1-3 on the shoulder, piles of up to 40 (4 across, 10 high), 8 per vehicle slot |
| log | `assets/models/full/items/log.glb` | 1.60, 0.30, 0.30 | bottom centre, lies along X | one sawn log: on the shoulder, pyramids of up to 12 (5-4-3), 2 per slot |
| stone | `assets/models/full/items/stone.glb` | 0.27, 0.18, 0.24 | bottom centre | one building stone: 2 in the hands, heaps of up to 30 |
| metal | `assets/models/full/items/metal.glb` | 1.20, 0.02, 0.80 | bottom centre, long side along X | one metal sheet: 2 in the hands, stacks of up to 30 |
| feed_sack | `assets/models/full/items/feed_sack.glb` | 0.70, 0.17, 0.41 | bottom centre, lying flat, long side along X | one feed sack: piles of up to 10 (2 per layer, crossed) |
| firewood | `assets/models/full/items/firewood.glb` | 0.43, 0.28, 0.36 | bottom centre | a tied bundle of firewood |
| hay_bale | `assets/models/full/items/hay_bale.glb` | 0.90, 0.43, 0.51 | bottom centre, long side along X | one hay bale: piles of up to 8 |
| bucket | `assets/models/full/items/bucket.glb` | 0.33, 0.45, 0.32 | bottom centre, handle up | empty bucket |
| bucket_water | `assets/models/full/items/bucket_water.glb` | same | same | the same bucket full of water |
| bucket_milk | `assets/models/full/items/bucket_milk.glb` | same | same | the same bucket full of milk |
| jerry_can | `assets/models/full/items/jerry_can.glb` | 0.34, 0.48, 0.16 | bottom centre, wide side to the front | fuel can |
| lantern | `assets/models/full/items/lantern.glb` | 0.17, 0.35, 0.17 | bottom centre | lantern (set down as a light / scares predators) |
| crate | `assets/models/full/items/crate.glb` | 0.56, 0.36, 0.42 | bottom centre | plain slat crate (spare; shop crates still use the old branded crate models) |
| egg_crate | `assets/models/full/items/egg_crate.glb` | 0.50, 0.26, 0.36 | bottom centre | crate for eggs |
| poultry_crate | `assets/models/full/items/poultry_crate.glb` | 0.70, 0.42, 0.50 | bottom centre | crate for up to 4 hens (birds showing is the art seat's) |
| quarter | `assets/models/full/items/quarter.glb` | 0.57, 0.25, 0.31 | bottom centre | cloth-wrapped, string-tied meat quarter |
| hide | `assets/models/full/items/hide.glb` | 0.53, 0.22, 0.23 | bottom centre, roll along X | rolled hide |
| parcel | `assets/models/full/items/parcel.glb` | 0.26, 0.10, 0.18 | bottom centre | brown-paper parcel: any SMALL thing lying on the ground (cuts, seeds, scrap ...) until it has a model of its own |
| sack | `assets/models/full/items/sack.glb` | 0.36, 0.49, 0.30 | bottom centre | plain cloth sack (spare) |
| barrel | `assets/models/full/items/barrel.glb` | 0.62, 0.88, 0.62 | bottom centre | heavy: barrel |
| heavy_crate | `assets/models/full/items/heavy_crate.glb` | 1.12, 0.72, 0.82 | bottom centre, long side along X | heavy: big crate (plane part, Star part until they have their own) |

Icons (128x128, `assets/icons/full/<kind>.png`): none made by this seat yet; the kinds are the keys of
`ItemsDefs.KINDS` in `scripts/ext/items/items_defs.gd`.

## Haul seat (package 6) - trailers, Grandpa's pickup, the dealership
The haul seat loads the art seat's models by path; until a file is there the game draws a plain trailer of boxes
in the right size from code (`HaulTrailer._box_model`), so nothing waits on a model. Spots it reads are listed
with each model in the art seat's rows (hitch, bed, node `ramp`); the numbers it uses are in
`scripts/ext/haul/haul_defs.gd` (`TRAILERS`).

| Name | Path | Size (m) | Origin | Used for |
|---|---|---|---|---|
| trailer_stock (+ _ramp_down) | `assets/models/full/art/trailer_stock.glb` | 2.44, 2.44, 6.13 | ground under the middle of the axles; tongue to +Z | Bramble Stockman (rent at the market, buy at the dealer); node `ramp` turned by the game |
| trailer_flat (+ _ramp_down) | `assets/models/full/art/trailer_flat.glb` | 2.64, 2.24, 6.96 | as above | Timberline Flatdeck: 12 slots of goods |
| trailer_big (+ _ramp_down) | `assets/models/full/art/trailer_big.glb` | 2.64, 2.44, 8.93 | as above | Bramble Longhorn (SHOULD) |
| pickup_rust_overlay | `assets/models/full/art/pickup_rust_overlay.glb` | 1.3, 1.0, 2.6 | the truck model's own frame | Grandpa's Ranchhand until the garage restores it (child of the car's model node, named HaulRust) |
| wheelbarrow | `assets/models/full/art/wheelbarrow.glb` | 0.80, 0.66, 1.76 | ground, middle; wheel to +Z | the shed's wheelbarrow (SHOULD) |
| Sleighway Motors showroom | built in code: `scripts/ext/haul/haul_showroom.gd` (the fronts kit's door, cornice and lamps, `Signs.make("fascia")`) | 30 x 6 x 14 | floor middle; glass front to the street | 2 Motor Mile on the new map: glass front with two cars inside, red fascia band with the sign; the lot of cars in front |


## hunt seat

Made by `art_src/scripts/full/hunt/build_hunt_standins.py` (Blender 5.2, headless; re-run to rebuild; prints every
file's box). Plain coloured materials, no textures; cloth, twine and brown paper only - nothing red. Contact sheet:
`shots/full/hunt_standins.png`.

| Name | Path | Size (x, y, z) | Origin | Front | What it is for |
|---|---|---|---|---|---|
| wrap_small | `assets/models/full/hunt/wrap_small.glb` | 0.44, 0.34, 1.05 | ground, middle of the footprint | head end = +Z | the cloth-wrapped shape of a skinned small animal (wolf, wild dog, sheep, goat) |
| wrap_medium | `assets/models/full/hunt/wrap_medium.glb` | 0.59, 0.45, 1.50 | ground, middle | head end = +Z | the same for a deer, boar or pig |
| wrap_large | `assets/models/full/hunt/wrap_large.glb` | 0.84, 0.61, 2.20 | ground, middle | head end = +Z | the same for a cow or steer |
| quarter | `assets/models/full/hunt/quarter.glb` | 0.27, 0.24, 0.60 | ground, middle | thick end with the twine loop = +Z | one string-tied quarter (hand item; lies by the carcass, on the table, in a truck bed) |
| hide_roll | `assets/models/full/hunt/hide_roll.glb` | 0.63, 0.26, 0.25 | ground, middle | long axis = X | a rolled hide (hand item), tan |
| pelt_roll | `assets/models/full/hunt/pelt_roll.glb` | 0.57, 0.26, 0.25 | ground, middle | long axis = X | a rolled wolf or wild dog pelt, grey |
| parcel | `assets/models/full/hunt/parcel.glb` | 0.25, 0.11, 0.17 | ground, middle | long axis = X, stamp on top | one wrapped cut of meat in brown paper (small item; stacks on the butcher table) |
| parcel_crate | `assets/models/full/hunt/parcel_crate.glb` | 0.50, 0.32, 0.38 | ground, middle | long axis = X | an open crate of wrapped cuts for the trip to the butcher |
| antlers | `assets/models/full/hunt/antlers.glb` | 0.58, 0.35, 0.24 | ground, middle | tines lean to +Z | a buck's antlers on a small plaque (small item, decoration) |
| butcher_table | `assets/models/full/hunt/butcher_table.glb` | 1.80, 1.08, 0.90 (table top at 0.90; cutting board top at 0.93) | ground, middle | the player stands at +Z | the butcher table: the quarter lies on the pale cutting board (1.0 x 0.6, centre at x +0.1); paper roll and twine spool at the -X end |
| butcher_post | `assets/models/full/hunt/butcher_post.glb` | 2.60, 1.50, 1.80 | ground, middle of the straw bed | the post with its ring stands at the -Z edge | the butcher post and clean straw bed for farm animals (straw top at about 0.10) |
| sign_paw | `assets/models/full/hunt/sign_paw.glb` | 1.50, 2.54, 0.16 | ground, under the board's middle | board face = +Z | warning sign of a predator zone; empty board 1.5 x 1.0, centre 1.6 high, face at z +0.025 (text is put on in code); paw print on top |
| sign_antler | `assets/models/full/hunt/sign_antler.glb` | 1.50, 2.53, 0.27 | ground, under the board's middle | board face = +Z | the same sign for a hunting ground, small antlers on top |
| edge_post | `assets/models/full/hunt/edge_post.glb` | 0.37, 1.10, 0.10 (post 0.09 square) | ground, under the post | pennant points +X | marker post along the edge of a wild zone (drawn many times: keep it tiny) |
| knife | `assets/models/full/hunt/knife.glb` | 0.03, 0.05, 0.27 | middle of the grip (not the ground) | blade = +Z, cutting edge down (-Y) | the hunting knife in the hand and on the glowing line |
| lantern | `assets/models/full/hunt/lantern.glb` | 0.18, 0.34, 0.16 | ground, middle | any (round) | a storm lantern set down on the ground; the glass is the material named `glow` |
| (carcass items) | the three `wrap_*.glb` above | as above | as above | as above | a carcass while it is dragged, carried by two or rides in a pickup bed (item kinds `carcass_<species>`); an art pass may give them their own "animal under a tarp" files: tell the hunt seat the paths |

Living animals: the hunt seat asks for the art2 seat's HumanBody ids `doe`, `buck`, `wild_dog`, `boar`, `hare`
(`HuntDefs.FINAL_MODELS`) and uses them as soon as they are in `HumanBody.MODELS`; until then deer/stag and
husky/shiba stand in, and boar and hare do not walk. Clips it plays: Walk/Gallop/Eating (HumanBody), `Alert` when an
animal looks up, `Hit` (or the pack's `Idle_HitReact_*`) when shot, `Carcass` (else the end of `Death`) where it fell.
Farm carcasses use `ArtAnimals.body(..., "Carcass", true)` (art1 seat) when that file is in the build.

Quarters on the ground and in the hands use the items seat's `assets/models/full/items/quarter.glb` (along X); the
hunt seat's `quarter.glb` above is only kept for the butcher table.

Icons (128 x 128 PNG, transparent, rendered by the same script from the models above; the script never overwrites
an icon that is already there):

| Name | Path | Size | Origin | Front | What it is for |
|---|---|---|---|---|---|
| quarter | `assets/icons/full/quarter.png` | 128 x 128 px | - | three-quarter view | item icon: a quarter |
| hide | `assets/icons/full/hide.png` | 128 x 128 px | - | three-quarter view | item icon: every hide (`hide_*`) |
| pelt | `assets/icons/full/pelt.png` | 128 x 128 px | - | three-quarter view | item icon: wolf, wild dog and hare pelts (`pelt_*`) |
| meat_parcel | `assets/icons/full/meat_parcel.png` | 128 x 128 px | - | three-quarter view | item icon: every wrapped cut (`meat_*`) |
| parcel_crate | `assets/icons/full/parcel_crate.png` | 128 x 128 px | - | three-quarter view | item icon: a crate of cuts |
| antlers | `assets/icons/full/antlers.png` | 128 x 128 px | - | three-quarter view | item icon: antlers |
| knife | `assets/icons/full/knife.png` | 128 x 128 px | - | three-quarter view | tool icon: the knife |
| lantern | `assets/icons/full/lantern.png` | 128 x 128 px | - | three-quarter view | item icon: the lantern |
## Story seat (package 3) - `assets/models/full/story/`

| Name | Path | Size (m) | Origin | Front | What it is for | Made by |
|---|---|---|---|---|---|---|
| Tin box | `assets/models/full/story/tin_box.glb` | 0.35 x 0.15 x 0.23 (w x h x d) | centre of the bottom face | the paper label faces +Z | Story, chapter 3: lies under stall three in the barn while "Look under stall three" is open (an old biscuit tin with a lid) | story seat, `art_src/scripts/story/make_story_props.py` |
| Late letter | `assets/models/full/story/letter.glb` | 0.23 x 0.115 x 0.012 | centre of the bottom edge (it stands on its long edge) | the stamp side faces +Z | Story, chapter 2 and later: the envelope Pip's van leaves at the ranch mailbox at noon (shown leaning by the mailbox until somebody takes it) | story seat, same script |

## People the story places as stand-ins (the modular people with plain clothes; the art package gives them their own outfits)

The story seat builds each of these with the game's own character builder at the named spot, from the
`look` row in `scripts/ext/story/story_people.gd` (change the row, or hand the seat a finished outfit id):
Gus Bramble (`market_ramp`), Hattie Bramble (`outfitters`), Roz (`butcher_door`), Big Olaf (`mill_door`),
Mr. Penniford (`bank_door`), Juno Tailwind (`air_office`), Mrs. Finch (`sf_kitchen`), Wendell Goldpine
(`sf_hall`), Grandpa Barnaby with his enormous hat (`sf_workshop`; after the ending: `porch_chair`).
Button, Grandpa's old dog: the wildlife set's husky (`HumanBody` char `husky`, built in `scripts/ext/story/story_button.gd`, `MODEL`); a dog of his own (older, greyer, a red scarf) can replace it by changing that one constant.

## Farm seat (package 4, animals)

| Name | Path | Size | Origin | Front | Used for |
|---|---|---|---|---|---|
| Poultry crate | `assets/models/full/farm/poultry_crate.glb` | 0.66 x 0.40 x 0.46 | middle of the crate | +Z (long side along X) | Carried with both hands, rides in a pickup bed. Empty model: the game adds up to four birds inside (heads showing through the lid), so leave gaps between the lid boards and the slats. Made by `art_src/scripts/full/farm/stand_ins.py`. |
| Chicken house with run | made in code: `scripts/ext/farm/farm_house_parts.gd`, row `hen_house` | 9 x 2.9 x 9 (the whole fenced yard) | middle of the outline, on the ground | the gate faces -Z | A staged structure of the build seat: the boxes are listed in building order so it grows with every hammer blow (fence posts, rails, hut frame, walls, roof, troughs, nest box, sign). A model can replace the finished look only if it keeps these spots (local x, z): gate (0, -4.2), feed trough (-3.45, -1.6), water trough (3.45, -1.6), nest box (-2.12, 2.1), sign (-1.85, -4.5), hut 3.4 x 2.6 at the back, animals walk in x -2.95..2.95, z -3.85..0.9. |
| Pig house with yard | same file, row `pig_house` | 9 x 2.1 x 9 | as above | -Z | Low sty 4.4 x 2.8 at the back, mud wallow front right. Same trough and gate spots as the chicken house. |
| Small-stock shed with paddock | same file, row `stock_shed` | 12 x 3.0 x 12 | as above | -Z | Open-front shed 6.4 x 3.4 at the back. Gate (0, -5.7), troughs (-4.95 / 4.95, -3.1). |
| Cow shed with paddock | same file, row `cow_shed` | 15 x 3.7 x 15 | as above | -Z | Open-front shed 9.6 x 4.2 with three bays. Gate (0, -7.2), troughs (-6.45 / 6.45, -4.6). |
| House gate leaf | made in code: `FarmHouseParts.gate_leaf()` | 1.46 x 1.15 x 0.06 | the hinge, on the ground | the leaf runs along +X | Swings open by itself when somebody stands in the gateway. |
| Market yard | made in code: `scripts/ext/farm/farm_yard.gd`, `_build_market()` | 9 x 2.45 x 6, plus the delivery desk 1.6 m to the right | middle of the pen | the gateway faces -Z | Holding pen at Bramble Livestock Market with its sign board, a delivery desk and a stack of empty crates. Its place is the map spot `market_yard` (until that exists: beside `market_ramp`). |
| Stock rack (pickup) | made in code: `FarmYard.rack_model()` in `scripts/ext/farm/farm_yard.gd` | the pickup bed's size x 0.65 high | the bed floor (`Vehicle.cargo_bed().pos`), in the vehicle's cargo space | the closed end faces the cab (-Z) | Slatted wooden sides fitted to a pickup for $120; then 2 pigs, sheep or goats ride in the bed. A model must stay inside the bed outline and leave the back open. |
| Animals | existing paths: `assets/models/animals/<type>_body/_head/_leg.glb`, `<type>_sockets.json`, optional `<type>_baby_*`, or a `"char"` row for an animated body | - | - | - | Loaded exactly as before (`scripts/animal.gd`), so remodelled animals drop in. |

Icons needed by this package (none made yet; the play-screen package owns the icon set): `poultry_crate`,
`egg`, `duck_egg`, `milk`, `goat_milk`, `wool`, `feed`, `bucket`, and one per species (hen, duck, turkey, pig,
sheep, goat, dairy cow, steer).

## Art seat (batch 3, `full/art3`) - `assets/models/full/art/`
Made by the scripts in `art_src/scripts/props/` (Blender 5.2, `blender -b -P <script> -- --pics`; library
`proplib.py`, proof sheets `python tools/art_prop_sheets.py <name>` -> `shots/full/art_<name>_turnaround.png`).
Plain colour materials only (no textures). Material names starting with `in_` are INDOOR surfaces (floors, inner
boards, the inner half of every log, beams and shelves under a roof): give them no snow (snow 0); the lab
`tools/art3_lab.gd` `_indoor_pass()` shows the two lines it takes. Names starting with `glow` are emissive.
Buildings carry their own collision: nodes named `colNN-convcolonly` (Godot's import turns them into static box
shapes; walls leave the doorway open). Things that are carried or towed (furniture, story props, trailers, items) carry NO colliders: the game gives them their own. Spots are local to the model in Godot axes (x, up, z), front = +Z.

| Name | Path | Size (x, up, z) | Origin / front | What it is for |
|---|---|---|---|---|
| cabin_broken | `assets/models/full/art/cabin_broken.glb` | 8.5, 5.75, 8.6 (log box 7.0 x 5.4, porch 2 m at +Z, chimney at +X) | ground, middle of the log box; porch and door face +Z | Grandpa's log-and-plank cabin at the start: two roof holes, sagging porch with a snapped post and a hanging rail, boarded front window, empty doorway. Node `door_old` = the old door leaning on the porch (hide it when the door is mended). Walk-in: floor top 0.455, doorway 1.0 x 2.16. Spots: cabin_door (-1.05, 0.46, 3.40) outside the door; cabin_stove (2.71, 0.46, 0.0) stone hearth on the right wall; cabin_bed (-2.81, 0.46, -0.90) along the left wall; cabin_shelf (-1.20, 0.46, -2.35) back wall; cabin_table (0.90, 0.46, -1.00); toolbox (2.87, 0.46, 1.55); porch_chair (2.30, 0.46, 3.70); roof_hole_1 (-2.15, 3.79, 1.40); roof_hole_2 (1.65, 4.25, 0.70) (on the roof surface) |
| cabin_patch_roof_1 / _2 | `assets/models/full/art/cabin_patch_roof_1.glb`, `_2.glb` | 2.4 x 1.1 x 1.6 / 2.2 x 0.9 x 1.3 | the CABIN's origin (place at the same transform as the cabin) | fresh boards nailed over roof hole 1 / 2: show each when its repair is done |
| cabin_door | `assets/models/full/art/cabin_door.glb` | 0.97, 2.11, 0.15 | the CABIN's origin; node `door` has its pivot on the hinge (x -1.53) | the mended plank door, hung in the doorway (turn node `door` about Y to open it) |
| cabin_mended | `assets/models/full/art/cabin_mended.glb` | as cabin_broken | as cabin_broken | everything mended at once (patches on, door hung as node `door`, glazed window with shutters, porch beam straight with a fresh post and rail; inside: curtains, drying herbs, a crock shelf and a hanging storm lantern, node `lamp`, glass glows): for loading a save where all cabin repairs are done. The broken cabin has snow drifts on the floor under the two holes |
| barn_stage0_rubble | `assets/models/full/art/barn_stage0_rubble.glb` | 10.1, 7.0 (one post stump), 14.7 | ground, middle of the barn footprint; front = +Z | the old barn fallen in under snow: the red front gable lies tilted on a snow heap of beams, roof sheets slid off, post stumps. Spots: rubble_planks (-2.6, 0, 7.0) = the old plank stack to pull from; barn_site (0, 0, 8.0) in front of it |
| barn_stage1_frame | `assets/models/full/art/barn_stage1_frame.glb` | 9.5, 7.6, 12.5 (wall lines 9 x 12) | same frame as every stage (they line up exactly) | stage 1: stone footing, sills, posts, girts, plates, tie beams, gambrel rafters in fresh timber |
| barn_stage2_walls | `assets/models/full/art/barn_stage2_walls.glb` | 9.6, 7.6, 12.5 | same | stage 2: frame + red board-and-batten walls with white trim, door openings (front 3.4 x 3.5, back 2.6 x 3.0), small windows, earth floor, the four stalls on the right (+X) side |
| barn_stage3_roof | `assets/models/full/art/barn_stage3_roof.glb` | 10.3, 9.85 (weathervane), 13.9 | same | the finished red barn: grey ribbed gambrel roof, hay hood, cupola, sliding front doors slid open (nodes `door_l`, `door_r`, move along X to close: each 1.75 wide), loft over the back bay with a ladder, storage shelves on the left wall. Spots: barn_door (0, 0, 7.2); barn_stall_3 (3.1, 0.1, -1.5) (stall three: one floor board sits proud); storage_door (-3.5, 0, 1.8) shelves; butcher_table (-1.2, 0, 4.2); loft_ladder (-0.35, 0, -1.7). Stalls: 4 along +X, x 1.7..4.4, z +4.5 / +1.5 / -1.5 / -4.5 (stall 1 nearest the door) |
| coop_broken | `assets/models/full/art/coop_broken.glb` | 5.4, 2.35, 5.8 (run 5.0 x 3.6, house 2.2 x 1.6 at the back, -Z) | ground, middle of run + house; gate faces +Z | Grandpa's old coop (holds 8 birds): faded red hen house on legs with pop hole and ramp into the run, nest box on the -X side, people door on the +X side (empty, node `door_old` = the door lying in the snow: hide it when mended), lath run fence with its three gaps, feed trough and water pan. Spots: coop_gap_1 (1.9, 0, 2.6) front fence, coop_gap_2 (-2.5, 0, 0.8) left fence, coop_gap_3 (2.5, 0, -0.4) right fence; coop_door (1.8, 0, -1.72); coop_eggs (-1.85, 0, -1.8) nest box lid; coop_gate (0, 0, 3.2); feed_trough (-1.5, 0, 1.2); water_trough (1.4, 0, 1.0). Birds walk in x -2.3..2.3, z -0.8..2.4 |
| coop_fence_patch | `assets/models/full/art/coop_fence_patch.glb` | 1.21, 1.03, 0.07 | middle of the panel's foot, panel along X | one fresh lath panel that closes a gap: place at a gap spot (turn 90 degrees about Y for the side gaps) |
| coop_door | `assets/models/full/art/coop_door.glb` | 0.1, 1.0, 0.71 | the COOP's origin; node `door` pivots on its hinge | the mended people door of the hen house |
| coop_mended | `assets/models/full/art/coop_mended.glb` | 5.35, 2.35, 5.76 | as coop_broken | all three gaps closed, door hung, shingles back: for loading a save where the coop is done |
| well | `assets/models/full/art/well.glb` | 2.5, 2.65, 1.6 (stone ring 1.56 across, rim 0.78 high) | ground, middle of the shaft | fieldstone well with roof and winch. Nodes: `winch` (pivot on the axle, turn about X to crank), `bucket` (pivot at the bucket's foot, 0.86 high: move it down into the shaft), `rope` (stretch it with the bucket). Spot well_use (0, 0, 1.2) |
| well_broken | `assets/models/full/art/well_broken.glb` | 2.4, 2.65, 1.6 | as well | the chapter 8 state: winch axle snapped, roof boards slipped, bucket standing on the rim |
| saw_bench | `assets/models/full/art/saw_bench.glb` | 1.9, 1.48, 1.41 | ground, middle | Grandpa's saw bench: two X-trestles, a log in the cradle (node `log`, hide when empty), two-man frame saw standing in the cut (node `saw`, slide it along Z to saw). Spots: saw_use (0, 0, 0.9) and saw_use_2 (0, 0, -0.9) for the second sawyer; plank_out (1.6, 0, 0) where the planks pile |
| mailbox_standing / mailbox_fallen | `assets/models/full/art/mailbox_standing.glb`, `mailbox_fallen.glb` | 0.48, 1.35, 0.53 / 1.0, 0.51, 1.34 | ground, under the post; box opens to +Z | Grandpa's green rural mailbox with its red flag; fallen = post snapped, box in the snow with the door open. Spot mailbox_use (0, 0, 0.8) |
| gate_arch_leaning / gate_arch_straight | `assets/models/full/art/gate_arch_leaning.glb`, `gate_arch_straight.glb` | 7.7, 4.9, 1.0 / 7.4, 4.9, 0.65 (posts 6.4 apart, drive-through width about 6 m) | ground, middle between the posts; sign faces +Z | the log gate arch with the "BIG HEAD RANCH" board (letters are geometry from our OFL Fredoka font). Leaning: left post out of true, cross log sagging, the board hanging by one chain. Straight: fresh braces, second cross log, board on two chains and a small empty star board under it (spot star_board (0, 2.86, 0.03): the game puts the ranch rating stars there). Clearance under the star board about 2.7 m |
| bramble_clump / bramble_clump_b | `assets/models/full/art/bramble_clump.glb`, `_b.glb` | 2.1, 1.15, 2.1 | ground, middle | one plot of overgrown bramble (two variants): place one per plot of the first field block, remove it when the plot is cleared |
| bramble_bed | `assets/models/full/art/bramble_bed.glb` | 7.5, 1.15, 4.9 | ground, middle of a 3 x 2 bed at the plot step 2.7 | a whole overgrown bed of six plots (for scenery or a bed that is cleared at once) |
| toolbox_chest | `assets/models/full/art/toolbox_chest.glb` | 1.0, 0.5, 0.56 | ground, middle; hasp at +Z | Grandpa's iron-bound tool chest; node `lid` pivots on the back hinge (turn about X to open). Spot open_spot (0, 0, 0.7) |
| coffee_tin | `assets/models/full/art/coffee_tin.glb` | 0.13, 0.15, 0.13 | ground, middle | the coffee tin with Grandpa's money (stands on the cabin shelf) |
| bedroll / bedroll_open | `assets/models/full/art/bedroll.glb`, `bedroll_open.glb` | 0.68, 0.44 (with strap loop), 0.31 / 0.78, 0.24, 1.95 | ground, middle; roll along X / head end at +Z | the rolled bedroll (hand item, four in the toolbox) and the same laid out to sleep on by the stove |
| (final) items seat models | `assets/models/full/items/` plank, log, stone, feed_sack, bucket, bucket_water, bucket_milk, jerry_can, egg_crate, poultry_crate, lantern, crate, firewood, hay_bale, metal, barrel, heavy_crate, sack | as the items rows above (checked: plank 1.60 x 0.05 x 0.19, log 1.61 x 0.30 x 0.30, stone 0.32 x 0.18 x 0.28, feed_sack 0.73 x 0.16 x 0.44, bucket 0.37 x 0.46 x 0.33, jerry_can 0.35 x 0.48 x 0.17, egg_crate 0.50 x 0.21 x 0.36, poultry_crate 0.70 x 0.57 x 0.50 with the hens' heads, lantern 0.16 x 0.32 x 0.15) | same as the stand-ins | REPLACED by the art seat (`art_src/scripts/props/items_first.py`): plank 36 tris, log 98, stone 28, sack 128, bucket 362, egg crate 696 (a dozen eggs in straw), poultry crate 772 (four hens' heads up through the lid). The lantern glass is the emissive material `glow` |
| (final) farm poultry crate | `assets/models/full/farm/poultry_crate.glb` | 0.66 x 0.40 x 0.46 | MIDDLE of the crate (as the farm row) | REPLACED: the empty crate with gaps between the lid boards (the farm code adds the birds) |
| (final) hunt lantern | `assets/models/full/hunt/lantern.glb` | 0.16 x 0.32 x 0.15 | ground, middle | REPLACED: the same storm lantern, glass material `glow` |
| plank_bundle | `assets/models/full/art/plank_bundle.glb` | 1.61, 0.06, 0.64 | bottom centre, along X | three planks tied with twine (scenery, icon) |
| plank_pile_10 / _20 / _30 / _40 | `assets/models/full/art/plank_pile_<n>.glb` | 1.66, 0.21 / 0.30 / 0.45 / 0.54, 0.86 | bottom centre, along X | a plank stack in four heights on three sleepers (scenery: shed, lumber mill, hardware yard; the game's own piles are built from single planks) |
| log_pile_6 / log_pile_12 | `assets/models/full/art/log_pile_6.glb`, `log_pile_12.glb` | 1.66 / 1.70, 0.88, 1.90 | bottom centre, logs along X | the home-yard woodpile (3-2-1) and a full 5-4-3 log pyramid on sleepers |
| stone_pair / stone_pile_30 | `assets/models/full/art/stone_pair.glb`, `stone_pile_30.glb` | 0.38, 0.35, 0.36 / 1.32, 0.70, 0.90 | bottom centre | two stacked building stones (the hand load, icon) / a heap of thirty |
| feed_pile_10 | `assets/models/full/art/feed_pile_10.glb` | 0.90, 0.80, 0.89 | bottom centre | ten feed sacks crossed in pairs (store, barn) |
| (final) hunt butchering set | `assets/models/full/hunt/butcher_table.glb`, `butcher_post.glb`, `parcel.glb`, `parcel_crate.glb`; `assets/models/full/items/parcel.glb` | table 1.81 x 1.08 x 1.06 (top 0.90, cutting board top 0.93 at x +0.1, paper roll and twine at -X); post 2.70 x 1.50 x 1.90 (straw about 0.1, post with ring at the -Z edge); parcel 0.26 x 0.12 x 0.18; crate 0.53 x 0.28 x 0.40 | as the hunt rows | REPLACED by the art seat (`art_src/scripts/props/meat_set.py`). Table spots: stand (0.1, 0, 0.75), board_top (0.1, 0.93, 0). Post spots: lay_animal (0, 0.1, 0.2), stand (0, 0, 1.2) |
| cooler_box | `assets/models/full/art/cooler_box.glb` | 0.86, 0.43, 0.49 | bottom centre, latch at +Z | the cooler box for meat (2 quarters per vehicle slot); node `lid` pivots on the back hinge |
| animal houses, staged | `assets/models/full/art/<house>_stage1.glb`, `_stage2.glb`, `_stage3.glb` for hen_house, pig_house, stock_shed, cow_shed | hen and pig 8.5 x 2.9 / 2.1 x 8.9; stock shed 11.5 x 3.1 x 11.9; cow shed 14.5 x 3.8 x 14.9 | the farm rows' frame: middle of the footprint on the ground, the GATE faces -Z, the hut at the back (+Z) | the four houses of `farm_house_parts.gd` as models, keeping every spot of the farm rows exactly (feed, water, nest, gate, sign, hut rectangle, the yard kept clear). Stage 1 = fence posts and the hut's timber frame; 2 = rails / lath panels, hut walls (pop hole, ramp, window; the sty's half-open front and mud wallow; open-front sheds with bay rails and hay rack), troughs; 3 = finished: tin roof (node `roof`), nest box, straw, sign post. The gate opening (1.5 wide) is left empty for the code's swinging leaf. Each stage carries box colliders for fence and hut walls from stage 2 on |
| house_gate_leaf | `assets/models/full/art/house_gate_leaf.glb` | 1.50, 1.15, 0.08 | the hinge on the ground, the leaf runs along +X | the plank gate leaf of the houses (replaces `FarmHouseParts.gate_leaf()` if wanted) |
| trailer_stock (+ _ramp_down) | `assets/models/full/art/trailer_stock.glb`, `trailer_stock_ramp_down.glb` | 2.44, 2.44, 6.13 (box 4.4 x 2.0, deck 0.46, sides 1.8) | ground under the middle of the tandem axles; tongue to +Z | "Bramble Stockman" stock trailer: galvanised slat sides with green kick panels, roof, rear ramp gate. Node `ramp` pivots on the rear deck edge (hinge at local (0, 0.46, -2.23)): rotate about X by 104 degrees outward (towards -Z) to lay it on the ground; the _ramp_down file has it down. Spots: hitch (0, 0.42, 3.70) = the coupler; ramp_foot (0, 0, -3.95); pen_middle (0, 0.46, 0). Wheels radius 0.34 at z +-0.45 (static, part of the body) |
| trailer_flat (+ _ramp_down) | `assets/models/full/art/trailer_flat.glb`, `trailer_flat_ramp_down.glb` | 2.64, 2.24 (ramps up), 6.96 (deck 5.2 x 2.2 at 0.6) | as the stock trailer | "Timberline Flatdeck": wooden deck on a steel frame, stake pockets with four stakes, headboard rail, two dovetail ramps (node `ramp`, hinge at local (0, 0.64, -2.62), rotate 108 degrees outward to lower). Spots: hitch (0, 0.56, 4.20); deck_middle (0, 0.67, 0): 12 slots = 3 across x 4 along |
| furniture (the 12 MUST pieces) | `assets/models/full/art/furn_<name>.glb`: wood_stove, sofa, armchair, rug_braided, rug_stripe, rug_patch, floor_lamp, radio, cook_stove, table, chair, pantry_shelf, single_bed, chest | stove 0.68 x 2.30 (pipe) x 0.60; sofa 2.47 x 0.89 x 0.89; armchair 0.96 x 1.11 x 0.95; rugs 2.0 x 0.02 x 1.36 / 2.14 x 1.30 / 1.90 x 1.30; lamp 0.51 x 1.64 x 0.49; radio 0.38 x 0.40 x 0.25; cook stove 1.14 x 2.30 x 0.78 (hob 0.86); table 1.62 x 0.92 x 0.92 (top 0.76); chair 0.46 x 1.05 x 0.44 (seat 0.45); pantry shelf 1.26 x 1.94 x 0.44; single bed 1.01 x 1.12 x 2.05; chest 1.06 x 0.54 x 0.54 | floor, middle; the USE side faces +Z, the back goes to a wall (the bed's head end at -Z) | warm cabin set (`art_src/scripts/props/furniture.py`). Indoor pieces: give them no snow. Switchable nodes: wood stove and cook stove `fire` (glow_fire: hide when cold), floor lamp `light` (glow_shade shade), radio `dial`. Chest node `lid` hinges at the back. Spots: wood_stove use (0, 0, 0.85); sofa sit_1/2/3 (-0.67 / 0 / 0.67, 0.44, 0.10); armchair sit (0, 0.44, 0.10); floor_lamp switch (0, 0, 0.5); radio use (0, 0, 0.6) (stands on a table or shelf); cook_stove use (0, 0, 0.85); table place_1..4 (0, 0, 0.65) (0, 0, -0.65) (-1.05, 0, 0) (1.05, 0, 0) for chairs; chair sit (0, 0.45, 0.05); pantry_shelf use (0, 0, 0.75) (ranch storage door); single_bed sleep (0, 0.55, -0.10), use (0.8, 0, 0); chest use (0, 0, 0.7) (storage door). Icons `furn_<name>` |
| story props | `assets/models/full/art/story_<name>.glb`: tin_box, photo, brass_key, ledger, flight_chart, plane_part_crate, bell, clockwork, lens_crate | tin box 0.31 x 0.12 x 0.25 (node `lid`); photo 0.18 x 0.01 x 0.13; key with its "H.S." tag 0.22 x 0.01 x 0.10; ledger 0.34 x 0.06 x 0.22 (torn last pages); flight chart 0.65 x 0.02 x 0.59 (half-open, pencil line to the north-east corner); plane-part crate 1.20 x 0.72 x 0.85 (heavy, "THISTLE" stencil); bell 1.12 x 0.96 x 0.78 (heavy, on its headstock); clockwork 1.00 x 0.90 x 0.64 (heavy, gear train in an iron frame); lens crate 1.10 x 1.01 x 0.52 (heavy, the lens standing in quilted padding) | ground, middle; front +Z | the story items of chapters 3, 5 and 8 (`art_src/scripts/props/story_props.py`); icons `story_<name>` |
| story_winter_star_frame / _lit | `assets/models/full/art/story_winter_star_frame.glb`, `story_winter_star_lit.glb` | 2.60, 3.86, 1.27 | the foot of its mount post (put it on the clock tower top); the star faces +Z | the Winter Star: a five-pointed faceted lantern of iron ribs on a turning ring. Frame = rusty, panes broken out, a bird's nest in one point. Lit = every pane emissive (`glow`), the lens glowing at its heart (front), the bell hung under it. Spot star_heart (0, 2.5, 0) |
| pickup_rust_overlay | `assets/models/full/art/pickup_rust_overlay.glb` | 1.3, 1.0, 2.6 (patches only) | the frame of `assets/models/kenney/car-kit/truck.glb` (add it as a child of the truck's model node, same transform) | Grandpa's rusty pickup: 20 ragged rust patches laid onto the body (sides, wheel arches, hood, roof, tailgate) 6 mm proud. Pair it with a faded paint for that one truck: `#7f8c74` (faded sage) |
| furniture (SHOULD set) | `assets/models/full/art/furn_<name>.glb`: rocking_chair, coffee_table, bookshelf, wall_clock, firewood_rack, potted_fir, christmas_tree, stockings, counter_sink, cold_box, double_bed, bunk_bed, nightstand, wardrobe, bedside_lamp, bench, porch_swing, coat_hooks, welcome_mat, dog_bed, workbench, desk, map_board, wash_stand, bathtub | from the 0.80 x 0.02 x 0.50 mat to the 1.51 x 1.23 x 2.12 double bed and the 2.20 x 2.49 x 1.28 porch swing | floor middle, use side +Z, back to a wall. Wall pieces (wall_clock, stockings, coat_hooks, map_board) have their BACK at z = 0 and hang at their own height above the floor point (clock 1.3-2.0, stockings mantel at 1.3, hooks 1.65, map board 1.0-1.9) | the rest of design 11.4 for cozy homes (`furniture2.py`). Switchable `light` nodes: nightstand, bedside_lamp, desk. Porch swing node `seat` hangs from the top beam (pivot there). Spots: rocking_chair sit (0, 0.44, 0.05); double_bed sleep_1/2 (-0.35 / 0.35, 0.57, -0.1); bunk_bed sleep_low (0, 0.48, -0.1), sleep_high (0, 1.41, -0.1), ladder (0.9, 0, -0.5); bench sit_1/2 (-0.4 / 0.4, 0.45, 0.15); porch_swing sit_1/2 (-0.35 / 0.35, 0.48, 0.1); bookshelf, counter_sink, cold_box, wardrobe, workbench, desk, wash_stand, bathtub use about 0.6-0.8 in front (+Z). Icons `furn_<name>` |
| wheelbarrow | `assets/models/full/art/wheelbarrow.glb` | 0.80, 0.66, 1.76 | ground, middle; the wheel to +Z (front), handles to -Z | the shed's wheelbarrow (16 planks or 4 logs): node `wheel` turns about X (pivot on the axle, 0.2 high). Spots load (0, 0.5, 0) tray middle, handles (0, 0, -0.85). Icon `wheelbarrow` |
| ranch structures (finished look) | `assets/models/full/art/`: saw_bench_shelter, hand_pump, silo_feeder, feed_mill, smokehouse, beehive_stand | shelter 3.7 x 2.6 x 2.9 (the saw bench stands under it at spot bench (0, 0, 0.1)); pump 0.70 x 1.44 x 1.56 (node `handle` pivots at its fulcrum); silo 4.65 x 6.73 x 3.86 (round, 2.6 across, ladder at +Z, chute and trough to the front right); feed mill 2.7 x 2.7 x 2.3 (node `crank`); smokehouse 2.8 x 3.7 x 2.8 (door at +Z); beehive stand 1.6 x 1.12 x 0.63 (two hives) | ground, middle, front +Z | design 11.3 structures (`structures_extra.py`); the saw bench shelter is the MUST one |
| products and tools | `assets/models/full/art/`: honey_jar, cheese_wheel, cheese_press, cheese_rack, chainsaw | jar 0.12 x 0.15 x 0.11; wheel 0.37 x 0.10 x 0.36; press 0.70 x 1.49 x 0.45; rack 1.25 x 1.60 x 0.50 (eight wheels); chainsaw 0.22 x 0.32 x 1.02 (bar to +Z) | ground, middle | icons honey_jar, cheese_wheel, tool_chainsaw, kit_hand_pump, kit_beehive |
| Hollowbrook-only pieces and the belt | `assets/models/full/art/`: furn_grandfather_clock, furn_gramophone, furn_school_desk, furn_rocking_horse, furn_old_shop_sign, furn_brass_lantern, champion_belt | clock 0.72 x 2.40 x 0.37; gramophone 0.57 x 0.86 x 0.69; school desk 0.85 x 0.81 x 0.90 (bench at +Z: sit (0, 0.42, 0.33)); rocking horse 0.40 x 1.00 x 1.20; shop sign "FEED & SEED" on a wall bracket (wall at z = 0, sign 1.7-2.45 high, sticks out 1.0); brass lantern 0.24 x 0.54 x 0.24 (glass `glow_shade`); belt 1.10 x 0.03 x 0.26 | floor middle, use +Z | `hollowbrook.py`; icons `furn_<name>`, `champion_belt` |
| trailer_big (+ _ramp_down) | `assets/models/full/art/trailer_big.glb`, `trailer_big_ramp_down.glb` | 2.64, 2.44, 8.93 (box 7.2 x 2.2) | as the stock trailer (triple axle at z -0.9 / 0 / 0.9) | "Bramble Longhorn" big stock trailer (6 big or 10 small animals): the stock trailer stretched, LONGHORN plate. Spots: hitch (0, 0.42, 5.10), ramp_foot (0, 0, -5.35), pen_middle (0, 0.46, 0); node `ramp` as the stock trailer |
## Art seat 1 - farm animals (`assets/models/toon/ranch/`, made by `art_src/scripts/animals/*.py`)
Animated bodies in the pack's rig family (one skinned mesh, the clips Idle, Idle_2, Idle_Headlow, Walk, Gallop,
Eating, Rest, Death, Carcass). Real size in metres, origin on the ground under the middle, facing +Z. Rows in
`HumanBody.MODELS`; a species picks its model through `scripts/ext/art/art_animals.gd` (`CHAR`, young = `<model>_young`),
colour sets by material name (`ArtAnimals.coat_for`). Outside the pen (arms, crates, yard, straw):
`ArtAnimals.body(parent, type, young, animal_id, clip, still)`.
| Species (type) | Model row / file | Height | Young row / file | Height | Colour sets |
|---|---|---|---|---|---|
| chicken | `hen` / hen.glb (+ `rooster` / rooster.glb) | 0.418 (0.533) | `hen_young` / chick.glb | 0.121 | red-brown, white, speckled, black |
| duck | `duck` / duck.glb | 0.407 | `duck_young` / duck_young.glb | 0.122 | Pekin, khaki, black |
| turkey | `turkey` / turkey.glb | 0.906 | `turkey_young` / turkey_young.glb | 0.157 | bronze, white, black |
| pig | `pig` / pig.glb | 0.874 | `pig_young` / pig_young.glb | 0.367 | pink, black, saddleback, ginger |
| sheep | `sheep` / sheep.glb (mesh "Fleece", shape key "Shorn") | 1.085 | `sheep_young` / sheep_young.glb | 0.642 | Suffolk, cream, brown |
| goat | `goat` / goat.glb | 1.233 | `goat_young` / goat_young.glb | 0.624 | Alpine, white, black, grey |
| cow, steer | pack `cow` (kept) | 1.55 | `cow_young` / cow_young.glb | 0.962 | brown, black, red, cream (pack cow too) |
| horse | pack `horse` (kept) | 1.85 | `horse_young` / horse_young.glb | 1.52 | bay, white, chestnut (foal) |
| tack: saddle (+ saddlebags.glb, same origin) | `assets/models/full/art/saddle.glb` (static, `art_src/scripts/props/saddle.py`) | 0.66 x 0.80 x 0.68 (blanket to stirrups) | origin = the underside of the seat on the back, front +Z | made for the pack horse at 1.85 m: put it on a BoneAttachment3D of the horse's "Torso" bone at the top of the back (proof: shots/full/saddle_frames/) |
| eggs | `assets/models/full/art/egg.glb`, `egg_brown.glb`, `egg_duck.glb` (`art_src/scripts/props/egg.py`) | 0.057 x 0.043 (duck 0.064 x 0.046) | origin under the middle, lying, long axis X | the egg and duck egg icons are made from them; free for any seat that shows an egg |
## Art2 seat (game, predators, bear, fish, butchering pieces) - final models
Animals are skinned GLBs in the pack's rig family (bone names, `IKFrontLeg/IKBackLeg` markers), played by `HumanBody`
through their `HumanBody.MODELS` id. Real size in metres, origin on the ground under the middle, nose to +Z.
Clips every one has: `Idle`, `Idle_2`, `Walk`, `Gallop`, `Eating`, `Rest`, `Hit` (shot: jolt and stagger), `Death`,
`Carcass` (one picture: the end of Death, eyes closed); the pack wolf and fox have the pack's `Idle_HitReact_*` instead of `Hit`. Scripts in `art_src/scripts/animals/`, pictures `shots/full/art_<name>_*.png`.

| Name (MODELS id) | Path | Size (x, up, z) | Extra clips | What it is for |
|---|---|---|---|---|
| doe | `assets/models/toon/ranch/doe.glb` | 0.33, 1.46, 1.41 | Idle_Headlow, Alert | white-tailed doe (`deer.py`) |
| buck | `assets/models/toon/ranch/buck.glb` | 0.69, 1.91, 1.55 | Idle_Headlow, Alert | the buck with antlers (`deer.py buck`) |
| wolf | `assets/models/toon/ranch/wolf_pack.glb` | pack wolf, 1.00 high | Stalk, Carcass added | the Quaternius wolf kept, clips added by `pack_clips.py` |
| fox | `assets/models/toon/ranch/fox_pack.glb` | pack fox, 0.75 high | Stalk, Carcass added | the Quaternius fox kept, clips added by `pack_clips.py` |
| wild_dog | `assets/models/toon/ranch/wild_dog.glb` | 0.22, 0.86, 1.08 | Stalk, Attack, Bark, Alert | feral dog, sandy, curled tail (`canids.py dog`) |
| bear | `assets/models/toon/ranch/bear.glb` | 0.61, 1.14, 2.15 | Flee, Rear, Attack (swat), Hit | the castle bear (`bear.py`); `combat_bear.gd` plays it (scale 1.15) |
| boar | `assets/models/toon/ranch/boar.glb` | 0.37, 0.92, 1.59 | Idle_Headlow, Alert, Attack | wild boar (`boar.py`) |
| hare | `assets/models/toon/ranch/hare.glb` | 0.15, 0.39, 0.54 | Idle_Headlow, Alert; Walk is a hop | hare (`hare.py`) |

Butchering pieces (`art_src/scripts/hunt/game_props.py`) at the hunt seat's stand-in paths in `assets/models/full/hunt/`:
wrap_small / wrap_medium / wrap_large, quarter, hide_roll, pelt_roll (wolf), antlers - plus two new ones of the same
kind: `pelt_dog_roll.glb` (0.49, 0.20, 0.24, sandy), `pelt_hare_roll.glb` (0.29, 0.11, 0.11) and `hare_dressed.glb`
(0.13, 0.13, 0.33, the dressed hare as a small tied bundle, thick end +Z). The antlers stand
0.45 high on their board (the stand-in said 0.35).
Fish (`art_src/scripts/fish/fish.py`): `assets/models/items/fish_{minnow,perch,trout,rainbow,pike,golden}.glb`, same
lengths, origin at the tail base (the grip), head up. Icons (`tools/make_icons.sh`): `assets/ui/icons/items/` -
fish_*, hide_deer, pelt_wolf, pelt_dog, pelt_hare, hare_dressed, antlers, quarter_deer, carcass_deer/wolf/dog/boar,
animal_doe/buck/wild_dog/boar/hare/bear.
