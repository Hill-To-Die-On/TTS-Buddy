-- The Imperial Assault table agent shares one Lua state with the mod's Global script (docs/notes/imperial-assault-mod-features.md,
-- section H). The mod sets many global names, most by accident; the agent must never assign to any of them. This puts a
-- sentinel on each name before the agent bundle loads, then checks every sentinel after the load and again after the
-- fake table is set up and the agent has answered its main requests. The one deliberate wrap is onChat
-- (tts/workshop/chat.lua), which must still call the mod's own handler and hand back its result. Run by src/run-lua.js
-- with the agent bundle.
local bundle = arg and arg[1]
assert(bundle, 'pass the Imperial Assault agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile('test/fake-imperial-assault.lua')

local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end

-- Names the mod's Global script sets: functions, data, stray variables and the tracker and event functions.
local DATA = {'Cards', 'Maps', 'Menu', 'Threat', 'Round', 'data', 'Data', 'pf', 'color', 'prefix', 'options', 'Flip', 'hits',
  'stats', 'to', 'temp', 'units', 'cardguid', 'f', 'cp', 'cardo', 'bomb'}
local FUNCTIONS = {'Spawn', 'Start', 'Sort', 'Location', 'Null', 'update', 'setThreat', 'setRound', 'setThreatLevel', 'setCredits',
  'setXP', 'getThreat', 'getRound', 'getThreatLevel', 'flipATs', 'toggleAT', 'LoadMap', 'clearmap', 'SpawnDice', 'ClearDice',
  'onObjectLeaveContainer', 'onSave', 'onload'}

local sentinel = {}
for _,name in ipairs(DATA) do
  local value = {sentinel=name}
  sentinel[name] = value
  _G[name] = value
end
for _,name in ipairs(FUNCTIONS) do
  local value = function() return 'the mod\'s '..name end
  sentinel[name] = value
  _G[name] = value
end
-- The mod's own chat handler: records what it was given and returns its own answer.
local chatSeen = {}
local modChat = function(message, sender) chatSeen[#chatSeen+1] = {message, sender}; return 'the mod\'s chat answer' end
onChat = modChat

local function names()
  local list = {}
  for _,name in ipairs(DATA) do list[#list+1] = name end
  for _,name in ipairs(FUNCTIONS) do list[#list+1] = name end
  return list
end
local function unchanged(label, expected)
  for _,name in ipairs(names()) do
    assert(rawequal(_G[name], expected[name]), label..': the global '..name..' was changed by the agent')
  end
end

-- 1. Loading the bundle ----------------------------------------------------------------------------------------------------
dofile(bundle)
unchanged('after loading the agent', sentinel)
assert(onChat~=modChat and type(onChat)=='function', 'onChat is wrapped by the table chat hook')
local wrapper = onChat

-- 2. Setting up the fake table (it installs its own versions of some of the mod's names) and talking to the agent ----------
local J, A = Workshop.json, IAAgent
local W = FakeTTS.imperialAssault(IAProfile, {modSetup='choosing'})
W.installIA()
TTSBuddy.imperialAssault = A.newState()
-- What each name holds now, the fake's own versions included; the agent may not change these either.
local before = {}
for _,name in ipairs(names()) do before[name] = _G[name] end
for _,name in ipairs(names()) do
  -- A name the fake left alone still holds the mod's sentinel.
  if not rawequal(before[name], sentinel[name]) then assert(type(before[name])=='function', name..' is replaced by a function in the fake table') end
end
local calls = 0
local function call(req)
  calls = calls+1
  req.protocol, req.callId = 2, calls
  local res = J.decode(TTSBuddy.handle(J.encode(req)))
  W.frame()
  return res
end
local hello = call{op='hello'}
eq(hello.ok, true, 'hello')
local seats = call{op='seats', assign={Blue='person', Red='buddy'}}
eq(seats.ok, true, 'seats')
local public = call{op='public'}
eq(public.ok, true, 'public')
local view = call{op='view', seat='Red'}
eq(view.ok, true, 'Red\'s view')
call{op='view', seat='Black'}
call{op='public'}
unchanged('after hello, seats, public and view', before)
assert(rawequal(onChat, wrapper), 'onChat is still the one wrapper')

-- 3. The chat wrapper calls the mod's handler and returns its result ------------------------------------------------------------
local sender = {color='Blue', steam_name='Someone'}
local answer = onChat('hello Buddy', sender)
eq(answer, 'the mod\'s chat answer', 'the mod\'s answer comes back through the wrapper')
eq(#chatSeen, 1, 'the mod\'s chat handler was called once')
eq(chatSeen[1][1], 'hello Buddy', 'the mod got the message'); assert(chatSeen[1][2]==sender, 'the mod got the sender')
unchanged('after a chat message', before)

-- 4. Loading the bundle a second time (a re-attach) still leaves the names alone ----------------------------------------------
dofile(bundle)
unchanged('after loading the agent again', before)
eq(onChat('again', sender), 'the mod\'s chat answer', 'the mod\'s handler still runs after a second load')
eq(#chatSeen, 2)

print('Imperial Assault namespace tests passed')
