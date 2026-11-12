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

- [ ] 2026-11-12 — who a mission's door lock stops — `tts/imperial-assault/missions/FORMAT.md` and `tactics/README.md` say `allow[id]=false` locks a door to Imperial figures; `tactics/rules.lua` (`mayInteract`) refuses every figure, so Aftermath's doors-locked rule would also keep the heroes from ever opening the Atrium door — `tactics/` is the ia-tactics session's; `player/match.lua` applies the lock to Imperial choices only and does not pass it to the state — found by Claude Code (ia-player)
- [ ] 2026-11-12 — the state check and Self-Destruct — `tactics/rules.lua` `statusPhase` leaves a pending end-of-round choice with no figure active, and `T.check` refuses that state ("a choice is pending with no one active") — `tactics/` is the ia-tactics session's (the skirmish suite never fields a Probe Droid, so it never saw this); `player/match.lua` tolerates exactly that case — found by Claude Code (ia-player)
- [ ] 2026-11-12 — attacking objects — `tts/imperial-assault/rules-coverage.md` (G2, G3, A10) and Aftermath's attack-terminals rule have attacks target objects; `tactics/rules.lua` only targets figures — `tactics/` is the ia-tactics session's; `player/match.lua` stands each attackable terminal (and a resealed door) on its square as an Imperial object figure, so no figure may stop on a terminal there — found by Claude Code (ia-player)

## Resolved
