-- A small JSON encoder and decoder for the table agent. It runs in TTS (MoonSharp, Lua 5.2 style) and in
-- Fengari, gives the same text for the same data (object keys sorted), and never touches TTS's own JSON.
Workshop = Workshop or {}
local J = {}
Workshop.json = J

J.null = setmetatable({}, {__tostring=function() return 'null' end})
local ARRAY = {}
-- Marks a table as an array, so an empty one encodes as [] rather than {}.
function J.array(t) return setmetatable(t or {}, ARRAY) end
-- Text that is already JSON, spliced in as it stands: a part of a reply that hasn't changed since it was last encoded.
local RAW = {}
function J.raw(text) return setmetatable({json=text}, RAW) end

local escapes = {['"']='\\"', ['\\']='\\\\', ['\b']='\\b', ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'}
local function quote(s)
  return '"'..string.gsub(s, '[%c"\\]', function(c) return escapes[c] or string.format('\\u%04x', string.byte(c)) end)..'"'
end

local function isArray(t)
  if getmetatable(t)==ARRAY then return true end
  local n = 0
  for _ in pairs(t) do n = n+1 end
  if n==0 then return false end
  for i=1,n do if t[i]==nil then return false end end
  return true
end

local function number(x)
  if x~=x or x==math.huge or x==-math.huge then error('JSON cannot hold '..tostring(x)) end
  if x==math.floor(x) and math.abs(x)<2^53 then return string.format('%d', x) end
  return string.format('%.14g', x)
end

local encodeValue = nil
local function encodeTable(t, seen)
  if seen[t] then error('JSON cannot hold a table that contains itself') end
  seen[t] = true
  local out = {}
  if isArray(t) then
    for i=1,#t do out[i] = encodeValue(t[i], seen) end
    seen[t] = nil
    return '['..table.concat(out, ',')..']'
  end
  local keys = {}
  for k in pairs(t) do keys[#keys+1] = tostring(k) end
  table.sort(keys)
  for _,k in ipairs(keys) do
    local value = t[k]
    if value==nil then value = t[tonumber(k)] end
    out[#out+1] = quote(k)..':'..encodeValue(value, seen)
  end
  seen[t] = nil
  return '{'..table.concat(out, ',')..'}'
end

function encodeValue(v, seen)
  if v==nil or v==J.null then return 'null' end
  local kind = type(v)
  if kind=='boolean' then return v and 'true' or 'false' end
  if kind=='number' then return number(v) end
  if kind=='string' then return quote(v) end
  if kind=='table' and getmetatable(v)==RAW then return v.json end
  if kind=='table' then return encodeTable(v, seen) end
  error('JSON cannot hold a '..kind)
end

function J.encode(v) return encodeValue(v, {}) end

-- Decoding. JSON null becomes nil inside tables (so a missing field and a null field read the same).
local function fail(s, i, what) error(string.format('Bad JSON at character %d: %s', i, what)) end
local function skip(s, i) return (string.find(s, '[^ \t\r\n]', i)) or #s+1 end

local function utf8char(code)
  if code<0x80 then return string.char(code) end
  if code<0x800 then return string.char(0xC0+math.floor(code/64), 0x80+code%64) end
  return string.char(0xE0+math.floor(code/4096), 0x80+math.floor(code/64)%64, 0x80+code%64)
end

local decodeValue = nil
local function decodeString(s, i)
  local out, j = {}, i+1
  while true do
    local c = string.sub(s, j, j)
    if c=='' then fail(s, i, 'unfinished string') end
    if c=='"' then return table.concat(out), j+1 end
    if c=='\\' then
      local e = string.sub(s, j+1, j+1)
      local simple = ({['"']='"', ['\\']='\\', ['/']='/', b='\b', f='\f', n='\n', r='\r', t='\t'})[e]
      if simple then out[#out+1] = simple; j = j+2
      elseif e=='u' then
        local hex = string.sub(s, j+2, j+5)
        if not string.match(hex, '^%x%x%x%x$') then fail(s, j, 'bad \\u escape') end
        out[#out+1] = utf8char(tonumber(hex, 16)); j = j+6
      else fail(s, j, 'bad escape') end
    elseif string.byte(c)<32 then fail(s, j, 'control character in string')
    else out[#out+1] = c; j = j+1 end
  end
end

local function decodeNumber(s, i)
  local text = string.match(s, '^-?%d+%.?%d*[eE]?[-+]?%d*', i)
  local value = text and tonumber(text)
  if not value then fail(s, i, 'bad number') end
  return value, i+#text
end

local literals = {['true']=true, ['false']=false}
function decodeValue(s, i)
  i = skip(s, i)
  local c = string.sub(s, i, i)
  if c=='{' then
    local obj = {}
    i = skip(s, i+1)
    if string.sub(s, i, i)=='}' then return obj, i+1 end
    while true do
      if string.sub(s, i, i)~='"' then fail(s, i, 'expected a key') end
      local key; key, i = decodeString(s, i)
      i = skip(s, i)
      if string.sub(s, i, i)~=':' then fail(s, i, 'expected :') end
      local value; value, i = decodeValue(s, i+1)
      if value~=J.null then obj[key] = value end
      i = skip(s, i)
      local d = string.sub(s, i, i)
      if d=='}' then return obj, i+1 end
      if d~=',' then fail(s, i, 'expected , or }') end
      i = skip(s, i+1)
    end
  elseif c=='[' then
    local arr, n = {}, 0
    i = skip(s, i+1)
    if string.sub(s, i, i)==']' then return arr, i+1 end
    while true do
      local value; value, i = decodeValue(s, i)
      n = n+1
      if value~=J.null then arr[n] = value end
      i = skip(s, i)
      local d = string.sub(s, i, i)
      if d==']' then return arr, i+1 end
      if d~=',' then fail(s, i, 'expected , or ]') end
      i = i+1
    end
  elseif c=='"' then return decodeString(s, i)
  elseif c=='-' or string.match(c, '%d') then return decodeNumber(s, i)
  else
    for word,value in pairs(literals) do
      if string.sub(s, i, i+#word-1)==word then return value, i+#word end
    end
    if string.sub(s, i, i+3)=='null' then return J.null, i+4 end
    fail(s, i, 'unexpected '..(c=='' and 'end' or c))
  end
end

function J.decode(s)
  if type(s)~='string' then error('JSON text must be a string') end
  local value, i = decodeValue(s, 1)
  if skip(s, i)<=#s then fail(s, i, 'extra text') end
  if value==J.null then return nil end
  return value
end
