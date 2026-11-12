-- The Rebel Buddy (IARebel): Buddy playing one hero beside a person. Its own choices are legal and its own; a choice
-- for the person's hero is a proposal; it shares out objectives, waits for a better placed person, covers the
-- person's hero, keeps out of their way, never sees the Empire's secrets, and makes its own stage choices.
for _,f in ipairs({'maps/map.lua', 'maps/aftermath.lua', 'tactics/dice.lua', 'tactics/units.lua', 'tactics/map.lua',
  'tactics/sight.lua', 'tactics/rules.lua', 'missions/mission.lua', 'missions/aftermath.lua', 'campaign/cards.lua',
  'player/eval.lua', 'player/view.lua', 'player/imperial.lua', 'player/rebel.lua', 'player/match.lua'}) do
  dofile('tts/imperial-assault/'..f)
end
local T, R, B, M = IATactics, IARebel, IARebelBot, IAMatch

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function keys(list) local out = {} for _,o in ipairs(list) do out[o.key] = true end return out end
local function cheb(a, x, y) return math.max(math.abs(a[1]-x), math.abs(a[2]-y)) end

-- An open yard with a terminal at each end, for teammate positions (our own test map and mission).
IAMap.define{id='team-yard', name='Team yard', trust='test', sure='high', how='made up for tests',
  rows={'............', '............', '............', '............', '............', '............'},
  points={{kind='entrance', at='6,1'}, {kind='terminal', id='t-west', at='1,4'}, {kind='terminal', id='t-east', at='12,4'},
    {kind='deployment', id='green', colour='green', at='6,6'}}}
local TEAM = {id='team-yard', name='Team yard', campaign='test', kind='test', trust='test', source='made up for tests',
  map={grid='team-yard', objects={{id='t-west', kind='terminal', at='1,4'}, {id='t-east', kind='terminal', at='12,4'}},
    points={{id='entrance', kind='entrance', at='6,1'}, {id='green', kind='deployment', colour='green', at='6,6'}}},
  setup={threat=0, round=1, threatLevel=2, heroes='entrance', initial={'stormtrooper'}, reserved={}, open=0,
    positions={stormtrooper={'5,6', '6,6', '7,6'}}},
  rules={{id='attack-terminals', by='rebel', target='terminal', health=4, defence={'black'}}},
  events={},
  endings={{id='destroyed', winner='rebel', when={on='destroyed', all='terminal'}},
    {id='outlasted', winner='imperial', when={any={{on='endOfRound', round=6}, {on='heroesWounded'}}}}},
  story={intro='A test.', rebelWin='Rebels.', imperialWin='Empire.'}}

-- A match with the person on the first hero and the Buddy on the second, the figures put where a test wants them.
local function team(person, buddy, place)
  local m = M.new{mission=TEAM, heroes={person, buddy}, seed=1,
    rebels={{id='person', kind='person', heroes={person}}, {id='buddy', kind='buddy', heroes={buddy}}}}
  for id in pairs(place or {}) do m.s.figures[id].x, m.s.figures[id].y = -9, -9 end
  for id,at in pairs(place or {}) do m.s.figures[id].x, m.s.figures[id].y = at[1], at[2] end
  eq(T.check(m.s), nil, 'a legal test position')
  m.s.turn = 'rebel'
  return m
end
local function viewFor(m, own, partners, extra)
  local v = M.view(m, 'rebel')
  v.own, v.partners, v.declined = own, partners, {}
  for k,x in pairs(extra or {}) do v[k] = x end
  return v
end
local troopersAway = {['stormtrooper-1']={5,6}, ['stormtrooper-2']={6,6}, ['stormtrooper-3']={7,6}}
local function with(t, more) local out = {} for k,v in pairs(t) do out[k] = v end for k,v in pairs(more) do out[k] = v end return out end

do -- named settings, checked like the Empire's
  yes(type(R.DEFAULTS.cover)=='number' and type(R.DEFAULTS.shareOut)=='number' and type(R.DEFAULTS.blockPartner)=='number')
  eq(R.settings({cover=5}).cover, 5); eq(R.settings({cover=5}).objective, R.DEFAULTS.objective)
  eq(R.settings({nope=1}), nil, 'an unknown name is refused'); eq(R.settings({cover=-2}), nil, 'a negative weight is refused')
end

do -- whose choice it is
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={2,3}, gaarkhan={6,3}}))
  eq(R.concerns(m.s), nil, 'which hero activates is the Rebels\' choice together')
  T.act(m.s, {type='activate', group='gaarkhan', figure='gaarkhan'})
  eq(R.concerns(m.s), 'gaarkhan')
end

do -- sharing out: the person's hero is next to the west terminal, so the Buddy heads east (a script would go west)
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={2,4}, gaarkhan={5,2}}))
  T.act(m.s, {type='activate', group='gaarkhan', figure='gaarkhan'})
  local c, why = R.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}))
  yes(c.to, 'it moves (or charges) first, got '..c.key)
  local x, y = T.parsePos(c.to)
  yes(cheb({12,4}, x, y)<cheb({12,4}, 5, 2), 'towards the east terminal, got '..c.to)
  yes(type(why)=='string' and #why>0, 'with a one-line reason')
  local s2 = B.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}))
  yes(s2.to, 'the script moves too, got '..s2.key)
  local x2, y2 = T.parsePos(s2.to)
  yes(cheb({1,4}, x2, y2)<cheb({1,4}, 5, 2), 'the script, with no manners, goes for the nearer west terminal')
end

do -- waiting: the person's hero can hit a terminal now and the Buddy's can't, so the person goes first
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={3,4}, gaarkhan={7,1}}))
  local c, why = R.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}))
  eq(c.type, 'wait'); yes(why:find('Fenn'), 'it says why: '..tostring(why))
  local d = R.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}, {mustAct=true}))
  eq(d.type, 'activate'); eq(d.figure, 'gaarkhan', 'told to act, it activates its own hero')
  eq(B.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'})).type, 'activate', 'the script never waits')
  for _,o in ipairs(M.legal(m)) do if o.type=='activate' then yes(o.figure, 'activations name a figure') end end
end

do -- the person's hero: a proposal, never an action; a no means proposing something else
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={3,3}, gaarkhan={7,1}}))
  T.act(m.s, {type='activate', group='fenn', figure='fenn'})
  local view = viewFor(m, {'gaarkhan'}, {'fenn'})
  local p = R.choose(m.s, m.tracker, view)
  eq(p.type, 'propose'); eq(p.about, 'hero'); eq(p.hero, 'fenn')
  yes(keys(M.legal(m))[p.choice.key], 'the proposal is a legal choice')
  yes(p.text:find('Fenn'), 'in words for the person: '..p.text)
  view.declined[p.choice.key] = true
  local q = R.choose(m.s, m.tracker, view)
  eq(q.type, 'propose'); yes(q.choice.key~=p.choice.key, 'after a no it proposes something else')
end

do -- using the person's hero (Gideon's Command on them) is a proposal too
  local m = team('fenn', 'gideon', with(troopersAway, {fenn={4,3}, gideon={6,3}}))
  T.act(m.s, {type='activate', group='gideon', figure='gideon'})
  local only = {}
  for _,o in ipairs(M.legal(m)) do if o.type=='special' and o.target=='fenn' then only[#only+1] = o end end
  yes(#only>0, 'Command can reach Fenn')
  local p = R.choose(m.s, m.tracker, viewFor(m, {'gideon'}, {'fenn'}, {legal=only}))
  eq(p.type, 'propose'); eq(p.hero, 'fenn'); eq(p.choice.target, 'fenn')
end

do -- keeping out of the way: a square on the person's walk to its terminal is in the way, one off it isn't
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={9,4}, gaarkhan={6,1}}))
  local view = viewFor(m, {'gaarkhan'}, {'fenn'})
  yes(R.inTheWay(m.s, view, 11, 4), 'between Fenn and the east terminal')
  yes(not R.inTheWay(m.s, view, 6, 2), 'well away from it')
end

do -- covering: of two troopers it could shoot as easily, it shoots the one threatening the person's hero
  local OPEN = {id='open', rows={'................', '................', '................', '................', '................', '................'}}
  local s = T.new{map=OPEN, threat=0, threatLevel=2, groups={
    {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={8,2}}}},
    {id='diala', side='rebel', unit='diala', figures={{id='diala', at={1,5}, damage=6}}},
    {id='b', side='imperial', unit='stormtrooper', figures={{id='st-b', at={14,5}}}},  -- first, so a tie would pick it
    {id='a', side='imperial', unit='stormtrooper', figures={{id='st-a', at={2,5}}}},
  }}
  s.turn = 'rebel'
  T.act(s, {type='activate', group='fenn', figure='fenn'})
  local view = IAView.bare(s, 'rebel'); view.own, view.partners = {'fenn'}, {'diala'}
  local i, random = 0, function(n) return 1 end
  local first
  for _=1,8 do
    if not s.active or s.active.figure~='fenn' then break end
    local c = R.choose(s, nil, view, COVER_SETTINGS)
    yes(c.type~='propose', 'its own hero: no proposal')
    yes(keys(T.legal(s))[c.key], 'a legal choice')
    T.act(s, c, {random=random})
    for _,e in ipairs(s.log) do if e.event=='attackDeclared' and not first then first = e.target end end
    if first then break end
  end
  eq(first, 'st-a', 'the trooper next to the hurt Diala')
end

do -- the Empire's secrets never reach it: the same choice whatever the reserves, events and agenda hand hold
  local m = team('fenn', 'gaarkhan', with(troopersAway, {fenn={3,3}, gaarkhan={7,2}}))
  local rv = viewFor(m, {'gaarkhan'}, {'fenn'})
  eq(rv.hidden, nil, 'no hidden Imperial part in the Rebel view')
  for step=1,40 do
    if m.over then break end
    if T.chooser(m.s)=='rebel' and R.concerns(m.s)~='fenn' then
      local a = R.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}, {mustAct=true}))
      local saved = {m.reserve, m.secret.imperial, m.tracker.fired}
      m.reserve = {'royalGuard', 'atst'}; m.secret.imperial = {agendaHand={'someCard'}, classCards={'other'}}
      m.tracker.fired = {}
      local b = R.choose(m.s, m.tracker, viewFor(m, {'gaarkhan'}, {'fenn'}, {mustAct=true}))
      m.reserve, m.secret.imperial, m.tracker.fired = saved[1], saved[2], saved[3]
      local ka = a.key or (a.choice and a.choice.key) or a.type
      local kb = b.key or (b.choice and b.choice.key) or b.type
      eq(ka, kb, 'step '..step..': hidden Imperial state changes nothing')
    end
    M.step(m)
  end
end

do -- the stage: its own hero's class card it takes itself; credits, the next mission and finishing are proposals
  local cards = IACampaignCards.core
  local choices = {
    {kind='classCard', id='class:fenn:x', hero='fenn', card='x', cost=3},
    {kind='classCard', id='class:gaarkhan:y', hero='gaarkhan', card='y', cost=2},
    {kind='buy', id='buy:e11:gaarkhan', hero='gaarkhan', card='e11', cost=400},
    {kind='buy', id='buy:vibroblade:gaarkhan', hero='gaarkhan', card='vibroblade', cost=300},
    {kind='buy', id='buy:t21:fenn', hero='fenn', card='t21', cost=900},
    {kind='done', id='done'},
  }
  local view = {own={'gaarkhan'}, declined={}, record={credits=1000}}
  local c, why = R.stage(cards, view, choices)
  eq(c.id, 'class:gaarkhan:y', 'its own hero\'s class card, chosen itself'); yes(why:find('Gaarkhan'))
  view.declined['class:gaarkhan:y'] = true
  local p = R.stage(cards, view, choices)
  eq(p.type, 'propose'); eq(p.about, 'credits'); eq(p.choice.id, 'buy:vibroblade:gaarkhan', 'a melee weapon for Gaarkhan, as a proposal')
  view.declined[p.choice.id] = true; view.declined['buy:e11:gaarkhan'] = true
  local d = R.stage(cards, view, choices)
  eq(d.about, 'stage'); eq(d.choice.id, 'done', 'finishing the stage is the group\'s call')
  local mp = R.stage(cards, {own={'gaarkhan'}}, {{kind='mission', id='mission:a-new-threat', mission='a-new-threat'}})
  eq(mp.about, 'mission', 'the next mission is a proposal')
  local hidden = {own={'gaarkhan'}, declined={}, record={credits=1000, imperial={agendaHandCount=2}}}
  eq(R.stage(cards, hidden, choices).id, 'class:gaarkhan:y', 'nothing of the Empire\'s changes it')
end

do -- whole Aftermath games, a scripted person and the Buddy: every choice legal, proposals answered, the game ends
  for _,seed in ipairs({31, 32}) do
    local m = M.new{mission=IAMissions.aftermath, heroes={'diala', 'fenn'}, seed=seed, check=true,
      rebels={{id='person', kind='person', heroes={'diala'}}, {id='buddy', kind='buddy', heroes={'fenn'}}}}
    local r = M.play(m)
    yes(r.winner=='rebel' or r.winner=='imperial', 'seed '..seed..' ends with a winner')
    yes(r.byController.buddy.choices>0 and r.byController.person.choices>0, 'both Rebel players played')
  end
end

print('Imperial Assault Rebel Buddy tests passed')
