-- Imperial Assault tactics: what the Core missions need from the rules beyond the units (reported by the mission
-- sessions, 12 November 2026): access for one named figure or whoever carries a token, carried tokens dropped on
-- defeat, objects with fixed block and no defence dice, defence dice for each adjacent figure of a side, an attack
-- bonus that holds against one target only, and interior spaces that Massive figures cannot enter in a campaign.
-- Rolls are scripted: attack dice first, then defence dice. red 1:2 2:1 3:3 4:3 5:2+surge 6:2; black 1:b2 2:b3 3:b1
-- 4:evade 5:b2 6:b1; blue 6: a2 d1.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local U = T.UNITS
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function unit(o) o = o or {}
  return {name='Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, keywords=o.keywords, size=o.size,
    attack=o.attack or {type='melee', dice={'red','red'}, surges={}}, hero=o.hero, endurance=o.endurance}
end
local function fig(id, side, x, y, u) return {id=id, side=side, at={x,y}, unit=u or unit()} end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function settle(s)
  while s.pending and s.pending.kind=='attack' do
    local st = s.pending.stage
    if st=='rerolls' or st=='defenceRerolls' then must(T.act(s, {type='reroll'}))
    elseif st=='surges' then must(T.act(s, {type='surges', spend={}}))
    else must(T.act(s, {type='cleave'})) end
  end
end
local ROOM = {rows={'...', '...'}, doors={{id='d', at='2,1 E'}}, points={{kind='terminal', id='terminal', at='1,2'}}}

-- Access for one figure, or for whoever carries a token ---------------------------------------------------------------
do -- a door locked to everyone but one named figure (Sorry About the Mess, Temptation, Homecoming)
  local s = game(ROOM, {fig('han','rebel',2,1), fig('r','rebel',2,2), fig('e','imperial',3,2)}, {allow={d={figures={han=true}}}})
  activate(s, 'han'); yes(find(T.legal(s), 'interact', 'target', 'd'), 'Han may open it')
  local o = game(ROOM, {fig('han','rebel',1,1), fig('r','rebel',2,1), fig('e','imperial',3,2)}, {allow={d={figures={han=true}}}})
  activate(o, 'r'); eq(find(T.legal(o), 'interact', 'target', 'd'), nil, 'another Rebel may not')
  local t = game(ROOM, {fig('luke','rebel',1,1), fig('r','rebel',2,2), fig('e','imperial',3,2)}, {allow={terminal={figures={luke=true}}}})
  activate(t, 'r'); eq(find(T.legal(t), 'interact', 'target', 'terminal'), nil, 'a terminal kept to Luke')
end
do -- a door that whoever carries the keycard may open (The Spice Job, Wanted); carried tokens drop on defeat
  local s = game(ROOM, {fig('r','rebel',2,1), fig('e','imperial',3,2)}, {allow={d={carrier='keycard'}}})
  activate(s, 'r'); eq(find(T.legal(s), 'interact', 'target', 'd'), nil, 'without the keycard')
  T.carry(s, 'r', 'keycard'); eq(last(s, 'carried').token, 'keycard')
  yes(find(T.legal(s), 'interact', 'target', 'd'), 'carrying it')
  T.drop(s, 'r', 'keycard'); eq(find(T.legal(s), 'interact', 'target', 'd'), nil, 'dropped')
  local k = game(ROOM, {fig('h','rebel',1,1, unit{attack={type='melee', dice={'red','red'}, surges={}}}), fig('t','imperial',1,2, unit{health=3})})
  T.carry(k, 't', 'keycard')
  activate(k, 'h'); must(T.act(k, {type='attack', target='t'}, {random=script({3, 3, 6})})); settle(k) -- 6 damage; white blank
  eq(k.figures.t.alive, false); local d = last(k, 'dropped'); eq(d.token, 'keycard'); eq(d.at, '1,2', 'where it fell')
end

-- Objects -------------------------------------------------------------------------------------------------------------
do -- an object with a fixed block and no defence dice (Target of Opportunity's door: block 5)
  local s = game({rows={'....'}}, {fig('h','rebel',1,1), fig('e','imperial',4,1)})
  T.addObject(s, {id='door', kind='door-object', at={2,1}, health=8, defence={}, block=5, by='rebel'})
  activate(s, 'h'); must(T.act(s, {type='attack', target='door'}, {random=script({3, 3})})); settle(s)
  local a = last(s, 'attack'); eq(a.block, 5); eq(a.dealt, 1); eq(#last(s, 'attackDeclared').defencePool, 0)
end
do -- defence dice for each adjacent figure of a side (Breaking Point's caches: one die per adjacent Rebel)
  local s = game({rows={'....', '....'}}, {fig('e','imperial',1,1), fig('a','rebel',3,1), fig('b','rebel',3,2), fig('c','rebel',4,2)}, {initiative='imperial'})
  T.addObject(s, {id='cache', kind='cache', at={2,1}, health=6, defence={}, defencePer={side='rebel', die='black'}, by='imperial'})
  activate(s, 'e'); must(T.act(s, {type='attack', target='cache'}, {random=script({3, 3, 3, 3})})); settle(s)
  eq(table.concat(last(s, 'attackDeclared').defencePool, ' '), 'black black', 'two Rebels beside it, not the third')
end

-- An attack bonus against one target only, while the mission says so (Target of Opportunity) ---------------------------
do
  local s = game({rows={'....', '....'}}, {fig('h','rebel',1,1, unit{hero=true, endurance=4}), fig('x','imperial',2,1, unit{health=30}), fig('y','imperial',2,2, unit{health=30})})
  T.addBonus(s, {id='weak-point', target='x', side='rebel', damage=2})
  activate(s, 'h'); must(T.act(s, {type='attack', target='x'}, {random=script({1, 1, 6})})); settle(s) -- red 1, red 1: 4; white blank
  eq(last(s, 'attack').damage, 6, 'against its target')
  must(T.act(s, {type='attack', target='y'}, {random=script({1, 1, 6})})); settle(s)
  eq(last(s, 'attack').damage, 4, 'not against another')
  T.removeBonus(s, 'weak-point'); eq(#s.bonuses, 0)
end

-- Interior spaces (map field interior, proposed): Massive figures cannot enter them in a campaign --------------------------
do
  local map = {rows={'......', '......'}, interior={'5,1', '6,1', '5,2', '6,2'}}
  local walker = unit{size={2,2}, keywords={massive=true}, speed=4}
  local s = game(map, {fig('w','imperial',1,1, walker), fig('h','rebel',6,2)}, {initiative='imperial'})
  local r = T.reach(s, 'w', 4)
  eq(r['3,1:2x2'] and true, true, 'outside, it moves'); eq(r['4,1:2x2'], nil, 'not with a square inside'); eq(r['5,1:2x2'], nil)
  local k = game(map, {fig('w','imperial',1,1, walker), fig('h','rebel',6,2)}, {initiative='imperial', mode='skirmish'})
  yes(T.reach(k, 'w', 4)['4,1:2x2'], 'in a skirmish it may')
  local small = game(map, {fig('a','rebel',4,1), fig('e','imperial',1,2)})
  yes(T.reach(small, 'a', 1)['5,1'], 'other figures go in')
end

-- Answers to the player and agent sessions' notes (Project Memory, contradictions, 12 November 2026) ----------------------
do -- Rebel attacks on objects are legal choices with the ordinary surge step: Aftermath's terminal, fixed block 1, and
   -- 1 more while an Imperial figure is next to it, no defence die
  local s = game({rows={'....', '....'}}, {fig('h','rebel',1,1, unit{hero=true, endurance=4, attack={type='ranged', dice={'blue','blue'}, surges={{cost=1, damage=1}}}}),
    fig('e','imperial',4,2)})
  T.addObject(s, {id='terminal-1', kind='terminal', at={3,1}, health=4, defence={}, block=1, by='rebel', blockBeside={side='imperial', amount=1}})
  activate(s, 'h')
  yes(find(T.legal(s), 'attack', 'target', 'terminal-1'), 'an attack on the terminal is a legal choice')
  must(T.act(s, {type='attack', target='terminal-1'}, {random=script({2, 2})})) -- blue 2, blue 2: a6 d2 s2
  yes(find(T.legal(s), 'surges'), 'the attacker spends the surges'); must(T.act(s, {type='surges', spend={1}}))
  local a = last(s, 'attack'); eq(a.block, 2, 'fixed 1, and 1 for the Imperial figure beside it'); eq(a.dealt, 1)
end
do -- a door lock that stops one side only: Aftermath's doors are locked to the Empire, and the heroes still open them
  local s = game(ROOM, {fig('r','rebel',2,1), fig('e','imperial',2,2)}, {allow={d={imperial=false}}})
  activate(s, 'r'); yes(find(T.legal(s), 'interact', 'target', 'd'), 'a hero opens it')
  local i = game(ROOM, {fig('r','rebel',1,2), fig('e','imperial',2,1)}, {allow={d={imperial=false}}, initiative='imperial'})
  activate(i, 'e'); eq(find(T.legal(i), 'interact', 'target', 'd'), nil, 'an Imperial figure may not')
end
do -- the state check accepts the rules' own end-of-round pause for Self-Destruct
  local s = game({rows={'....'}}, {fig('h','rebel',1,1), fig('p','imperial',4,1, U.probeDroid)}, {mode='campaign'})
  activate(s, 'h'); must(T.act(s, {type='end'}))
  activate(s, 'p'); must(T.act(s, {type='end'}))
  eq(s.pending and s.pending.kind, 'endOfRound', 'the round waits for Self-Destruct'); eq(T.check(s), nil)
end

-- A figure defeated during its activation: its activation immediately ends (Rules Reference, Defeated) ---------------------
do -- Quick Draw defeats a stormtrooper as its activation starts; the group's other figure activates next
  local s = game({rows={'......', '......'}}, {fig('j','rebel',1,1,U.jyn), fig('a','imperial',4,1,unit{health=2}), fig('b','imperial',6,2,unit{health=2})},
    {initiative='imperial'})
  s.figures.b.group = 'g'; s.figures.a.group = 'g'
  s.groups.g = {id='g', side='imperial', figures={'a', 'b'}, activations=1, used=0}
  for i=#s.groupOrder,1,-1 do if s.groupOrder[i]=='a' or s.groupOrder[i]=='b' then table.remove(s.groupOrder, i) end end
  s.groups.a, s.groups.b = nil, nil; s.groupOrder[#s.groupOrder+1] = 'g'
  eq(T.check(s), nil, 'a two-figure group')
  must(T.act(s, {type='activate', group='g', figure='a'}))
  eq(s.pending.kind, 'order', 'Quick Draw'); must(T.act(s, {type='ordered', target='a'}, {random=script({1, 1, 6})})) -- green 1, green 1: 4
  while s.pending and s.pending.kind=='attack' do settle(s) end
  while s.pending and s.pending.kind=='order' do must(T.act(s, {type='ordered'})) end -- Opportunist's move, declined
  eq(s.figures.a.alive, false); eq(T.check(s), nil, 'a legal state')
  eq(s.active and s.active.figure, nil, 'its activation is over')
  yes(find(T.legal(s), 'activate', 'figure', 'b'), 'the group\'s other figure activates next')
end

print('Imperial Assault mission support tests passed')
