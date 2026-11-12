-- Imperial Assault: Homecoming, a green side mission of the Core campaign (Core Campaign Guide page 13). Its grid
-- (maps/homecoming.lua) and its mission (missions/homecoming.lua) in Buddy's formats, checked against the map checker,
-- the mission checker, the tactics engine and the event tracker.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/homecoming.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/homecoming.lua')
local M, T = IAMission, IATactics
local H = IAMissions.homecoming
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local DOORS = {'west-door', 'east-door', 'south-door'}

do -- the grid
  local def = IAMap.maps.homecoming
  yes(def, 'the grid registers itself in IAMap.maps')
  local problems = IAMap.validate(def)
  eq(#problems, 0, 'the grid is sound: '..tostring(problems[1]))
  local m = IAMap.load(def)
  eq(m.w, 13); eq(m.h, 14)
  eq(IAMap.square(m, 13, 3), 'floor', 'the entrance square')
  for _,at in ipairs({{6,6}, {7,6}, {6,7}, {7,7}}) do eq(IAMap.square(m, at[1], at[2]), 'blocking', 'the T-16 at '..at[1]..','..at[2]) end
  eq(IAMap.square(m, 2, 11), 'difficult', 'the scrap heap in the south-west')
  eq(IAMap.edge(m, 3, 7, 4, 7), 'door:west-door'); eq(IAMap.edge(m, 3, 8, 4, 8), 'door:west-door')
  eq(IAMap.edge(m, 9, 7, 10, 7), 'door:east-door'); eq(IAMap.edge(m, 9, 8, 10, 8), 'door:east-door')
  eq(IAMap.edge(m, 6, 10, 6, 11), 'door:south-door'); eq(IAMap.edge(m, 7, 10, 7, 11), 'door:south-door')
  eq(IAMap.edge(m, 8, 7, 9, 7), 'impassable', 'the ledge inside the east door')
  eq(IAMap.edge(m, 9, 8, 9, 9), nil, 'the steps beside the ledge are the way in')
  eq(IAMap.edge(m, 11, 3, 12, 3), 'impassable', 'the terrace by the entrance')
  eq(#IAMap.pointsOf(m, 'crate'), 4, 'four crates')
  eq(#IAMap.pointsOf(m, 'terminal'), 1, 'one terminal')
  eq(#IAMap.pointsOf(m, 'deployment'), 3, 'a red and two green points')
  eq(IAMap.areaOf(m, 4, 5), 'garage'); eq(IAMap.areaOf(m, 6, 6), 't16'); eq(IAMap.areaOf(m, 4, 13), nil)
  no(IAMap.reachable(m, 13, 3)['5,5'], 'the Garage cannot be reached while its doors are shut')
  yes(IAMap.reachable(m, 13, 3)['4,13'], 'the terminal can')
  yes(IAMap.reachable(m, 13, 3, {doorsOpen=true})['5,5'], 'and the Garage can once they open')
  eq(def.table, nil); yes(def.alignment, 'says why it is not lined up with the table')
end

do -- the mission against the format and the grid
  local grid = IAMap.maps.homecoming
  eq(M.validate(H, T.UNITS), nil, 'a valid mission')
  eq(M.validate(H, T.UNITS, grid), nil, 'it agrees with its grid')
  eq(H.map.grid, 'homecoming'); eq(H.trust, 'drafted'); yes(H.source:find('page 13'), 'says where it comes from')
  local s = H.setup
  eq(s.threatGain.threatLevel, 2, 'side missions: twice the threat level at setup'); eq(s.optionalDeployment, true)
  eq(list(s.initial), 'probeDroid stormtrooper trandoshan'); eq(list(s.reserved), 'vader stormtrooper'); eq(s.open, 3)
  eq(list(s.positions.probeDroid), '5,2'); eq(list(s.positions.trandoshan), '9,1 9,3'); eq(list(s.positions.stormtrooper), '1,10 3,10 1,12')
  local luke = H.figures[1]
  eq(luke.id, 'luke'); eq(luke.unit, 'luke'); eq(luke.side, 'rebel'); eq(luke.at, '10,4')
  eq(luke.mods.health.threatLevel, 2, 'Luke has twice the threat level in extra health')
  eq(M.rule(H, 'luke-ally').cost, 0, 'Luke costs no threat')
  local lock = M.rule(H, 'doors-locked'); eq(lock.kind, 'locked'); eq(lock.to, 'all'); eq(lock.doors, 'all')
  local term = M.rule(H, 'terminal'); eq(term.kind, 'interact'); eq(term.target, 'terminal-1'); eq(term.by, 'luke')
  local esc = M.rule(H, 't16-escape'); eq(esc.kind, 'escape'); eq(esc.via, 't16'); eq(esc.by, 'luke'); eq(esc.active, false)
  eq(esc['if'].figures.area, 'garage'); eq(esc['if'].atMost, 2, 'two or fewer Imperial figures in the Garage')
  eq(term.allow['terminal-1'], 'luke', 'only Luke may use the terminal')
  yes(M.rule(H, 'no-wounded-ending'), 'wounding every hero does not end this mission')
  eq(#M.squaresFor(H, {area='garage'}, grid), 31, 'the Garage, less the T-16 and the blocking machine')
  eq(list(M.squaresFor(H, {area='t16'}, grid)), '6,6 7,6 6,7 7,7', 'the T-16\'s four squares')
  eq(kinds(H.rewards), 'xp credits influence'); eq(H.rewards[2].perHero, 100); eq(H.rewards[3].amount, 1)
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(H.story[k] and #H.story[k]<220, 'a short '..k) end
end

do -- the tactics engine can set the mission up on its grid
  local groups = {{id='heroes', side='rebel', unit='diala', figures={{id='diala', at={13,3}}}}}
  for _,g in ipairs(H.setup.initial) do
    local u = T.UNITS[g]
    if u then -- the Trandoshan Hunters are still pending in the tactics units
      local figs = {}
      for i,at in ipairs(H.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
      groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
    end
  end
  local s = T.new{map=IAMap.maps.homecoming, mode='campaign', threat=H.setup.threat, threatLevel=H.setup.threatLevel,
    groups=groups, allow=M.rule(H, 'doors-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  for _,d in ipairs(DOORS) do eq(s.allow[d], false, d..' is locked') end
  yes(T.deploy(s, {id='reserve', unit='stormtrooper', point='red', ready=true}), 'the Dark Lord: troopers near the red point')
  eq(T.check(s), nil)
end

do -- the doors: only Luke opens them, at the terminal; then the Dark Lord arrives and the T-16 is ready
  local ms = M.new(H, {threatLevel=3})
  for _,d in ipairs(DOORS) do eq(ms.doors[d].open, false); eq(ms.doors[d].locked, 'all', d..' starts locked') end
  eq(ms.rules['t16-escape'], false, 'no escape before the doors open')
  eq(#M.notify(ms, {on='interacted', target='terminal-1', figure='diala', hero='diala', round=1}).events, 0, 'a hero cannot open them')
  local out = M.notify(ms, {on='interacted', target='terminal-1', figure='luke', side='rebel', round=2})
  eq(ids(out.events), 'open-doors the-dark-lord')
  eq(kinds(out.events[1].effects), 'openAllDoors')
  for _,d in ipairs(DOORS) do eq(ms.doors[d].open, true, d..' is open') end
  local fx = out.events[2].effects
  eq(kinds(fx), 'deploy deploy enableRule')
  eq(fx[1].group, 'vader'); eq(fx[1].to.point, 'red')
  eq(fx[2].group, 'stormtrooper'); eq(fx[2].to.area, 'garage')
  eq(fx[3].rule, 't16-escape'); eq(ms.rules['t16-escape'], true)
  eq(M.amount(ms, H.figures[1].mods.health), 6, 'Luke: twice the threat level in extra health')
  eq(#M.notify(ms, {on='doorOpened', door='south-door', round=2}).events, 0, 'the Dark Lord comes once')
  eq(#M.notify(ms, {on='interacted', target='terminal-1', figure='luke', round=3}).events, 0, 'the terminal works once')
  out = M.notify(ms, {on='escaped', named='luke', side='rebel', round=4})
  eq(out.ending.id, 'luke-escapes'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'ally'); eq(out.ending.effects[1].ally, 'luke', 'the heroes earn Luke as an ally')
  eq(kinds(out.ending.rewards), 'xp credits influence')

  ms = M.new(H) -- a door reported open by the table brings the Dark Lord too
  eq(ids(M.notify(ms, {on='doorOpened', door='east-door', round=2}).events), 'the-dark-lord')
end

do -- endings: Luke can only escape once the T-16 is ready; the Empire wins at the end of round 6 or if Luke falls
  local ms = M.new(H)
  eq(M.notify(ms, {on='escaped', named='luke', round=2}).ending, nil, 'no T-16 before the doors open')
  eq(M.notify(ms, {on='heroesWounded', round=2}).ending, nil, 'every hero wounded is not an ending here')
  for r=1,5 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r..' is not the last') end
  local out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.id, 'luke-lost'); eq(out.ending.winner, 'imperial')
  eq(kinds(out.ending.effects), 'influence'); eq(out.ending.effects[1].amount, 2)

  ms = M.new(H)
  M.notify(ms, {on='interacted', target='terminal-1', figure='luke', round=2})
  eq(M.notify(ms, {on='defeated', named='other', round=3}).ending, nil)
  out = M.notify(ms, {on='defeated', named='luke', side='rebel', round=3})
  eq(out.ending.id, 'luke-lost'); eq(out.ending.winner, 'imperial', 'Luke defeated')
  yes(ms.over)
end

print('Homecoming mission tests passed')
