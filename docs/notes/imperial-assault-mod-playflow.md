# Imperial Assault 3D: the order of play, step by step, and where Buddy departs from it

Written 17 November 2026. A read-only study of the cached save `1595192931.json` (saved 8 November 2026): the global `LuaScript` and `XmlUI`, every object's script and XML (bags included), and the save's 14 notebook tabs. It follows on from `imperial-assault-mod-features.md` (the function-by-function audit, called "the audit" below), which this note does not repeat. Nothing was run in Tabletop Simulator. Buddy's side was read from `tts/imperial-assault/agent/` in the worktree `X:\Claude\Worktrees\TTS Buddy\ia-agent-557d90` (branch `claude/ia-agent-557d90`, head `7e4907b`, with uncommitted edits to `agent.lua`, `modmap.lua` and `play.lua` at the time of reading). The mod's code is described in our own words; names, GUIDs and coordinates are the mod's.

Colours: **Black** is the Imperial player and games master (Buddy). **Rebels** are Red, Blue, Green and Purple (the only four the mod tints and files correctly). **Host** is whoever loaded the save (and runs Buddy's agent). "Anyone" means the control checks no colour.

## Headline findings

1. **Done1 is the hinge between setup and play, and Buddy never presses it.** It shuffles the Supply, Tier 1 to 3 Item and Grey Side Mission decks, prints the tidy-up prompt (remove unused hero sheets, Imperial class decks, agenda sets and side mission cards) and the dice tray reminder, and destroys the menu. Buddy moves the help menu aside instead and starts the mission with the decks in bag order and the menu still on the table.
2. **The expansion Done and the help menu's Done sit in the same spot.** Done (500 by 50 at the menu's local 1.2, 1) is replaced in the same click by six stacked Done1 buttons at the same place. A double click on Done runs Done1 at once: the help menu vanishes before any help step is read.
3. **Clear Map is meant for the end of a mission; Buddy runs it at the start of the next.** Between missions the old map, the Imperial figures and the wounded hero sheets stay out, and the Rebel upgrade deal (which lands at x 5 to 25, z 12 to 26) falls onto the old map.
4. **The mod expects people to move cards; Buddy moves none of the campaign's cards.** Rewards, bought items, class cards, supply cards from crates, agenda draws, the story card's journey from Current Mission to Completed Missions and the campaign log are all record-only in Buddy. The table never shows what the record holds.
5. **Clear Map does not put cards back in their decks.** It turns used deployment cards and every Supply card face down and sets them loose on top of their deck spot. They keep their old card buttons (now underneath) and no Spawn button. The mod's own cure (notebook, "Button on cards") is to put the card back in its deck and draw it again.
6. **The mod's door and terminal pieces have their own end states.** A door opens by switching to its second state, "Open Door" (which plays a sound); a terminal at 0 health explodes and is destroyed. Buddy moves both to a row at z -52 instead.
7. **A Spawn button is on the card's face.** Deployment decks lie face down; a card dragged off them comes face down and its button is underneath, out of reach, until the card is flipped.

## Part A. Setting up the campaign

### A0. The table as loaded (host)
- **Who:** the host loads the save.
- **What the mod does on load:** Global's `onload` sets the trackers to round 1, threat 0, threat level 2, credits 0, XP 0, then the Dice Tower (`d3851d`) restores any saved values. It makes the mats, tray, tower, table, surface, lights, sound bundles, class bag and map bags non-interactable. The clock panel starts showing the real time, refreshed each second. The Menu (`78932d`) builds its expansion buttons and makes every expansion bag non-interactable.
- **What is on the table:** the Menu tile in the middle (x -2.15, z 2.5) with "Use Which Expansions?"; nine expansion bags (Core Set `b259c7` and the rest) at x about -41, out of reach; the four Rebel organisers (Red `639cc0` at x -25.8, Blue `336e97` 15.4, Green `84301a` -67.5, Purple `04a641` 56.8, all at z 59.8); the Imperial playmat `3a15c9` at (3.7, -73.1); the right-hand card board "Card Zone" `6d4adf` (x 74.2, z -0.9, roughly x 54 to 95); the dice tray `b7da53` (-65.0, 0.0) and tower; condition, power-token and dice bags in two rows at z -35.7 (Black's side) and z 35.7 (Rebel side); map piece bags at x 48 (door, terminals, crate, mission, faction and entrance tokens, damage and strain tokens).
- **Global panels (everyone sees and may drag them):** HP Bars (upper left, P1 to P9, all hidden), Imperial Bars (upper right, G1 to G16, hidden), Mission Stats (round, threat level, threat with minus and plus), Rebel XP and Rebel Credits, the clock with the Clear Map text. The dice panel `ClearDiceP` is hidden until a roll.
- **Seats:** hand zones Red (-22.6, 74.8), Blue (14.2, 75.3), Green (-68.1, 73.3), Purple (55.0, 76.7), Black (-28.5, -102.2, wide). Black alone has the fog-of-war zone `c64d1a` (35.4, -70.6, 46 by 45) as a hidden area.
- **Traps:** none yet, but any chat message of five characters or fewer goes through the tile parser (audit finding 4).

### A1. Expansions menu, then Done (anyone; Black in a Buddy game)
- **Control:** the eight `[X] <set>` buttons on the Menu (`Menu1Press` to `Menu8Press`, 1000 wide but **5 high**, a sliver) toggle each set; the Core Set has no button and is always in. **Done** (`Done`, 500 by 50) at the menu's local (1.2, 1).
- **What the mod does:** destroys the floating model `b0f1b4` (-22.9, 9.8, -20.8). Calls Global `Start`: every ticked bag is emptied with `takeObject` to a spot under the table (y -10), each object then handed to `Sort`; **every** expansion bag, ticked or not, is destroyed. `Sort` locks each object, sets its scale and rotation, slides it (smoothly) to its place, rewrites the description of hero sheets, agenda decks and class decks to the set's name, records heroes, classes, agendas and story decks on the Menu for the help highlights, then unlocks it. Leaving the bag fires `onObjectLeaveContainer`, which gives each hero sheet a grey button with the hero's name (`Spawn`) and a `Details` row.
- **Afterwards (Core only):**
  - hero sheets face up in a row at z 27, x -30, -17.5, -5, 7.5, 20, 32.5 (scale 4), each with its name button;
  - Imperial class decks face up at x -25, -20, -15, z -30;
  - the seven agenda sets face up at x -35 to -5 in steps of 5, z -6 (scale 2), in the middle of where the map will go;
  - Story Cards deck face up at (69.95, 2.30); Red side missions face up (69.99, -4.84); Green face up (69.95, -12.20); Grey face down (69.95, -19.70);
  - Imperial deployment deck face down (-71.25, -19.42), Mercenary (-66.50, -19.42), Companion (-61.76, -19.42), Rebel deployment (-70.09, 30.40), Supply (-70.13, 22.92), Rewards (-70.11, 16.57), Tier 1 Items (-65.10, 28.90), Tier 2 (-65.10, 22.90), Tier 3 (-65.10, 16.44), all face down; a "Discarded" label at (-73.5, 9.4) marks the discard spot;
  - the Menu turns into the "Friendly Help Menu".
- **Traps:**
  - Irreversible: the bags are gone; only reloading the save brings them back.
  - The cards fly up from under the table over a second or two: read positions only after about five seconds.
  - **Double-press:** Done1 appears where Done was (headline 2).
  - The agenda sets lie face up in the open: the Empire's choice is public while they lie there.

### A2. Help step 1: roles (everyone)
- **Control:** `Step 1` (`Help1Press`, 300 by **5**) on the help menu.
- **Mod:** adds a text label (a zero-size button) beside the step. Pressing again stacks another copy of the label. Nothing is seated or checked: the mod has no seating logic.
- **By hand:** one Imperial player (Black) and one to four Rebels take their colours.

### A3. Help step 2: heroes onto organisers, then each hero's name button (each Rebel, in their own colour)
- **Control:** `Step 2` highlights every hero sheet red for 20 seconds. Each Rebel **drags a hero sheet onto their organiser's centre snap** (Red's at (-26.0, 53.0); the others shifted by the mat's x), then presses the sheet's **name button** (`Spawn`, grey, 40 units per letter wide, 100 high, at the sheet's centre).
- **Mod:** `Spawn(sheet, colour, false)` refuses only White ("Please choose a color."). It:
  - spawns the hero's figure 5 units above the sheet, which drops onto it, tinted the seat's colour, described "Token", with a fog-of-war reveal of range 10;
  - rewrites the figure's script into a health bar, takes the first free hero row P1 to P4 and fills its name, health and strain;
  - takes the hero's class deck (all nine cards, starting weapon included, described "Starting Weapon") out of the Hero Class Decks bag `a4c010` and lays it face down beside the sheet at a fifth of its size; takes any hero token (Loku, Saska, Tress) out of `00e95b`;
  - clears the name button and adds Attack, Defense, Strength, Insight, Tech, "?" (help), "W" (wound), ">" (extra dice), Health with - and +, Strain with - and +;
  - **locks the sheet where it lies.**
- **Afterwards:** each organiser holds a locked hero sheet with its figure on top and its class deck beside it; P1 to P4 rows show in the HP Bars panel in the seat colours.
- **Traps:**
  - Order matters: drag first, press second. After Spawn the sheet is locked, and the figure and class deck were placed around it.
  - The colour of the presser decides the bar and tint. Black files the hero in the Imperial bars.
  - The sheet must lie flat (z rotation near 0 or 180) or the buttons can't be built.
  - The Health and Strain labels move the presser's camera to the figure (`HighLight`).
  - A lost button: put the sheet in a bag and take it out again (notebook, "Button on cards"); the script gives buttons only on leaving a container.
- **By hand:** take the starting class card out of the class deck onto the mat; keep the rest of the deck for buying later. The organiser's other snaps (Red's: a 3 by 4 block at x -34.4 to -41.8, z 50.4 to 66.7; a 3 by 2 block at x -29.6 to -22.4, z 61.3 to 66.6; a 2 by 4 block at x -17.4 and -13.8, z 50.3 to 66.7) are for the hero's cards.

### A4. Help step 3: the Imperial class (Black)
- **Control:** `Step 3` highlights the three class decks for 20 seconds. Black drags one deck to the Imperial playmat.
- **Mod:** nothing more. The class cards have **no names** (Military Might's nine cards are CardIDs 34400 to 34408); only the deck is named.
- **By hand:** take the class's starting card out face up; remove the other two decks (Done1 asks for this).

### A5. Help step 4: six agenda sets (Black)
- **Control:** `Step 4` highlights the seven agenda sets. Black chooses six.
- **Mod:** nothing more. Each set is a three-card deck; the cards have no names except a grey side mission card in five of them (Means of Production, Wanted, Impounded, Dark Obsession, Breaking Point).
- **By hand:** gather the six into one deck, shuffle, keep it hidden (Black's fog zone or hand zone); remove the seventh. The mod lays them out face up in the map area, so this must be done before a map loads.

### A6. Help step 5: the campaign (everyone)
- **Control:** `Step 5` highlights the story decks; the label points to the notebook.
- **Mod:** nothing. For a Core campaign the group uses the Core Story Cards deck (which also holds the mod's stand-in Tutorial and Aftermath cards, notebook "Tutorial").

### A7. Help step 6: the side mission deck (Rebels)
- **Control:** `Step 6` label only (no highlight).
- **Mod:** nothing. The Rebels build the deck by hand from the red (one per hero), green and grey side mission decks, as the Campaign Guide's setup says.
- **Where it belongs:** on the card board's "Side Mission Deck" spot (label at (70.1, 15.2)). The board's other labelled spots: Story Mission Deck (59.7, 15.2), Completed Missions (79.3, 15.2), Agenda Missions (59.5, 6.8), Available Missions (69.9, 6.8), Current Mission (79.5, 6.8).

### A8. The help menu's Done (`Done1`) and the tidy-up (anyone)
- **Control:** Done (`Done1`, 500 by 50, six copies stacked at the menu's local (1.2, 1)).
- **Mod:** shuffles every object described Supply Cards, Tier 1 Items, Tier 2 Items (or Tier 2 Item), Tier 3 Items or Grey Side Missions; prints two lines (magenta: the decks are shuffled and unused hero sheets, Imperial class cards, agenda cards and side mission cards may be removed; cyan: the dice tray may be moved but must stay locked); **destroys the Menu**.
- **Afterwards:** the centre of the table is clear of the menu. The decks above are shuffled.
- **Left for people:** delete (or box away) the unused hero sheets, the two unchosen class decks, the unchosen agenda set and the side mission cards not in the side deck. Until then, the unused hero sheets still carry live name buttons (a press spawns a stray hero into P1 to P4), and the agenda sets sit face up in the map area.
- **Traps:** irreversible (no way to rebuild the menu without a reload). Press it only after steps 1 to 6 and before the first mission: the mod's order is setup, Done1, then the story card.

## Part B. Starting a mission

### B1. The mission card and its map button (Rebels or Black; anyone may press)
- **Control:** search the face-up Story Cards deck (or the side mission deck for a side mission) and drag the mission's card out; press the grey button with the mission's name on it (`LoadMap`, 40 per letter by 100, at the card's centre). Notebook "Mission Setup": take the story card out of its deck, and if it shows a button, its press sets the mission up.
- **Mod, for a 3D map such as Aftermath:** `getFromBag` takes the model of that name out of its map bag (Core: `60e8b6`) to its fixed place (Aftermath: (-1.50, 1.37, 5.50), turned 270, scale 1.4), clones it to (120, 50, 0) and puts the clone back into the bag 60 frames later. `update_surface` swaps the table cloth (`4ee1f2`, Aftermath: Forest) and reloads it; Hoth maps start the snow effect. Chat: "Mission: Aftermath loaded" (green). The model's own script locks it and, **500 frames later (about eight seconds)**, lets go of every child named Crate, Terminal or Door: they become loose objects described "Current Map". The Rebel entrance token stays attached.
- **Afterwards:** the map and its tiles locked in the middle; terminals with a 4-health floating bar; crates; the door. Place the card on the "Current Mission" spot.
- **Traps:**
  - The card keeps its button: a second press lays a second copy of the map.
  - Anything read before the eight seconds pass misses the markers.
  - A card put on the table by any means other than leaving a container has no button.
  - A face-down card's button is underneath it.
  - The Gray Cap Cantina has no map entry (no button).
  - Of the 3D Core maps, none spawns a fog-of-war zone, although the notebook ("Fog of War") speaks of slowly revealed maps: that applies to three flat maps only. Hero figures carry the reveal anyway.

### B2. Heroes onto the map (each Rebel)
- **By hand:** drag each hero figure from its sheet to the mission's starting squares. Nothing is scripted; figures are not locked.

### B3. Deployment cards and the Spawn button (Black)
- **Control:** search the face-down Imperial deployment deck (-71.25, -19.42) for each group the mission deploys; drag the card out, flip it face up, lay it on Black's side (the Imperial playmat is the natural place; the mod sets no spot); press its name button (`Spawn`) **as Black**.
- **Mod:** spawns every figure of the group beside the card (1.5 apart, 5 units up, dropping), red-tinted if Elite, described "Current Map" (so Clear Map takes them), with a floating health bar. Fills the first free G row (G1 to G16) with the group's name, a bar per figure (up to three) and a selector; a sound plays; some units get coloured lights. The card's name button is replaced by Attack, V (extra dice) and Defense along its lower edge, plus Health - and + for a one-figure group. A second card of the same name gets teal or grey bases. Each figure of a larger group gets a numbered base button that cycles its base colour.
- **Afterwards:** Black moves the figures to the deployment points.
- **Traps:**
  - Spawn as Rebel colour files an Imperial group in P5 to P9: the colour, not the card, decides the side (the notebook's "Color Matters" says otherwise; the check is commented out).
  - Always the whole group; a mission that deploys part of one leaves extra figures to delete.
  - Two cards of one name share one data row (audit A10): draw and spawn one at a time.
  - Reserved groups and reinforcements are Black's to time; the mod has no reinforcement function, but a defeated group's card gets its Spawn button back (B4.6), which is how a group is redeployed.

### B4. Activation tokens, threat and round (Black)
- The bar rows show each group's activation icon at "Start Turn".
- **Threat level:** click the threat level number in Mission Stats (`ThreatLevelAdd`, Black only): 2 up to 6, then back to 2 with no warning. Chat "Threat Level is now N".
- **Starting threat:** the minus and plus images (`ThreatSub`, `ThreatAdd`, Black only), one point per click, a chat line each, kept within 0 to 20.
- **Round:** shows 1 (Clear Map and a fresh load both leave it at 1).
- **Options (anyone, chat):** `timer off`, `timer on`, `timer N` (seconds, three digits at most); `sounds off`/`sounds on`; `clips off`/`clips on`.

## Part C. A round

### C1. Activating (the acting seat)
- **Control:** click the group's or hero's activation icon in the bars (`toggleAT`): it turns to "Turn Exhausted" and each figure's script records it. Right-click on a hero's icon adds or removes the second activation token (`P#_AT2`, notebook "Second Activation Token").
- **Mod:** every toggle (either way) restarts the turn timer in the clock panel: 240 seconds by default, a sound at 30 seconds left, then back to the clock (notebook "Timer").
- **No per-figure activation buttons and no physical activation tokens** are scripted (`SpawnActivation` is never called).
- **Traps:** for a group, only the first `selector` figures are told of the toggle (the selector usually reads 1).

### C2. Attacking (attacker's seat, then defender's seat)
1. The attacker presses **Attack**: on the hero sheet (`Hero1Pressed`), on the deployment card (`Attack`), or the sword icon in the bar (`UIButton` `_ATK`).
2. The defender presses **Defense** on their sheet or card, or the shield icon (`_DEF`).
- **Mod:** before rolling it casts over the card or sheet: physical dice lying there replace that side of the stored pool for good (notebook "Mission Setup": drag new dice onto the sheet to change its weapon dice). A Focused figure adds a green die and loses Focused; a Bleeding one takes 1 strain (1 damage if it has no strain left); a Stunned figure's Attack is refused ("Discard Stun first"). It prints a debug line ("Villain" or "Hero") and "X is rolling attack dice", spawns locked dice beside the tray, and half a second later unlocks and rolls them. Once all are still, it adds up the faces: chat lines, labels on the tray (Range, Attack, Surge, Block, Evade), and the dice panel in the screen's centre (attacker and defender, Damage minus Block, Surge minus Evade, a dodge shown as X with a sound).
3. **Read the panel:** damage and surge totals. Power tokens and "Add Extra Dice?" are in the panel; the extra-die images roll one more die; clicking a die image removes it from the count.
4. **Clean up:** "Clean Up" on the tray or "Clear Dice" in the panel (`ClearDice`), or press Attack or Defense twice more ("There are still dice in the tray. Press again to Clear").
- **Traps:** one global roll at a time; the second side's button refuses until the tray is cleared. The colour passed from the bar icons is always "Blue". A stray die left on a card changes its pool silently. Surge abilities and printed accuracy are not counted.

### C3. Damage, strain and conditions (whoever applies them; usually the defender's seat or Black as GM)
- **Damage:** click the figure's bar in the global panel (`_totalhp`, 1 damage per click, chat "X's health has decreased to N"), or the card's Health -; clicking the row's name first switches clicks to healing (name turns yellow).
- **Strain:** the sheet's Strain - and +, or the strain bar in the panel.
- **The figure's own bar:** clicking its number opens an edit panel (Below Zero, Above Max, base buttons, bar buttons, height, rotation, maximum health and strain, increment).
- **Conditions (notebook "Conditions"):** drop a condition token from its bag (rows at z ±35.7: Hidden, Focused, Bleeding, Stunned, Weakened; Bounty; power tokens) onto the figure, which destroys the token and lights the icon above the figure and in the bar; or the green plus in the bar row, which shows every icon to pick from. Click an icon (above the figure or in the bar) to discard it.
- **Rule effects** happen only inside the mod's own rolls (C2).

### C4. Wounding a hero (automatic, or the W button)
- **At 0 health** (with endurance above 0) the figure calls `TokenWounded`: broadcast "X has been wounded!" (red), a sound, the W icon, and `Hero_Flip`: the sheet turns over (its buttons rebuilt for the wounded side), the figure's health back to full, endurance maximum down 1, strain trimmed.
- **By hand:** "W" on the sheet toggles wounded and unwounded; right-click on the bar's W icon unwounds (notebook "Unwounding"; a left click does nothing).
- **Withdrawn:** a wounded hero brought to 0 through the card or bar controls is announced withdrawn, the name turns red and both activation icons show used. The figure stays where it is.
- **Live check needed:** `TokenWounded` sets the W icon, then `Hero_Flip` toggles it again; whether the icon ends up shown depends on whether a UI write is readable in the same frame.

### C5. Defeating a figure
- An Imperial or Rebel deployment figure at 0: a droid, tank or hyphenated name explodes (Explosions bag `6b79f0`, a sound); others play a sound. The figure slides beside its card. When every figure of the group is at 0: all its figures are destroyed, its bar row hides and the card gets its Spawn button back (for redeploying).
- **Trap:** a bar row reused after a group of three can keep old texts, and then a single figure at 0 may not clear its row.

### C6. Doors, terminals, crates
- **Door:** right-click it and choose state 2, "Open Door" (or step its states while hovering). The open door is a different object with a new GUID and plays a sound on load. Picking a door up also plays one.
- **Terminal:** has a 4-health bar (`showBarButtons`, so + and - show on it). At 0 it explodes and is destroyed.
- **Crate:** a plain model; a Rebel who claims it removes it and draws a Supply card from (-70.13, 22.92).
- **Extra pieces:** pull them from the infinite bags at x 48 (notebook "LOTA").

### C7. Status phase (Black)
- **Control:** click the round number (`EndofRound`, Black only). It readies every activation icon (`flipATs`), prints "End of Round N", adds the threat level to the threat, moves the round on, plays a sound and prints "Threat is now N". At round 20 it resets the round to 1 and the threat to 0.
- **Traps:** cannot be undone from the panel: there is no round-down control and threat comes back only by minus clicks. It sets the timer counter to 300 but does not stop a running turn timer. Deploying and reinforcing at this point are Black's by hand.

## Part D. Ending a mission

### D1. Clear Map (anyone: the "Clear Map" text in the clock panel, or the chat message `ClearMap`)
- **No colour check and no confirmation.** A stray click wipes the mission.
- **What it does:**
  - destroys every object described "Current Map": the map model and tiles, its doors, terminals and crates, every Imperial and Rebel deployment figure;
  - puts objects described "GM Only Objects" back into `0cd670` and "Raid 1" into `41c39e`;
  - hides P5 to P9 and G1 to G16; sets the round to 1 and threat to 0 (threat level kept; chat "Threat is now 0"); a sound; stops the snow;
  - for each hero figure: unwounds the sheet if wounded (sheet turned back, W off, name white), restores health and clears strain and conditions, readies it, moves it onto the centre of its sheet;
  - turns every Imperial, Companion, Mercenary and Rebel deployment card and every Supply card face down and sets it **loose on its deck's spot** (not into the deck);
  - puts the plain table cloth back.
- **Not touched:** the story card (still with its map button), reward, item and class cards, the hero bars' rows P1 to P4, credits and XP.
- **Left for people (notebook "Cleanup" says the cards are put away; in the script they lie loose):** put the loose deployment and supply cards back into their decks (and shuffle the supply deck); move the story card to "Completed Missions" (79.3, 15.2).
- **Traps:** stops partway if any object described exactly "Token" lacks a figure script.

### D2. Rewards, the campaign log, credits and XP (Rebels and Black)
- **Rewards:** by hand from the Rewards deck (-70.11, 16.57), face down, by name: to the hero's organiser or the Imperial playmat.
- **Credits:** Rebel Credits panel, any colour **but Black**: the number adds 25, the word subtracts 25 (notebook "Notes").
- **XP:** one party-wide number: the number adds 1, the words "Rebel XP" subtract 1; not Black. No Imperial XP or influence tracker exists.
- **Campaign log:** take the Core Campaign Log out of the Campaign Logs bag `ac4168` (five logs share GUID `eda22b`: take it by name). It is a MrStump character sheet: 35 checkboxes and 37 text boxes, all typed or ticked by hand, saved in the log's own script state. Nothing fills it automatically. By position: ten rows of three checkboxes with nine single-line text rows beside them on the left half, four tall 12-line boxes and two pairs of six lines on the right half, and a few short fields along the bottom. The printed labels need one live look (the image is not in the local cache).

## Part E. Between missions

### E1. Rebel upgrades: class cards and items (Rebels)
- **Class cards:** by hand from the hero's class deck beside the sheet onto the organiser, paying XP from the party counter.
- **Items (notebook "Rebel Upgrade Stage"):** press the Rebel Upgrade Tier button for the stage (`577bff` at (-61.4, 29.6), `1c1e44` at (-61.3, 22.9), `720f63` at (-61.2, 15.7), each one big button, `buttonPress`, anyone). It finds the deck described "Tier N Items" whose x starts "-65", shuffles it and deals half its cards (rounded up, fixed at the first press and saved) face up in a row at x 25, 21, 17 and on, z 26.2 (Tier 1), 19 (Tier 2) or 12 (Tier 3). A sound plays; broadcast "Click again to Retract cards after selection". The Rebels buy by moving cards to their organisers and lowering credits. **Second press:** every "Tier N Item" card inside x -46 to 46, z -31 to 31 goes back into the deck.
- **Traps:** bought cards still in the middle go back on the second press; a double press deals and retracts at once (the 0.5-second lockout sets the same flag it clears); if the tier deck is moved off x -65 the button fails; the dealt row lands on any map still out (headline 3). The Tier 2 and 3 scripts label their button "Big Red Button" (a leftover), hidden inside the model.

### E2. Imperial upgrades (Black)
- By hand: Imperial class cards from the chosen class deck (unnamed cards, by image), agenda cards drawn from the hidden agenda deck into Black's hand zone (-28.5, -102.2); an agenda side mission card goes to "Agenda Missions" (59.5, 6.8) when played. Nothing scripted, no XP or influence tracker.

### E3. Choosing the next mission (everyone)
- By hand on the card board: available side missions and the next story mission on "Available Missions" (69.9, 6.8); the chosen one to "Current Mission". Then B1 again.

### E4. The second mission's start
- As B1 to B4. The deployment cards needed may be the loose ones Clear Map left on the deck spot: put them back in the deck and draw again so they get a fresh Spawn button and `Details` row (notebook "Button on cards"). Set the new threat level; check round 1 and threat 0.

## What people normally do or decide by hand

Buddy must do these itself or ask:
1. Seat roles (no scripted seating).
2. Drag each hero sheet to its organiser before pressing its name button.
3. Take the starting class card out of each hero's deck; the Imperial starting class card likewise.
4. Choose and hide the six agenda sets as one shuffled deck; remove the seventh.
5. Build the side mission deck and lay it on "Side Mission Deck".
6. Press Done1 at the end of setup; delete the unused hero sheets, class decks, agenda set and side mission cards (Done1's own prompt).
7. Find and lay the story card on "Current Mission"; press its map button once.
8. Move hero figures to the start; draw, flip and spawn deployment cards one at a time as Black; move the figures; delete figures the mission doesn't deploy.
9. Set the threat level and starting threat.
10. Decide on the turn timer, sounds and clips.
11. Open doors (state 2), remove claimed crates, deal Supply cards.
12. Apply damage, strain and conditions; spot withdrawn heroes.
13. Run the status phase: deploy and reinforce, then the round click.
14. Press Clear Map after the mission; put loose cards back in their decks; move the story card to "Completed Missions".
15. Deal rewards; fill the campaign log; set credits and XP.
16. Run the Rebel upgrade deal and retract; move bought items and class cards to organisers.
17. Imperial class cards and agenda draws.
18. Choose the next mission and lay out the available ones.

## Checklist for Buddy's table agent

Each line: after step N, the table has X; the mod has done Y; Buddy must have pressed (or called) Z.

1. **After A1:** no expansion bags; `b0f1b4` gone; the Core decks at the A1 coordinates; six hero sheets each with one `Spawn` button; the Menu shows "Friendly Help Menu", Step 1 to 6 and a Done that runs `Done1`. Buddy pressed (with consent, or alone at an all-Buddy table) each ticked `MenuNPress`, then `Done` exactly once, then waited about five seconds before reading.
2. **After A3:** each seated Rebel's organiser has a locked hero sheet on its centre snap, without a `Spawn` button and with the dice buttons; the hero figure (described "Token", seat tint) on it; its class deck beside it; a P row in the seat colour. Buddy dragged its own seats' sheets first, then called `Spawn(sheet, seat colour, false)`; it never pressed a person's sheet.
3. **After A4 and A5:** one Imperial class deck on the Imperial playmat; the six agenda sets as one face-down shuffled deck in Black's fog zone or hand zone; nothing about the choice in public chat. Buddy moved them; the mod did nothing.
4. **After A7:** the side mission deck face down on "Side Mission Deck" (about (70.1, 15.2)).
5. **After A8:** the Menu gone; the Supply, Tier and Grey decks shuffled; the two Done1 lines in chat; the unused hero sheets, class decks, agenda set and side mission cards removed (after a yes) or put away face down out of the map area. Buddy called `menu.call('Done1')`.
6. **After B1:** one map model described "Current Map"; the table cloth swapped; "Mission: <name> loaded" in chat; after about eight seconds its terminals, crates and door are loose and described "Current Map"; the story card on "Current Mission". Buddy called `LoadMap(card, 'Black')` once, checked no copy was already out, and waited for the markers.
7. **After B3:** each deployed group's card face up on Black's side without a `Spawn` button, with Attack, V and Defense; its figures (and only the deployed ones) on their squares; one G row per group. Buddy called `Spawn(card, 'Black', false)` per card, one at a time, after the previous card's tokens reported.
8. **After B4:** Mission Stats shows the mission's threat level, starting threat and round 1; the timer and sounds as The User prefers. Buddy used `setThreatLevel`, `setThreat`, `setRound` (and, if asked, the mod's `timer off`).
9. **After each activation (C1):** that group's or hero's icon shows "Turn Exhausted". Buddy toggled only icons that differ from its state.
10. **After each attack (C2):** either the mod's tray shows the roll Buddy used and was cleaned up (`ClearDice`), or nothing is left on the tray. No die lies on any card.
11. **After damage, conditions and wounds (C3, C4):** each figure's bar and the global row agree with Buddy's numbers; a newly wounded hero's sheet is turned over; condition icons match.
12. **After a defeat (C5):** the figure is gone or beside its card at 0; a wiped group's row is hidden and its card has its `Spawn` button again.
13. **After a door opens or a terminal falls (C6):** the door shows its "Open Door" state; the terminal is gone (exploded); a claimed crate removed and a Supply card dealt to the hero when the rules give one.
14. **After each status phase (C7):** every activation icon at "Start Turn"; threat and round as Buddy's state. Buddy called `flipATs()` and the setters (not `EndofRound`).
15. **After D1:** no "Current Map" objects; G rows and P5 to P9 hidden; heroes unwounded on their sheets; deployment and supply cards back **inside** their decks; the story card on "Completed Missions". Buddy called `clearmap()` right after recording the result, then put the loose cards into their decks.
16. **After D2:** rewards on their owners' mats or the Imperial playmat; Rebel Credits and XP show the record; the Core Campaign Log out of its bag and filled for the fields mapped so far.
17. **After E1:** each hero's bought class cards and items on its organiser; the tier deck holds the rest; no tier card left in the middle. Buddy pressed the tier button once to deal and once to retract, with the bought cards moved out of x ±46, z ±31 first.
18. **After E2:** Imperial class cards face up on the Imperial playmat; agenda cards drawn into Black's hand zone, unseen by the Rebels.
19. **After E3 and E4:** the next mission's card on "Current Mission" and its map out (checklist 6); its deployment cards drawn fresh from the deck (checklist 7).

## Where Buddy departs from the mod's flow, and the fix

Read against the worktree's `setup.lua`, `setup-flow.lua`, `agent.lua`, `play.lua`, `modfigures.lua`, `modmap.lua`, `table.lua` and `stage.lua`.

| # | Mod's flow | What Buddy does now | Fix |
|---|---|---|---|
| 1 | Done1 ends setup: shuffles Supply, Tier and Grey decks, prompts the tidy-up, removes the menu (A8). | Never calls it. `S.moveMenu` slides the menu to (62, 32) and it stays for the whole campaign; `S.steps` has no Done1 step, so `A.start` lets the mission begin with unshuffled decks (`setup-flow.lua` `S.steps`, `S.tick`). | Add a `done1` step after `side` and before `clear`: `menu.call('Done1')`, then read the menu gone. Refuse `start` while the menu is out. Drop the menu move. |
| 2 | Done1 asks for unused hero sheets, class decks, agenda set and side mission cards to be removed. | `S.clearAreas` piles the ones in its areas face up at (48, 40): unused hero sheets keep live `Spawn` buttons, the unchosen agenda set lies face up (which tells the Rebels what was chosen), and the unchosen Imperial class decks at z -30 are outside the areas and left. | After Done1, ask the host once, then destroy them; without a yes, turn them face down and put them in the fog zone `c64d1a`. Clear the Spawn buttons of any hero sheet kept. |
| 3 | The side mission deck belongs on "Side Mission Deck" (70.1, 15.2). | `S.buildSideDeck` deals it to (62.5, -12.2), beside the decks it came from. | Use the board spot (confirm its outline live). |
| 4 | The story card goes on "Current Mission" (79.5, 6.8); after the mission to "Completed Missions" (79.3, 15.2). | `S.placeStory` and `findCard` lay it at (62.5, -4.8) face up, with its map button live, and never move it on; the next mission's card lands on the same spot, so two live map buttons stack (`agent.lua` `beginMission`, `modmap.lua` `findCard`). | Lay it on Current Mission; at mission end move it to Completed Missions and clear its buttons (the guard in `M.start` covers Buddy's own call, not a person's click). |
| 5 | Clear Map at the end of the mission (notebook "Cleanup"). | Called from `IAModMap.clearPrevious` at the next mission's start. The old map, Imperial figures and wounded sheets stay through rewards and upgrades. | Call `clearmap()` in `finishMission` after the result is recorded, then re-apply the record's credits and XP. |
| 6 | After Clear Map, used cards go back into their decks and are drawn again for a fresh button (notebook "Button on cards"). | `modfigures.lua` `draw` reuses the loose face-down card by the deck and calls `Spawn` on its stale `Details`; supply cards are never put back. | After `clearmap()`, `putObject` each loose deployment card into its deck and the supply cards into the supply deck, then shuffle the supply deck. |
| 7 | Black flips a drawn deployment card face up, places it on its side, presses Spawn. | Draws face up to a row at (-24 + 4.5n, -44) and calls `Spawn` directly: in step with the mod. | Keep. Optionally use the Imperial playmat. |
| 8 | Rebel allies and companions are spawned from the Rebel and Companion decks with a Rebel colour (P5 to P9). | `IAModFigures.tick` handles only Imperial groups; allies stay Buddy pawns. | Draw the ally's card from the Rebel or Companion deck and `Spawn` it with the controlling seat's colour. |
| 9 | Doors open by state 2, terminals explode at 0 health, crates are removed (C6). | `IAModMap.pushPieces` moves opened doors, destroyed terminals and claimed crates to a row at (-20 + 3n, -52), and moves a shut door back. | Door: `setState(2)` (and 1 to shut), re-find the new object by name and position. Terminal: push 0 health through its bar (`setTable('health', ...)` and refresh). Crate: destroy it, and deal a Supply card face down to the hero's organiser when the record gives one. |
| 10 | Hero class decks, starting cards, bought class cards and items, rewards, Imperial class cards and agenda draws are moved by hand (A3, D2, E1, E2). | None is moved; the record holds them (`stage.lua`, `agent.lua` `applyStage`). | Mirror the record by name: starting and bought class cards from the class deck to the organiser, items from the tier deck, rewards from the Rewards deck. Imperial class cards need a CardID map (they are unnamed). Agenda draws face down to Black's hand zone. |
| 11 | The Rebel upgrade deal is the tier button: deal, buy, retract (E1). | Not used; the shop exists only in the record. | Press the stage's tier button once, read the dealt names as the shop, move bought cards to organisers, press again. Never press twice in a row; check the deck is still at x -65. |
| 12 | The campaign log is filled by hand after each mission (D2). | Never taken out or filled. | Take the Core log out by name at campaign start and place it by the card board; after the one live mapping of its fields, fill them from the record. |
| 13 | Rolls go through the mod's tray (C2). | Buddy rolls inside its engine and says the result; the tray stays empty. A person pressing Attack or Defense on a card gets mod dice Buddy ignores. | Either mirror Buddy's roll on the tray (`SpawnDice`, read the faces, `ClearDice`, audit F1), or tell people at mission start that Buddy rolls and the card dice buttons are not used. |
| 14 | Toggling an activation icon starts a 4-minute timer with a sound (notebook "Timer"). | `IAModFigures.pushActivations` toggles icons through `toggleAT`, so every Buddy activation restarts the timer and its 30-second sound; nothing turns it off. | Ask The User once; if off, call `onChat('timer off', IATable.BLACK)` (the mod's own handler) or set `timerstatus = false`. |
| 15 | A hero's second activation token is a right-click (notebook "Second Activation Token"). | Not used. | In a two-hero game, show `P#_AT2` (`toggleAT(BLACK, '-2', 'P#_AT')`) and drive it from the second activation. |
| 16 | A withdrawn hero stays on the table, name in red (C4). | Moves the figure to (-20 - 3n, -58). | Fine for Buddy's rules; note that Clear Map later moves it back to its sheet. |
| 17 | Threat, round and the status phase through Black's panel. | The setters and `flipATs` (`table.lua` `syncTrackers`). | Keep: equivalent and quieter. The header comment in `table.lua` (clicker functions, "the mod's map doesn't match") is out of date. |
| 18 | Heroes: drag, then the name button, by the seat's colour. | `S.seatHero` slots the sheet and calls `Spawn` with the seat's colour for Buddy's seats; reminds people to press theirs. | In step. |
| 19 | Agenda sets hidden by the Imperial player. | `S.placeAgenda` groups six face down in the fog zone. | In step (and more careful than the mod). |

## The notebook against the scripts

| Tab | Agrees | Differs |
|---|---|---|
| Notes | Credits up 25 on the number, down 25 on the word; clicking the round advances it and adds the threat level; activation icons flip back when the round moves on. | Nothing. |
| Author | Credits only. | |
| LOTA | Chat tile codes spawn a tile; map pieces come from bags to the right of the play area (x 48). | Its Core example has no letter; the script needs a "C" in front, and spawns at x 92.5, not the centre. |
| Cleanup | Clear Map removes the map and figures, keeps the heroes, resets round and threat, keeps the threat level, clears the Imperial bars, heals heroes and zeroes strain, moves them to their sheets. | Cards are "put away" only as far as their deck's spot, loose and face down. It also unwounds heroes, clears conditions and hides the Rebel deployment rows. |
| Mission Setup | Story card out of its deck, press its button; dice dragged onto a sheet change its pool. | Nothing. |
| Conditions | Drop the token on the figure, or the green plus; click an icon to discard. | The green plus opens the whole icon row to pick from. |
| Color Matters | Credits and XP refuse Black; round, threat level and threat take only Black. | Card buttons check no colour (the check is commented out); Spawn files by the presser's colour. |
| Fog of War | Hero figures reveal fog at range 10. | No Core 3D map spawns a fog zone; only three flat maps do. |
| Rebel Upgrade Stage | Three tier buttons shuffle and deal for shopping. | The deal is half the deck, fixed at the first press; a second press takes back every tier card in the middle. |
| Button on cards | Buttons come only on leaving a container; redraw a card, or bag and unbag a hero sheet, to get one back. | |
| Tutorial | The Tutorial and Aftermath cards are stand-ins in the story deck. | |
| Timer | Starts on an activation toggle, 240 seconds by default, `timer N`, `timer off`, `timer on`. | `timer N` reads three digits at most; `timer on` doesn't restart a count; the round click doesn't stop a running count. |
| Unwounding | Right-click the wound icon to unwound. | A left click does nothing. |
| Second Activation Token | Right-click a hero's icon to add or remove the second. | |

## UI traps in one list
- Sliver buttons: the expansion ticks and help steps are 5 units high. Help labels and the Done buttons have no height worth aiming at; call the functions.
- Done and Done1 overlap (headline 2); six Done1 buttons are stacked.
- Clear Map: anyone, no confirmation, irreversible.
- The round click: Black only, no undo; threat level wraps from 6 to 2; round 20 wraps to 1 with threat 0.
- Black-only panel controls; credits and XP refuse Black.
- Face-down cards hide their buttons; buttons appear only on leaving a container.
- Hero sheets lock on Spawn; drag first.
- Waits: about five seconds after Done; about eight seconds (500 frames) after LoadMap; about ten frames after a spawn before a figure's bar UI exists; half a second before dice roll and until they rest.
- Double presses: a map button lays a second map; Done runs Done1; a tier button deals then retracts.
- Camera moves: the Health and Strain labels on sheets and right-clicks on bar names move the clicker's camera.
- Sounds and timers: spawns, deaths, explosions, round ends, the timer's 30-second warning, Clear Map; `sounds off` silences them.
- The chat parser on messages of five characters or fewer (audit finding 4).

## Needs a live look
1. The card board's printed outlines, to place cards exactly on its six labelled spots.
2. The Core Campaign Log's printed labels for its 35 checkboxes and 37 text boxes.
3. The W icon after an automatic wound (C4).
4. Whether a card dragged out of a face-down deck through Search comes face up or down.
5. A hero sheet's z rotation after `Sort` (audit check 3), since Spawn needs it flat.

This note changes no other file. The Project Memory pages and `project_memory/operations/contradictions.md` were not updated (the brief allowed one file); the stale header comment in `table.lua` and departures 1, 2, 5 and 9 are worth an entry there when the fixes are taken up.
