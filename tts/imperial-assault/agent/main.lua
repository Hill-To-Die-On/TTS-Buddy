-- Entry point for Buddy's Node host at an Imperial Assault table: TTSBuddy.handle(requestJson) returns a JSON string
-- (protocol version 2, docs/multi-seat.md; hello also answers a version 1 client so it can tell what this speaks).
-- The state lives in TTSBuddy.imperialAssault, so loading the agent again keeps a mission in progress, and another
-- game's agent state left on the table from an earlier attach is not touched.
TTSBuddy = TTSBuddy or {}
TTSBuddy.agent = IAAgent.VERSION
-- A newer agent installed over an older one's state carries it over on purpose (a mission or campaign in progress goes
-- on), but drops what the old code worked out (caches, its board) and checks the table before any turn
-- (IAAgent.reinstalled).
if TTSBuddy.imperialAssault then IAAgent.reinstalled(TTSBuddy.imperialAssault) else TTSBuddy.imperialAssault = IAAgent.newState() end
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
    view=function(req) A.tick(st, T); return A.view(st, T, req.seat, req) end,
    act=function(req) A.tick(st, T); local res = A.act(st, T, req); A.refresh(st, T); return res end,
    control=function(req) A.tick(st, T); return A.control(st, T, req) end,
    chat=Workshop.chat.handler,
  }, requestJson, {version=2, anyVersion={hello=true}})
end

local function jsonString(s)
  return '"'..string.gsub(tostring(s), '[%c"\\]', function(c) return string.format('\\u%04x', string.byte(c)) end)..'"'
end

local function clock() local ok, t = pcall(os.clock); return ok and t or 0 end

-- Never raises: any failure comes back as {"ok":false,"error":...}, echoing callId when the request had one. A reply
-- too big for Buddy's bridge comes back as such an error too, and a slow request is said at the table, once for its
-- kind and revision (the overnight run's Under Siege stalled with neither seen).
function TTSBuddy.handle(requestJson)
  local started = clock()
  local ok, out = pcall(dispatch, requestJson)
  local okId, req = pcall(function() return Workshop.json.decode(requestJson) end)
  if type(req)~='table' then okId, req = false, nil end
  local what = okId and (tostring(req.op)..(req.seat and (' for '..tostring(req.seat)) or '')) or 'a request'
  local st, T = TTSBuddy.context()
  local took = clock()-started
  if took>IAAgent.SLOW then
    local key = what..'@'..tostring(st.revision)
    st.slowSaid = st.slowSaid or {}
    if not st.slowSaid[key] then
      st.slowSaid[key] = true
      pcall(IAAgent.say, st, T, string.format('Buddy took %.1f seconds to answer %s (round %s).', took, what, tostring(st.play and st.play.s.round or 0)))
    end
  end
  if ok and type(out)=='string' and #out>IAAgent.MAX_REPLY then
    ok, out = false, 'its reply to '..what..' was '..#out..' bytes, too large to send to Buddy'
    pcall(IAAgent.say, st, T, 'Buddy\'s reply to '..what..' is too large to send ('..#out..' bytes); please tell the developers.')
  end
  if ok and type(out)=='string' then return out end
  local callId = ''
  if okId and (type(req.callId)=='string' or type(req.callId)=='number') then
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
