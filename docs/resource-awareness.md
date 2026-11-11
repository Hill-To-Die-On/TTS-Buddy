# Hardware and resource awareness

Written 11 November 2026. Buddy shares a PC with Tabletop Simulator, with Windows and with whatever else the player has running. A local model that takes too much graphics memory doesn't just make Buddy slow: it can freeze the game. This page sets out how Buddy should look at the hardware before it loads anything, and how it should back off while it plays.

## Why

On the development PC (an RTX 4090 with 24 GB of graphics memory and 64 GB of RAM), a 27B model was already loaded in LM Studio. Tabletop Simulator and that model together used about 23 of the 24 GB.
- When Buddy's start-up check loaded a second model beside it, Tabletop Simulator stopped responding and had to be restarted.
- When Buddy later used the loaded 27B model itself, without loading anything, the card sat at 100% load with about 1 GB free and the game stopped responding for several seconds.

A rule about model file sizes can't catch the second case. Buddy has to look at what is actually free.

## Decisions

1. **Measure, don't guess.** At start-up Buddy reads total and free graphics memory (from `nvidia-smi` when it's there), and total and free system memory. If it can't measure graphics memory, it says so and falls back to the cautious rule it has today: load nothing beside a model over 6 GB.
2. **Keep a reserve for the game and for Windows.** Buddy never plans to use the last of the graphics memory. Each game declares how much to keep free once its table is loaded, for Tabletop Simulator, the desktop and anything else on screen. The default is 3 GB. Buddy also keeps 4 GB of system memory free.
3. **Check the fit before loading.** A model's need is estimated from its size on disk plus an allowance for its context. Buddy only loads a model if free graphics memory covers that need and the reserve. It tries its preferred models in order and skips any that don't fit.
4. **A model that is already loaded still has to leave the reserve.** If free graphics memory is already below the reserve before Buddy does anything, Buddy doesn't use a local model at all. It names what is loaded, says how much is free, and suggests unloading it or starting with `--baseline`. The rules-based Buddy needs no graphics memory, so it always works.
5. **Say what was found.** Start-up prints one plain line with the card, how much is free and what Buddy decided, for example "24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. Buddy needs 3 GB free for Tabletop Simulator and Windows, so it won't use a local model."
6. **Back off while playing.** Buddy watches two things during a game: how long the table takes to answer, and free graphics memory. If two calls in a row take over 3 seconds, or free graphics memory drops under 0.5 GB, Buddy pauses itself, says why, and waits for the player to type `resume`. It never keeps asking a model for moves while the game is struggling.
7. **An explicit choice still wins, with a warning.** Setting `TTS_BUDDY_MODEL` pins that model as before. Buddy prints the same findings and a clear warning if it doesn't fit, then does what it was told. The back-off in point 6 still applies.
8. **Per-game needs live with the game.** Each game adapter carries a small `resources` block: the graphics memory to keep free, and later the smallest model it has been tested with. Signal Run and Flamme Rouge both start with the default reserve.

## What this doesn't do yet

- It reads NVIDIA cards only. AMD and Intel cards fall back to the cautious rule.
- Windows doesn't report graphics memory per program on this kind of card, so Buddy can't say how much the game itself is using. That's why the reserve is a fixed amount per game for now.
- It doesn't choose between a small and a large model by how hard the game is. That comes with point 8's "smallest tested model".
- It doesn't look at processor load.

## Done means

- Unit tests for the measurements (with a fake `nvidia-smi`), the fit check, each start-up message and the pinned-model warning.
- Session tests for the back-off: slow table calls and low graphics memory each pause Buddy once, and `resume` carries on.
- Signal Run and Flamme Rouge start-up behave the same as today when there's plenty of memory free.
