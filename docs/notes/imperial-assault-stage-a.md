# Imperial Assault: stage A answers, offline (11 November 2026)

Notes for the orchestrating session to fold into `docs/imperial-assault.md`. Everything here comes from the cached save of **Imperial Assault 3D** (Workshop 1595192931): its scripts, object names, descriptions and positions. It's in Buddy's own words, and nothing from the books or images is stored.

**The big finding:** on 11 November none of the key files were cached: no PDFs, no Aftermath map, no card images. Nothing that lives in an image or a PDF could be read offline: rules text, mission texts, card abilities or the shapes of map tiles.

**Correction, 12 November.** The first count said none of the 1,553 assets were cached. That was wrong: the file names in TTS's cache put the numeric ugc id directly before the hash, and the matcher picked up the wrong 40 characters. Counted properly, 84 assets were cached before The User loaded the mod. 335 of 1,555 were cached just after the load. See "Update after the live load" below.

## The plan's questions

### 1. Mission texts: is the Campaign Guide one of the unnamed PDFs?

**Unknown, and not answerable offline.**
- The two unnamed PDF objects are `26245a`, beside the Imperial side, and `c80a66`. Neither is cached.
- The named PDF (Learn to Play) has the Rules Reference Guide and Legends of the Alliance as its other states. Neither of those is cached either.
- The mission objects in the mod don't carry mission text. The Aftermath story card has no description or script beyond "Story Card"; the notebook says the mod author made it by copying another card.

**What's missing for the mission script:** the mission's setup, events, reinforcements and goals, all of which live in the Campaign Guide. To get them, either:
- a live load caches the unnamed PDFs, then one of them is viewed to see whether it's the guide (paraphrase only, never stored);
- or the player's own copy of the book.

So the Aftermath mission script is not drafted.

### 2. Maps: what does the map table hold, and can a map become a grid?

The global script's `Maps` table has 211 entries, 135 of them in use (the "138" counted earlier included a few others).
- **116 are whole 3D map models**, taken out of a set bag by mission name: Core, Hoth, Twin Shadows, Bespin, Jabba's Realm, Lothal, the additional missions and one raid map. The entry gives only where the model goes on the table, its rotation, scale and the table surface.
- **19 are flat images** (Heart of the Empire and the tutorial), spawned as tiles. Those entries also list door positions and door health, crates, mission tokens, faction tokens and terminals.

**Can a 3D map become a grid?** Partly, offline. Aftermath's model (the one in the Core 3D maps bag) is built from eight Core tile models ("Core 22", "Core 18" and so on), with a door, four terminals, three crates, the Rebel entrance token and other markers attached. (The first version of this page said three terminals and described the wrong model: GUID `3f7997` is shared by Aftermath and by Siege on Geonosis in the Lothal 3D maps bag, and the first read took the latter. Corrected on 17 November 2026; see `docs/notes/imperial-assault-mod-features.md`, D3.)
- **Known:** their positions fall exactly on a square grid, one square being 30/7 of the model's local units. So where each tile and marker sits is known (`tts/imperial-assault/maps/aftermath-placement.lua`, high confidence). Laid over the Campaign Guide's grid, every terminal, crate and the entrance lands on a square of the same kind, and the door on the edge between columns 6 and 7 at rows 6 and 7. That fit is offline, to be confirmed live.
- **Not known from the model:** which squares each tile covers, its walls and its terrain. That is in the tile meshes, which aren't cached. The guide's own map gave Buddy's grid (`maps/aftermath.lua`).

With a live load, each tile's footprint can be read from its cached mesh or seen on the table, and the grid written in Buddy's format (`maps/FORMAT.md`). The flat-image maps can be read from their images in the same way as Horrified's board.

### 3. The mod's script: deployment, dice, threat, campaign logs

- **Missions:** taking a story or side-mission card out of its deck gives it a button. The button calls `LoadMap`, which places the map, and the map model's attached doors, terminals, crates and markers are let go onto the table. `clearmap` removes it all and resets the round and threat.
- **Deployment:** a deployment card gets a button when it leaves its deck. The button calls `Spawn`, which puts out the group's figure tokens, each with a health bar in the global UI. The unit numbers the script uses (health, endurance, figures per group and the dice its roller uses) are in its `Cards` table; speed, costs and abilities are only on the card images. The mod doesn't place figures on deployment points; people do.
- **Dice:** the script spawns physical dice on a tray, rolls them and reads their faces against a face table (`Die_Reference`), then announces range, damage, surge, block and evade. The face table is now in `rules-coverage.md`.
- **Threat, threat level and round:** global variables. The panel's UI buttons check that the clicker is Black: `ThreatAdd`, `ThreatSub`, `ThreatLevelAdd` and `EndofRound` (which adds the threat level to threat and advances the round). They can be read with `getThreat`, `getRound` and `getThreatLevel`, and set with `setThreat`, `setThreatLevel` and `setRound`, which are open to any script (they check no colour, print nothing and have no cap). The first version of this page said they changed only through Black-only functions; the 17 November 2026 audit corrected that.
- **Campaign logs:** seven log tokens, one per campaign. Each script builds a sheet of checkboxes, counters and text boxes and saves it with the table. Filling one in from Buddy's campaign record needs a live check of whether its fields can be set by script.
- **Recommendation:** use the mod's map loading (it's reliable data) and its threat and round trackers. Place figures and roll dice in Buddy's own rules logic, then mirror the result on the table, as Horrified does. The mod's dice and deployment are built for people clicking.

### 4. The games master colour, and hidden material

- **Black is the games master.** By convention, Black plays the Imperial side. The global script's `Spawn` refuses only White, and files a card's group by the colour that spawns it: as Black into the Imperial bars, as any other colour into the Rebel bars. The rule that only Black may click Imperial cards is commented out in the code. Only the threat and round panel's click handlers check for Black. (The first version of this page said the script lets only Black use the Imperial card buttons; corrected on 17 November 2026.)
- Black has a hand zone (`0fd49a`) on the Imperial side and a fog-of-war area covering that side.
- **Hidden material:**
  - the GM Only Objects bag (`0cd670`, inside the fog), with pieces for particular missions;
  - the agenda decks and Imperial class decks inside each campaign bag;
  - the order of every story, side-mission, reward and item deck;
  - anything in Black's hand zone.
- The Rebel hand zones hold nothing secret from the GM. Buddy reading the GM's material is expected; the job is never to pass it to a Rebel seat's view.
- The earlier survey listed a Grey hand zone; it is Black.

### 5. Scale

The table has 143 top-level objects; 1,579 counting everything inside bags and decks. Buddy's own survey (`tts/workshop/survey.lua`), run offline over the save's top-level objects as a fake table, covered all of them in one page of 26.6 KB in 1.4 seconds. A live survey of the top level is quick. The bags are better read by name and contents than object by object, which is what the profile does.

## What was built (offline)

- **`tts/imperial-assault/maps/FORMAT.md`**, `maps/map.lua` and `maps/training-yard.lua`: Buddy's grid format, its loader and checker, and an original practice map. `test/ia-maps.lua` checks the format and that every square is reachable. Committed early (ab307db) for the tactics session.
- **`tts/imperial-assault/rules-coverage.md`**: the rules with test positions, each marked sure or check.
- **`tts/imperial-assault/profile.lua`**, drafted: seats and the GM colour, the GM's fog area, the mod's controls, the campaign bags and the Core Set's decks, hero sheets, logs, hidden material, pieces and trackers, PDFs, the map table, unit and hero numbers, and Aftermath's card and map. Tested by `test/ia-profile.lua`.
- **`tts/imperial-assault/maps/aftermath-placement.lua`**: the mod's own Aftermath model on the square grid: eight Core tiles, four terminals, three crates, the door and the Rebel entrance, with the guide square each lands on, without tile footprints. (First written from Siege on Geonosis's model, 17 tiles and 12 markers, by mistake; replaced on 17 November 2026.)
- **`tts/imperial-assault/rule-sheet.md`**: the core game in Buddy's words, about two and a half pages, drafted, with uncertain points marked *(check)*.

## What needs a live game, or the user's say-so

- **One live load of the mod** in TTS caches its assets. Then, viewing only:
  - the tile footprints, for Aftermath's grid;
  - the Rules Reference Guide, to settle the "check" rules;
  - whether an unnamed PDF is the Campaign Guide, for the mission script;
  - the unit cards' speed, costs and abilities.
- **Or, with the user's OK,** fetch those few files from the mod's own links. Downloads need the user's explicit permission, so none was made.
- **Driving the mod as Black:** calling the threat and round functions, loading a map from the story card, and whether the campaign log can be filled in by script.

## Update after the live load (12 November)

The User loaded the mod in TTS on the host, which cached 335 of the save's 1,555 assets. Now cached:
- Learn to Play, and both unnamed PDFs;
- the deployment card sheets for every Core Set unit;
- most of the table's own models.

Still missing:
- **the Rules Reference Guide and Legends of the Alliance.** They are other states of the Learn to Play PDF object, so they cache only once that object is switched to them;
- **the Aftermath map model and its tile models**, which cache when the story card's button loads the map;
- **the flat Aftermath image** in the Maps bag.

**The two unnamed PDFs**, viewed, neither is the Campaign Guide:
- `26245a` (three pages) is the mod's own guide to its on-screen controls.
- `c80a66` (two pages) is a map sheet for one extra mission.

The Campaign Guide is not in the mod. But the Learn to Play guide prints Aftermath's whole mission entry, so the mission script was drafted from it after all: see `imperial-assault-live-load.md`.
