# Horrified table agent: what Node gets (protocol version 2)

Notes from 11 November 2026 for the Node side, which builds the version 2 client and the Horrified Buddy player against [the contract](../multi-seat.md). The agent is `tts/horrified/agent-files.json`; it is drafted and has not been played live yet.

## Requests

All as the contract says, with these details:

- **hello** answers any protocol version, so a version 1 client learns `protocols: [2]`; every other request needs `protocol: 2`. `table.problems` names what is missing, starting with "unpack Universal Monsters first" when the board isn't out.
- **seats** with `assign` returns `result` (`applied` or `rejected`) and the seat list. Seven seats, in clockwise order: Red (Mayor), Yellow (Archaeologist), Green (Explorer), Blue (Scientist), Purple (Professor), Pink (Courier), Orange (Inspector).
- **act** can return `result: "waiting"` when the action needs another seat's yes (see Consent).
- **control** commands:
  - `start`, with optional `monsters` (for example `["dracula","creature"]`; `frankenstein` brings the Bride) and `seed`;
  - `start` may also carry `learned`, the Item numbers game memory already holds: an object mapping each Item name to `{strength, colour, how}`, for example (the number is made up) `{"Rifle": {"strength": 6, "colour": "red", "how": "told by Blue at the table"}}`. `colour` and `how` are optional. Those Items are never asked about. An entry is left out, and named in the reply's `reason`, when the name is no Item, the number isn't 1 to 9, or the colour doesn't match the token. The rulebook's ten numbers always stand. A `learned` that isn't an object rejects the start.
  - `pause` and `resume`;
  - `takeover` and `release`, with `seat`;
  - `done`, with `seat` (a person's Hero Phase is over);
  - `yes` and `no`, with `seat` (a person's consent);
  - `answer`, with `seat` and `option` (a person's Monster Phase choice);
  - `learn`, with `item`, `strength` and optional `how`.

## Public view

- `phase` is `seating`, `playing` or `finished`, and `status` is `running` or `paused`.
- `turn` is `{seat, step: "hero" | "monster", actionsLeft}`. `round` counts Monster Phases.
- `waitingFor` holds `{seat, kind}`, where kind is one of:
  - `turn`: the current seat's Hero Phase;
  - `perk`: another seat holding a Perk; a `pass` action clears it until the next round;
  - `consent` or `decision`: when set, these are the only entry;
  - `learn`: the first person seat is asked an Item's number.
- `monsters`: the chosen Monsters.
- `map`: what anyone can see on the board and mats, so a player can plan from the view:
  - `spaces`: each space's kind (`place`, `street`, `bridge` or `water`);
  - `paths` (lit) and `waterPaths` (the Creature only), each a pair of spaces; `bridges`;
  - `homes`: each Villager's safe place;
  - `heroes`: each Hero's actions, start and special;
  - `tasks`, for the Monsters in this game only: start, where to advance, what to spend, the targets (coffins, boat path, cure spots, evidence places, humanity targets) and what defeats them.
- `state`:
  - `terror` and `terrorMax` (7, the skull), and `frenzy`;
  - `monsters`: `{space, defeated}` for each Monster;
  - `heroes`: `{seat, hero, space, items, perks, cure, soul, hunted, actions}` for each Hero;
  - `villagers`: name to space;
  - `items`: space to Items on the board; `discard`;
  - counts only for hidden things: `bagCount`, `monsterDeckCount` and `perkDeckCount`;
  - `monsterDiscard`, `perkDiscard` and `lastCard`, with the card's Items, event, strike, move and dice;
  - the task pieces: `coffins`, `smashed`, `tablet`, `boat` and `boatLength`, `cureSpots`, `evidence` and `humanity`;
  - `skipMonster`;
  - `unknownItems` (name, colour and the token's image URL);
  - `learnedItems` (strength, colour, how).
- An Item is always `{id, name, colour, strength (null if unknown), place}`.

The order of the decks and of the bag never appears in any view.

## Seat view and legal actions

`you` is empty (everything is public). Each legal action has an `id` (valid for this revision only), a `type`, a `label` and its fields:

| type | fields |
| --- | --- |
| `move` | `to`, `with` (Villagers taken along) |
| `guide` | `villager`, `to` |
| `pickup` | `items` |
| `share` | `from`, `to` (Hero numbers in turn order), `items` or `cure` |
| `advance` | `monster`, `items`, and `path` (Frankenstein or the Bride) or `moves` (the Mummy's scarabs, already planned for the best result) |
| `defeat` | `monster`, `items` |
| `special` | `to`, or `from` (Archaeologist), or `villager`/`hero` with `to` (Professor) |
| `end` | (ends the Hero Phase; the Monster Phase follows) |
| `perk` | `card`, `perk`, and where it sends whom: `to` (a space), `path`, `hero`, `monster`, `place` (putting a Monster), `heroes` (gather), `fromHero`/`toHero` (delivery) and `items`; one action per way of playing it. The Perk's text is in the Hero's Perk list, not on each action. |
| `pass` | (no Perk for now) |
| `consent` | `answer`: `yes` or `no` |
| `answer` | `option` |

An action that moves or takes from another seat's Hero carries `needsConsentFrom: <colour>`. Only `share` carries Hero numbers in `from` and `to`; elsewhere `to` is always a space. Wherever an action carries Hero numbers it also carries their seats: `heroSeat`, `fromSeat`, `toSeat` and `heroSeats`. Moves and Frankenstein or Bride lessons with a path carry `to` as well.

A seat view stays under 48 KB. A Hero holding many Perks can have hundreds of ways to play them; past 46 KB the agent offers fewer Perk choices, first those needing another player's yes, then the last choices of whichever Perk has the most. `trimmed` says how many were left out (0 normally).

## Consent

When a Buddy chooses such an action, `act` returns `waiting` and the other seat is waited for with kind `consent`:
- **A Buddy** gets a `decision` of kind `consent` with yes and no actions.
- **A person** gets Yes and No buttons on the table, or the `yes`/`no` commands.

If a Perk moves several Heroes, their seats are asked one after another. A no is announced and the asker chooses again.

## Monster Phase choices

Two choices go to a seat:
- whether a hit Hero discards Items to stay on the board, asked of that Hero's seat;
- whom a Monster attacks when several Heroes share its space, asked of the current seat.

Other ties (equal routes, which equally near person a Monster chases, ties for the thief) take the first option. The phase is replayed from its start with the answers so far, so dice rolls and earlier answers stay fixed.

## What the agent does on the table, and why

- **Setup.** The agent does setup from the rules logic rather than the mod's Start Game. The mod deals Perks into people's hand zones, which the agent would have to read to learn them, and lays items out through its teleporter in its own time. The agent instead takes each item token from the bag by GUID and deals every seat's Perk face up by its badge, as the rules ask. It removes the mod's Start Game button while it runs and keeps the mod's panel to put back.
- **Dice.** The rules roll and the mod's three dice are turned to show the roll. A replayed Monster Phase needs fixed rolls, and a request can't wait for dice to settle.
- **Cards.** At start the agent reads each deck's card IDs once, to know which physical card to deal. It never shows the order.
- **Pieces it moves:** heroes, monsters, villagers, items (board, held, on the Wolf Man and Invisible Man mats, the discard bin and the bag), Perks, Monster cards, coffins, and the Terror and Frenzy markers.
- **Pieces it doesn't move yet:** scarabs, the boat, the humanity dials, the Soul sign, the Hunted emblem and the cure token. Their state is announced and is in the view.
- **People.** A person moves their hero, villagers and items by hand and presses Done. The agent works out moves, pickups and guides from where the pieces stand, and puts everything back if it can't follow. Every legal action is also a button on that seat's panel, nine to a page.
- **Item numbers.** The agent can't read token images. It asks the first person seat for the number, or takes `learn` from Node (for example from a player that can see the token image in `unknownItems`). Learned numbers are in `learnedItems` with how they were found, for Node to save into game memory.
