# The new map: Evergreen Valley (master plan)

Seat `full/map`, 2026-11-11. Plan data: `data/map_plan.json` (written by `tools/map_plan_gen.py`, never by hand).
The game reads it through `scripts/mapplan/map_plan.gd` (`MapPlan`). Address book of every place:
`docs/full/MAP_PLACES.md`. Audit tool: `tools/map_audit.gd` (`--shot mapaudit`). Names of story places follow
`docs/full/GAME_DESIGN.md`.

## One page

**What was wrong.** Today's map is 900 x 900 m and its roads were typed as separate straight pieces in more than
20 files. Nothing knew the whole road network, so nothing could keep things off it. Measured tonight
(`shots/full/map_today_roads.png`, `map_today_objects.png`, `map_today_bad_sheet.png`):

| Today's map | Count |
|---|---|
| Roads that just stop (no junction, no turning place) | 23 (3 of them at nothing at all) |
| Road pieces not joined to the rest | 1 (the raceway circuit) |
| Mesh parts standing on a road (buildings, trees, fences, crates, parked cars, a power pole) | 194 |
| Things floating above the ground (outside the castle rock) | about 22 seen (167 raw, most are castle rocks and wall awnings) |
| Buildings sunk more than half | 26 raw (23 at the castle) |

**The new map** is one small region, 2.9 x 2.05 km (about 7 times the area), drawn below. It is planned like a real
place: a river valley with an old town on one bank and a newer city on the other, a ring road round both, suburbs
between town and ring, and one country road out to every far place.

![The whole region](img/map_plan_region.jpg)

- **One fast ring** (Evergreen Ring, 4.5 km, about 2.5 minutes a lap) round the city. Seven roundabouts where main
  roads meet it.
- **Main Street** runs straight from the west gate through Old Town, over the bridge, through downtown, to the
  railway station: a landmark closes the view at both ends. West of the gate it becomes Valley Road, the road to
  your ranch.
- **Your ranch is a 400 x 340 m plot** (13.6 hectares; today's is 100 x 116 m) in its own valley behind a ridge,
  1.07 km by road from the Old Town plaza. Wild forest to clear lies on three sides. Bramble Livestock Market
  stands at the corner of your drive; Whitetail Meadows (deer, no predators) is 750 m away up a dirt track.
- **A real city**: Old Town (short blocks round the plaza, The Honest Cut, Hearth & Home), New Evergreen (a 100 m
  grid with alleys, The Lucky Reindeer, Snow Globe Picture House, Pixel Sleigh Arcade, Snowglove Gym), three
  neighbourhoods of loops and crescents with three real cul-de-sacs, Motor Mile with Sleighway Motors.
- **New places have their land**: Northwind Airfield with a 760 m runway across the river, the fenced ruined town
  Hollowbrook in the far north-east corner (one chained gate), Starfall House hidden behind Larkspur Ridge on an
  unsigned lane through Wolf Ridge, with its own short airstrip.
- **Every place of today's game has a new address** (68 named places, `MAP_PLACES.md`), for example "88 Main
  Street" for the casino. Thirteen shops that buy goods have a buying door at the kerb with a parking bay.
- **It cannot go wrong the old way**: 773 lots are worked out from the roads, each with a front on a street and a
  door facing it. A lot that would touch a road, water or another lot is never made. Builders only fill lots.
  The plan's own check finds **0 problems**; the same audit tool that counted today's 23 dead ends must report 0
  on the new map.

![The city inside the ring](img/map_plan_city.jpg)

Drive times at normal speed (worked out from the road network):

| From the ranch gate to | Time | Distance |
|---|---|---|
| Bramble Livestock Market | 10 s | 80 m |
| Lake rink | 48 s | 0.9 km |
| Whitetail Meadows trailhead | 53 s | 0.7 km |
| Raceway | 70 s | 1.2 km |
| Old Town plaza | 71 s | 1.07 km |
| The Honest Cut (butcher) | 78 s | 1.2 km |
| Bear Woods campground | 88 s | 1.9 km |
| Downtown (The Lucky Reindeer) | 94 s | 1.4 km |
| Timberline Lumber Mill | 96 s | 2.1 km |
| Sleighway Motors | 104 s | 2.2 km |
| Snowcrown Castle (up the mountain road) | 141 s | 2.0 km |
| Hollowbrook gate | 114 s | 2.3 km |
| Northwind Airfield | 121 s | 2.7 km |
| Starfall House (by the hidden lane) | 134 s | 2.7 km |

Nothing is more than about two and a quarter minutes from the ranch at cruising speed (the old pickup is slower:
the design's "about two minutes to Old Town" holds). The long scenic drives are the ring (2.5 min), the lake
shore and Bear Woods loop and the west valley loop past the farms and the raceway (each a few minutes; not timed).

**Not done yet (honest):** this is data, pictures and the plan reader; nothing of the new map is built in the game
yet (the game does start with `-- --newmap`: no error lines, an empty new world with the old places standing on
the new ground heights). The first thing the road and lot builders build is the proof corner in section 4. The 91 pocket lots (small
parks and car parks in leftover gaps) are placed by rule and not yet looked at one by one.

More pictures: `img/map_plan_ranch.jpg` (the ranch plot with zones and the story's spots), `img/map_plan_west.jpg`
(west valley), `img/map_plan_east.jpg` (Hollowbrook, Wolf Ridge, Starfall House), `img/map_plan_oldtown.jpg`
(shop rows, buying doors, crossings), `img/map_plan_maple.jpg` (a neighbourhood close up).

---

## 1. Why today's map went wrong (what in the builders allows it)

1. **No single road list.** Roads live in `MapBuilder.SIDE_ROADS`, two constants (MAIN, LOOP), two inline pieces
   in `_build_roads`, 17 seat `roads()` functions, `PoiCastle.road()` and `PoiRaceway`. `TrafficGraph` guesses
   joins by stretching road ends 6 m. Nothing checks that an end joins anything: 23 dead ends.
2. **The loop is an ellipse laid over a rectangular town.** `MapBuilder.loop_point` runs through rows of
   buildings placed by typed coordinates: the library and two blocks stand across its centre line.
3. **Every builder has its own idea of where roads are.** `MapDense._road_dist` knows only three of them;
   `MapDense._reserve` reserves seat roads as boxes; `MapDressing._road_fences` leaves gaps by a fixed pattern,
   not where roads cross; poles are dropped every 1/44 of the loop, so one stands on Main Street.
4. **Build order decides who wins.** `MapDense._scan` only sees what already stands; `Ext.build` runs after it.
5. **There are no lots.** `MapDense._road_infill` stamps a house every 19 m along one road and a second row
   behind it facing the first row's back; nothing owns the ground a building stands on.
6. **Heights are sampled at one point.** A prop takes the ground height under its centre; a house sits on the
   lowest of five samples; fence rails are level between two posts. Flat areas are rectangles declared apart
   from what is built on them.

The new map removes each cause: one road graph (1), a street pattern designed with the town (2), one shared
answer to "how far is the nearest road" (3), lots reserved before anything is built (4, 5), and ground that is
shaped to the roads and lots instead of objects guessing the ground (6).

## 2. The plan

### 2.1 Size and shape
- Bounds x -818..2082, z -1300..750 (x east, z south). A 110 m rim of forest and rising mountains closes the
  edge; nothing is built there.
- **Where zero is.** The game's coordinates are chosen so that the ranch gate stands at (-168, 0), the drive
  runs west along z = 0 and the home clearing lies at height 0 - exactly where today's ranch is. Every number in
  `scripts/ranch_spots.gd`, `ranch_v2.gd`, the land seat's parcels and the build rules is therefore still true on
  the new map, untouched. (The generator is written in a "town frame" with Main Street on z = 0 and moves
  everything by `origin` = (682, -250) when it writes the JSON; `MapPlan.origin()` gives it. Old Town plaza is
  near (832, -205).) Heights: the home clearing is 0, Old Town about 3, the lake ice -0.2, the castle shelf 45.
- A river (Silverrun) comes from the north into Glimmerfrost Lake, leaves it eastward, turns south between Old
  Town and New Evergreen and leaves the map in the south-east. The ice never runs uphill (its height is in the
  data). Seven bridges (two on the ring, three in town, the airfield road, the lake inlet).
- Landmarks you steer by: the castle on its mountain (north-west, seen from everywhere), the lake, the downtown
  towers, the station clock at the east end of Main Street, the runway lights in the south-east.

### 2.2 Road classes (data: `classes`)

| Class | Width | Beside it | Traffic speed | Feel | Where |
|---|---|---|---|---|---|
| highway | 14 m, 4 lanes drawn | 14 m green buffer, no buildings | 86 km/h | fast, wide curves, max 5 % slope | Evergreen Ring |
| main | 12 m | 3 m sidewalks | 50 km/h | busy, lights | Main St, Holly St, Juniper Ave, Mill Rd, Foundry Rd, Motor Mile, Airport Rd |
| road | 9 m | verge | 61 km/h | open country | Valley Road, Old Creek Lane, Raceway Road |
| street | 8 m | 2 m sidewalks | 36 km/h | quiet, parked cars | all town and neighbourhood streets |
| lane | 6.5 m dirt | verge | 40 km/h | winding, scenic | Lakeshore Drive, Castle Road, Bear Woods Road, Sled Hill Road, Meadow Track, the ruins |
| alley | 5 m | walls | 18 km/h | service | two alleys in the downtown core |
| drive | 5 m gravel | verge | 22 km/h | private | Ranch Drive, the unsigned lane to Starfall House |

Totals: 28.2 km of road (ring 4.6, main 6.4, streets 10.0, lanes 4.9, country road 1.6), 54 named streets,
114 junctions and road ends, 177 road pieces.

### 2.3 Junctions are chosen by rule (data: `nodes[].type`)

| Type | Rule | Count |
|---|---|---|
| roundabout | a main or country road meets the ring (15 m kerb radius) | 7 |
| signal (traffic light) | two main roads cross, or a street crosses Main Street | 15 |
| stop for the side road | a street or lane meets a main or country road | 30 |
| give way (T) | street meets street as a T; a lane meets the ring | 32 |
| all-way stop | street crosses street | 7 |
| driveway apron | an alley or private drive meets a street | 7 |
| turning circle | the end of a cul-de-sac (11 m kerb radius, houses round it) | 8 |
| ends in a place | the road ends in a paddock, yard or forecourt | 3 |

There is **no other kind of road end**. A road that stops without a circle or a place is a finding.
Cul-de-sacs exist only where a town has them: Mistletoe Court, Candy Cane Court, Nutcracker Court (homes), and
the castle forecourt, the station front, the hangar lane, the Starfall forecourt, the Whitetail trailhead.
180 zebra crossings (data: `crossings`) lie on every arm with a sidewalk at lights and stop junctions.

### 2.4 Districts and why they stand where they stand (data: `districts`)

| District | Where | Why there |
|---|---|---|
| Old Town | west bank, round the plaza | where the valley road has always crossed the river |
| New Evergreen (downtown) | flat east bank, river to railway | room for a grid; casino, cinema, arcade, city hall, Snowglove Gym, FreshMart |
| Maple Hill | north-west inside the ring | old family streets on a gentle hill, school, snowman park |
| Riverside | south-west inside the ring | homes on the river meadow, river drive, fun fair, Windmill Green |
| Pinewood Heights | north-east inside the ring | the avenues carry on north into a loop |
| Motor Mile & the Works | south-east inside the ring | noisy trades by the ring exit to the airfield: Sleighway Motors, Wrench & Wreath, Tinsel & Torque, trailer yard, Timberline Lumber Mill |
| Northwind Airfield | south-east, across the river | the only big flat plain, clear approaches east and west; runway 760 m, office, hangars 1 to 4 |
| The Ranch | west, behind a ridge | its own valley, 1.07 km from the plaza; gate on Ranch Drive off Valley Road |
| Farms of the West Valley | along Valley Road, Sled Hill Road, Old Creek Lane | neighbours between you and town: Bramble Livestock Market, auction, Snowberry Farm, tree farm, windmills, 18 farm lots |
| Whitetail Meadows | rolling hills north of the ranch valley | the gentle hunting ground: deer and hares, no predators; Meadow Track ends at its trailhead sign |
| Glimmerfrost Lake | north-west, outside the ring | the ring runs along its south shore; rink and cocoa cabins on the shore drive |
| Snowcrown Castle | north-west mountain | the landmark on a level shelf at the top; Castle Road climbs to it in three hairpins (1 km); The Hollow Note cave bar is cut into the cliff above its second leg |
| Bear Woods | north | deep forest loop road: campground, North Pole Lodge, Bramble's Range (out of earshot) |
| Wolf Ridge | forested ridge in the east | between Hollowbrook and Starfall House; the hidden lane runs through it |
| Hollowbrook (ruined town) | far north-east corner | end of the old branch line; fenced, one chained gate on Old Mill Road; schoolhouse, Thistle workshop, clock tower at the far east end, square |
| Starfall House (hidden) | east, behind Larkspur Ridge and the old railway | no sign on the ring; the lane looks like a logging track; the gate stands after the bend; its own 230 m airstrip |
| Frostbite Raceway & Snowblast Dragway | south, outside the ring | noise bothers nobody |
| Evergreen Station | east end of Main Street | closes the view down Main Street |

Wild areas (data: `wild`, ids are what `HuntExt.zone_at()` answers; design 9.1 and 13.1):

| Id | Animals | Predators | Signs at |
|---|---|---|---|
| `bear_woods` | bear, deer, boar | yes | both ends of Bear Woods Road, the lodge |
| `wolf_ridge` | wolf pack, deer, boar | yes | the hidden lane where it enters the trees, Old Mill Road |
| `hollowbrook` | wild dogs; wolves at the tower end at night | yes | the chained gate |
| `whitetail_meadows` | deer, hares | **no** | the trailhead at the end of Meadow Track |

No other ground has predators: `MapPlan.is_wild()` is false on the ranch, in every town and on Whitetail Meadows.
Wolf Ridge keeps 50 m off the ring and ends at the gate of the hidden lane, so Starfall House itself is safe.

### 2.5 The ranch (data: `ranch`; design 7.1)
![The ranch plot](img/map_plan_ranch.jpg)
- Plot 400 x 340 m at x -568..-168, z -170..170. Gate at (-168, 0) on Ranch Drive, 50 m from Valley Road.
- **Today's ranch stands in it unchanged**: its clearing (x -268..-168, z -58..58, the `yard` zone) is level at
  height 0, its gate is the plot's gate, the land seat's nine parcels lie round it as today. Under `--newmap`
  `MapBuilder` still calls `_build_ranch()`, so house, barn, pens, plots, parking and spawn all work at once; the
  run-down start replaces them when its package lands.
- Zones (`MapPlan.ranch_zone(id)`): `yard` (the home clearing: cabin, porch, well, tool shed with the saw bench,
  woodpile, parking pad, first field block, old barn and coop), `parcels` (the nine wild parcels round it),
  `barn_meadow` (100 x 100 m, level, west of the parcels), `fields` (room for more fields north of the yard),
  `hill_top` (a 9 m rise in the north-west: the best view), `woodlot`, `west_meadow`, `creek_pasture` with the
  `pond`, `far_meadow` (a level strip 240 x 30 m along the south fence for the ranch airstrip).
- The 24 ranch spots of the design (`gate`, `mailbox`, `cabin_door` ... `far_meadow`) are in `spots` at the very
  numbers `Spots` derives from `RanchSpots` today (cabin door at (-241, -32), well at (-237, -8) ...), so the
  story finds the same places on both maps; so are the 24 spots of the other places. `MapPlan.feed_spots()` hands
  all 48 to `Spots`.
- A 90 m belt of wild forest to clear on the north, west and south sides (reserved, so no neighbour lot can land
  there): the land seat's parcels are re-laid in it.
- The ridge (16 m) between Valley Road and the plot hides the town: the road crosses its saddle into your valley.

**RanchSpots on the new map** (`scripts/ranch_spots.gd`, end of file): every constant stays true on both maps
(the plan puts today's ranch on its plot unchanged). The new questions answer from the plan when `--newmap` is on
and from today's ranch otherwise: `RanchSpots.land()` (the whole plot / today's clearing), `on_land(x, z)`,
`zone(id)` and `zones()` (rows [id, name, Rect2]: Home Yard, Barn Meadow, North Fields, Hill Top, Woodlot, West
Meadow, Creek Pasture, Duck Pond, Far Meadow, Wild Parcels), `meadows()` (the open land of design 7.1),
`spot(id)` (the 24 spots of 7.1) and `today_spots()` (the one table `Spots` and the plan share). The unit test
"ranch on the new map" checks that the plan's spots are today's spots, the meadows are gentle and big enough
(four of 40 x 30 m or more) and Far Meadow fits the airstrip (240 x 30 m).

### 2.6 Lots: how "nothing on a road" is made impossible
The lot grammar (in `tools/map_plan_gen.py`, results in `lots`):
1. Every street has a **corridor**: carriageway + sidewalk (or green buffer). Nothing but street furniture made
   by the road builder itself may stand in a corridor.
2. Big named places get a **pad** first: a rectangle with its front on a named street (54 pads).
3. Then the grammar walks both sides of every street and lays lots side by side: frontage on the corridor edge,
   depth away from the street. **The district decides the kind**: shop row in Old Town (14 x 24 m, building on the
   sidewalk), block in downtown (24 x 36 m, back to the alley), house in the neighbourhoods (22 x 30 m, 6 m front
   yard, driveway), big lot on Motor Mile (52 x 46 m, forecourt), farm lot in the valley (54 x 56 m), ruin lot.
4. A lot is **only created** if its whole rectangle keeps off every corridor, off water (5 m), off reserved ground
   (plaza, river parks, the ranch, the runway) and off every lot already made. Otherwise the grammar moves 3 m on.
5. Gaps left in the two town districts become **pocket lots** on purpose (12 x 18 m): two in three a pocket park,
   one in three a small car park.
6. Each lot carries: corners, front point, **door point and facing** (towards its street), building box, kerb
   point for the driveway, pad height, house number, address, district. Houses round a turning circle face its centre.
7. House numbers: odd on the left, even on the right, counting from the start of the street.
8. A shop that buys goods also carries its **buying door** (just inside the lot at its kerb side) and the
   **bay** on the carriageway beside it, where a pickup with a trailer parks.
9. A builder may place things **only inside a lot it was given** (building inside the building box, fence on the
   lot lines, path from door to front point, driveway from kerb point). It never asks "is this spot free?".
   Trees and rocks ask exactly one question: `MapPlan.free_ground(x, z, r)`.

Counts now: 363 house lots, 103 shop lots, 89 downtown lots, 14 big lots, 18 farm lots, 41 ruin lots, 91 pocket
lots, 54 pads; 1,349 parking bays (kerb bays on the right-hand side of town streets between the driveways, rows
in the car park and on forecourts).

![Maple Hill close up](img/map_plan_maple.jpg)

**Density (the owner: "dense with houses like a real residence and city").** House lots in Maple Hill, Pinewood
Heights and Riverside are 16 m wide (22 m elsewhere): the widest house of the kit (13.5 m with its garage) keeps
1.25 m to each lot line, so neighbours stand 2.5 m apart; their driveways end at the house front (the garage door),
never beside the house. On the streets within 300 m of Old Town's middle the house lots become town-house rows
(block lots), so the town thins out from Old Town's shops through rows of town houses to the house streets.
Houses: 363 -> 445, plus 48 town-house rows; lots 771 -> 902; findings 0, every box level. House numbers moved
with it (docs/full/MAP_PLACES.md is rewritten by the generator): never type an address, ask `MapPlan`.

### 2.7 Ground: how "nothing floats" is made impossible
`MapPlan.height(x, z)` is the one answer to "how high is the ground here". It is built in this order:
1. Base land: a gentle formula (long waves of 2 m) plus named hills (`terrain.hills`: Snowcrown 66 m, Sled Hill
   26 m, the ranch ridge 16 m, Larkspur Ridge 24 m ...) plus the rim.
2. The river valley: within 40 m of water the banks come down to 0.8 m above the ice, level across the water.
3. Level grounds (`flats`): runway and apron, drag strip, Starfall strip, the plaza, the ranch yard, Barn Meadow,
   Creek Pasture and Far Meadow are flattened to one height each and blended out.
4. **Roads, graded first in the plan.** Junction heights are relaxed until no stretch is steeper than its class
   allows (ring 5 %, streets 7 %, lanes 9 %); every road point in the data has its height (`edges[].pts` =
   x, z, y). Inside the corridor the ground IS the road height; over the next 24 m it blends back (cut or fill,
   no steps).
5. **Each building stands on a level pad**: the building box plus 1.5 m is flat at the height of the street at
   its door (+12 cm), blended into the yard over 6.5 m. The yard itself slopes with the street, as in a real
   town. Fences follow lot lines post by post on the ground (rails from post top to post top).
6. Water beds are cut last (1.4 m under the ice), also under bridges; a bridge deck keeps the road's grade.

`MapPlan.surface_height()` gives what you stand or drive on (the deck on a bridge, the ice on water).
`MapBuilder.height()` (336 callers in 87 files) forwards to `MapPlan.height()` when the new map is on.

**No steps, by arithmetic (plan v6, after the ground builder measured them).** `MapPlan.height()` once took the road
height from the single nearest road piece and levelled lots one after the other; where the nearest piece changed
(junctions, bends) the road height jumped (worst 0.35 m), and a later lot's blend pulled an earlier lot's box off
level (100 boxes, worst 0.52 m). Now:
- `MapPlan.road_height(x, z)`: every road piece whose corridor edge is within 6 m of the nearest one's shares the
  height, weighted (nearest + 6 - its own)^2, each carrying its own grade on 3 m past its ends. One straight road at
  one grade gives exactly its own height; where pieces meet the height is shared, so it cannot step.
  `surface_height()` (the carriageway, the ice, the ground) and `height()` both use it: the road builder lays its
  deck and the ground builder its ground on the same numbers.
- Pads: among the level lots within 8 m, the boxes within 1.5 m of the nearest box share the pad height, weighted the
  same way: inside its own box a lot's floor always wins, whatever the order; the level weight rises from 0 at a road
  corridor's edge to 1 at the box, so a shop on the sidewalk is level too.
- Roads are rounded vertically: along each road (through its bend nodes) the change of slope per metre stays under
  3 / v^2 with v = 1.3 x the class's cruise speed (a fast car is pushed up or down at most about 3 m/s2 at a crest);
  turning-circle rims stay level. No two centre-line points closer than 3 m. Roads that ended a few metres short of
  the ring now end on it (Holly Street, Main Street, Juniper Avenue: proper roundabouts, no 1.5 m edges).
- Checks: `python tools/map_steps.py` (every carriageway on a 0.5 m grid) and `python tools/map_pads.py` (every level
  box) use `tools/map_height.py`, line for line the GDScript; the unit test "plan smoothness" (`MapPlan.height_check()`)
  samples every junction and every box. Builders that copied the old arithmetic must copy the new.

**Where a pad meets its street (plan v6.2).** The 2 m outside every road corridor stay at the road's height
(`MapPlan.PAD_ROAD`); every building box stands at least 3 m clear of every corridor (`BOX_GAP` in the generator,
checked against all roads, not only the lot's own); a lot's height is its street's height at its front point
(interpolated). Between the road-level band and the box the pad's weight ramps over the whole gap, so a house 6.6 m
back meets its street on a gentle slope and a shop 3 m back over one metre. On a climbing street a level pad still
ends up above or below the sidewalk at the box's corners: every lot carries `front_step` (metres, + above the street,
- below, at the worse front corner). Where |front_step| > 0.5 m (`STEP_WALL`) the lots builder draws steps or a low
retaining wall along the front: today 9 lots (pad_northpole, pad_range, pad_livestock, MistletoeCourt_2, pad_dealer,
pad_school, pad_hangars, SledHillRoad_1, SledHillRoad_3). The unit test counts those meeting places apart from steps.

**Pads win over the rim.** The rim (forest and mountain, `rim` = 110 m inside `bounds`) rises with
`MapPlan.rim_dist(x, z)`, not the plain distance to the edge. Where a flat with its ramp (or a reserved area) comes
within the rim's width of an edge, the whole rim is squeezed into the room left between the ramp and that edge (at
least 20 m), easing back to its plain width over 80 m beside the pad (`RIM_SIDE`). So the rim starts beyond the pad's
edge + its ramp: no rim height and no rim wood on it. Today only the airfield does this (its east end is 60 m from the
east edge, its south side 90 m from the south edge). `base_height`, the ground builder (`Eval.base`, same function) and
the rim forest use it; the unit test checks every flat near the edge (no rim on it or its ramp, level inside), and
`--shot mapguard` casts rays over the runway's east end (nothing standing on it, ground at the plan's level).

### 2.8 Traffic, parking, walking
- The lane graph is made from `MapPlan.lane_edges()` and `nodes()`: one traffic lane each way on every class
  (the ring is drawn with four lanes; traffic keeps right), stop lines 7 m before a junction, lights at the 15
  signal nodes, roundabouts as one-way circles of 15 m radius, alleys and private drives carry no town traffic.
  `TrafficGraph._roads()` is replaced by an adapter over the plan; the rest of the traffic code stays.
- Parked scenery cars stand only in `MapPlan.parking_bays()`.
- Walking: sidewalks on main roads and streets, zebra crossings from `MapPlan.crossings()`; every door has a
  path to its front point on the sidewalk, so every door is reachable on foot.

**Kerb parking (the roads seat's rule).** Bays only where traffic still passes: streets 8 to 10 m wide get them
on one side (the side alternates block by block), carriageways of 11 m and more could take both sides (main roads
keep their kerbs for buying bays), narrower roads none; no bay within 15 m of a junction; a bay hugs the kerb (the car
stands 0.1 to 2.0 m from it), so 3 m stay clear each way past it. The audit does not count a parked car standing in
its marked bay, nor the bay strip's deck samples; a car reaching into the driving lane is a finding.

### 2.9 The rules, each one a check (plan check now, game audit after building)

| Rule | Plan check (`findings` in the JSON, must be empty) | Game check |
|---|---|---|
| No dead end without a turning place | node with one arm that is not a circle or a place | `map_audit.road_findings.dead_ends`, `MapPlan.selftest()` |
| Every road joined to the network | one connected graph | `road_findings.islands` |
| Sensible junctions | arms at least 40 degrees apart, junctions at least 14 m apart, at most 4 arms | `road_findings.bad_junctions` |
| No road too steep | slope within the class limit | - |
| Nothing on a road | every lot re-tested against every corridor, independently of the grammar | `scene_findings.on_road`, `MapPlan.selftest()` |
| Lots never overlap | every pair of lots tested | - |
| Every building fronts a street | front point within 1.5 m of a corridor (pads: 11.5 m, forecourt) | `MapPlan.selftest()` |
| Nothing floats or is buried | every house box stands on level ground (`MapPlan.selftest()`) | `scene_findings.floating`, `sunk` |
| Every place reachable by car | the drive-time table needs a route to every listed place | `MapPlan.route_info()` |
| The design's needs | ranch gate 1.0 to 1.6 km from the plaza; all 48 named spots placed | `Spots.selftest()` |

Today's plan: **0 findings** in its own check, and the audit tool's road checks run on it inside the unit tests
(`map_audit.plan_selftest()`): 54 streets, 101 junctions, **0 dead ends, 0 pieces not joined, 0 badly shaped
junctions, 0 roads ending at nothing**. Today's map with the same tool: 23 dead ends, 1 island, 194 parts on roads.
The scene checks (on road, floating, sunk) can only run once something is built: first on the proof corner.

**The game audit of the built new map** (`-- --newmap --shot mapaudit`, tools/map_audit_new.gd; run it with a window,
`--low --window 0,0,960,540`, because trees and posts are MultiMesh instances that a headless run cannot read). It
prints one line per district and a verdict, for example
`[mapaudit] maple | plan roads 0 | road 412 samples: missing 0, off grade 0, covered 0 | ground over road 0 | on road 0 | floating 0 | sunk 0 | doors 48: facing away 0, blocked 0 | lots 48/52 built | findings 0`
and `[mapaudit] NEW MAP: 0 findings in 0 districts | parts built: ... | VERDICT PASS`. Road decks are sampled
every 8 m on the centre and both lanes (a ray must meet PlanRoads / PlanJunctions within 15 cm of
`surface_height`); ground meshes must stay under every carriageway; things are judged against the plan's surface
with merged batches split into their pieces; every PlanLots door must look at its street with 4 m free in front.
Places not re-housed yet are counted on a line of their own. `bash tools/dev/map_audit_bcd.sh` runs it on this
branch with full/mapb, full/mapc and full/mapd merged in a throw-away commit; `python tools/map_audit_new_draw.py`
draws the findings over the region (shots/full/map_audit_new.png). **The lead merges a map builder's work only
when its districts read `findings 0`.**

### 2.10 What it costs to draw
Today's limits (PROGRESS "Speed-up": never under 40 pictures a second on Medium, 0.7 ms scripts per tick) hold if:
- **Districts sleep.** Each district is one node; beyond 450 m from every player it is hidden and its lights,
  people and animated things are off (the existing `LodHub`). The ring's green buffer and the hills hide the pop.
- **One draw per repeated thing per district**: houses of one model, fences, lamps, trees as MultiMesh; road,
  sidewalk and markings of a district as merged meshes (`static_merge.gd`).
- **Ground in 200 m tiles** (about 160 tiles): near tiles 4 m grid with collision, far tiles 16 m grid without.
- Budget per district in view (data: `districts[].budget`): at most about 1000 draw calls and 600,000 triangles
  for the heaviest (downtown), 600 / 300,000 for a neighbourhood. Target: at most three districts awake at once
  from any point - this is a target to measure with `--shot census` per district, not yet a measured fact.
- Collision: buildings are boxes; ground tiles and road meshes only near players.
- `MapPlan.height()` costs some tens of microseconds per call (not measured yet): ground and scatter builders call it once per vertex or
  object at build time and keep the result; nothing calls it per frame.

### 2.11 Map screen, minimap, route finder
All three read the plan through `MapPlan`: `edges()` by class (line width from `road_class()`), `districts()` as
tinted areas with names, `places()` with names, addresses and kinds (the filter list), `wild_areas()` shaded with
a paw or antlers, water, the ranch plot and zones. `MapPlan.route_info(from, to)` gives the route line, its
metres, seconds and street names; a pin anywhere works because the route starts and ends at the nearest road
point. `MapPlan.address_at()` names any point ("14 Maple Lane").

## 3. How to build it (work packages)

Kept from today: `Toon`, `Props`, `RoadLook` (shader and markings), `static_merge.gd`, `draw_lod.gd`,
`lod_hub.gd`, the traffic cars and lights, every place's own builder (castle, raceway, casino, cinema, arcade,
cave bar, rink, shops and their interiors), `Ext` as the plug-in board.
Replaced: `MapBuilder` road and ground parts, `TrafficGraph._roads()`, all `flat_rects()` / `roads()` of the
seats, `MapDense` placement search, `MapDressing._road_fences/_roadside/_neighborhood/_new_city`,
`MapExpansion._suburb/_east_avenue/_back_street`.
Thrown away: `MapBuilder.SIDE_ROADS/EXTRA_FLAT/LOOP_*`, `MapDense._find_spot/_scan/_reserve/_road_infill`,
`HomesExt` and `CityExt` street lists.

The biggest job is not geometry: **1,803 typed coordinates in 73 seat files** and 158 uses of `RanchSpots`
place things by number. Each place must take its position from its pad instead (`MapPlan.anchor("casino")` gives
the pad's origin and facing; the place's own numbers become offsets from it).

The build hook: `MapBuilder.build()` calls `scripts/mapplan/plan_world.gd` when the new map is on. It loads each
part by path if the file exists and calls its `static func build(root: Node3D) -> void`: `plan_ground.gd`,
`plan_water.gd`, `plan_roads.gd`, `plan_junctions.gd`, `plan_lots.gd`, `plan_signs.gd`, `plan_forest.gd`,
`plan_traffic.gd` (in this order). Parts need no `class_name` (a new class name needs an import on every seat).

**The small test world:** `-- --newmap --yard` builds only the ranch plot with its wild belt, the corner with
Bramble Livestock Market and about 300 m of Valley Road (`scripts/mapplan/plan_yard.gd`: plain ground and plain
roads, a second or two) with today's ranch standing on it, and prints a `[yard]` line with the build time. It is
for the ranch, item, animal, hauling and story builders; the full map never uses that file.

The switch: `MapPlan.on()` is false until the lead flips `MapPlan.DEFAULT_ON`. Every builder builds and tests its
part with `-- --newmap` on the command line (or `BHR_NEWMAP=1`); without it today's map still runs untouched.

| # | Package | Files (owner only) | Needs | Proof | Time | Its FIRST report after 75 minutes shows |
|---|---|---|---|---|---|---|
| A | **Plan core**: `MapPlan` (all functions of 3.2), unit tests, `MapBuilder.height/side_roads/flat_dist` forward when on, `Spots` fed from the plan | `scripts/mapplan/map_plan.gd`, `tests/` row, marked blocks in `scripts/map_builder.gd`, `scripts/spots.gd` | this plan | unit tests, `findings` = 0 | 1.5 h | (the map seat) the function names committed, `MapPlan.selftest()` green |
| B | **Ground and water**: 200 m tiles from `MapPlan.height`, river and lake ice from `water`, rim, forest scatter through `free_ground` | `scripts/mapplan/plan_ground.gd`, `plan_water.gd`, `plan_forest.gd` | A | top-down picture matches the plan; `--shot census` | 2.5 h | one top-down picture of the whole region's ground beside `map_plan_region` (hills, valley, lake, rim in the same places), tile count and build milliseconds, a walk across a tile seam and down a river bank without a gap |
| C | **Roads**: ribbons per edge with data heights, junction patches, roundabouts, turning circles, sidewalks, kerbs, bridge decks and rails, markings through `RoadLook`, zebra crossings, street-name signs | `scripts/mapplan/plan_roads.gd`, `plan_junctions.gd`, `plan_signs.gd` | A | audit: 0 dead ends, 0 islands; drive every class | 3 h | the proof corner's roads (section 4): pictures 1 to 4 and the car driven up Mistletoe Court; then one roundabout and one bridge |
| D | **Lots and ordinary buildings**: fill house / shop / block / big / farm / ruin / pocket lots from model sets, driveways, door paths, lot-line fences, house numbers, one merged draw per district | `scripts/mapplan/plan_lots.gd`, `plan_houses.gd`, `plan_fences.gd` | A | audit: 0 on road, 0 floating in three districts | 3 h | the proof corner's lots (section 4): pictures 3 to 6 with the audit line `0 on road, 0 floating, 0 sunk`; then one Old Town shop row |
| E | **Traffic from the plan**: `TrafficGraph` adapter over `lane_edges()`, roundabouts, lights at `signals()`, parked cars in `parking_bays()`, police routes through `route()` | `scripts/traffic_graph.gd` (`_roads` only), `scripts/mapplan/plan_traffic.gd`, `scripts/road_look.gd` (SIGNALS) | A (C for pictures) | traffic unit tests, 10 min soak with 0 stuck cars | 2.5 h | the lane graph's own line (junctions, lanes, metres, curves) built from the plan, the unit test "every lane has a way out" green, a top-down picture of the lanes over the plan, the curves of one roundabout |
| F1 | **Re-house town places**: shops and interiors, plaza, casino, cinema, arcade, banks, FreshMart, Old Town extras -> `anchor()` | `scripts/ext/{casino,cinema,arcade,money,city,homes,life}*`, `scripts/store_interiors.gd`, `scripts/map_expansion.gd` | A, D | each place tour (`--shot ext_*`) from its new address | 3 h | three places standing at their anchors with their doors on the street (casino, cinema, one Old Town shop with its interior), each with its tour picture and a list of the places still to move |
| F2 | **Re-house country places**: castle and Castle Road, cave bar, rink and lake, raceway, drag strip, range, campground, lodge, sled hill, farms | `scripts/poi/*`, `scripts/ext/{cave,winter,racing,combat,rivers,farm}*`, `scripts/map_dense.gd`, `scripts/map_dressing.gd` | A, B | place tours | 3 h | the castle on its pad at the head of Castle Road and the rink on the lake shore, with tour pictures; the list of the rest |
| G | **The ranch on its plot**: `RanchSpots` from `ranch` data, the run-down start, land parcels in the wild belt | `scripts/ranch_spots.gd`, `scripts/ranch_v2.gd`, `scripts/ext/{land,build,start}*` | A, B | ranch tour | with the ranch block | the yard at the plan's spots (cabin door, well, shed, gate, mailbox) seen from the gate |
| H | **New places' shells**: Northwind Airfield (runway, taxiway, office, hangars), Hollowbrook fence and gate, the hidden lane's gate, Starfall strip, Sleighway lot | their seats | A, B, C | their tours | with those blocks | the runway and apron lying level on the ground from `feature("runway")` and `flats()`, seen from above and from the office door |
| I | **Screens**: map screen, minimap, route arrow, addresses from the plan | `scripts/map_screen.gd`, `scripts/ext/nav*` | A | UI tours | with the screens block | the map screen drawing the plan's roads by class with district names, and a route from the ranch gate to a pin |

Order: **A first** (function names are committed; insides complete by 03:15). Then B, C, D, E at the same time
(four builders, no shared files). Then F1, F2, G, H, I at the same time. The audit tool runs after every merge;
the lead should refuse a merge with findings. `SAVE_VERSION` (2) and `NET_REV` (8) were already bumped in step 0:
nobody bumps them again for the map.

**The riskiest parts**
1. *Graded roads and level lots on sloping ground* - the thing that made houses float and fences hang. It is the
   first target of C and D (section 4).
2. *Re-housing by anchor* (F1, F2): 1,803 typed coordinates. Mitigation: `MapPlan.anchor(id)` returns a
   `Transform3D`; a place's builder is wrapped in one parent node placed by the anchor, so its inner numbers stay
   and only its origin constant changes. Places whose code mixes world and local numbers (the rink on the lake,
   the castle road) need hand work: budget for them is in F2.
3. *Traffic on roundabouts* (E): new junction shape for the lane graph. Fallback: build them as signal junctions.

### 3.1 What is in `data/map_plan.json`
Units are metres; x east, z south, y up. Change the map only in `tools/map_plan_gen.py`, then run
`python tools/map_plan_gen.py` (rewrites the JSON, the address book and the pictures, prints `FINDINGS: 0`).
Builders ask the map seat (through the lead) for a change; they never edit the JSON.

| Key | What |
|---|---|
| `bounds`, `rim` | the region rectangle and the unbuildable rim width |
| `classes` | per road class: `w` carriageway width, `walk` sidewalk each side, `buffer` green strip, `speed` traffic m/s, `cruise` player m/s, `grade` steepest slope, `lanes`, `surface` |
| `nodes[]` | junctions: `id`, `x`, `z`, `y`, `type`, `deg`, `arms` (edge ids) |
| `edges[]` | one road piece between two nodes: `id`, `name`, `cls`, `a`, `b`, `pts` = [x, z, y] every 10-20 m, `len`, `max_grade`, `district` |
| `streets[]`, `circles[]`, `bridges[]`, `roundabout_r` | named streets, turning circles, bridges (edge, span, deck height), roundabout radius |
| `water` | lake ellipse with its ice height `y`; rivers as centre lines [x, z, ice y] with width; `bank`, `bed` |
| `terrain`, `flats[]` | the base-land hills; level grounds `{id, rect, y, blend}` |
| `districts[]`, `wild[]` | `id`, `name`, `kind`, `poly`, `budget`, `why`; wild: `animals`, `predators`, `signs` |
| `ranch` | plot, gate, yard, zones, spots, cabin box, wild belt width |
| `reserved[]`, `features[]` | ground no lot may take; runway, taxiway, apron, circuit, drag strip, squares, fences, gates, ponds |
| `lots[]` | `id`, `road`, `side`, `number`, `address`, `kind`, `use`, centre `x z`, `yaw`, `w`, `d`, `corners`, `front`, `door`, `face`, `bld`, `curb`, `y`, `district`, `level`, and for buying shops `buy`, `buy_bay` |
| `places[]` | `id`, `name`, `kind`, `lot`, `address`, `x z`, `today`, `district`, `buys` |
| `spots` | the 48 named spots `{id: [x, z]}` |
| `parking[]`, `crossings[]` | bays `{x, z, yaw, road, district, kind, lot}`; zebras `{node, edge, x, z, yaw, len, w}` |
| `drive_times[]`, `stats`, `findings` | the tables above; `findings` must be an empty list |

### 3.2 The functions builders call (`MapPlan`, final names)
Every function is documented in one or two lines above it in `scripts/mapplan/map_plan.gd`.

| Need | Functions |
|---|---|
| The switch | `on()`, `force(v)` (tests), `yard()` and `yard_rect()` (the small test world, `-- --newmap --yard`), `origin()`, `proof_corner()` |
| Ground | `height(x, z)`, `surface_height(x, z)`, `base_height(x, z)`, `surface_at(x, z)`, `water_dist(x, z)`, `water_at(x, z)`, `water_level(x, z)`, `free_ground(x, z, r)`, `flats()`, `bounds()`, `rim()` |
| Roads | `road_class(cls)`, `nodes()`, `node(id)`, `edges()`, `edge(id)`, `edge_points(id)`, `streets()`, `circles()`, `bridges()`, `road_dist(x, z)`, `on_road(x, z, margin)`, `nearest_road(x, z)`, `route(from, to)`, `route_info(from, to)`, `address_at(x, z)`, `side_roads_compat()` (the old list shape, for old code) |
| Lots and places | `lots(district_id, kind)`, `lot(id)`, `lot_at(x, z)`, `lot_xform(lot_or_id)`, `pads()`, `places()`, `place(id)`, `anchor(place_id)`, `door(id)`, `buying_door(id)`, `buying_bay(id)`, `label_places()` |
| Spots | `spots()`, `spot(id)`, `feed_spots()` |
| Areas | `districts()`, `district(id)`, `district_at(x, z)`, `wild_areas()`, `wild_at(x, z)`, `is_wild(x, z)`, `ranch()`, `ranch_plot()`, `on_ranch(x, z, margin)`, `ranch_zone(id)`, `features()`, `feature(id)`, `reserved()` |
| Traffic and walking | `lane_edges()`, `signals()`, `roundabouts()`, `parking_bays(district_id)`, `crossings()` |
| Nodes of the built world | `part_root(root, name)` (one parent per builder's part), `district_root(part, district_id)` (one node per district under it: what sleeps when far) |
| Checks | `selftest()`, `data()` |

Facing rule: `lot_xform()` and `anchor()` have +Z pointing at the lot's street. Models in this project face +Z,
so a model placed with that transform shows its front door to the street.

## 4. Proof corner: the first target of the road builder (C) and the lot builder (D)
Build this piece first, from the plan only, with `-- --newmap`. It holds everything that went wrong on the old map
in 230 x 180 m: a main road, a light-controlled junction, a four-arm stop junction, a street climbing a hill, a cul-de-sac with a turning
circle, houses on a slope.

**Where:** Maple Hill, the rectangle `MapPlan.proof_corner()` = x 482..712, z -485..-305 (`img/map_plan_maple.jpg`
shows it). Never type these numbers: ask `MapPlan` (the plan's zero point moved once already, see 2.1).
- Holly Street (main, 12 m + 3 m sidewalks) from Mill Road (682, -480) to just north of Main Street.
- The junction of Holly Street and Mill Road at (682, -480): type `signal` (two main roads, rule 2.3), three arms,
  traffic lights and zebra crossings: the road builder proves the light-controlled junction HERE.
- The junction of Holly Street, Sugarplum Street and Gingerbread Lane at (682, -350): type `stop_side_road`
  (rule 2.3: streets meeting a main road; lights are only where two main roads cross or a street crosses Main
  Street), four arms, stop lines on the two street arms, zebra crossings on all four.
- Sugarplum Street (street, 8 m + 2 m sidewalks) from Holly Street west to x 482; it rises 1.5 m.
- Mistletoe Court: leaves Sugarplum Street at (552, -350) as a `t_give_way`, climbs north 5 m in 90 m (7 %,
  the steepest street slope in town), is level for its last 15 m and ends in its turning circle at (552, -440),
  11 m kerb radius.
- Lots: the house lots of Mistletoe Court (three round the circle, the rest along the stem), Sugarplum Street 3
  to 12, Holly Street's west side, the Snowman park pad (`level: false`: keeps the land's shape).

**The tour is ready:** `-- --host --port <yours> --new --nosave --newmap --shot mapcorner --window 0,0,1600,900
--quit-after-sec 90` (`tools/map_corner_tour.gd`, through gslot). It takes the six pictures below from fixed
cameras and prints every number as `[mapcorner] ...` lines. C and D both run this same tour.

**What the pictures must show** (`shots/full/map_corner_*.png`; a failed one is a failed proof):
1. `map_corner_top`: straight down on the whole rectangle, next to the plan picture at the same framing. Roads,
   sidewalks, the circle, every house and driveway where the plan has them.
2. `map_corner_junction`: from the ground at Holly Street looking west into Sugarplum Street: the stop lines, four
   zebras, kerbs and sidewalks running round both corners without a gap, a step or flicker.
3. `map_corner_climb`: from Sugarplum Street looking up Mistletoe Court: one smooth slope, no stairs in the road
   or the sidewalk; houses left and right each with a level floor, the door facing the street, a driveway
   meeting the kerb and a path from the door to the sidewalk.
4. `map_corner_circle`: at the turning circle: round, the three houses facing its centre, and a car that has
   just turned round in one sweep (drive test, tyre tracks or two frames).
5. `map_corner_side`: low and side-on along the Mistletoe Court houses: no gap under any wall on the downhill
   side, no door or window buried on the uphill side, each yard sloping into the next.
6. `map_corner_fence`: a lot-line fence running down the slope: every post on the ground, rails from post to
   post, no rail in the air, none through the road or a driveway.

**What the numbers must say** (the tour prints them):
- `MapPlan.selftest()` empty; `map_audit.road_findings` on the plan's roads: 0 dead ends, 0 islands, 0 bad
  junctions; `map_audit.scene_findings` on the corner's node with `bounds` = the rectangle: 0 on road, 0 floating,
  0 sunk.
- For every house built: the largest difference between its floor and the ground at its four corners (must be
  under 5 cm), and the height of the road mesh against `edges[].pts` at ten points of Mistletoe Court (under 3 cm).
- Draw cost of the corner alone (`--shot census` style line): draws and triangles.

## 5. Re-housing today's places on the new map (the recipe)
Every place of today's game was built at fixed numbers on the old map. On the new map each has a pad (a lot of kind
`pad`, or a shop lot with `use: "place:<id>"`) at its new address. **Re-housing** = the place's own builder still
builds it from its own numbers, but inside one frame that the plan carries onto the pad; every question asked with
today's numbers is carried the same way. Without `--newmap` nothing changes: every helper below gives back today's
numbers exactly (the unit test "re-housing" checks it).

**The helpers** (`scripts/mapplan/map_plan.gd`, all identity on today's map):
| Call | Gives |
|---|---|
| `MapPlan.TODAY_FRAMES` | one row per re-housed place: `id: [x, z, front yaw, floor y]` = where its building stood today |
| `MapPlan.rehoused(id)` | true on the new map for a place with a row (use it to switch off what the plan replaces) |
| `MapPlan.rehouse_xf(id)` | the Transform3D that carries today's numbers (y from the place's floor) onto the pad |
| `MapPlan.from_today(id, p)` / `to_today(id, p)` | a point from today's numbers into the world, and back |
| `MapPlan.dir_from_today(id, d)` | a direction (a door's facing, a car's heading) |
| `MapPlan.door(id)`, `MapPlan.anchor(id)` | the plan's door point and the pad's frame (+Z looks at the street) |

**The recipe, step by step**
1. **Find where it stood.** Today's middle of the building and the way its door looks. Choose the middle so that
   today's FRONT WALL lands on the plan's door line: middle = today's front - half the plan's building depth
   (`lot.bld.d`, so the cinema's front z 253 - 15.4 = 237.6). If its floor was not at height 0 today (the cave
   pad is at 11 m), give the floor y as the fourth number. Add the row to `MapPlan.TODAY_FRAMES`.
2. **Put the whole place under one node and move that node once.** Build it exactly as today in its own node,
   then set `node.transform = MapPlan.rehouse_xf(id)` (on today's map that is identity: keep today's
   `position = Vector3(0, ground, 0)` in the else branch). If the builder reads back what it built
   (`_world_aabb`, `global_position` of its own pieces), build first and move the node last.
   A place that already has its own frame (the cave's `world()` / `local()`) only composes the plan's
   transform in front of it: `MapPlan.rehouse_xf(id) * Transform3D(Basis(UP, SITE_YAW), SITE)`.
3. **Turn every position check into the place's own numbers.** `contains(p)`, "is the player near the bar",
   "inside the rink" ...: `var q := to_local(p)` on the place's node (or `MapPlan.to_today(id, p)`), then today's
   comparisons unchanged. Requests the host validates (`Game.request` handlers with reach checks) do the same.
4. **Carry every point that leaves the place.** Map labels (`places()`), `Spots.put()`, teleports
   (`p.global_position = ...`), the player's facing after a teleport, sounds at a point, picture tours and tests:
   `MapPlan.from_today(id, p)` / `dir_from_today()`.
5. **Switch off what the plan already gives.** `flat_rects()` -> `[]`, `roads()` -> `[]`, `height_offset()` -> 0,
   the place's own access lane: the pad is level and its street runs past the door.
6. **Heights.** Inside the frame the floor is 0 (or the floor y of step 1). Never ask `MapBuilder.height(x, z)`
   with today's x, z on the new map (it answers for some other spot of the valley): ask in the world and carry the
   answer back (`local(Vector3(w.x, MapBuilder.height(w.x, w.z), w.z)).y`), or use the floor.
7. **Check it**: `--newmap --shot maprehouse`-style tour (on the pad, door looks at the street, something to stand
   on at the door, a free way to the street, interactables by the door, in and out work, pictures from the street
   and the air) and the same place's own tour WITHOUT `--newmap` (unchanged).

**Town shops** (`MapBuilder.TOWN_BUILDINGS`) follow the same recipe in one place: `MapBuilder._shop_shell()`
builds one shop (building, collider, awning, wreath, board, lamp, door trees); `_build_rehoused_shops()` builds it
in today's numbers inside `PlanShop_<id>` and moves it; `_rehouse_shop_spots()` rewrites that shop's row of
`MapBuilder.SHOP_SPOTS` (now a static var; `SHOP_SPOTS_TODAY` keeps today's) so every user (door, interior exit,
pallets, sell-cargo request, nav tasks, heist, cargo truck) follows without being touched. The walk-in rooms stay
where they are, far outside the valley (`StoreInteriors.ORIGIN` 3000, 3000; the cavern at -2600, 2600).

**Traps (each one met in the three proofs)**
- *Height with today's numbers*: `_sign()`, `_lamp()`, the cave's hill rocks asked `height(today x, z)` -> on the
  new map that is a random spot of the valley. Fixed by the floor (`_shop_shell(..., frame = true)`) or by asking
  in the world (cave rocks).
- *Read-back of what was built*: the shop's awning, board and door trees are placed from `_world_aabb(building)`;
  moving the frame first would give world numbers to a local builder. Build, then move.
- *Fixed heights*: the shop door's interactable stood at y 0.8 (`world.gd _build_shops`): on a pad 2.4 m up it is
  out of reach. Now `height + 0.8`.
- *Own roads and lanes*: the cinema built "Picture House Lane" 9 m in front of its doors; on the pad that lands on
  Main Street. Switched off when re-housed. Same for `roads()`, `flat_rects()`, `height_offset()` of every seat.
- *Facing*: `SHOP_SPOTS` only knows doors to +z or -z; a pad at another angle must use `MapPlan.door(id)` in the
  places that read SHOP_SPOTS. Players put back outside face `SITE_YAW` today: turn it with the frame.
- *Shared batches*: things merged across several places (`_build_town`'s one awning batch, `MapSigns.flush_all`,
  `StaticMerge` tops) cannot move one place: build each re-housed place in its own batch.
- *Tours and tests*: picture tours with today's numbers show empty snow on the new map; route them through
  `from_today()` too (`cinema_shots.gd _w()`).
- *Places far apart in one seat*: a seat that builds several places (combat: shop + range; winter: rink + lake)
  needs one row and one frame per place, not one for the seat.
- *A place that is half building, half ground* (the cave bar: a tunnel into a hill that `height_offset()` raised):
  its level box must hold everything you walk on: the cave's box is 16 x 26 m (`pad(..., bld=(16.0, 26.0))` in
  tools/map_plan_gen.py) = a 14 m forecourt (path, lanterns, parking) + the 10 m tunnel with its rocks; the mountain
  rises right behind the box. A first try put the mouth on the box's back edge so the mountain would close over the
  tunnel - the ground then filled the tunnel and nobody could walk to the bar's door (seen in the tunnel picture).
  The plan's `door` is the forecourt's entrance from Castle Road; the mouth is 14 m behind it. Check such a place
  from the street, from the air AND from inside.
- *The seat's own self-test*: layout checks written for today's map (zone overlaps, its own road, its own hill) must
  be skipped when the place is re-housed, and a new-map check put in their place (the cave: mouth on the door).
- *Until a place is re-housed* it is still built at today's numbers on the new map (somewhere in the valley, maybe
  on a road): the new-map audit counts those things on a line of their own, not in the districts.

**How hard is each place** (S = small: one frame, few checks; M = medium: a frame plus a handful of world-number
uses; L = large: game logic in world numbers, several frames or a new shape; new = no today version, built at its
anchor by its new builder). Proven: hardware, cinema, cave bar.

| Place | New address | Today | Size | How |
|---|---|---|---|---|
| The Lucky Reindeer (casino) (`casino`) | 88 Main Street | CasinoExt (New Evergreen) | M | CasinoExt: the hall under one node; slots, wheel and cards check the player near their tables (to_local) |
| Snow Globe Picture House (`cinema`) | 89 Main Street | CinemaExt at (252,240) | S | PROVEN: CinemaHall moved by rehouse_xf, contains() in its own numbers, lane off, label and tour carried |
| Pixel Sleigh Arcade (`arcade`) | 5 Ember Street | ArcadeExt | M | ArcadeExt: hall node + machine reach checks; 11 teleports in its tours |
| Snowcap Savings (`bank_hq`) | 91 Main Street | MoneyExt bank | M | MoneyExt bank: vault, heist and teller checks in world numbers (13 height asks) |
| City Hall & Sheriff (`cityhall`) | 92 Main Street | police start (police_nav) | M | police start points (police_nav) + a new shell |
| Snowglove Gym (boxing ring) (`gym`) | 5 Frost Street | NEW: boxing | new | new builder at its anchor |
| Marshmallow Motel (`hotel`) | 94 Main Street | MapDense business | M | MapDense business: give the function a frame |
| Juniper Car Park (`carpark`) | 6 Ember Street | NEW: parked cars use it | new | plan bays; parked cars use parking_bays() |
| FreshMart (`market`) | 96 Main Street | SHOP_SPOTS.market + Pallet market stalls | M | SHOP_SPOTS.market (facing 0) + pallet stalls: shell from MapDense, door spot faces east today |
| Doc Hazel's Clinic (`clinic`) | 6 Frost Street | SHOP_SPOTS.clinic | M | SHOP_SPOTS.clinic (facing 0): shell from MapDense, door spot faces east today |
| Sleighway Motors (cars, trucks, tractor, trailers) (`dealer`) | 2 Motor Mile | SHOP_SPOTS.dealer + MapDense.CAR_LOT; now a real lot | L | SHOP_SPOTS.dealer + _dealership + MapDense.CAR_LOT: a bigger real lot, car rows and buying |
| Tinsel & Torque (tuning) (`tuning`) | 3 Motor Mile | TuningExt at (262,193) | M | TuningExt at (262, 193): garage node + lift checks |
| Wrench & Wreath (garage) (`garage`) | 5 Motor Mile | SHOP_SPOTS.garage | M | SHOP_SPOTS.garage (facing 0): upgrade request checks the car within 32 m of the spot (follows SHOP_SPOTS) |
| Snowcap Gas (Motor Mile) (`gas2`) | 7 Motor Mile | SHOP_SPOTS.gas2 | M | SHOP_SPOTS.gas2 + GAS_SPOTS const (refuel checks): GAS_SPOTS must follow too |
| Timberline Lumber Mill (`lumber`) | 8 Sawmill Street | MapExpansion._lumber_mill: logs in, planks out | M | MapExpansion._lumber_mill: frame + logs-in/planks-out spots |
| Sleighway trailer yard (`trailers`) | 9 Sawmill Street | NEW: stock and flat trailers to rent and buy | new | new trailer yard |
| Snowcap Gas (west gate) (`gas`) | 98 Main Street | SHOP_SPOTS.gas | M | SHOP_SPOTS.gas + GAS_SPOTS + _gas_station |
| The Honest Cut (butcher) (`butcher`) | 99 Main Street | NEW (design 10.3): buys all meat and hides | new | new shop |
| Hearth & Home (furniture) (`furniture`) | 100 Main Street | NEW (design 10.3) | new | new shop |
| Bonk & Bramble Outfitters (`outfitters`) | 102 Main Street | CombatExt shop (gun rack wall inside) | L | CombatExt shop: 61 teleports / positions in the combat seat, gun rack wall inside; shop and range need separate frames |
| Chapel (`chapel`) | 7 Chapel Street | MapDressing._chapel | S | MapDressing._chapel: one function, one frame |
| Old Town Library (`library`) | 33 Gingerbread Lane | MapExpansion back street | S | MapExpansion back street building: one frame |
| Water tower (`watertower`) | 35 Gingerbread Lane | MapDressing._water_tower | S | MapDressing._water_tower: one frame |
| Toy workshop (`toyworks`) | 8 Chapel Street | MapDense._toy_workshop | S | MapDense._toy_workshop: one frame |
| Radio station (`radio`) | 59 Mill Road | MapDense._radio_station | S | MapDense._radio_station: one frame |
| Christmas Market (`xmasmarket`) | 20 Clocktower Street | MapDressing._xmas_market | M | MapDressing._xmas_market: stalls + the tree delivery spot (TREE_DROP) |
| Fun fair (`funfair`) | 46 Riverside Drive | MapDense._fun_fair | M | MapDense._fun_fair: rides turn (animated nodes keep working in a frame) |
| Windmill Green (`windmillgreen`) | 18 Pond Lane | HomesExt Windmill Green | M | HomesExt Windmill Green (11 height asks) |
| Snowman park (`snowmanpark`) | 13 Sugarplum Street | MapDense._snowman_park | S | MapDense._snowman_park (pad keeps the land shape: level false) |
| Maple Hill School (`school`) | 17 Maple Lane | NEW (gives the hill a centre) | new | new building |
| The Big Freeze Rink & Cocoa Cabins (`rink`) | 2 Lakeshore Drive | WinterExt rink (moved from (-252,166) onto the real lake shore) | L | the ICE RINK lies on the frozen lake: `MapPlan.feature_xf("rink_ice")` (165 x 65 m, its middle on the ice, yaw 0) and `feature("rink_ice")`; the cabins, benches and cocoa hut stand on the 60 x 26 m shore pad (`anchor("rink")`); `feature("rink_path")` runs from the pad to the ice. Skating checks (on_rink / on_ice) through `to_today()`; the winter seat's own lake is not built on the new map |
| Lake park & warming hut (`pondpark`) | 4 Lakeshore Drive | MapDressing._pond_park | S | MapDressing._pond_park: one frame |
| The Hollow Note (cave bar) (`cavebar`) | 1 Castle Road | CaveExt at (0,-398): now cut into the cliff above the second leg of Ca | M | PROVEN: the cave's site frame composed with rehouse_xf, rocks ask the world ground, lane / flat / hill off; awkward: the tunnel must end inside the mountain behind the pad |
| Snowcrown Castle (`castle`) | 2 Castle Road | PoiCastle | L | PoiCastle: the castle and its road were one shape; the plan has Castle Road (C builds it): only the castle on its summit shelf |
| Sled Hill (`sledhill`) | 7 Sled Hill Road | MapExpansion._sled_hill | L | MapExpansion._sled_hill: the hill is ground shape (height); sledding reads it - needs the plan's hill or its own mound |
| Tree farm (`treefarm`) | 8 Sled Hill Road | MapDense._tree_farm | S | MapDense._tree_farm: one frame |
| Bramble Livestock Market (yard, ramp, trailers) (`livestock`) | 8 Valley Road | SHOP_SPOTS.livestock: now a yard at the corner of your drive - pens, a | M | SHOP_SPOTS.livestock: today a shop on Main Street, now a yard with pens and a ramp by your drive: new shell, same SHOP_SPOTS row and market_ramp spot |
| Horse auction & grandstand (`auction`) | 7 Old Creek Lane | MapDressing._horse_auction / _grandstand | M | MapDressing._horse_auction / _grandstand: two pieces, one frame |
| Snowberry Farm (`snowberry`) | 10 Valley Road | EXTRA_FLAT Snowberry Farm | S | EXTRA_FLAT farm: a farm lot of D + its name |
| Windmills (`windmills`) | 8 Old Creek Lane | MapExpansion._windmills | S | MapExpansion._windmills: one frame (they turn) |
| Frostbite Raceway (paddock) (`raceway`) | 2 Paddock Lane | PoiRaceway: circuit lies east of the paddock inside the district | L | PoiRaceway: the circuit line, gates and timing are world numbers used by racing logic |
| Snowblast Dragway (staging) (`dragstrip`) | 2 Dragway Lane | RacingExt DragStrip: the 402 m strip runs west from here | M | RacingExt DragStrip: strip, lights and timing in one frame |
| Campground (`campground`) | 2 Bear Woods Road | MapExpansion._campground | S | MapExpansion._campground: one frame |
| North Pole Lodge (`northpole`) | 4 Bear Woods Road | MapExpansion._north_pole | M | MapExpansion._north_pole: lodge + its delivery spot |
| Bramble's Range (`range`) | 6 Bear Woods Road | CombatExt GunRange: out of earshot of the houses | L | CombatExt GunRange: targets, lanes and the safety checks in world numbers |
| Whitetail Meadows trailhead (`meadows_trailhead`) | 2 Meadow Track | NEW (design 9.1): sign with antlers, parking for a pickup and trailer | new | sign and parking at its anchor |
| Hollowbrook schoolhouse (ruin) (`hb_school`) | 51 Hollow Street | NEW (story chapter 5) | new | story ruin |
| The Thistle workshop (ruin) (`hb_workshop`) | 6 Mill Row | NEW (story) | new | story ruin |
| Hollowbrook clock tower (the Star frame) (`hb_tower`) | 52 Hollow Street | NEW (story chapter 8): the far, east end of the town | new | story ruin |
| The old mill (ruin) (`ruin_mill`) | 8 Mill Row | NEW: end of the old branch line | new | ruin |
| Starfall House (`mansion`) | 2 (unsigned lane) | NEW: the hidden mansion (kitchen door, hall, workshop) | new | hidden mansion |
| Evergreen Station (`station`) | 2 Station Road | MapExpansion._train_station | M | MapExpansion._train_station + the train line |
| Northwind Airfield office (`terminal`) | 2 Terminal Loop | NEW (design 12.7): Juno's office, the freight board | new | airfield office |
| Hangars 1 to 4 (`hangars`) | 1 Hangar Lane | NEW: hangar 3 holds the Barn Swallow | new | airfield hangars |
| Holly's General & Seed (`general`) | 37 Main Street | SHOP_SPOTS.general | S | town shop shell (as hardware) + MapSigns.general_dress |
| Jingle Diner (`diner`) | 39 Main Street | SHOP_SPOTS.diner | S | town shop shell (as hardware) + MapSigns.diner_dress; diner_door spot from the plan |
| Old Town Post Office (order board) (`post`) | 41 Main Street | SHOP_SPOTS.post | S | town shop shell (as hardware); post_board spot from the plan |
| Old Town Savings (`bank`) | 51 Main Street | SHOP_SPOTS.bank | S | town shop shell (as hardware) |
| Nailed It Hardware (`hardware`) | 55 Main Street | SHOP_SPOTS.hardware | S | PROVEN: town shop shell in PlanShop_hardware, SHOP_SPOTS row rewritten, walk-in room unchanged |
| Cozy Threads (`clothes`) | 32 Main Street | SHOP_SPOTS.clothes | M | town shop shell + OutfitsExt cozy front (reads SHOP_SPOTS.clothes) |
| The Mitten Cup (`coffee`) | 38 Main Street | MapDense business (coffee) | M | StoreInteriors.SPOTS.coffee + its LOTS building: give it a TODAY_FRAMES row and the same rewrite as SHOP_SPOTS |
| Tumbletop Toys (`toys`) | 59 Main Street | MapDense business (toys) | S | MapDense business: one frame |
| Realty office (`realty`) | 45 Main Street | SHOP_SPOTS.realty | M | SHOP_SPOTS.realty (facing 0) shell from MapDense |
| Gift house 1 (`gift1`) | 2 Mistletoe Court | GIFT_HOUSES[0] | S | GIFT_HOUSES row -> MapPlan.door(lot) of a D house |
| Gift house 2 (`gift2`) | 2 Chestnut Crescent | GIFT_HOUSES[1] | S | as gift1 |
| Gift house 3 (`gift3`) | 6 Snowdrop Street | GIFT_HOUSES[2] | S | as gift1 |
| Gift house 4 (`gift4`) | 4 Pond Lane | GIFT_HOUSES[3] | S | as gift1 |
| Gift house 5 (`gift5`) | 22 Pinewood Loop | GIFT_HOUSES[4] | S | as gift1 |

Count: 7 L, 24 M, 23 S, 14 new. The L places are the work of a whole helper each; S places take minutes once the recipe is known.

## 6. Switching the game over to the new map

**What turns it on.** One constant: `MapPlan.DEFAULT_ON := true` (scripts/mapplan/map_plan.gd). Everything that
asks `MapPlan.on()` follows: `MapBuilder.build()` builds the plan (scripts/mapplan/plan_world.gd) instead of today's
ground, roads, town, `Poi`, `MapDense`, `MapDressing`, `MapExpansion`; `MapBuilder.height / side_roads / flat_dist`
answer from the plan; `Spots` and `RanchSpots` answer from the plan; re-housed places stand on their pads
(`TODAY_FRAMES`, section 5); `SHOP_SPOTS` is rewritten for re-housed shops. `-- --oldmap` keeps today's map for one
release after the flip (then today's builders and the flag are deleted); `-- --newmap` keeps forcing it on.

**Saves.** No new save version for the map: version 2 (step 0) already set every first-playtest ranch aside, and the
ranch has the same numbers on both maps (gate at (-168, 0), home clearing level at 0), so a version-2 ranch -
plots, pens, animals, builds, land parcels - loads unchanged. Only dev saves made on today's map can hold a vehicle
or an item parked in town: those land wherever today's numbers fall on the new map. Flip before the playtest build
and nobody has such a save. (If that changes: on load, move anything with `not RanchSpots.on_land()` to the ranch
parking - a few lines in Game's loader, owner: the save seat.)

**Network.** Host and friend must build the same map. Done: the protocol string (`Net._compute_protocol()`) now
ends in `-map<plan version>` when the new map is on (plan version 6), so a friend on the other map, or with another
plan, is refused like a different build. Bump `NET_REV` once at the flip anyway (the re-housed seats' requests read
positions through `MapPlan.to_today()`; an old build must not join).

**Still running at today's numbers with `--newmap`** (each must move to the plan before the flip; owners):
| What | Where | Uses today's | Moves to | Owner |
|---|---|---|---|---|
| Townsfolk crowds | `scenes/world/world.gd` `_ready` | 8 hard-coded rects on Main Street, plaza, pond | DONE: `MapPlan.crowds()` (Main Street sidewalks in Old Town and downtown, the Plaza, the lake park) | map seat |
| Traffic | `TrafficCar.spawn_all`, `TrafficGraph._roads()` | `MapBuilder.loop_point`, `SIDE_ROADS` | `plan_traffic.gd` + `plan_lanes.gd` (package E, built, not merged) | E |
| Cargo trucks (heist) | `scripts/heist.gd`, `cargo_truck.gd` | `TrafficCar.routes` (today's loop), `SHOP_SPOTS` | the trucks ride `TrafficCar.routes`: they follow package E's lane graph when E lands; stops come from `SHOP_SPOTS` (re-housing rewrites it); `Heist.build_roads` reads `MapBuilder.side_roads()` = the plan | E (routes), map seat |
| Solid car-lot slabs | `SolidGround.build` | dealer lot numbers | re-housed dealer | re-house helper |
| Pallets, shop doors, interiors | `world.gd _build_pallets/_build_shops`, `StoreInteriors` | `SHOP_SPOTS`, `StoreInteriors.SPOTS/LOTS` | follow `SHOP_SPOTS` once each shop is re-housed; the LOTS buildings a-d stop | re-house helpers |
| NPCs at shops (postmaster, chef, ...) | `world.gd` | `SHOP_SPOTS.post / diner` | follow `SHOP_SPOTS` | re-house helpers |
| Christmas tree drop, plaza | `TREE_DROP`, `PLAZA` (world, nav tasks, flow test) | (176, 32) | DONE: static vars - the Plaza feature's middle, the kerb at the Christmas Market | map seat |
| Gift houses | `GIFT_HOUSES` (game, world, winter, flow test) | five fixed points | DONE: static var - `MapPlan.door("gift1".."gift5")` | map seat |
| Gas stations | `GAS_SPOTS` (world, expansion) | two points | re-housed gas, gas2 | re-house helper |
| Map screen, minimap, route arrow | `map_screen.gd`, `nav_*` | `Poi.MAP_LABELS`, `Ext.places()`, `loop_point`, `POND_C` | `MapPlan.label_places()`, `streets()`, `route()` (package I) | nav seat |
| Sprint arches, tyre tracks, road look | `sprint.gd`, `tire_tracks.gd`, `road_look.gd` | `loop_point`, `POND_C` | DONE: the sprint runs round the ring (`MapPlan.ring_point`), tyre tracks ask `MapPlan.surface_at`; road look's pond test only matters on today's roads | map seat |
| Scenery wildlife | `Wildlife` | today's forest rects | DONE: `GROUPS_NEWMAP` inside the plan's wild areas, 8 m clear of roads | map seat |
| City, homes, rivers seats | `Ext.build` | New Evergreen, the neighbourhoods, the rivers | DONE: not built on the new map (`Ext.NEWMAP_SKIP`; the lots and water builders replace them; Windmill Green waits for re-housing) | map seat |
| Places of the plug-in seats | `Ext.build` | each seat's numbers | section 5 table (68 places) | re-house helpers |
The new-map audit lists everything of this kind on its "not judged per district" line; it must read 0.

**Until the ground and road builders' parts are merged** `plan_world.gd` lays plain ground (8 m grid) and plain
roads over the whole region (`plan_yard.gd build_region`), so `--newmap` can be walked, driven and flow-tested.

**The lead's checklist before flipping DEFAULT_ON** (in this order, all on master):
1. Plan: `python tools/map_plan_gen.py` -> `FINDINGS: 0`; `python tools/map_pads.py` -> 0 boxes off level;
   `python tools/map_steps.py` -> 0 steps over 5 cm; unit tests `TESTS PASSED` (mapplan, plan smoothness,
   ranch on the new map, re-housing, map audit on the plan).
2. Builders: B, C, D, E merged; `--newmap --shot mapaudit` (window, `--low`) -> `VERDICT PASS` with every district
   `findings 0` and the not-re-housed line at 0. Pictures: `python tools/map_audit_new_draw.py`.
3. Places: every row of the section 5 table on its pad; each place's own tour and test pass with `--newmap`.
4. Flow: `bash tools/dev/map_flow.sh --newmap` -> `[flow] DONE fails=0`, 0 error lines; and the same without it
   (today's map still works while `--oldmap` exists).
5. Ten players: `tools/mp_test.sh 9 900` with `--newmap` -> no desync, no error lines; `--shot checknp_prof`,
   `--shot checknp_hitch` and `--shot census` per district within the budgets of 2.10.
6. Start: a new game begins at the ranch gate; a version-2 save loads with the ranch intact.
7. Owner's drive: ranch -> Old Town -> castle -> airfield; pictures from the ground and the air.
Then: `DEFAULT_ON = true` (prepared as one commit on branch `full/map-switch`), `NET_REV + 1`, build. Before the
flip, `bash /e/rg-wt/gslot.sh map bash tools/dev/map_switch_test.sh` runs the unit tests with the new map on
(`BHR_NEWMAP=1`, the same switch) to show what breaks at the flip.
