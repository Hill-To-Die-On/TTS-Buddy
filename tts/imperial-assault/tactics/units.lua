-- Imperial Assault tactics: units as data. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible.
-- Trust: the numbers below were read from the deployment cards and hero sheets in the Workshop mod's cached card images
-- on 12 November 2026 (viewed only; nothing copied). A unit with confirmed= matches its card; confirm= says what is
-- still open. Ability text is our own short summary, never the card's wording. Test: test/ia-units.lua.
--
-- A unit (one deployment card, or one hero sheet with its starting weapon, read from its class card: weapon, weaponFrom):
--   name, side ('imperial' or 'rebel'), confirmed (where the numbers were checked), confirm (what is still open)
--   health, speed, defence (list of defence dice colours), block = n added to its defence results (printed passive)
--   size = {w, h} in squares (left out for small figures)
--   traits = {'trooper', ...}, lower case with hyphens, as printed under the name
--   keywords = {mobile=true, massive=true, assault=true}  -- movement and action keywords the rules know
--   attack = {type='ranged'|'melee', dice={...}, reach=true, pierce=n, accuracy=n (printed passive accuracy),
--             bleed=true (every attack that deals damage makes the target bleed), awkward=true (no adjacent targets),
--             surges={...}}
--     each surge ability costs cost surges (1 if left out) and may give any of:
--       damage=n, accuracy=n, pierce=n, blast=n, heal=n (the attacker recovers n damage),
--       recover=n (strain, heroes only), cleave=n, stun=true, bleed=true, weaken=true,
--       focus=true (the attacker becomes focused)
--   abilities = { {id=, text=, implemented=false} }    -- keyword and card abilities
--     an ability with action=true is a special action (repeatable like any action but attack); effect names the rule that runs it
--   Deployment cards also have: figures (group size), cost, reinforce (left out where the card prints none, as on
--   every group of one), elite (true or false).
--   Heroes also have: hero=true, endurance, and wounded = the stats that change on the wounded side.
IATactics = IATactics or {}
local T = IATactics

local CARD = 'deployment card in the mod cache, 12 November 2026'
local SHEET = 'hero sheet, both sides, in the mod cache, 12 November 2026'
local BASE = 'base size: not printed on the card'
local WEAPON = 'starting weapon: its class card, read on cards.boardwars.eu (a gallery of every card), 12 November 2026'

local squadTraining = {id='squad-training', implemented=true,
  text='While attacking, if this figure is next to another friendly Trooper, it may reroll one attack die.'}
local cower = {id='cower', implemented=true,
  text='While defending next to a friendly figure, may reroll one defence die.'}
local selfDestruct = {id='self-destruct', implemented=true,
  text='At the end of a round, may roll one red die: each figure and object next to it suffers that much damage, then the droid is defeated.'}
local targetingComputer = {id='targeting-computer', implemented=true, text='While attacking, may reroll one attack die.'}
local tripod = {id='tripod', implemented=true,
  text='In its activation it cannot leave its square of its own accord once it has attacked, nor attack once it has left.'}
local assault = {id='assault', implemented=true, text='May attack more than once in an activation (keyword assault).'}

T.UNITS = {
  -- Imperial deployment cards -----------------------------------------------------------------------------
  stormtrooper = {name='Stormtrooper', side='imperial', elite=false, figures=3, cost=6, reinforce=2, confirmed=CARD,
    traits={'trooper'}, health=3, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={squadTraining}},
  stormtrooperElite = {name='Elite Stormtrooper', side='imperial', elite=true, figures=3, cost=9, reinforce=3, confirmed=CARD,
    traits={'trooper'}, health=5, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=2}, {cost=1, accuracy=3}}},
    abilities={squadTraining, {id='last-stand', implemented=true,
      text='When defeated, another figure in its group becomes focused.'}}},
  officer = {name='Imperial Officer', side='imperial', elite=false, figures=1, cost=2, confirmed=CARD,
    traits={'leader'}, health=3, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','yellow'}, surges={{cost=1, focus=true}, {cost=1, damage=1}, {cost=1, accuracy=2}}},
    abilities={{id='order', action=true, effect='order', range=2, implemented=true,
      text='Special action: another friendly figure within 2 spaces may interrupt to move (in a skirmish it gains 2 movement points instead).'},
      cower}},
  officerElite = {name='Elite Imperial Officer', side='imperial', elite=true, figures=1, cost=5, confirmed=CARD,
    traits={'leader'}, health=5, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','yellow'}, surges={{cost=1, focus=true}, {cost=1, stun=true}, {cost=1, damage=1}, {cost=1, accuracy=3}}},
    abilities={{id='executive-order', action=true, effect='order', range=2, implemented=true,
      text='Special action: another friendly figure within 2 spaces may interrupt to move or to attack.'},
      cower}},
  probeDroid = {name='Probe Droid', side='imperial', elite=false, figures=1, cost=3, confirmed=CARD,
    traits={'droid'}, keywords={mobile=true}, health=5, speed=3, defence={'black'},
    attack={type='ranged', dice={'blue','yellow','yellow'}, surges={{cost=1, damage=1}, {cost=1, pierce=1}, {cost=1, heal=1}}},
    abilities={selfDestruct}},
  probeDroidElite = {name='Elite Probe Droid', side='imperial', elite=true, figures=1, cost=5, confirmed=CARD,
    traits={'droid'}, keywords={mobile=true}, health=7, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','yellow','yellow'}, surges={{cost=1, damage=2}, {cost=1, pierce=2}, {cost=1, heal=2}}},
    abilities={targetingComputer, selfDestruct}},
  royalGuard = {name='Royal Guard', side='imperial', elite=false, figures=2, cost=8, reinforce=4, confirmed=CARD,
    traits={'guardian','brawler'}, health=8, speed=5, defence={'black'},
    attack={type='melee', dice={'red','yellow'}, reach=true, surges={{cost=1, stun=true}, {cost=1, pierce=1}}},
    abilities={{id='sentinel', implemented=true,
      text='While a friendly figure that is not a Guardian defends and this figure is next to the target square, add 1 block (one such ability an attack).'},
      {id='vengeance', implemented=true, text='When a friendly figure next to it that is not a Guardian is defeated, it becomes focused.'}}},
  eweb = {name='E-Web Engineer', side='imperial', elite=false, figures=1, cost=6, confirmed=CARD,
    traits={'trooper','heavy-weapon'}, keywords={assault=true}, health=5, speed=2, defence={'black'},
    attack={type='ranged', dice={'blue','red','yellow'}, accuracy=3, surges={{cost=1, heal=2}, {cost=1, damage=1}}},
    abilities={tripod, assault}},
  ewebElite = {name='Elite E-Web Engineer', side='imperial', elite=true, figures=1, cost=8, confirmed=CARD,
    traits={'trooper','heavy-weapon'}, keywords={assault=true}, block=1, health=7, speed=3, defence={'black'},
    attack={type='ranged', dice={'blue','red','yellow'}, accuracy=3, surges={{cost=1, heal=2}, {cost=1, damage=2}}},
    abilities={tripod, assault}},
  nexu = {name='Nexu', side='imperial', elite=false, figures=1, cost=4, confirmed=CARD, confirm=BASE,
    traits={'creature','brawler'}, keywords={mobile=true}, size={2,1}, health=6, speed=6, defence={'white'},
    attack={type='melee', dice={'red','green'}, bleed=true, surges={{cost=1, cleave=1}, {cost=1, pierce=2}}},
    abilities={{id='pounce', action=true, effect='pounce', range=3, implemented=true,
      text='Special action: place itself in an empty square within 3 spaces, then may attack.'},
      {id='cunning', implemented=true, text='While defending, each evade adds 1 block.'},
      {id='non-sentient', implemented=true, text='Cannot interact.'}}},
  atst = {name='AT-ST', side='imperial', elite=true, figures=1, cost=14, confirmed=CARD, confirm=BASE,
    traits={'vehicle','heavy-weapon'}, size={2,2}, keywords={massive=true}, health=15, speed=4, defence={'black','black'},
    attack={type='ranged', dice={'blue','red','red'}, accuracy=3, awkward=true, surges={{cost=1, blast=2}, {cost=1, pierce=2}}},
    abilities={{id='massive', implemented=true, text='Cannot be pushed; walks over figures and difficult terrain (movement simplified).'},
      targetingComputer,
      {id='awkward', implemented=true, text='Cannot attack figures next to it (attack.awkward).'}}},

  -- Heroes, with their starting weapon -------------------------------------------------------------------
  fenn = {name='Fenn Signis', side='rebel', hero=true, confirmed=SHEET, weapon='Infantry Rifle', weaponFrom=WEAPON,
    health=12, endurance=4, speed=4, defence={'black'}, wounded={endurance=3, speed=3},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, damage=1}, {cost=1, accuracy=1}}},
    abilities={{id='havoc-shot', implemented=true, text='Pay 1 strain while attacking with a ranged weapon: the attack gains Blast 1.'},
      {id='lone-wolf', implemented=true, text='Healthy side only: at the end of its activation, with no friendly figure next to it, recovers 1 strain.'}}},
  gaarkhan = {name='Gaarkhan', side='rebel', hero=true, confirmed=SHEET, weapon='Vibro-Ax', weaponFrom=WEAPON,
    health=14, endurance=4, speed=4, defence={'black'}, wounded={endurance=3, speed=3},
    attack={type='melee', dice={'red','yellow'}, surges={{cost=1, pierce=1}, {cost=1, cleave=1}}},
    abilities={{id='charge', action=true, effect='charge', strain=2, implemented=true, text='Special action, 2 strain: move up to its speed, then may attack with a melee weapon.'},
      {id='rage', implemented=true, text='After an attack on it in which it suffered 3 or more damage, it becomes focused.'}}},
  diala = {name='Diala Passil', side='rebel', hero=true, confirmed=SHEET, weapon='Plasteel Staff', weaponFrom=WEAPON,
    health=12, endurance=5, speed=4, defence={'white'}, wounded={endurance=4, speed=3},
    attack={type='melee', dice={'green','yellow'}, reach=true, surges={{cost=1, stun=true}, {cost=1, damage=1}}},
    abilities={{id='precise-strike', implemented=true,
      text='Pay 2 strain when declaring a melee attack: remove one die from the defence pool. Once an activation.'},
      {id='foresight', implemented=true, text='Pay 1 strain while defending: reroll one defence die.'}}},
}
