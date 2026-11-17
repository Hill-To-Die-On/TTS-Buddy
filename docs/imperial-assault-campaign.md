# Imperial Assault: the first campaign, ready to test

Written 12 November 2026. The User asked to be told when the first campaign is ready to test. This page says what "ready" means, how the work is split between sessions, and the contracts between the parts. The wider plan is in [Imperial Assault](imperial-assault.md).

## Ready to test means

The User can start the Core campaign in Tabletop Simulator on the Imperial Assault 3D table, with Buddy as the Empire and games master and The User as the Rebels, and:
- play Aftermath to its end, with every event and ending firing as the mission says;
- go through the stage between missions: rewards, experience, credits, buying items, hero and Imperial upgrades, agenda cards and the side mission deck;
- go on to the next mission the campaign log names, with the campaign record carried over and kept in game memory;
- find every Core campaign mission drafted and tested, so play isn't blocked wherever the campaign goes;
- choose to have Buddy play a Rebel hero beside them as well, so at least two heroes are in play. The Rebel Buddy is a separate seat with only the Rebels' view, and it asks before shared choices (added at The User's request, 12 November 2026);
- trust that the Empire's secrets stay with the Empire. A Rebel Buddy is given only a redacted view, and tests fail on any read of a secret. No text reveals them early: hidden rules and endings, inactive points, the Empire's purchases, and an assistant's reasons for Black. An independent audit on 12 November 2026 listed the paths to close.

Before that, offline: a whole campaign played through in the rules logic with Buddy's Imperial player against a scripted Rebel player, every mission reached on some seed, every state checked.

Not needed for the first test: teaching (stage E), expansion campaigns, skirmish.

## The parts and who owns them

One writer per set of files. A session that needs a change in files it doesn't own says so in its report, and the orchestrating session passes it on.

| Part | Files | Session |
| --- | --- | --- |
| Tactical rules: movement, sight, attacks, conditions, abilities, units and heroes | `tts/imperial-assault/tactics/`, `rules-coverage.md`, `rule-sheet.md` and their tests | ia-tactics |
| Mission format and tracker, map format, story missions, finales and Captured | `missions/mission.lua`, `missions/FORMAT.md`, `maps/map.lua`, `maps/FORMAT.md`, and the story, finale and forced missions' `maps/` and `missions/` files | fr-table-agent |
| Side missions, red and green | their `maps/` and `missions/` files | ia-missions-a (after the format is extended) |
| Side missions, grey and agenda | their `maps/` and `missions/` files | ia-missions-b (after the format is extended) |
| The campaign: record, stage between missions, card data for it | `tts/imperial-assault/campaign/`, `missions/campaign.lua`, `missions/core-campaign.lua`, `src/ia-campaign.js` | ia-campaign |
| Buddy's Imperial player and a scripted Rebel player | `tts/imperial-assault/player/` | ia-player |
| The table agent and the Node side: seats, the live table, putting it together | `tts/imperial-assault/agent/`, `tts/imperial-assault/agent-files.json`, `src/imperial-assault.js`, Imperial Assault's entries in `src/app.js` and `src/multi-seat.js` | ia-agent |

Every session may add its own test files and register them in `src/run-lua.js`. The orchestrating session merges those lines.

## Contracts

**Tactics** (`IATactics`, see `tactics/README.md`). The state, `legal(state)`, `chooser(state)`, `deploy`, `reinforce`, `place`, `test`, `endOfRound`, `state.log`. Units and heroes are data in `IATactics.UNITS`. Every Core unit, ally and hero is to be there, confirmed from the cards.

**Missions** (`IAMission`, see `missions/FORMAT.md`). A mission is data. `IAMission.new(mission)` starts a tracker, `IAMission.notify(tracker, fact)` reports a fact from play and returns what fired. The format grows to cover every Core mission. Each new condition or effect is added in `mission.lua` with a test, and listed in FORMAT.md.

**Campaign** (`IACampaign`). `IACampaigns.core` holds the structure. The campaign record is plain data that can be saved as JSON. It holds:
- the heroes and their experience, items and class cards;
- credits, the threat level, influence;
- the Imperial class and its upgrades, the agenda hand;
- the side mission deck and the active side missions;
- missions played with winners and facts;
- what comes next.

Functions start a campaign, apply a mission's result, list the legal choices of the stage between missions, apply one, and say which missions may be played next. The Node side saves the record in game memory for each play group.

**Players.** A player is a function given the state, the mission tracker and the side's view, returning one of `IATactics.legal(state)`. It returns the same for the stage between missions, given the campaign's legal choices. Buddy's Imperial player uses the mission's endings and events to choose what to go for. A desktop assistant can take the bigger choices through the existing assistant route: deployment, reinforcement, agenda cards and upgrades. The scripted Rebel player is only for benchmarks and tests.

**The table.** The agent speaks protocol version 2 ([several people and Buddies at one table](multi-seat.md)). The Imperial seat is a Buddy on Black, the games master colour the mod's controls expect. Rebel seats are people. The rules logic decides; the table shows what happened. Nothing the Imperial seat knows reaches a Rebel seat until the mission reveals it.

## Rules for every session

- Sources are The User's own books in their library, the card database at cards.boardwars.eu, and the mod. Nothing from them goes into Git: only our own words, numbers and coordinates. Rendered pages, crops and extracted text go in the library's `TTS Buddy` folder.
- Test first. Run `npm test` and `node src/run-lua.js` before finishing. If launcher tests fail in an agent shell, unset `NoDefaultCurrentDirectoryInExePath`.
- Share the PC. Several sessions and The User use it at once, and a live check in the test VM needs the host processor under 70%. Benchmarks and parallel test runs use at most 4 workers.
- Give every Lua local a value: write `local x = nil`, never a bare `local x`. Tabletop Simulator's MoonSharp keeps a bare local's old value inside `for ... in` loops, and Fengari doesn't, so offline tests miss it. `test/lua-bare-local.test.js` enforces this.
- Player-facing text in British English, with no em dashes.
- Commit on your own branch, don't push, and report the branch tip.
- Update the Project Memory page your work changes (`project_memory/domain/product-facts.md`) in the same change, per `AGENTS.md`.

## Progress

Started 12 November 2026.

- **ia-player, 12 November 2026:** Buddy's Imperial player, the lettered questions for bigger choices, the scripted Rebel player, the offline games master `IAMatch` and the Aftermath benchmark are in `tts/imperial-assault/player/` (README there). The Empire wins 80.0% (68.2 to 88.2%) against the scripted Rebels. Three tactics gaps are worked around in the match and recorded in Project Memory's contradictions page for ia-tactics: object attacks, a door lock that stops the heroes too, and the state check refusing the Self-Destruct pause.

**ia-agent: the table agent and Node side, built and tested offline (12 November 2026).**
- **Agent:** `tts/imperial-assault/agent/` (`play.lua`, `table.lua`, `agent.lua`, `main.lua`) and `agent-files.json`, tested by `test/ia-agent-play.lua` and `test/ia-agent.lua` on a fake table. It sets up a mission from `missions/<id>.lua` and its grid, runs the tactics, reports facts to the mission tracker and carries out what fires, and keeps the Empire's secrets in Black's view alone.
- **Node:** `src/imperial-assault.js`, with Imperial Assault's entries in `src/app.js`, `src/attach.js` and `src/multi-seat.js`. Tested by `test/imperial-assault.test.js` and `test/imperial-assault-app.test.js` against the real agent in Fengari.
- **The map: the mod's own 3D map, with Buddy's own grid as the fallback.** The mod's Aftermath model (the one in the Core 3D maps bag) fits the Campaign Guide's grid offline: its four terminals, three crates and Rebel entrance token land on squares of the same kind, and the same holds for all 30 Core map models (`docs/notes/imperial-assault-mod-features.md`, D3). It is to be confirmed live. The first offline check said it didn't fit because it read Siege on Geonosis, which shares the model GUID `3f7997` in the Lothal 3D maps bag. Buddy now loads missions on the mod's own map, and keeps its own grid, drawn with vector lines where the mod's map table puts Aftermath, with its own pawns and blocks, as the fallback.
  - The mod's mission-load button lays out a map that lines up, so the `layout` control (or an entry in `IATable.LAYOUTS`) takes its origin, square size and quarter turn. With `lines=false` and `markers=false`, Buddy then draws nothing of its own over the mod's tiles and moves the mod's own figures (see "The mod's own features through Buddy" below). Tested on the fake table.
  - The live look is still owed. Host TTS was closed. The test VM was tried on 12 November: it froze outright 47 seconds after boot, under Hyper-V's platform API, even with the host at 40%. It was shut down cleanly through ACPI. No TTS work happened in it.

**ia-agent, second pass: the pieces joined up, and a Rebel Buddy (12 November 2026).** Tested offline only.
- **The play layer now matches `IAMatch`.** It runs choice by choice, so the table can wait for people and for Node.
  - Attackable terminals and doors are the tactics' own objects (`IATactics.addObject`), with the defence the mission rule writes: dice if any, a fixed block, and block beside a side. Aftermath's terminals have block 1, plus 1 with an Imperial figure next to them. A door lock for one side goes to the tactics as that side's lock.
  - `IAView.of(p, side)` works on the play directly, so Buddy's players read it as they do offline.
  - Every decision is a lettered question: where the reserves deploy, the mission's choices, the status phase's threat plan, and with three heroes who holds the second activation token.
  - Per-group positions, health in threat levels, `threatGain`, attackable doors and heroes with no entrance are read as the mission format says. Every Core mission but Impounded sets up and plays.
- **Black plays `IAImperial`'s pick,** offered as `suggested` in its view.
  - Each bigger choice also comes as `view.question`: the deploy point and area, the threat plan, a mission's choice and the Imperial upgrades.
  - With a local model or desktop assistant chosen, Node puts that question to it through Horrified's `pick` route. An answer off the list keeps the rules-based one.
- **A Rebel seat can be a Buddy.** It plays ia-player's `IARebel` from its own seat's view and a tracker with the mission's unrevealed events taken out. Its pick is worked out once a revision, so what its view offers is what it acts on.
  - When `IARebel.choose` proposes a move that touches a person's hero, the table asks that person first, with protocol v2's yes and no. The agent's own check does the same for Gideon's Command and for Blast hitting their hero, as a safety net. A no is passed back as declined, so it isn't proposed again.
  - When it waits to let a person's hero go first, it isn't waited for, unless its hero is the only one ready.
  - Between missions, `IARebel.stage` takes its own hero's class cards and says what it took. Buying with the party's credits, the next mission and ending the stage are proposals the person says yes or no to.
  - Paired hidden-state tests (`test/ia-agent.lua`) show that two tables differing only in the Empire's secrets give it the same view and the same pick.
- **The campaign runs at the table** (`agent/stage.lua`, on ia-campaign's `IACampaign`).
  - `--campaign <group>` starts the play group's campaign, or carries on its saved one.
  - After each mission the result goes into the log. The Rebel upgrades are people's choices on the board, plus the Rebel Buddy's for its own hero; the Imperial upgrades are Black's, through its question. Then the next mission.
  - Node's campaign keeper saves the record (from Black's view) whenever it moves on, and sends each mission's two files to the table when it is needed, so the base agent carries only Aftermath's.
  - A new campaign takes default setup choices for now: Military Might, the first six agenda sets in the time period, and four green side missions that reward different allies.
- **The live check on host TTS, 12 November 2026.** The User loaded Imperial Assault 3D. The check was read-only on the mod: no mod globals called but its threat and round getters, nothing of the mod's moved, nothing saved.
  - **The map: Buddy's own grid (decided on the day; since corrected).** The mission-load button wasn't pressed, because the offline check had said the mod's Aftermath didn't fit the Campaign Guide's grid. That check had read the wrong model: GUID `3f7997` is shared by Aftermath (Core 3D bag) and Siege on Geonosis (Lothal 3D bag), and it read Siege on Geonosis. The real Aftermath model fits offline (17 November 2026 audit, D3), to be confirmed live, and Buddy now loads missions on the mod's own map with its own grid as the fallback. The mod's Menu tile covers the table's centre, so Buddy's grid sits in the clear strip north of it (x -14 to 10, z 15 to 31, 2 units a square, lines at y 0.3). Buddy's board stands east of it (x 26, z 21). Both are measured from the live table and are the defaults in `IATable.LAYOUTS` and `IAAgent.BOARD`.
  - **Set-up worked.** The 466 KB agent installed in 330 ms, and `hello` matched. Aftermath set up with 7 pawns, 7 terminal and crate markers, the numbered grid and 203 lines, every pawn on its square. Each request answered in about a second.
  - **One Imperial activation played** through the protocol: a Stormtrooper group, 18 choices, about 6 seconds of Lua. But Buddy's Imperial player failed in TTS's Lua and the first legal choice was played instead.
    - The cause is MoonSharp: in a `for ... in` loop, a `local` declared without a value keeps the last value in that slot instead of starting as nil. Fengari, which runs the tests, can't show it.
    - The agent's own files now give every local a value, and `test/lua-locals.test.js` guards them.
    - The same pattern is in other sessions' files (62 in all at the time), `player/imperial.lua` among them. Passed to the orchestrator.
  - **Cleanup** removed all 35 of Buddy's pieces and its lines; the table was back to its 142 objects.
- **The seat-isolation audit's fixes, 12 November 2026.** Tested offline only.
  - **What a mission keeps back stays back.** The start-up chat, `missionInfo` and the views carry only the rules switched on and the endings revealed. A rule switched off is announced when `enableRule` fires. A `hidden=true` ending is announced when the tracker reports it `revealed` (a `revealEnding` effect), and only the endings `IAMission.endings` lists are shown. Closed deployment points are left out of `state.points`. Black's view lists what is kept back (`you.keptRules`, `you.keptEndings`).
  - **The play takes all the tracker's output.** A mission's choices are answered through `IAMission.choose` (the decision carries its reference). A tie between endings goes to the side that breaks it, through `IAMission.endWith`. The tracker's state effects (`enableRule`, `disableRule`, `deactivatePoint`, `openDoor`, `unlockDoor`, flags and counters) are carried out or left to the tracker, never passed on as rewards. A result carries campaign effects only.
  - **Narrower views.** The Rebel player's tracker is a whitelist (`IAPlay.publicTracker`). A Rebel Buddy plays from ia-player's redacted views: `IAView.rebel` in a mission and `IAView.stage` between missions, never the live state or tracker. The fallback pick gets `IAStage.publicRecord`. A new campaign's seed uses the full 31-bit range.
  - **Open Imperial upgrades.** By the Rules Reference Guide (ia-campaign's ruling), Imperial class cards, Imperial XP and rewards are open information. The table says each class card the Empire takes, the public campaign view carries `imperial` (class, XP, class cards, rewards), and the Buddy window names the class card. An agenda card stays secret: the Rebels hear only "The Empire makes an upgrade.", and the last step is always "The Empire is done with its upgrades."
  - **The Buddy window.** With Imperial Assault (recognised on the table, or `--campaign` or `--heroes`), Buddy prints neither a desktop assistant's reasons nor the question page's address. It says the address is in the connection file, and its privacy line asks the person to keep the assistant's window and the page out of the Rebels' sight. The question asks the assistant to keep the Empire's secrets. The assistant line now comes once the table is known, for every game. A Rebel seat set to `buddy:model` or `buddy:assistant` is refused with the reason, before a player is chosen.
  - **Tests.** An end-to-end paired test: two Aftermaths differing only in a kept-back rule, ending, point and event, with two Rebel Buddies played through round 1 and its status phase. The start-up chat, every chat line, the public view and every Rebel view are the same at each step. A paired check at the campaign stage changes the Empire's hand, its deck, the side-mission deck and the random state. The Node test's banned words come from Black's own view. The app tests cover the reason, the page address and the refusal.
- **The second live check on host TTS, 12 November 2026.** Imperial Assault 3D loaded, the host CPU at about 64%. As before, read-only on the mod: no mod globals called, nothing of the mod's moved, nothing saved.
  - **Buddy's Imperial player runs in TTS's Lua.** In an in-memory play, `IAImperial` chose six steps in a row with no error. On the table it played every Imperial activation of round 1: activations, attacks, rerolls, surges and moves, 0.2 to 0.7 seconds of Lua a choice.
  - **The Rebel Buddy played Red (Gaarkhan)** from its redacted view, and said each reason in chat ("Moving to 3,5 to attack Probe Droid.", "Attacking terminal: about 1.7 damage expected."). With two heroes it activated twice. Blue was the person seat, pressed and ended from Buddy's board. 0.3 to 1.2 seconds of Lua a choice.
  - **A full round:** round 1 to its end ("Round 2 begins. Threat is 2."). Every pawn stood on its play square. TTS answered every request, and the CPU stayed at 57 to 64%.
  - **No hidden text on the table.** Before play and after the round, Black's own secrets were looked for in the chat, the board's buttons, the names and descriptions of Buddy's objects, the public view and both Rebel views. They were the E-Web Engineer still in reserve, the two unfired events and the word "agenda". None was found. Only the open deployment points were drawn: green and the two yellows, not red.
  - **One fix from it:** an attack on a terminal read "Defence: ." because a terminal has no defence dice. It now reads "Defence: no dice, 1 block" (or "…, plus N block" beside dice). `test/ia-agent-play.lua` checks it.
  - **Cleanup** removed all 35 of Buddy's pieces and its lines. The table was back to 137 objects, as it was before the check; the first check counted 142.
- **Fewer than four heroes at the table, 13 November 2026** (`tactics/README.md`; tested offline).
  - Each hero figure holds its party-size card: with two heroes, Legendary (+10 health, two activations a round); with three, Heroic (+3 health).
  - With three heroes, the first Rebel seat is asked at setup which hero starts with the second activation token. At the end of each round the token's holder must give it to another hero; that is the tactics' own end-of-round window, a card choice for the holder's seat. The play's own end-of-round token question is gone. Before this, a Rebel decision with no seat left the table waiting for nobody, so a three-hero game would have stalled.
  - In a campaign each hero also brings its record's class cards and rewards (Rebel Elite's +3 health and the rest work as the tactics set them up).
  - The result goes to `IACampaign.applyResult` as the tracker gave it. Its effects are filtered by the campaign layer's own `IACampaign.CAMPAIGN_EFFECTS`; the agent's shorter list had dropped `forcedMission`, `rewardCard` and `winCampaign`. The tracker's counters go too, and a scored side mission may end with no winner (`none`, also accepted by Node).
- **The mod's own campaign setup, 17 November 2026** (`agent/setup.lua`, `agent/setup-flow.lua`; tested offline on a fake of the surveyed table). The User found that Buddy joined before the mod's setup and then sat silent through it, as if the table were ready.
  - **What the mod does** (read from the cached save and surveyed live, read only):
    - Imperial Assault 3D opens with a "Use Which Expansions?" menu (object `78932d`). Its Done destroys every set's bag and lays out the chosen sets' cards: hero sheets in rows at z 27 to 1.5, the Imperial class decks at z -30, the agenda sets at z -6 to -22, and the story and red, green and grey side mission decks at x 55 to 70.
    - The menu then becomes a six-step "Friendly Help Menu", whose own Done shuffles the decks and removes the menu.
    - The Rebel organisers are the four coloured playmats at z 59 (Blue `336e97`, Red `639cc0`, Green `84301a`, Purple `04a641`). The Imperial playmat is `3a15c9` at z -73.
  - **Buddy reads the phase from the table:** the expansion menu, the help menu, or neither. It never offers start and draws nothing (no grid, no board) until the setup is done, and it says each step once in the chat and the Buddy window.
    - Before Done it recommends unticking all eight expansions for a Core campaign, says what each tick means, and lists what is ticked, on a line of its own (the Buddy window keeps 400 characters a line, and the longer line had lost Tyrants of Lothal and IACP).
    - **setup core** (17 November 2026): Buddy unticks the ticked expansions through the menu's own toggles, `Menu<i>Press` called on the menu (its tick buttons are 5 units high, so clicks miss them), then calls the menu's own `Done`. The host types `setup core`, or anyone presses "Set up a Core campaign" on Buddy's board, which is up only while the menu is; at a table of Rebel Buddies with no person's seat, Buddy does it itself, once, and says so. With people seated it offers and waits.
    - The hero sheets on the organisers decide the Rebel seats and their heroes. `--seats` and `--heroes` are defaults, and a difference is said plainly. Buddy can join before the menu, mid-setup or after it.
  - **Buddy takes its part through the mod's components:**
    - A Rebel Buddy puts its hero sheet into its organiser's hero sheet slot (from the organiser's own snap points, unturned), then presses the sheet's own button, the mod's `Spawn`, as its seat's colour. The mod sets out the figure, tokens, dice buttons and class deck; Buddy moves no class deck itself (The User's correction). A person's sheet anywhere on their organiser counts and is snapped into the slot, and Buddy reminds them once to press its button. The heroes step waits until every hero is set out.
    - Black takes an Imperial class (a lettered question; Military Might by default), and its deck goes face up onto the Imperial playmat, as the class is open information.
    - Black builds its agenda deck from the six Core sets it knows, made one face-down deck. The Rules Reference doesn't list the chosen sets as open, and the deck may not be looked at, so the set names are never said or shown in a Rebel's view.
    - The Rebels choose four green side missions, never two for one ally: a Rebel Buddy proposes and a person says yes or no, or a person picks from a numbered list.
    - The campaign record is then started from the table (heroes, class, agenda sets, greens). Buddy deals the side mission deck face down from the record's own list: the red mission of each hero, the four greens, and four random greys nobody sees.
    - Buddy moves any unused laid-out cards in the way of its grid and board onto one pile beside the Blue organiser, position only, and says which (an all-Buddy game has nobody to do it). Then start lays out the story card from the Core story deck, then the grid.
  - **The table check** now looks for the Imperial playmat, not the Core Set bag, which the mod's Done destroys. Before this, a Buddy joining after the expansion menu would have found the table "not matched".
  - **Performance.** Each request runs on TTS's main thread. Seen live: with every expansion laid out, scanning the whole table on each request pinned TTS at a core. The setup reading is now cached (one scan, redone only on a change of phase, a vanished object, after Buddy's own moves, or every 20 seconds); a request reads only the hero sheets and cards in Buddy's areas (8 reads on a 1,500-object table, from 4,609). The play phase encodes the board state once per change. Node polls an idle setup every 2 seconds. `test/ia-agent-setup.lua` holds a request budget.
  - **The mod's help menu** covers the laid-out hero sheets, so Buddy moves it once, position only, to the right of the cards; nothing in the mod depends on where it stands.
  - **Still to check live**, after telling the orchestrator: the moves themselves (a hero sheet, a class deck from the bag, the agenda deck built with `group`, the side deck dealt), and where the story card and side deck land.
- **The mod's own features through Buddy, 17 November 2026** (from the audit, `docs/notes/imperial-assault-mod-features.md`; tested offline on the fake table, not yet live).
  - **The mission on the mod's own map** (`agent/modmap.lua`, `test/ia-agent-modmap.lua`). Start takes the mission's story card and calls the mod's `LoadMap(card, 'Black')`, never twice (LoadMap has no guard of its own; a map already out is reused). Ten seconds later, once the model has let go of its markers, Buddy checks the mod's terminals and crates against the mission's squares under the D3 layout. If all are on their squares it plays on the mod's map with no lines or markers of its own; otherwise it says so and draws its own grid. `maps/aftermath-placement.lua` now describes the real Aftermath model, and every map file gives its D3 layout.
  - **The trackers** (`IATable.syncTrackers`): the mod's quiet setters `setRound`, `setThreatLevel` and `setThreat` (threat kept within 0 to 20 by Buddy), `flipATs()` when the round moves on, and `setCredits` from the campaign record. The clickers, which print a line a step and wrap at round 20, are no longer used.
  - **The mod's figures** (`agent/modfigures.lua`, `test/ia-agent-modfigures.lua`). The heroes are the figures their sheets put out. Each Imperial group's deployment card is drawn by name from the mod's deck and spawned with `Spawn(card, 'Black', false)`, one card at a time, because two cards of one name share the mod's data row; Buddy waits for the card to list its own tokens, then moves them onto their squares, and no pawn of Buddy's stands in meanwhile. Buddy pushes health, strain, the five conditions and each group's activation icon to the figures whenever its own state changes them; a defeat is 0 health, so the mod takes the figure off and clears its bar; a newly wounded hero gets 0 health once so the mod turns the sheet over. Once every group is out, a request scans nothing. Without the mod's deployment deck, Buddy's pawns stand in for the Empire.
  - **Dice:** not on the mod's tray. Its `SpawnDice` rolls physical, random dice; reading the faces back into the engine would make every attack wait across requests. Buddy's engine rolls, and the chat and board say the result.
  - **Setup hygiene:** the agenda deck goes face down into the games master's fog of war; the mod's objects are found by name, never by GUID alone; `test/ia-agent-namespace.lua` fails if the agent's bundle changes any of the mod's global names.
  - **The campaign log** is left for later.
- **The overnight all-Buddy run's blockers, 18 November 2026** (tested offline).
  - **The next mission now loads.** A Simple Task, a grey side mission, never reached the mod's table: Buddy looked for the mission's card only in the story decks and gave up without a word, leaving Aftermath's map out. As a mission begins, Buddy now clears the last one with the mod's own Clear Map, then finds the new card in its own side mission deck (or a story deck, or the mod's side mission decks) and loads it with the same placement check. A card it can't find is said, and Buddy draws its own grid. A deployment card Clear Map put back beside its deck is used again, counting only the figures on the table now.
  - **The window, the words and the stage, 18 November 2026** (tested offline):
    - A new match (start, or the next mission) no longer replays the table's earlier lines in the Buddy window; only a table agent installed afresh, whose lines are numbered from the start again, is read from the start.
    - The setup's note is given only for a step that asks something of a person (Buddy's own steps are said once, in the table's chat), Buddy seats are no longer told to drag their sheets, and once the mod's setup is done the window says the mission is ready to start, not "choose the seats". A setup core typed after the expansions were chosen is accepted with nothing to do.
    - Names, not ids: where the campaign stands ("Now: the Rebel upgrades"), a Rebel Buddy's class card and next mission by their printed names, and "The Empire chooses".
    - The mod's Rebel Credits and Rebel XP trackers follow the record between missions (`setCredits`, `setXP`).
    - The mod's terminals, crates and doors follow the mission: destroyed, collected or open, they are moved off the map; a door shut again goes back.
    - In the Rebel upgrades a Rebel Buddy waits with done while another Rebel Buddy's hero still has a class card or an Item to take (Fenn's done had closed the class cards before Gaarkhan took his), and a done in the class card part says it moves on to the Items.
  - **Overnight run 2's findings, 18 November 2026** (tested offline):
    - **Resuming a match from the table's own state** (item 9): a new Buddy carried on A Simple Task with Aftermath's map still out. A newer agent installed over an older one's state now keeps the match and campaign on purpose, drops the old code's caches and board, and before any turn checks the table shows the mission in play; if it doesn't, or this state never checked it, Buddy clears the table with Clear Map and lays the map out afresh.
    - **The stall in Under Siege** (item 10): Buddy lost contact after a Royal Guard's attack and never got it back, with no Lua error and TTS still answering. Offline, Under Siege runs to its end with every request under a second and every reply under 18 KB, so the live cause isn't reproduced. Two things fit it: a reply over the bridge's 64 KB, which the bridge dropped without a word, and a request over its five seconds; either repeats on every retry, and Black's pick was worked out afresh on each one. Now the bridge fails an oversized reply at once and the Buddy window says what it was for, the agent answers with a short error instead of a reply over 60,000 bytes, a request over three seconds is said at the table with its round, Black's pick is worked out once a revision, and Black's view carries the campaign record only when the keeper saves it. The next live run will say which it was.
    - **Hero damage on the mod's figures:** offline, a hero's damage reaches its figure in the next mission too; a push the mod's figure refuses is now said once instead of being swallowed, so the full bars seen in Under Siege will explain themselves next time.
    - A Rebel Buddy's hero sheet counts as on its organiser while it slides there, so the take isn't offered (and said) twice.
  - **A hero's class card choices now read in Node.** Fenn's Tactical Movement is a choice of kind `card`, which Node's seat-view check didn't know, so Blue's whole view was refused and Buddy took no actions. Node now knows every kind of choice the tactics make (`card`, `choose`, `push`, `place` were missing), takes a word as a card's option (Wookiee Fortitude's heal) and passes the card's name on. A view it can't read is said once for that seat, with the reason, until it reads again; it was said on every poll.
- **Still owed:**
  - offering those setup choices at the table, and trading items at mission setup;
  - the live checks: the mod's Aftermath map against the guide's grid (it fits offline), the tracker setters, the mod's figures (the deployment card row, the tokens reporting in, the health, condition and activation pushes), and a live round with Buddy's Imperial bigger choices (the threat plan, a deployment), which round 1 didn't reach;
  - driving the mod's own terminals, crates and door from the mission (Buddy knows which is which, `st.modPieces`, but doesn't yet push their health or take them off), and the campaign log;
  - Impounded's Elite Nexu starts off its map: a mission data error, recorded in Project Memory's contradictions.
  - The same per-group position, attackable door and health-in-threat-level readings are missing from `player/match.lua` (also recorded).
- **ia-player, later on 12 November 2026:** the Rebel Buddy (`IARebel`): Buddy plays one hero beside a person, proposes before moving or using the person's hero or spending shared credits, and makes its own hero's stage choices. API in `tts/imperial-assault/player/README.md` for ia-agent. Aftermath, two heroes (a scripted person and the Rebel Buddy): the Rebels won 0 of 60. Three scripted heroes: 15% (the Empire 85.0%). The match now uses the tactics' objects and per-side door locks.
