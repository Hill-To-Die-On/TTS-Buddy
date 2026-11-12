# Imperial Assault players

Buddy's Imperial player, a scripted Rebel player to test it against, and an offline games master that plays a whole mission through the tactics rules. Pure Lua 5.2 with no Tabletop Simulator calls, like the tactics. Load order is in `files.json`: after the tactics (`../tactics/files.json`) and the mission tracker (`../missions/mission.lua`) with the missions themselves.

| File | What it holds |
|---|---|
| `eval.lua` | `IAEval`: exact attack odds from the dice (every face of every die, surges spent as well as they can be), spaces and walking distances, line of sight from squares a figure might move to (cached for each decision), and the surge and reroll steps both players share |
| `view.lua` | `IAView`: what each side may know |
| `imperial.lua` | `IAImperial`: Buddy's rules-based Imperial player, its named weights, and the lettered questions for bigger choices |
| `rebel.lua` | `IARebelBot`: the scripted Rebel player, for tests and benchmarks only |
| `match.lua` | `IAMatch`: a mission played to its end, both players choosing, the tracker deciding what fires |

Tests: `test/ia-player.lua` (marker `Imperial Assault player tests passed`, about 45 seconds). Benchmark: `test/bench/ia-bench.mjs` (outside `npm test`).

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

## The scripted Rebel player

It goes for the objective: it attacks the objects the mission names, and opens the door in front of them. It kills the figures blocking that door or guarding a terminal. It weighs the Imperial figures' expected attacks where it stands, rests when strained or badly hurt, strains to reach an objective, and uses Charge. With three heroes it gives the extra activation token to the healthiest hero that didn't hold it. It is not a strong player and is not meant for the table.

## The offline games master (`IAMatch`)

`IAMatch.new{mission=, heroes=, seed=, settings=, rebelSettings=, ask=, check=}` sets the mission up. The initial groups go where the mission map shows them, and each hero goes on the free square nearest the entrance. `IAMatch.play(m)` plays to the end. After every choice it reports doors opened, objects destroyed and every hero wounded to the tracker, and it carries out what fires: deploys (asking the Empire where), tougher terminals, a resealed and locked door, a new deployment point, and the mission's choices. It also runs the status phase's deploy-and-reinforce step, and with three heroes it passes the second activation token on at the end of each round (Rules Reference, Status Phase step 4). `check=true` checks the state after every choice.

Where it differs from the table for now. Each item is recorded in `project_memory/operations/contradictions.md` for the tactics session:

- **Attacking objects isn't in the tactics rules yet.** So each attackable terminal is an Imperial object figure on its square: unit `object=true`, health and defence from the mission rule, never activating. The full attack rules reach it, including Blast, Cleave and Self-Destruct, as the guide says they reach objects. But no figure may stop on a terminal, and a hero passing over one pays 1 more. The mission's extra block next to an Imperial figure is set on the object before every choice.
- **The door lock.** The mission's doors-locked rule isn't passed to the state, because there it would lock the heroes out as well. It is applied to Imperial choices instead.
- **A resealed door** stands as an object on the free doorway square that most heroes can walk to. Destroying it opens the door.
- **The state check and Self-Destruct.** `IATactics.check` refuses the end-of-round pause for Self-Destruct, which the rules themselves create. The match accepts exactly that case.
- **Not modelled:** class cards, items, the three-hero Heroic reward cards, and command and agenda cards.

## Benchmark

`node test/bench/ia-bench.mjs --run` plays every mission with a grid (Aftermath so far) on fixed seeds. It uses 4 workers by default, because the PC is shared. Options are in the file's header: `--games`, `--first-seed`, `--settings name=value,...`, `--rebel-settings`, `--heroes`, `--activations`, `--check`. The results are in [the Imperial Assault plan's progress](../../../docs/imperial-assault.md#progress).
