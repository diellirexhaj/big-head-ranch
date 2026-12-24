# Art and UI audit (art seat, 2026-11-11, quick pass)

What a player looks at, judged the way a player would. Worst first. Done fast, not polished.

## Read this first: what the pictures are, and what is missing
- The PC was full while this audit ran (the first import of this seat took 57 minutes, and three more imports
  of other seats were running after it, so the "4 or more copies: wait" rule never let the game start before
  the deadline). **No picture in this audit comes from the running game.**
- The model sheets below are plain Blender renders of the real model files (`tools/art_audit_blender.py`,
  Workbench studio light). Shapes, proportions, joints and colours are true; the light is NOT the game's light
  and the painted look is not on them.
- Menus, icons, map screen, signs, building fronts and car interiors are judged **from the code that draws
  them**, not from pictures. Each such finding says so. They must be confirmed with pictures.
- The in-game tour is written and waiting, but **it has never been run** (not even loaded once):
  `tools/art_audit_run.sh` (one copy of the game at a time) shoots everything and builds the sheets
  `shots/full/art_models_*.png`, `art_lineup_*.png`, `art_icons_raw.png`, `art_fronts_*.png`, `art_cars_*.png`,
  `art_ui_1600_*.png`, `art_ui_1280_*.png`, `art_ui_hud_*.png`, `art_ui_map_*.png`, `art_extra_*.png`.
  The tour files are loaded by path (`scripts/ext/ext.gd` -> `scripts/ext/art_ext.gd` -> `scripts/ext/art/`), so a
  fault in them can only stop `--shot ext_art...`, never the game.

## Pictures made (all in `shots/full/`)
| File | What it shows |
|---|---|
| `art_blender_lineup_a_side.png`, `art_blender_lineup_a_34.png` | Same scale, in a row: farmer, pack cow, OUR cow, OUR goat, pack deer, OUR sheep, pack donkey |
| `art_blender_lineup_b_side.png`, `art_blender_lineup_b_34.png` | Same scale: pack alpaca, OUR pig, pack shiba, OUR turkey, chicken, duck, kid goat, calf |
| `art_blender_our_animals.png` | Our 15 animal models, each alone (8 grown incl. the bear, 7 babies) |
| `art_blender_pack_animals.png` | The 12 Quaternius animals they must match |
| `art_blender_our_items.png` | Our hand tools, food, fish, junk, shop products (32) |
| `art_blender_our_props.png` | Our ranch props (16) |
| `art_blender_our_crops.png` | Our crops in all stages, crop items, soil (33) |
| `art_blender_our_vehicles.png` | Our trucks and special vehicles (8) and car add-on kits (13) |
| `art_blender_pack_samples_1.png`, `_2.png` | 73 pack models for comparison (Quaternius farm buildings, KayKit, Tiny Treats, Kenney) |
| `art_icons_code_redraw.png` | Today's 8 item doodles (and the empty-hands one) redrawn with Pillow from the drawing code in `scripts/ui_icons.gd`: enlarged and at the real sizes 34 / 30 / 28 / 22 px. Not a screenshot; which items use which doodle is read from the code |
| `art_models_blender/*.png` | The 202 single pictures the sheets are made of |
Older pictures in the repo that show the same thing: `art_src/renders/farm/v2_animals_side.png`,
`v2_ingame_animals.png` (our animals in the game's look).

## Ranked findings, worst first

1. **Our farm animals are balloon toys standing next to real-looking pack animals.**
   `art_blender_lineup_a_side.png`, `art_blender_lineup_b_34.png`, `art_blender_our_animals.png`.
   The body is one smooth sausage: no chest, no belly line, no shoulder, no hip. The four legs are the same
   short tube with a dark puck for a hoof: no knee, no hock, nothing bends. The head is as big as the body and
   sits on a stub. The pack cow beside them has a spine line, a deep chest, long jointed legs and flat facets.
   In the game the grown cow IS the pack cow, so one pen holds two different art styles.
2. **The goat is the worst of them** (the owner named it). `art_blender_lineup_a_side.png`, `art_blender_our_animals.png`
   (goat, goat_baby). Half the height of the pack cow beside it; a white bean with a brown ball head,
   mismatched googly eyes, buck teeth and a beard like a walrus tusk. Nothing says "goat" except the horns.
3. **Faces: googly eyes, wandering pupils, blush cheeks, buck teeth on every animal and on every fish.**
   `art_blender_our_animals.png`, `art_blender_our_items.png` (fish_*). The owner's style rule is "no derp, no
   googly". The pack animals have a small dark eye and nothing else, and look better for it.
4. **Animal movement (from the code, `scripts/animal.gd`; not photographed).** Our animals are a body, a head and
   four stiff legs that swing from the hip like a toy; the pack cow plays real walk, eat and idle animations.
   Side by side the difference will be as clear as in the still pictures.
5. **Item icons: 73 items share 8 tiny doodles.** `art_icons_code_redraw.png` (redrawn from the code
   `scripts/ui_icons.gd`, item table in `data/defs.gd`; not a screenshot). Each doodle alone is tidy; the fault is
   that there are only eight. All 23 weapons and toys (every gun, the bat, the frying pan) are the same
   snowball; all 11 build kits the same hammer; all 8 fish the same fish; all 5 seeds the same sprout; food is a
   carrot, drinks a mug, the rest a crate or a paper tag. They are ink lines at 22 to 34 pixels. A shop list or
   the backpack cannot be read by eye; the player has to read every name. This is the "weak icons" the owner means.
6. **The map screen is a picture, not a tool (from the code, `scripts/map_screen.gd`; not photographed).**
   It can only zoom with the wheel around the player (1x to 5x). No dragging, no filters, no clicking a place, no
   card, no pin, no search, no legend. Places are coloured dots with a paper name tag; seven dot colours with no
   key. Routes are picked from a list in another panel.
7. **Menus have no single design (from the code; not photographed).** `scripts/ui_skins.gd` gives each of the 12
   shop cards its own paper colour, edge, accent colour, corner radius (3 to 12), font and pattern; at least nine
   more panels are each drawn by their own file (casino, cave bar, cinema, gun shop, boutique, tuning, winter
   board, build menu, admin). `scenes/ui/game_ui.gd` alone names 26 different colours and at least 9 type sizes. The rule
   "cream paper, ink, ONE gold accent" is broken by design. Needs pictures to rank screen by screen.
8. **The bear is the same balloon family.** `art_blender_our_animals.png` (bear). A brown jellybean with a ball
   head and four pegs; the pack wolf, fox and deer in the same woods are faceted and well proportioned.
9. **Baby animals are the parents shrunk.** `art_blender_our_animals.png` (cow / cow_baby, pig / pig_baby, sheep /
   sheep_baby are almost the same picture). A calf, kid or lamb needs long legs and a small body, not a copy.
10. **Two shading languages in one world.** `art_blender_our_props.png`, `art_blender_our_crops.png` against
    `art_blender_pack_samples_1.png`. Everything we made is round and smooth like clay; the packs are flat-faced
    low poly with hard edges. On their own our props are fine; together it reads as two games.
11. **Crops are green balls.** `art_blender_our_crops.png`. Carrot and potato plants are balls on stalks, the
    Christmas tree is a stack of gumdrops with a curl on top, the egg and the snowball are lumpy. Wheat and
    cabbage read well. Low priority, but they sit in front of the player all day.
12. **Hand tools are toothpicks.** `art_blender_our_items.png` (axe, hoe, hammer, snow_shovel, fishing_rod). Long
    thin handles with tiny heads: in a hand, at game distance, the head disappears. Shorter handle, bigger head.
13. **Shop products are blank.** `art_blender_our_items.png` (food_box, food_can, cocoa_tin, seed_packet ...). Grey
    label areas in the files; the game sticks label pictures on them, not checked here. The seed packet is a
    lumpy stone under a floating bar.
14. **Signs are one cream board with blue text (from the code, `scripts/map_builder.gd` `_sign`,
    `scripts/map_signs.gd`; not photographed).** Every place gets the same framed rectangle and one font; no
    hanging signs, no shop logos, no painted boards. The owner asked for better signs.
15. **Car interiors are dark boxes (from the code, `scenes/vehicles/vehicle.gd`; not photographed).** Seats are
    two boxes each, the dashboard is a box with two cylinder dials. There is no steering wheel model, no
    mirrors, no door trim. The owner asked for interiors and steering wheels.
16. **Build-menu buildings and pieces, and the guns, are boxes and tubes made in code (not photographed).** They
    could not be rendered in Blender because they only exist in the game. Expect the same verdict as the signs.

What is good and should be kept: our vehicles (`art_blender_our_vehicles.png`: party bus, Pinecrest truck, Sheriff
cruiser, rally, drift and drag cars sit well next to the Kenney cars), the car add-on kits, the ranch stand, the
chicken coop, the benches and lamp posts, the food items (burger, pie, soup, sandwich, cocoa).

## Group by group
| Model group | Where it is from | Verdict |
|---|---|---|
| Farm animals: chicken, duck, turkey, pig, goat, sheep, cow parts | Ours (Blender scripts, `art_src/scripts/farm`) | **Remake**, goat first |
| Baby animals (7) | Ours | **Remake** with their parents |
| Bear | Ours | **Remake** (or a pack bear if one exists under CC0) |
| Cow, bull, horse, donkey, alpaca, deer, stag, wolf, fox, dogs | Pack (Quaternius, CC0) | Keep: this is the bar |
| People | Pack (Quaternius, CC0) | Keep |
| Fish (6) | Ours | Fix: plain eye, lie flat |
| Hand tools (axe, hoe, hammer, shovel, rod, watering can) | Ours | Fix: proportions |
| Food and drink items | Ours | Keep |
| Shop products (box, can, tin, sacks, crate) | Ours | Fix after an in-game look; seed packet remake |
| Ranch props (coop, troughs, fence, stand, mailbox, bench, lamp) | Ours | Keep; flat-shade to match the packs |
| Crops and soil | Ours | Fix: carrot, potato, tree; keep wheat, cabbage |
| Trucks and special vehicles, car kits | Ours | Keep |
| Cars, town and city buildings, nature, holiday props | Packs (Kenney, KayKit, Tiny Treats, Quaternius) | Keep |
| Build pieces, 8 build-menu buildings, fences, gates | Ours (boxes in code) | Not photographed; expect fix |
| Guns and toy gear | Ours (shapes in code) | Not photographed; expect fix |
| Signs | Ours (boxes and text in code) | Not photographed; expect remake |
| Car interiors | Ours (boxes in code) | Not photographed; expect remake |
| Item icons | Ours (8 doodles for 73 items, drawn in code) | **Remake** |
| Map screen | Ours | **Remake** |
| Menus and panels | Ours | Not photographed; expect one system for all |

## Not captured (said plainly)
- Nothing from the running game: no menu, panel, play screen, backpack, map, shop, bank, build menu or admin
  panel at 1600x900 or 1280x720; no signs; no building fronts; no car interiors; no icons at real size; no
  models in the game's light; no walk, idle or eating pictures.
- Code-made things (build pieces, build-menu buildings, guns, hats) have no picture at all.
- The tour code `scripts/ext/art/audit_shots.gd` and the runner have not been started even once, so they may
  still need small fixes on their first run.

## Update, 03:00: what has been fixed and seen in the running game since
| Finding | State | Proof (in `shots/full/`) |
|---|---|---|
| 1, 2, 4 (goat: shape, joints, movement) | Fixed: new goat as an animated body like the pack cow; walks and eats in the pen | `art_goat_game_0_with_cow_and_player.png`, `art_goat_game_sheet_walk.png`, `art_goat_game_sheet_eat.png`, `art_goat_vs_pack.png` |
| 9 (babies are shrunk parents) | Method proven on the kid (`quadlib.young`); model made, not yet in the game | `art_goat_young_turnaround.png`, `art_goat_young_vs_pack.png` |
| 5 (8 doodles for 73 items) | Fixed for every item that has a model: 96 picture icons, one command; shop rows show them | `art_icons_new.png`, `art_ui_1600_shop_diner.png`, `art_ui_1600_shop_general_supplies.png` |
| 7 (no single menu design) | Fixed (08:10): every card on the kit (`menu_new`), new title screen, help card in tabs, bank statement, loading card; seen in the game at 1600x900 and 1280x720 | `art_menu_1600_*.png`, `art_menu_1280_*.png` (title, title_host, title_join, settings, help, creator, loading, shop_general, shop_bank, pause, hud) |
| 14 (signs), fronts | Kit proven in the game and in the lab (08:05); letter fix and depth parts in the next run | `art_fronts_game_sheet.png`, `art_fronts_game_*_close.png`, `art_fronts_*.png` (lab: every lot kind, the sign wall) |
| 5 (icons) | Also: six ammo boxes (new models), hunt things, art1 birds and pigs; guns and toy gear wait for the export run | `art_icons_new.png` |
Seen in the game for the first time while doing this (confirms findings 7 and 5): the old pause card has a green
title pill, a green Resume, two red buttons and eleven buttons of the same weight; shop cards each have their own
skin (the diner's red check, the general store's ticket edge); kits and the pine sapling were hammer and sprout
doodles. Still not photographed: the full menu and panel tour, signs, building fronts and car interiors of
today's map (`tools/art_audit_run.sh` does it through the queue; about 25 minutes of slot time).
