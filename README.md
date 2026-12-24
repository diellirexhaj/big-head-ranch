# Big Head Ranch

A cozy, floppy co-op ranch game in the snow, for you and up to nine friends. Made with Godot.

![Big Head Ranch](marketing/steam/main_capsule_1232x706.png)

Grandpa Barnaby "Big Head" Thistle has been gone all winter and left you his run-down ranch. Patch the roof, catch the hens,
start the old pickup, and follow his trail across Evergreen Valley.

| | |
| --- | --- |
| ![Ranch, animals and stand](art_src/renders/farm/v2_scene.png) | ![Ranchers](art_src/renders/character/v2_lineup.png) |
| ![Animals and their young](art_src/renders/farm/babies.png) | ![Cars with Christmas kits](art_src/renders/vehicle_kits/dressed_close.png) |
| ![Party bus](art_src/renders/vehicles/partybus_front.png) | ![Map of Evergreen Valley](docs/full/img/map_plan_region.jpg) |

*These are pictures of the models and the map plan, not screenshots from the game.*

## What is in it

- **A ranch from zero.** Repair the cabin and the barn, saw planks, grow crops, raise hens, pigs, goats, sheep and cows, and pay off
  Grandpa's debt. One ranch and one wallet for everyone.
- **A story in nine chapters.** Where did Grandpa go? A journal, a gold arrow and Button the dog show the way.
- **Things are real things.** Planks, feed, crates, hens and furniture get carried, stacked, loaded on a pickup and driven home.
- **A valley of about 3 by 2 km.** Old Town, a newer city, a ring road, a castle, a lake, hunting grounds, an airfield and an empty town
  behind a chained gate. You can go into every building.
- **Cars, trailers and planes.** Drifts, burnouts, tuning, test drives, a race track and flying lessons.
- **Time off.** Ice fishing, a skating rink, boxing, an arcade, a pretend-money casino, and a cinema that plays your own films in sync.
- **Friends.** Up to 10 players, voice chat that depends on how close you stand, trading, and a shared radio.

## Play it

Download `BigHeadRanch-windows.zip` from [Releases](../../releases), unpack the whole folder and start `BigHeadRanch.exe`.
It needs 64-bit Windows and a graphics card with Vulkan.

- Windows may show a blue warning because the game is not signed: *More info*, then *Run anyway*.
- To play with friends over Steam, everyone needs Steam running and the same zip. The host reads out the six-letter code from the Esc menu.
  Steam shows the game as "Spacewar", its free test slot.
- Without Steam: *Host without Steam*, and friends use *Join by IP*. More in [How to host](docs/HOW_TO_HOST.md).

This is a playtest version. Known rough edges: starting a new ranch takes about 30 seconds, leaving to the main menu restarts the
game, and the new valley was tested with 4 players at once, not yet with 10.

## Controls

| | |
| --- | --- |
| Walk, run, jump | W A S D, Shift, Space |
| Use, talk, pick up, get in | E (hold it for chopping, sawing and hammering) |
| Tools, weapons, food, seeds | hold Q |
| Place what you carry | hold the right mouse button, R turns it, left mouse button puts it down |
| Snowball, shove, flop over, dance | left mouse button, right mouse button, F, B |
| Build menu, map, journal, backpack | T, M, J, I |
| "What now?" and help | H, F1 |
| In a car: handbrake, flip back over, seat view | Space, R, V |

The full list is in [HOW_TO_PLAY.txt](tools/HOW_TO_PLAY.txt).

## Open the project

1. Install [Godot 4.7.2](https://godotengine.org/download).
2. Clone this repository, open `project.godot` and wait for the first import, which takes a few minutes.
3. Press F5.

| Folder | What is in it |
| --- | --- |
| `scripts`, `scenes`, `autoload` | the game |
| `shaders` | the soft watercolour look |
| `assets` | models, sounds, music, fonts |
| `art_src` | the Blender scripts that build the models, and pictures of them |
| `docs` | [game design](docs/full/GAME_DESIGN.md), [map plan](docs/full/MAP_PLAN.md), [networking](docs/NETWORKING.md), [every asset and its licence](docs/ASSETS.md) |
| `marketing` | logo and store pictures |
| `tests`, `tools` | tests, and helper scripts written for the author's PC, so their paths need changing |

`tools/make_trailer2.sh` films and cuts a trailer from the game itself, with every cut on a beat of the music. It was made for the first,
smaller map: add `--oldmap` to the game's start options in the script.

## How it was made

Designed and playtested by [diellirexhaj](https://github.com/diellirexhaj). The code and the Blender scripts were written with Claude Code.
No AI-generated pictures, models or music: the game's own models are built by scripts, the rest comes from the artists in the
[credits](CREDITS.md).

## Licence

The game's code and its own models: [MIT](LICENSE). Music, sounds, fonts and third-party models keep their own licences, listed in
[CREDITS.md](CREDITS.md).
