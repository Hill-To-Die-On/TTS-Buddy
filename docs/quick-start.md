# Signal Run: personal Windows MVP quick start

This is a local prototype for Windows and Tabletop Simulator. The bridge, packaged save and complete matches have been tested locally. The [validation record](validation.md) tracks the remaining pilot checks. Signal Run uses a scripted on-screen hand and physical tabletop markers for the deck count and last played card. The human sits at White. Treat the Windows host and table script as trusted.

If you have the personal-use MVP ZIP, start with its `START HERE.txt` and use the prebuilt save. The build instructions below are for a source checkout.

## Prerequisites

- Node.js 24 and Tabletop Simulator for Windows.
- For a model opponent, run at least one local server from the table below.
- Close other TTS external editors and Buddy instances. One program can listen on port 39998 at a time.
- No local model, or not enough room for one? Start with `--assistant` to let a desktop assistant such as Claude or Codex choose Buddy's moves on your own subscription. It hasn't been tried with a real assistant yet. See [desktop assistants](desktop-assistants.md).
- Keep graphics memory free for the game. When Buddy starts with a local model it measures what the PC can spare and says so in one line. It keeps 3 GB of graphics memory free for Tabletop Simulator and Windows, and only loads or uses a model that leaves that much. If there isn't room, it tells you what is loaded and suggests unloading it or starting with `--baseline`. If the game gets slow while you play, Buddy pauses and says why. Type `resume` when things are running smoothly again. See [resource awareness](resource-awareness.md).
- Another app's model in the way? If a model another app loaded (in Ollama or LM Studio) leaves no room, Buddy moves to a desktop assistant such as Claude or ChatGPT instead. It says how to connect one and waits up to 2 minutes; type `baseline` to play the rules-based Buddy instead. The same happens mid-game if the card runs short or another app loads a model while Buddy plays with its own: Buddy hands its moves to a connected assistant, or pauses and offers `baseline`. Only if the wait runs out can Buddy unload the other app's model and load one that fits, and only with your permission. When Buddy moves to an assistant it also unloads the local model it was using and says how much graphics memory that freed. It asks first if that model was already loaded before Buddy started, unless you gave permission. It asks first, naming the model. To allow it without the question, start with `start-buddy.cmd --may-unload-models`, set `TTS_BUDDY_MAY_UNLOAD=1`, or answer `always` once. When Buddy stops it reloads that model, or asks first if you only said yes for that time. See [making room](resource-awareness.md#making-room).

| Provider | Setup |
| --- | --- |
| Ollama | Start [Ollama for Windows](https://ollama.com/download/windows) on port 11434. Buddy prefers a model that is already loaded, then its preferred Qwen3 4B tag if it is installed. |
| LM Studio | Start the [local server](https://lmstudio.ai/docs/developer/core/server) from the Developer tab on port 1234. Buddy can load a suitable model from the installed library. For a server that requires a token, set `TTS_BUDDY_LM_STUDIO_API_KEY` in the PowerShell session used to launch Buddy. |
| Unsloth Studio | Start the local API on port 8888 and load a text model in Studio. For a server that requires a key, set `TTS_BUDDY_UNSLOTH_API_KEY` in the PowerShell session used to launch Buddy. Buddy only asks Studio which model is loaded, never for its full model list, which makes Studio scan its whole model folder. [Unsloth local API](https://unsloth.ai/) |

## Install the demo table

1. Run `npm run build` in this folder. `tts/Signal Run.json` is generated from the included sanitized empty table and Global script.
2. Copy that JSON into `Documents\My Games\Tabletop Simulator\Saves` as an unused `TS_Save_<number>.json` file. Pick an unused number so your existing saves are safe.
3. Open TTS Singleplayer and find the slot under Save & Load. Its tile may initially show a question mark. Load the slot and sit at White.

## Play a local match

1. Open Signal Run in Singleplayer and sit at White.
2. Start your local model server. Double-click `start-buddy.cmd` or run it from PowerShell. The window shows which provider and model it is testing. Wait for **Buddy started**.
3. If the check fails, Buddy tries another suitable local candidate. With Ollama running, Buddy can offer to download a suggested model when no candidate works. Enter y to approve the listed download. Enter alone declines it. The launcher checks the model before starting a match.
4. Click **New match**, then play a card from the White hand. See [the Signal Run rules](signal-run.md).

## Pin an Ollama model or use the baseline

Set `TTS_BUDDY_MODEL` to pin a specific Ollama model. Set `TTS_BUDDY_OLLAMA_URL` to choose the Ollama server for that pinned model, which defaults to `http://127.0.0.1:11434`. Setting the URL on its own pins Buddy's default model on that server. Either setting skips automatic discovery, which always looks at the usual local ports. For example, to use a model imported into a separate development instance, run the following in PowerShell.

```powershell
$env:TTS_BUDDY_MODEL = 'tts-buddy-qwen3-4b:latest'
$env:TTS_BUDDY_OLLAMA_URL = 'http://127.0.0.1:11436'
.\start-buddy.cmd
```

To resume automatic selection in that PowerShell session, clear both settings.

```powershell
Remove-Item Env:TTS_BUDDY_MODEL, Env:TTS_BUDDY_OLLAMA_URL -ErrorAction SilentlyContinue
.\start-buddy.cmd
```

For a deterministic opponent, run the following from the extracted folder.

```powershell
.\start-buddy.cmd --baseline
```

Buddy keeps what it learns about each game, including its public turn history, in `%LOCALAPPDATA%\TTS Buddy\games\<game>\` (set `TTS_BUDDY_HOME` to move it). Commands in the Buddy window are pause, resume, memory and stop; `memory` shows what Buddy knows about the game. To clear what it has learned, start it with `--reset-learnings <game>`, or `--forget-game <game>` to delete that game's folder. The table has **Pause**, **Resume**, **Take over** and **Release Buddy** controls. Takeover lets White see and play Buddy's cards. If Buddy pauses after an uncertain result, check the table and type resume. Buddy reads the state again before deciding. After reloading a saved match, use the table's **Resume** button.

New to Signal Run? Press **Tutorial** on the table for a step-by-step walkthrough of the rules, with a few practice moves. It pauses any match in progress, and **Leave tutorial** takes you back to it. If Buddy is running a local model, it adds a short explanation of each step. See [tutorial mode](tutorial.md).


## Horrified on the Workshop table (early test build)

Buddy can play Horrified with you as a team, on the Workshop game **Horrified - All Versions + Krampus Expansion - HD**, and teach it if you've never played. Only the Universal Monsters set is supported so far. Buddy's rules for it are its own reading of the rulebook, marked drafted, so the rulebook in the mod is the authority if they disagree. None of this has been tried on the live table yet; see [validation](validation.md).

1. Load the game from **Games → Workshop** in Singleplayer, and unpack Universal Monsters (right-click its bag and choose Play Universal).
2. Run `start-buddy.cmd`, or `start-buddy.cmd --baseline` for the rules-based Buddies. Wait for Buddy to say it has joined Horrified.
3. Choose the seats on the panel Buddy puts on the table: each colour can be you, a Buddy or empty. Sit at your colour with TTS's normal colour change. You can also start Buddy with, for example, `--seats Red=person,Yellow=buddy,Blue=buddy`.
4. **To learn first,** press **Tutorial**. Twelve short lessons walk through the game, four of them with practice moves you make on the panel. Press **Leave tutorial** when you're done.
5. Choose the Monsters (Dracula and the Creature for a first game, or `--monsters dracula,creature`) and press Start. For a **guided first game**, start Buddy with `--guided`. Buddy then explains your options before each turn and what's about to happen before each Monster step, and pauses until you press **Next** (or type `next`). While its rules are drafted, it also shows each Buddy's move and waits for your OK (`ok <colour>` or `no <colour>`).
6. On your turn, move your Hero and Items with the normal controls, then press **Done**. Every legal action is also a button on your panel. When a Buddy wants to move your Hero or take your Items, you'll get Yes and No buttons.

Buddy window commands here include seats, seat, takeover, release, yes, no, ok, next, done, answer, learn, pause, resume, memory and stop. If the table can't read an Item's number, Buddy asks you; type `learn <item> <number>`, and it remembers it for next time.

## Imperial Assault on the Workshop table (early test build)

Buddy plays the Empire in an Imperial Assault campaign and runs each mission as games master, on the Workshop game **Imperial Assault 3D**. You and your friends play the Rebel heroes, and a Buddy can play a hero beside you. Only **Aftermath**, the first mission, has been checked to play fully on the live table so far. The other Core missions set up, but many of their mission rules aren't carried out on the table yet, so expect them to stall or end early. See [Imperial Assault](imperial-assault.md) for the plan and what's been checked.

1. Load the game from **Games → Workshop** in Singleplayer and let it finish loading.
2. Run `start-buddy.cmd`, or `start-buddy.cmd --baseline` for the rules-based Buddy. Wait for Buddy to say it has joined Imperial Assault. Buddy can join at any point of the mod's setup, or after it.
3. **Do the mod's own campaign setup with Buddy.** Buddy follows it from the table and says each step in the chat and the Buddy window. It draws nothing of its own until the setup is done.
   - **Expansions:** the mod asks "Use Which Expansions?". Buddy knows the Core Set only, so for a Core campaign untick all eight expansions, then press Done. The mod lays out the chosen sets' cards.
   - **Heroes:** each person drags a hero sheet onto their organiser, the coloured mat for their seat above the map. Then press the button with your hero's name on your sheet: the mod sets out the hero's figure, tokens and class deck. A Buddy at a Rebel seat takes its own sheet and presses its button. Buddy reads the organisers, so the table decides who plays which hero. If that differs from what Buddy was started with, Buddy says so and goes with the table.
   - **The Empire** (campaigns only): Buddy, at Black, chooses the Imperial class (open to everyone) and builds its agenda deck from six agenda sets, face down. Which sets it chose stays secret.
   - **Side missions** (campaigns only): the campaign is the Core campaign. The Rebels choose four green side missions, each rewarding a different ally. A Rebel Buddy proposes four and asks a person. With only people at the Rebel seats, type `answer <colour> <number>` from the list in the Buddy window. Buddy then deals the side mission deck face down: the red mission of each hero, the four greens, and four grey ones at random that nobody sees.
   - **Space for Buddy's map:** unused laid-out cards left where Buddy's map or board goes are moved aside by Buddy, position only, onto one pile beside the Blue organiser, and it says which.
   - When Buddy says the setup is done, you can press Done on the mod's help menu; it shuffles the decks. Buddy then draws its own grid of the mission with its own pawns, puts its board of buttons beside it, and lays out the mission's story card.
4. **Seats.** **Black is always Buddy**: the Empire and games master. **Blue, Red, Green and Purple** are the Rebel seats, and each can be a person, a Buddy or empty. A hero sheet on a seat's organiser makes it a person's seat. To have a Buddy play a Rebel hero, start Buddy with `--seats`, for example `--seats Blue=person,Red=buddy`; `--heroes Red=gaarkhan` says which hero it takes. Sit at your seat's colour with TTS's normal colour change; the host can press the buttons for a seat nobody sits at, so one person can play two heroes. On a table without the mod's setup, choose the seats and heroes on Buddy's board instead (only the host can change them). Two to four heroes play. With two, each hero has Legendary (+10 health, two activations a round). With three, each has Heroic (+3 health), and you choose which hero starts with the second activation token. The hero names for `--heroes` are fenn, gaarkhan, diala, jyn, mak and gideon.
5. Press **Start the mission** (or type `start`). To play a campaign rather than a single mission, start Buddy with `--campaign <group>`, where the group is a name of your choosing in lower-case letters, digits and dashes, for example `--campaign friday-group`. Buddy begins a new Core campaign for that group, or carries on the one it saved. The record is kept in `%LOCALAPPDATA%\TTS Buddy\games\imperial-assault\campaigns\`.

**Who plays Buddy's choices.** Buddy's rules-based players make every choice for the Empire and for a Rebel Buddy. Black's bigger choices (where the reserves deploy, how to spend threat, a mission's choice, the Imperial upgrades) can also go to a local model or a desktop assistant such as Claude or ChatGPT, chosen as for the other games (`--local`, `--assistant`, or a model in `TTS_BUDDY_MODEL`); `--baseline` keeps the rules-based player for all of them. The Empire has secrets the Rebels mustn't see, so keep the assistant's window and its question page out of the Rebels' sight. Buddy doesn't print the assistant's reasons or the question page's address in its own window. A Rebel seat can't use the model or assistant, as it also plays the Empire: write `Red=buddy`, not `Red=buddy:assistant`.

**What to expect in Aftermath.**
- Buddy reads the mission's introduction and rules in the chat, and says what happens as it happens: every attack with its dice, damage, doors opening, the Empire's reinforcements and the end of each round.
- The Rebels activate first. On your hero's activation, move by putting your pawn down on a square, and use the board's buttons for attacks and other actions. Dice are rolled by Buddy and shown in the chat. Press **Done: end this activation** when you've finished.
- A Rebel Buddy plays its own hero and says why in the chat. Before it does anything to your hero (Gideon's Command, a Blast next to you) or spends the party's credits, you get **Yes** and **No** buttons.
- The Empire keeps threat and the round itself. Its reserves, the events still to come and any rules or endings the mission keeps back stay hidden until the mission brings them in.
- The Rebels win by destroying all four terminals. The Empire wins if every hero is wounded or round 6 ends. If something happens that Buddy can't see on the table, type it: `fact destroyed terminal-2`, `fact doorOpened <door>` or `fact heroesWounded`.

**The stage between missions.** In a campaign, Buddy writes the result into the campaign log, clears its pieces from the table and saves the record. Then come the Rebel upgrades: each person chooses their hero's class cards and items on the board, and a Rebel Buddy chooses for its own hero (it asks first before spending shared credits). The Empire's upgrades follow. Its class cards are open information, so Buddy says which it takes; its agenda cards stay secret. Then choose the next mission. Buddy loads its files onto the table and starts it; if it doesn't, type `continue`.

Buddy window commands here are start, seats, seat, takeover, release, yes, no, ok, next, answer, done, learn, pause, resume, status, memory, stop, `fact <destroyed|doorOpened> <id>` and continue.

## The settings page

Double-click `buddy-ui.cmd`, or run `start-buddy.cmd --ui`, to open Buddy's settings page in your browser. No game needs to be running. It prints its address (`http://127.0.0.1:39996/?token=...`) once; keep that window open while you use it.

- **Models:** live graphics memory and processor readings, the local models each provider has, who plays Buddy's moves (a first choice and an ordered list of fallbacks), and the two graphics memory settings.
- **Games:** each game's start-up defaults (seats, heroes, Monsters, the guided game, the play group, chat and taunts), the rules-based player's settings, Imperial Assault's play groups, and resetting learnings or forgetting a game, each with a typed confirmation.
- **Training:** the benchmarks and tuners as one background job at a time, at most 4 workers, with a cancel button and an offer to save tuned settings.
- **Status:** whether Buddy is running, its game, seats and recent lines.

Saved settings are start-up defaults: a flag such as `--baseline` or `--seats` still wins. See [the settings page](settings-page.md).

## Checks and troubleshooting

The launcher keeps an interactive window open after a startup error. Read the message before pressing Enter to close it. Check that the entire ZIP is extracted and the server you want is running. If port 39998 is busy, close the other external editor or Buddy instance and restart. If Buddy cannot connect to the table, confirm Signal Run is open in Singleplayer.

If the table chat shows a Global Lua error during load and **New match** is missing, preserve any match you want to keep. Load a fresh copy of the supplied Signal Run save in a separate slot. Once it loads, **New match** is the leftmost button in the centre panel.

Run `npm ci` once to install the pinned development-only Lua test harness, then `npm test`. The application uses Node built-ins at runtime. If the three launcher tests fail with "'start-buddy.cmd' is not recognized", your shell has `NoDefaultCurrentDirectoryInExePath` set (some AI coding tools set it). Clear it for the test run, for example `env -u NoDefaultCurrentDirectoryInExePath npm test` in Git Bash.

## Flamme Rouge on the Workshop table (early test build)

Buddy can also race you at Flamme Rouge on the Workshop table **Flamme Rouge [ENG] [RUS]**. You need to be subscribed to that Workshop game yourself, because Buddy doesn't include any of it. This is an early build, and [validation](validation.md) says what has and hasn't been checked on the live table.

1. In Tabletop Simulator, start Singleplayer and load the game from **Games → Workshop**. Use the Workshop copy as it loads, not a saved table that has been rearranged.
2. Sit at Blue, Red, Brown or Green (click your name at the top right and choose **Change Color**). White has no seat on this table, and Buddy will ask you to move if you start from there.
3. Run `start-buddy.cmd`, or `start-buddy.cmd --baseline` for the rules-based Buddy. It works out which game is on the table. Wait for **Buddy joined Flamme Rouge**.
4. Press **Start race with Buddy** at the bottom right of the screen, or type `start` in the Buddy window. Buddy takes the seat across the table and outlines a spot in front of each deck: yellow for your cards, grey for its own.
5. Drag your two riders onto the start squares behind the start line, then press **My riders are placed** (or type `ready`). Buddy snaps them into their lanes and places its own.
6. Each round, for each of your riders: draw four cards from that rider's deck (hover over the deck and press 4), put one face down on its yellow spot, and put the other three face up in a pile behind the deck. When both cards are down, press **My cards are down: reveal** (or type `reveal`).
7. Buddy turns the cards over, moves all four riders from the front, applies slipstream and hands out exhaustion cards, saying what it's doing in the chat. Exhaustion cards for your riders land face up on your piles behind the decks. When a deck runs out, shuffle its pile and use that as the new deck.
8. The race ends when a rider crosses the finish line. To race again, load the Workshop game afresh. Buddy joins the new table by itself.

Buddy window commands on this table are start, ready, reveal, pause, resume, status, memory and stop.

Things to know:
- Buddy plays its own cards from its own decks into its seat's hand, and puts its choices face down on the grey spots. Please leave those where they are.
- Buddy never reads your hand, and it doesn't use the value of a face-down card until it's turned over.
- If something isn't right when you press a button (a rider off the start squares, a card missing from a spot), Buddy says what to fix and changes nothing.
- Buddy loads a small helper into the running game. It never changes the Workshop game on disk. The helper isn't kept if you save the table, so start a race from a fresh load.
