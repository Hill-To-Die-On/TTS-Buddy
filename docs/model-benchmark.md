# How well does Buddy play? The Flamme Rouge benchmark

Written 11 November 2026. This page records the first measurements of how well Buddy's players choose their cards in Flamme Rouge, and how to repeat them.

## What it measures

The benchmark plays whole races with no Tabletop Simulator, using the real rules engine and Buddy's real players. Each side sees only what its own seat would see at the table. One side is the player being tested and the other is always the rules-based Buddy.

- Every seed is raced twice with the sides swapped and the same shuffles, so neither side gains from who places first or from the luck of the deck.
- A model only chooses which card to play. Placing riders and choosing which rider to draw for follow the rules-based Buddy, as they do at the table.
- "Ahead by" is how many squares the tested player's best rider finished in front of the other side's best rider, on average.

## Results

Run on the development PC with Tabletop Simulator closed.

| Player tested against the rules-based Buddy | Races | Won | Win rate | 95% interval | Ahead by | Usual / slowest choice | Invalid replies |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Rules-based Buddy | 200 | 100 | 50% | 43 to 57% | 0.0 | | 0 |
| Random legal moves | 200 | 46 | 23% | 18 to 29% | -3.1 | | 0 |
| Always the biggest card | 200 | 176 | 88% | 83 to 92% | +8.4 | | 0 |
| qwen3:4b (2.5 GB), seeds 1 to 50 | 100 | 75 | 75% | 66 to 83% | +5.0 | 86 ms / 2.4 s | 0 |
| qwen3:4b (2.5 GB), seeds 1001 to 1050 | 100 | 63 | 63% | 53 to 72% | +3.4 | 89 ms / 14.3 s | 0 |
| qwen3:4b, both runs together | 200 | 138 | 69% | 62 to 75% | | | 0 |
| qwen3.5-27b (13 GB), capped by time | 4 | 1 | 25% | 5 to 70% | -2.8 | 8.2 s / 30 s | 227 of 236 |

The slowest small-model choice in each run includes loading the model. Races lasted 13 to 15 rounds. A repeat of the biggest-card run with 40 races gave 88% again.

## What the results show

- **The rules-based Buddy is weak.** A player that simply plays its biggest card every time beats it 88% of the time, and even random play wins 23%. Its habit of holding back its 7s and 9s for the final stretch costs it races. That matters twice over: it's the player people get with `--baseline`, and it's the yardstick the models are measured against.
- **The small model plays legally and quickly, and beats the rules-based Buddy.** It won 69% of 200 races with no invalid replies, at under a tenth of a second a choice.
- **But it's worse than always playing the biggest card.** Those two intervals don't overlap. The model played the biggest card on offer 76% of the time, so much of its edge over the rules-based Buddy comes from that.
- **The two small-model runs can't be told apart.** 75% and 63% have overlapping intervals. Changing only the seeds moves the result by about ten points at 100 races, so smaller differences than that mean nothing at this size.
- **The 27B model can't be judged from this.** LM Studio runs it as a "thinking" model. It spent nearly all of the 96 reply tokens Buddy allows on its reasoning and returned nothing usable, so 227 of 236 replies were invalid and the harness played the first legal card for it. The live player would fail the same way with any thinking model.

## What limits the model today

- The prompt's only strategy hint is to keep big cards for the final sprint, which is exactly the rules-based Buddy's weakness.
- The prompt doesn't show what each card would lead to: where the rider would land, whether it would catch a slipstream, or whether it would end up in front and take an exhaustion card. Signal Run's prompt got much better when it gained that kind of preview.
- Buddy allows 96 reply tokens and has no way to turn a model's thinking off outside Ollama, so thinking models return nothing.

## What to do about it

1. Make the rules-based Buddy stronger. It should at least beat "always the biggest card". **Done on 11 November 2026** by tuning two of its settings against the rules engine: it now beats "always the biggest card" in 66% of 1,000 races (63 to 69%), and the old rules-based Buddy in 99%. See [game memory](game-memory.md#what-was-built).
2. Give the model the same look ahead: a short preview beside each lettered option. The preview is built (`FRStrategy.preview`, strategy phase S9, [the planned player](flamme-rouge.md#buddys-strategy-the-planned-player)), but the question doesn't use it yet.
3. Let thinking models answer, by turning thinking off where the provider allows it or by allowing more reply tokens and reading only the final answer.
4. Measure the models again, against the tuned rules-based Buddy and against "always the biggest card".
5. Give Flamme Rouge its own start-up sample turns, and list the models that pass the benchmark as tested for this game.

## Repeating it

The benchmark lives in `test/bench/` and doesn't run as part of `npm test`. A model run refuses to start while Tabletop Simulator is running, because a model working beside the game is what stalled it.

```bash
node test/bench/fr-bench.mjs --run --subject rules --opponent rules --pairs 100
```
```bash
node test/bench/fr-bench.mjs --run --subject random --opponent rules --pairs 100
```
```bash
node test/bench/fr-bench.mjs --run --subject biggest --opponent rules --pairs 100
```
```bash
node test/bench/fr-bench.mjs --run --subject model --provider ollama --model qwen3:4b-instruct-2507-q4_K_M --opponent rules --pairs 50
```

Add `--first-seed 1001` for a different set of seeds, `--max-minutes 30` to cap a slow run, and `--out PATH` to choose where the raw results go. An LM Studio run (`--provider lmstudio --model <name>`) only works with that model already loaded. The benchmark never loads or unloads a model by itself, apart from the first Ollama request loading the model it was asked to use.
