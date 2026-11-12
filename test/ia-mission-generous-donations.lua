-- Generous Donations (Core campaign, grey side mission): a scored mission with no winner. Its grid
-- (maps/generous-donations.lua) and mission (missions/generous-donations.lua), checked against each other, set up in
-- the tactics engine and played through every event and every way it ends, with the rewards it scales.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local G, grid = K.load('generous-donations')
local TERMINALS = {'terminal-pool', 'terminal-west', 'terminal-middle'}

do -- the grid: three terminals indoors, behind two doors; the Command Room is tile 23A, as the guide labels it
  local map = K.checkGrid(grid)
  yes(grid.areas and grid.areas['command-room'], 'the Command Room')
  local rooms = {}
  for _,id in ipairs(TERMINALS) do
    local x, y = K.point(grid, id)
    rooms[#rooms+1] = IAMap.areaOf(map, x, y)
  end
  eq(list(rooms), 'pool-room command-room middle-room', 'one terminal in each indoor room')
  local ex, ey = K.point(grid, 'entrance')
  for _,id in ipairs(TERMINALS) do
    local x, y = K.point(grid, id)
    no(IAMap.reachable(map, ex, ey)[x..','..y], id..' is behind a door')
    yes(IAMap.reachable(map, ex, ey, {open={['pool-door']=true}})[x..','..y], 'the pool door reaches '..id)
    yes(IAMap.reachable(map, ex, ey, {open={['closet-door']=true}})[x..','..y], 'and so does the closet door')
  end
end

do -- the mission against its grid
  eq(M.validate(G, T.UNITS), nil, 'a valid mission')
  eq(M.validate(G, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(G, grid)
  yes(G.scored, 'scored: no winner')
  for _,e in ipairs(G.endings) do eq(e.winner, 'none') end
  local s = G.setup
  eq(list(s.initial), 'eweb probeDroid trandoshan'); eq(list(s.reserved), 'atst ewebElite royalGuard stormtrooper'); eq(s.open, 4)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(G.counters.claimed.start, 0); eq(G.counters.claimed.max, 12, 'never more than the twelve in the supply'); eq(G.counters.disabled, 0); eq(G.supply, 12, 'twelve tokens set aside')
  local broken = K.copy(G); broken.scored = nil
  yes(M.validate(broken, T.UNITS), 'only a scored mission may end with no winner')
end

do -- the rules
  local doors = M.rule(G, 'attack-doors'); eq(doors.by, 'any'); eq(doors.health, 5); eq(list(doors.defence), 'black')
  local upload = M.rule(G, 'upload-virus'); eq(upload.by, 'rebel'); eq(list(upload.test.attributes), 'tech')
  local disable = M.rule(G, 'disable-terminal'); eq(disable.by, 'imperial'); eq(disable.active, false, 'only once the virus is in')
  eq(M.rule(G, 'door-no-block').active, false); eq(M.rule(G, 'door-no-block').side, 'rebel')
end

do -- the tactics engine sets it up; the AT-ST can come in at the yellow point
  local s, skipped = K.tactics(G, grid)
  eq(list(skipped), '', 'every group is in the roster now')
  yes(T.deploy(s, {id='atst', unit='atst', point='yellow'}), 'the AT-ST deploys at the yellow point')
  eq(T.check(s), nil)
end

local function amountOf(ms, effects, kind, field)
  for _,e in ipairs(effects) do if e.kind==kind and type(e[field])=='table' then return M.amount(ms, e[field]) end end
end

do -- Clear the Area: the first door to open switches the points and brings two reserves to the Command Room
  local ms = M.new(G)
  local out = M.notify(ms, {on='doorOpened', door='closet-door', round=1})
  eq(K.fired(out), 'clear-the-area')
  yes(ms.points.red, 'the red point opens'); no(ms.points['green-west']); no(ms.points['green-south'], 'the green points close')
  local groups = {}
  for _,e in ipairs(out.events[1].effects) do if e.kind=='deploy' then groups[#groups+1] = e.group..'@'..e.to.area end end
  eq(list(groups), 'ewebElite@command-room royalGuard@command-room')
  eq(K.fired(M.notify(ms, {on='doorOpened', door='pool-door', round=2})), '', 'once only')
end

do -- The Virus: a Rebel figure passing the Tech test at a terminal; then claims each round and Imperial sabotage
  local ms = M.new(G)
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-west', side='rebel', result='fail', round=1})), '', 'a failed test uploads nothing')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-west', side='imperial', round=1})), '', 'no sabotage before the virus')
  eq(K.fired(M.notify(ms, {on='endOfRound', round=1})), '', 'no claims before the virus')
  local out = M.notify(ms, {on='interacted', target='terminal-west', side='rebel', result='pass', round=2})
  eq(K.fired(out), 'the-virus')
  yes(ms.flags.virus); yes(ms.rules['door-no-block']); yes(ms.rules['disable-terminal'])
  local fx = out.events[1].effects
  local deploys, threat, closed = {}, nil, nil
  for _,e in ipairs(fx) do
    if e.kind=='deploy' then deploys[#deploys+1] = e.group..'@'..e.to.point end
    if e.kind=='threat' then threat = M.amount(ms, e.amount) end
    if e.kind=='closeAllDoors' then closed = e end
  end
  eq(list(deploys), 'atst@yellow stormtrooper@yellow'); eq(threat, 2, 'threat rises by the threat level')
  yes(closed and closed.restore, 'every door shuts again, even a destroyed one')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(K.fired(out), 'claim'); eq(ms.counters.claimed, 3, 'one token for each terminal on the map')
  eq(amountOf(ms, out.events[1].effects, 'threat', 'amount'), 2, 'then threat rises by the threat level')
  out = M.notify(ms, {on='interacted', target='terminal-pool', side='imperial', round=3})
  eq(K.fired(out), 'disable-terminal-pool'); eq(ms.counters.disabled, 1); yes(ms.tokens['terminal-pool'].removed)
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-pool', side='imperial', round=3})), '', 'a terminal is disabled once')
  M.notify(ms, {on='endOfRound', round=3}); eq(ms.counters.claimed, 5, 'two terminals left, two tokens')
end

local function reward(ms, out)
  local credits, influence = 0, 0
  for _,e in ipairs(out.ending.rewards) do
    if e.kind=='credits' then credits = credits+M.amount(ms, e.perHero) end
    if e.kind=='influence' then influence = influence+M.amount(ms, e.amount) end
  end
  return credits, influence
end

do -- twelve tokens claimed: the end, with 100 credits a hero for every three claimed and nothing left to the Empire
  local ms, out = K.play(G, {{on='interacted', target='terminal-pool', side='rebel', result='pass', round=1},
    {on='endOfRound', round=1}, {on='endOfRound', round=2}, {on='endOfRound', round=3}})
  eq(out.ending, nil, 'nine claimed')
  out = M.notify(ms, {on='endOfRound', round=4})
  eq(out.ending.id, 'over'); eq(out.ending.winner, 'none'); eq(ms.counters.claimed, 12)
  local credits, influence = reward(ms, out)
  eq(credits, 100+400, '100 a hero, and 100 more for each three claimed'); eq(influence, 1, '1, and none for unclaimed tokens')
end

do -- claims stop at twelve
  local ms, out = K.play(G, {{on='interacted', target='terminal-pool', side='rebel', result='pass', round=1},
    {on='endOfRound', round=1}, {on='interacted', target='terminal-middle', side='imperial', round=2}})
  for r=2,5 do out = M.notify(ms, {on='endOfRound', round=r}) end
  eq(ms.counters.claimed, 11); eq(out.ending, nil)
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(ms.counters.claimed, 12, 'the supply holds twelve'); eq(out.ending.id, 'over')
  local credits, influence = reward(ms, out)
  eq(credits, 500); eq(influence, 1)
end

do -- every terminal disabled ends it at once; the Empire gains 1 influence for every three tokens left unclaimed
  local ms, out = K.play(G, {{on='interacted', target='terminal-pool', side='rebel', result='pass', round=1},
    {on='endOfRound', round=1}, {on='interacted', target='terminal-pool', side='imperial', round=2},
    {on='interacted', target='terminal-west', side='imperial', round=2}})
  eq(out.ending, nil, 'one terminal left')
  out = M.notify(ms, {on='interacted', target='terminal-middle', side='imperial', round=2})
  eq(out.ending.id, 'over')
  local credits, influence = reward(ms, out)
  eq(credits, 100+100, 'three claimed'); eq(influence, 1+3, 'nine left unclaimed')
end

do -- the end of round 8, or every hero wounded
  local ms, out = K.play(G, {})
  for r=1,7 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil) end
  out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending.id, 'over')
  local credits, influence = reward(ms, out)
  eq(credits, 100, 'nothing claimed'); eq(influence, 1+4, 'all twelve left')
  ms, out = K.play(G, {{on='heroesWounded', round=3}}); eq(out.ending.id, 'over', 'every hero wounded')
end

print('Imperial Assault Generous Donations tests passed')
