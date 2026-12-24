# Character parts v2 ("plush toy" pass)

Built by `art_src/scripts/character/build_character_v2.py` (Blender 5.2, headless, fully procedural):

```
"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python art_src/scripts/character/build_character_v2.py
```

Flags: `--no-render`, `--no-export` (also skips sockets.json), `--fast` (half-res previews), `--only=front,34,side,back,b34,lineup,pose,sheet,combos,faces,eye`.
Previews: `art_src/renders/character/v2_*.png`. Scene: `art_src/character/character_v2.blend`.
`build_character.py` (v1) is superseded. Running it again would overwrite the v2 parts with v1.

Conventions are the same as v1. Each part's origin is its joint. Head-space parts have their origin at the neck joint, and eye, brow, mouth, blush and pompom have their own origins. Parts face +Z in Godot. Eye, brow and blush are left-side meshes: mirror the right one with `scale.x = -1`. Arm, leg, hand and shoe meshes are symmetric, so they are not mirrored, as before.

## What changed
- **Head**: a single smooth surface (implicit shape) with soft cheeks, a gentle chin, rounder back, small round ears and a button nose.
- **Eyes**: tall, glossy eyes. White sclera, coloured `iris`, dark `pupil`, two `shine` highlight dots, and a soft upper lid line (`dark`) with a small flick at the outer corner. All of it is in `eye.glb`, so blink (scale.y) still works.
- **Brows**: short, thick and rounded.
- **Mouths**: `smile`, `open` (dark plus a small `tongue`), `flat`, and the new **`grin`** (dark, `white` teeth and `tongue`). Every mouth follows the head surface.
- **Blush**: new `blush.glb`, one soft cheek disc.
- **Body**: bean-shaped torso with a soft belly. Preset B is more pear-shaped with narrower shoulders, so the code's `shoulder.x *= 0.92` still fits. Overalls have a rounded bib, a front pocket with a hem, two back pockets, chunky straps, big round `accent` buttons, a waistband and side buttons. The T-shirt has puffy sleeves with rolled cuffs. The Christmas sweater has a ribbed hem and roll collar, a white band with a `red` zig-zag, and snow dots.
- **Limbs**: thin "noodle" arms and legs. Every joint end is a matching hemisphere, so elbows and knees bend without visible gaps (see `v2_pose_test.png`). Hands are small mittens with a forward thumb. Shoes are chunky sneakers with a thick cream gum sole (`accent`, so white shoes still read against snow), a `white` rubber toe cap and laces, and a padded collar.
- **Hair**: chunky, rounded clumps instead of thin spikes. `spiky` (its side and back spikes come out just under the cap band, so caps never get poked), `short` (side-swept), `long` (thick locks that flip out at the ends, with bangs), `ponytail` (bouncy, split tip, bangs), `bun` (fluffy bun, bangs, temple wisps), new **`curly`** (bubbly curls, flat on top so every hat fits, puffy below the band) and new **`mohawk`** (one soft scalloped crest).
- **Hats**: `cap` (puffy crown, curved soft brim, front badge), `cowboy` (cattleman crease, pinched front, wavy rolled brim), `beanie` (ribbed, folded cuff, fluffy pompom), `santa` (fluffy rim, floppy cone, separate pompom as before), new **`hat_antlers`** (red headband, felt antlers and ears) and new **`hat_elf`** (curled tip, pointed cuff, bell baked in).
- **Facial hair**: chunky `mustache_classic`, a curled `mustache_handlebar`, and a fluffy cloud `beard_full`. **The beard now includes its own mustache**, so it is a complete Santa look on its own.
- **Glasses**: chunkier round frames. **The lens surface (`glass`) has been removed.** An opaque toon lens hid the eyes completely in-game. Each lens now has a small white `shine` glint stroke instead.
- `v2_sheet_hat_compat.png` shows every hair under every hat, rendered the way the game builds them. Nothing clips through.

## Sockets (`sockets.json`, all v1 keys kept)
The joints moved a little for the new proportions. Everything is read from the json, which the code already does:
pelvis 0.52, neck 0.90, shoulders ±0.18 / 0.835, elbow −0.19, wrist −0.175, hips ±0.078 / 0.52, knee −0.21, ankle −0.20 (feet at 0).
The head centre is 0.285 above the neck. Your `Fluff` pivot at 0.29 with a −0.29 part offset is still exact. Total height is about 1.48 m to the top of the head and about 1.55 m with a cap. The head is about 39 % of the height.
**New keys**: `blush_l_in_head`, `blush_r_in_head`, `version` (= 2) and `eye_visible_half_height`.

## Materials
New slot names: `iris`, `shine`, `blush`, `tongue`. I see you've already mapped them in `_colors()`.

## Still to change in code (2 small things)
1. **Pupils**: `_colors()` still has `"pupil": Color(a.eye_color)`. Iris and pupil are now both the eye colour, so the pupil disappears into the iris. Use a fixed dark colour:
   `"pupil": Color("#1d1a26"),`
   Nice to have: make `shine` emissive, e.g. `Toon.mat(c, 0.0, 1.0 if mname == "shine" else 0.0)` in `_add_part`, so the eye highlights stay white in shadow.
2. **Mohawk under hats**: the crest pokes through every hat except the antler headband. Swap it like the bun:
   `if appearance.hat != "none" and appearance.hat != "antlers" and appearance.hair in ["bun", "mohawk"]: hair_part = "hair_short"`.
   (`curly` needs no swap.)

Optional: the ragdoll capsules in `_segment_list()` are a bit fat for the noodle limbs. The json `collision_hints` has tighter values: arms r 0.04 / 0.03, legs r 0.046 / 0.044. The `glass` colour entry is now unused, but leaving it is harmless.

I checked both code changes on a copy of `character_rig.gd` in a throwaway Godot project, rendered with the real toon shader. All 36 GLBs load and keep their material names.

## Parts and triangles
Default character (cap + spiky, overalls, smile, 2× blush) = **13,984 tris** (budget 14k).
The exact current counts are always in `sockets.json["triangles"]`.

| part | tris | | part | tris |
|---|---|---|---|---|
| head | 1320 | | hat_cap | 1500 |
| eye (×2) | 780 | | hat_cowboy | 1820 |
| brow (×2) | 112 | | hat_beanie | 2048 |
| blush (×2) **new** | 84 | | hat_santa / pompom | 1592 / 288 |
| mouth_smile / open / flat | 132 / 232 / 84 | | hat_elf **new** | 2260 |
| mouth_grin **new** | 376 | | hat_antlers **new** | 1120 |
| hair_spiky | 1908 | | mustache_classic / handlebar | 360 / 528 |
| hair_short | 960 | | beard_full | 1184 |
| hair_long | 2904 | | glasses | 1116 |
| hair_ponytail | 1656 | | torso_tee_overalls / _b_ | 2644 / 2644 |
| hair_bun | 1456 | | torso_sweater | 3812 |
| hair_curly **new** | 3360 | | scarf | 968 |
| hair_mohawk **new** | 1624 | | upper_arm / lower_arm / hand | 524 / 140 / 316 |
| | | | upper_leg / lower_leg / shoe | 168 / 392 / 724 |
