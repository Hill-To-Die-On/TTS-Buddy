-- Imperial Assault: the games master's play of a mission at the table (tts/imperial-assault/agent/play.lua) on
-- Aftermath, with Buddy's players (tts/imperial-assault/player/) asked its questions. Pure Lua; run with Fengari by
-- src/run-lua.js.
local files = {'tts/imperial-assault/maps/map.lua'}
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do files[#files+1] = 'tts/imperial-assault/tactics/'..f..'.lua' end
for _,f in ipairs({'tts/imperial-assault/maps/aftermath.lua', 'tts/imperial-assault/missions/mission.lua', 'tts/imperial-assault/missions/aftermath.lua',
  'tts/imperial-assault/player/eval.lua', 'tts/imperial-assault/player/view.lua', 'tts/imperial-assault/player/imperial.lua',
  'tts/imperial-assault/player/rebel.lua', 'tts/imperial-assault/agent/play.lua'}) do files[#files+1] = f end
for _,f in ipairs(files) do dofile(f) end
local T, P = IATactics, IAPlay
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end
local function find(list, pred) for _,a in ipairs(list) do if pred(a) then return a end end end
local function any(news, part) for _,l in ipairs(news or {}) do if string.find(l, part, 1, true) then return true end end return false end

local TWO = {{unit='fenn', seat='Blue'}, {unit='gaarkhan', seat='Red'}}
local THREE = {{unit='fenn', seat='Blue'}, {unit='gaarkhan', seat='Red'}, {unit='diala', seat='Green'}}
local function fresh(heroes, random) return P.new{mission=IAMissions.aftermath, heroes=heroes or TWO, random=random or math.random} end
local function act(p, pred, label)
  local c = find(P.legal(p), pred)
  assert(c, 'no legal choice for '..(label or '?'))
  local ok, news = P.act(p, c)
  assert(ok, tostring(news))
  assert(P.check(p)==nil, P.check(p))
  return news
end
local function put(p, id, x, y) local f = p.s.figures[id]; f.x, f.y = x, y end
-- Plays on until pred holds: takes the first decision, ends activations, activates the next figure.
local function until_(p, pred, limit)
  for _=1,(limit or 300) do
    if pred() then return true end
    local list = P.legal(p)
    local pick = find(list, function(c) return c.type=='decide' end) or find(list, function(c) return c.type=='end' end)
      or find(list, function(c) return c.type=='activate' end) or list[1]
    assert(pick, 'nothing to choose')
    assert(P.act(p, pick))
  end
  return pred()
end

-- Setting up ---------------------------------------------------------------------------------------------------------
local p = fresh()
local s = p.s
eq(s.round, 1); eq(s.threat, 0); eq(s.threatLevel, 2); eq(s.turn, 'rebel')
eq(s.figures['stormtrooper-1'].x, 2); eq(s.figures['stormtrooper-1'].y, 4)
eq(s.figures['probeDroid-1'].x, 3); eq(s.figures['officer-1'].y, 7)
eq(s.groups.fenn.activations, 2, 'two heroes activate twice')
assert(math.abs(s.figures.fenn.x-3)+math.abs(s.figures.fenn.y-1)<=2, 'heroes start at the entrance')
-- Terminals are the tactics' attackable objects, as in the offline games master, with the mission rule's defence:
-- a fixed block of 1, no defence die, and 1 more block while an Imperial figure is next to one.
local t1 = s.objects['terminal-1']
assert(P.isObject(t1), 'terminal 1 is an object'); eq(s.figures['terminal-1'], nil, 'not a figure')
eq(t1.unit.health, 4); eq(t1.x, 7); eq(t1.y, 2); eq(t1.unit.block, 1); eq(#t1.unit.defence, 0, 'no defence die')
eq(t1.blockBeside.side, 'imperial'); eq(t1.blockBeside.amount, 1); eq(t1.by, 'rebel')
eq(#p.reserve, 3); eq(p.activePoints.red, false); eq(p.activePoints.green, true)
eq(P.chooser(p), 'rebel'); eq(P.chooserSeat(p), nil, 'any Rebel seat may start'); eq(#P.readySeats(p), 2)
eq(fresh(THREE).s.groups.fenn.activations, 1, 'three heroes activate once')
-- Fewer than four heroes (tactics/README.md): each of two holds Legendary (+10 health, two activations); each of three
-- holds Heroic (+3 health), and the Rebels choose at setup which hero starts with the second activation token.
local baseFenn = T.UNITS.fenn.health
eq(s.figures.fenn.cards.legendary, true, 'Fenn holds Legendary'); eq(s.figures.gaarkhan.cards.legendary, true)
eq(T.stat(s.figures.fenn, 'health'), baseFenn+10, 'Legendary: +10 health')
local three = fresh(THREE)
for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do eq(three.s.figures[h].cards.heroic, true, h..' holds Heroic') end
eq(T.stat(three.s.figures.fenn, 'health'), baseFenn+3, 'Heroic: +3 health')
local startQ = P.question(three)
eq(startQ and startQ.kind, 'token', 'the Rebels choose who starts with the second token')
eq(#startQ.options, 3, 'any of the three heroes')
eq(P.chooserSeat(three), 'Blue', 'asked of a Rebel seat, so the table waits for someone')
local starter = find(P.legal(three), function(c) return string.find(c.label, 'Diala', 1, true) end)
assert(starter, 'Diala may start with it')
act(three, function(c) return c.key==starter.key end)
eq(three.s.groups.diala.activations, 2); eq(three.s.groups.fenn.activations, 1)
-- A campaign's own hero cards (the record's class cards and rewards) go on the heroes too.
local carded = P.new{mission=IAMissions.aftermath, heroes=TWO, heroCards={fenn={'legendary', 'rebelElite'}}}
eq(carded.s.figures.fenn.cards.rebelElite, true, 'a class card from the record'); eq(carded.s.figures.fenn.cards.legendary, true)
eq(T.stat(carded.s.figures.fenn, 'health'), baseFenn+10+3, 'Legendary and Rebel Elite both count')
eq(carded.s.figures.gaarkhan.cards.legendary, true, 'and Legendary by the hero count where the record gives no cards')
-- Both players read the play through IAView, as they do offline.
local iv = IAView.of(p, 'imperial')
eq(#iv.hidden.reserved, 3, 'the Empire knows its reserves'); eq(#iv.goals.protect, 4); eq(iv.goals.roundLimit, 6)
local rv = IAView.of(p, 'rebel')
eq(rv.hidden, nil, 'the Rebels do not'); eq(#rv.goals.destroy, 4)
local pt = P.publicTracker(p)
eq(#pt.mission.events, 0, 'no unrevealed event in the Rebels\' tracker'); eq(pt.mission.setup.reserved, nil)
print('Imperial Assault play setup tests passed')

eq(P.label(p, {type='activate', group='fenn', figure='fenn'}), 'Activate Fenn Signis')
eq(P.figureName(p, 'stormtrooper-2'), 'Stormtrooper 2'); eq(P.figureName(p, 'terminal-3'), 'the terminal 3')
eq(P.objectName(p, 'atrium-door'), 'the Atrium door')

-- Doors locked to the Empire, open to the Rebels; terminals attacked, not used -----------------------------------------
p = fresh(); s = p.s
s.turn = 'imperial'
put(p, 'officer-1', 6, 7)
act(p, function(c) return c.type=='activate' and c.figure=='officer-1' end)
assert(not find(P.legal(p), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'Imperial figures may not open the door')
assert(not find(T.legal(s), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'the lock reaches the tactics, for the Empire only')
p = fresh(); s = p.s
put(p, 'fenn', 6, 6); put(p, 'gaarkhan', 4, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
assert(find(P.legal(p), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'a hero may open it')
assert(not find(P.legal(p), function(c) return c.type=='interact' and string.find(c.target, 'terminal', 1, true) end), 'terminals are not used')
print('Imperial Assault play door tests passed')

-- Fortified: three decisions for the Empire, asked of Buddy's Imperial player --------------------------------------------
local news = act(p, function(c) return c.type=='interact' and c.target=='atrium-door' end, 'open the door')
assert(any(news, 'opens the Atrium door')); assert(any(news, 'reserves arrive'))
eq(p.fired[1], 'fortified')
eq(P.chooser(p), 'imperial'); eq(P.chooserSeat(p), 'Black')
local q = P.question(p)
eq(q.kind, 'deployPoint'); eq(#q.options, 2); assert(q.answer, 'the rules-based answer')
local choices = P.legal(p)
eq(choices[1].type, 'decide'); eq(choices[1].letter, 'A'); has(choices[1].label, 'yellow')
act(p, function(c) return c.type=='decide' and c.letter==q.answer end, 'the E-Web point')
local eweb = s.figures['eweb-1']
assert(eweb, 'the E-Web deployed'); eq(eweb.conditions.focused, true)
q = P.question(p); eq(q.kind, 'deployArea')
act(p, function(c) return c.type=='decide' and c.option==1 end, 'the Stormtroopers')
q = P.question(p); eq(q.kind, 'deployArea')
act(p, function(c) return c.type=='decide' and c.option==1 end, 'the Officer')
assert(s.figures['stormtrooper-2-1'], 'the reserved Stormtroopers deployed'); assert(s.figures['officer-2-1'], 'the reserved Officer deployed')
eq(#p.reserve, 0)
eq(P.chooser(p), 'rebel', 'back to Fenn')
-- The round ends: Lockdown, then the threat plan.
assert(until_(p, function() return p.decisions[1] and P.question(p).kind=='choose' end), 'Lockdown asks the Empire')
eq(p.fired[2], 'lockdown')
local reseal = find(P.legal(p), function(c) return c.type=='decide' and string.find(c.label, 'shuts', 1, true) end)
assert(reseal, 'the reseal option: '..P.legal(p)[1].label)
news = act(p, function(c) return c.key==reseal.key end)
assert(any(news, 'The Empire chooses: '), table.concat(news, ' | '))
eq(s.doors['atrium-door'].open, false); eq(p.activePoints.red, true); eq(p.lockedToRebel['atrium-door'], true)
local door = s.objects['atrium-door']
assert(door and door.door=='atrium-door' and door.unit.health==8 and #door.unit.defence==1, 'the resealed door is an object to attack')
eq(p.chosen[1], 'reseal-door', 'the result records the choice')
print('Imperial Assault play event tests passed')

-- Attacking terminals to the Rebel win --------------------------------------------------------------------------------------
-- A rigged die: every roll shows face 3 (blue: 4 accuracy 2 damage; green: 1 accuracy 2 damage; black: 1 block).
p = fresh(nil, function() return 3 end); s = p.s
for _,id in ipairs({'stormtrooper-1', 'stormtrooper-2', 'stormtrooper-3', 'probeDroid-1', 'officer-1'}) do T.harm(s, s.figures[id], 99, 'test') end
p.seen = #s.log
put(p, 'fenn', 4, 6); put(p, 'gaarkhan', 5, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
local hit = find(P.legal(p), function(c) return c.type=='attack' and c.target=='terminal-3' end)
assert(hit, 'Fenn may attack the terminal at 3,7')
eq(P.label(p, hit), 'Fenn Signis attacks the terminal 3')
act(p, function(c) return c.key==hit.key end)
while s.pending do act(p, function(c) return c.type=='surges' or c.type=='reroll' end, 'the attack steps') end
eq(s.objects['terminal-3'].damage, 3, 'four damage less the fixed block of 1')
-- No defence dice, so the line says so and gives the fixed block (seen live as "Defence: .").
assert(any(p.news, 'Defence: no dice, 1 block. Result: 3 damage.'), table.concat(p.news, ' | '))
act(p, function(c) return c.type=='attack' and c.target=='terminal-3' end, 'a hero attacks twice')
while s.pending do act(p, function(c) return c.type=='surges' or c.type=='reroll' end) end
eq(s.objects['terminal-3'].alive, false)
assert(any(p.news, 'The terminal 3 is destroyed.'), table.concat(p.news, ' | '))
eq(p.tracker.history[#p.tracker.history].on, 'destroyed')
-- Next to an Imperial figure a terminal blocks one more.
local g = fresh(nil, function() return 3 end)
put(g, 'fenn', 4, 6); put(g, 'probeDroid-1', 2, 6)
act(g, function(c) return c.type=='activate' and c.figure=='fenn' end)
act(g, function(c) return c.type=='attack' and c.target=='terminal-3' end)
while g.s.pending do act(g, function(c) return c.type=='surges' or c.type=='reroll' end) end
eq(g.s.objects['terminal-3'].damage, 2, 'one more block with the Probe Droid next to it')
assert(any(g.news, 'Defence: no dice, 2 block.'), table.concat(g.news, ' | '))
-- The others by report, then the win.
for _,t in ipairs({'terminal-1', 'terminal-2'}) do P.fact(p, {on='destroyed', object=t}) end
eq(p.over, nil)
local final = P.fact(p, {on='destroyed', object='terminal-4'})
eq(p.over.winner, 'rebel'); eq(p.over.id, 'terminals-destroyed')
assert(any(final, 'the Rebels win'), table.concat(final, ' | '))
local card = find(p.result.effects, function(e) return e.kind=='missionCard' end)
eq(card.card, 'A New Threat')
assert(find(p.result.effects, function(e) return e.kind=='xp' end))
eq(p.result.facts.roundsPlayed, 1)
eq(#P.legal(p), 0)
print('Imperial Assault play terminal tests passed')

-- The Empire wins: every hero wounded, or round 6 over ---------------------------------------------------------------------
p = fresh(); s = p.s
-- (Legendary: each hero's health includes its +10.)
T.harm(s, s.figures.fenn, T.stat(s.figures.fenn, 'health'), 'test')
act(p, function(c) return c.type=='activate' and c.figure=='gaarkhan' end)
T.harm(s, s.figures.gaarkhan, T.stat(s.figures.gaarkhan, 'health'), 'test')
act(p, function(c) return c.type=='end' end)
eq(p.over and p.over.winner, 'imperial'); eq(p.over.id, 'outlasted')
p = fresh(); s = p.s
assert(until_(p, function() return p.over end, 3000), 'round 6 ends it')
eq(p.over.winner, 'imperial'); eq(p.result.round, 6)
print('Imperial Assault play ending tests passed')

-- The status phase: Buddy's Imperial player's threat plan; three heroes pass the token ---------------------------------------
p = fresh(THREE); s = p.s
s.threat = 5
T.harm(s, s.figures['stormtrooper-2'], 3, 'test')
p.seen = #s.log
assert(until_(p, function() return p.decisions[1] and P.question(p).kind=='threat' end), 'the threat plan')
eq(s.threat, 7, 'threat rose by 2 first')
q = P.question(p)
assert(#q.options>=2, 'a plan and holding back')
local before = s.threat
act(p, function(c) return c.type=='decide' and c.letter==q.answer end, 'the rules-based plan')
assert(s.figures['stormtrooper-2'].alive and s.threat<before, 'the plan reinforced the Stormtroopers')
-- Then Heroic: the hero holding the second token must give it to another hero, in the tactics' end-of-round window.
eq(p.decisions[1], nil, 'no question of the play\'s own: the tactics asks it')
eq(P.chooser(p), 'rebel')
local holder = nil
for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do if s.groups[h].activations==2 then holder = h end end
assert(holder, 'a hero holds the token')
local passes = {}
for _,c in ipairs(P.legal(p)) do if c.type=='card' and c.card=='heroic' then passes[#passes+1] = c end end
eq(#passes, 2, 'to either of the other heroes, and no passing on it')
eq(P.chooserSeat(p), p.seatOf[holder], 'the holder\'s seat gives it')
has(P.label(p, passes[1]), 'gives the second activation token to')
act(p, function(c) return c.key==passes[1].key end)
local holders = 0
for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do if s.groups[h].activations==2 then holders = holders+1 end end
eq(holders, 1, 'one hero holds the second token')
eq(s.groups[holder].activations, 1, 'and not the one that held it')
print('Imperial Assault play status phase tests passed')

-- What the mission keeps back: rules switched off, endings an event reveals, points not yet open --------------------------
-- A copy of Aftermath with one of each (the ending hidden=true, as the format marks one), and the Fortified event
-- switching the rule on, revealing the ending (revealEnding) and closing a yellow point.
local function deep(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = deep(x) end return out end
local function secretive()
  local m = deep(IAMissions.aftermath)
  m.id = 'secretive'
  m.rules[#m.rules+1] = {id='hidden-rule', active=false, text='SECRET-RULE: the reserves fight twice as hard.'}
  m.map.points[#m.map.points+1] = {id='hidden-point', kind='deployment', colour='blue', at='11,7', active=false}
  m.endings[#m.endings+1] = {id='secret-win', winner='imperial', hidden=true, when={on='endOfRound', round=99},
    text='SECRET-ENDING: the Empire also wins if the base stands at round 99.', effects={}}
  local fortified = m.events[1]
  fortified.effects[#fortified.effects+1] = {kind='enableRule', rule='hidden-rule'}
  fortified.effects[#fortified.effects+1] = {kind='deactivatePoint', point='yellow-1'}
  fortified.effects[#fortified.effects+1] = {kind='revealEnding', ending='secret-win'}
  fortified.effects[#fortified.effects+1] = {kind='setFlag', flag='alarm', value=true}
  return m
end
IAMissions.secretive = secretive()
p = P.new{mission=IAMissions.secretive, heroes=TWO}; s = p.s
local rulesNow = table.concat(P.publicRules(p), ' | ')
assert(not string.find(rulesNow, 'SECRET-RULE', 1, true), 'a rule switched off is not shown: '..rulesNow)
has(rulesNow, 'Rebel figures may attack the terminals')
local endingsNow = table.concat(P.publicEndings(p), ' | ')
assert(not string.find(endingsNow, 'SECRET-ENDING', 1, true), 'an ending an event reveals is not shown before it')
has(endingsNow, 'Every terminal is destroyed')
local pointsNow = {} for _,id in ipairs(P.openPoints(p)) do pointsNow[id] = true end
assert(pointsNow.green and pointsNow['yellow-1'] and not pointsNow.red and not pointsNow['hidden-point'], 'only open points')
-- The Rebels' tracker is a whitelist: nothing switched off, unrevealed, closed or dealt in secret.
local pub = P.publicTracker(p)
for _,r in ipairs(pub.mission.rules) do assert(r.id~='hidden-rule', 'no rule switched off in the Rebels\' tracker') end
for _,e in ipairs(pub.mission.endings) do assert(e.id~='secret-win', 'no unrevealed ending in the Rebels\' tracker') end
for _,pt in ipairs(pub.mission.map.points) do assert(pt.active~=false, 'no closed point in the Rebels\' tracker') end
eq(pub.mission.setup.reserved, nil); eq(pub.mission.setup.deal, nil); eq(#pub.mission.events, 0)
-- Fortified switches the rule on (said then), reveals the ending and closes a point; none of it is a reward.
put(p, 'fenn', 6, 6); put(p, 'gaarkhan', 4, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
news = act(p, function(c) return c.type=='interact' and c.target=='atrium-door' end)
assert(any(news, 'SECRET-RULE'), 'the rule is announced when it is switched on: '..table.concat(news, ' | '))
assert(any(news, 'SECRET-ENDING'), 'and the ending when it is revealed')
has(table.concat(P.publicRules(p), ' | '), 'SECRET-RULE')
has(table.concat(P.publicEndings(p), ' | '), 'SECRET-ENDING')
eq(p.activePoints['yellow-1'], false, 'the point closes')
eq(p.tracker.flags.alarm, true, 'the tracker keeps its own state')
for _,e in ipairs(p.rewards) do assert(e.kind~='enableRule' and e.kind~='deactivatePoint' and e.kind~='setFlag', 'not a reward: '..e.kind) end
while p.decisions[1] do act(p, function(c) return c.type=='decide' end) end
-- The result carries only campaign effects.
P.fact(p, {on='heroesWounded'})
for _,e in ipairs(p.result.effects) do
  assert(({xp=1, credits=1, influence=1, missionCard=1, reward=1, ally=1, villain=1, forced=1})[e.kind], 'a campaign effect: '..tostring(e.kind))
end
print('Imperial Assault play hidden mission text tests passed')

-- A mission's choice goes back to the tracker (IAMission.choose), which keeps its own state and its once-only options.
p = fresh(); s = p.s
put(p, 'fenn', 6, 6); put(p, 'gaarkhan', 4, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
act(p, function(c) return c.type=='interact' and c.target=='atrium-door' end)
assert(until_(p, function() return p.decisions[1] and P.question(p).kind=='choose' end), 'Lockdown')
local d = p.decisions[1]
assert(d.ref, 'the decision carries the tracker\'s choice reference')
eq(next(p.tracker.pending)~=nil, true, 'the tracker holds the choice open')
act(p, function(c) return c.type=='decide' and string.find(c.label, 'shuts', 1, true) end)
eq(next(p.tracker.pending), nil, 'answered through the tracker')
eq(s.doors['atrium-door'].open, false)
print('Imperial Assault play tracker choice tests passed')

-- Every Core campaign mission sets up at the table: per-group positions, attackable doors on a doorway square, health
-- in threat levels, heroes with no entrance.
dofile('tts/imperial-assault/missions/campaign.lua'); dofile('tts/imperial-assault/missions/core-campaign.lua')
local ids = {}
for id in pairs(IACampaigns.core.missions) do ids[#ids+1] = id end
table.sort(ids)
local KNOWN = {}
local setUp = 0
for _,id in ipairs(ids) do
  dofile('tts/imperial-assault/missions/'..id..'.lua')
  dofile('tts/imperial-assault/maps/'..IAMissions[id].map.grid..'.lua')
  local ok, why = pcall(P.new, {mission=IAMissions[id], heroes=THREE})
  if KNOWN[id] then
    assert(not ok and string.find(tostring(why), KNOWN[id], 1, true), id..' sets up now: take it off the known list ('..tostring(why)..')')
  else
    assert(ok, id..' does not set up: '..tostring(why))
    assert(P.check(why)==nil, id..': '..tostring(P.check(why)))
    setUp = setUp+1
  end
end
eq(setUp, #ids)
print('Every Core campaign mission sets up')

-- Seeded plays to the end, both sides by Buddy's players, checked after every choice ---------------------------------------
for seed=1,3 do
  math.randomseed(seed)
  local q = fresh(seed==2 and THREE or nil, math.random)
  local steps = 0
  while not q.over and steps<3000 do
    steps = steps+1
    local side = P.chooser(q)
    local pick
    local qq = P.question(q)
    if qq then pick = find(P.legal(q), function(c) return c.letter==qq.answer end)
    elseif side=='imperial' then
      local view = IAView.of(q, 'imperial'); view.legal = P.legal(q)
      pick = IAImperial.choose(q.s, q.tracker, view)
    else
      local view = IAView.of(q, 'rebel'); view.legal = P.legal(q)
      pick = IARebelBot.choose(q.s, P.publicTracker(q), view)
    end
    assert(pick, 'seed '..seed..': no pick at step '..steps)
    local ok, why = P.act(q, pick)
    assert(ok, 'seed '..seed..': '..tostring(why))
    local err = P.check(q)
    assert(err==nil, 'seed '..seed..': '..tostring(err))
  end
  assert(q.over, 'seed '..seed..' never ended')
end
print('3 seeded Aftermath plays with Buddy\'s players passed')
print('Imperial Assault play tests passed')
