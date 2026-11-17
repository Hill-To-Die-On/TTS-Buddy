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

## What was built

Built on 17 November 2026 (`src/mod-study/`), test-first, with fakes and the cached saves on the development PC. The model-written study has not been run live yet: it uses The User's subscription assistant, so it waits for their go-ahead.

**The scan** (`src/mod-study/scan.js`, Node built-ins only). `start-buddy.cmd --study <Workshop ID>` finds the cached save in Tabletop Simulator's mods folder: `TTS_BUDDY_TTS_MODS` if set, then the Documents folder Windows really uses (read from the registry, so a Documents folder moved into OneDrive is found), the usual Documents folders, and the game's own `Tabletop Simulator_Data\Mods`. `--study-file <path>` reads a save from anywhere. Lua is read by a small lexer that knows strings, escapes, comments and long brackets (`[[ ]]`, `[==[ ]==]`), then token patterns; there is no full parser. Scripts with the same text are scanned once and list every object that carries them. The index lists:
- each script, global or per object (GUID, nickname, the bag it is in, its state), with its size and lines;
- each global function, with its first and last line, including `_G['Menu' .. i .. 'Press']` and `Name = function` forms (dynamic names keep their literal parts: `Menu…Press`);
- each `createButton` and `editButton`, inline or through a table variable (with fields set on it before the call), and button tables kept for later: label, click function, function owner, width and height (a plain local such as `width = w` takes the last number given to it in the function), the enclosing function, and flags for a tiny clickable area (under 50 either way) or a label only (width or height 0);
- player colour checks either way round (`playerColor == 'Black'`, `'Red' == c.color`, `player.color ~= 'White'`), but not a die's or a name's;
- XML UI elements with handlers, repeated elements counted once (Imperial Assault's 911 handlers become 26 entries), including XML kept in a Lua string for `UI.setXml` (Horrified's hero chooser and Start Game buttons live in a bag's script that way);
- event handlers (`onLoad` or `onload`, `onSave`, `onChat`, drop, zone and container events and the rest);
- `destruct`, `destroy` and `destroyObject`, `shuffle`, `takeObject`, `setPositionSmooth`, `Global.call` and `object.call` (with the function each names), counted per function;
- the Notebook (`TabStates`): each tab's title, colour and length. A Grey tab is for everyone; any other colour is private to that colour, such as a games master's notes for Black.

The index holds names, GUIDs, line numbers and labels cut to 60 characters, never the mod's code or the Notebook's text; a test checks for code in it.

**The study** (`src/mod-study/study.js`). The sections sent to the model are the functions behind every button, UI handler, event and named call, plus the functions those call in the same script; a small object script (under 6,000 characters) goes whole. They go in chunks within the writer's budget (60,000 characters for a desktop assistant; for a local model, three characters a token of its loaded context, less 9,000 tokens for the answer). Each chunk asks for the features in its sections, with the scan's findings for those scripts; one last question gives the whole feature map and the scan and asks for the play flow and the checklist. Replies are read as JSON (a code fence is fine) and checked against the fixed shape: decision `use`, `wrap` or `own`, required fields, each text within a fixed length, steps numbered 1, 2, 3 and each check after a real step. Extra fields are dropped. A bad reply is asked again once, with the problem; a second bad reply stops the study and keeps the scan. The same feature from two chunks is kept once (by name, so two names for one feature both stay: Imperial Assault's study has three entries for the dice tray's Clean Up).

**The Notebook.** The author's notes are a source beside the scripts. The public tabs go to every feature question (all of them up to 8,000 characters, otherwise the first question only) and to the play-flow question, which also asks for a `notebook` list: for each piece of guidance, what it says in the model's words, whether the scripts agree, disagree or have nothing for it, whether it should change how Buddy plays, and how. A colour-private tab goes only to its own question, whose answer is kept as `privateNotes.<colour>`; it never reaches the feature map, the play flow, the checklist or another seat. The tabs' text is kept in the game's memory on the PC (it is the author's work, so Git only ever paraphrases it). `notebookFor(entry, colour)` and `guidanceFor(entry, colour)` give a seat the public tabs and its own colour's, and nothing else; the settings page and `--study-show` show a private tab only as a count.

**Who writes it** (`src/mod-study/route.js`). By default a desktop assistant first: the command opens the brain port as `--assistant` does and waits up to two minutes for one to connect. A study question is a new kind on the brain port: a long prompt that takes one long JSON answer (up to 400,000 characters), handed out only when no move or chat question is waiting, through the tool helper's new `answer_study` tool. If no assistant connects, a local model that is already loaded writes it, if it is about 14B or more and Tabletop Simulator is not running; the study never loads or unloads a model. `--study-with assistant` or `--study-with local` chooses. If another Buddy is running with its brain port, the study leaves that port alone. With neither writer, Buddy keeps the scan and says what is missing. For Imperial Assault 3D the study is 8 chunks for an assistant, about 416,000 characters of prompt in all; Horrified is 5.

**Game memory** (`src/mod-study/memory.js`). The scan and the study are one learned part per Workshop ID, `table-<id>`, kind `table-interaction`, always drafted, in the game's folder (`games/imperial-assault/table-1595192931.json`, and so on). A mod with no game of its own gets `games/workshop-<id>/`. The basis says when it was scanned, by whom it was studied and that no person has checked it. `--scan-only` re-scans and keeps the study if the save has not changed; if it has, the old study is set aside with a note. The table agents read it with `loadTableInteraction` or `readTableInteraction`, and `featureFor`, `flowOf` and `checklistOf`. `--study-show <id>` prints it and `--study-forget <id>` removes it after a typed yes. `--reset-learnings <game>` removes it with the other learned parts, and `--forget-game <game>` deletes it with the folder.

**Shown.** The settings page has a read-only "What Buddy knows about this table" in each game's card, and "Other mods Buddy has studied" for mods with no game yet (`GET /api/tables`). When Buddy joins a table it says one `Study:` line, which also goes to the settings page's status.

**First runs** of the scan:

| Mod | Scripts (objects) | Global functions | Buttons (tiny) | Colour checks | Event handlers | UI handlers |
| --- | --- | --- | --- | --- | --- | --- |
| Imperial Assault 3D (1595192931) | 103 (150) | 411 | 71 (2) | 23 | 123 | 911 |
| Horrified (3455832020) | 26 (25) | 238 | 30 (0) | 0 | 31 | 0 |
| Flamme Rouge (1203556563) | 1 (0) | 2 | 0 | 0 | 2 | 0 |

The Notebooks: Imperial Assault has 14 public tabs (about 4,300 characters), Horrified 6 (about 3,600), and Flamme Rouge a Rules tab and one tab per colour, all empty.

`test/mod-scan-ia.test.js` sets the Imperial Assault scan against the hand-made feature map: the expansion toggles (`Menu…Press`, height 5, tiny) and the help steps (height 5) on `78932d`, `Done` and `Done1` with what each calls, `Start` taking objects out of the bags, the `Spawn` and `LoadMap` buttons made in `onObjectLeaveContainer`, the hero sheet's buttons, `clearmap` and the other global UI handlers, `onChat`, the five silent setters, `Spawn` refusing White and the threat clickers wanting Black. It is skipped on a PC that has not downloaded the mod. Flamme Rouge's mod has only a stub global script, so its study has nothing to read: its table is all objects.

**First studies, 17 November 2026.** The User approved running the model-written study. No desktop assistant was connected to a brain port, so, as The User allowed, Claude Code sessions acted as the assistant: Buddy's own prompts were written to files, answered by Claude subagents that read only those prompts (never the hand-made notes), and every answer went back through `writeStudy`'s checks. Chunks were 120,000 characters, since a session reads files rather than taking one message. Each part records its writer honestly as "Claude Code session through Buddy's study prompts", drafted. All three are in the real memory folder.

| Mod | Questions | Features (use, wrap, own) | Steps | Checks | Notebook readings |
| --- | --- | --- | --- | --- | --- |
| Imperial Assault 3D | 4 feature parts and the flow | 117 (53, 53, 11) | 22 | 22 | 27 |
| Horrified | 2 feature parts and the flow | 59 (22, 28, 9) | 18 | 18 | 22 |
| Flamme Rouge | 1 and the flow | 1 (own: nothing is scripted) | 8 | 5 | none (empty) |

Every answer passed the shape check first time.

**Imperial Assault, set against the two hand-made notes** (`docs/notes/imperial-assault-mod-features.md` and the play-flow note on `feature/workshop-attach`):
- *Found, as the notes do:* the expansion toggles 1000 by 5; Done destroying `b0f1b4` and calling `Start`, which destroys every expansion bag, chosen or not; Done1 shuffling the decks and destroying the menu, as its own step after the help steps; the six stacked Done1 buttons; the `onChat` error on short messages starting with a tile letter, and tiles spawning at x 92.5; `Spawn` refusing only White, Black filing cards in the Imperial bars, the right-click flag skipping the figures and `Hero1Pressed` to `Hero5Pressed` taking the last hero's colour; the silent setters; threat level wrapping from 6 to 2 and round 20 resetting; the map's detach after 500 frames (and only below x 130); `LoadMap` twice stacking two maps; Clear Map at the end of a mission, unwounding heroes and leaving cards loose; the second Rebel Upgrade press taking back every tier card, bought ones too; a stray die on a card changing the pool.
- *New:* End of Round turns the turn timer off and sets it to 300 seconds, against the Notebook's four minutes on; Tier 2 and 3 upgrade buttons ignore their first press after a load; mission tokens are colour-shuffled at random in many missions; the Notebook's fix for a lost card button (a fresh bag) is sounder than taking the hero class bag, which is locked.
- *Missed:* the shared `Details` row (two cards of the same name drive one group's tokens); that Buddy's agent runs in Global and can call any global with all its arguments (the study says the setters are "only reachable via Global.call", which is wrong for Buddy); Buddy's own chat hook losing the messages `onChat` errors on; the agenda decks landing face up in public; GUIDs shared between bag contents (`3f7997`, `683749`). The last three need Buddy's agent, the game's hidden information or the bags' contents, which a script study does not see.
- *The Notebook* mostly agrees with the scripts. Two disagreements change play: its colour rules (only Black presses Imperial cards) are not enforced, so Buddy must keep to them itself, and the timer (above). It also says conditions beyond five, objectives, rewards and reinforcements are all hand work.

**Horrified.** The study found that Start Game piles the item tokens on one spot rather than handing them out as the Notebook says, deals a perk to every seated player and is not safe to press twice; that the version boxes make every player a spectator, so Buddy must take its colour back before Start Game; that the Krampus drop replaces the whole UI, removing Start Game, so Start Game comes first; and that the hover tooltips, Cthulhu dials and random hero pick the Notebook describes are not scripted. It also flagged a gap: the hero chooser's handler `playerChosen` was not in its sections, because that UI is XML inside a Lua string. The scan now reads such XML, so a re-run would include `playerChosen` and the `globalStartGame` handlers.

**Still to do:** re-run Horrified's study with the XML-in-Lua fix; run it once through a real desktop assistant on the brain port; have the table agents read the study and the Notebook guidance (helpers exist); and let a person review each study before it moves past drafted.
