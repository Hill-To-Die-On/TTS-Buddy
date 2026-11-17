-- Imperial Assault missions: the checker and event tracker for Buddy's mission format (missions/FORMAT.md). Pure Lua
-- with no Tabletop Simulator calls, Lua 5.2 compatible.
--
-- IAMission.validate(m, units, grid) -> nil, or a message saying what is wrong. units (optional) is a table of known
--   unit ids (IATactics.UNITS, or that plus IAMission.PENDING_UNITS); grid (optional) is the mission's map definition.
-- IAMission.rule(m, id)              -> the mission rule with that id.
-- IAMission.new(m, opts)             -> a tracker for one play. opts: threatLevel (default setup.threatLevel), heroes,
--                                       activations, grid, table (the tactics state).
-- IAMission.start(ms, {random=})      -> deals the setup's tokens and carries out setup.effects.
-- IAMission.attach(ms, state, grid)   -> gives the tracker the tactics state, for figures predicates.
-- IAMission.countFigures(ms, q, fact) -> how many figures on the table match q (nil without the tactics state).
-- IAMission.notify(ms, fact)         -> {events={{id=, text=, effects=}...}, choices={...}, ending=, tie=}
-- IAMission.choose(ms, ref, option)  -> the same shape, after the side that chooses picks an option of a choice.
-- IAMission.endWith(ms, endingId)    -> the ending, when two endings held at once and the tie-breaker picked one.
-- IAMission.applyEffects(ms, list, where, fact, ctx) -> the same shape as notify, for effects nested in a test or a roll.
-- IAMission.endings(ms)              -> the endings the players know of: every one but a hidden ending not yet revealed.
-- IAMission.amount(ms, v)            -> a number: v itself, or {threatLevel=k, plus=c} worked out for this play.
-- IAMission.holds(ms, predicate)     -> whether a state predicate holds now.
-- IAMission.squaresFor(m, to, grid)  -> the squares a deploy destination allows.
--
-- Facts are what happened at the table, reported by Buddy as games master, each with the round it happened in. The
-- tracker keeps the mission's own state (counters, flags, tokens, doors, points, rules switched on or off), applies
-- the effects that change that state, and hands every effect back for Buddy to carry out on the table.
IAMission = IAMission or {}
local M = IAMission

local SIDES = {rebel=true, imperial=true}
local DASH = '\226\128\148'

-- Facts the tracker understands, with the fields a condition may match on.
M.FACTS = {
  doorOpened = {'door', 'by'}, doorClosed = {'door'},
  destroyed = {'object', 'kind', 'by'},
  startOfRound = {}, endOfRound = {},
  heroesWounded = {}, heroesWithdrawn = {}, heroWounded = {'hero'}, heroWithdrawn = {'hero'},
  defeated = {'figure', 'group', 'unit', 'side', 'named', 'times'},
  escaped = {'figure', 'group', 'unit', 'side', 'named'},
  interacted = {'target', 'kind', 'colour', 'figure', 'hero', 'side', 'attribute', 'result', 'successes'},
  tested = {'figure', 'hero', 'attribute', 'result', 'target', 'successes'},
  tokenRevealed = {'token', 'colour', 'kind', 'by'},
  tokenTaken = {'token', 'colour', 'kind', 'figure', 'side'},
  tokenDropped = {'token', 'colour', 'kind', 'figure'},
  tokenDelivered = {'token', 'colour', 'kind', 'figure', 'to'},
  entered = {'area', 'point', 'figure', 'side', 'named', 'hero'},
  deployed = {'group', 'named', 'side'},
  damaged = {'figure', 'named', 'amount', 'target'},
  secured = {'target', 'kind', 'colour', 'side'},
  activationStarted = {'figure', 'group', 'side', 'hero', 'named'},
  activationEnded = {'figure', 'group', 'side', 'hero', 'named'},
  allDefeated = {'side'},                    -- no figure of that side is left on the map
  doorAttacked = {'door', 'figure', 'side', 'damage'}, -- an attack on a door has resolved
  heroesAt = {'target', 'kind', 'colour'},   -- every hero is on or next to the named token, point or area
}

-- Effects, with the fields each must have. state=true marks those the tracker applies to its own state.
M.EFFECTS = {
  -- the tracker's own state
  setCounter = {fields={'counter', 'value'}, state=true}, addCounter = {fields={'counter', 'by'}, state=true},
  setFlag = {fields={'flag'}, state=true},
  revealToken = {fields={'token'}, state=true}, flipTokens = {fields={'to'}, state=true},
  removeToken = {fields={'token'}, state=true}, placeToken = {fields={'token'}, state=true},
  activatePoint = {fields={'point'}, state=true}, deactivatePoint = {fields={'point'}, state=true},
  openDoor = {fields={'door'}, state=true}, openAllDoors = {fields={}, state=true},
  closeDoor = {fields={'door'}, state=true}, closeAllDoors = {fields={}, state=true},
  lockDoor = {fields={'door'}, state=true}, unlockDoor = {fields={'door'}, state=true},
  removeDoor = {fields={'door'}, state=true},
  setHealth = {fields={'target', 'health'}, state=true}, attackable = {fields={'target', 'health'}, state=true},
  enableRule = {fields={'rule'}, state=true}, disableRule = {fields={'rule'}, state=true},
  trigger = {fields={'event'}, state=true}, endMission = {fields={'ending'}, state=true},
  revealEnding = {fields={'ending'}, state=true},  -- a hidden ending becomes known and live (notify's revealed)
  -- on the table, for Buddy to carry out
  deploy = {fields={'to'}}, optionalDeployment = {fields={}},
  threat = {fields={'amount'}}, stopThreatGain = {fields={}},
  damage = {fields={'amount'}}, heal = {fields={'amount'}}, condition = {fields={'condition'}},
  interrupt = {fields={'actions'}}, move = {fields={}}, place = {fields={'to'}},
  secure = {fields={'target'}},  -- objectives next to a figure secured at once (reported as secured): target, near, side
  replaceToken = {fields={'token', 'with'}}, switchSide = {fields={'to'}}, modify = {fields={'figure'}},
  roll = {fields={'dice'}}, test = {fields={'attributes'}}, choose = {fields={'by', 'options'}},
  instruction = {fields={'text'}},
  -- rewards and the campaign
  missionCard = {fields={'card'}}, forcedMission = {fields={'mission'}}, credits = {fields={}},
  influence = {fields={'amount'}}, xp = {fields={}}, rewardCard = {fields={'card'}}, ally = {fields={'ally'}},
  villain = {fields={'villain'}}, winCampaign = {fields={'side'}},
}

-- Kinds of standing mission rule, with the fields each must have. A rule without a kind is text for Buddy alone.
M.RULES = {
  attackable = {'target', 'health'},          -- an object Rebel (or other) figures may attack: target, by, health, defence, block, blockNextTo, defencePer
  locked = {'to'},                            -- doors locked: doors ('all' or a list), to ('rebel', 'imperial', 'all'), except (a figure, or {carrier=token})
  interact = {'target'},                      -- what a figure may interact with: target, by, test={attributes, successes, modifier}, actions, carrying, opens, unlocks, destroys, reveal, takes, unless, effects, options
  carry = {'tokens'},                         -- tokens a figure may pick up: tokens (ids, kind or colour), by, dropOnDefeat, penalty
  escape = {'via'},                           -- figures that may leave the map: via (a point id or 'entrance'), by, carrying, unless
  incapacitate = {'who'},                     -- withdrawing (or defeat) leaves the figure incapacitated: who, actions
  control = {'target'},                       -- what controlling means here: target, side, how ('adjacent' or 'tile')
  ally = {'figure'},                          -- a figure the Rebels control as an ally: figure, cost
  modify = {'figure'},                        -- a figure's numbers changed: figure, mods, abilities
  actsAfter = {'figure', 'after'},            -- a figure that acts after each activation of a side instead of activating
  immune = {'figure'},                        -- a figure that cannot be given conditions
  spendThreat = {'cost'},                     -- the Imperial player may spend threat on something: cost, for
  doorNoBlock = {'side'},                     -- a door next to a figure of this side does not block it
  terrain = {'tokens', 'as'},                 -- tokens that act as terrain: as ('difficult', 'blocking', 'impassable')
  restrict = {'figure'},                      -- a figure kept to an area: figure, area
  deployAnywhere = {'side'},                  -- deployment in any empty (or interior) space
  firstActivation = {'side'},                 -- this side activates first each round
  threatCap = {},                             -- threat no longer rises (or is capped)
  massiveIndoors = {'figure'},                -- a Massive figure allowed into interior spaces: figure, area
}

-- State predicates, used by condition.if, effect.if and {state=predicate} conditions.
M.PREDICATES = {fired=true, notFired=true, flag=true, notFlag=true, counter=true, roundAtMost=true,
  roundAtLeast=true, tokenSide=true, tokenRevealed=true, doorOpen=true, figures=true, all=true, any=true, ['not']=true}

-- Units the Core missions deploy that IATactics.UNITS does not have yet (the tactics session is adding them). A
-- mission may name them; validate against UNITS plus this list until they arrive.
M.PENDING_UNITS = {}
function M.unitIds(units)
  local out = {}
  for id in pairs(units or {}) do out[id] = true end
  for _,id in ipairs(M.PENDING_UNITS) do out[id] = out[id] or 'pending' end
  return out
end

-- A unit's starting squares: one group ({'2,4', '3,5'}) or several groups of the same unit ({{'2,4'}, {'5,7'}}).
function M.positionGroups(list)
  if type(list)~='table' then return {} end
  if type(list[1])=='table' then return list end
  return {list}
end

local function each(list, fn) for i,v in ipairs(list or {}) do local why = fn(v, i); if why then return why end end end
local function has(list, v) for _,x in ipairs(list or {}) do if x==v then return true end end return false end

-- Checking ---------------------------------------------------------------------------------------------------------
local function names(m)
  local n = {tokens={}, doors={}, points={}, rules={}, events={}, endings={}, figures={}, counters={}, flags={},
    revealed={}, enabled={}, disabled={}}
  for _,t in ipairs(m.tokens or {}) do n.tokens[t.id] = t end
  for _,o in ipairs((m.map or {}).objects or {}) do
    if o.kind=='door' then n.doors[o.id] = o else n.tokens[o.id] = n.tokens[o.id] or o end
  end
  for _,p in ipairs((m.map or {}).points or {}) do n.points[p.id] = p end
  for _,r in ipairs(m.rules or {}) do n.rules[r.id] = r end
  for _,e in ipairs(m.events or {}) do n.events[e.id] = e end
  for _,e in ipairs(m.endings or {}) do n.endings[e.id] = e end
  for _,f in ipairs(m.figures or {}) do n.figures[f.id] = f end
  for k in pairs(m.counters or {}) do n.counters[k] = true end
  for k in pairs(m.flags or {}) do n.flags[k] = true end
  return n
end

local function checkPredicate(p, n, where)
  if type(p)~='table' then return where..': a predicate must be a table' end
  local key = nil
  for k in pairs(p) do if M.PREDICATES[k] then key = k end end
  if not key then return where..': unknown predicate' end
  if key=='all' or key=='any' then return each(p[key], function(x, i) return checkPredicate(x, n, where..' '..key..' '..i) end) end
  if key=='not' then return checkPredicate(p['not'], n, where..' not') end
  if (key=='fired' or key=='notFired') and not (n.events[p[key]] or n.endings[p[key]]) then return where..': no event '..tostring(p[key]) end
  if (key=='flag' or key=='notFlag') and not n.flags[p[key]] then return where..': no flag '..tostring(p[key]) end
  if key=='counter' and not n.counters[p.counter] then return where..': no counter '..tostring(p.counter) end
  if (key=='tokenSide' or key=='tokenRevealed') and not n.tokens[p[key]] then return where..': no token '..tostring(p[key]) end
  if key=='doorOpen' and not n.doors[p.doorOpen] then return where..': no door '..tostring(p.doorOpen) end
  if key=='figures' then
    local q = p.figures
    if type(q)~='table' then return where..': figures needs a table' end
    if q.side and not (SIDES[q.side] or q.side=='neutral') then return where..': figures side '..tostring(q.side) end
    if q.near and (type(q.near)~='table' or q.near.target==nil or type(q.near.spaces)~='number') then return where..': figures near needs a target and spaces' end
    for _,k in ipairs({'atLeast', 'atMost', 'equals'}) do if p[k]~=nil and type(p[k])~='number' then return where..': '..k..' must be a number' end end
  end
end

local function checkCondition(c, n, where)
  if type(c)~='table' then return where..': no condition' end
  if c.any then return each(c.any, function(x, i) return checkCondition(x, n, where..' any '..i) end) end
  if c.state then return checkPredicate(c.state, n, where..' state') end
  local fields = M.FACTS[c.on]
  if not fields then return where..': unknown condition '..tostring(c.on) end
  for k in pairs(c.match or {}) do if not has(fields, k) then return where..': '..c.on..' facts have no '..k end end
  if c.door and not n.doors[c.door] then return where..': no door '..tostring(c.door) end
  if c['if'] then local why = checkPredicate(c['if'], n, where..' if'); if why then return why end end
  if c.sameRoundAs then return checkCondition(c.sameRoundAs, n, where..' same round as') end
end

-- An amount is a number, {threatLevel=k, plus=c} (k times this play's threat level, plus c), or {counter=name,
-- per=n, times=k, of=total}: k for every whole n in the counter (or in total minus the counter).
local function amountOk(v) return type(v)=='number' or (type(v)=='table' and (type(v.threatLevel)=='number' or type(v.heroes)=='number' or type(v.activations)=='number' or type(v.counter)=='string' or type(v.rolled)=='string' or type(v.fact)=='string')) end

local function checkEffects(m, n, list, where, deployed)
  return each(list, function(e, i)
    local at = where..' effect '..i
    local def = M.EFFECTS[e.kind]
    if not def then return at..': unknown effect '..tostring(e.kind) end
    for _,f in ipairs(def.fields) do if e[f]==nil then return at..': '..e.kind..' needs '..f end end
    if e['if'] then local why = checkPredicate(e['if'], n, at..' if'); if why then return why end end
    if e.targetIs~=nil and type(e.targetIs)~='string' then return at..': targetIs names one figure' end
    for _,k in ipairs({'amount', 'health', 'value', 'perHero', 'each'}) do
      if e[k]~=nil and not amountOk(e[k]) then return at..': '..k..' must be a number or {threatLevel=}' end
    end
    if e.kind=='addCounter' and not amountOk(e.by) then return at..': by must be a number or {threatLevel=}' end
    if (e.kind=='setCounter' or e.kind=='addCounter') and not n.counters[e.counter] then return at..': no counter '..e.counter end
    if e.kind=='setFlag' and not n.flags[e.flag] then return at..': no flag '..e.flag end
    if (e.kind=='revealToken' or e.kind=='removeToken' or e.kind=='placeToken' or e.kind=='replaceToken') and not n.tokens[e.token] then return at..': no token '..e.token end
    if (e.kind=='activatePoint' or e.kind=='deactivatePoint') and not n.points[e.point] then return at..': no point '..e.point end
    if (e.kind=='openDoor' or e.kind=='closeDoor' or e.kind=='lockDoor' or e.kind=='unlockDoor' or e.kind=='removeDoor') and not n.doors[e.door]
      and not (e.kind=='openDoor' and type(e.door)=='table' and e.door.near~=nil) then return at..': no door '..tostring(e.door) end
    if (e.kind=='enableRule' or e.kind=='disableRule') and not n.rules[e.rule] then return at..': no rule '..e.rule end
    if e.kind=='trigger' and not n.events[e.event] then return at..': no event '..e.event end
    if e.kind=='endMission' and not n.endings[e.ending] then return at..': no ending '..e.ending end
    if e.kind=='revealEnding' then
      if not n.endings[e.ending] then return at..': no ending '..e.ending end
      if n.endings[e.ending].hidden~=true then return at..': ending '..e.ending..' is not hidden, so there is nothing to reveal' end
      n.revealed[e.ending] = true
    end
    if e.kind=='enableRule' then n.enabled[e.rule] = true end
    if e.kind=='disableRule' then n.disabled[e.rule] = true end
    if e.kind=='deploy' then
      if e.figure then
        if not n.figures[e.figure] then return at..': no mission figure '..e.figure end
      else
        local reserved = 0
        for _,g in ipairs(m.setup.reserved or {}) do if g==e.group then reserved = reserved+1 end end
        deployed[e.group] = (deployed[e.group] or 0)+1
        if deployed[e.group]>reserved and not e.again then return at..': '..tostring(e.group)..' is not a reserved group left to deploy' end
      end
      if type(e.to)~='table' or not (e.to.point or e.to.points or e.to.area or e.to.entrance or e.to.anywhere or e.to.near) then return at..': deploy where?' end
      if e.to.each and not e.to.points then return at..': each needs a list of points' end
    end
    if e.kind=='choose' then
      if not SIDES[e.by] then return at..': who chooses?' end
      if #(e.options or {})<2 then return at..': a choice needs two options' end
      return each(e.options, function(o, j)
        if not o.id or not o.text then return at..' option '..j..': needs an id and a text' end
        return checkEffects(m, n, o.effects, at..' option '..o.id, deployed)
      end)
    end
    if e.kind=='test' then
      return checkEffects(m, n, e.pass, at..' pass', deployed) or checkEffects(m, n, e.fail, at..' fail', deployed)
    end
    if e.kind=='roll' then return checkEffects(m, n, e.effects, at..' roll', deployed) end
  end)
end

local function checkText(v, where)
  if type(v)=='string' then if v:find(DASH, 1, true) then return where..': em dash in text' end
  elseif type(v)=='table' then for k,x in pairs(v) do local why = checkText(x, where..'.'..tostring(k)); if why then return why end end end
end

-- Every place an effect, object, point or starting square names, checked against the mission's grid (a map
-- definition in Buddy's map format, maps/FORMAT.md).
local function parseAt(at) local x, y = tostring(at):match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end
local function onGrid(grid, at)
  local x, y = parseAt(at)
  local row = x and grid.rows[y]
  local c = row and row:sub(x, x)
  return c~=nil and c~='' and c~='#' and c~='b' and c~='x'
end
local function gridPoint(grid, id) for _,p in ipairs(grid.points or {}) do if p.id==id then return p end end end
local function checkGrid(m, grid)
  if grid.id~=m.map.grid then return 'the grid is '..tostring(grid.id)..', the mission names '..tostring(m.map.grid) end
  for _,o in ipairs(m.map.objects or {}) do
    if o.kind=='terminal' or o.kind=='crate' then
      local found = false
      for _,p in ipairs(grid.points or {}) do if p.kind==o.kind and p.at==o.at and (o.kind=='crate' or p.id==o.id) then found = true end end
      if not found then return 'object '..o.id..': the grid has no '..o.kind..' '..(o.kind=='terminal' and o.id..' ' or '')..'at '..tostring(o.at) end
    elseif o.kind=='door' then
      local d = nil
      for _,door in ipairs(grid.doors or {}) do if door.id==o.id then d = door end end
      if not d then return 'object '..o.id..': the grid has no such door' end
    end
  end
  for _,t in ipairs(m.tokens or {}) do
    -- A token may sit on terrain no figure can enter when it says so, or when the grid's point there does (onTerrain).
    local placed = t.onTerrain
    for _,p in ipairs(grid.points or {}) do if p.at==t.at and p.onTerrain then placed = true end end
    if t.at and not onGrid(grid, t.at) and not placed then return 'token '..t.id..': '..tostring(t.at)..' is not a square on the grid' end
  end
  for _,f in ipairs(m.figures or {}) do
    if f.at and not onGrid(grid, f.at) then return 'mission figure '..f.id..': '..tostring(f.at)..' is not a square a figure can stand on' end
  end
  for hero,at in pairs(m.setup.heroStarts or {}) do
    if not onGrid(grid, at) then return 'hero '..hero..' starts at '..tostring(at)..', not a square a figure can stand on' end
  end
  for i,d in ipairs(m.setup.deal or {}) do
    for _,at in ipairs(d.spaces or {}) do if not onGrid(grid, at) then return 'setup deal '..i..': '..tostring(at)..' is not a square on the grid' end end
  end
  for _,p in ipairs(m.map.points or {}) do
    local g = gridPoint(grid, p.id)
    if p.kind=='entrance' then for _,q in ipairs(grid.points or {}) do if q.kind=='entrance' and (q.id==nil or q.id==p.id or p.id=='entrance') then g = q end end end
    if not g or g.at~=p.at then return 'point '..p.id..': not at '..tostring(p.at)..' on the grid' end
  end
  for _,name in ipairs(m.map.areas or {}) do
    if not (grid.areas and grid.areas[name]) then return 'area '..name..': not on the grid' end
  end
  for group,list in pairs(m.setup.positions or {}) do
    for _,g in ipairs(M.positionGroups(list)) do
      for _,at in ipairs(g) do if not onGrid(grid, at) then return 'starting square '..tostring(at)..' of '..group..' is not a square a figure can stand on' end end
    end
  end
  return nil
end

function M.validate(m, units, grid)
  if type(m)~='table' then return 'not a mission' end
  for _,k in ipairs({'id', 'name', 'trust', 'source', 'setup', 'map', 'rules', 'events', 'endings', 'story'}) do
    if m[k]==nil then return 'missing '..k end
  end
  local s = m.setup
  for _,k in ipairs({'threat', 'round', 'threatLevel', 'initial', 'reserved', 'open', 'heroes'}) do
    if s[k]==nil then return 'setup is missing '..k end
  end
  local known = units and M.unitIds(units)
  if known then
    for _,part in ipairs({'initial', 'reserved'}) do
      local why = each(s[part], function(g) if not known[g] then return part..' group '..tostring(g)..' is not a known unit' end end)
      if why then return why end
    end
    local why = each(m.figures, function(f) if f.unit and not known[f.unit] then return 'mission figure '..f.id..': '..f.unit..' is not a known unit' end end)
    if why then return why end
  end
  local n = names(m)
  local seen = {}
  local why = each(m.rules, function(r, i)
    if not r.id or not r.text then return 'rule '..i..': needs an id and a text' end
    local fieldWhy = (function()
      local tokensList = type(r.carrying)=='table' and r.carrying or (r.carrying and {r.carrying}) or {}
      for _,t in ipairs(tokensList) do if not n.tokens[t] then return 'rule '..r.id..': carrying names no token '..tostring(t) end end
      if r.opens then
        local doors = {}
        if type(r.opens)=='string' then doors = {r.opens} else for k,v in pairs(r.opens) do doors[#doors+1] = v end end
        for _,d in ipairs(doors) do if not n.doors[d] then return 'rule '..r.id..': opens names no door '..tostring(d) end end
      end
      for _,k in ipairs({'unless', 'keepIf', 'if'}) do
        if r[k] then local why = checkPredicate(r[k], n, 'rule '..r.id..' '..k); if why then return why end end
      end
      -- defencePer, allow and bonus go to the tactics engine as they are (IATactics.addObject, s.allow, addBonus).
      if r.defencePer and (type(r.defencePer)~='table' or not (r.defencePer.die=='black' or r.defencePer.die=='white')
          or not (r.defencePer.side=='rebel' or r.defencePer.side=='imperial')) then
        return 'rule '..r.id..': defencePer needs a side (rebel or imperial) and a die (black or white)' end
      if r.block~=nil and type(r.block)~='number' then return 'rule '..r.id..': block must be a number' end
      if type(r.except)=='table' and not n.tokens[r.except.carrier or ''] then return 'rule '..r.id..': except carrier names no token' end
      for k,v in pairs(r.allow or {}) do
        local ok = type(v)=='boolean'
        if type(v)=='table' then
          if v.carrier~=nil then ok = n.tokens[v.carrier]~=nil
          elseif v.figures~=nil then
            ok = type(v.figures)=='table' and next(v.figures)~=nil
            for id,on in pairs(type(v.figures)=='table' and v.figures or {}) do if type(id)~='string' or on~=true then ok = false end end
          else
            ok = next(v)~=nil
            for side,on in pairs(v) do if not ((side=='rebel' or side=='imperial') and type(on)=='boolean') then ok = false end end
          end
        end
        if not ok then return 'rule '..r.id..': allow '..tostring(k)..' must be true, false, a side table ({imperial=false}), {figures={id=true}} or {carrier=token}' end
      end
      if r.bonus~=nil then
        local b = r.bonus
        local ok = type(b)=='table' and type(b.target)=='string'
        local any = false
        for k,v in pairs(type(b)=='table' and b or {}) do
          if k=='damage' or k=='accuracy' or k=='surge' or k=='pierce' then any = true; if type(v)~='number' then ok = false end
          elseif not (k=='target' or k=='side' or k=='attacker' or k=='unless') then ok = false end
        end
        if not (ok and any) then return 'rule '..r.id..': bonus needs a target and damage, accuracy, surge or pierce (as IATactics.addBonus takes them)' end
      end
    end)()
    if fieldWhy then return fieldWhy end
    if r.kind then
      local need = M.RULES[r.kind]
      if not need then return 'rule '..r.id..': unknown kind '..tostring(r.kind) end
      for _,f in ipairs(need) do if r[f]==nil then return 'rule '..r.id..': '..r.kind..' needs '..f end end
    end
    -- An interact rule's effects: what the interaction does once it is done (Captured's teleport).
    if r.effects then
      if r.kind~='interact' then return 'rule '..r.id..': effects are for an interact rule' end
      local why = checkEffects(m, n, r.effects, 'rule '..r.id, {})
      if why then return why end
    end
    -- An interact rule's options: what the interacting side may then do, one of them (The Source's captured officer).
    if r.options then
      if r.kind~='interact' or #r.options<2 then return 'rule '..r.id..': options are for an interact rule, two at least' end
      local why = each(r.options, function(o, j)
        if not o.id or not o.text then return 'rule '..r.id..' option '..j..': needs an id and a text' end
        return checkEffects(m, n, o.effects, 'rule '..r.id..' option '..o.id, {})
      end)
      if why then return why end
    end
    if seen[r.id] then return 'two rules called '..r.id end
    seen[r.id] = true
  end)
  if why then return why end
  why = each(m.figures, function(f, i)
    if not f.id or not f.name or not (SIDES[f.side] or f.side=='neutral') then return 'mission figure '..i..': needs an id, a name and a side' end
    if not f.unit and type(f.stats)~='table' then return 'mission figure '..f.id..': needs a unit or its own stats' end
    for k,v in pairs(f.mods or {}) do if not amountOk(v) then return 'mission figure '..f.id..': '..k..' must be a number or {threatLevel=}' end end
  end)
  if why then return why end
  local deployed = {}
  why = checkEffects(m, n, s.effects, 'setup', deployed)
  if why then return why end
  why = each(s.deal, function(d, i)
    local at = 'setup deal '..i
    if type(d.tokens)~='table' or #d.tokens==0 then return at..': needs tokens' end
    for _,t in ipairs(d.tokens) do if not n.tokens[t] then return at..': no token '..tostring(t) end end
    if d.spaces and #d.spaces~=#d.tokens then return at..': '..#d.tokens..' tokens for '..#d.spaces..' spaces' end
    if d.under and #d.under~=#d.tokens then return at..': '..#d.tokens..' tokens for '..#d.under..' figures' end
    if d.colours and #d.colours~=#d.tokens then return at..': '..#d.tokens..' tokens for '..#d.colours..' colours' end
    if not d.spaces and not d.under and not d.colours then return at..': deal onto spaces, under figures or colours' end
  end)
  if why then return why end
  why = each(m.events, function(e, i)
    local at = 'event '..tostring(e.id or i)
    if not e.id or not e.text then return at..': needs an id and a text' end
    if seen[e.id] then return 'two entries called '..e.id end
    seen[e.id] = true
    return checkCondition(e.when, n, at) or checkEffects(m, n, e.effects, at, deployed)
  end)
  if why then return why end
  local winners = {}
  why = each(m.endings, function(e, i)
    local at = 'ending '..tostring(e.id or i)
    if not e.id or not (SIDES[e.winner] or (e.winner=='none' and m.scored)) then return at..': needs an id and a winner' end
    winners[e.winner] = true
    return checkCondition(e.when, n, at) or checkEffects(m, n, e.effects, at, deployed)
  end)
  if why then return why end
  if not (winners.rebel and winners.imperial) and not m.scored then return 'needs an ending for each side' end
  why = checkEffects(m, n, m.rewards, 'rewards', deployed)
  if why then return why end
  -- A hidden ending is one the players learn of from an event (Last Stand's Vader arrives with End of the Line), so
  -- some effect must reveal it. A rule an event switches on is the games master's until then, so it starts off.
  for _,e in ipairs(m.endings or {}) do
    if e.hidden~=nil and e.hidden~=true then return 'ending '..e.id..': hidden is true or left out' end
    if e.hidden and not n.revealed[e.id] then return 'ending '..e.id..' is hidden, but no event reveals it (revealEnding)' end
  end
  for _,r in ipairs(m.rules or {}) do
    if n.enabled[r.id] and r.active~=false and not n.disabled[r.id] then
      return 'rule '..r.id..': an event switches it on, so it starts with active=false' end
  end
  if s.threatGain and not amountOk(s.threatGain) then return 'setup.threatGain must be a number or {threatLevel=}' end
  if known then
    for group,list in pairs(s.positions or {}) do
      local u = units[group]
      if not known[group] then return 'starting squares for '..group..', which is not a known unit' end
      local groups, inInitial = M.positionGroups(list), 0
      for _,g in ipairs(s.initial) do if g==group then inInitial = inInitial+1 end end
      if #groups>inInitial then return group..' has starting squares for '..#groups..' groups but '..inInitial..' in the initial list' end
      for _,g in ipairs(groups) do
        if u and #g~=(u.figures or 1) then return group..' needs '..(u.figures or 1)..' starting squares, one for each figure' end
      end
    end
  end
  if grid then
    why = checkGrid(m, grid)
    if why then return why end
    local function places(list, at)
      return each(list, function(e, i)
        if e.kind=='deploy' then
          for _,id in ipairs(e.to.points or (e.to.point and {e.to.point}) or {}) do
            local p = gridPoint(grid, id)
            if not p or p.kind~='deployment' then return at..' effect '..i..': no deployment point '..tostring(id)..' on the grid' end
          end
          if e.to.area and not (grid.areas and grid.areas[e.to.area]) then return at..' effect '..i..': no area '..e.to.area..' on the grid' end
        end
        if e.kind=='choose' then return each(e.options, function(o) return places(o.effects, at..' option '..o.id) end) end
      end)
    end
    why = each(m.events, function(e) return places(e.effects, 'event '..e.id) end)
    if why then return why end
  end
  return checkText(m, m.id)
end

-- The squares a deploy effect's destination allows on the grid: a named point's square, any of several points, or
-- every square of an area. Squares are 'x,y' strings in the grid's order.
function M.squaresFor(m, to, grid)
  local out = {}
  for _,id in ipairs(to.points or (to.point and {to.point}) or {}) do
    local p = gridPoint(grid, id)
    if p then out[#out+1] = p.at end
  end
  if to.area and grid.areas and grid.areas[to.area] then for _,at in ipairs(grid.areas[to.area]) do out[#out+1] = at end end
  return out
end

function M.rule(m, id) for _,r in ipairs(m.rules) do if r.id==id then return r end end end

-- Tracking ---------------------------------------------------------------------------------------------------------
function M.new(m, opts)
  opts = opts or {}
  local ms = {mission=m, history={}, fired={}, over=false, round=m.setup.round or 1,
    threatLevel=opts.threatLevel or m.setup.threatLevel, heroes=opts.heroes or 4, counters={},
    activations=opts.activations or ((opts.heroes or 4)==2 and 2 or 1), flags={}, tokens={}, doors={}, points={},
    rules={}, health={}, pending={}, chosen={}, nextRef=0, grid=opts.grid, table=opts.table}
  ms.limits = {}
  for k,v in pairs(m.counters or {}) do
    if type(v)=='table' and v.start~=nil then ms.counters[k] = M.amount(ms, v.start); ms.limits[k] = {max=v.max, min=v.min}
    else ms.counters[k] = M.amount(ms, v) end
  end
  for k,v in pairs(m.flags or {}) do ms.flags[k] = v end
  for _,t in ipairs(m.tokens or {}) do ms.tokens[t.id] = {side=t.side, colour=t.colour, revealed=not t.facedown, at=t.at} end
  for _,o in ipairs(m.map.objects or {}) do
    if o.kind=='door' then ms.doors[o.id] = {open=o.open==true, locked=o.locked}
    elseif not ms.tokens[o.id] then ms.tokens[o.id] = {kind=o.kind, colour=o.colour, at=o.at} end
  end
  for _,p in ipairs(m.map.points or {}) do ms.points[p.id] = p.active~=false end
  for _,r in ipairs(m.rules or {}) do ms.rules[r.id] = r.active~=false end
  ms.revealed = {}
  return ms
end

local function live(ms, e) return e.hidden~=true or ms.revealed[e.id]==true end

function M.endings(ms)
  local out = {}
  for _,e in ipairs(ms.mission.endings) do if live(ms, e) then out[#out+1] = e end end
  return out
end

function M.amount(ms, v, ctx)
  if type(v)=='table' and v.threatLevel then return v.threatLevel*(ms.threatLevel or 0)+(v.plus or 0) end
  if type(v)=='table' and v.heroes then return v.heroes*(ms.heroes or 0)+(v.plus or 0) end
  if type(v)=='table' and v.activations then return v.activations*(ms.activations or 1)+(v.plus or 0) end
  if type(v)=='table' and v.rolled then local r = ctx and ctx.rolled; return r and r[v.rolled] end
  if type(v)=='table' and v.fact then local f = ctx and ctx.fact; return f and f[v.fact] end
  if type(v)=='table' and v.counter then
    local c = ms.counters[v.counter] or 0
    if v.of then c = v.of-c end
    return math.floor(c/(v.per or 1))*(v.times or 1)
  end
  return v
end

-- Where a square-named thing is: a token, a mission object or figure, or a point on the grid.
local function squareOf(ms, id)
  for _,t in ipairs(ms.mission.tokens or {}) do if t.id==id and t.at then return (ms.tokens[id] and ms.tokens[id].at) or t.at end end
  for _,o in ipairs(ms.mission.map.objects or {}) do if o.id==id and type(o.at)=='string' then return o.at end end
  for _,p in ipairs(ms.mission.map.points or {}) do if p.id==id and p.at then return p.at end end
  for _,p in ipairs((ms.grid or {}).points or {}) do if p.id==id and p.at then return p.at end end
  return nil
end

-- Spaces from figure fid to target (a figure, an object of the tactics state, or anything with a square), counted
-- as the tactics engine counts them. 'self' is the fact's figure, 'target' the fact's target.
local function distanceTo(ms, fid, target, fact)
  local s, T = ms.table, IATactics
  if target=='self' then target = fact and fact.figure end
  if target=='target' then target = fact and fact.target end
  if target==nil then return nil end
  if s.figures[target] or (s.objects and s.objects[target]) then return T.distance(s, fid, target) end
  local at = squareOf(ms, target)
  if not at then return nil end
  local x, y = at:match('^(%d+),(%d+)$')
  s.objects = s.objects or {}
  local probe = '__mission-probe'
  s.objects[probe] = {id=probe, x=tonumber(x), y=tonumber(y), w=1, h=1}
  local ok, d = pcall(T.distance, s, fid, probe)
  s.objects[probe] = nil
  return ok and d or nil
end

-- How many figures on the table match q. Needs the tactics state (IAMission.attach); nil without it.
function M.countFigures(ms, q, fact)
  local s, T = ms.table, IATactics
  if not s or not T then return nil end
  local area = nil
  if q.area then
    area = {}
    for _,at in ipairs(((ms.grid or {}).areas or {})[q.area] or {}) do area[at] = true end
  end
  local n = 0
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive and (q.side==nil or f.side==q.side) and (not q.healthy or not f.wounded)
      and (not q.self or (fact and fact.figure==id))
      and (q.figure==nil or q.figure==id or (type(q.figure)=='table' and has(q.figure, id))) then
      local ok = true
      if area then
        ok = false
        for _,sq in ipairs(T.squaresOf(f)) do if area[sq[1]..','..sq[2]] then ok = true end end
      end
      if ok and q.near then
        local d = distanceTo(ms, id, q.near.target, fact)
        ok = d~=nil and d<=q.near.spaces
      end
      if ok then n = n+1 end
    end
  end
  return n
end

-- Give the tracker the tactics state (and the grid) so that figures predicates can look at the table.
function M.attach(ms, s, grid)
  ms.table = s
  if grid then ms.grid = grid end
end

function M.holds(ms, p, fact)
  if p==nil then return true end
  if p.all then for _,x in ipairs(p.all) do if not M.holds(ms, x, fact) then return false end end return true end
  if p.any then for _,x in ipairs(p.any) do if M.holds(ms, x, fact) then return true end end return false end
  if p['not'] then return not M.holds(ms, p['not'], fact) end
  if p.figures then
    local n = M.countFigures(ms, p.figures, fact)
    if n==nil then return false end
    if p.atLeast==nil and p.atMost==nil and p.equals==nil then return n>=1 end
    if p.atLeast and n<p.atLeast then return false end
    if p.atMost and n>p.atMost then return false end
    if p.equals and n~=p.equals then return false end
    return true
  end
  if p.fired then return (ms.fired[p.fired] or 0)>0 end
  if p.notFired then return (ms.fired[p.notFired] or 0)==0 end
  if p.flag then return ms.flags[p.flag]==true end
  if p.notFlag then return ms.flags[p.notFlag]~=true end
  if p.counter then
    local v = ms.counters[p.counter] or 0
    if p.atLeast and v<M.amount(ms, p.atLeast) then return false end
    if p.atMost and v>M.amount(ms, p.atMost) then return false end
    if p.equals and v~=M.amount(ms, p.equals) then return false end
    return true
  end
  if p.roundAtMost then return ms.round<=p.roundAtMost end
  if p.roundAtLeast then return ms.round>=p.roundAtLeast end
  if p.tokenSide then local t = ms.tokens[p.tokenSide]; return t~=nil and t.side==p.side end
  if p.tokenRevealed then local t = ms.tokens[p.tokenRevealed]; return t~=nil and t.revealed==true end
  if p.doorOpen then local d = ms.doors[p.doorOpen]; return d~=nil and d.open==true end
  return false
end

local function matches(c, fact)
  for k,v in pairs(c.match or {}) do
    if type(v)=='table' then if not has(v, fact[k]) then return false end
    elseif fact[k]~=v then return false end
  end
  return true
end

-- Does condition c hold, given the fact just reported and everything before it? fact is nil for a state check.
local function holds(ms, c, fact)
  if c.any then for _,x in ipairs(c.any) do if holds(ms, x, fact) then return true end end return false end
  if c.state then return M.holds(ms, c.state, fact) end
  if not fact or fact.on~=c.on then return false end
  if c.door and c.door~=fact.door then return false end
  if c.object and c.object~=fact.object then return false end
  if not matches(c, fact) then return false end
  if c.round and c.round~=fact.round then return false end
  if c.rounds and not has(c.rounds, fact.round) then return false end
  if c.fromRound and (fact.round or 0)<c.fromRound then return false end
  if c.toRound and (fact.round or 0)>c.toRound then return false end
  if c.sameRoundAs then
    local ok = false
    for _,h in ipairs(ms.history) do
      if h.round==fact.round and h~=fact and holds(ms, c.sameRoundAs, h) then ok = true end
    end
    if not ok then return false end
  end
  if c.all then -- every object of a kind destroyed (or secured)
    local done = {}
    for _,h in ipairs(ms.history) do if h.on==fact.on then done[h.object or h.target] = true end end
    for _,o in ipairs(ms.mission.map.objects or {}) do if o.kind==c.all and not done[o.id] then return false end end
    for _,t in ipairs(ms.mission.tokens or {}) do if t.kind==c.all and not done[t.id] then return false end end
  end
  if c.count then
    local n = 0
    for _,h in ipairs(ms.history) do if h.on==c.on and matches(c, h) then n = n+1 end end
    if n~=c.count then return false end
  end
  if c.total then -- the matching facts' amounts add up to the total with this fact, and did not before it
    local sum = 0
    for _,h in ipairs(ms.history) do if h.on==c.on and matches(c, h) then sum = sum+(h.amount or 0) end end
    local need = M.amount(ms, c.total)
    if sum<need or sum-(fact.amount or 0)>=need then return false end
  end
  if c['if'] and not M.holds(ms, c['if'], fact) then return false end
  return true
end

local fire = nil -- forward

-- Apply the state effects of a list, keep the table effects, and note the choices; returns the effects that apply.
local function clamp(ms, name)
  local l = ms.limits[name]
  if l and l.max and ms.counters[name]>l.max then ms.counters[name] = l.max end
  if l and l.min and ms.counters[name]<l.min then ms.counters[name] = l.min end
end
local function closeOne(d, e)
  if d.destroyed and not e.restore then return end
  d.open = false; d.destroyed = nil
  if e.locked then d.locked = e.locked end
end

local function apply(ms, list, out, where, fact, given)
  local applied = {}
  local ctx = {fact=fact, rolled=given and given.rolled}
  for i,e in ipairs(list or {}) do
    if e['if']==nil or M.holds(ms, e['if'], fact) then
      local k = e.kind
      if k=='setCounter' then ms.counters[e.counter] = M.amount(ms, e.value, ctx) or ms.counters[e.counter]; clamp(ms, e.counter)
      elseif k=='addCounter' then ms.counters[e.counter] = (ms.counters[e.counter] or 0)+(M.amount(ms, e.by, ctx) or 0); clamp(ms, e.counter)
      elseif k=='setFlag' then ms.flags[e.flag] = e.value~=false
      elseif k=='revealToken' then ms.tokens[e.token].revealed = true
      elseif k=='flipTokens' then
        for id,t in pairs(ms.tokens) do
          if (e.colour==nil or t.colour==e.colour) and (e.side==nil or t.side==e.side) then t.side = e.to end
        end
      elseif k=='removeToken' then ms.tokens[e.token].removed = true
      elseif k=='placeToken' then ms.tokens[e.token].removed = nil; ms.tokens[e.token].at = e.at or ms.tokens[e.token].at
      elseif k=='activatePoint' then ms.points[e.point] = true
      elseif k=='deactivatePoint' then ms.points[e.point] = false
      elseif k=='openDoor' or k=='removeDoor' then
        -- a door named by where it is (door={near=}) is the table's to find; the doorOpened fact keeps the state
        if ms.doors[e.door] then ms.doors[e.door].open = true end
      elseif k=='openAllDoors' then for _,d in pairs(ms.doors) do d.open = true end
      elseif k=='closeDoor' then closeOne(ms.doors[e.door], e)
      elseif k=='closeAllDoors' then for _,d in pairs(ms.doors) do closeOne(d, e) end
      elseif k=='lockDoor' then ms.doors[e.door].locked = e.to or 'all'
      elseif k=='unlockDoor' then ms.doors[e.door].locked = nil
      elseif k=='setHealth' or k=='attackable' then ms.health[e.target] = M.amount(ms, e.health)
      elseif k=='enableRule' then ms.rules[e.rule] = true
      elseif k=='disableRule' then ms.rules[e.rule] = false
      elseif k=='revealEnding' and not ms.revealed[e.ending] then
        ms.revealed[e.ending] = true
        for _,x in ipairs(ms.mission.endings) do
          if x.id==e.ending then out.revealed = out.revealed or {}; out.revealed[#out.revealed+1] = {id=x.id, winner=x.winner, text=x.text} end
        end
      end
      applied[#applied+1] = e
      if k=='choose' then
        ms.nextRef = ms.nextRef+1
        local ref = where..':'..i..':'..ms.nextRef
        local options = {}
        for _,o in ipairs(e.options) do
          local key = where..':'..i
          if not (e.once and ms.chosen[key] and ms.chosen[key][o.id]) then options[#options+1] = o end
        end
        ms.pending[ref] = {effect=e, key=where..':'..i, fact=fact}
        out.choices[#out.choices+1] = {ref=ref, by=e.by, options=options, text=e.text}
      elseif k=='trigger' then
        local ev = nil
        for _,x in ipairs(ms.mission.events) do if x.id==e.event then ev = x end end
        if ev and (ev.repeating or (ms.fired[ev.id] or 0)==0) then fire(ms, ev, out, fact) end
      elseif k=='endMission' then
        for _,x in ipairs(ms.mission.endings) do if x.id==e.ending then out.forcedEnding = x end end
      end
    end
  end
  return applied
end

fire = function(ms, e, out, fact)
  ms.fired[e.id] = (ms.fired[e.id] or 0)+1
  local entry = {id=e.id, text=e.text}
  out.events[#out.events+1] = entry
  entry.effects = apply(ms, e.effects, out, e.id, fact)
end

local function canFire(ms, e)
  local n = ms.fired[e.id] or 0
  if e.repeating then return e.limit==nil or n<e.limit end
  return n==0
end

local function finish(ms, out, ending, fact)
  ms.over = true
  ms.fired[ending.id] = (ms.fired[ending.id] or 0)+1
  local effects = apply(ms, ending.effects, out, ending.id, fact)
  local rewards = apply(ms, ms.mission.rewards, out, 'rewards', fact)
  out.ending = {id=ending.id, winner=ending.winner, text=ending.text, effects=effects, rewards=rewards}
end

-- Fire events for the fact (or a state check when fact is nil), then state-only events until nothing changes, then
-- the endings.
local function settle(ms, fact, out)
  if fact then
    for _,e in ipairs(ms.mission.events) do
      if canFire(ms, e) and not e.when.state and holds(ms, e.when, fact) then fire(ms, e, out, fact) end
    end
  end
  for _=1,20 do
    local any = false
    for _,e in ipairs(ms.mission.events) do
      if canFire(ms, e) and e.when.state and not e.repeating and holds(ms, e.when, nil) then fire(ms, e, out, fact); any = true end
    end
    if not any then break end
  end
  if out.forcedEnding then finish(ms, out, out.forcedEnding, fact); out.forcedEnding = nil; return out end
  local held = {}
  for _,e in ipairs(ms.mission.endings) do
    -- A hidden ending cannot happen before it is revealed; once live, its condition reads the whole mission.
    if live(ms, e) and holds(ms, e.when, fact) then held[#held+1] = e end
  end
  if #held==1 then finish(ms, out, held[1], fact)
  elseif #held>1 then
    ms.over = true; ms.tie = held
    local ids = {}
    for i,e in ipairs(held) do ids[i] = e.id end
    out.tie = {by=ms.mission.tieBreak or 'imperial', endings=ids}
  end
  return out
end

-- Start the mission: deal the setup's tokens and apply its effects. opts.random(n) returns 1 to n for random deals
-- (math.random when left out). Returns {events={}, choices=, effects=, dealt={[token]=square or figure}}.
function M.start(ms, opts)
  opts = opts or {}
  local random = opts.random or math.random
  local out = {events={}, choices={}, dealt={}}
  for _,d in ipairs(ms.mission.setup.deal or {}) do
    local places = {}
    for i,v in ipairs(d.spaces or d.under or d.colours) do places[i] = v end
    if d.random~=false then
      for i=#places,2,-1 do local j = random(i); places[i], places[j] = places[j], places[i] end
    end
    for i,t in ipairs(d.tokens) do
      out.dealt[t] = places[i]
      if d.spaces then ms.tokens[t].at = places[i] elseif d.under then ms.tokens[t].holder = places[i] else ms.tokens[t].colour = places[i] end
    end
  end
  out.effects = apply(ms, ms.mission.setup.effects, out, 'setup', nil)
  return out
end

function M.notify(ms, fact)
  local out = {events={}, choices={}}
  if ms.over then return out end
  if fact.round then ms.round = fact.round end
  -- doors opened, closed or destroyed at the table (a destroyed door counts as opened: Rules Reference)
  local door = fact.door or (fact.on=='destroyed' and ms.doors[fact.object or ''] and fact.object)
  if door and ms.doors[door] then
    if fact.on=='doorOpened' then ms.doors[door].open = true
    elseif fact.on=='destroyed' then ms.doors[door].open = true; ms.doors[door].destroyed = true
    elseif fact.on=='doorClosed' then ms.doors[door].open = false end
  end
  ms.history[#ms.history+1] = fact
  return settle(ms, fact, out)
end

function M.choose(ms, ref, optionId)
  local out = {events={}, choices={}}
  local p = ms.pending[ref]
  if not p then return nil, 'no such choice' end
  local option = nil
  for _,o in ipairs(p.effect.options) do if o.id==optionId then option = o end end
  if not option then return nil, 'no such option' end
  if p.effect.once and ms.chosen[p.key] and ms.chosen[p.key][optionId] then return nil, 'that option was used already' end
  ms.pending[ref] = nil
  ms.chosen[p.key] = ms.chosen[p.key] or {}
  ms.chosen[p.key][optionId] = true
  out.effects = apply(ms, option.effects, out, ref, p.fact)
  if ms.over then return out end
  return settle(ms, nil, out)
end

-- Effects nested in an effect the table carries out (a test's pass or fail, a roll's effects): their state effects
-- applied as an event's would be, choices noted, then the state settled. ctx.rolled holds what the roll showed, for
-- {rolled=} amounts. Returns the shape of notify, with effects= the effects that applied (for the table to carry out).
function M.applyEffects(ms, list, where, fact, ctx)
  local out = {events={}, choices={}}
  if ms.over then out.effects = {} return out end
  out.effects = apply(ms, list, out, where or 'nested', fact, ctx)
  if ms.over then return out end
  return settle(ms, nil, out)
end

function M.endWith(ms, id)
  local out = {events={}, choices={}}
  for _,e in ipairs(ms.tie or {}) do if e.id==id then ms.tie = nil; finish(ms, out, e); return out end end
  return nil, 'that ending is not one of those that held'
end
