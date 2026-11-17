# Project Soul

> This file is the living identity of the project.

## Project Type

Local Windows AI companion for Tabletop Simulator.

## Vision

Let a player sit down with an AI that joins their Tabletop Simulator game as an opponent, a teammate or a games master, depending on the game. Buddy follows the rules, takes its own turns and plays with the information available to its seat. It understands the game well enough to teach a new player, through step-by-step lessons or a guided first round or match. Start with one two-player game in the host's existing Tabletop Simulator session. Then grow towards joining existing Workshop games, competitive, cooperative and campaign, through game-specific adapters. Flamme Rouge on its existing Workshop table is the first test.

## Principles

- Keep the Tabletop Simulator controller separate from the game rules and the AI player.
- Use deterministic rules and game state to check every model-proposed move.
- Give each player only the information their seat can see.
- Keep a human in control of starting, pausing and taking over a session.
- Teach from the same rules Buddy plays by, so a lesson can never disagree with the game.
- Fit the player to the PC and the game: read what the hardware can spare, keep the game and Windows running smoothly, and use a stronger player (a larger local model or a desktop assistant) when the game needs one.
- Learn the mod, not only the game. When Buddy learns a Workshop game, it also studies the mod's scripts and interface: every control and what it does, the order a group uses them in, who may press what, what players tidy by hand, and the oddities. It plays through the mod's own controls in that order, and only does a thing itself where the mod has nothing or gets the rules wrong.

## Key Decisions

- Start with the existing local TTS session. Test ChatGPT desktop control and a direct scripting bridge.
- The Git repository uses `main` as its default branch and also has a `dev` branch.
- The proposed MVP scope and milestone gates live in the canonical roadmap.
- 2026-11-10: Buddy should eventually join any Workshop game rather than only tables built for it. Flamme Rouge is built against its existing Workshop table, not an original one.
- 2026-11-11: After Horrified, Imperial Assault: Buddy plays the Imperial side and runs the campaign as games master.
- 2026-11-11: Buddy keeps a memory per game (rules, table profile, lessons, learnings) so each load starts from what it knew before. Rules it generates for itself are trusted only as far as they have been tested and played.
- 2026-11-17: The User decided that studying a mod's scripting is a default part of learning a game. Buddy's learning chain gains a mod-script study, alongside the survey and the rule sheet. It produces a feature map (use, wrap or own), the mod's play flow, step by step, with its oddities, and a checklist the table agent is tested against. Like other learned parts, it is stored in game memory as drafted and trusted only as it is checked and played. This came after Imperial Assault live runs where Buddy rebuilt what the mod already did and missed its order of play.

## Maintained Pages

- [Product facts](domain/product-facts.md)
- [Contradictions](operations/contradictions.md)
- [MVP plan and roadmap](roadmap/improvement-plan.md)
