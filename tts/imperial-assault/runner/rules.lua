-- Imperial Assault mission runner: the standing rule kinds of missions/FORMAT.md, carried out on the tactics state.
-- Each kind has apply(r, rule) and remove(r, rule) (a rule an event switches on or off), and may have keep(r, rule,
-- choice, side) (false forbids a tactics choice), choices(r, rule, side) (mission actions it adds) and hooks run at
-- moments of play: activationStarted(f), activationEnded(f), roundStart(round), endOfRound(round), moved(f),
-- attacked(entry), afterChoice(choice), idle(), deployed(group). Load after runner/runner.lua.
--
-- Where the tactics lack a primitive, the runner emulates it behind a hook that switches to the tactics primitive once
-- it exists (IATactics.incapacitate, IATactics.actsAfter, IATactics.openWithTest, IATactics.doorNoBlock,
-- IATactics.setTerrain); runner/README.md lists them.
local R = IARunner
local T = IATactics
local RULES = R.RULES
local xy, listHas = R.xy, R.listHas
local function key(x, y) return x..','..y end

-- Which figures a rule's by, who or figure names: 'any', a side, 'hero', 'heroes', 'healthy hero', a figure id, a
-- mission figure id, a group id, a unit id, or a list of those.
local function matches(r, f, by)
  if by==nil or by=='any' then return true end
  if type(by)=='table' then for _,b in ipairs(by) do if matches(r, f, b) then return true end end return false end
  if by=='rebel' or by=='imperial' then return f.side==by end
  if by=='hero' or by=='heroes' then return T.isHero(f) end
  if by=='healthy hero' then return T.isHero(f) and not f.wounded end
  return f.id==by or f.group==by or r.named[f.id]==by or R.unitOf(f)==by
end
R.matches = matches
function R.figuresNamed(r, by)
  local out = {}
  for _,id in ipairs(r.s.order) do local f = r.s.figures[id]; if f.alive and matches(r, f, by) then out[#out+1] = id end end
  return out
end
local function carrying(f, what)
  if not what then return true end
  for tid in pairs(f.carrying or {}) do if listHas(what, tid) then return true end end
  return false
end
R.carrying = carrying

-- Does a token match a rule's target: an id, a kind, a colour, a list, or words naming its colour, kind and side ('red
-- open passageway': a red passage turned to its Rebel side)?
local function tokenMatches(r, target, tid)
  local t = r.s.tokens[tid]
  local hidden = r.hidden[tid]
  local kind = (t and t.kind) or (hidden and hidden.kind)
  local colour = t and t.colour
  local mt = r.tracker.tokens[tid]
  if listHas(target, tid) or (kind and listHas(target, kind)) or (hidden and hidden.kind and listHas(target, hidden.kind)) or (colour and listHas(target, colour)) then return true end
  if type(target)=='string' and target:find(' ') then
    local words = {}
    for w in target:gmatch('%a+') do words[w] = true end
    local okColour = colour==nil or words[colour] or not (words.red or words.blue or words.green or words.yellow)
    local okKind = false
    for w in pairs(words) do if kind and (kind:sub(1, #w)==w or w:sub(1, #kind)==kind) then okKind = true end end
    local side = mt and mt.side
    local okSide = true
    if words.open then okSide = side=='rebel' end
    if words.closed then okSide = side=='imperial' end
    return okColour and okKind and okSide
  end
  return false
end
R.tokenMatches = tokenMatches

-- The attribute a figure rolls best of those a test allows: the most surges expected from its dice.
local function bestAttribute(f, list)
  local best, bestV = nil, -1
  for _,a in ipairs(list or {}) do
    local v = 0
    for _,c in ipairs((f.unit.attributes or {})[a] or {}) do
      local faces = T.DICE[c] and T.DICE[c].faces or {}
      for _,face in ipairs(faces) do v = v+(face.surge or 0)/#faces end
    end
    if v>bestV then best, bestV = a, v end
  end
  return best or (list and list[1])
end
R.bestAttribute = bestAttribute

-- A figure takes an attribute test (Attribute Tests): the test a rule names (by the target's colour where it says so),
-- with the attribute it rolls best. modifier, if given, is added to the successes while a hostile figure is within 2
-- spaces of the tester (Incoming). Returns passed, successes, attribute.
function R.takeTest(r, f, test, subject)
  local t = test
  if test.byColour then
    local tok = subject and r.s.tokens[subject]
    local colour = (tok and tok.colour) or (r.hidden[subject or ''] and r.hidden[subject].colour)
    t = test.byColour[colour or ''] or select(2, next(test.byColour))
  end
  local attribute = bestAttribute(f, t.attributes)
  local need = t.successes or 1
  if t.modifier then
    for _,id in ipairs(r.s.order) do
      local o = r.s.figures[id]
      if o.alive and o.side~=f.side and not o.object then
        local ok, d = pcall(T.distance, r.s, f.id, id)
        if ok and d and d<=2 then need = need-t.modifier break end
      end
    end
  end
  if not (f.unit.attributes and f.unit.attributes[attribute]) and T.isHero(f) then return false, 0, attribute end
  local ok, passed, got = pcall(T.test, r.s, f.id, attribute, need, r.random, subject)
  if not ok then return false, 0, attribute end
  return passed, got, attribute
end

-- Doors ---------------------------------------------------------------------------------------------------------------
local function doorsNamed(r, doors)
  local out = {}
  if doors=='all' or doors==nil then
    for _,obj in ipairs(r.mission.map.objects or {}) do if obj.kind=='door' and r.s.map.doors[obj.id] then out[#out+1] = obj.id end end
  elseif type(doors)=='table' then for _,id in ipairs(doors) do out[#out+1] = id end
  else out[1] = doors end
  return out
end
R.doorsNamed = doorsNamed
function R.lockDoor(r, id, to, except)
  local s = r.s
  if not s.doors[id] then return end
  if type(except)=='string' then s.allow[id] = {figures={[except]=true}}
  elseif type(except)=='table' and except.carrier then s.allow[id] = {carrier=except.carrier}
  elseif to=='rebel' or to=='imperial' then
    s.allow[id] = (type(s.allow[id])=='table' and not s.allow[id].figures and not s.allow[id].carrier) and s.allow[id] or {}
    s.allow[id][to] = false
  else s.allow[id] = false end
  if to=='imperial' or to=='all' or to==nil then r.lockedToImperial[id] = true end
  if to=='rebel' or to=='all' or to==nil then r.lockedToRebel[id] = true end
end
function R.unlockDoor(r, id)
  r.s.allow[id] = nil; r.lockedToImperial[id] = nil; r.lockedToRebel[id] = nil
end
-- Is this door shut to the figure (by the tactics allow table)?
local function shutTo(r, f, id)
  local rule = r.s.allow[id]
  if type(rule)=='table' then
    if rule.figures or rule.carrier then
      return not ((rule.figures and rule.figures[f.id]==true) or (rule.carrier~=nil and f.carrying~=nil and f.carrying[rule.carrier]==true))
    end
    return rule[f.side]==false
  end
  return rule==false
end
local function besideDoor(r, f, id)
  local door = r.s.map.doors[id]
  if not door then return false end
  for _,sq in ipairs(T.squaresOf(f)) do if door.squares[key(sq[1], sq[2])] then return true end end
  return false
end
R.besideDoor = besideDoor
local function activeFigure(r)
  local a = r.s.active
  return a and a.figure and r.s.figures[a.figure] or nil
end
R.activeFigure = activeFigure

-- allow (on any rule): passed to the tactics state as it stands --------------------------------------------------------
RULES.allow = {
  apply = function(r, rule)
    local s = r.s
    for id,v in pairs(rule.allow) do
      if rule.side and rule.kind==nil then
        s.allow[id] = type(s.allow[id])=='table' and s.allow[id] or {}
        s.allow[id][rule.side] = v
        if v==false then if rule.side=='imperial' then r.lockedToImperial[id] = true else r.lockedToRebel[id] = true end end
      else
        if type(v)=='table' then local c = {} for k,x in pairs(v) do c[k] = x end s.allow[id] = c else s.allow[id] = v end
        if v==false then r.lockedToImperial[id] = true; r.lockedToRebel[id] = true
        elseif type(v)=='table' and not v.figures and not v.carrier then
          if v.imperial==false then r.lockedToImperial[id] = true end
          if v.rebel==false then r.lockedToRebel[id] = true end
        end
      end
    end
  end,
  remove = function(r, rule) for id in pairs(rule.allow) do R.unlockDoor(r, id) end end,
}

-- attackable: objects figures may attack (IATactics.addObject) ----------------------------------------------------------
local function objectTargets(r, target)
  local out, seen = {}, {}
  local function add(id, kind, at, door) if not seen[id] then seen[id] = true; out[#out+1] = {id=id, kind=kind, at=at, door=door} end end
  for _,obj in ipairs(r.mission.map.objects or {}) do
    if listHas(target, obj.id) or listHas(target, obj.kind) then add(obj.id, obj.kind, obj.at, obj.kind=='door' and obj.id or nil) end
  end
  for _,t in ipairs(r.mission.tokens or {}) do
    if listHas(target, t.id) or listHas(target, t.kind) then
      local st = r.s.tokens[t.id]
      add(t.id, t.kind, st and st.active and key(st.x, st.y) or t.at)
    end
  end
  for id in pairs(r.s.map.doors) do if listHas(target, id) then add(id, 'door', nil, id) end end
  return out
end
function R.addAttackable(r, obj, rule)
  local s = r.s
  if s.objects[obj.id] then return s.objects[obj.id] end
  local b = rule.blockNextTo or rule.blockNextToImperial
  local beside = nil
  if type(b)=='number' then beside = {side='imperial', amount=b}
  elseif type(b)=='table' then beside = {side=b.side or 'imperial', amount=b.amount or 1} end
  local spec = {id=obj.id, kind=obj.kind, health=R.amount(r, r.tracker.health[obj.id] or rule.health) or 1,
    defence=rule.defence or (rule.block and {} or {'black'}), block=rule.block, by=rule.by or 'rebel', blockBeside=beside,
    defencePer=rule.defencePer}
  if obj.door then
    if not s.map.doors[obj.door] or s.doors[obj.door].open or r.removedDoors[obj.door] then return nil end
    spec.door = obj.door; spec.kind = 'door'
  else
    local x, y = xy(obj.at)
    if not x or not s.map.squares[key(x, y)] then return nil end
    spec.at = {x, y}
  end
  local o = T.addObject(s, spec)
  r.objects[obj.id] = {kind=spec.kind, door=spec.door, rule=rule.id}
  return o
end
function R.removeObject(r, id)
  local s = r.s
  if not s.objects[id] then return end
  s.objects[id] = nil
  for i,x in ipairs(s.objectOrder) do if x==id then table.remove(s.objectOrder, i) break end end
  r.objects[id] = nil
end
RULES.attackable = {
  apply = function(r, rule)
    for _,obj in ipairs(objectTargets(r, rule.target)) do R.addAttackable(r, obj, rule) end
  end,
  remove = function(r, rule)
    for id,o in pairs(r.objects) do if o.rule==rule.id and r.s.objects[id] and r.s.objects[id].alive then R.removeObject(r, id) end end
  end,
  -- A door that opens takes its object with it; one that shuts again gets it back while the rule holds.
  doorOpened = function(r, rule, door)
    for id,o in pairs(r.objects) do if o.door==door and o.rule==rule.id and r.s.objects[id] and r.s.objects[id].alive then R.removeObject(r, id) end end
  end,
  doorClosed = function(r, rule, door)
    for _,obj in ipairs(objectTargets(r, rule.target)) do if obj.door==door then R.addAttackable(r, obj, rule) end end
  end,
}

-- locked: doors shut to a side, or to everyone, except a figure or a token's carrier --------------------------------------
RULES.locked = {
  apply = function(r, rule)
    for _,id in ipairs(doorsNamed(r, rule.doors)) do
      if not (r.s.doors[id] and r.s.doors[id].open) then R.lockDoor(r, id, rule.to, rule.except) end
    end
  end,
  remove = function(r, rule) for _,id in ipairs(doorsNamed(r, rule.doors)) do R.unlockDoor(r, id) end end,
}

-- interact: who may interact with what, the test it takes, and what it opens ----------------------------------------------
local function interactRules(r)
  local out = {}
  for _,rule in ipairs(r.mission.rules or {}) do if rule.kind=='interact' and r.ruleApplied[rule.id] then out[#out+1] = rule end end
  return out
end
local function ruleTargets(r, rule, target)
  if r.s.doors[target] then return listHas(rule.target, target) or listHas(rule.target, 'door') end
  return tokenMatches(r, rule.target, target)
end
-- May figure f interact with target under rule (by, carrying, unless, and not done already)?
local function permits(r, rule, f, target)
  if not matches(r, f, rule.by) then return false end
  if not carrying(f, rule.carrying) then return false end
  if rule.unless and IAMission.holds(r.tracker, rule.unless, {figure=f.id, target=target}) then return false end
  -- A terminal that opens a door may be used again (the door may shut again); a tested or one-off objective is done once
  -- spent; a plain interaction (each hero's own items) once for each figure.
  if rule.opens or rule.repeatable then return true end
  if rule.test or rule.reveal or rule.destroys or rule.unlocks or rule.takes then return not r.done[target] end
  if r.doneBy[f.id..'|'..target] then return false end
  return true
end
R.permits = permits
-- Could an Imperial figure be what by names?
function R.byImperial(r, by)
  if by=='imperial' or by=='any' then return true end
  if type(by)=='table' then for _,b in ipairs(by) do if R.byImperial(r, b) then return true end end return false end
  if type(by)~='string' then return false end
  local u = T.UNITS[by]
  if u then return u.side=='imperial' end
  local mf = R.missionFigure(r, by)
  if mf then return mf.side=='imperial' or (mf.unit and T.UNITS[mf.unit] and T.UNITS[mf.unit].side=='imperial' and mf.side~='rebel') end
  return false
end
-- A rule's test, as the tactics take it (IATactics.addTest): one test rule for each door or token it names, keyed
-- 'rule|target'. A face-down token's hidden colour picks a byColour test here, where the tactics can't see it. A test with a
-- modifier stays the runner's own (the plain interact, tested here).
local BASE_BY = {rebel=true, imperial=true, hero=true, heroes=true, any=true}
local function tacticsBy(r, by)
  if by==nil then return 'any' end
  if type(by)=='string' and BASE_BY[by] then return by end
  local ids = {}
  for _,b in ipairs(type(by)=='table' and by or {by}) do
    if b=='healthy hero' then b = 'hero' end
    if BASE_BY[b] then return b end
    for _,fid in ipairs(R.figuresNamed(r, b)) do ids[#ids+1] = fid end
  end
  return ids
end
local function testFor(r, rule, target)
  local t = rule.test
  if t.byColour then
    local tok = r.s.tokens[target]
    local colour = (tok and tok.colour) or (r.hidden[target] and r.hidden[target].colour)
    t = t.byColour[colour or '']
    if not t then return nil end
  end
  return t
end
local function nativeTests(rule) return T.addTest~=nil and rule.test~=nil and not rule.test.modifier end
function R.syncTests(r)
  if not T.addTest then return end
  local s = r.s
  for _,rule in ipairs(r.mission.rules or {}) do
    if rule.kind=='interact' and rule.test and nativeTests(rule) then
      local on = r.ruleApplied[rule.id]
      local targets = {}
      if on then
        for id in pairs(s.map.doors) do if not s.doors[id].open and listHas(rule.target, id) or (listHas(rule.target, 'door') and s.doors[id] and not s.doors[id].open) then targets[#targets+1] = id end end
        for tid,t in pairs(s.tokens) do
          if t.active and tokenMatches(r, rule.target, tid) and not r.everCarried[tid] and (rule.opens or not r.done[tid]) then targets[#targets+1] = tid end
        end
      end
      local want = {}
      for _,id in ipairs(targets) do
        local t = testFor(r, rule, id)
        if t then
          local k = rule.id..'|'..id
          want[k] = true
          local by = tacticsBy(r, rule.by)
          local sig = (type(by)=='table' and table.concat(by, ',') or by)..'|'..tostring(t.successes)
          if r.testsAdded[k]~=sig then
            local opens = rule.opens
            if type(opens)=='table' and opens[id] then opens = opens[id] elseif type(opens)=='table' and opens[1] then opens = opens[1] end
            T.addTest(s, {id=k, target=id, by=by, attributes=t.attributes, successes=t.successes, opens=opens})
            r.testsAdded[k] = sig
            r.testRule[k] = {rule=rule.id, target=id}
          end
        end
      end
      for k in pairs(r.testsAdded) do
        if r.testRule[k] and r.testRule[k].rule==rule.id and not want[k] then T.removeTest(s, k); r.testsAdded[k] = nil end
      end
    end
  end
end
RULES.interact = {
  apply = function(r, rule)
    -- Tokens an Imperial figure may use need the tactics' leave (s.allow): Imperial figures use no token by default.
    if R.byImperial(r, rule.by) then
      for tid,t in pairs(r.s.tokens) do
        if tokenMatches(r, rule.target, tid) and not r.s.doors[tid] then
          local a = r.s.allow[tid]
          if a==nil then r.s.allow[tid] = {imperial=true}
          elseif type(a)=='table' and not a.figures and not a.carrier and not a.test and a.imperial==nil then a.imperial = true end
        end
      end
    end
    R.syncTests(r)
  end,
  remove = function(r, rule) R.syncTests(r) end,
  -- The first interact rule on a target speaks for all of them: a figure may interact if any of them lets it. A target a
  -- rule tests is interacted with only through the test (the tactics' interact choices with option=attribute).
  keep = function(r, rule, c, side)
    if c.type~='interact' or c.mission then return nil end
    local f = activeFigure(r)
    if not f then return nil end
    local all = interactRules(r)
    local first = nil
    for _,x in ipairs(all) do if ruleTargets(r, x, c.target) then first = x break end end
    if first~=rule then return nil end
    if r.everCarried[c.target] and not c.option then return true end
    for _,x in ipairs(all) do
      if ruleTargets(r, x, c.target) and permits(r, x, f, c.target) then
        if c.option then return nativeTests(x) and true or nil end
        if x.test and (nativeTests(x) or r.s.doors[c.target]) then
          -- a plain interact where the rule wants a test: only the test will do (unless another rule allows it plainly)
        else return true end
      end
    end
    if c.option then return nil end
    return false
  end,
  -- Mission actions: a door the rule opens with a test where the tactics can't take it, and a figure the rule names as
  -- its target.
  choices = function(r, rule, side)
    local f = activeFigure(r)
    local a = r.s.active
    if not f or not a or a.actions<1 or r.s.pending or f.side~=side then return {} end
    local out = {}
    -- a door the rule lets this figure open with no test, though it is locked (Wanted's Office door, with the keycard)
    if not rule.test then
      for id,door in pairs(r.s.map.doors) do
        if not r.s.doors[id].open and not r.removedDoors[id] and listHas(rule.target, id) and permits(r, rule, f, id) and besideDoor(r, f, id)
          and shutTo(r, f, id) then
          out[#out+1] = {type='interact', target=id, mission='doorOpen', rule=rule.id, key='mission|doorOpen|'..id..'|'..rule.id}
        end
      end
    end
    if rule.test and not nativeTests(rule) then
      for id,door in pairs(r.s.map.doors) do
        if not r.s.doors[id].open and not r.removedDoors[id] and ruleTargets(r, rule, id) and permits(r, rule, f, id) and besideDoor(r, f, id) then
          out[#out+1] = {type='interact', target=id, mission='doorTest', rule=rule.id, key='mission|doorTest|'..id..'|'..rule.id}
        end
      end
    end
    for _,fid in ipairs(R.figuresNamed(r, rule.target)) do
      local o = r.s.figures[fid]
      if fid~=f.id and permits(r, rule, f, fid) and not o.incapacitated then
        local ok, adj = pcall(T.adjacent, r.s, f.id, fid)
        if ok and adj then out[#out+1] = {type='interact', target=fid, mission='figure', rule=rule.id, key='mission|figure|'..fid..'|'..rule.id} end
      end
    end
    table.sort(out, function(x, y) return x.key<y.key end)
    return out
  end,
}
-- A test the tactics took for an interact rule: the interaction it was, with its result.
local baseTest = R.DIGEST.test
R.DIGEST.test = function(r, e)
  baseTest(r, e)
  local tr = e.rule and r.testRule[e.rule]
  local f = r.s.figures[e.figure]
  if not tr or not f or r.over then return end
  local given = {attribute=e.attribute, passed=e.passed, successes=e.successes}
  if r.s.doors[tr.target] then
    if e.passed then R.unlockDoor(r, tr.target); r.doneBy[f.id..'|'..tr.target] = true end
    R.report(r, R.figureFact(r, f, {on='interacted', target=tr.target, kind='door', attribute=e.attribute,
      result=e.passed and 'pass' or 'fail', successes=e.successes, round=e.round}))
  else
    local t = r.s.tokens[tr.target]
    R.interacted(r, f, tr.target, t and t.kind, e.round, given)
  end
end

-- The mission actions (from IARunner.legal): one action of the active figure.
function R.missionAction(r, c)
  local s = r.s
  local a = s.active
  local f = activeFigure(r)
  if not f or not a or a.actions<1 then return false, 'no action left' end
  local rule = IAMission.rule(r.mission, c.rule)
  a.actions = a.actions-1
  a.did = a.did or {}
  a.did.interacted = true
  local round = s.round
  if c.mission=='doorOpen' then
    R.unlockDoor(r, c.target)
    if T.openDoor then T.openDoor(s, c.target, 'mission') else
      s.doors[c.target].open = true
      s.log[#s.log+1] = {event='doorOpened', door=c.target, figure=f.id, round=round}
    end
    r.pendingFacts[#r.pendingFacts+1] = R.figureFact(r, f, {on='interacted', target=c.target, kind='door', round=round})
  elseif c.mission=='doorTest' then
    local passed, got, attribute = R.takeTest(r, f, rule.test, c.target)
    if passed then
      s.doors[c.target].open = true
      R.unlockDoor(r, c.target)
      s.log[#s.log+1] = {event='doorOpened', door=c.target, figure=f.id, round=round, cause='test'}
    end
    r.pendingFacts[#r.pendingFacts+1] = R.figureFact(r, f, {on='interacted', target=c.target, kind='door', attribute=attribute,
      result=passed and 'pass' or 'fail', successes=got, round=round})
    if passed then r.doneBy[f.id..'|'..c.target] = true end
  elseif c.mission=='figure' then
    local o = s.figures[c.target]
    local fact = R.figureFact(r, f, {on='interacted', target=r.named[c.target] or R.unitOf(o), kind='figure', round=round})
    if rule.test then
      local passed, got, attribute = R.takeTest(r, f, rule.test, c.target)
      fact.attribute, fact.result, fact.successes = attribute, passed and 'pass' or 'fail', got
    end
    if fact.result~='fail' then
      -- A carried token handed over (Brushfire's explosives on the AT-ST): delivered.
      for tid in pairs(f.carrying or {}) do
        local t = s.tokens[tid]
        if not rule.carrying or listHas(rule.carrying, tid) or (t and listHas(rule.carrying, t.kind)) then
          T.drop(s, f.id, tid)
          if t then t.active = false end
          r.delivered = (r.delivered or 0)+1
          R.emit(r, {kind='tokenRemoved', token=tid, why='delivered'})
          r.pendingFacts[#r.pendingFacts+1] = {on='tokenDelivered', token=tid, kind=t and t.kind, colour=t and t.colour, figure=f.id,
            to=r.named[c.target] or R.unitOf(o), round=round}
          s.log[#s.log] = nil -- the drop is a delivery, not a token left on the floor
          break
        end
      end
      if not rule.options then r.doneBy[f.id..'|'..c.target] = true end
    end
    table.insert(r.pendingFacts, 1, fact)
    R.offerOptions(r, rule, f, fact)
  end
  R.flushFacts(r)
  return true
end
-- An interact rule's options (The Source's captured officer): once the interaction is done, the interacting side picks
-- one; its effects name the interacting figure as 'self'.
function R.offerOptions(r, rule, f, fact)
  if not rule or not rule.options or (fact and fact.result=='fail') then return end
  local options = {}
  for _,o in ipairs(rule.options) do options[#options+1] = {id=o.id, text=o.text, effects=o.effects} end
  R.queue(r, {by=f.side, kind='choose', ask={kind='choose', effect={text=rule.text, options=options}},
    pick=function(rr, id, o) R.applyNested(rr, o.effects, {fact=fact, self=f.id}, 'rule:'..rule.id) end})
end
function R.flushFacts(r)
  while #r.pendingFacts>0 and not r.over do R.report(r, table.remove(r.pendingFacts, 1)) end
end

-- A figure interacted with a token (the tactics' interact): what the mission's rules make of it. A face-down token is
-- turned up on a pass; a carry rule's token is taken; a test is taken; doors open or unlock.
function R.interacted(r, f, tid, kind, round, given)
  local s = r.s
  local token = s.tokens[tid] or {}
  local fact = R.figureFact(r, f, {on='interacted', target=tid, kind=(r.hidden[tid] and r.hidden[tid].kind) or kind,
    colour=token.colour or (r.hidden[tid] and r.hidden[tid].colour), round=round})
  if r.neutral[tid] then fact.kind = 'figure' end
  local took, tested, revealed = false, false, false
  local optionRule, spent, effectRule = nil, false, nil
  for _,rule in ipairs(r.mission.rules or {}) do
    if r.ruleApplied[rule.id] and matches(r, f, rule.by) then
      if rule.kind=='interact' and tokenMatches(r, rule.target, tid) and carrying(f, rule.carrying) and not r.everCarried[tid]
        and not (rule.unless and IAMission.holds(r.tracker, rule.unless, {figure=f.id, target=tid})) then
        if rule.test and not tested then
          tested = true
          if given then
            fact.attribute, fact.result, fact.successes = given.attribute, given.passed and 'pass' or 'fail', given.successes
          else
            local passed, got, attribute = R.takeTest(r, f, rule.test, tid)
            fact.attribute, fact.result, fact.successes = attribute, passed and 'pass' or 'fail', got
          end
        end
        if fact.result~='fail' then
          local opens = rule.opens and (type(rule.opens)=='table' and (rule.opens[tid] or (rule.opens[1] and rule.opens)) or rule.opens)
          for _,d in ipairs(type(opens)=='table' and opens or {opens}) do
            if s.doors[d] and not s.doors[d].open then
              R.unlockDoor(r, d)
              if T.openDoor then T.openDoor(s, d, 'terminal') else
                s.doors[d].open = true
                s.log[#s.log+1] = {event='doorOpened', door=d, figure=f.id, round=round, cause='terminal'}
              end
            end
          end
          local unlocks = rule.unlocks
          for _,d in ipairs(type(unlocks)=='table' and unlocks or {unlocks}) do if s.doors[d] then R.unlockDoor(r, d) end end
          if rule.destroys then R.destroyTarget(r, tid, round) end
          if rule.takes and not took and s.tokens[tid] and s.tokens[tid].active~=false then
            took = true
            if rule.takes=='carry' then
              T.carry(s, f.id, tid); r.carried[tid] = {figure=f.id}; r.everCarried[tid] = true
            else R.emit(r, {kind='tokenRemoved', token=tid, why='taken'}) end
            s.tokens[tid].active = false
            r.pendingFacts[#r.pendingFacts+1] = {on='tokenTaken', token=tid, kind=(r.hidden[tid] and r.hidden[tid].kind) or s.tokens[tid].kind,
              colour=s.tokens[tid].colour, figure=f.id, side=f.side, round=round}
          end
          if rule.options then optionRule = rule end
          if rule.effects then effectRule = rule end
          if rule.test or rule.opens or rule.unlocks or rule.reveal or rule.destroys or rule.takes then spent = true end
          if (rule.reveal or r.hidden[tid]) and not revealed then revealed = true; R.revealToken(r, tid, f.side, round) end
        end
      end
    end
  end
  -- Then a carry rule's token is taken, once a test on it (if any) has passed. keepIf is read as it is taken: a figure it
  -- doesn't allow discards the token instead (Brushfire's disarmed explosives away from Fenn). A token carried before
  -- and dropped is simply picked up.
  for _,rule in ipairs(r.mission.rules or {}) do
    if r.ruleApplied[rule.id] and matches(r, f, rule.by) and rule.kind=='carry' and tokenMatches(r, rule.tokens, tid)
      and not took and not r.carried[tid] and fact.result~='fail' then
      took = true
      if rule.keepIf and not r.everCarried[tid] and not IAMission.holds(r.tracker, rule.keepIf, {figure=f.id}) then
        if s.tokens[tid] then s.tokens[tid].active = false end
        R.emit(r, {kind='tokenRemoved', token=tid, why='discarded'})
      else
        T.carry(s, f.id, tid)
        if s.tokens[tid] then s.tokens[tid].active = false end
        r.carried[tid] = {rule=rule.id, figure=f.id}
        r.everCarried[tid] = true
        R.carryPenalty(r, f, rule, 1)
        r.pendingFacts[#r.pendingFacts+1] = {on='tokenTaken', token=tid, kind=(r.hidden[tid] and r.hidden[tid].kind) or kind,
          colour=token.colour, figure=f.id, side=f.side, round=round}
      end
    end
  end
  -- done for everyone once spent (a test passed, a door opened, a token taken or gone); else done by this figure only (each
  -- hero turning their own items face up)
  if fact.result~='fail' and not optionRule then
    r.doneBy[f.id..'|'..tid] = true
    if spent or took or (s.tokens[tid] and s.tokens[tid].active==false) then r.done[tid] = true end
  end
  table.insert(r.pendingFacts, 1, fact)
  R.offerOptions(r, optionRule, f, fact)
  if effectRule and fact.result~='fail' then R.applyNested(r, effectRule.effects, {fact=fact, self=f.id}, 'rule:'..effectRule.id) end
  R.flushFacts(r)
end

-- A target an interaction destroys (destroys=true): its attackable object destroyed as an attack would, or the token
-- taken off the map and reported destroyed.
function R.destroyTarget(r, tid, round)
  local s = r.s
  local o = s.objects[tid]
  if o and o.alive then T.harm(s, o, o.unit.health-o.damage, 'mission') return end
  for id,ob in pairs(r.objects) do
    local so = s.objects[id]
    local t = s.tokens[tid]
    if so and so.alive and t and so.x==t.x and so.y==t.y and ob.kind~='door' then T.harm(s, so, so.unit.health-so.damage, 'mission') return end
  end
  local t = s.tokens[tid]
  if t then t.active = false end
  R.emit(r, {kind='removed', object=tid, why='destroyed'})
  r.pendingFacts[#r.pendingFacts+1] = {on='destroyed', object=tid, kind=t and t.kind, round=round}
end

-- A face-down token turned up: its kind and colour shown, and the tokenRevealed fact.
function R.revealToken(r, tid, by, round)
  local t = r.s.tokens[tid]
  local h = r.hidden[tid]
  if h then
    if t then t.kind = h.kind or t.kind; t.colour = h.colour or t.colour end
    r.hidden[tid] = nil
  end
  R.emit(r, {kind='tokenRevealed', token=tid, tokenKind=t and t.kind, colour=t and t.colour})
  r.pendingFacts[#r.pendingFacts+1] = {on='tokenRevealed', token=tid, kind=t and t.kind, colour=t and t.colour, by=by, round=round}
end

-- carry: tokens a figure may pick up, the penalty for carrying, and keepIf ---------------------------------------------------
function R.carryPenalty(r, f, rule, sign)
  if not rule.penalty then return end
  f.mods = f.mods or {}
  for k,v in pairs(rule.penalty) do
    if k=='block' then
      -- block is the unit's fixed block: carried on the figure's own copy of its unit
      R.ownUnit(f).block = (f.unit.block or 0)+v*sign
    else f.mods[k] = (f.mods[k] or 0)+v*sign end
  end
end
function R.ownUnit(f)
  if not f.ownUnit then
    local u = {}
    for k,v in pairs(f.unit) do u[k] = v end
    f.unit = u
    f.ownUnit = true
  end
  return f.unit
end
RULES.carry = {
  apply = function(r, rule) end,
  remove = function(r, rule) end,
}
-- A token dropped (on defeat, or by keepIf) can be taken again; its carrier loses the penalty.
local baseDropped = R.DIGEST.dropped
R.DIGEST.dropped = function(r, e)
  local c = r.carried[e.token]
  if c then
    local f = r.s.figures[c.figure or '']
    local rule = c.rule and IAMission.rule(r.mission, c.rule)
    if f and rule then R.carryPenalty(r, f, rule, -1) end
    r.carried[e.token] = nil
  end
  baseDropped(r, e)
end

-- escape: a figure that reaches the way out, carrying what it must, leaves the map ----------------------------------------
function R.escapes(r, f, round)
  if r.escaped[f.id] or not f.alive then return end
  for _,rule in ipairs(r.mission.rules or {}) do
    if rule.kind=='escape' and r.ruleApplied[rule.id] and matches(r, f, rule.by) and carrying(f, rule.carrying)
      and (rule['if']==nil or IAMission.holds(r.tracker, rule['if'], {figure=f.id})) then
      if R.near(f, R.squaresOf(r, rule.via or 'entrance')) then
        r.escaped[f.id] = true
        local fact = R.figureFact(r, f, {on='escaped', round=round})
        R.leaveMap(r, f, 'escaped')
        R.report(r, fact)
        return
      end
    end
  end
end
-- A figure leaves the map without being defeated (escaped): what it carries goes with it.
function R.leaveMap(r, f, why)
  local s = r.s
  for _,tid in ipairs(T.carried(f)) do
    f.carrying[tid] = nil
    if s.tokens[tid] then s.tokens[tid].active = false end
  end
  f.alive = false
  f.left = why
  R.emit(r, {kind='removed', figure=f.id, why=why})
  local a = s.active
  if a and a.figure==f.id and not s.pending then T.endFigureFinish(s) end
end
RULES.escape = {apply=function() end, remove=function() end}

-- heroesAt: every hero on or next to a target the endings and events name -------------------------------------------------
local function heroesAtTargets(r)
  if r.atTargets then return r.atTargets end
  local out = {}
  local function walk(c)
    if type(c)~='table' then return end
    if c.any then for _,x in ipairs(c.any) do walk(x) end end
    if c.on=='heroesAt' then
      local mt = c.match or c
      out[#out+1] = {target=mt.target, kind=mt.kind, colour=mt.colour}
    end
  end
  for _,e in ipairs(r.mission.endings or {}) do walk(e.when) end
  for _,e in ipairs(r.mission.events or {}) do walk(e.when) end
  r.atTargets = out
  return out
end
function R.heroesAt(r, round)
  local s = r.s
  local heroes = {}
  for _,id in ipairs(s.order) do local f = s.figures[id]; if f.alive and T.isHero(f) then heroes[#heroes+1] = f end end
  if #heroes==0 then return end
  for _,t in ipairs(heroesAtTargets(r)) do
    local squares = {}
    for tid,tk in pairs(s.tokens or {}) do
      if tk.active~=false and ((t.target and tokenMatches(r, t.target, tid)) or (not t.target and (t.kind==nil or tk.kind==t.kind) and (t.colour==nil or tk.colour==t.colour))) then
        squares[#squares+1] = {tk.x, tk.y}
      end
    end
    if t.target then for _,sq in ipairs(R.squaresOf(r, t.target)) do squares[#squares+1] = sq end end
    if #squares>0 then
      local all = true
      for _,h in ipairs(heroes) do if not R.near(h, squares) then all = false end end
      local sig = tostring(t.target)..'|'..tostring(t.kind)..'|'..tostring(t.colour)
      if all and not r.atReported[sig] then
        r.atReported[sig] = true
        R.report(r, {on='heroesAt', target=type(t.target)=='string' and t.target or nil, kind=t.kind, colour=t.colour, round=round})
      elseif not all then r.atReported[sig] = nil end
    end
  end
end

-- incapacitate: a figure who would withdraw (or be defeated) stays, with one action ---------------------------------------
function R.incapacitates(r, f)
  if T.addIncapacitation then return false end -- the tactics incapacitate the figure themselves (logged incapacitated)
  for _,rule in ipairs(r.mission.rules or {}) do
    if rule.kind=='incapacitate' and r.ruleApplied[rule.id] and matches(r, f, rule.who) then
      local only = rule.only or (type(rule.actions)=='table' and rule.actions[1]) or nil
      local actions = type(rule.actions)=='number' and rule.actions or 1
      f.alive = true
      f.damage = math.max(0, T.stat(f, 'health')-1)
      f.incapacitated = {actions=actions, only=only, rule=rule.id}
      r.incap[f.id] = {actions=actions, only=only, rule=rule.id}
      R.emit(r, {kind='incapacitated', figure=f.id})
      R.say(r, f.unit.name..' is incapacitated.')
      return true
    end
  end
  return false
end
R.DIGEST.incapacitated = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  r.incap[f.id] = f.incapacitated or true
  R.emit(r, {kind='incapacitated', figure=f.id})
  R.say(r, f.unit.name..' is incapacitated.')
  -- what it carried is dropped where it lies
  for _,tid in ipairs(T.carried(f)) do T.drop(r.s, f.id, tid) end
  if T.isHero(f) then
    R.report(r, {on='heroWithdrawn', hero=f.id, round=e.round, incapacitated=true})
  end
end
local ACTIONS = {move=true, attack=true, interact=true, rest=true, recover=true, special=true}
RULES.incapacitate = {
  apply = function(r, rule) if T.addIncapacitation then T.addIncapacitation(r.s, rule) end end,
  remove = function(r, rule)
    if T.removeIncapacitation then T.removeIncapacitation(r.s, rule.id) end
    for fid,c in pairs(r.incap) do if type(c)=='table' and c.rule==rule.id then r.incap[fid] = nil end end
  end,
  activationStarted = function(r, rule, f) if r.incap[f.id] then r.incapUsed[f.id] = 0 end end,
  keep = function(r, rule, c, side)
    if T.addIncapacitation then return nil end
    local f = activeFigure(r)
    local cap = f and r.incap[f.id]
    if not cap or cap.rule~=rule.id or r.s.pending then return nil end
    if ACTIONS[c.type] or (c.type=='card' and c.card) then
      if (r.incapUsed[f.id] or 0)>=cap.actions then return false end
      if cap.only and c.type~=cap.only then return false end
    end
    return nil
  end,
  beforeChoice = function(r, rule, c)
    if T.addIncapacitation then return end
    local f = activeFigure(r)
    if f and r.incap[f.id] and not r.s.pending and ACTIONS[c.type] then r.incapUsed[f.id] = (r.incapUsed[f.id] or 0)+1 end
  end,
}
function R.heroesGone(r)
  for _,h in ipairs(r.heroes) do local f = r.s.figures[h]; if f and f.alive then return false end end
  return true
end

-- control: at the end of each round, targets a side holds (on them, or on and next to them, and nobody else) ------------
RULES.control = {
  apply = function() end, remove = function() end,
  endOfRound = function(r, rule, round)
    if rule.when~=nil and rule.when~='endOfRound' then return end
    local s = r.s
    local side = rule.side or 'rebel'
    for tid,tk in pairs(s.tokens or {}) do
      if tk.active~=false and tokenMatches(r, rule.target, tid) then
        local mine, theirs = false, false
        for _,id in ipairs(s.order) do
          local f = s.figures[id]
          if f.alive and not f.object then
            local here = false
            if rule.how=='tile' then
              for _,sq in ipairs(T.squaresOf(f)) do if sq[1]==tk.x and sq[2]==tk.y then here = true end end
            else here = R.near(f, {{tk.x, tk.y}}) end
            if here then if f.side==side then mine = true else theirs = true end end
          end
        end
        if mine and (rule.how=='tile' or not theirs) then
          R.report(r, {on='secured', target=tid, kind=tk.kind, colour=tk.colour, side=side, round=round})
        end
      end
    end
  end,
}

-- ally: a figure the Rebels control ----------------------------------------------------------------------------------------
RULES.ally = {
  apply = function(r, rule)
    for _,id in ipairs(type(rule.figure)=='table' and rule.figure or {rule.figure}) do
      r.allies[id] = true
      for _,fid in ipairs(R.figuresNamed(r, id)) do R.switchSide(r, r.s.figures[fid], 'rebel') end
    end
  end,
  remove = function(r, rule) for _,id in ipairs(type(rule.figure)=='table' and rule.figure or {rule.figure}) do r.allies[id] = nil end end,
  deployed = function(r, rule, g)
    for _,fid in ipairs(g.figures) do
      local f = r.s.figures[fid]
      if matches(r, f, rule.figure) and f.side~='rebel' then R.switchSide(r, f, 'rebel') end
    end
  end,
}
-- A group changes side: its figures and its card (the Empire's card leaves its hand).
function R.switchSide(r, f, side)
  local s = r.s
  local g = s.groups[f.group]
  if not g or g.side==side then return end
  if T.setSide then T.setSide(s, g.id, side) else
    g.side = side
    for _,fid in ipairs(g.figures) do s.figures[fid].side = side end
  end
  for _,fid in ipairs(g.figures) do R.emit(r, {kind='sideChanged', figure=fid, side=side}) end
  local cid = r.groupCard[f.group]
  if cid and r.cards[cid] then r.cards[cid].gone = side~='imperial' end
  if s.active and s.active.group==g.id and g.side~=s.turn then
    -- a group that changes side mid-activation finishes it
    if not s.pending then T.endFigureFinish(s) end
  end
end

-- modify: a figure's numbers, abilities, surges, and an attack bonus -------------------------------------------------------
local function abilityFrom(unitId, id)
  local u = T.UNITS[unitId]
  for _,ab in ipairs(u and u.abilities or {}) do if ab.id==id then return ab end end
  for _,uu in pairs(T.UNITS) do for _,ab in ipairs(uu.abilities or {}) do if ab.id==id then return ab end end end
  return nil
end
local function modifyFigure(r, rule, f)
  local k = rule.id..'|'..f.id
  if r.modded[k] then return end
  local undo = {mods={}, abilities={}, surges=0}
  if rule.mods then
    f.mods = f.mods or {}
    for m,v in pairs(rule.mods) do
      local a = R.amount(r, v) or 0
      if m=='accuracy' or m=='block' or m=='evade' then
        local u = R.ownUnit(f)
        if m=='accuracy' and u.attack then
          local atk = {}
          for kk,vv in pairs(u.attack) do atk[kk] = vv end
          atk.accuracy = (atk.accuracy or 0)+a
          u.attack = atk
        elseif m~='accuracy' then u[m] = (u[m] or 0)+a end
        undo.mods[m] = a
      else
        f.mods[m] = (f.mods[m] or 0)+a; undo.mods[m] = a
      end
    end
  end
  local list = {}
  for _,ab in ipairs(rule.abilities or {}) do
    local found = nil
    if type(ab)=='string' then found = abilityFrom(nil, ab) or {id=ab, text=ab}
    elseif ab.from then found = abilityFrom(ab.from, ab.id)
    elseif ab.id then found = abilityFrom(nil, ab.id) or ab end
    if found then list[#list+1] = found end
  end
  if #list>0 then
    local u = R.ownUnit(f)
    local abilities = {}
    for _,ab in ipairs(u.abilities or {}) do abilities[#abilities+1] = ab end
    for _,ab in ipairs(list) do abilities[#abilities+1] = ab; undo.abilities[#undo.abilities+1] = ab.id end
    u.abilities = abilities
  end
  if rule.surges and f.unit.attack then
    local u = R.ownUnit(f)
    local attack = {}
    for kk,v in pairs(u.attack) do attack[kk] = v end
    local surges = {}
    for _,x in ipairs(u.attack.surges or {}) do surges[#surges+1] = x end
    for _,x in ipairs(rule.surges) do surges[#surges+1] = x; undo.surges = undo.surges+1 end
    attack.surges = surges
    u.attack = attack
  end
  if rule.bonus then
    local b = rule.bonus
    local target = R.figureOf(r, b.target) or b.target
    undo.bonus = rule.id..':'..f.id
    T.addBonus(r.s, {id=undo.bonus, target=target, side=b.side, attacker=f.id, damage=b.damage, accuracy=b.accuracy, surge=b.surge, pierce=b.pierce})
    undo.unless = b.unless
  end
  r.modded[k] = undo
end
local function modifyTargets(r, rule)
  local out = {}
  for _,id in ipairs(type(rule.figure)=='table' and rule.figure or {rule.figure}) do
    for _,fid in ipairs(R.figuresNamed(r, id)) do out[#out+1] = r.s.figures[fid] end
  end
  return out
end
RULES.modify = {
  apply = function(r, rule) for _,f in ipairs(modifyTargets(r, rule)) do modifyFigure(r, rule, f) end end,
  remove = function(r, rule)
    for k,undo in pairs(r.modded) do
      local rid, fid = k:match('^(.-)|(.*)$')
      local f = r.s.figures[fid]
      if rid==rule.id and f then
        for m,a in pairs(undo.mods) do
          if m=='accuracy' and f.unit.attack then f.unit.attack.accuracy = (f.unit.attack.accuracy or 0)-a
          elseif m=='block' or m=='evade' then f.unit[m] = (f.unit[m] or 0)-a
          else f.mods[m] = (f.mods[m] or 0)-a end
        end
        if #undo.abilities>0 then
          local keepList = {}
          for _,ab in ipairs(f.unit.abilities or {}) do if not listHas(undo.abilities, ab.id) then keepList[#keepList+1] = ab end end
          f.unit.abilities = keepList
        end
        if undo.bonus then T.removeBonus(r.s, undo.bonus) end
        r.modded[k] = nil
      end
    end
  end,
  deployed = function(r, rule, g)
    for _,fid in ipairs(g.figures) do local f = r.s.figures[fid]; if matches(r, f, rule.figure) then modifyFigure(r, rule, f) end end
  end,
  -- A bonus suspended while its unless holds ('incapacitated': while that figure is incapacitated; or a flag or state).
  afterChoice = function(r, rule)
    if not rule.bonus or not rule.bonus.unless then return end
    for k,undo in pairs(r.modded) do
      local rid, fid = k:match('^(.-)|(.*)$')
      if rid==rule.id and undo.bonus then
        local u = rule.bonus.unless
        local off = false
        if u=='incapacitated' then off = r.incap[fid]~=nil
        elseif type(u)=='string' then off = r.tracker.flags[u]==true
        elseif type(u)=='table' then off = IAMission.holds(r.tracker, u, {figure=fid}) end
        if off then T.removeBonus(r.s, undo.bonus)
        else
          local b = rule.bonus
          T.addBonus(r.s, {id=undo.bonus, target=R.figureOf(r, b.target) or b.target, side=b.side, attacker=fid, damage=b.damage,
            accuracy=b.accuracy, surge=b.surge, pierce=b.pierce})
        end
      end
    end
  end,
  -- Rebel Troopers who may spend only one action a turn moving (abilities 'one-move-action').
  keep = function(r, rule, c)
    if c.type~='move' then return nil end
    local f = activeFigure(r)
    if not f or not matches(r, f, rule.figure) then return nil end
    local one = false
    for _,ab in ipairs(f.unit.abilities or {}) do if ab.id=='one-move-action' then one = true end end
    if one and r.s.active.did and r.s.active.did.moveAction then return false end
    return nil
  end,
}

-- actsAfter: a figure that takes its action after each activation of another side (or group) instead of activating --------
local function exhaustActsAfter(r)
  local s = r.s
  for fid,rule in pairs(r.actsAfter) do
    local f = s.figures[R.figureOf(r, fid) or fid]
    local g = f and s.groups[f.group]
    if g then g.used = g.activations end
  end
  if not s.active and not s.pending and not T.hasReady(s, s.turn) and T.hasReady(s, T.opposite(s.turn)) then s.turn = T.opposite(s.turn) end
end
local function giveAction(r, fid, actions, target)
  local s = r.s
  local f = s.figures[fid]
  if not f or not f.alive then return end
  local p = {kind='order', by=fid, figure=fid, mp=T.stat(f, 'speed'), attack=true, interrupt=true, ability='mission'}
  if target then p.only = target end
  r.ordersDue[#r.ordersDue+1] = p
end
R.giveAction = giveAction
RULES.actsAfter = {
  apply = function(r, rule)
    for _,fid in ipairs(R.figuresNamed(r, rule.figure)) do r.actsAfter[fid] = rule end
    if T.addActsAfter then T.addActsAfter(r.s, rule) return end
    exhaustActsAfter(r)
  end,
  remove = function(r, rule)
    for fid,x in pairs(r.actsAfter) do if x==rule then r.actsAfter[fid] = nil end end
    if T.removeActsAfter then T.removeActsAfter(r.s, rule.id) end
  end,
  deployed = function(r, rule, g)
    for _,fid in ipairs(g.figures) do if matches(r, r.s.figures[fid], rule.figure) then r.actsAfter[fid] = rule end end
    if not T.addActsAfter then exhaustActsAfter(r) end
  end,
  roundStart = function(r, rule) if not T.addActsAfter then exhaustActsAfter(r) end end,
  activationEnded = function(r, rule, f)
    if T.addActsAfter then return end
    local s = r.s
    for fid,x in pairs(r.actsAfter) do
      if x==rule and fid~=f.id then
        local due = false
        if rule.after=='hero' then due = T.isHero(f)
        elseif rule.after=='imperial-group' then due = f.side=='imperial' and not (s.active and s.active.group==f.group)
        elseif rule.after=='rebel' or rule.after=='imperial' then due = f.side==rule.after end
        if due then for _=1,(type(rule.actions)=='number' and rule.actions or 1) do giveAction(r, fid) end end
      end
    end
  end,
}
-- Orders the runner gives (actsAfter, interrupts): each becomes the tactics' pending step when nothing else is.
function R.popOrder(r)
  local s = r.s
  while #r.ordersDue>0 and not s.pending do
    local p = table.remove(r.ordersDue, 1)
    local f = s.figures[p.figure]
    if f and f.alive and (not p.only or (s.figures[p.only] and s.figures[p.only].alive)) then s.pending = p end
  end
end

-- immune: a figure that cannot be given conditions ---------------------------------------------------------------------------
RULES.immune = {
  apply = function(r, rule) for _,fid in ipairs(R.figuresNamed(r, rule.figure)) do r.s.figures[fid].immune = true end end,
  remove = function(r, rule) for _,fid in ipairs(R.figuresNamed(r, rule.figure)) do r.s.figures[fid].immune = nil end end,
  deployed = function(r, rule, g) for _,fid in ipairs(g.figures) do if matches(r, r.s.figures[fid], rule.figure) then r.s.figures[fid].immune = true end end end,
}

-- spendThreat: what the Empire may pay threat for. A rule whose for names an event leaves it to that event; otherwise
-- block on a figure (paid as the attack resolves, when the threat is there) or recovering at the start of its activation.
local function spendFigure(r, rule)
  if rule.figure then return R.figureOf(r, rule.figure) or (R.figuresNamed(r, rule.figure)[1]) end
  for _,mf in ipairs(r.mission.figures or {}) do
    if rule.text and mf.name and rule.text:find(mf.name:gsub('%s*%b()', ''), 1, true) then return R.figureOf(r, mf.id) end
  end
  return nil
end
local function spendKind(rule, r)
  if r then for _,ev in ipairs(r.mission.events or {}) do if ev.id==rule['for'] then return nil end end end
  if rule['for'] and type(rule['for'])=='string' then
    local block = rule.block or tonumber(rule['for']:match('%+(%d+) block'))
    if rule['for']=='block' or block then return 'block', block or 2 end
    local heal = rule.heal or tonumber(rule['for']:match('recovers (%d+) damage'))
    if heal then return 'heal', heal end
  end
  return nil
end
RULES.spendThreat = {
  apply = function(r, rule) RULES.spendThreat.afterChoice(r, rule) end,
  remove = function(r, rule) T.removeBonus(r.s, 'spend:'..rule.id) end,
  afterChoice = function(r, rule)
    local kind, n = spendKind(rule, r)
    if kind~='block' then return end
    local fid = spendFigure(r, rule)
    if fid and (r.s.threat or 0)>=(rule.cost or 0) then T.addBonus(r.s, {id='spend:'..rule.id, target=fid, block=n})
    else T.removeBonus(r.s, 'spend:'..rule.id) end
  end,
  attacked = function(r, rule, e)
    local kind = spendKind(rule, r)
    local fid = spendFigure(r, rule)
    if kind=='block' and fid and e.target==fid and (r.s.threat or 0)>=(rule.cost or 0) then
      r.s.threat = r.s.threat-(rule.cost or 0)
      r.stats.threatSpent = r.stats.threatSpent+(rule.cost or 0)
      R.say(r, 'The Empire spends '..(rule.cost or 0)..' threat on the defence.')
    end
  end,
  activationStarted = function(r, rule, f)
    local kind, n = spendKind(rule, r)
    n = R.amount(r, n) or 0
    if kind~='heal' or spendFigure(r, rule)~=f.id or (r.s.threat or 0)<(rule.cost or 0) or f.damage==0 then return end
    R.queue(r, {by='imperial', kind='choose', ask={kind='choose', effect={text=rule.text, options={
      {id='spend', text='Spend '..(rule.cost or 0)..' threat', effects={{kind='heal', amount=n}}}, {id='keep', text='Keep the threat', effects={}}}}},
      pick=function(rr, id)
        if id=='spend' and (rr.s.threat or 0)>=(rule.cost or 0) then
          rr.s.threat = rr.s.threat-(rule.cost or 0)
          f.damage = math.max(0, f.damage-n)
        end
      end})
  end,
}

-- doorNoBlock: a door next to a figure of the side does not block that figure ---------------------------------------------
-- Emulated until the tactics have it: while such a figure acts, the closed doors beside it stand open (quietly: no
-- doorOpened, and they shut again when its activation ends or it moves away).
local function shutQuiet(r)
  for d in pairs(r.quietOpen) do
    if r.s.doors[d] then r.s.doors[d].open = false end
    r.quietOpen[d] = nil
  end
end
local function openQuiet(r, rule)
  local f = activeFigure(r)
  local p = r.s.pending
  if p and p.figure then f = r.s.figures[p.figure] end
  shutQuiet(r)
  if not f or f.side~=rule.side then return end
  for id,door in pairs(r.s.map.doors) do
    if not r.s.doors[id].open and besideDoor(r, f, id) then r.s.doors[id].open = true; r.quietOpen[id] = true end
  end
end
RULES.doorNoBlock = {
  apply = function(r, rule) r.s.doorNoBlock = r.s.doorNoBlock or {}; r.s.doorNoBlock[rule.side] = true end,
  remove = function(r, rule) if r.s.doorNoBlock then r.s.doorNoBlock[rule.side] = nil end; shutQuiet(r) end,
}

-- terrain: tokens that act as terrain (blocking, impassable, difficult), or as deployment points -------------------------
-- The map is the runner's own copy (IATactics.new builds one per state), copied again on each change so that the
-- tactics' prepared tables are worked out afresh.
function R.editMap(r, fn)
  local s = r.s
  local m = {}
  for k,v in pairs(s.map) do m[k] = v end
  local squares = {}
  for k,sq in pairs(s.map.squares) do squares[k] = sq end
  m.squares = squares
  local points = {}
  for i,p in ipairs(s.map.points) do points[i] = p end
  m.points = points
  fn(m)
  s.map = m
end
local function setSquare(m, k, field, value)
  local sq = m.squares[k]
  if not sq then return end
  local c = {}
  for kk,v in pairs(sq) do c[kk] = v end
  c[field] = value
  m.squares[k] = c
end
local TERRAIN = {blocking='blocking', impassable='impassable', difficult='difficult'}
local function terrainSquares(r, rule)
  local out = {}
  for tid,t in pairs(r.s.tokens) do if t.active~=false and tokenMatches(r, rule.tokens, tid) then out[#out+1] = {tid=tid, k=key(t.x, t.y), x=t.x, y=t.y} end end
  for _,t in ipairs(r.mission.tokens or {}) do
    if not r.s.tokens[t.id] and tokenMatches(r, rule.tokens, t.id) and t.at then local x, y = xy(t.at); out[#out+1] = {tid=t.id, k=t.at, x=x, y=y} end
  end
  return out
end
RULES.terrain = {
  apply = function(r, rule)
    local occ = T.occupancy(r.s)
    local list = terrainSquares(r, rule)
    if rule.as=='deployment' then
      r.extraPoints = r.extraPoints or {}
      R.editMap(r, function(m)
        for _,sq in ipairs(list) do
          local edge = false
          for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do if not m.squares[key(sq.x+d[1], sq.y+d[2])] then edge = true end end
          if edge then
            local id = 'rubble-'..sq.k
            m.points[#m.points+1] = {kind='deployment', id=id, x=sq.x, y=sq.y}
            r.extraPoints[#r.extraPoints+1] = {id=id, rule=rule.id}
            r.activePoints[id] = true
          end
        end
      end)
      return
    end
    local as = TERRAIN[rule.as]
    if not as then return end
    r.terrainWas = r.terrainWas or {}
    for _,sq in ipairs(list) do
      local here = r.s.map.squares[sq.k]
      if here and (as=='difficult' or not occ[sq.k]) then
        if r.terrainWas[sq.k]==nil then r.terrainWas[sq.k] = here.terrain or false end
        if T.setTerrain then T.setTerrain(r.s, sq.k, as) else R.editMap(r, function(m) setSquare(m, sq.k, 'terrain', as) end) end
      end
    end
  end,
  remove = function(r, rule)
    if rule.as=='deployment' then
      local keepList = {}
      for _,p in ipairs(r.extraPoints or {}) do if p.rule==rule.id then r.activePoints[p.id] = false else keepList[#keepList+1] = p end end
      r.extraPoints = keepList
      return
    end
    for _,sq in ipairs(terrainSquares(r, rule)) do
      if r.terrainWas and r.terrainWas[sq.k]~=nil then
        local was = r.terrainWas[sq.k] or nil
        if T.setTerrain then T.setTerrain(r.s, sq.k, was) else R.editMap(r, function(m) setSquare(m, sq.k, 'terrain', was) end) end
        r.terrainWas[sq.k] = nil
      end
    end
  end,
}

-- restrict: a figure kept to an area ---------------------------------------------------------------------------------------
local function inArea(r, area, pos)
  local x, y, w, h = T.parsePos(pos)
  if not x then return true end
  for _,sq in ipairs(T.footprint(x, y, w or 1, h or 1)) do if R.areaAt(r, sq[1], sq[2])~=area then return false end end
  return true
end
RULES.restrict = {
  apply = function() end, remove = function() end,
  keep = function(r, rule, c)
    if not c.to or not (c.type=='move' or c.type=='spend' or c.type=='ordered' or c.type=='special') then return nil end
    local f = activeFigure(r)
    local p = r.s.pending
    if p and p.figure then f = r.s.figures[p.figure] end
    if not f or not matches(r, f, rule.figure) then return nil end
    if not inArea(r, rule.area, c.to) then return false end
    return nil
  end,
}

-- deployAnywhere: a side deploys in any empty space (the Empire's threat plans may name a square) ------------------------
RULES.deployAnywhere = {
  apply = function(r, rule) r.deployAnywhere[rule.side] = rule end,
  remove = function(r, rule) r.deployAnywhere[rule.side] = nil end,
}

-- firstActivation: this side activates first each round -------------------------------------------------------------------
RULES.firstActivation = {
  apply = function(r, rule)
    local s = r.s
    r.initiativeWas = r.initiativeWas or s.initiative
    s.initiative = rule.side
    if not r.started and T.hasReady(s, rule.side) then s.turn = rule.side end
  end,
  remove = function(r, rule) r.s.initiative = r.initiativeWas or 'rebel' end,
}

-- threatCap: threat no longer rises ------------------------------------------------------------------------------------------
RULES.threatCap = {
  apply = function(r, rule) if r.s.threatLevel~=0 then r.threatLevelWas = r.s.threatLevel end; r.s.threatLevel = 0 end,
  remove = function(r, rule) r.s.threatLevel = r.threatLevelWas or r.threatLevel end,
}

-- massiveIndoors: a Massive figure allowed into an area's interior spaces ------------------------------------------------------
RULES.massiveIndoors = {
  apply = function(r, rule)
    r.interiorWas = r.interiorWas or {}
    R.editMap(r, function(m)
      for _,at in ipairs((r.grid.areas or {})[rule.area] or {}) do
        if m.squares[at] and m.squares[at].interior then r.interiorWas[at] = true; setSquare(m, at, 'interior', nil) end
      end
    end)
  end,
  remove = function(r, rule)
    R.editMap(r, function(m) for at in pairs(r.interiorWas or {}) do setSquare(m, at, 'interior', true) end end)
    r.interiorWas = {}
  end,
}

-- A deployed group meets the rules that name its figures (allies, modify, actsAfter, immune).
local baseDeployed = R.DIGEST.deployed
R.DIGEST.deployed = function(r, e)
  local g = r.s.groups[e.group]
  if g then
    for _,rule in ipairs(r.mission.rules or {}) do
      local h = r.ruleApplied[rule.id] and rule.kind and RULES[rule.kind]
      if h and h.deployed then h.deployed(r, rule, g) end
    end
  end
  baseDeployed(r, e)
end
local baseDoorOpened = R.DIGEST.doorOpened
R.DIGEST.doorOpened = function(r, e)
  baseDoorOpened(r, e)
  R.unlockDoor(r, e.door)
  R.hook(r, 'doorOpened', e.door)
end

return R
