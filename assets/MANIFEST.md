# Big Head Ranch - 3D model manifest (Kenney CC0)

Generated 2026-11-09. All models are Kenney (www.kenney.nl), **CC0** (credit optional). Licenses/sources: `docs/ASSETS.md`.
Sizes = axis-aligned bounding box in metres **after glTF import, in Godot axes: X width, Y height (up), Z depth**, measured in Blender 5.2 headless
(converted back from Blender Z-up to glTF/Godot Y-up). Pivot = the GLB root origin. Most models sit with their base at Y=0 and are centred on X/Z; where that is NOT true the table shows the exact bounds min/max in the last column.

**Pivot gotchas:** nature-kit models all have their base at **Y = -0.05** (the ground tiles top surface is at Y=-0.05, so props on tiles line up; on a flat Y=0 floor raise them by 0.05 x scale or let them sink slightly). Nature-kit fences sit on the **-Z edge of a 1x1 tile** (fence_simple Z -0.5..-0.43), not centred. Holiday-kit cabin walls/windows/doors sit on the **+Z edge of a 1x1 tile** (Z 0.3..0.7, wall centre at Z=+0.5) and corner posts at (-0.5..-0.7, +0.5..+0.7): they snap on a 1 m grid, rotate per side. Loose wheels/debris-tire are centred on the axle (Y -r..+r). city-kit-suburban and food-kit are all base-centred.

## Scale warning (read first)

Kenney packs are NOT all at the same real-world scale. Measured at import scale 1.0:

| Pack | Grid / typical size at scale 1 | Suggested Godot scale to match the car kit (sedan = 2.55 m long, 1.3 m tall) |
|---|---|---|
| car-kit | sedan 1.5 W x 1.3 H x 2.55 L; wheel radius 0.30 | 1.0 (reference). Chunky toy proportions, ~0.55x a real car length. |
| holiday-kit | cabin wall = 1 x 1 m tile; tree 1.9 m; snowman 1.06 m | ~2.0-2.5 for cabins (door 1 m -> 2-2.5 m); trees 2-3; presents/snowman 1-1.5 |
| nature-kit | ground/path tiles 1 x 1 m; pines 1-2 m; fence 1 m long x 0.34 m tall | ~3 for trees/rocks/fences (fence -> 1 m tall, 3 m segments) |
| city-kit-suburban | houses ~1.3 W x 0.8-1.2 H x 1 D | ~4-5 (house ~6 m wide, 4-5 m tall) |
| city-kit-commercial | shops ~0.9 W x 1.3 H; skyscrapers to 5.5 H | ~4-5 (same as suburban; both share the city grid) |
| city-kit-roads | road tile 1 x 1 m (roundabout 3 x 3, curve 2 x 2) | ~4-5 (4 m road tile = two 2 m lanes for a 1.5 m-wide car) |
| food-kit | apple 0.2 m, carrot 0.72 m tall, turkey 0.94 m | 0.5-1.0 for hand-held pickups (food kit is oversized "hero prop" scale) |

Pick one scale per kit and keep it consistent so tiles still snap (the three city kits share one grid: use the same factor for roads, suburban and commercial).

## Textures

- car-kit, holiday-kit, city-kit-suburban, city-kit-commercial, city-kit-roads, food-kit: every GLB references ONE shared **external** palette texture `Textures/colormap.png` (relative URI, nothing embedded). Each pack folder has its own `Textures/colormap.png` next to the GLBs - keep the folder structure intact. All materials are named `colormap`.
- nature-kit: **no textures** at all; plain coloured materials (one material per colour).

## Best picks

- **Cars - compact**: car-kit/hatchback-sports.glb (green hatchback, 1.3x1.1x2.85) - or the karts car-kit/kart-*.glb for tiny buggies (have a driver mesh `character`)
- **Cars - pickup**: car-kit/truck.glb (green pickup, 1.5x1.3x2.95); flatbed variant car-kit/truck-flat.glb (white)
- **Cars - sedan**: car-kit/sedan.glb (red, 1.5x1.3x2.55); sporty: car-kit/sedan-sports.glb; taxi.glb, police.glb are recolours/variants
- **Cars - van**: car-kit/van.glb (blue, 1.5x1.35x2.75); delivery box truck car-kit/delivery.glb
- **Cars - truck**: car-kit/delivery-flat.glb (flatbed truck, red cab, 1.5x1.35x3.25) - good hauling truck; also firetruck.glb, garbage-truck.glb
- **Cars - sports**: car-kit/sedan-sports.glb (red, spoiler); race.glb (F1, red), race-future.glb (blue)
- **Cars - SUV**: car-kit/suv.glb (dark green, spare wheel on back), suv-luxury.glb (yellow)
- **Cars - tractor**: car-kit/tractor.glb (1.34x1.6x2.2; big rear wheels r=0.53, small front r=0.33); tractor-shovel.glb (front loader); tractor-police.glb
- **Christmas tree**: holiday-kit/tree-decorated.glb (1.19x2.29x1.19, star + baubles) / tree-decorated-snow.glb (snowy version) - scale ~2.5 for a town-square tree
- **Snowy pines (forest)**: holiday-kit/tree-snow-a/b/c.glb (~1.2x1.95); plain holiday-kit/tree.glb; nature-kit pines have NO snow variants
- **Town tree candidates**: city-kit-suburban/tree-large.glb, tree-small.glb (street-tree cones, city grid scale); nature-kit/tree_default.glb, tree_oak.glb, tree_pineTallD_detailed.glb
- **Snowman**: holiday-kit/snowman-hat.glb (top hat, 1.08x1.36x0.69), holiday-kit/snowman.glb (scarf)
- **Presents**: holiday-kit/present-a-cube/rectangle/round.glb (white + red ribbon), present-b-* (green + gold)
- **String lights**: holiday-kit/lights-colored.glb (multicolour), lights-red.glb, lights-green.glb - each a 1.01 m drooping strand, tile them along eaves/fences
- **Other Christmas dressing**: holiday-kit/wreath-decorated.glb, candy-cane-red.glb, sock-red-cane.glb, reindeer.glb, nutcracker.glb, sled.glb, lantern.glb (lamp post), gingerbread-man.glb, snow-pile.glb, snow-flat-large.glb, rocks-*.glb (snowy rocks), toy train set
- **Fences**: nature-kit/fence_simple.glb + fence_simpleCenter + fence_corner + fence_gate (ranch rail fence, 1 m modules); fence_planks.glb; holiday-kit/cabin-fence.glb; city-kit-suburban/fence-*.glb (yard enclosures)
- **Houses / ranch buildings**: holiday-kit modular log cabin (cabin-wall, cabin-window-*, cabin-doorway, cabin-roof-snow*, cabin-corner-logs) for the ranch house; city-kit-suburban/building-type-a..u.glb for town houses (b, d, t = wide family homes; h, i = bungalows)
- **Shop buildings**: city-kit-commercial/building-c.glb (2-floor shopfront), building-e.glb (wide shop row), building-a/b/d/h (3-floor shops) + detail-awning*.glb, detail-parasol-*.glb; low-detail-building-* for the skyline
- **Road tiles**: city-kit-roads/road-straight.glb, road-bend.glb (tight 1x1), road-curve.glb (wide 2x2), road-intersection.glb (T), road-crossroad.glb (+), road-crossing.glb (zebra), road-end-round.glb, road-roundabout.glb (3x3); props: light-curved.glb, road-sign-stop.glb, traffic-light.glb
- **Ground / farm**: nature-kit/ground_grass.glb + ground_path*.glb tiles, crops_dirtRow.glb, crop_carrot/pumpkin/turnip.glb, log_stack.glb, stump_*.glb
- **Food items**: food-kit/carrot, cabbage, pumpkin, apple, egg, carton (milk), loaf, pie, mincemeat-pie, mug / cup-coffee (cocoa), turkey, whole-ham, cheese, honey, ginger-bread, barrel, bag (grocery bag). No potato or milk bottle in the kit; use beet/onion or carton instead

## Car kit - physics attachment notes (IMPORTANT)

- **Forward axis: +Z.** In every vehicle GLB the front wheels (`wheel-front-*`), grills and bonnets are at **+Z**; the rear is at -Z. This matches the Godot VehicleBody3D convention (+Z forward, as in the official Truck Town demo), so the meshes should drop under a VehicleBody3D unrotated - verify with a quick drive test. Note that Node3D `look_at()` / `-basis.z` treat -Z as forward, so for camera/AI code use `+basis.z` as the nose direction of the car (or rotate the mesh 180 deg around Y if you prefer -Z).
- Left/right: `*-left` wheels are at **+X**, `*-right` at -X (consistent with facing +Z).
- **Hierarchy**: wheels are separate mesh nodes named exactly `wheel-front-left`, `wheel-front-right`, `wheel-back-left`, `wheel-back-right`. In all road vehicles they are **direct children of the scene root, siblings of `body`** (not parented to the body). In the karts they are children of the kart mesh node (`kart-oobi` etc.). No node has rotation or scale; only translations.
- **Wheel pivot is NOT the wheel centre on X**: each wheel node origin sits at the axle height and axle Z, but on the wheel's **inner face** (e.g. sedan front-left origin (0.3, 0.3, 0.66), mesh spans X 0.25..0.6). Right wheels are mirrored geometry (no negative scale). Spinning a wheel about its local X axis works (axle is along X and passes through the origin); the wheel centre for a VehicleWheel3D is listed below.
- Standard road-car wheel: radius **0.30 m**, width 0.30-0.35 m, axle height Y=0.30, i.e. tyres touch Y=0.
- Extra moving parts: ambulance `door-left`/`door-right`, delivery `door`, firetruck/police `grill` (child of body), garbage-truck `arm` + `trash`, sedan-sports `spoiler`, suv `wheel-back` (spare, child of body), tractor-shovel `shovel` (child of body), karts `character` (driver).

| Vehicle | Size X x Y x Z (m) | Nodes | Front wheel centre (L) | Rear wheel centre (L) | Wheel radius F / R | Track (centre-centre) | Wheelbase |
|---|---|---|---|---|---|---|---|
| ambulance | 1.5 x 1.8 x 3.25 | body, door-left, door-right | (0.45, 0.3, 1.01) | (0.45, 0.3, -0.91) | 0.3 / 0.3 | 0.9 | 1.92 |
| delivery | 1.5 x 1.65 x 3.25 | body, door | (0.45, 0.3, 1.01) | (0.45, 0.3, -0.61) | 0.3 / 0.3 | 0.9 | 1.62 |
| delivery-flat | 1.5 x 1.35 x 3.25 | body | (0.45, 0.3, 1.01) | (0.53, 0.3, -0.61) | 0.3 / 0.3 | 0.9 | 1.62 |
| firetruck | 1.5 x 1.7 x 3.4 | body, grill(child of body) | (0.55, 0.3, 0.96) | (0.55, 0.3, -0.66) | 0.3 / 0.3 | 1.1 | 1.62 |
| garbage-truck | 1.6 x 1.6 x 3.45 | arm, body, trash(child of body) | (0.45, 0.3, 1.11) | (0.45, 0.3, -0.51) | 0.3 / 0.3 | 0.9 | 1.62 |
| hatchback-sports | 1.3 x 1.1 x 2.85 | body | (0.42, 0.3, 0.81) | (0.42, 0.3, -0.81) | 0.3 / 0.3 | 0.85 | 1.62 |
| kart-oobi | 0.97 x 1.33 x 1.43 | character(child of kart-oobi), kart-oobi | (0.38, 0.21, 0.32) | (0.38, 0.21, -0.36) | 0.21 / 0.21 | 0.76 | 0.68 |
| kart-oodi | 0.97 x 1.33 x 1.43 | character(child of kart-oodi), kart-oodi | (0.38, 0.21, 0.32) | (0.38, 0.21, -0.36) | 0.21 / 0.21 | 0.76 | 0.68 |
| kart-ooli | 0.97 x 1.33 x 1.43 | character(child of kart-ooli), kart-ooli | (0.38, 0.21, 0.32) | (0.38, 0.21, -0.36) | 0.21 / 0.21 | 0.76 | 0.68 |
| kart-oopi | 0.97 x 1.33 x 1.43 | character(child of kart-oopi), kart-oopi | (0.38, 0.21, 0.32) | (0.38, 0.21, -0.36) | 0.21 / 0.21 | 0.76 | 0.68 |
| kart-oozi | 0.97 x 1.33 x 1.43 | character(child of kart-oozi), kart-oozi | (0.38, 0.21, 0.32) | (0.38, 0.21, -0.36) | 0.21 / 0.21 | 0.76 | 0.68 |
| police | 1.5 x 1.3 x 3.1 | body, grill(child of body) | (0.45, 0.3, 0.81) | (0.45, 0.3, -0.81) | 0.3 / 0.3 | 0.9 | 1.62 |
| race | 1.3 x 0.73 x 2.56 | body | (0.5, 0.3, 0.64) | (0.5, 0.3, -0.88) | 0.3 / 0.3 | 1 | 1.52 |
| race-future | 1.2 x 0.83 x 2.66 | body | (0.45, 0.3, 0.59) | (0.45, 0.3, -0.93) | 0.3 / 0.3 | 0.9 | 1.52 |
| sedan | 1.5 x 1.3 x 2.55 | body | (0.42, 0.3, 0.66) | (0.42, 0.3, -0.66) | 0.3 / 0.3 | 0.85 | 1.32 |
| sedan-sports | 1.3 x 1.1 x 2.55 | body, spoiler(child of body) | (0.42, 0.3, 0.66) | (0.42, 0.3, -0.66) | 0.3 / 0.3 | 0.85 | 1.32 |
| suv | 1.5 x 1.3 x 2.7 | body, wheel-back(child of body) | (0.42, 0.3, 0.76) | (0.42, 0.3, -0.56) | 0.3 / 0.3 | 0.85 | 1.32 |
| suv-luxury | 1.5 x 1.3 x 2.85 | body | (0.42, 0.3, 0.81) | (0.42, 0.3, -0.71) | 0.3 / 0.3 | 0.85 | 1.52 |
| taxi | 1.5 x 1.5 x 2.75 | body | (0.45, 0.3, 0.76) | (0.45, 0.3, -0.76) | 0.3 / 0.3 | 0.9 | 1.52 |
| tractor | 1.34 x 1.6 x 2.2 | body | (0.41, 0.33, 0.73) | (0.47, 0.53, -0.58) | 0.33 / 0.53 | 0.83 | 1.31 |
| tractor-police | 1.34 x 1.7 x 2.3 | body, grill(child of body) | (0.41, 0.33, 0.73) | (0.47, 0.53, -0.58) | 0.33 / 0.53 | 0.83 | 1.31 |
| tractor-shovel | 1.66 x 1.51 x 2.47 | body, shovel(child of body) | (0.54, 0.27, 0.41) | (0.66, 0.44, -0.69) | 0.27 / 0.44 | 1.08 | 1.1 |
| truck | 1.5 x 1.3 x 2.95 | body | (0.42, 0.3, 0.86) | (0.42, 0.3, -0.76) | 0.3 / 0.3 | 0.85 | 1.62 |
| truck-flat | 1.5 x 1.3 x 2.75 | body | (0.45, 0.3, 0.78) | (0.45, 0.3, -0.64) | 0.3 / 0.3 | 0.9 | 1.42 |
| van | 1.5 x 1.35 x 2.75 | body | (0.42, 0.3, 0.76) | (0.42, 0.3, -0.76) | 0.3 / 0.3 | 0.85 | 1.52 |

Wheel node origins (what `get_node("wheel-front-left").position` returns), per vehicle:

| Vehicle | wheel-front-left | wheel-front-right | wheel-back-left | wheel-back-right | body origin |
|---|---|---|---|---|---|
| ambulance | (0.3, 0.3, 1.01) | (-0.3, 0.3, 1.01) | (0.3, 0.3, -0.91) | (-0.3, 0.3, -0.91) | body (0, 0.2, -0.03) |
| delivery | (0.3, 0.3, 1.01) | (-0.3, 0.3, 1.01) | (0.3, 0.3, -0.61) | (-0.3, 0.3, -0.61) | body (0, 0.15, -0.03) |
| delivery-flat | (0.3, 0.3, 1.01) | (-0.3, 0.3, 1.01) | (0.38, 0.3, -0.61) | (-0.38, 0.3, -0.61) | body (0, 0.15, -0.03) |
| firetruck | (0.4, 0.3, 0.96) | (-0.4, 0.3, 0.96) | (0.4, 0.3, -0.66) | (-0.4, 0.3, -0.66) | body (0, 0.2, 0) |
| garbage-truck | (0.3, 0.3, 1.11) | (-0.3, 0.3, 1.11) | (0.3, 0.3, -0.51) | (-0.3, 0.3, -0.51) | body (0, 0.12, 0.03) |
| hatchback-sports | (0.3, 0.3, 0.81) | (-0.3, 0.3, 0.81) | (0.3, 0.3, -0.81) | (-0.3, 0.3, -0.81) | body (0, 0.15, -0.03) |
| kart-oobi | (0.28, 0.21, 0.32) | (-0.28, 0.21, 0.32) | (0.28, 0.21, -0.36) | (-0.28, 0.21, -0.36) | kart-oobi (0, 0, 0) |
| kart-oodi | (0.28, 0.21, 0.32) | (-0.28, 0.21, 0.32) | (0.28, 0.21, -0.36) | (-0.28, 0.21, -0.36) | kart-oodi (0, 0, 0) |
| kart-ooli | (0.28, 0.21, 0.32) | (-0.28, 0.21, 0.32) | (0.28, 0.21, -0.36) | (-0.28, 0.21, -0.36) | kart-ooli (0, 0, 0) |
| kart-oopi | (0.28, 0.21, 0.32) | (-0.28, 0.21, 0.32) | (0.28, 0.21, -0.36) | (-0.28, 0.21, -0.36) | kart-oopi (0, 0, 0) |
| kart-oozi | (0.28, 0.21, 0.32) | (-0.28, 0.21, 0.32) | (0.28, 0.21, -0.36) | (-0.28, 0.21, -0.36) | kart-oozi (0, 0, 0) |
| police | (0.3, 0.3, 0.81) | (-0.3, 0.3, 0.81) | (0.3, 0.3, -0.81) | (-0.3, 0.3, -0.81) | body (0, 0.2, -0.03) |
| race | (0.35, 0.3, 0.64) | (-0.35, 0.3, 0.64) | (0.35, 0.3, -0.88) | (-0.35, 0.3, -0.88) | body (0, 0.1, 0) |
| race-future | (0.3, 0.3, 0.59) | (-0.3, 0.3, 0.59) | (0.3, 0.3, -0.93) | (-0.3, 0.3, -0.93) | body (0, 0.2, 0) |
| sedan | (0.3, 0.3, 0.66) | (-0.3, 0.3, 0.66) | (0.3, 0.3, -0.66) | (-0.3, 0.3, -0.66) | body (0, 0.15, -0.03) |
| sedan-sports | (0.3, 0.3, 0.66) | (-0.3, 0.3, 0.66) | (0.3, 0.3, -0.66) | (-0.3, 0.3, -0.66) | body (0, 0.15, -0.03) |
| suv | (0.3, 0.3, 0.76) | (-0.3, 0.3, 0.76) | (0.3, 0.3, -0.56) | (-0.3, 0.3, -0.56) | body (0, 0.2, 0) |
| suv-luxury | (0.3, 0.3, 0.81) | (-0.3, 0.3, 0.81) | (0.3, 0.3, -0.71) | (-0.3, 0.3, -0.71) | body (0, 0.12, 0.03) |
| taxi | (0.3, 0.3, 0.76) | (-0.3, 0.3, 0.76) | (0.3, 0.3, -0.76) | (-0.3, 0.3, -0.76) | body (0, 0.15, -0.03) |
| tractor | (0.27, 0.33, 0.73) | (-0.27, 0.33, 0.73) | (0.26, 0.53, -0.58) | (-0.26, 0.53, -0.58) | body (0, 0.19, 0.11) |
| tractor-police | (0.27, 0.33, 0.73) | (-0.27, 0.33, 0.73) | (0.26, 0.53, -0.58) | (-0.26, 0.53, -0.58) | body (0, 0.19, 0.16) |
| tractor-shovel | (0.41, 0.27, 0.41) | (-0.41, 0.27, 0.41) | (0.49, 0.44, -0.69) | (-0.49, 0.44, -0.69) | body (0, 0, 0) |
| truck | (0.3, 0.3, 0.86) | (-0.3, 0.3, 0.86) | (0.3, 0.3, -0.76) | (-0.3, 0.3, -0.76) | body (0, 0.15, -0.03) |
| truck-flat | (0.3, 0.3, 0.78) | (-0.3, 0.3, 0.78) | (0.3, 0.3, -0.64) | (-0.3, 0.3, -0.64) | body (0, 0.15, 0) |
| van | (0.3, 0.3, 0.76) | (-0.3, 0.3, 0.76) | (0.3, 0.3, -0.76) | (-0.3, 0.3, -0.76) | body (0, 0.2, 0.1) |

(Kart wheel positions are relative to the kart mesh node, which is itself at the origin, so they equal the world positions.)

## Car Kit (all 50 GLBs)

Folder: `assets/models/kenney/car-kit/` - source https://kenney.nl/assets/car-kit - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| ambulance.glb | 1.5 | 1.8 | 3.25 | ambulance, white/red |  |
| box.glb | 0.71 | 0.71 | 0.71 | cardboard box prop |  |
| cone.glb | 0.48 | 0.59 | 0.48 | traffic cone, tall |  |
| cone-flat.glb | 0.48 | 0.28 | 0.48 | traffic cone, squashed flat |  |
| debris-bolt.glb | 0.17 | 0.26 | 0.2 | crash debris: bolt |  |
| debris-bumper.glb | 1.3 | 0.4 | 0.45 | crash debris: bumper |  |
| debris-door.glb | 0.19 | 0.9 | 0.8 | crash debris: car door |  |
| debris-door-window.glb | 0.19 | 0.9 | 0.8 | crash debris: door with window |  |
| debris-drivetrain.glb | 1.2 | 0.3 | 1.92 | crash debris: drivetrain/chassis |  |
| debris-drivetrain-axle.glb | 1.2 | 0.3 | 0.35 | crash debris: single axle |  |
| debris-nut.glb | 0.17 | 0.1 | 0.2 | crash debris: nut |  |
| debris-plate-a.glb | 0.9 | 0.1 | 0.9 | crash debris: body panel, flat |  |
| debris-plate-b.glb | 0.9 | 0.2 | 0.9 | crash debris: body panel, bent |  |
| debris-plate-small-a.glb | 0.45 | 0.1 | 0.45 | crash debris: small panel, flat |  |
| debris-plate-small-b.glb | 0.45 | 0.2 | 0.45 | crash debris: small panel, bent |  |
| debris-spoiler-a.glb | 1.1 | 0.3 | 0.24 | crash debris: spoiler |  |
| debris-spoiler-b.glb | 1 | 0.35 | 0.34 | crash debris: spoiler, alt |  |
| debris-tire.glb | 0.35 | 0.6 | 0.6 | crash debris: loose tire | (-0.17, -0.3, -0.3) / (0.17, 0.3, 0.3) |
| delivery.glb | 1.5 | 1.65 | 3.25 | delivery box truck, green |  |
| delivery-flat.glb | 1.5 | 1.35 | 3.25 | flatbed truck, red cab |  |
| firetruck.glb | 1.5 | 1.7 | 3.4 | fire truck, red |  |
| garbage-truck.glb | 1.6 | 1.6 | 3.45 | garbage truck, green, arm |  |
| hatchback-sports.glb | 1.3 | 1.1 | 2.85 | sporty hatchback, green |  |
| kart-oobi.glb | 0.97 | 1.33 | 1.43 | go-kart, astronaut driver | (-0.49, 0, -0.6) / (0.49, 1.33, 0.83) |
| kart-oodi.glb | 0.97 | 1.33 | 1.43 | go-kart, astronaut driver | (-0.49, 0, -0.6) / (0.49, 1.33, 0.83) |
| kart-ooli.glb | 0.97 | 1.33 | 1.43 | go-kart, astronaut driver | (-0.49, 0, -0.6) / (0.49, 1.33, 0.83) |
| kart-oopi.glb | 0.97 | 1.33 | 1.43 | go-kart, astronaut driver | (-0.49, 0, -0.6) / (0.49, 1.33, 0.83) |
| kart-oozi.glb | 0.97 | 1.33 | 1.43 | go-kart, astronaut driver | (-0.49, 0, -0.6) / (0.49, 1.33, 0.83) |
| police.glb | 1.5 | 1.3 | 3.1 | police car, black/white |  |
| race.glb | 1.3 | 0.73 | 2.56 | formula race car, red |  |
| race-future.glb | 1.2 | 0.83 | 2.66 | futuristic race car, blue |  |
| sedan.glb | 1.5 | 1.3 | 2.55 | sedan, red |  |
| sedan-sports.glb | 1.3 | 1.1 | 2.55 | sports sedan, red, spoiler |  |
| suv.glb | 1.5 | 1.3 | 2.7 | SUV, dark green, spare wheel |  |
| suv-luxury.glb | 1.5 | 1.3 | 2.85 | luxury SUV, yellow |  |
| taxi.glb | 1.5 | 1.5 | 2.75 | taxi, yellow |  |
| tractor.glb | 1.34 | 1.6 | 2.2 | farm tractor, yellow/grey |  |
| tractor-police.glb | 1.34 | 1.7 | 2.3 | police tractor, white |  |
| tractor-shovel.glb | 1.66 | 1.51 | 2.47 | tractor with front shovel, green |  |
| truck.glb | 1.5 | 1.3 | 2.95 | pickup truck, green |  |
| truck-flat.glb | 1.5 | 1.3 | 2.75 | flatbed pickup, white |  |
| van.glb | 1.5 | 1.35 | 2.75 | van, blue |  |
| wheel-dark.glb | 0.4 | 0.6 | 0.6 | loose wheel, dark rim | (-0.2, -0.3, -0.3) / (0.2, 0.3, 0.3) |
| wheel-default.glb | 0.4 | 0.6 | 0.6 | loose wheel, light rim | (-0.2, -0.3, -0.3) / (0.2, 0.3, 0.3) |
| wheel-racing.glb | 0.4 | 0.6 | 0.6 | loose wheel, orange rim | (-0.2, -0.3, -0.3) / (0.2, 0.3, 0.3) |
| wheel-tractor-back.glb | 0.54 | 0.88 | 0.88 | tractor rear wheel, orange rim | (-0.27, -0.44, -0.44) / (0.27, 0.44, 0.44) |
| wheel-tractor-dark-back.glb | 0.54 | 0.88 | 0.88 | tractor rear wheel, dark rim | (-0.27, -0.44, -0.44) / (0.27, 0.44, 0.44) |
| wheel-tractor-dark-front.glb | 0.37 | 0.54 | 0.54 | tractor front wheel, dark rim | (-0.18, -0.27, -0.27) / (0.18, 0.27, 0.27) |
| wheel-tractor-front.glb | 0.37 | 0.54 | 0.54 | tractor front wheel, orange rim | (-0.18, -0.27, -0.27) / (0.18, 0.27, 0.27) |
| wheel-truck.glb | 0.35 | 0.6 | 0.6 | truck wheel, narrow | (-0.17, -0.3, -0.3) / (0.17, 0.3, 0.3) |

## Holiday Kit (all 99 GLBs)

Folder: `assets/models/kenney/holiday-kit/` - source https://kenney.nl/assets/holiday-kit - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| bench.glb | 1.12 | 0.73 | 0.63 | park bench, wooden |  |
| bench-short.glb | 0.62 | 0.73 | 0.63 | short wooden bench/chair |  |
| cabin-corner.glb | 0.15 | 1 | 0.15 | log cabin corner post, thin | (-0.65, 0, 0.5) / (-0.5, 1, 0.65) |
| cabin-corner-bottom.glb | 0.25 | 1 | 0.25 | log cabin corner post, base | (-0.7, 0, 0.45) / (-0.45, 1, 0.7) |
| cabin-corner-logs.glb | 0.35 | 1 | 0.35 | log cabin corner, log ends | (-0.7, 0, 0.35) / (-0.35, 1, 0.7) |
| cabin-door-rotate.glb | 1 | 1 | 0.48 | cabin wall with door (hinged) | (-0.5, 0, 0.3) / (0.5, 1, 0.78) |
| cabin-doorway.glb | 1 | 1 | 0.4 | cabin wall, doorway opening | (-0.5, 0, 0.3) / (0.5, 1, 0.7) |
| cabin-doorway-center.glb | 1 | 0.2 | 0.4 | cabin doorway lintel piece | (-0.5, 0.8, 0.3) / (0.5, 1, 0.7) |
| cabin-doorway-left.glb | 1 | 1 | 0.4 | cabin wall, doorway left half | (-0.5, 0, 0.3) / (0.5, 1, 0.7) |
| cabin-doorway-right.glb | 1 | 1 | 0.4 | cabin wall, doorway right half | (-0.5, 0, 0.3) / (0.5, 1, 0.7) |
| cabin-fence.glb | 1.1 | 0.4 | 0.2 | low wooden fence segment | (-1.1, 0, 0.85) / (0, 0.4, 1.05) |
| cabin-overhang-door-rotate.glb | 1 | 1 | 0.54 | cabin door with porch overhang | (-0.5, 0, 0.3) / (0.5, 1, 0.84) |
| cabin-overhang-doorway.glb | 1 | 1 | 0.54 | cabin doorway with porch overhang | (-0.5, 0, 0.3) / (0.5, 1, 0.84) |
| cabin-roof.glb | 1.28 | 1.42 | 1.4 | cabin roof tile, green | (-0.5, -0.14, -0.7) / (0.78, 1.28, 0.7) |
| cabin-roof-chimney.glb | 1.28 | 1.42 | 1.4 | cabin roof with chimney | (-0.5, -0.14, -0.7) / (0.78, 1.28, 0.7) |
| cabin-roof-corner.glb | 1.31 | 1.62 | 1.31 | cabin roof corner | (-0.53, -0.14, -0.53) / (0.78, 1.48, 0.78) |
| cabin-roof-dormer.glb | 1.28 | 1.21 | 1.1 | cabin roof dormer window |  |
| cabin-roof-point.glb | 1.49 | 1.43 | 1.4 | cabin roof gable end | (-0.74, -0.09, -0.7) / (0.74, 1.34, 0.7) |
| cabin-roof-snow.glb | 1.31 | 1.48 | 1.4 | snowy cabin roof tile | (-0.5, -0.14, -0.7) / (0.81, 1.34, 0.7) |
| cabin-roof-snow-chimney.glb | 1.31 | 1.48 | 1.4 | snowy cabin roof with chimney | (-0.5, -0.14, -0.7) / (0.81, 1.34, 0.7) |
| cabin-roof-snow-corner.glb | 1.34 | 1.62 | 1.34 | snowy cabin roof corner | (-0.53, -0.14, -0.53) / (0.81, 1.48, 0.81) |
| cabin-roof-snow-dormer.glb | 1.35 | 1.31 | 1.1 | snowy cabin roof dormer |  |
| cabin-roof-snow-point.glb | 1.59 | 1.52 | 1.4 | snowy cabin roof gable end | (-0.79, -0.09, -0.7) / (0.79, 1.44, 0.7) |
| cabin-roof-top.glb | 0.2 | 0.2 | 1 | cabin roof ridge cap |  |
| cabin-wall.glb | 1 | 1 | 0.3 | log cabin wall, 1m | (-0.5, 0, 0.35) / (0.5, 1, 0.65) |
| cabin-wall-low.glb | 1 | 0.4 | 0.3 | log cabin wall, low | (-0.5, 0, 0.35) / (0.5, 0.4, 0.65) |
| cabin-wall-roof.glb | 1 | 1 | 0.3 | cabin gable wall (triangle) | (-0.5, 0, 0.35) / (0.5, 1, 0.65) |
| cabin-wall-roof-center.glb | 1 | 1 | 0.3 | cabin gable wall, center | (-0.5, 0, 0.35) / (0.5, 1, 0.65) |
| cabin-wall-wreath.glb | 1 | 1 | 0.41 | cabin wall with wreath | (-0.5, 0, 0.35) / (0.5, 1, 0.76) |
| cabin-window-a.glb | 1 | 1 | 0.55 | cabin wall with window A | (-0.5, 0, 0.3) / (0.5, 1, 0.84) |
| cabin-window-b.glb | 1 | 1 | 0.55 | cabin wall with window B | (-0.5, 0, 0.3) / (0.5, 1, 0.84) |
| cabin-window-c.glb | 1 | 1 | 0.55 | cabin wall with window C | (-0.5, 0, 0.3) / (0.5, 1, 0.84) |
| cabin-window-large.glb | 1 | 1 | 0.7 | cabin wall, large window | (-0.5, 0, 0.35) / (0.5, 1, 1.05) |
| candy-cane-green.glb | 0.3 | 0.45 | 0.1 | candy cane, green stripes | (-0.25, 0, -0.05) / (0.05, 0.45, 0.05) |
| candy-cane-red.glb | 0.3 | 0.45 | 0.1 | candy cane, red stripes |  |
| festivus-pole.glb | 0.5 | 1.4 | 0.5 | festivus pole (metal pole) |  |
| floor-stone.glb | 1 | 0.07 | 1 | stone floor tile | (-1, 0, 0) / (0, 0.07, 1) |
| floor-wood.glb | 1 | 0.07 | 1 | wooden floor tile |  |
| floor-wood-snow.glb | 1 | 0.07 | 1 | snowy wooden floor tile |  |
| gingerbread-man.glb | 0.34 | 0.38 | 0.08 | gingerbread man cookie |  |
| gingerbread-woman.glb | 0.34 | 0.4 | 0.12 | gingerbread woman cookie |  |
| hanukkah-dreidel.glb | 0.16 | 0.36 | 0.16 | dreidel |  |
| hanukkah-menorah.glb | 0.56 | 0.65 | 0.19 | menorah, gold |  |
| hanukkah-menorah-candles.glb | 0.57 | 0.87 | 0.19 | menorah with candles |  |
| kwanzaa-kikombe.glb | 0.25 | 0.3 | 0.25 | kikombe cup |  |
| kwanzaa-kinara.glb | 0.85 | 0.47 | 0.15 | kinara with candles |  |
| kwanzaa-kinara-alternative.glb | 0.75 | 0.47 | 0.15 | kinara, alternative style |  |
| lantern.glb | 0.53 | 1.74 | 0.46 | street lamp post, black |  |
| lantern-hanging.glb | 0.42 | 0.67 | 0.42 | hanging lantern | (-0.21, -0.57, 0) / (0.21, 0.1, 0.42) |
| lights-colored.glb | 1.01 | 0.32 | 0.06 | string lights, multicolor, 1m |  |
| lights-green.glb | 1.01 | 0.32 | 0.06 | string lights, green, 1m |  |
| lights-red.glb | 1.01 | 0.32 | 0.06 | string lights, red, 1m |  |
| nutcracker.glb | 0.55 | 1.08 | 0.35 | nutcracker soldier figure |  |
| present-a-cube.glb | 0.45 | 0.57 | 0.45 | present, white/red ribbon, cube |  |
| present-a-rectangle.glb | 0.65 | 0.42 | 0.45 | present, white/red, long |  |
| present-a-round.glb | 0.55 | 0.57 | 0.55 | present, white/red, round |  |
| present-b-cube.glb | 0.45 | 0.47 | 0.45 | present, green/gold ribbon, cube |  |
| present-b-rectangle.glb | 0.65 | 0.47 | 0.45 | present, green/gold, long |  |
| present-b-round.glb | 0.55 | 0.47 | 0.55 | present, green/gold, round |  |
| reindeer.glb | 0.62 | 1.12 | 1.07 | reindeer, brown | (-0.31, 0, -0.62) / (0.31, 1.12, 0.45) |
| rocks-large.glb | 3.14 | 1.71 | 2.69 | snowy rock cluster, large | (-1.49, 0, -1.34) / (1.65, 1.71, 1.34) |
| rocks-medium.glb | 1.98 | 0.88 | 1.72 | snowy rock cluster, medium |  |
| rocks-small.glb | 1.54 | 0.65 | 1.42 | snowy rock cluster, small |  |
| sled.glb | 0.62 | 0.38 | 1 | wooden sled |  |
| sled-long.glb | 0.62 | 0.38 | 1 | wooden sled, long |  |
| snow-bunker.glb | 1.94 | 0.41 | 1.35 | snow mound/fort, low | (-1.03, 0, -0.67) / (0.91, 0.41, 0.67) |
| snow-flat.glb | 1.86 | 0.1 | 1.45 | flat snow patch |  |
| snow-flat-large.glb | 3.1 | 0.1 | 2.41 | flat snow patch, large |  |
| snow-pile.glb | 0.99 | 0.2 | 1.11 | small snow pile |  |
| snowflake-a.glb | 0.35 | 0.4 | 0.09 | snowflake ornament A | (-0.35, 0, -0.04) / (0, 0.4, 0.05) |
| snowflake-b.glb | 0.37 | 0.4 | 0.09 | snowflake ornament B | (-0.37, 0, -0.04) / (0, 0.4, 0.05) |
| snowflake-c.glb | 0.35 | 0.4 | 0.09 | snowflake ornament C | (-0.35, 0, -0.04) / (0, 0.4, 0.05) |
| snowman.glb | 1.1 | 1.06 | 0.69 | snowman, scarf |  |
| snowman-hat.glb | 1.08 | 1.36 | 0.69 | snowman with top hat |  |
| sock-green.glb | 0.31 | 0.62 | 0.2 | Christmas stocking, green | (-0.15, 0.02, -0.1) / (0.15, 0.64, 0.1) |
| sock-green-cane.glb | 0.42 | 0.73 | 0.24 | green stocking with candy cane | (-0.27, 0.02, -0.1) / (0.15, 0.75, 0.15) |
| sock-red.glb | 0.31 | 0.62 | 0.2 | Christmas stocking, red | (-0.15, 0.02, -0.1) / (0.15, 0.64, 0.1) |
| sock-red-cane.glb | 0.42 | 0.73 | 0.24 | red stocking with candy cane | (-0.27, 0.02, -0.1) / (0.15, 0.75, 0.15) |
| train-locomotive.glb | 0.67 | 0.43 | 0.27 | toy train locomotive, red |  |
| train-tender.glb | 0.35 | 0.18 | 0.2 | toy train coal tender |  |
| train-wagon.glb | 0.71 | 0.31 | 0.21 | toy train wagon, enclosed |  |
| train-wagon-flat.glb | 0.69 | 0.17 | 0.2 | toy train flat wagon |  |
| train-wagon-flat-short.glb | 0.35 | 0.17 | 0.2 | toy train flat wagon, short |  |
| train-wagon-logs.glb | 0.69 | 0.22 | 0.2 | toy train log wagon |  |
| train-wagon-short.glb | 0.37 | 0.31 | 0.21 | toy train wagon, short |  |
| trainset-rail-bend.glb | 0.85 | 0.01 | 0.85 | toy rail, bend | (-0.5, 0, -0.5) / (0.35, 0.02, 0.35) |
| trainset-rail-corner.glb | 0.35 | 0.01 | 0.35 | toy rail, tight corner | (-0.25, 0, -0.25) / (0.1, 0.02, 0.1) |
| trainset-rail-detailed-bend.glb | 0.9 | 0.04 | 0.9 | toy rail w/ sleepers, bend |  |
| trainset-rail-detailed-corner.glb | 0.4 | 0.04 | 0.4 | toy rail w/ sleepers, corner |  |
| trainset-rail-detailed-straight.glb | 0.5 | 0.04 | 0.3 | toy rail w/ sleepers, straight |  |
| trainset-rail-straight.glb | 0.5 | 0.01 | 0.2 | toy rail, straight |  |
| tree.glb | 1.19 | 1.92 | 1.19 | pine tree, plain green |  |
| tree-decorated.glb | 1.19 | 2.29 | 1.19 | Christmas tree, decorated, star |  |
| tree-decorated-snow.glb | 1.25 | 2.29 | 1.25 | Christmas tree, decorated, snowy |  |
| tree-snow-a.glb | 1.19 | 1.92 | 1.19 | snowy pine tree A |  |
| tree-snow-b.glb | 1.25 | 1.97 | 1.25 | snowy pine tree B |  |
| tree-snow-c.glb | 1.19 | 1.92 | 1.19 | snowy pine tree C, white |  |
| wreath.glb | 0.67 | 0.76 | 0.26 | wreath, plain green | (-0.23, 0, -0.13) / (0.44, 0.76, 0.12) |
| wreath-decorated.glb | 0.67 | 0.76 | 0.26 | wreath with red bow | (-0.23, 0, -0.13) / (0.44, 0.76, 0.12) |

## Nature Kit (curated 79 of 329)

Folder: `assets/models/kenney/nature-kit/` - source https://kenney.nl/assets/nature-kit - texture: none (plain materials)

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| bridge_wood.glb | 1.04 | 0.4 | 1.04 | small wooden footbridge | (-0.52, -0.05, -0.52) / (0.52, 0.35, 0.52) |
| campfire_logs.glb | 0.29 | 0.06 | 0.29 | campfire, log ring | (-0.15, -0.05, -0.15) / (0.15, 0.01, 0.15) |
| crop_carrot.glb | 0.34 | 0.62 | 0.34 | carrot crop, in ground | (-0.17, -0.05, -0.17) / (0.17, 0.57, 0.17) |
| crop_pumpkin.glb | 0.44 | 0.33 | 0.45 | pumpkin crop | (-0.22, -0.05, -0.23) / (0.22, 0.28, 0.23) |
| crop_turnip.glb | 0.34 | 0.66 | 0.34 | turnip crop | (-0.17, -0.05, -0.17) / (0.17, 0.61, 0.17) |
| crops_dirtRow.glb | 1 | 0.05 | 0.62 | tilled dirt row | (-0.5, -0.05, -0.28) / (0.5, 0, 0.34) |
| crops_wheatStageB.glb | 0.54 | 0.54 | 0.45 | wheat crop, grown | (-0.27, -0.05, -0.22) / (0.27, 0.48, 0.22) |
| fence_bend.glb | 1 | 0.34 | 1 | wood fence, curved bend | (-0.5, -0.05, -0.5) / (0.5, 0.29, 0.5) |
| fence_corner.glb | 1 | 0.34 | 1 | wood fence, corner | (-0.5, -0.05, -0.5) / (0.5, 0.29, 0.5) |
| fence_gate.glb | 1 | 0.34 | 0.07 | wood fence gate | (-0.5, -0.05, -0.5) / (0.5, 0.29, -0.43) |
| fence_planks.glb | 1 | 0.34 | 0.1 | wood plank fence | (-0.5, -0.05, -0.53) / (0.5, 0.29, -0.43) |
| fence_planksDouble.glb | 1 | 0.34 | 0.06 | wood plank fence, double | (-0.5, -0.05, -0.53) / (0.5, 0.29, -0.47) |
| fence_simple.glb | 1 | 0.34 | 0.07 | wood rail fence, end posts | (-0.5, -0.05, -0.5) / (0.5, 0.29, -0.43) |
| fence_simpleCenter.glb | 1 | 0.34 | 0.07 | wood rail fence, center post | (-0.5, -0.05, -0.5) / (0.5, 0.29, -0.43) |
| fence_simpleHigh.glb | 1.04 | 0.34 | 0.11 | wood rail fence, tall | (-0.52, -0.05, -0.52) / (0.52, 0.29, -0.41) |
| fence_simpleLow.glb | 1.04 | 0.2 | 0.11 | wood rail fence, low | (-0.52, -0.05, -0.52) / (0.52, 0.14, -0.41) |
| flower_redA.glb | 0.16 | 0.29 | 0.18 | flower, red | (-0.1, -0.05, -0.09) / (0.05, 0.24, 0.09) |
| grass.glb | 0.38 | 0.25 | 0.39 | grass tuft | (-0.2, -0.05, -0.24) / (0.18, 0.2, 0.15) |
| grass_large.glb | 0.41 | 0.25 | 0.41 | grass tuft, large | (-0.2, -0.05, -0.21) / (0.21, 0.2, 0.2) |
| grass_leafs.glb | 0.23 | 0.14 | 0.26 | leafy ground plant | (-0.12, -0.05, -0.13) / (0.11, 0.09, 0.12) |
| ground_grass.glb | 1 | 0 | 1 | ground tile, grass | (-0.5, -0.05, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathBend.glb | 1 | 0.05 | 1 | ground tile, path bend | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathCross.glb | 1 | 0.05 | 1 | ground tile, path cross | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathEnd.glb | 1 | 0.05 | 1 | ground tile, path end | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathSplit.glb | 1 | 0.05 | 1 | ground tile, path T-split | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathStraight.glb | 1 | 0.05 | 1 | ground tile, dirt path straight | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| ground_pathTile.glb | 1 | 0.05 | 1 | ground tile, all path | (-0.5, -0.1, -0.5) / (0.5, -0.05, 0.5) |
| log.glb | 0.23 | 0.17 | 0.71 | log, small | (-0.11, -0.05, -0.35) / (0.12, 0.12, 0.35) |
| log_large.glb | 1 | 0.42 | 0.55 | log, large | (-0.5, -0.05, -0.25) / (0.5, 0.37, 0.3) |
| log_stack.glb | 0.42 | 0.35 | 0.71 | log pile | (-0.22, -0.05, -0.35) / (0.2, 0.3, 0.35) |
| log_stackLarge.glb | 0.63 | 0.35 | 0.71 | log pile, large | (-0.32, -0.05, -0.35) / (0.31, 0.3, 0.35) |
| mushroom_red.glb | 0.17 | 0.2 | 0.2 | mushroom, red | (-0.09, -0.05, -0.1) / (0.09, 0.15, 0.11) |
| mushroom_redGroup.glb | 0.27 | 0.25 | 0.25 | mushroom cluster, red | (-0.14, -0.05, -0.11) / (0.13, 0.2, 0.14) |
| mushroom_tan.glb | 0.19 | 0.15 | 0.22 | mushroom, tan | (-0.09, -0.05, -0.11) / (0.1, 0.1, 0.12) |
| path_stone.glb | 1 | 0.05 | 0.58 | stone stepping path | (-0.5, -0.05, -0.3) / (0.5, 0, 0.28) |
| path_wood.glb | 1 | 0.05 | 0.51 | wooden plank path | (-0.5, -0.05, -0.26) / (0.5, 0, 0.26) |
| plant_bush.glb | 0.4 | 0.24 | 0.4 | bush, round | (-0.2, -0.05, -0.2) / (0.2, 0.19, 0.2) |
| plant_bushDetailed.glb | 0.6 | 0.36 | 0.6 | bush, detailed | (-0.3, -0.05, -0.3) / (0.3, 0.31, 0.3) |
| plant_bushLarge.glb | 0.37 | 0.24 | 0.34 | bush, large | (-0.19, -0.05, -0.17) / (0.19, 0.19, 0.17) |
| plant_bushSmall.glb | 0.38 | 0.21 | 0.34 | bush, small | (-0.19, -0.05, -0.17) / (0.19, 0.16, 0.17) |
| plant_bushTriangle.glb | 0.36 | 0.29 | 0.41 | bush, pointed | (-0.24, -0.05, -0.21) / (0.13, 0.25, 0.21) |
| rock_largeA.glb | 0.79 | 0.26 | 1.01 | rock, large flat A | (-0.39, -0.05, -0.51) / (0.39, 0.21, 0.51) |
| rock_largeC.glb | 1.06 | 0.32 | 1.02 | rock, large C | (-0.53, -0.05, -0.51) / (0.53, 0.27, 0.51) |
| rock_largeE.glb | 1.09 | 0.29 | 0.92 | rock, large E | (-0.55, -0.05, -0.46) / (0.55, 0.24, 0.46) |
| rock_smallA.glb | 0.36 | 0.19 | 0.36 | rock, small A | (-0.18, -0.05, -0.18) / (0.18, 0.14, 0.18) |
| rock_smallC.glb | 0.36 | 0.12 | 0.36 | rock, small C | (-0.18, -0.05, -0.18) / (0.18, 0.07, 0.18) |
| rock_smallFlatA.glb | 0.5 | 0.07 | 0.43 | rock, small flat | (-0.25, -0.05, -0.21) / (0.25, 0.01, 0.21) |
| rock_tallA.glb | 0.98 | 1 | 0.68 | rock, tall boulder | (-0.49, -0.05, -0.34) / (0.49, 0.95, 0.34) |
| rock_tallE.glb | 0.46 | 0.44 | 0.53 | rock, tall E | (-0.23, -0.05, -0.26) / (0.23, 0.39, 0.26) |
| sign.glb | 0.3 | 0.41 | 0.07 | wooden signpost | (-0.15, -0.05, -0.05) / (0.15, 0.36, 0.02) |
| stone_largeB.glb | 0.77 | 0.43 | 1.01 | stone (grey), large | (-0.38, -0.05, -0.51) / (0.38, 0.38, 0.51) |
| stone_smallB.glb | 0.36 | 0.18 | 0.36 | stone (grey), small | (-0.18, -0.05, -0.18) / (0.18, 0.13, 0.18) |
| stump_old.glb | 0.36 | 0.27 | 0.37 | tree stump, old | (-0.16, -0.05, -0.19) / (0.2, 0.22, 0.19) |
| stump_round.glb | 0.32 | 0.21 | 0.37 | tree stump, round | (-0.16, -0.05, -0.19) / (0.16, 0.16, 0.19) |
| stump_squareDetailed.glb | 0.44 | 0.2 | 0.44 | tree stump, chopped | (-0.22, -0.05, -0.22) / (0.22, 0.15, 0.22) |
| tree_cone_dark.glb | 0.53 | 1.43 | 0.53 | conifer cone, dark | (-0.26, -0.05, -0.26) / (0.26, 1.38, 0.26) |
| tree_default.glb | 0.76 | 1.71 | 0.65 | leafy tree, round | (-0.38, -0.05, -0.33) / (0.38, 1.66, 0.33) |
| tree_default_dark.glb | 0.76 | 1.71 | 0.65 | leafy tree, dark green | (-0.38, -0.05, -0.33) / (0.38, 1.66, 0.33) |
| tree_detailed.glb | 0.85 | 1.33 | 0.76 | leafy tree, detailed | (-0.43, -0.05, -0.37) / (0.41, 1.28, 0.39) |
| tree_fat.glb | 0.76 | 1.15 | 0.65 | leafy tree, fat/bushy | (-0.38, -0.05, -0.33) / (0.38, 1.1, 0.33) |
| tree_oak.glb | 0.64 | 1.23 | 0.74 | oak tree | (-0.32, -0.05, -0.37) / (0.32, 1.18, 0.37) |
| tree_oak_dark.glb | 0.64 | 1.23 | 0.74 | oak tree, dark green | (-0.32, -0.05, -0.37) / (0.32, 1.18, 0.37) |
| tree_pineDefaultA.glb | 0.53 | 1.55 | 0.53 | pine tree, default A | (-0.27, -0.05, -0.27) / (0.27, 1.5, 0.27) |
| tree_pineDefaultB.glb | 0.53 | 1.55 | 0.53 | pine tree, default B | (-0.27, -0.05, -0.27) / (0.27, 1.5, 0.27) |
| tree_pineGroundA.glb | 0.48 | 0.92 | 0.56 | pine sapling, low | (-0.24, -0.05, -0.28) / (0.24, 0.86, 0.28) |
| tree_pineRoundA.glb | 0.62 | 1.37 | 0.71 | pine, rounded tiers A | (-0.31, -0.05, -0.36) / (0.31, 1.32, 0.36) |
| tree_pineRoundC.glb | 0.48 | 1.25 | 0.56 | pine, rounded tiers C | (-0.24, -0.05, -0.28) / (0.24, 1.2, 0.28) |
| tree_pineRoundE.glb | 0.53 | 1.25 | 0.53 | pine, rounded tiers E | (-0.27, -0.05, -0.27) / (0.27, 1.2, 0.27) |
| tree_pineSmallA.glb | 0.5 | 0.97 | 0.5 | pine tree, small A | (-0.25, -0.05, -0.25) / (0.25, 0.92, 0.25) |
| tree_pineSmallC.glb | 0.39 | 1.12 | 0.39 | pine tree, small C | (-0.18, -0.05, -0.18) / (0.21, 1.07, 0.21) |
| tree_pineTallA.glb | 0.39 | 1.53 | 0.39 | pine tree, tall A | (-0.18, -0.05, -0.19) / (0.21, 1.48, 0.2) |
| tree_pineTallA_detailed.glb | 0.39 | 1.53 | 0.39 | pine tree, tall, detailed A | (-0.18, -0.05, -0.19) / (0.21, 1.48, 0.2) |
| tree_pineTallB_detailed.glb | 0.39 | 1.94 | 0.39 | pine tree, tall, detailed B | (-0.18, -0.05, -0.19) / (0.21, 1.88, 0.2) |
| tree_pineTallC.glb | 0.48 | 1.67 | 0.56 | pine tree, tall C | (-0.24, -0.05, -0.28) / (0.24, 1.62, 0.28) |
| tree_pineTallD_detailed.glb | 0.48 | 2.08 | 0.56 | pine tree, tallest, detailed | (-0.24, -0.05, -0.28) / (0.24, 2.03, 0.28) |
| tree_simple.glb | 0.35 | 1.52 | 0.41 | tree, simple cone | (-0.18, -0.05, -0.2) / (0.18, 1.47, 0.2) |
| tree_small.glb | 0.35 | 1.11 | 0.41 | tree, small | (-0.18, -0.05, -0.2) / (0.18, 1.06, 0.2) |
| tree_tall.glb | 0.4 | 1.69 | 0.46 | tree, tall narrow | (-0.2, -0.05, -0.23) / (0.2, 1.64, 0.23) |
| tree_thin.glb | 0.68 | 1.49 | 0.62 | tree, thin trunk | (-0.26, -0.05, -0.25) / (0.42, 1.44, 0.36) |

## City Kit Suburban (all 40 GLBs)

Folder: `assets/models/kenney/city-kit-suburban/` - source https://kenney.nl/assets/city-kit-suburban - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| building-type-a.glb | 1.3 | 0.83 | 1.03 | suburban house, small, green roof |  |
| building-type-b.glb | 1.83 | 1.14 | 1.14 | suburban house, wide, two-storey |  |
| building-type-c.glb | 1.29 | 1.03 | 1.03 | suburban house, two-storey |  |
| building-type-d.glb | 1.76 | 1.24 | 1.03 | suburban house, wide, garage |  |
| building-type-e.glb | 1.3 | 1.14 | 1.03 | suburban house, two-storey |  |
| building-type-f.glb | 1.43 | 1.14 | 1.41 | suburban house, L-shape, porch |  |
| building-type-g.glb | 1.45 | 0.77 | 1.18 | bungalow, wide, round porch |  |
| building-type-h.glb | 1.3 | 0.74 | 0.92 | bungalow, solar panels |  |
| building-type-i.glb | 1.29 | 0.74 | 1.03 | bungalow, wide, solar panels |  |
| building-type-j.glb | 1.37 | 1.04 | 0.92 | suburban house, solar panels |  |
| building-type-k.glb | 0.92 | 1.15 | 1.02 | narrow modern house, two-storey |  |
| building-type-l.glb | 1.03 | 1.05 | 1.02 | modern house, dark, two-storey |  |
| building-type-m.glb | 1.43 | 0.74 | 1.43 | bungalow, wide, low |  |
| building-type-n.glb | 1.78 | 1.14 | 1.38 | suburban house, L-shape |  |
| building-type-o.glb | 1.27 | 1.14 | 1.03 | modern house, dark, flat roof |  |
| building-type-p.glb | 1.24 | 0.92 | 0.99 | modern house, dark, carport |  |
| building-type-q.glb | 1.24 | 0.92 | 0.89 | modern house, dark, flat roof |  |
| building-type-r.glb | 1.03 | 1.14 | 1.02 | small cottage, two-storey |  |
| building-type-s.glb | 1.41 | 1.14 | 1.09 | suburban house, gabled |  |
| building-type-t.glb | 1.31 | 1.16 | 1.41 | suburban house, large |  |
| building-type-u.glb | 1.43 | 1.14 | 1.09 | suburban house, dormer |  |
| driveway-long.glb | 0.36 | 0.01 | 0.4 | driveway slab, long |  |
| driveway-short.glb | 0.36 | 0.01 | 0.2 | driveway slab, short |  |
| fence.glb | 0.47 | 0.27 | 0.07 | brick-post fence segment |  |
| fence-1x2.glb | 0.88 | 0.27 | 0.44 | yard fence, U-shape 1x2 |  |
| fence-1x3.glb | 1.27 | 0.27 | 0.44 | yard fence, U-shape 1x3 |  |
| fence-1x4.glb | 1.68 | 0.27 | 0.44 | yard fence, U-shape 1x4 |  |
| fence-2x2.glb | 0.88 | 0.27 | 0.84 | yard fence enclosure 2x2 |  |
| fence-2x3.glb | 1.27 | 0.27 | 0.84 | yard fence enclosure 2x3 |  |
| fence-3x2.glb | 0.88 | 0.27 | 1.24 | yard fence enclosure 3x2 |  |
| fence-3x3.glb | 1.27 | 0.27 | 1.24 | yard fence enclosure 3x3 |  |
| fence-low.glb | 1.27 | 0.17 | 0.84 | low yard fence enclosure |  |
| path-long.glb | 0.2 | 0.01 | 0.4 | garden path, long |  |
| path-short.glb | 0.2 | 0.01 | 0.2 | garden path, short |  |
| path-stones-long.glb | 0.14 | 0.01 | 0.4 | stepping stones, long |  |
| path-stones-messy.glb | 0.16 | 0.01 | 0.36 | stepping stones, messy |  |
| path-stones-short.glb | 0.14 | 0.01 | 0.2 | stepping stones, short |  |
| planter.glb | 0.4 | 0.18 | 0.3 | planter box with bushes |  |
| tree-large.glb | 0.21 | 0.77 | 0.24 | town tree, tall cone |  |
| tree-small.glb | 0.21 | 0.57 | 0.24 | town tree, small cone |  |

## City Kit Commercial (all 41 GLBs)

Folder: `assets/models/kenney/city-kit-commercial/` - source https://kenney.nl/assets/city-kit-commercial - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| building-a.glb | 0.88 | 1.29 | 0.94 | shop/apartment block, 3-floor |  |
| building-b.glb | 0.97 | 1.29 | 0.94 | shop/apartment block, 3-floor |  |
| building-c.glb | 0.88 | 0.89 | 1.09 | shop building, 2-floor, shopfront |  |
| building-d.glb | 0.84 | 1.29 | 0.9 | shop/apartment block, 3-floor |  |
| building-e.glb | 1.64 | 0.89 | 1.01 | wide shop row, 2-floor |  |
| building-f.glb | 0.84 | 1.69 | 1.03 | tall shop building, 4-floor |  |
| building-g.glb | 0.97 | 1.69 | 0.92 | tall shop building, 4-floor |  |
| building-h.glb | 0.88 | 1.29 | 1.01 | shop building, 3-floor, dark |  |
| building-i.glb | 1.24 | 1.68 | 1.3 | apartment block, 4-floor |  |
| building-j.glb | 2.08 | 1.69 | 1.34 | wide apartment block |  |
| building-k.glb | 2.08 | 1.47 | 0.94 | wide shopping block, low |  |
| building-l.glb | 1.37 | 2.27 | 1.4 | office building, 5-floor |  |
| building-m.glb | 1.24 | 3.15 | 1.24 | office tower, narrow |  |
| building-n.glb | 2.32 | 2.48 | 1.82 | large office building, wing |  |
| building-skyscraper-a.glb | 1.36 | 2.88 | 1.36 | skyscraper, short |  |
| building-skyscraper-b.glb | 1.36 | 4.48 | 1.36 | skyscraper, tall glass |  |
| building-skyscraper-c.glb | 1.28 | 4.08 | 1.39 | skyscraper, tall |  |
| building-skyscraper-d.glb | 1.28 | 5.47 | 1.39 | skyscraper, tallest |  |
| building-skyscraper-e.glb | 1.29 | 4.08 | 1.24 | skyscraper, tall, green trim |  |
| detail-awning.glb | 0.4 | 0.4 | 0.15 | shop awning, green | (-0.2, 0, 0.1) / (0.2, 0.4, 0.25) |
| detail-awning-wide.glb | 0.8 | 0.4 | 0.15 | shop awning, wide, green | (-0.4, 0, 0.1) / (0.4, 0.4, 0.25) |
| detail-overhang.glb | 0.5 | 0.4 | 0.2 | shop overhang/canopy, white | (-0.25, 0, 0.05) / (0.25, 0.4, 0.25) |
| detail-overhang-wide.glb | 1 | 0.4 | 0.2 | shop overhang, wide | (-0.5, 0, 0.05) / (0.5, 0.4, 0.25) |
| detail-parasol-a.glb | 0.35 | 0.45 | 0.4 | cafe parasol with table |  |
| detail-parasol-b.glb | 0.35 | 0.45 | 0.4 | cafe parasol with table, alt |  |
| low-detail-building-a.glb | 0.5 | 2 | 0.5 | background tower, low-poly |  |
| low-detail-building-b.glb | 0.5 | 2.23 | 0.5 | background tower, low-poly |  |
| low-detail-building-c.glb | 0.5 | 2.25 | 0.5 | background tower, low-poly |  |
| low-detail-building-d.glb | 0.5 | 1.75 | 0.5 | background tower, low-poly |  |
| low-detail-building-e.glb | 0.5 | 1.8 | 0.5 | background tower, low-poly |  |
| low-detail-building-f.glb | 0.5 | 2 | 0.5 | background tower, low-poly |  |
| low-detail-building-g.glb | 0.5 | 2 | 0.5 | background tower, low-poly |  |
| low-detail-building-h.glb | 0.5 | 2.1 | 0.5 | background tower, low-poly |  |
| low-detail-building-i.glb | 0.5 | 1.77 | 0.5 | background tower, low-poly |  |
| low-detail-building-j.glb | 0.5 | 1.75 | 0.5 | background tower, low-poly |  |
| low-detail-building-k.glb | 0.5 | 1.55 | 0.5 | background tower, low-poly |  |
| low-detail-building-l.glb | 0.5 | 1.85 | 0.5 | background tower, low-poly |  |
| low-detail-building-m.glb | 0.5 | 1.98 | 0.5 | background tower, low-poly |  |
| low-detail-building-n.glb | 0.5 | 0.7 | 0.5 | background block, short, low-poly |  |
| low-detail-building-wide-a.glb | 1 | 1.1 | 0.5 | background building, wide, low-poly |  |
| low-detail-building-wide-b.glb | 1 | 1.15 | 0.5 | background building, wide, low-poly |  |

## City Kit Roads (all 95 GLBs)

Folder: `assets/models/kenney/city-kit-roads/` - source https://kenney.nl/assets/city-kit-roads - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| bridge-pillar.glb | 0.1 | 0.5 | 0.1 | bridge support pillar |  |
| bridge-pillar-wide.glb | 0.14 | 0.5 | 0.14 | bridge support pillar, wide |  |
| construction-barrier.glb | 0.14 | 0.13 | 0.23 | construction barrier |  |
| construction-cone.glb | 0.07 | 0.09 | 0.07 | construction cone |  |
| construction-fence.glb | 0.07 | 0.18 | 0.38 | construction fence |  |
| construction-light.glb | 0.07 | 0.23 | 0.07 | construction warning light |  |
| dumpster.glb | 0.28 | 0.21 | 0.37 | dumpster/skip |  |
| electricity-pole.glb | 0.58 | 0.53 | 0.21 | power pole, cross arm |  |
| electricity-pole-single.glb | 0.08 | 0.53 | 0.21 | power pole, single |  |
| electricity-pole-wide.glb | 1.08 | 0.53 | 0.21 | power pole, wide |  |
| electricity-side.glb | 0.56 | 0.53 | 0.43 | power pole, roadside | (-0.28, 0, -0.14) / (0.28, 0.53, 0.29) |
| electricity-side-single.glb | 0.06 | 0.53 | 0.43 | power pole, roadside single | (-0.03, 0, -0.4) / (0.03, 0.53, 0.03) |
| electricity-side-wide.glb | 1.06 | 0.53 | 0.43 | power pole, roadside wide | (-0.53, 0, -0.14) / (0.53, 0.53, 0.29) |
| electricity-wires.glb | 0.51 | 0.07 | 0.18 | power wires span | (-0.28, 0.44, -0.09) / (0.22, 0.5, 0.09) |
| electricity-wires-wide.glb | 1.01 | 0.1 | 0.18 | power wires span, wide | (-0.54, 0.4, -0.09) / (0.47, 0.5, 0.09) |
| light-curved.glb | 0.05 | 0.68 | 0.23 | street light, curved arm | (-0.03, 0, -0.2) / (0.03, 0.68, 0.03) |
| light-curved-cross.glb | 0.4 | 0.68 | 0.4 | street light, curved 4-way |  |
| light-curved-double.glb | 0.05 | 0.68 | 0.4 | street light, curved double |  |
| light-square.glb | 0.05 | 0.6 | 0.24 | street light, square arm | (-0.03, 0, -0.21) / (0.03, 0.6, 0.03) |
| light-square-cross.glb | 0.42 | 0.6 | 0.42 | street light, square 4-way |  |
| light-square-double.glb | 0.05 | 0.6 | 0.42 | street light, square double |  |
| road-bend.glb | 1 | 0.02 | 1 | road tile, 90deg bend |  |
| road-bend-barrier.glb | 1 | 0.08 | 1 | road bend, barriers |  |
| road-bend-sidewalk.glb | 1 | 0.02 | 1 | road bend with sidewalk |  |
| road-bend-square.glb | 1 | 0.02 | 1 | road bend, square corner |  |
| road-bend-square-barrier.glb | 1 | 0.08 | 1 | road bend square, barriers |  |
| road-bridge.glb | 1 | 0.52 | 1 | road bridge deck |  |
| road-crossing.glb | 1 | 0.02 | 1 | road straight, zebra crossing |  |
| road-crossroad.glb | 1 | 0.02 | 1 | road 4-way crossroad |  |
| road-crossroad-barrier.glb | 1 | 0.08 | 1 | road crossroad, barriers |  |
| road-crossroad-line.glb | 1 | 0.02 | 1 | road crossroad, stop lines |  |
| road-crossroad-path.glb | 1 | 0.02 | 1 | road crossroad, crosswalks |  |
| road-curve.glb | 2 | 0.02 | 2 | road tile, wide 2x2 curve |  |
| road-curve-barrier.glb | 2 | 0.08 | 2 | road wide curve, barriers |  |
| road-curve-intersection.glb | 2 | 0.02 | 2 | road curve + T junction |  |
| road-curve-intersection-barrier.glb | 2 | 0.08 | 2 | road curve junction, barriers |  |
| road-curve-pavement.glb | 2 | 0.02 | 2 | road wide curve, pavement |  |
| road-driveway-double.glb | 1 | 0.02 | 1 | road straight, 2 driveways |  |
| road-driveway-double-barrier.glb | 1 | 0.08 | 1 | road 2 driveways, barriers |  |
| road-driveway-single.glb | 1 | 0.02 | 1 | road straight, 1 driveway |  |
| road-driveway-single-barrier.glb | 1 | 0.08 | 1 | road driveway, barriers |  |
| road-end.glb | 1 | 0.02 | 1 | road dead end, square |  |
| road-end-barrier.glb | 1 | 0.08 | 1 | road dead end, barriers |  |
| road-end-round.glb | 1 | 0.02 | 1 | road dead end, rounded |  |
| road-end-round-barrier.glb | 1 | 0.08 | 1 | road round end, barriers |  |
| road-intersection.glb | 1 | 0.02 | 1 | road T-intersection |  |
| road-intersection-barrier.glb | 1 | 0.08 | 1 | road T-junction, barriers |  |
| road-intersection-line.glb | 1 | 0.02 | 1 | road T-junction, stop line |  |
| road-intersection-path.glb | 1 | 0.02 | 1 | road T-junction, crosswalk |  |
| road-roundabout.glb | 3 | 0.02 | 3 | roundabout, 3x3 tiles |  |
| road-roundabout-barrier.glb | 3 | 0.08 | 3 | roundabout, barriers |  |
| road-side.glb | 1 | 0.02 | 1.31 | road side/shoulder tile | (-0.5, 0, -0.81) / (0.5, 0.02, 0.5) |
| road-side-barrier.glb | 1.31 | 0.08 | 1 | road shoulder, barrier | (-0.81, 0, -0.5) / (0.5, 0.08, 0.5) |
| road-side-entry.glb | 1 | 0.02 | 1.31 | road slip-road entry | (-0.5, 0, -0.81) / (0.5, 0.02, 0.5) |
| road-side-entry-barrier.glb | 1.31 | 0.08 | 1 | slip-road entry, barrier | (-0.81, 0, -0.5) / (0.5, 0.08, 0.5) |
| road-side-exit.glb | 1 | 0.02 | 1.31 | road slip-road exit | (-0.5, 0, -0.81) / (0.5, 0.02, 0.5) |
| road-side-exit-barrier.glb | 1.31 | 0.08 | 1 | slip-road exit, barrier | (-0.81, 0, -0.5) / (0.5, 0.08, 0.5) |
| road-sign-empty.glb | 0.05 | 0.47 | 0.05 | sign post, blank |  |
| road-sign-empty-hanging.glb | 0.09 | 0.47 | 0.29 | hanging sign, blank | (-0.04, 0, -0.25) / (0.04, 0.47, 0.04) |
| road-sign-object-stop.glb | 0.08 | 0.13 | 0.13 | stop sign plate only | (-0.04, -0.06, -0.06) / (0.04, 0.06, 0.06) |
| road-sign-object-street.glb | 0.04 | 0.06 | 0.19 | street-name plate only | (-0.02, -0.03, -0.02) / (0.02, 0.03, 0.17) |
| road-sign-object-warning.glb | 0.08 | 0.13 | 0.13 | warning sign plate only | (-0.04, -0.07, -0.07) / (0.04, 0.07, 0.07) |
| road-sign-stop.glb | 0.08 | 0.49 | 0.14 | stop sign on post |  |
| road-sign-street.glb | 0.2 | 0.47 | 0.2 | street-name sign on post | (-0.17, 0, -0.03) / (0.03, 0.47, 0.17) |
| road-sign-warning.glb | 0.08 | 0.5 | 0.15 | warning sign on post |  |
| road-slant.glb | 1 | 0.27 | 1 | road ramp, low |  |
| road-slant-barrier.glb | 1 | 0.33 | 1 | road ramp, barriers |  |
| road-slant-curve.glb | 2 | 0.52 | 1 | road curved ramp |  |
| road-slant-curve-barrier.glb | 2 | 0.58 | 1 | curved ramp, barriers |  |
| road-slant-flat.glb | 1 | 0.27 | 1 | raised flat road, low |  |
| road-slant-flat-curve.glb | 2 | 0.52 | 1 | raised flat road curve |  |
| road-slant-flat-high.glb | 1 | 0.52 | 1 | raised flat road, high |  |
| road-slant-high.glb | 1 | 0.52 | 1 | road ramp, high |  |
| road-slant-high-barrier.glb | 1 | 0.58 | 1 | road ramp high, barriers |  |
| road-split.glb | 1 | 0.02 | 2 | road splitting 1 to 2 lanes |  |
| road-split-barrier.glb | 1 | 0.08 | 2 | road split, barriers |  |
| road-square.glb | 1 | 0.02 | 1 | plain asphalt square |  |
| road-square-barrier.glb | 1 | 0.08 | 1 | asphalt square, barriers |  |
| road-straight.glb | 1 | 0.02 | 1 | road tile, straight |  |
| road-straight-barrier.glb | 1 | 0.08 | 1 | road straight, barriers |  |
| road-straight-barrier-end.glb | 1 | 0.08 | 1 | road straight, barrier ends |  |
| road-straight-barrier-half.glb | 1 | 0.08 | 0.5 | road straight half, barriers |  |
| road-straight-half.glb | 0.5 | 0.02 | 1 | road straight, half length |  |
| sign-highway.glb | 0.13 | 0.71 | 1 | highway gantry sign |  |
| sign-highway-detailed.glb | 0.13 | 0.82 | 1 | highway gantry, detailed |  |
| sign-highway-wide.glb | 0.13 | 0.71 | 1 | highway gantry sign, wide |  |
| tile-high.glb | 1 | 0.25 | 1 | raised ground tile, high |  |
| tile-low.glb | 1 | 0.02 | 1 | flat ground tile |  |
| tile-slant.glb | 1 | 0.27 | 1 | ground slope tile |  |
| tile-slantHigh.glb | 1 | 0.52 | 1 | ground slope tile, high |  |
| traffic-light.glb | 0.12 | 0.52 | 0.09 | traffic light on pole |  |
| traffic-light-hanging.glb | 0.12 | 0.51 | 0.29 | traffic light, hanging arm | (-0.07, 0, -0.25) / (0.04, 0.51, 0.04) |
| traffic-light-object-hanging.glb | 0.1 | 0.14 | 0.06 | traffic light head, hanging | (-0.06, -0.07, -0.03) / (0.04, 0.07, 0.03) |
| traffic-light-object-horizontal.glb | 0.1 | 0.06 | 0.14 | traffic light head, horizontal | (-0.06, -0.03, -0.07) / (0.04, 0.03, 0.07) |
| traffic-light-object-vertical.glb | 0.1 | 0.14 | 0.06 | traffic light head, vertical | (-0.06, -0.07, -0.03) / (0.04, 0.07, 0.03) |

## Food Kit (curated 37 of 200)

Folder: `assets/models/kenney/food-kit/` - source https://kenney.nl/assets/food-kit - texture: shared external `Textures/colormap.png`

| File | X (m) | Y up (m) | Z (m) | Description | Bounds min / max if off-centre |
|---|---|---|---|---|---|
| apple.glb | 0.2 | 0.19 | 0.2 | apple, red |  |
| bag.glb | 0.22 | 0.6 | 0.41 | paper grocery bag |  |
| barrel.glb | 0.76 | 0.68 | 0.68 | wooden barrel |  |
| beet.glb | 0.1 | 0.27 | 0.1 | beetroot |  |
| bread.glb | 0.44 | 0.04 | 0.37 | bread slice |  |
| cabbage.glb | 0.38 | 0.31 | 0.4 | cabbage head |  |
| cake.glb | 0.64 | 0.27 | 0.64 | cake, whole |  |
| carrot.glb | 0.34 | 0.72 | 0.34 | carrot, large |  |
| carton.glb | 0.23 | 0.59 | 0.23 | milk carton, tall |  |
| carton-small.glb | 0.23 | 0.39 | 0.23 | milk carton, small |  |
| cheese.glb | 0.68 | 0.22 | 0.68 | cheese wheel |  |
| cookie.glb | 0.22 | 0.05 | 0.19 | cookie |  |
| corn.glb | 0.34 | 0.32 | 0.3 | corn cob |  |
| croissant.glb | 0.35 | 0.19 | 0.48 | croissant |  |
| cup-coffee.glb | 0.22 | 0.14 | 0.29 | coffee/cocoa cup |  |
| cup-tea.glb | 0.24 | 0.2 | 0.29 | teacup on saucer |  |
| egg.glb | 0.12 | 0.17 | 0.13 | egg, whole |  |
| egg-half.glb | 0.12 | 0.11 | 0.13 | egg, cracked half |  |
| ginger-bread.glb | 0.26 | 0.03 | 0.24 | gingerbread cookie, flat |  |
| honey.glb | 0.33 | 0.32 | 0.33 | honey jar |  |
| loaf.glb | 0.58 | 0.44 | 0.37 | bread loaf, tin |  |
| loaf-round.glb | 0.77 | 0.29 | 0.51 | bread loaf, round |  |
| meat-cooked.glb | 0.48 | 0.07 | 0.57 | cooked steak |  |
| mincemeat-pie.glb | 0.53 | 0.17 | 0.61 | mince pie |  |
| mug.glb | 0.34 | 0.27 | 0.28 | mug (cocoa) |  |
| mushroom.glb | 0.12 | 0.14 | 0.14 | mushroom |  |
| onion.glb | 0.21 | 0.25 | 0.25 | onion |  |
| pear.glb | 0.2 | 0.27 | 0.2 | pear |  |
| pie.glb | 0.95 | 0.15 | 0.95 | pie, whole, large |  |
| pumpkin.glb | 0.42 | 0.23 | 0.42 | pumpkin, round |  |
| pumpkin-basic.glb | 0.42 | 0.3 | 0.36 | pumpkin, simple |  |
| radish.glb | 0.34 | 0.58 | 0.34 | radish/turnip with leaves |  |
| strawberry.glb | 0.12 | 0.18 | 0.12 | strawberry |  |
| tomato.glb | 0.17 | 0.14 | 0.17 | tomato |  |
| turkey.glb | 0.94 | 0.38 | 0.68 | roast turkey |  |
| watermelon.glb | 0.46 | 0.48 | 0.46 | watermelon |  |
| whole-ham.glb | 0.38 | 0.44 | 0.64 | whole ham joint |  |
