-- Imperial Assault: the Core Box campaign card data (campaign/cards.lua), checked for shape, counts and agreement with
-- the campaign structure and the tactics data. Spot values were checked against the card images by hand.
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
dofile('tts/imperial-assault/tactics/units.lua')
dofile('tts/imperial-assault/campaign/cards.lua')
local K, D, U = IACampaigns.core, IACampaignCards.core, IATactics.UNITS
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local DASH = '\226\128\148'

do -- every id unique, camelCase; every card named and summarised in our own words with no em dash
  local seen = {}
  local function card(c, where)
    yes(type(c.id)=='string' and c.id:match('^[a-z][A-Za-z0-9]*$'), where..': camelCase id '..tostring(c.id))
    yes(not seen[c.id], 'id '..c.id..' is unique ('..where..' and '..tostring(seen[c.id])..')'); seen[c.id] = where
    yes(c.name and c.summary and #c.summary>0, c.id..' has a name and a summary')
    yes(not c.summary:find(DASH, 1, true), c.id..': no em dash')
  end
  for _,c in ipairs(D.items) do card(c, 'items') end
  for _,c in ipairs(D.supply) do card(c, 'supply') end
  for _,c in ipairs(D.rewards) do card(c, 'rewards') end
  for h,deck in pairs(D.heroClasses) do for _,c in ipairs(deck) do card(c, h) end end
  for k,deck in pairs(D.imperialClasses) do for _,c in ipairs(deck.cards) do card(c, k) end end
  for _,set in ipairs(D.agendaSets) do for _,c in ipairs(set.cards) do card(c, set.id) end end
  for _,set in ipairs(D.packAgendaSets or {}) do for _,c in ipairs(set.cards) do card(c, set.id) end end
end

do -- the Item decks: twelve cards a tier, each with a credit cost in steps of 50 (or 25)
  local tiers = {0, 0, 0}
  local byId = {}
  for _,it in ipairs(D.items) do
    tiers[it.tier] = tiers[it.tier]+(it.count or 1); byId[it.id] = it
    yes(it.cost>0 and it.cost%25==0, it.id..' cost')
    yes(({ranged=1, melee=1, armour=1, equipment=1, modification=1})[it.kind], it.id..' kind '..tostring(it.kind))
  end
  eq(tiers[1], 12); eq(tiers[2], 12); eq(tiers[3], 12)
  eq(byId.e11.cost, 400, 'E-11, read by hand'); eq(byId.e11.tier, 1); eq(byId.e11.kind, 'ranged')
  eq(byId.combatCoat2.tier, 2, 'Combat Coat is in two tiers'); eq(byId.laminateArmor3.tier, 3)
  -- Evade (a surge cancelled) and dodge (the attack misses) are different results; these cards show evade, read by hand.
  local function evade(c, id) yes(c.summary:find('evade') and not c.summary:find('dodge'), id..' gives evade, not dodge') end
  evade(byId.combatCoat, 'combatCoat'); evade(byId.combatCoat2, 'combatCoat2')
  local function find(list, id) for _,c in ipairs(list) do if c.id==id then return c end end end
  evade(find(D.rewards, 'shadowSuit'), 'shadowSuit')
  evade(find(D.heroClasses.jyn, 'rollWithIt'), 'rollWithIt'); evade(find(D.heroClasses.gideon, 'militaryEfficiency'), 'militaryEfficiency')
  for _,id in ipairs({'oppression', 'preyUponDoubt'}) do evade(find(D.imperialClasses.subversiveTactics.cards, id), id) end
  yes(find(D.imperialClasses.subversiveTactics.cards, 'oppression').summary:find('attack'), 'Oppression works when the hero attacks')
  local supply = 0
  for _,s in ipairs(D.supply) do supply = supply+(s.count or 1) end
  eq(supply, 12, 'twelve Supply cards')
end

do -- rewards: the start-of-campaign Heroic and Legendary cards, and every reward a card names exists
  local rewards, starts = {}, {}
  for _,r in ipairs(D.rewards) do rewards[r.id] = r; if r.start then starts[r.start] = (starts[r.start] or 0)+(r.count or 1) end end
  eq(starts.heroic, 3, 'a Heroic card for each of three heroes'); eq(starts.legendary, 2, 'a Legendary card for each of two heroes')
  for _,s in ipairs(D.sideMissions) do if s.reward then yes(rewards[s.reward], s.mission..' rewards '..s.reward) end end
  for _,set in ipairs(D.agendaSets) do for _,c in ipairs(set.cards) do if c.reward then yes(rewards[c.reward], c.id..' rewards '..c.reward) end end end
end

do -- the hero class decks: one for each Core hero, nine cards each, one free starting item
  local n = 0
  for _,h in ipairs({'fenn', 'gaarkhan', 'diala', 'jyn', 'gideon', 'mak'}) do
    local deck = D.heroClasses[h]
    yes(deck, h..' has a class deck')
    n = n+1
    eq(#deck, 9, h..'\'s class deck')
    local free, total = 0, 0
    for _,c in ipairs(deck) do
      yes(type(c.cost)=='number' and c.cost>=0, c.id..' XP cost')
      total = total+c.cost
      if c.cost==0 and c.item then free = free+1 end
    end
    eq(free, 1, h..' starts with one item')
    yes(total>0, h..' has cards to buy')
  end
  eq(n, 6)
  local function hero(h, id) for _,c in ipairs(D.heroClasses[h]) do if c.id==id then return c end end end
  eq(hero('fenn', 'rebelElite').cost, 4, 'Rebel Elite, read by hand')
  eq(hero('jyn', 'smugglersLuck').cost, 1, 'Smuggler\'s Luck, read by hand'); eq(hero('jyn', 'smugglersLuck').extraItemDraw, 1)
  for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do yes(U[h] and U[h].hero, h..' is a hero in IATactics.UNITS, the same id') end
end

do -- the Imperial class decks: nine cards, one basic card without a cost, 20 XP to buy the rest
  local count = 0
  for key,deck in pairs(D.imperialClasses) do
    count = count+1
    eq(#deck.cards, 9, key)
    local basic, total = 0, 0
    for _,c in ipairs(deck.cards) do total = total+c.cost; if c.cost==0 then basic = basic+1 end end
    eq(basic, 1, key..' has one basic card'); eq(total, 20, key..' XP to buy every card')
  end
  eq(count, 3)
end

do -- the Core agenda sets: six sets of three; the four agenda missions match the campaign's
  eq(#D.agendaSets, 6, 'six Core sets, so a Core campaign uses all six')
  local missions = {}
  for _,set in ipairs(D.agendaSets) do
    eq(#set.cards, 3, set.id)
    for _,c in ipairs(set.cards) do
      yes(({side=1, forced=1, ongoing=1, secret=1, once=1})[c.type], c.id..' type '..tostring(c.type))
      yes(c.cost>=1, c.id..' costs influence')
      if c.type=='side' or c.type=='forced' then
        local m = K.missions[c.mission or '']
        yes(m, c.id..' plays a Core mission: '..tostring(c.mission))
        missions[c.mission] = c.type
        if m.kind=='side' then eq(m.deck, 'agenda', c.mission); eq(m.agendaSet, set.name, c.mission..'\'s set') end
      end
    end
  end
  eq(missions['means-of-production'], 'side'); eq(missions['breaking-point'], 'side')
  eq(missions.impounded, 'forced', 'Impounded is played as a forced mission, read by hand'); eq(missions.wanted, 'forced')
  for _,set in ipairs(D.packAgendaSets or {}) do for _,c in ipairs(set.cards) do yes(not (c.mission and K.missions[c.mission]), 'pack sets are not Core') end end
end

do -- side mission cards: every Core side mission once, each red one for its hero, each green one for its ally
  local seen, count = {}, 0
  for _,s in ipairs(D.sideMissions) do
    local m = K.missions[s.mission]
    yes(m and m.kind=='side', s.mission..' is a Core side mission')
    eq(s.deck, m.deck, s.mission..' deck')
    yes(not seen[s.mission], s.mission..' once'); seen[s.mission] = true; count = count+1
    if s.deck=='red' then yes(D.heroClasses[s.hero], s.mission..' belongs to a Core hero'); eq(m.hero, s.hero, s.mission..' hero in core-campaign.lua') end
    if s.deck=='green' then yes(s.ally, s.mission..' rewards an ally') end
  end
  eq(count, 14, 'six red, four green, four grey')
  local allies = {}
  for _,s in ipairs(D.sideMissions) do if s.ally then yes(not allies[s.ally], 'one green mission per ally'); allies[s.ally] = true end end
end

print('Imperial Assault campaign card tests passed')
