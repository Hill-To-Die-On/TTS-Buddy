-- Imperial Assault: whole Core campaigns played through the campaign layer with the real card data, from Aftermath to
-- a finale. Mission results are stubbed by seed (who wins, the facts, crates and rewards); every choice between
-- missions is a seeded pick among the legal ones. The record is checked after every step.
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
dofile('tts/imperial-assault/missions/aftermath.lua')
dofile('tts/imperial-assault/campaign/cards.lua')
dofile('tts/imperial-assault/campaign/record.lua')
dofile('tts/imperial-assault/campaign/upgrades.lua')
local C, K, CARDS = IACampaign, IACampaigns.core, IACampaignCards.core
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end

local SEEDS = 60
local HEROES = {'fenn', 'gaarkhan', 'diala', 'jyn', 'gideon', 'mak'}
local CLASSES = {'militaryMight', 'technologicalSuperiority', 'subversiveTactics'}

-- The test's own dice, apart from the record's.
local function dice(seed)
  local s = seed*7919 % 2147483647 + 1
  return function(n) s = (s*48271) % 2147483647; return math.floor(s % n) + 1 end
end
local function pickSome(roll, list, n)
  local copy = {}
  for i,v in ipairs(list) do copy[i] = v end
  for i = #copy, 2, -1 do local j = roll(i); copy[i], copy[j] = copy[j], copy[i] end
  local out = {}
  for i = 1, n do out[i] = copy[i] end
  return out
end

local greens, sets = {}, {}
for _,s in ipairs(CARDS.sideMissions) do if s.deck=='green' then greens[#greens+1] = s.mission end end
for _,s in ipairs(CARDS.agendaSets) do sets[#sets+1] = s.id end
local sideCard = {}
for _,s in ipairs(CARDS.sideMissions) do sideCard[s.mission] = s end

local function result(r, roll, id)
  local m = K.missions[id]
  local winner = roll(2)==1 and 'rebel' or 'imperial'
  local effects, facts = {}, {roundsPlayed=roll(8)}
  if id=='under-siege' then facts.earlyCapture = roll(2)==1 end
  if id=='aftermath' then
    for _,e in ipairs(IAMissions.aftermath.endings[winner=='rebel' and 1 or 2].effects) do effects[#effects+1] = e end
    for _,e in ipairs(IAMissions.aftermath.rewards) do effects[#effects+1] = e end
  else
    effects[#effects+1] = {kind='xp', each=1}
    if winner=='rebel' then effects[#effects+1] = {kind='credits', perHero=100}
    else effects[#effects+1] = {kind='influence', amount=1} end
    local s = sideCard[id]
    if s and winner=='rebel' then
      if s.ally then effects[#effects+1] = {kind='ally', unit=s.ally} end
      if s.reward then effects[#effects+1] = {kind='reward', card=s.reward, hero=r.heroes[roll(#r.heroes)].id} end
    end
  end
  return {mission=id, winner=winner, facts=facts, crates=m.kind=='forced' and 0 or roll(4)-1, effects=effects}
end

local reached, forcedSeen, agendaPlayed, bought, classBought, agendaBought, finales = {}, 0, 0, 0, 0, 0, {}
local copies = {}
for _,it in ipairs(CARDS.items) do copies[it.id] = it.count or 1 end

for seed = 1, SEEDS do
  local roll = dice(seed)
  local heroes = pickSome(roll, HEROES, 1+roll(3))
  local r = assert(C.start(K, CARDS, {heroes=heroes, imperialClass=CLASSES[roll(3)], green=pickSome(roll, greens, 4),
    agendaSets=pickSome(roll, sets, 6), seed=seed}))
  local lastStage, steps = 1, 0
  local function check(label)
    local why = C.checkRecord(K, CARDS, r)
    if why then error('seed '..seed..', '..label..': '..why) end
    yes(r.stage>=lastStage, 'the log only moves forward'); lastStage = r.stage
    C.toJSON(r)
    -- no item is held more often than the decks have copies
    local count = {}
    for _,deck in ipairs(r.itemDecks) do for _,id in ipairs(deck) do count[id] = (count[id] or 0)+1 end end
    for _,h in ipairs(r.heroes) do for _,id in ipairs(h.items) do if copies[id] then count[id] = (count[id] or 0)+1 end end end
    if r.upgrade and r.upgrade.side=='rebel' then for _,d in ipairs(r.upgrade.drawn or {}) do count[d.id] = (count[d.id] or 0)+1 end end
    for id,n in pairs(count) do if n>copies[id] then error('seed '..seed..': '..id..' held '..n..' times') end end
    -- What a Rebel seat may see (Rules Reference Guide, Hidden Information): no deck's order, no secret agenda card,
    -- no agenda draw, no random state. Purchased class cards, XP, rewards and influence are open, so they stay.
    local v = C.rebelView(r)
    eq(v.rng, nil, 'rng hidden'); eq(v.sideDeck, nil, 'side deck hidden'); eq(v.itemDecks, nil, 'item deck order hidden')
    eq(v.imperial.agendaDeck, nil, 'agenda deck hidden'); eq(v.imperial.agendaHand, nil, 'agenda hand hidden')
    if r.upgrade and r.upgrade.side=='imperial' then eq(v.upgrade.drawn, nil, 'agenda draw hidden') end
    eq(v.sideDeckCount, #r.sideDeck); eq(v.imperial.agendaHandCount, #r.imperial.agendaHand)
    for t = 1, 3 do eq(v.itemDeckCounts[t], #r.itemDecks[t], 'item deck '..t..' count') end
    eq(#v.imperial.classCards, #r.imperial.classCards, 'Imperial class cards are open'); eq(v.imperial.xp, r.imperial.xp)
    yes(C.isPlain(v), 'the view is plain data')
  end
  check('start')
  while r.step~='finished' do
    steps = steps+1
    if steps>2000 then error('seed '..seed..': the campaign did not end') end
    if r.step=='playing' then
      assert(C.applyResult(K, CARDS, r, result(r, roll, r.current.mission)))
    else
      local legal = C.choices(K, CARDS, r)
      yes(#legal>0, 'seed '..seed..': there is always something legal to do at '..r.step)
      local pick = legal[roll(#legal)]
      if pick.id~='done' and r.step~='mission' and roll(3)==1 then pick = {id='done'} end
      if pick.kind=='buy' then bought = bought+1 end
      if pick.kind=='classCard' then classBought = classBought+1 end
      if pick.kind=='agenda' then agendaBought = agendaBought+1 end
      assert(C.choose(K, CARDS, r, pick.id))
    end
    check('step '..steps..' ('..r.step..')')
  end
  -- the campaign went through the whole log, in order
  yes(r.winner, 'seed '..seed..': a winner')
  local kinds, stage = {}, 0
  for _,p in ipairs(r.played) do
    reached[p.mission] = true
    if p.forced then forcedSeen = forcedSeen+1
    else
      stage = stage+1
      eq(p.stage, stage, 'seed '..seed..': one mission a stage')
      local want = K.stages[stage].kind
      if want=='story' then want = 'story' end
      eq(p.kind, want=='side' and 'side' or want, 'seed '..seed..', stage '..stage)
      eq(p.threatLevel, K.stages[stage].threatLevel)
    end
    if K.missions[p.mission].deck=='agenda' then agendaPlayed = agendaPlayed+1 end
  end
  eq(stage, #K.stages, 'seed '..seed..': every stage of the log')
  finales[r.played[#r.played].mission] = true
  eq(r.winner, r.played[#r.played].winner, 'whoever wins the finale wins the campaign')
end

-- Across the seeds: every story mission, both finales, the forced mission, and some agenda missions
for id,m in pairs(K.missions) do
  if m.kind=='story' or m.kind=='finale' or m.kind=='forced' or m.kind=='introduction' then yes(reached[id], id..' is reached on some seed') end
end
yes(finales['last-stand'] and finales['desperate-hour'], 'both finales')
yes(forcedSeen>0, 'Captured was forced on some seed')
yes(bought>0 and classBought>0 and agendaBought>0, 'items, class cards and agenda cards were bought')
yes(agendaPlayed>0, 'an agenda side mission was played on some seed')
local sides = 0
for id,m in pairs(K.missions) do if m.kind=='side' and reached[id] then sides = sides+1 end end
yes(sides>=14, 'most side missions were played on some seed: '..sides)

print(SEEDS..' seeded Imperial Assault campaigns passed')
