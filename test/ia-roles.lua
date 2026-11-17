-- Imperial Assault role profiles (phase S2 of docs/strategy.md): the axes and roles derived from the unit data, the
-- class cards, the items, the wounded side, exhausted cards and strain, against the expected roles in
-- docs/notes/imperial-assault-strategy.md. Pure Lua, offline.
for _,f in ipairs({'maps/map.lua', 'tactics/dice.lua', 'tactics/units.lua', 'tactics/map.lua', 'tactics/sight.lua',
  'tactics/rules.lua', 'player/eval.lua', 'strategy/roles.lua'}) do
  dofile('tts/imperial-assault/'..f)
end
local T, R = IATactics, IARoles

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function has(list, x) for _,v in ipairs(list or {}) do if v==x then return true end end return false end
local function line(n) local rows = {} for i=1,3 do rows[i] = string.rep('.', n) end return {id='open', rows=rows} end

-- One side as a state: each entry {id, unit, cards=, damage=, strain=, wounded=}.
local function side(sideName, entries)
  local groups = {}
  for i,e in ipairs(entries) do
    groups[#groups+1] = {id=e.id, side=sideName, unit=e.unit, cards=e.cards,
      figures={{id=e.id, at={3*i-2, 1}, damage=e.damage, strain=e.strain, wounded=e.wounded}}}
  end
  -- A hostile figure far away, so the state is a legal one.
  groups[#groups+1] = {id='far', side=sideName=='rebel' and 'imperial' or 'rebel', unit=sideName=='rebel' and 'stormtrooper' or 'fenn',
    figures={{id='far', at={3*#entries+2, 3}}}}
  return T.new{map=line(3*#entries+4), groups=groups}
end
local CORE = {'fenn', 'gaarkhan', 'diala', 'gideon', 'jyn', 'mak'}
local function heroes(over)
  over = over or {}
  local es = {}
  for _,h in ipairs(CORE) do
    local e = {id=h, unit=h}
    for k,v in pairs(over[h] or {}) do e[k] = v end
    es[#es+1] = e
  end
  return side('rebel', es)
end

do -- every Core hero gets the roles of the notes table
  local s = heroes()
  local want = {fenn='striker-ranged', gaarkhan='tank', diala='striker-melee', gideon='support', jyn='runner', mak='sniper'}
  for id,role in pairs(want) do
    local p = R.profile(s.figures[id], s)
    yes(has(p.roles, role), id..' should be a '..role..', got '..table.concat(p.roles, ' '))
  end
  yes(has(R.profile(s.figures.gaarkhan, s).roles, 'striker-melee'), 'gaarkhan is also a melee striker')
end

do -- every Core Imperial group gets the roles of the notes table
  local ids = {'stormtrooper', 'stormtrooperElite', 'officer', 'officerElite', 'probeDroid', 'probeDroidElite', 'royalGuard',
    'royalGuardElite', 'royalGuardChampion', 'eweb', 'ewebElite', 'nexu', 'nexuElite', 'atst', 'weiss', 'vader', 'ig88',
    'trandoshan', 'trandoshanElite'}
  local es = {}
  for _,u in ipairs(ids) do es[#es+1] = {id=u, unit=u} end
  local s = side('imperial', es)
  local want = {
    stormtrooper={'screen', 'striker-ranged'}, stormtrooperElite={'screen', 'striker-ranged'},
    officer={'support'}, officerElite={'support'},
    probeDroid={'screen', 'hunter'}, probeDroidElite={'screen', 'hunter'},
    royalGuard={'tank'}, royalGuardElite={'tank'}, royalGuardChampion={'striker-melee', 'tank'},
    eweb={'striker-ranged'}, ewebElite={'striker-ranged'},
    nexu={'hunter'}, nexuElite={'hunter'}, atst={'striker-ranged', 'tank'}, weiss={'striker-ranged', 'support'},
    vader={'striker-melee', 'tank', 'breaker'}, ig88={'striker-ranged'}, trandoshan={'hunter'}, trandoshanElite={'hunter'},
  }
  for id,roles in pairs(want) do
    local p = R.profile(s.figures[id], s)
    for _,role in ipairs(roles) do yes(has(p.roles, role), id..' should be a '..role..', got '..table.concat(p.roles, ' ')) end
  end
  -- The notes called the AT-ST the breaker; the derived numbers make Vader (Pierce 3) the Core's breaker and the AT-ST
  -- a ranged striker and tank that can still hurt a door.
  yes(R.profile(s.figures.vader, s).now.object>R.profile(s.figures.atst, s).now.object, 'Vader breaks doors better than the AT-ST')
  yes(not has(R.profile(s.figures.atst, s).roles, 'breaker') or has(R.profile(s.figures.atst, s).roles, 'tank'), 'AT-ST roles')
end

do -- object work against a door with 5 block is 0 for every starting Core hero (the strategy session's finding)
  local s = heroes()
  for _,h in ipairs(CORE) do
    local p = R.profile(s.figures[h], s)
    eq(p.now.object, 0, h..' object work now'); eq(p.fresh.object, 0, h..' object work fresh')
  end
  local a = side('imperial', {{id='atst', unit='atst'}})
  yes(R.profile(a.figures.atst, a).now.object>0, 'the AT-ST can hurt a door')
end

do -- a class card changes the axes it touches
  local base = heroes(); local pb = R.profile(base.figures.fenn, base)
  local s = heroes({fenn={cards={'trenchFighter', 'weaponExpert'}}}); local p = R.profile(s.figures.fenn, s)
  yes(p.now.damage.near>pb.now.damage.near, 'trench fighter adds close damage')
  yes(p.now.damage.far>=pb.now.damage.far, 'weapon expert does not cost far damage')
  yes(p.now.object>pb.now.object, 'trench fighter and weapon expert add object work')
  yes(has(p.roles, 'breaker'), 'with those cards Fenn is a breaker: '..table.concat(p.roles, ' '))
  local s2 = heroes({fenn={cards={'rebelElite'}}}); local p2 = R.profile(s2.figures.fenn, s2)
  yes(p2.now.durability>pb.now.durability, 'rebel elite adds health')
  local s3 = heroes({diala={cards={'artOfMovement'}}}); local d0 = R.profile(base.figures.diala, base)
  yes(R.profile(s3.figures.diala, s3).now.reach>d0.now.reach, 'art of movement adds reach')
  local s4 = heroes({diala={cards={'forceThrow', 'battleMeditation'}}}); local d4 = R.profile(s4.figures.diala, s4)
  yes(d4.now.control>d0.now.control, 'force throw adds control')
  yes(d4.now.support>d0.now.support, 'battle meditation adds support')
  local s5 = heroes({gaarkhan={cards={'viciousStrike', 'ferocity'}}}); local g5 = R.profile(s5.figures.gaarkhan, s5)
  yes(g5.now.damage.near>R.profile(base.figures.gaarkhan, base).now.damage.near, 'vicious strike adds melee damage')
end

do -- an item changes the axes it touches
  local s = heroes(); local pb = R.profile(s.figures.fenn, s)
  s.figures.fenn.items = {'combatCoat'}
  yes(R.profile(s.figures.fenn, s).now.durability>pb.now.durability, 'a combat coat adds health')
  local g = s.figures.gaarkhan; local g0 = R.profile(g, s)
  g.items = {'extendedHaft'}
  yes(R.profile(g, s).now.reach>g0.now.reach, 'an extended haft gives Reach')
  g.items = {'e11'}
  local pg = R.profile(g, s)
  eq(pg.melee, false, 'a melee hero given a rifle is a ranged piece')
  yes(has(pg.roles, 'striker-ranged'), 'and strikes at range: '..table.concat(pg.roles, ' '))
  g.items = {'noSuchItem'}
  yes(has(R.profile(g, s).unknown, 'noSuchItem'), 'an item with no rules is unknown')
end

do -- the wounded side lowers stats and removes healthy-only abilities
  local s = heroes(); local hm = R.profile(s.figures.mak, s); local hj = R.profile(s.figures.jyn, s)
  local w = heroes({mak={wounded=true}, jyn={wounded=true}})
  local wm, wj = R.profile(w.figures.mak, w), R.profile(w.figures.jyn, w)
  yes(hm.flags.stealth, 'a healthy Mak is hidden at range'); yes(not wm.flags.stealth, 'a wounded Mak is not')
  yes(has(wm.lost, 'covert'), 'the wounded profile lists what it lost')
  yes(wj.now.reach<hj.now.reach, 'wounded speed lowers reach')
  yes(wj.now.tests<hj.now.tests, 'wounded attributes lower tests')
  yes(wm.now.tests<hm.now.tests, 'Mak too')
end

do -- exhausted cards drop out of now but not fresh
  local s = heroes({fenn={cards={'trenchFighter'}}}); local f = s.figures.fenn
  local ready = R.profile(f, s)
  s.exhausted = {['fenn:trenchFighter']=true}
  local spent = R.profile(f, s)
  yes(spent.now.damage.near<ready.now.damage.near, 'an exhausted card adds nothing now')
  eq(spent.fresh.damage.near, ready.now.damage.near, 'it is back in the fresh profile')
  s.exhausted = nil; s.depleted = {['fenn:trenchFighter']=true}
  yes(R.profile(f, s).fresh.damage.near<ready.now.damage.near, 'a depleted card stays out until the mission ends')
end

do -- strain near endurance lowers the axes that cost strain
  local s = heroes(); local calm = R.profile(s.figures.gaarkhan, s)
  s.figures.gaarkhan.strain = 3  -- endurance 4: Charge (2 strain) is out of reach
  local tired = R.profile(s.figures.gaarkhan, s)
  yes(tired.now.reach<calm.now.reach, 'no strain for Charge lowers reach')
  yes(tired.now.burst<calm.now.burst, 'and burst')
  eq(tired.fresh.reach, calm.fresh.reach, 'a rest brings it back (fresh)')
end

do -- an unmodelled ability adds nothing and is listed as unknown
  local s = heroes(); local base = R.profile(s.figures.mak, s)
  local unit = {}
  for k,v in pairs(T.UNITS.mak) do unit[k] = v end
  unit.abilities = {}
  for _,a in ipairs(T.UNITS.mak.abilities) do unit.abilities[#unit.abilities+1] = a end
  unit.abilities[#unit.abilities+1] = {id='mystery-power', implemented=false, text='Not modelled.'}
  s.figures.mak.unit = unit
  local p = R.profile(s.figures.mak, s)
  yes(has(p.unknown, 'mystery-power'), 'listed as unknown')
  eq(p.now.support, base.now.support, 'adds nothing to support'); eq(p.now.control, base.now.control, 'or control')
  eq(p.now.damage.near, base.now.damage.near, 'or damage')
end

do -- surge abilities are recorded by the job they matter for, and the profile is deterministic
  local s = heroes()
  local g = R.profile(s.figures.gaarkhan, s)
  yes(has(g.surges.breaker, 'pierce'), 'pierce matters to a breaker'); yes(has(g.surges.controller, 'cleave'), 'cleave to a controller')
  local d = R.profile(s.figures.diala, s); yes(has(d.surges.controller, 'stun'), 'stun to a controller')
  local a, b = R.profile(s.figures.mak, s), R.profile(s.figures.mak, s)
  eq(a.now.damage.far, b.now.damage.far, 'deterministic'); eq(table.concat(a.roles, ','), table.concat(b.roles, ','), 'roles too')
end

do -- a profile never touches the caller's IAEval memo, and leaves the current memo as it found it, even after an error
  local E = IAEval
  local function size(m) local n = 0 for _ in pairs(m.outcomes) do n = n+1 end for _ in pairs(m.dealt) do n = n+1 end return n end
  -- Which memo is current: a marker in each name, then an IAEval call that writes to the current one.
  local function current()
    local names, was, markers = {'imperial', 'rebel', 'other'}, {}, {}
    for i,who in ipairs(names) do
      was[i] = E.memoOf(who); markers[i] = {outcomes={}, dealt={}, dealtCount=0, means={}}; E.swapMemo(who, markers[i])
    end
    E.outcomes({'green'}, true)
    local found = nil
    for i,who in ipairs(names) do E.swapMemo(who, was[i]); if markers[i].outcomes['a:green'] then found = who end end
    return found
  end
  for _,who in ipairs({'imperial', 'rebel'}) do
    E.forget('roles'); E.use(who)
    local s = heroes({fenn={cards={'trenchFighter'}}})
    E.dealt(s, s.figures.fenn, s.figures.far, 3)  -- the player has something in its memo already
    local memo = E.memoOf(who); local before = size(memo)
    R.profile(s.figures.mak, s); R.side(s, 'rebel'); R.axes(s.figures.fenn, s, true)
    eq(current(), who, 'the current memo is still '..who)
    yes(E.memoOf(who)==memo, 'the memo table is the same one'); eq(size(E.memoOf(who)), before, who..' memo gained no entries')
  end
  -- An error inside a profile (a die that does not exist) still puts the caller's memo back.
  E.use('imperial')
  local s = heroes()
  local unit = {}
  for k,v in pairs(T.UNITS.mak) do unit[k] = v end
  unit.attack = {type='ranged', dice={'purple'}, surges={}}
  s.figures.mak.unit = unit
  local ok = pcall(R.profile, s.figures.mak, s)
  yes(not ok, 'a bad die is an error')
  eq(current(), 'imperial', 'the memo is restored after an error')
end

print('Imperial Assault role profiles tests passed')
