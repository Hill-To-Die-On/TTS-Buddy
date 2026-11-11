# Horrified, Universal Monsters: Buddy's rule sheet

**Trust: drafted.** Written by Buddy on 11 November 2026 from the rulebook in the Workshop mod, in Buddy's own words, and corrected the same day after viewing the cards, board and Monster mats. Nothing here has been checked by playing yet. The rulebook stays the authority. The cards, the map and the mats are in [data.lua](data.lua); the rules logic is [rules.lua](rules.lua).

## The game

Everyone plays together against the Monsters, and everyone wins or loses together. You win as soon as every Monster in the game is defeated. You lose at once if:
- the Terror marker reaches the skull at the end of its track (each defeated Hero or Villager moves it up one), or
- a Monster card has to be drawn and the deck is empty. After the last card is resolved there is still one final Hero Phase.

Difficulty is the number of Monsters: 2 for a first game (Dracula and the Creature are suggested), 3 standard, 4 hard. Frankenstein and the Bride always come together and count as one choice.

## Setup

- Terror marker on 0 (on 3 when one person plays alone). Shuffle the Monster deck face down.
- Lay out the chosen Monsters' mats in Frenzy Order (lowest first) and do each Monster's own setup. Put the Frenzy marker on the lowest mat. The setup steps are printed on the back of every mat (the mod leaves one spare mat face down by the Frankenstein mat for reading them):
  - Dracula starts at the Crypt, with an unsmashed coffin at each of the Crypt, the Dungeon, the Graveyard and the Cave.
  - The Mummy starts at the Museum. Scarabs 1, 2 and 3 go face up on spots 4, 5 and 6 in a random order, scarabs 4, 5 and 6 on spots 1, 2 and 3, and the centre spot stays empty.
  - Frankenstein starts at the Graveyard and the Bride at the Dungeon, both humanity dials at 0.
  - The Creature starts in the Lagoon, with the boat on Start.
  - The Wolf Man starts at the Mansion, with the Cure on his mat.
  - The Invisible Man starts at the Inn.
- Each player gets a Hero, places it at the Hero's starting place, and gets one Perk card face up.
- All 60 Items go in the bag. Draw 12 and put each on the place printed on it.
- In the mod, unpacking the set and pressing Start Game does the shuffling, the 12 Items and one Perk per seated player.

## A turn

Players take turns clockwise. Each turn is a Hero Phase and then a Monster Phase.

**Hero Phase.** Take up to as many actions as your Hero has (3 to 5). Actions can repeat and come in any order.
- **Move** to an adjacent space along a lit path, taking any Villagers in your space with you. Heroes and Villagers never enter water; the river can only be crossed at the two bridges. Monsters never block movement.
- **Guide** one Villager one space: from your space to an adjacent one, or from an adjacent one into yours.
- **Pick up** any number of Items in your space.
- **Share**: Heroes in your space may hand any Items to each other.
- **Advance** a Monster's task at the place its mat names, by spending Items as that Monster requires.
- **Defeat** a Monster in its space once its task is done, by spending the Items it requires.
- **Special action** of your Hero, if it has one. It costs an action and can repeat.

Any player may play Perk cards during any Hero Phase. A Perk costs no action and goes to a face-up discard. Asking first: you need a player's say-so to move their Hero or use their Items.

**Villagers.** A Villager who reaches their safe place (named on their mover) leaves the board at once, and the current player draws a Perk card. That counts however they got there: walked by a Hero, guided, nudged by the Professor or moved by an event.

**Items.** Each Item has a colour and a strength. Red is physical, blue intellectual, yellow spiritual. A single slot on a mat takes one Item of that colour per action; a wide slot takes any number of that colour, adding their strengths to reach the target. Spent Items go to the discard unless a task places them on a mat. When the bag runs out, the discard goes back in and is mixed.

**Monster Phase.** Draw the top Monster card and resolve it top to bottom, then discard it face up.
1. **Items**: draw that many Items (0, 2 or 3) and place each on its printed place.
2. **Event**: grey cards are about Villagers, coloured ones about one Monster. Skip a Monster event if that Monster is not in the game. The 30 cards carry these events:
   - one Villager is put at a place (ten cards, one per Villager);
   - the Frenzy marker passes on and every Villager steps once towards safety (two cards; the only cards that pass the marker);
   - Dracula: whoever is nearest him is pulled 3 spaces to him; he goes back to the Crypt; he joins the current player's Hero (one card each);
   - the Mummy (three cards): the first gives the current player the Soul sign, and every one pulls whoever holds it 3 spaces towards him;
   - Frankenstein (three cards): the Bride walks 2 spaces towards him;
   - the Creature (three cards): he is put in the Lagoon, the River or the Waterfront;
   - the Wolf Man (three cards): the first gives the current player the Hunted emblem, and every one sends him 3 spaces towards whoever holds it;
   - the Invisible Man (three cards): he goes to the place with the most Items and every Item there is discarded.
3. **Monster Strike**: for each symbol from left to right, that Monster moves and then attacks. The fire symbol means the Frenzied Monster, so one Monster may strike twice. Skip a Monster that is not in the game. The Monster named in the event does not strike that turn unless it is Frenzied; no card prints the event's own Monster in its strike, so this only matters through the fire symbol.

**Moving a Monster.** It moves up to the shown number of spaces along the shortest path towards the nearest person (a Hero or a Villager) and stops as soon as it shares a space with someone. If it starts with someone, it does not move. A Hero beats a Villager at equal distance; other ties are the current player's choice. Water and water paths only count for the Creature.

**Attacking.** If nobody is in the Monster's space, nothing happens and no dice are rolled. Otherwise it attacks one person, a Hero before a Villager, chosen before rolling, by rolling the shown number of dice. Each die has three hit faces, two blanks and one Monster Power.
- **Hit on a Hero**: discard one Item per hit to ignore it, or be defeated. One unblocked hit defeats a Hero. A defeated Hero raises Terror by one and leaves the board, keeps its Items and Perks, and comes back at the Hospital at the start of its owner's next turn, with a full turn. It can't be attacked again that turn.
- **Hit on a Villager**: the Villager is defeated at once (Terror up one, removed). Heroes can't spend Items to save them.
- **Power**: the Monster's Power happens once per Power rolled.
- Each Monster's move and attack is resolved before the next Monster's.

**Frenzy.** Exactly one Monster is Frenzied at all times. Two grey cards pass the marker on to the next higher Frenzy Order, wrapping round to the lowest. When the Frenzied Monster is defeated, the marker moves on the same way.

**A defeated Monster** leaves the game at once: remove its figure, overlay and pieces (any Items on its mat go to the discard), and ignore its events and strikes from then on.

**Placing and moving.** Moving follows paths step by step; placing just puts the piece there. Moves from Perks and special actions follow the Move rules.

## The Monsters

| Monster (Frenzy order) | Task (Advance) | Defeat | Power when rolled |
| --- | --- | --- | --- |
| Dracula (1) | In a space with a coffin, spend red Items worth 6 or more to smash it; four coffins in all. | In his space with all coffins smashed: yellow Items worth 6 or more. | The current player's Hero is put in Dracula's space. |
| The Mummy (2) | At the Museum, spend one yellow Item for that many scarab moves (slide a face-up scarab along a groove into the empty neighbouring spot, or turn one face up). The six spots form a ring, 1 to 6, and the centre spot joins every one of them (first misread as joining only spots 2 and 5, which made most starts unsolvable). Every start can be solved in 11 to 15 moves. | All six scarabs face up on their own numbers, then in his space: red Items worth 9 or more. | Turn the lowest face-up scarab face down, once per Power. Face-down scarabs can't slide. Every Mummy event pulls the Soul sign's holder 3 spaces towards him (the first hands the sign out). |
| Frankenstein and the Bride (3) | In Frankenstein's space spend one yellow Item, add its strength to his humanity (target 11) and you may move him that far. Same with blue Items for the Bride (target 8). Going over is fine. | Automatic when both targets are reached and they share a space. | The Bride moves one space towards Frankenstein per Power, after hits. If they meet before both targets are reached, Terror goes up one, Frankenstein goes to the Graveyard and the Bride to the Dungeon. Only Frankenstein can be Frenzied. |
| The Creature (4) | At the Camp, spend one Item of any colour to move the boat to the next cross of that colour on his mat; the lair is the last of 19 crosses (blue), reached with a blue Item. | Boat on the lair, then in his space: one red, one blue and one yellow Item, any strengths. | The boat goes back one cross per Power (not past the start). He can enter and use water. |
| The Wolf Man (5) | At the Laboratory, put one blue Item on an empty spot matching its strength. There are six spots, two each for strengths 1, 2 and 3, so blue Items stronger than 3 can't be used. When all six are filled, the current player takes the Cure (it can be shared, not spent on hits). | In his space with the Cure: the Cure plus red Items worth 6 or more. | Everyone in his space is hit once per Power, as well as the person attacked. Every Wolf Man event sends him 3 spaces towards the Hunted emblem's holder (the first hands the emblem out). |
| The Invisible Man (6) | At the Precinct, put one Item of any colour on the empty mat spot matching the Item's place; the five spots are the Inn, the Barn, the Mansion, the Laboratory and the Institute. | All five filled, then in his space: red Items worth 9 or more. | After hits, he moves 2 spaces towards the nearest Villager per Power (nothing if there are none). |

## The Heroes

| Hero | Actions | Starts at | Special |
| --- | --- | --- | --- |
| Archaeologist | 4 | Docks | Pick up Items from an adjacent space (not from another Hero). |
| Courier | 4 | Shop (from the mod) | Place your Hero in a space with another Hero. Not used when playing alone. |
| Explorer | 3 | Camp | Place your Hero in any space that is not water. |
| Inspector | 4 | Precinct | Place your Hero in any non-water space with a Monster. |
| Mayor | 5 | Theatre (from the mod) | None (more actions instead). |
| Professor | 4 | Hospital | Move any Hero or Villager one space. |
| Scientist | 4 | Institute | Always on: add 1 to the strength of each Item you use. Not an action. |

## Playing alone

Terror starts at 3. Don't play the Courier. Two Perk cards that need a second player are replaced as soon as they are drawn: by our reading, the one that hands Items to another Hero and the one that gathers Heroes in one space.

## The board

26 spaces: 19 named places, two unnamed street spaces (one with a bell post where the Precinct and Inn roads meet, one with a lamp post south of the Mansion), two bridges and three water spaces. People cross the river only by the two bridges. Water paths join the Lagoon to the Cave, the Abbey and the west bridge; the River to both bridges; and the Waterfront to the east bridge, the Docks and the Institute. Only the Creature uses them.

## The Perks

Fifteen kinds over 20 cards: skip the next Monster Phase and place 2 Items; 2 extra actions; put a Hero anywhere not in water; move a Hero up to 4; move every Hero up to 2; each player places an Item; one Hero hands Items to another anywhere; gather Heroes in a space with a Hero; move every Monster up to 2; and six cards that either put one particular Monster anywhere or move any Monster 3 (Frankenstein's card can put the Bride instead).

## Still to settle

- **Item strengths**: only ten of the 39 kinds are known (the ten the rulebook pictures). The tokens carry no data, and their images were never cached, so the rest need the tokens seen in a live game.
- **Placing a Villager already on the board**: read as moving them to the card's place.
- **The thief event with no Items anywhere**: read as nothing happening.
- **Moving any Monster 3 spaces** (the six Monster Perks): read as up to 3.
- **The Barn road**: read as joining the Theatre only; it meets the Theatre where the Tower road leaves, so a Barn to Tower path is possible.
