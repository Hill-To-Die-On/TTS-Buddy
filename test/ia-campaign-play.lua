-- Imperial Assault: a whole Core campaign played offline (IACampaignPlay), short: every mission is set up and played by
-- IAMatch, but cut off after a few dozen choices (a cut-off mission goes to the campaign as an Imperial win), so the
-- whole log runs in about a minute. The record is checked after every step; no stage may stall or offer no legal
-- choice. The full run, missions played to their end, is test/bench/ia-campaign-run.mjs.
local IDS = {'aftermath', 'a-new-threat', 'a-simple-task', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'missions/campaign.lua', 'missions/core-campaign.lua', 'campaign/cards.lua', 'campaign/record.lua',
  'campaign/upgrades.lua', 'player/eval.lua', 'player/view.lua', 'player/imperial.lua', 'player/rebel.lua',
  'runner/runner.lua', 'runner/rules.lua', 'runner/effects.lua', 'player/match.lua', 'player/campaign.lua'}) do dofile('tts/imperial-assault/'..f) end
local CP, K = IACampaignPlay, IACampaigns.core

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end

do -- two heroes, one of them the Rebel Buddy, through the whole log
  local cp = CP.new{seed=7, heroes={'gaarkhan', 'jyn'}, buddy='jyn', stepLimit=40}
  local r = CP.play(cp)
  yes(r.winner=='rebel' or r.winner=='imperial', 'the campaign has a winner')
  local stages = 0
  for _,p in ipairs(r.played) do if not p.forced then stages = stages+1 end end
  eq(stages, #K.stages, 'a mission for every stage of the log')
  eq(r.played[#r.played].winner, r.winner, 'whoever wins the finale wins the campaign')
  local final = K.missions[r.played[#r.played].mission]
  eq(final.kind, 'finale', 'it ends with a finale')
  -- every failure is a mission cut off on purpose, nothing else (and a scored mission goes in with winner 'none')
  for _,f in ipairs(r.failures) do eq(f.what, 'stalled', 'seed 7: '..f.what..': '..f.why) end
  -- the stage between missions ran through the players' choices
  local rec = cp.record
  local bought = 0
  for _,h in ipairs(rec.heroes) do bought = bought+#h.classCards end
  yes(bought>0, 'the heroes took class cards')
end

do -- a mission's campaign effects go on as the mission format writes them (the campaign takes the format)
  local cp = {failures={}}
  local fx = CP.effectsOf(cp, {rewards={{kind='forcedMission', mission='captured'}, {kind='rewardCard', card='Imperial Industry', to='imperial'},
    {kind='xp', each=1}, {kind='setFlag', flag='x'}}}, IAMissions.aftermath, {ending='x'})
  local kinds = {}
  for _,e in ipairs(fx) do kinds[#kinds+1] = e.kind end
  eq(table.concat(kinds, ','), 'forcedMission,rewardCard,xp', 'campaign effects only, unchanged')
end

do -- a reward the Rebels choose a hero for goes to the Rebel Buddy's hero
  local cp = {failures={}, buddy='jyn', record={heroes={{id='gaarkhan'}, {id='jyn'}}}}
  local fx = CP.effectsOf(cp, {rewards={{kind='rewardCard', card='Rebel Recon', to='rebel', choice='rebel'}}}, IAMissions.aftermath, {ending='x'})
  eq(fx[1].hero, 'jyn', 'the Rebels give it to a hero')
end

print('Imperial Assault offline campaign tests passed')
