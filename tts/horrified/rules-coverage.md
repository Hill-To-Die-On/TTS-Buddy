# Horrified, Universal Monsters: rules the logic must cover

**Trust: drafted.** Written 11 November 2026 alongside [rule-sheet.md](rule-sheet.md). Each rule has one test position: a starting state, what happens, and the expected result. The rules logic is [rules.lua](rules.lua) and every rule below has a passing test in `test/horrified-rules.lua` (its own Lua suite), marked with the rule's number. Positions marked *map* use a small original test board with the same kinds of space; the board's real map is now in [data.lua](data.lua) and the Monster-specific tests use it.

The small test board for the *map* cases: places A, B, C, D in a line (A-B-C-D), a bridge E joining D to F on the far side of a water space W, and W joined to C and F by water paths only.

## Turn structure

1. **Action count.** Explorer (3 actions) takes a fourth action. Expected: refused; her Hero Phase ends after three.
2. **Repeat and order.** Mayor (5 actions) takes Move, Move, Pick up, Move, Pick up. Expected: all allowed, any order.
3. **Turn order.** Players at Yellow, Red, Pink in clockwise order; Yellow's Monster Phase ends. Expected: Red's Hero Phase starts.
4. **Perks cost nothing and anyone may play them.** During Red's Hero Phase, Yellow plays a Perk. Expected: allowed, Red's action count unchanged, the Perk goes to the face-up discard. During a Monster Phase it is refused.

## Hero actions

5. **Move along paths, with Villagers** (*map*). Hero and a Villager at B, Hero moves to C. Expected: both at C. Moving B to D in one action is refused.
6. **No water for Heroes and Villagers** (*map*). Hero at C moves to W. Expected: refused. Hero at D moves to F through the bridge E: allowed, two moves.
7. **Guide.** Hero at B, Villager at A. Guide pulls the Villager to B; a second Guide pushes it to C. Guiding a Villager two spaces in one action is refused.
8. **Pick up and share.** Two Items at B, Heroes P and Q at B. P picks up both (one action), then Share hands one to Q. Sharing with a Hero at C is refused.
9. **Safe place.** Renfield (safe: Hospital) is guided into the Hospital on Yellow's turn. Expected: Renfield leaves the board, Yellow draws a Perk.
10. **Special actions.** Professor moves a Villager one space (an action); Inspector places himself in a non-water space with a Monster; Explorer places herself in any non-water space; Courier places himself with another Hero; Archaeologist picks up Items from an adjacent space but not from a Hero. Scientist's +1 applies to each Item he spends and costs no action.
11. **Asking permission.** Professor moves another player's Hero. Expected: needs that player's yes (in Buddy's terms, the seat's owner confirms).

## Items

12. **Single and wide slots.** Smashing a coffin needs red worth 6. Red 4 + red 3 in one Advance: allowed (wide slot). The Creature's boat takes one Item per Advance: spending two is refused.
13. **Spent Items go to the discard**, except Invisible Man and Wolf Man task Items, which go onto the mat.
14. **Empty bag.** Bag empty, discard holds 5 Items; a card asks for 2. Expected: the discard goes back in the bag, then 2 are drawn and placed on their printed places.

## Monster Phase

15. **Card order.** A card with 2 Items, a Villager event and a strike. Expected: Items placed first, then the event, then the strike.
16. **Absent Monster.** Event about the Mummy when the Mummy isn't in the game. Expected: the event is skipped; the strike still happens.
17. **Event Monster doesn't strike.** Dracula's event, and Dracula's symbol in the strike, Dracula not Frenzied. Expected: Dracula doesn't strike that turn. If he is Frenzied, he does.
18. **Frenzy symbol.** Strike shows Dracula then fire, Dracula holds the Frenzy marker. Expected: Dracula moves and attacks twice.
19. **Move towards the nearest person** (*map*). Monster at A, Villager at C, Hero at D, card moves 3. Expected: it moves to C and stops (nearest person first, stop on arrival).
20. **Hero first at equal distance** (*map*). Monster at B, Hero at A, Villager at C. Expected: it moves to A.
21. **Already with someone.** Monster and a Villager share B. Expected: it doesn't move.
22. **No one there, no dice.** Monster ends alone. Expected: no dice rolled.
23. **Attack target.** Hero and Villager in the Monster's space. Expected: the Hero is attacked; with two Heroes, the current player chooses before rolling.
24. **Water counts only for the Creature** (*map*). Creature at C, Hero at F: the shortest route is C to W to F. Any other Monster takes the long way round over the bridge.

## Hits, Terror and the end

25. **Blocking hits.** Hero with 2 Items takes 2 hits and discards both: safe. A third hit from another Monster that turn defeats him.
26. **Defeated Hero.** Terror up one, Hero off the board with his Items and Perks; at his next turn he starts at the Hospital with full actions. He can't be attacked again that turn.
27. **Villager hit.** One hit defeats a Villager; Terror up one; Heroes can't spend Items to save them.
28. **Terror loss.** Terror one below the skull and a Hero is defeated. Expected: the game is lost at once.
29. **Out of time.** Last Monster card resolved: one more Hero Phase is played. A further draw with an empty deck loses.
30. **Win.** The last Monster is defeated mid-turn. Expected: the game is won at once.
31. **Solo.** One player: Terror starts at 3, the Courier can't be chosen, and the two two-player Perks are redrawn.

## Frenzy and defeat

32. **Passing the Frenzy marker.** Monsters with Frenzy Orders 1, 4 and 6, marker on 4, an event passes it on: it goes to 6. From 6 it wraps to 1. With one Monster left, it stays.
33. **Defeat removes a Monster.** Dracula defeated while Frenzied. Expected: the marker passes on, his figure and coffins leave, and his later events and strikes are ignored.

## Monster tasks, defeats and powers

34. **Dracula.** Hero with a coffin spends red 6: coffin smashed onto the mat. Defeating with three coffins: refused. With four, yellow 6 in his space defeats him. Power: the current player's Hero is moved to Dracula's space (no effect if already there).
35. **Mummy.** At the Museum, yellow 4 gives four scarab moves (slide to a neighbour or turn one face up). Power turns the lowest face-up scarab down; a face-down scarab can't slide. Defeat needs all six up and in place, then red 9. First Mummy event: the current player takes the Soul sign and their Hero is drawn towards him.
36. **Frankenstein and the Bride.** Yellow 3 in Frankenstein's space: humanity up 3 and he may move 3. Blue in the Bride's space works the same for her. Meeting before both reach their targets (11 and 8): Terror up one, Frankenstein to the Graveyard, the Bride to the Dungeon. Meeting after: both defeated with no action. Power: the Bride moves towards him once per Power, after hits. Only Frankenstein can be Frenzied.
37. **Creature.** At the Camp, one Item moves the boat to the next cross of its colour; the lair needs a blue Item last. Power moves the boat back one cross per Power (not past the start). Defeat on the lair: one red, one blue and one yellow, any strengths.
38. **Wolf Man.** At the Laboratory, a blue 2 fills an empty "2" spot; there are two of them, so a second blue 2 fills the other and a third is refused. (Corrected after viewing the mat: it has two spots each for 1, 2 and 3.) The sixth spot gives the current player the Cure, which can be shared but not spent on a hit. Defeat: the Cure plus red 6. Power: everyone in his space takes one hit per Power. First Wolf Man event: the current player takes the Hunted emblem and he moves towards that Hero.
39. **Invisible Man.** At the Precinct, an Item from the Barn fills the Barn spot; a second Barn Item is refused. Defeat with all five filled: red 9. Power: after hits he moves 2 spaces towards the nearest Villager per Power (nothing if none).

## Cards still to map

40. **Monster cards** (30) and **Perk cards** (20): each card's Item count, event and strike, and each Perk's effect, in Buddy's own words, keyed by the mod's card ID (mapped in [data.lua](data.lua)). Tested: each kind of event from its real card in a set position, every one of the 30 cards resolving in a five-Hero game with all six Monsters, and each kind of Perk played.

## Status (11 November 2026)

- **Passing**: all 40 rules above, plus setup (starting places, coffins, scarabs, boat, decks, 12 Items, one Perk each, one to five Heroes) and 20 seeded whole games with one to five Heroes and every Monster set, which must each end with every piece in a legal place and all 60 Items accounted for.
- **Checked the tests can fail**: 14 deliberate mistakes put into the rules; 13 were caught. The one missed (a Monster stopping at the first person it meets) can't be told apart by any position, because anyone standing on the shortest route to the target is nearer than the target and so would be the target.
- **Choices**: during the Monster Phase every tie the rules leave to the current player (which person to chase, which route, who is attacked, whether and with what to block) is asked through a chooser; with none, the first option is taken.
- **Read our way, to confirm in play**: a Villager card for a Villager already on the board moves them; the thief event does nothing when no Items are out; the six Monster Perks move a Monster up to 3 spaces; the Scientist's +1 also counts when matching a Wolf Man spot; Heroes pulled by events don't bring Villagers along.
- **Needs a live game**: the strengths and colours of 29 of the 39 Item kinds (their token images were never cached); everything about driving the mod's pieces to match the rules state (none of that is written yet); and a played game before any of this is trusted beyond drafted.
