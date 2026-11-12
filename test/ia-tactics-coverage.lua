-- Imperial Assault tactics against the rules coverage list (tts/imperial-assault/rules-coverage.md): one test per rule
-- id, on the list's own test positions. 'yard' is the practice map tts/imperial-assault/maps/training-yard.lua.
-- Rules marked "check" there are tested as we read them; the README lists our readings.
-- Not covered here: A9 (rerolls), A11 (attribute tests) and S1 to S4 (the mission layer: see test/ia-missions.lua).
-- R6's heroes are tested with R5 below; Assault is in test/ia-units.lua.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/training-yard.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local YARD = IAMap.maps['training-yard']
-- L7: the sampled yard pairs that see one way only under the guide's line of sight (filled in from a run, then pinned).
local ONE_WAY = '1,4 and 4,5; 1,4 and 9,8; 2,5 and 4,5; 5,3 and 9,8; 5,7 and 8,3'
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function line(n, rows) local t = {} for i=1,(rows or 1) do t[i] = string.rep('.', n) end return {rows=t} end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function count(s, kind) local n = 0 for _,e in ipairs(s.log) do if e.event==kind then n = n+1 end end return n end
local function unit(o) o = o or {}
  return {name=o.name or 'Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, size=o.size,
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance, wounded=o.wounded}
end
local HERO = unit{hero=true, health=10, endurance=4, speed=4, wounded={speed=3, endurance=3}}
local function fig(id, side, x, y, u, extra) local f = {id=id, side=side, at={x,y}, unit=u or unit()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function endTurn(s) must(T.act(s, {type='end'})) end
local function attack(s, target, faces) return T.act(s, {type='attack', target=target}, {random=script(faces)}) end

-- 1. Round and activations ----------------------------------------------------------------------------------------
do -- R1: every ready card activates once, then the status phase runs
  local s = game(YARD, {fig('h1','rebel',1,4,HERO), fig('h2','rebel',1,5,HERO), fig('i1','imperial',7,1), fig('i2','imperial',12,4)})
  local activated = {}
  for _=1,4 do local o = T.legal(s)[1]; activated[#activated+1] = o.figure; must(T.act(s, o)); endTurn(s) end
  eq(#activated, 4); eq(s.round, 2); eq(count(s, 'roundEnd'), 1)
  for _,g in pairs(s.groups) do eq(g.used, 0, 'all ready again') end
end
do -- R2: Rebels first, then alternating; a side with nothing left lets the other finish
  local s = game(YARD, {fig('h1','rebel',1,4,HERO), fig('h2','rebel',1,5,HERO), fig('h3','rebel',2,5,HERO), fig('i','imperial',7,1)})
  local sides = {}
  while s.round==1 do local o = T.legal(s)[1]; sides[#sides+1] = s.groups[o.group].side; must(T.act(s, o)); endTurn(s) end
  eq(table.concat(sides, ' '), 'rebel imperial rebel rebel')
end
do -- R3: the card is exhausted as the group starts; its figures activate one at a time
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('s1','imperial',7,1,'stormtrooper',{group='st'}), fig('s2','imperial',6,1,'stormtrooper',{group='st'}), fig('s3','imperial',8,1,'stormtrooper',{group='st'})}, {initiative='imperial'})
  activate(s, 's1'); eq(s.groups.st.used, 1, 'exhausted once the first starts')
  endTurn(s); eq(#T.legal(s), 2, 'the other two, one at a time'); activate(s, 's3'); endTurn(s); activate(s, 's2'); endTurn(s)
  eq(s.turn, 'rebel')
end
do -- R4 and R5: two actions; moving twice and resting twice allowed; a second attack refused
  local s = game(line(10), {fig('h','rebel',1,1,HERO,{strain=3}), fig('e','imperial',10,1,unit{health=99})})
  activate(s, 'h')
  must(T.act(s, {type='move', to='2,1'})); must(T.act(s, {type='spend', to='3,1'}))
  must(T.act(s, {type='move', to='4,1'})); eq(s.active.actions, 0)
  no(T.act(s, {type='rest'}), 'a third action')
  local r = game(line(10), {fig('h','rebel',1,1,HERO,{strain=3, damage=5}), fig('e','imperial',10,1)})
  activate(r, 'h'); must(T.act(r, {type='rest'})); must(T.act(r, {type='rest'})); eq(r.figures.h.damage, 0, 'rest twice')
  local a = game(line(4), {fig('h','rebel',1,1,HERO), fig('e','imperial',4,1,unit{health=99})})
  activate(a, 'h'); must(attack(a, 'e', {4, 6})); must(attack(a, 'e', {4, 6}), 'R6: a hero may attack with both actions')
  local b = game(line(4), {fig('e','imperial',1,1,unit{health=99}), fig('h','rebel',4,1,HERO)}, {initiative='imperial'})
  activate(b, 'e'); must(attack(b, 'h', {4, 6})); no(T.act(b, {type='attack', target='h'}, {random=script({4, 6})}), 'R6: any other figure only once')
end
do -- R7, the Learn to Play's order: threat rises first, so the same status phase can spend it (5 + 2 = 7, deploy for 6)
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',12,4)}, {threat=5, threatLevel=2})
  local opts = {endOfRound=function(st) assert(T.deploy(st, {id='st', unit='stormtrooper', point='green', pay=true})) end}
  activate(s, 'h'); endTurn(s); activate(s, 'i'); must(T.act(s, {type='end'}, opts))
  eq(s.threat, 1); yes(s.groups.st, 'deployed in the status phase'); eq(s.groups.st.used, 0, 'and ready for round 2')
end
do -- R7: ready every card, threat gains the threat level, the round goes up
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',7,1)}, {threat=2, threatLevel=3})
  activate(s, 'h'); endTurn(s); activate(s, 'i'); endTurn(s)
  eq(s.threat, 5); eq(s.round, 2); eq(s.groups.h.used, 0); eq(s.groups.i.used, 0)
end
do -- R8: the mission script is told of the end of each round, once, during the status phase
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',7,1)}, {threat=0, threatLevel=1})
  local fired = {}
  local opts = {endOfRound=function(st, round) fired[#fired+1] = round; eq(st.phase, 'status'); eq(st.threat, round, 'after the threat rises') end}
  for _=1,3 do
    must(T.act(s, T.legal(s)[1], opts)); must(T.act(s, {type='end'}, opts))
    must(T.act(s, T.legal(s)[1], opts)); must(T.act(s, {type='end'}, opts))
  end
  eq(table.concat(fired, ','), '1,2,3', 'once a round, in order')
end

-- 2. Movement ----------------------------------------------------------------------------------------------------
do -- M1: a move action gives movement points equal to speed
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',7,1)})
  activate(s, 'h'); must(T.act(s, {type='move', to='2,4'})); eq(s.active.mp, 3, '4 gained, 1 spent')
end
do -- M2: difficult terrain costs 1 more: yard 8,4 to 10,4 is 3
  local s = game(YARD, {fig('h','rebel',8,4,HERO), fig('i','imperial',7,1)})
  eq(T.reach(s, 'h', 3)['10,4'].cost, 3); eq(T.reach(s, 'h', 2)['10,4'], nil)
end
do -- M3: diagonal moves cost 1
  eq(T.reach(game(line(3,3), {fig('h','rebel',1,1)}), 'h', 1)['2,2'].cost, 1)
end
do -- M4: no move across a wall, nor into blocking terrain
  local s = game(YARD, {fig('h','rebel',3,4,HERO), fig('g','rebel',5,3,HERO), fig('i','imperial',7,1)})
  eq(T.reach(s, 'h', 1)['4,4'], nil, 'the wall on 3,4 E'); eq(T.reach(s, 'g', 4)['6,3'], nil, 'blocking terrain')
end
do -- M5: impassable terrain cannot be entered
  local s = game(YARD, {fig('h','rebel',5,5,HERO), fig('i','imperial',7,1)})
  eq(T.reach(s, 'h', 4)['5,6'], nil)
end
do -- M6 (settled by the guide: Movement, appendix II): a diagonal step may pass the end of one wall or the corner of
   -- one blocked square, but not a diagonal intersection of walls, blocking or impassable terrain
  local s = game(YARD, {fig('h','rebel',3,3,HERO), fig('g','rebel',5,4,HERO), fig('w','rebel',3,2,HERO), fig('i','imperial',7,1)})
  eq(T.reach(s, 'h', 1)['4,4'].cost, 1, 'past the end of the wall on 3,4 E')
  eq(T.reach(s, 'g', 1)['6,5'].cost, 1, 'past the corner of the blocking square 6,4')
  eq(T.reach(s, 'w', 1)['4,3'], nil, 'not across the row-2 wall where two of its edges meet')
end
do -- M7 and M8: friendly figures are free to pass; hostile ones cost 1 more; nobody stops on a figure
  local s = game(line(4), {fig('m','rebel',1,1), fig('f','rebel',2,1)})
  local r = T.reach(s, 'm', 2); yes(r['3,1']); eq(r['2,1'], nil)
  local h = game(line(4), {fig('m','rebel',1,1), fig('e','imperial',2,1)})
  eq(T.reach(h, 'm', 3)['3,1'].cost, 3)
end
do -- M9: unspent movement points last through the activation and go at its end
  local s = game(line(9), {fig('h','rebel',1,1,HERO), fig('e','imperial',9,1,unit{health=99})})
  activate(s, 'h'); must(T.act(s, {type='move', to='3,1'})); eq(s.active.mp, 2)
  must(attack(s, 'e', {4, 6})); must(T.act(s, {type='spend', to='5,1'})); eq(s.active, nil, 'all spent: the activation ends')
  local t = game(line(9), {fig('h','rebel',1,1,HERO), fig('e','imperial',9,1,unit{health=99})})
  activate(t, 'h'); must(T.act(t, {type='move', to='2,1'})); endTurn(t); eq(t.active, nil, 'the rest are lost')
end
do -- M10: strain for movement, not past endurance
  local s = game(line(9), {fig('h','rebel',1,1,HERO,{strain=3}), fig('e','imperial',9,1)})
  activate(s, 'h'); must(T.act(s, {type='strain'})); eq(s.active.mp, 1); no(T.act(s, {type='strain'}), 'endurance reached')
end
do -- M11: placing is not moving
  local s = game({rows={'.d..'}}, {fig('h','rebel',1,1), fig('e','imperial',4,1)})
  must(T.place(s, 'h', 2, 1)); eq(s.figures.h.x, 2); no(T.place(s, 'h', 4, 1), 'onto a figure')
end
do -- M12: a 2x1 figure moves along a corridor one square wide, but cannot turn in it (simplified, see README)
  local s = game(line(6), {fig('n','imperial',1,1,unit{size={2,1}})})
  local r = T.reach(s, 'n', 4); yes(r['5,1:2x1']); eq(r['1,1:1x2'], nil)
end

-- 3. Line of sight ------------------------------------------------------------------------------------------------
local function sees(map, a, b, others, sizes)
  sizes = sizes or {}
  local figures = {fig('a','rebel',a[1],a[2],unit{size=sizes.a}), fig('b','imperial',b[1],b[2],unit{size=sizes.b})}
  for i,o in ipairs(others or {}) do figures[#figures+1] = fig('o'..i,'imperial',o[1],o[2]) end
  local s = game(map, figures)
  return (T.sight(s, 'a', 'b')), s
end
do -- L1 to L3
  eq(sees(line(6), {1,1}, {6,1}), true, 'L1')
  eq(sees(YARD, {5,4}, {2,4}), false, 'L2: across the wall on 3,4 E')
  eq(sees(YARD, {4,5}, {2,5}), true, 'but beside the lower end of that wall a figure leans round it (appendix example 6)')
  eq(sees(YARD, {5,1}, {5,3}), false, 'L2: through the closed door-north')
  eq(sees(line(5), {1,1}, {5,1}, {{3,1}}), false, 'L3')
end
do -- L4: a line that only touches the corner of the blocking block at 6,3 to 7,4 is clear; one through it is not
  local s = game(YARD, {})
  local blocks = {['6,3']=true, ['7,3']=true, ['6,4']=true, ['7,4']=true}
  eq(T.clearLine(s, 3,8, -1,-1, 9,2, 1,1, blocks), true, 'touching the corner at (7,4)')
  eq(T.clearLine(s, 3,7, -1,-1, 9,1, 1,1, blocks), false, 'one square over, through 7,4')
  eq(sees(YARD, {3,8}, {10,3}), true)
end
do -- L5 and L6
  eq(sees(YARD, {7,6}, {3,6}), true, 'L5: over the impassable squares 5,6 and 6,6')
  local ok, s = sees(YARD, {3,4}, {4,4})
  eq(T.adjacent(s, 'a', 'b'), false, 'L6: neighbours across the wall on 3,4 E are not adjacent')
  eq(ok, true, 'but see each other round the top end of the wall (appendix example 6), so no melee without Reach')
end
do -- L7 (settled: the guide says sight need not be two-way, appendix examples 2 and 3). Over every pair in a sample of
   -- the yard, the pairs that see one way only are pinned so any change shows.
  local spots = {{1,4}, {2,5}, {3,8}, {4,5}, {5,1}, {5,3}, {5,7}, {7,6}, {8,3}, {9,8}, {10,4}, {12,4}, {10,7}, {3,6}}
  local pairs_, asymmetric = 0, {}
  for i=1,#spots do for j=i+1,#spots do
    local ab = sees(YARD, spots[i], spots[j])
    local ba = sees(YARD, spots[j], spots[i])
    pairs_ = pairs_+1
    if ab~=ba then asymmetric[#asymmetric+1] = table.concat(spots[i], ',')..' and '..table.concat(spots[j], ',') end
  end end
  print('L7: '..pairs_..' pairs on the yard, '..#asymmetric..' not symmetric'..(#asymmetric>0 and (': '..table.concat(asymmetric, '; ')) or ''))
  eq(table.concat(asymmetric, '; '), ONE_WAY, 'the pairs that see one way only')
end
do -- L8: a large attacker may trace from any of its squares
  local m = {rows=line(6,3).rows, walls={'1,1 S', '2,1 S', '3,1 S', '4,1 S'}}
  eq(sees(m, {3,1}, {1,3}), false, 'a small figure at 3,1 cannot see past the wall')
  eq(sees(m, {3,1}, {1,3}, nil, {a={2,1}}), true, 'a 2x1 figure there also stands on 4,1, whose corner is the end of the wall')
end

-- 4. Range and targets --------------------------------------------------------------------------------------------
do -- G1: counting spaces
  local _, s = sees(line(6), {1,1}, {6,1}); eq(T.distance(s, 'a', 'b'), 5)
  _, s = sees({rows={'..b..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), nil, 'not through blocking terrain')
  _, s = sees({rows={'..x..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'through impassable terrain (settled: Counting Spaces)')
end
do -- G2 to G4
  local melee = unit{attack={type='melee', dice={'red'}, surges={}}}
  local s = game(line(5), {fig('a','rebel',1,1,melee), fig('b','imperial',3,1)}); activate(s, 'a')
  eq(find(T.legal(s), 'attack'), nil, 'G2: two squares away')
  local reach = unit{attack={type='melee', dice={'red'}, reach=true, surges={}}}
  s = game(line(5), {fig('a','rebel',1,1,reach), fig('b','imperial',3,1)}); activate(s, 'a')
  yes(find(T.legal(s), 'attack', 'target', 'b'), 'G3: Reach')
  s = game(line(10), {fig('a','rebel',1,1), fig('b','imperial',9,1)}); activate(s, 'a')
  yes(find(T.legal(s), 'attack', 'target', 'b'), 'G4: eight squares away, in sight')
end
do -- G5: "within N" counts the path, not the straight line: from 7,2 on the yard, 7,3 is one square away across the
   -- row-2 wall (8,3 too) but there is no way round with door-north closed, while 5,1 is 2 spaces away
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('o','imperial',7,2,'officer'), fig('t','imperial',8,3,'stormtrooper'), fig('n','imperial',5,1,'stormtrooper')}, {initiative='imperial'})
  activate(s, 'o')
  eq(T.distance(s, 'o', 't'), nil); eq(find(T.legal(s), 'special', 'target', 't'), nil)
  eq(T.distance(s, 'o', 'n'), 2); yes(find(T.legal(s), 'special', 'target', 'n'))
  s.doors['door-north'].open = true
  yes(T.distance(s, 'o', 't')>2, 'with the door open, the way round through it is longer than 2')
end

-- 5. Attacks and dice ---------------------------------------------------------------------------------------------
-- Faces (mod order): red 1:2 2:1 3:3 4:3 5:2+surge 6:2; blue 1:a5 d1, 2:a3 d1 s1, 3:a4 d2, 4:a3 d2, 5:a2 s1, 6:a2 d1;
-- green 1:a2 d2, 2:a1 d1 s1, 3:a1 d2, 4:a3 d2, 5:a2 d1 s1, 6:a1 s1; black 1:b2 2:b3 3:b1 4:evade 5:b2 6:b1;
-- white 1:b1 e1, 2:b1, 3:b1 e1, 4:dodge, 5:evade, 6:blank.
local function duel(w, x, tu, o)
  o = o or {}
  local s = game(line(9), {fig('a','imperial',1,1,unit{attack=w}, {conditions=o.ac}), fig('t','rebel',x,1,tu or unit(), {conditions=o.tc})}, {initiative='imperial'})
  activate(s, 'a')
  return s
end
do -- A1: the attack's steps are logged together
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 3)
  must(attack(s, 't', {4, 6}))
  local e = last(s, 'attack'); yes(e.attack and e.defence and e.spend and e.needed and e.dealt~=nil)
end
do -- A2: each evade cancels a surge before surges are spent
  local s = duel({type='ranged', dice={'blue', 'green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}}, 3)
  must(attack(s, 't', {2, 2, 5})); eq(s.pending.result.surge, 1)
end
do -- A3: the dodge face misses, and no surge effect lands
  local s = duel({type='melee', dice={'red'}, surges={{cost=1, stun=true}}}, 2)
  must(attack(s, 't', {5, 4})); must(T.act(s, {type='surges', spend={1}}))
  eq(last(s, 'attack').missed, true); no(s.figures.t.conditions.stunned); eq(s.figures.t.damage, 0)
end
do -- A4: accuracy against distance 5
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 6); must(attack(s, 't', {3, 6})); eq(last(s, 'attack').missed, true, 'accuracy 4')
  s = duel({type='ranged', dice={'blue'}, surges={}}, 6); must(attack(s, 't', {1, 6})); eq(last(s, 'attack').missed, false, 'accuracy 5')
end
do -- A5: damage 4 against block 3 is 1
  local s = duel({type='melee', dice={'red', 'red'}, surges={}}, 2, unit{defence={'black'}})
  must(attack(s, 't', {3, 2, 2})); eq(last(s, 'attack').dealt, 1)
end
do -- A6: each ability once; a spare surge is wasted
  local s = duel({type='ranged', dice={'blue', 'green'}, surges={{cost=1, damage=1}}}, 2)
  must(attack(s, 't', {2, 2, 6})); eq(s.pending.result.surge, 2); eq(#T.legal(s), 2, 'none, or +1 damage once')
  must(T.act(s, {type='surges', spend={1}})); eq(last(s, 'attack').dealt, 1+1+1)
end
do -- A7: +2 accuracy on accuracy 3 reaches distance 5
  local s = duel({type='ranged', dice={'blue'}, surges={{cost=1, accuracy=2}}}, 6)
  must(attack(s, 't', {2, 6})); must(T.act(s, {type='surges', spend={1}})); eq(last(s, 'attack').missed, false)
end
do -- A8: a stun surge on a hit stuns
  local s = duel({type='melee', dice={'red'}, surges={{cost=1, stun=true}}}, 2)
  must(attack(s, 't', {5, 6})); must(T.act(s, {type='surges', spend={1}})); yes(s.figures.t.conditions.stunned)
end
do -- A10: pierce 2 against block 3 with damage 4 deals 3
  local s = duel({type='melee', dice={'red', 'red'}, pierce=2, surges={}}, 2, unit{defence={'black'}})
  must(attack(s, 't', {3, 2, 2})); eq(last(s, 'attack').dealt, 3)
end

-- 6. Conditions ---------------------------------------------------------------------------------------------------
do -- C1: focused adds a green die, then goes
  local s = duel({type='melee', dice={'red'}, surges={}}, 2, nil, {ac={'focused'}})
  must(attack(s, 't', {2, 3, 6})); eq(#last(s, 'attack').attack, 2); no(s.figures.a.conditions.focused)
end
do -- C2: hidden takes 2 off the attacker's accuracy; a hidden attacker gains a surge and is revealed
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 5, nil, {tc={'hidden'}})
  must(attack(s, 't', {1, 6})); eq(last(s, 'attack').missed, true, 'distance 4, accuracy 5 less 2')
  s = duel({type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}, 3, nil, {ac={'hidden'}})
  must(attack(s, 't', {4, 6})); eq(s.pending.result.surge, 1, 'the hidden attacker gains a surge')
  must(T.act(s, {type='surges', spend={1}})); no(s.figures.a.conditions.hidden)
end
do -- C3: stunned cannot move or attack; an action discards it
  local s = duel({type='ranged', dice={'blue'}, surges={}}, 3, nil, {ac={'stunned'}})
  no(T.act(s, {type='move', to='1,1'})); eq(find(T.legal(s), 'move'), nil); eq(find(T.legal(s), 'attack'), nil)
  must(T.act(s, {type='recover', condition='stunned'})); yes(find(T.legal(s), 'move'))
end
do -- C4: a bleeding stormtrooper that moves suffers 1 damage
  local s = game(line(5), {fig('h','rebel',5,1,HERO), fig('st','imperial',1,1,'stormtrooper',{conditions={'bleeding'}})}, {initiative='imperial'})
  activate(s, 'st'); must(T.act(s, {type='move', to='2,1'})); eq(s.figures.st.damage, 1)
end
do -- C5: weakened, as we read it: 1 fewer surge attacking
  local s = duel({type='ranged', dice={'blue'}, surges={{cost=1, damage=1}}}, 3, nil, {ac={'weakened'}})
  must(attack(s, 't', {2, 6})); eq(s.pending, nil, 'its only surge is lost')
end
do -- C6: a figure cannot have the same condition twice
  local s = duel({type='melee', dice={'red'}, surges={{cost=1, stun=true}}}, 2, nil, {tc={'stunned'}})
  must(attack(s, 't', {5, 6})); must(T.act(s, {type='surges', spend={1}}))
  local n = 0; for c in pairs(s.figures.t.conditions) do n = n+1 end
  eq(n, 1); yes(s.figures.t.conditions.stunned)
end

-- 7. Health, wounds and defeat ------------------------------------------------------------------------------------
do -- H1: a stormtrooper with health 3 takes 3
  local s = game(line(3), {fig('h','rebel',1,1,HERO), fig('st','imperial',3,1,'stormtrooper')})
  T.harm(s, s.figures.st, 3); eq(s.figures.st.alive, false); eq(last(s, 'defeated').figure, 'st')
end
do -- H2 and H3: a hero is wounded at its health, and withdrawn at its wounded health
  local s = game(line(3), {fig('h','rebel',1,1,HERO), fig('e','imperial',3,1)})
  T.harm(s, s.figures.h, 10); eq(s.figures.h.wounded, true); eq(s.figures.h.damage, 0); eq(s.figures.h.alive, true)
  T.harm(s, s.figures.h, 10); eq(s.figures.h.alive, false); eq(last(s, 'withdrawn').figure, 'h')
end
do -- H4: strain past endurance is damage
  local s = game(line(3), {fig('h','rebel',1,1,HERO,{strain=4}), fig('e','imperial',3,1)})
  T.sufferStrain(s, s.figures.h, 1); eq(s.figures.h.strain, 4); eq(s.figures.h.damage, 1)
end
do -- H5: rest with strain 2, damage 5, endurance 4
  local s = game(line(3), {fig('h','rebel',1,1,HERO,{strain=2, damage=5}), fig('e','imperial',3,1)})
  activate(s, 'h'); must(T.act(s, {type='rest'})); eq(s.figures.h.strain, 0); eq(s.figures.h.damage, 3)
end
do -- H6: every hero wounded
  local s = game(line(4), {fig('h1','rebel',1,1,HERO), fig('h2','rebel',2,1,HERO), fig('e','imperial',4,1)})
  no(T.heroesDown(s)); T.harm(s, s.figures.h1, 10); no(T.heroesDown(s)); T.harm(s, s.figures.h2, 10); yes(T.heroesDown(s))
end

-- 8. Interacting --------------------------------------------------------------------------------------------------
do -- I1 and I5: opening door-north from 5,2; reported once
  local s = game(YARD, {fig('h','rebel',5,2,HERO), fig('i','imperial',12,4)})
  activate(s, 'h'); eq(T.reach(s, 'h', 1)['5,3'], nil, 'closed')
  must(T.act(s, {type='interact', target='door-north'})); eq(s.doors['door-north'].open, true)
  yes(T.reach(s, 'h', 1)['5,3'], 'the way south is open'); eq(count(s, 'doorOpened'), 1)
  eq(find(T.legal(s), 'interact', 'target', 'door-north'), nil, 'it stays open')
end
do -- I2: a hero on the crate's square takes it
  local s = game(YARD, {fig('h','rebel',5,7,HERO), fig('i','imperial',12,4)})
  activate(s, 'h'); must(T.act(s, {type='interact', target='crate-5,7'}))
  eq(s.tokens['crate-5,7'].active, false); eq(last(s, 'interact').kind, 'crate')
end
do -- I3: the red terminal is used from beside it, and reported. (The yard marks it blocks=true, so no one may stand on
   -- it there; by the guide terminals never block movement or sight, so that mark is the map's own rule.)
  local s = game(YARD, {fig('h','rebel',9,2,HERO), fig('i','imperial',12,4)})
  eq(T.reach(s, 'h', 1)['10,2'], nil, 'the yard\'s blocks=true')
  local plain = game({rows={'....'}, points={{kind='terminal', id='t', at='2,1'}}}, {fig('h','rebel',1,1,HERO), fig('i','imperial',4,1)})
  eq(T.reach(plain, 'h', 1)['2,1'].cost, 1, 'an ordinary terminal can be stood on (Terminal Tokens)')
  eq(T.sight(plain, 'h', 'i'), true, 'and does not block sight')
  activate(s, 'h'); must(T.act(s, {type='interact', target='terminal-red'})); eq(last(s, 'interact').token, 'terminal-red')
end
do -- I4: Imperial figures interact with tokens and crates only where the mission allows (doors: see test/ia-tactics.lua)
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('st','imperial',4,7,'stormtrooper')}, {initiative='imperial'})
  activate(s, 'st'); eq(find(T.legal(s), 'interact', 'target', 'crate-5,7'), nil, 'refused')
  s.allow['crate-5,7'] = true; yes(find(T.legal(s), 'interact', 'target', 'crate-5,7'), 'allowed by the mission')
end

-- 9. Threat, deployment and reinforcement ------------------------------------------------------------------------
do -- D1 and D2: spend 6 threat to deploy three stormtroopers at the green point (7,1), nearest squares first
  local s = game(YARD, {fig('h','rebel',1,4,HERO)}, {threat=6})
  local g = T.deploy(s, {id='st', unit='stormtrooper', point='green', pay=true})
  yes(g); eq(s.threat, 0)
  local at = {}
  for _,id in ipairs(g.figures) do at[#at+1] = T.key(s.figures[id].x, s.figures[id].y) end
  eq(table.concat(at, ' '), '7,1 6,1 8,1')
  no(T.deploy(s, {id='more', unit='stormtrooper', point='green', pay=true}), 'no threat left')
  eq(T.check(s), nil)
end
do -- D3 and D4: reinforcing a defeated stormtrooper for 2 threat; never past the group's size
  local s = game(YARD, {fig('h','rebel',1,4,HERO)}, {threat=2})
  local g = T.deploy(s, {id='st', unit='stormtrooper', point='green'})
  no(T.reinforce(s, 'st', {point='green', pay=true}), 'D4: a full group')
  T.harm(s, s.figures['st-2'], 3)
  eq(T.reinforce(s, 'st', {point='green', pay=true}), 'st-2'); eq(s.threat, 0); eq(s.figures['st-2'].alive, true); eq(s.figures['st-2'].damage, 0)
  eq(T.check(s), nil)
  -- Learn to Play: when a group's last figure is defeated its card goes back to the hand, so the group is not reinforced
  local w = game(YARD, {fig('h','rebel',1,4,HERO)}, {threat=10})
  T.deploy(w, {id='o', unit='officer', point='green'})
  T.harm(w, w.figures['o-1'], 3)
  no(T.reinforce(w, 'o', {point='green', pay=true}), 'D3: a group with nobody left'); eq(w.threat, 10)
end
do -- D5 (settled: Deployment): a deployed card goes on the table ready, so a group deployed during the round may
   -- activate in it; one deployed at the end of the round is ready for the next
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',12,4)})
  T.deploy(s, {id='late', unit='stormtrooper', point='green'})
  activate(s, 'h'); endTurn(s)
  yes(find(T.legal(s), 'activate', 'group', 'late'), 'the new group may activate in round 1'); activate(s, 'late-1'); endTurn(s); activate(s, 'late-2'); endTurn(s); activate(s, 'late-3'); endTurn(s)
  activate(s, 'i'); local opts = {endOfRound=function(st) T.deploy(st, {id='end', unit='officer', point='red'}) end}
  must(T.act(s, {type='end'}, opts))
  eq(s.round, 2); eq(s.groups['end'].used, 0, 'ready for round 2'); eq(s.groups.late.used, 0)
end
do -- D6: threat level 3 over three rounds gains 9
  local s = game(YARD, {fig('h','rebel',1,4,HERO), fig('i','imperial',12,4)}, {threat=0, threatLevel=3})
  for _=1,3 do activate(s, 'h'); endTurn(s); activate(s, 'i'); endTurn(s) end
  eq(s.threat, 9)
end

print('Imperial Assault rules coverage tests passed')
