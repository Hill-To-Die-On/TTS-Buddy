# Strategy: plans, roles, teamwork and reading the opponent

Written 17 November 2026. A design and a phased plan. Built so far: the shared core (S1, `tts/strategy/`, on toy games), the IA role profiles (S2) the IA situation and objective graphs (S3, `tts/imperial-assault/strategy/`), the IA Rebel team plan steering the Rebel Buddies offline (S4, behind a setting) and the IA Empire plan steering Buddy's Imperial player offline (S5, behind a setting), with the differences from this design listed at the end of section 1.3; the Flamme Rouge adapter (S9), with its differences at the end of section 1.4; and Horrified's adapter (S10, behind a setting, level with today's player rather than better), with its differences at the end of section 1.3; and the opponent model with IA reads and tendencies per play group (S6, wired into both IA team plans offline behind a setting, off by default because it measured no gain), with its differences at the end of section 5. Asked for by Joel on 2026-11-17, after both Rebel Buddies in an all-Buddy run of Target of Opportunity spent six rounds trading shots with Stormtroopers and never went for the data core, the only way the Rebels could win.

Joel wants Buddy to play with real depth in every game:
- play the tactics that suit the piece it is moving;
- work with the others on its side;
- make the best use of specialist skills, equipment, the environment, objects and map features;
- read and exploit the opponents' weaknesses;
- as the games master, plan the whole mission around what only the Empire knows, with a GM sheet that shows it only to the seat allowed to see it;
- scale itself to the players, so the game is fun: neither too strong nor a pushover.

Imperial Assault is the worked example, because every figure there has its own options. The IA role profiles and team tactics are in [the IA strategy notes](notes/imperial-assault-strategy.md).

## 0. What today's players do, measured

### How they decide
All three game players choose one move at a time from the position in front of them, with no memory of an aim between moves.
- **Imperial Assault** (`tts/imperial-assault/player/`). `IAImperial` and `IARebel` score every legal choice with named weights and take the best. Movement is scored by the distance to the nearest objective (`goalDistance`) and the danger where the figure would stand; attacks by their exact expected damage (`IAEval`) times a per-point value. Goals are read from the mission's endings and public rules. There is no plan over several activations, no assignment of heroes to jobs, no comparison of the rounds a job needs with the rounds left, and every hero uses the same weights whatever its abilities.
- **Horrified** (`src/horrified.js`). A one-move potential field: each action is scored by the change in goal worth near the hero, fading with distance, minus Monster danger. Teamwork is `focusOf`, which gives each hero a Monster by seat order. Terror only enters as danger near a Monster.
- **Flamme Rouge** (`src/flamme-rouge.js`). Thresholds: play the highest card when it crosses the line or the rider is within `runIn` squares, otherwise the highest card below `holdFrom`. Slipstream, exhaustion and the other riders aren't modelled.

Each has tuned weights kept in game memory (`docs/game-memory.md`), and each checks every model answer against the legal moves. That floor is good and stays.

### What the benchmarks show
Run for this design on 17 November 2026, offline in Fengari, on fresh seeds:

`node test/bench/ia-bench.mjs --run`, 16 games a mission on seeds 201 to 216, Buddy's Imperial player against the Rebels. "Three scripted" is Fenn, Gaarkhan and Diala played by `IARebelBot`; "person and Buddy" is `--team buddy`, two heroes drawn by seed, one scripted person and one Rebel Buddy (`IARebel`).

| Mission | Rebels | Rebels won (95%) | How it ended | Rounds (mean) |
|---|---|---|---|---|
| Target of Opportunity | three scripted | 0 of 16 (0 to 19%) | held to round 6, all 16 | 6.0 |
| Target of Opportunity | person and Buddy | 0 of 16 (0 to 19%) | held, all 16 | 6.0 |
| Aftermath | three scripted | 12 of 16 (50 to 90%) | terminals destroyed 12, outlasted 4 | 4.9 |
| Aftermath | person and Buddy | 5 of 16 (14 to 56%) | outlasted 11, terminals destroyed 5 | 4.1 |
| A Simple Task | three scripted | 1 of 16 (1 to 28%) | heroes wounded 14, formula stolen 1, stalled 1 (163 rounds) | 16.8 |
| A Simple Task | person and Buddy | 11 of 16 (44 to 86%) | formula stolen 11, heroes wounded 5 | 4.8 |
| Under Siege | three scripted | 16 of 16 (81 to 100%) | the Rebels held out, all 16 | 8.0 |
| The Source | three scripted | 3 of 16 (4 to 36%) | held 13, officer freed 3 | 7.4 |

What this says:
- **Missions with one plain objective go well** (Aftermath's terminals; A Simple Task's formula for the two-hero team). Missions whose win needs a chain of steps (Target of Opportunity, The Source) are lost almost every time, by both kinds of Rebel player.
- **The Empire has the same gap on its own side.** In Under Siege it never wins: its ending is to secure four capture sites before round 8 ends, and it never secured them, wounding 0.06 heroes a game, while the Rebels defeated only 0.19 Imperial figures a game. Neither side plays for an objective that needs several turns of pressing.
- **Results swing with the party, not with judgement.** A Simple Task goes from 1 of 16 to 11 of 16 with a different party size, because the scripted three-hero party fights and is wounded while two heroes with two activations each walk to the formula.
- **Choice time in Fengari** averaged 47 to 147 ms for the Empire and 135 to 519 ms for the Rebels, with the slowest single choices at 6.3 s (Empire) and 4.5 s (Rebels). On the table these run in MoonSharp on TTS's frame, which is why section 9 keeps planning off it.

The 30-mission run of 14 November (`test/ia-runner-missions.lua`) already found the pattern: the Rebels reach their win in 20 of 30 missions only with hints, and never in Target of Opportunity, The Source, Homecoming, Desperate Hour, Last Stand, Captured, Wanted or Temptation.

### The baseline across every Core mission (strategy phase S0)
Run on 17 November 2026 by `test/bench/ia-bench.mjs` on the code before ia-player's Target of Opportunity fix: Buddy's Empire against three scripted Rebels (Fenn, Gaarkhan and Diala), 8 games a mission on seeds 201 to 208 (the three missions that name a hero used a party that includes them: Gideon, Jyn, Mak), a cap of 1,000 choices a game (`--step-cap`; the first sweep with a 3,000 cap was too slow to finish). It covers all 30 Core missions and the Tutorial. Eight games are a coarse read: a 95% interval is wide (0 of 8 is 0 to 32%). Steps are the Rebel objective chain the mission script implies (events a fact sets off, then the Rebel endings), with a hand-written chain for Target of Opportunity. The person-and-Buddy sweep is left for S4. Raw results are not kept in Git.

| Mission | Rebels won (95%) | Rounds | Kills, wounds | Stalls | Rebel steps reached (games of 8, mean first round) |
|---|---|---|---|---|---|
| a-new-threat | 2 of 8 (7 to 59%) | 6.6 | 1.9, 2.6 | 0 | defence-protocols 8 @1.1; revelation-red 6 @3.2; revelation-blue 5 @4.4; revelation-green 7 @4.9; investigated 2 @6.5 |
| a-simple-task | 0 of 8 (0 to 32%) | 6.8 | 1.5, 3.0 | 0 | lightly-guarded 8 @1.1; too-quiet 8 @2.0; sound-the-alarms 8 @2.8; open-from-terminal-hangar 2 @3.0; open-from-terminal-north-east 8 @1.1; open-from-terminal-pool 8 @2.0; formula-stolen 0 |
| aftermath | 6 of 8 (41 to 93%) | 5.0 | 2.5, 1.8 | 0 | fortified 8 @2.4; terminals-destroyed 6 @5.2 |
| breaking-point | 8 of 8 (68 to 100%) | 5.0 | 0.3, 1.0 | 0 | held-out 8 @5.0 |
| brushfire | 2 of 8 (7 to 59%) | 5.0 | 1.5, 2.0 | 0 | disarm 8 @1.0; retrieve 8 @1.8; drop 2 @3.5; plant 7 @3.7; small-victory 0; last-stand 8 @4.0; all-disarmed 2 @5.0 |
| captured | 0 of 8 (0 to 32%) | 17.9 | 0.3, 0.3 | 8 | items-recovered 8 @2.0; escape 8 @2.0; red-passages 8 @3.0; yellow-passages 0; doors-open 0; departed 0 |
| chain-of-command | 0 of 8 (0 to 32%) | 4.8 | 0.6, 3.0 | 0 | terminal-used 0; invulnerable 0; weiss-defeated 0 |
| desperate-hour | 0 of 8 (0 to 32%) | 6.1 | 1.4, 2.8 | 0 | respite 0; bitter-end 0; weiss-defeated-twice 0 |
| drawn-in | 0 of 8 (0 to 32%) | 11.5 | 1.6, 2.6 | 2 | station-down 8 @3.4; arrival 8 @7.1; departed 0 |
| fly-solo | 4 of 8 (22 to 78%) | 6.3 | 4.1, 2.1 | 0 | strange-patrons 8 @2.9; time-to-run 8 @2.9; han-escapes 4 @7.0 |
| friends-of-old | 8 of 8 (68 to 100%) | 3.0 | 0.4, 0.6 | 0 | squad-red 6 @1.7; squad-blue 7 @2.0; squad-green 7 @1.9; squad-yellow 5 @1.2; revealed-under-fire 0; reunion 8 @3.0 |
| generous-donations | 0 of 8 (0 to 32%) | 4.5 | 0.1, 3.0 | 0 | clear-the-area 8 @2.0; the-virus 8 @3.5; disable-terminal-pool 0; disable-terminal-west 0; disable-terminal-middle 0 |
| high-moon | 2 of 8 (7 to 59%) | 12.5 | 7.9, 2.6 | 1 | gunfight 8 @1.0; szark-recovers 8 @1.0; szark-defeated 2 @19.0 |
| homecoming | 0 of 8 (0 to 32%) | 4.8 | 2.9, 0.3 | 0 | open-doors 8 @3.0; luke-escapes 0 |
| imperial-hospitality | 0 of 8 (0 to 32%) | 6.3 | 1.1, 2.0 | 0 | the-data 8 @3.0; captive-escapes 0 |
| impounded | 0 of 8 (0 to 32%) | 5.0 | 1.0, 1.1 | 0 | clamps-released 2 @3.0; pilot-retrieved 8 @2.1; prep-for-takeoff 2 @3.5; pilot-departs 0 |
| incoming | 4 of 8 (22 to 78%) | 5.9 | 0.4, 2.4 | 0 | bombardment 8 @1.0; schematics 8 @2.6; hidden-passage 7 @4.9; passage-opened 4 @5.8 |
| indebted | 4 of 8 (22 to 78%) | 5.3 | 0.5, 1.8 | 0 | terminal-1-disabled 4 @4.3; terminal-2-disabled 7 @3.3; terminal-3-disabled 8 @1.0; ...; cannon-green-strain 4 @1.0; divert-power 8 @2.5; shortatha-rescued 4 @5.0 |
| last-stand | 0 of 8 (0 to 32%) | 4.5 | 0.5, 3.0 | 0 | vader-defeated 0 |
| loose-cannon | 1 of 8 (2 to 47%) | 7.0 | 7.0, 1.9 | 0 | press-the-advantage 0; facility-cleared 1 @7.0 |
| luxury-cruise | 1 of 8 (2 to 47%) | 8.3 | 5.8, 2.9 | 0 | desperation 8 @2.0; secured-terminal-north 3 @6.0; secured-terminal-north-west 3 @6.0; secured-terminal-centre 7 @4.4; secured-terminal-east 8 @3.6; secured-terminal-south-west 8 @2.0; ship-secured 1 @8.0 |
| means-of-production | 7 of 8 (53 to 98%) | 4.3 | 0.1, 0.6 | 0 | guarded 8 @1.3; red-hangar-north-door 0; yellow-hangar-north-door 0; ...; burn-core-door 0; burn-hangar-east-door 0; core-destroyed 7 @4.1 |
| sorry-about-the-mess | 0 of 8 (0 to 32%) | 42.8 | 22.9, 0.8 | 8 | old-friends 0; gerrin-defeated 0 |
| target-of-opportunity | 0 of 8 (0 to 32%) | 6.0 | 3.1, 0.4 | 0 | terminal-test 8 @3.0; cell-unlocked 8 @3.0; cell-opened 1 @6.0; saboteurs-joined 1 @6.0; archive-opened 0; core-destroyed 0 |
| temptation | 0 of 8 (0 to 32%) | 4.8 | 4.6, 0.5 | 0 | faltered 4 @2.5; wounds 4 @3.5; hatred 0; vader-falls 0 |
| the-source | 0 of 8 (0 to 32%) | 8.0 | 3.4, 0.6 | 0 | awaiting-departure 0; on-board 0; terminal-secured 0 |
| the-spice-job | 2 of 8 (7 to 59%) | 4.9 | 1.6, 0.6 | 0 | defend-the-spice 8 @4.5; heroes-down 0; chewbacca-down 0; spice-claimed 2 @4.5 |
| tutorial | 0 of 8 (0 to 32%) | 2.4 | 1.5, 0.9 | 0 | imperials-defeated 0 |
| under-siege | 8 of 8 (68 to 100%) | 8.0 | 0.0, 0.0 | 0 | site-secured 2 @8.0; held-out 8 @8.0 |
| vipers-den | 2 of 8 (7 to 59%) | 4.3 | 1.1, 2.9 | 0 | find-the-droid 8 @2.1; core-recovered 2 @4.0 |
| wanted | 0 of 8 (0 to 32%) | 6.0 | 2.9, 1.5 | 0 | hunted-down 7 @4.0; exit-opened 5 @5.2; departed 0 |

Stalls: captured seeds 201, 202, 203, 204, 205, 206, 207, 208 (round 18); drawn-in seeds 204, 205 (round 15); high-moon seeds 205 (round 27); sorry-about-the-mess seeds 201, 202, 203, 204, 205, 206, 207, 208 (round 43)

What the sweep adds:
- **Chains are lost at a step, not at the end.** Reached-but-not-finished is the common shape: Target of Opportunity's Cell never opens (terminal test passed in 8 of 8, Cell opened in 1), Homecoming and Wanted open their way and never get out, Desperate Hour, Chain of Command, Last Stand and The Source reach no step at all. Mission scripts with plain objectives (Breaking Point, Friends of Old, Means of Production, Aftermath) are won.
- **Stalled games are a finding.** Captured (all 8 seeds, round 17 to 18), Sorry About the Mess (all 8, about round 43, with 22.9 kills a game), Drawn In (seeds 204 and 205) and High Moon (seed 205, round 27) reached the cap with no ending: the players keep moving and the mission has no clock the Rebels or the Empire can finish. The last choices are in the raw results; they are moves and rest actions, so it looks like play that never closes the mission, not a loop on one choice. The owners of the players and the runner should look at them.
- **No refused answers** except Friends of Old (5 over 8 games).

### Scenario runs: before and after ia-player's fix
`node test/bench/ia-scenarios.mjs --run`, 20 seeds each, floor players on both sides. Before is this branch's code as first run; after is the same scenarios on the merge of `feature/workshop-attach` at 2e25b76, which holds ia-player's fix.

| Scenario (bar) | Before | After (2e25b76) |
|---|---|---|
| Target of Opportunity, two Rebel Buddies (Jyn, Gaarkhan): Cell open by round 3 in 15 of 20 | fail, 0 of 20 | pass, 19 of 20 |
| Same: data core destroyed in 8 of 20 | fail, 0 of 20 | fail, 0 of 20 |
| A Simple Task, two Buddies: formula stolen in 14 of 20 (provisional) | pass, 15 of 20 | pass, 15 of 20 |
| The Source, three Buddies: terminal secured in 8 of 20 (provisional) | fail, 0 of 20 | fail, 0 of 20 |
| Under Siege: the Empire wins in 6 of 20 (provisional) | fail, 0 of 20 | fail, 0 of 20 |

Target of Opportunity, before: the terminal test passed in 20 of 20 (round 2.5) and the Cell door was unlocked, then never opened, so the Saboteurs never joined and nothing later was reached; the Empire held 20 of 20. After: the test and unlock come in round 1.0, the Cell opens in 20 of 20 (round 2.3) and the Saboteurs join, but the Archive door is opened in 0 of 20, so the data core is never reached and the Empire still holds 20 of 20. That is the gap this design's plan has to close. (Since then, S4 reset the core part of this bar to its measured 0 of 20, because starting gear can't hurt the Archive door; see the end of section 1.3. `ia-scenarios.mjs` now holds 0, so the core row passes until the bar is raised.) A Simple Task's provisional bar already passes, so it guards against regressions rather than measuring a gain. The provisional bars are to be fixed from the first planned run and only raised.

### Target of Opportunity, traced
A trace of every Rebel choice over seeds 1 to 6 with three scripted heroes (Fenn, Gaarkhan, Diala; the same player as the Rebel Buddy in script mode):

- **The Empire won all 6**, every one by holding to the end of round 6.
- **The Rebels attacked Imperial figures 188 times** (Stormtroopers 96, the Officer 64, the Probe Droid 28) **and the archive door 6 times.** The door ended with 1 damage in one game and none in the others.
- **They tried the terminal 40 times** (about 7 a game) with heroes whose tech dice are weak, and **never opened the Cell**, so the Saboteurs were never freed.
- **Two Rebel Buddies** (Gaarkhan and Mak, two activations each, both `IARebel` seats) did the same over the same seeds: 0 wins of 6, 122 attacks on Imperial figures against 4 on the door, 13 tries at the terminal. Mak's tech dice **passed the test and unlocked the Cell in all 6 games, and then nobody opened the Cell door**: the terminal counted as done, and opening an unlocked door that frees allies scores nothing on its own, so the chain stopped one step short.

Why, read from the tactics engine:
- **The archive door can't be hurt with starting gear.** It has 8 health and 5 block, with no defence dice (checked against the guide on 17 November 2026). `IAEval.dealt` gives every Core hero an expected **0.00** damage against it, and a freed Saboteur **0.06** before its door bonus. The data core behind it takes about 3 per hero attack.
- So "attack the door" is worth nothing to a one-move scorer, and so is the data core it can't reach. Shooting a Stormtrooper is worth something now, so it wins every comparison.
- **The real route is a chain of enablers:** a hero with good tech dice passes the terminal test (2 successes) and opens the Cell; the freed Saboteurs add a surge against the door and can double their pierce with Overload; heroes with damage or pierce cards add to it; then the core falls in two hits. None of these steps scores on its own. A player only finds the chain if it values progress towards an objective it can't yet complete, and if it knows which hero is good at which step.
- **The clock** (six rounds) never enters the Rebels' choices except as more fear of Imperial fire.

These are the four gaps this design closes: no plan over several turns, no value for progress or enablers, no roles, and no clock. The fifth, reading the opponent, matters most once the first four work.

## 1. The framework

Three layers. The bottom one exists; the middle one is new; the top one widens what models already do.

| Layer | What it does | Where |
|---|---|---|
| **Floor** | Lists the legal moves, scores them, picks one. Always available, deterministic, checks every model answer. | Today's players, unchanged in contract: `choose(...)` returns one of the legal moves. |
| **Strategy** | Reads the situation from the seat's own view, keeps a plan over several turns, re-plans when things change, and hands the floor an **intent** for each piece. | New: a game-agnostic core (`tts/strategy/`) and one adapter per game. |
| **Explain and ask** | Puts plan choices to a model or a desktop assistant as lettered questions, and explains the plan to people in table chat. | The existing question routes and `TableChat`. |

**Plans steer; the floor chooses.** The strategy layer never returns a move. It returns an intent ("Mak: work the terminal; Gaarkhan: screen Mak from the Officer's group; everyone: the Cell before the door"), and the floor adds intent terms to the scores it already computes. So every move is still a legal one picked by tested code, a missing or stale plan just means today's behaviour, and a plan can be tested on its own.

### 1.1 The words

- **Situation**: everything a seat may know, as the adapter reads it from that seat's view and nothing else: its pieces with their role profiles, the objectives, the map features, the clock and the opponent model.
- **Objective**: something that wins or helps win, with a value, its progress (0 to 1), what it needs first (`needs`, other objectives), the ways a piece can work on it (`ways`, each with a rate: expected progress per activation for that piece from where it stands), and a deadline. Objectives form a graph: Target of Opportunity's data core needs the archive door open; the door can be worked by attacks; freeing the Saboteurs is an **enabler** that raises the rate on the door.
- **Task**: what one piece is doing for the plan. A small shared set: `work` (an objective), `enable` (an enabler), `screen` (a piece or a lane), `escort` (a piece), `hold` (a place), `hunt` (a piece), `support` (a piece, with an ability), `recover`, `reserve`.
- **Plan**: `{id, goal, assign = {piece = task}, order (who acts when, where the game lets the side choose), horizon (turns), steps (the goal's chain, in order), expect = {finish, chance}, why, madeAt (revision)}`.
- **Intent**: one piece's task as the floor reads it: `{piece, task, target, weight, because}`.

### 1.2 What a game adapter supplies

| Call | Gives | IA | Flamme Rouge | Horrified |
|---|---|---|---|---|
| `pieces(view)` | the side's pieces with a role profile each (section 2) | heroes, allies, Imperial groups; from `units.lua`, class cards, items, wounded side | the seat's two riders; the decks as their capability | the Buddy heroes; actions, Perks, special ability, items held |
| `objectives(view)` | the objective graph, with progress and deadlines | from the mission's endings and public rules (`IAView`): interact, destroy, carry, escape, control, hunt, hold out; for the Empire, protect, hold the clock, wound every hero | cross the line first (best rider); intermediate: hold the slipstream, keep energy for the run-in | each Monster's tasks, then its defeat; Villagers home; keep Terror down |
| `features(view)` | map and environment | doorways, chokepoints, terminals, crates, cover from sight (`IASight`), blocking and difficult terrain, deployment points, lanes between them | climbs (cards capped), descents (cards raised), the finish, groups and gaps for slipstream | places, Monster lairs and routes, where items lie |
| `clock(view)` | now, deadline, pressure | the round and the round limit; the Empire's clock is the Rebels' | squares to the line against the cards left | Terror level and the Monster deck |
| `rate(piece, objective, situation)` | expected progress per activation | `IAEval`: expected damage after block, attribute test odds, walking distance | landing square and slipstream for each card | the actions an advance or defeat needs, items in hand and nearby |
| `templates` | a handful of plan shapes | rush, enable then rush, screen and work, kill the threat first, hold out (Rebels); hold the lane, focus a hero, screen the objective, counter-attack (Empire) | protect the Sprinteur, breakaway, sit in and sprint | one hero per Monster, two on the nearest Monster, defend the Villagers |
| `steer(intent, option, score)` | the intent's term for one legal option | added to `goalDistance`, `attackValue` and the interaction scores | a bonus for the card that matches the energy schedule | a bonus in `scoreAction` for the planned target |
| `observe(fact)` | a public fact for the opponent model | attacks, wounds, rests, strain, exhausted cards, who went where | cards revealed, exhaustion taken | Monster cards revealed, strikes |
| `explain(plan)` | the plan's reasons as structured parts for words | "Mak to the terminal: best tech dice; the door needs the Saboteurs" | "Sprinteur sits in behind the Rouleur until 12 out" | "I take the Mummy, you the Wolf Man" |

### 1.3 What the shared core provides

- **Plan search.** For each template, assign pieces to tasks: start from the best rate on each step (the bottleneck first), then try single swaps while the score improves. Small enough to be exhaustive for IA's four heroes or six groups, Horrified's four heroes and Flamme Rouge's two riders.
- **Evaluation: objectives, tempo and the clock above kills.**
  - For each objective chain: rounds needed = travel + remaining work over the combined rate of the pieces on it, step by step, with enablers raising later rates.
  - Chance to finish = a smooth function of the margin between rounds needed and rounds left, so a plan that just fits beats one that is faster on paper but can't start until round 4.
  - Score = sum of (objective value times chance to finish) + tempo (spare rounds) minus risk (expected losses, counted by how much they slow the plan or bring the opponent's own ending closer).
  - Kills count only through what they do to rates and risks: a doorway blocker removed shortens a walk; an Officer removed stops Orders; a figure that would wound a hero next turn removed lowers risk. A kill that changes none of those is a tie-break.
  - The weights are named, like the floor's, so they can be tuned and kept in game memory.
- **Re-planning.** A plan is checked at the start of each round (or turn) and when a trigger fires:
  - an objective's progress jumps (a door opens, a test passes, a Monster task advances);
  - a piece is wounded, defeated, exhausted or out of strain;
  - new opposing pieces arrive (reinforcements, a revealed event);
  - the margin to the deadline goes negative;
  - a teammate states or shows a different intent (section 3).

  A new plan replaces the old only when it scores better by `switchMargin`, so Buddy doesn't dither, but a trigger that breaks the current plan (its step is impossible) always re-plans.
- **Explanation parts.** Every plan carries structured reasons (goal, step, who does what and why, the clock, the main risk) that the explain layer turns into words.
- **Opponent model store** (section 5): reads from the current public state, tendencies from memory, both given to the evaluation as bounded adjustments.

**As built in S1 (17 November 2026).** The core is `tts/strategy/core.lua` and `explain.lua`; the full contract is in `core.lua`'s header and [its README](../tts/strategy/README.md). Where it differs from 1.1 to 1.3:
- **`rate` gives three numbers and takes a fourth argument:** `rate(piece, objective, situation, from)` returns progress per activation once there, the activations to get there (from where the piece stands, or from objective `from` when it moves on along the plan), and the expected loss per round while there. Travel and risk had no call of their own in 1.2.
- **A new optional call, `cover(piece, task, situation)`,** gives a support task's share of its target's risk and the supporter's own risk. It is how a `screen` lowers risk.
- **Enablers are fields on the objective:** `enables = {{objective, add, factor}}`. Once an enabler is done inside a plan, the named objective's combined rate is multiplied by `factor` and gains `add` a round (freed allies working the door). An enabler already done before the plan is the adapter's to reflect in its rates and pieces (the freed Saboteurs become pieces).
- **Templates** are `{id, name, goal, with, steps, support}`: the steps are the goal and all it needs, with the enablers in `with` first; `support` lists the non-objective tasks a piece may take.
- **The plan** also carries `tasks` (each piece's task in piece order, with `because`), `score`, `risk` and `fixed` (tasks teammates have stated). `madeAt` is a revision number, `expect.finish` is in rounds from now (`math.huge` if not within the horizon), and the explanation parts are `plan.why`.
- **`switchMargin`** is a share of the current plan's score, of at least 1 point (default 0.1, so a 3% better plan stays out).
- **An intent's `because`** is a short code (`bottleneck`, `best`, `helps`, `fixed`, `support`, `reserve`) that `explain.lua` words, so it stays a few bytes when it crosses to the table (section 9).
- **A stated intent** arrives as a trigger `{kind='intent', piece, task, target}` and fixes that piece's task until freed; one the current plan contradicts breaks it.

**As built in S3 (17 November 2026), the IA adapter's reading half.** `tts/imperial-assault/strategy/situation.lua` (`IASituation`); the contract is its header and [the IA strategy README](../tts/imperial-assault/strategy/README.md). Where it differs from 1.2 and section 4:
- **One adapter per side**, `IASituation.adapter(side)`. The Rebels' reads `IAView.rebel(...)`. The Imperial view (`IAView.of`) holds no board or endings, so the Empire's reads `IASituation.imperialView(match)`: that view, with `hidden`, plus copies of the board, the mission's endings (the hidden ones marked) and its rules.
- **Pieces are groups** (a hero, an ally group, an Imperial group), so the Empire plans in groups and the search stays small.
- **Objective ids are `kind:target`** (`interact:terminal`, `open:cell-door`, `destroy:archive-door`, `destroy:data-core`), with kinds for each way the Core missions are won, plus `protect` (an Imperial guard, an enabler on holding the clock) and `all` (a count of others). Every step on an ending's chain is worth a tenth of the ending, so progress counts before the ending is in reach.
- **Doors are steps.** Distances count every door open, and an objective behind closed doors needs the last door on its way; how each door opens is read from the rules.
- **Freed allies are an enabler on the door that frees them:** neutral figures of the side's own units behind a closed door, named by a public rule, add their rate to every objective they can work on once the door opens.
- **Chains and reachability** are on `features.chains`; a step the public rules don't explain is guessed and marked `assumed`.
- **Hold the clock** is an objective every Imperial group can work on at a rate that runs it out by the round limit, so more groups holding means a surer hold; guards raise it by `protectFactor`. S5 tunes this (below: the clock is a piece of its own, and the hold is a race against the Rebels' finish).
- **The GM's part** is only what the Imperial view already holds (`features.gm`: reserved groups, unrevealed events, the hand, threat, open points); the timeline is S5b's.
- **`steer` was a stub** (0) until S4; `observe` keeps public facts for S6.

**As built in S4 (17 November 2026), the IA Rebel team plan.** `tts/imperial-assault/strategy/rebel-plan.lua` (`IARebelPlan`), the floor's terms in `player/rebel.lua`, `IASituation.steer`, and the planners in `player/match.lua`; contract in [the IA strategy README](../tts/imperial-assault/strategy/README.md#team-plans-and-steering-s4). Where it differs from sections 1.1 to 1.3, 3 and 10:
- **Off by default, offline only.** `IAMatch.new{plan=true}` gives the Rebels a planner; nothing on the live table uses it (S7). It stays behind that setting because the paired results below show it no worse but not better, on three missions only, and it adds about 0.2 to 0.3 s a planning decision.
- **One planner machine for both sides.** `IARebelPlan.planner(side)`; the Rebel one is `IARebelPlan.new`. `imperialPlan=true` gives the Empire one on `IASituation.imperialView(match)`, whose plan reaches only `view.hidden.plan` and steers nothing until S5 (`imperial-plan.lua`; since S5 it steers, below). Each keeps its own state and IAEval memo (`plan-rebel`, `plan-imperial`).
- **When it plans:** at a Rebel decision, only if the round or the board's objective-bearing parts have changed since the last plan (doors, locks, objects, tokens, figures alive, wounded, freed or carrying, `done`, rules on, endings known). About 11 to 15 plans a game.
- **`steer` is pure** (`IASituation.steer(intent, option)`): the floor describes an option (`place` with walking spaces to the intent's place, `interact` with a target, `attack` with expected damage and whether it threatens the screened piece) and the term needs no planner state, so a seat scores from its copy alone. Weights: `steerMove` 3 a space, `steerWork` 30, `steerAttack` 20 a point of damage, `steerScreen` 2 a space beyond 2, `steerGuard` 4. The floor also looks closely at the squares nearest the plan's place, not only those nearest the objective.
- **The team copy** (`rv.team`, from `IARebelPlan.team`) carries each intent's objective `kind`, `object`, `place` and `figures`; the scripted stand-in for a person ignores it, and a seat steers only its own pieces.
- **Two core settings, 0 by default:** `stepTempo` (spare rounds on every step worth something, not only the goal's) and `partial` (work done by the clock on a step that can't finish, times its value). IA plans use `risk` 0.25, `stepTempo` 2 and `partial` 3 (`IARebelPlan.CORE`), set by hand on Target of Opportunity: at the core's defaults Gaarkhan waits in reserve while Jyn slices, and nobody works the Archive door once the Cell is open.
- **Situation fixes:** secret face-down tokens (a rule naming tokens the view can't show stands for every `hidden-N`, each holder equally likely); a step never needs itself (A Simple Task's hangar terminal, beside the door it opens, made the formula unplannable); only the carrier escapes, and nobody is steered to the exit before someone carries the formula (the core can't bind the taker to the escape, and with it A Simple Task fell from 28 to 11 of 40).
- **Not built:** activation order from `plan.order`, stated and observed intent (S8), explanations in chat (S8), opponent reads (S6, built since but not used by the plan). Separation tests 1 to 5 are in `test/ia-separation.lua`; 6 and 7 came with S6 (end of section 5).
- **Measured** (two Rebel Buddies against Buddy's Empire, `test/bench/ia-plan-run.lua`, the same seeds for both players): Target of Opportunity (Jyn and Gaarkhan, seeds 1 to 20): the Cell open by round 3 in 20 of 20 (today 19), the Archive door attacked in 20 (19), 4.25 attacks a game (4.25), 0.80 damage (0.95, at most 3 of 8 either way), the core 0 (0), wins 0 (0). Aftermath (Fenn and Gaarkhan, seeds 1 to 40): 36 of 40 against 33 (decided differently 7: 5 to 2, lower 95% bound 35.9%); confirmation seeds 5001 to 5040: 35 against 34 (4 to 3, 25.0%). A Simple Task (seeds 1 to 40): 28 against 28 (4 to 4, 21.5%); confirmation seeds 5001 to 5040: 28 against 29 (5 to 6, 21.3%). Planning per decision: Target of Opportunity median 220 ms, worst 417 ms; Under Siege, the largest map (two games, 22 plans), median 358 ms, worst 378 ms; A Simple Task worst 652 ms; against 2 s.
- **The scenario bar:** the Cell part (15 of 20 by round 3) is met, 20 of 20. The core part is reset to the measured 0 of 20, as section 8 allows: no Core hero's starting weapon hurts the 8-health, 5-block door, the freed Saboteurs expect about 0.19 an attack and get at most two attacks a round, and nothing in the Core rules focuses them without cards, so the door took at most 3 damage in 40 games. Raising it needs class cards or items (S11).

**As built in S10, Horrified (17 November 2026).** The adapter is `tts/horrified/strategy.lua`, run on the Node side by `src/horrified-strategy.js`; the details and the measurements are in [Horrified](horrified.md#the-team-plan-strategy-phase-s10). What the first real adapter found about the core, for the other adapters:
- **The core's tempo counts only the template's goal.** With one Monster's defeat as each template's goal, the plan that finished that Monster soonest won however late the others came. Horrified's goal is a `win` objective that needs every defeat; each defeat `enables` it with a large `add` and nobody's rate on it is above 0, so it is done the moment the last defeat is. Templates differ by which Monster comes first.
- **A risk term parks pieces.** The core charges risk only for pieces on a step, and nothing for a piece in reserve or on a step that can't yet be worked, so moving a piece to idle lowered risk and raised the score. Horrified gives the core no risk and leaves danger to the floor, which counts the Monster deck's expected Terror action by action.
- **An objective that comes and goes breaks plans.** A step missing from the situation breaks the current plan, so Horrified lists the Villagers objective always, done while nobody is out.
- **The clock** is the Monster cards over the Heroes, or fewer rounds when Terror would reach the skull first, at the higher of the next Monster Phase's expected Terror and the game's own rate so far.
- **Re-planning** is at each Hero's turn and on progress, with `switchMargin` 0.3: at 0.1 the plan switched Monsters for most Heroes most turns, because a turn's walk moves the chance curve a long way.
- **Intents carry more than a target:** the Monster, the Item colours the work spends and `because`; the floor reads them in `src/horrified.js`. Stated intent comes in as `{seat = {monster}}` and observed intent (a person's Hero walking towards the same Monster's work on two turns) is the adapter's.
- **The acceptance bar was not met:** the plan player is level with today's on the paired benchmark, not better, so `teamPlan` stays off. Planning costs about 40 to 90 ms a turn on average in Fengari.

**As built in S5 (18 November 2026), the IA Empire plan.** `tts/imperial-assault/strategy/imperial-plan.lua` (`IAImperialPlan`), the floor's terms in `player/imperial.lua`, and a few additions to `IASituation`; contract in [the IA strategy README](../tts/imperial-assault/strategy/README.md#the-imperial-plan-s5). Where it differs from sections 1.3, 3, 4 and 10:
- **Off by default, offline only.** `IAMatch.new{imperialPlan=true}` gives the Empire `IAImperialPlan.new`, the same planner machine as the Rebels' on an adapter that wraps `IASituation.adapter('imperial')`. Its plan reaches `view.hidden.plan` and now steers `IAImperial`. It stays behind that setting because the paired results below don't show a clear win.
- **Hold the clock, tuned.** The clock is a piece of its own, the only one that works the hold, running it out at the round limit; before, every group worked the hold, so six idle groups held six times faster. What makes the hold surer is what slows the Rebels: guards on their next steps (`protectFactor` 1.25) and the runner hunted (`runnerFactor` 1.5).
- **The hold is a race.** The Empire estimates when the Rebels would finish (`IAImperialPlan.rebelFinish`: the core run on the Rebels' situation as the Imperial view shows it, kept as `ctx.rebel`, with the Rebels' own weights). The hold's deadline is that finish, so its chance is the Rebels' finish less the round limit; every other Imperial step must be done by then too, and at least this round. Endings that are only a hold (Breaking Point, Under Siege) are left out: there the clock is the Rebels' threat.
- **The priority target is the Rebels' runner** (`IAImperialPlan.runner`): a Rebel figure carrying a mission token, else the one nearest the way out once nothing is left to take, else the one with the fewest rounds to the Rebels' next step. It is the objective `hunt:runner` and the plan copy's `focus`. Every Imperial attack on it gains `steerFocus` 8 a point of expected damage, whatever the group's task (`IASituation.focus`).
- **Templates added:** `hunt:<goal>` (the runner first, with the guards) for a hold or every-hero-wounded goal; the S3 ones stay. A guard on the Rebels' way out is marked `block` and stands on the exit (the runner lets a figure escape from on or next to it, so one figure only narrows it).
- **The Empire's own objectives:** a `control` rule's targets are stand jobs for the Imperial side (Under Siege's capture sites), and a site the Empire has secured is done (`IASituation.imperialView` lists them as `secured`, public facts). The intent pulls a group onto the very square (`steerHold` 12).
- **Two option fields only the Imperial floor sets** (`hold`, `chase`), so the Rebel floor's terms are as S4 measured them. `steerChase` is 1 a space towards the figure a hunt names.
- **Core weights for the Empire** (`IAImperialPlan.CORE`): `risk` 0.1, `stepTempo` 2, `partial` 0. With `partial` 3 a hold that ran out just after the round limit scored about three times one that ran out before it.
- **Separation:** the Imperial plan is checked again now that it steers: a marker planted in every Imperial plan reaches the Imperial view and no Rebel seat's view or `rv.team`, no table of it is reachable from a Rebel view, and a deliberate leak into `rv.team` is caught; the Imperial planner plans with the whole match trapped from `IASituation.imperialView` alone, and a planner handed the live state is caught (`test/ia-separation.lua`). The paired test (3) uses the S5 planner.
- **Measured** offline in Fengari (`test/bench/ia-plan-run.lua`, its new seventh argument `plan`), the same seeds for the plan Empire and the floor Empire. Against the plan Rebels (two Rebel Buddies, `plan=true`), Imperial wins:

  | Mission | Seeds | Plan Empire | Floor Empire | Decided differently (plan to floor) | Lower 95% bound |
  |---|---|---|---|---|---|
  | Aftermath (Fenn, Gaarkhan) | 1 to 40 | 8 | 4 | 12 (8 to 4) | 39.1% |
  | Aftermath | 5001 to 5040 | 11 | 5 | 16 (11 to 5) | 44.4% |
  | A Simple Task (Jyn, Gaarkhan) | 1 to 40 | 4 | 6 | 6 (2 to 4) | 9.7% |
  | A Simple Task | 5001 to 5040 | 8 | 4 | 8 (6 to 2) | 40.9% |
  | Target of Opportunity (Jyn, Gaarkhan) | 1 to 40 | 40 | 40 | 0 | none |
  | Target of Opportunity | 5001 to 5040 | 40 | 40 | 0 | none |
  | The three together | 1 to 40 | 52 | 50 | 18 (10 to 8) | 33.7% |
  | The three together | 5001 to 5040 | 59 | 49 | 24 (17 to 7) | 50.8% |

  So the plan Empire does **not** pass the paired method against the plan Rebels: the first seed set is 10 to 8, and only the confirmation set clears 50%. Aftermath leans its way on both sets (19 to 9 over 80 seeds, 49.3%); A Simple Task goes one way and then the other; Target of Opportunity is held either way, as before. Against three scripted Rebels (the S0 party, Fenn, Gaarkhan and Diala) the Empire's own endings come within reach:
  - **Breaking Point:** 10 of 20 against 0 of 20 (seeds 1 to 20; 10 to 0, lower bound 72.2%) and 6 of 20 against 0 of 20 (seeds 5001 to 5020; 6 to 0, 61.0%). Caches destroyed: 5 in 10 games, 4 in 8, 3 in 2 (the floor: 3 at most).
  - **Under Siege:** 18 of 20 (seeds 1 to 20) and 7 of 10 (seeds 5001 to 5010), against 0 of 20 for the floor (S0) and 0 of 10 here. The runner counts a site every round it is held, which the rules don't (an open contradiction); counting each site once, as the plan does, 15 of the 18 and 6 of the 7 still had four different sites.
  - **Planning time per decision** (Fengari, against 2 s): Aftermath median 0.36 s, worst 1.09 s; A Simple Task 0.41 s, 0.70 s; Target of Opportunity 0.28 s, 0.98 s (each over both seed sets, about 900 to 1,100 decisions); Under Siege 0.36 s, 0.86 s (528 decisions); Breaking Point 0.19 s, 0.34 s (727). The test's worst of three on Under Siege, the largest map, is 0.3 to 0.65 s.
  - **The scenario bars:** Under Siege's provisional 6 of 20 is passed with the plan (18 of 20) and left at 6, because the runner's count flatters it. A Breaking Point bar is added, provisional, at the plan's 10 of 20. `ia-scenarios.mjs` still plays only the floor Empire (`--empire plan` is refused by `ia-bench.mjs`'s `checkPlayers`), so both fail there until that is built.
- **Not built:** threat banking and trigger timing (S5b's timeline), reinforcement placement by the plan, activation order from `plan.order`, opponent reads (S6), tuned weights (S11).

### 1.4 How each game fits

**Imperial Assault** is the full example (sections 2 to 4 and the notes). Both sides plan: the Rebels over objective chains with a hard round limit, the Empire over holding that clock and its own endings.

**Flamme Rouge: energy, drafting and timing.**
- **Pieces:** the seat's Rouleur and Sprinteur. Their decks are their capability: which cards are left, in the deck and the recycle pile, and how many exhaustion cards each holds.
- **The plan is an energy schedule:** for each rider, which cards to spend over the rest of the race, so that the run-in starts with enough high cards to finish. Today's `runIn` and `holdFrom` thresholds become outputs of the plan, worked out from the cards actually left and the squares to go, instead of fixed numbers.
- **Features:** climbs cap a card and break the slipstream, descents raise it, and gaps decide slipstream. The adapter gives the floor a landing-square and slipstream preview for each card, the missing piece the model benchmark already named (`docs/model-benchmark.md`).
- **Team:** the two riders share the plan. "Protect the Sprinteur": the Rouleur leads at a pace that keeps the Sprinteur in its slipstream and out of the wind, spending the Rouleur's cards so the Sprinteur saves its own.
- **Evaluation:** the chance that the seat's best rider crosses first, estimated with short rollouts on the existing rules engine (`test/bench/fr-bench-engine.lua` shows it is cheap) against the opponent model.
- **Opponent model:** positions, cards revealed each round and exhaustion taken are public. Tendencies: when this person starts sprinting, whether they follow a breakaway.
- **Clock:** squares to the line against the cards left; re-planned every round after the reveal.

**As built in S9 (17 November 2026).** The adapter and planner are `tts/flamme-rouge/strategy.lua` (`FRStrategy`), run on the Node side by `src/fr-strategy.js` (one Fengari state per seat) and wired into the floor in `src/flamme-rouge.js` behind the optional `plan` setting, off unless set. Details, results and limits are in [the Flamme Rouge notes](flamme-rouge.md#buddys-strategy-the-planned-player). Where it differs from the design above and from the core's contract:
- **The core's plan search and event simulation aren't used.** Two riders and three templates fix each template's roles, so there is nothing to assign, and the core's margin curve can't see slipstream or exhaustion. The adapter supplies `pieces`, `objectives`, `features`, `clock`, `templates`, `steer`, `observe` and `explain` (there is no `rate` or `cover`); `StrategyCore.situation`, `intents` and `steer` are used as they are. Each template is scored instead by rollouts: its chance that the seat's best rider crosses first.
- **A template is an energy schedule:** for each rider, the value it holds back (its top card) and the run-in, which is the held cards' total plus `alpha` squares a held card (a held card isn't always in hand when it is wanted). Sit in and sprint: `alpha` 3 for both. Protect the Sprinteur: the Rouleur 6 (it spends first and sets the pace), the Sprinteur 2 and follows (it picks the card that lands it right behind its teammate). Breakaway: the Rouleur plays its biggest card every round, the Sprinteur follows. With the full decks this gives 30 and 36 squares, close to the tuned rules player's 30 and 34, and it shrinks as the held cards are spent or recycled. Once a run-in starts it stays started.
- **Rollouts use a lean copy of the engine's round** (`FRStrategy.simRound`), because the engine's own round costs about 0.35 ms in Fengari, so a rollout to the line would cost about 5 ms. The test checks it against `FR.resolveRound` on 3,000 random rounds, climbs, descents, crossings and slipstreams included. The preview uses the engine itself.
- **The opponent model** is sit in and sprint, worked out from the other team's cards still to come: their decks, plus the exhaustion cards they took, less the cards they revealed. All of that is public. Their order is shuffled in each rollout, so their hand and deck order are never needed, and the view doesn't hold them anyway. Tendencies (section 5) aren't modelled.
- **The seat's own draw pile** is worked out from its memory of the cards it revealed. With a round missing from that memory, it is fitted to the count the view gives, dropping the lowest cards first.
- **Plans switch** only when another template's chance is `switchMargin` (0.1) better as a share. The plan's `score` is the chance in percent, so the core's "of at least 1" floor is one percentage point.
- **The steer term** for a card is 100 times its chance from the rollouts (one point a percentage point), plus 1 times the intent's weight if the schedule picks it. The floor adds a point for its own pick, made with the plan's run-in and hold-back instead of the fixed `runIn` and `holdFrom`.

**Horrified: co-op threat juggling and the item economy.**
- **Pieces:** the Buddy heroes, with their action counts, special abilities, Perks and the items they hold. Every seat is a teammate and everything is public, so one team plan covers every Buddy hero, and proposes to the people.
- **Objectives:** each Monster's task steps, then its defeat (item strength by colour), Villagers home, and Terror kept down. The graph form fits: the Mummy's defeat needs its tablet task done; Dracula's needs the coffins.
- **The item economy as part of the plan:** items are resources assigned to objectives. The plan says who collects which colours and when the share action moves them, which replaces `focusOf`'s seat-order split and the fixed `reserveItems`.
- **Threat juggling:** the clock is Terror and the Monster deck. Each Monster gets an expected threat for the next Monster phase from the public Monster cards and where Villagers and heroes stand, and the plan spends actions where they lower the expected Terror most, alongside progress. This is where today's players lose: about two thirds of losses were to Terror around round 22 (`docs/horrified.md`).
- **Opponent slot:** there is no opposing player. The same slot holds a threat model of the Monster deck from public information.

The frame is the same in all three: pieces with profiles, an objective graph, features, a clock, an opponent model, plans of assigned tasks, an evaluation that values objectives and time, and intents the floor reads. What changes is only the adapter.

## 2. Per-piece tactics: role profiles

A **role profile** is derived from the rules data, not written by hand for each unit. The adapter computes a small vector of axes for each piece (IA: durability, damage at range bands, object work, tests, reach, support, control, burst), each from the unit's numbers and abilities through the rules code that already exists (`IAEval` for damage, the attribute dice for tests, the ability effects in `rules.lua` for support and control). Roles are the top axes relative to the rest of the side: tank, striker (melee or ranged), sniper, support, controller, runner, breaker, screen, hunter.

- **What changes a profile.**
  - Class cards and items add to the axes their effects touch: flat damage and pierce to object work, health to durability, movement to reach, actions or rerolls for others to support.
  - Exhausted cards drop out until the status phase, so each piece has a "now" and a "fresh" profile.
  - Surges don't change a role, but the profile records which surge abilities matter for which job (pierce for a breaker, Stun for a controller), for the plan's rates; the floor already spends surges well.
  - The wounded side lowers speed, endurance and attributes and removes healthy-only abilities, and the profile is recomputed.
  - Strain near endurance lowers the axes that cost strain until the hero rests.
- **How a role changes play.** The plan assigns tasks by rate, and the role decides how a task is steered: a sniper's `screen` holds a far post with sight and no melee reach; a tank's `screen` stands in the doorway next to the hurt partner; a runner's `work` takes the walk with least danger; a controller's `support` stuns the figure most threatening the runner.
- **Unit data that isn't modelled** (an ability with `implemented=false`, an item with no rules yet) contributes nothing to the profile and is listed in the plan's explanation as unknown, so a person can see what Buddy isn't counting.

The IA examples for every Core hero and every Imperial group are in [the IA strategy notes](notes/imperial-assault-strategy.md). The same derivation gives Horrified heroes a profile from their action count, ability and Perks, and Flamme Rouge riders one from their decks.

## 3. Team coordination without leaks

### Who shares a plan
A **team** is every seat on one side: IA's Rebels (heroes and allies), all of Horrified's heroes, one Flamme Rouge seat's two riders. One planner runs per team, not per seat. Each Buddy seat reads the team plan and its own seat view; people on the team hear it in chat.

- **Allied Buddy seats** share roles, focus targets, who takes the objective and combos such as Gideon's Command on the hero about to hit the bottleneck, or Diala's reroll for Fenn's attack. Activation order is part of the plan where the side chooses it.
- **The Empire** plans its groups as one team: the Officer's Order on the figure that gains most for the plan, bodies on the terminal the Rebels need next, the E-Web on their lane.
- **Opposing seats share nothing.** Not the plan, not the opponent model, not memory.

### Where the team plan lives
- **Offline (`IAMatch`):** the match holds one planner per side, each with its own state: `m.plans.rebel` and `m.plans.imperial`.
  - The Rebel plan reaches each Rebel player as `rv.team`, a deep copy, added by `IAView.rebel(state, tracker, {team = ...})` beside the existing `own`, `partners` and `declined`. It sits beside `rv.secret`, the slot already reserved for what the Rebels keep to themselves.
  - The Imperial plan reaches the Imperial player inside `view.hidden.plan`, with the reserves and unrevealed events.
  - Each planner reads only its side's view: the Rebel planner `IAView.rebel` of the side; the Imperial planner `IAView.of(match, 'imperial')`.
- **Live:** the planners run on the Node side (section 9), one worker per side with its own Lua state, so the two sides' plans live in different interpreters. The table agent stores the latest intent per side (`st.intent.rebel`, `st.intent.imperial`) only to hand it to that side's floor player, and never puts either in a public view or in another side's seat view.
- **Memory:** the team plan isn't kept after the mission. What is learned (section 5) is kept per play group and per side.

### Extending the separation tests
`test/ia-separation.lua` already traps every Imperial secret, including a planted Imperial plan, while the Rebels decide. It gains:
1. **The Rebel team plan trapped** while the Empire decides and plans: any read raises.
2. **The Imperial plan and the planner's memo trapped** while the Rebel planner plans, as well as while the Rebel players choose.
3. **Paired plans.** Two matches that differ only in one side's hidden information (the Imperial reserves and events; the Rebel team plan) give the other side the same plan and the same choices, move for move.
4. **Reachability.** No table of the Rebel team plan is reachable from an Imperial view, and the reverse.
5. **Separate planner state.** The two planners share no table, and each planner's memo is keyed by side like `IAEval.use`.
6. **Opponent model from public facts only.** Paired matches that differ in hidden information give identical opponent models.
7. **Memory per side.** The memory loader for a Rebel seat can't open the Empire's tendencies file and the reverse (a path check plus a paired test).

### With a human teammate
Buddy proposes, the person decides, and Buddy adapts.
- **Proposing.** At the start of a round, and when the plan changes, the Rebel Buddy says the plan in one or two lines in table chat, privately to the Rebel colours (`to`), never to everyone, so the Empire's seat can't read it: "Plan: Mak takes the terminal, I keep the Officer off him. The door needs the Saboteurs, so the Cell comes first. Six rounds; we need the Cell by round 3."
- **Stated intent.** The suggestion matcher in `docs/table-chat.md` maps words to legal moves; it gains plan-level words: objective names ("terminal", "door", "core", "Cell"), tasks ("cover me", "heal", "I'll take X") and figures. A clear statement fixes that person's hero's task in the plan, and Buddy re-plans its own heroes around it. An unclear one gets a question, as today.
- **Observed intent.** A person's hero that has moved towards the same objective for two activations is taken to be working on it, and the plan treats that as fixed until it sees otherwise.
- **Declines** are kept at plan level (`declined`), like move proposals, so a refused plan isn't proposed again that round.
- **Limits.** At most one plan line a round unless asked ("buddy plan", "why?"); quiet in a guided game unless asked.

### What a games master Buddy may know
Buddy as the Empire is also the games master, which in this game means:
- **It may know** what the Imperial player knows in the real game: the mission's hidden events and setup (the campaign guide is the Imperial player's), its reserves, its hand, agenda and class cards, and the Imperial side of the campaign record. The runner knows everything because it runs the rules; the Imperial player and planner see only the Imperial view.
- **It may not know** the Rebel team plan, a Rebel Buddy's memory or anything the Rebels say privately to each other. It may read what Rebels say in public chat, as a person at the table would; `readTableTalk` turns that off.
- **It explains** rules and narration from the public view only (as `TableChat` does today). It may reveal its own plan in a debrief after the mission, when nothing is left to protect.

Section 4 sets out how it plans with that knowledge, and the GM sheet that shows it.

## 4. The games master: planning the whole mission

Asked for by Joel on 2026-11-17. The Imperial player is the games master, so its plan is built around the mission's Imperial-only information, not just the board. Today `IAImperial` gets some of it through `view.hidden` (reserved groups, unrevealed events, the deployment cards in hand) but scores one choice at a time, and spends threat greedily each status phase.

### The mission timeline
The Imperial adapter reads the mission script (`tts/imperial-assault/missions/<id>.lua`, our own paraphrase of the guide) through the Imperial view into a **timeline**: what can happen, what sets it off, and what it brings.

| Part | From the mission script | Target of Opportunity |
|---|---|---|
| Objectives as the Empire sees them | the endings, including those an event reveals (`hidden=true`) | hold to the end of round 6, or wound every hero |
| Triggers | each event's `when` (a door opened, an interaction passed, a round reached, a figure defeated, heroes entering an area) and its effects | the Cell door opening frees the Saboteurs; the archive door opening deploys the reserved Royal Guards at the red point, with an offer to pay 2 threat for an immediate move and attack |
| Reserves and arrivals | `setup.reserved`, deploy effects and their points | Royal Guards, held until the archive opens |
| Pressure | the threat level and threat gained each round, the round limit, optional deployment | threat level 2 a round; six rounds |
| Rebel routes to each trigger | walking distances from the heroes (public), and the Rebel plan as the board shows it (section 5) | how many rounds until the tech hero reaches the terminal, and until anything can hurt the archive door |

### Planning across the whole mission
The Imperial plan is a plan over the timeline as well as the board. Its templates gain mission-wide parts:
- **Spending threat ahead of a known trigger.** The threat plan becomes a budget across rounds: it banks what a known trigger will want (Target of Opportunity: 2 threat kept in hand from the moment the archive door could fall, for the Royal Guards' immediate attack) and spends the rest where the Rebels' next step is. Today's `holdThreat` (0) becomes an output of the plan.
- **Timing triggers.** The plan estimates when the heroes will set off each trigger and prefers board positions that make it fire at the worst moment for them: late in the round after the heroes have activated, so arriving figures act first; or when the heroes are strung out and an arrival lands among them. Within the rules this is holding (making a trigger costly to reach until the Empire is ready) and baiting (leaving a trigger's route open when its effect favours the Empire).
- **Placing for arrivals.** Before a reserve arrives, figures already on the map move to screen its arrival point and the lane from it to the Rebels, so the two converge, and never stand on squares the arrival needs.
- **The pressure curve.** The plan paces itself to the mission's intended pressure: harassment early, the trigger in the middle, the clock at the end. The fair games master setting (section 6) decides how hard it presses.

### The GM sheet
A paraphrased view of the Imperial-only mission information plus Buddy's current Imperial plan. The mod has no Campaign Guide pages (its GM-only bag holds Jabba's Realm pieces, and its Maps bag holds 2D tiles for unscripted missions), so the sheet is drawn from Buddy's own paraphrased mission scripts.
- **What it holds:** the endings still hidden; each trigger with what sets it off and what it brings; the reserved groups and when they arrive; the threat in hand and the threat budget; the pressure the mission intends by round; and Buddy's current Imperial plan in a few lines (goal, assignments, what it is saving threat for, which trigger it is timing).
- **Built only from the Imperial view** (`IAView.of(match, 'imperial')`, the table's Black seat view) and the Imperial plan. The text comes from the mission script's own `text` fields, already in our words.
- **Where it shows.**
  - On the table, in a hidden zone on the Imperial side, visible only to Black, and only when the seat that may see it is the one sitting there: a person playing the Empire, or Joel watching an all-Buddy run. While any person sits at a Rebel seat, the sheet isn't laid out on the table at all, since Black is then Buddy and nobody there needs it. It is taken away if a person takes a Rebel seat.
  - In the Buddy window and on the settings page, only when no person plays a Rebel seat (an all-Buddy run to watch) and plans are shown (`--show-plans all`).
  - Never in a Rebel seat view, a Rebel Buddy's context, public chat, the board of buttons or the public view.
- **When a line becomes public.** Each line is tied to the event or ending it describes. Once the mission reveals it (the tracker reports the event fired or the ending `revealed`), the line moves to the public part and may be said in chat or explained. Until then it stays on the sheet.
- **After the mission,** the whole sheet, plan included, can be shown as a debrief.

### Separation for the GM sheet
Added to section 3's tests:
1. **Built from the Imperial view only:** the sheet builder is given the Imperial view and the Imperial plan, nothing else; a paired test shows two matches that differ only in the Rebel team plan give the same sheet.
2. **Never seen by the Rebels:** a marker planted in a hidden event's text appears in the sheet and in no Rebel seat view, Rebel Buddy context, chat context, board entry, public view or Buddy-window line while a person plays a Rebel seat (a string search across every output of a played mission).
3. **Revealed only by the mission:** the marker's line appears in public output only after its event fires.
4. **Placement:** on a fake table, the hidden zone and the sheet's objects exist only when allowed, and are removed when a person takes a Rebel seat.
5. **Node:** the window and the settings page show the sheet only in an all-Buddy run with plans shown.

### Games master roles in the other games
- **Horrified:** no player runs the Monsters; the Monster deck does. Where the rules give the players a choice in the Monster phase (for example which hero a Monster strikes when several qualify), it is a team choice for the heroes, already in `chooseDecision`. There is no GM plan, and no GM sheet: everything is public.
- **Flamme Rouge:** no games master.
- **Later games** with a games master or a narrator (expansion campaigns for Imperial Assault, ISS Vanguard) use the same three parts: a timeline read from their scripts through the GM's view, a GM plan over it, and a GM sheet with the same rules on where it shows.

## 5. Opponent modelling

Two parts, both built only from what the seat may see.

### Reads: the current position
Computed each time the situation is built, from public information. They adjust the evaluation and the floor's weights, with bounded effect.

| Read | IA example | Exploited by |
|---|---|---|
| Low health, wounded | a wounded hero is one good hit from withdrawing | the `hunt` task; focus fire; Executioner-style cards valued up |
| Strain near endurance | the hero can't push or pay for abilities; likely to rest | Subversive Tactics cards (`exploitWeakness` after a rest); hunters close in |
| Exhausted cards | Quick Draw already used this round; `takeCover` exhausted | act now in that hero's sight; attack the hero whose defensive card is down |
| Defence dice | white-die heroes take more from the same attack | target choice; the Nexu's bleed on a white die |
| Sight lines and cover | a hero in the open with no blocking terrain | the E-Web's lane; a Rebel sniper's post |
| Isolation | a hero with no friend within 3 spaces | the Nexu's Pounce; Trandoshans |
| Who has acted | an Imperial group already activated can't react this round | the Rebels move past it |
| Stated plans | a Rebel says "I'm going for the terminal" in public chat | the Empire screens the terminal (with `readTableTalk` on) |
| The board shows a plan | the hero with tech dice walking to the terminal is the runner | the Empire's priority target |

For the Rebels reading the Empire the same table holds: groups already activated, threat in hand (public), the Officer alive or not, where reinforcements can arrive, the E-Web's lanes, Royal Guards next to what they protect.

### Tendencies: learned over a session or a campaign
- **What:** small counters with decay, about how a play group plays. IA: how early the Rebels go for terminals, whether a person rests below half health, whether they split up. Flamme Rouge: how many squares out this person starts sprinting, whether they chase a breakaway. Horrified has no opponent; the group's own habits (cautious or bold) can tune how much the team plan asks of the people.
- **From public history only:** the game's `history.jsonl` already records public moves. Nothing from a hidden hand, deck or plan is ever counted.
- **Kept per play group, per game, per side:** a game memory part `tendencies-<side>` under the play group (IA's `campaignGroup` is the first play group). A seat reads only its own side's file. Two Buddies on the same side share their side's file; opposing sides never do.
- **Bounded:** a tendency moves an estimate by at most a set fraction (say 20%), so a wrong read can't wreck a plan. A tendency starts at drafted trust (`docs/game-memory.md`) and is used only once it has enough observations.
- **Shown:** the settings page lists what Buddy has learned about the group, and the player can clear it.

### As built in S6 (18 November 2026)
The shared model is `tts/strategy/opponent.lua` (`StrategyOpponent`), the IA reads are `tts/imperial-assault/strategy/reads.lua` (`IAReads`), and the tendencies are `src/tendencies.js`, kept by `src/learnings.js`. Contracts: [the core README](../tts/strategy/README.md#the-opponent-model-s6) and [the IA strategy README](../tts/imperial-assault/strategy/README.md#reads-of-the-other-side-s6). Since 23 November 2026 both IA team plans can plan with the reads, offline and off by default (the last two bullets below). Where it differs from sections 3 and 5:
- **Only public views are read.** A game half turns a seat's view into its public part, and a view it can't read as public is refused. For IA, the Empire's model reads `IAReads.publicView(match)` (the Rebel-shaped public view, with nobody's own heroes, team plan or secret); an Imperial view, which holds the games master's secrets, is refused outright. So the Empire's model never uses what only the Empire knows, such as which figure holds The Spice Job's keycard.
- **The reads built** are what the other side is going for and who leads on it (the runner), and each of their figures: low, wounded, strained, alone, already activated, and for a low hero the chance it rests. Sight lines, defence dice, exhausted cards, threat and stated plans from chat (the rest of the table above) are not read yet.
- **Going for** is scored per figure: the spaces it walked towards an objective of the other side's graph over the last four snapshots, plus 3 if it stands within 2 spaces. Each figure counts for its best objective only, so heroes walking on the Cell read as the Cell door (which frees the Saboteurs), not the Archive door they also near.
- **Facts come from public snapshots, not from `history.jsonl`.** The Lua game half compares one public snapshot with the next and gives facts about the other side only: `progress`, `fight`, and at the round's end `rest` or `press`, `apart` or `together`. Node learns them with `learnGame`. Reading `history.jsonl`'s action records is left for S7 and S11.
- **The IA tendencies** are `objective` (progress against fight), `rests` (rest against press) and `splits` (apart against together), each bounded at 20%. Each game's counts are scaled so one game adds at most 10 observations, earlier counts decay by 0.8 a game, and a tendency is used once it has 5 observations. A fact keeps only its kind, side and round; one marked hidden or private, of a kind the game doesn't list, or about the learner's own side is dropped.
- **Storage:** one learned part per side, `tendencies-<side>` (trust drafted), holding every play group's state for that side, not one part per group (part ids are short and flat). A seat's store (`tendencyStore(memory, {group, side})`) is bound to one side's file and one group, with no call that names a side. `forgetGroupLearnings(memory, group)` clears both sides for one group; `--reset-learnings` clears them all with the other learned parts. The digest a table gets holds no group name.
- **Separation tests 6 and 7:** 6 is in `test/ia-separation.lua` (a whole game with both sides' secrets, plans and planner memos trapped while both models read; paired worlds differing in either side's hidden information, plans included, give identical models; The Spice Job's keycard swapped gives identical models; a Rebel seat's own view gives the public view's model; Imperial views are refused). 7 is in two halves: on the Node side in `test/tendencies.test.js` (each store's file is its side's, a read of the other side's file raises while a seat loads and learns, and two homes differing only in the Empire's file give the Rebel seat the same digest), and in `test/ia-separation.lua` (a model refuses the other side's digest, and the two sides' models and memos share no table).
- **The hook** is `IAReads.forPlanner(planner, publicView)`, beside `IARebelPlan.update`; `StrategyOpponent.bias(model, id)` and `adjust(model, name, estimate)` are the bounded adjustments. Measured in Fengari: a first read of Target of Opportunity about 0.3 s (building the other side's graph), a read after a move about 6 ms.
- **Wired into the plans (23 November 2026).** Neither S5 nor S7 took it: a step of its own did, since S4 was merged before S6 (the ruling is in `project_memory/operations/contradictions.md`). `IAMatch.new{reads=true}` (or `'rebel'` or `'imperial'` for one side; off by default) has the offline match call `IAReads.forPlanner(planner, IAReads.publicView(match))` before each plan update, for each side's planner. The reads change the plans only, by `StrategyOpponent.bias` (1 to 1.2); the floors are unchanged. The Empire values a guard on the step the Rebels are read as going for `b` times more, and that guard's hold factor `f` becomes `1+(f-1)b`; the read runner is its priority target after a token carrier and an escaping hero (why `'read'`), and the runner hunt is worth `b` times more. The Rebels count a step the Empire is read as guarding as `b` times slower, and a hunt as faster by 1 plus 0.2 times the share of its targets read as low or isolated. A changed read (top objective or runner) re-plans. Where this differs from the reads table above: the Rebels get no floor focus on low or isolated targets, only the plan-level hunt factor; the plans read `IAReads.publicView`, not each seat's own view; and the offline match loads no tendencies. Tests: `test/ia-plan-reads.lua`, and separation test 8 in `test/ia-separation.lua` (both models built with every secret, plan and memo trapped; each model's planted marker reaches only its own side's views; the models share no table; a deliberate leak into `rv.team` is caught).
- **Measured** (paired, `test/bench/ia-plan-run.lua` with its new eighth argument, two Rebel Buddies on the plan against the plan Empire, seeds 1 to 40 and 5001 to 5040 on Aftermath, A Simple Task and Target of Opportunity): Rebel wins 141 of 240 with the reads and 141 without (2 games decided differently, 1 to 1, lower 95% bound 9.5%); Imperial wins 111 and 111 (42 decided differently, 21 to 21, 35.5%). Neither side gains, so the setting stays off and nothing was tuned to pass; the table per mission is in [the IA strategy README](../tts/imperial-assault/strategy/README.md#planning-with-the-reads). Worst planning decision with the read, with ten games running at once: 1.95 s for the Empire (1.05 s without) and 1.55 s for the Rebels (0.67 s without), against 2 s; the first read, which builds the other side's graph, is most of it (worst 1.08 s).

## 6. Adaptive difficulty: playing to the table

Asked for by Joel on 2026-11-17. A game should be fun: Buddy should be neither too strong for the players nor a pushover. Difficulty is a first-class part of the strategy layer for every game, and it includes the fair games master setting: one model, not two.

### Reading skill from what Buddy may see
A **skill model** per play group, kept in game memory, built from:
- **Outcomes and margins:** who won and by how much (IA: objective progress, rounds spare, heroes' health left; Flamme Rouge: squares between the riders at the line; Horrified: Terror, Monsters left and the deck left at the end). Close games and blowouts are told apart.
- **Choice quality:** for each person's decision, Buddy scores that person's legal options with its own floor evaluation and records where the choice fell: how often it is at or near the best, and the regret when it isn't, sorted by kind (tactics: attacks and moves; objectives: progress towards a goal; resources: strain, threat, cards, items).
- **Pace:** how long decisions take, and how much help is asked for ("help", "what should I do?", the guided mode).

What it may use:
- **Only what is public or the person's own.** A person's options are scored from information that person had: in IA the board is public, so a Rebel's options are scored from the public state; in Flamme Rouge the hand is hidden until both cards are revealed, so only what the revealed card did against the public position counts (sprint timing, drafting), not a comparison with the cards the person held.
- **Never across opposing seats unfairly.** The skill model is computed from public information by a scorer that belongs to neither side, and what reaches an opposing Buddy is coarse: one skill estimate and the kinds of mistake, never a plan, a hand or a chat line it couldn't see. It never uses one seat's secrets to tune another seat.
- **Kept per play group and game,** as a game memory part `skill` under the play group, with the evidence counts the tuners use. A person can see and clear it on the settings page.

### The difficulty controls
One **difficulty value** per Buddy seat, from 0 (easiest) to 1 (full strength). The shared core turns it into general controls, and each adapter maps those to its own. Easing is believable and in character, not random blunders:
- **Planning depth:** fewer templates considered and a shorter horizon at low difficulty; model planning (section 7) only near the top.
- **Second-best plans:** below full strength, the plan chosen is the best one within an ease margin that is also the most natural for the role (a straightforward advance rather than the cunning trigger timing), picked by a fixed rule, not a dice roll. The players stay without a random function, as now.
- **Softer focus:** spreading attacks rather than finishing the weakest hero; less weight on the last-hero bonus.
- **Forgiveness:** not punishing a mistake of a kind the skill model says the person is still learning (a hero left in the open by someone new to sight lines), while still punishing it for a group that knows better.
- **Thinner resource use:** spending less threat, saving fewer cards for the sprint, holding fewer items back.
- **Teaching while easing:** when it eased off, Buddy can say afterwards what it would have done ("I could have pounced on Diala there; she was alone"), in teaching or guided games and on request.
- **At the top:** full strength is the tuned weights, full planning, trigger timing and model planning where a model is available.

Each adapter maps the value to its controls:

| Game and role | Controls |
|---|---|
| IA, Empire and games master | focus of fire, the last-hero bonus, threat spending and banking, trigger timing and baiting, how hard it places for arrivals, plan depth, model planning |
| IA, Rebel teammate | initiative: how much it leads the party (proposes plans, takes the key task) or follows the person (waits, supports, leaves the objective to them) |
| Flamme Rouge | sprint timing (the energy schedule's precision), use of the slipstream preview, how hard it protects its Sprinteur |
| Horrified (co-op) | not how hard it plays but how much it carries: how often it proposes plans and advice, whether it takes the key Monster task or leaves it to the person |

### The fair games master
The games master's behaviour is part of the same scale. Below **brutal**, the Imperial Buddy plays as a fair games master: it presses to the pressure the mission intends, times triggers as a good GM would, and doesn't hunt the one hero a new player has left exposed. At **brutal** it maximises. The GM plan (section 4) reads the difficulty value for how hard it banks threat, times triggers and focuses fire.

### The target is fun, not a fixed win rate
- **Aims:** close outcomes; a game decided near the end (the losing side still had a way to win in the last round or turn); and over a campaign or a session, a sensible win rate for the people (a target band, such as winning a little more than half their missions, set as a setting).
- **Adjusting:** slowly, between missions or games, in small steps towards the target, from the margins and the skill model.
- **In-game nudges:** only when a game is clearly lopsided (the projected margin is far outside the target for two rounds or turns in a row), by one small step, in either direction.
- **Never cheating:** no hidden rule-breaking and no fudged dice. The rules roll the dice; every choice is legal and checked by the rules; easing only ever picks among legal choices.

### Player control and openness
- **A setting:** `auto` (the default), or fixed `easy`, `normal`, `hard` or `brutal`, per game, on the settings page and as a start-up option.
- **Explained:** the settings page and "buddy, how hard are you playing?" give the level and why: "I've eased off on focus fire because the last two missions were lopsided."
- **Asked in chat:** "buddy, go harder" or "go easier" moves the level a step (and moves the auto target, so auto doesn't undo it).
- **Teammates:** in co-op and teammate roles, the scale is how much Buddy carries the team against letting the person lead, and the person can say "let me lead" or "take charge".

### Measuring it
- **Benchmarks at each level** against scripted players of different skill: the baseline scripted player, a deliberately weak one (the same easing controls applied to the scripted player, so the weak player is believable too) and a strong one (the planning player). Each cell reports win rate and the spread of margins.
- **Convergence:** simulated campaigns and sessions with `auto` against each scripted skill; the margins move into the target band within a set number of games and stay there.
- **Legality:** a property test over many positions in each game that every eased choice is one of the legal choices, and that no player draws a random number.
- **Separation:** a paired test that the skill model, and the difficulty it sets for an opposing Buddy, are the same for two tables that differ only in a seat's secrets.

## 7. Where models fit

The rules-based layer stays the floor: it lists the legal moves, picks one without any model, and checks every model answer. Models choose among options the rules have already built.

- **Plan selection.** A new question kind `plan`, built like `IAImperial.question`: the planner's best three to five plans as lettered options, each with its goal, assignments, expected finish and main risk in one line, and the planner's best as the rules answer. A letter that wasn't offered gives the rules answer. It is asked at the start of a round or after a trigger, never for every move, and the floor keeps playing on the current plan while the answer is awaited; an answer that comes after the plan is stale is dropped.
- **Campaign-level choices.** The existing `stage` questions (missions, upgrades, agenda) gain plan context: what the party's profiles lack ("no breaker for doors with block: a pierce weapon would fill it").
- **Explaining intent.** The plan's structured reasons are turned into words. Without a model, from templates; with a local model, worded by it and checked as chat replies are today (length, no em dashes, no hidden topics for an opponent). The content always comes from the plan; the model only words it.
- **Desktop assistants** answer the same lettered plan questions through the brain route (`docs/desktop-assistants.md`). An assistant's conversation holds its side's secrets, so it never speaks for an opponent in chat, as today.

### Explaining to people
Joel wants to understand what Buddy is doing and react to it.
- **In table chat** (privately to teammates): the plan at the start of a round, a line when it changes ("Change of plan: the door's down. Gaarkhan, the core."), and answers to "buddy plan" and "why?".
- **In the Buddy window:** the plans of Buddy seats on the person's own side. An opposing Buddy's plan is never shown while a person plays against it; it appears in a debrief after the mission. `--show-plans all` shows every side's plan only when no person sits on the other side (an all-Buddy run to watch).
- **Reacting:** "buddy, take the terminal instead" becomes a stated intent (section 3); "buddy, hold back" moves the plan towards safer templates for the rest of the round.

## 8. Measurement

### Benchmarks, both sides, every game
- **IA** (`test/bench/ia-bench.mjs`): `--rebels plan|floor` and `--empire plan|floor`, run as a matrix: floor against floor (today's numbers), plan Rebels against the floor Empire, floor Rebels against the plan Empire, plan against plan. It reports, per mission:
  - win rates with Wilson 95% intervals, as now;
  - **objective completion:** each step of the Rebel objective graph reached (Cell opened, door opened, core destroyed) and the round it was first reached;
  - kills and wounds, to show they no longer lead;
  - stalls, refused answers, and time per choice and per plan.
- **Horrified** (`hr-bench.mjs`): `--player plan` against today's heuristic, by Monster set; win rate, Monsters defeated, losses to Terror against losses to time.
- **Flamme Rouge** (`fr-bench.mjs`): the planned player head to head against the tuned rules player and against always-biggest.
- **Accepting a change** uses the tuners' paired method: the same seeds for both players, counting only games won by exactly one, kept when the lower 95% bound is above 50% and it repeats on confirmation seeds.

### Scenario tests
Deterministic, written first, each failing today for the reason this design gives:
- **Positions:** given a set position, the plan assigns the expected piece to the expected task. IA: with the Cell shut and Mak beside the terminal, Mak's task is the terminal test; with the archive door at 2 health and Gaarkhan beside it, Gaarkhan's task is the door and the floor attacks it.
- **Fixed-seed scenarios** with a bar: "In Target of Opportunity, two Rebel Buddies (Jyn and Gaarkhan) open the Cell by round 3 in at least 15 of 20 seeds, and destroy the data core in at least 8 of 20." The bar is set from the first measured plan run and only ever raised. (S4's run, 17 November 2026: the Cell 20 of 20, met; the core part reset to the measured 0 of 20, see the end of section 1.3.) Others from the 30-mission run: A Simple Task's formula carried out, The Source's officer led, Under Siege held by the Empire's plan.
- **Teamwork:** with a scripted person who states "I'll take the terminal", the Buddy's hero doesn't go to the terminal.
- **Separation:** the seven tests of section 3, the five GM sheet tests of section 4 and the skill model's paired test of section 6.
- **Difficulty:** the benchmarks, convergence and legality tests of section 6.

### Tuning into game memory
The strategy weights (`switchMargin`, the chance curve's slope, risk against tempo, intent weight, tendency bound) are named settings per game, merged over defaults and checked like `IAImperial.settings`, tuned with the existing tuner pattern and kept in each game's `settings` part. A tuned value is used only with the evidence counts the loaders already require.

## 9. Performance

The table already freezes when one Lua request takes 200 to 700 ms. Today the live IA players run inside the table's `view` request (`agent.lua`, `A.view`: the Empire's `suggest`, the Rebel Buddy's `rebelResult`), in MoonSharp, on TTS's frame. Planning must not add to that.

- **Planning runs on the Node side**, in a worker thread with its own Fengari Lua state for each side, using the same Lua files as the table and the benchmarks. One implementation, tested once, and the two sides are in different interpreters by construction.
- **When:** at the start of each round, and on a trigger, between activations. Planning never sits on the path of a move: the floor plays with the last plan it was given, or with none.
- **What crosses to Node:** a compact **board digest** for the side (figures with their squares, damage, strain, conditions and exhausted cards; doors, objects, tokens, round, threat; the mission id; the side's own legal list). The map is static and already on the Node side, so it isn't sent. The digest is built from the side's view, so it carries nothing the side may not know. Budget: under 30 ms to build and encode in MoonSharp, checked in Fengari as a proxy and once live.
- **What crosses back:** the intent per piece, a few numbers each, in a small `intent` request the table stores per side. The floor's extra cost is one term per candidate it already scores. Budget: no more than 10% added to a choice.
- **Budgets for the planner:** a plan within 2 s in Fengari for IA's largest missions, measured in the benchmark; Horrified and Flamme Rouge players already run on the Node side, so their planners cost the table nothing.
- **Rejected:** slicing the planner across frames inside TTS (coroutines in MoonSharp alongside the External Editor requests are hard to test and still compete with the frame); planning inside the `view` request.
- **Follow-on, not in this plan's scope:** moving the IA floor players themselves off the frame onto the Node side, which would remove the existing freezes. It belongs to ia-agent and should be measured first.

## 10. Phased plan

Each phase is one session, test-first: its acceptance check is written and seen to fail before the code. IA comes first. Ownership: `tts/imperial-assault/agent/` and `runner/` are ia-agent's; `tts/imperial-assault/player/` is ia-player's until its Target of Opportunity fix lands, so phases that touch `player/` wait for that merge. New folders (`tts/strategy/`, `tts/imperial-assault/strategy/`) are owned by the phase that creates them. Merges into the integration branch only when Joel says so.

| Phase | Owns (files) | Acceptance check (written first) | Model, effort | Depends on |
|---|---|---|---|---|
| **S0. Baseline and scenarios** | `test/bench/ia-bench.mjs`, `test/bench/ia-bench.lua`, new `test/bench/ia-scenarios.mjs` | the bench prints objective completion per mission (each step of the Rebel graph and its round); the scenario run reports today's Target of Opportunity failure (no Cell opened by round 3, no core) as a fail with that reason | Opus, medium | none |
| **S1. Shared core** | new `tts/strategy/core.lua`, `tts/strategy/explain.lua`, `test/strategy-core.lua`; one line in `src/run-lua.js` | on a toy game in the test: a two-step objective whose first step scores nothing on its own is planned first; with too few rounds left the plan switches to the faster objective; a 3% better plan doesn't replace the current one, a breaking trigger does; the bottleneck gets the piece with the best rate | Opus, high | none |
| **S2. IA role profiles** | new `tts/imperial-assault/strategy/roles.lua`, `test/ia-roles.lua` | every Core hero and Imperial group gets the top roles in the notes table; a card, an item, the wounded side and an exhausted card each change the profile as the notes say | Opus, medium | none (parallel with S1) |
| **S3. IA situation and objective graph** | new `tts/imperial-assault/strategy/situation.lua`, `test/ia-situation.lua` | for every Core mission, both sides' graphs are built from their own views, every Rebel ending has a reachable chain, and Target of Opportunity's graph is terminal, Cell, Saboteurs as enabler, door, core, with rates from `IAEval` (door 0 without the enabler) | Opus, high | S1, S2 |
| **S4. IA Rebel team plan and steering** | new `tts/imperial-assault/strategy/rebel-plan.lua`; `player/rebel.lua` (intent terms), `player/view.lua` (`team` copy), `player/match.lua` (a planner per side), `test/ia-separation.lua`, `test/ia-rebel.lua` | S0's Target of Opportunity scenario passes its bar; Aftermath and A Simple Task Rebel results no worse on the same seeds; separation tests 1 to 5 of section 3 pass | Opus, high | S3; ia-player's fix merged |
| **S5. IA Empire plan** (built 18 November 2026; results at the end of section 1.3) | new `tts/imperial-assault/strategy/imperial-plan.lua`; `player/imperial.lua` | the plan Empire beats the floor Empire against the plan Rebels by the paired method; Under Siege and Breaking Point Imperial wins reached; the Empire's priority target is the Rebels' runner in a position test | Opus, high | S4 (same files in `player/`) |
| **S5b. GM mission timeline and GM sheet** | new `tts/imperial-assault/strategy/timeline.lua`, `tts/imperial-assault/strategy/gmsheet.lua`, `test/ia-gm.lua`; the hidden zone with ia-agent in `tts/imperial-assault/agent/` | every Core mission's timeline is built from the Imperial view (triggers, reserves, pressure); in Target of Opportunity the threat plan banks 2 threat once the archive door can fall; GM sheet separation tests 1 to 5 of section 4 pass | Opus, high | S5 |
| **S6. Opponent model and tendencies** (done 18 November 2026, end of section 5) | new `tts/strategy/opponent.lua`, `tts/imperial-assault/strategy/reads.lua`, new `src/tendencies.js`, `src/learnings.js`, tests | separation tests 6 and 7 pass; reads match a table of positions; a tendency moves an estimate by no more than its bound; nothing is learned from a hidden field (a paired test) | Opus, high | S1; wired into both IA plans offline on 23 November 2026 by a step of its own (behind `reads`, off: no gain measured); live with S7 |
| **S7. Live IA: planner on the Node side** | new `src/strategy.js` (worker per side), `src/imperial-assault.js`; with ia-agent: the digest and `intent` requests in `tts/imperial-assault/agent/` | digest under 30 ms in Fengari for every Core mission; choice time with intent within 10% of without; a stale or missing plan plays as today; a fake table test shows each side's worker gets only that side's digest | Opus, high (ia-agent session for the agent files) | S4; ia-agent's play loop on the runner |
| **S8. Explaining and plan questions** | `src/table-chat.js`, `src/table-chat-games.js`, the `plan` question kind beside `IAImperial.question` in `tts/imperial-assault/strategy/`, `--show-plans` in `src/app.js` | plan lines go only to teammates' colours; a paired test shows the Empire's chat context unchanged by the Rebel plan; stated intent fixes a hero's task; a letter not offered gives the rules plan | Opus, medium | S4, S7 |
| **S9. Flamme Rouge adapter** | new `tts/flamme-rouge/strategy.lua`, `src/flamme-rouge.js`, `test/bench/fr-bench.mjs` | the planned player beats the tuned rules player head to head by the paired method; a slipstream preview test; the run-in starts from the cards left, not a fixed number | Opus, high | S1 |
| **S10. Horrified adapter** | new `tts/horrified/strategy.lua`, `src/horrified.js`, `test/bench/hr-bench.mjs` | the team plan replaces `focusOf`; win rate above today's on the Dracula and Creature cell and the random-Monster cells (paired); a smaller share of losses to Terror | Opus, high | S1 |
| **S11. Tuning and memory** | the tuners (`test/bench/*-tune.mjs`), `src/learnings.js`, the settings page | each game's strategy weights tune and save with evidence counts; the settings page shows them and the learned tendencies, and clears them | Opus, medium | S4 to S10 as each lands |
| **S12. Live checks** | none (a run and a report) | an all-Buddy Target of Opportunity and one with Joel as a Rebel beside a Rebel Buddy on the real table, with the TTS frame watched; what was checked by hand is recorded, since a live run can't be automated | Opus, medium, with Joel | S7, S8 |
| **S13. Skill reading** | new `tts/strategy/skill.lua` (choice quality from the floor's scores), new `src/skill.js` (the `skill` part per play group), tests | choice quality matches hand-worked positions in each game; Flamme Rouge scores only revealed cards; a paired test shows the skill model unchanged by any seat's secrets; it is kept and cleared per play group | Opus, high | S6 |
| **S14. Adaptive difficulty** | new `tts/strategy/difficulty.lua`; each adapter's mapping (`tts/imperial-assault/strategy/`, `tts/flamme-rouge/strategy.lua`, `tts/horrified/strategy.lua`); the setting and chat commands in `src/app.js`, `src/table-chat-games.js` and the settings page | every eased choice is legal (property test, every game) and no player draws a random number; at each fixed level the benchmark against weak, baseline and strong scripted players orders as expected; `auto` brings simulated campaigns into the target band; the level and its reason show on the settings page | Opus, high | S4, S5b, S9, S10, S13 |

S1, S2, S9 and S10 can run side by side (no shared files). S4 waits for ia-player's merge; S4, S5 and S5b run one after another because they share `player/` or build on each other. S6 and S13 can run beside the IA phases; S14 comes after the role, team and adapter phases.

## 11. Risks

- **The plan and the floor disagree.** If intent terms are too weak the plan changes nothing; too strong and the floor walks into fire to follow it. The intent weight is a named, tuned setting, and the scenario tests check both ends.
- **Rates are only as good as the rules.** Abilities marked `implemented=false`, items not yet modelled, and the readings still open in the tactics README feed the rates. The plan says what it isn't counting, and S3's tests cover every Core mission.
- **Some objectives are out of reach.** Target of Opportunity's door can't be hurt by three Core heroes without cards. A plan that values progress won't change that; it will find the enabler chain when there is one, and say so when there isn't.
- **Leaks through the new paths.** A plan, a digest, a chat line or a tendency file is a new way for one side to learn another's secrets. Section 3's seven tests, the per-side workers and the per-side memory files guard each.
- **Performance.** The digest and the intent request are new table work. Both have budgets measured in Fengari and once live (S7, S12).
- **Over-explaining.** Plan lines can become noise. One a round, private to the team, quiet in guided games.
- **The GM sheet is a list of secrets.** It is laid out only where nobody on the Rebel side could see it, built only from the Imperial view, and its lines go public only when the mission reveals them; section 4's tests check each path.
- **Difficulty that feels fake.** Easing that looks like blunders spoils the game as much as a crushing opponent. The controls ease in character, change slowly between games, and Buddy says what it eased when it teaches. A skill model built on too few games is held at drafted trust and moves the level only a small step.
- **Session collisions.** `player/` is busy; S4 and S5 wait. The new folders keep the other phases apart.
