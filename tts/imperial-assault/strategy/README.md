# The Imperial Assault strategy layer

Written 17 November 2026 for [the strategy design](../../../docs/strategy.md). Pure Lua 5.2 with no Tabletop Simulator calls, tested offline in Fengari through `src/run-lua.js`. This folder holds the Imperial Assault side of the strategy layer; the game-agnostic core is `tts/strategy/`.

Load order (`files.json`): `strategy/roles.lua`, `strategy/situation.lua`, `strategy/rebel-plan.lua`, then `strategy/imperial-plan.lua`, after the tactics (`dice`, `units`, `map`, `sight`, `rules`), `player/eval.lua`, `player/view.lua` and the shared core (`tts/strategy/files.json`).

## Files

| File | What it holds |
| --- | --- |
| `roles.lua` | `IARoles`: role profiles derived from the rules data (phase S2, design section 2). |
| `situation.lua` | `IASituation`: the IA adapter for `StrategyCore`, the situation and objective graph each side reads from its own view (phase S3, design sections 1.2 and 4), and the floor's intent term `IASituation.steer` (S4). |
| `rebel-plan.lua` | `IARebelPlan`: one planner per side, fed only that side's view, and the team copy each Rebel seat gets (phase S4, design section 3). |
| `imperial-plan.lua` | `IAImperialPlan`: the Empire's planner, its templates (the clock, the race against the Rebels, the runner hunted) and the plan copy `IAImperial` steers by (phase S5). |

Tests: `test/ia-roles.lua`, `test/ia-situation.lua`, `test/ia-rebel-plan.lua`, `test/ia-imperial-plan.lua` (run from `test/ia-rebel-plan.lua`); the separation tests for plans are in `test/ia-separation.lua`.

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
- **Not yet:** `observe` keeps public facts (a fact with a table or an unknown field is refused) for S6. `steer` is S4's (below).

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

## The Imperial plan (S5)

`IAImperialPlan` (`imperial-plan.lua`) is the Empire's planner. Its full contract is the file's header. It is the same machine as the Rebels' (`IARebelPlan.update` and `IARebelPlan.team` over `StrategyCore`), on an adapter that wraps `IASituation.adapter('imperial')`, so it reads only `IASituation.imperialView(match)`. `IAMatch.new{imperialPlan=true}` turns it on; it is off by default.

- **The clock** is a piece of its own, and the only one that works the hold, at a rate that runs it out at the round limit. Before S5 every Imperial group worked the hold at the clock's rate, so six idle groups held six times faster. Now what makes the hold surer is what slows the Rebels: guards on their next steps (`protectFactor` 1.25 each) and the runner hunted (`runnerFactor` 1.5).
- **The race.** `IAImperialPlan.rebelFinish` runs the core on the Rebels' situation as the Empire sees it. That situation is kept as `ctx.rebel`, built from the Imperial view, planned with the Rebels' own weights, with its IAEval work in the Imperial planner's memo. The hold's deadline is when the Rebels would finish, so its chance is the Rebels' finish less the round limit. Every other Imperial step must be done by then too. Endings that are only a hold (Breaking Point, Under Siege) don't count: there the clock is the Rebels' threat.
- **The runner** (`IAImperialPlan.runner`) is a Rebel figure carrying a mission token. Failing that, with nothing left to take, it is the figure nearest the way out. Failing that, it is the one with the fewest rounds to finish a step the Rebels can work now. It becomes `hunt:runner` (worth `runner`, 0.2 of an ending) and the plan copy's `focus`.
- **Templates added:** `hunt:<goal>` for a hold or every-hero-wounded goal (the runner first, with the guards). The base ones stay: hold, screen, focus and the Empire's own endings.
- **The Empire's own objectives,** read in `situation.lua`: a `control` rule's targets are stand jobs for the Empire (Under Siege's capture sites), so a counted ending counts them. A site the Empire has secured is done: `imperialView` lists them as `secured` (public facts), because by the rules each counts once.
- **Core weights** (`IAImperialPlan.CORE`): `risk` 0.1, `stepTempo` 2, `partial` 0. With the Rebels' `partial` 3, a hold that ran out just after the round limit scored about three times one that ran out before it.
- **The plan copy** (`IAImperialPlan.team`) is `IARebelPlan.team` less the clock's intent, plus `focus` (the runner) and `focusWhy`. A guard on the Rebels' way out is marked `block`. It reaches `view.hidden.plan`: `IAView.of` uses the planner's own `team`.
- **Steering** (`player/imperial.lua`): each group's intent adds `IASituation.steer`'s terms to its position values, attacks and interactions. The position term is in the quick score too, so the squares nearest the plan's place get the close look. Two option fields are set only by the Imperial floor: `hold` (ending on a stand or block intent's very square, `steerHold` 12) and `chase` (each space nearer the figure a hunt names, `steerChase` 1). Every attack on the focus adds `IASituation.focus`'s term, `steerFocus` 8 a point of damage, whatever the attacker's task. With no plan in the view every term is 0.
- **Measured** on 18 November 2026 (tables in [the strategy design, as built in S5](../../../docs/strategy.md)): no significant gain against the plan Rebels in Aftermath, A Simple Task and Target of Opportunity, so it stays off by default. Against three scripted heroes it reaches the Empire's own endings: Breaking Point 10 of 20 and Under Siege 18 of 20, where the floor Empire wins none. Planning takes 0.2 to 0.4 s a decision (median), 1.1 s at worst.
