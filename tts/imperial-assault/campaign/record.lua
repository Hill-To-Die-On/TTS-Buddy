-- Imperial Assault campaigns: the campaign record, starting a campaign, and applying a mission's result. Pure Lua with
-- no Tabletop Simulator calls, Lua 5.2 compatible. Needs missions/campaign.lua (IACampaign.next) first; the stage
-- between missions is in campaign/upgrades.lua. Rules from the Rules Reference Guide (campaign setup, mission stage,
-- side mission deck, forced missions, credits, experience, influence), in our own words. Tests:
-- test/ia-campaign-record.lua and the whole-campaign run in test/ia-campaign-run.lua.
--
-- c is a campaign's structure (IACampaigns.core), cards its card data (IACampaignCards.core, campaign/cards.lua).
--
-- IACampaign.start(c, cards, options)  -> a new record, or nil and why. options:
--     heroes        2 to 4 hero ids (keys of cards.heroClasses, the same as IATactics.UNITS)
--     imperialClass a key of cards.imperialClasses
--     green         the four green side missions the heroes chose (never two that reward the same ally)
--     agendaSets    the six agenda set ids the Imperial player chose (each within the campaign's time period)
--     seed          any whole number; the record carries its own random state, so a saved record goes on the same way
--     startRewards  optional {heroId=rewardId}: which Heroic or Legendary reward each hero claims, where there is a choice
-- IACampaign.missionChoices(c, r)      -> the missions that may be played next, as choices (see upgrades.lua)
-- IACampaign.applyResult(c, cards, r, result) -> true, or nil and why (the record is unchanged when refused). result:
--     mission, winner ('rebel' or 'imperial', or 'none' for a scored side mission such as Generous Donations), facts
--     (what the mission's outcome depends on, e.g. earlyCapture=true), crates (crate tokens the heroes claimed: 50
--     credits each), effects (the ending's effects and the mission's rewards, as the tracker hands them back:
--     IACampaign.CAMPAIGN_EFFECTS lists the kinds taken), counters (the tracker's counters at the end, which a
--     counted amount needs: Generous Donations' credits for tokens claimed).
--     The mission format (missions/FORMAT.md) is the contract: missionCard, forcedMission, credits, influence, xp
--     (each, heroes, imperial), rewardCard (card by printed name or id; hero, or to='imperial'), ally (ally),
--     villain (villain), winCampaign (side). The older forms are still taken: reward (card id, hero or
--     side='imperial'), forced (mission), ally and villain with unit=, xp with side= and hero=.
--     A forced mission is queued once per result: the campaign structure names it (Incoming and Drawn In force
--     Captured), and a forcedMission effect naming the same mission is the same forcing, not a second one.
-- IACampaign.checkRecord(c, cards, r)  -> nil, or what is wrong
-- IACampaign.rebelView(r)              -> a copy without what the Rebels may not know: deck orders (counts instead),
--                                         the agenda hand and draw, and the random state. Purchased class cards,
--                                         XP, rewards and influence are open information (Rules Reference Guide).
-- IACampaign.playAgenda(r, id)         -> true if a secret agenda card was in the Imperial hand and is now discarded
-- IACampaign.isPlain(v), IACampaign.toJSON(v): the record is plain data and saves as JSON
--
-- The record (all plain data):
--   schema, campaign, rng (random state), stage (index into c.stages), part ('mission', 'rebelUpgrade',
--   'imperialUpgrade' or 'next': how far through the stage), step (what happens now: 'mission' to choose one,
--   'playing', 'rebelUpgrade', 'imperialUpgrade' or 'finished'), current (the mission being played), upgrade (the
--   upgrade stage under way), story (the active story mission), forced (forced missions waiting, in order),
--   heroes {{id, xp, items, classCards, rewards}}, credits, influence, allies,
--   imperial {class, xp, classCards, agendaDeck, agendaHand (kept secret), agendaInPlay (ongoing), villains, rewards},
--   sideDeck (hidden, in order), activeSide, itemDecks {tier 1, tier 2, tier 3}, played {{mission, kind, winner,
--   facts, threatLevel, stage, forced}}, winner (after the finale).
IACampaign = IACampaign or {}
local C = IACampaign
C.SCHEMA = 1

local MODULUS = 2147483647
local function random(r, n)
  r.rng = (r.rng * 16807) % MODULUS
  return math.floor(r.rng % n) + 1
end
C.random = random
function C.shuffle(r, list)
  for i = #list, 2, -1 do
    local j = random(r, i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

local function copy(v)
  if type(v)~='table' then return v end
  local o = {}
  for k,x in pairs(v) do o[k] = copy(x) end
  return o
end
C.copy = copy
local function has(list, v) for _,x in ipairs(list or {}) do if x==v then return true end end return false end
C.has = has
local function remove(list, v)
  for i,x in ipairs(list) do if x==v then table.remove(list, i) return true end end
  return false
end
C.remove = remove

-- Card lookups: one index per card set, kept outside the record.
local indexes = setmetatable({}, {__mode='k'})
local function index(cards)
  local ix = indexes[cards]
  if ix then return ix end
  ix = {items={}, rewards={}, heroCard={}, imperialCard={}, agenda={}, agendaSet={}, side={}}
  for _,it in ipairs(cards.items or {}) do ix.items[it.id] = it end
  ix.rewardNamed = {}
  for _,it in ipairs(cards.rewards or {}) do ix.rewards[it.id] = it; if it.name then ix.rewardNamed[it.name] = it end end
  for hero,deck in pairs(cards.heroClasses or {}) do for _,it in ipairs(deck) do ix.heroCard[it.id] = {card=it, hero=hero} end end
  for class,deck in pairs(cards.imperialClasses or {}) do for _,it in ipairs(deck.cards) do ix.imperialCard[it.id] = {card=it, class=class} end end
  for _,set in ipairs(cards.agendaSets or {}) do
    ix.agendaSet[set.id] = set
    for _,it in ipairs(set.cards) do ix.agenda[it.id] = {card=it, set=set.id} end
  end
  for _,s in ipairs(cards.sideMissions or {}) do ix.side[s.mission] = s end
  indexes[cards] = ix
  return ix
end
C.cardIndex = index

-- What a side mission's card says: its deck, its hero (red) or ally (green), its time period.
local function sideInfo(c, cards, id)
  local s = index(cards).side[id] or {}
  local m = c.missions[id] or {}
  return {deck=s.deck or m.deck, hero=s.hero or m.hero, ally=s.ally or m.ally, timePeriod=s.timePeriod or m.timePeriod}
end
C.sideInfo = sideInfo

local function inPeriod(range, period)
  return not range or not period or (period>=range[1] and period<=range[2])
end

local function introduction(c)
  for id,m in pairs(c.missions) do if m.kind=='introduction' then return id end end
end

function C.start(c, cards, o)
  o = o or {}
  local ix = index(cards)
  local heroes = o.heroes or {}
  if #heroes<2 or #heroes>4 then return nil, 'a campaign needs two to four heroes' end
  local seen = {}
  for _,h in ipairs(heroes) do
    if seen[h] then return nil, h..' is chosen twice' end
    seen[h] = true
    if not (cards.heroClasses or {})[h] then return nil, tostring(h)..' has no class deck in this card set' end
  end
  local class = (cards.imperialClasses or {})[o.imperialClass or '']
  if not class then return nil, 'unknown Imperial class '..tostring(o.imperialClass) end

  local r = {schema=C.SCHEMA, campaign=c.id, rng=(math.floor(tonumber(o.seed) or 1) % (MODULUS-1)) + 1,
    stage=1, part='mission', step='mission', story=introduction(c), forced={}, played={},
    heroes={}, credits=0, influence=0, allies={},
    imperial={class=o.imperialClass, xp=0, classCards={}, agendaDeck={}, agendaHand={}, agendaInPlay={}, villains={}, rewards={}},
    sideDeck={}, activeSide={}, itemDecks={{}, {}, {}}}

  -- Heroes: every card in the class deck without a cost; an item card among them is the starting item.
  local start = #heroes==2 and 'legendary' or #heroes==3 and 'heroic' or nil
  local startRewards = {}
  for _,rw in ipairs(cards.rewards or {}) do if start and rw.start==start then startRewards[#startRewards+1] = rw.id end end
  for _,h in ipairs(heroes) do
    local hero = {id=h, xp=0, items={}, classCards={}, rewards={}}
    for _,card in ipairs(cards.heroClasses[h]) do
      if (card.cost or 0)==0 then
        if card.item then hero.items[#hero.items+1] = card.id else hero.classCards[#hero.classCards+1] = card.id end
      end
    end
    if start then
      local pick = (o.startRewards or {})[h] or startRewards[1]
      if not pick then return nil, 'no '..start..' reward card in this card set' end
      if not has(startRewards, pick) then return nil, tostring(pick)..' is not a '..start..' reward' end
      hero.rewards[1] = pick
    end
    r.heroes[#r.heroes+1] = hero
  end

  -- The Imperial class: its basic card.
  for _,card in ipairs(class.cards) do if (card.cost or 0)==0 then r.imperial.classCards[#r.imperial.classCards+1] = card.id end end

  -- The agenda deck: six sets the Imperial player chose, each within the campaign's time period.
  local sets = o.agendaSets or {}
  if #sets~=6 then return nil, 'the Imperial player chooses six agenda sets' end
  local chosen = {}
  for _,id in ipairs(sets) do
    local set = ix.agendaSet[id]
    if not set then return nil, 'unknown agenda set '..tostring(id) end
    if chosen[id] then return nil, 'agenda set '..id..' is chosen twice' end
    chosen[id] = true
    if not inPeriod(set.timePeriod, c.timePeriod) then return nil, set.name..' is outside this campaign\'s time period' end
    for _,card in ipairs(set.cards) do
      if not inPeriod(card.timePeriod, c.timePeriod) then return nil, set.name..' is outside this campaign\'s time period' end
      r.imperial.agendaDeck[#r.imperial.agendaDeck+1] = card.id
    end
  end
  C.shuffle(r, r.imperial.agendaDeck)

  -- The side mission deck: the red mission of each hero in play, four green the heroes chose, four grey at random.
  local red, grey = {}, {}
  local ids = {}
  for id in pairs(c.missions) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local m, s = c.missions[id], sideInfo(c, cards, id)
    if m.kind=='side' and inPeriod(s.timePeriod, c.timePeriod) then
      if s.deck=='red' and seen[s.hero or ''] then red[#red+1] = id end
      if s.deck=='grey' then grey[#grey+1] = id end
    end
  end
  if #red~=#heroes then return nil, 'found '..#red..' red side missions for '..#heroes..' heroes' end
  local green = o.green or {}
  local want = (c.sideDeck or {}).green or 4
  if #green~=want then return nil, 'the heroes choose '..want..' green side missions' end
  local allies, picked = {}, {}
  for _,id in ipairs(green) do
    local s = sideInfo(c, cards, id)
    if not (c.missions[id] and s.deck=='green') then return nil, tostring(id)..' is not a green side mission' end
    if picked[id] then return nil, id..' is chosen twice' end
    picked[id] = true
    if not inPeriod(s.timePeriod, c.timePeriod) then return nil, id..' is outside this campaign\'s time period' end
    if s.ally then
      if allies[s.ally] then return nil, id..' and '..allies[s.ally]..' reward the same ally' end
      allies[s.ally] = id
    end
  end
  C.shuffle(r, grey)
  for _,id in ipairs(red) do r.sideDeck[#r.sideDeck+1] = id end
  for _,id in ipairs(green) do r.sideDeck[#r.sideDeck+1] = id end
  for i = 1, math.min((c.sideDeck or {}).grey or 4, #grey) do r.sideDeck[#r.sideDeck+1] = grey[i] end
  C.shuffle(r, r.sideDeck)

  -- The Item decks, one per tier, counting copies.
  for _,it in ipairs(cards.items or {}) do
    local deck = r.itemDecks[it.tier]
    if not deck then return nil, it.id..' has no tier 1 to 3' end
    for _ = 1, it.count or 1 do deck[#deck+1] = it.id end
  end
  return r
end

-- The threat level of the mission chosen now: a forced mission takes the threat level of the mission before it.
local function threatFor(c, r, forced)
  if forced and #r.played>0 then return r.played[#r.played].threatLevel end
  return c.stages[r.stage].threatLevel
end

function C.missionChoices(c, r)
  if r.step~='mission' then return {} end
  local out = {}
  local function add(id, forced)
    out[#out+1] = {kind='mission', id='mission:'..id, mission=id, name=c.missions[id].name,
      threatLevel=threatFor(c, r, forced), forced=forced or nil}
  end
  if #r.forced>0 then add(r.forced[1], true) return out end
  local stage = c.stages[r.stage]
  if stage.kind=='side' then
    for _,id in ipairs(r.activeSide) do add(id) end
  elseif r.story then
    add(r.story)
  end
  return out
end

function C.chooseMission(c, r, choice)
  for _,ch in ipairs(C.missionChoices(c, r)) do
    if ch.id==choice.id then
      r.current = {mission=ch.mission, threatLevel=ch.threatLevel, forced=ch.forced, stage=r.stage}
      r.step = 'playing'
      return true
    end
  end
  return nil, 'not a mission that may be played now'
end

-- Where the campaign goes next: a forced mission first, then the rest of the stage, then the next stage.
function C.advance(c, r)
  if r.winner then r.step = 'finished' return end
  if #r.forced>0 then r.step = 'mission' return end
  local stage = c.stages[r.stage]
  if (r.part=='rebelUpgrade' or r.part=='imperialUpgrade') and not stage.itemTiers then r.part = 'next' end
  if r.part=='next' then
    r.stage, r.part = r.stage+1, 'mission'
    if not c.stages[r.stage] then r.step = 'finished' return end
  end
  r.step = r.part
  if r.part=='rebelUpgrade' or r.part=='imperialUpgrade' then
    if not (r.upgrade and r.upgrade.side==(r.part=='rebelUpgrade' and 'rebel' or 'imperial')) then
      r.upgrade = {side=r.part=='rebelUpgrade' and 'rebel' or 'imperial', phase='class'}
    end
  end
end

local function drawSide(r, n)
  C.shuffle(r, r.sideDeck)
  for _ = 1, n do
    if #r.sideDeck==0 then return end
    r.activeSide[#r.activeSide+1] = table.remove(r.sideDeck, 1)
  end
end

local function missionByCard(c, card)
  for id,m in pairs(c.missions) do if id==card or m.name==card then return id end end
end

-- The effect kinds a result may carry: the mission format's campaign effects, and the older names this layer took
-- first (reward, forced). A caller passes the ending's effects and the rewards filtered by this list.
C.CAMPAIGN_EFFECTS = {missionCard=true, forcedMission=true, credits=true, influence=true, xp=true, rewardCard=true,
  ally=true, villain=true, winCampaign=true, reward=true, forced=true}

-- An amount as the mission format writes it, worked out for this play: a number, or counted from the tracker's
-- counters at the end ({counter=, per=, times=, of=}), or by threat level or heroes ({threatLevel=k, plus=}).
local function amount(r, result, v, at)
  if v==nil then return 0 end
  if type(v)=='number' then return v end
  if type(v)=='table' and v.counter then
    local n = type(result.counters)=='table' and result.counters[v.counter] or nil
    if type(n)~='number' then return nil, at..': the amount counts '..tostring(v.counter)..', so the result needs the mission\'s counters' end
    if v.of then n = v.of-n end
    return math.floor(n/(v.per or 1))*(v.times or 1)
  end
  if type(v)=='table' and v.threatLevel then return v.threatLevel*(r.current.threatLevel or 0)+(v.plus or 0) end
  if type(v)=='table' and v.heroes then return v.heroes*#r.heroes+(v.plus or 0) end
  return nil, at..': an amount the campaign cannot work out'
end

-- Applies a result's effects to a copy, so a refused result leaves the record as it was. Forced missions named by
-- the effects are returned, for applyResult to queue once with the campaign structure's.
local function applyEffects(c, cards, r, result, next)
  local ix = index(cards)
  local m = c.missions[result.mission]
  local forced = {}
  for i,e in ipairs(result.effects or {}) do
    local at = 'effect '..i..' ('..tostring(e.kind)..')'
    if e.kind=='xp' then
      local n, why = amount(r, result, e.each or e.amount, at)
      if not n then return nil, why end
      local heroes, imperial = amount(r, result, e.heroes, at), amount(r, result, e.imperial, at)
      if not (heroes and imperial) then return nil, at..': an amount the campaign cannot work out' end
      if e.side~='imperial' then
        for _,h in ipairs(r.heroes) do if not e.hero or e.hero==h.id then h.xp = h.xp+n+heroes end end
      end
      if e.side~='rebel' and not e.hero then r.imperial.xp = r.imperial.xp+n end
      r.imperial.xp = r.imperial.xp+imperial
    elseif e.kind=='credits' then
      local each, why = amount(r, result, e.perHero, at)
      if not each then return nil, why end
      local sum, why2 = amount(r, result, e.amount, at)
      if not sum then return nil, why2 end
      r.credits = math.max(0, r.credits + each*#r.heroes + sum)
    elseif e.kind=='influence' then
      local n, why = amount(r, result, e.amount, at)
      if not n then return nil, why end
      r.influence = math.max(0, r.influence + n)
    elseif e.kind=='missionCard' then
      local id = missionByCard(c, e.card or e.mission)
      local m = id and c.missions[id]
      if not m then return nil, at..': no mission '..tostring(e.card or e.mission) end
      if m.kind=='story' or m.kind=='finale' then
        if id~=next then
          return nil, at..': the mission card names '..m.name..' but the campaign structure says '..tostring(next)..' comes next'
        end
      elseif m.kind=='side' then
        if not has(r.activeSide, id) and not C.played(r, id) then r.activeSide[#r.activeSide+1] = id end
      else
        return nil, at..': '..m.name..' is not a mission card'
      end
    elseif e.kind=='reward' or e.kind=='rewardCard' then
      -- the format names the card as printed ('Imperial Industry'); the older form gives its id
      local card = ix.rewards[e.card or ''] or ix.rewardNamed[e.card or '']
      if not card then return nil, at..': no reward card named '..tostring(e.card) end
      if e.side=='imperial' or e.to=='imperial' or card.side=='imperial' then
        r.imperial.rewards[#r.imperial.rewards+1] = card.id
      else
        local given = false
        for _,h in ipairs(r.heroes) do
          if e.hero==h.id or e.each then h.rewards[#h.rewards+1] = card.id; given = true end
        end
        if not given then
          return nil, at..': which hero gains '..card.name..'? The Rebels choose (choice=\'rebel\'): give their hero as the effect\'s hero'
        end
      end
    elseif e.kind=='ally' or e.kind=='villain' then
      local unit = e[e.kind] or e.unit
      if type(unit)~='string' then return nil, at..': which unit?' end
      local list = e.kind=='ally' and r.allies or r.imperial.villains
      if not has(list, unit) then list[#list+1] = unit end
    elseif e.kind=='forced' or e.kind=='forcedMission' then
      if not (c.missions[e.mission or ''] and c.missions[e.mission].kind=='forced') then return nil, at..': no forced mission '..tostring(e.mission) end
      if not has(forced, e.mission) then forced[#forced+1] = e.mission end
    elseif e.kind=='winCampaign' then
      if m.kind~='finale' then return nil, at..': only a finale wins the campaign' end
      if e.side~=result.winner then return nil, at..': the effect says '..tostring(e.side)..' wins the campaign, but the result says '..tostring(result.winner) end
    else
      return nil, at..': not a campaign effect'
    end
  end
  return forced
end

function C.played(r, id)
  for _,p in ipairs(r.played) do if p.mission==id then return p end end
end

function C.applyResult(c, cards, r, result)
  if r.step~='playing' or not r.current then return nil, 'no mission is being played' end
  if type(result)~='table' or result.mission~=r.current.mission then return nil, 'the result is not for '..r.current.mission end
  local id, m = result.mission, c.missions[result.mission]
  -- A scored mission (missions/FORMAT.md, scored=true) may end with no winner; in the Core campaign only side
  -- missions are scored (Generous Donations), and a story mission's next one depends on who won.
  if result.winner=='none' then
    if m.kind~='side' then return nil, 'only a scored side mission ends with no winner; '..m.name..' needs one' end
  elseif result.winner~='rebel' and result.winner~='imperial' then
    return nil, 'the winner must be rebel, imperial or (a scored side mission) none'
  end
  local next, forced = nil, nil
  if m.kind=='introduction' or m.kind=='story' then next, forced = C.next(c, id, result.winner, result.facts) end
  local w = copy(r)
  local named, why = applyEffects(c, cards, w, result, next)
  if not named then return nil, why end
  -- Each forced mission once per result: the campaign structure's first, then any the effects name that it doesn't.
  local queue = {}
  if forced then queue[1] = forced end
  for _,f in ipairs(named) do if not has(queue, f) then queue[#queue+1] = f end end
  w.credits = w.credits + 50*(result.crates or 0)
  local facts = {}
  for k,v in pairs(result.facts or {}) do if type(k)=='string' and type(v)~='table' then facts[k] = v end end
  w.played[#w.played+1] = {mission=id, kind=m.kind, winner=result.winner, facts=facts, threatLevel=w.current.threatLevel,
    stage=w.current.stage, forced=w.current.forced}
  local wasForced = w.current.forced
  w.current = nil
  if wasForced then
    remove(w.forced, id)
  elseif m.kind=='finale' then
    w.winner, w.story = result.winner, nil
  else
    w.part = 'rebelUpgrade'
  end
  if m.kind=='introduction' or m.kind=='story' then
    w.story = next
  end
  for _,f in ipairs(queue) do w.forced[#w.forced+1] = f end
  if m.kind=='introduction' then
    drawSide(w, (c.sideDeck or {}).activeAfterIntroduction or 2)
  elseif m.kind=='side' then
    remove(w.activeSide, id)
    if sideInfo(c, cards, id).deck~='agenda' then drawSide(w, (c.sideDeck or {}).drawAfterSide or 1) end
  end
  C.advance(c, w)
  for k in pairs(r) do r[k] = nil end
  for k,v in pairs(w) do r[k] = v end
  return true
end

function C.playAgenda(r, id)
  return remove(r.imperial.agendaHand, id)
end

-- Hidden from the Rebels: the agenda deck and hand (only how many), the cards the Imperial player drew, the side
-- mission deck (only how many) and the random state.
function C.rebelView(r)
  local v = copy(r)
  v.rng = nil
  v.sideDeckCount, v.sideDeck = #r.sideDeck, nil
  -- No one may look through a deck (Hidden Information), so the Item decks' order goes; how many cards stays.
  v.itemDeckCounts, v.itemDecks = {}, nil
  for t, deck in ipairs(r.itemDecks) do v.itemDeckCounts[t] = #deck end
  v.imperial.agendaDeckCount, v.imperial.agendaDeck = #r.imperial.agendaDeck, nil
  v.imperial.agendaHandCount, v.imperial.agendaHand = #r.imperial.agendaHand, nil
  if v.upgrade and v.upgrade.side=='imperial' then v.upgrade.drawnCount, v.upgrade.drawn = #(r.upgrade.drawn or {}), nil end
  return v
end

-- Plain data: strings, finite numbers, booleans, lists 1..n, and maps with string keys.
function C.isPlain(v)
  local t = type(v)
  if t=='string' or t=='boolean' then return true end
  if t=='number' then return v==v and v~=math.huge and v~=-math.huge end
  if t~='table' then return false end
  local n, count, strings = #v, 0, 0
  for k,x in pairs(v) do
    count = count+1
    if type(k)=='string' then strings = strings+1
    elseif not (type(k)=='number' and k>=1 and k<=n and math.floor(k)==k) then return false end
    if not C.isPlain(x) then return false end
  end
  return strings==0 and count==n or strings==count
end

local escapes = {['"']='\\"', ['\\']='\\\\', ['\b']='\\b', ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'}
function C.toJSON(v)
  local t = type(v)
  if t=='string' then
    return '"'..v:gsub('[%c"\\]', function(ch) return escapes[ch] or string.format('\\u%04x', ch:byte()) end)..'"'
  elseif t=='number' then
    if math.floor(v)==v and math.abs(v)<2^53 then return string.format('%d', v) end
    return string.format('%.17g', v)
  elseif t=='boolean' then return tostring(v)
  elseif t=='table' then
    local out = {}
    if next(v)==nil or #v>0 then
      for i = 1, #v do out[i] = C.toJSON(v[i]) end
      return '['..table.concat(out, ',')..']'
    end
    local keys = {}
    for k in pairs(v) do keys[#keys+1] = k end
    table.sort(keys)
    for _,k in ipairs(keys) do out[#out+1] = C.toJSON(k)..':'..C.toJSON(v[k]) end
    return '{'..table.concat(out, ',')..'}'
  end
  error('not plain data: '..t)
end

-- Every number, id and step in a record, checked against the campaign and its cards.
function C.checkRecord(c, cards, r)
  local ix = index(cards)
  if type(r)~='table' or r.schema~=C.SCHEMA or r.campaign~=c.id then return 'not a record of this campaign' end
  if not C.isPlain(r) then return 'not plain data' end
  local steps = {mission=true, playing=true, rebelUpgrade=true, imperialUpgrade=true, finished=true}
  if not steps[r.step] then return 'unknown step '..tostring(r.step) end
  if r.step~='finished' and not c.stages[r.stage] then return 'no stage '..tostring(r.stage) end
  if (r.step=='playing')~=(r.current~=nil) then return 'a current mission only while playing' end
  if r.step=='rebelUpgrade' or r.step=='imperialUpgrade' then
    if not r.upgrade or r.upgrade.side~=(r.step=='rebelUpgrade' and 'rebel' or 'imperial') then return 'the upgrade stage is missing' end
  end
  for _,k in ipairs({'credits', 'influence'}) do if type(r[k])~='number' or r[k]<0 then return k..' must be 0 or more' end end
  if r.imperial.xp<0 then return 'Imperial XP below 0' end
  local owned = {}
  local function own(id, where)
    if owned[id] then return id..' is held twice ('..owned[id]..' and '..where..')' end
    owned[id] = where
  end
  for _,h in ipairs(r.heroes) do
    if h.xp<0 then return h.id..' has XP below 0' end
    for _,id in ipairs(h.classCards) do
      local entry = ix.heroCard[id]
      if not entry or entry.hero~=h.id then return id..' is not in '..h.id..'\'s class deck' end
      local why = own(id, h.id); if why then return why end
    end
    for _,id in ipairs(h.items) do
      local entry = ix.heroCard[id]
      if not ix.items[id] and not (entry and entry.hero==h.id) then return h.id..' holds unknown item '..id end
    end
    for _,id in ipairs(h.rewards) do if not ix.rewards[id] then return h.id..' holds unknown reward '..id end end
  end
  for _,id in ipairs(r.imperial.classCards) do
    local entry = ix.imperialCard[id]
    if not entry or entry.class~=r.imperial.class then return id..' is not in the '..r.imperial.class..' deck' end
  end
  local agenda = {}
  local function agendaIn(list, where)
    for _,id in ipairs(list or {}) do
      if not ix.agenda[id] then return where..' holds unknown agenda card '..id end
      if agenda[id] then return id..' is in two places' end
      agenda[id] = true
    end
  end
  local why = agendaIn(r.imperial.agendaDeck, 'the agenda deck') or agendaIn(r.imperial.agendaHand, 'the agenda hand') or
    agendaIn(r.imperial.agendaInPlay, 'play') or (r.upgrade and r.upgrade.side=='imperial' and agendaIn(r.upgrade.drawn, 'the draw'))
  if why then return why end
  local missions = {}
  local function mission(id, where)
    if not c.missions[id] then return where..' names unknown mission '..tostring(id) end
    if missions[id] then return id..' is in '..missions[id]..' and '..where end
    missions[id] = where
  end
  for _,id in ipairs(r.sideDeck) do why = mission(id, 'the side deck'); if why then return why end end
  for _,id in ipairs(r.activeSide) do
    why = mission(id, 'the active side missions'); if why then return why end
    if c.missions[id].kind~='side' then return id..' is active but not a side mission' end
  end
  local played = {}
  for _,p in ipairs(r.played) do
    if played[p.mission] then return p.mission..' was played twice' end
    if p.winner~='rebel' and p.winner~='imperial' and not (p.winner=='none' and p.kind=='side') then
      return p.mission..' has winner '..tostring(p.winner)..' (none is only for a scored side mission)'
    end
    played[p.mission] = true
    if missions[p.mission] then return p.mission..' was played and is still in '..missions[p.mission] end
  end
  if r.story and played[r.story] then return 'the active story mission '..r.story..' was played already' end
  for tier,deck in ipairs(r.itemDecks) do
    for _,id in ipairs(deck) do if not ix.items[id] or ix.items[id].tier~=tier then return id..' is not a tier '..tier..' item' end end
  end
  if r.step=='finished' and not r.winner then return 'finished without a winner' end
  return nil
end
