-- Buddy's shared opponent model (docs/strategy.md, section 5), phase S6: what one seat may read about the other side,
-- for any game. Pure Lua 5.2 with no Tabletop Simulator calls, no game's files and no random numbers.
--
-- Two parts, both built only from what the seat may see:
--   reads       the current position, computed by the game from the public part of the seat's view each time the
--               model is updated, with a short history of public snapshots (who went where);
--   tendencies  how this play group plays, learned across games on the Node side (src/tendencies.js) from public
--               facts only, and handed in as a digest for this seat's side alone.
-- Both reach the evaluation only as bounded adjustments: a tendency moves an estimate by at most its bound (and never
-- by more than MAX_BOUND), so a wrong read can't wreck a plan. A tendency seen fewer than minSeen times moves nothing.
--
-- A game half (one per game, IAReads for Imperial Assault) is a table of calls, each given the model:
--   id                         the game's id, as the tendencies digest names it ('imperial-assault')
--   tendencies                 the tendency names the game knows
--   public(view)               -> the public part of a view, as a fresh copy, or nil and why when the view can't be read
--                                 as public (it holds another seat's secrets)
--   snapshot(model, public)    -> a small plain snapshot of the public position, kept in model.history
--   read(model, public)        -> the reads (plain data). model.history holds the earlier snapshots, oldest first.
--   facts(model, before, now, public) -> public facts {kind=, side=, round=, ...} for the tendencies, from the last
--                                 snapshot and this one (before is nil the first time)
--
-- The calls.
--   StrategyOpponent.settings(t) -> the weights merged over DEFAULTS and checked; nil and why for an unknown name or a
--                                 value out of range.
--   StrategyOpponent.new(game, side, settings) -> a model for a seat of that side: {side=, game=, set=, history={},
--                                 reads=nil, facts={}, tendencies={}}. Each model is its own: nothing is shared.
--   StrategyOpponent.update(model, view) -> the reads, after keeping the public part of the view; nil and why when the
--                                 game refuses the view (nothing is kept then).
--   StrategyOpponent.reads(model) -> a copy of the current reads.
--   StrategyOpponent.facts(model, take) -> copies of the public facts gathered so far; take=true also empties them.
--   StrategyOpponent.tendencies(model, digest) -> true, or false and why: takes the tendencies digest for this seat's
--                                 side only ({schema=1, game=, side=, tendencies={name={lean=, seen=, bound=}}}).
--   StrategyOpponent.lean(model, name) -> the lean in use (-1 to 1; 0 for an unknown or drafted tendency).
--   StrategyOpponent.adjust(model, name, estimate) -> the estimate moved by that tendency, by at most its bound.
--   StrategyOpponent.move(estimate, lean, bound) -> the pure rule: estimate * (1 + lean * bound), lean held to -1..1
--                                 and bound to 0..MAX_BOUND, so it moves by at most bound times the estimate's size.
--   StrategyOpponent.weight(model, id) -> the reads' weight (0 to 1) that the other side is going for objective id.
--   StrategyOpponent.bias(model, id) -> 1 + bound * weight: a factor from 1 to 1 + bound for the reading side's own
--                                 objective that counters id (the Empire guarding what the Rebels go for).
StrategyOpponent = StrategyOpponent or {}
local O = StrategyOpponent

O.MAX_BOUND = 0.5 -- no tendency, whatever it has seen, moves an estimate by more than half
O.DEFAULTS = {
  bound = 0.2,   -- the most a tendency or a read may move an estimate, as a share of it
  minSeen = 5,   -- observations a tendency needs before it is used (drafted until then)
  keep = 8,      -- public snapshots kept in the history
  facts = 400,   -- public facts kept for the tendencies until the Node side takes them
}
local WHOLE = {minSeen=true, keep=true, facts=true}

function O.settings(t)
  local out = {}
  for k,v in pairs(O.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if O.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.bound>O.MAX_BOUND then return nil, 'bound must be at most '..O.MAX_BOUND end
  if out.keep<1 then return nil, 'keep must be at least 1' end
  return out
end

local function copy(v)
  if type(v)~='table' then return v end
  local out = {}
  for k,x in pairs(v) do out[k] = copy(x) end
  return out
end
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end

function O.move(estimate, lean, bound)
  if not finite(estimate) then return estimate end
  local l = type(lean)=='number' and lean==lean and lean or 0
  if l>1 then l = 1 elseif l<-1 then l = -1 end
  local b = type(bound)=='number' and bound==bound and bound or 0
  if b<0 then b = 0 elseif b>O.MAX_BOUND then b = O.MAX_BOUND end
  return estimate*(1+l*b)
end

function O.new(game, side, settings)
  assert(type(game)=='table', 'a game half')
  assert(side~=nil, 'a side')
  local set = settings and assert(O.settings(settings)) or assert(O.settings())
  return {side=side, game=game, set=set, history={}, reads=nil, facts={}, tendencies={}}
end

local function call(model, name, ...)
  local f = model.game[name]
  if type(f)=='function' then return f(...) end
  return nil
end

function O.update(model, view)
  local pub, why = call(model, 'public', view)
  if type(pub)~='table' then return nil, why or 'no public view' end
  local snap = call(model, 'snapshot', model, pub) or {}
  local before = model.history[#model.history]
  model.reads = call(model, 'read', model, pub) or {}
  for _,f in ipairs(call(model, 'facts', model, before, snap, pub) or {}) do
    if type(f)=='table' then
      model.facts[#model.facts+1] = f
      if #model.facts>model.set.facts then table.remove(model.facts, 1) end
    end
  end
  model.history[#model.history+1] = snap
  while #model.history>model.set.keep do table.remove(model.history, 1) end
  return model.reads
end

function O.reads(model) return copy(model and model.reads) end

function O.facts(model, take)
  local out = copy(model.facts)
  if take then model.facts = {} end
  return out
end

local function knows(game, name)
  for _,n in ipairs(game.tendencies or {}) do if n==name then return true end end
  return false
end

function O.tendencies(model, digest)
  if type(digest)~='table' or digest.schema~=1 then return false, 'not a tendencies digest' end
  if digest.side~=model.side then return false, 'tendencies for the '..tostring(digest.side)..' side, not this seat\'s side' end
  if digest.game~=model.game.id then return false, 'tendencies for another game' end
  if type(digest.tendencies)~='table' then return false, 'no tendencies' end
  local out = {}
  for name,t in pairs(digest.tendencies) do
    if not knows(model.game, name) then return false, 'an unknown tendency '..tostring(name) end
    if type(t)~='table' or not finite(t.lean) or not finite(t.seen) or not finite(t.bound) or t.seen<0 or t.bound<0 then
      return false, 'the tendency '..tostring(name)..' is not plain numbers'
    end
    out[name] = {lean=math.max(-1, math.min(1, t.lean)), seen=t.seen, bound=t.bound}
  end
  model.tendencies = out
  return true
end

local function inUse(model, name)
  local t = model.tendencies and model.tendencies[name]
  if not t or t.seen<model.set.minSeen then return nil end
  return t
end

function O.lean(model, name)
  local t = inUse(model, name)
  return t and t.lean or 0
end

function O.adjust(model, name, estimate)
  local t = inUse(model, name)
  if not t then return estimate end
  return O.move(estimate, t.lean, math.min(t.bound, model.set.bound))
end

function O.weight(model, id)
  local r = model and model.reads
  for _,g in ipairs(r and r.goingFor or {}) do if g.objective==id then return g.weight or 0 end end
  return 0
end

function O.bias(model, id)
  local w = O.weight(model, id)
  if w<0 then w = 0 elseif w>1 then w = 1 end
  return 1+model.set.bound*w
end
