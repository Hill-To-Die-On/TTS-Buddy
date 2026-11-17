# The Imperial Assault strategy layer

Written 17 November 2026 for [the strategy design](../../../docs/strategy.md). Pure Lua 5.2 with no Tabletop Simulator calls, tested offline in Fengari through `src/run-lua.js`. This folder holds the Imperial Assault side of the strategy layer; the game-agnostic core is `tts/strategy/`.

Load order (`files.json`): `strategy/roles.lua`, after the tactics (`dice`, `units`, `map`, `sight`, `rules`) and `player/eval.lua`.

## Files

| File | What it holds |
| --- | --- |
| `roles.lua` | `IARoles`: role profiles derived from the rules data (phase S2, design section 2). |

Tests: `test/ia-roles.lua`.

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
