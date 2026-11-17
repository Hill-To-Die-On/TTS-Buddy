# The settings page

Written 17 November 2026. A small page in your browser for Buddy's settings: who plays Buddy's moves, each game's start-up defaults and memory, the benchmarks and tuners, and what a running Buddy is doing. It runs on this PC only and needs no game.

## Opening it

- Double-click `buddy-ui.cmd`. It opens the page in your default browser.
- Or run `start-buddy.cmd --ui`, then open the address it prints.

The window prints the page's address once, for example `http://127.0.0.1:39996/?token=...`. Keep that window open while you use the page; type `stop` or close the window to close it. Each start makes a new address.

Buddy itself still starts with `start-buddy.cmd` as before, and the page can stay open beside it.

## What it offers

**Models.**
- Live readings: the graphics card's free memory, the processor, system memory, and Buddy's one-line verdict on what it could load. Read again with the button.
- The local models each provider has, and which are loaded. Buddy asks Ollama (`/api/tags`, `/api/ps`), LM Studio (`/api/v1/models`) and Unsloth Studio (`/api/inference/loaded-models` only, so Unsloth lists its loaded models and never scans its model folder).
- Who plays Buddy's moves. The first choice is one of: Buddy's usual order (the default), the rules-based player, one local model (provider and model), any local model that fits, or a desktop assistant. Then an ordered list of fallbacks from: any local model that fits, a desktop assistant, the rules-based player. Buddy always ends with the rules-based player, which always works.
- "When another app's model fills the graphics card, move to a desktop assistant". On by default (The User's rule of 12 November 2026). Off, Buddy skips the start-up wait for an assistant and pauses mid-game instead of handing over.
- "Buddy may unload another app's model to make room". The same `mayUnloadModels` setting the start-up question's `always` answer saves.

**Games.** For each game Buddy knows:
- Start-up defaults, written the way the flags take them: seats (`Red=person,Blue=buddy`) for Horrified and Imperial Assault, the Monsters and the guided game for Horrified, the heroes (`Blue=fenn,Red=gaarkhan`) and the play group to carry on for Imperial Assault, and the table chat (auto, on, quiet, off) and taunts for Flamme Rouge, Horrified and Imperial Assault. Signal Run has none.
- The rules-based player's settings for Flamme Rouge and Horrified: view, edit within bounds, or reset to the built-in ones. Flamme Rouge's bounds are the range its tuner searches (run-in 0 to 80 squares, holding back from 3 to 8 for the Rouleur and 3 to 10 for the Sprinteur); Horrified's are the range its settings check allows (0 to 1000, distance 0.05 to 1). Settings edited by hand are kept at trust level drafted and Buddy says so at start-up.
- Imperial Assault's play groups: list, open (only what the Rebels may know: never the agenda hand or deck, the side mission deck, the item decks or the random state) and forget.
- Reset learnings and forget the game. Both say what they remove and need the game's name typed to confirm, as the `--reset-learnings` and `--forget-game` flags need a typed yes.

**Training.** The existing tools in `test/bench/`, one job at a time, as a child process with at most 4 workers:
- Flamme Rouge: the benchmark (the rules-based Buddy, always the biggest card, random play or a local model, against the rules-based Buddy) and the tuner.
- Horrified: the benchmark and the tuner.
- Imperial Assault: the benchmark and the whole-campaign run.

The page shows each job's output as it runs, with a cancel button. Tuners always run as dry runs (`--dry-run`) and a model benchmark with `--no-memory`, so a job never changes Buddy's memory by itself. When a tuner finds better settings, the page offers to save them into game memory; when a model benchmark finishes, it offers to keep the model as a tested player. Each can be saved once. An LM Studio model run needs the model loaded already, and one whose server needs a key should be run from the command line with `--lmstudio-key`, because the page never puts a key on a command line.

**Status.** Read only: whether Buddy is running, whether it is looking for a table or attached to one, the game, the seats, the player and its recent console lines.

## How the settings are used

Everything is saved in `settings.json` in Buddy's folder (`%LOCALAPPDATA%\TTS Buddy\`, or the folder `TTS_BUDDY_HOME` names), beside game memory. Settings the page does not show are kept as they are.

```json
{
  "mayUnloadModels": false,
  "assistantWhenShort": true,
  "player": { "primary": "model", "model": { "provider": "LM Studio", "name": "qwen3-4b-instruct-2507" }, "fallbacks": ["assistant", "rules"] },
  "games": { "horrified": { "seats": "Red=person,Blue=buddy", "monsters": "dracula,creature", "chat": "quiet" } }
}
```

At start-up these are defaults, and a flag always wins:
- `--baseline`, `--assistant` or `TTS_BUDDY_MODEL` choose the player whatever the saved choice says. `--may-unload-models` and `TTS_BUDDY_MAY_UNLOAD=1` allow unloading whatever the box says.
- `--seats`, `--monsters`, `--heroes`, `--campaign`, `--guided`, `--chat` and `--no-taunts` win over that game's saved defaults. The saved defaults of one game are never used for another.
- A saved value that no longer parses is skipped with one line saying so, and Buddy starts as if it were not there.
- With a saved player order, Buddy tries each step in turn: the saved model alone (never a download in its place), any other local model that fits, a desktop assistant that is connected or connects within the usual wait (type `next` to skip the wait), the rules-based player. If none could be used and a local model was in the order, Buddy offers to make room, with permission, as in [resource awareness](resource-awareness.md#making-room), then uses the rules-based player. One plain line says what it chose and why. A game that needs an assistant still waits for one, whatever the order.

## Safety

The page follows the question page's rules ([desktop assistants](desktop-assistants.md)):
- It listens on 127.0.0.1 only, on port 39996 or a free port if that one is taken.
- Every request to its API needs the random token from the address, checked in constant time. The page itself needs it in the address.
- The Host must be `127.0.0.1` or `localhost` with this port, and a browser's Origin, when sent, must be this page, so a web page elsewhere can't reach it by a site name that points here.
- Changes are JSON only, so a plain form on another site cannot make one.
- Plain HTML, CSS and a little script served by Node's own modules, with a strict content security policy and nothing from a CDN.
- No secret is shown or stored: API keys stay in the environment, the page shows only whether `TTS_BUDDY_MODEL` or `TTS_BUDDY_MAY_UNLOAD` is set, and Buddy's status lines hide any `token=` value before they are written.

Buddy's status lives in `status.json` beside `settings.json`, written by the Buddy that `start-buddy.cmd` starts, a few times a second at most. It holds the state, game, seats, player and the last 80 console lines, redacted.

## What was checked

Automated tests (`test/settings-page.test.js`, `test/saved-settings.test.js`, `test/saved-settings-app.test.js`): the localhost binding, the token, Host and Origin checks, JSON-only changes, reading and writing settings, game defaults through the start-up parsers, editing and resetting tuned settings, the confirmations, play groups without secrets, the status file, job start, output, cancel and saving with fake jobs, and start-up using the saved settings below the flags.

By hand on 17 November 2026, against a throwaway Buddy folder: the page opened in a browser with the real graphics card and LM Studio's models listed, saved a player choice and an edited Flamme Rouge setting, opened a campaign, ran a short Flamme Rouge benchmark to the end and cancelled a running tuner (its process ended). Not yet checked: the page beside a live Buddy on a table.
