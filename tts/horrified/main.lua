-- Entry point for Buddy's Node host at a Horrified table: TTSBuddy.handle(requestJson) returns a JSON string
-- (protocol version 2, docs/multi-seat.md; hello also answers a version 1 client so it can tell what this speaks).
-- The Horrified state lives in TTSBuddy.horrified, so loading the agent again keeps a game in progress, and a
-- Flamme Rouge agent's state left on the table from an earlier attach is not touched.
TTSBuddy = TTSBuddy or {}
TTSBuddy.agent = HorrifiedAgent.VERSION
TTSBuddy.horrified = TTSBuddy.horrified or HorrifiedAgent.newState(HorrifiedProfile)
-- Buddy in the table chat (docs/table-chat.md): hook onChat, keeping the mod's own.
Workshop.chat.attach()

function TTSBuddy.context() return TTSBuddy.horrified, Workshop.tts(), HorrifiedProfile end

local function dispatch(requestJson)
  local A = HorrifiedAgent
  local st, T, P = TTSBuddy.context()
  return Workshop.protocol.handle(st.receipts, {
    hello=function() return A.hello(st, T, P) end,
    seats=function(req) A.tick(st, T, P); return A.seats(st, T, P, req) end,
    public=function() A.tick(st, T, P); return A.public(st, T, P) end,
    view=function(req) A.tick(st, T, P); return A.view(st, T, P, req.seat) end,
    act=function(req) return A.act(st, T, P, req) end,
    control=function(req) return A.control(st, T, P, req) end,
    teach=function(req) A.tick(st, T, P); return A.teach(st, T, P, req) end,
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

function TTSBuddy.tick()
  local st, T, P = TTSBuddy.context()
  HorrifiedAgent.tick(st, T, P)
end

-- Called by the on-table buttons (UI onClick). TTS passes the clicking player, a value and the button id.
function TTSBuddyClick(player, value, id)
  local st, T, P = TTSBuddy.context()
  local ok, err = pcall(HorrifiedAgent.click, st, T, P, player and player.color, id)
  if not ok then T.say('Buddy hit a problem with that button: '..tostring(err)) end
end
