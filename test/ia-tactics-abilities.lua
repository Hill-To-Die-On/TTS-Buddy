-- Imperial Assault tactics: card abilities and the attack steps the Rules Reference Guide defines (rerolls, Cleave,
-- attribute tests and the like), and the rulings it settled, each with its own small position.
-- Rolls are scripted: attack dice first, then defence dice, then any rerolls in the order made. Faces (mod order):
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
local function copy(u, extra) local o = {} for k,v in pairs(u) do o[k] = v end for k,v in pairs(extra or {}) do o[k] = v end return o end
local function unit(o) o = o or {}
  return {name=o.name or 'Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, size=o.size,
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance, wounded=o.wounded,
    traits=o.traits, keywords=o.keywords, abilities=o.abilities, elite=o.elite, attributes=o.attributes, figures=o.figures}
end
local function fig(id, side, x, y, u, extra) local f = {id=id, side=side, at={x,y}, unit=u or unit()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function attack(s, target, faces, space) return T.act(s, {type='attack', target=target, space=space}, {random=script(faces)}) end
local HERO = unit{hero=true, health=10, endurance=4, speed=4, wounded={speed=3, endurance=3}}

-- Rerolls (Attacks step 3: each die at most once an attack) ------------------------------------------------------
do -- Squad Training: a Trooper beside another friendly Trooper may reroll one attack die
  local trooper = copy(U.stormtrooper)
  local s = game(line(6, 2), {fig('a','imperial',1,1,trooper,{group='st'}), fig('b','imperial',1,2,trooper,{group='st'}), fig('t','rebel',4,1,unit{health=20})}, {initiative='imperial'})
  activate(s, 'a')
  must(attack(s, 't', {6, 6, 6})) -- blue 6 (a2 d1), green 6 (a1 s1), white blank
  eq(s.pending.stage, 'rerolls'); eq(T.chooser(s), 'imperial')
  local opts = T.legal(s)
  eq(count(opts, 'reroll'), 3, 'either attack die, or none'); yes(find(opts, 'reroll', 'die', 1))
  must(T.act(s, {type='reroll', ability='squad-training', die=1}, {random=script({4})})) -- blue becomes 4: a3 d2
  eq(last(s, 'reroll').face, 4)
  eq(find(T.legal(s), 'reroll', 'ability', 'squad-training'), nil, 'the ability is spent')
  must(T.act(s, {type='surges', spend={}}))
  eq(last(s, 'attack').dealt, 2); eq(last(s, 'attack').accuracy, 4)
  local alone = game(line(6), {fig('a','imperial',1,1,trooper), fig('t','rebel',4,1,unit{health=20})}, {initiative='imperial'})
  activate(alone, 'a'); must(attack(alone, 't', {4, 4, 6}))
  eq(alone.pending, nil, 'no Trooper beside it: no reroll, and no surges to spend')
end
do -- two reroll abilities never reroll the same die twice
  local both = unit{traits={'trooper'}, attack={type='ranged', dice={'blue', 'green'}, surges={}},
    abilities={{id='squad-training'}, {id='targeting-computer'}}}
  local s = game(line(6, 2), {fig('a','imperial',1,1,both,{group='g'}), fig('b','imperial',1,2,both,{group='g'}), fig('t','rebel',4,1,unit{health=20})}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 't', {6, 6, 6}))
  must(T.act(s, {type='reroll', ability='targeting-computer', die=1}, {random=script({4})}))
  local opts = T.legal(s)
  eq(find(opts, 'reroll', 'die', 1), nil, 'die 1 was rerolled already'); yes(find(opts, 'reroll', 'die', 2))
end
do -- Cower: an Officer defending beside a friendly figure may reroll one defence die; the defender chooses
  local s = game(line(6), {fig('h','rebel',1,1,HERO), fig('o','imperial',4,1,copy(U.officer)), fig('x','imperial',5,1)})
  activate(s, 'h'); must(attack(s, 'o', {4, 4})) -- blue 4: a3 d2; white 4: dodge
  eq(s.pending.stage, 'defenceRerolls'); eq(T.chooser(s), 'imperial')
  yes(find(T.legal(s), 'reroll', 'ability', 'cower'))
  must(T.act(s, {type='reroll', ability='cower', die=1}, {random=script({6})})) -- the officer rerolls its dodge: oops, a blank
  eq(last(s, 'attack').dealt, 2)
end
do -- Foresight: Diala may pay 1 strain while defending to reroll a defence die, never past her endurance
  local diala = copy(U.diala)
  local s = game(line(6), {fig('d','rebel',4,1,diala,{strain=4}), fig('e','imperial',1,1)}, {initiative='imperial'})
  activate(s, 'e'); must(attack(s, 'd', {4, 6})) -- blue 4: a3 d2; white blank
  yes(find(T.legal(s), 'reroll', 'ability', 'foresight'))
  must(T.act(s, {type='reroll', ability='foresight', die=1}, {random=script({4})})) -- dodge
  eq(s.figures.d.strain, 5); eq(last(s, 'attack').missed, true)
  local full = game(line(6), {fig('d','rebel',4,1,diala,{strain=5}), fig('e','imperial',1,1)}, {initiative='imperial'})
  activate(full, 'e'); must(attack(full, 'd', {4, 6})); eq(full.pending, nil, 'no strain left to pay')
end

-- Defending abilities ---------------------------------------------------------------------------------------------
do -- Sentinel: +1 block while a friendly non-Guardian beside the Royal Guard defends; one such ability an attack
  local guard = copy(U.royalGuard)
  local s = game(line(6, 2), {fig('h','rebel',1,1,HERO), fig('t','imperial',4,1,unit{defence={'black'}}), fig('g','imperial',5,1,guard,{group='rg'}), fig('g2','imperial',5,2,guard,{group='rg'})})
  activate(s, 'h'); must(attack(s, 't', {4, 3})) -- blue 4: a3 d2; black 3: block 1
  eq(last(s, 'attack').block, 2, '1 rolled and 1 from one Sentinel, not two'); eq(last(s, 'attack').dealt, 0)
  local g = game(line(6, 2), {fig('h','rebel',1,1,HERO), fig('g','imperial',4,1,guard,{group='rg'}), fig('g2','imperial',5,1,guard,{group='rg'})})
  activate(g, 'h'); must(attack(g, 'g', {4, 3}))
  eq(last(g, 'attack').block, 1, 'a Guardian gets no Sentinel')
end
do -- Cunning: while defending, each evade adds a block; a Weakened Nexu loses an evade first (FAQ)
  local nexu = copy(U.nexu)
  local s = game(line(6), {fig('h','rebel',1,1,HERO), fig('n','imperial',3,1,nexu)})
  activate(s, 'h'); must(attack(s, 'n', {4, 1}, '3,1')) -- blue 4: a3 d2; white 1: block 1, evade 1 (the 2x1 Nexu: target its square 3,1)
  eq(last(s, 'attack').block, 2)
  local w = game(line(6), {fig('h','rebel',1,1,HERO), fig('n','imperial',3,1,nexu,{conditions={'weakened'}})})
  activate(w, 'h'); must(attack(w, 'n', {4, 1}, '3,1'))
  eq(last(w, 'attack').block, 1, 'the evade went to Weakened before Cunning')
end
do -- Vengeance: a Royal Guard becomes focused when a friendly non-Guardian beside it is defeated
  local s = game(line(6), {fig('h','rebel',1,1,unit{hero=true, endurance=4, attack={type='ranged', dice={'red','blue'}, surges={}}}), fig('t','imperial',3,1,unit{health=2}), fig('g','imperial',4,1,copy(U.royalGuard))})
  activate(s, 'h'); must(attack(s, 't', {3, 4, 6}))
  eq(s.figures.t.alive, false); yes(s.figures.g.conditions.focused)
end
do -- Last Stand: when an elite Stormtrooper is defeated, another figure in its group becomes focused
  local elite = copy(U.stormtrooperElite)
  local s = game(line(6), {fig('h','rebel',1,1,unit{hero=true, endurance=4, attack={type='ranged', dice={'red','blue'}, surges={}}}),
    fig('a','imperial',3,1,elite,{group='e', damage=4}), fig('b','imperial',6,1,elite,{group='e'})})
  activate(s, 'h'); must(attack(s, 'a', {3, 4, 6}))
  eq(s.figures.a.alive, false); yes(s.figures.b.conditions.focused)
end
do -- Rage: Gaarkhan becomes focused after an attack in which he suffered 3 or more damage, unless it wounded him (FAQ)
  local g = copy(U.gaarkhan)
  local s = game(line(6), {fig('g','rebel',3,1,g), fig('e','imperial',1,1,unit{attack={type='ranged', dice={'red','blue'}, surges={}}})}, {initiative='imperial'})
  activate(s, 'e'); must(attack(s, 'g', {3, 4, 6, 4})) -- red 3 + blue 4: 5 damage; black 6: block 1... then black 4
  yes(s.figures.g.conditions.focused, 'suffered 4')
  local w = game(line(6), {fig('g','rebel',3,1,g,{damage=12}), fig('e','imperial',1,1,unit{attack={type='ranged', dice={'red','blue'}, surges={}}})}, {initiative='imperial'})
  activate(w, 'e'); must(attack(w, 'g', {3, 4, 4}))
  yes(w.figures.g.wounded); no(w.figures.g.conditions.focused, 'wounded by it')
end

-- Attacking abilities ---------------------------------------------------------------------------------------------
do -- Cleave: after the target suffers damage, another hostile figure the attacker could target suffers the Cleave
   -- value, not reduced by block; conditions stay on the target
  local nexu = copy(U.nexu)
  local s = game(line(4, 3), {fig('n','imperial',2,2,nexu), fig('t','rebel',4,2,unit{health=20}), fig('u','rebel',2,1,unit{health=20, defence={'black'}}), fig('far','rebel',4,3,unit{})}, {initiative='imperial'})
  activate(s, 'n')
  eq(s.figures.n.w, 2, 'the nexu is 2 by 1: it stands on 2,2 and 3,2')
  must(attack(s, 't', {1, 5, 6})) -- red 1: 2; green 5: d1 s1; white blank
  must(T.act(s, {type='surges', spend={1}})) -- cleave 1
  eq(s.pending.stage, 'cleave')
  local opts = T.legal(s)
  yes(find(opts, 'cleave', 'target', 'u')); eq(find(opts, 'cleave', 'target', 't'), nil, 'a different figure'); yes(find(opts, 'cleave'))
  must(T.act(s, {type='cleave', target='u'}))
  eq(s.figures.u.damage, 1, 'not reduced by its black die'); yes(s.figures.t.conditions.bleeding, 'the Nexu always bleeds its target')
  no(s.figures.u.conditions.bleeding, 'but not the cleaved figure')
  local miss = game(line(4, 3), {fig('n','imperial',2,2,nexu), fig('t','rebel',4,2,unit{health=20}), fig('u','rebel',2,1,unit{})}, {initiative='imperial'})
  activate(miss, 'n'); must(attack(miss, 't', {1, 5, 4})); must(T.act(miss, {type='surges', spend={1}}))
  eq(miss.pending, nil, 'a dodge: no damage, no Cleave')
end
do -- Havoc Shot: Fenn may pay 1 strain while attacking with a ranged weapon for Blast 1
  local fenn = copy(U.fenn)
  local s = game(line(5, 2), {fig('f','rebel',1,1,fenn), fig('t','imperial',4,1,unit{health=20}), fig('n','imperial',4,2,unit{health=20})})
  activate(s, 'f'); must(attack(s, 't', {4, 4, 6}))
  local opts = T.legal(s)
  local havoc
  for _,o in ipairs(opts) do if o.type=='surges' and #o.spend==1 then local ab = T.surgeAbilities(s.figures.f)[o.spend[1]]; if ab.ability=='havoc-shot' then havoc = o end end end
  yes(havoc, 'offered with no surge rolled')
  must(T.act(s, havoc))
  eq(s.figures.f.strain, 1); eq(s.figures.n.damage, 1, 'blast 1 on the figure beside the target')
end
do -- Precise Strike: Diala pays 2 strain declaring a melee attack to take a die out of the defence pool, once an activation
  local diala = copy(U.diala)
  local s = game(line(4), {fig('d','rebel',1,1,diala), fig('t','imperial',2,1,unit{health=20, defence={'black','white'}})})
  activate(s, 'd')
  local v = find(T.legal(s), 'attack', 'with', 'precise-strike'); yes(v, 'offered')
  must(T.act(s, {type='attack', target='t', with='precise-strike', remove=1}, {random=script({1, 2, 6})})) -- green 1: a2 d2; yellow 2: a1 d1 s1; only the white die rolls: blank
  eq(s.figures.d.strain, 2); eq(#last(s, 'attackDeclared').defencePool, 1)
end
do -- Charge: Gaarkhan pays 2 strain to move up to his speed, then may make a melee attack, in one special action
  local g = copy(U.gaarkhan)
  local s = game(line(6), {fig('g','rebel',1,1,g), fig('t','imperial',5,1,unit{health=20})})
  activate(s, 'g')
  yes(find(T.legal(s), 'special', 'to', '4,1'))
  must(T.act(s, {type='special', ability='charge', to='4,1'}))
  eq(s.figures.g.x, 4); eq(s.figures.g.strain, 2); eq(s.pending.kind, 'followAttack')
  yes(find(T.legal(s), 'followAttack', 'target', 't'))
  must(T.act(s, {type='followAttack', target='t'}, {random=script({1, 2, 6})}))
  eq(s.active.actions, 1); eq(find(T.legal(s), 'special', 'ability', 'charge'), nil, 'once an activation')
end
do -- Pounce: the Nexu places itself within 3 spaces, then may attack; a figure with a card attacks once an activation
  local nexu = copy(U.nexu)
  local s = game(line(8, 2), {fig('n','imperial',1,1,nexu), fig('t','rebel',6,1,unit{health=20})}, {initiative='imperial'})
  activate(s, 'n')
  yes(find(T.legal(s), 'special', 'to', '4,1:2x1')); eq(find(T.legal(s), 'special', 'to', '6,2:2x1'), nil, 'too far')
  must(T.act(s, {type='special', ability='pounce', to='4,1:2x1'}))
  must(T.act(s, {type='followAttack', target='t'}, {random=script({1, 2, 6})}))
  eq(find(T.legal(s), 'attack'), nil, 'it attacked in the Pounce, so no second attack')
end
do -- Executive Order: another friendly figure within 2 spaces may move or attack at once; that attack is outside its
   -- activation, so it does not count toward its own limit (Attacks); in a skirmish Order gives 2 movement points
  local s = game(line(8), {fig('o','imperial',1,1,copy(U.officerElite)), fig('st','imperial',2,1,copy(U.stormtrooper)), fig('h','rebel',6,1,unit{health=20})}, {initiative='imperial'})
  activate(s, 'o'); must(T.act(s, {type='special', ability='executive-order', target='st'}))
  yes(find(T.legal(s), 'ordered', 'target', 'h'), 'may attack'); yes(find(T.legal(s), 'ordered', 'to', '5,1'), 'or move')
  must(T.act(s, {type='ordered', target='h'}, {random=script({4, 4, 6})}))
  yes(last(s, 'attack')); eq(s.groups.st.used, 0, 'the trooper has not activated')
  local k = game(line(8), {fig('o','imperial',1,1,copy(U.officer)), fig('st','imperial',2,1,copy(U.stormtrooper)), fig('h','rebel',8,1)}, {initiative='imperial', mode='skirmish'})
  activate(k, 'o'); must(T.act(k, {type='special', ability='order', target='st'}))
  yes(find(T.legal(k), 'ordered', 'to', '4,1')); eq(find(T.legal(k), 'ordered', 'to', '5,1'), nil, 'skirmish: 2 movement points')
end
do -- special actions are once an activation (Actions)
  local s = game(line(8), {fig('o','imperial',1,1,copy(U.officer)), fig('st','imperial',2,1,copy(U.stormtrooper)), fig('h','rebel',8,1)}, {initiative='imperial'})
  activate(s, 'o'); must(T.act(s, {type='special', ability='order', target='st'})); must(T.act(s, {type='ordered'}))
  eq(find(T.legal(s), 'special'), nil)
end
do -- Bleeding (its card, read 12 November): only the figure's own actions in its own activation cost it the strain
  local s = game(line(8), {fig('o','imperial',1,1,copy(U.officerElite)), fig('st','imperial',2,1,copy(U.stormtrooper), {conditions={'bleeding'}}),
    fig('h','rebel',6,1,unit{health=20})}, {initiative='imperial'})
  activate(s, 'o'); must(T.act(s, {type='special', ability='executive-order', target='st'}))
  must(T.act(s, {type='ordered', target='h'}, {random=script({4, 4, 6})}))
  eq(s.figures.st.damage, 0, 'an attack ordered in another figure\'s activation costs it nothing')
  s = game(line(8), {fig('o','imperial',1,1,copy(U.officer)), fig('st','imperial',2,1,copy(U.stormtrooper), {conditions={'bleeding'}}), fig('h','rebel',8,1)}, {initiative='imperial'})
  activate(s, 'o'); must(T.act(s, {type='special', ability='order', target='st'})); must(T.act(s, {type='ordered', to='4,1'}))
  eq(s.figures.st.damage, 0, 'nor does a move ordered by another')
end
do -- Bleeding: discarding it is a special action, so once an activation, and that action costs no strain
  local s = game(line(8), {fig('h','rebel',1,1,HERO,{conditions={'bleeding'}}), fig('e','imperial',8,1)})
  activate(s, 'h'); must(T.act(s, {type='recover', condition='bleeding'})); eq(s.figures.h.strain, 0, 'the discard is free')
  s.figures.h.conditions.bleeding = true
  eq(find(T.legal(s), 'recover', 'condition', 'bleeding'), nil, 'bleeding again, it cannot be discarded twice in one activation')
  must(T.act(s, {type='move', to='2,1'})); eq(s.figures.h.strain, 1, 'and the next action costs a strain')
end
do -- Tripod: the E-Web cannot leave its square once it has attacked this activation, nor attack once it has left
  local s = game(line(8), {fig('e','imperial',1,1,copy(U.eweb)), fig('h','rebel',6,1,unit{health=30})}, {initiative='imperial'})
  activate(s, 'e'); must(attack(s, 'h', {4, 1, 2, 6})); if s.pending then must(T.act(s, {type='surges', spend={}})) end
  eq(find(T.legal(s), 'move'), nil, 'no moving after attacking')
  local m = game(line(8), {fig('e','imperial',1,1,copy(U.eweb)), fig('h','rebel',6,1,unit{health=30})}, {initiative='imperial'})
  activate(m, 'e'); must(T.act(m, {type='move', to='2,1'}))
  eq(find(T.legal(m), 'attack'), nil, 'no attacking after moving')
end
do -- Non-Sentient: the Nexu cannot interact
  local s = game({rows={'...'}, points={{kind='terminal', id='t', at='2,1'}}}, {fig('n','imperial',1,1,copy(U.nexu,{size=nil})), fig('h','rebel',3,1)}, {initiative='imperial', mode='skirmish'})
  activate(s, 'n'); eq(find(T.legal(s), 'interact'), nil)
end
do -- Lone Wolf: Fenn, healthy, ends his activation with no friendly figure beside him: he recovers 1 strain
  local fenn = copy(U.fenn)
  local s = game(line(6), {fig('f','rebel',1,1,fenn,{strain=2}), fig('e','imperial',6,1)})
  activate(s, 'f'); must(T.act(s, {type='end'})); eq(s.figures.f.strain, 1)
  local p = game(line(6), {fig('f','rebel',1,1,fenn,{strain=2}), fig('r','rebel',2,1,HERO), fig('e','imperial',6,1)})
  activate(p, 'f'); must(T.act(p, {type='end'})); eq(p.figures.f.strain, 2, 'a friend beside him')
  local w = game(line(6), {fig('f','rebel',1,1,fenn,{strain=2, wounded=true}), fig('e','imperial',6,1)})
  activate(w, 'f'); must(T.act(w, {type='end'})); eq(w.figures.f.strain, 2, 'wounded: no Lone Wolf')
end

-- End of the round -----------------------------------------------------------------------------------------------
do -- Self-Destruct: at the end of a round the Imperial player may roll a red die for a Probe Droid: every figure beside
   -- it suffers that much damage, then the droid is defeated
  local s = game(line(5, 2), {fig('h','rebel',2,1,HERO), fig('p','imperial',3,1,copy(U.probeDroid)), fig('q','imperial',4,2,unit{})})
  activate(s, 'h'); must(T.act(s, {type='end'})); activate(s, 'p'); must(T.act(s, {type='end'})); activate(s, 'q'); must(T.act(s, {type='end'}))
  eq(s.pending.kind, 'endOfRound'); eq(T.chooser(s), 'imperial'); eq(s.round, 1, 'the round waits for the choice')
  yes(find(T.legal(s), 'endOfRound', 'figure', 'p')); yes(find(T.legal(s), 'endOfRound'))
  must(T.act(s, {type='endOfRound', figure='p'}, {random=script({3})})) -- red 3: 3 damage
  eq(s.figures.h.damage, 3); eq(s.figures.q.damage, 3, 'friend or foe'); eq(s.figures.p.alive, false)
  eq(s.round, 2); eq(s.pending, nil)
  local k = game(line(5), {fig('h','rebel',1,1,HERO), fig('p','imperial',3,1,copy(U.probeDroid))})
  activate(k, 'h'); must(T.act(k, {type='end'})); activate(k, 'p'); must(T.act(k, {type='end'}))
  must(T.act(k, {type='endOfRound'})); eq(k.figures.p.alive, true); eq(k.round, 2)
end

-- Attribute tests (Attribute Tests) --------------------------------------------------------------------------------
do
  local tech = unit{hero=true, endurance=4, attributes={tech={'blue', 'yellow'}}}
  local s = game(line(4), {fig('h','rebel',1,1,tech), fig('e','imperial',4,1,unit{elite=true}), fig('r','imperial',3,1,unit{elite=false})})
  local pass, got = T.test(s, 'h', 'tech', 1, script({2, 1})) -- blue 2: one surge; yellow 1: none
  eq(pass, true); eq(got, 1)
  pass = T.test(s, 'h', 'tech', 1, script({6, 1})); eq(pass, false)
  eq(T.test(s, 'e', 'tech', 1), true, 'an elite figure gets one success'); eq(T.test(s, 'r', 'tech', 1), false, 'a regular one fails')
  -- a test needing two successes: the failure leaves its successes beside the subject for the next try
  pass, got = T.test(s, 'h', 'tech', 2, script({2, 1}), 'terminal-1'); eq(pass, false); eq(got, 1)
  pass, got = T.test(s, 'h', 'tech', 2, script({6, 3}), 'terminal-1'); eq(pass, true, 'the token adds its success'); eq(got, 2)
  -- focused adds a green die, then goes
  s.figures.h.conditions.focused = true
  pass, got = T.test(s, 'h', 'tech', 2, script({6, 1, 6}), 'terminal-2') -- green 6: a surge
  eq(got, 1); no(s.figures.h.conditions.focused)
end

-- Rulings the guide settled ---------------------------------------------------------------------------------------
do -- Massive: an AT-ST may stop on figures; they are pushed to the closest empty squares, its friends first, and it
   -- moves no more this activation
  local s = game(line(6, 3), {fig('a','imperial',1,1,copy(U.atst)), fig('h','rebel',3,1,HERO), fig('h2','rebel',6,3,HERO)}, {initiative='imperial'})
  activate(s, 'a'); must(T.act(s, {type='move', to='2,1:2x2'}))
  eq(T.check(s), nil); yes(s.figures.h.x~=3 or s.figures.h.y>2, 'the hero was pushed off'); yes(last(s, 'pushed'))
  eq(find(T.legal(s), 'move'), nil, 'no more moving'); eq(find(T.legal(s), 'spend'), nil)
end
do -- an attack on a large figure targets one of its squares: sight, counting and Blast all use that square, and Blast
   -- does not hit the large target itself (Large Figures, Blast)
  local w = unit{attack={type='ranged', dice={'red','blue'}, surges={{cost=1, blast=1}}}}
  local s = game(line(7, 3), {fig('a','rebel',1,1,w), fig('b','imperial',4,1,unit{size={2,2}, health=20}), fig('n','imperial',6,1,unit{health=20}), fig('m','imperial',3,3,unit{health=20})})
  activate(s, 'a')
  yes(find(T.legal(s), 'attack', 'space', '4,1')); yes(find(T.legal(s), 'attack', 'space', '5,2'))
  must(attack(s, 'b', {5, 3, 6}, '5,2')) -- red 5: 2 and a surge; blue 3: a4 d2 (the square is 4 away); white blank
  must(T.act(s, {type='surges', spend={1}}))
  eq(s.figures.n.damage, 1, 'beside the targeted square'); eq(s.figures.m.damage, 0, 'beside the figure, not the square'); eq(s.figures.b.damage, 4)
end
do -- a group deployed during the round enters ready, and may activate this round (Deployment)
  local s = game(line(6), {fig('h','rebel',1,1,HERO), fig('i','imperial',6,1)})
  T.deploy(s, {id='late', unit='stormtrooper', at={4,1}})
  eq(s.groups.late.used, 0)
end
do -- Recover heals even when the attack misses; Focus needs the target to suffer damage (Miss, Focus)
  local w = unit{attack={type='ranged', dice={'blue'}, surges={{cost=1, heal=2}, {cost=1, focus=true}}}}
  local s = game(line(4), {fig('a','imperial',1,1,w,{damage=3}), fig('t','rebel',3,1)}, {initiative='imperial'})
  activate(s, 'a'); must(attack(s, 't', {2, 4})) -- blue 2: a3 d1 s1; white dodge
  must(T.act(s, {type='surges', spend={1}})); eq(s.figures.a.damage, 1, 'healed on a miss')
  local f = game(line(4), {fig('a','imperial',1,1,w), fig('t','rebel',3,1,unit{defence={'black'}})}, {initiative='imperial'})
  activate(f, 'a'); must(attack(f, 't', {2, 2})) -- 1 damage against 3 block
  must(T.act(f, {type='surges', spend={2}})); no(f.figures.a.conditions.focused, 'no damage, no focus')
end
do -- Weakened: 1 fewer surge attacking, 1 fewer evade defending; it goes at the end of the figure's own activation
  local s = game(line(4), {fig('a','imperial',1,1,unit{attack={type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}},{conditions={'weakened'}}), fig('t','rebel',3,1)}, {initiative='imperial'})
  activate(s, 'a'); eq(find(T.legal(s), 'recover', 'condition', 'weakened'), nil, 'no action discards it')
  must(attack(s, 't', {2, 6})); eq(s.pending, nil, 'its only surge is lost')
  must(T.act(s, {type='end'})); no(s.figures.a.conditions.weakened, 'gone at the end of its activation')
  local d = game(line(4), {fig('h','rebel',1,1,HERO), fig('t','imperial',3,1,unit{conditions=nil},{conditions={'weakened'}})})
  activate(d, 'h'); must(attack(d, 't', {4, 1})) -- blue 4: a3 d2; white 1: block 1, evade 1
  eq(last(d, 'attack').block, 1, 'the block stays'); eq(d.pending, nil)
end
do -- Stunned: an ordered figure that is stunned cannot leave its square (Stunned: not of its own accord)
  local s = game(line(8), {fig('o','imperial',1,1,copy(U.officer)), fig('st','imperial',2,1,copy(U.stormtrooper),{conditions={'stunned'}}), fig('h','rebel',8,1)}, {initiative='imperial'})
  activate(s, 'o'); must(T.act(s, {type='special', ability='order', target='st'}))
  eq(count(T.legal(s), 'ordered'), 1, 'it may only stay')
end

print('Imperial Assault ability tests passed')
