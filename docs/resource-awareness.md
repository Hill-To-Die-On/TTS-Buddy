# Hardware and resource awareness

Written 11 November 2026. The start-up checks and the back-off are built (see [what was built](#what-was-built)), and on 12 November so were processor load and [making room](#making-room) by replacing another app's model. The Flamme Rouge [benchmark](model-benchmark.md) is built too. Per-game sample turns are not. Buddy shares a PC with Tabletop Simulator, with Windows and with whatever else the player has running. A local model that takes too much graphics memory doesn't just make Buddy slow: it can freeze the game. This page sets out how Buddy should look at the hardware before it loads anything, and how it should back off while it plays.

## Why

On the development PC (an RTX 4090 with 24 GB of graphics memory and 64 GB of RAM), a 27B model was already loaded in LM Studio. Tabletop Simulator and that model together used about 23 of the 24 GB.
- When Buddy's start-up check loaded a second model beside it, Tabletop Simulator stopped responding and had to be restarted.
- When Buddy later used the loaded 27B model itself, without loading anything, the card sat at 100% load with about 1 GB free and the game stopped responding for several seconds.

A rule about model file sizes can't catch the second case, and it would also wrongly rule out a large model on a PC that has room for it. So there is no fixed size limit. Buddy has to look at what is actually free, when it starts and while it plays, and decide from that.

## Decisions

1. **Measure, don't guess.** At start-up Buddy reads total and free graphics memory (from `nvidia-smi` when it's there), and total and free system memory. If it can't measure graphics memory, it says so and falls back to a cautious fixed rule: no model over 6 GB, and nothing loaded beside another model.
2. **Keep a reserve for the game and for Windows.** Buddy never plans to use the last of the graphics memory. Each game declares how much to keep free once its table is loaded, for Tabletop Simulator, the desktop and anything else on screen. The default is 3 GB. Buddy also keeps 4 GB of system memory free.
3. **Check the fit before loading.** A model's need is estimated from its size on disk plus an allowance for its context. Buddy only loads a model if free graphics memory covers that need and the reserve. It tries its preferred models in order and skips any that don't fit. A model of any size is allowed when it fits with the reserve to spare. The 6 GB limit only applies when memory can't be measured.
4. **A model that is already loaded still has to leave the reserve.** If free graphics memory is already below the reserve before Buddy does anything, Buddy doesn't use a local model at all. It names what is loaded, says how much is free, and suggests unloading it or starting with `--baseline`. The rules-based Buddy needs no graphics memory, so it always works.
5. **Say what was found.** Start-up prints one plain line with the card, how much is free and what Buddy decided, for example "24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. Buddy needs 3 GB free for Tabletop Simulator and Windows, so it won't use a local model."
6. **Back off while playing.** Buddy watches two things during a game: how long the table takes to answer, and free graphics memory. If two calls in a row take over 3 seconds, or free graphics memory drops under 0.5 GB, Buddy pauses itself, says why, and waits for the player to type `resume`. It never keeps asking a model for moves while the game is struggling.
7. **An explicit choice still wins, with a warning.** Setting `TTS_BUDDY_MODEL` pins that model as before. Buddy prints the same findings and a clear warning if it doesn't fit, then does what it was told. The back-off in point 6 still applies.
8. **Try each model against the game before trusting it.** While a model answers its start-up sample turn, Buddy also times the table's answers. If the table slows past the limit in point 6 while the model is thinking, that model is too heavy for this PC right now, whatever the memory figures say. Buddy drops it and tries the next one.
9. **Keep reading.** The measurements aren't taken once. Buddy reads them at start-up, again before each model load, and every few seconds while it plays, because the player may open or close other programs at any time.
10. **Per-game needs live with the game.** Each game adapter carries a small `resources` block: the graphics memory to keep free, and later the smallest model it has been tested with. Signal Run and Flamme Rouge both start with the default reserve.

## Is the model good enough for the game?

Fitting in memory is only half of it. A model also has to play the game sensibly.

What Buddy asks of a model is deliberately small. The rules engine works out the legal moves, and the model picks one from a short lettered list. It doesn't have to know the rules or keep track of the table. That's why a 2.5 GB model has been enough so far:
- Signal Run: after the prompt gained score previews, the 4B model matched the preferred move in all six tactical samples, where the rules-based Buddy matched five.
- Flamme Rouge: a full live race of 13 rounds with no invalid replies, at about 0.15 seconds a choice.

That shows a small model can take legal, reasonable turns. The first [benchmark](model-benchmark.md) now measures how well it chooses: the 4B model beat the rules-based Buddy in 69% of 200 simulated races, but a player that always plays its biggest card beat the rules-based Buddy in 88%. So the small model is better than the rules-based Buddy, and both are weaker than a very simple strategy. Harder jobs will need more: planning several rounds ahead, bigger games, playing as a games master and explaining rules to a new player.

So each game needs its own measure of "good enough":
- **Game-specific sample turns at start-up.** Today the start-up check is one Signal Run turn, even when the table is Flamme Rouge. Each game adapter should supply its own sample turns with a known best answer.
- **An offline benchmark.** Run a model against the rules-based Buddy over many seeded games in the rules engine, with no table needed, and record the win rate and time per choice. That gives each game a list of models it has been tested with. This exists for Flamme Rouge (see the [benchmark](model-benchmark.md)).
- **Choose the most capable model that fits.** Among models that fit in memory, pass the game's sample turns and don't slow the table: one the player already has loaded comes first, then the best one the game has been tested with, then the rest, larger first.

## What was built

Built on 11 November 2026 in `src/resources.js`, with the selection logic in `src/local-models.js` and the back-off in both session loops.

**Defaults.**
- Graphics memory kept free for the game and Windows: 3 GB for both Signal Run and Flamme Rouge.
- System memory kept free: 4 GB.
- Allowance for a model's context on top of its size on disk: 1 GB.
- Back-off: two table calls in a row over 3 seconds, or under 0.5 GB of graphics memory free.
- Graphics memory is read at start-up, before each model load, and at most every 5 seconds during play.
- Processor load is sampled for one second at start-up and before each model load, at the same time as the graphics reading, and about once a second while a model answers its sample turn. It is not sampled during play, so it never holds up a move.
- The processor counts as busy at 85% or more. While it is busy, a model over 6 GB counts as large and isn't used, loaded or not.
- In messages a GB is 2^30 bytes, as Windows counts it.

**How a model is chosen.** Among models that fit: one that is already loaded, then models the game has been tested with (from its game memory), then the rest, larger first, because a larger model is usually the stronger player. Between models of the same size, the Ollama default comes first, then LM Studio's copy of it. At most three are tried. While each answers its sample turn, Buddy pings the table once a second, and two slow answers in a row drop that model. So do two busy processor readings in a row, for a large model.

**Who plays, in order** (see [desktop assistants](desktop-assistants.md#what-was-built)):
1. What the player pinned: `--baseline`, `--assistant` or `TTS_BUDDY_MODEL`.
2. A local model that fits without unloading anything and passes its sample turn.
3. A desktop assistant. It costs the PC no graphics memory and disturbs no other app, so it comes before unloading anyone else's model. If one is connected, Buddy uses it. If another app's model takes the room a local model would need and none is connected yet, Buddy says so and waits for one (see [moving to an assistant](#moving-to-an-assistant)).
4. A local model that fits once another app's model is unloaded, only with the player's permission and only after the wait for an assistant runs out (see [making room](#making-room)).
5. The rules-based player.

### Moving to an assistant

The User's rule (12 November 2026): when another app's model fills the graphics card, Buddy moves off local models and onto a Claude or ChatGPT subscription through a desktop assistant. Unloading the other app's model is the last resort.

**At start-up.** When no local model fits without unloading another app's model, and no assistant is connected, Buddy says three things and waits, even with permission to unload saved:
- "Graphics memory is taken by gpt-oss-20b in LM Studio, another app's model, so Buddy will use a desktop assistant instead."
- How to connect one: the tool helper (`node src\brain-mcp.js`) or the question page, with its address.
- "Buddy is waiting up to 2 minutes for one to connect. Type baseline to use the rules-based player now, or stop to quit."

This move is on by default. The [settings page](settings-page.md) can turn it off ("When another app's model fills the graphics card, move to a desktop assistant", `assistantWhenShort` in `settings.json`): Buddy then skips this wait, and mid-game it pauses instead of handing over.

If an assistant connects, it plays. `baseline` gives the rules-based player and unloads nothing. If the wait runs out, Buddy goes on to [making room](#making-room), with permission as before, and then to the rules-based player.

**Mid-game.** While Buddy plays with its own local model, two things move its moves to an assistant:
- graphics memory under the back-off threshold (0.5 GB), read at most every 5 seconds;
- a model another app loads after Buddy chose its player, read from Ollama, LM Studio and Unsloth Studio at most every 5 seconds. Buddy's own model and models already loaded when it chose don't count.

With an assistant connected, Buddy says why in one line (for example "Another app has loaded gpt-oss-20b in LM Studio, so Buddy will release its local model and hand its moves to the desktop assistant for the rest of this game."), unloads its own model if it loaded it, says the privacy line, and the assistant answers from the next decision. Nothing restarts: each session reads the table afresh, so the game carries on where it was. Once on the assistant, Buddy stays there for the rest of the game, even when memory recovers, so it never flips back and forth.

**Freeing the model Buddy was using** (The User's addendum, 12 November 2026). Moving to an assistant also frees the local model Buddy had been using, at start-up (after a local model failed its sample turn or was too slow) and mid-game. Freeing means:
- unload the model with the provider's own call;
- read graphics memory again (up to three readings a second apart, while the provider frees it);
- say in one line how much was freed, for example "Buddy unloaded qwen3-4b-instruct-2507 from LM Studio. The graphics card has 9 GB free now, 2 GB more than before."

A model Buddy loaded itself is always freed. A model that was already loaded and that Buddy used or tried is freed only with the saved permission (`--may-unload-models`, `TTS_BUDDY_MAY_UNLOAD=1` or `mayUnloadModels`), or after a yes to "Buddy was using qwen3:4b in Ollama, which was loaded before Buddy started, and another app may be using it. Unload it now that the desktop assistant is playing? [y/N]". Without either it stays loaded and one line says how to allow it; when Buddy stops it offers such a model back, as in [making room](#making-room). A model of another app's that Buddy never used is only touched by making room. The model is freed before the assistant's first move, and a failed unload is one line that never stops the switch. A model Buddy drops at start-up gets the same freed-memory line.

With no assistant connected, Buddy pauses as before and offers two ways on: "Connect a desktop assistant such as Claude or ChatGPT and type resume to let it take over, or type baseline to carry on with the rules-based player." `baseline` also unloads Buddy's own model. Typing `resume` without connecting one checks again: if memory has recovered and no new model is there, Buddy carries on with its local model.

### Making room

Another app may have a model loaded, such as the 27B model the Codex app uses through LM Studio on the development PC. Unloading it can interrupt that app's work, so Buddy never does it on its own.

- **When.** No local model fits beside the loaded one, no desktop assistant connected while Buddy waited for one, and unloading that one model would leave room for a model Buddy hasn't tried yet. Buddy picks the smallest loaded model that makes enough room, and only in Ollama or LM Studio (Unsloth Studio has no unload call Buddy uses). Without a graphics reading it only does this when that model is the only one loaded, and only for a model of 6 GB or less.
- **Permission.** Either a saved setting, or a yes at start-up:
  - `start-buddy.cmd --may-unload-models` allows it for that start, and so does `TTS_BUDDY_MAY_UNLOAD=1`.
  - `"mayUnloadModels": true` in Buddy's `settings.json` (in `%LOCALAPPDATA%\TTS Buddy\`, or the folder `TTS_BUDDY_HOME` names) allows it every time. Answering `always` to the question saves it there.
  - Otherwise Buddy asks, for example: "LM Studio has qwen3.5-27b loaded, and another app may be using it. Unload it so Buddy can load LM Studio qwen3-4b-instruct-2507? Type y for yes, always to allow this from now on, or press Enter to leave it:". Anything but y, yes or always leaves the model loaded.
  - With no console to ask on and no permission, Buddy unloads nothing and says how to allow it.
- **What happens.** Buddy unloads the model with the provider's own call, reads the memory again (up to five readings a second apart, while the provider frees it), then loads its own model and gives it the usual sample turn. If that model doesn't fit or fails, Buddy unloads it and reloads the other app's model straight away.
- **When Buddy stops.** It unloads its own model first, then reloads the other app's model with the provider's own call: at once with the saved setting or the flag, otherwise after a yes to "Buddy unloaded qwen3.5-27b from LM Studio when it started. Reload it now? [y/N]". LM Studio gets back the context length the model had. Without a yes Buddy leaves it unloaded and says so.
- One plain line says each step: what was unloaded and why, what was reloaded, or what was left as it was.

**What the player sees at start-up.** One line, for example:
- "24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it can load a model of up to 16 GB."
- "24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. Buddy needs 3 GB free for Tabletop Simulator and Windows, so it won't use a local model." This is followed by advice to unload that model or start with `--baseline`.
- "Buddy could not read the graphics card's memory (nvidia-smi was not found), so it will play safe: it won't use a model over 6 GB or load one beside another model."
- With the processor busy, a second line: "The processor is at 93% over the last second, so Buddy won't use a local model over 6 GB, which would slow the game down."

**While playing.** With a local model, a short card or another app's new model moves Buddy onto an assistant, as above. Otherwise Buddy pauses once and says why, for example "Buddy paused because the table took more than 3 seconds to answer twice in a row, which suggests the game is struggling. Type resume when it runs smoothly again."

**Details worth knowing.**
- `--baseline` measures nothing, because the rules-based Buddy needs no graphics memory. The slow-table pause still applies to it.
- A model pinned with `TTS_BUDDY_MODEL` gets the same findings and a warning if it doesn't fit, then is used anyway. It has no sample turn, so only the in-play back-off protects the game.
- A model on another machine (through `TTS_BUDDY_OLLAMA_URL`) gets no fit check, since it uses none of this PC's graphics memory.
- With several NVIDIA cards, Buddy plans with the first one it can read.
- Buddy asks Unsloth Studio which models are loaded through `/api/inference/loaded-models`, at start-up and every 5 seconds during a local-model game. It never asks for `/v1/models`, which scans the whole model folder on disk and can hang Studio. Without `TTS_BUDDY_UNSLOTH_API_KEY` it sends the dummy key that keyless inference accepts.
- The start-up sample turn is still Signal Run's, even on a Flamme Rouge table.

**Checked so far.** Automated tests with fakes for the measurements, the processor readings, the providers and the table. The real measurement was run once on the development PC and read its RTX 4090 in about a tenth of a second. Nothing has been checked with Tabletop Simulator running yet: whether 3 GB is the right reserve, whether the slow-table rule ever pauses during normal play, and whether the once-a-second ping disturbs the game. Making room and moving to an assistant have not been tried with a real model or assistant: no real model was unloaded or loaded while it was built, because a live game was running on the development PC. Whether 85% is the right processor threshold is also unchecked.

## What this doesn't do yet

- It reads NVIDIA cards only. AMD and Intel cards fall back to the cautious rule.
- Windows doesn't report graphics memory per program on this kind of card, so Buddy can't say how much the game itself is using. That's why the reserve is a fixed amount per game for now.
- The per-game sample turns in "Is the model good enough for the game?" are planned, not built, and no model is listed as tested for a game yet. Until then Buddy can't tell a strong model from a weak one when it starts.
- It doesn't watch processor load during play, only at start-up and during the sample turn.
- Larger is only a stand-in for stronger. A thinking model, such as the 27B model in LM Studio, uses Buddy's short reply on reasoning and fails its sample turn whatever its size, and costs a load and an unload first.

## Done means

- Unit tests for the measurements (with a fake `nvidia-smi`), the fit check, each start-up message and the pinned-model warning.
- Session tests for the back-off: slow table calls and low graphics memory each pause Buddy once, and `resume` carries on.
- Signal Run and Flamme Rouge start-up behave the same as today when there's plenty of memory free.
