-- Imperial Assault tactics: the effects of the hero class cards and the three Imperial class decks (Military Might,
-- Technological Superiority, Subversive Tactics), read from The User's crops of the Core cards on 12 November 2026 and
-- summarised in our own words in tactics/units.lua (IATactics.CLASS_CARDS), with the ids and costs of
-- campaign/cards.lua. Each card on its own small position. Rolls are scripted: attack dice first, then defence dice,
-- then rerolls and any other dice in the order rolled. Faces (mod order):
-- red 1:2 2:1 3:3 4:3 5:2+surge 6:2; blue 1:a5 d1, 2:a3 d1 s1, 3:a4 d2, 4:a3 d2, 5:a2 s1, 6:a2 d1;
-- green 1:a2 d2, 2:a1 d1 s1, 3:a1 d2, 4:a3 d2, 5:a2 d1 s1, 6:a1 s1; yellow 1:a2 d1, 2:a1 d1 s1, 3:s1, 4:a2 s1,
-- 5:a1 d2, 6:a1 d1 s2; black 1:b2 2:b3 3:b1 4:evade 5:b2 6:b1; white 1:b1 e1, 2:b1, 3:b1 e1, 4:dodge, 5:evade, 6:blank.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/campaign/cards.lua')
local T = IATactics
local U = T.UNITS
local C = T.CLASS_CARDS
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function findCard(s, card, extra)
  for _,o in ipairs(T.legal(s)) do
    if o.type=='card' and o.card==card then
      local ok = true
      for k,v in pairs(extra or {}) do if o[k]~=v then ok = false end end
      if ok then return o end
    end
  end
end
local function line(n, rows) local t = {} for i=1,(rows or 1) do t[i] = string.rep('.', n) end return {rows=t} end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n, 'face '..v..' of '..n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function unit(o) o = o or {}
  return {name='Unit', health=o.health or 30, speed=o.speed or 4, defence=o.defence or {'white'}, keywords=o.keywords, traits=o.traits,
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance, abilities=o.abilities, elite=o.elite}
end
local function fig(id, side, x, y, u, extra) local f = {id=id, side=side, at={x,y}, unit=u or unit()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function hero(id, x, y, cards, extra) local f = fig(id, 'rebel', x, y, id, extra); f.cards = cards; return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function attack(s, target, faces, extra)
  local c = {type='attack', target=target}; for k,v in pairs(extra or {}) do c[k] = v end
  return T.act(s, c, {random=faces and script(faces) or nil})
end
local function pass(s) must(T.act(s, {type='card'})) end
-- Decline every remaining choice of the attack under way (and any card windows in it).
local function settle(s)
  while s.pending and s.pending.kind=='attack' do
    local st = s.pending.stage
    if st=='declare' or st=='modify' or st=='after' then pass(s)
    elseif st=='rerolls' or st=='defenceRerolls' then must(T.act(s, {type='reroll'}))
    elseif st=='surges' then must(T.act(s, {type='surges', spend={}}))
    else must(T.act(s, {type='cleave'})) end
  end
end
-- Pass the card windows of an attack until it reaches the given stage.
local function upTo(s, stage) while s.pending and s.pending.kind=='attack' and s.pending.stage~=stage and (s.pending.stage=='declare' or s.pending.stage=='modify') do pass(s) end end
local TARGET = unit{health=30, defence={'white'}}
local HERO = unit{hero=true, health=10, endurance=5, speed=4}

-- The data: every card of the campaign's class decks, with its cost, and built -----------------------------------------
do
  local n = 0
  for heroId,deck in pairs(IACampaignCards.core.heroClasses) do
    for _,card in ipairs(deck) do
      if not card.item then
        local c = C[card.id]
        yes(c, card.id..' has an effect'); eq(c.owner, heroId, card.id..' owner'); eq(c.cost, card.cost, card.id..' cost')
        yes(c.text and #c.text>0 and c.implemented, card.id..' is summarised and built'); n = n+1
      end
    end
  end
  for classId,deck in pairs(IACampaignCards.core.imperialClasses) do
    for _,card in ipairs(deck.cards) do
      local c = C[card.id]
      yes(c, card.id..' has an effect'); eq(c.owner, 'imperial', card.id..' owner'); eq(c.deck, classId, card.id..' deck')
      eq(c.cost, card.cost, card.id..' cost'); yes(c.text and #c.text>0 and c.implemented, card.id..' is summarised and built'); n = n+1
    end
  end
  eq(n, 75, 'every class card')
end

-- Cards that change a figure's numbers -----------------------------------------------------------------------------------
do
  local s = game(line(6), {hero('fenn', 1,1, {'rebelElite'}), hero('gaarkhan', 2,1, {'unstoppable'}), hero('diala', 3,1, {'artOfMovement'}),
    hero('gideon', 4,1, {'airOfCommand'}), hero('mak', 5,1, {'jeswandiTraining'}), fig('e','imperial',6,1)})
  local f = s.figures
  eq(T.stat(f.fenn, 'health'), 15, 'Rebel Elite +3 health'); eq(T.stat(f.fenn, 'endurance'), 5, 'and +1 endurance')
  eq(T.stat(f.gaarkhan, 'endurance'), 5, 'Unstoppable +1 endurance'); eq(T.stat(f.gaarkhan, 'speed'), 5, 'and +1 speed')
  eq(T.stat(f.diala, 'speed'), 5, 'Art of Movement +1 speed'); eq(T.stat(f.gideon, 'health'), 12, 'Air of Command +2 health')
  eq(T.stat(f.mak, 'health'), 12, 'Jeswandi Training +2 health')
  f.gaarkhan.wounded = true; eq(T.stat(f.gaarkhan, 'speed'), 4, 'wounded: speed 3, and 1 more')
end
do -- Imperial attachments sit on a deployment card; Superior Augments and Technical Support
  local s = game(line(8), {fig('st','imperial',1,1,U.stormtrooper), fig('p','imperial',2,1,U.probeDroid), fig('o','imperial',3,1,U.officer), fig('h','rebel',8,1)},
    {imperialCards={'assaultArmor', 'jetpacks', 'superiorAugments', 'technicalSupport'}, attachments={assaultArmor='stormtrooper', jetpacks='stormtrooper'}})
  local f = s.figures
  eq(T.stat(f.st, 'health'), 5, 'Assault Armor +2 health'); yes(T.figureHas(f.st, 'mobile'), 'Jetpacks: Mobile')
  eq(T.stat(f.st, 'speed'), 5, 'Superior Augments: +1 speed in a group with an attachment'); eq(T.stat(f.o, 'speed'), 4, 'not without one')
  eq(T.stat(f.p, 'speed'), 4, 'Technical Support: a Droid +1 speed')
end
do -- Art of Movement: no extra cost for difficult terrain or hostile figures
  local s = game({rows={'.dd..'}}, {hero('diala', 1,1, {'artOfMovement'}), fig('e','imperial',5,1)})
  eq(T.reach(s, 'diala', 3)['4,1'].cost, 3, 'difficult terrain costs 1')
end

-- Passive attack effects ----------------------------------------------------------------------------------------------
do -- Unstoppable: +2 damage attacking while wounded
  local s = game(line(4), {hero('gaarkhan', 1,1, {'unstoppable'}, {wounded=true}), fig('t','imperial',2,1,TARGET)})
  activate(s, 'gaarkhan'); must(attack(s, 't', {2, 1, 6})); settle(s) -- red 2 (d1), yellow 1 (a2 d1); white blank
  eq(last(s, 'attack').damage, 4)
end
do -- Superior Positioning: defending while focused, +1 block
  local s = game(line(4), {hero('fenn', 3,1, {'superiorPositioning'}, {conditions={'focused'}}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 'fenn', {3, 3})); settle(s) -- blue 3 (a4 d2); black 3: b1
  eq(last(s, 'attack').block, 2)
end
do -- Rebel Elite: Havoc Shot gives Blast 2
  local s = game(line(4), {hero('fenn', 1,1, {'rebelElite'})})
  local blast
  for _,ab in ipairs(T.surgeAbilities(s.figures.fenn)) do if ab.ability=='havoc-shot' then blast = ab.blast end end
  eq(blast, 2)
end
do -- Combat Veterans (attached Troopers): +1 block defending; +2 accuracy and +1 damage attacking
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('t','rebel',6,1,TARGET)}, {imperialCards={'combatVeterans'}, attachments={combatVeterans='stormtrooper'}, initiative='imperial'})
  activate(s, 'st'); must(attack(s, 't', {6, 3, 6})); settle(s) -- blue 6 (a2 d1), green 3 (a1 d2): a3 d3; white blank
  local a = last(s, 'attack'); eq(a.damage, 4); eq(a.accuracy, 5)
end
do -- Cloaking Device (attached Trooper or Droid): a white die more in defence
  local s = game(line(6), {fig('h','rebel',1,1), fig('st','imperial',3,1,U.stormtrooper)}, {imperialCards={'cloakingDevice'}, attachments={cloakingDevice='stormtrooper'}})
  activate(s, 'h'); must(attack(s, 'st', {6, 1, 1})); settle(s)
  eq(table.concat(last(s, 'attackDeclared').defencePool, ' '), 'black white')
end
do -- Savage Weaponry (attachment): Pierce 1 and a Bleed surge
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,TARGET)}, {imperialCards={'savageWeaponry'}, attachments={savageWeaponry='stormtrooper'}, initiative='imperial'})
  local bleed for _,ab in ipairs(T.surgeAbilities(s.figures.st)) do if ab.bleed then bleed = true end end
  yes(bleed, 'a Bleed surge')
  activate(s, 'st'); must(attack(s, 't', {6, 3, 2})); settle(s); eq(last(s, 'attack').pierce, 1)
end
do -- Arc Blasters (attachment): a ranged surge for +1 damage and Blast 1; after a ranged attack, each figure that suffered
   -- damage tests strength or is stunned
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,TARGET)}, {imperialCards={'arcBlasters'}, attachments={arcBlasters='stormtrooper'}, initiative='imperial'})
  local arc for _,ab in ipairs(T.surgeAbilities(s.figures.st)) do if ab.damage==1 and ab.blast==1 then arc = true end end
  yes(arc, 'the surge')
  activate(s, 'st'); must(attack(s, 't', {6, 3, 6})); settle(s) -- 3 damage; the target is not a hero: no successes
  yes(s.figures.t.conditions.stunned, 'it failed its strength test')
end
do -- Shock Troopers: an Imperial Trooper attacking within 2 spaces, +1 surge; No Quarter: at a hero with 2 or more strain,
   -- +1 surge; Oppression: a hero with 2 or more strain attacks, the defence gains an evade
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO,{strain=2})}, {imperialCards={'shockTroopers', 'noQuarter'}, initiative='imperial'})
  activate(s, 'st'); must(attack(s, 'h', {6, 3, 6})); upTo(s, 'surges') -- no surge rolled
  eq(s.pending.result.surge, 2, 'one from each card'); settle(s)
  local o = game(line(6), {fig('h','rebel',1,1,HERO,{strain=2}), fig('t','imperial',3,1,TARGET)}, {imperialCards={'oppression'}})
  activate(o, 'h'); must(attack(o, 't', {2, 6})); upTo(o, 'surges') -- blue 2: a3 d1 s1; white blank
  eq(o.pending, nil, 'the evade cancels the surge')
end

-- Cards used when an attack is declared -------------------------------------------------------------------------------
do -- Trench Fighter (exhaust, a target within 3 spaces): +2 damage; Weapon Expert (1 strain): Pierce 1 and +2 accuracy
  local s = game(line(6), {hero('fenn', 1,1, {'trenchFighter', 'weaponExpert'}), fig('t','imperial',3,1,TARGET)})
  activate(s, 'fenn'); must(attack(s, 't', {6, 3, 6}))
  eq(s.pending.stage, 'declare'); eq(T.chooser(s), 'rebel')
  must(T.act(s, findCard(s, 'trenchFighter'))); must(T.act(s, findCard(s, 'weaponExpert'))); settle(s)
  local a = last(s, 'attack'); eq(a.damage, 5); eq(a.pierce, 1); eq(a.accuracy, 5); eq(s.figures.fenn.strain, 1)
  must(T.act(s, {type='attack', target='t'}, {random=script({6, 3, 6})}))
  eq(findCard(s, 'trenchFighter'), nil, 'exhausted for the round')
end
do -- Vicious Strike (1 strain, a melee weapon): +1 damage
  local s = game(line(4), {hero('gaarkhan', 1,1, {'viciousStrike'}), fig('t','imperial',2,1,TARGET)})
  activate(s, 'gaarkhan'); must(attack(s, 't', {2, 1, 6})); must(T.act(s, findCard(s, 'viciousStrike'))); settle(s)
  eq(last(s, 'attack').damage, 3)
end
do -- Take Cover (1 strain, exhaust, defending): a white die more
  local s = game(line(4), {hero('fenn', 3,1, {'takeCover'}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='attack', target='fenn'}))
  eq(T.chooser(s), 'rebel', 'the attacker has no card, so the defender'); must(T.act(s, findCard(s, 'takeCover'), {random=script({3, 3, 2})})) -- the roll: blue 3; black 3, white 2
  eq(table.concat(last(s, 'attackDeclared').defencePool, ' '), 'black white')
end
do -- Wookiee Loyalty (exhaust): Gaarkhan or a friendly figure next to him defends with +1 block
  local s = game(line(4, 2), {hero('gaarkhan', 3,2, {'wookieeLoyalty'}), fig('r','rebel',3,1,TARGET), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='attack', target='r'})); must(T.act(s, findCard(s, 'wookieeLoyalty'), {random=script({3, 6})})); settle(s); eq(last(s, 'attack').block, 1)
end
do -- Roll With It (1 strain): +1 block, and blocks may become evades
  local s = game(line(4), {hero('jyn', 3,1, {'rollWithIt'}, {strain=3}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='attack', target='jyn'})); must(T.act(s, findCard(s, 'rollWithIt'), {random=script({2, 2})})) -- blue 2 (a3 d1 s1); white 2: b1
  eq(s.pending.stage, 'modify'); eq(T.chooser(s), 'rebel', 'the attacker has no card here')
  must(T.act(s, findCard(s, 'rollWithIt', {option=1}))) -- one block becomes an evade, cancelling the surge
  settle(s); local a = last(s, 'attack'); eq(a.block, 1, 'two blocks, one now an evade'); eq(s.figures.jyn.strain, 4)
end
do -- Show of Force (Imperial, exhaust): the attacker becomes focused, adding a green die
  local s = game(line(4), {fig('st','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,TARGET)}, {imperialCards={'showOfForce'}, initiative='imperial'})
  activate(s, 'st'); must(T.act(s, {type='attack', target='t'})); must(T.act(s, findCard(s, 'showOfForce'), {random=script({6, 3, 6, 6})})); settle(s)
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'blue green green')
end
do -- For the Cause! (Gideon, 1 strain, exhaust): another friendly figure within 3 spaces declares an attack and is focused
  local s = game(line(6), {hero('gideon', 1,1, {'forTheCause'}), fig('r','rebel',2,1,U.rebelTrooper), fig('t','imperial',5,1,TARGET)})
  activate(s, 'r'); must(T.act(s, {type='attack', target='t'})); must(T.act(s, findCard(s, 'forTheCause')))
  eq(s.figures.gideon.strain, 1); eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'blue yellow green', 'focused: a green die')
end
do -- Called Shot (Gideon, exhaust): an attack at a target in his sight gains a surge; Gunslinger (Jyn, pistol, 1 strain,
   -- exhaust): +1 surge; Experimental Arms (attached): +1 surge, then the attacker suffers 1 damage
  local s = game(line(6), {hero('gideon', 1,1, {'calledShot'}), fig('t','imperial',5,1,TARGET)})
  activate(s, 'gideon'); must(attack(s, 't')); must(T.act(s, findCard(s, 'calledShot'), {random=script({1, 1, 6})})); upTo(s, 'surges'); eq(s.pending.result.surge, 1); settle(s)
  local j = game(line(6), {hero('jyn', 1,1, {'gunslinger'}), fig('t','imperial',3,1,TARGET)})
  activate(j, 'jyn'); must(attack(j, 't')); must(T.act(j, findCard(j, 'gunslinger'))); eq(j.figures.jyn.strain, 1); settle(j)
  local e = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,TARGET)}, {imperialCards={'experimentalArms'}, attachments={experimentalArms='stormtrooper'}, initiative='imperial'})
  activate(e, 'st'); must(attack(e, 't')); must(T.act(e, findCard(e, 'experimentalArms'), {random=script({6, 3, 6})})); settle(e); eq(e.figures.st.damage, 1, 'it suffers 1 damage after')
end
do -- Executioner (1 threat, exhaust, at a hero): +1 damage for each strain, at most 3; Shock and Awe: a token for +1 damage
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO,{strain=4})}, {imperialCards={'executioner'}, threat=2, initiative='imperial'})
  activate(s, 'st'); must(attack(s, 'h')); must(T.act(s, findCard(s, 'executioner'), {random=script({6, 3, 6})})); settle(s)
  eq(last(s, 'attack').damage, 6, '3 rolled, 3 more'); eq(s.threat, 1)
  local a = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO)}, {imperialCards={'shockAndAwe'}, initiative='imperial'})
  a.cardTokens = {shockAndAwe=1}
  activate(a, 'st'); must(attack(a, 'h')); must(T.act(a, findCard(a, 'shockAndAwe'), {random=script({6, 3, 6})})); settle(a); eq(last(a, 'attack').damage, 4); eq(a.cardTokens.shockAndAwe, 0)
end
do -- Adaptive Weapons: replace one die of the attack pool with another attack die
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO)}, {imperialCards={'adaptiveWeapons'}, initiative='imperial'})
  activate(s, 'st'); must(attack(s, 'h')); must(T.act(s, findCard(s, 'adaptiveWeapons', {die=2, colour='red'}), {random=script({6, 3, 6})})); settle(s)
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'blue red')
end
do -- Prey Upon Doubt (Imperial, exhaust): a Rebel declares an attack and chooses 1 strain or an evade for the defence
  local s = game(line(6), {fig('h','rebel',1,1,HERO), fig('st','imperial',3,1,U.stormtrooper)}, {imperialCards={'preyUponDoubt'}})
  activate(s, 'h'); must(attack(s, 'st'))
  must(T.act(s, findCard(s, 'preyUponDoubt'))); eq(T.chooser(s), 'rebel', 'the Rebel chooses')
  must(T.act(s, {type='choose', option='strain'})); eq(s.figures.h.strain, 1)
end
do -- Ferocity (Gaarkhan): attacking while focused, a red die instead of the green, and a Cleave 1 surge
  local s = game(line(4), {hero('gaarkhan', 1,1, {'ferocity'}, {conditions={'focused'}}), fig('t','imperial',2,1,TARGET)})
  activate(s, 'gaarkhan'); must(attack(s, 't', {2, 1, 5, 6})); upTo(s, 'surges') -- the red 5 has a surge
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'red yellow red')
  local cleave for _,ab in ipairs(T.surgeAbilities(s.figures.gaarkhan, s.pending.weapon, s.pending)) do if ab.cleave==1 and ab.ability=='ferocity' then cleave = true end end
  yes(cleave, 'the Cleave 1 surge'); settle(s)
end
do -- Decoy (Mak, deplete): the attack misses; then he is placed within 3 spaces, focused, and may attack
  local s = game(line(8), {hero('mak', 3,1, {'decoy'}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='attack', target='mak'})); must(T.act(s, findCard(s, 'decoy'), {random=script({1, 6})})); settle(s)
  eq(last(s, 'attack').missed, true); eq(s.pending.kind, 'place'); yes(find(T.legal(s), 'place', 'to', '6,1'))
  must(T.act(s, {type='place', to='6,1'})); yes(s.figures.mak.conditions.focused); eq(s.pending.kind, 'order', 'and may attack')
end

-- Cards used while the dice are in -------------------------------------------------------------------------------------
do -- Military Efficiency (Gideon, exhaust): attacking, a damage becomes a surge; Heavy Pressure (Imperial, exhaust): a hero's
   -- damage from the attack becomes strain
  local s = game(line(6), {hero('gideon', 1,1, {'militaryEfficiency'}), fig('t','imperial',3,1,TARGET)})
  activate(s, 'gideon'); must(attack(s, 't', {3, 2, 6})); upTo(s, 'modify') -- blue 3 (a4 d2), yellow 2 (a1 d1 s1)
  must(T.act(s, findCard(s, 'militaryEfficiency'))); upTo(s, 'surges'); eq(s.pending.result.damage, 2); eq(s.pending.result.surge, 2); settle(s)
  local h = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO)}, {imperialCards={'heavyPressure'}, initiative='imperial'})
  activate(h, 'st'); must(attack(h, 'h', {6, 3, 6})); upTo(h, 'modify'); must(T.act(h, findCard(h, 'heavyPressure'))); settle(h)
  eq(h.figures.h.damage, 0); eq(h.figures.h.strain, 3)
end
do -- Force Adept (Diala, 1 strain): she or a friendly attacker may reroll a die; Assault Armor (exhaust): reroll a black die
  local s = game(line(6, 2), {hero('diala', 1,2, {'forceAdept'}), fig('r','rebel',1,1,U.rebelTrooper), fig('t','imperial',3,1,TARGET)})
  activate(s, 'r'); must(attack(s, 't', {6, 1, 6})); upTo(s, 'rerolls')
  yes(find(T.legal(s), 'reroll', 'ability', 'forceAdept'), 'Force Adept offers a reroll')
  local a = game(line(6), {fig('h','rebel',1,1), fig('st','imperial',3,1,U.stormtrooper)}, {imperialCards={'assaultArmor'}, attachments={assaultArmor='stormtrooper'}})
  activate(a, 'h'); must(attack(a, 'st', {1, 6})); upTo(a, 'defenceRerolls')
  yes(find(T.legal(a), 'reroll', 'ability', 'assaultArmor'), 'the black die')
end

-- Cards used after an attack -------------------------------------------------------------------------------------------
do -- Staggering Blow (1 strain, exhaust): a target that suffered 3 or more damage is stunned
  local s = game(line(4), {hero('gaarkhan', 1,1, {'staggeringBlow'}), fig('t','imperial',2,1,TARGET)})
  activate(s, 'gaarkhan'); must(attack(s, 't', {3, 1, 6})) -- red 3, yellow 1: 4 damage, no surge
  eq(s.pending.stage, 'after'); must(T.act(s, findCard(s, 'staggeringBlow'))); yes(s.figures.t.conditions.stunned)
end
do -- Snap Kick (exhaust, melee): a green die's damage to an adjacent hostile figure
  local s = game(line(4, 2), {hero('diala', 1,1, {'snapKick'}), fig('t','imperial',2,1,TARGET), fig('u','imperial',2,2,TARGET)})
  activate(s, 'diala'); must(attack(s, 't', {1, 1, 6}))
  while s.pending.stage~='after' do if s.pending.stage=='surges' then must(T.act(s, {type='surges', spend={}})) else pass(s) end end
  must(T.act(s, findCard(s, 'snapKick', {target='u'}), {random=script({1})})); eq(s.figures.u.damage, 2, 'green 1: 2 damage')
end
do -- Brutal Cleave (1 strain, exhaust, melee): another attack at a different figure next to the first target
  local s = game(line(4, 2), {hero('gaarkhan', 1,1, {'brutalCleave'}), fig('t','imperial',2,1,TARGET), fig('u','imperial',2,2,TARGET)})
  activate(s, 'gaarkhan'); must(attack(s, 't', {1, 1, 6}))
  while s.pending.stage~='after' do if s.pending.stage=='surges' then must(T.act(s, {type='surges', spend={}})) else pass(s) end end
  must(T.act(s, findCard(s, 'brutalCleave')))
  eq(s.pending.kind, 'order'); yes(find(T.legal(s), 'ordered', 'target', 'u')); eq(find(T.legal(s), 'ordered', 'target', 't'), nil)
end
do -- No Escape (2 strain, exhaust): the target survived; Mak is focused and attacks it again
  local s = game(line(6), {hero('mak', 1,1, {'noEscape'}), fig('t','imperial',3,1,TARGET)})
  activate(s, 'mak'); must(attack(s, 't', {6, 6, 6}))
  while s.pending.stage~='after' do pass(s) end
  must(T.act(s, findCard(s, 'noEscape')))
  yes(s.figures.mak.conditions.focused); eq(s.pending.kind, 'order'); eq(s.pending.only, 't'); eq(s.figures.mak.strain, 2)
end
do -- Get Cocky (exhaust): the target was defeated; recover 2 strain or become focused. Execute: recover 1 strain.
  local s = game(line(6), {hero('jyn', 1,1, {'getCocky'}, {strain=3}), fig('t','imperial',3,1,unit{health=2})})
  activate(s, 'jyn'); must(attack(s, 't', {1, 1, 6}))
  while s.pending.stage~='after' do if s.pending.stage=='surges' then must(T.act(s, {type='surges', spend={}})) else pass(s) end end
  must(T.act(s, findCard(s, 'getCocky', {option='strain'}))); eq(s.figures.jyn.strain, 1)
  local m = game(line(6), {hero('mak', 1,1, {'execute'}, {strain=2}), fig('t','imperial',3,1,unit{health=2})})
  activate(m, 'mak'); must(attack(m, 't', {6, 6, 6})); settle(m); eq(m.figures.mak.strain, 1)
end
do -- Sidewinder (Jyn): after her attack, she may move up to 2 spaces; Quick As A Whip: after an attack at her, 1 space
  local s = game(line(6), {hero('jyn', 1,1, {'sidewinder'}), fig('t','imperial',6,1,TARGET)})
  activate(s, 'jyn'); must(attack(s, 't', {1, 1, 6})); settle(s)
  eq(s.pending.kind, 'order'); yes(find(T.legal(s), 'ordered', 'to', '3,1'))
  local w = game(line(6), {hero('jyn', 3,1, {'quickAsAWhip'}, {strain=3}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(w, 'a'); must(attack(w, 'jyn', {3, 6})); settle(w)
  eq(w.pending.kind, 'order'); eq(w.pending.figure, 'jyn'); eq(T.chooser(w), 'rebel')
end
do -- Adrenaline Rush (exhaust): after an attack at Fenn that hurt him, a strength test recovers 3 strain
  local s = game(line(6), {hero('fenn', 3,1, {'adrenalineRush'}, {strain=3}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 'fenn', {3, 6}))
  while s.pending.stage~='after' do pass(s) end
  must(T.act(s, findCard(s, 'adrenalineRush'), {random=script({2, 2})})) -- strength blue, green: blue 2 has a surge
  eq(s.figures.fenn.strain, 0)
end
do -- Suppressive Fire (1 strain, exhaust, after Havoc Shot): each figure hurt chooses 1 damage or Stunned
  local s = game(line(6, 2), {hero('fenn', 1,1, {'suppressiveFire'}), fig('t','imperial',4,1,TARGET), fig('u','imperial',5,1,TARGET)})
  activate(s, 'fenn'); must(attack(s, 't', {3, 3, 6}))
  while s.pending.stage~='surges' do pass(s) end
  local havoc for i,ab in ipairs(T.surgeAbilities(s.figures.fenn)) do if ab.ability=='havoc-shot' then havoc = i end end
  must(T.act(s, {type='surges', spend={havoc}})); eq(s.pending.stage, 'after')
  must(T.act(s, findCard(s, 'suppressiveFire'))); eq(T.chooser(s), 'imperial', 'the hurt figures choose')
  must(T.act(s, {type='choose', option='stun'})); must(T.act(s, {type='choose', option='damage'}))
end
do -- Sustained Fire (Imperial, exhaust): the attacker attacks again, then is stunned; Surgical Strike: 1 strain and 1 damage
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper), fig('h','rebel',3,1,HERO)}, {imperialCards={'sustainedFire', 'surgicalStrike'}, initiative='imperial'})
  activate(s, 'st'); must(attack(s, 'h', {6, 3, 6}))
  while s.pending.stage~='after' do pass(s) end
  must(T.act(s, findCard(s, 'surgicalStrike'))); eq(s.figures.h.strain, 1)
  must(T.act(s, findCard(s, 'sustainedFire')))
  eq(s.pending.kind, 'order'); no(s.figures.st.conditions.stunned, 'not yet')
  must(T.act(s, {type='ordered', target='h'}, {random=script({6, 3, 6})})); settle(s)
  yes(s.figures.st.conditions.stunned, 'stunned after its extra attack')
end

-- Cards used in an activation -------------------------------------------------------------------------------------------
do -- Tactical Movement (exhaust, start of the activation): Fenn or a friendly figure within 3 spaces gains 2 movement points
  local s = game(line(6), {hero('fenn', 1,1, {'tacticalMovement'}), fig('r','rebel',3,1,U.rebelTrooper), fig('e','imperial',6,1)})
  activate(s, 'fenn'); must(T.act(s, findCard(s, 'tacticalMovement', {target='fenn'}))); eq(s.active.mp, 2)
  local o = game(line(6), {hero('fenn', 1,1, {'tacticalMovement'}), fig('r','rebel',3,1,U.rebelTrooper), fig('e','imperial',6,1)})
  activate(o, 'fenn'); must(T.act(o, findCard(o, 'tacticalMovement', {target='r'})))
  eq(o.pending.kind, 'order'); eq(o.pending.figure, 'r'); eq(o.pending.mp, 2)
end
do -- Wookiee Fortitude (1 strain, exhaust): recover 2 damage or discard a condition
  local s = game(line(4), {hero('gaarkhan', 1,1, {'wookieeFortitude'}, {damage=4, conditions={'bleeding'}}), fig('e','imperial',4,1)})
  activate(s, 'gaarkhan'); yes(findCard(s, 'wookieeFortitude', {option='bleeding'}), 'or discard Bleeding')
  must(T.act(s, findCard(s, 'wookieeFortitude', {option='heal'}))); eq(s.figures.gaarkhan.damage, 2); eq(s.figures.gaarkhan.strain, 1)
end
do -- Rallying Shout (exhaust): another hero in Gideon's sight recovers 2 strain
  local s = game(line(5), {hero('gideon', 1,1, {'rallyingShout'}), hero('fenn', 3,1, nil, {strain=3}), fig('e','imperial',5,1)})
  activate(s, 'gideon'); must(T.act(s, findCard(s, 'rallyingShout', {target='fenn'}))); eq(s.figures.fenn.strain, 1)
end
do -- Force Throw (2 strain, exhaust): an insight test, then push a small figure within 3 spaces up to 3; hostile, 1 damage
  local s = game(line(7), {hero('diala', 1,1, {'forceThrow'}), fig('st','imperial',3,1,U.stormtrooper)})
  activate(s, 'diala'); must(T.act(s, findCard(s, 'forceThrow', {target='st'}), {random=script({2, 6, 3})})) -- insight: surges
  eq(s.pending.kind, 'push'); yes(find(T.legal(s), 'push', 'to', '6,1'), '3 spaces')
  must(T.act(s, {type='push', to='6,1'})); eq(s.figures.st.x, 6); eq(s.figures.st.damage, 1); eq(s.figures.diala.strain, 2)
end
do -- Supply Network (Mak): exhaust to look at the supply deck after an insight test; an action, deplete: draw a card
  local s = game(line(4), {hero('mak', 1,1, {'supplyNetwork'}), fig('e','imperial',4,1)})
  activate(s, 'mak'); must(T.act(s, findCard(s, 'supplyNetwork', {option='peek'}), {random=script({2, 2})}))
  eq(last(s, 'supplyPeek').passed, true)
  must(T.act(s, findCard(s, 'supplyNetwork', {option='draw'}))); eq(s.active.actions, 1); yes(last(s, 'supplyDraw'))
end
do -- Expertise (1 strain, exhaust, after interacting): one more action
  local s = game({rows={'....'}, points={{kind='terminal', id='term', at='2,1'}}}, {hero('mak', 1,1, {'expertise'}), fig('e','imperial',4,1)})
  activate(s, 'mak'); eq(findCard(s, 'expertise'), nil, 'not before interacting')
  must(T.act(s, {type='interact', target='term'})); must(T.act(s, findCard(s, 'expertise')))
  eq(s.active.actions, 2); eq(s.figures.mak.strain, 1)
end
do -- Mobile Tactician: after Command, 2 movement points; Masterstroke (exhaust): another Command, free
  local s = game(line(6), {hero('gideon', 1,1, {'mobileTactician', 'masterstroke'}), fig('r','rebel',2,1,U.rebelTrooper), fig('e','imperial',6,1)})
  activate(s, 'gideon'); must(T.act(s, {type='special', ability='command', target='r'}))
  eq(s.active.mp, 2, 'Mobile Tactician'); must(T.act(s, {type='ordered'}))
  must(T.act(s, findCard(s, 'masterstroke', {target='r'}))); eq(s.pending.kind, 'order'); eq(s.figures.gideon.strain, 2, 'no more strain')
end
do -- Air of Command: Command may choose any friendly figure in Gideon's sight
  local s = game(line(8), {hero('gideon', 1,1, {'airOfCommand'}), fig('r','rebel',6,1,U.rebelTrooper), fig('e','imperial',8,1)})
  activate(s, 'gideon'); yes(find(T.legal(s), 'special', 'target', 'r'), '5 spaces away, in sight')
end
do -- Superior Positioning (special action, 1 strain): move up to his speed and become focused
  local s = game(line(8), {hero('fenn', 1,1, {'superiorPositioning'}), fig('e','imperial',8,1)})
  activate(s, 'fenn'); must(T.act(s, findCard(s, 'superiorPositioning', {to='5,1'})))
  eq(s.figures.fenn.x, 5); yes(s.figures.fenn.conditions.focused); eq(s.active.actions, 1); eq(s.figures.fenn.strain, 1)
  eq(findCard(s, 'superiorPositioning'), nil, 'once an activation')
end
do -- Dancing Weapon (special action, 1 strain): a ranged attack with her melee weapon and a blue die more
  local s = game(line(6), {hero('diala', 1,1, {'dancingWeapon'}), fig('t','imperial',4,1,TARGET)})
  activate(s, 'diala'); must(T.act(s, findCard(s, 'dancingWeapon')))
  must(T.act(s, {type='followAttack', target='t'}, {random=script({1, 1, 1, 6})})); settle(s)
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'green yellow blue')
end
do -- Way of the Sarlacc (special action, 2 strain): a melee attack at each hostile figure next to her
  local s = game(line(3, 2), {hero('diala', 1,1, {'wayOfTheSarlacc'}), fig('a','imperial',2,1,TARGET), fig('b','imperial',2,2,TARGET)})
  activate(s, 'diala'); must(T.act(s, findCard(s, 'wayOfTheSarlacc')))
  must(T.act(s, {type='followAttack', target='a'}, {random=script({1, 1, 6})})); settle(s)
  eq(s.pending.kind, 'followAttack'); eq(find(T.legal(s), 'followAttack', 'target', 'a'), nil); yes(find(T.legal(s), 'followAttack', 'target', 'b'))
end
do -- Hammer and Anvil (special action, 2 strain): Gideon and a friend each attack one target, in the order it chooses; the
   -- second attack faces no defence dice
  local s = game(line(5, 2), {hero('gideon', 1,1, {'hammerAndAnvil'}), hero('fenn', 1,2), fig('t','imperial',4,1,TARGET)})
  activate(s, 'gideon'); must(T.act(s, findCard(s, 'hammerAndAnvil', {target='fenn', target2='t'})))
  eq(T.chooser(s), 'imperial', 'the target chooses the order'); must(T.act(s, {type='choose', option='friend-first'}))
  eq(s.pending.figure, 'fenn'); must(T.act(s, {type='ordered', target='t'}, {random=script({6, 3, 6})})); settle(s)
  eq(s.pending.figure, 'gideon'); must(T.act(s, {type='ordered', target='t'}, {random=script({6, 1})})); settle(s)
  eq(#last(s, 'attackDeclared').defencePool, 0, 'no defence dice')
end
do -- Riot Grenades (attached Trooper, action, exhaust): each figure on or next to a space within 3 tests insight or takes 1 strain
  local s = game(line(5), {fig('st','imperial',1,1,U.stormtrooper), hero('fenn', 4,1)}, {imperialCards={'riotGrenades'}, attachments={riotGrenades='stormtrooper'}, initiative='imperial'})
  activate(s, 'st'); must(T.act(s, findCard(s, 'riotGrenades', {to='4,1'}), {random=script({6, 3})})) -- insight: no surge
  eq(s.figures.fenn.strain, 1); eq(s.active.actions, 1)
end
do -- Technical Support: an Imperial Droid's action; a friendly figure next to it recovers 3 damage (or is focused, or cleansed)
  local s = game(line(5), {fig('p','imperial',1,1,U.probeDroid), fig('st','imperial',2,1,U.stormtrooper,{damage=2}), fig('h','rebel',5,1)}, {imperialCards={'technicalSupport'}, initiative='imperial'})
  activate(s, 'p'); must(T.act(s, findCard(s, 'technicalSupport', {target='st', option='heal'}))); eq(s.figures.st.damage, 0)
end

-- Windows: after resting, at the end of an activation, at the end of a round ----------------------------------------------
do -- Battle Meditation: Diala rests; an insight test focuses her or a friend
  local s = game(line(6), {hero('diala', 1,1, {'battleMeditation'}), hero('fenn', 2,1), fig('e','imperial',6,1)})
  activate(s, 'diala'); must(T.act(s, {type='rest'}))
  eq(s.pending.kind, 'window'); must(T.act(s, findCard(s, 'battleMeditation', {target='fenn'}), {random=script({2, 2, 3})}))
  yes(s.figures.fenn.conditions.focused)
end
do -- Exploit Weakness (exhaust): a hero rests; an Imperial figure may interrupt to move or attack that hero
  local s = game(line(6), {hero('fenn', 1,1), fig('st','imperial',5,1,U.stormtrooper)}, {imperialCards={'exploitWeakness'}})
  activate(s, 'fenn'); must(T.act(s, {type='rest'}))
  eq(T.chooser(s), 'imperial'); must(T.act(s, findCard(s, 'exploitWeakness', {target='st'})))
  eq(s.pending.kind, 'order'); eq(s.pending.figure, 'st'); eq(s.pending.only, 'fenn')
end
do -- Combat Medic (1 threat, exhaust): an Imperial Trooper ends its activation; it and the Imperials next to it recover 2 damage
  local s = game(line(6), {fig('st','imperial',1,1,U.stormtrooper,{damage=2}), fig('s2','imperial',2,1,U.stormtrooper,{damage=2}), fig('h','rebel',6,1)},
    {imperialCards={'combatMedic'}, threat=1, initiative='imperial'})
  activate(s, 'st'); must(T.act(s, {type='end'}))
  eq(s.pending.kind, 'window'); must(T.act(s, findCard(s, 'combatMedic', {target='st'})))
  eq(s.figures.st.damage, 0); eq(s.figures.s2.damage, 0); eq(s.threat, 0)
end
do -- Weary Target: at the end of the round the Empire must choose a hero below its endurance in strain; it suffers 2
  local s = game(line(6), {hero('fenn', 1,1), fig('st','imperial',6,1,U.stormtrooper)}, {imperialCards={'wearyTarget'}})
  activate(s, 'fenn'); must(T.act(s, {type='end'})); activate(s, 'st'); must(T.act(s, {type='end'}))
  eq(s.pending.kind, 'window'); no(find(T.legal(s), 'card', 'card', nil), 'it must be used')
  must(T.act(s, findCard(s, 'wearyTarget', {target='fenn'}))); eq(s.figures.fenn.strain, 2); eq(s.round, 2)
end
do -- Hidden Detonators (1 threat, exhaust): at the end of a round an Imperial figure explodes for 2 damage next to it
  local s = game(line(6), {hero('fenn', 1,1), fig('st','imperial',2,1,U.stormtrooper)}, {imperialCards={'hiddenDetonators'}, threat=1})
  activate(s, 'fenn'); must(T.act(s, {type='end'})); activate(s, 'st'); must(T.act(s, {type='end'}))
  must(T.act(s, findCard(s, 'hiddenDetonators', {target='st'})))
  eq(s.figures.fenn.damage, 2); eq(s.figures.st.alive, false); eq(s.threat, 0)
end
do -- Shock and Awe: a token each round, one more for 1 threat
  local s = game(line(6), {hero('fenn', 1,1), fig('st','imperial',6,1,U.stormtrooper)}, {imperialCards={'shockAndAwe'}, threat=1})
  activate(s, 'fenn'); must(T.act(s, {type='end'})); activate(s, 'st'); must(T.act(s, {type='end'}))
  eq(s.cardTokens.shockAndAwe, 1, 'the round\'s token'); must(T.act(s, findCard(s, 'shockAndAwe', {option='token'})))
  eq(s.cardTokens.shockAndAwe, 2); eq(s.threat, 0)
end

-- Cards used whenever they apply ------------------------------------------------------------------------------------------
do -- Disengage (1 strain, exhaust): a hostile figure enters a space within 3 of Mak; he gains 3 movement points
  local s = game(line(8), {hero('mak', 1,1, {'disengage'}), fig('st','imperial',8,1,U.stormtrooper)}, {initiative='imperial'})
  activate(s, 'st'); must(T.act(s, {type='move', to='4,1'}))
  eq(s.pending.kind, 'order'); eq(s.pending.figure, 'mak'); eq(T.chooser(s), 'rebel')
  must(T.act(s, {type='ordered', to='2,1'})); eq(s.figures.mak.strain, 1)
end
do -- Jeswandi Training (exhaust): a hostile figure within 3 spaces resolves an attack; Mak becomes focused
  local s = game(line(6), {hero('mak', 1,1, {'jeswandiTraining'}), fig('st','imperial',3,1,U.stormtrooper), fig('r','rebel',5,1,TARGET)}, {initiative='imperial'})
  activate(s, 'st'); must(attack(s, 'r', {6, 3, 6})); settle(s); yes(s.figures.mak.conditions.focused)
end
do -- Defensive Stance: after an attack at Diala that dealt no damage, she becomes focused
  local s = game(line(4), {hero('diala', 3,1, {'defensiveStance'}), fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 'diala', {6, 1})); settle(s) -- blue 6: d1; white 1: b1 e1
  yes(s.figures.diala.conditions.focused)
end
do -- Failsafe (2 threat, exhaust): an Imperial figure that would be defeated recovers 1 damage and gains 3 movement points
  local s = game(line(6), {fig('h','rebel',1,1,unit{hero=true, endurance=4, attack={type='ranged', dice={'blue','blue'}, surges={}}}), fig('st','imperial',3,1,U.stormtrooper)}, {imperialCards={'failsafe'}, threat=2})
  activate(s, 'h'); must(attack(s, 'st', {3, 3, 4})); settle(s) -- 4 damage; black 4: evade
  eq(s.figures.st.alive, true); eq(s.figures.st.damage, 2); eq(s.threat, 0); eq(s.pending.kind, 'order'); eq(s.pending.mp, 3)
end
do -- Endless Ranks: a Trooper costs 1 less to deploy
  local s = game({rows={'......'}, points={{kind='deployment', id='green', colour='green', at='6,1'}}}, {hero('fenn', 1,1)}, {imperialCards={'endlessRanks'}, threat=6})
  yes(T.deploy(s, {id='troopers', unit='stormtrooper', point='green', pay=true})); eq(s.threat, 1, '5 threat, not 6')
end
do -- Smuggler's Luck (exhaust): a failing attribute test rerolls its missed dice; Force Adept (exhaust): a blue die more on
   -- a strength or tech test
  local s = game(line(4), {hero('jyn', 1,1, {'smugglersLuck'}), hero('diala', 2,1, {'forceAdept'}), fig('e','imperial',4,1)})
  eq(T.test(s, 'jyn', 'insight', 1, script({6, 3, 2, 2})), true, 'rerolled into a pass')
  eq(T.cardReady(s, 'jyn', 'smugglersLuck'), false)
  T.test(s, 'diala', 'strength', 1, script({6, 3, 2})); eq(#last(s, 'test').roll, 3, 'blue and green, and a blue die more')
end
do -- Cheap Shot: Quick Draw attacks gain +1 damage and a Stun surge
  local s = game(line(5), {hero('jyn', 1,1, {'cheapShot'}), fig('a','imperial',4,1,TARGET)}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='ordered', target='a'}, {random=script({1, 1, 6})})); settle(s)
  eq(last(s, 'attack').damage, 5)
end
do -- Rampage: after Charge, each hostile figure next to Gaarkhan suffers 1 damage
  local s = game(line(4, 2), {hero('gaarkhan', 1,1, {'rampage'}), fig('a','imperial',3,1,TARGET), fig('b','imperial',3,2,TARGET)})
  activate(s, 'gaarkhan'); must(T.act(s, {type='special', ability='charge', to='2,1'})); must(T.act(s, {type='followAttack'}))
  eq(s.figures.a.damage, 1); eq(s.figures.b.damage, 1)
end
do -- Trick Shot (1 strain): trace sight from any space within 3 spaces
  local s = game(line(6), {hero('jyn', 1,1, {'trickShot'}), fig('r','rebel',3,1,U.rebelTrooper), fig('t','imperial',5,1,TARGET)})
  activate(s, 'jyn'); eq(find(T.legal(s), 'attack', 'target', 't').with, 'trick-shot', 'only with Trick Shot: the trooper blocks her own sight')
  must(attack(s, 't', {1, 1, 6}, {with='trick-shot'})); settle(s); eq(s.figures.jyn.strain, 1)
end
do -- Target Acquired (1 strain, exhaust): figures do not block Mak's sight, and +2 accuracy
  local s = game(line(6), {hero('mak', 1,1, {'targetAcquired'}), fig('r','rebel',3,1,U.rebelTrooper), fig('t','imperial',5,1,TARGET)})
  activate(s, 'mak'); eq(find(T.legal(s), 'attack', 'target', 't').with, 'target-acquired', 'past the trooper only with the card')
  must(attack(s, 't', {6, 6, 6}, {with='target-acquired'})); settle(s)
  eq(last(s, 'attack').accuracy, 6); eq(s.figures.mak.strain, 1)
end
do -- Execute with Ambush (1 strain more, exhaust): the target loses its white defence dice
  local s = game(line(6), {hero('mak', 1,1, {'execute'}), fig('t','imperial',5,1,TARGET)})
  activate(s, 'mak'); must(attack(s, 't', {6, 6}, {with='ambush-execute'})); settle(s)
  eq(#last(s, 'attackDeclared').defencePool, 0); eq(s.figures.mak.strain, 2)
end

-- Every card in play at once: seeded battles of random legal choices, every state checked, every key distinct ------------
do
  local MAP = {rows={'............', '............', '...bb.......', '...bb...dd..', '........dd..', '............', '............', '......x.....'},
    walls={'6,6 E'}, points={{kind='terminal', id='term', at='2,6'}}}
  local function generator(seed)
    local x = seed % 2147483646 + 1
    return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
  end
  local function deck(heroId)
    local out = {}
    for _,c in ipairs(IACampaignCards.core.heroClasses[heroId]) do if not c.item then out[#out+1] = c.id end end
    return out
  end
  local imperial = {}
  for _,d in pairs(IACampaignCards.core.imperialClasses) do for _,c in ipairs(d.cards) do imperial[#imperial+1] = c.id end end
  table.sort(imperial)
  for seed=1,2 do
    local random = generator(seed)
    local groups = {}
    local spots = {{1,7}, {2,7}, {1,8}, {2,8}, {3,8}, {4,8}}
    for i,h in ipairs({'fenn', 'gaarkhan', 'diala', 'jyn', 'gideon', 'mak'}) do
      groups[#groups+1] = {id=h, side='rebel', unit=h, cards=deck(h), figures={{id=h, at=spots[i]}}}
    end
    groups[#groups+1] = {id='troopers', side='imperial', unit='stormtrooper', figures={{id='st1', at={10,1}}, {id='st2', at={11,1}}, {id='st3', at={12,1}}}}
    groups[#groups+1] = {id='probe', side='imperial', unit='probeDroid', figures={{id='probe', at={12,2}}}}
    groups[#groups+1] = {id='guards', side='imperial', unit='royalGuard', figures={{id='rg1', at={10,2}}, {id='rg2', at={11,2}}}}
    groups[#groups+1] = {id='officer', side='imperial', unit='officer', figures={{id='officer', at={12,3}}}}
    local s = T.new{map=MAP, mode='campaign', threat=6, threatLevel=3, groups=groups, imperialCards=imperial,
      attachments={assaultArmor='royalGuard', combatVeterans='stormtrooper', riotGrenades='stormtrooper', arcBlasters='probeDroid',
        cloakingDevice='probeDroid', experimentalArms='officer', jetpacks='stormtrooper', savageWeaponry='royalGuard'}}
    local choices, cards = 0, 0
    while not T.lastSide(s) and s.round<=3 and not s.stalled do
      local opts = T.legal(s)
      assert(#opts>0, 'seed '..seed..': no choice in round '..s.round)
      local seen, byType, kinds = {}, {}, {}
      for _,o in ipairs(opts) do
        assert(not seen[o.key], 'seed '..seed..': two choices share the key '..o.key); seen[o.key] = true
        if not byType[o.type] then byType[o.type] = {}; kinds[#kinds+1] = o.type end
        table.insert(byType[o.type], o)
      end
      local list = (random(10)<=5 and (byType.card or byType.attack or byType.special)) or byType[kinds[random(#kinds)]]
      local choice = list[random(#list)]
      if choice.type=='card' and choice.card then cards = cards+1 end
      local ok, why = T.act(s, choice, {random=random})
      assert(ok, 'seed '..seed..': a legal choice was refused: '..choice.key..' ('..tostring(why)..')')
      local err = T.check(s)
      assert(err==nil, 'seed '..seed..' after '..choice.key..': '..tostring(err))
      choices = choices+1
      assert(choices<20000, 'seed '..seed..': never ends')
    end
    yes(cards>10, 'seed '..seed..': cards were played ('..cards..')')
    print('class card battle '..seed..': round '..s.round..', '..choices..' choices, '..cards..' cards played')
  end
end

-- Fewer than four heroes (Rules Reference: Campaign Setup, Reward Cards, Activation; the Legendary and Heroic cards) -------
do -- Legendary (each hero of two): +10 health and a second activation token every mission
  local s = game(line(6), {hero('fenn', 1,1, {'legendary'}), hero('diala', 2,1, {'legendary'}), fig('e','imperial',6,1)})
  eq(T.stat(s.figures.fenn, 'health'), 22); eq(s.groups.fenn.activations, 2, 'two activations a round')
  s.figures.fenn.wounded = true; eq(T.stat(s.figures.fenn, 'health'), 22, 'on the wounded side too')
end
do -- Heroic (each hero of three): +3 health; one hero holds the second token, and passes it on at the end of each round
  local s = game(line(6), {hero('fenn', 1,1, {'heroic'}, {activations=2}), hero('diala', 2,1, {'heroic'}), hero('jyn', 3,1, {'heroic'}, {strain=3}),
    fig('e','imperial',6,1)})
  eq(T.stat(s.figures.diala, 'health'), 15); eq(s.groups.fenn.activations, 2); eq(s.groups.diala.activations, 1)
  for _=1,6 do
    if s.pending then break end
    local o = find(T.legal(s), 'activate')
    must(T.act(s, o)); must(T.act(s, {type='end'}))
  end
  eq(s.pending.kind, 'window'); eq(T.chooser(s), 'rebel', 'the Rebels pass the token')
  no(find(T.legal(s), 'card', 'card', nil), 'if they can, they must')
  eq(findCard(s, 'heroic', {target='fenn'}), nil, 'to another hero')
  must(T.act(s, findCard(s, 'heroic', {target='diala'})))
  eq(s.groups.fenn.activations, 1); eq(s.groups.diala.activations, 2); eq(s.round, 2)
end
do -- A hero readies his class cards at the start of each activation; the Empire's are readied in the status phase
  local s = game(line(6), {hero('fenn', 1,1, {'trenchFighter', 'legendary'}), fig('t','imperial',3,1,TARGET)}, {imperialCards={'showOfForce'}})
  activate(s, 'fenn'); must(attack(s, 't', {6, 3, 6})); must(T.act(s, findCard(s, 'trenchFighter'))); settle(s)
  must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='t', figure='t'})); must(T.act(s, {type='end'}))
  activate(s, 'fenn'); must(attack(s, 't', {6, 3, 6})); yes(findCard(s, 'trenchFighter'), 'ready again in his second activation')
end

print('Imperial Assault class card tests passed')
