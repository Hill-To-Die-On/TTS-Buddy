# Buddy's mission format (Imperial Assault)

A mission is one Lua table in `IAMissions`, one file per mission. It holds what Buddy needs to run the mission as games master: the setup, the rules that hold all mission, the events, the endings and the rewards. Everything is in our own words: numbers, ids and short summaries, never the book's wording. `mission.lua` (`IAMission`) checks a mission and tracks its events during play. Tests: `test/ia-missions.lua`.

## Fields

| Field | What it holds |
|---|---|
| `id`, `name`, `campaign`, `kind` | Names. |
| `trust`, `sure`, `source` | `drafted` until checked in a played game; how sure, and where the facts come from. |
| `map` | `placement` (the id in `IAMapPlacement`), `grid` (the id in `IAMap.maps`, or nil while there is none), `areas` (named rooms), `objects` (terminals, doors, crates: `{id=, kind=, marker=}`), `points` (`{id=, kind='entrance'|'deployment', colour=, active=false}` for one that starts closed). |
| `setup` | `threat`, `round`, `threatLevel`, `heroes` (the point the heroes start nearest), `initial` and `reserved` (lists of unit ids from `IATactics.UNITS`), `open` (how many open groups the Imperial player picks). |
| `rules` | Rules that hold all mission: `{id=, text=, ...numbers}`. Example: Rebels may attack a terminal with `health`, `defence` and `blockNextToImperial`. |
| `events` | `{id=, text=, when=condition, effects={...}}`. An event happens once, the first time its condition holds. |
| `endings` | `{id=, winner='rebel'|'imperial', text=, when=condition, effects={...}}`. The first ending whose condition holds ends the mission. There must be one for each side. |
| `rewards` | Effects given whichever side wins. |
| `story` | `intro`, `rebelWin`, `imperialWin`: a sentence or two each, in our own words. |

## Conditions

Each condition names a fact Buddy reports from the table (`IAMission.notify`), every fact carrying its `round`:

- `{on='doorOpened', door=id}`
- `{on='destroyed', object=id}`, or `{on='destroyed', all=kind}` once every object of that kind is destroyed
- `{on='endOfRound', round=n}` (any round when `round` is left out), or `{on='endOfRound', sameRoundAs=condition}` at the end of the round in which that other condition held
- `{on='heroesWounded'}` (every hero is wounded)
- `{any={condition, ...}}`

## Effects

`deploy` (`group` from the reserved list, `to={point=, choice='imperial'}` or `to={area=}`, `focused=true`), `setHealth` (`target` kind, `health`), `closeDoor` (`door`, `locked`), `attackable` (`target`, `by`, `health`, `defence`), `activatePoint` (`point`), `choose` (`by` a side, `options` of `{id=, text=, effects=}`), `missionCard` (`card`), `credits` (`perHero`), `influence` (`amount`), `xp` (`each`).

The checker refuses unknown conditions and effects, a deploy of a group that is not reserved (or already deployed by another effect), a choice with fewer than two options, a mission without an ending for each side, unknown unit ids, and em dashes in any text.

## What the tracker does and does not do

`IAMission.notify(tracker, fact)` returns the events that fire and the ending, if any, with their effects. It does not move figures or change the tactics state: Buddy, as games master, carries the effects out with `IATactics.deploy` and the rest, and reports the facts back. Choices (`choose`) are Buddy's to make as the Imperial player.
