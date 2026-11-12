-- Imperial Assault tactics: units as data. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible.
-- Trust: the numbers below were read from the deployment cards and hero sheets in the Workshop mod's cached card images
-- on 12 November 2026 (viewed only; nothing copied). A unit with confirmed= matches its card; confirm= says what is
-- still open. Ability text is our own short summary, never the card's wording. Test: test/ia-units.lua.
--
-- A unit (one deployment card, or one hero sheet with its starting weapon, read from its class card: weapon, weaponFrom):
--   name, side ('imperial' or 'rebel'), confirmed (where the numbers were checked), confirm (what is still open),
--   unique (a named figure), evade = n added to its defence results (printed passive)
--   health, speed, defence (list of defence dice colours), block = n added to its defence results (printed passive)
--   size = {w, h} in squares (left out for small figures)
--   traits = {'trooper', ...}, lower case with hyphens, as printed under the name
--   keywords = {mobile=true, massive=true, assault=true}  -- movement and action keywords the rules know
--   attack = {type='ranged'|'melee', dice={...} or pool={count=n, max=m} (any n attack dice, at most m of one colour:
--             Arsenal, Epic Arsenal), traits={'blaster','pistol'} (a hero's weapon), cleave=n (on every attack),
--             reach=true, pierce=n, accuracy=n (printed passive accuracy),
--             bleed=true (every attack that deals damage makes the target bleed), awkward=true (no adjacent targets),
--             surges={...}}
--     each surge ability costs cost surges (1 if left out) and may give any of:
--       damage=n, accuracy=n, pierce=n, blast=n, heal=n (the attacker recovers n damage),
--       recover=n (strain, heroes only), cleave=n, stun=true, bleed=true, weaken=true,
--       focus=true (the attacker becomes focused)
--   abilities = { {id=, text=, implemented=false} }    -- keyword and card abilities
--     an ability with action=true is a special action (once an activation; actions=2 when it costs both); effect names
--     the rule that runs it; healthy=true when a hero loses it on the wounded side; strain=n what it costs a hero
--   Deployment cards also have: figures (group size), cost, reinforce (left out where the card prints none, as on
--   every group of one), elite (true or false).
--   Heroes also have: hero=true, endurance, and wounded = the stats that change on the wounded side.
IATactics = IATactics or {}
local T = IATactics

local CARD = 'deployment card in the mod cache, 12 November 2026'
local SHEET = 'hero sheet, both sides, in the mod cache, 12 November 2026'
local BASE = 'base size: not printed on the card'
local WEAPON = 'starting weapon: its class card, read on cards.boardwars.eu (a gallery of every card), 12 November 2026'
local SITE = 'deployment card on cards.boardwars.eu (Core Box), 12 November 2026; group size checked against the mod\'s unit table'
local MODSHEET = 'deployment card in the mod\'s cached card sheet (not on cards.boardwars.eu), 12 November 2026'
local SITESHEET = 'hero sheet, both sides, on cards.boardwars.eu (Core Box), 12 November 2026'
-- Attribute dice (strength, insight, tech) as printed on each side of a hero sheet, read on cards.boardwars.eu.
local function attributes(str, ins, tech) return {strength=str, insight=ins, tech=tech} end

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
local sentinel = {id='sentinel', implemented=true,
  text='While a friendly figure that is not a Guardian defends and this figure is next to the target square, add 1 block (one Sentinel or Protector an attack).'}
local brutality = {id='brutality', action=true, effect='brutality', implemented=true,
  text='Special action: make two attacks, each at a different target.'}
local foresight = {id='foresight', implemented=true, text='While defending, may reroll one defence die (a hero pays 1 strain).'}
local relentless = {id='relentless', implemented=true,
  text='On declaring an attack at a figure within 3 spaces, that figure suffers 1 strain.'}
local pounce = {id='pounce', action=true, effect='pounce', range=3, implemented=true,
  text='Special action: place itself in an empty square within 3 spaces, then may attack.'}
local cunning = {id='cunning', implemented=true, text='While defending, each evade adds 1 block.'}
local nonSentient = {id='non-sentient', implemented=true, text='Cannot interact.'}
local aim = {id='aim', implemented=true, text='If it has not left its square this activation, its attacks gain 1 damage and 2 accuracy.'}
local overload = {id='overload', implemented=true, text='May use the same surge ability twice in one attack.'}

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
    abilities={sentinel,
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
    abilities={pounce, cunning, nonSentient}},
  atst = {name='AT-ST', side='imperial', elite=true, figures=1, cost=14, confirmed=CARD, confirm=BASE,
    traits={'vehicle','heavy-weapon'}, size={2,2}, keywords={massive=true}, health=15, speed=4, defence={'black','black'},
    attack={type='ranged', dice={'blue','red','red'}, accuracy=3, awkward=true, surges={{cost=1, blast=2}, {cost=1, pierce=2}}},
    abilities={{id='massive', implemented=true, text='Cannot be pushed; walks over figures and difficult terrain (movement simplified).'},
      targetingComputer,
      {id='awkward', implemented=true, text='Cannot attack figures next to it (attack.awkward).'}}},

  royalGuardElite = {name='Elite Royal Guard', side='imperial', elite=true, figures=2, cost=12, reinforce=6, confirmed=SITE,
    traits={'guardian','brawler'}, health=10, speed=5, defence={'black'}, evade=1,
    attack={type='melee', dice={'red','yellow'}, reach=true, surges={{cost=1, stun=true}, {cost=1, damage=2}}},
    abilities={sentinel, {id='forward-vengeance', implemented=true,
      text='When a friendly figure next to it that is not a Guardian is defeated, it becomes focused and may move 1 space.'}}},
  royalGuardChampion = {name='Royal Guard Champion', side='imperial', elite=true, unique=true, figures=1, cost=15, confirmed=SITE,
    traits={'guardian','brawler'}, health=13, speed=6, defence={'black','white'},
    attack={type='melee', dice={'red','green','yellow'}, surges={{cost=1, bleed=true}, {cost=1, pierce=2}, {cost=1, damage=2}}},
    abilities={brutality, {id='executor', implemented=true,
      text='When a friendly figure within 3 spaces is defeated, may interrupt to move up to 2 spaces and then attack; once a round.'}}},
  generalWeiss = {name='General Weiss', side='imperial', elite=true, unique=true, figures=1, cost=16, confirmed=SITE, confirm=BASE,
    traits={'vehicle','leader','heavy-weapon'}, size={2,2}, keywords={massive=true}, health=15, speed=4, defence={'black','black'},
    attack={type='ranged', pool={count=3, max=2}, accuracy=2, surges={{cost=2, blast=3}, {cost=1, pierce=2}}},
    abilities={{id='massive', implemented=true, text='Cannot be pushed; walks over figures and difficult terrain, pushing figures aside.'},
      {id='generals-orders', action=true, effect='generals-orders', implemented=true,
        text='Special action: up to 2 other friendly figures may each interrupt to move.'},
      {id='epic-arsenal', implemented=true, text='Its attack pool is any 3 attack dice, no more than 2 of one colour.'}}},
  darthVader = {name='Darth Vader', side='imperial', elite=true, unique=true, figures=1, cost=18, confirmed=SITE,
    traits={'force-user','leader','brawler'}, health=16, speed=4, defence={'black','black'},
    attack={type='melee', dice={'red','red','yellow'}, surges={{cost=1, pierce=3}, {cost=1, damage=2}}},
    abilities={brutality, {id='force-choke', action=true, effect='force-choke', implemented=true,
      text='Special action: a hostile figure in its line of sight suffers 2 damage and 1 strain.'}, foresight}},
  nexuElite = {name='Elite Nexu', side='imperial', elite=true, figures=1, cost=6, confirmed=SITE, confirm=BASE,
    traits={'creature','brawler'}, keywords={mobile=true}, size={2,1}, health=8, speed=6, defence={'white'},
    attack={type='melee', dice={'red','green'}, bleed=true, cleave=2, surges={{cost=1, damage=2}}},
    abilities={pounce, cunning, nonSentient}},
  ig88 = {name='IG-88', side='imperial', elite=true, unique=true, figures=1, cost=12, confirmed=SITE,
    traits={'droid','hunter'}, keywords={assault=true}, health=10, speed=5, defence={'black'}, block=1,
    attack={type='ranged', pool={count=2}, accuracy=2, surges={{cost=1, heal=3}, {cost=1, damage=2}}},
    abilities={{id='arsenal', implemented=true, text='Its attack pool is any 2 attack dice.'}, relentless, assault}},
  trandoshan = {name='Trandoshan Hunter', side='imperial', elite=false, figures=2, cost=7, reinforce=3, confirmed=SITE,
    traits={'hunter','brawler'}, health=6, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, bleed=true}, {cost=1, pierce=2}}},
    abilities={relentless, {id='scattergun', damage=1, implemented=true, text='Attacking a target next to it, the attack gains 1 damage.'}}},
  trandoshanElite = {name='Elite Trandoshan Hunter', side='imperial', elite=true, figures=2, cost=10, reinforce=5, confirmed=SITE,
    traits={'hunter','brawler'}, health=8, speed=4, defence={'black'},
    attack={type='ranged', dice={'blue','green'}, surges={{cost=1, focus=true}, {cost=1, bleed=true}, {cost=1, pierce=2}}},
    abilities={relentless, {id='acp-scattergun', damage=2, implemented=true, text='Attacking a target next to it, the attack gains 2 damage.'}}},

  -- Rebel deployment cards (allies in a campaign) -------------------------------------------------------------
  rebelTrooper = {name='Rebel Trooper', side='rebel', elite=false, figures=3, cost=6, reinforce=2, confirmed=SITE,
    traits={'trooper'}, health=3, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','yellow'}, surges={{cost=1, pierce=1}, {cost=1, accuracy=1}}},
    abilities={aim}},
  rebelTrooperElite = {name='Elite Rebel Trooper', side='rebel', elite=true, figures=3, cost=9, reinforce=3, confirmed=MODSHEET,
    traits={'trooper'}, health=5, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','yellow'}, surges={{cost=1, pierce=2}, {cost=1, accuracy=2}}},
    abilities={aim, {id='get-into-position', action=true, actions=2, effect='get-into-position', implemented=true,
      text='Special action costing both actions: gain 4 movement points and become focused.'}}},
  rebelSaboteur = {name='Rebel Saboteur', side='rebel', elite=false, figures=2, cost=5, reinforce=3, confirmed=SITE,
    traits={'spy','heavy-weapon'}, health=4, speed=4, defence={'white'},
    attack={type='ranged', dice={'red','yellow'}, accuracy=2, surges={{cost=1, pierce=1}, {cost=1, stun=true}, {cost=1, blast=1}}},
    abilities={overload}},
  rebelSaboteurElite = {name='Elite Rebel Saboteur', side='rebel', elite=true, figures=2, cost=7, reinforce=4, confirmed=MODSHEET,
    traits={'spy','heavy-weapon'}, health=6, speed=5, defence={'white'},
    attack={type='ranged', dice={'red','yellow'}, accuracy=3, surges={{cost=1, pierce=2}, {cost=1, stun=true}, {cost=1, blast=1}}},
    abilities={overload, {id='priority-target', implemented=true, text='Figures do not block line of sight for its attacks.'}}},
  luke = {name='Luke Skywalker', side='rebel', elite=true, unique=true, figures=1, cost=10, confirmed=SITE,
    traits={'force-user'}, health=10, speed=5, defence={'white'}, block=1,
    attack={type='ranged', dice={'blue','blue','yellow'}, surges={{cost=1, damage=2}, {cost=1, heal=2}, {cost=1, accuracy=2}}},
    abilities={{id='saber-strike', action=true, effect='saber-strike', implemented=true,
      text='Special action: a melee attack with one red and one yellow die that gains Pierce 3.'},
      {id='inspiring', implemented=true, text='While another friendly figure within 3 spaces attacks, it may reroll one die.'}}},
  han = {name='Han Solo', side='rebel', elite=true, unique=true, figures=1, cost=12, confirmed=SITE,
    traits={'smuggler','leader'}, health=12, speed=4, defence={'white'},
    attack={type='ranged', dice={'blue','green','green'}, surges={{cost=1, accuracy=2, damage=1}, {cost=1, damage=2}}},
    abilities={{id='return-fire', implemented=true,
      text='After an attack at it resolves in which it suffered no damage, may interrupt to attack that attacker; once a round.'},
      {id='distracting', implemented=true, text='While a friendly figure next to it defends, the defence gains 1 evade.'}, cunning}},
  chewbacca = {name='Chewbacca', side='rebel', elite=true, unique=true, figures=1, cost=15, confirmed=SITE,
    traits={'smuggler','wookiee','guardian'}, health=14, speed=4, defence={'black','white'},
    attack={type='ranged', dice={'blue','red','yellow'}, surges={{cost=1, damage=2}, {cost=1, stun=true}, {cost=1, accuracy=2}}},
    abilities={{id='slam', action=true, effect='slam', implemented=true,
      text='Special action: roll one red die; a hostile figure next to it suffers that damage, and a small one may be pushed 1 space.'},
      {id='protector', implemented=true,
        text='While a friendly figure next to it defends, add 1 block (one Sentinel or Protector an attack).'}}},

  -- Heroes, with their starting weapon -------------------------------------------------------------------
  fenn = {name='Fenn Signis', side='rebel', hero=true, confirmed=SHEET, weapon='Infantry Rifle', weaponFrom=WEAPON,
    health=12, endurance=4, speed=4, defence={'black'},
    wounded={endurance=3, speed=3, attributes=attributes({'blue','red'}, {'blue','red'}, {'blue','red'})},
    attack={type='ranged', dice={'blue','green'}, traits={'blaster','rifle'}, surges={{cost=1, damage=1}, {cost=1, accuracy=1}}},
    abilities={{id='havoc-shot', implemented=true, text='Pay 1 strain while attacking with a ranged weapon: the attack gains Blast 1.'},
      {id='lone-wolf', healthy=true, implemented=true, text='Healthy side only: at the end of its activation, with no friendly figure next to it, recovers 1 strain.'}},
    attributes=attributes({'blue','green'}, {'blue','green'}, {'blue','green'})},
  gaarkhan = {name='Gaarkhan', side='rebel', hero=true, confirmed=SHEET, weapon='Vibro-Ax', weaponFrom=WEAPON,
    health=14, endurance=4, speed=4, defence={'black'},
    wounded={endurance=3, speed=3, attributes=attributes({'blue','red','green'}, {'red'}, {'blue','red'})},
    attributes=attributes({'blue','green','yellow'}, {'blue'}, {'blue','green'}),
    attack={type='melee', dice={'red','yellow'}, traits={'blade'}, surges={{cost=1, pierce=1}, {cost=1, cleave=1}}},
    abilities={{id='charge', action=true, effect='charge', strain=2, implemented=true, text='Special action, 2 strain: move up to its speed, then may attack with a melee weapon.'},
      {id='rage', implemented=true, text='After an attack on it in which it suffered 3 or more damage, it becomes focused.'}}},
  diala = {name='Diala Passil', side='rebel', hero=true, confirmed=SHEET, weapon='Plasteel Staff', weaponFrom=WEAPON,
    health=12, endurance=5, speed=4, defence={'white'},
    wounded={endurance=4, speed=3, attributes=attributes({'blue','red'}, {'blue','red','green'}, {'red'})},
    attributes=attributes({'blue','green'}, {'blue','green','yellow'}, {'blue'}),
    attack={type='melee', dice={'green','yellow'}, traits={'staff'}, reach=true, surges={{cost=1, stun=true}, {cost=1, damage=1}}},
    abilities={{id='precise-strike', implemented=true,
      text='Pay 2 strain when declaring a melee attack: remove one die from the defence pool. Once an activation.'},
      foresight}},
  gideon = {name='Gideon Argus', side='rebel', hero=true, confirmed=SITESHEET, weapon='Holdout Blaster', weaponFrom=WEAPON,
    health=10, endurance=5, speed=4, defence={'black'},
    attributes=attributes({'blue','green'}, {'blue','green','yellow'}, {'blue','green'}),
    wounded={endurance=4, speed=3, attributes=attributes({'blue','red'}, {'blue','red','green'}, {'blue','red'})},
    attack={type='ranged', dice={'blue','yellow'}, traits={'blaster','pistol'}, surges={{cost=1, pierce=2}}},
    abilities={{id='command', action=true, effect='order', range=3, strain=2, implemented=true,
      attack=true, text='Special action, 2 strain: another friendly figure within 3 spaces may interrupt to move or to attack.'},
      {id='disabling-shot', healthy=true, implemented=true, text='Healthy side only: its ranged attacks gain a surge ability, Stun.'}}},
  jyn = {name='Jyn Odan', side='rebel', hero=true, confirmed=SITESHEET, weapon='Vintage Blaster', weaponFrom=WEAPON,
    health=10, endurance=4, speed=5, defence={'white'},
    attributes=attributes({'blue'}, {'blue','green'}, {'blue','green','yellow'}),
    wounded={endurance=3, speed=4, attributes=attributes({'red'}, {'blue','red'}, {'blue','red','green'})},
    attack={type='ranged', dice={'green','green'}, traits={'blaster','pistol'}, surges={{cost=1, damage=1}, {cost=1, accuracy=1}}},
    abilities={{id='quick-draw', strain=2, implemented=true,
      text='2 strain, as a hostile figure starts its activation: interrupt to attack it with a pistol; once a round (twice with two activations).'},
      {id='opportunist', healthy=true, implemented=true,
        text='Healthy side only: after it resolves an attack whose target suffered damage, may move 1 space.'}}},
  mak = {name='Mak Eshka\'rey', side='rebel', hero=true, confirmed=SITESHEET, weapon='Longblaster', weaponFrom=WEAPON,
    health=10, endurance=5, speed=4, defence={'white'},
    attributes=attributes({'blue','green'}, {'blue','green'}, {'blue','green','yellow'}),
    wounded={endurance=4, speed=3, attributes=attributes({'blue','red'}, {'blue','red'}, {'blue','red','green'})},
    attack={type='ranged', dice={'blue','blue'}, traits={'blaster','rifle'}, surges={{cost=1, damage=1}, {cost=1, pierce=1}}},
    abilities={{id='ambush', strain=1, implemented=true,
      text='1 strain, declaring an attack at a figure that has no line of sight to it: the attack gains Pierce 2.'},
      {id='covert', healthy=true, implemented=true,
        text='Healthy side only: hostile figures 4 or more spaces away have no line of sight to it, and it does not block theirs.'}}},
}
