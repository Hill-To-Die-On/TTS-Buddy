-- The Imperial Assault table agent (protocol version 2, docs/multi-seat.md). Black is the Imperial seat, always a
-- Buddy: the Empire and the games master. Blue, Red, Green and Purple are the Rebel seats, each a person, a Buddy or
-- empty, each with one hero. The play (agent/play.lua) and the campaign layer (agent/stage.lua) decide; the table
-- shows it (agent/table.lua).
--
-- Buddy's players run here, beside the rules: IAImperial for Black, and IARebel (or IARebelBot) for a Rebel Buddy
-- seat. Each seat's view offers its player's pick as suggested; the Node side plays it, or puts a bigger choice's
-- lettered question (view.question, Black's only) to a stronger model or a desktop assistant.
--
-- What the Rebels must not see: the reserved groups, the mission's events until they fire, the Imperial player's
-- choices while it makes them, and the campaign's secrets (agenda cards, the side mission deck). Only Black's seat view
-- carries those. A Rebel Buddy seat is a Rebel like any other: its view and its player's tracker are the Rebels' own,
-- even though one Node process serves both Buddies. Everything said in chat and shown on the board is public, so Black
-- has no panel on the table and can't be taken over by a person.
--
-- A Rebel Buddy asks a person first (protocol v2's consent: yes or no) before it uses an ability on their hero, hits
-- their hero with Blast, spends the party's credits, or picks the next mission. Its own hero's class cards it takes
-- itself, and says what and why.
--
-- People play from one shared board of buttons beside the map and by putting their hero's pawn down on a square. The
-- board is a Buddy object with object buttons, not the mod's global XML, so the mod's own controls are never rewritten.
IAAgent = {}
local A = IAAgent
local TX, P, IT, S, J = IATactics, IAPlay, IATable, IAStage, Workshop.json
A.VERSION = 'imperial-assault-agent/2'
-- Buddy's bridge drops a reply over 64 KB without a word, so a request then times out on every retry (the overnight
-- run's Under Siege): a reply over this many bytes comes back as a short error instead (agent/main.lua).
A.MAX_REPLY = 60000
-- A request taking longer than this many seconds is said at the table, once for its kind and revision: the bridge
-- gives each request five seconds.
A.SLOW = 3
A.ANNOUNCEMENTS = 40
A.PAGE = 8
A.BUTTONS = 14 -- click handlers TTSBuddyIA1 to TTSBuddyIA14 (main.lua)
A.IMPERIAL = 'Black'
A.REBELS = {'Blue', 'Red', 'Green', 'Purple'}
A.CYCLE = {empty='person', person='buddy', buddy='empty'}
A.BOARD = {x=26, z=21, y=0.6} -- east of the grid, clear of the mod's containers at x 48 (measured live)
-- With the mission on the mod's own map (which reaches x 35 and z 24 for Aftermath), the board stands east of it, north
-- of the mod's containers (x 48, z -18 to 12).
A.BOARD_MODMAP = {x=46, z=21, y=0.6}
-- Where the board goes: beside the mod's map when the mod's table is set up and the mission's map has a layout.
function A.boardAt(st)
  local m = IAMissions and IAMissions[st.mission or 'aftermath']
  local grid = m and m.map.grid
  if st.setupSnap and st.setupSnap.phase~='none' and grid and IAModMap.LAYOUTS[grid] then return A.BOARD_MODMAP end
  return A.BOARD
end

local function bump(st) st.revision = st.revision+1 end
local function arr(t) local out = J.array({}) for i,v in ipairs(t or {}) do out[i] = v end return out end

function A.heroes()
  local out = {}
  for id,u in pairs(TX.UNITS) do if u.hero then out[#out+1] = id end end
  table.sort(out)
  return out
end

function A.newState()
  local seats = {{colour=A.IMPERIAL, controller='buddy', side='imperial'}}
  local defaults = {Blue='fenn', Red='gaarkhan', Green='diala', Purple='jyn'}
  for _,c in ipairs(A.REBELS) do seats[#seats+1] = {colour=c, controller='empty', side='rebel', hero=TX.UNITS[defaults[c]] and defaults[c] or nil} end
  return {revision=1, phase='seating', status='running', matchId='', seq=0, announcements={}, receipts={byId={}, order={}},
    seats=seats, mission='aftermath', pieces={}, labels={}, page=1, buttons={}, told={}, declined={}}
end

-- Seats ------------------------------------------------------------------------------------------------------------
local function seat(st, colour) for _,s in ipairs(st.seats) do if s.colour==colour then return s end end end
local function controller(st, colour) local s = seat(st, colour); return s and s.controller end
local function heroName(id) return id and TX.UNITS[id] and TX.UNITS[id].name or id end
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
local function people(st)
  local out = {}
  for _,c in ipairs(A.REBELS) do if controller(st, c)=='person' then out[#out+1] = c end end
  return out
end
local function seatOfHero(st, hero) for _,s in ipairs(st.seats) do if s.side=='rebel' and s.controller~='empty' and s.hero==hero then return s.colour end end end
local function seated()
  local out = {}
  if Player and Player.getPlayers then
    local ok, list = pcall(Player.getPlayers)
    if ok and type(list)=='table' then for _,p in ipairs(list) do if p.color then out[p.color] = true end end end
  end
  return out
end
A.seat, A.controller, A.bump, A.people = seat, controller, bump, people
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
local function staging(st) return st.phase=='campaign' and st.status=='running' and st.campaign and not st.campaign.need end

-- Does a Rebel Buddy's choice touch a person's hero? The colour to ask, or nil.
local function touchesPerson(st, colour, c)
  local p = st.play
  if not p or controller(st, colour)~='buddy' then return nil end
  local s = p.s
  local function personOf(fid)
    local who = p.seatOf[fid]
    if who and who~=colour and controller(st, who)=='person' then return who end
  end
  if c.type=='special' and c.target then return personOf(c.target) end
  if c.type=='surges' and s.pending and s.pending.kind=='attack' then
    local f = s.figures[s.pending.attacker]
    local abilities = TX.surgeAbilities(f)
    local blast = false
    for _,i in ipairs(c.spend or {}) do if abilities[i] and (abilities[i].blast or 0)>0 then blast = true end end
    if blast then
      for fid,who in pairs(p.seatOf) do
        local h = s.figures[fid]
        if h and h.alive and personOf(fid) and TX.adjacent(s, fid, s.pending.target, s.pending.space) then return who end
      end
    end
  end
  return nil
end

-- The campaign choices a seat makes: Black the Imperial ones; a Rebel seat those about its own hero and the party's
-- shared ones (a Rebel Buddy proposes a shared one to a person, who says yes or no).
local function stageFor(st, colour)
  local out = {}
  local cs = st.campaign
  local mine = seat(st, colour)
  if not mine then return out end
  local all = S.choices(cs)
  -- A done ends that part of the Rebel upgrades for every hero, so a Rebel Buddy waits with it while another Rebel
  -- Buddy's hero still has a class card or an Item to take (the overnight run: Fenn's done closed the class cards
  -- before Gaarkhan took his). A person may still say done whenever they like.
  local othersBusy = false
  if mine.side=='rebel' and mine.controller=='buddy' then
    for _,s in ipairs(st.seats) do
      if s.side=='rebel' and s.controller=='buddy' and s.colour~=colour and s.hero then
        for _,ch in ipairs(all) do
          if ch.hero==s.hero and (ch.kind=='classCard' or ch.kind=='buy') then othersBusy = true end
        end
      end
    end
  end
  for _,ch in ipairs(all) do
    if mine.side=='imperial' then
      if ch.side=='imperial' then out[#out+1] = ch end
    elseif ch.side=='rebel' then
      if ch.hero and ch.hero==mine.hero then out[#out+1] = ch
      elseif ch.kind=='done' and othersBusy then
        -- (held back: another Rebel Buddy's hero is still choosing)
      elseif ch.shared or not ch.hero then out[#out+1] = ch end
    end
  end
  return out
end

-- Every choice open to a seat now, each with an id (revision and its place) and a label; the rules' own choice in .rules.
local function legalFor(st, colour)
  local out = {}
  local rev = tostring(st.revision)
  local pend = st.pending
  if pend then
    if pend.seat==colour then
      out[1] = {id=rev..':yes', type='consent', answer='yes', label='Yes'}
      out[2] = {id=rev..':no', type='consent', answer='no', label='No'}
    end
    return out
  end
  -- The mod's campaign setup (agent/setup-flow.lua): Black's class and agenda, a Rebel Buddy's hero, the greens.
  if st.phase=='setup' then return IASetup.legal(st, colour) end
  -- While the mod lays out the mission's map, nobody chooses yet.
  if IAModMap.waiting(st) then return out end
  if playing(st) then
    local p = st.play
    local list = P.legal(p)
    local who = P.chooserSeat(p, A.IMPERIAL)
    local ready = {}
    if who==nil and P.chooser(p)=='rebel' then for _,c in ipairs(P.readySeats(p)) do ready[c] = true end end
    for n,c in ipairs(list) do
      local mine = who==colour or (who==nil and ready[colour] and c.type=='activate' and p.seatOf[c.group]==colour)
      if mine and not st.declined[rev..'|'..c.key] then
        out[#out+1] = {id=rev..':'..n, type=c.type, label=P.label(p, c), rules=c, needsConsentFrom=touchesPerson(st, colour, c)}
      end
    end
  elseif staging(st) then
    for n,ch in ipairs(stageFor(st, colour)) do
      if not st.declined[rev..'|'..ch.id] then
        local a = {id=rev..':c'..n, type='campaign', label=ch.label, stage=ch}
        if controller(st, colour)=='buddy' and seat(st, colour).side=='rebel' and (ch.kind=='buy' or ch.kind=='mission' or ch.kind=='luck' or ch.kind=='done') then
          a.needsConsentFrom = people(st)[1]
        end
        out[#out+1] = a
      end
    end
  end
  return out
end
A.legalFor = legalFor

-- A Rebel Buddy's pick from its own player (IARebel; IARebelBot until that is loaded), worked out once a revision so its
-- view and its act agree: {id=, reason=, needsConsentFrom=, text=} for a choice (a proposal needs that seat's yes),
-- {wait=true} when it lets a person's hero go first, or {} when it has nothing to choose.
local function others(st, colour)
  local out = {}
  for _,s in ipairs(st.seats) do if s.side=='rebel' and s.controller~='empty' and s.colour~=colour and s.hero then out[#out+1] = s.hero end end
  return out
end
local function declinedNow(st)
  local out, prefix = {}, tostring(st.revision)..'|'
  for k in pairs(st.declined) do if string.sub(k, 1, #prefix)==prefix then out[string.sub(k, #prefix+1)] = true end end
  return out
end
local function rebelResult(st, colour, actions)
  st.rebelPicks = st.rebelPicks or {}
  local cached = st.rebelPicks[colour]
  if cached and cached.rev==st.revision then return cached end
  local s0 = seat(st, colour)
  local res = {rev=st.revision}
  st.rebelPicks[colour] = res
  if #actions==0 or not s0 or s0.side~='rebel' or s0.controller~='buddy' then return res end
  if st.phase=='setup' then
    local a = actions[1]
    res.id, res.reason, res.needsConsentFrom, res.text = a.id, a.reason, a.needsConsentFrom, a.prompt
    return res
  end
  local ok, r, why = nil, nil, nil
  if staging(st) then
    local choices = {}
    for i,a in ipairs(actions) do choices[i] = a.stage end
    if IARebel and IARebel.stage then
      -- The redacted stage view (IAView.stage): the Rebels' side of the record and copies of the choices, nothing else.
      ok, r, why = pcall(IARebel.stage, IACampaignCards.core,
        IAView.stage(IACampaigns.core, IACampaignCards.core, st.campaign.record, {own={s0.hero}, declined=declinedNow(st), choices=choices}))
    else
      ok, r, why = pcall(S.buddyPick, st.campaign, choices, s0.hero)
    end
  elseif playing(st) then
    local p = st.play
    local raw = {}
    for i,a in ipairs(actions) do raw[i] = a.rules end
    -- The redacted Rebel view (IAView.rebel): copies of what the Rebels may know, never the live state or tracker.
    local ready = P.readySeats(p)
    local pub = P.publicTracker(p)
    local rv = IAView.rebel(p.s, pub, {legal=raw, own={s0.hero}, partners=others(st, colour), declined=declinedNow(st),
      mustAct=not (#ready>1 or (#ready==1 and ready[1]~=colour)), revealed=pub.mission.events})
    ok, r, why = pcall(IARebel and IARebel.choose or IARebelBot.choose, rv)
  end
  if not ok or type(r)~='table' then
    -- No pick (or a player error): its own choices go to the first legal one; it never waits forever.
    if playing(st) then res.id = actions[1].id end
    return res
  end
  local target = r
  if r.type=='wait' then res.wait = true; res.reason = why or r.reason; return res end
  if r.type=='propose' then
    target = r.choice
    res.needsConsentFrom = (r.about=='hero' and seatOfHero(st, r.hero)) or people(st)[1]
    res.text = r.text
  end
  res.reason = why or r.reason
  local k = target and (target.key or (target.type and TX.actionKey(target)))
  for _,a in ipairs(actions) do
    if (a.rules and k and a.rules.key==k) or (a.stage and target and a.stage.id==target.id) then res.id = a.id end
  end
  return res
end

local function viewAction(a)
  local v = {id=a.id, type=a.type, label=a.label, needsConsentFrom=a.needsConsentFrom}
  local c = a.rules
  if c then
    for _,k in ipairs({'figure', 'group', 'to', 'target', 'space', 'condition', 'ability', 'with', 'option', 'letter', 'card'}) do if c[k]~=nil then v[k] = c[k] end end
    if c.to then v.square = P.squareName(c.to) end
    if c.spend then v.spend = arr(c.spend) end
  end
  if a.stage then v.kind, v.hero, v.cost = a.stage.kind, a.stage.hero, a.stage.cost end
  if a.type=='setup' then v.kind, v.hero = a.kind, a.hero end
  if a.answer then v.answer = a.answer end
  return v
end

-- Who must choose now.
function A.waitingFor(st)
  local out = J.array({})
  if st.status~='running' then return out end
  if st.pending then out[1] = {seat=st.pending.seat, kind='consent'}; return out end
  if st.phase=='setup' then
    for _,w in ipairs(IASetup.waiting(st)) do out[#out+1] = w end
    return out
  end
  if IAModMap.waiting(st) then return out end
  if playing(st) then
    local p = st.play
    local who = P.chooserSeat(p, A.IMPERIAL)
    if who then out[1] = {seat=who, kind=p.decisions[1] and 'decision' or 'turn'}
    elseif P.chooser(p)=='rebel' then
      -- A Rebel Buddy may let a person's hero go first; when it is the only one ready it must act.
      for _,c in ipairs(P.readySeats(p)) do
        if controller(st, c)~='buddy' or not rebelResult(st, c, legalFor(st, c)).wait then out[#out+1] = {seat=c, kind='turn'} end
      end
    end
  elseif staging(st) then
    -- Buddy seats first, so a Rebel Buddy makes its own hero's choices before the people close the stage with Done.
    local persons = {}
    for _,s in ipairs(st.seats) do
      if s.controller~='empty' and #legalFor(st, s.colour)>0 then
        -- A Rebel Buddy waits only when it has a choice of its own to make; the party's done is the people's.
        local buddyRebel = s.side=='rebel' and s.controller=='buddy'
        if s.controller=='person' then persons[#persons+1] = {seat=s.colour, kind='campaign'}
        elseif not buddyRebel or rebelResult(st, s.colour, legalFor(st, s.colour)).id then
          out[#out+1] = {seat=s.colour, kind=s.side=='imperial' and 'decision' or 'campaign'}
        end
      end
    end
    for _,w in ipairs(persons) do out[#out+1] = w end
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
    if not P.isObject(f) then
      local conds = {}
      for c in pairs(f.conditions) do conds[#conds+1] = c end
      table.sort(conds)
      out[#out+1] = {id=id, name=P.figureName(p, id), unit=f.unit.name, side=f.side, seat=p.seatOf[id] or J.null,
        at=f.alive and TX.posKey(f.x, f.y, f.w, f.h) or J.null, square=f.alive and (f.x..','..f.y) or J.null,
        damage=f.damage, health=TX.stat(f, 'health'), strain=f.strain, endurance=f.unit.hero and TX.stat(f, 'endurance') or J.null,
        conditions=arr(conds), wounded=f.wounded==true, alive=f.alive==true}
    end
  end
  return out
end
local function missionView(st)
  local p = st.play
  local m = IAMissions[st.mission]
  if not m then return J.null end
  -- Only what the Rebels may know: rules switched on and endings revealed (before play, those the mission starts with).
  local rules, goals = J.array({}), J.array({})
  if p then
    for i,t in ipairs(P.publicRules(p)) do rules[i] = t end
    for i,t in ipairs(P.publicEndings(p)) do goals[i] = t end
  else
    for _,r in ipairs(m.rules or {}) do if r.active~=false then rules[#rules+1] = r.text end end
    for _,e in ipairs(m.endings or {}) do if e.hidden~=true then goals[#goals+1] = e.text end end
  end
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
  -- Closed deployment points stay off the board and out of every view until the mission opens them.
  for _,pt in ipairs(p.mission.map.points or {}) do
    if pt.kind~='deployment' or p.activePoints[pt.id]==true then points[#points+1] = {id=pt.id, kind=pt.kind, colour=pt.colour or J.null, at=pt.at, active=true} end
  end
  local roll = J.null
  if p.lastRoll then roll = {attack=P.rollText(p.lastRoll.attack), defence=P.rollText(p.lastRoll.defence)} end
  local active = J.null
  if s.active and s.active.figure then active = {figure=s.active.figure, name=P.figureName(p, s.active.figure), actionsLeft=s.active.actions, movement=s.active.mp} end
  return {threat=s.threat or 0, threatLevel=s.threatLevel or 0, round=s.round, figures=figureList(st), objects=objects, points=points,
    lastRoll=roll, active=active, crates=p.crates}
end

local function note(st)
  if st.pending then return st.pending.prompt end
  if st.phase=='setup' then return IASetup.note(st) or '' end
  if IAModMap.waiting(st) then return 'The mod lays out '..tostring(st.mapLoad.name)..'\'s map; Buddy checks it before play.' end
  if st.phase=='seating' and st.setupSnap and st.setupSnap.phase~='none' then return 'The setup is done: type start in the Buddy window, or press Start the mission on Buddy\'s board.' end
  if st.phase=='seating' then return 'Choose who plays each Rebel seat and its hero, then Start. Black is Buddy, the Empire and games master.' end
  if st.phase=='finished' then return st.resultText or 'The mission is over.' end
  if st.phase=='campaign' then
    if st.campaign.need then return 'Buddy is loading the next mission onto the table.' end
    return S.summary(st.campaign)
  end
  if st.status=='paused' then return 'Buddy is paused. Resume when you are ready.' end
  local p = st.play
  if not p then return '' end
  local who = P.chooserSeat(p, A.IMPERIAL)
  if who==A.IMPERIAL then return 'The Empire is choosing.' end
  if who then
    if p.decisions[1] then return seatLabel(st, who)..': the Rebels choose.' end
    local fid = P.figureOfConcern(p)
    return seatLabel(st, who)..': '..(fid and P.figureName(p, fid) or 'your hero')..' is up. Move the pawn or use the buttons, then press Done.'
  end
  if #P.readySeats(p)>0 then return 'Rebels: choose which hero activates next.' end
  return ''
end

local function campaignView(st)
  local cs = st.campaign
  if not cs then return J.null end
  local r = cs.record
  local heroes = J.array({})
  for i,h in ipairs(r.heroes) do heroes[i] = {hero=h.id, xp=h.xp, items=arr(h.items), classCards=arr(h.classCards)} end
  local played = J.array({})
  for i,x in ipairs(r.played) do played[i] = {mission=x.mission, winner=x.winner} end
  local active = J.array({}) for i,id in ipairs(r.activeSide or {}) do active[i] = id end
  -- Open information about the Empire: its class, XP, class cards and rewards (never its agenda cards or decks).
  local im = r.imperial or {}
  local imperial = {class=im.class or J.null, xp=im.xp or 0, classCards=arr(im.classCards), rewards=arr(im.rewards)}
  return {group=cs.group or J.null, imperial=imperial, stage=r.stage, step=r.step, credits=r.credits, influence=r.influence, heroes=heroes, played=played,
    activeSide=active, current=r.current and r.current.mission or J.null, need=cs.need or J.null, needGrid=cs.needGrid or J.null,
    winner=r.winner or J.null, summary=S.summary(cs)}
end

-- The board's state, encoded once for each state of the play and then reused: each request runs on TTS's main thread,
-- and encoding the figures and objects was most of a poll's work (measured on 17 November 2026). Anything that changes
-- the state moves the revision or the tactics log, or the threat, the round or the news.
function A.stateJson(st)
  local p = st.play
  if not p then return J.null end
  local key = st.revision..'|'..#p.s.log..'|'..tostring(p.s.threat)..'|'..tostring(p.s.round)..'|'..#p.news..'|'..tostring(p.over and true)
  if st.stateCache and st.stateCache.key==key and st.stateCache.play==p then return st.stateCache.raw end
  local raw = J.raw(J.encode(stateView(st)))
  st.stateCache = {key=key, raw=raw, play=p}
  return raw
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
    missionInfo=missionView(st), state=A.stateJson(st), announcements=announcements, winner=st.winner or J.null,
    result=st.result or J.null, campaign=campaignView(st),
    -- The mod's own campaign setup is on the table: its organisers decide the seats, so the window says start.
    modSetup=(st.setupSnap~=nil and st.setupSnap.phase~='none')}
end

-- What only the Imperial seat knows: the reserves, unrevealed events, and the whole campaign record (for saving).
local function secrets(st, withRecord)
  local out = {}
  local p = st.play
  if p then
    local reserved = J.array({})
    for _,unit in ipairs(p.reserve) do reserved[#reserved+1] = {unit=unit, name=heroName(unit)} end
    local events = J.array({})
    for _,e in ipairs(p.mission.events) do events[#events+1] = {id=e.id, text=e.text, fired=p.tracker.fired[e.id]~=nil} end
    out.reserved, out.events = reserved, events
    -- What the mission keeps back from the Rebels: rules switched off and endings an event has yet to reveal.
    local keptRules, keptEndings = J.array({}), J.array({})
    for _,r in ipairs(p.mission.rules or {}) do if p.tracker.rules[r.id]==false then keptRules[#keptRules+1] = {id=r.id, text=r.text} end end
    for _,e in ipairs(p.mission.endings or {}) do if not P.endingShown(p, e) then keptEndings[#keptEndings+1] = {id=e.id, text=e.text} end end
    out.keptRules, out.keptEndings = keptRules, keptEndings
  end
  -- The whole record only when the campaign keeper asks for it, to save (it grows each mission).
  if st.campaign and withRecord then out.record = IACampaign.toJSON(st.campaign.record) end
  return out
end

-- A lettered question for the Node side's stronger player: Black's mission decisions and Imperial upgrades.
local function questionFor(st, colour, actions)
  if colour~=A.IMPERIAL then return nil end
  if playing(st) and st.play.decisions[1] then
    local q = P.question(st.play)
    if not q then return nil end
    local options = J.array({})
    for i,o in ipairs(q.options or {}) do options[i] = {letter=o.letter, text=o.text} end
    return {kind=q.kind, text=q.text or '', options=options, answer=q.answer}
  end
  if (staging(st) or st.phase=='setup') and #actions>1 then
    -- IAImperial's stage question ranks by value alone; between missions there is no tactics state to give it, so the
    -- same question is built here: lettered options, the highest value the rules-based answer.
    local options, best, bestV = J.array({}), 1, -math.huge
    for i,a in ipairs(actions) do
      options[i] = {letter=string.char(64+i), text=a.label}
      local v = (a.stage and a.stage.value) or a.value or 0
      if v>bestV then best, bestV = i, v end
    end
    if st.phase=='setup' then return {kind='setup', text='Campaign setup: the Empire chooses:', options=options, answer=string.char(64+best)} end
    return {kind='stage', text='Between missions, the Empire chooses:', options=options, answer=string.char(64+best)}
  end
  return nil
end

-- Each Buddy seat's pick, from its own player and its own view.
local function suggest(st, colour, actions, question)
  if #actions==0 then return nil end
  local s0 = seat(st, colour)
  if question then
    local i = string.byte(question.answer or 'A')-64
    return actions[i] and actions[i].id or actions[1].id
  end
  if s0.side=='rebel' then return rebelResult(st, colour, actions).id end
  if staging(st) or not playing(st) then return actions[1].id end
  local p = st.play
  local raw = {}
  for i,a in ipairs(actions) do raw[i] = a.rules end
  local view = IAView.of(p, 'imperial'); view.legal = raw
  local ok, pick = pcall(IAImperial.choose, p.s, p.tracker, view, p.settings)
  if ok and type(pick)=='table' then
    local k = pick.key or TX.actionKey(pick)
    for _,a in ipairs(actions) do if a.rules.key==k then return a.id end end
  end
  return actions[1].id
end

function A.view(st, T, colour, req)
  local v = A.public(st, T)
  v.seat = colour
  local actions = legalFor(st, colour)
  local list = J.array({})
  for i,a in ipairs(actions) do list[i] = viewAction(a) end
  v.legalActions = list
  v.you = {}
  v.decision = J.null
  v.suggested = J.null
  v.question = J.null
  local s0 = seat(st, colour)
  if st.pending and st.pending.seat==colour then v.decision = {kind='consent', prompt=st.pending.prompt, options=list} end
  if colour==A.IMPERIAL then
    v.you = secrets(st, req~=nil and req.record==true)
    local q = questionFor(st, colour, actions)
    if q then v.question = q; v.decision = {kind=q.kind, prompt=q.text, options=list} end
    -- Worked out once a revision: a view asked again (a retry after a timeout) doesn't redo the Empire's thinking.
    local cached = st.blackPick
    if cached and cached.rev==st.revision and cached.n==#actions then v.suggested = cached.id
    else
      v.suggested = suggest(st, colour, actions, q) or J.null
      st.blackPick = {rev=st.revision, n=#actions, id=v.suggested}
    end
  elseif s0 and s0.controller=='buddy' then
    local res = rebelResult(st, colour, actions)
    v.suggested = res.id or J.null
    v.reason = res.reason
    -- A proposal (its move touches a person's hero, or spends the party's credits) carries the seat to ask.
    if res.needsConsentFrom then for i,a in ipairs(actions) do if a.id==res.id then list[i].needsConsentFrom = res.needsConsentFrom end end end
  end
  return v
end

-- The board of buttons ------------------------------------------------------------------------------------------------
local function boardEntries(st, T)
  local out = {}
  local function text(t) out[#out+1] = {label=t, id=''} end
  local function press(t, id) out[#out+1] = {label=t, id=id} end
  -- On the mod's expansions menu (nothing laid out yet): Buddy's offer to set up a Core campaign.
  if st.phase=='setup' and st.setupSnap and st.setupSnap.phase=='menu' then
    text(note(st))
    press('Set up a Core campaign: untick the eight expansions, then Done', 'setupcore')
    return out
  end
  if st.phase=='seating' then
    text('Imperial Assault with Buddy'..(st.group and (': campaign '..st.group) or (': '..(IAMissions[st.mission] and IAMissions[st.mission].name or st.mission))))
    text('Black: Buddy, the Empire and games master')
    for _,c in ipairs(A.REBELS) do
      local s = seat(st, c)
      press(c..': '..s.controller, 'seat:'..c)
      press(c..' hero: '..(heroName(s.hero) or 'none'), 'hero:'..c)
    end
    press('Start the mission', 'start')
    return out
  end
  text(note(st))
  if st.phase=='finished' then return out end
  local p = st.play
  if st.phase=='playing' and p and p.lastRoll then text('Last roll: '..P.rollText(p.lastRoll.attack)..' / '..P.rollText(p.lastRoll.defence)) end
  local choices = {}
  for _,c in ipairs(A.REBELS) do
    if controller(st, c)=='person' then
      for _,a in ipairs(legalFor(st, c)) do choices[#choices+1] = {colour=c, action=a, n=#choices+1} end
    end
  end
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
  if playing(st) and not st.pending then
    local who = P.chooserSeat(p, A.IMPERIAL)
    if who and who~=A.IMPERIAL and controller(st, who)=='person' and p.s.active and p.s.active.figure and not p.decisions[1] then press('Done: end this activation', who..'|done') end
  end
  return out
end

local function board(st, T)
  local obj = st.board and T.get(st.board)
  if obj then return obj end
  if not spawnObject then return nil end
  local at = A.boardAt(st)
  local ok, made = pcall(spawnObject, {type='BlockSquare', position={x=at.x, y=at.y, z=at.z}, rotation={x=0, y=180, z=0}, scale={x=1, y=0.2, z=1}})
  if not ok or not made then return nil end
  pcall(function() made.setLock(true) end)
  pcall(function() made.setName('Buddy\'s board') end)
  st.board = made.getGUID()
  st.pieces.board = st.board
  return made
end

-- Buddy's board off the table (before the mod lays its cards out where it stands); the next refresh makes it again.
function A.dropBoard(st, T)
  local obj = st.board and T.get(st.board)
  if obj then pcall(function() obj.destruct() end) end
  st.board, st.boardSig, st.buttons = nil, nil, {}
  st.pieces.board = nil
end

function A.refresh(st, T)
  -- While the mod's setup is under way its cards cover the board's and the grid's places: no board, except on the
  -- expansions menu, before anything is laid out, for the offer to set up a Core campaign.
  if st.cleared then return end
  if st.phase=='setup' and not (st.setupSnap and st.setupSnap.phase=='menu') then
    if st.board then A.dropBoard(st, T) end
    return
  end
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

-- Missions and the campaign ------------------------------------------------------------------------------------------
local enterStage = nil

local function beginMission(st, T, mission, threatLevel)
  local m = IAMissions[mission]
  if not m then return false, 'Buddy has no mission called '..tostring(mission)..' on the table.' end
  local heroes, taken = {}, {}
  for _,c in ipairs(A.REBELS) do
    local s = seat(st, c)
    if s.controller~='empty' then
      if not s.hero then return false, c..' has no hero: choose one.' end
      if taken[s.hero] then return false, heroName(s.hero)..' is chosen twice.' end
      taken[s.hero] = true
      heroes[#heroes+1] = {unit=s.hero, seat=c}
    end
  end
  if #heroes<2 or #heroes>4 then return false, 'A campaign mission needs two to four heroes; '..#heroes..' are chosen.' end
  -- In a campaign each hero brings its cards from the record: its class cards and rewards (Legendary or Heroic among them).
  local heroCards = nil
  if st.campaign then
    heroCards = {}
    for _,h in ipairs(st.campaign.record.heroes or {}) do
      local cards = {}
      for _,c in ipairs(h.classCards or {}) do cards[#cards+1] = c end
      for _,c in ipairs(h.rewards or {}) do cards[#cards+1] = c end
      heroCards[h.id] = cards
    end
  end
  local ok, p = pcall(P.new, {mission=m, heroes=heroes, random=math.random, threatLevel=threatLevel, heroCards=heroCards})
  if not ok then return false, 'The mission could not be set up: '..tostring(p) end
  p.layout = st.layout
  if st.play then IT.clear(st, T) end
  -- The last mission's map off the table first, through the mod's own Clear Map (agent/modmap.lua).
  IAModMap.clearPrevious(st, T)
  st.play, st.mission, st.winner, st.result, st.resultText = p, mission, nil, nil, nil
  st.matchId = 'imperial-assault-'..tostring(math.floor(T.now()*1000))..'-'..tostring(math.random(100000, 999999))
  -- The mission's story card, out of the mod's Core story deck, when the mod's setup laid the decks out.
  if st.setupSnap and st.setupSnap.phase~='none' then pcall(IASetup.placeStory, T, st.setupSnap, mission) end
  st.phase = 'playing'
  st.declined = {}
  bump(st)
  local names = {}
  for i,h in ipairs(heroes) do names[i] = heroName(h.unit)..' ('..h.seat..')' end
  say(st, T, m.name..' begins: '..P.names(names)..' against the Empire. Buddy is the games master.', true)
  if m.story and m.story.intro then say(st, T, m.story.intro) end
  -- Rules switched off and endings an event reveals are said only when the mission brings them in (IAPlay's news).
  for _,t in ipairs(P.publicRules(p)) do say(st, T, 'Mission rule: '..t) end
  for _,t in ipairs(P.publicEndings(p)) do say(st, T, 'To win: '..t) end
  say(st, T, 'Round 1. Threat '..(p.s.threat or 0)..', threat level '..(p.s.threatLevel or 0)..'. The Rebels activate first.')
  -- On the mod's own 3D map when the mod's table is set up and the map has a layout (agent/modmap.lua): its LoadMap now,
  -- and the pieces once the map has let go of its markers and they check out. Otherwise Buddy's own grid at once.
  st.mapLoad, st.modPieces = nil, nil
  if not IAModMap.start(st, T, p) then IT.sync(st, T, p) end
  IT.syncTrackers(st, T, p)
  return true
end

A.beginMission = beginMission

local function finishMission(st, T)
  local p = st.play
  if not (p and p.over) or st.phase~='playing' then return end
  local r = p.result
  -- A scored side mission (Generous Donations) may end with no winner.
  st.winner = (r.winner=='rebel' and 'rebels') or (r.winner=='imperial' and 'empire') or 'none'
  local effects = J.array({})
  for _,e in ipairs(r.effects) do
    local v = {kind=e.kind}
    for _,k in ipairs({'card', 'perHero', 'amount', 'each'}) do if e[k]~=nil then v[k] = e[k] end end
    effects[#effects+1] = v
  end
  local heroes = J.array({}) for i,h in ipairs(r.heroes) do heroes[i] = {hero=h.unit, seat=h.seat} end
  st.result = {mission=r.mission, winner=st.winner, ending=r.ending, round=r.round, effects=effects, heroes=heroes, crates=r.crates}
  local m = IAMissions[r.mission]
  if st.winner=='none' then st.resultText = (m and m.name or r.mission)..' ends in round '..r.round..', scored, with no winner.'
  else st.resultText = (st.winner=='rebels' and 'The Rebels win ' or 'The Empire wins ')..(m and m.name or r.mission)..' in round '..r.round..'.' end
  say(st, T, st.resultText, true)
  local story = m and m.story and (st.winner=='rebels' and m.story.rebelWin or m.story.imperialWin)
  if story then say(st, T, story) end
  if st.campaign then
    local ok, why = S.applyResult(st.campaign, r)
    if not ok then
      say(st, T, 'Buddy could not enter that result in the campaign log: '..tostring(why)..'. The log is unchanged.', true)
      st.phase = 'finished'
      return
    end
    say(st, T, 'The result is in the campaign log. '..S.summary(st.campaign))
    IT.syncCampaign(st)
    enterStage(st, T)
  else
    st.phase = 'finished'
  end
end

-- Where the campaign stands: choices between missions, a mission to load or begin, or the end.
enterStage = function(st, T)
  local cs = st.campaign
  local r = cs.record
  cs.need, cs.needGrid = nil, nil
  if r.step=='finished' then
    st.phase = 'finished'
    st.resultText = r.winner and ((r.winner=='rebel' and 'The Rebels' or 'The Empire')..' won the campaign.') or 'The campaign is over.'
    say(st, T, st.resultText, true)
    bump(st)
    return
  end
  local mission, threatLevel = S.next(cs)
  if mission then
    if not IAMissions[mission] or not IAMap.maps[IAMissions[mission].map.grid] then
      cs.need = mission
      st.phase = 'campaign'
      bump(st)
      say(st, T, 'Next: '..((IACampaigns.core.missions[mission] or {}).name or mission)..'. Buddy is loading it onto the table.')
      return
    end
    local ok, why = beginMission(st, T, mission, threatLevel)
    if not ok then st.phase = 'campaign'; cs.need = mission; say(st, T, why, true) end
    return
  end
  -- A step with only one way forward (one mission to play, or nothing to buy) is taken at once and said.
  local choices = S.choices(cs)
  if #choices==1 then
    local only = choices[1]
    local ok = S.choose(cs, only)
    if ok then
      say(st, T, only.kind=='done' and (only.side=='imperial' and 'The Empire is done with its upgrades.' or 'The Rebels are done with their upgrades.') or (only.label..'.'))
      return enterStage(st, T)
    end
  end
  st.phase = 'campaign'
  st.declined = {}
  bump(st)
  if st.play then IT.clear(st, T); st.play = nil end
  say(st, T, S.summary(cs))
end

local function after(st, T, news)
  for _,line in ipairs(news or {}) do say(st, T, line) end
  bump(st)
  local p = st.play
  if p then IT.sync(st, T, p); IT.syncTrackers(st, T, p) end
  finishMission(st, T)
end

local function applyMission(st, T, a)
  local ok, news = P.act(st.play, a.rules)
  if not ok then return false, news end
  after(st, T, news)
  return true
end

local function applyStage(st, T, colour, a)
  local ok, why = S.choose(st.campaign, a.stage)
  if not ok then return false, why end
  local line = seatLabel(st, colour)..': '..a.label..'.'
  -- A Rebel Buddy says what it chose for its own hero, and why: IARebel's reason is a sentence of its own.
  if a.reason and string.find(a.reason, '^%u') then line = seatLabel(st, colour)..': '..a.reason
  elseif a.reason then line = seatLabel(st, colour)..': '..a.label..', because '..a.reason..'.' end
  -- Imperial class cards are open information (Rules Reference Guide: faceup in the play area), so they are said; an
  -- agenda card stays secret until it is played, so the Rebels hear only that the Empire chose, and its last step reads
  -- the same whether or not it had anything to buy.
  if seat(st, colour).side=='imperial' then
    if a.stage.kind=='classCard' then line = 'The Empire: '..a.label..'.'
    elseif a.stage.kind=='done' then line = 'The Empire is done with its upgrades.'
    else line = 'The Empire makes an upgrade.' end
  end
  say(st, T, line)
  st.declined = {}
  bump(st)
  IT.syncCampaign(st)
  if st.campaign.record.step~='rebelUpgrade' and st.campaign.record.step~='imperialUpgrade' and st.campaign.record.step~='mission' then enterStage(st, T) end
  return true
end

local function applyAction(st, T, colour, a)
  if a.type=='setup' then return IASetup.apply(st, T, colour, a) end
  if a.type=='campaign' then return applyStage(st, T, colour, a) end
  -- A Rebel Buddy's reason for its own hero's move, said before the move.
  if a.reason and seat(st, colour).side=='rebel' and controller(st, colour)=='buddy' and a.type~='activate' then
    say(st, T, seatLabel(st, colour)..': '..a.reason)
  end
  return applyMission(st, T, a)
end

-- A Rebel Buddy's choice that needs a person's yes: held until they answer.
local function begin(st, T, colour, a)
  if a.needsConsentFrom and controller(st, a.needsConsentFrom)=='person' then
    st.pending = {kind='consent', seat=a.needsConsentFrom, actor=colour, action=a,
      prompt=a.needsConsentFrom..', '..seatLabel(st, colour)..' asks: '..(a.prompt or (a.label..'. Do you agree?'))}
    bump(st)
    say(st, T, st.pending.prompt)
    return 'waiting', 'Waiting for '..a.needsConsentFrom..' to agree.'
  end
  local ok, why = applyAction(st, T, colour, a)
  return ok and 'applied' or 'rejected', why
end

local function answer(st, T, colour, yes)
  local p = st.pending
  if not p or p.seat~=colour then return false, 'Nothing is waiting for '..tostring(colour)..'.' end
  st.pending = nil
  if yes then
    say(st, T, colour..' agrees.')
    local ok, why = applyAction(st, T, p.actor, p.action)
    if not ok then bump(st); say(st, T, 'That can no longer be done: '..tostring(why)) end
    return true
  end
  local k = p.action.rules and p.action.rules.key or (p.action.stage and p.action.stage.id)
  if p.action.type=='setup' then IASetup.declined(st, p.action) end
  bump(st)
  st.declined[tostring(st.revision)..'|'..tostring(k)] = true
  say(st, T, colour..' says no, so '..seatLabel(st, p.actor)..' chooses again.')
  return true
end

local function readMove(st, T)
  if not playing(st) or st.pending then return end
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
  if pick then applyMission(st, T, pick); return true end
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
  for _,c in ipairs(legalFor(st, colour)) do if c.type=='end' then return applyMission(st, T, c) end end
  return false, 'There is something to choose first: use the buttons.'
end

-- Starting: one mission (req.mission, Aftermath by default), or a campaign (req.campaign = {group, record}): a new
-- campaign for the seats' heroes, or the play group's saved one, its heroes taken by the Rebel seats in order.
function A.start(st, T, req)
  if st.phase=='playing' then return false, 'A mission is already being played.' end
  if st.phase=='setup' then
    local cur = IASetup.current(st, st.setupSnap)
    return false, 'The table\'s setup isn\'t finished. '..(cur and cur.text or '')
  end
  local problems = A.check(T)
  if #problems>0 then return false, problems[1] end
  req = req or {}
  local chosen = {}
  for _,c in ipairs(A.REBELS) do chosen[c] = seat(st, c).hero end
  if type(req.heroes)=='table' then
    for colour,hero in pairs(req.heroes) do
      local s = seat(st, colour)
      if not s or s.side~='rebel' then return false, tostring(colour)..' is not a Rebel seat.' end
      if not (TX.UNITS[hero] and TX.UNITS[hero].hero) then return false, tostring(hero)..' is not a hero Buddy knows.' end
      chosen[colour] = hero
    end
  end
  -- With the mod's setup on the table, the heroes are the ones on the organisers, not those Buddy was started with.
  local fromTable = st.setupSnap and st.setupSnap.phase~='none'
  if fromTable then for _,c in ipairs(A.REBELS) do chosen[c] = seat(st, c).hero end end
  local filled = {}
  for _,c in ipairs(A.REBELS) do if seat(st, c).controller~='empty' then filled[#filled+1] = c end end
  local camp = type(req.campaign)=='table' and req.campaign or nil
  local built = st.setup and st.setup.campaign
  if built then camp = {group=built.group or (camp and camp.group)} end
  if camp and type(camp.record)=='table' then
    local heroes = camp.record.heroes or {}
    if #heroes~=#filled then return false, 'The saved campaign has '..#heroes..' heroes and '..#filled..' Rebel seats are taken: seat one for each hero.' end
    for i,c in ipairs(filled) do chosen[c] = heroes[i].id end
  end
  local heroIds, taken = {}, {}
  for _,c in ipairs(filled) do
    local hero = chosen[c]
    if not hero then return false, c..' has no hero: choose one.' end
    if taken[hero] then return false, heroName(hero)..' is chosen twice.' end
    taken[hero] = true
    heroIds[#heroIds+1] = hero
  end
  if #heroIds<2 or #heroIds>4 then return false, 'A campaign mission needs two to four heroes; '..#heroIds..' are chosen.' end
  if type(req.seed)=='number' then math.randomseed(req.seed) end
  local cs = built
  if camp and not built then
    local why = nil
    cs, why = S.begin({record=camp.record, group=camp.group, heroes=heroIds, seed=req.seed or math.random(1, 2147483646)})
    if not cs then return false, 'The campaign could not start: '..tostring(why) end
  end
  for _,c in ipairs(A.REBELS) do seat(st, c).hero = chosen[c] end
  st.cleared = nil
  st.trackers = not (req.trackers==false)
  st.campaign, st.group = cs, camp and camp.group or nil
  if cs then
    say(st, T, camp.record and ('Buddy carries on the campaign for '..tostring(camp.group)..'.') or ('A new Core campaign begins for '..tostring(camp.group or 'this group')..'.'), true)
    st.matchId = 'imperial-assault-campaign-'..tostring(math.floor(T.now()*1000))
    enterStage(st, T)
    return true
  end
  local mission = type(req.mission)=='string' and req.mission or st.mission
  return beginMission(st, T, mission)
end

-- Requests -------------------------------------------------------------------------------------------------------------
local function outcome(st, result, reason) return {result=result, reason=reason or '', revision=st.revision} end

function A.check(T)
  local P0 = IAProfile
  local problems, found, total = {}, 0, 0
  local function need(guid, what)
    total = total+1
    if T.get(guid) then found = found+1 else problems[#problems+1] = what..' ('..guid..') is not on the table.' end
  end
  need(P0.seats.Black.hand, 'Black\'s hand zone')
  need(P0.gmArea.fog, 'The games master\'s fog of war')
  -- The Imperial playmat, not the Core Set bag: the mod's own setup destroys every set's bag once the expansions are
  -- chosen (seen live on 17 November 2026), while the playmat stays.
  need(IASetup.IMPERIAL.guid, 'The Imperial playmat')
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
    if st.phase~='seating' and st.phase~='setup' then res.result, res.reason = 'rejected', 'Seats are fixed once the mission has started.'; return res end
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
  if st.phase~='playing' and st.phase~='campaign' and st.phase~='setup' then return outcome(st, 'rejected', 'No mission, campaign stage or setup is under way.') end
  if st.status~='running' then return outcome(st, 'rejected', 'Buddy is paused.') end
  if req.matchId~=st.matchId then return outcome(st, 'rejected', 'That is not the current mission.') end
  if req.revision~=st.revision then return outcome(st, 'rejected', 'The table has changed since that view.') end
  local actions = legalFor(st, colour)
  local action = nil
  for _,a in ipairs(actions) do if a.id==req.actionId then action = a end end
  if not action then return outcome(st, 'rejected', 'That is not one of '..colour..'\'s choices now.') end
  -- A Rebel Buddy's own pick carries its reason, and a proposal the seat to ask and the words to ask with.
  if seat(st, colour).side=='rebel' then
    local res = rebelResult(st, colour, actions)
    if res.id==action.id then
      action.reason = res.reason
      if res.needsConsentFrom then action.needsConsentFrom, action.prompt = res.needsConsentFrom, res.text end
    end
  end
  local result, reason = begin(st, T, colour, action)
  return outcome(st, result, reason)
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
  elseif command=='setupCore' then ok, reason = IASetup.core(st, T)
  elseif command=='options' then
    -- What Buddy was started with (--heroes, --campaign): defaults and suggestions for the mod's setup.
    IASetup.state(st).options = {heroes=type(req.heroes)=='table' and req.heroes or nil, campaign=type(req.campaign)=='table' and req.campaign or nil,
      seed=tonumber(req.seed)}
    ok = true; bump(st)
  elseif command=='continue' then
    -- The next mission's files are on the table now (the Node side sent them): carry on into it.
    if not (st.campaign and st.campaign.need) then reason = 'Nothing is waiting to be loaded.'
    else enterStage(st, T); ok = not st.campaign.need; if not ok then reason = 'The mission is still not on the table.' end end
  elseif command=='takeover' or command=='release' then
    reason = colour==A.IMPERIAL and 'Black stays Buddy\'s: the Empire\'s secrets have no private place on this table.' or 'Only Buddy seats can be taken over, and Rebel seats are chosen before the mission.'
  elseif command=='cleanup' then
    IT.clear(st, T)
    if st.board then local b = T.get(st.board); if b then pcall(function() b.destruct() end) end; st.board = nil; st.boardSig = nil end
    st.cleared = true
    ok = true; bump(st)
  elseif command=='layout' then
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
  elseif st.status=='paused' then reason = 'Buddy is paused. Resume first.'
  elseif command=='done' then ok, reason = done(st, T, colour)
  elseif command=='yes' or command=='no' then
    if controller(st, colour)~='person' then reason = tostring(colour)..' is not a person\'s seat.'
    else ok, reason = answer(st, T, colour, command=='yes') end
  elseif command=='answer' then
    -- A person's choice by its number in their list (the Buddy window's answer command).
    local n = tonumber(req.option)
    local list = controller(st, colour)=='person' and legalFor(st, colour) or {}
    local a = n and list[n]
    if not a then reason = 'No such choice for '..tostring(colour)..'.'
    elseif a.type=='consent' then ok, reason = answer(st, T, colour, a.answer=='yes')
    else local r, why = begin(st, T, colour, a); ok, reason = r~='rejected', why end
  elseif command=='fact' then
    local f = req.fact
    if not playing(st) then reason = 'No mission is being played.'
    elseif type(f)~='table' or not FACTS[f.on] then reason = 'A fact is doorOpened, destroyed, endOfRound or heroesWounded.'
    elseif f.on=='destroyed' and not st.play.s.figures[f.object] and not st.play.objects[f.object] then reason = 'There is no object called '..tostring(f.object)..'.'
    else after(st, T, P.fact(st.play, {on=f.on, door=f.door, object=f.object, round=tonumber(f.round)})); ok = true end
  else reason = 'Unknown command: '..tostring(command) end
  A.refresh(st, T)
  return outcome(st, ok and 'applied' or 'rejected', reason)
end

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
  if id=='setupcore' then
    -- A person at the table asked for it: Buddy unticks the expansions and presses the menu's Done.
    local ok, why = IASetup.core(st, T, clicker..' asked Buddy to set up a Core campaign. ')
    if not ok then say(st, T, why) end
    A.refresh(st, T)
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
    elseif action.type=='consent' then answer(st, T, colour, action.answer=='yes')
    else local r, why = begin(st, T, colour, action); if r=='rejected' then say(st, T, tostring(why)) end end
  end
  A.refresh(st, T)
end

-- A newer agent installed over this state (agent/main.lua). Kept: the seats, the mission in play, the campaign, the
-- announcements (the window's line numbers run on). Dropped: what the old code worked out (the setup's table cache,
-- the board's signature, the players' picks for this revision) and the setup's said-once guidance, so the new code says
-- the step it finds. Before any turn, A.tick checks that the table shows the mission in play (IAModMap.verify).
function A.reinstalled(st)
  st.setupCache, st.boardSig, st.blackPick, st.rebelPicks = nil, nil, nil, nil
  if st.phase=='setup' and st.setup then st.setup.told = {} end
  st.resumeCheck = true
end

function A.tick(st, T)
  if st.resumeCheck and st.status~='paused' then
    st.resumeCheck = nil
    if st.play and st.phase=='playing' and not st.play.over then IAModMap.verify(st, T, st.play) end
  end
  if st.status~='paused' then IASetup.tick(st, T) end
  if st.status~='paused' and st.play then
    -- The mod's map settling, then the mod's figures coming out one card at a time (agent/modfigures.lua).
    local settled = IAModMap.waiting(st) and IAModMap.tick(st, T)
    local figures = not IAModMap.waiting(st) and IAModFigures.tick(st, T, st.play)
    if settled or figures then IT.sync(st, T, st.play) end
  end
  if st.status~='paused' then readMove(st, T) end
  A.refresh(st, T)
end
