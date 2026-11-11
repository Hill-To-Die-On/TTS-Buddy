-- A thin, game-independent wrapper over the Tabletop Simulator API, read at call time so the same code runs in
-- TTS and against the fake table in the tests. Object methods use TTS's dot-call style.
Workshop = Workshop or {}

local function vec(v) if v then return {x=v.x or v[1] or 0, y=v.y or v[2] or 0, z=v.z or v[3] or 0} end end
local function kind(obj) return obj.type or obj.tag end

function Workshop.tts()
  local T = {}
  function T.get(guid) if getObjectFromGUID then return getObjectFromGUID(guid) end end
  function T.objects()
    if getObjects then return getObjects() end
    if getAllObjects then return getAllObjects() end
    return {}
  end
  function T.guid(obj) return obj.getGUID() end
  function T.position(obj) return vec(obj.getPosition()) end
  function T.transform(obj)
    local s = vec(obj.getScale()) or {x=1}
    return {pos=vec(obj.getPosition()), rot=vec(obj.getRotation()), scale=s.x}
  end
  function T.isCard(obj) return kind(obj)=='Card' end
  function T.isDeck(obj) return kind(obj)=='Deck' end
  function T.faceDown(obj) return obj.is_face_down==true end
  function T.settled(obj) return obj.resting~=false and obj.held_by_color==nil end
  function T.cardId(obj)
    local data = obj.getData and obj.getData()
    return data and tonumber(data.CardID)
  end
  -- The back image anyone at the table can see, without the card ID: a card's own, or a deck's first sheet.
  function T.back(obj)
    local ok, c = pcall(function() return obj.getCustomObject() end)
    if not ok or type(c)~='table' then return nil end
    if type(c.back)=='string' then return c.back end
    if type(c[1])=='table' and type(c[1].back)=='string' then return c[1].back end
  end
  function T.count(obj)
    if T.isDeck(obj) then return obj.getQuantity() end
    return 1
  end
  -- Place an object at rest: position {x,y,z}, rotY, and face down or face up (cards).
  function T.place(obj, pos, rotY, faceDown, smooth)
    local rot = {x=0, y=rotY or 0, z=faceDown and 180 or 0}
    if smooth and obj.setPositionSmooth then
      obj.setRotationSmooth(rot, false, true); obj.setPositionSmooth(pos, false, true)
    else
      obj.setRotation(rot); obj.setPosition(pos)
    end
  end
  function T.move(obj, pos) if obj.setPositionSmooth then obj.setPositionSmooth(pos, false, true) else obj.setPosition(pos) end end
  function T.flip(obj) obj.flip() end
  -- Take the top card of a deck (or a loose card itself) and put it at pos, face up or down. Returns the card and
  -- what is left of the pile: the deck, its last card once only one remains, or nil. An emptied deck is still
  -- listed by getObjects until the next frame (seen live), so callers carry the pile on rather than look again.
  function T.takeTop(pile, pos, rotY, faceDown)
    if T.isDeck(pile) then
      local card = pile.takeObject({position=pos, rotation={x=0, y=rotY or 0, z=faceDown and 180 or 0}, smooth=false, top=true})
      return card, pile.remainder or pile
    end
    T.place(pile, pos, rotY, faceDown, false)
    return pile, nil
  end
  function T.shuffle(obj) if T.isDeck(obj) then obj.shuffle() end end
  function T.group(list)
    if #list<2 or not group then return list[1] end
    local out = group(list)
    return (type(out)=='table' and out[1]) or list[1]
  end
  function T.hasHand(colour)
    local p = Player and Player[colour]
    if not p or not p.getHandTransform then return false end
    local ok, t = pcall(p.getHandTransform)
    return ok and t~=nil
  end
  function T.hand(colour)
    local p = Player and Player[colour]
    local ok, t = pcall(function() return p.getHandTransform() end)
    if ok and t then local pos, rot = vec(t.position), vec(t.rotation); return {x=pos.x, y=pos.y, z=pos.z, rotY=rot.y} end
  end
  function T.host()
    if not (Player and Player.getPlayers) then return nil end
    for _,p in ipairs(Player.getPlayers()) do if p.host then return p.color end end
  end
  function T.say(text, loud)
    if loud and broadcastToAll then broadcastToAll(text, {1, 1, 1})
    elseif printToAll then printToAll(text, {0.9, 0.9, 0.9}) end
  end
  function T.now()
    if Time and Time.time then return Time.time end
    return os.clock()
  end
  function T.later(fn, seconds)
    if Wait and Wait.time then return pcall(Wait.time, fn, seconds) end
    return false
  end
  function T.lines(lines)
    if Global and Global.setVectorLines then pcall(Global.setVectorLines, lines) end
  end
  function T.existingLines()
    if Global and Global.getVectorLines then
      local ok, lines = pcall(Global.getVectorLines)
      if ok and type(lines)=='table' then return lines end
    end
    return {}
  end
  function T.ui(xml) if UI and UI.setXml then pcall(UI.setXml, xml) end end
  function T.uiXml()
    if UI and UI.getXml then local ok, xml = pcall(UI.getXml); if ok and type(xml)=='string' then return xml end end
    return ''
  end
  -- Containers (bags and decks): whether one holds an object, taking it out to a position, putting one in.
  function T.contents(container)
    local ok, list = pcall(function() return container.getObjects() end)
    if ok and type(list)=='table' then return list end
    return {}
  end
  function T.contains(container, guid)
    for _,entry in ipairs(T.contents(container)) do if entry.guid==guid then return true end end
    return false
  end
  function T.takeFrom(container, guid, pos)
    local ok, obj = pcall(function() return container.takeObject({guid=guid, position=pos, smooth=false}) end)
    if ok then return obj end
  end
  function T.putInto(container, obj) pcall(function() container.putObject(obj) end) end
  -- The cards in a deck with their card IDs, top first, from the deck's saved data. Used only by an agent that is
  -- dealing the cards itself; it never shows the order to anyone.
  function T.deckCards(deck)
    local out = {}
    local data = deck.getData and deck.getData()
    if data and type(data.ContainedObjects)=='table' then
      for i,c in ipairs(data.ContainedObjects) do out[i] = {guid=c.GUID, cardId=tonumber(c.CardID)} end
    end
    return out
  end
  -- A die turned to the face with this name (custom dice name their faces).
  function T.showFace(die, name)
    if pcall(function() die.setRotationValue(name) end) then return true end
    return pcall(function() die.setValue(name) end)
  end
  return T
end
