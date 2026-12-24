# Art and UI plan for the full version (art seat, 2026-11-11)

Answers the owner's "the weakest things were icons and the models you created ... also the menus were pretty weak
and the map" and "take more time on modeling the farm animals like the goat". Read `docs/full/ART_UI_AUDIT.md`
first (what is wrong today), then this (how it gets fixed, by whom, in which order). Everything here is made by
Blender scripts, code and CC0 packs. No AI-generated anything, no generation tools.

Two things are already proven and are the standard to copy:
- **The goat** - `art_src/scripts/animals/goat.py` + `quadlib.py`, pictures `shots/full/art_goat_*.png`.
- **The icon style and its one-command pipeline** - `tools/make_icons.sh`, picture `shots/full/art_icons_new.png`.

---

## 1. The bar (what "pack quality" means, in numbers)
The Quaternius animals already in the game are the bar. Measured on the pack cow (`inspect_glb.py`):
2,450 triangles, 7 flat colours chosen per face (no textures), flat-shaded facets, one skinned mesh, 42 bones,
clips at 24 pictures a second. So every model we make must be:
- **Built from anatomy, not from balls**: a real side silhouette, masses that overlap (shoulder over ribs, haunch
  over belly), joints where the animal has them, parts that taper.
- **Flat-shaded facets**, 900 to 2,500 triangles for an animal, 150 to 900 for a prop, 2 to 8 flat colours picked
  per face. No smooth clay, no textures, no googly eyes, no blush, no teeth, no brows. An eye is a small dark
  shape (plus one colour ring where the species is known for it, like the goat's amber).
- **At real size in metres** and standing next to a pack model in a side-by-side picture before it is called done.
- **Made by a script that can be run again** (`art_src/scripts/...`), with the numbers readable in the file.
- **Through `Toon`** in the game like everything else (no new shaders).

Proof pictures every model hands in (same names for every animal, so the lead can flip through them):
`art_<name>_turnaround.png` (six views), `art_<name>_vs_pack.png` (between two pack models at game size),
`art_<name>_walk_strip.png`, `art_<name>_eat_strip.png`, `art_<name>_details.png` (head, from above, lying,
carcass), then `art_<name>_game_*.png` from the running game.

---

## 2. Animals

### 2.1 Verdict per animal
| Animal | Today | Decision | How |
|---|---|---|---|
| Goat (doe) | balloon toy | **Done: remade** | `animals/goat.py` |
| Kid goat | shrunk balloon | **Done, in the game** (`goat_young`) | `animals/goat_young.py`; young ones are animated bodies (`scripts/ext/art/art_animals.gd`) |
| Billy goat | none | **Model done** (row `goat_billy`, no species uses it yet) | `animals/goat_billy.py` |
| Pig, piglet | balloon | **Done, in the game** | `animals/pig.py`, `pig_young.py` |
| Sheep, lamb | wool balls on pegs | **Done, in the game** (mesh "Fleece" + shape key "Shorn", sheared in the game) | `animals/sheep.py`, `sheep_young.py`, `quadlib.build_fleece` |
| Calf | shrunk cartoon cow | **Done, in the game** (matched to the pack cow, same material names) | `animals/cow_young.py` |
| Dairy cow, steer, bull | **pack** | Keep | colour sets on the pack cow and bull (2.5) |
| Horse, donkey, alpaca | **pack** | Keep (judged beside the goat: `art_pack_judge.png`) | foal **done** (`animals/horse_young.py`); saddle + saddlebags **done** (`props/saddle.py`); bridle not made |
| Hen, rooster, chick | ball with comb | **Done, in the game** (rooster: row only) | `animals/birdlib.py`, `hen.py`, `rooster.py`, `chick.py` |
| Duck, duckling | ball | **Done, in the game** | `animals/duck.py`, `duck_young.py` |
| Turkey, poult | ball with fan | **Done, in the game** (closed tail; the display fan is not made) | `animals/turkey.py`, `turkey_young.py` |
| Bear | balloon | Remake | `quadlib` spec (flat-footed: short cannon, big paws, shoulder hump) |
| Doe, buck | **pack** deer, stag | Keep | lying and carcass = last picture of the pack's own `Death` clip, eyes closed (2.6) |
| Wolf | **pack** | Keep | same |
| Wild dog | pack husky / shiba | Keep, recolour | dark scruffy colour set, thin (scale the belly bones 0.9) |
| Fox | **pack** | Keep | - |
| Boar | none | New | from the pig spec: wedge head, tusks, bristle ridge, dark coat |
| Hare | none | New (SHOULD) | `quadlib` spec, long hind legs, hop instead of walk |
| Fish (6) | googly eyes | Fix | plain dark eye, flatter body; 20 minutes for all |

### 2.2 The method (how the goat was made - copy it)
One animal is one small file of numbers (`goat.py` is about 150 lines) fed to `quadlib.py`:
1. **Trunk**: 17 stations along the spine from rump to nose. Each is a ring with a centre (how far along, how
   high), a tilt (the neck leans back, the head leans forward), half height, half width, and a "pear" value
   (positive = wider low for a belly, negative = wider high for hip bones). The side outline is traced from a
   real side photo into these numbers. Rump, belly, chest, neck and head are ONE skin, so there is no seam.
2. **Legs**: ten stations each from the shoulder or haunch mass down to the pastern, with front-to-back and side
   radius. The top two stations sit inside the body and stand a little proud: that is the shoulder and the
   haunch. Front leg: elbow, forearm, knee, cannon, fetlock. Hind leg: thigh, stifle forward, hock pointing
   BACK, cannon, fetlock. Cloven hooves are two toes with a gap (`hoof()`); a horse or bear spec gets its own foot.
3. **Parts**: horns, beard, tail as tapered tubes through a few points; ears as leaf shapes; eyes with a dark lid
   ring. All flat-shaded.
4. **Paint**: a short table says which facets get which tone ("spine facets from rump to poll: dark";
   "the two lowest rows of the belly: light"; "legs below the knee: dark"). Two or three tones per coat.
5. **Bones** with the pack's names (`Body`, `Back`, `Torso`, `Neck1`, `Neck2`, `Head`, `FrontUpperLeg.L`,
   `FrontLowerLeg.L`, `BackLeg.L`, `BackUpperLeg.L`, `BackLowerLeg.L`, `Tail1`, ears) plus `IKFrontLeg.L/R` and
   `IKBackLeg.L/R` markers at the hooves (the game measures the stride from them, so feet do not slide).
   Every vertex is skinned from its station; joint rings are shared half and half.
6. **Clips** are keyed by the script: a foot path (on the ground from front to back, then lifted forward) and a
   small two-bone leg solver place the hooves, so stance feet stay planted and knees and hocks bend the right way.
7. **Export**: one GLB with all clips. In the game: one row in `HumanBody.MODELS` and `"char": "<name>"` in the
   animal's data row; from then on `scripts/animal.gd` drives it exactly like the pack cow.

Rebuild and pictures:
```
"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup -P art_src/scripts/animals/goat.py -- --pics
python tools/art_animal_sheets.py goat
```
Every animal file ends with `Q.run(SPEC)`: it builds, writes `assets/models/toon/ranch/<name>.glb` and, with
`--pics`, renders the standard proof frames; `tools/art_animal_sheets.py <name>` lays them out as
`shots/full/art_<name>_*.png`. Nothing in the library is goat-specific.
A new four-legged animal = copy `goat.py`, rename, change the numbers, run, LOOK, change again. Expect five to
eight rounds of looking before it is right. Do not accept the first render.

### 2.3 Clips every farm and game animal has (names are fixed)
| Clip | Pictures at 24/s | Loop | Used for |
|---|---|---|---|
| `Idle` | 80 | yes | standing: breath, an ear flick, tail |
| `Idle_2` | 80 | yes | looking around |
| `Idle_Headlow` | 80 | yes | head low, dozing |
| `Walk` | 24 | yes | four-beat walk (hind, same-side front, other hind, other front) |
| `Gallop` | 14 | yes | hurry: a trot for goat, sheep, pig; a real gallop for horse and deer |
| `Eating` | 144 | yes | head down, bites, up again |
| `Rest` | 80 | yes | lying on the chest, legs folded (night, full, in the trailer) |
| `Death` | 24 | no | goes down on its side; no blood |
| `Carcass` | 1 | - | the last picture of `Death`: what lies there for the knife (design 9.2); eyes closed by swapping the eye surfaces to the coat colour |
Pack animals lack `Rest` and `Carcass`: use `Idle_Headlow` for rest and hold the end of their `Death`.

### 2.4 Birds (`birdlib.py`, to be written by the first poultry helper; same idea, two legs)
Stations for a teardrop body (breast low and forward, back sloping up to the tail), a neck that makes an S, a
small wedge head; beak as a split wedge; comb and wattles as thin plates; folded wings as two overlapping plates
with a feather step at the back edge; tail as five to nine plates fanned (hen: short tent, rooster: long sickle
arcs, turkey: full fan that can open); legs with thigh hidden in the body, a shank, three toes forward and one
back. Bones: `Body`, `Torso`, `Neck1`, `Neck2`, `Head`, `Wing.L/R`, `Tail1`, `Leg.L/R`, `Foot.L/R`, hoof markers
as above. Clips: `Idle`, `Idle_2`, `Walk` (head bobs: it stays still while the body moves, then snaps forward),
`Gallop` (run with wings half out), `Eating` (peck, peck, look), `Rest` (sitting, legs gone), `Death`, `Carcass`.
Sizes: hen 0.40 m tall, rooster 0.50, duck 0.40, turkey 0.90, chick 0.10. 500 to 900 triangles.

### 2.5 Young ones and colour sets
- **Young**: never a shrunk parent. `quadlib.young(parent_spec, name, ...)` makes the young one from the
  parent's numbers: legs 16% longer under a body 14% shallower and 16% shorter, head 20% bigger with a short
  muzzle, horn buds, no beard, bigger eyes and ears, 0.56 of the parent's height; every number is an argument,
  and the result is an ordinary spec that can be tuned further. Proof: the kid, `animals/goat_young.py` (six
  lines), pictures `shots/full/art_goat_young_*.png`. The same clips. File `<animal>_young.glb`, model row
  `"<animal>_young"`.
- **Colour sets** cost no model: materials are named (`Main`, `Main_Light`, `Main_Dark`, `Horns`, `Hooves`,
  `Muzzle`, `Eye`, `Eye_Black`), the game recolours by name. Small code job: `HumanBody` takes
  `appearance.coat = {material name: colour}`; the animal's saved id picks the set, so every peer sees the same.
  Goat: tan Alpine (the proof), white, black with tan legs, grey pied. Pig: pink, black, pink with dark saddle.
  Sheep: cream with black face, all cream, brown. Cow: brown, black-and-white (patches = a second paint table),
  cream. Hen: red-brown, white, speckled grey, black. Dog: husky grey, wild-dog dun.

### 2.6 Carcass rule (from the design, 20.2: no gore to model)
Stage 0 = the animal's own model in `Carcass`. After skinning it is ONE cloth-wrapped shape in three sizes for
all species; quarters are one string-tied bundle; cuts are one brown-paper parcel with a stamp per meat. Those
are prop models (batch 3).

---

## 3. Packs worth adding (official sources only; check the licence line on the page again on the day you download)
Checked today on the pack's own page (licence shown there):
| Pack | Author | Licence | Link | We would use |
|---|---|---|---|---|
| Ultimate House Interior Pack (123 models) | Quaternius | CC0 | https://quaternius.com/packs/ultimatehomeinterior.html | doors, windows, kitchen and bathroom pieces for the "every building can be entered" interiors and ranch homes |
| Ultimate Modular Ruins Pack (90 models) | Quaternius | CC0 | https://quaternius.com/packs/ultimatemodularruins.html | Hollowbrook, the ruined town: broken walls, arches, rubble, props |
| Farm Animal Pack (7 animated animals) | Quaternius | CC0 | https://quaternius.com/packs/farmanimal.html | reference and fallback only: an older, blockier style than the Ultimate animals; compare its pig and sheep with ours in one picture and keep the better |
| Cars Pack (8 cars) | Quaternius | CC0 | https://quaternius.com/packs/cars.html | more parked and traffic variety; the page does not say whether they have interiors - assume none |
| Furniture Kit | Kenney | CC0 | https://kenney.nl/assets/furniture-kit | beds, tables, chairs, lamps, shelves for ordinary house interiors (matches the Kenney town already in the game) |
| Survival Kit | Kenney | CC0 | https://kenney.nl/assets/survival-kit | camp and scavenge props: tents, barrels, tools, bedroll for the run-down start and the ruins |

Seen in the author's own list today, licence page NOT opened yet (open it before downloading; same authors as
above publish under CC0 as a rule, but the rule is to check each page):
| Pack | Author | Link | We would use |
|---|---|---|---|
| Ultimate Furniture Pack, Furniture Pack | Quaternius | https://quaternius.com/packs/ultimatefurniture.html , /packs/furniture.html | the 12 cozy pieces if they beat ours, sofas, stove |
| Survival Pack, Zombie Apocalypse Kit (props only) | Quaternius | /packs/survival.html , /packs/zombieapocalypsekit.html | barricades, wrecks, crates, fences for the ruined zone (no zombies) |
| Downtown City MegaKit, Ultimate Buildings Pack, Modular Streets Pack | Quaternius | /packs/downtowncitymegakit.html , /packs/ultimatetexturedbuildings.html , /packs/modularstreets.html | shopfronts with depth and street furniture for downtown |
| Ultimate Crops Pack, Ultimate Food Pack | Quaternius | /packs/ultimatecrops.html , /packs/ultimatefood.html | crop stages and food items to replace our green balls; icons come from the same models |
| Ultimate Guns Pack, Animated Guns Pack | Quaternius | /packs/ultimategun.html , /packs/animatedguns.html | bodies for the nine guns instead of code boxes (keep our fictional names) |
| Public Transport Pack, Modular Train Pack, Ships Pack | Quaternius | /packs/publictransport.html , ... | bus, a train as scenery, lake boats |
| Furniture Bits, Restaurant Bits, Halloween Bits | KayKit (Kay Lousberg) | https://kaylousberg.itch.io/furniture-bits , /restaurant-bits , /halloween-bits | cozy interiors, diner and coffee shop, spooky-but-cozy dressing for the ruins (free tier only, as before) |
| Graveyard Kit, Modular Cave Kit, City Kit (Roads), City Kit (Industrial), Factory Kit, Mini Shop | Kenney | https://kenney.nl/assets/graveyard-kit , /modular-cave-kit , /city-kit-roads , /city-kit-industrial , /factory-kit , /mini-shop | ruins dressing, the cave bar, road pieces for the new map, the airfield's sheds, shop shelves and tills |

**Farm equipment** (tractor, plough, trailers): no CC0 pack was checked today that fits; the two trailers and the
wheelbarrow the design needs are made by script (batch 3e). A tractor is not in the design.

**Planes and the airport: no CC0 plane pack was found** on Quaternius, Kenney or KayKit (searched today). The
planes are made by our own script (hard surfaces are easy: fuselage loft, wing and tail plates, prop disc,
wheels, a cockpit from the car-interior kit) - two types: a high-wing bush plane (the story's Barn Swallow) and
a biplane crop duster. Hangars come from the industrial kits.

Rules for every download: its own new folder under `assets/models/cartoon/<pack>/` (downloads into
`assets/_downloads/`, git-ignored), licence file kept, a row in `docs/ASSETS.md`, only the free tier, no
accounts. Pack models that are smooth-shaded get flat-shaded on import by the restyle step that already exists.

---

## 4. Icons: one style, one command

### 4.1 The style (proof: `shots/full/art_icons_new.png`)
- **An item's icon is a picture of its own 3D model.** If the model changes, the icon follows. Nothing is drawn
  by hand, so 300 icons look like one set.
- Clear background, the model lit softly from the top left, a **soft dark-ink outline like a brush pen**
  (11 of 512 pixels, slightly blurred, the journal's brown ink), a faint wash of ground under it. It sits on a
  cream **slot** (`#fff7e8`, rounded, hairline `#cdbb98`) drawn by the UI, never baked into the picture.
- Four fixed views: **item** (three-quarter from above), **tool** (side on, leaning, zoomed on the working end),
  **fish** (flank, level), **animal** (front quarter). No other angles.
- **Badges**: a variant is the base icon with a small paper disc in the corner showing what is inside (seed bag +
  its crop, crate + its goods, "smoked" + a smoke curl glyph, parcel + the meat's stamp). One line in the table.
- Sizes: files are 128 px and 48 px. Screens use 64 (shop rows, wheel), 48 (backpack grid), 32 (play-screen
  strip). Never smaller than 28.
- **UI glyphs** (things that are not items: map kinds, tabs, key hints, needs) are NOT pictures. They are simple
  ink shapes drawn by code on a 24-unit grid: 2-unit round-capped strokes, at most one gold part, no fills except
  solid ink. One file `scripts/ui/ui_glyphs.gd`, `UiGlyph.draw(canvas, name, rect, colour)`. Needed set (36):
  ranch, shop, food, fuel, garage, bank, clinic, clothes, fun, wild (antlers), story (star), friend, pin, home,
  work, airfield, ruins, mansion; tabs: tools, weapons, food, seeds, carry, actions, all; needs: energy, hunger,
  warmth; marks: ready, locked, keep (heart), new, money, time, route, search.

**Who makes which icons (11 Nov, so nobody does it twice):** art seat = the base set, guns (9), toy gear (8), ammo
(6, own Blender models `art_src/scripts/items/build_ammo.py`), quarter / hide / barrel / heavy crate / parcel / sack;
art1 = farm animals; art2 = hunt things (hides, pelts, carcasses, antlers, wild animals); art3 = item kinds (hay bale,
buckets, jerry can, lantern, crates, feed, wood, logs, stone, metal, cooler, bedroll, toolbox, coffee tin).
Models the game builds in code (guns, toy gear) are written to .glb by `tools/art_export_models.tscn` first.

### 4.2 The pipeline (works without starting the game)
```
tools/make_icons.sh            # all icons again;  tools/make_icons.sh carrot pie   = only those
```
1. `art_src/scripts/icons/icons.json` - one row per icon: id (the item id), model file, view, optional zoom,
   focus, lean, yaw, badge.
2. `art_src/scripts/icons/render_icons.py` (Blender): loads each model, fits the camera, renders 512 px clear.
3. `tools/art_icons.py`: outline, wash, badge, sizes -> `assets/ui/icons/items/<id>.png` and `<id>_48.png`, plus
   the proof sheet.
4. In the game `ItemIcon.for_item(id, px)` shows the picture when it exists and the old doodle when not, so the
   set can grow item by item. Shop rows already call it; every other call of `ItemIcon.make(ItemIcon.icon_of(..))`
   (backpack grid, strip, hand-over, storage: six places in `scenes/ui/game_ui.gd`) is switched the same way.
5. Things that only exist as code-built meshes (guns, toy gear, build pieces, furniture made in code) are saved
   once as GLB by a small Godot tool (`tools/export_code_models.gd`, `GLTFDocument`) into
   `assets/models/full/icon_src/`, then go through the same table.
After new icons: one import run through the queue, then look at `--shot uipanels` and the backpack.

### 4.3 Model fixes the icons showed up
Egg is grey and lumpy (remake: smooth warm cream, and a brown one); fish have googly eyes; tool heads are small
(icons zoom on the head, but the models should get heads 1.5 times bigger so they read in the hand too).

---

## 5. Menus: the design system ("calm ranch journal", made to look designed)
One kit, one file: `scripts/ui/ui_kit.gd` - **it exists** (tokens, panel, title with the gold rule, the three
buttons, key chip, card, name-value row; use it with `const UiKit := preload("res://scripts/ui/ui_kit.gd")`) and
the pause menu is the first screen built on it (`open_pause()` in `scenes/ui/game_ui.gd`, the old card is kept
behind `pause_new` for the before / after picture). Still to add to the kit: tabs, list row, slot, toast, bars,
the Theme for plain controls. Today 12 shop cards and nine
other panels each bring their own colours, radius and fonts (audit finding 7). After this there is one of each.

### 5.1 Tokens
| Token | Value | Use |
|---|---|---|
| paper | `#f6ecda` | panel fill (today's card paper, kept) |
| paper 2 | `#e9dabf` | secondary buttons, input fields, every second row |
| paper 3 | `#dccaa8` | pressed, disabled |
| cream | `#fff7e8` | icon slots (lighter than the panel, so pictures stand out), the ranch card |
| line | `#cdbb98` | hairlines, slot edges |
| ink | `#3b2a20` | text, glyphs, borders (today's brown ink, kept; icon outlines use a shade deeper, `#34241b`) |
| ink 2 | `#8a7360` | secondary text |
| **gold** | `#d9962b` | THE accent: the one primary button, the selected tab's underline, focus ring, tracked route and pin |
| gold dark | `#a86d12` | gold text on paper, pressed gold |
| ok / warn | `#2f7a4f` / `#c4513a` | small marks and numbers only (a tick, "not enough money"), never a fill |
| scrim | ink at 45% | behind any panel that takes the screen |
These are the values `scenes/ui/game_ui.gd` already names (INK, PAPER, PAPER2, GOLD, DIM, CREAM, GOOD, DANGER), so
screens that are not ported yet do not clash with those that are. The pine green and the per-shop colours go.
Players keep their own colours as identity (dots, name tags, their map pins). Nothing else is coloured.

Type at 1600x900 (everything scales with window height / 900, clamped 0.8 to 1.25, so 1280x720 is the same
picture smaller): game title 44 Mountains of Christmas (title screen only) / panel title 32 Patrick Hand /
section 24 Patrick Hand / body 19 Nunito (as today) / small 16 Nunito / tiny 14 (never smaller). Line height 1.25.
Money and counts are right-aligned in their own column.

Spacing on a 4 grid: 4, 8, 12, 16, 24, 32. Panel padding 24. Rows 56 high with a 44 icon; compact rows 40.
Section gap 24. Nothing touches a panel edge.

### 5.2 Parts
- **Panel**: paper, radius 10, 2 px ink border, soft shadow (0, 6, blur 18, ink 25%). Title left, a short gold
  rule (48 x 3) under it, a key chip "Esc" right. Widths: 560 (dialog), 880 (shop, backpack), 1240 (journal, map
  card + list). A shop's character comes from its name, its glyph and its keeper's one line - not from colours.
- **Buttons**: primary (gold fill, ink text; at most ONE per panel), secondary (paper 2, 1.5 px ink border),
  quiet (text only). Height 44, radius 8, min width 120. Hover: border full ink, up 1 px. Pressed: paper 3 /
  gold dark, scale 0.97. Focus (keys or pad): 3 px gold ring. Disabled: 40%, and the reason in one small line.
- **Tabs**: words in a row; selected = ink + 3 px gold underline that slides; others ink 2; a small count.
- **List row**: [slot 44 with icon] name + small second line ... price column ... [buttons]. Hover = hairline box.
- **Slot**: cream square, hairline edge, radius 8, count bottom right in small bold, a gold corner when "new".
- **Key chip**: cream, 1.5 px ink border, radius 6, the key in small bold. The same chip in every hint.
- **Card** (map place, animal status, talk): 340 wide, glyph + title, three lines at most, one primary button.
- **Toast**: right edge, paper, glyph + one line, 3.5 s.
- **Bars** (energy, hunger, repair progress): 8 high, paper 3 track, ink fill; gold only for "story" progress.
- **Motion**: open = fade and rise 8 px in 120 ms, close 90 ms; tab underline 120 ms; toast slides 160 ms. No
  bounce, nothing moves while idle, a "less motion" setting makes all of it instant.
- **Pad and keys**: every panel has a first focus, arrows / stick move it, Enter / A acts, Esc / B closes, LB /
  RB change tabs. Focus is always visible (the gold ring).
`UiKit.theme()` builds one Godot Theme in code from these tokens and is set on the UI root, so plain Buttons,
Labels and scroll bars match without per-panel styling.

### 5.3 Redesigns, in the order players meet them
**Status (art seat, 11 Nov morning)** - `menu_new` in `scenes/ui/game_ui.gd` (default on) switches all of this on:
- Every old card is on the kit at once: `_paper_style`, `_btn_styles`, `_candy`, `_title`, `_sticker`, the theme
  sizes (scale with the window), slider fill and tick boxes now use the kit's tokens; pine green and berry red are
  gone (danger = paper button with warn-red words). Shop skins (`scripts/ui_skins.gd`) keep their emblem and line
  but sit on the one paper (`_kit_header`); the character screen's boutique helpers have a `kit` mode.
- Title screen: `scripts/ui/screens/title_menu.gd` (paper page left with the logo and plain menu words, Host / Join
  cards right, the diorama without its signpost). Help card: `scripts/ui/screens/help_card.gd` (three tabs, key
  chips; no scrolling at 1280x720). Loading card: kit panel, ink place name, gold "NEXT STOP".
- Kit additions: `UiKit.tabs()` / `tabs_pick()`, `UiKit.key_row()`; glyphs `UiGlyph` (6.12).
- Pictures: `--shot ext_art_menus` at 1600x900 and 1280x720 -> `shots/full/art_menu_<w>_*.png`.

**Left for the menus helper (build on the kit, do not restyle what is above):**
1. Backpack (Z): the 6 x 2 grid of 64 slots per tab (spec 7.7), the picked item's card right (340), Use / Drop /
   Give; "Take out" goes (the wheel does it). Slot = `UiKit` slot spec (5.2): cream, hairline, radius 8, count
   bottom right, gold corner when new.
2. Every remaining card checked on the kit at both sizes, fixing only spacing and hierarchy: build menu (T),
   admin panel (F10), car dealer, tuner, garage, gas pump, casino, cinema, arcade prizes, radio, task list (J),
   player list (Tab), chat. Rule of thumb: one gold button per card, picked choices ink (they are, via `_candy`),
   section words in Patrick Hand, money right-aligned in its own column, nothing under 14 px at 1600x900.
3. Play screen: the key-hint line ("J tasks - I inventory - F1 help") as `UiKit.key()` chips + words; prompts
   ("E  Pick up") the same chip; toasts as the kit's toast (5.2). Keep it slim: no boxes behind corner text.
4. Pause card: the friends' join box still uses the old inner card colours - kit card (`UiKit.card()`).
Add each screen to `scripts/ext/art/menu_shots.gd` (or your own tour) and look at both sizes.
1. **Pause** (proof target): world dimmed and blurred; left a 360 panel: "Paused", Resume (primary), Settings,
   How to play, Invite friends (shows the join code big, click to copy), Save now (host), Leave to title. Right a
   "ranch card": day and time, money, the current story line, who is here (colour dot + name), the code.
2. **Shop**: one layout for all shops: title + keeper line; tabs (Buy / Sell / Orders); rows with 44 picture
   icons; a fixed footer with the wallet, the basket total and the one primary button. No per-shop paper.
3. **Backpack**: a 6 x 2 grid of 64 slots with pictures, tabs as glyphs, the picked item's card on the right
   (name, what it does, Use / Drop / Give). The wheel does the quick picking (section 7).
4. **Title, host / join, character**: title art left, one column of buttons right; host / join as two cards with
   the code field large; the character screen keeps the turntable and gets tabs + slots from the kit.
5. **Play screen**: top left objective line (glyph + one line + distance), top right minimap, bottom left needs
   (three thin bars with glyphs), bottom centre the held item slot with its key chip, bottom right money and
   time. Prompts ("E  Pick up") are a key chip + words at the centre bottom third. Everything else off screen.
6. Settings, help card (three tabs so it stops scrolling at 1280x720), bank, build menu, admin, casino, cinema,
   tuning, boutique: ported to the kit, layout unchanged unless it breaks the spacing rules.

---

## 6. The map screen (M) - BUILD SPEC (exact; the map-screen helper builds to this)
Picture of the target layout: `shots/full/art_mock_map.png` (`python tools/mock_map.py`; the land in it is made up).
Code home: `scripts/ext/playui/` (`map_view.gd` pan / zoom / drawing, `map_pins.gd`, `map_card.gd`,
`map_filters.gd`). It replaces `scripts/map_screen.gd` (today: wheel zoom around the player only). Colours and
fonts come ONLY from `UiKit` (`scripts/ui/ui_kit.gd`): PAPER, PAPER2, PAPER3, CREAM, LINE, INK, INK2, GOLD,
GOLD_DARK, GOOD, WARN; glyphs from `UiGlyph` (section 6.12). All sizes below are at 1600x900 and multiplied by
`UiKit.k()` (window height / 900, clamped 0.8-1.25); `UiKit.px(v)` does it. Never a size under 14 px text.

### 6.1 Layout (one full-screen Control that draws itself; the game behind is hidden, not paused)
```
+--[24]------------------------------------------------------------------------------[24]--+
| Map  Hollowbrook Valley    (All)(Ranch 6)(Shops 12)(Food 5)(Work 9)(Fun 4)(Wild 3)...  [Search places  / ] |  top bar y 20, h 36
|                                                                                 +--card 360--+
|                         the map (whole screen under the bars)                    | glyph  Name |  x = W-24-360, y 76
|                                                                                 | ...         |
|                                                                                 +-------------+
| [N]  |----| 500 m                                  (Drag) move  (Wheel) zoom  (RMB) pin  (Home) you  (Esc) close |  y = H-20-28
+------------------------------------------------------------------------------------------+
```
- Map fill: the painted top-down map picture; outside the valley PAPER. Over the whole screen a soft vignette
  (edges ink at 18%, 120 px wide) so the bars read. No panel behind the bars: they float on the map with a 3 px
  PAPER halo round every word (font outline).
- Title "Map" Patrick Hand 32 INK at (24, 14); the valley name 16 Nunito INK2 right of it, baseline aligned.
- Filter chips start 32 px right of the valley name, gap 8, one row; if they do not fit, the last ones fold into
  a "More" chip that opens a small paper list.
- Search field top right: 280 x 36, radius 18, CREAM, 1.5 px LINE border (INK when focused + 3 px GOLD focus ring),
  `search` glyph 18 left, placeholder "Search places" INK2 + key chip "/".
- Bottom left: compass "N" (Patrick Hand 18 INK in a 28 CREAM disc with 2 px INK ring; the map is always north
  up) and the scale bar (2 px INK line with 6 px end ticks, longest round length 50 / 100 / 250 / 500 m / 1 / 2 km
  that fits in 140 px, label 14 Nunito bold INK).
- Bottom right: key hints = `UiKit.key()` chips (28 high) + 14 Nunito INK words, gap 16. On a pad the chips show
  pad buttons.

### 6.2 Filter chips (they are the legend)
| Chip | Glyph | Shows |
|---|---|---|
| All | all | everything (on by default; switching any other chip turns All off; switching all off turns All on) |
| Ranch | ranch | ranch buildings, pens, fields, the shed |
| Shops | shop | every shop, fuel, garage, bank, clothes |
| Food | food | diners, cafes, bakery |
| Work | work | order boards, job givers, delivery points |
| Fun | fun | arcade, casino, cinema, fair, racing |
| Wild | wild | hunting grounds, fishing spots, forest, ruins |
| Story | story | the story target and story people |
| Friends | friend | friends' dots and their pins |
| My pins | pin | your own pins |
- Chip: height 36, radius 18, padding 14 left/right, glyph 20 + 8 gap + word 16 Nunito + 6 gap + count 14 INK2.
- States: **off** PAPER2 fill, 1.5 px LINE border, word INK2, glyph INK2. **hover** border INK. **on** INK fill,
  word and glyph PAPER, count PAPER at 70%. **focus** (keys / pad) 3 px GOLD ring 2 px outside. **pressed**
  scale 0.97 for 80 ms. Counts = how many of that kind exist (not how many are on screen).
- Chosen chips are remembered in `Settings` (one string list), per player PC.

### 6.3 Zoom, what shows when (keeps a big map readable)
Zoom = metres per screen pixel, from 12 m/px (whole valley fits with room) to 0.35 m/px; wheel steps x1.25,
eased over 120 ms toward the pointer. Three tiers:
| Tier | m/px | Shows |
|---|---|---|
| far | over 5 | area outlines + names, town names, highways and main roads, story star, friends, your pins, you |
| middle | 1.6 - 5 | + streets, shops, ranch, fuel, garage, fun places, Work boards |
| near | under 1.6 | + every door, chores, orders, street names, fishing spots |
- Pins closer than 28 px to each other merge into a **cluster**: INK disc r 16, the number 14 Nunito bold PAPER.
  Click = zoom x2 centred on it. Story target, friends, you and your pins never merge.
- Labels: towns always (Patrick Hand 28 INK, 4 px PAPER halo, letter spacing 2); areas (Patrick Hand 20 INK2 with
  halo, along their middle); pins only on hover / selection (name tag) - never a wall of words. Labels that would
  overlap are dropped, lower rank first (the old `_label_at` placing logic can be reused).

### 6.4 What is drawn, in this order (bottom to top)
1. Map picture (cached texture). 2. Water: `#9fb8c8` fill, 1.5 px `#6f8ea3` edge (only if the picture lacks it).
3. Area outlines: 2 px INK2 dashed (8 on, 6 off), fill INK at 4%. 4. Roads by rank: highway 5 px INK 85%, main
3 px INK 70%, street 1.5 px INK 55% (middle and near only); round caps and joins. 5. Route (6.6). 6. Place pins.
7. Your pins. 8. Friends. 9. You. 10. Hover name tag. 11. Bars, card, search list.

### 6.5 Pins and markers
| Marker | Shape (radius at 1600x900) | States |
|---|---|---|
| place | CREAM disc r 14, 2 px INK ring, glyph 16 INK, shadow ink 25% offset (0,2) | hover: r 16 + name tag; selected: r 16 + 3 px GOLD ring outside (r 19) |
| story target | GOLD disc r 16, 2 px INK ring, `story` glyph INK | selected: + 3 px INK ring outside |
| your pin | teardrop 22 x 30 in YOUR player colour, 2 px INK edge, PAPER dot r 4 inside, tip on the spot; its number 1-5 tiny above when hovered | tracked: GOLD ring r 10 round the tip on the ground |
| friend's pin | the same teardrop in that friend's colour, 70% size | - |
| friend | dot r 7 in their colour, 2 px PAPER ring, name 14 Nunito bold INK with 3 px PAPER halo under it | hover: r 8 |
| you | arrow 20 long, your colour, 2 px PAPER edge then 1 px INK, points where you face | always on top, never hidden by a filter |
| cluster | INK disc r 16, count PAPER | hover: r 17 |
- Name tag: PAPER pill, 1 px LINE edge, radius 6, padding 8 x 3, 14 Nunito INK, 8 px above the pin.
- Pins snap to whole pixels (no shimmer when dragging).

### 6.6 Route
- From you (or the car you drive) to the tracked thing, along the road graph (`NavGraph.route(from, to)` in
  `scripts/ext/nav/nav_graph.gd`); the stretch from the last road point to the target is drawn dotted.
- Line: 7 px INK under 4 px GOLD, round joins. Dotted stretch: GOLD dots r 2.5 every 10 px with 1 px INK edge.
- Every 140 px along the line a small chevron (8 px, INK 60%) shows the direction.
- Recomputed when the target changes and every 1 s while you move more than 15 m; never per frame.
- The card shows the length ("1.4 km") and time ("3 min by car / 17 min walking": car 40 km/h, walk 5 km/h).

### 6.7 The card (right side) - `map_card.gd`, built with `UiKit.card()`
360 wide, padding 20, radius 10, 2 px INK border, shadow; height fits its content (max 560, then it scrolls).
Opens with fade + rise 8 px in 120 ms; switching to another pin swaps the content without closing.
- Head: a 48 CREAM disc with 2 px INK ring and the glyph 28 INK, then the name (Patrick Hand 26 INK) and under
  it the kind and area (14 Nunito INK2: "Shop - Hollowbrook").
- Body: what you can do there, at most 2 lines, 16 Nunito INK. Then `UiKit.pair()` rows (16): "Open" -> "7:00 -
  19:00" + a small "open now" GOOD or "closed" WARN; "Distance" -> "1.4 km - 3 min by car".
- Buttons (stacked, gap 8): **Set route** (primary, gold, full width, 44 high; when this is the tracked thing it
  reads **Stop route**), then one row: **Track** (secondary: arrow only, no line on the map) and **Close** (quiet).
- Friend card: their colour dot r 10 instead of the disc glyph, name, "Riding the tractor" / "On foot", distance;
  primary **Route to friend**.
- Your pin card: "Pin 2", the area name, distance; primary **Set route**, secondary **Remove pin**.
- Story card: the story step's line (from the missions) and **Track story** (primary).

### 6.8 Interaction
| Input | Does |
|---|---|
| M / Esc / pad B | close (Esc first clears the search box if it has text) |
| left drag | pan 1:1 under the pointer; a click turns into a drag after 4 px; on release it glides (velocity x e^(-6t), stops under 0.5 s) |
| wheel / pad LT RT | zoom x1.25 per notch round the pointer (pad: round the cursor) |
| left click on a pin | select it, open its card |
| left click on empty map | close the card, unselect |
| double click on empty map | centre there and zoom x2 |
| right click on empty map / pad X | drop your pin there: it is tracked at once (route + arrow). Five at most; the sixth replaces your oldest |
| right click on your pin / pad X on it | remove it |
| Home / pad R3 | centre on you (eased 250 ms) |
| H | track the story again (as in the play screen) |
| / | focus the search box |
| 1 - 0 | switch filter chips in order |
| pad left stick | moves a cursor (24 px INK ring with a GOLD dot r 3 at its middle); it pulls onto pins within 24 px; at the screen edge (15%) the map pans |
| pad right stick | pans the map |
| pad A | acts on what the cursor is on (pin -> card; card button when the card has focus) |
| pad LB / RB | previous / next filter chip |
| pad Y | Track / Stop route for the selected thing |
The map opens centred on you at the zoom it had last time (first time: middle tier, 3 m/px). The pointer is
a normal arrow; over a pin it becomes a pointing hand; while dragging, a closed hand.

### 6.9 Search
- Typing filters every place by name and kind, letters anywhere in the word, best matches first, then nearest.
- List under the field: up to 8 rows 40 high, PAPER, 1 px LINE between rows; row = glyph 20 + name 16 INK +
  area 14 INK2 + distance right-aligned 14 INK2. Highlighted row: PAPER2 fill + 3 px GOLD bar on its left.
- Up / Down move, Enter (or click) centres the map on it, zooms to near (1.2 m/px) and opens its card.
- No match: one row "No place called "xyz"" in INK2.

### 6.10 Network and save
- Your pins: `Game.request("map_pin", {"slot": int 0-4, "pos": Vector2 or null})`; the host checks the sender,
  the slot range and that the position is inside the valley bounds, then broadcasts; late joiners get all pins
  in `Game.full_state()`. Pins are saved with the player. This adds one message: `NET_REV` goes up.
- Tracking is local only (the arrow and route are yours): `NavExt.track(title, pos, id)` already exists.

### 6.11 Minimap (play screen) and arrow
- Circle 184 px diameter at the top right, 24 px from both edges; PAPER fill, the map picture inside at 0.9 m/px
  (shows about 80 m round you), 2 px INK rim, a 2 px PAPER halo outside the rim.
- Turns with the camera (setting "Minimap north up" stops it). You = arrow 14 at the middle.
- Inside: roads, the GOLD route (5 px INK under 3 px GOLD), pins of the chips that are on (r 7 discs, glyph 10),
  friends (dots r 4).
- The tracked target outside the circle: a GOLD disc r 9 with 2 px INK ring pinned to the rim in its direction;
  under the minimap a PAPER pill with its distance ("1.4 km", 16 Nunito bold INK) and its name (14 INK2).
- "N": 14 Patrick Hand INK on the rim (moves round when the minimap turns).
- The arrow over the player, the ground chevrons and the goal beam (`scripts/ext/nav/nav_world.gd`) follow the
  tracked thing. Nothing tracked = no route, no rim marker.
- Speed: the minimap redraws at most 15 times a second and only while you move or turn; the map screen draws only
  while open, the base and roads cached per zoom step, pins outside the view skipped, friends refreshed 4x a
  second while open.

### 6.12 Glyphs (`UiGlyph`) - the art seat writes them
`scripts/ui/ui_glyphs.gd`: `UiGlyph.draw(ci: CanvasItem, name: String, rect: Rect2, col: Color)` draws one glyph
with `draw_polyline` / `draw_arc` / `draw_circle` on a 24-unit grid, 2-unit round strokes. Names: all, ranch,
shop, food, work, fun, wild, story, friend, pin, fuel, garage, bank, clinic, clothes, home, airfield, ruins,
mansion, search, route, track, close, tools, weapons, toys, seeds, carry, actions, hands, last, energy, hunger,
warmth, money, time, locked, ready, new, keep. An unknown name draws a small INK dot (so a builder is never
blocked). Until it lands on master, draw that dot.

---

## 7. The radial wheel (hold Q) - BUILD SPEC (exact; the wheel helper builds to this)
Picture of the target: `shots/full/art_mock_wheel.png` (`python tools/mock_wheel.py`; letters stand in for the glyphs).
Code: `scripts/ext/playui/wheel.gd`, one Control that draws itself, under the play-screen UI layer, built when
the key goes down and freed on release. Sizes at 1600x900 x `UiKit.k()`.

### 7.1 Keys
- New action `wheel` = Q (keyboard), pad D-pad right held (today's `cycle_seed` keys move to it).
- **Tap** (released under 180 ms): swap between the thing in your hands and the last thing you held (this
  replaces Y / Q cycling; seeds are one slice of the wheel now).
- **Hold** (180 ms): the wheel opens. While it is open: mouse or right stick picks, 1 - 8 jump to a slice, the
  mouse wheel steps through the sub-ring, **release** takes the picked thing, right mouse / Esc / pad B closes
  without a change. You keep walking with WASD / left stick; the camera does not turn while the wheel is open
  (mouse motion goes to the wheel, mouse stays captured). The game never pauses (co-op).

### 7.2 Geometry
```
                 1 Hands
        8 Actions        2 Tools               slice 1 centred straight up, then clockwise,
   7 Carry        ( centre )        3 Weapons    45 degrees each, 2 degrees of gap between slices
        6 Seeds          4 Food & drink
                 5 Last used
```
- Scrim: the whole screen INK at 20% (no blur: cheap).
- Ring: inner radius 100, outer radius 228, centred on the screen. Each slice an annular sector with a 2 degree
  gap; fill PAPER at 96%; 2 px INK line on the outer and inner arcs; no line between slices (the gap shows).
- Icon: the slice's current thing as its 64 px picture icon at radius 164 on the slice's middle; its count in a
  CREAM pill (14 Nunito bold INK, 1 px LINE) at the icon's bottom right. Empty slice: the slice glyph (6.12)
  32 px in INK2 at 45%, and the slice cannot be picked.
- Slice name: 14 Nunito bold INK2 at radius 238 just outside the ring (only for the picked slice, INK).
- Centre disc: radius 90, CREAM, 2 px INK ring. In it, stacked and centred: the picked thing's name (Patrick
  Hand 24 INK, one line, shrinks to fit), its state or count (14 INK2: "x 12", "worn 60%", "loaded 5/6"), a
  hint: key chip + verb (14: [LMB] eat, [E] chop, [LMB] aim). Nothing picked: "Hands" + "put away".
- Fixed slice order, always the same place (muscle memory): 1 Hands (put away / fists), 2 Tools (the ranch's
  tools: axe, pitchfork, bucket, shovel, watering can, fishing rod ...), 3 Weapons (guns, bow, knife, toy guns and
  snowballs together), 4 Food & drink (from your backpack), 5 Last used (the last 8 things you held), 6 Seeds,
  7 Carry & place (crates, feed sacks, fence parts, placeable things), 8 Actions (wave, dance, cheer, sit, point,
  whistle the horse - no item, a glyph each).

### 7.3 States
| Part | Normal | Picked |
|---|---|---|
| slice | PAPER 96% | PAPER mixed with GOLD 22%, and a 5 px GOLD arc just outside the outer edge (radius 230-235) |
| icon | 64 px | 72 px (grows in 80 ms) |
| slice name | hidden | shown, INK |
| empty slice | glyph INK2 45% | cannot be picked; the pointer passing it keeps the last picked slice |

### 7.4 Picking
- Mouse: motion adds to a virtual stick (clamped to 140 px). Under 24 px from the centre = nothing picked
  (release there = no change). Over it, the angle picks the slice.
- Pad: right stick past 0.35 picks by angle; back under 0.25 keeps the last pick (so letting go of the stick
  does not lose it).
- Sub-ring: a slice with more than one thing opens, after 120 ms on it, an outer arc of cells: radius 244-316,
  cells 36 degrees apart centred on the slice (at most 8 cells; more = wheel scroll moves the window, small
  arrows at the arc ends). Each cell: 48 px icon, count pill. The cell under the pointer angle is picked when the
  virtual stick is past 150 px (mouse) or 0.85 (stick); the wheel steps cells while closer. A picked cell gets the
  same GOLD fill and arc. Release on the slice (inside 150 px) takes the cell that is picked, else the slice's
  last-used thing.
- Each change of pick: the UI tick sound at -12 dB. No other sound.

### 7.5 Motion
Open: scale 0.92 -> 1 and fade in 90 ms, ease out. Close: at once. Icon grow 80 ms. Sub-ring fades in 100 ms.
"Less motion" setting: all instant. Nothing animates while nothing changes.

### 7.6 The hand slot that replaces the bottom strip
- One CREAM slot 64 px (radius 8, 1 px LINE) at the bottom middle, 24 px above the edge: the held thing's icon,
  its count bottom right, its name 14 Nunito bold INK above the slot with a 3 px PAPER halo, the key chip "Q" at
  its left. Nothing held: the `hands` glyph in INK2.
- When the held thing changes the slot pops (scale 1.08 -> 1 in 120 ms).

### 7.7 Rules
- Equipping goes through the same request the Y / Q cycling uses today; the wheel adds no network message.
- Tools come from the ranch (everybody sees the same tools), small things from your own backpack.
- The backpack (Z) stays for looking, dropping, giving and storage: its grid is 6 x 2 slots of 64 (gap 8) per
  tab, tabs as glyphs (the slice glyphs), the picked item's card on the right (340 wide: name, one line, Use /
  Drop / Give). "Take out" disappears from it.
- Speed: nothing exists while the wheel is closed; while open it redraws only when the pick or the hover changes.

---

## 8. Building fronts and signs

**The kit exists** (`scripts/fronts/`): `Fronts.add(st, xf, size, kind, n, opts)` dresses one building box by its
lot kind from one number, `Signs.add(st, xf, kind, text, opts)` / `Signs.make(kind, text, opts)` make the six sign
families; everything, lettering included, is plain coloured triangles in the caller's `Props.vc_begin()` mesh, so a
district of fronts and signs is one draw. The parts are made in code (not Blender) so the map builder can vary
and merge them; the lab `tools/art_fronts_lab.tscn` shows every lot kind before and after in seconds. The text
below is the direction the kit follows.

**Proven in the game (11 Nov):** `--shot ext_art_fronts` (with `--yard`) stands a house and a shop as plain boxes
east of the ranch and dresses copies with the kit: `shots/full/art_fronts_game_sheet.png` (before / after),
`_close`, `_street`, `_shop_dusk`; it prints the triangles and the milliseconds per front. Lessons for builders:
lettering is made letter by letter and cached per font (whole-line TextMesh lost touching letters and printed
ERROR lines); give `wall_h` when the box has a roof on top (houses: 0.62 of the height by default); a plain box
gets corner boards, plinth and eave board from the kit, a pack model (`facade: false`) keeps its own. Cost: the
first street 0.6 s (letters are made once per font), then about 7 ms per building. Night: set
`Fronts.glow_st = Props.vc_begin()` before a batch and call `Fronts.commit_glow(parent)` after it - the lit window
panes become one small emissive mesh per batch (same transform space as the batch's SurfaceTool).

### 8.1 Fronts: depth and character
A kit of front parts made by script (`art_src/scripts/build/front_kit.py` -> `assets/models/fronts/`), flat-shaded,
sized to the town modules already in the game (measure them first; the city kits run at scale 6.5):
porch (deck, posts, rail, steps; three widths), steps alone, awning (frame + striped cloth, three widths, cloth
colour by slot), window frame with sill and shutters, lit window pane for night, door surround with step and
lamp, chimney (brick, stone) with a snow cap, dormer, gable trim, gutter and downpipe, shop window bay with a
shelf (goods on it are the item models), roof ridge and snow guards, and yard things: woodpile, mailbox, bench,
barrel, crate stack, potted fir, sled, lantern post, picket fence, bins, bicycle.

Recipes (code, `scripts/ext/fronts/`), picked by a number made from the building's id so every player sees the
same house: **house** = porch or steps + frames on every window + chimney + two yard things + a mailbox at the
path; **shop** = fascia sign + awning + shop window with three goods + hanging sign + lamp + bench or crates;
**city block** = a shopfront band on the ground floor, one awning and one blade sign per bay; **ranch buildings
the players build** get the same parts as build pieces (the 26 new pieces of the design).
Speed: all front parts of a block are merged into one mesh (`scripts/static_merge.gd`), small parts hidden
beyond 120 m (`scripts/draw_lod.gd`). Nothing on or over a road, nothing floating: every part is placed from the
building's own door and wall positions, and the tour photographs twelve fronts for the check.

### 8.2 Signs: one maker, four kinds, signs as data
`SignKit.make(kind, text, glyph, shape, colours)`; every named place gets a row in `data/signs.gd`.
| Kind | Where | Look |
|---|---|---|
| Fascia board | shops in the towns | long framed board over the door, cream letters on a dark painted board (or ink on cream), two goose-neck lamps that light at night |
| Hanging sign | shops, inns, the bank | iron bracket + a wooden shape (round, shield, oval, plank, arrow, barrel end) with the place's glyph - the SAME glyph as its map pin - and its name |
| Neon | downtown: diner, cinema, arcade, casino | tube letters that glow through `Toon` emission on a dark box; three tones only (warm white, red, teal); no flicker |
| Country board | ranch gate arch, hunting grounds, road forks | planks on posts, painted or burnt letters, arrow boards with the distance |
Lettering: Fredoka bold on fascias, Patrick Hand on country boards, Mountains of Christmas only on festive ones.
Readable from 25 m: capitals at least 0.35 m tall on a fascia. Text is drawn once into a small picture per sign
and reused (no live text nodes on 200 signs). A hanging sign hangs at a fixed small tilt (no swinging: nothing
moves while idle).

---

### 8.3 Place signs of the new map (`scripts/fronts/place_signs.gd`, built with `--newmap` only)
One table, `DESIGNS`: every named place of `MapPlan.places()` gets a sign worthy of it - **neon** pylons for the fun
places of town (casino, cinema, arcade, gym, motel, radio, tuning, cave bar), **pylons** for businesses (FreshMart,
the car dealer and trailer yard, garage, both gas stations, butcher, furniture, the car park, the raceway and
dragway with a chequered band), **monuments** of stone for civic places (City Hall, the bank, clinic, library,
school, the castle, the airfield), **carved boards** under a little shingle roof with two lanterns for the country
(farms, the auction, the mill, sled hill, the range, the meadows with antlers on top), **arches** with string
lights (Christmas Market, the fun fair, the rink, the lodge, the campground), a railway name board for the station,
painted **fascia** and a hanging blade sign for the Main Street shops, a proud board at the ranch gate, and a
**turn-off board** with the distance where you leave the main road for the far places (castle, cave bar, raceway,
airfield, Hollowbrook - weathered, "road closed - keep out" -, the woods, the meadows). Ruins, the hidden house,
gift houses and landmarks get none. Placement: the lot's front edge (`front`, `face`), the building box for
fascia, the route from Old Town for turn-offs. Merged per district and 150 m square, plus one glowing mesh for
neon, bulbs and lanterns (night). `REPLACES` names, for each place, the old sign the place builders remove.
Pictures: `--shot ext_art_placesigns` (with `--newmap`) and the lab `tools/art_psign_lab.tscn`.
Lettering note: Mountains of Christmas is not used for 3D letters (some of its letters cannot be filled).

## 9. Car interiors and the driver's view
Art direction for the car-interior seat (`full/carint`); parts by script
(`art_src/scripts/vehicles/interior_kit.py` -> `assets/models/vehicles/interior/`):
- Dashboard in three widths (small car, sedan, truck) with a hooded cluster of two dials whose needles turn
  (speed, fuel: both numbers exist), vents, a glovebox line, a radio face; centre console with gear stick and
  handbrake; **steering wheel** in three styles (thin classic, three-spoke, big truck) as its own node that
  turns with the steering (wheel angle = steer x 135 degrees), with a column; bucket seats and a bench with
  headrests; rear bench; door cards with an armrest; floor; pedals; sun visors; a rear-view mirror with a plain
  sky-tone face (no real reflection).
- A table `data/interiors.gd`: car type -> which sizes, where the wheel, the eye and the seats are, trim colour
  taken from the car. The 13 kit cars and our 8 vehicles each get a row; the tour photographs each from the seat.
- **Driver's view on V** (chase -> bonnet -> cockpit): camera at the driver's eyes (`HumanBody.eye_local()`
  exists), 75 degrees, near plane 0.05, the mouse looks round 100 degrees each way and eases back, a little body
  sway from the suspension. Your own head is hidden (`set_first_person` exists); the hands hold the wheel with
  the two-bone arm pose that already exists for driving.
- **Traffic and parked cars**: no interior at all, only the dark cabin they have now and a driver's outline.
  The full interior is added when a player gets in and freed when the last one gets out; cars on the
  dealership floor keep theirs.

---

## 10. Production list (batches a helper can take alone; hours are for one helper who looks at every picture)

### Batch 1 - farm animals to the goat's bar (first, most visible)
| Job | What | Method | Hours |
|---|---|---|---|
| 1a | Hen, rooster, chick | write `birdlib.py` + three specs; clips of 2.4 | 3 |
| 1b | Duck + duckling, turkey + poult | `birdlib` specs | 1.5 |
| 1c | Pig + piglet | `quadlib` specs | 1.5 |
| 1d | Sheep + lamb, fleece shell that hides when shorn | `quadlib` specs + fleece surface | 2 |
| 1e | Kid goat into the game (the model exists), billy goat, four goat colour sets, the `appearance.coat` recolour (2.5) | the baby branch of `scripts/animal.gd` takes `<type>_young` as an animated body + 15 lines in `human_body.gd` | 1.5 |
| 1f | Calf; dairy / steer / bull colour sets on the pack models | `quadlib` young spec + colour sets | 1.5 |
| 1g | Horse tack: saddle, bridle, saddlebags; foal | attachments by script on the pack horse's bones | 1.5 |
| 1h | Bear | `quadlib` spec, flat-footed | 1.5 |
1a to 1d can run at once on four helpers; 1e needs nothing but the goat; all touch only their own spec file,
their own GLB in `assets/models/toon/ranch/`, one row in `HumanBody.MODELS` and one word in their data row.

### Batch 2 - game and predators with lying and carcass poses
| Job | What | Method | Hours |
|---|---|---|---|
| 2a | Doe and buck: rest, carcass, closed eyes; antlers as an item model | pack deer and stag; code holds the end of `Death`; antlers cut from the stag by script | 1 |
| 2b | Wolf, wild dog | pack wolf; husky with a dun colour set and thinner belly; same carcass rule | 0.5 |
| 2c | Boar | from the pig spec: wedge head, tusks, bristle ridge | 1 |
| 2d | Hare (SHOULD) | `quadlib` spec with a hop for `Walk` and `Gallop` | 1 |

### Batch 3 - the ranch's broken and mended set, item models, furniture (design 20.2)
Builders save sized stand-ins at `assets/models/full/<seat>/<name>.glb` and list them in
`docs/full/ART_MANIFEST.md`; art helpers replace the file at the SAME path and size (origin and footprint
unchanged) and tick the row. Method: `art_src/scripts/props/proplib.py` (to be written first, 1 hour: planks with
a little wobble, bevelled boxes, posts, sacks, roofs with holes, a shared colour table) or a pack model where
section 3 has one that fits.
| Job | What | Hours |
|---|---|---|
| 3a | Cabin with two roof holes + patches; barn as rubble heap and in three stages; coop with gaps | 3 |
| 3b | Mailbox fallen and standing, gate arch leaning and straight with its sign, bramble bed, well with winch, saw bench, toolbox chest, coffee tin, bedroll | 2.5 |
| 3c | Items: planks (bundle, pile in four heights), log and pile, stone pair and pile, feed sack and pile, bucket (empty, water, milk), jerry can, egg crate, poultry crate, lantern | 2.5 |
| 3d | Meat set: rolled hide, quarter bundle, parcel, crate of parcels, cooler box, three wrapped carcass sizes, butcher table, butcher post with straw | 2 |
| 3e | Stock trailer and flat trailer (ramp up and down); Grandpa's rusty paint for the pickup | 2 |
| 3f | The 12 cozy pieces: wood stove, sofa, armchair, rug x3, floor lamp, radio, cook stove, table, chair, pantry shelf, single bed, chest | 3 |
| 3g | Animal houses as staged structures: chicken house with run, pig house, small-stock shed, cow shed | 3 |
| 3h | Story props: tin box, photo, brass key, ledger, flight chart, plane-part crate, bell, clockwork, lens crate, the Star | 2 |

### Batch 4 - icons for every item kind (after or beside batch 3; no game needed)
| Job | What | Hours |
|---|---|---|
| 4a | Switch the six other icon places in `game_ui.gd` to `ItemIcon.for_item`; glyph file `ui_glyphs.gd` with the 36 glyphs | 2 |
| 4b | `tools/export_code_models.gd`; rows for all 73 current items (guns, toy gear, kits, fish, materials) | 2 |
| 4c | Rows for every new kind in `items_defs.gd` as its model lands (tools, meat, products, furniture, animals) | 0.2 each batch |

### Batch 5 - screens (the play-screen package)
| Job | What | Hours |
|---|---|---|
| 5a | `UiKit` (tokens, theme, parts) + pause menu as the first screen on it | 3 |
| 5b | Shop panel and backpack on the kit | 3 |
| 5c | Map screen (section 6) | 5 |
| 5d | Radial wheel (section 7) | 3 |
| 5e | Play screen layout, minimap restyle, key chips | 2.5 |
| 5f | Remaining panels ported (settings, help, bank, build, admin, the fun places) | 4 |

### Batch 6 - streets and cars
| Job | What | Hours |
|---|---|---|
| 6a | Front kit models | 4 |
| 6b | Front recipes on houses, shops, city blocks (merged, LOD) | 3 |
| 6c | `SignKit` + `data/signs.gd` for every named place | 4 |
| 6d | Interior kit + table for the 21 vehicles + cockpit view | 7 |
| 6e | Two planes by script (bush plane, biplane) with cockpits from 6d | 3 |

### Order of need
Batch 1 and 5a now; 2 with the hunting package; 3 as stand-ins appear in the manifest; 4 runs beside 3; 5b to
5f after 5a; 6 with the map. Every job ends with its pictures in `shots/full/`, a rebuild command in its file
header, new assets in `docs/ASSETS.md`, and a look at it IN THE GAME next to a pack model.
