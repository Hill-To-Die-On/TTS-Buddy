# Imperial Assault players

Buddy's Imperial player, the Rebel Buddy (Buddy playing one hero beside people), a scripted Rebel player to test them against, and an offline games master that plays a whole mission through the tactics rules. Pure Lua 5.2 with no Tabletop Simulator calls, like the tactics. Load order is in `files.json`: after the tactics (`../tactics/files.json`) and the mission tracker (`../missions/mission.lua`) with the missions themselves.

| File | What it holds |
|---|---|
| `eval.lua` | `IAEval`: exact attack odds from the dice (every face of every die, surges spent as well as they can be), spaces and walking distances, line of sight from squares a figure might move to (cached for each decision), and the surge and reroll steps both players share |
| `view.lua` | `IAView`: what each side may know |
| `imperial.lua` | `IAImperial`: Buddy's rules-based Imperial player, its named weights, and the lettered questions for bigger choices |
| `rebel.lua` | `IARebel`: the Rebel Buddy, a teammate for people; `IARebelBot`: the same play with no teammate manners, the scripted stand-in for tests and benchmarks |
| `match.lua` | `IAMatch`: a mission played to its end, both players choosing, the tracker deciding what fires |

Tests: `test/ia-player.lua` (marker `Imperial Assault player tests passed`, about 90 seconds), `test/ia-rebel.lua` (`Imperial Assault Rebel Buddy tests passed`) and `test/ia-separation.lua` (`Imperial Assault player separation tests passed`). Benchmark: `test/bench/ia-bench.mjs` (outside `npm test`).

## The contract

A player is `choose(state, tracker, view)` and returns one of `view.legal`, which is `IATactics.legal(state)` with the mission's locks applied (`IAMatch.legal`). It reads the board from the tactics state, which is all public, and everything else only from the view:

- `goals`: read from the mission's endings, the same for both sides because both know how a mission is won. `destroy` (Rebels) and `protect` (Empire) are the objects a Rebel ending needs destroyed. `roundLimit` is an Imperial ending at the end of a round, and `woundAll` is an Imperial ending when every hero is wounded.
- `objects`, `points` (active deployment points), `locked` (doors the mission locks to this side), `legal`.
- `hidden`, Imperial only: reserved groups not yet deployed, events not yet revealed, and the deployment cards in hand. These are the games master's secrets and never appear in a Rebel view.
- `secret`, Rebel only: what the Rebels keep to themselves.

The players are given no random function. The rules roll the dice, and the players only see the dice once they are rolled.

## Buddy's Imperial player

It scores every legal choice and takes the best. For a move it ranks every reachable square with a quick score, then looks closely at the best few (`candidates`): line of sight to each hero, and the heroes' sight back. What it plays for:

- **Focus fire.** The value of an attack is its exact expected damage to the hero, with a large bonus for the chance of wounding (`wound`) or withdrawing (`withdraw`) it, and more again for the last unwounded hero when wounding every hero wins (`lastHero`). Nearly wounded heroes are shot first.
- **Sight lines and cover.** Each square counts the heroes' expected attacks on the figure standing there (`exposure`), weighed by what the figure is worth in threat (`worth`), against the attacks it could make from there.
- **Terminals and doors.** It guards terminals under threat, so the mission's extra block applies (`guard`). It stays near the most threatened terminal (`screen`). It stands in a doorway the heroes need while the door is shut, so no hero can open it (`blockDoor`).
- **The clock.** It stays within reach of the heroes for next round (`approach`, `reach`) rather than chasing them out of position.
- **Officer and abilities.** The Officer orders the figure that gains most from moving, when that beats acting itself (`orderGain`). Troopers keep next to Troopers for Squad Training (`squad`). Probe Droids Self-Destruct when the heroes next to them are worth more than the droid. Rerolls take the die furthest below its colour's average. Surges are spent on what the dice as rolled make best: damage when the shot already reaches, accuracy when it would miss, Stun or Focus when the damage is settled.
- **Threat.** In the status phase it spends threat on the best value for threat among reinforcements and redeployments, at the active point nearest the fighting and the terminal under most threat (`reinforceNear`, `holdThreat`).

The weights are `IAImperial.DEFAULTS`, by name, like Horrified's Buddy. `IAImperial.settings(t)` merges stored settings over them and refuses unknown names and values outside 0 to 1000. The settings can be tuned in the benchmark and kept in game memory.

### Bigger choices: lettered questions

`IAImperial.question(s, tracker, view, ask)` builds a question with lettered options from the legal choices, with the rules-based answer as `q.answer`. `IAImperial.answer(q, letter)` returns the option for that letter. A letter that wasn't offered, or none, gives the rules-based option, so a model can never make an illegal choice. The Node side can put the question to a stronger model or a desktop assistant through the existing assistant route. In `IAMatch` the `ask(q, side)` hook gives the letter. Kinds:

| `ask.kind` | Question | Rules-based answer |
|---|---|---|
| `threat` | how to spend threat in the status phase: plans of reinforcements and deployments, holding it, single options | the greedy plan |
| `deployPoint` | which point a group deploys at (Aftermath's E-Web) | nearest the fighting |
| `deployArea` | where in an area a group deploys (Aftermath's Storage Room) | the best five squares |
| `choose` | a mission's choice for the Empire (Aftermath's Lockdown) | weighs each option's effects: tougher terminals by how threatened each is, a resealed door by the heroes it shuts out |
| `stage` | anything else, such as agenda cards and upgrades between missions (`ask.choices`, each with a `value`) | the highest value |

## The Rebel Buddy (`IARebel`)

Buddy playing one hero (or more) beside people, while another Buddy seat runs the Empire. The API is stable for the table agent's Rebel Buddy seat.

**`IARebel.choose(rv, settings)` returns `result, reason`.** `rv` is the redacted Rebel view, `IAView.rebel(state, tracker, opts)`: a copy holding only what the Rebels may know (see "Keeping the two sides apart" below). The player is never handed the live state or the tracker. `opts`:

| Field | Meaning |
|---|---|
| `own` | the heroes this Buddy plays (all Rebel heroes when left out) |
| `partners` | the heroes people play (every other Rebel hero when left out) |
| `declined` | `{[key]=true}`: proposals the person said no to, so they aren't proposed again |
| `mustAct` | at the choice of which hero activates, don't wait for the others |
| `legal` | the legal choices from the live state (copied; `IATactics.legal` of the copy when left out) |
| `revealed` | the events revealed so far, `{id=, text=}` |
| `hidden` | `{[tokenId]=...}`: face-down tokens whose identity is still secret (the runner's `r.hidden`); they go by neutral names in the view, so act on the choice at the same place in your own legal list |

The old call, `IARebel.choose(s, tracker, view, settings)`, still works for now. It builds the redacted view from what it's given and decides from that alone. It goes once the table agent has switched.

`result` is one of three things, and `reason` is always one line in plain words:

- **A choice from the legal list:** its own hero's move, decided by itself.
- **`{type='propose', about='hero', hero=, choice=, text=, reason=}`:** a choice that moves or uses a person's hero. That covers the person's hero's own decisions (if Buddy is ever asked) and abilities used on that hero, such as Gideon's Command. The agent puts `text` to that person as a yes or no. On yes it acts with `result.choice`; on no it asks again with `result.choice.key` in `view.declined`.
- **`{type='wait', hero=, reason=}`:** only at the choice of which hero activates. Buddy has no hero ready, or a person's hero is better placed (it can work on an objective now, or is `yieldBy` spaces nearer one). The agent lets the person go, or asks again with `mustAct=true` when nobody else can.

`IARebel.concerns(s)` says which hero the choice now is about: the activating figure, the attacker, the defender for defence rerolls, or the figure an order or interrupt moves. It returns nil for the Rebels' shared choice of who activates. The agent uses it to route each Rebel choice to the right seat.

**What it plays for.** The scripted player's aims (below), plus teammate manners, each a named weight:
- `shareOut`: the objective a person's hero is nearer counts that many spaces further, so Buddy takes another one.
- `leave`: less for attacking the objective a person's hero is better placed for while that hero may still act this round.
- `cover`: more for hitting an Imperial figure that threatens a person's hero, and more when that hero is hurt.
- `blockPartner`: it avoids squares on a person's hero's shortest walk to its objective.
- `friendlyFire`: Blast damage to a person's hero counts against a surge.
- `heal` and `protect`: healing a person's hero and guarding it. These value abilities that heal or add block to a neighbour; no Core hero ability heals another hero in the tactics yet.

**`IARebel.stage(cards, sv, settings)` handles the stage between missions.** `sv = IAView.stage(campaign, cards, record, {own=, declined=, choices=})`. It holds the campaign's Rebel view (`IACampaign.rebelView`) copied again with only the Rebels' side, and the legal Rebel choices, copied. The old call, `IARebel.stage(cards, {record=, own=, declined=}, choices, settings)`, still works; it copies what it's given the same way.
- Class cards for its own heroes it takes itself, with a reason.
- Buying items spends the shared credits, so it is a proposal (`about='credits'`), for a weapon of its hero's kind first, then armour.
- The next mission (`about='mission'`) and ending the stage (`about='stage'`) are proposals too.

It never reads the Imperial part of a record. `IACampaign.rebelView` already leaves it out.

**Hidden information.** It reads only the redacted Rebel view: never the Empire's reserves, unrevealed events, agenda or class cards in hand. See the next section.

## Keeping the two sides apart

The two players are kept apart by construction, not by good behaviour.
- **The Rebel view is a copy** (`IAView.rebel`). It holds:
  - a copy of the tactics state: the fields the rules use, taken by name, with an empty log; only the map and the unit cards are shared, both public and unchanging;
  - the legal choices, copied;
  - the mission's id, name, the endings the players know of (a `hidden=true` ending only once an event reveals it) and the standing rules switched on now (a rule kept back with `active=false` only once `enableRule` brings it in);
  - the events revealed so far (`opts.revealed`).

  From the tracker it reads only the mission's id, name, known endings and the rules switched on. It never reads the mission's events (revealed or not), the rules kept back, its setup, reserves or history. It takes nothing from the match, so the reserves, the Imperial hand, the Imperial settings and the Imperial secrets never reach it.
- **Secret tokens go by neutral names** (`opts.hidden`, the runner's `r.hidden`). A face-down token whose identity is still secret (The Spice Job's keycard and two decoys under figures) is `hidden-1`, `hidden-2` ... in the view, numbered by where it is now (the figure holding it, or its square), never by id. The names are the same in the state (tokens, token order, what each figure carries), the legal choices and `done`/`doneBy`; a door lock naming a secret token's carrier names none in particular. A caller acting on a choice from `rv.legal` acts on the choice at the same place in its own legal list (`IAMatch` does, and the table should too). Once the runner reveals a token it drops out of `r.hidden` and shows its real id.
- **The stage view is a copy** (`IAView.stage`): the campaign layer's Rebel view with no Imperial part, no side deck, no random state and no influence, and the legal choices.
- **Each player has its own memo.** What `IAEval` works out once and keeps (dice outcomes, attack odds, die averages) is kept in a separate table for each player (`IAEval.use('imperial')` or `'rebel'` as a decision starts). The two never share a table one writes and the other reads. `IAEval.current()` names the memo in use, so a caller that switches memos can put the previous one back. Everything else at module level is a constant.
- **No player draws a random number.** The rules roll the dice from the match's (or the agent's) own stream.
- **The tactics' own geometry cache** (`IATactics.prepared`) is shared by every state, but it holds only the map's steps and sight data for each door state, keyed by state, with nothing from either player.

`test/ia-separation.lua` checks all of this:
- **No shared tables:** no table of the live state or the tracker is reachable from a Rebel view.
- **Trapped secrets:** whole games of Aftermath, Brushfire and Homecoming run with every Imperial secret wrapped in a table that raises on any read, write, length or traversal while the Rebels decide. That covers the mission's events and setup, the reserves, the agenda and class cards in hand, the Imperial settings, the hand, a planted Imperial plan in the state, and the Imperial player's memo.
- **Separate memos, no dice:** the two players' memos share no table, and `math.random` raises during every player decision.
- **What the offline match hands over:** Homecoming's view from `IAMatch.rebelView` holds no hidden ending and no rule kept back, not even its id; in The Spice Job, swapping the keycard and a decoy between their holders leaves the Rebel view and the Rebel Buddy's choice unchanged, and no token id appears in it.
- **Interleaving:** a game played while each player, before every decision of the other, thinks about another game and then forgets everything gives the same choices as one played straight.
- **The stage:** the stage view shares no table with the record, and the Rebel stage choice is made with the record's Imperial part, side deck and random state trapped.

**`IARebelBot`** is the same player in script mode (`view.script`). It plays whatever heroes it is given, never proposes and never waits. It stands in for the person in team benchmarks and plays every hero in the older ones. Its aims: go for the objective, open the doors in the way, kill door blockers and terminal guards, weigh Imperial fire, rest and strain, and take orders and interrupts (Command, Quick Draw, Return Fire) when they pay. With three heroes it gives the extra activation token to the healthiest hero that didn't hold it.

## The offline games master (`IAMatch`)

Since 13 November 2026 the mission itself is the shared runner's (`IARunner`, `../runner`, with its own README): setup, every rule kind and effect, and every fact the tracker hears happen there, exactly as on the live table. `IAMatch` seats the players, puts the runner's decisions to them, and keeps the statistics; the match *is* the runner (`m.s`, `m.tracker`, `m.objects`, `m.activePoints`, `m.reserve`, `m.secret`, `m.hand()`), so the views read it as before.

`IAMatch.new{mission=, heroes=, seed=, settings=, rebelSettings=, rebels=, accept=, ask=, check=, threatLevel=, heroCards=, imperialCards=, attachments=, partyRewards=false, open=, hints=}` sets the mission up through `IARunner.new` and answers the setup's decisions with the players (the Empire's open groups and optional deployment, where heroes start when the mission lets the Rebels place them, Heroic's token). A runner decision goes to its side's question builder: `IAImperial.question` for the Empire, `IARebelBot.question` for the Rebels (squares are offered as choices, nearest a Rebel ending's objective first, else nearest the entrance). An answer the runner refuses is replaced by its first option and counted in `refused`.

`hints=true` is for tests only: the Rebels are told what the mission's hidden events and endings wait for (areas to enter, Imperial figures to defeat, doors to open, for the figures each door lets through). `test/ia-runner-missions.lua` uses it against a passive Empire to check that each Rebel ending can be reached through the rules; the benchmarks never do.

`rebels` splits the heroes between Rebel players: `{{id=, kind='buddy'|'person'|'script', heroes={...}}, ...}`. Each Rebel choice goes to the player of the hero it concerns; the Rebels' allies (non-hero Rebel figures) are the first player's. For who activates next, each player in turn is offered its own heroes, and the Rebel Buddy may wait. A Buddy proposal goes to the person, and the scripted person says yes unless `accept=false`. Left out, one scripted player plays every hero.

`IAMatch.step(m)` answers the runner's decision, or asks whoever must choose and makes the choice through `IARunner.act`. `IAMatch.play(m)` plays to the end; `check=true` checks the state after every choice. `IAMatch.notify(m, fact)` reports a fact as the host would (`IARunner.fact`). The result's `unsupported` lists effects the runner had no handler for and `unresolved:` phrases it couldn't read.

Not modelled yet: items, and command and agenda cards.

### The mission's rules, carried out

The runner carries out every rule kind; its README says how (`../runner/README.md`). What the players see of them is in their views: the rules (the public briefing), which apply now, what has been done (`done`, and `doneBy` for each figure's own interactions), and the tactics' tests (`s.tests`), incapacitations and doors that don't block.

### Every kind of Rebel objective

The Rebel view carries the mission's standing rules (its public briefing) and which apply now, and the Rebel player turns them and the endings into goals:
- **Places to work at:** interact targets (terminals to slice, tokens to take, a door a rule opens, a figure to lead or plant on, a token named by words such as "red open passageway"), carry tokens, control targets and the places every hero must reach (every field a `heroesAt` names must match). A door a rule opens with a test counts as a way through, though it is locked.
- **Objects to destroy:** those a Rebel ending names, and any other a rule lets the Rebels attack (Drawn In's power stations).
- **Choices:** a mission choice falling to the Rebels is weighed by what its options would do now: securing an objective, opening a door, moving.
- **Done when done:** an interaction that opens doors counts again whenever its door is shut again. Other targets drop out once used to effect (`opts.done`), and a hero's own interactions once it has made them (`opts.doneBy`).
- **The way out:** a hero carrying what an escape rule needs has one goal, the way out, and hurries.
- **Figures to hunt** (`hunt`): a figure a Rebel ending names, or everyone for `allDefeated`.
- **Holding out** (`surviveDanger`): when a Rebel ending is the end of a round, Imperial fire counts more.
- **Secret tokens a rule names:** a rule naming tokens the view shows only by neutral names (The Spice Job's keycard and decoys, see "Keeping the two sides apart") means one of them, so every secret token stands for it: a dropped one is a place to work at, and an Imperial figure holding one is a figure to hunt.
- **A door a rule unlocks:** once unlocked and still shut, opening it is a goal for any Rebel figure (Target of Opportunity's Cell door, with the Saboteurs behind it).
- **Only what it can hurt** (`hurtFloor`, `noHarm`): an object a figure's dice can't usefully damage (under `hurtFloor` expected damage, such as a 5-block door for a hero at baseline) counts `noHarm` spaces further away for that figure, so it goes where it can help. The damage estimate counts the mission's attack bonuses (`IAEval.dealt` reads `s.bonuses`), so a freed Saboteur's surge against the Archive door makes the door its objective.
- **The clock** (`hurry`): when the Empire wins at the end of a round, the objectives count more as that round nears, up to `1+hurry` times in the last round: damage to objects, approaching them, opening doors, interactions. Fighting a figure that is neither in the way (in a doorway, beside an objective the figure can hurt, named by a Rebel ending) nor able to wound a hero before it moves again counts that much less while the figure has an objective it can work on.

- **The team plan** (strategy S4, optional): with `IAMatch.new{plan=true}` the match keeps a Rebel planner (`IARebelPlan`, fed only the Rebel view) and each Rebel seat's view carries a copy of its plan as `rv.team`. For its own pieces, the Rebel Buddy adds `IASituation.steer`'s intent terms: nearer the intent's place (also among the squares it looks at closely), working the intent's objective, damage on its target, near the piece it screens. `IARebelBot` ignores it. Off by default; `imperialPlan=true` adds an Imperial planner whose plan reaches `view.hidden.plan` only. See `tts/imperial-assault/strategy/README.md`.

These are named weights like the rest (`interactGoal`, `hunt`, `surviveDanger`, `hurry`, `hurtFloor`, `noHarm`). `IARebelBot` has them too, so the scripted heroes in the benchmarks pursue every objective. `test/ia-rebel-objectives.lua` (outside `npm test`, about 20 seconds a game) plays two Rebel Buddies through the missions whose Rebel win is an objective over fixed seeds and checks the win rates and when the Rebels first work on each objective against floors: `lua test/ia-rebel-objectives.lua [mission|all] [seeds] [first seed]`.

## A whole campaign offline (`IACampaignPlay`)

`player/campaign.lua` plays a Core campaign from Aftermath to a finale entirely in the rules logic. `IACampaignPlay.new{seed=, heroes=, buddy=, imperialClass=, settings=, stepLimit=}` starts the record (`IACampaign.start`), and `IACampaignPlay.play(cp)` runs it. The record is checked (`IACampaign.checkRecord`) after every step, and a step with no legal choice is an error. Each step:
- **The next mission** comes from the campaign's legal choices: side, forced and agenda missions included. The Rebel Buddy proposes and the people agree.
- **The mission** is played by `IAMatch` at the campaign's threat level, with the heroes' class cards and the Empire's. Its real result goes to `IACampaign.applyResult`: winner, facts (`roundsPlayed`, `ending`, the choices made, and Under Siege's `earlyCapture`), crates claimed and the campaign effects.
  - A mission that stalls goes in as an Imperial win, with its own rewards.
  - A scored mission with no winner goes in as a Rebel result.
  - A result the campaign refuses is listed and retried without what it refused.
- **The Rebel upgrade stage:** the Rebel Buddy's hero through `IARebel.stage`, the other heroes by scripted people. Class cards come first, then the best item each hero can use, then done.
- **The Imperial upgrade stage:** `IAImperial.question(..., {kind='stage', choices=})` takes class cards, then agenda cards, then done.

`IACampaignPlay.effectsOf` turns a mission's effects into the campaign's terms:
- a forced mission the mission lists is left to the campaign structure, which already queues it;
- a reward card named by its printed name gets its id, and `to='imperial'` becomes `side='imperial'`.

The three mismatches behind these translations are in Project Memory's contradictions page. `test/ia-campaign-play.lua` plays one campaign with missions cut short; `test/bench/ia-campaign-run.mjs` plays them in full.

## Benchmark

`node test/bench/ia-bench.mjs --run` plays every mission with a grid (all 30 Core missions and the Tutorial) on fixed seeds. It uses 4 workers by default, because the PC is shared. Options are in the file's header: `--games`, `--first-seed`, `--settings name=value,...`, `--rebel-settings`, `--heroes`, `--activations`, `--team buddy|script` (two heroes picked by seed, a scripted person with the Rebel Buddy, or both scripted), `--decline`, `--check`, and `--rebels floor|plan` and `--empire floor|plan` (floor only until the strategy layer exists; `plan` is refused with a message). Besides the Empire's win rate each mission reports the Rebels' win rate, each step of the Rebel objective chain with the mean round it was first reached (`objectives` in the raw results, derived from the mission script's events and Rebel endings, with a small per-mission table in `test/bench/ia-bench.lua` where the chain is finer, as in Target of Opportunity), kills and wounds, stalls, refused answers and time per choice. `node test/bench/ia-scenarios.mjs --run` plays fixed-seed scenarios with pass or fail bars (Target of Opportunity's Cell and data core first) and says which steps were and weren't reached when one fails. The results are in [the Imperial Assault plan's progress](../../../docs/imperial-assault.md#progress).
