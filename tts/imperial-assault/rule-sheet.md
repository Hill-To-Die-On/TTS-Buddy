# Imperial Assault: Buddy's rule sheet for the core game

**Trust: checked.** Written by Buddy on 11 November 2026, in Buddy's own words, and checked on 12 November against The User's copies of the Rules Reference Guide and the official FAQ, with the condition cards printed in the Learn to Play and Return to Hoth books, and the Hidden and Bleeding cards read on cards.boardwars.eu. The books are the authority; the Rules Reference Guide wins over the Learn to Play, the FAQ wins over both, cards can override the guide, and mission rules override cards. [rules-coverage.md](rules-coverage.md) gives each rule a test position and its source.

## The game

A campaign is a series of missions. One to four players run the Rebel heroes. One player runs the Empire, and that player is also the games master: they read the mission out, keep its secrets until they are revealed, and play every Imperial figure. Each mission has its own map, goals for both sides and story events. Between missions the campaign moves on: rewards, experience and gear for the heroes, upgrades and influence for the Empire, and a choice of what to play next.

Buddy plays the Empire and the games master. Everything the Rebels may know is public; the Empire's agenda cards, the deployment cards in its hand and reserve, class upgrades not yet played, deployment points on the map and the unrevealed parts of a mission are hidden from them.

## Setting up a mission

The mission says which map to build, where the heroes enter, which Imperial groups start on the map (initial groups), which are held back (reserved groups) and how many the Empire may choose for its hand (open groups), where the doors, terminals, crates and tokens go, and what each side must do. Threat starts at 0 and the round at 1. The heroes start in and around the entrance with their health full and strain cleared, each bringing at most one armour, two weapons and three pieces of equipment.

## A round

Each round has two parts.

1. **Activation.** In a campaign the Rebels start; in a skirmish, the player with initiative. The sides take turns: one hero (or Rebel ally), then one Imperial deployment group. When one side has nothing left to activate, the other side activates everything it has left. Activating a group exhausts its card, and its figures act one at a time, each finishing both actions before the next begins. A hero with two activation tokens takes its second only after every hero has had a first.
2. **Status**, in a campaign:
   1. the Empire gains threat equal to the threat level (threat never goes below 0 or above 20);
   2. every card is readied, and every hero's activation tokens;
   3. the Empire may deploy groups from its hand, paying their cost in threat, and reinforce;
   4. end-of-round effects: mission rules first, then the Empire's abilities, then the Rebels';
   5. the round counter goes up.

   In a skirmish: ready every card, draw command cards, end-of-round effects, and initiative passes. There is no threat.

## An activation

A figure takes two actions. It may take the same action twice, with two exceptions: a figure with a deployment card attacks with only one of its actions (heroes may attack with both), and each special action can be taken only once an activation. The actions are:
- **Move:** gain movement points equal to the figure's speed.
- **Attack:** one attack, ranged or melee, as its card or weapon says.
- **Interact:** open a door beside it, take a crate, use a terminal, pick up a token, or whatever the mission allows.
- **Rest** (heroes only): recover strain equal to the hero's endurance; any recovery left over heals damage.
- **Special actions**, marked as actions on cards.

Movement points can be spent before or after any action, but not in the middle of one, and any left at the end of the activation are lost. A figure defeated during its activation stops there.

## Moving

- Entering a square costs 1 movement point, 1 more for difficult terrain, and 1 more for a hostile figure there (so 3 for both). Leaving costs nothing extra.
- A figure may move through other figures' squares but never end its movement in one.
- Walls, closed doors, blocking terrain, impassable terrain (a space or an edge) and the map edge can't be moved through.
- Moving diagonally is allowed, past the end of a single wall or the corner of a single blocked or impassable square, but not through a corner where two such obstacles meet across the diagonal. Figures beside the corner never get in the way.
- A hero may suffer 1 strain to gain 1 movement point, at most twice an activation, never past their endurance.
- **Large figures** can't move diagonally. Turning the base a quarter costs 1 movement point and must keep at least half the squares it had. Terrain and figures cost them extra only once a point.
- **Mobile** figures pay nothing extra for difficult terrain or hostile figures, and may move through and stop in blocking and impassable terrain.
- **Massive** figures move as Mobile ones, and may also stop on other figures, which are pushed to the closest empty squares (friendly figures first); after that they can't move again that activation. They can't enter a square with another Massive figure, and in a campaign they can't enter interior spaces.
- Placing a figure isn't moving: no movement points, but only where it could end a move.

## Seeing and range

- **Line of sight:** from one corner of the attacker's square, trace two lines to two corners of the target's square that share an edge. The two lines may not overlap. Lines may start and end on any corner, and may run along and touch walls, doors, figures and blocked squares. A line is blocked if it crosses through a wall or closed door, enters a square with blocking terrain or another figure, or passes through a corner where walls and blocking terrain meet it from both sides. A figure and a wall, or two figures, diagonally at a corner don't block.
- Adjacent figures always see each other. Figures either side of the end of a wall see each other, but they aren't adjacent.
- Sight need not be two-way: a figure leaning out of cover can see one that can't see it back.
- No figure blocks sight to or from a Massive figure. A Mobile or Massive figure standing in blocking terrain can still be seen and counted to.
- **Adjacent** squares share an edge or a corner, unless the edge is a wall, blocking terrain or a door, or the corner is a diagonal intersection of walls and blocking terrain.
- **Counting spaces** is counting the movement points a figure would need, with figures, difficult and impassable terrain costing nothing extra; it never goes through walls, doors or blocking terrain.
- **Melee** attacks target a figure adjacent to (or in the same square as) the attacker, or with Reach one up to two spaces away and in sight. No accuracy is needed.
- **Ranged** attacks can target any hostile figure in sight; accuracy decides whether they reach. An adjacent target needs at least 1 accuracy.
- **Large targets:** the attacker picks one of their squares; it is used for sight, counting and Blast.

## Attacking

1. The attacker declares a target (a hero names the weapon it uses).
2. The attacker rolls their attack dice while the defender rolls their defence dice. A focused attacker must add a green die.
3. Rerolls: abilities that reroll dice are used now, the attacker's first. No die can be rerolled more than once an attack.
4. Modifiers: conditions and abilities that add or remove results apply, and each evade removes one surge.
5. The attacker spends the surges left on their surge abilities, each ability once an attack. A hero may spend one surge to recover one strain. Unspent surges are lost.
6. A dodge means a miss; so does a ranged attack whose total accuracy is less than the spaces to the target.
7. Otherwise the target suffers damage equal to the attack's damage minus the defence's block, never less than 0. Pierce ignores that much block.

After the attack resolves, conditions from it apply, but only if the target suffered at least 1 damage: harmful ones to the target, beneficial ones (Focus) to the attacker. Blast and Cleave need damage too, and their damage isn't reduced by block. Recover works even on a miss. Damage suffered outside an attack is never reduced by block.

The dice are four attack colours, red, blue, green and yellow, and two defence colours, black and white. Their faces are listed in [rules-coverage.md](rules-coverage.md), taken from the mod's own dice table:
- **Red** hits hardest but adds no accuracy.
- **Blue** has the most accuracy.
- **Green** and **yellow** sit between the two, and yellow brings the most surges.
- **Black** blocks more.
- **White** evades more, and has a dodge face and a blank face.

## Conditions

- **Focused:** add a green die to the next attack or attribute test (it must be used then), then discard.
- **Hidden:** attacks against the figure have 2 less accuracy; its own next attack gains a surge, and then hidden is discarded.
- **Stunned:** the figure can't attack or leave its square of its own accord; it can spend an action to discard the condition.
- **Bleeding:** during its own activation, after each action other than discarding the condition, the figure suffers 1 strain (damage, for a figure with no endurance left). Discarding it is a special action, so once an activation.
- **Weakened:** 1 fewer surge when attacking, 1 fewer evade when defending; discarded at the end of the figure's own activation.

A figure never has two of the same condition.

## Health, wounds and strain

- A figure with a deployment card is defeated when its damage reaches its health.
- A hero who reaches their health is wounded instead: the damage is cleared, the sheet turns to its weaker wounded side, strain past the new endurance is discarded, and the hero plays on. A wounded hero who is defeated again withdraws: off the map, and no more activations this mission.
- Strain can't go past a hero's endurance; anything beyond it becomes damage. Other figures suffer damage instead of strain.
- In a campaign mission the Rebels usually lose if every hero is wounded; the mission says.

## Attribute tests

Heroes test strength, insight or tech by rolling the dice under that attribute on their sheet; each surge is a success. A test that needs several successes and gets too few fails, but leaves its successes beside what was tested, and the next try adds them. An elite Imperial figure gets one success automatically, a regular one none.

## Doors, crates, terminals and tokens

- A figure in a square beside a closed door can open it with an interact; the door is removed and stays open. Locked doors open only as the mission says.
- During a campaign a hero on or beside a crate can take it and draw a supply card.
- Terminals and mission tokens do what the mission says, used from their own square or beside it. Doors are the only objects that block movement and sight.
- Missions say which figures may interact with what; Buddy's default keeps tokens to the Rebels and lets any figure open unlocked doors.

## The Empire's side

- **Threat** is the Empire's budget, raised each status phase by the threat level and spent in the status phase:
  - to deploy groups from its hand at active deployment points (green ones from the start; red, blue and yellow only when the mission says), figures placed in and nearest to the point. A deployed card goes on the table ready. Initial and reserved groups cost nothing;
  - to reinforce a figure lost from a group that still has a figure on the map, never past its starting size. A group whose last figure falls goes back to the hand.
- **The Empire's other tools:**
  - an Imperial class deck of upgrades bought with experience;
  - agenda cards bought with influence, some secret until played, some starting side missions;
  - deployment cards for each unit.

## Fewer than four heroes

A two-hero campaign gives each hero the Legendary reward card: +10 health and a second activation token every mission. A three-hero campaign gives each the Heroic card: +3 health, and one hero holds a second activation token, passing it to another hero at the end of each round. A hero readies its class and item cards at the start of each of its activations. Missions themselves don't change with the number of heroes, beyond rewards counted per hero.

## Between missions

After each mission:
- the winner gets the mission's reward;
- the heroes gain experience and credits (and 50 credits for each crate claimed), and spend them on class cards and gear from the item decks, in tiers that rise as the campaign goes on;
- the Empire gains experience and influence, and spends them on class cards and agenda cards;
- wounded heroes recover fully;
- the next mission is chosen from the story missions and side missions in play.

The mod keeps the campaign log for each campaign as a sheet of boxes and counters.

## Winning a mission

Each mission states both sides' goals and changes them as its events fire: for example, the Rebels win by destroying terminals before a round limit, and the Empire wins when every hero is wounded or time runs out. The games master declares the end as soon as either side's goal is met; when two endings happen at once in a campaign, the Imperial player picks which applies.
