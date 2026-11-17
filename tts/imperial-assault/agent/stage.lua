-- Imperial Assault: the campaign at the table, between missions. Pure Lua with no Tabletop Simulator calls, Lua 5.2
-- compatible. The rules are the campaign layer's (tts/imperial-assault/campaign/, IACampaign); this file only shares
-- its legal choices out between the seats and keeps the record the Node side saves for the play group.
--
-- IAStage.begin(o) -> cs, or nil and why. o.record continues a saved campaign; otherwise a new one is started for
--   o.heroes (hero ids in seat order) with o.imperialClass, o.agendaSets, o.green and o.seed, each with a default.
-- IAStage.choices(cs) -> the campaign layer's legal choices now, each with side ('rebel' or 'imperial'), hero (for a
--   Rebel choice about one hero), shared (a Rebel choice for the whole party), label and value (for the Imperial
--   player's question).
-- IAStage.choose(cs, choice) -> true, or nil and why.
-- IAStage.applyResult(cs, result) -> true, or nil and why: a mission's result from the play.
-- IAStage.next(cs) -> the mission id to play now when one is chosen (record.step 'playing'), else nil.
-- IAStage.buddyPick(cs, choices, hero) -> a choice for a Rebel Buddy's own hero and the reason, or nil.
IAStage = IAStage or {}
local S = IAStage

local function campaign() return IACampaigns.core end
local function cards() return IACampaignCards.core end
local function cardName(id)
  local ix = IACampaign.cardIndex and IACampaign.cardIndex(cards())
  if ix then
    for _,t in pairs(ix) do
      local e = type(t)=='table' and t[id]
      if type(e)=='table' and e.name then return e.name end
      if type(e)=='table' and type(e.card)=='table' and e.card.name then return e.card.name end
    end
  end
  return id
end
S.cardName = cardName
local function heroName(id) return IATactics.UNITS[id] and IATactics.UNITS[id].name or id end

-- Six agenda sets in the campaign's time period, and four green side missions that reward different allies: the
-- first that fit, in the card data's order. Defaults for a new campaign until those choices are offered at the table.
local function defaultSets()
  local out = {}
  for _,set in ipairs(cards().agendaSets or {}) do out[#out+1] = set.id end
  return out
end
local function defaultGreen()
  local out, allies = {}, {}
  for _,sm in ipairs(cards().sideMissions or {}) do
    if sm.deck=='green' and #out<4 and not (sm.ally and allies[sm.ally]) then
      out[#out+1] = sm.mission
      if sm.ally then allies[sm.ally] = true end
    end
  end
  return out
end

function S.begin(o)
  local c, k = campaign(), cards()
  if o.record then
    local why = IACampaign.checkRecord(c, k, o.record)
    if why then return nil, 'the saved campaign does not check out: '..why end
    return {record=o.record, group=o.group}
  end
  local sets = o.agendaSets or defaultSets()
  -- Sets outside the time period are refused by IACampaign.start; try the defaults six at a time until one fits.
  local r, why = nil, nil
  local tried = {}
  if o.agendaSets then r, why = IACampaign.start(c, k, {heroes=o.heroes, imperialClass=o.imperialClass or 'militaryMight', green=o.green or defaultGreen(), agendaSets=sets, seed=o.seed})
  else
    for start=1,math.max(1, #sets-5) do
      local pick = {}
      for i=start,start+5 do pick[#pick+1] = sets[i] end
      r, why = IACampaign.start(c, k, {heroes=o.heroes, imperialClass=o.imperialClass or 'militaryMight', green=o.green or defaultGreen(), agendaSets=pick, seed=o.seed})
      tried[#tried+1] = why
      if r then break end
    end
  end
  if not r then return nil, why end
  return {record=r, group=o.group}
end

local function heroOf(r, id) for _,h in ipairs(r.heroes) do if h.id==id then return h end end end

-- The legal choices now, with who makes each.
function S.choices(cs)
  local r = cs.record
  local out = {}
  for _,ch in ipairs(IACampaign.choices(campaign(), cards(), r)) do
    local x = {}
    for k,v in pairs(ch) do x[k] = v end
    if ch.kind=='mission' then
      x.side, x.shared = 'rebel', true
      x.label = 'Play '..(ch.name or ch.mission)..(ch.forced and ' (forced)' or '')..', threat level '..tostring(ch.threatLevel)
    elseif r.step=='imperialUpgrade' then
      x.side = 'imperial'
      if ch.kind=='classCard' then x.label, x.value = 'Take the class card '..cardName(ch.card)..' ('..ch.cost..' XP)', 10+ch.cost
      elseif ch.kind=='agenda' then x.label, x.value = 'Buy the agenda card '..cardName(ch.card)..' ('..ch.cost..' influence)', 5+ch.cost
      else x.label, x.value = 'Done with the Imperial upgrades', 0 end
      x.text = x.label
    else
      x.side = 'rebel'
      if ch.kind=='classCard' then x.label = heroName(ch.hero)..' takes '..cardName(ch.card)..' ('..ch.cost..' XP)'
      elseif ch.kind=='buy' then x.label = 'Buy '..cardName(ch.card)..' for '..heroName(ch.hero)..' ('..ch.cost..' credits)'
      elseif ch.kind=='sell' then x.label = heroName(ch.hero)..' sells '..cardName(ch.card)..' for '..ch.credits..' credits'
      elseif ch.kind=='luck' then x.label, x.shared = 'Draw one more Item from tier '..ch.tier, true
      elseif r.upgrade and r.upgrade.phase=='class' then x.label, x.shared = 'Done with the class cards: on to the Items', true
      else x.label, x.shared = 'Done with the Rebel upgrades', true end
    end
    out[#out+1] = x
  end
  return out
end

function S.choose(cs, choice)
  local ok, why = IACampaign.choose(campaign(), cards(), cs.record, choice.id or choice)
  if not ok then return nil, why end
  if cs.record.step~='playing' and cs.record.step~='finished' and #IACampaign.choices(campaign(), cards(), cs.record)==0 then
    IACampaign.advance(campaign(), cs.record)
  end
  return true
end

-- The play's result goes in as the tracker gave it (IACampaign.applyResult takes the mission format's own form): its
-- campaign effects, facts, crates and counters.
function S.applyResult(cs, result)
  return IACampaign.applyResult(campaign(), cards(), cs.record, result)
end

function S.next(cs)
  local r = cs.record
  if r.step=='playing' and r.current then return r.current.mission, r.current.threatLevel end
  return nil
end

-- A Rebel Buddy's own hero, between missions: the most expensive class card its XP pays for, then the most expensive
-- Item the party's credits buy for it (spending shared credits, so the person is asked first). IARebel.campaignChoice
-- (ia-player's Rebel teammate, when it has one) decides instead. Returns the choice and Buddy's reason in a sentence.
function S.buddyPick(cs, choices, hero)
  if IARebel and type(IARebel.campaignChoice)=='function' then
    local ok, pick, why = pcall(IARebel.campaignChoice, S.publicRecord(cs), choices, hero)
    if ok and type(pick)=='table' then return pick, why or 'Buddy\'s Rebel player chose it.' end
  end
  local best, bestCost, kind = nil, nil, nil
  for _,ch in ipairs(choices) do
    if ch.hero==hero and ch.kind=='classCard' and (not best or ch.cost>bestCost or kind~='classCard') then best, bestCost, kind = ch, ch.cost, 'classCard' end
  end
  if best then return best, 'it is the strongest card '..heroName(hero)..'\'s '..heroOf(cs.record, hero).xp..' XP pays for' end
  for _,ch in ipairs(choices) do
    if ch.hero==hero and ch.kind=='buy' and (not best or ch.cost>bestCost) then best, bestCost = ch, ch.cost end
  end
  if best then return best, 'it is the best Item the party\'s '..cs.record.credits..' credits buy for '..heroName(hero) end
  return nil
end

-- What everyone may see of the record (IACampaign.rebelView), and a line about where it stands.
function S.publicRecord(cs) return IACampaign.rebelView(cs.record) end
-- Where the campaign stands, in words for the table (the record's step ids are not).
local STEPS = {rebelUpgrade='the Rebel upgrades', imperialUpgrade='the Imperial upgrades', mission='choosing the next mission',
  playing='the mission', finished='the end of the campaign'}
function S.summary(cs)
  local r = cs.record
  local stage = campaign().stages[r.stage]
  return 'Campaign stage '..r.stage..' of '..#campaign().stages..(stage and stage.kind and (' ('..stage.kind..')') or '')..': '..
    r.credits..' credits, '..r.influence..' influence. Now: '..(STEPS[r.step] or tostring(r.step))..'.'
end
