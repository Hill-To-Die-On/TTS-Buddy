-- Imperial Assault players: what each side may know. Pure Lua 5.2 with no Tabletop Simulator calls.
--
-- IAView.of(match, side) -> the view a player of that side gets (IAMatch builds it; the live table agent can build the
--   same from its own state). IAView.bare(s, side) is the same for a bare tactics state with no mission, for tests.
-- A view holds:
--   side, round, threat, threatLevel                       public
--   goals = {destroy=, protect=, roundLimit=, woundAll=}  what each side is playing for, read from the mission's endings
--                                                        (public: both sides know how the mission is won)
--   objects = {[id]={kind=, health=}}                    the objects the Rebels may attack, public
--   locked = {[doorId]=true}                             doors the mission locks to this side
--   legal                                                the legal choices now, with the mission's locks applied
--   hidden (Imperial only)                               reserved groups not yet deployed and events not yet revealed:
--                                                        the games master's secrets, never in a Rebel view
--   secret (Rebel only)                                  what the Rebel players keep to themselves (their plans)
-- Players read the board (figures, doors, line of sight) from the tactics state, which is all public, and everything
-- else only from the view.
IAView = IAView or {}
local V = IAView

local function goalsFor(match, side)
  local g = {}
  local m = match and match.mission
  if not m then g.woundAll = true; return g end
  local function walk(c, fn)
    if c.any then for _,x in ipairs(c.any) do walk(x, fn) end else fn(c) end
  end
  local targets = {}
  for _,e in ipairs(m.endings) do
    walk(e.when, function(c)
      if e.winner=='rebel' and c.on=='destroyed' then
        for _,o in ipairs(m.map.objects or {}) do
          if (c.all and o.kind==c.all) or (c.object and o.id==c.object) then targets[#targets+1] = o.id end
        end
      end
      if e.winner=='imperial' and c.on=='endOfRound' and c.round then g.roundLimit = c.round end
      if e.winner=='imperial' and c.on=='heroesWounded' then g.woundAll = true end
    end)
  end
  local alive = {}
  for _,id in ipairs(targets) do
    local f = IATactics.thing(match.s, id)
    if not f or f.alive then alive[#alive+1] = id end
  end
  if side=='rebel' then g.destroy = alive else g.protect = alive end
  return g
end

function V.of(match, side)
  local s = match.s
  local v = {side=side, round=s.round, threat=s.threat, threatLevel=s.threatLevel, goals=goalsFor(match, side), objects={},
    locked={}}
  for _,id in ipairs(s.objectOrder or {}) do
    local o = s.objects[id]
    if o.alive then v.objects[id] = {kind=o.kind, health=o.unit.health, damage=o.damage} end
  end
  v.points = {}
  for _,p in ipairs(match.mission.map.points or {}) do
    if p.kind=='deployment' and match.activePoints[p.id] then v.points[#v.points+1] = p.id end
  end
  if side=='imperial' then
    for id in pairs(match.lockedToImperial or {}) do v.locked[id] = true end
    local reserved = {}
    for i,g in ipairs(match.reserve or {}) do reserved[i] = g end
    local events = {}
    for _,e in ipairs(match.mission.events) do
      if not match.tracker.fired[e.id] then events[#events+1] = {id=e.id, text=e.text} end
    end
    v.hidden = {reserved=reserved, events=events, hand=match.hand and match.hand() or {}}
  else
    v.secret = match.secret.rebel
  end
  v.legal = match.legalFor and match.legalFor(side) or nil
  return v
end

function V.bare(s, side)
  local v = {side=side, round=s.round, threat=s.threat, threatLevel=s.threatLevel, goals=goalsFor(nil, side), objects={}, locked={}}
  if side=='imperial' then v.hidden = {reserved={}, events={}} else v.secret = {} end
  return v
end
