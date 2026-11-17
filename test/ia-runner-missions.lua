-- Imperial Assault: every Core mission played from setup to an ending its own rules declare, through the shared mission
-- runner (IARunner) and the offline match's players, with the tactics state checked after every choice and no stalls.
-- Each mission with an ending for each side must be winnable by both: sensible players on both sides first, then, for
-- a side that hasn't won yet, against an opponent who only ends its activations (the ending is reachable through the
-- rules, which is what this checks; the balance benchmarks measure who usually wins).
--
-- lua test/ia-runner-missions.lua [mission|all] [seeds] [first seed]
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
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
local T, M = IATactics, IAMatch

local only = arg and arg[1] or 'all'
local seeds = tonumber(arg and arg[2]) or 2
local first = tonumber(arg and arg[3]) or 1
local LIMIT = 3000

local function party(m)
  local out = {}
  for _,h in ipairs(m.setup.requiredHeroes or {}) do out[#out+1] = h end
  for _,h in ipairs({'fenn', 'gaarkhan', 'diala', 'jyn', 'mak', 'gideon'}) do
    local has = false
    for _,x in ipairs(out) do if x==h then has = true end end
    if not has and #out<3 then out[#out+1] = h end
  end
  return out
end

-- A side that only ends its activations (and stays put when ordered), and answers every decision with nothing.
local function passive(view)
  local legal = view.legal or {}
  for _,c in ipairs(legal) do if c.type=='end' then return c end end
  for _,c in ipairs(legal) do if (c.type=='ordered' or c.type=='followAttack' or c.type=='cleave' or c.type=='reroll' or c.type=='card' or c.type=='endOfRound') and not c.to and not c.target and not c.card and not c.die then return c end end
  for _,c in ipairs(legal) do if c.type=='activate' then return c end end
  return legal[#legal]
end
local function makePassive(m, side)
  if side=='imperial' then
    m.players.imperial = function(s, tracker, view) return passive(view) end
    local base = m.deciders.imperial
    m.deciders.imperial = function(s, tracker, view, ask)
      local q = base(s, tracker, view, ask)
      if ask.kind=='threat' then return {kind='threat', options={{letter='A', text='nothing', actions={}}}, answer='A'} end
      return q
    end
  else
    m.rebels[1].choose = function(rv) return passive(rv) end
  end
end

local function play(id, seed, passiveSide)
  -- Against a passive Empire, the Rebels are told what the mission's hidden events wait for (M.hints): this checks the
  -- ending can be reached through the rules, not that the Rebels would find it.
  -- Against passive Rebels, the Empire goes all out for its own objectives (destroy=20).
  local m = M.new{mission=IAMissions[id], heroes=party(IAMissions[id]), seed=seed, check=true, hints=passiveSide=='imperial',
    settings=passiveSide=='rebel' and IAImperial.settings and IAImperial.settings({destroy=20}) or nil}
  if passiveSide then makePassive(m, passiveSide) end
  local r = M.play(m, LIMIT)
  return r, m
end

local failures = {}
local function fail(msg) failures[#failures+1] = msg; print('FAIL '..msg) end
local total, t0 = 0, os.clock()
for _,id in ipairs(IDS) do
  if only=='all' or only==id or (','..only..','):find(','..id..',', 1, true) then
    local m0 = IAMissions[id]
    local both = false
    local need = {}
    for _,e in ipairs(m0.endings) do need[e.winner] = true end
    both = need.rebel and need.imperial
    local won = {}
    local lines = {}
    local function run(seed, passiveSide)
      local ok, r, m = pcall(play, id, seed, passiveSide)
      total = total+1
      if not ok then fail(id..' seed '..seed..(passiveSide and (' ('..passiveSide..' passive)') or '')..': '..tostring(r)); return end
      if r.stalled or not r.ending then fail(id..' seed '..seed..(passiveSide and (' ('..passiveSide..' passive)') or '')..': stalled after '..r.steps..' choices in round '..tostring(r.rounds)); return end
      won[r.winner] = true
      local u = {}
      for k,v in pairs(r.unsupported or {}) do u[#u+1] = k..'='..v end
      table.sort(u)
      lines[#lines+1] = (passiveSide and (passiveSide:sub(1, 3)..'-passive ') or '')..'s'..seed..' '..r.winner..':'..r.ending..' r'..r.rounds..
        (#u>0 and (' ['..table.concat(u, ',')..']') or '')
    end
    for seed=first,first+seeds-1 do run(seed) end
    if both and not won.rebel then for seed=first,first+seeds-1 do if not won.rebel then run(seed, 'imperial') end end end
    if both and not won.imperial then for seed=first,first+seeds-1 do if not won.imperial then run(seed, 'rebel') end end end
    if both and not (won.rebel and won.imperial) then fail(id..': both sides can win, but only '..(won.rebel and 'the Rebels' or won.imperial and 'the Empire' or 'nobody')..' did') end
    print(id..': '..table.concat(lines, ' | '))
  end
end
print(string.format('%d games in %.0f s', total, os.clock()-t0))
if #failures>0 then error(#failures..' failures', 0) end
print('Every Core mission played to its own ending')
