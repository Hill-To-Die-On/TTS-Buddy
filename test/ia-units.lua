-- Imperial Assault: the unit numbers in tactics/units.lua against the deployment cards and hero sheets, as read from
-- the mod's cached card images on 12 November 2026 (viewed only; numbers here, nothing copied). Also the passive and
-- surge effects those cards need: recovering damage, passive accuracy and block, an attack that always bleeds,
-- attacking more than once (Assault) and not attacking adjacent figures (Awkward).
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function list(t) return table.concat(t or {}, ' ') end
local function script(xs) local i = 0 return function(n) i = i+1; local v = xs[i]; assert(v, 'script ran out'); assert(v<=n, 'face '..v..' of '..n); return v end end
local function lastEvent(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function open(w, h) local rows = {} for i=1,h do rows[i] = string.rep('.', w) end return {rows=rows} end

-- What each card shows. surges are written as 'field value' in card order; abilities by id.
local CARDS = {
  stormtrooper = {figures=3, cost=6, reinforce=2, health=3, speed=4, defence='black', type='ranged', dice='blue green',
    surges={'damage 1', 'accuracy 2'}, abilities={'squad-training'}, traits='trooper'},
  stormtrooperElite = {figures=3, cost=9, reinforce=3, health=5, speed=4, defence='black', type='ranged', dice='blue green',
    surges={'damage 2', 'accuracy 3'}, abilities={'squad-training', 'last-stand'}, traits='trooper', elite=true},
  officer = {figures=1, cost=2, health=3, speed=4, defence='white', type='ranged', dice='blue yellow',
    surges={'focus true', 'damage 1', 'accuracy 2'}, abilities={'order', 'cower'}, traits='leader'},
  officerElite = {figures=1, cost=5, health=5, speed=4, defence='white', type='ranged', dice='blue yellow',
    surges={'focus true', 'stun true', 'damage 1', 'accuracy 3'}, abilities={'executive-order', 'cower'}, traits='leader', elite=true},
  probeDroid = {figures=1, cost=3, health=5, speed=3, defence='black', type='ranged', dice='blue yellow yellow',
    surges={'damage 1', 'pierce 1', 'heal 1'}, abilities={'self-destruct'}, traits='droid', mobile=true},
  probeDroidElite = {figures=1, cost=5, health=7, speed=4, defence='black', type='ranged', dice='blue yellow yellow',
    surges={'damage 2', 'pierce 2', 'heal 2'}, abilities={'targeting-computer', 'self-destruct'}, traits='droid', mobile=true, elite=true},
  royalGuard = {figures=2, cost=8, reinforce=4, health=8, speed=5, defence='black', type='melee', dice='red yellow', reach=true,
    surges={'stun true', 'pierce 1'}, abilities={'sentinel', 'vengeance'}, traits='guardian brawler'},
  eweb = {figures=1, cost=6, health=5, speed=2, defence='black', type='ranged', dice='blue red yellow', accuracy=3,
    surges={'heal 2', 'damage 1'}, abilities={'tripod', 'assault'}, traits='trooper heavy-weapon'},
  ewebElite = {figures=1, cost=8, health=7, speed=3, defence='black', type='ranged', dice='blue red yellow', accuracy=3, block=1,
    surges={'heal 2', 'damage 2'}, abilities={'tripod', 'assault'}, traits='trooper heavy-weapon', elite=true},
  nexu = {figures=1, cost=4, health=6, speed=6, defence='white', type='melee', dice='red green', bleed=true,
    surges={'cleave 1', 'pierce 2'}, abilities={'pounce', 'cunning', 'non-sentient'}, traits='creature brawler', mobile=true},
  atst = {figures=1, cost=14, health=15, speed=4, defence='black black', type='ranged', dice='blue red red', accuracy=3,
    surges={'blast 2', 'pierce 2'}, abilities={'massive', 'targeting-computer', 'awkward'}, traits='vehicle heavy-weapon', elite=true},
}
local HEROES = {
  fenn = {health=12, endurance=4, speed=4, defence='black', wounded={endurance=3, speed=3}, abilities={'havoc-shot', 'lone-wolf'},
    weapon={type='ranged', dice='blue green', surges={'damage 1', 'accuracy 1'}}},     -- Infantry Rifle
  gaarkhan = {health=14, endurance=4, speed=4, defence='black', wounded={endurance=3, speed=3}, abilities={'charge', 'rage'},
    weapon={type='melee', dice='red yellow', surges={'pierce 1', 'cleave 1'}}},        -- Vibro-Ax
  diala = {health=12, endurance=5, speed=4, defence='white', wounded={endurance=4, speed=3}, abilities={'precise-strike', 'foresight'},
    weapon={type='melee', dice='green yellow', reach=true, surges={'stun true', 'damage 1'}}}, -- Plasteel Staff
}

local function surgeText(sg)
  for _,k in ipairs({'damage', 'accuracy', 'pierce', 'blast', 'heal', 'cleave', 'recover'}) do if sg[k] then return k..' '..sg[k] end end
  for _,k in ipairs({'focus', 'stun', 'bleed', 'weaken'}) do if sg[k] then return k..' true' end end
  return '?'
end
local function ids(abilities) local out = {} for i,a in ipairs(abilities or {}) do out[i] = a.id end return out end

do -- every card-read unit matches its card, and says so
  for id,c in pairs(CARDS) do
    local u = T.UNITS[id]
    yes(u, id..' is in the data')
    yes(u.confirmed, id..' is marked confirmed against its card')
    eq(u.side, 'imperial', id..' side')
    eq(u.elite==true, c.elite==true, id..' elite')
    eq(u.figures, c.figures, id..' group size'); eq(u.cost, c.cost, id..' deployment cost')
    eq(u.reinforce, c.reinforce, id..' reinforcement cost (none printed for a group of one)')
    eq(u.health, c.health, id..' health'); eq(u.speed, c.speed, id..' speed')
    eq(list(u.defence), c.defence, id..' defence dice')
    eq(u.attack.type, c.type, id..' attack type'); eq(list(u.attack.dice), c.dice, id..' attack dice')
    eq(u.attack.reach==true, c.reach==true, id..' reach'); eq(u.attack.accuracy, c.accuracy, id..' passive accuracy')
    eq(u.attack.bleed==true, c.bleed==true, id..' attack always bleeds'); eq(u.block, c.block, id..' passive block')
    eq(#u.attack.surges, #c.surges, id..' number of surge abilities')
    for i,sg in ipairs(u.attack.surges) do eq(sg.cost or 1, 1, id..' surge cost'); eq(surgeText(sg), c.surges[i], id..' surge '..i) end
    eq(list(ids(u.abilities)), list(c.abilities), id..' abilities')
    eq(list(u.traits), c.traits, id..' traits')
    eq(u.keywords and u.keywords.mobile==true or false, c.mobile==true, id..' Mobile')
    for _,a in ipairs(u.abilities) do yes(a.text and #a.text>0 and a.implemented~=nil, id..' '..a.id..' has a summary and says if it is built') end
  end
  yes(T.UNITS.atst.keywords.massive, 'AT-ST is Massive')
  for id,h in pairs(HEROES) do
    local u = T.UNITS[id]
    yes(u.hero and u.confirmed, id..' hero sheet confirmed')
    -- the starting weapon, from its class card (read on cards.boardwars.eu, 12 November 2026)
    eq(u.confirm, nil, id..' has nothing left to confirm')
    local w = h.weapon
    eq(u.attack.type, w.type, id..' weapon type'); eq(table.concat(u.attack.dice, ' '), w.dice, id..' weapon dice')
    eq(u.attack.reach==true, w.reach==true, id..' weapon Reach'); eq(#u.attack.surges, #w.surges, id..' weapon surge count')
    for i,sg in ipairs(u.attack.surges) do eq(sg.cost or 1, 1, id..' weapon surge cost'); eq(surgeText(sg), w.surges[i], id..' weapon surge '..i) end
    eq(u.health, h.health, id..' health'); eq(u.endurance, h.endurance, id..' endurance'); eq(u.speed, h.speed, id..' speed')
    eq(list(u.defence), h.defence, id..' defence')
    eq(u.wounded.endurance, h.wounded.endurance, id..' wounded endurance'); eq(u.wounded.speed, h.wounded.speed, id..' wounded speed')
    eq(list(ids(u.abilities)), list(h.abilities), id..' hero abilities')
  end
end

-- A figure 'a' at (1,1) with unit ua attacks 't' at (x,1) with unit ut, in a 7 by 3 room.
local function unit(o) o = o or {}
  return {name=o.name or 'Unit', side=o.side, health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'},
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, block=o.block, keywords=o.keywords, hero=o.hero,
    endurance=o.endurance, wounded=o.wounded}
end
local function duel(ua, x, ut, o)
  o = o or {}
  local s = T.new{map=open(7,3), initiative='imperial', figures={
    {id='a', side='imperial', at={1,1}, unit=ua, damage=o.damage},
    {id='t', side='rebel', at={x,1}, unit=ut or unit()}}}
  must(T.act(s, {type='activate', group='a', figure='a'}))
  return s
end
local function attack(s, faces) return T.act(s, {type='attack', target='t'}, {random=script(faces)}) end

do -- passive accuracy: blue face 4 is 3 accuracy and 2 damage; 6 spaces away misses without it and hits with 3 more
  local s = duel(unit{attack={type='ranged', dice={'blue'}, surges={}}}, 7)
  must(attack(s, {4, 6})); eq(lastEvent(s, 'attack').missed, true, '3 accuracy is short of 6 spaces')
  s = duel(unit{attack={type='ranged', dice={'blue'}, accuracy=3, surges={}}}, 7)
  must(attack(s, {4, 6})); local e = lastEvent(s, 'attack')
  eq(e.missed, false, '3 rolled and 3 printed reach 6 spaces'); eq(e.accuracy, 6); eq(s.figures.t.damage, 2)
end

do -- passive block on the defender's card adds to its defence results
  local s = duel(unit(), 2, unit{defence={'white'}, block=1})
  must(attack(s, {4, 6})); local e = lastEvent(s, 'attack')
  eq(e.block, 1, 'a blank white die and 1 printed block'); eq(e.dealt, 1)
end

do -- an attack that always bleeds: only when it deals damage
  local s = duel(unit{attack={type='melee', dice={'red'}, bleed=true, surges={}}}, 2)
  must(attack(s, {2, 6})); yes(s.figures.t.conditions.bleeding, 'red face 2 deals 1, so the target bleeds')
  s = duel(unit{attack={type='melee', dice={'red'}, bleed=true, surges={}}}, 2, unit{defence={'black'}})
  must(attack(s, {2, 2})); eq(s.figures.t.damage, 0); no(s.figures.t.conditions.bleeding, 'blocked entirely: no bleeding')
end

do -- recovering damage with a surge: blue face 2 is 3 accuracy, 1 damage and 1 surge
  local w = {type='ranged', dice={'blue'}, surges={{cost=1, heal=2}}}
  local s = duel(unit{attack=w}, 3, nil, {damage=3})
  must(attack(s, {2, 6})); eq(s.pending.stage, 'surges')
  must(T.act(s, {type='surges', spend={1}}))
  eq(s.figures.a.damage, 1, 'the attacker recovers 2 damage'); eq(s.figures.t.damage, 1)
  s = duel(unit{attack=w}, 3, nil, {damage=1})
  must(attack(s, {2, 6})); must(T.act(s, {type='surges', spend={1}}))
  eq(s.figures.a.damage, 0, 'never below no damage')
end

do -- Assault lets a figure attack more than once in an activation; without it, once
  local plain = duel(unit(), 3)
  must(attack(plain, {6, 6}))
  local again = false
  for _,o in ipairs(T.legal(plain)) do if o.type=='attack' then again = true end end
  no(again, 'one attack an activation')
  local s = duel(unit{keywords={assault=true}}, 3)
  must(attack(s, {6, 6}))
  again = false
  for _,o in ipairs(T.legal(s)) do if o.type=='attack' then again = true end end
  yes(again, 'Assault: a second attack')
  must(attack(s, {6, 6}))
  local n = 0
  for _,e in ipairs(s.log) do if e.event=='attack' and e.attacker=='a' then n = n+1 end end
  eq(n, 2, 'two attacks in one activation')
end

do -- Awkward: no attacks on adjacent figures
  local function canAttack(ua, x)
    local s = duel(ua, x)
    for _,o in ipairs(T.legal(s)) do if o.type=='attack' then return true end end
    return false
  end
  yes(canAttack(unit(), 2), 'an ordinary figure attacks the one next to it')
  no(canAttack(unit{attack={type='ranged', dice={'blue'}, awkward=true, surges={}}}, 2), 'Awkward cannot')
  yes(canAttack(unit{attack={type='ranged', dice={'blue'}, awkward=true, surges={}}}, 3), 'Awkward can two spaces away')
end

print('Imperial Assault unit card tests passed')
