# Buddy's mission format (Imperial Assault)

A mission is one Lua table in `IAMissions`, one file per mission. It holds what Buddy needs to run the mission as games master: the setup, the rules that hold all mission, the events, the endings and the rewards. Everything is in our own words: numbers, ids and short summaries, never the book's wording.

`mission.lua` (`IAMission`) checks a mission and tracks it during play. The tracker keeps the mission's own state (counters, flags, tokens, doors, deployment points, rules switched on or off), applies the effects that change that state, and hands every effect back for Buddy to carry out on the table. Tests: `test/ia-mission-format.lua` (every part of the format, on a made-up mission) and `test/ia-missions.lua` (Aftermath).

The format was extended on 12 November 2026 for all 30 Core missions; `docs/notes/imperial-assault-mission-needs.md` lists what each one needs.

## Fields

| Field | What it holds |
|---|---|
| `id`, `name`, `campaign`, `kind` | Names. |
| `trust`, `sure`, `source` | `drafted` until checked in a played game; how sure, and where the facts come from. |
| `map` | `grid` (the id in `IAMap.maps`), `placement` (the id in `IAMapPlacement`), `areas` (named rooms, as the grid names them), `objects` (terminals, doors, crates: `{id=, kind=, at=, colour=, open=, locked=}`), `points` (`{id=, kind='entrance'\|'deployment', colour=, at=, active=false}` for one that starts closed). |
| `setup` | `threat`, `round`, `threatLevel`, `heroes` (the point the heroes start nearest, or `'interior'`/`'anywhere'`), `initial` and `reserved` (unit ids), `open` (how many open groups), `positions` (starting squares of each initial group: `{stormtrooper={'2,4', '3,5', '1,6'}}`, or for two groups of one unit `{stormtrooper={{...}, {...}}}`; `IAMission.positionGroups` reads either). Optional: `threatGain` (an amount added at setup, usually `{threatLevel=2}` for side missions), `optionalDeployment`, `openExclude` (traits the open groups may not have), `requiredHeroes`, `allies` (`{allowed=false}` or `{barred={...}}`), `heroStarts` (a named hero who starts apart from the party: `{jyn='1,7'}`), `effects` (effects carried out at setup, such as a reserved group deployed or a walker changing side: `IAMission.start` applies them), `deal` (tokens dealt at setup: `{tokens={...}, spaces={...}}` over marked spaces, `{tokens={...}, under={groups...}, by='imperial', secret=true}` under figures, or `{tokens={...}, colours={...}}` for hidden colours; `random=true` shuffles them, `IAMission.start` deals them). |
| `counters`, `flags` | Named numbers and true/false values the mission keeps, with their starting values. Counters may start at an amount, or be `{start=, max=, min=}` to hold them in a range (claims never past twelve). |
| `tokens` | Mission tokens: `{id=, kind=, colour=, side='neutral'\|'imperial'\|'rebel', facedown=true, at=}`. |
| `figures` | Mission figures with their own identity: `{id=, name=, unit=, side='imperial'\|'rebel'\|'neutral', mods={health=, speed=, ...}, text=}`. Mods are amounts. A figure with no Deployment card has `stats={health=, speed=, defence=}` instead of a unit. `at` is its starting square, checked against the grid; `start=true` puts it on the map at setup (a Rebel ally the mission provides, a captive). |
| `rules` | Rules that hold all mission: `{id=, text=, kind=, active=false, ...}`. A rule with a `kind` (below) is checked for its fields; one without is text for Buddy. |
| `events` | `{id=, text=, when=condition, effects={...}, repeating=true, limit=n}`. An event fires once, the first time its condition holds, unless it is `repeating` (at most `limit` times). |
| `endings` | `{id=, winner='rebel'\|'imperial', text=, when=condition, effects={...}}`. There must be one for each side, unless the mission is `scored` (its endings may have `winner='none'`). `hidden=true` marks an ending the players only learn of from an event (Last Stand's "Darth Vader is defeated" arrives with End of the Line): the table keeps it to the games master, it cannot happen until a `revealEnding` effect reveals it (its condition then reads the whole mission, as Desperate Hour's second defeat of Weiss does), and the checker wants some effect to reveal it. |
| `rewards` | Effects given whichever side wins (the "additional rewards"). |
| `tieBreak` | Who chooses when two endings hold at once (default `'imperial'`). |
| `story` | `intro`, `rebelWin`, `imperialWin`: a sentence or two each, in our own words. |

## Amounts

Anywhere a number goes (`amount`, `health`, `value`, `by`, mods, `total`, `atLeast`): a number; `{threatLevel=k, plus=c}`, k times this play's threat level plus c; `{heroes=k, plus=c}`, k for each hero in play (`IAMission.new(mission, {heroes=n})`, four unless told); `{activations=k}`, k for each activation token a hero has (two in a two-hero party, otherwise one; `opts.activations` overrides); `{rolled='damage'}`, what the enclosing roll shows, worked out once Buddy has rolled (`IAMission.amount(tracker, v, {rolled={damage=3}})`); `{fact='successes'}`, a field of the fact that fired the event; or `{counter=name, per=n, times=k, of=total}`, k for every whole n in the counter (or in `total` minus the counter, for "for every three left unclaimed"). `IAMission.amount(tracker, v)` works one out.

## Facts and conditions

Buddy reports facts from the table with `IAMission.notify(tracker, fact)`, every fact carrying its `round`. The facts, and the fields a condition may match on:

| Fact | Fields |
|---|---|
| `startOfRound`, `endOfRound` | the round |
| `doorOpened`, `doorClosed` | `door`, `by` |
| `destroyed` | `object`, `kind`, `by` |
| `heroesWounded`, `heroesWithdrawn` | every hero is wounded, or withdrawn |
| `heroWounded`, `heroWithdrawn` | `hero` |
| `defeated`, `escaped` | `figure`, `group`, `unit`, `side`, `named` (a mission figure's id) |
| `interacted` | `target`, `kind`, `colour`, `figure`, `hero`, `side`, `attribute`, `result` (`'pass'`/`'fail'`), `successes` |
| `tested` | `figure`, `hero`, `attribute`, `result`, `target`, `successes` |
| `tokenRevealed`, `tokenTaken`, `tokenDropped`, `tokenDelivered` | `token`, `colour`, `kind`, `figure`, `side`, `to` |
| `entered` | `area`, `point`, `figure`, `side`, `named`, `hero` |
| `deployed` | `group`, `named`, `side` |
| `damaged` | `figure`, `named`, `amount`, `target` |
| `secured` | `target`, `kind`, `colour`, `side` (an objective controlled or secured, as the mission's control rule says) |
| `activationStarted`, `activationEnded` | `figure`, `group`, `side`, `hero`, `named` |
| `allDefeated` | `side` (no figure of that side is left on the map) |
| `doorAttacked` | `door`, `figure`, `side`, `damage` (an attack on a door has resolved) |
| `heroesAt` | `target`, `kind`, `colour` (every hero is on or next to it: departing) |

Door facts also keep the tracker's door state: `doorOpened`, `doorClosed`, and `destroyed` naming a door, which counts as opened (Rules Reference). A condition on a door opening that should also fire when the door is destroyed lists both facts in `any`.

A condition is `{on=fact, ...}` with any of:
- `match={field=value}` (a value or a list of values); `door=`, `object=` as short forms;
- `round=n`, `rounds={...}`, `fromRound=n`, `toRound=n`;
- `count=n`: the n-th matching fact (two Rebel Troopers escaped);
- `total=amount`: the matching facts' `amount`s reach the total (Vader suffers twice the threat level in all);
- `all=kind`: every object or token of that kind has been destroyed (or secured);
- `sameRoundAs=condition`: at the end of the round in which that other condition held;
- `if=predicate`: and the mission's state says so.

Or `{state=predicate}`: whenever the state comes to say so (checked after every fact and every effect). Or `{any={condition, ...}}`.

## Predicates

`{fired=id}`, `{notFired=id}` (an event, or an ending once it has happened), `{flag=name}`, `{notFlag=name}`, `{counter=name, atLeast=, atMost=, equals=}`, `{roundAtMost=n}`, `{roundAtLeast=n}` (the round of the fact being handled), `{tokenSide=id, side=}`, `{tokenRevealed=id}`, `{doorOpen=id}`, and `{all={...}}`, `{any={...}}`, `{['not']=...}`. `IAMission.holds(tracker, predicate, fact)` checks one.

`{figures={...}, atLeast=, atMost=, equals=}` counts figures on the table (at least one if no bound is given). It reads the tactics state, so Buddy gives it to the tracker with `IAMission.attach(tracker, state, grid)` (or `IAMission.new(mission, {table=, grid=})`); without it the predicate never holds. Its fields: `side`, `area` (a grid area), `figure` (an id or a list), `self=true` (the fact's figure), `healthy=true` (not wounded), and `near={target=, spaces=}` within that many spaces counted as the engine counts them, where `target` is a figure, an object of the tactics state, a token, object or point by id, `'self'` (the fact's figure) or `'target'` (the fact's target). In the tactics state a hero's figure id is the hero's unit id and a mission figure's is its mission id. `IAMission.countFigures(tracker, q, fact)` gives the number.

## Effects

Every effect may carry `if=predicate`: it applies only if the state says so when it fires (rewards that depend on how early or how the mission went). Each effect is handed back to Buddy; those marked *state* also change the tracker's state.

- *State:* `setCounter` (`counter`, `value`), `addCounter` (`counter`, `by`), `setFlag` (`flag`, `value`), `revealToken` (`token`), `flipTokens` (`to`, and `colour` or `side` to pick which), `removeToken`, `placeToken` (`token`, `at`), `activatePoint`, `deactivatePoint` (`point`), `openDoor`, `closeDoor` (`door`, `locked`, `restore`), `openAllDoors`, `closeAllDoors` (`locked`, `restore`: a destroyed door stays gone unless `restore=true` puts it back), `lockDoor` (`door`, `to`), `unlockDoor`, `removeDoor`, `setHealth`, `attackable` (`target`, `health`, `defence`), `enableRule`, `disableRule` (`rule`), `trigger` (`event`: resolve that event now, unless it has fired), `endMission` (`ending`), `revealEnding` (`ending`: a hidden ending becomes known and live).
- *Table:* `deploy` (`group` from the reserved list, or `figure` a mission figure; `to={point=}`, `{points={...}, choice=}`, `{area=}`, `{entrance=true}`, `{anywhere=true}`, `{near=id}` or `{near={fact='door'}}` (the door in the fact that fired the event; with `within=n` for up to n spaces from it, and `interior=true` for interior spaces only), and `each=true` with `points` for one figure at each point; `focused`, `exhausted`, `damage`, `again=true` for a group deployed a second time), `optionalDeployment` (`at`), `threat` (`amount`; negative for threat the Imperial player spends), `stopThreatGain`, `damage` (`amount`, `target`, `within`, `of`), `heal` (`amount`, `target`, `within`), `condition` (`condition`, `target`), `interrupt` (`actions`, `figure`), `move`, `place` (`to`: `{nextTo=}`, `{near=}` or `{area=}`; `figure` or `what` a token), `replaceToken` (`token`, `with`), `switchSide` (`to`, `figure` or `group`, `controller`), `modify` (`figure`, `mods`), `roll` (`dice`, `effects`), `test` (`attributes`, `successes`, `who`, `pass`, `fail`), `choose` (below), `instruction` (`text`: a one-off for Buddy), `secure` (`target` objectives, `near` a figure, `side`: each objective next to that figure is secured at once, reported as `secured`). `openDoor` may name `door={near=id}`: a door next to that figure or token, the side that chooses picking if there are several. An effect inside a `roll` may carry `targetIs='figure'`: it applies only if that figure is the one the roll was aimed at.
- *Rewards and campaign:* `missionCard` (`card`), `forcedMission` (`mission`), `credits` (`perHero` or `amount`), `influence` (`amount`), `xp` (`each` for every player, `heroes` for each hero, `imperial` for the Imperial player), `rewardCard` (`card`, `hero` or `to`), `ally` (`ally`), `villain` (`villain`), `winCampaign` (`side`).

A `choose` effect (`by` a side, `options` of `{id=, text=, effects=}`, `once=true` if each option may be picked only once over the mission) comes back in the result's `choices` as `{ref=, by=, options=}`, listing the options still open. Buddy, or the side that chooses, answers with `IAMission.choose(tracker, ref, optionId)`, which applies the option's effects and returns the same shape as `notify`.

## Rule kinds

`attackable` (`target`, `health`, `by`, `defence`, `block` fixed block and no dice, `blockNextTo`, `defencePer={side=, die=}` a die for each adjacent figure of that side), `locked` (`to`, `doors`, `except` a figure or `{carrier=token}`), `interact` (`target`, `by`, `test={attributes, successes, modifier}` where `modifier` is added to the successes while a hostile figure is within 2 spaces of the tester and `byColour={[colour]=test}` picks the test by the target's colour, `actions`, `carrying` only the token's carrier, `opens` a door or `{[terminal]=door}`, `unlocks` a door (unlocked, not opened), `destroys=true` (a pass destroys the target, reported as `destroyed`), `reveal=true` (the token is turned face up), `takes=true` (a pass takes the token off the map) or `takes='carry'` (the figure carries it), both reported as `tokenTaken`, `unless` a predicate, `effects` carried out once the interaction is done (they may name `'self'`, the interacting figure), `options` of `{id=, text=, effects=}`: once the interaction is done, the interacting side picks one), `carry` (`tokens`, `by`, `dropOnDefeat`, `penalty`, `keepIf` a predicate), `escape` (`via`, `by`, `carrying`, `if`), `massiveIndoors` (`figure`, `area`: a Massive figure allowed into interior spaces), `incapacitate` (`who`, `actions`), `control` (`target`, `side`, `how`), `ally` (`figure`, `cost`), `modify` (`figure`, `mods`, `abilities`), `actsAfter` (`figure`, `after`), `immune` (`figure`), `spendThreat` (`cost`, `for`), `doorNoBlock` (`side`), `terrain` (`tokens`, `as`), `restrict` (`figure`, `area`), `deployAnywhere` (`side`), `firstActivation` (`side`), `threatCap`. A rule may start switched off (`active=false`) and be switched on by an event. A rule with `allow` passes it to the tactics state (`s.allow`): for each door or token, `true`, `false`, a side table (`{imperial=false}`: locked to that side), `{figures={han=true}}` (only those figures, by their tactics ids), or `{carrier=token}` (only whoever carries it). `modify` may carry `bonus={target=, surge=, damage=, accuracy=, pierce=, side=, attacker=}`, an attack bonus against one target in the fields `IATactics.addBonus` takes, with `unless` naming a flag or state that suspends it. `defencePer`, `allow` and `bonus` are passed to the tactics engine as they stand. The checker checks `carrying`, `opens`, `unless`, `keepIf`, `if`, `defencePer`, `block`, `except` and `allow`.

## Starting a mission

`IAMission.start(tracker, {random=})` deals the setup's tokens (shuffled when `random=true`, with `random(n)` returning 1 to n) and carries out `setup.effects`, returning `{effects=, dealt={[token]=square, figure or colour}}`. Call it once, after `IAMission.new` and before the first fact.

## Effects inside a test or a roll

`IAMission.applyEffects(tracker, effects, where, fact, ctx)` applies the state effects nested in an effect the table carries out (a `test`'s `pass` or `fail`, a `roll`'s `effects`), with `ctx.rolled` for `{rolled=}` amounts, and returns the shape of `notify` with `effects=` the effects that applied. The mission runner (`../runner`) calls it.

## What `notify` returns

`{events={{id=, text=, effects=}...}, choices={...}, ending=, tie=, revealed=}`. `revealed` lists the hidden endings revealed by this fact, each `{id=, winner=, text=}`, for the table to announce; `IAMission.endings(tracker)` lists every ending the players know of so far. `ending` is `{id=, winner=, text=, effects=, rewards=}` with the effects and rewards whose `if` held. When two endings hold at once, `tie={by=, endings={...}}` comes back instead and the tie-breaker picks with `IAMission.endWith(tracker, id)`. After the end, `notify` returns nothing more.

## Checking

`IAMission.validate(mission, units, grid)` refuses:
- unknown facts, fact fields, predicates, effects and rule kinds;
- effects missing a field, amounts that are not amounts;
- references to counters, flags, tokens, doors, points, rules, events, endings or mission figures that the mission does not have;
- a deploy of a group that is not reserved (or already deployed by another effect, without `again`);
- a choice with fewer than two options;
- a mission without an ending for each side (unless `scored`);
- a hidden ending no effect reveals, or a `revealEnding` of an ending that is not hidden;
- a rule an event switches on (`enableRule`) that starts on: it is the games master's until then, so it needs `active=false` (unless an event also switches it off);
- unknown unit ids, starting squares that don't match the group's size, and em dashes in any text.

`units` is `IATactics.UNITS`. Units the Core missions deploy that the tactics session has not added yet are listed in `IAMission.PENDING_UNITS` and accepted until they arrive (`IAMission.unitIds(units)` shows which are still pending).

Given the grid too, it also checks that every terminal, crate, door, token and point is where the grid has it, that a token stands on a square a figure can enter unless it, or the grid's point there, has `onTerrain=true` (Indebted's green cannon on its emplacement), that every starting square is one a figure can stand on, and that every deploy names a deployment point or area the grid has. `IAMission.squaresFor(mission, to, grid)` lists the squares a deploy's destination allows.

## Campaigns

A campaign's structure is its own table in `IACampaigns` (`core-campaign.lua`): `stages` (the campaign log in order, each with its `kind`, `threatLevel` and `itemTiers`), `missions` keyed by id (`name`, `kind` of introduction, story, finale, side or forced, `page` in the guide, and for side missions the `deck`), and for each story mission `next = {rebel=, imperial=}`. An outcome can be a list of `{mission=, when=}` tried in order, and `forced = {imperial='captured'}` names a forced mission played straight after. `campaign.lua` (`IACampaign`) checks a campaign, gives the mission that follows an outcome (`IACampaign.next`) and lists every path through the story (`IACampaign.storyPaths`). Tests: `test/ia-campaign.lua`.

## What the tracker does and does not do

It does not move figures or change the tactics state. Buddy, as games master, carries the effects out with `IATactics.deploy` and the rest, works out control, departure and the like from the table, and reports the facts back. Choices are made by the side the mission names.
