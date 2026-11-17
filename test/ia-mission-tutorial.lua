-- The Learn to Play's Tutorial mission (maps/tutorial.lua, missions/tutorial.lua): its grid, the mission in Buddy's
-- format, setting it up through the shared runner for two, three and four heroes, every ending, both sides able to win
-- with Buddy's players, and its place beside the Core campaign as a practice mission outside the campaign log.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/tutorial.lua')
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/tutorial.lua')
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
local G, M, T, R = IAMap, IAMission, IATactics, IARunner
local P = IAMissions.tutorial
local function eq(a, b, label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v, label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) local o = {} for i,v in ipairs(t or {}) do o[i] = tostring(v) end return table.concat(o, ' ') end
local function copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = copy(v) end return o end

local grid = G.maps.tutorial

do -- the grid: ten columns by thirteen rows, in the mod's orientation (the Learn to Play's diagram turned half round)
  yes(grid, 'the grid loads')
  eq(#G.validate(grid), 0, 'no problems')
  eq(#grid.rows, 13, 'thirteen rows'); eq(#grid.rows[1], 10, 'ten columns')
  local m = G.load(grid)
  eq(G.square(m, 5, 1), 'floor', 'the desert where the Imperials wait'); eq(G.square(m, 8, 1), nil, 'off the board')
  local kinds = {}
  for _,p in ipairs(G.pointsOf(m)) do kinds[#kinds+1] = p.kind..'@'..p.x..','..p.y end
  table.sort(kinds)
  eq(list(kinds), 'crate@7,13 objective@10,8 objective@3,8 objective@4,9 objective@9,9 terminal@10,10 terminal@3,13',
    'one crate, two terminals and the four heroes\' squares; no entrance and no deployment point')
  eq(G.edge(m, 3, 5, 3, 6), 'door:door-west', 'the door at the foot of the long hall')
  eq(G.edge(m, 10, 7, 10, 8), 'door:door-east', 'the door of the small room')
  eq(G.edge(m, 8, 8, 9, 8), 'wall', 'the small room is walled from the hall at its last row')
  eq(G.edge(m, 8, 9, 9, 9), nil, 'and open at the two rows above')
  eq(G.edge(m, 4, 8, 5, 8), 'wall', 'the long hall is walled from the main room at the same row')
  eq(G.edge(m, 4, 9, 5, 9), nil, 'and open above it')
end

do -- the mission, alone and against its grid
  eq(M.validate(P, T.UNITS), nil, 'a valid mission')
  eq(M.validate(P, T.UNITS, grid), nil, 'it agrees with its grid')
  eq(P.kind, 'practice mission'); eq(P.trust, 'drafted')
  yes(P.source:find('Learn to Play'), 'says where it comes from')
  local s = P.setup
  eq(list(s.initial), 'stormtrooper officer'); eq(list(s.reserved), 'probeDroidElite eweb'); eq(s.open, 0)
  eq(list(s.positions.stormtrooper), '6,2 5,2 6,1'); eq(list(s.positions.officer), '3,2')
  eq(s.heroStarts.fenn, '10,8'); eq(s.heroStarts.gaarkhan, '9,9'); eq(s.heroStarts.jyn, '4,9'); eq(s.heroStarts.diala, '3,8')
  eq(list(P.play.heroes), 'fenn diala gaarkhan jyn'); eq(P.play.activations, 1); eq(P.play.partyRewards, false)
  eq(#(P.rewards or {}), 0, 'a practice mission gives no campaign rewards')
  local broken = copy(P); broken.setup.heroStarts.fenn = '1,13'
  yes(M.validate(broken, T.UNITS, grid), 'a hero starting off the board is refused')
  for _,k in ipairs({'intro', 'rebelWin', 'imperialWin'}) do yes(P.story[k] and #P.story[k]<220, 'a short '..k) end
end

local function runner(heroes, seed)
  local r = R.new{mission=P, heroes=heroes, seed=seed or 1, activations=P.play.activations, partyRewards=P.play.partyRewards, open={}}
  -- Setup may ask the Empire where a figure stands (the E-Web Engineer's two squares): take the first square offered.
  for _=1,4 do
    local d = R.decision(r)
    if not d then break end
    if d.ask.squares then yes(R.decide(r, {square=d.ask.squares[1]}), 'a setup square') else error('unexpected setup decision '..tostring(d.kind)) end
  end
  return r
end
local function groupsOnMap(r)
  local seen, out = {}, {}
  for _,id in ipairs(r.s.order) do
    local f = r.s.figures[id]
    if f.alive and f.side=='imperial' and not seen[f.group] then seen[f.group] = true; out[#out+1] = f.group end
  end
  table.sort(out)
  return list(out)
end

do -- setup through the runner: the Empire's force grows with the party, heroes on their own squares, no threat
  local r = runner({'fenn', 'gaarkhan'})
  eq(groupsOnMap(r), 'officer stormtrooper', 'two heroes: no Probe Droid and no E-Web Engineer')
  eq(r.s.figures.fenn.x, 10); eq(r.s.figures.fenn.y, 8); eq(r.s.figures.gaarkhan.x, 9); eq(r.s.figures.gaarkhan.y, 9)
  eq(r.s.figures.fenn.activations or 1, 1, 'one activation token each, even with two heroes')
  eq(r.partyReward, nil, 'no Legendary')
  eq(r.s.threatLevel, 0, 'threat is not used')
  r = runner({'fenn', 'gaarkhan', 'diala'})
  eq(groupsOnMap(r), 'officer probeDroidElite stormtrooper', 'three heroes: the elite Probe Droid too')
  eq(r.partyReward, nil, 'no Heroic')
  r = runner({'fenn', 'gaarkhan', 'diala', 'jyn'})
  eq(groupsOnMap(r), 'eweb officer probeDroidElite stormtrooper', 'four heroes: every group')
  eq(r.s.figures.jyn.x, 4); eq(r.s.figures.jyn.y, 9); eq(r.s.figures.diala.x, 3); eq(r.s.figures.diala.y, 8)
  local probe = nil
  for _,id in ipairs(r.s.order) do if r.s.figures[id].group=='probeDroidElite' then probe = r.s.figures[id] end end
  eq(probe.x, 4); eq(probe.y, 2)
  for _,id in ipairs(r.s.order) do yes(r.s.figures[id].immune, id..' ignores conditions in the tutorial') end
  eq(T.check(r.s), nil, 'a legal starting position')
end

do -- the endings, each from a fresh tracker
  local ms = M.new(P, {heroes=2})
  local out = M.notify(ms, {on='interacted', target='terminal-1', kind='terminal', side='rebel', round=1})
  eq(out.ending, nil, 'a Rebel at a terminal does nothing')
  out = M.notify(ms, {on='interacted', target='terminal-2', kind='terminal', side='imperial', round=2})
  eq(out.ending.id, 'terminal-reached'); eq(out.ending.winner, 'imperial')
  ms = M.new(P, {heroes=2})
  out = M.notify(ms, {on='heroWounded', hero='fenn', round=3})
  eq(out.ending.id, 'hero-defeated'); eq(out.ending.winner, 'imperial', 'the first hero defeated ends it')
  ms = M.new(P, {heroes=2})
  out = M.notify(ms, {on='defeated', figure='officer-1', group='officer', unit='officer', side='imperial', round=2})
  eq(out.ending, nil, 'one Imperial figure down is not all of them')
  out = M.notify(ms, {on='allDefeated', side='rebel', round=2}); eq(out.ending, nil, 'the wrong side')
  out = M.notify(ms, {on='allDefeated', side='imperial', round=3})
  eq(out.ending.id, 'imperials-defeated'); eq(out.ending.winner, 'rebel', 'every Imperial figure defeated')
end

do -- both sides can win, played through the runner with Buddy's players (Buddy's own Rebel player, which hunts the
   -- figures a Rebel ending names). As in test/ia-runner-missions.lua, a side that hasn't won plays against an opponent
   -- who only ends its activations, to show its ending can be reached through the rules.
  local won = {}
  local function play(seed, heroes, passiveSide)
    local m = IAMatch.new{mission=P, heroes=heroes, seed=seed, check=true, activations=P.play.activations,
      partyRewards=P.play.partyRewards, open={}, rebels={{id='rebels', kind='buddy', heroes=heroes}},
      hints=passiveSide=='imperial', rebelSettings=passiveSide=='imperial' and IARebel.settings({danger=0}) or nil}
    if passiveSide=='rebel' then
      m.rebels[1].choose = function(rv)
        for _,c in ipairs(rv.legal or {}) do if c.type=='end' then return c end end
        return (rv.legal or {})[1]
      end
    elseif passiveSide=='imperial' then
      m.players.imperial = function(s, tracker, view)
        for _,c in ipairs(view.legal or {}) do if c.type=='end' then return c end end
        return (view.legal or {})[1]
      end
    end
    local res = IAMatch.play(m, 1500)
    yes(res.ending, 'seed '..seed..': the mission reaches an ending of its own ('..tostring(res.steps)..' choices)')
    won[res.winner] = res.ending
    return res
  end
  play(1, {'fenn', 'gaarkhan', 'diala', 'jyn'})
  if not won.rebel then play(2, {'fenn', 'gaarkhan', 'diala', 'jyn'}, 'imperial') end
  if not won.imperial then play(3, {'fenn', 'gaarkhan'}, 'rebel') end
  yes(won.rebel, 'the Rebels can win'); yes(won.imperial, 'the Empire can win')
end

do -- its place beside the Core campaign: a practice mission, not a stage of the campaign log
  local c = IACampaigns.core
  local p = c.practice and c.practice.tutorial
  yes(p, 'the campaign lists the Tutorial as a practice mission')
  eq(p.mission, 'tutorial'); eq(p.kind, 'practice'); yes(p.guided, 'a guided first game may use it')
  yes(p.offer, 'the mission picker may offer it')
  eq(c.missions.tutorial, nil, 'it is not one of the campaign\'s missions')
  for _,stage in ipairs(c.stages) do yes(stage.mission~='tutorial', 'no stage of the campaign log plays it') end
  eq(IACampaign.validate(c), nil, 'the campaign still checks out')
end

print('Imperial Assault Tutorial mission tests passed')
