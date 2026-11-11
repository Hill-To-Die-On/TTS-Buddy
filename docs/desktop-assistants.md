# Playing with a desktop assistant

Written 11 November 2026. This is a design, not yet built. It sets out how Buddy can hand its decisions to a desktop assistant on the player's own subscription, such as Claude or ChatGPT, instead of a local model.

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
1. What the player asked for on the command line.
2. A local model, if one fits in memory and is good enough for this game.
3. A desktop assistant, if one is connected or the player wants to connect one.
4. The rules-based Buddy, which always works.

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
