-- Imperial Assault offline: a whole campaign played in the rules logic. Pure Lua 5.2 with no Tabletop Simulator calls.
-- Needs the campaign layer (campaign/files.json), the missions and their maps, and the players (player/files.json).
--
-- IACampaignPlay.new{seed=, heroes={...}, buddy=heroId, imperialClass=, green=, agendaSets=, settings=,
--   rebelSettings=, stepLimit=, check=, rebelStory=}
--   rebelStory=true is for reaching every mission, not for win rates: every mission is still played to its end, but a
--   story mission's result goes to the campaign as a Rebel win (with the mission's own Rebel ending), so the story
--   branches the scripted Rebels rarely win are reached too.
--   Starts a Core campaign record (IACampaign.start). The heroes are played by scripted stand-ins for people, except
--   `buddy`, which the Rebel Buddy (IARebel) plays; Buddy's Imperial player (IAImperial) is the Empire.
-- IACampaignPlay.step(cp) -> true while the campaign goes on: one step of the record, checked afterwards.
--   mission          the next mission, from the campaign's legal choices (the Rebel Buddy proposes, the people agree)
--   playing          the mission played to its end by IAMatch at the campaign's threat level, with the heroes' class
--                    cards and the Empire's; its real result (winner, facts, crates, the campaign effects) goes into
--                    IACampaign.applyResult
--   rebelUpgrade     the Rebel Buddy's own hero through IARebel.stage (its proposals accepted), the other heroes by
--                    the scripted people: class cards first, then the best item each can use, then done
--   imperialUpgrade  IAImperial's stage question over the Imperial choices: class cards, then agenda cards, then done
-- IACampaignPlay.play(cp) -> {winner=, played={...}, steps=, failures={...}, missions=n, stalled=n}
-- A mission that stalls (no winner within stepLimit choices) goes to the campaign as an Imperial win and is listed in
-- failures, as is any result the campaign refuses (it is then retried without the effects it refused).
IACampaignPlay = IACampaignPlay or {}
local CP = IACampaignPlay
local T = IATactics

local CAMPAIGN_KINDS = {xp=true, credits=true, influence=true, missionCard=true, reward=true, ally=true, villain=true, forced=true}

local function campaign() return IACampaigns.core end
local function cards() return IACampaignCards.core end

local function fail(cp, what, why)
  cp.failures[#cp.failures+1] = {seed=cp.seed, step=cp.steps, at=cp.record.step, mission=cp.record.current and cp.record.current.mission,
    what=what, why=tostring(why)}
end

local function check(cp, label)
  local why = IACampaign.checkRecord(campaign(), cards(), cp.record)
  if why then error('seed '..tostring(cp.seed)..', '..label..': the record is wrong: '..why) end
end

function CP.new(o)
  local K, CARDS = campaign(), cards()
  local greens, sets = o.green, o.agendaSets
  if not greens then
    greens = {}
    local seen = {}
    for _,sm in ipairs(CARDS.sideMissions) do
      if sm.deck=='green' and #greens<4 and not (sm.ally and seen[sm.ally]) then
        greens[#greens+1] = sm.mission
        if sm.ally then seen[sm.ally] = true end
      end
    end
  end
  if not sets then
    sets = {}
    for _,s in ipairs(CARDS.agendaSets) do if #sets<6 then sets[#sets+1] = s.id end end
  end
  local r, why = IACampaign.start(K, CARDS, {heroes=o.heroes, imperialClass=o.imperialClass or 'militaryMight', green=greens,
    agendaSets=sets, seed=o.seed or 1})
  if not r then error('the campaign would not start: '..tostring(why)) end
  local cp = {seed=o.seed or 1, record=r, heroes=o.heroes, buddy=o.buddy, settings=o.settings, rebelSettings=o.rebelSettings,
    stepLimit=o.stepLimit or 4000, failures={}, steps=0, missions={}, stalled=0, check=o.check~=false, results={},
    rebelStory=o.rebelStory}
  if cp.check then check(cp, 'start') end
  return cp
end

-- The Rebels' choice of the next mission: the Rebel Buddy proposes, and the people agree.
local function chooseMission(cp, legal)
  local K, CARDS = campaign(), cards()
  local sv = IAView.stage(K, CARDS, cp.record, {own={cp.buddy}, choices=legal})
  local res = IARebel.stage(CARDS, sv, cp.rebelSettings)
  local pick = res and (res.choice or res)
  if not pick or pick.kind~='mission' then pick = legal[1] end
  return pick
end

-- The campaign's effects of a mission played: the ending's and the rewards', in the campaign's names.
function CP.effectsOf(cp, m, mission, res)
  local effects = {}
  local given = m.rewards or {}
  if not res.ending then
    -- No ending: the mission's own rewards are still given, whichever side won (they come with every ending).
    given = {}
    for _,e in ipairs(mission.rewards or {}) do given[#given+1] = e end
  end
  for _,e in ipairs(given) do
    local k = e.kind
    if k=='rewardCard' then k = 'reward' elseif k=='forcedMission' then k = 'forced' end
    -- WORKAROUND (contradictions.md, "Captured forced twice"; remove when ia-campaign settles it): a forced mission the
    -- mission lists (Incoming's and Drawn In's Captured) is also in the campaign's structure (core-campaign.lua forced=),
    -- which queues it from the outcome: given both ways it would be played twice.
    if k=='forced' then
      cp.droppedForced = (cp.droppedForced or 0)+1
      k = nil
    end
    if k and CAMPAIGN_KINDS[k] then
      local x = {}
      for kk,v in pairs(e) do x[kk] = v end
      x.kind = k
      if k=='reward' then
        -- WORKAROUND (contradictions.md, "how a reward card is named"; remove when the format and the campaign agree):
        -- the mission format names a card by its printed name and its side with to=; the campaign by id and side=
        for _,rc in ipairs(cards().rewards or {}) do if rc.name==e.card then x.card = rc.id end end
        if e.to=='imperial' then x.side = 'imperial' end
      end
      for _,f in ipairs({'amount', 'each', 'perHero'}) do if type(x[f])=='table' then x[f] = IAMission.amount(m.tracker, x[f]) end end
      effects[#effects+1] = x
    end
  end
  return effects
end

-- A mission played by IAMatch, and its result for the campaign.
local function playMission(cp)
  local r = cp.record
  local id = r.current.mission
  local mission = IAMissions[id]
  if not (mission and mission.map and IAMap.maps[mission.map.grid]) then
    fail(cp, 'no playable mission', id)
    return {mission=id, winner='imperial', facts={roundsPlayed=0}, crates=0, effects={}}
  end
  local heroes, heroCards = {}, {}
  for i,h in ipairs(r.heroes) do heroes[i] = h.id; heroCards[h.id] = h.classCards end
  local rebels = {}
  for _,h in ipairs(heroes) do
    rebels[#rebels+1] = {id=h, kind=h==cp.buddy and 'buddy' or 'person', heroes={h}}
  end
  local seed = cp.seed*1000+#r.played+1
  local ok, m = pcall(IAMatch.new, {mission=mission, heroes=heroes, rebels=rebels, seed=seed, threatLevel=r.current.threatLevel,
    heroCards=heroCards, imperialCards=r.imperial.classCards, settings=cp.settings, rebelSettings=cp.rebelSettings, check=cp.check})
  if not ok then
    fail(cp, 'set up', m)
    return {mission=id, winner='imperial', facts={roundsPlayed=0}, crates=0, effects={}}
  end
  local done, res = pcall(IAMatch.play, m, cp.stepLimit)
  if not done then
    fail(cp, 'play', res)
    return {mission=id, winner='imperial', facts={roundsPlayed=m.s.round}, crates=0, effects={}}
  end
  cp.missions[id] = (cp.missions[id] or 0)+1
  local winner = res.winner
  if not res.ending then
    cp.stalled = cp.stalled+1
    fail(cp, 'stalled', id..' had no winner after '..res.steps..' choices')
    winner = 'imperial'
  elseif winner~='rebel' and winner~='imperial' then
    -- WORKAROUND (contradictions.md, "a scored mission's winner"; remove when ia-campaign settles it): a scored mission
    -- (Generous Donations) ends with no winner, but the campaign takes one: the heroes completed it.
    cp.scored = (cp.scored or 0)+1
    winner = 'rebel'
  end
  local effects = CP.effectsOf(cp, m, mission, res)
  local crates = 0
  for _,e in ipairs(m.s.log) do if e.event=='interact' and e.kind=='crate' then crates = crates+1 end end
  local facts = {roundsPlayed=res.rounds, ending=res.ending}
  for i,cid in ipairs(m.chosen or {}) do facts['chosen'..i] = cid end
  -- Under Siege: the Empire won before the end of round 6 (its four capture points secured).
  if id=='under-siege' and winner=='imperial' and (res.rounds or 99)<6 then facts.earlyCapture = true end
  local kind = campaign().missions[id] and campaign().missions[id].kind
  if cp.rebelStory and (kind=='story' or kind=='introduction') and winner~='rebel' then
    -- coverage: the mission's own Rebel ending, with its effects and the rewards
    for _,en in ipairs(mission.endings or {}) do
      if en.winner=='rebel' and winner~='rebel' then
        winner = 'rebel'
        facts.ending = en.id
        local fake = {rewards={}, tracker=m.tracker, chosen=m.chosen}
        for _,e in ipairs(en.effects or {}) do fake.rewards[#fake.rewards+1] = e end
        for _,e in ipairs(mission.rewards or {}) do fake.rewards[#fake.rewards+1] = e end
        effects = CP.effectsOf(cp, fake, mission, {ending=en.id})
      end
    end
    cp.forcedOutcomes = (cp.forcedOutcomes or 0)+1
  end
  local out = {mission=id, winner=winner, facts=facts, crates=crates, effects=effects, rounds=res.rounds, ending=res.ending}
  cp.results[#cp.results+1] = {mission=id, winner=winner, ending=res.ending, rounds=res.rounds, stalled=res.stalled,
    deadActive=res.deadActive, scored=res.winner~='rebel' and res.winner~='imperial' and res.ending~=nil}
  cp.deadActive = (cp.deadActive or 0)+(res.deadActive or 0)
  if (res.deadActive or 0)>0 then cp.deadActiveMissions = (cp.deadActiveMissions or 0)+1 end
  return out
end

-- The scripted people's stage choices for their own heroes: the dearest class card they can take, else the best
-- item their hero can use, else nothing.
local function personPick(cp, legal, hero)
  local best, bestV = nil, -1
  for _,ch in ipairs(legal) do
    if ch.hero==hero and ch.kind=='classCard' and (ch.cost or 0)+100>bestV then best, bestV = ch, (ch.cost or 0)+100 end
  end
  if best then return best end
  local u = T.UNITS[hero]
  for _,ch in ipairs(legal) do
    if ch.hero==hero and ch.kind=='buy' then
      local item = nil
      for _,it in ipairs(cards().items) do if it.id==ch.card then item = it end end
      local v = (ch.cost or 0)/100
      if item and u and u.attack and item.kind==u.attack.type then v = v+5 elseif item and item.kind=='armour' then v = v+3 end
      if v>bestV then best, bestV = ch, v end
    end
  end
  return best
end

local function rebelUpgrade(cp, legal)
  local K, CARDS = campaign(), cards()
  cp.declined = cp.declined or {}
  -- the Rebel Buddy for its own hero first
  local sv = IAView.stage(K, CARDS, cp.record, {own={cp.buddy}, choices=legal, declined=cp.declined})
  local res = IARebel.stage(CARDS, sv, cp.rebelSettings)
  local pick = res and (res.choice or res)
  if pick and pick.kind~='done' then return pick end
  -- then each person for their own hero
  for _,h in ipairs(cp.record.heroes) do
    if h.id~=cp.buddy then
      local p = personPick(cp, legal, h.id)
      if p then return p end
    end
  end
  for _,ch in ipairs(legal) do if ch.kind=='done' then return ch end end
  return legal[#legal]
end

local function imperialUpgrade(cp, legal)
  local q = IAImperial.question(nil, nil, nil, {kind='stage', choices=legal}, cp.settings)
  local opt = IAImperial.answer(q, q.answer)
  local id = opt and opt.id
  for _,ch in ipairs(legal) do if ch.id==id then return ch end end
  return legal[#legal]
end

function CP.step(cp)
  local K, CARDS = campaign(), cards()
  local r = cp.record
  if r.step=='finished' then return false end
  cp.steps = cp.steps+1
  if cp.steps>3000 then error('seed '..tostring(cp.seed)..': the campaign did not end') end
  local label = r.step
  if r.step=='playing' then
    local result = playMission(cp)
    local ok, why = IACampaign.applyResult(K, CARDS, r, result)
    if not ok then
      fail(cp, 'result refused', why)
      -- try again without what it refused, keeping experience, credits and influence
      local kept = {}
      for _,e in ipairs(result.effects) do if e.kind=='xp' or e.kind=='credits' or e.kind=='influence' then kept[#kept+1] = e end end
      result.effects = kept
      ok, why = IACampaign.applyResult(K, CARDS, r, result)
      if not ok then
        result.effects = {}
        ok, why = IACampaign.applyResult(K, CARDS, r, result)
        if not ok then error('seed '..tostring(cp.seed)..': the campaign refused '..result.mission..' even bare: '..tostring(why)) end
      end
    end
  else
    local legal = IACampaign.choices(K, CARDS, r)
    if #legal==0 then error('seed '..tostring(cp.seed)..': no legal choice at '..tostring(r.step)) end
    local pick = nil
    if r.step=='mission' then pick = chooseMission(cp, legal)
    elseif r.step=='rebelUpgrade' then pick = rebelUpgrade(cp, legal)
    elseif r.step=='imperialUpgrade' then pick = imperialUpgrade(cp, legal)
    else pick = legal[1] end
    local before = r.step..'|'..tostring(r.stage)..'|'..tostring(r.part)
    local ok, why = IACampaign.choose(K, CARDS, r, pick.id)
    if not ok then
      fail(cp, 'choice refused', why)
      cp.declined = cp.declined or {}
      cp.declined[pick.id] = true
      -- fall back to finishing this part of the stage
      local done = nil
      for _,ch in ipairs(legal) do if ch.kind=='done' then done = ch end end
      if not done or not IACampaign.choose(K, CARDS, r, done.id) then error('seed '..tostring(cp.seed)..': stuck at '..before) end
    end
    if r.step~='rebelUpgrade' then cp.declined = {} end
  end
  if cp.check then check(cp, 'step '..cp.steps..' ('..label..')') end
  return r.step~='finished'
end

function CP.play(cp)
  while CP.step(cp) do end
  local played = {}
  for i,p in ipairs(cp.record.played) do played[i] = {mission=p.mission, winner=p.winner, kind=p.kind, forced=p.forced} end
  return {seed=cp.seed, heroes=cp.heroes, buddy=cp.buddy, winner=cp.record.winner, played=played, steps=cp.steps,
    forcedOutcomes=cp.forcedOutcomes or 0, deadActive=cp.deadActive or 0, deadActiveMissions=cp.deadActiveMissions or 0,
    droppedForced=cp.droppedForced or 0, scored=cp.scored or 0,
    failures=cp.failures, stalled=cp.stalled, results=cp.results}
end
