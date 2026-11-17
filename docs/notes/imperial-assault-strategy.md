# Imperial Assault: role profiles and team tactics

Written 17 November 2026 for [the strategy design](../strategy.md). This is the worked example of Buddy's strategy layer in Imperial Assault: what each figure is for, how its abilities, class cards, items and surges change that, and how a side works together. Everything here is Buddy's own reading of the numbers in `tts/imperial-assault/tactics/units.lua` and `campaign/cards.lua`, in our own words. No card text, no art.

The profiles below are what the derived role profile (strategy design, section 2) should produce from the unit data. They are the expected answers for its tests, not hand-written rules for the player. Where a line depends on a rule reading the tactics engine hasn't confirmed, it says so.

## How to read a profile

Each figure gets scores on these axes, worked out from its data:

| Axis | Worked out from |
|---|---|
| Durability | health, defence dice (expected blocks and evades), printed block or evade, Protector or Sentinel next to it, armour |
| Damage | expected damage from `IAEval` at 1, 3 and 5 spaces against a black and a white defence die |
| Object work | expected damage against an object's block with no defence dice (Target of Opportunity's archive door: 5 block), so pierce and flat damage count most |
| Tests | the attribute dice for strength, insight and tech, as the chance of 1 and 2 successes |
| Reach | speed, Mobile, ranged or melee, Reach, movement abilities |
| Support | abilities that give another figure an action, movement, focus, a reroll, health or block |
| Control | stun, strain, push, Blast, Cleave, abilities that hit several figures |
| Burst | once-a-round or exhaust abilities that spike one activation |

Roles are the top axes relative to the rest of the side, so the same figure can be the tank in one party and the striker in another. The labels Buddy uses: **tank**, **striker** (melee or ranged), **sniper**, **support**, **controller**, **runner** (objectives that need movement or tests), **breaker** (doors and objects), **screen** (cheap bodies that block lanes), **hunter** (finishes isolated or hurt targets).

## The Core heroes

Starting weapons as in `units.lua`. Class cards are named by their ids in `T.CLASS_CARDS`.

### Fenn Signis
- **Profile:** ranged striker with a black defence die, so tougher than most shooters. Middling tests everywhere.
- **Best use:** holds a firing line 3 to 4 spaces from the fight, behind cover, and shoots the figure that most threatens the plan. Havoc Shot's Blast makes him good against Troopers bunched for Squad Training.
- **Alone:** Lone Wolf (healthy side) pays him strain back for standing apart, so his natural post is a flank, not the middle of the party.
- **Class cards that change his job:** `trenchFighter` (+2 damage within 3) and `weaponExpert` (pierce and accuracy) make him the party's breaker for objects with block. `tacticalMovement` makes him support for a runner who needs two more spaces. `rebelElite` pushes him towards tank.
- **Surges:** damage when the shot already lands, accuracy at long range.

### Gaarkhan
- **Profile:** melee striker and tank: the most health and a black die. Weak insight, so a poor terminal hand.
- **Best use:** Charge to reach a figure that blocks a doorway or guards a terminal and remove it in one activation. He is the right figure to stand in a doorway the Empire wants.
- **Rage** makes him want to be hit hard once: a Gaarkhan who took 3 damage attacks focused, so the plan prefers to send him first into a lane.
- **Class cards:** `viciousStrike`, `ferocity` and `unstoppable` raise his breaker score; `brutalCleave` and `rampage` raise control against groups; `wookieeLoyalty` and `wookieeFortitude` raise tank and self-care.
- **Surges:** pierce against a single tough target or an object with block; Cleave when two Troopers stand together.

### Diala Passil
- **Profile:** melee striker with Reach and the best insight, on a white die, so fragile under fire. Five endurance gives her strain to spend.
- **Best use:** Precise Strike strips a defence die, so she is best against a figure with one big defence die (Royal Guard, Nexu, an officer). It does nothing against an object with no defence dice, so she is a poor breaker for Target of Opportunity's door.
- **Class cards:** `artOfMovement` makes her a runner (hostile figures and difficult terrain cost nothing extra); `forceThrow` makes her a controller who can push a blocker out of a doorway; `battleMeditation` and `forceAdept` make her support for whoever attacks next; `wayOfTheSarlacc` and `snapKick` raise control when surrounded.
- **Surges:** Stun on the figure most likely to hurt a partner, else damage.

### Gideon Argus
- **Profile:** support. Modest attack, black die, good insight. Command is the whole point of him.
- **Best use:** Command gives a partner within 3 spaces a move or an attack. The plan uses it on the figure whose next attack does most for the objective, which turns one strong hero into two attacks a round on the bottleneck. Disabling Shot (healthy side) adds Stun to his own shots.
- **Class cards:** `airOfCommand` widens Command to any partner in sight; `masterstroke` gives a second Command; `hammerAndAnvil` and `calledShot` raise support for focus fire; `rallyingShout` gives strain back to a hero about to push.
- **Timing:** he should act just before the hero he commands would otherwise act, so the plan orders activations around him.

### Jyn Odan
- **Profile:** fast skirmisher (speed 5) and the best tech dice of the Core six with Mak. White die.
- **Best use:** a runner for terminals and tokens, and an interrupter: Quick Draw shoots a hostile figure as it starts its activation, so she is best posted where the figure that threatens the runner must act. Opportunist (healthy side) lets her step after a hit, out of sight.
- **Class cards:** `trickShot` lets her shoot around corners from up to 3 spaces away; `cheapShot` adds damage and Stun to Quick Draw; `sidewinder` and `quickAsAWhip` make her harder to pin down; `smugglersLuck` rerolls a failed test.

### Mak Eshka'rey
- **Profile:** sniper: long-range blue dice, white die, the best tech dice with Jyn.
- **Best use:** Covert (healthy side) makes him unseen beyond 4 spaces, and Ambush adds pierce against a target that can't see him, so his post is 5 or more spaces out with a sight line the target lacks. He is also a terminal specialist: `expertise` gives him another action after interacting.
- **Class cards:** `targetAcquired` ignores figures in the line; `noEscape` attacks again; `decoy` and `disengage` keep him alive when caught.
- **Wounded,** he loses Covert, so the plan pulls a wounded Mak back rather than keeping him on a firing post.

## The Imperial groups

Every Imperial unit in `units.lua`. The Empire's figures are mostly cheap bodies with one or two specialists, so the plan thinks in groups.

| Group | Profile | Best use |
|---|---|---|
| Stormtrooper (and Elite) | screen and ranged striker in threes; Squad Training rewards standing together | a firing line across a lane, two squares apart from the next group; the bodies that stand in doorways and on terminals. Elites trade for more threat and a Last Stand focus |
| Imperial Officer (and Elite) | support; fragile | Order moves (Elite: also attacks) a figure that gains most. Stays out of sight behind a screen; the Rebels' first target, so the plan keeps it covered |
| Probe Droid (and Elite) | screen and hunter; Mobile; Self-Destruct | a cheap blocker on a door or a terminal, and a bomb next to two heroes at the end of a round |
| Royal Guard (and Elite) | tank and bodyguard; Sentinel adds block to a neighbour; Reach melee | stands beside the Officer, a terminal or the figure the Rebels must kill; a wall in a corridor |
| Royal Guard Champion | melee striker and tank | Brutality hits two heroes; Executor punishes the Rebels for killing a figure near it |
| E-Web Engineer (and Elite) | fixed heavy gun; Assault; Tripod | placed once, on a square that covers the Rebels' objective lane with long sight. It should not move after it has attacked, so it deploys where it can fire every round |
| Nexu (and Elite) | hunter; fast, Pounce, Bleed | goes for the isolated or wounded hero, and for the runner who left the party |
| AT-ST | ranged striker, tank and lane denial; Blast; can't hit adjacent figures. Not the Core's breaker: derived roles give that to Vader (Pierce 3), see the note below the table | holds a long lane; heroes hug it to stay safe, so the plan keeps a screen next to it |
| General Weiss | leader and heavy gun in an AT-ST | General's Orders moves two figures; deploys behind the lines |
| Darth Vader | striker and tank; Force Choke ignores sight | the closer for a wounded hero, and the reason the Rebels must spread out |
| IG-88 | ranged striker with Assault; Relentless strains | picks off a strained hero; two attacks a round on one target |
| Trandoshan Hunter (and Elite) | hunter; Relentless; extra damage next to the target | closes on a hero with low strain to spare, and finishes hurt heroes |

Derived on 17 November 2026 by `tts/imperial-assault/strategy/roles.lua` (phase S2, tested in `test/ia-roles.lua`): every row above matches except the AT-ST. Against a door with 5 block and no defence dice the Core Imperial figures score, in expected damage per attack, Darth Vader 3.2, the Royal Guard Champion 2.1, General Weiss 2.0 and the AT-ST 1.6, so the Core's breaker is Vader (his Pierce 3 surge), and the AT-ST is a ranged striker and tank whose Blast makes it a lane-denial figure. Derived roles can add to the table: Diala also reads as a controller (her Stun surge), Weiss as a controller, and Jyn as a hunter (her speed and Quick Draw burst).

## How cards, items, surges and conditions move a profile

- **Class cards** add to the axes their effects touch: flat damage and pierce to object work, health to durability, movement to reach, actions or rerolls for others to support. Exhausted cards drop out until the status phase, so the profile has a "now" and a "fresh" value. An exhausted Quick Draw is public, and so is the gap it leaves.
- **Items** do the same: a pierce weapon or `extendedHaft` raises object work, armour raises durability. A melee hero given a ranged weapon changes role.
- **Surges** don't change a role, but the profile records which surge abilities matter for each job, so a breaker values pierce and a controller values Stun. The floor player already spends surges as well as the dice allow.
- **Wounded side:** lower speed, endurance and attributes, and the healthy-only abilities (Lone Wolf, Disabling Shot, Opportunist, Covert) are lost. A wounded hero's profile is recomputed and its role often changes.
- **Strain:** a hero at or near its endurance can't push or pay for abilities; its profile is lower until it rests.

## Team tactics

### Rebels
- **The objective first.** Every round the team plan names the objective that wins and the step it is on, works out how many rounds each step takes with the pieces it has, and checks that against the round limit. Kills are worth what they do for the plan: a blocker in a doorway, a guard adding block to a terminal, the figure about to wound a hero.
- **Specialists on the bottleneck.** The figure with the best rate on the slowest step does that step: tech dice on a terminal test, pierce and flat damage on a door with block, speed on a token run.
- **Screens and escorts.** The others stand between the specialist and the figures that threaten it, in squares the Imperial figures need.
- **Combos with timing.**
  - Gideon's Command on the hero whose attack matters most, just before it would act anyway.
  - Diala's `forceAdept` reroll or `battleMeditation` focus for the hero about to attack the objective; Fenn's `tacticalMovement` for the hero two spaces short of a terminal or a doorway. Which way round depends on who acts first, so the plan orders activations.
  - Diala's `forceThrow` to push a blocker out of a doorway, then Gaarkhan's Charge through it.
  - Gaarkhan takes the first hit in a lane, so Rage focuses him for the attack after.
- **Don't split without a reason.** A runner going alone is worth it only when the plan says the rounds can't be met otherwise, and then the Nexu and Trandoshans are the threat to watch.

### Target of Opportunity, worked through
The mission is the one the live run lost (17 November 2026). Read with today's tactics engine:

- **The archive door can't be hurt with starting gear.** It has 8 health and 5 block, with no defence dice. `IAEval` gives every Core hero an expected 0.00 damage against it, and a freed Saboteur 0.06 before its door bonus. So "attack the door" scores nothing, and a one-move scorer never tries.
- **The enabler chain.** A hero with good tech dice (Jyn or Mak, else Diala) takes the terminal test (2 successes) to unlock the Cell; opening the Cell frees the two Saboteurs, who become Rebel allies, can't be defeated (only incapacitated), and add a surge against the archive door. Their pierce surges, used twice with Overload, are what can get through 5 block. Heroes with damage and pierce cards (`trenchFighter`, `weaponExpert`, `viciousStrike`, focus) add to it.
- **Where today's players stop.** In an offline trace (17 November 2026, seeds 1 to 6), two Rebel Buddies with Mak passed the terminal test in every game and then never opened the unlocked Cell door, because opening it gains nothing until the Saboteurs it frees are counted as an enabler.
- **The data core** behind the door has 6 health and no defence: any two hero attacks finish it.
- **The clock.** Six rounds. A good plan: round 1 to 2, the tech hero reaches and passes the terminal while the others screen it and clear the Officer; round 2 to 3, the Cell opens and the Saboteurs work on the door with the heroes' strongest hits; round 4 to 5, through the door and onto the core. That leaves no slack for trading shots with Troopers.
- **What the Rebels don't know.** The Royal Guards that arrive when the door opens are a hidden event. The Rebel plan can't count on knowing it, but a tendency learned in the play group ("doors to an objective bring reinforcements") can make the plan keep a screen ready.

Whether the door's 5 block makes the mission winnable for three Core heroes without cards is a balance question for the game, not a Buddy bug. The mission file reads the guide correctly (checked against the book's crop on 17 November 2026).

### Empire
- **Hold the clock.** When a round limit wins, every Imperial figure is worth what it delays: bodies on terminals and in doorways, the E-Web on the objective lane, reinforcements where the Rebels must go next.
- **Focus on one hero** when wounding every hero wins; the Nexu and Trandoshans for the isolated one, Vader or the Champion for the wounded one.
- **Read the Rebels' plan from the board.** The hero walking to the terminal is the runner; the one with pierce cards near the door is the breaker. Those are the priority targets, ahead of the healthiest hero.
- **Keep the Officer behind a screen** and order the figure that gains most; keep Royal Guards beside what must not fall.
- **Threat** goes where the Rebels' next step is, not where the last fight was.
