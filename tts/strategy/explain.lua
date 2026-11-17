-- Short British English lines from a plan's explanation parts (StrategyCore.explain(plan)), for table chat and the
-- Buddy window. Pure Lua 5.2, no Tabletop Simulator calls. The content always comes from the plan; this only words it,
-- so a model can later word the same parts instead (docs/strategy.md, section 7).
--
-- StrategyExplain.lines(parts)        -> list of lines: the plan and its steps, why an enabler comes first, who does
--                                        what and why, the clock, the main risk, and what isn't counted.
-- StrategyExplain.summary(parts)      -> the plan line and the clock line, for one chat message ('' for no parts).
-- StrategyExplain.change(old, new)    -> 'Change of plan: ...' when the goal or the jobs changed, else nil.
--
-- Names are used as the adapter gives them, article included ('the Cell', 'Tess').
StrategyExplain = StrategyExplain or {}
local X = StrategyExplain

local VERB = {work='works on', enable='works on', screen='screens', escort='escorts', hold='holds', hunt='hunts',
  support='supports', recover='recovers'}
local BECAUSE = {bottleneck='the slowest step, and the best at it', best='the best at it', helps='to help',
  fixed='as agreed', support='to keep them safe'}

local function cap(s) return (string.gsub(s, '^%l', string.upper)) end
local function rounds(n) if n==1 then return '1 round' end return tostring(n)..' rounds' end
local function join(names)
  if #names==0 then return '' end
  if #names==1 then return names[1] end
  return table.concat(names, ', ', 1, #names-1)..' and '..names[#names]
end

local function planLine(parts)
  local goal = parts.goal and parts.goal.name or 'the goal'
  local before = {}
  for _,st in ipairs(parts.steps or {}) do
    if st.id~=(parts.goal and parts.goal.id) then before[#before+1] = st.name end
  end
  if #before==0 then return 'Plan: '..goal..'.' end
  return 'Plan: '..goal..'. First '..table.concat(before, ', then ')..'.'
end

local function clockLine(parts)
  local c = parts.clock
  if not c or type(c.left)~='number' then return nil end
  local left = math.max(0, math.floor(c.left+0.5))
  if type(c.need)~='number' or c.need==math.huge then return rounds(left)..' left; it may not finish in time.' end
  local need = math.max(1, math.ceil(c.need-1e-9))
  if need>left then return rounds(left)..' left; about '..need..' needed, so it may not finish.' end
  return rounds(left)..' left; about '..need..' needed.'
end

function X.lines(parts)
  local out = {}
  if type(parts)~='table' then return out end
  out[#out+1] = planLine(parts)
  for _,st in ipairs(parts.steps or {}) do
    if st.task=='enable' and #(st.enables or {})>0 then
      out[#out+1] = cap(st.name)..' comes first: it speeds up '..join(st.enables)..'.'
    end
  end
  for _,w in ipairs(parts.who or {}) do
    local name = w.name or tostring(w.piece)
    if w.task=='reserve' then
      out[#out+1] = name..' waits in reserve.'
    else
      local line = name..' '..(VERB[w.task] or w.task)
      if w.targetName then line = line..' '..w.targetName end
      local why = BECAUSE[w.because]
      if why then line = line..': '..why end
      out[#out+1] = line..'.'
    end
  end
  local clock = clockLine(parts)
  if clock then out[#out+1] = clock end
  if parts.risk and (parts.risk.amount or 0)>0 then
    out[#out+1] = 'Main risk: '..(parts.risk.name or tostring(parts.risk.piece))..', the most exposed.'
  end
  if type(parts.unknown)=='table' and #parts.unknown>0 then out[#out+1] = 'Not counted: '..join(parts.unknown)..'.' end
  return out
end

function X.summary(parts)
  if type(parts)~='table' then return '' end
  local clock = clockLine(parts)
  if clock then return planLine(parts)..' '..clock end
  return planLine(parts)
end

local function jobs(parts)
  local t = {}
  for _,w in ipairs(parts.who or {}) do t[#t+1] = tostring(w.piece)..'='..tostring(w.task)..':'..tostring(w.target) end
  return table.concat(t, ';')
end

function X.change(old, new)
  if type(new)~='table' then return nil end
  local goal = new.goal and new.goal.name or 'the goal'
  if type(old)~='table' or (old.goal and old.goal.id)~=(new.goal and new.goal.id) then
    return 'Change of plan: '..goal..'.'
  end
  if jobs(old)~=jobs(new) then return 'Change of plan: new jobs for '..goal..'.' end
  return nil
end
