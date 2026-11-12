-- Imperial Assault campaigns: the stage between missions as legal choices. Pure Lua with no Tabletop Simulator calls,
-- Lua 5.2 compatible. Needs campaign/record.lua first. Rules from the Rules Reference Guide (Rebel and Imperial
-- upgrade stages, selling items, agenda cards), in our own words. Tests: test/ia-campaign-record.lua.
--
-- Every step lists its legal choices and applies one, so a person, Buddy or a desktop assistant can make them. A
-- choice is a table with a string id (pass the id or the table back) and what it does:
--   {kind='mission', id='mission:<mission>', mission=, threatLevel=, forced=true?}
--   {kind='classCard', id='class:<hero or imperial>:<card>', hero=, card=, cost=}   (XP)
--   {kind='sell', id='sell:<hero>:<card>', hero=, card=, credits=}
--   {kind='buy', id='buy:<card>:<hero>', hero=, card=, cost=}                       (credits)
--   {kind='agenda', id='agenda:<card>', card=, cost=}                                (influence)
--   {kind='luck', id='luck:<tier>', tier=}               (an extra Item card from that deck: Smuggler's Luck)
--   {kind='done', id='done'}                                                         (end this part of the stage)
--
-- IACampaign.choices(c, cards, r)          -> the legal choices for r.step ({} while a mission is being played)
-- IACampaign.choose(c, cards, r, choice)   -> true, or nil and why
-- and per step: missionChoices / chooseMission (record.lua), rebelChoices / rebelChoose, imperialChoices / imperialChoose.
--
-- Rebel upgrade stage: first each hero may buy class cards from their own class deck with their XP; then six Item
-- cards are drawn from each tier deck the campaign log lists. Before buying, the heroes may sell items they hold for
-- half the cost rounded up to the nearest 25 (50 for an item without a cost); reward cards are never sold. A bought
-- item goes to the hero of the Rebels' choice. Unbought cards go back into their deck.
-- Imperial upgrade stage: first class cards from the Imperial class deck with the Imperial XP; then four agenda cards
-- are drawn in secret and may be bought with influence. A side mission agenda becomes an active side mission, a forced
-- one queues its mission (played when the stage ends, before the next one), an ongoing one stays in play, and one kept
-- secret goes to the Imperial hand. Unbought cards are shuffled back without being shown.
IACampaign = IACampaign or {}
local C = IACampaign

local ITEM_DRAW, AGENDA_DRAW = 6, 4

function C.sellPrice(item)
  local cost = item and item.cost or 0
  if cost==0 then return 50 end
  return math.ceil(cost/2/25)*25
end

local function hero(r, id) for _,h in ipairs(r.heroes) do if h.id==id then return h end end end

local function owns(h, id) return C.has(h.classCards, id) or C.has(h.items, id) end

-- Rebel upgrade stage --------------------------------------------------------------------------------------------
local function drawFrom(r, tier, n)
  local deck = r.itemDecks[tier]
  for _ = 1, n do
    if #deck==0 then return end
    r.upgrade.drawn[#r.upgrade.drawn+1] = {id=table.remove(deck, 1), tier=tier}
  end
end

-- Cards a hero holds that draw more Item cards in this stage (extraItemDraw, as on Smuggler's Luck).
local function extraDraws(cards, r)
  local ix, n = C.cardIndex(cards), 0
  for _,h in ipairs(r.heroes) do
    for _,id in ipairs(h.classCards) do
      local entry = ix.heroCard[id]
      n = n + (entry and entry.card.extraItemDraw or 0)
    end
  end
  return n
end

local function drawItems(c, cards, r)
  local tiers = c.stages[r.stage].itemTiers or {}
  r.upgrade.phase, r.upgrade.drawn, r.upgrade.bought = 'items', {}, false
  for _,tier in ipairs(tiers) do
    C.shuffle(r, r.itemDecks[tier])
    drawFrom(r, tier, ITEM_DRAW)
  end
  -- With one deck the extra cards come from it; with two, the Rebels choose the deck after seeing the draw (FAQ).
  local extra = extraDraws(cards, r)
  if extra>0 and #tiers==1 then drawFrom(r, tiers[1], extra)
  elseif extra>0 then r.upgrade.extra = extra end
end

function C.rebelChoices(c, cards, r)
  if r.step~='rebelUpgrade' then return {} end
  local ix, out = C.cardIndex(cards), {}
  if r.upgrade.phase=='class' then
    for _,h in ipairs(r.heroes) do
      for _,card in ipairs(cards.heroClasses[h.id] or {}) do
        local cost = card.cost or 0
        if cost>0 and cost<=h.xp and not owns(h, card.id) then
          out[#out+1] = {kind='classCard', id='class:'..h.id..':'..card.id, hero=h.id, card=card.id, cost=cost}
        end
      end
    end
  else
    if (r.upgrade.extra or 0)>0 then
      for _,tier in ipairs(c.stages[r.stage].itemTiers or {}) do
        if #r.itemDecks[tier]>0 then out[#out+1] = {kind='luck', id='luck:'..tier, tier=tier} end
      end
    end
    if not r.upgrade.bought then
      for _,h in ipairs(r.heroes) do
        for _,id in ipairs(h.items) do
          local item = ix.items[id]
          local entry = ix.heroCard[id]
          out[#out+1] = {kind='sell', id='sell:'..h.id..':'..id, hero=h.id, card=id,
            credits=C.sellPrice(item or (entry and {cost=0}))}
        end
      end
    end
    local seen = {}
    for _,d in ipairs(r.upgrade.drawn) do
      local item = ix.items[d.id]
      if not seen[d.id] and item.cost<=r.credits then
        seen[d.id] = true
        for _,h in ipairs(r.heroes) do
          out[#out+1] = {kind='buy', id='buy:'..d.id..':'..h.id, hero=h.id, card=d.id, cost=item.cost}
        end
      end
    end
  end
  out[#out+1] = {kind='done', id='done'}
  return out
end

local function pick(list, choice)
  local id = type(choice)=='table' and choice.id or choice
  for _,ch in ipairs(list) do if ch.id==id then return ch end end
end

function C.rebelChoose(c, cards, r, choice)
  local ch = pick(C.rebelChoices(c, cards, r), choice)
  if not ch then return nil, 'not a legal choice in the Rebel upgrade stage' end
  if ch.kind=='classCard' then
    local h = hero(r, ch.hero)
    h.xp = h.xp - ch.cost
    h.classCards[#h.classCards+1] = ch.card
  elseif ch.kind=='sell' then
    C.remove(hero(r, ch.hero).items, ch.card)  -- a sold card goes back to the box
    r.credits = r.credits + ch.credits
  elseif ch.kind=='buy' then
    for i,d in ipairs(r.upgrade.drawn) do if d.id==ch.card then table.remove(r.upgrade.drawn, i) break end end
    local h = hero(r, ch.hero)
    h.items[#h.items+1] = ch.card
    r.credits = r.credits - ch.cost
    r.upgrade.bought = true
  elseif ch.kind=='luck' then
    drawFrom(r, ch.tier, 1)
    r.upgrade.extra = r.upgrade.extra>1 and r.upgrade.extra-1 or nil
  elseif r.upgrade.phase=='class' then
    drawItems(c, cards, r)
  else
    for _,d in ipairs(r.upgrade.drawn) do local deck = r.itemDecks[d.tier]; deck[#deck+1] = d.id end
    r.upgrade, r.part = nil, 'imperialUpgrade'
    C.advance(c, r)
  end
  return true
end

-- Imperial upgrade stage -----------------------------------------------------------------------------------------
function C.imperialChoices(c, cards, r)
  if r.step~='imperialUpgrade' then return {} end
  local ix, out = C.cardIndex(cards), {}
  local im = r.imperial
  if r.upgrade.phase=='class' then
    for _,card in ipairs(cards.imperialClasses[im.class].cards) do
      local cost = card.cost or 0
      if cost>0 and cost<=im.xp and not C.has(im.classCards, card.id) then
        out[#out+1] = {kind='classCard', id='class:imperial:'..card.id, card=card.id, cost=cost}
      end
    end
  else
    for _,id in ipairs(r.upgrade.drawn) do
      local card = ix.agenda[id].card
      local cost = card.cost or 1
      if cost<=r.influence then out[#out+1] = {kind='agenda', id='agenda:'..id, card=id, cost=cost} end
    end
  end
  out[#out+1] = {kind='done', id='done'}
  return out
end

function C.imperialChoose(c, cards, r, choice)
  local ch = pick(C.imperialChoices(c, cards, r), choice)
  if not ch then return nil, 'not a legal choice in the Imperial upgrade stage' end
  local im = r.imperial
  if ch.kind=='classCard' then
    im.xp = im.xp - ch.cost
    im.classCards[#im.classCards+1] = ch.card
  elseif ch.kind=='agenda' then
    local card = C.cardIndex(cards).agenda[ch.card].card
    C.remove(r.upgrade.drawn, ch.card)
    r.influence = r.influence - ch.cost
    if card.type=='side' then
      r.activeSide[#r.activeSide+1] = card.mission
    elseif card.type=='forced' then
      r.forced[#r.forced+1] = card.mission
    elseif card.type=='secret' then
      im.agendaHand[#im.agendaHand+1] = ch.card
    elseif card.type=='ongoing' then
      im.agendaInPlay[#im.agendaInPlay+1] = ch.card
    end -- any other agenda card is resolved at once and returned to the box
  elseif r.upgrade.phase=='class' then
    r.upgrade.phase = 'agenda'
    r.upgrade.drawn = {}
    C.shuffle(r, im.agendaDeck)
    for _ = 1, AGENDA_DRAW do
      if #im.agendaDeck==0 then break end
      r.upgrade.drawn[#r.upgrade.drawn+1] = table.remove(im.agendaDeck, 1)
    end
  else
    for _,id in ipairs(r.upgrade.drawn) do im.agendaDeck[#im.agendaDeck+1] = id end
    C.shuffle(r, im.agendaDeck)
    r.upgrade, r.part = nil, 'next'
    C.advance(c, r)
  end
  return true
end

-- Any step -------------------------------------------------------------------------------------------------------
function C.choices(c, cards, r)
  if r.step=='mission' then return C.missionChoices(c, r) end
  if r.step=='rebelUpgrade' then return C.rebelChoices(c, cards, r) end
  if r.step=='imperialUpgrade' then return C.imperialChoices(c, cards, r) end
  return {}
end

function C.choose(c, cards, r, choice)
  if r.step=='mission' then
    local ch = pick(C.missionChoices(c, r), choice)
    if not ch then return nil, 'not a mission that may be played now' end
    return C.chooseMission(c, r, ch)
  end
  if r.step=='rebelUpgrade' then return C.rebelChoose(c, cards, r, choice) end
  if r.step=='imperialUpgrade' then return C.imperialChoose(c, cards, r, choice) end
  return nil, 'nothing to choose while the step is '..tostring(r.step)
end
