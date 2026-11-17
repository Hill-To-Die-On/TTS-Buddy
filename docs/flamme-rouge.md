# Flamme Rouge head-to-head plan

Selected on 10 November 2026 as the next game after Signal Run, and as the first test of Buddy joining an existing Workshop table. The rules engine and tutorial lessons are written and tested. Buddy now plays it on the Workshop table and has finished full live races, including one played by a person (see [progress](#progress), [joining the Workshop table](#joining-the-workshop-table) and [validation](validation.md#flamme-rouge-on-the-workshop-table)).

## First playable race

Run one base-game race on **Avenue Corso Paseo** in a local Tabletop Simulator Singleplayer session. The human and Buddy each control one team with a Rouleur and a Sprinteur. Use the introductory course with the tile faces indicated in the rulebook. The prototype covers that race from setup through the official finish order. Expansions, other courses and online play are outside this milestone. [Publisher's base game](https://en.lautapelit.fi/product/22825/flamme-rouge-eng) · [Official rulebook](https://www.buffalolib.org/sites/default/files/gaming-unplugged/inst/Flamme%20Rouge%20Instructions.pdf)

The local Workshop cache contains **Flamme Rouge [ENG] [RUS]**. Before building against it, open a disposable local table and verify the track tiles, riders and decks are usable. Record the edition and object mapping. Keep the Workshop save, publisher assets and rulebook copies outside Git and any Buddy package. Link to the rules and use original test fixtures. [Workshop entry](https://steamcommunity.com/sharedfiles/filedetails/?id=1203556563)

## What Buddy needs to do

- Identify the selected game and supported table before requesting a model decision or attempting a move. Keep the existing Signal Run save and launcher usable.
- Represent the track as ordered spaces and lanes. Send Buddy the public rider positions, round phase and its own available choices. Keep the human's drawn cards, committed choices and unrevealed deck order out of the model payload and history.
- Allow both sides to choose privately and commit their cards before revealing. The table owns the reveal, movement and lane rules, slipstreaming, exhaustion and finish order. The model chooses among legal options for its own team.
- Preserve safe pause and reconnect behaviour. A stale revision or repeated acknowledgement must never apply a second card choice or resolve a round twice.

## Build and acceptance

1. **Rules first.** Write failing tests for starting placement, independent rider decks, private commitment and reveal, blocked lanes, slipstreaming, exhaustion and multiple riders crossing in the same round. Implement against the fixed introductory course.
2. **Deterministic opponent.** Complete a race through the table controls against a rules-based Buddy. Add paired hidden-state tests and cover a restart or lost response between commitment and reveal.
3. **Local model.** Use the same legal actions with a local model. Complete a human-vs-Buddy race through the visible controls. Record the result, response timings and any interventions. Rerun Signal Run's regression suite.

## Progress

Updated 10 November 2026.

**Rules (step 1).** `tts/flamme-rouge/rules.lua` holds the rules for two teams. `test/flamme-rouge.lua` covers:
- independent rider decks with the base-game values;
- placement behind the start line, one team at a time, right lane first;
- drawing four, keeping one face down and recycling the rest, including reshuffling and short decks;
- paired hidden states, where Buddy's view is identical whatever the human drew, chose or has left in their decks;
- front-to-back movement, riding through others, full squares and the right-lane rule;
- slipstreaming chains and gaps of two, and exhaustion (including an empty lane that doesn't count);
- several riders crossing in one round, and a right-lane tie;
- ascent and descent limits;
- the course layout;
- 20 seeded races that always finish with every card accounted for.

Two rulings the rulebook leaves open:
- A rider with no cards left at all plays an exhaustion card, so the race can continue.
- A pack with any rider on an ascent neither gives nor gets slipstream, whether it's the pack behind the gap or the one in front. This doesn't matter on the flat introductory course.
- A finishing move isn't stopped at the last square of the track. The full distance counts, so a rider who would have gone further across the line still finishes ahead.

**Tutorial lessons.** `tts/flamme-rouge/tutorial.lua` has eight lessons, with practice steps for choosing energy and catching a slipstream. See [tutorial mode](tutorial.md).

**Course.** The rulebook sets Avenue Corso Paseo as tiles `a` to `u` in order, lower-case side up. The tile shapes in the Workshop save give the types: `a` start, `u` finish, `b c d f l m n` straights, and the twelve other letters turns. The Workshop table's tile images confirm the course data:
- 6 squares on the start, finish and straight tiles and 2 on turns, 78 squares in all;
- 5 squares behind the start line;
- the finish line 5 squares before the end;
- every lower-case face is flat.

**Workshop table, from the cached save (read only).** Flamme Rouge [ENG] [RUS], saved with TTS v10.0.2. It has no scripting and no object names or descriptions. It contains:
- a catalogue of the 21 track tiles with A to U labels and both faces side by side, plus all 21 already laid out in the middle on one face;
- eight rider figurines, an R and an S in each of red, blue, green and black;
- eight rider decks of 15 and two exhaustion decks of 30;
- four player boards (locked tokens) and eight locked reference cards beside them;
- a deck of six stage cards plus one laid out.

Nothing is labelled, so the faces, deck owners and card values were worked out from the cached images and checked on the live table. The results are in the [build plan](workshop-attach.md#what-the-cached-save-shows).

**On the Workshop table.** Buddy now attaches to the loaded table, recognises it, and plays its team on the real pieces while marshalling the race. The [build plan](workshop-attach.md) has the design and the protocol, the [quick start](quick-start.md#flamme-rouge-on-the-workshop-table-early-test-build) says how to play, and [validation](validation.md) says what has been checked live.

## Joining the Workshop table

Decided on 10 November 2026: Flamme Rouge runs on its existing Workshop table, not an original one. It's the first test of Buddy joining a Workshop game it didn't come with. The longer-term aim is for Buddy to join any Workshop game as an opponent, a teammate or a games master, and to teach it. So each piece below is built to carry over to other games.

1. **Attach.** With the Workshop table loaded in Singleplayer, Buddy's host connects over the same localhost External Editor API and loads a small agent script into the running game. The mod itself is never edited or saved over. Only the trusted host does this; the model still only ever picks from legal moves.
2. **Survey.** The agent lists the table's objects (type, tint, position, deck contents and images), and Buddy proposes a mapping:
   - which tiles form the track, and in what order;
   - which figure and deck belong to each rider;
   - which piles hold the exhaustion cards.

   For an unlabelled mod like this one, the player confirms or corrects that mapping once, and it's saved locally as a table profile. This is also where the square counts, line positions and tile faces get checked.
3. **Seats and hidden cards.** Buddy takes a seat colour with its own hand zone. The agent reads Buddy's hand and anything face up. It never reads the player's hand or face-down cards until the rules reveal them.
4. **Physical moves.** Buddy draws into its hand, places its chosen card face down, and after the reveal moves riders to the right squares, worked out from the tile positions. The player uses the normal TTS controls, and the agent only reads their choices once they're turned over.
5. **Play, then teach.** First comes a full race against the rules-based Buddy, then one against the local model. After that, a guided first round on the live table, where Buddy explains each phase as it happens, using the lessons in `tts/flamme-rouge/tutorial.lua`.

Questions for the first spike, now answered in the [build plan](workshop-attach.md#open-questions-for-the-spike):
- Can code sent through the External Editor API register the event handlers the agent needs, such as `onExternalMessage`, without a Save & Play, which would reload the table? The fallback is Save & Play, which is how the [M0 spike](m0-evidence.md) installed its handler on a disposable table.
- How reliably can the player's committed card be detected while it's face down, and when is it safe to read its value?
- How well can rider positions be read back if someone nudges a piece by hand?

Imperial Assault Skirmish is a later tactical candidate. Its unit abilities, line of sight and mission rules make it a larger adapter. [Official Skirmish Guide](https://www.fantasyflightgames.com/ffg_content/imperial-assault/support/SWI01_Skirmish%20Guide.pdf)

## Buddy's strategy: the planned player

Built on 17 November 2026 as phase S9 of [the strategy design](strategy.md#14-how-each-game-fits), tested offline only. It is off unless the `plan` setting is on, so the tuned rules-based Buddy still plays by default.

**What it does.** Each round, after the reveal, it makes a plan for both riders: an energy schedule saying which cards each holds back for the run-in and how far out the run-in starts, worked out from the cards actually left in its deck, recycled pile and hand. Three plan shapes are scored: protect the Sprinteur (the Rouleur spends first and the Sprinteur sits in behind it), breakaway (the Rouleur goes clear) and sit in and sprint. Each is scored by its chance that Buddy's best rider crosses first, from short rollouts of the rest of the race. For each card in the hand on offer, the same rollouts give its chance of winning, and the card with the best chance is played. The rules-based Buddy still places and draws, and it still chooses the card when the chances tie, using the plan's run-in.

**What it may know.** Only the validated view Buddy gets at the table, so its own hand and decks and the public race. For the other team, it uses the cards still to come: their decks, plus the exhaustion cards they took, less the cards they revealed. All of that is public. Each rollout shuffles the unknown cards with a generator seeded from Buddy's own reading of the position, so the same position always gives the same choice, and no player draws a random number. A paired test changes the other team's hand, face-down card and deck order and checks that the plan and the advice stay the same.

**The preview.** `FRStrategy.preview(view, rider, card)` gives where a card takes a rider if every other rider stood still, worked out by the rules engine itself: the move after climbs and descents, the landing square and lane, squares lost to full squares, crossing and how far past the line, the slipstream gained, and whether the rider ends with an empty square in front (an exhaustion card). It comes with every card in the advice. The model's lettered question doesn't use it yet.

**Words.** For example: "Plan: protect the Sprinteur (54% to win)." "Rouleur sets the pace until 20 out, holding its 7s." "Sprinteur sits in behind the Rouleur until 12 out, holding its 9s."

**Results, 17 November 2026,** `node test/bench/fr-bench.mjs --run --player plan --opponent tuned --pairs 200`, against the rules-based Buddy with the settings tuned on the development PC (run-in 30 and 34, holding back 7s and 9s), with the same placement and draws for both:

| Seeds | Races won | Seeds won twice (decisive) | Share of decisive seeds (95%) |
| --- | --- | --- | --- |
| 1 to 200 | 332 of 400 (83.0%, 79.0 to 86.4%) | 135 to 3, 62 split | 97.8% (93.8 to 99.3%) |
| 5001 to 5200 (confirmation) | 341 of 400 (85.3%, 81.4 to 88.4%) | 144 to 3, 53 split | 98.0% (94.2 to 99.3%) |

So it beats the tuned player by the tuners' paired method, and it repeats on the confirmation seeds. Against "always the biggest card" (seeds 1 to 100, no confirmation run), it won 126 of 200 races (63.0%, 56.1 to 69.4%) and 39 decisive seeds to 13. That is no better than the tuned rules player's 66% recorded in game memory, on other seeds. Its opponent model expects a rider who holds cards back, so a reckless opponent is the case to improve next.

**Planning time.** A round's plan and both card choices, alone on the development PC in Fengari: 0.37 to 0.69 s on average and 0.39 to 0.75 s at worst in the first round, the longest case, depending on what else the PC was doing (`test/fr-strategy.lua` prints it). Later rounds are shorter. In the benchmark the median was 0.28 to 0.31 s a round and the 95th percentile 0.5 to 0.6 s. The slowest rounds were 1.3 s on the confirmation seeds, and one of 106 s on the main seeds while other sessions held the CPU at 100% (the benchmark runs below normal priority). Out of 2,569 rounds against "always the biggest card", 3 went over 2 s, the slowest 4.6 s, under the same load. A planner starts in about 0.13 s, and its first choice costs no more than later ones. The budget is 2 s, and the planner runs on the Node side, not on the table's frame.

**Turning it on.** Add `"plan": true` to the `settings` of Flamme Rouge's settings part in game memory. The tuner and the settings page don't set it yet (strategy phase S11). Buddy's start-up line then says it is using the planned player. If the planner fails, Buddy plays the rules-based choice.

**Not done or not checked.** It hasn't played on the real table. The track's climbs and descents are handled by the planner and the preview, but protocol version 1 sends no terrain, and the introductory course is flat. Tendencies (how a person tends to play) aren't modelled. The planner's settings (`worlds` 24, `cap` 40, `weight` 100, `schedule` 1, `switchMargin` 0.1) and the templates' `alpha` values were set by hand, not tuned.
