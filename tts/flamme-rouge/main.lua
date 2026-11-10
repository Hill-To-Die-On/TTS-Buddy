-- Entry point for Buddy's Node host: TTSBuddy.handle(requestJson) returns a JSON string (protocol version 1).
-- Loading the agent again replaces the functions but keeps TTSBuddy.state, so a race in progress carries on.
TTSBuddy = TTSBuddy or {}
TTSBuddy.agent = FlammeRougeAgent.VERSION
TTSBuddy.state = TTSBuddy.state or FlammeRougeAgent.newState()

function TTSBuddy.context() return TTSBuddy.state, Workshop.tts(), FlammeRougeProfile end

function TTSBuddy.handle(requestJson)
  local A = FlammeRougeAgent
  local st, T, P = TTSBuddy.context()
  return Workshop.protocol.handle(st.receipts, {
    hello=function() return A.hello(st, T, P) end,
    view=function() A.tick(st, T, P); return A.view(st, T, P) end,
    act=function(req) return A.act(st, T, P, req) end,
    control=function(req) return A.control(st, T, P, req) end,
  }, requestJson)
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
