-- Horrified (Universal Monsters) rules logic, test-first from tts/horrified/rules-coverage.md.
-- Numbers in the comments are the rule numbers there. Positions marked "small board" use the original test board:
-- A-B-C-D in a line, bridge E joining D to F, water W joined to C and F by water paths only, and a Hospital off A.
dofile('tts/horrified/data.lua')
dofile('tts/horrified/rules.lua')
local H = Horrified
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function ok(r, why, label) assert(r, (label or 'action')..' should be allowed: '..tostring(why)) end
local function no(r, why, label) assert(not r, (label or 'action')..' should be refused') end
local function has(list, v) for _,x in ipairs(list) do if x==v then return true end end return false end

local SMALL = {
  spaces = {A={kind='place'}, B={kind='place'}, C={kind='place'}, D={kind='place'}, E={kind='bridge'}, F={kind='place'}, W={kind='water'}, Hospital={kind='place'}},
  paths = {{'A','B'},{'B','C'},{'C','D'},{'D','E'},{'E','F'},{'A','Hospital'}},
  waterPaths = {{'W','C'},{'W','F'}},
}
local function item(name, colour, strength, place) return {name=name, colour=colour, strength=strength, place=place or 'Barn'} end
local R4, R3, R5, R6 = item('Pitchfork','red',4), item('Knife','red',3), item('Torch','red',5), item('Rifle','red',6)
local Y2, Y3, Y4, Y6 = item('Garlic','yellow',2), item('Charm','yellow',3), item('Crucifix','yellow',4), item('Relic','yellow',6)
local B1, B2, B3 = item('Kite','blue',1), item('Experiment','blue',2), item('Research','blue',3)
-- A game with no shuffling and no starting Items unless asked; dice and choices are scripted per test.
local function game(o) o.shuffle = false; o.startItems = o.startItems or 0; o.perkDeck = o.perkDeck or {10901,10903,10905,10910,10908,10918,10913,10914}; return H.new(o) end
local function blanks(n) local t = {} for i=1,n do t[i]='blank' end return t end
local quiet = {roll=blanks}
local function ids(list) local t = {} for i,v in ipairs(list) do t[i]=v end return t end
local function heroItems(s, i) return ids(s.heroes[i].items) end

-- Setup -------------------------------------------------------------------------------------------------------
do
  local s = H.new{heroes={'archaeologist','mayor','courier'}, monsters={'dracula','creature'}, seed=7}
  eq(s.phase, 'hero'); eq(s.turn, 1); eq(s.actions, 4); eq(s.terror, 0); eq(s.frenzy, 'dracula', 'lowest Frenzy Order starts Frenzied')
  eq(s.heroes[1].space, 'Docks'); eq(s.heroes[2].space, 'Theatre'); eq(s.heroes[3].space, 'Shop')
  eq(s.monsters.dracula.space, 'Crypt'); eq(s.monsters.creature.space, 'Lagoon'); eq(s.monsters.mummy, nil, 'only chosen Monsters are in the game')
  for _,place in ipairs({'Crypt','Dungeon','Graveyard','Cave'}) do assert(s.coffins[place], 'a coffin at '..place) end
  eq(s.boat, 1, 'the boat starts on Start')
  eq(#s.monsterDeck, 30); eq(#s.perkDeck, 17, 'three Perks dealt'); for i=1,3 do eq(#s.heroes[i].perks, 1) end
  local onBoard = 0; for _,list in pairs(s.at) do onBoard = onBoard+#list end
  eq(onBoard, 0, 'no Items without an item list')
  local s2 = H.new{heroes={'scientist','professor'}, monsters={'frankenstein','mummy','wolfman','invisibleman'}, items=(function() local t={} for i=1,60 do t[i]=item('Thing'..i, ({'red','blue','yellow'})[i%3+1], i%5+1, ({'Barn','Inn','Docks'})[i%3+1]) end return t end)(), seed=3}
  local placed = 0; for _,list in pairs(s2.at) do placed = placed+#list end
  eq(placed, 12, '12 Items drawn and placed'); eq(#s2.bag, 48)
  eq(s2.monsters.frankenstein.space, 'Graveyard'); eq(s2.monsters.bride.space, 'Dungeon', 'Frankenstein brings the Bride')
  eq(s2.frenzy, 'mummy'); eq(s2.humanity.frankenstein, 0); eq(s2.humanity.bride, 0)
  eq(s2.monsters.wolfman.space, 'Mansion'); eq(s2.monsters.invisibleman.space, 'Inn'); eq(s2.monsters.mummy.space, 'Museum')
  -- Scarabs: 1-3 on spots 4-6, 4-6 on spots 1-3, centre empty, all face up.
  eq(s2.tablet.centre, nil)
  for spot=1,6 do local sc = s2.tablet[tostring(spot)]; assert(sc and sc.up, 'scarab on spot '..spot); if spot<=3 then assert(sc.n>=4, 'high scarab on a low spot') else assert(sc.n<=3, 'low scarab on a high spot') end end
  local okFive = pcall(H.new, {heroes={'a','b','c','d','e','f'}, monsters={'dracula'}}); assert(not okFive, 'at most five heroes')
end

-- Turn structure ----------------------------------------------------------------------------------------------
do -- 1. Action count
  local s = game{board=SMALL, heroes={'explorer'}, monsters={'dracula'}, at={heroes={'A'}, monsters={dracula='D'}}}
  eq(s.actions, 3)
  ok(H.act(s, {type='move', to='B'})); ok(H.act(s, {type='move', to='C'})); ok(H.act(s, {type='move', to='B'}))
  no(H.act(s, {type='move', to='A'}), nil, 'a fourth action')
  eq(s.heroes[1].space, 'B')
end
do -- 2. Repeat and order
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, at={heroes={'A'}, monsters={dracula='F'}}, boardItems={B={R4}, C={Y2}}}
  ok(H.act(s, {type='move', to='B'})); ok(H.act(s, {type='move', to='C'})); ok(H.act(s, {type='pickup'}))
  ok(H.act(s, {type='move', to='B'})); ok(H.act(s, {type='pickup'}))
  eq(#s.heroes[1].items, 2); eq(s.actions, 0)
end
do -- 3. Turn order, and 4. Perks cost nothing, anyone may play them, never in a Monster Phase
  local s = game{heroes={'archaeologist','mayor','professor'}, monsters={'invisibleman'}, monsterDeck={10813, 10823}}
  ok(H.act(s, {type='end'})); eq(s.phase, 'monster')
  no(H.playPerk(s, 3, 1, {}), nil, 'a Perk in the Monster Phase')
  ok(H.monsterPhase(s, quiet)); eq(s.turn, 2); eq(s.phase, 'hero'); eq(s.actions, 5)
  local perk = s.heroes[3].perks[1]; eq(H.perkOf(perk), 'rush')
  ok(H.playPerk(s, 3, 1, {hero=3, path={'Church','South Junction'}})); eq(s.heroes[3].space, 'South Junction'); eq(s.actions, 5, 'no action spent')
  eq(#s.heroes[3].perks, 0); assert(has(s.perkDiscard, perk), 'the Perk goes to the face-up discard')
end

-- Hero actions ------------------------------------------------------------------------------------------------
do -- 5. Move along paths, with Villagers (small board)
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, at={heroes={'B'}, monsters={dracula='F'}, villagers={Renfield='B'}}}
  no(H.act(s, {type='move', to='D'}), nil, 'two spaces in one move')
  ok(H.act(s, {type='move', to='C', with={'Renfield'}})); eq(s.heroes[1].space, 'C'); eq(s.villagers.Renfield, 'C')
  ok(H.act(s, {type='move', to='D'})); eq(s.villagers.Renfield, 'C', 'Villagers only come when taken')
end
do -- 6. No water for Heroes and Villagers (small board)
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, at={heroes={'C'}, monsters={dracula='A'}}}
  no(H.act(s, {type='move', to='W'}), nil, 'a Hero into water')
  ok(H.act(s, {type='move', to='D'})); ok(H.act(s, {type='move', to='E'})); ok(H.act(s, {type='move', to='F'}))
end
do -- 7. Guide
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, at={heroes={'B'}, monsters={dracula='F'}, villagers={Maria='A'}}}
  no(H.act(s, {type='guide', villager='Maria', to='C'}), nil, 'guiding two spaces')
  ok(H.act(s, {type='guide', villager='Maria', to='B'})); eq(s.villagers.Maria, 'B')
  ok(H.act(s, {type='guide', villager='Maria', to='C'})); eq(s.villagers.Maria, 'C')
  s.villagers.Maria = 'C'; s.heroes[1].space = 'D'
  no(H.act(s, {type='guide', villager='Maria', to='W'}), nil, 'guiding into water')
end
do -- 8. Pick up and share
  local s = game{board=SMALL, heroes={'mayor','professor'}, monsters={'dracula'}, at={heroes={'B','B'}, monsters={dracula='F'}}, boardItems={B={R4,Y2}}}
  ok(H.act(s, {type='pickup'})); eq(#s.heroes[1].items, 2); eq(#(s.at.B or {}), 0); eq(s.actions, 4, 'one action for any number')
  local give = s.heroes[1].items[1]
  ok(H.act(s, {type='share', from=1, to=2, items={give}})); eq(#s.heroes[2].items, 1); eq(s.heroes[2].items[1], give)
  s.heroes[2].space = 'C'
  no(H.act(s, {type='share', from=1, to=2, items={s.heroes[1].items[1]}}), nil, 'sharing with a Hero elsewhere')
end
do -- 9. Safe place
  local s = game{heroes={'mayor','professor'}, monsters={'dracula'}, at={heroes={'Church','Hospital'}, villagers={Renfield='Church'}}}
  ok(H.act(s, {type='guide', villager='Renfield', to='Hospital'}))
  eq(s.villagers.Renfield, nil, 'Renfield leaves the board'); eq(#s.heroes[1].perks, 2, 'the current player draws a Perk')
end
do -- 10. Special actions
  local s = game{heroes={'professor','inspector','explorer','courier','archaeologist'}, monsters={'dracula','creature'}, at={heroes={'Church','Precinct','Camp','Shop','Docks'}, villagers={Maria='Church'}}, boardItems={Tower={R4,B1}}}
  ok(H.act(s, {type='special', villager='Maria', to='South Junction'})); eq(s.villagers.Maria, 'South Junction'); eq(s.actions, 3)
  no(H.act(s, {type='special', villager='Maria', to='Abbey'}), nil, 'the Professor moves one space only')
  s.turn = 2; s.actions = 4
  no(H.act(s, {type='special', to='Lagoon'}), nil, 'the Inspector into water'); no(H.act(s, {type='special', to='Inn'}), nil, 'the Inspector to a place without a Monster')
  ok(H.act(s, {type='special', to='Crypt'})); eq(s.heroes[2].space, 'Crypt')
  s.turn = 3; s.actions = 3
  no(H.act(s, {type='special', to='River'}), nil, 'the Explorer into water'); ok(H.act(s, {type='special', to='Institute'})); eq(s.heroes[3].space, 'Institute')
  s.turn = 4; s.actions = 4
  no(H.act(s, {type='special', to='Barn'}), nil, 'the Courier to a space without a Hero'); ok(H.act(s, {type='special', to='Institute'})); eq(s.heroes[4].space, 'Institute')
  s.turn = 5; s.actions = 4
  ok(H.act(s, {type='special', from='Tower'})); eq(#s.heroes[5].items, 2, 'the Archaeologist picks up from next door')
  s.heroes[1].space = 'Tower'; s.heroes[1].items = {}
  no(H.act(s, {type='special', from='Barn'}), nil, 'not from a space that is not next door')
  local m = game{heroes={'mayor'}, monsters={'dracula'}}; no(H.act(m, {type='special', to='Barn'}), nil, 'the Mayor has no special action')
  -- The Scientist adds 1 to each Item he uses and spends no action doing so: red 3 + red 2 smash a coffin.
  local sc = game{heroes={'scientist'}, monsters={'dracula'}, at={heroes={'Cave'}}, heroItems={{R3, item('Axe','red',2)}}}
  ok(H.act(sc, {type='advance', monster='dracula', items=heroItems(sc,1)})); eq(sc.coffins.Cave, nil); eq(sc.actions, 3)
end
do -- 11. Asking permission
  local s = game{heroes={'professor','mayor'}, monsters={'dracula'}, at={heroes={'Church','Shop'}}}
  no(H.act(s, {type='special', hero=2, to='South Junction'}), nil, 'moving another player\'s Hero without their yes')
  ok(H.act(s, {type='special', hero=2, to='South Junction', consent=true})); eq(s.heroes[2].space, 'South Junction')
end

-- Items -------------------------------------------------------------------------------------------------------
do -- 12. Single and wide slots
  local s = game{heroes={'mayor'}, monsters={'dracula','creature'}, at={heroes={'Cave'}}, heroItems={{R4, R3, B1, B2}}}
  local mine = heroItems(s,1)
  no(H.act(s, {type='advance', monster='dracula', items={mine[1]}}), nil, 'red 4 alone does not reach 6')
  ok(H.act(s, {type='advance', monster='dracula', items={mine[1], mine[2]}}), nil, 'red 4 + red 3 in one Advance'); eq(s.smashed, 1)
  s.heroes[1].space = 'Camp'
  no(H.act(s, {type='advance', monster='creature', items={mine[3], mine[4]}}), nil, 'two Items on the boat at once')
end
do -- 13. Spent Items go to the discard, except Invisible Man and Wolf Man task Items
  local s = game{heroes={'mayor'}, monsters={'dracula','wolfman','invisibleman'}, at={heroes={'Cave'}}, heroItems={{R4, R3, B2, item('Torch','red',5,'Barn')}}}
  local mine = heroItems(s,1)
  ok(H.act(s, {type='advance', monster='dracula', items={mine[1], mine[2]}})); eq(#s.discard, 2)
  s.heroes[1].space = 'Laboratory'; ok(H.act(s, {type='advance', monster='wolfman', item=mine[3]})); eq(#s.discard, 2, 'the Wolf Man Item stays on his mat')
  s.heroes[1].space = 'Precinct'; ok(H.act(s, {type='advance', monster='invisibleman', item=mine[4]})); eq(s.evidence.Barn, mine[4]); eq(#s.discard, 2)
end
do -- 14. Empty bag: the discard goes back in
  local s = game{heroes={'mayor'}, monsters={'invisibleman'}, monsterDeck={10801}}
  for i=1,5 do local id = H.addItem(s, item('Old'..i, 'red', 1, 'Barn')); s.discard[#s.discard+1] = id end
  eq(#s.bag, 0)
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(#(s.at.Barn or {}), 2, 'two drawn and placed'); eq(#s.bag, 3); eq(#s.discard, 0)
end

-- Monster Phase -----------------------------------------------------------------------------------------------
local function kinds(s) local t = {} for _,e in ipairs(s.lastLog) do t[#t+1] = e.kind end return table.concat(t, ',') end
do -- 15. Card order: Items, event, strike
  local s = game{heroes={'mayor'}, monsters={'frankenstein'}, monsterDeck={10808}, items={R4, R3, Y2}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  local k = kinds(s); assert(string.find(k, '^draw,item,item,item,event,strike'), 'order was '..k)
  eq(s.villagers.Maria, 'Barn')
end
do -- 16. Absent Monster: the event is skipped, the strike still happens
  local s = game{heroes={'mayor'}, monsters={'dracula'}, monsterDeck={10815}, at={heroes={'Theatre'}}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.soul, nil, 'no Soul sign without the Mummy'); assert(string.find(kinds(s), 'strike'), 'Dracula still strikes')
end
do -- 17. The event Monster does not strike unless Frenzied (no printed card does this; a made-up card tests it)
  local card = {items=0, event='dracula-sunrise', strike={'dracula','frenzy'}, move=1, dice=1}
  local s = game{heroes={'mayor'}, monsters={'dracula','creature'}, monsterDeck={1}, cards={[1]=card}}
  s.frenzy = 'creature'
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  local strikes = {}; for _,e in ipairs(s.lastLog) do if e.kind=='strike' then strikes[#strikes+1] = e.monster end end
  eq(table.concat(strikes, ','), 'creature', 'only the Frenzied Creature strikes')
  local s2 = game{heroes={'mayor'}, monsters={'dracula','creature'}, monsterDeck={1}, cards={[1]=card}}
  ok(H.act(s2, {type='end'})); ok(H.monsterPhase(s2, quiet))
  strikes = {}; for _,e in ipairs(s2.lastLog) do if e.kind=='strike' then strikes[#strikes+1] = e.monster end end
  eq(table.concat(strikes, ','), 'dracula', 'Frenzied Dracula strikes once, through the Frenzy symbol')
end
do -- 18. Frenzy symbol: Dracula then fire, Dracula Frenzied, strikes twice
  local s = game{heroes={'mayor'}, monsters={'dracula'}, monsterDeck={10809}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  local n = 0; for _,e in ipairs(s.lastLog) do if e.kind=='strike' and e.monster=='dracula' then n = n+1 end end
  eq(n, 2)
end
local function strikeCard(monster, move, dice) return {items=0, strike={monster}, move=move, dice=dice} end
do -- 19. Move towards the nearest person and stop on arrival (small board)
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',3,1)}, at={heroes={'D'}, monsters={dracula='A'}, villagers={Maria='C'}}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.monsters.dracula.space, 'C')
end
do -- 20. A Hero before a Villager at equal distance (small board)
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'A'}, monsters={dracula='B'}, villagers={Maria='C'}}}
  local function last(kind, options) return options[#options] end -- would pick the Villager if she were offered
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=blanks, choose=last})); eq(s.monsters.dracula.space, 'A')
end
do -- 21. Already with someone: no move. 22. Nobody there: no dice.
  local rolled = 0
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',3,2)}, at={heroes={'F'}, monsters={dracula='B'}, villagers={Maria='B'}}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=function(n) rolled = rolled+1; return blanks(n) end})); eq(s.monsters.dracula.space, 'B')
  eq(rolled, 1)
  rolled = 0
  local s2 = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,2)}, at={heroes={'F'}, monsters={dracula='A'}}}
  ok(H.act(s2, {type='end'})); ok(H.monsterPhase(s2, {roll=function(n) rolled = rolled+1; return blanks(n) end}))
  eq(s2.monsters.dracula.space, 'B'); eq(rolled, 0, 'no dice when the Monster ends alone')
end
do -- 23. Attack target: a Hero before a Villager; between Heroes the current player chooses before rolling
  local asked
  local s = game{board=SMALL, heroes={'mayor','professor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'B','B'}, monsters={dracula='B'}, villagers={Maria='B'}}}
  ok(H.act(s, {type='end'}))
  ok(H.monsterPhase(s, {roll=function(n) return {'hit'} end, choose=function(kind, options) if kind=='target' then asked = #options; return options[2] end; return options[1] end}))
  eq(asked, 2, 'only the two Heroes are offered'); eq(s.villagers.Maria, 'B', 'the Villager is not attacked')
  local beaten; for _,e in ipairs(s.lastLog) do if e.kind=='hero-defeated' then beaten = e.hero end end
  eq(beaten, 2, 'the chosen Hero, with no Items, is defeated'); eq(s.terror, 1)
  eq(s.heroes[2].space, 'Hospital', 'and, it being their turn next, is back at the Hospital')
end
do -- 24. Water counts only for the Creature (small board)
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula','creature'}, monsterDeck={1,2}, cards={[1]=strikeCard('creature',1,1), [2]=strikeCard('dracula',1,1)}, at={heroes={'F'}, monsters={creature='C', dracula='C'}}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.monsters.creature.space, 'W', 'the Creature swims')
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.monsters.dracula.space, 'D', 'Dracula walks round by the bridge')
end

-- Hits, Terror and the end ------------------------------------------------------------------------------------
do -- 25. Blocking hits, then a later hit defeats. 26. A defeated Hero comes back at the Hospital.
  local cards = {[1]={items=0, strike={'dracula','frenzy'}, move=1, dice=2}}
  local s = game{heroes={'mayor','professor'}, monsters={'dracula','creature'}, monsterDeck={1,10801}, cards=cards, at={heroes={'Crypt','Church'}}, heroItems={{R4,Y2}}}
  s.frenzy = 'dracula'
  local rolls = {{'hit','hit'}, {'hit','blank'}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=function(n) return table.remove(rolls, 1) end}))
  eq(#s.heroes[1].items, 0, 'two Items discarded for two hits'); eq(#s.discard, 2)
  eq(s.heroes[1].space, nil, 'the third hit defeats him'); eq(s.terror, 1); eq(#s.heroes[1].perks, 1, 'keeps his Perks')
  eq(s.turn, 2)
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.turn, 1); eq(s.heroes[1].space, 'Hospital', 'back at the Hospital'); eq(s.actions, 5, 'with a full turn')
end
do -- 25. The player may choose which Items to discard for a hit.
  local s = game{heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'Crypt'}}, heroItems={{R4, Y2, B1}}}
  local keep = heroItems(s,1)
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=function() return {'hit'} end, choose=function(kind, options) if kind=='block' then return {keep[1]} end return options[1] end}))
  eq(#s.heroes[1].items, 2); eq(s.discard[1], keep[1], 'the chosen Item, not the weakest')
end
do -- 27. A Villager hit is defeated at once
  local s = game{board=SMALL, heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'F'}, monsters={dracula='B'}, villagers={Maria='B'}}, heroItems={{R4}}}
  local before = s.terror
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=function() return {'hit'} end}))
  eq(s.villagers.Maria, nil); eq(s.terror, before+1); eq(#s.heroes[1].items, 1, 'a Hero cannot spend Items to save a Villager')
end
do -- 28. Terror loss
  local s = game{heroes={'mayor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'Crypt'}}}
  s.terror = 6
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, {roll=function() return {'hit'} end}))
  eq(s.phase, 'lost'); eq(s.reason, 'terror')
end
do -- 29. Out of time: one more Hero Phase after the last card, then the next draw loses
  local s = game{heroes={'mayor','professor'}, monsters={'invisibleman'}, monsterDeck={10813}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(#s.monsterDeck, 0)
  eq(s.phase, 'hero', 'a final Hero Phase'); ok(H.act(s, {type='move', to='Church'}))
  ok(H.act(s, {type='end'})); H.monsterPhase(s, quiet)
  eq(s.phase, 'lost'); eq(s.reason, 'time')
end
do -- 30. Win at once when the last Monster is defeated
  local s = game{heroes={'mayor'}, monsters={'dracula'}, at={heroes={'Crypt'}}, heroItems={{Y6}}}
  s.coffins = {}; s.smashed = 4
  ok(H.act(s, {type='defeat', monster='dracula', items=heroItems(s,1)}))
  eq(s.phase, 'won'); no(H.act(s, {type='move', to='Abbey'}), nil, 'nothing after the end')
end
do -- 31. Solo
  local s = H.new{heroes={'mayor'}, monsters={'dracula'}, shuffle=false, startItems=0, perkDeck={10909, 10911, 10905}}
  eq(s.terror, 3); eq(H.perkOf(s.heroes[1].perks[1]), 'rush', 'Perks needing two players are redrawn')
  local okCourier = pcall(H.new, {heroes={'courier'}, monsters={'dracula'}}); assert(not okCourier, 'no Courier alone')
end

-- Frenzy and defeat -------------------------------------------------------------------------------------------
do -- 32. Passing the Frenzy marker
  local s = game{heroes={'mayor'}, monsters={'dracula','creature','invisibleman'}}
  s.frenzy = 'creature'; H.passFrenzy(s); eq(s.frenzy, 'invisibleman')
  H.passFrenzy(s); eq(s.frenzy, 'dracula', 'wraps round to the lowest')
  local one = game{heroes={'mayor'}, monsters={'dracula'}}; H.passFrenzy(one); eq(one.frenzy, 'dracula', 'stays with one Monster')
  local fb = game{heroes={'mayor'}, monsters={'dracula','frankenstein'}}; H.passFrenzy(fb); eq(fb.frenzy, 'frankenstein', 'never the Bride')
  H.passFrenzy(fb); eq(fb.frenzy, 'dracula')
  -- An event passes it: the "on the move" card.
  local ev = game{heroes={'mayor'}, monsters={'dracula','creature'}, monsterDeck={10800}}
  ok(H.act(ev, {type='end'})); ok(H.monsterPhase(ev, quiet)); eq(ev.frenzy, 'creature')
end
do -- 33. A defeated Monster leaves: the marker passes on, its events and strikes are ignored
  local s = game{heroes={'mayor'}, monsters={'dracula','creature'}, monsterDeck={10817}, at={heroes={'Crypt'}}, heroItems={{Y6}}}
  s.coffins = {}; s.smashed = 4
  ok(H.act(s, {type='defeat', monster='dracula', items=heroItems(s,1)}))
  eq(s.monsters.dracula.defeated, true); eq(s.frenzy, 'creature'); eq(s.monsters.dracula.space, nil)
  s.heroes[1].space = 'Abbey'
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.monsters.dracula.space, nil, 'his Sunrise event is ignored')
end

-- Monster tasks, defeats and powers ---------------------------------------------------------------------------
do -- 34. Dracula
  local s = game{heroes={'mayor','professor'}, monsters={'dracula'}, at={heroes={'Cave','Hospital'}}, heroItems={{R6, Y6}}}
  local mine = heroItems(s,1)
  no(H.act(s, {type='advance', monster='dracula', items={mine[2]}}), nil, 'yellow does not smash coffins')
  ok(H.act(s, {type='advance', monster='dracula', items={mine[1]}})); eq(s.smashed, 1); eq(s.coffins.Cave, nil)
  s.heroes[1].space = 'Crypt'
  no(H.act(s, {type='defeat', monster='dracula', items={mine[2]}}), nil, 'defeat with coffins left')
  s.coffins = {}; s.smashed = 4
  ok(H.act(s, {type='defeat', monster='dracula', items={mine[2]}})); eq(s.monsters.dracula.defeated, true)
  -- Power: the current player's Hero is put in Dracula's space.
  local p = game{heroes={'mayor','professor'}, monsters={'dracula'}, monsterDeck={1}, cards={[1]=strikeCard('dracula',1,1)}, at={heroes={'Hospital','Crypt'}}, heroItems={{}, {R4}}}
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power'} end}))
  eq(p.heroes[1].space, 'Crypt', 'charmed to Dracula')
end
do -- 35. Mummy
  local s = game{heroes={'mayor'}, monsters={'mummy'}, at={heroes={'Museum'}}, heroItems={{Y4, R6, item('Shovel','red',3)}},
    scarabs={['1']={n=1,up=false}, centre={n=2,up=false}, ['2']={n=3,up=true}, ['4']={n=4,up=true}, ['5']={n=5,up=true}, ['6']={n=6,up=true}}}
  local mine = heroItems(s,1)
  no(H.act(s, {type='advance', monster='mummy', item=mine[1], moves={{slide={'centre','2'}}}}), nil, 'a face-down scarab cannot slide')
  no(H.act(s, {type='advance', monster='mummy', item=mine[1], moves={{flip='centre'},{flip='1'},{slide={'2','3'}},{slide={'centre','2'}},{flip='4'}}}), nil, 'five moves from a 4')
  ok(H.act(s, {type='advance', monster='mummy', item=mine[1], moves={{flip='centre'},{flip='1'},{slide={'2','3'}},{slide={'centre','2'}}}}))
  for spot=1,6 do local sc = s.tablet[tostring(spot)]; eq(sc.n, spot); assert(sc.up) end
  no(H.act(s, {type='defeat', monster='mummy', items={mine[3]}}), nil, 'red 3 is not 9')
  ok(H.act(s, {type='defeat', monster='mummy', items={mine[2], mine[3]}})); eq(s.monsters.mummy.defeated, true)
  -- Power turns the lowest face-up scarab down, once per Power.
  local p = game{heroes={'mayor'}, monsters={'mummy'}, monsterDeck={1}, cards={[1]=strikeCard('mummy',1,2)}, at={heroes={'Museum'}}, heroItems={{R4,R3}}}
  for spot=1,6 do p.tablet[tostring(spot)] = {n=spot, up=true} end
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power','power'} end}))
  eq(p.tablet['1'].up, false); eq(p.tablet['2'].up, false); eq(p.tablet['3'].up, true)
  -- First Mummy event: the current player takes the Soul sign and is drawn 3 spaces towards him.
  local e = game{heroes={'mayor','professor'}, monsters={'mummy'}, monsterDeck={10815}, at={heroes={'Tower','Hospital'}}}
  ok(H.act(e, {type='end'})); ok(H.monsterPhase(e, quiet))
  eq(e.soul, 1); eq(e.heroes[1].space, 'Shop', 'Tower, Theatre, East Bridge, Shop')
end
do -- 36. Frankenstein and the Bride
  local s = game{heroes={'mayor','professor'}, monsters={'frankenstein'}, at={heroes={'Graveyard','Hospital'}}, heroItems={{Y3, B2, Y4, Y6, B3, B3}}}
  local mine = heroItems(s,1)
  no(H.act(s, {type='advance', monster='frankenstein', item=mine[2]}), nil, 'Frankenstein needs yellow')
  ok(H.act(s, {type='advance', monster='frankenstein', item=mine[1], path={'Church','South Junction','Shop'}}))
  eq(s.humanity.frankenstein, 3); eq(s.monsters.frankenstein.space, 'Shop')
  no(H.act(s, {type='advance', monster='frankenstein', item=mine[3], path={'East Bridge'}}), nil, 'the Hero must be in his space')
  -- Meeting before both targets: Terror up, back to Graveyard and Dungeon.
  s.monsters.bride.space = 'East Bridge'; s.heroes[1].space = 'East Bridge'
  ok(H.act(s, {type='advance', monster='bride', item=mine[2], path={'Shop'}}))
  eq(s.humanity.bride, 2); eq(s.terror, 1); eq(s.monsters.frankenstein.space, 'Graveyard'); eq(s.monsters.bride.space, 'Dungeon')
  -- Meeting after both targets: both defeated with no action.
  s.humanity.frankenstein = 11; s.humanity.bride = 6; s.heroes[1].space = 'Dungeon'
  ok(H.act(s, {type='advance', monster='bride', item=mine[5], path={'Tower','Theatre'}}))
  eq(s.humanity.bride, 9); eq(s.monsters.bride.space, 'Theatre'); eq(s.monsters.bride.defeated, nil)
  s.monsters.frankenstein.space = 'Barn'; s.heroes[1].space = 'Theatre'
  ok(H.act(s, {type='advance', monster='bride', item=mine[6], path={'Barn'}}))
  eq(s.monsters.frankenstein.defeated, true); eq(s.monsters.bride.defeated, true); eq(s.phase, 'won')
  -- Power: the Bride walks one space towards him per Power, after hits.
  local p = game{heroes={'mayor','professor'}, monsters={'frankenstein'}, monsterDeck={1}, cards={[1]=strikeCard('frankenstein',1,2)}, at={heroes={'Graveyard','Hospital'}}, heroItems={{R4,R3}}}
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power','power'} end}))
  eq(p.monsters.bride.space, 'Theatre', 'Dungeon, Tower, Theatre')
end
do -- 37. Creature
  local s = game{heroes={'mayor'}, monsters={'creature'}, at={heroes={'Camp'}}, heroItems={{B1, R4, B2, Y2, R6, B3, Y6}}}
  local mine = heroItems(s,1)
  ok(H.act(s, {type='advance', monster='creature', item=mine[1]})); eq(s.boat, 4, 'first blue cross')
  ok(H.act(s, {type='advance', monster='creature', item=mine[2]})); eq(s.boat, 5, 'next red after it')
  s.boat = 19
  ok(H.act(s, {type='advance', monster='creature', item=mine[3]})); eq(s.boat, 20, 'the Lair')
  s.heroes[1].space = 'Lagoon'
  s.monsters.creature.space = 'Abbey'; s.heroes[1].space = 'Abbey'
  no(H.act(s, {type='defeat', monster='creature', items={mine[5], mine[7]}}), nil, 'one of each colour is needed')
  ok(H.act(s, {type='defeat', monster='creature', items={mine[5], mine[6], mine[7]}})); eq(s.monsters.creature.defeated, true)
  -- Power moves the boat back one cross per Power, not past the start.
  local p = game{heroes={'mayor'}, monsters={'creature'}, monsterDeck={1}, cards={[1]=strikeCard('creature',1,2)}, at={heroes={'Abbey'}}, heroItems={{R4,R3}}}
  p.boat = 2
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power','power'} end})); eq(p.boat, 1)
end
do -- 38. Wolf Man
  local s = game{heroes={'mayor','professor'}, monsters={'wolfman'}, at={heroes={'Laboratory','Hospital'}}, heroItems={{B2, B2, B2, B1, B1, B3, B3, R6}}}
  local mine = heroItems(s,1)
  ok(H.act(s, {type='advance', monster='wolfman', item=mine[1]})); ok(H.act(s, {type='advance', monster='wolfman', item=mine[2]}), nil, 'there are two 2 spots')
  no(H.act(s, {type='advance', monster='wolfman', item=mine[3]}), nil, 'a third blue 2')
  s.actions = 5
  ok(H.act(s, {type='advance', monster='wolfman', item=mine[4]})); ok(H.act(s, {type='advance', monster='wolfman', item=mine[5]}))
  ok(H.act(s, {type='advance', monster='wolfman', item=mine[6]})); s.actions = 5
  eq(s.heroes[1].cure, nil); ok(H.act(s, {type='advance', monster='wolfman', item=mine[7]})); eq(s.heroes[1].cure, true, 'the sixth spot gives the Cure')
  s.monsters.wolfman.space = 'Laboratory'
  ok(H.act(s, {type='defeat', monster='wolfman', items={mine[8]}})); eq(s.monsters.wolfman.defeated, true); eq(s.heroes[1].cure, nil)
  -- Power: everyone in his space is hit once per Power; the one attacked takes the hits as well.
  local p = game{heroes={'mayor','professor'}, monsters={'wolfman'}, monsterDeck={1}, cards={[1]=strikeCard('wolfman',1,3)}, at={heroes={'Mansion','Mansion'}, villagers={Lucy='Mansion'}}, heroItems={{R4,R3,Y2,Y4}, {R5,B1}}}
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power','hit','hit'} end, choose=function(kind, options) return options[1] end}))
  eq(#p.heroes[1].items, 1, 'the attacked Hero blocks three'); eq(#p.heroes[2].items, 1, 'the other Hero blocks one'); eq(p.villagers.Lucy, nil, 'the Villager is hit')
  -- First Wolf Man event: the current player takes the Hunted emblem and he runs towards that Hero.
  local e = game{heroes={'mayor','professor'}, monsters={'wolfman'}, monsterDeck={10802}, at={heroes={'Theatre','Hospital'}}}
  ok(H.act(e, {type='end'})); ok(H.monsterPhase(e, quiet)); eq(e.hunted, 1); eq(e.monsters.wolfman.space, 'Theatre', 'Mansion, West Bridge, North Junction, Theatre')
end
do -- 39. Invisible Man
  local s = game{heroes={'mayor'}, monsters={'invisibleman'}, at={heroes={'Precinct'}},
    heroItems={{item('Torch','red',5,'Barn'), item('Pitchfork','red',4,'Barn'), item('Wine','yellow',1,'Church'), item('Garlic','yellow',2,'Inn'), item('Rifle','red',6,'Mansion'), item('Camera','blue',2,'Laboratory'), item('Analysis','blue',2,'Institute'), item('Rapier','red',5,'Theatre')}}}
  local mine = heroItems(s,1)
  ok(H.act(s, {type='advance', monster='invisibleman', item=mine[1]})); eq(s.evidence.Barn, mine[1])
  no(H.act(s, {type='advance', monster='invisibleman', item=mine[2]}), nil, 'a second Barn Item'); no(H.act(s, {type='advance', monster='invisibleman', item=mine[3]}), nil, 'no Church spot')
  for i=4,7 do s.actions = 5; ok(H.act(s, {type='advance', monster='invisibleman', item=mine[i]})) end
  s.monsters.invisibleman.space = 'Precinct'; s.actions = 5
  no(H.act(s, {type='defeat', monster='invisibleman', items={mine[8]}}), nil, 'red 5 is not 9')
  ok(H.act(s, {type='defeat', monster='invisibleman', items={mine[8], mine[2]}})); eq(s.monsters.invisibleman.defeated, true)
  eq(#s.discard, 7, 'his mat Items go to the discard with the spent ones')
  -- Power: after hits he moves 2 spaces towards the nearest Villager per Power.
  local p = game{heroes={'mayor'}, monsters={'invisibleman'}, monsterDeck={1}, cards={[1]=strikeCard('invisibleman',1,1)}, at={heroes={'Inn'}, villagers={Fritz='Tower'}}, heroItems={{R4}}}
  ok(H.act(p, {type='end'})); ok(H.monsterPhase(p, {roll=function() return {'power'} end})); eq(p.monsters.invisibleman.space, 'Theatre')
  local none = game{heroes={'mayor'}, monsters={'invisibleman'}, monsterDeck={1}, cards={[1]=strikeCard('invisibleman',1,1)}, at={heroes={'Inn'}}, heroItems={{R4}}}
  ok(H.act(none, {type='end'})); ok(H.monsterPhase(none, {roll=function() return {'power'} end})); eq(none.monsters.invisibleman.space, 'Inn', 'nothing with no Villagers')
end

-- 40. Every card ------------------------------------------------------------------------------------------------
do -- Events read from the cards
  local s = game{heroes={'mayor','professor'}, monsters={'dracula','invisibleman','creature'}, monsterDeck={10816, 10825, 10817, 10807, 10827, 10800}, at={heroes={'Abbey','Hospital'}, villagers={Maria='Crypt'}}, boardItems={Barn={R4,R3}, Inn={Y2}}}
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.villagers.Maria, 'Crypt', 'gaze: Maria was already with Dracula, nobody moves')
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.monsters.dracula.space, 'Hospital', 'bat: Dracula joins the current player\'s Hero (the Professor)')
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.monsters.dracula.space, 'Crypt', 'sunrise')
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.monsters.invisibleman.space, 'Barn', 'thief: the place with the most Items'); eq(#(s.at.Barn or {}), 0); eq(#s.discard, 2)
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.monsters.creature.space, 'River', 'retreat')
  s.villagers.Renfield = 'Church'
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet))
  eq(s.villagers.Renfield, nil, 'on the move: Renfield steps into the Hospital and is safe'); eq(#s.heroes[2].perks, 2, 'the current player draws a Perk')
end
do -- Every Monster card resolves from a full five-hero game with all Monsters
  for id=10800,10829 do
    local s = H.new{heroes={'archaeologist','mayor','professor','inspector','scientist'}, monsters={'dracula','mummy','frankenstein','creature','wolfman','invisibleman'}, shuffle=false, monsterDeck={id}, seed=id,
      items=(function() local t={} for i=1,60 do t[i]=item('Thing'..i, ({'red','blue','yellow'})[i%3+1], i%5+1, ({'Barn','Inn','Docks','Shop','Camp'})[i%5+1]) end return t end)()}
    ok(H.act(s, {type='end'})); local r, why = H.monsterPhase(s, {}); ok(r, why, 'card '..id)
    assert(s.phase=='hero' or s.phase=='lost', 'card '..id..' leaves a playable state')
  end
end
do -- Perks
  local s = game{heroes={'mayor','professor'}, monsters={'dracula','creature','frankenstein'}, at={heroes={'Theatre','Hospital'}}, items={R4,R3,Y2,Y3,B1}, perkDeck={10900,10902,10904,10907,10909,10911,10915,10918,10910,10912,10914,10917}}
  local function give(card) local h = s.heroes[1]; h.perks = {card}; return 1 end
  ok(H.playPerk(s, 1, give(10900), {})); eq(s.skipMonster, true); local placed = 0; for _,l in pairs(s.at) do placed = placed+#l end; eq(placed, 2, 'dawn places 2 Items')
  ok(H.act(s, {type='end'})); ok(H.monsterPhase(s, quiet)); eq(s.turn, 2); eq(#s.monsterDeck, 30, 'dawn skipped the Monster Phase')
  s.turn = 1; s.actions = 5
  ok(H.playPerk(s, 1, give(10914), {})); eq(s.actions, 7, 'two more actions')
  no(H.playPerk(s, 1, give(10904), {place='River'}), nil, 'Dracula into water'); ok(H.playPerk(s, 1, give(10904), {place='Barn'})); eq(s.monsters.dracula.space, 'Barn')
  ok(H.playPerk(s, 1, give(10904), {move='creature', path={'Abbey'}})); eq(s.monsters.creature.space, 'Abbey', 'or move any Monster')
  ok(H.playPerk(s, 1, give(10917), {place='Waterfront'})); eq(s.monsters.creature.space, 'Waterfront', 'the Creature may be put in water')
  ok(H.playPerk(s, 1, give(10907), {who='bride', place='Inn'})); eq(s.monsters.bride.space, 'Inn')
  no(H.playPerk(s, 1, give(10902), {place='Inn'}), nil, 'no Invisible Man in this game')
  ok(H.playPerk(s, 1, give(10918), {paths={dracula={'Theatre'}, creature={'East Bridge','Theatre'}}})); eq(s.monsters.creature.space, 'Theatre')
  s.heroes[1].items = {H.addItem(s, R4)}
  no(H.playPerk(s, 1, give(10909), {from=2, to=1, items={}}), nil, 'nothing to hand over')
  ok(H.playPerk(s, 1, give(10909), {from=1, to=2, items=ids(s.heroes[1].items)})); eq(#s.heroes[2].items, 1, 'delivery anywhere')
  ok(H.playPerk(s, 1, give(10911), {space='Hospital', heroes={1}})); eq(s.heroes[1].space, 'Hospital', 'gather')
  ok(H.playPerk(s, 1, give(10910), {paths={[1]={'Church','South Junction'}, [2]={'Church'}}, consent=true})); eq(s.heroes[2].space, 'Church')
  no(H.playPerk(s, 1, give(10910), {paths={[1]={'Shop','Laboratory','Institute'}}}), nil, 'hurry is two spaces')
  local before = #s.bag; ok(H.playPerk(s, 1, give(10912), {})); eq(#s.bag, before-2, 'overstock: one Item per player')
end

-- The Mummy's tablet can be solved from every legal start (scarabs 1-3 on spots 4-6, 4-6 on spots 1-3, centre
-- empty). A misread groove (the centre joined only to spots 2 and 5) left most starts unsolvable.
do
  local spots = HorrifiedData.tablet.spots
  local adj = {}
  for _,sp in ipairs(spots) do adj[sp] = {} end
  for _,g in ipairs(HorrifiedData.tablet.grooves) do table.insert(adj[g[1]], g[2]); table.insert(adj[g[2]], g[1]) end
  for _,sp in ipairs({'1','2','3','4','5','6'}) do assert(has(adj.centre, sp), 'a groove from the centre to spot '..sp) end
  local index = {} for k,sp in ipairs(spots) do index[sp] = k end
  -- Every arrangement reachable from the solved tablet (moves are reversible, so this is what can reach it).
  local goal = {}
  for k,sp in ipairs(spots) do goal[k] = sp=='centre' and '-' or sp end
  local function key(t) return table.concat(t, ',') end
  local seen, queue = {[key(goal)]=0}, {goal}
  while #queue>0 do
    local t = table.remove(queue, 1)
    local hole for k,v in ipairs(t) do if v=='-' then hole = k end end
    for _,n in ipairs(adj[spots[hole]]) do
      local u = {} for k,v in ipairs(t) do u[k] = v end
      local j = index[n]; u[hole], u[j] = u[j], u[hole]
      local ku = key(u)
      if not seen[ku] then seen[ku] = seen[key(t)]+1; queue[#queue+1] = u end
    end
  end
  local function perms(list)
    if #list<=1 then return {list} end
    local out = {}
    for i=1,#list do
      local rest = {} for j=1,#list do if j~=i then rest[#rest+1] = list[j] end end
      for _,p in ipairs(perms(rest)) do local q = {list[i]} for _,x in ipairs(p) do q[#q+1] = x end out[#out+1] = q end
    end
    return out
  end
  local worst = 0
  for _,high in ipairs(perms({'4','5','6'})) do for _,low in ipairs(perms({'1','2','3'})) do
    local start = {}
    for k,sp in ipairs(spots) do
      local n = tonumber(sp)
      if not n then start[k] = '-' elseif n<=3 then start[k] = high[n] else start[k] = low[n-3] end
    end
    local d = seen[key(start)]
    assert(d, 'the tablet can be solved from '..key(start))
    if d>worst then worst = d end
  end end
  assert(worst<=20, 'no start needs more than 20 scarab moves (worst '..worst..')')
end

-- Seeded whole games: Heroes wander and pick things up, the real cards and dice do the rest. Every game must end
-- (won or lost) with the pieces in sensible places, whatever the number of Heroes.
do
  local all = {'archaeologist','mayor','professor','inspector','scientist','explorer','courier'}
  local monsterSets = {{'dracula','creature'}, {'mummy','wolfman','invisibleman'}, {'frankenstein','dracula','creature','wolfman'}, {'dracula','mummy','frankenstein','creature','wolfman','invisibleman'}}
  local ended = {won=0, lost=0}
  for seed=1,20 do
    local heroes = {}
    for k=1,(seed-1)%5+1 do heroes[k] = all[(seed+k)%7+1] end
    if #heroes==1 and heroes[1]=='courier' then heroes[1] = 'mayor' end
    local s = H.new{heroes=heroes, monsters=monsterSets[seed%4+1], seed=seed,
      items=(function() local t={} for i=1,60 do t[i]=item('Thing'..i, ({'red','blue','yellow'})[i%3+1], i%4+1, ({'Barn','Inn','Docks','Shop','Camp','Church','Museum','Tower'})[i%8+1]) end return t end)()}
    local turns = 0
    while s.phase~='won' and s.phase~='lost' and turns<300 do
      turns = turns+1
      for _=1,s.actions do
        local hero = s.heroes[s.turn]
        if math.random(3)==1 then H.act(s, {type='pickup'})
        else local opts = H.distances(s, hero.space, false); local near = {} for sp,d in pairs(opts) do if d==1 then near[#near+1] = sp end end table.sort(near); H.act(s, {type='move', to=near[math.random(#near)]}) end
      end
      assert(H.act(s, {type='end'}))
      local r, why = H.monsterPhase(s, {}); assert(r, why)
      for i,h in ipairs(s.heroes) do assert(h.space==nil or s.board.spaces[h.space], 'hero '..i..' on the board') ; if h.space then assert(s.board.spaces[h.space].kind~='water', 'no Hero in water') end end
      for name,m in pairs(s.monsters) do if not m.defeated then assert(s.board.spaces[m.space], name..' on the board'); if name~='creature' then assert(s.board.spaces[m.space].kind~='water', name..' not in water') end end end
      for name,sp in pairs(s.villagers) do assert(s.board.spaces[sp] and s.board.spaces[sp].kind~='water', name..' on land') end
      local n = #s.bag+#s.discard; for _,l in pairs(s.at) do n = n+#l end; for _,h in ipairs(s.heroes) do n = n+#h.items end
      for _,id in pairs(s.cureSpots) do if id then n = n+1 end end; for _ in pairs(s.evidence) do n = n+1 end
      eq(n, 60, 'every Item is somewhere')
    end
    assert(s.phase=='won' or s.phase=='lost', 'seed '..seed..' ended')
    ended[s.phase] = ended[s.phase]+1
  end
  assert(ended.lost>0, 'wandering Heroes lose')
end

print('Horrified rules tests passed')
