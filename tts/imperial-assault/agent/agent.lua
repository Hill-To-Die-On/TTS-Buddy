-- The Imperial Assault table agent (protocol version 2, docs/multi-seat.md). Black is the Imperial seat, always a
-- Buddy: the Empire and the games master. Blue, Red, Green and Purple are the Rebel seats, each a person, a Buddy or
-- empty, each with one hero. The play (tts/imperial-assault/agent/play.lua) decides; the table shows it
-- (tts/imperial-assault/agent/table.lua).
--
-- What the Rebels must not see: the reserved groups, the mission's events until they fire, and the Imperial
-- player's choices while it makes them. Only Black's seat view carries those, and only Black's player reads it.
-- Everything said in chat and shown on the board is public, so the Imperial seat has no panel on the table, and Black
-- can't be taken over by a person.
--
-- People play from one shared board of buttons beside the map (the Rebels are one team and share everything), and
-- by moving their hero's pawn: a pawn put down on another square is read as that move. Done ends the activation.
-- Buttons sit on a board Buddy spawned, not in the mod's global XML, so the mod's own trackers and controls are
-- never rewritten.
IAAgent = {}
local A = IAAgent
local TX, P, IT, J = IATactics, IAPlay, IATable, Workshop.json
A.VERSION = 'imperial-assault-agent/1'
A.ANNOUNCEMENTS = 40
A.PAGE = 8
A.BUTTONS = 14 -- click handlers TTSBuddyIA1 to TTSBuddyIA14 (main.lua)
A.IMPERIAL = 'Black'
A.REBELS = {'Blue', 'Red', 'Green', 'Purple'}
A.CYCLE = {empty='person', person='buddy', buddy='empty'}
A.BOARD = {x=-1.5, z=20, y=1.2}

local function bump(st) st.revision = st.revision+1 end
local function arr(t) local out = J.array({}) for i,v in ipairs(t or {}) do out[i] = v end return out end
local function capital(text) return (string.gsub(tostring(text), '^%l', string.upper)) end

function A.heroes()
  local out = {}
  for id,u in pairs(TX.UNITS) do if u.hero then out[#out+1] = id end end
  table.sort(out)
  return out
end

function A.newState()
  local seats = {{colour=A.IMPERIAL, controller='buddy', side='imperial'}}
  local defaults = {Blue='fenn', Red='gaarkhan', Green='diala'}
  for _,c in ipairs(A.REBELS) do seats[#seats+1] = {colour=c, controller='empty', side='rebel', hero=defaults[c]} end
  return {revision=1, phase='seating', status='running', matchId='', seq=0, announcements={}, receipts={byId={}, order={}},
    seats=seats, mission='aftermath', pieces={}, labels={}, page=1, buttons={}, told={}}
end

-- Seats ------------------------------------------------------------------------------------------------------------
local function seat(st, colour) for _,s in ipairs(st.seats) do if s.colour==colour then return s end end end
local function controller(st, colour) local s = seat(st, colour); return s and s.controller end
local function heroName(id) return id and TX.UNITS[id] and TX.UNITS[id].name or nil end
local function seatLabel(st, colour)
  local s = seat(st, colour)
  if not s then return tostring(colour) end
  if s.side=='imperial' then return colour..' (Buddy, the Empire)' end
  return colour..' ('..(s.controller=='buddy' and 'Buddy' or 'person')..(s.hero and (', '..heroName(s.hero)) or '')..')'
end
A.seatLabel = seatLabel
local function seatList(st)
  local out = J.array({})
  for _,s in ipairs(st.seats) do
    out[#out+1] = {colour=s.colour, controller=s.controller, hero=s.hero or J.null, team=s.side=='imperial' and 'empire' or 'rebels', side=s.side}
  end
  return out
end
local function seated()
  local out = {}
  if Player and Player.getPlayers then
    local ok, list = pcall(Player.getPlayers)
    if ok and type(list)=='table' then for _,p in ipairs(list) do if p.color then out[p.color] = true end end end
  end
  return out
end
-- Who may press a Rebel seat's buttons: whoever sits at that colour, or the host for a seat nobody sits at (one person
-- can play two heroes).
local function mayPress(st, T, clicker, colour)
  if clicker==colour then return true end
  return not seated()[colour] and clicker==T.host()
end

-- Announcements ----------------------------------------------------------------------------------------------------
local function say(st, T, text, loud)
  st.seq = st.seq+1
  st.announcements[#st.announcements+1] = {seq=st.seq, text=text}
  while #st.announcements>A.ANNOUNCEMENTS do table.remove(st.announcements, 1) end
  T.say(text, loud)
end
A.say = say

-- What each seat may do --------------------------------------------------------------------------------------------
local function playing(st) return st.phase=='playing' and st.status=='running' and st.play and not st.play.over end
-- Every choice open to a seat now, each with an id (revision and its place in the whole list) and a label; the play's
-- own choice is kept in .rules.
local function legalFor(st, colour)
  local out = {}
  if not playing(st) then return out end
  local p = st.play
  local list = P.legal(p)
  local who = P.chooserSeat(p, A.IMPERIAL)
  local rev = tostring(st.revision)
  local ready = {}
  if who==nil and P.chooser(p)=='rebel' then for _,c in ipairs(P.readySeats(p)) do ready[c] = true end end
  for n,c in ipairs(list) do
    local mine = who==colour or (who==nil and ready[colour] and c.type=='activate' and p.seatOf[c.group]==colour)
    if mine then out[#out+1] = {id=rev..':'..n, type=c.type, label=P.label(p, c), rules=c} end
  end
  return out
end
A.legalFor = legalFor
local function viewAction(a)
  local c = a.rules
  local v = {id=a.id, type=a.type, label=a.label}
  for _,k in ipairs({'figure', 'group', 'to', 'target', 'space', 'condition', 'ability', 'with', 'option'}) do if c[k]~=nil then v[k] = c[k] end end
  if c.to then v.square = P.squareName(c.to) end
  if c.spend then v.spend = arr(c.spend) end
  return v
end

function A.waitingFor(st)
  local out = J.array({})
  if st.phase=='finished' and st.campaign and st.campaign.answer==nil then
    for _,c in ipairs(A.REBELS) do if controller(st, c)=='person' then out[1] = {seat=c, kind='campaign'}; return out end end
  end
  if not playing(st) then return out end
  local p = st.play
  local who = P.chooserSeat(p, A.IMPERIAL)
  if who then
    out[1] = {seat=who, kind=(who==A.IMPERIAL and p.decisions[1]) and 'decision' or 'turn'}
  elseif P.chooser(p)=='rebel' then
    for _,c in ipairs(P.readySeats(p)) do out[#out+1] = {seat=c, kind='turn'} end
  end
  return out
end

-- Views --------------------------------------------------------------------------------------------------------------
local function figureList(st)
  local p = st.play
  local out = J.array({})
  if not p then return out end
  local s = p.s
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    local conds = {}
    for c in pairs(f.conditions) do conds[#conds+1] = c end
    table.sort(conds)
    out[#out+1] = {id=id, name=P.figureName(p, id), unit=f.unit.name, side=f.side, seat=p.seatOf[id] or J.null,
      at=f.alive and TX.posKey(f.x, f.y, f.w, f.h) or J.null, square=f.alive and (f.x..','..f.y) or J.null,
      damage=f.damage, health=TX.stat(f, 'health'), strain=f.strain, endurance=f.unit.hero and TX.stat(f, 'endurance') or J.null,
      conditions=arr(conds), wounded=f.wounded==true, alive=f.alive==true}
  end
  return out
end
local function missionView(st)
  local p = st.play
  local m = IAMissions[st.mission]
  if not m then return J.null end
  local rules = J.array({}) for i,r in ipairs(m.rules or {}) do rules[i] = r.text end
  local goals = J.array({}) for i,e in ipairs(m.endings or {}) do goals[i] = e.text end
  local fired = J.array({})
  if p then for _,id in ipairs(p.fired) do for _,e in ipairs(m.events) do if e.id==id then fired[#fired+1] = e.text end end end end
  return {id=m.id, name=m.name, intro=m.story and m.story.intro or '', rules=rules, goals=goals, fired=fired}
end
local function stateView(st)
  local p = st.play
  if not p then return J.null end
  local s = p.s
  local objects = J.array({})
  for i,o in ipairs(P.objectsView(p)) do objects[i] = o end
  local points = J.array({})
  for _,pt in ipairs(p.mission.map.points or {}) do points[#points+1] = {id=pt.id, kind=pt.kind, colour=pt.colour or J.null, at=pt.at, active=p.points[pt.id].active} end
  local roll = J.null
  if p.lastRoll then roll = {attack=P.rollText(p.lastRoll.attack), defence=P.rollText(p.lastRoll.defence)} end
  local active = J.null
  if s.active and s.active.figure then active = {figure=s.active.figure, name=P.figureName(p, s.active.figure), actionsLeft=s.active.actions, movement=s.active.mp} end
  return {threat=s.threat or 0, threatLevel=s.threatLevel or 0, round=s.round, figures=figureList(st), objects=objects, points=points,
    lastRoll=roll, active=active, crates=p.crates}
end

local function note(st)
  if st.phase=='seating' then return 'Choose who plays each Rebel seat and its hero, then Start. Black is Buddy, the Empire and games master.' end
  if st.phase=='finished' then
    if st.campaign and st.campaign.answer==nil then return st.campaign.prompt end
    return st.resultText or 'The mission is over.'
  end
  if st.status=='paused' then return 'Buddy is paused. Resume when you are ready.' end
  local p = st.play
  if not p then return '' end
  local who = P.chooserSeat(p, A.IMPERIAL)
  if who==A.IMPERIAL then return 'The Empire is choosing.' end
  if who then
    local fid = P.figureOfConcern(p)
    return seatLabel(st, who)..': '..(fid and P.figureName(p, fid) or 'your hero')..' is up. Move the pawn or use the buttons, then press Done.'
  end
  local ready = P.readySeats(p)
  if #ready>0 then return 'Rebels: choose which hero activates next.' end
  return ''
end

local function campaignView(st)
  local c = st.campaign
  if not c then return J.null end
  local choices = J.array({}) for i,x in ipairs(c.choices) do choices[i] = {option=i, id=x.id, label=x.label} end
  return {id=c.id, prompt=c.prompt, choices=choices, answer=c.answer or J.null}
end

function A.public(st, T)
  local p = st.play
  local announcements = J.array({})
  for k,a in ipairs(st.announcements) do announcements[k] = {seq=a.seq, text=a.text} end
  local turn = J.null
  if playing(st) then
    local who = P.chooserSeat(p, A.IMPERIAL)
    local fid = P.figureOfConcern(p)
    local active = p.s.active
    turn = {seat=who or J.null, side=P.chooser(p), figure=fid and P.figureName(p, fid) or J.null,
      actionsLeft=active and active.figure and active.actions or J.null, step=p.decisions[1] and 'decision' or (p.s.phase or 'activation')}
  end
  return {game='imperial-assault', mission=st.mission, matchId=st.matchId, revision=st.revision, phase=st.phase,
    status=st.status, busy=false, round=p and p.s.round or 0, note=note(st), seats=seatList(st), turn=turn, waitingFor=A.waitingFor(st),
    missionInfo=missionView(st), state=stateView(st), announcements=announcements, winner=st.winner or J.null,
    result=st.result or J.null, campaign=campaignView(st)}
end

-- What only the Imperial seat knows.
local function secrets(st)
  local p = st.play
  if not p then return {} end
  local reserved = J.array({})
  for _,r in ipairs(p.reserved) do if not r.used then reserved[#reserved+1] = {unit=r.unit, name=TX.UNITS[r.unit].name} end end
  local events = J.array({})
  local m = p.mission
  for _,e in ipairs(m.events) do
    local fired = false
    for _,id in ipairs(p.fired) do if id==e.id then fired = true end end
    events[#events+1] = {id=e.id, text=e.text, fired=fired}
  end
  return {reserved=reserved, events=events}
end

-- Buddy's Imperial player, when its files are on the table (tts/imperial-assault/player/, built by another session):
-- IAPlayer.choose(state, tracker, view) returns one of view.legal. Its pick is offered as suggested; the Node side
-- plays it, or the first legal choice when there is none.
local function suggest(st, colour, actions)
  if colour~=A.IMPERIAL or #actions==0 then return J.null end
  local p = st.play
  if IAPlayer and type(IAPlayer.choose)=='function' then
    local raw = {}
    for i,a in ipairs(actions) do raw[i] = a.rules end
    local ok, pick = pcall(IAPlayer.choose, p.s, p.tracker, {side='imperial', legal=raw, play=p})
    if ok and type(pick)=='table' then
      local k = pick.key or TX.actionKey(pick)
      for _,a in ipairs(actions) do if a.rules.key==k then return a.id end end
    end
  end
  return J.null
end

function A.view(st, T, colour)
  local v = A.public(st, T)
  v.seat = colour
  local actions = legalFor(st, colour)
  local list = J.array({})
  for i,a in ipairs(actions) do list[i] = viewAction(a) end
  v.legalActions = list
  v.you = {}
  v.decision = J.null
  v.suggested = J.null
  if colour==A.IMPERIAL then
    v.you = secrets(st)
    local p = st.play
    local d = p and p.decisions[1]
    if d and playing(st) then v.decision = {kind=d.kind, prompt=d.prompt, options=list} end
    v.suggested = suggest(st, colour, actions)
  end
  return v
end

-- The board of buttons ------------------------------------------------------------------------------------------------
-- Entries: {label=, id=} where id is what a press does ('' for a line of text).
local function boardEntries(st, T)
  local out = {}
  local function text(t) out[#out+1] = {label=t, id=''} end
  local function press(t, id) out[#out+1] = {label=t, id=id} end
  if st.phase=='seating' then
    text('Imperial Assault with Buddy: '..(IAMissions[st.mission] and IAMissions[st.mission].name or st.mission))
    text('Black: Buddy, the Empire and games master')
    for _,c in ipairs(A.REBELS) do
      local s = seat(st, c)
      press(c..': '..s.controller, 'seat:'..c)
      press(c..' hero: '..(heroName(s.hero) or 'none'), 'hero:'..c)
    end
    press('Start the mission', 'start')
    return out
  end
  if st.phase=='finished' then
    text(st.resultText or 'The mission is over.')
    local c = st.campaign
    if c and c.answer==nil then
      text(c.prompt)
      for i,x in ipairs(c.choices) do if #out<A.BUTTONS then press(x.label, 'camp:'..i) end end
    end
    return out
  end
  text(note(st))
  local p = st.play
  if p and p.lastRoll then text('Last roll: '..P.rollText(p.lastRoll.attack)..' / '..P.rollText(p.lastRoll.defence)) end
  if not playing(st) then return out end
  local choices = {}
  for _,c in ipairs(A.REBELS) do
    if controller(st, c)=='person' then
      for _,a in ipairs(legalFor(st, c)) do choices[#choices+1] = {colour=c, action=a, n=#choices+1} end
    end
  end
  -- Moves are easiest with the pawn, so their buttons come last; ending the activation has the Done button.
  local LAST = {spend=2, move=3, strain=4, ['end']=5}
  table.sort(choices, function(a, b)
    local ra, rb = LAST[a.action.type] or 1, LAST[b.action.type] or 1
    if ra~=rb then return ra<rb end
    return a.n<b.n
  end)
  local pages = math.max(1, math.ceil(#choices/A.PAGE))
  if st.page>pages then st.page = 1 end
  for n=(st.page-1)*A.PAGE+1, math.min(#choices, st.page*A.PAGE) do
    local c = choices[n]
    press(c.action.label, c.colour..'|'..c.action.id)
  end
  if pages>1 then press('More ('..st.page..' of '..pages..')', 'more') end
  local who = P.chooserSeat(p, A.IMPERIAL)
  if who and who~=A.IMPERIAL and controller(st, who)=='person' and p.s.active and p.s.active.figure then press('Done: end this activation', who..'|done') end
  return out
end

local function board(st, T)
  local obj = st.board and T.get(st.board)
  if obj then return obj end
  if not spawnObject then return nil end
  local ok, made = pcall(spawnObject, {type='BlockSquare', position={x=A.BOARD.x, y=A.BOARD.y, z=A.BOARD.z}, rotation={x=0, y=180, z=0}, scale={x=1, y=0.2, z=1}})
  if not ok or not made then return nil end
  pcall(function() made.setLock(true) end)
  pcall(function() made.setName('Buddy\'s board') end)
  st.board = made.getGUID()
  st.pieces.board = st.board
  return made
end

function A.refresh(st, T)
  if st.cleared then return end -- after cleanup the table stays bare until seats or start
  local entries = boardEntries(st, T)
  local sig = {}
  for i,e in ipairs(entries) do sig[i] = e.label..'='..e.id end
  local key = table.concat(sig, '\n')
  if key==st.boardSig then return end
  local obj = board(st, T)
  if not obj then return end
  st.boardSig = key
  pcall(function() obj.clearButtons() end)
  st.buttons = {}
  for i,e in ipairs(entries) do
    if i>A.BUTTONS then break end
    st.buttons[i] = e.id
    local label = e.label
    if #label>70 then label = string.sub(label, 1, 67)..'...' end
    pcall(function() obj.createButton({click_function='TTSBuddyIA'..i, function_owner=Global, label=label,
      position={x=0, y=0.6, z=-2.2+(i-1)*0.42}, rotation={x=0, y=0, z=0}, width=e.id=='' and 0 or 5200, height=180, font_size=120,
      color=e.id=='' and {0, 0, 0, 0} or {0.1, 0.1, 0.14}, font_color={1, 1, 1}}) end)
  end
end

-- Doing things --------------------------------------------------------------------------------------------------------
local function finishIfOver(st, T)
  local p = st.play
  if not (p and p.over) or st.phase=='finished' then return end
  st.phase = 'finished'
  st.winner = p.over.winner=='rebel' and 'rebels' or 'empire'
  local r = p.result
  local effects = J.array({})
  for _,e in ipairs(r.effects) do
    local v = {kind=e.kind}
    for _,k in ipairs({'card', 'perHero', 'amount', 'each'}) do if e[k]~=nil then v[k] = e[k] end end
    effects[#effects+1] = v
  end
  local heroes = J.array({}) for i,h in ipairs(r.heroes) do heroes[i] = {hero=h.unit, seat=h.seat} end
  st.result = {mission=r.mission, winner=st.winner, ending=r.ending, round=r.round, effects=effects, heroes=heroes, crates=r.crates}
  st.resultText = (st.winner=='rebels' and 'The Rebels win ' or 'The Empire wins ')..(IAMissions[r.mission] and IAMissions[r.mission].name or r.mission)..' in round '..r.round..'.'
  say(st, T, st.resultText, true)
  local m = IAMissions[r.mission]
  local story = m and m.story and (st.winner=='rebels' and m.story.rebelWin or m.story.imperialWin)
  if story then say(st, T, story) end
end

local function after(st, T, news)
  for _,line in ipairs(news or {}) do say(st, T, line) end
  bump(st)
  finishIfOver(st, T)
  if st.play then IT.sync(st, T, st.play); IT.syncTrackers(st, T, st.play) end
end

local function apply(st, T, a)
  local ok, news = P.act(st.play, a.rules)
  if not ok then return false, news end
  after(st, T, news)
  return true
end

-- A person's pawn put down on another square: that move, if it is one the hero can make now.
local function readMove(st, T)
  if not playing(st) then return end
  local p = st.play
  local s = p.s
  local a = s.active
  if not (a and a.figure) or s.pending or p.decisions[1] then return end
  local colour = p.seatOf[a.figure]
  if not colour or controller(st, colour)~='person' then return end
  local f = s.figures[a.figure]
  local x, y = IT.readFigure(st, T, p, f.id)
  if not x or (x==f.x and y==f.y) then return end
  local want = TX.posKey(x, y, f.w, f.h)
  local pick = nil
  for _,c in ipairs(legalFor(st, colour)) do if c.type=='spend' and c.rules.to==want then pick = c end end
  if not pick then for _,c in ipairs(legalFor(st, colour)) do if c.type=='move' and c.rules.to==want then pick = c end end end
  if pick then apply(st, T, pick); return true end
  local told = f.id..'@'..want..'@'..st.revision
  if st.told[told] then return end
  st.told[told] = true
  say(st, T, P.figureName(p, f.id)..' can\'t reach '..x..','..y..' now, so the pawn goes back. Try a nearer square, or use the buttons.')
  IT.sync(st, T, p)
end
A.readMove = readMove

local function done(st, T, colour)
  if not playing(st) then return false, 'No mission is being played.' end
  local p = st.play
  if P.chooserSeat(p, A.IMPERIAL)~=colour then return false, 'It is not '..tostring(colour)..'\'s choice now.' end
  if controller(st, colour)~='person' then return false, colour..' is played by Buddy.' end
  readMove(st, T)
  if P.chooserSeat(p, A.IMPERIAL)~=colour or not p.s.active or not p.s.active.figure then return true end
  for _,c in ipairs(legalFor(st, colour)) do if c.type=='end' then return apply(st, T, c) end end
  return false, 'There is something to choose first: use the buttons.'
end

function A.start(st, T, req)
  if st.phase=='playing' then return false, 'A mission is already being played.' end
  local problems = A.check(T)
  if #problems>0 then return false, problems[1] end
  local mission = (req and type(req.mission)=='string' and req.mission) or st.mission
  local m = IAMissions[mission]
  if not m then return false, 'Buddy has no mission called '..tostring(mission)..'.' end
  -- Heroes named with start (start-up's --heroes) count only once the start goes ahead.
  local chosen = {}
  for _,c in ipairs(A.REBELS) do chosen[c] = seat(st, c).hero end
  if req and type(req.heroes)=='table' then
    for colour,hero in pairs(req.heroes) do
      local s = seat(st, colour)
      if not s or s.side~='rebel' then return false, tostring(colour)..' is not a Rebel seat.' end
      if not (TX.UNITS[hero] and TX.UNITS[hero].hero) then return false, tostring(hero)..' is not a hero Buddy knows.' end
      chosen[colour] = hero
    end
  end
  local heroes, taken = {}, {}
  for _,c in ipairs(A.REBELS) do
    local s = seat(st, c)
    local hero = chosen[c]
    if s.controller~='empty' then
      if not hero then return false, c..' has no hero: choose one.' end
      if taken[hero] then return false, heroName(hero)..' is chosen twice.' end
      taken[hero] = true
      heroes[#heroes+1] = {unit=hero, seat=c}
    end
  end
  if #heroes<2 or #heroes>4 then return false, 'A campaign mission needs two to four heroes; '..#heroes..' are chosen.' end
  if req and type(req.seed)=='number' then math.randomseed(req.seed) end
  local ok, p = pcall(P.new, {mission=m, heroes=heroes, random=math.random})
  if not ok then return false, 'The mission could not be set up: '..tostring(p) end
  p.layout = st.layout
  if st.play then IT.clear(st, T) end
  for _,c in ipairs(A.REBELS) do seat(st, c).hero = chosen[c] end
  st.cleared = nil
  st.play, st.mission, st.campaign, st.winner, st.result, st.resultText = p, mission, nil, nil, nil, nil
  st.trackers = not (req and req.trackers==false)
  st.matchId = 'imperial-assault-'..tostring(math.floor(T.now()*1000))..'-'..tostring(math.random(100000, 999999))
  st.phase = 'playing'
  bump(st)
  local names = {}
  for i,h in ipairs(heroes) do names[i] = heroName(h.unit)..' ('..h.seat..')' end
  say(st, T, m.name..' begins: '..P.names(names)..' against the Empire. Buddy is the games master.', true)
  if m.story and m.story.intro then say(st, T, m.story.intro) end
  for _,r in ipairs(m.rules or {}) do say(st, T, 'Mission rule: '..r.text) end
  for _,e in ipairs(m.endings or {}) do say(st, T, 'To win: '..e.text) end
  say(st, T, 'Round 1. Threat '..(p.s.threat or 0)..', threat level '..(p.s.threatLevel or 0)..'. The Rebels activate first.')
  IT.sync(st, T, p)
  IT.syncTrackers(st, T, p)
  return true
end

-- Requests -------------------------------------------------------------------------------------------------------------
local function outcome(st, result, reason) return {result=result, reason=reason or '', revision=st.revision} end

-- Is this the Imperial Assault 3D table? Black's hand zone, the games master's fog of war, the Core Set bag and the
-- dice tray, by GUID (tts/imperial-assault/profile.lua).
function A.check(T)
  local P0 = IAProfile
  local problems, found, total = {}, 0, 0
  local function need(guid, what)
    total = total+1
    if T.get(guid) then found = found+1 else problems[#problems+1] = what..' ('..guid..') is not on the table.' end
  end
  need(P0.seats.Black.hand, 'Black\'s hand zone')
  need(P0.gmArea.fog, 'The games master\'s fog of war')
  need(P0.campaignBags[1].guid, 'The Core Set bag')
  need(P0.pieces.diceTray, 'The dice tray')
  return problems, found, total
end

function A.hello(st, T)
  local problems, found, total = A.check(T)
  return {agent=A.VERSION, game=found*2>=total and 'imperial-assault' or 'unknown', protocols=J.array({2}),
    table={matched=#problems==0, problems=arr(problems)}}
end

function A.seats(st, T, req)
  local res = {seats=seatList(st)}
  if type(req.assign)=='table' then
    if st.phase~='seating' then res.result, res.reason = 'rejected', 'Seats are fixed once the mission has started.'; return res end
    for colour,c in pairs(req.assign) do
      local s = seat(st, colour)
      if not s then res.result, res.reason = 'rejected', tostring(colour)..' is not an Imperial Assault seat.'; return res end
      if not A.CYCLE[c] then res.result, res.reason = 'rejected', 'A seat is person, buddy or empty, not '..tostring(c)..'.'; return res end
      if s.side=='imperial' and c~='buddy' then res.result, res.reason = 'rejected', 'Black is Buddy\'s seat: the Empire and games master.'; return res end
    end
    for colour,c in pairs(req.assign) do seat(st, colour).controller = c end
    st.cleared = nil
    bump(st)
    res.seats = seatList(st)
    res.result = 'applied'
  end
  return res
end

function A.act(st, T, req)
  local colour = req.seat
  if not seat(st, colour) then return outcome(st, 'rejected', 'There is no seat called '..tostring(colour)..'.') end
  if controller(st, colour)~='buddy' then return outcome(st, 'rejected', colour..' is not a Buddy seat.') end
  if st.phase~='playing' then return outcome(st, 'rejected', 'No mission is being played.') end
  if st.status~='running' then return outcome(st, 'rejected', 'Buddy is paused.') end
  if req.matchId~=st.matchId then return outcome(st, 'rejected', 'That is not the current mission.') end
  if req.revision~=st.revision then return outcome(st, 'rejected', 'The table has changed since that view.') end
  local action = nil
  for _,a in ipairs(legalFor(st, colour)) do if a.id==req.actionId then action = a end end
  if not action then return outcome(st, 'rejected', 'That is not one of '..colour..'\'s choices now.') end
  local ok, why = apply(st, T, action)
  return outcome(st, ok and 'applied' or 'rejected', why)
end

local FACTS = {doorOpened='door', destroyed='object', endOfRound='round', heroesWounded=true}
function A.control(st, T, req)
  local command, colour = req.command, req.seat
  local ok, reason = false, nil
  if command=='pause' then
    if st.status=='paused' then reason = 'Buddy is already paused.' else st.status = 'paused'; bump(st); say(st, T, 'Buddy is paused.'); ok = true end
  elseif command=='resume' then
    if st.status~='paused' then reason = 'Buddy is not paused.' else st.status = 'running'; bump(st); say(st, T, 'Buddy carries on.'); ok = true end
  elseif command=='start' then ok, reason = A.start(st, T, req)
  elseif command=='takeover' or command=='release' then
    reason = colour==A.IMPERIAL and 'Black stays Buddy\'s: the Empire\'s secrets have no private place on this table.' or 'Only Buddy seats can be taken over, and Rebel seats are chosen before the mission.'
  elseif command=='cleanup' then
    IT.clear(st, T)
    if st.board then local b = T.get(st.board); if b then pcall(function() b.destruct() end) end; st.board = nil; st.boardSig = nil end
    st.cleared = true
    ok = true; bump(st)
  elseif command=='layout' then
    -- Where Buddy's grid sits, from a live measurement: origin {x, z}, square, rotation (quarter turns), y, and
    -- lines=false / markers=false when the mod's own map shows the squares and pieces (tts/imperial-assault/agent/
    -- table.lua). Set before a mission; the mission keeps it.
    if st.phase=='playing' then reason = 'Set the layout before the mission starts.'
    else
      local L = {origin=type(req.origin)=='table' and {x=tonumber(req.origin.x), z=tonumber(req.origin.z)} or nil, square=tonumber(req.square),
        rotation=req.rotation, y=tonumber(req.y) or 1.5, lines=req.lines~=false, markers=req.markers~=false}
      local base = IT.LAYOUTS[st.mission] or IT.LAYOUTS.aftermath
      if not L.origin then L.origin = base.origin end
      if not L.square then L.square = base.square end
      local why = IT.validLayout(L)
      if why then reason = why else st.layout = L; ok = true; bump(st) end
    end
  elseif command=='campaign' then
    -- The stage between missions shows its choices for the Rebels here (src/ia-campaign.js builds them).
    if st.phase~='finished' then reason = 'The campaign stage comes after a mission.'
    elseif type(req.choices)~='table' or #req.choices==0 or #req.choices>A.BUTTONS-2 then reason = 'campaign needs one to '..(A.BUTTONS-2)..' choices.'
    else
      local choices = {}
      for i,c in ipairs(req.choices) do choices[i] = {id=tostring(c.id or i), label=tostring(c.label or c.id or i)} end
      st.campaign = {id=tostring(req.id or ('stage-'..st.revision)), prompt=tostring(req.prompt or 'Choose:'), choices=choices}
      bump(st); say(st, T, st.campaign.prompt); ok = true
    end
  elseif st.status=='paused' then reason = 'Buddy is paused. Resume first.'
  elseif command=='done' then ok, reason = done(st, T, colour)
  elseif command=='answer' then
    local c = st.campaign
    local n = tonumber(req.option)
    if not (c and c.answer==nil) then reason = 'Nothing is waiting for an answer.'
    elseif not (n and c.choices[n]) then reason = 'No such choice.'
    else c.answer = n; bump(st); say(st, T, (colour and (colour..': ') or '')..c.choices[n].label..'.'); ok = true end
  elseif command=='fact' then
    -- The host reports something the table can't read (the Buddy window's fact command).
    local f = req.fact
    if not playing(st) then reason = 'No mission is being played.'
    elseif type(f)~='table' or not FACTS[f.on] then reason = 'A fact is doorOpened, destroyed, endOfRound or heroesWounded.'
    else
      local fact = {on=f.on, door=f.door, object=f.object, round=tonumber(f.round)}
      if f.on=='destroyed' then
        local ob = st.play.objects[f.object]
        if not ob then reason = 'There is no object called '..tostring(f.object)..'.' else ob.destroyed = true end
      end
      if not reason then after(st, T, P.fact(st.play, fact)); ok = true end
    end
  else reason = 'Unknown command: '..tostring(command) end
  A.refresh(st, T)
  return outcome(st, ok and 'applied' or 'rejected', reason)
end

-- A press on the board. Before a mission the host chooses; after, each Rebel seat's buttons are its own.
function A.press(st, T, clicker, n)
  local id = st.buttons[n]
  if not id or id=='' then return end
  if st.phase=='seating' then
    local host = T.host()
    if host and clicker~=host then say(st, T, 'Only the host chooses the seats.'); return end
    local which, colour = string.match(id, '^(%a+):(%a+)$')
    if id=='start' then local ok, why = A.start(st, T, {}); if not ok then say(st, T, why, true) end
    elseif which=='seat' and seat(st, colour) then local s = seat(st, colour); s.controller = A.CYCLE[s.controller]; bump(st)
    elseif which=='hero' and seat(st, colour) then
      local list, s = A.heroes(), seat(st, colour)
      local at = 0
      for i,h in ipairs(list) do if h==s.hero then at = i end end
      s.hero = at<#list and list[at+1] or nil
      bump(st)
    end
    A.refresh(st, T)
    return
  end
  if id=='more' then st.page = st.page+1; A.refresh(st, T); return end
  local camp = string.match(id, '^camp:(%d+)$')
  if camp then
    local who = nil
    for _,c in ipairs(A.REBELS) do if controller(st, c)=='person' and mayPress(st, T, clicker, c) and not who then who = c end end
    if not who then say(st, T, 'That choice is for a Rebel player.'); return end
    local res = A.control(st, T, {command='answer', seat=who, option=tonumber(camp)})
    if res.result=='rejected' and res.reason~='' then say(st, T, res.reason) end
    return
  end
  local colour, rest = string.match(id, '^(%a+)|(.+)$')
  if not colour then return end
  if not mayPress(st, T, clicker, colour) then say(st, T, 'That button is for '..colour..'.'); return end
  if rest=='done' then
    local ok, why = done(st, T, colour)
    if not ok then say(st, T, why) end
  else
    local action = nil
    for _,a in ipairs(legalFor(st, colour)) do if a.id==rest then action = a end end
    if not action then say(st, T, 'That choice has gone: the table moved on.')
    else local ok, why = apply(st, T, action); if not ok then say(st, T, tostring(why)) end end
  end
  A.refresh(st, T)
end

-- Every request starts here: read any pawn a person put down, and keep the board current.
function A.tick(st, T)
  if st.status~='paused' then readMove(st, T) end
  A.refresh(st, T)
end
