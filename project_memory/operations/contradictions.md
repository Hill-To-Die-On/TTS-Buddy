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

- [ ] 2026-11-12 — who a mission's locked door is locked to — `tts/imperial-assault/missions/aftermath.lua` rule `doors-locked` says side='imperial' with allow={['atrium-door']=false} (only Imperial figures can't open it); `tts/imperial-assault/tactics/rules.lua` mayInteract reads s.allow[id]=false as no figure of either side may interact — the table agent works round it (`agent/play.lua` keeps s.allow empty and drops the door for Imperial figures only), but the format and the engine should agree; mission files and tactics belong to other sessions — found by ia-agent (Claude Code)

## Resolved
