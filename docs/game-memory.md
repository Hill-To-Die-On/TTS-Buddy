# Game memory: rules and learnings kept per game

Written 11 November 2026. This is a design, not yet built. It sets out how Buddy keeps what it knows about each game, so that the next time a game is loaded Buddy starts from everything it worked out before, not from nothing.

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
| Learnings | What Buddy has found out by playing (see below) | Not kept yet |
| Players | Which players have been measured on this game and how they did | The [benchmark](model-benchmark.md), by hand |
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

## Done means (for the first steps)

- A fresh start creates the folder and index, and a second start reads them back.
- A tuned setting is kept only when it beats the old one over a fixed set of simulated races, and Buddy loads it next time.
- Nothing private to the player's seat appears in any stored file, checked by a test.
- The player can see, reset and delete a game's memory.
