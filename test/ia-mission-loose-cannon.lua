-- Loose Cannon, a red side mission of the Core campaign (Campaign Guide page 10): its grid (maps/loose-cannon.lua) and
-- its mission entry in Buddy's format (missions/loose-cannon.lua), checked against the map loader, the mission checker,
-- the tactics engine's starting position, and the tracker driven through every event and ending.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/loose-cannon.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/loose-cannon.lua')
local M, T = IAMission, IATactics
local L = IAMissions['loose-cannon']
local G = IAMap.maps['loose-cannon']
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function has(t, v) for _,x in ipairs(t or {}) do if x==v then return true end end return false end

do -- the grid
  yes(G, 'the grid is loaded into IAMap.maps')
  local problems = IAMap.validate(G)
  eq(#problems, 0, 'grid problems: '..list(problems))
  eq(#G.rows, 10, 'ten rows'); eq(#G.rows[1], 13, 'thirteen columns: the entrance stub and twelve more')
  eq(list(G.tiles), '02B 11B 12B 13B 14B 14B 17B 17B 17B 19A 29A 32A 36A 36A 38A 38A', 'the guide\'s tile list')
  eq(G.table, nil); yes(G.alignment, 'says why it is not placed on the table')
  local m = IAMap.load(G)
  eq(IAMap.edge(m, 7, 5, 8, 5), nil, 'the Hangar wall facing the Testing Grounds blocks nothing, so the grid leaves it out')
  eq(IAMap.edge(m, 7, 2, 8, 2), 'wall', 'the north room is walled off from the sand')
  eq(IAMap.edge(m, 9, 6, 8, 6), 'impassable', 'the trench lip in the Testing Grounds')
  eq(IAMap.square(m, 3, 6), 'impassable', 'the pit in the Hangar'); eq(IAMap.square(m, 10, 7), 'blocking', 'the crate stack')
  eq(IAMap.areaOf(m, 2, 3), 'hangar'); eq(IAMap.areaOf(m, 9, 4), 'testing-grounds')
  local green = 0
  for _,p in ipairs(G.points) do if p.kind=='deployment' then green = green+1; eq(p.colour, 'green') end end
  eq(green, 3, 'three green deployment points')
end

do -- the mission checks out, alone and against its grid
  eq(M.validate(L, T.UNITS), nil, 'Loose Cannon is a valid mission')
  eq(M.validate(L, T.UNITS, G), nil, 'Loose Cannon agrees with its grid')
  eq(L.trust, 'drafted'); yes(L.source:find('page 10'), 'says where it comes from')
end

do -- setup, as the entry lists it
  local s = L.setup
  eq(s.threat, 0); eq(s.round, 1); eq(s.threatGain.threatLevel, 2, 'side missions add twice the threat level'); yes(s.optionalDeployment)
  eq(list(s.requiredHeroes), 'mak', 'a red side mission for Mak')
  eq(list(s.initial), 'atst royalGuardChampion officerElite royalGuard stormtrooperElite')
  eq(list(s.reserved), 'eweb'); eq(s.open, 3); eq(list(s.openExclude), 'hunter', 'no Hunter figures in the open groups')
  eq(s.heroes, 'entrance')
  eq(list(s.positions.atst), '2,3'); eq(list(s.positions.stormtrooperElite), '11,1 12,2 13,3')
  eq(list(s.positions.royalGuard), '9,3 11,6'); eq(list(s.positions.royalGuardChampion), '10,4'); eq(list(s.positions.officerElite), '7,6')
  for g in pairs(s.positions) do yes(has(s.initial, g), g..' is an initial group') end
  local walker = L.figures[1]
  eq(walker.id, 'walker'); eq(walker.unit, 'atst'); eq(walker.side, 'rebel', 'the AT-ST fights for the Rebels'); eq(walker.mods.health.threatLevel, 1)
  eq(M.rule(L, 'walker-health').kind, 'modify'); eq(M.rule(L, 'walker-health').figure, 'walker')
  yes(M.rule(L, 'mak-drives'), 'Mak drives the walker'); yes(M.rule(L, 'wall-ignored'), 'the wall that blocks nothing')
  yes(M.rule(L, 'walker-in-hangar'), 'the walker may enter the Hangar')
  eq(M.rule(L, 'no-threat-gain').kind, 'threatCap'); eq(M.rule(L, 'no-threat-gain').active, false, 'off until Strategic Withdrawal')
end

do -- Mak takes the walker before anyone acts
  local ms = M.new(L)
  local out = M.notify(ms, {on='startOfRound', round=1})
  eq(ids(out.events), 'mak-takes-the-walker')
  local fx = out.events[1].effects[1]
  eq(fx.kind, 'switchSide'); eq(fx.to, 'rebel'); eq(fx.group, 'atst'); eq(fx.controller, 'mak')
  eq(#M.notify(ms, {on='startOfRound', round=2}).events, 0, 'once only')
end

do -- Chaos at the end of round 1, Strategic Withdrawal at the end of round 3, each once
  local ms = M.new(L, {threatLevel=3})
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(ids(out.events), 'chaos')
  local d = out.events[1].effects[1]
  eq(d.kind, 'deploy'); eq(d.group, 'eweb'); eq(list(d.to.points), 'green-nw green-south green-se'); eq(d.to.choice, 'imperial')
  eq(list(M.squaresFor(L, d.to, G)), '2,1 5,10 13,9', 'any green point')
  eq(#M.notify(ms, {on='endOfRound', round=2}).events, 0)
  out = M.notify(ms, {on='endOfRound', round=3})
  eq(ids(out.events), 'strategic-withdrawal'); eq(kinds(out.events[1].effects), 'stopThreatGain enableRule')
  yes(ms.rules['no-threat-gain'], 'threat no longer rises')
  eq(#M.notify(ms, {on='endOfRound', round=4}).events, 0)
  eq(M.notify(ms, {on='endOfRound', round=6}).ending, nil, 'round 6 is not the last')
end

do -- Press the Advantage when the walker falls, with each of the Imperial player's three answers
  for _,pick in ipairs({'champion-strikes', 'champion-recovers', 'imperial-surge'}) do
    local ms = M.new(L, {threatLevel=4})
    local out = M.notify(ms, {on='defeated', figure='walker-1', named='walker', unit='atst', side='rebel', round=2})
    eq(ids(out.events), 'press-the-advantage'); eq(out.ending, nil, 'losing the walker does not end the mission')
    local fx = out.events[1].effects
    eq(kinds(fx), 'place damage setFlag choose')
    eq(fx[1].figure, 'mak'); eq(fx[1].to.near, 'walker'); eq(fx[2].amount, 10); eq(fx[2].target, 'mak')
    eq(fx[3].flag, 'makOut'); yes(ms.flags.makOut, 'Mak is out of the walker and counts towards every hero wounded')
    eq(#out.choices, 1); local c = out.choices[1]
    eq(c.by, 'imperial'); eq(ids(c.options), 'champion-strikes champion-recovers imperial-surge')
    local got = M.choose(ms, c.ref, pick)
    if pick=='champion-strikes' then
      eq(got.effects[1].kind, 'interrupt'); eq(got.effects[1].figure, 'royalGuardChampion'); eq(list(got.effects[1].actions), 'move attack')
    elseif pick=='champion-recovers' then
      eq(got.effects[1].kind, 'heal'); eq(got.effects[1].target, 'royalGuardChampion'); eq(M.amount(ms, got.effects[1].amount), 5, '1 plus threat level 4')
    else
      eq(got.effects[1].kind, 'move'); eq(got.effects[1].side, 'imperial'); eq(got.effects[1].points, 2)
    end
    eq(#M.notify(ms, {on='defeated', named='walker', side='rebel', round=3}).events, 0, 'once only')
  end
end

do -- endings: every Imperial figure defeated for the Rebels; round 7 or every hero wounded for the Empire
  local ms = M.new(L)
  eq(M.notify(ms, {on='defeated', figure='stormtrooperElite-1', group='stormtrooperElite', side='imperial', round=2}).ending, nil, 'one trooper is not all')
  local out = M.notify(ms, {on='defeated', figure='eweb-1', group='all', side='imperial', round=4})
  eq(out.ending.id, 'facility-cleared'); eq(out.ending.winner, 'rebel')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Shadow Suit'); eq(out.ending.effects[1].hero, 'mak')
  eq(kinds(out.ending.rewards), 'xp credits influence'); eq(out.ending.rewards[2].perHero, 100); eq(out.ending.rewards[3].amount, 1)

  ms = M.new(L)
  for r=1,6 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r..' is not the last') end
  out = M.notify(ms, {on='endOfRound', round=7})
  eq(out.ending.id, 'mak-dragged-off'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)

  -- The User's ruling (12 November 2026): Mak takes no damage while he drives the AT-ST, so he is not wounded and
  -- every hero cannot be wounded while he is aboard. He counts once the walker falls and its 10 damage wounds him.
  ms = M.new(L)
  out = M.notify(ms, {on='heroesWounded', round=3})
  eq(out.ending, nil, 'Mak is still in the walker, so not every hero is wounded'); yes(not ms.over, 'the mission goes on')
  M.notify(ms, {on='defeated', named='walker', figure='walker', side='rebel', round=4})
  out = M.notify(ms, {on='heroesWounded', round=4}); eq(out.ending.winner, 'imperial', 'every hero wounded, Mak too, once he is out')
  yes(ms.over); eq(#M.notify(ms, {on='endOfRound', round=7}).events, 0, 'nothing after the end')
end

do -- the story is short and in our own words
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(L.story[k] and #L.story[k]<220, 'a short '..k) end
end

do -- the tactics engine can set the mission up on its grid (Mak is still pending, so Fenn stands in at the entrance;
   -- the Royal Guard Champion is pending too, so a one-figure Royal Guard stands in for it)
  local stand = {royalGuardChampion={unit='royalGuard'}}
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={1,6}}}}}
  for _,g in ipairs(L.setup.initial) do
    local figs = {}
    for i,at in ipairs(L.setup.positions[g]) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=g..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=g, side=(g=='atst') and 'rebel' or 'imperial', unit=(stand[g] or {}).unit or g, figures=figs}
  end
  local s = T.new{map=G, threat=L.setup.threat, threatLevel=2, groups=groups}
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['atst-1'].side, 'rebel', 'the walker is on the Rebel side')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='green-se'}), 'Chaos: the E-Web at a green point')
  eq(T.check(s), nil)
end

print('Loose Cannon mission tests passed')
