-- Imperial Assault: the mod's own figures on the mod's own map (docs/notes/imperial-assault-mod-features.md, A10, B1
-- to B6, C1 to C3). Only while the mission is on the mod's map (IAModMap settled, st.modPieces set).
--
-- - The heroes are the figures their sheets put out (described "Token", named for the hero), found once.
-- - Each Imperial group comes from its deployment card through the mod's Spawn(card, 'Black', false), one card at a
--   time: two cards of one name share the mod's data row, so Buddy draws one, spawns it, waits for its tokens to
--   report in the card's Details (each entry names its card), then draws the next.
-- - Buddy's rules stay the authority: it pushes health, strain, conditions and activations to the figures (IATable.sync
--   calls IAModFigures.push), and pushes 0 health for a defeat so the mod clears the figure and its bar itself.
-- - Without the mod's deployment deck or Spawn, Buddy's own pawns stand in for the Empire.
--
-- IAModFigures.tick(st, T, p)     -> true when it changed what the pieces are (IATable.sync should run)
-- IAModFigures.pending(st, id)    -> true while a figure's mod figure is on its way (no pawn for it meanwhile)
-- IAModFigures.push(st, T, p)     -> pushes Buddy's numbers to the mod's figures that changed since the last push
-- IAModFigures.owned(st, key)     -> true for a piece that is the mod's, which Buddy never renames or destroys
IAModFigures = IAModFigures or {}
local F = IAModFigures

F.GIVEUP = 8                 -- seconds: a card that hasn't given its Details or tokens by then is given up on
F.DECK = 'Imperial Deployment Cards'
F.ROW = {x=-24, z=-44, step=4.5, y=1.6} -- where Buddy lays the drawn deployment cards out, south of the map
-- The mod's condition icons, by Buddy's condition names.
F.CONDITIONS = {weakened='Weakened', stunned='Stunned', focused='Focused', hidden='Hidden', bleeding='Bleeding'}

-- Names compared as the mod and Buddy write them: no size in brackets, "Elite" wherever it stands.
function F.key(name)
  local s = string.lower(tostring(name or ''))
  s = string.gsub(s, '%b()', '')
  local elite = string.find(s, 'elite', 1, true)~=nil
  s = string.gsub(string.gsub(s, 'elite', ''), '[^%w]', '')
  return s..(elite and '+elite' or '')
end

local function state(st)
  st.modFig = st.modFig or {groups={}, heroes=false, drawn=0, pushed={}, refused={}}
  return st.modFig
end
function F.active(st) return st.modPieces~=nil and st.play~=nil end
function F.owned(st, k) return st.modOwned~=nil and st.modOwned[k]==true end

local function own(st, id, guid)
  st.pieces['figure:'..id] = guid
  st.modOwned = st.modOwned or {}
  st.modOwned['figure:'..id] = true
  st.labels['figure:'..id] = nil
end

-- A figure waits for the mod's figure while its group's card is still on its way.
function F.pending(st, id)
  if not F.active(st) then return false end
  local m = st.modFig
  if not m or m.off then return false end
  local f = st.play.s.figures[id]
  if not f or f.side~='imperial' then return false end
  local g = m.groups[f.group]
  return g==nil or (g.state~='ready' and g.state~='failed')
end

-- The heroes' figures, once: one look over the table for each hero's token.
local function findHeroes(st, T, p)
  local m = state(st)
  if m.heroes then return false end
  m.heroes = true
  local want = {}
  for _,gid in ipairs(p.s.groupOrder) do
    local g = p.s.groups[gid]
    for _,id in ipairs(g.figures) do
      local f = p.s.figures[id]
      if f.side=='rebel' and f.unit.hero then want[F.key(f.unit.name)] = id end
    end
  end
  local found = false
  for _,obj in ipairs(T.objects()) do
    local id = obj.getDescription()=='Token' and want[F.key(obj.getName())]
    if id then own(st, id, T.guid(obj)); want[F.key(obj.getName())] = nil; found = true end
  end
  return found
end

-- The deployment deck: kept by GUID once found, looked for again only if it has gone.
local function deck(st, T)
  local m = state(st)
  local d = m.deck and T.get(m.deck)
  if d then return d end
  for _,obj in ipairs(T.objects()) do
    if obj.getDescription()==F.DECK and T.isDeck(obj) then m.deck = T.guid(obj); return obj end
  end
  m.deck = nil
end

local function giveUp(st, T, why)
  local m = state(st)
  if not m.off then
    m.off = true
    IAAgent.say(st, T, why)
  end
end

-- Draws the group's card from the deck by name (face up, into Buddy's row of deployment cards).
local function draw(st, T, p, gid, g)
  local m = state(st)
  local d = deck(st, T)
  if not d or type(Spawn)~='function' then
    giveUp(st, T, 'Buddy can\'t find the mod\'s Imperial deployment cards, so it uses its own pawns for the Empire.')
    return
  end
  local f = p.s.figures[p.s.groups[gid].figures[1]]
  local want = F.key(f.unit.name)
  local at = {x=F.ROW.x+m.drawn*F.ROW.step, y=F.ROW.y, z=F.ROW.z}
  local function took(card)
    m.drawn = m.drawn+1
    m.groups[gid] = {state='drawn', card=T.guid(card), at=T.now(), name=f.unit.name}
    if not m.told then
      m.told = true
      IAAgent.say(st, T, 'The Empire\'s figures come from the mod\'s deployment cards, one card at a time; Buddy moves them onto their squares.')
    end
    return true
  end
  for _,c in ipairs(d.getObjects() or {}) do
    if F.key(c.name)==want then
      local ok, card = pcall(function() return d.takeObject({guid=c.guid, position=at, rotation={x=0, y=180, z=0}, smooth=false}) end)
      if ok and card then return took(card) end
    end
  end
  -- A card already out of the deck: after a mission the mod's Clear Map leaves the cards it used face down beside the
  -- deck, not in it. One not already standing for another group of this mission.
  local used = {}
  for _,g in pairs(m.groups) do if g.card then used[g.card] = true end end
  for _,obj in ipairs(T.objects()) do
    if T.isCard(obj) and obj.getDescription()==F.DECK and F.key(obj.getName())==want and not used[T.guid(obj)] then
      T.place(obj, at, 180, false, false)
      return took(obj)
    end
  end
  m.groups[gid] = {state='failed'}
  IAAgent.say(st, T, 'The mod has no '..f.unit.name..' card left in its deployment deck, so Buddy uses its own pawns for that group.')
  return true
end

local function details(card)
  local ok, d = pcall(function() return card.getTable('Details') end)
  return ok and type(d)=='table' and d or nil
end

-- The tokens this card's spawn has reported, in the mod's order (U1, U2, U3): only those on the table now, as a card
-- used in an earlier mission still lists the figures the mod's Clear Map took off.
local function tokensOf(T, card, guid)
  local d = details(card)
  local out = {}
  for _,e in ipairs(d and d[13] or {}) do
    if type(e)=='table' and e[2]==guid and T.get(e[1]) then out[#out+1] = {guid=e[1], prefix=tostring(e[3] or '')} end
  end
  table.sort(out, function(a, b) return (tonumber(string.match(a.prefix, 'U(%d+)$')) or 0)<(tonumber(string.match(b.prefix, 'U(%d+)$')) or 0) end)
  return out, d
end

-- Pushes 0 health to a mod figure Buddy has no use for (a defeat, or a figure the mission doesn't deploy): the mod then
-- takes it off the map and clears its bar.
local function defeat(T, guid)
  local obj = T.get(guid)
  if not obj then return end
  pcall(function()
    local h = obj.getTable('health') or {}
    obj.setTable('health', {value=0, max=h.max or 1})
    obj.call('onClickEx', {id='refresh'})
  end)
end

-- One step for the group in hand. Returns true when its figures became the mod's.
local function advance(st, T, p, gid, g)
  local card = T.get(g.card)
  if not card then g.state = 'failed'; return true end
  if g.state=='drawn' then
    if details(card) then
      local ok, why = pcall(Spawn, card, 'Black', false)
      if ok then g.state, g.at = 'spawned', T.now()
      else g.state = 'failed'; IAAgent.say(st, T, 'The mod could not spawn the '..g.name..' ('..tostring(why)..'), so Buddy uses its own pawns for that group.'); return true end
    elseif T.now()-g.at>F.GIVEUP then g.state = 'failed'; return true end
    return false
  end
  if g.state=='spawned' then
    local tokens, d = tokensOf(T, card, g.card)
    local want = (d and tonumber(d[6])) or #p.s.groups[gid].figures
    if #tokens<want and T.now()-g.at<=F.GIVEUP then return false end
    local figs = p.s.groups[gid].figures
    local n = 0
    for i,t in ipairs(tokens) do
      local f = p.s.figures[figs[i] or '']
      if f and f.alive then own(st, f.id, t.guid); n = n+1
      else defeat(T, t.guid) end
    end
    g.state = 'ready'
    return true
  end
  return false
end

function F.tick(st, T, p)
  if not F.active(st) then return false end
  local m = state(st)
  local changed = findHeroes(st, T, p)
  if m.off then return changed end
  -- The group in hand first; only when none is, the next group still to come.
  for _,gid in ipairs(p.s.groupOrder) do
    local g = m.groups[gid]
    if g and (g.state=='drawn' or g.state=='spawned') then return advance(st, T, p, gid, g) or changed end
  end
  for _,gid in ipairs(p.s.groupOrder) do
    local grp = p.s.groups[gid]
    if grp.side=='imperial' and not m.groups[gid] then
      local alive = false
      for _,id in ipairs(grp.figures) do if p.s.figures[id].alive then alive = true end end
      if alive then
        local done = draw(st, T, p, gid, grp)
        return (m.off and true) or changed or (m.groups[gid] and m.groups[gid].state=='failed') or false
      end
    end
  end
  return changed
end

-- Buddy's numbers to the mod's figures -------------------------------------------------------------------------------------
local function conditionsOf(f)
  local out = {}
  for c in pairs(f.conditions or {}) do if F.CONDITIONS[c] then out[#out+1] = F.CONDITIONS[c] end end
  table.sort(out)
  return out
end

function F.push(st, T, p)
  if not st.modOwned then return end
  local m = state(st)
  local s = p.s
  for k in pairs(st.modOwned) do
    local id = string.match(k, '^figure:(.+)$')
    local f = id and s.figures[id]
    local guid = st.pieces[k]
    local obj = guid and T.get(guid)
    if not f or not obj then
      st.modOwned[k] = nil
    else
      local health = IATactics.stat(f, 'health')
      local hero = f.unit.hero
      local endurance = hero and IATactics.stat(f, 'endurance') or 0
      local conds = conditionsOf(f)
      local sig = table.concat({tostring(f.alive), f.damage or 0, health, f.strain or 0, endurance, tostring(f.wounded), table.concat(conds, ',')}, '|')
      local last = m.pushed[id]
      if last==nil or last.sig~=sig then
        if not f.alive then
          if hero then pcall(function() obj.destruct() end) else defeat(T, guid) end
          st.pieces[k], st.modOwned[k], st.labels[k] = nil, nil, nil
          m.pushed[id] = nil
        else
          local okPush, whyPush = pcall(function()
            -- A hero newly wounded: 0 health once, so the mod turns the sheet over and marks the bar; then Buddy's numbers.
            if hero and f.wounded and not (last and last.wounded) then
              obj.setTable('health', {value=0, max=health})
              obj.call('onClickEx', {id='refresh'})
            end
            obj.setTable('health', {value=math.max(0, health-(f.damage or 0)), max=health})
            if hero then obj.setTable('Strain', {value=f.strain or 0, max=endurance}) end
            obj.call('onClickEx', {id='refresh'})
            local had = {}
            for _,c in ipairs(last and last.conds or {}) do had[c] = true end
            local now = {}
            for _,c in ipairs(conds) do now[c] = true; if not had[c] then obj.call('addstat', c) end end
            for c in pairs(had) do if not now[c] then obj.call('onClickEx', {id=c}) end end
          end)
          -- A push the mod's figure refuses is said once for that figure (the overnight run's Under Siege showed the
          -- heroes' bars still full, with nothing said).
          if not okPush and not m.refused[id] then
            m.refused[id] = true
            IAAgent.say(st, T, 'Buddy could not update '..IAPlay.figureName(p, id)..'\'s health or conditions on the mod\'s figure ('..tostring(whyPush)..').')
          end
          m.pushed[id] = {sig=sig, conds=conds, wounded=f.wounded}
        end
      end
    end
  end
  F.pushActivations(st, T, p)
end

-- Each group's activation icon in the mod's bars: exhausted once the group has used its activations this round.
function F.pushActivations(st, T, p)
  if type(toggleAT)~='function' or not (UI and UI.getAttribute) then return end
  local m = state(st)
  m.shown = m.shown or {}
  local s = p.s
  for _,gid in ipairs(s.groupOrder) do
    local g = s.groups[gid]
    local want = (g.used or 0)>=(g.activations or 1) and 'Activation_End' or 'Activation_Start'
    if m.shown[gid]~=want then
      local bar = nil
      for _,id in ipairs(g.figures) do
        local guid = not bar and F.owned(st, 'figure:'..id) and st.pieces['figure:'..id]
        local obj = guid and T.get(guid)
        if obj then
          local ok, prefix = pcall(function() return obj.call('getPrefix') end)
          bar = ok and type(prefix)=='string' and string.match(prefix, '^(%u%d+)') or nil
        end
      end
      if bar then
        local okImage, image = pcall(UI.getAttribute, bar..'_AT', 'image')
        if okImage and image and image~=want then pcall(toggleAT, IATable.BLACK, '-1', bar..'_AT') end
        m.shown[gid] = want
      end
    end
  end
end

-- After the round moves on, the mod's flipATs has readied every icon: Buddy's record of them starts again.
function F.readied(st) if st.modFig then st.modFig.shown = {} end end

-- Forget everything at the end of a mission (the mod's figures stay for its Clear Map).
function F.clear(st)
  st.modFig, st.modOwned = nil, nil
end
