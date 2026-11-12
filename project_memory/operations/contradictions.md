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
- [ ] Temptation: the guide doesn't say whether a token Diala claims counts as discarded. `missions/temptation.lua` reads it as "the Empire wins when the pool is empty", with the stricter reading in a comment. Needs a ruling. (2026-11-12) - [ ] 2026-11-12 — who a mission's door lock stops — `tts/imperial-assault/missions/FORMAT.md` and `tactics/README.md` say `allow[id]=false` locks a door to Imperial figures; `tactics/rules.lua` (`mayInteract`) refuses every figure, so Aftermath's doors-locked rule would also keep the heroes from ever opening the Atrium door — `tactics/` is the ia-tactics session's; `player/match.lua` applies the lock to Imperial choices only and does not pass it to the state — found by Claude Code (ia-player)
- [ ] 2026-11-12 — the state check and Self-Destruct — `tactics/rules.lua` `statusPhase` leaves a pending end-of-round choice with no figure active, and `T.check` refuses that state ("a choice is pending with no one active") — `tactics/` is the ia-tactics session's (the skirmish suite never fields a Probe Droid, so it never saw this); `player/match.lua` tolerates exactly that case — found by Claude Code (ia-player)
- [ ] 2026-11-12 — attacking objects — `tts/imperial-assault/rules-coverage.md` (G2, G3, A10) and Aftermath's attack-terminals rule have attacks target objects; `tactics/rules.lua` only targets figures — `tactics/` is the ia-tactics session's; `player/match.lua` stands each attackable terminal (and a resealed door) on its square as an Imperial object figure, so no figure may stop on a terminal there — found by Claude Code (ia-player)
- [ ] 2026-11-12 — who a mission's locked door is locked to — `tts/imperial-assault/missions/aftermath.lua` rule `doors-locked` says side='imperial' with allow={['atrium-door']=false} (only Imperial figures can't open it); `tts/imperial-assault/tactics/rules.lua` mayInteract reads s.allow[id]=false as no figure of either side may interact — the table agent works round it (`agent/play.lua` keeps s.allow empty and drops the door for Imperial figures only), but the format and the engine should agree; mission files and tactics belong to other sessions — found by ia-agent (Claude Code)
- [ ] Temptation: the guide doesn't say whether a token Diala claims counts as discarded. `missions/temptation.lua` reads it as "the Empire wins when the pool is empty", with the stricter reading in a comment. Needs a ruling. (2026-11-12)

## Resolved

- [x] 2026-11-12 — who a mission's door lock stops, the state check and Self-Destruct, attacking objects — settled: all three were already in `tactics/` from commit 35b8d34; `player/match.lua` predates it. `s.allow[id]={imperial=false}` locks to one side, `{figures=...}` and `{carrier=...}` to named figures or a token carrier; `T.check` accepts the end-of-round Self-Destruct pause; `T.addObject` makes terminals and doors targets of ordinary attacks with the surge step, fixed `block` and `blockBeside`. Pinned by `test/ia-tactics-mission-support.lua`; the agent and player sessions can drop their copies.

- [x] 2026-11-12 — what disagreed: `tts/imperial-assault/missions/core-campaign.lua` said every agenda mission, once bought, sits among the active side missions; the Impounded and Wanted agenda cards say to play them as forced missions — settled: the cards are right; the comment is corrected and the campaign layer plays them as forced missions (ia-campaign, Claude Code)
