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

- [ ] 2026-11-12: a mission's hidden text is shown at the start. `tts/imperial-assault/agent/agent.lua` (chat at start, `missionView`) shows every rule and ending, including rules with `active=false` and endings that only an event reveals. Examples: Last Stand's Vader rules and "Darth Vader is defeated", and Temptation's `vader-threshold`. The mission's own events say these come later. The mission format has no flag for an ending revealed by an event. Not settled yet: the agent (ia-agent) skips inactive rules, and the format (fr-table-agent) needs a reveal flag on endings. Found by a seat-isolation audit (Claude Code).
- [ ] 2026-11-12: a mission's hidden text is shown at the start. `tts/imperial-assault/agent/agent.lua` (chat at start, `missionView`) shows every rule and ending, including rules with `active=false` and endings that only an event reveals. Examples: Last Stand's Vader rules and "Darth Vader is defeated", and Temptation's `vader-threshold`. The mission's own events say these come later. The mission format has no flag for an ending revealed by an event. Not settled yet: the agent (ia-agent) skips inactive rules, and the format (fr-table-agent) needs a reveal flag on endings. Found by a seat-isolation audit (Claude Code). [x] Format part settled 2026-11-12: endings an event reveals are `hidden=true`, revealed by a `revealEnding` effect; `IAMission.notify` reports `revealed`, `IAMission.endings(tracker)` lists the ones the players know of, and the checker wants every event-enabled rule to start `active=false` (all Core missions marked; `test/ia-mission-hidden-endings.lua`). Still open: the table (ia-agent) honouring both.
- [ ] 2026-11-12: are Imperial class cards secret? `tts/imperial-assault/campaign/record.lua` `rebelView` keeps `imperial.classCards`, `xp` and `rewards`, but the table (`agent.lua`) and Node (`src/imperial-assault.js`) hide Imperial purchases as secret. Not settled yet: whether Imperial class cards are open or hidden information is a rules question for the Rules Reference Guide (ia-campaign). Found by a seat-isolation audit (Claude Code).

- [ ] 2026-11-12 — Impounded's starting squares — `tts/imperial-assault/missions/impounded.lua` puts the Elite Nexu at 17,5, but its base is two squares wide and `maps/impounded.lua` ends at column 17, so it stands off the map at 18,5 and the mission can't be set up (`IATactics.check`) — the mission file is a missions session's; `test/ia-agent-play.lua` names it as the one Core mission that doesn't set up until it is fixed — found by ia-agent (Claude Code)
- [ ] 2026-11-12 — `player/match.lua` and the mission format — `missions/FORMAT.md` lets `positions` list squares group by group for two groups of one unit, numbers be `{threatLevel=k}`, and doors be attackable objects; `IAMatch.new` reads positions as one list, passes `rule.health` tables through unworked, and stands a door (which lies on edges) on no square, so A New Threat, Drawn In, Fly Solo, Imperial Hospitality, Means of Production and Viper's Den fail to set up there (Under Siege too, having no entrance) — `player/` is ia-player's; the table's `agent/play.lua` reads all of them (`IAMission.positionGroups`, `IAMission.amount`, a door on a doorway square, `reachFrom`) — found by ia-agent (Claude Code)

- [ ] 2026-11-12 — Aftermath's terminal defence — `tts/imperial-assault/missions/aftermath.lua` gives the terminals one black defence die; the Core Campaign Guide (page 4) prints a defence of 1 with the block icon, which The User confirmed on 2026-11-12 means a fixed 1 block, plus 1 more block while the terminal is next to an Imperial figure, and no die — not fixed here because fr-table-agent owns Aftermath; the tactics engine's attackable objects also need a fixed block as well as dice (Target of Opportunity's door uses a `block` field of its own), and the resealed door's defence in Lockdown should be checked too — found by Claude Code (ia-missions-a)

## Resolved

- [x] 2026-11-12: are Imperial class cards secret? Settled by the Rules Reference Guide (Class Cards, Hidden Information, Experience Points): no. Purchased class cards stay faceup in the play area, and faceup cards in play areas are open information, as are rewards; XP and influence are recorded on the campaign log. What is hidden: Deployment cards in the Imperial hand and reserve, agenda cards kept secret until played, and the cards in every deck except the Reward deck. So the table (`agent.lua`) and Node (`src/imperial-assault.js`) need not mask Imperial class cards, XP or rewards. `rebelView` in `tts/imperial-assault/campaign/record.lua` now also drops the Item decks' order (counts only), and `test/ia-campaign-run.lua` checks the view at every step of 60 campaigns (ia-campaign, Claude Code)
- [x] 2026-11-12 — Imperial class card summaries that said dodge where the card shows evade — settled: the cards are right. In `tts/imperial-assault/campaign/cards.lua`, Oppression and Prey Upon Doubt now give +1 evade, and Oppression now works when a hero with 2 or more strain attacks (it had said when they defend). A check of every summary found four more with the same slip, now evade too: Roll With It (Jyn), Military Efficiency (Gideon), Combat Coat (both tiers) and the Shadow Suit reward. `test/ia-campaign-cards.lua` pins all six against the crops (ia-campaign, Claude Code)


## Resolved

- [x] 2026-11-12 — Aftermath's terminals: `tts/imperial-assault/missions/aftermath.lua` gave them one black defence die; the Core Campaign Guide (page 4) prints a fixed defence of 1 block and no die — settled: the guide is right (The User checked the scan). The attack-terminals rule now has `defence={}` and `block=1` (plus 1 more block beside an Imperial figure), and `agent/play.lua` and `player/match.lua` apply the fixed block; `test/ia-missions.lua`, `test/ia-agent-play.lua` and `test/ia-player.lua` check it (ia-campaign, Claude Code)
- [x] 2026-11-12 — who a mission's door lock stops, the state check and Self-Destruct, attacking objects — settled: all three were already in `tactics/` from commit 35b8d34; `player/match.lua` predates it. `s.allow[id]={imperial=false}` locks to one side, `{figures=...}` and `{carrier=...}` to named figures or a token carrier; `T.check` accepts the end-of-round Self-Destruct pause; `T.addObject` makes terminals and doors targets of ordinary attacks with the surge step, fixed `block` and `blockBeside`. Pinned by `test/ia-tactics-mission-support.lua`; the agent and player sessions can drop their copies.

- [x] 2026-11-12 — whether a token Diala claims in Temptation counts as discarded — settled by The User: it doesn't, claiming and discarding are separate states, so the Empire's token win needs all eight discarded and one claim rules it out; applied in `missions/temptation.lua` and its test (ia-missions-a, Claude Code)
- [x] 2026-11-12 — whether Mak, inside the AT-ST in Loose Cannon, counts towards "every hero wounded" — settled by The User: he takes no damage while driving it, so he isn't wounded then, and counts once the walker falls and its 10 damage wounds him; applied in `missions/loose-cannon.lua` and its test (ia-missions-a, Claude Code)
- [x] 2026-11-12 — who a mission's door lock stops — settled: the tactics now read `allow[id]` per side (`{imperial=false}`); `player/match.lua` passes the mission's side rule that way and the workaround is gone (ia-player, Claude Code)
- [x] 2026-11-12 — the state check and Self-Destruct — settled: `IATactics.check` now accepts the end-of-round pause (and interrupts); the match's exception is gone (ia-player, Claude Code)
- [x] 2026-11-12 — attacking objects — settled: the tactics have attackable objects (`IATactics.addObject`, `thing`, a `destroyed` log entry); `player/match.lua` uses them and terminals no longer stand as figures (ia-player, Claude Code)

- [x] 2026-11-12 — what disagreed: `tts/imperial-assault/missions/core-campaign.lua` said every agenda mission, once bought, sits among the active side missions; the Impounded and Wanted agenda cards say to play them as forced missions — settled: the cards are right; the comment is corrected and the campaign layer plays them as forced missions (ia-campaign, Claude Code)
