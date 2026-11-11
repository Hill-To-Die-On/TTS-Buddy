-- Horrified with no Tabletop Simulator, for the benchmark and the fake version 2 agent (test/bench, never part of the
-- table agent). It wraps the real rules logic (tts/horrified/rules.lua) and gives the views of protocol version 2
-- (docs/multi-seat.md): one public view for everyone, and for each seat the public view plus that seat's legal
-- actions. Everything in Horrified is public apart from the order of the decks and what is left in the item bag,
-- so neither view shows those.
--
-- Legal actions are listed from the rules (H.act and H.playPerk check every one again before it applies). A list
-- belongs to one revision: an action ID is "<revision>:<n>", and an ID from an older revision is refused as stale.
-- Actions that move another player's Hero or take their Items carry needsConsentFrom (that seat's colour) and only
-- apply with that player's yes. The Monster Phase runs by itself with seeded dice; the choices it leaves to the
-- current player follow a fixed, sensible policy (blockFromTerror decides when a Hero spends Items to block hits).
HorrifiedBench = {}
local B = HorrifiedBench
local H, D, J = Horrified, HorrifiedData, Workshop.json

local function list(t) local out = J.array({}) for i,v in ipairs(t or {}) do out[i] = v end return out end
local function sortedKeys(t) local out = {} for k in pairs(t) do out[#out+1] = k end table.sort(out, function(a,b) return tostring(a)<tostring(b) end) return out end
local function indexOf(t, v) for i,x in ipairs(t) do if x==v then return i end end return nil end
local function copy(v, skip) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = (k==skip) and x or copy(x) end return out end
local function inGame(s, name) local m = s.monsters[name]; return m ~= nil and not m.defeated end
local function isWater(s, space) return s.board.spaces[space] and s.board.spaces[space].kind=='water' end

-- A made-up bag of 60 Items: the colours and strengths of most of the real tokens aren't known yet (data.lua says
-- 29 of 39 kinds are unseen), so the benchmark uses an even spread. Its results are only a guide until then.
local STRENGTHS = {1, 2, 2, 3, 3, 4, 4, 5, 2, 6}
local function madeUpItems()
  local places = {}
  for _,name in ipairs(sortedKeys(D.board.spaces)) do if D.board.spaces[name].kind=='place' then places[#places+1] = name end end
  local out = {}
  for i=1,60 do
    out[i] = {name='Item '..i, colour=({'red','blue','yellow'})[(i-1)%3+1], strength=STRENGTHS[(i-1)%#STRENGTHS+1], place=places[(i*7)%#places+1]}
  end
  return out
end

-- config: {seed, seats = [{colour, hero, controller}], monsters = [...], blockFromTerror}
function B.new(configJson)
  local c = J.decode(configJson)
  local heroes = {}
  for i,seat in ipairs(c.seats) do heroes[i] = seat.hero end
  -- Tests may set up a position: where pieces stand (at), Items on the board or with Heroes, and the decks.
  local heroItems = nil
  if c.heroItems then heroItems = {} for i,specs in ipairs(c.heroItems) do heroItems[i] = specs end end
  local s = H.new{heroes=heroes, monsters=c.monsters, seed=c.seed, items=c.items or madeUpItems(), at=c.at, boardItems=c.boardItems,
    heroItems=heroItems, startItems=c.startItems, monsterDeck=c.monsterDeck, perkDeck=c.perkDeck, shuffle=c.shuffle}
  B.s, B.c = s, c
  B.colours = {}
  for i,seat in ipairs(c.seats) do B.colours[i] = seat.colour end
  B.started, B.status, B.seq, B.announcements = c.started ~= false, 'running', 0, {}
  B.consent = nil
  B.matchId = 'horrified-bench-'..math.floor(c.seed or 0)
  B.cache = {}
  B.turns = 1
  B.stats = {}
  return 'ok'
end

local function seatOf(colour) return indexOf(B.colours, colour) end
local function announce(text)
  B.seq = B.seq+1
  B.announcements[#B.announcements+1] = {seq=B.seq, text=text}
  while #B.announcements>10 do table.remove(B.announcements, 1) end
end

-- Board helpers ------------------------------------------------------------------------------------------------
local function landNeighbours(s, space)
  local out = {}
  for _,p in ipairs(s.board.paths) do
    if p[1]==space then out[#out+1] = p[2] elseif p[2]==space then out[#out+1] = p[1] end
  end
  table.sort(out)
  return out
end
local function villagersAt(s, space)
  local out = {}
  for _,name in ipairs(sortedKeys(s.villagers)) do if s.villagers[name]==space then out[#out+1] = name end end
  return out
end
-- A shortest land route from one space to another, as the list of spaces after the start.
local function route(s, from, to)
  if from==to then return {} end
  local prev, queue, seen = {}, {from}, {[from]=true}
  while #queue>0 do
    local at = table.remove(queue, 1)
    for _,n in ipairs(landNeighbours(s, at)) do
      if not seen[n] and not isWater(s, n) then
        seen[n] = true; prev[n] = at; queue[#queue+1] = n
        if n==to then
          local path, step = {}, to
          while step~=from do table.insert(path, 1, step); step = prev[step] end
          return path
        end
      end
    end
  end
  return nil
end
local function peopleSpaces(s)
  local out = {}
  for _,h in ipairs(s.heroes) do if h.space then out[#out+1] = h.space end end
  for _,name in ipairs(sortedKeys(s.villagers)) do out[#out+1] = s.villagers[name] end
  return out
end
local function nearestPerson(s, space)
  local best = 99
  local dist = H.distances(s, space, false)
  for _,p in ipairs(peopleSpaces(s)) do if dist[p] and dist[p]<best then best = dist[p] end end
  return best
end

-- Items --------------------------------------------------------------------------------------------------------
local function itemsOf(s, i, colour)
  local out = {}
  for _,id in ipairs(s.heroes[i].items) do if colour==nil or s.items[id].colour==colour then out[#out+1] = id end end
  table.sort(out, function(a,b) return (s.items[a].strength or 0)<(s.items[b].strength or 0) or ((s.items[a].strength or 0)==(s.items[b].strength or 0) and a<b) end)
  return out
end
local function strengthOf(s, i, id)
  local base = s.items[id].strength or 0
  return base + ((D.heroes[s.heroes[i].id].passive=='plus-one') and 1 or 0)
end
-- The smallest set of one colour's Items worth at least need (fewest points over, then fewest Items).
local function cheapest(s, i, colour, need)
  local pool = itemsOf(s, i, colour)
  local best, bestSum = nil, nil
  local n = #pool
  if n>10 then n = 10 end
  for mask=1,(1<<n)-1 do
    local sum, set = 0, {}
    for k=1,n do if mask & (1<<(k-1)) ~= 0 then sum = sum+strengthOf(s, i, pool[k]); set[#set+1] = pool[k] end end
    if sum>=need and (best==nil or sum<bestSum or (sum==bestSum and #set<#best)) then best, bestSum = set, sum end
  end
  return best
end

-- The Mummy's tablet: the best scarab moves within n, by a short search. A spot is right when scarab k is face up
-- on spot k.
local SPOTS = {'1','2','3','4','5','6','centre'}
local function tabletScore(t)
  local score = 0
  for k=1,6 do local sc = t[tostring(k)]; if sc and sc.n==k and sc.up then score = score+1 end end
  return score
end
local function tabletMoves(t)
  local out = {}
  for _,spot in ipairs(SPOTS) do
    local sc = t[spot]
    if sc and not sc.up then out[#out+1] = {flip=spot} end
    if sc and sc.up then
      for _,g in ipairs(D.tablet.grooves) do
        local to = (g[1]==spot and g[2]) or (g[2]==spot and g[1]) or nil
        if to and not t[to] then out[#out+1] = {slide={spot, to}} end
      end
    end
  end
  return out
end
local function applyMove(t, mv)
  local c = copy(t)
  if mv.flip then c[mv.flip].up = true else c[mv.slide[2]] = c[mv.slide[1]]; c[mv.slide[1]] = nil end
  return c
end
local function bestTablet(t, depth)
  local bestScore, bestMoves = tabletScore(t), {}
  local function search(state, moves, left)
    local score = tabletScore(state)
    if score>bestScore or (score==bestScore and #moves<#bestMoves) then bestScore, bestMoves = score, copy(moves) end
    if left==0 or score==6 then return end
    for _,mv in ipairs(tabletMoves(state)) do
      moves[#moves+1] = mv
      search(applyMove(state, mv), moves, left-1)
      moves[#moves] = nil
    end
  end
  search(t, {}, math.min(depth, 4))
  return bestMoves, bestScore
end

-- Trying an action on a copy of the state tells whether the rules accept it.
local function accepted(s, fn)
  local c = copy(s, 'board')
  local ok = fn(c)
  return ok == true
end

-- Legal actions ------------------------------------------------------------------------------------------------
local function heroActions(s, i, out)
  local hero, colour = s.heroes[i], B.colours[i]
  if not hero.space or s.actions<=0 then out[#out+1] = {type='end', call={type='end'}}; return end
  local here = villagersAt(s, hero.space)
  for _,n in ipairs(landNeighbours(s, hero.space)) do
    if not isWater(s, n) then
      out[#out+1] = {type='move', to=n, with=list({}), call={type='move', to=n}}
      if #here>0 then out[#out+1] = {type='move', to=n, with=list(here), call={type='move', to=n, with=here}} end
    end
  end
  for _,v in ipairs(here) do
    for _,n in ipairs(landNeighbours(s, hero.space)) do
      if not isWater(s, n) then out[#out+1] = {type='guide', villager=v, to=n, call={type='guide', villager=v, to=n}} end
    end
  end
  for _,n in ipairs(landNeighbours(s, hero.space)) do
    for _,v in ipairs(villagersAt(s, n)) do out[#out+1] = {type='guide', villager=v, to=hero.space, call={type='guide', villager=v, to=hero.space}} end
  end
  local items = s.at[hero.space] or {}
  if #items>0 then out[#out+1] = {type='pickup', items=list(copy(items)), call={type='pickup'}} end
  for j,other in ipairs(s.heroes) do
    if j~=i and other.space==hero.space then
      for _,id in ipairs(hero.items) do out[#out+1] = {type='share', from=colour, to=B.colours[j], items=list({id}), call={type='share', from=i, to=j, items={id}}} end
      for _,id in ipairs(other.items) do
        out[#out+1] = {type='share', from=B.colours[j], to=colour, items=list({id}), needsConsentFrom=B.colours[j], call={type='share', from=j, to=i, items={id}}}
      end
      if hero.cure then out[#out+1] = {type='share', from=colour, to=B.colours[j], items=list({}), cure=true, call={type='share', from=i, to=j, cure=true}} end
    end
  end
  -- Advance and defeat, each checked on a copy.
  local tries = {}
  local function try(entry) if accepted(s, function(c) return H.act(c, entry.call) end) then out[#out+1] = entry end end
  if inGame(s, 'dracula') and s.coffins[hero.space] then
    local set = cheapest(s, i, 'red', 6)
    if set then tries[#tries+1] = {type='advance', monster='dracula', items=list(set), call={type='advance', monster='dracula', items=set}} end
  end
  if inGame(s, 'mummy') and hero.space=='Museum' then
    for _,id in ipairs(itemsOf(s, i, 'yellow')) do
      local moves, score = bestTablet(s.tablet, strengthOf(s, i, id))
      if #moves>0 then tries[#tries+1] = {type='advance', monster='mummy', items=list({id}), moves=list(moves), call={type='advance', monster='mummy', item=id, moves=moves}} end
    end
  end
  for _,pair in ipairs({{'frankenstein','yellow','bride'}, {'bride','blue','frankenstein'}}) do
    local name, colourNeeded, partner = pair[1], pair[2], pair[3]
    if inGame(s, name) and s.monsters[name].space==hero.space then
      for _,id in ipairs(itemsOf(s, i, colourNeeded)) do
        tries[#tries+1] = {type='advance', monster=name, items=list({id}), call={type='advance', monster=name, item=id}}
        local toward = inGame(s, partner) and route(s, s.monsters[name].space, s.monsters[partner].space)
        if toward and #toward>0 then
          local steps = {}
          for k=1,math.min(#toward, strengthOf(s, i, id)) do steps[k] = toward[k] end
          tries[#tries+1] = {type='advance', monster=name, items=list({id}), path=list(steps), call={type='advance', monster=name, item=id, path=steps}}
        end
      end
    end
  end
  if inGame(s, 'creature') and hero.space=='Camp' then
    local seen = {}
    for _,id in ipairs(itemsOf(s, i)) do
      local colourHere = s.items[id].colour
      if not seen[colourHere] then seen[colourHere] = true; tries[#tries+1] = {type='advance', monster='creature', items=list({id}), call={type='advance', monster='creature', item=id}} end
    end
  end
  if inGame(s, 'wolfman') and hero.space=='Laboratory' then
    for _,id in ipairs(itemsOf(s, i, 'blue')) do tries[#tries+1] = {type='advance', monster='wolfman', items=list({id}), call={type='advance', monster='wolfman', item=id}} end
  end
  if inGame(s, 'invisibleman') and hero.space=='Precinct' then
    for _,id in ipairs(itemsOf(s, i)) do tries[#tries+1] = {type='advance', monster='invisibleman', items=list({id}), call={type='advance', monster='invisibleman', item=id}} end
  end
  local needs = {dracula={'yellow', 6}, mummy={'red', 9}, invisibleman={'red', 9}, wolfman={'red', 6}}
  for _,name in ipairs({'dracula','mummy','invisibleman','wolfman','creature'}) do
    if inGame(s, name) and s.monsters[name].space==hero.space then
      local set
      if name=='creature' then
        local r, b, y = itemsOf(s, i, 'red')[1], itemsOf(s, i, 'blue')[1], itemsOf(s, i, 'yellow')[1]
        if r and b and y then set = {r, b, y} end
      else set = cheapest(s, i, needs[name][1], needs[name][2]) end
      if set then tries[#tries+1] = {type='defeat', monster=name, items=list(set), call={type='defeat', monster=name, items=set}} end
    end
  end
  -- The Hero's special action.
  local special = D.heroes[hero.id].special
  if special=='pickup-adjacent' then
    for _,n in ipairs(landNeighbours(s, hero.space)) do
      if #(s.at[n] or {})>0 then tries[#tries+1] = {type='special', special=special, from=n, items=list(copy(s.at[n])), call={type='special', from=n}} end
    end
  elseif special=='join-hero' then
    for j,other in ipairs(s.heroes) do if j~=i and other.space and other.space~=hero.space then tries[#tries+1] = {type='special', special=special, to=other.space, call={type='special', to=other.space}} end end
  elseif special=='go-anywhere' then
    for _,n in ipairs(sortedKeys(s.board.spaces)) do if not isWater(s, n) and n~=hero.space then tries[#tries+1] = {type='special', special=special, to=n, call={type='special', to=n}} end end
  elseif special=='go-to-monster' then
    for _,name in ipairs(sortedKeys(s.monsters)) do
      local m = s.monsters[name]
      if inGame(s, name) and m.space and not isWater(s, m.space) and m.space~=hero.space then tries[#tries+1] = {type='special', special=special, to=m.space, call={type='special', to=m.space}} end
    end
  elseif special=='nudge' then
    for _,v in ipairs(sortedKeys(s.villagers)) do
      for _,n in ipairs(landNeighbours(s, s.villagers[v])) do
        if not isWater(s, n) then tries[#tries+1] = {type='special', special=special, villager=v, to=n, call={type='special', villager=v, to=n}} end
      end
    end
  end
  for _,entry in ipairs(tries) do try(entry) end
  out[#out+1] = {type='end', call={type='end'}}
end

-- Perks: any seat may play one in the Hero Phase. A short list of sensible uses of each.
local function perkActions(s, i, out)
  local hero, colour = s.heroes[i], B.colours[i]
  for index,card in ipairs(hero.perks) do
    local key = H.perkOf(card)
    local options = {}
    local function add(fields, call) fields.type = 'perk'; fields.perk = key; fields.card = card; fields.call = {index=index, a=call}; options[#options+1] = fields end
    if key=='dawn' or key=='night' or key=='overstock' then add({}, {})
    elseif key=='taxi' and hero.space then
      local targets = {}
      for _,name in ipairs(sortedKeys(s.villagers)) do targets[s.villagers[name]] = true end
      for _,place in ipairs({'Museum','Camp','Laboratory','Precinct'}) do targets[place] = true end
      for name,m in pairs(s.monsters) do if inGame(s, name) and m.space then targets[m.space] = true end end
      for place in pairs(s.coffins) do targets[place] = true end
      for space,ids in pairs(s.at) do if #ids>0 then targets[space] = true end end
      for _,t in ipairs(sortedKeys(targets)) do if t~=hero.space and not isWater(s, t) then add({hero=colour, to=t}, {to=t}) end end
    elseif key=='rush' and hero.space then
      local dist = H.distances(s, hero.space, false)
      for _,t in ipairs(sortedKeys(dist)) do
        if dist[t]>=2 and dist[t]<=4 then local path = route(s, hero.space, t); if path then add({hero=colour, path=list(path)}, {path=path}) end end
      end
    elseif key=='delivery' then
      for j,other in ipairs(s.heroes) do
        if j~=i then for _,id in ipairs(hero.items) do add({from=colour, to=B.colours[j], items=list({id})}, {from=i, to=j, items={id}}) end end
      end
    elseif key=='gather' then
      for j,other in ipairs(s.heroes) do
        if j~=i and other.space and hero.space and other.space~=hero.space then
          add({heroes=list({colour}), space=other.space}, {space=other.space, heroes={i}})
          add({heroes=list({B.colours[j]}), space=hero.space, needsConsentFrom=B.colours[j]}, {space=hero.space, heroes={j}})
        end
      end
    elseif key=='repel' then
      local paths, any = {}, false
      for _,name in ipairs(sortedKeys(s.monsters)) do
        if inGame(s, name) and s.monsters[name].space and name~='creature' then
          local best, bestPath = nearestPerson(s, s.monsters[name].space), nil
          for _,n in ipairs(landNeighbours(s, s.monsters[name].space)) do
            if not isWater(s, n) and nearestPerson(s, n)>best then best, bestPath = nearestPerson(s, n), {n} end
          end
          if bestPath then paths[name] = bestPath; any = true end
        end
      end
      if any then add({paths=paths}, {paths=paths}) end
    elseif D.perks[key] and D.perks[key].monster then
      local who = D.perks[key].monster
      if inGame(s, who) then
        local far, farD = nil, -1
        for _,n in ipairs(sortedKeys(s.board.spaces)) do
          if (who=='creature' or not isWater(s, n)) then local d = nearestPerson(s, n); if d>farD then far, farD = n, d end end
        end
        if far and far~=s.monsters[who].space then add({monster=who, place=far}, {place=far, who=who}) end
      end
    end
    for _,o in ipairs(options) do
      local needs = o.needsConsentFrom
      if accepted(s, function(c) return H.playPerk(c, i, o.call.index, needs and setmetatable({consent=true}, {__index=o.call.a}) or o.call.a) end) then out[#out+1] = o end
    end
  end
end

-- While a person is being asked for their yes, nobody else acts; the asking seat's list is kept for the answer.
local function legal(colour, evenWhileAsking)
  local s = B.s
  local key = s.revision..':'..colour
  if B.consent and not evenWhileAsking then return {} end
  if B.cache[key] then return B.cache[key] end
  local i = seatOf(colour)
  local out = {}
  if B.started and B.status=='running' and i and s.phase=='hero' then
    if i==s.turn then heroActions(s, i, out) end
    perkActions(s, i, out)
  end
  for n,a in ipairs(out) do a.id = s.revision..':'..n end
  B.cache[key] = out
  return out
end

-- Views --------------------------------------------------------------------------------------------------------
local function publicView()
  local s = B.s
  local seats, heroes = J.array({}), J.array({})
  for i,colour in ipairs(B.colours) do
    local c = B.c.seats[i]
    seats[i] = {colour=colour, controller=c.controller or 'buddy', hero=c.hero, team='heroes'}
    local h = s.heroes[i]
    local perks = J.array({})
    for k,card in ipairs(h.perks) do perks[k] = {card=card, perk=H.perkOf(card)} end
    heroes[i] = {seat=colour, hero=h.id, space=h.space or J.null, items=list(h.items), perks=perks, cure=h.cure==true}
  end
  local monsters, villagers, items, board = J.array({}), J.array({}), {}, {}
  for _,name in ipairs(sortedKeys(s.monsters)) do
    local m = s.monsters[name]
    monsters[#monsters+1] = {name=name, space=m.space or J.null, defeated=m.defeated==true, frenzy=s.frenzy==name}
  end
  for _,name in ipairs(sortedKeys(s.villagers)) do villagers[#villagers+1] = {name=name, space=s.villagers[name], home=D.villagers[name]} end
  local function show(id) local it = s.items[id]; items[tostring(id)] = {name=it.name, colour=it.colour, strength=it.strength or J.null, place=it.place} end
  for _,space in ipairs(sortedKeys(s.at)) do if #s.at[space]>0 then board[space] = list(s.at[space]); for _,id in ipairs(s.at[space]) do show(id) end end end
  for _,h in ipairs(s.heroes) do for _,id in ipairs(h.items) do show(id) end end
  local coffins = J.array({})
  for _,place in ipairs(sortedKeys(s.coffins)) do coffins[#coffins+1] = place end
  local tablet = {}
  for spot,sc in pairs(s.tablet or {}) do tablet[spot] = {n=sc.n, up=sc.up} end
  local cure = J.array({})
  for k=1,#(s.cureSpots or {}) do cure[k] = s.cureSpots[k] or J.null end
  local evidence = {}
  for place,id in pairs(s.evidence or {}) do evidence[place] = id end
  local over = s.phase=='won' or s.phase=='lost'
  local waiting = J.array({})
  if B.consent then waiting[1] = {seat=B.consent.to, kind='consent'}
  elseif not B.started then waiting[1] = {seat=B.colours[1], kind='start'}
  elseif not over and s.phase=='hero' then
    waiting[1] = {seat=B.colours[s.turn], kind='turn'}
    for i,h in ipairs(s.heroes) do if i~=s.turn and #h.perks>0 then waiting[#waiting+1] = {seat=B.colours[i], kind='perk'} end end
  end
  local consent = J.null
  if B.consent then consent = {id=B.consent.id, from=B.consent.from, to=B.consent.to, actionId=B.consent.actionId, answer=B.consent.answer or J.null} end
  return {
    ok=true, protocol=2, game='horrified', matchId=B.matchId, revision=s.revision,
    phase=(not B.started and 'setup') or (over and 'finished') or s.phase, status=B.status, busy=false, round=B.turns, note='',
    seats=seats, turn=(B.started and not over) and {seat=B.colours[s.turn], step=s.phase, actionsLeft=s.actions} or J.null,
    waitingFor=waiting,
    state={terror=s.terror, frenzy=s.frenzy or J.null, monsterCardsLeft=#s.monsterDeck, heroes=heroes, monsters=monsters, villagers=villagers,
      items=items, itemsAt=board, map=B.map(), coffins=coffins, smashed=s.smashed, tablet=tablet, boat=s.boat, boatLength=#D.boatPath,
      humanity=s.humanity or {}, cureSpots=cure, evidence=evidence,
      -- What the Monster mats show, which is public too.
      mats={humanityTarget={frankenstein=D.monsters.frankenstein.target, bride=D.monsters.bride.target}, evidencePlaces=list(D.evidence),
        boatPath=list(D.boatPath), cureStrengths=list(D.cureSpots), coffinPlaces=list(D.monsters.dracula.coffins)}},
    consent=consent, announcements=list(B.announcements),
    winner=(s.phase=='won' and 'heroes') or (s.phase=='lost' and 'monsters') or J.null,
    result=over and {reason=s.reason or J.null} or J.null,
  }
end

-- The board's spaces and paths are public, so every player can plan a route.
local mapCache = nil
function B.map()
  if mapCache then return mapCache end
  local spaces, paths, water = {}, J.array({}), J.array({})
  for name,sp in pairs(D.board.spaces) do spaces[name] = sp.kind end
  for i,p in ipairs(D.board.paths) do paths[i] = list({p[1], p[2]}) end
  for i,p in ipairs(D.board.waterPaths or {}) do water[i] = list({p[1], p[2]}) end
  mapCache = {spaces=spaces, paths=paths, waterPaths=water}
  return mapCache
end

local function strip(a)
  local out = {}
  for k,v in pairs(a) do if k~='call' then out[k] = v end end
  return out
end

function B.public() return J.encode(publicView()) end

function B.view(colour)
  local v = publicView()
  v.seat = colour
  v.you = {}
  local acts = J.array({})
  for n,a in ipairs(legal(colour)) do acts[n] = strip(a) end
  v.legalActions = acts
  v.decision = J.null
  return J.encode(v)
end

local function monsterChoice(kind, options, detail)
  if kind=='block' then
    local s = B.s
    return (s.terror>=(B.c.blockFromTerror or 0)) and 'block' or 'yield'
  end
  return options[1]
end

-- Counts of what happened (Villagers saved, Heroes defeated and so on), for the benchmark's record.
local function tally()
  for _,entry in ipairs(B.s.lastLog or {}) do B.stats[entry.kind] = (B.stats[entry.kind] or 0)+1 end
  B.s.lastLog = {}
end

local function afterTurn()
  local s = B.s
  if s.phase=='monster' then
    tally()
    local ok, why = H.monsterPhase(s, {choose=monsterChoice})
    tally()
    if not ok then error(why) end
    B.turns = B.turns+1
    if s.phase=='won' then announce('The Heroes won.') elseif s.phase=='lost' then announce('The Monsters won ('..tostring(s.reason)..').') end
  end
  if s.phase=='won' or s.phase=='lost' then return end
end

-- Applies one of a seat's legal actions. 'stale' for an old ID, 'rejected' for anything not on the list or for a
-- seat that isn't a Buddy's (a person plays on the table). An action that needs another player's yes returns
-- 'needs-consent' unless consent is 'yes': a Buddy's yes comes from Node, a person's from their recorded answer.
function B.act(colour, actionId, consent, asPerson)
  local s = B.s
  local i = seatOf(colour)
  if not i then return 'rejected' end
  if (B.c.seats[i].controller or 'buddy')~='buddy' and not asPerson then return 'rejected' end
  local rev = tonumber(string.match(actionId or '', '^(%d+):'))
  if rev~=s.revision then return 'stale' end
  local answered = B.consent and B.consent.from==colour and B.consent.actionId==actionId and B.consent.answer=='yes'
  if B.consent and not answered then return 'rejected' end
  local a
  for _,x in ipairs(legal(colour, true)) do if x.id==actionId then a = x end end
  if not a then return 'rejected' end
  if a.needsConsentFrom then
    local other = seatOf(a.needsConsentFrom)
    local byBuddy = other and (B.c.seats[other].controller or 'buddy')=='buddy' and consent=='yes'
    if not (answered or byBuddy or asPerson) then return 'needs-consent' end
  end
  local ok
  if a.type=='perk' then
    local call = a.call.a
    if a.needsConsentFrom then call = copy(call); call.consent = true end
    ok = H.playPerk(s, i, a.call.index, call)
  else
    local call = a.call
    if a.needsConsentFrom then call = copy(call); call.consent = true end
    ok = H.act(s, call)
  end
  if not ok then return 'rejected' end
  B.consent = nil
  B.cache = {}
  afterTurn()
  return 'applied'
end

-- A person's move, as the fake agent sees it after they play on the table: the nth of their legal actions.
function B.personAct(colour, n)
  local acts = legal(colour)
  local a = acts[n]
  if not a then return 'none' end
  return B.act(colour, a.id, 'yes', true)
end

-- Asking a person for their yes. The question shows on the table until it is answered or withdrawn.
function B.ask(from, to, actionId)
  if B.consent then return 'busy' end
  local i = seatOf(to)
  if not i or (B.c.seats[i].controller or 'buddy')~='person' then return 'rejected' end
  local found = false
  for _,x in ipairs(legal(from)) do if x.id==actionId and x.needsConsentFrom==to then found = true end end
  if not found then return 'rejected' end
  B.consent = {id=B.s.revision..':'..from..':'..to, from=from, to=to, actionId=actionId}
  announce(from..' asks '..to..' for a yes.')
  return 'applied'
end
function B.answer(to, answer)
  if not B.consent or B.consent.to~=to or B.consent.answer then return 'rejected' end
  B.consent.answer = answer=='yes' and 'yes' or 'no'
  announce(to..' said '..B.consent.answer..'.')
  return 'applied'
end
function B.withdraw(from)
  if not B.consent or B.consent.from~=from then return 'rejected' end
  B.consent = nil
  return 'applied'
end

-- Takeover and release: the seat's controller changes, nothing else.
function B.setController(colour, controller)
  local i = seatOf(colour)
  if not i then return 'rejected' end
  B.c.seats[i].controller = controller
  B.s.revision = B.s.revision+1
  B.cache = {}
  return 'applied'
end

-- Something changed on the table without a move (for the stale-decision test).
function B.touch()
  B.s.revision = B.s.revision+1
  B.cache = {}
  return 'applied'
end

function B.control(command, colour)
  if command=='start' then B.started = true
  elseif command=='pause' then B.status = 'paused'
  elseif command=='resume' then B.status = 'running'
  elseif command=='done' then
    local s = B.s
    if s.phase~='hero' or B.colours[s.turn]~=colour then return 'rejected' end
    H.act(s, {type='end'})
    B.cache = {}
    afterTurn()
  else return 'rejected' end
  B.s.revision = B.s.revision+1
  B.cache = {}
  return 'applied'
end

function B.state()
  local s = B.s
  local alive = 0
  for name in pairs(s.monsters) do if inGame(s, name) then alive = alive+1 end end
  tally()
  return J.encode({phase=s.phase, reason=s.reason or J.null, terror=s.terror, turns=B.turns, monstersLeft=alive, cardsLeft=#s.monsterDeck, events=B.stats})
end
