-- Imperial Assault tactics: the abilities of the rest of the Core Set's units, allies and heroes (tactics/units.lua),
-- each on its own small position. Read from the cards on cards.boardwars.eu on 12 November 2026; summaries in our own
-- words. Rolls are scripted: attack dice first, then defence dice, then any rerolls in the order made. Faces (mod order):
-- red 1:2 2:1 3:3 4:3 5:2+surge 6:2; blue 1:a5 d1, 2:a3 d1 s1, 3:a4 d2, 4:a3 d2, 5:a2 s1, 6:a2 d1;
-- green 1:a2 d2, 2:a1 d1 s1, 3:a1 d2, 4:a3 d2, 5:a2 d1 s1, 6:a1 s1; yellow 1:a2 d1, 2:a1 d1 s1, 3:s1, 4:a2 s1,
-- 5:a1 d2, 6:a1 d1 s2; black 1:b2 2:b3 3:b1 4:evade 5:b2 6:b1; white 1:b1 e1, 2:b1, 3:b1 e1, 4:dodge, 5:evade, 6:blank.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local U = T.UNITS
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function count(opts, typ) local n = 0 for _,o in ipairs(opts) do if o.type==typ then n = n+1 end end return n end
local function line(n, rows) local t = {} for i=1,(rows or 1) do t[i] = string.rep('.', n) end return {rows=t} end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function unit(o) o = o or {}
  return {name='Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, keywords=o.keywords,
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance, abilities=o.abilities, traits=o.traits}
end
local function fig(id, side, x, y, u, extra) local f = {id=id, side=side, at={x,y}, unit=u or unit()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function attack(s, target, faces, extra)
  local c = {type='attack', target=target}; for k,v in pairs(extra or {}) do c[k] = v end
  return T.act(s, c, {random=script(faces)})
end
-- Decline every remaining step of the attack under way.
local function settle(s)
  while s.pending and s.pending.kind=='attack' do
    local st = s.pending.stage
    if st=='rerolls' or st=='defenceRerolls' then must(T.act(s, {type='reroll'}))
    elseif st=='surges' then must(T.act(s, {type='surges', spend={}}))
    else must(T.act(s, {type='cleave'})) end
  end
end
local HERO = unit{hero=true, health=10, endurance=4, speed=4}
local TARGET = unit{health=30, defence={'white'}}
local SHOOTER = unit{attack={type='ranged', dice={'blue','blue'}, surges={}}} -- blue 3, blue 3: a8 d4

-- Printed values ----------------------------------------------------------------------------------------------------
do -- Elite Royal Guard: a printed evade, which cancels a surge
  local atk = unit{attack={type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}}
  local s = game(line(5), {fig('a','rebel',1,1,atk), fig('g','imperial',3,1,U.royalGuardElite)})
  activate(s, 'a'); must(attack(s, 'g', {2, 3})) -- blue 2: a3 d1 s1; black 3: b1
  eq(s.pending, nil, 'no surge is left to spend'); eq(last(s, 'attack').dealt, 0)
  local r = game(line(5), {fig('a','rebel',1,1,atk), fig('g','imperial',3,1,U.royalGuard)})
  activate(r, 'a'); must(attack(r, 'g', {2, 3})); eq(r.pending.stage, 'surges', 'without it, the surge stands')
end
do -- Elite Nexu: Cleave 2 on every attack that deals damage
  local s = game(line(4, 2), {fig('n','imperial',1,1,U.nexuElite), fig('t','rebel',3,1,TARGET), fig('u','rebel',3,2,TARGET)}, {initiative='imperial'})
  activate(s, 'n'); must(attack(s, 't', {3, 6, 6})) -- red 3, green 6 (a1 s1); white blank
  must(T.act(s, {type='surges', spend={}}))
  eq(s.pending.stage, 'cleave'); eq(s.pending.cleave, 2, 'Cleave 2 without spending a surge')
  must(T.act(s, {type='cleave', target='u'})); eq(s.figures.u.damage, 2)
end

-- Modifiers ---------------------------------------------------------------------------------------------------------
do -- Scattergun and ACP Scattergun: 1 or 2 more damage against a target next to it
  local s = game(line(4), {fig('h','imperial',1,1,U.trandoshan), fig('t','rebel',2,1,TARGET)}, {initiative='imperial'})
  activate(s, 'h'); must(attack(s, 't', {6, 3, 6})); settle(s) -- blue 6 (a2 d1), green 3 (a1 d2); white blank
  eq(last(s, 'attack').damage, 4, 'Scattergun: 3 rolled, 1 more next to it')
  local e = game(line(4), {fig('h','imperial',1,1,U.trandoshanElite), fig('t','rebel',2,1,TARGET)}, {initiative='imperial'})
  activate(e, 'h'); must(attack(e, 't', {6, 3, 6})); settle(e); eq(last(e, 'attack').damage, 5, 'ACP Scattergun: 2 more')
  local f = game(line(4), {fig('h','imperial',1,1,U.trandoshan), fig('t','rebel',3,1,TARGET)}, {initiative='imperial'})
  activate(f, 'h'); must(attack(f, 't', {6, 3, 6})); settle(f); eq(last(f, 'attack').damage, 3, 'not from 2 spaces away')
end
do -- Relentless: declaring an attack at a figure within 3 spaces, that figure suffers 1 strain
  local s = game(line(6), {fig('h','imperial',1,1,U.trandoshan), fig('t','rebel',4,1,HERO)}, {initiative='imperial'})
  activate(s, 'h'); must(attack(s, 't', {6, 3, 6})); settle(s)
  eq(s.figures.t.strain, 1, '3 spaces away: 1 strain')
  local f = game(line(6), {fig('h','imperial',1,1,U.trandoshan), fig('t','rebel',5,1,HERO)}, {initiative='imperial'})
  activate(f, 'h'); must(attack(f, 't', {6, 3, 6})); settle(f); eq(f.figures.t.strain, 0, '4 spaces away: none')
end
do -- Aim: if the Rebel Trooper has not left its square this activation, 1 more damage and 2 more accuracy
  local s = game(line(7), {fig('r','rebel',1,1,U.rebelTrooper), fig('t','imperial',7,1,TARGET)})
  activate(s, 'r'); must(attack(s, 't', {6, 1, 6})); settle(s) -- blue 6 (a2 d1), yellow 1 (a2 d1); white blank
  local a = last(s, 'attack'); eq(a.missed, false, '4 accuracy and 2 more reach 6 spaces'); eq(a.damage, 3)
  local m = game(line(8), {fig('r','rebel',1,1,U.rebelTrooper), fig('t','imperial',8,1,TARGET)})
  activate(m, 'r'); must(T.act(m, {type='move', to='2,1'})); must(attack(m, 't', {6, 1, 6})); settle(m)
  eq(last(m, 'attack').missed, true, 'after moving, no Aim')
end
do -- Distracting (Han Solo): a friendly figure next to Han defends with 1 more evade
  local s = game(line(5, 2), {fig('a','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,U.rebelTrooper), fig('h','rebel',3,2,U.han)}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 't', {2, 1, 2})) -- blue 2 (a3 d1 s1), green 1 (a2 d2); white 2: b1
  eq(s.pending, nil, 'the extra evade cancels the surge')
  local f = game(line(5, 2), {fig('a','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,U.rebelTrooper), fig('h','rebel',5,2,U.han)}, {initiative='imperial'})
  activate(f, 'a'); must(attack(f, 't', {2, 1, 2})); eq(f.pending.stage, 'surges', 'Han too far away')
end
do -- Protector (Chewbacca): a friendly figure next to him defends with 1 more block; one Sentinel or Protector an attack
  local s = game(line(5, 2), {fig('a','imperial',1,1,U.stormtrooper), fig('t','rebel',3,1,U.rebelTrooper), fig('c','rebel',3,2,U.chewbacca)}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 't', {2, 1, 2})); settle(s)
  eq(last(s, 'attack').block, 2, 'one rolled, one from Chewbacca')
end

-- Rerolls, surges and sight -------------------------------------------------------------------------------------------
do -- Inspiring (Luke Skywalker): another friendly figure within 3 spaces of him may reroll one die while attacking
  local s = game(line(8, 2), {fig('r','rebel',1,1,U.rebelTrooper), fig('l','rebel',1,2,U.luke), fig('t','imperial',3,1,TARGET)})
  activate(s, 'r'); must(attack(s, 't', {6, 1, 6}))
  yes(find(T.legal(s), 'reroll', 'ability', 'inspiring'), 'Luke beside him')
  local f = game(line(8, 2), {fig('r','rebel',1,1,U.rebelTrooper), fig('l','rebel',6,2,U.luke), fig('t','imperial',3,1,TARGET)})
  activate(f, 'r'); must(attack(f, 't', {6, 1, 6})); eq(f.pending, nil, 'Luke 5 spaces away: no reroll')
end
do -- Overload (Rebel Saboteur): the same surge ability may be used twice in one attack
  local s = game(line(4), {fig('a','rebel',1,1,U.rebelSaboteur), fig('t','imperial',3,1,TARGET)})
  activate(s, 'a'); must(attack(s, 't', {5, 6, 6})) -- red 5 (d2 s1), yellow 6 (a1 d1 s2): 3 surges; white blank
  local abilities = T.surgeAbilities(s.figures.a)
  local twice
  for _,o in ipairs(T.legal(s)) do
    if o.type=='surges' and #o.spend==2 and abilities[o.spend[1]].pierce==1 and abilities[o.spend[2]].pierce==1 then twice = o end
  end
  yes(twice, 'Pierce 1 twice'); must(T.act(s, twice)); eq(last(s, 'attack').pierce, 2)
end
do -- Priority Target (Elite Rebel Saboteur): figures do not block its line of sight
  local s = game(line(5), {fig('a','rebel',1,1,U.rebelSaboteurElite), fig('b','rebel',3,1,U.rebelTrooper), fig('t','imperial',5,1,TARGET)})
  eq(T.sight(s, 'a', 't'), true, 'past its friend')
  local f = game(line(5), {fig('a','rebel',1,1,U.rebelSaboteur), fig('b','rebel',3,1,U.rebelTrooper), fig('t','imperial',5,1,TARGET)})
  eq(T.sight(f, 'a', 't'), false, 'the regular Saboteur cannot')
end
do -- Epic Arsenal (General Weiss): any 3 attack dice, no more than 2 of one colour; Arsenal (IG-88): any 2
  local s = game(line(6, 2), {fig('w','imperial',1,1,U.generalWeiss), fig('t','rebel',5,1,TARGET)}, {initiative='imperial'})
  activate(s, 'w')
  local pools = {}
  for _,o in ipairs(T.legal(s)) do if o.type=='attack' and o.target=='t' then pools[o.pool] = true end end
  local n = 0 for _ in pairs(pools) do n = n+1 end
  eq(n, 16, 'every set of 3 from the 4 colours but three of one'); no(pools['red+red+red'])
  must(attack(s, 't', {1, 1, 1, 6}, {pool='blue+red+red', space=nil}))
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'blue red red')
  local g = game(line(6), {fig('i','imperial',1,1,U.ig88), fig('t','rebel',5,1,TARGET)}, {initiative='imperial'})
  activate(g, 'i')
  pools = {}
  for _,o in ipairs(T.legal(g)) do if o.type=='attack' then pools[o.pool] = true end end
  n = 0 for _ in pairs(pools) do n = n+1 end
  eq(n, 10, 'IG-88: every pair of colours')
end
do -- Covert (Mak, healthy): hostile figures 4 or more spaces away have no line of sight to him, and he does not block theirs
  local s = game(line(6), {fig('m','rebel',1,1,U.mak), fig('t','imperial',5,1,TARGET)})
  eq(T.sight(s, 't', 'm'), false, '4 spaces away, the Imperial cannot see Mak'); eq(T.sight(s, 'm', 't'), true, 'but Mak sees it')
  local n = game(line(6), {fig('m','rebel',1,1,U.mak), fig('t','imperial',4,1,TARGET)})
  eq(T.sight(n, 't', 'm'), true, '3 spaces away it can')
  local b = game(line(6), {fig('r','rebel',1,1,U.rebelTrooper), fig('m','rebel',2,1,U.mak), fig('x','imperial',6,1,TARGET)})
  eq(T.sight(b, 'x', 'r'), true, 'Mak does not block a line from 4 spaces away')
  b.figures.m.wounded = true
  eq(T.sight(b, 'x', 'r'), false, 'wounded, he does'); eq(T.sight(b, 'x', 'm'), true)
end
do -- Disabling Shot (Gideon, healthy): his ranged attacks gain a Stun surge ability
  local s = game(line(4), {fig('g','rebel',1,1,U.gideon), fig('t','imperial',3,1,TARGET)})
  local function stun(f) for _,ab in ipairs(T.surgeAbilities(f)) do if ab.stun then return true end end return false end
  yes(stun(s.figures.g), 'healthy'); s.figures.g.wounded = true; no(stun(s.figures.g), 'wounded')
end
do -- Ambush (Mak): 1 strain, attacking a figure that has no line of sight to him: the attack gains Pierce 2
  local s = game(line(6), {fig('m','rebel',1,1,U.mak), fig('t','imperial',5,1,TARGET)})
  activate(s, 'm')
  yes(find(T.legal(s), 'attack', 'with', 'ambush'), 'the target cannot see Mak (Covert)')
  must(attack(s, 't', {6, 6, 6}, {with='ambush'})); settle(s) -- blue 6, blue 6: a4 d2; white blank
  eq(s.figures.m.strain, 1); eq(last(s, 'attack').pierce, 2)
  local n = game(line(6), {fig('m','rebel',1,1,U.mak), fig('t','imperial',3,1,TARGET)})
  activate(n, 'm'); eq(find(T.legal(n), 'attack', 'with', 'ambush'), nil, 'a target that sees him')
end

-- Special actions -----------------------------------------------------------------------------------------------------
do -- Force Choke (Darth Vader): a hostile figure in sight suffers 2 damage and 1 strain
  local s = game(line(5), {fig('v','imperial',1,1,U.darthVader), fig('h','rebel',4,1,HERO), fig('x','rebel',5,1,HERO)}, {initiative='imperial'})
  activate(s, 'v')
  eq(find(T.legal(s), 'special', 'target', 'x'), nil, 'not out of sight')
  must(T.act(s, {type='special', ability='force-choke', target='h'}))
  eq(s.figures.h.damage, 2); eq(s.figures.h.strain, 1)
end
do -- Brutality (Darth Vader, Royal Guard Champion): two attacks, each at a different target
  local s = game(line(4, 2), {fig('v','imperial',1,1,U.darthVader), fig('a','rebel',2,1,TARGET), fig('b','rebel',2,2,TARGET)}, {initiative='imperial'})
  activate(s, 'v'); must(T.act(s, {type='special', ability='brutality'}))
  eq(s.pending.kind, 'followAttack')
  must(T.act(s, {type='followAttack', target='a'}, {random=script({1, 1, 3, 6})})); settle(s)
  eq(s.pending.kind, 'followAttack', 'a second attack')
  eq(find(T.legal(s), 'followAttack', 'target', 'a'), nil, 'not at the same target'); yes(find(T.legal(s), 'followAttack', 'target', 'b'))
  must(T.act(s, {type='followAttack', target='b'}, {random=script({1, 1, 3, 6})})); settle(s)
  yes(s.figures.a.damage>0 and s.figures.b.damage>0, 'both hit')
  eq(find(T.legal(s), 'attack'), nil, 'its attack for the activation is used')
end
do -- Get Into Position (Elite Rebel Trooper): both actions, for 4 movement points and Focus
  local s = game(line(8), {fig('r','rebel',1,1,U.rebelTrooperElite), fig('t','imperial',8,1,TARGET)})
  activate(s, 'r'); must(T.act(s, {type='special', ability='get-into-position'}))
  eq(s.active.actions, 0); eq(s.active.mp, 4); yes(s.figures.r.conditions.focused)
  local m = game(line(8), {fig('r','rebel',1,1,U.rebelTrooperElite), fig('t','imperial',8,1,TARGET)})
  activate(m, 'r'); must(T.act(m, {type='move', to='2,1'}))
  eq(find(T.legal(m), 'special', 'ability', 'get-into-position'), nil, 'not with one action left')
end
do -- Saber Strike (Luke Skywalker): a melee attack with a red and a yellow die, with Pierce 3
  local s = game(line(4), {fig('l','rebel',1,1,U.luke), fig('t','imperial',2,1,TARGET)})
  activate(s, 'l'); must(T.act(s, {type='special', ability='saber-strike'}))
  must(T.act(s, {type='followAttack', target='t'}, {random=script({1, 1, 6})})); settle(s) -- red 1 (d2), yellow 1 (a2 d1)
  eq(table.concat(last(s, 'attackDeclared').attackPool, ' '), 'red yellow'); eq(last(s, 'attack').pierce, 3)
end
do -- Slam (Chewbacca): one red die's damage to a hostile figure next to him, and a small one may be pushed 1 space
  local s = game(line(4, 3), {fig('c','rebel',2,2,U.chewbacca), fig('t','imperial',3,2,unit{health=10})})
  activate(s, 'c'); must(T.act(s, {type='special', ability='slam', target='t'}, {random=script({3})}))
  eq(s.figures.t.damage, 3, 'red 3, not reduced by block')
  eq(s.pending.kind, 'push'); yes(find(T.legal(s), 'push', 'to', '4,2'))
  must(T.act(s, {type='push', to='4,2'})); eq(s.figures.t.x, 4)
end
do -- Command (Gideon): 2 strain; another friendly figure within 3 spaces may interrupt to move or attack
  local s = game(line(8, 2), {fig('g','rebel',1,1,U.gideon), fig('r','rebel',3,1,U.rebelTrooper), fig('f','rebel',5,2,U.rebelTrooper), fig('e','imperial',8,1,TARGET)})
  activate(s, 'g')
  eq(find(T.legal(s), 'special', 'target', 'f'), nil, '4 spaces away')
  must(T.act(s, {type='special', ability='command', target='r'}))
  eq(s.figures.g.strain, 2); yes(find(T.legal(s), 'ordered', 'target', 'e'), 'may attack'); yes(find(T.legal(s), 'ordered', 'to', '4,1'), 'or move')
end
do -- General's Orders (General Weiss): up to 2 other friendly figures may each interrupt to move
  local s = game(line(8, 4), {fig('w','imperial',1,1,U.generalWeiss), fig('a','imperial',4,1,U.stormtrooper), fig('b','imperial',4,3,U.stormtrooper), fig('h','rebel',8,4,TARGET)}, {initiative='imperial'})
  activate(s, 'w')
  local both = find(T.legal(s), 'special', 'target2', 'b')
  yes(both and both.target=='a', 'two figures at once'); must(T.act(s, both))
  eq(s.pending.figure, 'a'); eq(find(T.legal(s), 'ordered', 'target', 'h'), nil, 'a move, not an attack')
  must(T.act(s, {type='ordered', to='5,1'})); eq(s.pending.figure, 'b'); must(T.act(s, {type='ordered', to='5,3'}))
  eq(s.figures.a.x, 5); eq(s.figures.b.x, 5); eq(s.pending, nil)
end

-- Interrupts ------------------------------------------------------------------------------------------------------------
do -- Executor (Royal Guard Champion): a friendly figure within 3 spaces is defeated: move up to 2, then attack; once a round
  local s = game(line(6, 2), {fig('h','rebel',4,1,unit{hero=true, endurance=4, attack=SHOOTER.attack}), fig('st','imperial',2,1,U.stormtrooper), fig('s2','imperial',3,2,U.stormtrooper),
    fig('c','imperial',1,2,U.royalGuardChampion)})
  activate(s, 'h'); must(attack(s, 'st', {3, 3, 6})); settle(s) -- blue 3, blue 3: d4; black 6: b1
  eq(s.figures.st.alive, false)
  eq(s.pending.kind, 'order'); eq(s.pending.figure, 'c'); eq(T.chooser(s), 'imperial')
  must(T.act(s, {type='ordered', to='3,1'}))
  yes(find(T.legal(s), 'ordered', 'target', 'h'), 'then an attack'); must(T.act(s, {type='ordered'}))
  eq(s.pending, nil); eq(T.chooser(s), 'rebel', 'back to the hero\'s activation')
  must(attack(s, 's2', {3, 3, 6})); settle(s); eq(s.figures.s2.alive, false); eq(s.pending, nil, 'once a round')
end
do -- Forward Vengeance (Elite Royal Guard): a friendly non-Guardian next to it is defeated: focused, and may move 1 space
  local s = game(line(6, 2), {fig('h','rebel',5,1,SHOOTER), fig('st','imperial',2,1,U.stormtrooper), fig('g','imperial',1,2,U.royalGuardElite)})
  activate(s, 'h'); must(attack(s, 'st', {3, 3, 4})); settle(s) -- d4; black 4: evade, and Sentinel's block: 3 dealt
  yes(s.figures.g.conditions.focused); eq(s.pending.kind, 'order'); eq(s.pending.figure, 'g')
  yes(find(T.legal(s), 'ordered', 'to', '2,2')); eq(find(T.legal(s), 'ordered', 'to', '3,2'), nil, '1 space only')
end
do -- Return Fire (Han Solo): an attack at him in which he suffers no damage: he may interrupt to attack the attacker
  local s = game(line(5), {fig('a','imperial',1,1,U.stormtrooper), fig('h','rebel',4,1,U.han)}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 'h', {6, 6, 1})); settle(s) -- blue 6 (a2 d1), green 6 (a1 s1); white 1: b1 e1
  eq(last(s, 'attack').dealt, 0)
  eq(s.pending.kind, 'order'); eq(T.chooser(s), 'rebel'); yes(find(T.legal(s), 'ordered', 'target', 'a'))
  must(T.act(s, {type='ordered'})); eq(s.pending, nil)
end
do -- Quick Draw (Jyn): 2 strain as a hostile figure starts its activation: interrupt to attack it with her pistol
  local s = game(line(5), {fig('j','rebel',1,1,U.jyn), fig('a','imperial',4,1,TARGET)}, {initiative='imperial'})
  activate(s, 'a')
  eq(s.pending.kind, 'order'); eq(T.chooser(s), 'rebel'); yes(find(T.legal(s), 'ordered', 'target', 'a'))
  must(T.act(s, {type='ordered', target='a'}, {random=script({1, 1, 6})})); settle(s) -- green 1, green 1: a4 d4
  eq(s.figures.j.strain, 2); eq(s.figures.a.damage, 4)
  while s.pending do must(T.act(s, {type='ordered'})) end -- Opportunist's move, declined
  eq(T.chooser(s), 'imperial', 'the Imperial activation carries on')
end
do -- Opportunist (Jyn, healthy): after an attack that dealt damage, she may move 1 space
  local s = game(line(5), {fig('j','rebel',1,1,U.jyn), fig('a','imperial',4,1,TARGET)})
  activate(s, 'j'); must(attack(s, 'a', {1, 1, 6})); settle(s)
  eq(s.pending.kind, 'order'); eq(s.pending.figure, 'j'); yes(find(T.legal(s), 'ordered', 'to', '2,1'))
  eq(find(T.legal(s), 'ordered', 'to', '3,1'), nil, '1 space')
end

-- The whole roster in seeded battles of random legal choices: every state checked, every key distinct ------------------
do
  local MAP = {rows={'............', '............', '...bb.......', '...bb...dd..', '........dd..', '............',
    '............', '......x.....', '............', '............'}, walls={'6,6 E', '6,7 E'}}
  local function generator(seed)
    local x = seed % 2147483646 + 1
    return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
  end
  local function group(id, side, unitId, at) local g = {id=id, side=side, unit=unitId, figures={}}
    for i,p in ipairs(at) do g.figures[i] = {id=id..i, at=p} end
    return g
  end
  for seed=1,2 do
    local random = generator(seed)
    local s = T.new{map=MAP, mode='campaign', threat=0, threatLevel=2, groups={
      group('luke', 'rebel', 'luke', {{1,8}}), group('han', 'rebel', 'han', {{2,8}}), group('chewie', 'rebel', 'chewbacca', {{3,9}}),
      group('gideon', 'rebel', 'gideon', {{1,10}}), group('jyn', 'rebel', 'jyn', {{2,10}}), group('mak', 'rebel', 'mak', {{3,10}}),
      group('troopers', 'rebel', 'rebelTrooperElite', {{4,10}, {5,10}, {4,9}}), group('saboteurs', 'rebel', 'rebelSaboteurElite', {{5,9}, {1,9}}),
      group('vader', 'imperial', 'darthVader', {{11,1}}), group('champion', 'imperial', 'royalGuardChampion', {{12,2}}),
      group('weiss', 'imperial', 'generalWeiss', {{9,1}}), group('ig88', 'imperial', 'ig88', {{12,4}}),
      group('hunters', 'imperial', 'trandoshanElite', {{11,3}, {12,3}}), group('guards', 'imperial', 'royalGuardElite', {{10,3}, {11,4}}),
      group('nexu', 'imperial', 'nexuElite', {{7,1}}), group('officer', 'imperial', 'officerElite', {{12,1}}),
    }}
    local choices = 0
    while not T.lastSide(s) and s.round<=4 and not s.stalled do
      local opts = T.legal(s)
      assert(#opts>0, 'seed '..seed..': no choice in round '..s.round)
      local seen, byType, kinds = {}, {}, {}
      for _,o in ipairs(opts) do
        assert(not seen[o.key], 'seed '..seed..': two choices share the key '..o.key); seen[o.key] = true
        if not byType[o.type] then byType[o.type] = {}; kinds[#kinds+1] = o.type end
        table.insert(byType[o.type], o)
      end
      -- mostly fight, sometimes anything
      local list = (random(10)<=6 and (byType.attack or byType.special or byType.followAttack or byType.ordered)) or byType[kinds[random(#kinds)]]
      local choice = list[random(#list)]
      local ok, why = T.act(s, choice, {random=random})
      assert(ok, 'seed '..seed..': a legal choice was refused: '..choice.key..' ('..tostring(why)..')')
      local err = T.check(s)
      assert(err==nil, 'seed '..seed..' after '..choice.key..': '..tostring(err))
      choices = choices+1
      assert(choices<20000, 'seed '..seed..': never ends')
    end
    print('roster battle '..seed..': round '..s.round..', '..choices..' choices, '..(T.lastSide(s) or 'no side')..' left')
  end
end

print('Imperial Assault roster tests passed')
