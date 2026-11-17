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
  -- The Empire's own objectives to destroy (Breaking Point's supply caches): objects on the table its endings name.
  if side=='imperial' and match.s then
    local mine = {}
    for _,e in ipairs(m.endings) do
      if e.winner=='imperial' and e.when then
        walk(e.when, function(c)
          if c.on=='destroyed' then
            local kind = c.all or (c.match and c.match.kind)
            local object = c.object or (c.match and c.match.object)
            for _,oid in ipairs(match.s.objectOrder or {}) do
              local o = match.s.objects[oid]
              if o and o.alive and ((kind and o.kind==kind) or (object and oid==object)) then mine[#mine+1] = oid end
            end
          end
        end)
      end
    end
    g.destroy = mine
    -- and what its endings want an Imperial figure to interact with (The Source's captured officer)
    g.interact = {}
    for _,e in ipairs(m.endings) do
      if e.winner=='imperial' and e.when then
        walk(e.when, function(c)
          local mt = c.match or {}
          if c.on=='interacted' and (mt.side==nil or mt.side=='imperial') and (mt.target or mt.kind) then g.interact[mt.target or mt.kind] = true end
        end)
      end
    end
  end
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

-- The Rebel view, as a copy of its own ---------------------------------------------------------------------------
-- IAView.rebel(state, tracker, opts) -> rv: everything a Rebel player may know, copied, so the Rebel Buddy is never
-- handed the live tactics state or the mission tracker and has no way to reach what the Empire keeps secret.
--   rv.state     a copy of the tactics state: the board, figures, doors, objects, the activation under way and the
--                pending step, the mission's door locks and attack bonuses. Only these fields are copied (by name),
--                the log is left empty, and only the map and the unit cards (public and unchanging) are shared.
--   rv.legal     the legal choices (opts.legal, copied, or IATactics.legal of the copy)
--   rv.endings   each ending's id, winner, words and condition: how each side wins is public
--   rv.goals     what the Rebels are to destroy, read from those endings and the objects on the board
--   rv.revealed  the events revealed so far, {id=, text=} (opts.revealed, else tracker.revealed)
--   rv.mission   its id and name
--   rv.own, rv.partners, rv.declined, rv.mustAct, rv.script, rv.secret   from opts (the Rebels' own)
-- From the tracker it reads only the mission's id, name, endings and standing rules (the public briefing), which rules
-- apply now, and tracker.revealed: never its events (revealed or not), setup, reserves or history. Nothing of the match is read at all: the reserves, the hand, the Imperial settings
-- and the Imperial secrets are not passed in.
local STATE_FIELDS = {'map', 'round', 'mode', 'initiative', 'turn', 'phase', 'threat', 'threatLevel', 'stalled',
  'figures', 'order', 'groups', 'groupOrder', 'doors', 'tokens', 'tokenOrder', 'objects', 'objectOrder', 'allow',
  'active', 'pending', 'queue', 'bonuses', 'uses', 'testTokens', 'tests', 'incapacitation', 'actsAfter', 'doorNoBlock'}
local function deep(v, k)
  if type(v)~='table' or k=='map' or k=='unit' then return v end
  local out = {}
  for kk,x in pairs(v) do out[kk] = deep(x, kk) end
  return out
end
V.deepCopy = deep

function V.redactState(s)
  local c = {log={}, redacted=true}
  for _,k in ipairs(STATE_FIELDS) do c[k] = deep(s[k], k) end
  -- An object's card is its own and can change in play (tougher terminals), so it is copied, not shared.
  for id,o in pairs(c.objects or {}) do
    local u = {}
    for k,v in pairs(o.unit or {}) do u[k] = deep(v) end
    o.unit = u
  end
  return c
end

local function copyChoice(o)
  local c = {}
  for k,v in pairs(o) do c[k] = type(v)=='table' and deep(v) or v end
  return c
end

-- What the Rebels must destroy: the objects a Rebel ending needs destroyed, from the endings and the board.
local function rebelTargets(endings, s)
  local out = {}
  local function walk(c, fn) if c.any then for _,x in ipairs(c.any) do walk(x, fn) end else fn(c) end end
  for _,e in ipairs(endings) do
    if e.winner=='rebel' and e.when then
      walk(e.when, function(c)
        if c.on=='destroyed' then
          for _,id in ipairs(s.objectOrder or {}) do
            local o = s.objects[id]
            if o.alive and ((c.all and o.kind==c.all) or (c.object and o.id==c.object)) then out[#out+1] = id end
          end
        end
      end)
    end
  end
  return out
end

function V.rebel(s, tracker, opts)
  opts = opts or {}
  local rs = V.redactState(s)
  local rv = {redacted=true, side='rebel', state=rs, round=rs.round, threat=rs.threat, threatLevel=rs.threatLevel,
    endings={}, revealed={}, objects={}, goals={}}
  local mission = tracker and tracker.mission
  if mission then
    rv.mission = {id=mission.id, name=mission.name}
    for i,e in ipairs(mission.endings or {}) do rv.endings[i] = {id=e.id, winner=e.winner, text=e.text, when=deep(e.when)} end
    -- The mission's standing rules are its public briefing (what may be interacted with, carried, escaped by,
    -- controlled), and which apply now is on the table for all to see.
    rv.rules = {}
    for i,r in ipairs(mission.rules or {}) do rv.rules[i] = deep(r) end
    rv.ruleOn = deep(tracker.rules or {})
  end
  rv.goals.destroy = rebelTargets(rv.endings, rs)
  for _,e in ipairs(rv.endings) do
    local function walk(c) if c.any then for _,x in ipairs(c.any) do walk(x) end
      elseif e.winner=='imperial' and c.on=='endOfRound' and c.round then rv.goals.roundLimit = c.round
      elseif e.winner=='imperial' and c.on=='heroesWounded' then rv.goals.woundAll = true end end
    if e.when then walk(e.when) end
  end
  if not mission then rv.goals.woundAll = true end
  for i,e in ipairs(opts.revealed or (tracker and tracker.revealed) or {}) do rv.revealed[i] = {id=e.id, text=e.text} end
  for _,id in ipairs(rs.objectOrder or {}) do
    local o = rs.objects[id]
    if o.alive then rv.objects[id] = {kind=o.kind, health=o.unit.health, damage=o.damage} end
  end
  if opts.legal then
    rv.legal = {}
    for i,o in ipairs(opts.legal) do rv.legal[i] = copyChoice(o) end
  else
    rv.legal = IATactics.legal(rs)
  end
  rv.own = opts.own and deep(opts.own) or nil
  rv.partners = opts.partners and deep(opts.partners) or nil
  rv.declined = deep(opts.declined or {})
  rv.mustAct, rv.script = opts.mustAct, opts.script
  rv.done = deep(opts.done or {}) -- targets already used to effect at the table (public)
  rv.doneBy = deep(opts.doneBy or {}) -- 'figure|target': interactions each figure has made (public)
  rv.hints = opts.hints and deep(opts.hints) or nil -- tests only: objectives from the mission's hidden events (IAMatch hints=true)
  rv.secret = opts.secret
  return rv
end

-- The stage between missions, for a Rebel player -------------------------------------------------------------------
-- IAView.stage(campaign, cards, record, opts) -> sv = {redacted=true, record=, choices=, own=, declined=}
--   record: the campaign layer's Rebel view (IACampaign.rebelView), copied again keeping only the Rebels' side: the
--   stage, the heroes (their XP, items, class cards and rewards), the shared credits, the allies, the mission under way
--   and the missions played. No Imperial part, no side deck, no random state.
--   choices: opts.choices, or the campaign layer's legal Rebel choices now (IACampaign.choices), copied.
local RECORD_FIELDS = {'schema', 'campaign', 'stage', 'part', 'step', 'heroes', 'credits', 'allies', 'current', 'story',
  'played', 'activeSide', 'winner'}
function V.stage(c, cards, r, opts)
  opts = opts or {}
  local public = IACampaign.rebelView(r)
  local rec = {}
  for _,k in ipairs(RECORD_FIELDS) do rec[k] = deep(public[k]) end
  if public.upgrade and public.upgrade.side=='rebel' then rec.upgrade = deep(public.upgrade) end
  local choices = opts.choices or IACampaign.choices(c, cards, r)
  local out = {}
  for i,ch in ipairs(choices or {}) do out[i] = deep(ch) end
  return {redacted=true, record=rec, choices=out, own=deep(opts.own or {}), declined=deep(opts.declined or {})}
end
