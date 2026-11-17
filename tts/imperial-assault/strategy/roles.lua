-- Imperial Assault role profiles (phase S2 of docs/strategy.md, section 2). Pure Lua 5.2, no Tabletop Simulator calls,
-- deterministic, and nothing but what is passed in. Needs IATactics (dice, units, rules) and IAEval loaded first.
--
-- IARoles.profile(piece, state) -> the profile of one figure (a figure table from state.figures, or its id), with its
--   roles worked out against the rest of its side in that state. The shared strategy core's adapter calls this.
-- IARoles.side(state, side)     -> {[id]=profile} for every living figure of a side, in one pass.
-- IARoles.table(state, side)    -> the same as a sorted list, for printing.
-- IARoles.axes(piece, state, fresh) -> the raw axes alone (fresh=true: cards readied and strain recovered).
--
-- A profile:
--   id, side, unit, melee (true for a melee weapon), now, fresh, roles, rolesFresh, scores, flags, surges, unknown, lost, spent
--   now / fresh = the axes {durability, damage={near,mid,far}, object, tests, testOdds, reach, support, control, burst}:
--     durability  health over the expected damage one reference attack deals it (attacks to put it down), by IAEval
--     damage      IAEval expected damage at 1, 3 and 5 spaces, the mean of a black and a white defence die (melee only
--                 near; an Awkward weapon not near)
--     object      the best of those against a door with 5 block and no defence dice (Target of Opportunity's archive door)
--     tests       a score from 0 to 1 over the attribute dice (tech counts most), exact from every face
--     reach       speed, Mobile, Reach, and what its abilities and cards add to getting somewhere
--     support     what it gives another figure: an action, a move, a reroll, block, focus
--     control     stun, strain, push, bleed, Blast, Cleave, and abilities that hit several figures, from the surges
--                 it can actually roll for as well as its abilities
--     burst       extra expected damage from once-a-round and exhaust effects, as IAEval prices them
--   now = this moment: exhausted and depleted cards drop out, strain above what a cost needs removes that effect, the
--   wounded side's numbers and the loss of healthy-only abilities apply. fresh = the start of next round: exhausted cards
--   readied, strain recovered, depleted cards still spent, wounded stays.
--   roles = the top roles against the side (best first): tank, striker-melee, striker-ranged, sniper, support, controller,
--   runner, breaker, screen, hunter. flags = {stealth=, grouped=, relentless=}. surges = {job={surge effect names}}.
--   unknown = ids of abilities, cards and items with no rules (implemented=false) or no model here: they add nothing.
--   lost = healthy-only abilities lost to the wounded side. spent = cards and items out of the now profile.
-- Items are read from piece.items (a list of ids from campaign/cards.lua); class cards from piece.cards (as tactics keeps them).
-- The numbers marked "model" below (what an ability is worth to support or control) are this file's own modelling
-- constants, not rules: the axes are only ever compared with the rest of the same side.
IARoles = IARoles or {}
local R = IARoles
local T, E = IATactics, IAEval

local BANDS = {{'near', 1}, {'mid', 3}, {'far', 5}}
local FOES = {
  black = {unit={name='defence-black', defence={'black'}}, conditions={}},
  white = {unit={name='defence-white', defence={'white'}}, conditions={}},
}
local DOOR = {unit={name='door-5', defence={}, block=5}, conditions={}, object=true}
local REFERENCE = {name='reference', abilities={}, attack={type='ranged', dice={'blue', 'red', 'yellow'}, surges={{cost=1, damage=1}}}}

-- What the class cards, items and abilities do to the axes, as data. Fields (all optional):
--   atk={damage=, pierce=, accuracy=, bands={near=true,...}, only='melee'|'ranged', chance=, wounded=true}: the attack gains this
--   strain=n: the effect costs n strain, so it is out when less is left     health=n  block=n  white=true: defence
--   durMul=n: defence rerolls and the like      reach=n  reachSpeed=n (a share of speed)   support=n  control=n
--   burst=n (flat damage)  burstAtk=n (a share of one good attack)  burstDie={die=, times=}
--   tests={die=, attrs={...}, reroll=true}   flags={...}   weaponReach=true
local function atk(a, extra) local e = {atk=a}; for k,v in pairs(extra or {}) do e[k] = v end; return e end
local CARDS = {
  -- Fenn Signis
  adrenalineRush = {}, -- a strain recovery for itself: no axis
  rebelElite = {control=0.5}, -- Havoc Shot's Blast 2; the health and endurance are in the figure's own stats
  superiorPositioning = {strain=1, reachSpeed=0.5},
  suppressiveFire = {strain=1, control=1},
  tacticalMovement = {support=1},
  takeCover = {strain=1, white=true},
  trenchFighter = atk({damage=2, bands={near=true, mid=true}}),
  weaponExpert = atk({pierce=1, accuracy=2}, {strain=1}),
  -- Gaarkhan
  brutalCleave = {strain=1, control=1.2},
  ferocity = atk({damage=1, only='melee', chance=0.3}, {control=0.5}),
  rampage = {control=0.8},
  staggeringBlow = {strain=1, control=1},
  unstoppable = atk({damage=2, wounded=true}),
  viciousStrike = atk({damage=1, only='melee'}, {strain=1}),
  wookieeLoyalty = {support=1},
  wookieeFortitude = {strain=1, health=2},
  -- Diala Passil
  artOfMovement = {reach=1},
  battleMeditation = {support=1.5},
  dancingWeapon = {strain=1, burstAtk=0.6},
  defensiveStance = {durMul=1.05},
  forceAdept = {support=0.5, tests={die='blue', attrs={'strength', 'tech'}}},
  forceThrow = {strain=2, control=2},
  snapKick = {burstDie={die='green', times=1}},
  wayOfTheSarlacc = {strain=2, burstAtk=1.5, control=1},
  -- Gideon Argus
  airOfCommand = {support=1},
  calledShot = {support=1},
  forTheCause = {strain=1, support=1.5},
  hammerAndAnvil = {strain=2, support=1.5, burstAtk=1},
  masterstroke = {support=2},
  mobileTactician = {support=0.5, reach=1},
  rallyingShout = {support=1},
  -- Jyn Odan
  cheapShot = {control=1, burst=1},
  getCocky = {},
  quickAsAWhip = {reach=0.5},
  rollWithIt = {strain=1, block=1},
  sidewinder = {reach=1.5},
  smugglersLuck = {tests={reroll=true}},
  trickShot = {strain=1, reach=1},
  -- Mak Eshka'rey
  decoy = {health=3},
  disengage = {strain=1, reach=1.5},
  expertise = {strain=1, reach=1},
  jeswandiTraining = {},
  noEscape = {strain=2, burstAtk=1},
  supplyNetwork = {},
  targetAcquired = atk({accuracy=2}, {strain=1}),
  -- Imperial attachments
  assaultArmor = {durMul=1.1},
  combatVeterans = atk({damage=1, accuracy=2}, {block=1}),
  cloakingDevice = {white=true},
  jetpacks = {reach=2},
  savageWeaponry = atk({pierce=1}, {control=0.8}),
  arcBlasters = {control=1},
  riotGrenades = {control=1.5},
}
-- Items (campaign/cards.lua ids). A weapon replaces the hero's own; the rest add to it.
local ITEMS = {
  e11 = {weapon={type='ranged', dice={'blue', 'green'}, surges={{cost=1, damage=2}, {cost=1, accuracy=2}}}},
  dl44 = {weapon={type='ranged', dice={'blue', 'yellow'}, surges={{cost=1, damage=2}, {cost=1, damage=1, accuracy=2}}}},
  dh17 = {weapon={type='ranged', dice={'green', 'yellow'}, surges={{cost=1, accuracy=2}, {cost=1, damage=1, pierce=1}}}},
  a280 = {weapon={type='ranged', dice={'blue', 'green'}, accuracy=1, surges={{cost=1, damage=2}, {cost=1, pierce=2}}}},
  t21 = {weapon={type='ranged', dice={'green', 'green', 'yellow'}, surges={{cost=1, stun=true}, {cost=1, pierce=2}, {cost=1, accuracy=3}}}},
  vibroblade = {weapon={type='melee', dice={'green', 'green'}, surges={{cost=1, bleed=true}, {cost=1, damage=1}, {cost=1, cleave=2}}}},
  armoredGauntlets = {weapon={type='melee', dice={'green', 'yellow'},
    surges={{cost=1, stun=true}, {cost=1, damage=2}, {cost=1, cleave=1}, {cost=1, pierce=1}}}},
  bd1VibroAx = {weapon={type='melee', reach=true, dice={'red', 'green'}, surges={{cost=1, damage=1, bleed=true}, {cost=1, cleave=2}}}},
  forcePike = {weapon={type='melee', reach=true, dice={'red', 'yellow', 'yellow'}, surges={{cost=1, damage=1}, {cost=1, damage=1}, {cost=1, stun=true}}}},
  combatCoat = {health=2}, combatCoat2 = {health=2},
  laminateArmor2 = {health=3, block=1}, laminateArmor3 = {health=3, block=1},
  personalShields = {health=3},
  reinforcedHelmet = {durMul=1.08},
  extendedHaft = {weaponReach=true},
  marksmanBarrel = atk({accuracy=2, only='ranged'}),
  spreadBarrel = atk({damage=1, only='ranged', bands={near=true, mid=true}}),
  shockEmitter = atk({damage=1, only='melee'}),
  portableMedkit = {support=1},
}
-- Abilities printed on the units (units.lua). An entry of {} is understood and adds nothing to the axes.
local ABILITIES = {
  command = {strain=2, support=3}, order = {support=2.5}, ['executive-order'] = {support=3}, ['generals-orders'] = {support=3},
  inspiring = {support=1.5}, distracting = {support=1}, sentinel = {support=1.2, guard=0.4}, protector = {support=1.2, guard=0.4},
  ['force-choke'] = {control=1.5, burst=2},
  brutality = {burstAtk=1}, executor = {burstAtk=0.5}, pounce = {reach=3, burstAtk=0.5},
  charge = {strain=2, reachSpeed=0.5, burstAtk=0.5},
  ['havoc-shot'] = {strain=1, control=1}, ['quick-draw'] = {strain=2, burstAtk=1}, opportunist = {reach=1},
  covert = {flags={stealth=true}, durMul=1.15}, ambush = {strain=1, ambush=true}, ['precise-strike'] = {strain=2, precise=true},
  foresight = {durMul=1.12}, cower = {durMul=1.08, flags={grouped=true}}, cunning = {},
  ['squad-training'] = {flags={grouped=true}}, ['self-destruct'] = {burstDie={die='red', times=2}},
  relentless = {control=0.8, flags={relentless=true}},
  scattergun = atk({damage=1, only='ranged', bands={near=true}}), ['acp-scattergun'] = atk({damage=2, only='ranged', bands={near=true}}),
  aim = atk({damage=1, accuracy=2, only='ranged', bands={mid=true, far=true}}),
  assault = {burstAtk=0.5}, ['targeting-computer'] = {}, tripod = {}, ['non-sentient'] = {}, massive = {}, awkward = {}, arsenal = {},
  ['epic-arsenal'] = {}, rage = {}, ['lone-wolf'] = {}, ['disabling-shot'] = {}, vengeance = {}, ['forward-vengeance'] = {},
  ['last-stand'] = {}, overload = {}, ['saber-strike'] = {burstAtk=0.7}, ['return-fire'] = {burstAtk=0.3},
  slam = {control=1, burst=1.5}, ['get-into-position'] = {reach=2},
}
R.CARDS, R.ITEMS, R.ABILITIES = CARDS, ITEMS, ABILITIES

-- The surge effects that matter to each job, for the plan's rates (a breaker values pierce, a controller Stun).
local SURGE_JOBS = {
  damage={'striker'}, accuracy={'sniper', 'striker'}, pierce={'breaker', 'striker'}, blast={'controller'}, cleave={'controller'},
  stun={'controller'}, bleed={'controller'}, weaken={'controller'}, focus={'support'}, heal={'tank'},
}
local CONTROL_VALUE = {stun=2, bleed=1, weaken=1.2, blast=1.5, cleave=1, focus=0}

-- Small helpers ------------------------------------------------------------------------------------------------------
local function sortedKeys(set)
  local out = {}
  for k,v in pairs(set or {}) do if v then out[#out+1] = k end end
  table.sort(out)
  return out
end
local function mean(a, b) return (a+b)/2 end
local function dieDamage(colour)
  local total = 0
  for _,face in ipairs(T.DICE[colour].faces) do total = total+(face.damage or 0) end
  return total/#T.DICE[colour].faces
end
-- The chance of at least n surges from a list of dice (each die independent), exact from the faces. reroll: a die that
-- showed no surge is rolled once more.
local function surgeChance(dice, n, reroll)
  local dist = {[0]=1}
  for _,colour in ipairs(dice) do
    local faces = T.DICE[colour].faces
    local per = {}
    for _,face in ipairs(faces) do per[face.surge or 0] = (per[face.surge or 0] or 0)+1/#faces end
    if reroll then
      local zero = per[0] or 0
      local again = {}
      for k,p in pairs(per) do again[k] = p end
      again[0] = zero*zero
      for k,p in pairs(per) do if k>0 then again[k] = p+zero*p end end
      per = again
    end
    local nextDist = {}
    for have,p in pairs(dist) do
      for k,q in pairs(per) do nextDist[have+k] = (nextDist[have+k] or 0)+p*q end
    end
    dist = nextDist
  end
  local total = 0
  for k,p in pairs(dist) do if k>=n then total = total+p end end
  return total
end
local function copyList(list) local out = {} for i,v in ipairs(list or {}) do out[i] = v end return out end
local function heldIds(f)
  local set = {}
  for k,v in pairs(f.cards or {}) do if v then set[k] = true end end
  for k,v in pairs(f.attached or {}) do if v then set[k] = true end end
  return sortedKeys(set)
end
local function itemIds(f)
  local out = {}
  local seen = {}
  for k,v in pairs(f.items or {}) do
    local id = type(k)=='number' and v or (v and k)
    if id and id~=true and not seen[id] then seen[id] = true; out[#out+1] = id end
  end
  table.sort(out)
  return out
end
local function spent(s, f, id, fresh)
  for _,k in ipairs({f.id..':'..id, 'imperial:'..id}) do
    if s.depleted and s.depleted[k] then return true end
    if not fresh and s.exhausted and s.exhausted[k] then return true end
  end
  return false
end

-- Attack evaluation --------------------------------------------------------------------------------------------------
-- A weapon with some flat bonuses, as a figure IAEval can price. The unit name carries a tag for everything that changes
-- the result, because IAEval caches by name.
local function attacker(f, weapon, tot, tag)
  local w = {}
  for k,v in pairs(weapon) do w[k] = v end
  w.surges = copyList(weapon.surges)
  if (tot.damage or 0)>0 then w.surges[#w.surges+1] = {cost=0, damage=tot.damage} end
  w.pierce = (w.pierce or 0)+(tot.pierce or 0)
  w.accuracy = (w.accuracy or 0)+(tot.accuracy or 0)
  local unit = {name=f.unit.name..'#'..tag..'|d'..(tot.damage or 0)..'p'..(tot.pierce or 0)..'a'..(tot.accuracy or 0),
    attack=w, abilities=f.unit.abilities, hero=f.unit.hero}
  return {unit=unit, conditions={}, wounded=f.wounded, cards=f.cards, attached=f.attached, id=f.id}
end
local function evAgainst(s, fig, foe, dist, o) return E.dealt(s, fig, foe, dist, o).ev end

-- The axes of one figure ---------------------------------------------------------------------------------------------
local function analyseRaw(f, s, fresh)
  local u = f.unit
  local hero = T.isHero(f)
  local room = hero and (T.stat(f, 'endurance')-(fresh and 0 or f.strain)) or 1000
  local unknown, lost, spentList, active = {}, {}, {}, {}
  local flags, effects = {}, {}
  local function take(id, spec, kind)
    if spec==nil then unknown[#unknown+1] = id; return end
    if spent(s, f, id, fresh) then spentList[#spentList+1] = id; return end
    if (spec.strain or 0)>room then spentList[#spentList+1] = id; return end
    effects[#effects+1] = {id=id, spec=spec, kind=kind}
  end
  for _,id in ipairs(heldIds(f)) do take(id, CARDS[id], 'card') end
  for _,id in ipairs(itemIds(f)) do take(id, ITEMS[id], 'item') end
  for _,ab in ipairs(u.abilities or {}) do
    if ab.healthy and f.wounded then lost[#lost+1] = ab.id
    elseif ab.implemented~=true then unknown[#unknown+1] = ab.id
    else take(ab.id, ABILITIES[ab.id], 'ability') end
  end
  -- The weapon: an item's, else the unit's own; Reach from a haft.
  local weapon = u.attack
  for _,e in ipairs(effects) do if e.spec.weapon then weapon = e.spec.weapon; break end end
  local weaponReach = weapon and weapon.reach==true
  local melee = weapon~=nil and weapon.type=='melee'
  local wid = 'w'
  for _,e in ipairs(effects) do if e.spec.weapon then wid = e.id end end
  -- Flat attack bonuses: certain ones sum, those with a chance are mixed in one at a time.
  local certain, chancy = {}, {}
  local extraPierce = 0
  for _,e in ipairs(effects) do
    local a = e.spec.atk
    if a and (not a.wounded or f.wounded) and (not a.only or (a.only=='melee')==melee) then
      if a.chance then chancy[#chancy+1] = a else certain[#certain+1] = a end
    end
    if e.spec.weaponReach then
      if weaponReach then certain[#certain+1] = {pierce=1} else weaponReach = true end
    end
    for k,v in pairs(e.spec.flags or {}) do flags[k] = v end
  end
  local tagWounded = f.wounded and 'W' or 'h'
  local function totals(list, band)
    local t = {damage=0, pierce=0, accuracy=0}
    for _,a in ipairs(list) do
      if not a.bands or a.bands[band] then
        t.damage = t.damage+(a.damage or 0); t.pierce = t.pierce+(a.pierce or 0); t.accuracy = t.accuracy+(a.accuracy or 0)
      end
    end
    return t
  end
  local cardTag = table.concat(heldIds(f), ',')
  local function evBand(foe, dist, band)
    if not weapon then return 0 end
    if melee and band~='near' then return 0 end
    if band=='near' and not melee and weapon.awkward then return 0 end
    local base = totals(certain, band)
    local fig = attacker(f, weapon, base, wid..tagWounded..cardTag)
    local v = evAgainst(s, fig, foe, dist)
    for _,a in ipairs(chancy) do
      if not a.bands or a.bands[band] then
        local both = {}
        for _,c in ipairs(certain) do both[#both+1] = c end
        both[#both+1] = a
        local t2 = totals(both, band)
        local fig2 = attacker(f, weapon, t2, wid..tagWounded..cardTag)
        v = v+a.chance*(evAgainst(s, fig2, foe, dist)-v)
      end
    end
    return v
  end
  local damage = {}
  local object = 0
  for _,b in ipairs(BANDS) do
    damage[b[1]] = mean(evBand(FOES.black, b[2], b[1]), evBand(FOES.white, b[2], b[1]))
    if b[1]~='far' then object = math.max(object, evBand(DOOR, b[2], b[1])) end
  end
  local good = math.max(damage.near, damage.mid)

  -- Durability: health over what one reference attack does to it.
  local health = T.stat(f, 'health')-f.damage
  local blockFlat, white, durMul = u.block or 0, false, 1+0.1*(u.evade or 0)
  for _,e in ipairs(effects) do
    health = health+(e.spec.health or 0); blockFlat = blockFlat+(e.spec.block or 0)
    if e.spec.white then white = true end
    durMul = durMul*(e.spec.durMul or 1)
  end
  local defence = copyList(u.defence)
  if white then defence[#defence+1] = 'white' end
  local defender = {unit={name='defender', defence=defence, block=blockFlat, abilities=u.abilities}, conditions={}, wounded=f.wounded}
  local refFig = {unit=REFERENCE, conditions={}}
  local taken = evAgainst(s, refFig, defender, 1)
  local durability = taken>0 and (health/taken)*durMul or health*durMul

  -- Tests.
  local odds = {}
  local testsScore = 0
  if hero then
    local attrs = T.stat(f, 'attributes') or u.attributes
    for _,name in ipairs({'strength', 'insight', 'tech'}) do
      local dice = copyList(attrs and attrs[name])
      local reroll = false
      for _,e in ipairs(effects) do
        local t = e.spec.tests
        if t then
          local applies = not t.attrs
          for _,a in ipairs(t.attrs or {}) do if a==name then applies = true end end
          if applies and t.die then dice[#dice+1] = t.die end
          if applies and t.reroll then reroll = true end
        end
      end
      odds[name] = {one=surgeChance(dice, 1, reroll), two=surgeChance(dice, 2, reroll)}
    end
  else
    local can = u.elite==true
    for _,ab in ipairs(u.abilities or {}) do if ab.id=='non-sentient' then can = false end end
    for _,name in ipairs({'strength', 'insight', 'tech'}) do odds[name] = {one=can and 1 or 0, two=0} end
  end
  testsScore = 0.5*odds.tech.two+0.2*odds.tech.one+0.15*odds.insight.one+0.15*odds.strength.one
  -- An Imperial figure's single automatic success (an elite figure) is worth little against tests that need two.
  if not hero then testsScore = (odds.tech.one>0) and 0.1 or 0 end

  -- Reach, support, control and burst.
  local speed = T.stat(f, 'speed') or 0
  local mobile = (u.keywords and u.keywords.mobile) or (f.extraKeywords and f.extraKeywords.mobile)
  local reach = speed+(mobile and 2 or 0)+(weaponReach and 1 or 0)
  local support, control, burst, guard = 0, 0, 0, 0
  for _,e in ipairs(effects) do
    local sp = e.spec
    guard = guard+(sp.guard or 0)
    reach = reach+(sp.reach or 0)+(sp.reachSpeed or 0)*speed
    support = support+(sp.support or 0); control = control+(sp.control or 0)
    burst = burst+(sp.burst or 0)+(sp.burstAtk or 0)*good
    if sp.burstDie then burst = burst+sp.burstDie.times*dieDamage(sp.burstDie.die) end
    if sp.ambush and weapon and weapon.type=='ranged' then
      local base = mean(evBand(FOES.black, 5, 'far'), evBand(FOES.white, 5, 'far'))
      local fig = attacker(f, weapon, {damage=0, pierce=2, accuracy=0}, wid..tagWounded..cardTag..'ambush')
      local with = mean(evAgainst(s, fig, FOES.black, 5), evAgainst(s, fig, FOES.white, 5))
      burst = burst+math.max(0, with-base)
    end
    if sp.precise and melee and weapon then
      local fig = attacker(f, weapon, totals(certain, 'near'), wid..tagWounded..cardTag)
      burst = burst+math.max(0, E.dealt(s, fig, FOES.black, 1, {remove=1}).ev-E.dealt(s, fig, FOES.black, 1).ev)
    end
  end
  -- Surges: what the attack can really roll for, and which jobs each effect matters to.
  local surges = {}
  if weapon then
    local sfig = attacker(f, weapon, {damage=0, pierce=0, accuracy=0}, wid..tagWounded..cardTag)
    local dice = weapon.dice
    if not dice then dice = {} for i=1,(weapon.pool and weapon.pool.count or 2) do dice[i] = 'yellow' end end
    for _,sg in ipairs(T.surgeAbilities(sfig, weapon)) do
      if (sg.strain or 0)<=room then
        local chance = (sg.cost or 1)==0 and 1 or surgeChance(dice, sg.cost or 1)
        for eff,jobs in pairs(SURGE_JOBS) do
          if sg[eff] and sg[eff]~=0 and sg[eff]~=false then
            for _,job in ipairs(jobs) do
              surges[job] = surges[job] or {}
              local seen = false
              for _,x in ipairs(surges[job]) do if x==eff then seen = true end end
              if not seen then surges[job][#surges[job]+1] = eff end
            end
            local value = CONTROL_VALUE[eff]
            if value and value>0 then
              local n = (type(sg[eff])=='number') and sg[eff] or 1
              -- Blast and Cleave hit about one more figure a point, up to two; Havoc Shot's Blast is its ability's value.
              control = control+chance*value*((eff=='blast' or eff=='cleave') and math.min(n, 2) or 1)*((sg.ability=='havoc-shot') and 0 or 1)
            end
            if eff=='focus' then support = support+0.8*chance end
          end
        end
      end
    end
    if weapon.bleed then control = control+1 end
    if (weapon.cleave or 0)>0 then control = control+0.8*weapon.cleave end
  end
  for _,list in pairs(surges) do table.sort(list) end
  return {
    axes={durability=durability, damage=damage, object=object, tests=testsScore, testOdds=odds, reach=reach,
      support=support, control=control, burst=burst, guard=guard},
    unknown=unknown, lost=lost, spent=spentList, flags=flags, surges=surges, melee=melee,
  }
end

-- A figure's analysis depends only on its own unit, cards, items, damage, strain, wound and spent cards, so it is kept
-- under that fingerprint (a bounded cache: a profile asked for again, or for each piece of a side, is not recomputed).
local cache, cacheCount = {}, 0
local function analyse(f, s, fresh)
  local parts = {tostring(f.unit), f.wounded and 'W' or 'h', tostring(f.damage or 0), tostring(f.strain or 0), fresh and 'F' or 'N',
    table.concat(heldIds(f), ','), table.concat(itemIds(f), ',')}
  local mods = f.mods
  if mods then parts[#parts+1] = (mods.health or 0)..'/'..(mods.endurance or 0)..'/'..(mods.speed or 0) end
  for _,id in ipairs(heldIds(f)) do if spent(s, f, id, fresh) then parts[#parts+1] = '!'..id end end
  for _,id in ipairs(itemIds(f)) do if spent(s, f, id, fresh) then parts[#parts+1] = '!'..id end end
  local k = table.concat(parts, '|')
  local hit = cache[k]
  if hit then return hit end
  hit = analyseRaw(f, s, fresh)
  cacheCount = cacheCount+1
  if cacheCount>2000 then cache, cacheCount = {}, 0 end
  cache[k] = hit
  return hit
end

-- Roles ---------------------------------------------------------------------------------------------------------------
local function shape(f)
  local u = f.unit
  local cost, bodies = u.cost, u.figures or 1
  local leader = false
  for _,t in ipairs(u.traits or {}) do if t=='leader' then leader = true end end
  return cost, bodies, leader
end

-- Roles for every entry of a side from one set of axes ('now' or 'fresh'). entries: {f=, a=analysis, axes=}.
local function rank(entries, which)
  -- An axis only counts once it is worth something: the floors keep a side's tiny values from ranking as its top.
  local top = {durability=0, near=0, mid=0, far=0, object=1, tests=0.5, reach=0, support=1, control=1, burst=1, screen=1}
  -- A group acts together, so its figures count by the square root of their number for damage and durability when it
  -- is ranked (the axes in the profile stay for one figure). Screens are the cheap bodies: figures for the points paid.
  local function raw(e)
    local a = e.axes[which]
    local cost, bodies, leader = shape(e.f)
    local w = math.sqrt(bodies)
    local screen = 0
    if cost and cost>0 and not leader then screen = math.min(1, (bodies/cost)/0.25) end
    return {durability=a.durability*w, damage={near=a.damage.near*w, mid=a.damage.mid*w, far=a.damage.far*w}, object=a.object,
      tests=a.tests, reach=a.reach, support=a.support, control=a.control, burst=a.burst*w, guard=a.guard or 0}, screen
  end
  for _,e in ipairs(entries) do
    local a, screen = raw(e)
    top.durability = math.max(top.durability, a.durability); top.near = math.max(top.near, a.damage.near)
    top.mid = math.max(top.mid, a.damage.mid); top.far = math.max(top.far, a.damage.far)
    top.object = math.max(top.object, a.object); top.tests = math.max(top.tests, a.tests); top.reach = math.max(top.reach, a.reach)
    top.support = math.max(top.support, a.support); top.control = math.max(top.control, a.control)
    top.burst = math.max(top.burst, a.burst); top.screen = math.max(top.screen, screen)
  end
  local function n(v, k) return top[k]>0 and v/top[k] or 0 end
  for _,e in ipairs(entries) do
    local a, screen = raw(e)
    local analysis = e.a[which]
    local ranged = not analysis.melee
    local hunterTrait = false
    for _,t in ipairs(e.f.unit.traits or {}) do if t=='hunter' then hunterTrait = true end end
    local sc = {
      tank = n(a.durability, 'durability')+a.guard,
      ['striker-melee'] = (not ranged) and (0.7*n(a.damage.near, 'near')+0.3*n(a.burst, 'burst')) or 0,
      ['striker-ranged'] = ranged and (0.6*n(a.damage.mid, 'mid')+0.4*n(a.damage.far, 'far')) or 0,
      sniper = ranged and (0.7*n(a.damage.far, 'far')+(analysis.flags.stealth and 0.3 or 0)) or 0,
      support = n(a.support, 'support'),
      controller = n(a.control, 'control'),
      runner = 0.5*n(a.tests, 'tests')+0.5*n(a.reach, 'reach'),
      breaker = n(a.object, 'object'),
      screen = n(screen, 'screen'),
      hunter = 0.5*n(a.reach, 'reach')+0.3*n(a.burst, 'burst')+0.2*n(a.damage.near, 'near')
        +(hunterTrait and 0.3 or 0)+(analysis.flags.relentless and 0.2 or 0),
    }
    e.scores = e.scores or {}
    e.scores[which] = sc
    local names = {}
    for k in pairs(sc) do names[#names+1] = k end
    table.sort(names, function(x, y) if sc[x]~=sc[y] then return sc[x]>sc[y] end return x<y end)
    local roles = {}
    for i=1,#names do
      local k = names[i]
      if #roles<4 and sc[k]>=0.5 then roles[#roles+1] = k end
    end
    e.roles = e.roles or {}
    e.roles[which] = roles
  end
end

local function stub(state)
  return state or {order={}, figures={}, objects={}, objectOrder={}}
end

-- IAEval keeps one memo per player and has no way to ask which is current. Profiles are worked out in a memo of their
-- own ('roles') so they never write into a player's, and the caller's is put back afterwards, even after an error.
-- Which one is current is found by putting a marker memo in each name a player uses and seeing which one IAEval writes to.
local function currentMemo()
  local names, was, markers = {'imperial', 'rebel', 'other'}, {}, {}
  for i,who in ipairs(names) do
    was[i] = E.memoOf(who)
    markers[i] = {outcomes={}, dealt={}, dealtCount=0, means={}}
    E.swapMemo(who, markers[i])
  end
  local ok = pcall(E.outcomes, {'red'}, true)
  local found = nil
  for i,who in ipairs(names) do
    E.swapMemo(who, was[i])
    if ok and found==nil and markers[i].outcomes['a:red']~=nil then found = who end
  end
  return found
end
local function privately(fn, ...)
  local previous = currentMemo()
  if previous then E.use('roles') end
  local ok, result = pcall(fn, ...)
  if previous then E.use(previous) end
  if not ok then error(result, 0) end
  return result
end

local axesWork, sideWork = nil, nil
function axesWork(piece, state, fresh)
  local s = stub(state)
  local f = type(piece)=='string' and s.figures[piece] or piece
  return analyse(f, s, fresh==true).axes
end
function R.axes(piece, state, fresh) return privately(axesWork, piece, state, fresh) end

function sideWork(state, sideName)
  local s = stub(state)
  local entries = {}
  for _,id in ipairs(s.order or {}) do
    local f = s.figures[id]
    if f.alive and f.side==sideName and not E.isObject(f) then
      local now, fresh = analyse(f, s, false), analyse(f, s, true)
      entries[#entries+1] = {f=f, a={now=now, fresh=fresh}, axes={now=now.axes, fresh=fresh.axes}}
    end
  end
  -- A figure alone (no state or not in it) is ranked against itself.
  rank(entries, 'now'); rank(entries, 'fresh')
  local out = {}
  for _,e in ipairs(entries) do
    local now = e.a.now
    out[e.f.id] = {id=e.f.id, side=e.f.side, unit=e.f.unit.name, melee=now.melee, now=e.axes.now, fresh=e.axes.fresh,
      roles=e.roles.now, rolesFresh=e.roles.fresh, scores=e.scores.now, flags=now.flags, surges=now.surges,
      unknown=now.unknown, lost=now.lost, spent=now.spent}
  end
  return out
end
function R.side(state, sideName) return privately(sideWork, state, sideName) end

function R.profile(piece, state)
  local s = stub(state)
  local f = type(piece)=='string' and s.figures[piece] or piece
  assert(f, 'no such piece')
  if s.figures[f.id]~=f then
    -- Not in the state: rank it against itself (a copy of the state holding only it).
    local alone = {order={f.id}, figures={[f.id]=f}, objects=s.objects or {}, objectOrder={}, exhausted=s.exhausted, depleted=s.depleted}
    return R.side(alone, f.side)[f.id]
  end
  return R.side(s, f.side)[f.id]
end

function R.table(state, sideName)
  local out = {}
  for _,p in pairs(R.side(state, sideName)) do out[#out+1] = p end
  table.sort(out, function(a, b) return a.id<b.id end)
  return out
end
