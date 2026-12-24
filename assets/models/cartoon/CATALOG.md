# Cartoon 3D asset catalog (Big Head Ranch)

Generated 2026-11-09 by the asset scout. Every model here is **CC0** (no credit required) **except the 4 in `polypizza-ccby/` (CC-BY 3.0, credit required - see its CREDITS.txt)**, and each was downloaded from the creator's official page (itch.io free tier via the official 'No thanks, just take me to the downloads' flow) or from Poly Pizza with the licence checked per model. No AI-tagged assets (all itch pages state 'No generative AI was used'). Raw zips/originals: `assets/_downloads/cartoon/` (gitignored).

**Sizes** = axis-aligned bounding box at import scale 1.0, in metres, **Godot axes X (width) x Y (up) x Z (depth)**, measured in Blender 5.2 after glTF import (Blender Z-up converted back to Y-up). Pivot: unless the Pivot column says otherwise, the model sits on Y=0 and is roughly centred on X/Z.

**Textures:** KayKit and Tiny Treats GLBs reference ONE shared gradient-atlas PNG per pack via a relative URI (same trick as the Kenney kits) - keep each folder intact. Poly Pizza GLBs embed their texture/materials.

**Contact sheets:** `art_src/renders/cartoon_packs/<pack>.png`; scale comparison vs Kenney and a 1.5 m reference figure: `art_src/renders/cartoon_packs/_scale_lineup_vs_kenney.png`; a mixed snowy-village style check using the recommended picks: `art_src/renders/cartoon_packs/_style_vignette_snowy_village.png`.

## Ranking by cartoon look (roundest/softest first)

| # | Pack | Look vs Kenney | Verdict |
|---|---|---|---|
| 1 | Tiny Treats Homely House + Pretty Park (+ Baked Goods) | Pillowy, fully bevelled, chunky outlines; reads like a toy/cartoon. Much rounder than Kenney. | Best match for "pulled out of a cartoon". Small sets (house, fences, park). |
| 2 | KayKit Forest Nature | Puffy blob canopies, soft-cube bushes, round boulders. Much rounder. | Best trees/bushes/rocks. No snow variants in free tier. |
| 3 | KayKit Holiday Bits | Soft rounded Christmas props, snow-capped lanterns, cute snowmen, toy train. Rounder. | Core Christmas decor set. |
| 4 | KayKit Resource Bits | Rounded logs, barrels, plank stacks. Rounder. | Ranch chore props. |
| 5 | KayKit Medieval Hexagon | Chunky storybook houses/market/tavern/windmill; soft but a bit more angular; medieval flavour. | Village shops & cottages (scale x5). |
| 6 | KayKit City Builder Bits | Bevelled but boxy city blocks; cute rounded cars and hydrant. Slightly rounder than Kenney. | Downtown strip + the cutest cars found. |
| 7 | Kay Lousberg Poly Pizza extras | Dark iron fences/lanterns (Halloween Bits style). | Optional accents. |
| 8 | Quaternius Farm Buildings | Low-poly, sharp edges, realistic proportions, darker colours. About as boxy as Kenney. | Only if you want classic red barns/silos; clashes slightly with KayKit softness. |
| 9 | Quaternius extras (snow subset) | Faceted low-poly; snow pine is spiky. Least round. | Fallback snowy trees; prefer the CC-BY snowy pine below or a snow-cap shader. |
| - | Poly Pizza CC-BY picks (separate, credit required) | Chris Lee snowy pine: smooth teal cone with snow layers - fits Tiny Treats well. Tractor/wagon: chunky Google-Poly toy style, rounder than Kenney. | Best snowy pine + the only cartoon tractor/wagon found. Needs credit lines. |

All of #1-#7 come from the same two artists (Kay & Isa Lousberg) with the same gradient-atlas texturing, so they mix consistently ("has logic").

## Best swaps (our needs -> pick, with suggested uniform scale for a ~1.5 m big-head character)

| Need | Best pick (file, scale) | Alternatives |
|---|---|---|
| Pine trees (snowy if possible) | Snowy: polypizza-ccby `pine_tree_snow_chrislee` x1.0 (baked to 4.5 m teal pine with snow layers, **CC-BY credit**). Plain: kaykit-forest-nature `Tree_4_A/B/C_Color1` x1.0 (tiered rounded pines, 5-11 m); kaykit-medieval-hexagon `tree_single_B` x5 (fat rounded pine, 6 m) | tinytreats-homely-house `tree`, `tree_large` x0.8 (teal cones - same look as the Chris Lee snowy pine); polypizza-ccby `snowy_trees_melchior` x1.0. No rounded **CC0** snowy pine exists in the free tiers - for CC0-only, add snow with a top-facing snow blend in the toon shader (world-normal Y). Faceted fallback: quaternius-extras `pine_tree_snow` x1.5 |
| Round leafy trees | kaykit-forest-nature `Tree_1_A/B/C_Color1` x1.0 (puffy), `Tree_3_*` (umbrella) | tinytreats-pretty-park `tree`, `tree_large` x0.8 |
| Bare winter trees | kaykit-forest-nature `Tree_Bare_1_*`, `Tree_Bare_2_*` x1.0 | quaternius-extras `dead_tree_snow`, `birch_tree_dead_snow` x1.5 |
| Bushes / hedges | kaykit-forest-nature `Bush_1_*` (round), `Bush_3_*` (domes) x1.0 | tinytreats-pretty-park `bush`, `bush_large`, `hedge_*` x0.8 |
| Rocks | kaykit-forest-nature `Rock_3_*` (round boulders), `Rock_2_*` (soft blocks) x1.0 | tinytreats `cobblestones`, `cobble_stones*` (paths); quaternius-extras `rock_snow` x1.5 |
| Houses | tinytreats-homely-house `house` x0.8 (5.2 m cottage) | kaykit-medieval-hexagon `building_home_A_*`, `building_home_B_*` x5 (red/green roofs) |
| Shops / town buildings | kaykit-medieval-hexagon `building_market_*` (stalls), `building_tavern_*`, `building_blacksmith_red`, `building_church_red`, `building_windmill_red`, `building_watermill_red` x5 | kaykit-city-builder-bits `building_A..H(_withoutBase)` x4 (downtown strip); quaternius-extras `market_cart` x2.5; kaykit-holiday-bits `gingerbread_house_decorated` x1.5 (kiosk) |
| Barns / farm | quaternius-farm-buildings `barn`, `small_barn`, `big_barn`, `silo`, `chicken_coop` x0.8 | kaykit-medieval-hexagon `building_grain` x5 (wheat field), `building_well_red` |
| Fences / gates | tinytreats-homely-house `fence_straight(_long)`, `fence_corner`, `fence_post`, `gate_*` x0.8 (rounded pickets ~1 m) | kaykit-medieval-hexagon `fence_wood_straight(_gate)` x3, `fence_stone_straight(_gate)` x5; quaternius `fence`, `fence_2` x0.8; kay `kay_fence`, `kay_iron_fence` x0.7 |
| Street lamps | kaykit-holiday-bits `lantern_decorated` x0.9 (snow cap + holly, 3.5 m) | tinytreats-pretty-park `street_lantern` x0.8; kaykit-city-builder-bits `streetlight` x4; kay `kay_post_lantern`, `kay_hanging_lantern` x0.7; holiday `lantern_mini` |
| Benches | tinytreats-homely-house `bench_A` (rounded sofa bench) x0.8 | tinytreats-pretty-park `bench` (wooden park bench) x0.8; `bench_B`; city `bench` x4 |
| Mailboxes | tinytreats-homely-house `mailbox` x0.6 (+ `letter`, `package`) | - |
| Snowmen / Christmas decor | kaykit-holiday-bits `snowman_A/B` x0.8, `christmas_tree_decorated` x1.0, `wreath`, `candycane_small`, `bell_decorated`, `mistletoe_*`, presents (3 colours x 8 shapes) x0.5-0.6, `snowball_pile`, `gingerbread_*`, `hot_chocolate*` | Toy train set: `train_locomotive`, `train_wagon`, `train_tender_presents_*`, `tracks_*` (x2-3 for a rideable Christmas train) |
| Cars | kaykit-city-builder-bits `car_sedan`, `car_hatchback`, `car_stationwagon`, `car_taxi`, `car_police` x4 (3.3-3.8 m long, rounded toy cars) | quaternius-extras `pickup_truck` x0.75 (more detailed, less round). Tractor: polypizza-ccby `tractor_polygoogle` x1.0 (chunky red, 3.9 m, **CC-BY credit**) + `wagon_polygoogle` x1.0 (hay wagon). |
| Shop / market goods | tinytreats-baked-goods (pies, cakes, bread, cupcake, donut, croissant) x0.35 | kaykit-holiday-bits `cookie`, `gingerbread_man`, `hot_chocolate*`, presents; kaykit-medieval-hexagon `crate_open` (apples), `sack`, `barrel` |
| Town square / misc | tinytreats-pretty-park `fountain` x0.8, `trashcan`, `bird`, `flower_*`; kaykit-medieval-hexagon `cloud_big/small` (sky decor) | kaykit-resource-bits logs/planks/barrels/sacks for ranch chores x1.0; hex `barrel`, `crate_*`, `sack`, `wheelbarrow` x5 |

**Uniform-scale summary:** Tiny Treats 0.8 (Baked Goods 0.35) | KayKit Forest 1.0 | KayKit Holiday 0.9 (snowmen 0.8, presents 0.5) | KayKit Resource 1.0 | KayKit Medieval Hexagon 5 | KayKit City Builder 4 | Kay Poly Pizza extras 0.7 | Quaternius Farm 0.8 | Quaternius extras per item | CC-BY picks 1.0 (scale baked in).

**Licence note:** everything is CC0 except the 4 models in `polypizza-ccby/` (CC-BY 3.0 - must appear on the credits screen, see its CREDITS.txt).

## Pivot gotchas (read before placing)

- **Sunk trunks are intentional:** KayKit forest trees (base Y -0.26..-0.46), Tiny Treats trees (-0.20/-0.30) and lantern (-0.20) have trunks that go below Y=0 so they sit "planted" when placed at ground level. Place at Y=0.
- **Centred on origin (raise by half height if you want them on the ground):** KayKit `Rock_3_*` boulders (meant to sit half-buried), holiday `bell*`, `present_sphere_*`, `wreath`, `snowball`, `candycane_small`, `mistletoe_*`, hex `cloud_*`, resource `Wood_Log_A/B`, `Parts_Cog`, kay `kay_hanging_lantern` (pivot at the top hook: Y -1.31..0.10).
- **Edge/corner pivots for snapping:** Tiny Treats fences/gates/rails pivot at one end post and run along +X or -X (e.g. `fence_straight` X -0.25..1.25, `gate_single` X -2..0) and `fence_corner`/`hedge_corner` pivot at the corner; KayKit hex fences sit on a hex edge (X about -1, run along Z); holiday `tracks_curve`/`tracks_split_*` pivot at a corner of a 2.24 m tile; city `streetlight`/`trafficlight_*` pivot at the pole base with the arm reaching -X.
- **Raised bases:** city `building_*_withoutBase` start at Y=+0.10 (they sit on the 0.10 m sidewalk `base` tile); Tiny Treats `gate_*` and `fence_rails*` start at Y=+0.10/+0.20 (they hang between posts). Tiny Treats `floor_base` and `floor_grass_sliced_base` are ground slabs whose TOP is at Y=0.
- **Off-centre footprints:** Tiny Treats `house` (Z -2.2..4.3, porch steps forward at +Z), `mailbox` (Z -0.17..1.08, box sticks out to +Z), kay `kay_post_lantern`, quaternius `pine_tree_snow`, `market_cart`, holiday `snowball_cannon`.
- **Front direction:** most models face +Z (Godot front) - e.g. the Tiny Treats house door, city building awnings, cars drive along Z.

## Tiny Treats - Homely House set (FREE tier)

- Folder: `assets/models/cartoon/tinytreats-homely-house/` (27 GLB)
- Source: https://tinytreats.itch.io/homely-house
- Author: Isa Lousberg (Tiny Treats)
- License: CC0 1.0 (page: 'Creative Commons Zero v1.0 Universal', 'No generative AI was used'; License.txt in folder)
- Credit line: Not required. Optional: "Tiny Treats by Isa Lousberg (www.isalousberg.com)"
- Suggested scale: 0.8 (house 5.2 m tall, picket fence 1.0 m, bench back 1.1 m). Mailbox reads tall at 0.8 (1.7 m) - use 0.6.
- Textures: `tiny_treats_texture_1.png` (shared gradient atlas, external URI next to the GLBs)
- Contact sheet: `art_src/renders/cartoon_packs/tinytreats-homely-house.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `bench_A.glb` | 2.00 x 1.41 x 1.32 | Rounded cyan sofa bench |  |
| `bench_B.glb` | 2.00 x 0.50 x 1.00 | Cushioned backless bench |  |
| `boots.glb` | 0.95 x 0.59 x 0.71 | Pair of yellow boots |  |
| `cobblestones.glb` | 1.78 x 0.20 x 1.66 | Round stepping stones | base Y=-0.10 |
| `doormat.glb` | 1.20 x 0.10 x 0.70 | Striped doormat |  |
| `fence_corner.glb` | 2.46 x 1.28 x 2.46 | Picket fence corner | X -0.21..2.25, Z -0.21..2.25 |
| `fence_open.glb` | 1.25 x 1.28 x 0.30 | Fence end, open rails | X -1.00..0.25, Z -0.15..0.15 |
| `fence_open_long.glb` | 2.25 x 1.28 x 0.30 | Long fence, open end | X -2.00..0.25, Z -0.15..0.15 |
| `fence_open_wide_long.glb` | 2.25 x 1.28 x 0.30 | Long wide fence, open end | X -2.00..0.25, Z -0.15..0.15 |
| `fence_post.glb` | 0.49 x 1.28 x 0.30 | Rounded fence post |  |
| `fence_rails.glb` | 1.00 x 0.60 x 0.20 | Fence rails only | base Y=0.20; X -1.00..-0.00, Z -0.10..0.10 |
| `fence_rails_long.glb` | 2.00 x 0.60 x 0.20 | Long fence rails only | base Y=0.20; X -2.00..0.00, Z -0.10..0.10 |
| `fence_straight.glb` | 1.49 x 1.28 x 0.30 | Picket fence 1.5 m | X -0.25..1.25, Z -0.15..0.15 |
| `fence_straight_long.glb` | 2.49 x 1.28 x 0.30 | Picket fence 2.5 m |  |
| `fence_wide_long.glb` | 2.49 x 1.28 x 0.30 | Wide-gap fence 2.5 m |  |
| `floor_base.glb` | 10.00 x 0.50 x 8.00 | Grass base tile 10x8 | base Y=-0.50 |
| `foliage_A.glb` | 0.53 x 0.43 x 0.45 | Leafy plant sprout | base Y=-0.07 |
| `foliage_B.glb` | 0.70 x 0.43 x 0.47 | Wide leafy plant | base Y=-0.07 |
| `gate_double_left.glb` | 1.00 x 1.09 x 0.30 | Double gate left leaf | base Y=0.10; X 0.00..1.00, Z -0.10..0.20 |
| `gate_double_right.glb` | 1.00 x 1.09 x 0.30 | Double gate right leaf | base Y=0.10; X -1.00..0.00, Z -0.10..0.20 |
| `gate_single.glb` | 2.00 x 1.09 x 0.30 | Single garden gate | base Y=0.10; X -2.00..0.00, Z -0.10..0.20 |
| `house.glb` | 5.90 x 6.50 x 6.54 | Cute cottage, red roof | X -2.95..2.95, Z -2.22..4.33 |
| `letter.glb` | 0.50 x 0.35 x 0.15 | Envelope letter | base Y=-0.18; X -0.27..0.23, Z -0.11..0.04 |
| `mailbox.glb` | 0.55 x 2.10 x 1.25 | Yellow mailbox on post | X -0.27..0.28, Z -0.17..1.08 |
| `package.glb` | 1.00 x 0.50 x 0.80 | Parcel with string |  |
| `tree.glb` | 2.28 x 3.49 x 2.27 | Teal cone pine | base Y=-0.30 |
| `tree_large.glb` | 2.84 x 4.71 x 2.84 | Tall teal pine | base Y=-0.30 |

## Tiny Treats - Pretty Park set (FREE tier, grass floor slices A-I skipped)

- Folder: `assets/models/cartoon/tinytreats-pretty-park/` (19 GLB)
- Source: https://tinytreats.itch.io/pretty-park
- Author: Isa Lousberg (Tiny Treats)
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "Tiny Treats by Isa Lousberg"
- Suggested scale: 0.8 (same family as Homely House; lantern 3.6 m, tree 2.9-4 m, hedge 1.2 m)
- Textures: `tiny_treats_texture_1.png` + `tiny_treats_grass_texture.png` (external)
- Contact sheet: `art_src/renders/cartoon_packs/tinytreats-pretty-park.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `bench.glb` | 2.00 x 1.41 x 1.32 | Wooden park bench |  |
| `bird.glb` | 0.44 x 0.44 x 0.55 | Round yellow chick |  |
| `bush.glb` | 1.00 x 0.54 x 0.95 | Round bush |  |
| `bush_large.glb` | 1.50 x 0.76 x 1.41 | Large round bush |  |
| `cobble_stones.glb` | 0.97 x 0.15 x 1.00 | Stepping stones cluster | base Y=-0.10 |
| `cobble_stones_large.glb` | 2.02 x 0.15 x 1.83 | Large stepping stones cluster | base Y=-0.10 |
| `floor_grass_sliced_base.glb` | 2.00 x 0.50 x 2.00 | Grass block tile 2x2 | base Y=-0.50 |
| `flower_A.glb` | 0.45 x 0.14 x 0.45 | White flower | base Y=-0.02 |
| `flower_B.glb` | 0.31 x 0.11 x 0.30 | Blue flower | base Y=-0.02 |
| `fountain.glb` | 4.00 x 1.60 x 4.00 | Round stone fountain |  |
| `grass_A.glb` | 0.64 x 0.40 x 0.56 | Grass tuft | base Y=-0.04; X -0.32..0.32, Z -0.37..0.19 |
| `grass_B.glb` | 0.47 x 0.41 x 0.51 | Small grass tuft | base Y=-0.04; X -0.14..0.33, Z -0.35..0.17 |
| `hedge_corner.glb` | 2.75 x 1.50 x 2.75 | Hedge corner | X -0.73..2.02, Z -0.73..2.02 |
| `hedge_straight.glb` | 2.00 x 1.50 x 1.50 | Hedge 2 m |  |
| `hedge_straight_long.glb` | 4.00 x 1.50 x 1.50 | Hedge 4 m |  |
| `street_lantern.glb` | 0.94 x 4.50 x 0.94 | Grey street lantern | base Y=-0.20 |
| `trashcan.glb` | 1.00 x 1.14 x 1.00 | Green park bin |  |
| `tree.glb` | 2.48 x 3.62 x 2.37 | Round leafy tree | base Y=-0.20 |
| `tree_large.glb` | 2.75 x 4.98 x 2.69 | Tall two-tier leafy tree | base Y=-0.20 |

## Tiny Treats - Baked Goods set (FREE tier, curated 12 whole items of 32; slices/cut versions skipped)

- Folder: `assets/models/cartoon/tinytreats-baked-goods/` (12 GLB)
- Source: https://tinytreats.itch.io/baked-goods
- Author: Isa Lousberg (Tiny Treats)
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "Tiny Treats by Isa Lousberg"
- Suggested scale: 0.35 for shop-shelf / market goods (cake 0.43 m wide, pie 0.4 m, bread 0.3 m); 1.0 = giant hero-prop size
- Textures: `tiny_treats_texture_1.png` (external)
- Contact sheet: `art_src/renders/cartoon_packs/tinytreats-baked-goods.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `baguette.glb` | 0.37 x 0.27 x 1.23 | Baguette loaf |  |
| `bread.glb` | 0.46 x 0.52 x 0.84 | Loaf of bread |  |
| `bread_roll.glb` | 0.42 x 0.30 x 0.42 | Round bread roll |  |
| `cake_chocolate.glb` | 1.22 x 0.64 x 1.22 | Chocolate cake, cream dots |  |
| `cake_strawberry.glb` | 1.22 x 0.67 x 1.22 | Pink strawberry cake |  |
| `cinnamon_roll.glb` | 0.42 x 0.25 x 0.39 | Iced cinnamon roll |  |
| `cookie.glb` | 0.49 x 0.16 x 0.49 | Chocolate chip cookie |  |
| `croissant.glb` | 0.74 x 0.31 x 0.39 | Croissant |  |
| `cupcake.glb` | 0.36 x 0.51 x 0.36 | Cupcake with strawberry |  |
| `donut_pink.glb` | 0.42 x 0.20 x 0.42 | Pink sprinkle donut |  |
| `pie_apple.glb` | 1.16 x 0.32 x 1.14 | Apple pie |  |
| `pie_cherry.glb` | 1.16 x 0.32 x 1.14 | Lattice cherry pie |  |

## KayKit - Forest Nature Pack 1.0 (FREE tier, curated 52 of 105)

- Folder: `assets/models/cartoon/kaykit-forest-nature/` (52 GLB)
- Source: https://kaylousberg.itch.io/kaykit-forest
- Author: Kay Lousberg
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "KayKit by Kay Lousberg (www.kaylousberg.com)"
- Suggested scale: 1.0 (trees already 3.5-8 m, bushes 0.3-1.3 m, boulders ~1 m). 0.8 for a cuter, smaller forest.
- Textures: `forest_texture.png` (external). Free tier = 'Color1' palette only; no snow variants.
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-forest-nature.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `Bush_1_A_Color1.glb` | 0.27 x 0.23 x 0.23 | Round puffy bush A |  |
| `Bush_1_B_Color1.glb` | 0.72 x 0.48 x 0.72 | Round puffy bush B |  |
| `Bush_1_C_Color1.glb` | 1.20 x 0.81 x 1.20 | Round puffy bush C |  |
| `Bush_2_A_Color1.glb` | 0.53 x 0.53 x 0.53 | Soft cube bush A |  |
| `Bush_2_B_Color1.glb` | 0.86 x 0.86 x 0.86 | Soft cube bush B |  |
| `Bush_2_C_Color1.glb` | 1.32 x 1.32 x 1.32 | Soft cube bush C |  |
| `Bush_3_A_Color1.glb` | 1.03 x 0.48 x 1.03 | Low dome bush A | base Y=-0.03 |
| `Bush_3_B_Color1.glb` | 1.68 x 0.80 x 1.68 | Low dome bush B |  |
| `Bush_3_C_Color1.glb` | 2.49 x 1.15 x 2.49 | Low dome bush C |  |
| `Bush_4_A_Color1.glb` | 0.58 x 0.43 x 0.58 | Soft pyramid bush A |  |
| `Bush_4_B_Color1.glb` | 0.99 x 0.74 x 0.99 | Soft pyramid bush B |  |
| `Bush_4_C_Color1.glb` | 1.58 x 1.30 x 1.58 | Soft pyramid bush C |  |
| `Grass_1_A_Color1.glb` | 0.34 x 0.56 x 0.15 | Grass/leaf tuft 1A |  |
| `Grass_1_B_Color1.glb` | 0.51 x 0.54 x 0.56 | Grass/leaf tuft 1B | base Y=-0.06 |
| `Grass_2_A_Color1.glb` | 0.15 x 0.92 x 0.25 | Grass/leaf tuft 2A | X -0.08..0.08, Z -0.17..0.08 |
| `Grass_2_B_Color1.glb` | 0.40 x 0.92 x 0.40 | Grass/leaf tuft 2B | X -0.21..0.19, Z -0.27..0.12 |
| `Rock_1_A_Color1.glb` | 0.58 x 0.54 x 0.61 | Stacked chunky rock A |  |
| `Rock_1_B_Color1.glb` | 0.55 x 0.54 x 0.58 | Stacked chunky rock B | X -0.38..0.17, Z -0.31..0.27 |
| `Rock_1_C_Color1.glb` | 0.52 x 0.54 x 0.60 | Stacked chunky rock C |  |
| `Rock_1_D_Color1.glb` | 0.93 x 1.13 x 1.16 | Stacked chunky rock D |  |
| `Rock_1_E_Color1.glb` | 1.00 x 1.13 x 1.08 | Stacked chunky rock E |  |
| `Rock_1_F_Color1.glb` | 1.00 x 1.13 x 0.87 | Stacked chunky rock F |  |
| `Rock_2_A_Color1.glb` | 0.22 x 0.22 x 0.22 | Soft square boulder A |  |
| `Rock_2_B_Color1.glb` | 0.63 x 0.65 x 0.63 | Soft square boulder B |  |
| `Rock_2_C_Color1.glb` | 1.29 x 1.33 x 1.29 | Soft square boulder C |  |
| `Rock_2_D_Color1.glb` | 1.71 x 1.74 x 1.71 | Soft square boulder D |  |
| `Rock_3_A_Color1.glb` | 0.96 x 0.86 x 0.81 | Round boulder A | base Y=-0.47 |
| `Rock_3_B_Color1.glb` | 0.82 x 1.03 x 0.85 | Round boulder B | base Y=-0.53 |
| `Rock_3_C_Color1.glb` | 0.81 x 0.97 x 0.86 | Round boulder C | base Y=-0.52 |
| `Rock_3_D_Color1.glb` | 0.93 x 0.97 x 0.79 | Round boulder D | base Y=-0.51 |
| `Rock_3_E_Color1.glb` | 1.15 x 1.29 x 1.18 | Round boulder E | base Y=-0.59 |
| `Rock_3_F_Color1.glb` | 1.09 x 1.18 x 1.19 | Round boulder F | base Y=-0.59 |
| `Tree_1_A_Color1.glb` | 3.18 x 4.16 x 3.25 | Round puffy leafy tree A | base Y=-0.26 |
| `Tree_1_B_Color1.glb` | 4.01 x 4.93 x 3.44 | Round puffy leafy tree B | base Y=-0.34 |
| `Tree_1_C_Color1.glb` | 6.69 x 7.81 x 5.75 | Round puffy leafy tree C | base Y=-0.39 |
| `Tree_2_A_Color1.glb` | 2.60 x 4.67 x 2.00 | Blocky cartoon leafy tree A | base Y=-0.37 |
| `Tree_2_B_Color1.glb` | 3.70 x 6.04 x 2.10 | Blocky cartoon leafy tree B | base Y=-0.34; X -1.61..2.08, Z -0.72..1.38 |
| `Tree_2_C_Color1.glb` | 4.60 x 6.92 x 3.40 | Blocky cartoon leafy tree C | base Y=-0.39 |
| `Tree_2_D_Color1.glb` | 4.74 x 8.09 x 4.03 | Blocky cartoon leafy tree D | base Y=-0.39 |
| `Tree_2_E_Color1.glb` | 6.05 x 8.79 x 5.68 | Blocky cartoon leafy tree E | base Y=-0.44 |
| `Tree_3_A_Color1.glb` | 3.09 x 3.51 x 3.09 | Umbrella / bonsai tree A | base Y=-0.26 |
| `Tree_3_B_Color1.glb` | 4.13 x 4.35 x 4.13 | Umbrella / bonsai tree B | base Y=-0.34 |
| `Tree_3_C_Color1.glb` | 5.63 x 5.79 x 4.62 | Umbrella / bonsai tree C | base Y=-0.39 |
| `Tree_4_A_Color1.glb` | 2.01 x 5.27 x 2.00 | Tiered rounded pine A | base Y=-0.34 |
| `Tree_4_B_Color1.glb` | 2.57 x 6.94 x 2.27 | Tiered rounded pine B | base Y=-0.38 |
| `Tree_4_C_Color1.glb` | 3.73 x 10.77 x 2.87 | Tiered rounded pine C | base Y=-0.36 |
| `Tree_Bare_1_A_Color1.glb` | 1.13 x 2.86 x 1.03 | Bare winter tree 1A | base Y=-0.26 |
| `Tree_Bare_1_B_Color1.glb` | 1.97 x 3.25 x 1.45 | Bare winter tree 1B | base Y=-0.34; X -0.44..1.52, Z -0.99..0.46 |
| `Tree_Bare_1_C_Color1.glb` | 3.74 x 5.25 x 2.07 | Bare winter tree 1C | base Y=-0.39; X -1.37..2.37, Z -1.40..0.68 |
| `Tree_Bare_2_A_Color1.glb` | 1.20 x 3.84 x 0.60 | Bare winter tree 2A | base Y=-0.36; X -0.69..0.50, Z -0.21..0.39 |
| `Tree_Bare_2_B_Color1.glb` | 1.79 x 5.54 x 0.66 | Bare winter tree 2B | base Y=-0.36 |
| `Tree_Bare_2_C_Color1.glb` | 1.58 x 7.61 x 1.10 | Bare winter tree 2C | base Y=-0.46 |

## KayKit : Holiday Bits 1.0 (FREE tier, curated 60 of 98)

- Folder: `assets/models/cartoon/kaykit-holiday-bits/` (60 GLB)
- Source: https://kaylousberg.itch.io/holiday-bits
- Author: Kay Lousberg
- License: CC0 1.0 (page: 'CC0 Licensed', 'No generative AI was used'; zip has no License.txt - see License.txt note in folder)
- Credit line: Not required. Optional: "KayKit by Kay Lousberg"
- Suggested scale: 0.9 for lanterns/trees/train (lantern 3.5 m, tree 3.6 m); 0.8 for snowmen (1.6-2.2 m); 0.5-0.6 for presents as hand-held pickups.
- Textures: `holiday_bits_texture.png` (external). Dropped: chairs, footstools, stools, carpets, plates, balls, milk, white/yellow presents.
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-holiday-bits.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `bell.glb` | 0.81 x 1.09 x 0.81 | Golden bell ornament | base Y=-0.52 |
| `bell_decorated.glb` | 0.81 x 1.09 x 0.92 | Bell with holly and ribbon | base Y=-0.52 |
| `candycane_small.glb` | 0.32 x 0.58 x 0.12 | Red-white candy cane | base Y=-0.35 |
| `christmas_tree.glb` | 2.41 x 4.03 x 2.33 | Christmas tree with lights, star |  |
| `christmas_tree_base.glb` | 0.90 x 0.50 x 0.90 | Red pot / tree stand |  |
| `christmas_tree_decorated.glb` | 2.92 x 4.23 x 2.92 | Decorated tree with presents base |  |
| `christmas_tree_withoutLights.glb` | 2.41 x 4.03 x 2.32 | Christmas tree, baubles, no lights |  |
| `cookie.glb` | 0.51 x 0.15 x 0.54 | Chocolate chip cookie |  |
| `gingerbread_house.glb` | 1.15 x 1.44 x 1.11 | Gingerbread house, candy canes |  |
| `gingerbread_house_decorated.glb` | 1.56 x 1.65 x 1.56 | Gingerbread house on iced plate |  |
| `gingerbread_man.glb` | 0.56 x 0.11 x 0.73 | Gingerbread man cookie |  |
| `hot_chocolate.glb` | 0.62 x 0.43 x 0.45 | Mug of cocoa, marshmallows |  |
| `hot_chocolate_decorated.glb` | 0.68 x 0.58 x 0.50 | Cocoa mug with candy cane |  |
| `lantern.glb` | 0.99 x 3.94 x 0.91 | Black street lantern post |  |
| `lantern_decorated.glb` | 0.99 x 3.99 x 0.91 | Street lantern, holly, snow cap |  |
| `lantern_mini.glb` | 0.16 x 0.64 x 0.16 | Small snowy lantern |  |
| `mistletoe_A.glb` | 0.73 x 0.69 x 0.23 | Holly / mistletoe sprig A | base Y=-0.56; X -0.37..0.37, Z -0.00..0.23 |
| `mistletoe_B.glb` | 0.99 x 0.15 x 0.94 | Flat holly sprig B |  |
| `present_A_blue.glb` | 0.56 x 0.66 x 0.56 | Gift box (cube), blue |  |
| `present_A_green.glb` | 0.56 x 0.66 x 0.56 | Gift box (cube), green |  |
| `present_A_red.glb` | 0.56 x 0.66 x 0.56 | Gift box (cube), red |  |
| `present_B_blue.glb` | 0.52 x 1.06 x 0.50 | Gift box (tall), blue |  |
| `present_B_green.glb` | 0.52 x 1.06 x 0.50 | Gift box (tall), green |  |
| `present_B_red.glb` | 0.52 x 1.06 x 0.50 | Gift box (tall), red |  |
| `present_C_blue.glb` | 0.76 x 0.46 x 0.56 | Gift box (flat), blue |  |
| `present_C_green.glb` | 0.76 x 0.46 x 0.56 | Gift box (flat), green |  |
| `present_C_red.glb` | 0.76 x 0.46 x 0.56 | Gift box (flat), red |  |
| `present_D_blue.glb` | 0.96 x 1.06 x 0.96 | Gift box (big cube), blue |  |
| `present_D_green.glb` | 0.96 x 1.06 x 0.96 | Gift box (big cube), green |  |
| `present_D_red.glb` | 0.96 x 1.06 x 0.96 | Gift box (big cube), red |  |
| `present_E_blue.glb` | 1.36 x 0.46 x 0.56 | Gift box (long flat), blue |  |
| `present_E_green.glb` | 1.36 x 0.46 x 0.56 | Gift box (long flat), green |  |
| `present_E_red.glb` | 1.36 x 0.46 x 0.56 | Gift box (long flat), red |  |
| `present_F_blue.glb` | 2.16 x 0.46 x 0.96 | Gift box (very long flat), blue |  |
| `present_F_green.glb` | 2.16 x 0.46 x 0.96 | Gift box (very long flat), green |  |
| `present_F_red.glb` | 2.16 x 0.46 x 0.96 | Gift box (very long flat), red |  |
| `present_sphere_A_blue.glb` | 0.56 x 0.75 x 0.56 | Round gift ball A, blue | base Y=-0.31 |
| `present_sphere_A_green.glb` | 0.56 x 0.75 x 0.56 | Round gift ball A, green | base Y=-0.31 |
| `present_sphere_A_red.glb` | 0.56 x 0.75 x 0.56 | Round gift ball A, red | base Y=-0.31 |
| `present_sphere_B_blue.glb` | 0.79 x 1.00 x 0.79 | Round gift ball B, blue | base Y=-0.44 |
| `present_sphere_B_green.glb` | 0.79 x 1.00 x 0.79 | Round gift ball B, green | base Y=-0.44 |
| `present_sphere_B_red.glb` | 0.79 x 1.00 x 0.79 | Round gift ball B, red | base Y=-0.44 |
| `snowball.glb` | 0.28 x 0.30 x 0.30 | Single snowball | base Y=-0.15 |
| `snowball_cannon.glb` | 0.60 x 0.71 x 0.95 | Snowball cannon (toy) | base Y=-0.24; X -0.22..0.38, Z -0.17..0.78 |
| `snowball_pile.glb` | 1.19 x 0.90 x 1.05 | Pyramid pile of snowballs |  |
| `snowman_A.glb` | 2.17 x 2.05 x 1.37 | Snowman with stick arms |  |
| `snowman_B.glb` | 2.17 x 2.70 x 1.37 | Snowman, top hat, scarf |  |
| `tracks_crossing.glb` | 2.00 x 0.05 x 2.00 | Toy train track crossing |  |
| `tracks_curve.glb` | 2.24 x 0.05 x 2.24 | Train track curve | X -0.00..2.24, Z 0.00..2.24 |
| `tracks_split_left.glb` | 2.62 x 0.57 x 2.24 | Train track switch left | X -2.62..0.00, Z -0.00..2.24 |
| `tracks_split_right.glb` | 2.62 x 0.57 x 2.24 | Train track switch right | X -0.00..2.62, Z -0.00..2.24 |
| `tracks_straight.glb` | 0.50 x 0.05 x 1.00 | Train track straight 1 m |  |
| `tracks_straight_station.glb` | 0.50 x 0.05 x 3.00 | Train track station section |  |
| `train_locomotive.glb` | 0.43 x 0.65 x 0.86 | Toy steam locomotive |  |
| `train_tender_coal.glb` | 0.45 x 0.53 x 0.64 | Coal tender wagon |  |
| `train_tender_empty.glb` | 0.45 x 0.48 x 0.64 | Empty tender wagon |  |
| `train_tender_presents_A.glb` | 0.45 x 0.71 x 0.64 | Wagon loaded with presents A |  |
| `train_tender_presents_B.glb` | 0.45 x 0.71 x 0.64 | Wagon loaded with presents B |  |
| `train_wagon.glb` | 0.43 x 0.55 x 0.98 | Passenger wagon |  |
| `wreath.glb` | 1.31 x 1.34 x 0.50 | Christmas wreath, candy canes | base Y=-0.65 |

## KayKit - Medieval Hexagon Pack 1.0 (FREE tier, curated 44 of 200+; no hex tiles)

- Folder: `assets/models/cartoon/kaykit-medieval-hexagon/` (44 GLB)
- Source: https://kaylousberg.itch.io/kaykit-medieval-hexagon
- Author: Kay Lousberg
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "KayKit by Kay Lousberg"
- Suggested scale: 5 (miniature board-game scale: cottage 4.7 m tall, market 9 m wide, barrel 1.05 m, pine 6 m). Palisade fence is 2.75 m at 5 - use 3.
- Textures: `hexagons_medieval.png` (external)
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-medieval-hexagon.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `barrel.glb` | 0.20 x 0.21 x 0.20 | Wooden barrel |  |
| `bucket_water.glb` | 0.14 x 0.10 x 0.14 | Bucket of water |  |
| `building_blacksmith_red.glb` | 1.29 x 0.98 x 1.25 | Blacksmith, forge chimney |  |
| `building_church_red.glb` | 1.03 x 1.65 x 1.16 | Small church with steeple |  |
| `building_grain.glb` | 1.87 x 0.39 x 2.09 | Wheat field patch |  |
| `building_home_A_green.glb` | 0.79 x 0.93 x 0.85 | Timber cottage, green roof |  |
| `building_home_A_red.glb` | 0.79 x 0.93 x 0.85 | Timber cottage, red roof |  |
| `building_home_B_green.glb` | 0.88 x 1.28 x 1.10 | Two-storey house, green roof |  |
| `building_home_B_red.glb` | 0.88 x 1.28 x 1.10 | Two-storey house, red roof |  |
| `building_lumbermill_red.glb` | 1.37 x 1.71 x 1.19 | Lumber mill with saw |  |
| `building_market_green.glb` | 1.80 x 0.98 x 1.32 | Market stalls, green awnings |  |
| `building_market_red.glb` | 1.80 x 0.98 x 1.32 | Market stalls, red awnings |  |
| `building_tavern_green.glb` | 1.17 x 1.40 x 1.33 | Tavern with barrel, green |  |
| `building_tavern_red.glb` | 1.17 x 1.40 x 1.33 | Tavern with barrel, red |  |
| `building_watermill_red.glb` | 1.05 x 1.57 x 1.24 | Watermill with wheel | base Y=-0.35; X -0.53..0.53, Z -0.37..0.87 |
| `building_well_red.glb` | 0.65 x 0.83 x 0.75 | Roofed water well |  |
| `building_windmill_red.glb` | 1.13 x 1.46 x 0.82 | Windmill, red roof |  |
| `cloud_big.glb` | 3.61 x 1.95 x 2.24 | Big puffy cloud | base Y=-0.88 |
| `cloud_small.glb` | 2.34 x 1.84 x 1.79 | Small puffy cloud | base Y=-0.91 |
| `crate_A_big.glb` | 0.21 x 0.21 x 0.21 | Wooden crate |  |
| `crate_A_small.glb` | 0.14 x 0.14 x 0.14 | Small wooden crate |  |
| `crate_open.glb` | 0.33 x 0.21 x 0.20 | Open crate of apples | X -0.10..0.23, Z -0.10..0.10 |
| `fence_stone_straight.glb` | 0.20 x 0.27 x 1.16 | Low stone wall | base Y=-0.05; X -1.10..-0.90, Z -0.58..0.58 |
| `fence_stone_straight_gate.glb` | 0.20 x 0.30 x 1.16 | Stone wall with gate | base Y=-0.05; X -1.10..-0.90, Z -0.58..0.58 |
| `fence_wood_straight.glb` | 0.10 x 0.55 x 1.16 | Pointed palisade fence | base Y=-0.05; X -1.05..-0.95, Z -0.58..0.58 |
| `fence_wood_straight_gate.glb` | 0.14 x 0.65 x 1.16 | Palisade fence with gate | base Y=-0.05; X -1.07..-0.93, Z -0.58..0.58 |
| `hill_single_A.glb` | 1.11 x 0.31 x 0.81 | Small grassy hill |  |
| `pallet.glb` | 0.30 x 0.08 x 0.30 | Wooden pallet |  |
| `resource_lumber.glb` | 0.69 x 0.21 x 0.33 | Stack of lumber |  |
| `resource_stone.glb` | 0.42 x 0.28 x 0.36 | Stack of stone blocks |  |
| `rock_single_A.glb` | 0.30 x 0.07 x 0.28 | Small grey rock A |  |
| `rock_single_B.glb` | 0.29 x 0.14 x 0.25 | Small grey rock B |  |
| `rock_single_C.glb` | 0.34 x 0.20 x 0.34 | Small grey rock C |  |
| `rock_single_D.glb` | 0.29 x 0.16 x 0.25 | Small grey rock D |  |
| `rock_single_E.glb` | 0.49 x 0.20 x 0.35 | Small grey rock E |  |
| `sack.glb` | 0.11 x 0.07 x 0.16 | Grain sack |  |
| `tent.glb` | 0.52 x 0.52 x 0.52 | Market canopy tent |  |
| `tree_single_A.glb` | 0.57 x 1.20 x 0.55 | Cone pine tree | base Y=-0.10 |
| `tree_single_B.glb` | 0.69 x 1.21 x 0.72 | Rounded tiered pine | base Y=-0.10 |
| `trees_A_medium.glb` | 1.75 x 1.29 x 1.81 | Cluster of cone pines |  |
| `trees_A_small.glb` | 1.43 x 1.11 x 1.44 | Small cone pine cluster |  |
| `trees_B_medium.glb` | 1.86 x 1.17 x 1.83 | Cluster of rounded pines |  |
| `trees_B_small.glb` | 1.33 x 0.92 x 1.14 | Small rounded pine cluster |  |
| `wheelbarrow.glb` | 0.24 x 0.19 x 0.51 | Wooden wheelbarrow |  |

## KayKit : City Builder Bits 1.0 (FREE tier, 37 of 41; litter/boxes dropped)

- Folder: `assets/models/cartoon/kaykit-city-builder-bits/` (37 GLB)
- Source: https://kaylousberg.itch.io/city-builder-bits
- Author: Kay Lousberg
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "KayKit by Kay Lousberg"
- Suggested scale: 4 (2 m tiles -> 8 m road tiles, building 6.6-12 m, car 3.8 m long, streetlight 3.8 m, hydrant 0.9 m)
- Textures: `citybits_texture.png` (external)
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-city-builder-bits.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `base.glb` | 2.00 x 0.10 x 2.00 | Sidewalk base tile 2x2 |  |
| `bench.glb` | 0.40 x 0.10 x 0.15 | Simple park bench |  |
| `building_A.glb` | 2.00 x 1.65 x 2.00 | City block building A on sidewalk |  |
| `building_A_withoutBase.glb` | 1.21 x 1.55 x 1.45 | City block building A (no sidewalk) | base Y=0.10 |
| `building_B.glb` | 2.00 x 1.65 x 2.00 | City block building B on sidewalk |  |
| `building_B_withoutBase.glb` | 1.61 x 1.55 x 1.30 | City block building B (no sidewalk) | base Y=0.10 |
| `building_C.glb` | 2.00 x 2.98 x 2.00 | City block building C on sidewalk |  |
| `building_C_withoutBase.glb` | 1.21 x 2.25 x 1.30 | City block building C (no sidewalk) | base Y=0.10 |
| `building_D.glb` | 2.00 x 2.97 x 2.02 | City block building D on sidewalk |  |
| `building_D_withoutBase.glb` | 1.61 x 2.25 x 1.30 | City block building D (no sidewalk) | base Y=0.10 |
| `building_E.glb` | 2.01 x 2.35 x 2.00 | City block building E on sidewalk |  |
| `building_E_withoutBase.glb` | 2.01 x 2.25 x 1.45 | City block building E (no sidewalk) | base Y=0.10 |
| `building_F.glb` | 2.01 x 2.35 x 2.00 | City block building F on sidewalk |  |
| `building_F_withoutBase.glb` | 2.01 x 2.25 x 1.30 | City block building F (no sidewalk) | base Y=0.10 |
| `building_G.glb` | 2.01 x 2.98 x 2.00 | City block building G on sidewalk |  |
| `building_G_withoutBase.glb` | 2.01 x 2.25 x 1.45 | City block building G (no sidewalk) | base Y=0.10 |
| `building_H.glb` | 2.01 x 3.05 x 2.00 | City block building H on sidewalk |  |
| `building_H_withoutBase.glb` | 2.01 x 2.95 x 1.30 | City block building H (no sidewalk) | base Y=0.10 |
| `bush.glb` | 0.19 x 0.38 x 0.20 | Potted cone bush |  |
| `car_hatchback.glb` | 0.42 x 0.37 x 0.81 | Red hatchback car | base Y=-0.06 |
| `car_police.glb` | 0.42 x 0.41 x 0.94 | Police car, siren | base Y=-0.06 |
| `car_sedan.glb` | 0.42 x 0.37 x 0.94 | Blue sedan car | base Y=-0.06 |
| `car_stationwagon.glb` | 0.42 x 0.37 x 0.94 | Green station wagon | base Y=-0.06 |
| `car_taxi.glb` | 0.42 x 0.43 x 0.94 | Yellow taxi | base Y=-0.06 |
| `dumpster.glb` | 0.57 x 0.32 x 0.35 | Green dumpster |  |
| `firehydrant.glb` | 0.14 x 0.23 x 0.13 | Chunky red fire hydrant |  |
| `road_corner.glb` | 2.00 x 0.10 x 2.00 | Road tile, sharp corner |  |
| `road_corner_curved.glb` | 2.00 x 0.10 x 2.00 | Road tile, curved corner |  |
| `road_junction.glb` | 2.00 x 0.10 x 2.00 | Road tile, 4-way junction |  |
| `road_straight.glb` | 2.00 x 0.10 x 2.00 | Road tile, straight |  |
| `road_straight_crossing.glb` | 2.00 x 0.10 x 2.00 | Road tile, zebra crossing |  |
| `road_tsplit.glb` | 2.00 x 0.10 x 2.00 | Road tile, T-junction |  |
| `streetlight.glb` | 0.27 x 0.96 x 0.07 | Curved street light | X -0.24..0.03, Z -0.04..0.04 |
| `trafficlight_A.glb` | 0.17 x 0.73 x 0.15 | Traffic light pole | X -0.14..0.04, Z -0.04..0.11 |
| `trafficlight_B.glb` | 0.28 x 0.96 x 0.15 | Traffic light with lamp | X -0.24..0.04, Z -0.04..0.11 |
| `trafficlight_C.glb` | 0.80 x 0.97 x 0.27 | Overhanging traffic light | X -0.76..0.03, Z -0.14..0.14 |
| `watertower.glb` | 0.50 x 0.67 x 0.50 | Rooftop water tower |  |

## KayKit : Resource Bits 1.0 (FREE tier, curated 20 of 75)

- Folder: `assets/models/cartoon/kaykit-resource-bits/` (20 GLB)
- Source: https://kaylousberg.itch.io/resource-bits
- Author: Kay Lousberg
- License: CC0 1.0 (page + License.txt; 'No generative AI was used')
- Credit line: Not required. Optional: "KayKit by Kay Lousberg"
- Suggested scale: 1.0 (barrel 1 m, log 1.35 m, plank stack 1.2 m)
- Textures: `resource_bits_texture.png` (external)
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-resource-bits.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `Fuel_A_Barrel.glb` | 0.75 x 1.01 x 0.75 | Red fuel barrel |  |
| `Fuel_A_Barrels.glb` | 1.51 x 1.01 x 1.51 | Strapped barrel bundle |  |
| `Fuel_A_Jerrycan.glb` | 0.40 x 0.78 x 0.72 | Red jerrycan |  |
| `Gold_Bars_Stack_Small.glb` | 0.80 x 0.75 x 0.80 | Small gold bar stack |  |
| `Gold_Nuggets.glb` | 0.93 x 0.47 x 0.85 | Gold nuggets pile | base Y=-0.03 |
| `Pallet_Wood.glb` | 1.55 x 0.30 x 1.50 | Wooden pallet |  |
| `Pallet_Wood_Covered_A.glb` | 1.72 x 0.30 x 1.72 | Pallet with tarp |  |
| `Parts_Cog.glb` | 0.37 x 0.40 x 0.15 | Metal cog | base Y=-0.20 |
| `Parts_Pile_Small.glb` | 1.16 x 0.33 x 0.99 | Pile of cogs/parts |  |
| `Stone_Bricks_Stack_Small.glb` | 1.04 x 0.63 x 0.82 | Strapped stone bricks |  |
| `Stone_Chunks_Large.glb` | 1.50 x 1.08 x 1.35 | Large rubble pile |  |
| `Stone_Chunks_Small.glb` | 1.12 x 0.58 x 0.79 | Small rubble pile |  |
| `Textiles_Stack_Large_Colored.glb` | 1.64 x 0.96 x 1.67 | Colourful fabric bolts stack | base Y=-0.04 |
| `Textiles_Stack_Small.glb` | 1.66 x 0.93 x 1.58 | Small fabric stack | base Y=-0.04 |
| `Wood_Log_A.glb` | 0.72 x 0.73 x 1.35 | Log with leaf sprout | base Y=-0.28 |
| `Wood_Log_B.glb` | 0.55 x 0.55 x 1.35 | Plain wooden log | base Y=-0.28 |
| `Wood_Log_Stack.glb` | 1.68 x 1.50 x 1.50 | Stacked firewood logs |  |
| `Wood_Plank_A.glb` | 0.40 x 0.15 x 1.50 | Single plank |  |
| `Wood_Planks_Stack_Large.glb` | 1.67 x 1.22 x 1.61 | Large strapped plank stack |  |
| `Wood_Planks_Stack_Small.glb` | 0.85 x 0.32 x 1.60 | Small strapped plank stack |  |

## Kay Lousberg uploads on Poly Pizza (4 models, KayKit Halloween-style)

- Folder: `assets/models/cartoon/kaykit-polypizza-extras/` (4 GLB)
- Source: per model: https://poly.pizza/m/ZSQ65S4lEu (post lantern), /m/3jzk3YShv1 (hanging lantern), /m/aE3GIx8jIH (fence), /m/MDROOJeCSQ (iron fence)
- Author: Kay Lousberg
- License: CC0 1.0 (Poly Pizza licence field per model; see SOURCES_polypizza.json)
- Credit line: Not required
- Suggested scale: 0.7 (post lantern 2.3 m, iron fence 1.4 m)
- Textures: embedded in each GLB (Godot extracts `*_halloweenbits_texture.png` next to them)
- Contact sheet: `art_src/renders/cartoon_packs/kaykit-polypizza-extras.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `kay_fence.glb` | 4.00 x 2.20 x 0.50 | Iron fence, stone pillars |  |
| `kay_hanging_lantern.glb` | 0.64 x 1.41 x 0.64 | Hanging iron lantern | base Y=-1.31 |
| `kay_iron_fence.glb` | 4.00 x 2.00 x 0.17 | Spiked iron railing |  |
| `kay_post_lantern.glb` | 0.64 x 3.30 x 1.57 | Wooden post, hanging lantern | X -0.32..0.32, Z -0.22..1.35 |

## Quaternius - Farm Buildings (13, via Poly Pizza; windmill_small is a different Quaternius 'Windmill')

- Folder: `assets/models/cartoon/quaternius-farm-buildings/` (13 GLB)
- Source: https://poly.pizza/bundle/Farm-Buildings-Bundle-ppbnhEfNEt (pack page https://quaternius.com/packs/farmbuildings.html; its Google Drive returned 'Quota exceeded'). Per-model pages in SOURCES_polypizza.json
- Author: Quaternius
- License: CC0 1.0 (quaternius.com pack page + Poly Pizza licence field per model)
- Credit line: Not required. Optional: "Quaternius (quaternius.com)"
- Suggested scale: 0.8 (barn 4.8 m tall, silo 7.3 m, fence 0.94 m). Well is small (1.25 m) - use 1.2.
- Textures: untextured flat colours (embedded materials); water_tower embeds an atlas
- Contact sheet: `art_src/renders/cartoon_packs/quaternius-farm-buildings.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `barn.glb` | 7.73 x 6.01 x 8.22 | Red barn, gambrel roof |  |
| `big_barn.glb` | 7.73 x 7.89 x 8.22 | Two-storey red barn |  |
| `chicken_coop.glb` | 2.41 x 1.85 x 2.15 | Small red chicken coop |  |
| `fence.glb` | 5.89 x 1.17 x 0.17 | Picket fence 6 m |  |
| `fence_2.glb` | 5.89 x 1.10 x 0.17 | Rail fence 6 m |  |
| `open_barn.glb` | 5.74 x 4.74 x 6.18 | Open-sided barn shed |  |
| `silo.glb` | 3.67 x 9.07 x 3.51 | Tall red silo |  |
| `silo_house.glb` | 5.34 x 9.07 x 3.51 | Silo with lean-to |  |
| `small_barn.glb` | 6.08 x 4.96 x 6.27 | Small red barn |  |
| `tower_windmill.glb` | 7.92 x 11.41 x 4.99 | Stone Dutch windmill |  |
| `water_tower.glb` | 2.65 x 9.38 x 2.71 | Lattice water tower |  |
| `well.glb` | 0.67 x 1.25 x 1.00 | Stone well, wooden roof | base Y=-0.25 |
| `windmill_small.glb` | 1.34 x 1.61 x 0.94 | Small wooden windmill |  |

## Quaternius - extras via Poly Pizza (Ultimate Nature snow subset, Pickup Truck, Cart)

- Folder: `assets/models/cartoon/quaternius-extras/` (8 GLB)
- Source: per model, see SOURCES_polypizza.json (e.g. https://poly.pizza/m/17vQv2X5rh Pine Tree with Snow, /m/qn4grQgHm8 Pickup Truck, /m/l7bDe7ak6j Cart)
- Author: Quaternius
- License: CC0 1.0 (Poly Pizza licence field per model)
- Credit line: Not required. Optional: "Quaternius"
- Suggested scale: per item: snowy trees 1.5, rock/bush 1.5, pickup 0.75 (3.9 m long), cart 2.5 (stall 2 m tall)
- Textures: flat colours; pickup embeds an atlas
- Contact sheet: `art_src/renders/cartoon_packs/quaternius-extras.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `birch_tree_dead_snow.glb` | 0.50 x 2.69 x 2.60 | Bare snowy birch |  |
| `birch_tree_snow.glb` | 1.19 x 5.06 x 1.93 | Snowy birch tree |  |
| `bush_snow.glb` | 1.36 x 1.16 x 1.36 | Bush with snow bands | base Y=-0.07 |
| `dead_tree_snow.glb` | 0.64 x 3.00 x 0.81 | Bare snowy dead tree | X -0.53..0.11, Z -0.32..0.49 |
| `market_cart.glb` | 0.46 x 0.80 x 0.93 | Market cart with awning | X -0.23..0.23, Z -0.32..0.60 |
| `pickup_truck.glb` | 2.31 x 1.85 x 5.18 | Blue classic pickup truck |  |
| `pine_tree_snow.glb` | 1.25 x 3.34 x 1.39 | Snowy low-poly pine | X -0.73..0.53, Z -0.95..0.44 |
| `rock_snow.glb` | 0.61 x 0.72 x 0.65 | Snow-capped rock | base Y=-0.14 |

## Poly Pizza CC-BY 3.0 picks (snowy pines, tractor, wagon) - CREDIT REQUIRED

- Folder: `assets/models/cartoon/polypizza-ccby/` (4 GLB)
- Source: https://poly.pizza/m/3pWKPFASEn- (Pine Tree with Snow), https://poly.pizza/m/4yANmlVa-5p (Snowy Trees), https://poly.pizza/m/eiXGnD1wN5q (Tractor), https://poly.pizza/m/9J0ma6qneqK (Wagon)
- Author: Chris Lee; Daniel Melchior; Poly by Google
- License: **CC-BY 3.0** (Poly Pizza licence field per model; no AI tags)
- Credit line: **Required** - exact lines in `polypizza-ccby/CREDITS.txt`, e.g. "Pine Tree with Snow by Chris Lee [CC-BY 3.0] (https://creativecommons.org/licenses/by/3.0/) via Poly Pizza (https://poly.pizza/m/3pWKPFASEn-)". Tractor and wagon were rescaled (noted in CREDITS.txt).
- Suggested scale: 1.0 for all four - scales are already baked in (snowy pines x6 -> Chris Lee pine 4.5 m, matches the Tiny Treats teal pines; tractor 3.9 m long; wagon 3.4 m), bases moved to Y=0
- Textures: embedded / flat colours
- Contact sheet: `art_src/renders/cartoon_packs/polypizza-ccby.png`

| File | Size X x Y x Z (m) | Description | Pivot note |
|---|---|---|---|
| `pine_tree_snow_chrislee.glb` | 2.46 x 4.53 x 2.46 | Teal pine, layered snow |  |
| `snowy_trees_melchior.glb` | 2.28 x 3.84 x 4.74 | Two snow-covered cone pines |  |
| `tractor_polygoogle.glb` | 2.34 x 2.15 x 3.87 | Chunky red farm tractor |  |
| `wagon_polygoogle.glb` | 2.10 x 2.42 x 3.39 | Wooden farm wagon, handle | X 0.60..2.70, Z 8.19..11.58 |

## Not taken / manual follow-ups

- **Quaternius Ultimate Nature Pack** (150 models incl. snowy pines, snowy rocks/bushes/logs; CC0) - https://quaternius.com/packs/ultimatenature.html -> Google Drive folder https://drive.google.com/drive/folders/1-Kl0L_Jg8awbh0S5T-z3zxh4mVlnxTpa . Every file returned "Google Drive - Quota exceeded" on 2026-11-09, so only the 6 snowy models mirrored on Poly Pizza were taken. FBX/OBJ/Blend only (no glTF) - convert with `fbx2glb.py`-style Blender script. Style is faceted low-poly (less round than KayKit), so this is optional.
- **Quaternius Ultimate Stylized Nature / Stylized Nature MegaKit** - textured/painterly, alpha-card leaves; does not match the flat-gradient cartoon look. Skipped on purpose.
- **Quaternius Cars pack** - realistic proportions, not cartoony. Skipped.
- **KayKit 'Extra' / 'Source' tiers and Tiny Treats 'Source'** are paid (name-your-price minimums) - not taken. Only the free CC0 tiers are here.
- Other free CC0 Tiny Treats sets that fit if needed later: Pleasant Picnic, Fun Playground, Bakery Interior (https://tinytreats.itch.io/).
- KayKit Furniture Bits / Restaurant Bits (interiors, CC0, https://kaylousberg.itch.io/) - not needed for the outdoor world; grab later for shop interiors.

Total models: 300.
