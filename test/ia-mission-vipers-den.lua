-- Viper's Den (Core campaign, grey side mission): its grid (maps/vipers-den.lua) and its mission
-- (missions/vipers-den.lua), checked against each other, set up in the tactics engine and played through every event
-- and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, list = K.eq, K.yes, K.list
local V, grid = K.load('vipers-den')

do -- the grid
  local map, squares = K.checkGrid(grid)
  eq(map.w, 16); eq(map.h, 10); eq(squares, 97, 'squares a figure can enter')
  eq(IAMap.square(map, 9, 5), 'blocking', 'the wrecked droid')
  eq(IAMap.edge(map, 6, 1, 7, 1), 'door:north-door'); eq(IAMap.edge(map, 6, 2, 7, 2), 'door:north-door', 'two squares wide')
  eq(IAMap.edge(map, 5, 10, 6, 10), 'door:south-door')
  eq(IAMap.edge(map, 3, 6, 4, 6), 'blocked'); eq(IAMap.edge(map, 4, 6, 4, 7), 'blocked', 'the west room partition')
  eq(IAMap.edge(map, 4, 4, 4, 5), nil, 'the two west rooms join openly')
  eq(IAMap.reachable(map, 15, 9)['4,5'], nil, 'the memory core is behind a door')
  yes(IAMap.reachable(map, 15, 9, {open={['south-door']=true}})['4,5'], 'and in reach once the south door opens')
end

do -- the mission, and the mission against its grid
  eq(M.validate(V, T.UNITS), nil, 'a valid mission')
  eq(M.validate(V, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(V, grid)
  local s = V.setup
  eq(list(s.initial), 'eweb stormtrooper trandoshan'); eq(list(s.reserved), 'officerElite stormtrooper'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2, 'the Empire gains twice the threat level'); yes(s.optionalDeployment)
  eq(list(s.positions.stormtrooper), '9,3 10,5 7,6')
  local broken = K.copy(V); broken.endings = {broken.endings[1]}
  yes(M.validate(broken, T.UNITS), 'an ending for each side')
  broken = K.copy(V); broken.setup.positions.eweb = {'9,5'}
  yes(M.validate(broken, T.UNITS, grid), 'the E-Web cannot start in the wrecked droid')
end

do -- the rules that hold all mission
  local carry = M.rule(V, 'memory-core'); eq(carry.kind, 'carry'); eq(carry.by, 'any', 'either side may carry the core')
  local escape = M.rule(V, 'escape-with-core'); eq(escape.via, 'entrance'); eq(escape.carrying, 'memory-core')
  local doors = M.rule(V, 'attack-doors'); eq(doors.health, 8); eq(#doors.defence, 0, 'no defence dice'); eq(doors.by, 'any')
  eq(M.rule(V, 'doors-locked').to, 'all')
end

do -- the tactics engine sets the mission up; the reserves come in at the yellow point
  local s, skipped = K.tactics(V, grid)
  eq(list(skipped), '', 'every initial group is in the tactics engine, the Trandoshan Hunters too')
  eq(s.figures['trandoshan-1'].x, 7); eq(s.figures['trandoshan-2'].y, 10, 'the Hunters on their starting squares')
  eq(s.allow['north-door'], false); eq(s.allow['south-door'], false, 'both doors locked to everyone')
  yes(T.deploy(s, {id='officerElite', unit='officerElite', point='yellow'}), 'the elite officer deploys')
  eq(s.figures['officerElite-1'].x, 1); eq(s.figures['officerElite-1'].y, 9)
  yes(T.deploy(s, {id='reserve-troopers', unit='stormtrooper', point='yellow'}), 'and the reserved troopers beside him')
  K.eq(T.check(s), nil, 'still a legal position')
end

do -- Find the Droid: the first door to open, either one, brings the reserves; only once
  local ms = M.new(V)
  eq(K.fired(M.notify(ms, {on='endOfRound', round=1})), '', 'nothing while the doors hold')
  local out = M.notify(ms, {on='doorOpened', door='south-door', round=2})
  eq(K.fired(out), 'find-the-droid')
  local fx = out.events[1].effects
  eq(fx[1].group, 'officerElite'); eq(fx[1].to.point, 'yellow'); eq(fx[2].group, 'stormtrooper'); eq(fx[2].to.point, 'yellow')
  eq(K.fired(M.notify(ms, {on='doorOpened', door='north-door', round=3})), '', 'once only')
  ms = M.new(V)
  eq(K.fired(M.notify(ms, {on='doorOpened', door='north-door', round=1})), 'find-the-droid', 'the north door too')
end

do -- endings: whoever leaves with the memory core wins; every hero wounded is the Empire's
  local ms, out = K.play(V, {{on='endOfRound', round=1}, {on='tokenTaken', token='memory-core', side='rebel', round=2},
    {on='escaped', side='rebel', figure='fenn', round=4}})
  eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'core-recovered')
  eq(out.ending.effects[1].kind, 'rewardCard'); eq(out.ending.effects[1].card, 'Rebel Recon')
  eq(#out.ending.rewards, 3, 'the additional rewards come with any ending')
  yes(ms.over)

  ms, out = K.play(V, {{on='tokenTaken', token='memory-core', side='imperial', round=3}, {on='escaped', side='imperial', figure='trandoshan-1', round=5}})
  eq(out.ending.winner, 'imperial'); eq(out.ending.id, 'core-taken')
  eq(out.ending.effects[1].kind, 'influence'); eq(out.ending.effects[1].amount, 2)

  ms, out = K.play(V, {{on='heroesWounded', round=6}})
  eq(out.ending.winner, 'imperial', 'every hero wounded')

  ms, out = K.play(V, {})
  for r=1,12 do out = M.notify(ms, {on='endOfRound', round=r}) end
  eq(out.ending, nil, 'no round limit')
end

print('Imperial Assault Viper\'s Den tests passed')
