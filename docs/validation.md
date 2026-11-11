# Prototype validation record

Updated 11 November 2026. The local MVP is playable and has passed live technical checks. Independent player feedback and distribution review are pending for the pilot.

## Completed so far

- M0 disposable-table connection, read, named move, independent read and callback-port contention/rebind: see [M0 evidence](m0-evidence.md).
- Automated tests: `npm test` runs Node tests and the actual Lua rules and table callbacks in Fengari (a development-only Lua 5.3 implementation). Rules tests cover Charge, Boost, Jam and the minimum score, first-to-seven, exhausted deck winner/draw, invalid turn, and 20 seeded rules-only matches. Callback tests cover setup, action, duplicate request, stale request, paired hidden states and a guessed action ID. Node tests cover sanitisation, validation and simulated interruption/recovery. These are not substitutes for live play.
- In a fresh TTS Singleplayer prototype, a human played via in-game buttons and the deterministic player took five automatic turns. Charge, Boost and Jam were exercised; the game ended Human 7–Buddy 3, with the UI and CLI agreeing on the winner and no manual repair or duplicated move. An initial in-match inspection timeout was traced to nested TTS callback serialization; serializing the snapshot to JSON inside a flat callback fixed the live inspect/play/inspect loop. The later generated package added score previews and physical markers, which were subsequently exercised in the pilot batch below.
- One generated-save live model match completed from a clean setup: human played through White hand buttons, the actual CLI and local model played five automatic turns, and Buddy won 8–5 without repair. The CLI started before New match and waited correctly. The subsequently rebuilt save adjusted marker placement and added a public local history; it was tested in the pilot batch below.
- **Model decisions.** The original prompt missed an immediately winning Boost. With rule-provided score previews and letter choices, the final adapter returned legal moves and matched the preferred choice in all six tactical samples. The deterministic player matched five of the six. It missed the defensive Jam when the human had 6 points and Buddy had 3.

## Final-save pilot batch

The save used for live playtesting had SHA-256 `86D66505986EBF46DB5456B1798155DF78782198A6871E719533BCB346301C34`. It was loaded from a fresh slot 23; the physical markers were readable from White above the overlay. One setup, timed after prerequisites, reached the first model turn in 54.1 seconds. Five consecutive live matches used scripted White-seat actions against the real TTS table, production bridge/session and local Ollama model. Human–Buddy scores were 6–7, 7–6, 5–7, 4–7 and 8–5. Scores and revisions were independently asserted; no illegal or duplicate moves or manual repairs occurred. Across 28 model turns, median time was 1.8545 seconds and slowest 3.752 seconds, including a one-second polling allowance. The earlier model match was played with the human seat through the in-game buttons.

The save committed at `c0f2eaecbd0673266a1aa9a30c06eadc6ffa4e7c` has SHA-256 `556F93B9020C5C97351AF23F676854B381ED999BD1DDB64175E5179A9F65E193`. It differs from the live-tested save only by one trailing whitespace character in the embedded Lua. The rebuilt save passed the automated suite at that stage.

Live recovery checks covered a forced Ollama timeout, stale decision after table pause/resume during model choice, manual takeover/release, a lost applied acknowledgement followed by resynchronisation and duplicate-request ID, and a guessed action ID. After Node runtime formatting, a fresh Buddy process attached to the existing Human 1–Buddy 2 table without replay; a newly launched CLI later completed the pending model turn at Human 3–Buddy 2 to make it 3–3. Actual JSONL records contained only the expected public fields. A clean runtime copy without node_modules rebuilt the identical save, installed a fresh slot 24, loaded in TTS and played its first model move in 77.0 seconds from copy/build start. Human tester feedback and distribution review are still outstanding. These tests do not establish an independent human tester's willingness to play again.

## M3 packaging findings

Windows Git archive exports exposed CRLF in the outer save and source-dependent line endings in embedded Lua. The builder now normalizes CRLF and `.gitattributes` pins table files to LF. Exports with LF and CRLF inputs reproduced the same save SHA-256 `550D8A7F8F9AFD8F55FC5D60FB80F84DD673F94EDEAABD472B55F54F26F03292`. A check using `git archive --worktree-attributes` verified the attributes. Embedded Lua matched after newline normalization and non-script JSON fields were identical.

The build regression test failed against the M2 builder with a line-ending mismatch and passed against the M3 fix. The full `npm test` suite passed all 15 Node tests and the Lua suites, including 20 seeded rules-only matches. The final pilot revision remains to be selected.

## M3 Windows VM live checks

On 9 November 2026, a dedicated VirtualBox 7.2.22 guest booted Windows 11 Enterprise LTSC Evaluation with four virtual CPUs and 6 GiB of RAM. Setup needed recovery from stalled reboots. The guest file-transfer service came up after a cold boot with basic graphics and guest paravirtualization disabled.

The guest rebuilt candidate `1028598`, reproduced the normalized save checksum above and passed all 15 Node tests, including the line-ending regression. The live harness failed at the expected table connection check before the guest had a running copy of Tabletop Simulator. Steam's initial client update failed before installing its interface library. Verified stable Valve packages repaired it. Steam installed Tabletop Simulator 14.2.2 (Steam build `22252224`). Steam Cloud was disabled in the guest after Steam flagged a save sync conflict. The exact candidate was staged in unused guest slot 99 and loaded in a local Singleplayer table using the in-game console.

With 8 GiB of guest RAM and 3D acceleration enabled, Tabletop Simulator initialized Direct3D 11.1 through the VirtualBox WDDM adapter. The game remained at a black window without a scripting listener. Direct3D 11 software rendering through the Microsoft Basic Render Driver reached the menu and loaded Signal Run with VirtualBox 3D disabled.

The exact normalized save completed a scripted White-seat match against the deterministic player. Human won 7–6 after six Buddy turns. The harness checked the public observation fields, turn revisions, scores and winner.

The first simulated timeout check used a 250 ms deadline and did not observe a request reaching the test endpoint. A rerun with a 3-second deadline confirmed that the stalled endpoint received the request, the adapter raised a timeout and Buddy paused without a move. The rerun also passed stale-decision rejection after pause/resume, lost acknowledgement, reconnect and replay of the same receipt without duplicating a move. The product timeout was unchanged.

Guest Ollama 0.40.15 used the official `qwen3:4b-instruct-2507-q4_K_M` tag on CPU. The first live request hit the existing 30-second deadline during a cold load and Buddy paused. A separate warm-up completed in 19.9 seconds, including 18.4 seconds loading weights. Three consecutive model matches then finished at 6–7, 6–7 and 8–4 (Human–Buddy). The fourth paused on a stalled turn. VirtualBox logged 132 seconds of clock lag during that run, and Ollama logged a request lasting 100 seconds. The batch did not satisfy the five-match gate.

A second batch with the model preloaded and the guest display reduced to 800 × 600 passed five consecutive scripted White-seat matches. Human–Buddy scores were 5–7, 7–5, 7–6, 7–6 and 5–7. The harness verified scores, winners and revisions without illegal moves, duplicate moves or manual repairs. Across 25 model turns, the median was 6.00 seconds and the slowest was 6.05 seconds from turn dispatch through table confirmation. The 30-second model deadline and five-second table deadline were unchanged.

An initial live privacy probe timed out during another VirtualBox clock lag. The retry used synthetic states in the loaded table with matching public state and different hidden White cards and deck order. The raw Buddy observations matched. A guessed object ID returned a generic rejection without changing state. The probe verified White-scoped UI declarations during takeover, manual play, release to automatic play, and a draw in Buddy's projection. It inspected UI declarations on the Singleplayer host. The production CLI then attached, wrote only public history fields and stopped without changing the table.

## Local pilot package

`TTS-Buddy-M3-1028598.zip` packages the committed code and table from `10285982045d0ba2bc47bc852e918fdd36b9a506` with a fresh-machine quick start. Two independent archive builds produced the same SHA-256 `E950FCE393B1B60304AC7608E2711A783F1ED71A46D8DC5A283A9747CF32E67D`. A fresh extraction rebuilt the exact normalized save, passed all 15 Node tests and passed the Lua suite using the existing pinned development dependencies. The ZIP contains project files only. The licensed game, Node, Ollama and the model are installed separately.

Timed setup 1 used a fresh extraction of that ZIP, guest save slot 19 and the production CLI in Singleplayer. With the model warmed, elapsed time from extraction start through the first confirmed Buddy move was **2 minutes 10.5 seconds**. The harness invoked the same White-seat callbacks as the in-game New match and first card buttons. The first Buddy move was Boost at revision 3, with the history and live table showing a 2–2 score. An earlier attempt stalled in VirtualBox before model preparation finished and before the setup timer started.

Timed setup 2 used a separate fresh extraction and guest save slot 21. After guest control stalled between runs, Windows was shut down cleanly and cold-started with VirtualBox's Hyper-V guest paravirtualization provider. With the model warmed, the production CLI confirmed Buddy's first move after **1 minute 38.1 seconds**. Buddy played Boost at revision 3 to make the score 2–2. Both technical setups met the 10-minute target. The VM was shut down, its prior settings were restored and autostart was verified off.

## Personal launcher

The Windows launcher now loads the installed model before the first table inspection. The preload tests initially failed because the operation was missing. They then passed for a prompt-free load, a missing model and an incomplete response. The full suite passed 17 Node tests and the Lua tests.

A Windows smoke check invoked the actual batch file from a fresh runtime copy with simulated Ollama and TTS services on localhost. It verified preload before the first model move, a custom model, a deterministic baseline without Ollama and a startup error without table requests when the model was missing. The timed pilot ZIP above represents the earlier candidate.

On 9 November, the dedicated Windows VM ran the updated batch launcher against the exact Signal Run save in slot 99. The guest needed clock recovery while opening the save. Ollama reported the model unloaded before launch and loaded after **20.345 seconds**. Scripted White moves exercised a complete real Singleplayer match. Buddy won **7–6** in five Buddy turns. The driver checked every public revision and score through revision 11 and confirmed that the CLI agreed with the result.

The full-match driver's stop wait timed out after the confirmed finish. A separate check attached the same launcher to the finished game, observed pause and resume, then sent `stop` with standard input still open. The process exited with code 0 in **1.730 seconds**, released its callback port and left the table at revision 11 with the same final score. A personal playthrough remains the next usability check.

## Personal-use MVP package 0.1.0

`TTS-Buddy-Signal-Run-MVP-0.1.0.zip` includes the updated Windows launcher, prebuilt Signal Run save and first-run guide. Its SHA-256 is `E2EEFBCFE629024904B60ABA0160D63F96CFE03E5C4F559712A5B866C6C510BA`. The package recipe regenerated that ZIP byte for byte. The fresh extraction passed all 17 Node tests and the Lua suite, and rebuilt the save to SHA-256 `550D8A7F8F9AFD8F55FC5D60FB80F84DD673F94EDEAABD472B55F54F26F03292`.

All seven files used by the packaged runtime match the earlier live launcher archive byte for byte. The save also matches the one used for the five-match batch and recovery checks. Signal Run publishes the card just played, and the paired-state probe exercised a private draw in Buddy's projection and the permitted disclosure during White's takeover.

On the first clean MVP install, the extracted save loaded in guest slot 98 and the packaged launcher preloaded the cold model in **35.644 seconds**. VirtualBox then lost the guest heartbeat. Buddy paused on an uncertain table response, and the New match click reached the table after clock recovery. That attempt ended before the first Buddy move. A two-CPU restart stalled in firmware and the guest was restored to four CPUs.

The restored VM booted Windows, then Guest Control timed out during model preparation before the second install started. The exact ZIP has fresh-extract, save-load and cold-start evidence. Full-match and recovery evidence comes from the byte-identical live runtime and save above. The timed setup results remain those of the earlier package. A full playthrough through the visible controls remains a usability check.

## Windows startup patch 0.1.1

When the launcher window closed on startup, the local Ollama service was reachable and its model list was missing the default Buddy model. The model appeared on a subsequent check. The 0.1.1 launcher reports an incomplete extraction or missing Node.js, displays an animated bar during model preload and leaves startup errors visible in an interactive console until Enter. Redirected runs preserve the exit code and finish without a prompt.

All five new launcher tests failed before the changes and passed afterward. The fresh 0.1.1 ZIP passed all 22 Node tests and the Lua suite. Two builds produced the same SHA-256 `F5BF26ADB9B5E78252903714298C8904243BD7E07FF61CC6BB7DA1F9D4EAFF8D`, and the included Signal Run save rebuilt to the same SHA-256 as 0.1.0. A hidden Windows console using the packaged launcher and a simulated model failure showed 16 animation frames, kept the error visible until Enter and returned the original nonzero exit code.

## Automatic local model startup 0.1.2

Ollama listed the exact Qwen3 tag, and the earlier launcher request ended after two minutes while the runner was starting. With the new 2,048-token context, the installed model passed the startup probe in 37.5 seconds and chose the expected action on a second sample turn. A separate check isolated LM Studio and verified that it loaded the installed Qwen3 4B and passed the startup probe in 9.3 seconds. The check released its LM Studio instance and confirmed the other loaded model stayed in place.

The new selector tests first failed because automatic discovery was missing. They then passed for model filtering, a failed Ollama startup followed by LM Studio, an active Unsloth model, reduced context on normal turns, and approved, declined and noninteractive download paths. The fresh 0.1.2 ZIP passed all 28 Node tests and the Lua suite. The actual batch file also passed isolated Windows smoke checks for baseline, a pinned Ollama model, redirected startup, declining with Enter and approving with y. The download was simulated. The local Unsloth Studio API was unavailable during live validation. These checks exercised model inference without opening or moving the game table.

Two builds produced the same archive SHA-256 `987D1148B4E57FF58F2C7A85EA0E5237B4699AA7ADD0D003F3BCF0E997238C7B`. The included save rebuilt to the existing Signal Run checksum.


## Personal desktop playtest

On 10 November 2026 the loaded Signal Run table reported a Global Lua error during onLoad and showed no New match button. Loading a fresh Signal Run save in an existing test slot brought back the center panel and New match button with White already seated. The player then reported that the game worked and Buddy responded quickly. The playtest yielded qualitative feedback. A full match result and timings for this run were not captured. The cause of the earlier load error remains unverified.

## Tutorial mode and Flamme Rouge rules

These are automated checks only, run on 10 November 2026 on branch `feature/flamme-rouge`. `npm test` passed all 35 Node tests and every Lua suite:
- the tutorial runner;
- the Signal Run and Flamme Rouge lessons, walked through end to end with each practice check;
- the Signal Run table in tutorial mode: only White can start or advance it, Buddy can't play during it, practice runs through the hand buttons, Buddy's notes are escaped and only accepted for the current step, and the tutorial is saved with the table;
- the Flamme Rouge rules, with 20 seeded races.

The Node tests cover tutorial snapshot validation, the grounded tutor prompt, the rejection of notes with unknown numbers, one explanation per step without playing or pausing, and a selected LM Studio player explaining a step.

**Personal playtest, 10 November 2026.** The rebuilt save (SHA-256 starting `12481e2a713d2693`) was installed in slot 25 on the development PC, with Ollama serving `qwen3:4b-instruct-2507-q4_K_M`. The developer played through the Signal Run tutorial in Tabletop Simulator and reported that it was good. No problems were reported. This is personal feedback, not an independent playtest, and no step-by-step record was kept.

Not yet checked live:
- Whether Buddy's model-written note appeared under each tutorial step wasn't recorded in that playtest.
- The rebuilt save no longer matches the save checksums recorded above, so the earlier match and recovery evidence applies to the older save.
- The Flamme Rouge rules aren't connected to any table yet.

The launcher tests need `NoDefaultCurrentDirectoryInExePath` unset in shells that set it (see the [quick start](quick-start.md#checks-and-troubleshooting)).

## Flamme Rouge on the Workshop table

Checked on 10 November 2026 on the development PC, with TTS 14.2.2 and the Workshop game Flamme Rouge [ENG] [RUS] freshly loaded in Singleplayer. The design is in the [build plan](workshop-attach.md).

**Automated.** On the merged branch, `npm test` passed 215 Node tests (8 benchmark tests are skipped there) and every Lua suite. The 8 benchmark harness tests are skipped there and pass when run on their own. They cover:
- the execute-and-return transport against a mock TTS endpoint, including an error message, a late reply, a wrong call ID and a timeout;
- table recognition, checked against the real Signal Run script;
- the Flamme Rouge view validator, both Buddies and the session loop, with a whole simulated race driven to the finish;
- the table profile, the track geometry (even spacing, including across tile joins), the agent against a fake table, and the same view when only the player's hand, decks or face-down cards differ.

**Live attach probe (read only).** Lua sent with "Execute Lua Code" kept its globals and functions between calls, and `Wait.time` callbacks ran. A request without a `returnID` got no reply. A Lua error came back as a return with no value plus a separate error message. The table had 117 objects and a stub Global script, with the host at White.

**Live agent run.** The 66 KB agent loaded as one chunk and matched the table with no problems. With the host at White, `start` reported that the seat has no place on this table. With the host moved to Red, one full round ran:
- Buddy's four drawn cards landed in the Green hand zone, and its chosen cards went face down on its spots.
- Face-down cards placed for the Red team were recognised.
- The reveal turned all four over. The moves, a double slipstream, exhaustion for both of Buddy's riders, exhaustion cards on the recycle spots and played cards on the discard spots all matched the rules engine.
- Square positions on the live tiles matched the profile to within 0.013 units, and figurines rested on the tiles.

That run found three problems, each fixed with a test first: a card moved smoothly out of a hand zone was pulled back, `os.time()` returned a fraction that leaked into the match ID, and an emptied deck was still listed for one more frame. Afterwards the table was compared with a snapshot taken before the run: the same objects and positions, with only the card order inside six decks changed. Nothing was saved.

**Merged launcher.** `node src/index.js --baseline` from the merged branch printed "Buddy joined Flamme Rouge (deterministic, table agent flamme-rouge-agent/1)", and `status` and `stop` worked. No race was started in that check.

**Full live race against the rules-based Buddy.** Run with `node test/live/fr-race.mjs --live --baseline`. The driver runs Buddy's real launcher and plays the human side through a scripted stand-in inside the game, which uses only the public view and its own hand. No person was at the table.
- The race finished in 14 rounds and 220 seconds. The human side won: its Rouleur broke away and crossed the line on square 74. Buddy's Rouleur was on 64 and both Sprinteurs on 52, so only one rider crossed.
- There were no interventions, pauses or rejected moves. After every round, each figurine was on its lane point (within 0.3 units) and the commit spots were clear, so the table and the rules engine never disagreed.
- The human decks reshuffled in rounds 4, 7, 10 and 13, and Buddy reshuffled 8 times.
- Buddy's four actions per round took 4.8 to 6.9 seconds, the moves took 6.9 to 9.6 seconds and a whole round took 12.6 to 16.4 seconds.
- The history file gained 14 round records and a finish record.
- Afterwards the table was put back and checked: 15 cards face down in each rider deck, 30 in each exhaustion deck, the host at White, and no outlines, buttons or globals left. The four red and green rider decks have new GUIDs, because a rebuilt deck gets one.

That race led to two fixes, each with a test first. The table check now accepts a rebuilt deck on its spot. Typing `start` after a finish now says the race is over and to load the table again.

**Two failed attempts at the local-model race, 10 and 11 November.** Both had a 27B model already loaded in LM Studio on the 24 GB card, with about 23 GB in use once Tabletop Simulator was running.
- First attempt: Buddy's start-up check tried to load Ollama's model as well, timed out after 60 seconds and then loaded a small model in LM Studio. Tabletop Simulator slowed to about 11 seconds per call and stopped responding. It had to be ended and restarted.
- Second attempt: Buddy loaded nothing, but sent the loaded 27B model one sample turn. The card went to 100% load with about 1 GB free, and Tabletop Simulator stopped responding for several seconds. It recovered once the 27B model was unloaded.

Nothing was saved either time, and neither race got past the start. These led to the stop-gap in the [quick start](quick-start.md#prerequisites) and to the [resource awareness](resource-awareness.md) design.

**Full live race against the local model.** Run on 11 November with `node test/live/fr-race.mjs --live --local`, with no other model loaded and about 14.5 GB of graphics memory free.
- Buddy chose Ollama's `qwen3:4b-instruct-2507-q4_K_M` and joined the table 9.7 seconds after starting, which includes loading the model.
- The race finished in 13 rounds and 199 seconds. The human side won with its Sprinteur on square 74. Buddy's Rouleur was on 71, the human Rouleur on 70 and Buddy's Sprinteur on 68. Again only one rider crossed.
- After the first call, each of the model's card choices took 113 to 200 milliseconds, with a median of 153. There were no invalid replies, pauses or rejected moves.
- Buddy's four actions per round took 4.7 to 6.0 seconds, the moves took 6.5 to 9.9 seconds and a whole round took 12 to 16 seconds.
- The human side reshuffled 10 times and Buddy 8 times. The table and the rules engine never disagreed.
- The game stayed fast throughout: 351 calls, the slowest taking 569 milliseconds.
- Afterwards the model was unloaded and the table put back and checked, with the host at White.

One bug showed up: typing `stop` straight after the finish lost the last round and the finish record from the history file, because Buddy only wrote them on its next poll. That race's history had 12 of 13 rounds and no finish. It's fixed, with a test: on `stop`, Buddy now takes one last look at the table first.

**Resource awareness.** Built after those attempts and covered by automated tests with fakes (see [resource awareness](resource-awareness.md#what-was-built)). Buddy's real measurement was run once on the development PC, with Tabletop Simulator closed and a 27B model loaded: it read the RTX 4090 in about a tenth of a second and reported 24 GB with about 6 GB free. Not yet checked with the game running: the start-up line on a real table, whether 3 GB is the right reserve, whether the slow-table pause fires when it should and only then, and Buddy unloading a model it loaded.

**Benchmark.** An offline benchmark now measures card choices over whole simulated races (see the [benchmark](model-benchmark.md)). It showed the rules-based Buddy loses 88% of races to a player that always plays its biggest card, that the 4B model beats the rules-based Buddy in 69% of 200 races, and that the 27B thinking model returns almost no valid replies with Buddy's current reply limit.

**Desktop assistant player.** Built and covered by automated tests only: the local port and its token checks, the question page, the tool helper against a scripted client, and a whole simulated Flamme Rouge race played through each route by a scripted stand-in. No real assistant has been connected. See [desktop assistants](desktop-assistants.md#what-was-built) for what a live run still has to show.

**First race played by a person, 11 November.** The developer sat at Blue and raced the rules-based Buddy (`--baseline`), which took Brown. This is a personal playtest, not an independent one.
- The race finished in 14 rounds and the developer won. Their Sprinteur crossed the line to square 77 with three 9s in the last four rounds. Their Rouleur and Buddy's Rouleur both ended on 69, and Buddy's Sprinteur on 55.
- The on-screen buttons worked when clicked: the race was started and the riders confirmed from them.
- Buddy wasn't running when the race was started. The table accepted start and ready anyway, because Buddy's helper was still loaded from an earlier check, and then nothing placed Buddy's riders. Starting Buddy afterwards made it join the race in progress and carry on correctly. The table shouldn't offer its buttons when Buddy isn't connected.
- The developer's report: neck and neck until the end, then they shot ahead. The history shows why. Buddy's Rouleur led for most of the race and took an exhaustion card in 11 of 14 rounds, so it ran out of good cards. Buddy's Sprinteur played a 2 in each of the last five rounds, holding its 9s for a final stretch it never reached.

**Signal Run on-screen text.** On 11 November the em dashes were taken out of Signal Run's table text ("Signal Run: start a new match", "Human N, Buddy N | Deck ...", "LAST / none"), with tests that no table text contains one. The rebuilt save's SHA-256 is `bc62cf10c60854c77534a6c40d6764e07a2afda891a12f42433e89cf43356717`. It differs from the live-tested saves above only in that text.

**Not checked by a person yet.**
- How the riders sit in the turns, by eye. The numbers match.
- Whether Buddy's hand looks hidden from the player's seat.
- Several riders crossing the line in one live round, and recovery from a problem during a live reveal. Both are covered by automated tests only.

## Outstanding gates

- Ask independent testers whether they would play again.
- Select the accepted release revision after the independent playtest. Repeat affected checks if the package changes.
- Review distribution terms. Do not tag a pilot or make it public until its gates pass.
