# Product Facts

> Maintained page for product behaviour, limits, defaults and decisions.

## What It Does

TTS Buddy 0.1.2 is a personal-use Windows MVP for Tabletop Simulator. Its Signal Run implementation connects to a local table, presents seat-specific legal moves, plays Buddy turns and records public turn history. The private ZIP includes the Windows launcher, prebuilt save and first-run guide. The 0.1.0 live evidence covers five consecutive model matches using scripted White-seat moves. Version 0.1.2 adds automatic local model selection and an optional download. The personal playtest confirmed the visible controls and reported responsive Buddy turns after loading a fresh save. A complete personal match result, independent feedback and external pilot acceptance remain open.

## Planned MVP Limits

One human and one AI opponent, one supported two-player game save and one local Windows TTS session. The selected original game is Signal Run. Live tests used a locally imported Qwen3 4B model on the development PC and the official Ollama tag on CPU in the Windows test VM. The VM runs Tabletop Simulator with software rendering. The [validation record](../../docs/validation.md) tracks the guest results and remaining pilot checks.

The Windows launcher checks running local model servers and, unless `--baseline` is used, measures the PC's free graphics and system memory first (see Hardware And Resource Awareness below). Among models that fit with the reserve to spare, it prefers one that is already loaded, then `qwen3:4b-instruct-2507-q4_K_M` in Ollama, then other suitable local models from Ollama and LM Studio and an active text model from Unsloth Studio. There is no fixed size limit when memory can be measured. When it can't be, Buddy falls back to a fixed rule: no model over 6 GB, and nothing loaded beside another model. Each candidate must make the winning move on a sample Signal Run turn before it can play a match. Buddy requests a 2,048-token context for automatically selected Ollama models and for LM Studio models it loads. If the local Ollama server is available and no candidate succeeds, Buddy can offer to download a suggested missing model. It requires an explicit yes in an interactive console. The launcher shows progress during checks and keeps startup errors visible. An explicit Ollama model or server setting pins that configuration. Baseline mode uses the deterministic player and skips model setup.

## Hardware And Resource Awareness

2026-11-11 · Buddy should know what the PC can spare before it uses a local model, and keep Tabletop Simulator and Windows running smoothly. The decision followed two live incidents on the development PC (RTX 4090, 24 GB) with a 27B model loaded in LM Studio: loading a second model froze the game, and using the loaded 27B model put the card at 100% load with about 1 GB free and stalled the game for several seconds. The design is in [resource awareness](../../docs/resource-awareness.md): measure free graphics and system memory, keep a per-game reserve (3 GB of graphics memory by default), only load or use a model that leaves the reserve, say what was found in one line, and pause when the table gets slow. It was built on 2026-11-11 (`src/resources.js`). It has not been checked with Tabletop Simulator running yet.

Defaults: 3 GB of graphics memory kept free per game (Signal Run and Flamme Rouge), 4 GB of system memory kept free, a 1 GB allowance for a model's context on top of its size on disk, and a pause after two table calls in a row over 3 seconds or under 0.5 GB of graphics memory free. Graphics memory is read with `nvidia-smi` at start-up, before each model load and at most every 5 seconds in play. `--baseline` measures nothing. A model pinned with `TTS_BUDDY_MODEL` is used anyway, with a warning if it doesn't fit. Model preference among those that fit: one already loaded, then models the game has been tested with (none listed yet), then the Ollama default, then the rest, smaller first. Buddy unloads a model it loaded itself when start-up drops it and when Buddy stops, and says so in one line. It never unloads a model that was already loaded when it started.

2026-11-11 · The User's ruling: there is no fixed size limit on local models. A model over 6 GB is fine when the PC has the capacity, so Buddy must read the hardware and decide each time, at start-up and while it plays. The fixed 6 GB rule stays only as the fallback when graphics memory can't be measured. Whether a model plays a given game well enough is a separate question, to be answered per game with sample turns and an offline benchmark.

## Horrified (Next Game, Planned)

2026-11-11 · The User chose Horrified as the next Workshop game, to test learning a game on the table, several human and Buddy players, and Buddy as a teammate. The table is **Horrified - All Versions + Krampus Expansion - HD** (Workshop ID 3455832020): a box of five sets with their own setup scripts, eight hand zones, four rulebooks inside and 445 named objects. The earlier Horrified mod (2178364012) had missing assets. The first target is Universal Monsters for 1 to 5 players. The User has never played it, so it also tests Buddy teaching from rules it learned itself. The plan is in [Horrified](../../docs/horrified.md).

Survey done on 2026-11-11: Buddy attached alongside the mod's scripts without breaking them, and the table was put back exactly. Almost everything at this table is public (only deck order and the item bag are hidden). The mod's "Start Game" deals Perks only to seated players and unpacking a set makes everyone a spectator, so Buddy seats need handling. A drafted profile, own-words rule sheet and a list of 40 rules with test positions are in `tts/horrified/`; Since then the Monster and Perk cards, the board and the Monster mats have been mapped from the mod's images, and drafted rules logic for Universal Monsters (1 to 5 Heroes) passes tests for all 40 rules plus 20 seeded games. The colour and strength of 29 of the 39 Item kinds are still unknown and need a live game. Teaching is built (2026-11-11, offline only): twelve lessons from Buddy's own rule sheet with four practice steps, a Tutorial button on the seat panel, and a guided first game (`--guided`) that pauses to explain each turn and waits for a person's OK on Buddy moves while the rules are drafted. Start-up options `--seats` and `--monsters`. Headline benchmark with Monsters drawn at random: 9.9% wins with 2 Monsters, 0.4% with 3, none with 4. In the benchmark, tuning the rules-based teamwork player (Item value 8 to 24, danger 12 to 4) raised Dracula and the Creature with 2 or 3 Buddy seats from 16% to 44% wins (2026-11-11); the low first figure came mainly from those settings, plus the stand-in Item bag and the Mummy tablet misreading.

## Imperial Assault (After Horrified, Planned)

2026-11-11 · The User's direction: after Horrified, Buddy takes on Imperial Assault as the next step up. Buddy plays the Imperial side in the campaign, which makes it the games master as well as an opponent. It has to keep track of the campaign and mission rules, the trigger points on each map, the mission's win conditions for both sides, and run the full variety of Imperial units, so the game moves forward through the campaign's missions. A read-only survey chose **Imperial Assault 3D** (Workshop ID 1595192931): it is the only one with the campaign (campaign logs, story, side-mission, reward and agenda decks, a 138-map table, threat and round tracking, a games master role). Its local copy was downloaded on 2026-11-08. The Scripted Skirmish Table (1302788285) is two players only with no campaign. The plan, written but not started, is in [Imperial Assault](../../docs/imperial-assault.md): tactical rules, mission scripts that run every trigger and both win conditions, and a campaign record in game memory. Work starts after Horrified has been played live and taught.

## Game Memory

2026-11-11 · The User's direction: Buddy keeps a rules and learnings cache for each game it plays, so that once it can learn a new game by itself (and generate its own rules logic), the next load starts with those rules and everything learned from earlier games. The design is in [game memory](../../docs/game-memory.md). Each game's memory holds its identity, table profile, rules (an own-words rule sheet plus rules logic and tests), lessons, learnings and tested players, with provenance for every part. Built-in packs live in the repository; learned memory lives on the player's PC in `%LOCALAPPDATA%\TTS Buddy\games\<game>\` and never goes into Git. Generated rules carry a trust level (drafted, tested, played, reviewed), and Buddy asks the player to confirm moves while its rules are only drafted. A learning is only kept if it makes Buddy win more against the rules engine. Nothing private to the player's seat is stored. First steps built on 2026-11-11 (`src/game-memory.js`, `src/game-packs.js`, `src/learnings.js`): a folder and index per game (`TTS_BUDDY_HOME` moves the base), Signal Run and Flamme Rouge as built-in packs, history in each game's folder (`history.jsonl`; the old shared file is still read but no longer written), tuned settings, tested players, the `memory` command and `--reset-learnings` / `--forget-game` (both ask for a typed yes). A model counts as tested on a game after at least 20 benchmark races against the rules-based Buddy, winning more than half with no more than 2% invalid replies. The first tuning run moved Flamme Rouge's run-in from 14 to 30 squares (Rouleur) and 18 to 34 (Sprinteur); on 1,000 fresh races the tuned rules-based Buddy beat the old one 99% of the time and "always the biggest card" 66% (it used to lose to it 84% of the time). Those settings are saved on the development PC only. Learning an unknown game by itself is not built.

## How Well Buddy Plays Flamme Rouge

Measured on 2026-11-11 with the offline benchmark in `test/bench/` (whole simulated races against the rules-based Buddy, each seed raced twice with the sides swapped). Results and how to repeat them are in the [benchmark](../../docs/model-benchmark.md).
- With its built-in settings, the rules-based Buddy is weak: "always play the biggest card" beats it in 88% of 200 races, and random legal play in 23%. After tuning (see Game Memory) it beats "always the biggest card" 66% of the time.
- The 4B model (`qwen3:4b-instruct-2507-q4_K_M`) beats the rules-based Buddy in 69% of 200 races (95% interval 62 to 75%), with no invalid replies and under 0.1 seconds a choice. It is still clearly worse than "always the biggest card".
- The 27B model in LM Studio could not be judged: it is a thinking model and used Buddy's 96 reply tokens on reasoning, so 227 of 236 replies were invalid. Any thinking model fails this way today, at the table too.
- At 100 races, changing only the seeds moves a result by about ten points.

## Desktop Assistants

2026-11-11 · The User's ruling: Buddy should be able to use a desktop assistant on the player's own subscription, such as Claude or ChatGPT, when a local model isn't appropriate, isn't available or the PC isn't powerful enough. It may also be the only workable player for much more complex games. The design is in [desktop assistants](../../docs/desktop-assistants.md). The assistant answers the same lettered question a local model gets, either through local tools (preferred) or by clicking a button on a plain page with desktop control. It never controls Tabletop Simulator itself, because the first desktop-control test (M0) couldn't drag pieces. Each game says how strong a player it needs.

Built on 2026-11-11, with automated tests only and no real assistant connected yet. `start-buddy.cmd --assistant` opens a local port (127.0.0.1:39997, or a free port) with a new random token each start, and writes its address to `%LOCALAPPDATA%\TTS Buddy\brain.json` (`TTS_BUDDY_BRAIN_FILE` overrides). The tool helper is `node src/brain-mcp.js`, with the tools `wait_for_decision`, `choose_move` and `get_status`. The question page has one button per letter and no scripts. An assistant has 60 seconds to answer; after that, or after an answer that wasn't offered, Buddy pauses, and `baseline` finishes the game with the rules-based player. Buddy's player order is: what was asked for, a local model that fits and passes, a connected assistant, then the rules-based player. Buddy no longer exits when no local model can be used. Each game has a `player` need of `any` or `assistant`; Signal Run and Flamme Rouge are `any`. On the development PC, Claude and Codex are both set up with desktop control (The User, 2026-11-11), so they are the first assistants to try.

## Tutorial Mode

Added 2026-11-10. It's covered by automated tests, and a personal playthrough in TTS the same day was reported as good. Whether Buddy's model notes appeared in that playthrough wasn't recorded.

The Signal Run table has a **Tutorial** button for the White seat. It walks through eight lessons: the goal, taking a turn, Charge, Boost, Jam, hidden information, running out of cards and a wrap-up. Charge, Boost and Jam are practice steps, played with the hand buttons on staged positions and checked by the Signal Run rules. A wrong move resets the position. Starting the tutorial pauses any match, and Buddy can't play while it's open.

With a local model, Buddy sends one explanation per step. It's at most 240 characters, may only use numbers that appear in the lesson, is XML-escaped and is shown as "Buddy: ..." beside the lesson text, never instead of it. Baseline mode sends none. A failed explanation neither pauses nor retries.

The runner (`tts/tutorial.lua`) is game-agnostic, so each game registers its own lessons. Flamme Rouge has eight lessons ready for its table. [Tutorial mode](../../docs/tutorial.md)

## Flamme Rouge on the Workshop Table (Test Build)

The rules engine (`tts/flamme-rouge/rules.lua`) covers two teams on Avenue Corso Paseo:
- placement behind the start line, with each team placing both riders and the human first by default;
- energy draws of four, with recycling and reshuffling;
- private commitments;
- front-to-back movement, with the full-square fallback and the right-lane rule;
- slipstream and exhaustion (worth 2);
- finish order, with the right lane breaking ties;
- the ascent cap of 5 and the descent minimum of 5.

A rider with no cards at all plays an exhaustion card, because the rulebook doesn't cover it. The course is 78 squares, with 5 behind the start line and the finish line after square 73. The Workshop table's tile images confirm that, and that the course is flat. [Progress](../../docs/flamme-rouge.md#progress)

2026-11-10 · Flamme Rouge targets its existing Workshop table (Flamme Rouge [ENG] [RUS], Workshop ID 1203556563), as the first test of Buddy joining a Workshop game it didn't come with. The design, protocol and table facts are in the [build plan](../../docs/workshop-attach.md).

**How Buddy joins the Workshop table.**
- The launcher works out which table is loaded before it starts any model or makes any move. Signal Run runs as before. On the Flamme Rouge Workshop table Buddy loads its Lua agent into the running game through "Execute Lua Code" and checks the table against its profile. Any other table gets a message and no actions, and is checked again every 3 seconds.
- The agent's files are listed in `tts/flamme-rouge/agent-files.json`. Loading it needs no reload and never changes the Workshop file. It isn't kept if the table is saved.
- The player sits at Blue, Red, Brown or Green, and Buddy takes the seat directly across (Blue with Brown, Red with Green). White has no seat on this table, so Buddy asks the player to move.
- The player plays with the normal controls: riders onto the start squares, then each round one face-down card per rider on an outlined spot. Signals are an on-screen button or the Buddy window commands `start`, `ready` and `reveal`. `pause`, `resume`, `status` and `stop` also work.
- Buddy draws its own physical cards into its seat's hand, commits face down, then reveals, moves all four riders, applies slipstream, deals exhaustion cards and removes played cards, announcing each step in chat.
- One race per table load. To race again, load the Workshop game afresh. Typing `start` after a finish says so.
- Whether the player's card is down is judged only by what the table shows: one face-down card at rest on the spot with the right back. The card is first read at the reveal, which checks it came from that rider's deck.
- First full live races, with a scripted stand-in for the player and no interventions: 14 rounds against the rules-based Buddy on 2026-11-10, and 13 rounds against the local model (`qwen3:4b-instruct-2507-q4_K_M` in Ollama, about 0.15 seconds a choice, no invalid replies) on 2026-11-11. The stand-in won both. On 2026-11-11 The User played the first race by hand, at Blue against the rules-based Buddy, and won in 14 rounds; the on-screen buttons worked, and Buddy joined a race that had been started before it was running. [Validation](../../docs/validation.md#flamme-rouge-on-the-workshop-table)
- `--baseline` gives the rules-based Buddy: frontmost free start squares, its highest card below 7 away from the finish, and its biggest card in the run-in or when a card crosses the line. With a local model, the model chooses only the cards, from lettered options built from the validated view.
- History adds a public record per round and one per finish for Flamme Rouge. Nothing private to Buddy is written.

**Table facts worth keeping.**
- Rouleur card IDs are 100 to 119 and Sprinteur IDs 700 to 719, five per team in the order black, blue, green, red. Values run in ID order (3 to 7, and 2, 3, 4, 5, 9), except the black Rouleur, whose IDs 100 to 104 are 7, 3, 4, 5, 6. Exhaustion cards (IDs 500 and 601) are worth 2.
- A custom token's size in the game is 3.732 × scale ÷ √(image width × image height) world units per image pixel. At rotation 0 the image's right edge points to -x and its bottom edge to +z. This was fitted from this table and should carry over to other Workshop tables.
- An execute request needs an integer `returnID` to get any reply. Lua errors come back separately with no ID, so calls are wrapped in `pcall`.
- Seen live in TTS 14.2.2: a hand zone pulls back a card moved with a smooth move, `os.time()` returns a fraction, cards stacked by script merge into decks, and figurines report their type as "Tileset".

## Decisions

- 2026-11-10 · Choose Flamme Rouge as the next head-to-head adapter. Start with one base-game race on Avenue Corso Paseo in local Singleplayer. [Scope and acceptance](../../docs/flamme-rouge.md)

- 2026-11-09 · The feasibility plan calls for testing subscription-based desktop control where available and using a direct scripting bridge for structured interaction. The first test uses the existing TTS session.
- 2026-11-09 · TTS 14.2.2 silently dropped external-editor callbacks containing nested Lua tables in a live test. Signal Run encodes its inspection snapshot as a JSON string in the callback and the Node bridge decodes it.
- 2026-11-09 · Long-term targets include voice interaction, persistent campaign memory, several AI players and game-specific adapters. The [MVP plan and roadmap](../roadmap/improvement-plan.md) records proposed sequencing, pilot targets and open implementation decisions.
- 2026-11-09 · Continue personal, non-commercial development and Singleplayer testing while external sharing is deferred. Record personal play separately from independent pilot feedback.
