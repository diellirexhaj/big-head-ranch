# Hand-held items: tools, food (3 bite stages) and fish

There are 36 GLBs here: 7 tools, 7 foods × 3 bite stages, 6 fish and 2 junk catches. They are modelled in the same soft, chunky v2 cartoon style as the farm props: rounded and slightly wonky, flat colours, one material per colour, no textures. Everything is built by script in Blender 5.2, with no AI art. Every item is at most 1500 triangles.

Rebuild (from the project root, Git Bash):
```
B="C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
"$B" --background --factory-startup --python art_src/scripts/items/build_items.py            # all (or: -- tools | food | fish | <name> ...)
"$B" --background --factory-startup --python art_src/scripts/items/render_items.py -- sheet bites
```
Scripts live in `art_src/scripts/items/`:
- `itemlib.py`: helpers, the bite cutter, export and items.json.
- `build_items.py`: tools and food.
- `build_fish.py`: fish and junk.
- `render_items.py`: the contact sheets.

The scripts reuse `art_src/scripts/farm/farmlib.py` and `build_props.py`.

## Conventions (Godot axes, metres)
- **The origin is the grip point.** Parent the item root to a grip node in the hand and only rotate it. Do not offset it.
- **+Y is up.** The front, working side or bite side faces **−Z** (Godot forward).
  - **Long tools** (hoe, axe, snow shovel, fishing rod): the handle runs along +Y with the working end at the top. The blade, axe edge and shovel scoop face −Z. The rod's reel hangs on the −Z side, so when the rod is tilted forward the reel ends up underneath. The grip is about ⅓ up the handle; for the rod it is just below the reel.
  - **Watering can and feed bucket:** the origin is on the top handle bar, and the item hangs below it.
  - **Cocoa mug:** the origin is the centre of the handle loop, and the mug body sits on the −Z side.
  - **Fish and junk:** the origin is the narrow tail base, with the body pointing +Y (head up) and the flanks facing ±Z. Both flanks have eyes. The tail fin hangs a little below the origin.
- **The character faces the other way.** Character parts face **+Z**. If the hand node is oriented like the body, rotate items 180° about Y.
- The character hand mesh's origin is the wrist (`sockets.json`). Add a `Grip` Node3D about 0.05 m down the hand (palm centre) and attach items there.
- **Scale check:** with the arms hanging, the grip sits about 0.42 m above the ground. The hoe butt then almost touches the ground, and the bucket and can hang about 0.1 m clear.
- **Materials:** use `Toon.apply(item, 0.0)`. Passing snow = 0 stops snow from landing on held items. All materials are plain base colours with simple names. Eyes use `eyewhite`, `pupil` and `shine`, the same as the animals. No item uses `bulb`.

## Food stages
`<name>.glb` → `<name>_bite1.glb` → `<name>_bite2.glb`. All three stages share the same origin and orientation, so you can swap the mesh in place for each of the 3 bites (the 3rd bite hides the item).
- **Solid foods** have cartoon bites cut out: a scalloped semicircle with a light inside colour (`crumb`, `meat`, `cookie`, `carrotcut`).
- **Cocoa mug and soup bowl:** the level drops each stage. The mug also loses its marshmallows.
- `bite_dir` in `items.json` says where the bites come from: `[0,0,-1]` is the front (burger, pie) and `[0,1,0]` is the top (sandwich, gingerbread, carrot, mug, soup).

## Items
Size is the AABB in Godot x × y × z. `items.json` also has `aabb_min`/`aabb_max` around the grip origin, `tris`, `materials`, `bite_dir` and `stages`.

| item | kind | tris (food: whole / bite1 / bite2) | size (m) | hold_hint | grip |
|---|---|---|---|---|---|
| hoe | tool | 1108 | 0.21 x 1.18 x 0.16 | two_hands | Fist round the handle ⅓ up from the butt; blade on top, faces −Z |
| axe | tool | 1000 | 0.08 x 0.88 x 0.28 | two_hands | Fist round the handle ⅓ up; red head on top, cutting edge faces −Z |
| snow_shovel | tool | 1272 | 0.40 x 1.24 x 0.12 | two_hands | Lead hand on the shaft (origin); D-grip at the bottom (y −0.42) for the 2nd hand; scoop on top facing −Z |
| fishing_rod | tool | 1496 | 0.14 x 1.46 x 0.15 | one_hand_up | Fist round the cork just below the reel; tip at +Y (no line, add it in code) |
| watering_can | tool | 1408 | 0.21 x 0.32 x 0.39 | one_hand_low | Fist round the top of the arched handle; spout points −Z |
| feed_bucket | tool | 1438 | 0.24 x 0.34 x 0.23 | one_hand_low | Fist round the wooden bail grip; bucket of feed hangs below |
| seed_pouch | tool | 1008 | 0.13 x 0.18 x 0.12 | one_hand_low | Pinch the gathered neck; burlap bag with red drawstring and sprout patch hangs below |
| cocoa_mug | food | 1356 / 1156 / 956 | 0.11 x 0.14 x 0.19 | one_hand_up | Fingers through the handle loop; red Christmas mug, holly, marshmallows |
| burger | food | 968 / 1412 / 1390 | 0.15 x 0.11 x 0.15 | one_hand_up | Fingers on the back edge (+Z) at mid height; bitten from −Z |
| pie_slice | food | 668 / 712 / 624 | 0.13 x 0.08 x 0.15 | one_hand_up | Pinch the rolled crust (+Z); pumpkin slice lies flat, tip −Z bitten first |
| sandwich | food | 580 / 620 / 736 | 0.13 x 0.11 x 0.05 | one_hand_up | Pinch the bottom crust; upright triangle, bitten from the top |
| soup_bowl | food | 1184 / 1048 / 956 | 0.17 x 0.10 x 0.18 | one_hand_up | Palm under the bowl (origin = bottom centre); spoon sticks out toward +X/+Z |
| gingerbread_man | food | 1488 / 1464 / 984 | 0.15 x 0.16 x 0.02 | one_hand_up | Pinch the lower body; face toward −Z, head bitten first |
| carrot_snack | food | 432 / 444 / 370 | 0.06 x 0.22 x 0.05 | one_hand_up | Fist round the fat top above the leaves; tip +Y bitten first |
| fish_minnow | fish | 1304 | 0.08 x 0.19 x 0.05 | one_hand_up | Tail base; tiny silver-blue |
| fish_perch | fish | 1352 | 0.13 x 0.29 x 0.07 | one_hand_up | Tail base; green-gold with dark bars, orange fins |
| fish_trout | fish | 1456 | 0.15 x 0.40 x 0.09 | one_hand_up | Tail base; olive, speckled |
| fish_rainbow | fish | 1380 | 0.16 x 0.42 x 0.10 | one_hand_up | Tail base; pink side stripe, speckled back |
| fish_pike | fish | 1496 | 0.16 x 0.59 x 0.12 | two_hands | Tail base; long green, pale spots, toothy grin |
| fish_golden | fish | 1496 | 0.22 x 0.29 x 0.10 | one_hand_up | Tail base; round gold carp, jingle bell with a red bow on the dorsal fin |
| junk_mitten | fish (junk) | 934 | 0.18 x 0.19 x 0.07 | one_hand_up | Ribbed cuff; soggy floppy red mitten, seaweed, drips |
| junk_boot | fish (junk) | 1406 | 0.26 x 0.33 x 0.15 | one_hand_up | Fleece cuff; old snow boot upside down (sole up), toe toward +X, seaweed, drips |

Junk items have `"junk": true` in `items.json`.

## Renders (`art_src/renders/items/`)
- **`items_sheet.png`:** every item fitted into an equal cell, with its real size in the label. The magenta dot marks the grip origin, and items are turned so their −Z front faces the camera.
- **`food_bites.png`:** whole, bite 1 and bite 2 for each food, at the same scale per food.
- **`items_ingame_toon.png`:** the GLBs rendered with the real `toon.gd` and `toon.gdshader` (g_snow 0.85, snow 0 on the items) in a throwaway Godot 4.7.2 project.

All 36 GLBs import into Godot 4.7.2 with no errors (checked in a throwaway project), and their material names survive. The `.glb.import` files in this folder were generated by the Godot instance that already had the project open.
