-- A small fake of the Tabletop Simulator API for the table agent tests: objects with positions, rotations, GUIDs,
-- face-down state, card IDs, decks and hand zones. Builds an original fixture of the Flamme Rouge table from the
-- profile (deck orders are chosen by each test). Object methods use TTS's dot-call style.
FakeTTS = {}

local function copy(v) if type(v)~='table' then return v end local out={} for k,x in pairs(v) do out[k]=copy(x) end return out end
local function vec(v) return {x=v.x or v[1] or 0, y=v.y or v[2] or 0, z=v.z or v[3] or 0} end
local function downOf(rot) local z=(rot.z or 0)%360; return z>90 and z<270 end

function FakeTTS.new(opts)
  opts = opts or {}
  -- calls: what the agent asked of the table, for the request budget tests (scan: getObjects; reads: object reads).
  local W = {calls={scan=0, reads=0}, objects={}, byGuid={}, time=0, said={}, lines=nil, xml=nil, reads={}, nextGuid=1, hands={}, players=opts.players or {{color='Red', host=true}}, waits={}}

  function W.newGuid() W.nextGuid=W.nextGuid+1; return string.format('f%05d', W.nextGuid) end
  local function register(obj) W.objects[#W.objects+1]=obj; W.byGuid[obj.guid]=obj; return obj end
  local function unregister(obj)
    W.byGuid[obj.guid]=nil
    for i,o in ipairs(W.objects) do if o==obj then table.remove(W.objects, i); break end end
  end
  W.shuffle = function(list) end
  W.dying = {}
  -- A new frame: objects destroyed during the last one are gone. Each request to the agent is a new frame.
  function W.frame() for _,o in ipairs(W.dying) do unregister(o) end; W.dying = {} end

  function W.make(o)
    local obj = {guid=o.guid or W.newGuid(), type=o.type, name=o.name or o.type, resting=true, held_by_color=nil,
      pos=vec(o.pos), rot=vec(o.rot or {x=0,y=0,z=0}), scale=o.scale or 1, cardId=o.cardId, cards=o.cards and copy(o.cards), locked=o.locked,
      nickname=o.nickname, description=o.description, tags=o.tags, script=o.script, buttons=o.buttons, url=o.url,
      contents=o.contents and copy(o.contents), cardNames=o.cardNames and copy(o.cardNames), snaps=o.snaps, pdfData=o.pdfData}
    obj.is_face_down = downOf(obj.rot)
    local function setRot(v) obj.rot=vec(v); obj.is_face_down=downOf(obj.rot) end
    obj.getGUID = function() return obj.guid end
    obj.getPosition = function() return copy(obj.pos) end
    obj.setPosition = function(v) obj.pos=vec(v); return true end
    -- As on the live table: a hand zone keeps re-laying out its cards, so only an instant move takes one out.
    obj.setPositionSmooth = function(v) if not (obj.type=='Card' and W.handOf(obj)) then obj.pos=vec(v) end; return true end
    obj.getRotation = function() return copy(obj.rot) end
    obj.setRotation = function(v) setRot(v); return true end
    obj.setRotationSmooth = function(v) setRot(v); return true end
    obj.getScale = function() return {x=obj.scale, y=1, z=obj.scale} end
    obj.flip = function() setRot({x=obj.rot.x, y=obj.rot.y, z=obj.is_face_down and 0 or 180}); return true end
    obj.getData = function()
      W.reads[#W.reads+1] = {guid=obj.guid, faceDown=obj.is_face_down, inHand=W.handOf(obj), type=obj.type, cardId=obj.cardId}
      if obj.type=='Card' then return {Name='Card', CardID=obj.cardId} end
      if obj.type=='Deck' then
        local contained = {}
        for i,id in ipairs(obj.cards) do contained[i] = {GUID=obj.cardGuids[i], CardID=id} end
        return {Name='Deck', DeckIDs=copy(obj.cards), ContainedObjects=contained}
      end
      if obj.pdfData then return {Name='Custom_PDF', CustomPDF={PDFUrl=obj.pdfData, PDFPassword='', PDFPage=0}} end
      return {Name=obj.name}
    end
    obj.destruct = function() unregister(obj); return true end
    obj.getName = function() return obj.nickname or '' end
    obj.getDescription = function() return obj.description or '' end
    obj.getTags = function() return copy(obj.tags or {}) end
    obj.getLuaScript = function() return obj.script or '' end
    obj.getButtons = function() return obj.buttons and copy(obj.buttons) or nil end
    obj.getSnapPoints = function() return copy(obj.snaps or {}) end
    obj.getLock = function() return obj.locked==true end
    if obj.type=='Bag' then
      -- Contents are names (a survey fixture) or real tokens {guid, name, description, type} that can be taken out
      -- and put back.
      obj.contents = obj.contents or {}
      obj.getQuantity = function() return #obj.contents end
      obj.getObjects = function()
        local out = {}
        for i,n in ipairs(obj.contents) do
          if type(n)=='table' then out[i] = {name=n.name, guid=n.guid, description=n.description, index=i-1}
          else out[i] = {name=n, guid='in'..i, index=i-1} end
        end
        return out
      end
      obj.takeObject = function(p)
        p = p or {}
        local at = 1
        if p.guid then at = nil; for i,n in ipairs(obj.contents) do if type(n)=='table' and n.guid==p.guid then at = i end end end
        if not at or not obj.contents[at] then error('not in this bag') end
        local n = table.remove(obj.contents, at)
        return W.make{guid=n.guid, type=n.type or 'Tile', nickname=n.name, description=n.description, pos=p.position or obj.pos, rot=p.rotation, cards=n.cards, cardNames=n.cardNames}
      end
      obj.putObject = function(o)
        unregister(o)
        table.insert(obj.contents, {guid=o.guid, name=o.nickname, description=o.description, type=o.type, cards=o.cards, cardNames=o.cardNames})
        return obj
      end
    end
    if obj.type=='Dice' then
      obj.face = o.face or 'Miss'
      obj.setRotationValue = function(v) obj.face = v; return true end
      obj.getRotationValue = function() return obj.face end
    end
    -- The images, as TTS reports them without the card ID: a card's own, or one entry per sheet for a deck.
    -- Rouleur and Sprinteur cards (and their exhaustion cards) have different backs; every team shares them.
    local function images(id)
      local sheet = math.floor((id or 0)/100)
      local back = ({[1]='back-rouleur', [5]='back-rouleur', [7]='back-sprinteur', [6]='back-sprinteur'})[sheet] or 'back-other'
      return {face='sheet-'..sheet, back=back, width=10, height=7, sideways=false, unique_back=false}
    end
    obj.getCustomObject = function()
      if obj.url then return {url=obj.url, password=''} end
      if obj.type=='Card' then return images(obj.cardId) end
      if obj.type=='Deck' then return {images(obj.cards[1])} end
      return {}
    end
    if obj.type=='Deck' then
      -- Each card keeps its own GUID inside the deck, as in TTS.
      obj.cardGuids = o.cardGuids and copy(o.cardGuids) or {}
      for i,id in ipairs(obj.cards) do obj.cardGuids[i] = obj.cardGuids[i] or ('k'..tostring(id)..'n'..i) end
      obj.getQuantity = function() return #obj.cards end
      obj.getObjects = function()
        local out = {}
        for i,id in ipairs(obj.cards) do out[i] = {name=(obj.cardNames and obj.cardNames[i]) or '', guid=obj.cardGuids[i], index=i-1} end
        return out
      end
      obj.shuffle = function() W.shuffle(obj.cards); return true end
      obj.takeObject = function(p)
        p = p or {}
        if #obj.cards==0 then error('this deck has gone') end
        local at = 1
        if p.guid then at = nil; for i,g in ipairs(obj.cardGuids) do if g==p.guid then at = i end end
        elseif p.index then at = p.index+1 end
        if not at or not obj.cards[at] then error('no such card in this deck') end
        local id, guid = table.remove(obj.cards, at), table.remove(obj.cardGuids, at)
        -- A named card keeps its name out of the deck, and the deck's names stay in step with its cards.
        local name = obj.cardNames and table.remove(obj.cardNames, at)
        local card = W.make{guid=guid, type='Card', cardId=id, nickname=name, pos=p.position or obj.pos, rot=p.rotation or obj.rot}
        if #obj.cards==1 then
          -- As on the live table, the emptied deck is still listed until the next frame.
          local last = obj.cardNames and table.remove(obj.cardNames, 1)
          obj.remainder = W.make{guid=table.remove(obj.cardGuids, 1), type='Card', cardId=table.remove(obj.cards, 1), nickname=last, pos=obj.pos, rot=obj.rot}
          W.dying[#W.dying+1] = obj
        end
        return card
      end
    end
    -- Each read of an object counts, as each is a call into TTS on its main thread.
    for _,k in ipairs({'getPosition', 'getRotation', 'getName', 'getDescription', 'getButtons', 'getLock', 'getObjects', 'getQuantity', 'getSnapPoints'}) do
      local fn = obj[k]
      if fn then obj[k] = function(...) W.calls.reads = W.calls.reads+1; return fn(...) end end
    end
    return register(obj)
  end

  -- Hand zones: boxes on the table. A card inside one is in that colour's hand.
  function W.addHand(colour, h) W.hands[colour]={x=h.x, y=h.y, z=h.z, rotY=h.rotY, sx=h.sx or 14, sz=h.sz or 3.6} end
  function W.handOf(obj)
    for colour,h in pairs(W.hands) do
      if math.abs(obj.pos.x-h.x)<=h.sx/2 and math.abs(obj.pos.z-h.z)<=h.sz/2 then return colour end
    end
  end
  function W.handObjects(colour)
    local out = {}
    for _,o in ipairs(W.objects) do if o.type=='Card' and W.handOf(o)==colour then out[#out+1]=o end end
    return out
  end

  function W.at(x, z, r, kind)
    local out = {}
    for _,o in ipairs(W.objects) do
      if (not kind or o.type==kind) and math.sqrt((o.pos.x-x)^2+(o.pos.z-z)^2)<=(r or 1) then out[#out+1]=o end
    end
    table.sort(out, function(a,b) return a.pos.y>b.pos.y end)
    return out
  end

  function W.install()
    getObjectFromGUID = function(guid) return W.byGuid[guid] end
    getObjects = function() W.calls.scan = W.calls.scan+1; local out={} for i,o in ipairs(W.objects) do out[i]=o end return out end
    getAllObjects = nil
    broadcastToAll = function(text) W.said[#W.said+1]={text=text, loud=true} end
    printToAll = function(text) W.said[#W.said+1]={text=text, loud=false} end
    Time = {time=W.time}
    Wait = opts.wait and {time=function(fn, s) W.waits[#W.waits+1]={fn=fn, at=W.time+s}; return #W.waits end} or nil
    Global = {getVectorLines=function() return copy(W.lines or {}) end, setVectorLines=function(l) W.lines=copy(l) end,
      getLuaScript=function() return W.globalScript or '' end, getSnapPoints=function() return copy(W.globalSnaps or {}) end}
    UI = {setXml=function(xml) W.xml=xml end, getXml=function() return W.xml or '' end}
    Notes = {getNotebookTabs=function()
      local out = {}
      for i,t in ipairs(W.tabs or {}) do out[i] = {index=i-1, title=t.title, body=t.body, color='Grey'} end
      return out
    end}
    group = function(list)
      local ids, first = {}, list[1]
      for _,o in ipairs(list) do
        if o.type=='Deck' then for _,id in ipairs(o.cards) do ids[#ids+1]=id end else ids[#ids+1]=o.cardId end
      end
      local deck = W.make{type='Deck', cards=ids, pos=first.pos, rot=first.rot}
      for _,o in ipairs(list) do unregister(o) end
      return {deck}
    end
    Player = {getAvailableColors=function()
      local out = {} for colour in pairs(W.hands) do out[#out+1] = colour end table.sort(out) return out
    end, getPlayers=function()
      local out = {}
      for _,p in ipairs(W.players) do out[#out+1]={color=p.color, host=p.host, seated=true} end
      return out
    end}
    for colour,h in pairs(W.hands) do
      Player[colour] = {color=colour,
        getHandTransform=function() return {position={x=h.x, y=h.y, z=h.z}, rotation={x=0, y=h.rotY, z=0}, scale={x=h.sx, y=7, z=h.sz}} end,
        getHandObjects=function() return W.handObjects(colour) end}
    end
  end

  function W.advance(seconds)
    W.frame()
    W.time = W.time+seconds
    if Time then Time.time = W.time end
    local due = {}
    for i=#W.waits,1,-1 do if W.waits[i].at<=W.time then due[#due+1]=table.remove(W.waits, i) end end
    for i=#due,1,-1 do due[i].fn() end
  end
  return W
end

-- The Flamme Rouge table from the profile. decks = {['red-R']={ids top first}, ...} overrides the default order.
function FakeTTS.flammeRouge(P, opts)
  opts = opts or {}
  local W = FakeTTS.new(opts)
  for _,t in ipairs(P.tiles) do
    W.make{guid=t.guid, type='Tile', name='Custom_Token', pos={x=t.x, y=P.tableY, z=t.z}, rot={x=0, y=t.rotY, z=t.rotZ}, scale=t.scale, locked=true}
  end
  local function blockIds(team, kind)
    for _,b in ipairs(P.cardBlocks) do
      if b.team==team and b.kind==kind then
        local ids = {}
        for copyNo=1,3 do for i=1,#b.values do ids[#ids+1]=b.first+i-1 end end
        return ids
      end
    end
  end
  for team,t in pairs(P.teams) do
    W.make{guid=t.board, type='Board', name='Custom_Token', pos={x=t.R.deckPos.x/2+t.S.deckPos.x/2, y=P.tableY, z=t.R.deckPos.z}, locked=true}
    local facing = t.toward==-1 and 0 or 180
    for _,kind in ipairs({'R','S'}) do
      local r = t[kind]
      W.make{guid=r.figurine, type='Figurine', name='Figurine_Custom', pos={x=r.start.x, y=P.tableY, z=r.start.z}}
      W.make{guid=r.deck, type='Deck', cards=(opts.decks and opts.decks[team..'-'..kind]) or blockIds(team, kind),
        pos={x=r.deckPos.x, y=P.tableY+0.2, z=r.deckPos.z}, rot={x=0, y=facing, z=180}}
    end
  end
  for kind,e in pairs(P.exhaustion) do
    local ids = {} for i=1,30 do ids[i]=e.cardId end
    W.make{guid=e.deck, type='Deck', cards=ids, pos={x=e.pos.x, y=P.tableY+0.2, z=e.pos.z}, rot={x=0, y=180, z=180}}
  end
  -- A reference card at each end of one board, as on the real table.
  W.make{type='Card', cardId=400, pos={x=10.46, y=P.tableY, z=18.83}, locked=true}
  for colour,h in pairs(P.hands) do W.addHand(colour, {x=h.x, y=h.y, z=h.z, rotY=h.rotY}) end
  return W
end
