-- Entry point for Buddy's Node host at an Imperial Assault table: TTSBuddy.handle(requestJson) returns a JSON string
-- (protocol version 2, docs/multi-seat.md; hello also answers a version 1 client so it can tell what this speaks).
-- The state lives in TTSBuddy.imperialAssault, so loading the agent again keeps a mission in progress, and another
-- game's agent state left on the table from an earlier attach is not touched.
TTSBuddy = TTSBuddy or {}
TTSBuddy.agent = IAAgent.VERSION
TTSBuddy.imperialAssault = TTSBuddy.imperialAssault or IAAgent.newState()
-- Buddy in the table chat (docs/table-chat.md): hook onChat, keeping the mod's own.
Workshop.chat.attach()

function TTSBuddy.context() return TTSBuddy.imperialAssault, Workshop.tts() end

local function dispatch(requestJson)
  local A = IAAgent
  local st, T = TTSBuddy.context()
  return Workshop.protocol.handle(st.receipts, {
    hello=function() return A.hello(st, T) end,
    seats=function(req) A.tick(st, T); local res = A.seats(st, T, req); A.refresh(st, T); return res end,
    public=function() A.tick(st, T); return A.public(st, T) end,
    view=function(req) A.tick(st, T); return A.view(st, T, req.seat) end,
    act=function(req) A.tick(st, T); local res = A.act(st, T, req); A.refresh(st, T); return res end,
    control=function(req) A.tick(st, T); return A.control(st, T, req) end,
    chat=Workshop.chat.handler,
  }, requestJson, {version=2, anyVersion={hello=true}})
end

local function jsonString(s)
  return '"'..string.gsub(tostring(s), '[%c"\\]', function(c) return string.format('\\u%04x', string.byte(c)) end)..'"'
end

-- Never raises: any failure comes back as {"ok":false,"error":...}, echoing callId when the request had one.
function TTSBuddy.handle(requestJson)
  local ok, out = pcall(dispatch, requestJson)
  if ok and type(out)=='string' then return out end
  local callId = ''
  local okId, req = pcall(function() return Workshop.json.decode(requestJson) end)
  if okId and type(req)=='table' and (type(req.callId)=='string' or type(req.callId)=='number') then
    callId = ',"callId":'..(type(req.callId)=='number' and tostring(req.callId) or jsonString(req.callId))
  end
  return '{"ok":false,"protocol":2,"error":'..jsonString('The table agent hit a problem: '..tostring(out))..callId..'}'
end

-- The board's buttons (object buttons owned by Global): TTS calls click_function(object, playerColour, altClick).
for n=1,IAAgent.BUTTONS do
  _G['TTSBuddyIA'..n] = function(_, colour)
    local st, T = TTSBuddy.context()
    local ok, err = pcall(IAAgent.press, st, T, colour, n)
    if not ok then T.say('Buddy hit a problem with that button: '..tostring(err)) end
  end
end
