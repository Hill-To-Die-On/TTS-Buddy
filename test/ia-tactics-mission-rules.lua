-- Imperial Assault tactics: three mission rules the shared runner needs underneath (12-13 November 2026), in the shapes
-- missions/*.lua write them: incapacitated figures (Rules Reference, Incapacitated; Captured, Drawn In, Target of
-- Opportunity, Wanted), figures that act after others instead of activating (Breaking Point, Desperate Hour, Last Stand),
-- and locked doors an attribute test opens (Drawn In, Chain of Command; tests on terminals in A New Threat and
-- Captured), with openAllDoors on the real door state.
-- Rolls are scripted: attack dice first, then defence dice. Faces: blue 2: a3 d1 s1, 3: a4 d2, 6: a2 d1; green 2: s1;
-- yellow 3: s1; white 6: blank.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local U = T.UNITS
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function count(opts, typ) local n = 0 for _,o in ipairs(opts) do if o.type==typ then n = n+1 end end return n end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function line(n, rows) local t = {} for i=1,(rows or 1) do t[i] = string.rep('.', n) end return {rows=t} end
local function unit(o) o = o or {}
  return {name='Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, keywords=o.keywords,
    attack=o.attack or {type='ranged', dice={'blue','blue'}, surges={}}, hero=o.hero, endurance=o.endurance}
end
local function fig(id, side, x, y, u, extra) local f = {id=id, side=side, at={x,y}, unit=u or unit()}; for k,v in pairs(extra or {}) do f[k] = v end return f end
local function game(map, figures, o) o = o or {}; o.map = map; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end
local function settle(s)
  while s.pending and s.pending.kind=='attack' do
    local st = s.pending.stage
    if st=='rerolls' or st=='defenceRerolls' then must(T.act(s, {type='reroll'}))
    elseif st=='surges' then must(T.act(s, {type='surges', spend={}}))
    elseif st=='cleave' then must(T.act(s, {type='cleave'}))
    else must(T.act(s, {type='card'})) end
  end
end

-- Incapacitated figures -------------------------------------------------------------------------------------------------
do -- Captured: a hero who would withdraw is incapacitated instead; one action, and only to move
  local s = game(line(6), {fig('fenn','rebel',1,1,'fenn',{wounded=true, damage=10, conditions={'bleeding'}}), fig('a','imperial',3,1), fig('b','imperial',6,1)},
    {initiative='imperial'})
  T.addIncapacitation(s, {id='incapacitated', who='hero', actions=1, only='move'})
  activate(s, 'a'); must(T.act(s, {type='attack', target='fenn'}, {random=script({3, 3, 6})})); settle(s) -- 4 damage; black? no: fenn's black 6: b1
  local f = s.figures.fenn
  eq(f.alive, true, 'still on the map'); yes(f.incapacitated, 'incapacitated'); eq(last(s, 'incapacitated').figure, 'fenn')
  eq(next(f.conditions), nil, 'its conditions are gone'); eq(T.check(s), nil)
  must(T.act(s, {type='end'}))
  -- it neither blocks sight nor can be attacked or hurt; nobody ends a move on it, but its square costs no more to cross
  eq(#T.targets(s, 'b'), 0, 'not a target')
  eq(T.reach(s, 'b', 5)['1,1'], nil, 'no figure ends its move on it')
  T.harm(s, f, 5, 'test'); eq(f.incapacitated and true, true); eq(f.alive, true, 'cannot suffer damage')
  activate(s, 'fenn')
  eq(s.active.actions, 1, 'one action'); yes(find(T.legal(s), 'move'), 'it may move')
  eq(count(T.legal(s), 'attack')+count(T.legal(s), 'rest')+count(T.legal(s), 'interact'), 0, 'and do nothing else')
  must(T.act(s, {type='move', to='2,1'})); eq(s.active.actions, 0, 'its one action spent')
  eq(count(T.legal(s), 'attack'), 0, 'still no attack')
end
do -- Target of Opportunity: listed figures that would be defeated are incapacitated; one action of any kind
  local s = game(line(6), {fig('h','rebel',1,1), fig('sab','rebel',3,1,U.rebelSaboteur), fig('e','imperial',6,1)}, {initiative='imperial'})
  T.addIncapacitation(s, {id='saboteurs-incapacitated', who={'sab'}, actions=1})
  T.harm(s, s.figures.sab, 10, 'test')
  yes(s.figures.sab.incapacitated, 'incapacitated, not defeated'); eq(s.figures.sab.alive, true)
  T.harm(s, s.figures.h, 10, 'test'); eq(s.figures.h.alive, false, 'a figure not listed is defeated as usual')
  T.removeIncapacitation(s, 'saboteurs-incapacitated'); eq(#s.incapacitation, 0)
  T.endIncapacitation(s, 'sab'); no(s.figures.sab.incapacitated, 'the mission may end it')
end
do -- Wanted writes the one action as actions={'move'}
  local s = game(line(6), {fig('fenn','rebel',1,1,'fenn',{wounded=true}), fig('e','imperial',6,1)})
  T.addIncapacitation(s, {id='incapacitated', who='hero', actions={'move'}})
  T.incapacitate(s, 'fenn')
  activate(s, 'fenn'); eq(s.active.actions, 1); eq(count(T.legal(s), 'rest'), 0, 'only a move')
end

-- Figures that act after others ---------------------------------------------------------------------------------------------
do -- Last Stand: Vader does not activate as usual; he takes 1 action after each hero's activation
  local s = game(line(8), {fig('fenn','rebel',1,1,'fenn'), fig('diala','rebel',2,1,'diala'), fig('v','imperial',8,1,U.vader), fig('st','imperial',6,1,U.stormtrooper)},
    {initiative='rebel'})
  T.addActsAfter(s, {id='vader-acts-after-heroes', figure='vader', after='hero', actions=1})
  eq(find(T.legal(s), 'activate', 'figure', 'v'), nil, 'he never activates as usual')
  activate(s, 'fenn'); must(T.act(s, {type='end'}))
  eq(s.active.figure, 'v', 'after a hero, Vader'); eq(s.active.actions, 1, 'one action'); eq(T.chooser(s), 'imperial'); eq(T.check(s), nil)
  must(T.act(s, {type='move', to='7,1'})); eq(s.active.actions, 0); must(T.act(s, {type='end'}))
  eq(s.active and s.active.figure, nil); eq(T.chooser(s), 'imperial', 'then the Imperial turn, as after any hero')
  activate(s, 'st'); must(T.act(s, {type='end'}))
  eq(s.active and s.active.figure, nil, 'nothing after an Imperial group'); eq(T.chooser(s), 'rebel')
  activate(s, 'diala'); must(T.act(s, {type='end'})); eq(s.active.figure, 'v', 'after the next hero, again')
  must(T.act(s, {type='end'}))
  eq(s.round, 2, 'the round ends without Vader ever being ready')
end
do -- Desperate Hour: Weiss takes 1 action after each Imperial group's activation
  local s = game(line(8, 3), {fig('fenn','rebel',1,1,'fenn'), fig('w','imperial',7,1,U.weiss), fig('st','imperial',6,3,U.stormtrooper)}, {initiative='imperial'})
  T.addActsAfter(s, {id='weiss-acts-after-imperials', figure='weiss', after='imperial-group', actions=1})
  activate(s, 'st'); must(T.act(s, {type='end'})); eq(s.active.figure, 'w'); must(T.act(s, {type='end'}))
  eq(T.chooser(s), 'rebel', 'then the Rebels')
  T.removeActsAfter(s, 'weiss-acts-after-imperials')
  activate(s, 'fenn'); must(T.act(s, {type='end'})); yes(find(T.legal(s), 'activate', 'figure', 'w'), 'with the rule off he activates as usual')
end

-- Doors an attribute test opens; opening every door ------------------------------------------------------------------------
do -- Drawn In: doors locked to Rebel figures; a Rebel figure interacts and tests Strength or Tech; a pass opens it
  local map = {rows={'...', '...'}, doors={{id='door', at='2,1 E'}}}
  local s = game(map, {fig('fenn','rebel',2,1,'fenn'), fig('e','imperial',3,2)}, {allow={door={rebel=false}}})
  T.addTest(s, {id='open-door', target='door', by='rebel', attributes={'strength', 'tech'}, successes=1})
  activate(s, 'fenn')
  yes(find(T.legal(s), 'interact', 'option', 'strength'), 'test Strength'); yes(find(T.legal(s), 'interact', 'option', 'tech'), 'or Tech')
  eq(count(T.legal(s), 'interact'), 2, 'the lock stops a plain interact')
  must(T.act(s, {type='interact', target='door', option='tech'}, {random=script({6, 3})})) -- tech blue, green: blue 6, green 3: no surge
  eq(s.doors.door.open, false, 'failed'); eq(last(s, 'test').passed, false)
  must(T.act(s, {type='interact', target='door', option='strength'}, {random=script({2, 6})})) -- blue 2: a surge
  eq(s.doors.door.open, true, 'a pass opens it'); eq(last(s, 'doorOpened').cause, 'test')
end
do -- Chain of Command: 2 successes; a failed test leaves its successes for the next try (Attribute Tests)
  local map = {rows={'...', '...'}, doors={{id='operations-door', at='2,1 E'}}}
  local s = game(map, {fig('fenn','rebel',2,1,'fenn'), fig('e','imperial',3,2)}, {allow={['operations-door']={rebel=false}}})
  T.addTest(s, {id='open-door', target='operations-door', by='rebel', attributes={'strength', 'tech'}, successes=2})
  activate(s, 'fenn')
  must(T.act(s, {type='interact', target='operations-door', option='tech'}, {random=script({2, 3})})) -- one success
  eq(s.doors['operations-door'].open, false)
  must(T.act(s, {type='interact', target='operations-door', option='tech'}, {random=script({2, 3})})) -- one more: 2
  eq(s.doors['operations-door'].open, true)
end
do -- A test on a terminal (Captured, A New Threat by colour): logged for the mission, which decides what a pass does
  local map = {rows={'....'}, points={{kind='terminal', id='red', colour='red', at='2,1'}}}
  local s = game(map, {fig('fenn','rebel',1,1,'fenn'), fig('e','imperial',4,1)})
  T.addTest(s, {id='investigate', target='red', by='hero', byColour={red={attributes={'strength'}, successes=2}}})
  activate(s, 'fenn'); yes(find(T.legal(s), 'interact', 'option', 'strength'))
  must(T.act(s, {type='interact', target='red', option='strength'}, {random=script({2, 2})})) -- blue 2, green 2: two surges
  local t = last(s, 'test'); eq(t.passed, true); eq(t.rule, 'investigate'); eq(t.subject, 'red')
end
do -- openAllDoors acts on the real doors
  local map = {rows={'....'}, doors={{id='d1', at='1,1 E'}, {id='d2', at='3,1 E'}}}
  local s = game(map, {fig('fenn','rebel',1,1,'fenn'), fig('e','imperial',4,1)})
  T.openAllDoors(s, 'mission')
  yes(s.doors.d1.open and s.doors.d2.open, 'every door open'); eq(last(s, 'doorOpened').cause, 'mission')
  yes(T.reach(s, 'fenn', 3)['4,1'] or T.reach(s, 'fenn', 3)['3,1'], 'and passable')
end

print('Imperial Assault mission rules tests passed')
