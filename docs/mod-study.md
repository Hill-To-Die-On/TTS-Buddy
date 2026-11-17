# Learning the mod, not only the game

Written 17 November 2026. When Buddy learns a Workshop game, it learns two things: the game's rules, and the mod it is played on. The mod's scripts decide how a group actually plays: which buttons exist, who may press them, what each one lays out or clears, the order of setup and play, and what players are left to tidy by hand. In the Imperial Assault live runs, Buddy kept rebuilding what the mod already did and missed its order of play: its own grid instead of the mod's map, moving class decks by hand, never pressing the help menu's last Done. So the mod-script study is now a default part of learning any game, next to the survey and the rule sheet ([game memory](game-memory.md)).

## What the study produces

Three parts, stored in game memory as a drafted "table interaction" part, with its source and trust, like the other learned parts:

1. **A feature map.** Every scripted feature: what it does, the control that triggers it, the colour it expects, its arguments, what it reads and writes, how a script can call it safely, and its traps. Each is marked **use** (call the mod's feature), **wrap** (call it, then check the result) or **own** (Buddy does it itself because the mod has nothing or gets the rules wrong).
2. **The play flow.** Step by step, from loading the table to the second game or mission. For each step: who acts, the control, what the mod does, what the table looks like afterwards, what players tidy or decide by hand, and the oddities, such as tiny or colour-only buttons, irreversible actions, waits and double presses.
3. **A checklist.** Numbered: after step N the table has X, the mod has done Y, and Buddy must have pressed Z. The table agent is tested against it offline, and live runs are watched against it.

## How Buddy makes it

1. **A deterministic scan, with no model.** Buddy reads the mod's cached save (`Mods/Workshop/<id>.json`) and lists:
   - every Lua script, global and per object, with its size;
   - every `createButton` and `editButton` (label, click function, owner, size, and whether the clickable area is tiny);
   - colour checks on player colour;
   - XML UI elements and their handlers;
   - global event handlers (`onChat`, `onObjectDrop`, zone enter and leave, `onLoad`);
   - `destruct`, `destroy`, `shuffle`, `takeObject` and `setPositionSmooth` calls;
   - the global function names.

   This index is exact and cheap, and it never leaves the PC.
2. **A model-written study.** A capable model reads the scripts through that index and writes the feature map, the play flow and the checklist in Buddy's format. That model is a desktop assistant through the assistant route, or a strong local model where the PC can spare it. Like a drafted rule sheet, a person or the orchestrating session reviews it before it is trusted.
3. **A live check, read only.** Where the study is unsure, Buddy confirms it on the table: button positions, where a deck lands, how long a map takes to unlock.

The study's own words go in game memory on the player's PC. As with rulebooks, nothing from the mod is copied into Git: function names and GUIDs are fine, the mod's code and art are not.

## Where it's used

- **The table agent** follows the play flow and the feature map, and is tested against the checklist.
- **Teaching:** Buddy can explain the mod's controls ("press the button with your hero's name on your sheet").
- **The settings page** shows what Buddy knows about a table and how far it is trusted.

## First cases

Imperial Assault 3D, done by hand so far:
- the feature map is `docs/notes/imperial-assault-mod-features.md`;
- the play flow and checklist are `docs/notes/imperial-assault-mod-playflow.md`, in progress.

These are the worked examples the built study should reproduce. Horrified and Flamme Rouge get theirs next, then every new game before Buddy plays it.
