-- Friends of Old, a red side mission of the Core campaign (Campaign Guide page 11): its grid (maps/friends-of-old.lua)
-- and its mission entry in Buddy's format (missions/friends-of-old.lua), checked against the map loader, the mission
-- checker, the tactics engine's starting position, and the tracker driven through every event and ending.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/friends-of-old.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/friends-of-old.lua')
local M, T = IAMission, IATactics
local F = IAMissions['friends-of-old']
local G = IAMap.maps['friends-of-old']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end

do -- the grid
  yes(G, 'the grid is loaded into IAMap.maps')
  local problems = IAMap.validate(G)
  eq(#problems, 0, 'grid problems: '..list(problems))
  eq(#G.rows, 13); eq(#G.rows[1], 10)
  eq(list(G.tiles), '04A 05A 06A 07A 09A 11A 12A 14A 17A 17A 18A', 'the guide\'s tile list')
  eq(G.table, nil); yes(G.alignment)
  local m = IAMap.load(G)
  eq(IAMap.square(m, 7, 9), 'blocking', 'the wreck in the pond'); eq(IAMap.square(m, 6, 8), 'difficult', 'the pond')
  eq(IAMap.square(m, 3, 7), 'blocking', 'the great tree'); eq(IAMap.square(m, 1, 13), 'difficult', 'the south-west water')
  eq(IAMap.edge(m, 5, 10, 5, 11), 'wall'); eq(IAMap.edge(m, 4, 8, 5, 8), nil, 'the clearing opens to the west on rows 8 and 9')
  local spaces, greens = {}, 0
  for _,p in ipairs(G.points) do
    if p.kind=='token' then spaces[#spaces+1] = p.at; eq(p.colour, 'neutral') end
    if p.kind=='deployment' then greens = greens+1; eq(p.colour, 'green') end
  end
  eq(list(spaces), '4,2 7,7 10,12 1,13', 'four marked token spaces'); eq(greens, 3)
end

do -- the mission checks out, alone and against its grid
  eq(M.validate(F, T.UNITS), nil, 'Friends of Old is a valid mission')
  eq(M.validate(F, T.UNITS, G), nil, 'Friends of Old agrees with its grid')
  eq(F.trust, 'drafted'); yes(F.source:find('page 11'))
end

do -- setup, as the entry lists it
  local s = F.setup
  eq(s.threat, 0); eq(s.round, 1); eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'gideon'); eq(list(s.allies.barred), 'rebelTrooper', 'heroes may not bring Rebel Troopers')
  eq(list(s.initial), 'officer stormtrooper'); eq(list(s.reserved), 'officerElite probeDroid stormtrooper'); eq(s.open, 3)
  eq(list(s.positions.stormtrooper), '9,7 8,9 8,10'); eq(list(s.positions.officer), '9,10')
  local colours = {}
  for i,t in ipairs(F.tokens) do colours[i] = t.colour; yes(t.facedown, t.id..' starts face down'); eq(t.side, 'neutral'); eq(t.at, nil, 'placed at random') end
  eq(list(colours), 'red blue green yellow')
  eq(list(F.setup.deal[1].spaces), '4,2 7,7 10,12 1,13', 'dealt at random over the marked spaces')
  local ms = M.new(F); local dealt = M.start(ms, {random=function(n) return n end}).dealt
  for _,id in ipairs(F.setup.deal[1].tokens) do yes(dealt[id] and ms.tokens[id].at==dealt[id], id..' is on a marked space') end
  local r = M.rule(F, 'hidden-rebels'); eq(r.kind, 'interact'); eq(list(r.test.attributes), 'insight'); eq(r.test.successes, 1)
  eq(M.rule(F, 'trooper-allies').kind, 'ally'); eq(M.rule(F, 'trooper-escape').kind, 'escape'); eq(M.rule(F, 'trooper-escape').via, 'entrance')
  eq(M.rule(F, 'trooper-limits').mods.health.threatLevel, 1)
  for _,f in ipairs(F.figures) do eq(f.unit, 'rebelTrooper'); eq(f.side, 'rebel'); eq(f.mods.health.threatLevel, 1) end
  eq(ids(F.figures), 'trooper-red trooper-blue trooper-green')
end

do -- The Squad: each colour, revealed by a hero
  local ms = M.new(F, {threatLevel=3})
  local out = M.notify(ms, {on='tokenRevealed', token='token-red', colour='red', by='hero', round=1})
  eq(ids(out.events), 'squad-red'); eq(kinds(out.events[1].effects), 'revealToken replaceToken heal deploy')
  local fx = out.events[1].effects
  eq(fx[2].with, 'trooper-red'); eq(fx[3].amount, 5); eq(fx[3].within, 3); eq(fx[4].group, 'stormtrooper')
  yes(ms.tokens['token-red'].revealed)
  out = M.notify(ms, {on='tokenRevealed', token='token-blue', colour='blue', by='hero', round=2})
  eq(ids(out.events), 'squad-blue'); eq(kinds(out.events[1].effects), 'revealToken replaceToken condition interrupt threat')
  fx = out.events[1].effects
  eq(fx[3].condition, 'focused'); eq(fx[3].target, 'trooper-blue'); eq(fx[4].figure, 'trooper-blue'); eq(list(fx[4].actions), 'attack'); eq(M.amount(ms, fx[5].amount), 3)
  out = M.notify(ms, {on='tokenRevealed', token='token-green', colour='green', by='hero', round=2})
  eq(ids(out.events), 'squad-green'); eq(kinds(out.events[1].effects), 'revealToken replaceToken interrupt deploy')
  fx = out.events[1].effects
  eq(fx[3].figure, 'active-hero'); eq(list(fx[3].actions), 'move attack'); eq(fx[3].pick, 1); eq(fx[4].group, 'probeDroid')
  out = M.notify(ms, {on='tokenRevealed', token='token-yellow', colour='yellow', by='hero', round=3})
  eq(ids(out.events), 'squad-yellow'); eq(kinds(out.events[1].effects), 'revealToken removeToken deploy interrupt')
  fx = out.events[1].effects
  eq(fx[3].group, 'officerElite'); eq(fx[3].to.near, 'token-yellow'); eq(fx[4].figure, 'officerElite'); eq(list(fx[4].actions), 'move attack')
  -- every token is face up now, so the Imperial reveal from round 4 has nothing left to do
  eq(#M.notify(ms, {on='endOfRound', round=4}).events, 0, 'no face-down token left')
end

do -- from round 4 the Imperial player reveals one token each end of round, at most four times, and the trooper is hurt
  local ms = M.new(F, {threatLevel=2})
  eq(#M.notify(ms, {on='endOfRound', round=3}).events, 0, 'not before round 4')
  local order = {{'token-green', 'green'}, {'token-yellow', 'yellow'}, {'token-blue', 'blue'}, {'token-red', 'red'}}
  for i,t in ipairs(order) do
    local out = M.notify(ms, {on='endOfRound', round=3+i})
    eq(ids(out.events), 'imperial-reveal', 'round '..(3+i)); eq(out.events[1].effects[1].kind, 'instruction')
    out = M.notify(ms, {on='tokenRevealed', token=t[1], colour=t[2], by='imperial', round=3+i})
    if t[2]=='yellow' then
      eq(ids(out.events), 'squad-yellow', 'the yellow token brings an officer, not a hurt trooper')
    else
      eq(ids(out.events), 'squad-'..t[2]..' revealed-under-fire')
      local hurt = out.events[2].effects
      eq(kinds(hurt), 'damage condition'); eq(M.amount(ms, hurt[1].amount), 2); eq(hurt[2].condition, 'stunned')
    end
  end
  eq(ms.fired['imperial-reveal'], 4, 'four times at most'); eq(ms.fired['revealed-under-fire'], 3, 'three troopers hurt')
  eq(#M.notify(ms, {on='endOfRound', round=8}).events, 0, 'none left')
end

do -- endings: two Rebel Troopers escape for the Rebels; two defeated or every hero wounded for the Empire
  local ms = M.new(F)
  eq(M.notify(ms, {on='escaped', named='trooper-red', unit='rebelTrooper', side='rebel', round=4}).ending, nil, 'one is not enough')
  local out = M.notify(ms, {on='escaped', named='trooper-blue', unit='rebelTrooper', side='rebel', round=5})
  eq(out.ending.id, 'reunion'); eq(out.ending.winner, 'rebel'); eq(kinds(out.ending.effects), 'rewardCard ally')
  eq(out.ending.effects[1].card, 'Fearless Leader'); eq(out.ending.effects[1].hero, 'gideon'); eq(out.ending.effects[2].ally, 'rebelTrooper')
  eq(kinds(out.ending.rewards), 'xp credits influence')

  ms = M.new(F)
  eq(M.notify(ms, {on='defeated', named='trooper-green', unit='rebelTrooper', side='rebel', round=4}).ending, nil)
  out = M.notify(ms, {on='defeated', named='trooper-red', unit='rebelTrooper', side='rebel', round=6})
  eq(out.ending.id, 'comrades-lost'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)

  ms = M.new(F)
  out = M.notify(ms, {on='heroesWounded', round=5}); eq(out.ending.id, 'comrades-lost', 'every hero wounded')
  yes(ms.over)

  ms = M.new(F) -- an Imperial figure escaping or falling counts for nothing
  eq(M.notify(ms, {on='defeated', unit='stormtrooper', side='imperial', round=2}).ending, nil)
  eq(M.notify(ms, {on='defeated', unit='stormtrooper', side='imperial', round=2}).ending, nil)
  no(ms.over)
end

do -- the story is short and in our own words
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(F.story[k] and #F.story[k]<220, 'a short '..k) end
end

do -- the tactics engine can set the mission up on its grid (Gideon is still pending, so Fenn stands in at the entrance)
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={1,8}}}}}
  for _,g in ipairs(F.setup.initial) do
    local figs = {}
    for i,at in ipairs(F.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side='imperial', unit=g, figures=figs}
  end
  local s = T.new{map=G, threat=F.setup.threat, threatLevel=2, groups=groups}
  eq(T.check(s), nil, 'a legal starting position')
  yes(T.deploy(s, {id='probe', unit='probeDroid', point='green-se'}), 'the Squad (green): the Probe Droid at a green point')
  eq(T.check(s), nil)
end

print('Friends of Old mission tests passed')
