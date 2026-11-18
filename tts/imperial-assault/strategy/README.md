# The Imperial Assault strategy layer

Written 17 November 2026 for [the strategy design](../../../docs/strategy.md). Pure Lua 5.2 with no Tabletop Simulator calls, tested offline in Fengari through `src/run-lua.js`. This folder holds the Imperial Assault side of the strategy layer; the game-agnostic core is `tts/strategy/`.

Load order (`files.json`): `strategy/roles.lua`, `strategy/situation.lua`, `strategy/rebel-plan.lua`, then `strategy/reads.lua`, after the tactics (`dice`, `units`, `map`, `sight`, `rules`), `player/eval.lua`, `player/view.lua` and the shared core (`tts/strategy/files.json`, which includes the opponent model).

## Files

| File | What it holds |
| --- | --- |
| `roles.lua` | `IARoles`: role profiles derived from the rules data (phase S2, design section 2). |
| `situation.lua` | `IASituation`: the IA adapter for `StrategyCore`, the situation and objective graph each side reads from its own view (phase S3, design sections 1.2 and 4), and the floor's intent term `IASituation.steer` (S4). |
| `rebel-plan.lua` | `IARebelPlan`: one planner per side, fed only that side's view, and the team copy each Rebel seat gets (phase S4, design section 3). |
| `reads.lua` | `IAReads`: the IA half of the opponent model, reads of what the other side is going for from the public board only (phase S6, design section 5). |

Tests: `test/ia-roles.lua`, `test/ia-situation.lua`, `test/ia-rebel-plan.lua`, `test/ia-reads.lua`; the separation tests for plans and opponent models are in `test/ia-separation.lua`.

## Role profiles

`IARoles.profile(piece, state)` takes a figure (or its id) and a tactics state and returns a plain table:

- **Axes**, for `now` and `fresh`: `durability`, `damage` (`near`, `mid`, `far`), `object`, `tests` (with `testOdds`), `reach`, `support`, `control`, `burst`.
  - `durability` is health over what one reference attack does to the figure, priced by `IAEval`.
  - `damage` is `IAEval`'s expected damage at 1, 3 and 5 spaces against a black and a white defence die, averaged. Melee counts near only.
  - `object` is the best of those against a door with 5 block and no defence dice, so every starting Core hero scores 0.
  - `tests` comes from the attribute dice, counting every face, with the two-success tests (tech) weighted most.
  - `control` is read from the surges the attack can really roll as well as the abilities; `support` and the rest of `burst` come from the ability and card tables at the top of the file.
- **`now` and `fresh`.** `now` drops exhausted and depleted cards, effects whose strain cost the hero can no longer pay, and healthy-only abilities once wounded. `fresh` is the start of next round: exhausted cards readied, strain recovered, depleted cards still spent.
- **`roles`** (best first, up to four): tank, striker-melee, striker-ranged, sniper, support, controller, runner, breaker, screen, hunter. They are the top axes against the rest of the same side in that state, so the same figure can be the tank in one party and the striker in another. A group's figures count by the square root of their number for damage and durability when ranked.
- **`surges`**: the surge effects the figure has, by the job they matter to (`breaker` values `pierce`, `controller` values `stun`, `cleave`, `blast`, `bleed`).
- **`unknown`**: ids of abilities (`implemented=false`), class cards and items that have no rules or no model here. They add nothing to any axis.
- **`lost`** and **`spent`**: what the wounded side removed and what is exhausted, depleted or out of strain.

Cards come from `piece.cards` as the tactics keep them; items from `piece.items`, a list of `campaign/cards.lua` ids. A weapon item replaces the hero's weapon.

`IARoles.side(state, side)` does a whole side in one pass; `IARoles.table` gives it as a sorted list. Results are cached by the figure's own numbers, so asking again is cheap. The modelling constants (what Command or Sentinel is worth to support, for example) are `IARoles.CARDS`, `IARoles.ITEMS` and `IARoles.ABILITIES`; they are only ever compared with the rest of the same side.

## Situation and objective graphs

`IASituation.adapter(side, settings)` is the adapter `StrategyCore` plans with, for one side. Its full contract is the header of `situation.lua`.

- **Views.** The Rebels' adapter reads `IAView.rebel(...)`, the redacted copy. The Empire's reads `IASituation.imperialView(match)`: the Imperial view (`IAView.of`, with `hidden`) plus copies of the board, the mission's endings (the hidden ones marked) and its rules. Neither reads the live state or the tracker. Each side's IAEval work is done in its own memo (`plan-rebel`, `plan-imperial`) and the caller's memo is put back.
- **Pieces** are groups: a hero, an ally group or an Imperial group, with `acts` (activations a round) and the IARoles profile of its first figure.
- **Objectives** have ids `kind:target`. Kinds: `interact` (a test or an action), `open` (a door opened with an action), `destroy` (an object or door attacked), `take` (a token picked up, or taken from whichever figure carries it), `escape`, `stand`, `hunt` (figures defeated), `hold` (the clock), `wound-all`, `protect` (an Imperial guard on a place the Rebels need) and `all` (a count of other objectives). Each ending the side knows of becomes a goal worth `ending` (100); every other step on its chain is worth `step` (a tenth of that), so progress counts before the ending is in reach.
- **Doors in the way.** Squares are joined into regions with the doors as they stand. An objective in a region the side can't walk to needs the last door on the shortest way, and each door needs the one before. How a door opens is read from the rules: an action if it isn't locked, a test or interaction that opens it (at the door or at a terminal elsewhere), an unlock first (Target of Opportunity's terminal), a carried token (The Spice Job's keycard), or attacks.
- **Enablers.** A door with neutral figures of the side's own units behind it, named by a public rule, frees them when opened: it `enables` every objective they can work on, adding their rate (Target of Opportunity's Saboteurs on the Archive door). Once freed they are pieces. An Imperial guard `enables` the hold on the clock with `protectFactor`.
- **Rates.** Attacks: `IAEval.dealt` over the target's health. Tests: the exact chance of the successes needed from the attribute dice, two tries an activation, less any successes left on the target from a failed test. Actions: one an activation. Travel: walking spaces with every door counted open (doors are steps of their own), less the reach the work needs (4 for a ranged figure), over two moves an activation. Risk: the expected damage from opposing figures that can reach the place in a round, spread over the side's figures, over the piece's health left, times `wound`. A piece that can't work on a step still carries its risk there, so plans leave it in reserve.
- **Chains.** `features.chains[ending]` gives the goal, the steps in order (enablers first), the enablers alone (`with`), whether every step is workable now (`reachable`, with `why` when not) and `assumed` when the graph had to guess (below).
- **Templates.** Per ending: `rush` (the chain alone) and `enable` (with the enablers first); for a hold ending, `hold` and `screen` (hold with guards); `focus` (wound every hero) for the Empire; and jobs from the mission's rules when a side knows no ending it can work on yet.
- **The GM's part.** On the Imperial side only, `features.gm` copies what the Imperial view already holds: reserved groups, unrevealed events, the hand, threat and the open deployment points. S5b builds the timeline from it.
- **Not yet:** `observe` keeps public facts (a fact with a table or an unknown field is refused); the opponent model (S6, below) derives its own facts from public snapshots instead, so nothing calls it yet. `steer` is S4's (below).
- **Another memo:** `IASituation.adapter(side, settings, {memo=name})` builds the graph in a memo of the caller's naming. The opponent model uses it to read the other side's graph in its reader's own memo (`reads-rebel`, `reads-imperial`), never that side's planner's.

Where the public rules don't say how a step is reached, the graph guesses and marks it `assumed` (listed in the plan's `unknown`): a door locked with no way in the rules opens once the mission's other jobs are done (Indebted's cell door), and a named figure not on the board arrives through the mission's jobs (Friends of Old's troopers). Counted endings (A New Threat, Brushfire, Drawn In) count the side's interactions and attackable objects, because the counters move on events the side can't see. These gaps are in `docs/notes/imperial-assault-mission-needs.md`.

**Measured** on 17 November 2026 in Fengari: for Under Siege, the largest Core map (342 cells), a Rebel situation builds in about 0.3 s and an Imperial one in about 0.7 s (worst of three); a whole Rebel plan takes about 0.3 to 0.6 s and an Imperial plan about 0.4 s, against the 2 s budget. Target of Opportunity plans in about 0.3 s: the terminal, then the Cell, with the Archive door and the data core after.

## Team plans and steering (S4)

`IARebelPlan` (`rebel-plan.lua`) runs one planner per side. Its full contract is the file's header.

- **Planners.** `IARebelPlan.new(settings)` is the Rebel planner; `IARebelPlan.planner('imperial')` is the same machine on the Imperial view, whose plan only reaches `view.hidden.plan` until S5. Each keeps its own state, and its `IAEval` work runs in its own memo (`plan-rebel`, `plan-imperial`).
- **When it plans.** `IARebelPlan.update(planner, view)` calls `StrategyCore.decide` when there is no plan yet, when the round changes and when the board's objective-bearing parts change: doors, locks, objects, tokens, figures alive, wounded, freed or carrying, `done`, rules switched on and endings known (`IARebelPlan.signature`). Otherwise the plan stands, so planning is paid between activations, not for every choice.
- **IA weights for the core** (`IARebelPlan.CORE`): `risk` 0.25, `stepTempo` 2 and `partial` 3, over the core's defaults. `stepTempo` counts spare rounds on every step worth something, so a second hero goes ahead to the Cell door rather than waiting in reserve; `partial` counts work done by the clock on a step that can't finish, so the freed Saboteurs work the Archive door although it can't fall in time. Both are core settings, 0 by default.
- **The team copy** (`IARebelPlan.team`): plain data for a seat. Each intent carries its objective's `kind`, `object` (the door, terminal, token or object id), `place` (its squares) and `figures` (for a hunt, or a secret token's possible holders), so the floor can score options without the planner's state.
- **Steering** (`IASituation.steer(intent, option, settings)`), in the floor's own points times the intent's weight: `steerMove` 3 for each walking space nearer a working intent's place (less the reach the work needs: none for a door, whose squares are the ones beside it; 1 for a token; 4 for a ranged attack), `steerWork` 30 for the interaction that works the objective, `steerAttack` 20 for each point of damage expected on its target, and for a screen `steerScreen` 2 for each space beyond 2 from the piece it screens and `steerGuard` 4 for attacking a figure that threatens it. Reserve and unknown tasks get 0, so a missing or stale plan plays as today.
- **Situation fixes made for it:** a rule naming tokens the view doesn't show stands for every secret token (`hidden-N`), each holder as likely as the next, and a dropped one is a place to take it; a step never needs itself (A Simple Task's hangar terminal sits beside the door it opens); the hero carrying what an escape needs is the only one who can leave with it, and before anyone carries it a piece's way out is measured by the token and the team copy gives the exit no place to steer to (the core can't tell the piece that takes the token from one waiting at the exit; A Simple Task fell from 28 to 11 of 40 while Fenn was sent to wait there).

## Reads of the other side (S6)

`IAReads` (`reads.lua`) is the Imperial Assault half of the shared opponent model (`StrategyOpponent`, `tts/strategy/opponent.lua`). Its full contract is the file's header. Built on 18 November 2026, offline; nothing plans with it yet.

- **Only public views.** `IAReads.publicView(match)` is the public view of an offline match: `IAView.rebel` with nobody's own heroes, team plan, secret or legal list, secret face-down tokens by their neutral names. A Rebel seat's own view is stripped to the same public part. An Imperial view holds the games master's secrets, so it is refused: the Empire's model reads the public view, as anyone at the table could.
- **What they are going for.** The other side's objective graph is built by `IASituation` from the public view, in the reader's own memo, and rebuilt only when the board's objective-bearing parts change (`IARebelPlan.signature`). Each of their figures is put on the objective it scores best on: the spaces it has walked towards it over the last `window` (4) snapshots, plus `nearBonus` (3) if it stands within `near` (2) spaces. Ties go to the nearer objective. `goingFor` lists the objectives with a score, best first, with weights sharing 1, the figures on each (nearest first), what it frees and enables, and its target (for a protect, the objective it guards; for wound every hero or a hunt, the hero they close on). `top` is the first, `runner` its nearest figure.
- **Position reads** for each of their figures: `low` (a third of its health or less left), `wounded`, `strained` (a hero within 1 of its endurance), `isolated` (no figure of another of their groups within 3 squares), `acted` (its group has used its activations this round), and for a low hero `rest`, the chance it rests (0.5, moved by the `rests` tendency). `objectiveFirst` is the chance they go for their objectives before a fight (0.5, moved by `objective`).
- **Facts for the tendencies**, about the other side only, each `{kind, side, round, figure}`: `progress` (a step of theirs moved on: an interaction they made, damage to an object or door on their graph, a door of theirs opened, a token taken), `fight` (no progress, and the reader's figures were hit), and at the round's end `rest` or `press` (a hero that was low recovered strain or damage, or didn't) and `apart` or `together` (each of their figures). The tendencies are `objective`, `rests` and `splits` (`src/tendencies.js`).
- **The hook** for S5 and S7: `IAReads.forPlanner(planner, publicView)`, called beside `IARebelPlan.update`, keeps one model on the planner (`planner.opponent`) and returns the reads; `StrategyOpponent.bias(planner.opponent, id)` weights the reader's own counter-objective, and `StrategyOpponent.tendencies(planner.opponent, digest)` takes the digest Node loads for that side.

Checked by the table of hand-made positions in `test/ia-reads.lua`: in Target of Opportunity, heroes moving on the Cell are going for the Saboteurs (the Cell door, which frees both and helps with the Archive door), a hero walking to the terminal is the runner for the Tech test, heroes at the Archive door are on the door before the core, heroes who haven't moved and stand near nothing give no read, Stormtroopers falling back on the terminal are guarding it, and Stormtroopers closing on a lone hero are hunting her; in Aftermath, heroes through the Atrium door are going for the terminal there. **Measured** on 18 November 2026 in Fengari: a first read of Target of Opportunity about 0.3 s (the graph), a read after a move about 6 ms.
