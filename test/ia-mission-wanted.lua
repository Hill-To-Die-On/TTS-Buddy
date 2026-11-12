-- Wanted (Core campaign, agenda mission For the Right Price): its grid (maps/wanted.lua) and mission
-- (missions/wanted.lua), checked against each other, set up in the tactics engine and played through every event and
-- ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local W, grid = K.load('wanted')

do -- the grid: the Office, the Store Room and the exit are all behind locked doors
  local map = K.checkGrid(grid)
  eq(map.w, 12); eq(map.h, 10)
  eq(IAMap.square(map, 4, 4), 'blocking', 'the wreck')
  local ex, ey = K.point(grid, 'entrance')
  local shut = IAMap.reachable(map, ex, ey)
  for _,id in ipairs({'terminal', 'exit', 'red', 'yellow', 'barricade-1'}) do
    local x, y = K.point(grid, id); no(shut[x..','..y], id..' is behind a door')
  end
  local office = IAMap.reachable(map, ex, ey, {open={['office-door']=true}})
  local tx, ty = K.point(grid, 'terminal'); yes(office[tx..','..ty], 'the Office door leads to the terminal')
  local xx, xy = K.point(grid, 'exit'); no(office[xx..','..xy], 'the exit door still bars the exit')
  yes(IAMap.reachable(map, ex, ey, {open={['office-door']=true, ['exit-door']=true}})[xx..','..xy], 'until it opens too')
  eq(IAMap.areaOf(map, tx, ty), 'office'); eq(IAMap.areaOf(map, K.point(grid, 'yellow')), 'store-room')
end

do -- the mission against its grid, and its agenda card
  eq(M.validate(W, T.UNITS), nil, 'a valid mission')
  eq(M.validate(W, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(W, grid)
  local s = W.setup
  eq(list(s.initial), 'probeDroid trandoshan'); eq(list(s.reserved), 'ig88 probeDroid'); eq(s.open, 3)
  eq(s.threatGain.threatLevel, 2); yes(s.optionalDeployment)
  eq(W.agenda.set, 'For the Right Price'); eq(W.agenda.influence, 4); eq(W.agenda.play, 'forced'); eq(W.agenda.reward, 'Old Wounds')
  eq(#W.rewards, 0, 'no additional rewards printed')
end

do -- the rules
  eq(M.rule(W, 'keycard').by, 'hero'); yes(M.rule(W, 'keycard').dropOnDefeat, 'the Hunter drops the keycard')
  eq(M.rule(W, 'keycard-door').target, 'office-door'); eq(M.rule(W, 'keycard-door').carrying, 'keycard')
  eq(list(M.rule(W, 'incapacitated').actions), 'move')
  local b = M.rule(W, 'attack-barricades'); eq(b.health.threatLevel, 3); eq(list(b.defence), 'black')
  for _,id in ipairs({'terminal-exit', 'barricades', 'attack-barricades', 'depart'}) do eq(M.rule(W, id).active, false, id..' starts off') end
end

do -- the tactics engine sets it up behind locked doors
  local s, skipped = K.tactics(W, grid)
  eq(list(skipped), '', 'every initial group is in the tactics engine, the Trandoshan Hunters too')
  eq(s.allow['office-door'], false); eq(s.allow['store-door'], false); eq(s.allow['exit-door'], false)
  yes(T.deploy(s, {id='reserve-probe', unit='probeDroid', point='yellow'}), 'the reserved Probe Droid at the yellow point')
  eq(T.check(s), nil)
end

do -- Hunted Down when the Office door opens; then the terminal opens the exit door for one round at a time
  local ms = M.new(W)
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal', result='pass', round=1})), '', 'the terminal does nothing yet')
  no(ms.points.red, 'the red point starts closed')
  local out = M.notify(ms, {on='doorOpened', door='office-door', round=2})
  eq(K.fired(out), 'hunted-down')
  local deploys, threat = {}, nil
  for _,e in ipairs(out.events[1].effects) do
    if e.kind=='deploy' then deploys[#deploys+1] = e.group..'@'..e.to.point end
    if e.kind=='threat' then threat = M.amount(ms, e.amount) end
  end
  eq(list(deploys), 'ig88@red probeDroid@yellow'); eq(threat, 2)
  eq(ms.doors['store-door'].locked, nil, 'the Store Room door is unlocked')
  yes(ms.points.red); yes(ms.rules['terminal-exit']); yes(ms.rules.barricades); yes(ms.rules.depart)
  eq(K.fired(M.notify(ms, {on='endOfRound', round=2})), '', 'nothing to shut yet')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal', result='fail', round=3})), '', 'a failed test opens nothing')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal', result='pass', round=3})), 'exit-opened')
  yes(ms.doors['exit-door'].open)
  eq(K.fired(M.notify(ms, {on='endOfRound', round=3})), 'exit-shuts'); no(ms.doors['exit-door'].open, 'shut at the end of the round')
  eq(K.fired(M.notify(ms, {on='interacted', target='terminal', result='pass', round=4})), 'exit-opened', 'and opens again')
end

do -- endings
  local ms, out = K.play(W, {{on='heroesAt', target='exit', round=2}})
  eq(out.ending, nil, 'the exit means nothing before Hunted Down')
  ms, out = K.play(W, {{on='doorOpened', door='office-door', round=2}, {on='interacted', target='terminal', result='pass', round=4},
    {on='heroesAt', target='exit', round=5}})
  eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'departed'); eq(#out.ending.effects, 0); eq(#out.ending.rewards, 0)

  ms, out = K.play(W, {})
  for r=1,5 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil) end
  out = M.notify(ms, {on='endOfRound', round=6})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Old Wounds'); eq(out.ending.effects[1].to, 'imperial')
  ms, out = K.play(W, {{on='heroesWounded', round=2}}); eq(out.ending.winner, 'imperial', 'every hero wounded')
end

print('Imperial Assault Wanted tests passed')
