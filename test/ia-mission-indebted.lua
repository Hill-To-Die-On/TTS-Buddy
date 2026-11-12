-- Imperial Assault: Indebted, a red side mission of the Core campaign (Campaign Guide page 9, with the FAQ's correction),
-- in Buddy's mission format (missions/FORMAT.md) on its grid (maps/indebted.lua). Checks the grid, the mission against
-- its grid, the starting position in the tactics engine, and the tracker through every event and both endings.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/indebted.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/indebted.lua')
local M, T = IAMission, IATactics
local I = IAMissions.indebted
local G = IAMap.maps.indebted
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function at(s) local x, y = s:match('(%d+),(%d+)'); return {tonumber(x), tonumber(y)} end
local function rolls(fx) -- the cannons that fire, as 'cannon:dice'
  local o = {}
  for _,e in ipairs(fx) do if e.kind=='roll' then o[#o+1] = e.cannon..':'..list(e.dice) end end
  return list(o)
end

do -- the grid is sound and loads
  yes(G, 'the grid is registered in IAMap.maps')
  local problems = IAMap.validate(G)
  eq(#problems, 0, 'grid problems: '..list(problems))
  local m = IAMap.load(G)
  eq(m.w, 16); eq(m.h, 15)
  eq(IAMap.square(m, 3, 3), 'blocking', 'the consoles in the north-west room'); eq(IAMap.square(m, 10, 8), 'blocking', 'the tree')
  eq(IAMap.square(m, 13, 9), 'blocking'); eq(IAMap.square(m, 14, 10), 'difficult', 'the pool')
  eq(IAMap.edge(m, 15, 5, 15, 6), 'door:cell-door'); eq(IAMap.edge(m, 16, 5, 16, 6), 'door:cell-door', 'the cell door is two squares wide')
  eq(IAMap.edge(m, 15, 7, 15, 8), 'wall', 'the cell is closed to the forest')
  eq(IAMap.areaOf(m, 15, 7), 'cell')
  yes(not IAMap.reachable(m, 16, 10)['15,7'], 'the cell is shut off while its door is closed')
  yes(IAMap.reachable(m, 16, 10, {open={['cell-door']=true}})['15,7'], 'and open once the door opens')
  local count, cannons = {}, {}
  for _,p in ipairs(m.points) do
    count[p.kind] = (count[p.kind] or 0)+1
    if p.kind=='token' and p.id:find('cannon') then cannons[#cannons+1] = p.id..'@'..p.x..','..p.y end
  end
  eq(count.terminal, 3); eq(count.crate, 4); eq(count.deployment, 3); eq(count.entrance, 1)
  eq(list(cannons), 'cannon-yellow@5,3 cannon-red@14,3 cannon-green@9,13')
  eq(IAMap.square(m, 9, 13), 'blocking', 'the green cannon stands on blocking terrain (a solid red outline round 9,13)')
  for _,p in ipairs(m.points) do if p.id=='cannon-green' then yes(p.onTerrain, 'its point sits on the terrain') end end
end

do -- the mission is valid, on its own and against its grid
  eq(M.validate(I, T.UNITS), nil, 'Indebted is a valid mission')
  eq(M.validate(I, T.UNITS, G), nil, 'Indebted agrees with its grid')
  eq(I.map.grid, 'indebted'); eq(I.trust, 'drafted'); yes(I.source:find('FAQ'), 'says the FAQ was applied')
end

do -- setup, as the guide lists it
  local s = I.setup
  eq(list(s.initial), 'nexu stormtrooperElite'); eq(list(s.reserved), 'eweb'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'gaarkhan', 'Gaarkhan must be in the party')
  eq(list(s.positions.nexu), '8,4'); eq(list(s.positions.stormtrooperElite), '8,7 9,7 9,10')
  local d = M.rule(I, 'door-locked'); eq(d.kind, 'locked'); eq(d.allow['cell-door'], false)
  local t = M.rule(I, 'disable-terminal'); eq(t.kind, 'interact'); eq(list(t.test.attributes), 'tech strength'); eq(t.test.successes, 1)
  local c = M.rule(I, 'disable-cannon'); eq(c.kind, 'interact'); eq(list(c.test.attributes), 'strength'); eq(c.test.successes, 2)
  local p = M.rule(I, 'pulse-cannons'); eq(p.targets, 'rebel', 'the FAQ: a cannon fires at a Rebel figure, not only a hero')
  yes(p.text:find('Rebel figure'), 'and its text says so'); eq(list(p.dice), 'red yellow')
  eq(M.rule(I, 'rescue').target, 'shortatha')
end

do -- the tactics engine sets the mission up on its grid
  local groups = {{id='gaarkhan', side='rebel', unit='gaarkhan', figures={{id='gaarkhan', at=at('16,10')}}}}
  for _,g in ipairs(I.setup.initial) do
    local figs = {}
    for i,sq in ipairs(I.setup.positions[g]) do figs[i] = {id=g..'-'..i, at=at(sq)} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=G, threat=0, threatLevel=I.setup.threatLevel, groups=groups, allow=M.rule(I, 'door-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='yellow', ready=true}), 'Prison Guards: the E-Web at the yellow point')
  eq(s.figures['eweb-1'].x, 12); eq(s.figures['eweb-1'].y, 2)
end

do -- the pulse cannons fire at the end of every round, each that is still in play
  local ms = M.new(I)
  for r=1,3 do
    local out = M.notify(ms, {on='endOfRound', round=r})
    eq(ids(out.events), 'cannons-fire', 'round '..r)
    eq(rolls(out.events[1].effects), 'cannon-yellow:red yellow cannon-red:red yellow cannon-green:red yellow')
  end
end

do -- the terminals: all three disabled open the cell, and the Prison Guards come out
  local ms = M.new(I)
  local out = M.notify(ms, {on='interacted', target='terminal-1', result='fail', round=1})
  eq(#out.events, 0, 'a failed test does nothing')
  out = M.notify(ms, {on='interacted', target='terminal-1', result='pass', round=1})
  eq(ids(out.events), 'terminal-1-disabled'); eq(ms.counters.terminals, 1); yes(ms.tokens['terminal-1'].removed, 'the hero claims it')
  out = M.notify(ms, {on='interacted', target='terminal-3', result='pass', round=2})
  eq(ids(out.events), 'terminal-3-disabled'); eq(ms.doors['cell-door'].open, false, 'two of three')
  out = M.notify(ms, {on='interacted', target='terminal-2', result='pass', round=2})
  eq(ids(out.events), 'terminal-2-disabled cell-opens prison-guards')
  eq(ms.doors['cell-door'].open, true, 'the cell door opens'); yes(not ms.rules['door-locked'])
  local fx = out.events[3].effects
  eq(fx[1].kind, 'deploy'); eq(fx[1].group, 'eweb'); eq(fx[1].to.point, 'yellow')
  out = M.notify(ms, {on='interacted', target='terminal-2', result='pass', round=3})
  eq(#out.events, 0, 'each terminal once')
end

do -- the cannons: disabling one stops it firing; two disabled bring Divert Power and two red dice for the last
  local ms = M.new(I)
  eq(ids(M.notify(ms, {on='interacted', target='cannon-red', result='fail', round=1}).events), 'cannon-red-strain', 'a failed test leaves it, with its strain')
  eq(ms.counters['strain-red'], 0, 'no successes, no strain')
  local ms2 = M.new(I)
  M.notify(ms2, {on='interacted', target='cannon-yellow', result='fail', successes=1, round=1})
  eq(ms2.counters['strain-yellow'], 1); yes(not ms2.tokens['cannon-yellow'].removed, 'one success is not enough')
  local o2 = M.notify(ms2, {on='interacted', target='cannon-yellow', result='fail', successes=1, round=2})
  yes(ms2.tokens['cannon-yellow'].removed, 'two failed attempts with a success each add up to the two needed')
  local out = M.notify(ms, {on='interacted', target='cannon-red', result='pass', round=1})
  eq(ids(out.events), 'cannon-red-disabled'); yes(ms.tokens['cannon-red'].removed); eq(ms.counters.cannons, 1)
  out = M.notify(ms, {on='endOfRound', round=1})
  eq(rolls(out.events[1].effects), 'cannon-yellow:red yellow cannon-green:red yellow', 'the red cannon is gone')
  out = M.notify(ms, {on='interacted', target='cannon-green', result='pass', round=2})
  eq(ids(out.events), 'cannon-green-disabled divert-power')
  local dp = out.events[2].effects
  eq(dp[1].kind, 'threat'); eq(M.amount(ms, dp[1].amount), 2, 'threat up by the threat level')
  yes(ms.rules['diverted'], 'the last cannon rolls two red dice from now on')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(rolls(out.events[1].effects), 'cannon-yellow:red red')
  out = M.notify(ms, {on='interacted', target='cannon-yellow', result='pass', round=3})
  eq(ids(out.events), 'cannon-yellow-disabled', 'Divert Power happens once')
  out = M.notify(ms, {on='endOfRound', round=3})
  eq(rolls(out.events[1].effects), '', 'no cannon left to fire')
end

do -- endings: Shortatha rescued for the Rebels; round 6 or every hero wounded for the Empire
  local ms = M.new(I)
  local out = M.notify(ms, {on='interacted', target='shortatha', hero='gaarkhan', round=4})
  eq(out.ending.id, 'shortatha-rescued'); eq(out.ending.winner, 'rebel')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Life Debt'); eq(out.ending.effects[1].hero, 'gaarkhan')
  eq(kinds(out.ending.rewards), 'xp credits influence')
  eq(out.ending.rewards[1].each, 1); eq(out.ending.rewards[2].perHero, 100); eq(out.ending.rewards[3].amount, 1)

  ms = M.new(I)
  for r=1,5 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r..' is not the last') end
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.id, 'held-out'); eq(out.ending.winner, 'imperial')
  eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)

  ms = M.new(I)
  out = M.notify(ms, {on='heroesWounded', round=2})
  eq(out.ending.id, 'held-out', 'every hero wounded'); eq(out.ending.winner, 'imperial')
end

do -- the story is short, one line for each moment
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(I.story[k] and #I.story[k]<220, 'a short '..k) end
end

print('Indebted mission tests passed')
