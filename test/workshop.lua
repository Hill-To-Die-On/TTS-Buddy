-- Game-independent Workshop pieces: JSON and the TTS token geometry.
dofile('tts/workshop/json.lua')
dofile('tts/workshop/geometry.lua')
local J, G = Workshop.json, Workshop.geometry
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function near(a,b,tol,label) assert(math.abs(a-b)<=(tol or 1e-6),(label or 'value')..': '..tostring(a)..' not near '..tostring(b)) end

-- Encoding is deterministic: object keys sorted, sequences as arrays, whole numbers without a decimal point.
eq(J.encode({b=1, a={3,2.5,'x'}, c=true}), '{"a":[3,2.5,"x"],"b":1,"c":true}')
eq(J.encode({}), '{}', 'an unmarked empty table is an object')
eq(J.encode(J.array({})), '[]', 'a marked empty table is an array')
eq(J.encode({winner=J.null, list=J.array({})}), '{"list":[],"winner":null}')
eq(J.encode('say "hi"\n\\ \1'), '"say \\"hi\\"\\n\\\\ \\u0001"')
eq(J.encode(4/2), '2', 'whole floats print as integers')
eq(J.encode(-0.25), '-0.25')
eq(J.encode({[1]='a',[3]='c'}), '{"1":"a","3":"c"}', 'a sparse table is an object with string keys')
print('Workshop JSON encode tests passed')

local v = J.decode('{"op":"act","n":-12.5e1,"list":[1,"two",false,null,{"x":[]}],"s":"a\\"b\\u00e9\\n","t":true}')
eq(v.op,'act'); eq(v.n,-125); eq(v.list[1],1); eq(v.list[2],'two'); eq(v.list[3],false); eq(v.list[4],nil)
eq(#v.list[5].x,0); eq(v.s,'a"b\195\169\n'); eq(v.t,true)
eq(J.decode('  "plain"  '),'plain')
for _,bad in ipairs({'', '{', '{"a":}', '[1,]', '{"a" 1}', 'nul', '"open', '{} x'}) do
  assert(not pcall(J.decode, bad), 'rejects '..bad)
end
local again = J.decode(J.encode({a={1,2,{b='c'}}, d='e'}))
eq(again.a[3].b,'c'); eq(again.d,'e')
print('Workshop JSON decode tests passed')

-- Custom tokens are sized by image area: world units per pixel = C * scale / sqrt(width * height).
local shape = {w=400, h=100}
near(G.unitsPerPixel(shape, 2), G.TOKEN_C*2/200)
-- At rotation 0 the image's right edge points to -x and its bottom edge to +z (the image faces a player at +z).
local t0 = {pos={x=10, y=1, z=5}, rot={x=0, y=0, z=0}, scale=2}
local k = G.unitsPerPixel(shape, 2)
local x, z = G.toWorld(t0, shape, 400, 50); near(x, 10-200*k); near(z, 5)
x, z = G.toWorld(t0, shape, 200, 100); near(x, 10); near(z, 5+50*k)
-- A quarter turn sends local +z (image down) to +x, as Unity rotates about Y.
local t90 = {pos={x=0, y=1, z=0}, rot={x=0, y=90, z=0}, scale=2}
x, z = G.toWorld(t90, shape, 200, 100); near(x, 50*k); near(z, 0)
local hx, hz = G.headingToWorld(t90, 0, 1); near(hx, 1); near(hz, 0)
-- A token turned over (rotZ 180) is mirrored across its long axis.
local flipped = {pos={x=0, y=1, z=0}, rot={x=0, y=0, z=180}, scale=2}
x, z = G.toWorld(flipped, shape, 400, 50); near(x, 200*k); near(z, 0)
hx, hz = G.headingToWorld(flipped, 1, 0); near(hx, 1); near(hz, 0)
-- Right of the direction of travel, seen from above.
local rx, rz = G.rightOf(0, 1); near(rx, 1); near(rz, 0)
rx, rz = G.rightOf(-1, 0); near(rx, 0); near(rz, 1)
near(G.headingAngle(1, 0), 90); near(G.headingAngle(0, -1), 180)
print('Workshop geometry tests passed')

-- The game-independent table survey: compact JSON pages of any table, within the reply limit.
dofile('tts/workshop/tts.lua')
dofile('test/fake-tts.lua')
dofile('tts/workshop/survey.lua')
local Survey = Workshop.survey
local W = FakeTTS.new({players={{color='Red', host=true}}})
W.addHand('Red', {x=0, y=5, z=-36, rotY=0})
W.addHand('Blue', {x=-48, y=5, z=-16, rotY=90})
W.globalScript = 'function onLoad() end\nfunction startGame(player) end\nlocal function hidden() end'
W.tabs = {{title='How to play', body='Some instructions.'}}
W.make{guid='board1', type='Tile', name='Custom_Tile', nickname='Board', pos={x=0, y=1, z=0}, locked=true, script='function onLoad()\nend\nfunction startgame()\nend'}
W.make{guid='hero01', type='Figurine', name='Figurine_Custom', nickname='Explorer', description='Starts at the Docks', tags={'hero'}, pos={x=3.333, y=1.7, z=-4.25}}
W.make{guid='deck01', type='Deck', name='DeckCustom', nickname='Monster Cards', pos={x=-1, y=1.2, z=19}, rot={x=0, y=180, z=180}, cards={11, 12, 13}, cardNames={'Bite', 'Howl', 'Bite'}}
W.make{guid='card01', type='Card', name='Card', nickname='Secret plan', description='Hidden text', cardId=21, pos={x=5, y=1, z=5}, rot={x=0, y=0, z=180}}
W.make{guid='card02', type='Card', name='Card', nickname='Open perk', cardId=22, pos={x=6, y=1, z=5}}
W.make{guid='card03', type='Card', name='Card', nickname='In my hand', cardId=23, pos={x=1, y=5, z=-36}}
W.make{guid='pdf001', type='Generic', name='Custom_PDF', pos={x=40, y=1, z=27}, url='https://example.invalid/rules.pdf'}
-- As seen live in TTS 14.2.2: a PDF's getCustomObject() is empty, and its URL is in its saved data.
W.make{guid='pdf002', type='Tile', name='Custom_PDF', pos={x=41, y=1, z=28}, pdfData='https://example.invalid/second.pdf'}
W.make{guid='bag001', type='Bag', name='Custom_Model_Bag', nickname='Item Token Bag', pos={x=-19, y=1, z=16}, contents={'Torch', 'Kite'}, buttons={{label='Draw', click_function='drawItem'}}}
for i=1,40 do W.make{guid=string.format('tok%03d', i), type='Tile', name='Custom_Token', nickname='Token '..i, pos={x=i, y=1, z=10}} end
W.install()
local T = Workshop.tts()
local first = J.decode(J.encode(Survey.page(T, {maxBytes=2500})))
eq(first.total, 49, 'every object is counted')
assert(#first.objects>0 and #first.objects<first.total, 'a small budget gives a partial page')
assert(#J.encode(first)<=2500+400, 'a page stays near its byte budget')
eq(first.cursor, 1); eq(first.next, #first.objects+1)
eq(first.table.objects, 49); eq(first.table.seats[1].colour, 'Blue'); eq(first.table.seats[2].colour, 'Red')
eq(first.table.seated[1], 'Red'); eq(first.table.global.functions[2], 'startGame'); eq(first.table.tabs[1].title, 'How to play')
eq(first.table.tabs[1].body, nil, 'notebook text only on request')
local all, cursor, pages = {}, 1, 0
repeat
  local page = J.decode(J.encode(Survey.page(T, {cursor=cursor, maxBytes=2500})))
  pages = pages+1
  assert(page.table==nil or cursor==1, 'table facts only on the first page')
  for _,o in ipairs(page.objects) do all[o.g] = o end
  cursor = page.next
until not cursor
assert(pages>1, 'the table took several pages')
local count = 0 for _ in pairs(all) do count = count+1 end
eq(count, 49, 'the pages cover every object once')
local hero = all.hero01
eq(hero.k, 'Explorer'); eq(hero.d, 'Starts at the Docks'); eq(hero.tg[1], 'hero'); eq(hero.p.x, 3.33); eq(hero.p.z, -4.25)
eq(all.board1.l, true); eq(all.board1.fn[2], 'startgame'); eq(all.board1.sc, #'function onLoad()\nend\nfunction startgame()\nend')
eq(all.pdf001.url, 'https://example.invalid/rules.pdf')
eq(all.pdf002.url, 'https://example.invalid/second.pdf', 'a PDF URL from its saved data')
eq(all.bag001.b[1].fn, 'drawItem'); eq(all.bag001.b[1].label, 'Draw'); eq(all.bag001.q, 2)
-- Hidden by default: what is inside decks and bags, face-down card faces, and anything in a hand.
eq(all.deck01.q, 3); eq(all.deck01.c, nil, 'no deck contents unless asked'); eq(all.deck01.f, true)
eq(all.card01.k, nil, 'a face-down card keeps its name'); eq(all.card01.d, nil); eq(all.card01.f, true)
eq(all.card02.k, 'Open perk', 'a face-up card shows its name')
eq(all.card03.h, 'Red', 'a card in a hand is marked with its hand'); eq(all.card03.k, nil, 'and its face is not shown')
eq(all.bag001.c, nil)
-- On request (setup surveys): contents as counts, never in order.
local open = J.decode(J.encode(Survey.page(T, {maxBytes=60000, contents=true, text=true})))
local byGuid = {} for _,o in ipairs(open.objects) do byGuid[o.g] = o end
eq(byGuid.deck01.c.Bite, 2); eq(byGuid.deck01.c.Howl, 1); eq(byGuid.bag001.c.Torch, 1)
eq(open.table.tabs[1].body, 'Some instructions.'); eq(open.next, nil, 'a big budget fits the whole table')
eq(byGuid.card01.k, nil, 'face-down cards stay hidden even then')
print('Workshop table survey tests passed')

-- The survey-only agent: one global, no event handlers or UI, so the mod's own scripts are left alone.
local before = {}
for k in pairs(_G) do before[k] = true end
dofile('tts/workshop/survey-main.lua')
local added = {}
for k in pairs(_G) do if not before[k] then added[#added+1] = k end end
table.sort(added)
eq(table.concat(added, ','), 'TTSBuddySurvey', 'the survey agent adds only its own global')
local reply = J.decode(TTSBuddySurvey.page('{"cursor":1,"maxBytes":3000,"callId":"s1"}'))
eq(reply.ok, true); eq(reply.callId, 's1'); eq(reply.total, 49); assert(reply.next and #reply.objects>0)
local bad = J.decode(TTSBuddySurvey.page('not json')); eq(bad.ok, false)
local okCall = pcall(TTSBuddySurvey.page, nil); assert(okCall, 'never raises')
print('Workshop survey agent tests passed')

dofile('test/horrified.lua')
