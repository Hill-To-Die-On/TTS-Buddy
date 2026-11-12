-- Imperial Assault tactics: the grid format, movement, units as data, activations, rounds and legal actions.
-- Every fixture map is drawn here in Buddy's map format (tts/imperial-assault/maps/FORMAT.md), with the two additions
-- described at the top of tts/imperial-assault/tactics/map.lua (impassable edges, doors over several edges).
-- Coordinates: squares are (x, y) from (1, 1) at the top left; corners are (0, 0) at the top left.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function count(t) local n = 0 for _ in pairs(t) do n = n+1 end return n end
local function grunt(o) o = o or {}
  return {name=o.name or 'Grunt', health=o.health or 5, speed=o.speed or 4, defence=o.defence or {'black'},
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, size=o.size, keywords=o.keywords, hero=o.hero,
    endurance=o.endurance, wounded=o.wounded, abilities=o.abilities}
end
local HERO = grunt{name='Hero', hero=true, health=10, endurance=4, speed=4}
local function open(w, h) local rows = {} for i=1,h do rows[i] = string.rep('.', w) end return {rows=rows} end
local function fig(id, side, x, y, unit, extra) local f = {id=id, side=side, at={x,y}, unit=unit or grunt()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function always(n) return function() return n end end
local function types(opts) local t = {} for _,o in ipairs(opts) do t[o.type] = (t[o.type] or 0)+1 end return t end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end

-- The grid format ---------------------------------------------------------------------------------------------
do
  local m = T.buildMap{name='Format', rows={'.d#', 'bx.'}, walls={'1,1 E'}, impassable={'3,2 W'},
    doors={{id='d1', at='2,1 S', colour='red'}}, points={{kind='terminal', id='t1', at='1,1'}, {kind='deployment', id='green', colour='green', at='3,2'}, {kind='crate', at='1,1'}}}
  eq(m.width, 3); eq(m.height, 2)
  eq(m.squares['1,1'].terrain, 'clear'); eq(m.squares['2,1'].terrain, 'difficult'); eq(m.squares['3,1'], nil, '# is no square')
  eq(m.squares['1,2'].terrain, 'blocking'); eq(m.squares['2,2'].terrain, 'impassable'); eq(m.squares['3,2'].terrain, 'clear')
  eq(m.edges[T.vEdge(1,1)], 'wall', 'the wall on 1,1 E, between (1,1) and (2,1)')
  eq(m.edges[T.vEdge(2,2)], 'impassable', 'the impassable edge on 3,2 W')
  eq(m.edges[T.hEdge(1,0)], 'wall', 'the top of the map'); eq(m.edges[T.vEdge(2,1)], 'wall', 'the side facing no square')
  eq(m.edges[T.hEdge(3,1)], 'wall', 'below a missing square')
  eq(m.doorOf[T.hEdge(2,1)], 'd1'); eq(m.doors.d1.open, false); eq(m.doors.d1.colour, 'red')
  eq(m.tokens[1].id, 't1'); eq(m.tokens[1].x, 1); eq(m.tokens[1].y, 1)
  eq(m.tokens[2].id, 'crate-1,1', 'a point without an id is named by its kind and square')
  eq(m.points[2].kind, 'deployment'); eq(m.points[2].id, 'green')
  no(pcall(T.buildMap, {rows={'.?.'}}), 'an unknown character')
  no(pcall(T.buildMap, {rows={'..'}, walls={'1,1'}}), 'a wall without a side')
  local wide = T.buildMap{rows={'...', '...'}, doors={{id='wide', at={'1,1 S', '2,1 S'}}}}
  eq(#wide.doors.wide.edges, 2, 'a door over two edges'); eq(wide.doorOf[T.hEdge(2,1)], 'wide')
  eq(T.posKey(3,4), '3,4'); eq(T.posKey(3,4,2,2), '3,4:2x2')
  local x, y, w, h = T.parsePos('3,4:1x2'); eq(x, 3); eq(y, 4); eq(w, 1); eq(h, 2)
  x, y, w, h = T.parsePos('5,6'); eq(x, 5); eq(y, 6); eq(w, 1); eq(h, 1)
  -- a point that blocks: no figure may enter its square, but sight passes over it
  local m2 = T.buildMap{rows={'...'}, points={{kind='terminal', id='t', at='2,1', blocks=true}}}
  eq(m2.squares['2,1'].terrain, 'impassable'); eq(m2.squares['2,1'].object, 'terminal')
  -- the yard loads
  dofile('tts/imperial-assault/maps/training-yard.lua')
  local yard = T.buildMap(IAMap.maps['training-yard'])
  eq(yard.width, 12); eq(yard.height, 8); eq(yard.squares['10,2'].terrain, 'clear', 'the red terminal does not block')
  eq(yard.edges[T.vEdge(3,4)], 'wall', '3,4 E'); eq(yard.doorOf[T.vEdge(10,7)], 'door-east', '11,7 W')
end

-- Movement ----------------------------------------------------------------------------------------------------
do -- one movement point a square, diagonals included
  local s = game(open(7,7), {fig('a','rebel',4,4)})
  local r = T.reach(s, 'a', 2)
  eq(count(r), 24); eq(r['6,6'].cost, 2); eq(r['4,6'].cost, 2); eq(r['5,5'].cost, 1); eq(r['4,4'], nil, 'not its own square')
  eq(count(T.reach(s, 'a', 1)), 8); eq(count(T.reach(s, 'a', 0)), 0)
end
do -- difficult terrain costs one more to enter, nothing more to leave
  local s = game({rows={'.d..'}}, {fig('a','rebel',1,1)})
  eq(T.reach(s,'a',1)['2,1'], nil); eq(T.reach(s,'a',2)['2,1'].cost, 2); eq(T.reach(s,'a',3)['3,1'].cost, 3)
  local s2 = game({rows={'d..'}}, {fig('a','rebel',1,1)}); eq(T.reach(s2,'a',1)['2,1'].cost, 1)
end
do -- hostile figures: passing through one costs one more and no one ends on a figure; friendly figures are free to pass
  local s = game({rows={'....'}}, {fig('a','rebel',1,1), fig('e','imperial',2,1)})
  local r = T.reach(s,'a',3); eq(r['2,1'], nil, 'cannot end on a hostile figure'); eq(r['3,1'].cost, 3)
  eq(T.reach(s,'a',2)['3,1'], nil)
  local s2 = game({rows={'....'}}, {fig('a','rebel',1,1), fig('f','rebel',2,1)})
  local r2 = T.reach(s2,'a',2); eq(r2['2,1'], nil, 'cannot end on a friendly figure'); eq(r2['3,1'].cost, 2)
  -- Imperial Assault charges nothing for squares next to a hostile figure, only for entering its square
  local s3 = game(open(3,3), {fig('a','rebel',2,2), fig('e','imperial',3,2)})
  eq(T.reach(s3,'a',1)['1,2'].cost, 1, 'leaving'); eq(T.reach(s3,'a',1)['3,1'].cost, 1, 'staying next to it')
end
do -- walls and the map edge
  local s = game({rows={'...','...','...'}, walls={'1,1 E', '1,2 E', '1,3 E'}}, {fig('a','rebel',1,2)})
  local r = T.reach(s,'a',9); eq(count(r), 2); yes(r['1,1']); yes(r['1,3'])
  eq(count(T.reach(game({rows={'.#.'}}, {fig('a','rebel',1,1)}), 'a', 9)), 0, 'no squares to cross')
end
do -- diagonal steps (Movement; appendix II): past the end of a single wall, yes (example 3); through the corner
   -- where two walls meet, or between a wall and a blocked square, no (example 5)
  local map = {rows={'...','...','...'}, walls={'1,1 E'}} -- a short wall between (1,1) and (2,1)
  local r = T.reach(game(map, {fig('a','rebel',1,2)}), 'a', 2)
  eq(r['2,1'].cost, 1, 'diagonally past the end of the wall'); eq(r['2,2'].cost, 1); eq(r['2,3'].cost, 1)
  local r2 = T.reach(game(map, {fig('a','rebel',1,1)}), 'a', 3)
  eq(r2['2,2'].cost, 1, 'the wall end on the corner does not stop it'); eq(r2['2,1'].cost, 2, 'but the wall itself does')
  local L = {rows={'...','...','...'}, walls={'1,1 E', '2,1 S'}} -- walls meeting at corner (1,1): west and south of (2,1)
  eq(T.reach(game(L, {fig('a','rebel',1,2)}), 'a', 1)['2,1'], nil, 'between two walls that meet at the corner')
  eq(T.reach(game(L, {fig('a','rebel',1,2)}), 'a', 3)['2,1'].cost, 3, 'so the long way round')
  eq(T.reach(game(L, {fig('a','rebel',1,1)}), 'a', 1)['2,2'].cost, 1, 'the other diagonal passes outside the corner')
  local wb = {rows={'...','.b.','...'}, walls={'1,1 E'}} -- the wall end at (1,1) with a blocked square across it
  eq(T.reach(game(wb, {fig('a','rebel',1,2)}), 'a', 1)['2,1'], nil, 'between a wall and a blocked square')
end
do -- blocking and impassable spaces cannot be entered, but a figure may step diagonally past their corner (example 1, 2)
  local r = T.reach(game({rows={'.b.','...'}}, {fig('a','rebel',1,1)}), 'a', 4)
  eq(r['2,1'], nil); eq(r['2,2'].cost, 1, 'past the blocked square'); eq(r['3,1'].cost, 2, 'and past it again')
  local r2 = T.reach(game({rows={'.x.','...'}}, {fig('a','rebel',1,1)}), 'a', 4)
  eq(r2['2,1'], nil); eq(r2['3,1'].cost, 2)
  local r3 = T.reach(game({rows={'.b.','.x.','...'}}, {fig('a','rebel',1,2)}), 'a', 9)
  eq(r3['2,1'], nil); eq(r3['2,2'], nil)
  local r4 = T.reach(game({rows={'b..','..x'}}, {fig('a','rebel',2,1)}), 'a', 1)
  eq(r4['1,2'].cost, 1, 'past one obstacle'); eq(r4['3,1'].cost, 1)
  local r5 = T.reach(game({rows={'.b','x.'}}, {fig('a','rebel',1,1)}), 'a', 9)
  eq(r5['2,2'], nil, 'between a blocked square and an impassable one (example 5)')
end
do -- impassable edges stop movement, figures stop diagonal steps nowhere
  eq(count(T.reach(game({rows={'...'}, impassable={'1,1 E'}}, {fig('a','rebel',1,1)}), 'a', 9)), 0)
  local r = T.reach(game(open(2,2), {fig('a','rebel',1,1), fig('e','imperial',2,1), fig('f','imperial',1,2)}), 'a', 1)
  eq(r['2,2'].cost, 1, 'between two figures diagonally')
end
do -- doors: closed is a wall, open is nothing
  local s = game({rows={'...'}, doors={{id='d', at='1,1 E'}}}, {fig('a','rebel',1,1)})
  eq(count(T.reach(s,'a',9)), 0)
  s.doors.d.open = true; eq(T.reach(s,'a',9)['3,1'].cost, 2)
end
do -- Mobile: no extra costs, may move through and stop in blocking and impassable terrain, not stop on a figure
  local s = game({rows={'.bd..'}}, {fig('a','imperial',1,1,grunt{keywords={mobile=true}}), fig('h','rebel',4,1)})
  local r = T.reach(s,'a',4)
  eq(r['2,1'].cost, 1, 'may stop in blocking terrain'); eq(r['3,1'].cost, 2); eq(r['4,1'], nil); eq(r['5,1'].cost, 4)
  eq(T.reach(game({rows={'.x.'}, impassable={'1,1 E'}}, {fig('a','imperial',1,1,grunt{keywords={mobile=true}})}), 'a', 2)['3,1'].cost, 2,
    'through an impassable edge and space')
  eq(count(T.reach(game({rows={'...'}, walls={'1,1 E'}}, {fig('a','imperial',1,1,grunt{keywords={mobile=true}})}), 'a', 9)), 0, 'never through a wall')
end
do -- Massive: no extra costs; may move through and stop in blocking and impassable terrain, and stop on other figures
   -- (they are pushed aside); never enters another Massive figure's square; never through a wall
  local s = game({rows={'.d...'}}, {fig('a','imperial',1,1,grunt{keywords={massive=true}}), fig('h','rebel',3,1)})
  local r = T.reach(s,'a',4); eq(r['2,1'].cost, 1); eq(r['3,1'].cost, 2, 'may stop on a figure'); eq(r['4,1'].cost, 3)
  local s2 = game({rows={'.b...'}}, {fig('a','imperial',1,1,grunt{keywords={massive=true}}), fig('m','rebel',3,1,grunt{keywords={massive=true}})})
  local r2 = T.reach(s2,'a',4); eq(r2['2,1'].cost, 1, 'may stop in blocking terrain'); eq(r2['3,1'], nil); eq(r2['4,1'], nil, 'cannot pass another Massive figure')
end
do -- large figures keep their shape, need room for every square, and can turn a quarter for a point (simplified)
  local big = grunt{size={2,2}}
  local r = T.reach(game(open(4,4), {fig('b','imperial',1,1,big)}), 'b', 1)
  eq(count(r), 2); yes(r['2,1:2x2']); yes(r['1,2:2x2']); eq(r['2,2:2x2'], nil, 'large figures never move diagonally (Learn to Play)')
  local gap = {rows={'....','....','#.##','....','....'}}
  local r2 = T.reach(game(gap, {fig('b','imperial',1,1,big)}), 'b', 20)
  eq(count(r2), 2, 'a 2x2 base cannot pass a gap one square wide')
  yes(T.reach(game(gap, {fig('a','imperial',1,1)}), 'a', 20)['1,5'], 'a small figure can')
  local long = grunt{size={2,1}}
  local r3 = T.reach(game(open(4,4), {fig('n','imperial',2,2,long)}), 'n', 1)
  yes(r3['2,2:1x2']); yes(r3['2,1:1x2']); yes(r3['3,2:1x2']); yes(r3['3,1:1x2']); eq(r3['1,1:2x1'], nil, 'no diagonal shift')
  eq(count(r3), 8, 'four shifts and four turns')
  local r4 = T.reach(game(open(4,4), {fig('n','imperial',1,1,long), fig('h','rebel',3,2)}), 'n', 1)
  eq(r4['2,2:2x1'], nil, 'cannot end with a square on a figure'); yes(r4['1,2:2x1'])
  local r5 = T.reach(game({rows={'..d.'}}, {fig('n','imperial',1,1,long)}), 'n', 2)
  eq(r5['2,1:2x1'].cost, 2, 'entering difficult terrain with any square costs one more')
end

-- Units as data -----------------------------------------------------------------------------------------------
do
  for id,u in pairs(T.UNITS) do
    yes(u.name and u.side and u.health and u.speed and u.defence and u.attack, 'unit '..id..' has its stats')
    yes(u.confirmed or u.confirm, 'unit '..id..' says whether it was checked against its card (test/ia-units.lua)')
    yes(u.attack.type=='melee' or u.attack.type=='ranged', id..' attack type')
    yes(u.attack.dice or u.attack.pool, id..' attack dice, or a pool to choose them from')
    for _,c in ipairs(u.attack.dice or {}) do eq(T.DICE[c].kind, 'attack', id..' attack die '..c) end
    for _,c in ipairs(u.defence) do eq(T.DICE[c].kind, 'defence', id..' defence die '..c) end
    for _,sg in ipairs(u.attack.surges or {}) do yes((sg.cost or 1)>=1, id..' surge cost') end
    if u.hero then yes(u.endurance and u.wounded, id..' hero has endurance and a wounded side')
    else yes(u.figures and u.cost, id..' deployment card has a group size and cost') end
  end
  local heroes, imperials = 0, 0
  for _,u in pairs(T.UNITS) do if u.hero then heroes = heroes+1 elseif u.side=='imperial' then imperials = imperials+1 end end
  yes(heroes>=2 and imperials>=4, 'a handful of Imperial units and two or three heroes')
  eq(T.UNITS.stormtrooper.figures, 3)
  eq(T.UNITS.atst.size[1], 2); yes(T.UNITS.atst.keywords.massive)
end

-- Activations -------------------------------------------------------------------------------------------------
do -- two actions; moving twice is allowed; movement points last through the activation
  local s = game(open(9,3), {fig('h','rebel',1,2,HERO), fig('e','imperial',9,2)})
  eq(s.turn, 'rebel', 'the Rebels activate first in a campaign')
  local opts = T.legal(s); eq(#opts, 1); eq(opts[1].type, 'activate'); eq(opts[1].figure, 'h')
  must(T.act(s, {type='activate', group='h', figure='h'}))
  eq(s.active.actions, 2)
  must(T.act(s, {type='move', to='3,2'})); eq(s.active.actions, 1); eq(s.active.mp, 2)
  must(T.act(s, {type='spend', to='4,2'})); eq(s.active.mp, 1); eq(s.active.actions, 1); eq(s.figures.h.x, 4)
  no(T.act(s, {type='move', to='9,2'}), 'onto a figure')
  must(T.act(s, {type='move', to='8,1'})); eq(s.active.mp, 1); eq(s.active.actions, 0)
  eq(types(T.legal(s)).move, nil, 'no actions left for a move')
  yes(types(T.legal(s)).spend, 'movement points can still be spent')
  must(T.act(s, {type='end'}))
  eq(s.active, nil); eq(s.groups.h.used, 1); eq(s.turn, 'imperial')
end
do -- heroes may attack with both actions; any other figure once an activation (Learn to Play)
  local s = game(open(5,1), {fig('h','rebel',1,1,HERO), fig('e','imperial',5,1,grunt{health=99})})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  yes(find(T.legal(s), 'attack', 'target', 'e'))
  must(T.act(s, {type='attack', target='e'}, {random=always(4)})) -- blue 4: 3 accuracy, 2 damage; black 4: an evade
  eq(s.pending, nil, 'no surges to spend'); eq(s.active.actions, 1)
  yes(find(T.legal(s), 'attack', 'target', 'e'), 'a hero may attack again')
  must(T.act(s, {type='attack', target='e'}, {random=always(4)}))
  local i = game(open(5,1), {fig('e','imperial',1,1,grunt()), fig('h','rebel',5,1,HERO)}, {initiative='imperial'})
  must(T.act(i, {type='activate', group='e', figure='e'}))
  must(T.act(i, {type='attack', target='h'}, {random=always(4)})); eq(i.active.actions, 1)
  eq(find(T.legal(i), 'attack'), nil, 'a second attack is not allowed')
  no(T.act(i, {type='attack', target='h'}, {random=always(4)}))
  yes(find(T.legal(i), 'move'))
end
do -- the activation ends by itself when there is nothing left to spend
  local s = game(open(5,1), {fig('h','rebel',1,1,HERO), fig('e','imperial',5,1,grunt{health=99})})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  must(T.act(s, {type='move', to='3,1'})); must(T.act(s, {type='spend', to='4,1'})); eq(s.active.mp, 1)
  must(T.act(s, {type='spend', to='3,1'})); eq(s.active.mp, 0)
  must(T.act(s, {type='attack', target='e'}, {random=always(4)}))
  eq(s.active, nil, 'two actions and no movement points left'); eq(s.turn, 'imperial')
end
do -- heroes may suffer strain for movement points, twice an activation, never past their endurance
  local s = game(open(9,1), {fig('h','rebel',1,1,HERO,{strain=1}), fig('e','imperial',9,1)})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  must(T.act(s, {type='strain'})); eq(s.active.mp, 1); eq(s.figures.h.strain, 2); eq(s.active.actions, 2, 'not an action')
  must(T.act(s, {type='strain'})); eq(s.active.mp, 2); eq(s.figures.h.strain, 3)
  eq(find(T.legal(s), 'strain'), nil, 'only twice')
  local s2 = game(open(9,1), {fig('h','rebel',1,1,HERO,{strain=4}), fig('e','imperial',9,1)})
  must(T.act(s2, {type='activate', group='h', figure='h'}))
  eq(find(T.legal(s2), 'strain'), nil, 'not past endurance')
  local s3 = game(open(9,1), {fig('e','imperial',9,1), fig('i','imperial',1,1)}, {initiative='imperial'})
  must(T.act(s3, {type='activate', group='i', figure='i'})); eq(find(T.legal(s3), 'strain'), nil, 'only heroes')
end
do -- rest: recover strain up to endurance, the rest heals damage; it may be taken twice (R5)
  local s = game(open(9,1), {fig('h','rebel',1,1,HERO,{strain=3, damage=2}), fig('e','imperial',9,1)})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  must(T.act(s, {type='rest'})); eq(s.figures.h.strain, 0); eq(s.figures.h.damage, 1)
  yes(find(T.legal(s), 'rest'), 'again')
end
do -- deployment groups: each figure activates in turn, then the card is exhausted; sides alternate
  local st = grunt{name='Trooper'}
  local s = game(open(6,6), {fig('h1','rebel',1,1,HERO), fig('h2','rebel',1,3,HERO),
    fig('s1','imperial',6,1,st,{group='st'}), fig('s2','imperial',6,2,st,{group='st'}), fig('o','imperial',6,6)})
  eq(#T.legal(s), 2, 'either hero')
  must(T.act(s, {type='activate', group='h1', figure='h1'})); must(T.act(s, {type='end'}))
  eq(s.turn, 'imperial'); eq(#T.legal(s), 3, 'any Imperial figure starts its group')
  must(T.act(s, {type='activate', group='st', figure='s2'})); eq(s.groups.st.used, 1, 'the card is exhausted as it starts (R3)')
  must(T.act(s, {type='end'}))
  local opts = T.legal(s); eq(#opts, 1, 'the rest of the group activates next'); eq(opts[1].figure, 's1')
  no(T.act(s, {type='activate', group='o', figure='o'}), 'another group before this one is done')
  must(T.act(s, {type='activate', group='st', figure='s1'})); must(T.act(s, {type='end'}))
  eq(s.groups.st.used, 1); eq(s.turn, 'rebel')
  must(T.act(s, {type='activate', group='h2', figure='h2'})); must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='o', figure='o'})); must(T.act(s, {type='end'}))
  eq(s.round, 2, 'all groups exhausted: the round ends'); eq(s.groups.st.used, 0, 'cards readied'); eq(s.turn, 'rebel')
  local ended = false; for _,e in ipairs(s.log) do if e.event=='roundEnd' and e.round==1 then ended = true end end
  yes(ended, 'the end of the round is in the log for mission scripts')
end
do -- a side with nothing left to activate lets the other side carry on
  local s = game(open(6,6), {fig('h','rebel',1,1,HERO), fig('a','imperial',6,1), fig('b','imperial',6,6)})
  must(T.act(s, {type='activate', group='h', figure='h'})); must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='a', figure='a'})); must(T.act(s, {type='end'}))
  eq(s.turn, 'imperial'); must(T.act(s, {type='activate', group='b', figure='b'})); must(T.act(s, {type='end'}))
  eq(s.round, 2)
end
do -- skirmish initiative passes each round, and a skirmish has no threat (Status Phase in a Skirmish); in a campaign
   -- threat rises by the threat level
  local s = game(open(6,6), {fig('h','rebel',1,1,HERO), fig('a','imperial',6,1)}, {mode='skirmish', initiative='imperial', threat=0, threatLevel=3})
  eq(s.turn, 'imperial')
  must(T.act(s, {type='activate', group='a', figure='a'})); must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='h', figure='h'})); must(T.act(s, {type='end'}))
  eq(s.round, 2); eq(s.initiative, 'rebel'); eq(s.turn, 'rebel'); eq(s.threat, 0)
  local c = game(open(6,6), {fig('h','rebel',1,1,HERO), fig('a','imperial',6,1)})
  must(T.act(c, {type='activate', group='h', figure='h'})); must(T.act(c, {type='end'}))
  must(T.act(c, {type='activate', group='a', figure='a'})); must(T.act(c, {type='end'}))
  eq(c.turn, 'rebel', 'campaign: the Rebels always go first')
end
do -- a hero with two activations a round (the two-hero campaign rule, UNSURE) activates twice, alternating
  local s = game(open(6,6), {fig('h','rebel',1,1,HERO,{activations=2}), fig('a','imperial',6,1)})
  must(T.act(s, {type='activate', group='h', figure='h'})); must(T.act(s, {type='end'}))
  eq(s.turn, 'imperial'); must(T.act(s, {type='activate', group='a', figure='a'})); must(T.act(s, {type='end'}))
  eq(s.turn, 'rebel'); eq(s.round, 1); must(T.act(s, {type='activate', group='h', figure='h'})); must(T.act(s, {type='end'}))
  eq(s.round, 2)
end
do -- Learn to Play: a hero's second activation waits until every hero has had a first
  local s = game(open(6,6), {fig('h','rebel',1,1,HERO,{activations=2}), fig('g','rebel',1,3,HERO), fig('a','imperial',6,1), fig('b','imperial',6,3)})
  must(T.act(s, {type='activate', group='h', figure='h'})); must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='a', figure='a'})); must(T.act(s, {type='end'}))
  eq(s.turn, 'rebel')
  eq(find(T.legal(s), 'activate', 'group', 'h'), nil, 'not before g has had its first')
  yes(find(T.legal(s), 'activate', 'group', 'g'))
  no(T.act(T.copy(s), {type='activate', group='h', figure='h'}), 'refused')
  must(T.act(s, {type='activate', group='g', figure='g'})); must(T.act(s, {type='end'}))
  must(T.act(s, {type='activate', group='b', figure='b'})); must(T.act(s, {type='end'}))
  yes(find(T.legal(s), 'activate', 'group', 'h'), 'now h may take its second')
end

-- Interacting -------------------------------------------------------------------------------------------------
do -- doors open by interacting from a square beside them
  local map = {rows={'...','...'}, doors={{id='d', at={'2,1 E', '2,2 E'}}, {id='side', at='1,1 E'}}, points={{kind='terminal', id='t', at='2,2'}}}
  local s = game(map, {fig('h','rebel',2,1,HERO), fig('e','imperial',3,2)}, {initiative='rebel'})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  yes(find(T.legal(s), 'interact', 'target', 'd')); yes(find(T.legal(s), 'interact', 'target', 'side'))
  yes(find(T.legal(s), 'interact', 'target', 't'), 'a token next to the figure')
  must(T.act(s, {type='interact', target='d'})); eq(s.doors.d.open, true)
  eq(find(T.legal(s), 'interact', 'target', 'd'), nil, 'already open')
  must(T.act(s, {type='interact', target='t'}))
  local seen = false; for _,e in ipairs(s.log) do if e.event=='interact' and e.token=='t' and e.figure=='h' then seen = true end end
  yes(seen, 'interacting with a token is reported for the mission script')
  local s2 = game(map, {fig('h','rebel',3,1,HERO), fig('e','imperial',1,1)}, {initiative='imperial'})
  must(T.act(s2, {type='activate', group='e', figure='e'}))
  yes(find(T.legal(s2), 'interact', 'target', 'side'), 'Learn to Play: any figure may open a door')
  s2.allow = {side=false}
  eq(find(T.legal(s2), 'interact', 'target', 'side'), nil, 'unless the mission locks it to Imperial figures')
  s2.allow = {side=true, t=true}
  yes(find(T.legal(s2), 'interact', 'target', 'side'), 'allowed')
  yes(find(T.legal(s2), 'interact', 'target', 't'), 'diagonally past the end of a closed door is still next to it (Adjacent)')
  local s3 = game(map, {fig('h','rebel',3,1,HERO), fig('e','imperial',1,1)}, {initiative='imperial', mode='skirmish'})
  must(T.act(s3, {type='activate', group='e', figure='e'}))
  yes(find(T.legal(s3), 'interact', 'target', 'side'), 'in a skirmish anyone may (UNSURE)')
end

-- Special actions ---------------------------------------------------------------------------------------------
do -- Imperial Officer's order: another friendly figure within 2 spaces may move at once
  local s = game(open(8,3), {fig('h','rebel',8,3,HERO), fig('o','imperial',1,1,'officer'), fig('t','imperial',2,2,'stormtrooper'), fig('far','imperial',6,1,'stormtrooper')}, {initiative='imperial'})
  must(T.act(s, {type='activate', group='o', figure='o'}))
  yes(find(T.legal(s), 'special', 'target', 't')); eq(find(T.legal(s), 'special', 'target', 'far'), nil, 'too far away')
  must(T.act(s, {type='special', ability='order', target='t'}))
  eq(s.active.actions, 1); eq(s.pending.kind, 'order')
  local opts = T.legal(s); yes(find(opts, 'ordered', 'to', '6,2')); yes(find(opts, 'ordered'), 'it may stay put')
  must(T.act(s, {type='ordered', to='3,2'})); eq(s.figures.t.x, 3); eq(s.pending, nil)
  eq(find(T.legal(s), 'special'), nil, 'each special action once an activation (Actions)')
end

-- Legal actions -----------------------------------------------------------------------------------------------
do -- every option is accepted, every key is different, and anything else is refused
  local map = {rows={'......','..b...','......'}, doors={{id='d', at='5,1 E'}}}
  local s = game(map, {fig('h','rebel',5,1,HERO,{strain=1, conditions={'bleeding'}}), fig('e','imperial',1,1)})
  must(T.act(s, {type='activate', group='h', figure='h'}))
  local opts = T.legal(s)
  local seen = {}
  for _,o in ipairs(opts) do no(seen[o.key], 'duplicate option '..o.key); seen[o.key] = true end
  local t = types(opts)
  yes(t.move and t.attack and t.interact and t.rest and t.strain and t.recover and t['end'], 'each kind of action is offered')
  eq(find(opts, 'move', 'to', '3,2'), nil, 'not onto blocking terrain')
  for _,o in ipairs(opts) do
    local c = T.copy(s)
    must(T.act(c, o, {random=always(4)}))
    eq(T.check(c), nil, 'a legal '..o.key..' leaves a legal state')
  end
  no(T.act(T.copy(s), {type='move', to='3,2'}), 'blocking terrain'); no(T.act(T.copy(s), {type='fly'}), 'an unknown action')
  no(T.act(T.copy(s), {type='attack', target='h'}), 'itself'); no(T.act(T.copy(s), nil))
  eq(T.check(s), nil)
end

print('Imperial Assault tactics tests passed')
