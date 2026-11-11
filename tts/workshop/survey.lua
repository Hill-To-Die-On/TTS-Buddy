-- A game-independent survey of whatever table is loaded: compact JSON-ready pages that fit the 64 KB reply limit.
-- It only reads. By default it leaves out what players couldn't see: what is inside decks and bags, the faces of
-- face-down cards and anything in a hand zone. A setup survey may ask for container contents, which come back as
-- counts by name, never in order. Short keys keep pages small:
--   g guid, t type, n internal name, k nickname, d description, tg tags, p position, r Y rotation, s scale,
--   l locked, f face down, q quantity, c contents (counts), sc script length, fn script functions, b buttons,
--   sn snap points, url custom URL (PDFs), h hand colour.
Workshop = Workshop or {}
local S = {}
Workshop.survey = S
S.DEFAULT_BYTES = 48000
S.DESCRIPTION_CHARS = 160
S.MAX_FUNCTIONS = 40

local function J() return Workshop.json end
-- TTS raises an error for a field an object doesn't have, so every optional read is guarded.
local function try(f, ...)
  if type(f)~='function' then return nil end
  local ok, value = pcall(f, ...)
  if ok then return value end
end
local function field(obj, name) local ok, value = pcall(function() return obj[name] end); if ok then return value end end
local function round(x, places) local m = 10^(places or 2); return math.floor(x*m+0.5)/m end
local function nonEmpty(s) return type(s)=='string' and s~='' and s or nil end
local function clip(s, n) if s and #s>n then return string.sub(s, 1, n) end return s end

function S.functionNames(src)
  local names = {}
  if type(src)~='string' then return names end
  for name in string.gmatch('\n'..src, '\n%s*function%s+([%w_%.:]+)%s*%(') do
    if #names<S.MAX_FUNCTIONS then names[#names+1] = name end
  end
  return names
end

local function contents(obj)
  local list = try(field(obj, 'getObjects'))
  if type(list)~='table' then return nil end
  local counts = {}
  for _,entry in ipairs(list) do
    local name = (type(entry)=='table' and nonEmpty(entry.name)) or '(unnamed)'
    counts[name] = (counts[name] or 0)+1
  end
  return counts
end

local function handObjects()
  local inHand = {}
  local colours = (Player and try(Player.getAvailableColors)) or {}
  for _,colour in ipairs(colours) do
    local p = Player[colour]
    for _,obj in ipairs((p and try(field(p, 'getHandObjects'))) or {}) do
      local guid = try(field(obj, 'getGUID'))
      if guid then inHand[guid] = colour end
    end
  end
  return inHand
end

-- One object as a compact entry. opts.contents asks for container contents (as counts).
function S.entry(obj, inHand, opts)
  local e = {g=try(field(obj, 'getGUID')), t=field(obj, 'type') or field(obj, 'tag'), n=field(obj, 'name')}
  local pos, rot = try(field(obj, 'getPosition')), try(field(obj, 'getRotation'))
  if pos then e.p = {x=round(pos.x or pos[1] or 0), y=round(pos.y or pos[2] or 0), z=round(pos.z or pos[3] or 0)} end
  if rot then e.r = round(rot.y or rot[2] or 0, 1) end
  local scale = try(field(obj, 'getScale'))
  if scale and math.abs((scale.x or scale[1] or 1)-1)>0.005 then e.s = round(scale.x or scale[1]) end
  if try(field(obj, 'getLock')) then e.l = true end
  local isCard, isDeck = e.t=='Card', e.t=='Deck'
  if (isCard or isDeck) and field(obj, 'is_face_down') then e.f = true end
  e.h = inHand[e.g]
  local hidden = e.h~=nil or (isCard and e.f)
  if not hidden then
    e.k = nonEmpty(try(field(obj, 'getName')))
    e.d = clip(nonEmpty(try(field(obj, 'getDescription'))), S.DESCRIPTION_CHARS)
  end
  local tags = try(field(obj, 'getTags'))
  if type(tags)=='table' and #tags>0 then e.tg = tags end
  if isDeck or e.t=='Bag' or e.t=='Infinite' then
    local q = try(field(obj, 'getQuantity'))
    if type(q)=='number' and q>=0 then e.q = q end
    if opts.contents and not hidden then e.c = contents(obj) end
  end
  local script = try(field(obj, 'getLuaScript'))
  if type(script)=='string' and #script>0 then
    e.sc = #script
    local names = S.functionNames(script)
    if #names>0 then e.fn = names end
  end
  local buttons = try(field(obj, 'getButtons'))
  if type(buttons)=='table' and #buttons>0 then
    e.b = {}
    for i,b in ipairs(buttons) do e.b[i] = {label=nonEmpty(b.label), fn=nonEmpty(b.click_function)} end
  end
  local snaps = try(field(obj, 'getSnapPoints'))
  if type(snaps)=='table' and #snaps>0 then e.sn = #snaps end
  if e.n=='Custom_PDF' then
    -- In TTS 14.2.2 a PDF's getCustomObject() comes back empty, so its saved data is the fallback (seen live).
    local custom = try(field(obj, 'getCustomObject'))
    e.url = custom and nonEmpty(custom.url)
    if not e.url then
      local data = try(field(obj, 'getData'))
      e.url = data and data.CustomPDF and nonEmpty(data.CustomPDF.PDFUrl)
    end
  end
  return e
end

-- Facts about the whole table, sent with the first page.
function S.tableFacts(count, opts)
  local facts = {objects=count, seats={}, seated={}, global={}, tabs={}}
  local colours = (Player and try(Player.getAvailableColors)) or {}
  table.sort(colours)
  for _,colour in ipairs(colours) do
    local p = Player[colour]
    local t = p and try(field(p, 'getHandTransform'))
    if t then
      local pos, rot = t.position or {}, t.rotation or {}
      facts.seats[#facts.seats+1] = {colour=colour, hand={x=round(pos.x or 0), z=round(pos.z or 0), rotY=round(rot.y or 0, 1)}}
    end
  end
  for _,p in ipairs((Player and try(Player.getPlayers)) or {}) do facts.seated[#facts.seated+1] = p.color end
  local src = Global and try(field(Global, 'getLuaScript'))
  facts.global.scriptLength = type(src)=='string' and #src or 0
  facts.global.functions = S.functionNames(src)
  local xml = UI and try(UI.getXml)
  facts.global.xmlLength = type(xml)=='string' and #xml or 0
  local snaps = Global and try(field(Global, 'getSnapPoints'))
  facts.global.snapPoints = type(snaps)=='table' and #snaps or 0
  for _,tab in ipairs((Notes and try(Notes.getNotebookTabs)) or {}) do
    local entry = {title=nonEmpty(tab.title), length=type(tab.body)=='string' and #tab.body or 0}
    if opts.text then entry.body = tab.body end
    facts.tabs[#facts.tabs+1] = entry
  end
  return facts
end

-- One page of the survey. opts: cursor (1-based, default 1), maxBytes (default 48000), contents, text.
-- Objects come in GUID order, so a cursor stays valid while nothing is added or removed.
function S.page(T, opts)
  opts = opts or {}
  local objects = T.objects()
  table.sort(objects, function(a, b) return (try(field(a, 'getGUID')) or '')<(try(field(b, 'getGUID')) or '') end)
  local cursor = math.max(1, math.floor(tonumber(opts.cursor) or 1))
  local budget = tonumber(opts.maxBytes) or S.DEFAULT_BYTES
  local page = {cursor=cursor, total=#objects, objects=J().array({})}
  if cursor==1 then page.table = S.tableFacts(#objects, opts) end
  local used = #J().encode(page)
  local inHand = handObjects()
  local i = cursor
  while i<=#objects do
    local e = S.entry(objects[i], inHand, opts)
    local size = #J().encode(e)+1
    if #page.objects>0 and used+size>budget then break end
    page.objects[#page.objects+1] = e
    used = used+size
    i = i+1
  end
  if i<=#objects then page.next = i end
  return page
end
