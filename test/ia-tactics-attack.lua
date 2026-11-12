-- Imperial Assault tactics: dice, attacks, surges, conditions, damage, wounding and defeat.
-- Rolls are scripted: each attack reads attack dice first, then defence dice, one number (the face) each.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function unit(o) o = o or {}
  return {name=o.name or 'Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'black'},
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance, wounded=o.wounded, size=o.size}
end
local function open(w, h) local rows = {} for i=1,h do rows[i] = string.rep('.', w) end return {rows=rows} end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n, 'face '..v..' of '..n); return v end end
local function lastEvent(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
-- An Imperial attacker 'a' at (1,1) with weapon w, and a target 't' at (x,1) with unit tu, in a 7 by 3 room.
local function duel(w, x, tu, extra, o)
  o = o or {}
  local figures = {{id='a', side='imperial', at={1,1}, unit=unit{attack=w, defence=o.attackerDefence}, conditions=o.attackerConditions},
    {id='t', side='rebel', at={x,1}, unit=tu or unit{defence={'white'}}, conditions=o.targetConditions, strain=o.targetStrain}}
  for _,f in ipairs(extra or {}) do figures[#figures+1] = f end
  local s = T.new{map=o.map or open(7,3), figures=figures, initiative='imperial'}
  must(T.act(s, {type='activate', group='a', figure='a'}))
  return s
end
local function attack(s, faces, target) return T.act(s, {type='attack', target=target or 't'}, {random=script(faces)}) end

-- Dice as data -------------------------------------------------------------------------------------------------
do
  local attackFields, defenceFields = {damage=true, surge=true, accuracy=true}, {block=true, evade=true, dodge=true}
  local dodgers = 0
  for colour,die in pairs(T.DICE) do
    eq(#die.faces, 6, colour..' has six faces'); eq(die.source, 'mod dice table', colour..' comes from the mod')
    for i,face in ipairs(die.faces) do
      for k,v in pairs(face) do
        yes((die.kind=='attack' and attackFields[k]) or (die.kind=='defence' and defenceFields[k]), colour..' face '..i..' shows '..k)
        yes(type(v)=='number' and v>=1, colour..' face '..i..' '..k..' is a count')
      end
      if face.dodge then dodgers = dodgers+1; eq(colour, 'white', 'only the white die dodges') end
    end
  end
  eq(dodgers, 1)
  for _,face in ipairs(T.DICE.red.faces) do eq(face.accuracy, nil, 'red has no accuracy') end
  local roll = T.rollPool({'blue', 'red', 'black'}, script({2, 3, 2}))
  eq(roll[1].colour, 'blue'); eq(roll[1].face, 2); eq(roll[2].face, 3); eq(roll[3].colour, 'black')
  local t = T.totals(roll)
  eq(t.damage, 1+3); eq(t.surge, 1); eq(t.accuracy, 3); eq(t.block, 3); eq(t.evade, 0); eq(t.dodge, 0)
  no(pcall(T.rollPool, {'blue'}, function() return 7 end), 'a face that does not exist')
  no(pcall(T.rollPool, {'purple'}, script({1})), 'a die that does not exist')
end

-- Accuracy and range -------------------------------------------------------------------------------------------
do -- blue face 4: 3 accuracy, 2 damage; white face 6: blank
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 4)
  must(attack(s, {4, 6}))
  local e = lastEvent(s, 'attack'); eq(e.missed, false, '3 accuracy reaches 3 spaces'); eq(e.dealt, 2); eq(s.figures.t.damage, 2)
  s = duel({type='ranged', dice={'blue'}, surges={}}, 5)
  must(attack(s, {4, 6}))
  e = lastEvent(s, 'attack'); eq(e.missed, true, '3 accuracy falls short of 4 spaces'); eq(s.figures.t.damage, 0)
  -- melee attacks never check accuracy: red face 3 (3 damage), white blank
  s = duel({type='melee', dice={'red'}, surges={}}, 2)
  must(attack(s, {3, 6})); eq(lastEvent(s, 'attack').missed, false); eq(s.figures.t.damage, 3)
  s = duel({type='melee', dice={'red'}, surges={}}, 3)
  eq(find(T.legal(s), 'attack'), nil, 'melee needs the target next to it')
end
do -- accuracy against counted spaces in an L-shaped room: (1,1) sees (4,4) and the count is 3, the last diagonal step
   -- passing the room's inside corner with the walls on one side only (Movement, Counting Spaces)
  local L = {rows={'...###', '...###', '...###', '......', '......', '......'}}
  local function lduel()
    local s = T.new{map=L, initiative='imperial', figures={{id='a', side='imperial', at={1,1}, unit=unit()}, {id='t', side='rebel', at={4,4}, unit=unit{defence={'white'}}}}}
    must(T.act(s, {type='activate', group='a', figure='a'}))
    return s
  end
  local s = lduel()
  eq(T.distance(s, 'a', 't'), 3); yes(find(T.legal(s), 'attack', 'target', 't'), 'in sight')
  must(attack(s, {4, 6})); eq(lastEvent(s, 'attack').missed, false, '3 accuracy reaches 3 spaces')
  s = lduel()
  must(attack(s, {6, 6})); eq(lastEvent(s, 'attack').missed, true, '2 accuracy does not')
end

-- Surges -------------------------------------------------------------------------------------------------------
do -- blue face 2: 3 accuracy, 1 damage, 1 surge; target 4 spaces away with a blank white die
  local w = {type='ranged', dice={'blue'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}}
  local s = duel(w, 5)
  must(attack(s, {2, 6}))
  eq(s.pending.kind, 'attack'); eq(s.pending.stage, 'surges'); eq(s.pending.result.surge, 1)
  local opts = T.legal(s)
  eq(#opts, 3, 'none, the damage, or the accuracy'); yes(find(opts, 'surges'))
  no(T.act(T.copy(s), {type='surges', spend={1, 2}}), 'two abilities for one surge')
  no(T.act(T.copy(s), {type='move', to='2,2'}), 'nothing else until the surges are spent')
  local c = T.copy(s)
  must(T.act(c, {type='surges', spend={1}}))
  eq(lastEvent(c, 'attack').missed, true, '+1 damage leaves 3 accuracy for 4 spaces'); eq(c.figures.t.damage, 0)
  must(T.act(s, {type='surges', spend={2}}))
  local e = lastEvent(s, 'attack'); eq(e.missed, false, '+2 accuracy reaches'); eq(e.dealt, 1); eq(s.pending, nil)
end
do -- costs: two surges (blue face 2 and green face 2) buy any set costing up to 2, each ability at most once
  local w = {type='ranged', dice={'blue', 'green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}, {cost=2, damage=3}}}
  local s = duel(w, 2)
  must(attack(s, {2, 2, 6}))
  eq(s.pending.result.surge, 2); eq(#T.legal(s), 5, '{}, {1}, {2}, {1,2}, {3}')
  must(T.act(s, {type='surges', spend={3}}))
  eq(lastEvent(s, 'attack').dealt, 2+3, '2 damage rolled and 3 from the surge, nothing blocked')
end
do -- each evade cancels a surge: blue face 2 (1 surge) against white face 5 (1 evade)
  local s = duel({type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}, 2)
  must(attack(s, {2, 5}))
  eq(s.pending, nil, 'no surges left to spend'); eq(lastEvent(s, 'attack').dealt, 1)
end
do -- a dodge misses whatever was rolled: red face 3 against white face 4
  local s = duel({type='melee', dice={'red'}, surges={}}, 2)
  must(attack(s, {3, 4})); eq(lastEvent(s, 'attack').missed, true); eq(s.figures.t.damage, 0)
end
do -- block and pierce: red face 3 (3 damage) against black face 2 (3 block)
  local tu = unit{defence={'black'}}
  local s = duel({type='melee', dice={'red'}, surges={}}, 2, tu)
  must(attack(s, {3, 2})); eq(lastEvent(s, 'attack').dealt, 0, 'all blocked')
  s = duel({type='melee', dice={'red'}, pierce=2, surges={}}, 2, tu)
  must(attack(s, {3, 2})); eq(lastEvent(s, 'attack').dealt, 2, 'pierce 2 ignores 2 block')
  s = duel({type='melee', dice={'red'}, pierce=1, surges={{cost=1, pierce=5}}}, 2, tu)
  must(attack(s, {5, 2})) -- red face 5: 2 damage and a surge
  must(T.act(s, {type='surges', spend={1}})); eq(lastEvent(s, 'attack').dealt, 2, 'pierce never goes below no block')
end

-- Conditions from surges ----------------------------------------------------------------------------------------
do -- stun, bleed and weaken land only if the attack deals damage
  local w = {type='melee', dice={'red'}, surges={{cost=1, stun=true}, {cost=1, bleed=true}}}
  local s = duel(w, 2, unit{defence={'black'}, health=20})
  must(attack(s, {5, 3})) -- 2 damage, 1 surge; 1 block
  must(T.act(s, {type='surges', spend={1}})); yes(s.figures.t.conditions.stunned); eq(s.figures.t.damage, 1)
  s = duel(w, 2, unit{defence={'black'}, health=20})
  must(attack(s, {5, 2})) -- 2 damage against 3 block
  must(T.act(s, {type='surges', spend={2}})); no(s.figures.t.conditions.bleeding, 'no damage, no condition')
  local wk = {type='melee', dice={'red'}, surges={{cost=1, weaken=true}}}
  s = duel(wk, 2, unit{defence={'white'}})
  must(attack(s, {5, 6})); must(T.act(s, {type='surges', spend={1}})); yes(s.figures.t.conditions.weakened)
end
do -- focus: the attacker becomes focused; its next attack adds a green die and spends the focus
  local s = duel({type='melee', dice={'red'}, surges={{cost=1, focus=true}}}, 2)
  must(attack(s, {5, 6})); must(T.act(s, {type='surges', spend={1}})); yes(s.figures.a.conditions.focused)
  local s2 = duel({type='melee', dice={'red'}, surges={}}, 2, nil, nil, {attackerConditions={'focused'}})
  must(attack(s2, {2, 3, 6})) -- red 2 (1 damage), green 3 (2 damage), white blank
  local e = lastEvent(s2, 'attack'); eq(#e.attack, 2, 'a green die added'); eq(e.attack[2].colour, 'green')
  eq(s2.figures.t.damage, 3); no(s2.figures.a.conditions.focused, 'focus is spent')
end
do -- hidden: a ranged attack against a hidden figure has 2 less accuracy; a hidden attacker gains a surge and is revealed
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 3, nil, nil, {targetConditions={'hidden'}})
  must(attack(s, {4, 6})) -- 3 accuracy for 2 spaces, but 4 needed
  eq(lastEvent(s, 'attack').missed, true); eq(lastEvent(s, 'attack').needed, 4)
  s = duel({type='ranged', dice={'blue'}, surges={}}, 3, nil, nil, {attackerConditions={'hidden'}})
  must(attack(s, {4, 6})); no(s.figures.a.conditions.hidden, 'discarded after attacking')
  s = duel({type='melee', dice={'red'}, surges={}}, 2, nil, nil, {targetConditions={'hidden'}})
  must(attack(s, {3, 6})); eq(lastEvent(s, 'attack').missed, false, 'melee does not check accuracy')
end
do -- weakened (its condition card): 1 fewer surge attacking, 1 fewer evade defending
  local s = duel({type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}, 2, nil, nil, {attackerConditions={'weakened'}})
  must(attack(s, {2, 6})); eq(s.pending, nil, 'its only surge is lost'); eq(lastEvent(s, 'attack').dealt, 1)
  s = duel({type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}, 2, nil, nil, {targetConditions={'weakened'}})
  must(attack(s, {2, 5})) -- blue 2: a3 d1 s1; white 5: an evade, lost to Weakened
  eq(s.pending.stage, 'surges', 'the surge survives'); must(T.act(s, {type='surges', spend={1}})); eq(lastEvent(s, 'attack').dealt, 2)
  s = duel({type='melee', dice={'red'}, surges={}}, 2, unit{defence={'black'}}, nil, {targetConditions={'weakened'}})
  must(attack(s, {3, 2})); eq(lastEvent(s, 'attack').dealt, 0, 'its block stays: 3 damage against 3 block')
end
do -- blast damages every other figure next to the target, friend or foe, when the attack deals damage
  local w = {type='ranged', dice={'red'}, surges={{cost=1, blast=1}}}
  local others = {{id='n1', side='rebel', at={5,2}, unit=unit()}, {id='n2', side='imperial', at={4,2}, unit=unit()}, {id='far', side='rebel', at={7,3}, unit=unit()}}
  local s = duel(w, 4, nil, others)
  must(attack(s, {5, 6})); must(T.act(s, {type='surges', spend={1}})) -- 2 damage and blast 1; red has no accuracy...
  local e = lastEvent(s, 'attack')
  eq(e.missed, true, 'red alone has no accuracy for a ranged attack')
  s = duel({type='ranged', dice={'red', 'blue'}, surges={{cost=1, blast=1}}}, 4, nil, others)
  must(attack(s, {5, 2, 6})) -- red 5 (2 damage, surge), blue 2 (3 accuracy, 1 damage, surge), blank
  must(T.act(s, {type='surges', spend={1}}))
  eq(s.figures.t.damage, 3); eq(s.figures.n1.damage, 1); eq(s.figures.n2.damage, 1); eq(s.figures.far.damage, 0); eq(s.figures.a.damage, 0)
end

-- Conditions on the active figure -----------------------------------------------------------------------------
do -- stunned: no attack and no movement; an action discards it
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 3, nil, nil, {attackerConditions={'stunned'}})
  local opts = T.legal(s)
  eq(find(opts, 'attack'), nil); eq(find(opts, 'move'), nil); yes(find(opts, 'recover', 'condition', 'stunned'))
  must(T.act(s, {type='recover', condition='stunned'}))
  no(s.figures.a.conditions.stunned); yes(find(T.legal(s), 'attack')); yes(find(T.legal(s), 'move'))
end
do -- bleeding: each action costs 1 strain (heroes) or 1 damage (others); recovering from it costs nothing
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 3, nil, nil, {attackerConditions={'bleeding'}})
  must(T.act(s, {type='move', to='1,2'})); eq(s.figures.a.damage, 1, 'an Imperial figure takes damage')
  must(T.act(s, {type='recover', condition='bleeding'})); eq(s.figures.a.damage, 1, 'the action that discards it is free of it')
  local hero = unit{hero=true, endurance=3, health=10}
  local h = T.new{map=open(5,1), figures={{id='h', side='rebel', at={1,1}, unit=hero, conditions={'bleeding'}, strain=2}, {id='e', side='imperial', at={5,1}, unit=unit()}}}
  must(T.act(h, {type='activate', group='h', figure='h'}))
  must(T.act(h, {type='move', to='2,1'})); eq(h.figures.h.strain, 3, 'a hero suffers strain')
  must(T.act(h, {type='move', to='3,1'})); eq(h.figures.h.strain, 3); eq(h.figures.h.damage, 1, 'past endurance, strain becomes damage')
end

-- Damage, wounding and defeat ----------------------------------------------------------------------------------
do -- an Imperial figure is defeated at its health and leaves the map
  local s = duel({type='melee', dice={'red'}, surges={}}, 2, unit{health=3, defence={'white'}})

  must(attack(s, {3, 6}))
  eq(s.figures.t.alive, false); eq(lastEvent(s, 'defeated').figure, 't'); eq(T.occupancy(s)['2,1'], nil)
  eq(T.check(s), nil); eq(T.lastSide(s), 'imperial')
end
do -- a hero is wounded the first time (damage cleared, wounded stats), and withdraws the second
  local hero = unit{hero=true, health=3, endurance=4, speed=4, wounded={speed=2, endurance=3}, defence={'white'}}
  local s = duel({type='melee', dice={'red'}, surges={}}, 2, hero, nil, {targetStrain=4})
  must(attack(s, {3, 6}))
  local t = s.figures.t
  eq(t.alive, true); eq(t.wounded, true); eq(t.damage, 0); eq(T.stat(t, 'speed'), 2); eq(t.strain, 3, 'strain kept within the wounded endurance')
  eq(lastEvent(s, 'wounded').figure, 't')
  t.damage = 2
  s.active.did.attack = nil
  must(attack(s, {2, 6}))
  eq(t.alive, false); eq(lastEvent(s, 'withdrawn').figure, 't')
end
do -- heroes may spend a surge to recover a strain (UNSURE that this is always open to them)
  local hero = unit{hero=true, endurance=4, health=10, attack={type='melee', dice={'red'}, surges={}}}
  local s = T.new{map=open(3,1), figures={{id='h', side='rebel', at={1,1}, unit=hero, strain=3}, {id='e', side='imperial', at={2,1}, unit=unit{defence={'white'}}}}}
  must(T.act(s, {type='activate', group='h', figure='h'}))
  must(T.act(s, {type='attack', target='e'}, {random=script({5, 6})}))
  eq(#T.legal(s), 2, 'spend it on recovering, or not')
  must(T.act(s, {type='surges', spend={1}})); eq(s.figures.h.strain, 2)
end
do -- Reach: a melee attack up to 2 spaces away, in sight
  local w = {type='melee', dice={'red'}, reach=true, surges={}}
  local s = duel(w, 3); yes(find(T.legal(s), 'attack', 'target', 't'), 'two spaces away')
  s = duel(w, 4); eq(find(T.legal(s), 'attack'), nil, 'three is too far')
  s = duel(w, 3, nil, {{id='x', side='rebel', at={2,1}, unit=unit()}, {id='y', side='rebel', at={2,2}, unit=unit()}}, {map=open(7,2)})
  yes(find(T.legal(s), 'attack', 'target', 'x'))
  eq(find(T.legal(s), 'attack', 'target', 't'), nil, 'the lines along the edge between two figures overlap (Learn to Play), so no sight')
end
do -- a group whose figures are all defeated is not offered again
  local s = T.new{map=open(4,1), figures={{id='h', side='rebel', at={1,1}, unit=unit{attack={type='melee', dice={'red'}, surges={}}}}, {id='e', side='imperial', at={2,1}, unit=unit{health=1, defence={'white'}}}, {id='f', side='imperial', at={4,1}, unit=unit()}}}
  must(T.act(s, {type='activate', group='h', figure='h'}))
  must(T.act(s, {type='attack', target='e'}, {random=script({3, 6})}))
  must(T.act(s, {type='end'}))
  local opts = T.legal(s); eq(#opts, 1); eq(opts[1].figure, 'f')
end

print('Imperial Assault attack tests passed')
