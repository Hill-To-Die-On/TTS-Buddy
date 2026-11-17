-- Imperial Assault: Sorry About the Mess, a green side mission of the Core campaign (Core Campaign Guide page 12). Its
-- grid (maps/sorry-about-the-mess.lua) and its mission (missions/sorry-about-the-mess.lua) in Buddy's formats, checked
-- against the map checker, the mission checker, the tactics engine and the event tracker.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/sorry-about-the-mess.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/sorry-about-the-mess.lua')
local M, T = IAMission, IATactics
local S = IAMissions['sorry-about-the-mess']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end

do -- the grid
  local def = IAMap.maps['sorry-about-the-mess']
  yes(def, 'the grid registers itself in IAMap.maps')
  local problems = IAMap.validate(def)
  eq(#problems, 0, 'the grid is sound: '..tostring(problems[1]))
  local m = IAMap.load(def)
  eq(m.w, 16); eq(m.h, 11)
  eq(IAMap.square(m, 15, 6), 'floor', 'the entrance square')
  eq(IAMap.square(m, 5, 4), 'blocking', 'the ship in the Garage')
  eq(IAMap.square(m, 2, 3), 'blocking', 'the machine in the Garage\'s corner')
  eq(IAMap.square(m, 5, 9), 'difficult', 'the scrap heap in the south-west yard')
  eq(IAMap.square(m, 9, 9), 'blocking', 'the wreck in the street')
  eq(IAMap.edge(m, 4, 7, 4, 8), 'door:garage-door', 'the Garage door, two squares wide')
  eq(IAMap.edge(m, 5, 7, 5, 8), 'door:garage-door')
  eq(IAMap.edge(m, 4, 6, 4, 7), 'impassable', 'the ledge inside the Garage door')
  eq(IAMap.edge(m, 3, 7, 4, 7), nil, 'the steps beside the ledge are the way in')
  eq(#IAMap.pointsOf(m, 'crate'), 4, 'four crates')
  eq(#IAMap.pointsOf(m, 'deployment'), 4, 'red, yellow and two green points')
  eq(#IAMap.pointsOf(m, 'terminal'), 0, 'no terminals')
  eq(IAMap.areaOf(m, 4, 4), 'garage'); eq(IAMap.areaOf(m, 15, 6), nil)
  local inside = IAMap.reachable(m, 15, 6)
  no(inside['4,4'], 'the Garage cannot be reached while its door is shut')
  yes(IAMap.reachable(m, 15, 6, {doorsOpen=true})['4,4'], 'and can once it is open')
  eq(def.table, nil); yes(def.alignment, 'says why it is not lined up with the table')
end

do -- the mission against the format and the grid
  local grid = IAMap.maps['sorry-about-the-mess']
  eq(M.validate(S, T.UNITS), nil, 'a valid mission')
  eq(M.validate(S, T.UNITS, grid), nil, 'it agrees with its grid')
  eq(S.map.grid, 'sorry-about-the-mess'); eq(S.trust, 'drafted'); yes(S.source:find('page 12'), 'says where it comes from')
  local s = S.setup
  eq(s.threatGain.threatLevel, 2, 'side missions: twice the threat level at setup'); eq(s.optionalDeployment, true)
  eq(list(s.initial), 'probeDroidElite stormtrooper'); eq(list(s.reserved), 'eweb officerElite trandoshanElite'); eq(s.open, 3)
  eq(list(s.positions.stormtrooper), '9,4 10,5 10,6'); eq(list(s.positions.probeDroidElite), '12,9')
  local han, gerrin
  for _,f in ipairs(S.figures) do if f.id=='han' then han = f elseif f.id=='gerrin' then gerrin = f end end
  yes(han and han.side=='rebel' and han.unit=='han', 'Han is a Rebel mission figure'); eq(han.at, '16,5')
  yes(gerrin and gerrin.side=='imperial' and gerrin.unit=='officerElite', 'Gerrin is the elite officer')
  eq(gerrin.mods.health.threatLevel, 2, 'Gerrin has twice the threat level in extra health')
  local ally = M.rule(S, 'han-ally'); eq(ally.kind, 'ally'); eq(ally.figure, 'han'); eq(ally.cost, 0, 'Han costs no threat')
  local lock = M.rule(S, 'garage-door-locked'); eq(lock.kind, 'locked'); eq(lock.to, 'all'); eq(lock.except, 'han')
  eq(list(lock.doors), 'garage-door')
  yes(M.rule(S, 'no-wounded-ending'), 'wounding every hero does not end this mission')
  local r = S.rewards
  eq(kinds(r), 'xp credits influence'); eq(r[1].each, 1); eq(r[2].perHero, 100); eq(r[3].amount, 1)
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(S.story[k] and #S.story[k]<220, 'a short '..k) end
end

do -- the tactics engine can set the mission up on its grid
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={15,6}}}}}
  for _,g in ipairs(S.setup.initial) do
    local figs = {}
    for i,at in ipairs(S.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=IAMap.maps['sorry-about-the-mess'], mode='campaign', threat=S.setup.threat, threatLevel=S.setup.threatLevel,
    groups=groups, allow=M.rule(S, 'garage-door-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['garage-door'].figures.han, true, 'the door opens to Han alone')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='red', ready=true}), 'Old Friends: the E-Web at the red point')
  eq(s.figures['eweb-1'].x, 1); eq(s.figures['eweb-1'].y, 4)
  eq(T.check(s), nil)
end

do -- Regulars: the Hunters arrive at the entrance at the end of round 2, once
  local ms = M.new(S, {threatLevel=3})
  eq(#M.notify(ms, {on='endOfRound', round=1}).events, 0, 'nothing at the end of round 1')
  local out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'regulars')
  local fx = out.events[1].effects[1]
  eq(fx.kind, 'deploy'); eq(fx.group, 'trandoshanElite'); yes(fx.to.entrance, 'at the entrance')
  eq(#M.notify(ms, {on='endOfRound', round=3}).events, 0, 'Regulars happens once')
  eq(out.ending, nil)
end

do -- Old Friends: the door opens, Gerrin and the reserves arrive, Han fires, the Empire picks a response
  local function opened(option)
    local ms = M.new(S, {threatLevel=3})
    eq(#M.notify(ms, {on='doorOpened', door='other', round=1}).events, 0, 'only the Garage door counts')
    local out = M.notify(ms, {on='doorOpened', door='garage-door', by='han', round=2})
    eq(ids(out.events), 'old-friends')
    local fx = out.events[1].effects
    eq(kinds(fx), 'deploy threat optionalDeployment modify interrupt choose revealEnding')
    eq(fx[1].group, 'officerElite'); eq(fx[1].to.point, 'yellow'); eq(fx[1].figure, 'gerrin', 'Gerrin deploys as the mission figure he is')
    eq(M.amount(ms, fx[2].amount), 3, 'threat rises by the threat level')
    eq(fx[3].at, 'red', 'an optional deployment at the red point')
    eq(fx[4].figure, 'gerrin'); eq(M.amount(ms, fx[4].mods.health), 6, 'Gerrin: twice the threat level in extra health')
    eq(fx[5].figure, 'han'); eq(list(fx[5].actions), 'attack'); eq(fx[5].target, 'gerrin')
    eq(#out.choices, 1); eq(out.choices[1].by, 'imperial'); eq(ids(out.choices[1].options), 'gerrin-strikes eweb')
    local picked = M.choose(ms, out.choices[1].ref, option)
    eq(#M.notify(ms, {on='doorOpened', door='garage-door', round=3}).events, 0, 'Old Friends happens once')
    return picked.effects
  end
  local strikes = opened('gerrin-strikes')
  eq(kinds(strikes), 'condition interrupt')
  eq(strikes[1].condition, 'focused'); eq(strikes[1].target, 'gerrin')
  eq(strikes[2].figure, 'gerrin'); eq(list(strikes[2].actions), 'move attack')
  local eweb = opened('eweb')
  eq(kinds(eweb), 'deploy'); eq(eweb[1].group, 'eweb'); eq(eweb[1].to.point, 'red')
end

do -- endings: Gerrin defeated for the Rebels, Han defeated for the Empire; wounding every hero ends nothing
  local ms = M.new(S, {threatLevel=3})
  M.notify(ms, {on='doorOpened', door='garage-door', round=2})
  eq(M.notify(ms, {on='defeated', unit='officerElite', named='other', round=3}).ending, nil)
  local out = M.notify(ms, {on='defeated', unit='officerElite', named='gerrin', side='imperial', round=3})
  eq(out.ending.id, 'gerrin-defeated'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'ally'); eq(out.ending.effects[1].ally, 'han', 'the heroes earn Han as an ally')
  eq(kinds(out.ending.rewards), 'xp credits influence', 'the additional rewards come with every ending')
  yes(ms.over); eq(#M.notify(ms, {on='endOfRound', round=3}).events, 0, 'nothing after the end')

  ms = M.new(S)
  eq(M.notify(ms, {on='heroesWounded', round=2}).ending, nil, 'every hero wounded is not an ending here')
  eq(M.notify(ms, {on='heroesWithdrawn', round=3}).ending, nil)
  for r=1,10 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'no round limit') end
  out = M.notify(ms, {on='defeated', named='han', side='rebel', round=11})
  eq(out.ending.id, 'han-defeated'); eq(out.ending.winner, 'imperial')
  eq(kinds(out.ending.effects), 'influence'); eq(out.ending.effects[1].amount, 2)
end

print('Sorry About the Mess mission tests passed')
