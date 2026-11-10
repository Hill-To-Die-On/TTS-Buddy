# Joining a Workshop table: build plan

Written 10 November 2026. This is the working plan for getting Buddy to play Flamme Rouge on its existing Workshop table. It expands the outline in [flamme-rouge.md](flamme-rouge.md#joining-the-workshop-table). Decisions here are settled unless the spike proves one impossible. Anything marked "assumed" or "open" still needs checking.

## Goal

A player loads the Workshop game **Flamme Rouge [ENG] [RUS]** (Workshop ID 1203556563) in Singleplayer, sits at one of its seats and runs `start-buddy.cmd`. Buddy recognises the table, takes another seat and plays the Avenue Corso Paseo race to the finish on the real pieces. The player plays their own team with the normal Tabletop Simulator controls.

This is the first test of the wider aim: Buddy joins a Workshop game it didn't come with, as an opponent now and as a teammate or games master later, and can teach the game. So keep the game-specific parts (rules, table profile, lessons) apart from the parts every game will need (attach, survey, transport, session loop).

## Decisions

1. **Attach at runtime, never edit the mod.** Buddy's host connects over the localhost External Editor API and loads its Lua agent into the running game. The Workshop file on disk is never changed and Buddy never saves over anything.
2. **Nothing from the mod goes into Git.** No save JSON, images, card text or rulebook text. A table profile (object GUIDs, tile order, measured geometry, card ID to value map) is fine to commit, because it's our own description of the table.
3. **The player plays normally. Buddy plays its team and marshals the race.** Each round the player draws four cards for a rider by hand, puts one face down on that rider's commit spot and recycles the rest, then does the same for the other rider. Buddy does the same for its team with its own physical cards. Buddy then turns all four cards over, moves every rider, applies slipstream, hands out exhaustion cards, removes the played cards and says what happened. Moving all riders from one place keeps the positions correct and the rules checked.
4. **Positions live in the rules engine. Cards live on the table.** `tts/flamme-rouge/rules.lua` stays the authority for rider positions, round phase, movement, slipstream, exhaustion and the finish. The physical decks are the authority for cards, so the engine needs a way to accept a revealed value for a rider without modelling that rider's deck. Figurines are placed from engine positions and put back if nudged.
5. **Hidden information.** The agent never reads the player's hand, and never reads a face-down card before the reveal. Buddy's model input is built from `FlammeRouge.view` plus Buddy's own drawn cards and nothing else. Add paired hidden-state tests for whatever is sent to the model, as for Signal Run.
6. **Execute and return.** Node calls functions on a `TTSBuddy` table in the game through "Execute Lua Code" (message 3) and reads the result from the return message (message 5). Arguments and results are JSON strings, because TTS 14.2.2 dropped nested tables in callbacks. Every request that changes the table carries a request ID and the expected revision, and a repeated request returns the first result without acting again.
7. **Recognise the table first.** Before any model request or move, the launcher works out which supported table is loaded: Signal Run (through its existing `inspect` message) or the Flamme Rouge Workshop table (by matching the profile). An unknown table gets a clear message and no actions. Signal Run must keep working unchanged.
8. **Seats.** The player uses whichever of the table's four seats they're sitting at. Buddy takes the seat on the opposite side by default. If the player is at a colour with no seat on this table (White, for example), Buddy asks them to pick one.
9. **Player signals.** The player tells Buddy "my riders are placed" and "my cards are down". Use the most reliable control the spike finds (an on-screen button, a button on a spawned marker, or detecting two face-down cards at rest). The same signals must also work as commands typed in the Buddy window.
10. **Teaching comes after playing.** Once a full race works, add a guided first round: before each phase Buddy explains what's about to happen, using the lesson text in `tts/flamme-rouge/tutorial.lua`.
11. **Test first.** Keep agent logic in pure Lua functions that the Fengari suites can run against a small fake of the TTS API, with original fixtures. Node code is tested against a mock endpoint. Anything that needs the live game is checked by hand and written up in [validation.md](validation.md).

## What the cached save shows

Read from the local Workshop cache on 10 November 2026 (`Documents\My Games\Tabletop Simulator\Mods\Workshop\1203556563.json`). The save was made with TTS v10.0.2, has a stub Global script and no object names. GUIDs should be stable for this version of the mod, but the profile check must confirm them on the live table.

**Seats (hand zones).** Blue, Red, Brown and Green. There is no White seat.

| Seat | Hand zone (x, z) | Team pieces | Player board |
| --- | --- | --- | --- |
| Blue | -16.4, 27.7 | blue riders | `844a47` at -16.3, 18.6 |
| Red | 16.5, 27.9 | red riders | `1ea711` at 16.7, 18.8 |
| Brown | -16.6, -27.9 | black riders | `7f9b46` at -16.6, -20.2 |
| Green | 18.1, -27.9 | green riders | `b74a50` at 17.8, -19.9 |

Each board is locked and has two snap points, one under each rider deck.

**Riders and decks.** Figurines are nicknamed `R` and `S` and tinted in the team colour. Each starts in front of its own deck. Rouleur decks share one card sheet and back, Sprinteur decks another. Every deck has five card IDs, three of each.

| Team | Rouleur figurine | Rouleur deck (card IDs) | Sprinteur figurine | Sprinteur deck (card IDs) |
| --- | --- | --- | --- | --- |
| Red | `774445` | `cc656c` (115 to 119) | `c64aa4` | `7f1879` (715 to 719) |
| Blue | `46a058` | `132dfd` (105 to 109) | `e64389` | `b2dd8c` (705 to 709) |
| Green | `5774f5` | `ac6543` (110 to 114) | `f5d04e` | `f34152` (710 to 714) |
| Black | `8f9e93` | `d7275f` (100 to 104) | `7d92b6` | `42a980` (700 to 704) |

Confirmed from the cached card sheet images: every Sprinteur deck runs 2, 3, 4, 5, 9 in ID order, and the blue, green and red Rouleur decks run 3, 4, 5, 6, 7. The black Rouleur deck is the exception: IDs 100 to 104 are 7, 3, 4, 5, 6. Exhaustion cards are worth 2.

**Exhaustion decks.** `c76457` (30 cards, ID 500) has the Rouleur back and `5f23f9` (30 cards, ID 601) has the Sprinteur back. They sit at -3.7, 13.1 and 1.0, 13.1.

**Other cards.** A deck of six stage cards (`f9fd25`, IDs 300 to 305) and one stage card laid out (`acba2d`, ID 305). Eight loose cards beside the boards (IDs 400 to 403) are locked reference cards showing what each rider's deck holds.

**Track.** All 21 tiles are laid out and locked in the middle of the table, each on the face in the catalogue's left column. From A to U they run as one connected course, and the tile images confirm it is Avenue Corso Paseo already built: every tile shows its lower-case face, and none has ascent or descent squares. The start, the finish and the straights have 6 squares each and the turns have 2, which makes 78. The start line comes after square 5 and the finish line after square 73. Riders enter each tile at its tab and leave at its notch. Turns come in a sharp 90 degree shape (`e g i` left, `o j p` right) and a wide 45 degree shape (`h q t` left, `k r s` right).

**Measured geometry.** A custom token's size in the game is 3.732 × scale ÷ √(image width × image height) world units per image pixel, and at rotation 0 the image's right edge points to -x and its bottom edge to +z. That rule was fitted, not found in any documentation. With it the 20 tile joins chain with an average gap of 0.075 units. Square centres are 2.07 to 2.16 apart on long tiles, 2.37 on turns and 1.94 to 2.50 across joins, and the two lanes are about 1.05 apart. On the live table the squares matched the profile to within 0.013 units.

| Tile | GUID | x, z | rotY | Tile | GUID | x, z | rotY |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A start | `b86d5a` | 20.25, 8.39 | 270 | L | `91a071` | -9.51, 1.73 | 270 |
| B | `f9f35d` | 7.79, 8.35 | 90 | M | `df10a7` | 2.86, 1.57 | 271 |
| C | `38eda2` | -4.82, 8.35 | 90 | N | `6479d3` | 15.42, 1.27 | 271 |
| D (rotZ 180) | `96e8da` | -17.40, 8.35 | 90 | O turn | `bb5d9b` | 24.25, 0.56 | 181 |
| E turn | `a8f255` | -26.24, 7.80 | 180 | P turn | `711867` | 24.51, -4.22 | 271 |
| F | `90c824` | -27.09, -0.71 | 0 | Q turn | `239d1e` | 20.06, -5.23 | 225 |
| G turn | `ef3544` | -26.59, -9.62 | 90 | R turn | `339d7a` | 16.19, -8.05 | 270 |
| H turn | `e15555` | -22.17, -10.27 | 45 | S turn | `eecb53` | 11.43, -8.45 | 315 |
| I turn | `e7de40` | -18.50, -6.73 | 315 | T turn | `937ed2` | 7.59, -5.61 | 270 |
| J turn | `6e0da1` | -20.90, -2.40 | 45 | U finish | `0401b8` | -1.22, -5.11 | 90 |
| K turn | `098542` | -18.20, 1.21 | 90 | | | | |

A catalogue of all 42 tile faces sits off to the side at x above 70, with A to U text labels.

## Protocol between Node and the table agent (version 1)

The table side and the Node side are built separately against this contract. Change it here first if it has to change.

**Entry point.** The agent defines one global table, `TTSBuddy`, with `TTSBuddy.handle(requestJson)`, which takes a JSON string and returns a JSON string. Node sends `return TTSBuddy.handle(<Lua string>)` through "Execute Lua Code" and reads the string from the return message. Only one request is in flight at a time. Every request has `op` and `protocol: 1`, and every response has `ok` and echoes `callId` when the request carried one, so Node can match a reply to its request.

**What the live game requires** (checked on the loaded Workshop table, TTS 14.2.2, 10 November 2026):
- An execute request must carry an integer `returnID`. TTS then replies with message 5 carrying the same `returnID` and the `returnValue`. Without a `returnID` there is no reply at all. Use a fresh `returnID` per request to match replies.
- If the Lua raises an error, the return message arrives with no `returnValue`, and a separate error message (inbound message 3) follows with the text but no `returnID`. So the script Node sends wraps the call in `pcall` and returns the error as a JSON value. An inbound error message is a diagnostic, never the reply to a request.
- `print` output arrives as inbound message 2 and is ignored.

**Agent source.** `tts/flamme-rouge/agent-files.json` lists, in load order, the Lua files that make up the agent, as paths from the repository root. Node reads those files, joins them with newlines and sends the result once when it attaches. Loading it twice must be harmless.

**Fallback.** If executed code turns out not to persist, the same agent is installed as the Global script by "Save & Play", and `onExternalMessage` passes `requestJson` to `TTSBuddy.handle` and sends back `{callId, responseJson}`. Node hides the difference behind one `call(request)` function.

**Requests.**

| `op` | Fields | Response |
| --- | --- | --- |
| `hello` | | `agent` (version string), `game` (`flamme-rouge` or `unknown`), `table` with `matched` (boolean) and `problems` (list of strings) |
| `view` | | The view below. Node polls this about once a second, and the agent may use each call as its tick for watching the table. |
| `act` | `requestId`, `matchId`, `revision`, `actionId` | `result` (`applied` or `rejected`), `reason`, `revision`. A repeated `requestId` returns the first result and does nothing else. |
| `control` | `requestId`, `command` | `result`, `reason`, `revision`. Commands: `start`, `ready`, `reveal`, `pause`, `resume`. |

An `act` is rejected unless Buddy is running, `matchId` and `revision` match and `actionId` is in the current `legalActions`. `ready` means the player's riders are placed. `reveal` means the player's cards are down.

**View.**

```json
{
  "ok": true, "protocol": 1, "game": "flamme-rouge",
  "matchId": "fr-1794310000-123456", "revision": 17,
  "phase": "setup", "status": "running", "busy": false, "round": 0,
  "waitingFor": "start",
  "note": "One plain sentence saying what happens next.",
  "seats": { "human": "Red", "buddy": "Blue" },
  "track": { "length": 78, "startArea": 5, "finishLine": 73 },
  "riders": [ { "id": "human-R", "team": "human", "kind": "R", "pos": 0, "lane": 0 } ],
  "humanCommitted": { "R": false, "S": false },
  "you": {
    "hand": { "rider": "R", "cards": [3, 5, 6, 7] },
    "committed": { "R": null, "S": 4 },
    "decks": { "R": { "draw": 8, "recycled": [3, 3, 4] }, "S": { "draw": 11, "recycled": [] } }
  },
  "legalActions": [ { "id": "17:commit:2", "type": "commit", "rider": "R", "slot": 2, "card": 5 } ],
  "lastRound": { "round": 2, "moves": [ { "rider": "buddy-S", "card": 9, "from": 4, "to": 13 } ], "exhausted": ["human-R"] },
  "announcements": [ { "seq": 5, "text": "Round 2: Buddy's Sprinteur played a 9." } ],
  "winner": null, "finishOrder": null
}
```

- `phase` is `setup`, `placement`, `energy`, `moving` or `finished`. `status` is `running`, `paused` or `attention` (something needs a person, explained in `note`).
- `waitingFor` is `start`, `human-placement`, `human-cards`, `buddy`, `table` (pieces are moving) or `nothing`.
- `busy` is true while pieces are moving. No action is accepted then.
- `legalActions` is empty unless Buddy has to act now. Action types are `place` (with `rider` and `square`), `draw` (with `rider`) and `commit` (with `rider`, `slot` and `card`). IDs start with the revision, for example `3:place:R:4`, `17:draw:R` and `18:commit:2`. Node treats the ID as opaque and decides from the other fields.
- `you` is Buddy's private information: `you.hand` is only present while Buddy holds drawn cards. Nothing in the view describes the player's hand, deck order or face-down cards. `humanCommitted` only says whether a card is down.
- `announcements` holds the latest public lines with rising `seq` numbers. Node prints the ones it hasn't seen.

## Protocol details settled during the build

Both sides agreed these while building, and the tests on each side depend on them.

- The manifest is a bare JSON array of paths. The joined files load as one chunk, so they must not end with a top-level `return`.
- Every response echoes `callId`, including error replies. `TTSBuddy.handle` never raises: a failure comes back as `{"ok": false, "error": "..."}`. The reply fields `luaError` and `agentMissing` belong to Node's wrapper, so the agent doesn't use them.
- Before `start`, `matchId` is an empty string, `seats` is null and riders are at position 0.
- `reason` is always a string, empty when a request was applied. An `act` or `control` without a `requestId` gets `ok: false`.
- The player putting a card down doesn't change the revision, so it can't reject a move Buddy is about to make. The revision changes with the engine, the phase, the status and Buddy's hand.
- A `reveal` with a card missing or wrong is `rejected`, sets `status` to `attention` with the reason as the note and changes nothing on the table. Placement and reveal problems clear by themselves once the table is put right. `resume` clears any attention.
- While paused, in attention or busy, `legalActions` is empty and acts are rejected.
- `start` works once per table load. Buddy takes the seat directly across: Blue with Brown, Red with Green.
- Each entry in `lastRound.moves` also carries `lane`. Every `commit` action carries `rider` and `card`.
- Node refuses a whole view, and takes no action, if a field has the wrong type or a value outside the lists above. Adding a value means changing both sides.
- Node keeps polling `view` while paused so the agent keeps ticking. After an unclear reply it re-sends the same `requestId`, and pauses after three tries.

## Open questions for the spike

Questions 1 and 2 were answered on 10 November 2026 with a read-only probe on the live Workshop table (117 objects, stub Global script, host seated at White). So the execute route works and the "Save & Play" fallback isn't needed.

1. **Answered: yes.** Lua sent with "Execute Lua Code" to Global (`guid` "-1") keeps its globals and functions between calls, and the return message carries a string result back. `JSON.encode` is available.
2. **Answered: yes for `Wait.time`.** A callback scheduled from executed code ran half a second later. `Wait.frames` wasn't tried.
3. **Answered: yes, short of a real click.** `UI.setXml` applies on the next frame, `createButton` works on a spawned object, and `Global.call` reaches a function defined by executed code, which is the lookup a click uses. Nobody has clicked the button yet. The original question: can executed code add working controls: `UI.setXml` with `onClick`, or `createButton` on a spawned object with a click function in Global?
4. **Answered: yes.** `onObjectSpawn`, `onPlayerChangeColor` and `onExternalMessage` defined by executed code all fire, and `Wait.frames` runs too. The original question: do event handlers defined this way ever fire (`onExternalMessage`, `onObjectDrop`)? If not, polling through execute is enough.
5. If none of that holds, does "Save & Play" with Buddy's script as Global work on a Workshop table without touching the Workshop file, and what does the reload reset?
6. **Answered** in "What the cached save shows" above. The original question: what do the card and tile images show? Confirm card values per ID, the squares on each tile type, which end of each tile comes first and where the start and finish lines are.

## Stages

**A. Spike and transport.** Answer the open questions on the live game. Add an execute-and-return transport next to the existing bridge, tested against a mock TTS endpoint. Record the evidence.

**B. Flamme Rouge on the Workshop table.**
- The table profile for this mod, and a check that the live table matches it.
- Track geometry: a world position for each square and lane, worked out from the tile positions. Check it with numbers: neighbouring squares are evenly spaced, including across tile joins.
- The agent: seats, placement, Buddy's physical draws and commits, the player's commit spots, reveal, moving riders, slipstream, exhaustion cards, removing played cards and announcements.
- The engine change for revealed values.
- The Node side: table recognition, the Flamme Rouge loop, a rules-based Buddy first and then the local model.
- A full live race against the rules-based Buddy, then one against the model. Signal Run's suite still passes.

**C. Guided first round.** Buddy explains each phase as the player's first round goes along.

## Done means

- `npm test` passes, including the Signal Run suites.
- From a freshly loaded Workshop table, the documented steps reach the finish of a race against the rules-based Buddy with no manual repair, and the result is announced.
- Nothing from the mod is in Git.
- The quick start says how to play it, and [validation.md](validation.md) says what was checked live and what wasn't.
