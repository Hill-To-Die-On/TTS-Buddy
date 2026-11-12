-- A Simple Task (Core campaign, grey side mission): its grid (maps/a-simple-task.lua) and mission
-- (missions/a-simple-task.lua), checked against each other, set up in the tactics engine and played through every
-- event and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local A, grid = K.load('a-simple-task')

do -- the grid: the formula lies in the Hangar, reached through the north-east door, then the Hangar door
  local map = K.checkGrid(grid)
  eq(map.w, 15); eq(map.h, 14)
  local ex, ey = K.point(grid, 'entrance')
  local fx, fy = K.point(grid, 'formula')
  eq(IAMap.areaOf(map, fx, fy), 'hangar', 'the formula is in the Hangar')
  local tx, ty = K.point(grid, 'terminal-north-east')
  yes(IAMap.reachable(map, ex, ey)[tx..','..ty], 'the north-east terminal is outside the locked doors')
  local px, py = K.point(grid, 'terminal-pool')
  no(IAMap.reachable(map, ex, ey)[px..','..py], 'the pool terminal is behind the north-east door')
  local ne = IAMap.reachable(map, ex, ey, {open={['north-east-door']=true}})
  yes(ne[px..','..py], 'which leads to the pool terminal'); no(ne[fx..','..fy], 'but not yet to the formula')
  yes(IAMap.reachable(map, ex, ey, {open={['north-east-door']=true, ['hangar-door']=true}})[fx..','..fy], 'the Hangar door does')
end

do -- the mission against its grid
  eq(M.validate(A, T.UNITS), nil, 'a valid mission')
  eq(M.validate(A, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(A, grid)
  local s = A.setup
  eq(list(s.initial), 'stormtrooper trandoshanElite'); eq(list(s.reserved), 'officer stormtrooper'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
end

do -- the rules
  local t = M.rule(A, 'terminals'); eq(t.by, 'hero'); eq(list(t.test.attributes), 'tech strength', 'Tech or Strength')
  eq(t.opens['terminal-north-east'], 'north-east-door'); eq(t.opens['terminal-hangar'], 'hangar-door')
  eq(t.opens['terminal-pool'], 'hangar-door', 'the pool terminal opens the Hangar door')
  eq(M.rule(A, 'escape-with-formula').carrying, 'formula'); eq(M.rule(A, 'formula').by, 'hero')
end

do -- the tactics engine sets it up; the reserves can come in to the Command Room
  local s, skipped = K.tactics(A, grid)
  eq(list(skipped), '', 'every initial group is in the tactics engine, the elite Trandoshan Hunters too')
  local at = M.squaresFor(A, {area='command-room'}, grid)[1]
  yes(T.deploy(s, {id='officer', unit='officer', at=K.square(at)}), 'the reserved officer in the Command Room')
  eq(IAMap.areaOf(IAMap.load(grid), s.figures['officer-1'].x, s.figures['officer-1'].y), 'command-room')
  eq(T.check(s), nil)
end

do -- the terminals open their doors; Lightly Guarded on the first door, Too Quiet on the Hangar door
  local ms = M.new(A)
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-north-east', result='fail', round=1})), '', 'a failed test opens nothing')
  local out = M.notify(ms, {on='interacted', target='terminal-north-east', result='pass', round=1})
  eq(K.fired(out), 'open-from-terminal-north-east'); yes(ms.doors['north-east-door'].open)
  out = M.notify(ms, {on='doorOpened', door='north-east-door', round=1})
  eq(K.fired(out), 'lightly-guarded')
  local groups = {}
  for _,e in ipairs(out.events[1].effects) do groups[#groups+1] = e.group..'@'..e.to.area end
  eq(list(groups), 'officer@command-room stormtrooper@command-room')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-pool', result='pass', round=2})), 'open-from-terminal-pool')
  yes(ms.doors['hangar-door'].open, 'the pool terminal opens the Hangar door')
  eq(K.fired(M.notify(ms, {on='doorOpened', door='hangar-door', round=2})), 'too-quiet', 'Lightly Guarded comes once')
end

do -- Sound the Alarms when a hero picks up the formula; the doors can be opened again
  local ms = M.new(A)
  M.notify(ms, {on='interacted', target='terminal-north-east', result='pass', round=1})
  M.notify(ms, {on='interacted', target='terminal-hangar', result='pass', round=2})
  no(ms.points['red-west'], 'the red points start closed')
  local out = M.notify(ms, {on='tokenTaken', token='formula', side='rebel', round=3})
  eq(K.fired(out), 'sound-the-alarms')
  no(ms.doors['north-east-door'].open); no(ms.doors['hangar-door'].open, 'every door shuts')
  local threat
  for _,e in ipairs(out.events[1].effects) do if e.kind=='threat' then threat = M.amount(ms, e.amount) end end
  eq(threat, 4, 'twice the threat level'); yes(ms.points['red-west']); yes(ms.points['red-east'])
  eq(K.fired(M.notify(ms, {on='tokenTaken', token='formula', side='rebel', round=4})), '', 'once only')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal-hangar', result='pass', round=4})), 'open-from-terminal-hangar')
  yes(ms.doors['hangar-door'].open, 'a terminal opens its door again')
end

do -- endings
  local ms, out = K.play(A, {{on='tokenTaken', token='formula', side='rebel', round=3}, {on='escaped', side='rebel', figure='fenn', round=5}})
  eq(out.ending.winner, 'rebel'); eq(out.ending.effects[1].card, 'Adrenal Implant'); eq(#out.ending.rewards, 3)
  ms, out = K.play(A, {{on='heroesWounded', round=4}})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].amount, 2)
  ms, out = K.play(A, {})
  for r=1,12 do out = M.notify(ms, {on='endOfRound', round=r}) end
  eq(out.ending, nil, 'no round limit')
end

print('Imperial Assault A Simple Task tests passed')
