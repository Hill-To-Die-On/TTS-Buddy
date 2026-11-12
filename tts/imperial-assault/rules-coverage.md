# Imperial Assault: rules the logic must cover

**Trust: drafted, partly checked.** Written 11 November 2026 for the tactics engine (`tts/imperial-assault/tactics/`) and the mission scripts. Each rule has an id, Buddy's own statement of it, a test position, the expected result, and how sure the statement is:

- **sure**: Buddy is confident of the rule;
- **check**: confirm it against the Rules Reference Guide before relying on it, and keep the test so the confirmed reading is pinned down.

The Rules Reference Guide is one of the PDFs in the mod, but it isn't in this PC's cache yet: it is another state of the Learn to Play PDF object and caches only when that object is switched to it. So nothing below has been checked against it. On 12 November the Learn to Play guide was cached, and the rows it settles say **sure (Learn to Play, 12 November)**; where it changed Buddy's first reading, the row, the engine and its test were changed with it. The dice faces come from the mod's own dice table (see Dice).

Positions use the map format in `maps/FORMAT.md`. `yard` is the original practice map `maps/training-yard.lua`. A position written `line 1x6` means a single row of six open squares, `1,1` to `6,1`, with nothing else. `R` is a Rebel figure, `I` an Imperial figure, both small (one square) unless stated.

## 1. Round and activations

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| R1 | A round has an activation phase, then a status phase. | Two heroes, two Imperial groups; play a round. | Every ready card activates once, then the status phase runs. | sure |
| R2 | In a campaign the Rebels activate first, then the sides alternate: one hero, then one Imperial deployment group. When one side has no ready card left, the other side activates the rest in a row. | Three heroes, one Imperial group. | Order: hero, group, hero, hero. | sure |
| R3 | Activating a group exhausts its deployment card. Its figures activate one at a time, each finishing before the next starts. | A group of three stormtroopers. | Three activations in turn; the card is exhausted after the first starts. | sure |
| R4 | A figure gets two actions per activation. | Any figure. | A third action is refused. | sure |
| R5 | Actions: move, attack, interact, rest (heroes only), and special actions marked on cards. Any two actions, the same one twice included, except that only heroes may attack twice. | Hero takes move, move; a hero attacks twice; a stormtrooper tries to attack twice. | Move twice allowed; the hero's second attack allowed; the stormtrooper's refused. | sure (Learn to Play, 12 November) |
| R6 | A figure that is not a hero attacks at most once per activation unless an ability says otherwise (Assault). Heroes may attack with both actions. | An E-Web Engineer (Assault) attacks twice. | Allowed; without Assault the second attack is refused. | sure (Learn to Play, 12 November); Assault from the E-Web card |
| R7 | Status phase, in this order: the Imperial player gains threat equal to the threat level; every exhausted card is readied; the Imperial player may deploy and reinforce; end-of-round effects; the round counter goes up. | Threat 5, threat level 2, end of round 1, deploy stormtroopers (cost 6) in the status phase. | Threat 7 then 1; the group is ready for round 2. | sure (Learn to Play, 12 November) |
| R8 | Mission scripts can act at set moments: start of a round, end of a round, after a door opens, and so on. The engine reports those moments to the script. | Script with an "end of round 2" event. | The event fires once, after round 2's status phase steps. | sure |

## 2. Movement

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| M1 | A move action gives movement points equal to the figure's speed. | Speed 4 figure at `yard` 1,4. | 4 movement points. | sure |
| M2 | Entering a square costs 1 point; difficult terrain costs 1 more. | `yard`: from 8,4 to 9,4 (floor) then 10,4 (difficult). | 1 then 2 points: 3 in all. | sure |
| M3 | Figures may move diagonally. | `line 3x3` open, from 1,1 to 2,2. | Costs 1 point. | sure |
| M4 | A figure can't move across a wall, a closed door or the map edge, or into blocking terrain. | `yard`: 3,4 east to 4,4 (wall); 5,3 into 6,3 (blocking). | Both refused. | sure |
| M5 | Impassable terrain can't be entered or crossed. An impassable border between two squares (`impassable` edges in the map format) stops movement across it, but the two squares stay adjacent and line of sight passes. | `yard`: from 5,5 south into 5,6. | Refused. | sure (Learn to Play, 12 November) |
| M6 | Diagonal moves past the corner of a wall or blocking terrain: Buddy's default is that a diagonal step is refused when either orthogonal route between the two squares is walled or blocked. | `yard`: from 3,3 to 4,4 (wall on 3,4 E). | Refused under the default; keep a switch for the other reading. | check |
| M7 | A figure may move through a friendly figure's square at no extra cost, but can't end its movement there. | `line 1x4`, R at 2,1, another R moving from 1,1 with 2 points. | Reaches 3,1; can't stop on 2,1. | sure |
| M8 | Entering a square with a hostile figure costs 1 more point, and the move can't end there. | `line 1x4`, I at 2,1, R from 1,1 with 3 points. | 1,1 to 3,1 costs 3. | sure |
| M9 | Unspent movement points stay until the end of the activation and can be spent before or after the figure's other action. | Speed 4: move 2, attack, move 2. | Allowed; at the end of the activation any left are lost. | sure |
| M10 | A hero may suffer 1 strain to gain 1 movement point, at most twice per activation, and not past its endurance. | Hero endurance 4, strain 3, speed 4. | One extra point allowed, then refused. | check: the limit of two per activation. |
| M11 | Placing a figure (by an ability or deployment) is not moving: it ignores movement costs but still needs an empty square it may occupy. | Place onto a difficult square, then onto an occupied one. | First allowed at no cost, second refused. | sure |
| M12 | A large figure takes up several squares. It can't move diagonally; turning its base costs 1 movement point and must keep at least half the squares it had. | A 2x1 figure moving along a corridor; a 2x2 figure in the open. | Orthogonal shifts only; a 2x1 base turns a quarter about one of its squares for 1 point. | sure (Learn to Play, 12 November) for diagonals and turning; check: squeezing |

## 3. Line of sight

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| L1 | Line of sight runs from one corner of the attacker's square to two different corners of the target's square (any two, opposite corners included). The two lines may not overlap. The target is in sight if both lines are clear for some choice of attacker corner. | `line 1x6`, attacker 1,1, target 6,1; open room, attacker 1,1, target 5,4, figures on 3,2 and 3,4. | In sight in both (the second only through opposite corners). | sure (Learn to Play, 12 November) |
| L2 | Walls, closed doors, the map edge and blocking terrain block lines. | `yard`: attacker 4,5, target 2,5, across the wall on 3,5 E; and attacker 5,1, target 5,3, through the closed door-north. | Not in sight in both. | sure |
| L3 | Squares containing figures block lines, other than the attacker's and the target's own squares. | `line 1x5`, attacker 1,1, I at 3,1, target 5,1. | Not in sight. | sure |
| L4 | A line that only touches the corner or edge of an obstacle is not blocked. Two lines from one corner to two target corners on the same grid line overlap, so they never count together. | `yard`: a line grazing the corner of the blocking pair 6,3 and 6,4. | In sight. | check: touching (the Rules Reference Guide); the overlap part is sure (Learn to Play) |
| L5 | Difficult and impassable terrain don't block lines. | `yard`: attacker 7,6, target 3,6, across 5,6 and 6,6 (impassable). | In sight. | sure for impassable (Learn to Play); check: difficult terrain |
| L6 | Adjacent figures are in sight of each other unless a wall or closed door lies between them. | `yard`: R at 3,4, I at 4,4 (wall). | Not in sight. | sure |
| L7 | Line of sight is symmetric for small figures. | Any two small figures. | A sees B exactly when B sees A. | check: under the Learn to Play's reading 2 of 91 sampled pairs on the yard see one way only (4 under the first draft) |
| L8 | Large figures: line of sight may be traced from any single square they occupy, and to any single square of a large target. | A 2x1 attacker past the end of a wall. | In sight from its far square. | sure (Learn to Play, 12 November) |

## 4. Range and targets

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| G1 | Distance to a target is counted in squares, as a figure would move, ignoring figures and terrain costs, but not across walls or blocking terrain. The target's square counts, the attacker's doesn't. | `line 1x6`, attacker 1,1, target 6,1. | Distance 5. | check: whether the count may pass through blocking terrain and closed doors. |
| G2 | A melee attack needs an adjacent target in line of sight. | Melee attacker with the target two squares away. | Refused. | sure |
| G3 | Reach lets a melee attack target a figure up to 2 squares away, in line of sight. | Reach figure, target 2 squares away. | Allowed. | check |
| G4 | A ranged attack may target any figure in line of sight; whether it hits depends on accuracy (A4). | Ranged attacker, target 8 squares away in sight. | The attack goes ahead. | sure |
| G5 | Abilities that say "within N squares" count like G1. | "Within 3": target 3 squares away by a path round a wall. | Counts the path, not the straight line. | check |

## 5. Attacks and dice

**Dice**, from the mod's dice table, as {accuracy, damage, surge, block, evade} for faces 1 to 6. A block of 99 marks the dodge face. These are game facts, written in Buddy's own form:

| Die | Use | Faces |
| --- | --- | --- |
| Red | Attack | {0,2,0} {0,1,0} {0,3,0} {0,3,0} {0,2,1} {0,2,0} |
| Blue | Attack | {5,1,0} {3,1,1} {4,2,0} {3,2,0} {2,0,1} {2,1,0} |
| Green | Attack | {2,2,0} {1,1,1} {1,2,0} {3,2,0} {2,1,1} {1,0,1} |
| Yellow | Attack | {2,1,0} {1,1,1} {0,0,1} {2,0,1} {1,2,0} {0,1,2} |
| Black | Defence | block 2, block 3, block 1, evade 1, block 2, block 1 |
| White | Defence | block 1 + evade 1, block 1, block 1 + evade 1, dodge, evade 1, blank |

(Attack faces are {accuracy, damage, surge}; defence faces are given in words.)

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| A1 | An attack: declare the target, roll the attack and defence dice, apply rerolls, apply modifiers, spend surges, then work out the result. | Any attack with seeded dice. | The steps run in that order and are logged. | sure |
| A2 | Each evade cancels one surge, before surges are spent. | Attack rolls 2 surges, defence 1 evade. | 1 surge left to spend. | sure |
| A3 | The dodge face makes the attack miss, whatever else was rolled. | Defence rolls the white dodge. | Miss: no damage, no surge effects. | sure |
| A4 | A ranged attack misses unless its total accuracy is at least the distance to the target. | Distance 5; dice total accuracy 4. | Miss. With 5: hit. | sure |
| A5 | Damage suffered is total damage minus total block, never below 0. | Damage 4, block 3. | 1 damage. | sure |
| A6 | Surges are spent on the attacker's surge abilities; each ability can be used once per attack unless it says otherwise. Unspent surges do nothing. | Two surges, one "+1 damage" ability. | +1 damage once; the second surge is wasted. | sure |
| A7 | Bonus accuracy, damage and block from abilities add to the dice. | "+2 accuracy" ability, dice accuracy 3, distance 5. | Hit. | sure |
| A8 | Conditions from surge abilities (stun, bleed, weaken) apply only if the target suffers at least 1 damage in the attack. | Surge "Stun" on a hit that deals damage; and one that is fully blocked. | Stunned; not stunned. | sure (Learn to Play, 12 November) |
| A9 | Rerolls: an ability lets a player reroll dice; a die can be rerolled only once per attack. | Two reroll abilities on the same die. | The second reroll of that die is refused. | check |
| A10 | Keywords: Blast (if the target suffered damage, each figure and object next to the targeted square suffers that much); Cleave (if the target suffered damage, another hostile figure or object the attacker could target suffers that much); Pierce (ignore that many block); Recover (remove that much damage or strain). | "Pierce 2" against block 3, damage 4. | 3 damage. | sure (Learn to Play, 12 November); Cleave not built |
| A11 | Attribute tests (strength, insight, tech) roll the hero's attribute dice and pass on enough surges, as the effect says. | A test needing 1 surge, dice rolling 1 surge. | Pass. | check |

## 6. Conditions

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| C1 | Focused: the figure's next attack or attribute test adds a green die; then the condition goes. | Focused attacker. | One extra green die; focused removed after the attack. | sure |
| C2 | Hidden: an attack against the figure has 2 less accuracy; when the figure attacks it gains 1 surge, and hidden goes after its attack. | Hidden defender at distance 4, accuracy 5. | Miss. | sure |
| C3 | Stunned: the figure can't attack or move; it can spend an action to discard stunned. | Stunned figure tries to move. | Refused; an action discards it. | check |
| C4 | Bleeding: when the figure performs an action it suffers 1 strain (a hero) or 1 damage (otherwise); it can spend an action to discard bleeding. | Bleeding stormtrooper moves. | 1 damage. | check |
| C5 | Weakened: the figure's attacks and defence are worse (by one surge or one block). | Weakened attacker. | As confirmed. | check |
| C6 | A figure can't have two of the same condition. | Stun a stunned figure. | No change. | sure |

## 7. Health, wounds and defeat

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| H1 | A figure that isn't a hero is defeated, and removed, when its damage reaches its health. | Stormtrooper with health 3 takes 3. | Defeated. | sure |
| H2 | A hero whose damage reaches its health is wounded: damage is removed, its sheet turns to the wounded side, strain past the wounded endurance is discarded, and it carries on with the normal activation rules. | Hero health 10 takes 10. | Wounded, damage 0. | sure (Learn to Play, 12 November) |
| H3 | A wounded hero who is defeated withdraws: its figure leaves the map, it can no longer activate, and it is out of the mission. | Wounded hero takes damage equal to its health. | Withdrawn; never offered an activation again. | sure (Learn to Play, 12 November) |
| H4 | A hero's strain can't exceed its endurance; strain past it is suffered as damage instead. | Endurance 4, strain 4, suffer 1 strain. | 1 damage. | sure |
| H5 | Rest (a hero's action): recover strain equal to endurance; any left over heals damage. | Strain 2, damage 5, endurance 4. | Strain 0, damage 3. | sure |
| H6 | In a campaign the Rebels lose the mission when every hero is wounded, unless the mission says otherwise. | Two heroes, both wounded. | Mission over: Imperial win. | sure |

## 8. Interacting

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| I1 | Any figure in or next to a closed door's squares can interact to open it (Imperial figures too, unless the mission locks the door to them); the door is removed and stays open. | `yard`: R at 5,2 opens door-north. | Door open; the north room is now reachable. | sure (Learn to Play, 12 November) |
| I2 | A hero in or next to a crate's square can interact to take it (and draw a supply card). | `yard`: hero at 5,7. | Crate taken. | sure (Learn to Play, 12 November) |
| I3 | Terminals and mission tokens are interacted with as the mission says, from their own square or one next to it. | Mission script on `yard` terminal-red. | The script's effect fires. | sure (Learn to Play, 12 November) |
| I4 | Imperial figures interact with tokens only where the mission allows; they may open doors unless the mission locks them (Aftermath does). | Stormtrooper next to a crate; next to a door the mission locks. | Both refused unless the mission allows them. | sure (Learn to Play, 12 November) |
| I5 | Opening a door is reported to the mission script. | Script event "when door-north opens". | Fires once. | sure |

## 9. Threat, deployment and reinforcement

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| D1 | The Imperial player spends threat to deploy groups and reinforce figures in the status phase's deploy and reinforce step, and when a mission event says. | Threat 6, a group costing 6. | Deployed; threat 0. | sure (Learn to Play, 12 November) for the status phase; check: other timings |
| D2 | A deployed group's figures are placed at the mission's deployment point, each as close to it as possible on empty squares, the point's own square included. | `yard` green point, a group of three. | Three figures on the nearest empty squares to 7,1. | sure |
| D3 | Reinforcing returns one defeated figure to a group whose card is on the table, for the unit's reinforcement cost. When a group's last figure is defeated its card goes back to the Imperial hand, so it must be deployed again instead. | A group of three with one defeated, threat 2, cost 2; a group of one defeated. | Back to three, threat 0; the group of one is refused. | sure (Learn to Play, 12 November) |
| D4 | A group can't grow past its starting size. | Reinforce a full group. | Refused. | sure |
| D5 | A group deployed during the round can't activate in that round. | Deploy at the end of round 1. | First activation in round 2. | check |
| D6 | The threat level is set by the mission; the Imperial player gains that much threat at each status phase. | Threat level 3, three rounds. | 9 threat gained. | sure |

## 10. Mission scripts

| Id | Rule | Test position | Expected | Sure |
| --- | --- | --- | --- | --- |
| S1 | Each side's current win and loss conditions are part of the state and shown to both sides once they're public. | A script that changes the Rebel goal on an event. | Both sides' views show the new goal after the event, not before. | sure |
| S2 | Events have a condition and effects (reveal a briefing part, open a door, deploy a group, change a goal, end the mission). Each event fires at most as often as it says. | "Once" event whose condition becomes true twice. | Fires once. | sure |
| S3 | Hidden parts of the script (unrevealed events, reinforcement plans) never reach a Rebel seat's view. | Paired views differing only in unrevealed parts. | Identical Rebel views. | sure |
| S4 | The mission ends when an end condition holds, and the right side is declared the winner. | Script with a round limit of 6. | Ends after round 6 with the stated winner. | sure |

## Still to settle

- Every **check** above, against the Rules Reference Guide. It caches once the Learn to Play PDF object on the table is switched to its Rules Reference Guide state; then each takes minutes.
- Aftermath's units and their numbers are settled: the mission entry in the Learn to Play names them (`missions/aftermath.lua`) and the deployment cards give their numbers (`tactics/units.lua`, tested by `test/ia-units.lua`).
