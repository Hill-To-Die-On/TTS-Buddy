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

- [ ] Aftermath's terminals: `tts/imperial-assault/missions/aftermath.lua` gives them one black defence die, but the Core Campaign Guide (page 4) prints a defence of 1 with the block icon. The User confirmed the reading on 2026-11-12: a fixed 1 block, with 1 more block while the terminal is next to an Imperial figure, and no die. Fix the mission and its test (fr-table-agent owns Aftermath). The tactics engine's attackable objects should also take a fixed block as well as dice; Target of Opportunity's door uses a `block` field of its own for the same thing. Also check the resealed door's defence in Lockdown. (2026-11-12)

## Resolved

- [x] Temptation: does a token Diala claims count as discarded? The User ruled on 2026-11-12 that it doesn't: claiming and discarding are separate states. The Empire's token win needs all eight discarded, so one claim rules it out. Applied in `missions/temptation.lua` and its test.
- [x] Loose Cannon: does Mak, inside the AT-ST, count towards "every hero wounded"? The User ruled on 2026-11-12 that he takes no damage while driving it, so he isn't wounded then. He counts once the walker falls and its 10 damage wounds him. Applied in `missions/loose-cannon.lua` and its test.
