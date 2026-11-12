-- Imperial Assault campaigns: checking a campaign's structure and following its story. Pure Lua, Lua 5.2 compatible.
--
-- A campaign (see core-campaign.lua) has stages (the campaign log, in order), missions keyed by id, and for each
-- story mission next = {rebel=, imperial=} naming the mission that follows each side's win. An outcome may instead
-- be a list of {mission=, when=fact} tried in order, the last one without when; and forced = {rebel=, imperial=}
-- names a forced mission played straight after.
--
-- IACampaign.validate(c)              -> nil, or what is wrong
-- IACampaign.next(c, id, winner, facts) -> the next story mission (or nil after a finale), and any forced mission
-- IACampaign.storyPaths(c)            -> every path through the story, from the introduction to a finale
IACampaign = IACampaign or {}
local C = IACampaign

local function outcomes(next)
  local out = {}
  for _,side in ipairs({'rebel', 'imperial'}) do
    local o = next[side]
    if type(o)=='string' then out[#out+1] = o
    elseif type(o)=='table' then for _,alt in ipairs(o) do out[#out+1] = alt.mission end end
  end
  return out
end

function C.validate(c)
  if type(c.missions)~='table' or type(c.stages)~='table' then return 'needs missions and stages' end
  local pages = {}
  for id,m in pairs(c.missions) do
    if not m.name or not m.kind or not m.page then return id..': needs a name, a kind and a page' end
    local p = type(m.page)=='table' and m.page or {m.page}
    for _,n in ipairs(p) do
      if pages[n] then return id..' and '..pages[n]..' are both on page '..n end
      pages[n] = id
    end
    if m.kind=='story' or m.kind=='introduction' then
      if type(m.next)~='table' then return id..': a story mission needs next' end
      for _,to in ipairs(outcomes(m.next)) do
        local t = c.missions[to]
        if not t then return id..': leads to '..tostring(to)..', which is not a mission' end
        if t.kind~='story' and t.kind~='finale' then return id..': leads to '..to..', which is not a story mission or finale' end
      end
      for _,f in pairs(m.forced or {}) do
        if not (c.missions[f] and c.missions[f].kind=='forced') then return id..': forces '..tostring(f)..', which is not a forced mission' end
      end
    end
  end
  for i,s in ipairs(c.stages) do
    if not s.kind or not s.threatLevel then return 'stage '..i..': needs a kind and a threat level' end
    if s.mission and not c.missions[s.mission] then return 'stage '..i..': no mission '..s.mission end
  end
  return nil
end

function C.next(c, id, winner, facts)
  local m = c.missions[id]
  if not m or not m.next then return nil end
  local o = m.next[winner]
  local to = o
  if type(o)=='table' then
    for _,alt in ipairs(o) do
      if not alt.when or (facts and facts[alt.when]) then to = alt.mission break end
    end
  end
  return to, m.forced and m.forced[winner] or nil
end

function C.storyPaths(c)
  local start = nil
  for id,m in pairs(c.missions) do if m.kind=='introduction' then start = id end end
  local paths = {}
  local function walk(id, path)
    path[#path+1] = id
    local m = c.missions[id]
    if m.kind=='finale' then
      local copy = {} for i,v in ipairs(path) do copy[i] = v end
      paths[#paths+1] = copy
    else
      local seen = {}
      for _,to in ipairs(outcomes(m.next)) do if not seen[to] then seen[to] = true; walk(to, path) end end
    end
    path[#path] = nil
  end
  walk(start, {})
  return paths
end
