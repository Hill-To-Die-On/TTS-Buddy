-- Impounded (Core campaign, agenda mission Agents of the Empire): its grid (maps/impounded.lua) and mission
-- (missions/impounded.lua), checked against each other, set up in the tactics engine and played through every event
-- and ending.
dofile('test/ia-side-mission-kit.lua')
local K, M, T = IASideKit, IAMission, IATactics
local eq, yes, no, list = K.eq, K.yes, K.no, K.list
local I, grid = K.load('impounded')

do -- the grid
  local map = K.checkGrid(grid)
  K.point(grid, 'pilot'); K.point(grid, 'clamp-controls'); K.point(grid, 'blue')
  for _,d in ipairs({'office-door', 'yard-door', 'pen-door'}) do yes(map.doors[d], 'door '..d) end
  local ex, ey = K.point(grid, 'entrance')
  local px, py = K.point(grid, 'pilot')
  no(IAMap.reachable(map, ex, ey)[px..','..py], 'the pilot is penned in behind a door')
end

do -- the mission against its grid, and its agenda card
  eq(M.validate(I, T.UNITS), nil, 'a valid mission')
  eq(M.validate(I, T.UNITS, grid), nil, 'the mission agrees with its grid')
  K.objectsOnGrid(I, grid)
  local s = I.setup
  eq(list(s.initial), 'officerElite nexu nexuElite royalGuard'); eq(#s.reserved, 0); eq(s.open, 3)
  eq(I.agenda.set, 'Agents of the Empire'); eq(I.agenda.influence, 4); eq(I.agenda.play, 'forced'); eq(I.agenda.reward, 'Special Operations')
  eq(#I.rewards, 0, 'no additional rewards printed')
end

do -- the rules
  eq(list(M.rule(I, 'clamps').test.attributes), 'tech insight'); eq(M.rule(I, 'clamps').by, 'hero')
  local p = M.rule(I, 'pilot'); eq(p.penalty.speed, -1); eq(p.penalty.block, -1)
  eq(M.rule(I, 'hatch').active, false); eq(M.rule(I, 'hatch').carrying, 'pilot')
end

do -- the tactics engine sets it up
  -- Each Nexu lies east to west, as the tactics engine stands it, on the north two of the four squares its portrait
  -- covers on the guide's map: the Elite Nexu on 16,5 and 17,5 (the map ends at column 17), the Nexu on 14,7 and 15,7.
  local s = K.tactics(I, grid)
  local nexu, elite = s.figures['nexu-1'], s.figures['nexuElite-1']
  eq(nexu.x, 14); eq(nexu.y, 7); eq(nexu.w, 2); eq(nexu.h, 1)
  eq(elite.x, 16); eq(elite.y, 5); eq(elite.w, 2); eq(elite.h, 1, 'the Elite Nexu fits inside the map')
  eq(T.check(s), nil)
end

do -- Prep for Takeoff once the clamps are released and the pilot is in hand, in either order
  local ms = M.new(I)
  eq(K.fired(M.notify(ms, {on='interacted', target='clamp-controls', result='fail', round=1})), '', 'a failed test releases nothing')
  eq(K.fired(M.notify(ms, {on='interacted', target='clamp-controls', result='pass', round=2})), 'clamps-released')
  yes(ms.tokens['clamp-controls'].removed, 'the terminal is discarded')
  local out = M.notify(ms, {on='tokenTaken', token='pilot', side='rebel', round=3})
  eq(K.fired(out), 'pilot-retrieved prep-for-takeoff')
  local kinds = {}
  for _,e in ipairs(out.events[2].effects) do kinds[#kinds+1] = e.kind end
  eq(list(kinds), 'threat optionalDeployment placeToken enableRule revealEnding')
  local bx, by = K.point(grid, 'blue')
  eq(ms.tokens.hatch.at, bx..','..by, 'the hatch goes on the blue point'); yes(ms.rules.hatch)
  ms = M.new(I)
  eq(K.fired(M.notify(ms, {on='tokenTaken', token='pilot', side='rebel', round=1})), 'pilot-retrieved', 'the pilot alone is not enough')
  eq(K.fired(M.notify(ms, {on='interacted', target='clamp-controls', result='pass', round=2})), 'clamps-released prep-for-takeoff')
end

do -- endings
  local ms, out = K.play(I, {{on='interacted', target='clamp-controls', result='pass', round=1},
    {on='tokenTaken', token='pilot', side='rebel', round=2}, {on='interacted', target='hatch', round=4}})
  eq(out.ending.winner, 'rebel'); eq(out.ending.id, 'pilot-departs'); eq(#out.ending.effects, 0); eq(#out.ending.rewards, 0)
  ms, out = K.play(I, {})
  for r=1,4 do eq(M.notify(ms, {on='endOfRound', round=r}).ending, nil) end
  out = M.notify(ms, {on='endOfRound', round=5})
  eq(out.ending.winner, 'imperial'); eq(out.ending.effects[1].card, 'Special Operations'); eq(out.ending.effects[1].to, 'imperial')
  ms, out = K.play(I, {{on='heroesWounded', round=2}}); eq(out.ending.winner, 'imperial')
end

print('Imperial Assault Impounded tests passed')
