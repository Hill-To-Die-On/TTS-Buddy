-- Imperial Assault missions: Buddy's mission format (tts/imperial-assault/missions/FORMAT.md), its checker and event
-- tracker (missions/mission.lua), and Aftermath, the Core Set's introductory mission, drafted from the Learn to Play's
-- mission entry in our own words.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/aftermath.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/aftermath.lua')
local M, T = IAMission, IATactics
local A = IAMissions.aftermath
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = copy(v) end return o end
local function ids(xs) local o = {} for i,x in ipairs(xs) do o[i] = x.id end return list(o) end

do -- the format checker
  eq(M.validate(A, T.UNITS), nil, 'Aftermath is a valid mission')
  local broken = copy(A); broken.endings = {broken.endings[1]}
  yes(M.validate(broken, T.UNITS), 'a mission needs an ending for each side')
  broken = copy(A); broken.events[1].effects[1].kind = 'teleport'
  yes(M.validate(broken, T.UNITS), 'unknown effect kinds are refused')
  broken = copy(A); broken.setup.reserved = {'eweb'}
  yes(M.validate(broken, T.UNITS), 'an event may deploy only a reserved group')
  broken = copy(A); broken.setup.initial[1] = 'rancor'
  yes(M.validate(broken, T.UNITS), 'every group must be a known unit')
  broken = copy(A); broken.events[2].when = {on='sunrise'}
  yes(M.validate(broken, T.UNITS), 'unknown conditions are refused')
  broken = copy(A); broken.story.intro = 'A long dash \226\128\148 here'
  yes(M.validate(broken, T.UNITS), 'house style: no em dashes in any text')
end

do -- setup, as the mission entry lists it
  local s = A.setup
  eq(s.threat, 0); eq(s.round, 1); eq(s.threatLevel, 2, 'the introductory mission\'s threat level')
  eq(list(s.initial), 'officer probeDroid stormtrooper'); eq(list(s.reserved), 'eweb officer stormtrooper'); eq(s.open, 0)
  eq(s.heroes, 'entrance', 'heroes start as near the entrance as they can')
  eq(A.trust, 'drafted'); yes(A.source:find('Learn to Play'), 'says where it comes from')
  eq(A.map.placement, 'aftermath'); eq(A.map.grid, 'aftermath', 'the grid from the Campaign Guide')
  yes(A.source:find('Campaign Guide'), 'checked against the Campaign Guide')
  local terminals = {}
  for _,o in ipairs(A.map.objects) do if o.kind=='terminal' then terminals[#terminals+1] = o.id..'@'..o.at end end
  eq(table.concat(terminals, ' '), 'terminal-1@7,2 terminal-2@6,4 terminal-3@3,7 terminal-4@10,8', 'four terminals, as the guide map shows')
  eq(list(s.positions.stormtrooper), '2,4 3,5 1,6'); eq(list(s.positions.probeDroid), '3,6'); eq(list(s.positions.officer), '5,7')
end

do -- the rules that hold all mission
  local r = M.rule(A, 'attack-terminals')
  yes(r, 'Rebel figures may attack terminals'); eq(r.by, 'rebel'); eq(r.target, 'terminal')
  eq(r.health, 4); eq(#r.defence, 0, 'no defence die'); eq(r.block, 1, 'a fixed block of 1'); eq(r.blockNextToImperial, 1)
  local d = M.rule(A, 'doors-locked'); yes(d, 'doors are locked to Imperial figures'); eq(d.side, 'imperial')
end

do -- opening the door: Fortified at once, Lockdown at the end of that round, each only once
  local ms = M.new(A)
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(#out.events, 0, 'nothing happens while the door is shut'); eq(out.ending, nil)
  out = M.notify(ms, {on='doorOpened', door='atrium-door', round=2})
  eq(ids(out.events), 'fortified')
  local fx = out.events[1].effects
  eq(#fx, 3, 'three reserved groups come in')
  eq(fx[1].kind, 'deploy'); eq(fx[1].group, 'eweb'); eq(list(fx[1].to.points), 'yellow-1 yellow-2'); eq(fx[1].to.choice, 'imperial'); yes(fx[1].focused)
  eq(fx[2].group, 'stormtrooper'); eq(fx[2].to.area, 'storage-room')
  eq(fx[3].group, 'officer'); eq(fx[3].to.area, 'storage-room')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'lockdown')
  local choice = out.events[1].effects[1]
  eq(choice.kind, 'choose'); eq(choice.by, 'imperial'); eq(ids(choice.options), 'tougher-terminals reseal-door')
  local tough, reseal = choice.options[1].effects, choice.options[2].effects
  eq(tough[1].kind, 'setHealth'); eq(tough[1].target, 'terminal'); eq(tough[1].health, 7)
  eq(reseal[1].kind, 'closeDoor'); eq(reseal[1].door, 'atrium-door'); yes(reseal[1].locked)
  eq(reseal[2].kind, 'attackable'); eq(reseal[2].target, 'atrium-door'); eq(reseal[2].health, 8); eq(list(reseal[2].defence), 'black')
  eq(reseal[3].kind, 'activatePoint'); eq(reseal[3].point, 'red', 'the red deployment point comes with resealing the door')
  out = M.notify(ms, {on='endOfRound', round=3}); eq(#out.events, 0, 'Lockdown happens once')
  out = M.notify(ms, {on='doorOpened', door='atrium-door', round=4}); eq(#out.events, 0, 'Fortified happens once')
  out = M.notify(ms, {on='endOfRound', round=4}); eq(#out.events, 0, 'nor does a second opening bring Lockdown back')
end

do -- endings: the Rebels by destroying every terminal, the Empire by holding out to round 6 or wounding every hero
  local ms = M.new(A)
  local out = M.notify(ms, {on='destroyed', object='terminal-1', round=2}); eq(out.ending, nil)
  out = M.notify(ms, {on='destroyed', object='terminal-2', round=3}); eq(out.ending, nil)
  out = M.notify(ms, {on='destroyed', object='terminal-3', round=3}); eq(out.ending, nil, 'one terminal left')
  out = M.notify(ms, {on='destroyed', object='terminal-4', round=4})
  yes(out.ending, 'all four destroyed'); eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'terminals-destroyed')
  local fx = out.ending.effects
  eq(fx[1].kind, 'missionCard'); eq(fx[1].card, 'A New Threat'); eq(fx[2].kind, 'credits'); eq(fx[2].perHero, 100)
  yes(ms.over, 'the mission is over'); eq(#M.notify(ms, {on='endOfRound', round=6}).events, 0, 'nothing after the end')

  ms = M.new(A)
  for r=1,5 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r..' is not the last') end
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.winner, 'imperial'); eq(out.ending.id, 'outlasted')
  eq(out.ending.effects[1].card, 'Under Siege'); eq(out.ending.effects[2].kind, 'influence'); eq(out.ending.effects[2].amount, 1)

  ms = M.new(A)
  out = M.notify(ms, {on='heroesWounded', round=3}); eq(out.ending.winner, 'imperial', 'every hero wounded')

  local always = A.rewards
  eq(always[1].kind, 'xp'); eq(always[1].each, 1); eq(always[2].kind, 'credits'); eq(always[2].perHero, 100)
  eq(always[3].kind, 'influence'); eq(always[3].amount, 1)
end

do -- the story is short, in our own words, one line for each moment
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(A.story[k] and #A.story[k]<220, 'a short '..k) end
end

do -- the mission against its grid: every object, point and starting square is where the map says
  local grid = IAMap.maps.aftermath
  eq(M.validate(A, T.UNITS, grid), nil, 'Aftermath agrees with its grid')
  local broken = copy(A); broken.map.objects[1].at = '8,2'
  yes(M.validate(broken, T.UNITS, grid), 'a terminal where the map has none')
  broken = copy(A); broken.setup.positions.officer = {'1,7'}
  yes(M.validate(broken, T.UNITS, grid), 'a starting square off the board')
  broken = copy(A); broken.setup.positions.stormtrooper = {'2,4', '3,5'}
  yes(M.validate(broken, T.UNITS, grid), 'one square for each figure of the group')
  broken = copy(A); broken.events[1].effects[1].to.points = {'yellow-3'}
  yes(M.validate(broken, T.UNITS, grid), 'a deployment point the map does not have')
  broken = copy(A); broken.events[1].effects[2].to.area = 'cantina'
  yes(M.validate(broken, T.UNITS, grid), 'an area the map does not have')
  eq(#M.squaresFor(A, {area='storage-room'}, grid), 16, 'the Storage Room')
  eq(list(M.squaresFor(A, {points={'yellow-1', 'yellow-2'}}, grid)), '1,1 12,7', 'either yellow point')
end

do -- the tactics engine can set the mission up on its grid
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={3,1}}}}}
  for _,g in ipairs(A.setup.initial) do
    local figs = {}
    for i,at in ipairs(A.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=IAMap.maps.aftermath, threat=A.setup.threat, threatLevel=A.setup.threatLevel, groups=groups, allow=M.rule(A, 'doors-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='yellow-2', ready=true}), 'Fortified: the E-Web at a yellow point')
  eq(s.figures['eweb-1'].x, 12); eq(s.figures['eweb-1'].y, 7)
  eq(s.allow['atrium-door'], false, 'the door is locked to Imperial figures')
end

print('Imperial Assault mission tests passed')
