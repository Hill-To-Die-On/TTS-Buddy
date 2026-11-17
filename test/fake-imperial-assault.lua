-- The Imperial Assault 3D table as the agent needs it, on the fake TTS (test/fake-tts.lua): the four objects the agent
-- checks for (Black's hand zone, the games master's fog of war, the Imperial playmat, the dice tray), spawnObject for
-- Buddy's own pieces (pawns, blocks, 3D text, its board of buttons), and the mod's tracker functions, which only
-- answer the games master's colour, Black, as the mod's do. opts.bare leaves the mod's objects out.
--
-- opts.modSetup = 'menu', 'choosing' or 'done' adds the mod's own campaign setup, as surveyed live on 17 November 2026
-- (positions measured there; names are the cards' printed names): the menu (78932d) with its expansion ticks or its
-- help steps, the four Rebel organisers, the Core hero sheets and one an expansion adds, the Core Imperial class decks,
-- the Core agenda sets and one more, the story decks and the red, green and grey side mission decks, and the mod's bag
-- of hero class decks. With 'done' the menu is gone. opts.unused = false clears the laid-out hero sheets.
local function decorateMade(obj)
  obj.setName = function(n) obj.nickname = n; return true end
  obj.setDescription = function(d) obj.description = d; return true end
  obj.setLock = function(v) obj.locked = v; return true end
  return obj
end

local function modSetup(W, opts)
  local phase = opts.modSetup
  if phase=='menu' then
    -- The expansion ticks, as the menu's own script makes them: button i-1 runs Menu<i>Press, which flips that tick and
    -- relabels the button on the object it is given; Done runs Done, which lays the chosen sets out and turns the menu
    -- into the help menu. opts.unticked names sets already unticked. W.menuCalls records each call.
    local off = {}
    for _,n in ipairs(opts.unticked or {}) do off[n] = true end
    local buttons = {}
    for i,n in ipairs({'The Bespin Gambit', 'Return to Hoth', 'Jabbas Realm', 'Twin Shadows', 'Ally and Villain Packs', 'Heart of the Empire', 'Tyrants of Lothal', 'IACP'}) do
      buttons[#buttons+1] = {label=(off[n] and '[ ] ' or '[X] ')..n, click_function='Menu'..i..'Press', index=i-1}
    end
    buttons[#buttons+1] = {label='Use Which Expansions?', click_function='Null', index=8}
    buttons[#buttons+1] = {label='Done', click_function='Done', index=9}
    local menu = W.make{guid='78932d', type='Tile', nickname='Menu', pos={x=-2.2, y=2.2, z=2.5}, buttons=buttons, locked=true}
    W.menuCalls, W.menuDone = {}, 0
    menu.call = function(fn, arg)
      W.menuCalls[#W.menuCalls+1] = fn
      local i = tonumber(string.match(fn, '^Menu(%d)Press$'))
      if i then
        local b = arg.buttons[i]
        local name = string.sub(b.label, 5)
        b.label = (string.sub(b.label, 1, 3)=='[X]' and '[ ] ' or '[X] ')..name
        return true
      end
      if fn=='Done' then
        W.menuDone = W.menuDone+1
        local help = {{label='Friendly Help Menu'}}
        for s=1,6 do help[#help+1] = {label='Step '..s}; help[#help+1] = {label='Done', click_function='Done1'} end
        menu.buttons = help
        return true
      end
      error('no function '..tostring(fn))
    end
    -- (before Done, nothing is laid out)
  elseif phase=='choosing' then
    local buttons = {{label='Friendly Help Menu'}}
    for i=1,6 do buttons[#buttons+1] = {label='Step '..i}; buttons[#buttons+1] = {label='Done'} end
    W.make{guid='78932d', type='Tile', nickname='Menu', pos={x=-2.2, y=2.2, z=2.5}, buttons=buttons, locked=true}
  end
  -- The organisers: rotY 0, scale 6.45, with the hero sheet slot and the class deck slot among their snap points (local
  -- positions as the save has them), and positionToWorld as TTS gives it for an unturned object.
  for colour,m in pairs(IASetup.MATS) do
    local mat = W.make{guid=m.guid, type='Model', nickname='Rebel '..colour, pos={x=m.x, y=-4.14, z=m.z}, locked=true,
      snaps={{position={x=-1.348, y=0.15, z=-1.419}, rotation={x=0, y=0, z=0}}, {position={x=-0.025, y=0.15, z=-1.062}, rotation={x=0.017, y=0.012, z=358.99}},
        {position={x=1.300, y=0.15, z=-1.497}, rotation={x=0, y=0, z=0}}, {position={x=1.855, y=0.15, z=-1.480}, rotation={x=0, y=0, z=0}},
        {position={x=1.298, y=0.15, z=-0.650}, rotation={x=0, y=0, z=0}}}}
    mat.positionToWorld = function(v) return {x=mat.pos.x+(v.x or v[1])*6.45, y=mat.pos.y+(v.y or v[2])*6.45, z=mat.pos.z+(v.z or v[3])*6.45} end
  end
  if phase=='menu' then return end
  -- Hero sheets, in the mod's rows (z 10 and 1.5 for the Core six), and one from an expansion.
  local heroes = {{'Gaarkhan', 17.5, 10}, {'Jyn Odan', 30, 10}, {'Mak Eshkarey', 42.5, 10}, {'Diala Passil', -45, 1.5},
    {'Fenn Signis', -32.5, 1.5}, {'Gideon Argus', -20, 1.5}}
  -- (the mod's z 27 row crosses the strip where Buddy's grid goes; Saska Teft lies at 7.5, 27 live)
  if opts.unused~=false then heroes[#heroes+1] = {'Davith Elso', 7.5, 27} end
  W.heroSheet = {}
  for _,h in ipairs(heroes) do
    -- As the mod gives a hero sheet when it leaves its set's bag: one button with the hero's name that runs Spawn.
    local o = decorateMade(W.make{type='Tile', nickname=h[1], description=h[1]=='Davith Elso' and 'The Bespin Gambit' or 'The Core Set', pos={x=h[2], y=0.3, z=h[3]},
      buttons={{label=h[1], click_function='Spawn'}}})
    W.heroSheet[h[1]] = o
  end
  local function deck(name, desc, x, z, cardNames, rotZ)
    local ids = {}
    for i=1,#cardNames do ids[i] = 900+i end
    return decorateMade(W.make{type='Deck', nickname=name, description=desc, pos={x=x, y=0.3, z=z}, cards=ids, cardNames=cardNames, rot={x=0, y=180, z=rotZ or 0}})
  end
  local nine = {'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i'}
  W.classDeck = {mm=deck('Military Might', 'The Core Set', 30, -30, nine), ts=deck('Technological Superiority', 'The Core Set', 25, -30, nine),
    st=deck('Subversive Tactics', 'The Core Set', 35, -30, nine)}
  W.agendaDeck = {}
  local sets = {{'Imperial Industry', 10, -14}, {'For the right price', 15, -14}, {'Agents of the Empire', 20, -14}, {'Imperial Discipline', 25, -14},
    {'Imperial Security Bureau', 30, -14}, {'Lord Vader\'s Command', -35, -22}, {'Retaliation', -30, -22}}
  for _,a in ipairs(sets) do W.agendaDeck[a[1]] = deck(a[1], 'The Core Set', a[2], a[3], {'1', '2', '3'}) end
  W.storyDeck = deck('', 'Story Cards', 69.9, 2.3, {'Aftermath', 'A New Threat', 'Under Siege'})
  deck('', 'Story Cards', 64.9, 2.3, {'Pieces of the Past', 'Hunted Down'})
  local reds, greens = {}, {}
  for _,sm in ipairs(IACampaignCards.core.sideMissions) do
    if sm.deck=='red' then reds[#reds+1] = sm.name elseif sm.deck=='green' then greens[#greens+1] = sm.name end
  end
  reds[#reds+1] = 'Imperial Entanglements'
  local greys = {}
  for _,sm in ipairs(IACampaignCards.core.sideMissions) do if sm.deck=='grey' then greys[#greys+1] = sm.name end end
  W.sideDeck = {red=deck('', 'Red Side Missions', 70, -4.8, reds), green=deck('', 'Green Side Missions', 70, -12.2, greens),
    grey=deck('', 'Grey Side Missions', 69.9, -19.7, greys, 180)}
  -- The mod's bag of hero class decks (a4c010), one deck per hero, named for it.
  local contents = {}
  for _,n in ipairs({'Gaarkhan', 'Jyn Odan', 'Mak Eshkarey', 'Diala Passil', 'Fenn Signis', 'Gideon Argus'}) do
    contents[#contents+1] = {guid='cd-'..IASetup.norm(n), name=n, description='Class Deck', type='Deck', cards={1, 2, 3}, cardNames={'a', 'b', 'c'}}
  end
  W.make{guid=IASetup.CLASS_BAG, type='Bag', nickname='Hero Class Decks', pos={x=-41.8, y=-2.7, z=3.2}, contents=contents}
  -- The Core Imperial deployment cards, face down where the mod's layout puts them (audit A2), named as the mod names
  -- them. A card drawn from the deck gets the mod's Spawn button and its Details row, as the mod's
  -- onObjectLeaveContainer gives them (audit A10): the row is shared by every card of that name, and a draw empties its
  -- token list. opts.noDeployDeck leaves the deck out.
  W.deployDrawn = 0
  if opts.noDeployDeck then return end
  local d = deck('', 'Imperial Deployment Cards', -71.25, -19.42, {'Darth Vader', 'Imperial Officer', 'Stormtrooper Elite',
    'Stormtrooper', 'Probe Droid', 'E-Web Engineer (1x2)', 'Imperial Officer', 'Stormtrooper', 'Trandoshan Hunter Elite'})
  d.rot = {x=180, y=0, z=0}
  local take = d.takeObject
  d.takeObject = function(p)
    local card = take(p)
    W.deployDrawn = W.deployDrawn+1
    local unit = W.cardData[card.nickname]
    if unit then
      W.cardRows[card.nickname] = W.cardRows[card.nickname] or {'Villain', 'The Core Set', 'No', unit.hp, 0, unit.n}
      local row = W.cardRows[card.nickname]
      row[12], row[13] = card.guid, {}
      card.description = 'Imperial Deployment Cards'
      card.buttons = {{label=card.nickname, click_function='Spawn'}}
      W.tableOn(card)
      card.setTable('Details', row)
    end
    return card
  end
end

local function copyOf(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = copyOf(x) end return out end

function FakeTTS.imperialAssault(P, opts)
  opts = opts or {}
  opts.players = opts.players or {{color='Blue', host=true}}
  local W = FakeTTS.new(opts)
  -- The numbers the mod's rows hold for the cards these tests draw (health, figures), and the rows themselves.
  W.cardData = {['Imperial Officer']={hp=3, n=1}, ['Probe Droid']={hp=5, n=1}, ['Stormtrooper']={hp=3, n=3},
    ['Stormtrooper Elite']={hp=5, n=3}, ['E-Web Engineer (1x2)']={hp=5, n=1}, ['Darth Vader']={hp=16, n=1}, ['Trandoshan Hunter Elite']={hp=8, n=2}}
  W.cardRows = {}
  W.wounds = {}
  -- getTable and setTable on an object, as TTS keeps a script table: a copy each way.
  function W.tableOn(obj)
    obj.tables = obj.tables or {}
    obj.getTable = function(k) return copyOf(obj.tables[k]) end
    obj.setTable = function(k, v) obj.tables[k] = copyOf(v); return true end
  end
  -- A figure token as the mod's token script keeps it (audit B4 to B6): health and strain, the bar prefix, the status
  -- icons and the activation. onClickEx with a condition's name turns it off; any other id clamps and redraws, and at 0
  -- health a hero is wounded (the sheet turns over, health back to full, endurance down 1) and an Imperial figure is
  -- taken off (destroyed when its group has one figure, otherwise put beside its card).
  local STATS = {Weakened=true, Stunned=true, Focused=true, Hidden=true, Bleeding=true}
  function W.token(obj, hp, strain, prefix, card, units)
    obj.script = {health={value=hp, max=hp}, Strain={value=0, max=strain}, prefix=prefix, stats={}, refreshed=0}
    obj.getTable = function(k) return copyOf(obj.script[k]) end
    obj.setTable = function(k, v) obj.script[k] = copyOf(v); return true end
    obj.call = function(fn, arg)
      local s = obj.script
      if fn=='getPrefix' then return s.prefix end
      if fn=='addstat' then s.stats[arg] = true; return true end
      if fn=='onClickEx' then
        local id = arg and arg.id
        if STATS[id] then s.stats[id] = false; return true end
        s.refreshed = s.refreshed+1
        s.health.value = math.max(0, math.min(s.health.max, s.health.value))
        if s.health.value==0 and s.Strain.max>0 then
          W.wounds[obj.nickname] = (W.wounds[obj.nickname] or 0)+1
          s.health.value, s.Strain.max = s.health.max, s.Strain.max-1
        elseif s.health.value==0 and string.sub(s.prefix, 1, 1)=='G' then
          if units==1 then obj.destruct() else local c = W.byGuid[card]; obj.pos = {x=c.pos.x, y=1, z=c.pos.z+3} end
        end
        return true
      end
    end
    return obj
  end
  if not opts.bare then
    W.make{guid=P.seats.Black.hand, type='Scripting', name='HandTrigger', pos={x=-28.48, y=3, z=-102.19}}
    W.make{guid=P.gmArea.fog, type='Scripting', name='FogOfWarTrigger', pos={x=35.36, y=3, z=-70.61}}
    W.make{guid=IASetup.IMPERIAL.guid, type='Model', nickname='Imperial Playmat', pos={x=3.7, y=-4.1, z=-73.1}, locked=true}
    W.make{guid=P.pieces.diceTray, type='Tile', name='Custom_Tile', pos={x=40, y=1, z=-40}, locked=true}
    if opts.modSetup then modSetup(W, opts) end
    -- opts.filler: that many more of the mod's objects (cards, tokens, models) away from Buddy's areas, for the request
    -- budget tests.
    for i=1,(opts.filler or 0) do
      local kind = ({'Card', 'Tile', 'Model'})[i%3+1]
      W.make{type=kind, nickname='Filler '..i, description=i%2==0 and 'Supply Cards' or '', pos={x=100+(i%40)*3, y=1, z=-60+math.floor(i/40)*3}, cardId=kind=='Card' and i or nil}
    end
  end
  W.mod = {threat=0, round=1, level=2, calls={}}
  W.spawned = {}
  local function decorate(obj)
    obj.setName = function(n) obj.nickname = n; return true end
    obj.setDescription = function(d) obj.description = d; return true end
    obj.setColorTint = function(c) obj.tint = c; return true end
    obj.setLock = function(v) obj.locked = v; return true end
    obj.buttonList = {}
    obj.createButton = function(b) obj.buttonList[#obj.buttonList+1] = b; return true end
    obj.clearButtons = function() obj.buttonList = {}; return true end
    obj.getButtons = function() return obj.buttonList end
    obj.TextTool = {setValue=function(v) obj.text = v; return true end, setFontSize=function(n) obj.fontSize = n; return true end}
    return obj
  end
  function W.installIA()
    W.install()
    -- A deck made by group() is named and described like any other object.
    local plainGroup = group
    group = function(list) local out = plainGroup(list); for _,o in ipairs(out) do decorateMade(o) end return out end
    -- The mod's Spawn, as its Global script does it for a hero sheet: refused for White; the sheet's buttons become the
    -- hero's dice and help buttons and it is locked; the hero's class deck comes out of the class deck bag beside the
    -- sheet (only from the bag), and the hero's figure is spawned.
    W.spawns = {}
    -- The mod's LoadMap for Aftermath (audit D1 to D3): the model, described "Current Map", and its four terminals, three
    -- crates and door at the squares of maps/aftermath.lua under the D3 layout (square (c, r) at x 6c-40.5, z 26.5-6r).
    -- opts.badMap puts every marker half a square off. No guard against a second call, as in the mod.
    W.loadMaps = {}
    if opts.modSetup then
      LoadMap = function(card, colour)
        W.loadMaps[#W.loadMaps+1] = {name=card.nickname, colour=colour}
        local off = opts.badMap and 3 or 0
        local function at(c, r) return {x=6*c-40.5+off, y=1.5, z=26.5-6*r} end
        W.make{type='Model', nickname=card.nickname, description='Current Map', pos={x=-1.5, y=1.37, z=5.5}, locked=true}
        for _,sq in ipairs({{7, 2}, {6, 4}, {3, 7}, {10, 8}}) do W.make{type='Model', nickname='Terminal', description='Current Map', pos=at(sq[1], sq[2])} end
        for _,sq in ipairs({{5, 2}, {4, 7}, {11, 8}}) do W.make{type='Model', nickname='Grey Crate', description='Current Map', pos=at(sq[1], sq[2])} end
        W.make{type='Model', nickname='Door', description='Current Map', pos={x=-2.8+off, y=1.5, z=-12.3}}
      end
      -- Any other mission: its terminals and crates on their squares under its D3 layout (agent/modmap.lua), worked out
      -- from Buddy's own mission and map files, as a self-consistent stand-in for the mod's model.
      local aftermathLoad = LoadMap
      LoadMap = function(card, colour)
        if card.nickname=='Aftermath' then return aftermathLoad(card, colour) end
        W.loadMaps[#W.loadMaps+1] = {name=card.nickname, colour=colour}
        local m = nil
        for _,x in pairs(IAMissions) do if x.name==card.nickname then m = x end end
        local L, grid = IAModMap.layout(m.map.grid), IAMap.maps[m.map.grid]
        W.make{type='Model', nickname=card.nickname, description='Current Map', pos={x=L.origin.x, y=1.37, z=L.origin.z}, locked=true}
        for _,o in ipairs(m.map.objects or {}) do
          if o.kind=='terminal' or o.kind=='crate' then
            local x, y = string.match(o.at, '^(%d+),(%d+)$')
            local c = IATable.centre(L, grid, tonumber(x), tonumber(y))
            W.make{type='Model', nickname=o.kind=='terminal' and 'Terminal' or 'Grey Crate', description='Current Map', pos={x=c.x, y=1.5, z=c.z}}
          end
        end
      end
      -- The mod's Clear Map (audit D4): every object described "Current Map" goes (the map, its markers and the Imperial
      -- figures), and every deployment card is turned face down and put back where its deck lies (not into it).
      W.clears = 0
      clearmap = function()
        W.clears = W.clears+1
        for _,o in ipairs(W.objects) do if o.description=='Current Map' then W.dying[#W.dying+1] = o end end
        for _,o in ipairs(W.objects) do
          if o.description=='Imperial Deployment Cards' and o.type=='Card' then o.pos = {x=-71.24, y=0.54, z=-19.42}; o.rot = {x=0, y=180, z=180} end
        end
      end
      Spawn = function(object, colour, reloaded)
        if colour=='White' then return end
        W.spawns[#W.spawns+1] = {name=object.nickname, colour=colour, reloaded=reloaded, at={x=object.pos.x, z=object.pos.z}, rotY=object.rot.y, drawn=W.deployDrawn}
        if (W.heroSheet or {})[object.nickname]~=object then
          -- A deployment card (audit C1): every figure of the group beside the card, described "Current Map", each with
          -- a bar row G1 to G16 and an entry in the card's shared Details row; it fails, as the mod's does, on a card
          -- with no Details.
          local data = object.getTable and object.getTable('Details')
          if not data then error('attempt to index a nil value (Details)') end
          W.gBars = (W.gBars or 0)+1
          local row = W.cardRows[object.nickname]
          for i=1,data[6] do
            local t = W.token(W.make{type='Model', nickname=object.nickname, description='Current Map', pos={x=object.pos.x, y=1, z=object.pos.z+(i-2)*1.5}},
              data[4], data[5], 'G'..W.gBars..'U'..i, object.guid, data[6])
            row[13][#row[13]+1] = {t.guid, object.guid, t.script.prefix, '#242526'}
          end
          object.setTable('Details', row)
          object.buttons = {{label='Attack', click_function='Attack'}, {label='Defense', click_function='Defense'}}
          return
        end
        object.buttons = {{label='Attack', click_function='Hero1Pressed'}, {label='W', click_function='Hero_Flip'}}
        object.locked = true
        local bag = W.byGuid[IASetup.CLASS_BAG]
        for _,c in ipairs(bag and bag.contents or {}) do
          if type(c)=='table' and c.name==object.nickname then
            bag.takeObject({guid=c.guid, position={x=object.pos.x-2.1*4, y=1, z=object.pos.z-0.65*4}})
            break
          end
        end
        -- The hero's figure (audit B1): named for the hero, described "Token", with a hero bar row P1 to P4.
        W.pBars = (W.pBars or 0)+1
        W.token(W.make{type='Figurine', nickname=object.nickname, description='Token', pos={x=object.pos.x, y=1, z=object.pos.z+6}},
          10, 4, 'P'..W.pBars, object.guid, 1)
      end
    end
    -- The mod's global UI, for the activation icons (audit B6): toggleAT swaps one between Start and End.
    W.ui = {}
    UI.getAttribute = function(id, attr)
      if not W.ui[id] and string.find(id, '_AT$') then W.ui[id] = {image='Activation_Start'} end
      return W.ui[id] and W.ui[id][attr]
    end
    toggleAT = function(player, option, id)
      local e = W.ui[id] or {image='Activation_Start'}
      W.ui[id] = e
      e.image = e.image=='Activation_Start' and 'Activation_End' or 'Activation_Start'
    end
    spawnObject = function(spec)
      local obj = decorate(W.make{type=spec.type, pos=spec.position, rot=spec.rotation})
      W.spawned[#W.spawned+1] = obj
      return obj
    end
    if not opts.noTrackers then
      local M = W.mod
      local function gm(player, name) M.calls[#M.calls+1] = name..':'..tostring(player and player.color); return player and player.color=='Black' end
      getThreat = function() return M.threat end
      getRound = function() return M.round end
      getThreatLevel = function() return M.level end
      ThreatAdd = function(p) if gm(p, 'ThreatAdd') then M.threat = math.min(20, M.threat+1) end end
      ThreatSub = function(p) if gm(p, 'ThreatSub') then M.threat = math.max(0, M.threat-1) end end
      ThreatLevelAdd = function(p) if gm(p, 'ThreatLevelAdd') then M.level = M.level%6+1; if M.level<2 then M.level = 2 end end end
      EndofRound = function(p) if gm(p, 'EndofRound') then M.round = M.round+1; M.threat = math.min(20, M.threat+M.level) end end
      -- The mod's quiet setters: one number each, no colour check, no chat line, no cap (audit, finding 3).
      setThreat = function(n) M.calls[#M.calls+1] = 'setThreat:'..tostring(n); M.threat = n end
      setRound = function(n) M.calls[#M.calls+1] = 'setRound:'..tostring(n); M.round = n end
      setThreatLevel = function(n) M.calls[#M.calls+1] = 'setThreatLevel:'..tostring(n); M.level = n end
      setCredits = function(n) M.calls[#M.calls+1] = 'setCredits:'..tostring(n); M.credits = n end
      setXP = function(n) M.calls[#M.calls+1] = 'setXP:'..tostring(n); M.xp = n end
      flipATs = function() M.calls[#M.calls+1] = 'flipATs' end
    else
      getThreat, getRound, getThreatLevel, ThreatAdd, ThreatSub, ThreatLevelAdd, EndofRound = nil, nil, nil, nil, nil, nil, nil
      setThreat, setRound, setThreatLevel, setCredits, setXP, flipATs = nil, nil, nil, nil, nil, nil
    end
  end
  -- Pieces Buddy spawned, by name.
  function W.named(name)
    for _,o in ipairs(W.objects) do if o.nickname==name then return o end end
  end
  -- A person drags a hero sheet onto a seat's organiser.
  -- A person presses the button with their hero's name on their sheet (the mod's Spawn).
  function W.press(name, colour) Spawn(W.heroSheet[name], colour, false) end
  function W.drag(name, colour)
    local m = IASetup.MATS[colour]
    W.heroSheet[name].pos = {x=m.x-8, y=0.3, z=m.z}
  end
  return W
end
