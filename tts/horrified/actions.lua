-- Horrified legal actions for one Hero, built from the rules state (pure Lua, no TTS calls). Each action has a
-- type, a label for buttons and chat, the call to make on the rules (rules = {act=...} or {perk=index, args=...}),
-- and consentHero when another Hero's player must agree first. Every candidate is checked with the rules before it
-- is offered, so the list holds only moves the rules allow now.
HorrifiedActions = {}
local A = HorrifiedActions
local H = Horrified

local function data() return HorrifiedData end
local HERO_NAMES = {archaeologist='the Archaeologist', courier='the Courier', explorer='the Explorer', inspector='the Inspector',
  mayor='the Mayor', professor='the Professor', scientist='the Scientist'}
local MONSTER_NAMES = {dracula='Dracula', mummy='the Mummy', frankenstein='Frankenstein', bride='the Bride', creature='the Creature',
  wolfman='the Wolf Man', invisibleman='the Invisible Man'}
A.HERO_NAMES, A.MONSTER_NAMES = HERO_NAMES, MONSTER_NAMES
function A.heroName(s, i) return HERO_NAMES[s.heroes[i].id] or s.heroes[i].id end
function A.monsterName(name) return MONSTER_NAMES[name] or name end
local function the(space)
  local sp = HorrifiedData.board.spaces[space]
  if sp and (sp.kind=='street' or sp.kind=='bridge') then return 'the '..space end
  if space=='Lagoon' or space=='River' or space=='Waterfront' then return 'the '..space end
  return 'the '..space
end
A.the = the
local function itemName(s, id) return s.items[id].name end
local function itemList(s, ids)
  local names = {}
  for i,id in ipairs(ids) do names[i] = itemName(s, id) end
  if #names<=1 then return names[1] or 'nothing' end
  return table.concat(names, ', ', 1, #names-1)..' and '..names[#names]
end
A.itemList = itemList
local function names(list)
  if #list<=1 then return list[1] or '' end
  return table.concat(list, ', ', 1, #list-1)..' and '..list[#list]
end

-- Board helpers.
local function land(space) local sp = HorrifiedData.board.spaces[space]; return sp and sp.kind~='water' end
local function neighbours(s, space)
  local out = {}
  local d = H.distances(s, space, false)
  for n,steps in pairs(d) do if steps==1 then out[#out+1] = n end end
  table.sort(out)
  return out
end
local function within(s, space, steps, water)
  local out = {}
  for n,d in pairs(H.distances(s, space, water)) do if d>=1 and d<=steps then out[#out+1] = n end end
  table.sort(out)
  return out
end
-- One shortest route from a space to another, as the list of spaces after the start.
function A.route(s, from, to, water)
  if from==to then return {} end
  local dist = H.distances(s, to, water)
  if dist[from]==nil then return nil end
  local path, at = {}, from
  while at~=to do
    local best = nil
    for _,n in ipairs(within(s, at, 1, water)) do if dist[n]==dist[at]-1 and (best==nil or n<best) then best = n end end
    if not best then return nil end
    path[#path+1] = best; at = best
  end
  return path
end
local function villagersAt(s, space)
  local out = {}
  for name,at in pairs(s.villagers) do if at==space then out[#out+1] = name end end
  table.sort(out)
  return out
end
local function heroesAt(s, space, except)
  local out = {}
  for i,h in ipairs(s.heroes) do if h.space==space and i~=except then out[#out+1] = i end end
  return out
end
local function allSpaces(s, waterToo)
  local out = {}
  for name,sp in pairs(s.board.spaces) do if waterToo or sp.kind~='water' then out[#out+1] = name end end
  table.sort(out)
  return out
end

-- Item sets: the smallest groups of one colour that reach a target (no Item could be dropped), weakest first.
local function strengthOf(s, hero, id)
  local base = s.items[id].strength
  if base==nil then return nil end
  local hd = data().heroes[s.heroes[hero].id]
  return base + ((hd and hd.passive=='plus-one') and 1 or 0)
end
local function minimalSets(s, hero, colour, need, limit)
  local pool = {}
  for _,id in ipairs(s.heroes[hero].items) do
    if s.items[id].colour==colour and strengthOf(s, hero, id) then pool[#pool+1] = id end
  end
  table.sort(pool, function(a,b) return strengthOf(s, hero, a)<strengthOf(s, hero, b) end)
  local out, seen = {}, {}
  local function sum(set) local t = 0 for _,id in ipairs(set) do t = t+strengthOf(s, hero, id) end return t end
  local function walk(start, set)
    if #out>=(limit or 8) then return end
    local total = sum(set)
    if total>=need then
      for _,id in ipairs(set) do if total-strengthOf(s, hero, id)>=need then return end end
      local key = {} for i,id in ipairs(set) do key[i] = s.items[id].name..strengthOf(s, hero, id) end
      table.sort(key); local k = table.concat(key, '|')
      if not seen[k] then seen[k] = true; local copy = {} for i,id in ipairs(set) do copy[i] = id end out[#out+1] = copy end
      return
    end
    for i=start,#pool do set[#set+1] = pool[i]; walk(i+1, set); set[#set] = nil end
  end
  walk(1, {})
  return out
end
-- One Item of each kind of strength and colour, the weakest of any duplicates.
local function distinctItems(s, hero, keep)
  local out, seen = {}, {}
  for _,id in ipairs(s.heroes[hero].items) do
    local it = s.items[id]
    local key = it.colour..':'..tostring(it.strength)..':'..it.name
    if keep(it, id) and not seen[key] then seen[key] = true; out[#out+1] = id end
  end
  return out
end

-- The Mummy's tablet: the best scarab moves for a given number of moves (most scarabs face up on their own spots).
function A.scarabMoves(s, n)
  local spots, grooves = data().tablet.spots, data().tablet.grooves
  local function key(t) local parts = {} for _,sp in ipairs(spots) do local sc = t[sp]; parts[#parts+1] = sc and (sc.n..(sc.up and 'u' or 'd')) or '-' end return table.concat(parts, ',') end
  local function score(t) local k = 0 for i=1,6 do local sc = t[tostring(i)]; if sc and sc.n==i and sc.up then k = k+1 end end return k end
  local function copyT(t) local c = {} for sp,sc in pairs(t) do c[sp] = {n=sc.n, up=sc.up} end return c end
  local start = copyT(s.tablet)
  local best, bestMoves = score(start), {}
  local frontier, seen = {{t=start, moves={}}}, {[key(start)]=true}
  for _=1,n do
    local nextFrontier = {}
    for _,node in ipairs(frontier) do
      local options = {}
      for _,sp in ipairs(spots) do local sc = node.t[sp]; if sc and not sc.up then options[#options+1] = {flip=sp} end end
      for _,g in ipairs(grooves) do
        for _,dir in ipairs({{g[1],g[2]},{g[2],g[1]}}) do
          local sc = node.t[dir[1]]
          if sc and sc.up and not node.t[dir[2]] then options[#options+1] = {slide={dir[1], dir[2]}} end
        end
      end
      for _,mv in ipairs(options) do
        local t = copyT(node.t)
        if mv.flip then t[mv.flip].up = true else t[mv.slide[2]] = t[mv.slide[1]]; t[mv.slide[1]] = nil end
        local k = key(t)
        if not seen[k] then
          seen[k] = true
          local moves = {} for i,m in ipairs(node.moves) do moves[i] = m end moves[#moves+1] = mv
          local sc = score(t)
          if sc>best then best = sc; bestMoves = moves end
          nextFrontier[#nextFrontier+1] = {t=t, moves=moves}
        end
      end
    end
    frontier = nextFrontier
    if #frontier>4000 then break end
  end
  return bestMoves, best
end

-- Candidate actions --------------------------------------------------------------------------------------------
local function heroActions(s, i, add)
  local hero = s.heroes[i]
  local here = hero.space
  if not here then return end
  local with = villagersAt(s, here)
  for _,n in ipairs(neighbours(s, here)) do
    if land(n) then
      add({type='move', to=n, label='Move to '..the(n)}, {type='move', to=n})
      if #with>0 then add({type='move', to=n, with=with, label='Move to '..the(n)..' with '..names(with)}, {type='move', to=n, with=with}) end
    end
  end
  for _,v in ipairs(with) do
    for _,n in ipairs(neighbours(s, here)) do if land(n) then add({type='guide', villager=v, to=n, label='Guide '..v..' to '..the(n)}, {type='guide', villager=v, to=n}) end end
  end
  for _,n in ipairs(neighbours(s, here)) do
    for _,v in ipairs(villagersAt(s, n)) do add({type='guide', villager=v, to=here, label='Guide '..v..' here from '..the(n)}, {type='guide', villager=v, to=here}) end
  end
  local items = s.at[here] or {}
  if #items>0 then add({type='pickup', items=items, label='Pick up '..itemList(s, items)}, {type='pickup'}) end
  for _,j in ipairs(heroesAt(s, here, i)) do
    for _,id in ipairs(hero.items) do add({type='share', from=i, to=j, items={id}, label='Give the '..itemName(s, id)..' to '..A.heroName(s, j)}, {type='share', from=i, to=j, items={id}}) end
    for _,id in ipairs(s.heroes[j].items) do add({type='share', from=j, to=i, items={id}, label='Take the '..itemName(s, id)..' from '..A.heroName(s, j)}, {type='share', from=j, to=i, items={id}}) end
    if hero.cure then add({type='share', from=i, to=j, cure=true, label='Give the Cure to '..A.heroName(s, j)}, {type='share', from=i, to=j, cure=true}) end
    if s.heroes[j].cure then add({type='share', from=j, to=i, cure=true, label='Take the Cure from '..A.heroName(s, j)}, {type='share', from=j, to=i, cure=true}) end
  end
  -- Advance.
  if s.coffins[here] then
    for _,set in ipairs(minimalSets(s, i, 'red', 6)) do add({type='advance', monster='dracula', items=set, label='Smash the coffin here with '..itemList(s, set)}, {type='advance', monster='dracula', items=set}) end
  end
  if here=='Museum' then
    for _,id in ipairs(distinctItems(s, i, function(it) return it.colour=='yellow' and it.strength end)) do
      local moves, score = A.scarabMoves(s, strengthOf(s, i, id))
      add({type='advance', monster='mummy', items={id}, moves=moves, label='Work on the tablet with the '..itemName(s, id)..' ('..#moves..' moves, '..score..' of 6 in place)'}, {type='advance', monster='mummy', item=id, moves=moves})
    end
  end
  for _,who in ipairs({'frankenstein','bride'}) do
    local m = s.monsters[who]
    if m and not m.defeated and m.space==here then
      local colour = who=='frankenstein' and 'yellow' or 'blue'
      for _,id in ipairs(distinctItems(s, i, function(it) return it.colour==colour and it.strength end)) do
        local n = strengthOf(s, i, id)
        add({type='advance', monster=who, items={id}, label='Teach '..A.monsterName(who)..' with the '..itemName(s, id)}, {type='advance', monster=who, item=id})
        for _,dest in ipairs(within(s, here, n, false)) do
          local path = A.route(s, here, dest, false)
          if path and #path<=n then add({type='advance', monster=who, items={id}, path=path, to=dest, label='Teach '..A.monsterName(who)..' with the '..itemName(s, id)..' and lead them to '..the(dest)}, {type='advance', monster=who, item=id, path=path}) end
        end
      end
    end
  end
  if here=='Camp' then
    for _,id in ipairs(distinctItems(s, i, function(it) return true end)) do add({type='advance', monster='creature', items={id}, label='Move the boat with the '..itemName(s, id)}, {type='advance', monster='creature', item=id}) end
  end
  if here=='Laboratory' then
    for _,id in ipairs(distinctItems(s, i, function(it) return it.colour=='blue' and it.strength end)) do add({type='advance', monster='wolfman', items={id}, label='Add the '..itemName(s, id)..' to the cure'}, {type='advance', monster='wolfman', item=id}) end
  end
  if here=='Precinct' then
    local byPlace = {}
    for _,id in ipairs(hero.items) do local p = s.items[id].place; if not byPlace[p] then byPlace[p] = true; add({type='advance', monster='invisibleman', items={id}, label='Hand in the '..itemName(s, id)..' as evidence'}, {type='advance', monster='invisibleman', item=id}) end end
  end
  -- Defeat.
  local need = {dracula={'yellow',6}, mummy={'red',9}, invisibleman={'red',9}, wolfman={'red',6}}
  for name,m in pairs(s.monsters) do
    if not m.defeated and m.space==here then
      local n = need[name]
      if n then for _,set in ipairs(minimalSets(s, i, n[1], n[2])) do add({type='defeat', monster=name, items=set, label='Defeat '..A.monsterName(name)..' with '..itemList(s, set)}, {type='defeat', monster=name, items=set}) end end
      if name=='creature' then
        local pick = {}
        for _,colour in ipairs({'red','blue','yellow'}) do
          for _,id in ipairs(hero.items) do if s.items[id].colour==colour then pick[#pick+1] = id; break end end
        end
        if #pick==3 then add({type='defeat', monster='creature', items=pick, label='Drive the Creature away with '..itemList(s, pick)}, {type='defeat', monster='creature', items=pick}) end
      end
    end
  end
  -- Special actions.
  local special = data().heroes[hero.id].special
  if special=='pickup-adjacent' then
    for _,n in ipairs(neighbours(s, here)) do local l = s.at[n] or {}; if #l>0 then add({type='special', from=n, label='Pick up '..itemList(s, l)..' from '..the(n)}, {type='special', from=n}) end end
  elseif special=='join-hero' then
    local done = {}
    for j,h in ipairs(s.heroes) do if j~=i and h.space and not done[h.space] then done[h.space] = true; add({type='special', to=h.space, label='Join '..A.heroName(s, j)..' at '..the(h.space)}, {type='special', to=h.space}) end end
  elseif special=='go-anywhere' then
    for _,sp in ipairs(allSpaces(s, false)) do if sp~=here then add({type='special', to=sp, label='Go to '..the(sp)}, {type='special', to=sp}) end end
  elseif special=='go-to-monster' then
    for name,m in pairs(s.monsters) do if not m.defeated and m.space and m.space~=here and land(m.space) then add({type='special', to=m.space, label='Go to '..A.monsterName(name)..' at '..the(m.space)}, {type='special', to=m.space}) end end
  elseif special=='nudge' then
    for name,at in pairs(s.villagers) do for _,n in ipairs(neighbours(s, at)) do if land(n) then add({type='special', villager=name, to=n, label='Send '..name..' to '..the(n)}, {type='special', villager=name, to=n}) end end end
    for j,h in ipairs(s.heroes) do
      if h.space then for _,n in ipairs(neighbours(s, h.space)) do if land(n) then add({type='special', hero=j, to=n, label='Send '..A.heroName(s, j)..' to '..the(n)}, {type='special', hero=j, to=n}) end end end
    end
  end
  add({type='end', label='End my Hero Phase'}, {type='end'})
end

local function perkActions(s, i, add)
  local hero = s.heroes[i]
  local seen = {}
  local movedAnyMonster = false -- the six Monster Perks share their "move any Monster 3" choices: offered once
  for index,card in ipairs(hero.perks) do
    local key = H.perkOf(card)
    if key and not seen[key] then
      seen[key] = true
      -- fields: where the Perk sends someone (to, path) and who (hero, monster, heroes, from), so a player needn't
      -- read the label. The Perk's text is in the Hero's Perk list, not repeated on each choice.
      local function offer(args, label, fields)
        local action = {type='perk', card=card, perk=key, label=label}
        for k,v in pairs(fields or {}) do action[k] = v end
        add(action, {perk=index, args=args})
      end
      if key=='dawn' then offer({}, 'Play the dawn Perk: no Monster Phase next, 2 Items now')
      elseif key=='night' then offer({}, 'Play the Perk for 2 more actions')
      elseif key=='overstock' then offer({}, 'Play the Perk that brings out an Item per player')
      elseif key=='taxi' then
        for j,h in ipairs(s.heroes) do for _,sp in ipairs(allSpaces(s, false)) do if h.space and sp~=h.space then offer({hero=j, to=sp}, 'Taxi '..A.heroName(s, j)..' to '..the(sp), {hero=j, to=sp}) end end end
      elseif key=='rush' then
        for j,h in ipairs(s.heroes) do if h.space then for _,dest in ipairs(within(s, h.space, 4, false)) do local path = A.route(s, h.space, dest, false); offer({hero=j, path=path}, 'Rush '..A.heroName(s, j)..' to '..the(dest), {hero=j, to=dest, path=path}) end end end
      elseif key=='hurry' then
        if hero.space then for _,dest in ipairs(within(s, hero.space, 2, false)) do local path = A.route(s, hero.space, dest, false); offer({paths={[i]=path}}, 'Hurry: '..A.heroName(s, i)..' goes to '..the(dest), {hero=i, to=dest, path=path}) end end
      elseif key=='delivery' then
        for j=1,#s.heroes do
          if j~=i and #hero.items>0 then offer({from=i, to=j, items=hero.items}, 'Deliver all my Items to '..A.heroName(s, j), {fromHero=i, toHero=j, items=hero.items}) end
          if j~=i and #s.heroes[j].items>0 then offer({from=j, to=i, items=s.heroes[j].items}, 'Have '..A.heroName(s, j)..' deliver their Items to me', {fromHero=j, toHero=i, items=s.heroes[j].items}) end
        end
      elseif key=='gather' then
        local done = {}
        for _,h in ipairs(s.heroes) do
          if h.space and not done[h.space] then
            done[h.space] = true
            local everyone = {} for j,other in ipairs(s.heroes) do if other.space~=h.space then everyone[#everyone+1] = j end end
            if #everyone>0 then offer({space=h.space, heroes=everyone}, 'Gather every Hero at '..the(h.space), {to=h.space, heroes=everyone}) end
            if hero.space~=h.space then offer({space=h.space, heroes={i}}, 'Gather: go to '..the(h.space), {to=h.space, heroes={i}}) end
          end
        end
      elseif key=='repel' then
        for name,m in pairs(s.monsters) do
          if not m.defeated and m.space then for _,dest in ipairs(within(s, m.space, 2, name=='creature')) do local path = A.route(s, m.space, dest, name=='creature'); offer({paths={[name]=path}}, 'Repel '..A.monsterName(name)..' to '..the(dest), {monster=name, to=dest, path=path}) end end
        end
      else
        local p = data().perks[key]
        local who = {p.monster}
        if p.alsoBride then who[2] = 'bride' end
        for _,name in ipairs(who) do
          local m = s.monsters[name]
          if m and not m.defeated then for _,sp in ipairs(allSpaces(s, name=='creature')) do if sp~=m.space then offer({place=sp, who=p.alsoBride and name or nil}, 'Put '..A.monsterName(name)..' at '..the(sp), {monster=name, place=sp, to=sp}) end end end
        end
        if not movedAnyMonster then
          movedAnyMonster = true
          for name,m in pairs(s.monsters) do
            if not m.defeated and m.space then for _,dest in ipairs(within(s, m.space, 3, name=='creature')) do local path = A.route(s, m.space, dest, name=='creature'); offer({move=name, path=path}, 'Move '..A.monsterName(name)..' to '..the(dest), {monster=name, to=dest, path=path}) end end
          end
        end
      end
    end
  end
end

-- The legal actions for Hero i right now: its own turn's actions when it is the current Hero with actions left,
-- and its Perks whenever it is a Hero Phase.
function A.legal(s, i, opts)
  opts = opts or {}
  local out = {}
  if s.phase~='hero' or not s.heroes[i] then return out end
  local function add(action, rules)
    local ok, why, consent = nil, nil, nil
    if rules.perk then
      local others = nil
      others, why = H.checkPerk(s, i, rules.perk, rules.args)
      ok = others~=nil
      consent = others and others[1]
    else
      -- Checked as if the other player had agreed; whether they must is asked separately.
      local probe = {}
      for k,v in pairs(rules) do probe[k] = v end
      probe.consent = true
      ok, why = H.check(s, probe)
      consent = ok and H.consentFrom(s, rules) or nil
    end
    if ok then
      action.rules = rules
      action.consentHero = consent
      out[#out+1] = action
    end
  end
  if i==s.turn then heroActions(s, i, add) end
  if not opts.noPerks then perkActions(s, i, add) end
  return out
end

-- Does a legal action, with consent already given where it was needed. Returns ok, reason.
function A.apply(s, i, action)
  local r = action.rules
  if r.perk then
    local args = {}
    for k,v in pairs(r.args or {}) do args[k] = v end
    args.consent = true
    return H.playPerk(s, i, r.perk, args)
  end
  local a = {}
  for k,v in pairs(r) do a[k] = v end
  a.consent = true
  return H.act(s, a)
end
