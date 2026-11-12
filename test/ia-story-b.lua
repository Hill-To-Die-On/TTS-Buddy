-- Imperial Assault story missions, group b: Imperial Hospitality, Fly Solo and Incoming. Each mission is checked
-- against its grid, set up in the tactics engine, and driven through every event and ending with the tracker.
-- Everything runs inside pcall so that a failure exits non-zero (the Lua runner itself exits 0 on an error).
local ok, err = pcall(function()
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs({'imperial-hospitality', 'fly-solo', 'incoming'}) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs({'imperial-hospitality', 'fly-solo', 'incoming'}) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
dofile('tts/imperial-assault/missions/core-campaign.lua')
local M, T = IAMission, IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function find(xs, kind) for _,x in ipairs(xs or {}) do if x.kind==kind then return x end end end
local function count(xs, kind) local n = 0 for _,x in ipairs(xs or {}) do if x.kind==kind then n = n+1 end end return n end

-- The mission and its grid agree, the grid is sound, and the story links match the campaign.
local function sound(id)
  local m, grid = IAMissions[id], IAMap.maps[id]
  yes(grid, id..' has a grid')
  eq(list(IAMap.validate(grid)), '', id..'\'s grid is sound')
  eq(M.validate(m, T.UNITS), nil, id..' is a valid mission')
  eq(M.validate(m, T.UNITS, grid), nil, id..' agrees with its grid')
  eq(m.map.grid, id)
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(m.story[k] and #m.story[k]<220, id..': a short '..k) end
  return m, grid
end

-- Set the initial groups up in the tactics engine, a hero at the entrance, each group with its own unit.
local function engine(m, grid, entrance)
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at=entrance}}}}
  local function add(gid, unit, squares)
    assert(T.UNITS[unit], unit..' is a unit of the roster')
    local figs = {}
    for i,at in ipairs(squares) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=gid..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=gid, side='imperial', unit=unit, figures=figs}
  end
  for unit,list in pairs(m.setup.positions) do
    for gi,squares in ipairs(IAMission.positionGroups(list)) do add(gi==1 and unit or unit..'-extra-'..(gi-1), unit, squares) end
  end
  local allow = {}
  for _,r in ipairs(m.rules) do for k,v in pairs(r.allow or {}) do allow[k] = v end end
  local s = T.new{map=grid, threat=m.setup.threat, threatLevel=m.setup.threatLevel, groups=groups, allow=allow}
  eq(T.check(s), nil, m.id..': a legal starting position')
  return s
end

do -- the campaign's story links, as missions/core-campaign.lua has them
  local c = IACampaigns.core.missions
  eq(c['imperial-hospitality'].next.rebel, 'incoming'); eq(c['imperial-hospitality'].next.imperial, 'drawn-in')
  eq(c['fly-solo'].next.rebel, 'incoming'); eq(c['fly-solo'].next.imperial, 'drawn-in')
  eq(c.incoming.next.rebel, 'chain-of-command'); eq(c.incoming.next.imperial, 'the-source'); eq(c.incoming.forced.imperial, 'captured')
end

-- Imperial Hospitality -----------------------------------------------------------------------------------------------
do
  local m, grid = sound('imperial-hospitality')
  local s = m.setup
  eq(list(s.initial), 'probeDroid probeDroid royalGuard'); eq(list(s.reserved), 'officer trandoshan'); eq(s.open, 2)
  eq(#M.squaresFor(m, {area='data-center'}, grid), 15, 'the Data Center, less its blocking console')
  eq(list(M.squaresFor(m, {area='cell'}, grid)), '10,6 11,6 10,7 11,7')
  local st = engine(m, grid, {1, 11})
  yes(st.figures['probeDroid-extra-1-1'], 'the second Probe Droid stands on the map')
  eq(st.allow['cell-door'], false, 'the doors are locked')
  yes(T.deploy(st, {id='officer', unit='officer', point='red-1', ready=true}), 'a deploy at a red point once they open')

  -- the red points start shut
  local ms = M.new(m)
  no(ms.points['red-1']); no(ms.points['red-2']); yes(ms.points['green-1'])
  -- Well-Guarded: either Data Center door, once
  local out = M.notify(ms, {on='doorOpened', door='data-center-south', round=1})
  eq(ids(out.events), 'well-guarded'); eq(out.events[1].effects[1].group, 'officer'); eq(out.events[1].effects[2].to.area, 'data-center')
  eq(ids(M.notify(ms, {on='doorOpened', door='data-center-east', round=2}).events), '', 'once only')
  -- The Data: destroying the terminal gains threat, and stops Transmission Received
  out = M.notify(ms, {on='destroyed', object='terminal', round=2})
  eq(ids(out.events), 'the-data'); eq(out.events[1].effects[1].amount, 3)
  eq(ids(M.notify(ms, {on='endOfRound', round=4}).events), '', 'no transmission once the terminal is down')
  -- The Prisoner, by attacking the Cell door: the captive turns Rebel; the Imperial player picks
  out = M.notify(ms, {on='destroyed', object='cell-door', round=5})
  eq(ids(out.events), 'the-prisoner'); eq(find(out.events[1].effects, 'switchSide').to, 'rebel')
  yes(ms.rules['captive-escape'], 'the captive may escape now'); yes(ms.rules['captive-ally'])
  eq(#out.choices, 1); eq(out.choices[1].by, 'imperial'); eq(ids(out.choices[1].options), 'bleeding threat')
  local got = M.choose(ms, out.choices[1].ref, 'bleeding'); eq(got.effects[1].condition, 'bleeding'); eq(got.effects[1].target, 'captive')
  -- the captive escapes: the Rebels win, with the terminal's extra credits
  out = M.notify(ms, {on='escaped', named='captive', round=6})
  eq(out.ending.id, 'captive-escapes'); eq(out.ending.winner, 'rebel')
  eq(out.ending.effects[1].card, 'Incoming'); eq(out.ending.effects[2].heroes, 1)
  eq(kinds(out.ending.rewards), 'xp credits influence credits', 'the terminal fell: 100 more credits, no extra influence')

  -- Transmission Received at the end of round 4: red points, doors, terminal gone, both events forced
  ms = M.new(m)
  eq(ids(M.notify(ms, {on='endOfRound', round=3}).events), '')
  out = M.notify(ms, {on='endOfRound', round=4})
  eq(ids(out.events), 'transmission-received well-guarded the-prisoner', 'the transmission forces the other two')
  yes(ms.points['red-1']); yes(ms.points['red-2']); yes(ms.doors['cell-door'].open); yes(ms.doors['data-center-east'].open)
  yes(ms.tokens.terminal.removed, 'the terminal is discarded'); no(ms.rules['attack-terminal'])
  eq(#out.choices, 1); got = M.choose(ms, out.choices[1].ref, 'threat'); eq(got.effects[1].amount, 3)
  eq(ids(M.notify(ms, {on='doorOpened', door='cell-door', round=5}).events), '', 'the prisoner is freed once')
  eq(ids(M.notify(ms, {on='destroyed', object='terminal', round=5}).events), '', 'nothing left to destroy')
  -- the captive is defeated: the Empire wins; the terminal stood, so the Empire takes the extra influence
  out = M.notify(ms, {on='defeated', named='captive', round=6})
  eq(out.ending.id, 'captive-lost'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Drawn In'); eq(out.ending.effects[2].imperial, 1)
  eq(kinds(out.ending.rewards), 'xp credits influence influence')

  -- every hero wounded ends it too; the Prisoner by opening the door with a test
  ms = M.new(m)
  eq(ids(M.notify(ms, {on='doorOpened', door='cell-door', round=1}).events), 'the-prisoner')
  eq(M.notify(ms, {on='heroesWounded', round=2}).ending.id, 'heroes-wounded', 'the briefing\'s own ending')
end

-- Fly Solo -----------------------------------------------------------------------------------------------------------
do
  local m, grid = sound('fly-solo')
  local s = m.setup
  eq(list(s.initial), 'probeDroid stormtrooper stormtrooper trandoshan'); eq(list(s.reserved), 'ig88 officerElite stormtrooperElite')
  eq(list(s.allies.barred), 'han', 'the heroes cannot bring Han')
  eq(#M.squaresFor(m, {area='back-room'}, grid), 16); eq(list(M.squaresFor(m, {area='storage-closet'}, grid)), '9,14 9,15')
  eq(list(M.squaresFor(m, {point='blue'}, grid)), '2,14')
  local st = engine(m, grid, {5, 7})
  yes(st.figures['stormtrooper-extra-1-3'], 'the second Stormtrooper group stands on the map'); yes(st.groups.trandoshan)
  eq(st.allow['back-room-door'], false, 'the Back Room door is locked')

  -- Strange Patrons: the heroes open the door, then Time to Run at once
  local ms = M.new(m)
  eq(ids(M.notify(ms, {on='endOfRound', round=2}).events), '')
  local out = M.notify(ms, {on='doorOpened', door='back-room-door', by='hero', round=3})
  eq(ids(out.events), 'strange-patrons time-to-run')
  local fx = out.events[1].effects
  eq(fx[1].group, 'stormtrooperElite'); yes(fx[1].exhausted); eq(fx[2].group, 'officerElite'); yes(fx[2].exhausted)
  eq(fx[3].figure, 'han'); eq(fx[3].to.area, 'storage-closet'); yes(fx[3].exhausted)
  fx = out.events[2].effects
  eq(fx[1].group, 'ig88'); yes(fx[1].to.entrance); yes(ms.rules['han-escape']); yes(ms.rules['han-ally'])
  eq(ids(out.choices[1].options), 'ig88-moves threat')
  local got = M.choose(ms, out.choices[1].ref, 'ig88-moves'); eq(got.effects[1].figure, 'ig88')
  eq(ids(M.notify(ms, {on='endOfRound', round=3}).events), '', 'no Daring Escape once the door is open')
  eq(ids(M.notify(ms, {on='deployed', named='han', round=3}).events), '', 'Time to Run happens once')
  out = M.notify(ms, {on='escaped', named='han', round=5})
  eq(out.ending.id, 'han-escapes'); eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].card, 'Incoming')
  eq(kinds(out.ending.rewards), 'xp credits influence credits', 'no Daring Escape: 100 more credits')

  -- Daring Escape at the end of round 3: the door opens without Strange Patrons
  ms = M.new(m)
  out = M.notify(ms, {on='endOfRound', round=3})
  eq(ids(out.events), 'daring-escape time-to-run')
  fx = out.events[1].effects
  eq(fx[1].kind, 'openDoor'); yes(ms.doors['back-room-door'].open)
  eq(fx[2].group, 'stormtrooperElite'); eq(fx[2].damage, 2); eq(fx[3].figure, 'han'); eq(fx[3].to.point, 'blue'); eq(fx[3].damage, 4)
  eq(fx[4].amount, 4)
  got = M.choose(ms, out.choices[1].ref, 'threat'); eq(got.effects[1].amount, 4)
  eq(ids(M.notify(ms, {on='doorOpened', door='back-room-door', round=4}).events), '', 'Strange Patrons does not follow')
  eq(M.notify(ms, {on='heroesWounded', round=4}).ending, nil, 'no ending for wounded heroes is printed')
  out = M.notify(ms, {on='defeated', named='han', round=5})
  eq(out.ending.id, 'han-defeated'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Drawn In'); eq(out.ending.effects[2].imperial, 1)
  eq(kinds(out.ending.rewards), 'xp credits influence influence', 'Daring Escape happened: the Empire takes 1 more influence')
end

-- Incoming -----------------------------------------------------------------------------------------------------------
do
  local m, grid = sound('incoming')
  local s = m.setup
  eq(list(s.initial), 'stormtrooper trandoshan'); eq(list(s.reserved), 'officer officerElite stormtrooperElite')
  eq(#M.squaresFor(m, {area='corridor'}, grid), 14, 'the Corridor tile')
  eq(list(s.terminalColours), 'yellow yellow other other')
  local st = engine(m, grid, {6, 17})
  yes(st.groups.trandoshan, 'the Trandoshan Hunters stand on the map')
  -- the building is entered only through the jungle path into the Corridor
  local loaded = IAMap.load(grid)
  eq(IAMap.edge(loaded, 4, 12, 4, 11), 'wall'); eq(IAMap.edge(loaded, 5, 12, 5, 11), nil)

  local ms = M.new(m)
  no(ms.rules['rubble-terrain'], 'no rubble before the Corridor'); no(ms.rules['blast-door'])
  eq(ids(M.notify(ms, {on='endOfRound', round=1}).events), '', 'no shelling before Bombardment')
  eq(ids(M.notify(ms, {on='entered', area='corridor', side='imperial', round=2}).events), '', 'an Imperial figure does not count')
  local out = M.notify(ms, {on='entered', area='corridor', side='rebel', round=2})
  eq(ids(out.events), 'bombardment'); yes(ms.rules['rubble-terrain']); yes(ms.rules['rubble-deployment'])
  eq(count(out.events[1].effects, 'instruction'), 1, 'one bombardment at once'); eq(ms.counters.bombardments, 1)
  -- the end of that round: shelling and Pursuit
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'shelling pursuit'); eq(ms.counters.bombardments, 2)
  local fx = out.events[2].effects
  eq(fx[1].group, 'stormtrooperElite'); eq(fx[2].group, 'officerElite'); eq(fx[3].group, 'officer'); eq(list(fx[1].to.points), 'green-1 green-2 red')
  out = M.notify(ms, {on='endOfRound', round=3}); eq(ids(out.events), 'shelling', 'shelling every round, Pursuit once')
  -- terminals: a non-yellow one does nothing; the first yellow is Schematics, the second Hidden Passage
  eq(ids(M.notify(ms, {on='tokenRevealed', token='terminal-1', kind='terminal', colour='red', round=4}).events), '')
  out = M.notify(ms, {on='tokenRevealed', token='terminal-2', kind='terminal', colour='yellow', round=4})
  eq(ids(out.events), 'schematics'); eq(ms.counters.bombardments, 4)
  out = M.notify(ms, {on='tokenRevealed', token='terminal-4', kind='terminal', colour='yellow', round=4})
  eq(ids(out.events), 'hidden-passage'); eq(find(out.events[1].effects, 'placeToken').at, '6,6', 'the blast door on the red point')
  eq(ms.tokens['blast-door'].at, '6,6'); yes(ms.rules['blast-door'])
  eq(M.notify(ms, {on='interacted', target='blast-door', result='fail', round=5}).ending, nil, 'a failed test opens nothing')
  out = M.notify(ms, {on='interacted', target='blast-door', result='pass', round=5})
  eq(out.ending.id, 'passage-opened'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'missionCard xp credits', 'opened by the end of round 5: 100 more credits')
  eq(out.ending.effects[1].card, 'Chain of Command'); eq(kinds(out.ending.rewards), 'xp credits influence')

  -- opened in round 6: the Empire takes the influence instead
  ms = M.new(m)
  M.notify(ms, {on='tokenRevealed', token='terminal-2', kind='terminal', colour='yellow', round=5})
  eq(M.notify(ms, {on='tokenRevealed', token='terminal-4', kind='terminal', colour='yellow', round=6}).revealed[1].id, 'passage-opened')
  out = M.notify(ms, {on='interacted', target='blast-door', result='pass', round=6})
  eq(kinds(out.ending.effects), 'missionCard xp influence')

  -- round 7 ends: the Empire wins and Captured is played next
  ms = M.new(m)
  for r=1,6 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil) end
  out = M.notify(ms, {on='endOfRound', round=7})
  eq(out.ending.id, 'outlasted'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'The Source')
  eq(find(out.ending.effects, 'forcedMission').mission, 'captured'); eq(find(out.ending.effects, 'xp').imperial, 1)
  ms = M.new(m)
  eq(M.notify(ms, {on='heroesWounded', round=3}).ending.id, 'outlasted', 'every hero wounded')
end

end)
if not ok then io.stderr:write(tostring(err)..'\n'); os.exit(1) end
print('Imperial Assault story b tests passed')
