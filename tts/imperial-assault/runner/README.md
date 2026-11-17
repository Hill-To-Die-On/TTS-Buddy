# Imperial Assault mission runner

One mission runner for the live table (`agent/play.lua`) and the offline match (`player/match.lua`). It carries out a mission written in Buddy's mission format (`../missions/FORMAT.md`) on the tactics state (`../tactics`): the setup, every standing rule, every effect, and every fact the tracker (`IAMission`) listens for. Pure Lua 5.2 with no Tabletop Simulator calls.

The runner owns the rules and produces **presentation events**; the table renders them and the offline match ignores them. Players only ever answer the runner's **decisions** or pick from its **legal choices**.

## Files

Load after the map loader, the tactics, the tracker and the missions, in this order (also in `files.json`):

| File | What it holds |
|---|---|
| `runner.lua` | `IARunner`: setup, decisions, legal choices, acting, reading the tactics log into facts and events, the status phase, the result |
| `rules.lua` | Every rule kind (`IARunner.RULES`): what it does to the tactics state, the choices it forbids or adds, and its hooks |
| `effects.lua` | Every effect (`IARunner.EFFECTS`), and `IARunner.targets`, which reads who an effect names |

Tests: `test/ia-runner.test.js` (in `npm test`) reads `FORMAT.md` and runs `test/ia-runner.lua`, which fails on any rule kind, effect, deploy destination or fact that the format defines, or a Core mission uses, and the runner does not handle; it also sets up every Core mission. `test/ia-runner-missions.lua` plays every Core mission to an ending of its own (a long development run, not in `npm test`: see [Playing every mission](#playing-every-mission)).

## API

```lua
local r = IARunner.new{mission=IAMissions['the-source'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=7,
  threatLevel=3, heroCards={fenn={...}}, imperialCards={...}, attachments={...}, open={'stormtrooper', 'probeDroid'}}
while not r.over do
  local d = IARunner.decision(r)
  if d then IARunner.decide(r, answerFor(d))                 -- a decision comes first
  else IARunner.act(r, pick(IARunner.legal(r), IARunner.chooser(r))) end
  for _,ev in ipairs(IARunner.drain(r)) do render(ev) end    -- the table draws these; the offline match drops them
end
local result = IARunner.result(r)                            -- as IACampaign.applyResult takes it
```

| Call | Returns |
|---|---|
| `IARunner.new(opts)` | A runner, set up. `opts`: `mission` (required), `heroes` (hero unit ids), `activations`, `threatLevel`, `seed` or `random` (`random(n)` gives 1 to n), `heroCards`, `imperialCards`, `attachments`, `partyRewards=false` (no Legendary or Heroic), `open` (the Empire's open groups; left out, each is an `openGroup` decision), `allowMissing=true` (play without a hero the mission requires; refused otherwise). |
| `IARunner.decision(r)` | The decision waiting, or nil. `{by='rebel'\|'imperial', kind=, ask=}`. |
| `IARunner.decide(r, answer)` | `true`, or `false` and why. The answer to the decision: see the table below. |
| `IARunner.legal(r)` | The legal choices now (empty while a decision waits or once the mission is over): the tactics' choices (`IATactics.legal`) less those the mission's rules forbid, plus the mission's own actions (`mission=` set: a door opened with a test, interacting with a figure). |
| `IARunner.chooser(r)` | Whose choice it is: the decision's side, else `IATactics.chooser`. |
| `IARunner.act(r, choice)` | `true`, or `false` and why. Makes a choice from `IARunner.legal` (matched by its `key`), then reads what happened, reports the facts and carries out what fires. |
| `IARunner.fact(r, fact)` | A fact the table can't read for itself, reported by the host (`{on='destroyed', object=}`, `{on='doorOpened', door=}`, or any fact the tracker knows). |
| `IARunner.drain(r)` | The presentation events since the last drain, in order. |
| `IARunner.result(r)` | `{mission, winner, ending, round, effects, counters, facts, heroes, over}`: the campaign effects of the ending and the mission's rewards. |
| `IARunner.hand(r)` | The Empire's hand: `{card=, unit=}` for each group with no figure on the map and each open group not yet deployed. |
| `IARunner.activePoints(r)` | The deployment points open to the Empire now. |

The runner is shaped like the old offline match, so the players' views read it unchanged: `r.s` (the tactics state), `r.mission`, `r.tracker`, `r.objects`, `r.activePoints`, `r.lockedToImperial`, `r.lockedToRebel`, `r.reserve`, `r.secret`, `r.hand()`, `r.revealed`, `r.done`, `r.heroes`, `r.over`, `r.winner`, `r.ending`.

### Decisions

| `kind` | `ask` | Answer |
|---|---|---|
| `choose` | `{kind='choose', effect={text=, options={{id=, text=, effects=}...}}}`: a mission choice (through the tracker), a figure an effect names one of, a threat the Empire may spend | `{id=}` |
| `ending` | the same shape: two endings held at once and the tie-breaker picks | `{id=}` |
| `token` | `{kind='token', choices={{id=hero, text=, value=}...}}`: Heroic's second activation token at the start | `{id=}` |
| `openGroup` | `{kind='openGroup', choices={{id=unit, text=, cost=}...}, count=, picked=}`: one of the Empire's open groups (dearest first) | `{id=}` |
| `deployPoint` | `{kind='deployPoint', points={...}, unit=}` | `{point=}` |
| `deployArea` | `{kind='deployArea', squares={'x,y'...}, unit=, area=}` (also `near`, `anywhere`) | `{square=}` |
| `placeHero` | `{kind='placeHero', hero=, squares={...}}` (Rebels; heroes start anywhere or in the interior) | `{square=}` |
| `square` | `{kind='square', squares={...}, text=}`: where a token or figure goes (a neutral figure moved, a token placed, a figure placed in an area) | `{square=}` |
| `threat` | `{kind='threat', points=, hand=, anywhere=, reinforce=false, groups=n, optional=true}`: the status phase's deploy and reinforce, or an optional deployment | `{actions={{kind='reinforce', group=, point= or at=}, {kind='deploy', unit=, card=, point= or at=}}}` |

A decision with only one answer is made by the runner at once. An action in a threat plan the runner can't make (unaffordable, no room, a point not offered) is refused and counted in `r.stats.refused`; the rest go ahead. In the status phase the threat plan comes first, then the mission's end of round (control, then the `endOfRound` fact), as the Rules Reference orders them.

### Presentation events

Each is a table with `kind`:

| `kind` | Fields |
|---|---|
| `placed` | `figure`, `group`, `unit`, `side`, `at` (a position key `'x,y'` or `'x,y:wxh'`), `named` (a mission figure's id), `setup=true` at setup, `reinforced=true` |
| `moved` | `figure`, `to`, `placed=true` (placed, not moved), `pushed=true` |
| `removed` | `figure` or `object`, `why` (`defeated`, `withdrawn`, `escaped`, `destroyed`) |
| `damaged`, `healed`, `wounded`, `condition`, `incapacitated` | `figure`, and `amount`, `damage`, `condition` |
| `doorOpened`, `doorClosed`, `doorRemoved` | `door` |
| `tokenPlaced`, `tokenMoved`, `tokenRemoved` | `token`, `at` or `carrier`, `why` |
| `tokenRevealed`, `tokenFlipped` | `token`, `tokenKind`, `colour`, `side` |
| `sideChanged` | `figure`, `side` |
| `rolled` | `dice`, `roll`, `totals` (a mission roll) |
| `said` | `text`, and `event`, `rule`, `ending` or `instruction=true`: event texts, rules coming into play, endings, instructions |

The tactics log (`r.s.log`) still holds attacks, rolls and the rest for a table that describes them.

## Driving the live table from the runner

What `agent/play.lua` did with `IAPlay`, the table does with `IARunner`; the runner keeps the rules and the table only renders, asks and reports.

1. **Set up.** `local r = IARunner.new{mission=, heroes=, threatLevel=, seed=, heroCards=, imperialCards=, attachments=, open=}` (pass `open` from the campaign record, or let the Empire's seat answer the `openGroup` decisions). Then drain the events: every figure and token on the map comes as `placed` and `tokenPlaced` with `setup=true`, so the table places Buddy's grid pieces, or checks the people's, from them.
2. **Whose turn.** `IARunner.decision(r)` first: if there is one, put `d.ask` to the seat of `d.by` (Black for `'imperial'`, the Rebel seats for `'rebel'`) and answer with `IARunner.decide(r, answer)`; the ask shapes and answers are in the Decisions table. Otherwise `IARunner.chooser(r)` names the side and `IARunner.legal(r)` the choices; send the one picked to `IARunner.act(r, choice)` (matched by `choice.key`).
3. **Render.** After every `new`, `decide`, `act` or `fact`, `IARunner.drain(r)` gives the events in order. Map them to table actions:
   - `placed`, `moved`: put the figure at the position key on the mission grid (`'x,y'` for a small figure, `'x,y:wxh'` for a large one), through the table's grid placement;
   - `removed`: take the figure (or the object, `why='destroyed'`) off;
   - `doorOpened`, `doorClosed`, `doorRemoved`: the door object;
   - `tokenPlaced`, `tokenMoved` (to `at`, or onto its `carrier`), `tokenRemoved`, `tokenRevealed`, `tokenFlipped`: mission tokens;
   - `damaged`, `healed`, `wounded`, `condition`, `incapacitated`, `sideChanged`: the figure's card or base;
   - `rolled`: a mission roll's dice, for the chat;
   - `said`: a line for the chat (event texts as the mission reveals them, rules coming into play, endings, instructions a person carries out).
   Attacks and the other tactics actions are still described from `r.s.log`, as `play.lua` does now (`entryText`).
4. **Report what only people know.** `IARunner.fact(r, {on='destroyed', object=})`, `{on='doorOpened', door=}`, or any fact the tracker knows (`IAMission.FACTS`), for something done by hand on the table.
5. **End.** `r.over`, `r.winner`, `r.ending`; `IARunner.result(r)` goes to `IACampaign.applyResult` unchanged.

What the table gets that it lacked:
- **The Rebels' interactions.** `IARunner.legal` offers every interaction the mission's rules allow: plain `interact` on tokens and doors (a crate, the formula, a dropped keycard), an attribute test as `interact` with `option=` the attribute (a terminal, a door locked to everyone that a test opens), and mission actions with `mission=` set (`'figure'`: interacting with a figure such as the AT-ST or the captured officer; `'doorOpen'`: a locked door a rule lets this figure open; `'doorTest'`: only with a tactics that lacks tests). Label them from `target`, `option` and the rule id in `rule`.
- **The Empire spending threat.** Each status phase is a `threat` decision for Black: `ask.hand` (the cards it may deploy), `ask.points` (active deployment points; `ask.anywhere` for Temptation), and the answer's actions are paid from the threat (`IAImperial.question` builds lettered options for it, as before). Optional deployments are the same decision with `optional=true`. Mission choices that cost threat come as `choose` decisions whose options say so, and the runner offers only those the Empire can pay for. A `spendThreat` block (Last Stand's Vader, Weiss's armour) is paid by the runner whenever an attack on that figure resolves and the threat is there.
- **Everything else the runner does by itself:** setup effects and token deals, mission figures, every rule kind and effect, the status phase's order, and every fact.

Hidden information stays where it was: `r.secret.imperial` (a token dealt in secret under a figure, the open groups taken), `r.hidden` (a face-down token's kind and colour), `r.reserve`, the hand and every `imperial` decision's ask are Black's only. The Rebel view is still built with `IAView.rebel(r.s, r.tracker, opts)` (pass `done=r.done, doneBy=r.doneBy`). `said` events are public by design: they are what the mission reveals.

Load order for `agent-files.json`: the three runner files after the missions and before the agent's own files; each starts `IARunner = IARunner or {}`, so a scoped bundle (each file in its own `do` block) works.

## What the runner does with each part of the format

- **Setup:** initial groups on their squares (a large figure turned or placed nearest), mission figures bound to an initial group's figure (their mission id is their figure id), figures with `start=true` placed, neutral figures as `side='neutral'` groups until they change side (a mission token standing in for a mission figure gives way to it when it does), `heroStarts`, `requiredHeroes` (refused without them), heroes nearest the entrance or placed by the Rebels (`heroes='anywhere'` or `'interior'`), Legendary or Heroic, the class cards, the mission's tokens (face-down ones keep their kind and colour in `r.hidden`), `IAMission.start` (setup effects and token deals: onto spaces, under figures as carried tokens, hidden colours), `threatGain`, open groups and `openExclude`, `optionalDeployment`, then every active rule.
- **Rules:** see `rules.lua`, one section per kind. `allow` goes to `s.allow` as it stands.
- **Effects:** see `effects.lua`. State effects are the tracker's; the runner mirrors those the table shows (doors, tokens, points, rules). Effects inside a `test` or `roll` go through `IAMission.applyEffects`, so their state effects reach the tracker.
- **Facts:** every fact in `IARunner.REPORTS`, from the tactics log or the runner's own rules.

## The tactics' mission hooks

Since ia-tactics' 890c4dd (13 November 2026) the runner uses the tactics' own hooks. Each still has an emulation in the runner, used only with a tactics that lacks the hook:

| Rule | Tactics hook the runner calls | Emulation for an older tactics |
|---|---|---|
| `incapacitate` | `IATactics.addIncapacitation(s, rule)`, `removeIncapacitation(s, id)`; the tactics log `incapacitated` and the runner reports `heroWithdrawn` for a hero | The figure put back at its last point of health; one action (only a move where the rule says) |
| `actsAfter` | `IATactics.addActsAfter(s, rule)`, `removeActsAfter(s, id)` | Its group exhausted each round; an order after each qualifying activation |
| `interact` with a `test` | `IATactics.addTest(s, {id='rule|target', target=, by=, attributes=, successes=, opens=})`, one per door or token the rule names (a hidden colour picks the `byColour` test); the tactics offer the test as `interact` choices with `option=attribute` and log `test` with its `rule` | A mission action (`mission='doorTest'`) that takes the test itself |
| `doorNoBlock` | `s.doorNoBlock[side] = true` | Doors beside the acting figure stand open, quietly |
| `terrain` | `IATactics.setTerrain(s, 'x,y', kind)` | The runner's own copy of the built map |
| `immune` | `f.immune = true` | Conditions cleared after each choice |
| `spendThreat` block | `IATactics.addBonus(s, {id, target=, block=})` | (none needed) |
| neutral figures | groups with `side='neutral'`, `IATactics.setSide` | Tokens until they change side |
| doors the mission changes | `IATactics.openDoor`, `closeDoor` (logged, so the runner reports `doorOpened`, `doorClosed`) | The door state set directly |

A test with a `modifier` (Incoming) stays the runner's own: the tactics' tests have no modifier.

When an interrupt the mission gives defeats the last ready figure of the side whose turn it is, the runner passes the turn as the tactics would (or ends the round when nobody is ready); `IATactics.nextTurn`, if the tactics export it, is used instead.

## Reading the format where it is loose

- An `interact` rule's test with `modifier` adds it to the successes while a hostile figure is within 2 spaces of the tester (Incoming). `byColour` picks the test by the target's colour. A figure tests with the attribute it rolls best.
- A face-down token is turned up when a figure passes an interaction with it. It shows its kind when every face-down token of the mission shares it (Friends of Old's mission tokens), and hides it when they differ (The Spice Job's decoys and keycard). A mission token the grid already holds as a point takes the mission's kind, colour and side.
- Repeating an interaction: a terminal that opens a door may be used again (the door may shut again); a tested, revealed, destroyed, unlocked or taken objective once; a plain interaction (each hero's own items) once for each figure.
- `interact` may carry `takes=true` (the token leaves the map) or `takes='carry'` (the figure carries it), `destroys=true`, `unlocks`, `effects` (done once the interaction is, with `'self'` for the figure) and `options` (the interacting side picks one). A carry rule's token is taken only once a test on it has passed, and its `keepIf` is read as it is taken: where it doesn't hold, the token is discarded.
- `interact` with a figure as its target (Brushfire's AT-ST, Chain of Command's Weiss) is a mission action next to that figure; a carried token handed over is reported as `tokenDelivered`.
- `spendThreat` whose `for` names an event leaves it to that event; otherwise `block` (or `+n block` in its `for`) and `recovers n damage` are read.
- Phrases in an effect's target, figure or who: `attacker`, `that hero`, `active-hero`, `the chosen ...`, `revealed-trooper`, `each X` (a unit by name), `hero carrying an X`, `one/an/any ... figure` (the side picks), and `within n spaces of the door / the chosen ...`. An effect whose target names nobody on the map does nothing; a phrase the runner can't read is counted in `r.stats.unresolved`.

## Playing every mission

`test/ia-runner-missions.lua [missions] [seeds]` plays each Core mission with Buddy's players on both sides, the state checked after every choice, and stops a game at 3,000 choices as a stall. For a side that hasn't won, it plays again against an opponent who only ends its activations (Rebels told the hidden events' objectives with `IAMatch` `hints=true`; the Empire with `destroy=20`), so it checks that each ending can be reached through the rules. Four processes take about an hour and a half for 3 seeds.

Last full run (3 seeds, 14 November 2026, tip 41e1561, and A Simple Task again after 6dc5466):
- **Both endings reached (20 of 30):** Aftermath, A New Threat, A Simple Task, Brushfire, Chain of Command, Drawn In, Fly Solo, Friends of Old, Generous Donations (scored), High Moon, Imperial Hospitality, Impounded, Incoming, Indebted, Loose Cannon, Luxury Cruise, Means of Production, Sorry About the Mess, The Spice Job, Viper's Den.
- **The Empire's win not reached:** Breaking Point and Under Siege. The Rebels hold out to the round limit even when passive: the Imperial player doesn't pursue its own objectives well enough (Breaking Point's caches behind locked doors, Under Siege's capture sites).
- **The Rebels' win not reached:** Desperate Hour and Last Stand (three heroes with no items don't defeat Weiss twice, or Vader, in time); Captured (the heroes recover their items, hack the red terminal and teleport into the Trash Compactor, but don't reach the yellow terminals within the choice limit); Homecoming, Target of Opportunity, The Source and Wanted (the Rebels get most of the way before the round limit); Temptation (Diala fails Inner Strength).
- **Stalls with both sides playing:** Captured and Sorry About the Mess have no round limit, and without hints the Rebels never find their objective.

As far as these runs show, the gaps are the players', not the runner's: no rule kind, effect or fact these missions use goes unhandled. `instruction` effects (8 across the Core missions, such as Friends of Old's Imperial reveal from round 4) are said for a person to carry out, by design.
