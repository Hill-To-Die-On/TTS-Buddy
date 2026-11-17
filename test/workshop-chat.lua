-- Buddy in the table chat, the table side (docs/table-chat.md): the onChat hook and the chat op, game-independent.
dofile('tts/workshop/json.lua')
dofile('tts/workshop/chat.lua')
local C, J = Workshop.chat, Workshop.json
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..': "'..tostring(text)..'" lacks "'..part..'"') end

-- What TTS would print, publicly or to one colour.
local printed
local function fakeOutput()
  printed = {}
  printToAll = function(text, colour) printed[#printed+1] = {to='all', text=text, colour=colour} end
  printToColor = function(text, to, colour) printed[#printed+1] = {to=to, text=text, colour=colour} end
end
local function player(colour) return {color=colour, steam_name='Somebody Real', seated=true} end

-- 1. With no onChat of the mod's own, the hook records messages and lets them show.
do
  onChat = nil; TTSBuddyChatHook = nil; fakeOutput()
  local st = C.newState()
  C.install(st)
  eq(type(onChat), 'function', 'the hook is in place')
  eq(onChat('hello Buddy', player('Blue')), nil, 'the message still shows')
  local res = C.op(st, {after=0})
  eq(#res.events, 1, 'one event'); eq(res.events[1].colour, 'Blue'); eq(res.events[1].text, 'hello Buddy'); eq(res.seq, 1)
  eq(res.events[1].name, nil, "the player's Steam name is never kept")
  local encoded = J.encode(res)
  assert(not string.find(encoded, 'Somebody Real', 1, true), 'no Steam name anywhere in the reply')
  eq(#C.op(st, {after=1}).events, 0, 'nothing newer than seq 1')
end

-- 2. The mod's own onChat still runs first with the same arguments; its result is passed back; a hidden message
-- (the mod returned false) is not read; a message whose mod handler fails is still read, and the failure is kept
-- for diagnostics instead of being raised into TTS's chat.
do
  TTSBuddyChatHook = nil; fakeOutput()
  local calls = {}
  onChat = function(message, p)
    calls[#calls+1] = message..'|'..p.color
    if message=='ClearMap' then return nil end
    if message=='secret command' then return false end
    if message=='boom' then error('mod failure') end
    return true
  end
  local st = C.newState()
  C.install(st)
  eq(onChat('ClearMap', player('Red')), nil, 'the mod result passes through (nil)')
  eq(onChat('nice move', player('Red')), true, 'the mod result passes through (true)')
  eq(onChat('secret command', player('Red')), false, 'a hidden message stays hidden')
  local ok, result = pcall(onChat, 'boom', player('Red'))
  assert(ok, 'a failing mod handler does not raise out of the hook: '..tostring(result))
  eq(result, nil, 'the message still shows')
  has(TTSBuddyChatHook.lastError, 'mod failure', 'the failure is kept')
  eq(#calls, 4, 'the mod saw every message'); eq(calls[1], 'ClearMap|Red')
  local res = C.op(st, {after=0})
  eq(#res.events, 3, 'only the hidden message is not read')
  eq(res.events[1].text, 'ClearMap'); eq(res.events[2].text, 'nice move'); eq(res.events[3].text, 'boom')

  -- Loading the agent again wraps once: the mod's handler still runs exactly once per message.
  local st2 = C.newState()
  C.install(st2); C.install(st2)
  calls = {}
  onChat('again', player('Red'))
  eq(#calls, 1, 'the mod handler runs once after several installs')
  eq(#C.op(st2, {after=0}).events, 1, 'the newest state records it')
end

-- 2b. Imperial Assault 3D's onChat (docs/notes/imperial-assault-mod-features.md, finding 4): any message of five
-- characters or fewer is read as a map-tile code, and one starting with h, j, e, c, t, b or l with no number after it
-- compares nil with a number and raises. Buddy must still read "help", "hi", "end", "back"; a code that parses is
-- the mod's own and still reaches the mod.
do
  TTSBuddyChatHook = nil; fakeOutput()
  local tiles = {}
  onChat = function(message, p)
    if string.len(message)>5 then return end
    local box = string.lower(string.sub(message, 1, 1))
    local number = tonumber(string.sub(message, 2, 3)) or tonumber(string.sub(message, 2, 2))
    if string.find('hjectbl', box, 1, true) then
      if number>0 then tiles[#tiles+1] = box..number end
    end
  end
  local st = C.newState()
  C.install(st)
  for _,word in ipairs({'help', 'hi', 'end', 'back', 'thx', 'cool', 'c5'}) do
    local ok, err = pcall(onChat, word, player('Blue'))
    assert(ok, word..' broke the chat hook: '..tostring(err))
  end
  local res = C.op(st, {after=0})
  eq(#res.events, 7, 'every short message is read')
  eq(res.events[1].text, 'help'); eq(res.events[4].text, 'back')
  eq(#tiles, 1, "the mod's own tile code still works"); eq(tiles[1], 'c5')
  assert(TTSBuddyChatHook.lastError, "the mod's failure is kept for diagnostics")
end

-- 3. Text is cleaned and capped; a message from no seat (a spectator, Grey) is still kept with its colour; the
-- buffer keeps the newest 40.
do
  onChat = nil; TTSBuddyChatHook = nil; fakeOutput()
  local st = C.newState()
  C.install(st)
  onChat('line\none\ttwo\0three', player('Green'))
  onChat(string.rep('x', 400), player('Grey'))
  onChat('   ', player('Green'))
  onChat(nil, player('Green'))
  onChat('no player', nil)
  local res = C.op(st, {after=0})
  eq(#res.events, 2, 'blank, missing text and no player are ignored')
  eq(res.events[1].text, 'line one two three', 'control characters become spaces')
  eq(#res.events[2].text, 300, 'capped at 300 characters'); eq(res.events[2].colour, 'Grey')
  for n=1,50 do onChat('m'..n, player('Blue')) end
  res = C.op(st, {after=0})
  eq(#res.events, 40, 'the newest 40 are kept'); eq(res.events[40].text, 'm50'); eq(res.seq, 52)
  eq(#C.op(st, {after=50}).events, 2, 'after counts by seq')
end

-- 4. say prints each line publicly or privately, labelled and cleaned; a repeated sayId prints nothing; bad lines
-- are refused without printing anything.
do
  onChat = nil; TTSBuddyChatHook = nil; fakeOutput()
  local st = C.newState()
  local res = C.op(st, {after=0, sayId='s1', say={
    {label='Buddy (Blue)', text='Shall I guide Maria to the Barn? Say yes and I will.'},
    {label='Buddy (Blue)', text='Your best move is to pick up the red 4.', to='Red'},
  }})
  eq(res.ok, true); eq(res.said, 2)
  eq(#printed, 2); eq(printed[1].to, 'all'); has(printed[1].text, 'Buddy (Blue): Shall I guide Maria')
  eq(printed[2].to, 'Red'); has(printed[2].text, 'Buddy (Blue): Your best move')
  C.op(st, {after=0, sayId='s1', say={{label='Buddy (Blue)', text='Shall I guide Maria to the Barn?'}}})
  eq(#printed, 2, 'a repeated sayId prints nothing')
  C.op(st, {after=0, sayId='s2', say={{label='Buddy\n(Blue)', text=string.rep('y', 300)..'\n'}}})
  eq(#printed, 3); eq(printed[3].text, 'Buddy (Blue): '..string.rep('y', 240), 'trimmed to 240 and cleaned')
  local bad = C.op(st, {after=0, say={{label='Buddy', text='no sayId'}}})
  eq(bad.ok, false, 'say needs a sayId'); eq(#printed, 3)
  bad = C.op(st, {after=0, sayId='s3', say={{label='Buddy', text=''}}})
  eq(bad.ok, false, 'an empty line is refused'); eq(#printed, 3)
  bad = C.op(st, {after=0, sayId='s4', say={{label='Buddy', text='hi', to='Nobody'}}})
  eq(bad.ok, false, 'an unknown colour is refused'); eq(#printed, 3)
  local many = {}
  for n=1,9 do many[n] = {label='Buddy', text='line '..n} end
  bad = C.op(st, {after=0, sayId='s5', say=many})
  eq(bad.ok, false, 'at most 8 lines at once'); eq(#printed, 3)
  bad = C.op(st, {after='x'})
  eq(bad.ok, false, 'after must be a number')
end

-- 5. Without printToColor (an older build), a private line is not printed to everyone instead.
do
  onChat = nil; TTSBuddyChatHook = nil; fakeOutput(); printToColor = nil
  local st = C.newState()
  local res = C.op(st, {after=0, sayId='p1', say={{label='Buddy (Blue)', text='Only for Red.', to='Red'}}})
  eq(res.ok, true); eq(res.said, 0, 'nothing said'); eq(#printed, 0, 'never broadcast a private line')
end

print('Workshop chat tests passed')
