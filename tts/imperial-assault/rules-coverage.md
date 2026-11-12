# Imperial Assault: rules the logic must cover

**Trust: checked against the Rules Reference Guide and the FAQ (12 November 2026).** Written 11 November 2026 for the tactics engine (`tts/imperial-assault/tactics/`) and the mission scripts, and settled the next day from The User's own copies of the Rules Reference Guide and the official FAQ (version 2.1.1), with the condition cards printed in the Learn to Play and Return to Hoth books, and the Hidden and Bleeding cards read on cards.boardwars.eu (a gallery of every card). Each rule has an id, Buddy's own statement of it, a test position, the expected result, and its source:

- **RRG**: the Rules Reference Guide says so (entry named), or one of its appendix examples (numbered as there);
- **FAQ**: the FAQ rules it, and it takes precedence;
- **card**: the printed condition or deployment card says so;
- **open**: none of those settle it; Buddy's reading stands, and its test pins it down.

Nothing from the books is in Git: only our own words and the numbers the rules need. Text extracted for this work is kept in The User's library folder (`TTS Buddy/rules-text`), outside the repository.

Positions use the map format in `maps/FORMAT.md`. `yard` is the original practice map `maps/training-yard.lua`. A position written `line 1x6` means a single row of six open squares, `1,1` to `6,1`, with nothing else. `R` is a Rebel figure, `I` an Imperial figure, both small (one square) unless stated. Each id below has a test in `test/ia-tactics-coverage.lua`, except section 11, whose tests are in `test/ia-tactics-abilities.lua`, and section 10, the mission layer's.

## 1. Round and activations

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| R1 | A round has an activation phase, then a status phase. | Two heroes, two Imperial groups; play a round. | Every ready card activates once, then the status phase runs. | RRG: Missions |
| R2 | In a campaign the Rebels activate first, then the sides alternate: one hero, then one Imperial deployment group. When one side has no ready card left, the other side activates the rest in a row. In a skirmish the player with initiative goes first. | Three heroes, one Imperial group. | Order: hero, group, hero, hero. | RRG: Activation Phase |
| R3 | Activating a group exhausts its card; its figures activate one at a time, each finishing both actions before the next starts. A hero with two activation tokens takes its second only after every hero has had a first. | A group of three stormtroopers. | Three activations in turn; the card is exhausted after the first starts. | RRG: Activation, Exhaust |
| R4 | A figure gets two actions per activation. | Any figure. | A third action is refused. | RRG: Actions |
| R5 | Actions: move, attack, interact, rest (heroes), and special actions from cards. The same action may be taken twice, except that a figure with a deployment card attacks with only one action, and each special action is once an activation. | Hero takes move, move, then rest, rest; a stormtrooper tries to attack twice; an officer tries to order twice. | Allowed, allowed; refused; refused. | RRG: Actions |
| R6 | A figure with a deployment card attacks once an activation, special actions with attacks included, unless an ability (Assault) says otherwise. Attacks outside its activation (by an order) don't count. Heroes may attack with both actions. | An E-Web Engineer (Assault) attacks twice. | Allowed; without Assault the second attack is refused. | RRG: Attacks; Assault from the card |
| R7 | Status phase in a campaign: threat rises by the threat level (never past 20); every card is readied; the Imperial player may deploy and reinforce; end-of-round effects; the round counter goes up. In a skirmish: ready, draw command cards, end-of-round effects, pass initiative, and no threat. | Threat 2, threat level 3, end of round 1. | Threat 5, round 2, all cards ready. | RRG: Status Phase, Threat |
| R8 | Mission scripts can act at set moments: start of a round, end of a round, after a door opens, and so on. The engine reports those moments to the script; mission rules resolve before the players' effects. | Script with an "end of round 2" event. | The event fires once, during round 2's status phase. | RRG: Conflicts |

## 2. Movement

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| M1 | A move action gives movement points equal to the figure's speed. | Speed 4 figure at `yard` 1,4. | 4 movement points. | RRG: Movement |
| M2 | Entering a square costs 1 point; difficult terrain costs 1 more; a square with both a hostile figure and difficult terrain costs 2 more. Leaving costs nothing extra. | `yard`: from 8,4 to 9,4 (floor) then 10,4 (difficult). | 1 then 2 points: 3 in all. | RRG: Difficult Terrain |
| M3 | Figures may move diagonally. | `line 3x3` open, from 1,1 to 2,2. | Costs 1 point. | RRG: Movement |
| M4 | A figure can't move across a wall, a closed door or the map edge, or into blocking terrain. | `yard`: 3,4 east to 4,4 (wall); 5,3 into 6,3 (blocking). | Both refused. | RRG: Walls, Blocking Terrain |
| M5 | Impassable terrain can't be entered, and an impassable edge can't be crossed. Line of sight passes over both. | `yard`: from 5,5 south into 5,6. | Refused. | RRG: Impassible Terrain |
| M6 | A diagonal step may pass the end of a single wall, or the corner of a single blocked or impassable square, but not a diagonal intersection of any combination of walls, blocking and impassable terrain. Figures beside the corner never stop it. | `yard`: 3,3 to 4,4 past the end of the wall on 3,4 E; 5,4 to 6,5 past the blocking 6,4; 3,2 to 4,3 across the row-2 wall. | Allowed, allowed, refused. | RRG: Movement, appendix II examples 1 to 5 |
| M7 | A figure may move through a friendly figure's square at no extra cost, but can't end its movement there. | `line 1x4`, R at 2,1, another R moving from 1,1 with 2 points. | Reaches 3,1; can't stop on 2,1. | RRG: Movement |
| M8 | Entering a square with a hostile figure costs 1 more point, and the move can't end there. | `line 1x4`, I at 2,1, R from 1,1 with 3 points. | 1,1 to 3,1 costs 3. | RRG: Movement |
| M9 | Unspent movement points stay until the end of the activation and can be spent before or after the figure's other actions, never in the middle of one. | Speed 4: move 2, attack, move 2. | Allowed; at the end of the activation any left are lost. | RRG: Movement Points |
| M10 | A hero may suffer 1 strain to gain 1 movement point, at most twice an activation, and not past its endurance. | Hero endurance 4, strain 3, speed 4. | One extra point allowed, then refused. | RRG: Movement Points, Strain |
| M11 | Placing a figure is not moving: no movement points, but only in a space where it could end a move. | Place onto a difficult square, then onto an occupied one. | First allowed, second refused. | RRG: Place |
| M12 | A large figure can't move diagonally; turning its base 90 degrees costs 1 movement point and must keep at least half the squares it had; terrain and figures cost it extra once a point however many squares it enters. | A 2x1 figure in a corridor; a 2x2 figure in the open. | Orthogonal shifts only; a 2x1 base can't turn in a corridor. | RRG: Large Figures |

## 3. Line of sight

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| L1 | Two lines from one corner of the attacker's square to two corners of the target's square that share an edge. The lines may not overlap. Both must be clear. A line may start and end on any corner. | `line 1x6`, attacker 1,1, target 6,1. | In sight. | RRG: Line of Sight, appendix example 4 |
| L2 | Walls, closed doors, the map edge and blocking terrain block lines. | `yard`: attacker 5,4, target 2,4, across the wall on 3,4 E; and attacker 5,1, target 5,3, through the closed door-north. | Not in sight in both. | RRG: Line of Sight, examples 12, 13 and 15 |
| L3 | Squares containing figures block lines, other than the attacker's and the target's own squares; no figure blocks a line to or from a Massive figure. | `line 1x5`, attacker 1,1, I at 3,1, target 5,1. | Not in sight. | RRG: Line of Sight, Massive, example 14 |
| L4 | A line may run along, or touch the corner of, a wall, door, figure or blocked square. It is blocked only by crossing a wall through the middle of an edge, by entering a figure's or blocked square, or by passing a corner where walls and blocking terrain meet it from both sides (at its two ends: both sides of its bend from its own square). A figure and a wall, or two figures, diagonally at a corner don't block. | `yard`: a line touching the corner 7,4 of the blocking block 6,3 to 7,4; and one through 7,4. | Clear; blocked. | RRG: Line of Sight, examples 8 to 11, 16 and 17 |
| L5 | Difficult and impassable terrain don't block lines. | `yard`: attacker 7,6, target 3,6, across 5,6 and 6,6 (impassable). | In sight. | RRG: Difficult Terrain, Impassible Terrain |
| L6 | Adjacent figures always see each other. Figures either side of the end of a wall see each other but are not adjacent, so no melee attack without Reach. | `yard`: R at 3,4, I at 4,4 (wall on 3,4 E, ending at 3,3). | In sight, not adjacent. | RRG: Line of Sight, Adjacent, example 6 |
| L7 | Sight need not be two-way: a figure can see one that can't see it back. | Pairs sampled on the `yard`. | Five of 91 see one way only; pinned in the test. | RRG: Line of Sight, examples 2 and 3 |
| L8 | A large attacker traces from any one of its squares. An attack on a large figure targets one of its squares, used for line of sight, counting and Blast. | A 2x1 attacker past the end of a wall. | In sight from its far square. | RRG: Large Figures, Target |

## 4. Range and targets

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| G1 | Spaces are counted as the movement points a figure would need, with figures, difficult and impassable terrain costing nothing extra and passable, but never through walls, doors or blocking terrain, nor through their diagonal intersections. The target's square counts, the attacker's doesn't. | `line 1x6`, attacker 1,1, target 6,1; blocking between; impassable between. | 5; no count; 4. | RRG: Counting Spaces |
| G2 | A melee attack targets a figure (or object) adjacent to, or in the same square as, the attacker. No accuracy is needed. | Melee attacker with the target two squares away. | Refused. | RRG: Melee Attack; FAQ |
| G3 | Reach: a melee attack may target figures or objects up to 2 spaces away, if in line of sight. | Reach figure, target 2 squares away. | Allowed. | RRG: Reach; FAQ |
| G4 | A ranged attack may target any hostile figure in line of sight; whether it hits depends on accuracy (A4). A ranged attack on an adjacent figure needs at least 1 accuracy. | Ranged attacker, target 8 squares away in sight. | The attack goes ahead. | RRG: Ranged Attack, Accuracy |
| G5 | "Within N spaces" counts like G1. | `yard`: from 7,2, a figure at 8,3 behind the row-2 wall, and one at 5,1. | No count to the first; 2 to the second. | RRG: Counting Spaces |

## 5. Attacks and dice

**Dice**, from the mod's dice table, as {accuracy, damage, surge} for attack faces 1 to 6 and in words for defence faces. These are game facts, written in Buddy's own form:

| Die | Use | Faces |
| --- | --- | --- |
| Red | Attack | {0,2,0} {0,1,0} {0,3,0} {0,3,0} {0,2,1} {0,2,0} |
| Blue | Attack | {5,1,0} {3,1,1} {4,2,0} {3,2,0} {2,0,1} {2,1,0} |
| Green | Attack | {2,2,0} {1,1,1} {1,2,0} {3,2,0} {2,1,1} {1,0,1} |
| Yellow | Attack | {2,1,0} {1,1,1} {0,0,1} {2,0,1} {1,2,0} {0,1,2} |
| Black | Defence | block 2, block 3, block 1, evade 1, block 2, block 1 |
| White | Defence | block 1 + evade 1, block 1, block 1 + evade 1, dodge, evade 1, blank |

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| A1 | An attack: declare the target (a hero names its weapon; on a large figure, a square), roll attack and defence dice together, rerolls, modifiers, spend surges, check accuracy, then calculate damage. | Any attack with seeded dice. | The steps run in that order and are logged. | RRG: Attacks |
| A2 | Each evade removes one surge, as a modifier, before surges are spent. | Attack rolls 2 surges, defence 1 evade. | 1 surge left to spend. | RRG: Attacks, Surges |
| A3 | The dodge makes the attack miss. Effects that need the target to suffer damage don't happen; others (Recover) still can. | Defence rolls the white dodge, the attacker has Recover. | Miss; Recover still heals. | RRG: Miss |
| A4 | A ranged attack misses unless its total accuracy is at least the distance to the target. | Distance 5; dice total accuracy 4. | Miss. With 5: hit. | RRG: Accuracy |
| A5 | Damage suffered is total damage minus total block, never below 0, and never past the figure's health. | Damage 4, block 3. | 1 damage. | RRG: Attacks, Damage |
| A6 | Surges are spent on surge abilities, each once an attack; unspent surges are lost. During a campaign a hero may spend 1 surge to recover 1 strain, once an attack. | Two surges, one "+1 damage" ability. | +1 damage once; the second surge is wasted. | RRG: Surges |
| A7 | Bonus accuracy, damage and block from abilities add to the dice. | "+2 accuracy" ability, dice accuracy 3, distance 5. | Hit. | RRG: Attacks |
| A8 | Conditions as keywords apply after the attack resolves, only if the target suffered at least 1 damage; a harmful one goes to the target, a beneficial one (Focus) to the attacker. | Surge "Stun" on a hit that deals damage; and one fully blocked. | Stunned; not stunned. | RRG: Conditions |
| A9 | Rerolls come in step 3; each die may be rerolled only once an attack, whoever rerolls it. | Two reroll abilities on the same die. | The second reroll of that die is refused. | RRG: Attacks (built: `test/ia-tactics-abilities.lua`) |
| A10 | Keywords: Blast (if the target suffered damage, each figure and object next to the targeted square suffers that much, not reduced by block; never a large target itself); Cleave (if the target suffered damage, another hostile figure or object the attacker could target suffers that much, not reduced by block); Pierce (ignore that many block, values added); Recover (remove that much damage or strain, even on a miss). | "Pierce 2" against block 3, damage 4. | 3 damage. | RRG: Blast, Cleave, Pierce, Recover |
| A11 | Attribute tests roll the hero's dice for that attribute; each surge is a success. A test needing more successes than rolled fails but leaves its successes beside the subject for the next try. An elite figure has one success, a regular figure none. Focused adds a green die. | A test needing 1 surge, dice rolling 1 surge. | Pass. | RRG: Attribute Tests, Focus (built: `test/ia-tactics-abilities.lua`) |

## 6. Conditions

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| C1 | Focused: the figure's next attack or attribute test must add a green die; then the condition goes. | Focused attacker. | One extra green die; focused removed after the attack. | RRG: Focus |
| C2 | Hidden: attacks against the figure have 2 less accuracy; its own attack gains 1 surge, and hidden goes after it attacks. | Hidden defender at distance 4, accuracy 5. | Miss. | card: Hidden (The Bespin Gambit), read on cards.boardwars.eu |
| C3 | Stunned: the figure can't attack or leave its square of its own accord; an action discards it. | Stunned figure tries to move. | Refused; an action discards it. | card (Learn to Play) |
| C4 | Bleeding: in its own activation, after each action other than the one that discards it, the figure suffers 1 strain (damage for a figure with no endurance left, or past it). Discarding it is a special action, so once an activation. | Bleeding stormtrooper moves. | 1 damage. | card: Bleeding (Core Set), read on cards.boardwars.eu |
| C5 | Weakened: 1 fewer surge when attacking, 1 fewer evade when defending (applied before the defender's own abilities); discarded at the end of the figure's own activation. | Weakened attacker. | Its only surge is lost. | card (Return to Hoth); FAQ for the timing |
| C6 | A figure can't have two of the same condition. | Stun a stunned figure. | No change. | RRG: Conditions |

## 7. Health, wounds and defeat

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| H1 | A figure that isn't a hero is defeated, and removed, when its damage reaches its health; one defeated during its activation ends it. | Stormtrooper with health 3 takes 3. | Defeated. | RRG: Defeated |
| H2 | A hero whose damage reaches its health is wounded: damage is discarded, its sheet turns to the wounded side, strain past the wounded endurance is discarded, and it carries on. | Hero health 10 takes 10. | Wounded, damage 0. | RRG: Wounded |
| H3 | A wounded hero who is defeated withdraws: removed from the map, and it can't activate for the rest of the mission. | Wounded hero takes damage equal to its health. | Withdrawn; never offered an activation again. | RRG: Withdraw |
| H4 | A hero's strain can't exceed its endurance; strain past it is suffered as damage. Other figures suffer damage instead of strain. | Endurance 4, strain 4, suffer 1 strain. | 1 damage. | RRG: Strain |
| H5 | Rest (a hero's action): recover strain equal to endurance; any left over heals damage. | Strain 2, damage 5, endurance 4. | Strain 0, damage 3. | RRG: Rest |
| H6 | In a campaign the Rebels lose the mission when every hero is wounded, unless the mission says otherwise. | Two heroes, both wounded. | Mission over: Imperial win. | mission rules (Aftermath) |

## 8. Interacting

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| I1 | A figure in a square sharing an edge with a closed door can interact to open it; the door is removed and stays open. Locked doors open only as the mission says. | `yard`: R at 5,2 opens door-north. | Door open; the north room is now reachable. | RRG: Doors |
| I2 | During a campaign a hero in or next to a crate's square can interact to claim it (and draw a supply card). | `yard`: hero at 5,7. | Crate taken. | RRG: Crate Tokens, Interact |
| I3 | Terminals and mission tokens do what the mission says, interacted with from their own square or one next to it. Terminals, crates and tokens never block movement or sight. | Mission script on `yard` terminal-red. | The script's effect fires. | RRG: Terminal Tokens, Objects |
| I4 | Any figure may interact; missions restrict it. Buddy's default for a campaign: Imperial figures open doors unless a door is locked to them, and touch tokens only where the mission allows. | Stormtrooper next to a crate; next to a door the mission locks. | Both refused unless the mission allows them. | RRG: Interact; the default is ours |
| I5 | Opening a door is reported to the mission script. | Script event "when door-north opens". | Fires once. | RRG: Conflicts |

## 9. Threat, deployment and reinforcement

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| D1 | In the status phase's deploy-and-reinforce step the Imperial player may deploy groups from the hand for their cost in threat, and reinforce. Initial and reserved groups cost nothing. Threat stays between 0 and 20. | Threat 6, a group costing 6. | Deployed; threat 0. | RRG: Deployment, Threat |
| D2 | Deployed figures go in and as close as possible to the deployment point, its own square included. | `yard` green point, a group of three. | Three figures on the nearest empty squares to 7,1. | RRG: Deployment |
| D3 | Reinforcing returns one defeated figure for its reinforcement cost, only while another figure of its group is on the map; a group whose last figure fell goes back to the hand. | A group of three with one defeated, threat 2, cost 2; a group of one defeated. | Back to three, threat 0; the group of one refused. | RRG: Reinforce, Defeated |
| D4 | A group can't grow past its starting size. | Reinforce a full group. | Refused. | RRG: Reinforce |
| D5 | A deployed card goes on the table ready: a group deployed during a round may activate in that round. | Deploy during round 1. | It may activate in round 1. | RRG: Deployment |
| D6 | The threat level is set by the mission; the Imperial player gains that much threat at each status phase. | Threat level 3, three rounds. | 9 threat gained. | RRG: Threat |

## 10. Mission scripts

| Id | Rule | Test position | Expected | Source |
| --- | --- | --- | --- | --- |
| S1 | Each side's current win and loss conditions are part of the state and shown to both sides once they're public. | A script that changes the Rebel goal on an event. | Both sides' views show the new goal after the event, not before. | RRG: Hidden Information |
| S2 | Events have a condition and effects (reveal a briefing part, open a door, deploy a group, change a goal, end the mission). Each event fires at most as often as it says. | "Once" event whose condition becomes true twice. | Fires once. | mission rules |
| S3 | Hidden parts of the script (unrevealed events, reinforcement plans) never reach a Rebel seat's view. | Paired views differing only in unrevealed parts. | Identical Rebel views. | RRG: Hidden Information |
| S4 | The mission ends when an end condition holds, and the right side is declared the winner. | Script with a round limit of 6. | Ends after round 6 with the stated winner. | RRG: Winning the Game |

## 11. Keywords and card abilities

Tested in `test/ia-tactics-abilities.lua` (and `test/ia-tactics.lua` for Mobile and Massive movement).

| Id | Rule | Source |
| --- | --- | --- |
| K1 | Mobile: no extra cost for difficult terrain or hostile figures; may move through and stop in blocking and impassable terrain; can be seen, counted to and attacked there. | RRG: Mobile |
| K2 | Massive: as Mobile for terrain and costs, and may stop on other figures, pushing them to the closest empty squares (its friends first), then moves no more that activation; never enters another Massive figure's square; never crosses a wall; figures never block sight to or from it; can't enter interior spaces in a campaign (not modelled: maps don't mark interior tiles yet). | RRG: Massive; FAQ |
| K3 | Reach, Pierce, Blast, Cleave, Recover, Focus, Stun, Bleed, Weaken: see G3, A8 and A10. | RRG: Keywords |
| K4 | Squad Training: next to another friendly Trooper, reroll one attack die. Targeting Computer: reroll one attack die. Cower: defending next to a friendly figure, reroll one defence die. Foresight: 1 strain to reroll one defence die. | cards; RRG: Attacks step 3 |
| K5 | Sentinel: +1 block while a friendly non-Guardian next to the Royal Guard is the target; one such ability an attack. Vengeance: focused when a friendly non-Guardian next to it is defeated. | FAQ errata |
| K6 | Last Stand: when defeated, another figure in its group becomes focused (we pick the first; the player should choose). Cunning: each evade adds a block when defending, after Weakened. Rage: focused after suffering 3 or more damage in an attack, unless it wounded him. | cards; FAQ |
| K7 | Order: another friendly figure within 2 spaces may interrupt to move (2 movement points in a skirmish); Executive Order lets it attack instead, outside its activation. Charge: 2 strain, move with movement points equal to speed, then may make a melee attack. Pounce: place within 3 spaces, then may attack. | cards; FAQ errata for Order; RRG: Actions |
| K8 | Havoc Shot: 1 strain while making a ranged attack for Blast 1. Precise Strike: 2 strain declaring a melee attack to remove a defence die, once an activation. Lone Wolf: healthy, ending its activation with no friend beside it, the hero recovers 1 strain. | cards |
| K9 | Self-Destruct: at the end of a round, a red die's damage to every figure next to the droid, then it is defeated (an end-of-round choice). Tripod: no leaving its square after attacking, no attacking after leaving it. Non-Sentient: no interacting. | cards; RRG: Status Phase |
| K10 | Printed evade adds to the defence (Elite Royal Guard); Cleave printed without a surge applies to every attack that deals damage (Elite Nexu). Scattergun and ACP Scattergun: 1 or 2 more damage against a target next to the attacker. Aim: not having left its square this activation, 1 more damage and 2 more accuracy. Distracting: a friendly figure next to the target square adds an evade. Protector: likewise a block, sharing Sentinel's once an attack. Relentless: declaring an attack at a figure within 3 spaces, it suffers 1 strain. | cards (Core Set, cards.boardwars.eu) |
| K11 | Inspiring: a friendly attacker within 3 spaces may reroll one die. Overload: the same surge ability up to twice an attack. Priority Target: figures do not block its sight. Covert (healthy side): hostile figures 4 or more spaces away have no sight of it and are not blocked by it. Disabling Shot (healthy side): ranged attacks gain a Stun surge. Ambush: 1 strain, at a figure with no sight of it, Pierce 2. Arsenal and Epic Arsenal: the attack pool is any 2 dice, or any 3 with no more than 2 of a colour. | cards |
| K12 | Special actions: Force Choke (2 damage and 1 strain to a hostile figure in sight); Brutality (two attacks at different targets, which count as its one attack); Get Into Position (both actions: 4 movement points and Focus); Saber Strike (melee, red and yellow dice, Pierce 3); Slam (a red die's damage to an adjacent hostile figure, then a small one may be pushed 1 space); Command (2 strain: a friendly figure within 3 spaces may interrupt to move or attack); General's Orders (up to 2 other friendly figures may each interrupt to move). | cards; RRG: Actions, Attack |
| K13 | Interrupts: Executor (a friendly figure within 3 spaces is defeated: move up to 2 spaces, then attack; once a round); Forward Vengeance (and may move 1 space); Return Fire (no damage suffered from an attack: attack the attacker; once a round); Quick Draw (2 strain, as a hostile figure starts its activation: attack it with a pistol; once a round, twice with two activations); Opportunist (healthy side: after an attack that dealt damage, move 1 space). An interrupt resolves fully, then play resumes. | cards; RRG: Interrupt |

## Class cards

The 75 Core class cards (hero decks and the three Imperial decks) are each pinned by a test in `test/ia-tactics-classes.lua`, from the cards themselves (The User's crops); see `tactics/README.md`, Class cards.

## Still to settle

- **Interior spaces** for Massive figures: built (a map's `interior` squares, proposed for the map format); no map lists them yet.
- Which push squares and which Last Stand figure a player chooses: both are fixed choices for now (nearest, first), where the guide lets a player choose.
