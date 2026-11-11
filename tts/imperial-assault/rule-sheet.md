# Imperial Assault: Buddy's rule sheet for the core game

**Trust: drafted.** Written by Buddy on 11 November 2026, in Buddy's own words, from what Buddy knows of the game. The Rules Reference Guide and the Learn to Play book are in the mod as PDFs, but neither is in this PC's cache, so nothing here has been checked against them yet. The books are the authority. Points Buddy is unsure of are marked *(check)*; [rules-coverage.md](rules-coverage.md) gives each rule a test position.

## The game

A campaign is a series of missions. One to four players run the Rebel heroes. One player runs the Empire, and that player is also the games master: they read the mission out, keep its secrets until they are revealed, and play every Imperial figure. Each mission has its own map, goals for both sides and story events. Between missions the campaign moves on: rewards, experience and gear for the heroes, upgrades and influence for the Empire, and a choice of what to play next.

Buddy plays the Empire and the games master. Everything the Rebels may know is public; the Empire's agenda cards, class upgrades not yet played and the unrevealed parts of a mission are hidden from them.

## Setting up a mission

The mission says which map to build, where the heroes enter, which Imperial groups start on the map and which are held back as reserves, where the doors, terminals, crates and tokens go, the starting threat and threat level, and what each side must do. The heroes start at the entrance with their health full, strain cleared and their gear in hand.

## A round

Each round has two parts.

1. **Activation.** The Rebels start. The sides take turns: the Rebels activate one hero, then the Empire activates one deployment group. When one side has nothing left to activate, the other side activates everything it has left. Activating a group exhausts its card, and its figures act one at a time, each finishing before the next begins.
2. **Status.** Every card is readied, end-of-round effects happen, the Empire gains threat equal to the threat level, mission events that wait for the end of the round fire, and the round counter goes up.

## An activation

A figure takes two actions. It can take the same action twice, except that it can attack only once per activation unless an ability says otherwise. The actions are:
- **Move:** gain movement points equal to the figure's speed.
- **Attack:** one attack, ranged or melee, as its card says.
- **Interact:** open an adjacent door, take a crate, use a terminal, pick up a token, or whatever the mission allows.
- **Rest** (heroes only): recover strain equal to the hero's endurance; any recovery left over heals damage.
- **Special actions**, marked as actions on cards.

## Moving

- Entering a square costs 1 movement point, or 2 if it is difficult terrain. Moving diagonally is allowed.
- Walls, closed doors, blocking terrain and the map edge can't be crossed. Impassable terrain can't be entered either *(check: Buddy reads it as not blocking sight)*.
- A figure may pass through a friendly figure's square, but not end there. Entering a square with a hostile figure costs 1 more point, and the move can't end there either.
- Movement points last until the end of the activation, so a figure can move, attack and move again with what is left.
- A hero may suffer strain to gain extra movement points *(check: up to 2 per activation)*.
- Diagonal steps past the corner of a wall or blocking terrain *(check: Buddy assumes they are not allowed when either side of the corner is closed)*.
- Large figures cover several squares and follow their own movement traits *(check)*.

## Seeing and range

- **Line of sight:** from a corner of the attacker's square, two lines are traced to two adjacent corners of the target's square. Walls, closed doors, blocking terrain and other figures' squares block the lines. Only touching an obstacle's corner or edge doesn't block them *(check the exact rule)*.
- **Distance** is counted in squares as a figure would move, ignoring figures and terrain costs but not walls *(check)*.
- **Melee** attacks need an adjacent target, or a target two squares away with Reach.
- **Ranged** attacks can target any figure in sight; whether they reach is decided by accuracy.

## Attacking

1. The attacker declares a target in line of sight.
2. The attacker rolls their attack dice and the defender rolls their defence dice.
3. Rerolls and modifiers are applied.
4. Each evade the defender rolled cancels one of the attacker's surges.
5. The attacker spends the surges left on their surge abilities, each ability once per attack.
6. Results:
   - a dodge means a miss;
   - a ranged attack misses if its total accuracy is less than the distance;
   - otherwise the target suffers damage equal to the attack's damage minus the defence's block, never less than 0.
7. Conditions from the attack are applied.

The dice are four attack colours, red, blue, green and yellow, and two defence colours, black and white. Their faces are listed in [rules-coverage.md](rules-coverage.md), taken from the mod's own dice table:
- **Red** hits hardest but adds no accuracy.
- **Blue** has the most accuracy.
- **Green** and **yellow** sit between the two, and yellow brings the most surges.
- **Black** blocks more.
- **White** evades more, and has a dodge face and a blank face.

## Conditions

- **Focused:** add a green die to the next attack or test, then discard.
- **Hidden:** attacks against the figure have 2 less accuracy; its own next attack gains a surge, and then hidden is discarded.
- **Stunned:** the figure can't attack or move; it can spend an action to discard the condition *(check)*.
- **Bleeding:** each action costs the figure 1 strain (a hero) or 1 damage (anyone else) until it spends an action to discard the condition *(check)*.
- **Weakened:** its attacks and defence are weaker *(check the exact effect)*.

A figure never has two of the same condition.

## Health, wounds and strain

- An Imperial figure is defeated when its damage reaches its health.
- A hero who reaches their health is wounded instead: the damage is cleared, the sheet turns to its weaker wounded side, and the hero plays on. A wounded hero who is defeated again is withdrawn from the mission *(check what they may still do)*.
- Strain can't go past a hero's endurance; anything beyond it becomes damage.
- In a campaign mission the Rebels lose if every hero is wounded, unless the mission says otherwise.

## Doors, crates, terminals and tokens

- A figure next to a closed door can open it with an interact. Open doors stay open.
- A hero on or beside a crate can take it and draw a supply card *(check: on or beside)*.
- Terminals and mission tokens do what the mission says.
- Imperial figures interact only where the mission lets them *(check)*.

## The Empire's side

- **Threat** is the Empire's budget, raised each status phase by the threat level. The mission sets when it can be spent:
  - to deploy reserve groups and new groups at active deployment points, with figures placed on the nearest empty squares;
  - to reinforce a group already on the map with figures it has lost, never past its starting size.

  A group deployed during a round waits until the next round to activate *(check)*.
- **The Empire's other tools:**
  - an Imperial class deck of upgrades bought with experience;
  - agenda cards bought with influence, some secret until played, some starting side missions;
  - deployment cards for each unit.

## Between missions

After each mission:
- the winner gets the mission's reward;
- the heroes gain experience and credits, and spend them on class cards and gear from the item decks, in tiers that rise as the campaign goes on;
- the Empire gains experience and influence, and spends them on class cards and agenda cards;
- the next mission is chosen from the story missions and side missions in play.

The mod keeps the campaign log for each campaign as a sheet of boxes and counters.

## Winning a mission

Each mission states both sides' goals and changes them as its events fire: for example, the Rebels win by destroying terminals before a round limit, and the Empire wins when every hero is wounded or time runs out. The games master declares the end as soon as either side's goal is met.
