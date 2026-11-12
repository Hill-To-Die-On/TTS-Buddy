-- Breaking Point (Core campaign, agenda mission Retaliation): a defence mission. Its grid (maps/breaking-point.lua)
-- and mission (missions/breaking-point.lua), checked against each other, set up in the tactics engine and played
-- through every event and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local B, grid = K.load('breaking-point')
local CACHES = {'cache-yellow-1', 'cache-yellow-2', 'cache-green-1', 'cache-green-2', 'cache-red-1', 'cache-red-2', 'cache-blue-1', 'cache-blue-2'}

do -- the grid: eight caches, four barricades, two green points
  K.checkGrid(grid)
  for _,id in ipairs(CACHES) do K.point(grid, id) end
  for i=1,4 do K.point(grid, 'barricade-'..i) end
  K.point(grid, 'green-south-west'); K.point(grid, 'green-south-east')
end

do -- the mission against its grid, and its agenda card
  eq(M.validate(B, T.UNITS), nil, 'a valid mission')
  eq(M.validate(B, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(B, grid)
  local s = B.setup
  eq(list(s.initial), '', 'no initial groups'); eq(list(s.reserved), 'royalGuard royalGuardChampion'); eq(s.open, 2)
  eq(s.heroes, 'anywhere', 'there is no entrance: Rebel figures start on any empty square')
  for _,p in ipairs(B.map.points) do yes(p.kind~='entrance', 'the mission names no entrance') end
  eq(B.agenda.set, 'Retaliation'); eq(B.agenda.influence, 3); eq(B.agenda.play, 'side'); eq(B.agenda.reward, 'Supply Deficit')
  local caches = 0
  for _,t in ipairs(B.tokens) do if t.kind=='cache' then caches = caches+1; eq(t.side, 'rebel') end end
  eq(caches, 8)
end

do -- the rules
  local c = M.rule(B, 'attack-caches'); eq(c.by, 'imperial'); eq(c.health.threatLevel, 2); eq(c.defencePer, 'adjacent rebel figure')
  local bar = M.rule(B, 'barricades'); eq(bar.as, 'impassable'); eq(#bar.tokens, 4)
  local d = M.rule(B, 'attack-doors'); eq(d.by, 'imperial'); eq(d.health, 5); eq(list(d.defence), 'black')
  eq(M.rule(B, 'door-no-block').side, 'rebel'); eq(M.rule(B, 'imperial-first').side, 'imperial')
  eq(M.rule(B, 'troopers').figure, 'rebelTrooper'); eq(M.rule(B, 'troopers').cost, 0, 'Rebel Troopers at no cost')
  eq(M.rule(B, 'rebels-anywhere').side, 'rebel')
  eq(M.rule(B, 'champion').active, false, 'the Champion acts after each hero once he arrives')
end

do -- the tactics engine sets it up; the Royal Guards deploy at a green point
  local s, skipped = K.tactics(B, grid)
  eq(list(skipped), '')
  yes(T.deploy(s, {id='royalGuard', unit='royalGuard', point='green-south-west'})); eq(T.check(s), nil)
end

do -- the Royal Guards at the start; Leave No Survivors at the end of round 1; Artillery Support once in rounds 2 to 4
  local ms = M.new(B)
  local out = M.notify(ms, {on='startOfRound', round=1})
  eq(K.fired(out), 'royal-guard-arrives')
  local g = out.events[1].effects[1]; eq(g.group, 'royalGuard'); eq(list(g.to.points), 'green-south-west green-south-east')
  out = M.notify(ms, {on='endOfRound', round=1})
  eq(K.fired(out), 'leave-no-survivors'); eq(out.events[1].effects[1].group, 'royalGuardChampion'); yes(ms.rules.champion)
  out = M.notify(ms, {on='endOfRound', round=2})
  eq(K.fired(out), 'artillery-support')
  local c = out.choices[1]; eq(c.by, 'imperial'); eq(K.ids(c.options), 'hold shell gas')
  M.choose(ms, c.ref, 'hold')
  out = M.notify(ms, {on='endOfRound', round=3})
  eq(K.fired(out), 'artillery-support', 'offered again after holding')
  local shell = M.choose(ms, out.choices[1].ref, 'shell')
  local roll = shell.effects[1]; eq(roll.kind, 'roll'); eq(list(roll.dice), 'red'); yes(ms.flags['artillery-used'])
  eq(K.fired(M.notify(ms, {on='endOfRound', round=4})), '', 'used once')
  ms = M.new(B)
  M.notify(ms, {on='endOfRound', round=1})
  for r=2,4 do local o = M.notify(ms, {on='endOfRound', round=r}); M.choose(ms, o.choices[1].ref, 'hold') end
  eq(K.fired(M.notify(ms, {on='endOfRound', round=5})), '', 'not after round 4')
  ms = M.new(B)
  M.notify(ms, {on='endOfRound', round=1})
  out = M.notify(ms, {on='endOfRound', round=2})
  local gas = M.choose(ms, out.choices[1].ref, 'gas')
  eq(gas.effects[1].kind, 'test'); eq(list(gas.effects[1].attributes), 'strength'); eq(gas.effects[1].fail[1].condition, 'stunned')
end

do -- endings: the Rebels hold to the end of round 5; five caches lost, or every hero wounded, is the Empire's
  local ms, out = K.play(B, {})
  for r=1,4 do out = M.notify(ms, {on='endOfRound', round=r}); for _,c in ipairs(out.choices) do M.choose(ms, c.ref, 'hold') end end
  eq(out.ending, nil)
  out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].kind, 'credits'); eq(out.ending.effects[1].perHero, 100)
  ms = M.new(B)
  for i=1,4 do eq(M.notify(ms, {on='destroyed', object=CACHES[i], kind='cache', round=2}).ending, nil, i..' caches lost') end
  out = M.notify(ms, {on='destroyed', object=CACHES[5], kind='cache', round=3})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Supply Deficit'); eq(out.ending.effects[1].to, 'imperial')
  ms = M.new(B)
  for i=1,5 do out = M.notify(ms, {on='destroyed', object='west-door', kind='door', round=2}) end
  eq(out.ending, nil, 'doors are not caches')
  ms, out = K.play(B, {{on='heroesWounded', round=2}}); eq(out.ending.winner, 'imperial')
end

print('Imperial Assault Breaking Point tests passed')
