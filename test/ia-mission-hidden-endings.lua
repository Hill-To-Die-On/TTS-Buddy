-- Imperial Assault missions: the endings the players only learn of from an event, across every Core mission. Each is
-- marked hidden=true and revealed by the event the Campaign Guide's briefing leaves it to (read from The User's copy;
-- only ids here), so the table announces the others at the start and these when they come. Pure Lua; run with Fengari
-- by src/run-lua.js.
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
local M, T = IAMission, IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end

local MISSIONS = {'a-new-threat', 'a-simple-task', 'aftermath', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}
for _,id in ipairs(MISSIONS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end

-- mission -> {ending = the event that reveals it}
local HIDDEN = {
  captured = {departed='escape'},
  ['desperate-hour'] = {['weiss-defeated-twice']='bitter-end'},
  ['fly-solo'] = {['han-escapes']='time-to-run', ['han-defeated']='time-to-run'},
  ['high-moon'] = {['szark-defeated']='gunfight'},
  homecoming = {['luke-escapes']='the-dark-lord'},
  ['imperial-hospitality'] = {['captive-escapes']='the-prisoner', ['captive-lost']='the-prisoner'},
  impounded = {['pilot-departs']='prep-for-takeoff'},
  incoming = {['passage-opened']='hidden-passage'},
  ['last-stand'] = {['vader-defeated']='end-of-the-line'},
  ['sorry-about-the-mess'] = {['gerrin-defeated']='old-friends'},
  temptation = {['vader-falls']='hatred'},
  wanted = {departed='hunted-down'},
}

-- The event (and choice option, if any) whose effects reveal an ending.
local function revealer(m, ending)
  local function search(list)
    for _,e in ipairs(list or {}) do
      if e.kind=='revealEnding' and e.ending==ending then return true end
      for _,o in ipairs(e.options or {}) do if search(o.effects) then return true end end
    end
  end
  for _,ev in ipairs(m.events) do if search(ev.effects) then return ev.id end end
end

local total = 0
for _,id in ipairs(MISSIONS) do
  local m = assert(IAMissions[id], id..' loads')
  eq(M.validate(m, T.UNITS), nil, id..' is a sound mission')
  local want = HIDDEN[id] or {}
  for _,e in ipairs(m.endings) do
    if want[e.id] then
      eq(e.hidden, true, id..' '..e.id..' is hidden'); total = total+1
      eq(revealer(m, e.id), want[e.id], id..' '..e.id..' is revealed by its event')
    else
      eq(e.hidden, nil, id..' '..e.id..' is told at the start')
    end
  end
  for ending in pairs(want) do
    local found = false
    for _,e in ipairs(m.endings) do if e.id==ending then found = true end end
    yes(found, id..' has the ending '..ending)
  end
  -- The table's list at the start leaves the hidden endings out, and still has one for each side unless scored.
  local start = M.endings(M.new(m))
  local sides = {}
  for _,e in ipairs(start) do yes(not e.hidden, id..' '..e.id..' is not announced'); sides[e.winner] = true end
  -- Fly Solo's briefing names no ending: both arrive with Time to Run.
  if id=='fly-solo' then eq(#start, 0, 'Fly Solo announces no ending at the start')
  else yes(m.scored or sides.imperial, id..' announces an ending at the start') end
  -- Every rule an event switches on starts off, so the players don't see it before.
  for _,r in ipairs(m.rules) do
    local enabled = false
    for _,ev in ipairs(m.events) do
      local function scan(list) for _,e in ipairs(list or {}) do
        if e.kind=='enableRule' and e.rule==r.id then enabled = true end
        for _,o in ipairs(e.options or {}) do scan(o.effects) end
      end end
      scan(ev.effects)
    end
    if enabled and r.id~='inactive-atst' then eq(r.active, false, id..' rule '..r.id..' starts off') end
  end
end
eq(total, 14, 'fourteen endings across the Core missions arrive with an event')

do -- Last Stand: the table hears of Vader's ending when he takes the field, and not before
  local m = IAMissions['last-stand']
  local ms = M.new(m)
  local before = {}
  for _,e in ipairs(M.endings(ms)) do before[#before+1] = e.id end
  eq(table.concat(before, ' '), 'outlasted')
  M.notify(ms, {on='doorOpened', door='first-door', round=2})
  eq(M.notify(ms, {on='destroyed', object='second-door', kind='door', round=4}).revealed, nil, 'not with the earlier doors')
  local out = M.notify(ms, {on='doorOpened', door='reception-door', round=5})
  eq(out.revealed and out.revealed[1].id, 'vader-defeated', 'End of the Line reveals it')
  local after = {}
  for _,e in ipairs(M.endings(ms)) do after[#after+1] = e.id end
  eq(table.concat(after, ' '), 'vader-defeated outlasted')
end

print('Imperial Assault hidden ending tests passed')
