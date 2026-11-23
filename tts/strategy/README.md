# The shared strategy core

The game-agnostic middle layer of [the strategy design](../../docs/strategy.md) (section 1), phase S1. It keeps plans over several turns and hands the game's rules-based player (the floor) an intent per piece. It never returns a move, so every move is still a legal one picked by tested code, and a missing or stale plan just means today's behaviour.

Pure Lua 5.2 with no Tabletop Simulator calls, no game's files and no random numbers: the same situation always gives the same plan. It runs anywhere the Lua runs (Fengari offline and, from S7, in a Node worker per side). Load order is in `files.json`.

| File | What it holds |
|---|---|
| `core.lua` | `StrategyCore`: the adapter contract, situations, plan search, evaluation, re-planning, intents and explanation parts |
| `explain.lua` | `StrategyExplain`: short British English lines from a plan's explanation parts |
| `opponent.lua` | `StrategyOpponent`: the opponent model (phase S6), reads from public views and tendencies from memory, as bounded adjustments |

Tests: `test/strategy-core.lua` (marker `Strategy core tests passed`, a few seconds), on toy games written in the test. It prints the planner's timing on a toy of 6 pieces and 8 objectives, the approximation of Imperial Assault's largest case. `test/strategy-opponent.lua` (marker `Strategy opponent model tests passed`) checks the opponent model on a toy game.

## The adapter

A game supplies one table of calls, each optional (a missing call counts as empty, so a half-built adapter plans less and never errors). The full contract, with every field, is the header of `core.lua`.

| Call | Gives |
|---|---|
| `pieces(view)` | the side's pieces: `{id, name, acts}` (activations a round), plus whatever the adapter's own calls read |
| `objectives(view)` | the objective graph: `{id, name, value, progress, needs, enables, deadline, impossible}`; `enables` lists `{objective, add, factor}` |
| `features(view)` | map and environment, kept on the situation for the adapter's rates |
| `clock(view)` | `{now, deadline}` or `{now, left}` |
| `rate(piece, objective, situation, from)` | progress per activation once there, activations to get there (from where it stands, or from objective `from`), expected loss per round there |
| `templates` | plan shapes (or a function of the situation): `{id, name, goal, with, steps, support}` |
| `cover(piece, task, situation)` | for a support task: the share of its target's risk taken away, and the piece's own risk |
| `steer(intent, option, score)` | the intent's term for one legal option |
| `observe(fact)` | a public fact for the opponent model |
| `explain(plan, situation)` | extra explanation parts (`unknown` lists what isn't counted) |

## What the core does

- **Plan search.** For each template: the steps are the goal and everything it needs, with the template's enablers (`with`) first. The bottleneck first: steps are ranked by how long they would take with their best piece on them, and each takes the free piece with the best rate. Every other piece goes where it adds most. Then single moves and swaps of pieces, the best change each pass, while the score improves (at most `passes` passes).
- **Evaluation.** An event simulation in rounds: pieces work a step once they get there and its needs are done; a step's rate is its pieces' combined rate, multiplied and added to by enablers done earlier in the plan; when a step is done its pieces move on to the next one, paying the adapter's travel from that step. The chance to finish each step is a logistic curve of its margin (rounds left, or its own deadline, minus rounds needed). Score = the sum of value times chance, plus `tempo` times the goal's spare rounds times its chance, minus `risk` times each exposed piece's expected loss a round (less what screens take away) for the rounds until the goal is done. Kills have no term of their own: they count only through the adapter's rates and risks.
- **Re-planning.** `StrategyCore.decide` is called at the start of each round and when a trigger fires. A better plan replaces the current one only when it scores `switchMargin` better (a share of the current score, of at least 1). A broken plan always re-plans: a step missing or impossible, an assigned piece gone, a teammate's stated intent it contradicts, or a trigger marked `breaks=true`. A stated intent (`{kind='intent', piece, task, target}`) fixes that piece's task until freed.
- **Intents** for the floor: `{piece, task, target, weight, because}`, in piece order; none for no plan. `StrategyCore.steer` adds the adapter's term to a floor score.
- **Explanation parts** on every plan (`plan.why`): goal, steps, the current step, who does what and why, the clock and the main risk. `StrategyExplain.lines`, `summary` and `change` word them.

## The weights

`StrategyCore.DEFAULTS`, merged over by `StrategyCore.settings(t)` and checked as `IAImperial.settings` checks its own (an unknown name, or a value that isn't a number from 0 to 1000, means none are used):

| Name | Default | What it is |
|---|---|---|
| `switchMargin` | 0.1 | how much better a plan must score to replace the current one, as a share of the current score (of at least 1) |
| `chanceSlope` | 1.5 | how sharply the chance to finish rises with each spare round (above 0) |
| `chanceShift` | 0.5 | rounds added to the margin first, so a plan that just fits is better than even |
| `tempo` | 0.5 | each spare round on the goal, times its chance |
| `risk` | 1 | each point of expected loss a round a piece is exposed |
| `intent` | 1 | a working intent's weight |
| `supportIntent` | 0.5 | a support intent's weight |
| `horizon` | 20 | rounds simulated at most (whole, at least 1) |
| `passes` | 20 | improvement passes at most (whole) |

## Timing

On 17 November 2026, in Fengari on Joel's PC, the toy of 6 pieces, 8 objectives (with needs and two enablers) and 12 templates planned in about 0.43 s (worst of three 0.47 s), and a re-check of an unchanged position took about 0.47 s, against the design's budget of 2 s. The adapter's `rate` is called once per piece, objective and starting point for each situation, so a costly rate (IA's `IAEval`) is paid 48 times plus the moves between steps, not per evaluation.

## The opponent model (S6)

`StrategyOpponent` (`opponent.lua`) is what one seat may read about the other side, for any game. Its full contract is the file's header. Built on 18 November 2026; since 23 November 2026 both Imperial Assault team plans can plan with it, offline and behind a setting (`IAMatch.new{reads=true}`, [the IA strategy README](../imperial-assault/strategy/README.md#planning-with-the-reads)); the live path is S7's.

- **Reads** of the current position. A game half (Imperial Assault's is `IAReads`, in `tts/imperial-assault/strategy/reads.lua`) turns a seat's view into its public part (`public`), keeps a small snapshot of it (`snapshot`; the last `keep` are in `model.history`), reads it (`read`) and gives the public facts the tendencies learn from (`facts`). A view the game can't read as public, because it holds a seat's secrets, is refused, and nothing is kept.
- **Tendencies** come from the Node side (`src/tendencies.js`, kept by `src/learnings.js`) as a digest: `{schema=1, game, side, tendencies={name={lean, seen, bound}}}`. A model takes only the digest for its own seat's side and its own game, with names its game knows and plain numbers.
- **Bounded.** `StrategyOpponent.adjust(model, name, estimate)` moves an estimate by at most `bound` times its size: the lean is held to -1 to 1, and the bound is the smaller of the digest's and the model's `bound` (0.2), never above `MAX_BOUND` (0.5). A tendency seen fewer than `minSeen` (5) times moves nothing. `StrategyOpponent.move` is the pure rule; `src/tendencies.js` has the same one (`moveEstimate`).
- **For the evaluation:** `StrategyOpponent.weight(model, id)` is the reads' share for an objective the other side is going for, and `bias(model, id)` is a factor from 1 to 1 plus `bound` for the reading side's own objective that counters it.
- **Each model is its own.** `StrategyOpponent.new` copies its settings, and a game half keeps its caches per model, so two seats' models share no table (separation test 7 in `test/ia-separation.lua`).

| Setting | Default | What it is |
|---|---|---|
| `bound` | 0.2 | the most a tendency or a read may move an estimate, as a share of it (at most 0.5) |
| `minSeen` | 5 | observations a tendency needs before it is used (whole) |
| `keep` | 8 | public snapshots kept in the history (whole, at least 1) |
| `facts` | 400 | public facts kept until the Node side takes them (whole) |
