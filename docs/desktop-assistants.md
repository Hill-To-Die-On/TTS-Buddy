# Playing with a desktop assistant

Written 11 November 2026. It is built (see [what was built](#what-was-built)) but has not been tried with a real assistant. It sets out how Buddy can hand its decisions to a desktop assistant on the player's own subscription, such as Claude or ChatGPT, instead of a local model.

## Why

A local model isn't always the right player.
- **The PC can't spare the memory.** [Resource awareness](resource-awareness.md) now makes Buddy refuse a local model that would starve the game. Without another option, that leaves only the rules-based Buddy.
- **The game needs more than a small model can give.** Picking a card in Flamme Rouge is one thing. Planning a skirmish, negotiating, running a game as games master or teaching a new player are much harder, and bigger games will need a stronger player than most PCs can run.
- **No local model is set up.** Many players have a Claude or ChatGPT subscription and no model server.

A desktop assistant runs in the cloud, so it costs the PC no graphics memory, and the strongest models are available through it.

## What stays the same

The assistant gets game actions and nothing else. It is asked the same question a local model is asked: the public state, Buddy's own hand and a short lettered list of legal moves. It answers with one letter. The rules engine still checks everything, and Buddy's table agent still moves the pieces. The assistant never controls Tabletop Simulator itself.

That last point comes from experience. The first desktop-control test in this project ([M0 evidence](m0-evidence.md)) could read a Checkers board but couldn't drag a piece. Asking an assistant to click a clearly labelled button is a far easier job than moving pieces on a 3D table.

## Two ways for an assistant to answer

Buddy opens one local "brain" port on 127.0.0.1 that holds the current question. Both routes use it.

1. **Tools (preferred).** A small helper program speaks the Model Context Protocol and offers the assistant three tools: wait for Buddy's next decision, choose a letter, and ask for the status. An assistant that can use local tools plays by calling them in a loop. Nothing on screen is clicked, so it's fast and dependable.
2. **Desktop control (fallback).** Buddy also serves the same question as a plain page with large lettered buttons. An assistant that can see the screen and click, but can't use local tools, reads the page and clicks a letter.

Either way, each answer goes through the same checks as a local model's: it must be one of the offered letters, it must arrive before the question goes stale, and a late or invalid answer pauses Buddy without making a move.

## Choosing the player

Buddy decides at start-up and says what it decided, in this order:
1. What the player asked for: a flag such as `--baseline` or `--assistant`, or a model pinned with `TTS_BUDDY_MODEL`.
2. A local model, if one fits in memory and is good enough for this game.
3. A desktop assistant, if one is already connected. For a game that needs an assistant, Buddy waits for one to connect.
4. The rules-based Buddy, which always works.

A different order can be saved on the [settings page](settings-page.md): a first choice (the rules-based player, one local model, any local model or a desktop assistant) and an ordered list of fallbacks. A flag or `TTS_BUDDY_MODEL` still wins over it.

Each game says how strong a player it needs. Signal Run and Flamme Rouge are fine with a small local model or the rules-based Buddy. A more complex game can say it needs a desktop assistant, and Buddy will then ask for one and won't quietly play badly.

If an assistant stops answering mid-game, Buddy pauses and says so. The player can reconnect it, or tell Buddy to carry on with the rules-based player.

## What the player should know

- **What leaves the PC.** The question is sent to the assistant's provider: the public state of the table and Buddy's own cards. Nothing else is sent, and never the player's hand. Buddy says this once when an assistant connects.
- **Buddy's cards are on this PC's screen.** The assistant's chat, or the page with the buttons, shows Buddy's hand. For a fair game against Buddy, the player shouldn't read them. Keeping that window on another screen or minimised is enough.
- **It uses the subscription.** No API key is needed. The assistant's own usage limits apply, and a 14-round race is about 56 decisions.
- **It's slower.** An assistant will take seconds per decision where the small local model takes a fraction of one.

## Safety

- The brain port listens on 127.0.0.1 only.
- Every request needs a random token that Buddy creates at start-up, so another program or web page on the PC can't choose Buddy's moves.
- The page with the buttons shows the question and nothing else: no table controls and no way to run commands.

## What was built

Built on 11 November 2026. No real assistant has been connected yet, so everything below is checked by automated tests only.

**Starting it.** Run `start-buddy.cmd --assistant`. Buddy prints the address it is listening on and the address of the question page, and says once what the assistant's provider will receive.

**The brain port** (`src/brain.js`). It listens on 127.0.0.1 port 39997, or a free port if that one is taken. Each start creates a new random token. It writes its address and token to `%LOCALAPPDATA%\TTS Buddy\brain.json` so the tool helper can find it, and removes that file when Buddy stops. `TTS_BUDDY_BRAIN_FILE` moves the file, and so does `TTS_BUDDY_HOME`, which moves the whole `TTS Buddy` folder. If you set either, give the tool helper the same variable in its settings.

**The tool helper** (`node src/brain-mcp.js`). It offers three tools: `wait_for_decision`, `choose_move` and `get_status`. A fourth, `say_in_chat`, answers a chat question in a Horrified game (added 13 November 2026, see [table chat](table-chat.md#voices)). A fifth, `answer_study`, answers a study question while Buddy learns a mod's scripts with `--study` (added 17 November 2026, see [mod study](mod-study.md#what-was-built)): a long prompt with part of the scripts, answered with JSON in a fixed shape. The tool descriptions tell the assistant to pick only an offered letter, to keep Buddy's cards to itself and never to control Tabletop Simulator.

**The question page.** The question and one large button per letter, with no scripts at all. It reloads when the question changes.

**How Buddy chooses its player.** It says which it chose and why, in one line:
1. What was asked for: `--baseline`, `--assistant` or `TTS_BUDDY_MODEL`.
2. A local model that fits without unloading anything and passes its sample turn.
3. An assistant that is already connected. When another app's model takes the room and none is connected, Buddy says so, says how to connect one and waits up to 2 minutes (`baseline` gives the rules-based player).
4. A local model that fits once another app's model is unloaded, only with the player's permission (built 12 November 2026, see [making room](resource-awareness.md#making-room)).
5. The rules-based player.

Buddy no longer stops when no local model can be used. It carries on down that list. An assistant comes before unloading another app's model because it costs the PC no graphics memory and leaves the other app alone. When Buddy picks it for that reason, it says "because no local model fits without unloading another app's model, and one is connected". A busy processor also rules out a large local model, which can leave the assistant as the best player. A game can be marked as needing an assistant, and Buddy then waits for one to connect. Signal Run and Flamme Rouge accept any player.

**Taking over mid-game** (built 12 November 2026). While Buddy plays with its own local model, a card running short of graphics memory or a model another app loads moves Buddy's moves to a connected assistant from the next decision, with no restart. Buddy releases its local model and stays on the assistant for the rest of the game. With no assistant connected it pauses and offers to connect one and type resume, or to type baseline. The brain port now stays open beside a local model, and beside a model pinned with `TTS_BUDDY_MODEL`, so an assistant can connect at any time. See [moving to an assistant](resource-awareness.md#moving-to-an-assistant).

`baseline` now works with a local model too, not only with an assistant, and unloads Buddy's model.

Moving to an assistant, at start-up or mid-game, frees the local model Buddy was using before the assistant's first move: unloaded with the provider's own call, graphics memory read again, and one line saying how much was freed. A model that was loaded before Buddy started is freed only with the saved permission or a yes. See [freeing the model Buddy was using](resource-awareness.md#moving-to-an-assistant).

When Buddy ends up with the rules-based player, a second line says how to connect an assistant: "To let a desktop assistant such as Claude or ChatGPT play instead, start Buddy with --assistant and connect it through the tool helper (node src\brain-mcp.js) or the question page. See docs/desktop-assistants.md."

**When an assistant goes quiet or answers wrongly.** After 60 seconds without an answer, or an answer that wasn't one of the letters, Buddy pauses and says so. Type `resume` to ask again, or `baseline` to finish the game with the rules-based player.

**The assistant's reason.** If the assistant gives a one-line reason for its move, Buddy prints it as "Buddy says: ...". In Imperial Assault it doesn't: Buddy plays the Empire there, and a reason could give away the Empire's secrets to the Rebels at the table.

**The question page's address.** Buddy prints it once it knows the game. In Imperial Assault it doesn't print the address, whose key opens the Empire's questions. It says which connection file holds the address and key instead, and asks you to keep the assistant's window and the page out of the Rebels' sight.

**Not built.** The assistant doesn't explain tutorial steps yet.

**Connecting an assistant.** These steps are untested:
- Claude's desktop app: add a `tts-buddy` entry to its tool server settings that runs `node` with the full path to `src\brain-mcp.js`, restart the app, then ask it to play as Buddy with the tts-buddy tools.
- Claude Code: `claude mcp add tts-buddy -- node "<folder>\src\brain-mcp.js"`, then ask it to play as Buddy.
- Codex: probably the same helper through its own tool server settings.
- An assistant using desktop control: open the question page address Buddy prints and ask the assistant to click the button for its choice each time the page changes.

## To find out in a spike

- Which desktop apps can use a local tool server today, and how each is set up. Claude and Codex are the first to try: on the development PC both are already set up with desktop control, so the button page can be tried with either as soon as it exists.
- Whether an assistant will keep the tool loop going for a whole race without the player having to nudge it, and how long the "wait for Buddy's next decision" tool should block.
- How long a decision takes, and whether usage limits get in the way over a full race.
- For the desktop-control route: whether each assistant reads the page and clicks the right button reliably, and how long that takes.
- Whether the assistant should also do the teaching, since explaining rules well is where a stronger model helps most.

## Done means

- The brain port, its token check and the question page, with tests.
- The tool helper, tested against a scripted assistant.
- Player choice at start-up, including a game that asks for an assistant.
- A full simulated race played through each route by a scripted stand-in for the assistant.
- A live race with a real assistant, written up in [validation](validation.md).
