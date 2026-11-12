-- Temptation, the red side mission for Diala Passil (Core Campaign Guide page 7, with the FAQ's correction): its grid
-- (maps/temptation.lua) and its mission in Buddy's format (missions/temptation.lua), driven through the tracker.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/temptation.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/temptation.lua')
local M, T = IAMission, IATactics
local P = IAMissions.temptation
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs) do o[i] = x.kind end return list(o) end

do -- the grid
  local grid = IAMap.maps.temptation
  yes(grid, 'the grid loads into IAMap.maps')
  eq(#grid.rows, 11, 'eleven rows'); eq(#grid.rows[1], 13, 'thirteen columns')
  eq(#IAMap.validate(grid), 0, 'the grid has no problems')
  eq(grid.table, nil, 'not lined up with the table yet'); yes(grid.alignment, 'says why not')
  eq(list(grid.tiles), '02A 09A 10A 13A 14A 18A 18A 27B 28B 32B 32B 36B 38B 38B', 'tiles as the guide lists them')
  local count = {}
  for _,p in ipairs(grid.points) do count[p.kind] = (count[p.kind] or 0)+1 end
  eq(count.entrance, 1); eq(count.deployment, 1, 'one red point'); eq(count.crate, 4); eq(count.token, nil, 'no tokens on the map')
  eq(#grid.doors, 1); eq(grid.doors[1].id, 'chamber-door')
  eq(#grid.areas['holocron-chamber'], 9, 'the Holocron Chamber is tile 28B, three by three')
  local m = IAMap.load(grid, true)
  eq(IAMap.areaOf(m, 1, 6), 'holocron-chamber')
  eq(IAMap.edge(m, 3, 6, 4, 6), 'door:chamber-door', 'the door between the chamber and the corridor')
  eq(IAMap.edge(m, 3, 8, 4, 8), 'wall', 'the chamber is closed beside the door')
  eq(IAMap.edge(m, 5, 6, 6, 6), 'wall', 'the corridor is walled off from the courtyard')
  eq(IAMap.edge(m, 6, 4, 6, 5), 'impassable', 'the ruined stones on the courtyard\'s north row')
  eq(IAMap.square(m, 9, 5), 'blocking'); eq(IAMap.square(m, 7, 7), 'blocking')
  eq(IAMap.square(m, 11, 4), 'difficult', 'the stream in the north-east')
end

do -- the mission checks out, alone and against its grid
  local grid = IAMap.maps.temptation
  eq(M.validate(P, T.UNITS), nil, 'a valid mission')
  eq(M.validate(P, T.UNITS, grid), nil, 'agrees with its grid')
  eq(P.map.grid, 'temptation'); eq(P.trust, 'drafted'); yes(P.source:find('FAQ'), 'the FAQ is applied')
  local s = P.setup
  eq(list(s.initial), 'nexuElite royalGuard stormtrooper'); eq(list(s.reserved), 'vader'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'diala', 'Diala must be in the party')
  for _,g in ipairs(s.initial) do yes(s.positions[g], 'a starting square for '..g) end
  eq(P.counters.pool, 8, 'eight tokens of inner strength')
  local lock = M.rule(P, 'chamber-door-locked')
  eq(lock.kind, 'locked'); eq(lock.to, 'all'); eq(list(lock.doors), 'chamber-door'); eq(lock.except, 'diala')
  eq(M.rule(P, 'deploy-anywhere').kind, 'deployAnywhere')
  eq(M.rule(P, 'vader-threshold').active, false, 'the FAQ threshold applies once Vader is in')
  eq(list(M.squaresFor(P, {point='red'}, grid)), '1,6', 'Vader\'s point')
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(P.story[k] and #P.story[k]<260, 'a short '..k) end
end

do -- the tactics engine can set the starting position up (the elite Nexu stands in as the Nexu, pending its card)
  local groups = {{id='heroes', side='rebel', unit='diala', figures={{id='diala', at={12,10}}}}}
  for _,g in ipairs(P.setup.initial) do
    local figs = {}
    for i,at in ipairs(P.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side='imperial', unit=T.UNITS[g] and g or 'nexu', figures=figs}
  end
  local s = T.new{map=IAMap.maps.temptation, threat=0, threatLevel=P.setup.threatLevel, groups=groups, allow=M.rule(P, 'chamber-door-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['chamber-door'].imperial, false, 'no Imperial figure opens the door')
end

local function fresh() return M.new(P) end

do -- the status phase: one token goes, and one more on a failed Insight test
  local ms = fresh()
  local out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'status'); eq(ms.counters.pool, 7)
  local test = out.events[1].effects[2]
  eq(test.kind, 'test'); eq(list(test.attributes), 'insight'); eq(test.who, 'diala')
  out = M.notify(ms, {on='tested', hero='diala', attribute='insight', result='fail', target='inner-strength', round=2})
  eq(ids(out.events), 'faltered'); eq(ms.counters.pool, 6)
  out = M.notify(ms, {on='tested', hero='diala', attribute='insight', result='pass', target='inner-strength', round=4})
  eq(#out.events, 0, 'a pass costs nothing'); eq(ms.counters.pool, 6)
end

do -- a wounded hero costs one token for each activation token that hero has
  local ms = fresh()
  local out = M.notify(ms, {on='heroWounded', hero='fenn', round=2})
  eq(ids(out.events), 'wounds'); eq(ms.counters.pool, 7)
  ms = fresh(); ms.counters.heroActivations = 2   -- a two-hero party: two activation tokens each
  M.notify(ms, {on='heroWounded', hero='diala', round=2}); eq(ms.counters.pool, 6)
end

do -- Allure of Power at the end of rounds 1, 3 and 5, each with Diala's choice
  local ms = fresh()
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(ids(out.events), 'status allure'); eq(ms.counters.pool, 7)
  eq(#out.choices, 1); eq(out.choices[1].by, 'rebel'); eq(ids(out.choices[1].options), 'strike claim')
  local ch = M.choose(ms, out.choices[1].ref, 'strike')
  eq(kinds(ch.effects), 'addCounter interrupt'); eq(ms.counters.pool, 6)
  eq(ch.effects[2].figure, 'diala'); eq(list(ch.effects[2].actions), 'move2 attack attack')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'status', 'no Allure in round 2'); eq(ms.counters.pool, 5)
  out = M.notify(ms, {on='endOfRound', round=3})
  eq(ids(out.events), 'status allure'); eq(ms.counters.pool, 4)
  ch = M.choose(ms, out.choices[1].ref, 'claim')
  eq(kinds(ch.effects), 'addCounter addCounter heal interrupt')
  eq(ms.counters.pool, 3); eq(ms.counters.claimed, 1)
  eq(ch.effects[3].amount, 2); eq(ch.effects[3].strain, 2); eq(ch.effects[3].within, 3)
  eq(ch.effects[4].by, 'imperial', 'then an Imperial figure moves and attacks')
  M.notify(ms, {on='endOfRound', round=4})
  eq(ms.counters.pool, 2)
  out = M.notify(ms, {on='endOfRound', round=5})
  eq(ids(out.events), 'status allure'); eq(ms.counters.pool, 1)
  M.choose(ms, out.choices[1].ref, 'claim')
  eq(ms.fired.allure, 3, 'three times in all')
end

do -- Hatred: the door opens, Vader arrives, and the FAQ's running total of damage brings him down
  local ms = M.new(P, {threatLevel=3})
  local out = M.notify(ms, {on='doorOpened', door='chamber-door', by='diala', round=2})
  eq(ids(out.events), 'hatred')
  local fx = out.events[1].effects
  eq(kinds(fx), 'activatePoint deploy enableRule')
  eq(fx[2].group, 'vader'); eq(fx[2].to.point, 'red')
  yes(ms.rules['vader-threshold'], 'the threshold now holds')
  out = M.notify(ms, {on='damaged', target='vader', amount=2, round=2}); eq(out.ending, nil)
  out = M.notify(ms, {on='damaged', target='vader', amount=3, round=3}); eq(out.ending, nil, '5 of 6')
  out = M.notify(ms, {on='damaged', target='diala', amount=4, round=3}); eq(out.ending, nil, 'other figures\' damage does not count')
  out = M.notify(ms, {on='damaged', target='vader', amount=1, round=3})
  yes(out.ending, 'twice the threat level in all'); eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'vader-falls')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Shu Yen\'s Lightsaber'); eq(out.ending.effects[1].hero, 'diala')
  eq(kinds(out.ending.rewards), 'xp credits influence')
  eq(#M.notify(ms, {on='doorOpened', door='chamber-door', round=4}).events, 0, 'nothing after the end')
  ms = fresh()
  M.notify(ms, {on='doorOpened', door='chamber-door', round=2})
  out = M.notify(ms, {on='doorOpened', door='chamber-door', round=3}); eq(#out.events, 0, 'Hatred happens once')
end

do -- the Empire's endings: Diala withdraws, or her tokens run out
  local ms = fresh()
  local out = M.notify(ms, {on='heroWithdrawn', hero='fenn', round=3}); eq(out.ending, nil, 'another hero withdrawing')
  out = M.notify(ms, {on='heroWithdrawn', hero='diala', round=3})
  eq(out.ending.winner, 'imperial'); eq(out.ending.id, 'lost-to-darkness')
  eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)
  ms = fresh()
  for r=1,7 do
    out = M.notify(ms, {on='heroWounded', hero='h'..r, round=r}); eq(out.ending, nil, 'tokens left after '..r)
  end
  out = M.notify(ms, {on='heroWounded', hero='h8', round=8})
  eq(out.ending.winner, 'imperial', 'the last token gone'); eq(ms.counters.pool, 0)
  ms = fresh(); ms.counters.pool = 1
  out = M.notify(ms, {on='endOfRound', round=1})
  eq(out.ending.id, 'lost-to-darkness', 'the status phase can take the last one')
  -- The User's ruling (12 November 2026): claiming and discarding are two different things, so a claimed token is
  -- not discarded. Once Diala has claimed one she can never have discarded all eight, and the empty pool ends nothing.
  ms = fresh()
  out = M.notify(ms, {on='endOfRound', round=1})          -- status: 7 left, and Allure of Power
  M.choose(ms, out.choices[1].ref, 'claim')                -- 6 left, 1 claimed
  eq(ms.counters.pool, 6); eq(ms.counters.claimed, 1)
  for r=1,6 do out = M.notify(ms, {on='heroWounded', hero='h'..r, round=2}) end
  eq(ms.counters.pool, 0, 'no token left in her play area'); eq(out.ending, nil, 'but one was claimed, not discarded')
  yes(not ms.over, 'the mission goes on')
  out = M.notify(ms, {on='heroWithdrawn', hero='diala', round=3}); eq(out.ending.id, 'lost-to-darkness', 'Diala withdrawing still ends it')
end

print('Temptation mission tests passed')
