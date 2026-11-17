-- Imperial Assault: the mod's campaign setup as steps, Buddy's choices in it, and what it says (IASetup, continued from
-- agent/setup.lua). The agent (IAAgent) calls these from its tick, its legal choices, its waiting list, its act and its
-- note. A setup choice is an action {type='setup', kind=...}: Black takes its class and builds its agenda deck, a Rebel
-- Buddy takes its hero, and the Rebels choose four green side missions (a Rebel Buddy proposes them and a person says
-- yes or no). People's own heroes are theirs to drag onto their organisers; Buddy reads them from the table.
local S = IASetup
local norm, find = S.norm, S.find

local function cards() return IACampaignCards and IACampaignCards.core or {} end

function S.state(st)
  st.setup = st.setup or {told={}, greens={}}
  return st.setup
end
local function wanted(st) local o = S.state(st).options; return o and o.campaign end

-- The areas the mission will need: the mod's own map (agent/modmap.lua) where it has a layout, or else Buddy's grid,
-- each with a margin, and Buddy's board.
function S.areas(st)
  local Ag = IAAgent
  local m = IAMissions and IAMissions[st.mission or 'aftermath']
  local grid = m and IAMap.maps[m.map.grid]
  local L = st.layout or (m and IAModMap.layout(m.map.grid)) or (m and IATable.LAYOUTS[m.map.grid]) or IATable.LAYOUTS.aftermath
  local out = {}
  if grid then
    local W, H = #grid.rows[1], #grid.rows
    local a, b = IATable.corner(L, grid, 0, 0), IATable.corner(L, grid, W, H)
    out[1] = {x1=math.min(a.x, b.x)-2, x2=math.max(a.x, b.x)+1, z1=math.min(a.z, b.z)-1, z2=math.max(a.z, b.z)+2}
  end
  local b = Ag.boardAt(st)
  out[#out+1] = {x1=b.x-6, x2=b.x+6, z1=b.z-5, z2=b.z+5}
  return out
end

local function heroName(id) return IATactics.UNITS[id] and IATactics.UNITS[id].name or tostring(id) end
local function className(id) local c = (cards().imperialClasses or {})[id]; return c and c.name or tostring(id) end
local function sideName(id) for _,sm in ipairs(cards().sideMissions or {}) do if sm.mission==id then return sm.name end end return tostring(id) end
local function list(names)
  if #names<=1 then return names[1] or '' end
  return table.concat(names, ', ', 1, #names-1)..' and '..names[#names]
end
S.list = list
local function inPeriod(r)
  local c = IACampaigns and IACampaigns.core or {}
  return not r or not c.timePeriod or (c.timePeriod>=r[1] and c.timePeriod<=r[2])
end

-- The six agenda sets Buddy takes: the Core sets it knows, in the campaign's time period, that are on the table.
function S.agendaChoice(snap)
  local out = {}
  for _,set in ipairs(cards().agendaSets or {}) do
    local ok = find(snap.agendas, set.id)~=nil and inPeriod(set.timePeriod)
    for _,card in ipairs(set.cards or {}) do if not inPeriod(card.timePeriod) then ok = false end end
    if ok and #out<6 then out[#out+1] = set.id end
  end
  return out
end

-- Green side missions still open: on the table, in the time period, not chosen, and no second one for an ally.
function S.greenChoice(snap, chosen)
  local out, allies, have = {}, {}, {}
  for _,id in ipairs(chosen or {}) do have[id] = true end
  for _,sm in ipairs(cards().sideMissions or {}) do if have[sm.mission] and sm.ally then allies[sm.ally] = true end end
  for _,sm in ipairs(cards().sideMissions or {}) do
    local onTable = snap.sideNames and snap.sideNames.green and snap.sideNames.green[norm(sm.name)]
    if sm.deck=='green' and inPeriod(sm.timePeriod) and onTable and not have[sm.mission] and not (sm.ally and allies[sm.ally]) then
      out[#out+1] = sm
    end
  end
  return out
end

-- An all-Buddy table: at least one Rebel Buddy, and no seat a person's. Nobody is there to ask.
local function allBuddy(st)
  local Ag = IAAgent
  local buddies = 0
  for _,c in ipairs(Ag.REBELS) do
    local ctl = Ag.controller(st, c)
    if ctl=='person' then return false end
    if ctl=='buddy' then buddies = buddies+1 end
  end
  return buddies>0
end

-- What is left of the setup, in the mod's order. Each step: {id=, done=, text=, person=} (text says what is needed now;
-- person: it asks something of a person at the table, so it is the setup's note; Buddy's own steps are said in the
-- table's chat only).
function S.steps(st, snap)
  local Ag = IAAgent
  local su = S.state(st)
  local out = {}
  local function step(id, done, text, person) out[#out+1] = {id=id, done=done and true or false, text=text, person=person and true or false} end
  step('expansions', snap.phase~='menu', 'Choose the expansions on the mod\'s menu, then press Done (or type setup core for a Core campaign).', not allBuddy(st))
  local missing, count, buddyMissing = {}, 0, false
  for _,c in ipairs(Ag.REBELS) do
    local s = Ag.seat(st, c)
    local on = snap.onMat[c]
    if on and not string.find(on, '^unknown:') then count = count+1
    elseif s.controller=='person' then missing[#missing+1] = c
    elseif s.controller=='buddy' then buddyMissing = true end
  end
  local unready, buddyUnready = {}, false
  for _,c in ipairs(Ag.REBELS) do
    local u = snap.unready and snap.unready[c]
    if u=='person' then unready[#unready+1] = c elseif u then buddyUnready = true end
  end
  local heroesText = #missing>0 and (list(missing)..': drag your hero sheet onto your organiser (the coloured mat above the map).')
    or #unready>0 and (list(unready)..': press the button with your hero\'s name on your hero sheet.')
    or (buddyMissing or buddyUnready) and 'Buddy is setting out its heroes.'
    or 'Two to four heroes play: drag a hero sheet onto each player\'s organiser.'
  step('heroes', #missing==0 and not buddyMissing and count>=2 and #unready==0 and not buddyUnready, heroesText,
    #missing>0 or #unready>0 or not (buddyMissing or buddyUnready))
  local camp = wanted(st)
  if camp then
    local saved = camp.record~=nil
    local classOn = su.class~=nil
    for _,c in ipairs(snap.classes) do if c.imperial then classOn = true end end
    step('class', saved or classOn, 'Black (Buddy) chooses the Imperial class.')
    step('agenda', saved or su.agenda~=nil or snap.agendaDeck~=nil, 'Black (Buddy) builds its agenda deck from six agenda sets.')
    step('side', saved or su.campaign~=nil, 'The Rebels choose four green side missions, and Buddy deals the side mission deck.', not allBuddy(st))
  end
  step('clear', #snap.loose==0, 'Buddy moves the unused '..list(snap.loose)..' out of the way of its map and board.')
  return out
end
function S.current(st, snap)
  if not snap or snap.phase=='none' then return nil end
  for _,s in ipairs(S.steps(st, snap)) do if not s.done then return s end end
end

-- The Rebel seats for the party's shared setup choices: the first Rebel Buddy, and the first person.
local function partySeats(st)
  local Ag = IAAgent
  local buddy, person = nil, nil
  for _,c in ipairs(Ag.REBELS) do
    local ctl = Ag.controller(st, c)
    if ctl=='buddy' and not buddy then buddy = c end
    if ctl=='person' and not person then person = c end
  end
  return buddy, person
end

function S.legal(st, colour)
  local Ag = IAAgent
  local snap = st.setupSnap
  local cur = S.current(st, snap)
  local s0 = Ag.seat(st, colour)
  local out = {}
  if not cur or not s0 then return out end
  local su = S.state(st)
  local rev = tostring(st.revision)
  if cur.id=='heroes' and s0.side=='rebel' and s0.controller=='buddy' and not snap.onMat[colour] then
    local want = (su.options and su.options.heroes or {})[colour] or s0.hero
    local free = {}
    for _,h in ipairs(snap.heroes) do if not h.mat then free[#free+1] = h end end
    table.sort(free, function(a, b) if (a.id==want)~=(b.id==want) then return a.id==want end return a.id<b.id end)
    for i,h in ipairs(free) do
      out[#out+1] = {id=rev..':h'..i, type='setup', kind='hero', hero=h.id, label='Take '..heroName(h.id),
        reason=h.id==want and ('Buddy plays '..heroName(h.id)..', as it was asked to.') or ('Buddy plays '..heroName(h.id)..', a hero nobody has taken.')}
    end
  elseif cur.id=='class' and colour==Ag.IMPERIAL then
    local value = {militaryMight=3, technologicalSuperiority=2, subversiveTactics=1}
    for i,c in ipairs(snap.classes) do
      out[#out+1] = {id=rev..':c'..i, type='setup', kind='class', class=c.id, label='Take the Imperial class '..c.name, value=value[c.id] or 0}
    end
    table.sort(out, function(a, b) if a.value~=b.value then return a.value>b.value end return a.class<b.class end)
  elseif cur.id=='agenda' and colour==Ag.IMPERIAL then
    local sets = S.agendaChoice(snap)
    if #sets==6 then out[1] = {id=rev..':a1', type='setup', kind='agenda', sets=sets, label='Build the agenda deck from six agenda sets'} end
  elseif cur.id=='side' and s0.side=='rebel' then
    local buddy, person = partySeats(st)
    if buddy and colour==buddy and not su.greensByPerson then
      local four = {}
      for _,sm in ipairs(S.greenChoice(snap, {})) do if #four<4 then four[#four+1] = sm end end
      if #four==4 then
        local ids, shown = {}, {}
        for i,sm in ipairs(four) do ids[i] = sm.mission; shown[i] = sm.name end
        out[1] = {id=rev..':g1', type='setup', kind='greens', ids=ids, label='Choose the green side missions '..list(shown),
          needsConsentFrom=person, prompt='shall the four green side missions be '..list(shown)..'? Each rewards a different ally.',
          reason='Four green side missions, each rewarding a different ally.'}
      end
    elseif colour==person and (not buddy or su.greensByPerson) then
      for i,sm in ipairs(S.greenChoice(snap, su.greens)) do
        out[#out+1] = {id=rev..':g'..i, type='setup', kind='green', mission=sm.mission,
          label='Choose '..sm.name..(sm.ally and (' (its ally: '..heroName(sm.ally)..')') or '')}
      end
    end
  end
  return out
end

function S.waiting(st)
  local Ag = IAAgent
  local out = {}
  local seats = {Ag.IMPERIAL}
  for _,c in ipairs(Ag.REBELS) do seats[#seats+1] = c end
  for _,c in ipairs(seats) do
    if Ag.controller(st, c)~='empty' and #S.legal(st, c)>0 then out[#out+1] = {seat=c, kind='decision'} end
  end
  return out
end

-- The campaign record from the table and the choices, then the side mission deck dealt from the record's own list.
local function finishSide(st, T)
  local Ag = IAAgent
  local su = S.state(st)
  local heroes = {}
  for _,c in ipairs(Ag.REBELS) do
    local id = st.setupSnap.onMat[c]
    if id and not string.find(id, '^unknown:') then heroes[#heroes+1] = id end
  end
  local camp = wanted(st) or {}
  local cs, why = IAStage.begin({group=camp.group, heroes=heroes, imperialClass=su.class, agendaSets=su.agenda, green=su.greens,
    seed=su.options and su.options.seed or math.random(1, 2147483646)})
  if not cs then su.greens = {}; return nil, 'the campaign could not start: '..tostring(why) end
  local ok, dealt = S.buildSideDeck(T, st.setupSnap, cs.record.sideDeck)
  su.campaign = cs
  Ag.say(st, T, ok and 'Buddy deals the side mission deck face down: the red mission of each hero, the four greens, and four grey ones at random that nobody sees.'
    or ('Buddy keeps the side mission deck in its campaign record ('..tostring(dealt)..').'))
  return true
end

function S.apply(st, T, colour, a)
  local Ag = IAAgent
  local su = S.state(st)
  local snap = st.setupSnap
  local ok, why = true, nil
  -- Buddy's own moves make new objects (a class deck out of the bag, the agenda deck, the side deck): scan again next.
  if st.setupCache then st.setupCache.force = true end
  if a.kind=='hero' then
    ok, why = S.placeHero(T, snap, colour, a.hero, st.setupCache)
    if ok then
      -- Remembered: the sheet slides there smoothly, and a look at the table on its way must not offer the take again.
      su.placed = su.placed or {}
      su.placed[colour] = a.hero
      Ag.seat(st, colour).hero = a.hero
      snap.onMat[colour] = a.hero
      for _,h in ipairs(snap.heroes) do if h.id==a.hero then h.mat = colour end end
      Ag.say(st, T, Ag.seatLabel(st, colour)..' takes '..heroName(a.hero)..': its hero sheet goes onto the '..colour..' organiser.')
    end
  elseif a.kind=='class' then
    ok, why = S.placeClass(T, snap, a.class)
    if ok then su.class = a.class; Ag.say(st, T, 'The Empire takes the Imperial class '..className(a.class)..'.') end
  elseif a.kind=='agenda' then
    ok, why = S.placeAgenda(T, snap, a.sets)
    if ok then su.agenda = a.sets; Ag.say(st, T, 'The Empire builds its agenda deck from six agenda sets, face down.') end
  elseif a.kind=='greens' then
    local shown = {}
    for i,id in ipairs(a.ids) do shown[i] = sideName(id) end
    su.greens = a.ids
    Ag.say(st, T, 'The green side missions are '..list(shown)..'.')
    ok, why = finishSide(st, T)
  elseif a.kind=='green' then
    su.greens[#su.greens+1] = a.mission
    Ag.say(st, T, Ag.seatLabel(st, colour)..' chooses '..sideName(a.mission)..' ('..#su.greens..' of 4).')
    if #su.greens==4 then ok, why = finishSide(st, T) end
  else ok, why = nil, 'not a setup choice' end
  Ag.bump(st)
  return ok, why
end

-- A person's no to a Rebel Buddy's green side missions: the person chooses them instead.
function S.declined(st, a) if a and a.kind=='greens' then S.state(st).greensByPerson = true end end

-- What Buddy says on the expansions menu, a line each: the Buddy window keeps 400 characters of a line
-- (src/imperial-assault.js), so the ticked list has a line of its own.
local function expansionAdvice(snap)
  local ticked = {}
  for _,n in ipairs(S.EXPANSIONS) do if snap.expansions[n] then ticked[#ticked+1] = n end end
  local out = {'Imperial Assault setup: Buddy knows the Core Set\'s heroes, classes, agenda sets and missions. For a Core campaign, untick all eight expansions on the mod\'s menu, then press Done. Each tick lays out that set\'s heroes, Imperial classes, agenda sets and side missions to choose from.'}
  if #ticked>0 then out[#out+1] = 'Ticked now: '..list(ticked)..'.' end
  return out
end

-- A Core campaign on the mod's expansions menu, done by Buddy: asked for (the Buddy window's setup core, or the board's
-- button), or by itself at an all-Buddy table. Only ticked sets are unticked, then the menu's own Done lays the Core
-- Set out. Buddy's board goes first, as the mod lays cards out where it stands.
function S.core(st, T, why)
  local Ag = IAAgent
  local snap = st.setupSnap
  if not snap or snap.phase=='none' then return false, 'The mod\'s expansions menu isn\'t on the table.' end
  -- Typed after Buddy (or someone) already did it: nothing left to do, and nothing to turn down.
  if snap.phase~='menu' then return true end
  local ok, n, whyNot = S.untickAll(T)
  if not ok then return false, 'Buddy could not set up a Core campaign: '..whyNot..'. Please untick the expansions and press Done on the mod\'s menu.' end
  Ag.dropBoard(st, T)
  local done, whyDone = S.pressMenuDone(T)
  if not done then return false, 'Buddy unticked the expansions, but '..whyDone..'. Please press Done on the mod\'s menu.' end
  if st.setupCache then st.setupCache.force = true end
  S.state(st).told.expansions = true
  Ag.say(st, T, (why or '')..'Buddy unticked all eight expansions on the mod\'s menu and pressed its Done: the mod lays out the Core Set\'s cards'
    ..(n<8 and (' ('..(8-n)..' were unticked already)') or '')..'.')
  Ag.bump(st)
  return true
end

local GUIDE = {
  heroes = 'Step 2: each Rebel player drags a hero sheet onto their organiser (the coloured mats above the map). Buddy\'s Rebel seats take their own.',
  class = 'Step 3: Black (Buddy) chooses an Imperial class deck.',
  agenda = 'Step 4: Black (Buddy) chooses six agenda sets. Which ones stays secret.',
  side = 'Steps 5 and 6: the campaign is the Core campaign, the only one Buddy knows. The Rebels choose four green side missions, and Buddy deals the side mission deck.',
}

-- Each request: read the table, settle the seats from the organisers, move the phase on, and say what is next once.
function S.tick(st, T)
  local Ag = IAAgent
  if (st.phase~='seating' and st.phase~='setup') or st.campaign then return end
  S.AREAS = S.areas(st)
  local own = {}
  for _,g in pairs(st.pieces or {}) do own[g] = true end
  -- The cache keeps the table scan between requests (agent/setup.lua): each request runs on TTS's main thread.
  st.setupCache = st.setupCache or {}
  local snap = S.read(T, own, st.setupCache)
  st.setupSnap = snap
  if snap.phase=='none' then if st.phase=='setup' then st.phase = 'seating'; Ag.bump(st) end return end
  local su = S.state(st)
  -- A hero sheet Buddy put on an organiser counts as there while it slides into place.
  for c,hero in pairs(su.placed or {}) do
    if not snap.onMat[c] then
      snap.onMat[c] = hero
      for _,h in ipairs(snap.heroes) do if h.id==hero then h.mat = c end end
    end
  end
  local function tell(key, text) if not su.told[key] then su.told[key] = true; Ag.say(st, T, text) end end
  for _,c in ipairs(Ag.REBELS) do
    local s = Ag.seat(st, c)
    local on = snap.onMat[c]
    if on and string.find(on, '^unknown:') then
      tell('unknown:'..c..on, 'Buddy doesn\'t know '..string.sub(on, 9)..', on the '..c..' organiser, yet: please choose one of the Core heroes.')
    elseif on then
      if s.controller=='empty' then
        s.controller = 'person'
        tell('seat:'..c, c..' has a hero sheet on its organiser, so it is a person\'s seat.')
      end
      local want = (su.options and su.options.heroes or {})[c]
      if want and want~=on then
        tell('hero:'..c..on, 'The '..c..' organiser has '..heroName(on)..', not '..heroName(want)..' as Buddy was started with. Buddy goes with the table.')
      end
      s.hero = on
    end
  end
  -- Hero sheets into their organisers' slots (a person's sheet anywhere on the mat already counts), and Buddy's own
  -- seats' class decks too: this also re-seats anything of Buddy's left out of place before it joined.
  -- Then the mod sets each hero out (its Spawn): Buddy presses its own seats' sheets' buttons, and reminds a person
  -- once to press theirs. snap.unready lists the seats whose hero the mod hasn't set out yet.
  snap.unready = {}
  for _,c in ipairs(Ag.REBELS) do
    local on = snap.onMat[c]
    if on and not string.find(on, '^unknown:') then
      local own = Ag.controller(st, c)=='buddy'
      local moved, state = S.seatHero(T, snap, c, on, own, st.setupCache)
      if moved then st.setupCache.force = true end -- the mod's Spawn makes new objects: the next request scans for them
      if state=='spawned' then
        -- Pressed: the mod's Spawn ran if the sheet's Spawn button has gone.
        local h = S.find(snap.heroes, on)
        local sheet = h and T.get(h.guid)
        if sheet and not S.hasSpawn(sheet) then Ag.say(st, T, c..' (Buddy) pressed '..heroName(on)..'\'s button: the mod set out '..heroName(on)..'.')
        else Ag.say(st, T, c..' (Buddy) pressed '..heroName(on)..'\'s button, but the mod did not set the hero out. Please press the button with its name on the sheet.'); state = 'failed' end
      elseif state=='failed' and own then
        tell('spawnfail:'..c..on, c..' (Buddy) could not press '..heroName(on)..'\'s button. Please press the button with its name on the hero sheet.')
      end
      if state~='ready' and state~='spawned' then snap.unready[c] = own and 'buddy' or 'person' end
      if state=='waiting' and not own then
        tell('spawn:'..c..on, c..': press the button with '..heroName(on)..'\'s name on your hero sheet. The mod then sets out the hero\'s figure, tokens and class deck.')
      end
      if state=='noSpawn' then tell('nospawn:'..c, 'Buddy can\'t find the mod\'s Spawn to set out '..heroName(on)..': please press the button with its name on the hero sheet.') end
    end
  end
  -- The mod's help menu covers the laid-out hero sheets: moved aside once (position only).
  if snap.phase=='choosing' and not su.menuMoved and S.moveMenu(T) then
    su.menuMoved = true
    tell('menu', 'Buddy moved the mod\'s help menu to the right of the cards, beside the story decks, so the hero sheets under it can be seen. Its steps and Done work as before.')
  end
  local cur = S.current(st, snap)
  local sig = snap.phase..'|'..(cur and cur.id or 'ready')
  for _,c in ipairs(Ag.REBELS) do sig = sig..'|'..tostring(snap.onMat[c]) end
  if sig~=su.sig then su.sig = sig; Ag.bump(st) end
  st.phase = cur and 'setup' or 'seating'
  if snap.phase=='menu' then
    if allBuddy(st) and not su.coreTried then
      -- Nobody to ask: Buddy does it itself, once (a failure is said, and the menu is left to the host).
      su.coreTried = true
      local ok, whyNot = S.core(st, T, 'Nobody at this table is a person, so Buddy sets up a Core campaign itself. ')
      if not ok then Ag.say(st, T, whyNot) end
    elseif not su.told.expansions then
      su.told.expansions = true
      for _,line in ipairs(expansionAdvice(snap)) do Ag.say(st, T, line) end
      Ag.say(st, T, 'Buddy can do it for you: type setup core in the Buddy window, or press Set up a Core campaign on Buddy\'s board, and Buddy unticks them and presses the menu\'s Done.')
    end
  end
  if cur and GUIDE[cur.id] then tell(cur.id, GUIDE[cur.id]) end
  if cur and cur.id=='clear' then
    local moved, agendas = S.clearAreas(T, snap)
    local count = #moved+agendas
    if count>0 then
      st.setupCache.force = true
      local what = {}
      for _,n in ipairs(moved) do what[#what+1] = n end
      if agendas>0 then what[#what+1] = agendas..' other card'..(agendas==1 and '' or 's')..' or deck'..(agendas==1 and '' or 's') end
      Ag.say(st, T, 'Buddy moved '..count..' unused card'..(count==1 and '' or 's')..' out of the way of its map and board: '..list(what)..'. They are in one pile beside the Blue organiser.')
    end
  end
  if not cur then tell('ready', 'The setup is done. Type start in the Buddy window, or press Start the mission on Buddy\'s board.') end
end

-- The setup's note: only a step that asks something of a person (the Buddy window says it; Buddy's own steps are in
-- the table's chat already).
function S.note(st)
  local cur = S.current(st, st.setupSnap)
  return cur and cur.person and ('Setup: '..cur.text) or nil
end
