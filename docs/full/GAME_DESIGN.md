# Big Head Ranch - the full version: game design

Written 2026-11-11 by the design seat (`full/design`) from `docs/FULL_VERSION_BRIEF.md`. This is the plan the
helpers build from today. Every item carries one of three marks:

- **[MUST]** - the game does not make sense without it. Built today.
- **[SHOULD]** - the owner clearly asked for it. Built today after the MUSTs of the same package.
- **[LATER]** - cut from today on purpose, with the reason. Not built today.

Money is written in dollars here; in code it is whole cents. One game day is 24 real minutes (one game hour is one
real minute); a night that everybody sleeps through is skipped, so a played day is about 16 real minutes.

Contents: 1 Summary (two pages) - 2 What the genre does - 3 What we have today - 4 The first hour - 5 Guidance -
6 Physical items, backpacks, storage, trading - 7 The ranch loop - 8 Animals - 9 Hunting and butchering -
10 Products, shops, selling - 11 Building and cozy homes - 12 Vehicles, trailers, dealership, planes -
13 Wild areas and predators - 14 The story - 15 After the ending - 16 Every place and its job - 17 Prices and
pacing - 18 Data, save, network - 19 Proposals - 20 Work packages - 21 Cut for later.

---

## 1. Summary (two pages, plain words)

### What the game is now
You and up to nine friends get a letter: Grandpa Barnaby "Big Head" Thistle has been gone a whole winter, and his
ranch is yours if you can bring it back to life. You arrive in his rusty pickup at a snowed-in, run-down ranch: a
cabin with holes in the roof, a barn that has fallen down, two lost hens, an overgrown field, a giant plot of land.
You repair, then you build everything else yourself. The ranch is the heart of the game and the most detailed place
in it. Everything else in the valley (shops, the bank, the dealership, the fun places, the wild country, the airfield,
the ruined town, the hidden mansion) exists to feed the ranch, to be fed by it, or to move the story on.

### What you do, minute to minute
- **Carry real things.** Planks, logs, sacks of feed, buckets, crates, hens, furniture and meat are objects in the
  world. You pick one up, carry it, put it down wherever you like, stack it, or load it on the pickup or a trailer.
  Heavy things (a deer, a stove) are dragged slowly alone or carried at full speed by two friends. Small things
  (seeds, eggs, tools, wrapped meat) go in your own backpack.
- **Repair and build.** Every repair and every building works the same way, learned in the first five minutes:
  see the outline, bring the materials, hammer it up. Friends hammering together are faster.
- **Wood, stone, water, feed.** Fell trees, saw logs into planks on Grandpa's saw bench, break rocks for stone,
  draw water at the well, buy or grow feed.
- **Animals.** Hens first, then pigs, goats, sheep, cows, later horses and bees. You buy them at the livestock
  market and bring them home yourself: hens in a crate on the pickup, big animals on a trailer (or pay a small fee
  and the dealer delivers next morning). Each kind needs a house you build, feed and water, and gives something:
  eggs, milk, wool, meat, honey. They breed and grow. Animals never die from neglect; they only stop producing.
- **Hunting and butchering.** In marked hunting grounds you hunt deer. The animal stays where it fell. With the
  knife you skin it, cut it into four quarters, carry the quarters home and cut them into wrapped meat on the
  butcher table. No blood, no gore: cloth, string and paper parcels. Farm animals can be sold alive or
  butchered the same way.
- **Sell and grow.** Every product has one best shop that pays full price; the journal's price page says which.
  You park at the shop's buying door and sell the whole load with one key. Townsfolk post orders ("12 eggs for the
  diner by tonight") that pay extra.
- **Make it home.** Build houses from many more pieces, then furnish them: beds, stove, sofa, rugs, lamps, a radio,
  Grandpa's photos on the wall. A cozy house gives a small "well rested" bonus. Any item can be set down as decoration.

### The story (our own, original)
Nobody knows where Grandpa Barnaby went. The valley has rumours: wolves, debts, a faceless company called
Northlight that is buying up land. You follow his trail one chapter at a time, and each chapter needs the ranch to
have grown a little:

| # | Chapter | Ranch milestone | Clue found | Place that opens |
|---|---|---|---|---|
| 0 | The Letter | arrive, find the tools | Grandpa's letter | the ranch |
| 1 | A Roof Before Dark | cabin repaired, first night | - | Old Town shops |
| 2 | First Feathers | six hens, first eggs sold | a late letter in the mended mailbox | diner orders, sawmill |
| 3 | The Barn Stands Again | barn rebuilt from your own planks | tin box under stall three: photo, key, torn ledger | livestock market (big animals), trailers |
| 4 | Tracks in the Snow | first big animal home, first deer butchered | Hattie the hunter's tale, the gate chain key | hunting grounds, butcher, Hollowbrook gate |
| 5 | Hollowbrook | the ranch earns its keep | the boys' Star plans, a flight chart, plane parts | the ruined town, the airfield |
| 6 | Wings | plane repaired with parts and ranch money | the flight log, an uncollected crate | flying, air deliveries |
| 7 | Starfall House | a "winter table" of ranch goods | Grandpa himself | the hidden mansion and its road |
| 8 | The Winter Star | the feast, three heavy parts hauled | - | the Star is lit; Hollowbrook wakes up |

The answer is warm, not dark. Barnaby and the reclusive millionaire Wendell Goldpine grew up together in
Hollowbrook, the town that emptied when the Goldpine dam stopped the mill forty winters ago. As boys they promised
to light the town's great Winter Star again. Wendell came back rich and ashamed, hid in his mansion, and has been
quietly buying the ruins (Northlight is him) to put the town back. Barnaby flew up to shout at him and stayed to
help. He wrote home every week; the letters piled up at the post office because the ranch mailbox was broken. The
ending is the valley's winter festival in Hollowbrook square with the Star alight, and Grandpa comes home to the
porch.

### After the ending (it never really ends)
Grandpa on the porch gives a small wish every morning. The order board at the post office always has three orders
the ranch can fill, plus one big weekly order. Air freight jobs pay for flying. Hollowbrook can be restored house by
house with your money and planks, forever visible on the map. The ranch earns stars (one to five on the gate sign)
that unlock better orders and special furniture.

### How nobody gets lost
- One **objective line** at the top left always says what to do, where, and why, in a few words, with a short
  checklist when friends can split up.
- A gold **arrow** in the world and a gold **route** on the minimap lead to it. A gold star **pin** marks it on
  the big map.
- The **journal** (J) has the story page in Grandpa's handwriting, today's chores, the orders, every clue found,
  short how-to pages that appear when you first meet a mechanic, and the price page.
- A hint shows once, when it matters. Nothing pops up twice, nothing nags, nothing has a timer that punishes.

### It stays cozy
You never die, and your animals never die of neglect. Predators live only in signed wild areas, can be scared
off with a horn, a flare or a row of lanterns (or shot, for a pelt, by those who hunt), and a "Peaceful wildlife"
switch makes them only watch. Hunger and sleep stay gentle. There is always
an easy way next to the hands-on way (delivery instead of a trailer, selling alive instead of butchering, the
truck seat instead of a bed).

### What gets built today, in one glance
**MUST:** run-down start and repairs; physical items with pickup-bed loading; saw bench, well and water; hens to
cows with houses you build; trailer, lead rope and delivery; deer hunting and step-by-step butchering of game
and of your own farm animals; wolves and wild dogs in their zones that can be scared off or shot for a pelt;
selling doors, price page and orders; the story engine with objective line, arrow, pin and journal; all nine
chapters playable to the ending; core furniture; hand-over between players; new save.
**SHOULD:** trade window, boxing ring, dealership test drive and sell-back, smokehouse, cheese, bees, horses,
boar and hare, wheelbarrow, home comfort bonus, many more build pieces and furniture, ranch airstrip, Grandpa's
dog, Hollowbrook restoration.
**LATER:** spoiling food, seasons, electricity and pipes, tractor field machines, tanning leather, skills,
pocket money, tumbling physics for items, hired hands.

There are eight work packages, six of which can start at once; they are in section 20, each with its files and
what "done" means.

---

## 2. What the genre does (in our own words)

Researched 2026-11-11 from the store page, player guides and forum threads of the published game the owner named.
Only mechanics are taken; no names, story text, map, UI or models.

- **Start:** you inherit a broken family ranch in a valley with little money, a small vehicle and a few tools; a
  short chain of first tasks (read a letter, find a tool chest, fix the vehicle, visit the shops, buy two hens,
  house and feed them, knock down the old house) leads into free play.
- **Hands, not menus:** goods are loose objects you carry, pile on the ground, load in a truck. Building is: pick a
  blueprint, place the outline, carry materials to it, done. Materials are planks (bought or sawn from your own
  trees), metal and concrete.
- **Animals:** hens, pigs, cows, goats, later sheep, horses and bees. All need feed and water. Hens lay on a clock;
  pigs breed and grow in a few days; cows are milked by hand or machine; horses are trained and resold; bees give
  honey. Large animals follow you and ride on a trailer or truck.
- **Hunting:** deer, bears and wolves in the woods; wolves are a danger. After a kill you cut meat with a knife and
  haul the pieces to sell. Farm animals are slaughtered for many more pieces than wild ones.
- **Processing:** meat into sausage and dried goods with simple machines; milk into cheese; all worth more.
- **Town:** a general store (animals, feed, seeds; buys goods), a hardware store (materials, tools, trailers), a
  car dealer, a gas station, a diner that buys food with daily specials, a hunter, a bank.
- **Vehicles:** cheap small cars to trucks, trailers that hitch by backing up, a tractor. Fuel is a real cost.
- **Co-op:** up to four, the host owns the save, money is shared.
- **What players complain about** (we design against each one): the economy is "solved" in three days and then
  there is nothing to do; unclear tutorial, objectives and shop texts; buying and collecting one by one; fiddly
  stacking; trailers that flip; animals that vanish or die without a reason; items lost on reload; days too
  short; an animal's state hard to read; an empty world with few people.

Our answers: a story and endless orders (nothing to do), the guidance system (unclear), piles and "sell the whole
load" (one by one), snapping stacks without tumbling physics (fiddly), a trailer that follows on rails and cannot
flip (flips), animals that never die and a status card on every animal (vanish, hard to read), items saved by the
host as plain rows (lost), nights skipped by sleeping (short days), a valley full of named people (empty).

---

## 3. What we have today: have / weak / missing

From reading `autoload/game.gd`, `data/defs.gd` and every seat in `scripts/ext/` on 2026-11-11 (master `44a5d8e`).

| Mechanic | Today | What the full version does |
|---|---|---|
| Run-down start, repair of broken buildings | MISSING (the ranch starts finished) | New start layout; repairs reuse the staged-building flow (mark, bring, hammer) |
| Staged buildings (mark out, bring, hammer) | HAVE (8 structures, `scripts/ext/build/`) | Keep; add 12 structures; repairs are pre-marked sites |
| Snap pieces, fences, gates, paint | HAVE (13 pieces, 3 looks, 600 max) | Keep; add about 20 pieces |
| Furniture, decorating indoors | MISSING (11 outdoor decor kits only) | New: furniture as placeable items with uses |
| Tools in the hand | WEAK (flash for a moment; only guns and toy gear stay held) | Tools owned by the ranch, picked on the radial wheel, auto-used on E |
| Tree felling | HAVE (land seat: axe, stump, rocks, 9 parcels) | Keep; trees drop logs as objects |
| Logs to planks | MISSING (trees give "wood" directly) | Saw bench on the ranch, sawmill in the valley |
| Stone | HAVE (rocks on parcels, hardware store) | Keep |
| Water | WEAK (well waters crops; animals need no water) | Bucket, well, water trough per animal house, hand pump |
| Feed | HAVE (one feed item fills a pen trough for a day) | Keep; scales with herd size |
| Crops and fields | HAVE (36 plots, 5 crops) | Keep; beds start overgrown and are cleared |
| Hens, ducks, turkeys, pigs, sheep, goats, cows | HAVE (7 species, products, breeding, babies) | Keep; add water, houses you build, status card |
| Horses to ride, bees | MISSING | SHOULD |
| Fixed pens | HAVE (3 fixed rectangles) | Replaced by animal houses with their own yard, placed by the players |
| Buying animals | HAVE (appear in the pen at once) | Animals wait at the market yard; you bring them home |
| Selling animals alive | WEAK (grown pigs and turkeys only) | Any animal, at the market |
| Slaughter, butchering, meat | MISSING | New: carcass, skin, quarter, table cuts, butcher shop |
| Hunting wild animals | MISSING (wildlife is scenery; one bear to chase off) | Deer (MUST), boar and hare (SHOULD) in hunting grounds |
| Guns, range | HAVE (9 guns, host-checked shots, range) | Keep; guns can now take game in hunting grounds |
| Predators by area | WEAK (one bear) | Wolves, wild dogs, the bear, each in a signed zone |
| Carrying | WEAK (one item string per player; X deletes it) | Physical items: put down, pile, place, load |
| Truck loading | WEAK (a number of crates per vehicle) | Visible slots in the bed and on trailers |
| Trailers, hitch | MISSING | Stock trailer and flat trailer (MUST), big trailer (SHOULD) |
| Fuel | HAVE | Keep; jerry can as an item |
| Car dealership | HAVE (buy from a panel) | Test drive, sell-back, trailers on the lot (SHOULD) |
| Planes, airfield | MISSING | Planes seat builds flight; this document gives it its purpose |
| Shared wallet and storage | HAVE | Keep |
| Own backpack | HAVE (3 or 6 slots) | Keep; 6, 9, 12 slots; holds all small items |
| Giving and trading between players | MISSING | Hand-over (MUST), trade window (SHOULD) |
| Story, chapters | MISSING (8-step tutorial, 5 fixed holiday jobs) | Story engine, 9 chapters, data-driven |
| Objective line | WEAK (a tutorial line and a jobs list) | One objective line with why and checklist |
| World arrow, minimap route | HAVE (nav seat, local) | Keep; the story drives it |
| Map pins and filters | WEAK (labels only) | Built by the play-screen package; story supplies pins |
| Journal | WEAK (J task picker) | Journal with Story, Chores, Orders, Notes, How-to, Prices |
| People to talk to | WEAK (4 NPCs with one-liners) | Talk cards with 2-4 lines and a portrait name; 12 named people |
| Orders, contracts | WEAK (fixed jobs) | Order board with generated orders |
| Interiors | WEAK (walk-in shops) | Map and interiors packages; ranch homes are built by players |
| Boxing | WEAK (gloves, knock-overs) | A ring with rounds (SHOULD) |
| Needs (hunger, energy) | HAVE (gentle) | Keep; cooking and comfort add small bonuses |
| Bank, savings, loan | HAVE | Keep; the ranch debt becomes a calm long goal |
| Seasons switch | MISSING | LATER (snow stays a switch, `g_snow`) |

---

## 4. The first hour, minute by minute [MUST]

The game starts on day 1 at 07:00. Night falls at 21:30, so the first evening comes about 14 real minutes in:
"a roof before dark" is a real little race with no penalty (if the roof is not done you can nap in the pickup).
Start state: wallet $250; ranch debt $10,000 (no interest, no deadline); the rusty pickup at the gate with a
quarter tank; nothing in storage; no animals owned (two of Grandpa's hens run loose).

What the player sees on arrival: snow, a leaning gate arch with the sign "BIG HEAD RANCH" hanging by one chain, a
drive under drifts, the cabin with two dark holes in its roof and a cold chimney, the barn as a heap of beams, a
coop with its door off, bramble where the field was, forest all round, and far behind, the mountains.

### Alone

| Minute | Objective line on screen (what) | Where the arrow points | Why (small line) | What it teaches |
|---|---|---|---|---|
| 0:00 | Read Grandpa's letter | the letter opens by itself | - | the story voice |
| 0:45 | Walk up to the cabin | cabin porch, 60 m | "See what is left of the place." | walking, the arrow; passing the barn and coop shows a one-time label on each |
| 2:00 | Look inside: take the coffee tin | shelf in the cabin | "Grandpa always kept a little money there." (+$350) | E to interact, money |
| 2:30 | Open Grandpa's toolbox | chest by the stove | "You will need tools." Gives hammer, axe, knife, 2 buckets, 4 bedrolls | the radial wheel (hold Q) |
| 3:30 | Patch the roof: bring 6 planks (0/6) | the barn rubble, then the roof outline | "So you can sleep tonight." | pull planks from rubble (E), carry 3 at a time, add to an outline, hammer: the whole build loop |
| 6:30 | Mend the door and light the stove | door outline (2 planks), woodpile, stove | "Warm and shut." | carry a log, use furniture |
| 8:00 | Catch Pepper and Biscuit (0/2) | each hen in turn | "Two of Grandpa's hens are still here." | pick up an animal, carry, put down in the coop |
| 9:00 | Close the coop fence (0/3 gaps), fill feed and water | fence gaps, shed (half a sack of feed), well | "Hens lay when they are safe, fed and watered." | fence repair, the bucket, the well, troughs |
| 10:30 | Pour the fuel can into the pickup | jerry can in the shed, then the pickup | "Enough to reach town." | carrying to a vehicle, fuel |
| 11:30 | Drive to Old Town | route on the minimap | "Feed and more hens." | driving, the route line |
| 13:30 | Buy a sack of feed; buy 4 hens (crate) | general store, livestock market | "Six hens make a living." (costs $10 + $240) | shops, a crate in your hands, loading the pickup bed |
| 14:30 | Say hello at the diner | Chef Juniper | "She buys eggs." Gives the standing order: 12 eggs for $130 | talk cards, orders |
| 15:00 | Drive home | the ranch | "It is getting dark." | headlights come on by themselves at dusk |
| 17:00 | Let the hens out at the coop; go to bed | coop, then the cabin bed | "Sleep saves the game and skips the night." | unloading, sleeping. **Chapter 1 ends.** |
| 17:30 | (day 2, 06:00) Collect the eggs (about 8) | the coop | "Eggs every morning." | collecting into an egg crate |
| 19:00 | Fix the mailbox | the gate | "So the post can find you." Pip's van brings a late letter from Grandpa at noon | small repair, the first clue |
| 20:00 | Fell 3 trees in the woodlot (0/3) | nearest tree in the woodlot | "The barn needs planks." | axe, logs as objects |
| 24:00 | Saw the logs into planks (0/12) | Grandpa's saw bench by the shed | "One log makes four planks." | the saw bench, piles |
| 27:00 | Take 12 eggs to the diner | the diner's back door | "Your first order." **First earned money: $130** at about minute 30 | selling a load with one key, orders |
| 31:00 | Optional line: sell scrap at the hardware store; buy what you like | - | - | free choice. **Chapter 2 ends.** |
| 32:00 | Rebuild the barn: frame (planks 0/12, stone 0/6) | the barn outline | "Animals, storage and whatever Grandpa left there." | bigger staged building; the wheelbarrow in the shed carries 16 planks or 4 logs; the pickup can drive right up to the barn |
| 45:00 | Barn walls (planks 0/12), then roof (planks 0/10, $150 of fittings) | the barn | - | more trees, more sawing; clear a field bed and plant while planks pile up |
| 60:00 | Look under stall three | inside the barn | "The letter said so." | **the first real clue; chapter 3 ends at about minute 60-70** |

By minute 60, alone: cabin and coop repaired, six or more hens, a field bed planted, the barn standing or nearly,
about $350 in the wallet, the first clue in hand. Total spent about $430, earned about $130 to $290 (eggs, scrap,
a second egg order).

### Four friends

The same chain, but every step that can be split shows a checklist and friends take a line each.

| Minute | What happens |
|---|---|
| 0:00 | Everybody reads the letter (each closes it for themselves). Walk up together. |
| 2:00 | Tin and toolbox (one press each gives tools to the whole ranch). |
| 3:00 | Checklist of four: "Roof 0/6 planks", "Door and stove", "Hens 0/2 and coop fence 0/3", "Fuel the pickup, fill water". One friend each. Hammering together counts double. |
| 7:00 | All done. Everybody into the pickup (two in the cab, two can sit in the bed). Drive to Old Town. |
| 9:30 | Town checklist: feed, hens, the diner, and "Look in at the hardware store" (a second axe, $35). |
| 12:00 | Home with daylight left: two fell trees, one saws, one clears a field bed and plants. |
| 14:30 | Dark. Beds: one bed in the cabin, the rest nap in sleeping bags by the stove (four bedrolls are in the toolbox chest). Night skipped when all are down. |
| 15:00 | Day 2: eggs, mailbox and letter, egg order to the diner by one friend (first earned money at about minute 22), the other three on the barn. |
| 35:00 | Barn up. Tin box found. Chapter 3 ends. Chapter 4 opens two lines at once: "Bring home your first big animal" and "Meet Hattie at the Outfitters". |
| 38:00 | Two friends rent the stock trailer at the livestock market ($25), buy two piglets ($120 each), lead them up the ramp, drive home, build the pig house (pre-cut kit for the first one: 10 planks, 4 stone). |
| 38:00 | The other two get the loaner rifle from Hattie, shoot three targets at her range, drive to Whitetail Meadows, take a deer, skin and quarter it together, load four quarters. |
| 52:00 | Quarters cut on the butcher table in the barn (it comes with the barn): 8 wrapped cuts. Hattie wants 4, the butcher buys 4 for $88. |
| 60:00 | Chapter 4 nearly done: pigs at home, first meat sold, Hattie's story heard. About $500 in the wallet (the eggs of three mornings went along on every town trip). |

### Rules that keep the first hour smooth
- Every first-hour material is on the ranch: the barn rubble holds 20 old planks, 8 stone and 15 scrap (chapter 1
  and the mailbox need 12 planks), the woodpile 6 logs, the shed half a sack of feed and a jerry can. Nobody has to
  buy anything before minute 13.
- The first town run cannot fail on money: feed and four hens cost $250; the tin and the wallet give $600.
- If a step's item is lost (a plank dropped in the woods), the source gives another. Story items cannot be sold,
  cannot be dropped off the map and return to the cabin table if left behind for a game day.
- A player who drives off to explore is not stopped. The objective line simply waits.

---

## 5. Guidance: nobody is ever lost [MUST]

### 5.1 The objective line
Top left, under the clock. Three parts, always in this order:

```
CHAPTER 1 - A ROOF BEFORE DARK                 (small tag, gold)
Patch the roof: bring 6 planks  (2/6)          (one line, ink, the biggest text on the play screen)
So you can sleep tonight.                      (why, small, grey)
  [x] Door and stove   [ ] Hens 0/2   [ ] Fuel (checklist, only when the step has parallel parts, 4 lines at most)
```

Rules for the text (the story package's test checks them): the line starts with a verb, has at most 60 letters,
names the thing and the place; the why has at most 60 letters; counts show as (n/m). The line changes with a soft
page-turn sound and a two-second gold underline, never a pop-up in the middle of the screen.

### 5.2 Arrow, route, pin
- The existing gold arrow, ground chevrons and goal beam (`scripts/ext/nav/nav_world.gd`) and the minimap route
  (`nav_hud.gd`) follow the current story step by default. `NavExt.track(title, pos, id)` is already there.
- Every step has a target that is always computed: a named spot, the nearest object of a group (nearest tree,
  nearest loose hen, nearest plank pile), a friend who carries the needed thing, or a vehicle. If the thing the
  step needs is in your hands, the target switches to where it must go.
- A gold star pin on the big map and the minimap marks the story target; white dots are chores; a blue pin is the
  player's own pin (the play-screen package builds pins and filters; story gives it `StoryExt.pins()`).
- Each player may track something else (a chore, an order, a shop, a friend) from the journal or the map; "Back to
  the story" is one key press (H, see 5.5).

### 5.3 The journal (J)
Cream paper, ink, one gold accent, built in code like the rest of the UI. Six tabs:

| Tab | Shows |
|---|---|
| Story | The chapter title, a few lines in Grandpa's handwriting, the steps of the chapter with ticks, "Show me" on the open step. Finished chapters stay as pages to leaf back through. |
| Chores | Read from the real state, sorted by urgency: houses with empty feed or water, products ready, beds to water or harvest, animals ready to sell, buildings waiting for material. Each row has "Show me". |
| Orders | Open orders (who, what, pay, by when), "Show me" to the buyer. |
| Notes | Every clue found (letters, photos, the ledger pages, the flight chart) to read again. |
| How-to | A half-page per mechanic, added the first time you meet it: Carrying, Building, Sawing, Hens, Water, Trailers, Hunting, Butchering, Selling, Orders, Flying. Four numbered lines each. |
| Prices | Every product the ranch has made so far: what it sells for and the one shop that pays full price. |

### 5.4 Hints never nag
- A hint is one line at the bottom ("Hold Q to choose a tool") shown the first time its trigger happens, for six
  seconds or until done. It is stored per player and never shown again. Settings has "Show hints again".
- No hint repeats on a timer. If a story step has not moved for three real minutes and the player is within 150 m
  of the target, the arrow pulses once. That is all.
- Nothing in the story has a time limit. Orders have a "by" time, and a missed order just goes away.
- Prompts are always "E - verb the thing" ("E - Add planks (3)"). A red prompt says why not in five words
  ("Needs 2 more stone").

### 5.5 "What now?" (H)
One key press shows a small card for five seconds with three lines, each clickable: the story step, the most
urgent chore, the best-paying thing to sell right now. Pressing H twice tracks the story step again.

### 5.6 Friends and late joiners
- The story belongs to the ranch: one shared chapter and step, decided by the host. When a friend finishes a part,
  everyone sees a small line ("Mira patched the roof - 6/6").
- Any player may do any part. A step's talk card or clue is shown to whoever triggers it and is added to
  everybody's Notes.
- A friend who joins late gets a "The story so far" card (three lines made from the finished chapters, plus the
  current objective) and their arrow points at the current step. Personal hints start fresh for them.
- The host's pause menu has "Story: replay last talk" and, for the owner's panel (F10), "Skip step" and "Go to
  chapter".

---

## 6. Physical items, backpacks, storage, trading

### 6.1 One rule
Anything you can hold can be put down anywhere and picked up by anyone. Items do not tumble: they are set down
upright where you point, snap onto piles of their own kind, and sleep there. This is what keeps ten players
smooth and items from being lost. [MUST]

### 6.2 Three sizes

| Size | How it is carried | Examples |
|---|---|---|
| **Small** | In your own backpack (6 slots at the start; 9 and 12 from Cozy Threads). Stacks. Use from the radial wheel. | seeds (20), eggs (12), wrapped meat cuts (12), food, ammo, keys, scrap (10), antiques, clue items, honey jars (6), cheese wedges |
| **Hand** | In both hands, one thing at a time, normal walking speed, no sprint with it. | bundle of planks (up to 3), log, 2 stone, 2 metal sheets, feed sack, bucket, jerry can, crate of goods, poultry crate, a hen, meat quarter, hide, hay bale, chair, lamp, rug, small furniture |
| **Heavy** | Alone: dragged at 40% speed. Two players (second presses E on it): carried at full speed. Or by wheelbarrow, pickup, trailer. | deer or pig carcass, stove, bed, sofa, wardrobe, barrel, the three Star parts, a plane part crate |

Too big to carry at all: live big animals (they walk on a lead rope), vehicles, trailers.

### 6.3 What you can do with a held item [MUST]
- **X** - put it down at your feet (it lands on the ground, a table, a truck bed, whatever is below).
- **Hold right mouse** - a ghost shows where it will go, up to 4 m away; **R** turns it; **left mouse** places it.
  Furniture snaps to walls and to a half-metre grid indoors.
- **E on a pile of the same kind** - adds to the pile. E on a pile with empty hands takes one hand-load.
- **E at a pickup bed or trailer** - loads it into the next free slot. E on a loaded item takes it out. "Unload all"
  (hold E at the tailgate) sets the whole load down as piles behind the vehicle.
- **Z** - stash a small item in the backpack (as today).
- **G on a friend** - hand it over (6.6).
- **E at a storage door** (barn, pantry shelf, chest, cold box) - into the ranch storage.

Keys named in this document that are new (Q wheel, G give, H "What now?", right mouse to place) are proposals:
the play-screen package has the last word, and every key is an InputMap action registered in
`autoload/settings.gd`. E, T, J, M, I, Z, X, Y, R keep today's meaning (X now sets down instead of deleting).

### 6.4 Piles and pallets [MUST]
Same-kind items snap into one pile object with a count: planks up to 40, logs 12, stone 30, metal 30, feed 10,
crates 9 (3 by 3). A pile is one object for the game and one draw. A building site or repair takes material from
any pile within 30 m by itself (and from the barn storage if the barn is within 30 m), so material is hauled to
the site once by vehicle, not carried piece by piece.

### 6.5 Vehicle beds [MUST]
Each vehicle has visible slots (the pickup 6, see section 12). One slot holds: 8 planks, or 2 logs, or 6 stone, or
6 metal, or 2 feed sacks, or 1 crate, or 1 poultry crate, or 1 piece of small furniture, or 1 meat quarter (2 per
slot with the cooler box). Heavy items take 2 slots. What is in the bed is seen by everyone and rides with the
vehicle; nothing falls out.

### 6.6 Shared and personal

| Shared by the whole ranch | Personal |
|---|---|
| The wallet, the ranch debt, bank savings | Your backpack and what is in it |
| Ranch storage (one pool, opened at any storage door on the ranch) | What you hold in your hands |
| Tools (bought once, everybody has them on the wheel) | Guns in your hands, your outfit |
| Animals, buildings, vehicles, trailers, furniture | Your bed (where you wake up), hunger and energy |
| Story progress, orders, ranch stars | Your hints, your tracked target, your map pin |

### 6.7 Trading between players
- **Hand over [MUST]:** look at a friend within 2.5 m and press G: "Give Mira the crate of eggs". She sees
  "E - take it from Tom" for five seconds. Hand items go to her hands (if free), small items to her backpack.
- **Trade window [SHOULD]:** hold G on a friend: both see one paper with two columns. Each puts up to six
  backpack stacks on their side; both press "Shake on it"; any change clears both ticks. Items only (money is
  shared).
- **Leave it for a friend [MUST]:** put anything down; anyone can take it. The label reads "Crate of eggs (from
  Tom)" for a minute.
- **Pocket money [LATER, proposal]:** see section 19.

### 6.8 What is not a physical object, and why
Money, ammo counts, seeds once in a seed bed, fuel in a tank, water in a trough, the contents of the ranch storage
(counts in a list; taking something out gives you the object). Reason: thousands of loose eggs would cost speed and
nobody wants to carry each one.

---

## 7. The ranch loop

### 7.1 The ranch as a place [MUST]
What the map package must give the ranch (it owns the exact numbers; this is the brief for it):
- **A giant plot**, at least 320 m by 280 m of ranch land (today: 100 by 116), fenced by an old rail fence with
  gaps, forest behind it on three sides, the county road and the gate on the fourth.
- **Home yard** (about 60 by 60 m, clear at the start): cabin, porch, well, tool shed with the saw bench, woodpile,
  mailbox at the gate, the gate arch, a parking pad.
- **The old foundations** (things that stand broken at the start): the collapsed barn 40 m from the cabin, the old
  coop 25 m from the cabin, the first field block (four overgrown beds of six plots).
- **Open land for the players' own layout:** at least four flat meadows of 40 by 40 m or more (animal houses with
  yards, new houses, barns), named on the map: Barn Meadow, Creek Pasture, Hill Top (the best view, for a big
  house), Far Meadow (a flat strip 240 m by 30 m kept free for the ranch airstrip).
- **Woodlot:** at least 120 trees on the plot itself, plus the wild parcels beyond the fence (the land seat's
  nine parcels, re-laid around the new plot).
- **A creek or small pond** on the plot (cozy, later fishing, ducks).
- Distance by road to Old Town: 1.0 to 1.6 km (about two minutes in the old pickup).

Spots the story and chores refer to by name (the map package keeps them in one table, `RanchSpots`):
`gate, mailbox, cabin_door, cabin_bed, cabin_stove, cabin_shelf, toolbox, roof_hole_1, roof_hole_2, well, shed,
saw_bench, woodpile, barn_site, barn_stall_3, coop_site, coop_gap_1..3, field_block_1, woodlot, far_meadow,
porch_chair, parking`.

### 7.2 Repair [MUST]
A broken thing shows a soft amber outline of what is missing. Repairs use the staged-building flow that exists
(`BuildExt` `build_bring`, `build_hit`): bring the listed material, then hammer. They are pre-marked sites placed
by the new start, with no "mark out" fee.

| Repair | Material | Hammer blows | Gives |
|---|---|---|---|
| Cabin roof (2 holes) | 6 planks | 12 | sleeping indoors, the stove keeps warm |
| Cabin door | 2 planks | 4 | - |
| Coop fence (3 gaps) | 1 plank each | 2 each | hens stay in; the old coop holds 8 birds |
| Mailbox | 1 plank | 2 | the post arrives: letters and orders |
| Well winch (chapter 8 only) | 2 planks, 1 metal | 6 | hauls up the bell |
| Barn: frame | 12 planks, 6 stone | 20 | - |
| Barn: walls | 12 planks | 20 | - |
| Barn: roof | 10 planks, $150 | 20 | ranch storage, 4 stalls, the butcher table, the tin box |
| Gate arch and sign | 4 planks | 8 | the ranch star rating shows on the sign |
| Old pickup (optional, at Wrench & Wreath) | $400 | - | full engine power instead of 80% |

The cabin later gets replaced or extended with pieces if the players want; it can never be knocked down by
accident (demolishing asks twice).

### 7.3 Tools [MUST]
Tools belong to the ranch: once found or bought, every player has them on the radial wheel (hold Q; the
play-screen package builds the wheel). Pressing E on a thing uses the right tool by itself (tree: axe); the wheel
is for what you hold on purpose (hammer in build mode, knife, lead rope, gun, food, bare hands).

| Tool | From | Does |
|---|---|---|
| Rusty hammer | toolbox | repair, build, take down |
| Rusty axe | toolbox | fell trees (as today), split a log into 2 firewood |
| Knife | toolbox | skin, quarter, cut at the table |
| Bucket (a hand item, 2 at the start) | toolbox, hardware $8 | water from the well; milk from a cow |
| Spade and pickaxe | shed | stumps, brambles, rocks (as today) |
| Lead rope | livestock market, free with the first big animal | lead one big animal; with two ropes, two |
| Steel hammer | hardware $60 | each blow counts as two |
| Steel axe | hardware $35 for a second axe, $90 for the steel one | trees fall in half the blows |
| Hand saw frame for the saw bench | on the bench | logs into planks |
| Chainsaw [SHOULD] | hardware $450 | trees in a quarter of the time; needs fuel from a jerry can |
| Loaner rifle, then your own | Hattie; Outfitters from $260 | hunting |
| Air horn, flare pistol | Outfitters (exist) | scare predators |

### 7.4 Wood and planks [MUST]
1. Fell a tree (land seat, as today). It drops **2 to 4 logs** as hand items on the ground (today it gives "wood"
   straight to storage; that changes).
2. Carry or cart logs to the **saw bench** (Grandpa's, by the shed; more can be built: 6 planks, 2 metal).
   E puts a log on; hold E for four seconds of sawing (a second player on the other handle halves it);
   **1 log gives 4 planks**, which slide onto a pile beside the bench.
3. Or drive logs to **Timberline Lumber Mill**: it saws a whole truckload at once for $1 a log, buys logs at $5
   and sells planks at $6.
4. Firewood: the axe splits a log into 2 firewood; a stove or smokehouse burns 1 firewood per 6 game hours of use.
   The cabin stove never goes out by itself during the tutorial.

In code the item `wood` stays and is shown as "Planks"; `log` and `firewood` are new.

### 7.5 Stone and metal
- Stone [MUST]: from rocks on the plot and parcels (pickaxe, as today) and from the hardware store ($9).
- Metal sheets [SHOULD]: hardware store ($10 each) or found in Hollowbrook. Used by tin roofs, stoves, the
  smokehouse, water tank, hangar. If the metal item is not built today, every recipe that lists metal takes
  2 stone instead.

### 7.6 Water [MUST]
- The **well** in the home yard fills a bucket (E, two seconds). A full bucket is a hand item.
- Every animal house has a **water trough**. One bucket fills it for one game day for up to 6 animals (two buckets
  for up to 12). Crops are watered as today (watering can or the stone well's "water all" pull).
- **Hand pump** [SHOULD] (structure: 4 stone, 2 metal, $80): placed next to a house, it keeps that house's trough
  full with no chore. This is the cozy upgrade everybody buys by day three.
- Water tower and pipes: LATER.

### 7.7 Feed [MUST]
- One **feed sack** ($10, general store or livestock market) fills a house's feed trough for one game day for up to
  6 animals, as water does. The shed's half sack covers day one.
- Wheat from your own field can be milled at the saw bench's neighbour, the **feed mill** [SHOULD] (structure):
  5 wheat give 1 feed sack.
- **Silo feeder** [SHOULD] (structure: 20 planks, 8 metal, $300): holds 20 sacks and keeps the troughs of every
  house within 25 m full.
- When feed or water is empty the animals stop producing and growing and show a small empty-bowl sign. Nothing
  else happens. When both are full they are "content", and content animals breed (as today).

### 7.8 Fields and crops
The crop system stays as it is (till, plant, water, harvest; carrot, potato, cabbage, winter wheat, Christmas
trees). Changes: [MUST] the first field block starts overgrown; each bed is cleared with the spade (3 presses per
plot, friends add up) before it can be tilled. [SHOULD] new field blocks can be placed on any flat ranch land from
the build menu ("Field bed, 6 plots": $40, no material). [LATER] tractor ploughing and big fields.

### 7.9 The daily rhythm (a played day is about 16 minutes)
Morning: collect eggs and milk, fill feed and water (two minutes with pumps and a silo, five without), check the
journal's Chores. Midday: one project (build, fell and saw, a town run with the day's goods, a hunt, a story
step). Evening: cook or eat, sit by the stove, bed. No chore is needed more than once a day.

---

## 8. Animals

### 8.1 Houses instead of fixed pens [MUST]
Today three fixed rectangles hold all animals. In the full version an animal lives in a **house that the players
build where they like**. A house is one staged structure whose outline includes its fenced yard, so placing it
places the whole pen. Each has a feed trough, a water trough, a gate and a status sign.

| House | Outline | Material | Plan fee | Holds | For |
|---|---|---|---|---|---|
| Old coop (repair) | fixed | 3 planks | - | 8 birds | hens, ducks, turkeys |
| Chicken house with run | 9 by 9 m | 14 planks, 2 stone | $60 | 12 birds | hens, ducks, turkeys |
| Pig house with yard | 9 by 9 m | 16 planks, 6 stone | $100 | 6 | pigs |
| Small-stock shed with paddock | 12 by 12 m | 20 planks, 6 stone | $140 | 8 | goats, sheep |
| Cow shed with paddock | 15 by 15 m | 30 planks, 10 stone | $240 | 6 | cows |
| Barn stalls (in the rebuilt barn) | - | - | - | 4 | any big animal |
| Stable with paddock [SHOULD] | 15 by 12 m | 30 planks, 8 stone | $300 | 4 | horses |
| Beehive stand [SHOULD] | 3 by 3 m | 6 planks | $40 | 1 colony | bees |

The first pig house is a pre-cut kit in chapter 4 (10 planks, 4 stone, no fee). If dynamic houses cannot be made
solid today, the fallback is four fixed foundations on Barn Meadow that are built up the same way; the table and
all texts stay the same.

### 8.2 Buying and bringing home [MUST]
Animals are bought at **Bramble Livestock Market** (the livestock shop grows a yard with pens and a loading ramp).
A bought animal waits in the market yard with your ranch's tag until you fetch it.

| Animal | How it travels |
|---|---|
| Hens, ducks, turkeys | A poultry crate (4 birds), a hand item, one slot in a pickup bed |
| Piglets, lambs, kids, and grown pigs, goats, sheep | Lead rope up the ramp into the pickup bed with the stock rack (2 animals; the rack is $120 at the market) or into a stock trailer (4) |
| Cows, calves, horses | Lead rope into a stock trailer (2) |
| Any | "Deliver it for me": $20 for birds, $40 per big animal; they stand in the right house at 06:00 next morning. Needs a house with room. |

Lead rope: E on your animal "Lead"; it follows two metres behind; walk up the ramp; E at the trailer "Load".
At home: park within 20 m of a house with room and hold E at the tailgate "Unload": the animals walk into that
house by themselves. No house with room: they stand tied to the trailer and the objective line says what to
build. An animal on a lead can also simply be walked home.

### 8.3 Every animal [MUST unless marked]

| Animal | Buy | Gives | How often | Grows up in | Sells alive | Butchered |
|---|---|---|---|---|---|---|
| Hen | $60 | 1 egg | every 6 h | 2 days (chick) | $35 | 1 dressed bird ($45) |
| Duck | $90 | 1 duck egg | every 8 h | 2 days | $55 | 1 dressed bird ($70) |
| Turkey | $80 poult | - (raised for sale) | - | 1 day | $220 grown | 1 dressed turkey ($290) |
| Pig | $120 piglet | - (raised for meat) | - | 2 days | $300 grown | 16 pork cuts, 1 hide (about $410) |
| Sheep | $180 | 1 wool | every 12 h | 2 days | $125 | 4 mutton cuts, 1 hide (about $120) |
| Goat | $250 | 1 goat milk | every 8 h | 2 days | $180 | 4 goat cuts, 1 hide (about $120) |
| Dairy cow | $650 | 3 milk (bucket) | every 10 h | 3 days (calf) | $450 | 8 beef cuts, 1 hide (about $440) |
| Steer (beef calf; does not breed) | $400 | - (raised for meat) | - | 4 days | $950 grown | 24 beef cuts, 1 hide (about $1,210) |
| Horse [SHOULD] | $2,400 | riding, 2 saddlebag slots | - | 4 days (foal) | $1,700; home-bred $2,400 | never |
| Bees [SHOULD] | $150 colony | 2 honey jars | every 24 h | - | - | - |

- Needs: a house with room, feed and water each day. Petting (as today) speeds the next product by an hour.
- Breeding and babies: as today (content animals of one kind in one house, about 10 game hours, the mother rests
  two days, every species has a young model). Home-bred animals sell for a quarter more (as today).
- Money rule (a unit test checks it): only grown animals can be butchered, and buying a grown animal and
  butchering it at once always loses money. Meat pays for animals you raised or bred, not for a shopping trip.
- **Status card** [MUST]: looking at an animal shows its name, kind, age ("grown" or "2 days to go"), fed and
  watered ticks, "egg ready" or "milk in 3 h", and for raised animals "ready to sell". Answers the genre's most
  common complaint.
- Milking by hand (exists) now fills a bucket; pour the bucket into storage or a crate.
- Horses [SHOULD]: E to mount; walk, trot, gallop; they do not need a road and are quiet around wild animals; the
  "Horse Auction" already named on the map sells them once a week (LATER: the auction itself; today the market
  sells them).

### 8.4 Selling alive and the cozy choice [MUST]
Any animal can be led to the market ramp and sold alive (hold E at the dealer). Any animal can be marked "Keeps"
on its status card (a small heart): it can then not be sold or butchered by mistake. Named animals are "Keeps" by
default.

### 8.5 Butchering farm animals [MUST]
Only at the **butcher post**, a ring and a clean straw bed beside the barn's butcher table (it comes with the
rebuilt barn; a separate Butcher Shed structure is a SHOULD). Lead the animal there, press and hold E for two
seconds on "Butcher (cannot be undone)". The screen dips to black for half a second with a soft thump; when it
returns the animal lies still on the straw as a carcass. From there the steps are exactly those of section 9.3:
skin, quarter, cut at the table. A farm animal gives more pieces than a wild one: a pig 16 cuts and a steer 24
against a deer's 8. Birds are plucked instead of skinned (one hold of E) and become one "dressed bird". No blood
anywhere.

---

## 9. Hunting and butchering

### 9.1 Where and what [MUST: deer; SHOULD: boar, hare]
Game lives only in **hunting grounds**, marked on the map with antlers and at their roads with a wooden sign.
Today's wandering scenery animals near towns stay scenery and cannot be hurt.

| Ground | Game per game day | Predators | Reached |
|---|---|---|---|
| Whitetail Meadows (near the ranch) | 5 deer, 4 hares | none | dirt road, 3 minutes from the ranch |
| Bear Woods (exists) | 3 deer, 2 boar | the bear | as today |
| Wolf Ridge (north, on the way to the mansion) | 4 deer, 2 boar | a wolf pack | from chapter 5 |

- Herds are counted by the host and return at 05:00, so hunting pays well but is not endless in a day.
- Deer graze in groups of two or three, lift their heads when a player is within 45 m in the open (25 m if
  crouched or behind trees), run at 30 m, and settle again 120 m away. A hit to the body with a rifle takes two
  shots; a careful shot to the front third takes one. Boar take three and run at you once (you tumble; no harm).
  Hares take one.
- Only the nine real guns count; toy gear does nothing to game. No hunting from a moving vehicle. No shooting
  farm animals or pets (shots pass through them, as today).
- Wolves and wild dogs in their zones can be shot too: a pelt, no meat (section 13.4).

### 9.2 The carcass stays [MUST]
A felled animal becomes a carcass object exactly where it fell (synced, saved, visible to all, on the map as a
small marker for the hunter's group). It stays for two game days. It is a heavy item: drag it, carry it as two, or
load it on a pickup (2 slots) to butcher at home.

### 9.3 Butchering, step by step with the knife [MUST]
All steps are "aim at the glowing line and hold E"; each line takes 1.5 seconds; two players can work on different
lines of the same carcass at once. The carcass changes its model at each stage. There is no blood and no red:
the skinned stage is a pale cloth-wrapped shape, quarters are bundles tied with string, cuts are brown paper
parcels with a stamp of the animal.

| Step | Where | What you do | What you get |
|---|---|---|---|
| 1. Skin | at the carcass, anywhere | 3 lines (back, belly, legs) | 1 rolled hide (hand item) |
| 2. Quarter | at the carcass, anywhere | 4 lines (one per quarter) | 4 quarters (hand items); antlers from a buck (small item, also decoration) |
| 3. Cut | at a butcher table | put a quarter on the table (E); one line per cut (see the table below) | wrapped cuts (small items) |
| 4. Pack | at the table or storage | E with cuts in the backpack | a crate of 12 cuts for the trip |

Shortcuts for those who do not want every step: the butcher in town buys whole quarters (at about 80% of the cuts'
worth) and whole carcasses delivered on a pickup (at about 60%).

| Animal | Quarters | Lines (= cuts) per quarter | Cuts in all | Other |
|---|---|---|---|---|
| Hare [SHOULD] | - | - | 1 dressed hare | 1 small pelt |
| Deer | 4 | 2 | 8 venison | hide, antlers (bucks) |
| Boar [SHOULD] | 4 | 2 | 8 boar meat | hide |
| Sheep, goat | 4 | 1 | 4 | hide |
| Dairy cow | 4 | 2 | 8 beef | hide |
| Pig | 4 | 4 | 16 pork | hide |
| Steer | 4 | 6 | 24 beef | hide |
| Wolf, wild dog (13.4) | - | - | no meat | pelt (step 1 only) |

### 9.4 Keeping and cooking meat
- It is winter: meat keeps. Cuts and quarters can lie in the ranch storage, a cold box, a crate, a truck. No
  spoiling today [LATER: spoiling arrives with the seasons; the cold box becomes necessary in summer].
- **Cold box** [SHOULD]: a furniture chest that opens the ranch storage and shows the meat inside as parcels.
- **Cooking** [SHOULD]: at a cook stove, E with a cut: a "grilled steak" in 30 seconds (hunger +70, energy +10);
  with a cut and two vegetables: a "ranch stew" (hunger full, the Cozy bonus for the day; the diner buys stew at
  $40).
- **Smokehouse** [SHOULD] (structure: 16 planks, 6 stone, 4 metal, $160): hang up to 12 cuts, add 1 firewood,
  four game hours later they are smoked cuts worth 60% more.

---

## 10. Products, shops and selling

### 10.1 How selling works [MUST]
- Each shop that buys has a **buying door** (a marked pad at the back or side). Park there or walk up with goods:
  the prompt lists what they take and the sum; hold E to sell everything they buy from your hands, backpack, the
  vehicle's bed and its trailer at once. A paper receipt lists what went and for how much.
- Each product has **one best shop** that pays the full price in section 17. The ranch stand at your gate takes
  anything from storage at 60% (75% with the market stall, as today). The Ranch Goods Stall in town (exists) sells
  at your own price over the day.
- **Specials** [SHOULD]: each morning the diner and the butcher each name one product they pay 1.5 times for
  today (shown on the Prices page and on a chalkboard at the door).
- Shops still sell from daily stock delivered at 04:00 (as today).

### 10.2 Processing [SHOULD]

| Station | Built from | In | Out | Time |
|---|---|---|---|---|
| Saw bench | 6 planks, 2 metal | 1 log | 4 planks | 4 s of sawing |
| Butcher table | 6 planks | 1 quarter | cuts | per line |
| Smokehouse | see 9.4 | 12 cuts + 1 firewood | 12 smoked cuts | 4 game hours |
| Cheese press and rack | 8 planks, 2 metal, $60 | 3 milk (or 3 goat milk) | 1 cheese wheel | 6 game hours on the rack |
| Feed mill | 8 planks, 4 stone | 5 wheat | 1 feed sack | at once |
| Cook stove | furniture, $180 | see 9.4 | meals | 30 s |
| Honey: none needed | - | hive | jars | - |

### 10.3 The shops (names are our own; those marked "exists" are in the game today)

| Shop | Sells | Buys at full price |
|---|---|---|
| Holly's General & Seed (exists) | seeds, feed, buckets, egg crates, jerry can, lamp oil, small furniture | wheat, wool, honey, antiques, odd finds |
| Nailed It Hardware (exists) | planks, stone, metal, tools, saw bench kit, hand pump kit, paint, building kits | scrap |
| Bramble Livestock Market (grows from the livestock shop) | all animals, feed, lead rope, stock rack, poultry crates; rents the stock trailer; delivery | any animal alive |
| The Honest Cut (new: butcher, Old Town) | butcher paper (free), cooler box $90, knives | all meat cuts, quarters, carcasses, dressed birds, hides |
| Jingle Diner (exists) | meals | eggs, milk, potatoes, fish, stew; one daily special |
| FreshMart (exists) | groceries | vegetables, eggs, milk, goat milk, cheese, fish |
| Timberline Lumber Mill (named on the map today; becomes real) | planks, firewood; sawing service | logs |
| Bonk & Bramble Outfitters (exists) | guns, ammo, horn, flares, toy gear; the range | hides, antlers, pelts |
| Sleighway Motors (exists; becomes a real lot) | cars, trucks, tractor, trailers; test drives | your vehicles at 60% |
| Wrench & Wreath, Tinsel & Torque (exist) | upgrades, paint, tuning; restores the old pickup | - |
| Snowcap Gas (exists) | fuel, jerry cans | - |
| Cozy Threads (exists) | outfits, backpacks 6, 9 and 12 | wool (same price as the general store) |
| Tumbletop Toys (exists) | toys, decorations | antiques from Hollowbrook |
| Hearth & Home (new: furniture, Old Town) | all furniture and rugs, lamps, stoves | - |
| Northwind Airfield office (new) | plane fuel, flying lessons, the bush plane | air freight is paid here |
| Old Town Post Office (exists) | - | the order board is here |
| Old Town Savings and Snowcap Savings (exist) | savings, loans, the ranch debt | old coins |

---

## 11. Building and cozy homes

### 11.1 What stays
The build menu (T) with its tabs, the 3 m snap grid, three storeys, support rules, green and red ghost, paint, the
staged structures, joined fences and gates, host-decided, 600 pieces. Everything costs money, planks and stone as
today, taken from piles and storage within 30 m (section 6.4).

### 11.2 New pieces (today 13; the list below adds 26)

| Group | Pieces | Mark |
|---|---|---|
| Ground | stone foundation, porch deck, porch steps, gravel path, stone path, boardwalk | SHOULD |
| Walls | gable (triangle) wall, big window wall, double barn door, thin inside wall, inside door, chimney wall | SHOULD |
| Roof | porch roof on posts, tin-roof look for all roof pieces, chimney top, dormer | SHOULD (dormer LATER) |
| Inside | loft floor (half height), ladder | SHOULD |
| Outside trim | porch post, shutters, flower box, lantern hook | SHOULD |
| Fences | picket fence, dry-stone wall, hedge, wide gate (a trailer fits through) | wide gate MUST, rest SHOULD |

### 11.3 New structures (staged, each does something)

| Structure | Material | Plan fee | Does | Mark |
|---|---|---|---|---|
| Animal houses (section 8.1) | - | - | hold animals | MUST |
| Saw bench shelter | 6 planks, 2 metal | $20 | a second saw bench | MUST |
| Butcher shed | 12 planks, 4 stone | $80 | a butcher post and table away from the barn | SHOULD |
| Smokehouse | 16 planks, 6 stone, 4 metal | $160 | smoked cuts | SHOULD |
| Cheese room | 12 planks, 4 stone, 2 metal | $120 | press and rack for 4 wheels | SHOULD |
| Hand pump | 4 stone, 2 metal | $80 | keeps one house's water full | SHOULD |
| Silo feeder | 20 planks, 8 metal | $300 | keeps feed full within 25 m | SHOULD |
| Feed mill | 8 planks, 4 stone | $60 | wheat into feed | SHOULD |
| Storehouse | 24 planks, 8 stone | $150 | a second storage door anywhere on the ranch | SHOULD |
| Garage, two bays | 36 planks, 16 stone | $350 | home spot for towed vehicles and trailers; full tanks in the morning | SHOULD |
| Ranch airstrip (Far Meadow only) | 40 planks, 20 stone | $1,500 | planes can land and park at home; air freight starts from the ranch | SHOULD |
| The 8 existing structures | as today | as today | as today (the "stable" bonus now adds 4 stalls to the cow shed nearest to it) | keep |

### 11.4 Furniture: cozy interiors [MUST: the 12 marked *; SHOULD: the rest]
Furniture is bought at Hearth & Home (or found in Hollowbrook), comes as an item, and is placed with the place
ghost (section 6.3). It can be moved any time. Indoors it snaps to a half-metre grid and to walls.

| Room | Pieces (use in brackets) |
|---|---|
| Living room | *wood stove (warmth, the Cozy bonus), *sofa (sit), *armchair (sit), rocking chair (sit), *rug in three patterns, coffee table, bookshelf, *floor lamp (E switches it), wall clock, *radio (opens Ranch Radio), firewood rack, curtains, potted fir, framed photo (shows a story clue you found), mounted antlers, fish trophy, Christmas tree, stockings |
| Kitchen | *cook stove (cooking), *table, *chair (sit), counter, sink, *pantry shelf (ranch storage door), cold box (ranch storage, shows the meat), kettle, hanging pots, bread box |
| Bedroom | *single bed (sleep, sets where you wake), double bed, bunk bed (two sleepers), nightstand, *chest (ranch storage door), wardrobe (change outfit), mirror (character creator), quilt rack, bedside lamp |
| Bathroom | bath tub, wash stand (today's washing), towel rail |
| Porch and mudroom | bench, porch swing (two sit), coat hooks, boot rack, welcome mat, lantern, dog bed |
| Workshop and barn | workbench, tool wall, butcher table, crate shelf, hay stack, saddle rack |
| Den | desk with the ranch ledger (opens the journal's Prices and Orders), map board (pins of every clue), trophy shelf (cups from the raceway, range, arcade, boxing), piano (LATER) |
| From Hollowbrook only | grandfather clock, gramophone (plays the radio), school desk, rocking horse, old shop sign, brass lantern |

Sitting restores energy slowly. Prices in section 17.

### 11.5 Comfort [SHOULD]
A room is "indoors" when it has floor, walls on all sides and a roof. Every furniture piece has cozy points (1 to
5). Sleeping in a bed inside a home with 20 points or more gives **Well rested** (+20 top energy for the day); a
lit stove in the room adds **Cozy** (hunger falls 20% slower for two game hours). No bed, no home: you can still
sleep in a bedroll or the pickup, with no bonus and no penalty.

### 11.6 Power and water pipes [LATER]
Not worth it today: lamps and stoves simply work, the hand pump covers water. Wiring a ranch is a good later
feature with seasons.

---

## 12. Vehicles, trailers, dealership, planes

### 12.1 The starting pickup [MUST]
"Grandpa's Ranchhand": today's Bramble Ranchhand Pickup with a rusty paint, 80% engine, 6 bed slots, a tow hook,
a quarter tank. Seats four (two more can sit in the bed). It can be restored at Wrench & Wreath for $400 (full
power, 8 slots) and keeps a small brass plate "B. Thistle". It can never be sold.

### 12.2 Bed slots and towing

| Vehicle (today's names) | Slots | Tows a trailer |
|---|---|---|
| Grandpa's Ranchhand | 6 | yes |
| Bramble Ranchhand Pickup | 8 | yes |
| Bramble Flatbed Hauler | 14 | yes |
| Hauler Box Van | 16 (closed) | yes |
| Snowdrift Family Van | 10 | yes |
| Woolly Trail SUV | 6 | yes |
| Tumbleweed Tractor | 2 | yes, and keeps full grip on snow and mud |
| Comet sedan 4, Puddlejumper 2, others | as today | no |

### 12.3 Trailers [MUST: stock and flat; SHOULD: big]

| Trailer | Price | Holds |
|---|---|---|
| Bramble Stockman (stock trailer) | $1,800; rent $25 a day at the market | 2 cows or horses, or 4 small animals; or 8 slots of goods |
| Timberline Flatdeck (flat trailer) | $1,200 | 12 slots; heavy items; 8 logs lying long |
| Bramble Longhorn (big stock trailer) | $4,200 | 6 big or 10 small animals |

- **Hitch:** back up to within 2.5 m of the trailer's tongue; "E - Hitch" pulls it onto the hook. E at the hook
  unhitches; it stands on its jack wheel on any flat ground.
- **It cannot flip or jackknife.** The trailer follows the hook like a wagon on a rail: its angle to the car is
  limited to 60 degrees, it has no free physics of its own, and when you reverse a dotted line on the ground
  shows where its tail is going. Holding straight back backs it up straight. Top speed with a trailer is 15% lower.
- Trailers are saved like vehicles, rest when parked, and show their load to everyone.

### 12.4 Small haulers [SHOULD]
**Wheelbarrow** (one in the shed, more at $40): hold E on the handles to push; 2 slots or one heavy item.
**Horse** with saddlebags: 2 slots.

### 12.5 The dealership: Sleighway Motors [SHOULD]
A real lot with the cars standing in rows, a price board on each. E at a car shows its card (top speed, seats,
slots, tows or not) with three buttons:
- **Test drive (3 minutes, free):** a paper plate "TEST", a countdown on the play screen, a full tank; at 0:00 or
  more than 600 m from the lot the screen fades and car and driver are back at the lot.
- **Buy:** as today, the car is yours on the spot.
- **Sell:** drive your own vehicle onto the "We buy" pad: 60% of its price plus half of its upgrades.
Trailers stand on the lot too. The Tumbleweed Tractor is repriced from $8,000 to $3,500 so it is a real early
choice for hauling on the ranch. Field machines for it are LATER.

### 12.6 Garages
Today's Carport stays. The two-bay Garage (11.3) is the home spot for "tow home" and holds trailers.

### 12.7 Planes and the airfield: what flying is for
The planes seat builds flight and the airfield. This design gives it five jobs:
1. **The story [MUST]:** the mansion is on no road map; the first visit is by air (chapters 6 and 7).
2. **Air freight [SHOULD]:** the airfield office has two freight orders a day: carry 2 to 6 crates between strips
   (Northwind, Starfall, the ranch strip, the frozen lake) for $150 to $400. The best pay per minute in the late
   game, and it needs the ranch's own crates for some orders ("12 cheese wheels to Starfall").
3. **A strip on the ranch [SHOULD]:** build it on Far Meadow; land at home; friends ride along (the bush plane
   seats four and has 6 slots).
4. **Sightseeing [SHOULD]:** the whole valley from above with friends; the map fills in what you fly over.
5. **Reaching far places fast [LATER]:** more strips (castle, raceway).
Costs: the trainer "Barn Swallow" is lent free once repaired in chapter 6; fuel is three times a car's; the bush
plane "Snow Goose" becomes the ranch's at the ending; a second plane ($38,000) is LATER.

---

## 13. Wild areas and predators

### 13.1 Where [MUST]

| Area | Predators | When | Also there |
|---|---|---|---|
| The ranch, all towns, all roads, Whitetail Meadows | **none, ever** | - | - |
| Bear Woods (exists) | one bear | always | deer, boar |
| Wolf Ridge | a pack of 4 wolves | always, bolder at night | deer, boar, the road to the mansion |
| Hollowbrook, streets | 3 packs of 2 to 3 wild dogs | always | loot, story spots |
| Hollowbrook, clock tower end | the wolf pack visits | 21:30 to 06:00 only | the Star frame |

Each area has a wooden sign with a paw at every way in, is shaded on the map with a paw icon, and the play screen
shows a small paw while you are inside. Predators never leave their area (they turn back 40 m past the edge).

### 13.2 What they do
- **Watch** (within 60 m): stand, one howl or bark so you know. **Follow** (within 35 m): circle at 12 to 15 m for
  at least 8 seconds. **Lunge**: one animal at a time jumps; you tumble (two seconds), drop what you hold and lose
  15 energy. Never more than one tumble in six seconds per player. Then they back off and circle again.
- Nobody dies. At 0 energy you sit down dizzy and wake by your vehicle or at the area's gate with everything you
  had. Predators never touch farm animals (they cannot reach the ranch).
- They take a meat quarter left on the ground for 20 seconds and run off with it. Dropping one is a way out.

### 13.3 How a cozy player avoids them
- Stay in a vehicle or on a galloping horse: they keep away.
- **Air horn** (25 m, they run for a minute), **flare** (40 m, two minutes), any gunshot within 30 m (half a
  minute), a car horn or headlights within 15 m.
- **Light:** they do not come within 10 m of a lit lantern or campfire you placed. A row of lanterns is a safe
  path through Hollowbrook (lanterns are items: buy six, set them down).
- Three or more players together: wild dogs never lunge.
- Every story step in a wild area can be done by day, by the lantern path, without firing a shot.
- **"Peaceful wildlife"** (host setting): predators watch and follow but never lunge.

### 13.4 Shooting predators, and what hunters gain [MUST]
Wolves and wild dogs can be shot and killed with the real guns, inside their zones (the owner asked for it; the
lead's amendment of 2026-11-11).
- A hit makes the animal yelp and back off for 20 seconds. A wolf dies after three body hits, a wild dog after
  two (a careful shot to the front third counts double, as for deer).
- The body stays where it fell exactly like a deer's (two game days, seen by everyone, saved). With the knife it
  is skinned (the three lines of step 1 in 9.3) for a **pelt**. There is no meat and nothing to quarter; after
  skinning the wrapped shape fades.
- Pelts sell at Bonk & Bramble Outfitters or The Honest Cut: wolf $70, wild dog $30.
- A pack that lost animals is whole again at 05:00. Predators still never leave their zones.
- The bear keeps today's fight (it is chased off, not killed).
- The ranger's board at the Outfitters pays on top: "Drive the wolves off the pass" (scare, hit or take 4) $120,
  daily; the bear job stays. Wolf Ridge has the most game; Hollowbrook's best loot lies in the dogs' streets.
- None of this is needed for the story: horn, flare and lanterns still scare them off, and "Peaceful wildlife"
  stays.

### 13.5 Scavenging in Hollowbrook [MUST for the story parts; SHOULD for the rest]
About 40 search spots (drawers, lockers, crates, car boots): "E - Search" for two seconds. Each gives one roll:
scrap 60%, metal sheets 10%, an old coin 10% ($25 at the bank), an antique 15% (sell $40 to $120 or place at
home), a Hollowbrook-only furniture piece 5%. The five plane parts of chapter 5 lie in five fixed spots that glint.
Spots refill every three game days, so there is always a reason to come back.

---

## 14. The story

### 14.1 The people (all names are ours)

| Who | Where | Role |
|---|---|---|
| Grandpa Barnaby "Big Head" Thistle | vanished; later his porch | wrote the letters; "Big Head" for his enormous hat; the ranch is named after it |
| The players | the ranch | his grandchildren and the friends they dragged along |
| Postmaster Pip (exists) | Old Town post office | brings the late letters; keeps the order board |
| Chef Juniper (exists) | Jingle Diner | first order; cooks the feast |
| Mayor Mabel (exists) | town square | worries about Northlight; opens the festival |
| Gus Bramble | Bramble Livestock Market | sells animals, rents the trailer, teaches the lead rope |
| Hattie Bramble | Bonk & Bramble Outfitters | hunter; teaches hunting and butchering; knew the old road |
| Roz | The Honest Cut | butcher; buys meat |
| Big Olaf | Timberline Lumber Mill | saws logs |
| Mr. Penniford | Old Town Savings | holds the ranch debt; says Northlight has asked about it |
| Juno Tailwind | Northwind Airfield | mechanic and flying teacher |
| Coach Comet (exists) | Snowglove Gym | runs the boxing ring |
| Mrs. Finch | Starfall House | housekeeper; "Mr. Goldpine does not receive visitors. He does receive dinner." |
| Wendell Goldpine | Starfall House | the millionaire; Barnaby's oldest friend; is Northlight |

### 14.2 What happened (the truth the players uncover)
- **Hollowbrook** was a mill town up the valley. Forty winters ago the Goldpine company dammed the river for a
  power station; the mill wheel stopped; within two winters every family had moved down to Old Town. Nobody was
  hurt. The forest took the town back. Every winter until then, a great lantern, the **Winter Star**, had been lit
  on the clock tower.
- **Barnaby and Wendell** were boys there, the two members of the "Winter Star Club". When the town emptied they
  took the Star apart to save it: Wendell kept the lens, the clockwork stayed up the tower, and they sank the bell
  in the well of the Thistle ranch. They promised to light it again.
- **Wendell** made a fortune in air freight (Goldpine Air built Northwind Airfield), came home a recluse, built
  Starfall House in a hidden side valley, and, ashamed of what his family's dam did, began buying the ruins under
  the name **Northlight Holdings** to rebuild the town. The valley only sees a faceless company buying land.
- **Barnaby** found out a year ago, flew up in his plane, the Snow Goose, to give Wendell a piece of his mind, and
  stayed: two stubborn old men rebuilding a star. He promised to keep the secret until it was ready, wrote home
  every week, and never knew the letters were piling up in Pip's dead-letter sack because the ranch mailbox had
  fallen over. He left the hunt of clues at the ranch on purpose, "in case I am longer than a month".
- **What Wendell wants:** the Star lit and the town alive before he is too old to see it; and he cannot do it
  without a working ranch to feed the festival and young hands to haul the parts.
- **What the airfield has to do with it:** it is the only way to find Starfall the first time. Its postmark is on
  every late letter, Barnaby's plane left from it, and a Goldpine crate has stood there uncollected for a year.

Tone: warm, a little mysterious, never grim. Rumours (wolves, debts, Northlight) are said by townsfolk with a
shrug and a pie in hand.

### 14.3 The first letter (shown at 0:00; the story package writes the others in this voice, 90 words at most)

> To whichever of mine opens this,
> If you are reading it I have been gone longer than I meant. Do not fret. The ranch is yours; the bank has the
> papers and I have signed them. She is a wreck. Start with the roof, then the hens: Pepper and Biscuit will
> still be about, they are too stubborn to leave. Bring your friends. The place eats work. When the barn stands
> again, look under stall three.
> Grandpa B.
> P.S. The money is where the coffee is not.

### 14.4 Chapters and steps
Each step: the objective text (as shown), the target, and what completes it (an event the other packages send,
section 18.4). Steps on one line with "+" are shown together as a checklist and can be done in any order by
anyone. Rewards are given when a chapter ends. The minutes are for four friends; alone, the chapters after the
third take about twice as long.

**Chapter 0 - The Letter** (minutes 0 to 3) [MUST]
1. Read Grandpa's letter - (letter closes).
2. Walk up to the cabin - `cabin_door`.
3. Take the coffee tin - `cabin_shelf` (+$350).
4. Open Grandpa's toolbox - `toolbox` (hammer, axe, knife, 2 buckets, 4 bedrolls; the spade and pickaxe hang in
   the shed and belong to the ranch from the start).

**Chapter 1 - A Roof Before Dark** (minutes 3 to 17) [MUST]
1. Patch the roof: bring 6 planks + Mend the door and light the stove + Catch Pepper and Biscuit (0/2) and close
   the coop fence (0/3) + Fill the hens' feed and water + Pour the fuel can into the pickup.
2. Drive to Old Town - the general store.
3. Buy a sack of feed + Buy 4 hens + Say hello at the diner.
4. Bring the hens home and let them out - `coop_site`.
5. Go to bed - `cabin_bed`.
Reward: the How-to pages Carrying, Building, Hens, Water. Opens: Old Town shop pins.

**Chapter 2 - First Feathers** (minutes 17 to 32) [MUST]
1. Collect the eggs.
2. Fix the mailbox - `mailbox`. At the next 12:00 Pip's van stops and leaves **late letter 1** (postmark
   "Northwind Airfield - air mail"): he is well, busy with "a promise older than you are", cannot say where; "if
   the old barn has come down, put her up again and look where I said".
3. Fell 3 trees + Saw 12 planks.
4. Take 12 eggs to the diner (order, $130).
Reward: an egg crate that holds 24. Opens: the order board, the sawmill pin.

**Chapter 3 - The Barn Stands Again** (minutes 32 to 65) [MUST]
1. Rebuild the barn: frame, then walls, then roof (three stages, each a checklist of material and hammering).
2. Optional line beside it: Clear a field bed and plant something.
3. Look under stall three - `barn_stall_3`. **The tin box:** a photo of two boys under a great star on a clock
   tower ("W. and me, Hollowbrook, the last winter it was lit"), a brass key tagged "H.S.", the ranch ledger with
   its last pages torn out, a card: "Hattie knows the old road. Tell her she still owes me a pie."
Reward: ranch storage in the barn, 4 stalls, the butcher table. Opens: big animals and trailers at the market.

**Chapter 4 - Tracks in the Snow** (minutes 65 to 100) [MUST]
Two lines at once:
- Ranch: Buy a piglet, goat or sheep - the market. Bring it home (trailer, pickup rack or delivery). Build it a
  house.
- Wild: Meet Hattie at the Outfitters. Hit 3 targets at her range (loaner rifle). Take a deer in Whitetail
  Meadows. Skin and quarter it. Cut the quarters at the barn's butcher table. Bring Hattie 4 venison cuts; sell
  the rest at The Honest Cut.
Then: Hear Hattie out. She tells of Hollowbrook, the two boys and the Star, says Barnaby bought flares and oil a
year ago "to settle something with W.", and hands over **the key to the gate chain** and an air horn.
Reward: Hattie's old lever rifle to keep. Opens: Hollowbrook gate, the butcher, hunting grounds on the map.

**Chapter 5 - Hollowbrook** (minutes 100 to 150) [MUST]
1. Drive to the Hollowbrook gate and unlock it - `hb_gate`.
2. Find the schoolhouse and open it with the brass key - `hb_school`. Inside, the Winter Star Club's cupboard:
   the boys' drawing of the Star with three parts ringed (lens, clockwork, bell), and a note a year old: "W. has
   the lens. The clockwork is still up the tower. The bell is where we put it. Taking the Goose up to W.'s."
3. Find the Thistle workshop - `hb_workshop`. A flight chart with a pencil line running north-east off the edge
   of the printed map, and Barnaby's list "spares for the Swallow, if Juno ever asks".
4. Find the 5 plane parts (0/5) - five glinting search spots across the town.
5. Look up at the clock tower - `hb_tower` (the Star's iron frame is still there; the clockwork is seen through
   the louvres).
Ranch milestone beside it: "Sell goods worth $1,500 in all" (counts from the start; usually done by now).
Reward: the antiques found. Opens: Northwind Airfield.

**Chapter 6 - Wings** (minutes 150 to 210) [MUST, flight by the planes seat]
1. Meet Juno at Northwind Airfield. She shows hangar 3 (empty) and the log: the Snow Goose left a year ago on
   heading 041 and never came back to this field; "there is a strip up there that is on no chart".
2. Repair the Barn Swallow: bring the 5 parts + 12 planks + $2,500.
3. Take the flying lesson: take off, fly through 5 rings, land.
4. Pack the Goldpine crate with a winter table (in the journal as a checklist): 12 eggs, 6 milk, 8 meat cuts of
   any kind, 10 vegetables, 1 Christmas tree. Extras that each add $150 to the reward: 2 cheese wheels, 2 honey
   jars, 6 smoked cuts.
Reward: free use of the Barn Swallow. Opens: flying, air freight.

**Chapter 7 - Starfall House** (minutes 210 to 250) [MUST]
1. Fly heading 041 and find the strip (a gold ring appears in the sky once you are within 1.5 km) - `sf_strip`.
   Friends ride along; the crate rides in the plane.
2. Carry the crate to the kitchen door - Mrs. Finch.
3. Wait in the hall - a short walk through the house (library, the model of Hollowbrook rebuilt in miniature,
   the lens under a cloth).
4. Meet Wendell, and then, elbow-deep in clockwork drawings in the workshop, **Grandpa**. He explains the Star,
   the promise and the letters ("Pip never delivered them? The mailbox? Of all the...").
Reward: $2,000 "for the dinner"; the hidden road's gate opens for cars from now on. Opens: Starfall on the map.

**Chapter 8 - The Winter Star** (minutes 250 to 300) [MUST]
Three heavy parts, any order, each a small adventure for two or more (possible alone with a vehicle):
- **The bell:** repair the ranch well's winch, haul the bell up (hold E; a second player or the pickup's hook
  makes it quick), load it.
- **The clockwork:** Hollowbrook clock tower: climb, unbolt (hammer), lower it with the tower's hand crane, load
  it. By day or with lanterns.
- **The lens:** at Starfall in a padded crate: fly it or drive it down the hidden road.
- **The feast:** Chef Juniper's list from ranch storage (today's Christmas Feast: 6 eggs, 3 milk, 4 potatoes,
  4 carrots, plus 8 meat cuts and 1 Christmas tree), delivered to Hollowbrook square.
Then: Bring everything to Hollowbrook square; raise the Star (a staged build on the tower: the three parts, then
30 hammer blows from anyone); at 20:00 it is lit. The whole cast stands in the square, fireworks (today's
festival), a credits card on journal paper.
Reward: $5,000 festival purse; the Snow Goose belongs to the ranch; Grandpa's hat for every player's wardrobe;
Wendell hands over a receipt: he has been paying the ranch's taxes, the debt is halved. Grandpa moves home.

### 14.5 Co-op and catching up [MUST]
One story per ranch, kept by the host, saved, sent to late joiners with the rest of the state. Anyone can do any
step. The player who triggers a talk sees it; everyone else gets a line ("Tom is talking to Hattie") and the
text in Notes. Chapters cannot be skipped by normal play, but nothing in the world is locked behind the story
except the Hollowbrook gate, the airfield's plane and the mansion gate.

---

## 15. After the ending: it never ends

| System | What it is | Mark |
|---|---|---|
| **Order board** | Post office and journal. Three orders each morning made from what the ranch can produce (never an item you have not made yet), each "who wants what, pays how much, by when" at 25% to 50% over shop price; one big weekly order (several products, $800 to $2,500). People you have met post their own (Juniper: eggs and stew; Roz: cuts; Mrs. Finch: cheese and honey; Olaf: logs; Juno: air freight). Runs from chapter 2 on. | MUST |
| **Grandpa's wish** | Each morning Grandpa on the porch names one small thing ("I would like to see ducks on that pond", "Twelve planks for my new chair"). Pays in stars and a keepsake for the house. | SHOULD |
| **Ranch stars** | One to five stars on the gate sign from: kinds of animals, kinds of products sold, buildings, home comfort, orders filled. Each star opens better orders and one special furniture set. | SHOULD |
| **Hollowbrook comes back** | A board in Hollowbrook square lists houses to restore: each takes planks, stone and money ($2,000 rising to $20,000), is then lit and lived in, and adds a shop or a buyer (bakery buys eggs and wheat, an inn buys meat and cheese). Twelve houses. The endless money and plank sink, visible from the air. | SHOULD (first 3 houses), LATER (rest) |
| **Market day** | Every seventh day Old Town square pays double for two product kinds named the day before. | SHOULD |
| **The ranch debt** | Pay it down at the bank whenever you like; cleared: the framed deed for the wall and a star. | MUST (exists, renamed) |
| **Fun places** | Races, rink, arcade, casino, cinema, cave bar, range, boxing: all as today, all with their own boards. | keep |
| **Seasons of jobs, fairs with judged animals, hired hands** | - | LATER |

---

## 16. Every place and its job in the loop

The new names (Hollowbrook, Northwind Airfield, Starfall House, Whitetail Meadows, Wolf Ridge, The Honest Cut,
Hearth & Home, Snowglove Gym, Bramble Livestock Market) are the story's names: the map and place packages put
exactly these on signs and on the map. All are our own.

| Place | Today | Job in the full version |
|---|---|---|
| The ranch | home base | the heart: everything in sections 6 to 11 |
| Old Town: general store, hardware, diner, FreshMart, post office, clinic, clothes, coffee | shops | buy supplies, sell products at buying doors, orders at the post office, story talks |
| Bramble Livestock Market | a shop panel | yard, ramp, trailer rental, selling alive, Gus |
| The Honest Cut (new) | - | buys all meat and hides |
| Hearth & Home (new) | - | furniture |
| Timberline Lumber Mill | a map label | logs in, planks out |
| Snowcap Gas | fuel | fuel, jerry cans |
| Sleighway Motors | panel | lot, test drive, sell-back, trailers |
| Wrench & Wreath, Tinsel & Torque | upgrades, tuning | as today; restores Grandpa's pickup |
| Old Town Savings, Snowcap Savings, Ranch Goods Stall | bank, stall | the ranch debt; savings; the stall as today |
| Bonk & Bramble Outfitters and range | guns, toys, range | hunting gear, Hattie, the ranger's board, hides |
| Whitetail Meadows (new), Bear Woods, Wolf Ridge (new) | bear only | hunting grounds (section 9, 13) |
| Hollowbrook (new: the ruined zone) | - | chapters 5 and 8, scavenging, wild dogs, later restoration |
| Northwind Airfield (new) | - | chapter 6, planes, air freight |
| Starfall House (new: the hidden mansion) | - | chapters 7 and 8; afterwards Mrs. Finch's fine-food orders; a grand interior to visit |
| Snowglove Gym (new: boxing) | - | box your friends (below); trophy for the shelf |
| New Evergreen downtown, the neighbourhoods | scenery | buying doors of FreshMart; order customers live here ("deliver to 14 Cinnamon Lane"); enterable homes by the interiors package |
| Jingle Diner, The Mitten Cup, The Hollow Note cave bar | food and drink | eat; the diner and the cave bar post orders (the bar wants cheese and smoked cuts) |
| The Big Freeze Rink, Cocoa Cabins, Glimmerfrost Lake | skating, cocoa, ice fishing | as today; fish sell as today; the frozen lake is an air freight strip |
| Frostbite Raceway, Snowblast Dragway | racing | as today; cups for the trophy shelf |
| Pixel Sleigh Arcade, The Lucky Reindeer, Snow Globe Picture House | arcade, casino, cinema | as today: places to spend an evening |
| Snowcrown Castle | activities | as today; a sightseeing target from the air |
| Town square, Christmas Market, North Pole Lodge | festival | market day; the old holiday jobs become orders (Tree Rush: "3 Christmas trees for the square", Gift Run: "5 parcels for Pip") |
| Doc Hazel's Clinic | patch up | where you wake if you faint in town |

### Boxing at Snowglove Gym [SHOULD]
A ring with four corner posts. Two players each press E at a corner; both must agree; everyone else can watch
from the benches. Three rounds of 60 seconds. Left mouse jab, hold right mouse for a hook, Space blocks, A or D
twice dodges. Each boxer has a stamina bar (punching and blocking drain it) and three stars; a clean hook on a
tired boxer knocks them down and takes a star; three knock-downs or the most stars after three rounds wins.
The winner gets the paper champion's belt to wear until someone takes it. Pretend only: nobody is hurt, the
host's knock-over setting does not matter inside the ring. A heavy bag beside the ring gives a one-minute
score game for one player with its own board.

---

## 17. Money, prices and pacing

All numbers are one table for `data/defs.gd` (cents there). "Best shop" pays this price; the ranch stand pays 60%
(75% with the market stall); an order pays 25% to 50% more.

### 17.1 Start
Wallet $250; coffee tin +$350; ranch debt $10,000 (was $25,000; no interest, no deadline); Grandpa's pickup with a
quarter tank; tools free in the toolbox.

### 17.2 What the ranch sells

| Product | Price | Best shop | Comes from |
|---|---|---|---|
| Egg | $8 | Jingle Diner, FreshMart | hen, every 6 h |
| Duck egg | $14 | FreshMart | duck, every 8 h |
| Milk (bottle) | $18 | FreshMart, diner | cow, 3 every 10 h |
| Goat milk | $22 | FreshMart | goat, every 8 h |
| Wool | $30 | general store, Cozy Threads | sheep, every 12 h |
| Honey jar | $45 | general store | hive, 2 a day |
| Cheese wheel / goat cheese wheel | $95 / $120 | FreshMart | 3 milk, 6 h |
| Carrot / potato / cabbage / wheat | $15 / $12 / $24 / $9 | FreshMart (wheat: general store) | as today |
| Christmas tree | $120 | town square orders, stand | as today |
| Fish | $4 to $150 | as today | as today |
| Venison cut | $22 | The Honest Cut | deer: 8 |
| Boar cut, pork cut, mutton cut, goat cut | $24 | The Honest Cut | boar 8, pig 16, sheep 4, goat 4 |
| Beef cut | $48 | The Honest Cut | steer 24, dairy cow 8 |
| Smoked cut | 1.6 times the cut | The Honest Cut, cave bar orders | smokehouse |
| Dressed hen / duck / turkey / hare | $45 / $70 / $290 / $14 | The Honest Cut | one per animal |
| A quarter (not cut up) | 80% of the cuts in it | The Honest Cut | - |
| A whole carcass | 60% of the cuts in it | The Honest Cut | - |
| Hide: deer / cow / pig or boar / sheep or goat / hare pelt | $40 / $60 / $30 / $25 / $10 | Outfitters, The Honest Cut | skinning |
| Wolf pelt / wild dog pelt | $70 / $30 | Outfitters, The Honest Cut | skinning a shot predator (13.4) |
| Antlers | $35 (or keep as decoration) | Outfitters | bucks |
| Ranch stew | $40 | Jingle Diner | cook stove |
| Log / plank / firewood / stone / scrap / metal sheet | $5 / $3 / $4 / $4 / $4 / $5 | mill (wood), hardware (rest) | poor money on purpose |
| Antique / old coin | $40 to $120 / $25 | Tumbletop Toys, general store / bank | Hollowbrook |

Animals alive: section 8.3. Worked examples: a deer = 8 x $22 + $40 hide = $216 (+$35 antlers). A raised pig =
16 x $24 + $30 = $414 butchered ($300 alive, $638 smoked). A steer = 24 x $48 + $60 = $1,212 ($950 alive).

### 17.3 What the ranch buys

| Thing | Price | Where |
|---|---|---|
| Feed sack | $10 | general store, market |
| Seeds | $3 to $6 a pack, pine sapling $25 | general store (as today) |
| Plank / stone / metal sheet | $6 / $9 / $10 | hardware (planks also at the mill) |
| Sawing service | $1 a log | mill |
| Bucket / jerry can (empty) / lantern / egg crate / poultry crate | $8 / $25 / $12 / $10 / $15 | general store, gas, market |
| Second axe / steel axe / steel hammer / chainsaw | $35 / $90 / $60 / $450 | hardware |
| Lead rope / stock rack for a pickup | free with first animal, then $15 / $120 | market |
| Animal delivery | $20 birds, $40 a big animal | market |
| Stock trailer rent / buy; flat trailer; big trailer | $25 a day / $1,800; $1,200; $4,200 | market (rent), Sleighway Motors |
| Wheelbarrow | $40 | hardware |
| Lever rifle / rifle rounds (20) / air horn / flare pistol | $260 / $20 / as today / $90 | Outfitters (as today) |
| Cooler box (2 quarters per slot) | $90 | The Honest Cut |
| Backpack 9 slots / 12 slots | $90 / $220 | Cozy Threads |
| Cars and trucks | $2,500 to $26,000 (as today); tractor now $3,500 | Sleighway Motors |
| Restore Grandpa's pickup | $400 | Wrench & Wreath |
| Barn Swallow repair (story) | $2,500 + 5 parts + 12 planks | airfield |
| Build pieces | $2 per unit of material plus the material (as today) | build menu |
| Structures | plan fees $20 to $1,500, sections 8.1 and 11.3 | build menu |

Daily shop stock (delivered at 04:00, as today): feed 20 sacks, planks 80, stone 80, metal 40, seeds 30 a kind,
buckets 6, lanterns 12, poultry crates 6; animals at the market: 12 hens, 6 ducks, 6 turkeys, 6 piglets, 4 sheep,
4 goats, 3 dairy cows, 4 steers, 1 horse. Furniture is never sold out.

Furniture (Hearth & Home): bedroll free; single bed $120; double bed $220; bunk bed $260; wood stove $150; cook
stove $180; sofa $160; armchair $90; rocking chair $70; rug $40; floor lamp $35; bedside lamp $25; table $80;
chair $25; pantry shelf $90; chest $60; cold box $140; wardrobe $130; mirror $60; radio $75; bookshelf $85;
bath tub $200; wash stand $70; porch swing $110; bench $45; desk $120; map board $50; trophy shelf $60;
curtains $20; wall clock $40; potted fir $15; picture frame $10; welcome mat $8; dog bed $30; workbench $90;
crate shelf $50.

### 17.4 Pacing: always something to work toward

| When | The ranch has | Typical income | Working toward |
|---|---|---|---|
| First hour (to day 4) | cabin, coop, 6 to 10 hens, a planted bed, the barn | $130 to $500 in all | the barn, a piglet, the first trailer rent |
| First evening (3 hours, to day 11) | barn, pig house, 2 to 4 pigs, a goat or cow, first hunts, chapters 4 to 5 | $800 to $1,500 a game day | own stock trailer $1,800, cow shed, smokehouse, rifle, furnishing the cabin, the plane repair $2,500 |
| First weekend (8 to 10 hours) | 20 to 30 animals, cheese or smoked meat, pumps and silo, a built house, the story finished | $2,500 to $4,000 a game day | a second truck $9,000 to $14,000, the ranch airstrip, three stars, Hollowbrook's first houses |
| Week three | a full ranch (60 animals at most), air freight, a furnished big house | $5,000 to $8,000 a game day | every car on the lot ($190,000 in all), Hollowbrook's twelve houses (about $130,000), five stars, the debt, the trophy shelf |

Why it does not grind: nothing in the story is gated by a pile of money larger than about two game days of the
income of its chapter (the plane repair is the largest at $2,500). Why it is not "solved" on day three: income is
bound by hauling and hands, not by a magic machine; herds of game are counted per day; the total of animals stays
capped at 60; and the money sinks grow (trucks, Hollowbrook) as fast as the income.

---

## 18. Data, save and network

### 18.1 New state (all host-decided, all inside `Game.full_state()`, all saved)

| State | Lives in | Shape |
|---|---|---|
| World items | seat `items` | rows `[id, kind, qty, x, y, z, yaw, where, data]`; `where` is `""` (in the world), `"v:<vehicle>:<slot>"`, `"h:<peer>"` (in hands); `data` is a small number per kind (bucket fill, carcass stage and lines done, cuts in a quarter). Changes travel as small ops like the build seat's, never as the whole list. Budget 600 rows. |
| Held item | `Game.carry` (exists) | new strings `item:<kind>:<qty>` beside today's `goods:`, `food:`, `xmas_tree`, `gift_sack` |
| Animal houses | seat `farm` | `{id: {kind, x, z, yaw, cap, feed_until, water_until, pump}}`; replaces `MapBuilder.PENS` and `Game.troughs` |
| Animals | `Game.animals` (exists) | each row gains `house`, `keeps`, `at` (`"house"`, `"market"`, `"lead:<peer>"`, `"veh:<name>"`) |
| Trailers | `Game.vehicles` (exists) | rows of type `trailer_*` with `hitch` (the towing vehicle's name or "") |
| Story | seat `story` | `{ch, step, counts{}, done[], clues[], flags{}, sold_total}` |
| Orders and stars | seat `orders` | `{day, rows[{id, who, wants{}, pay, by_day, by_hour, state}], stars, filled, specials{}}` |
| Game herds, predators | seat `hunt` | `{day, herds{ground: {deer, boar, hare}}, gone{zone: [index]}}`; carcasses are item rows |
| Hollowbrook search spots, plane parts, restored houses | the ruins seat | `{loot{spot: day_emptied}, parts[], houses[]}` |
| Furniture | item rows | a placed furniture piece is an item row whose kind starts with `f_` |
| Repairs | seat `build` | pre-marked sites in the build seat's site list (kind `repair`) |

Per player and local only (not synced): hints seen, tracked target, own map pin.

### 18.2 Save and versions [MUST]
- `SAVE_VERSION` 1 -> 2. An old save is not loaded: the menu says "This ranch is from the first playtest. The
  full version has a new valley and a new beginning, so it starts a new ranch. Your old ranch is kept as
  ranch.v1.json." (the lead's decision 3). The sandbox save gets the same treatment.
- `Net.NET_REV` 7 -> 8 (many new messages).
- Every new seat state has its own `"v"` and a cleaner that drops rows it does not understand, like the existing
  seats.

### 18.3 What is replaced

| Old | Becomes |
|---|---|
| `Settings.TUTORIAL` (8 steps) and `nav_tutorial.gd` | chapters 0 to 2 of the story |
| The J task picker (`NavHud.open_picker`, `nav_tasks.gd`) | the journal; `nav_tasks.gd` rows feed its Chores tab |
| `Game.missions` jobs (Tree Rush, Gift Run, Light It Up, Feast) | orders on the board and parts of chapter 8; Snowy Sprint, drift and snowball scores stay |
| `drop_carry` deleting the item | the item is set down in the world |
| `Game.goods` and `Game.cargo` (numbers per vehicle) | item rows with `where = "v:..."`; `Defs.CARGO_CAP` becomes the slot count |
| `buy_animal` placing the animal in a pen | the animal waits at the market (`at = "market"`) |
| `MapBuilder.PENS`, `Game.pen_of`, `PEN_CAP` | houses (18.1); the 60-animal total stays |
| `Defs.BUILDS` decor kits | furniture and decoration items (the 11 old props stay placeable) |
| `wood` given straight to storage by felling | logs as items; `wood` is shown as "Planks" |
| `Defs.START_WALLET` $2,500, `START_LOAN` $25,000 | $250 and $10,000 |
| Ranch rank from XP (locks some vehicles, `Defs.RANK_REQ`) | stays as today; ranch stars (section 15) are separate and only add things |
| Shoplifting, cargo-truck heists, the Sheriff | stay as today (not part of the story; the host's choice to play with) |
| Ranch layout V2 (finished ranch) | the run-down layout on the new plot; V2's models are reused as the "repaired" look |

### 18.4 The two contracts every package codes against [MUST, agreed before work starts]

**Items** (owned by package 1; the lead commits the empty functions first so everyone compiles):

```
ItemsExt.register_kind(id: String, row: Dictionary)          # size "small"/"hand"/"heavy", pile max, slot use, model, name
ItemsExt.spawn(kind: String, qty: int, pos: Vector3, yaw: float = 0.0, data: int = 0) -> int   # host; item id
ItemsExt.give(peer: int, kind: String, qty: int, data: int = 0) -> bool    # host; into hands or backpack
ItemsExt.held(peer: int) -> Array                            # [kind, qty, data] or []
ItemsExt.take_held(peer: int) -> Array                       # host; removes and returns it
ItemsExt.count_near(pos: Vector3, kind: String, radius: float = 30.0) -> int     # piles, plus storage if the barn is near
ItemsExt.consume_near(pos: Vector3, kind: String, n: int, radius: float = 30.0) -> int   # host; how many were taken
ItemsExt.load_of(vehicle: String) -> Array                   # [[kind, qty, data], ...] bed plus hitched trailer
ItemsExt.sell_from(peer: int, vehicle: String, kinds: Array) -> Dictionary   # host; removes matching, returns {kind: qty}
```

Three small helpers were added in step 0 because other packages need them on day one (same rule: final names,
safe stubs): `HaulExt.slots(vehicle: String) -> int` (item slots of a vehicle, by vehicle name; the stub answers
with today's crate room), `HaulExt.trailer_of(vehicle: String) -> String` (name of the hitched trailer or ""),
`HuntExt.zone_at(pos: Vector3) -> String` (the wild area a spot lies in, "" outside). The story also offers
`StoryExt.pins() -> Array` and `StoryExt.hud() -> Dictionary` to the play screen (section 5).

**Story events** (owned by package 3). Any package tells the story what happened, on the host, with one call:
`StoryExt.note(kind: String, tag: String = "", n: int = 1, peer: int = 0)`. The story decides whether a step moves.
Packages never read story state except `StoryExt.open(id: String) -> bool` (is this place or feature unlocked).

| kind | tag | sent by |
|---|---|---|
| `took` | `coffee_tin`, `toolbox`, `tin_box`, clue ids | start, story |
| `repair` | `cabin_roof`, `cabin_door`, `coop_gap`, `mailbox`, `barn_frame`, `barn_walls`, `barn_roof`, `well_winch` | start |
| `stove_lit`, `slept`, `fuel_added` | - | start, life |
| `caught`, `bought`, `home`, `housed` | species | farm |
| `fed`, `watered`, `collected` | house kind or product | farm |
| `felled`, `sawn` | - (n = planks) | land, start |
| `built` | structure id | build |
| `sold` | product (n = units; money goes to `sold_total`) | orders |
| `order_done` | order id | orders |
| `talked` | person id | story |
| `range_hits`, `hunted`, `skinned`, `quartered`, `cut` | species | hunt |
| `hitched`, `trailer_loaded` | - | haul |
| `entered` | zone id | hunt, places |
| `opened` | `hb_gate`, `hb_school` | Hollowbrook |
| `found` | `plane_part`, `star_plan`, `flight_chart` | Hollowbrook |
| `plane_fixed`, `lesson_done`, `landed` | strip id | planes |
| `delivered` | `winter_table`, `bell`, `clockwork`, `lens`, `feast` | story, places |
| `star_raised` | - | Hollowbrook |

Spots are named, never written as numbers in story data: the map package keeps one lookup,
`Spots.at(id: String) -> Vector3` (with `Spots.has(id)` and, for place seats, `Spots.put(id, pos)`; file
`scripts/spots.gd`), over the ranch spots (which stay in `scripts/ranch_spots.gd`) and every
place's spots (ranch spots from 7.1; `hb_gate, hb_school, hb_workshop, hb_tower, hb_square,
air_office, air_hangar3, air_strip, sf_strip, sf_kitchen, sf_hall, sf_workshop, sf_gate, hide_road_gate,
meadows_sign, ridge_sign, outfitters, market_ramp, butcher_door, diner_door, mill_door, post_board, dealer_lot,
gym_ring`).

---

## 19. Proposals (new ideas, each with a reason)

| Idea | Why | Mark |
|---|---|---|
| **Button, Grandpa's old dog.** Waits on the porch at the start, follows whoever whistles, sleeps by the stove; when you whistle he trots a few steps toward the story target (a living arrow); growls toward predators before you can see them. | The coziest possible guide, and a reason to come home. Uses the dog already in the wildlife set. | SHOULD |
| **Stove stories.** Sitting with friends by a lit stove at night for 20 seconds gives everybody the Cozy bonus and adds one of twelve short memories of Grandpa to Notes. | A reward for doing nothing together; keeps the story's voice alive after the ending. | SHOULD |
| **A photo for every chapter.** At each chapter's end the game takes a real screenshot from a set camera spot (the barn raised, the Star lit) and pins it in the journal; it can be hung at home in a picture frame. | The journal becomes the group's own album. Made by the game itself, no generated pictures. | SHOULD |
| **Lantern paths.** Predators avoid placed lanterns (13.3). | Lets cozy players open the wild areas by decorating them. | MUST (part of predators) |
| **"Keeps" hearts** on animals (8.4). | Nobody ever loses a favourite by mistake. | MUST |
| **Radio news.** KRNC reads one line each morning that follows the story ("Lights seen in Hollowbrook again last night..."). | The valley notices what the players do; costs one text line a chapter. | SHOULD |
| **The gate sign is yours.** The repaired arch shows a name the host types (default "Big Head Ranch") and the star rating. | Pride of place. | SHOULD |
| **Pocket money.** Each sale pays 10% into the seller's own pocket for clothes, the casino, boxing stakes and trading. | Makes trading richer; touches the wallet rules, so it needs a calm test first. | LATER |
| **Sleigh rides, a hot tub, a sauna, a piano that plays notes, a valley fair with judged animals, fishing in the ranch pond, ducks that use it.** | All fit the cozy ranch; none is needed for the game to make sense. | LATER |

Who builds the SHOULD proposals: Button, the chapter photos and the radio news belong to package 3 (story); stove
stories to package 7 (cozy homes); the gate sign to package 2 (run-down start).

---

## 20. Build order: work packages

### 20.0 Before anyone starts (step 0: done by the design seat on `full/design`, 2026-11-11)
What was done, as built: the eight seats are registered with stub files; the numbers of section 17 are in
`data/defs.gd` as new item rows plus `FULL_*` tables that today's game does not read (today's start, animals,
shops and vehicles are untouched until each builder switches its part over: `Defs.FULL_START_WALLET`,
`FULL_COFFEE_TIN`, `FULL_START_DEBT`, `FULL_ANIMALS`, `FULL_GAME`, `FULL_HERDS`, `FULL_BEST_SHOP`,
`FULL_SHOPS`, `FULL_PRICES`, `FULL_TRAILERS`, `FULL_SLOTS`, `FULL_TOWS`, `FULL_STOCK`); `scripts/spots.gd`
answers with today's ranch and shop positions. The plan it followed, one commit so six helpers do not collide
in shared files:
1. `scripts/ext/ext.gd`: register the new seats `items, start, story, hunt, haul, cozy, orders, social` (every
   dispatcher line), each with a stub `<seat>_ext.gd` (`const ON := true`, empty hooks). `tests/test_runner.gd`:
   their `selftest()` lines. The animals package keeps working in the existing `farm` seat.
2. `scripts/ext/items_ext.gd` and `scripts/ext/story_ext.gd` with the functions of 18.4, empty bodies.
3. `data/defs.gd`: the numbers of section 17 (start wallet and debt, animal rows, new items `log, firewood, metal,
   scrap, meat_*, hide_*, quarter, cheese, honey, antique, old_coin`, trailer rows in `VEHICLES`, tractor price).
4. `autoload/game.gd`: `SAVE_VERSION := 2` with the old-save message; `autoload/net.gd`: `NET_REV := 8`.
5. The map package's `Spots.at()` table with at least the ranch spots (placeholder numbers are fine for a start).

Shared files after that: small marked blocks only (`# --- <seat> seat ---`), as the rules say.

### 20.1 The packages

Every package's "done" also means: unit tests pass with its `selftest()`; two-player check as shot modes
`ext_<seat>_host` and `ext_<seat>_friend` with 0 error lines; a late joiner sees the same; save, quit, load keeps
it; its picture tour in `shots/full/`; nothing per tick while idle (measured with `--shot checknp_prof` on the
ranch before and after).

| # | Package (seat) | Builds | Files | Needs | Done means |
|---|---|---|---|---|---|
| 1 | **Items** (`items`) | 6.1 to 6.5, hand-over (6.7), storage doors; MUST all | `scripts/ext/items_ext.gd`, `scripts/ext/items/` (`items_defs.gd` kinds, `items_world.gd` piles drawn as one MultiMesh per kind, `items_place.gd` ghost, `items_bed.gd` vehicle slots, `items_carry.gd` hold poses, drag, two carriers); blocks in `autoload/game.gd` (`drop_carry`, `_set_carry`, `load_cargo`, `unload_cargo`, `store_carry`, `sell_cargo`), `scenes/player/player.gd`, `scenes/vehicles/vehicle.gd` | 20.0 | Two players: A sets down 3 planks, B adds them to a pile of 37 and it reads 40; a pile feeds a site 30 m away; the pickup shows 6 loaded slots to both and after a drive; a heavy item is dragged by one and carried by two; G hands a crate over; 600 rows add under 0.3 ms and under 25 draws on the ranch; nothing is lost over save and load |
| 2 | **Run-down start** (`start`) | 4 (start state), 7.1 to 7.7: ruins, rubble, repairs, toolbox, coffee tin, saw bench, well and bucket, logs from trees, overgrown beds, Grandpa's pickup, bedrolls, nap in the pickup | `scripts/ext/start_ext.gd`, `scripts/ext/start/` (`start_layout.gd`, `start_repair.gd`, `start_saw.gd`, `start_well.gd`); `scripts/ranch_spots.gd` and `scripts/ranch_v2.gd` (with the map package); `scripts/ext/build/build_defs.gd` and `build_ext.gd` (repair sites: `_bring`, `_hit` reused); `scripts/ext/land/` (trees give `log` items); `autoload/game.gd` `new_world` | 1 (API), the map's ranch plot | A new game starts at 07:00 at the gate with $250; every repair of 7.2 can be finished by one player and by two; 1 log makes 4 planks; a bucket from the well fills a trough; the cabin bed works only after the roof; each repair sends its story event; pictures of the ranch broken and repaired, day and night |
| 3 | **Story and guidance** (`story`) | 5, 14, the first letter and all texts, talk cards, journal with six tabs, "What now?", late-join card, the flow test for chapters 0 and 1 | `scripts/ext/story_ext.gd`, `scripts/ext/story/` (`story_defs.gd` chapters and steps as data, `story_texts.gd`, `story_hud.gd`, `story_journal.gd`, `story_talk.gd`, `story_people.gd`); `scripts/ext/nav/` (track the step; picker retired); `autoload/settings.gd` (tutorial retired, hints per player); `scripts/flow_test.gd`; `scripts/ext/admin/` (skip step, go to chapter) | 20.0; works against stubs: every step can be completed by the admin "skip" until its package lands | A test walks all nine chapters by sending the events of 18.4 and ends with the Star lit; every step has text, why and a target, checked by `selftest()` (60 letters, verb first); two players share one objective line; a late joiner gets the card; chapters 0 and 1 are played by the flow test with `fails=0` |
| 4 | **Animals** (the existing `farm` seat, grown) | 8: houses with yards, water and feed per house, market yard, poultry crate, lead rope, delivery, status card, "Keeps", selling alive, steer and prices; SHOULD: hand pump, silo, cheese, bees, horse | `scripts/ext/farm_ext.gd`, `scripts/ext/farm/` (`farm_houses.gd`, `farm_market.gd`, `farm_lead.gd`, `farm_card.gd`, `farm_process.gd`); `autoload/game.gd` (animals, `buy_animal`, feed, breeding blocks); `scripts/animal.gd`; `scripts/ext/build/build_defs.gd` (house structures) | 1; 6 for the trailer (delivery works without it) | Buy 4 hens: a crate in the hands, in the pickup, out at the coop; buy a pig: lead it into a rented trailer or have it delivered; a house built anywhere on ranch land becomes the pen; empty water stops eggs and shows the sign; the card shows the right state; a grown pig or steer can be led on the rope to the butcher post (where package 5's steps take over); the money rule of 8.3 holds in a unit test |
| 5 | **Hunting and predators** (`hunt`) | 9, 13 (predators can be shot, killed and skinned for a pelt), The Honest Cut's buying door, the butcher post and the butchering of farm animals (8.5); SHOULD: boar, hare, smokehouse, cooking, ranger's board | `scripts/ext/hunt_ext.gd`, `scripts/ext/hunt/` (`hunt_game.gd` herds, `hunt_carcass.gd`, `hunt_table.gd`, `hunt_pred.gd`, `hunt_zones.gd`); a block in `scripts/ext/combat/gun_net.gd` (a real gun's shot can hit game); `scripts/wildlife.gd` (scenery animals stay scenery); `scripts/ext/combat/combat_bear.gd` is the model for host-run animals | 1 (quarters, hides as items); the map's zones | A deer is taken with the loaner rifle, lies where it fell for both players, is skinned and quartered by two at once, the quarters ride home, the table gives 8 cuts, the butcher pays $176; **farm slaughter:** a grown pig chosen at the ranch and led to the butcher post goes through the same skin, quarter and table-cut steps and gives 16 pork cuts (twice a deer), a "Keeps" animal is refused; wolves and dogs watch, follow, lunge, are scared by horn, flare and lantern, never leave their zone; a wolf that is hit yelps and backs off, dies after three hits, its body stays and gives a pelt that sells for $70; "Peaceful wildlife" works; idle herds cost nothing per tick |
| 6 | **Hauling** (`haul`) | 12.1 to 12.4 MUST: Grandpa's pickup, slots per vehicle, stock and flat trailer, hitch, rent; SHOULD: dealership lot, test drive, sell-back, big trailer, wheelbarrow, garage | `scripts/ext/haul_ext.gd`, `scripts/ext/haul/` (`haul_trailer.gd` follower, `haul_hitch.gd`, `haul_dealer.gd`, `haul_barrow.gd`); `scenes/vehicles/vehicle.gd`; `data/defs.gd` vehicle rows; trailer models from the art package (`art_src/scripts/vehicles/`) | 1 (slots), 4 (animals as load) | A trailer hitches by backing up, follows at 100 km/h without flipping on the worst road of the new map, reverses with the guide line, keeps 2 cows visible to a friend, is saved hitched; driving numbers of every car without a trailer are unchanged (`tools/phys_check.gd`) |
| 7 | **Cozy homes** (`cozy`, with the build seat) | 11: the 12 MUST furniture pieces with their uses, the wide gate, Hearth & Home; SHOULD: the other pieces, structures, comfort, Hollowbrook-only furniture | `scripts/ext/cozy_ext.gd`, `scripts/ext/cozy/` (`cozy_defs.gd`, `cozy_use.gd` sit, sleep, cook, storage door, radio, lamp, `cozy_comfort.gd`, `cozy_shop.gd`); `scripts/ext/build/build_defs.gd`, `build_meshes.gd`, `build_structs.gd`; furniture models from the art package or CC0 packs logged in `docs/ASSETS.md` | 1 (placing) | A player builds a one-room house, places bed, stove, table, two chairs, rug, lamp, chest; a friend sits, sleeps, opens storage, switches the lamp; furniture survives save and load in place; pictures of three furnished rooms by day and by lamp light that look cozy, not empty |
| 8 | **Orders and selling** (`orders`) | 10.1, 15: buying doors, receipt, Prices page data, order board, people's orders; SHOULD: specials, market day, stars, Grandpa's wish, trade window, boxing ring (these two as `scripts/ext/social/`) | `scripts/ext/orders_ext.gd`, `scripts/ext/orders/` (`orders_gen.gd`, `orders_board.gd`, `sell_door.gd`, `prices.gd`); `scripts/ext/social/` (`trade_window.gd`, `boxing_ring.gd`); a block in `autoload/game.gd` (`sell_cargo`, `sell_carried`) | 1 (`sell_from`) | Parking at the diner's door with 12 eggs in the bed sells them with one key and fills Juniper's order for $130; the board always shows three orders the ranch can fill (unit test over 50 generated days); the Prices page lists each product's best shop |

Places are built by their own seats (map, places, planes); what the story needs from them:

| Place | Must provide | Events it sends |
|---|---|---|
| Ranch plot (map) | 7.1 and its spots | - |
| Old Town (map, interiors) | doors and buying doors for the shops of 10.3; The Honest Cut and Hearth & Home as new shopfronts | - |
| Hunting grounds and wild zones (map) | Whitetail Meadows, Wolf Ridge, Bear Woods as named areas with signs and an outline for the map | - |
| Hollowbrook (ruins seat) | a chained gate; streets with 40 search spots and the scavenging rolls of 13.5 (it owns them; found things are given with `ItemsExt.give`); the outline of the dogs' streets and the wolves' end for package 5; schoolhouse with a cupboard; Thistle workshop; clock tower with a visible Star frame, stairs and a hand crane; the square; a restoration board | `opened`, `found`, `delivered clockwork`, `star_raised` |
| Northwind Airfield (planes seat) | office with Juno, hangar 3 (empty, with a log book), the Barn Swallow as a repair site, a ring course for the lesson, the Goldpine crate, the freight board | `plane_fixed`, `lesson_done`, `landed` |
| Starfall House (mansion seat) | a strip, a hidden road with a gate, the kitchen door, a hall with library and the model town, the workshop where Grandpa stands, the lens crate | `landed`, `delivered winter_table`, `talked` |
| Snowglove Gym (places) | a ring and a heavy bag | - |

### 20.2 Models and icons this design needs from the art package
Rule for carcasses, so that no gore has to be modelled: stage 0 is the animal's own model lying on its side with
closed eyes; the skinned stage is ONE cloth-wrapped shape in three sizes (small, medium, large) for every species;
quarters are one string-tied bundle model; cuts are one brown-paper parcel with a stamp per meat.

| Needed | Mark |
|---|---|
| Ranch, broken and mended: cabin with two roof holes and its patches, barn as rubble heap and in three stages (frame, walls, roof), coop with gaps, fallen and standing mailbox, leaning and straight gate arch with sign, bramble-covered bed, well with winch, saw bench, toolbox chest, coffee tin, bedroll | MUST |
| Items: planks (bundle of 1 to 3, pile in four heights), log and log pile, stone pair and pile, feed sack and pile, bucket (empty, water, milk), jerry can, egg crate, poultry crate with birds showing, lantern, rolled hide, quarter bundle, meat parcel, crate of parcels, cooler box, antlers, the three wrapped carcass sizes | MUST |
| Butcher table, butcher post with straw bed; stock trailer and flat trailer with ramp up and down; Grandpa's rusty paint for the pickup | MUST |
| The 12 MUST furniture pieces of 11.4 | MUST |
| Game and predators: doe and buck, wolf, wild dog (the scenery set in `scripts/wildlife.gd` has deer, wolves and dogs to start from; the buck needs antlers and all need a lying pose) | MUST |
| People: Gus, Hattie, Roz, Big Olaf, Mr. Penniford, Juno, Mrs. Finch, Wendell, Grandpa with his enormous hat (the modular people with their own outfits) | MUST |
| Story props: tin box, photo, brass key, ledger, flight chart, plane-part crate, the bell, the clockwork, the lens crate, the Star (frame, and lit) | MUST |
| Animal houses as staged structures (chicken house with run, pig house, small-stock shed, cow shed) | MUST |
| Boar, hare, horse with saddle, beehive and jar, cheese wheel, press and rack, smokehouse, hand pump, silo, feed mill, wheelbarrow, big trailer, chainsaw, the other furniture, the Hollowbrook-only pieces, the champion's belt, the 26 new build pieces | SHOULD |
| An icon for every item kind, tool, product, animal and furniture piece named in this document (the icon set is the play-screen package's; the list of kinds is `items_defs.gd`) | MUST |

### 20.3 Who starts when
- Six helpers start at once on packages 1 to 6 (2, 3, 4, 5 and 6 code against the items stubs until package 1
  lands its first version; package 1's first goal is "set down, pick up, pile" within two hours).
- Packages 7 and 8 start as soon as a seventh and eighth helper exist, or when the first of 1 to 6 reports its
  MUSTs done.
- Check points for the lead: **(a)** the first 17 minutes playable by two players (packages 1, 2, 3);
  **(b)** the first hour (plus 4 and 8); **(c)** chapter 4 (plus 5 and 6); **(d)** the whole story with the
  places in; **(e)** review rounds.
- Order inside every package: MUSTs first, a report, then SHOULDs in the order they are listed here.

---

## 21. Cut for later, on purpose

| Cut | Why it cannot be good by tonight |
|---|---|
| Food that spoils, an ice house | needs seasons to matter; winter is a free fridge |
| Seasons | the owner said later; snow stays one switch |
| Electricity, water pipes, a water tower | a whole system of its own for little cozy gain |
| Tractor field machines, big fields, hay baling | the plot system would need a rewrite |
| Tanning hides into leather, sausage machines | two more station chains; hides and cuts simply sell |
| Skills and levels for butchering, hunting, building | balance work with no time to test |
| Items that tumble and roll with real physics | costs speed with ten players and loses items; placing is exact instead |
| Predators raiding the ranch | breaks "predators only in marked wild areas" |
| Pocket money, hired ranch hands | touch the shared wallet rules |
| The horse auction as an event, a judged valley fair | needs crowds and schedules |
| More planes, more strips | after the planes seat proves the first one |
| Dormer roofs, a playable piano, a hot tub, sleigh rides | nice, not needed |
| Hollowbrook houses 4 to 12 | the first three prove the idea; the rest are content |
