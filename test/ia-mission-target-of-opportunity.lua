-- Imperial Assault: Target of Opportunity (Core Campaign Guide page 15), a green side mission. Its grid
-- (maps/target-of-opportunity.lua) and its mission entry in Buddy's format (missions/target-of-opportunity.lua): the
-- checker, the starting position in the tactics engine, and the tracker driven through every event and ending.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/target-of-opportunity.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/target-of-opportunity.lua')
local M, T = IAMission, IATactics
local O = IAMissions['target-of-opportunity']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function xy(at) local x, y = at:match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end

do -- the grid is sound and loaded
  local def = IAMap.maps['target-of-opportunity']
  yes(def, 'the grid is registered')
  eq(#IAMap.validate(def), 0, 'the grid has no problems: '..tostring(IAMap.validate(def)[1]))
  eq(def.trust, 'drafted'); yes(def.source:find('page 15'), 'says where it was read')
  eq(list(def.tiles), '21A 22A 23A 26A 28A 30A 32A 33A 36A 36A 36A 36A', 'the tiles the guide lists')
  eq(def.table, nil); yes(def.alignment, 'says why it is not lined up with the table')
  local m = IAMap.load(def)
  eq(m.w, 14); eq(m.h, 13)
  eq(IAMap.square(m, 9, 3), 'blocking'); eq(IAMap.square(m, 9, 4), 'blocking')
  eq(IAMap.square(m, 9, 7), 'blocking'); eq(IAMap.square(m, 8, 11), 'blocking')
  eq(IAMap.edge(m, 3, 10, 4, 10), 'door:cell-door'); eq(IAMap.edge(m, 3, 11, 4, 11), 'door:cell-door')
  eq(IAMap.edge(m, 8, 9, 8, 10), 'door:archive-door'); eq(IAMap.edge(m, 9, 9, 9, 10), 'door:archive-door')
  eq(IAMap.edge(m, 10, 10, 11, 10), 'wall', 'the Archive and the briefing room do not meet')
  eq(IAMap.edge(m, 10, 11, 11, 11), nil, 'the Archive opens into the end piece east of it')
  eq(IAMap.areaOf(m, 5, 11), 'cell'); eq(IAMap.areaOf(m, 9, 12), 'archive'); eq(IAMap.areaOf(m, 3, 11), nil)
  local reach = IAMap.reachable(m, 8, 3)
  no(reach['4,10'], 'the Cell is behind a locked door'); no(reach['9,12'], 'so is the Archive'); no(reach['11,12'], 'and the end piece behind it')
  yes(reach['1,10'], 'the room outside the Cell is open'); yes(reach['14,11'], 'so is the briefing room\'s south end')
  eq(#IAMap.pointsOf(m, 'terminal'), 1); eq(#IAMap.pointsOf(m, 'crate'), 4); eq(#IAMap.pointsOf(m, 'token'), 1)
end

do -- the mission is valid, also against its grid
  local grid = IAMap.maps['target-of-opportunity']
  eq(M.validate(O, T.UNITS), nil, 'a valid mission')
  eq(M.validate(O, T.UNITS, grid), nil, 'agrees with its grid')
  eq(O.kind, 'side mission'); eq(O.deck, 'green'); eq(O.map.grid, 'target-of-opportunity')
  local s = O.setup
  eq(list(s.initial), 'officer probeDroid stormtrooper'); eq(list(s.reserved), 'royalGuard'); eq(s.open, 2)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(list(s.positions.stormtrooper), '8,1 7,5 10,5'); eq(list(s.positions.officer), '13,5'); eq(list(s.positions.probeDroid), '13,6')
  local sab = {}
  for _,f in ipairs(O.figures) do if f.unit=='rebelSaboteur' then sab[#sab+1] = f end end
  eq(#sab, 2, 'two Rebel Saboteurs'); eq(sab[1].side, 'neutral', 'neutral at the start'); eq(sab[1].at, '4,10'); eq(sab[2].at, '4,11')
  yes(T.UNITS.rebelSaboteur, 'the Saboteurs are in the roster'); yes(sab[1].start, 'on the map from the start')
  local term = M.rule(O, 'cell-terminal'); eq(term.kind, 'interact'); eq(term.target, 'terminal'); eq(term.by, 'hero')
  eq(list(term.test.attributes), 'tech'); eq(term.test.successes, 2, 'two Tech successes')
  local door = M.rule(O, 'archive-door-attackable'); eq(door.kind, 'attackable'); eq(door.target, 'archive-door'); eq(door.by, 'rebel')
  eq(door.health, 8); eq(door.block, 5, 'five block, no dice'); eq(#door.defence, 0)
  local core = M.rule(O, 'data-core-attackable'); eq(core.target, 'data-core'); eq(core.health, 6); eq(#core.defence, 0); eq(core.block, nil)
  for _,id in ipairs({'saboteurs-ally', 'saboteurs-incapacitated', 'saboteurs-door-surge'}) do
    eq(M.rule(O, id).active, false, id..' waits for the Cell door')
  end
  eq(M.rule(O, 'saboteurs-incapacitated').kind, 'incapacitate'); eq(M.rule(O, 'saboteurs-incapacitated').actions, 1)
  local locked = M.rule(O, 'doors-locked'); eq(locked.allow['cell-door'], false); eq(locked.allow['archive-door'], false)
  eq(kinds(O.rewards), 'xp credits influence'); eq(O.rewards[2].perHero, 100); eq(O.rewards[3].amount, 1)
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(O.story[k] and #O.story[k]<260, 'a short '..k) end
  eq(list(M.squaresFor(O, {point='red'}, grid)), '8,13')
end

do -- the starting position on the grid in the tactics engine (the neutral Saboteurs are left out: the engine has two sides)
  local grid = IAMap.maps['target-of-opportunity']
  local groups = {{id='heroes', side='rebel', unit='diala', figures={{id='diala', at={8,3}}}}}
  for _,g in ipairs(O.setup.initial) do
    local figs = {}
    for i,at in ipairs(O.setup.positions[g]) do local x, y = xy(at); figs[i] = {id=g..'-'..i, at={x, y}} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=grid, threat=0, threatLevel=O.setup.threatLevel, groups=groups, allow=M.rule(O, 'doors-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='royalGuard', unit='royalGuard', point='red', ready=true}), 'Data Core: the Royal Guards at the red point')
  eq(s.figures['royalGuard-1'].x, 8); eq(s.figures['royalGuard-1'].y, 13)
end

do -- the terminal unlocks the Cell door; opening it frees the Saboteurs (Finish the Job)
  local ms = M.new(O)
  eq(ms.doors['cell-door'].locked, 'all'); no(ms.rules['saboteurs-ally'])
  local out = M.notify(ms, {on='interacted', target='terminal', hero='diala', attribute='tech', result='fail', round=1})
  eq(#out.events, 0, 'a failed test unlocks nothing')
  out = M.notify(ms, {on='interacted', target='terminal', hero='diala', attribute='tech', result='pass', round=2})
  eq(ids(out.events), 'cell-unlocked'); eq(ms.doors['cell-door'].locked, nil, 'the Cell door is unlocked')
  eq(M.notify(ms, {on='interacted', target='terminal', result='pass', round=2}).events[1], nil, 'once')
  out = M.notify(ms, {on='doorOpened', door='cell-door', by='diala', round=2})
  eq(ids(out.events), 'finish-the-job')
  local fx = out.events[1].effects
  eq(kinds(fx), 'switchSide switchSide enableRule enableRule enableRule')
  eq(fx[1].figure, 'saboteur-1'); eq(fx[1].to, 'rebel'); eq(fx[2].figure, 'saboteur-2')
  yes(ms.rules['saboteurs-ally']); yes(ms.rules['saboteurs-incapacitated']); yes(ms.rules['saboteurs-door-surge'])
  local surge = M.rule(O, 'saboteurs-door-surge').bonus
  eq(surge.target, 'archive-door'); eq(surge.surge, 1, 'one surge against the door, as IATactics.addBonus takes it')
  eq(#M.notify(ms, {on='doorOpened', door='cell-door', round=3}).events, 0, 'Finish the Job happens once')
end

do -- the Archive door falls: Data Core, with the Imperial player's choice to spend 2 threat
  for _,pick in ipairs({'spend', 'keep'}) do
    local ms = M.new(O)
    local out = M.notify(ms, {on='destroyed', object='archive-door', by='saboteur-1', round=3})
    eq(#out.events, 0, 'the door being destroyed is reported as opened too')
    out = M.notify(ms, {on='doorOpened', door='archive-door', by='saboteur-1', round=3})
    eq(ids(out.events), 'data-core-guards')
    local fx = out.events[1].effects
    eq(fx[1].kind, 'deploy'); eq(fx[1].group, 'royalGuard'); eq(fx[1].to.point, 'red')
    no(ms.points.red, 'deploying there does not make the red point active (FAQ)')
    eq(#out.choices, 1); eq(out.choices[1].by, 'imperial'); eq(ids(out.choices[1].options), 'spend keep')
    local got = M.choose(ms, out.choices[1].ref, pick)
    if pick=='spend' then
      eq(kinds(got.effects), 'threat interrupt'); eq(got.effects[1].amount, -2, 'costs 2 threat')
      eq(list(got.effects[2].actions), 'move attack'); eq(got.effects[2].group, 'royalGuard')
    else
      eq(#got.effects, 0, 'nothing happens')
    end
    eq(#M.notify(ms, {on='doorOpened', door='archive-door', round=4}).events, 0, 'once')
  end
end

do -- the Rebels win by destroying the data core
  local ms = M.new(O)
  eq(M.notify(ms, {on='destroyed', object='archive-door', round=2}).ending, nil, 'the door is not the core')
  local out = M.notify(ms, {on='destroyed', object='data-core', by='fenn', round=4})
  eq(out.ending.id, 'core-destroyed'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'ally'); eq(out.ending.effects[1].ally, 'rebelSaboteur', 'the heroes gain the Saboteurs as allies')
  eq(kinds(out.ending.rewards), 'xp credits influence')
end

do -- the Empire wins at the end of round 6, or when every hero is wounded
  local ms = M.new(O)
  for r=1,5 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  local out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial'); eq(kinds(out.ending.effects), 'influence'); eq(out.ending.effects[1].amount, 2)
  ms = M.new(O)
  eq(M.notify(ms, {on='heroWounded', hero='diala', round=2}).ending, nil, 'one hero wounded is not all')
  out = M.notify(ms, {on='heroesWounded', round=3}); eq(out.ending.id, 'held')
  ms = M.new(O)
  M.notify(ms, {on='doorOpened', door='cell-door', round=2})
  out = M.notify(ms, {on='defeated', named='saboteur-1', side='rebel', round=3})
  eq(out.ending, nil, 'a Saboteur is incapacitated, not an ending')
end

print('Target of Opportunity mission tests passed')
