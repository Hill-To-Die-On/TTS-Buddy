-- Imperial Assault: the campaign layer takes mission results as the mission format makes them (missions/FORMAT.md is
-- the contract). Every ending of every Core mission is produced by the real tracker (IAMission) and applied to a
-- record placed where that mission is played; then the three cases ia-player's campaigns found: Captured forced by
-- both the mission and the campaign structure, Generous Donations' scored ending with no winner, and reward cards
-- named by their printed name.
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
dofile('tts/imperial-assault/campaign/cards.lua')
dofile('tts/imperial-assault/campaign/record.lua')
dofile('tts/imperial-assault/campaign/upgrades.lua')
local C, K, CARDS = IACampaign, IACampaigns.core, IACampaignCards.core
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function count(list, v) local n = 0; for _,x in ipairs(list) do if x==v then n = n+1 end end; return n end

for id in pairs(K.missions) do dofile('tts/imperial-assault/missions/'..id..'.lua') end

local sideCard, agendaType, greens, sets = {}, {}, {}, {}
for _,s in ipairs(CARDS.sideMissions) do sideCard[s.mission] = s; if s.deck=='green' then greens[#greens+1] = s.mission end end
for _,set in ipairs(CARDS.agendaSets) do
  sets[#sets+1] = set.id
  for _,c in ipairs(set.cards) do if c.mission then agendaType[c.mission] = c.type end end
end

-- A record with the mission being played: the stage it belongs to, and the heroes it needs.
local function playing(id)
  local m = K.missions[id]
  local heroes = {'diala', 'fenn', 'gaarkhan', 'jyn'}
  local own = sideCard[id] and sideCard[id].hero
  if own and count(heroes, own)==0 then heroes[4] = own end
  local r = assert(C.start(K, CARDS, {heroes=heroes, imperialClass='subversiveTactics', green={greens[1], greens[2], greens[3], greens[4]},
    agendaSets=sets, seed=11}))
  if m.kind~='introduction' then
    local stage = ({side=2, story=3, forced=3, finale=#K.stages})[m.kind]
    r.stage, r.part, r.step, r.activeSide = stage, 'mission', 'mission', {}
    C.remove(r.sideDeck, id)
    if m.kind=='forced' or agendaType[id]=='forced' then r.forced = {id}
    elseif m.kind=='side' then r.activeSide = {id}
    else r.story = id end
  end
  local ch = nil
  for _,c in ipairs(C.missionChoices(K, r)) do if c.mission==id then ch = c end end
  yes(ch, id..' can be chosen'); assert(C.chooseMission(K, r, ch))
  eq(r.step, 'playing', id)
  return r
end

-- The tracker's own ending for one of the mission's endings, as a result for the campaign: its effects and rewards
-- whose conditions held, filtered to the campaign's effects, and the tracker's counters at the end. A reward card the
-- Rebels give to a hero of their choice (choice='rebel') carries their pick in hero, as the caller fills it in.
local function result(id, endingId, counters, facts, pick)
  local ms = IAMission.new(IAMissions[id], {heroes=4, threatLevel=3})
  for k,v in pairs(counters or {}) do ms.counters[k] = v end
  for _,e in ipairs(IAMissions[id].endings) do if e.id==endingId then ms.tie = {e} end end
  local out = assert(IAMission.endWith(ms, endingId))
  local effects = {}
  for _,list in ipairs({out.ending.effects, out.ending.rewards}) do
    for _,e in ipairs(list or {}) do
      if C.CAMPAIGN_EFFECTS[e.kind] then
        if e.choice=='rebel' and not e.hero and pick~=false then
          local x = {}
          for k,v in pairs(e) do x[k] = v end
          x.hero = pick or 'diala'
          e = x
        end
        effects[#effects+1] = e
      end
    end
  end
  return {mission=id, winner=out.ending.winner, crates=0, facts=facts or {}, counters=ms.counters, effects=effects}
end

do -- every ending of every Core mission, as the tracker hands it back, is accepted
  local n = 0
  for id in pairs(K.missions) do
    for _,e in ipairs(IAMissions[id].endings) do
      local r = playing(id)
      local ok, why = C.applyResult(K, CARDS, r, result(id, e.id))
      if not ok then error(id..', ending '..e.id..': '..tostring(why)) end
      eq(C.checkRecord(K, CARDS, r), nil, id..', ending '..e.id..': the record checks')
      n = n+1
    end
  end
  yes(n>=60, 'every ending of the Core missions ('..n..')')
end

do -- 1. Captured forced by Incoming or Drawn In is queued once: the campaign structure and the mission's effect agree
  for _,id in ipairs({'incoming', 'drawn-in'}) do
    for _,e in ipairs(IAMissions[id].endings) do
      if e.winner=='imperial' then
        local res = result(id, e.id)
        local said = 0
        for _,x in ipairs(res.effects) do if x.kind=='forcedMission' then said = said+1 end end
        eq(said, 1, id..' itself forces Captured')
        local r = playing(id)
        assert(C.applyResult(K, CARDS, r, res))
        eq(count(r.forced, 'captured'), 1, id..': Captured is queued once')
        eq(r.step, 'mission'); eq(C.missionChoices(K, r)[1].mission, 'captured', 'and is played next')
      end
    end
  end
  -- A forced mission named only by an effect is still queued.
  local r = playing('a-new-threat')
  local res = result('a-new-threat', IAMissions['a-new-threat'].endings[1].id)
  res.effects[#res.effects+1] = {kind='forcedMission', mission='captured'}
  assert(C.applyResult(K, CARDS, r, res)); eq(count(r.forced, 'captured'), 1, 'a forced mission named by an effect alone')
end

do -- 2. Generous Donations is scored: no winner, the rewards as scored, and the next step a side mission gives
  local r = playing('generous-donations')
  local credits, influence, xp = r.credits, r.influence, r.heroes[1].xp
  local side = #r.activeSide
  local res = result('generous-donations', 'over', {claimed=7})
  eq(res.winner, 'none')
  assert(C.applyResult(K, CARDS, r, res))
  eq(r.credits, credits + 100*4 + 2*100*4, '100 a hero, and 100 a hero for every three of the seven tokens claimed')
  eq(r.influence, influence + 1 + 1, '1, and 1 for every three of the five tokens left')
  eq(r.heroes[1].xp, xp+1); eq(r.played[#r.played].winner, 'none')
  eq(r.step, 'rebelUpgrade', 'the upgrade stages follow'); eq(#r.activeSide, side, 'it leaves the active missions and one more is drawn')
  eq(C.checkRecord(K, CARDS, r), nil)
  r.played[#r.played].kind = 'story'
  yes(C.checkRecord(K, CARDS, r), 'the checker allows no winner only for a side mission')
  -- a counted amount needs the counters it counts
  r = playing('generous-donations')
  res = result('generous-donations', 'over', {claimed=7}); res.counters = nil
  local ok, why = C.applyResult(K, CARDS, r, res)
  yes(not ok and why:find('claimed'), 'a counted amount without the counters is refused: '..tostring(why))
  eq(r.step, 'playing', 'and the record is unchanged')
  -- only a scored side mission ends with no winner
  r = playing('incoming')
  ok, why = C.applyResult(K, CARDS, r, {mission='incoming', winner='none', effects={}})
  yes(not ok and why:find('winner'), 'a story mission needs a winner')
end

do -- 3. A reward card named by its printed name, to the Imperial player or a hero
  local r = playing('means-of-production')
  local imperialEnding = nil
  for _,e in ipairs(IAMissions['means-of-production'].endings) do if e.winner=='imperial' then imperialEnding = e.id end end
  assert(C.applyResult(K, CARDS, r, result('means-of-production', imperialEnding)))
  eq(count(r.imperial.rewards, 'imperialIndustryReward'), 1, 'Imperial Industry goes to the Imperial player')
  r = playing('high-moon')
  local rebelEnding = nil
  for _,e in ipairs(IAMissions['high-moon'].endings) do if e.winner=='rebel' then rebelEnding = e.id end end
  assert(C.applyResult(K, CARDS, r, result('high-moon', rebelEnding)))
  local jyn = nil
  for _,h in ipairs(r.heroes) do if h.id=='jyn' then jyn = h end end
  eq(count(jyn.rewards, 'peacemaker'), 1, 'Peacemaker goes to Jyn')
  -- an unknown name is refused, naming it
  r = playing('means-of-production')
  local ok, why = C.applyResult(K, CARDS, r, {mission='means-of-production', winner='imperial',
    effects={{kind='rewardCard', card='Imperial Industryy', to='imperial'}}})
  yes(not ok and why:find('Imperial Industryy', 1, true), 'an unknown reward card is refused: '..tostring(why))
  eq(#r.imperial.rewards, 0)
  -- the Rebels' choice of hero: refused until it is made, then given to that hero
  r = playing('vipers-den')
  ok, why = C.applyResult(K, CARDS, r, result('vipers-den', 'core-recovered', nil, nil, false))
  yes(not ok and why:find('Rebels choose'), 'a reward the Rebels give needs their pick: '..tostring(why))
  assert(C.applyResult(K, CARDS, r, result('vipers-den', 'core-recovered', nil, nil, 'fenn')))
  eq(count(r.heroes[2].rewards, 'rebelRecon'), 1, 'Rebel Recon goes to Fenn, the Rebels\' pick'); eq(r.heroes[2].id, 'fenn')
end

do -- the format's other campaign effects: xp for the heroes or the Imperial player, allies by unit id, the finale
  local r = playing('a-new-threat')
  local hx, ix = r.heroes[1].xp, r.imperial.xp
  assert(C.applyResult(K, CARDS, r, {mission='a-new-threat', winner='rebel', effects={{kind='missionCard', card='Imperial Hospitality'},
    {kind='xp', heroes=1}, {kind='xp', imperial=2}}}))
  eq(r.heroes[1].xp, hx+1); eq(r.imperial.xp, ix+2)
  r = playing('homecoming')
  local rebelEnding = nil
  for _,e in ipairs(IAMissions.homecoming.endings) do if e.winner=='rebel' then rebelEnding = e.id end end
  assert(C.applyResult(K, CARDS, r, result('homecoming', rebelEnding)))
  eq(count(r.allies, 'luke'), 1, 'Luke joins by his unit id')
  r = playing('desperate-hour')
  local ok, why = C.applyResult(K, CARDS, r, {mission='desperate-hour', winner='rebel', effects={{kind='winCampaign', side='imperial'}}})
  yes(not ok and why:find('campaign'), 'winCampaign must agree with the winner: '..tostring(why))
  r = playing('a-new-threat')
  ok = C.applyResult(K, CARDS, r, {mission='a-new-threat', winner='rebel', effects={{kind='missionCard', card='Imperial Hospitality'}, {kind='winCampaign', side='rebel'}}})
  yes(not ok, 'only a finale wins the campaign')
end

do -- the green side missions' allies are tactics unit ids
  dofile('tts/imperial-assault/tactics/units.lua')
  for _,s in ipairs(CARDS.sideMissions) do if s.ally then yes(IATactics.UNITS[s.ally], s.mission..': ally '..s.ally..' is a unit id') end end
end

print('Imperial Assault campaign format tests passed')
