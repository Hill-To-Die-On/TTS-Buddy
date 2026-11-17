-- Imperial Assault players: Buddy's rules-based Imperial player (IAImperial), the scripted Rebel player (IARebelBot)
-- and the offline games master that plays a mission through the tactics rules (IAMatch). Hand-built positions with a
-- clearly best move, the hook for the bigger choices, hidden information, and whole games of Aftermath.
for _,f in ipairs({'maps/map.lua', 'maps/aftermath.lua', 'tactics/dice.lua', 'tactics/units.lua', 'tactics/map.lua',
  'tactics/sight.lua', 'tactics/rules.lua', 'missions/mission.lua', 'missions/aftermath.lua', 'player/eval.lua',
  'player/view.lua', 'player/imperial.lua', 'player/rebel.lua', 'runner/runner.lua', 'runner/rules.lua', 'runner/effects.lua', 'player/match.lua'}) do
  dofile('tts/imperial-assault/'..f)
end
local T, P, R, M, A = IATactics, IAImperial, IARebelBot, IAMatch, IAMissions.aftermath

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function sequence(list) -- a random function giving these numbers, then 1s
  local i = 0
  return function(n) i = i+1; local v = list[i] or 1; assert(v>=1 and v<=n); return v end
end
local function keys(list) local out = {} for _,o in ipairs(list) do out[o.key] = true end return out end
local OPEN = {id='open', rows={'..........', '..........', '..........', '..........', '..........'}}

do -- the settings are named numbers, merged over the defaults and checked
  yes(type(P.DEFAULTS.damage)=='number' and type(P.DEFAULTS.wound)=='number' and type(P.DEFAULTS.guard)=='number', 'named weights')
  local s = P.settings({damage=7})
  eq(s.damage, 7); eq(s.wound, P.DEFAULTS.wound, 'others keep the built-in value')
  local bad, why = P.settings({damage=-1}); eq(bad, nil, 'a negative weight is refused'); yes(why)
  bad = P.settings({noSuchWeight=1}); eq(bad, nil, 'an unknown name is refused')
  bad = P.settings({damage='lots'}); eq(bad, nil, 'a weight is a number')
  yes(type(R.DEFAULTS.objective)=='number', 'the Rebel player has named weights too')
end

do -- focus fire: of two heroes in sight, shoot the one nearly wounded
  local s = T.new{map=OPEN, threat=0, threatLevel=2, groups={
    {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1,5}, damage=10}}},
    {id='diala', side='rebel', unit='diala', figures={{id='diala', at={10,5}}}},
    {id='trooper', side='imperial', unit='stormtrooper', figures={{id='st', at={5,1}}}},
  }}
  s.turn = 'imperial'
  local view = IAView.bare(s, 'imperial')
  local c = P.choose(s, nil, view)
  eq(c.type, 'activate')
  yes(T.act(s, c))
  local random = sequence({})
  for _=1,6 do
    if not s.active then break end
    local choice = P.choose(s, nil, IAView.bare(s, 'imperial'))
    yes(keys(T.legal(s))[choice.key], 'a legal choice')
    yes(T.act(s, choice, {random=random}))
  end
  local first
  for _,e in ipairs(s.log) do if e.event=='attackDeclared' and not first then first = e end end
  yes(first, 'it attacks')
  eq(first.target, 'fenn', 'the hero two damage from being wounded')
end

do -- surges: damage when the shot already reaches, accuracy when it would miss
  local function at(distance)
    local s = T.new{map=OPEN, threat=0, threatLevel=2, groups={
      {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1+distance,1}}}},
      {id='trooper', side='imperial', unit='stormtrooper', figures={{id='st', at={1,1}}}},
    }}
    s.turn = 'imperial'
    T.act(s, {type='activate', group='trooper', figure='st'})
    -- blue: 3 accuracy, 1 damage, 1 surge; green: 2 accuracy, 2 damage; black: 1 block
    yes(T.act(s, {type='attack', target='fenn'}, {random=sequence({2, 1, 3})}))
    eq(s.pending and s.pending.stage, 'surges', 'a surge to spend')
    return s, P.choose(s, nil, IAView.bare(s, 'imperial'))
  end
  local s, c = at(4)
  eq(c.type, 'surges'); eq(#c.spend, 1)
  eq(T.surgeAbilities(s.figures.st)[c.spend[1]].damage, 1, '5 accuracy reaches 4 spaces: take the damage')
  s, c = at(6)
  eq(#c.spend, 1)
  eq(T.surgeAbilities(s.figures.st)[c.spend[1]].accuracy, 2, '5 accuracy misses at 6: buy the accuracy')
end

do -- Self-Destruct next to two hurt heroes, not next to a terminal with no hero about
  local function ending(heroes, droidAt)
    local groups = {{id='probe', side='imperial', unit='probeDroid', figures={{id='probe', at=droidAt}}}}
    for _,h in ipairs(heroes) do groups[#groups+1] = {id=h[1], side='rebel', unit=h[1], figures={{id=h[1], at=h[2], damage=h[3]}}} end
    local s = T.new{map=OPEN, threat=0, threatLevel=2, groups=groups}
    s.pending = {kind='endOfRound', decided={}, chooser='imperial'}
    return s
  end
  local s = ending({{'fenn', {4,2}, 10}, {'gaarkhan', {6,2}, 12}}, {5,2})
  local c = P.choose(s, nil, IAView.bare(s, 'imperial'))
  eq(c.type, 'endOfRound'); eq(c.figure, 'probe', 'two heroes two damage from wounded')
  s = ending({{'fenn', {1,5}, 0}}, {9,1})
  c = P.choose(s, nil, IAView.bare(s, 'imperial'))
  eq(c.type, 'endOfRound'); eq(c.figure, nil, 'nobody next to it: keep the droid')
end

-- An Aftermath match with the figures put where a test wants them. place = {id={x,y}}; dead = {ids}.
local function aftermath(o)
  local m = M.new{mission=A, heroes=o.heroes or {'fenn', 'gaarkhan', 'diala'}, seed=o.seed or 1}
  for id,at in pairs(o.place or {}) do
    local f = m.s.figures[id]
    f.x, f.y = -9, -9 -- out of the way while the others move
  end
  for id,at in pairs(o.place or {}) do
    local f = m.s.figures[id]
    f.x, f.y = at[1], at[2]
  end
  for _,id in ipairs(o.dead or {}) do m.s.figures[id].alive = false end
  for k,v in pairs(o.set or {}) do m.s[k] = v end
  eq(T.check(m.s), nil, 'a legal test position')
  return m
end

do -- the match sets Aftermath up: heroes at the entrance, the initial groups, four terminals the Rebels may attack
  local m = M.new{mission=A, seed=3}
  eq(m.s.figures.fenn.side, 'rebel')
  local d = math.max(math.abs(m.s.figures.fenn.x-3), math.abs(m.s.figures.fenn.y-1))
  yes(d<=2, 'the heroes start by the entrance')
  local terminals = 0
  for _,id in ipairs(m.s.objectOrder) do if m.s.objects[id].kind=='terminal' then terminals = terminals+1 end end
  eq(terminals, 4, 'four terminals, as the tactics objects')
  eq(m.s.objects['terminal-1'].unit.health, 4)
  eq(#m.s.objects['terminal-1'].unit.defence, 0, 'no defence die'); eq(m.s.objects['terminal-1'].unit.block, 1, 'a fixed block')
  eq(m.s.objects['terminal-1'].blockBeside.amount, 1, 'a block more beside an Imperial figure')
  eq(m.s.allow['atrium-door'].imperial, false, 'the door is locked to Imperial figures only')
  eq(T.chooser(m.s), 'rebel', 'the Rebels go first in a campaign')
  local legal = M.legal(m)
  yes(#legal>0)
  -- the mission keeps the door shut to Imperial figures, and the Rebels may open it
  local probe = m.s.figures['stormtrooper-1']
  probe.x, probe.y = 6, 6
  m.s.turn = 'imperial'
  T.act(m.s, {type='activate', group='stormtrooper', figure='stormtrooper-1'})
  for _,c in ipairs(M.legal(m)) do yes(not (c.type=='interact' and c.target=='atrium-door'), 'no Imperial figure opens the door') end
end

do -- block the door: a trooper with only its move left steps into the doorway while the heroes are outside
  local m = aftermath{place={fenn={1,2}, gaarkhan={2,2}, diala={3,2}, ['stormtrooper-1']={4,5}, ['stormtrooper-2']={1,4},
    ['stormtrooper-3']={2,4}, ['probeDroid-1']={1,5}, ['officer-1']={3,4}}}
  local s = m.s
  s.turn = 'imperial'
  T.act(s, {type='activate', group='stormtrooper', figure='stormtrooper-1'})
  s.active.did.attack = true; s.active.actions = 1
  local c = P.choose(s, m.tracker, M.view(m, 'imperial'))
  yes(c.type=='move', 'it moves, got '..c.key)
  yes(c.to=='6,6' or c.to=='6,7', 'into the doorway, got '..tostring(c.to))
end

do -- the response to the door opening: reseal it while the heroes are outside, harden the terminals once they are in
  local lockdown = A.events[2].effects[1]
  local function answer(place)
    local m = aftermath{place=place}
    m.s.doors['atrium-door'].open = true
    local q = P.question(m.s, m.tracker, M.view(m, 'imperial'), {kind='choose', effect=lockdown})
    eq(#q.options, 2); eq(q.options[1].letter, 'A'); eq(q.options[2].letter, 'B')
    return P.answer(q, q.answer).id
  end
  eq(answer({fenn={2,2}, gaarkhan={3,2}, diala={4,1}}), 'reseal-door', 'every hero outside')
  eq(answer({fenn={9,6}, gaarkhan={10,6}, diala={9,7}}), 'tougher-terminals', 'every hero through the door')
end

do -- reinforcing: a lost trooper comes back at the point nearest the threatened terminal; the hook may overrule it
  local m = aftermath{place={fenn={4,6}, gaarkhan={5,6}, diala={5,7}, ['officer-1']={9,7}}, dead={'stormtrooper-1'}, set={threat=4}}
  local q = P.question(m.s, m.tracker, M.view(m, 'imperial'), {kind='threat'})
  yes(#q.options>=2, 'more than one plan to choose from')
  local plan = P.answer(q, q.answer)
  local first = plan.actions[1]
  yes(first, 'the rules-based plan spends threat')
  eq(first.kind, 'reinforce'); eq(first.group, 'stormtrooper'); eq(first.point, 'green', 'next to terminal 3')
  local hold
  for _,o in ipairs(q.options) do if #o.actions==0 then hold = o end end
  yes(hold, 'holding the threat is an option')
  eq(P.answer(q, hold.letter), hold, 'a letter picks that plan')
  eq(P.answer(q, 'Z'), plan, 'a letter not offered keeps the rules-based answer')
  eq(P.answer(q, nil), plan, 'no answer keeps the rules-based answer')
  yes(q.text and #q.options[1].text>0, 'each option has words a model can read')
end

do -- the views: no Imperial secrets for the Rebels, no Rebel secrets for the Empire
  local m = M.new{mission=A, seed=5}
  local rebel, imperial = M.view(m, 'rebel'), M.view(m, 'imperial')
  eq(rebel.hidden, nil, 'no reserved groups or unrevealed events in the Rebel view')
  yes(imperial.hidden and #imperial.hidden.reserved==3, 'the Empire knows its reserves')
  yes(imperial.hidden.events and #imperial.hidden.events==2, 'and what the mission has in store')
  eq(imperial.secret, nil); eq(rebel.secret, m.secret.rebel)
  yes(rebel.goals.protect==nil and #rebel.goals.destroy==4, 'the Rebels know what to destroy')
  yes(#imperial.goals.protect==4 and imperial.goals.roundLimit==6 and imperial.goals.woundAll, 'the Empire knows what to protect')
end

do -- whole games: every choice legal, the state legal after each, the game ends; the Empire never reads a Rebel secret
  for _,seed in ipairs({11, 12}) do
    local m = M.new{mission=A, seed=seed, check=true}
    setmetatable(m.secret.rebel, {__index=function() error('the Imperial player read a Rebel secret') end})
    local rebelChoose = R.choose
    local imperialChoose = P.choose
    local seen = 0
    m.players.imperial = function(s, tracker, view)
      eq(view.secret, nil)
      local c = imperialChoose(s, tracker, view)
      yes(keys(M.legal(m))[c.key], 'a legal Imperial choice')
      seen = seen+1
      return c
    end
    m.players.rebel = function(rv)
      local saved = getmetatable(m.secret.rebel)
      setmetatable(m.secret.rebel, nil)
      local c = rebelChoose(rv)
      setmetatable(m.secret.rebel, saved)
      return c
    end
    local result = M.play(m)
    yes(result.winner=='rebel' or result.winner=='imperial', 'seed '..seed..' ends with a winner')
    yes(result.rounds>=1 and result.rounds<=6, 'within six rounds')
    yes(seen>10, 'the Imperial player made the Imperial choices')
    yes(result.choices.imperial>0 and result.choices.rebel>0)
  end
end

do -- three heroes claim Heroic: one starts with a second activation token, and it passes on each round (the tactics)
  local m = M.new{mission=A, seed=21}
  for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do yes(m.s.figures[h].cards and m.s.figures[h].cards.heroic, h..' has Heroic') end
  local function holders()
    local out = {}
    for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do if m.s.groups[h].activations==2 then out[#out+1] = h end end
    return out
  end
  eq(#holders(), 1, 'round 1: one hero claims the second token')
  local first = holders()[1]
  local seen = {}
  while not m.over and m.s.round<4 do
    local round = m.s.round
    M.step(m)
    if m.s.round~=round and not m.over then seen[m.s.round] = holders() end
  end
  if seen[2] then
    eq(#seen[2], 1, 'round 2: one hero has two tokens')
    yes(seen[2][1]~=first, 'the token went to another hero')
  end
  if seen[2] and seen[3] then eq(#seen[3], 1); yes(seen[2][1]~=seen[3][1], 'and on again') end
  yes(seen[2], 'the game reached round 2')
end

do -- the same position gives the same Imperial choice whatever the Rebels keep to themselves
  local m = aftermath{place={fenn={4,6}, gaarkhan={5,6}, diala={5,5}}}
  m.s.turn = 'imperial'
  local a = P.choose(m.s, m.tracker, M.view(m, 'imperial'))
  m.secret.rebel.plan = {target='terminal-4', hands={'a card'}}
  local b = P.choose(m.s, m.tracker, M.view(m, 'imperial'))
  eq(a.key, b.key, 'Rebel secrets change nothing')
end

print('Imperial Assault player tests passed')
