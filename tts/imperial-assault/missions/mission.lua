-- Imperial Assault missions: the checker and event tracker for Buddy's mission format (missions/FORMAT.md). Pure Lua
-- with no Tabletop Simulator calls, Lua 5.2 compatible.
--
-- IAMission.validate(m, units) -> nil, or a message saying what is wrong. units (optional) is IATactics.UNITS.
-- IAMission.rule(m, id)        -> the mission rule with that id.
-- IAMission.new(m)             -> a tracker for one play of the mission.
-- IAMission.notify(ms, fact)   -> {events={{id=, effects=}...}, ending={id=, winner=, effects=} or nil}
--   Facts are what happened at the table, each with the round it happened in:
--     {on='doorOpened', door=id, round=n}   {on='destroyed', object=id, round=n}
--     {on='endOfRound', round=n}            {on='heroesWounded', round=n}   (every hero is wounded)
--   An event fires once, the first time its condition holds; the first ending whose condition holds ends the mission.
--   The tracker only says what the mission does; the caller (Buddy as games master) carries the effects out.
IAMission = IAMission or {}
local M = IAMission

local EFFECTS = {deploy=true, setHealth=true, closeDoor=true, attackable=true, activatePoint=true, choose=true,
  missionCard=true, credits=true, influence=true, xp=true}
local CONDITIONS = {doorOpened=true, destroyed=true, endOfRound=true, heroesWounded=true}
local SIDES = {rebel=true, imperial=true}
local DASH = '\226\128\148'

local function each(list, fn) for i,v in ipairs(list or {}) do local why = fn(v, i); if why then return why end end end

local function checkCondition(c, where)
  if type(c)~='table' then return where..': no condition' end
  if c.any then return each(c.any, function(x, i) return checkCondition(x, where..' any '..i) end) end
  if not CONDITIONS[c.on] then return where..': unknown condition '..tostring(c.on) end
  if c.sameRoundAs then return checkCondition(c.sameRoundAs, where..' same round as') end
end

local function checkEffects(m, list, where, deployed)
  return each(list, function(e, i)
    local at = where..' effect '..i
    if not EFFECTS[e.kind] then return at..': unknown effect '..tostring(e.kind) end
    if e.kind=='deploy' then
      local reserved = 0
      for _,g in ipairs(m.setup.reserved or {}) do if g==e.group then reserved = reserved+1 end end
      deployed[e.group] = (deployed[e.group] or 0)+1
      if deployed[e.group]>reserved then return at..': '..tostring(e.group)..' is not a reserved group left to deploy' end
      if type(e.to)~='table' or not (e.to.point or e.to.area) then return at..': deploy where?' end
    end
    if e.kind=='choose' then
      if not SIDES[e.by] then return at..': who chooses?' end
      if #(e.options or {})<2 then return at..': a choice needs two options' end
      return each(e.options, function(o, j)
        if not o.id or not o.text then return at..' option '..j..': needs an id and a text' end
        return checkEffects(m, o.effects, at..' option '..o.id, deployed)
      end)
    end
  end)
end

local function checkText(v, where)
  if type(v)=='string' then if v:find(DASH, 1, true) then return where..': em dash in text' end
  elseif type(v)=='table' then for k,x in pairs(v) do local why = checkText(x, where..'.'..tostring(k)); if why then return why end end end
end

function M.validate(m, units)
  if type(m)~='table' then return 'not a mission' end
  for _,k in ipairs({'id', 'name', 'trust', 'source', 'setup', 'map', 'rules', 'events', 'endings', 'story'}) do
    if m[k]==nil then return 'missing '..k end
  end
  local s = m.setup
  for _,k in ipairs({'threat', 'round', 'threatLevel', 'initial', 'reserved', 'open', 'heroes'}) do
    if s[k]==nil then return 'setup is missing '..k end
  end
  if units then
    for _,part in ipairs({'initial', 'reserved'}) do
      local why = each(s[part], function(g) if not units[g] then return part..' group '..tostring(g)..' is not a known unit' end end)
      if why then return why end
    end
  end
  local seen = {}
  local why = each(m.rules, function(r, i)
    if not r.id or not r.text then return 'rule '..i..': needs an id and a text' end
    if seen[r.id] then return 'two rules called '..r.id end
    seen[r.id] = true
  end)
  if why then return why end
  local deployed = {}
  why = each(m.events, function(e, i)
    local at = 'event '..tostring(e.id or i)
    if not e.id or not e.text then return at..': needs an id and a text' end
    if seen[e.id] then return 'two entries called '..e.id end
    seen[e.id] = true
    return checkCondition(e.when, at) or checkEffects(m, e.effects, at, deployed)
  end)
  if why then return why end
  local winners = {}
  why = each(m.endings, function(e, i)
    local at = 'ending '..tostring(e.id or i)
    if not e.id or not SIDES[e.winner] then return at..': needs an id and a winner' end
    winners[e.winner] = true
    return checkCondition(e.when, at) or checkEffects(m, e.effects, at, deployed)
  end)
  if why then return why end
  if not (winners.rebel and winners.imperial) then return 'needs an ending for each side' end
  why = checkEffects(m, m.rewards, 'rewards', deployed)
  if why then return why end
  return checkText(m, m.id)
end

function M.rule(m, id) for _,r in ipairs(m.rules) do if r.id==id then return r end end end

function M.new(m)
  return {mission=m, history={}, fired={}, over=false}
end

-- Does condition c hold, given the fact just reported and everything before it?
local function holds(ms, c, fact)
  if c.any then for _,x in ipairs(c.any) do if holds(ms, x, fact) then return true end end return false end
  if fact.on~=c.on then return false end
  if c.on=='doorOpened' then return c.door==nil or c.door==fact.door end
  if c.on=='endOfRound' then
    if c.round and c.round~=fact.round then return false end
    if c.sameRoundAs then
      for _,h in ipairs(ms.history) do
        if h.round==fact.round and h~=fact and holds(ms, c.sameRoundAs, h) then return true end
      end
      return false
    end
    return true
  end
  if c.on=='destroyed' then
    if c.object then return c.object==fact.object end
    if c.all then
      local gone = {}
      for _,h in ipairs(ms.history) do if h.on=='destroyed' then gone[h.object] = true end end
      for _,o in ipairs(ms.mission.map.objects) do if o.kind==c.all and not gone[o.id] then return false end end
      return true
    end
    return true
  end
  return true -- heroesWounded
end

function M.notify(ms, fact)
  local out = {events={}}
  if ms.over then return out end
  ms.history[#ms.history+1] = fact
  for _,e in ipairs(ms.mission.events) do
    if not ms.fired[e.id] and holds(ms, e.when, fact) then
      ms.fired[e.id] = fact.round or true
      out.events[#out.events+1] = {id=e.id, text=e.text, effects=e.effects}
    end
  end
  for _,e in ipairs(ms.mission.endings) do
    if holds(ms, e.when, fact) then
      ms.over = true
      out.ending = {id=e.id, winner=e.winner, text=e.text, effects=e.effects}
      break
    end
  end
  return out
end
