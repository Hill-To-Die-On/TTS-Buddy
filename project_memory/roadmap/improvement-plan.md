# TTS Buddy MVP plan and roadmap

Personal-use Windows MVP 0.1.2 · Updated 11 November 2026

[Detailed implementation plan](mvp-implementation-plan.md)

## MVP outcome

A Windows player opens one supported Tabletop Simulator save and finishes a match against TTS Buddy in the same local session. Buddy recognises the relevant pieces, sees what its seat is allowed to know, chooses and plays its own legal turns, and tracks the result. The player uses the normal tabletop controls. The AI seat is driven by the host's script, with the existing TTS installation as the only game client.

**First game proposal.** Use an original, short two-player draw-and-play card game with a hidden hand, a targeted card effect and a clear scoring or win condition. The first table can use simple cards and tokens. This tests fair observations, rule exceptions and turn progression in a game small enough to replay frequently. Confirm the fixture in the first milestone. A third-party game can be a later test with authorised material.

## Two ways to test play

- **ChatGPT desktop experiment.** On a disposable local table, see whether Computer Use can recognise visible pieces, make a legal move, operate cards or dice, and hand play back across three consecutive turn exchanges. Record timing, prompts and manual interventions. Keep this as an interactive mode if it works reliably. OpenAI documents desktop app control. Account access and sustained gameplay in TTS are questions for the test. [OpenAI Computer Use guide](https://developers.openai.com/training/walkthroughs/using-your-computer-and-browser)
- **Scripted bridge for repeatable play.** Use a small local process and a reviewed Lua script in the supported save. Start with structured custom messages over TTS's documented localhost connection. Evaluate the existing experimental MCP server for transport and test ideas. Test callback port conflicts and reconnection on Windows. If code is reused, pin the revision and retain its MIT notice. Its general table tools and best-effort filtering require review before reuse. [TTS External Editor API](https://api.tabletopsimulator.com/externaleditorapi/) · [Existing TTS MCP server](https://github.com/gosuni2025/tabletop-simulator-mcp)
- **Model choice.** Build a deterministic test player first, then try one local model as the default for the autonomous MVP. Measure it on the target PC. Where a supported desktop integration works, the same restricted interface can support a ChatGPT-driven turn. A hosted model can be evaluated separately if local quality or speed falls short. The OpenAI API has separate billing from ChatGPT. [OpenAI billing documentation](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform)

## How a turn works

1. The game adapter identifies objects in the supported save, tracks the active seat and publishes a versioned view containing public state, Buddy's own hand, recent permitted events and legal action IDs.
2. The model chooses one action ID and can supply a short explanation. The rules code handles legality, effects, scoring and the outcome. Define the rules once for the chosen game from a short, reviewed rule sheet and cover each effect with a test.
3. The local bridge rechecks the active seat, action and state version before applying it, then confirms what changed. Each request has an ID so a delayed acknowledgement or reconnect cannot repeat a draw, play or score change.
4. The player can pause Buddy or take over. On a timeout, unexpected table change or ambiguous result, pause and reread the authoritative table state before continuing. Resume after restarting Buddy while the TTS session remains open. Store a minimal, redacted turn history locally.

Filter before handing observations to a model, chat tool or diagnostic log. The AI-facing interface accepts only game actions. Keep raw table inspection, arbitrary Lua execution and general object mutation out of that interface. Treat a fully privileged local host as trusted for this prototype.

## Roadmap

Working estimate for one developer is **10–18 focused development days**, with playtest availability and fixes determining the calendar. Re-estimate after the first milestone.

| Milestone | Effort | Exit gate |
| --- | --- | --- |
| M0 · Prove the connection | 1–2 days | On the current Windows TTS build, read a known object, apply one named move, observe the result and reconnect safely. Choose the demo game and record the desktop experiment and bridge reuse decision. |
| M1 · Finish a game with a test player | 3–5 days | From setup to final score, one human and a deterministic opponent finish the supported game in TTS. The rules tests cover each card effect, scoring and game end. |
| M2 · Replace test decisions with a model | 4–7 days | Buddy finishes full matches with model-driven moves. Test pause, manual takeover and recovery after a forced interruption. Retain the deterministic player for comparison and debugging. |
| M3 · Package the personal MVP | 2–4 days | Produce a reproducible Windows package, demo save and quick start. Verify the included runtime and save against the technical evidence below. |
| External pilot | Later | Resolve distribution questions, collect independent playtest feedback and accept a revision for the pilot tag. |

M0 evidence, including the desktop experiment and bridge reuse decision, is recorded in [docs/m0-evidence.md](../../docs/m0-evidence.md). [Validation](../../docs/validation.md) records the live model batch, recovery checks and two timed setups from the exact M3 candidate ZIP. The [pilot brief](../../docs/pilot.md) covers the remaining distribution clarification and independent playtest. The pilot tag follows acceptance of those checks.

The private 0.1.0 ZIP contains the exact runtime and save that finished a scripted local Singleplayer match. The 0.1.1 launcher update adds model-loading progress and keeps startup errors visible. Version 0.1.2 discovers local models, verifies that a candidate can play a sample turn and offers an Ollama download with interactive consent when needed. Package reproducibility, fresh-extract tests and the VM observations are in [validation](../../docs/validation.md). A personal playtest confirmed the game controls and responsive Buddy turns after loading a fresh save. A complete personal match result and independent playtest remain open.

### Delivery backlog

<!-- atlasmind:roadmap-items:start -->
- [x] M0 · Prove local TTS read, named move, acknowledgement and reconnect on a disposable save. #mvp <!-- rm:mvp-bridge-spike -->
- [x] M0 · Run the subscription-only desktop control test and decide which bridge code, if any, to reuse. #mvp <!-- rm:mvp-desktop-and-reuse -->
- [x] M0 · Pick the demo game and write the one-page rules and expected outcomes. #mvp <!-- rm:mvp-demo-fixture -->
- [x] M1 · Map the demo save's pieces to game state and implement seat-specific observations and legal actions. #mvp <!-- rm:mvp-game-adapter -->
- [x] M1 · Run a full match with the deterministic player and verify turn order, effects, final score and win condition. #mvp <!-- rm:mvp-baseline-match -->
- [x] M2 · Connect one model provider, compare its decisions to the test player and surface Buddy's public move explanations. #mvp <!-- rm:mvp-model-player -->
- [x] M2 · Verify hidden-information filtering, interrupted actions, pause, takeover and resync. #mvp <!-- rm:mvp-turn-safety -->
- [x] M3 · Package and verify the personal-use Windows MVP. #mvp <!-- rm:mvp-personal-package -->
- [ ] External pilot · Collect independent feedback, complete distribution review and tag the accepted pilot build. #mvp <!-- rm:mvp-pilot -->
- [x] Flamme Rouge · Verify the local table, lock the introductory course and test the rules and private commitments. #post-mvp <!-- rm:flamme-rouge-rules -->
- [ ] Flamme Rouge · Finish a live race against a deterministic Buddy and verify recovery during the reveal phase. #post-mvp <!-- rm:flamme-rouge-baseline -->
- [ ] Flamme Rouge · Finish a live head-to-head race with a local model and rerun Signal Run checks. A full live race with the local model ran on 11 November against a scripted stand-in; a person still has to play one. #post-mvp <!-- rm:flamme-rouge-model -->
- [ ] Tutorial · Play through the Signal Run tutorial live in TTS, with a local model explaining each step. #post-mvp <!-- rm:tutorial-signal-run-live -->
- [ ] Tutorial · Give every game adapter its own lessons, starting with Flamme Rouge on its table. #post-mvp <!-- rm:tutorial-every-game -->
- [x] Workshop tables · Attach Buddy to a loaded Workshop table at runtime and recognise it from a table profile, starting with Flamme Rouge. #post-mvp <!-- rm:workshop-attach-survey -->
- [ ] Workshop tables · Survey a table Buddy has no profile for, with the player confirming the mapping. #post-mvp <!-- rm:workshop-survey-unknown-table -->
- [x] Resources · Check graphics and system memory before using a local model, keep a reserve for the game and Windows, and pause when the table slows down. #post-mvp <!-- rm:resource-awareness -->
- [ ] Resources · Check the reserve, the slow-table pause, model unloading, making room by replacing another app's model (and reloading it), moving to a desktop assistant at start-up and mid-game, and the 85% processor threshold with Tabletop Simulator running. #post-mvp <!-- rm:resource-awareness-live -->
- [x] Models · Benchmark models against the rules-based Buddy in Flamme Rouge. #post-mvp <!-- rm:model-benchmark -->
- [ ] Models · Give the model a preview of each option in Flamme Rouge. The rules-based Buddy now beats "always the biggest card" after tuning. #post-mvp <!-- rm:flamme-rouge-stronger-player -->
- [ ] Workshop tables · Show on the table when Buddy isn't connected, and don't offer the race buttons until it is. #post-mvp <!-- rm:workshop-buddy-connected -->
- [x] Game memory · Keep a folder per game with its rules, table profile, lessons, learnings and tested players, and load it at start-up. #post-mvp <!-- rm:game-memory -->
- [x] Game memory · Tune Flamme Rouge's strategy settings against the rules engine, keeping only changes that win more, and load them next time. #post-mvp <!-- rm:game-memory-learnings -->
- [ ] Game memory · Learn an unknown game: survey, own-words rule sheet, drafted rules logic with tests, guided first game, trust levels. #post-mvp <!-- rm:game-memory-learn-new-game -->
- [x] Horrified · Survey the Workshop box with Universal Monsters unpacked and attach Buddy alongside the mod's scripts. #post-mvp <!-- rm:horrified-survey -->
- [x] Horrified · Learn the rules from the table and rulebook into drafted game memory: profile, own-words rule sheet, rules logic with tests. #post-mvp <!-- rm:horrified-learn -->
- [ ] Seats · Protocol version 2 with any mix of people, Buddies and empty seats, each Buddy seeing only its own seat. Built and tested offline for Horrified; not yet tried live. #post-mvp <!-- rm:multi-seat -->
- [ ] Horrified · Play a cooperative game to the end with at least one person and two Buddies, then teach it with lessons and a guided first game. Lessons and the guided game are built and tested offline; the live game and teaching test need The User. #post-mvp <!-- rm:horrified-play-teach -->
- [ ] Horrified · A stronger teamwork player: whole-turn plans, coordinated seats, and the harder Monsters (Wolf Man, Mummy, three or four Monsters). #post-mvp <!-- rm:horrified-stronger-player -->
- [x] Imperial Assault · Choose the mod and plan Buddy as the Imperial player and campaign games master: mission rules, trigger points, both sides' win conditions, and running every Imperial unit. #post-mvp <!-- rm:imperial-assault-plan -->
- [ ] Imperial Assault · Survey the mod live and draft the rules, the first mission's map grid and mission script. #post-mvp <!-- rm:imperial-assault-first-mission -->
- [ ] Imperial Assault · Play the first mission with Buddy as the Empire and games master, then carry the campaign to a second mission. #post-mvp <!-- rm:imperial-assault-campaign -->
- [ ] Imperial Assault · Make the Core campaign ready to test: every mission drafted, the stage between missions, Buddy's Imperial player and the live table agent, with a whole campaign played offline ([plan](../../docs/imperial-assault-campaign.md)). #post-mvp <!-- rm:imperial-assault-core-ready -->
- [ ] Imperial Assault · Expansions at setup, after the all-Buddy gameplay test: Buddy asks the players which expansions to enable or disable on the mod's menu, and leaves them all active if nobody changes the default. Buddy knows what each expansion brings to the table (heroes, Imperial classes, agenda sets, side missions, units, campaigns) and can explain it when a player asks. Asked for by The User on 2026-11-17. This replaces today's "untick all eight for a Core campaign" advice. #post-mvp <!-- rm:imperial-assault-expansion-choice -->
- [ ] Imperial Assault · Play a single mission on its own: a `--mission <name>` start option, a `mission` command and a picker on Buddy's board for any drafted mission, side missions included. Buddy offers a threat level and a standalone hero setup (no upgrades, or some XP and items) as defaults to change. Asked for by The User on 2026-11-17. #post-mvp <!-- rm:imperial-assault-mission-picker -->
- [ ] Imperial Assault · Choose which campaign to play, and draft each expansion campaign the way the Core one was: grids from the mod's own maps checked against the guides in The User's library, missions with tests, campaign structure, and new units. Order: Twin Shadows (mini-campaign) first, then Return to Hoth or Heart of the Empire, then the rest. Asked for by The User on 2026-11-17. #post-mvp <!-- rm:imperial-assault-more-campaigns -->
- [x] Learning · The mod-script study as a default step whenever Buddy learns a Workshop game. It has two halves:
  - a deterministic scan of the cached save: every script, every button and its owner, click function and colour checks, the XML UI, event handlers (`onChat`, drop, zones), destructs and shuffles;
  - a model-written study, by a desktop assistant or a strong local model, covering the feature map, the play flow step by step with its oddities, and a checklist.

  Both are stored in game memory as a drafted "table interaction" part, used by the table agent and shown to the player. Asked for by The User on 2026-11-17 ([plan](../../docs/mod-study.md)). Built 2026-11-17 (`start-buddy.cmd --study`), tested with fakes and the cached saves; first studies of Imperial Assault, Horrified and Flamme Rouge written by Claude Code sessions through Buddy's prompts and kept drafted; the table agents have read helpers but do not use the study yet. #post-mvp <!-- rm:learning-mod-study -->
- [ ] Imperial Assault · Live all-Buddy tests across several expansion packs, not only the Core Set: missions from Twin Shadows and at least two other expansions on the mod's own maps and figures, once those campaigns are drafted. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:imperial-assault-expansion-live-tests -->
- [ ] Horrified · Live all-Buddy testing on the Workshop table, the same way as Imperial Assault (the mod's own controls in its order of play, frame time watched, screenshots), with several tests across the expansion packs and Monster sets the mod offers. Starts once Joel is happy with the Imperial Assault testing. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:horrified-live-expansion-tests -->
- [ ] Games · The next games for Buddy to learn, in Joel's order (2026-11-17): Lands of Evershade, then SETI, then Stationfall, then World Order, then Oathsworn. Each goes through the full learning chain: survey, rule sheet, mod-script study and play flow, then live tests. #post-mvp <!-- rm:games-queue-2026-11 -->
- [ ] Learning · Revisit Horrified's mod study: re-run it now that the scan reads XML UI kept in Lua strings, so the hero chooser (`playerChosen`) and the Start Game handlers are studied, then check its Notebook findings (Start Game piling the item tokens, the version boxes making everyone a spectator, Krampus replacing the UI) on the table. Kept for later by The User on 2026-11-17, after Imperial Assault. #post-mvp <!-- rm:learning-horrified-study-rerun -->
- [ ] Imperial Assault · Before the first mission, Buddy offers the options the mod's author describes in its Notebook:
  - **The Tutorial mission** first: the Learn to Play tutorial, whose card is in the Core story deck. Buddy drafts the mission and uses it for a guided first game.
  - **Fog of War on or off,** only for missions whose map supports it. The play-flow study found the mod's fog doesn't apply to the Core 3D maps. Where it does apply, the map reveals gradually around the heroes. When it's on, Rebel Buddies and Buddy's public lines use only what has been revealed.

  Asked for by The User on 2026-11-17. #post-mvp <!-- rm:imperial-assault-notebook-options -->
- [ ] Models · Let thinking models answer, then benchmark larger models. #post-mvp <!-- rm:thinking-models -->
- [ ] Models · Give each game its own start-up sample turns and a list of models that pass its benchmark. #post-mvp <!-- rm:per-game-sample-turns -->
- [x] Assistants · Build the local tools for a desktop assistant on the player's subscription (Claude, ChatGPT) to play as Buddy, with the same restricted question a local model gets. Tested with fakes only. #post-mvp <!-- rm:assistant-brain-tools -->
- [x] Assistants · Build a page with lettered buttons for assistants that use desktop control, and let a game say it needs an assistant. Tested with fakes only. #post-mvp <!-- rm:assistant-brain-desktop-control -->
- [ ] Assistants · Play a full live race with a real assistant through each route (Claude and Codex first), and record timings and what it took to connect. #post-mvp <!-- rm:assistant-brain-live -->
- [ ] Tutorial · Teach through a guided first round on the live table, starting with Flamme Rouge. #post-mvp <!-- rm:tutorial-guided-round -->
- [x] Table chat · Buddy reads and answers the game chat in Flamme Rouge, Horrified and Imperial Assault: rules answers without a model, a teammate's suggestions mapped to legal moves, rare taunts, and an opponent speaking from the public view only ([table chat](../../docs/table-chat.md)). Tested offline only. #post-mvp <!-- rm:table-chat -->
- [ ] Table chat · Check the chat hook live in Tabletop Simulator in each game, including Imperial Assault 3D's own chat commands beside it and private lines with printToColor. #post-mvp <!-- rm:table-chat-live -->
- [x] Settings page · A local page (`buddy-ui.cmd` or `start-buddy.cmd --ui`) for the player choice and fallbacks, live resources, each game's start-up defaults, tuned settings, play groups and memory, training jobs and Buddy's status; saved settings are start-up defaults below the flags ([settings page](../../docs/settings-page.md)). Automated tests, and checked by hand in a browser with a throwaway Buddy folder. #post-mvp <!-- rm:settings-page -->
- [ ] Settings page · Use it beside a live Buddy on a table: status while playing, saved seats, chat and player order applied at start-up, and a full tuner run saved from the page. #post-mvp <!-- rm:settings-page-live -->
- [x] Strategy · Design a strategy layer for every game: plans over several turns, objectives and the clock above kills, role profiles from rules data, team plans that never cross sides, opponent models from public information, the games master's whole-mission plan and GM sheet, adaptive difficulty, models choosing among plans, measurement and performance, with Imperial Assault as the worked example ([design](../../docs/strategy.md), [IA notes](../../docs/notes/imperial-assault-strategy.md)). Asked for by Joel on 2026-11-17. Design only, measured against today's players offline. #post-mvp <!-- rm:strategy-design -->
- [ ] Strategy · S0, baseline: the IA benchmark reports objective completion per mission (each step and its round), and a scenario run records today's Target of Opportunity failure. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-baseline -->
- [x] Strategy · S1, the shared core (`tts/strategy/`): plans, objective graphs with enablers, clock-aware evaluation, assignment, re-planning with hysteresis, explanation parts, tested on a toy game. Asked for by Joel on 2026-11-17. Done 2026-11-17: `test/strategy-core.lua` passes in `src/run-lua.js` (the four acceptance checks of design section 10, settings, determinism, no plan); a toy of 6 pieces and 8 objectives plans in about 0.43 s in Fengari against a 2 s budget ([README](../../tts/strategy/README.md)). Toy games only; no game adapter yet. #post-mvp <!-- rm:strategy-core -->
- [x] Strategy · S2, Imperial Assault role profiles derived from units, class cards, items and the wounded side, matching the IA notes. Built in `tts/imperial-assault/strategy/roles.lua` (`IARoles.profile(piece, state)`), tested by `test/ia-roles.lua` (every Core hero and Imperial group gets the notes' roles bar one correction, the AT-ST, which is a ranged striker and tank while Vader is the Core's breaker; a card, an item, the wounded side, an exhausted card and strain each change a profile; an unmodelled ability is listed as unknown; every starting Core hero has 0 object work against a 5-block door). Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-ia-roles -->
- [ ] Strategy · S3, Imperial Assault situation and objective graphs for both sides in every Core mission, with rates from `IAEval`. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-ia-situation -->
- [ ] Strategy · S4, the Rebel team plan steering `IARebel`, with the separation tests extended; Target of Opportunity's scenario bar met. Waits for ia-player's Target of Opportunity fix. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-ia-rebel -->
- [ ] Strategy · S5, the Empire's plan steering `IAImperial`; Under Siege and Breaking Point Imperial wins reached. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-ia-empire -->
- [ ] Strategy · S5b, the games master plans the whole mission from the Imperial-only information (triggers, reserves and arrivals, threat banked ahead of a known trigger, the intended pressure), with a GM sheet shown only to the Imperial seat, or in Buddy's window during an all-Buddy run, and never to a Rebel seat or public chat until the mission reveals it. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-gm-sheet -->
- [ ] Strategy · S6, opponent reads and tendencies per play group and side, from public history only. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-opponent -->
- [ ] Strategy · S7, the IA planner live on the Node side, one Fengari worker per side, with a board digest and intent request within budget (with ia-agent). Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-ia-live -->
- [ ] Strategy · S8, plans explained privately to teammates in table chat, stated intent from people, and `plan` questions for models and assistants. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-explain -->
- [ ] Strategy · S9, Flamme Rouge adapter: energy schedule, slipstream preview, sprint timing from the cards left, opponent model. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-flamme-rouge -->
- [ ] Strategy · S10, Horrified adapter: one team plan for the heroes, item economy and threat juggling, replacing `focusOf`. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-horrified -->
- [ ] Strategy · S11, strategy weights and tendencies tuned and kept in game memory, shown on the settings page. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-tuning -->
- [ ] Strategy · S12, live checks on the real table: an all-Buddy Target of Opportunity and one with Joel beside a Rebel Buddy. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-live -->
- [ ] Strategy · S13, skill reading: outcomes and margins, the quality of people's choices against Buddy's own evaluation, pace and help asked for, kept per play group from public information only. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-skill-reading -->
- [ ] Strategy · S14, adaptive difficulty in every game: one difficulty value mapped to in-character controls per game (the fair games master included), `auto` aiming at close, fun games and a sensible win rate, fixed levels from easy to brutal, explained on the settings page and adjustable in chat; never cheating, every eased choice legal. Asked for by Joel on 2026-11-17. #post-mvp <!-- rm:strategy-adaptive-difficulty -->
<!-- atlasmind:roadmap-items:end -->

### Pilot release gates

These thresholds are initial targets for the local pilot.

- **Setup.** Two fresh setups following the quick start reach Buddy's first turn within 10 minutes, timed after installing the prerequisites and preparing the supported model.
- **Complete play.** Five consecutive full matches with the model enabled, with zero illegal actions applied, zero duplicate moves and zero manual state repairs. Log whether each match finished with the correct winner and score.
- **Fair information.** In paired test states that differ only in the human hand or unrevealed deck order, Buddy receives the same observation and legal actions. Check that diagnostic output and action errors also exclude those identities, and that a guessed object ID cannot be used to act on a private object. Exercise a legal reveal separately and verify it becomes available only to the intended seat.
- **Recovery.** Force a model timeout, a lost acknowledgement after a move, a stale decision after the human moves and a Buddy restart mid-match. The app pauses or resynchronises without replaying a move. Stop and manual takeover both work.
- **Playing experience.** Target a median of 10 seconds or less from Buddy's turn starting to its move being applied, across at least 20 AI turns on the pilot PC. Record the slowest turn and ask each tester whether they'd play another match.

## After MVP

- **Next.** Build the [Flamme Rouge head-to-head adapter](../../docs/flamme-rouge.md) for one local introductory race, on its existing Workshop table. It's the first test of Buddy joining a Workshop game it didn't come with, on the way to joining any Workshop game as an opponent, a teammate or a games master. Use visible track movement and private simultaneous card choices to exercise the adapter boundary. Verify the game identity before any model request or move and keep Signal Run compatible. Imperial Assault Skirmish remains the later tactical candidate.
- **Tutorial mode.** Every supported game gets step-by-step lessons that Buddy explains at the table, with practice moves checked by that game's rules. The shared runner and the Signal Run lessons are built and tested, and the Flamme Rouge lessons are ready for its table. [Tutorial mode](../../docs/tutorial.md)
- **Later.** Add voice, campaign memory and spoiler controls for **ISS Vanguard**, tactical movement and line of sight for **Imperial Assault**, then negotiation, several AI factions and separate player memories for **Twilight Imperium**.
- **Separate decisions.** Evaluate a separate Steam client if an independent player seat becomes a requirement. Treat online automation, third-party assets and monetisation as separate permission and distribution reviews. TTS's published EULA addresses mod distribution and unauthorised automation in online features. [Tabletop Simulator EULA](https://store.steampowered.com/eula/286160_eula_0)
