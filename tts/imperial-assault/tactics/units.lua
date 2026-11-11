-- Imperial Assault tactics: units as data. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible.
-- Trust: drafted from memory. EVERY STAT HERE IS TO CONFIRM AGAINST THE CARD (deployment card or hero sheet); the
-- survey of the Workshop mod will confirm them. Ability text is our own short summary, never the card's wording.
--
-- A unit (one deployment card, or one hero sheet with its starting weapon):
--   name, side ('imperial' or 'rebel'), confirm (what still needs checking)
--   health, speed, defence (list of defence dice colours)
--   size = {w, h} in squares (left out for small figures)
--   keywords = {mobile=true, massive=true}            -- movement keywords the rules know
--   attack = {type='ranged'|'melee', dice={...}, reach=true, pierce=n, surges={...}}
--     each surge ability costs cost surges (1 if left out) and may give any of:
--       damage=n, accuracy=n, pierce=n, blast=n, recover=n (strain, heroes only),
--       stun=true, bleed=true, weaken=true, focus=true (the attacker becomes focused)
--   abilities = { {id=, text=, implemented=false} }    -- keyword and card abilities
--     an ability with action=true is a special action (repeatable like any action but attack); effect names the rule that runs it
--   Deployment cards also have: figures (group size), cost and reinforce (threat), elite (true or false).
--   Heroes also have: hero=true, endurance, and wounded = the stats that change on the wounded side.
IATactics = IATactics or {}
local T = IATactics

local TO_CONFIRM = 'all stats and abilities to confirm against the card'

T.UNITS = {
  -- Imperial deployment cards -----------------------------------------------------------------------------
  stormtrooper = {name='Stormtrooper', side='imperial', elite=false, figures=3, cost=6, reinforce=2, confirm=TO_CONFIRM,
    health=3, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={{id='squad-training', implemented=false,
      text='While attacking, if another friendly Stormtrooper is next to the target, may reroll one attack die.'}}},
  stormtrooperElite = {name='Elite Stormtrooper', side='imperial', elite=true, figures=3, cost=9, reinforce=3, confirm=TO_CONFIRM,
    health=5, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=2}, {cost=1, accuracy=2}}},
    abilities={{id='squad-training', implemented=false,
      text='While attacking, if another friendly Stormtrooper is next to the target, may reroll one attack die.'}}},
  officer = {name='Imperial Officer', side='imperial', elite=false, figures=1, cost=2, reinforce=2, confirm=TO_CONFIRM,
    health=3, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','yellow'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={{id='order', action=true, effect='order', range=2, implemented=true,
      text='Special action: another friendly figure within 2 spaces may move straight away.'}}},
  probeDroid = {name='Probe Droid', side='imperial', elite=false, figures=1, cost=3, reinforce=3, confirm=TO_CONFIRM,
    health=5, speed=4, defence={'black'},
    attack={type='ranged', dice={'green','yellow'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={{id='self-destruct', implemented=false,
      text='Special action: the droid is defeated and each figure next to it suffers damage.'}}},
  royalGuard = {name='Royal Guard', side='imperial', elite=false, figures=2, cost=8, reinforce=4, confirm=TO_CONFIRM,
    health=5, speed=4, defence={'black'},
    attack={type='melee', dice={'red','yellow'}, surges={{cost=1, damage=1}, {cost=1, bleed=true}}},
    abilities={{id='guardian', implemented=false,
      text='When a friendly figure within 2 spaces is attacked, may move next to it and take the damage instead.'}}},
  eweb = {name='E-Web Engineer', side='imperial', elite=false, figures=1, cost=5, reinforce=5, confirm=TO_CONFIRM,
    health=5, speed=3, defence={'black'},
    attack={type='ranged', dice={'blue','red','yellow'}, pierce=0, surges={{cost=1, pierce=2}, {cost=1, damage=1}}},
    abilities={}},
  nexu = {name='Nexu', side='imperial', elite=false, figures=1, cost=6, reinforce=6, confirm=TO_CONFIRM,
    size={2,1}, health=6, speed=6, defence={'white'},
    attack={type='melee', dice={'red','yellow'}, surges={{cost=1, bleed=true}, {cost=1, damage=1}}},
    abilities={}},
  atst = {name='AT-ST', side='imperial', elite=false, figures=1, cost=14, reinforce=14, confirm=TO_CONFIRM,
    size={2,2}, keywords={massive=true}, health=15, speed=4, defence={'black'},
    attack={type='ranged', dice={'red','red','green'}, surges={{cost=1, blast=2}, {cost=1, damage=2}}},
    abilities={{id='massive', implemented=true, text='Cannot be pushed; walks over figures and difficult terrain (movement simplified).'}}},

  -- Heroes, with their starting weapon -------------------------------------------------------------------
  fenn = {name='Fenn Signis', side='rebel', hero=true, confirm=TO_CONFIRM,
    health=12, endurance=4, speed=4, defence={'black'}, wounded={endurance=3, speed=3},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={}}, -- hero abilities and class cards are not encoded yet
  gaarkhan = {name='Gaarkhan', side='rebel', hero=true, confirm=TO_CONFIRM,
    health=13, endurance=4, speed=4, defence={'black'}, wounded={endurance=3, speed=3},
    attack={type='melee', dice={'red','yellow'}, surges={{cost=1, damage=1}, {cost=1, stun=true}}},
    abilities={}},
  diala = {name='Diala Passil', side='rebel', hero=true, confirm=TO_CONFIRM,
    health=10, endurance=5, speed=4, defence={'white'}, wounded={endurance=4, speed=3},
    attack={type='melee', dice={'green','yellow'}, reach=true, surges={{cost=1, damage=1}, {cost=1, stun=true}}},
    abilities={}},
}
