# Imperial Assault: what each Core mission needs from the format (12 November 2026)

For the sessions drafting the Core missions. Read from The User's copy of the Core Campaign Guide, with the FAQ's corrections, in our own words. The format itself is `tts/imperial-assault/missions/FORMAT.md`; every item below maps to something there.

Detailed per-mission reading notes (setup, map tokens, every rule, event and ending, paraphrased) are in the library, outside Git: `X:\OneDrive\Games\Board Games\Star Wars Imperial Assault\TTS Buddy\mission-reads\<mission-id>.md`, with crops of the guide pages in `crops\`. Page scans are in `TTS Buddy\campaign-guide\pageNN.jpg`.

## Common to all

- **Side missions** (pages 6 to 23) all start with the Imperial player gaining twice the threat level and making an optional deployment: `setup.threatGain={threatLevel=2}`, `setup.optionalDeployment=true`.
- **Additional rewards:** almost every mission gives each player 1 XP, 100 credits per hero and the Imperial player 1 influence (`rewards`). Impounded and Wanted print none.
- **Imperial wins on side missions** mostly give 2 influence or an agenda reward card.
- **Crates:** most maps have four. No mission rule mentions them; the general crate rule applies (a hero takes one, draws a supply card, worth 50 credits at the end).
- **"All heroes wounded"** ends most missions for the Empire (`heroesWounded`). It is missing from Fly Solo, Sorry About the Mess and Homecoming, where a named ally's defeat ends it instead.
- **Elite groups** are printed in red. Unit ids: the regular one (`stormtrooper`), the elite with `Elite` (`stormtrooperElite`).
- **Attribute tests:**
  - "two Tech" means two successes (`test={attributes={'tech'}, successes=2}`); "Strength or Tech" is a choice of attribute.
  - Several missions say a Rebel figure (FAQ) rather than a hero may interact.
  - Elite non-hero figures pass a test once and regular ones fail (Rules Reference).

## Units the Core missions deploy that `IATactics.UNITS` does not have yet

Accepted by the checker as pending (`IAMission.PENDING_UNITS`) until the tactics session adds them, under these ids:
- **Imperial and Mercenary:** `royalGuardElite`, `royalGuardChampion`, `nexuElite`, `trandoshan`, `trandoshanElite`, `ig88`.
- **Villains:** `weiss` (General Weiss), `vader` (Darth Vader).
- **Heroes:** `jyn`, `mak`, `gideon`.
- **Allies:** `han`, `luke`, `chewbacca`, `rebelTrooper`, `rebelSaboteur`.

If the tactics session picks other ids, tell this session and the list changes.

## Story, forced and finale missions (drafted by the session that owns the format)

| Mission | Groups (E = elite) | Needs |
|---|---|---|
| Aftermath (p4) | I: Officer, Probe Droid, Stormtrooper. R: E-Web, Officer, Stormtrooper | Drafted: `missions/aftermath.lua`. |
| A New Threat (p24-25) | I: Nexu E, Probe Droid x2, Probe Droid E. R: Weiss E, Nexu. Open 2 | Face-down terminals with a hidden colour (`tokens`, `facedown`), tested by colour (2 Strength, 2 Insight or 2 Tech). Doors locked to Rebels and attackable. Weiss at the end of round 5. A repeating door event with a choice of four, each option used once (`repeating`, `choose once`). Round 7 limit. Extra credits if all terminals are done by round 5 (`if={roundAtMost=5}`). |
| Under Siege (p26-27, FAQ) | I: E-Web, Officer, Stormtrooper. R: AT-ST E, Vader E, Royal Guard, Stormtrooper E. Open 2 | Rebels deploy in any interior space (`heroes='interior'`). Five capture sites checked each round (`secured` facts, counter). Doors attackable by Imperials. Doors next to Rebels don't block them (`doorNoBlock`). Waves at rounds 2 to 6. Assault damages each Rebel figure near a removed door (FAQ). Rebels win at the end of round 8; the Empire at four sites or all heroes withdrawn. If both, the Imperial player picks (FAQ; `tieBreak`). The next mission depends on how early the Empire won (`if={roundAtMost=5}`). |
| Imperial Hospitality (p28-29) | I: Probe Droid x2, Royal Guard. R: Officer, Trandoshan. Open 2 | Named areas (Data Center, Cell). The captive is a neutral token who becomes a Rebel ally with his own numbers (`figures`, `switchSide`) and escapes at the entrance (`escape`). Attackable doors and terminal, or Tech tests. Red points start inactive. An event forces two others if they have not fired (`trigger`). Strain to protect the captive. Extra credits if the terminal fell. |
| Fly Solo (p30-31) | I: Probe Droid, Stormtrooper x2, Trandoshan. R: IG-88, Officer E, Stormtrooper E. Open 2 | Heroes can't bring Han (`allies.barred`). Two routes (door opened, or end of round 3) into one follow-on event (`trigger`). Han deployed mid-mission, damaged, exhausted, then a Rebel ally who escapes at the entrance. Han's defeat ends it. Extra credits if the escape route did not trigger (`notFired`). |
| Incoming (p32-33) | I: Stormtrooper, Trandoshan. R: Officer, Officer E, Stormtrooper E. Open 2 | Four face-down terminals (two yellow). A 3-success Tech or Insight test, one less success with an Imperial figure within 2 spaces. Entering the Corridor triggers (`entered`). A repeating end-of-round bombardment placing rubble tokens: difficult terrain that also counts as deployment points at the map edge (`terrain`, `placeToken`). Counting yellow terminals revealed. A blast-door token tested with 3 Strength. Round 7 limit. A forced mission (Captured) on the Imperial win. |
| Drawn In (p34-35, FAQ) | I: E-Web, Officer E, Stormtrooper x2. R: Royal Guard Champion E. Open 4, no Hunters | Withdrawing heroes are incapacitated (`incapacitate`). Four attackable power stations counted (Champion at two). End-of-round Imperial choices, some bought with threat. Threat rising by 3 more every round after round 5 (a repeating `threat` event). Heroes depart when all stations are down and all heroes are at the entrance (`heroesAt`). Doors locked to Rebel figures, opened by any Rebel figure's Strength or Tech (FAQ). Forced Captured on the Imperial win. |
| Chain of Command (p36-37, FAQ) | I: Officer, Officer E (Weiss, with mods), Probe Droid, Royal Guard, Stormtrooper, Stormtrooper E. R: Weiss E. Open 2, no Hunters | The elite officer is Weiss on foot with bonuses (`figures`, `modify`). At the end of round 2 the AT-ST deploys inactive on four red points. Weiss boarding swaps his card (`replaceToken`/`modify`, `restrict` to the Hangar). Threat bought healing and block (`spendThreat`). Imperial terminal use gains threat once per terminal each round. Door locked to Rebel figures, 2 actions to open (FAQ). Extra credits if Weiss fell before boarding. |
| The Source (p38-39) | I: Officer E (captured, neutral), Nexu, Nexu E, Royal Guard. R: Officer x2, Stormtrooper, Stormtrooper E. Open 2 | A neutral captured officer the Rebels lead about and the Imperials may free (`figures` with `side='neutral'`, `interact`). Doors locked to everyone. End-of-round officer actions. Deployment points switched as doors open (`activatePoint`/`deactivatePoint`). Round 8 limit. Two speed-dependent extras. |
| Captured (p5, forced) | I: Officer, Officer E, Stormtrooper, Stormtrooper E. Open 3. No allies | Item cards face down until each hero flips theirs at the equipment token. Incapacitation. An unarmed attack after a Strength test. Coloured terminals flip every Imperial token of their colour (`flipTokens`). A red token places a figure in the Trash Compactor. The doors open when the yellow tokens flip. Rebels win when all heroes are at the yellow tokens (`heroesAt`). |
| Last Stand (p40-41, finale) | I: E-Web E, Royal Guard, Stormtrooper. R: Vader E, Officer, Probe Droid x2, Royal Guard E, Stormtrooper. Open 2 | A chain of door-opening events switching point colours. Doors closed again by an event. Vader with a health bonus, acting after each hero, immune to conditions, with threat-bought block (`modify`, `actsAfter`, `immune`, `spendThreat`). Round 12 limit. The winner wins the campaign (`winCampaign`). |
| Desperate Hour (p42-43, finale) | I: Royal Guard, Stormtrooper E. R: AT-ST E, E-Web E, Weiss E, Officer E, Royal Guard E, Stormtrooper, Trandoshan E. Open 4 | Weiss defeated and redeployed with more health (`count` on `defeated`, `deploy again`). The AT-ST switches to the Rebels as an ally (`switchSide`). Entering the Clearing triggers. Doors restored with new numbers when they close (`closeAllDoors`, `attackable`). Massive figures may enter interior spaces. Round 8 limit. `winCampaign`. |

## Side missions, red (ia-missions-a)

Each needs a named hero in the party (`setup.requiredHeroes`), and the Rebel win gives that hero a reward card (`rewardCard`).

| Mission | Groups | Needs |
|---|---|---|
| Brushfire (p6) Fenn | I: AT-ST E, E-Web, Officer, Probe Droid. R: Trandoshan. Open 3 | Explosive tokens carried, dropped and retrieved (`carry`), with a rule tied to Fenn's distance. Tokens placed on the AT-ST's card deal damage each round. An event on four of six disarmed (counter). Area damage when the AT-ST falls. Round 5 limit. |
| Temptation (p7) Diala (FAQ) | I: Nexu E, Royal Guard, Stormtrooper. R: Vader E. Open 3 | A pool of tokens on Diala drained by Insight tests and by wounds (counter). Events at the end of rounds 1, 3 and 5 (`rounds`) with Diala's choice. A door locked to all but Diala (`locked except`). Vader falls after twice the threat level in damage in all (FAQ; `total`). The Empire wins if Diala withdraws or the pool empties. Open point: whether a claimed token counts as discarded. |
| High Moon (p8) Jyn | I: E-Web, Officer, Nexu E, Stormtrooper. R: Trandoshan, Trandoshan E. Open 3 | Jyn starts away from the party at a marked square. A comlink token triggers the event. An Insight test decides who attacks first (`test pass/fail`). Szark is a mission figure with mods and threat-bought healing. |
| Indebted (p9) Gaarkhan (FAQ) | I: Nexu, Stormtrooper E. R: E-Web. Open 3 | Terminals disabled by Tech or Strength; all three open the cell. Three pulse cannons fire at a Rebel figure each round (FAQ), disabled by two Strength successes, with failures remembered as strain. An event on two cannons. The rescue of a captive token. Round 6 limit. |
| Loose Cannon (p10) Mak | I: AT-ST E, Royal Guard Champion E, Officer E, Royal Guard, Stormtrooper E. R: E-Web. Open 3, no Hunters | The AT-ST is played by Mak's player (`switchSide`). A wall that blocks nothing. Threat stops rising after round 3 (`stopThreatGain`). The Rebels win when every Imperial figure is defeated. Round 7 limit. |
| Friends of Old (p11) Gideon | I: Officer, Stormtrooper. R: Officer E, Probe Droid, Stormtrooper. Open 3, no Rebel Trooper allies | Four face-down tokens with random colours, revealed by Insight (or by the Imperial player from round 4). Each becomes a Rebel Trooper ally with mods, except yellow, an Imperial Officer. A repeating reveal event resolved by colour (`match={colour=}`). Escape at the entrance; two escaped or two defeated end it (`count`). |

## Side missions, green (ia-missions-a)

The Rebel win earns an ally (`ally`).

| Mission | Groups | Needs |
|---|---|---|
| Sorry About the Mess (p12) | I: Probe Droid E, Stormtrooper. R: E-Web, Officer E (Gerrin), Trandoshan E. Open 3 | Han is a free ally (`figures`, `ally`). A door locked to all but Han. Gerrin is a mission figure. Han's defeat ends it for the Empire. |
| Homecoming (p13) | I: Probe Droid, Stormtrooper, Trandoshan. R: Vader E, Stormtrooper. Open 3 | Luke is a free ally with mods. Only Luke opens the doors at the terminal. Blocked spaces become a vehicle Luke escapes in, if few Imperials are near. Round 6 limit. |
| The Spice Job (p14) | I: Nexu E, Probe Droid, Trandoshan E. R: E-Web. Open 3 | Chewbacca is a free ally. Hidden tokens (two decoys and a keycard) held by figures and dropped face down on defeat (`carry`). The keycard opens doors. Six spice barrels claimed. Round 5 limit. The Empire wins only if all heroes are wounded and Chewbacca is defeated. |
| Target of Opportunity (p15) | I: Officer, Probe Droid, Stormtrooper. R: Royal Guard. Open 2 | A 2-success Tech test opens the cell. Neutral Saboteurs become Rebel allies, incapacitated rather than defeated. An attackable door and data core. Threat-bought Royal Guard action. Round 6 limit. |

## Side missions, grey (ia-missions-b)

| Mission | Groups | Needs |
|---|---|---|
| Viper's Den (p16) | I: E-Web, Stormtrooper, Trandoshan. R: Officer E, Stormtrooper. Open 3 | A core any figure may carry. Whichever side escapes with it wins (`escape` for both sides). Doors attackable by any figure. No round limit. |
| A Simple Task (p17) | I: Stormtrooper, Trandoshan E. R: Officer, Stormtrooper. Open 3 | A terminal test opens the nearest door. The first door deploys reserves. Taking the formula closes all doors, gains threat and activates the red points. A hero escapes with it. |
| Generous Donations (p18) | I: E-Web, Probe Droid, Trandoshan. R: AT-ST E, E-Web E, Royal Guard, Stormtrooper. Open 4 | A scored mission with no winner (`scored`, `winner='none'`). Rewards for every three tokens claimed and every three left (`{counter=, per=, of=}`). Terminals uploaded, then claimed from each round. The Imperial player disables an unguarded terminal. Doors close again. Round 8 limit. |
| Luxury Cruise (p19, FAQ) | I: Officer, Probe Droid, Stormtrooper, Stormtrooper E. R: Royal Guard. Open 3, no Hunters | Five terminals secured at the end of a round with only Rebels next to them (`secured`, `all`). Securing gains threat. An end-of-round Imperial choice. Doors locked to Rebel figures, opened by any Rebel figure (FAQ). |

## Agenda missions (ia-missions-b)

The Imperial win gives the agenda's reward card (`rewardCard` to the Imperial player).

| Mission | Groups | Needs |
|---|---|---|
| Means of Production (p20, FAQ) | I: Probe Droid, Stormtrooper. R: E-Web. Open 3 | Coloured door tokens placed each round, each with its own effect when the door is attacked or opened. Door health of twice the threat level, attackable by any Rebel figure (FAQ). An attackable data core. Round 5 limit. |
| Breaking Point (p21) | R: Royal Guard (deployed at setup), Royal Guard Champion E. Open 2. Rebel Troopers as an ally group | A defence mission: the Rebels win at the end of round 5. Supply caches with health of twice the threat level, defending with one die per adjacent Rebel. Barricade tokens as impassable terrain (`terrain`). The Imperial player activates first (`firstActivation`). The Champion acts after each hero (`actsAfter`). A once-only artillery choice in rounds 2 to 4. |
| Impounded (p22) | I: Officer E, Nexu, Nexu E, Royal Guard. Open 3 | A Tech or Insight test releases the clamps. A pilot token carried with penalties. A two-part condition fires an event placing a hatch token. Round 5 limit. No Rebel reward printed. |
| Wanted (p23) | I: Probe Droid, Trandoshan. R: IG-88 E, Probe Droid. Open 3 | The Hunter carries a keycard and drops it when defeated. The keycard opens the Office door, which deploys IG-88. A terminal opens the exit door only until the end of the round. Attackable barricades. Heroes depart when all are at the exit (`heroesAt`). Incapacitation. Round 6 limit. No Rebel reward printed. |

## Doubts the readers flagged

- **Map token positions** were read once from the scans and are approximate. Each mission's grid needs its own careful read, as Aftermath had.
- **Captured:** where the heroes start, and whether the 2 influence comes with both endings.
- **Temptation:** whether a claimed token counts as discarded.
- **Loose Cannon:** how reserved groups count towards "all Imperial figures defeated".
- **Luxury Cruise:** whether the open-group exclusion icon is the Hunter trait.
- **Drawn In:** the costs printed on the end-of-round choices.
- **The Source:** the blue and red tile outlines (probably difficult and blocking terrain).

## What the strategy graph needs (strategy phase S3, 17 November 2026)

The situation and objective graphs (`tts/imperial-assault/strategy/situation.lua`) read each side's chain from the endings and the rules switched on, never from the events, which stay hidden. Where a step the Rebels know about from the briefing has no structured field, the graph guesses and marks the chain `assumed`. A field in the mission format would let it read the step instead:

- **Counted endings** (A New Threat's `investigated`, Brushfire's `armed`, Drawn In's `stations`): the counters move on hidden events, and no public field says which rule's interactions or objects they count. The graph counts the side's interactions and attackable objects, nearest first. A `counts` field on the ending or the rule (for example `counts='investigate'`) would settle it.
- **Indebted's cell door:** the lock rule's words say it opens when all three terminals are disabled, but only an event opens it. The graph assumes the door opens once the mission's other jobs are done. An `opensWhen` (or `until`) field on the `locked` rule would say so.
- **Target of Opportunity's Saboteurs:** `saboteurs-neutral` has no field saying they join when the Cell door opens (only its words and the hidden event do). The graph treats neutral figures of the side's own units behind a closed door, named by a rule switched on, as freed when it opens. An `until={on='doorOpened', door='cell-door'}` on that rule would make it exact.
- **Friends of Old's troopers:** they arrive from a hidden event, and the public `hidden-rebels` rule doesn't say the mission tokens hide them. The graph assumes the mission's jobs bring them, so the escape chain is reachable but marked `assumed`.
- **The Source:** the Rebel ending is a terminal secured by leading the officer next to it. The graph reads it as standing at the terminal, and the locked junk door as opened through the officer (the `lead-officer` rule's door option).
- **Hidden Rebel endings** become goals once revealed. Seven of the twelve name a figure or token that only arrives with the event (Desperate Hour's and Last Stand's villains, High Moon's Szark, Impounded's hatch, Incoming's blast door, Sorry About the Mess's Gerrin, Temptation's Vader), so they are reachable only after it.
