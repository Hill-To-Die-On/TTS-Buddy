-- Imperial Assault: High Moon, a red side mission of the Core campaign (Campaign Guide page 8), in Buddy's mission
-- format (missions/FORMAT.md) on its grid (maps/high-moon.lua). Checks the grid, the mission against its grid, the
-- starting position in the tactics engine, and the tracker through the event and both endings.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/high-moon.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/high-moon.lua')
local M, T = IAMission, IATactics
local H = IAMissions['high-moon']
local G = IAMap.maps['high-moon']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function at(s) local x, y = s:match('(%d+),(%d+)'); return {tonumber(x), tonumber(y)} end

do -- the grid is sound and loads
  yes(G, 'the grid is registered in IAMap.maps')
  local problems = IAMap.validate(G)
  eq(#problems, 0, 'grid problems: '..list(problems))
  local m = IAMap.load(G)
  eq(m.w, 13); eq(m.h, 14)
  eq(IAMap.square(m, 2, 4), 'difficult', 'the scrap pile north-west')
  eq(IAMap.square(m, 5, 4), 'blocking'); eq(IAMap.square(m, 6, 8), 'blocking'); eq(IAMap.square(m, 7, 13), 'blocking')
  eq(IAMap.edge(m, 9, 7, 10, 7), 'door:bar-door'); eq(IAMap.edge(m, 9, 8, 10, 8), 'door:bar-door', 'the Bar door is two squares wide')
  eq(IAMap.edge(m, 3, 5, 4, 5), 'wall'); eq(IAMap.edge(m, 4, 5, 4, 6), 'wall', 'the street\'s north side')
  eq(IAMap.edge(m, 5, 12, 6, 12), 'impassable', 'the ledge above the sunken track')
  eq(IAMap.areaOf(m, 11, 7), 'bar'); eq(IAMap.areaOf(m, 8, 7), nil)
  local reach = IAMap.reachable(m, 1, 3)
  yes(not reach['11,7'], 'the Bar is shut off while its door is closed')
  yes(IAMap.reachable(m, 1, 3, {open={['bar-door']=true}})['11,7'], 'and open once the door opens')
  local count = {}
  for _,p in ipairs(m.points) do count[p.kind] = (count[p.kind] or 0)+1 end
  eq(count.crate, 4); eq(count.deployment, 5); eq(count.entrance, 1); eq(count.terminal, nil, 'no terminals')
end

do -- the mission is valid, on its own and against its grid
  eq(M.validate(H, T.UNITS), nil, 'High Moon is a valid mission')
  eq(M.validate(H, T.UNITS, G), nil, 'High Moon agrees with its grid')
  eq(H.map.grid, 'high-moon'); eq(H.trust, 'drafted')
end

do -- setup, as the guide lists it
  local s = H.setup
  eq(list(s.initial), 'eweb officer nexuElite stormtrooper'); eq(list(s.reserved), 'trandoshan trandoshanElite'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2, 'a side mission: twice the threat level'); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'jyn', 'Jyn must be in the party')
  eq(list(s.positions.stormtrooper), '1,10 2,11 3,11'); eq(list(s.positions.officer), '5,13')
  eq(list(s.positions.eweb), '7,9'); eq(list(s.positions.nexuElite), '6,4')
  local jyn
  for _,p in ipairs(H.map.points) do if p.id=='jyn-start' then jyn = p end end
  yes(jyn, 'Jyn\'s starting square is marked'); eq(jyn.at, '1,7')
  yes(M.rule(H, 'jyn-apart'), 'a rule says Jyn starts there, apart from the party')
  local d = M.rule(H, 'door-locked'); eq(d.kind, 'locked'); eq(d.allow['bar-door'], false)
  local c = M.rule(H, 'call-out'); eq(c.kind, 'interact'); eq(c.target, 'comlink'); eq(c.by, 'jyn')
end

do -- the tactics engine sets the mission up on its grid (Fenn stands in for Jyn and the Nexu for the elite one, until
   -- the tactics session adds them)
  local groups = {
    {id='jyn', side='rebel', unit='fenn', figures={{id='jyn', at=at('1,7')}}},
    {id='hero-2', side='rebel', unit='diala', figures={{id='hero-2', at=at('1,3')}}},
  }
  local standIn = {nexuElite='nexu'}
  for _,g in ipairs(H.setup.initial) do
    local figs = {}
    for i,sq in ipairs(H.setup.positions[g]) do figs[i] = {id=g..'-'..i, at=at(sq)} end
    groups[#groups+1] = {id=g, side='imperial', unit=standIn[g] or g, figures=figs}
  end
  local s = T.new{map=G, threat=0, threatLevel=H.setup.threatLevel, groups=groups, allow=M.rule(H, 'door-locked').allow}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='szark', unit='officer', point='yellow', figures=1, ready=true}), 'the yellow point takes a figure')
  eq(s.figures['szark-1'].x, 9); eq(s.figures['szark-1'].y, 7)
end

do -- calling Szark out: the Gunfight, once
  local ms = M.new(H)
  eq(ms.doors['bar-door'].open, false); yes(ms.rules['door-locked'])
  local out = M.notify(ms, {on='interacted', target='comlink', hero='fenn', round=1})
  eq(#out.events, 0, 'only Jyn can call Szark out')
  out = M.notify(ms, {on='interacted', target='comlink', hero='jyn', round=2})
  eq(ids(out.events), 'gunfight')
  local fx = out.events[1].effects
  eq(kinds(fx), 'disableRule openDoor deploy deploy test enableRule')
  eq(ms.doors['bar-door'].open, true, 'the Bar door opens'); yes(not ms.rules['door-locked'])
  yes(ms.rules['szark-heal-activation'], 'the heal on activation is switched on')
  eq(fx[3].figure, 'szark'); eq(fx[3].group, 'trandoshan'); eq(fx[3].to.point, 'yellow')
  eq(fx[4].group, 'trandoshanElite'); eq(list(fx[4].to.points), 'red-1 red-2')
  local t = fx[5]; eq(list(t.attributes), 'insight'); eq(t.who, 'jyn')
  eq(t.pass[1].kind, 'interrupt'); eq(t.pass[1].figure, 'jyn'); eq(t.pass[1].target, 'szark')
  eq(t.fail[1].kind, 'interrupt'); eq(t.fail[1].figure, 'szark'); eq(t.fail[1].target, 'jyn')
  local sz = H.figures[1]; eq(sz.id, 'szark'); eq(sz.unit, 'trandoshan'); eq(sz.mods.health.threatLevel, 2); eq(sz.mods.accuracy, 2)
  eq(M.amount(ms, sz.mods.health), 4, 'twice the threat level of extra health at threat level 2')
  out = M.notify(ms, {on='interacted', target='comlink', hero='jyn', round=3})
  eq(#out.events, 0, 'the Gunfight happens once')
end

do -- Szark's healing each time he activates, after the Gunfight, as often as the Empire pays
  local ms = M.new(H)
  eq(#M.notify(ms, {on='activationStarted', named='szark', round=2}).events, 0, 'no healing before Szark is out')
  M.notify(ms, {on='interacted', target='comlink', hero='jyn', round=2})
  for r=3,5 do
    local out = M.notify(ms, {on='activationStarted', named='szark', round=r})
    eq(ids(out.events), 'szark-recovers', 'round '..r)
    eq(#out.choices, 1); local c = out.choices[1]; eq(c.by, 'imperial'); eq(ids(c.options), 'heal pass')
    local got = M.choose(ms, c.ref, r==4 and 'pass' or 'heal')
    if r==4 then eq(#got.effects, 0) else
      eq(kinds(got.effects), 'threat heal'); eq(got.effects[1].amount, -2)
      eq(got.effects[2].target, 'szark'); eq(M.amount(ms, got.effects[2].amount), 2, 'damage equal to the threat level')
    end
  end
  local r = M.rule(H, 'szark-heal-activation'); eq(r.kind, 'spendThreat'); eq(r.cost, 2)
end

do -- endings: Szark defeated for the Rebels, every hero wounded for the Empire
  local ms = M.new(H)
  M.notify(ms, {on='interacted', target='comlink', hero='jyn', round=1})
  eq(M.notify(ms, {on='defeated', unit='trandoshanElite', round=2}).ending, nil, 'an elite hunter is not Szark')
  local out = M.notify(ms, {on='defeated', named='szark', unit='trandoshan', round=3})
  eq(out.ending.id, 'szark-defeated'); eq(out.ending.winner, 'rebel')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Peacemaker'); eq(out.ending.effects[1].hero, 'jyn')
  eq(kinds(out.ending.rewards), 'xp credits influence')
  eq(out.ending.rewards[1].each, 1); eq(out.ending.rewards[2].perHero, 100); eq(out.ending.rewards[3].amount, 1)
  yes(ms.over)

  ms = M.new(H)
  out = M.notify(ms, {on='heroesWounded', round=4})
  eq(out.ending.id, 'heroes-wounded'); eq(out.ending.winner, 'imperial')
  eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)
  eq(kinds(out.ending.rewards), 'xp credits influence')
end

do -- the story is short, one line for each moment
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(H.story[k] and #H.story[k]<220, 'a short '..k) end
end

print('High Moon mission tests passed')
