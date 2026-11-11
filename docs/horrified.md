# Horrified: learning a game on the table, with several players

Written 11 November 2026. This is the plan for the next Workshop game. It's the first test of three things Flamme Rouge didn't need: Buddy learning a game it hasn't been given rules for, several human and Buddy players at one table, and Buddy as a teammate in a cooperative game. It is also the first game Buddy should teach from rules it learned itself.

## The table

The Workshop game is **Horrified - All Versions + Krampus Expansion - HD** (Workshop ID 3455832020), which The User chose because an earlier Horrified mod had missing assets. From the cached save, read only:
- It's a box of five sets, each packed in its own bag with its own setup script: Universal Monsters, Greek Monsters, World of Monsters, American Monsters, and the Krampus expansion.
- 830 objects, 445 of them named. 24 objects carry scripts, the largest about 82,000 characters.
- Eight hand zones: Yellow, Blue, Orange, Pink, Green, Red, Purple and Teal.
- Four rulebooks as PDFs inside the mod.
- Rated low complexity, for 1 to 5 players, cooperative.

So the layout isn't fixed. It depends on which set is unpacked, and the mod's own scripts do the unpacking. Buddy has to look at the table as it is.

## Decisions

1. **Start with the original set, Universal Monsters, for 1 to 5 players.** The other sets come later, as a test of Buddy reusing what it learned.
2. **Buddy learns, a person confirms.** Buddy surveys the unpacked table and drafts a table profile. It reads the rulebook in the mod and writes its own rule sheet, then drafts rules logic with tests. All of it starts at "drafted" in [game memory](game-memory.md) and only moves up as it is tested and played. No rulebook text is stored.
3. **Who does the learning.** Drafting a rule sheet and rules logic needs a capable model. For this test that's a desktop assistant or a strong local model working through Buddy's tools, with a person checking. The small local model only takes turns.
4. **Seats for anyone.** Each of the five seats can be a person, a Buddy, or empty. The protocol moves from "human and buddy" to a list of seats. Each Buddy seat sees only what that seat may see, and Buddies on the same team don't share hidden information unless the rules say players may.
5. **Buddy works alongside the mod's scripts.** It never edits or removes them, and it waits for the mod's own setup to finish before surveying.
6. **Teach it.** Once the rules are at least "tested", Buddy offers lessons from its own rule sheet, and then a guided first game: before each player's turn it explains the choices, and while its rules are only drafted it asks the player to confirm what it is about to do.
7. **Nothing from the mod goes into Git**, as before. The table profile and Buddy's own-words rule sheet are fine. Learned memory stays on the player's PC.

## Stages

**A. Survey and coexistence (live spike).**
- Load the box and unpack Universal Monsters with the mod's own controls.
- Attach Buddy without disturbing the mod's scripts.
- Survey every object, the hand zones and the notebook, and find the rulebook PDFs.
- Record what is public and what is hidden at the table.
- Write down what the mod's scripts already do (setup, dice, shuffles) that Buddy could use.

**B. Learning.** A tool chain that takes the survey and the rulebook and produces, as drafted parts of game memory:
- a table profile;
- a rule sheet in Buddy's own words;
- rules logic with tests.

The orchestrating session reviews the result before anything is trusted.

**C. Seats.** The contract is in [several people and Buddies at one table](multi-seat.md). Protocol version 2 with a list of seats, each a person, a Buddy or empty. Several Buddy players in one Node process, each with its own view. Tests that each Buddy sees only its own hidden information.

**D. Play.**
- A cooperative game with one person and one Buddy, then one person and three Buddies, then two people and two Buddies.
- Buddies take their turns through the rules logic and the table agent.
- People play with the mod's normal controls and tell Buddy when their turn is done.

**E. Teach.** Lessons and a guided first game from Buddy's own rule sheet, tried by someone who doesn't know the game. The User has never played it, so that's a real test.

## Progress

**Stage A, survey: done on 11 November 2026.** The full findings are in [the survey notes](notes/horrified-survey.md).
- **Survey:** Universal Monsters was already unpacked, and the game hadn't been started. A survey-only agent attached without touching any of the mod's 135 globals. The whole table fitted in one survey page: 103 objects, 22 KB, 0.4 seconds.
- **The mod still worked:** its three dice rolled normally with Buddy attached.
- **Table put back:** afterwards it matched the starting snapshot exactly, and nothing was saved.
- **The mod's own scripts:**
  - Unpacking a set turns every seated player into a spectator.
  - "Start Game" shuffles, draws the 12 items and deals a Perk card only to seated players, so a Buddy seat would get none.
  - A piece dropped in the teleporter zone goes to its fixed place.
- **Public and hidden:** almost everything is public, because Perks and items stay face up and players are told to discuss their Perks. Only the order of the decks and what's left in the item bag are hidden. That makes it a gentle first multi-player game for hidden information.

**Stage B, first part: drafted.**
- `tts/workshop/survey.lua` is a game-independent survey. It pages any table into compact JSON and leaves out hidden things (deck and bag contents, face-down cards, hand zones) unless asked.
- `tts/horrified/profile.lua` is the drafted table profile. Every mapping records how it was worked out and how sure it is. Seats, heroes, villagers, decks, markers and most monster pieces are high confidence. Some mats and tokens are medium, and a few tokens are unidentified.
- `tts/horrified/rule-sheet.md` is Buddy's own-words rule sheet, about two pages, marked drafted.
- `tts/horrified/rules-coverage.md` lists 40 rules the rules logic must cover, each with a test position.
- **Not mapped yet:** the 30 Monster cards and 20 Perk cards (unnamed in the mod), most item strengths, and which board spaces connect. These need the card, token and board images.

**Stage B, second part: mapped and drafted.**
- `tts/horrified/data.lua` maps the 30 Monster cards and 20 Perk cards by card ID, in Buddy's own short words. It also holds the board (26 spaces, with paths, water and bridges), each Monster's start and mat, and the dice. Each block records how it was worked out and how sure it is. The cards and board are high confidence; some board positions and mat details are medium.
- `tts/horrified/rules.lua` holds the drafted rules logic for Universal Monsters, for 1 to 5 Heroes. `test/horrified-rules.lua` covers all 40 rules on the coverage list, plus 20 seeded whole games.
- Looking closer at the cards and mats corrected five points in the first rule sheet, for example that the Wolf Man's mat has two spots for each strength.
- **Still unknown:** the colour and strength of 29 of the 39 Item kinds. Their tokens carry no data, and their images weren't cached because the bag was never opened. A live game will show them. A few of Buddy's readings of the rules also want confirming in play.

**Stage C: built offline on 11 November 2026.**
- **The Horrified table agent** speaks [protocol version 2](multi-seat.md):
  - seat buttons on the table;
  - setup from the rules, with the mod's Start Game button hidden while the agent runs;
  - every piece moved to follow the rules after each action and Monster Phase step;
  - people's moves read from the table when they press Done, with every legal action also offered as a button;
  - Yes and No buttons when a person must agree to an action;
  - item strengths learned at the table and remembered for the next game.
- **The Node side runs every Buddy seat from one process.** It has a rules-based teamwork player, the start-up options `--seats` and `--monsters`, and the commands seats, seat, takeover, release, yes, no, done, answer and learn.
- **Tests:** 298 Node tests drive the real agent on a fake table.
- **Not tried on the live table yet.** The first attempt waited because the PC was locked. A second, on the test VM, loaded Horrified there but the VM stalled before Buddy could attach, because the host's processor was fully busy with a local model serving another app. The VM can only run Tabletop Simulator when the host copy is closed, because both use the same Steam account.
- **A problem to solve first:** in the benchmark the Buddies won only 9 of 800 games with 2 Monsters, and none with 3 or 4. Universal Monsters with 2 Monsters is the suggested first game, so something is wrong: the rules logic, the stand-in Item bag or the player. It is being investigated. One cause found so far: the Mummy's tablet had been misread so that most starts could not be solved, which made most Mummy games unwinnable; it is fixed, with a test that every legal start can be solved. The views now also carry the board map and explicit move destinations.

**Why the Buddies lost, and the fix.** Diagnosed on 11 November 2026 in the benchmark, with Dracula and the Creature:
- **How games were lost:** 65 to 88% were lost to Terror, around round 22. Most of it came from Heroes being defeated, because only about half the hits they took were blocked: they carried too few Items.
- **The main cause was the player's own settings.** It valued Items too little and danger too much. Tuning two numbers (Item value 8 to 24, danger 12 to 4) raised the win rate with 2 or 3 Buddy seats from 16% (13 to 20%) to 44% (39 to 49%), over 400 games each on fresh seeds. Those are now the defaults.
- **The stand-in Item bag** spread Items evenly, where the real bag clusters them. A bag like the real one roughly tripled wins with the old settings.
- **The Mummy tablet misreading** affected about half of the first benchmark's games, and is fixed.
- **No other rules problem:** 120 Monster Phases were traced against the rule sheet and all matched.
- **A "look one step ahead" player** played too safely and lost to time. Winning more will need whole-turn plans and teamwork between seats.

**Stage E, teaching: built offline on 11 November 2026.**
- `tts/horrified/tutorial.lua` has twelve lessons written from Buddy's own rule sheet. Four are practice steps checked by the rules logic: guiding a Villager home, smashing a coffin, moving the boat and blocking a hit. The first lesson says the rules are drafted and the rulebook is the authority.
- There's a Tutorial button on the seat panel, and Buddy's one-line notes are grounded on the step's own names and numbers.
- **The guided first game** (`--guided`) pauses before each Hero Phase with a summary of the options, and before each Monster Phase step with what's about to happen. While the rules are drafted, it shows each Buddy's move and waits for a person's OK. A Buddy seat's pause moves on by itself after a reading time; a person's needs Next.
- Nobody has tried it live yet. The User, who has never played Horrified, is the test.

**Headline benchmark, with Monsters drawn at random.** 200 games a cell, after the fixes above:

| Buddy seats | 2 Monsters | 3 Monsters | 4 Monsters |
| --- | --- | --- | --- |
| 1 to 4, all together | 9.9% (8.0 to 12.1%) | 0.4% | 0% |

The suggested first pair, Dracula and the Creature, wins about 44% with 2 or 3 Buddy seats. The Wolf Man and the Mummy are far harder for the current player, and three or four Monsters are almost never beaten. A stronger player needs whole-turn planning and teamwork between seats. The tuned settings are kept in Horrified's game memory.

**What multi-player play will need from the protocol.**
- Seats as a list of colours, each with its fixed hero.
- The current seat and its phase in the view, and a `seat` field on every action.
- Decisions the current player makes, addressed to their seat.
- A yes from the owning seat before Buddy moves another player's hero or items.
- Perk cards playable outside a player's own turn.

## Done means

- A game of Universal Monsters played to its end with at least one person and two Buddies, with no manual repair.
- Every rules part reached "played", and the corrections made along the way are kept as tests.
- The User can learn the game from Buddy's tutorial and guided game.
- Signal Run and Flamme Rouge still pass.
