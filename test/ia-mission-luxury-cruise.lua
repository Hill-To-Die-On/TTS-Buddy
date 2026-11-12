-- Luxury Cruise (Core campaign, grey side mission, with the FAQ's correction): its grid (maps/luxury-cruise.lua) and
-- mission (missions/luxury-cruise.lua), checked against each other, set up in the tactics engine and played through
-- every event and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local L, grid = K.load('luxury-cruise')
local TERMINALS = {'terminal-north', 'terminal-north-west', 'terminal-centre', 'terminal-east', 'terminal-south-west'}
local DOORS = {'west-door', 'north-door', 'east-door', 'closet-door'}

do -- the grid: five terminals and four doors, all indoors
  local map = K.checkGrid(grid)
  for _,id in ipairs(TERMINALS) do K.point(grid, id) end
  for _,id in ipairs(DOORS) do yes(map.doors[id], 'door '..id) end
  eq(#IAMap.pointsOf(map, 'deployment'), 1, 'one deployment point, the green one')
end

do -- the mission against its grid
  eq(M.validate(L, T.UNITS), nil, 'a valid mission')
  eq(M.validate(L, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(L, grid)
  local s = L.setup
  eq(list(s.initial), 'officer probeDroid stormtrooper stormtrooperElite'); eq(list(s.reserved), 'royalGuard'); eq(s.open, 3)
  eq(list(s.openExclude), 'hunter', 'no Hunters in the open groups')
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
end

do -- the rules, with the FAQ's correction: doors locked to Rebel figures, which open them with Strength or Tech
  local locked = M.rule(L, 'doors-locked'); eq(locked.to, 'rebel')
  for _,id in ipairs(DOORS) do eq(locked.allow[id].rebel, false, id..' is locked to Rebel figures') end
  local open = M.rule(L, 'open-doors'); eq(open.by, 'rebel', 'any Rebel figure, allies too (FAQ)')
  eq(list(open.test.attributes), 'strength tech')
  local secure = M.rule(L, 'secure-terminals'); eq(secure.kind, 'control'); eq(secure.side, 'rebel'); eq(secure.how, 'adjacent')
end

do -- the tactics engine sets it up
  local s, skipped = K.tactics(L, grid)
  eq(list(skipped), '', 'every initial group is in the tactics engine')
  eq(s.allow['west-door'].rebel, false, 'locked to the Rebels only')
  yes(T.deploy(s, {id='royalGuard', unit='royalGuard', point='green'}), 'the Royal Guards come in at the green point')
  eq(T.check(s), nil)
end

do -- Sound the Alarm every round: close a door of the Imperial player's choice, or a free attack
  local ms = M.new(L)
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(K.fired(out), 'sound-the-alarm')
  local c = out.choices[1]; eq(c.by, 'imperial'); eq(K.ids(c.options), 'close-a-door attack')
  local pick = M.choose(ms, c.ref, 'close-a-door')
  local doors = pick.choices[1]; eq(doors.by, 'imperial'); eq(K.ids(doors.options), 'close-west-door close-north-door close-east-door close-closet-door')
  local shut = M.choose(ms, doors.ref, 'close-east-door')
  eq(shut.effects[1].kind, 'closeDoor'); eq(shut.effects[1].door, 'east-door')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(K.fired(out), 'sound-the-alarm secure-the-ship', 'the alarm again, and the Royal Guards at the end of round 2')
  local guard = out.events[2].effects[1]; eq(guard.group, 'royalGuard'); eq(guard.to.point, 'green')
  local attack = M.choose(ms, out.choices[1].ref, 'attack')
  eq(attack.effects[1].kind, 'interrupt'); eq(list(attack.effects[1].actions), 'attack')
  eq(K.fired(M.notify(ms, {on='endOfRound', round=3})), 'sound-the-alarm', 'the Royal Guards come once')
end

do -- Desperation each time a terminal is secured; all five secured is the Rebels' win
  local ms = M.new(L)
  for i,id in ipairs(TERMINALS) do
    local out = M.notify(ms, {on='secured', target=id, kind='terminal', side='rebel', round=i})
    eq(K.fired(out), 'desperation '..'secured-'..id)
    local threat
    for _,e in ipairs(out.events[1].effects) do if e.kind=='threat' then threat = M.amount(ms, e.amount) end end
    eq(threat, 2, 'threat rises by the threat level')
    yes(ms.tokens[id].removed, id..' is discarded')
    if i<5 then eq(out.ending, nil, i..' secured') else
      eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'ship-secured'); eq(out.ending.effects[1].card, 'Allied Operations')
    end
  end
  local s, out = K.play(L, {{on='heroesWounded', round=4}})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].amount, 2)
  s, out = K.play(L, {})
  for r=1,12 do out = M.notify(s, {on='endOfRound', round=r}) end
  eq(out.ending, nil, 'no round limit')
end

print('Imperial Assault Luxury Cruise tests passed')
