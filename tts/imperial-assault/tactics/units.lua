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
  weiss = {name='General Weiss', side='imperial', elite=true, unique=true, figures=1, cost=16, confirmed=SITE, confirm=BASE,
    traits={'vehicle','leader','heavy-weapon'}, size={2,2}, keywords={massive=true}, health=15, speed=4, defence={'black','black'},
    attack={type='ranged', pool={count=3, max=2}, accuracy=2, surges={{cost=2, blast=3}, {cost=1, pierce=2}}},
    abilities={{id='massive', implemented=true, text='Cannot be pushed; walks over figures and difficult terrain, pushing figures aside.'},
      {id='generals-orders', action=true, effect='generals-orders', implemented=true,
        text='Special action: up to 2 other friendly figures may each interrupt to move.'},
      {id='epic-arsenal', implemented=true, text='Its attack pool is any 3 attack dice, no more than 2 of one colour.'}}},
  vader = {name='Darth Vader', side='imperial', elite=true, unique=true, figures=1, cost=18, confirmed=SITE,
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
    attack={type='ranged', dice={'blue','green','yellow'}, surges={{cost=1, damage=2}, {cost=1, heal=2}, {cost=1, accuracy=2}}},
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

-- Class cards -----------------------------------------------------------------------------------------------------
-- The hero class cards and the three Core Imperial class decks, read on 12 November 2026 from The User's crops of the
-- cards (TTS Buddy\cards in the games library), with the ids and XP costs of campaign/cards.lua; summaries in our own
-- words. The rules that run them are in rules.lua (Class cards). Fields: owner (a hero id, or 'imperial'), deck (the
-- Imperial class), cost (XP), exhaust (once until readied in the status phase), deplete (once a mission), attach (an
-- Imperial attachment, placed on one deployment card; only = the traits it may go on), text.
local function card(owner, cost, text, extra)
  local c = {owner=owner, cost=cost, text=text, implemented=true}
  for k,v in pairs(extra or {}) do c[k] = v end
  return c
end
local EX = {exhaust=true}
local function imp(deck, cost, text, extra) local c = card('imperial', cost, text, extra); c.deck = deck; return c end
local MM, TS, ST = 'militaryMight', 'technologicalSuperiority', 'subversiveTactics'
T.CLASS_CARDS = {
  -- Fenn Signis
  adrenalineRush = card('fenn', 2, 'Exhaust after an attack at you resolves: if you suffered damage, test strength; pass, recover 3 strain.', EX),
  rebelElite = card('fenn', 4, '+3 health and +1 endurance; Havoc Shot gives Blast 2 instead of Blast 1.'),
  superiorPositioning = card('fenn', 4, 'Special action, 1 strain: move up to your speed and become focused. Defending while focused: +1 block.'),
  suppressiveFire = card('fenn', 3, '1 strain, exhaust after an attack with Havoc Shot: each figure that suffered damage chooses 1 damage or Stunned (if already stunned, the damage).', EX),
  tacticalMovement = card('fenn', 1, 'Exhaust at the start of your activation: you or a friendly figure within 3 spaces gains 2 movement points.', EX),
  takeCover = card('fenn', 1, '1 strain, exhaust when an attack at you is declared: add a white die to your defence.', EX),
  trenchFighter = card('fenn', 3, 'Exhaust declaring an attack at a figure within 3 spaces: +2 damage.', EX),
  weaponExpert = card('fenn', 2, '1 strain while attacking: Pierce 1 and +2 accuracy.'),
  -- Gaarkhan
  brutalCleave = card('gaarkhan', 4, '1 strain, exhaust after a melee attack: attack a different figure or object next to the first target.', EX),
  ferocity = card('gaarkhan', 2, 'Declaring an attack while focused: a red die instead of the green, and a Cleave 1 surge.'),
  rampage = card('gaarkhan', 3, 'After Charge, each hostile figure next to you suffers 1 damage.'),
  staggeringBlow = card('gaarkhan', 2, '1 strain, exhaust after an attack: a target that suffered 3 or more damage is stunned.', EX),
  unstoppable = card('gaarkhan', 4, '+1 endurance and +1 speed; attacking while wounded, +2 damage.'),
  viciousStrike = card('gaarkhan', 3, '1 strain declaring a melee attack: +1 damage.'),
  wookieeLoyalty = card('gaarkhan', 1, 'Exhaust while you or a friendly figure next to you defends: +1 block.', EX),
  wookieeFortitude = card('gaarkhan', 1, '1 strain, exhaust in your activation: recover 2 damage or discard one of your conditions.', EX),
  -- Diala Passil
  artOfMovement = card('diala', 3, '+1 speed; difficult terrain and hostile figures cost no extra movement points.'),
  battleMeditation = card('diala', 2, 'Resting in your activation, test insight; pass, you or a friendly figure becomes focused.'),
  dancingWeapon = card('diala', 4, 'Special action, 1 strain: a ranged attack with your melee weapon and a blue die more, with a surge for +2 accuracy and +1 damage.'),
  defensiveStance = card('diala', 2, 'Foresight also gives +1 block; after an attack at you that dealt no damage, you become focused.'),
  forceAdept = card('diala', 1, '1 strain: you or a friendly attacker rerolls one die. Exhaust on your strength or tech test: add a blue die.', EX),
  forceThrow = card('diala', 1, '2 strain, exhaust in your activation: test insight; pass, push another small figure within 3 spaces up to 3 spaces; if hostile, it suffers 1 damage.', EX),
  snapKick = card('diala', 3, 'Exhaust after a melee attack: roll a green die; a hostile figure next to you suffers its damage.', EX),
  wayOfTheSarlacc = card('diala', 4, 'Special action, 2 strain: one melee attack at each hostile figure next to you.'),
  -- Jyn Odan
  cheapShot = card('jyn', 2, 'Quick Draw attacks gain +1 damage and a Stun surge.'),
  getCocky = card('jyn', 3, 'Exhaust after an attack that defeated its target: recover 2 strain or become focused.', EX),
  gunslinger = card('jyn', 3, 'Pistol attacks may use the surges of any pistol brought; 1 strain, exhaust while attacking: +1 surge.', EX),
  quickAsAWhip = card('jyn', 1, 'After an attack at you resolves, you may move 1 space.'),
  rollWithIt = card('jyn', 2, '1 strain when an attack at you is declared: +1 block, and blocks may become evades.'),
  sidewinder = card('jyn', 4, 'After you resolve an attack, you may move up to 2 spaces.'),
  smugglersLuck = card('jyn', 1, 'Exhaust in an attribute test to reroll dice, or after drawing a supply card to swap it; one Item card more at the Rebel upgrade stage.', EX),
  trickShot = card('jyn', 4, '1 strain before a ranged attack: trace line of sight from any space within 3 spaces.'),
  -- Gideon Argus
  airOfCommand = card('gideon', 2, '+2 health; Command may choose any friendly figure in your line of sight.'),
  calledShot = card('gideon', 1, 'Exhaust while you or a friendly figure attacks a target in your line of sight: +1 surge.', EX),
  forTheCause = card('gideon', 3, '1 strain, exhaust when another friendly figure within 3 spaces declares an attack: it becomes focused.', EX),
  hammerAndAnvil = card('gideon', 4, 'Special action, 2 strain: you and another friendly figure each attack one target, in the order it chooses; the second attack has no defence dice.'),
  masterstroke = card('gideon', 4, 'Exhaust after Command: another Command with no action and no strain.', EX),
  militaryEfficiency = card('gideon', 1, 'Exhaust while attacking to turn a damage into a surge, or while defending to turn a block into an evade.', EX),
  mobileTactician = card('gideon', 2, 'After Command, gain 2 movement points.'),
  rallyingShout = card('gideon', 3, 'Exhaust in your activation: another hero in your line of sight recovers 2 strain.', EX),
  -- Mak Eshka'rey
  decoy = card('mak', 4, 'Deplete when an attack at you is declared: it misses; after it, you are placed within 3 spaces, become focused and may attack.', {deplete=true}),
  disengage = card('mak', 1, '1 strain, exhaust when a hostile figure enters a space within 3 spaces of you: gain 3 movement points.', EX),
  execute = card('mak', 3, 'After an attack that defeated its target, recover 1 strain; 1 strain, exhaust with Ambush: the target loses its white defence dice.', EX),
  expertise = card('mak', 3, '1 strain, exhaust after you interact in your activation: one more action this activation.', EX),
  jeswandiTraining = card('mak', 2, '+2 health; exhaust after a hostile figure within 3 spaces resolves an attack: you become focused.', EX),
  noEscape = card('mak', 4, '2 strain, exhaust after an attack whose target survived: become focused and attack it again.', EX),
  supplyNetwork = card('mak', 1, 'Exhaust in your activation: test insight to see the top supply card; action, deplete: draw a supply card.', EX),
  targetAcquired = card('mak', 2, '1 strain, exhaust before declaring an attack: figures do not block your line of sight, and +2 accuracy.', EX),

  -- Military Might
  assaultArmor = imp(MM, 2, 'Attachment: +2 health; exhaust while defending to reroll a black die.', {attach=true, exhaust=true}),
  combatMedic = imp(MM, 1, '1 threat, exhaust at the end of a Trooper\'s activation: it and each Imperial figure next to it recover 2 damage.', EX),
  combatVeterans = imp(MM, 4, 'Attachment, Troopers: +1 block defending; +2 accuracy and +1 damage attacking.', {attach=true, only={'trooper'}}),
  endlessRanks = imp(MM, 2, 'Deploying a Trooper costs 1 less.'),
  riotGrenades = imp(MM, 1, 'Attachment, Troopers: action, exhaust: each figure on or next to a space within 3 spaces tests insight or suffers 1 strain.', {attach=true, only={'trooper'}, exhaust=true}),
  shockAndAwe = imp(MM, 4, 'End of each round: a strain token on the card, and one more for 1 threat. An Imperial figure declaring an attack may spend one: +1 damage, once an attack.'),
  shockTroopers = imp(MM, 3, 'An Imperial Trooper attacking a figure within 2 spaces: +1 surge.'),
  showOfForce = imp(MM, 0, 'Exhaust when an Imperial figure declares an attack: it becomes focused.', EX),
  sustainedFire = imp(MM, 3, 'Exhaust after an Imperial figure resolves an attack: it attacks again, then becomes stunned.', EX),
  -- Technological Superiority
  adaptiveWeapons = imp(TS, 4, 'An Imperial figure attacking may replace one die of its pool with another attack die.'),
  arcBlasters = imp(TS, 3, 'Attachment: after a ranged attack, each figure that suffered damage tests strength or is stunned; ranged attacks gain a surge for +1 damage and Blast 1.', {attach=true}),
  cloakingDevice = imp(TS, 3, 'Attachment, Troopers or Droids: a white die more in defence.', {attach=true, only={'trooper', 'droid'}}),
  experimentalArms = imp(TS, 0, 'Attachment: attacking, may take +1 surge, then suffer 1 damage after the attack.', {attach=true}),
  failsafe = imp(TS, 2, '2 threat, exhaust when an Imperial figure would be defeated: it recovers 1 damage instead and gains 3 movement points.', EX),
  hiddenDetonators = imp(TS, 2, '1 threat, exhaust at the end of a round: each figure and object next to an Imperial figure suffers 2 damage, then that figure is defeated.', EX),
  jetpacks = imp(TS, 1, 'Attachment, Troopers: Mobile.', {attach=true, only={'trooper'}}),
  superiorAugments = imp(TS, 4, 'A group with an attachment: +1 speed, and +1 damage attacking.'),
  technicalSupport = imp(TS, 1, 'Imperial Droids: +1 speed, and an action: a friendly figure next to it discards its conditions, becomes focused, or recovers 3 damage.'),
  -- Subversive Tactics
  executioner = imp(ST, 3, '1 threat, exhaust when an Imperial figure declares an attack at a hero: +1 damage for each strain the hero has, at most 3.', EX),
  exploitWeakness = imp(ST, 2, 'Exhaust after a hero rests: an Imperial figure may interrupt to move or to attack that hero.', EX),
  heavyPressure = imp(ST, 2, 'Exhaust when a hero would suffer damage from an attack: the hero suffers that much strain instead.', EX),
  noQuarter = imp(ST, 4, 'An Imperial figure attacking a hero with 2 or more strain: +1 surge.'),
  oppression = imp(ST, 4, 'A hero with 2 or more strain attacks: the defence gains an evade.'),
  preyUponDoubt = imp(ST, 0, 'Exhaust when a Rebel figure declares an attack: it chooses 1 strain or an evade for the defence.', EX),
  savageWeaponry = imp(ST, 1, 'Attachment: Pierce 1, and a Bleed surge.', {attach=true}),
  surgicalStrike = imp(ST, 1, 'Exhaust after an Imperial figure resolves an attack: the target suffers 1 strain and 1 damage.', EX),
  wearyTarget = imp(ST, 3, 'End of each round: a hero with less strain than its endurance suffers 2 strain.'),
}
