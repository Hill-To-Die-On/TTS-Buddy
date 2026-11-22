# Game memory: rules and learnings kept per game

Written 11 November 2026. The first steps are built (see [what was built](#what-was-built)); learning a new game by itself is not. It sets out how Buddy keeps what it knows about each game, so that the next time a game is loaded Buddy starts from everything it worked out before, not from nothing.

## Why

Today a game only works because someone wrote its pieces by hand: a table description, a rules engine, tutorial lessons and benchmark results. Buddy also forgets each race when it ends. The long-term aim is for Buddy to open a Workshop game it hasn't seen, learn it there, and generate its own rules logic. Whatever it learns, and whatever it gets better at, should be kept and used next time.

## What a game's memory holds

One folder per game, with the same parts whether a person wrote them or Buddy did:

| Part | What it is | Flamme Rouge today |
| --- | --- | --- |
| Identity | Workshop ID, title, and a fingerprint of the table (object count and the GUIDs Buddy relies on) | Workshop ID 1203556563, checked by `hello` |
| Table profile | Which object is which, seats, where the play areas are, card IDs and values | `tts/flamme-rouge/profile.lua` |
| Rules | A short rule sheet in Buddy's own words, and the rules logic that applies them | `tts/flamme-rouge/rules.lua` |
| Rules tests | Positions with known outcomes that the rules logic must pass | `test/flamme-rouge.lua` |
| Lessons | Tutorial steps for teaching a new player | `tts/flamme-rouge/tutorial.lua` |
| Table interaction | The mod's scripts and interface, one part per Workshop ID: a deterministic scan, and a model-written feature map, play flow and checklist ([mod study](mod-study.md)) | `table-1203556563.json`, a scan of a stub script |
| Learnings | What Buddy has found out by playing (see below) | Tuned strategy settings and the game history |
| Players | Which players have been measured on this game and how they did | Written by the [benchmark](model-benchmark.md) |
| Provenance | For every part: who made it, when, from what, and how far it has been checked | Implied by Git history |

## Two places it lives

- **Built-in game packs**, in the repository. Written or reviewed by a person and covered by tests. Signal Run and Flamme Rouge become the first two.
- **Learned memory**, on the player's PC in `%LOCALAPPDATA%\TTS Buddy\games\<game>\`. Written by Buddy as it plays. It never goes into Git and is never shared unless the player chooses to export it.

When both exist, Buddy uses the built-in pack and adds its own learnings on top.

## How far each part is trusted

Rules logic Buddy generates for itself can't be trusted the way a tested, hand-written engine can, because the rules check is what keeps every move fair. So each part carries a trust level, and Buddy behaves differently at each:

1. **Drafted.** Buddy has written it but nothing has checked it. Buddy may use it to suggest moves and to explain, but asks the player to confirm before acting on it, and says it is unsure.
2. **Tested.** It passes its rules tests, and the tests cover each rule on the rule sheet.
3. **Played.** It has run at least one full game on the real table with no disagreement between Buddy and the table, and the player has confirmed the result.
4. **Reviewed.** A person has read and accepted it. Only reviewed parts go into a built-in pack.

A part that disagrees with the table, or that the player corrects, drops back to Drafted until it is fixed and tested again. The correction is kept as a new rules test, so the same mistake can't come back.

## Learnings

Learnings are what Buddy finds out by playing. They must make Buddy play better, not just be remembered.

- **Records.** Every game's public history is kept: moves, results and timings. This already exists in `tts-buddy-history.jsonl`, and moves into the game's folder.
- **Measured settings.** The numbers in Buddy's strategy, such as when the run-in starts or how much to fear an exhaustion card, are kept per game and tuned against the rules engine. A change is only kept if it wins more simulated games than the setting it replaces. For example, the first race played by a person showed Buddy's Sprinteur saving its 9s for a run-in it never reached.
- **Lessons for a model.** Short strategy notes in plain words, given to a model or a desktop assistant with the question. A note is only kept if a benchmark shows it helps.
- **Rules corrections.** Every time a player corrects Buddy, as above.
- **Tested players.** Which local models and assistants have been benchmarked on this game, with their results. This fills the `testedModels` seam that start-up already has.

Learnings never include anything Buddy shouldn't know. Nothing private to the player's seat is stored, only what was public and what Buddy saw of its own cards.

## Learning a new game (later)

This is the order Buddy would follow for a game it has never seen. None of it is built.

1. Recognise that it's an unknown game and say so.
2. Survey the table and propose a profile; the player confirms or corrects it.
3. Read the rules the player points to, write its own rule sheet and draft rules logic with tests. It doesn't copy the rulebook.
4. Play a guided first game with the player checking each step, which moves the rules towards Played.
5. Keep everything, so the next load starts from step 4 or later.

## What the player controls

- See what Buddy knows about a game, and how far each part is trusted.
- Reset a game's learnings, or forget a game entirely.
- Export a game's memory to share it, and import one. An imported part starts at Drafted unless it carries a review.
- Learned memory stays on this PC. The parts sent to a desktop assistant are the same as today: the question, plus any strategy notes for that game.

## First steps

1. Give the memory a fixed folder layout and a small index file, with tests.
2. Treat Signal Run and Flamme Rouge as built-in packs with provenance, without moving their files yet.
3. Move the history into each game's folder.
4. Tune one measured setting for Flamme Rouge against the rules engine, keep it only if it wins more, and load it at start-up.
5. Store benchmark results as tested players, and use them at start-up.

## What was built

Built on 11 November 2026 (`src/game-memory.js`, `src/game-packs.js`, `src/learnings.js`).

**Where it lives.** `%LOCALAPPDATA%\TTS Buddy\games\<game>\`, with an `index.json` listing every part, its source, its trust and what it's based on. `TTS_BUDDY_HOME` moves the whole `TTS Buddy` folder, including the desktop assistant's connection file. A damaged index, or one written by a newer Buddy, is moved aside and a new one started; nothing is deleted.

**Built-in packs.** Signal Run and Flamme Rouge are described as built-in packs (profile, rules, rules tests and lessons, all reviewed), pointing at their existing files.

**History.** Each game's history now goes to `history.jsonl` in its folder. The old `tts-buddy-history.jsonl` is left in place and still read, and Buddy mentions it once at start-up.

**Tuned settings.** The rules-based Flamme Rouge player's numbers are now settings: how far out each rider starts its run-in, which cards it holds back until then, and which rider it places and draws for first. `node test/bench/fr-tune.mjs` tries changes in the rules engine, keeping one only if it wins more often and the lower end of its 95% interval is above 50%. A kept result must win again on separate seeds before it is saved. Buddy loads the saved settings at start-up and says in one line which settings it is using and where they came from. An optional `plan` setting (`true` or `false`, off when missing) turns on [the planned player](flamme-rouge.md#buddys-strategy-the-planned-player), whose run-in comes from the cards left. The tuner leaves it out.

The first real tuning run, on the development PC, moved the Rouleur's run-in from 14 squares out to 30 and the Sprinteur's from 18 to 34. Checked on a third set of 1,000 races:

| Player | Against the old rules-based Buddy | Against "always the biggest card" |
| --- | --- | --- |
| Rules-based Buddy, built-in settings | 50% | 16% |
| Rules-based Buddy, tuned settings | 99% (98 to 99%) | 66% (63 to 69%) |

So the tuned rules-based Buddy now beats the simple strategy that used to beat it. Those settings are saved on the development PC only; another PC starts with the built-in ones until it is tuned.

**Tested players.** A model's benchmark result is saved in the game's memory. A model counts as tested once it has played at least 20 races against the rules-based Buddy, won more than half, and had no more than 2% invalid replies. Start-up tries tested models early.

**Player controls.**
- `memory` in the Buddy window shows what Buddy knows about the game and how far each part is trusted.
- `start-buddy.cmd --reset-learnings <game>` removes tuned settings and tested players.
- `start-buddy.cmd --forget-game <game>` deletes the game's folder, history included.

Both ask you to type yes first and never touch a built-in pack.

**Privacy.** A test plays two whole races that differ only in the player's hidden cards and checks that every stored file comes out the same.

**Table interaction** (added 17 November 2026, [mod study](mod-study.md#what-was-built)). `start-buddy.cmd --study <Workshop ID>` keeps the mod scan and the model-written study as the learned part `table-<id>` (kind `table-interaction`), always drafted, in the game's folder, with the mod's Notebook text kept beside it (colour-private tabs for their colour only); a mod with no game of its own gets `games/workshop-<id>/`. `--study-show <id>` and `--study-forget <id>` view and remove it. A reset of learnings removes it with the other learned parts, and forgetting the game deletes it with the folder. The settings page shows it read-only.

**Tendencies** (added 18 November 2026, [strategy S6](strategy.md#as-built-in-s6-18-november-2026)). What each side's Buddy seats learned about how a play group plays, counted from public moves only, is kept as one learned part per side: `tendencies-rebel` and `tendencies-imperial` (kind `tendencies`, drafted) in Imperial Assault's folder, each holding every play group's counts. A seat opens only its own side's file. `forgetGroupLearnings` in `src/learnings.js` clears one play group's, both sides; a reset of learnings removes them with the other learned parts. Nothing shows or clears them from the window or the settings page yet (S11).

**Still to check live:** that the folder and index are created on a real first start and read back on the next, and that the tuned settings play sensibly on the real table.

## Done means (for the first steps)

- A fresh start creates the folder and index, and a second start reads them back.
- A tuned setting is kept only when it beats the old one over a fixed set of simulated races, and Buddy loads it next time.
- Nothing private to the player's seat appears in any stored file, checked by a test.
- The player can see, reset and delete a game's memory.
