-- Buddy in the table chat, the table side (docs/table-chat.md). Game-independent; every game's agent bundle has it.
--
-- The hook: the global onChat is wrapped once. The mod's own handler, if it had one, runs first with the same
-- arguments and its result goes back to TTS unchanged. A message the mod hid (it returned false) is not read. If the
-- mod's handler fails, Buddy still reads the message, keeps the error in TTSBuddyChatHook.lastError and raises
-- nothing. Loading the agent again only points the wrapper at the new state.
--
-- The op: chat {after, say, sayId} returns the messages newer than after, and prints each say line, labelled, to
-- everyone or privately to one colour. A repeated sayId prints nothing, so a re-sent request never says a line twice.
-- Only the speaker's colour and the cleaned text are kept: never the player's Steam name.
Workshop = Workshop or {}
-- In a do block: the Horrified and Flamme Rouge bundles are one chunk, near Lua's limit of 200 locals.
do
local C = {}
Workshop.chat = C
C.KEEP = 40
C.TEXT_LIMIT = 300
C.SAY_LIMIT = 240
C.LABEL_LIMIT = 60
C.LINES_LIMIT = 8
C.COLOURS = {White=true, Brown=true, Red=true, Orange=true, Yellow=true, Green=true, Teal=true, Blue=true, Purple=true,
  Pink=true, Grey=true, Black=true}

function C.newState() return {events={}, seq=0, lastSayId=nil} end

local function clean(text, limit)
  if type(text)~='string' then return nil end
  local out = string.gsub(text, '%c', ' ')
  out = string.gsub(out, '%s+', ' ')
  out = string.gsub(out, '^ ', '')
  out = string.gsub(out, ' $', '')
  if #out>limit then out = string.sub(out, 1, limit) end
  if out=='' then return nil end
  return out
end
C.clean = clean

function C.record(st, message, sender)
  local text = clean(message, C.TEXT_LIMIT)
  local colour = type(sender)=='table' and sender.color or nil
  if not text or type(colour)~='string' then return end
  st.seq = st.seq+1
  st.events[#st.events+1] = {seq=st.seq, colour=colour, text=text}
  while #st.events>C.KEEP do table.remove(st.events, 1) end
end

-- One wrapper per Lua state, kept in TTSBuddyChatHook so loading the agent again doesn't wrap the wrapper.
function C.install(st)
  local hook = TTSBuddyChatHook
  if not (type(hook)=='table' and hook.wrapper~=nil and onChat==hook.wrapper) then
    hook = {previous=onChat, state=st}
    hook.wrapper = function(message, sender)
      local result = nil
      local previous = hook.previous
      if type(previous)=='function' then
        local ok, value = pcall(previous, message, sender)
        -- A failing mod handler (Imperial Assault 3D's raises on short words such as "help") must not cost Buddy the
        -- message or break TTS's chat: the failure is kept for diagnostics and the message shows as usual.
        if ok then result = value else hook.lastError = tostring(value) end
      end
      if result==false then return false end
      pcall(C.record, hook.state, message, sender)
      return result
    end
    TTSBuddyChatHook = hook
    onChat = hook.wrapper
  end
  hook.state = st
end

local function speak(line)
  local text = line.label..': '..line.text
  if line.to then
    if type(printToColor)~='function' then return false end
    return (pcall(printToColor, text, line.to, {0.75, 0.9, 1}))
  end
  if type(printToAll)~='function' then return false end
  return (pcall(printToAll, text, {0.75, 0.9, 1}))
end

function C.op(st, req)
  local after = req.after
  if after==nil then after = 0 end
  if type(after)~='number' then return {ok=false, error='after must be a number.'} end
  local said = 0
  if req.say~=nil then
    if type(req.say)~='table' then return {ok=false, error='say must be a list.'} end
    if type(req.sayId)~='string' and type(req.sayId)~='number' then return {ok=false, error='say needs a sayId.'} end
    if #req.say>C.LINES_LIMIT then return {ok=false, error='At most '..C.LINES_LIMIT..' lines at once.'} end
    local lines = {}
    for i,line in ipairs(req.say) do
      local text = type(line)=='table' and clean(line.text, C.SAY_LIMIT) or nil
      local label = type(line)=='table' and clean(line.label, C.LABEL_LIMIT) or nil
      local to = type(line)=='table' and line.to or nil
      if not text or not label then return {ok=false, error='Line '..i..' has no text or label.'} end
      if to~=nil and not (type(to)=='string' and C.COLOURS[to]) then return {ok=false, error='Line '..i..' is to an unknown colour.'} end
      lines[i] = {text=text, label=label, to=to}
    end
    local id = tostring(req.sayId)
    if id~=st.lastSayId then
      st.lastSayId = id
      for _,line in ipairs(lines) do if speak(line) then said = said+1 end end
    end
  end
  local events = {}
  for _,e in ipairs(st.events) do
    if e.seq>after then events[#events+1] = {seq=e.seq, colour=e.colour, text=e.text} end
  end
  return {ok=true, events=events, seq=st.seq, said=said}
end

-- For a game's main.lua: one chat log per table, shared by whichever game's agent is loaded, hooked at load.
function C.attach()
  TTSBuddy = TTSBuddy or {}
  TTSBuddy.chat = TTSBuddy.chat or C.newState()
  C.install(TTSBuddy.chat)
  return TTSBuddy.chat
end
function C.handler(req) return C.op(C.attach(), req) end
end
