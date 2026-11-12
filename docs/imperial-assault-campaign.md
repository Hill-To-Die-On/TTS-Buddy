# Imperial Assault: the first campaign, ready to test

Written 12 November 2026. The User asked to be told when the first campaign is ready to test. This page says what "ready" means, how the work is split between sessions, and the contracts between the parts. The wider plan is in [Imperial Assault](imperial-assault.md).

## Ready to test means

The User can start the Core campaign in Tabletop Simulator on the Imperial Assault 3D table, with Buddy as the Empire and games master and The User as the Rebels, and:
- play Aftermath to its end, with every event and ending firing as the mission says;
- go through the stage between missions: rewards, experience, credits, buying items, hero and Imperial upgrades, agenda cards and the side mission deck;
- go on to the next mission the campaign log names, with the campaign record carried over and kept in game memory;
- find every Core campaign mission drafted and tested, so play isn't blocked wherever the campaign goes;
- choose to have Buddy play a Rebel hero beside them as well, so at least two heroes are in play. The Rebel Buddy is a separate seat with only the Rebels' view, and it asks before shared choices (added at The User's request, 12 November 2026).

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
- **The map: either answer works, and the live check decides.** The mod's 3D Aftermath doesn't fit the Campaign Guide's layout under any turn, mirror or shift in the cached save, so Buddy's own grid is the default. Buddy draws the guide's grid with vector lines where the mod's map table puts Aftermath, and puts its own pawns and blocks on it.
  - If the mod's mission-load button lays out a map that does line up, the `layout` control (or an entry in `IATable.LAYOUTS`) takes its origin, square size and quarter turn. With `lines=false` and `markers=false`, Buddy then draws nothing of its own over the mod's tiles and places only its pawns. Tested on the fake table.
  - The live look is still owed. Host TTS was closed. The test VM was tried on 12 November: it froze outright 47 seconds after boot, under Hyper-V's platform API, even with the host at 40%. It was shut down cleanly through ACPI. No TTS work happened in it.
- **For ia-player:** the agent calls `IAPlayer.choose(state, tracker, view)` when it is defined. `view.legal` lists the agent's choices: the tactics' own, plus `attackObject` and `decide` (the mission's decisions). The pick is offered as `suggested` in Black's view, and Node plays it. Add the player's files to `agent-files.json` before `agent.lua`.
- **For ia-campaign:** Node imports `src/ia-campaign.js` if it exists and calls `createCampaign({memory, log})`. That returns `afterMission(result)`, giving Rebel-facing choices `{id, prompt, choices: [{id, label}]}` or null, and `answered({stage, choice, label})`. The result holds the mission, the winner, the ending, the round, the effects (mission card, credits, influence, xp), the heroes and the crates taken.
- **For ia-tactics:**
  - Attacking objects (terminals, a resealed door) is done in `play.lua` with surges spent automatically. It belongs in the tactics.
  - `IATactics.check` refuses the tactics' own Self-Destruct pause (a pending end-of-round choice with no figure active).
  - `s.allow[id]=false` locks a door to both sides, where Aftermath locks it to the Empire only (Project Memory contradictions).
- **Still to do, live:**
  - look at the mod's mission-load map and choose the layout;
  - set up Aftermath and play one Imperial activation;
  - check that the mod's tracker functions answer when called as Black.

  This needs host TTS with Imperial Assault 3D loaded, as the test VM can't run it. The driver for it is ready (outside Git): it installs the agent, sends requests and runs read-only probes through the editor port.
- **ia-player, later on 12 November 2026:** the Rebel Buddy (`IARebel`): Buddy plays one hero beside a person, proposes before moving or using the person's hero or spending shared credits, and makes its own hero's stage choices. API in `tts/imperial-assault/player/README.md` for ia-agent. Aftermath, two heroes (a scripted person and the Rebel Buddy): the Rebels won 0 of 60. Three scripted heroes: 15% (the Empire 85.0%). The match now uses the tactics' objects and per-side door locks.
