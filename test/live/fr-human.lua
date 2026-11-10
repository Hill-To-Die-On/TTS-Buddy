-- Development tool for live races only (installed by test/live/fr-race.mjs; never part of npm test or the agent).
-- An in-game stand-in for the human player at one seat. It does what a person would do with the normal TTS
-- controls, and uses only what that person can see: the public table, Buddy's public view (with Buddy's hand and
-- legal actions removed) and its own hand. It never looks at Buddy's hand or into a face-down deck.
-- Needs the table agent to be loaded first (it uses the profile, the track geometry and the JSON helpers).
TTSBuddyLiveHuman = TTSBuddyLiveHuman or {}
local H = TTSBuddyLiveHuman
local KINDS = {'R', 'S'}

local function P() return FlammeRougeProfile end
local function FRT() return FlammeRougeTable end
local function J() return Workshop.json end
local function dist(a, b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end

local function near(spot, reach)
  local out = {}
  for _,o in ipairs(getObjects()) do
    if (o.type=='Card' or o.type=='Deck') and dist(o.getPosition(), spot)<=reach then out[#out+1] = o end
  end
  table.sort(out, function(a, b) return a.getPosition().y>b.getPosition().y end)
  return out
end

-- The squares as anyone can see them on the tiles: worked out from where the tiles lie.
local function squares()
  local T, transforms = Workshop.tts(), {}
  for i,tile in ipairs(P().tiles) do transforms[i] = T.transform(getObjectFromGUID(tile.guid)) end
  return FRT().squares(P(), transforms)
end

-- What the person sees: the public part of Buddy's view.
local function publicView()
  if type(TTSBuddy)~='table' then return nil end
  local v = J().decode(TTSBuddy.handle('{"op":"view","protocol":1}'))
  if type(v)~='table' then return nil end
  v.you, v.legalActions = nil, nil
  return v
end
function H.look()
  local v = publicView()
  if not v then return '{"missing":true}' end
  return J().encode(v)
end

-- A snapshot of everything movable, taken before the race, so the table can be put back afterwards.
function H.snapshot()
  local out = {figurines={}, decks={}, objects={}}
  for _,o in ipairs(getObjects()) do
    local p, r = o.getPosition(), o.getRotation()
    out.objects[#out.objects+1] = o.getGUID()
    if o.name=='Figurine_Custom' then out.figurines[o.getGUID()] = {x=p.x, y=p.y, z=p.z, rx=r.x, ry=r.y, rz=r.z} end
    if o.type=='Deck' then out.decks[o.getGUID()] = {x=p.x, y=p.y, z=p.z, rx=r.x, ry=r.y, rz=r.z, qty=o.getQuantity()} end
  end
  local players = {}
  for _,p in ipairs(Player.getPlayers()) do if p.host then out.host = p.color end end
  H.baseline = out
  return J().encode({objects=#out.objects, host=out.host})
end

function H.seat(colour)
  for _,p in ipairs(Player.getPlayers()) do
    if p.host and p.color~=colour then Player[p.color].changeColor(colour) end
  end
  return colour
end

-- Drag both riders roughly onto start squares, as a person would (not exactly on the lane).
function H.placeRiders(team, spec)
  local sq = squares()
  for _,kind in ipairs(KINDS) do
    local s = spec[kind]
    local pt = sq[s.sq].lanes[s.lane]
    getObjectFromGUID(P().teams[team][kind].figurine).setPositionSmooth({x=pt.x+s.dx, y=pt.y+0.6, z=pt.z+s.dz}, false, true)
  end
  return 'placed'
end

-- A simple player that rides with the pack, so several riders tend to reach the line together: the biggest card
-- if one crosses the line, otherwise the biggest card that keeps the rider no more than 2 squares ahead of Buddy's
-- leading rider (both positions are public), otherwise the smallest.
local function choose(cards, pos, finishLine, leader)
  table.sort(cards, function(a, b) return a.value>b.value end)
  if pos+cards[1].value>finishLine then return cards[1] end
  for _,c in ipairs(cards) do if pos+c.value<=leader+2 then return c end end
  return cards[#cards]
end

-- One rider's energy: draw four into the hand (reshuffling the recycled cards into a new deck when the deck runs
-- out), keep one face down on the marked spot and put the rest face up on the recycle pile.
function H.playRider(team, kind, colour)
  local spots, hand = FRT().spots(P(), team, kind), P().hands[colour]
  local facing = P().teams[team].toward==-1 and 0 or 180
  local result = {kind=kind, reshuffled=false, drew={}}
  local pile = near(spots.deck, 1.4)[1]
  local cards = {}
  while #cards<4 do
    if not pile then
      if result.reshuffled then break end
      local recycled = near(spots.recycle, 1.4)
      if #recycled==0 then break end
      pile = #recycled>1 and group(recycled)[1] or recycled[1]
      pile.setRotation({x=0, y=facing, z=180}); pile.setPosition({x=spots.deck.x, y=P().tableY+0.4, z=spots.deck.z})
      if pile.type=='Deck' then pile.shuffle() end
      result.reshuffled = true
    end
    local slot = {x=hand.x-4.5+#cards*3, y=hand.y, z=hand.z}
    local card
    if pile.type=='Deck' then
      card = pile.takeObject({position=slot, rotation={x=0, y=hand.rotY, z=0}, smooth=false})
      pile = pile.remainder or pile
    else
      card = pile; card.setRotation({x=0, y=hand.rotY, z=0}); card.setPosition(slot); pile = nil
    end
    local value = FRT().cardValue(P(), card.getData().CardID)
    cards[#cards+1] = {obj=card, value=value}
    result.drew[#result.drew+1] = value
  end
  if #cards==0 then result.error = 'no cards to draw'; return J().encode(result) end
  local v = publicView()
  local pos, leader = 0, 0
  for _,r in ipairs(v.riders) do
    if r.id=='human-'..kind then pos = r.pos end
    if r.team=='buddy' then leader = math.max(leader, r.pos) end
  end
  local pick = choose(cards, pos, v.track.finishLine, leader)
  result.played = pick.value
  -- Instant moves: the hand zone pulls back cards moved smoothly.
  pick.obj.setRotation({x=0, y=facing, z=180}); pick.obj.setPosition({x=spots.commit.x, y=P().tableY+0.3, z=spots.commit.z})
  local stack = 0
  for _,c in ipairs(cards) do
    if c~=pick then
      stack = stack+1
      c.obj.setRotation({x=0, y=facing, z=0}); c.obj.setPosition({x=spots.recycle.x, y=P().tableY+0.3+0.15*stack, z=spots.recycle.z})
    end
  end
  return J().encode(result)
end

-- Does the table agree with the race? Each figurine against its rider's square and lane, and the commit spots.
function H.check(teams)
  local v, sq = publicView(), squares()
  local out = {riders={}, commitCards=0}
  for _,r in ipairs(v.riders) do
    local team = r.team=='human' and teams.human or teams.buddy
    local o = getObjectFromGUID(P().teams[team][r.kind].figurine)
    local p = o.getPosition()
    local target = sq[math.min(r.pos, #sq)]
    local off = (r.pos>0 and target) and dist(p, target.lanes[r.lane]) or -1
    out.riders[#out.riders+1] = {id=r.id, pos=r.pos, lane=r.lane, off=off, beyond=r.pos>#sq}
  end
  for _,side in ipairs({'human', 'buddy'}) do for _,kind in ipairs(KINDS) do
    out.commitCards = out.commitCards+#near(FRT().spots(P(), teams[side], kind).commit, 1.0)
  end end
  return J().encode(out)
end

-- After the race: every rider and exhaustion card back to its home deck spot, decks face down where they began,
-- figurines back, markings removed and the host back at their first colour. Two calls, a frame apart: split, then
-- gather. Reading cards is fine now, the race is over.
local function homes()
  local list = {}
  for team,t in pairs(P().teams) do for _,kind in ipairs(KINDS) do
    local b = FRT().block(P(), team, kind)
    list[#list+1] = {first=b.first, last=b.first+4, spot=t[kind].deckPos, guid=t[kind].deck}
  end end
  for kind,e in pairs(P().exhaustion) do list[#list+1] = {first=e.cardId, last=e.cardId, spot=e.pos, guid=e.deck} end
  return list
end
local function homeOf(id) for _,h in ipairs(homes()) do if id>=h.first and id<=h.last then return h end end end

function H.split()
  local staged, i = 0, 0
  local function stage() i = i+1; return {x=-10+((i-1)%9)*2.5, y=2.5, z=21.5+math.floor((i-1)/9)*3.2} end
  for _,o in ipairs(getObjects()) do
    if o.type=='Deck' and not H.baseline.decks[o.getGUID()] then
      local qty = o.getQuantity()
      for _=1,qty-1 do o.takeObject({position=stage(), smooth=false}); staged = staged+1 end
      if o.remainder then o.remainder.setPosition(stage()); staged = staged+1 end
    elseif o.type=='Card' and homeOf(o.getData().CardID) and not H.baseline.decks[o.getGUID()] then
      local inPlace = false
      for _,g in ipairs(H.baseline.objects) do if g==o.getGUID() then inPlace = true end end
      if not inPlace then o.setPosition(stage()); staged = staged+1 end
    end
  end
  return tostring(staged)
end

function H.gather()
  local byHome, routed = {}, 0
  for _,o in ipairs(getObjects()) do
    if o.type=='Card' then
      local known = false
      for _,g in ipairs(H.baseline.objects) do if g==o.getGUID() then known = true end end
      local h = not known and homeOf(o.getData().CardID)
      if h then
        local deck = getObjectFromGUID(h.guid)
        if deck then deck.putObject(o) else byHome[h.guid] = byHome[h.guid] or {}; table.insert(byHome[h.guid], o) end
        routed = routed+1
      end
    end
  end
  -- A home deck that was emptied during the race is rebuilt (with a new GUID) where it began.
  local rebuilt = {}
  for guid,list in pairs(byHome) do
    local deck = #list>1 and group(list)[1] or list[1]
    local b = H.baseline.decks[guid]
    deck.setRotation({x=b.rx, y=b.ry, z=b.rz}); deck.setPosition({x=b.x, y=b.y+0.3, z=b.z})
    rebuilt[#rebuilt+1] = guid..'->'..deck.getGUID()
  end
  for guid,f in pairs(H.baseline.figurines) do
    local o = getObjectFromGUID(guid)
    o.setRotation({x=f.rx, y=f.ry, z=f.rz}); o.setPosition({x=f.x, y=f.y, z=f.z})
  end
  Global.setVectorLines({})
  UI.setXml('')
  if H.baseline.host then H.seat(H.baseline.host) end
  return J().encode({routed=routed, rebuilt=J().array(rebuilt)})
end

-- What differs from the snapshot: missing or extra objects, moved figurines, deck counts.
function H.compare()
  local now, out = {}, {missing=J().array({}), extra=J().array({}), moved=J().array({}), decks=J().array({})}
  for _,o in ipairs(getObjects()) do now[o.getGUID()] = o end
  local before = {}
  for _,g in ipairs(H.baseline.objects) do
    before[g] = true
    if not now[g] then out.missing[#out.missing+1] = g end
  end
  for g,o in pairs(now) do
    if not before[g] then
      out.extra[#out.extra+1] = g..' '..o.type..(o.type=='Deck' and (' '..o.getQuantity()) or '')
    end
  end
  for g,f in pairs(H.baseline.figurines) do
    local o = now[g]
    if o and dist(o.getPosition(), f)>0.05 then out.moved[#out.moved+1] = g end
  end
  for g,d in pairs(H.baseline.decks) do
    local o = now[g]
    if o and (o.getQuantity()~=d.qty or dist(o.getPosition(), d)>0.1) then out.decks[#out.decks+1] = g..' '..o.getQuantity()..'/'..d.qty end
  end
  for _,p in ipairs(Player.getPlayers()) do if p.host then out.host = p.color end end
  local l = Global.getVectorLines()
  out.lines = l and #l or 0
  out.xml = UI.getXml()
  return J().encode(out)
end

function H.forget()
  TTSBuddy, TTSBuddyClick, FlammeRouge, FlammeRougeProfile, FlammeRougeTable, FlammeRougeAgent, Workshop = nil, nil, nil, nil, nil, nil, nil
  TTSBuddyLiveHuman = nil
  return 'forgotten'
end
