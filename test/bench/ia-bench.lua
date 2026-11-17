-- Imperial Assault benchmark engine: whole missions through the real tactics rules, mission tracker and players, for
-- ia-bench.mjs (run in Fengari, one Lua state per worker). IABench.missions() lists the missions that have a grid;
-- IABench.play(json) plays one and returns its result as JSON.
local root = IABENCH_ROOT or ''
dofile(root..'tts/workshop/json.lua')
dofile(root..'tts/imperial-assault/maps/map.lua')
for _,f in ipairs(IABENCH_MAPS or {'aftermath.lua'}) do dofile(root..'tts/imperial-assault/maps/'..f) end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile(root..'tts/imperial-assault/tactics/'..f..'.lua') end
dofile(root..'tts/imperial-assault/missions/mission.lua')
for _,f in ipairs(IABENCH_MISSIONS or {'aftermath.lua'}) do dofile(root..'tts/imperial-assault/missions/'..f) end
for _,f in ipairs({'cards', 'record', 'upgrades'}) do dofile(root..'tts/imperial-assault/campaign/'..f..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile(root..'tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match', 'campaign'}) do dofile(root..'tts/imperial-assault/player/'..f..'.lua') end

local J = Workshop.json
IABench = {}

function IABench.missions()
  local out = {}
  for id,m in pairs(IAMissions) do
    if type(m)=='table' and m.map and m.map.grid and IAMap.maps[m.map.grid] and m.setup then out[#out+1] = id end
  end
  table.sort(out)
  return J.encode(J.array(out))
end

function IABench.play(text)
  local g = J.decode(text)
  local settings, why = IAImperial.settings(g.settings or {})
  if not settings then error(why) end
  local rebel, why2 = IARebel.settings(g.rebelSettings or {})
  if not rebel then error(why2) end
  local m = IAMatch.new{mission=IAMissions[g.mission], seed=g.seed, heroes=g.heroes, activations=g.activations,
    settings=settings, rebelSettings=rebel, check=g.check, rebels=g.rebels, accept=g.accept}
  local ok, result = pcall(IAMatch.play, m)
  if not ok then return J.encode({seed=g.seed, mission=g.mission, error=tostring(result)}) end
  local questions = {}
  for _,q in ipairs(result.questions) do questions[q.kind] = (questions[q.kind] or 0)+1 end
  return J.encode({seed=g.seed, mission=g.mission, winner=result.winner or J.null, ending=result.ending or J.null,
    rounds=result.rounds, stalled=result.stalled or false, steps=result.steps, choices=result.choices, time=result.time,
    slowest=result.slowest, questions=questions, chosen=J.array(result.chosen or {}), objectsLeft=result.objectsLeft,
    heroesWounded=result.heroesWounded, imperialDefeated=result.imperialDefeated, threatSpent=result.threatSpent,
    refused=result.refused, heroes=J.array(g.heroes or {}), proposals=result.proposals, declined=result.declined,
    waits=result.waits, byController=result.byController, unsupported=result.unsupported})
end

-- A whole Core campaign (IACampaignPlay): {seed, heroes, buddy, imperialClass, settings, rebelSettings, stepLimit}.
function IABench.campaign(text)
  local g = J.decode(text)
  local settings, why = IAImperial.settings(g.settings or {})
  if not settings then error(why) end
  local rebel, why2 = IARebel.settings(g.rebelSettings or {})
  if not rebel then error(why2) end
  local t0 = os.clock and os.clock() or 0
  local ok, out = pcall(function()
    local cp = IACampaignPlay.new{seed=g.seed, heroes=g.heroes, buddy=g.buddy, imperialClass=g.imperialClass,
      settings=settings, rebelSettings=rebel, stepLimit=g.stepLimit, rebelStory=g.rebelStory}
    return IACampaignPlay.play(cp)
  end)
  if not ok then return J.encode({seed=g.seed, heroes=J.array(g.heroes or {}), error=tostring(out)}) end
  out.seconds = (os.clock and os.clock() or 0)-t0
  out.heroes = J.array(out.heroes or {})
  out.played = J.array(out.played or {})
  out.failures = J.array(out.failures or {})
  out.results = J.array(out.results or {})
  out.winner = out.winner or J.null
  return J.encode(out)
end
