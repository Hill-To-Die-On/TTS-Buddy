-- The Horrified table agent (protocol version 2, docs/multi-seat.md): Universal Monsters for 1 to 5 seats, each a
-- person, a Buddy or empty. The rules state (tts/horrified/rules.lua) is the authority; the agent moves the mod's
-- real pieces to match it after every action and every Monster Phase step, and announces each step in chat.
-- Everything in Horrified is public except the order of the decks and what is left in the item bag; no view ever
-- carries those (only counts).
-- Before a game the host can open the tutorial (tts/horrified/tutorial.lua). A guided game (control start with
-- guided) pauses before each Hero Phase with a summary and before each Monster Phase step with a preview, and while
-- confirm is on a Buddy seat's move waits for a person's OK.
HorrifiedAgent = {}
local A = HorrifiedAgent
local H, HA, HT, J = Horrified, HorrifiedActions, HorrifiedTable, Workshop.json
A.VERSION = 'horrified-agent/1'
A.ANNOUNCEMENTS = 30
A.PAGE = 9
A.PAUSE = {say=0.9, move=0.8, attack=1.2, card=1.0}
A.CONTROLLERS = {person=true, buddy=true, empty=true}
A.CYCLE = {empty='person', person='buddy', buddy='empty'}
-- Monster choices offered on the table: a first game, standard and harder.
A.PRESETS = {
  {'dracula','creature'}, {'dracula','creature','wolfman'}, {'mummy','invisibleman','frankenstein'},
  {'dracula','mummy','creature','wolfman'}, {'dracula','mummy','frankenstein','creature','wolfman','invisibleman'},
}

local function data() return HorrifiedData end
local function copy(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = copy(x) end return out end
-- A copy of the rules state that shares the board and card tables rather than copying them.
local function copyState(s)
  local board, cards = s.board, s.cards
  s.board, s.cards = nil, nil
  local out = copy(s)
  s.board, s.cards = board, cards
  out.board, out.cards = board, cards
  return out
end
local function bump(st) st.revision = st.revision+1 end
local function list(t) local out = J.array({}) for k,v in ipairs(t) do out[k] = v end return out end
local function esc(text) return (string.gsub(tostring(text or ''), '[&<>"]', {['&']='&amp;', ['<']='&lt;', ['>']='&gt;', ['"']='&quot;'})) end
local function capital(text) return (string.gsub(text, '^%l', string.upper)) end
local function names(list)
  if #list<=1 then return list[1] or '' end
  return table.concat(list, ', ', 1, #list-1)..' and '..list[#list]
end

function A.newState(P)
  local seats = {}
  for _,colour in ipairs(P.seatOrder.colours) do seats[#seats+1] = {colour=colour, hero=P.seats[colour].hero, controller='empty'} end
  return {revision=1, phase='seating', status='running', matchId='', round=0, seq=0, announcements={},
    receipts={byId={}, order={}}, seats=seats, preset=1, queue={}, nextStepAt=0, home={}, cardGuid={},
    learned={}, asked={}, passes={}, pages={}, takenOver={}, order={}}
end

-- Seats ------------------------------------------------------------------------------------------------------------
local function seat(st, colour) for _,s in ipairs(st.seats) do if s.colour==colour then return s end end end
local function controller(st, colour)
  local s = seat(st, colour)
  if not s then return nil end
  if st.takenOver[colour] then return 'person' end
  return s.controller
end
local function heroIndex(st, colour) for i,c in ipairs(st.order) do if c==colour then return i end end end
local function heroLabel(st, colour)
  local i = heroIndex(st, colour)
  local s = seat(st, colour)
  local who = controller(st, colour)=='buddy' and 'Buddy' or 'person'
  return colour..' ('..who..', '..HA.HERO_NAMES[s.hero]..')'
end
local function seatList(st)
  local out = J.array({})
  for _,s in ipairs(st.seats) do out[#out+1] = {colour=s.colour, controller=controller(st, s.colour), hero=s.hero, team='heroes'} end
  return out
end
local function currentColour(st) local s = st.rules; return s and st.order[s.turn] end

-- Announcements ----------------------------------------------------------------------------------------------------
local function say(st, T, text, loud)
  st.seq = st.seq+1
  st.announcements[#st.announcements+1] = {seq=st.seq, text=text}
  while #st.announcements>A.ANNOUNCEMENTS do table.remove(st.announcements, 1) end
  T.say(text, loud)
end
local function queue(st, step) st.queue[#st.queue+1] = step end

-- Item knowledge ------------------------------------------------------------------------------------------------------
local function knownStrength(st, name)
  local d = data().items[name]
  if d and d.strength then return d.strength end
  local l = st.learned[name]
  return l and l.strength
end
-- Items on view (on the board or held) whose strength Buddy doesn't know yet.
local function unknownOnView(st)
  local s = st.rules
  local out, seen = {}, {}
  local function check(id)
    local it = s.items[id]
    if it.strength==nil and not seen[it.name] then seen[it.name] = true; out[#out+1] = {name=it.name, colour=it.colour, id=id} end
  end
  for _,list in pairs(s.at) do for _,id in ipairs(list) do check(id) end end
  for _,h in ipairs(s.heroes) do for _,id in ipairs(h.items) do check(id) end end
  table.sort(out, function(a,b) return a.name<b.name end)
  return out
end
local function learn(st, T, name, strength, how)
  local s = st.rules
  if not s or type(name)~='string' or type(strength)~='number' or strength<1 or strength>9 then return false, 'Say which Item and its number (1 to 9).' end
  local colour, found = nil, false
  for _,it in pairs(s.items) do if it.name==name then it.strength = strength; colour = it.colour; found = true end end
  if not found then return false, 'There is no Item called '..name..' in this game.' end
  st.learned[name] = {strength=strength, colour=colour, how=how}
  bump(st)
  say(st, T, 'Thanks: the '..name..' is '..colour..' '..strength..'. Buddy will remember that.')
  return true
end

-- Hidden-safe description of the game -------------------------------------------------------------------------------
local function itemView(s, id)
  local it = s.items[id]
  return {id=id, name=it.name, colour=it.colour, strength=it.strength or J.null, place=it.place}
end
local function cardView(id)
  local c = data().monsterCards[id]
  if not c then return J.null end
  local strike = J.array({}) for i,m in ipairs(c.strike) do strike[i] = m end
  local ev = data().events[c.event]
  return {card=id, items=c.items, event=c.event, eventText=ev and ev.text or '', villager=c.villager or J.null, place=c.place or J.null, strike=strike, move=c.move, dice=c.dice}
end
local function stateView(st, T, P)
  local s = st.rules
  if not s then return J.null end
  local heroes = J.array({})
  for i,h in ipairs(s.heroes) do
    local items, perks = J.array({}), J.array({})
    for k,id in ipairs(h.items) do items[k] = itemView(s, id) end
    for k,card in ipairs(h.perks) do local key = H.perkOf(card); perks[k] = {card=card, perk=key, text=data().perks[key].text} end
    heroes[i] = {seat=st.order[i], hero=h.id, space=h.space or J.null, items=items, perks=perks, cure=h.cure==true,
      soul=s.soul==i, hunted=s.hunted==i, actions=data().heroes[h.id].actions}
  end
  local monsters = {}
  for name,m in pairs(s.monsters) do monsters[name] = {space=m.space or J.null, defeated=m.defeated==true} end
  local villagers = {}
  for name,space in pairs(s.villagers) do villagers[name] = space end
  local board = {}
  for space,list in pairs(s.at) do if #list>0 then local l = J.array({}) for k,id in ipairs(list) do l[k] = itemView(s, id) end board[space] = l end end
  local discard = J.array({}) for k,id in ipairs(s.discard) do discard[k] = itemView(s, id) end
  local coffins = J.array({}) for _,place in ipairs(data().monsters.dracula.coffins) do if s.coffins[place] then coffins[#coffins+1] = place end end
  local tablet = {}
  for spot,sc in pairs(s.tablet) do tablet[spot] = {n=sc.n, up=sc.up} end
  local cure = J.array({}) for j,id in pairs(s.cureSpots) do cure[j] = id and itemView(s, id) or J.null end
  local evidence = {} for place,id in pairs(s.evidence) do evidence[place] = itemView(s, id) end
  local monsterDiscard = J.array({}) for k,id in ipairs(s.monsterDiscard) do monsterDiscard[k] = id end
  local perkDiscard = J.array({}) for k,id in ipairs(s.perkDiscard) do perkDiscard[k] = id end
  local unknown = J.array({})
  for k,u in ipairs(unknownOnView(st)) do
    local obj = T.get(P.itemTokens[u.id].guid)
    local image = J.null
    if obj then local ok, c = pcall(function() return obj.getCustomObject() end); if ok and type(c)=='table' and c.image then image = c.image end end
    unknown[k] = {name=u.name, colour=u.colour, image=image}
  end
  local learned = {}
  for name,l in pairs(st.learned) do learned[name] = {strength=l.strength, colour=l.colour, how=l.how} end
  local last = s.monsterDiscard[#s.monsterDiscard]
  return {terror=s.terror, terrorMax=data().terrorTrack.skull, frenzy=s.frenzy, monsters=monsters, heroes=heroes,
    villagers=villagers, items=board, bagCount=#s.bag, discard=discard, monsterDeckCount=#s.monsterDeck,
    perkDeckCount=#s.perkDeck, monsterDiscard=monsterDiscard, perkDiscard=perkDiscard, lastCard=last and cardView(last) or J.null,
    coffins=coffins, smashed=s.smashed, tablet=tablet, boat=s.boat, boatLength=#data().boatPath, cureSpots=cure,
    evidence=evidence, humanity=s.humanity, skipMonster=s.skipMonster==true, unknownItems=unknown, learnedItems=learned}
end

-- Who is being waited for, and what each seat may do -------------------------------------------------------------
local function playing(st) return st.phase=='playing' and st.rules and st.rules.phase=='hero' end
function A.waitingFor(st)
  local out = J.array({})
  if st.phase=='seating' then return out end
  if st.status~='running' or st.phase~='playing' then return out end
  if st.guide then out[1] = {seat=st.guide.seat, kind='guide'}; return out end
  if #st.queue>0 then return out end
  if st.pending then out[1] = {seat=st.pending.seat, kind=st.pending.kind}; return out end
  if not playing(st) then return out end
  local s = st.rules
  local cur = currentColour(st)
  out[#out+1] = {seat=cur, kind='turn'}
  for i,h in ipairs(s.heroes) do
    local colour = st.order[i]
    if colour~=cur and #h.perks>0 and st.passes[colour]~=st.round then out[#out+1] = {seat=colour, kind='perk'} end
  end
  local unknown = unknownOnView(st)
  if #unknown>0 then
    for _,colour in ipairs(st.order) do
      if controller(st, colour)=='person' then out[#out+1] = {seat=colour, kind='learn'}; break end
    end
  end
  return out
end

-- Every action gets its id, the seat whose yes it needs, and seat colours beside any Hero numbers it carries.
local function decorate(st, list)
  local rev = tostring(st.revision)
  for n,a in ipairs(list) do
    a.id = rev..':'..n
    if a.consentHero then a.needsConsentFrom = st.order[a.consentHero] end
    if type(a.hero)=='number' then a.heroSeat = st.order[a.hero] end
    if type(a.from)=='number' then a.fromSeat = st.order[a.from] end
    if type(a.to)=='number' then a.toSeat = st.order[a.to] end
    if type(a.fromHero)=='number' then a.fromSeat = st.order[a.fromHero] end
    if type(a.toHero)=='number' then a.toSeat = st.order[a.toHero] end
    if type(a.heroes)=='table' then local seats = J.array({}) for k,h in ipairs(a.heroes) do seats[k] = st.order[h] end a.heroSeats = seats end
  end
  return list
end
-- Every action open to a seat now, rules call included (A.legalActions strips that for the view).
local function legalFor(st, colour)
  local list = {}
  if st.phase~='playing' or st.status~='running' then return list end
  if st.guide then
    if st.guide.seat==colour then list = {{type='next', label='Next'}} end
    return decorate(st, list)
  end
  if #st.queue>0 then return list end
  local s = st.rules
  if st.pending then
    local p = st.pending
    if p.seat~=colour then return list end
    if p.kind=='consent' then
      list = {{type='consent', answer='yes', label='Yes'}, {type='consent', answer='no', label='No'}}
    elseif p.kind=='confirm' then
      list = {{type='consent', answer='yes', label='OK'}, {type='consent', answer='no', label='Choose again'}}
    elseif p.kind=='decision' then
      for k,o in ipairs(p.options) do list[k] = {type='answer', option=k, label=o.label} end
    end
    return decorate(st, list)
  end
  if not playing(st) then return list end
  local i = heroIndex(st, colour)
  if not i then return list end
  list = HA.legal(s, i)
  if i~=s.turn and #s.heroes[i].perks>0 then list[#list+1] = {type='pass', label='No Perk for now'} end
  return decorate(st, list)
end
function A.legalActions(st, colour)
  local out = J.array({})
  for n,a in ipairs(legalFor(st, colour)) do
    local view = {}
    for k,v in pairs(a) do if k~='rules' and k~='consentHero' then view[k] = v end end
    if a.items then local l = J.array({}) for k,id in ipairs(a.items) do l[k] = itemView(st.rules, id) end view.items = l end
    for _,key in ipairs({'path', 'with', 'heroes'}) do if type(a[key])=='table' then view[key] = list(a[key]) end end
    out[n] = view
  end
  return out
end

local function note(st)
  if st.tutorial then return 'Tutorial: read each step, try the practice moves, then press Next. Leave tutorial goes back to the seats.' end
  if st.guide and st.status~='paused' then return st.guide.text end
  if st.phase=='seating' then return 'Choose a person, Buddy or nobody for each seat, pick the Monsters, then Start.' end
  if st.phase=='finished' then return st.resultText or 'The game is over.' end
  if st.status=='paused' then return 'Buddy is paused. Resume when you are ready.' end
  if #st.queue>0 then return 'The Monsters are moving.' end
  if st.pending then return st.pending.prompt end
  local cur = currentColour(st)
  if not cur then return '' end
  if controller(st, cur)=='person' then return heroLabel(st, cur)..': your Hero Phase, '..st.rules.actions..' actions left. Move your pieces or use your buttons, then press Done.' end
  return heroLabel(st, cur)..' is taking its Hero Phase.'
end

-- What every player can see on the board and the mats, so a player can plan from the view: each space and whether
-- it is water, the lit and water paths, the bridges, every Villager's home, each Hero's actions and start, and each
-- Monster's task places and targets (only the Monsters in this game).
local function sortedKeys(t) local out = {} for k in pairs(t) do out[#out+1] = k end table.sort(out) return out end
local function mapView(st)
  local D = data()
  local spaces = {}
  for name,sp in pairs(D.board.spaces) do spaces[name] = sp.kind end
  local function pairList(paths) local out = J.array({}) for k,p in ipairs(paths) do out[k] = J.array({p[1], p[2]}) end return out end
  local bridges = J.array({})
  for _,name in ipairs(sortedKeys(spaces)) do if spaces[name]=='bridge' then bridges[#bridges+1] = name end end
  local homes = {} for name,safe in pairs(D.villagers) do homes[name] = safe end
  local heroes = {}
  for id,h in pairs(D.heroes) do if type(h)=='table' and h.actions then heroes[id] = {actions=h.actions, start=h.start, special=h.special or h.passive or J.null} end end
  local chosen = {}
  for _,m in ipairs(st.monsters or A.PRESETS[st.preset]) do chosen[m] = true end
  if chosen.frankenstein then chosen.bride = true end
  local M = D.monsters
  local tasks = {}
  if chosen.dracula then tasks.dracula = {start=M.dracula.start, advance='a coffin', coffins=list(M.dracula.coffins), smash='red 6', defeat='yellow 6 in his space, all coffins smashed'} end
  if chosen.mummy then tasks.mummy = {start=M.mummy.start, advance='Museum', spend='one yellow, its strength in scarab moves', defeat='red 9 in his space, every scarab up and home'} end
  if chosen.frankenstein then tasks.frankenstein = {start=M.frankenstein.start, advance='his space', spend='one yellow', target=M.frankenstein.target, rage='meeting the Bride before both targets: Terror up, back to the Graveyard and the Dungeon'} end
  if chosen.bride then tasks.bride = {start=M.bride.start, advance='her space', spend='one blue', target=M.bride.target} end
  if chosen.creature then tasks.creature = {start=M.creature.start, advance='Camp', spend='one Item, to the next cross of its colour', boatPath=list(D.boatPath), defeat='one red, one blue and one yellow in his space, boat on the Lair'} end
  if chosen.wolfman then tasks.wolfman = {start=M.wolfman.start, advance='Laboratory', spend='one blue on the spot of its strength', cureSpots=list(D.cureSpots), defeat='the Cure and red 6 in his space'} end
  if chosen.invisibleman then tasks.invisibleman = {start=M.invisibleman.start, advance='Precinct', spend='one Item from a place with an empty spot', evidence=list(D.evidence), defeat='red 9 in his space, all five spots filled'} end
  return {spaces=spaces, paths=pairList(D.board.paths), waterPaths=pairList(D.board.waterPaths), bridges=bridges, homes=homes, heroes=heroes, tasks=tasks}
end

-- The tutorial as the view shows it, with the current practice step's choices for the panel's buttons.
local function tutorialView(st)
  local t = st.tutorial
  if not t then return nil end
  local v = Tutorial.view(t)
  local choices = J.array({})
  for n,c in ipairs(HorrifiedTutorial.choices(t)) do choices[n] = {option=n, label=c.label} end
  return {game=v.game, id=t.id, stepId=v.id, step=v.step, total=v.total, title=v.title, text=v.text, hint=v.hint,
    needsPractice=v.needsPractice, practiceDone=v.practiceDone, feedback=v.feedback, note=v.note, status=v.status, choices=choices}
end
local function guideView(st)
  local g = st.guide
  if not g then return nil end
  return {id=g.id, kind=g.kind, seat=g.seat, text=g.text, note=g.note}
end

function A.public(st, T, P)
  local s = st.rules
  local announcements = J.array({})
  for k,a in ipairs(st.announcements) do announcements[k] = {seq=a.seq, text=a.text} end
  local turn = J.null
  if s and st.phase=='playing' then turn = {seat=currentColour(st), step=(s.phase=='monster' or #st.queue>0) and 'monster' or 'hero', actionsLeft=s.actions} end
  local chosen = J.array({}) for k,m in ipairs(st.monsters or A.PRESETS[st.preset]) do chosen[k] = m end
  return {game='horrified', set='universal', matchId=st.matchId, revision=st.revision, phase=st.phase, status=st.tutorial and 'tutorial' or st.status,
    tutorial=tutorialView(st), guided=st.guided and {confirm=st.guided.confirm==true} or nil, guide=guideView(st),
    busy=#st.queue>0, round=st.round, note=note(st), seats=seatList(st), turn=turn, waitingFor=A.waitingFor(st),
    monsters=chosen, map=mapView(st), state=stateView(st, T, P), announcements=announcements,
    winner=st.winner or J.null, result=st.result or J.null}
end

-- A seat view stays under the 48 KB a response may take. A Hero holding many Perks can have hundreds of ways to
-- play them; past the limit the agent offers fewer Perk choices: first those needing another player's yes, then
-- the last choices of whichever Perk has the most, until the view fits. trimmed says how many were left out (their
-- ids stay valid if a player already has them).
A.VIEW_LIMIT = 46000
local function fit(v)
  if #v.legalActions<120 then return v end
  local size = #J.encode(v)
  if size<=A.VIEW_LIMIT then return v end
  local actions = v.legalActions
  local bytes = {}
  for k,a in ipairs(actions) do bytes[a] = #J.encode(a)+1 end
  local dropped = 0
  local function drop(pick)
    for k=#actions,1,-1 do
      local a = actions[k]
      if pick(a) then size = size-bytes[a]; table.remove(actions, k); dropped = dropped+1; return true end
    end
    return false
  end
  while size>A.VIEW_LIMIT do
    if not drop(function(a) return a.type=='perk' and a.needsConsentFrom end) then
      local counts, most = {}, nil
      for _,a in ipairs(actions) do if a.type=='perk' then counts[a.perk] = (counts[a.perk] or 0)+1; if not most or counts[a.perk]>counts[most] then most = a.perk end end end
      if not most or not drop(function(a) return a.type=='perk' and a.perk==most end) then break end
    end
  end
  v.trimmed = dropped
  return v
end

function A.view(st, T, P, colour)
  local v = A.public(st, T, P)
  v.seat = colour
  v.you = {}
  v.legalActions = A.legalActions(st, colour)
  v.trimmed = 0
  v.decision = J.null
  if st.pending and st.pending.seat==colour then v.decision = {kind=st.pending.kind, prompt=st.pending.prompt, options=v.legalActions} end
  return fit(v)
end

-- The table's own controls --------------------------------------------------------------------------------------------
local function button(id, text, extra) return '<Button id="'..esc(id)..'" onClick="TTSBuddyClick" fontSize="15" preferredHeight="30"'..(extra or '')..'>'..esc(text)..'</Button>' end
local function panel(id, visibility, title, body, height)
  return '<Panel id="'..id..'" width="420" height="'..height..'" rectAlignment="LowerRight" offsetXY="-20 140" color="#1B1B24EE"'..(visibility and (' visibility="'..visibility..'"') or '')..'>'
    ..'<VerticalLayout padding="8" spacing="4" childForceExpandHeight="false"><Text fontSize="15" color="#FFFFFF" preferredHeight="44">'..esc(title)..'</Text>'..body..'</VerticalLayout></Panel>'
end
local function tutorialXml(st, T)
  local v = Tutorial.view(st.tutorial)
  local body, title = '', 'Tutorial complete'
  if v.status~='complete' then
    title = 'Tutorial '..v.step..' of '..v.total..': '..v.title
    body = '<Text fontSize="14" color="#FFFFFF" preferredHeight="120">'..esc(v.text)..'</Text>'
    if v.note then body = body..'<Text fontSize="14" fontStyle="Italic" color="#C9E4FF" preferredHeight="44">'..esc('Buddy: '..v.note)..'</Text>' end
    local prompt = v.feedback or ''
    if v.needsPractice and not v.practiceDone and prompt=='' then prompt = 'Try it: '..(v.hint or 'choose a move') end
    if prompt~='' then body = body..'<Text fontSize="14" color="#FFE08A" preferredHeight="56">'..esc(prompt)..'</Text>' end
    for n,c in ipairs(HorrifiedTutorial.choices(st.tutorial)) do body = body..button('tpick:'..n, c.label) end
    if not v.needsPractice or v.practiceDone then body = body..button('tnext', 'Next') end
  else
    body = '<Text fontSize="14" color="#FFFFFF" preferredHeight="60">'..esc('Press Leave tutorial, choose the seats and start a game. Ask for a guided game if you would like Buddy to talk you through it.')..'</Text>'
  end
  body = body..button('tleave', 'Leave tutorial')
  return panel('ttsbuddy-tutorial', T.host(), title, body, 560)
end
local function firstPerson(st)
  for _,c in ipairs(st.order) do if controller(st, c)=='person' then return c end end
end
function A.controlsXml(st, T)
  if st.tutorial then return tutorialXml(st, T) end
  if st.phase=='seating' then
    local body = ''
    for _,s in ipairs(st.seats) do body = body..button('seat:'..s.colour, s.colour..', '..HA.HERO_NAMES[s.hero]..': '..s.controller) end
    local m = {} for k,name in ipairs(A.PRESETS[st.preset]) do m[k] = HA.monsterName(name) end
    body = body..button('monsters', 'Monsters: '..names(m))..button('start', 'Start the game')..button('tutorial', 'Tutorial: learn to play')
    local host = T.host()
    return panel('ttsbuddy-seats', host, 'Horrified with Buddy: choose the seats', body, 470)
  end
  if st.phase~='playing' then return '' end
  local out = ''
  for _,colour in ipairs(st.order) do
    if controller(st, colour)=='person' then
      local viewer = st.takenOver[colour] and (T.host() or colour) or colour
      local body, title = '', note(st)
      local p = st.pending
      local g = st.guide
      if g and st.status~='paused' then
        title = g.seat==colour and 'Your turn is next' or (g.kind=='hero' and (g.seat..' is about to play') or 'The Monster Phase')
        body = '<Text fontSize="14" color="#FFFFFF" preferredHeight="90">'..esc(g.text)..'</Text>'
        if g.note then body = body..'<Text fontSize="14" fontStyle="Italic" color="#C9E4FF" preferredHeight="44">'..esc('Buddy: '..g.note)..'</Text>' end
        if g.seat==colour then body = body..button(colour..'|next', 'Next') end
      elseif p and p.seat==colour then
        title = p.prompt
        if p.kind=='consent' then body = button(colour..'|yes', 'Yes')..button(colour..'|no', 'No')
        elseif p.kind=='confirm' then body = button(colour..'|yes', 'OK')..button(colour..'|no', 'Choose again')..button(colour..'|confirmoff', 'Stop asking me to OK Buddy\'s moves')
        else for k,o in ipairs(p.options) do body = body..button(colour..'|opt:'..k, o.label) end end
      elseif #st.queue==0 and not p then
        -- The first person seat is asked for any Item number Buddy doesn't know, in a row of its own.
        local unknown = unknownOnView(st)
        local firstPerson = nil
        for _,c in ipairs(st.order) do if controller(st, c)=='person' then firstPerson = firstPerson or c end end
        if #unknown>0 and colour==firstPerson then
          local row = ''
          for n=1,6 do row = row..'<Button id="'..esc(colour..'|learn:'..n)..'" onClick="TTSBuddyClick" fontSize="15">'..n..'</Button>' end
          body = body..'<Text fontSize="14" color="#FFE08A" preferredHeight="34">'..esc('What number is on the '..unknown[1].name..' ('..unknown[1].colour..')? Buddy hasn\'t seen one before.')..'</Text>'
            ..'<HorizontalLayout spacing="3" preferredHeight="30">'..row..'</HorizontalLayout>'
        end
        local list = legalFor(st, colour)
        local page = st.pages[colour] or 1
        local pages = math.max(1, math.ceil(#list/A.PAGE))
        if page>pages then page = 1; st.pages[colour] = 1 end
        for n=(page-1)*A.PAGE+1, math.min(#list, page*A.PAGE) do body = body..button(colour..'|a:'..n, list[n].label) end
        if pages>1 then body = body..button(colour..'|more', 'More ('..page..' of '..pages..')') end
        if colour==currentColour(st) and playing(st) then body = body..button(colour..'|done', 'Done: I moved my pieces') end
      end
      out = out..panel('ttsbuddy-'..colour, viewer, title, body, 520)
    end
  end
  return out
end
local function refreshControls(st, T)
  local xml = A.controlsXml(st, T)
  if xml~=st.controls then
    if st.modXml==nil then st.modXml = T.uiXml() end
    st.controls = xml
    T.ui(xml)
  end
end

-- Monster Phase: run from a saved start, asking seats for their choices, then play it out on the table step by step.
local ASK = {block=true, target=true}
local function personLabel(s, p) if p.hero then return HA.heroName(s, p.hero) end return p.villager end
local function stepText(st, s, e)
  local k = e.kind
  if k=='draw' then
    local c = data().monsterCards[e.card] or {}
    local strike = {} for n,m in ipairs(c.strike or {}) do strike[n] = m=='frenzy' and 'the Frenzied Monster' or HA.monsterName(m) end
    return 'Monster card: '..(c.items or 0)..' Items, an event, then '..names(strike)..' strike'..(#strike==1 and 's' or '')..', moving '..(c.move or 0)..' with '..(c.dice or 0)..' dice.'
  elseif k=='item' then return 'The '..s.items[e.item].name..' comes out at '..HA.the(e.place)..'.'
  elseif k=='event' then
    local c = data().monsterCards[e.card] or {}
    if e.event=='villager' then return 'Event: '..c.villager..' turns up at '..HA.the(c.place)..'.' end
    if e.event=='creature-retreat' then return 'Event: the Creature dives back to '..HA.the(c.place)..'.' end
    local ev = data().events[e.event]; return 'Event: '..(ev and ev.text or e.event)
  elseif k=='event-ignored' then return 'That event is about a Monster not in this game, so nothing happens.'
  elseif k=='strike' then return capital(HA.monsterName(e.monster))..' strikes.'
  elseif k=='move' then return capital(HA.monsterName(e.monster))..' moves to '..HA.the(e.to)..'.'
  elseif k=='attack' then
    return capital(HA.monsterName(e.monster))..' attacks '..personLabel(s, e.target)..': '..e.hits..' hit'..(e.hits==1 and '' or 's')..', '..e.powers..' Power'..(e.powers==1 and '' or 's')..'.'
  elseif k=='blocked' then return capital(HA.heroName(s, e.hero))..' discards '..e.hits..' Item'..(e.hits==1 and '' or 's')..' to stay on the board.'
  elseif k=='hero-defeated' then return capital(HA.heroName(s, e.hero))..' is defeated and leaves the board. Terror rises to '..e.after.terror..'.'
  elseif k=='villager-defeated' then return e.villager..' is defeated. Terror rises to '..e.after.terror..'.'
  elseif k=='safe' then return e.villager..' reaches safety. The current player draws a Perk.'
  elseif k=='rage' then return 'Frankenstein and the Bride meet too soon and rage: Terror rises to '..e.after.terror..'. He goes back to the Graveyard, she to the Dungeon.'
  elseif k=='defeated' then return capital(HA.monsterName(e.monster))..' is defeated!'
  elseif k=='cure' then return 'The cure is ready: '..HA.heroName(s, e.hero)..' takes it.'
  elseif k=='hero-returns' then return capital(HA.heroName(s, e.hero))..' comes back at the Hospital.'
  elseif k=='skipped' then return 'No Monster Phase this time.'
  end
  return nil
end
local function finishIfOver(st, T)
  local s = st.rules
  if s.phase=='won' or s.phase=='lost' then
    st.phase = 'finished'
    st.result = s.phase
    st.winner = s.phase=='won' and 'heroes' or 'monsters'
    local why = ({terror='Terror reached the skull.', time='The Monster deck ran out.'})[s.reason] or ''
    st.resultText = s.phase=='won' and 'Every Monster is defeated: the village is saved!' or ('The Monsters win. '..why)
    queue(st, {kind='say', text=st.resultText, loud=true, pause=A.PAUSE.say})
    return true
  end
  return false
end
-- A one-line look ahead at a Monster Phase step, for a guided game.
local function preview(s, e)
  if e.kind=='draw' then return 'Next: the Monster card for this turn is drawn, and its Items come out.' end
  if e.kind=='event' then return 'Next: the card\'s event happens.' end
  if e.kind=='strike' then return 'Next: '..HA.monsterName(e.monster)..' strikes: it moves towards the nearest person, then attacks anyone in its space.' end
  if e.kind=='attack' then return 'Next: '..HA.monsterName(e.monster)..' attacks '..personLabel(s, e.target)..', rolling the dice.' end
end
local function queueLog(st, s, log, seat)
  for _,e in ipairs(log or {}) do
    local text = stepText(st, s, e)
    local step = {kind='step', text=text, snap=e.after, pause=A.PAUSE.say}
    if st.guided then step.preview = preview(s, e); step.seat = seat end
    if e.kind=='draw' then step.card = e.card; step.pause = A.PAUSE.card end
    if e.kind=='attack' then step.faces = e.faces; step.pause = A.PAUSE.attack end
    if e.kind=='move' then step.pause = A.PAUSE.move end
    if text then queue(st, step) end
  end
end
local function turnText(st)
  local cur = currentColour(st)
  if not cur then return '' end
  local s = st.rules
  local who = controller(st, cur)=='buddy' and 'Buddy plays it' or 'move your pieces or use your buttons, then press Done'
  return 'Now it is '..heroLabel(st, cur)..'\'s turn: '..s.actions..' actions; '..who..'.'
end

local function runMonsterPhase(st, T, P)
  local mp = st.mp
  local trial = copyState(mp.base)
  local asked, rolled = 0, 0
  local need = nil
  local ok, err = pcall(H.monsterPhase, trial, {
    roll=function(n)
      rolled = rolled+1
      if not mp.rolls[rolled] then
        local faces = {}
        for k=1,n do local r = math.random(6); faces[k] = r<=3 and 'hit' or (r<=5 and 'blank' or 'power') end
        mp.rolls[rolled] = faces
      end
      return mp.rolls[rolled]
    end,
    choose=function(kind, options, detail)
      asked = asked+1
      local a = mp.answers[asked]
      if a then return options[a] end
      local who = nil
      if kind=='block' then who = st.order[detail.hero] elseif ASK[kind] and #options>1 then who = st.order[mp.base.turn] end
      if who then need = {kind=kind, options=options, detail=detail, index=asked, seat=who}; error('need a choice', 0) end
      mp.answers[asked] = 1
      return options[1]
    end})
  if not ok then
    if not need then error(err, 0) end
    local s = mp.base
    local opts = {}
    local prompt = nil
    if need.kind=='block' then
      local hero = HA.heroName(s, need.detail.hero)
      prompt = capital(hero)..' is hit '..need.detail.hits..' time'..(need.detail.hits==1 and '' or 's')..'. Discard Items to stay on the board?'
      opts = {{label='Discard '..need.detail.hits..' of my weakest Items'}, {label='Be defeated and keep my Items'}}
    else
      prompt = 'Who does '..HA.monsterName(need.detail.monster)..' attack?'
      for k,p in ipairs(need.options) do opts[k] = {label=capital(personLabel(s, p))} end
    end
    st.pending = {kind='decision', seat=need.seat, prompt=prompt, options=opts, index=need.index}
    bump(st)
    say(st, T, need.seat..': '..prompt)
    return
  end
  st.rules = trial
  st.mp = nil
  st.round = st.round+1
  queueLog(st, trial, trial.lastLog, st.order[mp.base.turn])
  local over = finishIfOver(st, T)
  if not over then queue(st, {kind='say', text=turnText(st), pause=A.PAUSE.say}) end
  queue(st, {kind='sync', pause=0})
  if st.guided and not over then queue(st, {kind='guide-hero', pause=0}) end
  bump(st)
end
local function beginMonsterPhase(st, T, P)
  st.mp = {base=copyState(st.rules), answers={}, rolls={}}
  runMonsterPhase(st, T, P)
end

-- Guided game ---------------------------------------------------------------------------------------------------------
local function setGuide(st, T, kind, colour, text)
  st.guideSeq = (st.guideSeq or 0)+1
  st.guide = {id='guide-'..st.guideSeq, kind=kind, seat=colour, text=text}
  bump(st)
end
-- What the current Hero can do now, in a sentence or three.
local function heroSummary(st, colour)
  local s = st.rules
  local i = heroIndex(st, colour)
  local h = s.heroes[i]
  local moves, here, seen = {}, {}, {}
  for _,a in ipairs(HA.legal(s, i, {noPerks=true})) do
    if a.type=='move' and not a.with and not seen['m'..a.to] then seen['m'..a.to] = true; moves[#moves+1] = a.to
    elseif a.type=='pickup' and not seen.pickup then seen.pickup = true; here[#here+1] = 'pick up '..HA.itemList(s, a.items)
    elseif a.type=='guide' and not seen['g'..a.villager] then seen['g'..a.villager] = true; here[#here+1] = 'guide '..a.villager
    elseif a.type=='advance' and not seen['a'..a.monster] then seen['a'..a.monster] = true; here[#here+1] = 'work on '..HA.monsterName(a.monster)..'\'s task'
    elseif a.type=='defeat' and not seen['d'..a.monster] then seen['d'..a.monster] = true; here[#here+1] = 'defeat '..HA.monsterName(a.monster) end
  end
  local text = capital(HA.heroName(s, i))..' is at '..HA.the(h.space)..' with '..s.actions..' actions. Next door: '..names(moves)..'.'
  if #here>0 then text = text..' Here you can '..names(here)..'.' end
  text = text..' Holding '..#h.items..' Item'..(#h.items==1 and '' or 's')..' and '..#h.perks..' Perk'..(#h.perks==1 and '' or 's')..'.'
  if #text>400 then text = string.sub(text, 1, 397)..'...' end
  return text
end
local function heroGuide(st, T)
  local cur = currentColour(st)
  if not cur then return end
  local text = heroSummary(st, cur)
  setGuide(st, T, 'hero', cur, text)
  say(st, T, 'Before '..heroLabel(st, cur)..' plays: '..text)
end
local function nextGuide(st, T, colour)
  local g = st.guide
  if not g then return false, 'Nothing is waiting for Next.' end
  if g.seat~=colour then return false, 'Next is for '..g.seat..' now.' end
  if g.kind=='monster' and st.queue[1] then st.queue[1].previewed = true end
  st.guide = nil
  st.nextStepAt = T.now()
  bump(st)
  return true
end

-- Doing an action -------------------------------------------------------------------------------------------------------
local function afterAction(st, T, P, colour, action, log)
  local s = st.rules
  say(st, T, heroLabel(st, colour)..': '..action.label..'.')
  for _,e in ipairs(log or {}) do local text = stepText(st, s, e); if text then say(st, T, text) end end
  bump(st)
  if finishIfOver(st, T) then queue(st, {kind='sync', pause=0}); return end
  HT.sync(st, T, P, data(), s)
  if action.type=='end' then beginMonsterPhase(st, T, P) end
end
local function apply(st, T, P, colour, action)
  local s = st.rules
  s.lastLog = {}
  local i = heroIndex(st, colour)
  local ok, why = HA.apply(s, i, action)
  if not ok then return false, why end
  afterAction(st, T, P, colour, action, s.lastLog)
  return true
end
-- Starts an action: asks the other seats first if it moves or takes from their Heroes.
local function begin(st, T, P, colour, action, confirmed)
  if action.type=='pass' then st.passes[colour] = st.round; bump(st); return 'applied' end
  if not confirmed and st.guided and st.guided.confirm and controller(st, colour)=='buddy' then
    local who = firstPerson(st)
    if who then
      st.pending = {kind='confirm', seat=who, actor=colour, action=action,
        prompt=who..', '..heroLabel(st, colour)..' would like to: '..action.label..'. OK?'}
      bump(st)
      say(st, T, st.pending.prompt)
      return 'waiting', 'Waiting for '..who..' to OK it.'
    end
  end
  local others = {}
  if action.rules.perk then
    others = H.checkPerk(st.rules, heroIndex(st, colour), action.rules.perk, action.rules.args) or {}
  elseif action.consentHero then others = {action.consentHero} end
  if #others>0 then
    local from = st.order[others[1]]
    local rest = {} for k=2,#others do rest[#rest+1] = st.order[others[k]] end
    st.pending = {kind='consent', seat=from, actor=colour, action=action, rest=rest,
      prompt=from..', '..heroLabel(st, colour)..' asks: '..action.label..'. Do you agree?'}
    bump(st)
    say(st, T, st.pending.prompt)
    return 'waiting', 'Waiting for '..from..' to agree.'
  end
  local ok, why = apply(st, T, P, colour, action)
  if not ok then return 'rejected', why end
  return 'applied'
end
local function answer(st, T, P, colour, a)
  local p = st.pending
  if p.kind=='confirm' then
    st.pending = nil
    if a.answer=='yes' then
      say(st, T, colour..' says OK.')
      local result, why = begin(st, T, P, p.actor, p.action, true)
      if result=='rejected' then bump(st); say(st, T, 'That can no longer be done: '..tostring(why)) end
      return true
    end
    bump(st)
    say(st, T, colour..' says not that one, so '..heroLabel(st, p.actor)..' chooses again.')
    return true
  end
  if p.kind=='consent' then
    if a.answer=='yes' then
      if #p.rest>0 then
        p.seat = table.remove(p.rest, 1); p.prompt = p.seat..', '..heroLabel(st, p.actor)..' asks: '..p.action.label..'. Do you agree?'
        bump(st); say(st, T, colour..' agrees. '..p.prompt)
        return true
      end
      st.pending = nil
      say(st, T, colour..' agrees.')
      local ok, why = apply(st, T, P, p.actor, p.action)
      if not ok then bump(st); say(st, T, 'That can no longer be done: '..tostring(why)) end
      return true
    end
    st.pending = nil
    bump(st)
    say(st, T, colour..' says no, so '..heroLabel(st, p.actor)..' chooses again.')
    return true
  end
  if p.kind=='decision' then
    local k = a.option
    if not p.options[k] then return false, 'No such choice.' end
    st.mp.answers[p.index] = k
    say(st, T, colour..': '..p.options[k].label..'.')
    st.pending = nil
    bump(st)
    runMonsterPhase(st, T, P)
    return true
  end
  return false, 'Nothing to answer.'
end

-- A person's Done: work out their actions from where their pieces stand, then end their Hero Phase.
local function inferTurn(st, T, P, colour)
  local s = st.rules
  local i = heroIndex(st, colour)
  local seen = HT.read(st, T, P, data(), s, i)
  local hero = s.heroes[i]
  local trial = copyState(s)
  local done = {}
  local function try(a, label)
    local ok, why = H.act(trial, a)
    if not ok then return false, label..': '..tostring(why) end
    done[#done+1] = label
    return true
  end
  if seen.hero==nil then return false, 'I can\'t tell which space your Hero is in.' end
  local path = HA.route(trial, hero.space, seen.hero, false)
  if not path then return false, 'Your Hero can\'t walk to '..HA.the(seen.hero)..' from '..HA.the(hero.space)..'.' end
  local start = hero.space
  local carried, guided = {}, {}
  for name,now in pairs(seen.villagers) do
    local was = s.villagers[name]
    if now and now~=was then
      if was==start and now==seen.hero and #path>0 then carried[#carried+1] = name else guided[name] = now end
    end
  end
  table.sort(carried)
  local function stepAt(space)
    for _,p in ipairs(seen.picked) do
      if p.space==space then
        local ok, why = try({type='pickup', items={p.id}}, 'Pick up the '..s.items[p.id].name)
        if not ok then return false, why end
      end
    end
    for name,to in pairs(guided) do
      local from = trial.villagers[name]
      if from and to~=from and (from==space or to==space) then
        local ok, why = try({type='guide', villager=name, to=to}, 'Guide '..name..' to '..HA.the(to))
        if not ok then return false, why end
        guided[name] = nil
      end
    end
    return true
  end
  local ok, why = stepAt(start)
  if not ok then return false, why end
  for _,step in ipairs(path) do
    ok, why = try({type='move', to=step, with=carried}, 'Move to '..HA.the(step)..(#carried>0 and (' with '..names(carried)) or ''))
    if not ok then return false, why end
    ok, why = stepAt(step)
    if not ok then return false, why end
  end
  for name in pairs(guided) do return false, 'I can\'t see how '..name..' got there.' end
  return true, trial, done
end
local function done(st, T, P, colour)
  if not playing(st) or currentColour(st)~=colour then return false, 'It is not '..colour..'\'s Hero Phase.' end
  if controller(st, colour)~='person' then return false, colour..' is played by Buddy.' end
  local ok, trial, steps = inferTurn(st, T, P, colour)
  if not ok then
    HT.sync(st, T, P, data(), st.rules)
    bump(st)
    say(st, T, 'Buddy couldn\'t follow that: '..trial..' The pieces are back where they were; try again, or use the buttons.', true)
    return false, trial
  end
  local log = trial.lastLog
  st.rules = trial
  for _,label in ipairs(steps) do say(st, T, heroLabel(st, colour)..': '..label..'.') end
  apply(st, T, P, colour, {type='end', label='Ends the Hero Phase', rules={type='end'}})
  return true
end

-- Starting the game --------------------------------------------------------------------------------------------------
function A.start(st, T, P, req)
  if st.phase~='seating' then return false, 'The game has already started.' end
  if st.tutorial then return false, 'Leave the tutorial first.' end
  local problems = HT.check(P, T)
  if #problems>0 then return false, problems[1] end
  local order, heroes = {}, {}
  for _,colour in ipairs(P.seatOrder.colours) do
    local s = seat(st, colour)
    if s.controller~='empty' then order[#order+1] = colour; heroes[#heroes+1] = s.hero end
  end
  if #order<1 or #order>5 then return false, 'Choose one to five seats (person or Buddy); '..#order..' are chosen.' end
  if #order==1 and heroes[1]=='courier' then return false, 'The Courier can\'t be played alone; choose another seat.' end
  local monsters = (req and type(req.monsters)=='table' and #req.monsters>0) and req.monsters or A.PRESETS[st.preset]
  for _,m in ipairs(monsters) do if not data().monsters[m] or m=='bride' then return false, 'Unknown Monster: '..tostring(m) end end
  -- Item numbers learned in earlier games (game memory, sent by Node): {name = {strength, colour, how}}. Used for
  -- Items the rulebook doesn't number, so nobody is asked again. Entries that don't fit a token are left out and
  -- named in the reply.
  local remembered, notUsed = {}, {}
  if req and req.learned~=nil then
    if type(req.learned)~='table' then return false, 'learned should map Item names to {strength, colour, how}.' end
    local colours = {}
    for _,t in ipairs(P.itemTokens) do colours[t.name] = t.colour end
    for name,l in pairs(req.learned) do
      local strength = type(l)=='table' and tonumber(l.strength)
      if not colours[name] then notUsed[#notUsed+1] = tostring(name)..' (no such Item)'
      elseif data().items[name] and data().items[name].strength then -- the rulebook's number stands
      elseif not strength or strength<1 or strength>9 or strength%1~=0 then notUsed[#notUsed+1] = name..' (not a number from 1 to 9)'
      elseif l.colour~=nil and l.colour~=colours[name] then notUsed[#notUsed+1] = name..' (the token is '..colours[name]..', not '..tostring(l.colour)..')'
      else remembered[name] = {strength=strength, colour=colours[name], how=type(l.how)=='string' and l.how or 'remembered from an earlier game'} end
    end
    table.sort(notUsed)
  end
  if req and type(req.seed)=='number' then math.randomseed(req.seed) end
  -- The cards: which physical card is which, so the agent can deal the card the rules draw.
  local monsterIds, perkIds = {}, {}
  for _,c in ipairs(T.deckCards(T.get(P.decks.monster.guid))) do st.cardGuid[c.cardId] = c.guid; monsterIds[#monsterIds+1] = c.cardId end
  for _,c in ipairs(T.deckCards(T.get(P.decks.perk.guid))) do st.cardGuid[c.cardId] = c.guid; perkIds[#perkIds+1] = c.cardId end
  table.sort(monsterIds); table.sort(perkIds)
  -- Where pieces stood before the game, for pieces that leave the board.
  for _,v in ipairs(P.villagers) do local obj = T.get(v.guid); if obj then st.home[v.guid] = T.position(obj) end end
  local items = {}
  for k,t in ipairs(P.itemTokens) do
    local r = remembered[t.name]
    items[k] = {name=t.name, colour=t.colour, strength=knownStrength(st, t.name) or (r and r.strength), place=t.place}
  end
  local ok, s = pcall(H.new, {heroes=heroes, monsters=monsters, items=items, monsterDeck=monsterIds, perkDeck=perkIds})
  if not ok then return false, 'The rules could not set up: '..tostring(s) end
  st.rules, st.order, st.monsters = s, order, monsters
  for name,r in pairs(remembered) do st.learned[name] = r end
  st.matchId = 'horrified-'..tostring(math.floor(T.now()*1000))..'-'..tostring(math.random(100000, 999999))
  st.phase, st.round = 'playing', 1
  bump(st)
  local who = {} for k,colour in ipairs(order) do who[k] = heroLabel(st, colour) end
  local m = {} for k,name in ipairs(monsters) do m[k] = HA.monsterName(name) end
  say(st, T, 'Horrified begins: '..names(who)..' against '..names(m)..'. Terror starts at '..s.terror..'.', true)
  HT.sync(st, T, P, data(), s)
  say(st, T, turnText(st))
  if req and req.guided then
    st.guided = {confirm=req.confirm~=false}
    say(st, T, 'A guided game: Buddy sums up each turn and each Monster step before it happens'..(st.guided.confirm and ', and shows you its own moves before making them.' or '.'))
    heroGuide(st, T)
  end
  if #notUsed>0 then return true, 'Started; these remembered Item numbers were not used: '..table.concat(notUsed, ', ')..'.' end
  return true
end

-- Requests ------------------------------------------------------------------------------------------------------------
local function outcome(st, result, reason) return {result=result, reason=reason or '', revision=st.revision} end

function A.hello(st, T, P)
  local problems, found, total = HT.check(P, T)
  local list = J.array({}) for k,p in ipairs(problems) do list[k] = p end
  return {agent=A.VERSION, game=found*2>=total and 'horrified' or 'unknown', protocols=J.array({2}), table={matched=#problems==0, problems=list}}
end

-- Buddy's one-line explanation, for the tutorial step or the guided game's pause on screen. A note is not game
-- state, so it leaves the revision alone: a Buddy's move chosen from the same view still counts.
function A.teach(st, T, P, req)
  local res = {result='rejected', reason='Nothing to explain right now.'}
  if type(req.text)~='string' or type(req.stepId)~='string' then res.reason = 'teach needs a stepId and a text.'; return res end
  if st.tutorial then
    if Tutorial.setNote(st.tutorial, req.stepId, req.text) then res.result, res.reason = 'applied', '' else res.reason = 'That is not the step on screen.' end
  elseif st.guide then
    if st.guide.id~=req.stepId then res.reason = 'That is not the pause on screen.'; return res end
    local text = string.match(string.gsub(string.gsub(req.text, '%c', ' '), '%s+', ' '), '^%s*(.-)%s*$')
    if text=='' then res.reason = 'An empty note.'; return res end
    st.guide.note = string.sub(text, 1, 280)
    res.result, res.reason = 'applied', ''
  end
  refreshControls(st, T)
  return res
end

function A.seats(st, T, P, req)
  local res = {seats=seatList(st)}
  if type(req.assign)=='table' then
    if st.phase~='seating' then res.result, res.reason = 'rejected', 'Seats are fixed once the game has started; use takeover and release.'; return res end
    for colour,c in pairs(req.assign) do
      if not seat(st, colour) then res.result, res.reason = 'rejected', colour..' is not a Horrified seat.'; return res end
      if not A.CONTROLLERS[c] then res.result, res.reason = 'rejected', 'A seat is person, buddy or empty, not '..tostring(c)..'.'; return res end
    end
    for colour,c in pairs(req.assign) do seat(st, colour).controller = c end
    bump(st)
    res.seats = seatList(st)
    res.result = 'applied'
    refreshControls(st, T)
  end
  return res
end

function A.act(st, T, P, req)
  A.tick(st, T, P)
  local colour = req.seat
  if not seat(st, colour) then return outcome(st, 'rejected', 'There is no seat called '..tostring(colour)..'.') end
  if controller(st, colour)~='buddy' then return outcome(st, 'rejected', colour..' is not a Buddy seat.') end
  if st.phase~='playing' then return outcome(st, 'rejected', 'The game is not running.') end
  if st.status~='running' then return outcome(st, 'rejected', 'Buddy is paused.') end
  if #st.queue>0 and not st.guide then return outcome(st, 'rejected', 'The Monsters are still moving.') end
  if req.matchId~=st.matchId then return outcome(st, 'rejected', 'That is not the current game.') end
  if req.revision~=st.revision then return outcome(st, 'rejected', 'The table has changed since that view.') end
  local action = nil
  for _,a in ipairs(legalFor(st, colour)) do if a.id==req.actionId then action = a end end
  if not action then return outcome(st, 'rejected', 'That is not one of '..colour..'\'s moves now.') end
  local result, reason = nil, nil
  if action.type=='next' then
    local ok, why = nextGuide(st, T, colour)
    result, reason = ok and 'applied' or 'rejected', why
  elseif action.type=='consent' or action.type=='answer' then
    local ok, why = answer(st, T, P, colour, action)
    result, reason = ok and 'applied' or 'rejected', why
  else
    result, reason = begin(st, T, P, colour, action)
  end
  A.tick(st, T, P)
  return outcome(st, result, reason)
end

function A.control(st, T, P, req)
  A.tick(st, T, P)
  local command, colour = req.command, req.seat
  local ok, reason = false, nil
  if command=='pause' then
    if st.status=='paused' then reason = 'Buddy is already paused.' else st.status = 'paused'; bump(st); say(st, T, 'Buddy is paused.'); ok = true end
  elseif command=='resume' then
    if st.status~='paused' then reason = 'Buddy is not paused.' else st.status = 'running'; st.nextStepAt = T.now(); bump(st); say(st, T, 'Buddy carries on.'); ok = true end
  elseif command=='start' then ok, reason = A.start(st, T, P, req)
  elseif command=='takeover' or command=='release' then
    local s = seat(st, colour)
    if not s then reason = 'Which seat?'
    elseif s.controller~='buddy' then reason = colour..' is not a Buddy seat.'
    elseif command=='takeover' then st.takenOver[colour] = true; bump(st); say(st, T, 'You are playing '..colour..' now; Buddy steps back.'); ok = true
    else st.takenOver[colour] = nil; bump(st); say(st, T, 'Buddy plays '..colour..' again.'); ok = true end
  elseif command=='learn' then ok, reason = learn(st, T, req.item, tonumber(req.strength), req.how or 'told through the Buddy window')
  elseif command=='tutorial' then
    if st.phase~='seating' then reason = 'The tutorial is for before a game.'
    elseif st.tutorial then reason = 'The tutorial is already open.'
    else st.tutorial = Tutorial.start('horrified', 'tutorial-'..tostring(math.floor(T.now()*1000))..'-'..tostring(math.random(100000, 999999))); bump(st); ok = true end
  elseif command=='leave' then
    if not st.tutorial then reason = 'No tutorial is open.' else st.tutorial = nil; bump(st); ok = true end
  elseif command=='practice' then
    if not st.tutorial then reason = 'No tutorial is open.'
    elseif HorrifiedTutorial.attempt(st.tutorial, req.option) then bump(st); ok = true
    else reason = 'That is not one of the practice moves now.' end
  elseif command=='next' and st.tutorial then
    if Tutorial.next(st.tutorial) then bump(st); ok = true
    elseif Tutorial.view(st.tutorial).status=='complete' then reason = 'The tutorial is complete; press Leave tutorial.'
    else reason = 'Try the practice move first.' end
  elseif command=='confirm' then
    if not st.guided then reason = 'This is not a guided game.'
    else st.guided.confirm = req.on==true; bump(st); say(st, T, st.guided.confirm and 'Buddy will show its moves and wait for your OK.' or 'Buddy will make its moves without asking.'); ok = true end
  elseif st.status=='paused' then reason = 'Buddy is paused. Resume first.'
  elseif command=='next' then
    if controller(st, colour)~='person' then reason = tostring(colour)..' is played by Buddy; it moves on itself.'
    else ok, reason = nextGuide(st, T, colour) end
  elseif #st.queue>0 then reason = 'The Monsters are still moving.'
  elseif st.guide then reason = 'Press Next first.'
  elseif command=='done' then ok, reason = done(st, T, P, colour)
  elseif command=='yes' or command=='no' or command=='answer' then
    local p = st.pending
    if not p or p.seat~=colour then reason = 'Nothing is waiting for '..tostring(colour)..'.'
    elseif controller(st, colour)~='person' then reason = colour..' is played by Buddy; it answers for itself.'
    elseif command=='answer' then ok, reason = answer(st, T, P, colour, {option=tonumber(req.option)})
    elseif p.kind~='consent' and p.kind~='confirm' then reason = 'That question needs one of its choices, not yes or no.'
    else ok, reason = answer(st, T, P, colour, {answer=command}) end
  else reason = 'Unknown command: '..tostring(command) end
  A.tick(st, T, P)
  return outcome(st, ok and 'applied' or 'rejected', reason)
end

-- A click on the table. Seat buttons belong to the host before the game; after it, each panel to its seat.
function A.click(st, T, P, clicker, id)
  id = tostring(id or '')
  if st.phase=='seating' then
    local host = T.host()
    if host and clicker~=host then say(st, T, 'Only the host chooses the seats.'); return end
    local colour = string.match(id, '^seat:(%a+)$')
    local res = nil
    if id=='tutorial' then res = A.control(st, T, P, {command='tutorial'})
    elseif id=='tnext' then res = A.control(st, T, P, {command='next'})
    elseif id=='tleave' then res = A.control(st, T, P, {command='leave'})
    elseif string.match(id, '^tpick:%d+$') then res = A.control(st, T, P, {command='practice', option=tonumber(string.match(id, '%d+'))})
    elseif st.tutorial then
    elseif colour and seat(st, colour) then local s = seat(st, colour); s.controller = A.CYCLE[s.controller]; bump(st)
    elseif id=='monsters' then st.preset = st.preset % #A.PRESETS + 1; bump(st)
    elseif id=='start' then local ok, why = A.start(st, T, P, {}); if not ok then say(st, T, why, true) end end
    if res and res.result=='rejected' and res.reason~='' then say(st, T, res.reason) end
    refreshControls(st, T)
    return
  end
  local colour, command = string.match(id, '^(%a+)|(.+)$')
  if not colour then return end
  local allowed = st.takenOver[colour] and (T.host() or colour) or colour
  if clicker~=allowed then say(st, T, 'That panel is for '..colour..'.'); return end
  local res = nil
  if command=='more' then st.pages[colour] = (st.pages[colour] or 1)+1
  elseif command=='done' or command=='yes' or command=='no' or command=='next' then res = A.control(st, T, P, {command=command, seat=colour})
  elseif command=='confirmoff' then res = A.control(st, T, P, {command='confirm', on=false})
  elseif string.match(command, '^opt:%d+$') then res = A.control(st, T, P, {command='answer', seat=colour, option=tonumber(string.match(command, '%d+'))})
  elseif string.match(command, '^learn:%d+$') then
    local u = unknownOnView(st)[1]
    if u then learn(st, T, u.name, tonumber(string.match(command, '%d+')), 'told by '..colour..' at the table') end
  elseif string.match(command, '^a:%d+$') then
    local list = legalFor(st, colour)
    local action = list[tonumber(string.match(command, '%d+'))]
    if action then local result, why = begin(st, T, P, colour, action); if result=='rejected' then say(st, T, tostring(why)) end end
  end
  if res and res.result=='rejected' and res.reason~='' then say(st, T, res.reason) end
  A.tick(st, T, P)
end

-- Plays out queued Monster Phase steps, one at a time with pauses, and keeps the table's controls current.
function A.tick(st, T, P)
  if st.status~='paused' then
    local now = T.now()
    while #st.queue>0 and now>=st.nextStepAt and not st.guide do
      local first = st.queue[1]
      if st.guided and first.preview and not first.previewed then
        setGuide(st, T, 'monster', first.seat, first.preview)
        break
      end
      local step = table.remove(st.queue, 1)
      if step.kind=='guide-hero' then heroGuide(st, T) end
      if step.text then say(st, T, step.text, step.loud) end
      if step.faces then HT.showDice(T, P, step.faces) end
      if step.card then
        local spot = {x=P.spots.monsterDiscard.x, y=HT.Y+0.1*#st.rules.monsterDiscard, z=P.spots.monsterDiscard.z}
        local card = HT.fetchCard(T, st.cardGuid[step.card], spot)
        if card then T.place(card, spot, 180, false, false) end
      end
      if step.snap then HT.sync(st, T, P, data(), st.rules, step.snap) end
      if step.kind=='sync' then HT.sync(st, T, P, data(), st.rules); bump(st) end
      st.nextStepAt = now+(step.pause or 0)
    end
    if #st.queue>0 and not st.guide then T.later(function() if TTSBuddy and TTSBuddy.tick then TTSBuddy.tick() end end, math.max(0.05, st.nextStepAt-now)) end
  end
  refreshControls(st, T)
end
