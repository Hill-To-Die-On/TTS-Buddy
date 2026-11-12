-- Imperial Assault story missions, group a: A New Threat, Under Siege and Captured (missions/*.lua on their grids in
-- maps/*.lua). Each mission is checked against its grid, set up in the tactics engine, and its tracker is driven
-- through every event and every ending.
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs({'a-new-threat', 'under-siege', 'captured'}) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs({'a-new-threat', 'under-siege', 'captured'}) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
local M, T = IAMission, IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function find(xs, kind, field, value)
  for _,x in ipairs(xs or {}) do if x.kind==kind and (field==nil or x[field]==value) then return x end end
end

-- The groups of a mission's setup on its grid, with one hero; groups whose unit the tactics engine does not have yet
-- (IAMission.PENDING_UNITS) are left out, since the engine cannot build them.
local function setupState(m, grid, hero, extra)
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at=hero}}}}
  local seen = {}
  for _,g in ipairs(m.setup.initial) do
    if T.UNITS[g] and not seen[g] then
      seen[g] = true
      for gi,squares in ipairs(IAMission.positionGroups(m.setup.positions[g])) do
        local gid = gi==1 and g or g..'-'..string.char(96+gi)
        local figs = {}
        for i,at in ipairs(squares) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=gid..'-'..i, at={tonumber(x), tonumber(y)}} end
        groups[#groups+1] = {id=gid, side='imperial', unit=g, figures=figs}
      end
    end
  end
  for _,g in ipairs(extra or {}) do groups[#groups+1] = g end
  local allow
  for _,r in ipairs(m.rules) do if r.allow then allow = r.allow end end
  return T.new{map=grid, threat=m.setup.threat, threatLevel=m.setup.threatLevel, groups=groups, allow=allow}
end

-- Every check runs inside xpcall so that a failure exits non-zero.
local ok, err = xpcall(function()

do -- A New Threat
  local A, grid = IAMissions['a-new-threat'], IAMap.maps['a-new-threat']
  eq(#IAMap.validate(grid), 0, 'the grid is sound')
  eq(M.validate(A, T.UNITS, grid), nil, 'A New Threat agrees with its grid')
  eq(list(A.setup.initial), 'nexuElite probeDroid probeDroid probeDroidElite'); eq(list(A.setup.reserved), 'weiss nexu'); eq(A.setup.open, 2)
  yes(T.UNITS.nexuElite, 'the elite Nexu is in the roster'); yes(T.UNITS.weiss, 'and General Weiss')
  eq(list(M.squaresFor(A, {point='yellow'}, grid)), '2,8', 'Weiss arrives at the yellow point')

  -- The tactics engine: the two regular Probe Droid groups and the elite one; the elite Nexu is pending in the
  -- engine, so it is left out.
  local s = setupState(A, grid, {6, 8})
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['probeDroidElite-1'].x, 8); eq(s.figures['probeDroid-1'].y, 12); eq(s.figures['probeDroid-b-1'].x, 10)

  -- Defence Protocols: each door opening brings one response, each response once.
  local ms = M.new(A)
  local out = M.notify(ms, {on='doorOpened', door='north-door', round=1})
  eq(ids(out.events), 'defence-protocols'); eq(#out.choices, 1)
  local c = out.choices[1]; eq(c.by, 'imperial'); eq(ids(c.options), 'stun threat probe-droids nexu')
  local got = M.choose(ms, c.ref, 'threat'); eq(kinds(got.effects), 'threat'); eq(got.effects[1].amount, 6)
  out = M.notify(ms, {on='doorOpened', door='east-door', round=2})
  eq(ids(out.events), 'defence-protocols', 'it fires again for the next door'); eq(ids(out.choices[1].options), 'stun probe-droids nexu', 'threat was used')
  got = M.choose(ms, out.choices[1].ref, 'nexu'); eq(got.effects[1].group, 'nexu'); eq(got.effects[1].to.within, 3)
  out = M.notify(ms, {on='doorOpened', door='south-door', round=3})
  eq(ids(out.choices[1].options), 'stun probe-droids')
  got = M.choose(ms, out.choices[1].ref, 'stun')
  eq(got.effects[1].kind, 'test'); eq(list(got.effects[1].attributes), 'insight'); eq(got.effects[1].fail[1].condition, 'stunned')
  no(M.choose(ms, out.choices[1].ref, 'probe-droids'), 'one response per door')
  local probe = A.events[2].effects[1].options[3].effects[1]; eq(probe.kind, 'interrupt'); eq(list(probe.actions), 'move attack')

  -- Arrival at the end of round 5, once.
  for r=1,4 do eq(#M.notify(ms, {on='endOfRound', round=r}).events, 0, 'nothing at the end of round '..r) end
  out = M.notify(ms, {on='endOfRound', round=5}); eq(ids(out.events), 'arrival')
  eq(out.events[1].effects[1].group, 'weiss'); eq(out.events[1].effects[1].to.point, 'yellow')
  eq(out.ending, nil, 'round 5 is not the last')
  out = M.notify(ms, {on='endOfRound', round=6}); eq(#out.events, 0)
  out = M.notify(ms, {on='endOfRound', round=7})
  eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial')
  eq(find(out.ending.effects, 'missionCard').card, 'Fly Solo'); eq(find(out.ending.effects, 'xp').imperial, 1)
  local r = out.ending.rewards
  eq(kinds(r), 'xp credits influence influence', 'the heroes were too slow: the Imperial player gets the extra influence')

  -- Every terminal investigated by round 5: the Rebels win with the speed bonus.
  ms = M.new(A)
  eq(#M.notify(ms, {on='interacted', kind='terminal', target='terminal-2', colour='red', result='fail', round=1}).events, 0, 'a failed test investigates nothing')
  out = M.notify(ms, {on='interacted', kind='terminal', target='terminal-2', colour='red', result='pass', round=2})
  eq(ids(out.events), 'revelation-red'); yes(ms.tokens['terminal-red'].revealed); eq(ms.counters.investigated, 1)
  out = M.notify(ms, {on='interacted', kind='terminal', target='terminal-1', colour='green', result='pass', round=3}); eq(ids(out.events), 'revelation-green')
  out = M.notify(ms, {on='interacted', kind='terminal', target='terminal-3', colour='blue', result='pass', round=5})
  eq(ids(out.events), 'revelation-blue')
  eq(out.ending.id, 'investigated'); eq(out.ending.winner, 'rebel')
  eq(find(out.ending.effects, 'missionCard').card, 'Imperial Hospitality'); eq(find(out.ending.effects, 'xp').heroes, 1)
  eq(kinds(out.ending.rewards), 'xp credits influence credits', 'investigated in time: 100 more credits a hero')

  -- Investigated in round 6: the Rebels still win, but the Imperial player gets the influence.
  ms = M.new(A)
  M.notify(ms, {on='interacted', kind='terminal', colour='red', result='pass', round=2})
  M.notify(ms, {on='interacted', kind='terminal', colour='blue', result='pass', round=4})
  out = M.notify(ms, {on='interacted', kind='terminal', colour='green', result='pass', round=6})
  eq(out.ending.winner, 'rebel'); eq(kinds(out.ending.rewards), 'xp credits influence influence')

  -- Every hero wounded.
  ms = M.new(A)
  out = M.notify(ms, {on='heroesWounded', round=3}); eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial')
end

do -- Under Siege
  local U, grid = IAMissions['under-siege'], IAMap.maps['under-siege']
  eq(#IAMap.validate(grid), 0, 'the grid is sound')
  eq(grid.reachFrom, '6,10', 'no entrance: the heroes deploy in any interior space')
  eq(M.validate(U, T.UNITS, grid), nil, 'Under Siege agrees with its grid')
  eq(U.setup.heroes, 'interior'); eq(list(U.setup.reserved), 'atst vader royalGuard stormtrooperElite'); eq(U.setup.open, 2)
  for _,t in ipairs(U.tokens) do eq(IAMap.areaOf(IAMap.load(grid), t.at:match('(%d+),(%d+)')), t.area, t.id..' lies on its tile') end
  eq(list(M.squaresFor(U, {points={'yellow-nw', 'yellow-east'}}, grid)), '4,1 18,10')

  local s = setupState(U, grid, {3, 10})
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['eweb-1'].x, 13); eq(s.allow['east-door'], false, 'the doors are locked to Imperial figures too')

  -- The waves and the two choices.
  local ms = M.new(U)
  eq(#M.notify(ms, {on='endOfRound', round=1}).events, 0)
  local out = M.notify(ms, {on='endOfRound', round=2}); eq(ids(out.events), 'wave-1')
  eq(out.events[1].effects[1].group, 'royalGuard'); eq(out.events[1].effects[2].amount, 5)
  out = M.notify(ms, {on='endOfRound', round=3}); eq(ids(out.events), 'assault'); eq(ids(out.choices[1].options), 'breach threat')
  local got = M.choose(ms, out.choices[1].ref, 'breach')
  eq(#got.choices, 1, 'which door?'); eq(ids(got.choices[1].options), 'north-door west-door east-door south-door')
  got = M.choose(ms, got.choices[1].ref, 'west-door')
  eq(kinds(got.effects), 'removeDoor roll'); yes(ms.doors['west-door'].open, 'a removed door no longer blocks')
  eq(list(got.effects[2].dice), 'red'); yes(got.effects[2].effects[1].text:find('Rebel figure'), 'FAQ: every Rebel figure near the door, not only heroes')
  out = M.notify(ms, {on='endOfRound', round=4}); eq(ids(out.events), 'wave-2'); eq(out.events[1].effects[1].group, 'stormtrooperElite')
  out = M.notify(ms, {on='endOfRound', round=5}); eq(ids(out.events), 'specialists'); eq(ids(out.choices[1].options), 'walker strike')
  got = M.choose(ms, out.choices[1].ref, 'strike'); eq(kinds(got.effects), 'optionalDeployment instruction'); eq(got.effects[1].at, 'red')
  no(ms.points.red, 'deploying at the red point does not make it active (FAQ)')
  out = M.notify(ms, {on='endOfRound', round=6}); eq(ids(out.events), 'wave-3'); eq(out.events[1].effects[1].group, 'vader')
  out = M.notify(ms, {on='endOfRound', round=7}); eq(#out.events, 0); eq(out.ending, nil)
  out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending.id, 'held-out'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'missionCard xp credits'); eq(out.ending.effects[1].card, 'Imperial Hospitality')
  eq(kinds(out.ending.rewards), 'xp credits influence')
  local walker = U.events[5].effects[1].options[1].effects[1]; eq(walker.group, 'atst'); eq(list(walker.to.points), 'yellow-nw yellow-east')
  local assaultThreat = U.events[3].effects[1].options[2].effects[1]; eq(assaultThreat.amount, 3)

  -- Four sites by the end of round 5: Fly Solo.
  ms = M.new(U)
  M.notify(ms, {on='secured', target='site-junction', kind='capture', round=3})
  M.notify(ms, {on='endOfRound', round=3})
  M.notify(ms, {on='secured', target='site-nw', kind='capture', round=4})
  M.notify(ms, {on='secured', target='site-east', kind='capture', round=4})
  eq(M.notify(ms, {on='endOfRound', round=4}).ending, nil, 'three sites')
  out = M.notify(ms, {on='secured', target='site-west', kind='capture', round=5}); eq(out.ending, nil, 'the site ending waits for the end of the round')
  eq(ms.counters.secured, 4)
  out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.id, 'overrun'); eq(out.ending.winner, 'imperial')
  eq(kinds(out.ending.effects), 'missionCard xp influence'); eq(out.ending.effects[1].card, 'Fly Solo'); eq(out.ending.effects[2].imperial, 1)

  -- Four sites at the end of round 6: Imperial Hospitality.
  ms = M.new(U)
  for i,site in ipairs({'site-nw', 'site-junction', 'site-east', 'site-west'}) do M.notify(ms, {on='secured', target=site, kind='capture', round=6}) end
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.id, 'overrun'); eq(kinds(out.ending.effects), 'missionCard xp'); eq(out.ending.effects[1].card, 'Imperial Hospitality'); eq(out.ending.effects[2].each, 1)

  -- Every hero withdrawn: the Empire wins, Imperial Hospitality.
  ms = M.new(U)
  out = M.notify(ms, {on='heroesWithdrawn', round=2})
  eq(out.ending.id, 'overrun'); eq(out.ending.effects[1].card, 'Imperial Hospitality')

  -- FAQ: the fourth site at the end of round 8: both endings hold and the Imperial player picks.
  ms = M.new(U)
  for _,site in ipairs({'site-nw', 'site-junction', 'site-east'}) do M.notify(ms, {on='secured', target=site, kind='capture', round=7}) end
  eq(M.notify(ms, {on='endOfRound', round=7}).ending, nil)
  M.notify(ms, {on='secured', target='site-south', kind='capture', round=8})
  out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending, nil); eq(out.tie.by, 'imperial'); eq(list(out.tie.endings), 'held-out overrun')
  local fin = M.endWith(ms, 'overrun'); eq(fin.ending.winner, 'imperial'); eq(fin.ending.effects[1].card, 'Imperial Hospitality')
end

do -- Captured
  local C, grid = IAMissions.captured, IAMap.maps.captured
  eq(#IAMap.validate(grid), 0, 'the grid is sound')
  eq(M.validate(C, T.UNITS, grid), nil, 'Captured agrees with its grid')
  eq(list(C.setup.initial), 'officer officerElite stormtrooper stormtrooperElite'); eq(#C.setup.reserved, 0); eq(C.setup.open, 3)
  eq(C.setup.allies.allowed, false, 'heroes cannot bring allies')
  eq(#M.squaresFor(C, {area='trash-compactor'}, grid), 36, 'the Trash Compactor is a 6 by 6 tile')

  local s = setupState(C, grid, {16, 8})
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['hallway-door'], false); eq(s.allow['storage-door'], false)

  eq(M.new(C).counters.itemsFaceDown, 4, 'four heroes unless told otherwise')
  local ms = M.new(C, {heroes=2})
  eq(ms.counters.itemsFaceDown, 2, 'one for each hero')
  no(ms.rules.terminals, 'the passage rules wait for Escape')
  eq(#M.notify(ms, {on='interacted', target='terminal-red', result='pass', round=1}).events, 0, 'terminals do nothing before Escape')
  local out = M.notify(ms, {on='interacted', target='equipment', hero='fenn', round=1}); eq(ids(out.events), 'items-recovered')
  out = M.notify(ms, {on='interacted', target='equipment', hero='diala', round=2}); eq(ids(out.events), 'items-recovered escape')
  yes(ms.rules.terminals); yes(ms.rules.teleport); yes(ms.rules.depart)
  eq(M.notify(ms, {on='heroesAt', kind='passage', colour='yellow', round=2}).ending, nil, 'the yellow passages are still closed')
  out = M.notify(ms, {on='interacted', target='terminal-red', result='pass', round=3}); eq(ids(out.events), 'red-passages')
  eq(ms.tokens['red-hallway'].side, 'rebel'); eq(ms.tokens['red-storage'].side, 'rebel'); eq(ms.tokens['yellow-1'].side, 'imperial')
  eq(ms.doors['hallway-door'].locked, 'all')
  eq(#M.notify(ms, {on='interacted', target='terminal-yellow-1', result='fail', round=4}).events, 0)
  out = M.notify(ms, {on='interacted', target='terminal-yellow-2', result='pass', round=4}); eq(ids(out.events), 'yellow-passages doors-open')
  eq(ms.tokens['yellow-2'].side, 'rebel'); yes(ms.doors['storage-door'].open); eq(ms.doors['hallway-door'].locked, nil)
  out = M.notify(ms, {on='heroesAt', kind='passage', colour='yellow', round=5})
  eq(out.ending.id, 'departed'); eq(out.ending.winner, 'rebel'); eq(#out.ending.effects, 0); eq(#out.ending.rewards, 0)

  ms = M.new(C)
  out = M.notify(ms, {on='heroesWounded', round=4})
  eq(out.ending.id, 'recaptured'); eq(out.ending.winner, 'imperial'); eq(kinds(out.ending.effects), 'influence'); eq(out.ending.effects[1].amount, 2)
end

do -- house style and story length in all three
  for _,id in ipairs({'a-new-threat', 'under-siege', 'captured'}) do
    local m = IAMissions[id]
    for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(m.story[k] and #m.story[k]<220, id..': a short '..k) end
  end
end

end, debug and debug.traceback or function(e) return e end)
if not ok then print(err); os.exit(1) end
print('Imperial Assault story a tests passed')
