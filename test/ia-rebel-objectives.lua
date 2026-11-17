-- Imperial Assault: the Rebel players go for the mission's win, not for kills. Two Rebel Buddies (IARebel, one hero
-- each, Fenn and Gaarkhan at baseline) play missions whose Rebel win is an objective to destroy or reach, against the
-- Imperial player (IAImperial), over a run of fixed seeds. It counts the Rebel wins and when the Rebels first work on
-- each objective, and checks them against floors. Slow (about 20 seconds a game), so it is not part of npm test:
--
-- lua test/ia-rebel-objectives.lua [mission|all] [seeds] [first seed]
--
-- Target of Opportunity is the hard one. The data core is behind the Archive door, 8 health and 5 block: the heroes'
-- dice can't get through 5 block unless focused, and the freed Saboteurs only just can (about 0.2 damage an attack,
-- with the surge the mission gives them). So the win is rare for two heroes at baseline; what is checked is that the
-- Rebels play for it: they slice the terminal, open the Cell door to free the Saboteurs, and attack the Archive door.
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
local M = IAMatch

local only = arg and arg[1] or 'all'
local seeds = tonumber(arg and arg[2]) or 10
local first = tonumber(arg and arg[3]) or 1

-- Each mission: the floors its results must reach (shares of the seeds played), and the objectives whose first round
-- is counted: 'attack:<id>' (a Rebel attack on it) or 'interact:<id>'.
local CASES = {
  ['target-of-opportunity'] = {
    watch = {'interact:terminal', 'interact:cell-door', 'attack:archive-door', 'attack:data-core'},
    floors = {{what='interact:terminal', by=3, share=0.8}, {what='interact:cell-door', by=4, share=0.5},
      {what='attack:archive-door', share=0.5}},
  },
  aftermath = {floors = {{what='win', share=0.5}}},
  ['a-simple-task'] = {floors = {{what='win', share=0.5}}},
  -- the keycard is secret (the Rebel view names no token), so the Rebels defeat its holders and turn the tokens over
  ['the-spice-job'] = {floors = {{what='win', share=0.3}}},
}

local function party(mission)
  local out = {}
  for _,h in ipairs(mission.setup.requiredHeroes or {}) do out[#out+1] = h end
  for _,h in ipairs({'fenn', 'gaarkhan'}) do
    local has = false
    for _,x in ipairs(out) do if x==h then has = true end end
    if not has and #out<2 then out[#out+1] = h end
  end
  return out
end

local function play(id, seed, watch)
  local mission = IAMissions[id]
  local heroes = party(mission)
  local rebels = {}
  for i,h in ipairs(heroes) do rebels[i] = {id='buddy-'..i, kind='buddy', heroes={h}} end
  local m = M.new{mission=mission, heroes=heroes, seed=seed, rebels=rebels, check=true}
  local firstAt = {}
  local base = M.rebelChoice
  M.rebelChoice = function(mm, legal)
    local c = base(mm, legal)
    if c and (c.type=='attack' or c.type=='interact') then
      local k = (c.type=='attack' and 'attack:' or 'interact:')..tostring(c.target)
      if firstAt[k]==nil then firstAt[k] = mm.s.round end
    end
    return c
  end
  local ok, r = pcall(M.play, m)
  M.rebelChoice = base
  if not ok then error(id..' seed '..seed..': '..tostring(r), 0) end
  return r, firstAt
end

local failures = {}
for _,id in ipairs(IDS) do
  local case = CASES[id]
  if case and (only=='all' or only==id) then
    local wins, n, stalls = 0, 0, 0
    local reached, reachedBy = {}, {}
    for seed=first,first+seeds-1 do
      local r, firstAt = play(id, seed, case.watch)
      n = n+1
      if r.winner=='rebel' then wins = wins+1 end
      if r.stalled then stalls = stalls+1 end
      local line = {}
      for _,w in ipairs(case.watch or {}) do
        line[#line+1] = w..'='..tostring(firstAt[w] or '-')
        if firstAt[w] then reached[w] = (reached[w] or 0)+1 end
      end
      for _,fl in ipairs(case.floors) do
        if fl.by and firstAt[fl.what] and firstAt[fl.what]<=fl.by then reachedBy[fl.what] = (reachedBy[fl.what] or 0)+1 end
      end
      print(string.format('%s seed %d: %s (%s, round %s) %s', id, seed, tostring(r.winner), tostring(r.ending), tostring(r.rounds),
        table.concat(line, ' ')))
    end
    print(string.format('%s: Rebel wins %d of %d (%.0f%%), %d stalled', id, wins, n, 100*wins/n, stalls))
    if stalls>0 then failures[#failures+1] = id..': '..stalls..' stalled' end
    for _,fl in ipairs(case.floors) do
      local got = fl.what=='win' and wins or (fl.by and (reachedBy[fl.what] or 0)) or (reached[fl.what] or 0)
      local need = math.ceil(fl.share*n)
      local what = fl.what=='win' and 'Rebel wins' or (fl.what..(fl.by and (' by round '..fl.by) or ''))
      print(string.format('  %s: %d of %d (floor %d)', what, got, n, need))
      if got<need then failures[#failures+1] = string.format('%s: %s in %d of %d, floor %d', id, what, got, n, need) end
    end
  end
end
if #failures>0 then error('Rebel objective floors missed:\n  '..table.concat(failures, '\n  '), 0) end
print('Imperial Assault Rebel objective tests passed')
