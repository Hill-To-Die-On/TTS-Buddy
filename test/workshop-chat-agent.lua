-- Each game's agent bundle answers the chat op and hooks onChat when it loads (docs/table-chat.md).
-- arg[1] is an agent bundle and arg[2] the protocol it speaks; src/run-lua.js runs this once per game.
local bundle = assert(arg and arg[1], 'run this through src/run-lua.js, which builds the agent bundles')
local protocol = tonumber(arg[2]) or 1
local modCalls = 0
onChat = function(message, p) modCalls = modCalls+1 end
local said = {}
printToAll = function(text) said[#said+1] = text end
printToColor = function(text, to) said[#said+1] = to..'>'..text end
dofile(bundle)
local J = Workshop.json
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function call(req) req.protocol = protocol; return J.decode(TTSBuddy.handle(J.encode(req))) end

onChat('Gaarkhan, charge the officer', {color='Blue', steam_name='Somebody'})
eq(modCalls, 1, "the mod's own onChat still runs")
local res = call{op='chat', after=0}
eq(res.ok, true, tostring(res.error)); eq(res.protocol, protocol)
eq(#res.events, 1); eq(res.events[1].colour, 'Blue'); eq(res.events[1].text, 'Gaarkhan, charge the officer')
res = call{op='chat', after=res.seq, sayId='a1', say={{label='Buddy (Red)', text='Right, I will.'}}}
eq(res.ok, true); eq(#res.events, 0); eq(said[#said], 'Buddy (Red): Right, I will.')

-- Loading the bundle again (Buddy re-attaching) keeps the messages and wraps onChat only once.
dofile(bundle)
onChat('again', {color='Blue'})
eq(modCalls, 2, 'the mod handler runs once per message after a reload')
res = call{op='chat', after=0}
eq(#res.events, 2, 'the chat log survives a reload')
print('Agent chat op tests passed')
