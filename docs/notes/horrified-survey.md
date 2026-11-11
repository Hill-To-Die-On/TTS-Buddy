# Horrified survey notes (stage A)

Scratch notes from 11 November 2026, for the orchestrating session to fold into the shared docs. Our own words; nothing copied from the mod.

## What was done live

- Table: Horrified - All Versions + Krampus Expansion - HD (Workshop 3455832020) in TTS 14.2.2. Universal Monsters was already unpacked when the port came free (its bag empty and parked behind the table, the board out, the host turned Grey). The game had not been started: all 60 Items in the bag, both decks full, no Perk dealt.
- Loaded the survey-only agent (`tts/workshop/survey-agent-files.json`). It added one global, `TTSBuddySurvey`; the mod's 135 globals were untouched (Workshop was already there from a Buddy launcher's earlier attach).
- Surveyed the whole table in one page: 103 objects, 22 KB, 0.38 s.
- Checked the mod still works with Buddy attached: rolled the three dice with TTS's own roll; they settled normally with named faces (Hit, Miss, Monster Power). The mod's Global functions were all still defined.
- Restored: dice put back on their original faces, `TTSBuddySurvey` removed. Compared with a snapshot taken first: same 103 objects, nothing moved more than 0.05, same 135 globals. Nothing was saved. Buddy's Flamme Rouge agent global (from an earlier Buddy attach, not this session) was left as found.

## How the mod's scripts behave

- **Global script** (5.5 KB): start-game handlers for each set (`globalStartGameU` for Universal), a player colour picker, `makeAllPlayersSpectators`, and an `onUpdate` that keeps dice inside the table. It shows one "Start Game" button in the Global UI after unpacking.
- **Set bags** (about 15 KB each) are "memory bags". A person right-clicks "Play Universal", which calls `buttonClick_place`: every piece goes to a remembered spot, the other bags are parked off the table, and every seated player is made a spectator. Buddy can call the same function with `getObjectFromGUID('b3e76f').call('buttonClick_place')`.
- **Board tile** `e866a5` is also the game controller. When it loads it asks the Token Shuffle Bag to show the start button. `startgame` shuffles the item bag, draws 12 items onto the teleporter, shuffles the Monster and Perk decks and deals one Perk to each seated player. An empty Buddy seat gets no Perk, so Buddy must deal its own.
- **Teleporter zone** (82 KB): dropping a hero, villager or item token into it moves that piece to its fixed spot (hero start, the place a card puts a villager, the item's printed location). It identifies pieces by GUID, so it only knows this mod's pieces.
- **Item bag** refills itself from the discard bin when emptied, as the rules say.
- Event handlers and timers from executed code coexist with these scripts (checked on the Flamme Rouge spike); the survey agent defines none.
- The mod uses right-click menus, not object buttons, so `getButtons()` finds nothing to press.

## Public and hidden at this table

| Public (anyone can see) | Hidden |
| --- | --- |
| The board, every figure and its place, the Terror and Frenzy markers | The order of the Monster and Perk decks |
| Items lying on the board, and every Hero's Items (kept face up beside the badge) | Which Items are still in the bag (only how many) |
| Perk cards in front of players (kept face up) | Anything placed in a hand zone (the mod doesn't use them for Universal, but they exist for eight colours) |
| Monster mats and everything on them (coffins, scarabs, boat, humanity dials, evidence) | |
| The Monster card just drawn, and both discard piles | |
| Dice results | |

Horrified is fully cooperative and plays with open information. Players are told to discuss their Perks, so Buddies on the same team may share everything except the order of the decks and the bag. The survey keeps deck and bag contents out unless asked, and never gives their order.

## What multi-seat play will need from the protocol

- **Seats as a list**: each of up to five seats is a person, a Buddy or empty, keyed by colour, with the hero at that colour (the mod fixes heroes to seats: Yellow Archaeologist, Blue Scientist, Orange Inspector, Pink Courier, Green Explorer, Red Mayor, Purple Professor).
- **Whose turn**: the view needs the current seat and its phase (hero actions left, then the monster phase), plus "waiting for" naming a seat.
- **Actions on behalf of a seat**: `act` needs a `seat` field, and legal actions are per seat. Several Buddies in one Node process each choose for their own seat.
- **Choices by the current player**: many ties are "the current player decides" (attack target, path, Frenzy choices), so the view needs pending decisions addressed to a seat, people included.
- **Permission**: moving another player's Hero or Items needs that seat's yes. A Buddy may ask a person through the window; a person's Buddy teammate should answer on the person's behalf only if told to.
- **Perks out of turn**: any seat may play a Perk during anyone's Hero Phase, so every seat needs a way to act outside its own turn.
- **Hand zones aren't Buddy's hand here**: Perks are public. If a later set uses hidden cards, each Buddy seat's view keeps only its own.
- **Unknown table**: the survey is a separate global (`TTSBuddySurvey.page`), so Node needs a route to call it (for example a `survey` request with a cursor).

## Not done yet

- Done offline on 11 November from the cached images: the 30 Monster and 20 Perk cards, the board map, the mats and the dice are in `tts/horrified/data.lua`; the face-down card `dac053` turned out to be a spare mat back, which carries the Monster setup steps. Rules logic is drafted in `tts/horrified/rules.lua` (see `rules-coverage.md` for what passes).
- Item strengths and colours for 29 of the 39 kinds: the tokens carry no data and their images were never cached (the bag was not opened), so they need the tokens seen in a live game, for example by drawing them in a scratch game and reading their images.
- Starting the game through the mod (it would shuffle and deal, so it was left alone).
