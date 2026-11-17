# Imperial Assault 3D: every scripted feature of the mod, and what Buddy should do with each

Written 17 November 2026. This was a read-only audit of the mod's cached save, `1595192931.json`, saved on 8 November 2026. It covers the global `LuaScript` (346 KB, 5,198 lines), the global `XmlUI` (215 KB), the 150 objects that carry their own script or XML, the notebook tabs and the bag contents. It is set against Buddy's table agent in `tts/imperial-assault/agent/` and its notes. Nothing was run in Tabletop Simulator, and no file was changed except this one. The mod's code is described in our own words; names and GUIDs are the mod's.

Decisions use three words:
- **USE**: call the mod's feature and trust it.
- **WRAP**: call it, then check the result (and work round a known trap).
- **OWN**: Buddy does it itself, because the mod has nothing or gets the rules wrong.

## Headline findings

1. **The mod's 3D maps do match the Campaign Guide, Aftermath included.** The earlier offline check read the wrong model. GUID `3f7997` belongs to two models: Aftermath in the Core bag (`60e8b6`) and Siege on Geonosis in the Lothal 3D Maps bag (`22789e`). `maps/aftermath-placement.lua` describes Siege on Geonosis: its Tyrants of Lothal tiles, battle droids and coloured terminals. The real Aftermath model puts every marker on the guide's grid:
   - its four terminals, three crates, door and Rebel entrance token all land on squares of `maps/aftermath.lua`;
   - its named tiles (Core 7, 10, 18, 22, 25, 32, 35 and 38) sit where the guide's labels put them.

   The same offline fit was run over all 30 Core map models against Buddy's grids. In every one, every crate, terminal and entrance marker lands on a square of the same kind, with no mirror. Section D3 gives each map's table layout.
2. **Buddy's agent runs inside Global's Lua state.** It is sent through "Execute Lua Code" on Global, and `IATable.callMod` already looks functions up in `_G`. So Buddy can call any mod function directly with all its arguments, for example `Spawn(card, 'Black', false)` or `LoadMap(card, 'Black')`. `Global.call` and `object.call` pass only one argument, so they can't reach most of these. The flip side: the mod's globals and Buddy's share one namespace (section H).
3. **The trackers have silent, exact setters.** `setThreat(n)`, `setRound(n)`, `setThreatLevel(n)`, `setCredits(n)` and `setXP(n)` take one number, check no colour, print nothing and have no cap. The Dice Tower (`d3851d`) saves the values through the getters in its own `onSave` and restores them on load. Buddy's current loops of clicker calls (`ThreatAdd`, `ThreatSub`, `ThreatLevelAdd`, `EndofRound`) print a chat line for every step. They also wrap at the mod's limits: threat level 6 goes back to 2, and round 20 resets the round to 1 and the threat to 0.
4. **The mod's `onChat` throws on short messages, and Buddy's chat hook then loses them.** Any chat message of five characters or fewer is parsed as a map-tile code. If it starts with h, j, e, c, t, b or l (either case) and no number follows, the handler compares nil with a number and raises an error. "hi", "help", "end", "back", "thx" and "cool" all do it. `Workshop.chat`'s wrapper raises that error again before recording the message, so Buddy never sees it. A short message that does parse, such as "c5" or "b2", spawns a map tile at x 92.5.
5. **The spawning colour, not the card, decides the side.** `Spawn` refuses only White ("Please choose a color."). Spawned as Black, a card's group goes into the Imperial bars (G1 to G16). Spawned as any other colour, it goes into the Rebel bars: P1 to P4 for heroes, P5 to P9 for deployment cards. The notebook's "only Black can click Imperial cards" rule is commented out in the code. Hero tint and bar colour are known only for Red, Blue, Green and Purple. Buddy's Rebel seats already use those four.

## How to call the mod safely

- **Direct call from Global context** (Buddy's agent): any global function, with every argument. Use it for `Spawn`, `LoadMap`, `clearmap`, `toggleAT`, `SpawnDice`, `ClearDice`, `AddBarObject` and the setters.
- **UI handlers that check the clicker** take a player as the first argument and read only `player.color` (and `player.steam_name` in `ModifyBattle`). The table `IATable.BLACK` (`{color='Black', steam_name='Buddy'}`) satisfies them. Prefer the setters anyway (finding 3).
- **`Global.call(name, x)`** passes x as the only argument. It works only for one-argument functions such as the setters, getters and `updateUIbar`.
- **`object.call(name, x)`** reaches a function in an object's script, with one argument. The figure tokens, the campaign logs, the Menu and the Rebel Upgrade buttons work this way.
- **`UI.getAttribute(id, attr)`** reads the mod's global UI from any script. The bars keep their state in hidden text fields: `G3_cobject` (the card's GUID), `G3U1_tobject` (a figure's GUID), `G3_units`, `G3_selector`, `P1_W` (wounded) and `P1_AT` (activation).
- **Timing.** Spawned tokens get their health bar from a spawn callback (`cbBar`), then reload with a rewritten script, which builds its UI about 10 frames later. A placed 3D map lets go of its doors, terminals and crates 500 frames (about eight seconds) after it lands. Read nothing until those have passed.
- **Identify by name, never by GUID.** 109 GUIDs inside bags are shared. For example:
  - `3f7997`: Aftermath and Siege on Geonosis;
  - `683749`: the Aftermath story card and On the Trail;
  - `2d41b8`: A Simple Task and Infection;
  - `9687a8`: Indebted and The Last Line;
  - `eda22b`: five of the seven campaign logs.

  TTS reassigns a clashing GUID when the object comes out. `profile.lua` uses `3f7997` and `683749` and should find these by bag and name instead.

## A. The setup flow

### A1. The expansions menu (`Menu`, `78932d`)
- **What it does.** The Menu's own script makes one checkbox button for each of eight expansions: Bespin, Hoth, Jabba's Realm, Twin Shadows, the Ally and Villain packs, Heart of the Empire, Tyrants of Lothal and IACP. All eight start ticked. The Core Set is always included. The button functions are `Menu1Press` to `Menu8Press`, plus `Done`.
- **Done** destroys object `b0f1b4`, then calls `Global.call('Start', Menu_Buttons)`. Each entry carries the set's name, whether it is ticked, and its bag. The Menu then turns into the Friendly Help Menu (A3).
- **How to call it.** `menu.call('Menu4Press', menu)` toggles one expansion; the function edits the button it is given. `menu.call('Done')` works because `Done` only uses `self`.
- **Traps.**
  - Pressing Done with the defaults lays out every expansion.
  - `Start` destroys every expansion bag, ticked or not. Only reloading the save undoes it.
  - Buddy's `A.check` looks for the Core Set bag or the Menu. After the second Done (A3) both are gone, so the table check reports a problem on a properly set-up table.
- **Decision: WRAP.** Untick everything but the Core Set (and IACP if wanted), call Done, wait for the layout to settle (A2), then check that the decks are at their places. Ask The User first, since it can't be undone without a reload. Update `A.check` to accept a laid-out table, for example the Story Cards deck at its place.

### A2. `Start` and `Sort`: laying out the cards (global)
- **What they do.** `Start` takes every object out of each ticked bag with `takeObject`, calling `Sort` on each. `Sort` moves each by its description to a fixed place from the `Bag_Items` table:
  - Imperial, Mercenary and Companion deployment decks along x -71 to -62, z -19;
  - the Rebel deployment deck at -70, 30;
  - Supply, Rewards and Tier 1 to 3 Items at x -70 to -65, z 16 to 29;
  - the Story Cards and the red, green and grey side missions at x 70, z 2 to -20;
  - agenda decks in rows from -35, -6, in steps of 5;
  - Imperial class decks from -25, -30;
  - hero sheets from -30, 27, in steps of 12.5, wrapping at 45 to a second row 8.5 nearer.
- **Facing.** Agenda decks, Imperial class decks, story cards and red and green side missions land face up. Grey side missions and the Imperial and Mercenary deployment decks land face down.
- **Side effects.** Agenda decks, Imperial class decks and hero sheets get their description replaced by the expansion's name, so "Hero Cards" becomes "The Core Set". `Sort` also stores the agenda, class, hero and story objects on the Menu for the help highlights.
- **Traps.**
  - The hero sheets land in Buddy's current grid strip (x -14 to 10, z 15 to 31). Rebel upgrade cards are dealt there too (E4).
  - The agenda decks lie face up in the open middle of the table. The Empire's choice of six becomes public if they stay there.
  - Find hero sheets by name after `Sort`, not by description.
- **Decision: USE** through A1, then **OWN** where the secret decks go. Move the chosen agenda decks face down into the games master's fog area (`c64d1a`) or Black's hand zone (`0fd49a`). Remove the unchosen ones.

### A3. The Friendly Help Menu (six steps, then Done)
- **What it does.** `Help1Press` to `Help6Press` print a step's text: roles; heroes to the organisers; one Imperial class deck; six agenda decks; the campaign; the side mission deck. Steps 2 to 5 highlight the objects `Sort` recorded.
- **Done1** shuffles every Supply, Item and Grey Side Missions deck, prints two reminders and destroys the Menu.
- **How to call it.** `menu.call('Done1')`.
- **Decision.** The help steps aren't needed (Buddy says its own lines). **USE** Done1 for the shuffles and to clear the centre of the table, where the maps go.

### A4 to A9. Roles, heroes, class deck, agenda, campaign choice, side mission deck
Nothing beyond the highlights is scripted:
- **Roles:** no seating logic at all.
- **Heroes:** the four Rebel organiser mats (`639cc0` Red, `336e97` Blue, `84301a` Green, `04a641` Purple) are locked models with 27 snap points each and no script. The snaps are a 3 by 4 block on the left, a 2 by 3 block in the middle, a 2 by 4 block on the right and one centre point.
- **Class deck, agenda decks, campaign and side mission deck:** chosen by hand.
- **Decision: OWN** these choices in the campaign layer (it already holds them). Mirror them on the table by moving the physical decks.

### A10. Card buttons when a card leaves a container (global `onObjectLeaveContainer`)
- **What it does.**
  - A card whose name is a key of the global `Cards` table, with a non-empty description other than "Class Deck", gets a grey button with its name. The button runs `Spawn`. The handler also stores the card's row as the card's `Details` table, with field 12 its GUID and field 13 an empty token list.
  - A card whose name is a key of `Maps`, described "Story Card" or containing "Side", gets a button that runs `LoadMap`.
  - Hero sheets get their button when `Start` takes them out of the bag. Deployment, story and side-mission cards get theirs when drawn from their deck.
- **Coverage.** All 136 story and side-mission cards in the bags have a `Maps` entry except The Gray Cap Cantina. All 150 deployment cards and hero sheets have a `Cards` entry.
- **Traps.**
  - `Details` is the shared row from `Cards`, not a copy. Field 13 collects the spawned tokens for every card of that name. Draw two Stormtrooper cards, spawn both, and the second card's buttons (Health, Attack) drive the first group's token. Aftermath uses two Stormtrooper groups.
  - A card put on the table any other way (cloned, spawned) has no `Details`, and `Spawn` fails on it.
  - Right-clicking the button passes TTS's alt-click flag as "reloaded", so no figures spawn.
- **Decision: WRAP.** Draw one card, spawn it, wait for its tokens to report in the UI, then draw the next. Check `card.getTable('Details')` exists before calling `Spawn`.

## B. Heroes

### B1. `Spawn` on a hero sheet
- **What it does.** For each figure, `SpawnToken` spawns a 3D model at scale 0.8, or a figurine at 1.75 when the row has no model. It drops 5 units above an offset from the sheet. The token is described "Token" (the only kind `clearmap` keeps), tinted the player's colour and given a fog-of-war reveal of range 10.
- **Health bar.** `AddBar` rewrites the token's script from a template kept in a comment at the top of the global script. It takes the first free hero bar, P1 to P4, and writes the hero's name, health and endurance there. The figure's GUID goes into the bar's hidden fields through the spawn callback `cbBar`.
- **Other pieces.**
  - It takes the hero's class deck (the same name) out of the Hero Class Decks bag (`a4c010`) and sets it beside the sheet at 1/2.5 scale.
  - It takes any matching piece out of Hero Objects (`00e95b`): Loku's Recon token, Saska's Device token, Tress's Style token.
- **Buttons on the sheet:** Attack, Defense, Strength, Insight and Tech (B2), "?" (help text), "W" (wound, B3), ">" (extra dice), and Health and Strain with - and +.
- **Colour.** The seat's colour, which must be Red, Blue, Green or Purple. White is refused. Black files the hero under the Imperial bars.
- **Arguments.** `Spawn(sheet, colour, false)`. A true third argument rebuilds the buttons without spawning, which is how the mod restores them on load.
- **Traps.**
  - The sheet must lie flat: z rotation near 0 or near 180. Otherwise `isFlipped` returns nothing and building the buttons fails. `Sort` sets hero sheets to rotation 180, 180, 180, so their reading after the move needs a live look.
  - The five dice buttons are global functions (`Hero1Pressed` to `Hero5Pressed`) remade at every hero spawn, holding the colour of the last hero spawned. They roll for whichever sheet is clicked, but with that colour.
  - Health starts at the printed value. Legendary (+10), Heroic (+3) and class cards such as Air of Command are unknown to the mod.
- **Decision: USE** for putting each hero's figure, bar and class deck out. Each person presses it on their own sheet once it is on their mat, or Buddy calls it with that seat's colour. Then **WRAP** health: raise the maximum to Buddy's figure (B4).

### B2. `Hero_DiceRoller`: the hero's dice buttons
- **What it does.**
  - Attack rolls dice 1 to 4 (yellow, blue, green, red) of the stored pool; Defense rolls dice 5 and 6 (black, white).
  - Strength, Insight and Tech roll the attribute pools, which hold eight entries: four for the healthy side and four for the wounded side. The roller picks the side by whether the sheet is flipped.
  - Before rolling it casts down over the sheet. Any physical die lying there replaces that part of the stored pool, and the change is saved: that is how the mod lets a weapon change the dice.
  - A Focused bar adds a green die and clears Focused. A Bleeding bar costs 1 strain (1 damage at full strain).
  - It then spawns the dice on the tray and fills the attacker or defender row of the dice panel (F1).
- **Traps.**
  - A global state machine refuses a second attack roll until the tray is cleaned up.
  - A stray die left on a sheet silently changes that hero's pool for good.
  - It shows what the mod thinks the attack is; it knows nothing of surges, printed accuracy, abilities or rerolls.
- **Decision: OWN** the attack and test. The pools for Core heroes match `tactics/units.lua` exactly, but the condition handling and the missing abilities make it wrong as a resolver. Use only the dice spawning (F1) to show Buddy's roll.

### B3. Wounding: the W button, `TokenWounded`, `Hero_Flip`, `Hero_Flip_t`
- **Automatic wound.** When a token with endurance reaches 0 health, its script calls `TokenWounded`. That broadcasts the wound, marks the bar's W icon and calls `Hero_Flip`, which turns the sheet over, rebuilds its buttons and resets the token:
  - health back to its maximum;
  - endurance maximum down 1;
  - strain down 1 if it is now over.
- **Second time.** A wounded hero brought to 0 through the Health button is announced as withdrawn: name in red, activation icon used. The figure stays on the table.
- **By hand.** "W" on the sheet, or right-clicking the bar's wound icon (`Hero_Flip_t`), toggles the wound, which also covers unwounding.
- **Decision: WRAP.** Let the mod flip the sheet: when Buddy's rules wound a hero, set the token's health to 0 (B4) so the mod does the rest. Then check `P#_W` is active and the sheet's z rotation turned. Buddy removes a withdrawn hero's figure itself.

### B4. Health and strain
Figure tokens hold `health` and `Strain` as script globals and show a floating bar. The global UI keeps a copy in the HP Bars panel.

- **One point at a time.** `token.call('onClickEx', {id='sub'})` takes 1 health; the ids `add`, `addS` and `subS` add health and change strain. `addMax`, `subMax`, `addMaxS` and `subMaxS` change the maximums. `new` restores a figure fully and readies it.
- **The card's buttons** (`Health_Left`, `Health_Right`, `Strain_Left`, `Strain_Right`) do the same for the first token of a card.
- **An exact value.** `token.setTable('health', {value=v, max=m})`, then `token.call('onClickEx', {id='refresh'})`. An unknown id falls through to the clamp-and-redraw branch, which also updates the global bar.
- **Side effects at 0 health:**
  - a hero is wounded (B3);
  - an Imperial or Rebel deployment figure is announced. A droid, tank or name with a hyphen gets an explosion effect from the Explosions bag (`6b79f0`). The token is moved next to its card, or destroyed if its group has one figure;
  - when the whole group is down, every token is destroyed, the bar row hides, and the card gets its Spawn button back;
  - a Door, Terminal, Station or Barricade explodes and is destroyed.
- **Decision: WRAP.** Buddy's rules keep the numbers. Push each change to the token, then re-read `G#U#_tobject` to see whether the mod destroyed it. Don't keep a defeated figure's GUID.

### B5. Conditions and status icons
- **Adding.** `token.call('addstat', 'Stunned')` turns an icon on above the figure and in the global bar. So does dropping a condition token named after the condition onto the figure: the token is destroyed in the process.
- **Removing.** `token.call('onClickEx', {id='Stunned'})` always switches it off; it never toggles on.
- **In the global UI.** The green plus (`AddStatus`, `ShowStatus`) and the icons (`RemoveStatus`) do the same.
- **The icons:** Weakened, Stunned, Focused, Hidden and Bleeding; Jabba's Realm's power tokens (Block, Damage, Surge, Evade); Bounty on hero rows.
- **Rule effects** happen only inside the mod's own attack flow (B2, C2, F1). `Status_Details` is marked unused.
- **Decision: USE** for display, driven from Buddy's state on every change. **OWN** the effects.

### B6. Activation icons and the turn timer
- **Toggling.** Each bar row has an activation icon (`P#_AT`, `G#_AT`). A left click runs `toggleAT`, which swaps it between Start and End and tells each token through `setATS`. A right click on a hero's icon shows or hides a second token (`P#_AT2`), for two-hero games.
- **End of round.** `EndofRound` (and `flipATs`) set every icon back to Start.
- **Timer.** Every toggle restarts a turn timer (on by default, 240 seconds) in the clock panel, with a sound at 30 seconds.
- **How to call it.** `toggleAT(IATable.BLACK, '-1', 'G3_AT')` toggles; read the image first. `flipATs()` readies everything.
- **Decision: USE.** It mirrors activations at no cost. Turn the timer off with the chat command `timer off` (G1), or by setting `timerstatus = false`.

## C. Deployment cards

### C1. `Spawn` on a deployment card
- **What it does.** Spawns every figure of the group (field 6 of the row), offset by 1.5 along the card. Elite figures are tinted red. A Clawdite Shapeshifter also gets its forms deck. A sound plays, and some units get coloured lights attached (`addEffect`, from the light bags).
- **Arguments and colour.** `Spawn(card, 'Black', false)` for Imperial and Mercenary groups. A Rebel seat's colour for Rebel and Companion cards.
- **What it reads and writes.** It reads the card's `Details`. It writes a G or P bar row, and, on load, `guid_to_save` and the saved state.
- **Traps.**
  - It always spawns the whole group; a mission that deploys part of one, or a reinforcement, isn't covered.
  - Figures land beside the card on the Imperial side, not on the map.
  - The shared-table trap from A10 applies.
  - A second card of the same name gets a teal or grey base so groups can be told apart.
- **Decision: WRAP.** Call it for each group as Buddy's rules deploy it, after the spawn callbacks move every token to its square. Destroy any extra figure the mission doesn't deploy.

### C2. Attack, Defense and V on a deployment card (`Attack`, `Defense`, `CardRoller`, `Options`)
These work as B2 does, using the card's pool: dice 1 to 4 for attack, 5 and 6 for defence. They add a refusal while Stunned ("Discard Stun first"), the Focused green die and the Bleeding cost. V shows six coloured extra-die buttons. Attacks started from the global bars (`UIButton` with `_ATK` and `_DEF`) pass "Blue" as the colour whoever clicked.

**Decision: OWN** (as B2).

### C3. Reinforcing and defeat
The mod has no reinforcement function. A defeated figure of a larger group is moved beside its card with 0 health; a single figure is destroyed (B4).

**Decision: OWN** reinforcement. For a figure still on the table, call `token.call('likenew')` and move it to its square. A destroyed single figure has to be spawned again from its card.

## D. Map loading and clearing

### D1. `LoadMap` and the `Maps` table
- **The table.** `Maps` has 141 keys, many of them commented out. Each live entry is one of two kinds.
- **3D maps** (116 entries). The entry names a bag code (C3D `60e8b6`, H3D `a7d880`, AV3D `1ffb5d`, TS3D `e5458b`, BG3D `928c1c`, JR3D `6da267`, L3D `22789e`, HE3D `0cd670`, IACP3D `4c337c`, R1 `41c39e`), then a position, a rotation, a scale and a table surface: Forest, Desert, Imperial, Hoth or Clouds.
  - `getFromBag` takes the model of that name out of the bag at once.
  - It clones it to x 120, y 50 and puts the clone back 60 frames later, so the bag stays full.
  - `update_surface` swaps the table cloth (`4ee1f2`) and reloads it. Hoth maps start the snow effect (`7a310a`).
- **Flat-image maps** (the tutorial and the Heart of the Empire ones). The entry also lists doors, door health, crates, mission tokens, faction tokens with colours, terminals and the entrance. `LoadDoors`, `LoadCustomModel`, `LoadCustomToken` and `LoadCustomTile` spawn them all locked, described "Current Map", with health bars where the entry gives health. Health can be a threat-level formula: `tl`, `2tl`, `2+tl`, `6+tl` or `5+2tl`. Three maps also spawn fog-of-war zones.
- **How to call it.** `LoadMap(storyCard, 'Black')`. There is no colour check and no guard.
- **Traps.**
  - Calling it twice lays a second copy of the map.
  - The model lands immediately, but its markers detach only 500 frames later (D2).
  - It reloads the table cloth.
  - "Into a Corner" sends Black a private broadcast about pieces in the GM Only bag (`0cd670`).
- **Decision: WRAP.**
  1. Check no object of that name described "Current Map" is already out.
  2. Call `LoadMap`.
  3. Wait for the markers to detach.
  4. Check them against Buddy's grid using the D3 layout.
  5. Set the agent's layout to it with `lines=false` and `markers=false`.

### D2. The 3D map models and their markers
- **What a model is.** Each model is built of tile models and scenery, attached as children. Its script locks it.
- **Detaching.** If the model stands at x below 130, its script lets go of every attachment whose name contains "Crate", "Terminal" or "Door" after 500 frames (200 for some). Other maps detach "Memory Core", "Bystander" or "Core"/"Bespin", and "Into the Unknown" hides itself until a "Make Visible" button is pressed.
- **The detached pieces** are described "Current Map", so `clearmap` destroys them:
  - terminals carry a health bar (Aftermath's: 4 health);
  - each door has a second state, "Open Door". Opening one is a state change (`door.setState(2)`), which gives a new object;
  - crates are plain models;
  - the entrance is a token, not named, that never detaches.
- **Decision: USE** the model's terminals, door, crates and entrance as the mission's objects. **WRAP** their state from Buddy's rules:
  - damage to a terminal through its bar (B4);
  - Lockdown's 7-health terminals through `setTable('health', {value=7-damage, max=7})` and a refresh;
  - the door through `setState`;
  - a resealed door that can be attacked (8 health) through a direct call, `AddBarObject(door, '8')`;
  - a claimed crate by taking it away.

### D3. Does `LoadMap` lay out a map that matches Buddy's grids? Yes.
**How Aftermath was checked.**
- The real Aftermath model (Core bag, 37 children) was read square by square.
- One square is 30/7 of the model's local units, and the model is placed at scale 1.4, so a square is 6.0 table units.
- Model square (X, Z) maps to guide square (column, row) as column = 6.5 - Z and row = 3.5 - X.
- `LoadMap` places the model at -1.50, 1.37, 5.50, turned 270 degrees. So guide square (c, r) sits at table x = 6c - 40.5, z = 26.5 - 6r. Row 1, where the Rebels enter, is at the Rebels' edge (positive z).

| Model piece | Guide square it lands on | Buddy's `aftermath.lua` | Table x, z |
| --- | --- | --- | --- |
| Rebel entrance token (`95b7aa`) | 3,1 | entrance 3,1 | -22.6, 20.7 |
| Crate `d6f1f2` | 5,2 | crate 5,2 | -10.7, 14.7 |
| Terminal `ceeafd` | 7,2 | terminal 7,2 | 1.4, 14.7 |
| Terminal `ac6ca6` | 6,4 | terminal 6,4 | -4.6, 2.7 |
| Crate `a5ab25` | 4,7 | crate 4,7 | -16.6, -15.3 |
| Terminal `c381c2` | 3,7 (0.2 off) | terminal 3,7 | -22.8, -14.3 |
| Terminal `32cb4e` | 10,8 (0.4 off) | terminal 10,8 | 19.4, -19.3 |
| Crate `cdeedf` | 11,8 (0.2 off) | crate 11,8 | 24.4, -20.3 |
| Door `d0e3e4` | the edge between columns 6 and 7, rows 6 and 7 | door 6,6 E and 6,7 E | -2.8, -12.3 |

The named tiles agree with the guide's labels too: Core 22 is centred on the Storage Room, Core 25 on the Atrium, Core 32 on the small room, and Core 18, 10 and 7 on the jungle.

**For Buddy's layout control, Aftermath is:** origin x -1.5, z -0.5 (the grid's centre), square 6.0, rotation 0, `lines=false`, `markers=false`.

**The same fit over every Core map.** Each model's crates, terminals and entrance were matched to the points in `maps/<id>.lua`, allowing every quarter turn, mirror and half-square shift. In every map the best fit matched every marker, and in every map it is a proper turn on the table, never a mirror. Models placed upside down, with z rotation 180, come out the right way. Layouts in the agent's format (the grid's centre, the square size and the quarter turn):

| Map | Origin x, z | Square | Turn | Markers matched |
| --- | --- | --- | --- | --- |
| aftermath | -1.50, -0.50 | 6.000 | 0 | 8 of 8 |
| a-new-threat | 2.09, -0.09 | 3.400 | 0 | 8 of 8 |
| a-simple-task | -4.17, -2.01 | 4.250 | 0 | 7 of 7 |
| brushfire | -2.62, -0.12 | 3.750 | 0 | 4 of 4 |
| captured | -3.07, -0.14 | 4.300 | 0 | 3 of 3 |
| chain-of-command | -4.72, 1.06 | 4.440 | 0 | 7 of 7 |
| desperate-hour | -3.10, 0.04 | 3.300 | 0 | 4 of 4 |
| drawn-in | 1.75, 1.02 | 4.500 | 0 | 8 of 8 |
| fly-solo | -1.89, -2.52 | 3.667 | 0 | 4 of 4 |
| friends-of-old | -5.46, 2.69 | 4.850 | 0 | 4 of 4 |
| generous-donations | -2.15, 1.00 | 4.150 | 0 | 7 of 7 |
| high-moon | 2.13, -2.01 | 4.550 | 0 | 4 of 4 |
| homecoming | -0.95, 1.00 | 4.100 | 0 | 5 of 5 |
| imperial-hospitality | 0.15, -1.01 | 4.300 | 0 | 5 of 5 |
| incoming | 0.80, 0.00 | 3.600 | 0 | 8 of 8 |
| indebted | -5.42, 1.36 | 4.050 | 0 | 7 of 7 |
| last-stand | -3.10, 0.04 | 3.300 | 0 | 4 of 4 |
| loose-cannon | -5.42, 0.00 | 5.030 | 0 | 4 of 4 |
| luxury-cruise | 3.72, 1.50 | 4.000 | 0 | 9 of 9 |
| sorry-about-the-mess | -2.41, 2.29 | 4.350 | 0 | 4 of 4 |
| target-of-opportunity | -4.52, -1.15 | 4.500 | 0 | 5 of 5 |
| temptation | -1.53, -1.30 | 5.150 | 0 | 4 of 4 |
| the-source | 1.96, 0.53 | 4.393 | 0 | 5 of 5 |
| the-spice-job | 1.33, -0.97 | 4.650 | 0 | 4 of 4 |
| under-siege | 2.50, 0.83 | 3.350 | 0 | 4 of 4 |
| vipers-den | 0.13, -2.91 | 4.800 | 0 | 4 of 4 |
| wanted | -2.59, -0.74 | 5.236 | 0 | 3 of 3 |
| breaking-point | -7.55, 11.65 | 5.034 | 180? | 2 of 2, ambiguous |
| impounded | -5.73, 21.06 | 4.400 | 180? | 2 of 2, ambiguous |
| means-of-production | 12.12, 15.98 | 3.900 | 180? | 2 of 2, ambiguous |

**Caveats.**
- The last three have only two markers each. A half turn fits as well as the true one, and their origins land well off the table's centre, so treat them as unknown until checked live.
- The square size differs from map to map (3.3 to 6.0). Each layout needs its own square.
- The mod's figure models are a fixed size (scale 0.8) whatever the map's square size.
- The world positions assume Unity's turn convention (a turn of 90 sends a model's +z to the table's +x). The Rebel entrance landing at the Rebels' edge is a good sign, but one live reading settles it (section "Needs a live check").

**`maps/aftermath-placement.lua` describes the wrong model.** Its 17 tiles and 12 markers are Siege on Geonosis's. The "not lined up" notes in `maps/aftermath.lua`, the other Core map files, `agent/table.lua`, `profile.lua`, both IA docs and Project Memory's product facts all rest on it. They should be corrected, and the placement file replaced from the real model.

### D4. `clearmap` and `resetmission` (the Clear Map text in the top-left panel, or typing `ClearMap`)
- **What it does.**
  - Destroys every object described "Current Map": the map, the markers, and every non-hero figure.
  - Puts GM Only objects back in their bag (`0cd670`) and Raid 1 objects back in theirs (`41c39e`).
  - Then `resetmission` hides the P5 to P9 and G1 to G16 bar rows and sets the round to 1 and the threat to 0 (the threat level is kept). It plays a sound and stops the snow.
  - For every hero token it unwounds the sheet if it was wounded, restores the figure, clears its conditions and moves it onto its sheet.
  - It turns every Imperial, Companion, Mercenary and Rebel deployment card and every Supply card face down and moves it back to its deck's place.
  - It puts the table cloth back to the plain map.
- **Traps.**
  - It touches cards anywhere on the table, Black's included.
  - It stops partway if any object described exactly "Token" has no figure script.
  - Buddy's own pieces are safe: their descriptions are figure texts.
- **Decision: WRAP.** Call it after Buddy has read and recorded the mission's end. Then set Buddy's own threat, round and campaign values again through the setters.

### D5. The pieces' infinite bags
- the Door Container (`806bf0`): a door with an "open" state;
- Terminals (`c4c6e2`): one terminal with ten states, grey, yellow, green, red and blue, each with and without a 5-health bar;
- the Grey Crate (`15daae`);
- Mission Tokens (`0da9b7`);
- the four faction tokens (`029b47`, `cfb524`, `60621b`, `060544`);
- the Entrance Token (`f6fa05`);
- damage and strain tokens;
- condition tokens on both sides of the table.

Only the door and terminal scripts do anything (a sound when picked up, a health bar).

**Decision: USE** when a mission needs a piece the map model lacks (a mission token, a coloured terminal).

### D6. Map tiles from chat (the "LOTA" helper)
A chat message of three to five characters, a letter then a number (c for Core, h Hoth, j Jabba's Realm, e Heart of the Empire, t Twin Shadows, b Bespin, l Lothal), spawns that tile at x 92.5, z 4.5, described "Current Map". The side letter is read but ignored.

**Decision: not needed.** The trap in headline finding 4 is the reason to know about it.

## E. Trackers

### E1. Threat, threat level and round
- **State.** Global variables `Threat`, `ThreatLevel` and `Round`. They start at 0, 2 and 1 when the script loads, and the Dice Tower's saved state restores them.
- **The panel's controls, Black only:**
  - `ThreatAdd` and `ThreatSub`: 1 at a time, kept between 0 and 20, a chat line each;
  - `ThreatLevelAdd`: 2 up to 6, then back to 2;
  - `EndofRound`: readies every activation icon, then adds the threat level to the threat and moves the round on. At round 20 it resets to round 1 and threat 0.
- **Setters and getters.** `setThreat`, `setThreatLevel` and `setRound` (and the getters) are open to any script, silent and uncapped.
- **Decision: USE the setters.** Replace `IATable.syncTrackers`' loops with one `setRound`, one `setThreatLevel` and one `setThreat`, each from Buddy's own numbers, plus `flipATs()` at the end of a round. Buddy keeps the cap at 20 itself; `setThreat` doesn't apply it.

### E2. Rebel XP and credits
- **What they are.** Global `RebelXP` and `RebelCredits`, shown in the top-left panel.
- **The panel's controls, any colour but Black:** credits up or down by 25, one party-wide XP counter up or down by 1.
- **Setters.** `setCredits(n)` and `setXP(n)` are open to scripts, and the Dice Tower saves both.
- **Decision.** **USE** `setCredits` from the campaign record. **WRAP** `setXP`: the game counts XP per hero, so show the party's total or the last mission's award, and say which in chat.

### E3. The campaign logs (bag `ac4168`)
- **What they are.** Seven log tokens, all built from MrStump's character sheet template. Each has checkboxes and text boxes saved in its own script state. None has counters.
  - Core: 35 checkboxes, 37 text boxes.
  - Jabba's Realm: 35 and 36. Return to Hoth: 35 and 35. Heart of the Empire: 26 and 34.
  - Twin Shadows and Bespin: 10 and 6. Tyrants of Lothal: 10 and 7.
- **Fields are known only by position on the sheet;** nothing names them.
- **Filling them in by script:**
  - a checkbox: `log.call('checkbox5')` toggles box 5 (the template makes one function per box);
  - a text box: `log.getTable('ref_buttonData')`, change `textbox[i].value`, `log.setTable` it back, `log.call('updateSave')`, then `log.editInput({index=i-1, value=...})` to show it. The per-box text functions need three arguments, which `object.call` can't pass.
- **Traps.** The logs are in a bag: take one out by name first. Five share a GUID.
- **Decision: WRAP**, after a one-off mapping of which index is which field of the printed sheet. Buddy's campaign record stays the truth.

### E4. The Rebel Upgrade Tier buttons (`577bff`, `1c1e44`, `720f63`)
- **What they do.** Pressing one shuffles that tier's Item deck, found as the deck described "Tier N Items" at x -65. It deals half the deck, rounded up, face up in a row: tier 1 at z 26.2, tier 2 at z 19, tier 3 the same way. The count is fixed at the first press and saved.
- **The second press** puts every card described "Tier N Item" lying in the table's middle (x -46 to 46, z -31 to 31) back into the deck.
- **How to call it.** `button.call('buttonPress')`.
- **Traps.** A bought card still lying in the middle goes back into the deck on retract. The deal lands in Buddy's current grid strip.
- **Decision: WRAP**, if Buddy wants the deal on the table: press, read the dealt names into the campaign layer's draw, and move bought cards to their hero's mat before retracting. Otherwise **OWN**, dealing by name. It is consistent with Buddy's rule of six for a full 12-card deck (see the rules section).

### E5. The global health bars (HP Bars and Imperial Bars)
- **What they show.** Left panel: P1 to P4 for heroes (health, strain, wound, two activation icons, Bounty) and P5 to P9 for Rebel deployment groups (three figures each, with a selector). Right panel: G1 to G16 for Imperial groups.
- **Clicks.** Clicking a bar takes 1 health. Clicking the name switches the bars to adding health. A right click highlights the card or figure and moves the clicker's camera to it.
- **Visibility.** Everyone sees everything; there is no visibility setting.
- **Decision: USE** as the people's view of health, and as a readable record of which token belongs to which card. It shows only what is on the table, so no Imperial secret leaks while Buddy spawns nothing early.

## F. Dice

### F1. The dice tray, the tower and the roller
- **The pieces.** The Dice Tray (`b7da53`, called `pad` in the script, "Must remain locked") and the Dice Tower (`d3851d`) are locked. So is the Shield Generator (`82f9d9`). Die `8e7a2e` supplies the rotation values every spawned die uses.
- **Spawning.** `SpawnDice(colour, true, side, type)` spawns one locked die 35 units above a point beside the tray. A timer half a second later unlocks and randomises every waiting die (`rollDice`). A coroutine waits until all are at rest, then `displayResults` adds up the faces against `Die_Reference`. The results go to chat, the centre dice panel (`ClearDiceP`) and labels on the tray.
- **The panel.** Clicking a die image deletes that die and adds up again (`removeDie`). "Clean Up" runs `ClearDice`. `ModifyBattle` adds power tokens or plus and minus results. `Add_Extra_Yellow` to `Add_Extra_White` roll one more die.
- **The face table** matches Buddy's `tactics/dice.lua` exactly, which was taken from it. The fields are accuracy, damage, surge, block and evade. White's dodge is a block of 99, shown as X.
- **What it adds up.** The panel subtracts evades from surges and blocks from damage. It also applies the attacker's Hidden (+1 surge, then Hidden is cleared) and Weakened (-1 surge), and the defender's Hidden (-2 accuracy) and Weakened (-1 evade).
- **Traps.**
  - `currentDice` and the attacker and defender flags are one global state; a new roll needs `ClearDice` first.
  - Dice spawned by `SpawnDice` are physical and random; Buddy can't choose their faces.
  - Hand-rolled dice from the dice bags count only if described "AutoRoller".
- **Decision: WRAP the dice, OWN the attack.** Buddy works out the pool, spawns each die with `SpawnDice` and waits until the roll is announced (`Dice_Status.Roll` false). It reads each die's face from `currentDice` and feeds those faces to its engine through the play's `random` hook, which is how `IAPlay.new` already takes randomness. Then it calls `ClearDice`. A reroll randomises one die from `currentDice` and reads it again. Buddy's chat line stays the authority, since the panel can't count printed accuracy, abilities or rerolls. Offline tests keep their seeded random.

## G. Chat commands, UI, events and hotkeys

### G1. The global `onChat`
- `ClearMap` (exact) runs D4.
- `sounds on` and `sounds off` switch every sound effect.
- `clips on` and `clips off` switch figure voice clips.
- `timer on`, `timer off` and `timer N` (seconds) control the turn timer.
- Any message of five characters or fewer goes to the tile parser (D6) and may raise an error (headline finding 4).

**Decision.** **USE** `timer off` and `sounds off` as The User prefers. **Fix Buddy's chat wrapper** so an error in the mod's handler is caught and the message still recorded, rather than raised again.

### G2. The rest of the global XML
The panels are:
- HP Bars and Imperial Bars (E5);
- Mission Stats: round (click to end the round), threat level (click to raise it), threat with minus and plus (E1);
- the dice panel `ClearDiceP` (F1);
- Rebel XP and credits (E2);
- the clock and Clear Map (D4).

All can be dragged. No panel is hidden from any colour.

### G3. Other events and objects
- **What is not there.** No hotkeys, scripting buttons or context-menu items. No player-colour or turn events, and no web requests (the one there is commented out).
- **Global `onSave` and `onload`.** Each spawned card's `Details` is saved; on load the script rebuilds every bar row and calls `Spawn` again in its reload mode, so the bars outlive a save. The figures' own scripts save their health, strain, conditions and activation.
- **Effects.** Sounds come from asset bundles `f7815b` and `de410e` (`playsound`). The snow and rain effects are `7a310a` and `a14da0`.
- **Not scripted:** the Rules Reference cards bag `5b728e`, the Raid deck `0da256` and the dice bags.
- **The camera trap.** `HighLight`, `TokenHighLight` and `CardHighLight` move a real player's camera. Buddy should never call them.

## H. Sharing one Lua state with the mod
Buddy's agent and the mod's Global script are one Lua state. The mod sets many short global names, most of them by accident (variables not declared local):
- functions: `Spawn`, `Start`, `Sort`, `Location`, `Null`, `update`;
- data: `Cards`, `Maps`, `Menu`, `Threat`, `Round`;
- stray variables: `data`, `Data`, `pf`, `color`, `prefix`, `options`, `Flip`, `hits`, `stats`, `to`, `temp`, `units`, `cardguid`, `f`, `cp`, `cardo`, `bomb`.

Buddy's bundle is scoped (`agent-files.json`), and a scan found no top-level assignment to any of those names. A guard test would keep it that way: load the bundle into an environment holding the mod's global names and fail on any change to them. Buddy wrapping a mod event other than `onChat` (for example `onObjectLeaveContainer` or `onSave`) must call the mod's own handler, as the chat hook does.

## Decisions at a glance

| Feature | Decision | Why |
| --- | --- | --- |
| Expansions menu, Done, layout | WRAP | It works, but destroys bags for good; untick, then check the layout. |
| Help menu's Done (shuffles, clears the centre) | USE | Exactly what's needed. |
| Roles, class deck, agenda, campaign, side missions | OWN | Not scripted; the campaign layer has them. Hide the agenda decks. |
| Card buttons on leaving a deck | WRAP | The shared `Details` row; one card at a time. |
| Hero spawn (figure, bar, class deck) | USE | Right colour, the seat's own sheet. |
| Hero and deployment dice buttons | OWN | Wrong condition timing; no abilities; stray dice change pools. |
| Wounding and withdrawing | WRAP | Drive by health 0; check the flip; remove withdrawn figures. |
| Health and strain bars | WRAP | Push Buddy's numbers; re-read after a defeat. |
| Conditions | USE for display, OWN the rules | |
| Activation icons | USE | `toggleAT`, `flipATs`. |
| Deployment spawn | WRAP | Whole groups only; place tokens on squares. |
| Reinforcement | OWN | The mod has none; `likenew` helps. |
| `LoadMap` and the 3D maps | WRAP | They match the guide; guard double loads, wait for markers, set the layout. |
| Map markers (terminals, door, crates, entrance) | USE | Driven from Buddy's state. |
| Clear Map | WRAP | After recording; then set Buddy's numbers again. |
| Threat, threat level, round | USE the setters | Silent, exact, saved by the Dice Tower. |
| Credits / XP | USE / WRAP | XP is party-wide in the mod. |
| Campaign logs | WRAP | Map fields once; the record stays the truth. |
| Rebel upgrade deal | WRAP or OWN | Retract takes bought cards back. |
| Dice tray and roll | WRAP | Physical faces fed to the engine. |
| Attack resolution | OWN | |
| Chat commands | USE `timer off`, `sounds off` | Fix the wrapper first. |

## Prioritised changes for Buddy's table agent

1. **Put the mission on the mod's own map.** Replace `maps/aftermath-placement.lua` from the real model. Add a `table` field to each Core map, or entries in `IATable.LAYOUTS`, from D3, with `lines=false` and `markers=false`. Load the map through `LoadMap`, guarded against a second load, wait 500 frames, then check the detached markers against the grid before play. Buddy's own grid strip clashes with the mod's hero-card and item-deal rows anyway.
2. **Fix the chat hook.** Catch an error from the mod's `onChat`, record the message regardless and don't raise it again. Otherwise short replies from people ("help", "end", "back") are lost. A Fengari test can drive the mod's real handler with such messages.
3. **Use the tracker setters.** `setRound`, `setThreatLevel` and `setThreat` in place of the clicker loops (no chat spam, no wrap at 6 or 20, no 25-step limit). Add `setCredits` from the campaign record and `flipATs()` at each end of round.
4. **Use the mod's figures, or at least mirror onto them.** Spawn Imperial groups with `Spawn(card, 'Black', false)`, one card at a time. Move each token to its square once its bar reports it, and read people's moves from the hero figures instead of Buddy's pawns. Push health, strain, conditions and activation from Buddy's state (B4 to B6), and re-read the bars after any 0.
5. **Show rolls on the mod's tray.** `SpawnDice` for the pool, read the faces back into the engine through `random`, then `ClearDice`. Never call the mod's Attack, Defense or dice buttons, and keep dice off cards.
6. **Make setup Buddy-driven but asked for.** Untick the expansions, press Done and Done1, then move the chosen agenda decks face down into the games master's area. Update `A.check` so a set-up table passes.
7. **Find things by name and bag, not GUID.** In `profile.lua`: the story card, the map model and the campaign logs.
8. **Add the namespace guard test** (section H).
9. **Map the campaign log fields** once, then fill the Core log from the record after each mission.

## Where the mod disagrees with Buddy's rules

Against `tactics/README.md` and `rules-coverage.md`:
- **Bleeding:** the mod charges 1 strain (1 damage at full strain; damage for non-heroes) each time the bleeding figure rolls an attack or attribute test. Buddy's ruling (C4) charges after each of the figure's own actions except the one that discards it. The mod never discards Bleeding.
- **Weakened:** the effects agree (-1 surge attacking, -1 evade defending), but the mod never discards it. Buddy discards it at the end of the figure's own activation.
- **Stunned:** the mod only refuses the Attack buttons. Buddy also stops the figure leaving its square, and an action discards it.
- **Hidden and Focused:** these agree with Buddy's C1 and C2. The mod applies them only inside its own attack flow.
- **Threat:** the cap of 20 agrees with R7 and D1, but `setThreat` doesn't apply it. `EndofRound` at round 20 wraps to round 1 and threat 0, which no rule says. The threat level runs 2 to 6 and then wraps; Buddy's Core campaign also runs 2 to 6.
- **Status phase:** the mod readies, adds threat and moves the round on in one click, with no deploying or reinforcing. Buddy's R7 order is threat, ready, deploy and reinforce, end-of-round effects, then the round counter. That doesn't conflict as long as Buddy drives it.
- **Withdrawn heroes:** the mod leaves the figure on the table (name in red, activation used). Buddy (H3) removes it from the map.
- **Group size:** the mod spawns the whole group every time. Missions that deploy part of a group, and reinforcing (D3), follow Buddy.
- **Rebel upgrade items:** the mod deals half the tier deck, fixed at the first press. That is six for a full Core deck, which agrees with Buddy's six. It ignores Smuggler's Luck's extra card, and it takes back bought cards left in the middle.
- **Unit data that differs:**
  - Luke Skywalker's attack is yellow, blue and green in the mod's `Cards` table, but blue, blue and yellow in `tactics/units.lua` (confirmed from cards.boardwars.eu). Check against the card image.
  - The mod's row gives the regular Rebel Saboteur 4 strain, a slip that shows a strain bar on a deployment figure.
  - Printed passives (accuracy, block, evade) aren't in the mod's rows. That is a gap, not a disagreement.
- **Agreements worth noting:** for the six Core heroes, health, endurance and attack pools, both sides' attribute dice, and the wounded side's endurance (one lower) all agree with Buddy. So do every Core unit's health, group size and dice except Luke's. Aftermath's terminals have 4 health in both.

## Earlier notes this corrects
- `docs/notes/imperial-assault-stage-a.md` and the live-load notes say Aftermath's model has three terminals and doesn't fit the guide. Both come from the Siege on Geonosis model: Aftermath's has four terminals and fits.
- The stage A notes, the profile and `docs/imperial-assault.md` say that only Black can use the Imperial card buttons and that threat and round change only through Black-only functions. In the code, `Spawn` refuses only White and files by colour. The setters are open to any script, and only the panel's click handlers check for Black.
- `docs/imperial-assault-campaign.md` (second live check) and Project Memory's product facts say the map must be Buddy's own grid because the mod's model doesn't match. It does match.
- None of these were edited here (the audit was read-only). Whoever acts on this should update those pages and `project_memory/domain/product-facts.md`, and add a line to `project_memory/operations/contradictions.md` until the map files are fixed.

## Needs a live read-only check
These need TTS loaded, and every one but the first is read-only. Reload the save afterwards if anything was pressed.

1. **Aftermath's placement (needs one press).** Press the Aftermath story card's button. After about ten seconds, read the world positions of the four terminals, three crates, door and entrance token, and compare them with the D3 table (within about 0.4 of a square). This settles the turn convention for every map at once. Then Clear Map, or reload the save.
2. **The three agenda maps** (Breaking Point, Impounded, Means of Production): their half-turn ambiguity, by the same reading.
3. **A hero sheet's rotation after `Sort`.** Read its z rotation after the layout; `isFlipped` needs about 0 or about 180.
4. **`card.getTable('Details')` after a draw.** Read it from a drawn deployment card; it should show the shared-row behaviour from A10.
5. **The trackers after a save and load.** Read `getThreat()`, `getRound()` and `getThreatLevel()`, save and reload, and read again, to confirm the Dice Tower restores them.
6. **The campaign log's fields.** With the Core log out of its bag, read `getTable('ref_buttonData')` and match each index to the printed field by position.
7. **The chat hook.** In a seat, type "help" and see whether the mod's handler raises an error (it should) and whether the message reaches Buddy's chat events (today it shouldn't).
8. **Luke Skywalker's attack dice**, from his card image in the mod.
9. **The figure models' size against each map's square** (3.3 to 6.0 units), so Buddy's 0.45-square reading tolerance holds for the mod's figures.
