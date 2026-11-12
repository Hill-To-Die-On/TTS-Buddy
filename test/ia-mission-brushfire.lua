-- Brushfire, the red side mission for Fenn Signis (Core Campaign Guide page 6): its grid (maps/brushfire.lua) and its
-- mission in Buddy's format (missions/brushfire.lua), checked and driven through the tracker (missions/mission.lua).
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/brushfire.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/brushfire.lua')
local M, T = IAMission, IATactics
local B = IAMissions.brushfire
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs) do o[i] = x.kind end return list(o) end

do -- the grid

  yes(IAMap.maps.brushfire, 'the grid loads into IAMap.maps')
  local grid = IAMap.maps.brushfire
  eq(#grid.rows, 11, 'eleven rows'); eq(#grid.rows[1], 15, 'fifteen columns')
  eq(#IAMap.validate(grid), 0, 'the grid has no problems')
  eq(grid.table, nil, 'not lined up with the table yet'); yes(grid.alignment, 'says why not')
  eq(list(grid.tiles), '02A 04A 05A 06A 07A 10A 11A 12A 13A 14A 14A 16A 17A', 'tiles as the guide lists them')
  local count = {}
  for _,p in ipairs(grid.points) do count[p.kind] = (count[p.kind] or 0)+1 end
  eq(count.entrance, 1); eq(count.deployment, 3, 'three green points'); eq(count.token, 6, 'six explosives'); eq(count.crate, 4)
  eq(count.terminal, nil, 'no terminals'); eq(#(grid.doors or {}), 0, 'no doors')
  local m = IAMap.load(grid, true)
  eq(IAMap.square(m, 5, 2), 'blocking', 'the rock at 5,2')
  eq(IAMap.square(m, 14, 7), 'blocking', 'the wreck at 14,7')
  eq(IAMap.square(m, 13, 2), 'difficult', 'the north-east pool')
  eq(IAMap.square(m, 10, 8), 'difficult', 'the pool beside the AT-ST')
end

do -- the mission checks out, alone and against its grid
  local grid = IAMap.maps.brushfire
  eq(M.validate(B, T.UNITS), nil, 'a valid mission')
  eq(M.validate(B, T.UNITS, grid), nil, 'agrees with its grid')
  eq(B.map.grid, 'brushfire'); eq(B.trust, 'drafted'); yes(B.source:find('page 6'), 'says where it comes from')
  local s = B.setup
  eq(list(s.initial), 'atst eweb officer probeDroid'); eq(list(s.reserved), 'trandoshan'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2, 'side missions gain twice the threat level'); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'fenn', 'Fenn must be in the party')
  for _,g in ipairs(s.initial) do yes(s.positions[g], 'a starting square for '..g) end
  eq(list(M.squaresFor(B, {points={'green-1', 'green-2', 'green-3'}}, grid)), '7,2 15,9 8,11', 'the three green points')
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(B.story[k] and #B.story[k]<260, 'a short '..k) end
  local r = M.rule(B, 'disarm-test'); eq(r.kind, 'interact'); eq(list(r.test.attributes), 'tech')
  eq(M.rule(B, 'carry-explosives').kind, 'carry')
end

do -- the tactics engine can set the starting position up
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={1,8}}}}}
  for _,g in ipairs(B.setup.initial) do
    local figs = {}
    for i,at in ipairs(B.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=IAMap.maps.brushfire, threat=0, threatLevel=B.setup.threatLevel, groups=groups}
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['atst-1'].x, 8); eq(s.figures['atst-1'].y, 6)
  yes(T.deploy(s, {id='hunters', unit='officer', point='green-2', ready=true}), 'a green point takes a deployment')
end

local function fresh() return M.new(B) end

do -- disarming: the counter, Last Stand at the fourth, and the Rebel win when none is left armed
  local ms = fresh()
  for i=1,3 do
    local out = M.notify(ms, {on='interacted', kind='explosive', result='pass', hero='diala', round=1})
    eq(ids(out.events), 'disarm', 'disarm '..i); eq(out.ending, nil)
  end
  local out = M.notify(ms, {on='interacted', kind='explosive', result='fail', hero='diala', round=2})
  eq(#out.events, 0, 'a failed test disarms nothing')
  eq(ms.counters.armed, 3); eq(ms.counters.disarmed, 3)
  out = M.notify(ms, {on='interacted', kind='explosive', result='pass', hero='fenn', round=2})
  eq(ids(out.events), 'disarm last-stand', 'the fourth brings Last Stand')
  local fx = out.events[2].effects
  eq(kinds(fx), 'threat optionalDeployment choose')
  eq(fx[1].amount.threatLevel, 1, 'threat rises by the threat level')
  eq(#out.choices, 1); eq(out.choices[1].by, 'imperial'); eq(ids(out.choices[1].options), 'blow-carried new-explosive')
  local ch = M.choose(ms, out.choices[1].ref, 'new-explosive')
  eq(kinds(ch.effects), 'place addCounter'); eq(ms.counters.armed, 3, 'a seventh explosive goes down armed')
  for i=1,2 do eq(M.notify(ms, {on='interacted', kind='explosive', result='pass', round=3}).ending, nil) end
  out = M.notify(ms, {on='interacted', kind='explosive', result='pass', round=3})
  yes(out.ending, 'the last one disarmed'); eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'all-disarmed')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Veteran Prowess'); eq(out.ending.effects[1].hero, 'fenn')
  eq(kinds(out.ending.rewards), 'xp credits influence')
  eq(out.ending.rewards[1].each, 1); eq(out.ending.rewards[2].perHero, 100); eq(out.ending.rewards[3].amount, 1)
  eq(ms.fired.disarm, 7, 'seven disarmed in all')
  eq(#M.notify(ms, {on='endOfRound', round=3}).events, 0, 'nothing after the end')
end

do -- Last Stand's other choice hurts a hero carrying an explosive, only if one is carried
  local ms = fresh()
  M.notify(ms, {on='interacted', kind='explosive', result='pass', round=1})
  M.notify(ms, {on='tokenTaken', kind='explosive', figure='fenn', round=1})
  eq(ms.counters.carried, 1, 'Fenn carries one')
  for i=1,2 do M.notify(ms, {on='interacted', kind='explosive', result='pass', round=1}) end
  local out = M.notify(ms, {on='interacted', kind='explosive', result='pass', round=2})
  local ch = M.choose(ms, out.choices[1].ref, 'blow-carried')
  eq(kinds(ch.effects), 'damage addCounter'); eq(ch.effects[1].amount, 4); eq(ms.counters.carried, 0)
  eq(ms.counters.armed, 2, 'no new explosive with this choice')
  out = M.notify(ms, {on='interacted', kind='explosive', result='pass', round=3})
  eq(ids(out.events), 'disarm', 'Last Stand happens once')
  ms = fresh()
  for i=1,3 do M.notify(ms, {on='interacted', kind='explosive', result='pass', round=1}) end
  out = M.notify(ms, {on='interacted', kind='explosive', result='pass', round=1})
  ch = M.choose(ms, out.choices[1].ref, 'blow-carried')
  eq(#ch.effects, 0, 'nobody carries one, so it does nothing')
end

do -- carrying, dropping and planting explosives on the AT-ST, which explode at the end of the round
  local ms = fresh()
  M.notify(ms, {on='tokenTaken', kind='explosive', figure='fenn', round=1})
  M.notify(ms, {on='tokenTaken', kind='explosive', figure='gaarkhan', round=1})
  local out = M.notify(ms, {on='tokenDropped', kind='explosive', figure='gaarkhan', round=1})
  eq(ids(out.events), 'drop'); eq(ms.counters.carried, 1)
  M.notify(ms, {on='tokenTaken', kind='explosive', figure='diala', round=1})
  out = M.notify(ms, {on='tokenDelivered', kind='explosive', to='atst', figure='fenn', round=1})
  eq(ids(out.events), 'plant'); eq(ms.counters.onAtst, 1)
  M.notify(ms, {on='tokenDelivered', kind='explosive', to='atst', figure='diala', round=1})
  eq(ms.counters.onAtst, 2); eq(ms.counters.carried, 0)
  out = M.notify(ms, {on='endOfRound', round=1})
  eq(ids(out.events), 'detonate')
  local dmg = 0
  for _,e in ipairs(out.events[1].effects) do if e.kind=='damage' then dmg = dmg+e.amount; eq(e.target, 'atst') end end
  eq(dmg, 10, '5 damage for each of two explosives'); eq(ms.counters.onAtst, 0, 'the card is cleared')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(#out.events, 0, 'nothing on the card, nothing explodes')
end

do -- Small Victory: the AT-ST's fall
  local ms = fresh()
  local out = M.notify(ms, {on='defeated', unit='atst', side='imperial', round=3})
  eq(ids(out.events), 'small-victory')
  local fx = out.events[1].effects
  eq(fx[1].kind, 'roll'); eq(list(fx[1].dice), 'red red')
  local dep
  for _,e in ipairs(fx) do if e.kind=='deploy' then dep = e end end
  eq(dep.group, 'trandoshan'); eq(list(dep.to.points), 'green-1 green-2 green-3'); eq(dep.to.choice, 'imperial')
  eq(out.ending, nil, 'the mission goes on')
  eq(#M.notify(ms, {on='defeated', unit='atst', round=4}).events, 0, 'once')
end

do -- the Empire's endings: round 5 ends, or every hero is wounded
  local ms = fresh()
  for r=1,4 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  local out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.winner, 'imperial'); eq(out.ending.id, 'burned-out')
  eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)
  ms = fresh()
  out = M.notify(ms, {on='heroesWounded', round=2})
  eq(out.ending.winner, 'imperial', 'every hero wounded')
end

print('Brushfire mission tests passed')
