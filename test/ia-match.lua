-- Imperial Assault: the offline games master (IAMatch) sets up every Core mission that has a grid, as the table's
-- agent/play.lua does: positions group by group, mission numbers worked out ({threatLevel=k}), doors as attackable
-- objects on their doorways, locked doors by rule kind, and missions with no entrance (heroes start nearest reachFrom).
local MAPS, MISSIONS = {}, {}
for _,id in ipairs({'aftermath', 'a-new-threat', 'a-simple-task', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}) do MAPS[#MAPS+1] = id; MISSIONS[#MISSIONS+1] = id end
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(MAPS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(MISSIONS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
local T, M = IATactics, IAMatch

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end

do -- every mission with a grid sets up, with a legal state and legal choices for the Rebels
  local set = 0
  for _,id in ipairs(MISSIONS) do
    local mission = IAMissions[id]
    if mission and mission.map and mission.map.grid and IAMap.maps[mission.map.grid] then
      -- a hero's own side mission needs that hero in the party
      local heroes = {}
      for _,h in ipairs(mission.setup.requiredHeroes or {}) do heroes[#heroes+1] = h end
      for _,h in ipairs({'fenn', 'gaarkhan', 'diala', 'jyn'}) do
        local has = false
        for _,x in ipairs(heroes) do if x==h then has = true end end
        if not has and #heroes<3 then heroes[#heroes+1] = h end
      end
      local ok, m = pcall(M.new, {mission=mission, heroes=heroes, seed=1})
      yes(ok, id..' sets up: '..tostring(m))
      eq(T.check(m.s), nil, id..': a legal starting state')
      yes(#M.legal(m)>0, id..': someone has a choice')
      set = set+1
    end
  end
  yes(set>=25, 'most Core missions have a grid ('..set..')')
end

do -- the seven that failed: two groups of one unit placed group by group, numbers worked out, doors on doorways
  for _,id in ipairs({'a-new-threat', 'drawn-in', 'fly-solo', 'imperial-hospitality', 'means-of-production', 'vipers-den', 'under-siege'}) do
    local m = M.new{mission=IAMissions[id], heroes={'fenn', 'gaarkhan', 'diala'}, seed=2}
    for _,oid in ipairs(m.s.objectOrder) do
      local o = m.s.objects[oid]
      yes(type(o.unit.health)=='number' and o.unit.health>0, id..': '..oid..' has a worked-out health')
      if o.door then yes(o.squares and #o.squares>0, id..': door '..oid..' stands on its doorway') end
    end
  end
  -- Means of Production's doors have the threat level twice over as health
  local m = M.new{mission=IAMissions['means-of-production'], heroes={'fenn', 'gaarkhan'}, seed=3}
  local doors = 0
  for _,oid in ipairs(m.s.objectOrder) do
    local o = m.s.objects[oid]
    if o.door then doors = doors+1; eq(o.unit.health, 2*m.tracker.threatLevel, oid..' health') end
  end
  yes(doors>0, 'its doors are attackable')
  -- Under Siege has no entrance: the heroes start nearest the junction's centre
  local u = M.new{mission=IAMissions['under-siege'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=4}
  local x, y = IAMap.maps['under-siege'].reachFrom:match('(%d+),(%d+)')
  local f = u.s.figures.fenn
  yes(math.max(math.abs(f.x-tonumber(x)), math.abs(f.y-tonumber(y)))<=2, 'the heroes start by reachFrom')
end

do -- doors locked by rule kind: A New Threat's doors are locked to the Rebels, who attack them instead
  local m = M.new{mission=IAMissions['a-new-threat'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=5}
  local any = false
  for id in pairs(m.s.map.doors) do
    local a = m.s.allow[id]
    yes(a==false or (type(a)=='table' and a.rebel==false), id..' is locked to the Rebels')
    any = true
  end
  yes(any, 'it has doors')
end

do -- Arsenal (Weiss, IG-88): the dice are picked for each attack; the odds take the chosen pool, or the best one
  local OPEN = {id='open', rows={'..........', '..........'}}
  local s = T.new{map=OPEN, threat=0, threatLevel=2, groups={
    {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1,1}}}},
    {id='ig88', side='imperial', unit='ig88', figures={{id='ig88', at={5,1}}}},
  }}
  local f, t = s.figures.ig88, s.figures.fenn
  local best = IAEval.dealt(s, f, t, 1)
  yes(best.ev>0, 'an attack not yet chosen takes the best pool')
  local weak = IAEval.dealt(s, f, t, 1, {pool='yellow+yellow'})
  local strong = IAEval.dealt(s, f, t, 1, {pool='red+red'})
  yes(strong.ev>weak.ev, 'the chosen pool counts')
  yes(best.ev>=strong.ev-1e-9, 'none is better than the best')
end

do -- Jyn's Quick Draw defeats a Stormtrooper as its activation starts: the mission plays on with every state legal
  local m = M.new{mission=IAMissions.aftermath, heroes={'fenn', 'jyn', 'gaarkhan'}, seed=1001, threatLevel=2, check=true,
    rebels={{id='fenn', kind='person', heroes={'fenn'}}, {id='jyn', kind='person', heroes={'jyn'}}, {id='gaarkhan', kind='buddy', heroes={'gaarkhan'}}}}
  local r = M.play(m, 4000)
  yes(r.winner, 'the mission ends with a winner')
end

do -- A Simple Task: the mission's rules carried out. A terminal takes a test and may open a door; the formula is taken
   -- (carry rule) and a hero carrying it who reaches the entrance escapes: the Rebels win
  local A2 = IAMissions['a-simple-task']
  local m = M.new{mission=A2, heroes={'fenn', 'gaarkhan', 'diala'}, seed=6}
  local s = m.s
  yes(s.tokens.formula, 'the formula is on the table as a token')
  -- the terminal: a hero next to it interacts, and the test is taken
  local f = s.figures.fenn
  local tx, ty = s.tokens['terminal-hangar'].x, s.tokens['terminal-hangar'].y
  f.x, f.y = -9, -9
  for _,d in ipairs({{1,0}, {-1,0}, {0,1}, {0,-1}, {1,1}, {-1,-1}, {1,-1}, {-1,1}}) do
    local x, y = tx+d[1], ty+d[2]
    if f.x<0 and s.map.squares[x..','..y] and not T.occupancy(s)[x..','..y] then f.x, f.y = x, y end
  end
  yes(f.x>0, 'a free square next to the terminal')
  s.tokens.formula.active = false -- the terminal is the only objective in reach
  s.turn = 'rebel'
  T.act(s, {type='activate', group='fenn', figure='fenn'})
  local rv = IAView.rebel(s, m.tracker, {own={'fenn'}, script=true, legal=M.legal(m)})
  local c = IARebelBot.choose(rv)
  eq(c.type, 'interact', 'the hero works on the objective terminal'); eq(c.target, 'terminal-hangar')
  T.act(s, c, {random=m.random})
  M.step(m) -- reports what happened
  local fact = nil
  for _,h in ipairs(m.tracker.history) do if h.on=='interacted' and h.target=='terminal-hangar' then fact = h end end
  yes(fact and (fact.result=='pass' or fact.result=='fail'), 'the interaction was tested: '..tostring(fact and fact.result))
  -- the formula, then the way out
  local m2 = M.new{mission=A2, heroes={'fenn', 'gaarkhan', 'diala'}, seed=7}
  local s2 = m2.s
  local g = s2.figures.gaarkhan
  T.carry(s2, 'gaarkhan', 'formula'); s2.tokens.formula.active = false
  local entrance = nil
  for _,q in ipairs(IAMap.maps['a-simple-task'].points) do if q.kind=='entrance' then entrance = q.at end end
  local ex, ey = entrance:match('(%d+),(%d+)')
  ex, ey = tonumber(ex), tonumber(ey)
  g.x, g.y = -9, -9
  for _,d in ipairs({{0,0}, {1,0}, {-1,0}, {0,1}, {0,-1}, {1,1}, {-1,1}, {1,-1}, {-1,-1}, {2,0}, {-2,0}, {0,2}}) do
    local x, y = ex+d[1], ey+d[2]
    if g.x<0 and s2.map.squares[x..','..y] and not T.occupancy(s2)[x..','..y] then g.x, g.y = x, y end
  end
  s2.log[#s2.log+1] = {event='move', figure='gaarkhan', to=g.x..','..g.y, round=1}
  M.step(m2)
  eq(m2.winner, 'rebel', 'the hero with the formula escaped')
end

print('Imperial Assault offline match tests passed')
