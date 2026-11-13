# Several people and Buddies at one table: protocol version 2

Written 11 November 2026. This is the contract between Buddy's Node side and its table agent when a game has more than one seat that Buddy might play. Horrified is the first game to use it. Signal Run and Flamme Rouge stay on version 1 for now and must keep working.

## Seats

A table has an ordered list of seats, one per player colour the game uses. Each seat is controlled by a **person**, a **Buddy** or **nobody** (empty). A Buddy seat has its own player (rules-based, local model or desktop assistant), and two Buddy seats can use different players.

The person sitting at the computer chooses the seats before the game starts:
- **On the table**, the agent shows each seat colour with a button that cycles person, Buddy and empty. People take their seat with TTS's normal colour change.
- **In the Buddy window**, `seats` shows the current choice and `seat <colour> <person|buddy|empty>` changes it.
- **At start-up**, `--seats Red=person,Blue=buddy,...` sets them.

Once the game has started, seats are fixed until the end, except that `takeover <colour>` hands a Buddy seat to the person at the computer and `release <colour>` hands it back, as in Signal Run.

## Requests

As in version 1, Node calls `TTSBuddy.handle(requestJson)` and every request carries `protocol: 2`, a `callId` and an `op`.

| `op` | Fields | Response |
| --- | --- | --- |
| `hello` | | `agent`, `game`, `protocols` (for example `[1, 2]`), `table` with `matched` and `problems` |
| `seats` | `assign` (optional): `{colour: "person" \| "buddy" \| "empty"}` | the seat list. Only allowed before the game starts. |
| `public` | | the public view (below), the same for everyone |
| `view` | `seat` | the public view plus that seat's private information and its legal actions |
| `act` | `requestId`, `seat`, `matchId`, `revision`, `actionId` | `result`, `reason`, `revision`, as in version 1 |
| `control` | `requestId`, `command`, `seat` (where it applies) | as in version 1. Commands: `start`, `pause`, `resume`, `takeover`, `release`, plus any game signals such as `done` (a person's turn is over). |

Every agent also answers `chat`, in protocol 1 and 2, for Buddy in the table chat ([table chat](table-chat.md)).

`act` is rejected unless the seat is a Buddy seat, the game is running, the match and revision match, and the action is among that seat's current legal actions.

## Views

**Public view**, for anyone:
- `game`, `matchId`, `revision`, `phase`, `status`, `busy`, `round` and `note`;
- `seats`: a list of `{colour, controller, hero, team}`;
- `turn`: whose turn it is and which part of it (for example `{seat: "Red", step: "hero", actionsLeft: 3}`);
- `waitingFor`: a list of `{seat, kind}` for every seat that has a decision to make now. Several seats can be waiting at once, for example when anyone may play a Perk;
- the game's public state, in a game-specific `state` object;
- `announcements`, `winner` and `result`.

**Seat view**: the public view plus:
- `you`: that seat's private information (empty in Horrified, where everything is public);
- `legalActions`: that seat's actions right now, each with an `id`, a `type` and game-specific fields;
- `decision`: when the seat is asked something particular, `{kind, prompt, options}`, with the options as legal actions.

A Buddy seat's player only ever gets its own seat view. Two Buddies on the same team see each other's private information only if the rules allow players to share it. In Horrified they may, because everything is public.

## Asking another player

Some moves affect another player. In Horrified, guiding a Villager is fine, but taking another Hero's items, or moving another Hero with a Perk, needs that player to agree. Such an action is marked `needsConsentFrom: <colour>`. When a Buddy chooses it:
- if the other seat is a Buddy, its player is asked and answers yes or no;
- if it's a person, the table shows the request with yes and no buttons, and `yes <colour>` or `no <colour>` works in the Buddy window.

Nothing happens until the answer comes. A no is reported, and Buddy chooses again.

## How Node runs several Buddies

One Buddy process serves every Buddy seat at the table.
1. It polls `public` about once a second.
2. For each Buddy seat in `waitingFor`, it asks that seat's player, using only that seat's `view`.
3. It sends the `act`, one at a time.

The safety rules from version 1 apply to each seat: a stale decision is dropped, an unclear reply is re-sent with the same `requestId`, and a pause stops every seat. Buddy prints which seat each line is about, for example "Blue (Buddy, the Mayor) guides a Villager to the Barn." When a person's turn is waiting, Buddy says whose turn it is and what signal it needs from them.

## Changes made while building it

The first table agent (for Horrified) needed these, and they are now part of version 2:
- **`hello` answers any protocol version,** so a version 1 client can learn that the agent speaks version 2. Every other request needs `protocol: 2`.
- **`act` has a third result, `waiting`,** for an action that needs another seat's yes. The action happens, or is dropped, when the answer comes.
- **Game options go with `control start`.** For Horrified that's `monsters` (which Monsters, and so how hard). `--monsters dracula,creature` sets it at start-up.
- **A `pass` action.** When anyone may act at any time (a Perk in Horrified), each Buddy seat that could act is offered `pass`. A pass holds until the next round.
- **Consent from several seats is asked one after another,** when one action affects several other players.
- **Extra commands:** `done` (a person's turn is over), `yes` and `no` (an answer to a consent request), `answer` (a person's choice during a game step), and `learn` (tell the agent something it can't read for itself, such as an item's strength).
- **Choices during the game's own steps** are asked of the seat they concern. In Horrified only two are asked so far: whether a Hero who is hit blocks, and which Hero a Monster attacks when several share its space. Other ties take the first option for now.

## Working with a scripted mod

Horrified's mod does some of the work itself, and the agent must fit around it:
- Unpacking a set turns everyone into a spectator, so seats are chosen after unpacking.
- The mod's "Start Game" deals Perks into people's hand zones, which the agent would have to read to know them, and lays out items in its own time. So the Horrified agent does setup itself from its rules: it takes each item from the bag by GUID, deals every seat's Perk face up by its badge, and hides the mod's Start Game button while it runs.
- The agent rolls in its rules logic and turns the mod's dice to show the result, so a roll never has to wait for dice to settle.

## Done means

- Version 2 tested end to end with a fake agent: three Buddy seats and one person seat, a full simulated game, consent asked of a Buddy and of a person, a stale decision dropped.
- Signal Run and Flamme Rouge unchanged on version 1, with their tests passing.
- A live Horrified game with at least one person and two Buddies.
