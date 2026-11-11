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

**C. Seats.** Protocol version 2 with a list of seats, each a person, a Buddy or empty. Several Buddy players in one Node process, each with its own view. Tests that each Buddy sees only its own hidden information.

**D. Play.**
- A cooperative game with one person and one Buddy, then one person and three Buddies, then two people and two Buddies.
- Buddies take their turns through the rules logic and the table agent.
- People play with the mod's normal controls and tell Buddy when their turn is done.

**E. Teach.** Lessons and a guided first game from Buddy's own rule sheet, tried by someone who doesn't know the game. The User has never played it, so that's a real test.

## Done means

- A game of Universal Monsters played to its end with at least one person and two Buddies, with no manual repair.
- Every rules part reached "played", and the corrections made along the way are kept as tests.
- The User can learn the game from Buddy's tutorial and guided game.
- Signal Run and Flamme Rouge still pass.
