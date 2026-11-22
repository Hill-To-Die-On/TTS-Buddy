# Imperial Assault: Buddy as the Imperial player and games master

Written 11 November 2026. This is a plan, not yet built. Work starts once Horrified has been played live and taught. It is the next step up: Buddy plays the Imperial side of a campaign, which in Imperial Assault also makes it the games master.

## What Buddy has to do

In a campaign, one player runs the Empire against one to four Rebel heroes. That player is more than an opponent:
- **Runs each mission:** reads out the briefing and the story at the right moments, keeps the mission's secrets until they are revealed, and watches for every trigger point on the map ("when a door opens", "at the end of round 4", "when a hero enters this area").
- **Knows both sides' win conditions,** keeps them up to date as the mission changes, and declares when the mission ends and who won.
- **Plays every Imperial unit:** deploys groups and reinforcements, spends threat, activates each figure, moves on the grid, checks line of sight, and attacks with the right dice and abilities.
- **Carries the campaign between missions:** rewards, experience, credits, influence, class upgrades, agenda cards, side missions, and which mission comes next.

Each of those is a job a person could get wrong, and Buddy must not. So the same rule as before applies: the rules logic decides, Buddy chooses.

## The table

**Imperial Assault 3D** (Workshop ID 1595192931) is the mod to use. It's the only one of the two with the campaign, and the local copy was downloaded on 8 November 2026, so it matches what TTS loads. From a read-only survey of the cached save:
- 1,579 objects, about 1,260 of them named and 850 described.
- A 346 KB global script that builds maps from a table of 138 maps, rolls dice, tracks threat, rounds, credits and experience, and handles statuses.
- Seven campaign logs (the Core Set, Jabba's Realm, Return to Hoth, Heart of the Empire, and three mini-campaigns). Story, side-mission, reward, supply and agenda decks for each.
- Doors, terminals, crates, mission and faction tokens, fog of war, and five hand zones.
- 39 Imperial units on deployment cards (75 with mercenaries), Imperial class decks, 126 agenda cards, 16 hero sheets and 25 hero class decks.
- Five PDFs: Learn to Play, the Rules Reference Guide, Legends of the Alliance and two unnamed ones. The mod has objects for missions such as Aftermath, the Core Set's first mission.
- Imperial controls are meant for the games master's colour (Black) only.

The other mod, the Scripted Skirmish Table, is two players only with no campaign. It may still be useful later for testing dice and line of sight.

## How Buddy can manage it

**Three layers, kept apart.**
1. **Tactical rules.** Pure rules logic, like Flamme Rouge's and Horrified's:
   - the map as a grid of squares, with walls, blocking and difficult terrain, doors and impassable edges;
   - figure sizes, movement points and line of sight;
   - attack pools with the real dice, surges, accuracy, range and conditions;
   - each unit's abilities as data.
2. **Mission scripts.** Each mission becomes a small script in Buddy's own data format, not prose:
   - a setup;
   - the deployment groups and reinforcements;
   - events with a condition and its effects (reveal a briefing part, open a door, deploy a group, change a win condition, end the mission);
   - both sides' current win and loss conditions.

   The rules logic runs the script, so trigger points are checked every time, not remembered. The story text Buddy reads out is its own short paraphrase, never the book's wording.
3. **The campaign.** A campaign record kept in game memory for each play group: missions played and their results, the next mission choices, rewards, experience, credits, influence, threat level, Imperial class upgrades, agenda cards held, side missions in play. The mod's campaign log can be filled in from it.

**Hidden information.** As games master Buddy knows things the Rebels mustn't: the agenda hand, class upgrades not yet played, the rest of a mission's briefing, reinforcement plans. The view rules from Horrified apply. Rebel seats see only what is public, and nothing the Imperial seat knows reaches a Rebel seat's view, the history or the chat until the mission script reveals it.

**Seats.** Protocol version 2 from Horrified: the Imperial seat is a Buddy, the Rebel seats are people (later, Buddies too). Buddy has to use the games master colour that the mod's controls expect.

**Who decides.** Within an activation, a rules-based tactical player (move to cover, focus fire, protect objectives, use the right ability). Above that, a stronger model or a desktop assistant for the bigger choices: where reinforcements go, which agenda card to play, when to push for the objective. That's where the larger local model or Claude through the assistant route earns its keep. Every choice still comes from the legal options.

## The questions to answer first

1. **Mission texts.** The mission briefings, story and setups live in the Campaign Guide. Is it among the two unnamed PDFs? If not, the mission scripts will need the player's own copy of the book, or the mission objects in the mod, as their source.
2. **Maps.** Can each of the 138 maps be read into a grid (squares, walls, terrain, doors) from the map table plus the tile images? Line of sight depends on it, so it has to be exact.
3. **The mod's script.** Can Buddy drive map loading, deployment, dice and the trackers through the mod's own functions without breaking them? Or should it place pieces itself, as it does in Horrified?
4. **The games master colour.** Can Buddy act as Black, and does any of the mod's hidden material sit in hand zones Buddy would have to read?
5. **Scale.** How quickly can Buddy survey 1,579 objects? The answer guides how much is surveyed by name and how much is read from the global script's map table.

## Stages

**A. Survey (live).** Load the mod, attach alongside its scripts, survey everything, read the map table, find the mission objects and PDFs, and answer the questions above. Record what is public and what the games master holds.

**B. Rules and one mission, drafted.**
- An own-words rule sheet for the core game, and a list of rules with test positions.
- The grid for the first mission's map.
- Tactical rules logic covering movement, line of sight and attacks for the units in that mission.
- That mission's script, drafted and tested, including every trigger and both win conditions.

**C. Play the first mission.** Buddy as the Empire and games master, a person as the Rebels, the guided mode from Horrified so the person is told what is happening, and Buddy asking before acting while its rules are drafted. A benchmark against a scripted Rebel player first.

**D. The campaign.** The campaign record, the stage between missions (rewards, purchases, experience, the next mission), and the next missions, each learned through the same chain of survey, rule sheet, script and tests. Each one starts drafted.

**E. Teach it.** Lessons and a guided first mission, as for Horrified, with Buddy reading out the briefing as games master.

## Progress

**Stage A, survey: done offline on 11 November 2026.** Full notes are in [the stage A notes](notes/imperial-assault-stage-a.md).
- **Blocker: the mod's files aren't on this PC.** It has never been loaded here, so none of its 1,553 files have been downloaded: no map models or images, no card images, no PDFs. One live load in TTS would download them all.
- **The mission texts:** whether either of the two unnamed PDFs is the Campaign Guide can't be told until they're downloaded. The mod's Aftermath story card carries no mission text.
- **The map table:** 135 entries are in use. 116 are whole 3D map models placed from a bag, and 19 are flat images that also list their doors, crates, tokens and terminals. Aftermath's pieces sit on a square grid and fit the Campaign Guide's grid offline, so where every tile and marker goes is known (to be confirmed live). The tile meshes and images, which show each tile's walls and terrain, are in the files not yet downloaded; the guide's own map gave the grid.
- **The mod's script:**
  - drawing a story card gives it a button that loads the map and pieces;
  - deployment cards spawn figure tokens;
  - dice are physical and read against a table of faces;
  - threat and round change only through functions limited to the games master colour, Black.
  - The plan is to use the mod's map loading and trackers, but roll dice and place figures in Buddy's own rules logic and mirror the result on the table, as with Horrified.
- **A second source, 12 November 2026:** The User's own game library has skirmish map images, the Heart of the Empire campaign guide and the campaign logs. Its "map sheets" are the skirmish maps assembled for printing, with no tile numbers, so they can't give a campaign map's grid. They will serve line-of-sight tests. It doesn't have the Core Campaign Guide or the Rules Reference Guide. As with the mod, nothing from the library goes into Git. Working files Buddy derives from it are kept in the library itself.
- **What the games master holds, hidden:** the GM Only bag (under fog of war), the agenda and Imperial class decks, the order of every deck, and Black's hand.

**Stage B so far.**
- `tts/imperial-assault/profile.lua` describes the table, drafted and mostly high confidence. Unit speeds, costs and abilities are missing because they're only on the card images.
- `tts/imperial-assault/rule-sheet.md` is Buddy's own-words rule sheet. `rules-coverage.md` lists every rule with a test position, each marked sure or to check against the Rules Reference Guide.
- `maps/FORMAT.md` and `maps/map.lua` set out the grid format, and `maps/training-yard.lua` is an original practice map. Aftermath's playable grid is `maps/aftermath.lua`, and `maps/aftermath-placement.lua` holds the mod's own Aftermath model (eight Core tiles, four terminals, three crates, a door and the Rebel entrance token), which fits that grid offline and is to be confirmed live. The placement file first described Siege on Geonosis by mistake (the same model GUID, in the Lothal bag).
- **The tactical rules engine is built** in `tts/imperial-assault/tactics/`, with a full reference in its README. It covers:
  - the six dice, using the mod's own face table;
  - units as data;
  - movement, line of sight and counting spaces;
  - activations, attacks, surges, conditions, rounds, deployment and reinforcement;
  - a list of legal choices for the figure activating.
- **Tests:** every rule on the coverage list has one, except extra attacks, rerolls, attribute tests and the mission layer. There are also thousands of line-of-sight checks and ten seeded skirmishes played to the end with every state checked.
- **Readings still to confirm against the Rules Reference Guide:** 26 of them, listed in the README. The main ones:
  - Moving into a hostile figure's square costs one extra point, and passing through is allowed. The plan's first draft said moving next to one costs extra; the coverage list's reading was used.
  - A diagonal move past a wall end or blocking terrain is refused.
  - Range is counted around blocking terrain.
  - A sight line touching a figure's edge is clear.
  - Under these readings line of sight is not always two-way: 4 of 91 sampled pairs on the practice map see one way only. If the game means it to be two-way, a reading will have to change.
- **Every unit's stats are from memory and marked to confirm** against the cards, which aren't downloaded yet. The dice from memory were wrong on four of the six colours, which shows why confirming matters.

**The first live load, 12 November 2026.** The User loaded the mod once. Full notes are in [the live-load notes](notes/imperial-assault-live-load.md).
- **Downloaded:** 335 of the 1,555 files. That includes the Learn to Play guide, both unnamed PDFs, the Core Set deployment cards and the hero sheets.
- **Still missing:**
  - the Rules Reference Guide, which is another state of the Learn to Play object;
  - Aftermath's map and tile models;
  - the heroes' class decks.
- **Neither unnamed PDF is the Campaign Guide.** One is the mod's controls guide, the other a map sheet for one extra mission.
- **Aftermath is drafted anyway.** The Learn to Play guide gives Aftermath's mission entry in full. It's now `missions/aftermath.lua` in Buddy's own format and words. That covers:
  - the setup, the starting and reserved groups, and the terminal and door rules;
  - the Fortified and Lockdown events;
  - both sides' endings and rewards.

  A checker and tracker in `missions/mission.lua` say which events and ending fire as facts come in. Positions wait for the grid.
- **The unit cards were read.** Every Core unit Aftermath uses, plus a few more, is confirmed in `tactics/units.lua`. The draft from memory was well off on the Probe Droid, Royal Guard, E-Web, Nexu, AT-ST and two heroes.
- **The rule readings:** the Learn to Play guide settled the ones it covers.
  - **Changed:** line of sight now uses any two corners of the target square and the two lines may not overlap. Also changed: the order of the status phase, the attack limits, and large figures moving diagonally. Reinforcing, doors and two-hero activations changed too.
  - **Still open, for the Rules Reference Guide:** about a dozen readings, among them whether sight is two-way. Two one-way pairs remain on the practice map.
- **Still needs The User, once each:**
  - switch the Learn to Play PDF on the table to its Rules Reference Guide state;
  - draw the Aftermath story card and press its button, so the map caches and the grid can be read offline;
  - optionally, take out the heroes' class decks, so their starting weapons cache.

**The official books, 12 November 2026.** The User added the Core Campaign Guide, the Rules Reference Guide, the FAQ and the expansion rulebooks and guides to their own library. That settled most of what the live load couldn't. Extracted text and page scans stay in the library; Git holds only Buddy's own words and numbers.
- **Aftermath's grid** is in `maps/aftermath.lua`, read from the Campaign Guide's map. It holds:
  - 69 squares and twelve walls;
  - the Storage Room shelf as blocking edges;
  - a two-square door, the only way indoors;
  - a pool of difficult terrain;
  - the entrance, four deployment points, four terminals and three crates;
  - the Storage Room and the Atrium.

  The map format gained blocking edges and named areas.
- **The mission matches the guide.** It has four terminals, as the guide does. The three first read from the mod's markers came from Siege on Geonosis; the real Aftermath model has four too. Every object, point and starting figure has its square, and the checker cross-checks a mission against its grid.
- **The Core campaign's structure** is data in `missions/core-campaign.lua`:
  - the log's 11 stages, with threat levels 2 to 6;
  - all 30 missions;
  - which story mission follows each side's win, through to the two finales;
  - the forced mission and the side-mission decks.

  Each mission's own script is still to draft.
- **Every open rule reading is settled** against the Rules Reference Guide and the FAQ. The rulings are listed in `tactics/README.md`.
  - Sight lines go to two corners of the target square that share an edge. That reverses the Learn to Play reading.
  - Sight is not always two-way, and the book's own examples show it.
  - A diagonal step is refused only where obstacles meet from both sides.
  - Counting spaces, adjacency, Massive, Stunned, Weakened, deploying and threat changed to match the guide.
- **Abilities built:** rerolls, Cleave, attribute tests, Sentinel, Self-Destruct, Charge, Pounce, Executive Order and more, each test-first.
- **Still open:**
  - Hidden and Bleeding, whose cards aren't in the books.
  - The heroes' weapons in play. Their class decks are now read for the campaign (below), but the weapons' attacks belong to the tactics engine.
  - Command cards, and what class and agenda cards do in play. The campaign layer below keeps their ids, costs and summaries.
  - Placing the grid on the TTS table. The mod's 3D Aftermath fits the guide's grid offline (square (c, r) at table x = 6c - 40.5, z = 26.5 - 6r), but one live load in TTS is still needed to confirm it by reading the door, terminals and crates.

**The campaign layer, 12 November 2026.** A Core campaign can now run in the rules logic from Aftermath to a finale, with the record carried between missions. It's in `tts/imperial-assault/campaign/`, with a full reference in its README.
- **The campaign record** is plain data that saves as JSON. It holds:
  - the heroes with their XP, items, class cards and rewards;
  - credits, influence, the allies;
  - the Imperial class, its cards and XP, and the agenda deck, hand and cards in play;
  - the side mission deck and the active side missions;
  - the item decks;
  - every mission played, with its winner, threat level and facts;
  - where the campaign log stands.
- **Starting a campaign:** two to four heroes, each with their free class cards and starting item, and the Heroic or Legendary reward for three or two heroes. The Imperial class, six agenda sets, and the side mission deck: red for the heroes in play, four green chosen by the heroes, four grey at random.
- **After a mission:** its effects (XP, credits, influence, mission cards, rewards, allies, forced missions) and 50 credits a crate. The next story mission comes from `IACampaign.next`, and side missions are drawn as the rules say.
- **The stage between missions** is a list of legal choices with one function to apply each. Buddy, a person or an assistant can make them:
  - the Rebel upgrade stage: class cards, then items drawn by the log's tier (one more with Jyn's Smuggler's Luck), with selling;
  - the Imperial upgrade stage: class cards, then four agenda cards drawn in secret and bought with influence;
  - the next mission: story, finale, any active side mission, or a forced mission first.
- **The Rebels' view** leaves out the agenda deck and hand, the agenda cards drawn and the side mission deck.
- **Card data** in our own words and numbers (`campaign/cards.lua`): the three Item decks with tiers and costs, the Supply deck, the Reward cards, the six heroes' and three Imperial class decks with XP costs, the six Core agenda sets, and the side mission cards. They were read from the mod's cached card sheets and, for the heroes' class decks, from cards.boardwars.eu. The crops are in the library. Two findings:
  - Impounded and Wanted are forced missions bought as agenda cards, not active side missions.
  - The mod files Lord Vader's Command with the Core agenda sets, but it belongs to the Darth Vader pack.
- **Game memory:** `src/ia-campaign.js` keeps one record per play group in `campaigns/` under Imperial Assault's game folder. A damaged file, or one from a newer Buddy, is moved aside, never overwritten. The file holds the Empire's secrets (the agenda hand and deck, the side mission deck) in plain text on the player's PC, so it works on trust.
- **Mission results:** the campaign takes them as the mission format makes them: every ending of every Core mission, from the mission tracker, is applied in a test. That covers Captured forced by both the mission and the campaign structure (queued once), Generous Donations' scored ending with no winner, and reward cards named as printed.
- **Tests:** the rules on a made-up card set, the card data, saving in game memory, and 60 seeded whole campaigns. Each campaign uses stubbed mission results and checks the record after every step. Between them they reach every story mission, both finales, Captured and the agenda missions.
- **Still open:**
  - Card effects in play belong to the tactics engine.
  - The extra side mission on the separate log sheet is still unsettled.
**Buddy's Imperial player, 12 November 2026.** It's in `tts/imperial-assault/player/`, with a full reference in its README.
- **The Imperial player** (`IAImperial.choose`) always returns one of the legal choices. It reads the mission's endings to know what to protect, how long to hold out and whether wounding every hero wins. It reads its reserves and unrevealed events from its own view, and nothing the Rebels keep to themselves.
  - It focus-fires, using exact odds from the dice and the chance of wounding.
  - It weighs the heroes' sight lines and expected attacks against each square.
  - It guards threatened terminals so they gain a block, and stands in the doorway the heroes need.
  - It uses the Officer's order, Self-Destruct, rerolls and surges as the rolled dice make best.
  - It spends threat on reinforcements and redeployments near the fighting.
  - Its 25 weights are named settings, like Horrified's, so they can be tuned and kept in game memory.
- **Bigger choices** go through lettered questions with the rules-based answer as the default: spending threat, where a group deploys (a point or a square in an area), a mission's choices such as Aftermath's Lockdown, and between-mission choices such as agenda cards and upgrades. The Node side can pass them to a stronger model or a desktop assistant. A letter that wasn't offered keeps the rules-based answer.
- **A scripted Rebel player** goes for the objective, opens the doors in the way, kills the door blockers and terminal guards, weighs Imperial fire, rests and strains. It is only for tests and benchmarks.
- **An offline games master** (`IAMatch`) plays a mission to its end:
  - the tracker decides what fires, and the match carries it out: deploys, tougher terminals, a resealed door, a new deployment point, the mission's choices;
  - it runs the status phase's deploy-and-reinforce step;
  - it applies the three-hero rule: from round 2 one hero holds a second activation token, passed on each round (Rules Reference, Status Phase).
- **Three gaps in the tactics rules** are worked around in the match and recorded in Project Memory's contradictions page for the tactics session:
  - attacks can't target objects, so terminals stand on their squares as objects;
  - a mission's door lock stops the heroes too;
  - the state check refuses the Self-Destruct pause.
- **The benchmark** (`test/bench/ia-bench.mjs`, outside `npm test`, 4 workers by default) plays every mission with a grid (all 30 Core missions and the Tutorial; the figures below are from when Aftermath was the only one). Buddy's Empire plays against the scripted Fenn, Gaarkhan and Diala.
  - **The Empire won 48 of 60 games on fresh seeds (101 to 160): 80.0%, with a 95% interval of 68.2 to 88.2%.**
    - 12 games ended with every terminal destroyed. The other 48 ended at round 6 or with every hero wounded.
    - Games lasted 5.0 rounds on average. 1.2 terminals were left, 2.75 heroes were wounded and 2.3 Imperial figures were defeated.
  - **Tuning, on seeds 1 to 40:**
    - the built-in weights won 75.0% (59.8 to 85.8%);
    - `guard=8` won 87.5% (73.9 to 94.5%);
    - `guard=3` and `blockDoor=14` changed nothing.
  - **That is above the 40 to 60% the game intends, and the Rebel side is the gap.** The scripted heroes have no class cards, items or the three-hero Heroic reward cards. Before the three-hero token rule was added, the Empire won every game. With two tokens for every hero, it won 25%. So the built-in weights stay, and the live game should settle where they land against people. `guard` is the strongest lever.
  - **Time per choice in Fengari, with 4 workers:** 71 ms on average for the Empire (slowest 1.3 s, about 150 choices a game) and 145 ms for the Rebels. Running 16 workers at once made single choices take up to 30 s.
- **Tests:** `test/ia-player.lua` checks that every choice is legal and that games finish. It checks that the Empire never reads a Rebel secret and that each view holds only its own side's secrets. It also has hand-built positions with a clearly best move: shoot the nearly wounded hero; damage or accuracy surges by range; Self-Destruct or not; step into the doorway; reseal the door or harden the terminals; reinforce at the threatened terminal. It covers the lettered questions and the token rule too.
**The table agent and the Node side, 12 November 2026.** Built and tested offline. The live check is still to do: host TTS was closed, and the test VM froze before TTS could start. The split of the work is in [the Core campaign plan](imperial-assault-campaign.md).
- **Seats:** Black is Buddy, the Empire and games master, and can't be taken over. The Rebel seats are people, each with a hero: Fenn, Gaarkhan or Diala, the heroes the rules have so far.
- **The map is the mod's own 3D map, with Buddy's own grid as the fallback.** The mod's Aftermath model (the one in the Core 3D maps bag) fits the Campaign Guide's grid offline: its four terminals, three crates and Rebel entrance token land on squares of the same kind, and its door on the edge between columns 6 and 7 at rows 6 and 7 (`docs/notes/imperial-assault-mod-features.md`, D3, and `maps/aftermath-placement.lua`). That fit is still to be confirmed live. An earlier offline check said it didn't match; it had read Siege on Geonosis, which shares Aftermath's model GUID `3f7997` in the Lothal bag. Buddy loads the mission on the mod's own map and moves the mod's own figures to the layout in D3 (origin x -1.5, z -0.5, square 6.0, no turn): the heroes' figures from their sheets, and each Imperial group spawned from its deployment card through the mod, one card at a time, with Buddy's health, conditions and activations pushed to them. If the live reading disagrees, Buddy falls back to its own grid, drawn on the table where the mod puts Aftermath, with its own pawns and blocks for the terminals and crates.
- **Playing:**
  - People move their hero's figure (or Buddy's pawn on its own grid), and Buddy reads where it was put down. Every choice is also a button on Buddy's board beside the map, and Done ends an activation.
  - Dice are rolled in the rules logic and shown in chat and on the board.
  - Threat, threat level and round follow on the mod's own trackers. Its setters (`setThreat`, `setThreatLevel`, `setRound`) are open to any script and print nothing; only the panel's click handlers check for Black. (An earlier version of this page said the trackers changed only through Black-only controls.)
- **As games master** Buddy reports every fact to the mission tracker and carries out what fires:
  - the reserves at Fortified, with the Empire choosing the E-Web's point;
  - Lockdown's choice;
  - the reinforcements in each status phase;
  - the endings, said in our own short words.
- **Secrets:** the Rebels never see the reserved groups, the mission's events before they fire, or the Empire's choices. Those are only in Black's view.
- **The Imperial player** plays the first legal choice until ia-player's is in.
- **After a mission** the result goes to the campaign stage, whose choices for the Rebels show on the board.

**The Rebel Buddy, 12 November 2026.** Buddy can now play one Rebel hero beside a person while another Buddy seat runs the Empire: `IARebel` in `tts/imperial-assault/player/rebel.lua`. The API for the table agent is in that folder's README.
- **One hero, only the Rebel view.** It chooses from the legal choices for its own hero and never sees the Empire's reserves, unrevealed events, agenda or class cards. A test checks this with paired states that differ only in those.
- **A teammate.** It goes for the Rebel objective and leaves the person's hero the objective it is better placed for. It shares out objectives when there are two it can reach, covers the person's hero by hitting what threatens it, and keeps off the person's way. It may wait so the person's hero goes first. Each of these is a named weight.
- **Asking first.** Anything that moves or uses the person's hero, such as Gideon's Command on them, comes back as a proposal for a yes or no. So does spending the shared credits, the next mission, and ending the stage between missions. It decides its own hero's moves and class cards itself, with a one-line reason.
- **The same code in script mode** (`IARebelBot`) is the scripted stand-in for the person in benchmarks.
- **The match now uses the tactics' own objects and per-side door locks.** The three tactics gaps it worked around are fixed upstream.
- **Benchmarks, Aftermath, 4 workers:**
  - **Two heroes** (a scripted person and the Rebel Buddy, a pair from the six heroes drawn for each seed, seeds 1 to 60): **the Empire won 60 of 60; the Rebels 0% (95%: 0 to 6.0%).** With both heroes scripted on the same pairs it was the same, 60 of 60.
    - The Buddy team destroyed a little more (2.53 terminals left against 2.32 for the scripted pair) and defeated more Imperial figures (1.87 against 1.12).
    - Two heroes are wounded by round 2 or 3. Aftermath's E-Web comes in focused and fires twice an activation, and the Legendary reward cards a two-hero party starts with aren't modelled.
  - **Three heroes, rerun on the full roster** (seeds 101 to 160): **the Empire won 51 of 60, 85.0% (73.9 to 91.9%); the Rebels 15.0%.**
  - **Both numbers should drop** once the heroes' class cards come from the tactics session. Rerun them then.

**Keeping the Empire's and the Rebels' players apart, 12 November 2026.** The separation is now structural, not just behavioural.
- **The Rebel Buddy decides from a copy.** `IARebel.choose(rv)` takes `IAView.rebel(state, tracker, opts)` and is never handed the live state or the tracker.
  - The copy holds the board, the legal choices, the endings and the revealed events.
  - From the tracker it reads only the mission's id, name and endings.
  - Nothing comes from the reserves, the unrevealed events, the hand, the Imperial settings or the Imperial secrets.
  - Between missions it decides from `IAView.stage`: the campaign layer's Rebel view, with no Imperial part, side deck, random state or influence.
- **The two players share no caches.** Each keeps its own memo of worked-out dice odds. Neither draws a random number.
- **`test/ia-separation.lua` checks it:**
  - no live table reaches a Rebel view;
  - whole games of Aftermath, Brushfire and Homecoming run with every Imperial secret raising on any read while the Rebels decide;
  - a game interleaved with each player thinking about another game, then forgetting, gives the same choices as one played straight;
  - paired states vary the real secrets in the real structures (events, reserves, agenda hand, class cards, settings) and get the same whole output, reasons included;
  - a real campaign record, through the campaign layer's Rebel view, gives the same stage output whatever its Imperial side holds.
- **Found on the way:** the offline match plays only some of the 30 missions to the end (Aftermath, Brushfire, Homecoming, Incoming, Indebted, Loose Cannon). It carries out only the mission-format features those need; most others fail at setup or stall.

**The benchmarks with the class cards in, 12 November 2026** (Aftermath, 4 workers, 60 games each):

| Rebels | Empire wins | 95% interval |
|---|---|---|
| Three scripted heroes (seeds 101 to 160) | 37 of 60, 61.7% | 49.0 to 72.9% |
| Two scripted heroes (pairs from the six, seeds 1 to 60) | 57 of 60, 95.0% | 86.3 to 98.3% |
| A scripted person and the Rebel Buddy (same pairs) | 59 of 60, 98.3% | 91.1 to 99.7% |

- **Three heroes are now at the band's edge.** The class cards brought the Empire down from 85.0% to 61.7%, and the interval covers 40 to 60%.
- **Two heroes still lose nearly every game.** The Legendary reward cards a two-hero party starts with aren't modelled, and Aftermath's focused E-Web fires twice an activation.
- **Tuning doesn't close that gap, so the built-in weights stay.** Both weight sets were run on 40 games against three heroes and against the person and Rebel Buddy pair:
  - less focus fire (`wound=6,lastHero=5,withdraw=4`): 62.5% (47.0 to 75.8%) and 97.5%;
  - a more cautious Empire (`exposure=1.5,approach=0.5`): 65.0% (49.5 to 77.9%) and 100%.

  The outcome is set by the Rebel side's strength, not by how the Empire weighs its choices.

**Every Core mission sets up offline now.** `IAMatch` sets up as the table does: positions group by group, worked-out numbers, doors as attackable objects, locked-door rules, `reachFrom`. Mission choices go through the tracker, and more facts are reported. It handles Arsenal dice too. `test/ia-match.lua` checks it.

The benchmark across all 30 missions (three scripted heroes, 8 games each, 240 games in 106 minutes) plays every one, but most results measure the scripted Rebels and the match, not the Empire:
- **The scripted Rebels go only for objects to destroy.** In missions won by escaping, carrying tokens or reaching a place, they don't know what to do, so the Empire wins 8 of 8 in most of them (95%: 67.6 to 100%).
- **Some missions end with no winner.** Captured, Fly Solo and Sorry About the Mess stalled in all 8 games, A Simple Task, Friends of Old and High Moon in some.
- **Effects the match doesn't carry out yet** (tests, rolls, moving or placing figures, interrupts, switching sides, healing without a named figure) are counted per mission.
- **Mostly Rebel wins:** Breaking Point, Generous Donations (scored, with no winner) and Under Siege show the Empire at 0 of 8.
- **Clearly in play:** Aftermath 87.5%, Luxury Cruise 87.5%, High Moon 75.0%, A Simple Task 62.5% and Friends of Old 50.0% (each of 8; intervals about 30 points wide).

A fair reading needs the Rebel player to understand every Rebel ending, and the match every effect. Those are the next steps for that benchmark.

**Whole campaigns offline, 12 November 2026.** `IACampaignPlay` (`player/campaign.lua`) plays a Core campaign from Aftermath to a finale entirely in the rules logic:
- every mission is played to its end by `IAMatch`, with Buddy's Empire against scripted heroes and a Rebel Buddy;
- each real result goes into the campaign record;
- the stage between missions runs through the players' legal choices: the Rebel Buddy's hero through `IARebel.stage`, the other heroes scripted, the Empire through `IAImperial`;
- the next mission comes from the campaign log.

The record is checked after every step. `test/ia-campaign-play.lua` runs one campaign with missions cut short, and `test/bench/ia-campaign-run.mjs` runs them in full.
- **Three heroes, seeds 1 to 12:** all 12 campaigns finished; the Empire won 12 (95%: 75.7 to 100%).
  - Of 154 missions, 146 ended by the mission's own rules, and the Empire won 125 of those (85.6%, 79.0 to 90.4%). 8 stalled.
- **Two heroes, seeds 1 to 12:** all 12 finished; the Empire won 12 (75.7 to 100%).
  - Of 157 missions, 149 ended by their own rules, and the Empire won 131 (87.9%, 81.7 to 92.2%). 8 stalled.
- **Four heroes, seeds 1 to 8** (an earlier run, before the Quick Draw workaround): all 8 finished; the Empire won 8 (67.6 to 100%).
- **The Quick Draw problem is counted apart and no longer skews results.** An interrupt that defeats a figure as its activation starts used to stop the mission, which then went in as an Imperial win: 31 of 403 missions in the first runs. The match now ends that figure's activation, as the rules do, and plays on. That happened 16 times in 13 missions with three heroes, and once with two. No mission stopped on a play error.
- **Every record check passed**, and no stage ever stalled or offered no legal choice.
- **Every Core mission was reached at least once:**
  - 27 of 30 in the runs above;
  - Incoming, Chain of Command and Last Stand only in a coverage run (`--rebel-story`, seeds 21 to 24), which enters story results as Rebel wins. The scripted Rebels never win the story missions that lead there.
- **The campaign win rates are not yet a fair measure.** The scripted Rebels go only for objects to destroy. Under Siege (the Empire won 0 of 23), Breaking Point and Generous Donations come out as Rebel results; nearly every other mission is an Imperial win.
- **Found, in other sessions' files** (all in Project Memory's contradictions page):
  - Incoming and Drawn In list Captured as a forced mission, and the campaign structure forces it again, so it was played twice. The runner now leaves forcing to the structure.
  - Generous Donations ends with `winner='none'`, which the campaign refuses. The runner hands it over as a Rebel result.
  - A reward card is named by its printed name in the missions and by its id in the campaign. The runner translates it.
  - The tactics keep a figure that an interrupt defeats as its activation starts (Jyn's Quick Draw) as the active figure, and their own state check then refuses the state. The match works round it (above) until ia-tactics fixes it.
- **Each workaround is marked `WORKAROUND` in the code** and listed in `player/README.md`, to come out when its fix merges.

**Sensible Rebels, and the balance against them, 13 November 2026.**
- **The four campaign workarounds are gone:** Quick Draw, Captured forced twice, Generous Donations' winner and reward-card names are fixed at their source.
- **Heroes claim the party's reward card.** Two heroes take Legendary. Three take Heroic: one starts with the second activation token, and the tactics pass it on.
- **The offline games master carries out the rules that make a Rebel objective,** as a person at the table would: interact (with its attribute test and the doors it opens), carry, escape, control, heroes at a target, and the mission's own tokens on the table.
- **The Rebel player pursues every kind of objective** from the public briefing: interactions, tokens to take, the way out with what it carries, targets to control, places to reach, figures to hunt, holding out. The scripted heroes share it, so the benchmarks test the Empire against Rebels that go for the mission. In A Simple Task, for example, the Rebels now steal the formula in about half the games, where before they never did.
- **Aftermath** (60 games each, 4 workers):

| Rebels | Empire wins | 95% interval |
|---|---|---|
| Three scripted heroes (seeds 101 to 160) | 16 of 60, 26.7% | 17.1 to 39.0% |
| Two scripted heroes (pairs from the six) | 33 of 60, 55.0% | 42.5 to 66.9% |
| A scripted person and the Rebel Buddy (same pairs) | 37 of 60, 61.7% | 49.0 to 72.9% |

  - Two heroes are now in or near the game's intended band.
  - Three heroes beat the Empire, and no weight fixes it. On 40 games each: `guard=2` 27.5%, `guard=8` 12.5%, `wound=22,lastHero=30` 25.0%, both of the first and third together 25.0%. The built-in weights stay.
- **Campaigns** (seeds 1 to 12; all 24 finished, every record check passing):

| Party | Empire won campaigns | Missions ended by their own rules: Empire won (95%) | Stalled |
|---|---|---|---|
| 3 heroes | 12 of 12 (75.7 to 100%) | 89 of 113, 78.8% (70.3 to 85.3%) | 33 of 147 |
| 2 heroes | 12 of 12 (75.7 to 100%) | 88 of 113, 77.9% (69.4 to 84.5%) | 34 of 147 |

  - **Missions that stand out:**
    - The Empire won every one of Captured, Drawn In, The Source and Desperate Hour, 48 plays combined; the story's later missions and the finale decide the campaign. Their Rebel objectives need what the offline games master doesn't carry out yet: a door locked to everyone opened by a test, incapacitated heroes, and figures that act after others.
    - The Rebels won every Under Siege (holding out) and Breaking Point. Generous Donations is scored, with no winner.
    - Aftermath went 15 of 24 to the Empire, A Simple Task 10 of 10.
  - **Stalls:** about a quarter of missions stalled (no ending within the choice limit), most of them missions whose Rebel ending needs one of those mechanics.
- **Fixed on the way:** the Rebel Buddy waited at an end-of-round card window, which counted as the choice of who activates (one mission stopped). A reward the Rebels give to a hero of their choosing (Viper's Den's Rebel Recon) now goes to the Rebel Buddy's hero (three results had been refused).
- **What would make the campaign numbers a fair measure:** the games master carrying out the remaining rule kinds, starting with the story missions above. The Empire's weights aren't the lever: on Aftermath they barely move the result.

**One mission runner for the table and the offline match, 13 to 17 November 2026.** `tts/imperial-assault/runner/` (`IARunner`, with its API and the table's part in its README) carries out the whole mission format on the tactics state. The table's `agent/play.lua` and the offline match had grown apart, and neither covered the format; now the offline match plays through the runner, and the table moves onto it next.
- **What it does:** the setup through `IAMission.start` (token deals, mission figures, named heroes' starts, required heroes, open groups, optional deployment), every rule kind, every effect, and every fact the tracker listens for. It uses the tactics' own primitives for incapacitated figures, figures that act after others, tests that open doors, doors that don't block one side, terrain from tokens, immunity, defence bonuses and neutral figures.
- **No Tabletop Simulator calls:** the runner produces presentation events (placed, moved, removed, doors, tokens, said). The table renders them; the offline match ignores them. Players answer the runner's decisions (mission choices, where to deploy, the Empire's threat plan) or pick from its legal choices.
- **Coverage test:** `test/ia-runner.test.js` (in `npm test`) reads `missions/FORMAT.md` and every Core mission, and fails on any rule kind, effect, deploy destination or fact the runner doesn't handle. It also sets up every Core mission.
- **Every mission played:** `test/ia-runner-missions.lua` plays each Core mission to an ending of its own, checking the state after every choice. In the last full run, both sides reached a win in 20 of the 30 missions. The Empire's win was missing in Breaking Point and Under Siege. The Rebels' win was missing in Desperate Hour, Last Stand, Captured, Homecoming, Target of Opportunity, The Source, Wanted and Temptation. The gaps are the players' (three heroes without items, too little time, an Imperial player that doesn't chase its own objectives), not missing rules. The runner README has the detail.
- **Mission data made structured where it was only text:** A New Threat deals its terminal colours; The Source's captured officer has his three options (move, open a door, secure a terminal); Captured's teleport places the figure; Wanted deals the keycard under a Trandoshan Hunter; The Spice Job's claims take the barrels; Imperial Hospitality's terminal test destroys it; Sorry About the Mess deploys Gerrin as a mission figure. `FORMAT.md` gained interact `takes`, `destroys`, `unlocks`, `effects` and `options`, the `secure` effect, `openDoor` near a figure, and `IAMission.applyEffects` for effects nested in a test or a roll.
- **The players learned the new objectives:** the Rebels go for doors a rule opens with a test, figures a rule names, objects a rule lets them attack, and their own per-hero interactions. They weigh a mission choice by what it would do. The Empire attacks objects its own ending needs and doors in its way, and takes interactions its ending names.
- **Campaign benchmark (cut short):** with three heroes the Empire won all 12 campaigns (seeds 1 to 12, 11 to 13 missions each, 0 to 2 stalled missions each). The run stopped when the session ended, after one of the two-hero campaigns (also an Imperial win), so the per-mission figures were lost. The benchmark now writes each campaign as it finishes (`--out PATH` also writes `PATH.partial.jsonl`).

**The Rebels play for the mission's win, and the offline Rebel view keeps the Empire's secrets, 17 November 2026.** In a live all-Buddy game of Target of Opportunity the Rebel heroes sliced the terminal and then spent six rounds trading shots, never touching the Archive door or the data core.
- **Why that mission is hard:** the data core is behind the Archive door, 8 health and 5 block. No Core hero's starting weapon gets through 5 block (an expected 0.00 damage an attack); a freed Saboteur gets about 0.2 an attack with the surge the mission gives it. So with two heroes at baseline the Rebel win is out of reach: the route is the terminal, the Cell door, and the Saboteurs hammering the door, which still deals only about 2 of the 8 damage in six rounds.
- **What the Rebel player does now** (`player/rebel.lua`): a door a rule unlocks is a goal once unlocked; an objective a figure can't usefully damage counts as further away for that figure, so it goes where it can help; the damage estimate counts the mission's attack bonuses (`IAEval.dealt` reads `s.bonuses`); and with an Imperial ending at the end of a round the objectives count more as that round nears, while fighting a figure that is neither in the way nor a threat to a hero counts less. New named weights: `hurry`, `hurryCurve`, `hurryMove`, `hurryInteract`, `hurtFloor`, `noHarm`, `woundRisk`.
- **Two leaks closed** (found by the strategy work): the offline match's Rebel view held endings still hidden and rules kept back for events, and it showed which Trandoshan holds The Spice Job's keycard (the secret tokens kept their ids in the state, the legal choices and `done`). `IAView.rebel` now lists only known endings and rules switched on, and gives secret face-down tokens neutral names numbered by where they are; `IAMatch` acts on the choice at the same place in its own legal list. A rule naming tokens the view can't name stands for every secret token, so the Rebels defeat the holders and turn the dropped tokens over. `IAEval.current()` names the memo in use.
- **Measured** (two Rebel Buddies, Fenn and Gaarkhan at baseline, against Buddy's Empire, fixed seeds; before is the code at 186b3f0): Target of Opportunity 0 of 50 Rebel wins before and after, but the Cell door now opens in 50 of 50 games (46 by round 4; before, 1 of 50), the Archive door is attacked in 38 (22 before) and takes 0.30 damage on average (0.04 before). Aftermath 34 to 39 of 50, A Simple Task 30 and 30 of 50, Indebted 26 to 21 of 50 (the one drop; no single weight explains it). Of 20 games each: Drawn In 0 to 3, Impounded 12 to 14, Means of Production 5 to 6, The Spice Job 8 to 10 (now without seeing the keycard), and Fly Solo, Homecoming, Imperial Hospitality, Incoming, Luxury Cruise, The Source, Wanted, Friends of Old and Viper's Den unchanged.
- **Tests:** `test/ia-rebel.lua` (the door bonus, heading for the unlocked Cell door, the door over a stray trooper in round 5, picking up a dropped secret token), `test/ia-separation.lua` (Homecoming's hidden ending and kept rule; The Spice Job's keycard swapped with a decoy gives the same view and choice), and `test/ia-rebel-objectives.lua` (outside `npm test`: floors for Target of Opportunity's steps and the win rates).

**The Rebel team plan, offline and behind a setting, 17 November 2026 (strategy S4).** One planner for the Rebel side, fed only the Rebel view, makes a team plan with the shared strategy core, and each Rebel Buddy seat gets a copy (`rv.team`) whose intent terms its floor adds to the scores it already computes. Turned on with `IAMatch.new{plan=true}`; off by default and not on the live table yet (strategy S7). Details: [the strategy design, as built in S4](strategy.md) and [the IA strategy README](../tts/imperial-assault/strategy/README.md#team-plans-and-steering-s4).
- **How play changes with it:** in Target of Opportunity Jyn takes the terminal while Gaarkhan goes ahead to the Cell door to open it the moment it is unlocked; once the Cell is open a Saboteur is set on the Archive door with both heroes screening it. In A Simple Task the heroes split the two terminals and the one who picks up the formula is the one who leaves with it. A hero in reserve, or any seat without a plan, plays as before; the scripted stand-in for a person ignores the plan.
- **Measured** (two Rebel Buddies, the same seeds with and without the plan): Target of Opportunity, Jyn and Gaarkhan, 20 seeds: the Cell open by round 3 in 20 against 19, the Archive door 0.80 damage against 0.95 (at most 3 of 8), no Rebel win either way. Aftermath, Fenn and Gaarkhan: 36 against 33 of 40, and 35 against 34 on 40 confirmation seeds. A Simple Task: 28 against 28 of 40; 28 against 29 on the confirmation seeds. None of these differences is significant, so it stays off by default.
- **Fixes in the strategy situation that came with it:** The Spice Job's secret tokens (each holder equally likely to have the keycard), A Simple Task's hangar terminal no longer needing itself, and only the carrier of what an escape needs leaving with it.
- **Tests:** `test/ia-rebel-plan.lua` (steering, the planner, the team copy, the floor following the plan, the secret tokens paired with the keycard and a decoy swapped, planning time) and five new separation tests in `test/ia-separation.lua` (each side's plan trapped while the other plans and decides, paired plans, reachability, separate planner state).

**The Imperial team plan, offline and behind a setting, 18 November 2026 (strategy S5).** The Empire gets a planner of its own (`IAImperialPlan`, `tts/imperial-assault/strategy/imperial-plan.lua`), fed only the Imperial view, and Buddy's Imperial player adds the plan's terms for its own groups. Turned on with `IAMatch.new{imperialPlan=true}`; off by default and not on the live table yet (strategy S7). Details: [the strategy design, as built in S5](strategy.md) and [the IA strategy README](../tts/imperial-assault/strategy/README.md#the-imperial-plan-s5).
- **How play changes with it:** every Imperial attack on the Rebels' runner counts for more: the hero carrying the formula, or the one closest to finishing the Rebels' next step. Groups guard the Rebels' next steps and stand on the way out. In Breaking Point they go for the supply caches and the doors in front of them; in Under Siege they break a door and stand on the capture sites. The plan reckons when the Rebels would finish and weighs every Imperial step against that.
- **Measured** (the same seeds with and without the plan, `test/bench/ia-plan-run.lua`): against two Rebel Buddies with their own plan, the plan Empire won Aftermath 8 against 4 of 40 and 11 against 5 on 40 confirmation seeds, A Simple Task 4 against 6 and 8 against 4, and held Target of Opportunity every time either way. That is not a significant win by the paired method (the first seed set is 10 to 8 over the three missions), so it stays off by default. Against three scripted heroes the Empire's own endings come within reach: Breaking Point 10 of 20 and 6 of 20 (the floor Empire 0 of each), Under Siege 18 of 20 and 7 of 10 (the floor 0 of 20). Planning takes 0.2 to 0.4 s a decision (median), 1.1 s at worst, against 2 s. The full tables are in the strategy design, as built in S5.
- **A runner gap found:** Under Siege counts a capture site every round it is held, not once as the rules say, so its Imperial wins come easier offline; counted once, 15 of the 18 still had four different sites. It is an open entry in `project_memory/operations/contradictions.md` for ia-agent.
- **Tests:** `test/ia-imperial-plan.lua` (run with `test/ia-rebel-plan.lua`: the clock, the race, the runner, the position test where the plan shoots the formula carrier and the floor alone shoots Jyn, Under Siege's sites, Breaking Point's caches, the steer terms, planning time) and two new separation tests in `test/ia-separation.lua` (a marker planted in the Imperial plan never reaches a Rebel view or `rv.team`, and the planner plans with the whole match trapped; each also run on a deliberate leak).

## Done means

- The first mission played to its end with Buddy as the Empire and games master and a person as the Rebels, with every trigger firing at the right moment and the right side declared the winner.
- A second mission reached through the campaign stage, with the campaign record carried over.
- Nothing from the mod or the books stored in Git, and no Imperial secret ever shown to a Rebel seat.
