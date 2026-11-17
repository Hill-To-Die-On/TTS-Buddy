# Imperial Assault: what the live load settled (12 November 2026)

Notes for the orchestrating session to fold into `docs/imperial-assault.md`. The User loaded Imperial Assault 3D (Workshop 1595192931) in Tabletop Simulator on the host. Everything below was worked from the files that load cached; nothing on the live table was touched. Nothing from the mod or its PDFs is in Git: only numbers, ids and our own summaries.

## 1. What is cached

335 of the save's 1,555 assets (84 were cached before the load). Matched by the hash at the end of each cached file name.

Present:
- the Learn to Play guide, and both unnamed PDFs;
- the deployment card sheets for every Core Set unit, and the hero sheets (both sides);
- most of the table's own models.

Missing, and what caches them:
- **The Rules Reference Guide and Legends of the Alliance.** They are other states of the Learn to Play PDF object. Switching that object to its Rules Reference Guide state once caches it.
- **The Aftermath map model and its tile models.** Drawing the Aftermath story card and pressing its button loads the map, which caches them.
- **The hero class decks** (the starting weapons). They cache when the class decks are taken out on the table.
- The flat Aftermath image in the Maps bag.

## 2. The mission: Aftermath drafted

Neither unnamed PDF is the Campaign Guide: `26245a` is the mod's controls guide, `c80a66` a map sheet for one extra mission. But the Learn to Play guide prints Aftermath's mission entry in full. Drafted from it, in our own words:

- `tts/imperial-assault/missions/aftermath.lua`:
  - setup: threat 0, round 1, threat level 2, heroes at the entrance;
  - initial groups: Imperial Officer, Probe Droid, Stormtrooper. Reserved: E-Web Engineer, Imperial Officer, Stormtrooper;
  - rules: Rebels may attack the terminals (written here as three; the guide and the real Aftermath model have four, and the three came from reading Siege on Geonosis's model by mistake; 4 health, a fixed 1 block and no die, +1 block beside an Imperial figure; first written as one black die, corrected on 12 November 2026), and doors are locked to Imperial figures;
  - Fortified, when the Atrium door opens: the reserves deploy, the E-Web at a yellow point and focused;
  - Lockdown, at the end of that round: the Imperial player picks either 7-health terminals, or the door reseals (attackable, 8 health) and the red deployment point opens;
  - endings: the Rebels win by destroying every terminal (A New Threat, 100 credits a hero). The Empire wins at the end of round 6 or when every hero is wounded (Under Siege, 1 influence);
  - rewards for either side: 1 XP each, 100 credits a hero, 1 influence;
  - a three-line story.
- `missions/FORMAT.md`: Buddy's mission format.
- `missions/mission.lua`: a checker, plus a tracker that says which events and ending fire as facts come in from the table.
- Tested by `test/ia-missions.lua`.

Positions wait for the grid. The red deployment point belonging to the second Lockdown option was read from the text layout: same paragraph, same indent.

## 3. The grid: blocked

Aftermath's tile models are not cached, and the Learn to Play's map diagram is vector art that can't be rendered here, so no footprints. The diagram's labels name the Storage Room and the Atrium.

**Correction, 17 November 2026.** The mod's Aftermath model does fit the Campaign Guide's grid, so the grid that was later read from the guide (`maps/aftermath.lua`) and the mod's own map agree. Offline, every terminal, crate and the entrance of the model in the Core 3D maps bag lands on a square of the same kind, and its door on the edge between columns 6 and 7 at rows 6 and 7 (`docs/notes/imperial-assault-mod-features.md`, D3). This is to be confirmed live. Any earlier line that says the model doesn't match, has three terminals or isn't lined up came from reading Siege on Geonosis, which shares the model GUID `3f7997` in the Lothal 3D maps bag.

Done meanwhile: `maps/FORMAT.md` and `IAMap` now take impassable edges and doors wider than one square, as the tactics engine asked, with tests.

**The User's own library** (`X:\OneDrive\Games\Board Games\Star Wars Imperial Assault\`) was checked too:
- `Maps/Combined_IA_Map_Sheets/Core/Core_1.pdf` and `Core_2.pdf` are each one 300 DPI image (31,510 and 21,006 by 7,200 pixels). They show the ten Core-product skirmish maps, assembled with tile seams removed: Mos Eisley Outskirts, Moisture Farm, Massassi Ruins, Corellian Underground, Imperial Labour Camp, Geonosis Foundry, Endor Wilderness, Imperial Research Lab, Kuat Space Station and Ord Mantell Junkyard.
- They are not loose numbered tiles, and neither is anything else in the library: `ia_skirmish_maps.json` lists names and image paths only.
- So they can't give Aftermath's grid. They will serve line-of-sight tests on skirmish maps later.
- Two small previews and an index are in the library's `TTS Buddy` folder.

The mod's Aftermath tiles use a handful of shared, generic meshes, with each tile's own art on top. For example, Core 22 and Core 23 share one mesh, and Core 18, 35 and 39 share another. None of those meshes, and none of the art, is cached.

**Needs The User:** draw the Aftermath story card and press its button once. The tile meshes and art then cache, and the grid can be read offline. Alternatively, take the flat Aftermath image (`6f1cdc`) out of the Maps bag once.

## 4. The rule readings

The Rules Reference Guide is not cached, so the Learn to Play guide was used where it speaks. Each of the 26 readings in `tactics/README.md` now says settled, changed or open; `rules-coverage.md` marks the rows the guide settles.

Changed, with the engine and its tests:
- **Line of sight (L1):** any two different corners of the target square, opposite corners included, and the two lines may not overlap.
  - So a figure straight between attacker and target now blocks; the first draft let two lines along its edge through.
  - Asymmetric pairs on the yard drop from 4 to 2.
  - `RULES.sightCornersShareEdge` keeps the old reading behind a switch.
  - **Two-way sight is not settled.** The Learn to Play does not say sight must be symmetric. The 2 remaining one-way pairs both turn on lines grazing a wall end, which needs the Rules Reference Guide.
- **Attacks:** heroes may attack with both actions; other figures once, unless they have Assault.
- **Status phase order:** threat rises first, then cards are readied, then deploy and reinforce, then end-of-round effects. So a status phase can spend the threat it just gained.
- **Large figures** never move diagonally.
- **Reinforcing:** a group whose last figure fell can't be reinforced (its card goes back to the hand).
- **Doors:** any figure may open a door unless the mission locks it (Aftermath locks them to Imperial figures).
- **Two-hero games:** a hero's second activation waits until every hero has had a first.

Settled as the engine had them:
- hostile figures cost 1 more to enter;
- impassable borders keep adjacency and let sight through;
- conditions and Blast need damage, and Blast hits everything next to the target;
- wounded heroes discard excess strain and act normally; withdrawn heroes never activate again;
- deployment includes the point's own square;
- the Officer's order.

Still open (the Rules Reference Guide): diagonals past corners, counting spaces, lines touching figures and walls (so symmetry), adjacency and Reach sight, Stunned, Bleeding, Weakened, Hidden, Massive, blocking terminals, event-deploy timing, the skirmish half of interacting.

## 5. Unit cards: read and corrected

Read from the cached card sheets: Stormtrooper and its elite, Imperial Officer and its elite, Probe Droid and its elite, E-Web Engineer and its elite, Royal Guard, Nexu, AT-ST, plus Fenn, Gaarkhan and Diala (both sides). `tactics/units.lua` now matches them, each unit marked `confirmed`, and `test/ia-units.lua` holds every number.

The first draft was well off on:
- the Probe Droid: speed 3, dice, surges, and Self-Destruct is end-of-round;
- the Royal Guard: 8 health, speed 5, Reach;
- the E-Web: cost 6, speed 2, +3 accuracy, Assault;
- the Nexu: cost 4, dice, Mobile, Bleed on every attack;
- the AT-ST: two black dice, +3 accuracy, Awkward;
- Gaarkhan (14 health) and Diala (12 health);
- Squad Training, which needs the attacker beside another Trooper.

New small rules the cards need, all tested:
- a recover-damage surge;
- printed accuracy and block;
- an attack that always bleeds;
- Assault;
- Awkward.

Still open:
- hero starting weapons (class decks not cached);
- base sizes (not printed on the cards);
- the remaining abilities marked not built: rerolls, Cleave, Self-Destruct, Sentinel and the like.

## What needs The User

1. Switch the Learn to Play PDF on the table to its Rules Reference Guide state once, to cache it, and Legends of the Alliance too if wanted. That settles the open readings.
2. Draw the Aftermath story card and press its button once, to cache the map and tile models, and read where the four terminals, three crates, door and entrance token land, to confirm the offline fit (D3). The User's own library has no numbered tiles or campaign map, so this is still needed.
3. Optionally, take out the three heroes' class decks once, to cache the starting weapons.
