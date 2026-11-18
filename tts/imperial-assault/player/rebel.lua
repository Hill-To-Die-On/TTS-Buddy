-- The Rebel Buddy for Imperial Assault: Buddy playing one hero (or more) beside people, as a teammate. Pure Lua 5.2 with
-- no Tabletop Simulator calls. Needs the tactics, IAEval, IAView and IAImperial loaded first (player/files.json).
--
-- IARebel.choose(rv, settings) -> result, reason
--   rv is the redacted Rebel view, IAView.rebel(state, tracker, opts): a copy holding only what the Rebels may know
--   (rv.state is a copy of the tactics state). The player is never handed the live state or the tracker. opts:
--     own = {heroId, ...}       the heroes this Buddy plays (all Rebel heroes when left out)
--     partners = {heroId, ...}  the heroes people play (every other Rebel hero when left out)
--     declined = {[key]=true}   proposals the person has said no to, so they are not proposed again
--     mustAct = true            at a choice of which hero activates, don't wait for the others
--     legal                     the legal choices from the live state (IATactics.legal of the copy when left out)
--     revealed                  the events revealed so far, {id=, text=}
--     team                      the Rebel team plan, a copy (IARebelPlan.team, strategy S4): each of its own pieces'
--                               intent adds IASituation.steer's term to the scores below (nearer the intent's place,
--                               working its objective, damage on its target, near the piece it screens). Without it,
--                               or for IARebelBot, the scores are today's.
--   (Deprecated, until the table agent switches: IARebel.choose(s, tracker, view, settings), which builds the redacted
--   view from them first and decides from that alone.)
--   result is one of:
--     a choice from view.legal  its own hero's move, decided by itself; reason is one line saying why
--     {type='propose', about='hero', hero=, choice=, text=, reason=}
--                               a choice that moves or uses another player's hero: put it to that player as a yes or
--                               no; on yes act with result.choice, on no ask again with its key in view.declined
--     {type='wait', reason=}    at a choice of which hero activates: let another player's hero go first (none of its own
--                               is ready, or a person's hero is better placed for the objective)
-- IARebel.concerns(s) -> the hero (figure id) the choice now is about, or nil when the Rebels choose who activates.
-- IARebel.stage(cards, sv, settings) -> result, reason, for the stage between missions. sv is the redacted stage view,
--   IAView.stage(campaign, cards, record, {own=, declined=, choices=}): the campaign's Rebel view and the legal Rebel
--   choices, copied. Its own hero's class cards it buys itself; anything spending the shared credits, the next mission
--   and ending the stage are proposals ({type='propose', about='credits'|'mission'|'stage', choice=}).
--   (Deprecated: IARebel.stage(cards, {record=, own=, declined=}, choices, settings), which copies them the same way.)
-- IARebel.question(s, tracker, view, ask) / IARebel.answer(q, letter): a mission's choice that falls to the Rebels, as
--   a lettered question (the first option is the scripted answer).
-- IARebel.DEFAULTS are its weights by name, like IAImperial.DEFAULTS; IARebel.settings(t) merges and checks them.
-- IARebelBot is the same player with no teammate manners (view.script): it plays whatever heroes it is given, never
-- proposes and never waits. It stands in for the person in tests and benchmarks, and plays every hero in the old ones.
-- It reads only the Rebel view: never the Empire's reserves, unrevealed events, agenda or class cards in hand.
IARebel = IARebel or {}
local R = IARebel
local T, E = IATactics, IAEval
local key = T.key

R.DEFAULTS = {
  objective = 8,      -- each point of damage to an objective
  destroy = 40,       -- destroying an objective
  damage = 2,         -- each point of damage to an Imperial figure, per threat it is worth over its health
  kill = 2,           -- defeating an Imperial figure, per threat it is worth
  blocker = 15,       -- more for defeating a figure standing in a doorway the heroes need
  guardKill = 6,      -- more for defeating a figure that guards an objective (it gives the objective a block)
  approach = 2.5,     -- each space nearer an objective (or the door in front of it)
  door = 40,          -- opening a door with an objective behind it
  rest = 3,           -- resting, per strain recovered (and more for damage healed when badly hurt)
  strainCost = 1.5,   -- each strain spent on moving or abilities
  danger = 0.35,      -- how much the Imperial figures' expected attacks on the hero where it stands count
  wounded = 12,       -- a hero being wounded (or withdrawn), as the danger counts it
  candidates = 8,     -- squares looked at closely for each move
  -- Teammate manners (not used by IARebelBot):
  cover = 3,          -- more for hitting an Imperial figure that threatens a person's hero (more when that hero is hurt)
  shareOut = 4,       -- spaces added to the objective a person's hero is nearer, so the Buddy takes another
  leave = 25,         -- less for attacking the objective a person's hero is better placed for, while it still may act
  blockPartner = 4,   -- standing on the way a person's hero would walk to its objective
  yieldBy = 2,        -- wait for a person whose hero is this many spaces nearer an objective than any of the Buddy's
  friendlyFire = 4,   -- each point of Blast damage to a person's hero
  heal = 3,           -- each point of damage healed on a person's hero (abilities that heal another hero)
  protect = 2,        -- standing next to a hurt person's hero with an ability that adds block to neighbours
  -- Every kind of Rebel objective (read from the mission's endings and standing rules):
  interactGoal = 40,  -- interacting with an objective (a terminal to slice, a token to take, a door a rule opens)
  hunt = 15,          -- more for defeating a figure a Rebel ending names
  surviveDanger = 2,  -- how much more the danger counts when holding out is the Rebels' way to win
  -- The clock: when the Empire wins at the end of a round, the objectives count more as that round nears (up to
  -- 1+hurry times in the last round), and fighting a figure that neither stands in the way nor could wound a hero
  -- counts that much less while the hero has an objective it can work on.
  hurry = 2,
  hurtFloor = 0.1,    -- expected damage below which a figure can't usefully attack an objective (a 5-block door)
  noHarm = 6,         -- spaces added to an objective the figure can't hurt, so it goes where it can help
  woundRisk = 0.6,    -- a hero is at risk when everything in reach would expect to deal this share of its health left
  hurryMove = 1,      -- how much of the clock's weight walking to an objective takes (against the danger on the way)
  hurryCurve = 1,     -- the clock's shape: 1 grows evenly over the mission, 2 stays low early and climbs at the end
  hurryInteract = 1,  -- how much of the clock's weight interactions and opening doors take
}
local WHOLE = {candidates=true, yieldBy=true}

function R.settings(t)
  local out = {}
  for k,v in pairs(R.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if R.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.candidates<1 then return nil, 'candidates must be at least 1' end
  return out
end

-- Whose choice is it? -------------------------------------------------------------------------------------------
function R.concerns(s)
  local p = s.pending
  if p then
    if p.kind=='attack' then return p.stage=='defenceRerolls' and p.target or p.attacker end
    if p.kind=='push' then return p.by end
    return p.figure or p.by
  end
  local a = s.active
  if a then return a.figure or a.group end
  return nil
end

local function nameOf(s, id)
  local f = T.thing(s, id)
  return f and f.unit and f.unit.name or (T.UNITS[id] and T.UNITS[id].name) or tostring(id)
end

-- The decision's context ------------------------------------------------------------------------------------------
local function contextFor(s, view, set)
  local c = E.context(s)
  view = view or IAView.bare(s, 'rebel')
  c.view, c.set, c.script = view, set, view.script==true
  c.foes = E.living(s, 'imperial', false)
  c.targets = {}
  for _,id in ipairs((view.goals or {}).destroy or {}) do
    local o = T.thing(s, id)
    if o and o.alive then c.targets[#c.targets+1] = o end
  end
  -- A locked door the mission lets the Rebels attack is an objective too, while it stands; so is any other object a rule
  -- lets them attack (Drawn In's power stations): the mission made it attackable for a reason.
  local seenT = {}
  for _,o in ipairs(c.targets) do seenT[o.id] = true end
  for _,o in ipairs(E.objects(s)) do
    if (o.by=='rebel' or o.by=='any') and o.alive and not seenT[o.id] then c.targets[#c.targets+1] = o; seenT[o.id] = true end
  end
  -- The doors in the way, and the doorways an Imperial figure could block.
  c.doorway = {}
  c.closedDoors = {}
  local testable = {}
  for _,t in ipairs(s.tests or {}) do testable[t.target] = true end
  for id,door in pairs(s.map.doors) do
    local rule = s.allow[id]
    if type(rule)=='table' then rule = rule.rebel end
    if not s.doors[id].open and (rule~=false or testable[id]) then
      c.closedDoors[#c.closedDoors+1] = {id=id, door=door}
      for k in pairs(door.squares) do c.doorway[k] = true end
    end
  end
  -- Own heroes and the people's heroes.
  c.isOwn, c.isPartner = {}, {}
  local heroes = E.living(s, 'rebel')
  if view.own then for _,id in ipairs(view.own) do c.isOwn[id] = true end
  else for _,h in ipairs(heroes) do c.isOwn[h.id] = true end end
  c.partners = {}
  for _,h in ipairs(heroes) do
    if not c.isOwn[h.id] and T.isHero(h) then
      local listed = view.partners==nil
      for _,id in ipairs(view.partners or {}) do if id==h.id then listed = true end end
      if listed then c.isPartner[h.id] = true; c.partners[#c.partners+1] = h end
    end
  end
  if c.script then c.partners = {} end
  -- The team plan (strategy S4): each own piece's intent, from this seat's copy. The scripted person doesn't read it.
  c.intent = {}
  if type(view.team)=='table' and not c.script and IASituation and IASituation.steer then
    for _,i in ipairs(view.team.intents or {}) do if i.piece~=nil then c.intent[i.piece] = i end end
  end
  -- The other Rebel objectives the mission's endings and rules make: places to work at (interact, take, control, gather,
  -- escape), figures to hunt, and whether holding out wins.
  c.goals, c.hunt = {}, {}
  local function walk(cd, fn)
    if type(cd)~='table' then return end
    if cd.any then for _,x in ipairs(cd.any) do walk(x, fn) end end
    if type(cd.all)=='table' then for _,x in ipairs(cd.all) do walk(x, fn) end end
    if cd.on then fn(cd) end
  end
  -- Secret face-down tokens go by neutral names in the view ('hidden-1' ...): a rule naming tokens the view doesn't
  -- show by name (The Spice Job's keycard and decoys) means one of them, so every secret token stands for it.
  local secret = {}
  for tid in pairs(s.tokens or {}) do if type(tid)=='string' and tid:match('^hidden%-%d+$') then secret[#secret+1] = tid end end
  table.sort(secret)
  local function tokenSquares(target)
    local out = {}
    local list = type(target)=='table' and target or {target}
    if #secret>0 then
      local named = false
      for _,t in ipairs(list) do
        if type(t)=='string' and not t:find(' ') and s.tokens[t]==nil and s.figures[t]==nil and s.doors[t]==nil and not s.groups[t] and not T.UNITS[t] then
          local kindOrPoint = false
          for _,tk in pairs(s.tokens) do if tk.kind==t or tk.colour==t then kindOrPoint = true end end
          for _,q in ipairs(s.map.points or {}) do if q.id==t or (t=='entrance' and q.kind=='entrance') then kindOrPoint = true end end
          if not kindOrPoint then named = true end
        end
      end
      if named then
        local more = {}
        for _,t in ipairs(list) do more[#more+1] = t end
        for _,tid in ipairs(secret) do more[#more+1] = tid end
        list = more
        c.secretNamed = true
      end
    end
    for tid,tk in pairs(s.tokens or {}) do
      if tk.active~=false then
        local hit = false
        for _,t in ipairs(list) do
          if t==tid or t==tk.kind or (tk.colour and t==tk.colour) then hit = true
          elseif type(t)=='string' and t:find(' ') and tk.kind then
            -- words naming a token's colour, kind and side ('red open passageway': a red passage on its Rebel side)
            local words = {}
            for w in t:gmatch('%a+') do words[w] = true end
            local okColour = (tk.colour and words[tk.colour]) or not (words.red or words.blue or words.green or words.yellow)
            local okKind = false
            for w in pairs(words) do if tk.kind:sub(1, #w)==w or w:sub(1, #tk.kind)==tk.kind then okKind = true end end
            local okSide = (not words.open or tk.side=='rebel') and (not words.closed or tk.side=='imperial')
            if okColour and okKind and okSide then hit = true end
          end
        end
        if hit then out[#out+1] = {tk.x, tk.y, id=tid} end
      end
    end
    for _,q in ipairs(s.map.points or {}) do
      for _,t in ipairs(list) do
        if (q.id and t==q.id) or (t=='entrance' and q.kind=='entrance') then out[#out+1] = {q.x, q.y, id=q.id or 'entrance'} end
      end
    end
    -- closed doors a rule names (by id, or every door): the squares beside them
    for id,door in pairs(s.map.doors) do
      if not s.doors[id].open then
        for _,t in ipairs(list) do
          if t==id or t=='door' then
            for k in pairs(door.squares) do local x, y = T.parsePos(k); if s.map.squares[k] then out[#out+1] = {x, y, id=id} end end
            break
          end
        end
      end
    end
    -- figures a rule names (the AT-ST to plant on, the officer to lead): the squares next to them
    for _,fid in ipairs(s.order or {}) do
      local o = s.figures[fid]
      if o.alive and not o.incapacitated then
        for _,t in ipairs(list) do
          if t==fid or t==o.group or (o.unit and o.unit.id==t) then
            local seen = {}
            for _,sq in ipairs(T.squaresOf(o)) do
              for dx=-1,1 do for dy=-1,1 do
                local k = (sq[1]+dx)..','..(sq[2]+dy)
                if not seen[k] and s.map.squares[k] then seen[k] = true; out[#out+1] = {sq[1]+dx, sq[2]+dy, id=fid} end
              end end
            end
            break
          end
        end
      end
    end
    return out
  end
  c.tokenSquares = tokenSquares
  local ruleOn = view.ruleOn or {}
  for _,r in ipairs(view.rules or {}) do
    local on = ruleOn[r.id]
    if on==nil then on = r.active~=false end
    if on then
      if r.kind=='interact' and r.by~='imperial' then
        -- done once what it opens is open, or once each target was used to effect
        local opened = r.opens~=nil
        if r.opens then
          for _,d in pairs(type(r.opens)=='table' and r.opens or {r.opens}) do
            for _,dd in ipairs(type(d)=='table' and d or {d}) do if s.doors[dd] and not s.doors[dd].open then opened = false end end
          end
        end
        local squares = {}
        -- a terminal that opens a door counts again whenever that door is shut again (an alarm); others once used
        for _,sq in ipairs(tokenSquares(r.target)) do
          local useful = r.opens or not (view.done and view.done[sq.id])
          -- a terminal with a door of its own is worth working on only while that door is shut
          if type(r.opens)=='table' and r.opens[sq.id] then
            useful = false
            for _,dd in ipairs(type(r.opens[sq.id])=='table' and r.opens[sq.id] or {r.opens[sq.id]}) do if s.doors[dd] and not s.doors[dd].open then useful = true end end
          end
          if useful then squares[#squares+1] = sq end
        end
        if not opened then c.goals[#c.goals+1] = {kind='interact', squares=squares, by=r.by, carrying=r.carrying, target=r.target, opens=r.opens} end
        -- A door the rule unlocks is there to be opened (Target of Opportunity's Cell door, with the Saboteurs behind
        -- it): once unlocked and still shut, any Rebel figure next to it may open it.
        if r.unlocks then
          for _,d in ipairs(type(r.unlocks)=='table' and r.unlocks or {r.unlocks}) do
            local lock = s.allow[d]
            if type(lock)=='table' then lock = lock.rebel end
            if type(d)=='string' and s.doors[d] and not s.doors[d].open and lock~=false then
              c.goals[#c.goals+1] = {kind='interact', squares=tokenSquares(d), by='rebel', target=d, door=d}
            end
          end
        end
      elseif r.kind=='carry' and r.by~='imperial' then
        c.goals[#c.goals+1] = {kind='interact', squares=tokenSquares(r.tokens), by=r.by, target=r.tokens}
      elseif r.kind=='escape' and r.by~='imperial' then
        c.goals[#c.goals+1] = {kind='escape', squares=tokenSquares(r.via or 'entrance'), by=r.by, carrying=r.carrying}
      elseif r.kind=='control' and (r.side or 'rebel')=='rebel' then
        c.goals[#c.goals+1] = {kind='stand', squares=tokenSquares(r.target)}
      end
    end
  end
  for _,e in ipairs(view.endings or {}) do
    if e.winner=='rebel' then
      walk(e.when, function(cd)
        local mt = cd.match or cd
        if cd.on=='heroesAt' then
          -- every field it names must match (Captured: a passage, and a yellow one)
          local squares = {}
          if mt.target then squares = tokenSquares(mt.target)
          else
            for tid,tk in pairs(s.tokens or {}) do
              if tk.active~=false and (mt.kind==nil or tk.kind==mt.kind) and (mt.colour==nil or tk.colour==mt.colour) then squares[#squares+1] = {tk.x, tk.y, id=tid} end
            end
          end
          c.goals[#c.goals+1] = {kind='stand', squares=squares}
        end
        if cd.on=='defeated' then for _,k in ipairs({'unit', 'group', 'named', 'figure'}) do if mt[k] then c.hunt[#c.hunt+1] = mt[k] end end end
        if cd.on=='endOfRound' then c.survive = true end
        if cd.on=='allDefeated' then c.hunt[#c.hunt+1] = '*' end
      end)
    end
  end
  -- The clock: the round at whose end the Empire wins, and how much more the objectives count as it nears.
  c.urgency = 1
  for _,e in ipairs(view.endings or {}) do
    if e.winner=='imperial' then
      walk(e.when, function(cd)
        if cd.on=='endOfRound' and type(cd.round)=='number' and (not c.limit or cd.round<c.limit) then c.limit = cd.round end
      end)
    end
  end
  if c.limit and not c.survive then
    c.roundsLeft = math.max(1, c.limit-(s.round or 1)+1)
    c.urgency = 1+(set.hurry or R.DEFAULTS.hurry)*math.max(0, 1-c.roundsLeft/c.limit)^(set.hurryCurve or R.DEFAULTS.hurryCurve)
  end
  -- A secret token a rule names may be held by an Imperial figure: defeating the holder drops it.
  if c.secretNamed then
    for _,fid in ipairs(s.order or {}) do
      local o = s.figures[fid]
      if o.alive and o.side=='imperial' then
        for tid in pairs(o.carrying or {}) do if type(tid)=='string' and tid:match('^hidden%-%d+$') then c.hunt[#c.hunt+1] = fid end end
      end
    end
  end
  -- Hints (tests only, IAMatch hints=true): places and figures the mission's hidden events and endings name.
  for _,h in ipairs(view.hints or {}) do
    if h.squares and #h.squares>0 then
      if h.by then c.goals[#c.goals+1] = {kind='interact', squares=h.squares, by=h.by, target=h.target}
      else c.goals[#c.goals+1] = {kind='stand', squares=h.squares} end
    end
    if h.hunt then c.hunt[#c.hunt+1] = h.hunt end
  end
  -- Which objective each person's hero is nearest: the Buddy shares out the others.
  c.claimed = {}
  for _,p in ipairs(c.partners) do
    local best, bestD = nil, nil
    for _,o in ipairs(c.targets) do
      local d = E.countsFrom(c, o)[key(p.x, p.y)]
      if d and (not bestD or d<bestD) then best, bestD = o, d end
    end
    if best then c.claimed[best.id] = {by=p, spaces=bestD} end
  end
  return c
end

local function worth(f) return (f.unit.cost or 3)/(f.unit.figures or 1) end

-- The team plan's intent for one of its own figures (by its group, a piece), and its term for an option.
local function intentOf(c, f)
  if not c.intent or not f or not c.isOwn[f.id] then return nil end
  return c.intent[f.group] or c.intent[f.id]
end
local function steer(c, i, option)
  if not i then return 0 end
  return IASituation.steer(i, option)
end
-- The term for standing at (x, y): walking spaces to a working intent's place (less the reach the work needs), or the
-- spaces to the piece a screen covers.
local function planPlace(c, f, x, y)
  local i = intentOf(c, f)
  if not i then return 0 end
  local spaces = nil
  if (i.task=='work' or i.task=='enable') and type(i.place)=='table' and #i.place>0 then
    c.planCounts = c.planCounts or {}
    local counts = c.planCounts[i.target]
    if not counts then counts = E.counts(c.s, i.place); c.planCounts[i.target] = counts end
    local d = counts[key(x, y)]
    if d then
      -- a door's squares are the ones beside it, where a figure stands to open it; a token is worked from next to it
      local reach = 1
      if i.kind=='destroy' or i.kind=='hunt' then
        local w = f.unit.attack
        reach = (w and w.type=='ranged') and 4 or ((w and w.reach) and 2 or 1)
      elseif i.kind=='escape' or i.kind=='stand' or (i.object~=nil and c.s.map.doors[i.object]) then reach = 0 end
      spaces = math.max(0, d-reach)
    end
  elseif (i.task=='screen' or i.task=='escort') and i.target~=nil then
    local g = c.s.groups and c.s.groups[i.target]
    for _,fid in ipairs(g and g.figures or {}) do
      local tf = c.s.figures[fid]
      if tf and tf.alive and tf.id~=f.id then
        local d = math.max(math.abs(tf.x-x), math.abs(tf.y-y))
        if not spaces or d<spaces then spaces = d end
      end
    end
  end
  if spaces==nil then return 0 end
  return steer(c, i, {type='place', spaces=spaces})
end
-- Could Imperial figure t attack the piece a screen covers before it moves again?
local function threatensScreened(c, i, t)
  if not i or (i.task~='screen' and i.task~='escort') or not t.unit or not t.unit.attack then return false end
  local g = c.s.groups and c.s.groups[i.target]
  local w = t.unit.attack
  for _,fid in ipairs(g and g.figures or {}) do
    local p = c.s.figures[fid]
    if p and p.alive then
      local d = E.spaces(c, p.x, p.y, t)
      if (w.type=='melee' and d<=T.stat(t, 'speed')+1+(w.reach and 1 or 0)) or (w.type~='melee' and d<=7) then return true end
    end
  end
  return false
end
local function setting(c, k) local v = c.set[k]; if v==nil then v = R.DEFAULTS[k] end return v end

-- Can figure f usefully attack objective o (as it is now, focused or not)? A 5-block door is no objective for a hero
-- whose dice can't get through it: it goes where it can help instead.
local function canHurt(c, f, o)
  c.hurt = c.hurt or {}
  local k = f.id..'>'..o.id
  local v = c.hurt[k]
  if v==nil then v = E.dealt(c.s, f, o, 1).ev>=setting(c, 'hurtFloor'); c.hurt[k] = v end
  return v
end

-- May hero f pursue goal g: does the rule allow it (by), and does it carry what it needs?
local function goalFor(f, g, c)
  local function ok(b)
    if b==nil or b=='any' or b=='rebel' then return true end
    if b=='hero' or b=='heroes' then return T.isHero(f) end
    if b=='healthy hero' then return T.isHero(f) and not f.wounded end
    return f.id==b or f.group==b or (f.unit and f.unit.id==b)
  end
  if g.kind=='interact' and c and c.view.doneBy and #g.squares>0 then
    g.doneFor = g.doneFor or {}
    if g.doneFor[f.id]==nil then
      local all = true
      for _,sq in ipairs(g.squares) do if not c.view.doneBy[f.id..'|'..tostring(sq.id)] then all = false end end
      g.doneFor[f.id] = all
    end
    if g.doneFor[f.id] then return false end
  end
  local allowed = false
  if type(g.by)=='table' then for _,b in ipairs(g.by) do if ok(b) then allowed = true end end else allowed = ok(g.by) end
  if not allowed then return false end
  if g.carrying then
    for _,t in ipairs(type(g.carrying)=='table' and g.carrying or {g.carrying}) do if f.carrying and f.carrying[t] then return true end end
    return false
  end
  return true
end
local function huntFigure(c, t)
  for _,h in ipairs(c.hunt or {}) do
    if h=='*' or h==t.id or h==t.group then return true end
    if T.UNITS[h]==t.unit then return true end
  end
  return false
end
local function stillToAct(s, f) local g = s.groups[f.group]; return g~=nil and g.used<g.activations end

-- Is a person's hero better placed for objective o than the Buddy's hero f, where f stands now? Only while that hero
-- may still act this round.
local function partnerBetter(c, o, f)
  local cl = c.claimed[o.id]
  if not cl or not stillToAct(c.s, cl.by) then return false end
  local mine = E.countsFrom(c, o)[key(f.x, f.y)] or 99
  return cl.spaces<mine
end

-- Attacks ----------------------------------------------------------------------------------------------------------
-- How much Imperial figure t threatens the people's heroes: 1 for each it could attack next, more for a hurt one.
local function threatToPartners(c, t)
  local v = 0
  local w = t.unit.attack
  if not w then return 0 end
  for _,p in ipairs(c.partners) do
    local d = E.spaces(c, p.x, p.y, t)
    local reachy = (w.type=='melee' and d<=T.stat(t, 'speed')+1+(w.reach and 1 or 0)) or (w.type~='melee' and d<=7)
    if reachy then v = v+1+(1-E.left(p)/T.stat(p, 'health')) end
  end
  return v
end

-- Has figure f an objective it can work on: a target it can hurt and reach, or another objective its rules let it
-- pursue?
local function hasWork(c, f)
  c.work = c.work or {}
  local v = c.work[f.id]
  if v~=nil then return v end
  v = false
  local k = key(f.x, f.y)
  for _,o in ipairs(c.targets) do if E.countsFrom(c, o)[k] and canHurt(c, f, o) then v = true end end
  if not v then
    for _,g in ipairs(c.goals or {}) do if #g.squares>0 and goalFor(f, g, c) then v = true end end
  end
  c.work[f.id] = v
  return v
end

-- Is Imperial figure t in f's way: next to an objective f can hurt (where f must stand to work on it)?
local function inTheWayOf(c, f, t)
  for _,sq in ipairs(T.squaresOf(t)) do
    for _,o in ipairs(c.targets) do
      if canHurt(c, f, o) and math.max(math.abs(sq[1]-o.x), math.abs(sq[2]-o.y))<=1 then return true end
    end
  end
  return false
end

-- Could Imperial figure t help wound a hero before it moves again? It could if it reaches a hero it alone wounds at
-- least a fifth of the time, or a hero at risk: one whom everything in reach would expect to deal at least
-- woundRisk of the health it has left. (Heroes' wounds are what the Empire plays for; an ally is only one figure.)
local function threatensWound(c, t)
  if not c.atRisk then
    c.atRisk = {}
    local share = setting(c, 'woundRisk')
    for _,h in ipairs(E.living(c.s, 'rebel')) do
      if T.isHero(h) then
        local total, reachers = 0, {}
        for _,foe in ipairs(c.foes) do
          local w = foe.unit.attack
          if w then
            local d = E.spaces(c, h.x, h.y, foe)
            local reach = (w.type=='melee' and d<=T.stat(foe, 'speed')+1+(w.reach and 1 or 0)) or (w.type~='melee' and d<=7)
            if reach then
              local dd = E.dealt(c.s, foe, h, w.type=='melee' and 1 or d)
              total = total+dd.ev
              reachers[#reachers+1] = {id=foe.id, alone=E.atLeast(dd, E.left(h))>=0.2}
            end
          end
        end
        local risky = total>=share*E.left(h)
        for _,r in ipairs(reachers) do if risky or r.alone then c.atRisk[r.id] = true end end
      end
    end
  end
  return c.atRisk[t.id]==true
end

local function attackValue(c, f, t, distance, o)
  local set = c.set
  if t.side==f.side then return -1 end
  local d = E.dealt(c.s, f, t, distance, o)
  local left = E.left(t)
  if E.isObject(t) then
    local isTarget = false
    for _,x in ipairs(c.targets) do if x.id==t.id then isTarget = true end end
    if not isTarget then return 0 end
    local u = c.urgency or 1
    local v = E.expected(d, left, set.objective*u, set.destroy*u)
    if not c.script and partnerBetter(c, t, f) then v = v-set.leave end
    return v
  end
  local w = worth(t)
  local finish = set.kill*w
  local needed = false
  for k in pairs(c.doorway) do if k==key(t.x, t.y) then finish = finish+set.blocker; needed = true end end
  for _,o in ipairs(c.targets) do
    if math.max(math.abs(o.x-t.x), math.abs(o.y-t.y))<=1 then finish = finish+set.guardKill; needed = true break end
  end
  if huntFigure(c, t) then finish = finish+set.hunt; needed = true end
  local v = E.expected(d, left, set.damage*w/T.stat(t, 'health'), finish)
  if not c.script then v = v+set.cover*threatToPartners(c, t)*E.atLeast(d, 1) end
  -- Against the clock, a figure that is neither in the way nor able to wound a Rebel figure soon is a distraction
  -- while this one has an objective it can work on.
  if (c.urgency or 1)>1 and not needed and hasWork(c, f) and not inTheWayOf(c, f, t) and not threatensWound(c, t) then
    v = v/c.urgency
  end
  return v
end

local function bestAttackFrom(c, f, x, y, o)
  local best, target = 0, nil
  for _,list in ipairs({c.targets, c.foes}) do
    for _,t in ipairs(list) do
      if E.canTarget(c, f, x, y, t) then
        local v = attackValue(c, f, t, E.spaces(c, x, y, t), o)
        if v>best then best, target = v, t end
      end
    end
  end
  return best, target
end

-- Positions --------------------------------------------------------------------------------------------------------
-- How far (x, y) is from working on the objective: spaces to the nearest objective (less the hero's useful range),
-- the one a person's hero is nearer counting shareOut more; or, while a shut door stands in the way, to the door.
local function goalDistance(c, f, x, y)
  local k = key(x, y)
  local ranged = f.unit.attack and f.unit.attack.type=='ranged'
  local range = ranged and 4 or (f.unit.attack and f.unit.attack.reach and 2 or 1)
  local best, gated = 99, false
  -- Share out only between objectives it can reach from here: with one in reach, the heroes work on it together
  -- rather than one going alone to the door behind which the rest wait.
  local reachable = 0
  for _,o in ipairs(c.targets) do if E.countsFrom(c, o)[k] then reachable = reachable+1 end end
  for _,o in ipairs(c.targets) do
    local d = E.countsFrom(c, o)[k]
    if d then
      -- in range only counts with a line of sight to it (a wall between a ranged figure and the door it shoots)
      if ranged and d<=range and not E.canTarget(c, f, x, y, o) then d = range+1 end
      d = math.max(0, d-range)
      if not c.script and reachable>1 and c.claimed[o.id] then d = d+c.set.shareOut end
      if not canHurt(c, f, o) then d = d+setting(c, 'noHarm') end
      best = math.min(best, d)
    else gated = true end
  end
  -- A hero carrying what an escape rule needs has one goal: the way out (counted double, so it hurries).
  for i,g in ipairs(c.goals or {}) do
    if g.kind=='escape' and g.carrying and #g.squares>0 and goalFor(f, g, c) then
      c.goalCounts = c.goalCounts or {}
      local counts = c.goalCounts[i]
      if not counts then counts = E.counts(c.s, g.squares); c.goalCounts[i] = counts end
      local d = counts[k]
      if d then return 2*math.max(0, d-1) end
    end
  end
  -- The other objectives: be next to the squares of an interaction, a way out, a target to control or gather at.
  for i,g in ipairs(c.goals or {}) do
    if #g.squares>0 and goalFor(f, g, c) then
      c.goalCounts = c.goalCounts or {}
      local counts = c.goalCounts[i]
      if not counts then counts = E.counts(c.s, g.squares); c.goalCounts[i] = counts end
      local d = counts[k]
      if d then best = math.min(best, math.max(0, d-1)) else gated = true end
    end
  end
  if gated then
    for _,cd in ipairs(c.closedDoors) do
      if not cd.counts then
        local squares = {}
        for sq in pairs(cd.door.squares) do local sx, sy = T.parsePos(sq); squares[#squares+1] = {sx, sy} end
        cd.counts = E.counts(c.s, squares)
      end
      local d = cd.counts[k]
      if d then best = math.min(best, d+1) end
    end
  end
  return best
end

-- Would a figure standing at (x, y) be in the way of a person's hero walking to the objective it is nearest?
-- A square on one of its shortest walks there, within two moves.
local function inTheWay(c, x, y)
  local k = key(x, y)
  for id,cl in pairs(c.claimed) do
    local p = cl.by
    if stillToAct(c.s, p) and k~=key(p.x, p.y) then
      c.walks = c.walks or {}
      local walk = c.walks[p.id]
      if not walk then walk = E.walk(c.s, T.squaresOf(p), false); c.walks[p.id] = walk end
      local toObj = E.countsFrom(c, T.thing(c.s, id))
      local here, total = walk[k], toObj[key(p.x, p.y)]
      if here and total and here>0 and here<=2*T.stat(p, 'speed') and toObj[k] and here+toObj[k]<=total+0.5 then return true end
    end
  end
  return false
end
R.inTheWay = function(s, view, x, y) return inTheWay(contextFor(s, view, R.DEFAULTS), x, y) end

-- What the Imperial figures could do to the hero at (x, y) before it moves again: each one's expected attack, if it
-- could get one in (melee within its speed plus one, ranged in sight or close).
local function danger(c, f, x, y)
  local total = 0
  local left = E.left(f)
  for _,foe in ipairs(c.foes) do
    local w = foe.unit.attack
    if w then
      local spaces = E.spaces(c, x, y, foe)
      local speed = T.stat(foe, 'speed')
      local chance = 0
      if w.type=='melee' then chance = spaces<=speed+1+(w.reach and 1 or 0) and 1 or 0
      elseif spaces<=9 then chance = E.seenBy(c, f, x, y, foe) and 1 or (spaces<=speed+4 and 0.3 or 0) end
      if chance>0 then
        local d = E.dealt(c.s, foe, f, w.type=='melee' and 1 or math.max(1, spaces-(chance<1 and speed or 0)))
        total = total+chance*E.expected(d, left, 1, c.set.wounded)
      end
    end
  end
  return total*c.set.danger*(c.survive and c.set.surviveDanger or 1)
end

local function protects(f) return T.ability(f, 'protector') or T.ability(f, 'sentinel') end

local function posValue(c, f, x, y, attackAvail)
  local k = f.id..'@'..x..','..y..(attackAvail and '+' or '-')
  c.pos = c.pos or {}
  if c.pos[k] then return c.pos[k] end
  local v = -c.set.approach*(1+((c.urgency or 1)-1)*setting(c, 'hurryMove'))*goalDistance(c, f, x, y)-danger(c, f, x, y)
  v = v+planPlace(c, f, x, y)
  if attackAvail then v = v+bestAttackFrom(c, f, x, y) end
  if not c.script then
    if inTheWay(c, x, y) then v = v-c.set.blockPartner end
    if protects(f) then
      for _,p in ipairs(c.partners) do
        if math.max(math.abs(p.x-x), math.abs(p.y-y))<=1 then v = v+c.set.protect*(1.5-E.left(p)/T.stat(p, 'health')) end
      end
    end
  end
  c.pos[k] = v
  return v
end

local function rank(c, f, dests, attackAvail)
  local ranked = {}
  -- the squares nearest the objective (and the plan's place for this piece, when it has one) are looked at closely
  for _,d in ipairs(dests) do ranked[#ranked+1] = {d=d, g=-c.set.approach*goalDistance(c, f, d.x, d.y)+planPlace(c, f, d.x, d.y)} end
  table.sort(ranked, function(a, b) if a.g~=b.g then return a.g>b.g end return a.d.key<b.d.key end)
  local out = {}
  for i,r in ipairs(ranked) do
    out[#out+1] = {d=r.d, v=i<=c.set.candidates and posValue(c, f, r.d.x, r.d.y, attackAvail) or r.g-1000}
  end
  return out
end

local function pick(scored)
  local best, choice, why = -math.huge, nil, nil
  for _,e in ipairs(scored) do if e.v>best then best, choice, why = e.v, e.o, e.why end end
  return choice, why
end

local function moveWhy(c, f, to)
  local x, y = T.parsePos(to)
  local _, t = bestAttackFrom(c, f, x, y)
  if t then return 'Moving to '..to..' to attack '..nameOf(c.s, t.id)..'.' end
  return 'Moving to '..to..', nearer the objective.'
end

local function chooseAction(c, legal)
  local s, set = c.s, c.set
  local a = s.active
  local f = s.figures[a.figure]
  local mayAttackLater = not f.conditions.stunned and (not a.did.attack or T.attacksAgain(f))
  local scored = {}
  local moves, spends = {}, {}
  for _,o in ipairs(legal) do
    if o.type=='move' or o.type=='spend' then
      local x, y = T.parsePos(o.to)
      local list = o.type=='move' and moves or spends
      list[#list+1] = {x=x, y=y, key=o.to, o=o}
    end
  end
  for _,r in ipairs(rank(c, f, moves, a.actions-1>0 and mayAttackLater)) do scored[#scored+1] = {o=r.d.o, v=r.v} end
  for _,r in ipairs(rank(c, f, spends, a.actions>0 and mayAttackLater)) do scored[#scored+1] = {o=r.d.o, v=r.v-0.05} end
  local here = posValue(c, f, f.x, f.y, false)
  for _,o in ipairs(legal) do
    local v, why = nil, nil
    if o.type=='attack' then
      local t = T.thing(s, o.target)
      local dist = T.distance(s, f.id, o.target, o.space) or 99
      local d = E.dealt(s, f, t, dist, {remove=o.remove, pool=o.pool})
      v = attackValue(c, f, t, dist, {remove=o.remove, pool=o.pool})+here
      local i = intentOf(c, f)
      if i then v = v+steer(c, i, {type='attack', target=o.target, ev=d.ev, threatens=threatensScreened(c, i, t)}) end
      if o.with=='precise-strike' then v = v-2*set.strainCost end
      if a.actions>1 then v = v+0.5 end
      why = string.format('Attacking %s: about %.1f damage expected.', nameOf(s, o.target), d.ev)
    elseif o.type=='interact' then
      local closed = s.doors[o.target] and not s.doors[o.target].open
      v = here+(closed and ((#c.targets>0 or #(c.goals or {})>0) and set.door*(1+((c.urgency or 1)-1)*setting(c, 'hurryInteract')) or 2) or -5)
      why = closed and 'Opening the door to reach the objective.' or 'Using it.'
      if not closed and s.tokens[o.target] and s.tokens[o.target].kind=='crate' then v = here+1; why = 'Taking the crate.' end
      local tk = s.tokens[o.target]
      if o.mission=='figure' then
        local tf = s.figures[o.target]
        for _,g in ipairs(c.goals or {}) do
          if g.kind=='interact' and goalFor(f, g, c) then
            for _,t in ipairs(type(g.target)=='table' and g.target or {g.target}) do
              if tf and (t==o.target or t==tf.group or (tf.unit and tf.unit.id==t)) then v = here+set.interactGoal*(1+((c.urgency or 1)-1)*setting(c, 'hurryInteract')); why = 'Working on the objective: '..tostring(o.target)..'.' end
            end
          end
        end
      end
      if closed and (o.option or o.mission=='doorTest') then
        -- a door opened with a test: the attribute it rolls best
        local dice = f.unit.attributes and f.unit.attributes[o.option or ''] or {}
        v = v+0.3*#dice
      end
      for _,g in ipairs(c.goals or {}) do
        if g.kind=='interact' and tk and goalFor(f, g, c) then
          for _,t in ipairs(type(g.target)=='table' and g.target or {g.target}) do
            local spent = (not g.opens) and ((c.view.done and c.view.done[o.target]) or (c.view.doneBy and c.view.doneBy[f.id..'|'..o.target]))
            if g.opens and type(g.opens)=='table' and g.opens[o.target] then
              -- this terminal's own door: worth it only while that door is shut
              spent = true
              for _,d in ipairs(type(g.opens[o.target])=='table' and g.opens[o.target] or {g.opens[o.target]}) do if s.doors[d] and not s.doors[d].open then spent = false end end
            end
            -- a token the goal found by words, or a secret token standing for one the rule names
            local phrase = false
            for _,sq in ipairs(g.squares) do if sq.id==o.target and (type(t)=='string' and t:find(' ') or tostring(o.target):match('^hidden%-%d+$')) then phrase = true end end
            if (t==o.target or t==tk.kind or (tk.colour and t==tk.colour) or phrase) and not spent then
              local dice = o.option and f.unit.attributes and f.unit.attributes[o.option] or {}
              v = here+set.interactGoal*(1+((c.urgency or 1)-1)*setting(c, 'hurryInteract'))+0.3*#dice; why = 'Working on the objective: '..tostring(o.target)..'.'
            end
          end
        end
      end
    end
    if o.type=='interact' and v then v = v+steer(c, intentOf(c, f), {type='interact', target=o.target}) end
    if o.type=='rest' then
      -- Resting recovers strain, then heals: worth more the more strained or hurt the hero is.
      local endurance, health = T.stat(f, 'endurance'), T.stat(f, 'health')
      local fromStrain = math.min(endurance, f.strain)
      local heal = math.min(endurance-fromStrain, f.damage)
      v = here+set.rest*(fromStrain*(f.strain>=endurance-1 and 1 or 0.3)+heal*2*f.damage/health)-set.rest*3
      why = 'Resting to recover strain and heal.'
    elseif o.type=='strain' then
      local need = goalDistance(c, f, f.x, f.y)
      v = (need>a.mp and need<99 and a.mp>0 and a.actions>0 and f.strain<T.stat(f, 'endurance')-2) and here+set.approach*(1+((c.urgency or 1)-1)*setting(c, 'hurryMove'))-set.strainCost or -500
      why = 'Pushing on: 1 strain for a space more.'
    elseif o.type=='special' then
      local ab = T.ability(f, o.ability)
      if ab and ab.effect=='charge' then
        local x, y = f.x, f.y
        if o.to then x, y = T.parsePos(o.to) end
        v = posValue(c, f, x, y, true)-set.strainCost*(ab.strain or 0)-(o.to and 0 or 1)
        why = 'Charging'..(o.to and (' to '..o.to) or '')..'.'
      elseif ab and ab.heal and o.target and c.isPartner[o.target] then
        local p = s.figures[o.target]
        v = here+set.heal*math.min(ab.heal, p.damage)
        why = 'Healing '..nameOf(s, o.target)..'.'
      elseif ab and (ab.effect=='order' or ab.effect=='generals-orders') and o.target then
        -- Commanding a friend: worth the attack it could make from where it stands.
        local m = s.figures[o.target]
        local gain = m and bestAttackFrom(c, m, m.x, m.y) or 0
        v = here+gain*0.6-set.strainCost*(ab.strain or 0)
        why = 'Giving '..nameOf(s, o.target)..' an extra move or attack.'
      else
        v = here-10
      end
    elseif o.type=='recover' then
      v = here+3; why = 'Shaking off '..tostring(o.condition)..'.'
    elseif o.type=='card' and o.card then
      v = here+2; why = 'Using '..tostring(o.card)..'.'
    elseif o.type=='end' then
      v = here-2*a.actions; why = 'Ending the activation here.'
    end
    if v then scored[#scored+1] = {o=o, v=v, why=why} end
  end
  if R.debug then
    table.sort(scored, function(x, y) return x.v>y.v end)
    for i=1,math.min(6, #scored) do local o = scored[i].o; R.debug(string.format('  %.1f %s %s %s', scored[i].v, o.type, tostring(o.to or o.target), tostring(o.option))) end
    R.debug('  goals '..#(c.goals or {})..' targets '..#c.targets)
  end
  local choice, why = pick(scored)
  if choice and not why then
    if choice.to then why = moveWhy(c, f, choice.to) else why = 'Best choice here.' end
  end
  return choice, why
end

local function chooseActivate(c, legal)
  local s = c.s
  local scored = {}
  for _,o in ipairs(legal) do
    local f = s.figures[o.figure]
    scored[#scored+1] = {o=o, v=bestAttackFrom(c, f, f.x, f.y)-goalDistance(c, f, f.x, f.y), why=nameOf(s, o.figure)..' goes now.'}
  end
  return pick(scored)
end

local function harmFor(c)
  return function(t, n)
    if n<=0 then return 0 end
    local left = E.left(t)
    if E.isObject(t) then return c.set.objective*math.min(n, left)+(n>=left and c.set.destroy or 0) end
    if t.side=='rebel' then
      local per = c.isPartner[t.id] and c.set.friendlyFire or 2
      return -(per*math.min(n, left)+(n>=left and 15 or 0))
    end
    local w = worth(t)
    return c.set.damage*w*math.min(n, left)/T.stat(t, 'health')+(n>=left and c.set.kill*w or 0)
  end
end

-- An order or interrupt for a Rebel figure (Command, Quick Draw, Return Fire, Opportunist): move, attack or stay.
local function chooseOrdered(c, legal)
  local s = c.s
  local p = s.pending
  local m = s.figures[p.figure]
  local avail = stillToAct(s, m)
  local scored = {}
  local dests = {}
  for _,o in ipairs(legal) do
    if o.to then local x, y = T.parsePos(o.to); dests[#dests+1] = {x=x, y=y, key=o.to, o=o}
    elseif o.target then
      local t = T.thing(s, o.target)
      scored[#scored+1] = {o=o, v=attackValue(c, m, t, T.distance(s, m.id, o.target, o.space) or 99)+posValue(c, m, m.x, m.y, false)
        -(p.strain or 0)*c.set.strainCost, why='Attacking '..nameOf(s, o.target)..' at once.'}
    else scored[#scored+1] = {o=o, v=posValue(c, m, m.x, m.y, avail), why='Staying put.'} end
  end
  for _,r in ipairs(rank(c, m, dests, avail)) do scored[#scored+1] = {o=r.d.o, v=r.v, why='Moving to '..r.d.key..'.'} end
  return pick(scored)
end

-- Deciding, whoever's hero it is (a person's hero's choice is then proposed, not made).
local function decide(c, legal)
  local s = c.s
  local p = s.pending
  if p then
    if p.kind=='attack' then
      if p.stage=='rerolls' or p.stage=='defenceRerolls' then
        local o = E.chooseReroll(s, legal, c.set.strainCost*0.3)
        return o, o.ability and 'Rerolling a poor die.' or 'Keeping the dice.'
      end
      if p.stage=='surges' then
        local o = E.bestSpend(s, legal, harmFor(c), function(out) return (out.fx.stun and 2 or 0)+(out.fx.focus and 1.5 or 0) end)
        return o, #o.spend>0 and 'Spending surges where they count.' or 'No surge worth spending.'
      end
      if p.stage=='cleave' then
        local harm, scored = harmFor(c), {}
        for _,o in ipairs(legal) do scored[#scored+1] = {o=o, v=o.target and harm(T.thing(s, o.target), p.cleave) or 0, why='Cleaving.'} end
        return pick(scored)
      end
    elseif p.kind=='followAttack' then
      local f = s.figures[p.figure]
      local scored = {}
      for _,o in ipairs(legal) do
        scored[#scored+1] = {o=o, v=o.target and attackValue(c, f, T.thing(s, o.target), T.distance(s, f.id, o.target, o.space) or 99) or 0,
          why=o.target and ('Attacking '..nameOf(s, o.target)..'.') or 'No attack worth making.'}
      end
      return pick(scored)
    elseif p.kind=='order' then
      return chooseOrdered(c, legal)
    end
    -- Card windows and card choices (class cards, Heroic's token): give the token to the hero with most health left;
    -- otherwise use a card that is offered rather than pass (the tactics use free help on their own).
    local best, bestV = nil, -math.huge
    for _,o in ipairs(legal) do
      if o.type=='card' and o.card=='heroic' and o.target then
        local t = s.figures[o.target]
        local v = t and E.left(t) or 0
        if v>bestV then best, bestV = o, v end
      end
    end
    if best then return best, 'The second activation token goes to '..nameOf(s, best.target)..'.' end
    for _,o in ipairs(legal) do if (o.type=='card' and o.card) or o.type=='choose' then return o, 'Using '..tostring(o.card or o.option or 'it')..'.' end end
    return legal[#legal], 'Passing.'
  end
  if not s.active or not s.active.figure then return chooseActivate(c, legal) end
  return chooseAction(c, legal)
end

-- Would a person rather go first? A person's hero that may still act and can work on an objective now (or is nearer one
-- by yieldBy spaces) while none of the Buddy's ready heroes can.
local function partnerFirst(c, own)
  local function placed(f)
    local best = 99
    for _,o in ipairs(c.targets) do
      if E.canTarget(c, f, f.x, f.y, o) then return 0 end
      local d = E.countsFrom(c, o)[key(f.x, f.y)]
      if d then best = math.min(best, d) end
    end
    return best
  end
  local mine = 99
  for _,o in ipairs(own) do if o.figure then mine = math.min(mine, placed(c.s.figures[o.figure])) end end
  for _,p in ipairs(c.partners) do
    if stillToAct(c.s, p) then
      local d = placed(p)
      if (d==0 and mine>0) or d+c.set.yieldBy<=mine then
        return p, d==0 and ('Your '..p.unit.name..' can work on the objective now: you go first.')
          or ('Your '..p.unit.name..' is nearer the objective: you go first.')
      end
    end
  end
  return nil
end

-- The redacted view to decide from: given one, or (the deprecated call) built from a state, tracker and view.
local function redacted(a, b, c, d)
  if type(a)=='table' and a.redacted then return a, b end
  local opts = {}
  for k,v in pairs(c or {}) do opts[k] = v end
  return IAView.rebel(a, b, opts), d
end
R.redacted = redacted

function R.choose(a, b, c, d)
  local view, settings = redacted(a, b, c, d)
  E.use('rebel')
  local set = settings or R.DEFAULTS
  local s = view.state
  local legal = view.legal or T.legal(s)
  if view.declined then
    local kept = {}
    for _,o in ipairs(legal) do if not view.declined[o.key] then kept[#kept+1] = o end end
    if #kept>0 then legal = kept end
  end
  if #legal==0 then return nil end
  local c = contextFor(s, view, set)
  local who = R.concerns(s)
  if who==nil and not s.pending then
    -- Which hero activates: only its own, and perhaps a person's first.
    local own = {}
    for _,o in ipairs(legal) do if o.type~='activate' or c.isOwn[o.figure] then own[#own+1] = o end end
    if #own==0 then return {type='wait', reason='None of my heroes is ready.'}, 'None of my heroes is ready.' end
    if not c.script and not view.mustAct then
      local p, why = partnerFirst(c, own)
      if p then return {type='wait', hero=p.id, reason=why}, why end
    end
    if #own==1 then return own[1], nameOf(s, own[1].figure)..' goes now.' end
    return chooseActivate(c, own)
  end
  local choice, why = nil, nil
  if #legal==1 then choice, why = legal[1], 'The only choice.' else choice, why = decide(c, legal) end
  why = why or 'Best choice here.'
  local subject = s.figures[who]
  if not c.script and subject and subject.side=='rebel' and not c.isOwn[who] then
    return {type='propose', about='hero', hero=who, choice=choice, reason=why,
      text='For your '..nameOf(s, who)..': '..why..' Shall I?'}, why
  end
  if not c.script and choice.type=='special' and (c.isPartner[choice.target] or c.isPartner[choice.target2]) then
    local whom = c.isPartner[choice.target] and choice.target or choice.target2
    return {type='propose', about='hero', hero=whom, choice=choice, reason=why,
      text='May I use '..tostring(choice.ability)..' on your '..nameOf(s, whom)..'? '..why}, why
  end
  return choice, why
end

-- Mission choices that fall to the Rebels: the first option, as a lettered question.
-- What an option's effects would do now, for the Rebels: securing an objective next to a figure, opening a door
-- next to it, moving; threat for the Empire counts against.
local function optionScore(s, o)
  local v = 0
  for _,e in ipairs(o.effects or {}) do
    if e.kind=='secure' then
      local f = s and s.figures[e.near or '']
      for _,t in pairs(s and s.tokens or {}) do
        if t.active~=false and (t.kind==e.target or t.id==e.target) and (not f or (math.abs(t.x-f.x)<=1 and math.abs(t.y-f.y)<=1)) then v = v+100 end
      end
    elseif e.kind=='openDoor' and type(e.door)=='table' then
      local f = s and s.figures[e.door.near or '']
      for id,door in pairs(s and s.map.doors or {}) do
        if f and not s.doors[id].open then
          for k in pairs(door.squares) do local x, y = T.parsePos(k); if x==f.x and y==f.y then v = v+50 end end
        end
      end
    elseif e.kind=='move' then v = v+10
    elseif e.kind=='threat' and type(e.amount)=='number' and e.amount>0 then v = v-e.amount end
  end
  return v
end
function R.question(s, tracker, view, ask)
  local options = {}
  local list = {}
  for i,o in ipairs((ask.effect and ask.effect.options) or ask.choices or {}) do list[i] = {o=o, i=i, v=optionScore(s, o)} end
  table.sort(list, function(a, b) if a.v~=b.v then return a.v>b.v end return a.i<b.i end)
  for i,x in ipairs(list) do
    local o = x.o
    options[i] = {id=o.id, text=o.text, effects=o.effects, square=o.square, letter=string.char(64+i)}
  end
  -- (the match lists choices best first, so the first is the scripted answer)
  return {kind=ask.kind, text='The Rebels choose', options=options, answer='A'}
end
R.answer = function(q, l) return IAImperial.answer(q, l) end

-- The stage between missions -------------------------------------------------------------------------------------
local function itemOf(cards, id)
  for _,it in ipairs((cards and cards.items) or {}) do if it.id==id then return it end end
  return nil
end
-- How useful an item is to a hero: a weapon of the hero's own kind, armour, then the rest, by cost.
local function itemValue(cards, hero, id, cost)
  local it = itemOf(cards, id)
  local u = T.UNITS[hero]
  local kind = it and it.kind
  local v = (cost or (it and it.cost) or 0)/100
  local attack = u and u.attack and u.attack.type
  if kind and kind==attack then v = v+5
  elseif kind=='armour' then v = v+3
  elseif kind=='modification' and attack and it.summary and it.summary:lower():find(attack, 1, true) then v = v+2 end
  return v
end
local function heroName(id) return T.UNITS[id] and T.UNITS[id].name or tostring(id) end
-- A class card's and a mission's printed names, for what Buddy says (never their ids).
local function classCardName(cards, hero, id)
  for _,c in ipairs((cards and cards.heroClasses and cards.heroClasses[hero]) or {}) do if c.id==id then return c.name end end
  return tostring(id)
end
local function missionName(ch)
  local m = IACampaigns and IACampaigns.core and IACampaigns.core.missions and IACampaigns.core.missions[ch.mission]
  return ch.name or (m and m.name) or tostring(ch.mission)
end

function R.stage(cards, sv, a, b)
  local choices, settings = nil, nil
  if type(sv)=='table' and sv.redacted then choices, settings = sv.choices, a
  else
    -- the deprecated call: copy what it was given, keeping the same fields IAView.stage keeps
    sv = sv or {}
    local copy = IAView.deepCopy
    local rec = {}
    for _,k in ipairs({'stage', 'part', 'step', 'heroes', 'credits', 'allies', 'current', 'played', 'activeSide'}) do
      rec[k] = sv.record and copy(sv.record[k]) or nil
    end
    sv = {redacted=true, record=rec, own=copy(sv.own or {}), declined=copy(sv.declined or {}), choices=copy(a or {})}
    choices, settings = sv.choices, b
  end
  E.use('rebel')
  local view = sv
  local own, declined = {}, view.declined or {}
  for _,id in ipairs(view.own or {}) do own[id] = true end
  local best, bestV, buy, buyV, mission, done = nil, nil, nil, nil, nil, nil
  for _,ch in ipairs(choices or {}) do
    if not declined[ch.id] then
      if ch.kind=='classCard' and own[ch.hero] then
        local v = ch.cost or 0
        if not best or v>bestV then best, bestV = ch, v end
      elseif ch.kind=='buy' and own[ch.hero] then
        local v = itemValue(cards, ch.hero, ch.card, ch.cost)
        if not buy or v>buyV then buy, buyV = ch, v end
      elseif ch.kind=='mission' then
        if not mission or (ch.forced and not mission.forced) then mission = ch end
      elseif ch.kind=='done' then done = ch end
    end
  end
  if best then
    return best, heroName(best.hero)..' takes '..classCardName(cards, best.hero, best.card)..' for '..tostring(best.cost)..' XP.'
  end
  if buy then
    local it = itemOf(cards, buy.card)
    local why = 'Buying '..(it and it.name or buy.card)..' for '..heroName(buy.hero)..' with '..tostring(buy.cost)..' of our credits.'
    return {type='propose', about='credits', choice=buy, reason=why, text=why..' Agreed?'}, why
  end
  if mission then
    local why = 'Next mission: '..missionName(mission)..(mission.forced and ' (forced).' or '.')
    return {type='propose', about='mission', choice=mission, reason=why, text=why..' Shall we?'}, why
  end
  if done then
    -- A done in the class card part only moves the stage on to the Items.
    local upgrade = view.record and view.record.upgrade
    local why = (upgrade and upgrade.phase=='class') and 'No more class cards for me: on to the Items.' or 'Nothing more I need this stage.'
    return {type='propose', about='stage', choice=done, reason=why, text=why..' Shall we move on?'}, why
  end
  return nil, 'No choice open to me.'
end

-- The scripted Rebel player: the same play with no teammate manners, for tests and benchmarks.
IARebelBot = IARebelBot or {}
IARebelBot.DEFAULTS = R.DEFAULTS
function IARebelBot.choose(a, b, c, d)
  local view, settings = redacted(a, b, c, d)
  local was = view.script
  view.script = true
  local choice = R.choose(view, settings)
  view.script = was
  if choice and choice.type=='wait' then return (view.legal or T.legal(view.state))[1] end
  return choice
end
IARebelBot.question = R.question
IARebelBot.answer = R.answer
