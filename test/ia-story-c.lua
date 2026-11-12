-- Imperial Assault story missions, group c: Drawn In, Chain of Command and The Source (Core Campaign Guide pages 34
-- to 39), each checked against its grid, set up in the tactics engine, and driven through every event and ending.
-- Groups whose unit is still pending in IATactics.UNITS (IAMission.PENDING_UNITS) cannot be built by the engine, so
-- the setup tests leave them out; so is The Source's captured officer, a neutral figure the engine has no side for.
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs({'drawn-in', 'chain-of-command', 'the-source'}) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
for _,id in ipairs({'drawn-in', 'chain-of-command', 'the-source'}) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
local M, T = IAMission, IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return list(o) end
local function kinds(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.kind end return list(o) end
local function find(xs, kind) for _,x in ipairs(xs or {}) do if x.kind==kind then return x end end end
local function count(xs, kind) local n = 0 for _,x in ipairs(xs or {}) do if x.kind==kind then n = n+1 end end return n end
local pending = {}
for _,u in ipairs(M.PENDING_UNITS) do pending[u] = true end

-- Builds the tactics state for a mission: one hero at the entrance, and every initial group at its starting squares
-- (extra lists groups of a unit that appears twice), leaving out pending units and the units named in skip.
local function engine(m, grid, extra, skip, allow)
  local entrance
  for _,p in ipairs(grid.points) do if p.kind=='entrance' then entrance = p.at end end
  local ex, ey = entrance:match('(%d+),(%d+)')
  local groups = {{id='heroes', side='rebel', unit='fenn', figures={{id='fenn', at={tonumber(ex), tonumber(ey)}}}}}
  local function add(gid, unit, squares)
    local figs = {}
    for i,at in ipairs(squares) do local x, y = at:match('(%d+),(%d+)'); figs[i] = {id=gid..'-'..i, at={tonumber(x), tonumber(y)}} end
    groups[#groups+1] = {id=gid, side='imperial', unit=unit, figures=figs}
  end
  local seen = {}
  for _,unit in ipairs(m.setup.initial) do
    if not pending[unit] and not (skip or {})[unit] and not seen[unit] then
      seen[unit] = true
      yes(m.setup.positions[unit], unit..' has starting squares')
      for gi,squares in ipairs(IAMission.positionGroups(m.setup.positions[unit])) do add(gi==1 and unit or unit..'-'..gi, unit, squares) end
    end
  end
  for unit,squares in pairs(extra or {}) do add(unit..'-2', unit, squares) end
  return T.new{map=grid, threat=m.setup.threat, threatLevel=m.setup.threatLevel, groups=groups, allow=allow}
end

-- The fengari runner exits 0 when a script errors, so the tests run inside run() and a failure exits 1.
local function run()
do -- the story links agree with the campaign structure
  local c = IACampaigns.core.missions
  eq(c['drawn-in'].next.rebel, 'chain-of-command'); eq(c['drawn-in'].next.imperial, 'the-source'); eq(c['drawn-in'].forced.imperial, 'captured')
  for _,id in ipairs({'chain-of-command', 'the-source'}) do
    eq(c[id].next.rebel, 'last-stand', id..' rebel'); eq(c[id].next.imperial, 'desperate-hour', id..' imperial')
  end
end

-- Drawn In ---------------------------------------------------------------------------------------------------------
local D, DG = IAMissions['drawn-in'], IAMap.maps['drawn-in']
do -- checked against its grid
  eq(M.validate(D, T.UNITS), nil, 'Drawn In is a valid mission')
  eq(M.validate(D, T.UNITS, DG), nil, 'Drawn In agrees with its grid')
  eq(list(D.setup.initial), 'eweb officerElite stormtrooper stormtrooper'); eq(list(D.setup.reserved), 'royalGuardChampion')
  eq(D.setup.open, 4); eq(list(D.setup.openExclude), 'hunter')
  local doors = {}
  for _,o in ipairs(D.map.objects) do if o.kind=='door' then doors[#doors+1] = o.id..':'..o.locked end end
  eq(list(doors), 'door-west:rebel door-east:rebel door-hub-west:rebel door-hub-east:rebel', 'FAQ: four doors locked to Rebel figures')
  local r = M.rule(D, 'open-door'); eq(r.by, 'rebel', 'FAQ: any Rebel figure opens a door'); eq(list(r.test.attributes), 'strength tech'); eq(r.test.successes, 1)
  r = M.rule(D, 'power-stations'); eq(r.health, 8); eq(list(r.defence), 'black')
  eq(M.rule(D, 'captured-not-withdrawn').kind, 'incapacitate')
  eq(#M.squaresFor(D, {points={'green-1', 'green-2', 'green-3', 'green-4'}}, DG), 4)
end

do -- set up in the tactics engine (the Royal Guard Champion is pending, and reserved anyway)
  local s = engine(D, DG)
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['stormtrooper-2-3'].x, 7); eq(s.figures['stormtrooper-2-3'].y, 6, 'the second Stormtrooper group')
  eq(s.figures['eweb-1'].x, 6); eq(s.figures['officerElite-1'].y, 14)
  yes(T.deploy(s, {id='reinforce', unit='stormtrooper', point='green-3', ready=true}), 'a group can deploy at a green point')
end

do -- Subdue every round; Arrival at the second station; Raise the Alarms at round 5 and 3 threat a round after
  local ms = M.new(D)
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(ids(out.events), 'subdue'); eq(#out.choices, 2, 'one option, then an optional second')
  local first, extra = out.choices[1], out.choices[2]
  eq(ids(first.options), 'door crate troopers champion'); eq(ids(extra.options), 'no-extra extra-door extra-crate extra-troopers extra-champion')
  local got = M.choose(ms, first.ref, 'crate')
  eq(kinds(got.effects), 'threat heal'); eq(got.effects[1].amount, -1, 'the crate option costs 1 threat'); eq(got.effects[2].within, 3)
  got = M.choose(ms, extra.ref, 'extra-door')
  eq(kinds(got.effects), 'threat instruction'); eq(got.effects[1].amount, -1, 'the second option costs 1 threat more')
  out = M.notify(ms, {on='endOfRound', round=2})
  got = M.choose(ms, out.choices[1].ref, 'door'); eq(kinds(got.effects), 'instruction', 'the door option is free')
  got = M.choose(ms, out.choices[2].ref, 'no-extra'); eq(#got.effects, 0)
  got = M.choose(ms, out.choices[1].ref, 'troopers'); no(got, 'each choice is answered once')
  out = M.notify(ms, {on='endOfRound', round=3})
  got = M.choose(ms, out.choices[1].ref, 'champion'); eq(#got.effects, 0, 'the Champion is not on the map yet')
  got = M.choose(ms, out.choices[2].ref, 'extra-troopers'); eq(got.effects[1].amount, -2, '1 threat and the option\'s own 1')

  out = M.notify(ms, {on='destroyed', object='terminal-1', kind='terminal', round=4})
  eq(ids(out.events), 'station-down'); eq(ms.counters.stations, 1)
  out = M.notify(ms, {on='destroyed', object='terminal-2', kind='terminal', round=4})
  eq(ids(out.events), 'station-down arrival', 'the second station brings the Champion')
  local dep = out.events[2].effects[1]
  eq(dep.kind, 'deploy'); eq(dep.group, 'royalGuardChampion'); eq(dep.to.choice, 'imperial')
  out = M.notify(ms, {on='endOfRound', round=4})
  got = M.choose(ms, out.choices[1].ref, 'champion')
  eq(kinds(got.effects), 'threat interrupt'); eq(got.effects[1].amount, -2); eq(got.effects[2].figure, 'royalGuardChampion')
  got = M.choose(ms, out.choices[2].ref, 'extra-champion'); eq(got.effects[1].amount, -3)

  out = M.notify(ms, {on='endOfRound', round=5})
  eq(ids(out.events), 'subdue raise-the-alarms'); yes(ms.rules.alarms, 'the alarm rule is on')
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(ids(out.events), 'subdue alarm-threat'); eq(out.events[2].effects[1].amount, 3)
  out = M.notify(ms, {on='endOfRound', round=7}); eq(ids(out.events), 'subdue alarm-threat', 'every round from then on')
  no(M.notify(ms, {on='destroyed', object='terminal-3', kind='terminal', round=8}).events[2], 'Arrival happens once')
end

do -- endings: departure needs all four stations; extra credits only without the alarms; Captured is forced
  local ms = M.new(D)
  for i=1,3 do M.notify(ms, {on='destroyed', object='terminal-'..i, kind='terminal', round=3}) end
  eq(M.notify(ms, {on='heroesAt', target='entrance', round=3}).ending, nil, 'three stations are not enough')
  M.notify(ms, {on='destroyed', object='terminal-4', kind='terminal', round=4})
  local out = M.notify(ms, {on='heroesAt', target='entrance', round=4})
  eq(out.ending.id, 'departed'); eq(out.ending.winner, 'rebel')
  eq(kinds(out.ending.effects), 'missionCard xp credits', 'no alarms: 100 credits per hero more')
  eq(out.ending.effects[1].card, 'Chain of Command'); eq(out.ending.effects[2].heroes, 1)
  eq(kinds(out.ending.rewards), 'xp credits influence')

  ms = M.new(D)
  for r=1,5 do M.notify(ms, {on='endOfRound', round=r}) end
  for i=1,4 do M.notify(ms, {on='destroyed', object='terminal-'..i, kind='terminal', round=6}) end
  out = M.notify(ms, {on='heroesAt', target='entrance', round=6})
  eq(kinds(out.ending.effects), 'missionCard xp influence', 'after the alarms the Imperial player gains 1 influence instead')

  ms = M.new(D)
  out = M.notify(ms, {on='heroesWounded', round=3})
  eq(out.ending.id, 'wounded'); eq(out.ending.winner, 'imperial')
  eq(out.ending.effects[1].card, 'The Source'); eq(out.ending.effects[2].imperial, 1)
  eq(find(out.ending.effects, 'forcedMission').mission, 'captured', 'Captured is played next')
  eq(count(out.ending.effects, 'influence'), 1)
end

-- Chain of Command -------------------------------------------------------------------------------------------------
local C, CG = IAMissions['chain-of-command'], IAMap.maps['chain-of-command']
do -- checked against its grid
  eq(M.validate(C, T.UNITS), nil, 'Chain of Command is a valid mission')
  eq(M.validate(C, T.UNITS, CG), nil, 'Chain of Command agrees with its grid')
  eq(list(C.setup.reserved), 'weiss'); eq(M.unitIds(T.UNITS).weiss, 'pending', 'General Weiss is still pending')
  eq(C.setup.open, 2); eq(list(C.setup.openExclude), 'hunter')
  local r = M.rule(C, 'open-door'); eq(r.by, 'rebel', 'FAQ: any Rebel figure'); eq(r.test.successes, 2, 'two successes, Strength or Tech')
  eq(M.rule(C, 'door-locked').to, 'rebel')
  r = M.rule(C, 'weiss-bonuses'); eq(r.mods.health, 6); eq(r.mods.speed, 1)
  eq(#M.squaresFor(C, {area='hangar'}, CG), 36); eq(list(CG.redPoints), '8,7 9,7 8,8 9,8')
  eq(#M.squaresFor(C, {area='operations-room'}, CG), 9)
end

do -- set up in the tactics engine; the AT-ST's footprint is the shaft, which only a Massive figure may stand on
  local s = engine(C, CG)
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.figures['officerElite-1'].x, 2, 'Weiss in the Operations Room')
  -- General Weiss's unit is pending; the Core AT-ST stands in for its base on the red points.
  T.addGroup(s, {id='walker', side='imperial', unit='atst', figures={{id='walker-1', at={8, 7}}}})
  eq(T.check(s), nil, 'a Massive 2 by 2 base fits the four red points')
end

do -- Vulnerable at the end of round 2, Invulnerable when Weiss boards, terminals raising threat
  local ms = M.new(C)
  local out = M.notify(ms, {on='interacted', target='terminal-1', kind='terminal', side='imperial', round=1})
  eq(ids(out.events), 'terminal-used'); eq(out.events[1].effects[1].amount, 2)
  eq(ids(M.notify(ms, {on='interacted', target='terminal-2', kind='terminal', side='imperial', round=1}).events), 'terminal-used')
  eq(#M.notify(ms, {on='interacted', target='terminal-2', kind='terminal', side='rebel', round=1}).events, 0, 'only Imperial use counts')
  eq(#M.notify(ms, {on='endOfRound', round=1}).events, 0)
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(ids(out.events), 'vulnerable')
  local fx = out.events[1].effects
  eq(fx[1].kind, 'deploy'); eq(fx[1].group, 'weiss'); eq(fx[1].to.area, 'hangar'); eq(list(fx[1].squares), '8,7 9,7 8,8 9,8')
  yes(ms.rules['inactive-atst'], 'the empty AT-ST may be boarded')
  eq(ids(out.choices[1].options), 'rally open-fire')
  local got = M.choose(ms, out.choices[1].ref, 'open-fire')
  eq(got.effects[1].kind, 'interrupt'); eq(list(got.effects[1].actions), 'attack attack')
  eq(M.notify(ms, {on='defeated', unit='weiss', round=3}).ending, nil, 'the empty walker falling does not end it')
  out = M.notify(ms, {on='interacted', target='general-weiss', figure='weiss-officer', round=3})
  eq(ids(out.events), 'invulnerable'); yes(ms.flags.aboard)
  no(ms.rules['inactive-atst']); yes(ms.rules['hangar-only']); yes(ms.rules['weiss-repair']); yes(ms.rules['weiss-armour'])
  eq(find(out.events[1].effects, 'heal').amount, 5)
  out = M.notify(ms, {on='defeated', named='general-weiss', round=5})
  eq(out.ending.id, 'weiss-defeated'); eq(kinds(out.ending.effects), 'missionCard xp influence', 'boarded first: influence, not credits')
  eq(out.ending.effects[1].card, 'Last Stand')

  ms = M.new(C)
  out = M.notify(ms, {on='endOfRound', round=2})
  got = M.choose(ms, out.choices[1].ref, 'rally'); eq(kinds(got.effects), 'heal instruction'); eq(got.effects[1].amount, 5)
  out = M.notify(ms, {on='defeated', named='weiss-officer', round=3})
  eq(out.ending.winner, 'rebel'); eq(kinds(out.ending.effects), 'missionCard xp credits', 'defeated on foot: 100 credits per hero more')
  eq(kinds(out.ending.rewards), 'xp credits influence')

  ms = M.new(C)
  out = M.notify(ms, {on='heroesWounded', round=4})
  eq(out.ending.id, 'wounded'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Desperate Hour')
  eq(out.ending.effects[2].imperial, 1); eq(kinds(out.ending.effects), 'missionCard xp influence')
end

-- The Source -------------------------------------------------------------------------------------------------------
local S, SG = IAMissions['the-source'], IAMap.maps['the-source']
do -- checked against its grid
  eq(M.validate(S, T.UNITS), nil, 'The Source is a valid mission')
  eq(M.validate(S, T.UNITS, SG), nil, 'The Source agrees with its grid')
  eq(list(S.setup.reserved), 'officer officer stormtrooper stormtrooperElite')
  eq(S.figures[1].side, 'neutral', 'the captured officer is neutral'); eq(S.setup.positions.officerElite[1], '13,11')
  eq(M.rule(S, 'doors-locked').to, 'all')
  eq(#M.squaresFor(S, {area='incinerator'}, SG), 16); eq(#M.squaresFor(S, {area='security-station'}, SG), 20)
  eq(#M.squaresFor(S, {area='junk-shop'}, SG), 14)
  local ms = M.new(S)
  yes(ms.points.green); no(ms.points.yellow); no(ms.points.red)
end

do -- set up in the tactics engine (the elite Nexu is pending; the captured officer is neutral)
  local s = engine(S, SG, nil, {officerElite=true}, M.rule(S, 'doors-locked').allow)
  eq(T.check(s), nil, 'a legal starting position')
  eq(s.allow['security-door'], false, 'the doors are locked to Imperial figures too')
  yes(T.deploy(s, {id='awaiting', unit='stormtrooper', point='yellow', ready=true}), 'troopers at the yellow point in the Incinerator')
end

do -- Opportune Moment every round; Awaiting Departure and On Board as the doors open, switching the points
  local ms = M.new(S)
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(ids(out.events), 'opportune-moment'); eq(ids(out.choices[1].options), 'nudge order rally strike')
  local got = M.choose(ms, out.choices[1].ref, 'strike'); eq(kinds(got.effects), 'threat interrupt'); eq(got.effects[1].amount, -1)
  out = M.notify(ms, {on='endOfRound', round=2})
  got = M.choose(ms, out.choices[1].ref, 'nudge'); eq(got.effects[1].figure, 'captured-officer')
  out = M.notify(ms, {on='doorOpened', door='junk-door', round=2}); eq(#out.events, 0, 'the Junk Shop door brings nobody')
  out = M.notify(ms, {on='doorOpened', door='inspection-door', round=3})
  eq(ids(out.events), 'awaiting-departure'); yes(ms.points.yellow); no(ms.points.green)
  local fx = out.events[1].effects
  eq(fx[3].group, 'stormtrooper'); eq(fx[3].to.area, 'incinerator'); eq(fx[4].group, 'officer'); eq(fx[4].to.area, 'incinerator')
  out = M.notify(ms, {on='doorOpened', door='security-door', round=4})
  eq(ids(out.events), 'on-board'); yes(ms.points.red); no(ms.points.yellow)
  fx = out.events[1].effects
  eq(fx[3].group, 'stormtrooperElite'); eq(fx[3].to.area, 'security-station'); eq(fx[4].group, 'officer'); eq(fx[4].to.near, 'terminal-1')
  eq(#M.notify(ms, {on='doorOpened', door='security-door', round=5}).events, 0, 'once')
  out = M.notify(ms, {on='secured', target='terminal-1', round=6})
  eq(out.ending.id, 'terminal-secured'); eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].card, 'Last Stand')
  eq(kinds(out.ending.effects), 'missionCard xp credits', 'secured by round 6: 100 credits per hero more')
end

do -- the other endings and their extras
  local ms = M.new(S)
  local out = M.notify(ms, {on='secured', target='terminal-1', round=7})
  eq(kinds(out.ending.effects), 'missionCard xp', 'too late for the credits')

  ms = M.new(S)
  out = M.notify(ms, {on='interacted', target='captured-officer', side='imperial', round=3})
  eq(out.ending.id, 'officer-freed'); eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Desperate Hour')
  eq(kinds(out.ending.effects), 'missionCard xp influence', 'freed before the Security Station door: 1 influence more')
  eq(kinds(out.ending.rewards), 'xp credits influence')

  ms = M.new(S)
  M.notify(ms, {on='doorOpened', door='security-door', round=3})
  eq(M.notify(ms, {on='interacted', target='captured-officer', side='rebel', round=3}).ending, nil, 'leading him is not freeing him')
  out = M.notify(ms, {on='interacted', target='captured-officer', side='imperial', round=4})
  eq(kinds(out.ending.effects), 'missionCard xp', 'freed after that door: no extra influence')

  ms = M.new(S)
  for r=1,7 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil, 'round '..r) end
  out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending.id, 'held'); eq(out.ending.winner, 'imperial')

  ms = M.new(S)
  out = M.notify(ms, {on='heroesWounded', round=2}); eq(out.ending.id, 'held'); eq(out.ending.effects[2].imperial, 1)
end

do -- the stories are short, one for each moment
  for _,m in ipairs({D, C, S}) do
    for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(m.story[k] and #m.story[k]<220, m.id..': a short '..k) end
  end
end

end

local ok, why = xpcall(run, debug.traceback)
if not ok then io.stderr:write(tostring(why)..'\n'); os.exit(1) end
print('Imperial Assault story c tests passed')
