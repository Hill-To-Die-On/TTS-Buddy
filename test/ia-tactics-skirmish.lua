-- Imperial Assault tactics: seeded skirmishes played to the end with random legal choices.
-- After every choice the state must be legal (T.check), every offered choice must have a different key, every
-- offered choice must be accepted, and deliberately illegal choices must be refused. Two players, both choosing only
-- from the legal list:
-- * random: picks a kind of choice at random, then a choice of that kind at random (so that attacks are not drowned
--   out by the many squares a figure could move to);
-- * aggressive: usually attacks when it can and usually moves towards the nearest hostile figure, otherwise random.
--   Its games are short and bloody, so wounding, withdrawing, defeat and wiping out a side all happen.
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics

-- An original fixture: a room split by a wall with a door, crates (blocking), rubble (difficult), a pit (impassable
-- space), a railing (impassable edge) and a terminal.
local MAP = {
  name = 'Skirmish fixture',
  rows = {
    '......##....',
    '......##....',
    '..bb........',
    '..bb....dd..',
    '........dd..',
    '............',
    '...x........',
    '............',
  },
  walls = {{6,5, 6,8}, {8,6, 12,6,'impassable'}},
  doors = {{id='door', line={6,4, 6,5}}},
  tokens = {{id='terminal', kind='terminal', at={11,8}}},
}

-- Park and Miller's generator: exact in doubles (MoonSharp) and in integers (Fengari).
local function generator(seed)
  local x = seed % 2147483646 + 1
  return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
end

local function pick(list, random) return list[random(#list)] end
local function towards(s, list)
  local f = s.figures[s.active.figure]
  local best, bestD = {}, math.huge
  for _,o in ipairs(list) do
    local x, y = T.parsePos(o.to)
    local d = math.huge
    for _,id in ipairs(s.order) do
      local h = s.figures[id]
      if h.alive and h.side~=f.side then d = math.min(d, math.max(math.abs(h.x-x), math.abs(h.y-y))) end
    end
    if d<bestD then best, bestD = {o}, d elseif d==bestD then best[#best+1] = o end
  end
  return best
end
local PLAYERS = {
  random = function(s, byType, kinds, random) return pick(byType[pick(kinds, random)], random) end,
  aggressive = function(s, byType, kinds, random)
    if byType.attack and random(10)<=8 then return pick(byType.attack, random) end
    local moves = byType.move or byType.spend
    if moves and random(10)<=7 then return pick(towards(s, moves), random) end
    return pick(byType[pick(kinds, random)], random)
  end,
}

local function play(seed, heroActivations, player, heavy)
  local random = generator(seed)
  local choose = PLAYERS[player]
  local s = T.new{map=MAP, mode='campaign', threat=0, threatLevel=2, groups={
    {id='fenn', side='rebel', unit='fenn', activations=heroActivations, figures={{id='fenn', at={1,8}}}},
    {id='gaarkhan', side='rebel', unit='gaarkhan', activations=heroActivations, figures={{id='gaarkhan', at={2,8}}}},
    {id='troopers', side='imperial', unit='stormtrooper', figures={{id='st1', at={10,1}}, {id='st2', at={11,1}}, {id='st3', at={12,1}}}},
    {id='officer', side='imperial', unit='officer', figures={{id='officer', at={12,2}}}},
    {id='nexu', side='imperial', unit='nexu', figures={{id='nexu', at={9,2}}}},
  }}
  if heavy then -- reinforcements for the heavier skirmishes: an AT-ST (large and Massive, with blast) and Royal Guards
    T.addGroup(s, {id='atst', side='imperial', unit='atst', figures={{id='atst', at={11,3}}}})
    T.addGroup(s, {id='guards', side='imperial', unit='royalGuard', figures={{id='rg1', at={5,1}}, {id='rg2', at={6,1}}}})
    assert(T.check(s)==nil)
  end
  local stats = {choices=0, attacks=0, refused=0}
  while not T.lastSide(s) and s.round<=12 and not s.stalled do
    local opts = T.legal(s)
    assert(#opts>0, 'seed '..seed..': no choice offered in round '..s.round)
    local byType, kinds, seen = {}, {}, {}
    for _,o in ipairs(opts) do
      assert(not seen[o.key], 'seed '..seed..': two choices share the key '..o.key); seen[o.key] = true
      if not byType[o.type] then byType[o.type] = {}; kinds[#kinds+1] = o.type end
      table.insert(byType[o.type], o)
    end
    -- now and then, something illegal is refused and changes nothing: moving onto another figure, attacking a friend
    if stats.choices%5==0 and s.active and s.active.figure and not s.pending then
      local me = s.figures[s.active.figure]
      for _,id in ipairs(s.order) do
        local f = s.figures[id]
        if f.alive and id~=me.id then
          local before = #s.log
          assert(not T.act(s, {type='move', to=T.key(f.x, f.y)}), 'seed '..seed..': moved onto '..id)
          if f.side==me.side then assert(not T.act(s, {type='attack', target=id}, {random=random}), 'seed '..seed..': attacked a friend') end
          assert(#s.log==before and T.check(s)==nil, 'a refused choice changed nothing')
          stats.refused = stats.refused+1
          break
        end
      end
    end
    local choice = choose(s, byType, kinds, random)
    local ok, why = T.act(s, choice, {random=random})
    assert(ok, 'seed '..seed..': a legal choice was refused: '..choice.key..' ('..tostring(why)..')')
    local err = T.check(s)
    assert(err==nil, 'seed '..seed..' after '..choice.key..': '..tostring(err))
    stats.choices = stats.choices+1
    if choice.type=='attack' then stats.attacks = stats.attacks+1 end
    assert(stats.choices<20000, 'seed '..seed..': the skirmish never ends')
  end
  assert(s.pending==nil, 'seed '..seed..': ended with a choice pending')
  return s, stats
end

local results, decisive, events = {}, 0, {}
for seed=1,10 do
  local player = seed<=3 and 'random' or 'aggressive'
  local heavy = seed>=8
  local s, stats = play(seed, seed%2==0 and 2 or 1, player, heavy)
  assert(stats.attacks>0, 'seed '..seed..': nobody attacked')
  local winner = T.lastSide(s)
  if winner then decisive = decisive+1 end
  results[#results+1] = 'seed '..seed..' ('..player..(heavy and ', heavy' or '')..'): '..(winner and (winner..' wiped out the other side in round '..s.round) or ('no side wiped out after round '..(s.round-1)))..', '..stats.choices..' choices, '..stats.attacks..' attacks'
  -- the log tells the story the mission script will read
  local ends = 0
  for _,e in ipairs(s.log) do
    if e.event=='roundEnd' then ends = ends+1 end
    events[e.event] = true
  end
  assert(ends==s.round-1, 'seed '..seed..': every finished round is in the log')
  assert(s.threat==2*(s.round-1), 'seed '..seed..': threat rose by the threat level each round')
end
for _,line in ipairs(results) do print(line) end
assert(decisive>=3, 'some skirmishes end with a side wiped out ('..decisive..')')
for _,e in ipairs({'wounded', 'withdrawn', 'defeated', 'strain', 'special'}) do assert(events[e], 'some skirmish saw '..e) end
-- the same seed plays the same game
local a = play(5, 1, 'aggressive')
local b = play(5, 1, 'aggressive')
assert(#a.log==#b.log, 'a seed replays exactly')
for i,e in ipairs(a.log) do assert(e.event==b.log[i].event and e.figure==b.log[i].figure, 'replay differs at '..i) end
print('10 seeded Imperial Assault skirmishes passed')
