-- Means of Production (Core campaign, agenda mission Imperial Industry, with the FAQ's correction): its grid
-- (maps/means-of-production.lua) and mission (missions/means-of-production.lua), checked against each other, set up
-- in the tactics engine and played through every event, reactive defence and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local P, grid = K.load('means-of-production')

do -- the grid
  local map = K.checkGrid(grid)
  yes(grid.areas and grid.areas.hangar, 'the Hangar')
  eq(IAMap.areaOf(map, K.point(grid, 'yellow')), 'hangar', 'the yellow point is in the Hangar')
  local ex, ey = K.point(grid, 'entrance')
  local cx, cy = K.point(grid, 'data-core')
  no(IAMap.reachable(map, ex, ey)[cx..','..cy], 'the data core is behind doors')
  yes(IAMap.reachable(map, ex, ey, {doorsOpen=true})[cx..','..cy], 'and in reach with the doors open')
end

do -- the mission against its grid, and its agenda card
  eq(M.validate(P, T.UNITS), nil, 'a valid mission')
  eq(M.validate(P, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(P, grid)
  local s = P.setup
  eq(list(s.initial), 'probeDroid stormtrooper'); eq(list(s.reserved), 'eweb'); eq(s.open, 3)
  eq(P.agenda.set, 'Imperial Industry'); eq(P.agenda.influence, 3); eq(P.agenda.play, 'side'); eq(P.agenda.reward, 'Imperial Industry')
end

do -- the rules, with the FAQ's correction: any Rebel figure may attack a door
  local doors = M.rule(P, 'attack-doors'); eq(doors.by, 'rebel'); eq(list(doors.defence), 'black')
  eq(M.amount(M.new(P), doors.health), 4, 'twice the threat level')
  eq(M.rule(P, 'destroy-core').target, 'data-core')
end

do -- the tactics engine sets it up; the E-Web can come in at the yellow point
  local s, skipped = K.tactics(P, grid)
  eq(list(skipped), '')
  yes(T.deploy(s, {id='eweb', unit='eweb', point='yellow'})); eq(T.check(s), nil)
end

-- Places one reactive defence token: the token option, then the door, and returns the effects of the door choice.
local function place(ms, choice, token, door)
  local picked = assert(M.choose(ms, choice.ref, token))
  local doors = picked.choices[1]
  eq(K.ids(doors.options), 'hangar-north-door core-door hangar-east-door', 'any door')
  return assert(M.choose(ms, doors.ref, door))
end

do -- Reactive Defences at the end of each round: eight tokens, two of each colour, each used once
  local ms = M.new(P)
  local out = M.notify(ms, {on='endOfRound', round=1})
  eq(K.fired(out), 'reactive-defences')
  local c = out.choices[1]; eq(c.by, 'imperial')
  eq(K.ids(c.options), 'blue-1 blue-2 red-1 red-2 green-1 green-2 yellow-1 yellow-2')
  place(ms, c, 'blue-1', 'core-door')
  eq(ms.health['core-door'], 8, 'a blue token: twice the threat level more health')
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(#out.choices[1].options, 7, 'that token is used')
  place(ms, out.choices[1], 'blue-2', 'core-door')
  eq(ms.health['core-door'], 12, 'two blue tokens on one door')
  out = M.notify(ms, {on='endOfRound', round=3})
  local green = place(ms, out.choices[1], 'green-1', 'hangar-east-door')
  yes(ms.flags['green-hangar-east-door'], 'the door bites back'); eq(green.effects[#green.effects].kind, 'setFlag')
  local burn = M.notify(ms, {on='doorAttacked', door='hangar-east-door', round=4})
  eq(burn.events[1].id, 'burn-hangar-east-door'); eq(burn.events[1].effects[1].amount, 2, 'the attacker suffers 2 damage')
  eq(#M.notify(ms, {on='doorAttacked', door='core-door', round=4}).events, 0, 'a door without a green token does not')
end

do -- Guarded: the first Hangar door to open; red and yellow tokens fire when their door opens
  local ms = M.new(P)
  local out = M.notify(ms, {on='endOfRound', round=1})
  place(ms, out.choices[1], 'red-1', 'hangar-east-door')
  out = M.notify(ms, {on='endOfRound', round=2})
  place(ms, out.choices[1], 'yellow-1', 'core-door')
  out = M.notify(ms, {on='doorOpened', door='hangar-east-door', round=3})
  eq(K.fired(out), 'guarded reactive-defences red-hangar-east-door', 'Guarded, a reactive defence at once, and the red token')
  yes(ms.points['red-west']); yes(ms.points['red-east'])
  local deploy
  for _,e in ipairs(out.events[1].effects) do if e.kind=='deploy' then deploy = e end end
  eq(deploy.group, 'eweb'); eq(deploy.to.point, 'yellow')
  eq(#out.choices, 1, 'the extra reactive defence to place')
  local threat = out.events[3].effects[1]; eq(threat.kind, 'threat'); eq(M.amount(ms, threat.amount), 2)
  eq(K.fired(M.notify(ms, {on='doorOpened', door='hangar-north-door', round=3})), '', 'Guarded comes once')
  out = M.notify(ms, {on='doorOpened', door='core-door', round=4})
  eq(K.fired(out), 'yellow-core-door')
  local test = out.events[1].effects[1]; eq(test.kind, 'test'); eq(list(test.attributes), 'strength')
  eq(test.fail[1].kind, 'condition'); eq(test.fail[1].condition, 'stunned')
  ms = M.new(P)
  eq(K.fired(M.notify(ms, {on='doorOpened', door='core-door', round=1})), '', 'the data core door is not a Hangar door')
end

do -- endings
  local ms, out = K.play(P, {{on='interacted', target='data-core', side='rebel', round=4}})
  eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].kind, 'credits'); eq(out.ending.effects[1].perHero, 100)
  eq(#out.ending.rewards, 3)
  ms, out = K.play(P, {})
  for r=1,4 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil) end
  out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Imperial Industry'); eq(out.ending.effects[1].to, 'imperial')
  ms, out = K.play(P, {{on='heroesWounded', round=2}}); eq(out.ending.winner, 'imperial')
end

print('Imperial Assault Means of Production tests passed')
