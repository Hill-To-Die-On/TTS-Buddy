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

- [ ] Aftermath's terminals: `tts/imperial-assault/missions/aftermath.lua` gives them one black defence die, but the Core Campaign Guide (page 4) prints a defence of 1 with the block icon, a fixed 1 block and no die (seen while drafting Target of Opportunity, whose door prints the same way). Not settled here, because fr-table-agent owns Aftermath. Check page 4 and fix the mission and its test if the guide reads that way. (2026-11-12)
- [ ] Temptation: the guide doesn't say whether a token Diala claims counts as discarded. `missions/temptation.lua` reads it as "the Empire wins when the pool is empty", with the stricter reading in a comment. Needs a ruling. (2026-11-12)

## Resolved

- [x] 2026-11-12 — what disagreed: `tts/imperial-assault/missions/core-campaign.lua` said every agenda mission, once bought, sits among the active side missions; the Impounded and Wanted agenda cards say to play them as forced missions — settled: the cards are right; the comment is corrected and the campaign layer plays them as forced missions (ia-campaign, Claude Code)
