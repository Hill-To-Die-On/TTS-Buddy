-- Imperial Assault story missions, group d: the Core campaign's two finales, Last Stand and Desperate Hour, each
-- against its grid (maps/last-stand.lua, maps/desperate-hour.lua), set up in the tactics engine, and driven through
-- every event and ending by the mission tracker (missions/mission.lua).
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/last-stand.lua')
dofile('tts/imperial-assault/maps/desperate-hour.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/last-stand.lua')
dofile('tts/imperial-assault/missions/desperate-hour.lua')
local M, T, G = IAMission, IATactics, IAMap
local LS, DH = IAMissions['last-stand'], IAMissions['desperate-hour']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function find(xs, kind, field, value)
  for _,x in ipairs(xs or {}) do if x.kind==kind and (field==nil or x[field]==value) then return x end end
end
local function xy(at) local x, y = at:match('(%d+),(%d+)'); return {tonumber(x), tonumber(y)} end

-- Sets a mission's initial groups up in the tactics engine with one hero at the entrance, each with its own unit.
local function setUp(m, grid, entrance)
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at=entrance}}}}
  for _,g in ipairs(m.setup.initial) do
    assert(T.UNITS[g], g..' is a unit of the roster')
    local figs = {}
    for i,at in ipairs(m.setup.positions[g]) do figs[i] = {id=g..'-'..i, at=xy(at)} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  return T.new{map=grid, threat=m.setup.threat, threatLevel=m.setup.threatLevel, groups=groups, allow=M.rule(m, 'doors-locked').allow}
end

local ok, err = xpcall(function() -- any failure below exits non-zero

-- The grids ------------------------------------------------------------------------------------------------------
do
  for _,id in ipairs({'last-stand', 'desperate-hour'}) do
    eq(#G.validate(G.maps[id]), 0, id..' is a sound grid')
    local g = G.load(G.maps[id])
    eq(g.w, 17, id..' width'); eq(g.h, 19, id..' height')
    -- the same tiles, laid out the same way: terrain and walls agree
    eq(G.square(g, 4, 2), 'blocking', id..': the hatch'); eq(G.square(g, 7, 10), 'difficult', id..': the scrap')
    eq(G.square(g, 13, 13), 'impassable', id..': the pit'); eq(G.square(g, 5, 5), nil, id..': a gap in the desert')
    eq(G.edge(g, 2, 4, 2, 5), 'wall'); eq(G.edge(g, 3, 4, 3, 5), nil, id..': the puzzle join is open')
    eq(G.edge(g, 1, 7, 2, 7), 'impassable', id..': the Canyon ridge')
    eq(G.edge(g, 11, 14, 12, 14), 'wall'); eq(G.edge(g, 12, 15, 12, 16), 'wall')
    eq(G.edge(g, 9, 10, 10, 10), id=='last-stand' and 'door:first-door' or 'door:warehouse-west', id..': the door from the desert')
  end
  local ls = G.load(G.maps['last-stand'])
  eq(G.edge(ls, 11, 12, 12, 12), nil, 'Last Stand: the Reception Chamber opens onto the hall')
  eq(G.edge(ls, 14, 15, 14, 16), nil, 'Last Stand: the hall opens onto the Medical Center')
  eq(G.edge(ls, 9, 14, 9, 15), 'door:reception-door'); eq(G.edge(ls, 11, 17, 12, 17), 'door:medical-door')
  eq(G.edge(ls, 15, 9, 15, 10), 'door:second-door')
  local shut = G.reachable(ls, 8, 4)
  no(shut['10,10'], 'Last Stand: the base is behind the first door'); yes(shut['1,10'] and shut['9,11'], 'the desert is open')
  local dh = G.load(G.maps['desperate-hour'])
  eq(G.edge(dh, 11, 12, 12, 12), 'door:hangar-west'); eq(G.edge(dh, 14, 15, 14, 16), 'door:hangar-south')
  eq(G.edge(dh, 13, 6, 14, 6), 'door:warehouse-inner'); eq(G.edge(dh, 9, 14, 9, 15), nil, 'Desperate Hour: no door there')
  eq(G.edge(dh, 14, 9, 14, 10), nil, 'Desperate Hour: the room above opens onto the Hangar')
  shut = G.reachable(dh, 9, 17)
  yes(shut['10,13'] and shut['16,19'], 'Desperate Hour: the heroes start with the rooms west and south of the Hangar')
  no(shut['14,12'], 'the Hangar is behind its doors'); no(shut['2,9'], 'and the desert behind the Warehouse')
  eq(#G.maps['desperate-hour'].areas.clearing, 14); eq(G.areaOf(dh, 6, 5), 'clearing'); eq(G.areaOf(dh, 1, 10), 'canyon')
  eq(G.areaOf(dh, 17, 15), 'hangar'); eq(G.areaOf(ls, 10, 16), 'command-center'); eq(G.areaOf(ls, 16, 18), 'medical-center')
end

-- Last Stand -------------------------------------------------------------------------------------------------------
do -- the mission against its grid, and its setup
  local grid = G.maps['last-stand']
  eq(M.validate(LS, T.UNITS, grid), nil, 'Last Stand agrees with its grid')
  local s = LS.setup
  eq(list(s.initial), 'ewebElite royalGuard stormtrooper'); eq(s.open, 2)
  eq(list(s.reserved), 'vader officer probeDroid probeDroid royalGuardElite stormtrooper')
  yes(T.UNITS.vader, 'Vader is in the roster'); yes(T.UNITS.royalGuardElite, 'and the Elite Royal Guard')
  eq(#M.squaresFor(LS, {area='warehouse'}, grid), 14, 'the Warehouse')
  eq(#M.squaresFor(LS, {area='reception-chamber'}, grid), 9); eq(#M.squaresFor(LS, {area='medical-center'}, grid), 22)
  eq(list(M.squaresFor(LS, {point='red'}, grid)), '10,16', 'Vader\'s point')
  local r = M.rule(LS, 'attack-doors'); eq(r.health, 5); eq(list(r.defence), 'black'); eq(r.by, 'rebel')
  eq(M.rule(LS, 'open-doors').test.attributes[1], 'tech')
  eq(M.rule(LS, 'vader-health').mods.health, 8); eq(M.rule(LS, 'vader-block').cost, 2)
  eq(M.rule(LS, 'vader-acts-after-heroes').after, 'hero')
  for _,id in ipairs({'vader-health', 'vader-acts-after-heroes', 'vader-immune', 'vader-block'}) do eq(M.rule(LS, id).active, false, id..' starts off') end
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(LS.story[k] and #LS.story[k]<220, 'a short '..k) end
  eq(#LS.rewards, 0, 'the finale prints no rewards')
end

do -- the tactics engine sets it up, and the reserves come in, Vader at the red point
  local s = setUp(LS, G.maps['last-stand'], {8, 4})
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['first-door'], false, 'the doors are locked')
  yes(T.deploy(s, {id='probe-1', unit='probeDroid', at={11, 6}, ready=true}), 'Welcoming Party: a Probe Droid in the Warehouse')
  yes(T.deploy(s, {id='officer', unit='officer', at={12, 16}, ready=true}), 'Defenses Breached: the Officer in the Medical Center')
  yes(T.deploy(s, {id='troopers', unit='stormtrooper', at={9, 12}, ready=true}), 'the Stormtroopers in the Reception Chamber')
  yes(T.deploy(s, {id='guards', unit='royalGuardElite', at={11, 6}, ready=true}), 'Welcoming Party: the Elite Royal Guards in the Warehouse')
  yes(T.deploy(s, {id='vader', unit='vader', point='red', ready=true}), 'End of the Line: Vader at the red point')
  eq(T.check(s), nil)
  for _,id in ipairs({'troopers-1', 'troopers-2', 'troopers-3'}) do
    eq(G.areaOf(G.load(G.maps['last-stand']), s.figures[id].x, s.figures[id].y), 'reception-chamber', id..' in the room')
  end
end

do -- the door chain, in order, to Vader's defeat
  local ms = M.new(LS)
  eq(ms.points['green-1'], true); eq(ms.points['blue-1'], false); eq(ms.points.red, false)
  local out = M.notify(ms, {on='endOfRound', round=1}); eq(#out.events, 0)
  out = M.notify(ms, {on='doorOpened', door='second-door', round=2}); eq(#out.events, 0, 'the second door means nothing before the first')
  out = M.notify(ms, {on='doorOpened', door='first-door', round=2})
  eq(ids(out.events), 'welcoming-party')
  local fx = out.events[1].effects
  eq(find(fx, 'deploy', 'group', 'royalGuardElite').to.area, 'warehouse'); eq(find(fx, 'deploy', 'group', 'probeDroid').to.area, 'warehouse')
  yes(ms.points['blue-1'] and ms.points['blue-2'], 'blue points active'); no(ms.points['green-1'] or ms.points['green-2'], 'green points closed')
  out = M.notify(ms, {on='doorOpened', door='medical-door', round=3}); eq(#out.events, 0, 'the Command Center means nothing yet')
  out = M.notify(ms, {on='destroyed', object='second-door', kind='door', round=4})
  eq(ids(out.events), 'defenses-breached', 'destroying the second door counts as opening it')
  fx = out.events[1].effects
  eq(kinds(fx), 'deploy deploy deploy activatePoint activatePoint deactivatePoint deactivatePoint')
  eq(fx[1].group, 'officer'); eq(fx[1].to.area, 'medical-center'); eq(fx[2].group, 'probeDroid'); eq(fx[2].to.area, 'medical-center')
  eq(fx[3].group, 'stormtrooper'); eq(fx[3].to.area, 'reception-chamber')
  yes(ms.points['yellow-1'] and ms.points['yellow-2']); no(ms.points['blue-1'] or ms.points['blue-2'])
  out = M.notify(ms, {on='doorOpened', door='reception-door', round=5})
  eq(ids(out.events), 'end-of-the-line')
  fx = out.events[1].effects
  eq(fx[1].group, 'vader'); eq(fx[1].to.point, 'red')
  eq(fx[#fx].kind, 'revealEnding'); eq(fx[#fx].ending, 'vader-defeated', 'the mission now ends when he falls')
  eq(ms.doors['first-door'].open, false); eq(ms.doors['second-door'].open, false, 'the first and second doors shut again')
  eq(ms.doors['first-door'].locked, 'all')
  yes(ms.rules['vader-health'] and ms.rules['vader-acts-after-heroes'] and ms.rules['vader-immune'] and ms.rules['vader-block'], 'Vader\'s rules apply')
  out = M.notify(ms, {on='doorOpened', door='medical-door', round=6}); eq(#out.events, 0, 'End of the Line happens once')
  eq(M.notify(ms, {on='defeated', unit='royalGuardElite', round=7}).ending, nil)
  out = M.notify(ms, {on='defeated', unit='vader', group='vader', round=7})
  eq(out.ending.id, 'vader-defeated'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'winCampaign'); eq(out.ending.effects[1].side, 'rebel'); eq(#out.ending.rewards, 0)
end

do -- the medical door also leads to the Command Center
  local ms = M.new(LS)
  M.notify(ms, {on='destroyed', object='first-door', round=1})
  M.notify(ms, {on='doorOpened', door='second-door', round=2})
  eq(ids(M.notify(ms, {on='destroyed', object='medical-door', round=3}).events), 'end-of-the-line')
end

do -- the Empire wins at the end of round 12, or when every hero is wounded
  local ms = M.new(LS)
  for r=1,11 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  local out = M.notify(ms, {on='endOfRound', round=12})
  eq(out.ending.id, 'outlasted'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].kind, 'winCampaign'); eq(out.ending.effects[1].side, 'imperial')
  ms = M.new(LS)
  eq(M.notify(ms, {on='heroesWounded', round=4}).ending.winner, 'imperial')
end

-- Desperate Hour ---------------------------------------------------------------------------------------------------
do -- the mission against its grid, and its setup
  local grid = G.maps['desperate-hour']
  eq(M.validate(DH, T.UNITS, grid), nil, 'Desperate Hour agrees with its grid')
  local s = DH.setup
  eq(list(s.initial), 'royalGuard stormtrooperElite'); eq(s.open, 4)
  eq(list(s.reserved), 'atst ewebElite weiss officerElite royalGuardElite stormtrooper trandoshanElite')
  eq(list(M.squaresFor(DH, {point='yellow'}, grid)), '17,12')
  eq(#M.squaresFor(DH, {area='canyon'}, grid), 22, 'the Canyon')
  eq(list(M.squaresFor(DH, {points={'red-1', 'red-2'}}, grid)), '1,8 8,4')
  local r = M.rule(DH, 'attack-hangar-doors'); eq(r.health, 6); eq(#r.defence, 0, 'no defence dice'); eq(list(r.target), 'hangar-west hangar-south')
  r = M.rule(DH, 'attack-doors'); eq(r.health, 10); eq(list(r.defence), 'black black'); eq(r.by, 'any'); eq(r.active, false)
  eq(M.rule(DH, 'weiss-health').mods.health, 10); eq(M.rule(DH, 'weiss-acts-after-imperials').after, 'imperial-group')
  yes(M.rule(DH, 'massive-indoors'), 'Massive figures may go indoors')
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(DH.story[k] and #DH.story[k]<220, 'a short '..k) end
  eq(#DH.rewards, 0, 'the finale prints no rewards')
  -- validate refuses a second Weiss deploy without again
  local function copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = copy(v) end return o end
  local broken = copy(DH); broken.events[3].effects[1].again = nil
  yes(M.validate(broken, T.UNITS, grid), 'Weiss is reserved once, so his return is a second deploy')
end

do -- the tactics engine sets it up, and the reserves come in, Weiss and the elite Trandoshans included
  local s = setUp(DH, G.maps['desperate-hour'], {9, 17})
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['hangar-south'], false)
  local atst = T.deploy(s, {id='atst', unit='atst', point='yellow', ready=true})
  yes(atst, 'Respite: the AT-ST at the yellow point')
  local f = s.figures['atst-1']; eq(f.w, 2); yes(f.x>=16 and f.y>=11 and f.y<=13, 'beside the yellow point, inside the Hangar')
  yes(T.deploy(s, {id='officer', unit='officerElite', point='green-1', ready=true}), 'an officer at a green point')
  yes(T.deploy(s, {id='eweb', unit='ewebElite', point='red-1', ready=true}), 'The Bitter End: the E-Web at a red point')
  eq(s.figures['eweb-1'].x, 1); eq(s.figures['eweb-1'].y, 8)
  yes(T.deploy(s, {id='hunters', unit='trandoshanElite', point='red-2', ready=true}), 'The Bitter End: the elite Trandoshans at a red point')
  yes(T.deploy(s, {id='guards', unit='royalGuardElite', point='green-2', ready=true}), 'Respite: the Elite Royal Guards')
  eq(T.check(s), nil)
end

do -- Weiss's two defeats, and the Clearing between them
  local ms = M.new(DH)
  eq(ms.points.yellow, false); eq(ms.points['red-1'], false); yes(ms.points['green-2'])
  local out = M.notify(ms, {on='entered', area='clearing', side='rebel', round=1}); eq(#out.events, 0, 'the Clearing means nothing yet')
  out = M.notify(ms, {on='doorOpened', door='warehouse-inner', round=2}); eq(#out.events, 0, 'not a door to the Hangar')
  out = M.notify(ms, {on='destroyed', object='hangar-south', kind='door', round=2})
  eq(ids(out.events), 'not-so-fast'); eq(out.events[1].effects[1].group, 'weiss'); eq(out.events[1].effects[1].to.point, 'yellow')
  eq(M.notify(ms, {on='doorOpened', door='hangar-west', round=3}).events[1], nil, 'Not So Fast happens once')
  out = M.notify(ms, {on='defeated', unit='weiss', group='weiss', round=3})
  eq(ids(out.events), 'respite'); eq(out.ending, nil, 'the first defeat does not end it')
  local fx = out.events[1].effects
  eq(fx[1].group, 'atst'); eq(fx[1].to.point, 'yellow')
  eq(fx[2].kind, 'openAllDoors')
  for _,id in ipairs({'warehouse-west', 'warehouse-inner', 'hangar-west', 'hangar-south'}) do eq(ms.doors[id].open, true, id..' open') end
  eq(list({fx[3].group, fx[4].group, fx[5].group}), 'officerElite stormtrooper royalGuardElite')
  eq(list(fx[3].to.points), 'green-1 green-2')
  local swap = find(fx, 'switchSide'); eq(swap.group, 'atst'); eq(swap.to, 'rebel'); eq(swap.controller, 'heroes')
  yes(ms.rules['atst-ally'] and ms.rules['atst-arsenal'] and ms.rules['atst-acts-after-heroes'], 'the AT-ST\'s rules apply')
  out = M.notify(ms, {on='entered', area='clearing', side='imperial', round=4}); eq(#out.events, 0, 'an Imperial figure does not count')
  out = M.notify(ms, {on='entered', area='canyon', side='rebel', round=4}); eq(#out.events, 0, 'nor does another area')
  out = M.notify(ms, {on='entered', area='clearing', side='rebel', figure='atst-1', round=5})
  eq(ids(out.events), 'bitter-end', 'the AT-ST is a Rebel figure now')
  fx = out.events[1].effects
  eq(fx[1].group, 'weiss'); yes(fx[1].again); eq(fx[1].to.area, 'canyon')
  eq(fx[2].group, 'ewebElite'); eq(list(fx[2].to.points), 'red-1 red-2'); eq(fx[3].group, 'trandoshanElite')
  for _,id in ipairs({'warehouse-west', 'warehouse-inner', 'hangar-west', 'hangar-south'}) do
    eq(ms.doors[id].open, false, id..' shut'); eq(ms.doors[id].locked, 'all', id..' locked')
  end
  no(ms.rules['attack-hangar-doors'], 'the old door numbers are gone'); yes(ms.rules['attack-doors'], 'any figure may attack a door')
  yes(ms.rules['weiss-health'] and ms.rules['weiss-acts-after-imperials'])
  yes(ms.points['red-1'] and ms.points['red-2'], 'the red points are active')
  eq(M.notify(ms, {on='entered', area='clearing', side='rebel', round=6}).events[1], nil, 'The Bitter End happens once')
  out = M.notify(ms, {on='defeated', unit='weiss', group='weiss', round=7})
  eq(out.ending.id, 'weiss-defeated-twice'); eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].side, 'rebel')
  eq(kinds(out.ending.effects), 'winCampaign'); eq(#out.ending.rewards, 0)
end

do -- the Empire wins at the end of round 8, or when every hero is wounded
  local ms = M.new(DH)
  for r=1,7 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  local out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending.id, 'outlasted'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].side, 'imperial')
  ms = M.new(DH)
  M.notify(ms, {on='doorOpened', door='hangar-west', round=2})
  M.notify(ms, {on='defeated', unit='weiss', round=3})
  eq(M.notify(ms, {on='heroesWounded', round=5}).ending.winner, 'imperial', 'every hero wounded, even after Respite')
end

end, function(e) return debug and debug.traceback and debug.traceback(e, 2) or e end)
if not ok then io.stderr:write(tostring(err)..'\n'); os.exit(1) end
print('Imperial Assault story d tests passed')
