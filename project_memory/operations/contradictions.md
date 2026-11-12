# Contradictions

> Maintained page. When Project Memory, the docs and the code disagree, and the agent that noticed cannot
> settle it in the same change (out of scope, or unclear which side is right), it is recorded here so it
> is resolved rather than lost. AtlasMind lists the open entries in `index/import-freshness.md`, at
> start-up, and in its own chat context. Never record secrets here.

One line per contradiction, newest first, in this shape:

```
- [ ] YYYY-MM-DD — what disagrees — `path/a` says X; `path/b` says Y — why it was not settled — found by (tool)
- [x] YYYY-MM-DD — what disagreed — settled: which side was right, and what changed
```

Tick the box and move the line to Resolved once it is settled.

## Open

- [ ] 2026-11-12 — two Imperial class card summaries — `tts/imperial-assault/campaign/cards.lua` says Oppression and Prey Upon Doubt give the defender +1 dodge; the cards (The User's crops, TTS Buddycardsagenda-Subversive-Tactics) give +1 evade, and the class card effects in `tactics/` follow the cards — `campaign/` is the ia-campaign session's — found by Claude Code (ia-tactics)

- [ ] Aftermath's terminals: `tts/imperial-assault/missions/aftermath.lua` gives them one black defence die, but the Core Campaign Guide (page 4) prints a defence of 1 with the block icon, a fixed 1 block and no die (seen while drafting Target of Opportunity, whose door prints the same way). Not settled here, because fr-table-agent owns Aftermath. Check page 4 and fix the mission and its test if the guide reads that way. (2026-11-12)
- [ ] Temptation: the guide doesn't say whether a token Diala claims counts as discarded. `missions/temptation.lua` reads it as "the Empire wins when the pool is empty", with the stricter reading in a comment. Needs a ruling. (2026-11-12)

## Resolved

- [x] 2026-11-12 — who a mission's door lock stops, the state check and Self-Destruct, attacking objects — settled: all three were already in `tactics/` from commit 35b8d34; `player/match.lua` predates it. `s.allow[id]={imperial=false}` locks to one side, `{figures=...}` and `{carrier=...}` to named figures or a token carrier; `T.check` accepts the end-of-round Self-Destruct pause; `T.addObject` makes terminals and doors targets of ordinary attacks with the surge step, fixed `block` and `blockBeside`. Pinned by `test/ia-tactics-mission-support.lua`; the agent and player sessions can drop their copies.

- [x] 2026-11-12 — what disagreed: `tts/imperial-assault/missions/core-campaign.lua` said every agenda mission, once bought, sits among the active side missions; the Impounded and Wanted agenda cards say to play them as forced missions — settled: the cards are right; the comment is corrected and the campaign layer plays them as forced missions (ia-campaign, Claude Code)
