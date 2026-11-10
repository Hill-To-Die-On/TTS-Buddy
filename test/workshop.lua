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
