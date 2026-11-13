-- Entry point for Buddy's Node host: TTSBuddy.handle(requestJson) returns a JSON string (protocol version 1).
-- Loading the agent again replaces the functions but keeps TTSBuddy.state, so a race in progress carries on.
TTSBuddy = TTSBuddy or {}
TTSBuddy.agent = FlammeRougeAgent.VERSION
TTSBuddy.state = TTSBuddy.state or FlammeRougeAgent.newState()
-- Buddy in the table chat (docs/table-chat.md): hook onChat, keeping the mod's own.
Workshop.chat.attach()

function TTSBuddy.context() return TTSBuddy.state, Workshop.tts(), FlammeRougeProfile end

local function dispatch(requestJson)
  local A = FlammeRougeAgent
  local st, T, P = TTSBuddy.context()
  return Workshop.protocol.handle(st.receipts, {
    hello=function() return A.hello(st, T, P) end,
    view=function() A.tick(st, T, P); return A.view(st, T, P) end,
    act=function(req) return A.act(st, T, P, req) end,
    control=function(req) return A.control(st, T, P, req) end,
    chat=Workshop.chat.handler,
  }, requestJson)
end

-- A plain JSON string, written without the agent's own JSON code in case that is what failed.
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
  return '{"ok":false,"protocol":1,"error":'..jsonString('The table agent hit a problem: '..tostring(out))..callId..'}'
end

function TTSBuddy.tick()
  local st, T, P = TTSBuddy.context()
  FlammeRougeAgent.tick(st, T, P)
end

-- Called by the on-table button (UI onClick). TTS passes the clicking player, a value and the button id.
function TTSBuddyClick(player, value, id)
  local st, T, P = TTSBuddy.context()
  FlammeRougeAgent.click(st, T, P, player and player.color, id)
end
