-- Imperial Assault: The Spice Job (Core Campaign Guide page 14), a green side mission. Its grid (maps/the-spice-job.lua)
-- and its mission entry in Buddy's format (missions/the-spice-job.lua): the checker, the starting position in the
-- tactics engine, and the tracker driven through every event and ending.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/the-spice-job.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/the-spice-job.lua')
local M, T = IAMission, IATactics
local S = IAMissions['the-spice-job']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function xy(at) local x, y = at:match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end

do -- the grid is sound and loaded
  local def = IAMap.maps['the-spice-job']
  yes(def, 'the grid is registered')
  eq(#IAMap.validate(def), 0, 'the grid has no problems: '..tostring(IAMap.validate(def)[1]))
  eq(def.trust, 'drafted'); yes(def.source:find('page 14'), 'says where it was read')
  eq(list(def.tiles), '19B 20B 23B 24B 28B 36B', 'the tiles the guide lists')
  eq(def.table, nil); yes(def.alignment, 'says why it is not lined up with the table')
  local m = IAMap.load(def)
  eq(m.w, 13); eq(m.h, 11)
  eq(IAMap.square(m, 12, 5), 'blocking'); eq(IAMap.square(m, 13, 6), 'blocking'); eq(IAMap.square(m, 7, 9), 'blocking')
  eq(IAMap.square(m, 4, 3), 'difficult', 'the grating in the west of the cantina'); eq(IAMap.square(m, 6, 7), 'difficult')
  eq(IAMap.edge(m, 1, 6, 1, 7), 'door:spice-north'); eq(IAMap.edge(m, 4, 10, 5, 10), 'door:spice-east')
  eq(IAMap.edge(m, 3, 4, 4, 4), nil, 'the west room opens into the cantina')
  eq(IAMap.edge(m, 3, 6, 4, 6), 'wall')
  eq(IAMap.areaOf(m, 2, 9), 'spice-room'); eq(IAMap.areaOf(m, 5, 9), nil)
  -- with the doors shut, the Spice Room cannot be reached from the entrance
  local reach = IAMap.reachable(m, 11, 1)
  no(reach['2,9'], 'the Spice Room is behind locked doors'); yes(reach['2,5'], 'the west room is open'); yes(reach['6,10'], 'so is the south room')
  local barrels = 0
  for _,p in ipairs(IAMap.pointsOf(m, 'token')) do if p.id:match('^spice') then barrels = barrels+1 end end
  eq(barrels, 6, 'six spice barrels on the map')
  eq(#IAMap.pointsOf(m, 'crate'), 4); eq(#IAMap.pointsOf(m, 'terminal'), 0)
end

do -- the mission is valid, also against its grid
  local grid = IAMap.maps['the-spice-job']
  eq(M.validate(S, T.UNITS), nil, 'a valid mission')
  eq(M.validate(S, T.UNITS, grid), nil, 'agrees with its grid')
  eq(S.kind, 'side mission'); eq(S.deck, 'green'); eq(S.map.grid, 'the-spice-job')
  local s = S.setup
  eq(list(s.initial), 'nexuElite probeDroid trandoshanElite'); eq(list(s.reserved), 'eweb'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2, 'twice the threat level at setup'); yes(s.optionalDeployment, 'and an optional deployment')
  eq(#s.positions.trandoshanElite, 2); eq(list(s.positions.probeDroid), '7,5'); eq(list(s.positions.nexuElite), '8,3')
  local chewie
  for _,f in ipairs(S.figures) do if f.id=='chewbacca' then chewie = f end end
  yes(chewie, 'Chewbacca is a mission figure'); eq(chewie.unit, 'chewbacca'); eq(chewie.side, 'rebel'); eq(chewie.at, '10,1')
  yes(T.UNITS.chewbacca, 'Chewbacca is in the roster'); yes(chewie.start, 'on the map from the start')
  eq(list(S.setup.deal[1].under), 'trandoshanElite trandoshanElite probeDroid', 'the hidden tokens go under three figures')
  eq(M.rule(S, 'chewbacca-ally').kind, 'ally'); eq(M.rule(S, 'chewbacca-ally').cost, 0, 'at no threat cost')
  local held = M.rule(S, 'hidden-tokens'); eq(held.kind, 'carry'); eq(list(held.tokens), 'keycard decoy-1 decoy-2'); yes(held.dropOnDefeat)
  local claim = M.rule(S, 'claim-spice'); eq(claim.kind, 'interact'); eq(claim.target, 'spice'); eq(list(claim.test.attributes), 'strength')
  local locked = M.rule(S, 'doors-locked'); eq(locked.kind, 'locked'); eq(locked.allow['spice-north'].carrier, 'keycard'); eq(locked.allow['spice-east'].carrier, 'keycard'); eq(locked.except.carrier, 'keycard')
  local tokens = {}
  for _,t in ipairs(S.tokens) do tokens[t.id] = t end
  eq(tokens.keycard.colour, 'yellow'); yes(tokens.keycard.facedown); eq(tokens['decoy-1'].colour, 'red'); eq(tokens['decoy-2'].colour, 'red')
  eq(tokens.keycard.at, nil, 'the hidden tokens start under figures, not on the map')
  local spice = 0
  for _,t in ipairs(S.tokens) do if t.kind=='spice' then spice = spice+1; eq(t.side, 'imperial'); yes(t.at) end end
  eq(spice, 6)
  eq(kinds(S.rewards), 'xp credits influence'); eq(S.rewards[2].perHero, 100); eq(S.rewards[3].amount, 1)
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(S.story[k] and #S.story[k]<260, 'a short '..k) end
  eq(#M.squaresFor(S, {point='yellow'}, grid), 1)
end

do -- the starting position on the grid in the tactics engine
  local grid = IAMap.maps['the-spice-job']
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={11,1}}}}}
  -- Units the tactics session has not added yet stand in as their nearest relative so their squares are checked.
  local standIn = {nexuElite='nexu', trandoshanElite='stormtrooper'}
  for _,g in ipairs(S.setup.initial) do
    local figs = {}
    for i,at in ipairs(S.setup.positions[g]) do local x, y = xy(at); figs[i] = {id=g..'-'..i, at={x, y}} end
    groups[#groups+1] = {id=g, side='imperial', unit=T.UNITS[g] and g or standIn[g], figures=figs}
  end
  local cx, cy = xy(S.figures[1].at)
  groups[#groups+1] = {id='chewbacca', side='rebel', unit='gaarkhan', figures={{id='chewbacca', at={cx, cy}}}}
  local s = T.new{map=grid, threat=0, threatLevel=S.setup.threatLevel, groups=groups, allow=M.rule(S, 'doors-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='yellow', ready=true}), 'The Back Room: the E-Web at the yellow point')
  eq(s.figures['eweb-1'].x, 1); eq(s.figures['eweb-1'].y, 9)
end

do -- the hidden keycard: Defend the Spice, with the Imperial player's choice
  local ms = M.new(S)
  no(ms.points.yellow, 'the yellow point starts inactive')
  local out = M.notify(ms, {on='tokenDropped', token='decoy-1', round=1}); eq(#out.events, 0)
  out = M.notify(ms, {on='tokenTaken', token='decoy-1', side='rebel', round=1}); eq(#out.events, 0, 'a decoy does nothing')
  out = M.notify(ms, {on='tokenTaken', token='keycard', side='rebel', round=2})
  eq(ids(out.events), 'defend-the-spice'); yes(ms.tokens.keycard.revealed, 'the keycard is shown')
  eq(#out.choices, 1); eq(out.choices[1].by, 'imperial'); eq(ids(out.choices[1].options), 'threat attack')
  local got = M.choose(ms, out.choices[1].ref, 'threat')
  eq(kinds(got.effects), 'threat'); eq(M.amount(ms, got.effects[1].amount), 2, 'threat up by the threat level')
  out = M.notify(ms, {on='tokenTaken', token='keycard', side='rebel', round=3}); eq(#out.events, 0, 'only the first time')
  ms = M.new(S)
  out = M.notify(ms, {on='tokenTaken', token='keycard', side='rebel', round=2})
  got = M.choose(ms, out.choices[1].ref, 'attack'); eq(kinds(got.effects), 'interrupt'); eq(list(got.effects[1].actions), 'attack')
end

do -- The Back Room: either door, once; the E-Web deploys at the yellow point, which stays inactive (FAQ)
  for _,door in ipairs({'spice-north', 'spice-east'}) do
    local ms = M.new(S)
    local out = M.notify(ms, {on='doorOpened', door=door, by='fenn', round=2})
    eq(ids(out.events), 'the-back-room', door..' opens the back room')
    local fx = out.events[1].effects
    eq(fx[1].kind, 'deploy'); eq(fx[1].group, 'eweb'); eq(fx[1].to.point, 'yellow')
    no(ms.points.yellow, 'deploying there does not make the point active')
    eq(ids(out.choices[1].options), 'threat attack')
    local got = M.choose(ms, out.choices[1].ref, 'attack'); eq(kinds(got.effects), 'interrupt')
    out = M.notify(ms, {on='doorOpened', door=(door=='spice-north' and 'spice-east' or 'spice-north'), round=3})
    eq(#out.events, 0, 'the other door does not bring it again')
  end
end

do -- the Rebels win by claiming all six barrels
  local ms = M.new(S)
  local barrels = {}
  for _,t in ipairs(S.tokens) do if t.kind=='spice' then barrels[#barrels+1] = t end end
  for i=1,5 do eq(M.notify(ms, {on='tokenTaken', token=barrels[i].id, kind='spice', colour=barrels[i].colour, side='rebel', round=i}).ending, nil, i..' claimed') end
  local out = M.notify(ms, {on='tokenTaken', token=barrels[6].id, kind='spice', colour=barrels[6].colour, side='rebel', round=5})
  eq(out.ending.id, 'spice-claimed'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'ally'); eq(out.ending.effects[1].ally, 'chewbacca', 'the heroes gain Chewbacca as an ally')
  eq(kinds(out.ending.rewards), 'xp credits influence', 'and the additional rewards')
end

do -- the Empire wins at the end of round 5
  local ms = M.new(S)
  for r=1,4 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  local out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial')
  eq(kinds(out.ending.effects), 'influence'); eq(out.ending.effects[1].amount, 2)
end

do -- the Empire wins only when every hero is wounded and Chewbacca is defeated, in either order
  local ms = M.new(S)
  local out = M.notify(ms, {on='heroesWounded', round=2})
  eq(ids(out.events), 'heroes-down'); eq(out.ending, nil, 'Chewbacca still stands')
  out = M.notify(ms, {on='defeated', named='chewbacca', side='rebel', round=3})
  eq(ids(out.events), 'chewbacca-down'); eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial')

  ms = M.new(S)
  out = M.notify(ms, {on='defeated', named='chewbacca', side='rebel', round=2}); eq(out.ending, nil, 'heroes still healthy')
  out = M.notify(ms, {on='heroesWounded', round=4}); eq(out.ending.id, 'held')

  ms = M.new(S)
  out = M.notify(ms, {on='defeated', named='probeDroid-1', group='probeDroid', side='imperial', round=2})
  eq(#out.events, 0, 'another defeat is not Chewbacca\'s'); eq(out.ending, nil)
end

print('The Spice Job mission tests passed')
